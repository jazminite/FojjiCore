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
local W, H = 520, 560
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
-- how common an answer of each kind is, in plain words (the question list ranks answers; it doesn't count heads)
local SAY = { "Nearly everyone says this.", "Lots of players say this.", "A well-known pick.", "Not many players think of this.",
    "Hardly anyone says this.", "Almost nobody says this." }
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
    if s.day ~= d then s.day, s.answers, s.qStart, s.done, s.sent = d, {}, nil, nil, nil end
    return s
end
local function depth(answers)
    local pts = 0
    for _, a in ipairs(answers or {}) do pts = pts + (a.pts or 0) end
    return pts * 10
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
    FDJ.Comm.Send("KR", ("B~%d~%d"):format(s.day, depth(s.answers)), "GUILD")
end
C_Timer.After(45, function() if FojjiCoreDB then share() end end)
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= "KR" or channel ~= "GUILD" or type(payload) ~= "string" then return end
    if plain(who) == plain(me()) then return end
    local day, m = payload:match("^B~(%d+)~(%d+)$")
    day, m = tonumber(day), tonumber(m)
    if not day or day ~= today() or m > PER_DAY * 1000 then return end
    local board = store().guild
    local k = Games.Slot(board, who)
    if not k then return end
    local was = board[k]
    board[k] = { day = day, m = m, full = Games.Fuller(was and was.full, who) }
    if refreshBoard then refreshBoard() end
end)

---------------------------------------------------------------- shared pieces

local sound = Games.Sound("krillion")
local loop
local GAUGE_W, GAUGE_H = 118, 464

-- The depth gauge: a glass tube that fills from the top as you dive. `marks` are { depth, label, colour }.
local function makeGauge(parent, top, marks)
    local g = CreateFrame("Frame", nil, parent)
    g:SetSize(GAUGE_W, GAUGE_H)
    g.max, g.shown, g.target, g.tubeH = top, 0, 0, GAUGE_H - 64
    local bg = g:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(PLATE[1], PLATE[2], PLATE[3], 0.86)
    g.cap = Kit.Text(g, 11, SOFT, "LEFT")
    g.cap:SetPoint("TOPLEFT", 10, -8)
    g.cap:SetText("DEPTH")
    g.value = Kit.Text(g, "large", C.white, "LEFT")
    g.value:SetPoint("TOPLEFT", 10, -22)
    local tube = CreateFrame("Frame", nil, g)
    tube:SetPoint("TOPLEFT", 22, -50)
    tube:SetSize(14, g.tubeH)
    local rim = g:CreateTexture(nil, "BORDER")
    rim:SetPoint("TOPLEFT", tube, -1, 1)
    rim:SetPoint("BOTTOMRIGHT", tube, 1, -1)
    rim:SetColorTexture(0.30, 0.52, 0.62, 0.9)
    local glass = tube:CreateTexture(nil, "BACKGROUND")
    glass:SetAllPoints()
    glass:SetColorTexture(0.02, 0.05, 0.08, 1)
    g.water = tube:CreateTexture(nil, "ARTWORK")
    g.water:SetTexture(MEDIA .. "kr-water")
    g.water:SetPoint("TOPLEFT")
    g.water:SetPoint("TOPRIGHT")
    g.line = tube:CreateTexture(nil, "OVERLAY")
    g.line:SetColorTexture(1, 1, 1, 1)
    g.line:SetSize(20, 2)
    g.marker = g:CreateTexture(nil, "OVERLAY")
    g.marker:SetTexture(MEDIA .. "kr-marker")
    g.marker:SetTexCoord(1, 0, 0, 1) -- drawn pointing left; here it points at the tube from the left
    g.marker:SetSize(12, 12)
    g.marks = {}
    for i, m in ipairs(marks) do
        local y = -g.tubeH * m[1] / top
        local tick = g:CreateTexture(nil, "ARTWORK")
        tick:SetColorTexture(1, 1, 1, 0.55)
        tick:SetSize(6, 1)
        tick:SetPoint("LEFT", tube, "TOPRIGHT", 2, y)
        local label = Kit.Text(g, 11, SOFT, "LEFT")
        label:SetPoint("LEFT", tube, "TOPRIGHT", 11, y)
        label:SetWidth(GAUGE_W - 22 - 14 - 13)
        label:SetWordWrap(true)
        label:SetText(m[2])
        g.marks[i] = { depth = m[1], label = label, color = m[3] or C.white, lit = false }
    end
    g.tube = tube
    function g:Paint()
        local frac = max(0, min(1, self.shown / self.max))
        local h = self.tubeH * frac
        self.water:SetHeight(max(1, h))
        self.water:SetTexCoord(0, 1, 0, max(0.004, frac))
        self.water:SetAlpha(frac > 0 and 1 or 0)
        self.line:ClearAllPoints()
        self.line:SetPoint("CENTER", self.tube, "TOP", 0, -h)
        self.marker:ClearAllPoints()
        self.marker:SetPoint("RIGHT", self.tube, "TOPLEFT", -4, -h)
        local shownM = floor(self.shown / 10 + 0.5) * 10
        if self.text ~= shownM then
            self.text = shownM
            self.value:SetText(commas(shownM) .. " m")
        end
        for i = 1, #self.marks do
            local m = self.marks[i]
            local lit = self.shown >= m.depth - 0.5
            if m.lit ~= lit then
                m.lit = lit
                local c = lit and m.color or SOFT
                m.label:SetTextColor(c[1], c[2], c[3])
            end
        end
    end
    -- gauge:Set(depth) glides there; gauge:Set(depth, true) jumps
    function g:Set(depth, now)
        self.target = min(self.max, max(0, depth or 0))
        if now or not self:IsVisible() then
            self.shown = self.target
            self:Paint()
        elseif self.shown ~= self.target and loop then
            loop:Start()
        end
    end
    function g:Step(dt)
        if self.shown == self.target then return false end
        local d = self.target - self.shown
        if math.abs(d) < 2 then
            self.shown = self.target
        else
            self.shown = self.shown + d * min(1, dt * 5)
        end
        self:Paint()
        return self.shown ~= self.target
    end
    g:EnableMouse(true)
    g:SetScript("OnEnter", function(self) if self.tip then Kit.Tip(self, "Depth gauge", self.tip) end end)
    g:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    g:Paint()
    return g
end

-- The answer clock: a thin bar that grows thicker, turns red and throbs in the last five seconds.
local function makeTimer(parent, width)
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
            if low then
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
local function mostSay(p) return "Most say " .. table.concat(pick(p, 2), ", ") end

