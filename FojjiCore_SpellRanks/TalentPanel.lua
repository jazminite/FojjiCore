local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ and Addon.DJ.SpellRanks and Addon.DJ.SpellRanks.Talents) then return end
local FDJ = Addon.DJ
local Talents = FDJ.SpellRanks.Talents
local Kit, C, L = FDJ.Kit, FDJ.Colors, FDJ.L

local Panel = {}
Talents.Panel = Panel

local CELL, GAP = 38, 10
local COLS = 4
local PAD = 14
local win, entry
local data
local plan = { ranks = {} }
local view
local plans = {}
local ov
local treeArt, treeIcon

local unspent
-- the level your first talent point came at (10, or earlier with legacy talents), worked out from
-- your own level and points; 10 when that can't be read or the plan is for another class
local firstAt, owned = 10, 0
local function measure()
    firstAt, owned = 10, 0
    if not (data and data.mine) then return end
    local pts = 0
    for t = 1, 3 do pts = pts + (data.trees[t].points or 0) end
    local free = unspent()
    if type(free) == "number" and not (FDJ.Secret and FDJ.Secret(free)) then pts = pts + free end
    owned = pts
    local lvl = UnitLevel and UnitLevel("player")
    if pts > 0 and type(lvl) == "number" and not (FDJ.Secret and FDJ.Secret(lvl)) then
        firstAt = math.min(10, math.max(1, lvl - pts + 1))
    end
end
local function levelCap()
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel()
    return (type(cap) == "number" and cap > 0) and cap or 60
end
local function levelFor(n) return math.min(levelCap(), math.max(1, n) + firstAt - 1) end
local function maxPoints()
    return math.max(1, levelCap() - 9, owned)
end

local function totals()
    local tree, total = { 0, 0, 0 }, 0
    for id, n in pairs(plan.ranks) do
        local tal = data and data.byID[id]
        if tal and n > 0 then
            tree[tal.tab] = tree[tal.tab] + n
            total = total + n
        end
    end
    return tree, total
end

local function rowOf(tal) return tal.row or tal.tier end
-- the planner follows the tree as drawn: each row down needs 5 more points in that tree.
-- (The game's own unlock conditions can include things tied to your character, which stopped
-- the planner going past what you could take right now.)
local function needOf(tal) return (rowOf(tal) - 1) * 5 end

local function above(tab, row)
    local n = 0
    for id, r in pairs(plan.ranks) do
        local tal = data.byID[id]
        if tal and tal.tab == tab and rowOf(tal) < row then n = n + r end
    end
    return n
end

local function prereqMet(id)
    local need = data.needs[id]
    if not need then return true end
    local req = data.byID[need]
    return (plan.ranks[need] or 0) >= (req and req.max or 1)
end

local function canAdd(id)
    local tal = data.byID[id]
    if not tal or (plan.ranks[id] or 0) >= tal.max then return false end
    local _, total = totals()
    if total >= maxPoints() then return false end
    if above(tal.tab, rowOf(tal)) < needOf(tal) then return false end
    return prereqMet(id)
end

local function canRemove(id)
    local have = plan.ranks[id] or 0
    if have <= 0 then return false end
    local tal = data.byID[id]
    if not tal then return false end
    plan.ranks[id] = have - 1
    local ok = true
    for other, n in pairs(plan.ranks) do
        if n > 0 and other ~= id then
            local o = data.byID[other]
            if o and o.tab == tal.tab and rowOf(o) > rowOf(tal) and above(o.tab, rowOf(o)) < needOf(o) then ok = false break end
            if data.needs[other] == id then ok = false break end
        end
    end
    plan.ranks[id] = have
    return ok
end

local function needed()
    local need = 0
    for id, n in pairs(plan.ranks) do
        local tal = data and data.byID[id]
        if tal and n > tal.rank then need = need + (n - tal.rank) end
    end
    return need, unspent()
end

