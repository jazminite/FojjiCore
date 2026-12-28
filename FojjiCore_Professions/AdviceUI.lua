local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local A, AH, PG = Addon.ProfAdvice, Addon.Auctions, Addon.ProfGuide
if not (A and AH and PG) then return end

-- The Bags tab: everything you hold, grouped by what to do with it, with the reason for each; and
-- the Sell button beside a merchant's window. Laid out as the Tweaks page is: a banner, then
-- sections with a heading and one muted panel of rows.
local K = Addon.UIKit
local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local DIM = "|cffa3a8b1"
local TICK = Addon.UIKit.InlineTick
local CROSS = Addon.UIKit.InlineCross
local ORDER = { "VENDOR", "AUCTION", "DISENCHANT", "CHECK", "KEEP" }
local TILE = { VENDOR = "Vendor", AUCTION = "Auction", DISENCHANT = "Disenchant", CHECK = "Check", KEEP = "Keep" }
local HEAD = { VENDOR = "Sell to a vendor", AUCTION = "Sell on the auction house", DISENCHANT = "Disenchant",
    CHECK = "Check first", KEEP = "Keep" }
local PAD, HEAD_H, ROW_H, GAP = 16, 32, 42, 14

local function money(c) return AH.Money(c) end
local function qname(name, quality)
    local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[quality or 1]
    local hex = type(c) == "table" and type(c.hex) == "string" and c.hex or "|cffffffff"
    return hex .. name .. "|r"
end
local function items(n) return n == 1 and "1 item" or (n .. " items") end
local function rowKey(r)
    return table.concat({ r.id, r.where or "", r.verdict, r.part and "p" or "", r.bound and "b" or "", A.Suffix(r.link) or 0 }, ":")
end
local function tooltipOn() return Addon.Tooltips and Addon.Tooltips.IsOn("sellAdvice") or false end
local function tint(tex, name, alpha)
    K.paint(function() local r, g, b = K.C(name) tex:SetVertexColor(r, g, b, alpha or 1) end)
end
local function folds()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profAdvice = FojjiCoreDB.profAdvice or {}
    FojjiCoreDB.profAdvice.fold = FojjiCoreDB.profAdvice.fold or {}
    return FojjiCoreDB.profAdvice.fold
end
local function lines(text, size, room) return math.max(1, math.ceil(K.TextWidth(text or "", size) / math.max(40, room))) end

-- a panel with the banner's wash and accent line
local function dressBanner(f)
    K.Surface(f, "panel", 0.97, "borderDim")
    if f.SetClipsChildren then f:SetClipsChildren(true) end
    f.wash = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.wash:SetTexture(TEX .. "grad-h", nil, nil, "TRILINEAR")
    f.wash:SetPoint("TOPLEFT")
    f.wash:SetPoint("BOTTOMLEFT")
    f.wash:SetWidth(420)
    tint(f.wash, "accent", 0.10)
    f.line = f:CreateTexture(nil, "ARTWORK", nil, 5)
    f.line:SetTexture(TEX .. "grad-h", nil, nil, "TRILINEAR")
    f.line:SetPoint("BOTTOMLEFT", 1, 1)
    f.line:SetPoint("BOTTOMRIGHT", -1, 1)
    Addon.UIKit.PixelLine(f.line)
    tint(f.line, "accent", 0.9)
    if Addon.Native and f.nativeGroup then f.wash:Hide() end
end

