local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ and Addon.Levelling) then return end
local DJ, K = Addon.DJ, Addon.UIKit
local A = {}
Addon.Characters = A

-- Store only the last reading on the existing journal character. Projections never
-- feed back into the saved XP, even when opening the page many times in a row.
local DAY = 86400
local function number(v)
    return not DJ.Secret(v) and type(v) == "number" and v >= 0 and v < math.huge
end

local function maxLevel()
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel()
    return number(cap) and cap > 0 and cap or 60
end

local function perk()
    if not (C_Traits and C_Traits.GetConfigIDByTreeID and C_Traits.GetNodeInfo) then return end
    local tree = Constants and Constants.LegacyConsts and Constants.LegacyConsts.LEGACY_TREE_ADVENTURE_ID or 1188
    local id = C_Traits.GetConfigIDByTreeID(tree)
    if not number(id) or id == 0 then return end
    local node = C_Traits.GetNodeInfo(id, 110301) -- Well Rested, Adventure
    if not DJ.Secret(node) and node and number(node.activeRank) and node.activeRank <= 5 then return node.activeRank end
end

local function capture()
    local c = DJ.char
    if not c then return end
    if UnitClass and not DJ.InCombat() then
        local _, class = UnitClass("player")
        if not DJ.Secret(class) and type(class) == "string" and class ~= "" then c.class = class end
    end
    local s = type(c.alt) == "table" and c.alt or {}
    c.alt = s
    local now = time()
    local cash = GetMoney and GetMoney()
    if number(cash) then s.money = cash end
    local zone = GetRealZoneText and GetRealZoneText()
    if not DJ.Secret(zone) and type(zone) == "string" and zone ~= "" then s.zone = zone end
    local level = UnitLevel("player")
    if not number(level) or level < 1 then return end
    s.level, s.last = level, now
    s.rested, s.xpMax, s.resting, s.locked = nil, nil, nil, nil
    if level >= maxLevel() then return end
    local locked = IsXPUserDisabled and IsXPUserDisabled()
    if not DJ.Secret(locked) then s.locked = locked or nil end
    local resting = IsResting and IsResting()
    if not DJ.Secret(resting) then s.resting = resting end
    if not (GetXPExhaustion and UnitXPMax) then return end
    local xpMax, rested = UnitXPMax("player"), GetXPExhaustion()
    if not number(xpMax) or xpMax == 0 or DJ.Secret(rested) then return end
    if rested == nil then rested = 0 end
    if not number(rested) then return end
    s.xpMax, s.rested = xpMax, rested
    if not DJ.InCombat() then
        local ok, rank = pcall(perk)
        if ok and rank then s.rank = rank end
    end
end

-- Bar width follows the cap. The displayed amount is a percentage of one level.
-- The perk increases both the cap and rate. Offline gains stop after seven days.
function A.Rest(s, now, online)
    if not (number(s.xpMax) and s.xpMax > 0 and number(s.rested) and number(s.last)) then return end
    local rank = number(s.rank) and math.min(s.rank, 5) or 0
    local cap = math.floor(s.xpMax * (1.5 + 0.06 * rank) + 0.5)
    local base = math.min(1, s.rested / cap)
    if s.resting == nil or s.locked then return base, cap end
    local elapsed = online and 0 or math.max(0, now - s.last)
    local period = (s.resting and 10 or 40) * DAY
    local fraction = math.min(1, base + math.min(elapsed, 7 * DAY) / period)
    local left = math.max(0, math.ceil((1 - fraction) * period - 0.00001))
    local beforeLogin = not online and math.max(0, 7 * DAY - elapsed) or nil
    return fraction, cap, left, beforeLogin
end

local function earlier(a, b)
    if a.me ~= b.me then return a.me end
    if a.hidden ~= b.hidden then return not a.hidden end
    if a.score ~= b.score then return a.score > b.score end
    if a.name ~= b.name then return a.name < b.name end
    return a.key < b.key
end

