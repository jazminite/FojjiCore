local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end

local AH, R = Addon.Auctions, Addon.Recipes
local K

local function kit() K = K or Addon.UIKit return K end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

local function Scroll(parent)
    local s = CreateFrame("ScrollFrame", nil, parent)
    s:EnableMouseWheel(true)
    s.content = CreateFrame("Frame", nil, s)
    s.content:SetSize(10, 10)
    s:SetScrollChild(s.content)
    local bar = CreateFrame("Slider", nil, s)
    bar:SetPoint("TOPLEFT", s, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 6, 0)
    bar:SetWidth(5)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0, 0)
    local track = kit().solid(bar:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
    track:SetAllPoints()
    local thumb = K.solid(bar:CreateTexture(nil, "ARTWORK"), "accent", 0.65)
    thumb:SetSize(5, 30)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v) s:SetVerticalScroll(v) end)
    s:SetScript("OnScrollRangeChanged", function(_, _, range)
        bar:SetMinMaxValues(0, range or 0)
        bar:SetShown((range or 0) > 0)
    end)
    s:SetScript("OnMouseWheel", function(_, d)
        local v = math.max(0, math.min(s:GetVerticalScrollRange(), s:GetVerticalScroll() - d * 40))
        s:SetVerticalScroll(v)
        bar:SetValue(v)
    end)
    s:SetScript("OnSizeChanged", function(_, w) s.content:SetWidth(w) end)
    return s
end

-- a table's column headings as sort buttons: a header strip where every heading is clickable,
-- shows a faint arrow (bright on the sorted column) and lights up on hover
local UI_TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local function SortHeader(t, labels, onClick)
    kit()
    local h = CreateFrame("Frame", nil, t)
    h:SetPoint("TOPLEFT", 0, 0)
    h:SetPoint("TOPRIGHT", -12, 0)
    h:SetHeight(24)
    K.solid(h:CreateTexture(nil, "BACKGROUND"), "field", 0.6):SetAllPoints()
    local line = K.solid(h:CreateTexture(nil, "BORDER"), "borderDim", 1)
    line:SetPoint("BOTTOMLEFT")
    line:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.PixelLine(line)
    h.btns = {}
    for i, label in ipairs(labels) do
        local b = CreateFrame("Button", nil, h)
        b.first = i == 1
        -- the hover glow is shown and hidden, not faded with SetAlpha: a page fading in can
        -- leave a zero-alpha texture drawn at full strength until it's touched again
        b.hl = K.solid(b:CreateTexture(nil, "ARTWORK"), "white", 0.05)
        b.hl:SetAllPoints()
        b.hl:Hide()
        b.mark = K.solid(b:CreateTexture(nil, "OVERLAY"), "accent", 1)
        b.mark:SetPoint("BOTTOMLEFT", 0, 0)
        b.mark:SetPoint("BOTTOMRIGHT", 0, 0)
        b.mark:SetHeight(2)
        b.arrow = K.Glyph(b, "icon-chevron-down", 10, "dim")
        b.text = K.T(b, 10, "dim", b.first and "LEFT" or "RIGHT", true)
        b.text:SetText(label)
        if b.first then
            b.text:SetPoint("LEFT", 8, 0)
            b.arrow:SetPoint("LEFT", b.text, "RIGHT", 5, 0)
        else
            b.arrow:SetPoint("RIGHT", -4, 0)
            b.text:SetPoint("RIGHT", b.arrow, "LEFT", -4, 0)
        end
        b:SetScript("OnEnter", function(self) self.hover = true h:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = nil h:Paint() end)
        b:SetScript("OnClick", function() onClick(i) end)
        h.btns[i] = b
    end
    function h:Paint(active, desc)
        if active ~= nil then self.active, self.desc = active, desc end
        for i, b in ipairs(self.btns) do
            local on = i == self.active
            b.text:SetColorName(on and "accent" or (b.hover and "white" or "dim"))
            b.arrow:SetTexture(UI_TEX .. ((on and not self.desc) and "icon-chevron-up" or "icon-chevron-down"))
            b.arrow:SetColorName(on and "accent" or (b.hover and "white" or "dim"))
            b.arrow:SetAlpha(on and 1 or (b.hover and 0.8 or 0.35))
            b.hl:SetShown(b.hover and true or false)
            b.mark:SetShown(on)
        end
    end
    -- x1..x2: the column's span, measured from the table's left edge
    function h:Place(i, x1, x2)
        local b = self.btns[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", self, "TOPLEFT", x1, 0)
        b:SetPoint("BOTTOMRIGHT", self, "TOPLEFT", x2, -24)
    end
    return h
end
Addon.ProfSortHeader = SortHeader

local DIFF_COLOR = { orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 }, grey = { 0.5, 0.5, 0.5 } }
-- the game gives the difficulty as a number (newer) or a word (older)
for k, v in pairs({ [0] = "orange", [1] = "yellow", [2] = "green", [3] = "grey", optimal = "orange", medium = "yellow", easy = "green", trivial = "grey" }) do
    DIFF_COLOR[k] = DIFF_COLOR[v]
