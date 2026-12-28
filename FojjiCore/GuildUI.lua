local _, Addon = ...
if not (Addon.IsForever and Addon.Guild) then return end

-- The Guild tab of Professions: everyone's professions on the left, grouped by profession and
-- sorted by skill; the recipes of whoever you pick on the right. The search box also finds who can
-- make a recipe. While nobody is picked the right-hand side lists the soulbound materials the guild
-- holds (built by FojjiCore: Professions, GuildMatsUI.lua). Every column is sized from the text it has to hold, so nothing is cut off or
-- runs into its neighbour; the few texts that may be shortened (names, materials) say the rest
-- in their tooltip.
local G = Addon.Guild
local K
local ROW_H = 26
local GREY = "|cff8a8f98"
-- a skill as "195 / 225", or just "300" once there is nothing left to learn
local function rankOf(p, grey)
    if (p.m or 0) >= 300 and (p.r or 0) >= p.m then return tostring(p.r) end
    return p.r .. (grey and (GREY .. " / " .. p.m .. "|r") or (" / " .. p.m))
end
local ONLINE, VIA, OFFLINE = { 0.30, 0.85, 0.42 }, { 1.00, 0.76, 0.22 }, { 0.36, 0.38, 0.42 }
local NARROW = 640      -- below this the list and the recipes take turns instead of sitting side by side

local function classText(name, class) return G.ClassText(name, class) end
local function shortAgo(t)
    local s = ((GetServerTime and GetServerTime()) or time()) - (tonumber(t) or 0)
    if not t or s < 0 then return "" end
    if s < 3600 then return s < 90 and "now" or (math.floor(s / 60) .. "m") end
    if s < 86400 then return math.floor(s / 3600) .. "h" end
    return math.floor(s / 86400) .. "d"
end
local function whisper(name)
    if ChatFrameUtil and ChatFrameUtil.SendTell then ChatFrameUtil.SendTell(name)
    elseif ChatFrame_SendTell then ChatFrame_SendTell(name) end
end

local function textW(text, size) return K.TextWidth(text, size) end
local function ownW(fs) return K.OwnWidth(fs) end
-- a button exactly as wide as its label needs
local function fit(b, minW)
    local w = ownW(b.label) + 12 + (b.icon and 18 or 0) + 12
    b:SetWidth(math.max(minW or 0, w))
    return b:GetWidth()
end
local function pickFit(room, size, ...) return K.PickFit(room, size, ...) end
-- marks a text that may be shortened with "..." (its row or header says the rest in a tooltip)
local function elides(fs) fs.fcElide = true fs:SetWordWrap(false) return fs end

