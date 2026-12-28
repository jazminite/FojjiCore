local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RL = Addon.RaidLead
local RP = {}
Addon.RaidProgress = RP

local LIMIT, BARS = 300, 20
local ROW, BAR_W, BAR_H, STEP = 70, 5, 34, 7
local current
local listeners = {}
function RP.OnChange(fn) listeners[#listeners + 1] = fn end

local function readable(v) if issecretvalue and issecretvalue(v) then return nil end return v end
local function db()
    local d = RL.DB()
    d.progress = d.progress or { tries = {}, totals = {} }
    return d.progress
end
RP.DB = db

local function fold(total, try)
    total.tries = total.tries + 1
    if try.s then
        if not total.long or try.s > total.long then total.long = try.s end
        if try.k and (not total.fast or try.s < total.fast) then total.fast = try.s end
    end
    if try.k then
        total.kills = total.kills + 1
        total.first = total.first or try.t
    elseif total.kills == 0 then
        total.before = total.before + 1
    end
end
local function keyOf(try) return tostring(try.i) .. "\t" .. tostring(try.e or try.n) end
local function blank(try) return { n = try.n, i = try.i, e = try.e, tries = 0, kills = 0, before = 0 } end

local function trim()
    local d = db()
    while #d.tries > LIMIT do
        local old = table.remove(d.tries, 1)
        local key = keyOf(old)
        d.totals[key] = d.totals[key] or blank(old)
        fold(d.totals[key], old)
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ENCOUNTER_START")
ev:RegisterEvent("ENCOUNTER_END")
ev:SetScript("OnEvent", function(_, event, id, name, _, _, success)
    id = readable(id)
    if event == "ENCOUNTER_START" then
        current = { id = id, t = GetTime() }
        return
    end
    local began = current
    current = nil
    if not IsInRaid() then return end
    local instance, kind = GetInstanceInfo()
    instance, kind, name, success = readable(instance), readable(kind), readable(name), readable(success)
    if kind ~= "raid" or not instance or not (id or name) or success == nil then return end
    local d = db()
    d.tries[#d.tries + 1] = {
        e = id, n = name or "Encounter " .. id, i = instance, t = time(), z = GetNumGroupMembers(),
        s = began and began.id == id and math.floor(GetTime() - began.t + 0.5) or nil,
        k = (success == 1 or success == true) and true or nil,
    }
    trim()
    for _, fn in ipairs(listeners) do pcall(fn) end
end)

function RP.Bosses(instance)
    local d, by, list, places, seen = db(), {}, {}, {}, {}
    local function place(i, t)
        if not seen[i] then seen[i] = { name = i, t = 0 } places[#places + 1] = seen[i] end
        seen[i].t = math.max(seen[i].t, t or 0)
    end
    for key, total in pairs(d.totals) do
        place(total.i)
        if not instance or total.i == instance then
            local copy = { n = total.n, i = total.i, e = total.e, tries = total.tries, kills = total.kills, before = total.before,
                first = total.first, fast = total.fast, long = total.long, last = {}, t = 0 }
            by[key] = copy
            list[#list + 1] = copy
        end
    end
    for index, try in ipairs(d.tries) do
        place(try.i, try.t)
        if not instance or try.i == instance then
            local key = keyOf(try)
            local boss = by[key]
            if not boss then
                boss = blank(try)
                boss.last = {}
                by[key] = boss
                list[#list + 1] = boss
            end
            fold(boss, try)
            boss.t, boss.n = try.t, try.n
            boss.at = boss.at or index
            boss.last[#boss.last + 1] = try
            if #boss.last > BARS then table.remove(boss.last, 1) end
        end
    end
    table.sort(places, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.name < b.name end)
    table.sort(list, function(a, b)
        if (a.t or 0) ~= (b.t or 0) then return (a.t or 0) > (b.t or 0) end
        return a.n < b.n
    end)
    return list, places
end

function RP.Clear(instance)
    local d = db()
    for i = #d.tries, 1, -1 do if d.tries[i].i == instance then table.remove(d.tries, i) end end
    for key, total in pairs(d.totals) do if total.i == instance then d.totals[key] = nil end end
    for _, fn in ipairs(listeners) do pcall(fn) end
end

local function clock(s)
    if not s then return "–" end
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end
RP.Clock = clock

function Addon.BuildProgressView(v, UI)
    local K = Addon.UIKit
    local GOOD, BAD = { 0.27, 0.80, 0.45 }, { 0.80, 0.30, 0.30 }
    v.stack = K.CardStack(v.frame, -44, UI)
    local card = v.stack:Add(K.Card(v.frame, "Progress"))
    card.wide = true
    local chosen
    local bar = CreateFrame("Frame")
    local raid = K.Dropdown(bar, 230, function(self)
        local _, places = RP.Bosses()
        local entries = {}
        for _, p in ipairs(places) do
            entries[#entries + 1] = { text = p.name, checked = p.name == chosen, onClick = function() chosen = p.name v.refresh() end }
        end
        K.openMenu(self, entries)
    end)
    local clear = K.Button(bar, "Clear", 80, 28, "danger")
    clear:SetScript("OnClick", function()
        local name = chosen
        if name then K.AskBox("Clear progress", Addon.Tr("Remove every try in %s?"):format(name), "Remove", function() RP.Clear(name) end) end
    end)
    bar.flow = { raid, clear }
    card:Add(bar, 30, 10)

    local empty = K.T(card, 12, "dim")
    empty:SetText("No raid boss has been tried yet.")
    card:Add(empty, 20, 6)
    local list = CreateFrame("Frame")
    card:Add(list, 20, 4)
    local rows = {}

    local function tries(self)
        local boss = self.boss
        if not (boss and GameTooltip) or #boss.last == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.TrText(boss.n), 1, 1, 1)
        for i = #boss.last, math.max(1, #boss.last - 9), -1 do
            local t = boss.last[i]
            local c = t.k and GOOD or { 0.88, 0.89, 0.91 }
            GameTooltip:AddDoubleLine(Addon.TrText(date("%d/%m/%y  %H:%M", t.t)), Addon.TrText(clock(t.s) .. "   " .. Addon.Tr(t.k and "Kill" or "Wipe")), 0.6, 0.63, 0.67, c[1], c[2], c[3])
        end
        GameTooltip:Show()
    end
    local function row(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, list)
        r:SetHeight(ROW)
        r.line = K.Hairline(r)
        r.line:SetPoint("BOTTOMLEFT")
        r.line:SetPoint("BOTTOMRIGHT")
        r.name = K.T(r, 13, "white")
        r.name:SetPoint("TOPLEFT", 0, -11)
        r.name:SetWordWrap(true)
        r.count = K.T(r, 12, "text")
        r.facts = K.T(r, 11, "dim")
        r.facts:SetWordWrap(true)
        r.area = CreateFrame("Frame", nil, r)
        r.area:SetSize(BARS * STEP - (STEP - BAR_W), BAR_H)
        r.area:SetPoint("RIGHT", 0, 0)
        r.area:EnableMouse(true)
        r.area:SetScript("OnEnter", function(self) tries(self) K.KeepTip(self, tries) end)
        r.area:SetScript("OnLeave", K.DropTip)
        r.bars = {}
        for n = 1, BARS do
            local t = r.area:CreateTexture(nil, "ARTWORK")
            t:SetTexture(K.WHITE)
            t:SetPoint("BOTTOMLEFT", (n - 1) * STEP, 0)
            t:SetWidth(BAR_W)
            r.bars[n] = t
        end
        r.base = K.Hairline(r.area)
        r.base:SetPoint("BOTTOMLEFT", 0, -1)
        r.base:SetPoint("BOTTOMRIGHT", 0, -1)
        rows[i] = r
        return r
    end
    local function plural(n, one, many) return "|cffffffff" .. n .. "|r " .. (n == 1 and one or many) end
    local function paint(r, boss, w)
        r.boss, r.area.boss = boss, boss
        local room = w - r.area:GetWidth() - 20
        r.name:SetWidth(room)
        r.name:SetText(boss.n)
        local text = plural(boss.kills, "kill", "kills") .. "   " .. plural(boss.tries, "try", "tries")
        if boss.kills == 0 then text = "|cffff8866" .. Addon.Tr("Not killed yet") .. "|r   " .. plural(boss.tries, "try", "tries") end
        r.count:ClearAllPoints()
        r.count:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -6)
        r.count:SetText(text)
        local facts = {}
        if boss.first then
            facts[#facts + 1] = boss.before > 0 and Addon.Tr(boss.before == 1 and "First kill %s after %d wipe" or "First kill %s after %d wipes"):format(date("%d/%m/%y", boss.first), boss.before) or Addon.Tr("First kill %s"):format(date("%d/%m/%y", boss.first))
        end
        if boss.fast then facts[#facts + 1] = "Fastest |cffffffff" .. clock(boss.fast) .. "|r" end
        if boss.long then facts[#facts + 1] = "Longest |cffffffff" .. clock(boss.long) .. "|r" end
        r.facts:SetWidth(room)
        r.facts:ClearAllPoints()
        r.facts:SetPoint("TOPLEFT", r.count, "BOTTOMLEFT", 0, -6)
        r.facts:SetText(table.concat(facts, "   ·   "))
        local top = 1
        for _, t in ipairs(boss.last) do top = math.max(top, t.s or 0) end
        for n = 1, BARS do
            local t, bar_ = boss.last[n - BARS + #boss.last], r.bars[n]
            bar_:SetShown(t ~= nil)
            if t then
                bar_:SetHeight(math.max(2, (t.s or 0) / top * BAR_H))
                local c = t.k and GOOD or BAD
                bar_:SetVertexColor(c[1], c[2], c[3], t.k and 1 or 0.75)
            end
        end
        local h = 11 + r.name:GetStringHeight() + 6 + r.count:GetStringHeight() + 6 + r.facts:GetStringHeight() + 12
        r:SetHeight(math.max(ROW, math.ceil(h)))
    end
    local function layout()
        local w = list:GetWidth() or 0
        if w < 100 then w = 480 end
        local y = 0
        for i = 1, list.count or 0 do
            local r = rows[i]
            paint(r, r.boss, w)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("RIGHT", 0, 0)
            r.line:SetShown(i < list.count)
            y = y + r:GetHeight()
        end
        y = math.max(1, y)
        if y ~= list.tall then
            list.tall = y
            for _, it in ipairs(card.items) do if it.w == list then it.h = y end end
            list:SetHeight(y)
        end
    end
    list:SetScript("OnSizeChanged", layout)

    v.refresh = function()
        local _, places = RP.Bosses()
        local there
        for _, p in ipairs(places) do if p.name == chosen then there = true end end
        if not there then chosen = places[1] and places[1].name end
        local bosses = chosen and RP.Bosses(chosen) or {}
        empty:SetShown(#bosses == 0)
        bar:SetShown(#bosses > 0)
        list:SetShown(#bosses > 0)
        raid:SetText(chosen or "")
        raid:SetWidth(math.max(230, math.ceil(K.TextWidth(chosen or "", K.Style.type.body)) + 46))
        list.count = #bosses
        for i, boss in ipairs(bosses) do
            local r = row(i)
            r.boss = boss
            r:Show()
        end
        for i = #bosses + 1, #rows do rows[i]:Hide() end
        layout()
        v.stack:Layout()
        layout()
        v.stack:Layout()
    end
    RP.OnChange(function() if v.frame:IsVisible() then v.refresh() end end)
end