end
local function money(c) return AH.Money(c) end
local ROW_H, ICON = 26, 18
local GREY = "|cff8a8f98"
-- a rough length for a money string, to pick the widest one in a column without measuring them all
local function weight(text)
    local bare, coins = text:gsub("|T.-|t", "")
    return #bare:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") + coins * 3
end

local function RecipeTable(parent)
    kit()
    local t = CreateFrame("Frame", nil, parent)
    t.scroll = Scroll(t)
    t.scroll:SetPoint("TOPLEFT", 0, -24)
    t.scroll:SetPoint("BOTTOMRIGHT", -12, 0)
    local heads = { { "Recipe", "LEFT" }, { "Materials", "RIGHT" }, { "Sells for", "RIGHT" }, { "Profit", "RIGHT" } }
    -- click a heading to sort by it; click again to flip the order
    local KEYS = { "name", "cost", "sells", "profit" }
    t.sort, t.desc = "profit", true
    local function current() for i, k in ipairs(KEYS) do if k == t.sort then return i end end end
    t.header = SortHeader(t, { heads[1][1], heads[2][1], heads[3][1], heads[4][1] }, function(i)
        if t.sort == KEYS[i] then t.desc = not t.desc
        else t.sort, t.desc = KEYS[i], KEYS[i] ~= "name" end
        t.header:Paint(current(), t.desc)
        if t.list then t:Set(t.list) end
    end)
    t.header:Paint(current(), t.desc)
    t.rows = {}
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
        r.icon:SetSize(ICON, ICON)
        r.icon:SetPoint("LEFT", 4, 0)
        Addon.UIKit.Crop(r.icon)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetTexture(K.WHITE)
        r.dot:SetSize(3, ICON)
        r.dot:SetPoint("LEFT", r.icon, "RIGHT", 3, 0)
        r.name = K.T(r, 12, "text", "LEFT", true)
        r.name:SetPoint("LEFT", r.dot, "RIGHT", 6, 0)
        r.cols = {}
        for c = 2, 4 do r.cols[c] = K.T(r, 11, "text", "RIGHT", true) end
        -- rows that make money carry a faint green wash; the rest are striped
        function r:Tint()
            if self.gain then self.bg:SetVertexColor(0.30, 0.85, 0.42, 0.06)
            else self.bg:SetVertexColor(1, 1, 1, 0) end
        end
        r:SetScript("OnEnter", function(self)
            self.bg:SetVertexColor(1, 1, 1, 0.045)
            local rec = self.recipe
            if not rec or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if rec.item then GameTooltip:SetItemByID(rec.item)
            elseif rec.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(rec.spell)
            else GameTooltip:AddLine(rec.name, 1, 1, 1) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Materials", 1, 0.82, 0)
            for _, rg in ipairs(rec.reagents or {}) do
                local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(rg[1])) or (GetItemInfo and GetItemInfo(rg[1])) or ("item " .. rg[1])
                local v, src = AH.Value(rg[1])
                GameTooltip:AddDoubleLine(rg[2] .. " x " .. name, v and (money(v * rg[2]) .. (src == "vendor" and " |cff8a8f98vendor|r" or "")) or "|cff8a8f98no price|r", 0.85, 0.87, 0.9, 1, 1, 1)
            end
            local sells, via = R.Sells(rec)
            if sells then
                GameTooltip:AddLine(" ")
                if via == "vendor" then
                    GameTooltip:AddDoubleLine("Sell to a vendor", money(sells), 1, 0.82, 0, 1, 1, 1)
                    GameTooltip:AddLine("A vendor pays more than the auction house for this.", 0.6, 0.62, 0.66, true)
                else
                    GameTooltip:AddDoubleLine("Auction house (after the 5% cut)", money(sells), 1, 0.82, 0, 1, 1, 1)
                end
            end
            if rec.unresolved then GameTooltip:AddLine("Some materials aren't known yet. Open the profession again to fill them in.", 0.6, 0.62, 0.66, true) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function(self)
            self:Tint()
            if GameTooltip then GameTooltip:Hide() end
        end)
        if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.recipe and self.recipe.item end) end
        t.rows[i] = r
        return r
    end
    -- money columns are as wide as their widest value or heading; the name takes what is left
    local NAME_X, PAD = 4 + ICON + 3 + 3 + 6, 12
    local function textW(fs)
        local w = (fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth()) or fs:GetStringWidth() or 0
        return math.ceil(w)
    end
    function t:Measure(text, size)
        local fs = size == 11 and self.probe11 or self.probe
        if not fs then
            fs = K.T(self, size or 12, "text", "LEFT", true)
            fs:Hide()
            if size == 11 then self.probe11 = fs else self.probe = fs end
        end
        fs:SetText(text or "")
        return textW(fs)
    end
    function t:Layout()
        local w = self.scroll:GetWidth()
        if not w or w < 50 then w = 420 end
        local floorW = w > 560 and math.floor(w * 0.14) or 0
        local cw, sum = {}, 0
        for c = 2, 4 do
            local head = textW(self.header.btns[c].text) + 4 + 10 + 4
            cw[c] = math.max(head, (self.wide and self.wide[c] or 0) + 4, floorW) + PAD
            sum = sum + cw[c]
        end
        local nameW = math.max(NAME_X + 40, w - sum)
        local xs = { 0, nameW, nameW + cw[2], nameW + cw[2] + cw[3] }
        self.header:Place(1, NAME_X - 8, nameW - 4)
        for i = 2, 4 do self.header:Place(i, xs[i], xs[i] + cw[i]) end
        self.laidOut = #self.rows
        self.nameW = nameW
        -- the width that shows the longest name in full
        self.wantW = NAME_X + (self.wideName or 0) + (self.chips and (Addon.GuildRecipes.ChipWidth() + 6) or 0) + 10 + sum
        for _, r in ipairs(self.rows) do
            r:SetWidth(w)
            self:PlaceName(r)
            for c = 2, 4 do
                r.cols[c]:ClearAllPoints()
                r.cols[c]:SetPoint("RIGHT", r, "LEFT", xs[c] + cw[c] - 4, 0)
            end
        end
    end
    -- the name stops at the guild crafter chip when the row has one
    function t:PlaceName(r)
        local nameW = self.nameW or 200
        if r.chip and r.chip:IsShown() then
            r.chip:ClearAllPoints()
            r.chip:SetPoint("RIGHT", r, "LEFT", nameW - 6, 0)
            r.name:SetPoint("RIGHT", r.chip, "LEFT", -6, 0)
        else
            r.name:SetPoint("RIGHT", r, "LEFT", nameW - 6, 0)
        end
    end
    function t:Set(list)
        list = list or {}
        self.list = list
        local data = {}
        local GR = Addon.GuildRecipes
        local guildOn = GR and GR.AnyCrafters and GR.AnyCrafters() or false
        for _, rec in ipairs(list) do
            local profit, cost, sells, missing, via = R.Profit(rec)
            local d = { rec = rec, profit = profit, cost = cost, sells = sells, missing = missing, via = via,
                name = rec.name or "", known = { cost = missing == 0 and cost or nil, sells = sells, profit = profit } }
            d.text = {
                [2] = missing > 0 and (GREY .. "?|r") or money(cost),
                [3] = sells and ((via == "vendor" and "|TInterface\\GossipFrame\\VendorGossipIcon:12:12|t " or "") .. money(sells)) or (GREY .. "-|r"),
                [4] = GREY .. "-|r",
            }
            if profit then
                -- every number takes the colour, so a loss reads red all the way through
                local col = profit >= 0 and "|cff66dd77" or "|cffff6666"
                d.text[4] = (profit < 0 and (col .. "-|r") or "") .. money(math.abs(profit)):gsub("|cffffffff", col)
            end
            if guildOn then
                d.known_rec = GR.Match(rec)
                d.crafters = d.known_rec and GR.CraftersOf(d.known_rec) or nil
            end
            data[#data + 1] = d
        end
        local key, desc = self.sort, self.desc
        table.sort(data, function(a, b)
            if key ~= "name" then
                local x, y = a.known[key], b.known[key]
                -- rows without a price always go last
                if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
                if x and y and x ~= y then if desc then return x > y else return x < y end end
                return a.name < b.name
            end
            if a.name ~= b.name then if desc then return a.name > b.name else return a.name < b.name end end
            return false
        end)
        self.data = data
        local best, bestW, longest, chips = {}, {}, "", false
        for _, d in ipairs(data) do
            for c = 2, 4 do
                local n = weight(d.text[c])
                if n > (bestW[c] or 0) then best[c], bestW[c] = d.text[c], n end
            end
            if #d.name > #longest then longest = d.name end
            if d.crafters and #d.crafters > 0 then chips = true end
        end
        self.wide = {}
        for c = 2, 4 do self.wide[c] = best[c] and self:Measure(best[c]) or 0 end
        self.wideName = longest ~= "" and self:Measure(longest) or 0
        self.chips = chips
        self.scroll.content:SetHeight(math.max(10, #data * ROW_H))
        self:Paint()
        self:Layout()
    end
    function t:Paint()
        local data = self.data or {}
        local top = self.scroll:GetVerticalScroll() or 0
        local h = self.scroll:GetHeight() or 300
        if h < ROW_H then h = 300 end
        local first = math.max(1, math.floor(top / ROW_H))
        local last = math.min(#data, first + math.ceil(h / ROW_H) + 1)
        local n = 0
        for i = first, last do
            local d = data[i]
            n = n + 1
            local r = row(n)
            r.recipe = d.rec
            r.even = i % 2 == 0
            r.div:SetShown(i > 1)
            r.gain = d.profit ~= nil and d.profit > 0
            r:Tint()
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            local icon = d.rec.icon or (d.rec.item and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(d.rec.item)) or (GetItemIcon and GetItemIcon(d.rec.item)))) or 134400
            r.icon:SetTexture(icon)
            local dc = DIFF_COLOR[d.rec.color]
            r.dot:SetShown(dc ~= nil)
            if dc then r.dot:SetVertexColor(dc[1], dc[2], dc[3], 1) end
            r.name:SetText(d.rec.name or "?")
            if d.crafters and #d.crafters > 0 then
                if not r.chip then r.chip = Addon.GuildRecipes.Chip(r) end
                r.chip:Set(d.crafters, d.known_rec)
            elseif r.chip then
                r.chip:Hide()
            end
            self:PlaceName(r)
            for c = 2, 4 do r.cols[c]:SetText(d.text[c]) end
            r:Show()
        end
        for i = n + 1, #self.rows do self.rows[i]:Hide() end
        if n > self.laidOut then self:Layout() end
    end
    t.laidOut = 0
    t.scroll:HookScript("OnVerticalScroll", function() t:Paint() end)
    t.scroll:HookScript("OnSizeChanged", function() if t.data then t:Paint() end end)
    t:SetScript("OnSizeChanged", function(self) self:Layout() end)
    return t
end
Addon.RecipeTable = RecipeTable
Addon.ProfScroll = Scroll

local DIM = "|cffa3a8b1"

-- the recipes a character knows, by name and spell, from its saved profession list
local function knownSet(list)
    local set = {}
    for _, r in ipairs(list or {}) do
        if r.name then set[r.name] = true end
        if r.spell then set[r.spell] = true end
    end
    return set
end

function Addon.CreateRecipesPage(page, UI)
    kit()
    local PG = Addon.ProfGuide
    local function store() return R.StoreOf(page.char) end
    -- a profession's saved entry for the picked character, under whatever name the game gave it
    local function saved(slug)
        for name, e in pairs(store()) do
            local f = PG and PG.ForName(name)
            if f and f.slug == slug and type(e) == "table" then return e, name end
        end
    end
    local function profList()
        local have, rest = {}, {}
        for _, p in ipairs(PG and PG.Profs() or {}) do
            if not (PG.GATHERING and PG.GATHERING[p.slug]) then
                if saved(p.slug) then have[#have + 1] = p else rest[#rest + 1] = p end
            end
        end
        return have, rest
    end
    page.view = page.view or 1
    page.filter = page.filter or "now"
    local who = K.Dropdown(page, 200, function(self)
        local items = {}
        for _, c in ipairs(R.Chars()) do
            items[#items + 1] = { text = R.ClassText(c.name, c.class), selected = (page.char or R.CharKey()) == c.key, onClick = function()
                page.char = c.key
                page.refresh()
            end }
        end
        if #items == 0 then items[1] = { text = R.ClassText(UnitName("player") or "?", select(2, UnitClass("player"))), selected = true } end
        K.openMenu(self, items)
    end)
    who:SetPoint("TOPLEFT", 0, -58)
    who:SetHeight(25)
    local pick = K.Dropdown(page, 190, function(self)
        local items = {}
        local have, rest = profList()
        for _, p in ipairs(have) do
            local e = saved(p.slug)
            items[#items + 1] = { text = p.name .. (e and e.rank and (DIM .. "  " .. e.rank .. "|r") or ""), selected = page.slug == p.slug,
                onClick = function() page.slug = p.slug page.refresh() end }
        end
        for _, p in ipairs(rest) do
            items[#items + 1] = { text = DIM .. p.name .. "|r", selected = page.slug == p.slug, onClick = function() page.slug = p.slug page.refresh() end }
        end
        K.openMenu(self, items)
    end)
    pick:SetPoint("LEFT", who, "RIGHT", 8, 0)
    pick:SetHeight(25)
    local seg = K.Segmented(page, { "Known", "To learn" }, function(v) page.view = v page.refresh() end)
    seg:SetPoint("LEFT", pick, "RIGHT", 8, 0)
    seg:SetWidth(180)
    seg:SetHeight(25)
    local FILTERS = { { "now", "Learnable now" }, { "next", "Next 25 skill" }, { "all", "All" } }
    local filt = K.Dropdown(page, 150, function(self)
        local items = {}
        for _, f in ipairs(FILTERS) do
            items[#items + 1] = { text = f[2], selected = page.filter == f[1], onClick = function() page.filter = f[1] page.refresh() end }
        end
        K.openMenu(self, items)
    end)
    filt:SetPoint("LEFT", seg, "RIGHT", 8, 0)
    filt:SetHeight(25)
    local info = K.T(page, 12, "dim")
    info:SetPoint("TOPLEFT", 2, -92)
    info:SetPoint("RIGHT", page, "RIGHT", -18, 0)
    info:SetJustifyH("LEFT")
    info:SetWordWrap(true)
    local tbl = RecipeTable(page)
    tbl:SetPoint("TOPLEFT", 0, -112)
    tbl:SetPoint("BOTTOMRIGHT", -18, 0)
    local lines = Addon.ProfLines and Addon.ProfLines(page, UI)
    if lines then
        lines.size, lines.rowH = 12, 36
        lines.scroll:SetPoint("TOPLEFT", 0, -112)
        lines.scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    end

    local function others(slug, rec)
        local out = {}
        for _, c in ipairs(R.Chars()) do
            if c.key ~= (page.char or R.CharKey()) then
                for name, e in pairs(R.StoreOf(c.key)) do
                    local f = PG.ForName(name)
                    if f and f.slug == slug and type(e) == "table" then
                        local set = knownSet(e.list)
                        if set[rec.n] or (rec.s and set[rec.s]) then out[#out + 1] = R.ClassText(c.name, c.class) end
                    end
                end
            end
        end
        return out
    end

    local function paintLearn(slug, e)
        if not lines then return 0, 0 end
        local skill = e and e.rank or 0
        local set = knownSet(e and e.list)
        local list = {}
        for _, rec in ipairs(PG.Recipes(slug) or {}) do
            local k1 = rec.k and rec.k[1] or 0
            local fits = page.filter == "all" or (page.filter == "next" and k1 <= skill + 25) or k1 <= math.max(skill, 1)
            if rec.m ~= "a" and fits and not set[rec.n] and not (rec.s and set[rec.s]) and PG.Gettable(rec) then list[#list + 1] = rec end
        end
        table.sort(list, function(a, b)
            local x, y = a.k and a.k[1] or 0, b.k and b.k[1] or 0
            if x ~= y then return x < y end
            return (a.n or "") < (b.n or "")
        end)
        lines:Clear()
        local total = 0
        local mine = not page.char
        for _, rec in ipairs(list) do
            local pl = PG.PlanLine(rec)
            local owned = mine and rec.b and PG.Have and PG.Have(rec.b) > 0
            if pl.price and not owned then total = total + pl.price end
            -- what it costs reads with where it comes from, rather than as a bare figure on the right
            local sub = pl.sub
            if owned then sub = (sub and (sub .. "   ·   ") or "") .. "|cff66dd77in bags|r" .. DIM
            elseif pl.price then sub = (sub and (sub .. "   ·   ") or "") .. "|r" .. Addon.Money(pl.price) .. DIM end
            local alts = others(slug, rec)
            if #alts > 0 then sub = (sub and (sub .. "   ·   ") or "") .. "|r" .. "Known by " .. table.concat(alts, ", ") end
            local k1 = rec.k and rec.k[1] or 0
            lines:Line(PG.ItemIcon(rec.i, slug), (rec.m == "t" and "|cffffffff" or "|cffc69bff") .. pl.name .. "|r", "", {
                item = rec.b or rec.i, h = 36, iconSize = 18, wrap = true,
                sub = sub and (DIM .. sub .. "|r") or nil,
                lead = (k1 > skill and "|cffff6666" or DIM) .. k1 .. "|r", leadW = 30, rightW = 80,
                spot = (mine and not owned and pl.spot) or nil, pinSpace = mine,
                itemNote = #pl.lines > 1 and table.concat(pl.lines, "\n") or nil,
            })
        end
        if #list == 0 then lines:Text(DIM .. "Nothing to learn here.|r") end
        lines:Done()
        return #list, total
    end

    page.refresh = function()
        local mine = R.CharKey()
        if page.char == mine then page.char = nil end
        if not page.slug or not (PG and PG.Prof(page.slug)) then
            local have = profList()
            local cur = R.current and PG.ForName(R.current)
            page.slug = (not page.char and cur and saved(cur.slug) and cur.slug) or (have[1] and have[1].slug) or "alchemy"
        end
        local e = saved(page.slug)
        local name
        for _, c in ipairs(R.Chars()) do
            if c.key == (page.char or mine) then name = R.ClassText(c.name, c.class) end
        end
        who:SetText(name or R.ClassText(UnitName("player") or "?", select(2, UnitClass("player"))))
        local pp = PG.Prof(page.slug)
        pick:SetText(pp and pp.name or "?")
        -- a profession not learnt only has recipes to learn; the choice made for the others is kept
        local view = e and page.view or 2
        seg:SetValue(view)
        seg:SetShown(e ~= nil)
        filt:ClearAllPoints()
        if e then filt:SetPoint("LEFT", seg, "RIGHT", 8, 0) else filt:SetPoint("LEFT", pick, "RIGHT", 8, 0) end
        for _, f in ipairs(FILTERS) do if f[1] == page.filter then filt:SetText(f[2]) end end
        local learn = view == 2
        filt:SetShown(learn)
        tbl:SetShown(not learn)
        if lines then lines.scroll:SetShown(learn) end
        if learn then
            local n, total = paintLearn(page.slug, e)
            local bits = { "Skill " .. (e and e.rank and e.max and (e.rank .. " / " .. e.max) or "0"), n .. " to learn" }
            if total > 0 then bits[#bits + 1] = Addon.Money(total) .. " for them all" end
            info:SetText(table.concat(bits, "   ·   "))
        else
            info:SetText(("Skill %s   ·   %d recipes   ·   prices from your last auction scan (%s)"):format(
                e.rank and e.max and (e.rank .. " / " .. e.max) or "?", #e.list, AH.Ago(AH.LastScan())))
            tbl:Set(e.list)
        end
    end
    R.OnChange(function() if page:IsVisible() then page.refresh() end end)
    AH.OnChange(function() if page:IsVisible() and not AH.Scanning() then page.refresh() end end)
    if PG and PG.OnItemInfo then PG.OnItemInfo(function() if page:IsVisible() then page.refresh() end end) end
    page:HookScript("OnShow", function() Addon.Perf.Time("Professions: My Recipes", page.refresh) end)
end

local panel, tab
local PANEL_W, PANEL_MAX = 420, 560
local function hostFrame()
    return (_G.ProfessionsFrame and _G.ProfessionsFrame:IsShown() and _G.ProfessionsFrame)
        or (_G.TradeSkillFrame and _G.TradeSkillFrame:IsShown() and _G.TradeSkillFrame)
        or (_G.CraftFrame and _G.CraftFrame:IsShown() and _G.CraftFrame)
end

local function buildPanel()
    kit()
    panel = CreateFrame("Frame", "FojjiCoreProfessionPrices", UIParent)
    panel:SetSize(PANEL_W, 460)
    panel:SetFrameStrata("HIGH")
    panel:EnableMouse(true)
    K.Surface(panel, "frame", 0.97, "border", 1)
    -- which profession to show: any you know, not only the last one opened
    panel.pick = K.Dropdown(panel, 190, function(self)
        local items = {}
        for _, prof in ipairs(R.Known()) do
            items[#items + 1] = { text = prof, selected = panel.prof == prof, onClick = function() panel.prof = prof panel:Refresh() end }
        end
        if #items == 0 then items[1] = { text = "Open a profession window first", disabled = true } end
        K.openMenu(self, items)
    end)
    panel.pick:SetPoint("TOPLEFT", 12, -10)
    panel.pick:SetHeight(24)
    local close = K.Button(panel, "", 22, 22, nil, "close-cross")
    close:SetPoint("TOPRIGHT", -8, -10)
    close:SetScript("OnClick", function() panel:Hide() end)
    -- a switch with its name before it, as settings are shown elsewhere
    local cb = K.Switch(panel, function(on)
        Addon.SetHideCopper(on)
        panel:Refresh()
    end)
    cb:SetPoint("RIGHT", close, "LEFT", -10, 0)
    cb:SetValue(Addon.HideCopper())
    local cbLabel = K.T(panel, 12, "text", "RIGHT")
    cbLabel:SetPoint("RIGHT", cb, "LEFT", -8, 0)
    cbLabel:SetText("Hide copper")
    K.setFont(panel.pick.label, 12)
    panel.sub = K.T(panel, 11, "dim")
    panel.sub:SetPoint("TOPLEFT", panel.pick, "BOTTOMLEFT", 2, -6)
    panel.sub:SetPoint("RIGHT", -40, 0)
    panel.sub:SetJustifyH("LEFT")
    -- the cheapest skill point at your skill now, on a line of its own (it wraps when it must)
    panel.best = K.T(panel, 11, "dim")
    panel.best:SetPoint("TOPLEFT", panel.sub, "BOTTOMLEFT", 0, -5)
    panel.best:SetPoint("RIGHT", -12, 0)
    panel.best:SetJustifyH("LEFT")
    panel.best:SetWordWrap(true)
    panel.table = RecipeTable(panel)
    panel.table:SetPoint("TOPLEFT", 12, -62)
    panel.table:SetPoint("BOTTOMRIGHT", -12, 12)
    function panel:Refresh()
        if not self.prof or not R.Get(self.prof) then self.prof = R.current or R.Known()[1] end
        local prof = self.prof
        local p = prof and R.Get(prof)
        self.pick:SetText(prof and (prof .. " prices") or "No professions yet")
        self.sub:SetText("Auction scan: " .. AH.Ago(AH.LastScan()))
        local PGx = Addon.ProfGuide
        local found = prof and PGx and PGx.ForName and PGx.ForName(prof)
        local line = ""
        if found and PGx.BestNow then
            local b = PGx.BestNow(found.slug, PGx.Skill(found.slug))[1]
            if b and b.per then
                line = "Cheapest skill point now: |cffffffff" .. b.rec.n .. "|r  " .. (b.per < 0 and ("|cff66dd77+|r" .. money(-b.per)) or money(b.per))
                    .. "  " .. math.floor(b.chance * 100 + 0.5) .. "% chance"
            end
        end
        self.best:SetText(line)
        local drop = 62
        if line ~= "" then drop = drop + math.max(12, math.ceil(self.best:GetStringHeight() or 12)) + 7 end
        self.table:ClearAllPoints()
        self.table:SetPoint("TOPLEFT", 12, -drop)
        self.table:SetPoint("BOTTOMRIGHT", -12, 12)
        self.table:Set(p and p.list or {})
        -- grow sideways, within reason, until the longest name fits
        local want = math.max(PANEL_W, math.min(PANEL_MAX, (self.table.wantW or 0) + 12 + 12 + 12))
        if math.abs(want - self:GetWidth()) > 0.5 then
            self:SetWidth(want)
            self.table:Layout()
        end
    end
    R.OnChange(function() if panel:IsShown() then panel:Refresh() end end)
    panel:Hide()
end

local function placeTab()
    local host = hostFrame()
    if not host then if tab then tab:Hide() end if panel then panel:Hide() end return end
    kit()
    if not tab then
        tab = K.Button(UIParent, "Prices", 86, 24, "primary", "icon-stats")
        tab:SetFrameStrata("HIGH")
        K.Tip(tab, "Prices", "What each recipe costs to make and sells for, from your last auction house scan.")
        tab:SetScript("OnClick", function()
            if not panel then buildPanel() end
            if panel:IsShown() then panel:Hide() else
                panel:ClearAllPoints()
                -- sit past the FojjiCore Professions button on the window's edge instead of on top of it
                local host = hostFrame() or UIParent
                local side = _G.FojjiCoreProfessionsTab
                local gap = (side and side:IsShown() and side.host == host) and (side:GetWidth() + 6) or 4
                panel:SetPoint("TOPLEFT", host, "TOPRIGHT", gap, 0)
                panel:SetHeight(math.max(360, (hostFrame() and hostFrame():GetHeight()) or 460))
                -- from a profession's own window, show that one; otherwise keep the last pick
                local own = (_G.TradeSkillFrame and _G.TradeSkillFrame:IsShown()) or (_G.CraftFrame and _G.CraftFrame:IsShown())
                if own and R.current then panel.prof = R.current end
                panel:Show()
                panel:Refresh()
            end
        end)
    end
    tab:SetParent(host)
    tab:SetFrameStrata("HIGH")
    tab:ClearAllPoints()
    tab:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -6, 4)
    tab:Show()
end

local f = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE", "CRAFT_SHOW", "CRAFT_CLOSE" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function() C_Timer.After(0.1, placeTab) end)
