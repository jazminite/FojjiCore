local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local R = Addon.Recipes
local D = Addon.ProfessionData
if not (R and D and D.specs) then return end

local SP = {}
Addon.ProfSpecs = SP

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profSpecs = FojjiCoreDB.profSpecs or {}
    return FojjiCoreDB.profSpecs
end

function SP.Knows(spell)
    if type(spell) ~= "number" then return false end
    if IsPlayerSpell then
        local ok, v = pcall(IsPlayerSpell, spell)
        if ok and not secret(v) and v then return true end
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, v = pcall(C_SpellBook.IsSpellKnown, spell)
        if ok and not secret(v) and v then return true end
    end
    return false
end

function SP.Side()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    return f == "Horde" and "H" or "A"
end

for _, prof in ipairs(D.specs) do
    prof.byspell = {}
    for _, p in ipairs(prof.paths) do prof.byspell[p.spell] = p end
end

local function allSpells()
    local out = {}
    for _, prof in ipairs(D.specs) do
        for _, p in ipairs(prof.paths) do out[#out + 1] = p.spell end
    end
    return out
end

function SP.Read()
    local k = R.CharKey and R.CharKey()
    if not k then return end
    local known = {}
    for _, spell in ipairs(allSpells()) do
        if SP.Knows(spell) then known[spell] = true end
    end
    local _, class = UnitClass("player")
    db()[k] = { who = Addon.FullName and Addon.FullName("player") or UnitName("player"), class = class, known = known }
end

-- the other characters who have a specialisation, by its spell
function SP.Others(spell)
    local me, out = R.CharKey and R.CharKey(), {}
    for k, e in pairs(db()) do
        if k ~= me and type(e) == "table" and type(e.known) == "table" and e.known[spell] then
            out[#out + 1] = { who = e.who or "?", class = e.class }
        end
    end
    table.sort(out, function(a, b) return a.who < b.who end)
    return out
end

function SP.Name(p)
    local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(p.spell)
    if type(n) == "string" and not secret(n) and n ~= "" then return n end
    return p.name
end
function SP.Icon(p)
    local i = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(p.spell)
    if i and not secret(i) then return i end
    return 134400
end

-- what the character can do with a path: "known", "closed" (another choice taken), "needs" (its
-- first step isn't taken yet) or "open"
function SP.State(prof, p)
    if SP.Knows(p.spell) then return "known" end
    for _, q in ipairs(prof.paths) do
        if q ~= p and q.group == p.group and SP.Knows(q.spell) then return "closed" end
    end
    if p.needs and not SP.Knows(p.needs) then return "needs" end
    return "open"
end

function SP.QuestName(st)
    local t = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(st.q)
    if type(t) == "string" and not secret(t) and t ~= "" then return t end
    return st.name
end
function SP.Done(q)
    local fn = C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted or IsQuestFlaggedCompleted
    if not (fn and q) then return false end
    local ok, v = pcall(fn, q)
    return ok and not secret(v) and v == true
end

function SP.Steps(p, side)
    local out = {}
    for _, st in ipairs(p.steps or {}) do
        if not st.side or st.side == side then out[#out + 1] = st end
    end
    return out
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("SPELLS_CHANGED")
local pending
local listeners = {}
function SP.OnChange(fn) listeners[#listeners + 1] = fn end
f:SetScript("OnEvent", function()
    if pending then return end
    pending = true
    C_Timer.After(2, function()
        pending = false
        pcall(SP.Read)
        for _, fn in ipairs(listeners) do pcall(fn) end
    end)
end)

---------------------------------------------------------------- the tab

local K = Addon.UIKit
local DIM = "|cffa3a8b1"
local GOOD = "|cff66dd77"
local GOLD = "|cffffd27a"
local function have(id)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true) or (GetItemCount and GetItemCount(id, true)) or 0
    if secret(n) or type(n) ~= "number" then return 0 end
    return n
end
local function money(c) local AH = Addon.Auctions return AH and AH.Money(c) or tostring(c) end

-- the recipe that makes an item, in this profession or any other
local makerOf
local function maker(id)
    if not makerOf then
        makerOf = {}
        for slug, list in pairs(D.recipes or {}) do
            for _, rec in ipairs(list) do if rec.i and not makerOf[rec.i] then makerOf[rec.i] = { rec = rec, slug = slug } end end
        end
    end
    return makerOf[id]
end

-- one item's shortfall: what buying (or making) the rest costs
local function shortfall(id, need)
    local PG = Addon.ProfGuide
    local miss = math.max(0, need - have(id))
    if miss == 0 or not PG then return 0, true end
    local v = PG.Price(id)
    local m = maker(id)
    if m then
        local c, unknown = PG.CraftCost(m.rec)
        if unknown == 0 and (not v or c < v) then v = c end
    end
    if not v then return 0, false end
    return v * miss, true
end

function SP.Unlocks(p)
    local out = {}
    local list = D.specUnlocks and D.specUnlocks[p.spell]
    if not list then return out end
    local byS = {}
    for _, rec in ipairs(D.recipes[p.slug] or {}) do if rec.s then byS[rec.s] = rec end end
    for _, s in ipairs(list) do if byS[s] then out[#out + 1] = byS[s] end end
    table.sort(out, function(a, b) return (a.k and a.k[1] or 0) < (b.k and b.k[1] or 0) end)
    return out
end

local CARD_GAP, PAD, ROW = 14, 16, 20

local function newCard(parent)
    local c = CreateFrame("Frame", nil, parent)
    K.Surface(c, "panel", 0.97, "borderDim", 1)
    c.edge = K.solid(c:CreateTexture(nil, "ARTWORK", nil, 2), "accent", 1)
    c.edge:SetPoint("TOPLEFT") c.edge:SetPoint("BOTTOMLEFT") c.edge:SetWidth(2)
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(36, 36)
    c.icon:SetPoint("TOPLEFT", PAD, -PAD)
    Addon.UIKit.Crop(c.icon)
    c.name = K.T(c, 14, "white", "LEFT", true)
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 12, -1)
    c.name:SetWordWrap(true)
    c.chip = CreateFrame("Frame", nil, c)
    c.chip:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -5)
    c.chip:SetHeight(20)
    c.chip.bg = c.chip:CreateTexture(nil, "BACKGROUND")
    c.chip.bg:SetAllPoints()
    c.badge = K.T(c.chip, 11, "text", "LEFT", true)
    c.badge:SetShadowColor(0, 0, 0, 0.5)
    c.badge:SetPoint("LEFT", 7, 0)
    c.badge:SetWordWrap(false)
    c.also = K.T(c, 10, "dim", "LEFT", true)
    c.also:SetPoint("TOPLEFT", c.chip, "BOTTOMLEFT", 0, -5)
    c.also:SetWordWrap(true)
    c.foot = CreateFrame("Frame", nil, c)
    c.foot:SetPoint("BOTTOMLEFT", 1, 1)
    c.foot:SetPoint("BOTTOMRIGHT", -1, 1)
    c.foot:SetHeight(32)
    c.foot.bg = K.solid(c.foot:CreateTexture(nil, "BACKGROUND"), "white", 0.035)
    c.foot.bg:SetAllPoints()
    c.foot.label = K.T(c.foot, 11, "dim", "LEFT", true)
    c.foot.label:SetPoint("LEFT", PAD, 0)
    c.foot.label:SetText("Still to get")
    c.foot.value = K.T(c.foot, 11, "white", "RIGHT", true)
    c.foot.value:SetPoint("RIGHT", -PAD, 0)
    c.rows, c.n = {}, 0
    return c
end

local function cardRow(c)
    c.n = c.n + 1
    local r = c.rows[c.n]
    if not r then
        r = CreateFrame("Button", nil, c)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("TOPLEFT", 0, -2)
        Addon.UIKit.Crop(r.icon)
        r.left = K.T(r, 12, "text", "LEFT", true)
        r.left:SetWordWrap(true)
        r.left:SetJustifyV("TOP")
        r.sub = K.T(r, 10, "dim", "LEFT", true)
        r.sub:SetWordWrap(true)
        r.sub:SetJustifyV("TOP")
        r.right = K.T(r, 10, "dim", "RIGHT", true)
        r.right:SetWordWrap(false)
        r:SetScript("OnEnter", function(self)
            if not self.item or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.item)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c.rows[c.n] = r
    end
    r.item = nil
    r:Show()
    return r
end

-- a row whose texts wrap rather than cut off: the name takes what the right-hand text leaves,
-- the detail line sits under it, and the row grows to fit both
local function place(c, r, y, opts)
    local indent = opts.indent or 0
    local rowW = c:GetWidth() - PAD * 2 - indent
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", PAD + indent, -y)
    r:SetWidth(rowW)
    r.icon:SetShown(opts.icon ~= nil)
    if opts.icon then r.icon:SetTexture(opts.icon) end
    local x = opts.icon and 22 or 0
    r.spot = opts.spot
    if r.spot and not r.pin then
        r.pin, r.way = Addon.ProfGuide.SpotButtons(r, 20, function() return r.spot end)
        r.pin:SetPoint("TOPRIGHT", 0, 0)
        if r.way then r.way:SetPoint("RIGHT", r.pin, "LEFT", -3, 0) end
    end
    if r.pin then r.pin:SetShown(r.spot ~= nil) end
    if r.way then r.way:SetShown(r.spot ~= nil) end
    local pinW = r.spot and (r.way and 48 or 25) or 0
    r.right:SetText(opts.right or "")
    local rightW = (opts.right and opts.right ~= "") and (K.TextWidth(opts.right, 11) + 2) or 0
    r.right:ClearAllPoints()
    r.right:SetPoint("TOPRIGHT", -pinW, -3)
    r.right:SetWidth(rightW)
    local textW = math.max(40, rowW - x - pinW - (rightW > 0 and rightW + 8 or 0))
    K.setFont(r.left, opts.size or 12)
    r.left:ClearAllPoints()
    r.left:SetPoint("TOPLEFT", x, -3)
    r.left:SetWidth(textW)
    r.left:SetColorName(opts.heading and "accent" or "text")
    r.left:SetText(opts.text or "")
    local h = math.max(14, math.ceil(r.left:GetStringHeight() or 14))
    if opts.sub then
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", r.left, "BOTTOMLEFT", 0, -3)
        r.sub:SetWidth(rowW - x - pinW)
        r.sub:SetText(opts.sub)
        r.sub:Show()
        h = h + 3 + math.max(12, math.ceil(r.sub:GetStringHeight() or 12))
    else
        r.sub:Hide()
    end
    h = math.max(ROW, h + 6)
    r:SetHeight(h)
    r.item = opts.item
    return y + h + 2
end

local function head(c, y, text)
    local r = cardRow(c)
    return place(c, r, y + 6, { text = text, size = 11, heading = true })
end

local function paintCard(c, prof, p, side, width)
    local PG = Addon.ProfGuide
    c.n = 0
    c:SetWidth(width)
    local state = SP.State(prof, p)
    local footCost
    c.icon:SetTexture(SP.Icon(p))
    c.name:SetText(SP.Name(p))
    local needName = p.needs and prof.byspell[p.needs] and SP.Name(prof.byspell[p.needs])
    local taken
    if state == "closed" then
        for _, q in ipairs(prof.paths) do if q ~= p and q.group == p.group and SP.Knows(q.spell) then taken = SP.Name(q) end end
    end
    local low = (UnitLevel("player") or 0) < (p.level or 0)
    local text, r, g, b
    if state == "known" then text, r, g, b = "Yours", 0.4, 0.87, 0.47
    elseif state == "closed" then text, r, g, b = Addon.Tr("%s taken"):format(taken or ""), 0.6, 0.62, 0.66
    elseif state == "needs" then text, r, g, b = Addon.Tr("Needs %s"):format(needName or "?"), 0.6, 0.62, 0.66
    elseif low then text, r, g, b = "Level " .. p.level, 1, 0.45, 0.4
    else text, r, g, b = Addon.TrAs("Available", "path"), 1, 0.62, 0.23 end
    -- the chip's text a lighter shade of its colour, on a quiet tint of it, so it reads crisply
    c.badge:SetText(text)
    c.badge:SetTextColor(r + (1 - r) * 0.3, g + (1 - g) * 0.3, b + (1 - b) * 0.3)
    c.chip.bg:SetColorTexture(r * 0.35, g * 0.35, b * 0.35, 0.55)
    c.chip:SetWidth(K.TextWidth(text, 12) + 16)
    c.edge:SetShown(state == "known")
    c.bd:Set(state == "known" and "accent" or "borderDim", 1)
    c:SetAlpha(state == "closed" and 0.55 or 1)
    local others = SP.Others(p.spell)
    if #others > 0 then
        local bits = {}
        for i, o in ipairs(others) do bits[i] = R.ClassText and R.ClassText(o.who, o.class) or o.who end
        c.also:SetText(Addon.Tr("Also: %s"):format(table.concat(bits, ", ")))
        c.also:Show()
    else
        c.also:Hide()
    end
    local textW = width - PAD * 2 - 38
    textW = width - PAD * 2 - 48
    c.name:SetWidth(textW) c.also:SetWidth(textW)
    local headH = math.ceil(c.name:GetStringHeight() or 16) + 5 + 18
    if c.also:IsShown() then headH = headH + 5 + math.ceil(c.also:GetStringHeight() or 12) end
    local y = PAD + math.max(36, headH) + 8
    local makes = SP.Unlocks(p)
    if #makes > 0 then
        y = head(c, y, "Makes")
        for i = 1, math.min(6, #makes) do
            local rec = makes[i]
            local q = PG and PG.ItemQuality(rec.i) or 1
            local col = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex or "|cffffffff"
            y = place(c, cardRow(c), y, { icon = PG and PG.ItemIcon(rec.i) or 134400, text = col .. rec.n .. "|r",
                right = GOLD .. (rec.k and rec.k[1] or "") .. "|r", item = rec.i })
        end
        if #makes > 6 then y = place(c, cardRow(c), y, { text = DIM .. "+" .. (#makes - 6) .. " more|r" }) end
    end
    if state ~= "known" then
        local steps = SP.Steps(p, side)
        if #steps > 0 then
            y = head(c, y, "Quest")
            for i, st in ipairs(steps) do
                local done = SP.Done(st.q)
                local npc = st.npc
                local spot = npc and npc[3] and { map = npc[3], x = npc[4], y = npc[5], name = npc[2], zone = npc[6] } or nil
                local lead = done and Addon.UIKit.InlineTick(12) .. " " or (DIM .. i .. ".|r ")
                y = place(c, cardRow(c), y, { text = lead .. (done and DIM or "|cffffffff") .. SP.QuestName(st) .. "|r",
                    sub = npc and (npc[2] .. " · " .. (npc[6] or "")) or nil, spot = not done and spot or nil })
            end
            local bring, cost, priced = {}, 0, true
            for _, st in ipairs(steps) do
                if not SP.Done(st.q) then for _, b in ipairs(st.bring or {}) do bring[#bring + 1] = b end end
            end
            if #bring > 0 then
                y = head(c, y, "Bring")
                local known = PG and PG.Known(p.slug) or {}
                for _, b in ipairs(bring) do
                    local n = math.min(have(b[1]), b[2])
                    local m = maker(b[1])
                    local tag = m and (known[m.rec.n] and (GOOD .. "You make this|r") or "Crafted") or nil
                    local col = n >= b[2] and GOOD or (n > 0 and "|cffffffff" or DIM)
                    y = place(c, cardRow(c), y, { icon = PG and PG.ItemIcon(b[1]) or 134400,
                        text = PG and PG.ItemName(b[1]) or ("item " .. b[1]), sub = tag,
                        right = col .. n .. " / " .. b[2] .. "|r", item = b[1] })
                    local v, ok = shortfall(b[1], b[2])
                    cost = cost + v
                    if not ok then priced = false end
                end
                if cost > 0 then footCost = money(cost) .. (priced and "" or (DIM .. " +|r")) end
            end
        end
    end
    for i = c.n + 1, #c.rows do c.rows[i]:Hide() end
    c.foot:SetShown(footCost ~= nil)
    c.foot.value:SetText(footCost or "")
    local h = y + PAD - 2 + (footCost and 34 or 0)
    c:SetHeight(h)
    return h
end

function Addon.CreateSpecsPage(page, kit)
    local PG = Addon.ProfGuide
    local labels = {}
    for i, prof in ipairs(D.specs) do
        local pp = PG and PG.Prof and PG.Prof(prof.slug)
        labels[i] = pp and pp.name or prof.name
    end
    local pick = 1
    local seg = K.Segmented(page, labels, function(v) pick = v page.paint() end)
    seg:SetPoint("TOPLEFT", 0, -58)
    local segW = 0
    for _, label in ipairs(labels) do segW = math.max(segW, K.TextWidth(label, 12) + 30) end
    seg:SetWidth(segW * #labels)
    seg:SetHeight(28)
    for _, b in ipairs(seg.buttons or {}) do if b.t then K.setFont(b.t, 12) end end
    local info = K.T(page, 12, "dim", "LEFT")
    info:SetPoint("LEFT", seg, "RIGHT", 14, 0)
    info:SetPoint("RIGHT", page, "RIGHT", -18, 0)
    local scroll = Addon.ProfScroll(page)
    scroll:SetPoint("TOPLEFT", 0, -98)
    scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    local body = scroll.content
    local cards, groupHeads = {}, {}
    local function chooseDefault()
        local mine = PG and PG.Mine and PG.Mine() or {}
        for i, prof in ipairs(D.specs) do
            for _, slug in ipairs(mine) do if slug == prof.slug then return i end end
        end
        return 1
    end
    pick = chooseDefault()
    seg:SetValue(pick)
    page.paint = function()
        if not page:IsVisible() then return end
        local prof = D.specs[pick]
        local skill = PG and PG.Skill(prof.slug)
        info:SetText(skill and ("Skill " .. skill) or "")
        local side = SP.Side()
        local W = math.max(300, (scroll:GetWidth() or 600) - 4)
        body:SetWidth(W)
        local groups, order = {}, {}
        for _, p in ipairs(prof.paths) do
            p.slug = prof.slug
            if not groups[p.group] then groups[p.group] = {} order[#order + 1] = p.group end
            table.insert(groups[p.group], p)
        end
        local y, ci, hi = 0, 0, 0
        for gi, g in ipairs(order) do
            local list = groups[g]
            if gi > 1 then
                hi = hi + 1
                local h = groupHeads[hi]
                if not h then h = K.T(body, 12, "accent", "LEFT", true) groupHeads[hi] = h end
                h:ClearAllPoints()
                h:SetPoint("TOPLEFT", 2, -(y + 6))
                local first = list[1]
                h:SetText(first.needs and prof.byspell[first.needs] and Addon.Tr("%s masteries"):format(SP.Name(prof.byspell[first.needs])) or "")
                h:Show()
                y = y + 28
            end
            local w = math.floor((W - CARD_GAP * (#list - 1)) / #list)
            local tallest = 0
            for i, p in ipairs(list) do
                ci = ci + 1
                local c = cards[ci] or newCard(body)
                cards[ci] = c
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", (i - 1) * (w + CARD_GAP), -y)
                c:Show()
                tallest = math.max(tallest, paintCard(c, prof, p, side, w))
            end
            for i = ci - #list + 1, ci do cards[i]:SetHeight(tallest) end
            y = y + tallest + CARD_GAP
        end
        for i = ci + 1, #cards do cards[i]:Hide() end
        for i = hi + 1, #groupHeads do groupHeads[i]:Hide() end
        body:SetHeight(math.max(1, y))
    end
    SP.OnChange(function() if page:IsVisible() then page.paint() end end)
    if PG and PG.OnItemInfo then PG.OnItemInfo(function() if page:IsVisible() then page.paint() end end) end
    page:HookScript("OnShow", page.paint)
    scroll:HookScript("OnSizeChanged", function() if page:IsVisible() then page.paint() end end)
    local bags = CreateFrame("Frame", nil, page)
    bags:RegisterEvent("BAG_UPDATE_DELAYED")
    local due
    bags:SetScript("OnEvent", function()
        if due or not page:IsVisible() or InCombatLockdown() then return end
        due = true
        C_Timer.After(0.5, function() due = false page.paint() end)
    end)
end

SP._test = { db = db }
