local Addon = FojjiCoreNS
local GM = Addon and Addon.GuildMats
if not (GM and Addon.Guild) then return end

-- The soulbound materials board: what the Guild tab's right-hand pane shows while nobody is
-- picked. Every bind on pickup material recipes ask for, with how many the guild holds; open one
-- for who holds it and the recipes that take it. Columns are sized from the text they hold, and
-- give way (the holder count first) before a name would be shortened.
local G = Addon.Guild
local K
local ROW_H, HEAD_H = 26, 96
local GREY = "|cff8a8f98"
local ONLINE, VIA, OFFLINE = { 0.30, 0.85, 0.42 }, { 1.00, 0.76, 0.22 }, { 0.36, 0.38, 0.42 }

local function textW(text, size) return K.TextWidth(text, size) end
local function elides(fs) fs.fcElide = true fs:SetWordWrap(false) return fs end
local function fit(b, minW)
    b:SetWidth(math.max(minW or 0, K.OwnWidth(b.label) + 24))
    return b:GetWidth()
end
local function shortAgo(t)
    local s = ((GetServerTime and GetServerTime()) or time()) - (tonumber(t) or 0)
    if not t or s < 0 then return "" end
    if s < 3600 then return s < 90 and "now" or (math.floor(s / 60) .. "m") end
    if s < 86400 then return math.floor(s / 3600) .. "h" end
    return math.floor(s / 86400) .. "d"
end
local function itemName(id)
    local PG = Addon.ProfGuide
    if PG and PG.ItemName then return PG.ItemName(id) end
    local D = Addon.ProfessionData
    local d = D and D.items and D.items[id]
    return d and d[1] or ("item " .. id)
end
local function itemText(id, name)
    local PG = Addon.ProfGuide
    if PG and PG.ItemText then return PG.ItemText(id) end
    return "|cffffffff" .. name .. "|r"
end
-- who to whisper for a holder: the character itself, or its owner when that's who is on
local function tellTarget(h)
    local target = (not h.mine and (h.online and h.key or (h.via and h.mainKey))) or nil
    if target and target:match("%-(.+)$") == (G.MyKey() or ""):match("%-(.+)$") then target = G.Short(target) end
    return target
end
local function byState(a, b)
    local sa = a.h.online and 1 or (a.h.via and 2 or 3)
    local sb = b.h.online and 1 or (b.h.via and 2 or 3)
    if sa ~= sb then return sa < sb end
    if a.n ~= b.n then return a.n > b.n end
    return a.h.name < b.h.name
