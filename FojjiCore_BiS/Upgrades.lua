local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ and Addon.DJ.Gear and Addon.DJ.Gear.Advisor) then return end
local FDJ = Addon.DJ
local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Plan = FDJ.Gear
local Measure, Advisor, Ench = Plan.Measure, Plan.Advisor, Plan.Enchants

local HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_WEAPONOFFHAND = true }

local function twoHander(itemID)
    return itemID and select(4, C_Item.GetItemInfoInstant(itemID)) == "INVTYPE_2HWEAPON" or false
end

local function groupOf(key)
    for _, g in ipairs(Plan.GROUPS) do if g.key == key then return g end end
end

function Plan.PieceValue(itemID, weights, slot, class, item)
    item = item or Measure.Item(itemID)
    local value = Measure.ItemValue(itemID, weights, item)
    if not value or slot ~= 17 then return value end
    local dps = item and HAND[item.loc or ""] and item.stats.DPS
    if not dps then return value end
    class = class or Measure.WeightClass(weights)
    local asMain = item.loc == "INVTYPE_WEAPONOFFHAND" and (weights[Measure.DpsStat(17, class) or ""] or 0)
        or (weights[Measure.DpsStat(16, class) or ""] or 0)
    return value + dps * (Advisor.DpsWorth("offhand", class, weights) - asMain)
end

function Plan.PlannedValue(g, index, itemID, weights, view, item)
    local slot = g.slots[index] or g.slots[1]
    local class = Plan.ClassOf(view)
    local value = Plan.PieceValue(itemID, weights, slot, class, item)
    if not value then return nil end
    local row = Ench.BySpell(Ench.PlannedSpell(g, index, view))
    if row and Ench.Fits(row, g, itemID, class) then value = value + Ench.Value(row, weights, itemID, slot, class) end
    return value
end

local Worn = {}
Worn.__index = Worn

function Plan.WornGear(weights, view)
    return setmetatable({ weights = weights, view = view, value = {}, item = {}, partner = {} }, Worn)
end

function Worn:Slot(slot)
    local value = self.value[slot]
    if value then return value, self.item[slot] or nil end
    local id = GetInventoryItemID("player", slot)
    value = 0
    if id then
        value = (Plan.PieceValue(id, self.weights, slot, nil, Measure.WornItem(slot)) or 0) + Ench.Value(Ench.Worn(slot), self.weights, id, slot)
    end
    self.value[slot], self.item[slot] = value, id or false
    return value, id
end

function Worn:Partner(g, index)
    local key = g.key .. index
    local hit = self.partner[key]
    if not hit then
        local id = Plan.SlotPick(g, index, self.view)
        hit = { id = id, value = id and Plan.PlannedValue(g, index, id, self.weights, self.view) or 0 }
        self.partner[key] = hit
    end
    return hit.id, hit.value
end

function Worn:Replaces(g, index, itemID, value)
    local one, two = g.slots[1], g.slots[2]
    if not two then return one end
    local a, wornA = self:Slot(one)
    local b, wornB = self:Slot(two)
    if itemID and itemID == wornA then return one end
    if itemID and itemID == wornB then return two end
    local other, theirs = self:Partner(g, index == 1 and 2 or 1)
    if other and other ~= itemID then
        if other == wornA then return two end
        if other == wornB then return one end
    end
    local low, high = one, two
    if b < a then low, high = two, one end
    if not (other and itemID) or other == itemID then return low end
    local mine = value or Plan.PlannedValue(g, index, itemID, self.weights, self.view) or 0
    if mine == theirs then return index == 1 and low or high end
    return mine > theirs and low or high
end

function Worn:Same(g, itemID)
    for _, slot in ipairs(g.slots) do
        if itemID and select(2, self:Slot(slot)) == itemID then return Measure.WornItem(slot) end
    end
end

function Worn:Pair(g, itemID)
    if g.key ~= "mainhand" and g.key ~= "offhand" then return end
    if g.key == "mainhand" and twoHander(itemID) then return 17 end
    if not twoHander(select(2, self:Slot(16))) then return end
    local other = self:Partner(groupOf(g.key == "mainhand" and "offhand" or "mainhand"), 1)
    return g.key == "offhand" and 16 or nil, other and not twoHander(other) and other or nil
end

