local _, Addon = ...

local Perf = {}
Addon.Perf = Perf

-- counters restart with the game, so snapshots are only compared within one session
local SESSION = ("%d-%d"):format(time(), math.random(1, 99999))

local function addons()
    local list = {}
    local num = (C_AddOns and C_AddOns.GetNumAddOns or GetNumAddOns)()
    local info = C_AddOns and C_AddOns.GetAddOnInfo or GetAddOnInfo
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    for i = 1, num do
        local name = info(i)
        if type(name) == "string" and name:find("^FojjiCore") and loaded(name) then list[#list + 1] = name end
    end
    table.sort(list)
    return list
end

local P, M
local function profiler()
    P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    return P and P.GetAddOnMetric and M and (not P.IsEnabled or P.IsEnabled()) and true or false
end

local function metric(name, m)
    if not (P and m) then return nil end
    local ok, v = pcall(P.GetAddOnMetric, name, m)
    if not ok or (issecretvalue and issecretvalue(v)) then return nil end
    return tonumber(v)
end

function Perf.Snapshot(label)
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    local snap = { label = label, t = time(), at = GetTime(), rows = {}, session = SESSION }
    local cpuOld = not profiler() and GetAddOnCPUUsage and GetCVar and GetCVar("scriptProfile") == "1"
    if cpuOld and UpdateAddOnCPUUsage then pcall(UpdateAddOnCPUUsage) end
    snap.source = profiler() and "profiler" or (cpuOld and "scriptProfile" or "memory only")
    for _, name in ipairs(addons()) do
        local r = { name = name }
        r.mem = GetAddOnMemoryUsage and GetAddOnMemoryUsage(name) or 0
        if profiler() then
            r.recent = metric(name, M.RecentAverageTime)
            r.session = metric(name, M.SessionAverageTime)
            r.peak = metric(name, M.PeakTime)
            r.encounter = metric(name, M.EncounterAverageTime)
            r.over5 = metric(name, M.CountTimeOver5Ms)
            r.over10 = metric(name, M.CountTimeOver10Ms)
        elseif cpuOld then
            r.cpu = GetAddOnCPUUsage(name)
        end
        snap.rows[#snap.rows + 1] = r
    end
    return snap
end

local function f(v, fmt) return v and (fmt or "%.3f"):format(v) or "-" end

local function render(snap, prev)
    local lines = {}
    lines[#lines + 1] = ("== %s  (%s, %s)"):format(snap.label or "now", date("%H:%M:%S", snap.t), snap.source)
    local before = {}
    if prev and prev.session ~= snap.session then
        prev = nil
        lines[#lines + 1] = "(new game session: no change shown from the snapshot before)"
    end
    for _, r in ipairs(prev and prev.rows or {}) do before[r.name] = r end
    if snap.source == "profiler" then
        lines[#lines + 1] = "addon                      recent ms  session ms   peak ms   frames>5ms  frames>10ms   memory KB"
        for _, r in ipairs(snap.rows) do
            local b = before[r.name]
            local d5 = r.over5 and b and b.over5 and (" (+%d)"):format(r.over5 - b.over5) or ""
            local d10 = r.over10 and b and b.over10 and (" (+%d)"):format(r.over10 - b.over10) or ""
            lines[#lines + 1] = ("%-26s %9s  %10s  %8s  %9s%s  %9s%s  %10.0f"):format(r.name, f(r.recent), f(r.session), f(r.peak),
                f(r.over5, "%d"), d5, f(r.over10, "%d"), d10, r.mem or 0)
        end
    elseif snap.source == "scriptProfile" then
        lines[#lines + 1] = "addon                      cpu ms (total)   since last   memory KB"
        for _, r in ipairs(snap.rows) do
            local b = before[r.name]
            lines[#lines + 1] = ("%-26s %14.1f  %11s  %10.0f"):format(r.name, r.cpu or 0, (b and b.cpu and r.cpu) and ("%.1f"):format(r.cpu - b.cpu) or "-", r.mem or 0)
        end
    else
        lines[#lines + 1] = "No CPU numbers on this client unless script profiling is on: /console scriptProfile 1, then /reload (turn it off after, it slows the game)."
        lines[#lines + 1] = "addon                       memory KB"
        for _, r in ipairs(snap.rows) do lines[#lines + 1] = ("%-26s %10.0f"):format(r.name, r.mem or 0) end
    end
    return table.concat(lines, "\n")
end

local function log()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.perfLog = FojjiCoreDB.perfLog or {}
    return FojjiCoreDB.perfLog
end

local function show(title, text)
    local K = Addon.UIKit
    if K and K.CopyBox then K.CopyBox(title, text, nil, true) else print(text) end
end

-- /fc perf trace: times the parts that run when you switch pages and tabs, and says in chat
-- which ones took long enough to feel (8 ms or more). Off again with the same command.
function Perf.Time(label, fn, ...)
    if not (Perf.tracing and debugprofilestop) then return fn(...) end
    local t = debugprofilestop()
    local a, b, c = fn(...)
    local ms = debugprofilestop() - t
    if ms >= 8 then Addon.Print(("|cffffd100%s|r took %d ms"):format(label, ms)) end
    return a, b, c
end

-- With tracing on: shows a frame and says how much is on it (frames, textures and texts), and the
-- biggest parts inside it, since showing a lot of them at once is slow on its own
function Perf.Dissect(label, frame, fn, ...)
    if not (Perf.tracing and debugprofilestop and frame and frame.GetChildren) then return fn(...) end
    local function weigh(f)
        local n, r = 1, f.GetNumRegions and (f:GetNumRegions() or 0) or 0
        for _, c in ipairs({ f:GetChildren() }) do
            if c:IsShown() then local cn, cr = weigh(c) n, r = n + cn, r + cr end
        end
        return n, r
    end
    local count, regions = weigh(frame)
    local parts = {}
    local function top(f, depth)
        for _, c in ipairs({ f:GetChildren() }) do
            if c:IsShown() then
                local n, r = weigh(c)
                if n >= 40 then
                    parts[#parts + 1] = { tostring(c.GetDebugName and c:GetDebugName() or "?"):gsub("^.-([^%.]+%.[^%.]+)$", "%1"), n, r }
                    if depth < 3 then top(c, depth + 1) end
                end
            end
        end
    end
    top(frame, 1)
    local t = debugprofilestop()
    local a, b2, c = fn(...)
    local total = debugprofilestop() - t
    Addon.Print(("%s: %d ms, %d frames, %d textures/texts"):format(label, total, count, regions))
    table.sort(parts, function(x, y) return x[2] > y[2] end)
    for i = 1, math.min(6, #parts) do Addon.Print(("   %s: %d frames, %d textures/texts"):format(parts[i][1], parts[i][2], parts[i][3])) end
    return a, b2, c
end

-- /fc perf data: roughly how much memory each part of the saved data takes once it's loaded, and how
-- many texts, textures and borders the windows have made. Each string and table is counted once.
local function weighData(root)
    local seen = {}
    local function weigh(v)
        local tv = type(v)
        if tv == "string" then
            if seen[v] then return 0 end
            seen[v] = true
            return 24 + #v
        elseif tv ~= "table" then
            return 0
        end
        if seen[v] then return 0 end
        seen[v] = true
        local bytes, array, hash = 56, #v, 0
        for k, x in pairs(v) do
            if not (type(k) == "number" and k >= 1 and k <= array and k % 1 == 0) then hash = hash + 1 end
            bytes = bytes + weigh(k) + weigh(x)
        end
        local slots = 0
        if hash > 0 then slots = 1 while slots < hash do slots = slots * 2 end end
        return bytes + array * 16 + slots * 40
    end
    local rows, total = {}, 0
    for k, v in pairs(root) do
        local b = weigh(k) + weigh(v)
        total = total + b
        if type(v) == "table" then rows[#rows + 1] = { tostring(k), b } end
    end
    table.sort(rows, function(a, b) return a[2] > b[2] end)
    return rows, total
end
-- part: nothing for the whole of the saved data, or a path into it such as "dungeonJournal.chars"
function Perf.Data(part)
    local lines = {}
    local root = type(FojjiCoreDB) == "table" and FojjiCoreDB or {}
    local name = "saved data"
    for key in tostring(part or ""):gmatch("[^%.]+") do
        local nxt = root[key]
        if nxt == nil then nxt = root[tonumber(key) or key] end
        if type(nxt) ~= "table" then return ("Nothing saved under \"%s\"."):format(part) end
        root, name = nxt, part
    end
    local rows, total = weighData(root)
    lines[#lines + 1] = ("== %s, about %.1f MB in all"):format(name, total / 1048576)
    lines[#lines + 1] = "part                             KB"
    for i = 1, math.min(30, #rows) do lines[#lines + 1] = ("%-28s %8.0f"):format(rows[i][1], rows[i][2] / 1024) end
    local K = Addon.UIKit
    if K and K.Counts then
        local c = K.Counts()
        lines[#lines + 1] = ""
        lines[#lines + 1] = "== made by the windows"
        lines[#lines + 1] = ("texts %d, flat textures %d, borders %d, icons %d, buttons %d, other painters %d"):format(
            c.texts, c.solids, c.borders, c.glyphs, c.painted, c.painters)
    end
    if collectgarbage then lines[#lines + 1] = ("all addons together: %.1f MB"):format(collectgarbage("count") / 1024) end
    return table.concat(lines, "\n")
end

-- /fc perf combat: after each fight, says in chat how much memory each part gained while it lasted.
-- Memory that is made and thrown away in a fight is what the game has to clear up afterwards.
-- Nothing is watched until the command turns it on, and it is off again after a /reload.
local combat
local function combatRead(into)
    if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
    for i = 1, #combat.names do
        local name = combat.names[i]
        into[name] = GetAddOnMemoryUsage and GetAddOnMemoryUsage(name) or 0
    end
    return collectgarbage and collectgarbage("count") or 0
end
local function combatEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        combat.all = combatRead(combat.before)
        combat.at = GetTime()
        return
    end
    if not combat.at then return end
    local allNow = combatRead(combat.after)
    local secs = math.max(1, GetTime() - combat.at)
    combat.at = nil
    local total, parts = 0, {}
    for i = 1, #combat.names do
        local name = combat.names[i]
        local grew = (combat.after[name] or 0) - (combat.before[name] or 0)
        total = total + grew
        if math.abs(grew) >= 1 then
            local short = name == "FojjiCore" and "Core" or name:gsub("^FojjiCore_", "")
            parts[#parts + 1] = ("%s %+d"):format(short, grew)
        end
    end
    local length = secs >= 60 and ("%dm %02ds"):format(secs / 60, secs % 60) or ("%ds"):format(secs)
    Addon.Print(("Fight of %s: FojjiCore memory %+d KB (%.1f KB a second). All addons together %+d KB."):format(length, total, total / secs, allNow - combat.all))
    if #parts > 0 then Addon.Print(table.concat(parts, ", ") .. " KB") end
    if total < 0 then Addon.Print("The game cleared memory during this fight, so it shows less than was made.") end
end
function Perf.Combat()
    if combat and combat.on then
        combat.on = false
        combat.frame:UnregisterAllEvents()
        Addon.Print("Fight memory reports off.")
        return
    end
    if not combat then
        combat = { before = {}, after = {}, frame = CreateFrame("Frame") }
        combat.frame:SetScript("OnEvent", combatEvent)
    end
    combat.on, combat.at, combat.names = true, nil, addons()
    combat.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    combat.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    Addon.Print("Fight memory reports on: after each fight, chat says how much memory FojjiCore gained during it.")
end

function Perf.Slash(rest)
    rest = (rest or ""):match("^%s*(.-)%s*$")
    local word = rest:lower()
    if word == "combat" then
        Perf.Combat()
        return
    end
    if word == "data" or word:find("^data%s") then
        show("FojjiCore saved data", Perf.Data(rest:match("^%S+%s+(%S+)")))
        return
    end
    if word == "trace" then
        Perf.tracing = not Perf.tracing
        Addon.Print(Perf.tracing and "Timing on: open the pages that feel slow, then send what it says here. /fc perf trace again to stop."
            or "Timing off.")
        return
    end
    if word == "clear" then
        FojjiCoreDB.perfLog = nil
        Addon.Print("Performance snapshots cleared.")
        return
    end
    if word == "log" then
        local list, out = log(), {}
        for i, snap in ipairs(list) do out[#out + 1] = render(snap, list[i - 1]) end
        show("FojjiCore performance log", #out > 0 and table.concat(out, "\n\n") or "No snapshots yet: /fc perf <label>")
        return
    end
    local snap = Perf.Snapshot(rest ~= "" and rest or nil)
    if rest ~= "" then
        local list = log()
        list[#list + 1] = snap
        while #list > 30 do table.remove(list, 1) end
        Addon.Print(("Snapshot \"%s\" kept (%d). /fc perf log shows them all."):format(rest, #list))
        return
    end
    local list = log()
    show("FojjiCore performance", render(snap, list[#list]))
end
