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
            b.text:SetWidth(70)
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
    summary:SetPoint("BOTTOMLEFT", 4, 4)
    summary:SetPoint("BOTTOMRIGHT", -4, 4)
    summary:SetHeight(38)
    local cells = {}
    local function category(key, label, tone, short)
        local b = CreateFrame("Button", nil, summary)
        cells[#cells + 1] = b
        b.key, b.tone, b.label, b.shortLabel = key, tone, label, short or label
        b.bg = Kit.Fill(b, C.panel, 0.9)
        b.rule = b:CreateTexture(nil, "ARTWORK")
        b.rule:SetPoint("BOTTOMLEFT")
        b.rule:SetPoint("BOTTOMRIGHT")
        Addon.UIKit.PixelLine(b.rule)
        b.total = Kit.Text(b, "normal", C.white, "CENTER")
        b.total:SetPoint("TOP", 0, -3)
        b.caption = Kit.Text(b, "tiny", C.muted, "CENTER")
        b.caption:SetPoint("BOTTOM", 0, 5)
        b.caption:SetText(label)
        b:SetScript("OnEnter", function(self)
            self.hot = true
            Kit.Paint(self.bg, C[self.tone], 0.15)
            if self.key == "owned" then Kit.Tip(self, "Bags and bank")
            elseif self.short then Kit.Tip(self, self.label) end
            for _, tile in ipairs(summary.tiles) do
                tile:SetAlpha(tile.bucket == self.key and 1 or 0.42)
            end
        end)
        local function leave(self)
            if not self.hot then return end
            self.hot = nil
            Kit.Paint(self.bg, C.panel, 0.9)
            if self.short or self.key == "owned" then Kit.HideTip() end
            for _, tile in ipairs(summary.tiles or {}) do tile:SetAlpha(1) end
        end
        b:SetScript("OnLeave", leave)
        b:SetScript("OnHide", leave)
        b:SetScript("OnDisable", leave)
        b:Hide()
        b:SetScript("OnClick", function(self)
            local items = {}
            for _, tile in ipairs(summary.tiles) do
                if tile.bucket == self.key then
                    local slot = tile
                    local name = Plan.SlotNameOne(slot.group, slot.index)
                    items[#items + 1] = { text = slot.itemID and slot.name:GetText() or name,
                        tag = slot.itemID and name or nil, onClick = function() slot:Click() end }
                end
            end
            if #items > 0 then Kit.Menu(self, items, 360) end
        end)
    end
    category("equipped", L.BIS_STATUS_WORN, "good", "Worn")
    category("owned", "Stored", "amber")
    category("missing", L.BIS_STATUS_MISSING, "accent", "To get")
    category("planned", "Planned", "accent")
    category("none", L.PLAN_GROUP_OPEN, "muted", "Open")

    function stage.Progress(tiles, width, twoHand)
        summary.tiles = tiles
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
        local n, k = own and 4 or 2, 0
        local space = math.max(n, width - 8 - 3 * (n - 1))
        for _, cell in ipairs(cells) do
            local key = cell.key
            local visible = key == "none" or (own and key ~= "planned") or (not own and key == "planned")
            cell:SetShown(visible)
            if visible then
                local x, count = math.floor(space * k / n), counts[key]
                local w = math.floor(space * (k + 1) / n) - x
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", x + k * 3, 0)
                cell:SetSize(w, 38)
                cell:SetEnabled(count > 0)
                cell.total:SetText(count)
                cell.total:SetTone(count > 0 and C[cell.tone] or C.dim)
                cell.caption:SetText(cell.label)
                cell.short = cell.caption:GetUnboundedStringWidth() > w - 4
                if cell.short then cell.caption:SetText(cell.shortLabel) end
                cell.caption:SetTone(count > 0 and C.text or C.dim)
                Kit.Paint(cell.rule, C[cell.tone], count > 0 and 0.9 or 0.15)
                k = k + 1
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
        local x0 = math.floor((w - (#list * 64 + (#list - 1) * 10)) / 2)
        for i, sp in ipairs(list) do
            local b = specPill(i)
            b.key = sp.key
            b:ClearAllPoints()
            b.icon:SetTexture(sp.icon)
            b.text:SetText(sp.name)
            local on = sp.key == cur
            b:SetEnabled(api.mine() or Plan.IsBrowse(api.view()))
            if b.native then
                b:SetPoint("TOPLEFT", x0 + (i - 1) * 74, -2)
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
    colPlan:SetText(L.PLAN_STATS_PLAN)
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
        rows[i] = r
        return r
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
        r.slot = Kit.Text(r, "tiny", C.dim)
        r.slot:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 8, -1)
        r.gain = Kit.Text(r, "small", C.good, "RIGHT")
        r.gain:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnClick", function(self) if self.group and api.focus then api.focus(self.group, self.index) end end)
        r:SetScript("OnEnter", function(self)
            if not self.itemID then return end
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
    function out.Update()
        local hL, hR = panelH, panelH
        L1:SetShown(hL >= 60)
        R1:SetShown(hR >= 60)
        if not L1:IsShown() and not R1:IsShown() then return end
        local weights = Measure.StatValues(Plan.ClassOf(api.view()), Plan.SpecOf(api.view()))
        local mine = api.mine()
        local worn = mine and Measure.Worn() or {}
        local planSet, planEnch = Measure.PlannedSet(api.view(), mine)
        local wornEnch = mine and Measure.WornEnchants() or {}
        local Ench = Plan.Enchants
        -- what the enchants of a set are worth, in the same points as the items
        local function enchantPoints(set, enchants, cls)
            local total = 0
            for slot, row in pairs(enchants or {}) do
                if set[slot] then total = total + Ench.Value(row, weights, set[slot], slot, cls) end
            end
            return total
        end
        if L1:IsShown() then
            local cls = Plan.ClassOf(api.view())
            local a = Measure.Sum(worn, cls, wornEnch)
            local b = Measure.Sum(planSet, cls, planEnch)
            -- the same gear score the player tooltip shows (item level and quality per slot)
            local gsA, _, missA = Measure.TooltipScore(worn, cls)
            local gsB, _, missB = Measure.TooltipScore(planSet, cls)
            -- items still loading: no number yet, rather than a wrong one (it's counted again shortly)
            -- an item the server never sends stops the wait after a few tries
            local loading = (missA or 0) > 0 or (missB or 0) > 0
            if loading then out.tries = (out.tries or 0) + 1 else out.tries = 0 end
            if loading and out.tries > 8 then loading = false end
            if loading and not out.retry then
                out.retry = true
                C_Timer.After(1, function() out.retry = nil if left:IsVisible() then out.Update() end end)
            end
            nowNum:SetText(mine and (loading and "..." or gsA) or "-")
            planNum:SetText(loading and "..." or gsB)
            if mine and not loading and gsA > 0 and gsB ~= gsA then
                gainTag:SetText(("%+d"):format(math.floor(gsB - gsA + 0.5)))
                gainTag:SetTextColor(RGB(gsB > gsA and C.good or C.bad))
            else
                gainTag:SetText("")
            end
            -- a fixed list for the spec: its main stat and stamina first, then what matters for it
            local list = {}
            local owner = api.view() and Plan.Owner(api.view())
            local cls = owner and owner.class or select(2, UnitClass("player"))
            if Ench then
                list[1] = { st = { id = "ENCH", label = L.ENCH_ROW }, a = enchantPoints(worn, wornEnch, cls),
                    b = enchantPoints(planSet, planEnch, cls), w = 1, accent = true }
            end
            for _, id in ipairs(Measure.ShowStats(cls, Plan.SpecOf(api.view()), weights)) do
                local st = Measure.BY_ID[id]
                if st then
                    list[#list + 1] = { st = st, a = a[id] or 0, b = b[id] or 0, w = weights[id] or 0 }
                end
            end
            local room = math.max(0, math.floor((hL - TOP - 8) / ROW_H))
            local shown = 0
            for i, e in ipairs(list) do
                if i > room then break end
                shown = i
                local r = row(i)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 8, -(TOP + (i - 1) * ROW_H))
                r:SetPoint("RIGHT", -8, 0)
                r.bg:SetColorTexture(RGB(C.field, i % 2 == 1 and 0.5 or 0.2))
                local pct = e.st.pct or e.st.id == "DPS"
                local function fmt(v) return pct and ("%.1f"):format(v) or tostring(math.floor(v + 0.5)) end
                r.name:SetText(e.st.label)
                r.name:SetTextColor(RGB(e.accent and C.accent or C.text))
                r.now:SetText(mine and fmt(e.a) or "-")
                r.plan:SetText(fmt(e.b))
                local d = e.b - e.a
                if mine and math.abs(d) >= 0.05 then
                    r.diff:SetText((d > 0 and "+" or "") .. fmt(d))
                    r.diff:SetTextColor(RGB(d > 0 and C.good or C.bad))
                else
                    r.diff:SetText("")
                end
                r:Show()
            end
            for i = shown + 1, #rows do rows[i]:Hide() end
            colNow:SetShown(shown > 0)
            colPlan:SetShown(shown > 0)
        end
        if R1:IsShown() then
            local have, total = 0, 0
            for _, g in ipairs(Plan.GROUPS) do
                if not g.optional then
                    local picks = Plan.ItemsIn(g, api.view())
                    for i = 1, #g.slots do
                        total = total + 1
                        local id = picks[i]
                        local st = id and mine and Plan.State(g, id)
                        if st == "equipped" or st == "owned" then have = have + 1 end
                    end
                end
            end
            if Plan.TwoHanded(Plan.ActivePicks(api.view())) then total = total - 1 end
            -- Another character's collection is private.
            got:SetText(mine and L.PLAN_FIT_GOT:format(have, total) or "")
            fill:SetWidth(math.max(0.01, (track:GetWidth() or 0) * (total > 0 and have / total or 0)))
            fill:SetShown(have > 0)
            local found = {}
            if mine then
                for _, g in ipairs(Plan.GROUPS) do
                    local picks = Plan.ItemsIn(g, api.view())
                    local base
                    for idx = 1, #g.slots do
                        local id = Plan.SlotPick and Plan.SlotPick(g, idx, api.view()) or picks[idx]
                        if id and Plan.State(g, id) == "missing" then
                            if not base then
                                base = math.huge
                                for _, slot in ipairs(g.slots) do
                                    local w = GetInventoryItemID("player", slot)
                                    local v = w and Measure.ItemValue(w, weights) or 0
                                    if w and Ench then v = v + Ench.Value(wornEnch[slot], weights, w, slot) end
                                    if v < base then base = v end
                                end
                            end
                            local v = Measure.ItemValue(id, weights) or 0
                            if Ench then v = v + Ench.Value(Ench.Planned(g, idx, api.view()), weights, id, g.slots[idx]) end
                            if v > base then found[#found + 1] = { g = g, i = idx, id = id, gain = v - base, base = base } end
                        end
                    end
                end
            end
            table.sort(found, function(x, y)
                if x.gain ~= y.gain then return x.gain > y.gain end
                return x.id < y.id
            end)
            local room = math.max(0, math.floor((hR - UP_TOP - 6) / (UP_H + 3)))
            local count = math.min(room, #found)
            for k = 1, count do
                local e = found[k]
                local r = upRow(k)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 8, -(UP_TOP + (k - 1) * (UP_H + 3)))
                r:SetPoint("RIGHT", -8, 0)
                r.group, r.index, r.itemID = e.g, e.i, e.id
                local name, _, q = C_Item.GetItemInfo(e.id)
                local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
                r.icon:SetTexture(C_Item.GetItemIconByID(e.id) or 134400)
                r.name:SetText(name or "...")
                if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(RGB(C.white)) end
                r.slot:SetText(Plan.SlotName(e.g))
                -- points, like everywhere else in the BiS Manager
                local pts = math.floor(e.gain + 0.5)
                r.gain:SetText(pts > 0 and ("+" .. pts) or "")
                r:Show()
            end
            for k = count + 1, #ups do ups[k]:Hide() end
            upsNone:SetShown(mine and #found == 0)
        end
    end
    FDJ:On("PLAYER_EQUIPMENT_CHANGED", function() if left:IsVisible() then out.Update() end end)
    -- your worn items may still be loading just after login: count them again shortly
    left:HookScript("OnShow", function()
        C_Timer.After(1.5, function() if left:IsVisible() then out.Update() end end)
    end)
    return out
end
