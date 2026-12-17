local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Book = FDJ.QuestBook
local Quests = FDJ.Quests
local Party = FDJ.Party
local Pins = FDJ.Pins

local QuestList = {}
QuestList.__index = QuestList
FDJ.QuestList = QuestList

local ORDER = { ready = 1, active = 2, open = 3, chain = 3, low = 4, done = 5, faction = 6, unknown = 7 }
local CHIP = { done = C.good, ready = C.warn, active = { 0.45, 0.78, 1 }, missing = C.bad, unknown = C.dim }

-- the quests the list shows for a dungeon: chains fold to one row, repeats of the same quest fold together.
-- Returns the shown quest ids, the status of every quest, and the extra XP folded into each row.
function Quests.Shown(d)
    local list = Quests.ForDungeon(d)
    local status = {}
    for _, qid in ipairs(list) do status[qid] = Quests.Status(qid) end
    local listed = {}
    for _, qid in ipairs(list) do listed[qid] = true end
    local extraXP = {}
    local shown = {}
    local folded = {}
    -- a chain shows as one row, with the earlier quests as its steps. Each earlier quest that's also
    -- listed for this dungeon belongs to the longest chain holding it.
    local owner = {}
    for _, qid in ipairs(list) do
        local chain = FDJ.QuestChains and FDJ.QuestChains[qid]
        for _, sid in ipairs(chain or {}) do
            if listed[sid] and sid ~= qid then
                local cur = owner[sid]
                if not cur or #(FDJ.QuestChains[qid] or {}) > #(FDJ.QuestChains[cur] or {}) then owner[sid] = qid end
            end
        end
    end
    -- one row per chain, the last quest; an earlier one that's in your log also keeps its own row
    local groups, rowOf = {}, {}
    for sid, qid in pairs(owner) do
        local hops = 0
        while owner[qid] and owner[qid] ~= sid and hops < 20 do qid, hops = owner[qid], hops + 1 end
        groups[qid] = groups[qid] or { qid }
        table.insert(groups[qid], sid)
    end
    for _, members in pairs(groups) do
        local show = members[1]
        if status[show] == "done" or status[show] == "faction" or status[show] == "unknown" then
            for _, m in ipairs(members) do
                if status[m] == "active" or status[m] == "ready" then show = m break end
            end
        end
        for _, m in ipairs(members) do
            -- an earlier quest of the chain that's in your log is a quest for this dungeon too:
            -- it keeps its own row (and its own XP), and the chain's row shows it as the step you're on
            rowOf[m] = show
            if m ~= show and not (status[m] == "active" or status[m] == "ready") then
                folded[m] = true
                local extra = status[m] ~= "done" and Quests.XP(m)
                if extra then extraXP[show] = (extraXP[show] or 0) + extra end
            end
        end
    end
    for _, qid in ipairs(list) do
        local step = (status[qid] == "chain" or status[qid] == "low") and Quests.Step(qid)
        if step and listed[step.qid] and step.qid ~= qid and not step.inLog and not folded[step.qid] then
            folded[step.qid] = true
            local extra = status[step.qid] ~= "done" and Quests.XP(step.qid)
            if extra then extraXP[qid] = (extraXP[qid] or 0) + extra end
        end
    end
    -- quests offered once another is handed in ride on that quest's row, with their XP and rewards
    local follow = {}
    for _, qid in ipairs(list) do
        local ups = FDJ.QuestFollowUps and FDJ.QuestFollowUps[qid]
        local row = rowOf[qid] or qid
        if folded[row] then row = qid end
        for _, f in ipairs(ups or {}) do
            local sf = status[f]
            local busy = sf == "active" or sf == "ready"
            local waiting = status[qid] == "done" and sf ~= "done"
            if listed[f] and f ~= row and not folded[f] and not busy and not waiting then
                folded[f] = true
                local extra = sf ~= "done" and Quests.XP(f)
                if extra then extraXP[row] = (extraXP[row] or 0) + extra end
                follow[row] = follow[row] or {}
                table.insert(follow[row], f)
            end
        end
    end
    Quests.Follow = follow
    local twin = {}
    for _, qid in ipairs(list) do
        local q = Book[qid]
        if not folded[qid] and q and status[qid] ~= "done" then
            local k = (q.t or "") .. "\0" .. (q.by or "")
            local other = twin[k]
            if not other then
                twin[k] = qid
            else
                local keep = (Quests.XP(qid) and not Quests.XP(other)) and qid or other
                folded[keep == qid and other or qid] = true
                twin[k] = keep
            end
        end
    end
    for _, qid in ipairs(list) do if not folded[qid] then shown[#shown + 1] = qid end end
    list = shown
    return shown, status, extraXP, Quests.ForDungeon(d)
end

-- a row's rewards: its own, then those of the quests that follow it
function Quests.Gives(qid)
    local q = Book[qid] or {}
    local ups = Quests.Follow and Quests.Follow[qid]
    if not ups then return q.gives end
    local out, seen = {}, {}
    for _, id in ipairs(q.gives or {}) do if not seen[id] then seen[id] = true out[#out + 1] = id end end
    for _, f in ipairs(ups) do
        for _, id in ipairs((Book[f] or {}).gives or {}) do if not seen[id] then seen[id] = true out[#out + 1] = id end end
    end
    return out
end

-- the game's quest difficulty colour for the quest's level, when it has one
local function difficulty(q) return Kit.Difficulty(q.lv) end
local function levelColor(q) return difficulty(q) or C.text end

function QuestList.New(parent, compact)
    local self = setmetatable({}, QuestList)
    self.compact = compact
    self.open = {}
    local frame = CreateFrame("Frame", nil, parent)
    self.frame = frame

    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(28)
    self.bar = bar

    local function plan()
        if self.dungeon then Pins.PlanPickup(self.dungeon) end
    end
    local sync = Kit.IconButton(bar, "fc:icon-reset", 26, L.SYNC_TIP, function() Party.Request() end)
    sync:SetPoint("RIGHT", 0, 0)
    sync:SetShown(compact and true or false)
    local pick
    if compact then
        pick = Kit.IconButton(bar, "ui-route", 26, L.PLAN_TIP, plan)
    else
        pick = Kit.Button(bar, L.PLAN_BUTTON, nil, 24, plan, "primary", "ui-route")
        pick.tip = L.PLAN_TIP
    end
    if compact then pick:SetPoint("RIGHT", sync, "LEFT", -8, 0) else pick:SetPoint("RIGHT", 0, 0) end
    self.sync, self.pick = sync, pick

    local done = Kit.Check(bar, L.HIDE_DONE, function() return FDJ:Option("hideDone") end,
        function(v) FDJ:SetOption("hideDone", v) self:Refresh() end)
    done:SetPoint("LEFT", 0, 0)
    self.checks = { done }
    if not compact then self:MakeXPBar() end

    local scroll = Kit.Scroller(frame)
    scroll:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    self.scroll = scroll
    Kit.Line(bar, "BOTTOM", C.borderDim, 0.8)

    self.empty = Kit.Text(scroll, "normal", C.muted, "CENTER")
    self.empty:SetPoint("TOP", 0, -40)
    self.empty:SetText(L.NO_QUESTS)

    self.rows = Kit.Pool(function() return self:MakeRow() end)
    self.heads = Kit.Pool(function()
        local h = CreateFrame("Frame", nil, self.scroll.content)
        h:SetHeight(26)
        h.text = Kit.Section(h, "")
        h.text:SetPoint("BOTTOMLEFT", 2, 8)
        h.count = Kit.Text(h, "tiny", C.dim, "LEFT")
        h.count:SetPoint("LEFT", h.text, "RIGHT", 6, 0)
        local UK = Addon.UIKit
        if UK and UK.Rule then
            h.rule = UK.Rule(h)
            h.rule:SetPoint("BOTTOMLEFT", 2, 3)
            h.rule:SetWidth(UK.RULE_W or 140)
        end
        return h
    end)

    local viewKey = "questlist" .. tostring(self)
    local function refresh()
        if frame:IsVisible() then FDJ.Stagger(viewKey, function() if frame:IsVisible() then self:Refresh() end end) end
    end
    for _, event in ipairs({ "FDJ_QUESTS", "FDJ_PARTY", "FDJ_PINS", "FDJ_SPOTS", "FDJ_OPTION" }) do FDJ:On(event, refresh) end
    -- an ordinary XP gain only moves the journal's XP bar; levelling up comes through FDJ_QUESTS as a full refresh
    FDJ:On("PLAYER_XP_UPDATE", function()
        if self.xpbar and self.lastList and frame:IsVisible() then self:PaintXPBar(self.lastList, self.lastStatus) end
    end)
    -- each list keeps its own key, so one visible list can't swallow another's item refresh
    local itemKey = "questlist-items" .. tostring(self)
    FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if ok ~= false and frame:IsVisible() then FDJ.Debounce(itemKey, 0.4, refresh) end
    end)
    frame:SetScript("OnShow", function() self:Refresh() end)
    return self
end

function QuestList:SetDungeon(d)
    if self.pick then self.pick:SetShown(not (d and d.raid)) end
    if self.dungeon ~= d then
        self.dungeon = d
        self.open = {}
        self.scroll:To(0)
    end
    if self.frame:IsVisible() then self:Refresh() end
end

local function tileList(parent)
    local list = CreateFrame("Frame", nil, parent)
    list.title = Kit.Section(list, "")
    list.title:SetPoint("TOPLEFT", 0, 0)
    list.tiles = {}
    function list:Set(label, items)
        if not items or #items == 0 then
            self:Hide()
            return 0
        end
        self.title:SetText(label)
        for i, itemID in ipairs(items) do
            local b = self.tiles[i]
            if not b then
                b = Kit.ItemIcon(self, 30)
                self.tiles[i] = b
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", (i - 1) * 34, -16)
            b:SetItem(itemID)
            b:Show()
        end
        for i = #items + 1, #self.tiles do self.tiles[i]:Hide() end
        self:SetSize(math.max(60, #items * 34), 48)
        self:Show()
        return 48
    end
    return list
end

local function fact(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(32)
    f.label = Kit.Text(f, "tiny", C.muted)
    f.label:SetPoint("TOPLEFT", 0, 0)
    f.value = Kit.Text(f, "small", C.text)
    f.value:SetPoint("TOPLEFT", f.label, "BOTTOMLEFT", 0, -4)
    f.value:SetPoint("RIGHT", -4, 0)
    return f
end

local OBJ_BAR = 90
local function objective(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(18)
    f.count = Kit.Text(f, "small", C.muted, "RIGHT")
    f.count:SetPoint("RIGHT", 0, 0)
    f.count:SetWidth(46)
    f.track = f:CreateTexture(nil, "ARTWORK")
    f.track:SetSize(OBJ_BAR, 4)
    f.track:SetPoint("RIGHT", f.count, "LEFT", -8, 0)
    f.track:SetColorTexture(1, 1, 1, 0.08)
    f.fill = f:CreateTexture(nil, "OVERLAY")
    f.fill:SetPoint("LEFT", f.track, "LEFT", 0, 0)
    f.fill:SetHeight(4)
    f.text = Kit.Text(f, "small", C.text)
    f.text:SetPoint("LEFT", 0, 0)
    f.text:SetPoint("RIGHT", f.track, "LEFT", -12, 0)
    return f
end

function QuestList:MakeRow()
    local content = self.scroll.content
    local row = CreateFrame("Frame", nil, content)
    local head = Kit.Row(row, self.compact and 44 or 54)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    row.head = head

    row.accent = head:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT", 0, -8)
    row.accent:SetPoint("BOTTOMLEFT", 0, 8)
    row.accent:SetWidth(2)

    row.icon = head:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(self.compact and 13 or 16, self.compact and 13 or 16)
    row.icon:SetPoint("TOPLEFT", self.compact and 13 or 12, self.compact and -9 or -9)

    row.pin = CreateFrame("Button", nil, head)
    row.pin:SetSize(self.compact and 20 or 28, self.compact and 18 or 22)
    row.pin:SetPoint("BOTTOMRIGHT", -6, self.compact and 4 or 5)
    row.pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.pin.on = Kit.Fill(row.pin, C.amber, 0, "BACKGROUND", 1)
    row.pin.edge = Kit.Edge(row.pin, C.amber, 0)
    row.pin.hl = Kit.Fill(row.pin, C.buttonHover, 0, "BACKGROUND", 2)
    row.pin.icon = Kit.PinIcon(row.pin, self.compact and 15 or 22)
    row.pin.icon:SetPoint("CENTER")
    row.pin:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 1))
        Kit.CancelHover(self, true)
        local pinned = Pins.Has(row.qid)
        Kit.Tip(self, pinned and L.PINNED or L.PIN, pinned and L.PINNED_TIP or (Quests.Spot(row.qid) and L.PIN_TIP or L.PIN_PLACE_TIP))
    end)
    row.pin:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 0))
        Kit.CancelHover(self, false)
        Kit.HideTip()
    end)
    row.pin:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            Pins.BeginPlacing(row.qid)
        else
            Pins.Toggle(row.qid)
        end
    end)

    row.way = Kit.WaypointButton(head, self.compact and 18 or 22, function()
        local spot = row.qid and Quests.Spot(row.qid)
        if spot and spot.m and spot.x then return spot.m, spot.x, spot.y, Quests.Title(row.qid) end
    end)
    row.way:SetPoint("RIGHT", row.pin, "LEFT", -2, 0)
    row.way.tipTitle = "Add a Fojji Waypoint to the Map for the Quest Giver"
    row.way:Hide()
    row.sharePin = Kit.IconButton(head, "fc:icon-gossip", 22, L.SHARE_PIN, function()
        Pins.Share(row.qid, IsShiftKeyDown())
    end)
    row.sharePin.tipBody = L.SHARE_PIN_TIP
    row.sharePin:SetPoint("RIGHT", row.way, "LEFT", -1, 0)
    row.sharePin:Hide()

    row.share = Kit.Button(head, L.SHARE, nil, 20, function() Quests.Share(row.shareQid or row.qid) end)
    row.share.tip = L.SHARE
    row.share.tipBody = L.SHARE_TIP
    row.share:Hide()

    row.party = CreateFrame("Button", nil, head)
    row.party:SetSize(42, 22)
    row.party:SetPoint("RIGHT", row.pin, "LEFT", -2, 0)
    row.party.hl = Kit.Fill(row.party, C.buttonHover, 0, "BACKGROUND", 2)
    row.party.icon = Kit.Glyph(row.party, "ui-party", self.compact and 14 or 17, C.info)
    row.party.icon:SetPoint("LEFT", 5, 0)
    row.party.count = Kit.Text(row.party, self.compact and 10 or "normal", C.dim)
    row.party.count:SetPoint("LEFT", row.party.icon, "RIGHT", 5, 0)
    row.party:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 1))
        local lines = {}
        for _, member in ipairs(Party.Roster()) do
            local code = Party.MemberStatus(member, row.qid)
            lines[#lines + 1] = { FDJ.Paint(Party.ClassColor(member.class), member.name), L["PARTY_" .. code:upper()], CHIP[code] or C.dim }
        end
        if #lines < 2 then lines = { L.PARTY_SOLO } else lines[#lines + 1] = " "; lines[#lines + 1] = L.PARTY_ASK_HINT end
        Kit.Tip(self, L.PARTY_HAS, lines)
    end)
    row.party:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(RGB(C.buttonHover, 0))
        Kit.HideTip()
    end)
    row.party:SetScript("OnClick", function() Party.Ask(row.qid) end)

    row.title = Kit.Text(head, self.compact and 11 or 12, C.white)
    row.title:SetPoint("TOPLEFT", 36, -8)
    row.title:SetPoint("RIGHT", head, "RIGHT", -10, 0)
    row.sub = Kit.Text(head, self.compact and 9 or 11, C.muted)
    if self.compact then
        row.sub:SetPoint("LEFT", head, "BOTTOMLEFT", 36, 13)
    else
        row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -5)
    end
    row.sub:SetPoint("RIGHT", head, "RIGHT", -10, 0)
    row.xp = Kit.Text(head, self.compact and 10 or 12, C.xp, "RIGHT")
    row.xp:SetPoint("RIGHT", row.party, "LEFT", -6, 0)
    row.loot = {}
    if not self.compact then self:MakeCard(row) end

    head:SetScript("OnEnter", function()
        head:Hover(true)
        self:RowTip(row)
    end)
    head:SetScript("OnLeave", function()
        head:Hover(false)
        Kit.HideTip()
    end)
    head:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            self:RowMenu(row)
            return
        end
        if IsModifiedClick("CHATLINK") and FDJ.InsertLink(Quests.Link(row.qid)) then return end
        if self.compact then return end -- the narrow list doesn't open details; the tooltip covers it
        self.open[row.qid] = not self.open[row.qid] or nil
        self:Refresh()
    end)

    local body = CreateFrame("Frame", nil, row)
    body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    body:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    body.bg = Kit.Fill(body, C.field, 0.55)
    Kit.Line(body, "BOTTOM", C.borderDim, 0.6)
    row.body = body
    row.facts = { fact(body), fact(body), fact(body), fact(body) }
    row.objectives = {}
    row.descHead = Kit.Section(body, L.TO_DO)
    row.desc = Kit.Text(body, "small", C.text, "LEFT")
    row.desc:SetWordWrap(true)
    row.stepsHead = Kit.Section(body, L.STEPS)
    row.steps = {}
    row.needs = tileList(body)
    row.gives = tileList(body)
    row.pinFlag = CreateFrame("Frame", nil, body)
    row.pinFlag:SetHeight(24)
    row.pinFlag.bg = Kit.Fill(row.pinFlag, C.amber, 0.12)
    row.pinFlag.edge = row.pinFlag:CreateTexture(nil, "ARTWORK")
    row.pinFlag.edge:SetPoint("TOPLEFT")
    row.pinFlag.edge:SetPoint("BOTTOMLEFT")
    row.pinFlag.edge:SetWidth(2)
    row.pinFlag.edge:SetColorTexture(RGB(C.amber))
    row.pinFlag.icon = Kit.PinIcon(row.pinFlag, 15)
    row.pinFlag.icon:SetPoint("LEFT", 8, 0)
    row.pinFlag.text = Kit.Text(row.pinFlag, "small", C.amber)
    row.pinFlag.text:SetPoint("LEFT", row.pinFlag.icon, "RIGHT", 6, 0)
    row.pinFlag.text:SetPoint("RIGHT", -8, 0)

    return row