local function orderOf()
    local list, seen = {}, {}
    for _, id in ipairs(plan.order or {}) do
        local n = (seen[id] or 0) + 1
        if n <= (plan.ranks[id] or 0) and data.byID[id] then seen[id] = n list[#list + 1] = id end
    end
    local extra = {}
    for id, n in pairs(plan.ranks) do
        if data.byID[id] then for _ = (seen[id] or 0) + 1, n do extra[#extra + 1] = id end end
    end
    table.sort(extra, function(a, b)
        local ta, tb = data.byID[a], data.byID[b]
        if rowOf(ta) ~= rowOf(tb) then return rowOf(ta) < rowOf(tb) end
        if ta.tab ~= tb.tab then return ta.tab < tb.tab end
        return a < b
    end)
    for _, id in ipairs(extra) do list[#list + 1] = id end
    plan.order = list
    return list
end
Panel.OrderOf = function() return data and orderOf() or {} end

local function picks()
    if data and plan.order then
        local out, have = {}, {}
        for _, id in ipairs(orderOf()) do
            local tal = data.byID[id]
            if tal then
                have[id] = (have[id] or 0) + 1
                out[#out + 1] = { id = id, rank = have[id], tab = tal.tab, tier = rowOf(tal) }
            end
        end
        return out
    end
    local out = {}
    for id, n in pairs(plan.ranks) do
        local tal = data.byID[id]
        if tal and n > 0 then out[#out + 1] = { id = id, rank = n, tab = tal.tab, tier = rowOf(tal) } end
    end
    table.sort(out, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.tab ~= b.tab then return a.tab < b.tab end
        return a.id < b.id
    end)
    return out
end

function unspent()
    if C_Traits and C_Traits.GetTreeCurrencyInfo and data then
        local ok, config = pcall(C_Traits.GetConfigInfo, data.cfg)
        local treeID = ok and type(config) == "table" and type(config.treeIDs) == "table" and config.treeIDs[1]
        if treeID then
            local okC, list = pcall(C_Traits.GetTreeCurrencyInfo, data.cfg, treeID, false)
            local c = okC and type(list) == "table" and list[1]
            if c and type(c.quantity) == "number" then return c.quantity end
        end
    end
    local n = UnitCharacterPoints and UnitCharacterPoints("player")
    return type(n) == "number" and n or 0
end

local paint

local function load(tpl)
    plan = { ranks = {}, tpl = tpl, loaded = true, class = data.class }
    if tpl then
        plan.order = {}
        for _, p in ipairs(tpl.picks) do
            local node = data.byID[p.id]
            if node then
                local rank = math.min(p.rank, node.max or p.rank)
                for _ = (plan.ranks[p.id] or 0) + 1, rank do plan.order[#plan.order + 1] = p.id end
                plan.ranks[p.id] = math.max(plan.ranks[p.id] or 0, rank)
            end
        end
    else
        for id, tal in pairs(data.byID) do if tal.rank > 0 then plan.ranks[id] = tal.rank end end
    end
    paint()
end

function Panel.Click(id, remove, all)
    local did = false
    repeat
        local ok = remove and canRemove(id) or (not remove and canAdd(id))
        if not ok then break end
        local order = orderOf()
        if remove then
            for i = #order, 1, -1 do if order[i] == id then table.remove(order, i) break end end
        else
            order[#order + 1] = id
        end
        plan.ranks[id] = (plan.ranks[id] or 0) + (remove and -1 or 1)
        did = true
    until not all
    if did then
        plan.dirty = true
        paint()
    end
    return did
end
function Panel.Plan() return plan end

-- the plan for each class, and the class last looked at, are kept per character between sessions
local function copyList(t)
    local out = {}
    for k, v in pairs(t or {}) do out[k] = v end
    return out
end
local function remember()
    local c = FDJ.char
    if not (c and plan.loaded and plan.class) then return end
    c.talentPlans = c.talentPlans or {}
    c.talentPlans[plan.class] = { tpl = plan.tpl and plan.tpl.name or nil, dirty = plan.dirty or nil,
        ranks = copyList(plan.ranks), order = copyList(plan.order) }
    c.talentView = view
end
Panel.Remember = remember
local function restore()
    local saved = FDJ.char and FDJ.char.talentPlans and FDJ.char.talentPlans[data.class]
    if type(saved) ~= "table" then return nil end
    local p = { ranks = {}, order = {}, loaded = true, class = data.class, dirty = saved.dirty }
    for id, n in pairs(saved.ranks or {}) do
        id = tonumber(id)
        if id and data.byID[id] and type(n) == "number" and n > 0 then p.ranks[id] = math.min(n, data.byID[id].max or n) end
    end
    for _, id in ipairs(saved.order or {}) do if data.byID[id] then p.order[#p.order + 1] = id end end
    if saved.tpl then
        for _, tpl in ipairs(Talents.List(data.class)) do if tpl.name == saved.tpl then p.tpl = tpl break end end
    end
    return p
end

-- an unsaved, unedited copy of your own talents is only a snapshot: read it fresh each time
local function snapshot(p) return p and data and data.mine and p.class == data.class and not p.tpl and not p.dirty end
local function usePlan()
    if plan.loaded and plan.class then plans[plan.class] = plan end
    if not plans[data.class] then plans[data.class] = restore() end
    local p = plans[data.class]
    -- A template may have been edited on another character. Only an unsaved
    -- draft owns its own ranks. Clean templates use the current saved picks.
    if p and p.dirty then plan = p paint() return end
    local active = data.mine and Talents.Following()
    if active and (Panel.planner or not p or snapshot(p)) then load(active) return end
    if p and p.tpl then
        for _, tpl in ipairs(Talents.List(data.class)) do
            if tpl == p.tpl then load(tpl) return end
        end
    end
    load(nil)
end

-- Talent text is read from a private tooltip: reading it through GameTooltip
-- let the game redraw GameTooltip once the spell data arrived, which wiped
-- the name and the rank lines on the first hover.
local scanTip
local function scan(entry, rank)
    if not scanTip then
        scanTip = CreateFrame("GameTooltip", "FojjiCoreTalentScanTip", nil, "GameTooltipTemplate")
    end
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    local lines = {}
    if not (scanTip.SetTraitEntry and pcall(scanTip.SetTraitEntry, scanTip, entry, rank)) then return lines, false end
    for i = 1, scanTip:NumLines() do
        local l, r = _G["FojjiCoreTalentScanTipTextLeft" .. i], _G["FojjiCoreTalentScanTipTextRight" .. i]
        local lt = l and l:GetText()
        if lt and lt ~= "" then
            local lr, lg, lb = l:GetTextColor()
            local rt = r and r:IsShown() and r:GetText() or nil
            local rr, rg, rb = 1, 1, 1
            if rt then rr, rg, rb = r:GetTextColor() end
            lines[#lines + 1] = { lt, lr, lg, lb, rt, rr, rg, rb }
        end
    end
    scanTip:Hide()
    return lines, true
end

local function spellReady(id)
    if not (id and C_Spell and C_Spell.IsSpellDataCached) then return true end
    local ok, cached = pcall(C_Spell.IsSpellDataCached, id)
    if not ok then return true end
    return cached and true or false
end
local function askSpell(id)
    if id and C_Spell and C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
end

-- Every talent's text is asked for as soon as a tree is drawn, a few a frame,
-- so it is already there by the time you hover one.
local warmed, warmQueue, warming = {}, {}, false
local function warmStep()
    for _ = 1, 12 do
        local job = table.remove(warmQueue)
        if not job then warming = false return end
        scan(job[1], job[2])
    end
    C_Timer.After(0, warmStep)
end
local function warm()
    for _, tal in pairs(data.byID or {}) do
        local key = tal.entry or tal.spell
        if key and not warmed[key] then
            warmed[key] = true
            askSpell(tal.spell)
            if tal.entry then
                for r = 1, tal.max or 1 do warmQueue[#warmQueue + 1] = { tal.entry, r } end
            end
        end
    end
    if not warming and #warmQueue > 0 then
        warming = true
        C_Timer.After(0, warmStep)
    end
end

-- The tooltip shows at once with whatever text is there. If the full text is
-- still loading it is filled in shortly after, while you're still hovering.
local TIP_WAIT, TIP_TRIES = 0.1, 10
local settled = {}
local function nodeTip(btn, tries)
    local tal = btn.tal
    if not tal then return end
    local n = plan.ranks[tal.id] or 0
    local rank = math.max(1, n)
    local lines, readable = {}, false
    if tal.entry then lines, readable = scan(tal.entry, rank) end
    local key = tal.id .. ":" .. rank
    if tries and not (btn.tipWait and btn:IsVisible() and btn:IsMouseOver() and GameTooltip:GetOwner() == btn) then return end
    btn.tipWait = nil
    if not settled[key] then
        local full = spellReady(tal.spell) and (not readable or (#lines > 1 and lines[1][1] == tal.name))
        if full or (tries or 0) >= TIP_TRIES then
            settled[key] = true
        else
            askSpell(tal.spell)
            local token = {}
            btn.tipWait = token
            C_Timer.After(TIP_WAIT, function()
                if btn.tipWait == token and btn.tal == tal then nodeTip(btn, (tries or 0) + 1) end
            end)
        end
    end
    GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
    if #lines > 0 then
        GameTooltip:SetText(Addon.TrText(tal.name), 1, 1, 1)
        for i, ln in ipairs(lines) do
            if not (i == 1 and ln[1] == tal.name) then
                if ln[5] then GameTooltip:AddDoubleLine(Addon.TrText(ln[1]), Addon.TrText(ln[5]), ln[2], ln[3], ln[4], ln[6], ln[7], ln[8])
                else GameTooltip:AddLine(Addon.TrText(ln[1]), ln[2], ln[3], ln[4], true) end
            end
        end
    elseif not (tal.spell and GameTooltip.SetSpellByID and pcall(GameTooltip.SetSpellByID, GameTooltip, tal.spell)) then
        GameTooltip:SetText(Addon.TrText(tal.name), 1, 1, 1)
    end
    local have = data.mine and Talents.LiveRank and Talents.LiveRank(tal.id) or (data.mine and tal.rank or n)
    GameTooltip:AddLine(" ")
    if have == n then
        GameTooltip:AddLine(L.TAL_RANK:format(n, tal.max), C.accent[1], C.accent[2], C.accent[3])
    else
        GameTooltip:AddLine(L.TAL_PLANNED:format(n, tal.max), C.accent[1], C.accent[2], C.accent[3])
        GameTooltip:AddLine(L.TAL_LEARNED:format(have, tal.max), C.muted[1], C.muted[2], C.muted[3])
    end
    local need = needOf(tal)
    if above(tal.tab, rowOf(tal)) < need then
        GameTooltip:AddLine(L.TAL_NEEDS_POINTS:format(need, data.trees[tal.tab].name), C.bad[1], C.bad[2], C.bad[3])
    end
    if not prereqMet(tal.id) then
        local req = data.byID[data.needs[tal.id]]
        GameTooltip:AddLine(L.TAL_NEEDS_TALENT:format(req and req.max or 1, req and req.name or "?"), C.bad[1], C.bad[2], C.bad[3])
    end
    GameTooltip:Show()
end

local GOLD, GREY = { 1.0, 0.82, 0.18 }, { 0.30, 0.31, 0.33 }
local function newNode(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CELL, CELL)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints()
    b.back:SetColorTexture(0, 0, 0, 0.85)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4)
    b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexCoord(0.04, 0.96, 0.04, 0.96)
    b.ring = {}
    for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetPoint(spec[1], spec[1]:find("LEFT") and 2 or -2, spec[1]:find("TOP") and -2 or 2)
        t:SetPoint(spec[2], spec[2]:find("LEFT") and 2 or -2, spec[2]:find("TOP") and -2 or 2)
        if spec[3] then t:SetHeight(2) else t:SetWidth(2) end
        b.ring[i] = t
    end
    b.halo = {}
    for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetPoint(spec[1], spec[1]:find("LEFT") and -1 or 1, spec[1]:find("TOP") and 1 or -1)
        t:SetPoint(spec[2], spec[2]:find("LEFT") and -1 or 1, spec[2]:find("TOP") and 1 or -1)
        if spec[3] then t:SetHeight(2) else t:SetWidth(2) end
        t:Hide()
        b.halo[i] = t
    end
    b.pill = CreateFrame("Frame", nil, b)
    b.pill:SetFrameLevel(b:GetFrameLevel() + 3)
    b.pill:SetSize(16, 15)
    b.pill:SetPoint("BOTTOMRIGHT", 3, -3)
    local pb = b.pill:CreateTexture(nil, "BACKGROUND")
    pb:SetAllPoints()
    pb:SetColorTexture(0.03, 0.03, 0.04, 0.95)
    b.rank = b.pill:CreateFontString(nil, "OVERLAY")
    Addon.UIKit.Type(b.rank, 12, nil, STANDARD_TEXT_FONT, "OUTLINE")
    b.rank:SetShadowOffset(0, 0)
    b.rank:SetPoint("CENTER", 0, 0)
    b.pill:Hide()
    b.chip = b.rank
    b:SetScript("OnClick", function(self, mouse)
        if self.tal then Panel.Click(self.tal.id, mouse == "RightButton", IsShiftKeyDown()) end
        nodeTip(self)
    end)
    b:SetScript("OnEnter", function(self) nodeTip(self) end)
    b:SetScript("OnLeave", function(self) self.tipWait = nil GameTooltip:Hide() end)
    return b
end

local function line(parent)
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, 1, 1, 1)
    return t
end

local WIN_W = 900
local function treeWidth() return math.floor((WIN_W - PAD * 2 - 20) / 3) end
local LAY = { cell = CELL, sx = CELL + GAP, sy = CELL + GAP, top = 48 }
local function cellPos(tal, w, lay)
    lay = lay or LAY
    local inset = math.floor(((w or treeWidth()) - (lay.cell + (COLS - 1) * lay.sx)) / 2)
    return inset + (tal.col - 1) * lay.sx, -(lay.top + (tal.tier - 1) * lay.sy)
end

local TREE_ART = {
    WARRIOR = { "WarriorArms", "WarriorFury", "WarriorProtection" },
    PALADIN = { "PaladinHoly", "PaladinProtection", "PaladinCombat" },
    HUNTER = { "HunterBeastMastery", "HunterMarksmanship", "HunterSurvival" },
    ROGUE = { "RogueAssassination", "RogueCombat", "RogueSubtlety" },
    PRIEST = { "PriestDiscipline", "PriestHoly", "PriestShadow" },
    SHAMAN = { "ShamanElementalCombat", "ShamanEnhancement", "ShamanRestoration" },
    MAGE = { "MageArcane", "MageFire", "MageFrost" },
    WARLOCK = { "WarlockCurses", "WarlockSummoning", "WarlockDestruction" },
    DRUID = { "DruidBalance", "DruidFeralCombat", "DruidRestoration" },
}
function treeArt(t)
    local bg
    if GetTalentTabInfo and data and data.mine then
        local ok, a, b, c, d, e = pcall(GetTalentTabInfo, t)
        for _, v in ipairs(ok and { a, b, c, d, e } or {}) do
            if type(v) == "string" and v:match("^%u%l+%u") and not v:find(" ") then bg = v break end
        end
    end
    if not bg then
        local class = data and data.class
        bg = TREE_ART[class or ""] and TREE_ART[class][t]
    end
    return bg and ("Interface\\TalentFrame\\" .. bg) or nil
end

local function buildTrees(host, w, top, h, lay)
    host = host or win
    lay = lay or LAY
    local CELL = lay.cell
    local tiers = data.tiers or 7
    w = w or treeWidth()
    h = h or 48 + tiers * (CELL + GAP) + 6
    top = top or -88
    host.trees = host.trees or {}
    for t = 1, 3 do
        local tr = host.trees[t]
        if not tr then
            tr = CreateFrame("Frame", nil, host)
            Kit.Fill(tr, C.panel, 0.55)
            tr.artTop = tr:CreateTexture(nil, "BACKGROUND", nil, 1)
            tr.artTop:SetPoint("TOPLEFT", 1, -1)
            tr.artTop:SetPoint("BOTTOMRIGHT", -1, 1)
            tr.shade = tr:CreateTexture(nil, "BACKGROUND", nil, 2)
            tr.shade:SetAllPoints()
            tr.shade:SetColorTexture(0, 0, 0, 0.45)
            Kit.Edge(tr, C.borderDim)
            tr.head = Kit.Text(tr, "large", C.white, "LEFT")
            tr.head:SetPoint("TOPLEFT", PAD, -14)
            tr.points = Kit.Text(tr, "large", C.accent, "RIGHT")
            tr.points:SetPoint("TOPRIGHT", -PAD, -14)
            tr.rule = Kit.Line(tr, "TOP", C.borderDim)
            tr.rule:ClearAllPoints()
            tr.rule:SetPoint("TOPLEFT", PAD, -38)
            tr.rule:SetPoint("TOPRIGHT", -PAD, -38)
            tr.nodes, tr.lines = {}, {}
            host.trees[t] = tr
        end
        tr:SetSize(w, h)
        tr:ClearAllPoints()
        if lay.game then tr:SetPoint("TOPLEFT", (t - 1) * w, top) else tr:SetPoint("TOPLEFT", PAD + (t - 1) * (w + 10), top) end
        local art = treeArt(t)
        local ok = art and tr.artTop:SetTexture(art .. "-TopLeft") ~= false
        tr.artTop:SetShown(ok and true or false)
        tr.shade:SetShown(ok and true or false)
        tr.head:SetText(data.trees[t].name)
        if lay.game then
            if not tr.ring then
                tr.ricon = tr:CreateTexture(nil, "ARTWORK")
                tr.ricon:SetSize(30, 30)
                if tr.ricon.SetMask then tr.ricon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
                tr.ring = tr:CreateTexture(nil, "OVERLAY")
                tr.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
                tr.ring:SetSize(81, 81)
                tr.ring:SetPoint("TOPLEFT", tr.ricon, "TOPLEFT", -10.5, 9)
                tr.seam = tr:CreateTexture(nil, "BORDER")
                tr.seam:SetPoint("TOPRIGHT")
                tr.seam:SetPoint("BOTTOMRIGHT")
                tr.seam:SetWidth(2)
                tr.seam:SetColorTexture(0, 0, 0, 0.8)
                tr.glowL = tr:CreateTexture(nil, "ARTWORK")
                tr.glowR = tr:CreateTexture(nil, "ARTWORK")
                for i, g in ipairs({ tr.glowL, tr.glowR }) do
                    g:SetHeight(2)
                    g:SetColorTexture(1, 1, 1, 1)
                    local a, b = (i == 1) and 0 or 0.85, (i == 1) and 0.85 or 0
                    if g.SetGradient and CreateColor then
                        g:SetGradient("HORIZONTAL", CreateColor(0.95, 0.7, 0.3, a), CreateColor(0.95, 0.7, 0.3, b))
                    else
                        g:SetColorTexture(0.95, 0.7, 0.3, 0.5)
                    end
                end
                tr.glowL:SetPoint("TOPLEFT", 12, -76)
                tr.glowL:SetPoint("TOPRIGHT", tr, "TOP", 0, -76)
                tr.glowR:SetPoint("TOPLEFT", tr, "TOP", 0, -76)
                tr.glowR:SetPoint("TOPRIGHT", -12, -76)
            end
            tr.ricon:SetTexture(treeIcon(t))
            tr.head:ClearAllPoints()
            tr.head:SetPoint("TOP", 4, -29)
            tr.ricon:ClearAllPoints()
            tr.ricon:SetPoint("RIGHT", tr.head, "LEFT", -12, 0)
            tr.points:ClearAllPoints()
            tr.points:SetPoint("LEFT", tr.head, "RIGHT", 10, 0)
            tr.rule:Hide()
            for _, e in ipairs(tr.edges or {}) do e:Hide() end
            tr.shade:SetColorTexture(0, 0, 0, 0.38)
            tr.seam:SetShown(t < 3)
        end
        for _, b in ipairs(tr.nodes) do b:Hide() end
        for _, l in ipairs(tr.lines) do l:Hide() end
        local n, ln = 0, 0
        tr.byID = {}
        for id, tal in pairs(data.trees[t].list) do
            n = n + 1
            local b = tr.nodes[n] or newNode(tr)
            tr.nodes[n] = b
            b.tal = tal
            b.icon:SetTexture(tal.icon or 134400)
            b:ClearAllPoints()
            b:SetSize(CELL, CELL)
            b:SetPoint("TOPLEFT", cellPos(tal, w, lay))
            b:Show()
            tr.byID[id] = b
        end
        for id, tal in pairs(data.trees[t].list) do
            local from = data.needs[id] and data.byID[data.needs[id]]
            if from and from.tab == t then
                local fx, fy = cellPos(from, w, lay)
                local tx, ty = cellPos(tal, w, lay)
                local function seg(x1, y1, x2, y2)
                    ln = ln + 1
                    local l = tr.lines[ln] or line(tr)
                    tr.lines[ln] = l
                    l:ClearAllPoints()
                    l:SetPoint("TOPLEFT", math.min(x1, x2) - 1, math.max(y1, y2) + 1)
                    l:SetSize(math.max(2, math.abs(x2 - x1) + 2), math.max(2, math.abs(y2 - y1) + 2))
                    l.to = id
                    l:Show()
                end
                local half = CELL / 2
                if from.col == tal.col then
                    seg(fx + half, fy - CELL, tx + half, ty)
                elseif from.tier == tal.tier then
                    local x1, x2 = from.col < tal.col and fx + CELL or fx, from.col < tal.col and tx or tx + CELL
                    seg(x1, fy - half, x2, ty - half)
                else
                    seg(fx + (from.col < tal.col and CELL or 0), fy - half, tx + half, fy - half)
                    seg(tx + half, fy - half, tx + half, ty)
                end
            end
        end
    end
    if host == win then win:SetSize(PAD * 2 + 3 * w + 20, 88 + h + 64) end
end

local SEL = { 0.40, 0.86, 0.46 }
local function paintNode(b)
    local tal = b.tal
    if not tal then return end
    local id = tal.id
    local n = plan.ranks[id] or 0
    local open = n == 0 and canAdd(id)
    local full = n >= tal.max
    b.icon:SetDesaturated(n == 0 and not open)
    b.icon:SetAlpha((n > 0 or open) and 1 or 0.4)
    local c, a, thick
    if full then c, a, thick = GOLD, 1, 1
    elseif n > 0 or open then c, a, thick = SEL, 0.85, 1
    else c, a, thick = GREY, 0.6, 1 end
    for i, t in ipairs(b.ring) do
        t:SetColorTexture(c[1], c[2], c[3], a)
        if i <= 2 then t:SetHeight(thick) else t:SetWidth(thick) end
        t:Show()
    end
    for _, t in ipairs(b.halo or {}) do
        t:SetColorTexture(c[1], c[2], c[3], 0.22)
        t:SetShown(full)
    end
    if n > 0 or open then
        b.rank:SetText(tostring(n))
        b.rank:SetTextColor(full and GOLD[1] or SEL[1], full and GOLD[2] or SEL[2], full and GOLD[3] or SEL[3])
        b.pill:SetWidth(math.max(16, (b.rank:GetStringWidth() or 8) + 7))
        b.pill:Show()
    else
        b.rank:SetText("")
        b.pill:Hide()
    end
end

local bars = {}
local save
local function openPlanMenu(anchor, items)
    local width = 240
    for _, item in ipairs(items) do
        width = math.max(width, Addon.UIKit.TextWidth(item.text or "", 13) + (item.onDelete and 96 or 58))
    end
    Kit.Menu(anchor, items, math.ceil(width))
end

local function templateMenu(anchor)
    if not data then return end
    local items = {
        { text = data.mine and L.TAL_MINE or L.TAL_BLANK, checked = not plan.tpl and not plan.dirty, onClick = function() Panel.Load(nil) end },
    }
    if #picks() > 0 then items[#items + 1] = { text = "Save as new template...", onClick = function() save(nil, true) end } end
    local list = Talents.List(data.class)
    local active = data.mine and Talents.Following() or nil
    if #list > 0 then items[#items + 1] = { text = L.TAL_SAVED, title = true } end
    for _, tpl in ipairs(list) do
        local sum = Talents.Summary(tpl, data.byID)
        items[#items + 1] = {
            text = tpl.name .. "  " .. FDJ.Paint("dim", sum) .. (tpl == active and ("  " .. FDJ.Paint("accent", L.TAL_ACTIVE)) or ""),
            checked = plan.tpl == tpl,
            onClick = function() Panel.Load(tpl) end,
            onDelete = function()
                Kit.Confirm(L.TAL_DELETE_ASK:format(tpl.name), function()
                    if plan.tpl == tpl then plan.tpl = nil end
                    Talents.Delete(tpl)
                    paint()
                end)
            end,
        }
    end
    openPlanMenu(anchor, items)
end

-- Save keeps the template you have loaded up to date; a new name only when there's none yet
-- (or when you pick "Save as new" from the template list)
local function saveOver(after)
    local list = picks()
    if #list == 0 then FDJ.Print(L.TAL_NOTHING) return end
    local tpl = plan.tpl
    if not tpl then return save(after) end
    Kit.Confirm(Addon.Tr("Overwrite \"%s\" with this plan?"):format(tpl.name), function()
        tpl.picks = list
        plan.dirty = nil
        FDJ:Emit("FDJ_TALENTS")
        paint()
        FDJ.Print(Addon.Tr("Saved %s."):format(tpl.name))
        if type(after) == "function" then after(tpl) end
    end)
end
function save(after, asNew)
    local list = picks()
    if #list == 0 then FDJ.Print(L.TAL_NOTHING) return end
    Kit.Prompt(L.TAL_PLAN_NAME, (not asNew and plan.tpl) and plan.tpl.name or "", function(name)
        name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
        for _, tpl in ipairs(Talents.List(data.class)) do
            if tpl.name == name then
                tpl.picks = list
                plan.tpl, plan.dirty = tpl, nil
                FDJ:Emit("FDJ_TALENTS")
                paint()
                if type(after) == "function" then after(tpl) end
                return
            end
        end
        plan.tpl, plan.dirty = Talents.Add(name, list, data.class), nil
        paint()
        if type(after) == "function" and plan.tpl then after(plan.tpl) end
    end)
end

local function classLabel(file, name)
    local cc = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(file)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[file])
    if not cc then return name end
    return ("|cff%02x%02x%02x%s|r"):format(cc.r * 255, cc.g * 255, cc.b * 255, name)
end
local function className(file)
    for _, c in ipairs(Talents.Classes()) do if c.file == file then return c.name end end
    return file
end

local function classMenu(anchor)
    local items = {}
    for _, c in ipairs(Talents.Classes()) do
        items[#items + 1] = { text = classLabel(c.file, c.name), checked = data and data.class == c.file, onClick = function() Panel.View(c.file) end }
    end
    Kit.Menu(anchor, items, 130, "dark")
end

local pickers = {}
local function makeClassPick(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(230, 28)
    b.cicon = b:CreateTexture(nil, "ARTWORK")
    b.cicon:SetSize(22, 22)
    b.iconEdge = b:CreateTexture(nil, "BORDER")
    b.iconEdge:SetPoint("TOPLEFT", b.cicon, "TOPLEFT", -1, 1)
    b.iconEdge:SetPoint("BOTTOMRIGHT", b.cicon, "BOTTOMRIGHT", 1, -1)
    b.iconEdge:SetColorTexture(0, 0, 0, 1)
    b.label = Kit.Text(b, "large", C.white, "LEFT")
    b.label:SetPoint("LEFT", b.cicon, "RIGHT", 7, 0)
    b.chev = Kit.Glyph(b, "fc:icon-chevron-down", 12, C.quest)
    b.chev:SetPoint("LEFT", b.label, "RIGHT", 8, 0)
    b.cap = Kit.Text(b, "small", C.quest, "LEFT")
    b.cap:SetPoint("LEFT", 2, 0)
    b.cap:SetText(L.TAL_CHANGE_CLASS)
    b.cicon:SetPoint("LEFT", b.cap, "RIGHT", 8, 0)
    function b:SetLabel(t) self.label:SetText(t) end
    b:SetScript("OnClick", function(self) classMenu(self) end)
    b:SetScript("OnEnter", function(self) self.label:SetAlpha(0.8) self.chev:SetAlpha(0.8) end)
    b:SetScript("OnLeave", function(self) self.label:SetAlpha(1) self.chev:SetAlpha(1) end)
    if #Talents.Classes() < 2 then b:Hide() b.never = true end
    pickers[#pickers + 1] = b
    return b
end
local function paintClassPick(b)
    if not (b and data) or b.never then return end
    b:SetLabel(classLabel(data.class, className(data.class)))
    local coords = type(CLASS_ICON_TCOORDS) == "table" and CLASS_ICON_TCOORDS[data.class]
    if type(coords) == "table" then
        b.cicon:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        b.cicon:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
    else
        b.cicon:SetTexture(134400)
        Addon.UIKit.Crop(b.cicon)
    end
end

local UI = Addon.UIKit
local autoTab
local function planName()
    return plan.tpl and plan.tpl.name or (plan.dirty and L.TAL_UNSAVED or (data.mine and L.TAL_MINE or L.TAL_BLANK))
end

local function currentTemplate()
    if not (data and data.mine and plan.tpl and not plan.dirty and plan.tpl.picks and #plan.tpl.picks > 0) then return end
    for _, tpl in ipairs(Talents.List()) do if tpl == plan.tpl then return tpl end end
end

-- This control belongs to the player, even while previewing a different build.
local function toggleAuto(anchor)
    if Talents.Following() then
        Talents.Follow(nil)
        return
    end
    local editing = (ov and ov:IsVisible()) or (win and win:IsVisible())
    local selected = editing and currentTemplate()
    if selected then Talents.Follow(selected) return end
    local items = { { title = true, text = "Auto-spend on level-up" } }
    for _, tpl in ipairs(Talents.List()) do
        if tpl.picks and #tpl.picks > 0 then
            items[#items + 1] = { text = tpl.name, onClick = function()
                for _, saved in ipairs(Talents.List()) do
                    if saved == tpl then
                        Talents.Follow(saved)
                        if Talents.Following() == saved and snapshot(plan)
                            and ((ov and ov:IsVisible()) or (win and win:IsVisible())) then load(saved) end
                        return
                    end
                end
            end }
        end
    end
    if #items > 1 then
        openPlanMenu(anchor, items)
    elseif not Panel.planner then
        Panel.TogglePlanner()
    elseif data and data.mine and #picks() > 0 then
        saveOver()
    end
end

local function makeAuto(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(226, 30)
    b.bg = Kit.Fill(b, C.field, 1)
    Kit.Edge(b, C.border)
    b.name = Kit.Text(b, 12, C.text, "LEFT")
    b.name:SetPoint("LEFT", 10, 0)
    b.state = Kit.Text(b, 12, C.white, "RIGHT")
    local function press()
        toggleAuto(b)
        b:Refresh()
    end
    b.switch = UI.Switch(b, press)
    b.switch:SetPoint("RIGHT", -10, 0)
    b.state:SetPoint("RIGHT", b.switch, "LEFT", -8, 0)
    function b:Fit(room)
        local space = self.switch:GetWidth() + UI.TextWidth("Off", 12) + 42
        local label = UI.PickFit(math.max(0, room - space), 12, "Auto-spend on level-up", "Auto-spend", "Auto")
        self.name:SetText(label)
        self:SetWidth(space + UI.TextWidth(label, 12))
    end
    function b:Refresh()
        local tpl = Talents.Following()
        self.switch:SetValue(tpl ~= nil)
        self.state:SetText(tpl and "On" or "Off")
        self.state:SetTone(tpl and C.accent or C.muted)
        Kit.Paint(self.bg, tpl and C.accent or C.field, tpl and 0.16 or 1)
        Kit.EdgeColor(self, tpl and C.accent or C.border, tpl and 0.8 or 1)
    end
    local function tip()
        local tpl = Talents.Following()
        GameTooltip:SetOwner(b, "ANCHOR_BOTTOM")
        GameTooltip:AddLine(Addon.TrText("Auto-spend on level-up"), 1, 1, 1)
        if tpl then GameTooltip:AddLine(Addon.TrText(tpl.name), 1, 0.82, 0, true) end
        GameTooltip:AddLine(Addon.TrText("Spends one point on level-up if you have no saved points."), 0.8, 0.82, 0.87, true)
        GameTooltip:Show()
    end
    local function leave() GameTooltip:Hide() end
    b:SetScript("OnClick", press)
    b:SetScript("OnEnter", tip)
    b:SetScript("OnLeave", leave)
    b.switch:HookScript("OnEnter", tip)
    b.switch:HookScript("OnLeave", leave)
    b:Fit(260)
    b:Refresh()
    return b
end

local function manualCount()
    local need, left = needed()
    if FDJ.Secret and FDJ.Secret(left) then left = 0 end
    return math.max(0, math.min(need, left or 0)), need
end

local function learnNow(self)
    if not (data and data.mine and self:IsVisible()) then return end
    local count = manualCount()
    if count == 0 then return end
    local list, cfg, owner = picks(), data.cfg, plan
    local function apply()
        if not (self:IsVisible() and data and data.mine and cfg == data.cfg and owner == plan) then return end
        if count ~= manualCount() then return end
        local current = picks()
        if #current ~= #list then return end
        for i, p in ipairs(list) do
            if p.id ~= current[i].id or p.rank ~= current[i].rank then return end
        end
        Talents.Apply({ name = planName(), picks = list, cfg = cfg }, count)
    end
    if count > 1 then
        Kit.Confirm(Addon.Tr("Spend %d talent points on this plan now?"):format(count), apply)
    else
        apply()
    end
end



local function makeBar(parent)
    local bar = CreateFrame("Frame", nil, parent)
    bar:SetHeight(38)
    Kit.Fill(bar, C.frame, 1)
    Kit.Edge(bar, C.borderDim)
    bar.pick = Kit.Button(bar, L.TAL_MINE, 196, 26, function(self) templateMenu(self) end, "dropdown")
    bar.pick:SetPoint("LEFT", 6, 0)
    bar.pick:HookScript("OnEnter", function(self)
        if not self.full then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.TrText(self.full), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    bar.pick:HookScript("OnLeave", function() GameTooltip:Hide() end)
    bar.save = Kit.Button(bar, L.TAL_PLAN_SAVE, 68, 26, function() saveOver() end, "square")
    bar.save:SetPoint("LEFT", bar.pick, "RIGHT", 6, 0)
    bar.export = Kit.Button(bar, L.TAL_EXPORT, 70, 26, function()
        local list = picks()
        if #list == 0 or not data then return end
        Kit.TextWindow(L.TAL_EXPORT, Talents.Export({ name = plan.tpl and plan.tpl.name or L.TAL_UNSAVED, class = data.class, picks = list }), nil, L.TAL_EXPORT_HINT)
    end, "square")
    bar.export:SetPoint("LEFT", bar.save, "RIGHT", 6, 0)
    bar.import = Kit.Button(bar, L.TAL_IMPORT, 70, 26, function()
        Kit.TextWindow(L.TAL_IMPORT, "", function(text)
            local tpl = Talents.Import(text)
            if tpl then Panel.Load(tpl) end
        end, L.TAL_IMPORT_HINT, L.TAL_IMPORT)
    end, "square")
    bar.import:SetPoint("LEFT", bar.export, "RIGHT", 6, 0)
    bar.clear = Kit.Button(bar, L.TAL_PLAN_CLEAR, 60, 26, function()
        plan.ranks, plan.dirty, plan.tpl, plan.order = {}, true, nil, {}
        paint()
    end, "square")
    bar.clear:SetPoint("LEFT", bar.import, "RIGHT", 6, 0)
    bar.apply = Kit.Button(bar, L.TAL_APPLY_NOW, 144, 26, learnNow, "primary")
    bar.apply:SetPoint("RIGHT", -6, 0)
    bar.points = Kit.Text(bar, "small", C.text, "LEFT")
    bar.points:SetPoint("LEFT", bar.clear, "RIGHT", 14, 0)
    bar.points:SetPoint("RIGHT", bar.apply, "LEFT", -8, 0)
    bar.points:SetWordWrap(false)
    bars[#bars + 1] = bar
    return bar
end

local treeIcons = {}
local TREE_ICONS = {
    WARRIOR = { "Ability_Rogue_Eviscerate", "Ability_Warrior_InnerRage", "Ability_Warrior_DefensiveStance" },
    PALADIN = { "Spell_Holy_HolyBolt", "Spell_Holy_DevotionAura", "Spell_Holy_AuraOfLight" },
    HUNTER = { "Ability_Hunter_BeastTaming", "Ability_Marksmanship", "Ability_Hunter_SwiftStrike" },
    ROGUE = { "Ability_Rogue_Eviscerate", "Ability_BackStab", "Ability_Stealth" },
    PRIEST = { "Spell_Holy_WordFortitude", "Spell_Holy_HolyBolt", "Spell_Shadow_ShadowWordPain" },
    SHAMAN = { "Spell_Nature_Lightning", "Spell_Nature_LightningShield", "Spell_Nature_MagicImmunity" },
    MAGE = { "Spell_Holy_MagicalSentry", "Spell_Fire_FireBolt02", "Spell_Frost_FrostBolt02" },
    WARLOCK = { "Spell_Shadow_DeathCoil", "Spell_Shadow_Metamorphosis", "Spell_Shadow_RainOfFire" },
    DRUID = { "Spell_Nature_StarFall", "Ability_Racial_BearForm", "Spell_Nature_HealingTouch" },
    DEATHKNIGHT = { "Spell_Deathknight_BloodPresence", "Spell_Deathknight_FrostPresence", "Spell_Deathknight_UnholyPresence" },
}
function treeIcon(t)
    local class = data and data.class or ""
    local key = class .. t
    if treeIcons[key] then return treeIcons[key] end
    local set = TREE_ICONS[class]
    if set and set[t] then
        treeIcons[key] = "Interface\\Icons\\" .. set[t]
        return treeIcons[key]
    end
    local icon
    if not icon then
        local m = FojjiCore and FojjiCore.SpecMarkers and FojjiCore.SpecMarkers[class] and FojjiCore.SpecMarkers[class][t]
        local best, weight
        for spell, w in pairs(m and m[3] or {}) do if not weight or w > weight then best, weight = spell, w end end
        icon = best and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(best)
    end
    if not icon and data then
        local deep
        for _, tal in pairs(data.trees[t].list) do if not deep or rowOf(tal) > rowOf(deep) then deep = tal end end
        icon = deep and deep.icon
    end
    treeIcons[key] = icon or 134400
    return treeIcons[key]
end

local function paintBar(bar)
    local tree, total = totals()
    local specText = ""
    local spec = FojjiCore and FojjiCore.SpecFromPoints and FojjiCore.SpecFromPoints(data.class, tree)
    if spec then
        local idx
        for t = 1, 3 do if tree[t] == spec.points then idx = idx or t end end
        specText = "   " .. (idx and ("|T" .. treeIcon(idx) .. ":16:16:0:0:64:64:5:59:5:59|t ") or "") .. FDJ.Paint("quest", spec.name)
    end
    local level = levelFor(total)
    if ov and bar == ov.bar then
        bar.points:SetText((specText:gsub("^%s+", "")))
        local have
        if data.mine then
            have = unspent() or 0
            for t2 = 1, 3 do have = have + (data.trees[t2].points or 0) end
        end
        ov.lvl:SetText(tostring(level))
        if have then
            ov.pts:SetText(FDJ.Paint(total > have and "bad" or "white", tostring(total)) .. FDJ.Paint("dim", " / ") .. have)
        else
            ov.pts:SetText(tostring(total))
        end
    else
        bar.points:SetText(FDJ.Paint("dim", L.TAL_LEVEL:format(level)) .. specText)
    end
    local cap = maxPoints()
    local countText = FDJ.Paint(total >= cap and "quest" or "accent", tostring(total)) .. " |cffd8d8d8/ " .. cap .. "|r"
    if win and bar == win.bar and win.count then win.count:SetText(countText) end
    if ov and bar == ov.bar then
        for t = 1, 3 do
            local tc = ov.trees and ov.trees[t]
            if tc then tc:SetText(FDJ.Paint(tree[t] > 0 and "accent" or "dim", tostring(tree[t]))) end
        end
        ov.count:SetText(countText)
    end
    for _, b in ipairs(pickers) do paintClassPick(b) end
    local width = bar:GetWidth() or 900
    local name = planName() .. (plan.dirty and plan.tpl and "  *" or "")
    local wanted = UI.TextWidth(name, 12) + 48
    local field = math.min(math.max(196, wanted), math.max(106, width - 484))
    bar.pick:SetWidth(field)
    bar.pick.full = wanted > field and name or nil
    bar.pick:SetLabel(bar.pick.full and "Plans" or name)
    if UI.TextWidth(bar.points:GetText() or "", 12) > width - field - 484 then bar.points:SetText("") end
    bar.apply:SetShown(data.mine)
    local can, need = manualCount()
    bar.apply:SetEnabled(can > 0)
    bar.apply:SetAlpha(can > 0 and 1 or 0.5)
    if need <= 0 then bar.apply:SetLabel(L.TAL_APPLY_NOW)
    elseif can == 0 then bar.apply:SetLabel("No unspent points")
    else bar.apply:SetLabel(Addon.Tr("Learn %d now"):format(can)) end
end

local outerWin, treeFrame

local function nodeButtons(tf)
    local map = {}
    if tf.EnumerateAllTalentButtons then
        local ok, f, t, k = pcall(tf.EnumerateAllTalentButtons, tf)
        if ok and type(f) == "function" then
            for a, b in f, t, k do
                local btn = type(a) == "table" and a.GetNodeID and a or b
                local okI, id = pcall(function() return btn:GetNodeID() end)
                if okI and id then map[id] = btn end
            end
        end
    end
    if not next(map) then
        local function walk(f, depth)
            if depth > 7 then return end
            for _, child in ipairs({ f:GetChildren() }) do
                local okI, id = pcall(function() return child.GetNodeID and child:GetNodeID() end)
                if okI and id then map[id] = child else walk(child, depth + 1) end
            end
        end
        walk(tf, 0)
    end
    return map
end

local function overlayOn() return ov and ov:IsShown() end
-- the plan being learned as you level, unless it's already complete
function Panel.ActivePlan()
    local tpl = Talents.Following and Talents.Following()
    if not tpl then return nil end
    local ok, left = pcall(function() return Talents.FollowLeft and (Talents.FollowLeft()) end)
    left = ok and left or nil
    if left == 0 then return nil end
    return tpl, left
end

local function buildOverlay()
    ov = CreateFrame("Frame", nil, UIParent)
    ov:SetFrameStrata("FULLSCREEN_DIALOG")
    ov:SetAllPoints(outerWin)
    ov.cells = {}
    ov.bar = makeBar(ov)
    ov.bar:SetPoint("BOTTOMLEFT", outerWin, "BOTTOMLEFT", 8, 6)
    ov.bar:SetPoint("BOTTOMRIGHT", outerWin, "BOTTOMRIGHT", -8, 6)
    ov.top = CreateFrame("Frame", nil, ov)
    ov.top:SetAllPoints(ov)
    ov.top:SetFrameLevel(ov:GetFrameLevel() + 30)
    ov.count = Kit.Text(ov.top, 30, C.text, "CENTER")
    Addon.UIKit.Type(ov.count, 30, Addon.UIKit.Style.artShadow, nil, "OUTLINE")
    ov.count:SetPoint("TOP", outerWin, "TOP", 0, -88)
    ov.count:Hide()
    -- which view this is: the planner and the templates look alike otherwise
    local mode = CreateFrame("Frame", nil, ov.top)
    mode:SetSize(196, 34)
    mode:SetPoint("TOP", outerWin, "TOP", 0, -83)
    Kit.Fill(mode, C.frame, 1)
    Kit.Edge(mode, C.borderDim)
    ov.mode = Kit.Text(mode, 15, C.white, "CENTER")
    ov.mode:SetPoint("CENTER")
    ov.stats = CreateFrame("Frame", nil, ov.top)
    ov.stats:SetSize(240, 44)
    ov.stats:SetPoint("TOPRIGHT", outerWin, "TOPRIGHT", -24, -80)
    local function stat(right)
        local cap = Kit.Text(ov.stats, "small", C.quest, "RIGHT")
        cap:SetPoint("TOPRIGHT", right, -4)
        local val = Kit.Text(ov.stats, 20, C.white, "RIGHT")
        Addon.UIKit.Type(val, 20, Addon.UIKit.Style.artShadow, nil, "")
        val:SetPoint("TOPRIGHT", cap, "BOTTOMRIGHT", 0, -2)
        return cap, val
    end
    ov.lvlCap, ov.lvl = stat(-8)
    ov.ptsCap, ov.pts = stat(-100)
    ov.lvlCap:SetText(L.TAL_NEEDS_LEVEL)
    ov.classPick = makeClassPick(ov.top)
    ov.classPick:SetPoint("TOPLEFT", outerWin, "TOPLEFT", 30, -90)

    ov.foreign = CreateFrame("Frame", nil, ov)
    ov.foreign:SetPoint("TOPLEFT", outerWin, "TOPLEFT", 8, -130)
    ov.foreign:SetPoint("BOTTOMRIGHT", ov.bar, "TOPRIGHT", 0, 4)
    ov.foreign:SetFrameLevel(ov:GetFrameLevel() + 5)
    ov.foreign:EnableMouse(true)
    Kit.Fill(ov.foreign, C.frame, 1)
    ov.foreign:Hide()
    ov:Hide()
end

local function showForeign()
    local f = ov.foreign
    f:Show()
    local fw, fh = f:GetWidth() or 0, f:GetHeight() or 0
    if fw < 300 then fw, fh = 1180, 540 end
    local w = math.floor(fw / 3)
    local tiers = math.max(1, data.tiers or 7)
    local cell = 40
    local top = 92
    local sx = math.min(60, math.floor((w - 60 - cell) / (COLS - 1)))
    local sy = math.min(60, math.floor((fh - top - 12 - cell) / math.max(1, tiers - 1)))
    buildTrees(f, w, 0, fh, { cell = cell, sx = math.max(cell + 6, sx), sy = math.max(cell + 6, sy), top = top, game = true })
    for _, cell in pairs(ov.cells) do cell:Hide() end
    for _, tc in pairs(ov.trees or {}) do tc:Hide() end
end
local function hideForeign()
    if ov and ov.foreign then ov.foreign:Hide() end
end

local heads = {}
local function headerText(name)
    if heads[name] ~= nil then return heads[name] or nil end
    local found
    local function look(f, depth)
        if found or depth > 6 then return end
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "FontString" and r:GetText() == name then found = r return end
        end
        for _, c in ipairs({ f:GetChildren() }) do look(c, depth + 1) end
    end
    pcall(look, treeFrame, 0)
    heads[name] = found or false
    return found
end

local function layoutOverlay()
    local map = nodeButtons(treeFrame)
    for _, cell in pairs(ov.cells) do cell:Hide() end
    ov.trees = ov.trees or {}
    for t = 1, 3 do
        local fs = data.trees[t] and headerText(data.trees[t].name)
        local tc = ov.trees[t]
        if fs and not tc then
            tc = Kit.Text(ov.top, 20, C.accent, "LEFT")
            Addon.UIKit.Type(tc, 20, Addon.UIKit.Style.artShadow, nil, "OUTLINE")
            ov.trees[t] = tc
        end
        if tc then
            tc:ClearAllPoints()
            if fs then tc:SetPoint("LEFT", fs, "RIGHT", 10, 0) end
            tc:SetShown(fs and true or false)
        end
    end
    local left, width = treeFrame:GetLeft(), treeFrame:GetWidth()
    if left and width and width > 0 then
        -- rows as drawn, counted across all three trees so an empty row in one tree still counts
        local ys, place, columns = {}, {}, {}
        local scale = treeFrame:GetEffectiveScale()
        for id, btn in pairs(map) do
            local x, y = btn:GetCenter()
            if x and y and data.byID[id] and btn:IsShown() then
                -- The game can scale talent buttons separately from their tree.
                local ratio = btn:GetEffectiveScale() / scale
                local tab = math.floor((x * ratio - left) / (width / 3)) + 1
                if tab >= 1 and tab <= 3 then
                    columns[tab] = true
                    place[id] = { tab = tab, y = math.floor(y * ratio / 4 + 0.5) }
                    ys[#ys + 1] = place[id].y
                end
            end
        end
        table.sort(ys, function(a, b) return a > b end)
        local tierOfY, tier, last = {}, 0, nil
        for _, y in ipairs(ys) do
            if not last or last - y > 3 then tier = tier + 1 end
            tierOfY[y], last = tier, y
        end
        -- A partially laid-out window cannot reliably identify the three trees.
        local complete = columns[1] and columns[2] and columns[3]
        for id, p in pairs(place) do
            local tal = data.byID[id]
            if complete and tal.tab ~= p.tab then
                data.trees[tal.tab].points = data.trees[tal.tab].points - tal.rank
                data.trees[p.tab].points = data.trees[p.tab].points + tal.rank
                data.trees[tal.tab].list[id] = nil
                data.trees[p.tab].list[id] = tal
                tal.tab = p.tab
            end
            tal.tier = complete and tierOfY[p.y] or tal.tier
            tal.row = tal.tier
        end
    end
    local n = 0
    for id, btn in pairs(map) do
        local tal = data.byID[id]
        if tal then
            local cell = ov.cells[id] or newNode(ov)
            ov.cells[id] = cell
            cell.tal = tal
            cell:ClearAllPoints()
            cell:SetAllPoints(btn)
            local gameIcon = btn.Icon or btn.icon
            local tex = gameIcon and gameIcon.GetTexture and gameIcon:GetTexture()
            cell.icon:SetTexture(tex or tal.icon or 134400)
            cell.back:Show()
            cell:Show()
            n = n + 1
        end
    end
    return n
end

function paint()
    if not data then return end
    warm()
    measure()
    if overlayOn() then
        for _, cell in pairs(ov.cells) do if cell:IsShown() then paintNode(cell) end end
        paintBar(ov.bar)
    end
    local function paintTrees(host)
        local tree = totals()
        for t = 1, 3 do
            local tr = host.trees and host.trees[t]
            if tr then
                tr.points:SetText(FDJ.Paint(tree[t] > 0 and "accent" or "dim", tostring(tree[t])))
                for _, b in pairs(tr.byID or {}) do paintNode(b) end
                for _, l in ipairs(tr.lines) do
                    if l:IsShown() then
                        local lit = prereqMet(l.to)
                        local c = lit and C.quest or C.borderDim
                        l:SetColorTexture(c[1], c[2], c[3], lit and 0.9 or 0.7)
                    end
                end
            end
        end
    end
    if overlayOn() and ov.foreign and ov.foreign:IsShown() then paintTrees(ov.foreign) end
    if win and win:IsShown() then
        paintTrees(win)
        paintBar(win.bar)
    end
    if entry then
        entry.active = (overlayOn() and not Panel.planner) or nil
        if Kit.ButtonPaint then Kit.ButtonPaint(entry) end
    end
    if ov and ov.mode then ov.mode:SetText(Panel.planner and "Planner" or "Templates") end
    if win and win.title and win:IsShown() then win.title:SetText(L.TAL_SECTION .. (Panel.planner and "  ·  Planner" or "  ·  Templates")) end
    if Panel.PaintPlannerLabel then Panel.PaintPlannerLabel() end
    if Panel.PaintLevels then Panel.PaintLevels() end
    remember()
end

function Panel.Load(tpl)
    if tpl and data and tpl.class and tpl.class ~= data.class then Panel.View(tpl.class, tpl) return end
    load(tpl)
end

local function build()
    win = Kit.Window("FojjiCoreTalentPlanner", L.TAL_SECTION, WIN_W, 600)
    win:SetFrameStrata("FULLSCREEN_DIALOG")
    win:SetClampedToScreen(true)
    if Kit.Minimizable then Kit.Minimizable(win, L.TAL_SECTION) end
    local logo = win.head:CreateTexture(nil, "ARTWORK")
    logo:SetSize(18, 18)
    logo:SetPoint("LEFT", 12, 0)
    Kit.Logo(logo)
    win.title:ClearAllPoints()
    win.title:SetPoint("LEFT", logo, "RIGHT", 8, 0)
    win.count = Kit.Text(win, 30, C.text, "CENTER")
    Addon.UIKit.Type(win.count, 30, Addon.UIKit.Style.artShadow, nil, "OUTLINE")
    win.count:SetPoint("TOP", 0, -46)
    win.classPick = makeClassPick(win)
    win.classPick:SetPoint("TOPLEFT", PAD, -52)
    win.auto = makeAuto(win)
    win.auto:SetPoint("TOPRIGHT", -PAD, -51)
    win.bar = makeBar(win)
    win.bar:SetPoint("BOTTOMLEFT", PAD - 6, 10)
    win.bar:SetPoint("BOTTOMRIGHT", -(PAD - 6), 10)
    win:SetScript("OnShow", function()
        data = Talents.Read(view)
        if not data then win:Hide() FDJ.Print(L.TAL_NO_API) return end
        buildTrees()
        usePlan()
    end)
    win:SetScript("OnHide", function()
        GameTooltip:Hide()
        paint()
        local l, t = win:GetLeft(), win:GetTop()
        if l and t and FDJ.db then FDJ.db.talentWinPos = { l, t } end
    end)
    table.insert(UISpecialFrames, "FojjiCoreTalentPlanner")
end

local function openWindow(over)
    if not win then build() end
    win:ClearAllPoints()
    local pos = FDJ.db and FDJ.db.talentWinPos
    if pos then win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    elseif over and over:IsVisible() then win:SetPoint("CENTER", over, "CENTER", 0, 0)
    else win:SetPoint("CENTER") end
    win:Show()
end

local unspentBox
local function findUnspent()
    if unspentBox ~= nil then return unspentBox or nil end
    local words = { ["Unspent Talents"] = true }
    for _, k in ipairs({ "TALENT_POINTS_UNSPENT", "UNSPENT_TALENT_POINTS", "TALENTS_UNSPENT" }) do
        if type(_G[k]) == "string" then words[_G[k]:gsub("%%.", ""):gsub(":%s*$", ""):gsub("^%s+", ""):gsub("%s+$", "")] = true end
    end
    local found
    local function look(f, depth)
        if found or depth > 8 or not f.GetRegions then return end
        for _, r in ipairs({ f:GetRegions() }) do
            if r.GetObjectType and r:GetObjectType() == "FontString" then
                local t = r:GetText()
                if type(t) == "string" and words[(t:gsub("^%s+", ""):gsub("%s+$", ""))] then found = f return end
            end
        end
        for _, c in ipairs({ f:GetChildren() }) do look(c, depth + 1) end
    end
    if outerWin then pcall(look, outerWin, 0) end
    if found and (found:GetWidth() or 999) > 400 then found = nil end
    unspentBox = found or false
    return found
end
local function showUnspent(on)
    local box = findUnspent()
    if box then box:SetAlpha(on and 1 or 0) end
end

function Panel.Exit()
    if ov then ov:Hide() end
    showUnspent(true)
    GameTooltip:Hide()
    if entry then
        entry.active = nil
        if Kit.ButtonPaint then Kit.ButtonPaint(entry) end
    end
end

local function enter()
    view = nil
    if win and win:IsShown() then win:Hide() end
    data = Talents.Read()
    if not data then FDJ.Print(L.TAL_NO_API) return end
    if not ov then buildOverlay() end
    hideForeign()
    if layoutOverlay() == 0 then
        openWindow(outerWin)
        return
    end
    ov:Show()
    showUnspent(false)
    usePlan()
    -- back to the class you were last looking at
    local last = FDJ.char and FDJ.char.talentView
    if last and last ~= Talents.MyClass() and Panel.View then Panel.View(last) end
end

function Panel.View(class, tpl)
    local want = class ~= Talents.MyClass() and class or nil
    if outerWin and outerWin:IsVisible() and not (win and win:IsShown()) then
        if not overlayOn() then enter() end
        if overlayOn() then
            view = want
            data = Talents.Read(view)
            if not data then return end
            if view then showForeign() else hideForeign() layoutOverlay() end
            usePlan()
            if tpl and data.class == tpl.class then load(tpl) end
            return
        end
    end
    view = want
    if not view and outerWin and outerWin:IsVisible() and not (win and win:IsShown() and not overlayOn()) then
        enter()
        if tpl and data then load(tpl) end
        return
    end
    if overlayOn() then Panel.Exit() end
    if win and win:IsShown() then
        data = Talents.Read(view)
        if not data then
            FDJ.Print(Addon.Tr("Can't read the %s talents right now (/fc talents debug %s shows why)."):format(tostring(class), tostring(class)))
            data = Talents.Read()
            view = nil
            return
        end
        buildTrees()
        usePlan()
    else
        openWindow(outerWin)
    end
    if tpl and data and data.class == tpl.class then load(tpl) end
end

local function toggle()
    -- from the planner, Templates switches over rather than closing
    if Panel.planner and Panel.LeavePlanner then
        Panel.LeavePlanner()
        return
    end
    if outerWin and outerWin:IsVisible() then
        if overlayOn() then Panel.Exit() else enter() end
    else
        if win and win:IsShown() then win:Hide() else openWindow(nil) end
    end
end

function Panel.On() return not (FDJ.opt and FDJ.opt.talentTemplates == false) end
function Panel.Apply()
    if not Panel.On() then Panel.Exit() end
    if Panel.Place then Panel.Place() end
end

function Panel.Toggle()
    local ok, err = pcall(toggle)
    if not ok then FDJ.Print("Talent templates: " .. tostring(err)) end
end

local function refresh()
    if not (overlayOn() or (win and win:IsShown())) then return end
    data = Talents.Read(view)
    if not data then return end
    if overlayOn() and not view then layoutOverlay() end
    if snapshot(plan) then load(nil) else paint() end
end
local function later()
    if overlayOn() or (win and win:IsShown()) then FDJ.Debounce("talentpanel", 0.2, refresh) end
end
FDJ:On("TRAIT_CONFIG_UPDATED", later)
FDJ:On("CHARACTER_POINTS_CHANGED", later)
FDJ:On("FDJ_TALENTS", refresh)

local function talentWindow()
    local ps = _G.PlayerSpellsFrame
    if ps then return ps, ps.TalentsFrame end
    local ct = _G.ClassTalentFrame
    if ct then return ct, ct.TalentsTab end
end

local function findByText(root, words)
    local found
    local function clean(t) return (t:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", "")) end
    local function look(f, depth)
        if found or depth > 8 then return end
        if f.GetRegions then
            for _, r in ipairs({ f:GetRegions() }) do
                if r.GetObjectType and r:GetObjectType() == "FontString" then
                    local t = r:GetText()
                    if type(t) == "string" and words[clean(t)] then found = f return end
                end
            end
        end
        for _, child in ipairs({ f:GetChildren() }) do look(child, depth + 1) end
    end
    look(root, 0)
    return found
end
function Panel.SecondaryTab(root)
    return findByText(root, { [_G.TALENT_SPEC_SECONDARY or "Secondary"] = true, Secondary = true })
end
local function primaryTab(root)
    return findByText(root, { [_G.TALENT_SPEC_PRIMARY or "Primary"] = true, Primary = true })
end

-- Snap the artwork independently of the Blizzard tabs the buttons follow.
local function layoutTab(b)
    local ui = Addon.UIKit
    local u, left, top = ui.PixelUnit(b), b:GetLeft(), b:GetTop()
    if not left or not top then return end
    local width, height = ui.Round(b:GetWidth(), u), ui.Round(b:GetHeight(), u)
    b.bg:SetPoint("TOPLEFT", b, "TOPLEFT", ui.Round(left, u) - left, ui.Round(top, u) - top)
    b.bg:SetSize(width, height)
    if not b.cap then return end

    local size = math.floor(height / u + 0.5)
    if size < 8 then return end
    local stroke = math.max(1, math.floor(size / 8 + 0.5))
    local gap = math.max(1, math.floor(size / 10 + 0.5))
    local w, h = math.floor(size * 0.48 + 0.5), math.floor(size * 0.56 + 0.5)
    local x, y = math.floor((size - w) / 2 + 1), math.floor((size - h) / 2 + 0.5)
    b.cap:SetPoint("TOPLEFT", b.bg, "TOPLEFT", x * u, -y * u)
    b.cap:SetSize(w * u, stroke * u)
    b.arm:SetPoint("TOPLEFT", b.cap, "BOTTOMLEFT", 0, -gap * u)
    b.arm:SetSize((w - gap) * u, stroke * u)
    b.stem:SetSize(stroke * u, (h - gap - 2 * stroke) * u)
end

local function talentTab(label, width, onClick)
    local b = Kit.Button(UIParent, label, width, 28, onClick, "square")
    b.bg:ClearAllPoints()
    -- The side edges already span the gap between these two strokes.
    b.edges[1]:SetPoint("TOPLEFT", b.bg, "TOPLEFT")
    b.edges[1]:SetPoint("TOPRIGHT", b.bg, "TOPRIGHT")
    b.edges[2]:SetPoint("BOTTOMLEFT", b.bg, "BOTTOMLEFT")
    b.edges[2]:SetPoint("BOTTOMRIGHT", b.bg, "BOTTOMRIGHT")
    b:HookScript("OnShow", layoutTab)
    Addon.UIKit.ScaleLayout(b, layoutTab)
    return b
end

local function attach()
    local outer, tf = talentWindow()
    if not outer or entry then return end
    outerWin, treeFrame = outer, tf or outer
    entry = talentTab(L.TAL_TAB, 150, function() Panel.Toggle() end)
    entry:SetParent(outer)
    entry:Hide()
    local badge = talentTab("", 28, function() Panel.Toggle() end)
    badge:SetParent(outer)
    badge:Hide()
    entry.badge = badge
    entry:HookScript("OnShow", function() badge:Show() end)
    entry:HookScript("OnHide", function() badge:Hide() end)
    -- At tab size only the two parts of the F fit cleanly inside the square.
    badge.cap = badge:CreateTexture(nil, "OVERLAY")
    badge.arm = badge:CreateTexture(nil, "OVERLAY")
    badge.stem = badge:CreateTexture(nil, "OVERLAY")
    Kit.Paint(badge.cap, C.accent)
    Kit.Paint(badge.arm, C.white)
    Kit.Paint(badge.stem, C.white)
    badge.stem:SetPoint("TOPLEFT", badge.arm, "BOTTOMLEFT")
    local hooked = {}
    local secTab, primTab, pending, tabTries
    local function place()
        pending = nil
        local over = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG" }
        entry:SetFrameStrata(over[outer:GetFrameStrata()] or "DIALOG")
        entry:ClearAllPoints()
        -- looking for the tabs walks the whole talent window, so give up after a few tries
        tabTries = (tabTries or 0) + 1
        if tabTries <= 4 then
            if not (secTab and secTab:GetWidth() > 20) then secTab = Panel.SecondaryTab(outer) end
            if not primTab then primTab = primaryTab(outer) end
        end
        local tab = secTab
        badge:SetFrameStrata(entry:GetFrameStrata())
        badge:ClearAllPoints()
        if tab and tab:GetWidth() > 20 then
            entry:SetSize(tab:GetWidth(), tab:GetHeight())
            badge:SetSize(tab:GetHeight(), tab:GetHeight())
            badge:SetPoint("LEFT", tab, "RIGHT", 2, 0)
            entry:SetPoint("LEFT", badge, "RIGHT", 2, 0)
        elseif tf and tf.SearchBox then
            entry:SetSize(150, 24)
            badge:SetSize(24, 24)
            entry:SetPoint("RIGHT", tf.SearchBox, "LEFT", -354, 0)
            badge:SetPoint("RIGHT", entry, "LEFT", -2, 0)
        else
            entry:SetSize(150, 24)
            badge:SetSize(24, 24)
            entry:SetPoint("TOPRIGHT", outer, "TOPRIGHT", -572, -34)
            badge:SetPoint("RIGHT", entry, "LEFT", -2, 0)
        end
        if entry:IsShown() then layoutTab(badge) layoutTab(entry) end
        local onTalents = (tf and tf ~= outer) and tf:IsVisible() or (not tf and outer:IsVisible())
        entry:SetShown(onTalents and Panel.On() and Talents.Available() and true or false)
        for _, t in ipairs({ tab, primTab }) do
            if t and not hooked[t] and t.HookScript then
                hooked[t] = true
                t:HookScript("OnMouseUp", function() Panel.Exit() end)
                if t:HasScript("OnClick") then t:HookScript("OnClick", function() Panel.Exit() end) end
            end
        end
    end
    place()
    Panel.Place = place
    outer:HookScript("OnSizeChanged", function()
        if Panel.PlacePlanner and entry:IsVisible() then Panel.PlacePlanner() end
    end)
    local function soon() if not pending then pending = true C_Timer.After(0, place) end end
    outer:HookScript("OnShow", soon)
    if tf and tf ~= outer then
        tf:HookScript("OnShow", soon)
        tf:HookScript("OnHide", function()
            entry:Hide()
            Panel.Exit()
        end)
    end
    outer:HookScript("OnHide", function()
        entry:Hide()
        Panel.Exit()
        if win and win:IsShown() then win:Hide() end
    end)
end

FDJ:On("ADDON_LOADED", function(name)
    if name == "Blizzard_PlayerSpells" or name == "Blizzard_ClassTalentUI" then C_Timer.After(0, attach) end
end)
FDJ:On("PLAYER_LOGIN", function() C_Timer.After(1, attach) end)

local keyPending
local function talentKey()
    if keyPending or not Panel.On() or (UnitLevel("player") or 0) >= 10 then return end
    keyPending = true
    C_Timer.After(0, function()
        keyPending = nil
        if outerWin and outerWin:IsVisible() then return end
        Panel.Toggle()
    end)
end
FDJ:On("PLAYER_LOGIN", function()
    local util = _G.PlayerSpellsUtil
    if util then
        for _, fn in ipairs({ "ToggleClassTalentOrSpecFrame", "ToggleClassTalentFrame" }) do
            if type(util[fn]) == "function" then hooksecurefunc(util, fn, talentKey) end
        end
    end
    if type(_G.ToggleTalentFrame) == "function" then hooksecurefunc("ToggleTalentFrame", talentKey) end
end)

function Panel.Debug(class)
    if class then Talents.DebugNodes(class) return end
    local outer, tf = talentWindow()
    local function nm(f) return type(f) == "table" and f.GetName and (f:GetName() or "yes") or tostring(f) end
    FDJ.Print("window: " .. nm(outer) .. ", tree frame: " .. nm(tf) .. ", api: " .. tostring(Talents.Available()))
    local tab = outer and type(outer) == "table" and Panel.SecondaryTab(outer)
    FDJ.Print("secondary tab: " .. (tab and ((tab:GetName() or tab:GetObjectType()) .. " " .. math.floor(tab:GetWidth()) .. "x" .. math.floor(tab:GetHeight())) or "not found")
        .. ", entry: " .. tostring(entry and entry:IsShown()))
    local d = Talents.Read()
    if d then
        local n, b = 0, 0
        for _ in pairs(d.byID) do n = n + 1 end
        if type(tf) == "table" and tf.GetChildren then for _ in pairs(nodeButtons(tf)) do b = b + 1 end end
        FDJ.Print(("talents: %d, game buttons: %d, rows: %d, trees: %s / %s / %s"):format(n, b, d.tiers or 0, d.trees[1].name, d.trees[2].name, d.trees[3].name))
        if data then
            local deep, count = { 0, 0, 0 }, { 0, 0, 0 }
            for _, tal in pairs(data.byID) do
                deep[tal.tab] = math.max(deep[tal.tab], tal.tier or 0)
                count[tal.tab] = count[tal.tab] + 1
            end
            FDJ.Print(("in use: rows %d / %d / %d, talents %d / %d / %d"):format(deep[1], deep[2], deep[3], count[1], count[2], count[3]))
        end
        if ov and ov.count then
            local l, b, w, h = ov.count:GetRect()
            local ol, ob, ow, oh = outerWin:GetRect()
            FDJ.Print(("count: shown %s, text %s, at %s,%s %sx%s; window %s,%s %sx%s; overlay %s"):format(tostring(ov.count:IsVisible()), tostring(ov.count:GetText()),
                tostring(l and math.floor(l)), tostring(b and math.floor(b)), tostring(w and math.floor(w)), tostring(h and math.floor(h)),
                tostring(ol and math.floor(ol)), tostring(ob and math.floor(ob)), tostring(ow and math.floor(ow)), tostring(oh and math.floor(oh)), tostring(ov:IsShown())))
        end
    end
end

local lv, plannerEntry
local function levelHost()
    if win and win:IsShown() then return win end
    return outerWin
end

local function buildLevels()
    lv = CreateFrame("Frame", "FojjiCoreTalentLevels", UIParent)
    lv:SetWidth(296)
    lv:SetFrameStrata("FULLSCREEN_DIALOG")
    lv:SetToplevel(true)
    lv:EnableMouse(true)
    Kit.Fill(lv, C.frame, 1)
    Kit.Edge(lv, C.border)
    lv.header = CreateFrame("Frame", nil, lv)
    lv.header:SetPoint("TOPLEFT", 1, -1)
    lv.header:SetPoint("TOPRIGHT", -1, -1)
    Kit.Fill(lv.header, C.field, 0.85)
    lv.title = Kit.Text(lv.header, 11, C.accent, "LEFT")
    lv.title:SetPoint("TOPLEFT", 13, -12)
    lv.title:SetText("LEVEL PLAN")
    lv.progress = Kit.Text(lv.header, 11, C.muted, "RIGHT")
    lv.progress:SetPoint("TOPRIGHT", -13, -12)
    lv.plan = Kit.Text(lv.header, 16, C.white, "LEFT")
    lv.plan:SetPoint("TOPLEFT", 13, -32)
    lv.plan:SetWordWrap(true)
    lv.note = Kit.Text(lv.header, 12, C.muted, "LEFT")
    lv.note:SetPoint("TOPLEFT", lv.plan, "BOTTOMLEFT", 0, -7)
    lv.note:SetWordWrap(true)
    lv.track = Kit.Line(lv.header, "BOTTOM", C.border, 0.9, 0, 2)
    lv.fill = lv.header:CreateTexture(nil, "ARTWORK")
    lv.fill:SetPoint("TOPLEFT", lv.track, "TOPLEFT")
    lv.fill:SetPoint("BOTTOMLEFT", lv.track, "BOTTOMLEFT")
    Kit.Paint(lv.fill, C.accent)
    lv.scroll = Kit.Scroller(lv)
    lv.scroll:SetPoint("TOPLEFT", lv.header, "BOTTOMLEFT", 6, -7)
    lv.scroll:SetPoint("BOTTOMRIGHT", -8, 10)
    lv.rows = {}
    lv:Hide()
end

local function levelRow(i)
    local r = lv.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, lv.scroll.content)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.hl = Kit.Fill(r, C.white, 0)
    r.focus = Kit.Fill(r, C.accent, 0.14, "BACKGROUND", -1)
    r.edge = Kit.Line(r, "LEFT", C.accent, 1, 0, 2)
    r.lvl = Kit.Text(r, 11, C.muted, "LEFT")
    r.lvl:SetPoint("LEFT", 9, 0)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 52, 0)
    Addon.UIKit.Crop(r.icon)
    r.name = Kit.Text(r, 12, C.text, "LEFT")
    r.name:SetWordWrap(true)
    r.done = Kit.Glyph(r, "fc:icon-check", 14, C.good, "OVERLAY")
    r.done:SetPoint("RIGHT", -10, 0)
    r.badge = Kit.Text(r, 10, C.accent, "RIGHT")
    r.badge:SetPoint("RIGHT", -10, 0)
    r.badge:SetText("NEXT")
    r.rank = Kit.Text(r, 11, C.muted, "LEFT")
    r.rank:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.05)
        if not self.learned then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Addon.TrText(self.name:GetText() or ""), 1, 1, 1)
        GameTooltip:AddLine(L.TAL_ALREADY, 0.3, 0.9, 0.3)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self) self.hl:SetColorTexture(1, 1, 1, 0) GameTooltip:Hide() end)
    r:SetScript("OnClick", function(self, button)
        if button == "RightButton" and self.id then Panel.Click(self.id, true) return end
        local tal = self.id and data and data.byID[self.id]
        if tal and tal.spell and Addon.IsLinkClick and Addon.IsLinkClick(button) then
            local link = C_Spell and C_Spell.GetSpellLink and C_Spell.GetSpellLink(tal.spell) or (GetSpellLink and GetSpellLink(tal.spell))
            if Addon.InsertLink then Addon.InsertLink(link) end
        end
    end)
    lv.rows[i] = r
    return r
end

function Panel.PaintLevels()
    if not (lv and lv:IsShown() and data) then return end
    local order = orderOf()
    local groups, have = {}, {}
    local learnt, upcoming = 0, nil
    for i, id in ipairs(order) do
        have[id] = (have[id] or 0) + 1
        local last = groups[#groups]
        if last and last.id == id then
            last.to, last.rankTo = i, have[id]
        else
            groups[#groups + 1] = { id = id, from = i, to = i, rankTo = have[id] }
        end
        if data.mine then
            if (data.byID[id].rank or 0) >= have[id] then
                learnt = learnt + 1
            elseif not upcoming then
                upcoming = groups[#groups]
                upcoming.rank = have[id]
            end
        end
    end
    local following = Talents.Following()
    local same = following and following == plan.tpl and not plan.dirty
    local width = lv:GetWidth() - 28
    lv.plan:SetWidth(width)
    lv.note:SetWidth(width)
    lv.plan:SetText(planName() .. (plan.tpl and plan.dirty and "  *" or ""))
    lv.progress:SetText(data.mine and Addon.Tr("%d / %d learnt"):format(learnt, #order) or (#order .. " points"))
    local note = "Auto-spend off"
    if following then
        note = same and "Auto-spend on level-up" or (Addon.Tr("Auto-spend on") .. "  ·  " .. following.name)
        if plan.dirty and following == plan.tpl then note = Addon.TrText(note) .. " " .. Addon.Tr("(saved)") end
    elseif not data.mine then
        note = "Class preview"
    elseif #order == 0 then
        note = "No talents planned"
    elseif not plan.tpl then
        note = "Save a plan to enable auto-spend"
    end
    lv.note:SetTone(following and C.accent or C.muted)
    lv.note:SetText(note)
    lv.header:SetHeight(54 + math.ceil(lv.plan:GetStringHeight()) + math.ceil(lv.note:GetStringHeight()))
    lv.fill:SetShown(learnt > 0)
    lv.fill:SetWidth(math.max(1, math.floor((lv:GetWidth() - 2) * learnt / math.max(1, #order))))
    local y, focus = 0, nil
    for i, g in ipairs(groups) do
        local r = levelRow(i)
        local tal = data.byID[g.id]
        local nextUp = g == upcoming
        local learned = data.mine and (tal.rank or 0) >= g.rankTo
        r.id, r.learned = g.id, learned
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 0, -y)
        r:SetPoint("RIGHT", lv.scroll.content, "RIGHT")
        local a, b = levelFor(g.from), levelFor(g.to)
        r.lvl:SetText(a == b and tostring(a) or (a .. "-" .. b))
        r.icon:SetTexture(tal.icon or 134400)
        r.icon:SetDesaturated(learned and true or false)
        r.icon:SetAlpha(learned and 0.78 or 1)
        r.done:SetShown(learned and true or false)
        r.focus:SetShown(nextUp)
        r.edge:SetShown(nextUp)
        r.badge:SetShown(nextUp)
        r.rank:SetShown(nextUp)
        r.lvl:SetTone(nextUp and C.accent or C.muted)
        r.name:SetTone(nextUp and C.white or learned and C.muted or C.text)
        r.name:ClearAllPoints()
        r.name:SetWidth(width - (nextUp and 130 or 119))
        r.name:SetText(tal.name or "?")
        if nextUp then
            focus = y
            r.name:SetPoint("TOPLEFT", 79, -7)
            r.rank:SetText("Rank " .. g.rank)
        else
            r.name:SetPoint("LEFT", 79, 0)
        end
        local h = math.max(28, math.ceil(r.name:GetStringHeight()) + (nextUp and 30 or 10))
        r:SetHeight(h)
        r:Show()
        y = y + h
    end
    for i = #groups + 1, #lv.rows do lv.rows[i]:Hide() end
    lv.scroll:SetContentHeight(math.max(10, y))
    if lv.lastPlan ~= plan then
        lv.lastPlan = plan
        local limit = math.max(0, y - lv.scroll:GetHeight())
        lv.scroll:SetVerticalScroll(math.min(limit, math.max(0, (focus or 0) - 80)))
    end
    if plannerEntry then
        plannerEntry.active = true
        if Kit.ButtonPaint then Kit.ButtonPaint(plannerEntry) end
    end
end



local function showLevels(on)
    if on then
        if not lv then buildLevels() end
        local host = levelHost()
        if not host then return end
        lv:SetParent(host)
        lv:SetFrameStrata("FULLSCREEN_DIALOG")
        lv:SetFrameLevel((ov and ov:GetFrameLevel() or host:GetFrameLevel()) + 40)
        lv:ClearAllPoints()
        -- beside the talents, on whichever side has room
        local right = host:GetRight()
        local screen = UIParent:GetRight() or GetScreenWidth()
        local k = (host:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
        if right and screen and right * k + (lv:GetWidth() + 4) > screen then
            lv:SetPoint("TOPRIGHT", host, "TOPLEFT", -4, 0)
            lv:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", -4, 0)
        else
            lv:SetPoint("TOPLEFT", host, "TOPRIGHT", 4, 0)
            lv:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 4, 0)
        end
        lv.lastPlan = nil
        lv:Show()
        Panel.PaintLevels()
    elseif lv then
        lv:Hide()
    end
    if plannerEntry then
        plannerEntry.active = on or nil
        if Kit.ButtonPaint then Kit.ButtonPaint(plannerEntry) end
    end
end

function Panel.LeavePlanner()
    Panel.planner = nil
    showLevels(false)
    paint()
end

function Panel.TogglePlanner()
    if Panel.planner then
        Panel.planner = nil
        showLevels(false)
        Panel.Exit()
        return
    end
    Panel.planner = true
    if outerWin and outerWin:IsVisible() then
        if not overlayOn() then enter() end
    elseif not (win and win:IsShown()) then
        openWindow(nil)
    end
    local active = data and data.mine and Talents.Following()
    if active and not plan.dirty and plan.tpl ~= active then load(active) end
    showLevels(true)
    paint()
end

if Addon.Keybinds then
    Addon.Keybinds.Register({ id = "planner", label = "Talent planner", group = "Tools", groupOrder = 2, order = 10,
        run = function() Panel.TogglePlanner() end })
    Addon.Keybinds.Register({ id = "spellranks", label = "Spells & Talents", group = "Windows", groupOrder = 1, order = 40,
        run = function() if FojjiCore and FojjiCore.TogglePage then FojjiCore:TogglePage("spellranks") end end })
end

local baseExit = Panel.Exit
function Panel.Exit()
    baseExit()
    if Panel.planner then Panel.planner = nil showLevels(false) end
end

-- Keep the switch visible on both the game talents and the planner.
function Panel.PaintPlannerLabel()
    if autoTab and autoTab:IsVisible() then autoTab:Refresh() end
    if win and win.auto and win:IsVisible() then win.auto:Refresh() end
end
FDJ:On("FDJ_TALENTS", Panel.PaintPlannerLabel)
FDJ:On("ACTIVE_TALENT_GROUP_CHANGED", Panel.PaintPlannerLabel)

local function placePlanner()
    if not entry then return end
    if not plannerEntry then
        plannerEntry = talentTab("Planner", 110, function() Panel.TogglePlanner() end)
        autoTab = makeAuto(entry:GetParent())
        entry:HookScript("OnHide", function() plannerEntry:Hide() autoTab:Hide() end)
    end
    plannerEntry:SetParent(entry:GetParent())
    plannerEntry:SetFrameStrata(entry:GetFrameStrata())
    plannerEntry:SetHeight(entry:GetHeight())
    plannerEntry:ClearAllPoints()
    plannerEntry:SetPoint("LEFT", entry, "RIGHT", 2, 0)
    plannerEntry:SetShown(entry:IsShown())
    if plannerEntry:IsShown() then layoutTab(plannerEntry) end
    autoTab:SetFrameStrata(entry:GetFrameStrata())
    autoTab:SetHeight(entry:GetHeight())
    autoTab:ClearAllPoints()
    autoTab:SetPoint("LEFT", plannerEntry, "RIGHT", 8, 0)
    local search = treeFrame and treeFrame.SearchBox
    local edge = search and search:GetLeft()
    if not edge and outerWin:GetRight() then edge = outerWin:GetRight() - 220 end
    local right = plannerEntry:GetRight()
    autoTab:Fit(right and edge and edge - right - 16 or 220)
    autoTab:SetShown(entry:IsShown())
    Panel.PaintPlannerLabel()
end
Panel.PlacePlanner = placePlanner
local basePlace
FDJ:On("PLAYER_LOGIN", function()
    C_Timer.After(1.5, function()
        if Panel.Place and not basePlace then
            basePlace = Panel.Place
            Panel.Place = function() basePlace() placePlanner() end
        end
        if entry and not entry.fcPlannerHooked then
            entry.fcPlannerHooked = true
            placePlanner()
            entry:HookScript("OnShow", placePlanner)
        end
    end)
end)
FDJ:On("ADDON_LOADED", function(name)
    if name == "Blizzard_PlayerSpells" or name == "Blizzard_ClassTalentUI" then
        C_Timer.After(0.2, function()
            if entry and not entry.fcPlannerHooked then
                entry.fcPlannerHooked = true
                placePlanner()
                entry:HookScript("OnShow", placePlanner)
            end
        end)
    end
end)
