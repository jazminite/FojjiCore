local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RC = { people = {}, order = {} }
Addon.ReadyCheck = RC

local RL, DATA = Addon.RaidLead, Addon.ReadyData
local PREFIX = "LibDRBLT"
local PER_FRAME, CLOSE_AFTER, WORN = 8, 5, 30

local people, order = RC.people, RC.order
local queue, queued, byUnit, answers = {}, {}, {}, {}
local asked, foreign, closing, settle, rebuild, soon, again
local lastTold, lastAsked = -10, -10

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) or false end
local function readable(v) if secret(v) then return nil end return v end
local function locked() return InCombatLockdown and InCombatLockdown() or false end
local function busy()
    return locked() or IsEncounterInProgress and readable(IsEncounterInProgress()) == true or false
end
local function chatLocked()
    local fn = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not fn then return false end
    local on = fn()
    return secret(on) or on and true or false
end
local function cfg()
    local d = RL.DB()
    d.ready = d.ready or { show = "lead", durability = true }
    return d.ready
end
RC.Cfg = cfg
local function changed() if RC.OnChange then RC.OnChange() end end

local known
local function consumables(again)
    if known and (known.complete or not again) then return known end
    known = { spells = {}, names = {}, complete = true }
    local spellOf = C_Item and C_Item.GetItemSpell or GetItemSpell
    local load = C_Item and C_Item.RequestLoadItemDataByID
    local cached = C_Item and C_Item.IsItemDataCachedByID
    local exists = C_Item and C_Item.DoesItemExistByID
    for kind, list in pairs({ flask = DATA.flasks, elixir = DATA.elixirs }) do
        for id, english in pairs(list) do
            local ok, name, spell
            if spellOf then ok, name, spell = pcall(spellOf, id) end
            name, spell = ok and readable(name) or nil, ok and readable(spell) or nil
            if type(spell) == "number" then known.spells[spell] = kind
            elseif type(name) == "string" then known.names[name] = kind
            else
                known.names[english] = kind
                if not (exists and exists(id) == false) and not (cached and cached(id)) then
                    known.complete = false
                    if load then pcall(load, id) end
                end
            end
        end
    end
    return known
end

local function spellName(id)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    return readable(name)
end
local buffs
local function buffList()
    if buffs then return buffs end
    local list = {}
    for i, b in ipairs(DATA.buffs) do
        local out = { key = b.key, class = b.class, mana = b.mana, talent = b.talent, names = {} }
        for _, id in ipairs(b.spells) do
            local name = spellName(id)
            if name then out.names[name] = true out.name = out.name or name end
        end
        out.name = b.name or out.name or b.key
        out.icon = C_Spell and C_Spell.GetSpellTexture and readable(C_Spell.GetSpellTexture(b.spells[1])) or 134400
        list[i] = out
    end
    local food = {}
    for _, id in ipairs(DATA.food.spells) do
        local name = spellName(id)
        if name then food[name] = true end
    end
    buffs = { list = list, food = food }
    return buffs
end
RC.Buffs = function() return buffList().list end

local function aurasHidden()
    local fn = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if not fn then return false end
    local ok, on = pcall(fn)
    return not ok or secret(on) or on and true or false
end