end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- host: { VList, state (the Guild tab's: online, narrow), whisper(name), back() }
function GM.Board(parent, host)
    K = Addon.UIKit
    local GR = Addon.GuildRecipes
    local state = { query = "", sort = "held", desc = true, open = {}, seen = {} }
    local cols = { num = 40, side = 50, showSide = true }
    local board = CreateFrame("Frame", nil, parent)
    board:SetPoint("TOPLEFT", 1, -1)
    board:SetPoint("BOTTOMRIGHT", -1, 1)
    board:SetFrameLevel(parent:GetFrameLevel() + 10)
    board:Hide()

    -- the heading: title, what it is, three figures at the right; then the search and the count
    local head = CreateFrame("Frame", nil, board)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(HEAD_H)
    local mark = K.solid(head:CreateTexture(nil, "ARTWORK"), "accent", 1)
    mark:SetSize(3, 16)
    mark:SetPoint("TOPLEFT", 12, -13)
    local title = K.T(head, 16, "white", "LEFT", true)
    title:SetPoint("TOPLEFT", 23, -12)
    local sub = K.T(head, 10, "dim", "LEFT", true)
    sub:SetPoint("TOPLEFT", 12, -38)
    local back = K.Button(head, "Back", 60, 28)
    back:SetPoint("TOPRIGHT", -12, -12)
    back:SetScript("OnClick", function() if host.back then host.back() end end)
    back:Hide()
    local cells = {}
    for i, label in ipairs({ "Materials", "Holders", "Online" }) do
        local c = CreateFrame("Frame", nil, head)
        c:SetHeight(34)
        c.num = K.T(c, 16, "white", "RIGHT", true)
        c.num:SetPoint("TOPRIGHT", 0, 0)
        c.label = K.T(c, 10, "dim", "RIGHT", true)
        c.label:SetPoint("BOTTOMRIGHT", 0, 0)
        c.label:SetText(label)
        if i > 1 then
            c.rule = K.solid(c:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            c.rule:SetPoint("TOPLEFT", -11, -2)
            c.rule:SetPoint("BOTTOMLEFT", -11, 2)
            K.PixelLine(c.rule, true)
        end
        cells[i] = c
    end
    local search = K.Search(head, 240, function(text)
        text = text or ""
        if text == state.query then return end
        state.query = text
        board:Refresh()
    end)
    search:SetPoint("TOPLEFT", 12, -60)
    search:SetHeight(26)
    search.hint:SetText("Material, recipe or player...")
    elides(search.hint)
    search.hint:SetPoint("RIGHT", -8, 0)
    local countText = K.T(head, 10, "dim", "RIGHT", true)
    countText:SetPoint("RIGHT", head, "TOPRIGHT", -12, -73)
    local rule = K.solid(head:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    K.PixelLine(rule)
    local empty = K.T(board, 12, "dim", "CENTER", true)
    empty:SetPoint("TOPLEFT", 20, -(HEAD_H + 64))
    empty:SetPoint("TOPRIGHT", -20, -(HEAD_H + 64))
    empty:SetWordWrap(true)

    -- column headings: click one to sort by it, again to turn it round
    local sortBar = CreateFrame("Frame", nil, board)
    sortBar:SetPoint("TOPLEFT", 0, -HEAD_H)
    sortBar:SetPoint("TOPRIGHT", -19, -HEAD_H)
    sortBar:SetHeight(22)
    K.solid(sortBar:CreateTexture(nil, "BACKGROUND"), "field", 0.6):SetAllPoints()
    local sortBtns = {}
    local function paintSort()
        for key, b in pairs(sortBtns) do
            local on = state.sort == key
            b.text:SetColorName(on and "accent" or (b.hover and "white" or "dim"))
            b.arrow:SetTexture(K.TEX .. ((on and state.desc) and "icon-chevron-up" or "icon-chevron-down"))
            b.arrow:SetColorName(on and "accent" or "dim")
            b.arrow:SetAlpha(on and 1 or 0.35)
        end
    end
    local headW = {}
    for _, def in ipairs({ { "name", "Material" }, { "holders", "Holders" }, { "held", "Held" } }) do
        local key = def[1]
        local b = CreateFrame("Button", nil, sortBar)
        b:SetHeight(22)
        b.text = K.T(b, 10, "dim", key == "name" and "LEFT" or "RIGHT", true)
        b.text:SetText(def[2])
        b.arrow = K.Glyph(b, "icon-chevron-down", 10, "dim")
        if key == "name" then
            b.text:SetPoint("LEFT", 4, 0)
            b.arrow:SetPoint("LEFT", b.text, "RIGHT", 4, 0)
        else
            b.arrow:SetPoint("RIGHT", -2, 0)
            b.text:SetPoint("RIGHT", b.arrow, "LEFT", -3, 0)
        end
        headW[key] = textW(def[2], 11) + 4 + 3 + 10 + 4
        b:SetWidth(headW[key])
        b:SetScript("OnClick", function()
            if state.sort == key then state.desc = not state.desc else state.sort, state.desc = key, key ~= "name" end
            board:Refresh()
        end)
        b:SetScript("OnEnter", function(self) self.hover = true paintSort() end)
        b:SetScript("OnLeave", function(self) self.hover = nil paintSort() end)
        sortBtns[key] = b
    end

    -- a row's background: the open material is tinted, the pointer lightens whatever it is on
    local function rest(r)
        local it = r.item
        if not it then return end
        local on = r.hover
        if it.kind == "mat" then
            if it.open then
                local cr, cg, cb = K.C("accent")
                r.bg:SetVertexColor(cr, cg, cb, on and 0.2 or 0.13)
            else
                r.bg:SetVertexColor(1, 1, 1, on and 0.06 or (r.even and 0.025 or 0))
            end
        elseif it.kind == "holder" or it.kind == "use" then
            r.bg:SetVertexColor(1, 1, 1, on and 0.06 or 0)
            r.tell:SetColorName(on and "accent" or "dim")
        else
            r.bg:SetVertexColor(1, 1, 1, 0)
        end
    end
    local function tip(self)
        local it = self.item
        if not (it and GameTooltip) then return end
        if it.kind == "mat" then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if GameTooltip.SetItemByID then GameTooltip:SetItemByID(it.id) end
            if (GameTooltip.NumLines and GameTooltip:NumLines() or 0) == 0 then GameTooltip:AddLine(it.name, 1, 1, 1) end
            GameTooltip:AddDoubleLine("Held in the guild", tostring(it.total), 0.6, 0.62, 0.66, 1, 1, 1)
            GameTooltip:Show()
        elseif it.kind == "holder" then
            local h = it.h
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(G.ClassText(h.name, h.class))
            if h.me then GameTooltip:AddLine("This is you", 0.75, 0.78, 0.82) end
            if h.main then GameTooltip:AddLine(h.mine and "One of your characters" or ("One of " .. h.main .. "'s characters"), 0.75, 0.78, 0.82) end
            if not h.mine then
                GameTooltip:AddLine(h.online and "Online" or (h.via and (h.main .. " is online") or "Offline"),
                    h.online and 0.3 or 0.6, h.online and 0.85 or 0.62, h.online and 0.42 or 0.66)
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine(it.mat, tostring(it.n), 1, 0.82, 0, 1, 1, 1)
            if h.t then GameTooltip:AddLine("Counted " .. G.Ago(h.t), 0.6, 0.62, 0.66) end
            GameTooltip:Show()
        elseif it.kind == "use" then
            local v, u = it.view, it.u
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if v.item and GameTooltip.SetItemByID then GameTooltip:SetItemByID(v.item)
            elseif v.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(v.spell) end
            if (GameTooltip.NumLines and GameTooltip:NumLines() or 0) == 0 then GameTooltip:AddLine(v.name, 1, 1, 1) end
            if v.level then GameTooltip:AddDoubleLine(G.ByCode[u.code].name .. " skill needed", tostring(v.level), 0.6, 0.62, 0.66, 1, 1, 1) end
            GameTooltip:AddDoubleLine(it.mat .. " needed", tostring(u.count), 0.6, 0.62, 0.66, 1, 1, 1)
            if G.MyKnows and G.MyKnows(u.code, u.rec.s) == true then GameTooltip:AddLine("You can make this.", K.C("accent")) end
            GameTooltip:Show()
        end
    end
    local function makeRow(p)
        local r = CreateFrame("Button", nil, p)
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0)
        r.bg:SetAllPoints()
        -- an opened material's block: a darker panel, a rail down from the arrow, a line to close it
        r.inset = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.inset:SetColorTexture(0, 0, 0, 0.26)
        r.inset:SetPoint("TOPLEFT", 14, 0)
        r.inset:SetPoint("BOTTOMRIGHT", 0, 0)
        r.rail = K.solid(r:CreateTexture(nil, "ARTWORK"), "accent", 0.75)
        r.rail:SetWidth(2)
        r.foot = K.solid(r:CreateTexture(nil, "ARTWORK"), "border", 1)
        Addon.UIKit.PixelLine(r.foot)
        r.foot:SetPoint("BOTTOMLEFT", 14, 0)
        r.foot:SetPoint("BOTTOMRIGHT", 0, 0)
        r.line = K.solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        K.PixelLine(r.line)
        r.arrow = K.Glyph(r, "icon-chevron-right", 10, "dim")
        r.arrow:SetPoint("LEFT", 10, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.Crop(r.icon)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetTexture(K.WHITE)
        r.dot:SetSize(7, 7)
        r.dot:SetPoint("LEFT", 52, 0)
        r.pip = r:CreateTexture(nil, "ARTWORK")
        r.pip:SetTexture(K.WHITE)
        r.pip:SetSize(6, 6)
        r.name = elides(K.T(r, 12, "text", "LEFT", true))
        r.side = K.T(r, 10, "dim", "RIGHT", true)
        r.num = K.T(r, 11, "white", "RIGHT", true)
        r.tell = K.Glyph(r, "icon-gossip", 12, "dim")
        r.chip = (GR and GR.Chip) and GR.Chip(r) or nil
        r:SetScript("OnEnter", function(self)
            self.hover = true
            rest(self)
            tip(self)
        end)
        r:SetScript("OnLeave", function(self)
            self.hover = nil
            rest(self)
            if GameTooltip then GameTooltip:Hide() end
        end)
        r:SetScript("OnClick", function(self, button)
            local it = self.item
            if not it then return end
            local link = Addon.IsLinkClick and Addon.IsLinkClick(button)
            if it.kind == "mat" then
                if link then return end
                state.open[it.id] = (not state.open[it.id]) or nil
                board:Refresh()
            elseif it.kind == "holder" then
                if it.target and host.whisper then host.whisper(it.target) end
            elseif it.kind == "use" then
                if link and it.view.item then return end
                if GameTooltip then GameTooltip:Hide() end
                if Addon.OpenGuild then Addon.OpenGuild(it.u.rec.n, self) end
            end
        end)
        if Addon.ShiftLinkItem then
            Addon.ShiftLinkItem(r, function(self)
                local it = self.item
                return it and ((it.kind == "mat" and it.id) or (it.kind == "use" and it.view.item)) or nil
            end)
        end
        return r
    end
    local function paintRow(r, it, w)
        r.item = it
        local kind = it.kind
        local mat, holder, use = kind == "mat", kind == "holder", kind == "use"
        local child = holder or use or kind == "cap"
        r.inset:SetShown(child)
        r.rail:SetShown(child or (mat and it.open) or false)
        r.rail:ClearAllPoints()
        r.rail:SetPoint("TOPLEFT", 14, (mat and it.open) and -21 or 0)
        r.rail:SetPoint("BOTTOMLEFT", 14, 0)
        r.foot:SetShown(child and it.last or false)
        r.arrow:SetShown(mat)
        r.icon:SetShown(mat or use)
        r.dot:SetShown(holder)
        r.name:ClearAllPoints()
        r.side:ClearAllPoints()
        r.num:ClearAllPoints()
        r.icon:ClearAllPoints()
        r.name:SetAlpha(1)
        r.icon:SetAlpha(1)
        if r.icon.SetDesaturated then r.icon:SetDesaturated(false) end
        local showSide, showNum, showPip, showTell, showChip, showLine = false, false, false, false, false, false
        local x = w - 8
        if mat then
            r.arrow:SetTexture(K.TEX .. (it.open and "icon-chevron-down" or "icon-chevron-right"))
            r.arrow:SetColorName(it.open and "accent" or "dim")
            r.icon:SetSize(20, 20)
            r.icon:SetPoint("LEFT", 26, 0)
            r.icon:SetTexture(it.icon or K.QUESTION)
            showNum = true
            r.num:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.num:SetWidth(cols.num)
            r.num:SetText(it.total > 0 and tostring(it.total) or "-")
            r.num:SetColorName(it.total > 0 and "white" or "dim")
            x = x - cols.num - 12
            if cols.showSide then
                local n = #it.list
                showSide = true
                r.side:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.side:SetWidth(cols.side)
                r.side:SetText(n > 0 and tostring(n) or "-")
                r.side:SetColorName(n > 0 and "text" or "dim")
                if n > 0 then
                    -- lit when one of them can be reached now
                    local c = it.on > 0 and ONLINE or (it.via > 0 and VIA or OFFLINE)
                    showPip = true
                    r.pip:SetVertexColor(c[1], c[2], c[3], 1)
                    r.pip:ClearAllPoints()
                    r.pip:SetPoint("RIGHT", r, "LEFT", x - textW(tostring(n), 11) - 3, 0)
                end
                x = x - cols.side - 12
            end
            r.name:SetPoint("LEFT", 54, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.name:SetColorName("text")
            r.name:SetText(it.text)
            if it.total == 0 then
                r.name:SetAlpha(0.6)
                r.icon:SetAlpha(0.6)
                if r.icon.SetDesaturated then r.icon:SetDesaturated(true) end
            end
        elseif holder then
            local h = it.h
            local c = h.online and ONLINE or (h.via and VIA or OFFLINE)
            r.dot:SetVertexColor(c[1], c[2], c[3], 1)
            showNum = true
            r.num:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.num:SetWidth(cols.num)
            r.num:SetText(tostring(it.n))
            r.num:SetColorName("white")
            x = x - cols.num - 12
            if cols.showSide then
                showSide = true
                r.side:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.side:SetWidth(cols.side)
                r.side:SetText(shortAgo(h.t))
                r.side:SetColorName("dim")
                x = x - cols.side - 12
            end
            -- a speech mark after the name of someone who can be whispered, where there's room for it
            local nameW = textW(it.label, 12)
            if it.target and 66 + nameW + 6 + 12 <= x then
                showTell = true
                r.tell:ClearAllPoints()
                r.tell:SetPoint("LEFT", r, "LEFT", 66 + nameW + 6, 0)
            end
            r.name:SetPoint("LEFT", 66, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.name:SetColorName("text")
            r.name:SetText(it.label)
        elseif use then
            local v = it.view
            r.icon:SetSize(16, 16)
            r.icon:SetPoint("LEFT", 50, 0)
            r.icon:SetTexture(v.icon or K.QUESTION)
            if r.chip then
                showChip = r.chip:Set(it.crafters, it.u.rec)
                if showChip then
                    r.chip:ClearAllPoints()
                    r.chip:SetPoint("RIGHT", r, "LEFT", x, 0)
                end
            end
            x = x - cols.num - 12
            -- the profession and the amount beside the name, said more briefly when the name needs the room
            local side = K.PickFit(x - 72 - textW(it.label, 12) - 12, 11, it.sideLong, it.sideShort)
            if side ~= "" then
                showSide = true
                r.side:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.side:SetWidth(textW(side, 11))
                r.side:SetText(side)
                r.side:SetColorName("dim")
                x = x - textW(side, 11) - 12
            end
            r.name:SetPoint("LEFT", 72, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.name:SetColorName("text")
            r.name:SetText(it.label)
        else
            local left = kind == "cap" and 50 or 12
            r.name:SetPoint("LEFT", left, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.name:SetColorName("dim")
            r.name:SetText(it.text or "")
            if kind == "section" then
                -- a heading between the two halves of the list, with a line running out from it
                local from = left + textW(it.text, 12) + 10
                if from < x - 20 then
                    showLine = true
                    r.line:ClearAllPoints()
                    r.line:SetPoint("LEFT", r, "LEFT", from, 0)
                    r.line:SetPoint("RIGHT", r, "LEFT", x, 0)
                end
            end
        end
        r.side:SetShown(showSide)
        r.num:SetShown(showNum)
        r.pip:SetShown(showPip)
        r.tell:SetShown(showTell)
        r.line:SetShown(showLine)
        if r.chip and not showChip then r.chip:Hide() end
        rest(r)
    end
    local list = host.VList(board, makeRow, paintRow, ROW_H)
    list.scroll:SetPoint("TOPLEFT", 0, -(HEAD_H + 23))
    list.scroll:SetPoint("BOTTOMRIGHT", -19, 0)

    local views = setmetatable({}, { __mode = "k" })
    local function viewOf(u)
        local v = views[u]
        if not v then
            local rec = u.rec
            if GR and GR.View then
                v = GR.View(u.code, rec)
            else
                v = { name = rec.n or "?", item = rec.i, spell = rec.s, level = rec.k and rec.k[1], icon = G.ByCode[u.code].icon }
            end
            local q = v.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[v.quality]
            v.label = (q and q.hex or "|cffffffff") .. v.name .. "|r"
            views[u] = v
        end
        return v
    end

    -- the heading's texts and figures, placed from the room there is
    local function layoutHead(W, kinds, people, online)
        local room = W - 24
        local backW = 0
        if host.state.narrow then
            backW = fit(back, 50) + 10
            back:Show()
        else
            back:Hide()
        end
        local figures = { kinds, people, online }
        local total = 0
        for i, c in ipairs(cells) do
            local text = tostring(figures[i])
            c.num:SetText(text)
            local w = math.max(textW(text, 16), textW(c.label:GetText(), 10))
            c:SetWidth(w)
            total = total + w + (i > 1 and 22 or 0)
        end
        if online > 0 then cells[3].num:SetTextColor(ONLINE[1], ONLINE[2], ONLINE[3]) else cells[3].num:SetColorName("dim") end
        cells[1].num:SetColorName(kinds > 0 and "white" or "dim")
        cells[2].num:SetColorName(people > 0 and "white" or "dim")
        local name = K.PickFit(room - backW - 11, 16, "Soulbound materials", "Soulbound")
        title:SetText(name)
        local showCells = name == "Soulbound materials" and 11 + textW(name, 16) + 24 + total <= room - backW
        local x = -12 - backW
        for i = #cells, 1, -1 do
            local c = cells[i]
            c:SetShown(showCells)
            c:ClearAllPoints()
            c:SetPoint("TOPRIGHT", head, "TOPRIGHT", x, -11)
            x = x - c:GetWidth() - 22
        end
        local subRoom = room - backW - (showCells and (total + 24) or 0)
        if showCells then
            sub:SetText(K.PickFit(subRoom, 11, "Bind on pickup materials, and who in the guild holds them", "Bind on pickup materials"))
        else
            -- no room for the figures: the line under the title says them
            sub:SetText(K.PickFit(subRoom, 11,
                kinds .. " held   ·   " .. plural(people, "holder", "holders") .. "   ·   " .. online .. " online",
                plural(people, "holder", "holders") .. " · " .. online .. " online", online .. " online"))
        end
    end

    function board:Refresh()
        if not self:IsVisible() then return end
        GM.Resolve()
        local W = self:GetWidth() or 0
        if W < 60 then W = math.max(200, (parent:GetWidth() or 400) - 2) end
        local listW = W - 19
        local PG = Addon.ProfGuide
        local inGuild = G.InGuild()
        local onlineOnly = host.state.online and true or false
        local q = state.query:lower():gsub("^%s+", ""):gsub("%s+$", "")
        local holders = inGuild and GM.Holders() or {}
        local all = GM.Materials()
        local held, others = {}, {}
        local seenPeople, people, online, kinds = {}, 0, 0, 0
        for _, m in ipairs(all) do
            local name = itemName(m.id)
            local e = { kind = "mat", id = m.id, name = name, uses = m.uses or {}, list = {}, total = 0, on = 0, via = 0 }
            for _, x in ipairs(holders[m.id] or {}) do
                local h = x.h
                if not onlineOnly or h.online or h.via then
                    e.list[#e.list + 1] = x
                    e.total = e.total + x.n
                    if h.online then e.on = e.on + 1 elseif h.via then e.via = e.via + 1 end
                    if not seenPeople[h.key] then
                        seenPeople[h.key] = true
                        people = people + 1
                        if h.online or h.via then online = online + 1 end
                    end
                end
            end
            if e.total > 0 then kinds = kinds + 1 end
            local hit = q == "" or name:lower():find(q, 1, true) ~= nil
            if not hit then
                for _, u in ipairs(e.uses) do
                    if u.rec.n:lower():find(q, 1, true) then hit = true break end
                end
            end
            if not hit then
                for _, x in ipairs(e.list) do
                    if x.h.name:lower():find(q, 1, true) or (x.h.main and x.h.main:lower():find(q, 1, true)) then hit = true break end
                end
            end
            if hit then
                e.text = itemText(m.id, name)
                e.icon = PG and PG.ItemIcon and PG.ItemIcon(m.id) or nil
                table.sort(e.list, byState)
                if e.total > 0 then held[#held + 1] = e else others[#others + 1] = e end
            end
        end
        local sort, desc = state.sort, state.desc
        table.sort(held, function(a, b)
            local x, y
            if sort == "holders" then x, y = #a.list, #b.list elseif sort == "held" then x, y = a.total, b.total end
            if x and x ~= y then if desc then return x > y else return x < y end end
            if a.name ~= b.name then
                if sort == "name" and desc then return a.name > b.name end
                return a.name < b.name
            end
            return a.id < b.id
        end)
        table.sort(others, function(a, b)
            if a.name ~= b.name then return a.name < b.name end
            return a.id < b.id
        end)
        -- the first few materials somebody holds start opened; after that it's as you left them
        local opened = 0
        for _ in pairs(state.open) do opened = opened + 1 end
        for _, e in ipairs(held) do
            if not state.seen[e.id] then
                state.seen[e.id] = true
                if opened < 3 then
                    state.open[e.id] = true
                    opened = opened + 1
                end
            end
        end

        -- rows: each material, and under an opened one who holds it and what takes it
        local rows = {}
        local numW, sideW, nameW = headW.held - 2, headW.holders - 2, 0
        local chipW = (GR and GR.ChipWidth) and GR.ChipWidth() or 34
        local function add(e)
            e.open = state.open[e.id] and true or false
            rows[#rows + 1] = e
            numW = math.max(numW, textW(tostring(e.total), 12))
            sideW = math.max(sideW, textW(tostring(#e.list), 11) + 9)
            nameW = math.max(nameW, textW(e.text, 12))
            if not e.open then return end
            if #e.list > 0 then
                rows[#rows + 1] = { kind = "cap", text = "Held by" }
                for _, x in ipairs(e.list) do
                    local h = x.h
                    rows[#rows + 1] = { kind = "holder", h = h, n = x.n, mat = e.name, target = tellTarget(h),
                        label = G.ClassText(h.name, h.class) .. (h.me and ("  " .. GREY .. "you|r") or (h.main and ("  " .. GREY .. (h.mine and "yours" or h.main) .. "|r") or "")) }
                    numW = math.max(numW, textW(tostring(x.n), 12))
                    sideW = math.max(sideW, textW(shortAgo(h.t), 11))
                end
            end
            if #e.uses > 0 then
                rows[#rows + 1] = { kind = "cap", text = "Used in" }
                for _, u in ipairs(e.uses) do
                    local v = viewOf(u)
                    local prof = G.ByCode[u.code].name .. (v.level and (" " .. v.level) or "")
                    rows[#rows + 1] = { kind = "use", u = u, view = v, label = v.label, mat = e.name,
                        sideLong = prof .. "   ·   takes " .. u.count, sideShort = "takes " .. u.count,
                        crafters = (GR and GR.Crafters) and GR.Crafters("spell", u.rec.s) or nil }
                end
                numW = math.max(numW, chipW)
            end
            if rows[#rows] ~= e then rows[#rows].last = true end
        end
        local shown = #held + #others
        if shown > 0 then
            if not inGuild then
                rows[1] = { kind = "lead", text = "You're not in a guild." }
            elseif #held == 0 and q == "" then
                rows[1] = { kind = "lead", text = K.PickFit(listW - 20, 12,
                    onlineOnly and "Nobody holding any of these is online." or "Nobody in the guild holds any of these yet.",
                    onlineOnly and "No holder online." or "Nobody holds any yet.") }
            end
            for _, e in ipairs(held) do add(e) end
            if #held > 0 and #others > 0 then
                rows[#rows + 1] = { kind = "section", text = onlineOnly and "No holder online" or "Not held by anyone" }
            end
            for _, e in ipairs(others) do add(e) end
            if GM.Resolving() then rows[#rows + 1] = { kind = "lead", text = "Reading item data..." } end
            empty:SetText("")
        elseif q ~= "" then
            empty:SetText("No material matches.")
        elseif GM.Resolving() then
            empty:SetText("Reading item data...")
        else
            empty:SetText("No recipe takes a soulbound material.")
        end
        cols.num, cols.side = numW, sideW
        -- the holder count gives way before a material's name would be shortened
        cols.showSide = listW - 54 - 8 - numW - 12 - sideW - 12 >= nameW

        local room = W - 24
        local base = plural(#all, "material", "materials")
        local of = q ~= "" and (shown .. " of ") or ""
        local searchW = math.max(130, math.min(240, room - 10 - textW(of .. base, 11)))
        search:SetWidth(searchW)
        countText:SetWidth(math.max(1, room - searchW - 10))
        countText:SetText(K.PickFit(room - searchW - 10, 11, of .. base, of .. tostring(#all)))
        layoutHead(W, kinds, people, online)

        list:Set(rows)
        local w = list.width or listW
        for _, b in pairs(sortBtns) do b:ClearAllPoints() end
        sortBtns.name:SetPoint("LEFT", 50, 0)
        sortBtns.held:SetPoint("RIGHT", sortBar, "LEFT", w - 8 + 2, 0)
        sortBtns.holders:SetShown(cols.showSide)
        if cols.showSide then sortBtns.holders:SetPoint("RIGHT", sortBar, "LEFT", w - 8 - numW - 12 + 2, 0) end
        sortBar:SetShown(#rows > 0)
        paintSort()
    end

    board:SetScript("OnSizeChanged", function(self) if self:IsVisible() then self:Refresh() end end)
    GM.OnChange(function() if board:IsVisible() then board:Refresh() end end)
    local PG = Addon.ProfGuide
    if PG and PG.OnItemInfo then
        PG.OnItemInfo(function() if board:IsVisible() then board:Refresh() end end)
    end
    return board
end
