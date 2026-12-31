local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Krillion: seven WoW prompts a day, 25 seconds each. Any answer that fits
-- scores; the rarer it is, the deeper you dive.
local KR = {}
Games.Krillion = KR

local ROUND, PER_DAY, PAUSE = 25, 7, 1.6
local W, H = 668, 624
local TIERS = {
    { name = "Shallows", pts = 10, color = { 0.62, 0.62, 0.62 } },
    { name = "Too Clever", pts = 15, color = { 0.90, 0.90, 0.90 } },
    { name = "Kelp Forest", pts = 30, color = { 0.12, 1.00, 0.00 } },
    { name = "Rare", pts = 60, color = { 0.00, 0.44, 0.87 } },
    { name = "Deep Cut", pts = 85, color = { 0.64, 0.21, 0.93 } },
    { name = "One in a Krillion", pts = 100, color = { 1.00, 0.50, 0.00 } },
}
local MISS = { 1.00, 0.48, 0.42 }
local SOFT = { 0.74, 0.76, 0.80 }
local ACCENT = { 0.30, 0.86, 0.95 }
local GOLD = { 1.00, 0.82, 0.20 }
local PLATE = Games.Plate
local MEDIA = Games.Media
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
-- tier colours lifted where needed so the names read on a dark plate
for _, t in ipairs(TIERS) do
    local r, g, b = Games.Readable(t.color[1], t.color[2], t.color[3])
    t.read = { r, g, b }
end

local win
local floor, max, min = math.floor, math.max, math.min

local function commas(n)
    local s = tostring(floor(n or 0))
    while true do
        local k
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then break end
    end
    return s
