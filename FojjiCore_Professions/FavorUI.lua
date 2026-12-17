local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local D = Addon.ProfessionData
if not (D and D.crates and D.writs) then return end

-- Merchant's Favor tab: what each Waylaid Crate and Craftsman's Writ costs you at today's
-- auction prices, against what it pays (Merchant's Favor for crates, reputation for writs).
-- Everything is worked out from your last auction scan; nothing is scanned or sent here.

local AH = Addon.Auctions
local K
local function kit() K = K or Addon.UIKit return K end
-- two coin units at most: gold and silver (copper is rounded away once it's a gold or more)
local function money(c)
    if not AH then return tostring(c) end
    if c and c >= 10000 then c = math.floor(c / 100 + 0.5) * 100 end
    return AH.Money(c)
end
local DIM = "|cff8a8f98"
local SOFT = "|cffb4b8bf"

-- the auction price, and how many were up at the last scan (none up: no price)
local function price(id)
    if not AH then return nil end
    local p, n = AH.Price(id)
    if not p or n == 0 then return nil end
    return p, n
end
-- what one costs: auction price, or a vendor's price for trade supplies. Guesses are left out.
local function value(id)
    local PG = Addon.ProfGuide
    local v, kind
    if PG and PG.Price then v, kind = PG.Price(id) elseif AH then v, kind = AH.Value(id) end
    if kind == "guess" then return nil end
    if v and kind ~= "vendor" and not price(id) then return nil end
    return v, kind
end
local function itemName(id)
    local PG = Addon.ProfGuide
    if PG and PG.ItemName then return PG.ItemName(id) end
    return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("item " .. id)
end
-- an item's name in its rarity colour
local function quality(id, fallback)
    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    if type(q) ~= "number" then
        local d = D.items and D.items[id]
        q = d and d[2] or fallback
    end
    return q
end
local function rarity(text, id, fallback)
    local q = quality(id, fallback)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if not c then return text end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), text)
end
local function itemIcon(id)
    local ok, v = pcall(function() return C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) end)
    return ok and v or 134400
end

-- which profession makes an item, and what its materials cost
local makers
local function maker(item)
    if not makers then
        makers = {}
        for slug, list in pairs(D.recipes or {}) do
            for _, rec in ipairs(list) do if rec.i and not makers[rec.i] then makers[rec.i] = { slug = slug, rec = rec } end end
        end
    end
    return makers[item]
end
local function craftCost(item)
    local m = maker(item)
    local PG = Addon.ProfGuide
    if not (m and PG and PG.CraftCost) then return nil end
    local total, missing, guessed = PG.CraftCost(m.rec)
    if missing > 0 or guessed then return nil end
    return total / math.max(1, m.rec.c or 1)
end

-- the cheapest bundle that fills a crate
local function cheapestFill(crate)
    local best, bestItem, bestQty, short
    for _, b in ipairs(crate.bundles) do
        local v, kind = value(b[1])
        if v then
            local cost = v * b[2]
            if not best or cost < best then
                local _, up = price(b[1])
                best, bestItem, bestQty = cost, b[1], b[2]
                -- fewer up than the bundle needs: the price for the rest isn't known
                short = kind ~= "vendor" and up ~= nil and up < b[2]
            end
        end
    end
    return best, bestItem, bestQty, short
end

local function mySide()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return (f == "Horde" or f == "Alliance") and f or nil
end

