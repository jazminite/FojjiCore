local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ) then return end
local FDJ = Addon.DJ
local Kit, C = FDJ.Kit, FDJ.Colors
local RGB = Kit.RGB

-- The Tier 0.5 page: the four parts of the chain step by step, what each step needs against what's in
-- your bags and bank, the shopping list, and where each class's Dungeon Set 1 drops.
local T = {}
FDJ.T05 = T
local D = FDJ.Tier05

local CLASS_BIT = { WARRIOR = 1, PALADIN = 2, HUNTER = 4, ROGUE = 8, PRIEST = 16, SHAMAN = 64, MAGE = 128, WARLOCK = 256, DRUID = 1024 }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
-- PAD: the room inside a card; TILE: an item icon; RAIL: the timeline's rail, step cards start past it
local PAD, TILE, RAIL, HERO, GAP = 14, 30, 36, 34, 8
local COIN = "Interface\\Icons\\INV_Misc_Coin_01"
local TICK = "Interface\\RaidFrame\\ReadyCheck-Ready"

---------------------------------------------------------------- data

local state = { class = nil, side = nil, view = nil }
local function myClass() local _, c = UnitClass("player") return c end
function T.Class() return state.class or myClass() end
function T.Side() return state.side or FDJ.Faction() or "Alliance" end
-- looking at another class or side: nothing is checked against this character
function T.Preview() return T.Class() ~= myClass() or T.Side() ~= FDJ.Faction() end
-- the class and side looked at (nil: this character's), and the page shown
function T.Choose(class, side, viewKey)
    state.class = class ~= myClass() and class or nil
    state.side = side ~= FDJ.Faction() and side or nil
    if viewKey then state.view = viewKey end
end

local classQuests = {}
-- a class hand-in quest: this side's own, or the other side's for its items when this side has none
function T.ClassQuest(title, class, side)
    local key = title .. "|" .. class .. "|" .. side
    if classQuests[key] ~= nil then return classQuests[key] or nil end
    local bit = CLASS_BIT[class] or 0
    local own, other
    for qid, q in pairs(FDJ.QuestBook or {}) do
        if q.t == title and q.cls and bit > 0 and (q.cls % (bit * 2)) >= bit then
            if q.side == side or not q.side then own = own or { id = qid, q = q } else other = other or { id = qid, q = q } end
        end
    end
    local found = own or (other and { q = other.q })
    classQuests[key] = found or false
    return found
end

function T.Count(itemID)
    if T.Preview() then return nil end
    local n
    if C_Item and C_Item.GetItemCount then n = C_Item.GetItemCount(itemID, true) end
    if n == nil and GetItemCount then n = GetItemCount(itemID, true) end
    return n or 0
end

local function questsOf(step)
    if step.classQuest then
        local cq = T.ClassQuest(step.title, T.Class(), T.Side())
        return cq and cq.id and { cq.id } or {}
    end
    if step.random or step.summon then
        local out = {}
        for _, v in ipairs(step.random or step.summon) do out[#out + 1] = v[1] end
        return out
    end
    return (T.Side() == "Horde" and step.questsH) or (T.Side() ~= "Horde" and step.questsA) or step.quests or {}
end
T.QuestsOf = questsOf

local function flagged(qid) return C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(qid) or false end
local function inLog(qid)
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then return (C_QuestLog.GetLogIndexForQuestID(qid) or 0) > 0 end
    return false
end

-- every step's state: "done", "log" (in your quest log) or nil, with later progress filling in earlier steps
function T.Progress()
    local out, flat = {}, {}
    for p, part in ipairs(D.parts) do
        out[p] = {}
        for s, step in ipairs(part.steps) do
            local st
            if not T.Preview() then
                for _, qid in ipairs(questsOf(step)) do
                    if flagged(qid) then st = "done" break end
                    if inLog(qid) then st = "log" end
                end
            end
            out[p][s] = st
            flat[#flat + 1] = { p, s }
        end
    end
    -- anything done or under way later means everything before it is done
    local seen = false
    for i = #flat, 1, -1 do
        local p, s = flat[i][1], flat[i][2]
        if seen and out[p][s] ~= "done" then out[p][s] = "done" end
        if out[p][s] then seen = true end
    end
    return out
end

-- the step to do next: the first one not done
function T.Current(prog)
    prog = prog or T.Progress()
    for p, part in ipairs(D.parts) do
        for s in ipairs(part.steps) do
            if prog[p][s] ~= "done" then return p, s end
        end
    end
    return nil
end

-- how many of a part's steps are done, and how many it has
function T.PartCount(prog, p)
    local done, total = 0, #D.parts[p].steps
    for s = 1, total do if prog[p][s] == "done" then done = done + 1 end end
    return done, total
end

local function slotOf(id)
    local loc
    if C_Item and C_Item.GetItemInfoInstant then loc = select(4, C_Item.GetItemInfoInstant(id)) end
    if loc == "INVTYPE_ROBE" then loc = "INVTYPE_CHEST" end
    return loc ~= "" and loc or nil
end

-- each part's pieces as { d1 = the Dungeon Set 1 piece handed in, d2 = the Dungeon Set 2 piece received,
-- slot = true when the two are known to share a slot }
function T.Pieces(class, side)
    local out = {}
    for p, part in ipairs(D.parts) do
        local list = {}
        for _, step in ipairs(part.steps) do
            local cq = step.classQuest and T.ClassQuest(step.title, class, side)
            if cq then
                -- the samples handed in with the pieces are not set pieces
                local samples = {}
                for _, needs in ipairs({ step.needs or {}, step.needsA or {}, step.needsH or {} }) do
                    for _, n in ipairs(needs) do samples[n[1]] = true end
                end
                local d1, used, rows = {}, {}, {}
                for _, id in ipairs(cq.q.need or {}) do if not samples[id] then d1[#d1 + 1] = id end end
                for i, id in ipairs(cq.q.gives or {}) do
                    local row, loc = { d2 = id }, slotOf(id)
                    for j, old in ipairs(loc and d1 or {}) do
                        if not used[j] and slotOf(old) == loc then row.d1, row.slot, used[j] = old, true, true break end
                    end
                    rows[i] = row
                end
                -- pieces whose slot isn't known pair up in the order the quest lists them
                local j = 1
                for _, row in ipairs(rows) do
                    while d1[j] and used[j] do j = j + 1 end
                    if not row.d1 and d1[j] then row.d1, used[j] = d1[j], true end
                end
                for k, old in ipairs(d1) do if not used[k] then rows[#rows + 1] = { d1 = old } end end
                for _, row in ipairs(rows) do list[#list + 1] = row end
            end
        end
        out[p] = list
    end
    return out
end

local function stepTitle(step)
    return (T.Side() == "Horde" and step.titleH) or step.title
end
local function stepBy(step)
    return (T.Side() == "Horde" and step.byH) or (T.Side() ~= "Horde" and step.byA) or step.by
end
local function stepNote(step)
    return (T.Side() == "Horde" and step.noteH) or (T.Side() ~= "Horde" and step.noteA) or step.note
end
local function stepNeeds(step)
    local list = {}
    for _, n in ipairs((T.Side() == "Horde" and step.needsH) or (T.Side() ~= "Horde" and step.needsA) or step.needs or {}) do list[#list + 1] = n end
    return list
end
local function itemName(id, fallback)
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name or fallback or (FDJ.Gear and FDJ.Gear.ItemNames and FDJ.Gear.ItemNames[id]) or ("Item " .. id)
end
T.ItemName = itemName

local qualityTones = {}
-- an item's quality colour, once the game knows the item
local function qualityTone(id)
    local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if not c then return C.text end
    qualityTones[q] = qualityTones[q] or { c.r, c.g, c.b }
    return qualityTones[q]
end

local function gold(g)
    if g > 0 and Addon.Money then return Addon.Money(g * 10000) end
    return g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
end
local function stepsText(n) return n == 1 and "1 step" or ("%d steps"):format(n) end
-- small capitals for the labels over titles
local function caps(text) return ((Addon.Tr and Addon.Tr(text)) or text):upper() end
local function classTone(class)
    local c = (C_ClassColor and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class])
    if c and c.r then return { c.r, c.g, c.b } end
    return C.accent
end
local function className(c) return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[c]) or c end

-- what one layout pass knows: progress, the pieces, and what this character holds
local function context()
    local ctx = { prog = T.Progress(), preview = T.Preview(), pieces = T.Pieces(T.Class(), T.Side()), counts = {}, worn = {}, done = {} }
    ctx.cp, ctx.cs = T.Current(ctx.prog)
    for p in ipairs(D.parts) do
        local done, total = T.PartCount(ctx.prog, p)
        ctx.done[p] = done == total
    end
    return ctx
end
local function count(ctx, id)
    if ctx.preview then return nil end
    if ctx.counts[id] == nil then ctx.counts[id] = T.Count(id) or 0 end
    return ctx.counts[id]
end
local function equipped(id)
    if C_Item and C_Item.IsEquippedItem then return C_Item.IsEquippedItem(id) and true or false end
    return IsEquippedItem and IsEquippedItem(id) and true or false
end
-- in your bags, bank or worn
local function has(ctx, id)
    if ctx.preview or not id then return false end
    if ctx.worn[id] == nil then ctx.worn[id] = count(ctx, id) > 0 or equipped(id) end
    return ctx.worn[id]
end
-- a Dungeon Set 2 piece is yours once its part is done or you hold it
local function earned(ctx, p, id)
    if ctx.preview then return nil end
    return ctx.done[p] or has(ctx, id)
end
-- a Dungeon Set 1 piece: "handed", "have" or "missing". Holding the piece it becomes means it went in.
local function pieceState(ctx, p, id, d2)
    if ctx.preview then return nil end
    return ((ctx.done[p] or has(ctx, d2)) and "handed") or (has(ctx, id) and "have") or "missing"
end

-- an item's price: what a vendor asks or the auction house's, from the Professions module; nil when not known
local function itemPrice(id)
    local PG, AH = Addon.ProfGuide, Addon.Auctions
    if PG and PG.Price then
        local ok, v, kind = pcall(PG.Price, id)
        -- a guess from what a vendor pays is not a price
        if ok and type(v) == "number" and v > 0 and kind ~= "guess" then return v end
        if ok then return nil end
    end
    if AH and AH.Price then
        local ok, v = pcall(AH.Price, id)
        if ok and type(v) == "number" and v > 0 then return v end
    end
    return nil
end

-- what the chain still costs, in copper: its fees and vendor buys, and the shopping list's hand-ins at their
-- price, less steps done and what you already hold. unknown: hand-ins still needed with no price.
local function costs(ctx)
    if ctx.cost then return ctx.cost end
    local c = { gold = 0, goldLeft = 0, items = 0, unknown = 0 }
    local viaFee, stepDone = {}, {}
    for p, part in ipairs(D.parts) do
        for s, step in ipairs(part.steps) do
            local done = ctx.prog[p][s] == "done"
            for _, n in ipairs(stepNeeds(step)) do stepDone[n[1]] = stepDone[n[1]] or done end
            if step.gold then
                local fee = step.gold * 10000
                c.gold = c.gold + fee
                -- the gold that buys an item is paid once you hold the item
                if step.have then viaFee[step.have] = true end
                if not (done or (step.have and (count(ctx, step.have) or 0) > 0)) then c.goldLeft = c.goldLeft + fee end
            end
        end
    end
    for _, it in ipairs(D.shopping) do
        local need = it[2] - math.min(it[2], count(ctx, it[1]) or 0)
        if need > 0 and not ctx.done[it[3]] and not stepDone[it[1]] and not viaFee[it[1]] then
            local v = itemPrice(it[1])
            if v then c.items = c.items + v * need else c.unknown = c.unknown + 1 end
        end
    end
    c.left = c.goldLeft + c.items
    ctx.cost = c
    return c
end
local function money(copper)
    if Addon.Money then return Addon.Money(copper, nil, nil, true) end
    return gold(math.floor(copper / 10000))
end

---------------------------------------------------------------- building blocks

local P = {} -- the page's frames and pools, filled in when it is built

local function setText(fs, s, width)
    fs:SetWidth(math.max(20, width))
    fs:SetText(s or "")
    return math.ceil(fs:GetStringHeight())
end
local function natural(fs)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return math.ceil(w or 0) + 2
end
-- how wide a text is on one line
local function measure(s, size)
    Kit.SetFont(P.ruler, size or "small")
    P.ruler:SetText(s or "")
    return natural(P.ruler)
end

local function spotOf(zone, x, y)
    local m = FDJ.ZoneMap and FDJ.ZoneMap(zone)
    if not m then return nil end
    return m, x / 100, y / 100
end

-- a pool of frames or regions, given back each time the content is laid out again
local function pool(make, reset)
    local p = { used = 0, list = {} }
    function p:Get(parent)
        self.used = self.used + 1
        local f = self.list[self.used]
        if not f then
            f = make(parent)
            self.list[self.used] = f
        end
        f:SetParent(parent)
        f:ClearAllPoints()
        f:SetAlpha(1)
        f:Show()
        if reset then reset(f) end
        return f
    end
    function p:Reset()
        for _, f in ipairs(self.list) do f:Hide() end
        self.used = 0
    end
    return p
end

local EDGES = { { "TOPLEFT", "TOPRIGHT", false }, { "BOTTOMLEFT", "BOTTOMRIGHT", false }, { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }
local function addEdges(f)
    f.rim = {}
    for i, spec in ipairs(EDGES) do
        local t = f:CreateTexture(nil, "BORDER")
        t:SetPoint(spec[1])
        t:SetPoint(spec[2])
        if spec[3] then t:SetWidth(1) else t:SetHeight(1) end
        if Addon.UIKit and Addon.UIKit.PixelLine then Addon.UIKit.PixelLine(t, spec[3]) end
        f.rim[i] = t
    end
end

-- a box: fill, one-pixel rim, an optional bar down its left and a meter along its bottom
local function makeBox(parent)
    local f = CreateFrame("Frame", nil, parent)
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    addEdges(f)
    f.bar = f:CreateTexture(nil, "ARTWORK")
    f.bar:SetPoint("TOPLEFT")
    f.bar:SetPoint("BOTTOMLEFT")
    f.bar:SetWidth(2)
    f.track = f:CreateTexture(nil, "ARTWORK")
    f.track:SetPoint("BOTTOMLEFT", 1, 1)
    f.track:SetPoint("BOTTOMRIGHT", -1, 1)
    f.track:SetHeight(2)
    f.fill = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.fill:SetHeight(2)
    return f
end
local function skin(f, bg, bgAlpha, rim, rimAlpha, bar)
    f.bg:SetColorTexture(RGB(bg or C.white, bgAlpha or 0))
    for _, t in ipairs(f.rim) do t:SetColorTexture(RGB(rim or C.borderDim, rimAlpha or 0)) end
    if bar then
        f.bar:SetColorTexture(RGB(bar))
        f.bar:Show()
    else
        f.bar:Hide()
    end
end
local function resetBox(f)
    skin(f)
    f.track:Hide()
    f.fill:Hide()
    f.meter = nil
    f.bar:SetWidth(2)
    if f.glow then f.glow:Hide() end
end
-- a soft wash of the accent colour fading out from the left
local function glow(f, width)
    if not f.glow then
        f.glow = Kit.Gradient(f, "HORIZONTAL", C.accent, 0.12, 0, "BACKGROUND", 1)
        f.glow:SetPoint("TOPLEFT", 1, -1)
        f.glow:SetPoint("BOTTOMLEFT", 1, 1)
    end
    f.glow:SetWidth(math.max(40, math.min(420, math.floor(width * 0.6))))
    f.glow:Show()
end
local function box(parent, x, y, w)
    local f = P.boxes:Get(parent)
    f:SetPoint("TOPLEFT", x, -y)
    f:SetWidth(w)
    return f
end
-- close a box at its final height, drawing its meter if it has one
local function seal(f, h, w)
    f:SetHeight(h)
    if not f.meter then return end
    f.track:SetColorTexture(1, 1, 1, 0.07)
    f.track:Show()
    local fw = math.floor((w - 2) * math.max(0, math.min(1, f.meter)) + 0.5)
    if fw > 0 then
        f.fill:SetColorTexture(RGB(f.met and C.good or C.accent))
        f.fill:SetWidth(fw)
        f.fill:Show()
    end
end

-- a progress bar
local function makeBar(parent, h, kind)
    local f = CreateFrame(kind or "Frame", nil, parent)
    f:SetHeight(h)
    f.track = f:CreateTexture(nil, "BACKGROUND")
    f.track:SetAllPoints()
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT")
    f.fill:SetPoint("BOTTOMLEFT")
    return f
end
local function setBar(f, w, frac, color)
    f:SetWidth(w)
    f.track:SetColorTexture(1, 1, 1, f.lit and 0.16 or 0.08)
    frac = math.max(0, math.min(1, frac or 0))
    local fw = frac > 0 and math.max(2, math.floor(w * frac + 0.5)) or 0
    if fw > 0 then
        f.fill:SetColorTexture(RGB(color or C.accent))
        f.fill:SetWidth(fw)
        f.fill:Show()
    else
        f.fill:Hide()
    end
end

-- a waypoint button and a map pin button for one place
local function makeSpot(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(46, 22)
    f.way = Kit.WaypointButton(f, 22, function() return f.m, f.x, f.y, f.label end)
    f.way:SetPoint("LEFT", 0, 0)
    f.pin = Kit.MapPinButton(f, 22, function() return f.m, f.x, f.y, f.label end)
    f.pin:SetPoint("LEFT", f.way, "RIGHT", 2, 0)
    return f
end

-- a timeline node: a round marker carrying the step's number or a tick
local function makeNode(parent)
    local f = CreateFrame("Frame", nil, parent)
    local function round(layer, glyph)
        local t = f:CreateTexture(nil, layer)
        t:SetTexture(FDJ.Glyph(glyph), "CLAMP", "CLAMP", "TRILINEAR")
        return t
    end
    f.halo = round("BACKGROUND", "fc:ui-ring")
    f.halo:SetPoint("CENTER")
    f.halo:SetSize(34, 34)
    f.disc = round("BORDER", "fc:ui-disc")
    f.disc:SetAllPoints()
    f.ring = round("ARTWORK", "fc:ui-ring")
    f.ring:SetAllPoints()
    f.num = Kit.Text(f, "small", C.muted, "CENTER")
    f.num.fcShadow = nil
    f.num:SetShadowOffset(0, 0)
    f.num:SetPoint("CENTER")
    f.tick = f:CreateTexture(nil, "OVERLAY")
    f.tick:SetTexture(TICK)
    f.tick:SetSize(12, 12)
    f.tick:SetPoint("CENTER")
    -- the step to do next breathes slowly
    f.pulse = f.halo:CreateAnimationGroup()
    local a = f.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(1.4)
    f.pulse:SetLooping("BOUNCE")
    return f
end
local function paintNode(f, kind, label)
    local size = kind == "done" and 18 or 24
    f:SetSize(size, size)
    f.num:SetText(kind == "done" and "" or label or "")
    f.tick:SetShown(kind == "done")
    f.halo:SetShown(kind == "current")
    if kind == "current" then
        f.disc:SetVertexColor(RGB(C.accent))
        f.ring:SetVertexColor(RGB(C.accent))
        f.halo:SetVertexColor(RGB(C.accent, 0.5))
        f.num:SetTone(C.frame)
        if not f.pulse:IsPlaying() then f.pulse:Play() end
    else
        -- solid whatever the window's opacity, so the rail never shows through
        f.disc:SetVertexColor(C.frame[1], C.frame[2], C.frame[3], 1)
        f.ring:SetVertexColor(RGB(kind == "done" and C.good or C.border, kind == "done" and 0.85 or 1))
        f.num:SetTone(C.muted)
        f.pulse:Stop()
    end
end

-- a line of text placed at (x, -y) inside parent; returns its height
local function put(parent, x, y, w, s, size, color, justify)
    local fs = P.texts:Get(parent)
    Kit.SetFont(fs, size or "small")
    fs:SetTone(color or C.text)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetPoint("TOPLEFT", x, -y)
    return setText(fs, s, w), fs
end
local function caption(parent, x, y, w, s)
    local h, fs = put(parent, x, y, w, caps(s), "tiny", C.muted)
    local tw = math.min(w, natural(fs))
    if w - tw > 24 then
        local line = P.hairs:Get(parent)
        line:SetColorTexture(RGB(C.borderDim, 0.6))
        line:SetPoint("TOPLEFT", x + tw + 6, -(y + math.floor(h / 2)))
        line:SetWidth(w - tw - 6)
    end
    return h + 6
end
local function rule(parent, x, y, w, h, color, alpha)
    local t = P.lines:Get(parent)
    t:SetColorTexture(RGB(color or C.borderDim, alpha or 0.7))
    t:SetPoint("TOPLEFT", x, -y)
    t:SetSize(w, h)
    return t
end

-- an item's icon; greyed when it isn't held yet, ticked when it is yours
local function tile(parent, x, y, id, size, grey, ticked)
    local t = P.tiles:Get(parent)
    t:SetSize(size or TILE, size or TILE)
    t:SetItem(id)
    t:SetPoint("TOPLEFT", x, -y)
    if grey then
        t.icon:SetDesaturated(true)
        t.icon:SetAlpha(0.45)
        Kit.EdgeColor(t, C.borderDim)
    end
    if ticked then
        local m = P.marks:Get(t)
        m:SetPoint("BOTTOMRIGHT", 4, -4)
    end
    return t
end
local function resetTile(t)
    t.icon:SetDesaturated(false)
    t.icon:SetAlpha(1)
    t.jump = nil
end

-- an item chip: icon, name, the lines under it, and a have / need meter along the bottom.
-- spec: id or icon, name, tone, lines { text, colour, size }, frac, met, pill, pillTone, dim
local function chip(parent, x, y, w, spec)
    local b = box(parent, x, y, w)
    skin(b, C.shadow, 0.22, (spec.mine and C.accent) or (spec.met and C.good) or C.borderDim, (spec.mine and 0.7) or (spec.met and 0.45) or 0.6)
    local icon = spec.id or spec.icon
    if icon then
        local t = tile(b, 8, 8, spec.id, 28, spec.grey)
        if spec.icon then t.icon:SetTexture(spec.icon) end
    end
    local tx = icon and 44 or 9
    local tw, ty, reserve = w - tx - 9, 7, 0
    if spec.pill then
        local pp = P.pills:Get(b)
        pp:Set(spec.pill, spec.pillTone or C.accent)
        pp:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, -7)
        reserve = math.ceil(pp:GetWidth()) + 8
        -- no room for the name beside the tag: it starts under it
        if tw - reserve < 90 then ty, reserve = 29, 0 end
    end
    -- a piece you don't hold: icon greyed, text dimmed
    ty = ty + put(b, tx, ty, tw - reserve, spec.name, spec.size or "small", spec.grey and C.muted or spec.tone or C.white) + 2
    for _, ln in ipairs(spec.lines or {}) do
        ty = ty + put(b, tx, ty, tw, ln[1], ln[3] or "tiny", spec.grey and C.dim or ln[2] or C.muted) + 2
    end
    b.meter, b.met = spec.frac, spec.met
    if spec.dim then b:SetAlpha(0.5) end
    return b, math.max(icon and 44 or 0, ty + 6) + (spec.frac and 2 or 0)
end

-- chips in as many even columns as fit; every chip in a row is as tall as its tallest. Returns the height.
local function grid(parent, x, y, inner, specs, minW, maxCols)
    local n = #specs
    if n == 0 then return 0 end
    local fit = math.max(1, math.min(maxCols or 3, math.floor((inner + GAP) / (minW + GAP))))
    local rows = math.ceil(n / fit)
    local cols = math.max(math.ceil(n / rows), math.min(2, fit))
    local w = math.floor((inner - GAP * (cols - 1)) / cols)
    local total, rowH, row = 0, 0, {}
    for i, spec in ipairs(specs) do
        local col = (i - 1) % cols
        local b, h = chip(parent, x + col * (w + GAP), y + total, w, spec)
        row[#row + 1] = b
        rowH = math.max(rowH, h)
        if col == cols - 1 or i == n then
            for _, rb in ipairs(row) do seal(rb, rowH, w) end
            total = total + rowH + GAP
            rowH, row = 0, {}
        end
    end
    return total - GAP
end

-- an item to bring, against what you hold
local function needSpec(ctx, id, need, name)
    need = need or 1
    local have = count(ctx, id)
    local spec = { id = id, name = itemName(id, name), lines = {} }
    if have then
        spec.met = have >= need
        spec.frac = math.min(1, have / need)
        spec.lines[1] = { ("%d / %d"):format(math.min(have, 9999), need), spec.met and C.good or C.muted }
    else
        spec.lines[1] = { "x " .. need, C.muted }
    end
    return spec
end
-- the gold a step costs; a step that buys an item is paid once you hold the item
local function goldSpec(ctx, step)
    local spec = { icon = COIN, name = gold(step.gold), lines = {} }
    if ctx.preview then return spec end
    if step.have and count(ctx, step.have) > 0 then
        spec.frac, spec.met = 1, true
        spec.lines[1] = { "Bought", C.good }
    else
        local mine, cost = GetMoney and GetMoney() or 0, step.gold * 10000
        spec.met = mine >= cost
        spec.frac = math.min(1, mine / cost)
        spec.lines[1] = { spec.met and "You have it" or "Not enough gold", spec.met and C.good or C.bad }
    end
    return spec
end

---------------------------------------------------------------- a step

local function placeText(name, zone, px, py, detail)
    return name .. FDJ.Paint(C.muted, "   " .. zone .. (detail and ("  ·  " .. detail) or "") .. ("  ·  %.1f, %.1f"):format(px, py))
end

-- who gives a step and the dungeon it is in, when that isn't already plain from its place
local function stepMeta(step)
    local by = stepBy(step)
    local g = step.giverSpot and (D.giver[T.Side()] or D.giver.Alliance)
    local meta
    if by and not (g and by == g.npc) then meta = FDJ.Paint(C.muted, "From ") .. by end
    if step.dungeon then meta = (meta and (meta .. FDJ.Paint(C.dim, "   ·   ")) or "") .. FDJ.Paint(C.muted, "In ") .. step.dungeon end
    return meta, g
end

-- where to go: waypoint and map pin buttons with the place right beside them
local function placeRow(f, x, y, inner, name, zone, px, py, detail)
    local m, sx, sy = spotOf(zone, px, py)
    local s = placeText(name, zone, px, py, detail)
    local lead = m and 54 or 10
    local w = math.min(inner, lead + measure(s, "small") + 10)
    local b = box(f, x, y, w)
    skin(b, C.shadow, 0.22, C.borderDim, 0.5)
    local h = math.max(26, put(b, lead, 7, w - lead - 10, s, "small", C.text) + 14)
    b:SetHeight(h)
    if m then
        local sp = P.spots:Get(b)
        sp.m, sp.x, sp.y, sp.label = m, sx, sy, name
        sp:SetPoint("TOPLEFT", 3, -2)
    end
    return h
end

local function stepPlaces(f, step, x, h, inner)
    local meta, g = stepMeta(step)
    if meta then h = h + put(f, x, h, inner, meta, "small", C.text) + 6 end
    if g then h = h + placeRow(f, x, h, inner, g.npc, g.zone, g.x, g.y, g.where) + 4 end
    for _, pl in ipairs(step.places or {}) do
        h = h + placeRow(f, x, h, inner, pl[1], pl[2], pl[3], pl[4]) + 4
    end
    return h
end

-- one set piece in a hand-in row: its tile, name and a line on whether you hold it; returns the height used
local function pieceCell(b, x, y, w, id, tone, note, noteTone, grey)
    tile(b, x, y, id, TILE, grey)
    local th = put(b, x + TILE + 8, y + (note and 1 or 8), w - TILE - 8, itemName(id), "small", tone)
    if note then th = th + 3 + put(b, x + TILE + 8, y + 1 + th + 2, w - TILE - 8, note, "tiny", noteTone) end
    return math.max(TILE, th)
end
local D1_NOTE = { handed = { "Handed in", "good" }, have = { "You have it", "good" }, missing = { "Missing", "bad" } }

-- the Dungeon Set 1 pieces handed in and the Dungeon Set 2 pieces you get for them, slot by slot
local function stepExchange(f, x, h, inner, ctx, p)
    local rows = ctx.pieces[p]
    local split = inner >= 440
    local colW = split and math.floor((inner - 30) / 2) or inner
    if split then
        caption(f, x, h, colW, "Hand in")
        h = h + caption(f, x + colW + 30, h, colW, "Receive")
    else
        h = h + caption(f, x, h, inner, "Hand in, and receive")
    end
    for _, row in ipairs(rows) do
        local b = box(f, x, h, inner)
        skin(b, C.shadow, 0.22, C.borderDim, 0.5)
        local lh, rh = 0, 0
        if row.d1 then
            local note = D1_NOTE[pieceState(ctx, p, row.d1, row.d2) or ""]
            lh = pieceCell(b, 8, 8, colW - 16, row.d1, note and note[2] == "bad" and C.muted or C.text, note and note[1], note and C[note[2]], note and note[2] == "bad")
        end
        if row.d2 then
            local mine = earned(ctx, p, row.d2)
            local arrow = P.arrows:Get(b)
            if split then
                rh = pieceCell(b, colW + 38, 8, colW - 16, row.d2, qualityTone(row.d2), mine and "Yours" or nil, C.good)
                arrow:SetPoint("LEFT", b, "LEFT", colW + 9, 0)
            else
                local ry = lh > 0 and (lh + 16) or 8
                rh = ry - 8 + pieceCell(b, 30, ry, colW - 38, row.d2, qualityTone(row.d2), mine and "Yours" or nil, C.good)
                arrow:SetPoint("TOPLEFT", 10, -(ry + 9))
            end
        end
        local bh = math.max(lh, rh) + 16
        b:SetHeight(bh)
        h = h + bh + 4
    end
    return h + 4
end

-- what to bring: the items against your bags and bank, with where each one drops, and the gold
local function stepBring(f, step, x, h, inner, ctx)
    local specs, placed = {}, {}
    local source = {}
    for _, mb in ipairs(step.mobs or {}) do source[mb[1]] = mb end
    for _, n in ipairs(stepNeeds(step)) do
        local spec = needSpec(ctx, n[1], n[2], n[3])
        local mb = source[n[1]]
        if mb then
            spec.lines[#spec.lines + 1] = { mb[2], C.text, "small" }
            spec.lines[#spec.lines + 1] = { mb[3], C.muted, "tiny" }
            placed[n[1]] = true
        end
        specs[#specs + 1] = spec
    end
    if step.extra then specs[#specs + 1] = { name = step.extra, tone = C.text } end
    if step.gold then specs[#specs + 1] = goldSpec(ctx, step) end
    if #specs > 0 then
        h = h + 4 + caption(f, x, h + 4, inner, "Bring")
        h = h + grid(f, x, h, inner, specs, 200, 3) + 8
    end
    -- drops that aren't among the hand-ins keep a line each
    for _, mb in ipairs(step.mobs or {}) do
        if not placed[mb[1]] then
            h = h + put(f, x, h, inner, itemName(mb[1]) .. FDJ.Paint(C.muted, "  ·  " .. mb[2] .. ":  ") .. mb[3], "small", C.text) + 4
        end
    end
    return h
end

-- several places, one of them yours
local function stepVariants(f, step, x, h, inner, ctx)
    local variants = step.random or step.summon
    local mine
    if not ctx.preview then for _, v in ipairs(variants) do if inLog(v[1]) or flagged(v[1]) then mine = v[1] end end end
    local specs = {}
    for i, v in ipairs(variants) do
        -- the name, where it is, then the mobs or the summoning item in a smaller line
        local spec = { id = v[2], name = step.summon and v[3] or itemName(v[2], v[3]), size = "normal", lines = { { v[4], C.text, "small" } } }
        spec.lines[2] = { step.summon and ("Summon with " .. itemName(v[2])) or v[5], C.muted, "tiny" }
        if mine == v[1] then spec.pill, spec.mine = "Yours", true elseif mine then spec.dim = true end
        specs[i] = spec
    end
    h = h + 4 + caption(f, x, h + 4, inner, "One of these")
    return h + grid(f, x, h, inner, specs, 250, 2) + 8
end

local function stepTail(f, step, x, h, inner)
    if step.gives then
        local specs = {}
        for i, id in ipairs(step.gives) do specs[i] = { id = id, name = itemName(id), tone = qualityTone(id) } end
        h = h + 4 + caption(f, x, h + 4, inner, "You get")
        h = h + grid(f, x, h, inner, specs, 200, 3) + 8
    end
    local note = stepNote(step)
    if note then
        local b = box(f, x, h + 2, inner)
        skin(b, nil, 0, nil, 0, C.dim)
        local nh = put(b, 11, 1, inner - 11, note, "small", C.muted) + 2
        b:SetHeight(nh)
        h = h + nh + 8
    end
    return h
end

-- one step on the timeline: its node on the rail and its card. Returns the height, and where the node
-- starts and ends.
local function stepCard(ctx, p, s, step, y, W)
    local st = ctx.prog[p][s]
    local current = ctx.cp == p and ctx.cs == s and not ctx.preview
    local w = W - RAIL
    local f = box(P.content, RAIL, y, w)
    local node = P.nodes:Get(P.content)
    if st == "done" then
        -- done: a ticked line, nothing more
        paintNode(node, "done")
        node:SetPoint("TOPLEFT", 8, -(y + 5))
        local h = math.max(28, put(f, 2, 7, w - 4, stepTitle(step), "normal", C.muted) + 14)
        f:SetHeight(h)
        return h, y + 5, y + 23
    end
    paintNode(node, current and "current" or "todo", tostring(s))
    node:SetPoint("TOPLEFT", 5, -(y + 6))
    if current then
        skin(f, C.accent, 0.05, C.accent, 0.6, C.accent)
        glow(f, w)
    else
        skin(f, C.white, 0.025, C.borderDim, 0.6)
    end
    local x, inner = PAD, w - PAD * 2
    local h = 10
    local pillText = (st == "log" and "In your log") or (current and "Next") or nil
    local pw = 0
    if pillText then
        local pill = P.pills:Get(f)
        pill:Set(pillText, C.accent)
        pill:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, -h)
        pw = math.ceil(pill:GetWidth()) + 10
    end
    h = h + math.max(put(f, x, h, inner - pw, stepTitle(step), "title", C.white), 18) + 8
    h = stepPlaces(f, step, x, h, inner)
    if step.classQuest then
        if #ctx.pieces[p] > 0 then
            h = stepExchange(f, x, h + 4, inner, ctx, p)
        else
            h = h + put(f, x, h, inner, "No version of this quest is known for this class and side yet.", "small", C.muted) + 6
        end
    end
    h = stepBring(f, step, x, h, inner, ctx)
    if step.random or step.summon then h = stepVariants(f, step, x, h, inner, ctx) end
    h = stepTail(f, step, x, h, inner)
    h = h + 6
    f:SetHeight(h)
    return h, y + 6, y + 30
end

---------------------------------------------------------------- pages

-- the card that opens a page: an accent marker, a label in small capitals, the title, a line under it
local function banner(W, eyebrow, title, sub, reserve)
    local b = box(P.content, 0, 0, W)
    skin(b, C.shadow, 0.26, C.borderDim, 0.7, C.accent)
    b.bar:SetWidth(3)
    glow(b, W)
    local x = PAD + 6
    local tw = W - x - PAD - (reserve or 0)
    local y = 13
    y = y + put(b, x, y, tw, caps(eyebrow), "tiny", C.accent) + 4
    y = y + put(b, x, y, tw, title, 20, C.white)
    if sub then y = y + 7 + put(b, x, y + 7, tw, sub, "small", C.muted) end
    return b, y, tw, x
end

-- a heading over a group of cards: accent marker, label, title, a count as a badge, and a rule
local function sectionHead(y, W, eyebrow, title, right, tone)
    local pw = 0
    if right then
        local pill = P.pills:Get(P.content)
        pill:Set(right, tone or C.muted)
        pw = math.ceil(pill:GetWidth()) + 10
        pill:SetPoint("TOPRIGHT", P.content, "TOPLEFT", W, -(y + (eyebrow and 12 or 0)))
    end
    local h = 0
    if eyebrow then h = put(P.content, 12, y, W - 12 - pw, caps(eyebrow), "tiny", C.accent) + 3 end
    h = h + put(P.content, 12, y + h, W - 12 - pw, title, "title", C.white)
    rule(P.content, 0, y + 1, 3, h - 1, C.accent, 1)
    local line = P.hairs:Get(P.content)
    line:SetPoint("TOPLEFT", 0, -(y + h + 7))
    line:SetWidth(W)
    return h + 18
end

-- a part's pieces as pairs: the Dungeon Set 1 piece, then the Dungeon Set 2 piece it becomes
local function pairStrip(parent, x, y, ctx, p)
    for _, row in ipairs(ctx.pieces[p]) do
        if row.d1 then
            local st = pieceState(ctx, p, row.d1, row.d2)
            tile(parent, x, y, row.d1, 28, st == "missing" or st == "handed")
        end
        if row.d1 and row.d2 then
            local arrow = P.arrows:Get(parent)
            arrow:SetPoint("TOPLEFT", x + 32, -(y + 8))
        end
        if row.d2 then
            local mine = earned(ctx, p, row.d2)
            tile(parent, x + 48, y, row.d2, 28, mine == false, mine)
        end
        x = x + 76 + 16
    end
end

local function partPage(ctx, p, W)
    local part = D.parts[p]
    local done, total = T.PartCount(ctx.prog, p)
    local n = #ctx.pieces[p]
    local stripW = n > 0 and (n * 92 - 16) or 0
    local beside = n > 0 and W >= stripW + 300
    local b, y, tw, x = banner(W, ("Part %d of %d"):format(p, #D.parts), part.name, nil, beside and (stripW + 20) or 0)
    -- the count as a badge, with the bar running on from it
    local tone = ctx.done[p] and C.good or C.accent
    local pill = P.pills:Get(b)
    pill:Set(ctx.preview and stepsText(total) or ("%d of %d steps done"):format(done, total), tone)
    pill:SetPoint("TOPLEFT", x, -(y + 10))
    local pw = math.ceil(pill:GetWidth())
    local bar = P.bars:Get(b)
    if tw - pw - 12 >= 80 then
        bar:SetPoint("TOPLEFT", x + pw + 12, -(y + 17))
        setBar(bar, math.min(tw - pw - 12, 240), done / total, tone)
        y = y + 28
    else
        bar:SetPoint("TOPLEFT", x, -(y + 36))
        setBar(bar, tw, done / total, tone)
        y = y + 40
    end
    if n > 0 and not beside then
        pairStrip(b, x, y + 12, ctx, p)
        y = y + 40
    end
    y = y + 14
    b:SetHeight(y)
    if beside then pairStrip(b, W - PAD - stripW, math.floor((y - 28) / 2), ctx, p) end
    y = y + 16

    -- the timeline: every step hangs off one rail, green as far as you have come
    local tops, ends, currentY = {}, {}, nil
    for s, step in ipairs(part.steps) do
        if ctx.cp == p and ctx.cs == s and not ctx.preview then currentY = y end
        local h
        h, tops[s], ends[s] = stepCard(ctx, p, s, step, y, W)
        local bothDone = ctx.prog[p][s] == "done" and ctx.prog[p][s + 1] == "done"
        y = y + h + (bothDone and 0 or 8)
    end
    for s = 1, #tops - 1 do
        local reached = ctx.prog[p][s] == "done"
        local from, to = ends[s] + 3, tops[s + 1] - 3
        if to > from then rule(P.content, 16, from, 2, to - from, reached and C.good or C.borderDim, reached and 0.55 or 0.9) end
    end
    return y, currentY
end

local function shoppingPage(ctx, W)
    local b, y = banner(W, "Tier 0.5", "Shopping list", "Hand-ins you can buy or craft ahead of time. Quest drops are not listed.")
    b:SetHeight(y + 14)
    y = y + 14 + 12
    -- what the chain costs: fees and vendor buys, the hand-ins still to buy, and what is left in all
    local c = costs(ctx)
    local function stat(label, copper, tone, note)
        local spec = { name = label, tone = C.muted, size = "tiny", lines = { { money(copper), tone or C.white, "normal" } } }
        if note then spec.lines[2] = { note, C.muted } end
        return spec
    end
    local unknown = c.unknown > 0 and "Some prices unknown" or nil
    local stats = { stat("Fees and vendor buys", c.gold) }
    if not ctx.preview then stats[#stats + 1] = stat("Paid", c.gold - c.goldLeft) end
    stats[#stats + 1] = stat("Hand-ins to buy", c.items, nil, unknown)
    local short = not ctx.preview and GetMoney and GetMoney() < c.left
    stats[#stats + 1] = stat(ctx.preview and "Total cost" or "Still to pay", c.left, short and C.bad or nil, unknown)
    y = y + grid(P.content, 0, y, W, stats, 150, 4) + 16

    local i = 1
    while D.shopping[i] do
        local p = D.shopping[i][3]
        local specs, ready = {}, 0
        while D.shopping[i] and D.shopping[i][3] == p do
            local it = D.shopping[i]
            local spec = needSpec(ctx, it[1], it[2], it[6])
            spec.lines[#spec.lines + 1] = { it[4], C.text, "small" }
            if it[5] ~= "" then spec.lines[#spec.lines + 1] = { it[5], C.muted, "small" } end
            spec.dim = ctx.done[p]
            if ctx.done[p] or spec.met then ready = ready + 1 end
            specs[#specs + 1] = spec
            i = i + 1
        end
        local right = (ctx.done[p] and "Done") or (not ctx.preview and ("%d of %d ready"):format(ready, #specs)) or nil
        y = y + sectionHead(y, W, ("Part %d"):format(p), D.parts[p].name, right, (ctx.done[p] or ready == #specs) and C.good or C.muted)
        y = y + grid(P.content, 0, y, W, specs, 250, 3) + 18
    end
    return y
end

local SET_NOTE = { handed = "Handed in", have = "You have it" }

local function setPage(ctx, W, which)
    local cls = T.Class()
    local b, y = banner(W, "Tier 0.5", which == "d1" and "Dungeon Set 1" or "Dungeon Set 2",
        which == "d1" and "The pieces each part upgrades. Keep spares in the bank: a hand-in takes every copy in your bags." or nil)
    b:SetHeight(y + 14)
    y = y + 14 + 14
    local src, listed = {}, {}
    for _, e in ipairs(D.d1[cls] or {}) do src[e[1]] = e end
    local function d1Spec(id, p, d2)
        local e = src[id]
        local spec = { id = id, name = itemName(id), tone = qualityTone(id), lines = {} }
        local st
        if p then st = pieceState(ctx, p, id, d2) elseif not ctx.preview then st = has(ctx, id) and "have" or "missing" end
        local note = SET_NOTE[st or ""]
        if note then spec.lines[1] = { note, C.good } end
        spec.grey = st == "missing"
        if e then
            spec.pill, spec.pillTone = e[2], e[2] == "BoE" and C.good or C.warn
            spec.lines[#spec.lines + 1] = { e[3] and (D.bosses[e[3]] or ("NPC " .. e[3])) or "Trash", C.text, "small" }
            spec.lines[#spec.lines + 1] = { e[4], C.muted, "small" }
        else
            spec.lines[#spec.lines + 1] = { "Not confirmed", C.muted, "small" }
        end
        return spec
    end
    local any = false
    for p, rows in ipairs(ctx.pieces) do
        local specs = {}
        for _, row in ipairs(rows) do
            if which == "d1" and row.d1 then
                listed[row.d1] = true
                specs[#specs + 1] = d1Spec(row.d1, p, row.d2)
            elseif which == "d2" and row.d2 then
                local spec = { id = row.d2, name = itemName(row.d2), tone = qualityTone(row.d2), lines = {} }
                local mine = earned(ctx, p, row.d2)
                if mine then
                    spec.lines[1] = { "Yours", C.good }
                    spec.met = true
                end
                spec.grey = mine == false
                if row.slot then spec.lines[#spec.lines + 1] = { "Replaces " .. itemName(row.d1), C.muted, "small" } end
                specs[#specs + 1] = spec
            end
        end
        if #specs > 0 then
            any = true
            y = y + sectionHead(y, W, ("Part %d"):format(p), D.parts[p].name, ctx.done[p] and "Done" or nil, C.good)
            y = y + grid(P.content, 0, y, W, specs, 250, 3) + 18
        end
    end
    if which == "d1" then
        -- pieces no hand-in asks for
        local specs = {}
        for _, e in ipairs(D.d1[cls] or {}) do if not listed[e[1]] then specs[#specs + 1] = d1Spec(e[1]) end end
        if #specs > 0 then
            any = true
            y = y + sectionHead(y, W, nil, "Other")
            y = y + grid(P.content, 0, y, W, specs, 250, 3) + 18
        end
    end
    if not any then y = y + put(P.content, 0, y, W, "Not confirmed for this class and side yet.", "small", C.muted) end
    return y
end

---------------------------------------------------------------- header and navigator

local function go(viewKey)
    state.view = viewKey
    T.scrollTo = nil
    T.Refresh()
end

-- a colour fading out to the right
local function wash(tex, c, alpha)
    if tex.SetGradient and CreateColor and pcall(tex.SetGradient, tex, "HORIZONTAL", CreateColor(c[1], c[2], c[3], alpha), CreateColor(c[1], c[2], c[3], 0)) then return end
    tex:SetColorTexture(c[1], c[2], c[3], alpha * 0.4)
end

local function setClassIcon(tex, class)
    local atlas = "classicon-" .. class:lower()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) and tex.SetAtlas then
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetAtlas(atlas)
        return
    end
    tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then tex:SetTexCoord(unpack(coords)) end
end

-- a class's icon as text, for menus and buttons
local function classIconText(class, size)
    local atlas = "classicon-" .. class:lower()
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) then return ("|A:%s:%d:%d|a"):format(atlas, size, size) end
    local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if not c then return "" end
    return ("|TInterface\\TargetingFrame\\UI-Classes-Circles:%d:%d:0:0:256:256:%d:%d:%d:%d|t"):format(size, size,
        math.floor(c[1] * 256 + 0.5), math.floor(c[2] * 256 + 0.5), math.floor(c[3] * 256 + 0.5), math.floor(c[4] * 256 + 0.5))
end
-- a class's icon and name, in its colour
local function classLabel(class, size)
    local icon = classIconText(class, size)
    return (icon ~= "" and (icon .. "  ") or "") .. FDJ.Paint(classTone(class), className(class))
end

-- the classes by name, each in its colour with its icon
local function classMenu(button)
    local list = {}
    for _, c in ipairs(CLASSES) do list[#list + 1] = c end
    table.sort(list, function(a, b) return className(a) < className(b) end)
    local items = {}
    for i, c in ipairs(list) do
        items[i] = { text = classLabel(c, 16), color = classTone(c), checked = T.Class() == c, onClick = function()
            state.class = c ~= myClass() and c or nil
            T.Refresh()
        end }
    end
    Kit.Menu(button, items, 180)
end

-- the call-out in the header: the step to do next, where it is, and buttons to point the way
local function buildCall(head)
    local call = CreateFrame("Button", nil, head)
    call.bg = call:CreateTexture(nil, "BACKGROUND")
    call.bg:SetAllPoints()
    addEdges(call)
    call.bar = call:CreateTexture(nil, "ARTWORK")
    call.bar:SetPoint("TOPLEFT")
    call.bar:SetPoint("BOTTOMLEFT")
    call.bar:SetWidth(3)
    call.eyebrow = Kit.Text(call, "tiny", C.accent)
    call.eyebrow:SetPoint("TOPLEFT", 16, -10)
    call.badge = Kit.Text(call, "tiny", C.muted)
    call.title = Kit.Text(call, "title", C.white)
    call.title:SetWordWrap(true)
    call.title:SetNonSpaceWrap(true)
    call.sub = Kit.Text(call, "small", C.text)
    call.sub:SetWordWrap(true)
    call.sub:SetNonSpaceWrap(true)
    call.spot = makeSpot(call)
    function call:Paint()
        local lit = self.hover and self.jump
        self.bg:SetColorTexture(RGB(C.accent, lit and 0.13 or 0.07))
        for _, t in ipairs(self.rim) do t:SetColorTexture(RGB(C.accent, lit and 0.7 or 0.4)) end
        self.bar:SetColorTexture(RGB(C.accent))
    end
    call:SetScript("OnClick", function(self) if self.jump then go(self.jump) end end)
    call:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
    call:SetScript("OnLeave", function(self) self.hover = nil self:Paint() end)
    return call
end

local function buildHead(view)
    local head = CreateFrame("Frame", nil, view)
    head:SetPoint("TOPLEFT", 0, 0)
    head:SetPoint("TOPRIGHT", 0, 0)
    head:SetHeight(180)
    head.bg = head:CreateTexture(nil, "BACKGROUND")
    head.bg:SetAllPoints()
    head.wash = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    head.wash:SetColorTexture(1, 1, 1, 1)
    head.wash:SetPoint("TOPLEFT", 1, -1)
    head.wash:SetPoint("BOTTOMLEFT", 1, 1)
    -- a soft glow behind the icon: the halo's lower right, so it starts at the band's corner and stays inside it
    head.halo = head:CreateTexture(nil, "BACKGROUND", nil, 2)
    head.halo:SetTexture(FDJ.Glyph("fc:stage-halo"))
    head.halo:SetBlendMode("ADD")
    head.halo:SetSize(142, 142)
    head.halo:SetPoint("TOPLEFT", 0, 0)
    head.halo:SetTexCoord(0.29, 1, 0.29, 1)
    addEdges(head)
    head.cap = head:CreateTexture(nil, "ARTWORK")
    head.cap:SetColorTexture(1, 1, 1, 1)
    head.cap:SetPoint("TOPLEFT")
    head.cap:SetHeight(2)
    -- the class in a frame of its own colour
    head.frame = CreateFrame("Frame", nil, head)
    head.frame:SetSize(52, 52)
    head.frame:SetPoint("TOPLEFT", 16, -16)
    head.frame.bg = head.frame:CreateTexture(nil, "BACKGROUND")
    head.frame.bg:SetAllPoints()
    head.frame.bg:SetColorTexture(0, 0, 0, 0.6)
    addEdges(head.frame)
    head.icon = head.frame:CreateTexture(nil, "ARTWORK")
    head.icon:SetPoint("TOPLEFT", 3, -3)
    head.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    head.eyebrow = Kit.Text(head, "tiny", C.accent)
    head.eyebrow:SetPoint("TOPLEFT", 82, -15)
    head.title = Kit.Text(head, "huge", C.white)
    head.title:SetPoint("TOPLEFT", 82, -29)
    head.title:SetText("Dungeon Set 2")
    head.who = Kit.Text(head, "small", C.muted)
    head.who:SetPoint("TOPLEFT", 82, -56)
    head.side = Kit.Segmented(head, { { "Alliance", FACTION_ALLIANCE or "Alliance" }, { "Horde", FACTION_HORDE or "Horde" } }, function(key)
        state.side = key ~= FDJ.Faction() and key or nil
        T.Refresh()
    end)
    head.side:SetSize(170, 24)
    head.class = Kit.Button(head, "", nil, 24, classMenu, "dropdown")
    -- what the chain still costs, large
    head.cost = CreateFrame("Frame", nil, head)
    head.cost.label = Kit.Text(head.cost, "tiny", C.muted)
    head.cost.figure = Kit.Text(head.cost, "large", C.white)
    head.cost.note = Kit.Text(head.cost, "tiny", C.dim)
    head.preview = Kit.Pill(view)
    head.preview:SetFrameLevel(head:GetFrameLevel() + 5)
    head.call = buildCall(head)
    -- overall progress: one bar per part, as long as the part has steps
    head.done = Kit.Text(head, "small", C.text)
    head.got = Kit.Text(head, "tiny", C.muted, "RIGHT")
    head.segs = {}
    for p in ipairs(D.parts) do
        local seg = makeBar(head, 6, "Button")
        seg:SetHitRectInsets(0, 0, -6, -6)
        seg:SetScript("OnClick", function() go("part" .. p) end)
        seg:SetScript("OnEnter", function(self) self.lit = true self.track:SetColorTexture(1, 1, 1, 0.16) end)
        seg:SetScript("OnLeave", function(self) self.lit = nil self.track:SetColorTexture(1, 1, 1, 0.08) end)
        head.segs[p] = seg
    end
    return head
end

-- where a step sends you: the place it names once the quest is in your log, its giver before that
local function stepSpot(step, st)
    local g = step.giverSpot and (D.giver[T.Side()] or D.giver.Alliance)
    local pl = step.places and step.places[1]
    if pl and (st == "log" or not g) then return pl[1], pl[2], pl[3], pl[4] end
    if g then return g.npc, g.zone, g.x, g.y, g.where end
end

-- what the call-out says: the next step, or why there isn't one to show
local function nextUp(ctx)
    if ctx.preview then
        return { eyebrow = "Preview", title = "Looking at another class or side", sub = "Nothing is checked against this character." }
    end
    if (UnitLevel("player") or 0) < D.level then
        return { eyebrow = ("Level %d"):format(D.level), title = ("The chain starts at level %d"):format(D.level), sub = "Bring the Dungeon Set 1 bracers." }
    end
    if not ctx.cp then return { eyebrow = "Complete", title = "Every part is done." } end
    local step, st = D.parts[ctx.cp].steps[ctx.cs], ctx.prog[ctx.cp][ctx.cs]
    local info = { eyebrow = st == "log" and "In your log" or "Next", title = stepTitle(step), jump = "part" .. ctx.cp,
        badge = ("Part %d  ·  step %d of %d"):format(ctx.cp, ctx.cs, #D.parts[ctx.cp].steps) }
    info.name, info.zone, info.px, info.py, info.detail = stepSpot(step, st)
    if not info.zone then info.sub = stepMeta(step) end
    return info
end

local function layoutCall(ctx, x, y, w)
    local call = P.head.call
    local info = nextUp(ctx)
    call.jump = info.jump
    call:ClearAllPoints()
    call:SetPoint("TOPLEFT", x, -y)
    call:SetWidth(w)
    local inner = w - 30
    call.eyebrow:SetText(caps(info.eyebrow))
    call.badge:SetText(info.badge or "")
    call.badge:ClearAllPoints()
    local ty = 26
    -- the badge sits beside the label while both fit on one line, under it when not
    if info.badge and natural(call.eyebrow) + natural(call.badge) + 16 <= inner then
        call.badge:SetPoint("TOPRIGHT", -14, -10)
    elseif info.badge then
        call.badge:SetPoint("TOPLEFT", 16, -25)
        ty = 41
    end
    call.title:ClearAllPoints()
    call.title:SetPoint("TOPLEFT", 16, -ty)
    ty = ty + setText(call.title, info.title, inner)
    call.sub:ClearAllPoints()
    call.spot:Hide()
    if info.zone then
        local m, sx, sy = spotOf(info.zone, info.px, info.py)
        local lead = m and 52 or 0
        if m then
            call.spot.m, call.spot.x, call.spot.y, call.spot.label = m, sx, sy, info.name
            call.spot:ClearAllPoints()
            call.spot:SetPoint("TOPLEFT", 14, -(ty + 7))
            call.spot:Show()
        end
        call.sub:SetTone(C.text)
        call.sub:SetPoint("TOPLEFT", 16 + lead, -(ty + 12))
        local sh = setText(call.sub, placeText(info.name, info.zone, info.px, info.py, info.detail), inner - lead)
        ty = ty + 7 + math.max(m and 22 or 0, sh + 10)
    elseif info.sub then
        call.sub:SetTone(C.muted)
        call.sub:SetPoint("TOPLEFT", 16, -(ty + 5))
        ty = ty + 5 + setText(call.sub, info.sub, inner)
    else
        call.sub:SetText("")
    end
    call:SetHeight(ty + 12)
    call:Paint()
    return ty + 12
end

-- the chain's cost, large: beside the controls when there is room, under them when not, else on a row
-- of its own. Returns where the rows under it start.
local function layoutCost(ctx, hw, textW, ctrlW, wide, y)
    local head = P.head
    local f = head.cost
    local c = costs(ctx)
    if not ctx.preview and c.left == 0 and c.unknown == 0 then
        f:Hide()
        return y
    end
    f:Show()
    f.label:SetText(caps(ctx.preview and "Total cost" or "Still to pay"))
    f.figure:SetText(Addon.Money and Addon.Money(c.left, 14, nil, true) or money(c.left))
    f.note:SetText(c.unknown > 0 and "Some prices unknown" or "")
    local lh = math.ceil(f.label:GetStringHeight())
    local fh = math.ceil(f.figure:GetStringHeight())
    local nh = c.unknown > 0 and math.ceil(f.note:GetStringHeight()) or 0
    local w = math.max(natural(f.label), natural(f.figure), c.unknown > 0 and natural(f.note) or 0)
    local h = lh + 2 + fh + (nh > 0 and (2 + nh) or 0)
    f:SetSize(w, h)
    f:ClearAllPoints()
    local right = true
    if wide and 82 + textW + 24 + w + 24 + ctrlW + 16 <= hw then
        f:SetPoint("TOPRIGHT", head, "TOPLEFT", hw - 16 - ctrlW - 24, -12)
    elseif wide and 82 + textW + 24 + w + 16 <= hw then
        f:SetPoint("TOPRIGHT", head, "TOPLEFT", hw - 16, -50)
        y = math.max(y, 50 + h + 12)
    else
        f:SetPoint("TOPLEFT", head, "TOPLEFT", 16, -y)
        y = y + h + 12
        right = false
    end
    local at = right and "TOPRIGHT" or "TOPLEFT"
    for i, fs in ipairs({ f.label, f.figure, f.note }) do
        fs:ClearAllPoints()
        fs:SetJustifyH(right and "RIGHT" or "LEFT")
        fs:SetPoint(at, f, at, 0, -(i == 1 and 0 or i == 2 and (lh + 2) or (lh + 2 + fh + 2)))
    end
    return y
end

-- the header band: class and set, the step to do next, the set's eight pieces lit as you earn them, and
-- how far along you are
local function layoutHead(ctx, hw)
    local head = P.head
    local cls = T.Class()
    local tone = classTone(cls)
    head.bg:SetColorTexture(RGB(C.shadow, 0.3))
    for _, t in ipairs(head.rim) do t:SetColorTexture(RGB(C.borderDim, 0.8)) end
    wash(head.wash, tone, 0.2)
    head.wash:SetWidth(math.floor(hw * 0.62))
    wash(head.cap, tone, 0.95)
    head.cap:SetWidth(math.floor(hw * 0.5))
    head.halo:SetVertexColor(tone[1], tone[2], tone[3], 0.3)
    for _, t in ipairs(head.frame.rim) do t:SetColorTexture(tone[1], tone[2], tone[3], 0.95) end
    setClassIcon(head.icon, cls)
    head.eyebrow:SetText(caps("Exploration") .. "  ·  " .. caps("Tier 0.5"))
    head.who:SetText(FDJ.Paint(tone, className(cls)) .. "  ·  " .. (T.Side() == "Horde" and (FACTION_HORDE or "Horde") or (FACTION_ALLIANCE or "Alliance")))
    head.side:Select(T.Side(), true)
    head.class:SetLabel(classLabel(cls, 14))
    head.preview:Set(ctx.preview and "Preview" or nil, C.warn)
    -- the class button's width from its label, in case its own resize hasn't happened yet
    local classW = math.max(math.ceil(head.class:GetWidth() or 0), natural(head.class.label) + 44)
    head.class:SetWidth(classW)
    local ctrlW = 170 + 10 + classW + (ctx.preview and (math.ceil(head.preview:GetWidth()) + 10) or 0)
    -- the class and side controls sit at the right while there is room, and under the title when not
    local textW = math.max(natural(head.eyebrow), natural(head.title), natural(head.who))
    local wide = 82 + textW + 24 + ctrlW + 16 <= hw
    local y = 84
    head.side:ClearAllPoints()
    head.class:ClearAllPoints()
    head.preview:ClearAllPoints()
    if wide then
        head.side:SetPoint("TOPRIGHT", -16, -16)
        head.class:SetPoint("RIGHT", head.side, "LEFT", -10, 0)
        head.preview:SetPoint("RIGHT", head.class, "LEFT", -10, 0)
    else
        head.side:SetPoint("TOPLEFT", 16, -y)
        head.class:SetPoint("LEFT", head.side, "RIGHT", 10, 0)
        head.preview:SetPoint("LEFT", head.class, "RIGHT", 10, 0)
        y = y + 24 + 12
    end
    y = layoutCost(ctx, hw, textW, ctrlW, wide, y)

    -- the call-out at the left, the set and the progress at the right; one under the other when narrow
    local n, groups = 0, 0
    for _, rows in ipairs(ctx.pieces) do
        local any = false
        for _, row in ipairs(rows) do if row.d2 then n, any = n + 1, true end end
        if any then groups = groups + 1 end
    end
    local gaps = n > 0 and ((n - groups) * 4 + (groups - 1) * 14) or 0
    -- the pieces shrink to fit the band when it is narrow
    local size = HERO
    if n > 0 and n * size + gaps > hw - 32 then size = math.max(18, math.floor((hw - 32 - gaps) / n)) end
    local stripW = n > 0 and (n * size + gaps) or 0
    local rightW = math.max(stripW, 300)
    local rightH = (n > 0 and (size + 12) or 0) + 24
    local two = hw - 32 - rightW - 24 >= 320
    local callH = layoutCall(ctx, 16, y, two and (hw - 32 - rightW - 24) or (hw - 32))
    local rx, ry = hw - 16 - rightW, y + math.max(0, math.floor((callH - rightH) / 2))
    if not two then rx, ry, rightW = 16, y + callH + 14, hw - 32 end

    local x, got = rx, 0
    for p, rows in ipairs(ctx.pieces) do
        local any = false
        for _, row in ipairs(rows) do
            if row.d2 then
                local mine = earned(ctx, p, row.d2)
                local t = tile(head, x, ry, row.d2, size, mine == false, mine)
                t.jump = "part" .. p
                x = x + size + 4
                if mine then got = got + 1 end
                any = true
            end
        end
        if any then x = x + 10 end
    end

    local done, total = 0, 0
    for p in ipairs(D.parts) do
        local d, t = T.PartCount(ctx.prog, p)
        done, total = done + d, total + t
    end
    local py = ry + (n > 0 and (size + 12) or 0)
    head.done:SetText(ctx.preview and stepsText(total) or ("%d of %d steps done"):format(done, total))
    head.done:ClearAllPoints()
    head.done:SetPoint("TOPLEFT", rx, -py)
    head.got:SetText(ctx.preview and ("%d pieces"):format(n) or ("%d of %d pieces"):format(got, n))
    head.got:ClearAllPoints()
    head.got:SetPoint("TOPRIGHT", head, "TOPLEFT", rx + rightW, -(py + 2))
    head.got:SetShown(n > 0 and natural(head.done) + natural(head.got) + 12 <= rightW)
    local sx = rx
    for p, part in ipairs(D.parts) do
        local seg = head.segs[p]
        local w = p == #D.parts and (rx + rightW - sx) or math.max(8, math.floor((rightW - 3 * (#D.parts - 1)) * #part.steps / total))
        local d, t = T.PartCount(ctx.prog, p)
        seg:ClearAllPoints()
        seg:SetPoint("TOPLEFT", sx, -(py + 18))
        setBar(seg, w, d / t, ctx.done[p] and C.good or C.accent)
        sx = sx + w + 3
    end
    head:SetHeight(math.max(y + callH, ry + rightH) + 16)
    return hw
end

local function buildNav(view)
    local nav = Kit.Scroller(view)
    nav.rows = {}
    local defs = {}
    for p, part in ipairs(D.parts) do defs[#defs + 1] = { key = "part" .. p, label = part.name, part = p } end
    defs[#defs + 1] = { key = "shopping", label = "Shopping list" }
    defs[#defs + 1] = { key = "d1", label = "Dungeon Set 1" }
    defs[#defs + 1] = { key = "d2", label = "Dungeon Set 2" }
    for i, n in ipairs(defs) do
        local b = CreateFrame("Button", nil, nav.content)
        b.def = n
        b.bg = b:CreateTexture(nil, "BACKGROUND")
        b.bg:SetAllPoints()
        addEdges(b)
        b.bar = b:CreateTexture(nil, "ARTWORK")
        b.bar:SetPoint("TOPLEFT")
        b.bar:SetPoint("BOTTOMLEFT")
        b.bar:SetWidth(2)
        b.label = Kit.Text(b, n.part and "normal" or "small", C.text)
        b.label:SetWordWrap(true)
        b.label:SetNonSpaceWrap(true)
        b.count = Kit.Text(b, "tiny", C.muted, "RIGHT")
        if n.part then
            b.tag = Kit.Text(b, "tiny", C.muted)
            b.tag:SetPoint("TOPLEFT", 12, -9)
            b.meter = makeBar(b, 4)
        end
        b:SetScript("OnClick", function(self) go(self.def.key) end)
        b:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = nil self:Paint() end)
        function b:Paint()
            local active = state.view == self.def.key
            local card = self.def.part
            self.bg:SetColorTexture(1, 1, 1, (active and 0.075) or (self.hover and 0.05) or (card and 0.028) or 0)
            for _, t in ipairs(self.rim) do
                t:SetColorTexture(RGB(active and C.accent or C.borderDim, (active and 0.55) or (card and 0.6) or 0))
            end
            self.bar:SetColorTexture(RGB(C.accent, active and 1 or 0))
            self.label:SetTone((active or card) and C.white or C.text)
        end
        nav.rows[i] = b
    end
    return nav
end

-- how many of the hand-ins on the shopping list, and of each set's pieces, are covered
local function tallies(ctx)
    local out = { shopping = { 0, #D.shopping }, d1 = { 0, 0 }, d2 = { 0, 0 } }
    for _, it in ipairs(D.shopping) do
        if ctx.done[it[3]] or (count(ctx, it[1]) or 0) >= it[2] then out.shopping[1] = out.shopping[1] + 1 end
    end
    for p, rows in ipairs(ctx.pieces) do
        for _, row in ipairs(rows) do
            if row.d1 then
                out.d1[2] = out.d1[2] + 1
                if pieceState(ctx, p, row.d1, row.d2) ~= "missing" then out.d1[1] = out.d1[1] + 1 end
            end
            if row.d2 then
                out.d2[2] = out.d2[2] + 1
                if earned(ctx, p, row.d2) then out.d2[1] = out.d2[1] + 1 end
            end
        end
    end
    return out
end

-- the navigator: a card per part with its progress, then the lists
local function layoutNav(ctx, navW)
    local nav = P.nav
    local w = navW - 12
    local tally = tallies(ctx)
    local y = 0
    for _, b in ipairs(nav.rows) do
        local n = b.def
        local h
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 0, -y)
        b:SetWidth(w)
        b.count:ClearAllPoints()
        b.label:ClearAllPoints()
        if n.part then
            local done, total = T.PartCount(ctx.prog, n.part)
            local finished = ctx.done[n.part]
            b.tag:SetText(("Part %d"):format(n.part))
            b.tag:SetTone(ctx.cp == n.part and not ctx.preview and C.accent or C.muted)
            b.count:SetText(ctx.preview and stepsText(total) or (finished and "Done") or ("%d / %d"):format(done, total))
            b.count:SetTone(finished and C.good or C.muted)
            b.count:SetPoint("TOPRIGHT", -10, -9)
            b.label:SetPoint("TOPLEFT", 12, -24)
            local lh = setText(b.label, n.label, w - 24)
            b.meter:ClearAllPoints()
            b.meter:SetPoint("TOPLEFT", 12, -(24 + lh + 9))
            setBar(b.meter, w - 24, done / total, finished and C.good or C.accent)
            h = 24 + lh + 9 + 4 + 12
        else
            local t = tally[n.key]
            local cnt = (not ctx.preview and t[2] > 0) and ("%d / %d"):format(t[1], t[2]) or ""
            b.count:SetText(cnt)
            b.count:SetTone(cnt ~= "" and t[1] == t[2] and C.good or C.muted)
            b.count:SetPoint("TOPRIGHT", -10, -9)
            b.label:SetPoint("TOPLEFT", 12, -8)
            h = setText(b.label, n.label, w - 24 - (cnt ~= "" and (natural(b.count) + 8) or 0)) + 16
        end
        b:SetHeight(h)
        b:Paint()
        y = y + h + (n.part and 6 or 2)
        if n.key == "part" .. #D.parts then y = y + 10 end
    end
    nav.content:SetWidth(w)
    nav:SetContentHeight(y)
end

---------------------------------------------------------------- the page

local function buildPools()
    P.boxes = pool(makeBox, resetBox)
    P.texts = pool(function(parent)
        local fs = Kit.Text(parent, "small", C.text)
        fs:SetWordWrap(true)
        fs:SetNonSpaceWrap(true)
        return fs
    end)
    P.tiles = pool(function(parent)
        local t = Kit.ItemIcon(parent, TILE)
        -- a piece in the header opens its part
        t:HookScript("OnClick", function(self, button)
            if self.jump and button == "LeftButton" and not IsModifiedClick() then go(self.jump) end
        end)
        return t
    end, resetTile)
    P.pills = pool(function(parent) return Kit.Pill(parent) end)
    P.lines = pool(function(parent) return parent:CreateTexture(nil, "ARTWORK") end)
    -- rules under headings: one screen pixel tall at any scale
    P.hairs = pool(function(parent)
        local t = parent:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(RGB(C.borderDim, 0.7))
        t:SetHeight(1)
        if Addon.UIKit and Addon.UIKit.PixelLine then Addon.UIKit.PixelLine(t, false) end
        return t
    end, function(t) t:SetColorTexture(RGB(C.borderDim, 0.7)) end)
    P.bars = pool(function(parent) return makeBar(parent, 4) end)
    P.nodes = pool(makeNode)
    P.arrows = pool(function(parent) return Kit.Glyph(parent, "fc:icon-chevron-right", 12, C.dim) end)
    P.marks = pool(function(parent)
        local t = parent:CreateTexture(nil, "OVERLAY")
        t:SetTexture(TICK)
        t:SetSize(14, 14)
        return t
    end)
    P.spots = pool(makeSpot)
end
local function resetPools()
    for _, key in ipairs({ "boxes", "texts", "tiles", "pills", "lines", "hairs", "bars", "nodes", "arrows", "marks", "spots" }) do P[key]:Reset() end
end

function Addon.CreateTier05Page(page)
    if not D then return end
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)
    T.view = view
    P.view = view

    P.head = buildHead(view)
    P.nav = buildNav(view)
    P.nav:SetPoint("TOPLEFT", P.head, "BOTTOMLEFT", 0, -12)
    P.nav:SetPoint("BOTTOMLEFT", 0, 0)
    local scroll = Kit.Scroller(view)
    scroll:SetPoint("TOPLEFT", P.nav, "TOPRIGHT", 12, 0)
    scroll:SetPoint("BOTTOMRIGHT", -4, 0)
    P.scroll, P.content = scroll, scroll.content
    P.ruler = Kit.Text(scroll.content, "small", C.text)
    P.ruler:Hide()
    buildPools()

    local function pageWidth()
        local w = view:GetWidth()
        if not (w and w > 1) then w = page:GetWidth() end
        if not (w and w > 1) then w = 900 end
        return math.floor(w)
    end

    function T.Refresh()
        if not view:IsVisible() then T.dirty = true return end
        T.dirty = nil
        local ctx = context()
        if not state.view then state.view = "part" .. (ctx.cp or 1) end
        resetPools()
        -- every width comes from the page's own width now: the frames inside it may not have caught up
        -- with a resize yet
        local hw = pageWidth()
        layoutHead(ctx, hw)
        local navW = hw < 720 and 190 or 232
        P.nav:SetWidth(navW)
        layoutNav(ctx, navW)
        local content = P.content
        -- the scroller runs from 12 past the navigator to 4 short of the right edge; 14 more for its bar
        local W = math.max(300, hw - navW - 12 - 4 - 14)
        content:SetWidth(W)
        local h, currentY
        local v = state.view
        if v:sub(1, 4) == "part" then h, currentY = partPage(ctx, tonumber(v:sub(5)), W)
        elseif v == "shopping" then h = shoppingPage(ctx, W)
        else h = setPage(ctx, W, v) end
        content:SetHeight(math.max(1, h + 10))
        if scroll.Bar then scroll:Bar() end
        if T.scrollTo ~= v then
            T.scrollTo = v
            local target = currentY and math.max(0, currentY - 20) or 0
            if scroll.SetVerticalScroll then scroll:SetVerticalScroll(math.min(target, math.max(0, content:GetHeight() - scroll:GetHeight()))) end
            if scroll.Bar then scroll:Bar() end
        end
    end

    view:SetScript("OnShow", function() T.Refresh() end)
    -- while the window is dragged to a new size: at most one layout a frame, and one more once it stops
    local nextFrame = CreateFrame("Frame", nil, view)
    nextFrame:Hide()
    nextFrame:SetScript("OnUpdate", function(self)
        self:Hide()
        T.Refresh()
    end)
    local sizeStamp = 0
    view:SetScript("OnSizeChanged", function()
        if not view:IsVisible() then T.dirty = true return end
        nextFrame:Show()
        sizeStamp = sizeStamp + 1
        local stamp = sizeStamp
        C_Timer.After(0.25, function()
            if stamp == sizeStamp and view:IsVisible() then T.Refresh() end
        end)
    end)
    local ev = CreateFrame("Frame", nil, view)
    for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED", "GET_ITEM_INFO_RECEIVED", "PLAYER_MONEY", "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    local pending = false
    local function soon()
        if pending or not view:IsVisible() then T.dirty = true return end
        pending = true
        C_Timer.After(0.5, function() pending = false T.Refresh() end)
    end
    ev:SetScript("OnEvent", soon)
    -- colours set here by hand follow a change of theme
    Kit.OnRepaint(soon)
    if view:IsVisible() then T.Refresh() end
    return view
end