-- A scrolling column of sections. Section(title, sum, foldKey) starts one; Row{...} adds a row to
-- it; Banner(...) puts a banner above them. Rows are as tall as their text needs, never less than
-- rowH, and nothing in them is shortened.
local function Sections(parent, kit, rowH)
    local scroll = (kit and kit.Scroll or K.ScrollFrame)(parent)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(400, 10)
    scroll:SetScrollChild(body)
    local S = { scroll = scroll, body = body, cards = {}, rows = {}, nCards = 0, nRows = 0, y = 0, rowH = rowH or ROW_H }
    scroll:HookScript("OnSizeChanged", function(_, w) body:SetWidth(w) end)
    function S:Width()
        local w = scroll:GetWidth()
        if not w or w < 80 then w = 400 end
        return w
    end
    local function finish()
        local c = S.cur
        if not c then return end
        S.cur = nil
        local open = not c.folded and c.hostH > 0
        c.host:SetShown(open)
        c.rule:SetShown(not open and c.titled)
        if open then c.host:SetHeight(c.hostH) end
        local h = (c.titled and HEAD_H or 0) + (open and c.hostH or 0)
        c:SetHeight(math.max(1, h))
        S.y = S.y + h + (open and GAP or 0)
    end
    function S:Clear()
        self.cur, self.nCards, self.nRows, self.y = nil, 0, 0, 0
        if self.banner then self.banner:Hide() end
    end
    function S:Banner(icon, title, sub, item)
        local b = self.banner
        if not b then
            b = CreateFrame("Frame", nil, body)
            dressBanner(b)
            b.disc = CreateFrame("Frame", nil, b)
            b.disc:SetSize(38, 38)
            b.disc:SetPoint("LEFT", PAD, 0)
            local edge = K.solid(b.disc:CreateTexture(nil, "ARTWORK", nil, 1), "accent", 0.65)
            edge:SetAllPoints()
            b.icon = b.disc:CreateTexture(nil, "ARTWORK", nil, 3)
            b.icon:SetPoint("TOPLEFT", 1, -1)
            b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
            Addon.UIKit.Crop(b.icon)
            b.title = K.T(b, 16, "white")
            b.title:SetWordWrap(true)
            b.sub = K.T(b, 11, "dim")
            b.sub:SetWordWrap(true)
            b.disc:EnableMouse(true)
            b.disc:SetScript("OnEnter", function(self)
                if b.item and GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(b.item)
                    GameTooltip:Show()
                end
            end)
            b.disc:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            if Addon.ShiftLinkItem then Addon.ShiftLinkItem(b.disc, function() return b.item end) end
            self.banner = b
        end
        b.item = item
        local w = self:Width()
        local room = w - PAD - 38 - 14 - PAD
        local tl, sl = lines(title, 16, room), (sub and sub ~= "") and lines(sub, 11, room) or 0
        local textH = tl * 20 + (sl > 0 and (4 + sl * 14) or 0)
        local h = math.max(64, textH + 24)
        b.icon:SetTexture(icon or 134400)
        b.title:ClearAllPoints()
        b.title:SetPoint("TOPLEFT", PAD + 38 + 14, -math.floor((h - textH) / 2))
        b.title:SetWidth(room)
        b.title:SetText(title)
        b.sub:ClearAllPoints()
        b.sub:SetPoint("TOPLEFT", b.title, "TOPLEFT", 0, -(tl * 20 + 4))
        b.sub:SetWidth(room)
        b.sub:SetText(sub or "")
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -self.y)
        b:SetPoint("RIGHT", body, "RIGHT", 0, 0)
        b:SetHeight(h)
        b:Show()
        self.y = self.y + h + GAP
        return b
    end
    -- title nil: a panel with no heading. foldKey nil: it can't be folded.
    function S:Section(title, sum, foldKey, rgb)
        finish()
        self.nCards = self.nCards + 1
        local c = self.cards[self.nCards]
        if not c then
            c = CreateFrame("Frame", nil, body)
            c.title = K.T(c, 13, "accent")
            c.title:SetPoint("LEFT", c, "TOPLEFT", PAD, -HEAD_H / 2)
            c.sum = K.T(c, 11, "dim", "RIGHT")
            c.host = CreateFrame("Frame", nil, c)
            c.host:SetPoint("BOTTOMLEFT")
            c.host:SetPoint("BOTTOMRIGHT")
            K.Surface(c.host, "panel", 0.97, "borderDim")
            c.rule = c:CreateTexture(nil, "ARTWORK")
            c.rule:SetTexture(WHITE)
            K.PixelLine(c.rule)
            c.rule:SetPoint("BOTTOMLEFT")
            c.rule:SetPoint("BOTTOMRIGHT")
            tint(c.rule, "borderDim", 1)
            c.head = CreateFrame("Button", nil, c)
            c.head:SetPoint("TOPLEFT")
            c.head:SetPoint("TOPRIGHT")
            c.head:SetHeight(HEAD_H)
            c.head:SetFrameLevel(c:GetFrameLevel() + 5)
            c.chev = K.Glyph(c.head, "icon-chevron-down", 12, "dim")
            c.chev:SetPoint("RIGHT", -PAD, 0)
            c.head:SetScript("OnEnter", function()
                if not c.foldKey then return end
                c.chev:SetColorName("white")
                c.title:SetTextColor(1, 1, 1)
            end)
            c.head:SetScript("OnLeave", function()
                c.chev:SetColorName("dim")
                if c.rgb then c.title:SetTextColor(c.rgb[1], c.rgb[2], c.rgb[3]) else c.title:SetTextColor(K.C("accent")) end
            end)
            c.head:SetScript("OnClick", function()
                if not c.foldKey then return end
                folds()[c.foldKey] = not c.folded or nil
                if S.onFold then S.onFold() end
            end)
            self.cards[self.nCards] = c
        end
        c.titled, c.foldKey, c.rgb = title ~= nil, foldKey, rgb
        c.folded = foldKey ~= nil and folds()[foldKey] == true
        c.hostH, c.first = 0, true
        c.title:SetText(title or "")
        if rgb then c.title:SetTextColor(rgb[1], rgb[2], rgb[3]) else c.title:SetTextColor(K.C("accent")) end
        c.title:SetShown(c.titled)
        c.head:SetShown(c.titled)
        c.head:EnableMouse(foldKey ~= nil)
        c.chev:SetShown(foldKey ~= nil)
        c.chev:SetTexture(TEX .. (c.folded and "icon-chevron-right" or "icon-chevron-down"))
        c.sum:ClearAllPoints()
        c.sum:SetPoint("RIGHT", c, "TOPRIGHT", -(PAD + (foldKey and 20 or 0)), -HEAD_H / 2)
        c.sum:SetText(sum or "")
        c.sum:SetShown(c.titled)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", 0, -self.y)
        c:SetPoint("RIGHT", body, "RIGHT", 0, 0)
        c:Show()
        self.cur = c
        return c
    end
    local function newRow()
        local r = CreateFrame("Button", nil, body)
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hl:SetTexture(TEX .. "grad-h", nil, nil, "TRILINEAR")
        r.hl:SetAllPoints()
        r.hl:SetVertexColor(1, 1, 1, 0)
        r.tick = r:CreateTexture(nil, "ARTWORK")
        r.tick:SetTexture(WHITE)
        r.tick:SetPoint("TOPLEFT", 0, -9)
        r.tick:SetPoint("BOTTOMLEFT", 0, 9)
        r.tick:SetWidth(2)
        tint(r.tick, "accent", 1)
        r.tick:Hide()
        r.div = r:CreateTexture(nil, "ARTWORK")
        r.div:SetTexture(WHITE)
        K.PixelLine(r.div)
        r.div:SetPoint("TOPLEFT", 1, 0)
        r.div:SetPoint("TOPRIGHT", -1, 0)
        tint(r.div, "borderDim", 0.7)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.Crop(r.icon)
        r.name = K.T(r, 13, "text")
        r.name:SetWordWrap(true)
        r.sub = K.T(r, 11, "dim")
        r.sub:SetWordWrap(true)
        r.value = K.T(r, 12, "white", "RIGHT")
        local function paint(self)
            local on = self.selected or (self.hover and self.live)
            self.hl:SetVertexColor(1, 1, 1, self.selected and 0.09 or (on and 0.045 or 0))
            self.tick:SetShown(on and true or false)
        end
        r.Paint = paint
        r:SetScript("OnEnter", function(self)
            self.hover = true
            paint(self)
            if self.item and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.item)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            self.hover = nil
            paint(self)
            if GameTooltip then GameTooltip:Hide() end
        end)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnClick", function(self, button)
            if self.item and Addon.IsLinkClick and Addon.IsLinkClick(button) then return end
            if self.onClick then self.onClick(button, self) end
        end)
        if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.item end) end
        return r
    end
    -- o: icon, text, sub, right, rightW, item, onClick, selected, button, onButton, small
    function S:Row(o)
        local c = self.cur
        if not c or c.folded then return nil end
        self.nRows = self.nRows + 1
        local r = self.rows[self.nRows]
        if not r then
            r = newRow()
            self.rows[self.nRows] = r
        end
        local w = self:Width()
        local size = o.small and 12 or 13
        K.setFont(r.name, size)
        local x = PAD
        local isz = o.small and 18 or 24
        r.icon:SetShown(o.icon ~= nil)
        if o.icon then
            r.icon:SetTexture(o.icon)
            r.icon:SetSize(isz, isz)
            x = x + isz + 12
        end
        local rightW = 0
        if r.btn then r.btn:Hide() end
        if o.button then
            if not r.btn then
                r.btn = K.Button(r, "", 80, 24)
                K.setFont(r.btn.label, 12)
            end
            r.btn:Show()
            rightW = K.TextWidth(o.button, 12) + 28
            r.btn.label:SetText(o.button)
            r.btn:SetWidth(rightW)
            r.btn:ClearAllPoints()
            r.btn:SetPoint("RIGHT", -PAD, 0)
            r.btn:SetScript("OnClick", o.onButton)
            r.value:SetText("")
        else
            local right = o.right or ""
            if right ~= "" then rightW = math.max(o.rightW or 0, K.TextWidth(right, 12) + 2) end
            r.value:ClearAllPoints()
            r.value:SetPoint("RIGHT", -PAD, 0)
            r.value:SetWidth(math.max(1, rightW))
            r.value:SetText(right)
        end
        local room = w - x - PAD - (rightW > 0 and (rightW + 14) or 0)
        local text, sub = o.text or "", o.sub
        local tl = text ~= "" and lines(text, size, room) or 0
        local sl = (sub and sub ~= "") and lines(sub, 11, room) or 0
        local lineH = size + 4
        local textH = tl * lineH + ((tl > 0 and sl > 0) and 3 or 0) + sl * 14
        local h = math.max(self.rowH, textH + 18)
        local top = math.floor((h - textH) / 2)
        r.name:ClearAllPoints()
        r.name:SetPoint("TOPLEFT", x, -top)
        r.name:SetWidth(math.max(40, room))
        r.name:SetText(text)
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", x, -(top + tl * lineH + (tl > 0 and 3 or 0)))
        r.sub:SetWidth(math.max(40, room))
        r.sub:SetText(sub or "")
        r.sub:SetShown(sl > 0)
        r.icon:ClearAllPoints()
        r.icon:SetPoint("LEFT", PAD, 0)
        r.item, r.onClick, r.selected = o.item, o.onClick, o.selected and true or false
        r.live = o.onClick ~= nil or o.item ~= nil
        r.hover = nil
        r:EnableMouse(r.live)
        r:Paint()
        r.div:SetShown(not c.first)
        c.first = false
        r:SetParent(c.host)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", c.host, "TOPLEFT", 0, -c.hostH)
        r:SetPoint("RIGHT", c.host, "RIGHT", 0, 0)
        r:SetHeight(h)
        r:Show()
        c.hostH = c.hostH + h
        return r
    end
    function S:Done()
        finish()
        for i = self.nCards + 1, #self.cards do self.cards[i]:Hide() end
        for i = self.nRows + 1, #self.rows do self.rows[i]:Hide() end
        body:SetHeight(math.max(10, self.y + 4))
    end
    return S
