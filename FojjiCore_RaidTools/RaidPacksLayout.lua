local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end
if not Addon.AuraAPI then return end
local RP = FojjiCore and FojjiCore.RaidPacks
if not RP then return end
local K = Addon.UIKit
local C, T, solid, Surface, Tip, Glyph = K.C, K.T, K.solid, K.Surface, K.Tip, K.Glyph
local W = K

local ANCHORS = {
    { id = "Fojji Anchors - Text [Vertical]", name = "Text", w = 300, h = 34 },
    { id = "Fojji Anchors - Special Warnings", name = "Pre-warning text", w = 280, h = 26 },
    { id = "Fojji Anchors - Icons", name = "Icons", w = 172, h = 56 },
    { id = "Fojji Anchors - Progress Bars [Center]", name = "Bars", w = 220, h = 28 },
    { id = "Fojji Anchors - Special Alerts", name = "Special bar", w = 195, h = 25 },
    { id = "Fojji Anchors - Circles", name = "Circle", w = 100, h = 100 },
    { id = "Fojji Anchors - Lists", name = "List", w = 140, h = 60, rows = 6 },
    { id = "Fojji Anchors - Boss Timers", name = "Boss timers", w = 220, h = 60 },
    { id = "Fojji Anchors - Boss Timers Emphasize", name = "Emphasised timers", w = 220, h = 46 },
    { id = "Fojji Anchors - Berserk Timers", name = "Berserk", w = 200, h = 18 },
    { id = "Fojji Anchors - Boss Specials", name = "Boss specials", w = 200, h = 30 },
    { id = "Fojji Anchors - Large Icons", name = "Large icons", w = 184, h = 60 },
    { id = "Fojji Anchors - Progress Bars [Top]", name = "Top bars", w = 240, h = 20 },
    { id = "Fojji Anchors - Co-Tank Icons", name = "Co-tank debuffs", w = 60, h = 122 },
}
RP.LAYOUT_ANCHORS = ANCHORS
local RAID_IDS = {}
for _, def in ipairs(ANCHORS) do RAID_IDS[def.id] = true end

local api = Addon.AuraAPI or ForeverAuras
local L = { movers = {}, active = false }
RP.layout = L

local function auraData(id) return api and api.GetData and api.GetData(id) end
local function auraRegion(id) return api and api.GetRegion and api.GetRegion(id) end

local function say(msg) if Addon.Print then Addon.Print(msg) end end