end
local function hexOf(c) return ("%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end
local function tierText(t) return "|cff" .. hexOf(TIERS[t].read) .. TIERS[t].name .. "|r" end
local function soft(text) return "|cff" .. hexOf(SOFT) .. text .. "|r" end

---------------------------------------------------------------- prompts

local prompts
-- words that are typed more than one way: "four horsemen" / "4 horsemen", "warcraft iii" / "warcraft 3"
local SAME = { zero = "0", one = "1", two = "2", three = "3", four = "4", five = "5", six = "6", seven = "7", eight = "8",
    nine = "9", ten = "10", thousand = "1000", ii = "2", iii = "3", n = "and", mister = "mr", doctor = "dr", mt = "mount" }
local function norm(text, strip)
    text = " " .. (text or ""):lower():gsub("&", " and "):gsub("[%(%)]", " ") .. " "
    text = text:gsub("%s+the%s+", " "):gsub("%s+the%s+", " "):gsub("^%s+an?%s+", " ")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local changed = true
    while changed do
        changed = false
        for _, w in ipairs(strip or {}) do
            local pat = w:gsub("%p", "%%%0")
            local a, b
            text, a = text:gsub("^" .. pat .. "%s+", "")
            text, b = text:gsub("%s+" .. pat .. "$", "")
            if a + b > 0 then changed = true end
        end
    end
    return (text:gsub("%a+", SAME):gsub("[^%w]", ""))
end
local function load()
    if prompts then return prompts end
    prompts = {}
    for _, p in ipairs(Games.KrillionData or {}) do
        local entry = { q = p.q, c = p.c, strip = p.strip, answers = {}, keys = {} }
        for part in p.a:gmatch("[^;]+") do
            local names, tier = part:match("^%s*(.-)=(%d)%s*$")
            tier = tonumber(tier)
            if names and tier then
                local a = { tier = tier }
                for name in names:gmatch("[^|]+") do
                    name = name:gsub("^%s+", ""):gsub("%s+$", "")
                    a.name = a.name or name
                    local k = norm(name, p.strip)
                    if k ~= "" and not entry.keys[k] then entry.keys[k] = a end
                end
                entry.answers[#entry.answers + 1] = a
            end
        end
        entry.best = 0
        for _, a in pairs(entry.keys) do entry.best = max(entry.best, TIERS[a.tier].pts) end
        prompts[#prompts + 1] = entry
    end
    return prompts
end

local function distance(a, b, cap)
    local la, lb = #a, #b
    if math.abs(la - lb) > cap then return cap + 1 end
    local prev, prev2 = {}, nil
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        local cur, best = { [0] = i }, i
        local ca, pa = a:byte(i), a:byte(i - 1)
        for j = 1, lb do
            local cb = b:byte(j)
            local d = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca == cb and 0 or 1))
            if prev2 and j > 1 and ca ~= cb and ca == b:byte(j - 1) and pa == cb then
                d = min(d, prev2[j - 2] + 1)
            end
            cur[j] = d
            if d < best then best = d end
        end
        if best > cap then return cap + 1 end
        prev2, prev = prev, cur
    end
    return prev[lb]
end

-- the answer a typed guess counts as, allowing a small typo
local function judge(p, text)
    local k = norm(text, p.strip)
    if k == "" then return nil end
    if p.keys[k] then return p.keys[k] end
    -- plurals: "night elves", "gnomes", "wolves", "harpies"; and "boot" for "boots"
    for _, alt in ipairs({ (k:gsub("ves$", "f")), (k:gsub("ies$", "y")), (k:gsub("es$", "")), (k:gsub("s$", "")), #k >= 3 and k .. "s" or k }) do
        if alt ~= k and p.keys[alt] then return p.keys[alt] end
    end
    local cap = #k >= 9 and 2 or (#k >= 5 and 1 or 0)
    if cap == 0 then return nil end
    -- a short guess has to start with the right letter: "gouge" is not a slip for "rouge"
    local first = cap == 1 and k:byte(1) or nil
    local hit, hitD, tie
    for key, a in pairs(p.keys) do
        local d = (not first or key:byte(1) == first) and distance(k, key, cap) or cap + 1
        if d <= cap then
            if not hitD or d < hitD then hit, hitD, tie = a, d, false
            elseif d == hitD and a ~= hit then tie = true end
        end
    end
    if hit and not tie then return hit end
    return nil
end
KR.Judge = function(i, text) return judge(load()[i], text) end

---------------------------------------------------------------- days

local function realmNow()
    local now = (GetServerTime and GetServerTime()) or time()
    if GetGameTime then
        local h, m = GetGameTime()
        if type(h) == "number" and type(m) == "number" then
            local off = (h * 3600 + m * 60) - (now % 86400)
            off = floor(off / 900 + 0.5) * 900
            if off > 50400 then off = off - 86400 elseif off < -50400 then off = off + 86400 end
            return now + off
        end
    end
    return now
end
local EPOCH = 1792108800
local function today() return max(0, floor((realmNow() - EPOCH) / 86400)) end
local function nextIn()
    local left = max(0, EPOCH + (today() + 1) * 86400 - realmNow())
    return ("%d:%02d:%02d"):format(floor(left / 3600), floor(left / 60) % 60, left % 60)
end

local order
local function dayPrompts(day)
    local list = load()
    if not order then
        order = {}
        for i = 1, #list do order[i] = i end
        local s = 20261107
        for i = #order, 2, -1 do
            s = (s * 16807) % 2147483647
            local j = s % i + 1
            order[i], order[j] = order[j], order[i]
        end
        -- the same kind of question never comes twice within three
        for i = 2, #order do
            local a, b = list[order[i - 1]].c, order[i - 2] and list[order[i - 2]].c
            local c = list[order[i]].c
            if c == a or c == b then
                for j = i + 1, #order do
                    local d = list[order[j]].c
                    if d ~= a and d ~= b then
                        order[i], order[j] = order[j], order[i]
                        break
                    end
                end
            end
        end
    end
    local out = {}
    for k = 0, PER_DAY - 1 do out[#out + 1] = order[(day * PER_DAY + k) % #order + 1] end
    return out
end

local function store()
    FojjiCoreDB.krillion = FojjiCoreDB.krillion or {}
    local s = FojjiCoreDB.krillion
    s.stats = s.stats or { played = 0, best = 0, total = 0 }
    s.guild = s.guild or {}
    local d = today()
    if s.day ~= d then
        s.day, s.answers, s.qStart, s.done, s.sent = d, {}, nil, nil, nil
        s.guild = {}
    end
    return s
end
local function depth(answers)
    local pts = 0
    for _, a in ipairs(answers or {}) do pts = pts + (a.pts or 0) end
    return pts * 10
end

-- A perfect answer is the best accepted answer for this prompt. Not every
-- question has a legendary answer. Keep metres for the daily competition.
local function course(r)
    local pool, total = load(), 0
    for i, id in ipairs(r.list) do
        local old = r.answers[i]
        total = total + max(pool[id].best, old and old.pts or 0)
    end
    return total * 10
end
local function percentage(r)
    return min(10000, floor(10000 * depth(r.answers) / max(1, course(r)) + 0.5))
end
local function percentText(n)
    if n == 10000 then return "100%" end
    return ("%.1f%%"):format(min(99.9, n / 100))
end
local function remember(r)
    if not r.practice and r.done and r.list then
        r.stats.bestRate = max(percentage(r), r.stats.bestRate or 0)
    end
end
local function dailyList(s)
    -- Keep today's saved deal when an update adds new questions.
    if s.list and not s.listDay and (#(s.answers or {}) > 0 or s.done) then s.listDay = s.day end
    if not s.list or #s.list ~= PER_DAY or s.listDay ~= s.day then
        s.list, s.listDay = dayPrompts(s.day), s.day
    end
    return s.list
end
local function cardId(s)
    return table.concat(dailyList(s), ".")
end

---------------------------------------------------------------- guild board

local function me() return FDJ.PlayerName() end
local plain = Games.Key
local refreshBoard
local function share(force)
    if not (Games.CanShare and Games.CanShare()) then return end
    if not (IsInGuild and IsInGuild()) or not FDJ.Comm then return end
    local s = store()
    if not s.done then return end
    if not force and time() - (s.sent or 0) < 3600 then return end
    s.sent = time()
    FDJ.Comm.Send("KR", ("B~%d~%d~%s"):format(s.day, depth(s.answers), cardId(s)), "GUILD")
end
C_Timer.After(45, function() if FojjiCoreDB then share() end end)
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "KR" or channel ~= "GUILD" or type(payload) ~= "string" then return end
    if plain(who) == plain(me()) then return end
    local day, m, id = payload:match("^B~(%d+)~(%d+)~([%d.]+)$")
    day, m = tonumber(day), tonumber(m)
    if not day or day ~= today() or m > PER_DAY * 1000 then return end
    if not FojjiCoreDB then return end
    local s = store()
    if cardId(s) ~= id or m > course(s) then return end
    local board = s.guild
    local k = Games.Slot(board, who)
    if not k then return end
    local was = board[k]
    board[k] = { day = day, m = m, id = id, full = Games.Fuller(was and was.full, who) }
    if win and win.board:IsVisible() and not win.board.pending then
        win.board.pending = true
        C_Timer.After(.3, function() win.board.pending = nil refreshBoard() end)
    end
end)

---------------------------------------------------------------- shared pieces

local sound = Games.Sound("krillion")
local loop
local GAUGE_W, GAUGE_H = 167, H - 102
local function art(f, name, size, layer)
    local t = f:CreateTexture(nil, layer or "ARTWORK", nil, 4)
    t:SetTexture(MEDIA .. "dive-" .. name, nil, nil, "TRILINEAR")
    t:SetSize(size, size)
    return t
end
local function ocean(frac)
    if not win or not win.backdrop then return end
    local d = min(1, max(0, frac))
    local off = 0.34 * d
    win.backdrop:SetTexCoord(0, 1, off, off + 0.66)
    win.backdrop:SetVertexColor(1 - .30*d, 1 - .21*d, 1 - .09*d)
end
local function glass(parent, w, h, alpha)
    local p = Games.Chip(parent, w, h)
    p:SetFill(.019, .060, .115, alpha or .78)
    p:SetEdge(.32, .74, .94, .19)
    p.text:Hide()
    return p
end
local function label(parent, size, color, justify, value)
    local l = Kit.Text(parent, size, color, justify)
    if value then l:SetText(value) end
    return l
end
local function surface(f, text)
    local l = label(f, 11, ACCENT, "CENTER", text)
    l:SetPoint("TOP", 0, -17)
    return l
end
local function playDepth(tier, ratio)
    if tier == 6 then sound.Play("dive-legend")
    elseif tier >= 5 then sound.Play("dive-rare")
    elseif ratio > .68 then sound.Play("dive-deep")
    elseif ratio > .32 then sound.Play("dive-mid")
    else sound.Play("dive-shallow") end
end

local function makeGauge(parent)
    local g = glass(parent, GAUGE_W, GAUGE_H, .74)
    g.max, g.shown, g.target, g.tubeH = 1, 0, 0, GAUGE_H - 148
    surface(g, "DEPTH")
    g.value = label(g, 24, C.white, "CENTER")
    g.value:SetPoint("TOP", 0, -34)
    g.goal = label(g, 13, SOFT, "CENTER")
    g.goal:SetPoint("BOTTOM", 0, 17)
    local tube = CreateFrame("Frame", nil, g)
    tube:SetPoint("TOPLEFT", 34, -95)
    tube:SetSize(3, g.tubeH)
    Kit.Fill(tube, ACCENT, .20)
    g.water = tube:CreateTexture(nil, "ARTWORK")
    g.water:SetPoint("TOPLEFT")
    g.water:SetPoint("TOPRIGHT")
    g.water:SetColorTexture(.42, .87, 1, .93)
    g.band = tube:CreateTexture(nil, "BORDER")
    g.band:SetColorTexture(.38, .92, 1, .34)
    g.band:SetWidth(10)
    g.goalTick = tube:CreateTexture(nil, "ARTWORK")
    g.goalTick:SetSize(25, 4)
    g.goalTick:SetColorTexture(1, .83, .4, 1)
    function g:Reach(base, gain)
        self.band:SetShown(gain > 0)
        self.goalTick:SetShown(gain > 0)
        if gain == 0 then return end
        local y = -self.tubeH * base / self.max
        local length = self.tubeH * gain / self.max
        self.band:ClearAllPoints()
        self.band:SetPoint("TOP", tube, "TOP", 0, y)
        self.band:SetHeight(max(1, length))
        self.goalTick:ClearAllPoints()
        self.goalTick:SetPoint("CENTER", tube, "TOP", 0, y-length)
    end
    g.marker = art(g, "diver", 41, "OVERLAY")
    local glow = g:CreateTexture(nil, "BORDER")
    glow:SetTexture(UI .. "glow-soft")
    glow:SetSize(72, 72)
    glow:SetPoint("CENTER", g.marker)
    glow:SetVertexColor(.25,.85,1,.40)
    glow:SetBlendMode("ADD")
    g.marks, g.layers = {}, {}
    for i, name in ipairs({ "Surface", "Sunlit", "Twilight", "Midnight", "Abyss" }) do
        local y = -g.tubeH * (i - 1) / 4
        local zone = g:CreateTexture(nil, "BACKGROUND", nil, 2)
        zone:SetColorTexture(.24, .75, 1, 1)
        zone:SetPoint("LEFT", tube, "TOPLEFT", -26, y)
        zone:SetSize(GAUGE_W - 16, 38)
        g.layers[i] = zone
        local tick = g:CreateTexture(nil, "ARTWORK")
        tick:SetColorTexture(.65, .95, 1, .75)
        tick:SetSize(11, 2)
        tick:SetPoint("CENTER", tube, "TOP", 0, y)
        local title = label(g, 13, SOFT, "LEFT", name)
        title:SetPoint("LEFT", tube, "TOPRIGHT", 21, y)
        title:SetWidth(GAUGE_W - 68)
        title:SetWordWrap(true)
        title:SetSpacing(1)
        g.marks[i] = title
    end
    function g:Paint()
        local frac = min(1, self.shown / self.max)
        local h = self.tubeH * frac
        self.water:SetHeight(max(1, h))
        self.marker:ClearAllPoints()
        self.marker:SetPoint("CENTER", tube, "TOP", -3, -h)
        local m = floor(self.shown + .5)
        if self.last ~= m then
            self.last = m
            self.value:SetText(commas(m) .. " m")
        end
        local layer = floor(frac * 4) + 1
        if self.layer ~= layer then
            self.layer = layer
            for i, mark in ipairs(self.marks) do
                mark:SetTone(i == layer and (i == 5 and GOLD or ACCENT) or SOFT)
                self.layers[i]:SetAlpha(i == layer and .19 or i < layer and .065 or 0)
            end
        end
        ocean(frac)
    end
    function g:Set(m, now, limit)
        if limit then
            self.max = max(1, limit)
            self.goal:SetText("Goal   " .. commas(limit) .. " m")
        end
        self.target = min(self.max, max(0, m))
        if now or not self:IsVisible() or not Games.Motion() then
            self.shown = self.target
            self:Paint()
        elseif self.shown ~= self.target and loop then loop:Start()
        else self:Paint() end
    end
    function g:Step(dt)
        if self.shown == self.target then return false end
        local delta = self.target - self.shown
        if math.abs(delta) < 1 or not Games.Motion() then self.shown = self.target
        else self.shown = self.shown + delta * min(1, dt * 5.8) end
        self:Paint()
        return self.shown ~= self.target
    end
    return g
end

-- The answer clock: a thin bar that grows thicker, turns red and throbs in the last five seconds.
local function makeTimer(parent, width, duration)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 12)
    holder.w = width
    local track = holder:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT")
    track:SetPoint("RIGHT")
    track:SetHeight(6)
    track:SetColorTexture(PLATE[1], PLATE[2], PLATE[3], 0.9)
    holder.track = track
    holder.bar = holder:CreateTexture(nil, "ARTWORK")
    holder.bar:SetPoint("LEFT")
    holder.bar:SetHeight(6)
    holder.bar:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    for sec = 5, duration - 1, 5 do
        local tick = holder:CreateTexture(nil, "OVERLAY")
        tick:SetSize(2, 10)
        tick:SetPoint("CENTER", holder, "LEFT", width * sec / duration, 0)
        tick:SetColorTexture(.025, .085, .14, .89)
    end
    holder.pulse = holder.bar:CreateAnimationGroup()
    holder.pulse:SetLooping("BOUNCE")
    local a = holder.pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.45)
    a:SetDuration(0.28)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    function holder:Set(frac, low)
        self.bar:SetWidth(max(1, self.w * max(0, min(1, frac))))
        low = low and true or false
        if self.low ~= low then
            self.low = low
            local c = low and MISS or ACCENT
            self.bar:SetColorTexture(c[1], c[2], c[3], 1)
            self.bar:SetHeight(low and 10 or 6)
            self.track:SetHeight(low and 10 or 6)
            if low and Games.Motion() then
                if not self.pulse:IsPlaying() then self.pulse:Play() end
            elseif self.pulse:IsPlaying() then
                self.pulse:Stop()
            end
        end
    end
    function holder:Rest()
        if self.pulse:IsPlaying() then self.pulse:Stop() end
    end
    holder:SetScript("OnHide", function(self) self:Rest() end)
    return holder
end

-- The answer plate: a tier-coloured stripe and edge, the tier's name, what it was worth, and a line about it.
local function makePlate(parent, width)
    local p = Games.Chip(parent, width, 56)
    p.text:Hide()
    p.stripe = p:CreateTexture(nil, "ARTWORK")
    p.stripe:SetPoint("TOPLEFT", 1, -1)
    p.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    p.stripe:SetWidth(4)
    p.title = Kit.Text(p, "large", C.white, "LEFT")
    p.title:SetPoint("TOPLEFT", 16, -9)
    p.pts = Kit.Text(p, "large", C.white, "RIGHT")
    p.pts:SetPoint("TOPRIGHT", -12, -9)
    p.sub = Kit.Text(p, "small", SOFT, "LEFT")
    p.sub:SetPoint("TOPLEFT", 16, -33)
    p.sub:SetWidth(width - 28)
    p.sub:SetWordWrap(true)
    function p:Say(c, title, pts, sub, quiet)
        c = c or SOFT
        self:SetEdge(c[1], c[2], c[3], c == SOFT and 0.35 or 0.9)
        self.stripe:SetColorTexture(c[1], c[2], c[3], c == SOFT and 0.35 or 1)
        self.title:SetText(title or "")
        self.title:SetTextColor(c[1], c[2], c[3])
        self.pts:SetText(pts or "")
        self.pts:SetTextColor(c[1], c[2], c[3])
        self.sub:SetText(sub or "")
        -- as tall as its line needs: a long answer goes onto a second line
        local h = self.sub:GetStringHeight()
        self:SetHeight(max(56, 33 + (h and h > 0 and h or 14) + 9))
        if not quiet and self:IsVisible() then Games.Pop(self, 1.04, 0.18) end
    end
    return p
end
-- up to n answers from a question, coloured by tier: the commonest first, or the rarest first
local function pick(p, n, rarest, skip)
    local out = {}
    for step = 1, #TIERS do
        local tier = rarest and (#TIERS + 1 - step) or step
        if rarest and tier < 5 then break end
        for _, a in ipairs(p.answers) do
            if a.tier == tier and a ~= skip then
                out[#out + 1] = "|cff" .. hexOf(TIERS[tier].read) .. a.name .. "|r"
                if #out == n then return out end
            end
        end
    end
    return out
end
local function example(p, except)
    local item
    for _, a in ipairs(p.answers) do
        if a ~= except and (not item or a.tier > item.tier) then item = a end
    end
    if not item then return "" end
    return item.name .. "  " .. soft("+" .. commas(TIERS[item.tier].pts * 10) .. " m")
end

local function plateFor(plate, a, m, sub)
    if a and a.tier then
        local t = TIERS[a.tier]
        plate:Say(t.read, t.name, "+" .. commas(m or t.pts * 10) .. " m", sub or a.name)
    else
        plate:Say(MISS, "Missed", "0 m", sub or "Nothing gained on this one.")
    end
end

local function darkCard(parent)
    local f = CreateFrame("Frame", nil, parent)
    Games.Panel(f, "dark")
    return f
end

---------------------------------------------------------------- the dive

-- run = { list = prompt indexes, answers = {}, qStart = time, practice = bool }
local run
local showHome, showPlay, showSummary

local function current()
    if run and run.practice then return run end
    local s = store()
    dailyList(s)
    remember(s)
    return s
end

local function record(text)
    local r = current()
    local i = #r.answers + 1
    local p = load()[r.list[i]]
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local a = judge(p, text)
    r.answers[i] = { text = text ~= "" and text or nil, tier = a and a.tier or nil, pts = a and TIERS[a.tier].pts or 0, name = a and a.name or nil }
    r.qStart = nil
    if #r.answers >= #r.list then
        r.done = true
        if not r.practice then
            local st = store().stats
            local m = depth(r.answers)
            st.played = st.played + 1
            st.total = st.total + m
            st.best = max(st.best, m)
            remember(r)
            share(true)
            Games.Notify("krillion")
        end
    end
    return r.answers[i]
end

local function paintPips(f, r)
    for i = 1, PER_DAY do
        local pip = f.pips[i]
        local a = r.answers[i]
        if i > #r.list then
            pip:Hide()
        else
            pip:ClearAllPoints()
            pip:SetPoint("BOTTOM", (i - (#r.list + 1) / 2) * 29, 17)
            pip:Show()
            if a then
                local c = a.tier and TIERS[a.tier].read or MISS
                pip:SetColorTexture(c[1], c[2], c[3], 1)
                pip:SetSize(a.tier and 24 or 8, a.tier and 4 + a.tier or 8)
            elseif not f.waiting and i == #r.answers + 1 then
                pip:SetColorTexture(1, 1, 1, .97)
                pip:SetSize(24, 6)
            else
                pip:SetColorTexture(.58, .79, 1, .4)
                pip:SetSize(24, 3)
            end
        end
    end
end

local function meter(parent, w, caption, ink)
    local p = glass(parent, w, 44, .77)
    p.caption = label(p, 12, SOFT, "LEFT", caption)
    p.caption:SetPoint("TOPLEFT", 10, -8)
    p.value = label(p, 14, C.white, "RIGHT")
    p.value:SetPoint("TOPRIGHT", -10, -7)
    local track = p:CreateTexture(nil, "BACKGROUND", nil, 4)
    track:SetPoint("BOTTOMLEFT", 10, 9)
    track:SetSize(w-20, 5)
    track:SetColorTexture(.46, .74, .96, .22)
    p.fill = p:CreateTexture(nil, "ARTWORK")
    p.fill:SetPoint("LEFT", track)
    p.fill:SetHeight(5)
    p.fill:SetColorTexture(ink[1], ink[2], ink[3], 1)
    function p:Set(amount, cap, flash)
        local old = self.amount
        self.amount = amount
        self.fill:SetShown(amount > 0)
        self.fill:SetWidth(max(1, (w-20)*min(1, amount/max(1, cap))))
        self.value:SetText(commas(amount) .. " m")
        if flash and old ~= amount then
            Games.Pop(self.value, 1.14, .18)
            if amount > (old or 0) then Games.Glint(self.value, "mint", 31) end
        end
    end
    return p
end
local function submit(text, why)
    local f = win.play
    if f.waiting or not f.run or f.run.done or not f.run.qStart then return end
    if not f.run.practice and f.run.day ~= today() then win.tabs:Select("dive") return end
    f.waiting = true
    f.answer:SetEnabled(false)
    f.skip:SetEnabled(false)
    f.box:ClearFocus()
    f.box:EnableMouse(false)
    f.timer:Rest()
    local was = current()
    local p = load()[was.list[#was.answers + 1]]
    local a = record(text or "")
    local r = current()
    local practice = r.practice and r or nil
    if a.tier then
        local best = a.pts == p.best
        plateFor(f.plate, a, nil, a.name .. (best and "   |cffffd67b"..Addon.Tr("Best answer").."|r" or ""))
        Games.Glint(f.plate.pts, "sky", 44, a.tier >= 4)
        playDepth(a.tier, depth(r.answers) / course(r))
        if a.tier == 6 then Games.Glint(f.plate.title, "gold", 66, true) end
    else
        f.plate:Say(MISS, why or (a.text and "Not on our list" or "Out of time"), "0 m", p and (Addon.Tr("Best answer") .. "    " .. example(p)) or "")
        sound.Play("sk-edge")
    end
    paintPips(f, r)
    f.gauge:Reach(0, 0)
    f.gauge:Set(depth(r.answers))
    if a.tier and a.pts == p.best then Games.Glint(f.gauge.marker, "gold", 42, true) end
    if r.previous then
        local before = r.previous[was.list[#r.answers]]
        f.benchmark:Set(before, p.best * 10)
        f.attempt.caption:SetText("Now")
        f.attempt:Set(a.pts * 10, p.best * 10)
        if a.pts * 10 > before then
            Games.Pop(f.attempt.value, 1.15, .20)
            Games.Glint(f.attempt.value, "mint", 48, true)
        end
    end
    local ticket = (f.ticket or 0) + 1
    f.ticket = ticket
    C_Timer.After(a.tier and (a.tier == 6 and 2 or PAUSE) or 2.3, function()
        if f.ticket ~= ticket then return end
        f.waiting = nil
        -- only carry on if they are still looking at the dive
        if not (win and win:IsShown()) or win.tabs.current ~= "dive" then return end
        local now = current()
        if practice and now ~= practice then return end -- that practice dive was ended meanwhile
        if now.done then showSummary(true) else showPlay() end
    end)
end

-- A wrong guess doesn't end the question: say so and let them keep trying
-- until they get one or the clock runs out.
local function idlePlate(f)
    local p = f.run and load()[f.run.list[#f.run.answers + 1]]
    f.plate:Say(ACCENT, "Best possible", p and (commas(p.best * 10) .. " m") or "", "Your first correct answer counts.", true)
end
local function focusAnswer(box)
    local focused = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    if not focused and C_KeyBindings and C_KeyBindings.GetCurrentKeyBoardFocus then
        focused = C_KeyBindings.GetCurrentKeyBoardFocus()
    end
    if not focused and box:IsVisible() and not Games.Fighting() then box:SetFocus() end
end
local function retryAnswer(box, text)
    if box:GetText() ~= text then box:SetText(text) end
    focusAnswer(box)
    box:HighlightText()
end
local function guess(text)
    local f = win.play
    if f.waiting or not text:match("%S") then return end
    local r = current()
    local p = load()[r.list[#r.answers + 1]]
    if not p or not r.qStart then return end
    if judge(p, text) then submit(text) return end
    f.lastWrong = text
    retryAnswer(f.box, text)
    f.plate:Say(MISS, "Not on the list", "", "Try another answer.")
    sound.Play("sk-edge")
    local stamp = (f.wrongAt or 0) + 1
    f.wrongAt = stamp
    C_Timer.After(1.5, function() if f.wrongAt == stamp and not f.waiting then idlePlate(f) end end)
end

function showPlay()
    local r = current()
    local i = #r.answers + 1
    local p = load()[r.list[i]]
    local f = win.play
    local continuing = r.qStart and f.run == r and f.question == i and f.answerList == r.answers
    if not r.qStart then r.qStart = time() end
    f.question, f.answerList = i, r.answers
    win.home:Hide()
    win.summary:Hide()
    f:Show()
    f.head.text:SetText(Addon.Tr("%s   ·   question %d of %d"):format(r.practice and Addon.Tr("Practice dive") or Addon.Tr("Dive #%s"):format(Games.Number(store().day, EPOCH)), i, #r.list))
    f.ticket = (f.ticket or 0) + 1
    f.run = r
    f.prompt:SetText(p.q)
    idlePlate(f)
    f.waiting = nil
    f.box:EnableMouse(true)
    if not continuing then f.box:SetText("") end
    f.answer:SetEnabled((f.box:GetText() or ""):find("%S") ~= nil)
    f.skip:SetEnabled(true)
    focusAnswer(f.box)
    f.lastWrong = nil
    f.wrongAt = (f.wrongAt or 0) + 1
    f.t0 = GetTime() - (time() - r.qStart)
    f.run, f.secsShown, f.warned = r, nil, nil
    f.timer.low = nil
    f.timer:Set(1, false)
    paintPips(f, r)
    f.gauge:Set(depth(r.answers), not f.gauge:IsVisible() or f.gauge.fresh ~= r, course(r))
    f.gauge.fresh = r
    f.gauge:Reach(depth(r.answers), p.best * 10)
    f.benchmark:SetShown(r.previous ~= nil)
    f.attempt:SetShown(r.previous ~= nil)
    if r.previous then
        f.benchmark:Set(r.previous[r.list[i]], p.best * 10)
        f.attempt.caption:SetText("Best possible")
        f.attempt:Set(p.best * 10, p.best * 10)
    end
    loop:Start()
end

-- what goes to guild chat, and what the summary shows you will be sent
local function shareLine(r, day)
    local counts = {}
    for _, a in ipairs(r.answers) do if a.tier and a.tier >= 4 then counts[a.tier] = (counts[a.tier] or 0) + 1 end end
    local bits = {}
    for t = #TIERS, 4, -1 do if counts[t] then bits[#bits + 1] = TIERS[t].name .. " x" .. counts[t] end end
    return ("Krillion #%d  ·  %s / %s m  ·  %s"):format(Games.Number(day, EPOCH), commas(depth(r.answers)), commas(course(r)), percentText(percentage(r))) .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or "")
end
KR.ShareLine = function() local s = store() dailyList(s) return shareLine(s, s.day) end

function showSummary(celebrate)
    local r = current()
    local f = win.summary
    win.home:Hide()
    win.play:Hide()
    f:Show()
    f.practice = r.practice
    -- Keep this separate from both the daily record and the shuffled practice bag.
    local again, bank = {}, load()
    for i, id in ipairs(r.list) do
        local answer = r.answers[i]
        if answer and (answer.pts or 0) < bank[id].best then again[#again + 1] = id end
    end
    f.redo.list = again
    f.redo:SetLabel("Retry (" .. #again .. ")")
    f.redo:SetShown(#again > 0)
    f.returnDay:SetShown(r.practice and store().done or false)
    local total, ceiling, rate = depth(r.answers), course(r), percentage(r)
    local perfect = total == ceiling
    ocean(total / ceiling)
    f.medal:SetShown(perfect)
    f.title:SetText((perfect and "|cffffd67b"..Addon.Tr("PERFECT DIVE").."|r" or Addon.Tr("FINAL DEPTH")) ..
        (r.practice and "   ·   "..Addon.Tr("PRACTICE") or "   ·   #" .. Games.Number(store().day, EPOCH)))
    f.big:SetText(commas(total) .. " / " .. commas(ceiling) .. " m   " .. percentText(rate))
    if celebrate then
        if perfect then
            sound.Play("dive-perfect")
            Games.Glint(f.medal, "gold", 68, true)
            Games.Pop(f.medal, 1.38, .36)
        elseif total > 0 then sound.Play("dive-finish") end
    end
    local top = 0
    for _, a in ipairs(r.answers) do if a.tier and a.tier > top then top = a.tier end end
    local sc = perfect and GOLD or top > 0 and TIERS[top].read or SOFT
    f.stripe:SetColorTexture(sc[1], sc[2], sc[3], 1)
    local st = store().stats
    if r.practice then
        f.best:SetText(soft("Practice dive"))
        f.next:SetText("")
    else
        f.best:SetText(soft("Personal best   ") .. percentText(st.bestRate or rate))
        f.next:SetText("Next dive in " .. nextIn())
    end
    local width = W - 62
    local x = 0
    for i = 1, PER_DAY do
        local seg = f.segs[i]
        local a = r.answers[i]
        if a and a.tier then
            local w = max(1, width * (a.pts * 10 / ceiling))
            local c = TIERS[a.tier].read
            seg:ClearAllPoints()
            seg:SetPoint("LEFT", f.gauge, "LEFT", x, 0)
            seg:SetWidth(w)
            seg:SetColorTexture(c[1], c[2], c[3], 1)
            seg:Show()
            x = x + w
        else
            seg:Hide()
        end
    end
    -- every row is as tall as its question and answer need, so neither is ever cut short
    local rowW = W - 42
    local y = 0
    for i, idx in ipairs(r.list) do
        local p = load()[idx]
        local a = r.answers[i] or {}
        local row = f.rows[i]
        local c = a.tier and TIERS[a.tier].read or MISS
        row:SetEdge(c[1], c[2], c[3], a.tier and 0.55 or 0.3)
        row.stripe:SetColorTexture(c[1], c[2], c[3], a.tier and 1 or 0.5)
        row.q:SetText(p.q)
        row.pill.t:SetText(a.tier and TIERS[a.tier].name or (a.text and "Not on the list" or "Missed"))
        row.pill.t:SetTextColor(c[1], c[2], c[3])
        row.pill.bg:SetColorTexture(c[1], c[2], c[3], 0.16)
        local pillW = math.ceil((row.pill.t:GetStringWidth() or 40) + 14)
        row.pill:SetWidth(pillW)
        row.q:SetWidth(rowW - 30 - 84)
        row.a:SetWidth(rowW - 30 - 84 - pillW - 8)
        if a.tier then
            row.a:SetText(a.name or a.text)
        else
            row.a:SetText(soft(Addon.Tr("Best answer").."    ") .. example(p))
        end
        if a.pts and a.pts > 0 then
            row.p:SetText("|cff" .. hexOf(c) .. "+" .. commas(a.pts * 10) .. " m|r")
        else
            row.p:SetText(soft("0 m"))
        end
        local qh, ah = row.q:GetStringHeight(), row.a:GetStringHeight()
        row.h = max(36, floor(4 + (qh and qh > 0 and qh or 12) + 1 + max(16, ah and ah > 0 and ah or 14) + 3 + 0.5))
        row:SetHeight(row.h)
        row.prompt, row.mine = p, a.tier and p.keys[norm(a.name or "", p.strip)] or nil
        row:Show()
    end
    for i = 1, #r.list do
        local row = f.rows[i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", 0, y)
        y = y - row.h - 5
    end
    f.list:SetContentHeight(-y)
    f.list:To(0)
    for i = #r.list + 1, #f.rows do f.rows[i]:Hide() end
    local canShare = not r.practice and IsInGuild and IsInGuild()
    f.line.text:SetText(r.practice and (perfect and "Top answers on every question" or "Practice   ·   Unranked") or shareLine(r, store().day))
    f.share:SetShown(canShare)
    f.share:SetLabel(r.postedDay == r.day and "Shared" or "Share to guild")
    f.share:SetEnabled(r.postedDay ~= r.day)
    Games.RefreshHeader(win)
end

function showHome()
    local s = store()
    if not (run and run.practice) and s.done then showSummary() return end
    local f = win.home
    win.play:Hide()
    win.summary:Hide()
    f:Show()
    dailyList(s)
    ocean(0)
    f.title:SetText("Daily dive  #" .. Games.Number(s.day, EPOCH))
    f.go:SetLabel(#s.answers > 0 and "Continue dive" or "Start dive")
    local st = s.stats
    f.stats:SetText("Today's goal    |cffffffff" .. commas(course(s)) .. " m|r" ..
        (st.bestRate and ("      Personal best    |cffffffff" .. percentText(st.bestRate) .. "|r") or "") ..
        (st.played > 0 and ("      Dives    |cffffffff" .. commas(st.played) .. "|r") or ""))
end

local function startDaily()
    run = nil
    local s = current()
    if not s.qStart and not s.done then sound.Play("dive-start") end
    -- a question left open past its time counts as unanswered
    if s.qStart and time() - s.qStart >= ROUND then record("") end
    if s.done then showSummary() else showPlay() end
end

-- practice and party questions come out of a bag: every question is used once
-- before any comes back, and today's daily questions are kept out while others remain.
-- The bag remembers questions by their text, so new questions slot straight in. It is kept
-- between sessions, and a question someone else's party dive asked you goes into it too.
local RECENT = 160
local function markUsed(q)
    local s = store()
    s.used = s.used or {}
    s.recent = s.recent or {}
    if not s.used[q] then
        s.used[q] = true
        s.recent[#s.recent + 1] = q
        while #s.recent > RECENT do table.remove(s.recent, 1) end
    end
end
-- limit: only the first so many questions of the list (a party with someone on an older version)
local function drawQuestions(n, limit)
    local s = store()
    s.used = s.used or {}
    local pool = load()
    local size = min(#pool, limit or #pool)
    local daily = {}
    for _, i in ipairs(dailyList(s)) do daily[i] = true end
    local list, taken = {}, {}
    local function take(skipDaily)
        local open = {}
        for i = 1, size do
            if not taken[i] and not s.used[pool[i].q] and not (skipDaily and daily[i]) then open[#open + 1] = i end
        end
        while #list < n and #open > 0 do
            -- a different kind of question from the two before it, while there is one
            local a = list[#list] and pool[list[#list]].c
            local b = list[#list - 1] and pool[list[#list - 1]].c
            local other = {}
            for k = 1, #open do
                local c = pool[open[k]].c
                if c ~= a and c ~= b then other[#other + 1] = k end
            end
            local k = #other > 0 and other[math.random(1, #other)] or math.random(1, #open)
            local i = table.remove(open, k)
            taken[i] = true
            list[#list + 1] = i
            markUsed(pool[i].q)
        end
    end
    take(true)
    if #list < n then
        -- the bag is empty: start it again, without the half of the list asked most lately
        for i = 1, size do s.used[pool[i].q] = nil end
        for i in pairs(taken) do s.used[pool[i].q] = true end
        local recent = s.recent or {}
        for k = max(1, #recent - floor(size / 2) + 1), #recent do s.used[recent[k]] = true end
        take(true)
        take(false)
    end
    return list
end
KR._draw = drawQuestions

local function startPractice(retry)
    sound.Play("dive-start")
    local previous
    if retry then
        local old = current()
        previous = {}
        for i, id in ipairs(old.list) do previous[id] = ((old.answers[i] and old.answers[i].pts) or 0) * 10 end
    end
    run = { practice = true, list = retry or drawQuestions(PER_DAY), answers = {}, previous = previous }
    showPlay()
end

---------------------------------------------------------------- party dive

local P_ROUNDS, P_ROUND, P_GRACE, P_REVEAL = 5, 20, 1.5, 5
local party, plobby, paintParty, pAnswer
local function pScore(round, k)
    local answers = party.answers[round]
    local a = answers and answers[k]
    if not a or not a.tier then return 0, false, 0 end
    local same = 0
    for other, b in pairs(answers) do
        if other ~= k and b.name == a.name then same = same + 1 end
    end
    local m = TIERS[a.tier].pts * 10
    if same == 0 and #party.players > 1 then return floor(m * (a.doubled and 2 or 1.5)), true, 0 end
    return a.doubled and 0 or m, false, same
end
local function pTotal(k)
    return party and party.depth[k] or 0
end

do
-- V2 uses positions in the question and answer lists. Increment the version
-- if an existing answer slot changes meaning. Old lobbies keep the five-round
-- name-based protocol, with no wagers or spectators.
local VERSION, LEGACY_SIZE, WATCH_LIMIT = 2, 112, 4
local key, wire = Games.Key, Games.Wire
local watchRequest
local function length(n) return n == 5 or n == 7 or n == 10 end
function KR.PartyClassic()
    if plobby:IsHost() then
        for _, n in ipairs(plobby:Players()) do
            if key(n) ~= key(me()) and plobby.hello[key(n)] ~= VERSION then return true end
        end
    end
    return false
end
function KR.PartyLength()
    local n = FojjiCoreDB and FojjiCoreDB.krillion and FojjiCoreDB.krillion.partyRounds
    if party and not party.over then return party.rounds end
    return not KR.PartyClassic() and length(n) and n or P_ROUNDS
end
function KR.SetPartyLength(n)
    if not length(n) then return false, "Choose 5, 7 or 10 questions." end
    if party and not party.over then return false, "Finish this dive first." end
    if plobby:Active() and not plobby:IsHost() then return false, "Only the host can change this." end
    if KR.PartyClassic() and n ~= 5 then return false, "Older versions play five questions." end
    store().partyRounds = n
    if paintParty then paintParty() end
    return true
end

local function newDive(players, host, sid)
    return { players = players, host = host, sid = sid, rounds = P_ROUNDS, round = 0, phase = "wait",
        answers = {}, questions = {}, sizes = {}, depth = {}, wagers = {}, left = {}, viewers = {} }
end
local function plusRound(g, r, before)
    local results = {}
    for _, n in ipairs(g.players) do
        local k = key(n)
        results[k] = (before[k] or 0) + pScore(r, k)
    end
    return results
end
local function toTotals(g)
    local out = {}
    for i, n in ipairs(g.players) do out[i] = g.depth[key(n)] or 0 end
    return table.concat(out, ",")
end
local function fromTotals(g, text, r)
    if not text or #text > #g.players * 6 then return end
    local totals, i = {}, 0
    for field in (text .. ","):gmatch("([^,]*),") do
        i = i + 1
        local m = tonumber(field:match("^%d+$"))
        if not m or not g.players[i] or m > r * 1500 + (g.modern and 500 or 0) then return end
        totals[key(g.players[i])] = m
    end
    if i == #g.players then return totals end
end

-- No partial scores or wagers on view while the question is open.
function KR.Standings()
    local list, g = {}, party
    if not g then return list end
    for _, n in ipairs(g.players) do
        local k = key(n)
        local m = pTotal(k)
        local gain = (g.phase == "reveal" or g.phase == "end") and pScore(g.round, k) or 0
        list[#list + 1] = { n = n, m = m, gain = gain, prev = max(0, m - gain), left = g.left[k] }
    end
    table.sort(list, function(a, b) if a.m ~= b.m then return a.m > b.m end return key(a.n) < key(b.n) end)
    for i, e in ipairs(list) do
        e.rank = i > 1 and e.m == list[i - 1].m and list[i - 1].rank or i
        e.prevRank = 1
        for _, other in ipairs(list) do if other.prev > e.prev then e.prevRank = e.prevRank + 1 end end
    end
    return list
end
function KR.Awards()
    local g, awards = party, {}
    if not g or not g.over or g.why then return awards end
    local best, lonely, rare, rareName = 0, 0, 0
    local results = KR.Standings()
    for _, e in ipairs(results) do
        local k = key(e.n)
        best = max(best, e.m)
        e.count, e.lone, e.rare = 0, 0, 0
        for r = 1, g.rounds do
            local a = g.answers[r] and g.answers[r][k]
            if a and a.tier then
                local _, solo = pScore(r, k)
                e.count = e.count + 1
                if solo then e.lone = e.lone + 1 end
                e.rare = max(e.rare, a.tier)
                if a.tier > rare then rare, rareName = a.tier, a.name
                elseif a.tier == rare and a.name ~= rareName then rareName = nil end
            end
        end
        lonely = max(lonely, e.lone)
    end
    local function award(title, field, value, reason)
        if value < 1 then return end
        local names = {}
        for _, e in ipairs(results) do if e[field] == value then names[#names + 1] = e.n end end
        if #names > 0 then awards[#awards + 1] = { title = title, names = names, reason = reason } end
    end
    award("Deepest dive", "m", best, commas(best) .. " m")
    local reason = Addon.Tr(lonely == 1 and "%d unique answer" or "%d unique answers"):format(lonely)
    award("Lone diver", "lone", lonely, reason)
    if rare > 0 then award("Hidden gem", "rare", rare, rareName or TIERS[rare].name) end
    award("Perfect run", "count", g.rounds, Addon.Tr("%d of %d"):format(g.rounds,g.rounds))
    return awards
end
function KR._pShare()
    if not (party and party.over and not party.spectator and not party.why and not party.posted
        and win and win.party.share:IsVisible() and IsInGuild and IsInGuild()) then return end
    local line, list = "Krillion party dive:", KR.Standings()
    for i, e in ipairs(list) do
        local bit = (" %d. %s %s m"):format(e.rank, Games.Name(e.n) or "?", commas(e.m))
        if #line + #bit > (i < #list and 238 or 250) then
            line = line .. "  " .. Addon.Tr("+%d more"):format(#list - i + 1)
            break
        end
        line = line .. bit
    end
    if not FDJ.Say(line, "GUILD") then FDJ.Print("Guild chat unavailable.") return end
    party.posted = true
    win.party.share:SetLabel("Shared")
    win.party.share:SetEnabled(false)
    Games.RefreshHeader(win)
end

-- Two printable characters per slot keep even the complete ten-question,
-- ten-player replay to 220 bytes. A lost question or reveal doesn't change the
-- final standings or awards. A zero slot means no answer; the low bit is Double.
local alphabet, digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_", {}
for i = 1, #alphabet do digits[alphabet:byte(i)] = i - 1 end
local function encode(n)
    local a, b = floor(n / 64) + 1, n % 64 + 1
    return alphabet:sub(a, a) .. alphabet:sub(b, b)
end
local function decode(s, i)
    local a, b = digits[s:byte(i)], digits[s:byte(i + 1)]
    if a and b then return a * 64 + b end
end
local function packRound(g, r)
    local fields = { encode(g.questions[r]) }
    for i, name in ipairs(g.players) do
        local a = g.answers[r][key(name)]
        fields[i + 1] = a and encode(a.id * 2 + (a.doubled and 1 or 0)) or "00"
    end
    return table.concat(fields)
end
local function unpackRound(g, data, at, r, wagers)
    local idx = decode(data, at)
    local p = idx and load()[idx]
    if not p then return end
    local answers = {}
    for i, n in ipairs(g.players) do
        local code = decode(data, at + i * 2)
        if not code then return end
        if code > 0 then
            local id, k, doubled = floor(code / 2), key(n), code % 2 == 1
            local a = p.answers[id]
            if not a or doubled and wagers[k] and wagers[k] ~= r then return end
            if doubled then wagers[k] = r end
            answers[k] = { id = id, name = a.name, tier = a.tier, doubled = doubled }
        end
    end
    return answers, idx
end
local function restore(g, data)
    local width = (#g.players + 1) * 2
    local count = #data / width
    if not length(count) then return false end
    local answers, questions, wagers = {}, {}, {}
    for r = 1, count do
        answers[r], questions[r] = unpackRound(g, data, (r - 1) * width + 1, r, wagers)
        if not answers[r] then return false end
    end
    g.answers, g.questions, g.wagers = answers, questions, wagers
    g.round, g.rounds, g.idx, g.depth, g.modern = count, count, questions[count], {}, true
    for r = 1, count do g.depth = plusRound(g, r, g.depth) end
    g.betRound = wagers[key(me())]
    return true
end

-- Watch requests are private and opt-in. They never occupy a diver's seat.
-- Only people who share a group or guild with the host may join. The game
-- sharing setting on the host also applies to every subsequent update.
local function canWatch(who)
    return Games.Near(who) or Games.Near(Games.Name(who)) or Games.Roster().full[key(who)]
end
local function sendView(who, body)
    return FDJ.Comm.Send("KV", body, "WHISPER", who, true)
end
local function viewers(g, op, data)
    if not next(g.viewers) then return end
    local payload = op .. "~" .. g.sid .. "~" .. (data or "")
    for k, n in pairs(g.viewers) do
        if Games.ShareOn() and (not g.recheck or canWatch(n)) then
            sendView(n, payload)
        else
            sendView(n, "Z~" .. g.sid .. "~")
            g.viewers[k] = nil
        end
    end
    g.recheck = nil
end
local function recheck()
    if party and next(party.viewers) then party.recheck = true end
end
FDJ:On("GROUP_ROSTER_UPDATE", recheck)
FDJ:On("GUILD_ROSTER_UPDATE", recheck)
local function broadcast(op, data)
    plobby:Send(op, data)
    viewers(party, op, data)
end
local function stopWatching()
    watchRequest = nil
    if party and party.spectator and not party.over then sendView(party.host, "L~" .. party.sid .. "~") end
end
function KR.LeaveParty()
    stopWatching()
    if party and plobby:IsHost() and not party.over then viewers(party, "Z") end
    party = nil
    plobby:Leave()
    Games.Notify("krillion-party")
    if paintParty then paintParty() end
end
function KR.Rematch()
    local g = party
    if not g or not g.over or plobby:Active() then return false, "Finish this dive first." end
    if g.spectator or key(g.host) ~= key(me()) then return false, "Only the host can invite everyone back." end
    -- Reuse the normal accept/decline flow. Group members receive one group
    -- offer; only the remaining divers need individual invitations.
    if not plobby:Host(true) then return false, "Could not open the lobby." end
    local sid = plobby.sid
    local function invite()
        if plobby.sid ~= sid or plobby.started then return end
        for _, n in ipairs(g.players) do
            if key(n) ~= key(me()) and not g.left[key(n)] and not Games.Near(n) then plobby:Invite(n) end
        end
    end
    -- Give the last seats time to receive their results first.
    C_Timer.After(0.8, invite)
    return true
end

local function pickQuestions()
    local limit = #load()
    for _, n in ipairs(party.players) do
        local k = key(n)
        if k ~= key(me()) then limit = min(limit, party.sizes[k] or LEGACY_SIZE) end
    end
    return drawQuestions(party.rounds, max(party.rounds, limit))
end
local function pHostNext()
    local g = party
    if not g or not plobby:IsHost() or g.over then return end
    if g.round >= g.rounds then
        if g.modern then
            local records = {}
            for i = 1, g.rounds do records[i] = packRound(g, i) end
            broadcast("E", "!" .. table.concat(records))
        else
            plobby:Send("E", toTotals(g))
        end
        KR._pEnd()
        return
    end
    if not g.list then g.list = pickQuestions() end
    local r = g.round + 1
    if g.modern then broadcast("Q", table.concat({ r, g.list[r], VERSION, g.rounds }, "~"))
    elseif g.relay then plobby:Send("Q", r, g.list[r], 1)
    else plobby:Send("Q", r, g.list[r]) end
    KR._pQuestion(r, g.list[r])
end
local function pHostWrap(r)
    local g = party
    if not g or not plobby:IsHost() or g.over or g.round ~= r or g.phase ~= "ask" then return end
    KR._pWrap(r)
    if g.modern then
        broadcast("W", table.concat({ r, g.rounds, packRound(g, r), toTotals(g) }, "~"))
    elseif g.relay then
        local answers = {}
        for i, n in ipairs(g.players) do
            local a = g.answers[r][key(n)]
            answers[i] = a and (a.tier .. a.name:gsub("[~|%c]", ""):sub(1, 60)) or "-"
        end
        plobby:Send("W", r, table.concat(answers, "~"))
    else
        plobby:Send("W", r)
    end
    local kinds, seen = 0, {}
    for _, a in pairs(g.answers[r]) do
        if not seen[a.name] then seen[a.name], kinds = true, kinds + 1 end
    end
    C_Timer.After(P_REVEAL + min(3, max(0, kinds - 3) * 0.6), function()
        if party == g and g.phase == "reveal" and g.round == r then pHostNext() end
    end)
end

local function stopDive(why)
    if party and not party.over then party.over, party.phase, party.why = true, "end", why end
    Games.Notify("krillion-party")
    if paintParty then paintParty() end
end
local function pWatch(g)
    g.heard = GetTime()
    local wait = P_ROUND + P_REVEAL + 15
    C_Timer.After(wait + 1, function()
        if party ~= g or g.over or plobby:IsHost() or GetTime() - g.heard < wait then return end
        stopWatching()
        plobby:Leave(true)
        stopDive("Lost contact with the host.")
    end)
end
function KR._pQuestion(r, idx, age)
    local g = party
    r, idx = tonumber(r), tonumber(idx)
    if not g or g.over or not r or r <= g.round or r > g.rounds or not idx or not load()[idx] then return end
    g.round, g.idx, g.phase, g.t0 = r, idx, "ask", GetTime() - (age or 0)
    g.answers[r], g.questions[r] = {}, idx
    g.mine, g.allAt, g.timeUp, g.warned, g.locks, g.update = nil, nil, nil, nil, nil, nil
    if FojjiCoreDB and not g.spectator then markUsed(load()[idx].q) end
    if plobby:IsHost() then
        C_Timer.After(P_ROUND + P_GRACE, function() if party == g then pHostWrap(r) end end)
    else
        pWatch(g)
    end
    paintParty()
end
function KR._pWrap(r, totals)
    local g = party
    if not g or g.over or tonumber(r) ~= g.round or g.phase ~= "ask" then return end
    g.phase = "reveal"
    g.depth = totals or plusRound(g, g.round, g.depth)
    if not plobby:IsHost() then
        pWatch(g)
        g.reveals = (g.reveals or 0) + 1
        -- V2 sends current totals with every reveal, so even a lost end
        -- message leaves enough information to put the podium in order.
        if g.round == g.rounds and (g.modern or g.reveals == g.rounds) then
            C_Timer.After(P_REVEAL + 6, function()
                if party == g and not g.over and g.phase == "reveal" then KR._pEnd() end
            end)
        end
    end
    paintParty()
end
function KR._pEnd()
    if not party or party.over then return end
    party.phase, party.over, party.viewers = "end", true, {}
    plobby:Leave(true)
    Games.Notify("krillion-party")
    paintParty()
    if win and win.party:IsVisible() then sound.Play("dive-finish") end
end

-- A single compact snapshot of locks rather than broadcasting individual
-- answers. Coalesce bursts and piggyback the countdown on the last snapshot.
local function locks(g)
    local bits = {}
    for i, n in ipairs(g.players) do bits[i] = g.answers[g.round][key(n)] and "1" or "0" end
    return table.concat(bits)
end
function KR.Locked(n)
    local g, k = party, key(n)
    return g and ((g.locks and g.locks[k]) or (g.answers[g.round] and g.answers[g.round][k] ~= nil)) or false
end
local function pCheckAll()
    local g = party
    if not g or g.phase ~= "ask" or g.allAt then return end
    local r = g.round
    local got = g.answers[r]
    for _, n in ipairs(g.players) do
        if not got[key(n)] and not g.left[key(n)] then
            if g.modern and plobby:IsHost() and not g.update then
                g.update = true
                C_Timer.After(2, function()
                    if party ~= g or g.round ~= r or g.phase ~= "ask" or g.allAt then return end
                    g.update = nil
                    broadcast("C", r .. "~0~" .. locks(g))
                end)
            end
            return
        end
    end
    g.allAt = GetTime()
    if plobby:IsHost() then
        if g.modern then broadcast("C", r .. "~1~" .. locks(g)) end
        C_Timer.After(3, function() if party == g then pHostWrap(r) end end)
    end
    if loop and win and win:IsVisible() then loop:Start() end
end
local function submitPick(g, op, id)
    local round = g.round
    plobby:Whisper(g.host, op, round, id)
    C_Timer.After(op == "D" and 1 or 2.8, function()
        if party ~= g or g.over or g.phase ~= "ask" or g.round ~= round or plobby.sid ~= g.sid then return end
        if op == "A" and (g.betRound == round or (g.locks and g.locks[key(me())])) then return end
        plobby:Whisper(g.host, op, round, id)
    end)
end
function KR.CanDouble()
    local g = party
    return g and g.modern and not g.spectator and g.phase == "ask" and g.mine ~= nil
        and not g.betRound and GetTime() - g.t0 < P_ROUND and (not g.allAt or GetTime() - g.allAt < 3) or false
end
function KR.Double()
    if not KR.CanDouble() then return false, "Double is unavailable." end
    local g, k = party, key(me())
    g.betRound = g.round
    local a = g.answers[g.round][k]
    if plobby:IsHost() then
        a.doubled, g.wagers[k] = true, g.round
    else
        submitPick(g, "D", a.id)
    end
    paintParty()
    return true
end
pAnswer = function(text)
    local g = party
    if not g or g.spectator or g.phase ~= "ask" or g.mine or g.timeUp or not text:match("%S") then return end
    local p = load()[g.idx]
    if not p then return end
    local a = judge(p, text)
    local f = win.party
    if not a then
        f.note:SetEdge(MISS[1], MISS[2], MISS[3], 0.9)
        f.rejected = true
        f.result:SetText("|cff" .. hexOf(MISS) .. "Not on our list - try again|r")
        retryAnswer(f.box, text)
        sound.Play("sk-edge")
        return
    end
    local pick = { tier = a.tier, name = a.name }
    g.mine, g.answers[g.round][key(me())] = pick, pick
    if g.modern then
        for i, choice in ipairs(p.answers) do if choice == a then pick.id = i break end end
        if not plobby:IsHost() then submitPick(g, "A", pick.id) end
    else
        local guess = a.name:gsub("[~|%c]", ""):sub(1, 60)
        if g.relay then
            if not plobby:IsHost() then plobby:Whisper(g.host, "A", g.round, a.tier, guess) end
        else
            plobby:Send("A", g.round, a.tier, guess)
        end
    end
    f.box:ClearFocus()
    sound.Play("dive-lock")
    if not g.modern or plobby:IsHost() then pCheckAll() end
    paintParty()
end

local function pStart(L)
    local rounds, classic = KR.PartyLength(), KR.PartyClassic()
    local g = newDive({}, L.host, L.sid)
    party = g
    for i, n in ipairs(L:Players()) do g.players[i] = n end
    Games.Notify("krillion-party")
    if not L:IsHost() then
        L:Whisper(L.host, "N", #load())
        pWatch(g)
    else
        g.modern, g.rounds = not classic, rounds
        if classic and next(L.remote or {}) then
            g.relay = true
            for _, n in ipairs(g.players) do
                local k = key(n)
                if k ~= key(me()) and L.hello[k] ~= VERSION and L.hello[k] ~= 1 then g.relay = false break end
            end
        end
        -- The opener carries the full roster to every seat. On a large
        -- whisper lobby let it drain before starting anyone's answer clock.
        local deadline = GetTime() + 14
        local function begin()
            if party ~= g or g.over or not L:IsHost() then return end
            if L.fast and GetTime() < deadline and FDJ.Comm.Room(28) < L:Reach() then
                C_Timer.After(0.35, begin)
            else
                pHostNext()
            end
        end
        C_Timer.After(1.5, begin)
    end
    if not win then KR.Show() end
    win:Show()
    win.tabs:Select("party")
    paintParty()
end
local function hostUpdate(g, sub, rest)
    if sub == "Q" then
        local r, idx, ver, count = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)$")
        if not r then r, idx, ver = rest:match("^(%d+)~(%d+)~?(%d*)$") end
        r, idx, ver, count = tonumber(r), tonumber(idx), tonumber(ver) or 0, tonumber(count) or P_ROUNDS
        if not r or r <= g.round or not length(count) or r > count or not load()[idx] then return end
        if ver ~= 0 and ver ~= 1 and ver ~= VERSION then return end
        if g.modern and ver ~= VERSION then return end
        g.rounds, g.relay, g.modern = count, ver == 1, ver == VERSION
        KR._pQuestion(r, idx)
    elseif sub == "C" and g.modern and g.phase == "ask" and not g.allAt then
        local r, all, bits = rest:match("^(%d+)~([01])~([01]+)$")
        if tonumber(r) ~= g.round or not bits or #bits ~= #g.players then return end
        g.locks = {}
        for i, n in ipairs(g.players) do g.locks[key(n)] = bits:sub(i, i) == "1" end
        if all == "1" then g.allAt = GetTime() end
        paintParty()
    elseif sub == "W" then
        local r, count, data, sums = rest:match("^(%d+)~(%d+)~([%w_%-]+)~([%d,]+)$")
        if r then
            r, count = tonumber(r), tonumber(count)
            if not length(count) or r < 1 or r > count or #data ~= (#g.players + 1) * 2 then return end
            if r < g.round or (r == g.round and g.phase ~= "ask") then return end
            local wagers = {}
            for k, v in pairs(g.wagers) do wagers[k] = v end
            local answers, idx = unpackRound(g, data, 1, r, wagers)
            if not answers or g.questions[r] and g.questions[r] ~= idx then return end
            g.modern = true
            local totals = fromTotals(g, sums, r)
            if not totals then return end
            g.round, g.rounds, g.idx, g.phase = r, count, idx, "ask"
            g.questions[r], g.answers[r], g.wagers, g.betRound = idx, answers, wagers, wagers[key(me())]
            KR._pWrap(r, totals)
            return
        end
        if g.modern then return end
        r, data = rest:match("^(%d+)~?(.*)$")
        if not r or tonumber(r) ~= g.round or g.phase ~= "ask" then return end
        if g.relay then
            local answers, i = {}, 0
            for field in data:gmatch("[^~]+") do
                i = i + 1
                if not g.players[i] then return end
                if field ~= "-" then
                    local tier, name = field:match("^(%d)(.+)$")
                    tier = tonumber(tier)
                    if not tier or not TIERS[tier] or #name > 60 then return end
                    answers[key(g.players[i])] = { tier = tier, name = name:gsub("[|%c]", "") }
                end
            end
            if i ~= #g.players then return end
            g.answers[g.round] = answers
        end
        KR._pWrap(r)
    elseif sub == "E" then
        if rest:sub(1, 1) == "!" then
            if not restore(g, rest:sub(2)) then return end
        elseif g.modern then return
        elseif rest ~= "" then
            local totals = fromTotals(g, rest, P_ROUNDS)
            if not totals then return end
            g.depth = totals
        end
        KR._pEnd()
    end
end
local function receive(L, sub, rest, from, private)
    local g, k = party, key(from)
    if not g or g.over or g.spectator or not L.started or not L:Has(from) or #rest > 720 then return end
    if k == key(g.host) and sub ~= "A" then
        hostUpdate(g, sub, rest)
    elseif sub == "N" and L:IsHost() and g.round == 0 then
        local count = tonumber(rest:match("^(%d+)$"))
        if count and count >= LEGACY_SIZE and count < 4096 then g.sizes[k] = count end
    elseif (sub == "A" or sub == "D") and g.phase == "ask" then
        local got = g.answers[g.round]
        if g.modern then
            if not private or not L:IsHost() then return end
            local r, id = rest:match("^(%d+)~(%d+)$")
            r, id = tonumber(r), tonumber(id)
            if r ~= g.round or not id or id < 1 or id > 2047 then return end
            local a = load()[g.idx].answers[id]
            if not a then return end
            if sub == "D" then
                if g.wagers[k] or got[k] and got[k].id ~= id then return end
                g.wagers[k] = r
            elseif got[k] then return end
            got[k] = { tier = a.tier, name = a.name, id = id, doubled = sub == "D" }
        else
            if got[k] or sub ~= "A" or g.relay and not L:IsHost() then return end
            local r, tier, name = rest:match("^(%d+)~(%d)~(.+)$")
            if tonumber(r) ~= g.round or #name > 60 or name:find("[~|%c]") then return end
            local a = load()[g.idx].keys[norm(name, load()[g.idx].strip)]
            if not a or not TIERS[tonumber(tier)] then return end
            got[k] = { tier = a.tier, name = a.name }
        end
        pCheckAll()
        if paintParty then paintParty() end
    end
end
plobby = Games.Party.Make("KP", "Krillion Party Dive", {
    fastRelay = true, hello = VERSION, rosterDelay = 1.5,
    guildBusy = function() return party and not party.over end,
    canStart = function(L) return #L:Players() >= 2 and #L:Players() <= 10 end,
    onLobby = function(L)
        if L:Active() and not L.started then
            stopWatching()
            party = nil
        end
        if paintParty then paintParty() end
    end,
    onJoined = function() KR.Show() win.tabs:Select("party") end,
    onStart = pStart,
    onLeft = function(_, who)
        if party and not party.over then party.left[key(who)] = true pCheckAll() end
    end,
    onClosed = function(_, why) stopDive(why) end,
    onMessage = receive,
})

-- Spectators request a single private snapshot from the host. Thereafter
-- they receive just the same questions, lock indicators and reveals, with
-- no chat announcements, ranking entries, or messages sent to other viewers.
local errors = {
    busy = "No live party dive from that host.",
    old = "Watching requires matching game versions.",
    full = "All four spectator places are taken.",
    off = "The host has game sharing off.",
}
local function requestView(who, token, ver)
    local g, k = party, key(who)
    if not k or not canWatch(who) then return end
    local why
    if not Games.ShareOn() then why = "off"
    elseif not g or g.over or not plobby:IsHost() or g.round < 1 or plobby:Has(who) then why = "busy"
    elseif not g.modern or ver ~= VERSION then why = "old"
    else
        local n = 0
        for _ in pairs(g.viewers) do n = n + 1 end
        if n >= WATCH_LIMIT and not g.viewers[k] then why = "full" end
    end
    if why then sendView(who, "F~" .. token .. "~" .. why) return end
    local age = min(300, floor((GetTime() - g.t0) * 10))
    local picks = g.phase == "reveal" and packRound(g, g.round) or ""
    g.viewers[k] = wire(who)
    sendView(who, table.concat({ "S", token, g.sid, g.round, g.rounds, g.idx, age, table.concat(g.players, ","), toTotals(g), picks }, "~"))
end
function KR.Watch(name)
    if plobby:Active() or party and not party.over then return false, "Leave this dive first." end
    if watchRequest then return false, "Waiting for the host." end
    name = type(name) == "string" and wire(name)
    if not key(name) or #name > 64 or name:find("[~|,%c]") then return false, "Enter the host's name." end
    if Games.Same(name, me()) then return false, "Choose another player." end
    if not canWatch(name) then return false, "Choose a guildmate or someone in your group." end
    local ticket = { token = ("%x"):format(math.random(1, 16777215)), host = name }
    if not sendView(name, "V~" .. ticket.token .. "~" .. VERSION) then return false, "Could not contact the host." end
    watchRequest = ticket
    C_Timer.After(10, function()
        if watchRequest == ticket then watchRequest = nil FDJ.Print("No reply from the Krillion host.") end
    end)
    return true
end
local function snapshot(who, rest)
    local sid, r, count, idx, age, names, sums, data = rest:match("^(%x+)~(%d+)~(%d+)~(%d+)~(%d+)~([^~]+)~([%d,]+)~([%w_%-]*)$")
    r, count, idx, age = tonumber(r), tonumber(count), tonumber(idx), tonumber(age)
    if not sid or #sid > 12 or not length(count) or r < 1 or r > count or not load()[idx] or age > 300 then return end
    local seen, players = {}, {}
    for n in names:gmatch("[^,]+") do
        local k = key(n)
        if not k or seen[k] or #n > 64 or n:find("[|%c]") or #players >= 10 then return end
        seen[k], players[#players + 1] = true, n
    end
    if #players < 2 or key(players[1]) ~= key(who) then return end
    local g = newDive(players, wire(who), sid)
    g.modern, g.spectator, g.rounds = true, true, count
    local totals = fromTotals(g, sums, r)
    if not totals then return end
    local answers, q
    if data ~= "" then
        if #data ~= (#players + 1) * 2 then return end
        answers, q = unpackRound(g, data, 1, r, g.wagers)
        if not answers or q ~= idx then return end
    end
    watchRequest, party = nil, g
    if not win then KR.Show() end
    win.tabs:Select("party")
    if answers then
        g.phase, g.answers[r], g.questions[r], g.idx, g.round = "ask", answers, idx, idx, r
        KR._pWrap(r, totals)
    else
        g.depth = totals
        KR._pQuestion(r, idx, age / 10)
    end
    Games.Notify("krillion-party")
end
local lastReply = {}
FDJ:On("FDJ_COMM", function(kind, payload, from, channel)
    if kind ~= "KV" or channel ~= "WHISPER" or type(payload) ~= "string" or #payload > 800 then return end
    local op, token, rest = payload:match("^(%u)~(%x+)~(.*)$")
    local k = key(from)
    if not k or not op or #token > 12 then return end
    if op == "V" then
        local now = GetTime()
        if now < (lastReply[k] or 0) then return end
        local recent = 0
        for n, untilAt in pairs(lastReply) do
            if now >= untilAt then lastReply[n] = nil else recent = recent + 1 end
        end
        if recent >= 8 then return end
        lastReply[k] = now + 3
        requestView(from, token, tonumber(rest))
    elseif op == "L" then
        if party and party.sid == token then party.viewers[k] = nil end
    elseif op == "F" or op == "S" then
        if not watchRequest or watchRequest.token ~= token or k ~= key(watchRequest.host) or plobby:Active() then return end
        if op == "F" then
            watchRequest = nil
            FDJ.Print(errors[rest] or errors.busy)
        else
            snapshot(from, rest)
        end
    elseif party and party.spectator and not party.over and party.sid == token and key(party.host) == k then
        if op == "Z" then stopDive("The host stopped sharing.")
        else hostUpdate(party, op, rest) end
    end
end)
end

---------------------------------------------------------------- the clock

-- One loop for the whole window. It runs while a clock is counting or a gauge is gliding, and
-- puts itself to sleep the moment nothing is moving.
local function nameOf(n) return "|cff" .. Games.ClassHex(Games.Name(n), true) .. (Games.Name(n) or "?") .. "|r" end
local function classRGB(n)
    local hex = Games.ClassHex(Games.Name(n), true)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end

-- Party standings move locally when the host reveals the scores.
local function moveBars(f, dt)
    if not f.race:IsShown() then return false end
    local busy = false
    for _, b in ipairs(f.race.rows) do
        if b:IsShown() and b.to and b.now ~= b.to then
            local delta = b.to - b.now
            if not Games.Motion() or math.abs(delta) < 1 then b.now = b.to
            else b.now = b.now + delta * min(1, dt * 5) end
            b.fill:SetWidth(max(1, b.now))
            busy = busy or b.now ~= b.to
        end
    end
    return busy
end

local function makeRace(pp)
    local race = glass(pp, 212, H-102, .82)
    race:SetPoint("TOPLEFT", 12, -14)
    race.title = surface(race, "STANDINGS")
    race.rows = {}
    for i=1,10 do
        local b = CreateFrame("Frame", nil, race)
        b:SetSize(188, 47)
        b:SetPoint("TOPLEFT", 12, -38-(i-1)*47)
        b.name = label(b, 12, C.white, "LEFT")
        b.name:SetWidth(188)
        b.name:SetWordWrap(true)
        b.name:SetPoint("TOPLEFT")
        b.score = label(b, 11, SOFT, "LEFT")
        b.score:SetPoint("TOPLEFT", 0, -18)
        b.change = label(b, 11, ACCENT, "RIGHT")
        b.change:SetPoint("TOPRIGHT", 0, -18)
        local track = b:CreateTexture(nil,"BACKGROUND")
        track:SetPoint("BOTTOMLEFT",0, -1+10)
        track:SetSize(188,2)
        track:SetColorTexture(.32,.57,.8,.26)
        b.fill = b:CreateTexture(nil,"ARTWORK")
        b.fill:SetPoint("LEFT",track)
        b.fill:SetHeight(2)
        b.diver = art(b,"diver",17,"OVERLAY")
        b.diver:SetPoint("CENTER",b.fill,"RIGHT",0,0)
        race.rows[i] = b
    end
    return race
end
local function showRace(f, standings, reveal)
    local race = f.race
    local best = max(1000, standings[1] and standings[1].m or 0)
    local last = 1000
    for _,e in ipairs(standings) do last = max(last,e.prev) end
    local reset = race.game ~= party or race.turn ~= party.round or race.reveal ~= reveal
    race.game, race.turn, race.reveal = party, party.round, reveal
    local locked, active = 0, 0
    for i, b in ipairs(race.rows) do
        local e = standings[i]
        b:SetShown(e ~= nil)
        if e then
            local mine, done = Games.Same(e.n, me()), KR.Locked(e.n)
            if not e.left then
                active = active + 1
                if done then locked = locked + 1 end
            end
            b.name:SetText(nameOf(e.n))
            b.score:SetText((best > 1000 or standings[1].m > 0) and ("#" .. e.rank .. "   " .. commas(e.m) .. " m") or "0 m")
            b.change:SetText(e.left and "Left" or reveal and (e.gain>0 and ("+" .. commas(e.gain) .. " m") or "–")
                or done and "Ready" or "")
            b.fill:SetColorTexture(mine and 1 or .31,mine and .8 or .77,mine and .34 or 1,1)
            if reset then
                b.to = 181 * e.m / best
                b.now = reveal and Games.Motion() and 181 * e.prev / last or b.to
                b.fill:SetWidth(max(1,b.now))
                b.fill:SetShown(e.m>0)
                b.diver:SetShown(e.m>0 and (mine or e.rank==1))
            end
        end
    end
    race.title:SetText(reveal and "STANDINGS" or ("READY    " .. locked .. " / " .. active))
end


local function stakes(f, risk, animate)
    local a = party and party.phase == "ask" and party.mine
    if not a or party.spectator or #party.players < 2 then
        f.unique:Hide()
        f.shared:Hide()
        return
    end
    local m = TIERS[a.tier].pts*10
    local doubled = party.betRound == party.round or (risk and KR.CanDouble())
    f.unique:Show()
    f.shared:Show()
    f.unique:SetEdge(GOLD[1], GOLD[2], GOLD[3], doubled and .92 or .36)
    f.unique.caption:SetTone(doubled and GOLD or SOFT)
    f.shared.caption:SetTone(doubled and MISS or SOFT)
    f.shared.value:SetTone(doubled and MISS or C.white)
    if doubled then f.shared:SetEdge(MISS[1], MISS[2], MISS[3], .92)
    else f.shared:SetEdge(ACCENT[1], ACCENT[2], ACCENT[3], .36) end
    f.unique:Set(doubled and m*2 or floor(m*1.5), m*2, animate)
    f.shared:Set(doubled and 0 or m, m*2, animate)
end
local function step(dt, self)
    local busy = false
    local f = win.play
    if f:IsShown() then
        local r = f.run
        if r and not f.waiting and not r.done then
            if not r.qStart or (not r.practice and r.day ~= win.day) then
                -- the day rolled over under an open question
                self:Stop()
                win.tabs:Select("dive")
                return
            end
            local left = ROUND - (GetTime() - f.t0)
            f.timer:Set(left / ROUND, left <= 5)
            local secs = max(0, math.ceil(left))
            if f.secsShown ~= secs then
                f.secsShown = secs
                f.secs:SetText(secs .. "s")
                if left <= 5 then f.secs:SetTextColor(MISS[1], MISS[2], MISS[3]) else f.secs:SetTextColor(1, 1, 1) end
            end
            if left <= 5 and not f.warned then
                f.warned = true
                sound.Play("dive-alert")
            end
            if left <= 0 then
                local typed = f.box:GetText() or ""
                submit(typed:match("%S") and typed or (f.lastWrong or ""), "Out of time")
            end
            busy = true
        end
        if f.gauge:Step(dt) then busy = true end
    end
    local pp = win.party
    if pp:IsShown() and party then
        if party.phase == "ask" and party.t0 then
            local now = GetTime()
            local left = P_ROUND - (now - party.t0)
            local remaining = party.allAt and min(left, 3 - (now - party.allAt)) or left
            pp.timer:Set(remaining / P_ROUND, left <= 5 and left > 0 and not party.spectator and not party.mine)
            local secs = max(0, math.ceil(remaining))
            if pp.secs ~= secs then pp.secs = secs pp.clock:SetText(secs .. "s") end
            if left <= 5 and left > 0 and not party.warned and not party.mine and not party.spectator then
                party.warned = true
                sound.Play("dive-alert")
            end
            if party.allAt then
                local c = 3 - (now - party.allAt)
                local n = c > 0 and math.ceil(c) or 0
                if pp.countShown ~= n then
                    pp.countShown = n
                    pp.count:SetText(n > 0 and tostring(n) or "")
                    pp.count:Show()
                    if n > 0 then Games.Pop(pp.count, 1.4, 0.25) end
                end
            end
            if left <= 0 and not party.mine and not party.timeUp and not party.spectator then
                -- whatever is in the box when the clock stops is their answer
                local typed = pp.box:GetText() or ""
                if typed:match("%S") then pAnswer(typed) end
                if not party.mine then
                    party.timeUp = true
                    pp.answer:Hide()
                    pp.double:Hide()
                    pp.box:ClearFocus()
                    pp.box:Hide()
                    pp.note:SetEdge(MISS[1], MISS[2], MISS[3], 0.9)
                    pp.result:SetText("|cff" .. hexOf(MISS) .. "Time's up|r")
                end
            end
            -- keep going until the host wraps the round up
            if left > -(P_GRACE + 1) then busy = true end
        end
        if pp.double:IsShown() and not KR.CanDouble() then
            pp.double:Hide()
            pp.risk:SetText("Answer locked in")
            stakes(pp, false)
        end
        if moveBars(pp,dt) then busy=true end
    end
    if not busy then self:Stop() end
end

---------------------------------------------------------------- window

local LB_ROW = 22
local function boardRow(p, i)
    local r = p.rows[i]
    if r then return r end
    r = CreateFrame("Frame", nil, p.list.content)
    r:SetHeight(LB_ROW)
    r:SetPoint("LEFT")
    r:SetPoint("RIGHT", p.list, "RIGHT", -6, 0)
    r:SetPoint("TOP", 0, -(i - 1) * LB_ROW)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.rank = Kit.Text(r, "small", SOFT, "RIGHT")
    r.rank:SetPoint("LEFT", 4, 0)
    r.rank:SetWidth(32)
    r.name = Kit.Text(r, "small", C.white, "LEFT")
    r.name:SetPoint("LEFT", 38, 0)
    r.name:SetWidth(362)
    r.name:SetWordWrap(false)
    r.m = Kit.Text(r, "small", C.white, "RIGHT")
    r.m:SetPoint("RIGHT", -8, 0)
    p.rows[i] = r
    return r
end

function refreshBoard()
    local p = win and win.board
    if not (p and p:IsVisible()) then return end
    local s = store()
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myKey = plain(me()) or "?"
    local list = {}
    if s.done then list[1] = { name = Games.Name(me()) or "?", m = depth(s.answers), me = true } end
    local id, target = cardId(s), course(s)
    for k, e in pairs(s.guild) do
        if e.day == s.day and e.id == id and k ~= myKey and Games.InRoster(roster, k) then list[#list + 1] = { name = e.full or k, m = e.m } end
    end
    table.sort(list, function(a, b) if a.m ~= b.m then return a.m > b.m end return a.name < b.name end)
    local rank = 0
    for i, e in ipairs(list) do
        if i == 1 or e.m ~= list[i-1].m then rank = i end
        local r = boardRow(p, i)
        r.bg:SetColorTexture(1, 1, 1, e.me and 0.07 or (i % 2 == 0 and 0.025 or 0))
        r.rank:SetText(tostring(rank))
        r.name:SetText(nameOf(e.name))
        r.m:SetText(commas(e.m) .. " m" .. (e.m == target and "   |cffffd67bPerfect|r" or ""))
        r:Show()
    end
    for i = #list + 1, #p.rows do p.rows[i]:Hide() end
    p.list:SetContentHeight(#list * LB_ROW + 2)
    p.head.text:SetText(("GUILD  ·  DAILY DIVE #%d"):format(Games.Number(s.day, EPOCH)) .. (guildName and ("  ·  " .. guildName:upper()) or ""))
    p.empty:SetText(not guildName and "Join a guild to see its leaderboard."
        or (#list == 0 and "No one in your guild has finished today's dive yet.")
        or (#list == 1 and list[1].me and "No one else in your guild has finished today's dive yet.") or "")
    p.note.text:SetText("Deepest dives today. New dive in " .. nextIn() .. ".")
end

local function panel(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", 0, -74)
    p:SetPoint("BOTTOMRIGHT")
    p:Hide()
    return p
end

-- a strip of text on a dark plate, stretched between two side margins
local function strip(parent, y, h, justify)
    local c = Games.Chip(parent, 100, h or 26)
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", 16, y)
    c:SetPoint("TOPRIGHT", -16, y)
    c.text:ClearAllPoints()
    c.text:SetPoint("LEFT", 12, 0)
    c.text:SetPoint("RIGHT", -12, 0)
    c.text:SetJustifyH(justify or "LEFT")
    c.text:SetWordWrap(false)
    return c
end

local BODY_X = 12 + GAUGE_W + 2 -- where the question column starts when the gauge is showing
local BODY_W = W - BODY_X

-- Every winner keeps the same place in a tie. The remaining standings
-- and awards scroll separately if a full group has long names.
local function finishPanel(pb)
    local p = CreateFrame("Frame", nil, pb)
    p:SetAllPoints()
    p.pads, p.rows, p.awards = {}, {}, {}
    for i=1,3 do
        local card = glass(p,198,102,.83)
        card.place = label(card,12,SOFT,"CENTER")
        card.place:SetPoint("TOP",0,-12)
        card.who = label(card,15,C.white,"CENTER")
        card.who:SetPoint("TOP",0,-33)
        card.who:SetWidth(182)
        card.who:SetWordWrap(true)
        card.score = label(card,20,C.white,"CENTER")
        card.score:SetPoint("BOTTOM",0,10)
        card.medal = art(card,"medal",56,"OVERLAY")
        card.medal:SetPoint("BOTTOM",card,"TOP",0,-5)
        p.pads[i] = card
    end
    p.rest = glass(p,286,241,.74)
    p.rest:SetPoint("TOPLEFT",16,-237)
    surface(p.rest,"FINAL DEPTHS")
    p.more = Kit.Scroller(p.rest)
    p.more:SetPoint("TOPLEFT",8,-41)
    p.more:SetPoint("BOTTOMRIGHT",-8,9)
    p.rewards = glass(p,340,241,.74)
    p.rewards:SetPoint("TOPRIGHT",-16,-237)
    surface(p.rewards,"DIVE AWARDS")
    p.list = Kit.Scroller(p.rewards)
    p.list:SetPoint("TOPLEFT",12,-36)
    p.list:SetPoint("BOTTOMRIGHT",-8,10)
    p.empty = label(p.rewards,14,SOFT,"CENTER","No awards this time.")
    p.empty:SetPoint("CENTER")
    return p
end
local function finalResults(f)
    local p, standings, awards = f.finish, KR.Standings(), KR.Awards()
    local slots = min(3,#standings)
    local width = slots == 2 and 232 or 198
    for i, card in ipairs(p.pads) do
        local e=standings[i]
        card:SetShown(i <= slots)
        if i <= slots then
            local top = e.rank==1 and e.m>0
            local tone = top and GOLD or SOFT
            local pos = i
            if slots==3 then pos=({2,1,3})[i] end
            card:ClearAllPoints()
            card:SetSize(width, top and 116 or 102)
            card:SetPoint("BOTTOM",p,"TOP",(pos-(slots+1)/2)*(width+12),-222)
            card:SetEdge(tone[1],tone[2],tone[3],top and .9 or .32)
            card.place:SetText("#"..e.rank)
            card.place:SetTone(tone)
            card.who:SetText(nameOf(e.n))
            card.who:SetWidth(width-12)
            Kit.SetFont(card.who,15)
            if card.who:GetStringHeight()>34 then Kit.SetFont(card.who,12) end
            card.score:SetText(commas(e.m).." m")
            card.score:SetTone(top and GOLD or C.white)
            card.medal:SetShown(top)
            if top and p.played~=party and not party.why then Games.Glint(card.medal,"gold",56,true) end
        end
    end
    p.played=party
    local expanded=#standings<=3
    p.rest:SetShown(not expanded)
    p.rewards:SetWidth(expanded and 636 or 340)
    local y=0
    for i=4,10 do
        local e = standings[i]
        local r = p.rows[i]
        if e then
            if not r then
                r=label(p.more.content,12,C.white,"LEFT")
                r:SetWidth(252)
                r:SetWordWrap(true)
                p.rows[i]=r
            end
            r:SetText(soft("#"..e.rank.."    ")..nameOf(e.n).."   "..commas(e.m).." m")
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT",5,-y)
            y=y+max(26,math.ceil(r:GetStringHeight() or 12)+8)
        end
        if r then r:SetShown(e~=nil) end
    end
    p.more:SetContentHeight(y)
    p.more:To(0)
    p.empty:SetShown(#awards==0)
    y=0
    for i=1,4 do
        local a, r = awards[i], p.awards[i]
        if a then
            if not r then
                r=label(p.list.content,13,C.white,"LEFT")
                r:SetWordWrap(true)
                p.awards[i]=r
            end
            local names={}
            for j,n in ipairs(a.names) do names[j]=nameOf(n) end
            r:SetWidth(expanded and 598 or 302)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT",4,-y)
            r:SetText("|cffffd77d"..Addon.Tr(a.title).."|r    "..soft(a.reason).."\n"..table.concat(names,", "))
            y=y+max(46,math.ceil(r:GetStringHeight() or 28)+15)
        end
        if r then r:SetShown(a~=nil) end
    end
    p.list:SetContentHeight(y)
    p.list:To(0)
end

local function build()
    local f = Kit.Window("FojjiCoreKrillion", "Krillion", W, H)
    f:SetFrameStrata("DIALOG")
    win = f
    Games.Dress(f, "krillion")
    if f.backdrop then
        f.backdrop:ClearAllPoints()
        f.backdrop:SetPoint("TOPLEFT", 1, -73)
        f.backdrop:SetPoint("BOTTOMRIGHT", -1, 1)
    end
    sound.frame = f
    -- A practice dive can be ended (it never counts anyway) and a party dive can be left, the same
    -- way as its Leave button. Today's dive can't: it is one go a day against the clock.
    local function onTab(k) return f.tabs ~= nil and f.tabs.current == k end
    local function canPost()
        if not (IsInGuild and IsInGuild()) then return false end
        if onTab("party") then
            return party and party.over and not party.why and not party.spectator and not party.posted
                and f.party.share:IsVisible() or false
        end
        if not (onTab("dive") and f.summary and f.summary:IsVisible() and not f.summary.practice) then return false end
        local daily = store()
        return daily.done and daily.day == f.day and daily.postedDay ~= daily.day
    end
    local function post()
        if not canPost() then return end
        if onTab("party") then return KR._pShare() end
        local daily = store()
        if not FDJ.Say(shareLine(daily, daily.day), "GUILD") then FDJ.Print("Guild chat unavailable.") return end
        daily.postedDay = daily.day
        f.summary.share:SetLabel("Shared")
        f.summary.share:SetEnabled(false)
        Games.RefreshHeader(f)
    end
    local tools = Games.HeaderTools(f, { sound = "krillion", share = { can = canPost, run = post }, endGame = {
        active = function()
            if onTab("party") then return party ~= nil and not party.over end
            return onTab("dive") and run ~= nil and run.practice == true and not run.done
        end,
        finish = function()
            if onTab("party") then return f.leaveParty() end
            run = nil
            loop:Stop()
            f.play.timer:Rest()
            showHome()
        end,
        ask = function()
            if onTab("party") then return plobby:IsHost() and "End this dive for everyone?" or "Leave this dive?" end
            return "End this practice dive?"
        end,
        tip = function() return onTab("party") and "Leave this party dive." or "Stop this practice dive." end,
    }, help = {
        "Answer seven Warcraft questions a day.",
        "Any answer that fits counts.",
        "Rare answers earn more metres.",
        "Party dives give 50% extra for a unique answer.",
        "Double or nothing can be used once per dive. A shared answer scores zero.",
        "Wrong guesses are free. Keep trying.",
        "Click a question in your results to practise it on its own.",
    } })
    f.sub = Kit.Text(f.head, "small", SOFT, "RIGHT")
    f.sub:SetPoint("RIGHT", tools.list[#tools.list], "LEFT", -8, 0)
    f.sub:SetText("Warcraft trivia")
    loop = Games.Loop(f, step)

    local home = panel(f)
    f.home = home
    local mascot = art(home, "krill", 98)
    mascot:SetPoint("TOP", 0, -20)
    home.title = label(home, 31, C.white, "CENTER")
    home.title:SetPoint("TOP", 0, -125)
    local intro = label(home, 15, C.white, "CENTER", "7 questions     ·     25 seconds each")
    intro:SetPoint("TOP", 0, -169)
    local legend = glass(home, 468, 165, .79)
    legend:SetPoint("TOP", 0, -204)
    home.bars = {}
    surface(legend, "RARER ANSWERS GO DEEPER")
    for t = 1, #TIERS do
        local tier = TIERS[t]
        local x, y = 24 + floor((t-1)/3)*223, -51 - ((t-1)%3)*38
        local track = legend:CreateTexture(nil, "BACKGROUND", nil, 2)
        track:SetSize(197, 4)
        track:SetPoint("TOPLEFT", x, y-12)
        track:SetColorTexture(.46, .74, .96, .19)
        local bar = legend:CreateTexture(nil, "ARTWORK")
        bar:SetSize(197 * tier.pts / TIERS[#TIERS].pts, 4)
        bar:SetPoint("LEFT", track)
        local c = tier.read
        bar:SetColorTexture(c[1], c[2], c[3], 1)
        home.bars[t] = bar
        local title = label(legend, 13, C.white, "LEFT", tier.name)
        title:SetPoint("LEFT", legend, "TOPLEFT", x, y)
        local val = label(legend, 13, c, "RIGHT", commas(tier.pts * 10) .. " m")
        val:SetPoint("RIGHT", legend, "TOPLEFT", x + 197, y)
    end
    home.go = Kit.Button(home, "Start dive", 196, 38, function() startDaily() end, "primary")
    home.go:SetPoint("TOP", -72, -389)
    local practice = Kit.Button(home, "Practice", 132, 38, function() startPractice() end)
    practice:SetPoint("LEFT", home.go, "RIGHT", 12, 0)
    practice.tip = "Practice"
    practice.tipBody = "Seven random questions. No score on the guild board."
    home.stats = label(home, 14, SOFT, "CENTER")
    home.stats:SetPoint("BOTTOM", 0, 45)

    local play = panel(f)
    f.play = play
    play.gauge = makeGauge(play)
    play.gauge:SetPoint("TOPLEFT", 14, -14)
    local body = CreateFrame("Frame", nil, play)
    body:SetPoint("TOPLEFT", BODY_X, 0)
    body:SetPoint("BOTTOMRIGHT")
    local bw = BODY_W - 28
    play.head = Games.Chip(body, bw, 32)
    play.head:SetFill(.02, .055, .105, .76)
    play.head:SetPoint("TOPLEFT", 12, -14)
    play.head.text:ClearAllPoints()
    play.head.text:SetPoint("LEFT", 12, 0)
    Kit.SetFont(play.head.text,13)
    play.head.text:SetTextColor(ACCENT[1], ACCENT[2], ACCENT[3])
    play.secs = Kit.Text(play.head, 15, C.white, "RIGHT")
    play.secs:SetPoint("RIGHT", -12, 0)
    local qcard = glass(body, bw, 153)
    qcard:SetPoint("TOPLEFT", 12, -56)
    play.prompt = Kit.Text(qcard, 22, C.white, "CENTER")
    play.prompt:SetPoint("CENTER", 0, 9)
    play.prompt:SetWidth(bw - 42)
    play.prompt:SetWordWrap(true)
    play.pips = {}
    for i = 1, PER_DAY do
        local pip = qcard:CreateTexture(nil, "ARTWORK")
        pip:SetSize(24, 3)
        pip:SetPoint("BOTTOM", (i - (PER_DAY + 1) / 2) * 29, 17)
        play.pips[i] = pip
    end
    play.timer = makeTimer(body, bw, ROUND)
    play.timer:SetPoint("TOPLEFT", 12, -211)
    play.box = Kit.Input(body, bw - 110, 38, "Your answer")
    play.box:SetPoint("TOPLEFT", 12, -239)
    Kit.SetFont(play.box, 16)
    play.box:SetMaxLetters(60)
    play.box:SetScript("OnEnterPressed", function(self) guess(self:GetText() or "") end)
    play.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local go = Kit.Button(body, "Answer", 100, 38, function() guess(play.box:GetText() or "") end, "primary")
    go:SetPoint("LEFT", play.box, "RIGHT", 10, 0)
    play.answer = go
    play.box:HookScript("OnTextChanged", function(self, user)
        if play.waiting then return end
        go:SetEnabled((self:GetText() or ""):find("%S") ~= nil)
        if user and play.lastWrong then
            play.lastWrong = nil
            play.wrongAt = play.wrongAt + 1
            idlePlate(play)
        end
    end)
    play.plate = makePlate(body, bw)
    play.plate:SetFill(.02,.06,.11,.79)
    play.plate:SetPoint("TOPLEFT", 12, -291)
    play.benchmark = meter(body, (bw-10)/2, "Before", ACCENT)
    play.benchmark:SetPoint("TOPLEFT", 12, -363)
    play.attempt = meter(body, (bw-10)/2, "Best possible", GOLD)
    play.attempt:SetPoint("TOPLEFT", play.benchmark, "TOPRIGHT", 10, 0)
    local skip = Kit.Button(body, "Skip", 94, 28, function() submit("", "Skipped") end)
    skip:SetPoint("BOTTOMRIGHT", -16, 17)
    skip.tip = "Skip"
    skip.tipBody = "No points for this question."
    play.skip = skip

    -- summary
    local sum = panel(f)
    f.summary = sum
    local card = CreateFrame("Frame", nil, sum)
    card:SetPoint("TOPLEFT", 16, -10)
    card:SetPoint("TOPRIGHT", -16, -10)
    card:SetHeight(80)
    Games.Panel(card, "dark")
    sum.medal = art(card,"medal",58,"OVERLAY")
    sum.medal:SetPoint("TOP",48,-3)
    sum.stripe = card:CreateTexture(nil, "ARTWORK")
    sum.stripe:SetPoint("TOPLEFT", 1, -1)
    sum.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    sum.stripe:SetWidth(4)
    sum.title = Kit.Text(card, 11, SOFT, "LEFT")
    sum.title:SetPoint("TOPLEFT", 16, -10)
    sum.big = Kit.Text(card, 22, C.white, "LEFT")
    sum.big:SetPoint("TOPLEFT", 16, -24)
    sum.best = Kit.Text(card, "small", C.white, "RIGHT")
    sum.best:SetPoint("TOPRIGHT", -14, -12)
    sum.next = Kit.Text(card, "small", SOFT, "RIGHT")
    sum.next:SetPoint("TOPRIGHT", sum.best, "BOTTOMRIGHT", 0, -6)
    local gauge = CreateFrame("Frame", nil, card)
    gauge:SetPoint("BOTTOMLEFT", 16, 12)
    gauge:SetPoint("BOTTOMRIGHT", -14, 12)
    gauge:SetHeight(8)
    Kit.Fill(gauge, C.shadow, 0.6)
    sum.gauge = gauge
    sum.segs = {}
    for i = 1, PER_DAY do
        local t = gauge:CreateTexture(nil, "ARTWORK")
        t:SetHeight(8)
        sum.segs[i] = t
    end
    -- one chip per question
    sum.list = Kit.Scroller(sum)
    sum.list:SetPoint("TOPLEFT",16,-101)
    sum.list:SetPoint("BOTTOMRIGHT",-16,86)
    sum.rows = {}
    for i = 1, PER_DAY do
        local row = glass(sum.list.content, 100, 36, .82)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 16, -98 - (i - 1) * 40)
        row:SetPoint("TOPRIGHT", -16, -98 - (i - 1) * 40)
        row.text:Hide()
        row.hl = row:CreateTexture(nil, "BACKGROUND", nil, 2)
        row.hl:SetAllPoints()
        row.hl:SetColorTexture(1, 1, 1, 0)
        row.stripe = row:CreateTexture(nil, "ARTWORK")
        row.stripe:SetPoint("TOPLEFT", 1, -1)
        row.stripe:SetPoint("BOTTOMLEFT", 1, 1)
        row.stripe:SetWidth(3)
        row.n = Kit.Text(row, "small", SOFT, "CENTER")
        row.n:SetPoint("LEFT", 8, 0)
        row.n:SetWidth(16)
        row.n:SetText(i)
        row.q = Kit.Text(row, 12, SOFT, "LEFT")
        row.q:SetPoint("TOPLEFT", 30, -4)
        row.q:SetWordWrap(true)
        row.a = Kit.Text(row, "normal", C.white, "LEFT")
        row.a:SetPoint("TOPLEFT", row.q, "BOTTOMLEFT", 0, -1)
        row.a:SetWordWrap(true)
        row.p = Kit.Text(row, "small", C.white, "RIGHT")
        row.p:SetPoint("RIGHT", -10, 0)
        row.p:SetWidth(66)
        row.pill = CreateFrame("Frame", nil, row)
        row.pill:SetHeight(16)
        row.pill:SetPoint("BOTTOMRIGHT", -84, 4)
        row.pill.bg = row.pill:CreateTexture(nil, "BACKGROUND")
        row.pill.bg:SetAllPoints()
        row.pill.t = Kit.Text(row.pill, 11, C.white, "CENTER")
        row.pill.t:SetPoint("CENTER", 0, 0)
        row:EnableMouse(true)
        row:SetScript("OnEnter", function(self)
            self.hl:SetColorTexture(1, 1, 1, 0.05)
            if not self.prompt then return end
            local d = pick(self.prompt, 3, true, self.mine)
            local lines = { Addon.Tr("Examples") .. "    " .. table.concat(pick(self.prompt, 3), ", ") }
            if self.mine and TIERS[self.mine.tier].pts == self.prompt.best then
                lines[2] = "You found a top answer."
            else lines[2] = Addon.Tr("Best answer") .. "    " .. example(self.prompt) end
            if #d>0 then lines[#lines+1] = Addon.Tr("Rare picks") .. "    " .. table.concat(d,", ") end
            Kit.Tip(self, self.prompt.q, lines)
        end)
        row:SetScript("OnMouseUp", function(self, button)
            local old = current()
            if button == "LeftButton" and sum:IsVisible() and self:IsMouseOver() and old.done and old.list[i] then
                if GameTooltip then GameTooltip:Hide() end
                startPractice({old.list[i]})
            end
        end)
        row:SetScript("OnLeave", function(self)
            self.hl:SetColorTexture(1, 1, 1, 0)
            if GameTooltip then GameTooltip:Hide() end
        end)
        sum.rows[i] = row
    end
    -- the line that goes to guild chat
    sum.line = strip(sum, -(H-74)+76, 26, "CENTER")
    sum.share = Kit.Button(sum, "Share to guild", 130, 26, post, "primary")
    sum.share:RegisterForClicks("LeftButtonUp")
    sum:HookScript("OnHide", function() Games.RefreshHeader(f) end)
    sum.share:SetPoint("BOTTOMRIGHT", -16, 14)
    sum.share.tip = "Share to guild"
    sum.share.tipBody = "Posts the line above in guild chat."
    sum.again = Kit.Button(sum, "Practice", 90, 26, function() startPractice() end)
    sum.again:SetPoint("BOTTOMLEFT", 16, 14)
    sum.again.tip = "Practice"
    sum.again.tipBody = "Seven random questions. Unranked."
    sum.redo = Kit.Button(sum, "Retry", 96, 26, function()
        local list = sum.redo.list
        if sum:IsShown() and list and #list > 0 then startPractice(list) end
    end)
    sum.redo:SetPoint("LEFT", sum.again, "RIGHT", 8, 0)
    sum.redo.tip = "Retry questions"
    sum.redo.tipBody = "Practise just the questions where you missed the top answer. Your daily score stays the same."
    sum.returnDay = Kit.Button(sum, "Daily result", 120, 26, function()
        run = nil
        f.tabs:Select("dive")
    end)
    sum.returnDay:SetPoint("BOTTOMRIGHT", -16, 14)

    -- guild board
    local board = panel(f)
    f.board = board
    board.head = strip(board, -10, 26)
    board.head.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    local box = CreateFrame("Frame", nil, board)
    box:SetPoint("TOPLEFT", 16, -42)
    box:SetPoint("BOTTOMRIGHT", -16, 48)
    Games.Panel(box, "dark")
    board.list = Kit.Scroller(box)
    board.list:SetPoint("TOPLEFT", 1, -1)
    board.list:SetPoint("BOTTOMRIGHT", -1, 1)
    board.rows = {}
    board.empty = Kit.Text(box, "small", SOFT, "CENTER")
    board.empty:SetPoint("CENTER")
    board.empty:SetWidth(340)
    board.empty:SetWordWrap(true)
    board.note = strip(board, 0, 26)
    board.note:ClearAllPoints()
    board.note:SetPoint("BOTTOMLEFT", 16, 14)
    board.note:SetPoint("BOTTOMRIGHT", -16, 14)
    board.note.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    board:SetScript("OnShow", function() share() refreshBoard() end)

    local pp = panel(f)
    f.party = pp
    pp.race = makeRace(pp)
    local pb = CreateFrame("Frame", nil, pp)
    pb:SetPoint("TOPLEFT", 0, 0)
    pb:SetPoint("BOTTOMRIGHT")
    pp.body = pb
    pp.head = strip(pb,-14,30)
    pp.head:SetFill(.02,.06,.11,.8)
    pp.head.text:SetTextColor(ACCENT[1],ACCENT[2],ACCENT[3])
    Kit.SetFont(pp.head.text,13)
    pp.clock = label(pp.head,14,C.white,"RIGHT")
    pp.clock:SetPoint("RIGHT",-12,0)
    pp.card = glass(pb,W-32,62)
    pp.card:SetPoint("TOP",0,-56)
    pp.title = label(pp.card,21,C.white,"CENTER")
    pp.title:SetPoint("TOP",0,-16)
    pp.title:SetWidth(W-72)
    pp.title:SetWordWrap(true)

    local setup = CreateFrame("Frame", nil, pb)
    pp.setup=setup
    setup:SetAllPoints()
    art(setup,"krill",94):SetPoint("TOP",0,-22)
    local heading=label(setup,30,C.white,"CENTER","Party dive")
    heading:SetPoint("TOP",0,-122)
    local intro=label(setup,15,C.white,"CENTER","2–10 players     ·     20 seconds per question")
    intro:SetPoint("TOP",0,-166)
    local deck=glass(setup,446,117,.81)
    deck:SetPoint("TOP",0,-203)
    local rule=deck:CreateTexture(nil,"ARTWORK")
    rule:SetSize(358,1)
    rule:SetPoint("TOP",0,-66)
    rule:SetColorTexture(.46,.74,.96,.31)
    local note=label(deck,15,ACCENT,"CENTER","Unique answers earn 50% extra.")
    note:SetPoint("TOP",0,-17)
    local risk=label(deck,13,C.white,"CENTER","Once per dive, risk double or nothing.")
    risk:SetPoint("TOP",0,-40)
    local count=label(deck,13,C.white,"LEFT","Questions")
    count:SetPoint("BOTTOMLEFT",47,23)
    local function report(ok,why)
        if not ok and why then FDJ.Print(why) end
    end
    pp.length=Kit.Segmented(pb,{{5,"5"},{7,"7"},{10,"10"}},function(n)
        report(KR.SetPartyLength(n))
        pp.length:Select(KR.PartyLength(),true)
    end)
    pp.length:SetSize(205,28)
    local function watch()
        local ok, why=KR.Watch(pp.hostName:GetText())
        if ok then pp.hostName:ClearFocus() else report(ok,why) end
    end
    pp.hostName=Games.NameBox(setup,213,32,"Host name",watch)
    pp.hostName:SetPoint("TOP",-63,-450)
    local watchBtn=Kit.Button(setup,"Spectate",116,32,watch)
    watchBtn:SetPoint("LEFT",pp.hostName,"RIGHT",10,0)
    watchBtn.tip="Spectate"
    watchBtn.tipBody="Watch a guildmate or group member who shares scores."
    local w= W-224-32
    pp.qcard = glass(pb,w,125)
    pp.qcard:SetPoint("TOPLEFT",16,-55)
    pp.rounds = {}
    for i=1,10 do
        local pip=pp.qcard:CreateTexture(nil,"ARTWORK")
        pip:Hide()
        pp.rounds[i]=pip
    end
    pp.prompt = label(pp.qcard,20,C.white,"CENTER")
    pp.prompt:SetPoint("CENTER")
    pp.prompt:SetWidth(w-32)
    pp.prompt:SetWordWrap(true)
    pp.timer = makeTimer(pb,w,P_ROUND)
    pp.timer:SetPoint("TOPLEFT",16,-182)
    pp.box = Kit.Input(pb,w-100,36,"Your answer")
    pp.box:SetPoint("TOPLEFT",16,-206)
    pp.box:SetMaxLetters(60)
    Kit.SetFont(pp.box,16)
    pp.box:SetScript("OnEnterPressed", function(self) pAnswer(self:GetText() or "") end)
    pp.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pp.answer=Kit.Button(pb,"Answer",92,36,function() pAnswer(pp.box:GetText() or "") end,"primary")
    pp.answer:SetPoint("LEFT",pp.box,"RIGHT",8,0)
    pp.box:HookScript("OnTextChanged", function(self, user)
        pp.answer:SetEnabled((self:GetText() or ""):find("%S") ~= nil)
        if user and pp.rejected and party and party.phase == "ask" and not party.mine and not party.timeUp then
            pp.rejected = nil
            pp.note:SetEdge(.35,.68,.92,.4)
            pp.result:SetText("Unique answers earn 50% extra.")
        end
    end)
    pp.note=Games.Chip(pb,w,55)
    pp.note:SetFill(.015,.045,.1,.78)
    pp.note:SetPoint("TOPLEFT",16,-255)
    pp.result=pp.note.text
    Kit.SetFont(pp.result,14)
    pp.result:SetWidth(w-24)
    pp.result:SetWordWrap(true)
    pp.double=Kit.Button(pb,"Double or nothing",195,34,function()
        local ok, reason=KR.Double()
        if ok then sound.Play("dive-stake") else report(ok,reason) end
    end,"primary")
    pp.double:SetPoint("TOP",0,-328)
    pp.unique = meter(pb, (w-10)/2, "Unique", GOLD)
    pp.unique:SetPoint("TOPLEFT",16,-201)
    pp.shared = meter(pb, (w-10)/2, "Shared", ACCENT)
    pp.shared:SetPoint("TOPLEFT",pp.unique,"TOPRIGHT",10,0)
    pp.double:HookScript("OnEnter", function() stakes(pp,true,true) end)
    pp.double:HookScript("OnLeave", function() stakes(pp,false,true) end)
    pp.risk=label(pb,13,C.white,"CENTER")
    pp.risk:SetWidth(w-22)
    pp.risk:SetPoint("TOP",0,-375)
    pp.risk:SetWordWrap(true)
    pp.count=label(pb,40,GOLD,"CENTER")
    pp.count:SetPoint("TOP",0,-430)

    pp.reveal=Kit.Scroller(pb)
    pp.reveal:SetPoint("TOPLEFT",16,-131)
    pp.reveal:SetPoint("BOTTOMRIGHT",-12,12)
    pp.boards={}
    pp.finish=finishPanel(pb)
    pp.rows={}
    for i=1,10 do
        local row=glass(pb,302,43)
        row:SetPoint("TOPLEFT",24+((i-1)%2)*318,-190-floor((i-1)/2)*50)
        row.name=label(row,14,C.white,"LEFT")
        row.name:SetPoint("LEFT",12,0)
        row.name:SetWidth(220)
        row.name:SetWordWrap(true)
        row.role=label(row,12,ACCENT,"RIGHT")
        row.role:SetPoint("RIGHT",-12,0)
        pp.rows[i]=row
    end
    pp.go = Kit.Button(pb,"Host a dive",198,36,function()
        if plobby:Active() and not plobby.started then
            if plobby:IsHost() then plobby:Start() end
        elseif party and party.over and Games.Same(party.host,me()) and not party.why then
            report(KR.Rematch())
        elseif plobby:Host(true) then
            party=nil
            Games.Notify("krillion-party")
            paintParty()
        end
    end,"primary")
    pp.ask = Kit.Button(setup, "Ask guild", 198, 36, function()
        if plobby:AskGuild() then Games.Notify("krillion-party") end
    end)
    pp.ask:RegisterForClicks("LeftButtonUp")
    pp.ask:SetPoint("TOP",103,-342)
    pp.inviteRow=Games.InviteRow(pb,plobby,W-86)
    pp.inviteRow:SetPoint("TOPLEFT",43,-139)
    pp.cancel=Kit.Button(pb,"Leave",114,32,KR.LeaveParty)
    pp.cancel:SetPoint("BOTTOMLEFT",16,20)
    f.leaveParty=KR.LeaveParty
    pp.share=Kit.Button(pb,"Share to guild",142,32,post)
    pp.share:RegisterForClicks("LeftButtonUp")
    pp.share:HookScript("OnHide", function() Games.RefreshHeader(f) end)
    pp.share:SetPoint("BOTTOMRIGHT",-16,20)

    f.tabs = Kit.Tabs(f, { { "dive", "Today's dive" }, { "party", "Party dive" }, { "board", "Guild leaderboard" } }, function(k)
        board:SetShown(k == "board")
        pp:SetShown(k == "party")
        if k == "party" then
            home:Hide() play:Hide() sum:Hide()
            paintParty()
        elseif k == "board" then
            ocean(.65)
            home:Hide() play:Hide() sum:Hide()
            refreshBoard()
        elseif run and run.practice and not run.done then
            showPlay()
        elseif run and run.practice then
            showSummary()
        else
            local s = current()
            if s.done then showSummary()
            elseif s.qStart then startDaily()
            else showHome() end
        end
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, -70)
    rule:SetPoint("TOPRIGHT", -12, -70)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)
    -- the wait for tomorrow's dive ticks once a second, and only while the window is open
    local function tick()
        if store().day ~= f.day then
            f.day = store().day
            if not (party and not party.over) and not (run and run.practice) then f.tabs:Select(f.tabs.current or "dive") end
            return
        end
        if sum:IsShown() and not sum.practice then sum.next:SetText("Next dive in " .. nextIn()) end
        if board:IsShown() then board.note.text:SetText("Deepest dives today. New dive in " .. nextIn() .. ".") end
    end
    f._tick = tick
    f:HookScript("OnShow", function()
        share()
        f.day = store().day
        if (party and not party.over) or (plobby:Active() and not plobby.started) then f.tabs:Select("party") else f.tabs:Select("dive") end
        if not f.clock then f.clock = C_Timer.NewTicker(1, tick) end
    end)
    f:HookScript("OnHide", function()
        play.box:ClearFocus()
        pp.box:ClearFocus()
        pp.hostName:ClearFocus()
        if f.clock then f.clock:Cancel() f.clock = nil end
        loop:Stop()
        play.timer:Rest()
        pp.timer:Rest()
        if run and run.practice then run = nil end
    end)
    Games.Window(f, "krillion")
    return f
end

-- A board in the reveal: one answer written out in full, what it was worth, and under it everyone
-- who gave it. Nothing on it has a fixed height: it is as tall as its words need.
local function makeBoard(parent)
    local b = Games.Chip(parent, 100, 46)
    b.text:Hide()
    b.tint = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.tint:SetAllPoints()
    b.tint:SetColorTexture(1, 1, 1, 1)
    b.tint:SetAlpha(0)
    b.stripe = b:CreateTexture(nil, "ARTWORK")
    b.stripe:SetPoint("TOPLEFT", 1, -1)
    b.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    b.stripe:SetWidth(4)
    b.answer = Kit.Text(b, 15, C.white, "LEFT")
    b.answer:SetWordWrap(true)
    b.who = Kit.Text(b, 12, C.white, "LEFT")
    b.who:SetWordWrap(true)
    b.pts = Kit.Text(b, 14, C.white, "RIGHT")
    b.tier = Kit.Text(b, 11, C.white, "RIGHT")
    b:Hide()
    return b
end
local function tall(fs, least)
    local h = fs:GetStringHeight()
    return h and h > least and h or least
end
-- sets a board out at this width and gives back its height. stacked: the kind of answer and its
-- depth go on a line of their own under the names (for narrow boards); small: a size smaller
local function layBoard(b, w, stacked, small)
    Kit.SetFont(b.answer, small and 13 or 15)
    Kit.SetFont(b.who, small and 11 or 12)
    b:SetWidth(w)
    local inner = w - 14 - 10
    local side = 0
    b.answer:ClearAllPoints()
    b.who:ClearAllPoints()
    b.pts:ClearAllPoints()
    b.tier:ClearAllPoints()
    if not stacked then
        side = math.ceil(max(b.pts:GetStringWidth() or 0, b.tier:GetStringWidth() or 0)) + 14
        b.pts:SetPoint("TOPRIGHT", -10, -8)
        b.tier:SetJustifyH("RIGHT")
        b.tier:SetPoint("TOPRIGHT", b.pts, "BOTTOMRIGHT", 0, -4)
    end
    b.answer:SetPoint("TOPLEFT", 14, -8)
    b.answer:SetWidth(inner - side)
    b.who:SetPoint("TOPLEFT", b.answer, "BOTTOMLEFT", 0, -4)
    b.who:SetWidth(inner - side)
    local h = 8 + tall(b.answer, small and 13 or 15) + 4 + tall(b.who, small and 11 or 12)
    if stacked then
        b.tier:SetJustifyH("LEFT")
        b.tier:SetPoint("TOPLEFT", b.who, "BOTTOMLEFT", 0, -5)
        b.pts:SetPoint("TOPRIGHT", b.who, "BOTTOMRIGHT", 0, -3)
        h = h + 5 + 14
    else
        h = max(h, 8 + 14 + 4 + 11)
    end
    return math.ceil(h + 8)
end
-- a board arrives: unseen until its turn, then it fades up and settles
local function arrive(b, delay)
    local g = b.arrive
    if not g then
        g = b:CreateAnimationGroup()
        g.wait = g:CreateAnimation("Alpha")
        g.wait:SetOrder(1)
        g.wait:SetFromAlpha(0)
        g.wait:SetToAlpha(0)
        g.fade = g:CreateAnimation("Alpha")
        g.fade:SetOrder(2)
        g.fade:SetFromAlpha(0)
        g.fade:SetToAlpha(1)
        g.fade:SetDuration(0.22)
        g.grow = g:CreateAnimation("Scale")
        g.grow:SetOrder(2)
        g.grow:SetDuration(0.22)
        if g.grow.SetOrigin then g.grow:SetOrigin("CENTER", 0, 0) end
        if g.grow.SetSmoothing then g.grow:SetSmoothing("OUT") end
        if g.grow.SetScaleFrom then
            g.grow:SetScaleFrom(0.94, 0.94)
            g.grow:SetScaleTo(1, 1)
        else
            g.grow:SetScale(1, 1)
        end
        b.arrive = g
    end
    if g:IsPlaying() then g:Stop() end
    g.wait:SetDuration(max(0.02, delay or 0))
    g:Play()
end

local PARTS = { "head", "card", "setup", "length", "qcard", "timer", "box", "answer", "note", "go",
    "cancel", "share", "count", "race", "reveal", "finish", "double", "risk", "unique", "shared" }
local want = {}
local function only(f, ...)
    for k in pairs(want) do want[k] = nil end
    for i = 1, select("#", ...) do want[(select(i, ...))] = true end
    for _,k in ipairs(PARTS) do f[k]:SetShown(want[k] or false) end
end
local function prepParty(f)
    local active, host = plobby:Active() and not plobby.started, plobby:IsHost()
    f.length:Select(KR.PartyLength(), true)
    f.length:ClearAllPoints()
    f.go:ClearAllPoints()
    f.title:ClearAllPoints()
    ocean(0)
    if not active then
        only(f, "setup", "length", "go")
        f.length:SetPoint("TOP",57,-274)
        local guild = Games.Party.CanAskGuild(plobby.kind)
        f.ask:SetShown(guild)
        f.go:SetPoint("TOP",guild and -103 or 0,-342)
        f.go:SetEnabled(true)
        f.go:SetAlpha(1)
        f.go:SetLabel(FDJ.GroupChannel() and "Invite group" or "Create lobby")
        return
    end
    only(f, "card", "head", "cancel")
    local players, classic = plobby:Players(), KR.PartyClassic()
    f.card:SetHeight(65)
    f.title:SetWidth(324)
    f.title:SetPoint("LEFT",20,0)
    f.title:SetJustifyH("LEFT")
    f.title:SetText(Addon.Tr("Party lobby") .. "    " .. #players .. "/10")
    f.head.text:SetText(host and (classic and "Classic rules   ·   5 questions   ·   Older addon in the lobby" or KR.PartyLength() .. " questions   ·   20 seconds each") or
        Addon.Tr("Waiting for %s to start"):format(nameOf(plobby.host)))
    f.go:SetPoint("BOTTOM",0,18)
    f.go:SetShown(host)
    f.go:SetLabel("Start dive")
    f.go:SetEnabled(#players>=2)
    f.go:SetAlpha(#players>=2 and 1 or .45)
    f.length:SetPoint("TOPRIGHT",-31,-74)
    f.length:SetShown(host and not classic)
    for i,n in ipairs(players) do
        local r=f.rows[i]
        if r then
            local c=Games.Same(n,me()) and ACCENT or SOFT
            r:SetEdge(c[1],c[2],c[3],Games.Same(n,me()) and .65 or .23)
            r.name:SetText(nameOf(n))
            r.role:SetText(Games.Same(n,plobby.host) and "Host" or Games.Same(n,me()) and "You" or "")
            r:Show()
        end
    end
    f.cancel:SetLabel(host and "Cancel" or "Leave")
end
local function ask(f, standings)
    if party.spectator or party.mine or party.timeUp then
        only(f, "head", "qcard", "timer", "note", "race")
    else
        only(f, "head", "qcard", "timer", "note", "race", "box", "answer")
    end
    showRace(f,standings,false)
    f.clock:Show()
    local fresh=f.askRound~=party.round or f.askGame~=party
    if fresh then
        f.askRound, f.askGame = party.round, party
        f.timer.low=nil
        f.timer:Set(1,false)
        f.rejected=nil
        f.box:SetText("")
        f.answer:SetEnabled(false)
        f.countShown=nil
        f.secs = nil
        f.clock:SetText("")
        f.prompt:SetPoint("CENTER",0,5)
        for i,pip in ipairs(f.rounds) do
            pip:SetShown(i<=party.rounds)
            if i<=party.rounds then
                local c=i==party.round and C.white or ACCENT
                pip:SetPoint("BOTTOM",(i-(party.rounds+1)/2)*29,8)
                pip:SetSize(24,i==party.round and 6 or 3)
                pip:SetColorTexture(c[1],c[2],c[3],i>party.round and .27 or 1)
            end
        end
    end
    f.count:SetShown(party.allAt~=nil)
    f.qcard:SetHeight(125)
    Kit.SetFont(f.prompt,20)
    f.head.text:SetText(((party.spectator and "SPECTATING" or "PARTY DIVE").."   ·   %d / %d"):format(party.round, party.rounds))
    f.prompt:SetText(load()[party.idx].q)
    f.note:SetEdge(.35,.68,.92,.4)
    if party.spectator then
        f.cancel:Show()
        f.cancel:SetLabel("Stop watching")
        f.result:SetText(Addon.Tr("Watching %s"):format(nameOf(party.host)))
    elseif party.mine then
        local a = party.mine
        local c = TIERS[a.tier].read
        f.note:SetEdge(c[1],c[2],c[3],.9)
        f.result:SetText(a.name .. "    " .. tierText(a.tier))
        f.risk:Show()
        if KR.CanDouble() then
            f.double:Show()
            f.risk:SetText("Once per dive, risk double or nothing.")
        elseif party.betRound==party.round then
            f.risk:SetText("|cffffd57aDouble or nothing|r")
        else
            f.risk:SetText("Answer locked in")
        end
        stakes(f, f.double:IsShown() and f.double:IsMouseOver())
    elseif party.timeUp then
        f.result:SetText("Time's up")
    else
        f.box:Show()
        f.answer:Show()
        if fresh then focusAnswer(f.box) end
        if f.rejected then
            f.note:SetEdge(MISS[1],MISS[2],MISS[3],.9)
        elseif fresh or f.note.round~=party.round then
            f.note.round=party.round
            f.result:SetText("Unique answers earn 50% extra.")
        end
    end
end

function paintParty()
    local f = win and win.party
    if not (f and f:IsVisible()) then return end
    for _,r in ipairs(f.rows) do r:Hide() end
    for _,b in ipairs(f.boards) do b:Hide() end
    f.clock:Hide()
    local racing=party and (party.phase=="ask" or party.phase=="reveal")
    local x=racing and 224 or 0
    if f.bodyX ~= x then
        f.bodyX = x
        f.body:ClearAllPoints()
        f.body:SetPoint("TOPLEFT",x,0)
        f.body:SetPoint("BOTTOMRIGHT")
    end
    f.inviteRow:SetShown(not party and plobby:Active() and not plobby.started and plobby:IsHost() and #plobby:Players()<10 or false)
    if not party then prepParty(f) return end
    if party.phase=="wait" then
        only(f,"card")
        f.card:SetHeight(62)
        f.title:ClearAllPoints()
        f.title:SetPoint("CENTER")
        f.title:SetJustifyH("CENTER")
        f.title:SetText("Get ready")
        return
    end
    local standings = KR.Standings()
    local myKey = Games.Key(me())
    local mine = party.spectator and (standings[1] and standings[1].m or 0) or pTotal(myKey)
    ocean(mine/(1500*party.rounds+(party.modern and 500 or 0)))
    if party.phase == "ask" then
        ask(f,standings)
        loop:Start()
        return
    end
    f.timer:Rest()
    if party.phase == "reveal" then
        only(f, "head", "qcard", "race", "reveal")
        showRace(f,standings,true)
        f.head.text:SetText(("ANSWERS    ·    %d / %d"):format(party.round,party.rounds))
        f.prompt:SetText(load()[party.idx].q)
        f.qcard:SetHeight(66)
        f.prompt:SetPoint("CENTER",0,0)
        for _,pip in ipairs(f.rounds) do pip:Hide() end
        Kit.SetFont(f.prompt,15)

        local answers = party.answers[party.round] or {}
        -- everyone who gave the same answer shares a board; the ones with no answer share the last
        local groups, byAnswer = {}, {}
        for _, n in ipairs(party.players) do
            local k = Games.Key(n)
            local a = answers[k]
            if a and not a.tier then a = nil end
            local id = a and ((a.doubled and "d:" or "a:") .. a.name) or "none"
            local g = byAnswer[id]
            if not g then
                local m, lone = pScore(party.round, k)
                g = { a = a, m = a and m or 0, lone = a and lone or false, names = {}, mine = false }
                byAnswer[id] = g
                groups[#groups + 1] = g
            end
            g.names[#g.names + 1] = n
            if k == myKey then g.mine = true end
        end
        table.sort(groups, function(a, b)
            if (a.a ~= nil) ~= (b.a ~= nil) then return a.a ~= nil end
            if a.a and b.a and a.a.tier ~= b.a.tier then return a.a.tier > b.a.tier end
            if a.m ~= b.m then return a.m > b.m end
            return (a.a and a.a.name or "") < (b.a and b.a.name or "")
        end)
        for i, g in ipairs(groups) do
            local b = f.boards[i]
            if not b then
                b = makeBoard(f.reveal.content)
                f.boards[i] = b
            end
            local c = g.a and TIERS[g.a.tier].read or MISS
            table.sort(g.names, function(x, y) return (Games.Name(x) or "") < (Games.Name(y) or "") end)
            local who = {}
            for k, n in ipairs(g.names) do who[k] = nameOf(n) end
            b.answer:SetText(g.a and g.a.name or "No answer")
            if g.a then b.answer:SetTextColor(1, 1, 1) else b.answer:SetTextColor(MISS[1], MISS[2], MISS[3]) end
            local bonus = g.a and g.a.doubled and (g.lone and "   |cffffd57aDouble|r" or "   |cffff8669Shared · 0 m|r")
                or g.lone and "   |cffffd57aUnique|r" or ""
            b.who:SetText(table.concat(who, soft(", ")) .. bonus)
            b.pts:SetText(g.m > 0 and ("+" .. commas(g.m) .. " m" .. (#g.names > 1 and " each" or "")) or "0 m")
            b.pts:SetTextColor(c[1], c[2], c[3])
            b.tier:SetText(g.a and TIERS[g.a.tier].name or "")
            b.tier:SetTextColor(c[1], c[2], c[3])
            b.stripe:SetColorTexture(c[1], c[2], c[3], g.a and 1 or 0.5)
            b:SetEdge(c[1], c[2], c[3], g.mine and 1 or 0.4)
            b.tint:SetVertexColor(c[1], c[2], c[3])
            b.tint:SetAlpha(g.mine and 0.10 or 0)
        end
        local fresh = f.shownRound~=party.round or f.shownGame~=party
        f.shownRound, f.shownGame=party.round, party
        local beat = min(.23,1.35 / max(1,#groups))
        local y=0
        for i=1,#groups do
            local b=f.boards[i]
            local h=layBoard(b,W-224-38,false,#groups>7)
            b:SetHeight(h)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT",0,-y)
            y=y+h+5
            b:Show()
            if fresh and Games.Motion() then arrive(b,.04+(#groups-i)*beat) end
        end
        f.reveal:SetContentHeight(y)
        if fresh then
            f.reveal:To(0)
            local top=groups[1]
            if top and top.a then
                local g=party
                C_Timer.After(Games.Motion() and (#groups-1)*beat+.05 or .01,function()
                    if party==g and g.phase=="reveal" and f:IsVisible() then
                        playDepth(top.a.tier, g.round/g.rounds)
                        if top.a.tier==6 or top.a.doubled then Games.Glint(f.boards[1].pts,"gold",50,true) end
                    end
                end)
            end
        end
        loop:Start()
        return
    end
    only(f, "head", "cancel", "finish")
    f.head.text:SetText(party.why or ("FINAL DEPTHS    ·    "..party.rounds.." questions"))
    f.share:SetShown(not party.why and not party.spectator and IsInGuild and IsInGuild() or false)
    f.share:SetLabel(party.posted and "Shared" or "Share to guild")
    f.share:SetEnabled(not party.posted)
    Games.RefreshHeader(win)
    f.cancel:SetLabel("Done")
    f.go:ClearAllPoints()
    f.go:SetPoint("BOTTOM",0,18)
    f.go:SetEnabled(true)
    f.go:SetAlpha(1)
    f.go:SetLabel("Rematch")
    f.go:SetShown(not party.spectator and not party.why and Games.Same(party.host,me()) or false)
    finalResults(f)
end

function KR.Show()
    if not win then build() end
    win:Show()
end

function KR.Toggle()
    if not win then build() win:Show() return end
    win:SetShown(not win:IsShown())
end

-- straight to the party tab (the games menu's "Krillion Party Dive" card)
function KR.Party()
    if not win then build() end
    if not win:IsShown() then win:Show() end
    win.tabs:Select("party")
end

-- the login reminder is the shared one in Games.lua (Games.Remind); the setting is still krillionRemind
function KR.RemindOn() return FojjiCoreDB and FojjiCoreDB.krillionRemind == true end

local function drawTile(t)
    if t.krillArt then return end
    local icon = t:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(MEDIA .. "dive-krill")
    icon:SetSize(33, 33)
    icon:SetPoint("CENTER")
    t.krillArt = true
end

Games.Register({
    key = "krillion", name = "Krillion", category = "daily", order = 20, players = "1",
    desc = "Answer seven Warcraft questions. Rarer answers take you deeper.", cardDesc = "Seven questions. Rarer answers take you deeper.",
    slash = { "krillion", "dive", "trivia" },
    draw = drawTile, cover = "cover-krillion", theme = "krillion",
    open = function(arg)
        if type(arg) == "string" and arg:lower():match("^party") then KR.Party() else KR.Toggle() end
    end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local s = store()
        return { stat = s.stats.bestRate and ("Best " .. percentText(s.stats.bestRate)) or s.stats.best > 0 and ("Deepest " .. commas(s.stats.best)) or nil, badge = s.done and "done" or "new" }
    end,
})
-- the same game's party mode, listed with the party games
Games.Register({
    key = "krillion-party", name = "Krillion Party Dive", category = "party", order = 30, players = "2-10",
    desc = "Pick an answer no one else does for a 50% bonus.",
    slash = { "partydive", "krillionparty" },
    draw = drawTile, cover = "cover-krillion-party", theme = "krillion",
    open = function() KR.Party() end,
    isOpen = function() return win ~= nil and win:IsShown() and win.party:IsShown() end,
    status = function()
        local live = (party and not party.over) or plobby:Active()
        if not live then return nil end
        return { badge = "live", badgeText = party and "Diving" or "In a lobby" }
    end,
})

-- test hooks
function KR._submit(text) submit(text) end
function KR._guess(text) guess(text) end
function KR._state() return current() end
function KR._ui() return { win = win, loop = loop, run = run, party = party } end
function KR._step(dt) if loop and loop:On() then loop:Tick(dt or 0.016) end end
function KR._practice() startPractice() end
function KR._daily() startDaily() end
function KR._party() return party end
function KR._plobby() return plobby end
function KR._pAnswer(t) pAnswer(t) end