function Worn:Hands(g, itemID, value, pair)
    local main, worn = self:Slot(16)
    local off = self:Slot(17)
    local both = twoHander(worn)
    if g.key == "mainhand" then
        if twoHander(itemID) then return main + off end
        if not both then return main end
        local other, theirs = self:Partner(groupOf("offhand"), 1)
        if not other then return main end
        return pair and main - theirs or math.min(main, value)
    end
    local other, theirs = self:Partner(groupOf("mainhand"), 1)
    if twoHander(other) and not pair then return value end
    if not both then return off end
    return other and not twoHander(other) and math.max(0, main - theirs) or main
end

function Worn:Against(g, index, itemID, value, pair)
    if g.key == "mainhand" or g.key == "offhand" then return self:Hands(g, itemID, value, pair) end
    return (self:Slot(self:Replaces(g, index, itemID, value)))
end

function Worn:Gain(g, index, itemID, pair)
    local value = Plan.PlannedValue(g, index, itemID, self.weights, self.view, self:Same(g, itemID))
    return value and value - self:Against(g, index, itemID, value, pair)
end

function Worn:EnchantGain(g, index)
    local row = Ench.Planned(g, index, self.view)
    if not row then return nil end
    local slot = g.slots[index] or g.slots[1]
    local id = select(2, self:Slot(slot))
    if not id or id ~= Plan.SlotPick(g, index, self.view) then return nil end
    local on = Ench.Worn(slot)
    if on and on.effect == row.effect then return nil end
    return Ench.Value(row, self.weights, id, slot) - Ench.Value(on, self.weights, id, slot), row
end

function Plan.PlaceOf(itemID)
    local tier, raid, token, tokenBoss = Plan.TierSource(itemID)
    if tier then
        local _, odds
        if raid then
            _, odds = Plan.Source(Plan.TierToken(itemID))
            return "d:" .. raid.key, FDJ.DungeonTitle(raid), raid, tokenBoss, odds
        end
        return "t:" .. tier, tier, nil, token
    end
    local boss, odds = Plan.Source(itemID)
    if boss and boss.unverified then return "unverified", boss.n end
    if boss and boss.dungeon then return "d:" .. boss.dungeon.key, FDJ.DungeonTitle(boss.dungeon), boss.dungeon, boss.n, odds end
    local quest = Plan.QuestFor(itemID)
    if quest then return "quest", L.PLAN_QUESTS, nil, quest.t end
    local src = Plan.ItemSource and Plan.ItemSource[itemID]
    if src and src[1] == "quest" then return "quest", L.PLAN_QUESTS, nil, src[2] end
    local short = src and L["PLAN_SRC_SHORT_" .. src[1]]
    local label = short and short:format(src[2] or "") or L.PLAN_SRC_SHORT_unknown
    local detail = Plan.SourceDetail(itemID, src)
    return "s:" .. label, label, nil, detail ~= "" and detail or nil
end

