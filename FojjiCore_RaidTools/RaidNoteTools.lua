local Addon = FojjiCoreNS
local RN = Addon and Addon.RaidNote
if not RN then return end

local fold, trim, nameKey = RN.Fold, RN.Trim, RN.NameKey

local function bossMod()
    local bw, dbm = rawget(_G, "BigWigsLoader"), rawget(_G, "DBM")
    return type(bw) == "table" or type(dbm) == "table"
end

local OPTION_FORM = { p = "p2", pg = "pg2" }

function RN.Check(text)
    local raw, lines = RN.Scan(text)
    local out, seen = {}, {}
    local function add(t, message)
        local key = message .. t.line
        if seen[key] then return end
        seen[key] = true
        out[#out + 1] = { line = t.line, text = message }
    end
    local grouped = RN.InGroup()
    local members = {}
    for _, m in ipairs(RN.Group.members) do members[m.key] = m end
    local lastP, timerLine, timers, phases, inPlayers = 0, 0, false, false, {}
    for i, t in ipairs(raw) do if t.k == "close" and t.close == "p" then lastP = i end end
    local mod = bossMod()
    for i, t in ipairs(raw) do
        local tag = t.tag and "{" .. t.tag .. "}" or ""
        if #tag > 34 then tag = tag:sub(1, 31):gsub("[\192-\255][\128-\191]*$", "") .. "...}" end
        local low = fold(t.tag or "")
        if t.k == "gone" and t.unknown then
            local g = low:match("^!?g:(%d+)$")
            if low:find("^time:") then add(t, tag .. ": " .. Addon.Tr("a timer needs a number, such as {time:1:30}"))
            elseif g then add(t, Addon.Tr("%s is not a group. Groups are written %s"):format(tag, "{g" .. g .. "}"))
            elseif low:find("^!([htd])$") then add(t, tag .. ": " .. Addon.Tr("there is no \"not\" for roles"))
            elseif low:find("^spell:%d") or low:find("^icon:") or low:find("^time:%d") or low == "self" or low == "everyone" then add(t, Addon.Tr("%s only works in lower case"):format(tag))
            elseif low:find("^!z:") or low:find("^!e:") then add(t, tag .. ": " .. Addon.Tr("there is no \"not\" for zones and fights"))
            else add(t, Addon.Tr("%s is not known and is not shown"):format(tag)) end
        elseif t.k == "icon" then
            if t.pword and i < lastP then add(t, Addon.Tr("%s hides text for MRT users before a {/p}"):format(tag))
            elseif t.loose then add(t, tag .. ": " .. Addon.Tr("MRT users only see it in lower case"))
            elseif t.class then
                local own = (LOCALIZED_CLASS_NAMES_MALE or {})[t.class]
                if t.tag ~= own then add(t, tag .. ": " .. Addon.Tr("MRT users do not see this class icon")) end
            end
        elseif t.k == "open" then
            if not t.closed then add(t, Addon.Tr("%s has no %s. Everyone sees the text"):format(tag, RN.CLOSE_WORD[t.close]))
            elseif t.kind == "p" then inPlayers[#inPlayers + 1] = t end
            if t.list and #t.list == 0 then add(t, Addon.Tr("%s is empty. Everyone sees the text"):format(tag)) end
            if t.list and t.list.spaced and (t.kind == "p" or t.kind == "c" or t.kind == "race") then add(t, tag .. ": " .. Addon.Tr("MRT users need the list without spaces after the commas")) end
            if t.kind == "p" then
                for _, name in ipairs(t.list) do
                    local key = nameKey(name)
                    if key and grouped and not members[key] then
                        local hit
                        for _, m in ipairs(RN.Group.members) do if m.first == key then hit = hit and "" or m.name end end
                        if hit and hit ~= "" then add(t, name .. ": " .. Addon.Tr("MRT users need the whole name, %s"):format(hit))
                        elseif hit then add(t, name .. ": " .. Addon.Tr("more than one player has this first name"))
                        else add(t, Addon.Tr("%s is not in the group"):format(name)) end
                    end
                end
            elseif t.kind == "c" or t.kind == "u" then
                for _, w in ipairs(t.list) do
                    if not RN.CLASS_WORDS[w] then add(t, Addon.Tr("%s is not a class"):format(w))
                    elseif w == "8" then add(t, tag .. ": " .. Addon.Tr("MRT takes 8 for shaman. Write mage")) end
                end
            elseif t.kind == "e" then
                for _, w in ipairs(t.list) do if not tonumber(w) then add(t, tag .. ": " .. Addon.Tr("MRT users only see it with the encounter number")) end end
            elseif t.kind == "race" then
                for _, w in ipairs(t.list) do if w == "undead" or w == "night elf" then add(t, tag .. ": " .. Addon.Tr("MRT users need %s"):format(w == "undead" and "scourge" or "nightelf")) end end
            elseif t.kind == "log" then add(t, tag .. ": " .. Addon.Tr("combat events cannot be read on Forever"))
            elseif t.kind == "phase" or t.kind == "pg" then
                if t.closed then
                    phases = phases or t
                    for _, p in ipairs(inPlayers) do if not p.over then add(t, Addon.Tr("%s inside {p:...}: MRT users see too much"):format(tag)) break end end
                end
            end
        elseif t.k == "close" then
            if t.opener then t.opener.over = true else add(t, Addon.Tr("%s has no beginning"):format(tag)) end
        elseif t.k == "timer" then
            timers = true
            if timerLine == t.line then add(t, "Two timers in one line: only the last one counts") end
            timerLine = t.line
            local s = t.start
            if t.twice then add(t, tag .. ": " .. Addon.Tr("only one start per timer"))
            elseif s and s.kind == "log" then add(t, tag .. ": " .. Addon.Tr("combat events cannot start a clock on Forever"))
            elseif s and OPTION_FORM[s.kind] and not mod then add(t, tag .. ": " .. Addon.Tr("needs BigWigs or DBM")) end
            if t.unknown then add(t, tag .. ": " .. Addon.Tr("%s is not a timer option"):format(t.unknown)) end
            if t.spaced then add(t, tag .. ": " .. Addon.Tr("MRT users need the options without spaces"))
            elseif t.caps then add(t, tag .. ": " .. Addon.Tr("MRT users need %s in lower case"):format(t.caps)) end
        end
    end
    if phases and timers and not mod then add(phases, "No boss mod is loaded, so nobody announces phases here") end
    table.sort(out, function(a, b) return a.line < b.line end)
    if #text > RN.MAX_SEND then table.insert(out, 1, { line = lines, text = "Too long to send", bad = true })
    elseif #text > RN.WARN_SEND then out[#out + 1] = { line = lines, text = "Long note: the raid gets it after a few seconds" } end
    return out
end

local function copy(t)
    local o = {}
    for k, v in pairs(t) do o[k] = v end
    return o
end

function RN.PreviewContext(who, phase)
    local ctx = copy(RN.Context())
    ctx.preview = true
    if who and who.member then
        local m = who.member
        local spec = FojjiCore.GetSpec and FojjiCore.GetSpec(m.name)
        if m.key ~= nameKey(RN.MyName()) then
            ctx.me, ctx.race, ctx.raceName = m, nil, nil
            ctx.roles = RN.RolesFor(spec, m.tank)
        end
    elseif who and who.class then
        ctx.me = { class = who.class, group = 0, hex = RN.ClassHex(who.class) }
        ctx.race, ctx.raceName = nil, nil
        ctx.roles = who.role and { [who.role] = true } or nil
        ctx.alone = true
    end
    if phase then ctx.fight = { phase = phase, stage = tonumber(phase) or 1, phaseAt = {}, stageAt = {}, named = {}, known = true } end
    return ctx
end

function RN.Phases(doc)
    local out, seen = {}, {}
    local function add(v)
        if v and not seen[v] and #out < 6 then seen[v] = true out[#out + 1] = v end
    end
    for _, t in ipairs(doc.tokens) do
        for _, b in ipairs(t.cond or {}) do
            if b.kind == "phase" then add(b.phase) elseif b.kind == "pg" then add(tostring(b.stage)) end
        end
    end
    table.sort(out, function(a, b)
        local x, y = tonumber(a), tonumber(b)
        if x and y then return x < y end
        if x or y then return x ~= nil end
        return a < b
    end)
    if #out > 0 and not seen["1"] then table.insert(out, 1, "1") end
    return out
end

RN.SPELLS = {
    { "WARRIOR", 871, 12975, 1161, 355, 6554 }, { "PALADIN", 10278, 19752, 10310, 642, 4987 }, { "HUNTER", 19801, 5384, 14311 },
    { "ROGUE", 1769, 1857, 1725 }, { "PRIEST", 10060, 6346, 10890, 988, 552 }, { "SHAMAN", 10414, 8143, 16190, 16188 },
    { "MAGE", 2139, 475, 11958, 12051 }, { "WARLOCK", 20765, 18647, 6215 }, { "DRUID", 29166, 20748, 9863, 2782, 5209 },
}

local function spellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end
RN.SpellName = spellName

function RN.MapNote(note)
    local AM = Addon.Assignments
    local b = AM and (note.boss or note.bossName) and RN.FindBoss(note.boss, note.bossName)
    local plan = b and AM:Plan(b.source, b.boss)
    local text = plan and plan.note
    return type(text) == "string" and text ~= "" and RN.Clean(text, RN.MAX_SEND) or nil
end

local function routeLabel(value)
    return trim(RN.Clean(value, 80):gsub("[|{}\n]", " "))
end

function RN.RouteEntries(note)
    local DJ, out = Addon.DJ, {}
    if not (DJ and DJ.db and DJ.db.routes and DJ.Routes and DJ.Raids and note) then return out end
    local b = RN.FindBoss(note.boss, note.bossName)
    if not b then return out end
    for _, raid in ipairs(DJ.Raids) do
        if raid.name == b.raid or raid.aka == b.raid then
            local floors = {}
            for _, floor in ipairs(raid.floors) do floors[floor[1]] = floor[2] end
            for _, route in ipairs(DJ.Routes.ForChart(raid)) do
                local title = routeLabel(route.name)
                local lines, last = { title ~= "" and title or raid.name }
                local function point(p, marker)
                    local floor = floors[p.m]
                    if not floor then return end
                    local label = routeLabel(p.label)
                    if label == "" and not marker then return end
                    if last ~= floor then
                        lines[#lines + 1] = floor
                        last = floor
                    end
                    local symbol = marker and ("{" .. RN.MARKS[marker] .. "} ") or ""
                    lines[#lines + 1] = ("%s%s%.1f, %.1f"):format(symbol, label ~= "" and label .. "  " or "", p.x * 100, p.y * 100)
                end
                for _, p in ipairs(route.points) do point(p) end
                for _, p in ipairs(route.marks) do
                    local def = DJ.Routes.MarkByKey[p.k]
                    point(p, def and def.raid)
                end
                if #lines > 1 then out[#out + 1] = { name = lines[1], text = table.concat(lines, "\n") } end
            end
            break
        end
    end
    return out
end

local function people(e) return table.concat(e.who or {}, ", ") end
function RN.PlanLines(note)
    local CD = Addon.CDAssign
    local plan = CD and CD.active
    if not plan or not plan.list or #plan.list == 0 then return nil end
    local pick = plan.list
    if note and (note.boss or note.bossName) then
        local b = RN.FindBoss(note.boss, note.bossName)
        local id = note.boss or b and b.encounter
        local keys = id and CD:BossKeys(id) or {}
        if b and b.boss.packBoss then keys[#keys + 1] = b.boss.packBoss end
        if #keys == 0 then return nil end
        pick = {}
        for _, e in ipairs(plan.list) do
            local k = e.k:upper()
            for _, key in ipairs(keys) do
                local prefix = key:upper()
                if k == prefix or k:find(prefix .. "_", 1, true) == 1 then
                    pick[#pick + 1] = e
                    break
                end
            end
        end
        if #pick == 0 then return nil end
    end
    local timed, rest = {}, {}
    for i, e in ipairs(pick) do
        local tail = e.spell and (" {spell:%d}"):format(e.spell) or ""
        if e.text and e.text ~= "" then tail = tail .. " " .. e.text end
        if e.kind == "time" then
            local k = e.k:upper()
            local phase = k:match("_P(%d+)$") or k:match("_PHASE_?(%d+)$")
            if phase or k:find("ENC_START$") or k:find("PULL$") then
                timed[#timed + 1] = { phase = tonumber(phase) or 0, at = e.time or 0, i = i,
                    text = ("{time:%s%s}%s%s"):format(RN.Clock(e.time or 0), phase and ",p" .. phase or "", people(e), tail) }
            else
                rest[#rest + 1] = ("%s %s: %s%s"):format(k:match("_(.+)$") or k, table.concat(e.counts or {}, ","), people(e), tail)
            end
        elseif e.kind == "interrupt" then rest[#rest + 1] = ("Interrupt %s: %s%s"):format(table.concat(e.counts or {}, ","), people(e), tail)
        elseif e.kind == "note" then rest[#rest + 1] = people(e) .. ":" .. tail
        elseif e.pct then rest[#rest + 1] = ("%d%%: %s%s"):format(e.pct, people(e), tail) end
    end
    table.sort(timed, function(a, b)
        if a.phase ~= b.phase then return a.phase < b.phase end
        if a.at ~= b.at then return a.at < b.at end
        return a.i < b.i
    end)
    local out = {}
    for _, e in ipairs(timed) do out[#out + 1] = e.text end
    for _, e in ipairs(rest) do out[#out + 1] = (e:gsub("  +", " ")) end
    return table.concat(out, "\n")
end

function RN.NameText(m, coloured)
    if coloured and m.hex then return "||cff" .. m.hex .. m.name .. "||r" end
    return m.name
end

function RN.DraftRows()
    local groups, order = {}, {}
    for i, e in ipairs(RN.Drafts()) do
        local b, rank = nil, 9000
        if e.boss or e.bossName then
            b, rank = RN.FindBoss(e.boss, e.bossName)
            rank = rank or 8000
        end
        local raid = b and b.raid or e.raid or "Other"
        local g = groups[raid]
        if not g then
            g = { name = raid, rank = rank, rows = {} }
            groups[raid] = g
            order[#order + 1] = g
        end
        g.rank = math.min(g.rank, rank)
        g.rows[#g.rows + 1] = { note = e, rank = rank, i = i }
    end
    table.sort(order, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
    for _, g in ipairs(order) do table.sort(g.rows, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.i < b.i end) end
    return order
end

local function press(note)
    local ok, why = RN.Send(note)
    if not ok then RN.Say(why .. ".")
    elseif why == "waiting" then RN.Say("The note will be sent after the fight.") end
end

function RN.SendEntries()
    local out = {}
    local can, why = RN.CanSend()
    local groups = RN.DraftRows()
    local here = fold(GetInstanceInfo() or "")
    local only
    for _, g in ipairs(groups) do if fold(g.name) == here then only = g end end
    for _, g in ipairs(only and { only } or groups) do
        out[#out + 1] = { text = g.name, header = true }
        for _, r in ipairs(g.rows) do
            local note = r.note
            local title, boss = RN.DraftTitle(note), RN.BossLabel(note)
            out[#out + 1] = { text = title, tag = boss ~= title and boss or nil, disabled = not can or (note.text or "") == "", onClick = function() press(note) end }
        end
    end
    local main = RN.DB().main
    if RN.CanResend() then
        if #out > 0 then out[#out + 1] = { text = "On screen", header = true } end
        out[#out + 1] = { text = "Send again", tag = RN.DraftTitle(main), disabled = not can, onClick = function() press(main) end }
    end
    if #out == 0 then out[1] = { text = "No drafts yet", disabled = true } end
    if not can then table.insert(out, 1, { text = why, disabled = true }) end
    out[#out + 1] = { text = "Open the editor", onClick = function() RN.Open() end }
    return out
end

function RN.SendMenu(anchor)
    local K = Addon.UIKit
    if K and K.openMenu then K.openMenu(anchor, RN.SendEntries(), 250) end
end

function RN.Open()
    if not (FojjiCore and FojjiCore.ToggleOptions) then return end
    local win = _G.FojjiCoreOptionsFrame
    if win and win:IsShown() and Addon.RaidNotePage and Addon.RaidNotePage.frame:IsVisible() then return end
    FojjiCore:ToggleOptions("raidnote")
end

if Addon.Keybinds and Addon.Keybinds.Register then
    Addon.Keybinds.Register({ id = "raidNote", label = "Raid Note", group = "Windows", groupOrder = 1, order = 50, run = function() RN.Open() end })
    Addon.Keybinds.Register({ id = "raidNoteShow", label = "Show or hide the raid note", group = "Tools", groupOrder = 2, order = 45,
        run = function() RN.Set("on", not RN.DB().on) end })
end
