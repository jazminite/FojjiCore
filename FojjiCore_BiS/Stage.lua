local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ and Addon.DJ.Gear) then return end
local FDJ = Addon.DJ
local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Plan = FDJ.Gear
local Measure = Plan.Measure

local TRY_HAND = { [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT" }
local NO_TRY = { [18] = true }

-- Off-hand is still editable, but a two-hander fills the weapon requirement.
function Plan.TwoHanded(picks)
    local id = picks and picks.mainhand and picks.mainhand[1]
    return id and not (picks.offhand and picks.offhand[1])
        and select(4, C_Item.GetItemInfoInstant(id)) == "INVTYPE_2HWEAPON"
end

function Plan.BuildStage(parent, api)
    local stage = CreateFrame("Frame", nil, parent)
    Kit.Fill(stage, C.field, 0.35)
    local halo = stage:CreateTexture(nil, "BACKGROUND", nil, 1)
    halo:SetTexture(FDJ.Glyph("fc:stage-halo"))
    halo:SetPoint("CENTER", 0, 10)
    halo:SetBlendMode("ADD")
    local floor = stage:CreateTexture(nil, "BACKGROUND", nil, 2)
    floor:SetTexture(FDJ.Glyph("fc:stage-floor"))
    floor:SetPoint("BOTTOM", 0, 42)
    floor:SetBlendMode("ADD")
    stage:SetScript("OnSizeChanged", function(_, w)
        halo:SetSize(w * 1.25, w * 1.25)
        floor:SetSize(w * 0.85, w * 0.85 * 0.32)
    end)

    local specs = {}
    local function specPill(i)
        local b = specs[i]
        if b then return b end
        b = CreateFrame("Button", nil, stage)
        b:SetHeight(24)
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        b.under = b:CreateTexture(nil, "ARTWORK")
        b.under:SetPoint("BOTTOMLEFT")
        b.under:SetPoint("BOTTOMRIGHT")
        b.under:SetHeight(2)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(16, 16)
        b.icon:SetPoint("LEFT", 5, 0)
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.text = Kit.Text(b, "tiny", C.text)
        b.text:SetPoint("LEFT", b.icon, "RIGHT", 5, 0)
        b.text:SetPoint("RIGHT", -3, 0)
        if Addon.Native then
            b.native = true
            b:SetSize(64, 50)
            b.icon:ClearAllPoints()
            b.icon:SetSize(28, 28)
            b.icon:SetPoint("TOP", 0, -4)
            b.frameArt = b:CreateTexture(nil, "OVERLAY")
            b.frameArt:SetTexture("Interface\\Buttons\\UI-Quickslot2")
            b.frameArt:SetSize(48, 48)
            b.frameArt:SetPoint("CENTER", b.icon, "CENTER")
            b.glow = b:CreateTexture(nil, "OVERLAY", nil, 1)
            b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
            b.glow:SetBlendMode("ADD")
            b.glow:SetAllPoints(b.icon)
            b.hl = b:CreateTexture(nil, "HIGHLIGHT")
            b.hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
            b.hl:SetBlendMode("ADD")
            b.hl:SetAllPoints(b.icon)
            b.text:ClearAllPoints()
            b.text:SetPoint("TOP", b.icon, "BOTTOM", 0, -3)
            b.text:SetWidth(78)
            b.text:SetJustifyH("CENTER")
            b.text:SetFontObject(GameFontNormalSmall)
        end
        b:SetScript("OnClick", function(self)
            if not self.key then return end
            if api.mine() then Plan.SetSpec(self.key)
            elseif Plan.IsBrowse(api.view()) then Plan.SetSpec(self.key, api.view()) end
        end)
        b:SetScript("OnEnter", function(self) if self.full then Kit.Tip(self, self.full) end end)
        b:SetScript("OnLeave", function(self) if self.full then Kit.HideTip() end end)
        specs[i] = b
        return b
    end

    local model = CreateFrame("DressUpModel", nil, stage)
    model:SetPoint("TOPLEFT", 4, Addon.Native and -58 or -34)
    model:SetPoint("BOTTOMRIGHT", -4, 44)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model.turn, model.zoom = 0, 0

    local look = "set"
    local dress
    local peek = CreateFrame("Button", nil, stage)
    peek:SetSize(24, 24)
    peek:SetPoint("TOPRIGHT", model, "TOPRIGHT", -4, -4)
    peek:SetFrameLevel(model:GetFrameLevel() + 5)
    peek.disc = peek:CreateTexture(nil, "BACKGROUND")
    peek.disc:SetAllPoints()
    peek.disc:SetTexture(FDJ.Glyph("fc:ui-disc"))
    peek.glyph = Kit.Glyph(peek, "fc:icon-eye", 14, C.muted)
    peek.glyph:SetPoint("CENTER")
    local function paintPeek()
        local on = look == "worn"
        peek.disc:SetVertexColor(RGB(on and C.accent or C.field))
        peek.disc:SetAlpha(0.9)
        peek.glyph:SetVertexColor(RGB(on and C.white or C.muted))
    end
    local function setLook(key)
        if key == look then return end
        look = key
        paintPeek()
        if dress then dress() end
    end
    peek:SetScript("OnMouseDown", function() setLook("worn") end)
    peek:SetScript("OnMouseUp", function() setLook("set") end)
    peek:SetScript("OnHide", function() setLook("set") end)
    peek:SetScript("OnEnter", function(self) Kit.Tip(self, L.PLAN_FIT_WORN, L.PLAN_FIT_PEEK .. "\n" .. L.PLAN_FIT_HINT) end)
    peek:SetScript("OnLeave", function()
        Kit.HideTip()
        setLook("set")
    end)
    paintPeek()

    -- The model footer doubles as a shortcut to each set of slots.
    local summary = CreateFrame("Frame", nil, stage)
    summary:SetPoint("BOTTOMLEFT", 4, 6)
    summary:SetPoint("BOTTOMRIGHT", -4, 6)
    summary:SetHeight(30)
    local cells = {}
    local function category(key, label, tone, glyph)
        local b = CreateFrame("Button", nil, summary)
        cells[#cells + 1] = b
        b.key, b.tone, b.label = key, tone, label
        b.divider = b:CreateTexture(nil, "ARTWORK")
        b.divider:SetPoint("LEFT")
        b.divider:SetHeight(12)
        Addon.UIKit.PixelLine(b.divider, true)
        Kit.Paint(b.divider, C.border, 0.65)
        b.glyph = Kit.Glyph(b, glyph, 14, C[tone])
        b.glyph:SetPoint("LEFT", 11, 0)
        b.total = Kit.Text(b, "small", C.white)
        b.caption = Kit.Text(b, "tiny", C.muted)
        b.caption:SetPoint("LEFT", b.total, "RIGHT", 5, 0)
        b.caption:SetText(label)
        b:SetScript("OnEnter", function(self)
            self.hot = true
            self.caption:SetTone(C.white)
            self.total:SetTone(C.white)
            if not self.caption:IsShown() then Kit.Tip(self, self.label) end
            for _, tile in ipairs(summary.tiles) do
                tile:SetAlpha(tile.bucket == self.key and 1 or 0.42)
            end
        end)
        local function leave(self)
            if not self.hot then return end
            self.hot = nil
            self.caption:SetTone(C.muted)
            self.total:SetTone(C[self.tone])
            if GameTooltip:IsOwned(self) then Kit.HideTip(self) end
            for _, tile in ipairs(summary.tiles or {}) do tile:SetAlpha(1) end
        end
        b:SetScript("OnLeave", leave)
        b:SetScript("OnHide", leave)
        b:SetScript("OnDisable", leave)
        b:Hide()
        b:SetScript("OnClick", function(self)
            local items, at = {}, {}
            for _, tile in ipairs(summary.tiles) do at[tile.group.key .. tile.index] = tile end
            for _, place in ipairs(self.places and Plan.Places(summary.todo) or {}) do
                local gain = Plan.PointsText(place.gain, not api.mine())
                items[#items + 1] = { text = place.label .. (gain ~= "" and "  " .. gain or ""), title = true }
                for _, e in ipairs(place) do
                    local slot = at[e.group.key .. e.index]
                    local name, qc = Plan.TodoName(e)
                    items[#items + 1] = { text = qc and qc.hex and qc.hex .. name .. "|r" or name,
                        tag = Plan.SlotNameOne(e.group, e.index), onClick = function() slot:Click() end }
                end
            end
            for _, tile in ipairs(summary.tiles) do
                if tile.bucket == self.key and not self.places then
                    local slot = tile
                    local name = Plan.SlotNameOne(slot.group, slot.index)
                    items[#items + 1] = { text = slot.itemID and slot.name:GetText() or name,
                        tag = slot.itemID and name or nil, onClick = function() slot:Click() end }
                end
            end
            if #items > 0 then Kit.Menu(self, items, 360) end
        end)
    end
    category("equipped", L.PLAN_EQUIPPED, "good", "fc:icon-check")
    category("owned", "Bags and bank", "amber", "fc:qol-bag")
    category("missing", "Missing", "accent", "fc:icon-target")
    cells[#cells].places = true
    category("planned", "Planned", "accent", "fc:plan-mark")
    cells[#cells].places = true
    category("none", L.PLAN_GROUP_OPEN, "muted", "fc:icon-plus")

    function stage.Progress(tiles, width, twoHand, todo)
        summary.tiles, summary.todo = tiles, todo
        local own = api.mine()
        local counts = summary.counts or {}
        summary.counts = counts
        for _, cell in ipairs(cells) do counts[cell.key] = 0 end
        for _, t in ipairs(tiles) do
            local key = t.status
            if t.group.optional or (t.group.key == "offhand" and twoHand) then key = nil
            elseif key == "missing" and not own then key = "planned" end
            t.bucket = key
            if key then counts[key] = counts[key] + 1 end
        end
        local room, labels, numbers, n = width - 8, 0, 0, 0
        for _, cell in ipairs(cells) do
            local count = counts[cell.key]
            cell:SetShown(count > 0)
            if count > 0 then
                cell.total:SetText(count)
                cell.numberW = math.ceil(Addon.UIKit.FullWidth(cell.total))
                cell.labelW = math.ceil(Addon.UIKit.FullWidth(cell.caption)) + 5
                numbers, labels, n = numbers + cell.numberW, labels + cell.labelW, n + 1
            end
        end
        local named = numbers + labels + n * 22 <= room
        local icons = not named or numbers + labels + n * 40 <= room
        local used = numbers + (named and labels or 0) + n * (icons and 40 or 22)
        local x = math.floor((room - used) / 2)
        local first = true
        for _, cell in ipairs(cells) do
            if counts[cell.key] > 0 then
                local w = cell.numberW + (named and cell.labelW or 0) + (icons and 40 or 22)
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", x, 0)
                cell:SetSize(w, 30)
                cell.divider:SetShown(not first)
                cell.glyph:SetShown(icons)
                cell.glyph:SetVertexColor(RGB(C[cell.tone]))
                cell.total:SetPoint("LEFT", icons and 29 or 11, 0)
                cell.total:SetTone(cell.hot and C.white or C[cell.tone])
                cell.caption:SetShown(named)
                x, first = x + w, false
            end
        end
    end

    local function turning(self)
        local x = GetCursorPosition()
        self.turn = self.turn + (x - self.fromX) * 0.011
        self.fromX = x
        pcall(self.SetFacing, self, self.turn)
    end
    local function takeDrop()
        local kind, id = GetCursorInfo()
        if kind == "item" and id and api.mine() then
            ClearCursor()
            Plan.AddItem(id)
            return true
        end
    end
    model:SetScript("OnReceiveDrag", takeDrop)
    model:SetScript("OnMouseDown", function(self, button)
        if takeDrop() then return end
        if button == "LeftButton" then
            self.fromX = GetCursorPosition()
            self:SetScript("OnUpdate", turning)
        else
            self.turn, self.zoom = 0, 0
            pcall(self.SetFacing, self, 0)
            pcall(self.SetPortraitZoom, self, 0)
        end
    end)
    model:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
    model:HookScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    model:SetScript("OnMouseWheel", function(self, delta)
        self.zoom = math.max(0, math.min(0.75, self.zoom + delta * 0.08))
        pcall(self.SetPortraitZoom, self, self.zoom)
    end)

    local outfit, solo
    local function planned()
        local out = {}
        if look ~= "set" then return out end
        for _, g in ipairs(Plan.GROUPS) do
            local picks = Plan.ItemsIn(g, api.view())
            for i, slot in ipairs(g.slots) do
                local id = picks[i]
                if id and not NO_TRY[slot] then out[#out + 1] = { slot = slot, id = id } end
            end
        end
        return out
    end
    dress = function(force)
        if not model:IsVisible() then return end
        local wear = solo and { solo } or planned()
        local sig = { look, solo and "solo" or "all" }
        for _, w in ipairs(wear) do sig[#sig + 1] = w.slot .. ":" .. w.id end
        sig = table.concat(sig, ",")
        if sig == outfit and not force then return end
        outfit = sig
        model.wear = wear
        -- (re)load the character if it isn't showing; the outfit goes on once the model has loaded
        local okF, file = pcall(function() return model.GetModelFileID and model:GetModelFileID() end)
        if not model.loaded or (okF and not file) then
            model.loaded = true
            model.pending = true
            pcall(model.SetUnit, model, "player")
            C_Timer.After(0.4, function()
                if model.pending and model:IsVisible() then model.pending = nil model:ApplyOutfit() end
            end)
        end
        model:ApplyOutfit()
    end
    function model:ApplyOutfit()
        pcall(self.Dress, self)
        pcall(self.SetFacing, self, self.turn)
        pcall(self.SetPortraitZoom, self, self.zoom)
        if solo then pcall(self.Undress, self) end
        for _, w in ipairs(self.wear or {}) do pcall(self.TryOn, self, "item:" .. w.id, TRY_HAND[w.slot]) end
    end
    -- the game loads the character model a moment after SetUnit: dressing it before then can leave it
    -- bare, so put the clothes on again once it's ready
    pcall(model.HookScript, model, "OnModelLoaded", function(self)
        if not self.pending then return end
        self.pending = nil
        self:ApplyOutfit()
    end)
    -- right after logging in the game may not have your gear ready yet: dress again a moment later
    model:SetScript("OnShow", function()
        outfit = nil dress()
        for _, t in ipairs({ 1, 3 }) do
            C_Timer.After(t, function() if model:IsVisible() then outfit = nil dress(true) end end)
        end
    end)
    FDJ:On("PLAYER_EQUIPMENT_CHANGED", function()
        model.loaded = nil
        if model:IsVisible() then outfit = nil dress() end
    end)

    function stage.Solo(slot, itemID)
        if itemID and slot and not NO_TRY[slot] then solo = { slot = slot, id = itemID } else solo = nil end
        dress()
    end

    function stage.Update()
        halo:SetVertexColor(RGB(C.accent))
        halo:SetAlpha(0.3)
        floor:SetVertexColor(RGB(C.accent))
        floor:SetAlpha(0.45)
        local list = Plan.Specs(api.view())
        local cur = Plan.SpecOf(api.view())
        local w = stage:GetWidth() or 0
        local each = math.floor((w - 8 - (#list - 1) * 4) / math.max(1, #list))
        local x0, total = 0, 0
        if Addon.Native then
            for i, sp in ipairs(list) do
                local b = specPill(i)
                b.text:SetText(sp.name)
                b.need = math.ceil(Addon.UIKit.FullWidth(b.text)) + 4
                b.span = math.max(80, b.need)
                total = total + b.span
            end
            if total > w then
                total = 0
                for i = 1, #list do
                    local b = specs[i]
                    b.span = math.max(64, b.need)
                    total = total + b.span
                end
            end
            if total > w then
                total = math.max(1, math.floor(w / math.max(1, #list))) * #list
                for i = 1, #list do specs[i].span = total / #list end
            end
            x0 = math.floor((w - total) / 2)
        end
        for i, sp in ipairs(list) do
            local b = specPill(i)
            b.key = sp.key
            b:ClearAllPoints()
            b.icon:SetTexture(sp.icon)
            if not b.native then b.text:SetText(sp.name) end
            local on = sp.key == cur
            b:SetEnabled(api.mine() or Plan.IsBrowse(api.view()))
            if b.native then
                b:SetPoint("TOPLEFT", x0, -2)
                b:SetWidth(b.span)
                b.text:SetWidth(math.max(1, b.span - 2))
                b.full = b.need > b.span and sp.name or nil
                b.text:SetShown(not b.full)
                x0 = x0 + b.span
                b.bg:SetColorTexture(0, 0, 0, 0)
                b.under:SetColorTexture(0, 0, 0, 0)
                b.glow:SetShown(on)
                b.icon:SetDesaturated(not on)
                b.icon:SetAlpha(on and 1 or 0.75)
                if on then b.text:SetTextColor(1, 0.82, 0) else b.text:SetTextColor(0.62, 0.60, 0.56) end
            else
                b:SetPoint("TOPLEFT", 4 + (i - 1) * (each + 4), -4)
                b:SetWidth(math.max(1, each))
                local textW = Addon.UIKit.TextWidth(sp.name, 11)
                local iconOnly = textW > each - 6
                local icon = iconOnly or textW <= each - 30
                b.icon:SetShown(icon)
                b.text:SetShown(not iconOnly)
                b.text:ClearAllPoints()
                b.text:SetPoint("LEFT", icon and 26 or 3, 0)
                b.text:SetPoint("RIGHT", -3, 0)
                b.text:SetJustifyH(icon and "LEFT" or "CENTER")
                b.icon:ClearAllPoints()
                if iconOnly then b.icon:SetPoint("CENTER") else b.icon:SetPoint("LEFT", 5, 0) end
                b.full = iconOnly and sp.name or nil
                b.bg:SetColorTexture(RGB(on and C.accent or C.panel, on and 0.18 or 0.7))
                b.under:SetColorTexture(RGB(C.accent, on and 1 or 0))
                b.text:SetTextColor(RGB(on and C.white or C.muted))
                b.icon:SetDesaturated(not on)
            end
            b:Show()
        end
        for i = #list + 1, #specs do specs[i]:Hide() end
        paintPeek()
        dress()
    end
    Kit.OnRepaint(function() if stage:IsVisible() then stage.Update() end end)
    return stage
end

local function boxFrame(parent)
    local f = CreateFrame("Frame", nil, parent)
    Kit.Fill(f, C.field, 0.45)
    Kit.Edge(f, C.borderDim)
    return f
end
local function cap(parent, text)
    local t = Kit.Text(parent, "tiny", C.accent)
    t:SetText(text:upper())
    return t
end

function Plan.BoardStats(left, right, api)
    local L1 = boxFrame(left)
    local scoreCap = cap(L1, L.PLAN_STATS_SCORE)
    scoreCap:SetPoint("TOPLEFT", 12, -10)
    local nowNum = Kit.Text(L1, "large", C.text)
    nowNum:SetPoint("TOPLEFT", 12, -24)
    local arrow = Kit.Glyph(L1, "fc:icon-chevron-right", 12, C.dim)
    arrow:SetPoint("LEFT", nowNum, "RIGHT", 8, 0)
    local planNum = Kit.Text(L1, "large", C.white)
    planNum:SetPoint("LEFT", arrow, "RIGHT", 8, 0)
    local gainTag = Kit.Text(L1, "small", C.good)
    gainTag:SetPoint("LEFT", planNum, "RIGHT", 10, 0)
    local colNow = Kit.Text(L1, "tiny", C.dim, "RIGHT")
    colNow:SetPoint("TOPRIGHT", -108, -12)
    colNow:SetText(L.PLAN_STATS_NOW)
    local colPlan = Kit.Text(L1, "tiny", C.dim, "RIGHT")
    colPlan:SetPoint("TOPRIGHT", -58, -12)
    colPlan:SetText(L.PLAN_TAB_BOARD)
    local rows = {}
    local ROW_H = 18
    local TOP = 50
    local function row(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, L1)
        r:SetHeight(ROW_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.bg:SetAllPoints()
        r.name = Kit.Text(r, "small", C.text)
        r.name:SetPoint("LEFT", 6, 0)
        r.now = Kit.Text(r, "small", C.muted, "RIGHT")
        r.now:SetPoint("RIGHT", -96, 0)
        -- a long stat name stops short of the numbers
        r.name:SetPoint("RIGHT", r, "RIGHT", -136, 0)
        if r.name.SetWordWrap then r.name:SetWordWrap(false) end
        r.name:SetJustifyH("LEFT")
        r.plan = Kit.Text(r, "small", C.white, "RIGHT")
        r.plan:SetPoint("RIGHT", -46, 0)
        r.diff = Kit.Text(r, "tiny", C.good, "RIGHT")
        r.diff:SetPoint("RIGHT", -4, 0)
        r:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
        r:SetScript("OnLeave", Kit.HideTip)
        rows[i] = r
        return r
    end
    local function hitTip(self)
        local e = self.hit
        Kit.Tip(self, L.PLAN_HITCAP, { { L.PLAN_STATS_NOW, ("%.1f%%"):format(e.now) },
            { L.PLAN_TAB_BOARD, ("%.1f%%"):format(e.plan), e.plan >= e.cap and C.good or nil }, { L.PLAN_HITCAP, ("%d%%"):format(e.cap) } }, "ANCHOR_RIGHT")
    end
    local function setTip(self)
        local e = self.set
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(Addon.TrText(("%s  (%d/%d)"):format(e.name, e.plan, e.total)), 1, 1, 1)
        for _, b in ipairs(e.bonuses) do
            local tone = C[Plan.BonusState(e, b)]
            GameTooltip:AddLine(Addon.TrText((b.need and "(" .. b.need .. ") " or "") .. b.text), tone[1], tone[2], tone[3], true)
        end
        GameTooltip:Show()
    end

    local R1 = boxFrame(right)
    local upCap = cap(R1, L.PLAN_STATS_UPS)
    upCap:SetPoint("TOPLEFT", 12, -10)
    local got = Kit.Text(R1, "tiny", C.muted, "RIGHT")
    got:SetPoint("TOPRIGHT", -12, -10)
    local track = R1:CreateTexture(nil, "ARTWORK")
    track:SetPoint("TOPLEFT", 12, -26)
    track:SetPoint("TOPRIGHT", -12, -26)
    track:SetHeight(3)
    Kit.Paint(track, C.field, 1)
    local fill = R1:CreateTexture(nil, "OVERLAY")
    fill:SetPoint("LEFT", track, "LEFT")
    fill:SetHeight(3)
    Kit.Paint(fill, C.accent, 1)
    local ups = {}
    local UP_H = 30
    local UP_TOP = 38
    local function upRow(i)
        local r = ups[i]
        if r then return r end
        r = CreateFrame("Button", nil, R1)
        r:SetHeight(UP_H)
        r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.bg:SetAllPoints()
        r.bg:SetColorTexture(RGB(C.field, 0.6))
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(RGB(C.accent, 0.08))
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", 6, 0)
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = Kit.Text(r, "small", C.white)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, 1)
        r.name:SetPoint("RIGHT", -52, 0)
        r.slot = Kit.Text(r, "tiny", C.muted)
        r.slot:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
        r.gain = Kit.Text(r, "small", C.good, "RIGHT")
        r.gain:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnClick", function(self) if self.group and api.focus then api.focus(self.group, self.index, self.enchant and "ench") end end)
        r:SetScript("OnEnter", function(self)
            if not self.itemID then return end
            if self.enchant then Plan.Enchants.Tip(self, self.enchant, "ANCHOR_LEFT") return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            FDJ.ItemTip(self.itemID)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        ups[i] = r
        return r
    end
    local upsNone = Kit.Text(R1, "small", C.dim)
    upsNone:SetPoint("TOPLEFT", 12, -UP_TOP - 4)
    upsNone:SetText(L.PLAN_STATS_UPS_NONE)

    local out = { left = L1, right = R1 }
    -- the height comes from the board's layout, not GetHeight (which lags while resizing)
    local panelH = 0
    function out.Place(belowL, belowR, gap, h)
        panelH = h or 0
        L1:ClearAllPoints()
        L1:SetPoint("TOPLEFT", belowL, "BOTTOMLEFT", 0, -gap)
        L1:SetPoint("TOPRIGHT", belowL, "BOTTOMRIGHT", 0, -gap)
        L1:SetHeight(math.max(1, panelH))
        R1:ClearAllPoints()
        R1:SetPoint("TOPLEFT", belowR, "BOTTOMLEFT", 0, -gap)
        R1:SetPoint("TOPRIGHT", belowR, "BOTTOMRIGHT", 0, -gap)
        R1:SetHeight(math.max(1, panelH))
    end
    function out.Update(weights, todo)
        L1:SetShown(panelH >= 60)
        R1:SetShown(panelH >= 60 and api.mine())
        if not L1:IsShown() and not R1:IsShown() then return end
        weights = weights or Measure.StatValues(Plan.ClassOf(api.view()), Plan.SpecOf(api.view()))
        local mine = api.mine()
        if L1:IsShown() then
            local worn = mine and Measure.Worn() or {}
            local planSet, planEnch = Measure.PlannedSet(api.view(), mine)
            local wornEnch = mine and Measure.WornEnchants() or {}
            local Ench = Plan.Enchants
            local function enchantPoints(set, enchants, cls)
                local total = 0
                for slot, row in pairs(enchants or {}) do
                    if set[slot] then total = total + Ench.Value(row, weights, set[slot], slot, cls) end
                end
                return total
            end
            local cls = Plan.ClassOf(api.view())
            local a = Measure.Sum(worn, cls, wornEnch, worn)
            local b = Measure.Sum(planSet, cls, planEnch, worn)
            local gsA, _, missA = Measure.TooltipScore(worn, cls)
            local gsB, _, missB = Measure.TooltipScore(planSet, cls)
            local loading = (missA or 0) > 0 or (missB or 0) > 0
            if loading then out.tries = (out.tries or 0) + 1 else out.tries = 0 end
            if loading and out.tries > 8 then loading = false end
            if loading and not out.retry then
                out.retry = true
                C_Timer.After(1, function() out.retry = nil if left:IsVisible() then out.Update() end end)
            end
            nowNum:SetText(not mine and "" or loading and "..." or gsA)
            arrow:SetShown(mine)
            planNum:SetText(loading and "..." or gsB)
            planNum:ClearAllPoints()
            if mine then planNum:SetPoint("LEFT", arrow, "RIGHT", 8, 0) else planNum:SetPoint("TOPLEFT", 12, -24) end
            if mine and not loading and gsA > 0 and gsB ~= gsA then
                gainTag:SetText(("%+d"):format(math.floor(gsB - gsA + 0.5)))
                gainTag:SetTextColor(RGB(gsB > gsA and C.good or C.bad))
            else
                gainTag:SetText("")
            end
            local list = {}
            local enchA, enchB = enchantPoints(worn, wornEnch, cls), enchantPoints(planSet, planEnch, cls)
            if enchA > 0 or enchB > 0 then
                list[1] = { st = { id = "ENCH", label = L.ENCH_ROW }, a = enchA, b = enchB, accent = true }
            end
            for _, id in ipairs(Measure.ShowStats(cls, Plan.SpecOf(api.view()), weights)) do
                local st = Measure.BY_ID[id]
                local e = st and { st = st, a = a[id] or 0, b = b[id] or 0 }
                if e and id == "HIT" and mine and (weights.HIT or Measure.RawStatValues(cls, Plan.SpecOf(api.view())).HIT) then
                    local now, with, cap = Plan.HitTotals(weights, a, b)
                    e.a, e.b, e.hit = now, with, { now = now, plan = with, cap = cap }
                end
                if e and (e.hit or e.a ~= 0 or e.b ~= 0) then list[#list + 1] = e end
            end
            local sets = Plan.SetPieces(worn, planSet)
            local room = math.max(0, math.floor((panelH - TOP - 8) / ROW_H))
            local keep = math.min(#sets, 2, math.max(0, room - 4))
            while #list > math.max(0, room - keep) do table.remove(list, list[#list].hit and #list > 1 and #list - 1 or #list) end
            for i = 1, keep do list[#list + 1] = { set = sets[i] } end
            local shown = #list
            for i, e in ipairs(list) do
                local r = row(i)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 8, -(TOP + (i - 1) * ROW_H))
                r:SetPoint("RIGHT", -8, 0)
                r.bg:SetColorTexture(RGB(C.field, i % 2 == 1 and 0.5 or 0.2))
                r.hit, r.set, r.tip = e.hit, e.set, e.hit and hitTip or e.set and setTip or nil
                r:EnableMouse(r.tip ~= nil)
                r.name:ClearAllPoints()
                r.name:SetPoint("LEFT", 6, 0)
                if e.set then
                    r.name:SetText(e.set.name)
                    r.name:SetTextColor(RGB(C.text))
                    r.now:SetText(mine and e.set.now or "")
                    r.plan:SetText(("%d/%d"):format(e.set.plan, e.set.total))
                    r.plan:SetTone(C.white)
                    r.diff:SetText("")
                    local width = r.name:GetUnboundedStringWidth()
                    local full = (left:GetWidth() or 0) - 16
                    if width > full - 126 then r.now:SetText("") end
                    r.name:SetPoint("RIGHT", r, "RIGHT", width > full - 126 and -84 or -120, 0)
                else
                    r.name:SetPoint("RIGHT", r, "RIGHT", -136, 0)
                    local pct = e.st.pct or e.st.id == "DPS"
                    local function fmt(v) return pct and v % 1 ~= 0 and ("%.1f"):format(v) or tostring(math.floor(v + 0.5)) end
                    r.name:SetText(e.hit and Addon.Tr(e.st.label) .. FDJ.Paint("dim", "  /  " .. e.hit.cap .. "%") or e.st.label)
                    r.name:SetTextColor(RGB(e.accent and C.accent or C.text))
                    r.now:SetText(mine and fmt(e.a) or "")
                    r.plan:SetText(fmt(e.b))
                    r.plan:SetTone(e.hit and e.hit.plan >= e.hit.cap and C.good or C.white)
                    local d = e.b - e.a
                    if mine and math.abs(d) >= 0.05 then
                        r.diff:SetText((d > 0 and "+" or "") .. fmt(d))
                        r.diff:SetTextColor(RGB(d > 0 and C.good or C.bad))
                    else
                        r.diff:SetText("")
                    end
                end
                r:Show()
            end
            for i = shown + 1, #rows do rows[i]:Hide() end
            colNow:SetShown(shown > 0 and mine)
            colPlan:SetShown(shown > 0)
        end
        if R1:IsShown() then
            todo = todo or Plan.Todo(api.view(), mine, Plan.WornGear(weights, api.view()))
            local have, total = todo.have, todo.planned
            got:SetText(total > 0 and L.PLAN_FIT_GOT:format(have, total) or "")
            fill:SetWidth(math.max(0.01, (track:GetWidth() or 0) * (total > 0 and have / total or 0)))
            fill:SetShown(have > 0)
            local found = {}
            for _, e in ipairs(todo) do
                if (e.gain or 0) >= 0.5 or (e.row and not Plan.Enchants.Scored(e.row)) then found[#found + 1] = e end
            end
            local room = math.max(0, math.floor((panelH - UP_TOP - 6) / (UP_H + 3)))
            local count = math.min(room, #found)
            for k = 1, count do
                local e = found[k]
                local r = upRow(k)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 8, -(UP_TOP + (k - 1) * (UP_H + 3)))
                r:SetPoint("RIGHT", -8, 0)
                r.group, r.index, r.itemID, r.enchant = e.group, e.index, e.id, e.row
                local slot = Plan.SlotNameOne(e.group, e.index)
                if e.row then
                    local name, what = Plan.Enchants.ShortName(e.row), Plan.Enchants.Text(e.row)
                    r.icon:SetTexture(Plan.Enchants.Icon(e.row))
                    r.name:SetText(name)
                    r.name:SetTextColor(RGB(C.white))
                    r.slot:SetText(what ~= name and slot .. "  ·  " .. what or slot)
                    r.slot:SetTone(C.amber)
                else
                    local name, qc = Plan.TodoName(e)
                    r.icon:SetTexture(C_Item.GetItemIconByID(e.id) or 134400)
                    r.name:SetText(name)
                    if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(RGB(C.white)) end
                    r.slot:SetText(e.state == "owned" and slot .. "  ·  " .. Addon.Tr("Stored") or slot)
                    r.slot:SetTone(e.state == "owned" and C.amber or C.muted)
                end
                r.gain:SetText((e.gain or 0) >= 0.5 and Plan.PointsText(e.gain) or "")
                r:Show()
            end
            for k = count + 1, #ups do ups[k]:Hide() end
            upsNone:SetText(total == 0 and L.PLAN_NOTHING or L.PLAN_STATS_UPS_NONE)
            upsNone:SetShown(#found == 0)
        end
    end
    FDJ:On("PLAYER_EQUIPMENT_CHANGED", function() if left:IsVisible() then out.Update() end end)
    -- your worn items may still be loading just after login: count them again shortly
    left:HookScript("OnShow", function()
        C_Timer.After(1.5, function() if left:IsVisible() then out.Update() end end)
    end)
    return out
end