local function Table(parent, cols)
    kit()
    local t = CreateFrame("Frame", nil, parent)
    t.scroll = Addon.ProfScroll(t)
    t.scroll:SetPoint("TOPLEFT", 0, -24)
    t.scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    -- click a heading to sort by it; click again to flip the order (no heading picked: best value first)
    local labels = {}
    for i, c in ipairs(cols) do labels[i] = c[1] end
    t.header = Addon.ProfSortHeader(t, labels, function(i)
        if t.sortCol == i then t.desc = not t.desc
        else t.sortCol, t.desc = i, cols[i].desc and true or false end
        t.header:Paint(t.sortCol, t.desc)
        if t.raw then t:Set(t.raw) end
    end)
    -- opens sorted by the column the table names (Favor, or Rep), biggest first
    if cols.sort then t.sortCol, t.desc = cols.sort, cols[cols.sort].desc and true or false end
    t.header:Paint(t.sortCol, t.desc)
    t.rows = {}
    local ROW_H = 30
    -- the column that ranks the rows gets a faint band, so the eye finds it
    if cols.key then
        t.band = K.solid(t.scroll.content:CreateTexture(nil, "BACKGROUND", nil, -2), "white", 0.035)
    end
    local function row(i)
        local r = t.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, t.scroll.content)
        r:SetHeight(ROW_H)
        -- rows sit flush as one muted panel with a fine line between them
        r.band = K.solid(r:CreateTexture(nil, "BACKGROUND", nil, -3), "panel", 0.97)
        r.band:SetAllPoints()
        r.div = K.solid(r:CreateTexture(nil, "BORDER"), "borderDim", 0.7)
        r.div:SetPoint("TOPLEFT")
        r.div:SetPoint("TOPRIGHT")
        K.PixelLine(r.div)
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0)
        r.bg:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 16, 0)
        Addon.UIKit.Crop(r.icon)
        r.cols = {}
        for c = 1, #cols do
            r.cols[c] = K.T(r, c == 1 and 12 or 11, "text", c == 1 and "LEFT" or "RIGHT", true)
            r.cols[c]:SetWordWrap(false)
            if c > 1 then r.cols[c]:SetWidth(cols[c][2] - 8) end
        end
        r:SetScript("OnEnter", function(self)
            self.bg:SetVertexColor(1, 1, 1, 0.045)
            if self.tip and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                self.tip(GameTooltip)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            self.bg:SetVertexColor(1, 1, 1, 0)
            if GameTooltip then GameTooltip:Hide() end
        end)
        if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.item end) end
        t.rows[i] = r
        return r
    end
    function t:Layout(force)
        local w = self.scroll:GetWidth()
        if not w or w < 50 then w = 600 end
        if not force and w == self.laidW and #self.rows == self.laidN then return end
        self.laidW, self.laidN = w, #self.rows
        local fixed = 0
        for i = 2, #cols do fixed = fixed + cols[i][2] end
        local first = math.max(120, w - fixed - 8)
        local x = first
        self.header:Place(1, 24, first - 4)
        for i = 2, #cols do
            self.header:Place(i, x + 4, x + cols[i][2] + 4)
            x = x + cols[i][2]
        end
        if self.band then
            local bx = first
            for i = 2, cols.key - 1 do bx = bx + cols[i][2] end
            self.band:ClearAllPoints()
            self.band:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", bx + 2, 0)
            self.band:SetPoint("BOTTOMLEFT", self.scroll.content, "BOTTOMLEFT", bx + 2, 0)
            self.band:SetWidth(cols[cols.key][2])
        end
        for _, r in ipairs(self.rows) do
            r:SetWidth(w)
            local cx = first
            r.cols[1]:ClearAllPoints()
            r.cols[1]:SetPoint("LEFT", 44, 0)
            r.cols[1]:SetPoint("RIGHT", r, "LEFT", first - 6, 0)
            for c = 2, #cols do
                cx = cx + cols[c][2]
                r.cols[c]:ClearAllPoints()
                r.cols[c]:SetPoint("RIGHT", r, "LEFT", cx, 0)
            end
        end
    end
    function t:Set(data)
        self.raw = data
        local col, desc = self.sortCol, self.desc
        if col then
            local sorted = {}
            for i, d in ipairs(data) do sorted[i] = d d.at = i end
            table.sort(sorted, function(a, b)
                local x, y = a.keys and a.keys[col], b.keys and b.keys[col]
                -- rows without a value always go last
                if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
                if x ~= nil and x ~= y then if desc then return x > y else return x < y end end
                return a.at < b.at
            end)
            data = sorted
        end
        self.data = data
        self.scroll.content:SetHeight(math.max(1, #data * ROW_H))
        for i, d in ipairs(data) do
            local r = row(i)
            r.even = i % 2 == 0
            r.bg:SetVertexColor(1, 1, 1, 0)
            r.div:SetShown(i > 1)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            r.icon:SetTexture(d.icon or 134400)
            r.item, r.tip = d.item, d.tip
            for c = 1, #cols do
                local v = d.cells[c] or ""
                if cols[c].soft and v ~= "" then v = SOFT .. v .. "|r" end
                r.cols[c]:SetText(v)
            end
            r:Show()
        end
        for i = #data + 1, #self.rows do self.rows[i]:Hide() end
        self:Layout()
        self:Cull()
    end
    -- only the rows in view (and a screen either side) are shown, so the tab opens quickly
    function t:Cull()
        if not self.data then return end
        local top = self.scroll:GetVerticalScroll() or 0
        local h = self.scroll:GetHeight() or 600
        if h < 50 then h = 600 end
        for i = 1, #self.data do
            local y0 = (i - 1) * ROW_H
            self.rows[i]:SetShown(y0 + ROW_H >= top - 300 and y0 <= top + h + 300)
        end
    end
    t.scroll:HookScript("OnVerticalScroll", function() t:Cull() end)
    t:SetScript("OnSizeChanged", function(self) self:Layout() self:Cull() end)
    return t
end

local function crateRows()
    local out = {}
    for _, c in ipairs(D.crates) do
        local fill, fillItem, fillQty, short = cheapestFill(c)
        local crate = price(c.id)
        local per = fill and c.favor and fill / c.favor
        out[#out + 1] = { c = c, fill = fill, fillItem = fillItem, fillQty = fillQty, short = short, crate = crate, per = per }
    end
    table.sort(out, function(a, b)
        if (a.per ~= nil) ~= (b.per ~= nil) then return a.per ~= nil end
        if a.per and b.per and a.per ~= b.per then return a.per < b.per end
        return a.c.id < b.c.id
    end)
    local data = {}
    for _, r in ipairs(out) do
        local c = r.c
        data[#data + 1] = {
            icon = itemIcon(c.id), item = c.id,
            keys = { c.name, c.favor, r.fillItem and itemName(r.fillItem) or nil, r.fill, r.per, r.crate },
            cells = {
                rarity(c.name, c.id, c.made and 2 or 1) .. DIM .. "  ·  level " .. c.level .. "+|r",
                c.favor and tostring(c.favor) or (DIM .. "?|r"),
                r.fillItem and (r.fillQty .. "x " .. itemName(r.fillItem)) or (DIM .. "no prices|r"),
                r.fill and ((r.short and DIM or "") .. money(r.fill) .. (r.short and "*|r" or "")) or (DIM .. "-|r"),
                r.per and money(r.per) or (DIM .. "-|r"),
                r.crate and money(r.crate) or (DIM .. "none up|r"),
            },
            tip = function(tt)
                tt:SetText("Waylaid Crate: " .. c.name, 1, 1, 1)
                tt:AddDoubleLine("Merchant's Favor", c.favor and tostring(c.favor) or "not known yet", 1, 0.82, 0, 1, 1, 1)
                tt:AddLine(" ")
                tt:AddLine("Fill it with any one of these", 1, 0.82, 0)
                for _, b in ipairs(c.bundles) do
                    local v = value(b[1])
                    tt:AddDoubleLine(b[2] .. "x " .. itemName(b[1]), v and money(v * b[2]) or "no price", 0.85, 0.87, 0.9, 1, 1, 1)
                end
                tt:AddLine(" ")
                if r.short then tt:AddLine("* Fewer are up than the bundle needs, so the rest may cost more.", 0.6, 0.62, 0.66, true) end
                tt:AddDoubleLine("If you buy the crate instead", r.crate and money(r.crate) or "none up", 0.85, 0.87, 0.9, 1, 1, 1)
            end,
        }
    end
    return data
end

local function writRows(showAll)
    local side = mySide()
    local PG = Addon.ProfGuide
    local out = {}
    for _, w in ipairs(D.writs) do
        if showAll or not w.side or not side or w.side == side then
            local writ = price(w.writ)
            local buy = price(w.item)
            local make = craftCost(w.item)
            local item = buy
            local how = buy and "buy" or nil
            if make and (not item or make < item) then item, how = make, "make" end
            out[#out + 1] = { w = w, writ = writ, item = item, how = how, per = item and item / w.rep * 100 }
        end
    end
    table.sort(out, function(a, b)
        if (a.per ~= nil) ~= (b.per ~= nil) then return a.per ~= nil end
        if a.per and b.per and a.per ~= b.per then return a.per < b.per end
        if a.w.rep ~= b.w.rep then return a.w.rep > b.w.rep end
        return a.w.writ < b.w.writ
    end)
    local data = {}
    for _, r in ipairs(out) do
        local w = r.w
        local m = maker(w.item)
        local prof = m and PG and PG.Prof and PG.Prof(m.slug)
        data[#data + 1] = {
            icon = itemIcon(w.item), item = w.item,
            keys = { itemName(w.item), w.rep, prof and prof.name or nil, r.how, r.item, r.per, r.writ },
            cells = {
                rarity(itemName(w.item), w.item),
                tostring(w.rep),
                prof and prof.name or (DIM .. "-|r"),
                r.how == "make" and "|cff7fd18aMake|r" or r.how == "buy" and "Buy" or (DIM .. "-|r"),
                r.item and money(r.item) or (DIM .. "-|r"),
                r.per and money(r.per) or (DIM .. "-|r"),
                r.writ and money(r.writ) or (DIM .. "none up|r"),
            },
            tip = function(tt)
                tt:SetText("Craftsman's Writ: " .. itemName(w.item), 1, 1, 1)
                tt:AddDoubleLine("Reputation", tostring(w.rep) .. (w.side and (" (" .. w.side .. " only)") or ""), 1, 0.82, 0, 1, 1, 1)
                tt:AddLine(" ")
                tt:AddDoubleLine("If you buy the writ", r.writ and money(r.writ) or "none up", 0.85, 0.87, 0.9, 1, 1, 1)
                local buy, make = price(w.item), craftCost(w.item)
                tt:AddDoubleLine("Buying the item", buy and money(buy) or "none up", 0.85, 0.87, 0.9, 1, 1, 1)
                if make then tt:AddDoubleLine("Making it (materials)", money(make), 0.85, 0.87, 0.9, 1, 1, 1) end
            end,
        }
    end
    return data
end

function Addon.CreateFavorPage(page, UI)
    kit()
    local mode = "crates"
    local seg = K.Segmented(page, { "Supply crates", "Craftsman's writs" }, function(v)
        mode = v == 2 and "writs" or "crates"
        page.refresh()
    end)
    seg:SetPoint("TOPLEFT", 0, -56)
    seg:SetWidth(2 * (K.TextWidth("Craftsman's writs", 12) + 30))
    seg:SetHeight(28)
    for _, b in ipairs(seg.buttons or {}) do if b.t then K.setFont(b.t, 12) end end
    seg:SetValue(1)
    local crates = Table(page, { { "Crate", 0 }, { "Favor", 60, desc = true }, { "Fill it with", 200, soft = true }, { "Cost", 92 }, { "Per favour", 96 }, { "Auction price", 104, soft = true }, key = 5, sort = 2 })
    crates:SetPoint("TOPLEFT", 0, -98)
    crates:SetPoint("BOTTOMRIGHT", -18, 0)
    local writs = Table(page, { { "Writ for", 0 }, { "Reputation", 88, desc = true }, { "Made by", 144, soft = true }, { "Get it", 56 }, { "Cost", 92 }, { "Per 100 reputation", 132 }, { "Auction price", 104, soft = true }, key = 6, sort = 2 })
    writs:SetPoint("TOPLEFT", 0, -98)
    writs:SetPoint("BOTTOMRIGHT", -18, 0)
    -- the prices are only worked out while this tab is open, and kept until the auction data
    -- changes, so opening Professions (or coming back to this tab) costs nothing
    local stale = { crates = true, writs = true }
    page.refresh = function()
        if not page:IsVisible() then return end
        crates:SetShown(mode == "crates")
        writs:SetShown(mode == "writs")
        if mode == "crates" then
            if stale.crates then crates:Set(crateRows()) stale.crates = false end
        else
            if stale.writs then writs:Set(writRows()) stale.writs = false end
        end
    end
    local queued
    local function later()
        if queued then return end
        queued = true
        C_Timer.After(0, function() queued = false Addon.Perf.Time("Professions: Merchant's Favor", page.refresh) end)
    end
    if AH and AH.OnChange then AH.OnChange(function()
        stale.crates, stale.writs = true, true
        if page:IsVisible() and not AH.Scanning() then later() end
    end) end
    page:HookScript("OnShow", later)
end

-- test hook
Addon._favorRows = { crates = crateRows, writs = writRows }