end

-- the settings: sections of rows, a switch or a slider on the right of each
local settings
local function buildSettings(host)
    local pop = CreateFrame("Frame", "FojjiCoreProfAdviceSettings", host)
    pop:SetFrameStrata("FULLSCREEN_DIALOG")
    pop:SetToplevel(true)
    pop:EnableMouse(true)
    K.Surface(pop, "frame", 0.98, "border")
    pop:Hide()
    if UISpecialFrames then tinsert(UISpecialFrames, "FojjiCoreProfAdviceSettings") end
    local outside = CreateFrame("Frame")
    local watching = pcall(outside.RegisterEvent, outside, "GLOBAL_MOUSE_DOWN")
    if watching then outside:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
    outside:SetScript("OnEvent", function()
        if pop:IsShown() and not pop:IsMouseOver() and not (pop.owner and pop.owner:IsMouseOver()) then pop:Hide() end
    end)
    pop:SetScript("OnShow", function(self)
        local lvl = self:GetFrameLevel()
        for _, kid in ipairs({ self:GetChildren() }) do kid:SetFrameLevel(lvl + 2) end
        if watching then outside:RegisterEvent("GLOBAL_MOUSE_DOWN") end
        self:Paint()
    end)
    pop:SetScript("OnHide", function() if watching then outside:UnregisterEvent("GLOBAL_MOUSE_DOWN") end end)

    local SLIDER_W = 210
    local EDGE = 12
    local width, y = 0, -4
    local rows, panel = {}, nil
    local function section(title)
        local t = K.T(pop, 13, "accent")
        t:SetPoint("LEFT", pop, "TOPLEFT", EDGE + PAD, y - HEAD_H / 2)
        t:SetText(title)
        y = y - HEAD_H
        panel = CreateFrame("Frame", nil, pop)
        panel:SetPoint("TOPLEFT", EDGE, y)
        panel:SetPoint("RIGHT", -EDGE, 0)
        K.Surface(panel, "panel", 0.97, "borderDim")
        panel.n = 0
    end
    local function row(label, ctlW)
        local r = CreateFrame("Button", nil, panel)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 0, -panel.n * ROW_H)
        r:SetPoint("RIGHT")
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hl:SetTexture(TEX .. "grad-h", nil, nil, "TRILINEAR")
        r.hl:SetAllPoints()
        r.hl:SetVertexColor(1, 1, 1, 0)
        r:SetScript("OnEnter", function(self) self.hl:SetVertexColor(1, 1, 1, 0.045) end)
        r:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0) end)
        if panel.n > 0 then
            local div = r:CreateTexture(nil, "ARTWORK")
            div:SetTexture(WHITE)
            K.PixelLine(div)
            div:SetPoint("TOPLEFT", 1, 0)
            div:SetPoint("TOPRIGHT", -1, 0)
            tint(div, "borderDim", 0.7)
        end
        r.label = K.T(r, 13, "text")
        r.label:SetPoint("LEFT", PAD, 0)
        r.label:SetText(label)
        panel.n = panel.n + 1
        panel:SetHeight(panel.n * ROW_H)
        y = y - ROW_H
        width = math.max(width, PAD + K.TextWidth(label, 13) + 16 + ctlW + PAD)
        rows[#rows + 1] = r
        return r
    end
    local function switch(label, get, set)
        local r = row(label, 34)
        local sw = K.Switch(r, function(v)
            set(v)
            r.label:SetColorName(v and "white" or "text")
        end)
        sw:SetPoint("RIGHT", -PAD, 0)
        r:SetScript("OnClick", function() sw:Click() end)
        r.refresh = function()
            local on = get() and true or false
            sw:SetValue(on)
            r.label:SetColorName(on and "white" or "text")
        end
    end
    local function slider(label, values, text, get, set)
        local r = row(label, SLIDER_W)
        local names = {}
        for i, v in ipairs(values) do names[i] = text(v) end
        local sl
        sl = K.StepSlider(r, SLIDER_W, function(i)
            set(values[i])
            r.refresh()
        end)
        sl.textFor = function(i) return names[i] end
        sl:FitBox(names)
        sl:SetPoint("RIGHT", -PAD, 0)
        r.refresh = function()
            local at, cur = 1, get()
            for i, v in ipairs(values) do if v == cur then at = i end end
            sl:Set(#values, at, names[at], true)
        end
    end
    section("Where advice shows")
    switch("Sell button at merchants", function() return A.Get("merchant") end, function(v) A.Set("merchant", v) end)
    if Addon.Tooltips then
        switch("Advice line on the tooltips of bag items", tooltipOn, function(v) Addon.Tooltips.Set("sellAdvice", v) if v then A.Warm() end end)
    end
    y = y - 6
    section("What to keep")
    switch("Materials for your levelling routes", function() return A.Get("keepRoute") end, function(v) A.Set("keepRoute", v) end)
    switch("Materials for recipes you can still level on", function() return A.Get("keepKnown") end, function(v) A.Set("keepKnown", v) end)
    y = y - 6
    section("How to sell")
    switch("Suggest disenchanting when one of your characters can", function() return A.Get("disenchant") end, function(v) A.Set("disenchant", v) end)
    local margins, floors = {}, {}
    for v = 0, 100, 5 do margins[#margins + 1] = v end
    for _, v in ipairs({ 0, 1, 2, 3, 5, 10, 20, 50, 100 }) do floors[#floors + 1] = v * 100 end
    slider("Auction only when it beats a vendor by", margins, function(v) return v .. "%" end,
        function() return A.Get("margin") end, function(v) A.Set("margin", v) end)
    slider("and the whole stack gains at least", floors, function(v) return math.floor(v / 100) .. " silver" end,
        function() return A.Get("floor") end, function(v) A.Set("floor", v) end)
    local reset = K.Button(pop, "Defaults", K.TextWidth("Defaults", 12) + 30, 26)
    K.setFont(reset.label, 12)
    reset:SetPoint("TOPLEFT", EDGE, y - 12)
    reset:SetScript("OnClick", function()
        for _, key in ipairs({ "merchant", "keepRoute", "keepKnown", "disenchant", "margin", "floor" }) do A.Set(key, A.Default(key)) end
        if Addon.Tooltips then Addon.Tooltips.Set("sellAdvice", false) end
        pop:Paint()
    end)
    local done = K.Button(pop, "Done", K.TextWidth("Done", 12) + 36, 26, "primary")
    K.setFont(done.label, 12)
    done:SetPoint("TOPRIGHT", -EDGE, y - 12)
    done:SetScript("OnClick", function() pop:Hide() end)
    pop:SetSize(width + EDGE * 2, -y + 12 + 26 + EDGE)
    function pop:Paint() for _, r in ipairs(rows) do r.refresh() end end
    return pop
end
local function toggleSettings(owner)
    local host = owner:GetParent()
    if not settings then settings = buildSettings(host) end
    if settings:IsShown() and settings.owner == owner then settings:Hide() return end
    settings.owner = owner
    settings:SetParent(host)
    settings:SetFrameStrata("FULLSCREEN_DIALOG")
    settings:ClearAllPoints()
    settings:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -4)
    settings:Show()
end

function Addon.CreateBagsPage(view, kit)
    local st = { bank = false, query = "", only = nil }
    FojjiCoreDB = FojjiCoreDB or {}
    if FojjiCoreDB.profAdvice and FojjiCoreDB.profAdvice.bank then st.bank = true end

    -- the banner: a cell for each verdict, how many and what they come to. A click shows only that one.
    local strip = CreateFrame("Frame", nil, view)
    strip:SetPoint("TOPLEFT", 0, -56)
    strip:SetPoint("RIGHT", view, "RIGHT", -18, 0)
    strip:SetHeight(56)
    dressBanner(strip)
    local tiles = {}
    for i, v in ipairs(ORDER) do
        local c = CreateFrame("Button", nil, strip)
        c.v = v
        local rgb = A.RGB[v]
        c.on = c:CreateTexture(nil, "BACKGROUND", nil, 2)
        c.on:SetTexture(WHITE)
        c.on:SetAllPoints()
        tint(c.on, "accent", 0.14)
        c.on:Hide()
        c.under = c:CreateTexture(nil, "ARTWORK", nil, 6)
        c.under:SetTexture(WHITE)
        c.under:SetPoint("BOTTOMLEFT", 0, 1)
        c.under:SetPoint("BOTTOMRIGHT", 0, 1)
        c.under:SetHeight(2)
        tint(c.under, "accent", 1)
        c.under:Hide()
        c.hl = c:CreateTexture(nil, "BACKGROUND", nil, 3)
        c.hl:SetTexture(WHITE)
        c.hl:SetAllPoints()
        c.hl:SetVertexColor(1, 1, 1, 0)
        c.bar = c:CreateTexture(nil, "ARTWORK")
        c.bar:SetTexture(WHITE)
        c.bar:SetSize(3, 13)
        c.bar:SetPoint("TOPLEFT", PAD, -10)
        c.bar:SetVertexColor(rgb[1], rgb[2], rgb[3], 1)
        c.name = K.T(c, 12, "text")
        c.name:SetPoint("LEFT", c.bar, "RIGHT", 8, 0)
        c.name:SetText(TILE[v])
        c.name:SetTextColor(rgb[1], rgb[2], rgb[3])
        c.count = K.T(c, 11, "dim", "RIGHT")
        c.count:SetPoint("TOPRIGHT", -PAD, -11)
        c.value = K.T(c, 13, "white")
        c.value:SetPoint("BOTTOMLEFT", PAD, 10)
        if i > 1 then
            c.div = c:CreateTexture(nil, "ARTWORK")
            c.div:SetTexture(WHITE)
            K.PixelLine(c.div, true)
            c.div:SetPoint("TOPLEFT", 0, -10)
            c.div:SetPoint("BOTTOMLEFT", 0, 10)
            tint(c.div, "borderDim", 0.9)
        end
        c:SetScript("OnClick", function()
            st.only = st.only ~= v and v or nil
            if st.only then folds()["list" .. v] = nil end
            st.selKey = nil
            view.refresh()
        end)
        c:SetScript("OnEnter", function(self) self.hl:SetVertexColor(1, 1, 1, 0.04) end)
        c:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0) end)
        tiles[i] = c
    end
    local function layoutTiles()
        local w = (strip:GetWidth() or 600) - 2
        local cw = math.floor(w / #tiles)
        for i, c in ipairs(tiles) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 1 + (i - 1) * cw, -1)
            c:SetSize(math.max(40, cw), strip:GetHeight() - 2)
        end
    end
    strip:SetScript("OnSizeChanged", layoutTiles)

    local seg = K.Segmented(view, { "Bags", "Bags and bank" }, function(v)
        st.bank = v == 2
        FojjiCoreDB.profAdvice = FojjiCoreDB.profAdvice or {}
        FojjiCoreDB.profAdvice.bank = st.bank or nil
        view.refresh()
    end)
    seg:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -GAP)
    seg:SetWidth(2 * (K.TextWidth("Bags and bank", 12) + 30))
    seg:SetHeight(28)
    for _, b in ipairs(seg.buttons or {}) do if b.t then K.setFont(b.t, 12) end end
    seg:SetValue(st.bank and 2 or 1)
    local search = K.Search(view, 220, function(text) st.query = (text or ""):lower() if view.refresh then view.refresh() end end)
    search:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT", 0, -GAP)
    search:SetHeight(28)
    local gear = K.Button(view, "Settings", K.TextWidth("Settings", 12) + 46, 28, nil, "icon-gear")
    K.setFont(gear.label, 12)
    gear:SetPoint("RIGHT", search, "LEFT", -8, 0)
    gear:SetScript("OnClick", function(self) toggleSettings(self) end)
    local info = K.T(view, 10, "dim", "LEFT", true)
    info:SetPoint("LEFT", seg, "RIGHT", 14, 0)
    info:SetPoint("RIGHT", gear, "LEFT", -14, 0)
    info:SetWordWrap(false)

    local listHost = CreateFrame("Frame", nil, view)
    listHost:SetPoint("TOPLEFT", seg, "BOTTOMLEFT", 0, -6)
    listHost:SetPoint("BOTTOMLEFT", 0, 0)
    listHost:SetWidth(460)
    local detailHost = CreateFrame("Frame", nil, view)
    local back = K.Button(detailHost, "Back", K.TextWidth("Back", 12) + 30, 24)
    K.setFont(back.label, 12)
    back:SetPoint("BOTTOMLEFT", 0, 6)
    back:Hide()
    local list = Sections(listHost, kit, 34)
    list.scroll:SetPoint("TOPLEFT", 0, 0)
    list.scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    local det = Sections(detailHost, kit, 32)
    det.scroll:SetPoint("TOPLEFT", 0, -8)
    det.scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    back:SetScript("OnClick", function() st.selKey = nil view.refresh() end)
    list.onFold = function() view.refresh() end
    -- in a narrow window the list and the detail take turns, as on Browse
    local function layoutPanes()
        local w = view:GetWidth() or 800
        local narrow = w < 640
        local picked = st.selKey ~= nil
        detailHost:ClearAllPoints()
        if narrow then
            listHost:SetWidth(math.max(200, w - 18))
            listHost:SetShown(not picked)
            detailHost:SetPoint("TOPLEFT", seg, "BOTTOMLEFT", 0, -6)
            detailHost:SetPoint("BOTTOMRIGHT", -18, 0)
            detailHost:SetShown(picked)
            back:SetShown(picked)
            det.scroll:SetPoint("BOTTOMRIGHT", -12, 38)
        else
            det.scroll:SetPoint("BOTTOMRIGHT", -12, 0)
            listHost:SetWidth(math.max(340, math.floor(w * 0.56)))
            listHost:Show()
            detailHost:SetPoint("TOPLEFT", listHost, "TOPRIGHT", 14, 0)
            detailHost:SetPoint("BOTTOMRIGHT", -18, 0)
            detailHost:Show()
            back:Hide()
        end
    end
    view:HookScript("OnSizeChanged", layoutPanes)

    -- the Auction section's heading carries a small export button, as the shopping list does
    local exportB = CreateFrame("Button", nil, list.body)
    exportB:SetSize(19, 18)
    exportB.icon = exportB:CreateTexture(nil, "ARTWORK")
    exportB.icon:SetSize(13, 13)
    exportB.icon:SetPoint("CENTER")
    exportB.icon:SetTexture(K.TEX .. "icon-export")
    exportB.icon:SetVertexColor(K.C("dim"))
    exportB:SetScript("OnEnter", function(self) self.icon:SetVertexColor(K.C("accent")) end)
    exportB:HookScript("OnLeave", function(self) self.icon:SetVertexColor(K.C("dim")) end)
    K.Tip(exportB, "Export for Auctionator")
    exportB:Hide()

    local shown = {}
    local function showSummary(groups)
        local n = 0
        for _, v in ipairs(ORDER) do if not st.only or st.only == v then n = n + #groups[v] end end
        det:Banner("Interface\\Icons\\INV_Misc_Bag_08", st.bank and "Your bags and bank" or "Your bags", items(n) .. " with advice")
        local ranked, gross = {}, 0
        for _, v in ipairs({ "AUCTION", "DISENCHANT" }) do
            if not st.only or st.only == v then
                for _, r in ipairs(groups[v]) do
                    local a = r.advice
                    if a.vendor and r.value and r.value > a.vendor then
                        local gain = r.value - a.vendor
                        gross = gross + gain
                        ranked[#ranked + 1] = { r = r, gain = gain }
                    end
                end
            end
        end
        if #ranked > 0 then
            table.sort(ranked, function(x,y)
                if x.gain ~= y.gain then return x.gain > y.gain end
                return x.r.name < y.r.name
            end)
            det:Section("Extra over vendor", "|cff66dd77+|r" .. money(gross))
            for i = 1, math.min(5, #ranked) do
                local x = ranked[i]
                local r = x.r
                det:Row({ icon = PG.ItemIcon(r.id), text = qname(r.name, r.quality),
                    right = "|cff66dd77+|r" .. money(x.gain), item = r.id, small = true,
                    onClick = function() st.selKey = rowKey(r) view.refresh() end })
            end
        end
        if #groups.CHECK > 0 and (not st.only or st.only == "CHECK") then
            det:Section("Check first", items(#groups.CHECK))
            for i = 1, math.min(3, #groups.CHECK) do
                local r = groups.CHECK[i]
                det:Row({ icon = PG.ItemIcon(r.id), text = qname(r.name, r.quality), item = r.id, small = true,
                    sub = r.advice.why, onClick = function() st.selKey = rowKey(r) view.refresh() end })
            end
        end
        det:Section("Prices")
        if AH.UseTSM and AH.UseTSM() then
            det:Row({ text = "Source", right = "TradeSkillMaster", small = true })
        elseif AH.AuctionatorLatest and AH.AuctionatorLatest() then
            det:Row({ text = "Auctionator import", right = AH.Ago(AH.AuctionatorLatest()), small = true })
        else
            det:Row({ text = "Last auction scan", right = AH.Ago(AH.LastScan()), small = true })
        end
        det:Row({ text = "Auction must beat a vendor by", right = (A.Get("margin") or 0) .. "%", small = true })
        det:Row({ text = "and gain at least", right = money(A.Get("floor") or 0), small = true })
        det:Done()
    end
    local function showDetail(groups)
        det:Clear()
        local r = st.selKey and shown[st.selKey]
        if not r then
            if st.selKey then st.selKey = nil layoutPanes() end
            showSummary(groups)
            return
        end
        local a = r.advice
        det:Banner(PG.ItemIcon(r.id), qname(r.name, r.quality),
            A.COLOR[a.verdict] .. A.LABEL[a.verdict] .. "|r" .. (r.count > 1 and (DIM .. "   " .. r.count .. " of them|r") or ""), r.id)
        det:Section("Details")
        if r.part then det:Row({ text = "More than you need.", small = true }) end
        if a.why and a.why ~= "" then det:Row({ text = "|cffffffff" .. a.why .. "|r", small = true }) end
        for _, note in ipairs(a.notes or {}) do det:Row({ text = DIM .. note .. "|r", small = true }) end
        if r.where == "bank" then det:Row({ text = DIM .. "In your bank, as it was when you last opened it.|r", small = true }) end

        det:Section("Value")
        local function fact(label, value, chosen)
            det:Row({ text = label, right = value, small = true, selected = chosen })
        end
        fact("Vendor", a.vendor and money(a.vendor) or (DIM .. "won't buy it|r"), a.verdict == "VENDOR")
        if a.verdict ~= "KEEP" then
            fact("Auction house, after the 5% cut", a.auction and money(a.auction) or (DIM .. (r.bound and "soulbound" or "no price") .. "|r"), a.verdict == "AUCTION")
            if a.disenchant then fact("Disenchanted, after the 5% cut", money(a.disenchant), a.verdict == "DISENCHANT") end
        end
        local e = AH.Store().items[r.id]
        if e and e.min then
            det:Section("Auction price for one")
            fact(e.atr and "Auctionator price" or e.n == 0 and "Last buyout" or "Lowest buyout", money(e.min))
            local avg, days = AH.Average(r.id)
            if avg and (days or 0) >= 2 then fact(days .. "-day average", money(avg)) end
            fact("Last seen", AH.Seen(e))
            local up = AH.CountText and AH.CountText(r.id)
            if up then fact("On the auction house", up) end
        end
        if a.craft then
            det:Section("Worth more crafted")
            det:Row({ icon = PG.ItemIcon(a.craft.item), text = "|cffffffff" .. a.craft.name .. "|r", item = a.craft.item, small = true,
                right = "|cff66dd77+|r" .. money(a.craft.gain) .. DIM .. " each|r",
                sub = (not a.craft.me) and Addon.Tr("%s knows the recipe"):format(a.craft.who) or nil })
        end
        det:Section()
        det:Row({ text = "Advice for this item", small = true, button = "Never suggest", onButton = function()
            A.SetNever(r.id, true)
            st.selKey = nil
            view.refresh()
        end })
        det:Done()
    end

    view.refresh = function()
        layoutTiles()
        local rows = A.List(st.bank)
        local groups, totals = {}, {}
        for _, v in ipairs(ORDER) do groups[v], totals[v] = {}, 0 end
        local q = st.query
        for _, r in ipairs(rows) do
            if #q < 2 or r.name:lower():find(q, 1, true) then
                table.insert(groups[r.verdict], r)
                totals[r.verdict] = totals[r.verdict] + (r.value or 0)
            end
        end
        for _, v in ipairs(ORDER) do
            table.sort(groups[v], function(x, y)
                local a, b = x.value or 0, y.value or 0
                if a ~= b then return a > b end
                if x.name ~= y.name then return x.name < y.name end
                return (x.where or "") < (y.where or "")
            end)
        end
        for _, c in ipairs(tiles) do
            local n = #groups[c.v]
            local on = st.only == c.v
            c.on:SetShown(on)
            c.under:SetShown(on)
            c:SetAlpha((st.only == nil or on) and 1 or 0.55)
            if c.v == "KEEP" or c.v == "CHECK" or totals[c.v] <= 0 then
                c.count:SetText("")
                c.value:SetText(n > 0 and items(n) or (DIM .. "-|r"))
            else
                c.count:SetText(K.PickFit(c:GetWidth() - PAD * 2 - K.OwnWidth(c.name) - 17, 11, items(n), tostring(n)))
                c.value:SetText(money(totals[c.v]))
            end
        end
        layoutPanes()
        list:Clear()
        exportB:Hide()
        wipe(shown)
        -- one money column for the whole list
        local widest = 0
        for _, v in ipairs(ORDER) do
            for _, r in ipairs(groups[v]) do
                if r.value then widest = math.max(widest, K.TextWidth(money(r.value), 12) + 12) end
            end
        end
        local any = false
        for _, v in ipairs(ORDER) do
            local g = groups[v]
            if #g > 0 and (st.only == nil or st.only == v) then
                any = true
                local sum = items(#g)
                local card = list:Section(HEAD[v], sum, "list" .. v, A.RGB[v])
                if v == "AUCTION" then
                    exportB.rows = g
                    exportB:ClearAllPoints()
                    exportB:SetPoint("RIGHT", card.sum, "LEFT", -10, 0)
                    exportB:SetFrameLevel(card.head:GetFrameLevel() + 3)
                    exportB:Show()
                end
                for _, r in ipairs(g) do
                    local a = r.advice
                    local key = rowKey(r)
                    shown[key] = r
                    local name = qname(r.name, r.quality) .. (r.count > 1 and (DIM .. "  x" .. r.count .. "|r") or "")
                        .. (r.where == "bank" and (DIM .. "  bank|r") or "")
                    local sub = (r.part and "More than you need.") or (v == "KEEP" and a.why) or nil
                    local value = r.value and (((not a.sure) and (DIM .. "~|r") or "") .. money(r.value)) or ""
                    list:Row({ icon = PG.ItemIcon(r.id), text = name, sub = sub, right = value, rightW = widest, item = r.id, small = true,
                        selected = st.selKey == key,
                        onClick = function(button, row)
                            if button == "RightButton" then
                                K.openMenu(row, { { text = "Never suggest this item", onClick = function()
                                    A.SetNever(r.id, true)
                                    if st.selKey == key then st.selKey = nil end
                                    view.refresh()
                                end } }, 220)
                                return
                            end
                            st.selKey = st.selKey ~= key and key or nil
                            view.refresh()
                        end })
                end
            end
        end
        if not any then
            list:Section()
            list:Row({ text = DIM .. (#q >= 2 and "Nothing you hold matches." or (st.only and ("Nothing to " .. TILE[st.only]:lower() .. ".") or "Nothing in your bags needs a decision.")) .. "|r" })
        end
        local never = A.NeverList()
        if #never > 0 and st.only == nil and #q < 2 then
            list:Section("Never suggested", items(#never), "listNEVER")
            for _, id in ipairs(never) do
                list:Row({ icon = PG.ItemIcon(id), text = PG.ItemText(id), item = id, button = "Suggest again",
                    onButton = function() A.SetNever(id, false) view.refresh() end })
            end
        end
        list:Done()
        local room = (view:GetWidth() or 800) - 18 - (seg:GetWidth() or 0) - 14 - (gear:GetWidth() or 0) - 8 - (search:GetWidth() or 0) - 14
        local text
        if AH.UseTSM and AH.UseTSM() then text = K.PickFit(room, 11, "Prices from TradeSkillMaster", "Prices from TSM")
        elseif AH.AuctionatorLatest and AH.AuctionatorLatest() then text = K.PickFit(room, 11, "Prices from Auctionator", "Auctionator")
        elseif not A.HasPrices() then text = K.PickFit(room, 11, "No auction prices yet", "No prices yet")
        else text = K.PickFit(room, 11, Addon.Tr("Prices from your auction scan %s"):format(AH.Ago(AH.LastScan())), Addon.Tr("Scanned %s"):format(AH.Ago(AH.LastScan()))) end
        info:SetText(text)
        showDetail(groups)
    end
    exportB:SetScript("OnClick", function(self)
        local parts = { "FojjiCore to auction" }
        local seen = {}
        for _, r in ipairs(self.rows or {}) do
            if not seen[r.name] then
                seen[r.name] = true
                parts[#parts + 1] = ('"%s";;0;0;0;0;0;0;0;0;;#;;%d'):format(r.name, r.count)
            end
        end
        K.CopyBox("Items to auction, for Auctionator", table.concat(parts, "^"))
    end)

    -- repaint when something changed while hidden, or straight away when in view (once a moment at most)
    local dirty, wait = true, false
    local function later()
        if not view:IsVisible() then dirty = true return end
        if wait then return end
        wait = true
        C_Timer.After(0.2, function()
            wait = false
            if view:IsVisible() then view.refresh() else dirty = true end
        end)
    end
    A.OnChange(later)
    if PG.OnItemInfo then PG.OnItemInfo(later) end
    view:HookScript("OnShow", function()
        if dirty or view.lastW ~= view:GetWidth() then
            dirty = false
            view.lastW = view:GetWidth()
            Addon.Perf.Time("Professions: Bags", view.refresh)
        end
    end)
end

-- At a merchant: a button beside the window that opens the list of what advice says to vendor.
-- Nothing is sold until the list's own Sell button is pressed.
local sellBtn, sellWin
local function merchantOpen() return _G.MerchantFrame and _G.MerchantFrame:IsShown() end

local function sellRows(rows)
    local C = C_Container
    if not (merchantOpen() and C and C.UseContainerItem and C.GetContainerItemInfo) then return 0, 0 end
    local sold, total = 0, 0
    for _, r in ipairs(rows) do
        local done = false
        for _, s in ipairs(r.slots or {}) do
            local info = C.GetContainerItemInfo(s[1], s[2])
            -- only the stack that was listed: same item, same size, not being moved
            if type(info) == "table" and info.itemID == r.id and (info.stackCount or 1) == s[3] and not info.isLocked and not info.hasNoValue then
                C.UseContainerItem(s[1], s[2])
                done = true
            end
        end
        if done then sold, total = sold + 1, total + (r.value or 0) end
    end
    return sold, total
end

local function buildSellWindow()
    local f = CreateFrame("Frame", "FojjiCoreSellWindow", UIParent)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    K.Surface(f, "frame", 0.97, "border", 1)
    if UISpecialFrames then tinsert(UISpecialFrames, "FojjiCoreSellWindow") end
    f.title = K.T(f, 16, "white")
    f.title:SetPoint("TOPLEFT", 12 + PAD, -14)
    f.title:SetText("Sell to this vendor")
    local close = K.WindowControl(f, "close-cross", 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() f:Hide() end)
    local L = Sections(f, { Scroll = K.ScrollFrame }, ROW_H)
    L.scroll:SetPoint("TOPLEFT", 12, -38)
    L.scroll:SetPoint("BOTTOMRIGHT", -26, 52)
    f.cancel = K.Button(f, "Cancel", K.TextWidth("Cancel", 12) + 30, 26)
    K.setFont(f.cancel.label, 12)
    f.cancel:SetPoint("BOTTOMRIGHT", -12, 12)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.go = K.Button(f, "Sell", K.TextWidth("Sell 000", 12) + 34, 26, "primary")
    K.setFont(f.go.label, 12)
    f.go:SetPoint("RIGHT", f.cancel, "LEFT", -8, 0)
    f.off = {}
    function f:Paint()
        local rows = self.rows or {}
        L:Clear()
        local widest, picked, total = 0, 0, 0
        for _, r in ipairs(rows) do
            widest = math.max(widest, K.TextWidth(money(r.value), 12) + 12)
            if not self.off[rowKey(r)] then picked, total = picked + 1, total + r.value end
        end
        L:Section("Ticked to sell", items(picked) .. (picked > 0 and ("   |cffffffff" .. money(total) .. "|r") or ""))
        for _, r in ipairs(rows) do
            local key = rowKey(r)
            local on = not self.off[key]
            L:Row({ icon = PG.ItemIcon(r.id), item = r.id, rightW = widest,
                text = (on and TICK or CROSS)(12) .. "  " .. (on and qname(r.name, r.quality) or (DIM .. r.name .. "|r")) .. (r.count > 1 and (DIM .. "  x" .. r.count .. "|r") or ""),
                sub = r.bound and "Soulbound" or r.advice.why, right = on and money(r.value) or (DIM .. "kept|r"),
                onClick = function()
                    self.off[key] = on and true or false
                    self:Paint()
                end })
        end
        -- the game only keeps the last twelve things sold for buying back
        if picked > 12 then
            L:Section()
            L:Row({ text = DIM .. "Only the last 12 things sold can be bought back.|r" })
        end
        L:Done()
        self.go.label:SetText(picked > 0 and ("Sell " .. picked) or "Sell")
        self.go:SetEnabled(picked > 0)
        self.go:SetAlpha(picked > 0 and 1 or 0.4)
        self.picked = picked
    end
    function f:Load()
        local v = A.VendorList()
        self.rows = v.rows
        -- soulbound things start unticked: they can't be had again once the buy-back list moves on
        local off = {}
        for _, r in ipairs(v.rows) do
            local key = rowKey(r)
            if self.off[key] ~= nil then off[key] = self.off[key]
            elseif r.bound and not (r.advice and r.advice.junk) then off[key] = true end
        end
        self.off = off
        self:SetSize(460, 38 + HEAD_H + 52 + math.max(ROW_H, math.min(8, #v.rows) * 46))
        self:Paint()
    end
    f.go:SetScript("OnClick", function()
        local chosen = {}
        for _, r in ipairs(f.rows or {}) do
            if not f.off[rowKey(r)] then chosen[#chosen + 1] = r end
        end
        local sold, total = sellRows(chosen)
        if sold > 0 and Addon.Print then
            Addon.Print(Addon.Tr("Sold %s for %s."):format(items(sold), Addon.Money(math.floor(total + 0.5), 0, true)))
        end
        f:Hide()
    end)
    f:Hide()
    return f
end

local function paintMerchant()
    if not (merchantOpen() and A.Get("merchant") and Addon.UIKit) then
        if sellBtn then sellBtn:Hide() end
        if sellWin then sellWin:Hide() end
        return
    end
    local v = A.VendorList()
    if v.count == 0 then
        if sellBtn then sellBtn:Hide() end
        if sellWin then sellWin:Hide() end
        return
    end
    if not sellBtn then
        sellBtn = K.Button(UIParent, "", 120, 30, "primary")
        sellBtn:SetFrameStrata("HIGH")
        sellBtn.label:ClearAllPoints()
        sellBtn.label:SetPoint("LEFT", 12, 0)
        sellBtn.label:SetJustifyH("LEFT")
        sellBtn.sum = K.T(sellBtn, 13, "white", "RIGHT")
        sellBtn.sum:SetPoint("RIGHT", -12, 0)
        sellBtn.rule = sellBtn:CreateTexture(nil, "ARTWORK")
        sellBtn.rule:SetColorTexture(1, 1, 1, 1)
        Addon.UIKit.PixelLine(sellBtn.rule, true)
        sellBtn.rule:SetPoint("TOP", sellBtn.sum, "TOPLEFT", -10, 4)
        sellBtn.rule:SetPoint("BOTTOM", sellBtn.sum, "BOTTOMLEFT", -10, -4)
        local paintButton = sellBtn.Paint
        function sellBtn:Paint(hover)
            paintButton(self, hover)
            local r, g, b = self.label:GetTextColor()
            self.sum:SetTextColor(r, g, b)
            self.sum:SetShadowColor(0, 0, 0, 0)
            self.rule:SetVertexColor(r, g, b, 0.35)
        end
        sellBtn:Paint(false)
        sellBtn:SetScript("OnClick", function(self)
            if not sellWin then sellWin = buildSellWindow() end
            if sellWin:IsShown() then sellWin:Hide() return end
            sellWin:ClearAllPoints()
            sellWin:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -4)
            sellWin.off = {}
            sellWin:Load()
            sellWin:Show()
        end)
    end
    local text = "Sell " .. items(v.count)
    sellBtn.label:SetText(text)
    sellBtn.sum:SetText(money(v.total))
    local sumW = sellBtn.sum.GetUnboundedStringWidth and sellBtn.sum:GetUnboundedStringWidth() or sellBtn.sum:GetStringWidth() or 0
    sellBtn:SetWidth(12 + math.ceil(K.TextWidth(text, 13)) + 21 + math.ceil(sumW) + 12)
    sellBtn:ClearAllPoints()
    local frame, drop = _G.MerchantFrame, 0
    local base = frame:GetBottom()
    for i = 1, 4 do
        local tab = _G["MerchantFrameTab" .. i]
        local low = tab and tab:IsShown() and tab:GetBottom()
        if base and low then drop = math.max(drop, base - low) end
    end
    sellBtn:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, -4 - drop)
    sellBtn:Show()
    if sellWin and sellWin:IsShown() then sellWin:Load() end
end

local merchant = CreateFrame("Frame")
merchant:RegisterEvent("MERCHANT_SHOW")
merchant:RegisterEvent("MERCHANT_CLOSED")
merchant:SetScript("OnEvent", function(_, event)
    if event == "MERCHANT_CLOSED" then
        if sellBtn then sellBtn:Hide() end
        if sellWin then sellWin:Hide() end
        return
    end
    -- after the auto-sell of greys and the repair have had their turn
    C_Timer.After(0.3, function() pcall(paintMerchant) end)
end)
A.OnChange(function() if merchantOpen() or (sellBtn and sellBtn:IsShown()) then pcall(paintMerchant) end end)