function A.List(showHidden, now)
    local rows, total, ready, hidden, count = {}, 0, 0, 0, 0
    local cap = maxLevel()
    local cd = Addon.ProfCooldowns
    for key, c in pairs(DJ.db and DJ.db.chars or {}) do
        local s = type(c) == "table" and c.alt
        if type(s) == "table" and number(s.level) and number(s.last) and type(c.name) == "string" then
            local me = key == DJ.charKey
            local hide = not me and s.hidden == true
            count = count + 1
            if number(s.money) then total = total + s.money end
            if hide then hidden = hidden + 1 end
            if not hide or showHidden then
                local r = { key = key, name = c.name, class = c.class, s = s, me = me, hidden = hide,
                    capped = s.level >= cap, score = -1, ready = 0, now = now }
                if not r.capped then
                    r.frac, r.cap, r.left, r.untilLogin = A.Rest(s, now, me)
                    if r.frac then
                        r.points = me and s.rested or math.floor(r.frac * r.cap + 0.5)
                        r.levelPct = r.points * 100 / s.xpMax
                        r.capPct = math.floor(r.cap * 100 / s.xpMax + 0.5)
                        if not s.locked then r.score = r.levelPct end
                    end
                end
                if cd and cd.ForCharacter then
                    r.ready, r.nextAt, r.crafts = cd.ForCharacter(key, now)
                    if not hide then ready = ready + r.ready end
                end
                rows[#rows + 1] = r
            end
        end
    end
    table.sort(rows, earlier)
    local best
    for _, r in ipairs(rows) do
        if not r.me and not r.hidden and r.score > 0 then best = r break end
    end
    return rows, best, total, ready, hidden, count
end

local function other(key)
    if key ~= DJ.charKey and DJ.db and DJ.db.chars then
        local c = DJ.db.chars[key]
        if type(c) == "table" and type(c.alt) == "table" then return c end
    end
end
function A.Hide(key, hide)
    local c = other(key)
    if c then c.alt.hidden = hide and true or nil A.Refresh() end
end
function A.Remove(key)
    local c = other(key)
    if c then c.alt = nil A.Refresh() end
end

local function visible()
    return A.view and A.view:IsVisible()
end
local deferred
local function update()
    if DJ.InCombat() then deferred = true return end
    deferred = nil
    capture()
    if visible() then A.Refresh() end
end

local function queue()
    if not visible() then return end
    if DJ.InCombat() then deferred = true return end
    DJ.Debounce("altOverview", 0.25, update)
end
DJ:On("PLAYER_LOGIN", function() DJ.Debounce("altOverview", 1, update) end)
DJ:On("PLAYER_LOGOUT", capture)
DJ:On("PLAYER_REGEN_ENABLED", function() if deferred then update() end end)


local BLUE, GREEN = { 0.45, 0.79, 1 }, { 0.48, 0.91, 0.60 }
local function duration(seconds)
    local minutes = math.ceil(math.max(0, seconds) / 60)
    if minutes >= 1440 then
        local days, hours = math.floor(minutes / 1440), math.floor(minutes / 60) % 24
        return hours > 0 and ("%dd %dh"):format(days, hours) or days .. "d"
    end
    if minutes >= 60 then return ("%dh %02dm"):format(math.floor(minutes / 60), minutes % 60) end
    return minutes .. "m"
end

local function restLine(r)
    if r.capped then return "Max level" end
    if r.s.locked then return "XP paused" end
    if not r.frac then return "-" end
    if r.frac >= 1 then return "Fully rested" end
    if not r.left then return "Last recorded" end
    if r.me and not r.s.resting then return "Outside rest area" end
    if r.untilLogin and r.left > r.untilLogin then
        if r.untilLogin == 0 then return "Login needed" end
        return "Log in within " .. duration(r.untilLogin)
    end
    return "Full in " .. duration(r.left)
end

local function tip(row)
    local r, t = row.data, GameTooltip
    if not r or not t then return end
    local s = r.s
    t:SetOwner(row, "ANCHOR_RIGHT")
    t:AddLine(r.name, 1, 1, 1)
    t:AddLine("Level " .. s.level .. (s.zone and "   " .. s.zone or ""), 0.8, 0.83, 0.88, true)
    if r.frac then
        t:AddLine(" ")
        t:AddDoubleLine(r.me and "Rested XP" or "Estimated rested XP",
            ("%d / %d"):format(r.points, r.cap), 1, 1, 1, unpack(BLUE))
        t:AddDoubleLine("Of one level", ("%.1f%% / %d%%"):format(r.levelPct, r.capPct), 1, 1, 1, unpack(BLUE))
        t:AddDoubleLine("Well Rested", s.rank and s.rank .. " / 5" or "Base rate assumed")
        if r.untilLogin and r.left > r.untilLogin then
            t:AddDoubleLine("Time to full rest", duration(r.left))
            t:AddLine(r.untilLogin == 0 and "Rested XP stopped building after seven days. Log in to start earning it again."
                or "Log in at least once every seven days to keep earning rested XP.", 0.76, 0.8, 0.86, true)
        end
    end
    if s.money then t:AddDoubleLine("Gold", Addon.Money(s.money), 1, 1, 1, 1, 1, 1) end
    if r.crafts and #r.crafts > 0 then
        t:AddLine(" ")
        t:AddLine("Profession cooldowns", 1, 1, 1)
        for i, cd in ipairs(r.crafts) do
            local ready = i <= r.ready
            local colour = ready and GREEN or BLUE
            t:AddDoubleLine(cd.name, ready and "Ready" or duration(cd.ready - r.now), 0.88, 0.9, 0.95, unpack(colour))
        end
    end
    t:Show()
end

local function menu(button)
    local r = button:GetParent().data
    if not r or r.me then return end
    local key, hide = r.key, not r.hidden
    K.openMenu(button, {
        { text = hide and "Hide character" or "Show character", onClick = function() A.Hide(key, hide) end },
        { text = "Remove from list", onClick = function()
            K.AskBox("Remove from list", "Remove " .. r.name .. " from the list? Logging in again adds them back.",
                "Remove", function() A.Remove(key) end)
        end },
    }, 190)
end

local function tint(fs, colour)
    if type(colour) == "table" then
        fs.colorName = nil
        fs:SetTextColor(unpack(colour))
    else
        fs:SetColorName(colour or "text")
    end
end

local function classColour(fs, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then
        fs.colorName = nil
        fs:SetTextColor(c.r, c.g, c.b)
    else
        fs:SetColorName("text")
    end
end

local function classIcon(tex, class)
    local marks = DJ.Routes and DJ.Routes.MarkByKey
    local mark = marks and class and marks["c_" .. class:lower()]
    if mark and mark.coords then
        tex:SetTexture(mark.tex)
        tex:SetTexCoord(unpack(mark.coords))
        return
    end
    local atlas = class and "classicon-" .. class:lower()
    if atlas and C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) and tex.SetAtlas then
        tex:SetTexCoord(0, 1, 0, 1)
        tex:SetAtlas(atlas)
        return
    end
    local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then
        tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        tex:SetTexCoord(unpack(coords))
    else
        tex:SetTexture(K.QUESTION)
        K.Crop(tex)
    end
end

local function label(parent, size, colour, justify)
    local fs = K.T(parent, size, colour, justify, true)
    fs:SetWordWrap(true)
    if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    fs.lineSize = size
    return fs
end

local function place(fs, x, top, w, value)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", x, -top)
    fs:SetWidth(math.max(1, w))
    fs:SetText(value)
    return math.max(fs.lineSize + 1, math.ceil(fs:GetStringHeight() or 0))
end

local function rowFrame(body)
    local f = CreateFrame("Frame", nil, body)
    f:EnableMouse(true)
    K.Surface(f, "panel", 0.86, false)
    f.hover = K.solid(f:CreateTexture(nil, "BACKGROUND", nil, 1), "accent", 0.06)
    f.hover:SetAllPoints()
    f.hover:Hide()
    f.edge = K.solid(f:CreateTexture(nil, "ARTWORK"), "accent", 1)
    f.edge:SetPoint("TOPLEFT")
    f.edge:SetPoint("BOTTOMLEFT")
    f.edge:SetWidth(K.PixelUnit(f) * 2)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(30, 30)
    f.icon:SetPoint("LEFT", 11, 0)
    f.name, f.location = label(f, 14, "text"), label(f, 11, "dim")
    f.status, f.percent = label(f, 11, "dim"), label(f, 12, "text", "RIGHT")
    f.track = K.solid(f:CreateTexture(nil, "ARTWORK"), "frame", 1)
    f.track:SetHeight(6)
    f.fill = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.fill:SetTexture(K.WHITE)
    f.fill:SetHeight(6)
    f.fill:SetPoint("LEFT", f.track, "LEFT")
    f.gold = label(f, 12, "text", "RIGHT")
    f.cds = label(f, 12, "dim", "CENTER")
    f.seen = label(f, 12, "text")
    f.rest = label(f, 11, "dim")
    f.menu = K.Button(f, "", 24, 24, "ghost", "icon-chevron-down")
    f.menu:SetPoint("RIGHT", -8, 0)
    f.menu:SetScript("OnClick", menu)
    K.Tip(f.menu, "Character options")
    f:SetScript("OnEnter", function(self) self.hover:Show() tip(self) K.KeepTip(self, tip) end)
    local function leave(self) self.hover:Hide() K.DropTip(self) end
    f:SetScript("OnLeave", leave)
    f:SetScript("OnHide", leave)
    return f
end

local function drawRow(f, r, p, y, best)
    local s = r.s
    f.data = r
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetWidth(p.w)
    f:SetAlpha(r.hidden and 0.66 or 1)
    f.menu:SetShown(not r.me)
    f.edge:SetShown(r == best)
    classIcon(f.icon, r.class)
    local nameH = place(f.name, 51, 11, p.xp - 62, r.name)
    classColour(f.name, r.class)
    local where = ("Level %d"):format(s.level) .. (s.zone and "   ·   " .. s.zone or "")
    local detailH = place(f.location, 51, 14 + nameH, p.xp - 62, where)
    local h = math.max(58, 25 + nameH + detailH)
    local bar = r.frac ~= nil and not s.locked
    f.track:SetShown(bar)
    f.fill:SetShown(bar and r.frac > 0)
    f.percent:SetShown(bar)
    if bar then
        local colour = r.frac >= 1 and GREEN or BLUE
        local pct = ("%.1f"):format(r.levelPct):gsub("%.0$", "") .. "%"
        if r.points > 0 and pct == "0%" then pct = "<0.1%" end
        local status = restLine(r)
        local full = pct .. " / " .. r.capPct .. "%"
        if K.TextWidth(full, 12) + K.TextWidth(Addon.Tr(status), 11) + 12 <= p.bar then
            pct = pct .. " |cffabb4c2/ " .. r.capPct .. "%|r"
        end
        local pw = K.TextWidth(pct, 12) + 2
        place(f.percent, p.xp + p.bar - pw, 12, pw, pct)
        tint(f.percent, colour)
        local lineH = place(f.status, p.xp, 13, p.bar - pw - 6, status)
        f.track:ClearAllPoints()
        f.track:SetPoint("TOPLEFT", p.xp, -(lineH + 20))
        f.track:SetWidth(p.bar)
        f.fill:SetWidth(math.max(K.PixelUnit(f), p.bar * r.frac))
        f.fill:SetVertexColor(unpack(colour))
        h = math.max(h, lineH + 39)
    else
        h = math.max(h, 34 + place(f.status, p.xp, 22, p.bar, restLine(r)))
    end
    local money = s.money and Addon.Money(s.money, 11, false, true) or "-"
    h = math.max(h, 34 + place(f.gold, p.gold, 21, p.goldW, money))
    if p.cds then
        local text = r.ready > 0 and (r.ready .. " ready") or (r.nextAt and duration(r.nextAt - r.now) or "-")
        tint(f.cds, r.ready > 0 and GREEN or "dim")
        h = math.max(h, 34 + place(f.cds, p.cds, 21, p.cdsW, text))
    end
    f.cds:SetShown(p.cds ~= nil)
    local area = r.hidden and "Hidden" or (s.resting and "Rest area" or "")
    local seen = r.me and "Online" or DJ.Ago(s.last)
    local seenH = place(f.seen, p.seen, area ~= "" and 12 or 21, p.seenW, seen)
    tint(f.seen, r.me and GREEN or "text")
    if area ~= "" then
        local areaH = place(f.rest, p.seen, 15 + seenH, p.seenW, area)
        tint(f.rest, r.hidden and "dim" or BLUE)
        h = math.max(h, 25 + seenH + areaH)
    else
        h = math.max(h, 34 + seenH)
    end
    f.rest:SetShown(area ~= "")
    f:SetHeight(h)
    f:Show()
    return y + h + 3
end


local function summary(view, w, best, me, total, ready, count, hasCD)
    local f = view.summary
    local featured = best or me
    local gold = Addon.Money(total, 13)
    local goldW = math.max(122, math.min(math.floor(w * 0.31), K.TextWidth(gold, 16) + 16))
    local goldX = w - goldW - 14
    local readyX = goldX - (hasCD and 120 or 0)
    local countX = readyX - 110
    local title = best and "Most rested alt" or "Current character"
    local titleH = place(f.title, 60, 13, countX - 70, title)
    local nameH = place(f.name, 60, 17 + titleH, countX - 70, featured and featured.name or "-")
    if featured then
        classIcon(f.icon, featured.class)
        classColour(f.name, featured.class)
    end
    local h = math.max(66, 31 + titleH + nameH)
    local function metric(key, caption, value, x, width)
        local a = place(f[key .. "Title"], x, 13, width, caption)
        local b = place(f[key], x, a + 17, width, value)
        h = math.max(h, a + b + 30)
    end
    metric("count", "Characters", tostring(count), countX, 100)
    if hasCD then metric("ready", "Crafts ready", tostring(ready), readyX, 110) end
    f.readyTitle:SetShown(hasCD)
    f.ready:SetShown(hasCD)
    metric("balance", "Total gold", gold, goldX, goldW)
    f:SetHeight(h)
end

local function layout(view, w, hasCD)
    local head = view.head
    local p = { w = w, seenW = w < 830 and 82 or 104, cdsW = w < 830 and 92 or 115 }
    p.seen = w - p.seenW - 38
    p.cds = hasCD and (p.seen - p.cdsW - 6) or nil
    p.goldW = w < 830 and 99 or 126
    p.gold = (p.cds or p.seen) - p.goldW - (hasCD and 8 or 22)
    p.bar = math.min(264, math.floor((p.gold - 12) * 0.43))
    p.xp = p.gold - p.bar - 14
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", view.summary, "BOTTOMLEFT", 0, -8)
    head:SetWidth(w)
    local h = math.max(place(head.name, 12, 7, p.xp - 20, "Character"),
        place(head.rest, p.xp, 7, p.bar, "Rested XP"),
        place(head.gold, p.gold, 7, p.goldW, "Gold"),
        place(head.seen, p.seen, 7, p.seenW, "Last played"))
    if hasCD then h = math.max(h, place(head.cds, p.cds, 7, p.cdsW, "Cooldowns")) end
    head.cds:SetShown(hasCD)
    head:SetHeight(h + 16)
    return p
end

function A.Refresh()
    if not visible() then return end
    local view = A.view
    if not view.body then return end
    local w = math.floor(view:GetWidth() - 18)
    if w < 300 then return end
    local now = time()
    local rows, best, total, ready, hidden, count = A.List(view.includeHidden, now)
    local hasCD = Addon.ProfCooldowns and Addon.ProfCooldowns.ForCharacter ~= nil
    if hidden == 0 then view.includeHidden = false end
    local show = view.showHidden
    show:SetShown(hidden > 0)
    if hidden > 0 then
        show.label:SetText(view.includeHidden and "Hide again" or ("Show hidden (%d)"):format(hidden))
        show:SetWidth(math.max(112, K.OwnWidth(show.label) + 26))
    end
    local room = w - (hidden > 0 and show:GetWidth() + 14 or 0)
    local note = count <= 1 and "Log in on each character to add them here." or "Offline rested XP is estimated. Gains stop after 7 days without a login."
    if hidden > 0 then note = note .. " Total gold includes hidden characters." end
    view.note:SetWidth(math.max(1, room))
    view.note:SetText(note)
    view.footer:SetHeight(math.max(34, math.ceil(view.note:GetStringHeight() or 0) + 12))
    summary(view, w, best, rows[1], total, ready, count, hasCD)
    local p = layout(view, w, hasCD)
    local y = 0
    for i, data in ipairs(rows) do
        local f = view.rows[i] or rowFrame(view.body)
        view.rows[i] = f
        y = drawRow(f, data, p, y, best)
    end
    for i = #rows + 1, #view.rows do
        view.rows[i].data = nil
        view.rows[i]:Hide()
    end
    view.body:SetSize(w, math.max(1, y))
end

local function build(view)
    view.rows = {}
    local f = CreateFrame("Frame", nil, view)
    view.summary = f
    f:SetPoint("TOPLEFT", 0, -45)
    f:SetPoint("TOPRIGHT", -18, -45)
    K.Surface(f, "panel", 0.97, "borderDim")
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(36, 36)
    f.icon:SetPoint("LEFT", 14, 0)
    f.title, f.name = label(f, 11, "accent"), label(f, 16, "text")
    for _, key in ipairs({ "count", "ready", "balance" }) do
        f[key .. "Title"] = label(f, 11, "dim", "RIGHT")
        f[key] = label(f, 16, "text", "RIGHT")
    end
    local head = CreateFrame("Frame", nil, view)
    view.head = head
    head.name = label(head, 11, "dim")
    head.rest = label(head, 11, "dim")
    head.gold = label(head, 11, "dim", "RIGHT")
    head.cds = label(head, 11, "dim", "CENTER")
    head.seen = label(head, 11, "dim")
    local foot = CreateFrame("Frame", nil, view)
    view.footer = foot
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT", -18, 0)
    view.note = label(foot, 11, "dim")
    view.note:SetPoint("LEFT", 2, 0)
    local show = K.Button(foot, "Show hidden", 120, 26)
    view.showHidden = show
    show:SetPoint("RIGHT")
    show:SetScript("OnClick", function() view.includeHidden = not view.includeHidden A.Refresh() end)
    local scroll = K.ScrollFrame(view)
    view.scroll = scroll
    scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", 0, 4)
    view.body = CreateFrame("Frame", nil, scroll)
    view.body:SetSize(10, 10)
    scroll:SetScrollChild(view.body)
    if Addon.ProfCooldowns and Addon.ProfCooldowns.OnChange then Addon.ProfCooldowns.OnChange(queue) end
    for _, event in ipairs({ "PLAYER_MONEY", "PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "UPDATE_EXHAUSTION",
        "PLAYER_UPDATE_RESTING", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "TRAIT_CONFIG_UPDATED" }) do
        DJ:On(event, queue)
    end
    K.resnapHooks[#K.resnapHooks + 1] = A.Refresh
    view:HookScript("OnSizeChanged", A.Refresh)
end

function A.Attach(view)
    A.view = view
    if Addon.Search then Addon.Search.Note(view, "Rested XP", "Alts, character gold and profession cooldowns") end
    view:HookScript("OnShow", function()
        if not view.body then build(view) end
        update()
        if not view.timer and C_Timer and C_Timer.NewTicker then
            view.timer = C_Timer.NewTicker(60, update)
        end
    end)
    view:HookScript("OnHide", function()
        if view.timer then view.timer:Cancel() view.timer = nil end
    end)
end