local function plateFor(plate, a, m, sub)
    if a and a.tier then
        local t = TIERS[a.tier]
        plate:Say(t.read, t.name, "+" .. commas(m or t.pts * 10) .. " m", sub or SAY[a.tier])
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
    -- keep today's questions fixed once picked, even if the question list grows
    if s.list and not s.listDay and (#(s.answers or {}) > 0 or s.done) then s.listDay = s.day end
    if not s.list or #s.list ~= PER_DAY or s.listDay ~= s.day then s.list, s.listDay = dayPrompts(s.day), s.day end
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
            pip:Show()
            if a then
                local c = a.tier and TIERS[a.tier].read or MISS
                pip:SetColorTexture(c[1], c[2], c[3], 1)
            elseif i == #r.answers + 1 then
                pip:SetColorTexture(1, 1, 1, 0.9)
            else
                pip:SetColorTexture(1, 1, 1, 0.22)
            end
        end
    end
end

local function submit(text, why)
    local f = win.play
    if f.waiting then return end
    f.waiting = true
    f.box:ClearFocus()
    f.timer:Rest()
    local was = current()
    local p = load()[was.list[#was.answers + 1]]
    local a = record(text or "")
    local r = current()
    local practice = r.practice and r or nil
    if a.tier then
        plateFor(f.plate, a, nil, a.name .. "  ·  " .. SAY[a.tier])
        sound.Play("sf-note" .. min(20, a.tier * 3))
    else
        f.plate:Say(MISS, why or (a.text and "Not on our list" or "Out of time"), "0 m", p and mostSay(p) or "Nothing gained on this one.")
        sound.Play("jewel-bad")
    end
    paintPips(f, r)
    f.gauge:Set(depth(r.answers))
    C_Timer.After(PAUSE, function()
        f.waiting = nil
        -- only carry on if they are still looking at the dive
        if not (win and win:IsShown()) or win.tabs.current ~= "dive" then return end
        local now = current()
        if practice and now ~= practice then return end -- that practice dive was ended meanwhile
        if now.done then showSummary() else showPlay() end
    end)
end

-- A wrong guess doesn't end the question: say so and let them keep trying
-- until they get one or the clock runs out.
local function idlePlate(f)
    f.plate:Say(SOFT, "Any answer that fits will do", "", "The rarer your answer, the deeper you dive.", true)
end
local function guess(text)
    local f = win.play
    if f.waiting or not text:match("%S") then return end
    local r = current()
    local p = load()[r.list[#r.answers + 1]]
    if p and judge(p, text) then submit(text) return end
    f.lastWrong = text
    f.box:SetText("")
    f.box:SetFocus()
    f.plate:Say(MISS, "Not on our list", "", "Have another go.")
    sound.Play("jewel-bad")
    local stamp = (f.wrongAt or 0) + 1
    f.wrongAt = stamp
    C_Timer.After(1.5, function() if f.wrongAt == stamp and not f.waiting then idlePlate(f) end end)
end

function showPlay()
    local r = current()
    local i = #r.answers + 1
    local p = load()[r.list[i]]
    if not r.qStart then r.qStart = time() end
    local f = win.play
    win.home:Hide()
    win.summary:Hide()
    f:Show()
    f.head.text:SetText(("%s   ·   question %d of %d"):format(r.practice and "Practice dive" or ("Dive #" .. Games.Number(store().day, EPOCH)), i, #r.list))
    f.prompt:SetText(p.q)
    idlePlate(f)
    f.box:SetText("")
    f.box:SetFocus()
    f.waiting = nil
    f.lastWrong = nil
    f.wrongAt = (f.wrongAt or 0) + 1
    f.t0 = GetTime() - (time() - r.qStart)
    f.run, f.secsShown, f.warned = r, nil, nil
    f.timer.low = nil
    f.timer:Set(1, false)
    paintPips(f, r)
    f.gauge:Set(depth(r.answers), not f.gauge:IsVisible() or f.gauge.fresh ~= r)
    f.gauge.fresh = r
    loop:Start()
end

-- what goes to guild chat, and what the summary shows you will be sent
local function shareLine(r, day)
    local counts = {}
    for _, a in ipairs(r.answers) do if a.tier and a.tier >= 4 then counts[a.tier] = (counts[a.tier] or 0) + 1 end end
    local bits = {}
    for t = #TIERS, 4, -1 do if counts[t] then bits[#bits + 1] = TIERS[t].name .. " x" .. counts[t] end end
    return ("Krillion dive #%d: %s m deep"):format(Games.Number(day, EPOCH), commas(depth(r.answers))) .. (#bits > 0 and (" (" .. table.concat(bits, ", ") .. ")") or "")
end
KR.ShareLine = function() local s = store() return shareLine(s, s.day) end

function showSummary()
    local r = current()
    local f = win.summary
    win.home:Hide()
    win.play:Hide()
    f:Show()
    local total = depth(r.answers)
    f.title:SetText((r.practice and "PRACTICE DIVE" or ("DIVE #" .. Games.Number(store().day, EPOCH))) .. "   ·   " .. #r.list .. " QUESTIONS")
    f.big:SetText(commas(total) .. " m")
    local top = 0
    for _, a in ipairs(r.answers) do if a.tier and a.tier > top then top = a.tier end end
    local sc = top > 0 and TIERS[top].read or SOFT
    f.stripe:SetColorTexture(sc[1], sc[2], sc[3], 1)
    local st = store().stats
    if r.practice then
        f.best:SetText(soft("Practice dive"))
        f.next:SetText("")
    else
        f.best:SetText(soft("Deepest ") .. commas(st.best) .. " m" .. soft(("   ·   %d dive%s"):format(st.played, st.played == 1 and "" or "s")))
        f.next:SetText("Next dive in " .. nextIn())
    end
    f.practice = r.practice and true or false
    -- the depth strip: one coloured piece per answer, out of a perfect 7,000 m
    local width = W - 62
    local x = 0
    for i = 1, PER_DAY do
        local seg = f.segs[i]
        local a = r.answers[i]
        if a and a.tier then
            local w = max(1, width * (a.pts / (100 * PER_DAY)))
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
    local rowW = W - 32
    local y = -98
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
            -- what you typed and what most say, when both go on one line; otherwise just what you typed
            row.a:SetText(soft((a.text or "no answer") .. "   ·   most say ") .. (pick(p, 1)[1] or ""))
            if a.text and (row.a:GetStringHeight() or 0) > 22 then row.a:SetText(soft(a.text)) end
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
    -- stacked with a small gap, closed up if long answers have made the rows tall
    local used = 0
    for i = 1, #r.list do used = used + f.rows[i].h end
    local gap = used + #r.list * 4 > (H - 74) - 98 - 46 and 1 or 4
    for i = 1, #r.list do
        local row = f.rows[i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 16, y)
        row:SetPoint("TOPRIGHT", -16, y)
        y = y - row.h - gap
    end
    for i = #r.list + 1, #f.rows do f.rows[i]:Hide() end
    local canShare = (not r.practice and IsInGuild and IsInGuild()) and true or false
    f.line.text:SetText(r.practice and soft("Practice dives don't count towards today.") or shareLine(r, store().day))
    -- the line for guild chat sits under the rows, and steps aside if they need its room
    f.line:ClearAllPoints()
    f.line:SetPoint("TOPLEFT", 16, y)
    f.line:SetPoint("TOPRIGHT", -16, y)
    f.line:SetShown(y - 26 >= -(H - 74) + 46)
    f.share:SetShown(canShare)
end

function showHome()
    local s = store()
    if not (run and run.practice) and s.done then showSummary() return end
    local f = win.home
    win.play:Hide()
    win.summary:Hide()
    f:Show()
    f.title:SetText("Daily Dive #" .. Games.Number(s.day, EPOCH))
    f.go:SetLabel(#(s.answers or {}) > 0 and "Continue dive" or "Start dive")
    local st = s.stats
    f.stats.text:SetText(st.played > 0 and (soft("Deepest dive ") .. commas(st.best) .. " m" .. soft(("    ·    %d dive%s so far"):format(st.played, st.played == 1 and "" or "s")))
        or soft("Your first dive is waiting."))
end

local function startDaily()
    run = nil
    local s = current()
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
    for _, i in ipairs(dayPrompts(s.day)) do daily[i] = true end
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

local function startPractice()
    run = { practice = true, list = drawQuestions(PER_DAY), answers = {} }
    showPlay()
end

---------------------------------------------------------------- party dive

-- Party dive: the group answers the same questions at the same time. No daily
-- limit and nothing here touches your daily dive or its stats. The host picks the
-- questions and keeps time; everyone shares their own answers, so every screen
-- scores the round the same way. Answers nobody else gave are worth half again.
local P_ROUNDS, P_ROUND, P_GRACE, P_REVEAL = 5, 20, 1.5, 5
-- how many questions a version from before the list grew has; a player who doesn't say how many
-- they have ("N~sid~count", sent to the host as the dive starts) is taken to have this many
local P_LEGACY = 112
local party -- { players, round, idx, t0, answers = { [round] = { [key] = { tier, name, text } } }, phase }
local paintParty

local function pScore(round, k)
    local a = party.answers[round] and party.answers[round][k]
    if not a or not a.tier then return 0, false, 0 end
    local same = 0
    for other, b in pairs(party.answers[round]) do
        if other ~= k and b.tier and b.name == a.name then same = same + 1 end
    end
    local m = TIERS[a.tier].pts * 10
    if same == 0 and #party.players > 1 then return floor(m * 1.5), true, 0 end
    return m, false, same
end
local function pTotal(k)
    local t = 0
    for r = 1, party.round do t = t + (pScore(r, k)) end
    return t
end

local plobby
-- only questions every diver's version has
local function pickQuestions()
    local limit = #load()
    local mine = Games.Key(me())
    for _, n in ipairs(party.players) do
        local k = Games.Key(n)
        if k ~= mine then limit = min(limit, party.sizes[k] or P_LEGACY) end
    end
    return drawQuestions(P_ROUNDS, max(P_ROUNDS, limit))
end

local function pHostNext()
    if not (party and plobby:IsHost()) or party.over then return end
    if not party.list then party.list = pickQuestions() end
    if party.round >= P_ROUNDS then
        plobby:Send("E")
        KR._pEnd()
        return
    end
    local r = party.round + 1
    plobby:Send("Q", r, party.list[r])
    KR._pQuestion(r, party.list[r])
end
local function pHostWrap(r)
    if not (party and plobby:IsHost()) or party.over or party.round ~= r or party.phase ~= "ask" then return end
    local g = party
    plobby:Send("W", r)
    KR._pWrap(r)
    -- a little longer to read when there are many different answers
    local kinds, seen = 0, {}
    for _, a in pairs(g.answers[r] or {}) do
        if a.name and not seen[a.name] then seen[a.name], kinds = true, kinds + 1 end
    end
    C_Timer.After(P_REVEAL + min(3, max(0, kinds - 3) * 0.6), function() if party == g then pHostNext() end end)
end

-- someone who isn't the host hears nothing for too long: the host is gone
local function pWatch(g)
    g.heard = GetTime()
    local wait = P_ROUND + P_REVEAL + 15
    C_Timer.After(wait + 1, function()
        if party ~= g or g.over or plobby:IsHost() then return end
        if GetTime() - (g.heard or 0) < wait then return end
        g.over, g.phase, g.why = true, "end", "Lost contact with the host."
        plobby:Leave(true)
        Games.Notify("krillion-party")
        if paintParty then paintParty() end
    end)
end

function KR._pQuestion(r, idx)
    if not party or party.over then return end
    r, idx = tonumber(r), tonumber(idx)
    -- a round number from another player is never trusted past the real count
    if not r or not idx or r < 1 or r > P_ROUNDS or idx < 1 then return end
    local g = party
    g.round, g.idx, g.phase, g.t0 = r, idx, "ask", GetTime()
    g.answers[r] = g.answers[r] or {}
    g.mine, g.allAt, g.timeUp, g.warned = nil, nil, nil, nil
    local asked = load()[idx]
    if asked and FojjiCoreDB then markUsed(asked.q) end
    if plobby:IsHost() then
        C_Timer.After(P_ROUND + P_GRACE, function() if party == g then pHostWrap(r) end end)
    else
        pWatch(g)
    end
    paintParty()
end
function KR._pWrap(r)
    if not party or party.over or tonumber(r) ~= party.round then return end
    party.phase = "reveal"
    if not plobby:IsHost() then pWatch(party) end
    paintParty()
end
function KR._pEnd()
    if not party or party.over then return end
    party.phase, party.over = "end", true
    plobby:Leave(true)
    Games.Notify("krillion-party")
    paintParty()
    if win and win:IsVisible() then sound.Play("sf-win") end
end

-- everyone has answered: a 3-2-1 and then the reveal, instead of waiting out the clock
local function pCheckAll()
    if not party or party.phase ~= "ask" or party.allAt then return end
    local got = party.answers[party.round] or {}
    for _, n in ipairs(party.players) do if not got[Games.Key(n)] then return end end
    party.allAt = GetTime()
    local g, r = party, party.round
    if plobby:IsHost() then C_Timer.After(3, function() if party == g then pHostWrap(r) end end) end
    if loop and win and win:IsVisible() then loop:Start() end
end

function KR._pShare()
    if not (party and IsInGuild and IsInGuild()) then return end
    local list = {}
    for _, n in ipairs(party.players) do list[#list + 1] = { n = Games.Name(n) or "?", m = pTotal(Games.Key(n)) } end
    table.sort(list, function(a, b) if a.m ~= b.m then return a.m > b.m end return a.n < b.n end)
    local line = "Krillion party dive:"
    for i, e in ipairs(list) do
        local bit = (" %d. %s %s m"):format(i, e.n, commas(e.m))
        if #line + #bit > 250 then break end
        line = line .. bit
    end
    FDJ.Say(line, "GUILD")
end

local function pAnswer(text)
    if not party or party.phase ~= "ask" or party.mine then return end
    if not text:match("%S") then return end
    local p = load()[party.idx]
    if not p then return end
    local a = judge(p, text)
    local f = win.party
    if not a then
        f.note:SetEdge(MISS[1], MISS[2], MISS[3], 0.9)
        f.result:SetText("|cff" .. hexOf(MISS) .. "Not on our list - try again|r")
        f.box:SetText("")
        f.box:SetFocus()
        sound.Play("jewel-bad")
        return
    end
    party.mine = a
    local k = Games.Key(me())
    party.answers[party.round][k] = { tier = a.tier, name = a.name, text = text }
    plobby:Send("A", party.round, a.tier, (a.name:gsub("~", "")))
    f.box:ClearFocus()
    sound.Play("sf-note" .. min(20, a.tier * 3))
    pCheckAll()
    paintParty()
end

local function pStart(L)
    party = { players = {}, round = 0, answers = {}, phase = "wait", sizes = {} }
    local g = party
    for _, n in ipairs(L:Players()) do g.players[#g.players + 1] = n end
    Games.Notify("krillion-party")
    if not L:IsHost() then L:Send("N", #load()) end
    if not win then return end
    win:Show()
    win.tabs:Select("party")
    if L:IsHost() then
        -- a moment for everyone to say how many questions they have
        C_Timer.After(1.5, function() if party == g then pHostNext() end end)
    else
        pWatch(g)
    end
    paintParty()
end

plobby = Games.Party.Make("KP", "Krillion Party Dive", {
    onLobby = function() if paintParty then paintParty() end end,
    onJoined = function()
        KR.Show()
        win.tabs:Select("party")
    end,
    onStart = function(L) if not win then KR.Show() end pStart(L) end,
    onClosed = function(_, why)
        if party and not party.over then party.over, party.phase, party.why = true, "end", why end
        Games.Notify("krillion-party")
        if paintParty then paintParty() end
    end,
    onMessage = function(L, sub, rest, from)
        if not party then return end
        if sub == "Q" and Games.Same(from, L.host) then
            local r, idx = rest:match("^(%d+)~(%d+)$")
            KR._pQuestion(r, idx)
        elseif sub == "W" and Games.Same(from, L.host) then
            KR._pWrap(rest:match("^(%d+)$"))
        elseif sub == "E" and Games.Same(from, L.host) then
            KR._pEnd()
        elseif sub == "N" then
            local k, count = Games.Key(from), tonumber(rest:match("^(%d+)$"))
            if k and count and L:IsHost() then party.sizes[k] = count end
        elseif sub == "A" then
            local r, tier, name = rest:match("^(%d+)~(%d)~(.+)$")
            r, tier = tonumber(r), tonumber(tier)
            if not r or not tier or tier < 1 or tier > #TIERS or r < 1 or r > P_ROUNDS then return end
            local k = Games.Key(from)
            if not k then return end
            party.answers[r] = party.answers[r] or {}
            party.answers[r][k] = { tier = tier, name = name:sub(1, 60) }
            if r == party.round then pCheckAll() end
            if paintParty then paintParty() end
        end
    end,
})

---------------------------------------------------------------- the clock

-- One loop for the whole window. It runs while a clock is counting or a gauge is gliding, and
-- puts itself to sleep the moment nothing is moving.
local function step(dt, self)
    local busy = false
    local f = win.play
    if f:IsShown() then
        local r = f.run
        if r and not f.waiting and not r.done then
            if not r.qStart then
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
                sound.Play("chess-lowtime")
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
            pp.timer:Set(left / P_ROUND, left <= 5 and left > 0)
            if left <= 5 and left > 0 and not party.warned and not party.mine then
                party.warned = true
                sound.Play("chess-lowtime")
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
            if left <= 0 and not party.mine and not party.timeUp then
                -- whatever is in the box when the clock stops is their answer
                local typed = pp.box:GetText() or ""
                if typed:match("%S") then pAnswer(typed) end
                if not party.mine then
                    party.timeUp = true
                    pp.box:ClearFocus()
                    pp.note:SetEdge(MISS[1], MISS[2], MISS[3], 0.9)
                    pp.result:SetText("|cff" .. hexOf(MISS) .. "Time's up|r")
                end
            end
            -- keep going until the host wraps the round up
            if left > -(P_GRACE + 1) then busy = true end
        end
        if pp.gauge:IsShown() and pp.gauge:Step(dt) then busy = true end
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
    r.rank:SetWidth(24)
    r.name = Kit.Text(r, "small", C.white, "LEFT")
    r.name:SetPoint("LEFT", 38, 0)
    r.name:SetWidth(260)
    r.name:SetWordWrap(false)
    r.m = Kit.Text(r, "small", C.white, "RIGHT")
    r.m:SetPoint("RIGHT", -8, 0)
    p.rows[i] = r
    return r
end

local function nameOf(n) return "|cff" .. Games.ClassHex(Games.Name(n), true) .. (Games.Name(n) or "?") .. "|r" end
local function classRGB(n)
    local hex = Games.ClassHex(Games.Name(n), true)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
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
    for k, e in pairs(s.guild) do
        if e.day == s.day and k ~= myKey and Games.InRoster(roster, k) then list[#list + 1] = { name = e.full or k, m = e.m } end
    end
    table.sort(list, function(a, b) if a.m ~= b.m then return a.m > b.m end return a.name < b.name end)
    for i, e in ipairs(list) do
        local r = boardRow(p, i)
        r.bg:SetColorTexture(1, 1, 1, e.me and 0.07 or (i % 2 == 0 and 0.025 or 0))
        r.rank:SetText(tostring(i))
        r.name:SetText(nameOf(e.name))
        r.m:SetText(commas(e.m) .. " m")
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

local function build()
    local f = Kit.Window("FojjiCoreKrillion", "Krillion", W, H)
    f:SetFrameStrata("DIALOG")
    win = f
    Games.Dress(f, "krillion")
    sound.frame = f
    -- A practice dive can be ended (it never counts anyway) and a party dive can be left, the same
    -- way as its Leave button. Today's dive can't: it is one go a day against the clock.
    local function onTab(k) return f.tabs ~= nil and f.tabs.current == k end
    local tools = Games.HeaderTools(f, { sound = "krillion", endGame = {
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
        "The fewer people pick it, the deeper you dive.",
        "Wrong guesses are free. Keep trying.",
    } })
    f.sub = Kit.Text(f.head, "small", SOFT, "RIGHT")
    f.sub:SetPoint("RIGHT", tools.list[#tools.list], "LEFT", -8, 0)
    f.sub:SetText("Daily Warcraft trivia")
    loop = Games.Loop(f, step)

    -- home
    local home = panel(f)
    f.home = home
    local info = darkCard(home)
    info:SetPoint("TOP", 0, -26)
    info:SetSize(W - 64, 236)
    home.title = Kit.Text(info, 22, C.white, "CENTER")
    home.title:SetPoint("TOP", 0, -16)
    local intro = Kit.Text(info, "normal", C.text, "CENTER")
    intro:SetPoint("TOP", home.title, "BOTTOM", 0, -12)
    intro:SetWidth(W - 110)
    intro:SetWordWrap(true)
    intro:SetText("Seven Warcraft questions, " .. ROUND .. " seconds each. Rare answers dive deeper. One dive a day.")
    -- the six kinds of answer, shallowest to deepest
    local lx, ly = 0, 0
    local legend = CreateFrame("Frame", nil, info)
    legend:SetPoint("BOTTOM", 0, 14)
    legend:SetSize(W - 100, 84)
    local lw = (W - 100 - 8) / 2
    for t = 1, #TIERS do
        local c = TIERS[t].read
        local chip = Games.Chip(legend, lw, 24)
        chip:SetPoint("TOPLEFT", lx, ly)
        chip:SetEdge(c[1], c[2], c[3], 0.7)
        chip.text:SetText(tierText(t) .. soft("   " .. commas(TIERS[t].pts * 10) .. " m"))
        if t % 2 == 1 then lx = lw + 8 else lx, ly = 0, ly - 30 end
    end
    home.go = Kit.Button(home, "Start dive", 180, 34, function() startDaily() end, "primary")
    home.go:SetPoint("TOP", info, "BOTTOM", 0, -22)
    Kit.Showy(home.go)
    local practice = Kit.Button(home, "Practice", 180, 28, function() startPractice() end)
    practice:SetPoint("TOP", home.go, "BOTTOM", 0, -10)
    practice.tip = "Practice"
    practice.tipBody = "Random questions, just for fun."
    home.stats = strip(home, 0, 26, "CENTER")
    home.stats:ClearAllPoints()
    home.stats:SetPoint("BOTTOMLEFT", 32, 18)
    home.stats:SetPoint("BOTTOMRIGHT", -32, 18)
    Kit.SetFont(home.stats.text, "small")

    -- play
    local play = panel(f)
    f.play = play
    local marks = {}
    for t = 1, #TIERS do marks[t] = { TIERS[t].pts * 10 * PER_DAY, TIERS[t].name, TIERS[t].read } end
    play.gauge = makeGauge(play, 1000 * PER_DAY, marks)
    play.gauge:SetPoint("TOPLEFT", 12, -10)
    play.gauge.tip = { "How deep you've gone today." }
    local body = CreateFrame("Frame", nil, play)
    body:SetPoint("TOPLEFT", BODY_X, 0)
    body:SetPoint("BOTTOMRIGHT")
    local bw = BODY_W - 28
    play.head = Games.Chip(body, bw, 26)
    play.head:SetPoint("TOPLEFT", 12, -10)
    play.head.text:ClearAllPoints()
    play.head.text:SetPoint("LEFT", 12, 0)
    play.head.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    play.secs = Kit.Text(play.head, "normal", C.white, "RIGHT")
    play.secs:SetPoint("RIGHT", -12, 0)
    local qcard = darkCard(body)
    qcard:SetPoint("TOPLEFT", 12, -44)
    qcard:SetSize(bw, 128)
    play.prompt = Kit.Text(qcard, 20, C.white, "CENTER")
    play.prompt:SetPoint("CENTER", 0, 8)
    play.prompt:SetWidth(bw - 32)
    play.prompt:SetWordWrap(true)
    play.pips = {}
    for i = 1, PER_DAY do
        local pip = qcard:CreateTexture(nil, "ARTWORK")
        pip:SetSize(18, 4)
        pip:SetPoint("BOTTOM", (i - (PER_DAY + 1) / 2) * 22, 10)
        play.pips[i] = pip
    end
    play.timer = makeTimer(body, bw)
    play.timer:SetPoint("TOPLEFT", 12, -178)
    play.box = Kit.Input(body, bw - 100, 32, "Type your answer and press Enter")
    play.box:SetPoint("TOPLEFT", 12, -198)
    play.box:SetMaxLetters(60)
    play.box:SetScript("OnEnterPressed", function(self) guess(self:GetText() or "") end)
    play.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local go = Kit.Button(body, "Answer", 92, 32, function() guess(play.box:GetText() or "") end, "primary")
    Kit.Showy(go)
    go:SetPoint("LEFT", play.box, "RIGHT", 8, 0)
    play.plate = makePlate(body, bw)
    play.plate:SetPoint("TOPLEFT", 12, -242)
    local skip = Kit.Button(body, "Skip this question", 150, 26, function() submit("", "Skipped") end)
    skip:SetPoint("BOTTOM", 0, 20)
    skip.tip = "Skip"
    skip.tipBody = "Move on. No depth for this one."
    play.skip = skip

    -- summary
    local sum = panel(f)
    f.summary = sum
    local card = CreateFrame("Frame", nil, sum)
    card:SetPoint("TOPLEFT", 16, -10)
    card:SetPoint("TOPRIGHT", -16, -10)
    card:SetHeight(80)
    Games.Panel(card, "dark")
    sum.stripe = card:CreateTexture(nil, "ARTWORK")
    sum.stripe:SetPoint("TOPLEFT", 1, -1)
    sum.stripe:SetPoint("BOTTOMLEFT", 1, 1)
    sum.stripe:SetWidth(4)
    sum.title = Kit.Text(card, 11, SOFT, "LEFT")
    sum.title:SetPoint("TOPLEFT", 16, -10)
    sum.big = Kit.Text(card, 28, C.white, "LEFT")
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
    sum.rows = {}
    for i = 1, PER_DAY do
        local row = Games.Chip(sum, 100, 36)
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
        row.q = Kit.Text(row, 11, SOFT, "LEFT")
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
            Kit.Tip(self, self.prompt.q, { "Most say: " .. table.concat(pick(self.prompt, 3), ", "),
                #d > 0 and ("Deeper answers: " .. table.concat(d, ", ")) or "You found one of the deepest answers." })
        end)
        row:SetScript("OnLeave", function(self)
            self.hl:SetColorTexture(1, 1, 1, 0)
            if GameTooltip then GameTooltip:Hide() end
        end)
        sum.rows[i] = row
    end
    -- the line that goes to guild chat
    sum.line = strip(sum, -98 - PER_DAY * 40 - 4, 26)
    sum.share = Kit.Button(sum, "Share to guild", 130, 26, function()
        local s = store()
        if IsInGuild and IsInGuild() then FDJ.Say(shareLine(s, s.day), "GUILD") end
    end, "primary")
    sum.share:SetPoint("BOTTOMRIGHT", -16, 14)
    sum.share.tip = "Share to guild"
    sum.share.tipBody = "Posts the line above in guild chat."
    sum.again = Kit.Button(sum, "Practice", 90, 26, function() startPractice() end)
    sum.again:SetPoint("BOTTOMLEFT", 16, 14)
    sum.again.tip = "Practice"
    sum.again.tipBody = "Random questions, just for fun."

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

    -- party dive
    local pp = panel(f)
    f.party = pp
    pp.gauge = makeGauge(pp, 1500 * P_ROUNDS, { { 1500, "1,500 m" }, { 3000, "3,000 m" }, { 4500, "4,500 m" }, { 6000, "6,000 m" }, { 7500, "7,500 m" } })
    pp.gauge:SetPoint("TOPLEFT", 12, -10)
    pp.gauge.tip = { "How deep you've gone this dive." }
    pp.gauge:Hide()
    local pb = CreateFrame("Frame", nil, pp)
    pb:SetPoint("TOPLEFT", 0, 0)
    pb:SetPoint("BOTTOMRIGHT")
    pp.body = pb
    pp.head = strip(pb, -10, 26)
    pp.head.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
    -- title card: the invite screen, the lobby and the final standings
    pp.card = darkCard(pb)
    pp.card:SetPoint("TOPLEFT", 16, -44)
    pp.card:SetPoint("TOPRIGHT", -16, -44)
    pp.card:SetHeight(64)
    pp.title = Kit.Text(pp.card, 20, C.white, "CENTER")
    pp.title:SetPoint("TOPLEFT", 12, -14)
    pp.title:SetPoint("TOPRIGHT", -12, -14)
    pp.title:SetWordWrap(true)
    pp.intro = Kit.Text(pp.card, "normal", C.text, "CENTER")
    pp.intro:SetPoint("TOPLEFT", 20, -50)
    pp.intro:SetPoint("TOPRIGHT", -20, -50)
    pp.intro:SetWordWrap(true)
    pp.intro:SetText("Five questions with your group, 20 seconds each. Rare answers go deeper, and an answer nobody else gave goes deeper still.")
    -- question card
    pp.qcard = darkCard(pb)
    pp.qcard:SetPoint("TOPLEFT", 16, -44)
    pp.qcard:SetPoint("TOPRIGHT", -16, -44)
    pp.qcard:SetHeight(84)
    pp.prompt = Kit.Text(pp.qcard, 18, C.white, "CENTER")
    pp.prompt:SetPoint("LEFT", 14, 0)
    pp.prompt:SetPoint("RIGHT", -14, 0)
    pp.prompt:SetWordWrap(true)
    pp.timer = makeTimer(pb, BODY_W - 32)
    pp.timer:SetPoint("TOPLEFT", 16, -134)
    pp.box = Kit.Input(pb, BODY_W - 32 - 100, 32, "Type your answer and press Enter")
    pp.box:SetPoint("TOPLEFT", 16, -154)
    pp.box:SetMaxLetters(60)
    pp.box:SetScript("OnEnterPressed", function(self) pAnswer(self:GetText() or "") end)
    pp.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    pp.answer = Kit.Button(pb, "Answer", 92, 32, function() pAnswer(pp.box:GetText() or "") end, "primary")
    pp.answer:SetPoint("LEFT", pp.box, "RIGHT", 8, 0)
    Kit.Showy(pp.answer)
    pp.note = Games.Chip(pb, BODY_W - 32, 40)
    pp.note:SetPoint("TOPLEFT", 16, -194)
    pp.result = pp.note.text
    Kit.SetFont(pp.result, "small")
    pp.result:SetWidth(BODY_W - 32 - 20)
    pp.result:SetWordWrap(true)
    -- one board an answer, once the round is turned over (made as they are needed)
    pp.boards = {}
    -- the big 3-2-1 once everyone has answered
    pp.count = Kit.Text(pp.qcard, 30, ACCENT, "CENTER")
    pp.count:SetPoint("RIGHT", pp.qcard, "RIGHT", -14, 0)
    pp.count:SetDrawLayer("OVERLAY", 7)
    pp.count:Hide()
    -- who has locked an answer in: one pill per diver, two to a row, wide enough for a whole name
    pp.pills = {}
    local pw = (BODY_W - 32 - 6) / 2
    for i = 1, 10 do
        local c = Games.Chip(pb, pw, 24)
        local col, row = (i - 1) % 2, floor((i - 1) / 2)
        c:SetPoint("TOPLEFT", 16 + col * (pw + 6), -244 - row * 28)
        c.text:Hide()
        c.name = Kit.Text(c, 11, C.white, "LEFT")
        c.name:SetPoint("LEFT", 8, 0)
        c.name:SetPoint("RIGHT", -24, 0)
        c.name:SetWordWrap(false)
        c.state = Kit.Text(c, 11, SOFT, "RIGHT")
        c.state:SetPoint("RIGHT", -7, 0)
        c.icon = c:CreateTexture(nil, "ARTWORK")
        c.icon:SetTexture(UI .. "icon-check")
        c.icon:SetSize(13, 13)
        c.icon:SetPoint("RIGHT", -7, 0)
        c:EnableMouse(true)
        c:SetScript("OnEnter", function(self) if self.tipText then Kit.Tip(self, self.tipText) end end)
        c:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        c:Hide()
        pp.pills[i] = c
    end
    pp.rows = {}
    for i = 1, 10 do
        local row = Games.Chip(pb, 100, 24)
        row.text:Hide()
        row.stripe = row:CreateTexture(nil, "ARTWORK")
        row.stripe:SetPoint("TOPLEFT", 1, -1)
        row.stripe:SetPoint("BOTTOMLEFT", 1, 1)
        row.stripe:SetWidth(3)
        row.right = Kit.Text(row, "small", C.white, "RIGHT")
        row.right:SetPoint("RIGHT", -10, 0)
        row.right:SetWidth(68)
        row.mid = Kit.Text(row, "small", C.text, "RIGHT")
        row.mid:SetPoint("RIGHT", row.right, "LEFT", -8, 0)
        row.mid:SetWidth(60)
        row.name = Kit.Text(row, "small", C.white, "LEFT")
        row.name:SetPoint("LEFT", 12, 0)
        row.name:SetPoint("RIGHT", row.mid, "LEFT", -8, 0)
        row:Hide()
        pp.rows[i] = row
    end
    pp.go = Kit.Button(pb, "Start party dive", 190, 32, function()
        -- in the lobby this button starts the dive; anywhere else it opens a new lobby
        if plobby:Active() and not plobby.started then
            if plobby:IsHost() then plobby:Start() end
            return
        end
        if plobby:Host(true) then
            party = nil
            Games.Notify("krillion-party")
            paintParty()
        end
    end, "primary")
    pp.go:SetPoint("BOTTOM", 0, 58)
    pp.inviteRow = Games.InviteRow(pb, plobby, W - 100)
    pp.inviteRow:SetPoint("TOPLEFT", 16, -110)
    pp.inviteRow:Hide()
    Kit.Showy(pp.go)
    local function leaveParty()
        plobby:Leave()
        party = nil
        Games.Notify("krillion-party")
        paintParty()
    end
    pp.cancel = Kit.Button(pb, "Cancel", 100, 26, leaveParty)
    f.leaveParty = leaveParty
    pp.cancel:SetPoint("BOTTOM", 0, 20)
    pp.share = Kit.Button(pb, "Share to guild", 130, 26, function() KR._pShare() end, "primary")
    pp.share:SetPoint("BOTTOMRIGHT", -16, 20)

    f.tabs = Kit.Tabs(f, { { "dive", "Today's dive" }, { "party", "Party dive" }, { "board", "Guild leaderboard" } }, function(k)
        board:SetShown(k == "board")
        pp:SetShown(k == "party")
        if k == "party" then
            home:Hide() play:Hide() sum:Hide()
            paintParty()
        elseif k == "board" then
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
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -38)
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

local PARTS = { "head", "card", "intro", "qcard", "timer", "box", "answer", "note", "go", "cancel", "share", "count", "gauge" }
local want = {}
local function only(f, ...)
    for k in pairs(want) do want[k] = nil end
    for i = 1, select("#", ...) do want[(select(i, ...))] = true end
    for i = 1, #PARTS do
        local k = PARTS[i]
        f[k]:SetShown(want[k] or false)
    end
end

function paintParty()
    local f = win and win.party
    if not (f and f:IsVisible()) then return end
    for i = 1, #f.rows do f.rows[i]:Hide() end
    for i = 1, #f.pills do f.pills[i]:Hide() end
    for i = 1, #f.boards do f.boards[i]:Hide() end
    -- with a dive under way the gauge takes the left edge and everything else moves over
    local function bodyAt(x)
        if f.bodyX ~= x then
            f.bodyX = x
            f.body:ClearAllPoints()
            f.body:SetPoint("TOPLEFT", x, 0)
            f.body:SetPoint("BOTTOMRIGHT")
        end
    end
    bodyAt(party ~= nil and party.phase ~= "wait" and BODY_X - 4 or 0)
    -- the question is large while you answer and smaller once the answers are up
    local turned = party ~= nil and party.phase == "reveal"
    if f.turned ~= turned then
        f.turned = turned
        f.qcard:SetHeight(turned and 52 or 84)
        Kit.SetFont(f.prompt, turned and 14 or 18)
    end
    local function rowsAt(y)
        for i = 1, #f.rows do
            local r = f.rows[i]
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", f.body, "TOPLEFT", 16, y - (i - 1) * 27)
            r:SetPoint("TOPRIGHT", f.body, "TOPRIGHT", -16, y - (i - 1) * 27)
        end
    end
    -- no game: the invite screen, or the lobby
    f.inviteRow:SetShown(not party and plobby:Active() and not plobby.started and plobby:IsHost() and #plobby:Players() < 10 or false)
    if not party then
        if plobby:Active() and not plobby.started then
            only(f, "card", "go", "cancel", "head")
            f.card:SetHeight(58)
            f.title:SetText("Party lobby")
            local players = plobby:Players()
            f.head.text:SetText(#players .. (#players == 1 and " diver" or " divers") .. " ready")
            rowsAt(f.inviteRow:IsShown() and -146 or -112)
            for i, n in ipairs(players) do
                local r = f.rows[i]
                if r then
                    r.name:SetText(nameOf(n))
                    r.mid:SetText("")
                    r.right:SetText(Games.Same(n, plobby.host) and soft("host") or "")
                    r.stripe:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.8)
                    r:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
                    r:Show()
                end
            end
            if plobby:IsHost() then
                f.go:SetLabel("Start the dive")
                f.go:SetEnabled(#players >= 2)
                f.go:SetAlpha(#players >= 2 and 1 or 0.5)
                f.go.tip, f.go.tipBody = nil, nil
                f.cancel:SetLabel("Cancel")
            else
                f.go:Hide()
                f.head.text:SetText("Waiting for " .. nameOf(plobby.host) .. " to start")
                f.cancel:SetLabel("Leave")
            end
            return
        end
        only(f, "card", "intro", "go")
        f.card:SetHeight(170)
        f.title:SetText("Party Dive")
        local grouped = FDJ.GroupChannel() ~= nil
        f.go:SetLabel(grouped and "Start party dive" or "Invite players")
        f.go:SetEnabled(true)
        f.go:SetAlpha(1)
        f.go.tip = "Party dive"
        f.go.tipBody = grouped and "Invites everyone in your group who has FojjiCore." or "Opens a lobby you can invite your guild to."
        return
    end
    local myKey = Games.Key(me())
    if party.phase == "wait" then
        only(f, "card", "head")
        f.card:SetHeight(58)
        f.head.text:SetText("PARTY DIVE")
        f.title:SetText("Get ready...")
        f.gauge.fresh = nil
        return
    end
    f.gauge:Show()
    f.gauge:Set(pTotal(myKey), f.gauge.fresh ~= party)
    f.gauge.fresh = party
    if party.phase == "ask" then
        only(f, "head", "qcard", "timer", "box", "answer", "note", "count", "gauge")
        f.count:SetShown(party.allAt ~= nil)
        if not party.allAt then f.countShown = nil end
        local p = load()[party.idx]
        f.head.text:SetText(("PARTY DIVE   ·   question %d of %d"):format(party.round, P_ROUNDS))
        f.prompt:SetText(p and p.q or "This question needs a newer FojjiCore")
        if f.askRound ~= party.round or f.askGame ~= party then
            f.askRound, f.askGame = party.round, party
            f.timer.low = nil
            f.timer:Set(1, false)
        end
        if party.mine then
            f.box:SetText("")
            f.box:Disable()
            f.answer:SetEnabled(false)
            local c = TIERS[party.mine.tier].read
            f.note:SetEdge(c[1], c[2], c[3], 0.9)
            f.result:SetText("Locked in: " .. party.mine.name .. soft("  ·  ") .. tierText(party.mine.tier))
        elseif party.timeUp then
            f.box:Disable()
            f.answer:SetEnabled(false)
        else
            f.box:Enable()
            f.answer:SetEnabled(true)
            if not f.box:HasFocus() then f.box:SetText("") f.box:SetFocus() end
            f.note:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
            f.result:SetText(soft("Answers nobody else gives go deeper."))
        end
        for i, n in ipairs(party.players) do
            local c = f.pills[i]
            if c then
                local done = party.answers[party.round][Games.Key(n)] ~= nil
                local r, g, b = classRGB(n)
                c.name:SetText(nameOf(n))
                c.icon:SetShown(done)
                c.icon:SetVertexColor(0.45, 0.92, 0.52, 1)
                c.state:SetText(done and "" or "...")
                c.tipText = done and "Locked in" or "Still thinking"
                c:SetEdge(r, g, b, done and 1 or 0.4)
                c:Show()
            end
        end
        if win:IsVisible() then loop:Start() end
        return
    end
    if party.phase == "reveal" then
        only(f, "head", "qcard", "gauge")
        f.timer:Rest()
        local p = load()[party.idx]
        f.head.text:SetText(("PARTY DIVE   ·   question %d of %d   ·   answers"):format(party.round, P_ROUNDS))
        f.prompt:SetText(p and p.q or "")
        local answers = party.answers[party.round] or {}
        -- everyone who gave the same answer shares a board; the ones with no answer share the last
        local groups, byAnswer = {}, {}
        for _, n in ipairs(party.players) do
            local k = Games.Key(n)
            local a = answers[k]
            if a and not a.tier then a = nil end
            local id = a and ("a:" .. a.name) or "none"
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
            if a.m ~= b.m then return a.m > b.m end
            return (a.a and a.a.name or "") < (b.a and b.a.name or "")
        end)
        for i, g in ipairs(groups) do
            local b = f.boards[i]
            if not b then
                b = makeBoard(f.body)
                f.boards[i] = b
            end
            local c = g.a and TIERS[g.a.tier].read or MISS
            table.sort(g.names, function(x, y) return (Games.Name(x) or "") < (Games.Name(y) or "") end)
            local who = {}
            for k, n in ipairs(g.names) do who[k] = nameOf(n) end
            b.answer:SetText(g.a and g.a.name or "No answer")
            if g.a then b.answer:SetTextColor(1, 1, 1) else b.answer:SetTextColor(MISS[1], MISS[2], MISS[3]) end
            b.who:SetText(table.concat(who, soft(", ")) .. (g.lone and "   |cffffd133lone diver|r" or ""))
            b.pts:SetText(g.m > 0 and ("+" .. commas(g.m) .. " m" .. (#g.names > 1 and " each" or "")) or "0 m")
            b.pts:SetTextColor(c[1], c[2], c[3])
            b.tier:SetText(g.a and TIERS[g.a.tier].name or "")
            b.tier:SetTextColor(c[1], c[2], c[3])
            b.stripe:SetColorTexture(c[1], c[2], c[3], g.a and 1 or 0.5)
            b:SetEdge(c[1], c[2], c[3], g.mine and 1 or 0.4)
            b.tint:SetVertexColor(c[1], c[2], c[3])
            b.tint:SetAlpha(g.mine and 0.10 or 0)
        end
        -- One column beside the gauge while that fits. With many different answers the gauge steps
        -- aside for this screen and the boards go two abreast across the whole window.
        local top, gap = -104, 6
        local room = (H - 74) + top - 12
        local function place(cols, wide, small, between)
            between = between or gap
            local bodyW = wide and (W - 32) or (W - (BODY_X - 4) - 32)
            local w = cols == 1 and bodyW or floor((bodyW - gap) / 2)
            local y = top
            for i = 1, #groups, cols do
                local h = 0
                for k = i, min(#groups, i + cols - 1) do h = max(h, layBoard(f.boards[k], w, cols == 2, small)) end
                for k = i, min(#groups, i + cols - 1) do
                    local b = f.boards[k]
                    b:SetHeight(h)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", f.body, "TOPLEFT", 16 + (k - i) * (w + gap), y)
                end
                y = y - h - between
            end
            return top - y - between
        end
        local wide = place(1, false, false) > room
        if wide and place(2, true, false) > room and place(2, true, true) > room then place(2, true, true, 2) end
        bodyAt(wide and 0 or BODY_X - 4)
        f.gauge:SetShown(not wide)
        -- the first time a round's answers are shown they arrive one after another, the deepest last
        local fresh = f.shownRound ~= party.round or f.shownGame ~= party
        f.shownRound, f.shownGame = party.round, party
        local beat = min(0.22, 1.3 / max(1, #groups))
        for i = 1, #groups do
            local b = f.boards[i]
            b:Show()
            if fresh then arrive(b, 0.05 + (#groups - i) * beat) end
        end
        if win:IsVisible() then loop:Start() end
        return
    end
    -- end: final standings
    only(f, "head", "card", "cancel", "go", "share", "gauge")
    f.timer:Rest()
    f.share:SetShown(IsInGuild and IsInGuild() and true or false)
    f.head.text:SetText(party.why or "PARTY DIVE   ·   FINAL DEPTHS")
    local list = {}
    for _, n in ipairs(party.players) do list[#list + 1] = { n = n, m = pTotal(Games.Key(n)) } end
    table.sort(list, function(a, b) if a.m ~= b.m then return a.m > b.m end return (Games.Name(a.n) or "") < (Games.Name(b.n) or "") end)
    local top = list[1] and list[1].m or 0
    local winners = {}
    for _, e in ipairs(list) do if e.m == top and top > 0 then winners[#winners + 1] = nameOf(e.n) end end
    f.title:SetText(#winners > 0 and (table.concat(winners, ", ") .. (#winners == 1 and " dives deepest!" or " tie for deepest!")) or "Nobody found the bottom")
    -- the card is as tall as the winners' names need
    f.title:SetWidth(W - (BODY_X - 4) - 32 - 24)
    local th = math.ceil(tall(f.title, 20))
    f.card:SetHeight(max(72, th + 30))
    rowsAt(-54 - max(72, th + 30))
    for i, e in ipairs(list) do
        local r = f.rows[i]
        if r then
            local gold = e.m == top and top > 0
            r.name:SetText(nameOf(e.n))
            r.mid:SetText(soft(gold and "deepest" or ("#" .. i)))
            r.right:SetText((gold and "|cffffd133" or "") .. commas(e.m) .. " m" .. (gold and "|r" or ""))
            r.stripe:SetColorTexture(gold and GOLD[1] or ACCENT[1], gold and GOLD[2] or ACCENT[2], gold and GOLD[3] or ACCENT[3], 1)
            if gold then r:SetEdge(GOLD[1], GOLD[2], GOLD[3], 0.8) else r:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1) end
            r:Show()
        end
    end
    f.go:SetLabel("New party dive")
    f.go:SetShown(true)
    f.go:SetEnabled(true)
    f.go:SetAlpha(1)
    f.go.tip, f.go.tipBody = nil, nil
    f.cancel:SetLabel("Done")
    if win:IsVisible() then loop:Start() end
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
    icon:SetTexture("Interface\\Icons\\INV_Misc_Fish_02")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetSize(28, 28)
    icon:SetPoint("CENTER")
    t.krillArt = true
end

Games.Register({
    key = "krillion", name = "Krillion", category = "daily", order = 20, players = "1",
    desc = "Seven Warcraft questions a day. Rare answers dive deeper.",
    slash = { "krillion", "dive", "trivia" },
    draw = drawTile, cover = "cover-krillion", theme = "krillion",
    open = function(arg)
        if type(arg) == "string" and arg:lower():match("^party") then KR.Party() else KR.Toggle() end
    end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    status = function()
        if not FojjiCoreDB then return nil end
        local s = store()
        return { stat = s.stats.best > 0 and ("Deepest " .. commas(s.stats.best)) or nil, badge = s.done and "done" or "new" }
    end,
})
-- the same game's party mode, listed with the party games
Games.Register({
    key = "krillion-party", name = "Krillion Party Dive", category = "party", order = 30, players = "2-6",
    desc = "Five questions with your group, all at once.",
    slash = { "partydive", "krillionparty" },
    draw = drawTile, cover = "cover-krillion", theme = "krillion",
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
