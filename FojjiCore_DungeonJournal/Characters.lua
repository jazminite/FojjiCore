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
    local all = {}
    for key, c in pairs(DJ.db and DJ.db.chars or {}) do
        if type(c) == "table" and type(c.alt) == "table" then all[key] = { c.name, c.class, c.alt } end
    end
    if Addon.Linked then
        for key, e, id in Addon.Linked.Each() do
            local s, own = e.alt, all[key]
            if type(s) == "table" and (not own or number(s.last) and number(own[3].last) and s.last > own[3].last and key ~= DJ.charKey) then
                all[key] = { e.who, e.class, s, id, e }
            end
        end
    end
    for key, c in pairs(all) do
        local s, id = c[3], c[4]
        if number(s.level) and number(s.last) and type(c[1]) == "string" then
            local me = key == DJ.charKey
            local there = id and Addon.Linked.Online(id)
            local hide = not me and s.hidden == true
            count = count + 1
            if number(s.money) then total = total + s.money end
            if hide then hidden = hidden + 1 end
            if not hide or showHidden then
                local r = { key = key, name = c[1], class = c[2], s = s, me = me, hidden = hide, linked = id,
                    online = me or there ~= nil and there ~= false and there == c[1],
                    capped = s.level >= cap, score = -1, ready = 0, now = now }
                if not r.capped then
                    r.frac, r.cap, r.left, r.untilLogin = A.Rest(s, now, r.online)
                    if r.frac then
                        r.points = me and s.rested or math.floor(r.frac * r.cap + 0.5)
                        r.levelPct = r.points * 100 / s.xpMax
                        r.capPct = math.floor(r.cap * 100 / s.xpMax + 0.5)
                        if not s.locked then r.score = r.levelPct end
                    end
                end
                if cd and cd.ForCharacter then
                    local _, _, crafts = cd.ForCharacter(key, now, c[5])
                    r.crafts, r.shown = crafts, cd.Together(crafts, now)
                    for _, one in ipairs(r.shown) do if one.ready <= now then r.ready = r.ready + 1 end end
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
    local mine, linked = other(key), Addon.Linked and Addon.Linked.Char(key)
    if mine then mine.alt.hidden = hide and true or nil end
    if linked and linked.alt then linked.alt.hidden = hide and true or nil end
    A.Refresh()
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

local function craftTime(r, cd)
    return cd.ready <= r.now and "Ready" or duration(cd.ready - r.now)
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
        return Addon.Tr("Log in within %s"):format(Addon.TrText(duration(r.untilLogin)))
    end
    return Addon.Tr("Full in %s"):format(Addon.TrText(duration(r.left)))
end

local function tip(row)
    local r, t = row.data, GameTooltip
    if not r or not t then return end
    local s = r.s
    t:SetOwner(row, "ANCHOR_RIGHT")
    t:AddLine(Addon.TrText(r.name), 1, 1, 1)
    t:AddLine(Addon.Tr("Level %d"):format(s.level) .. (s.zone and "   " .. s.zone or ""), 0.8, 0.83, 0.88, true)
    if r.linked then t:AddLine(Addon.TrText("Linked account"), 0.55, 0.58, 0.64) end
    if r.frac then
        t:AddLine(" ")
        t:AddDoubleLine(Addon.TrText(r.me and "Rested XP" or "Estimated rested XP"),
            Addon.TrText(("%d / %d"):format(r.points, r.cap)), 1, 1, 1, unpack(BLUE))
        t:AddDoubleLine(Addon.TrText("Of one level"), Addon.TrText(("%.1f%% / %d%%"):format(r.levelPct, r.capPct)), 1, 1, 1, unpack(BLUE))
        t:AddDoubleLine(Addon.TrText("Well Rested"), Addon.TrText(s.rank and s.rank .. " / 5" or "Base rate assumed"))
        if r.untilLogin and r.left > r.untilLogin then
            t:AddDoubleLine(Addon.TrText("Time to full rest"), Addon.TrText(duration(r.left)))
            t:AddLine(Addon.TrText(r.untilLogin == 0 and "Rested XP stopped building after seven days. Log in to start earning it again."
                or "Log in at least once every seven days to keep earning rested XP."), 0.76, 0.8, 0.86, true)
        end
    end
    if s.money then t:AddDoubleLine(Addon.TrText("Gold"), Addon.Money(s.money), 1, 1, 1, 1, 1, 1) end
    if r.crafts and #r.crafts > 0 then
        t:AddLine(" ")
        t:AddLine(Addon.TrText("Profession cooldowns"), 1, 1, 1)
        for _, cd in ipairs(r.crafts) do
            t:AddDoubleLine(("|T%s:14:14:0:0:64:64:5:59:5:59|t "):format(cd.icon) .. Addon.TrText(cd.name),
                Addon.TrText(craftTime(r, cd)), 0.88, 0.9, 0.95, unpack(cd.ready <= r.now and GREEN or BLUE))
        end
    end
    t:Show()