end

function QuestList:MakeCard(row)
    local head = row.head
    head.bg = Kit.Fill(head, C.panel, 0.55, "BACKGROUND", 0)
    head.rule:Hide()
    row.accent:Hide()
    row.icon:Hide()
    head.strip = head:CreateTexture(nil, "ARTWORK")
    head.strip:SetPoint("TOPLEFT")
    head.strip:SetPoint("BOTTOMLEFT")
    head.strip:SetWidth(3)
    head.glow = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    head.glow:SetColorTexture(1, 1, 1, 1)
    head.glow:SetPoint("TOPLEFT")
    head.glow:SetPoint("BOTTOMLEFT")
    head.glow:SetWidth(260)
    head.glow:Hide()
    local disc = CreateFrame("Frame", nil, head)
    disc:SetSize(32, 32)
    disc:SetPoint("LEFT", 13, 0)
    disc.ring = disc:CreateTexture(nil, "BACKGROUND")
    disc.ring:SetAllPoints()
    disc.ring:SetTexture(FDJ.Glyph("ui-dot"))
    disc.inner = disc:CreateTexture(nil, "BORDER")
    disc.inner:SetPoint("TOPLEFT", 2, -2)
    disc.inner:SetPoint("BOTTOMRIGHT", -2, 2)
    disc.inner:SetTexture(FDJ.Glyph("ui-dot"))
    disc.inner:SetVertexColor(RGB(C.field))
    disc.icon = disc:CreateTexture(nil, "ARTWORK")
    disc.icon:SetSize(16, 16)
    disc.icon:SetPoint("CENTER")
    row.disc = disc
    row.title:ClearAllPoints()
    row.title:SetPoint("TOPLEFT", head, "TOPLEFT", 56, -11)
    row.sub:ClearAllPoints()
    row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -5)
    row.pin:ClearAllPoints()
    row.pin:SetPoint("RIGHT", -10, 0)
    row.div = head:CreateTexture(nil, "ARTWORK")
    row.div:SetHeight(24)
    Addon.UIKit.PixelLine(row.div, true)
    row.div:SetColorTexture(RGB(C.border, 0.9))
    for i = 1, 6 do
        local b = Kit.ItemIcon(head, 24)
        if i == 1 then b:SetPoint("RIGHT", row.xp, "LEFT", -16, 0) else b:SetPoint("RIGHT", row.loot[i - 1], "LEFT", -4, 0) end
        b:Hide()
        row.loot[i] = b
    end
    row.lootLabel = Kit.Text(head, "tiny", C.dim, "RIGHT")
    row.lootLabel:SetText(L.REWARDS_LABEL)
    row.lootLabel:Hide()