-- a scrolling list that only ever builds the rows that fit on screen
local function VList(parent, makeRow, paintRow, rowH)
    local ROW_H = rowH or ROW_H
    local s = K.ScrollFrame(parent)
    local content = CreateFrame("Frame", nil, s)
    content:SetSize(10, 10)
    s:SetScrollChild(content)
    local v = { scroll = s, content = content, rows = {}, items = {}, width = 300 }
    function v:Paint()
        local items = self.items
        local top = s:GetVerticalScroll() or 0
        local h = s:GetHeight() or 300
        if h < ROW_H then h = 300 end
        local w = s:GetWidth() or 0
        if w > 20 then content:SetWidth(w) self.width = w end
        local first = math.max(1, math.floor(top / ROW_H) + 1)
        local last = math.min(#items, first + math.ceil(h / ROW_H))
        local n = 0
        for i = first, last do
            n = n + 1
            local r = self.rows[n]
            if not r then r = makeRow(content) self.rows[n] = r end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
            r:SetSize(self.width, ROW_H)
            r.even = i % 2 == 0
            paintRow(r, items[i], self.width)
            r:Show()
        end
        for i = n + 1, #self.rows do self.rows[i]:Hide() end
    end
    function v:Set(items)
        self.items = items or {}
        content:SetHeight(math.max(10, #self.items * ROW_H))
        self:Paint()
    end
    s:HookScript("OnVerticalScroll", function() v:Paint() end)
    s:HookScript("OnSizeChanged", function() v:Paint() end)
    return v
end

local function build(page, opts)
    K = Addon.UIKit
    local state = { query = "", recipeQuery = "", online = false, typed = 0 }
    local ui = { state = state, page = page }
    page.guild = ui
    -- professions start folded; the ones you've opened are remembered as open
    local function opened()
        local db = G.Settings()
        if type(db.open) ~= "table" then db.open = {} end
        return db.open
    end
    local rebuild, showDetail, layout

    -- top row: search, online only, how many, sharing
    local top = CreateFrame("Frame", nil, page)
    top:SetPoint("TOPLEFT", 0, -58)
    top:SetPoint("TOPRIGHT", -18, -58)
    top:SetHeight(28)
    ui.top = top
    local search = K.Search(top, 300, function(text)
        text = text or ""
        if text == state.query then return end
        state.query = text
        state.typed = state.typed + 1
        local n = state.typed
        C_Timer.After(0.25, function() if n == state.typed then rebuild() end end)
        -- once the typing stops, fetch the recipes still missing for the professions that matched
        C_Timer.After(0.9, function()
            if n ~= state.typed or not page:IsVisible() then return end
            for code in pairs(ui.matched or {}) do G.AskStale(code) end
        end)
    end)
    search:SetPoint("LEFT", 0, 0)
    search.hint:SetText("Player, profession or recipe...")
    elides(search.hint)
    search.hint:SetPoint("RIGHT", -8, 0)
    ui.search = search
    local onlineBtn = K.Button(top, "Online only", 110, 28)
    onlineBtn:SetPoint("LEFT", search, "RIGHT", 8, 0)
    onlineBtn:SetScript("OnClick", function(self)
        state.online = not state.online
        self:SetKind(state.online and "primary" or "ghost")
        rebuild()
    end)
    ui.onlineBtn = onlineBtn
    local gear = K.Button(top, "", 28, 28, nil, "icon-gear")
    gear:SetPoint("RIGHT", 0, 0)
    K.Tip(gear, "Sharing", "What you share with your guild, and the guild crafter lines on tooltips.")
    gear:SetScript("OnClick", function(self)
        local GR = Addon.GuildRecipes
        local items = {
            { text = "Share my professions and materials", checked = G.SharingOn(), onClick = function() G.SetSharing(not G.SharingOn()) end },
            { text = "Include my other characters in this guild", checked = G.AltsOn(), onClick = function() G.SetAlts(not G.AltsOn()) end },
        }
        if GR and GR.TooltipsOn then
            items[#items + 1] = { text = "Show guild crafters on tooltips", checked = GR.TooltipsOn(), onClick = function() GR.SetTooltips(not GR.TooltipsOn()) end }
        end
        K.openMenu(self, items, 320)
    end)
    ui.gear = gear
    -- scan the whole guild: every profession that can be scanned now
    local scanAll = K.Button(top, "Scan all", 90, 28)
    scanAll:SetPoint("RIGHT", gear, "LEFT", -8, 0)
    scanAll:HookScript("OnEnter", function(self)
        local ok, n, people = G.ScanAllState()
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(Addon.TrText("Scan the whole guild"), 1, 1, 1)
        GameTooltip:AddLine(Addon.TrText(ok and ("Asks " .. people .. " guildmates online for their recipes, in " .. n .. (n == 1 and " profession." or " professions."))
            or (G.Calm and not G.Calm() and "Can't scan in a raid.")
            or "Nothing to ask for right now: every profession was scanned lately, or you have everyone's recipes."), 0.75, 0.78, 0.82, true)
        GameTooltip:Show()
    end)
    scanAll:HookScript("OnLeave", function() GameTooltip:Hide() end)
    scanAll:SetScript("OnClick", function()
        local n = G.ScanAll()
        if n == 0 then Addon.Print("Nothing to scan right now.") end
        rebuild()
    end)
    ui.scanAll = scanAll
    local status = K.T(top, 12, "dim", "RIGHT", true)
    status:SetPoint("RIGHT", scanAll, "LEFT", -10, 0)
    ui.status = status
    -- left: the guild, by profession
    local left = CreateFrame("Frame", nil, page)
    left:SetPoint("TOPLEFT", 0, -96)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(340)
    K.Surface(left, "field", 0.6, "borderDim")
    ui.left = left
    local cols = { rank = 60, age = 26, side = 20, bar = 60 }
    local function pick(key, code, recipe)
        state.sel = key and { key = key, code = code } or nil
        if key then state.mats = nil end
        state.recipeQuery = recipe or ""
        state.open, state.openName = nil, recipe
        if ui.recipeSearch then
            ui.recipeSearch.box:SetText(state.recipeQuery)
            ui.recipeSearch.hint:SetShown(state.recipeQuery == "")
        end
        layout()
        ui.list:Paint()
        showDetail()
    end
    ui.Select = pick

    local function makeRow(parent)
        local r = CreateFrame("Button", nil, parent)
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0)
        r.bg:SetAllPoints()
        r.mark = K.solid(r:CreateTexture(nil, "ARTWORK"), "accent", 1)
        r.mark:SetPoint("TOPLEFT")
        r.mark:SetPoint("BOTTOMLEFT")
        r.mark:SetWidth(2)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 8, 0)
        Addon.UIKit.Crop(r.icon)
        r.dot = r:CreateTexture(nil, "ARTWORK")
        r.dot:SetTexture(K.WHITE)
        r.dot:SetSize(7, 7)
        r.dot:SetPoint("LEFT", 14, 0)
        r.name = elides(K.T(r, 12, "text", "LEFT", true))
        r.age = K.T(r, 11, "dim", "RIGHT", true)
        r.rank = K.T(r, 12, "white", "RIGHT", true)
        r.track = K.solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        r.track:SetHeight(5)
        r.fill = K.solid(r:CreateTexture(nil, "OVERLAY"), "accent", 0.9)
        r.fill:SetPoint("TOPLEFT", r.track, "TOPLEFT")
        r.fill:SetPoint("BOTTOMLEFT", r.track, "BOTTOMLEFT")
        r.side = K.T(r, 11, "dim", "RIGHT", true)
        r.arrow = K.Glyph(r, "icon-chevron-down", 12, "dim")
        r.arrow:SetPoint("RIGHT", -9, 0)
        -- on the line that leads to the soulbound materials
        r.bag = K.Glyph(r, "qol-bag", 16, "accent")
        r.bag:SetPoint("LEFT", 9, 0)
        r.bag:Hide()
        -- on a profession's heading: ask the guild for that profession's recipes
        r.scan = K.Button(r, "Scan", 46, 20)
        r.scan:Hide()
        r.scan:SetScript("OnClick", function(self)
            local it = r.item
            if not (it and it.kind == "prof") then return end
            G.Scan(it.code)
            if GameTooltip then GameTooltip:Hide() end
            rebuild()
        end)
        r.scan:HookScript("OnEnter", function(self)
            local it = r.item
            if not (it and it.kind == "prof" and GameTooltip) then return end
            local title, text = G.ScanTip(it.code)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Addon.TrText(title), 1, 1, 1)
            GameTooltip:AddLine(Addon.TrText(text), 0.75, 0.78, 0.82, true)
            GameTooltip:Show()
        end)
        r.scan:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        local function paintHover(self, on)
            local it = self.item
            if not it then return end
            if it.kind == "member" then
                local sel = state.sel and state.sel.key == it.entry.key and state.sel.code == it.code
                self.bg:SetVertexColor(1, 1, 1, sel and 0.09 or (on and 0.06 or (self.even and 0.025 or 0)))
            elseif it.kind == "prof" or it.kind == "mats" then
                self.bg:SetVertexColor(1, 1, 1, on and 0.10 or 0.06)
            end
        end
        r.PaintHover = paintHover
        r:SetScript("OnEnter", function(self)
            self.hover = true
            paintHover(self, true)
            local it = self.item
            if not (it and GameTooltip) then return end
            if it.kind == "member" then
                local e = it.entry
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Addon.TrText(classText(e.name, e.class)))
                if e.me then GameTooltip:AddLine(Addon.TrText("This is you"), 0.75, 0.78, 0.82) end
                if e.main then GameTooltip:AddLine(Addon.TrText(e.mine and "One of your characters" or Addon.Tr("One of %s's characters"):format(e.main)), 0.75, 0.78, 0.82) end
                if not e.mine then
                    GameTooltip:AddLine(Addon.TrText(e.online and "Online" or (e.via and Addon.Tr("%s is online"):format(e.main) or "Offline")),
                        e.online and 0.3 or 0.6, e.online and 0.85 or 0.62, e.online and 0.42 or 0.66)
                end
                GameTooltip:AddLine(" ")
                for _, prof in ipairs(G.PROFS) do
                    local p = e.p[prof.code]
                    if p then GameTooltip:AddDoubleLine(Addon.TrText(prof.name), Addon.TrText(rankOf(p)), 1, 0.82, 0, 1, 1, 1) end
                end
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(Addon.Tr("Updated %s"):format(Addon.TrText(G.Ago(e.t))), 0.6, 0.62, 0.66)
                GameTooltip:Show()
            elseif it.kind == "recipe" or it.kind == "note" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Addon.TrText(it.text), 1, 1, 1, true)
                if it.side and it.kind == "recipe" then GameTooltip:AddLine(Addon.TrText(it.side), 0.75, 0.78, 0.82) end
                if it.tip then GameTooltip:AddLine(Addon.TrText(it.tip), 0.75, 0.78, 0.82, true) end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            self.hover = nil
            paintHover(self, false)
            if GameTooltip then GameTooltip:Hide() end
        end)
        r:SetScript("OnClick", function(self)
            local it = self.item
            if not it then return end
            if it.kind == "member" then
                pick(it.entry.key, it.code, it.recipe)
            elseif it.kind == "prof" and not it.locked then
                local o = opened()
                o[it.code] = (not o[it.code]) or nil
                rebuild()
            elseif it.kind == "mats" then
                state.mats = true
                pick(nil)
            end
        end)
        return r
    end
    local function paintRow(r, it, w)
        r.item = it
        local member, prof, recipe = it.kind == "member", it.kind == "prof", it.kind == "recipe"
        local mats = it.kind == "mats"
        r.icon:SetShown(prof or recipe)
        r.bag:SetShown(mats)
        r.dot:SetShown(member)
        r.arrow:SetShown(prof and not it.locked)
        r.mark:SetShown(false)
        r.name:ClearAllPoints()
        r.age:ClearAllPoints()
        r.rank:ClearAllPoints()
        r.track:ClearAllPoints()
        r.side:ClearAllPoints()
        local showAge, showRank, showBar, showSide, showScan = false, false, false, false, false
        if member then
            local e, p = it.entry, it.entry.p[it.code]
            local c = e.online and ONLINE or (e.via and VIA or OFFLINE)
            r.dot:SetVertexColor(c[1], c[2], c[3], 1)
            -- what is left for the name decides whether the bar and the age are shown at all
            local room = w - 30 - 8
            showRank = true
            room = room - cols.rank - 8
            if room - cols.age - 8 >= 80 then showAge = true room = room - cols.age - 8 end
            if room - cols.bar - 8 >= 110 then showBar = true room = room - cols.bar - 8 end
            local x = w - 8
            if showAge then
                r.age:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.age:SetWidth(cols.age)
                r.age:SetText(shortAgo(e.t))
                x = x - cols.age - 8
            end
            r.rank:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.rank:SetWidth(cols.rank)
            r.rank:SetText(rankOf(p, true))
            x = x - cols.rank - 8
            if showBar then
                r.track:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.track:SetWidth(cols.bar)
                r.fill:SetWidth(math.max(1, cols.bar * math.min(1, p.m > 0 and p.r / p.m or 0)))
                x = x - cols.bar - 8
            end
            r.name:SetPoint("LEFT", 30, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.name:SetColorName("text")
            r.name:SetText(classText(e.name, e.class) .. (e.me and ("  " .. GREY .. "you|r") or (e.main and ("  " .. GREY .. (e.mine and "yours" or e.main) .. "|r") or "")))
            r.mark:SetShown(state.sel and state.sel.key == e.key and state.sel.code == it.code or false)
        elseif prof or recipe or mats then
            if not mats then r.icon:SetTexture(it.icon or K.QUESTION) end
            local x = w - (prof and 28 or 8)
            -- a profession's count gets a fixed column, so the Scan buttons line up
            local sideW = prof and math.max(textW("888", 11), textW(it.side, 11)) or textW(it.side, 11)
            if it.side and it.side ~= "" and (prof or w - 34 - sideW - 16 >= 110) then
                showSide = true
                r.side:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.side:SetWidth(sideW)
                r.side:SetText(it.side)
                x = x - sideW - 8
            end
            if prof and Addon.GuildRecipes and G.ScanState then
                local scanW = fit(r.scan, 40)
                if x - scanW - 8 - 34 >= 90 then
                    showScan = true
                    r.scan:ClearAllPoints()
                    r.scan:SetPoint("RIGHT", r, "LEFT", x, 0)
                    r.scan:SetAlpha(G.ScanState(it.code) and 1 or 0.4)
                    x = x - scanW - 8
                end
            end
            r.name:SetPoint("LEFT", 34, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
            r.name:SetColorName("white")
            r.name:SetText(it.text)
            if prof then r.arrow:SetTexture(K.TEX .. (it.folded and "icon-chevron-right" or "icon-chevron-down")) end
            r.bg:SetVertexColor(1, 1, 1, 0.06)
            -- marked while the materials are what the other pane shows
            if mats then r.mark:SetShown(state.sel == nil and (state.mats or not state.narrow) or false) end
        else
            r.name:SetPoint("LEFT", 30, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", w - 8, 0)
            r.name:SetColorName("dim")
            r.name:SetText(it.text or "")
            r.bg:SetVertexColor(1, 1, 1, 0)
        end
        r.age:SetShown(showAge)
        r.rank:SetShown(showRank)
        r.track:SetShown(showBar)
        r.fill:SetShown(showBar)
        r.side:SetShown(showSide)
        r.scan:SetShown(showScan)
        if member or mats then r:PaintHover(r.hover) end
    end
    ui.list = VList(left, makeRow, paintRow)
    ui.list.scroll:SetPoint("BOTTOMRIGHT", -20, 1)
    -- the soulbound materials sit apart, pinned above the list
    local card = CreateFrame("Button", nil, left)
    card:SetPoint("TOPLEFT", 1, -1)
    card:SetPoint("TOPRIGHT", -1, -1)
    card:SetHeight(46)
    card.bg = K.solid(card:CreateTexture(nil, "BACKGROUND"), "accent", 0.08)
    card.bg:SetAllPoints()
    card.bar = K.solid(card:CreateTexture(nil, "ARTWORK"), "accent", 1)
    card.bar:SetPoint("TOPLEFT") card.bar:SetPoint("BOTTOMLEFT") card.bar:SetWidth(2)
    card.rule = K.solid(card:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    card.rule:SetPoint("BOTTOMLEFT") card.rule:SetPoint("BOTTOMRIGHT") card.rule:SetHeight(1)
    if K.PixelLine then K.PixelLine(card.rule) end
    -- the icon turns through a few of the best-known soulbound materials
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(30, 30)
    card.icon:SetPoint("LEFT", 12, 0)
    Addon.UIKit.Crop(card.icon)
    card.frame = K.solid(card:CreateTexture(nil, "BORDER"), "accent", 0.5)
    card.frame:SetPoint("TOPLEFT", card.icon, "TOPLEFT", -1, 1)
    card.frame:SetPoint("BOTTOMRIGHT", card.icon, "BOTTOMRIGHT", 1, -1)
    local ICONS, at = { 12753, 12735, 12938 }, math.random(1, 3)
    local function nextIcon()
        at = at % #ICONS + 1
        local tex = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(ICONS[at])
        card.icon:SetTexture(tex or 134400)
    end
    nextIcon()
    card:SetScript("OnShow", nextIcon)
    card.title = K.T(card, 15, "white")
    card.title:SetPoint("LEFT", card.icon, "RIGHT", 12, 0)
    card.title:SetText("Soulbound materials")
    card.chev = K.Glyph(card, "icon-chevron-right", 10, "dim")
    card.chev:SetPoint("RIGHT", -12, 0)
    function card:Paint()
        local on = state.sel == nil and (state.mats or not state.narrow) and true or false
        self.bg:SetAlpha((on and 0.16 or 0.08) + (self.hover and 0.05 or 0))
        self.bar:SetShown(on)
    end
    card:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
    card:SetScript("OnLeave", function(self) self.hover = nil self:Paint() end)
    card:SetScript("OnClick", function()
        state.mats = true
        pick(nil)
        card:Paint()
    end)
    card:Hide()
    ui.matsCard = card
    local function placeList()
        ui.list.scroll:ClearAllPoints()
        ui.list.scroll:SetPoint("TOPLEFT", card:IsShown() and card or left, card:IsShown() and "BOTTOMLEFT" or "TOPLEFT", card:IsShown() and 0 or 1, card:IsShown() and -6 or -1)
        ui.list.scroll:SetPoint("BOTTOMRIGHT", -20, 1)
    end
    placeList()
    do
        local paintList = ui.list.Paint
        ui.list.Paint = function(self, ...)
            if card:IsShown() then card:Paint() end
            return paintList(self, ...)
        end
    end

    -- right: one character's profession
    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
    right:SetPoint("BOTTOMRIGHT", -18, 0)
    K.Surface(right, "field", 0.6, "borderDim")
    ui.right = right
    local HEAD_H = 158
    local head = CreateFrame("Frame", nil, right)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(HEAD_H)
    head:EnableMouse(true)
    ui.head = head
    local icon = K.Icon(head, 40)
    icon:SetPoint("TOPLEFT", 12, -12)
    local tell = K.Button(head, "", 28, 28, nil, "icon-gossip")
    tell:SetPoint("TOPRIGHT", -12, -12)
    tell:SetScript("OnClick", function(self) if self.target then whisper(self.target) end end)
    tell:HookScript("OnEnter", function(self)
        if not (GameTooltip and self.target) then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.Tr("Whisper %s"):format(G.Short(self.target)), 1, 1, 1)
        GameTooltip:Show()
    end)
    tell:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local back = K.Button(head, "Back", 60, 28)
    back:SetScript("OnClick", function() pick(nil) end)
    back:Hide()
    local title = elides(K.T(head, 16, "white", "LEFT", true))
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
    local skill = elides(K.T(head, 11, "text", "LEFT", true))
    skill:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    -- online, whose character, how old: up to two lines
    local about = K.T(head, 10, "dim", "LEFT", true)
    about:SetPoint("TOPLEFT", 12, -60)
    about:SetPoint("RIGHT", -12, 0)
    about:SetHeight(28)
    about:SetWordWrap(true)
    if about.SetJustifyV then about:SetJustifyV("TOP") end
    if about.SetMaxLines then about:SetMaxLines(2) end
    local chips = {}
    local function chip(i)
        local b = chips[i]
        if b then return b end
        b = K.Button(head, "", 120, 24)
        b:SetScript("OnClick", function(self) if self.code then pick(self.key, self.code) end end)
        b:HookScript("OnEnter", function(self)
            if self.tip and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_TOP") GameTooltip:AddLine(Addon.TrText(self.tip), 1, 1, 1) GameTooltip:Show() end
        end)
        b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        chips[i] = b
        return b
    end
    local more = K.Button(head, "", 40, 24)
    more:Hide()
    more:SetScript("OnClick", function(self)
        local items = {}
        for _, o in ipairs(self.rest or {}) do
            items[#items + 1] = { text = o.text .. "  " .. o.name, onClick = function() pick(o.key, o.code) end }
        end
        K.openMenu(self, items, 200)
    end)
    local recipeSearch = K.Search(head, 240, function(text)
        text = text or ""
        if text == state.recipeQuery then return end
        state.recipeQuery = text
        ui.paintRecipes()
    end)
    recipeSearch:SetPoint("TOPLEFT", 12, -124)
    recipeSearch:SetHeight(26)
    recipeSearch.hint:SetText("Recipe or material...")
    elides(recipeSearch.hint)
    recipeSearch.hint:SetPoint("RIGHT", -8, 0)
    ui.recipeSearch = recipeSearch
    local countText = K.T(head, 11, "dim", "RIGHT", true)
    countText:SetPoint("RIGHT", head, "TOPRIGHT", -12, -137)
    local rule = K.solid(head:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    K.PixelLine(rule)
    local empty = K.T(right, 13, "dim", "CENTER", true)
    empty:SetPoint("LEFT", 20, 0)
    empty:SetPoint("RIGHT", -20, 0)
    empty:SetHeight(64)
    empty:SetWordWrap(true)
    ui.title, ui.skill, ui.about, ui.empty, ui.count, ui.tell, ui.chips, ui.more, ui.back = title, skill, about, empty, countText, tell, chips, more, back

    local views = setmetatable({}, { __mode = "k" })
    local rcols = { level = 24, you = 0, bank = 0, cost = 0 }
    state.sort, state.desc = "skill", true

    -- column headings over the recipe list: click one to sort by it, again to turn it round
    local SORTS = { { "name", "Recipe" }, { "new", Addon.TrAs("New", "badge") }, { "skill", "Skill" } }
    local sortBar = CreateFrame("Frame", nil, right)
    sortBar:SetPoint("TOPLEFT", 1, -(HEAD_H + 1))
    sortBar:SetPoint("TOPRIGHT", -20, -(HEAD_H + 1))
    sortBar:SetHeight(22)
    K.solid(sortBar:CreateTexture(nil, "BACKGROUND"), "field", 0.6):SetAllPoints()
    ui.sortBar, ui.sortBtns = sortBar, {}
    for _, def in ipairs(SORTS) do
        local key = def[1]
        local b = CreateFrame("Button", nil, sortBar)
        b:SetHeight(22)
        b.text = K.T(b, 11, "dim", key == "name" and "LEFT" or "RIGHT", true)
        b.text:SetText(def[2]:upper())
        b.arrow = K.Glyph(b, "icon-chevron-down", 10, "dim")
        if key == "name" then
            b.text:SetPoint("LEFT", 4, 0)
            b.arrow:SetPoint("LEFT", b.text, "RIGHT", 4, 0)
        else
            b.arrow:SetPoint("RIGHT", -2, 0)
            b.text:SetPoint("RIGHT", b.arrow, "LEFT", -3, 0)
        end
        b:SetWidth(textW(def[2]:upper(), 11) + 4 + 3 + 10 + 4)
        b:SetScript("OnClick", function()
            if state.sort == key then state.desc = not state.desc else state.sort, state.desc = key, key == "skill" end
            state.open = nil
            ui.paintRecipes()
        end)
        b:SetScript("OnEnter", function(self)
            self.hover = true
            ui.paintSort()
        end)
        b:SetScript("OnLeave", function(self) self.hover = nil ui.paintSort() if GameTooltip then GameTooltip:Hide() end end)
        ui.sortBtns[key] = b
    end
    function ui.paintSort()
        for key, b in pairs(ui.sortBtns) do
            local on = state.sort == key
            b.text:SetColorName(on and "accent" or (b.hover and "white" or "dim"))
            b.arrow:SetTexture(K.TEX .. ((on and state.desc) and "icon-chevron-up" or "icon-chevron-down"))
            b.arrow:SetColorName(on and "accent" or "dim")
            b.arrow:SetAlpha(on and 1 or 0.35)
        end
    end

    -- A recipe row is its icon, name and skill. Clicking it opens it in place: a line for each
    -- material with how many it takes, how many you have, and how many the guild bank held.
    local function makeRecipeRow(parent)
        local r = CreateFrame("Button", nil, parent)
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0)
        r.bg:SetAllPoints()
        -- a small accent mark: a recipe the character you're on can't make
        r.new = K.solid(r:CreateTexture(nil, "ARTWORK"), "accent", 1)
        r.new:SetSize(3, 14)
        r.new:SetPoint("LEFT", 3, 0)
        r.arrow = K.Glyph(r, "icon-chevron-right", 10, "dim")
        r.arrow:SetPoint("LEFT", 10, 0)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        Addon.UIKit.Crop(r.icon)
        r.level = K.T(r, 11, "dim", "RIGHT", true)
        r.name = elides(K.T(r, 11, "text", "LEFT", true))
        r.you = K.T(r, 10, "text", "RIGHT", true)
        r.bank = K.T(r, 10, "dim", "RIGHT", true)
        r.cost = K.T(r, 10, "text", "RIGHT", true)
        -- the opened recipe's block: a darker panel, a rail down from the arrow, a line to close it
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
        r.rule = K.solid(r:CreateTexture(nil, "ARTWORK"), "border", 0.8)
        Addon.UIKit.PixelLine(r.rule)
        r.rule:SetPoint("TOPLEFT", 50, 0)
        r.rule:SetPoint("TOPRIGHT", -8, 0)
        r:SetScript("OnEnter", function(self)
            local it = self.item
            if not it then return end
            if it.kind == "recipe" and it.open then
                local cr, cg, cb = K.C("accent")
                self.bg:SetVertexColor(cr, cg, cb, 0.2)
            elseif it.kind == "recipe" or it.kind == "mat" then
                self.bg:SetVertexColor(1, 1, 1, 0.06)
            end
            if not GameTooltip then return end
            if it.kind == "recipe" then
                local v = it.view
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if v.item and GameTooltip.SetItemByID then GameTooltip:SetItemByID(v.item)
                elseif v.spell and GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(v.spell) end
                -- (the name again when the game had nothing to show for it)
                if (GameTooltip.NumLines and GameTooltip:NumLines() or 0) == 0 then GameTooltip:AddLine(Addon.TrText(v.name), 1, 1, 1) end
                if v.level then GameTooltip:AddDoubleLine(Addon.TrText("Skill needed"), Addon.TrText(tostring(v.level)), 0.6, 0.62, 0.66, 1, 1, 1) end
                if it.isNew then GameTooltip:AddLine(Addon.TrText("You can't make this yet."), K.C("accent")) end
                GameTooltip:AddLine(Addon.TrText(it.open and "Click to close." or "Click for the materials."), 0.6, 0.62, 0.66)
                GameTooltip:Show()
            elseif it.kind == "mat" then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if GameTooltip.SetItemByID then GameTooltip:SetItemByID(it.id) end
                if (GameTooltip.NumLines and GameTooltip:NumLines() or 0) == 0 then GameTooltip:AddLine(Addon.TrText(it.name), 1, 1, 1) end
                GameTooltip:AddDoubleLine(Addon.TrText("Needed"), Addon.TrText(tostring(it.count)), 0.6, 0.62, 0.66, 1, 1, 1)
                if it.have then GameTooltip:AddDoubleLine(Addon.TrText("You have"), Addon.TrText(tostring(it.have)), 0.6, 0.62, 0.66, 1, 1, 1) end
                if it.banked then GameTooltip:AddDoubleLine(Addon.TrText("In the guild bank"), Addon.TrText(tostring(it.banked)), 0.6, 0.62, 0.66, 1, 1, 1) end
                GameTooltip:Show()
            elseif it.tip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Addon.TrText(it.text), 1, 1, 1, true)
                GameTooltip:AddLine(Addon.TrText(it.tip), 0.75, 0.78, 0.82, true)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            ui.restRow(self)
            if GameTooltip then GameTooltip:Hide() end
        end)
        r:SetScript("OnClick", function(self, button)
            local it = self.item
            if not it or it.kind ~= "recipe" then return end
            if Addon.IsLinkClick and Addon.IsLinkClick(button) and it.view.item then return end
            state.open = (state.open ~= it.view.spell) and it.view.spell or nil
            ui.paintRecipes()
        end)
        if Addon.ShiftLinkItem then
            Addon.ShiftLinkItem(r, function(self)
                local it = self.item
                return it and ((it.kind == "recipe" and it.view.item) or (it.kind == "mat" and it.id)) or nil
            end)
        end
        return r
    end
    -- a row's background when the pointer isn't on it: the open recipe is tinted
    function ui.restRow(r)
        local it = r.item
        if it and it.kind == "recipe" then
            if it.open then
                local cr, cg, cb = K.C("accent")
                r.bg:SetVertexColor(cr, cg, cb, 0.13)
            else
                r.bg:SetVertexColor(1, 1, 1, r.even and 0.025 or 0)
            end
        else
            r.bg:SetVertexColor(1, 1, 1, 0)
        end
    end
    local function paintRecipeRow(r, it, w)
        r.item = it
        local recipe, mat, cap, sum = it.kind == "recipe", it.kind == "mat", it.kind == "cap", it.kind == "sum"
        ui.restRow(r)
        r.inset:SetShown(not recipe)
        r.rail:SetShown(not recipe or it.open)
        r.foot:SetShown(not recipe and it.last or false)
        r.rule:SetShown(sum and it.first or false)
        r.rail:ClearAllPoints()
        r.rail:SetPoint("TOPLEFT", 14, (recipe and it.open) and -19 or 0)
        r.rail:SetPoint("BOTTOMLEFT", 14, 0)
        r.cost:ClearAllPoints()
        r.arrow:SetColorName((recipe and it.open) and "accent" or "dim")
        r.new:SetShown(recipe and it.isNew or false)
        r.arrow:SetShown(recipe)
        r.icon:SetShown(recipe or mat)
        r.level:ClearAllPoints()
        r.name:ClearAllPoints()
        r.you:ClearAllPoints()
        r.bank:ClearAllPoints()
        r.icon:ClearAllPoints()
        local showLevel, showYou, showBank, showCost = false, false, false, false
        if recipe then
            local v = it.view
            r.arrow:SetTexture(K.TEX .. (it.open and "icon-chevron-down" or "icon-chevron-right"))
            r.icon:SetSize(18, 18)
            r.icon:SetPoint("LEFT", 25, 0)
            r.icon:SetTexture(v.icon or K.QUESTION)
            showLevel = true
            r.level:SetPoint("RIGHT", r, "LEFT", w - 8, 0)
            r.level:SetWidth(rcols.level)
            r.level:SetColorName("dim")
            r.level:SetText(v.level and tostring(v.level) or "")
            r.name:SetPoint("LEFT", 50, 0)
            r.name:SetPoint("RIGHT", r, "LEFT", w - 8 - rcols.level - 8, 0)
            r.name:SetColorName("text")
            local q = v.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[v.quality]
            r.name:SetText((q and q.hex or "|cffffffff") .. v.name .. "|r")
        else
            -- the opened recipe's lines: a caption, a line for each material, a closing note
            local x = w - 8
            if rcols.cost > 0 and (mat or cap or sum) then
                showCost = true
                r.cost:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.cost:SetWidth(rcols.cost)
                r.cost:SetText(cap and "Cost" or it.cost or "-")
                r.cost:SetColorName((cap or not it.cost) and "dim" or "text")
                x = x - rcols.cost - 12
            end
            if rcols.bank > 0 and (mat or cap) then
                showBank = true
                r.bank:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.bank:SetWidth(rcols.bank)
                r.bank:SetText(cap and "Bank" or (it.banked and it.banked > 0 and tostring(it.banked) or "-"))
                r.bank:SetColorName((cap or not (it.banked and it.banked > 0)) and "dim" or "white")
                x = x - rcols.bank - 10
            end
            if rcols.you > 0 and (mat or cap) then
                showYou = true
                r.you:SetPoint("RIGHT", r, "LEFT", x, 0)
                r.you:SetWidth(rcols.you)
                r.you:SetText(cap and "You" or tostring(it.have or 0))
                if cap then r.you:SetColorName("dim")
                elseif (it.have or 0) >= it.count then r.you:SetTextColor(0.4, 0.87, 0.47)
                else r.you:SetColorName((it.have or 0) > 0 and "white" or "dim") end
                x = x - rcols.you - 10
            end
            if mat then
                r.icon:SetSize(16, 16)
                r.icon:SetPoint("LEFT", 50, 0)
                r.icon:SetTexture(it.icon or K.QUESTION)
                r.name:SetPoint("LEFT", 72, 0)
                r.name:SetColorName("text")
                r.name:SetText("|cffffffff" .. it.count .. "|r" .. GREY .. " x |r" .. it.name)
            else
                r.name:SetPoint("LEFT", 50, 0)
                r.name:SetColorName(sum and "text" or "dim")
                r.name:SetText(it.text or "")
            end
            r.name:SetPoint("RIGHT", r, "LEFT", x, 0)
        end
        r.level:SetShown(showLevel)
        r.you:SetShown(showYou)
        r.bank:SetShown(showBank)
        r.cost:SetShown(showCost)
    end
    ui.recipes = VList(right, makeRecipeRow, paintRecipeRow, 24)
    ui.recipes.scroll:SetPoint("TOPLEFT", 1, -(HEAD_H + 24))
    ui.recipes.scroll:SetPoint("BOTTOMRIGHT", -20, 1)
    -- a new scan: the open recipe's prices are read again
    if Addon.Auctions and Addon.Auctions.OnChange then
        Addon.Auctions.OnChange(function()
            if state.open and page:IsVisible() then ui.paintRecipes() end
        end)
    end

    -- with nobody picked, the pane shows the soulbound materials the guild holds (FojjiCore: Professions)
    local function matsBoard()
        if ui.board == nil then
            local GM = Addon.GuildMats
            ui.board = false
            if GM and GM.Board then
                local ok, res = pcall(GM.Board, right, { VList = VList, state = state, whisper = whisper,
                    back = function() state.mats = nil layout() ui.list:Paint() end })
                if ok then ui.board = res else Addon.Print("Soulbound materials failed to build: " .. tostring(res)) end
            end
        end
        return ui.board or nil
    end
    local function entryFor(key)
        for _, e in ipairs(ui.members or {}) do if e.key == key then return e end end
    end
    local function viewOf(code, rec)
        local v = views[rec]
        if not v then
            v = Addon.GuildRecipes.View(code, rec)
            local parts = {}
            for i, m in ipairs(v.reagents) do parts[i] = m.count .. " " .. m.name end
            v.matsText = table.concat(parts, ", ")
            v.search = (v.name .. " " .. v.matsText):lower()
            views[rec] = v
        end
        return v
    end

    -- the recipe search and the count share a line: the search gives way first, then the count says less
    local function placeCount(n, shown, new, filtered)
        local room = (right:GetWidth() or 400) - 2 - 24
        local base = n .. (n == 1 and " recipe" or " recipes")
        local of = filtered and (shown .. " of ") or ""
        local long = new > 0 and (of .. base .. ", " .. new .. " new to you") or nil
        local mid, short = of .. base, of .. tostring(n)
        local searchW = math.max(130, math.min(240, room - 10 - textW(mid, 11)))
        recipeSearch:SetWidth(searchW)
        local text = pickFit(room - searchW - 10, 11, long, mid, short)
        countText:SetWidth(math.max(1, room - searchW - 10))
        countText:SetText(text)
    end

    function ui.paintRecipes()
        local sel = state.sel
        local e = sel and entryFor(sel.key)
        local p = e and e.p[sel.code]
        ui.newTo = nil
        if not p then sortBar:Hide() ui.recipes:Set({}) return end
        local prof = G.ByCode[sel.code]
        local list, how, extra = G.Recipes(sel.key, sel.code)
        local reachable = e.online or e.via
        if how == "stale" and reachable then G.AskRecipes(sel.key, sel.code) end
        recipeSearch:SetShown(list ~= nil)
        countText:SetShown(list ~= nil)
        if not list then sortBar:Hide() end
        if ui.detail then ui.detail.extra = (extra and extra > 0) and (extra .. " more that FojjiCore's recipe list doesn't have") or nil end
        sortBar:SetShown(list ~= nil)
        if list then
            local q = state.recipeQuery:lower()
            local shown, new, newTo = {}, 0, {}
            local isMe = e.key == G.MyKey()
            local level = 0
            for _, rec in ipairs(list) do
                local v = viewOf(sel.code, rec)
                -- recipes of theirs that the character you're on doesn't have (when it has the profession)
                if not isMe and G.MyKnows(sel.code, rec.s) == false then newTo[rec.s] = true new = new + 1 end
                if q == "" or v.search:find(q, 1, true) then
                    shown[#shown + 1] = v
                    if v.level then level = math.max(level, textW(tostring(v.level), 11)) end
                end
            end
            ui.newTo = newTo
            -- sorted the way the headings say; "New" only when there is something new to you
            local sort, desc = state.sort, state.desc
            if sort == "new" and new == 0 then sort = "skill" end
            local order = {}
            for i, v in ipairs(shown) do order[v] = i end
            table.sort(shown, function(a, b)
                if sort == "new" then
                    local x, y = newTo[a.spell] and 1 or 0, newTo[b.spell] and 1 or 0
                    if x ~= y then if desc then return x < y else return x > y end end
                    return order[a] < order[b]
                elseif sort == "name" then
                    if a.name ~= b.name then if desc then return a.name > b.name else return a.name < b.name end end
                    return order[a] < order[b]
                end
                local x, y = a.level or 999, b.level or 999
                if x ~= y then if desc then return x > y else return x < y end end
                if a.name ~= b.name then return a.name < b.name end
                return order[a] < order[b]
            end)
            -- arriving from "who can make it": that recipe is opened
            if state.openName then
                for _, v in ipairs(shown) do if v.name == state.openName then state.open = v.spell break end end
                state.openName = nil
            end
            -- rows: each recipe, and under the open one its materials
            local GR = Addon.GuildRecipes
            local bank = GR.BankInfo and GR.BankInfo() or nil
            local rows, opened = {}, false
            rcols.you, rcols.bank, rcols.cost = 0, 0, 0
            -- prices come with FojjiCore: Professions; without it there's no cost column
            local AH = Addon.Auctions
            if not (AH and AH.Value and AH.Money) then AH = nil end
            for _, v in ipairs(shown) do
                local open = state.open == v.spell
                rows[#rows + 1] = { kind = "recipe", view = v, isNew = newTo[v.spell] or false, open = open }
                if open then
                    opened = true
                    local you, banked = textW("You", 10), bank and textW("Bank", 10) or 0
                    local mats = {}
                    local total, unpriced, priced, costW = 0, 0, 0, textW("Cost", 10)
                    for _, m in ipairs(v.reagents) do
                        local have = GR.Have and GR.Have(m.id) or nil
                        local inBank = bank and GR.BankCount(m.id) or nil
                        local PG = Addon.ProfGuide
                        mats[#mats + 1] = { kind = "mat", id = m.id, count = m.count, have = have, banked = inBank,
                            name = (PG and PG.ItemText and PG.ItemText(m.id)) or m.name, icon = PG and PG.ItemIcon and PG.ItemIcon(m.id) or nil }
                        if have then you = math.max(you, textW(tostring(have), 10)) else you = 0 end
                        if inBank then banked = math.max(banked, textW(tostring(inBank), 10)) end
                        local unit = AH and AH.Value(m.id)
                        if unit then
                            local mat = mats[#mats]
                            mat.cost = AH.Money(unit * m.count)
                            total, priced = total + unit * m.count, priced + 1
                            costW = math.max(costW, textW(mat.cost, 10))
                        else
                            unpriced = unpriced + 1
                        end
                    end
                    if #mats == 0 then
                        rows[#rows + 1] = { kind = "note", text = "No materials listed for this." }
                    else
                        rcols.you, rcols.bank = you, banked
                        rows[#rows + 1] = { kind = "cap", text = (v.made and v.made > 1) and ("Materials, for " .. v.made) or "Materials" }
                        for _, m in ipairs(mats) do rows[#rows + 1] = m end
                        -- what one craft costs, and what it brings in (the total says when it's missing a price)
                        local sells, via
                        if AH and v.item and AH.BestSale then sells, via = AH.BestSale(v.item, v.made or 1) end
                        if priced > 0 or sells then
                            local sums = {}
                            local at = AH.LastScan and AH.LastScan() or 0
                            sums[1] = { kind = "sum", first = true,
                                text = Addon.Tr("Total") .. ((at > 0 and AH.Ago) and (GREY .. "  ·  " .. Addon.Tr("prices from %s"):format(AH.Ago(at)) .. "|r") or ""),
                                cost = priced > 0 and (AH.Money(total) .. (unpriced > 0 and (GREY .. " +|r") or "")) or nil }
                            if sells then
                                sums[2] = { kind = "sum", cost = AH.Money(sells),
                                    text = via == "vendor" and "Sells to a vendor for" or ("Sells for" .. GREY .. " after the 5% cut|r") }
                                if unpriced == 0 then
                                    local gain = sells - total
                                    -- coin icons as everywhere else, the figure in green or red
                                    local col = gain >= 0 and "|cff66dd77" or "|cffff6666"
                                    local shown = AH.Money(math.abs(gain)):gsub("|cffffffff", col)
                                    sums[3] = { kind = "sum", text = "Profit",
                                        cost = col .. (gain < 0 and "-" or "") .. shown .. "|r" }
                                end
                            end
                            for _, s in ipairs(sums) do
                                costW = math.max(costW, textW(s.cost or "-", 10))
                                rows[#rows + 1] = s
                            end
                            rcols.cost = costW
                        end
                        if bank then
                            local partial = (bank.tabs or 0) > bank.seen
                            rows[#rows + 1] = { kind = "note", text = Addon.Tr("Guild bank as of %s"):format(G.Ago(bank.at)),
                                tip = partial and ("From the " .. bank.seen .. " of " .. bank.tabs .. " bank tabs looked at so far. Open the guild bank to bring it up to date.")
                                    or "Open the guild bank to bring it up to date." }
                        end
                    end
                    rows[#rows].last = true
                end
            end
            if not opened then state.open = nil end
            rcols.level = math.max(textW("300", 11), level)
            placeCount(#list, #shown, new, q ~= "")
            ui.recipes:Set(rows)
            -- the headings sit over their columns
            local w = ui.recipes.width or 300
            for key, b in pairs(ui.sortBtns) do b:ClearAllPoints() end
            ui.sortBtns.name:SetPoint("LEFT", 46, 0)
            ui.sortBtns.skill:SetPoint("RIGHT", sortBar, "LEFT", w - 8 + 2, 0)
            ui.sortBtns.new:SetShown(new > 0)
            if new > 0 then ui.sortBtns.new:SetPoint("RIGHT", ui.sortBtns.skill, "LEFT", -6, 0) end
            ui.paintSort()
            ui.shownRecipes = #shown
            empty:SetText((#shown == 0) and "No recipe matches." or "")
            return
        end
        ui.recipes:Set({})
        local who = e.name
        if how == "noaddon" then
            empty:SetText("Turn on FojjiCore: Professions to see recipes.")
        elseif how == "empty" then
            if prof.gather then empty:SetText(Addon.Tr("No recipes to show for %s."):format(prof.name))
            elseif e.mine then empty:SetText(Addon.Tr("Open %s on %s once and the recipes show up here."):format(prof.name, who))
            else empty:SetText(Addon.Tr("%s hasn't opened %s with FojjiCore yet."):format(who, Addon.Tr(prof.name))) end
        elseif how == "ask" then
            if not reachable then
                empty:SetText(Addon.Tr("%s is offline. The recipes arrive next time you're both on."):format(e.main or who))
            else
                local sent, why = G.AskRecipes(sel.key, sel.code)
                if why == "town" then
                    empty:SetText("Recipes aren't shared in raids.")
                elseif why == "wait" then
                    empty:SetText("Too many requests just now. Try again in a minute.")
                elseif sent or G.Asking(sel.key, sel.code) then
                    empty:SetText(Addon.Tr("Asking %s..."):format(e.online and who or (e.main or who)))
                    -- one check back at a time
                    local key, code = sel.key, sel.code
                    if not ui.recheck then
                        ui.recheck = true
                        C_Timer.After(13, function()
                            ui.recheck = nil
                            if page:IsVisible() and state.sel and state.sel.key == key and state.sel.code == code then ui.paintRecipes() end
                        end)
                    end
                else
                    -- no answer: say why when we can tell (their version is heard once a session)
                    local name = e.online and who or (e.main or who)
                    local M = FojjiCore and FojjiCore.Messages
                    local v = M and M.VersionOf and M.VersionOf(name)
                    local old = M and M.HasVersion and M.HasVersion(name, "4.0.58") == false
                    if old then
                        empty:SetText(Addon.Tr("No answer from %s. They run FojjiCore %s, which only shares recipes in towns. It fills in once they update."):format(name, tostring(v)))
                    else
                        empty:SetText(Addon.Tr("No answer from %s yet. They may be in a raid, or on an older FojjiCore."):format(name))
                    end
                end
            end
        else
            empty:SetText("")
        end
    end

    showDetail = function()
        local sel = state.sel
        local e = sel and entryFor(sel.key)
        local p = e and e.p[sel.code]
        head:SetShown(p ~= nil)
        if not p then
            if state.sel then state.sel = nil layout() end
            ui.detail = nil
            sortBar:Hide()
            ui.recipes:Set({})
            local board = matsBoard()
            if board then
                empty:SetText("")
                board:Show()
                local ok, err = pcall(board.Refresh, board)
                if not ok then
                    board:Hide()
                    ui.board = false
                    Addon.Print("Soulbound materials failed to show: " .. tostring(err))
                end
            else
                empty:SetText(#(ui.members or {}) > 0 and "Pick someone to see what they can make." or "")
            end
            return
        end
        if ui.board then ui.board:Hide() end
        local prof = G.ByCode[sel.code]
        icon:SetIcon(prof.icon)
        local rankText = rankOf(p)
        local bits = {}
        if not e.mine then bits[#bits + 1] = e.online and "Online" or (e.via and Addon.Tr("%s is online"):format(e.main) or "Offline") end
        if e.me then bits[#bits + 1] = "This is you"
        elseif e.main then bits[#bits + 1] = e.mine and "Your character" or Addon.Tr("%s's character"):format(e.main) end
        bits[#bits + 1] = Addon.Tr("Updated %s"):format(Addon.TrText(G.Ago(e.t)))
        ui.detail = { name = e.name, class = e.class, prof = prof.name, rank = rankText, lines = bits }
        tell.target = (not e.mine and (e.online and e.key or (e.via and e.mainKey))) or nil
        if tell.target and tell.target:match("%-(.+)$") == (G.MyKey() or ""):match("%-(.+)$") then tell.target = G.Short(tell.target) end
        tell:SetShown(tell.target ~= nil)
        -- the buttons at the top right, then the texts beside them
        local edge = tell.target and tell or nil
        back:SetShown(state.narrow and true or false)
        back:ClearAllPoints()
        if state.narrow then
            fit(back, 50)
            if edge then back:SetPoint("RIGHT", edge, "LEFT", -6, 0) else back:SetPoint("TOPRIGHT", -12, -12) end
            edge = back
        end
        title:ClearAllPoints()
        title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, -1)
        skill:ClearAllPoints()
        skill:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
        if edge then
            title:SetPoint("RIGHT", edge, "LEFT", -8, 0)
            skill:SetPoint("RIGHT", edge, "LEFT", -8, 0)
        else
            title:SetPoint("RIGHT", head, "RIGHT", -12, 0)
            skill:SetPoint("RIGHT", head, "RIGHT", -12, 0)
        end
        title:SetText(classText(e.name, e.class))
        skill:SetText(prof.name .. "  |cffffffff" .. rankOf(p, true) .. "|r")
        -- two lines at most: said more briefly when the pane is narrow (the header's tooltip has it all)
        local aboutRoom = ((right:GetWidth() or 400) - 2 - 24) * 1.7
        about:SetText(pickFit(aboutRoom, 10, table.concat(bits, "   ·   "), table.concat(bits, " · "),
            #bits > 2 and (bits[1] .. " · " .. bits[#bits]) or nil, bits[1]))
        -- their other professions, one click away: as many as fit, the rest behind a small menu
        local others = {}
        for _, other in ipairs(G.PROFS) do
            local op = e.p[other.code]
            -- the profession's icon and skill; its name is on the tooltip
            if op and other.code ~= sel.code then others[#others + 1] = { key = e.key, code = other.code, name = other.name,
                text = "|T" .. other.icon .. ":16:16:0:0:64:64:5:59:5:59|t  " .. op.r } end
        end
        local room = (right:GetWidth() or 400) - 2 - 24
        local x, n = 12, 0
        more.label:SetText("+" .. #others)
        local moreW = fit(more, 36)
        for i, o in ipairs(others) do
            local b = chip(n + 1)
            b.label:SetText(o.text)
            b.tip = o.name
            local w = fit(b, 44)
            local last = i == #others
            if x - 12 + w + (last and 0 or (6 + moreW)) > room then b:Hide() break end
            n = n + 1
            b.key, b.code = o.key, o.code
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -92)
            b:Show()
            x = x + w + 6
        end
        for i = n + 1, #chips do chips[i]:Hide() end
        if n < #others then
            local rest = {}
            for i = n + 1, #others do rest[#rest + 1] = others[i] end
            more.rest = rest
            more.label:SetText("+" .. #rest)
            fit(more, 36)
            more:ClearAllPoints()
            more:SetPoint("TOPLEFT", x, -92)
            more:Show()
        else
            more:Hide()
        end
        ui.paintRecipes()
    end

    function ui.paintStatus()
        local room = math.max(0, (top:GetWidth() or 600) - (search:GetWidth() or 0) - 8 - (onlineBtn:GetWidth() or 0) - 10 - 10 - 28 - 8 - (scanAll:GetWidth() or 0))
        status:SetWidth(math.max(1, room))
        if not G.InGuild() then status:SetText("") return end
        -- a scan just made says how it is going
        local long, short = G.ScanLine()
        if long then status:SetText(pickFit(room, 12, long, short)) return end
        local chars, online = 0, 0
        for _, e in ipairs(ui.members or {}) do
            chars = chars + 1
            if e.online then online = online + 1 end
        end
        local long = chars .. (chars == 1 and " character" or " characters") .. "   ·   " .. online .. " online"
        local off = not G.SharingOn()
        status:SetText(pickFit(room, 12, off and (long .. "   ·   |cffff8a5csharing off|r") or nil, off and "|cffff8a5cSharing off|r" or long,
            online .. " online"))
        gear:SetKind(off and "danger" or "ghost")
    end

    -- sizes everything from the room there is; called whenever that changes
    layout = function()
        local W = math.max(200, (page:GetWidth() or 900) - 18)
        local narrow = W < NARROW
        state.narrow = narrow
        if narrow then
            left:SetWidth(W)
            local detail = state.sel ~= nil or (state.mats and ui.board) and true or false
            left:SetShown(not detail)
            right:ClearAllPoints()
            right:SetPoint("TOPLEFT", 0, -96)
            right:SetPoint("BOTTOMRIGHT", -18, 0)
            right:SetShown(detail)
        else
            left:SetWidth(math.max(300, math.min(460, math.floor(W * 0.42))))
            left:Show()
            right:ClearAllPoints()
            right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
            right:SetPoint("BOTTOMRIGHT", -18, 0)
            right:Show()
        end
        -- top row: the two small buttons and "Online only" keep their size, the search takes what is left
        local onlineW = fit(onlineBtn, 60)
        local fixed = 8 + onlineW + 10 + 28
        search:SetWidth(math.max(130, math.min(300, W - fixed - 150)))
        if W - fixed - search:GetWidth() < 0 then search:SetWidth(math.max(90, W - fixed)) end
    end
    ui.Layout = layout

    rebuild = function()
        local items = {}
        local members = G.Members()
        ui.members = members
        ui.matched = nil
        local q = state.query:lower():gsub("^%s+", ""):gsub("%s+$", "")
        if not G.InGuild() then
            items[1] = { kind = "note", text = "You're not in a guild." }
        else
            local shown = {}
            for _, e in ipairs(members) do
                if not state.online or e.online or e.via then shown[#shown + 1] = e end
            end
            -- everyone, by profession
            local o = opened()
            for _, prof in ipairs(G.PROFS) do
                local rows = {}
                local whole = q ~= "" and prof.name:lower():find(q, 1, true)
                for _, e in ipairs(shown) do
                    if e.p[prof.code] and (q == "" or whole or e.name:lower():find(q, 1, true) or (e.main and e.main:lower():find(q, 1, true))) then
                        rows[#rows + 1] = e
                    end
                end
                if #rows > 0 then
                    table.sort(rows, function(a, b)
                        local ra, rb = a.p[prof.code].r, b.p[prof.code].r
                        if ra ~= rb then return ra > rb end
                        return a.name < b.name
                    end)
                    local folded = q == "" and not o[prof.code] or false
                    items[#items + 1] = { kind = "prof", code = prof.code, icon = prof.icon, text = prof.name, side = tostring(#rows), folded = folded, locked = q ~= "" }
                    if not folded then
                        for _, e in ipairs(rows) do items[#items + 1] = { kind = "member", entry = e, code = prof.code } end
                    end
                end
            end
            -- who can make it: recipes whose name matches, with everyone known to have them
            local GR = Addon.GuildRecipes
            if GR and #q >= 2 then
                local found, total = GR.Find(q, 8)
                local nobody = math.max(0, (total or 0) - #found)
                ui.matched = {}
                for _, hit in ipairs(found) do
                    local prof = G.ByCode[hit.code]
                    local can, unknown = {}, 0
                    for _, e in ipairs(shown) do
                        if e.p[hit.code] then
                            local knows = G.Knows(e.key, hit.code, hit.rec.s)
                            if knows then can[#can + 1] = e elseif knows == nil then unknown = unknown + 1 end
                        end
                    end
                    if #can == 0 and unknown == 0 then
                        nobody = nobody + 1
                    else
                        ui.matched[hit.code] = true
                        table.sort(can, function(a, b)
                            local oa, ob = a.online or a.via, b.online or b.via
                            if oa ~= ob then return oa end
                            return a.name < b.name
                        end)
                        local v = viewOf(hit.code, hit.rec)
                        items[#items + 1] = { kind = "recipe", icon = v.icon, text = v.name, side = prof.name .. (v.level and (" " .. v.level) or "") }
                        for _, e in ipairs(can) do items[#items + 1] = { kind = "member", entry = e, code = hit.code, recipe = hit.rec.n } end
                        if unknown > 0 then
                            items[#items + 1] = { kind = "note", text = unknown .. " more not checked yet",
                                tip = Addon.Tr(unknown == 1 and "%d more with %s hasn't sent recipes yet. They're asked when they're online." or "%d more with %s haven't sent recipes yet. They're asked when they're online."):format(unknown, Addon.Tr(prof.name)) }
                        end
                    end
                end
                if nobody > 0 and (#items > 0 or #found > 0) then
                    items[#items + 1] = { kind = "note", text = nobody .. " more nobody can make",
                        tip = nobody .. (nobody == 1 and " matching recipe" or " matching recipes") .. " nobody in the guild can make yet." }
                end
            end
            local FILL = "Nobody is asked for everything at once. Each guildmate with FojjiCore shows up here when they next log in or gain skill."
            if #items == 0 then
                if q ~= "" or state.online then items[1] = { kind = "note", text = "Nothing matches." }
                else items[1] = { kind = "note", text = "Nobody has shared yet.", tip = FILL } end
            end
            -- first of all, the way to the soulbound materials, with how many kinds the guild holds
            local GM = Addon.GuildMats
            local was = ui.matsCard:IsShown()
            if GM and GM.Board and GM.Holders then
                ui.matsCard:Show()
            else
                ui.matsCard:Hide()
            end
            if was ~= ui.matsCard:IsShown() then placeList() end
        end
        -- the columns are as wide as their widest text
        local rank, age = textW("300", 12), textW("now", 11)
        for _, it in ipairs(items) do
            if it.kind == "member" then
                local p = it.entry.p[it.code]
                rank = math.max(rank, textW(rankOf(p), 12))
                age = math.max(age, textW(shortAgo(it.entry.t), 11))
            end
        end
        -- a little to spare: the numbers are drawn a touch heavier than they are measured
        cols.rank, cols.age = rank + 6, age + 2
        layout()
        ui.list:Set(items)
        ui.paintStatus()
        showDetail()
    end
    ui.Rebuild = rebuild

    -- show the guild filtered to a search (a recipe's name, from a crafter chip)
    function ui.SetQuery(text)
        text = text or ""
        state.query = text
        state.typed = state.typed + 1
        search.box:SetText(text)
        search.hint:SetShown(text == "")
        if state.narrow then state.sel, state.mats = nil, nil end
        rebuild()
        if page:IsVisible() then for code in pairs(ui.matched or {}) do G.AskStale(code) end end
    end

    page:HookScript("OnSizeChanged", function()
        if not page:IsVisible() then return end
        layout()
        ui.list:Paint()
        ui.paintStatus()
        showDetail()
    end)

    local opened
    ui.Refresh = function()
        G.watching = true
        if not opened or GetTime() - opened > 60 then
            opened = GetTime()
            G.RosterChanged()
            G.RequestRoster()
            G.Prune()
        end
        rebuild()
    end
    page.refresh = ui.Refresh
    page:HookScript("OnHide", function() G.watching = nil end)
    G.OnChange(function() if page:IsVisible() then rebuild() end end)
    return ui
end

-- One Guild view per place Professions is shown (the FojjiCore window and the Professions window).
-- opts.host: the frame it sits in. opts.select: switch that place to the Guild tab.
-- opts.open: bring that place up on the Guild tab from anywhere.
local instances = {}
function Addon.CreateGuildPage(page, opts)
    local inst = { page = page, opts = opts or {} }
    instances[#instances + 1] = inst
    local function ensure()
        if not inst.ui and not inst.failed then
            local ok, res = pcall(build, page, inst.opts)
            if ok then inst.ui = res else inst.failed = true Addon.Print("Guild tab failed to build: " .. tostring(res)) end
        end
        return inst.ui
    end
    inst.ensure = ensure
    -- built the first time it's shown
    page:HookScript("OnShow", function()
        local ui = ensure()
        if not ui then return end
        if inst.query then local q = inst.query inst.query = nil ui.SetQuery(q) end
        ui.Refresh()
    end)
    return inst
end

local function within(frame, host)
    local f, n = frame, 0
    while f and n < 40 do
        if f == host then return true end
        f = f.GetParent and f:GetParent() or nil
        n = n + 1
    end
    return false
end
-- Opens the Guild tab, on a search when one is given. from: the frame that asked, so the tab
-- opens in the window that frame is in.
function Addon.OpenGuild(query, from)
    local inst
    if from then
        for _, i in ipairs(instances) do
            if i.opts.host and within(from, i.opts.host) then inst = i break end
        end
    end
    if not inst then
        for _, i in ipairs(instances) do if i.opts.popout then inst = i break end end
    end
    if not inst and Addon.ToggleProfessionsWindow then
        Addon.ToggleProfessionsWindow(true)
        for _, i in ipairs(instances) do if i.opts.popout then inst = i break end end
    end
    inst = inst or instances[1]
    if not inst then return false end
    if type(query) == "string" and query ~= "" then
        if inst.ui then inst.ui.SetQuery(query) else inst.query = query end
    end
    if from and inst.opts.host and within(from, inst.opts.host) and inst.opts.select then inst.opts.select()
    elseif inst.opts.open then inst.opts.open()
    elseif inst.opts.select then inst.opts.select() end
    -- (a tab that was already showing doesn't get shown again)
    if inst.page:IsVisible() and inst.ensure() then
        if inst.query then local q = inst.query inst.query = nil inst.ui.SetQuery(q) end
    end
    return true
end
Addon.GuildInstances = instances