local function sampleIcons(pack)
    local icons, debuffs = {}, {}
    local p = RP.packs[pack]
    for _, boss in ipairs(RP:GetBosses(pack)) do
        for _, ab in ipairs(RP:GetAbilities(pack, boss.key)) do
            if ab.icon and ab.icon ~= K.QUESTION then icons[#icons + 1] = ab.icon end
        end
        for _, d in ipairs(RP:GetDebuffs(pack, boss.key)) do
            if d.icon then debuffs[#debuffs + 1] = d end
        end
    end
    if #icons == 0 then icons = { 136116, 135807, 136197, 135824 } end
    return icons, debuffs, p
end

local SAMPLE_LEN = 7
local function playSamples(pack, timersOnly)
    local scan = api and api.ScanEvents
    if not scan then return end
    local icons, debuffs, p = sampleIcons(pack)
    local function icon(i) return icons[(i - 1) % #icons + 1] end
    local n = L.cycle or 0
    L.cycle = n + 1
    local len = SAMPLE_LEN
    local function many(id, fallback)
        local d = auraData(id)
        local lim = d and d.useLimit and tonumber(d.limit)
        return math.max(1, math.min(6, lim or fallback or 1))
    end
    local TEXTS = { "SPREAD |cFFffffffOUT|r", "SOAK", "MOVE", "STACK", "INTERRUPT", "DODGE" }
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Text [Vertical]", 2) do
        scan("WA_FJI_ALERT", "LAYOUT_TEXT" .. i, TEXTS[i], icon(i), len, 1, "text", "Text")
    end
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Icons", 3) do
        scan("WA_FJI_ALERT", "LAYOUT_ICON" .. i, "SOAK", icon(1 + i), len - i + 1, i, "icon", "Icon")
    end
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Large Icons", 2) do
        scan("WA_FJI_ALERT", "LAYOUT_LICON" .. i, "MOVE", icon(10 + i), len - i + 1, 1, "largeicon", "Large icon")
    end
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Progress Bars [Center]", 3) do
        scan("WA_FJI_CASTBAR", "LAYOUT_BAR" .. i, len - (i - 1) * 1.5, "Bar " .. i, icon(2 + i), i, "bar", "CASTING")
    end
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Special Alerts", 1) do
        scan("WA_FJI_ALERT", "LAYOUT_SPECIAL" .. i, "DODGE |cFFffffffFRONTAL|r", icon(3 + i), len, 1, "special", "Special bar")
    end
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Circles", 1) do
        scan("WA_FJI_PREWARN", "LAYOUT_CIRCLE" .. i, len - (i - 1), 1, "c" .. n .. "_" .. i, "Circle", icon(4 + i), "SPREAD", "circle")
    end
    for i = 1, timersOnly and 0 or many("Fojji Anchors - Lists", 2) do
        scan("WA_FJI_ALERT", "LAYOUT_LIST" .. i, i == 1 and "Run out" or "Stack up", icon(5 + i), len, i, "list", "List")
    end
    local warnings = timersOnly and 0 or many("Fojji Anchors - Special Warnings", 1)
    local countdown = p and p.looks and p.looks.prewarn and p.looks.prewarn.countdown
    for i = 1, warnings do
        local number = countdown and i == 1 and (warnings > 1 or n % 2 == 0)
        local text = number and "SOAK" or (i == 1 and "SOAK SOON" or "ADDS SOON")
        scan("WA_FJI_PREWARN", "LAYOUT_PW" .. i, number and 5 or len, 1, "p" .. n .. "_" .. i, "Pre-warning", icon(6 + i), text, number and "countdown" or "text")
    end
    for i = 1, many("Fojji Anchors - Boss Timers", 3) do
        scan("WA_FJI_TIMER", "LAYOUT_T" .. i, 12 + i * 6, i, "t" .. i, "", "Boss timer", icon(7 + i))
    end
    local emphN = many("Fojji Anchors - Boss Timers Emphasize", 1)
    for i = 1, emphN do
        local ec = { 1, 0.28, 0.33 }
        if timersOnly then
            local own = RP:GetBarColor(pack, "LAYOUT_E" .. i, true)
            local d = RP:LookRenderers("Fojji Anchors - Boss Timers")[1]
            if type(own) == "table" then ec = own elseif d and type(d.barColor) == "table" then ec = d.barColor end
        end
        scan("WA_FJI_EMPHASIZED_TIMER", "LAYOUT_E" .. i, len + emphN - i, i, "e" .. i, "Emphasised", icon(9 + i), ec, true, "", false)
    end
    if timersOnly then return end
    local rows = {}
    rows[#rows + 1] = "important"
    rows[#rows + 1] = "debuffs"
    rows[#rows + 1] = "debuffs"
    for i, row in ipairs(rows) do
        local d = debuffs[(n + i - 1) % math.max(1, #debuffs) + 1]
        scan("WA_FJI_DEBUFF_SAMPLE", row, "LAYOUT_D" .. i, d and d.icon or icon(10 + i), len, d and d.name or "Debuff")
    end
end

function RP:StopTimerPreview()
    if L.timerTicker then L.timerTicker:Cancel(); L.timerTicker = nil end
    if L.kick then L.kick:Cancel(); L.kick = nil end
    if L.timerPack and api and api.ScanEvents then api.ScanEvents("WA_FJI_LAYOUT", L.timerPack, "off") end
    local was = L.timerPack
    L.timerPack = nil
    if was then for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end end
end

function RP:IsTimerPreview() return L.timerPack ~= nil end

function RP:StartTimerPreview(pack)
    if (InCombatLockdown and InCombatLockdown()) or (IsEncounterInProgress and IsEncounterInProgress()) then
        say("Preview is not available in combat."); return false
    end
    if L.active then return false end
    if not self:DemoAura() or not (api and api.ScanEvents) then
        say(Addon.Tr("The preview is played by the %s aura. Import it (or enable it) - it can stay loaded everywhere."):format("|cFFfbff6d" .. self.DEMO_AURA .. "|r"))
        return false
    end
    if L.viewPack then self:StopView() end
    if self.IsDemoRunning and self:IsDemoRunning(pack) then self:StopDemo(pack) end
    self:StopTimerPreview()
    api.ScanEvents("WA_FJI_LAYOUT", pack, "on")
    L.timerPack = pack
    L.kick = C_Timer.NewTimer(0.2, function()
        L.kick = nil
        if L.timerPack == pack then playSamples(pack, true) end
    end)
    L.timerTicker = C_Timer.NewTicker(SAMPLE_LEN - 1, function() playSamples(pack, true) end)
    for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end
    return true
end

function RP:KickSamples()
    if not (L.timerPack or L.samplePack) then return end
    if L.kick then L.kick:Cancel() end
    L.kick = C_Timer.NewTimer(0.15, function()
        L.kick = nil
        if L.timerPack then playSamples(L.timerPack, true) elseif L.samplePack then playSamples(L.samplePack) end
    end)
end

function RP:StartSamples(pack)
    if L.timerPack then self:StopTimerPreview() end
    if not self:DemoAura() or not (api and api.ScanEvents) then
        say(Addon.Tr("The samples are played by the %s aura. Import it (or enable it) - it can stay loaded everywhere. You can still move the anchors."):format("|cFFfbff6d" .. self.DEMO_AURA .. "|r"))
        return false
    end
    if self.demoQueue and self.demoQueue[pack] then
        for _, t in ipairs(self.demoQueue[pack]) do t:Cancel() end
        self.demoQueue[pack] = nil
    end
    api.ScanEvents("WA_FJI_LAYOUT", pack, "on")
    L.samplePack = pack
    L.cycle = 0
    if L.ticker then L.ticker:Cancel() end
    playSamples(pack)
    L.ticker = C_Timer.NewTicker(SAMPLE_LEN - 1, function() playSamples(pack) end)
    return true
end

function L.classSamples(on)
    if L.classTicker then L.classTicker:Cancel(); L.classTicker = nil end
    local scan = api and api.ScanEvents
    if not scan then return end
    if on then
        L.classOn = true
        scan("WA_FJI_CLASS_LAYOUT", "on")
        C_Timer.After(0.2, function() if L.classOn then scan("WA_FJI_CLASS_SAMPLES") end end)
        L.classTicker = C_Timer.NewTicker(SAMPLE_LEN - 1, function() scan("WA_FJI_CLASS_SAMPLES") end)
    elseif L.classOn then
        L.classOn = nil
        scan("WA_FJI_CLASS_LAYOUT", "off")
    end
end

function RP:StopSamples()
    if L.ticker then L.ticker:Cancel(); L.ticker = nil end
    if L.samplePack and api and api.ScanEvents then api.ScanEvents("WA_FJI_LAYOUT", L.samplePack, "off") end
    L.samplePack = nil
end

local VIEW_PREWARN, VIEW_ALERT = 4, 3
local function stopViewLoops()
    for _, t in ipairs(L.viewLoops or {}) do t:Cancel() end
    L.viewLoops = nil
end
function RP:ViewAbility(pack, key, count)
    local p = self.packs[pack]
    local ab = p and p.abilities[key]
    if not ab or not (api and api.ScanEvents) then return false end
    if (InCombatLockdown and InCombatLockdown()) or (IsEncounterInProgress and IsEncounterInProgress()) then
        say("View is not available in combat."); return false
    end
    if not self:DemoAura() then
        say(Addon.Tr("View is played by the %s aura. Import it (or enable it) - it can stay loaded everywhere."):format("|cFFfbff6d" .. self.DEMO_AURA .. "|r"))
        return false
    end
    if L.active then return false end
    if L.timerPack then self:StopTimerPreview() end
    self:StopView()
    if self.demoQueue and self.demoQueue[pack] then
        for _, t in ipairs(self.demoQueue[pack]) do t:Cancel() end
        self.demoQueue[pack] = nil
    end
    local scan = api.ScanEvents
    local mapped = ab.duration and self:GetDurationMap(pack, ab.boss, ab.duration)
    if mapped and p.abilities[mapped] then key = mapped; ab = p.abilities[mapped] end
    local n = count or 1
    local function cfg(field)
        local v = self:GetFor(pack, key, field, n, true)
        if v == nil then v = self:Get(pack, key, field, true) end
        return v
    end
    local name = self:GetName(pack, key) or ab.name or ""
    local icon = self:IconFor(pack, key, n) or K.QUESTION
    local function text(field, colorField)
        local t, tc = cfg(field), cfg(colorField)
        t = (t and t ~= "") and t or name:upper()
        if type(tc) == "table" and tc[1] then
            t = ("|cFF%02x%02x%02x"):format(math.floor(tc[1] * 255 + 0.5), math.floor(tc[2] * 255 + 0.5), math.floor(tc[3] * 255 + 0.5)) .. t .. "|r"
        end
        return t
    end
    local function ringOf(colorField, bgField)
        local ring = cfg(colorField)
        if type(ring) ~= "table" or not ring[1] then ring = false end
        return ring, cfg(bgField) ~= false
    end
    local function opacity(field)
        return math.max(0.1, math.min(1, tonumber(cfg(field)) or 1))
    end
    local stay = tonumber(cfg("displayTime")) or 0
    if self.ForceDemoLoads then self:ForceDemoLoads(pack) end
    scan("WA_FJI_LAYOUT", pack, "on")
    L.viewPack = pack
    local shown = false
    L.viewLoops = {}
    local function loop(len, send)
        shown = true
        send()
        L.viewLoops[#L.viewLoops + 1] = C_Timer.NewTicker(math.max(0.5, len - 0.1), function()
            local busy = (InCombatLockdown and InCombatLockdown()) or (IsEncounterInProgress and IsEncounterInProgress())
            if L.viewPack ~= pack or busy then stopViewLoops() return end
            send()
        end)
    end
    if cfg("prewarn") then
        local len = tonumber(cfg("pwt")) or 0
        if len <= 0 then len = VIEW_PREWARN end
        local words, look = text("pwText", "pwTextColor"), cfg("pwStyle") or "text"
        local ring, ringBg = ringOf("pwRingColor", "pwRingBg")
        loop(len, function() scan("WA_FJI_PREWARN", key, len, n, "view", name, icon, words, look, ring, ringBg, opacity("pwAlpha")) end)
    end
    if cfg("alert") then
        local len = tonumber(ab.alertDur) or 0
        if len <= 0 then len = VIEW_ALERT end
        if stay > 0 then len = stay end
        local words, look = text("alertText", "textColor"), cfg("style") or "special"
        local ring, ringBg = ringOf("ringColor", "ringBg")
        loop(len, function() scan("WA_FJI_ALERT", key, words, icon, len, n, look, name, ring, ringBg, opacity("alpha")) end)
    end
    local castLen = cfg("cast") and (stay > 0 and stay or tonumber(ab.castTime or self:GetCastTime(pack, key))) or 0
    if castLen > 0 then
        local look, words, channel = cfg("castStyle") or "bar", text("castText", "textColor"), ab.channel and true or false
        local color = cfg("castColor")
        if type(color) ~= "table" or not color[1] then color = nil end
        local ring, ringBg = ringOf("ringColor", "ringBg")
        loop(castLen, function() scan("WA_FJI_CASTBAR", key, castLen, name, icon, n, look, words, channel, color, ring, ringBg, opacity("alpha")) end)
    end
    local listed = false
    for _, f in ipairs(ab.fields or {}) do if f == "who" then listed = true end end
    if shown and listed and cfg("who") ~= false and p.eventPrefix then
        local label = name
        local tc = cfg("textColor")
        if type(tc) == "table" and tc[1] then
            label = ("|cFF%02x%02x%02x"):format(math.floor(tc[1] * 255 + 0.5), math.floor(tc[2] * 255 + 0.5), math.floor(tc[3] * 255 + 0.5)) .. name .. "|r"
        end
        local who = UnitName("player") or ""
        local _, class = UnitClass("player")
        local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
        if cc and cc.colorStr then who = "|c" .. cc.colorStr .. who .. "|r" end
        loop(3, function() scan(p.eventPrefix .. "_WHO", key, label, { who = who, icon = icon }) end)
    end
    if not shown then say("Nothing to show: turn on its pre-warning, alert or cast first.") end
    return true
end

function RP:StopView()
    stopViewLoops()
    if L.viewPack and api and api.ScanEvents then api.ScanEvents("WA_FJI_LAYOUT", L.viewPack, "off") end
    L.viewPack = nil
    if self.forcedPack and self.RestoreLater then self:RestoreLater(1) end
end

function RP:IsViewing() return L.viewPack ~= nil end

function RP:PreviewDebuff(pack, spellID)
    local key = "DEBUFF_" .. tostring(spellID)
    local p = self.packs[pack]
    local d = p and p.debuffs[key]
    if not d then return false end
    if self:Get(pack, key, "enabled") then self:PreviewDebuffSound(pack, key) end
    local row = self:GetDebuffRow(pack, spellID)
    if row == "none" or not self:DemoAura() or not (api and api.ScanEvents) then return true end
    if InCombatLockdown and InCombatLockdown() then return true end
    if not L.ticker then api.ScanEvents("WA_FJI_LAYOUT", pack, "preview") end
    api.ScanEvents("WA_FJI_DEBUFF_SAMPLE", row, "preview_" .. spellID, d.icon or K.QUESTION, 6, d.name or "")
    return true
end

local ANCHOR_ROOT = "Fojji - Raid Pack Anchors [Forever]"
local function round(v) return math.floor(v + 0.5) end

local function layoutDB()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.raidLayout = FojjiCoreDB.raidLayout or { anchors = {} }
    FojjiCoreDB.raidLayout.anchors = FojjiCoreDB.raidLayout.anchors or {}
    return FojjiCoreDB.raidLayout
end

local function rootVersion()
    local root = auraData(ANCHOR_ROOT)
    return root and tostring(root.semver or root.version or "?") or nil
end

local function restricted()
    return (InCombatLockdown and InCombatLockdown()) or (IsEncounterInProgress and IsEncounterInProgress())
end

local function addData(data)
    if api.Add then pcall(api.Add, data, true) end
end

local function sizeOf(data)
    local first = data and data.controlledChildren and auraData(data.controlledChildren[1])
    if not first then return nil end
    if first.regionType == "text" then return "text", tonumber(first.fontSize) or 12 end
    return first.regionType, tonumber(first.width) or 0, tonumber(first.height) or 0
end

local GROW_POINT = { LEFT = "RIGHT", RIGHT = "LEFT", UP = "BOTTOM", DOWN = "TOP", HORIZONTAL = "CENTER", VERTICAL = "CENTER" }
local GROW_MODERN = { LEFT = "LEFT", RIGHT = "RIGHT", UP = "UP", DOWN = "DOWN", HORIZONTAL = "CENTER_HORIZONTAL", VERTICAL = "CENTER_VERTICAL" }
RP.LAYOUT_GROWTH = { { "LEFT", "Left" }, { "RIGHT", "Right" }, { "UP", "Up" }, { "DOWN", "Down" }, { "HORIZONTAL", "Centred, sideways" }, { "VERTICAL", "Centred, up and down" } }

local function followers(id, batch)
    if batch and batch.groups then return batch.groups[id] or {} end
    local groups = {}
    local displays = Addon.AuraSaved and Addon.AuraSaved.displays or (ForeverAurasSaved and ForeverAurasSaved.displays)
    for _, data in pairs(displays or {}) do
        if data.controlledChildren and data.anchorFrameType == "SELECTFRAME" then
            local frame = data.anchorFrameFrame
            local target = type(frame) == "string" and (frame:match("^WeakAuras:(.+)$") or frame:match("^ForeverAuras:(.+)$"))
            if target and (batch or target == id) then
                local list = groups[target] or {}
                groups[target] = list
                list[#list + 1] = data
            end
        end
    end
    if batch then batch.groups = groups end
    return groups[id] or {}
end

local function applySpacing(id, space, batch)
    for _, g in ipairs(followers(id, batch)) do
        if g.regionType == "dynamicgroup" and g.space ~= space then g.space = space; addData(g)
        elseif g.regionType == "group" and g.blizzardFlow and g.blizzardFlowSpacing ~= space then g.blizzardFlowSpacing = space; addData(g) end
    end
end

local MODERN_GROW = {}
for grow, modern in pairs(GROW_MODERN) do MODERN_GROW[modern] = grow end
local CARRIED = { "grow", "limit" }
local MOVED = { "x", "y" }

local function isFlow(g) return g.regionType == "group" and g.blizzardFlow == true end

local function canTake(g, field)
    if g.regionType == "dynamicgroup" then return true end
    return isFlow(g) and (field ~= "grow" or not g.blizzardFlowGrid)
end

local function groupValue(g, field)
    if field == "grow" then
        if g.regionType == "dynamicgroup" then
            local grow = g.grow or "DOWN"
            return GROW_MODERN[grow] and grow or nil
        elseif isFlow(g) and not g.blizzardFlowGrid then
            return MODERN_GROW[g.blizzardFlowGrowth or "RIGHT"]
        end
    elseif field == "limit" then
        if g.regionType == "dynamicgroup" then return g.useLimit and tonumber(g.limit) or nil end
        if isFlow(g) then return tonumber(g.blizzardFlowLimit) end
    end
end

local function writeGroup(g, field, value)
    if field == "grow" then
        local point = GROW_POINT[value]
        if g.regionType == "dynamicgroup" then
            g.grow = value
            g.anchorPoint, g.selfPoint = point, point
        else
            g.blizzardFlowGrowth = GROW_MODERN[value]
            g.anchorPoint = point
        end
    elseif g.regionType == "dynamicgroup" then
        g.useLimit, g.limit = true, value
    else
        g.blizzardFlowLimit = value
    end
    addData(g)
    if g.regionType == "group" then
        for _, cid in ipairs(g.controlledChildren or {}) do
            local c = auraData(cid)
            if c then addData(c) end
        end
    end
end

local function ownLayout(id)
    for _, p in pairs(RP.packs or {}) do
        if p.ownLayout and p.ownLayout[id] then return true end
    end
    return false
end

local function candidates(id, field, batch)
    local list = {}
    for _, g in ipairs(followers(id, batch)) do
        if canTake(g, field) and not ownLayout(g.id) then list[#list + 1] = g end
    end
    return list
end

local function decide(list, field, old)
    local db = layoutDB()
    db.follow = db.follow or {}
    local open, matched = {}, false
    for _, g in ipairs(list) do
        local known = db.follow[g.id] and db.follow[g.id][field]
        if known == nil then
            open[#open + 1] = g
            if old ~= nil and groupValue(g, field) == old then matched = true end
        elseif known == true then
            matched = true
        end
    end
    if #open == 0 then return end
    if #list > 1 and not matched then return end
    for _, g in ipairs(open) do
        db.follow[g.id] = db.follow[g.id] or {}
        db.follow[g.id][field] = #list == 1 or groupValue(g, field) == old
    end
end

local function mirror(list, field, value)
    if value == nil or (field == "grow" and not GROW_MODERN[value]) then return 0 end
    local follow = layoutDB().follow or {}
    local n = 0
    for _, g in ipairs(list) do
        if follow[g.id] and follow[g.id][field] == true and groupValue(g, field) ~= value then
            writeGroup(g, field, value)
            n = n + 1
        end
    end
    return n
end

local function carry(id, field, old, value, batch)
    local list = candidates(id, field, batch)
    decide(list, field, old)
    return mirror(list, field, value)
end

local function seenOf(id)
    local db = layoutDB()
    db.seen = db.seen or {}
    db.seen[id] = db.seen[id] or {}
    return db.seen[id]
end

local function setField(id, field, value, remember, batch)
    local data = auraData(id)
    if not data or restricted() then return false end
    local old
    if field == "x" then old = tonumber(data.xOffset) or 0; data.xOffset = value; seenOf(id).x = value
    elseif field == "y" then old = tonumber(data.yOffset) or 0; data.yOffset = value; seenOf(id).y = value
    elseif field == "space" then old = data.space; data.space = value
    elseif field == "limit" then
        if data.regionType ~= "dynamicgroup" or not data.useLimit then return false end
        old = tonumber(data.limit)
        data.limit = value
    elseif field == "grow" then
        old = data.grow or "DOWN"
        data.grow = value
        if GROW_POINT[value] then data.selfPoint = GROW_POINT[value] end
    elseif field == "w" or field == "h" or field == "font" then
        if FojjiCore.SyncAnchorSizes then pcall(FojjiCore.SyncAnchorSizes, FojjiCore, true) end
        local kind, a, b = sizeOf(data)
        old = (field == "w" and a) or (field == "h" and b) or a
        for _, cid in ipairs(data.controlledChildren or {}) do
            local c = auraData(cid)
            if c then
                if field == "font" then c.fontSize = value
                elseif field == "w" then c.width = value
                else c.height = value end
                addData(c)
            end
        end
    else
        return false
    end
    addData(data)
    if field == "space" then applySpacing(id, value, batch) end
    if field == "grow" or field == "limit" then
        carry(id, field, old, value, batch)
        seenOf(id)[field] = groupValue(data, field)
    end
    if (field == "w" or field == "h" or field == "font") and FojjiCore.SyncAnchorSizes then
        pcall(FojjiCore.SyncAnchorSizes, FojjiCore, true)
    end
    if remember then
        local db = layoutDB()
        local o = db.anchors[id] or { base = {} }
        db.anchors[id] = o
        o.base = o.base or {}
        if o.base[field] == nil then o.base[field] = old end
        o[field] = value
        db.semver = rootVersion()
    end
    return true
end

local function current(id, field)
    local data = auraData(id)
    if not data then return nil end
    if field == "x" then return round(tonumber(data.xOffset) or 0) end
    if field == "y" then return round(tonumber(data.yOffset) or 0) end
    if field == "space" then return data.space end
    if field == "grow" then return data.grow end
    if field == "limit" then return (data.regionType == "dynamicgroup" and data.useLimit and tonumber(data.limit)) or nil end
    local kind, a, b = sizeOf(data)
    if field == "font" then return kind == "text" and a or nil end
    if field == "w" then return kind ~= "text" and a or nil end
    if field == "h" then return kind ~= "text" and b or nil end
end

function RP:ResetLayoutAnchor(id)
    local db = layoutDB()
    if restricted() then return false end
    local o = db.anchors[id]
    for field, value in pairs(o or {}) do
        if field ~= "base" and o.base and o.base[field] ~= nil and current(id, field) == value then
            setField(id, field, o.base[field], false)
        end
    end
    if db.follow then
        for _, g in ipairs(followers(id)) do db.follow[g.id] = nil end
    end
    if not o then return false end
    db.anchors[id] = nil
    return true
end

function RP:LayoutValue(id, field) return current(id, field) end
function RP:CanGrow(id)
    local d = auraData(id)
    return d ~= nil and (d.regionType == "dynamicgroup" or (d.regionType == "group" and d.blizzardFlow == true))
end
function RP:IsLayoutSet(id, field)
    local o = layoutDB().anchors[id]
    return o ~= nil and o[field] ~= nil
end
function RP:SetLayoutValue(id, field, value)
    if restricted() then say("That can't be changed during a fight.") return false end
    if not setField(id, field, value, true) then return false end
    self:KickSamples()
    for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end
    return true
end
function RP:ResetLayoutField(id, field)
    local o = layoutDB().anchors[id]
    if not o or o[field] == nil then return false end
    if restricted() then say("That can't be changed during a fight.") return false end
    if o.base and o.base[field] ~= nil then setField(id, field, o.base[field], false) end
    o[field] = nil
    if o.base then o.base[field] = nil end
    self:KickSamples()
    for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end
    return true
end

function RP:HasLayoutOverride(id)
    local o = layoutDB().anchors[id]
    return o ~= nil and next(o, nil) ~= nil
end

function RP:FollowAnchors(batch)
    if not (api and api.GetData) then return 0 end
    if restricted() then L.followPending = true return 0 end
    local db = layoutDB()
    L.followPending = nil
    batch = batch or {}
    local imported = L.imported
    L.imported = nil
    local n, moved = 0, false
    for _, def in ipairs(ANCHORS) do
        local data = auraData(def.id)
        if data then
            local seen = seenOf(def.id)
            for _, field in ipairs(CARRIED) do
                local now = groupValue(data, field)
                if now ~= nil then
                    local was = seen[field]
                    local o = db.anchors[def.id]
                    local kept = o and o[field]
                    if was == nil or was == now then
                        seen[field] = now
                    elseif imported and kept ~= nil then
                        moved = true
                        if kept ~= now then setField(def.id, field, kept, false, batch) end
                    else
                        moved = true
                        seen[field] = now
                        if kept ~= nil then
                            if o.base and o.base[field] == now then o[field], o.base[field] = nil, nil else o[field] = now end
                        end
                        n = n + carry(def.id, field, was, now, batch)
                    end
                end
            end
        end
    end
    for id, o in pairs(db.anchors) do
        if auraData(id) then
            local seen = seenOf(id)
            for _, field in ipairs(MOVED) do
                local kept, now = o[field], current(id, field)
                if kept ~= nil and now ~= nil then
                    local was = seen[field]
                    if was == nil or was == now then
                        seen[field] = now
                    elseif imported then
                        moved = true
                        if kept ~= now then setField(id, field, kept, false) end
                    else
                        moved = true
                        seen[field] = now
                        if o.base and o.base[field] == now then o[field], o.base[field] = nil, nil else o[field] = now end
                    end
                end
            end
        end
    end
    if moved or n > 0 then
        if L.active and L.placeAll then L.placeAll() end
        for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end
    end
    return n
end

function L.queueFollow()
    if restricted() then L.followPending = true return end
    if L.followQueued then return end
    L.followQueued = true
    C_Timer.After(0.5, function()
        L.followQueued = nil
        RP:FollowAnchors()
    end)
end

function RP:ReapplyLayout()
    if restricted() then L.reapplyPending = true return 0 end
    L.reapplyPending = nil
    local batch = {}
    self:FollowAnchors(batch)
    local db = layoutDB()
    local now = rootVersion()
    if not next(db.anchors) then return 0 end
    local n = 0
    for id, o in pairs(db.anchors) do
        for field, value in pairs(o) do
            local size = field == "w" or field == "h" or field == "font"
            if field ~= "base" and not size and current(id, field) ~= nil and current(id, field) ~= value then
                if setField(id, field, value, false, batch) then n = n + 1 end
            elseif field == "space" then applySpacing(id, value, batch)
            elseif field == "grow" or field == "limit" then carry(id, field, o.base and o.base[field], value, batch) end
        end
    end
    if now then db.semver = now end
    if n > 0 then say(Addon.Tr(n == 1 and "Your positions were put back on the updated anchors (%d change)." or "Your positions were put back on the updated anchors (%d changes)."):format(n)) end
    return n
end

local function styleDB()
    local db = layoutDB()
    db.style = db.style or {}
    return db.style
end
local function leaders(anchorId)
    local out = {}
    local anchor = auraData(anchorId)
    for _, cid in ipairs(anchor and anchor.controlledChildren or {}) do
        local c = auraData(cid)
        if c and not c.controlledChildren and type(c.triggers) == "table" and c.triggers[2] then out[#out + 1] = c end
    end
    return out
end
local function renderers(anchorId, batch)
    local out = {}
    for _, g in ipairs(followers(anchorId, batch)) do
        for _, cid in ipairs(g.controlledChildren or {}) do
            local c = auraData(cid)
            local tag = c and type(c.id) == "string" and c.id:match("%]%[([^%]]+)%]")
            local debuffs = c and type(c.id) == "string" and c.id:sub(1, 3) == "DB:"
            if c and not c.controlledChildren and not debuffs and (tag == nil or tag == "All") then out[#out + 1] = c end
        end
    end
    for _, c in ipairs(leaders(anchorId)) do out[#out + 1] = c end
    return out
end
local function subtexts(d)
    local out = {}
    for _, sr in ipairs(type(d.subRegions) == "table" and d.subRegions or {}) do
        if type(sr) == "table" and sr.type == "subtext" then out[#out + 1] = sr end
    end
    return out
end
local STYLE_READ = {
    font = function(d) if d.regionType == "text" then return d.font end local s = subtexts(d)[1] return s and s.text_font end,
    size = function(d) if d.regionType == "text" then return tonumber(d.fontSize) end local s = subtexts(d)[1] return s and tonumber(s.text_fontSize) end,
    outline = function(d) if d.regionType == "text" then return d.outline or "None" end local s = subtexts(d)[1] return s and (s.text_fontType or "None") end,
    texture = function(d) return d.regionType == "aurabar" and d.texture or nil end,
    w = function(d) return tonumber(d.width) end,
    h = function(d) return tonumber(d.height) end,
}
local STYLE_WRITE = {
    font = function(d, v) if d.regionType == "text" then d.font = v else for _, s in ipairs(subtexts(d)) do s.text_font = v end end end,
    size = function(d, v) if d.regionType == "text" then d.fontSize = v else for _, s in ipairs(subtexts(d)) do s.text_fontSize = v end end end,
    outline = function(d, v) if d.regionType == "text" then d.outline = v else for _, s in ipairs(subtexts(d)) do s.text_fontType = v end end end,
    texture = function(d, v) d.texture = v; d.textureSource = "LSM" end,
    w = function(d, v) d.width = v; if d.regionType == "progresstexture" then d.height = v end end,
    h = function(d, v) d.height = v end,
}
function RP:LookRenderers(anchorId) return renderers(anchorId) end
function RP:LookRenderer(anchorId, key)
    if type(key) ~= "string" then return nil end
    local want = 'look, "' .. key .. '")'
    for _, d in ipairs(renderers(anchorId)) do
        local init = type(d.actions) == "table" and d.actions.init
        local code = init and init.custom
        if type(code) == "string" and code:find(want, 1, true) then return d end
    end
end
function RP:LookTextColor(anchorId, key)
    local d = self:LookRenderer(anchorId, key) or renderers(anchorId)[1]
    if type(d) ~= "table" then return nil end
    local function from(text, color)
        local hex = type(text) == "string" and text:match("|c%x%x(%x%x%x%x%x%x)[^|]-%%text")
        if hex then
            return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, 1 }
        end
        if type(color) == "table" and color[1] then return color end
    end
    if d.regionType == "text" then return from(d.displayText, d.color) end
    for _, sr in ipairs(type(d.subRegions) == "table" and d.subRegions or {}) do
        if type(sr) == "table" and sr.type == "subtext" and type(sr.text_text) == "string" and sr.text_text:find("%text", 1, true) then
            return from(sr.text_text, sr.text_color)
        end
    end
end
local SIZE_ANCHORS = { ["Fojji Anchors - Boss Timers"] = true, ["Fojji Anchors - Boss Timers Emphasize"] = true }
RP.SIZE_ANCHORS = SIZE_ANCHORS
function RP:ClearSavedSizes()
    local db = layoutDB()
    if db.sizesCleared then return end
    for id, o in pairs(db.anchors) do
        for _, f in ipairs({ "w", "h", "font" }) do
            o[f] = nil
            if o.base then o.base[f] = nil end
        end
        local any = false
        for k in pairs(o) do if k ~= "base" then any = true end end
        if not any then db.anchors[id] = nil end
    end
    for id in pairs(db.style or {}) do
        if not SIZE_ANCHORS[id] then db.style[id] = nil end
    end
    db.sizesCleared = true
end
function RP:StyleFields(anchorId)
    if not SIZE_ANCHORS[anchorId] then return {} end
    local d = renderers(anchorId)[1]
    if not d then return {} end
    local t = d.regionType
    if t == "text" then return { "size" } end
    local hasText = subtexts(d)[1] ~= nil
    if t == "aurabar" or t == "icon" then
        if hasText then return { "w", "h", "size" } end
        return { "w", "h" }
    end
    if t == "progresstexture" then
        if hasText then return { "w", "size" } end
        return { "w" }
    end
    return {}
end
function RP:GetStyle(anchorId, field)
    local d = renderers(anchorId)[1]
    local read = STYLE_READ[field]
    if d and read then return read(d) end
end
function RP:IsStyleSet(anchorId, field)
    local o = styleDB()[anchorId]
    return o ~= nil and o[field] ~= nil
end
local function styleChanged(data, batch)
    if not batch then return addData(data) end
    if not batch[data] then
        batch[data] = true
        batch[#batch + 1] = data
    end
end
local function writeStyle(anchorId, field, value, rows, batch)
    local write = STYLE_WRITE[field]
    if not write then return false end
    local n = 0
    for _, d in ipairs(rows or renderers(anchorId)) do
        if STYLE_READ[field](d) ~= nil then
            write(d, value)
            styleChanged(d, batch)
            n = n + 1
        end
    end
    local lead = leaders(anchorId)[1]
    if n > 0 and lead and (field == "w" or field == "h" or (field == "size" and lead.regionType == "text")) then
        local anchor = auraData(anchorId)
        for _, cid in ipairs(anchor.controlledChildren or {}) do
            local c = auraData(cid)
            if c and not c.controlledChildren and not (type(c.triggers) == "table" and c.triggers[2])
                and c.regionType == lead.regionType and STYLE_READ[field](c) ~= nil then
                write(c, value)
                styleChanged(c, batch)
            end
        end
        styleChanged(anchor, batch)
        if batch then batch.resize = true
        elseif FojjiCore.SyncAnchorSizes then pcall(FojjiCore.SyncAnchorSizes, FojjiCore, true) end
    end
    return n > 0
end
function RP:SetStyle(anchorId, field, value)
    if value == nil or not SIZE_ANCHORS[anchorId] then return false end
    if restricted() then say("That can't be changed during a fight.") return false end
    local old = self:GetStyle(anchorId, field)
    if not writeStyle(anchorId, field, value) then return false end
    local db = styleDB()
    local o = db[anchorId] or { base = {} }
    db[anchorId] = o
    o.base = o.base or {}
    if o.base[field] == nil then o.base[field] = old end
    o[field] = value
    self:KickSamples()
    for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end
    return true
end
function RP:ResetStyle(anchorId, field)
    local db = styleDB()
    local o = db[anchorId]
    if not o or o[field] == nil then return false end
    if restricted() then say("That can't be changed during a fight.") return false end
    if o.base and o.base[field] ~= nil then writeStyle(anchorId, field, o.base[field]) end
    o[field] = nil
    if o.base then o.base[field] = nil end
    self:KickSamples()
    for _, fn in ipairs(self.callbacks or {}) do pcall(fn, "style") end
    return true
end
function RP:ReapplyStyle()
    if restricted() then L.stylePending = true return 0 end
    L.stylePending = nil
    local n, batch = 0, {}
    for anchorId, o in pairs(styleDB()) do
        local rows, base = nil, o.base
        for field, value in pairs(o) do
            local read = STYLE_READ[field]
            if read and SIZE_ANCHORS[anchorId] then
                rows = rows or renderers(anchorId, batch)
                for _, d in ipairs(rows) do
                    local v = read(d)
                    if v ~= nil and v ~= value then
                        local now = read(rows[1])
                        if now ~= nil and now ~= value then
                            base = base or {}
                            base[field] = now
                        end
                        if writeStyle(anchorId, field, value, rows, batch) then n = n + 1 end
                        break
                    end
                end
            end
        end
        o.base = base
    end
    for _, data in ipairs(batch) do addData(data) end
    if batch.resize and FojjiCore.SyncAnchorSizes then pcall(FojjiCore.SyncAnchorSizes, FojjiCore, true) end
    return n
end

local bar
local selected

local function extent(data, depth, how)
    if not data then return nil end
    local kids = data.controlledChildren
    if not kids then
        if data.regionType == "text" then
            if not (how and how.text) then return nil end
            return tonumber(data.fixedWidth) or 200, (tonumber(data.fontSize) or 14) + 4
        end
        local w, h = tonumber(data.width), tonumber(data.height)
        if w and h and w > 0 and h > 0 then return w, h end
        return nil
    end
    if depth > 4 or #kids == 0 then return nil end
    local inner = how and how.text and how or nil
    if data.regionType == "dynamicgroup" then
        local limit = data.useLimit and tonumber(data.limit)
        if limit and limit < 1 then limit = nil end
        local top = depth == 0 and how or nil
        local rows, fill = top and top.rows, top and top.fill
        local n = #kids
        if rows then
            n = limit or rows
        elseif limit and (fill or limit < n) then
            n = limit
        end
        local across = data.grow == "LEFT" or data.grow == "RIGHT" or data.grow == "HORIZONTAL"
        local long, wide, count, firstW, firstH = 0, 0, 0, nil, nil
        for i = 1, n do
            local cw, ch = extent(auraData(kids[rows and 1 or math.min(i, #kids)]), depth + 1, inner)
            if not cw then cw, ch = firstW, firstH end
            if cw then
                firstW, firstH = firstW or cw, firstH or ch
                count = count + 1
                if across then
                    long, wide = long + cw, math.max(wide, ch)
                else
                    long, wide = long + ch, math.max(wide, cw)
                end
            end
        end
        if count == 0 then return nil end
        long = long + (tonumber(data.space) or 0) * (count - 1)
        if across then return long, wide end
        return wide, long
    end
    local left, right, bottom, top
    for _, cid in ipairs(kids) do
        local c = auraData(cid)
        local cw, ch = extent(c, depth + 1, inner)
        if cw then
            local x, y = tonumber(c.xOffset) or 0, tonumber(c.yOffset) or 0
            left = math.min(left or x - cw / 2, x - cw / 2)
            right = math.max(right or x + cw / 2, x + cw / 2)
            bottom = math.min(bottom or y - ch / 2, y - ch / 2)
            top = math.max(top or y + ch / 2, y + ch / 2)
        end
    end
    if not left then return nil end
    return right - left, top - bottom
end

local RAID_BOX, CLASS_BOX = { fill = true }, { text = true }
local function boxSize(def, data)
    local how = def.class and CLASS_BOX or (def.rows and { fill = true, rows = def.rows }) or RAID_BOX
    local w, h = extent(data, 0, how)
    if not w or w <= 0 or h <= 0 then return def.w, def.h end
    return w, h
end

local function placeMover(m)
    local region = auraRegion(m.def.id)
    local data = auraData(m.def.id)
    m:ClearAllPoints()
    if not region or not data or m.away then m:Hide() return end
    local scale = (region:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
    local w, h = boxSize(m.def, data)
    m:SetSize(w * scale, h * scale)
    local point = data.selfPoint or "CENTER"
    m:SetPoint(point, region, point, 0, 0)
    m.point = point
    m:Show()
end

function L.placeAll()
    for _, m in pairs(L.movers) do
        if m:IsShown() then
            placeMover(m)
            if m.UpdateInfo then m:UpdateInfo() end
        end
    end
    if bar and bar.Info then bar:Info() end
end

local function refreshMover(m)
    C_Timer.After(0, function()
        if not L.active then return end
        placeMover(m)
        if m.UpdateInfo then m:UpdateInfo() end
        if bar and bar.Info then bar:Info() end
    end)
end

local function moveBy(m, dx, dy)
    local id = m.def.id
    local x, y = current(id, "x"), current(id, "y")
    if not x or restricted() then return end
    if dx ~= 0 then setField(id, "x", round(x + dx), true) end
    if dy ~= 0 then setField(id, "y", round(y + dy), true) end
    refreshMover(m)
    if m.def.class then C_Timer.After(0, function() if L.active then L.placeAll() end end) end
end

local function select(m)
    selected = m
    for _, o in pairs(L.movers) do if o.Paint then o:Paint() end end
    if bar and bar.Info then bar:Info() end
end

local function makeMover(def)
    local m = CreateFrame("Button", nil, UIParent)
    m.def = def
    m:SetFrameStrata("DIALOG")
    m:SetMovable(true)
    m:SetClampedToScreen(true)
    m:RegisterForDrag("LeftButton")
    m:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    Surface(m, "accent", 0.12, "accent", 0.7)
    m.tag = CreateFrame("Frame", nil, m)
    m.tag:SetFrameStrata("FULLSCREEN_DIALOG")
    m.tag:SetToplevel(true)
    m.tag:EnableMouse(false)
    m.tag:SetHeight(18)
    m.tag:SetPoint("BOTTOM", m, "TOP")
    m.tag.bg = solid(m.tag:CreateTexture(nil, "BACKGROUND"), "frame", 0.94)
    m.tag.bg:SetAllPoints()
    m.label = T(m.tag, 11, "text", "CENTER")
    m.label:SetPoint("CENTER")
    m.label:SetText(def.name)
    m.coords = T(m, 11, "text", "CENTER")
    K.Type(m.coords, 11, K.Style.screenShadow)
    m.coords:SetPoint("TOP", m, "BOTTOM", 0, -4)
    m.coords:Hide()
    function m:UpdateInfo()
        local x, y = current(def.id, "x"), current(def.id, "y")
        if x then self.coords:SetText(("x %d   y %d"):format(x, y)) end
    end
    function m:Paint()
        local sel = selected == self
        local r, g, b = C("accent")
        self.bg:SetVertexColor(r, g, b, sel and 0.24 or (self.hover and 0.18 or 0.10))
        self.bd:Set(sel and "white" or "accent", (sel or self.hover) and 1 or 0.7)
        self.coords:SetShown(sel or self.hover or self.dragging)
        if sel then
            self.tag.bg:SetVertexColor(r, g, b, 1)
            self.label:SetTextColor(K.InkOn(r, g, b))
        else
            local fr, fg, fb = C("frame")
            self.tag.bg:SetVertexColor(fr, fg, fb, 0.94)
            self.label:SetColorName(self.hover and "white" or "text")
        end
        self.tag:SetWidth(math.ceil((self.label:GetStringWidth() or 60) + 16))
    end
    m:SetScript("OnEnter", function(self)
        self.hover = true
        self:UpdateInfo()
        self:Paint()
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(Addon.TrText(def.name), 1, 1, 1)
            GameTooltip:AddLine(" ")
            local k, v = { 0.4, 0.85, 0.8 }, { 0.85, 0.87, 0.9 }
            GameTooltip:AddDoubleLine(Addon.TrText("Drag"), Addon.TrText("Move"), k[1], k[2], k[3], v[1], v[2], v[3])
            if not def.class then GameTooltip:AddDoubleLine(Addon.TrText("Click"), Addon.TrText("Spacing, growth, limit"), k[1], k[2], k[3], v[1], v[2], v[3]) end
            GameTooltip:AddDoubleLine(Addon.TrText("Arrow keys"), Addon.TrText("Nudge (Shift: 10)"), k[1], k[2], k[3], v[1], v[2], v[3])
            GameTooltip:AddDoubleLine(Addon.TrText("Right-click"), Addon.TrText("Reset"), k[1], k[2], k[3], v[1], v[2], v[3])
            GameTooltip:AddDoubleLine(Addon.TrText("Shift right-click"), Addon.TrText("Hide"), k[1], k[2], k[3], v[1], v[2], v[3])
            GameTooltip:Show()
        end
    end)
    m:SetScript("OnLeave", function(self)
        self.hover = false
        self:Paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    m:SetScript("OnDragStart", function(self)
        if restricted() then return end
        select(self)
        self.startX, self.startY = self:GetCenter()
        self.dragging = true
        self:StartMoving()
    end)
    m:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self.dragging = false
        local x, y = self:GetCenter()
        local region = auraRegion(def.id)
        if not (x and self.startX and region) then placeMover(self) return end
        local s = self:GetEffectiveScale() or 1
        local rs = region:GetEffectiveScale() or 1
        moveBy(self, (x - self.startX) * s / rs, (y - self.startY) * s / rs)
    end)
    m:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            if IsShiftKeyDown() then
                L.putAway(self)
                return
            end
            RP:ResetLayoutAnchor(def.id)
            refreshMover(self)
            return
        end
        select(self)
    end)
    m:Hide()
    return m
end

local function ofSet(m) return (m.def.class and true or false) == (L.set == "class") end

local GRID_STEP = 40
local grid
local function buildGrid()
    local g = CreateFrame("Frame", nil, UIParent)
    g:SetFrameStrata("BACKGROUND")
    g:SetAllPoints(UIParent)
    g:EnableMouse(false)
    g.lines = {}
    function g:Draw()
        local w, h = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
        local scale = UIParent:GetEffectiveScale() or 1
        local screenH
        if GetPhysicalScreenSize then
            local _, tall = GetPhysicalScreenSize()
            screenH = tall
        end
        local px = (tonumber(screenH) and screenH > 0 and scale > 0) and (768 / screenH / scale) or 1
        local r, gr, bl = C("accent")
        local used = 0
        local function line(upright, offset, centre)
            used = used + 1
            local t = self.lines[used]
            if not t then
                t = self:CreateTexture(nil, "BACKGROUND")
                t:SetTexture(K.WHITE)
                if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
                if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
                self.lines[used] = t
            end
            if centre then t:SetVertexColor(r, gr, bl, 0.6) else t:SetVertexColor(1, 1, 1, 0.13) end
            local at = math.floor(offset / px + 0.5) * px
            t:ClearAllPoints()
            if upright then
                t:SetSize(px, h)
                t:SetPoint("CENTER", self, "CENTER", at, 0)
            else
                t:SetSize(w, px)
                t:SetPoint("CENTER", self, "CENTER", 0, at)
            end
            t:Show()
        end
        for x = GRID_STEP, w / 2, GRID_STEP do line(true, x); line(true, -x) end
        for y = GRID_STEP, h / 2, GRID_STEP do line(false, y); line(false, -y) end
        line(true, 0, true)
        line(false, 0, true)
        for i = used + 1, #self.lines do self.lines[i]:Hide() end
    end
    g:SetScript("OnEvent", function(self) if self:IsShown() then self:Draw() end end)
    g:RegisterEvent("UI_SCALE_CHANGED")
    g:RegisterEvent("DISPLAY_SIZE_CHANGED")
    g:Hide()
    return g
end

function L.showGrid()
    local on = L.active and layoutDB().grid ~= false
    if not on then
        if grid then grid:Hide() end
        return
    end
    grid = grid or buildGrid()
    grid:Show()
    grid:Draw()
end

function L.putAway(m)
    m.away = true
    m.hover = false
    m:Hide()
    if GameTooltip then GameTooltip:Hide() end
    if selected == m then select(nil) end
    if bar then bar:Paint() end
end

function L.bringBack()
    for _, m in pairs(L.movers) do
        if m.away then
            m.away = nil
            if L.active and ofSet(m) then
                placeMover(m)
                m:Paint()
            end
        end
    end
    if bar then bar:Paint() end
end

local function buildBar()
    local b = CreateFrame("Frame", "FojjiCoreLayoutBar", UIParent)
    b:SetSize(600, 64)
    b:SetPoint("TOPLEFT", 24, -24)
    b:SetFrameStrata("FULLSCREEN_DIALOG")
    b:EnableMouse(true)
    b:SetMovable(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", b.StartMoving)
    b:SetScript("OnDragStop", b.StopMovingOrSizing)
    Addon.FreeWindow(b)
    Surface(b, "frame", 0.97, "border", 1)
    local glyph = Glyph(b, "icon-layout", 16, "accent")
    glyph:SetPoint("TOPLEFT", 12, -13)
    b.title = T(b, 14, "white")
    b.title:SetPoint("LEFT", glyph, "RIGHT", 8, 0)
    b.title:SetText("Edit Positions")
    b.info = T(b, 11, "dim")
    b.info:SetPoint("TOPLEFT", 12, -38)
    b.info:SetPoint("RIGHT", -12, 0)

    local row = CreateFrame("Frame", nil, b)
    row:SetPoint("TOPLEFT", 12, -60)
    row:SetPoint("RIGHT", -12, 0)
    row:SetHeight(48)
    b.row = row
    local function caption(text, x)
        local c = T(row, 11, "dim")
        c:SetPoint("TOPLEFT", x, 0)
        c:SetText(text)
        return c
    end
    local function onField(field)
        return function(v)
            if selected and setField(selected.def.id, field, v, true) then
                refreshMover(selected)
                if field == "limit" then RP:KickSamples() end
            end
        end
    end
    b.sCap = caption("Spacing", 0)
    b.space = W.Stepper(row, -10, 60, 1, onField("space"), "")
    b.space:SetPoint("TOPLEFT", 0, -16)
    b.space:SetWidth(96)
    b.gCap = caption("Growth direction", 104)
    b.grow = W.Dropdown(row, 150, function(self)
        if not selected then return end
        local cur = current(selected.def.id, "grow")
        local entries = {}
        for _, g in ipairs(RP.LAYOUT_GROWTH) do
            local key = g[1]
            entries[#entries + 1] = { text = g[2], selected = cur == key, onClick = function() onField("grow")(key) end }
        end
        K.openMenu(self, entries)
    end)
    b.grow:SetPoint("TOPLEFT", 104, -16)
    b.lCap = caption("Limit", 262)
    b.limit = W.Stepper(row, 1, 12, 1, onField("limit"), "")
    b.limit:SetPoint("TOPLEFT", 262, -16)
    b.limit:SetWidth(96)
    b.resetOne = W.Button(row, "Reset", 80, 28, nil, "icon-reset")
    b.resetOne:SetPoint("TOPRIGHT", 0, -16)
    b.resetOne:SetScript("OnClick", function()
        if selected then RP:ResetLayoutAnchor(selected.def.id); refreshMover(selected) end
    end)
    Tip(b.resetOne, "Reset", "This anchor goes back to the pack's layout (what you changed since in /wa stays).")

    function b:Info()
        local m = selected
        local id = m and m.def.id
        local data = id and auraData(id)
        if not data then
            if L.set == "class" then
                self.info:SetText("Drag a box to move that anchor. Right-click puts it back.")
            else
                self.info:SetText("Drag to move. Click to adjust spacing, growth and limits. Right-click to reset.")
            end
            row:Hide()
            self:SetHeight(64)
            return
        end
        self.info:SetText(Addon.Tr("%s - drag it, or nudge it with the arrow keys (SHIFT: 10)."):format("|cFFffffff" .. Addon.Tr(m.def.name) .. "|r"))
        local own = m.def.class and true or false
        local hasRow = not own or RP:HasLayoutOverride(id)
        row:SetShown(hasRow)
        self:SetHeight(hasRow and 64 + 56 or 64)
        local dynamic = data.regionType == "dynamicgroup" and not own
        for _, w in ipairs({ self.space, self.sCap, self.grow, self.gCap }) do w:SetShown(dynamic) end
        if dynamic then
            self.space:SetValue(tonumber(data.space) or 0)
            local name = data.grow or "?"
            for _, g in ipairs(RP.LAYOUT_GROWTH) do if g[1] == data.grow then name = g[2] end end
            self.grow:SetText(name)
        end
        local limit = not own and current(id, "limit") or nil
        self.limit:SetShown(limit ~= nil)
        self.lCap:SetShown(limit ~= nil)
        if limit then self.limit:SetValue(limit) end
        self.resetOne:SetShown(RP:HasLayoutOverride(id))
    end

    local done = W.Button(b, "Done", 76, 24, "primary")
    done:SetPoint("TOPRIGHT", -10, -9)
    done:SetScript("OnClick", function() RP:ExitLayout() end)
    local samples = W.Button(b, "Samples", 92, 24, nil, "icon-eye")
    samples:SetPoint("RIGHT", done, "LEFT", -6, 0)
    samples:SetScript("OnClick", function()
        if L.ticker then RP:StopSamples() else RP:StartSamples(L.pack) end
        b:Paint()
    end)
    Tip(samples, "Samples", "Show / hide the sample alerts, bars and debuffs (played by the Raid Pack Anchors pack with your settings).")
    local lines = W.Button(b, "Grid", 70, 24, nil, "gui-grid")
    lines:SetScript("OnClick", function()
        local db = layoutDB()
        if db.grid == false then db.grid = nil else db.grid = false end
        L.showGrid()
        b:Paint()
    end)
    local back = W.Button(b, "Show hidden", 118, 24, nil, "icon-eye")
    back:SetScript("OnClick", function() L.bringBack() end)
    function b:Paint()
        samples:SetShown(L.set ~= "class")
        samples.fcOpen = L.ticker and true or nil
        samples:Paint(samples:IsMouseOver())
        local any = false
        for _, m in pairs(L.movers) do if m.away and ofSet(m) then any = true end end
        lines.fcOpen = layoutDB().grid ~= false or nil
        lines:Paint(lines:IsMouseOver())
        lines:ClearAllPoints()
        lines:SetPoint("RIGHT", samples:IsShown() and samples or done, "LEFT", -6, 0)
        back:SetShown(any)
        back:ClearAllPoints()
        back:SetPoint("RIGHT", lines, "LEFT", -6, 0)
    end
    b:EnableKeyboard(true)
    b:SetPropagateKeyboardInput(true)
    b:SetScript("OnKeyDown", function(self, key)
        if restricted() then return end
        local step = IsShiftKeyDown() and 10 or 1
        local d = ({ UP = { 0, step }, DOWN = { 0, -step }, LEFT = { -step, 0 }, RIGHT = { step, 0 } })[key]
        if key == "ESCAPE" then
            self:SetPropagateKeyboardInput(false)
            RP:ExitLayout()
            return
        end
        if d and selected then
            self:SetPropagateKeyboardInput(false)
            moveBy(selected, d[1], d[2])
        else
            self:SetPropagateKeyboardInput(true)
        end
    end)
    b:SetScript("OnKeyUp", function(self) if not restricted() then self:SetPropagateKeyboardInput(true) end end)
    b:Hide()
    return b
end

function RP:InLayout() return L.active and true or false end

local function underWindow(on)
    for _, m in pairs(L.movers) do
        m:SetFrameStrata(on and "HIGH" or "DIALOG")
        if m.tag then m.tag:SetFrameStrata(on and "HIGH" or "FULLSCREEN_DIALOG") end
    end
    if bar then bar:SetFrameStrata(on and "HIGH" or "FULLSCREEN_DIALOG") end
end
Addon.OnOptionsShown = function(shown)
    if L.active then underWindow(shown) end
    if shown then RP:FollowAnchors() end
end

local function classAnchors()
    local list = {}
    local displays = Addon.AuraSaved and Addon.AuraSaved.displays or (ForeverAurasSaved and ForeverAurasSaved.displays)
    for id, data in pairs(displays or {}) do
        if type(id) == "string" and not RAID_IDS[id] and id:find("^Fojji Anchors %- ") and id:find("[Class]", 1, true)
            and type(data) == "table" and data.controlledChildren and #data.controlledChildren > 0 then
            local name = id:gsub("^Fojji Anchors %- ", ""):gsub("%s*%[Class%]", "")
            list[#list + 1] = { id = id, name = name, w = 40, h = 40, class = true }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function RP:HasAnchors(set)
    if not (api and api.GetData) then return false end
    if set == "class" then return #classAnchors() > 0 end
    return (auraData(ANCHOR_ROOT) or auraData(ANCHORS[1].id)) ~= nil
end

function RP:EnterLayout(pack, set, returnTo)
    if restricted() then
        say("Positions can't be changed in combat.")
        return false
    end
    set = set == "class" and "class" or "raid"
    local defs = ANCHORS
    if set == "class" then
        defs = classAnchors()
        if #defs == 0 then
            say("No class anchors were found.")
            return false
        end
    elseif not auraData(ANCHOR_ROOT) and not auraData(ANCHORS[1].id) then
        say("Import the |cFFfbff6dFojji - Raid Pack Anchors [Forever]|r aura first: it holds where everything shows.")
        return false
    end
    if L.active then self:ExitLayout(true) end
    self:ReapplyLayout()
    if L.viewPack then self:StopView() end
    L.pack = pack
    L.set = set
    L.active = true
    bar = bar or buildBar()
    for _, m in pairs(L.movers) do m.away = nil end
    local missing = {}
    for _, def in ipairs(defs) do
        if auraData(def.id) then
            local m = L.movers[def.id] or makeMover(def)
            L.movers[def.id] = m
            placeMover(m)
            m:Paint()
        elseif def.id:find("Debuffs", 1, true) then
            missing[#missing + 1] = def.name
        end
    end
    if #missing > 0 then
        say(Addon.Tr("Your Fojji - Raid Pack Anchors aura has no %s row yet: import its latest version."):format(table.concat(missing, " / ")))
    end
    selected = nil
    L.reopen = false
    L.returnTo = returnTo or "raidpacks"
    if FojjiCore.ToggleOptions and Addon.OptionsShown and Addon.OptionsShown() then
        L.reopen = true
        FojjiCore:ToggleOptions()
    end
    underWindow(Addon.OptionsShown and Addon.OptionsShown() or false)
    bar:Show()
    bar:Info()
    if set == "raid" then self:StartSamples(pack) else L.classSamples(true) end
    bar:Paint()
    L.showGrid()
    return true
end

function RP:ExitLayout(quiet)
    self:StopSamples()
    L.classSamples(false)
    if not L.active then return end
    L.active = false
    L.showGrid()
    for _, m in pairs(L.movers) do
        m:StopMovingOrSizing()
        m:Hide()
    end
    selected = nil
    if bar then
        bar:Hide()
        C_Timer.After(0, function() if not InCombatLockdown() then bar:SetPropagateKeyboardInput(true) end end)
    end
    if L.reopen and not quiet and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions(L.returnTo or "raidpacks") end
end

local function resumeLayout()
    L.resumeQueued = nil
    if RP.switchTimer then return end
    if L.reapplyPending then RP:ReapplyLayout()
    elseif L.followPending then RP:FollowAnchors() end
    if L.stylePending then RP:ReapplyStyle() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_DISABLED")
f:RegisterEvent("ENCOUNTER_START")
f:RegisterEvent("LOADING_SCREEN_ENABLED")
f:RegisterEvent("PLAYER_LEAVING_WORLD")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        RP:ClearSavedSizes()
        if api and api.Add and hooksecurefunc and not L.hooked then
            L.hooked = true
            local watched = {}
            for _, def in ipairs(ANCHORS) do watched[def.id] = true end
            hooksecurefunc(api, "Add", function(data)
                if type(data) == "table" and (watched[data.id] or layoutDB().anchors[data.id]) then
                    if api.IsImporting and api.IsImporting() then L.imported = true end
                    L.queueFollow()
                end
            end)
        end
        C_Timer.After(4, function() RP:ReapplyLayout() end)
        C_Timer.After(6, function() RP:ReapplyStyle() end)
    elseif event == "PLAYER_REGEN_ENABLED" then
        if not L.resumeQueued and (L.reapplyPending or L.followPending or L.stylePending) then
            L.resumeQueued = true
            C_Timer.After(2, resumeLayout)
        end
    else
        if L.viewPack then RP:StopView() end
        if L.timerPack then RP:StopTimerPreview() end
        if L.active or L.ticker then RP:ExitLayout(event ~= "PLAYER_REGEN_DISABLED") end
    end
end)