end

function A.Unlink(id)
    for _, acc in ipairs(Addon.Linked.Accounts()) do
        if acc.id == id then
            K.AskBox("Unlink account", Addon.Tr("Unlink %s’s account? Its characters and cooldowns will disappear from this list."):format(acc.name or "?"),
                "Unlink", function() Addon.Linked.Unlink(id) end)
        end
    end
end
function A.Link()
    local target = UnitExists("target") and UnitIsPlayer("target") and not UnitIsUnit("target", "player") and Addon.FullName and Addon.FullName("target")
    K.NameBox("Character on the account to link", target or "", "Link", function(name)
        local ok, why = Addon.Linked.Ask(name)
        if ok then Addon.Print(Addon.Tr("Asking %s."):format(name)) elseif why then Addon.Print(why) end
        return ok
    end)
end
function A.LinkMenu(button)
    local items = {}
    for _, acc in ipairs(Addon.Linked.Accounts()) do
        items[#items + 1] = { text = acc.name or "?", title = true }
        items[#items + 1] = { text = Addon.Tr("%d characters   ·   %s"):format(acc.chars, acc.online and Addon.Tr("online") or Addon.Tr("seen %s"):format(DJ.Ago(acc.seen or 0))), disabled = true }
        items[#items + 1] = { text = "Unlink", onClick = function() A.Unlink(acc.id) end }
    end
    if #items == 0 then A.Link() return end
    items[#items + 1] = { text = "Link another account", onClick = A.Link }
    K.openMenu(button, items, 230)
end

local function menu(button)
    local r = button:GetParent().data
    if not r or r.me then return end
    local key, hide = r.key, not r.hidden
    if r.linked then
        K.openMenu(button, {
            { text = hide and "Hide character" or "Show character", onClick = function() A.Hide(key, hide) end },
            { text = "Unlink this account", onClick = function() A.Unlink(r.linked) end },
        }, 190)
        return
    end
    K.openMenu(button, {
        { text = hide and "Hide character" or "Show character", onClick = function() A.Hide(key, hide) end },
        { text = "Remove from list", onClick = function()
            K.AskBox("Remove from list", Addon.Tr("Remove %s from the list? They’ll return on their next login."):format(r.name),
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

local function measure(fs, width, value)
    fs:SetWidth(math.max(1, width))
    fs:SetText(value)
    return math.max(fs.lineSize + 1, math.ceil(fs:GetStringHeight() or 0))
end

local function position(fs, x, y)
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", x, math.floor(y + 0.5))
end

local function cell(fs, x, width, value)
    position(fs, x, 0)
    return measure(fs, width, value)
end

local function pair(a, b, x, width, first, second, gap)
    b:SetShown(second ~= nil)
    if not second then return cell(a, x, width, first) end
    local h1 = measure(a, width, first)
    local h2 = measure(b, width, second)
    position(a, x, (h2 + gap) / 2)
    position(b, x, -(h1 + gap) / 2)
    return h1 + h2 + gap
end

local function line(parent, vertical, tone, weight)
    local rule = K.solid(parent:CreateTexture(nil, "BORDER"), tone or "borderDim")
    K.PixelLine(rule, vertical, weight)
    return rule
end

local function portrait(f, size, level)
    local frame = DJ.Kit.Portrait(f, size)
    frame:SetPoint("LEFT", level and 13 or 17, 0)
    f.icon = frame.face
    f.ring = frame.ring
    if not level then return end
    local rim = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    rim:SetTexture(DJ.Glyph("ui-disc"), nil, nil, "TRILINEAR")
    rim:SetSize(21, 21)
    rim:SetPoint("CENTER", frame, "BOTTOMLEFT", 5, 5)
    local badge = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    badge:SetTexture(DJ.Glyph("ui-disc"), nil, nil, "TRILINEAR")
    badge:SetPoint("CENTER", rim)
    K.paint(function()
        rim:SetVertexColor(K.C("border"))
        badge:SetVertexColor(K.C("frame"))
    end)
    local function resize()
        local inner = 21 - 2 * K.PixelUnit(frame)
        badge:SetSize(inner, inner)
    end
    K.ScaleLayout(frame, resize)
    resize()
    f.level = K.T(frame, 10, "white", "CENTER", true)
    f.level:SetPoint("CENTER", badge)
end

local function identity(f, r)
    classIcon(f.icon, r.class)
    classColour(f.name, r.class)
    local c = r.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[r.class]
    if c then f.ring:SetVertexColor(c.r, c.g, c.b, 0.72) else f.ring:SetVertexColor(K.C("border")) end
end

local function rowFrame(body)
    local f = CreateFrame("Frame", nil, body)
    f:EnableMouse(true)
    f.bg = K.solid(f:CreateTexture(nil, "BACKGROUND"), "panel")
    f.bg:SetAllPoints()
    f.wash = DJ.Kit.Gradient(f, "HORIZONTAL", DJ.Colors.accent, 0.16, 0, "BACKGROUND", 1)
    f.wash:SetPoint("TOPLEFT")
    f.wash:SetPoint("BOTTOMLEFT")
    f.hover = K.solid(f:CreateTexture(nil, "BACKGROUND", nil, 2), "accent", 0.06)
    f.hover:SetAllPoints()
    f.hover:Hide()
    local rule = line(f)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    f.edge = line(f, true, "accent", 2)
    f.edge:SetPoint("TOPLEFT")
    f.edge:SetPoint("BOTTOMLEFT")
    portrait(f, 35, true)
    f.name, f.location = label(f, 13, "text"), label(f, 11, "dim")
    f.link = K.Glyph(f, "icon-link", 12, "dim")
    f.status, f.percent = label(f, 11, "dim"), label(f, 12, "text", "RIGHT")
    f.track = K.solid(f:CreateTexture(nil, "ARTWORK"), "frame", 1)
    f.track:SetHeight(5)
    f.fill = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.fill:SetTexture(K.WHITE)
    f.fill:SetHeight(5)
    f.fill:SetPoint("LEFT", f.track, "LEFT")
    f.gold = label(f, 12, "text", "RIGHT")
    f.cds = label(f, 12, "dim")
    f.crafts = {}
    f.seen = label(f, 12, "text")
    f.rest = label(f, 11, "dim")
    f.menu = K.WindowControl(f, "icon-chevron-down", 28)
    f.menu:SetPoint("RIGHT", -6, 0)
    f.menu:SetScript("OnClick", menu)
    K.Tip(f.menu, "Character options")
    f:SetScript("OnEnter", function(self) self.hover:Show() tip(self) K.KeepTip(self, tip) end)
    local function leave(self) self.hover:Hide() K.DropTip(self) end
    f:SetScript("OnLeave", leave)
    f:SetScript("OnHide", leave)
    return f
end

local CRAFT, STEP = 20, 25
local function drawCrafts(f, r, p, h)
    local list = p.cds and r.shown or {}
    local tall = math.ceil(#list / p.cdCols) * STEP - (STEP - CRAFT)
    h = math.max(h, tall + 20)
    local top = math.floor((h - tall) / 2 + 0.5)
    for i, cd in ipairs(list) do
        local c = f.crafts[i]
        if not c then
            c = { icon = K.Icon(f, CRAFT), text = K.T(f, 12, "text", "LEFT", true) }
            f.crafts[i] = c
        end
        local name = #list == 1 and (#r.crafts > 1 and "Transmutes" or cd.name)
        local detailed = name and K.TextWidth(name, 11, f) + 35 <= p.cdsW
        c.icon:SetIcon(cd.icon)
        c.icon:ClearAllPoints()
        c.text:ClearAllPoints()
        if detailed then
            c.icon:SetSize(26, 26)
            c.icon:SetPoint("LEFT", p.cds, 0)
            if not c.name then
                c.name = K.T(f, 11, "dim", "LEFT", true)
                c.name:SetPoint("LEFT", c.icon, "RIGHT", 7, 8)
            end
            c.name:SetText(name)
            c.name:Show()
            c.text:SetPoint("LEFT", c.icon, "RIGHT", 7, -8)
        else
            c.icon:SetSize(CRAFT, CRAFT)
            c.icon:SetPoint("TOPLEFT", p.cds + (i - 1) % p.cdCols * p.cdCell, -(top + math.floor((i - 1) / p.cdCols) * STEP))
            c.text:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
            if c.name then c.name:Hide() end
        end
        c.text:SetText(craftTime(r, cd))
        tint(c.text, cd.ready <= r.now and GREEN or "text")
        c.icon:Show()
        c.text:Show()
    end
    for i = #list + 1, #f.crafts do
        local c = f.crafts[i]
        c.icon:Hide()
        c.text:Hide()
        if c.name then c.name:Hide() end
    end
    return h
end

local function percent(r)
    local pct = ("%.1f"):format(r.levelPct):gsub("%.0$", "") .. "%"
    return r.points > 0 and pct == "0%" and "<0.1%" or pct
end

local function drawRest(f, r, p)
    local bar = r.frac ~= nil and not r.s.locked
    f.track:SetShown(bar)
    f.fill:SetShown(bar and r.frac > 0)
    f.percent:SetShown(bar)
    local status = restLine(r)
    if not bar then return cell(f.status, p.xp, p.bar, status) end
    local colour = r.frac >= 1 and GREEN or BLUE
    local pct = percent(r)
    local full = pct .. " / " .. r.capPct .. "%"
    if K.TextWidth(full, 12, f) + K.TextWidth(status, 11, f) + 12 <= p.bar then
        pct = pct .. " |cffabb4c2/ " .. r.capPct .. "%|r"
    end
    local pw = K.TextWidth(pct, 12, f) + 2
    local lineH = math.max(measure(f.percent, pw, pct), measure(f.status, p.bar - pw - 6, status))
    tint(f.percent, colour)
    local height = lineH + 12
    position(f.percent, p.xp + p.bar - pw, 6)
    position(f.status, p.xp, 6)
    f.track:ClearAllPoints()
    f.track:SetPoint("LEFT", p.xp, -math.floor((height - 5) / 2))
    f.track:SetWidth(p.bar)
    f.fill:SetWidth(math.max(K.PixelUnit(f), p.bar * r.frac))
    f.fill:SetVertexColor(unpack(colour))
    return height
end

local function closeMenu(f)
    if Addon.OptionsMenu and Addon.OptionsMenu.IsOpen(f.menu) then Addon.OptionsMenu.Close() end
end

local function drawRow(f, r, p, y, best, index)
    local s = r.s
    if f.data and (f.data.key ~= r.key or f.data.hidden ~= r.hidden or f.data.linked ~= r.linked) then
        closeMenu(f)
        K.DropTip(f)
    end
    f.data = r
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", 0, -y)
    f:SetWidth(p.w)
    f:SetAlpha(r.hidden and 0.66 or 1)
    f.bg:SetAlpha(index % 2 == 0 and 0.6 or 0.87)
    f.menu:SetShown(not r.me)
    f.edge:SetShown(r == best)
    f.wash:SetShown(r == best)
    f.wash:SetWidth(p.xp + 28)
    identity(f, r)
    f.level:SetText(s.level)
    local room = p.xp - 70 - (r.linked and 18 or 0)
    local h = pair(f.name, f.location, 58, room, r.name, s.zone, 4)
    f.link:SetShown(r.linked ~= nil)
    if r.linked then
        f.link:ClearAllPoints()
        f.link:SetPoint("LEFT", f.name, "LEFT", math.min(room, K.TextWidth(r.name, 13, f)) + 6, 0)
    end
    local bare = p.cds ~= nil and #(r.shown or {}) == 0
    f.cds:SetShown(bare)
    if bare then
        f.cds:ClearAllPoints()
        f.cds:SetPoint("LEFT", p.cds, 0)
        f.cds:SetText("-")
    end
    local area = r.hidden and "Hidden" or s.resting and "Rest area" or nil
    local seen = r.online and "Online" or DJ.Ago(s.last)
    local seenH = pair(f.seen, f.rest, p.seen, p.seenW, seen, area, 3)
    tint(f.seen, r.online and GREEN or "text")
    tint(f.rest, r.hidden and "dim" or BLUE)
    local coinH = cell(f.gold, p.gold, p.goldW, r.money)
    h = math.max(56, math.max(h, drawRest(f, r, p), coinH, seenH) + 20)
    h = drawCrafts(f, r, p, h)
    f:SetHeight(h)
    f:Show()
    if GameTooltip and GameTooltip:IsShown() and GameTooltip:IsOwned(f) then tip(f) end
    return y + h
end

local function summary(view, w, best, me, total, ready, count, hasCD)
    local f = view.summary
    local featured = best or me
    local gold = Addon.Money(total, 14)
    local gap = w < 820 and 12 or 20
    local goldW = math.max(math.floor(w * 0.18), K.TextWidth(gold, 16, f) + 2)
    local goldX = w - goldW - gap
    local function span(caption, fraction)
        return math.max(math.floor(w * fraction), K.TextWidth(caption, 11, f) + gap + 26)
    end
    local readyX = goldX - (hasCD and span("Crafts ready", 0.17) or 0)
    local countX = readyX - span("Characters", 0.15)
    f.wash:SetWidth(countX)
    f.rule:SetWidth(countX)
    local title = best and Addon.Tr("Most rested alt") .. "   ·   " .. percent(best) or "Current character"
    local h = pair(f.title, f.name, 72, countX - gap - 80, title, featured and featured.name or "-", 4)
    if featured then identity(f, featured) end
    local function metric(key, caption, value, x, width)
        position(f[key .. "Line"], x - gap, 0)
        local item = f[key .. "Title"]
        local labelH = measure(item, width - 20, caption)
        local valueH = measure(f[key], width, value)
        position(item, x + 20, (valueH + 5) / 2)
        position(f[key], x, -(labelH + 5) / 2)
        h = math.max(h, labelH + valueH + 5)
    end
    metric("count", "Characters", tostring(count), countX, readyX - countX - gap - 5)
    if hasCD then metric("ready", "Crafts ready", tostring(ready), readyX, goldX - readyX - gap - 5) end
    tint(f.ready, ready > 0 and GREEN or "dim")
    f.readyTitle:SetShown(hasCD)
    f.readyLine:SetShown(hasCD)
    f.readyIcon:SetShown(hasCD)
    f.ready:SetShown(hasCD)
    metric("balance", "Total gold", gold, goldX, goldW)
    f:SetHeight(math.max(68, h + 24))
end

local TOP, GAP = 45, 11
local function layout(view, w, hasCD, rows)
    local head = view.head
    local most, wide, coins = 0, K.TextWidth("2d 10h", 12, head), 0
    for _, r in ipairs(rows) do
        r.money = r.s.money and Addon.Money(r.s.money, 11, false, true) or "-"
        coins = math.max(coins, K.TextWidth(r.money, 12, head))
        for i, cd in ipairs(r.shown or {}) do most, wide = math.max(most, i), math.max(wide, K.TextWidth(craftTime(r, cd), 12, head)) end
    end
    local seenW = math.max(math.floor(w * 0.115), K.TextWidth("Last played", 11, head) + 2)
    local p = { w = w, seenW = seenW, cdCols = 1 }
    local gap = w < 830 and 16 or 24
    p.seen = w - p.seenW - 36
    p.goldW = math.max(math.floor(w * 0.095), coins + 3)
    p.gold = p.seen - gap - p.goldW
    p.cdCell = CRAFT + 18 + wide
    local span = p.gold - gap
    if hasCD then
        if most > 1 and span - 2 * p.cdCell >= 408 then p.cdCols = 2 end
        local minimal = math.max(p.cdCell * p.cdCols - 8, K.TextWidth("Cooldowns", 11, head))
        p.cdsW = math.max(minimal, math.min(math.floor(w * 0.18), span - 400))
        p.cds = span - p.cdsW
        span = p.cds - gap
    end
    p.bar = math.min(232, math.floor(span * 0.45))
    p.xp = span - p.bar
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", view.summary, "BOTTOMLEFT", 0, -GAP)
    head:SetWidth(w)
    local h = math.max(cell(head.name, 13, p.xp - 20, "Character"),
        cell(head.rest, p.xp, p.bar, "Rested XP"),
        cell(head.gold, p.gold, p.goldW, "Gold"),
        cell(head.seen, p.seen, p.seenW, "Last played"))
    if hasCD then h = math.max(h, cell(head.cds, p.cds, p.cdsW, "Cooldowns")) end
    head.cds:SetShown(hasCD)
    head:SetHeight(h + 17)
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
    local link = view.link
    if link then
        link.label:SetText(Addon.Linked.Any() and "Linked accounts" or "Link other account")
        link:SetWidth(K.OwnWidth(link.label) + 40)
    end
    local show = view.showHidden
    show:SetShown(hidden > 0)
    if hidden > 0 then
        show.label:SetText(view.includeHidden and "Hide again" or Addon.Tr("Show hidden (%d)"):format(hidden))
        show:SetWidth(math.max(112, K.OwnWidth(show.label) + 26))
    end
    local taken = link and link:GetWidth() + 14 or 0
    show:SetPoint("RIGHT", -taken + (link and 6 or 0), 0)
    local room = w - (hidden > 0 and show:GetWidth() + 14 or 0) - taken - 22
    local note = count <= 1 and "Log in on each character to add them here." or "Offline rested XP is estimated. Gains stop after 7 days without a login."
    if hidden > 0 then note = Addon.Tr(note) .. " " .. Addon.Tr("Total gold includes hidden characters.") end
    view.note:SetWidth(math.max(1, room))
    view.note:SetText(note)
    view.footer:SetHeight(math.max(34, math.ceil(view.note:GetStringHeight() or 0) + 12))
    summary(view, w, best, rows[1], total, ready, count, hasCD)
    local p = layout(view, w, hasCD, rows)
    local y = 0
    for i, data in ipairs(rows) do
        local f = view.rows[i] or rowFrame(view.body)
        view.rows[i] = f
        y = drawRow(f, data, p, y, best, i)
    end
    for i = #rows + 1, #view.rows do
        closeMenu(view.rows[i])
        view.rows[i].data = nil
        view.rows[i]:Hide()
    end
    view.body:SetSize(w, math.max(1, y))
    local roomForList = view:GetHeight() - TOP - GAP - view.summary:GetHeight() - view.head:GetHeight() - view.footer:GetHeight()
    local inset = math.max(0, math.floor(roomForList - y - 10))
    view.footer:ClearAllPoints()
    view.footer:SetPoint("BOTTOMLEFT", 0, inset)
    view.footer:SetPoint("BOTTOMRIGHT", -18, inset)
end

local function build(view)
    view.rows = {}
    local f = CreateFrame("Frame", nil, view)
    view.summary = f
    f:SetPoint("TOPLEFT", 0, -TOP)
    f:SetPoint("TOPRIGHT", -18, -TOP)
    K.Surface(f, "panel", 0.96, false)
    f.wash = DJ.Kit.Gradient(f, "HORIZONTAL", DJ.Colors.accent, 0.21, 0, "BACKGROUND", 1)
    f.wash:SetPoint("TOPLEFT")
    f.wash:SetPoint("BOTTOMLEFT")
    local stars = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    stars:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\Themes\\pat-stars")
    stars:SetTexCoord(0, 1, 0.35, 0.65)
    stars:SetPoint("TOPLEFT")
    stars:SetPoint("BOTTOMLEFT")
    stars:SetWidth(236)
    K.paint(function() stars:SetVertexColor(K.C("accent")) end)
    stars:SetAlpha(0.18)
    f.rule = K.Rule(f, 0.95)
    f.rule:SetPoint("TOPLEFT")
    portrait(f, 43)
    f.title, f.name = K.Lift(label(f, 11, "accent")), K.Lift(label(f, 17, "text"))
    local function metric(key, icon)
        local rule = line(f, true, "border")
        rule:SetHeight(34)
        local caption = label(f, 11, "dim")
        local mark = K.Glyph(f, icon, 14, "accent")
        mark:SetPoint("RIGHT", caption, "LEFT", -6, 0)
        f[key .. "Title"], f[key .. "Line"], f[key .. "Icon"] = caption, rule, mark
        f[key] = label(f, 16, "white")
    end
    metric("count", "ui-party")
    metric("ready", "icon-clock")
    metric("balance", "qol-coins")
    local head = CreateFrame("Frame", nil, view)
    view.head = head
    K.Surface(head, "field", 0.79, false)
    local rule = line(head)
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    head.name = label(head, 11, "dim")
    head.rest = label(head, 11, "dim")
    head.gold = label(head, 11, "dim", "RIGHT")
    head.cds = label(head, 11, "dim")
    head.seen = label(head, 11, "dim")
    local foot = CreateFrame("Frame", nil, view)
    view.footer = foot
    view.note = label(foot, 11, "dim")
    view.note:SetPoint("LEFT", 22, 0)
    local info = K.Glyph(foot, "icon-info", 14, "dim")
    info:SetPoint("LEFT", 1, 0)
    local show = K.Button(foot, "Show hidden", 120, 26)
    view.showHidden = show
    show:SetPoint("RIGHT")
    show:SetScript("OnClick", function() view.includeHidden = not view.includeHidden A.Refresh() end)
    if Addon.Linked then
        view.link = K.Button(foot, "Link other account", 150, 26, nil, "icon-link")
        view.link:SetPoint("RIGHT")
        view.link:SetScript("OnClick", A.LinkMenu)
        Addon.Linked.OnChange(queue)
    end
    local scroll = K.ScrollFrame(view)
    view.scroll = scroll
    scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT", foot, "TOPRIGHT", 0, 7)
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
        if Addon.Linked then Addon.Linked.Look() end
        update()
        if not view.timer and C_Timer and C_Timer.NewTicker then
            view.timer = C_Timer.NewTicker(60, update)
        end
    end)
    view:HookScript("OnHide", function()
        if view.timer then view.timer:Cancel() view.timer = nil end
    end)
end
