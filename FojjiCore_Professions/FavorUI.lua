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

local function stock(id)
    local PG = Addon.ProfGuide
    return PG and PG.Have and PG.Have(id) or 0
end

local function cheapestFill(crate, inStock)
    local best, bestItem, bestQty, short, ready
    for _, b in ipairs(crate.bundles) do
        local owned = stock(b[1]) >= b[2]
        if not inStock or owned then
            local v, kind = value(b[1])
            local cost = v and v * b[2]
            if not bestItem or (cost and (not best or cost < best)) or (not best and owned and not ready) then
                local _, up = price(b[1])
                best, bestItem, bestQty, ready = cost, b[1], b[2], owned
                -- fewer up than the bundle needs: the price for the rest isn't known
                short = not owned and kind ~= "vendor" and up ~= nil and up < b[2]
            end
        end
    end
    return best, bestItem, bestQty, short, ready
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
    if cols.sort then t.sortCol, t.desc = cols.sort, cols[cols.sort].desc and true or false end
    t.header:Paint(t.sortCol, t.desc)
    t.rows = {}
    local ROW_H = 32
    t.empty = K.T(t, 12, "dim", "CENTER", true)
    t.empty:SetPoint("TOP", 0, -56)
    t.empty:SetText("Nothing matches.")
    t.empty:Hide()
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
            r.cols[c]:SetWordWrap(c == 1 or c == 3)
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
        local fixed, widths = 0, {}
        for i = 2, #cols do
            widths[i] = math.max(cols[i][2], K.TextWidth(cols[i][1], 10) + 24)
            fixed = fixed + widths[i]
        end
        for _, i in ipairs(cols.hide) do
            if w - fixed < 230 then fixed, widths[i] = fixed - widths[i], 0 end
        end
        local first = math.max(100, w - fixed - 8)
        local x = first
        self.header:Place(1, 8, first - 4)
        for i = 2, #cols do
            self.header.btns[i]:SetShown(widths[i] > 0)
            if widths[i] > 0 then self.header:Place(i, x + 4, x + widths[i] + 4) end
            x = x + widths[i]
        end
        local y = 0
        for i, r in ipairs(self.rows) do
            if self.data and i <= #self.data then
                r:SetWidth(w)
                local cx = first
                r.cols[1]:ClearAllPoints()
                r.cols[1]:SetPoint("LEFT", 44, 0)
                r.cols[1]:SetPoint("RIGHT", r, "LEFT", first - 6, 0)
                local h = math.max(ROW_H, (r.cols[1]:GetStringHeight() or 0) + 10)
                for c = 2, #cols do
                    local col = r.cols[c]
                    col:SetShown(widths[c] > 0)
                    if widths[c] > 0 then
                        cx = cx + widths[c]
                        col:SetWidth(widths[c] - 8)
                        col:ClearAllPoints()
                        col:SetPoint("RIGHT", r, "LEFT", cx, 0)
                        if c == 3 then h = math.max(h, (col:GetStringHeight() or 0) + 10) end
                    end
                end
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -y)
                r:SetHeight(h)
                r.top, r.bottom = y, y + h
                y = y + h
            end
        end
        self.scroll.content:SetHeight(math.max(1, y))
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
        self.empty:SetShown(#data == 0)
        for i, d in ipairs(data) do
            local r = row(i)
            r.even = i % 2 == 0
            r.bg:SetVertexColor(1, 1, 1, 0)
            r.div:SetShown(i > 1)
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
        self:Layout(true)
        self:Cull()
    end
    -- only the rows in view (and a screen either side) are shown, so the tab opens quickly
    function t:Cull()
        if not self.data then return end
        local top = self.scroll:GetVerticalScroll() or 0
        local h = self.scroll:GetHeight() or 600
        if h < 50 then h = 600 end
        for i = 1, #self.data do
            local r = self.rows[i]
            if r and r.top then r:SetShown(r.bottom >= top - 120 and r.top <= top + h + 120) end
        end
    end
    t.scroll:HookScript("OnVerticalScroll", function() t:Cull() end)
    t:SetScript("OnSizeChanged", function(self) self:Layout() self:Cull() end)
    return t
end

local function crateRows(inStock)
    local out = {}
    for _, c in ipairs(D.crates) do
        local fill, fillItem, fillQty, short, ready = cheapestFill(c, inStock)
        local crate = price(c.id)
        local per = fill and c.favor and fill / c.favor
        out[#out + 1] = { c = c, fill = fill, fillItem = fillItem, fillQty = fillQty, short = short, crate = crate, per = per, ready = ready }
    end
    table.sort(out, function(a, b)
        if (a.per ~= nil) ~= (b.per ~= nil) then return a.per ~= nil end
        if a.per and b.per and a.per ~= b.per then return a.per < b.per end
        return a.c.id < b.c.id
    end)
    local data = {}
    for _, r in ipairs(out) do
        local c = r.c
        local terms = { c.name }
        for _, b in ipairs(c.bundles) do terms[#terms + 1] = itemName(b[1]) end
        data[#data + 1] = {
            icon = itemIcon(c.id), item = c.id, tier = c.tier, level = c.level, ready = r.ready,
            words = table.concat(terms, " "):lower(),
            keys = { c.name, c.favor, r.fillItem and itemName(r.fillItem) or nil, r.fill, r.per, r.crate },
            cells = {
                rarity(c.name, c.id, c.made and 2 or 1) .. DIM .. "  ·  " .. Addon.Tr("level %d"):format(c.level) .. "+|r",
                c.favor and tostring(c.favor) or (DIM .. "?|r"),
                r.fillItem and ((r.ready and kit().InlineTick(10) .. " " or "") .. r.fillQty .. "x " .. itemName(r.fillItem)) or (DIM .. "-|r"),
                r.fill and ((r.short and DIM or "") .. money(r.fill) .. (r.short and "*|r" or "")) or (DIM .. "-|r"),
                r.per and money(r.per) or (DIM .. "-|r"),
                r.crate and money(r.crate) or (DIM .. "none up|r"),
            },
            tip = function(tt)
                tt:SetText("Waylaid Crate: " .. c.name, 1, 1, 1)
                tt:AddDoubleLine(Addon.TrText("Merchant's Favor"), Addon.TrText(c.favor and tostring(c.favor) or "not known yet"), 1, 0.82, 0, 1, 1, 1)
                tt:AddLine(" ")
                tt:AddLine(Addon.TrText("Fill it with any one of these"), 1, 0.82, 0)
                for _, b in ipairs(c.bundles) do
                    local v = value(b[1])
                    tt:AddDoubleLine(Addon.TrText(stock(b[1]) .. " / " .. b[2] .. "   " .. itemName(b[1])), Addon.TrText(v and money(v * b[2]) or "no price"), 0.85, 0.87, 0.9, 1, 1, 1)
                end
                tt:AddLine(" ")
                if r.short then tt:AddLine(Addon.TrText("* Fewer are up than the bundle needs, so the rest may cost more."), 0.6, 0.62, 0.66, true) end
                tt:AddDoubleLine(Addon.TrText("If you buy the crate instead"), Addon.TrText(r.crate and money(r.crate) or "none up"), 0.85, 0.87, 0.9, 1, 1, 1)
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
            icon = itemIcon(w.item), item = w.item, prof = prof and prof.name, how = r.how,
            words = (itemName(w.item) .. " " .. (prof and Addon.Tr(prof.name) or "")):lower(),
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
                tt:AddDoubleLine(Addon.TrText("Reputation"), Addon.TrText(tostring(w.rep)) .. (w.side and Addon.Tr(" (%s only)"):format(Addon.Tr(w.side)) or ""), 1, 0.82, 0, 1, 1, 1)
                tt:AddLine(" ")
                tt:AddDoubleLine(Addon.TrText("If you buy the writ"), Addon.TrText(r.writ and money(r.writ) or "none up"), 0.85, 0.87, 0.9, 1, 1, 1)
                local buy, make = price(w.item), craftCost(w.item)
                tt:AddDoubleLine(Addon.TrText("Buying the item"), Addon.TrText(buy and money(buy) or "none up"), 0.85, 0.87, 0.9, 1, 1, 1)
                if make then tt:AddDoubleLine(Addon.TrText("Making it (materials)"), money(make), 0.85, 0.87, 0.9, 1, 1, 1) end
            end,
        }
    end
    return data
end

function Addon.CreateFavorPage(page, UI)
    kit()
    local mode = "crates"
    local picked, query = {}, { crates = "", writs = "" }
    local search, filter
    local seg = K.Segmented(page, { "Supply crates", "Craftsman's writs" }, function(v)
        mode = v == 2 and "writs" or "crates"
        if search then search.box:SetText(query[mode]) end
        if page.refresh then page.refresh() end
    end)
    seg:SetPoint("TOPLEFT", 0, -56)
    seg:SetWidth(2 * (K.TextWidth("Craftsman's writs", 12) + 30))
    seg:SetHeight(28)
    for _, b in ipairs(seg.buttons or {}) do if b.t then K.setFont(b.t, 12) end end
    seg:SetValue(1)
    local crates = Table(page, { { "Crate", 0 }, { "Favor", 60, desc = true }, { "Fill it with", 200, soft = true }, { "Cost", 92 }, { "Per favour", 96 }, { "Auction price", 104, soft = true }, hide = { 6, 3 }, sort = 5 })
    crates:SetPoint("TOPLEFT", 0, -98)
    crates:SetPoint("BOTTOMRIGHT", -18, 0)
    local writs = Table(page, { { "Writ for", 0 }, { "Reputation", 88, desc = true }, { "Made by", 144, soft = true }, { "Get it", 56 }, { "Cost", 92 }, { "Per 100 reputation", 132 }, { "Auction price", 104, soft = true }, hide = { 7, 3, 4 }, sort = 6 })
    writs:SetPoint("TOPLEFT", 0, -98)
    writs:SetPoint("BOTTOMRIGHT", -18, 0)
    local cache = {}
    local function reset()
        local t = mode == "crates" and crates or writs
        t.scroll:SetVerticalScroll(0)
        page.refresh()
    end
    local function choices()
        if mode == "crates" then
            return { "All tiers", "My level", "Can fill", "Apprentice", "Journeyman", "Expert", "Artisan" }
        end
        local seen, profs = {}, {}
        for _, r in ipairs(cache.writs or {}) do
            if r.prof and not seen[r.prof] then seen[r.prof] = true profs[#profs + 1] = r.prof end
        end
        table.sort(profs)
        local out = { "All professions", "Make", "Buy" }
        for _, name in ipairs(profs) do out[#out + 1] = name end
        return out
    end
    filter = K.Dropdown(page, 172, function(self)
        local menu = {}
        for i, option in ipairs(choices()) do
            local value
            if i > 1 then value = option end
            menu[i] = { text = option, selected = value == picked[mode], onClick = function()
                picked[mode] = value
                reset()
            end }
        end
        K.openMenu(self, menu)
    end)
    filter:SetHeight(28)
    search = K.Search(page, 200, function(text)
        if text == query[mode] then return end
        query[mode] = text
        reset()
    end)
    search:SetHeight(28)
    local function place()
        local room = (page:GetWidth() or 900) - 18
        local wrap = room < seg:GetWidth() + filter:GetWidth() + 170
        local y = wrap and -92 or -56
        search:ClearAllPoints()
        search:SetPoint("TOPRIGHT", page, "TOPRIGHT", -18, y)
        search:SetWidth(math.max(120, math.min(240, room - filter:GetWidth() - (wrap and 8 or seg:GetWidth() + 20))))
        filter:ClearAllPoints()
        filter:SetPoint("RIGHT", search, "LEFT", -8, 0)
        crates:SetPoint("TOPLEFT", 0, y - 40)
        writs:SetPoint("TOPLEFT", 0, y - 40)
    end
    page.refresh = function()
        if not page:IsVisible() then return end
        local isCrate = mode == "crates"
        crates:SetShown(isCrate)
        writs:SetShown(not isCrate)
        local pick = picked[mode]
        local key = pick == "Can fill" and "stock" or mode
        if not cache[key] then cache[key] = isCrate and crateRows(key == "stock") or writRows() end
        local text = pick or (isCrate and "All tiers" or "All professions")
        filter:SetText(text)
        filter:SetWidth(math.max(160, K.TextWidth(text, 13) + 40))
        place()
        local level = UnitLevel("player") or 0
        local q = query[mode]:lower():match("^%s*(.-)%s*$")
        local rows = {}
        for _, row in ipairs(cache[key]) do
            local show = not pick or pick == row.tier or pick == row.prof or
                (pick == "My level" and level >= row.level) or (pick == "Can fill" and row.ready) or
                (pick == "Make" and row.how == "make") or (pick == "Buy" and row.how == "buy")
            if show and (q == "" or row.words:find(q, 1, true)) then rows[#rows + 1] = row end
        end
        local t = isCrate and crates or writs
        t:Set(rows)
    end
    page:HookScript("OnSizeChanged", place)
    local queued
    local function later()
        if queued then return end
        queued = true
        C_Timer.After(0, function() queued = false Addon.Perf.Time("Professions: Merchant's Favor", page.refresh) end)
    end
    if AH and AH.OnChange then AH.OnChange(function()
        wipe(cache)
        if page:IsVisible() and not AH.Scanning() then later() end
    end) end
    local function refreshStock()
        cache.crates, cache.stock = nil, nil
        if page:IsVisible() and mode == "crates" then later() end
    end
    page:HookScript("OnShow", function()
        page:RegisterEvent("BAG_UPDATE_DELAYED")
        page:RegisterEvent("PLAYER_LEVEL_UP")
        cache.crates, cache.stock = nil, nil
        later()
    end)
    page:HookScript("OnHide", function()
        page:UnregisterEvent("BAG_UPDATE_DELAYED")
        page:UnregisterEvent("PLAYER_LEVEL_UP")
    end)
    page:HookScript("OnEvent", refreshStock)
    local PG = Addon.ProfGuide
    if PG and PG.OnItemInfo then PG.OnItemInfo(function()
        wipe(cache)
        if page:IsVisible() then later() end
    end) end
end

-- test hook
Addon._favorRows = { crates = crateRows, writs = writRows }