function Plan.Todo(view, mine, worn)
    local out = { planned = 0, have = 0, missing = 0, enchants = 0 }
    for _, g in ipairs(Plan.GROUPS) do
        if not g.optional then
            for index = 1, Plan.SlotCount(g) do
                local id = Plan.SlotPick(g, index, view)
                if id then
                    out.planned = out.planned + 1
                    local state = mine and Plan.State(g, id) or "missing"
                    if state ~= "missing" then out.have = out.have + 1 end
                    if state == "equipped" then
                        local gain, row = worn:EnchantGain(g, index)
                        if row then
                            out.enchants = out.enchants + 1
                            out[#out + 1] = { group = g, index = index, id = id, state = "enchant", row = row, gain = gain }
                        end
                    else
                        if state == "missing" then out.missing = out.missing + 1 end
                        local gain
                        if mine then gain = worn:Gain(g, index, id)
                        else gain = Plan.PlannedValue(g, index, id, worn.weights, view) end
                        out[#out + 1] = { group = g, index = index, id = id, state = state, gain = gain }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        local x, y = a.gain or 0, b.gain or 0
        if x ~= y then return x > y end
        if a.id ~= b.id then return a.id < b.id end
        return a.index < b.index
    end)
    return out
end

function Plan.Places(todo)
    local places, byKey = {}, {}
    for _, e in ipairs(todo) do
        if e.state == "missing" then
            local key, label, dungeon, boss, odds = Plan.PlaceOf(e.id)
            local p = byKey[key]
            if not p then
                p = { key = key, label = label, dungeon = dungeon, gain = 0 }
                byKey[key] = p
                places[#places + 1] = p
            end
            p[#p + 1] = e
            e.boss, e.odds = boss, odds
            if (e.gain or 0) > 0 then p.gain = p.gain + e.gain end
        end
    end
    table.sort(places, function(a, b)
        if a.gain ~= b.gain then return a.gain > b.gain end
        if #a ~= #b then return #a > #b end
        return a.label < b.label
    end)
    return places
end

function Plan.PointsText(gain, plain)
    local pts = gain and math.floor(gain + 0.5) or 0
    return pts ~= 0 and (plain and "%d" or "%+d"):format(pts) or ""
end

function Plan.IsCaster(weights) return (weights.SP or weights.HEAL) and not weights.AP and true or false end

function Plan.HitTotals(weights, wornStats, planStats)
    local caster = Plan.IsCaster(weights)
    local cap = Measure.HitCap(caster)
    local from, to = wornStats.HIT or 0, planStats.HIT or 0
    local now = math.max(Measure.CurrentHit(caster), from)
    return now, math.max(0, now - from + to), cap
end

local function pattern(text, fallback)
    text = type(text) == "string" and text or fallback
    text = text:gsub("%%%d%$", "%%")
    text = text:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
    return "^%s*" .. text:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "%s*$"
end
local HEAD, LATER, ACTIVE = pattern(ITEM_SET_NAME, "%s (%d/%d)"), pattern(ITEM_SET_BONUS_GRAY, "(%d) Set: %s"), pattern(ITEM_SET_BONUS, "Set: %s")
local known, thresholds = {}, {}
FDJ:On("PLAYER_EQUIPMENT_CHANGED", function() wipe(known) end)

function Plan.SetOf(itemID)
    local hit = known[itemID]
    if hit ~= nil then return hit or nil end
    if not (C_TooltipInfo and C_TooltipInfo.GetItemByID and C_Item.GetItemInfo(itemID)) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or type(data) ~= "table" or not data.lines then return nil end
    local set, partial, named
    local tier = Plan.TierToken(itemID) and Plan.TierByItem[itemID]
    if tier then set = { name = tier[1], have = 0, total = #tier[3], bonuses = {} } end
    for i = 2, #data.lines do
        local text = data.lines[i].leftText
        if type(text) == "string" and not FDJ.Secret(text) then
            local name, have, total = nil, nil, nil
            if not named then name, have, total = text:match(HEAD) end
            if name and tonumber(total) > 1 then
                named = true
                set = { name = name, have = tonumber(have), total = tonumber(total), bonuses = {} }
            elseif set then
                local need, bonus = text:match(LATER)
                if not need then bonus = text:match(ACTIVE) end
                if bonus then
                    local key = set.name .. "\n" .. bonus
                    if need then thresholds[key] = tonumber(need) end
                    set.bonuses[#set.bonuses + 1] = { need = thresholds[key], text = bonus }
                elseif text:find(":%s*$") then partial = true end
            end
        end
    end
    if partial or C_Item.IsItemDataCachedByID and not C_Item.IsItemDataCachedByID(itemID) then return set end
    known[itemID] = set or false
    return set
end

function Plan.SetPieces(wornSet, planSet)
    local out, byName = {}, {}
    local function count(set, field)
        for slot, id in pairs(set or {}) do
            local info = Plan.SetOf(id)
            if info then
                local e = byName[info.name]
                if not e then
                    e = { name = info.name, total = info.total, have = info.have, bonuses = info.bonuses, now = 0, plan = 0 }
                    byName[info.name] = e
                    out[#out + 1] = e
                end
                e[field] = e[field] + 1
            end
        end
    end
    count(wornSet, "now")
    count(planSet, "plan")
    for i = #out, 1, -1 do
        if out[i].now < 2 and out[i].plan < 2 then table.remove(out, i) end
    end
    table.sort(out, function(a, b)
        if a.plan ~= b.plan then return a.plan > b.plan end
        if a.now ~= b.now then return a.now > b.now end
        return a.name < b.name
    end)
    return out
end

function Plan.BonusState(set, bonus)
    local need = bonus.need
    if need then return set.plan >= need and "good" or (set.now >= need and "bad" or "dim") end
    return set.plan >= set.have and "good" or "muted"
end

local function itemLine(e)
    local name, _, quality = C_Item.GetItemInfo(e.id)
    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    return name or (Plan.ItemNames and Plan.ItemNames[e.id]) or L.LOADING, qc
end
Plan.TodoName = itemLine

function Plan.PlaceTip(owner, place, own)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText(Addon.TrText(place.label), 1, 1, 1)
    for _, e in ipairs(place) do
        local name, qc = itemLine(e)
        local r, g, b = RGB(C.text)
        if qc then r, g, b = qc.r, qc.g, qc.b end
        local tone = (e.gain or 0) < 0 and C.bad or own and C.good or C.muted
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(Addon.TrText(name), Addon.TrText(Plan.PointsText(e.gain, not own)), r, g, b, tone[1], tone[2], tone[3])
        local from = e.boss
        if e.odds then from = (from and from .. "  ·  " or "") .. FDJ.DropPercent(e.odds) .. "%" end
        if from then GameTooltip:AddLine(Addon.TrText(from), C.muted[1], C.muted[2], C.muted[3]) end
    end
    GameTooltip:Show()
end

function Plan.BuildPlaces(parent, api)
    local box = CreateFrame("Frame", nil, parent)
    Kit.Fill(box, C.field, 0.45)
    Kit.Edge(box, C.borderDim)
    box.cap = Kit.Text(box, "tiny", C.accent)
    box.cap:SetPoint("TOPLEFT", 12, -10)
    box.cap:SetText(L.PLAN_DROPS_WHERE:upper())
    box.none = Kit.Text(box, "small", C.dim)
    box.none:SetPoint("TOPLEFT", 12, -42)
    box.none:SetPoint("RIGHT", -12, 0)
    box.none:SetWordWrap(true)
    box.rows = {}
    local ROW, TOP, ICON = 24, 30, 20
    local function rowAt(i)
        local r = box.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, box)
        r:SetHeight(ROW)
        r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.bg:SetAllPoints()
        r.gain = Kit.Text(r, "small", C.good, "RIGHT")
        r.gain:SetPoint("RIGHT", -8, 0)
        r.count = Kit.Text(r, "tiny", C.dim, "RIGHT")
        r.count:SetPoint("RIGHT", -54, 0)
        r.name = Kit.Text(r, "small", C.white)
        r.icons = {}
        r.name:SetWordWrap(true)
        r.hl = r:CreateTexture(nil, "HIGHLIGHT")
        r.hl:SetAllPoints()
        r:SetScript("OnEnter", function(self) if self.place then Plan.PlaceTip(self, self.place, api.mine()) end end)
        r:SetScript("OnLeave", Kit.HideTip)
        r:SetScript("OnClick", function(self)
            local place = self.place
            if not place then return end
            if place.dungeon and FDJ.Journal and FDJ.Journal.Open then
                FDJ.Journal.Open(place.dungeon, "overview")
            else
                api.focus(place[1].group, place[1].index)
            end
        end)
        box.rows[i] = r
        return r
    end
    local function paintIcons(r, place, x, y, width)
        local n = x and math.min(#place, math.floor(width / (ICON + 5))) or 0
        for i = 1, n do
            local icon = r.icons[i]
            if not icon then
                icon = { rim = r:CreateTexture(nil, "ARTWORK"), art = r:CreateTexture(nil, "ARTWORK", nil, 1) }
                icon.rim:SetSize(ICON, ICON)
                icon.art:SetPoint("TOPLEFT", icon.rim, 1, -1)
                icon.art:SetPoint("BOTTOMRIGHT", icon.rim, -1, 1)
                Addon.UIKit.Crop(icon.art)
                r.icons[i] = icon
            end
            icon.rim:ClearAllPoints()
            icon.rim:SetPoint("BOTTOMLEFT", x + (i - 1) * (ICON + 5), y)
            local _, qc = itemLine(place[i])
            icon.rim:SetColorTexture(RGB(qc and { qc.r, qc.g, qc.b } or C.border, 0.85))
            icon.art:SetTexture(C_Item.GetItemIconByID(place[i].id) or 134400)
            icon.rim:Show()
            icon.art:Show()
        end
        for i = n + 1, #r.icons do
            r.icons[i].rim:Hide()
            r.icons[i].art:Hide()
        end
    end
    function box.Update(height, todo, width)
        box:SetShown(height >= 60)
        if height < 60 then return end
        local places = Plan.Places(todo)
        local own = api.mine()
        local y, shown = TOP, 0
        local tall = ROW + ICON + 5
        local beside = width >= 480 and 230
        local icons = not beside and #places > 0 and TOP + #places * (tall + 2) <= height - 6
        for i, place in ipairs(places) do
            local r = rowAt(i)
            r.place = place
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 8, -y)
            r:SetPoint("RIGHT", -8, 0)
            r.count:SetText(#place == 1 and L.PLAN_DROPS_ONE or L.PLAN_DROPS_N:format(#place))
            r.gain:SetText(Plan.PointsText(place.gain, not own))
            r.gain:SetTone(own and C.good or C.muted)
            r.name:SetText(place.label)
            r.name:SetTone(place.dungeon and C.white or C.text)
            r.name:ClearAllPoints()
            r.name:SetWidth(math.max(40, (beside or width - 16 - 62) - 8 - (beside and 8 or math.ceil(r.count:GetUnboundedStringWidth()))))
            local nameH = math.ceil(r.name:GetStringHeight() or 12)
            local h = math.max(beside and ICON + 6 or ROW, nameH + 10)
            r.name:SetPoint("TOPLEFT", 8, -math.floor((h - nameH) / 2))
            r.count:ClearAllPoints()
            r.count:SetPoint("RIGHT", r, "TOPRIGHT", -54, -h / 2)
            r.gain:ClearAllPoints()
            r.gain:SetPoint("RIGHT", r, "TOPRIGHT", -8, -h / 2)
            if icons then h = h + ICON + 5 end
            if y + h > height - 6 then break end
            paintIcons(r, place, icons and 8 or beside, beside and math.floor((h - ICON) / 2) or 6, beside and width - beside - 150 or width - 28)
            r:SetHeight(h)
            r.bg:SetColorTexture(RGB(C.field, i % 2 == 1 and 0.6 or 0.25))
            r.hl:SetColorTexture(RGB(C.accent, 0.08))
            r:Show()
            y, shown = y + h + (icons and 2 or 0), i
        end
        for i = shown + 1, #box.rows do box.rows[i]:Hide() end
        box.none:SetText(todo.planned == 0 and L.PLAN_NOTHING or L.PLAN_DROPS_NONE)
        box.none:SetShown(#places == 0)
    end
    return box
end

local WORDS = {
    ruRU = { ["Stored"] = "В запасе", ["No enchant"] = "Без чар", ["Enchants"] = "Чары", ["Enchant: %s"] = "Чары: %s", ["All gear"] = "Все вещи", ["Raid gear"] = "Рейды", ["Dungeon gear"] = "Подземелья" },
    frFR = { ["Stored"] = "En réserve", ["No enchant"] = "Sans enchantement", ["Enchants"] = "Enchantements", ["Enchant: %s"] = "Enchantement : %s", ["All gear"] = "Tout l'équipement", ["Raid gear"] = "Raids", ["Dungeon gear"] = "Donjons" },
    koKR = { ["Stored"] = "보관 중", ["No enchant"] = "마법부여 없음", ["Enchants"] = "마법부여", ["Enchant: %s"] = "마법부여: %s", ["All gear"] = "모든 장비", ["Raid gear"] = "공격대", ["Dungeon gear"] = "던전" },
    zhCN = { ["Stored"] = "已存放", ["No enchant"] = "无附魔", ["Enchants"] = "附魔", ["Enchant: %s"] = "附魔：%s", ["All gear"] = "全部装备", ["Raid gear"] = "团队副本", ["Dungeon gear"] = "地下城" },
    zhTW = { ["Stored"] = "已存放", ["No enchant"] = "無附魔", ["Enchants"] = "附魔", ["Enchant: %s"] = "附魔：%s", ["All gear"] = "全部裝備", ["Raid gear"] = "團隊副本", ["Dungeon gear"] = "地城" },
}
if Addon.TR then
    for text, word in pairs(WORDS[Addon.Locale] or {}) do
        if Addon.TR[text] == nil then Addon.TR[text] = word end
    end
    if Addon.Translated then
        for key, value in pairs(L) do
            if type(value) == "string" and key:find("^ENCH_") then L[key] = Addon.Tr(value) end
        end
    end
end