end

function QuestList:RowTip(row)
    local qid = row.qid
    local q = Book[qid]
    local lines = {}
    local step = Quests.Step(qid)
    if step then
        lines[#lines + 1] = { L.CHAIN_NEXT:format(step.index, step.count), Quests.StepTitle(step) }
        lines[#lines + 1] = { L.GIVER, Quests.StepWhere(step) }
        lines[#lines + 1] = { L.CHAIN_ENDS, (q.at and (q.at .. "  ·  ") or "") .. (q.by or "?") }
    else
        if q.by then lines[#lines + 1] = { q.item and L.STARTS_ITEM or L.GIVER, q.by } end
        if q.drop then lines[#lines + 1] = { " ", L.DROPS_FROM:format(q.drop[1]) } end
        local zone = q.m and FDJ.MapName(q.m)
        if not zone or zone == "?" then zone = q.at or (q.drop and FDJ.MapName(q.drop[2])) end
        if zone and zone ~= "?" then lines[#lines + 1] = { L.ZONE, zone } end
    end
    lines[#lines + 1] = { L.LEVEL, ("%d  (%s %d)"):format(q.lv, L.REQ, q.req) }
    Kit.Tip(row.head, Quests.Title(qid), lines)
end

function QuestList:RowMenu(row)
    local qid = row.qid
    local inLog = Quests.InLog(qid)
    Kit.Menu(row.head, {
        { text = Quests.Title(qid), title = true },
        { text = Pins.Has(qid) and L.UNPIN or L.PIN_ON_MAP, onClick = function() Pins.Toggle(qid) end },
        { text = L.PLACE, onClick = function() Pins.BeginPlacing(qid) end },
        { text = L.SHARE_PIN, disabled = not Pins.Has(qid), onClick = function() Pins.Share(qid) end },
        { text = L.SHARE, disabled = not inLog, onClick = function() Quests.Share(qid) end },
        { text = L.LINK, onClick = function() Party.Ask(qid) end },
        { text = L.FORGET_SPOT, disabled = FDJ.db.spots[qid] == nil, onClick = function()
            FDJ.db.spots[qid] = nil
            FDJ:Emit("FDJ_SPOTS")
        end },
    })
end

function QuestList:Details(row, q)
    local qid = row.qid
    local inset = self.compact and 36 or 56
    local width = math.max(180, self.scroll.content:GetWidth() - inset - 16)
    local pinned = Pins.Has(qid)
    local y = 12

    if pinned then
        local spot = Pins.active
        row.pinFlag.text:SetText(L.PIN_ACTIVE:format(("%s  %.1f, %.1f"):format(FDJ.MapName(spot.m), spot.x * 100, spot.y * 100)))
        row.pinFlag:ClearAllPoints()
        row.pinFlag:SetPoint("TOPLEFT", inset, -y)
        row.pinFlag:SetWidth(width)
        row.pinFlag:Show()
        y = y + 32
    else
        row.pinFlag:Hide()
    end

    local xp = Quests.XP(qid)
    local level = q.lv .. FDJ.Paint("muted", "   " .. L.REQ .. " " .. q.req) .. (q.side and FDJ.Paint("muted", "   ·   " .. q.side) or "")
    local spot, _, handIn = Quests.Spot(qid)
    local start = Quests.Start(qid)
    -- no map spot (the giver stands inside a dungeon, say): the place name still says where to go
    local where = spot and ("%s  %.1f, %.1f"):format(FDJ.MapName(spot.m), spot.x * 100, spot.y * 100)
        or (type(start.zone) == "string" and start.zone ~= "" and start.zone ~= "?" and start.zone)
        or FDJ.Paint("dim", L.LOC_NONE)
    local info = Quests.LogInfo(qid)
    local qinfo = FDJ.QuestInfo and FDJ.QuestInfo[qid] or {}
    local cells = {}
    local function add(label, value) if value then cells[#cells + 1] = { label, value } end end
    if self.compact then
        add(L.LEVEL, level)
        add(L.XP_LABEL, xp and FDJ.Paint(C.xp, (BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) .. " XP") or FDJ.Paint("muted", L.XP_UNKNOWN))
    end
    local who = start.kind == "item" and start.from and FDJ.Paint("amber", L.START_GET:format(start.name or "?")) .. FDJ.Paint("muted", "  ·  " .. start.from)
        or start.kind == "item" and FDJ.Paint("amber", L.START_LOOT:format(start.name or "?")) .. (start.drop and FDJ.Paint("muted", "  ·  " .. L.DROPS_FROM:format(start.drop)) or "")
        or start.kind == "object" and FDJ.Paint("amber", L.START_CLICK:format(start.name or "?"))
        or FDJ.Paint("muted", start.name or "?")
    -- a part already in the log: the place shown is where it's handed in, so name that person
    if handIn then who = FDJ.Paint("muted", handIn) end
    add(start.step and L.NEXT_STEP_AT or L.LOCATION, where .. "   " .. who)
    if not self.compact and Quests.NeedLevel(qid) > FDJ.Level() then add(L.REQ_LEVEL, tostring(Quests.NeedLevel(qid))) end
    if info and info.money then add(L.GOLD, Addon.Money(info.money, 12)) end
    for i = #cells + 1, #row.facts do row.facts[i]:Hide() end
    local cols = (width >= 300 and #cells > 1) and 2 or 1
    local colW = (width - (cols - 1) * 14) / cols
    local lineN, colN = 0, 0
    for i, cell in ipairs(cells) do
        local f = row.facts[i]
        if not f then f = fact(row.body) row.facts[i] = f end
        f.label:SetText(cell[1])
        f.value:SetText(cell[2])
        f:ClearAllPoints()
        local wide = cell[1] == L.LOCATION or cell[1] == L.NEXT_STEP_AT
        if wide or cols == 1 then
            if colN > 0 then lineN, colN = lineN + 1, 0 end
            f:SetPoint("TOPLEFT", inset, -(y + lineN * 38))
            f:SetWidth(width)
            lineN = lineN + 1
        else
            f:SetPoint("TOPLEFT", inset + colN * (colW + 14), -(y + lineN * 38))
            f:SetWidth(colW)
            colN = colN + 1
            if colN >= cols then lineN, colN = lineN + 1, 0 end
        end
        f:Show()
    end
    if colN > 0 then lineN = lineN + 1 end
    y = y + lineN * 38 + 2

    local task = (info and info.text) or qinfo.text
    if task then
        row.descHead:ClearAllPoints()
        row.descHead:SetPoint("TOPLEFT", inset, -y)
        row.descHead:Show()
        y = y + 16
        row.desc:ClearAllPoints()
        row.desc:SetPoint("TOPLEFT", inset, -y)
        row.desc:SetWidth(width)
        row.desc:SetText(task)
        row.desc:Show()
        y = y + math.ceil(row.desc:GetStringHeight()) + 12
    else
        row.descHead:Hide()
        row.desc:Hide()
    end

    for _, f in ipairs(row.steps) do f:Hide() end
    row.stepsHead:Hide()
    local chain = FDJ.QuestChains and FDJ.QuestChains[qid]
    if chain then
        row.stepsHead:ClearAllPoints()
        row.stepsHead:SetPoint("TOPLEFT", inset, -y)
        row.stepsHead:Show()
        y = y + 18
        local Steps, Opt, Info = FDJ.QuestSteps or {}, FDJ.QuestOptional or {}, FDJ.QuestInfo or {}
        local current = Quests.Step(qid)
        local num = 0
        for i = 1, #chain + 1 do
            local sid = chain[i] or qid
            local sd, b, si = Steps[sid] or {}, Book[sid] or {}, Info[sid] or {}
            local title = C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(sid)
            if not title or title == "" then title = sd[1] or b.t or ("#" .. sid) end
            local by = sid == qid and b.by or sd[2]
            local at = sid == qid and ((b.m and FDJ.MapName(b.m) ~= "?" and FDJ.MapName(b.m)) or b.at) or sd[6] or (sd[3] and FDJ.MapName(sd[3]))
            local done = C_QuestLog.IsQuestFlaggedCompleted(sid)
            local inLog = not done and Quests.InLog(sid)
            local opt = Opt[sid]
            local isNow = (current and current.qid == sid) or (not current and sid == qid and not done)
            local f = row.steps[i]
            if not f then
                f = CreateFrame("Frame", nil, row.body)
                f.bar = f:CreateTexture(nil, "BACKGROUND")
                f.bar:SetPoint("TOPLEFT", -8, 2)
                f.bar:SetPoint("BOTTOMLEFT", -8, -2)
                f.bar:SetWidth(2)
                f.num = Kit.Text(f, "small", C.dim, "RIGHT")
                f.num:SetPoint("TOPLEFT", 0, 0)
                f.num:SetWidth(16)
                f.mark = f:CreateTexture(nil, "ARTWORK")
                f.mark:SetSize(12, 12)
                f.mark:SetPoint("TOPLEFT", 4, 0)
                f.mark:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
                f.text = Kit.Text(f, "small", C.text, "LEFT")
                f.text:SetPoint("TOPLEFT", 26, 0)
                f.text:SetPoint("RIGHT", 0, 0)
                f.text:SetWordWrap(false)
                f.how = Kit.Text(f, "small", C.muted, "LEFT")
                f.how:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -3)
                f.how:SetPoint("RIGHT", 0, 0)
                f.how:SetWordWrap(true)
                row.steps[i] = f
            end
            if not opt then num = num + 1 end
            f.num:SetText(opt and "–" or num)
            f.num:SetShown(not done)
            f.mark:SetShown(done)
            f.bar:SetColorTexture(RGB(C.info, isNow and 0.9 or 0))
            local tone = done and "dim" or isNow and "white" or "text"
            local line = FDJ.Paint(tone, title)
            if opt then line = line .. FDJ.Paint("muted", "   " .. L.STEP_OPTIONAL) end
            if inLog then line = line .. FDJ.Paint("muted", "   ·   ") .. FDJ.Paint(CHIP.active, L.IN_LOG)
            elseif done then line = line .. FDJ.Paint("dim", "   ·   " .. L.DONE) end
            f.text:SetText(line)
            local how
            if not done then
                local get
                local item = si.item or (sid == qid and b.item)
                if item and not by then
                    get = FDJ.Paint("amber", L.START_LOOT:format(si.itemName or Quests.ItemName(item))) .. (si.drop and ("  ·  " .. L.DROPS_FROM:format(si.drop)) or "")
                elseif si.object and not by then
                    get = FDJ.Paint("amber", L.START_CLICK:format(si.object))
                elseif by then
                    get = L.STEP_FROM:format(by)
                end
                if get and at then get = get .. "  ·  " .. at end
                local what = (not inLog) and si.text
                how = get and what and (get .. "\n" .. FDJ.Paint("dim", what)) or get or (what and FDJ.Paint("dim", what))
            end
            f.how:SetText(how or "")
            f.how:SetShown(how ~= nil)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", inset, -y)
            f:SetWidth(width)
            f.how:SetWidth(width - 26)
            local h = 16 + (how and (math.ceil(f.how:GetStringHeight()) + 3) or 0)
            f:SetHeight(h)
            f:Show()
            y = y + h + 8
        end
        y = y + 4
    end

    for _, o in ipairs(row.objectives) do o:Hide() end
    local objectives = Quests.Objectives(qid)
    if objectives then
        local n = 0
        for _, o in ipairs(objectives) do
            if o.text and o.text ~= "" then
                n = n + 1
                local f = row.objectives[n]
                if not f then
                    f = objective(row.body)
                    row.objectives[n] = f
                end
                local have, need = tonumber(o.numFulfilled), tonumber(o.numRequired)
                if not need then
                    local a, b = o.text:match("(%d+)%s*/%s*(%d+)")
                    have, need = tonumber(a), tonumber(b)
                end
                local label = o.text:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub(":%s*%d+%s*/%s*%d+%s*$", "")
                f.text:SetText(label)
                f.text:SetTone(o.finished and C.good or C.text)
                f.count:SetText(need and need > 0 and (have or 0) .. " / " .. need or (o.finished and L.DONE or ""))
                f.count:SetTone(o.finished and C.good or C.muted)
                local ratio = need and need > 0 and math.min(1, (have or 0) / need) or (o.finished and 1 or 0)
                f.fill:SetWidth(math.max(1, OBJ_BAR * ratio))
                f.fill:SetColorTexture(RGB(o.finished and C.good or C.info))
                f.fill:SetShown(ratio > 0)
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", inset, -y)
                f:SetWidth(width)
                f:Show()
                y = y + 22
            end
        end
        y = y + 4
    end

    -- the boss that drops what's to be collected, when the data says
    local collect = q.from and (L.COLLECT .. FDJ.Paint("muted", "  ·  " .. L.DROPS_FROM:format(q.from))) or L.COLLECT
    local nh = row.needs:Set(collect, q.need)
    local gh = self.compact and row.gives:Set(L.REWARDS, Quests.Gives(qid)) or row.gives:Set(L.REWARDS, nil)
    row.needs:ClearAllPoints()
    row.gives:ClearAllPoints()
    if nh > 0 then row.needs:SetPoint("TOPLEFT", inset, -y) end
    if gh > 0 then
        if nh > 0 and cols == 2 then
            row.gives:SetPoint("TOPLEFT", inset + colW + 14, -y)
        else
            row.gives:SetPoint("TOPLEFT", inset, -(y + nh))
        end
    end
    if cols == 2 then y = y + math.max(nh, gh) else y = y + nh + gh end
    y = y + 6

    y = y + 4
    row.body:SetHeight(y)
    return y
end

-- Credit: per-level XP for WoW Forever from Warcraft Tavern's Experience guide
local LEVEL_XP = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000,
    17700, 19400, 21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500,
    58600, 62800, 67100, 71600, 76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100,
    135100, 141200, 147500, 153900, 160400, 167100, 173900, 180800, 187900, 195000, 202300, 209800 }

local function needFor(level, now, need)
    if level == now then return need end
    return LEVEL_XP[level] or (FDJ.db and FDJ.db.xpMax and FDJ.db.xpMax[level])
end
local function noteLevel()
    local level, need = UnitLevel("player"), UnitXPMax("player")
    if FDJ.db and type(level) == "number" and type(need) == "number" and need > 0 and not FDJ.Secret(need) then
        FDJ.db.xpMax = FDJ.db.xpMax or {}
        FDJ.db.xpMax[level] = need
    end
end
FDJ:On("PLAYER_LOGIN", noteLevel)
FDJ:On("PLAYER_XP_UPDATE", noteLevel)

function QuestList:MakeXPBar()
    local f = CreateFrame("Frame", nil, self.frame)
    f:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 0, 0)
    f:SetPoint("TOPRIGHT", self.frame, "TOPRIGHT", 0, 0)
    f:SetHeight(58)
    Kit.Fill(f, C.panel, 0.55, "BACKGROUND", 0)
    f.strip = f:CreateTexture(nil, "ARTWORK")
    f.strip:SetPoint("TOPLEFT")
    f.strip:SetPoint("BOTTOMLEFT")
    f.strip:SetWidth(2)
    f.strip:SetColorTexture(RGB(C.xp, 0.9))
    f.total = Kit.Text(f, "huge", C.xp, "LEFT")
    f.total:SetPoint("TOPLEFT", 16, -10)
    f.count = Kit.Text(f, "tiny", C.muted, "LEFT")
    f.count:SetPoint("TOPLEFT", f.total, "BOTTOMLEFT", 0, -4)
    f.div = f:CreateTexture(nil, "ARTWORK")
    f.div:SetHeight(34)
    Addon.UIKit.PixelLine(f.div, true)
    f.div:SetPoint("LEFT", 170, 0)
    f.div:SetColorTexture(RGB(C.border, 0.9))
    f.head = Kit.Section(f, L.XP_AFTER)
    f.head:SetPoint("TOPLEFT", f.div, "TOPRIGHT", 16, 1)
    f.levels = Kit.Text(f, "normal", C.white, "LEFT")
    f.levels:SetPoint("LEFT", f.head, "RIGHT", 10, 0)
    f.into = Kit.Text(f, "small", C.text, "RIGHT")
    f.into:SetPoint("TOPRIGHT", -16, -10)
    f.track = CreateFrame("Frame", nil, f)
    f.track:SetHeight(14)
    f.track:SetPoint("BOTTOMLEFT", f.div, "BOTTOMRIGHT", 16, 0)
    f.track:SetPoint("RIGHT", -16, 0)
    Kit.Fill(f.track, C.field, 0.95)
    Kit.Edge(f.track, C.borderDim)
    f.have = f.track:CreateTexture(nil, "ARTWORK", nil, 1)
    f.have:SetPoint("TOPLEFT", 1, -1)
    f.have:SetPoint("BOTTOMLEFT", 1, 1)
    f.have:SetColorTexture(RGB(C.xp, 0.35))
    f.fill = f.track:CreateTexture(nil, "ARTWORK", nil, 2)
    f.fill:SetPoint("TOPLEFT", f.have, "TOPRIGHT", 0, 0)
    f.fill:SetPoint("BOTTOMLEFT", f.have, "BOTTOMRIGHT", 0, 0)
    f.fill:SetColorTexture(RGB(C.xp, 1))
    f.shine = f.track:CreateTexture(nil, "ARTWORK", nil, 3)
    Addon.UIKit.PixelLine(f.shine)
    f.shine:SetPoint("TOPLEFT", 1, -1)
    f.shine:SetPoint("TOPRIGHT", f.fill, "TOPRIGHT", 0, 0)
    f.shine:SetColorTexture(1, 1, 1, 0.2)
    f.ticks = {}
    for i = 1, 9 do
        local t = f.track:CreateTexture(nil, "OVERLAY")
        Addon.UIKit.PixelLine(t, true)
        t:SetColorTexture(0, 0, 0, 0.4)
        f.ticks[i] = t
    end
    f.onBar = Kit.Text(f.track, "tiny", C.white, "CENTER", "OVERLAY")
    f.onBar:SetPoint("CENTER", 0, 0)
    f.onBar:SetShadowColor(0, 0, 0, 1)
    f:EnableMouse(true)
    f:SetScript("OnEnter", function() if f.tip then Kit.Tip(f, L.XP_BAR_TIP, f.tip) end end)
    f:SetScript("OnLeave", Kit.HideTip)
    f.track:SetScript("OnSizeChanged", function() if f.last then self:DrawXPBar() end end)
    self.xpbar = f
end

function QuestList:DrawXPBar()
    local f, v = self.xpbar, self.xpbar.last
    local w = math.max(1, (f.track:GetWidth() or 0) - 2)
    for i, t in ipairs(f.ticks) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", f.track, "TOPLEFT", 1 + math.floor(w * i / 10), -1)
        t:SetPoint("BOTTOMLEFT", f.track, "BOTTOMLEFT", 1 + math.floor(w * i / 10), 1)
    end
    local haveW = math.floor(w * math.min(1, v.have) + 0.5)
    local fillW = math.max(0, math.floor(w * math.min(1, v.frac) + 0.5) - haveW)
    f.have:SetWidth(math.max(0.01, haveW))
    f.have:SetShown(haveW > 0)
    f.fill:SetWidth(math.max(0.01, fillW))
    f.fill:SetShown(fillW > 0)
end

function QuestList:PaintXPBar(list, status)
    local f = self.xpbar
    local sum, count = 0, 0
    for _, qid in ipairs(list) do
        local code = status[qid]
        if code ~= "done" and code ~= "faction" and not (Book[qid] and Book[qid].rep) then
            local xp = Quests.XP(qid)
            if xp then sum, count = sum + xp, count + 1 end
        end
    end
    local level, have, need = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    local show = sum > 0 and type(have) == "number" and type(need) == "number" and need > 0 and level < cap
        and not (FDJ.Secret(have) or FDJ.Secret(need))
    f:SetShown(show and true or false)
    self.bar:ClearAllPoints()
    if show then
        self.bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -6)
        self.bar:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -6)
    else
        self.bar:SetPoint("TOPLEFT")
        self.bar:SetPoint("TOPRIGHT")
    end
    if not show then f.last = nil return end
    local function n(x) return BreakUpLargeNumbers and BreakUpLargeNumbers(x) or tostring(x) end
    local endLevel, left, size, floor = level, have + sum, need, need
    while endLevel < cap do
        local s = needFor(endLevel, level, need)
        if s then floor = s end
        size = s
        if s and left < s then break end
        if not s and left < floor then break end
        if not s then break end
        left = left - s
        endLevel = endLevel + 1
    end
    local sure = size ~= nil or left < floor
    f.total:SetText("+" .. n(sum) .. " XP")
    f.count:SetText(L.XP_QUESTS:format(count))
    local arrow = FDJ.Paint("dim", "  >  ")
    local v = { have = 0, frac = 0 }
    if endLevel >= cap then
        f.levels:SetText(L.LEVEL .. " " .. level .. arrow .. L.LEVEL .. " " .. cap)
        f.into:SetText(FDJ.Paint("muted", L.XP_MAX))
        f.onBar:SetText("")
        v.frac = 1
    elseif not sure then
        f.levels:SetText(L.LEVEL .. " " .. level .. arrow .. L.LEVEL .. " " .. endLevel .. FDJ.Paint("muted", " " .. L.XP_OR_MORE))
        f.into:SetText(FDJ.Paint("muted", L.XP_INTO_UNKNOWN:format(n(left), endLevel)))
        f.onBar:SetText(n(left) .. " XP")
        v.frac = 1
    else
        f.levels:SetText(endLevel > level and (L.LEVEL .. " " .. level .. arrow .. L.LEVEL .. " " .. endLevel) or (L.LEVEL .. " " .. level))
        if size then
            f.into:SetText(math.floor(left / size * 100) .. "%" .. FDJ.Paint("muted", "  " .. L.XP_INTO:format(endLevel)))
            f.onBar:SetText(n(left) .. " / " .. n(size))
            v.frac = left / size
        else
            f.into:SetText(FDJ.Paint("muted", L.XP_INTO:format(endLevel)))
            f.onBar:SetText(n(left) .. " XP")
            v.frac = left / floor
            v.estimate = true
        end
        if endLevel == level then v.have = have / need end
    end
    f.last = v
    f.tip = {
        { L.XP_BAR_NOW, ("%s %d  ·  %s / %s"):format(L.LEVEL, level, n(have), n(need)) },
        { L.XP_BAR_AFTER, size and ("%s %d  ·  %s / %s"):format(L.LEVEL, endLevel, n(left), n(size)) or ("%s %d"):format(L.LEVEL, endLevel), C.white },
    }
    self:DrawXPBar()
end

function QuestList:PaintCompact(row, qid, q, code, roster, grouped, active)
    local style = Quests.Style[code] or Quests.Style.unknown
    row.icon:SetTexture(style.icon)
    row.icon:SetDesaturated(style.grey or false)
    row.accent:SetColorTexture(RGB(FDJ.Colors[style.color] or C.dim, (code == "ready" or code == "active") and 1 or 0))
    local faded = code == "done" or code == "faction"
    row.title:SetText(FDJ.Paint(faded and C.dim or levelColor(q), q.lv) .. "  " .. FDJ.Paint(faded and "muted" or "white", Quests.Title(qid)) .. (q.part and FDJ.Paint("dim", "  (" .. q.part .. ")") or "") .. (q.rep and FDJ.Paint("dim", "  " .. L.REPEATABLE) or ""))
    local sub = FDJ.Paint(style.color, Quests.StatusText(code, qid))
    local xp = code ~= "done" and Quests.XP(qid)
    if xp and self.extraXP and self.extraXP[qid] then xp = xp + self.extraXP[qid] end
    row.xp:SetText(xp and ((BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) .. " XP") or "")
    local step = (code == "chain" or code == "low") and Quests.Step(qid)
    if step then
        sub = sub .. FDJ.Paint("text", "   ·   " .. (step.inLog and Quests.StepWhere(step) or (Quests.StepTitle(step) .. "  ·  " .. Quests.StartText(qid))))
    elseif not self.compact and (code == "ready" or code == "active") and q.endBy then sub = sub .. FDJ.Paint("text", "   ·   ") .. FDJ.Paint("muted", q.endBy)
    elseif not self.compact and q.by then sub = sub .. FDJ.Paint(faded and "dim" or "text", "   ·   ") .. Quests.Where(q, self.compact, faded and "dim" or "text") end
    row.sub:SetText(sub)
    local pinned = qid == active
    local known = Quests.Spot(qid) ~= nil
    row.pin.icon:SetDesaturated(not pinned)
    row.pin.icon:SetAlpha(pinned and 1 or (known and 0.55 or 0.3))
    row.pin.on:SetColorTexture(RGB(C.amber, 0))
    Kit.EdgeColor(row.pin, C.amber, 0)
    Kit.ShowCancel(row.pin, pinned)
    row.sharePin:SetShown(pinned)
    row.way:SetShown(known)
    local base = known and row.way or row.pin
    row.sharePin:ClearAllPoints()
    row.sharePin:SetPoint("RIGHT", base, "LEFT", -1, 0)
    local last = pinned and row.sharePin or base
    row.party:ClearAllPoints()
    row.party:SetPoint("RIGHT", last, "LEFT", -2, 0)
    local holders = 0
    for _, member in ipairs(roster) do
        local mc = Party.MemberStatus(member, qid)
        if mc == "active" or mc == "ready" then holders = holders + 1 end
    end
    row.party.count:SetText(holders)
    row.party.icon:SetVertexColor(RGB(C.info, holders > 0 and 1 or 0.6))
    row.party.count:SetTone(holders > 0 and C.white or C.muted)
    row.party:SetShown(grouped or holders > 0)
    if self.compact and grouped then
        local have = 0
        for _, member in ipairs(roster) do
            local mc = Party.MemberStatus(member, qid)
            if mc == "done" or mc == "active" or mc == "ready" then have = have + 1 end
        end
        row.party.count:SetText(have .. "/" .. #roster)
        row.party.count:SetTone(have == #roster and C.good or (have > 0 and C.white or C.muted))
        row.party.icon:SetVertexColor(RGB(C.info, have > 0 and 1 or 0.6))
    end
    if self.compact then
        row.party:SetWidth(math.ceil(row.party.count:GetStringWidth() or 8) + 30)
    end
    if row.party:IsShown() then last = row.party end
    local logQid = Quests.InLog(qid) and qid
    if not logQid and (code == "chain" or code == "low") then
        local st = Quests.Step(qid)
        logQid = st and st.inLog and st.qid
    end
    row.shareQid = logQid or nil
    local canShare = grouped and logQid and true or false
    row.share:SetKind(canShare and "primary" or nil)
    row.share:SetAlpha(canShare and 1 or 0.4)
    row.share:ClearAllPoints()
    row.xp:ClearAllPoints()
    if self.compact then
        self:CompactLayout(row, canShare, pinned, known)
        return
    end
    row.share:Show()
    row.share:SetPoint("RIGHT", last, "LEFT", -4, 0)
    last = row.share
    row.xp:SetPoint("RIGHT", last, "LEFT", -10, 0)
end

-- The narrow list: the title and XP on top, the status line under it with the party count on the right.
-- Share, waypoint and pin stay out of the way and appear over the right of the row while you hover it
-- (a pinned quest keeps its pin showing).
function QuestList:CompactLayout(row, canShare, pinned, known)
    local head = row.title:GetParent()
    if not row.shareIcon then
        -- a bare glyph like the waypoint and pin beside it, not a boxed button
        local b = CreateFrame("Button", nil, head)
        b:SetSize(18, 18)
        b.hl = Kit.Fill(b, C.buttonHover, 0, "BACKGROUND", 2)
        b.icon = Kit.Glyph(b, "fc:icon-export", 12, C.muted)
        b.icon:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self)
            self.hl:SetColorTexture(RGB(C.buttonHover, 1))
            self.icon:SetVertexColor(RGB(C.text))
            Kit.Tip(self, L.SHARE, L.SHARE_TIP)
        end)
        b:SetScript("OnLeave", function(self)
            self.hl:SetColorTexture(RGB(C.buttonHover, 0))
            self.icon:SetVertexColor(RGB(C.muted))
            Kit.HideTip()
        end)
        b:SetScript("OnClick", function() Quests.Share(row.shareQid or row.qid) end)
        row.shareIcon = b
        row.watch = CreateFrame("Frame", nil, head)
        row.watch.t = 0
        row.watch:SetScript("OnUpdate", function(w, el)
            w.t = w.t + el
            if w.t < 0.08 then return end
            w.t = 0
            local over = head:IsMouseOver()
            if over ~= row.hover then row.hover = over; if row.relayout then row.relayout() end end
        end)
    end
    row.share:Hide()
    row.sharePin:Hide()
    row.xp:ClearAllPoints()
    row.xp:SetPoint("TOPRIGHT", head, "TOPRIGHT", -10, -8)
    local hasXP = (row.xp:GetText() or "") ~= ""
    row.title:SetPoint("RIGHT", hasXP and row.xp or head, hasXP and "LEFT" or "RIGHT", hasXP and -6 or -10, 0)
    local partyOn = row.party:IsShown()
    row.relayout = function()
        local hover = row.hover
        local edge = head
        local function place(w, show)
            w:ClearAllPoints()
            w:SetShown(show and true or false)
            if not show then return end
            if edge == head then w:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -6, 4)
            else w:SetPoint("RIGHT", edge, "LEFT", -2, 0) end
            edge = w
        end
        place(row.pin, hover or pinned)
        place(row.way, hover and known)
        place(row.shareIcon, hover and canShare)
        place(row.party, partyOn and not hover)
        row.sub:SetPoint("RIGHT", edge == head and head or edge, edge == head and "RIGHT" or "LEFT", edge == head and -10 or -6, 0)
    end
    row.relayout()
end

-- how a card shows its state: the badge colour, how strong its ring is, and the wash behind the row
local BADGE = {
    ready = { "warn", 1, 0.13 }, active = { "info", 1, 0.12 },
    open = { "quest", 0.9, 0.07 }, chain = { "quest", 0.9, 0.07 },
    low = { "bad", 0.55, 0.05 }, done = { "good", 0.7, 0.05 },
}

-- what parts the words on a card's meta line
local DOT = FDJ.Paint("dim", "  ·  ")
local TAG_CHAIN = { 0.52, 0.72, 0.96 }
local CLASS_FILES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID" }

-- a quest for one class wears that class's colour; one shared by several stays neutral
local function classTone(mask)
    local c
    for i, file in ipairs(CLASS_FILES) do
        if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
            if c then return C.text end
            c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
        end
    end
    return c and { c.r, c.g, c.b } or C.text
end

function QuestList:StartLine(qid, faded)
    local st = Quests.Start(qid)
    local tone, bright = faded and "dim" or "muted", faded and "muted" or "text"
    local who
    if st.kind == "item" then
        if st.from then
            who = FDJ.Paint("amber", L.START_GET:format(st.name or "?")) .. FDJ.Paint(tone, " (" .. st.from .. ")")
        else
            who = FDJ.Paint("amber", L.START_LOOT:format(st.name or "?")) .. (st.drop and FDJ.Paint(tone, " (" .. st.drop .. ")") or "")
        end
    elseif st.kind == "object" then
        who = FDJ.Paint("amber", L.START_CLICK:format(st.name or "?"))
    else
        who = FDJ.Paint(tone, st.name or "?")
    end
    local line = st.zone and (FDJ.Paint(bright, st.zone) .. Quests.Bar(faded) .. who) or who
    if st.step and Quests.StepTitle(st.step) ~= Quests.Title(qid) then
        line = FDJ.Paint(faded and "muted" or "white", Quests.StepTitle(st.step)) .. Quests.Bar(faded) .. line
    end
    return line
end

function QuestList:PaintCard(row, qid, q, code, roster, grouped, active)
    local head = row.head
    local style = Quests.Style[code] or Quests.Style.unknown
    local faded = code == "done" or code == "faction"
    local badge = BADGE[code]
    local tone = badge and C[badge[1]] or C.border
    -- the left edge is the quest's difficulty for your level; the badge and the wash are its state
    local edge = (not faded and difficulty(q)) or (code == "done" and C.good) or C.border
    head.strip:SetColorTexture(RGB(edge, faded and 0.7 or 0.95))
    local washed = false
    if badge and head.glow.SetGradient and CreateColor then
        washed = pcall(head.glow.SetGradient, head.glow, "HORIZONTAL", CreateColor(tone[1], tone[2], tone[3], badge[3]), CreateColor(tone[1], tone[2], tone[3], 0))
    end
    head.glow:SetAlpha(1)
    head.glow:SetShown(washed and true or false)
    head:SetAlpha(faded and 0.6 or 1)
    local field, mix = C.field, badge and 0.14 or 0
    row.disc.ring:SetVertexColor(tone[1], tone[2], tone[3], badge and badge[2] or 1)
    row.disc.inner:SetVertexColor(field[1] + (tone[1] - field[1]) * mix, field[2] + (tone[2] - field[2]) * mix, field[3] + (tone[3] - field[3]) * mix)
    row.disc.icon:SetTexture(style.icon)
    -- the game's quest marks sit a pixel right of centre in their texture; nudge them back into the middle
    row.disc.icon:ClearAllPoints()
    if style.icon:find("GossipFrame", 1, true) then
        row.disc.icon:SetPoint("CENTER", -1, style.icon:find("IncompleteQuestIcon", 1, true) and -0.5 or 0)
    else
        row.disc.icon:SetPoint("CENTER")
    end
    -- too low: a greyed "!"; in your log: the "?" in blue; everything else keeps the game's own colours
    row.disc.icon:SetDesaturated(style.grey or code == "active" or false)
    if code == "active" then row.disc.icon:SetVertexColor(RGB(C.info))
    elseif style.grey then row.disc.icon:SetVertexColor(0.78, 0.78, 0.8)
    else row.disc.icon:SetVertexColor(1, 1, 1) end
    row.title:SetText(FDJ.Paint(faded and C.dim or levelColor(q), q.lv) .. "  " .. FDJ.Paint(faded and "muted" or "white", Quests.Title(qid)) .. (q.part and FDJ.Paint("dim", "  (" .. q.part .. ")") or "") .. (q.rep and FDJ.Paint("dim", "  " .. L.REPEATABLE) or ""))
    local meta
    local step = (code == "chain" or code == "low") and Quests.Step(qid)
    if code == "ready" then
        meta = FDJ.Paint("warn", L.META_TURN_IN) .. DOT .. Quests.EndWhere(q, "text")
    elseif code == "active" then
        meta = FDJ.Paint("info", L.META_PROGRESS) .. DOT .. Quests.EndWhere(q, "text")
    elseif step and step.inLog then
        meta = FDJ.Paint("text", Quests.StepWhere(step))
    else
        meta = self:StartLine(qid, faded)
    end
    -- tags lead the meta line as plain tinted words: a requirement in red, the class in its own colour,
    -- the chain step in blue, where it starts in grey
    local tags = {}
    if code == "low" then tags[#tags + 1] = FDJ.Paint("bad", L.TAG_NEEDS:format(Quests.NeedLevel(qid))) end
    if q.prof and code ~= "done" then
        local have = Quests.ProfSkill(q.prof[1])
        tags[#tags + 1] = FDJ.Paint((have or 0) >= q.prof[2] and "muted" or "bad", L.TAG_PROF:format(Quests.ProfName(q.prof[1]), q.prof[2]))
    end
    if q.cls and code ~= "done" then tags[#tags + 1] = FDJ.Paint(classTone(q.cls), Quests.ClassName(q)) end
    if step then
        local part = Quests.StepTitle(step) == Quests.Title(qid)
        tags[#tags + 1] = step.opt and FDJ.Paint("muted", L.TAG_OPTIONAL)
            or FDJ.Paint(TAG_CHAIN, (part and L.TAG_PART or L.TAG_PREQUEST):format(step.index, part and step.count or step.count - 1))
    end
    local ups = Quests.Follow and Quests.Follow[qid]
    if ups then
        local names = {}
        for i, f in ipairs(ups) do names[i] = Quests.Title(f) end
        tags[#tags + 1] = FDJ.Paint(TAG_CHAIN, L.TAG_THEN:format(table.concat(names, ", ")))
    end
    -- a chain whose next step is picked up in the dungeon starts there too
    local inside = Quests.StartsInside(q) or (step and step.qid ~= qid and not step.inLog and Quests.StartsInside(FDJ.QuestBook[step.qid]))
    if (code == "open" or code == "chain" or code == "low") and inside then tags[#tags + 1] = FDJ.Paint("muted", L.TAG_INSIDE_SHORT or "Inside") end
    tags[#tags + 1] = meta
    row.sub:SetText(table.concat(tags, DOT))
    row.sub:ClearAllPoints()
    row.sub:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -5)
    local pinned = qid == active
    local known = Quests.Spot(qid) ~= nil
    row.pin.icon:SetDesaturated(not pinned)
    row.pin.icon:SetAlpha(pinned and 1 or (known and 0.55 or 0.3))
    row.pin.on:SetColorTexture(RGB(C.amber, 0))
    Kit.EdgeColor(row.pin, C.amber, 0)
    Kit.ShowCancel(row.pin, pinned)
    row.sharePin:SetShown(pinned)
    row.way:SetShown(known)
    local base = known and row.way or row.pin
    row.sharePin:ClearAllPoints()
    row.sharePin:SetPoint("RIGHT", base, "LEFT", -1, 0)
    local last = pinned and row.sharePin or base
    local holders = 0
    for _, member in ipairs(roster) do
        local mc = Party.MemberStatus(member, qid)
        if mc == "active" or mc == "ready" then holders = holders + 1 end
    end
    row.party.count:SetText(holders)
    row.party.icon:SetVertexColor(RGB(C.info, holders > 0 and 1 or 0.6))
    row.party.count:SetTone(holders > 0 and C.white or C.muted)
    row.party:SetShown(grouped or holders > 0)
    row.party:ClearAllPoints()
    row.party:SetPoint("RIGHT", last, "LEFT", -2, 0)
    if row.party:IsShown() then last = row.party end
    local logQid = Quests.InLog(qid) and qid
    if not logQid and (code == "chain" or code == "low") then
        local st = Quests.Step(qid)
        logQid = st and st.inLog and st.qid
    end
    row.shareQid = logQid or nil
    local canShare = grouped and logQid and true or false
    row.share:SetShown(canShare and true or false)
    if canShare then
        row.share:SetKind("primary")
        row.share:SetAlpha(1)
        row.share:ClearAllPoints()
        row.share:SetPoint("RIGHT", last, "LEFT", -4, 0)
        last = row.share
    end
    row.div:ClearAllPoints()
    row.div:SetPoint("RIGHT", last, "LEFT", -12, 0)
    local xp = code ~= "done" and Quests.XP(qid)
    if xp and self.extraXP and self.extraXP[qid] then xp = xp + self.extraXP[qid] end
    row.xp:SetText(xp and ((BreakUpLargeNumbers and BreakUpLargeNumbers(xp) or xp) .. " XP") or "")
    row.xp:ClearAllPoints()
    row.xp:SetPoint("RIGHT", row.div, "LEFT", -12, 0)
    local gives = Quests.Gives(qid) or {}
    local n = math.min(#gives, #row.loot)
    for i, b in ipairs(row.loot) do
        if i <= n then b:SetItem(gives[n - i + 1]) b:Show() else b:Hide() end
    end
    local leftmost = n > 0 and row.loot[n] or ((row.xp:GetText() or "") ~= "" and row.xp or row.div)
    if row.lootLabel then
        row.lootLabel:ClearAllPoints()
        row.lootLabel:SetPoint("RIGHT", row.loot[math.max(1, n)], "LEFT", -8, 0)
        row.lootLabel:SetShown(n > 0)
        if n > 0 then leftmost = row.lootLabel end
    end
    row.title:SetPoint("RIGHT", leftmost, "LEFT", -10, 0)
    row.sub:SetPoint("RIGHT", leftmost, "LEFT", -10, 0)
end

function QuestList:Refresh()
    self.rows:Reset()
    self.heads:Reset()
    for _, check in ipairs(self.checks) do check:Sync() end
    local d = self.dungeon
    if not d then
        self.scroll:SetContentHeight(1)
        return
    end
    local list, status, extraXP, all = Quests.Shown(d)
    self.lastList, self.lastStatus = all, status
    if self.xpbar then self:PaintXPBar(all, status) end
    self.extraXP = extraXP
    -- a chain whose current step is in your log sorts with the quests in your log
    local place = {}
    for _, qid in ipairs(list) do
        place[qid] = status[qid]
        if status[qid] == "chain" or status[qid] == "low" then
            local step = Quests.Step(qid)
            if step and step.inLog then place[qid] = Quests.Status(step.qid) end
        end
    end
    table.sort(list, function(a, b)
        local oa, ob = ORDER[place[a]] or 9, ORDER[place[b]] or 9
        if oa ~= ob then return oa < ob end
        if Book[a].lv ~= Book[b].lv then return Book[a].lv < Book[b].lv end
        return a < b
    end)
    self.empty:SetShown(#list == 0)

    local roster = Party.Roster()
    local grouped = #roster > 1
    if self.compact then
        self.sync:SetShown(grouped)
        self.pick:ClearAllPoints()
        if grouped then self.pick:SetPoint("RIGHT", self.sync, "LEFT", -8, 0) else self.pick:SetPoint("RIGHT", self.bar, "RIGHT", 0, 0) end
    end
    local active = Pins.ActiveQuest()
    local y = 0
    local GROUP = { ready = "READY", active = "ACTIVE", open = "OPEN", chain = "OPEN", low = "LOW", done = "DONE" }
    local counts = {}
    for _, qid in ipairs(list) do
        local g = GROUP[place[qid]] or "OPEN"
        counts[g] = (counts[g] or 0) + 1
    end
    local lastGroup
    for _, qid in ipairs(list) do
        local q, code = Book[qid], status[qid]
        local group = GROUP[place[qid]] or "OPEN"
        if not self.compact and group ~= lastGroup then
            if lastGroup then y = y + 6 end
            lastGroup = group
            local h = self.heads:Get()
            h:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
            h:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
            h.text:SetText(L["GROUP_" .. group])
            h.count:SetText(counts[group])
            y = y + 26
        end
        local row = self.rows:Get()
        row.qid = qid
        row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
        row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
        if self.compact then
            self:PaintCompact(row, qid, q, code, roster, grouped, active)
        else
            self:PaintCard(row, qid, q, code, roster, grouped, active)
        end
        local height = row.head:GetHeight()
        if self.open[qid] then
            row.body:Show()
            height = height + self:Details(row, q)
        else
            row.body:Hide()
        end
        row:SetHeight(height)
        y = y + height + (self.compact and 0 or 3)
    end
    if not self.compact then y = self:Footer(y) end
    self.scroll:SetContentHeight(y)
end

-- a quiet close under the list: one fine line fading out both ways from a small diamond
function QuestList:Footer(y)
    local f = self.footer
    if not f then
        f = CreateFrame("Frame", nil, self.scroll.content)
        f:SetHeight(30)
        f.left = Kit.Gradient(f, "HORIZONTAL", C.accent, 0, 0.55, "ARTWORK")
        Addon.UIKit.PixelLine(f.left)
        f.left:SetPoint("RIGHT", f, "CENTER", -10, 0)
        f.left:SetWidth(140)
        f.right = Kit.Gradient(f, "HORIZONTAL", C.accent, 0.55, 0, "ARTWORK")
        Addon.UIKit.PixelLine(f.right)
        f.right:SetPoint("LEFT", f, "CENTER", 10, 0)
        f.right:SetWidth(140)
        f.gem = f:CreateTexture(nil, "OVERLAY")
        f.gem:SetSize(5, 5)
        f.gem:SetPoint("CENTER")
        f.gem:SetColorTexture(1, 1, 1, 1)
        if f.gem.SetRotation then f.gem:SetRotation(math.rad(45)) end
        local function tint() f.gem:SetVertexColor(RGB(C.accent, 0.9)) end
        tint()
        if Kit.OnRepaint then Kit.OnRepaint(tint) end
        self.footer = f
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -(y + 4))
    f:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
    f:Show()
    QuestList.PaintBackdrop(self)
    return y + 4 + f:GetHeight()
end

-- the dungeon's own art, faded up from the bottom of the panel, so the empty space under a short list isn't bare
function QuestList:PaintBackdrop()
    local d = self.dungeon
    local art = self.backdrop
    if not art then
        art = self.frame:CreateTexture(nil, "BACKGROUND", nil, -2)
        art:SetPoint("BOTTOMLEFT", 0, 0)
        art:SetPoint("BOTTOMRIGHT", 0, 0)
        art:SetHeight(220)
        self.backdrop = art
    end
    local J = FDJ.Journal
    local w = self.frame:GetWidth() or 0
    if not (d and J and J.PaintWideArt and w > 10 and J.PaintWideArt(art, d, w, 220)) then art:Hide() return end
    if art.SetGradient and CreateColor then
        pcall(art.SetGradient, art, "VERTICAL", CreateColor(1, 1, 1, 0.2), CreateColor(1, 1, 1, 0))
    else
        art:SetAlpha(0.1)
    end
    art:SetDesaturated(false)
end