local function remember(p, kind, name, icon)
    if not (type(icon) == "number" and icon > 0 or type(icon) == "string" and icon ~= "") then icon = nil end
    p[kind] = name
    if kind == "food" then p.foodIcon = icon return end
    local list = p.drinks
    if not list then list = {} p.drinks = list end
    for i = 1, #list, 2 do
        if list[i] == name then
            if icon then list[i + 1] = icon end
            return
        end
    end
    if kind == "flask" and #list > 0 then
        table.insert(list, 1, icon or false)
        table.insert(list, 1, name)
    else
        list[#list + 1] = name
        list[#list + 1] = icon or false
    end
end

local function read(p)
    p.foodIcon = nil
    if p.drinks then wipe(p.drinks) end
    p.food, p.flask, p.elixir, p.unknown = nil, nil, nil, nil
    p.has = p.has or {}
    wipe(p.has)
    local unit = p.unit
    if not p.online then return end
    local seen = UnitIsVisible and UnitIsVisible(unit)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get or locked() or aurasHidden() or secret(seen) or seen == false then
        p.unknown = true
        return
    end
    local use, group = consumables(), buffList()
    for i = 1, 60 do
        local ok, aura = pcall(get, unit, i, "HELPFUL")
        if not ok or secret(aura) then p.unknown = true return end
        if not aura then break end
        local name, icon, spell = aura.name, aura.icon, aura.spellId
        if secret(name) or secret(icon) or secret(spell) then
            p.unknown = true
        elseif type(name) == "string" then
            local kind = use.spells[spell or 0] or use.names[name]
            if icon == DATA.food.icon or group.food[name] then remember(p, "food", name, icon)
            elseif kind then remember(p, kind, name, icon)
            else
                for _, b in ipairs(group.list) do
                    if b.names[name] then p.has[b.key] = name end
                end
            end
        end
    end
end

local function durability()
    if not GetInventoryItemDurability then return end
    local now, full, broken = 0, 0, 0
    for slot = 1, 18 do
        local a, b = GetInventoryItemDurability(slot)
        a, b = readable(a), readable(b)
        if a and b and b > 0 then
            now, full = now + a, full + b
            if a == 0 then broken = broken + 1 end
        end
    end
    if full == 0 then return 100, 0 end
    return math.floor(now / full * 100), broken
end
RC.Durability = durability

local function send(text)
    local fn = C_ChatInfo and C_ChatInfo.SendAddonMessage
    if fn and IsInGroup() and not chatLocked() then pcall(fn, PREFIX, text, IsInRaid() and "RAID" or "PARTY") end
end

local function tell()
    if foreign or cfg().durability == false or GetTime() - lastTold < 4 then return end
    lastTold = GetTime()
    C_Timer.After(0.2 + math.random() * 1.3, function()
        if locked() then return end
        local percent, broken = durability()
        if percent then send(percent .. "," .. broken) end
    end)
end

local function judge()
    local tally = { total = #order, ready = 0, food = 0, flask = 0, seen = 0, classes = {}, given = {} }
    for _, p in ipairs(order) do
        if p.online then tally.classes[p.class] = true end
        if p.online and not p.unknown and p.read then
            tally.seen = tally.seen + 1
            if p.food then tally.food = tally.food + 1 end
            if p.flask or p.elixir then tally.flask = tally.flask + 1 end
            for key in pairs(p.has) do tally.given[key] = true end
        end
    end
    tally.wantFood = tally.food > 0 and tally.food * 4 >= tally.seen
    tally.wantFlask = RC.sure and tally.flask > 0 and tally.flask * 4 >= tally.seen
    tally.buffs = {}
    for _, b in ipairs(buffList().list) do
        if tally.given[b.key] or tally.classes[b.class] and not b.talent then tally.buffs[#tally.buffs + 1] = b end
    end
    tally.waiting = 0
    tally.buffChecked, tally.buffFull = 0, 0
    for _, p in ipairs(order) do
        p.lacks = p.lacks or {}
        wipe(p.lacks)
        p.buffChecked = nil
        local bad = p.answer == "no" or p.answer == "away" or not p.online
        if p.answer == "wait" then tally.waiting = tally.waiting + 1 end
        if p.online and p.read and not p.unknown then
            for _, b in ipairs(tally.buffs) do
                if not b.mana or not DATA.noMana[p.class] then
                    p.buffChecked = true
                    if not p.has[b.key] then p.lacks[#p.lacks + 1] = b end
                end
            end
            if p.buffChecked then
                tally.buffChecked = tally.buffChecked + 1
                if #p.lacks == 0 then tally.buffFull = tally.buffFull + 1 end
            end
            if #p.lacks > 0 or tally.wantFood and not p.food or tally.wantFlask and not (p.flask or p.elixir) then bad = true end
        end
        p.repair = p.percent and (p.percent < WORN or p.broken > 0) or false
        if p.repair then bad = true end
        p.bad = bad
        if not bad and (not asked or p.answer == "yes") then tally.ready = tally.ready + 1 end
    end
    RC.tally = tally
    return tally
end
RC.Judge = judge

local function roster()
    local old = {}
    for _, p in ipairs(order) do old[p.key] = p end
    wipe(order)
    wipe(people)
    wipe(byUnit)
    local count = GetNumGroupMembers()
    for i = 1, count do
        local name, rank, group, _, _, class, _, online = GetRaidRosterInfo(i)
        name, class = readable(name), readable(class)
        if type(name) == "string" and name ~= "" then
            local unit = "raid" .. i
            local whole = RL.WholeName(unit)
            local key = RL.Flat(whole)
            local p = old[key] or { key = key, answer = RC.ends and "wait" or nil }
            local on = readable(online) ~= false
            if p.online ~= on or p.unit ~= unit then p.read = nil end
            p.unit, p.name, p.class, p.group = unit, whole, class or "", readable(group) or 0
            p.answer = answers[key] or p.answer
            answers[key] = nil
            p.online = on
            p.me = readable(UnitIsUnit(unit, "player")) and true or false
            order[#order + 1] = p
            people[key] = p
            byUnit[unit] = p
        end
    end
    if count == 0 or #order < count then
        for key, p in pairs(old) do
            if not people[key] and not answers[key] then answers[key] = p.answer end
        end
    else
        wipe(answers)
    end
    table.sort(order, function(a, b)
        if a.group ~= b.group then return a.group < b.group end
        return a.name < b.name
    end)
end

local function byName(sender)
    local p = people[RL.Flat(sender)]
    if p then return p end
    local hit
    for _, q in ipairs(order) do
        if RL.SameChar(q.name, sender) then
            if hit then return end
            hit = q
        end
    end
    return hit
end

local function stopTimer(t) if t then t:Cancel() end end

local function finish()
    stopTimer(soon)
    soon = nil
    stopTimer(closing)
    closing = nil
    local t = judge()
    changed()
    if not asked or #queue > 0 or t.total == 0 or t.ready ~= t.total or t.total ~= GetNumGroupMembers() then return end
    closing = C_Timer.NewTimer(CLOSE_AFTER, function()
        closing = nil
        if rebuild or soon or settle or #queue > 0 then return end
        if RC.Hovered and RC.Hovered() then finish() return end
        RC.Close()
    end)
end

local function finishSoon()
    soon = soon or C_Timer.NewTimer(0.1, function() soon = nil finish() end)
end

local worker = CreateFrame("Frame")
worker:Hide()
worker:SetScript("OnUpdate", function(self)
    for _ = 1, PER_FRAME do
        local p = table.remove(queue, 1)
        if not p then break end
        queued[p] = nil
        read(p)
        p.read = true
    end
    if #queue == 0 then
        self:Hide()
        finish()
    end
end)
local function enqueue(p)
    if queued[p] then return end
    queued[p] = true
    queue[#queue + 1] = p
    worker:Show()
end

local events = CreateFrame("Frame")
local dirty = {}
local function flush()
    settle = nil
    for p in pairs(dirty) do enqueue(p) end
    wipe(dirty)
end
local function queueRoster()
    if rebuild then return end
    rebuild = C_Timer.NewTimer(0.5, function()
        rebuild = nil
        if not IsInRaid() then RC.Close() return end
        roster()
        for _, p in ipairs(order) do if not p.read then enqueue(p) end end
        if #queue == 0 then finish() end
    end)
end
local function raidUnit(unit)
    if byUnit[unit] or unit:match("^raid%d+$") then return unit end
    for i = 1, GetNumGroupMembers() do
        local u = "raid" .. i
        if readable(UnitIsUnit(u, unit)) then return u end
    end
end
events:SetScript("OnEvent", function(_, event, unit, ready)
    if event == "PLAYER_REGEN_DISABLED" or event == "ENCOUNTER_START" then
        RC.Close()
    elseif event == "UNIT_AURA" then
        if secret(unit) or type(unit) ~= "string" then return end
        local p = byUnit[unit]
        if not p then return end
        dirty[p] = true
        settle = settle or C_Timer.NewTimer(0.5, flush)
    elseif event == "READY_CHECK_CONFIRM" then
        if not asked then return end
        unit, ready = readable(unit), readable(ready)
        if type(unit) ~= "string" or ready == nil then return end
        unit = raidUnit(unit)
        if not unit then return end
        local answer = ready and "yes" or "no"
        local p = byUnit[unit]
        if rebuild or not p or readable(UnitName(unit)) ~= p.name then
            local key = RL.Flat(RL.WholeName(unit))
            if key == "" then return end
            if not p or p.key ~= key then queueRoster() end
            p = people[key]
            if not p then answers[key] = answer return end
        end
        if p.answer == answer then return end
        p.answer = answer
        finishSoon()
    elseif event == "READY_CHECK_FINISHED" then
        for _, p in ipairs(order) do if p.answer == "wait" then p.answer = "away" end end
        for key, answer in pairs(answers) do if answer == "wait" then answers[key] = "away" end end
        RC.ends = nil
        finish()
    elseif event == "GROUP_ROSTER_UPDATE" or event == "UNIT_CONNECTION" then
        queueRoster()
    end
end)

function RC.Close()
    events:UnregisterAllEvents()
    worker:Hide()
    stopTimer(closing)
    stopTimer(settle)
    stopTimer(rebuild)
    stopTimer(soon)
    stopTimer(again)
    again = nil
    closing, settle, rebuild, soon, asked, RC.ends = nil, nil, nil, nil, nil, nil
    RC.asked = nil
    wipe(queue)
    wipe(queued)
    wipe(byUnit)
    wipe(answers)
    wipe(dirty)
    if RC.Hide then RC.Hide() end
end

local function learn(left)
    again = C_Timer.NewTimer(1, function()
        again = nil
        if locked() then return end
        RC.sure = consumables(true).complete or left <= 1
        for _, p in ipairs(order) do enqueue(p) end
        if not RC.sure then learn(left - 1) end
    end)
end

local function begin(initiator)
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "ENCOUNTER_START", "UNIT_AURA", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED", "GROUP_ROSTER_UPDATE", "UNIT_CONNECTION" }) do events:RegisterEvent(e) end
    wipe(order)
    roster()
    RC.sure = consumables(true).complete
    stopTimer(again)
    again = nil
    if not RC.sure then learn(4) end
    for _, p in ipairs(order) do
        if p.me then p.percent, p.broken = durability() end
        enqueue(p)
    end
    if type(initiator) == "string" then
        local p = byName(initiator)
        if p then p.answer = "yes" end
    end
    judge()
    RC.Show()
end

function RC.Open()
    if not IsInRaid() then Addon.Print("You need to be in a raid.") return end
    if busy() then Addon.Print("The ready check overview is not available in combat.") return end
    if asked and RC.ends then
        RC.Show()
        RC.Refresh()
        return
    end
    RC.Close()
    begin()
    if GetTime() - lastAsked > 4 then
        lastAsked = GetTime()
        send("R")
    end
end

function RC.Refresh()
    if locked() then return end
    for _, p in ipairs(order) do enqueue(p) end
end

local function hasOther()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded and loaded("MRT") and true or false
end
RC.HasOther = hasOther

local function wanted()
    local show = cfg().show
    if show == "never" or hasOther() or not IsInRaid() then return false end
    return show == "all" or Addon.GroupSetups.CanMove()
end

local function start(initiator, seconds)
    tell()
    if busy() or not wanted() then return end
    RC.Close()
    seconds = readable(seconds)
    asked, RC.asked = true, true
    RC.ends = GetTime() + (type(seconds) == "number" and seconds or 30)
    begin(readable(initiator))
end

local function heard(text, sender)
    if text == "R" then tell() return end
    local percent, broken = text:match("^(%d%d?%d?),(%d%d?)$")
    percent, broken = tonumber(percent), tonumber(broken)
    if not percent or percent > 100 or broken > 19 or #order == 0 or not (RC.IsShown and RC.IsShown()) then return end
    local p = byName(sender)
    if not p then return end
    p.percent, p.broken = percent, broken
    finishSoon()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, a, b, channel, sender)
    if event == "CHAT_MSG_ADDON" then
        if secret(a) or a ~= PREFIX or secret(b) or type(b) ~= "string" or #b > 8 then return end
        if secret(sender) or type(sender) ~= "string" or locked() then return end
        if channel == "RAID" or channel == "PARTY" or channel == "INSTANCE_CHAT" then heard(b, sender) end
    elseif event == "READY_CHECK" then
        if not locked() then start(a, b) end
    else
        C_Timer.After(2, function()
            if C_ChatInfo and C_ChatInfo.IsAddonMessagePrefixRegistered then foreign = C_ChatInfo.IsAddonMessagePrefixRegistered(PREFIX) and true or false end
            if not foreign and C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end
            ev:RegisterEvent("CHAT_MSG_ADDON")
            ev:RegisterEvent("READY_CHECK")
        end)
    end
end)

local function first(name) return name:match("^(%S+)") or name end
function RC.Report()
    local count, lists, heads = {}, {}, {}
    for _, p in ipairs(order) do count[first(p.name)] = (count[first(p.name)] or 0) + 1 end
    local function add(head, p)
        if not lists[head] then lists[head] = {} heads[#heads + 1] = head end
        local list = lists[head]
        list[#list + 1] = count[first(p.name)] == 1 and first(p.name) or p.name
    end
    local t = judge()
    for _, p in ipairs(order) do if p.answer == "no" then add("Not ready", p) end end
    for _, p in ipairs(order) do if p.answer == "away" and p.online then add("Away", p) end end
    for _, p in ipairs(order) do if not p.online then add("Offline", p) end end
    local function seen(p) return p.online and p.read and not p.unknown end
    if t.wantFood then for _, p in ipairs(order) do if seen(p) and not p.food then add("No food", p) end end end
    if t.wantFlask then for _, p in ipairs(order) do if seen(p) and not (p.flask or p.elixir) then add("No flask", p) end end end
    for _, b in ipairs(t.buffs) do
        for _, p in ipairs(order) do
            for _, lack in ipairs(p.lacks) do if lack == b then add("No " .. b.name, p) end end
        end
    end
    for _, p in ipairs(order) do if p.repair then add("Repair", p) end end
    if #heads == 0 then return {} end
    for _, limit in ipairs({ 40, 20, 12, 8, 6, 5, 4, 3, 2, 1, 0 }) do
        local lines, line = {}, ""
        for _, head in ipairs(heads) do
            local list = lists[head]
            local names = table.concat(list, ", ", 1, math.min(limit, #list))
            local part
            if limit == 0 then part = head .. ": " .. #list
            elseif #list > limit then part = ("%s: %s +%d"):format(head, names, #list - limit)
            else part = head .. ": " .. names end
            if line ~= "" and #line + #part + 2 > 240 then lines[#lines + 1] = line line = "" end
            line = line == "" and part or line .. "; " .. part
        end
        lines[#lines + 1] = line
        local fits = #lines <= 2
        for _, l in ipairs(lines) do if #l > 250 then fits = false end end
        if fits or limit == 0 then return lines end
    end
end

function RC.Tell()
    if locked() or chatLocked() or not IsInRaid() then return end
    local fn = C_ChatInfo and C_ChatInfo.SendChatMessage or SendChatMessage
    for i, line in ipairs(RC.Report()) do if i <= 2 then fn(line, "RAID") end end
end
