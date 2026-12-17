local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end

-- What is known about the match in progress. Everything here is read from the client: the map's points
-- of interest, the score widgets, the scoreboard and the battleground's own announcements. Nothing is sent.
local M = {}
BG.Match = M
local Ask, plain, Lower, Other = BG.Ask, BG.Plain, BG.Lower, BG.Other

local S
function M.State() return S end

function M.New(def, mapID, preview)
    S = {
        def = def, key = def.key, mapID = mapID, preview = preview or nil, at = GetTime(),
        nodes = {}, list = {}, byPoi = {}, score = {}, caps = { A = 0, H = 0 }, pace = { A = {}, H = {} },
        flags = {}, friends = {}, enemies = {}, who = {}, generals = {}, firstRead = true,
    }
    for _, n in ipairs(def.nodes) do
        local nd = { def = n, key = n.key, name = n.name, tag = n.tag, kind = n.kind, x = n.x, y = n.y, owner = n.owner, home = n.owner }
        S.nodes[n.key] = nd
        S.list[#S.list + 1] = nd
    end
    if def.flag == "two" then S.flags.A, S.flags.H = { state = "home" }, { state = "home" }
    elseif def.flag == "one" then S.flags.M = { state = "home" } end
    if def.flagHome then
        local nd = { key = "flag", name = def.flagHome.name, tag = "Flag", kind = "flag", x = def.flagHome.x, y = def.flagHome.y }
        S.nodes.flag = nd
        S.list[#S.list + 1] = nd
    end
    S.foes = {}
    BG.state = S
    return S
end
function M.Clear() S = nil BG.state = nil end

local function learned(kind) return BG.Cfg().learned[kind] end

---------------------------------------------------------------- objectives
function M.CaptureTime()
    return tonumber(learned("capture")[S.key]) or S.def.capture or 60
end

-- by: the attacking side (nil when the client only says "contested"). left: seconds the client reports.
function M.Assault(nd, by, now, left, exact)
    local same = nd.assault == by and nd.ends ~= nil
    nd.assault, nd.contested = by, true
    if nd.kind ~= "gy" and nd.kind ~= "tower" then nd.owner = nil end
    local total = M.CaptureTime()
    if type(left) == "number" and left > 0 then
        nd.ends, nd.loose = now + left, nil
        if not same then nd.began, nd.exact = nil, nil end
    elseif not same then
        nd.ends, nd.began, nd.exact = now + total, now, exact or nil
        -- seen mid-capture (joined late, or a reload): the real end is some time before this
        nd.loose = (S.firstRead and not exact) or nil
    elseif exact and nd.loose then
        nd.ends, nd.began, nd.exact, nd.loose = now + total, now, true, nil
    end
    nd.total = total
    M.dirty = true
end

function M.Hold(nd, side, now, exact)
    if nd.destroyed then return end
    if nd.kind == "tower" and side and nd.home and side ~= nd.home then return M.Burn(nd, side) end
    if nd.assault and nd.assault == side and nd.began and nd.exact and exact then
        local took, want = now - nd.began, S.def.capture or 60
        if took > want * 0.7 and took < want * 1.4 then
            local t = learned("capture")
            t[S.key] = math.floor(((t[S.key] or took) * 0.5 + took * 0.5) * 10 + 0.5) / 10
        end
    end
    nd.owner, nd.assault, nd.contested, nd.ends, nd.began, nd.loose, nd.exact = side, nil, nil, nil, nil, nil, nil
    M.dirty = true
end

function M.Burn(nd, by)
    nd.destroyed, nd.by = true, by or nd.assault or Other(nd.home)
    nd.owner, nd.assault, nd.contested, nd.ends, nd.began, nd.loose = nil, nil, nil, nil, nil, nil
    M.dirty = true
end

function M.Neutral(nd)
    if nd.owner or nd.assault or nd.contested then M.dirty = true end
    nd.owner, nd.assault, nd.contested, nd.ends, nd.began, nd.loose = nil, nil, nil, nil, nil, nil
end

-- Bases a side draws points from; an attacked base pays nobody.
function M.Held(side)
    local n = 0
    for _, nd in ipairs(S.list) do
        if nd.kind == "base" and nd.owner == side and not nd.assault then n = n + 1 end
    end
    return n
end
function M.Count(side, kind)
    local n = 0
    for _, nd in ipairs(S.list) do
        if nd.kind == kind and not nd.destroyed and (nd.owner == side) then n = n + 1 end
    end
    return n
end

-- A capture clock that ran out with no word from the client: the attacker has it.
function M.Expire(now)
    for _, nd in ipairs(S.list) do
        if nd.assault and nd.ends and now > nd.ends + 4 and not S.preview then
            if nd.kind == "tower" then M.Burn(nd, nd.assault) else M.Hold(nd, nd.assault, now) end
        elseif nd.contested and not nd.assault and nd.ends and now > nd.ends + 4 then
            nd.ends = nil
            M.dirty = true
        end
    end
end

local function wholeWord(low, word)
    local from = 1
    while true do
        local a, b = low:find(word, from, true)
        if not a then return false end
        local before, after = low:sub(a - 1, a - 1), low:sub(b + 1, b + 1)
        if not before:match("[%w\128-\255]") and not after:match("[%w\128-\255]") then return true end
        from = a + 1
    end
end

local function nodeNamed(low)
    local best, len
    for _, nd in ipairs(S.list) do
        if nd.kind ~= "flag" and nd.kind ~= "home" then
            local name = nd.name:lower()
            if #name > (len or 0) and wholeWord(low, name) then best, len = nd, #name end
            -- what the announcements call it, when that isn't its name ("the mine")
            local said = nd.def and nd.def.said
            if said and #said > (len or 0) and wholeWord(low, said) then best, len = nd, #said end
        end
    end
    return best
end

local function xy(info)
    local p = info.position
    if type(p) ~= "table" then return nil end
    local x, y
    if type(p.GetXY) == "function" then x, y = Ask(p.GetXY, p) else x, y = p.x, p.y end
    if type(x) == "number" and type(y) == "number" and plain(y) and x > 0 and x < 1 and y > 0 and y < 1 then return x, y end
    return nil
end

local function nodeFor(id, info)
    local nd = S.byPoi[id]
    if nd then return nd end
    local low = Lower(info.name)
    if low ~= "" then
        for _, c in ipairs(S.list) do
            if c.name:lower() == low then nd = c break end
        end
        nd = nd or nodeNamed(low)
    end
    local x, y = xy(info)
    if not nd and x and low == "" then
        local near
        for _, c in ipairs(S.list) do
            local d = (c.x - x) ^ 2 + (c.y - y) ^ 2
            if d < 0.0002 and (not near or d < near) then nd, near = c, d end
        end
    end
    if not nd and S.def.other and x and low ~= "" then
        local idx = tonumber(plain(info.textureIndex) and info.textureIndex or nil)
        if (idx and BG.POI[idx]) or Lower(info.description) ~= "" then
            nd = { key = "poi" .. id, name = info.name, tag = info.name, kind = "base", x = x, y = y }
            S.nodes[nd.key] = nd
            S.list[#S.list + 1] = nd
        end
    end
    if nd then S.byPoi[id] = nd end
    return nd
end

function M.ReadNodes(now)
    if not S or S.preview then return end
    local api = C_AreaPoiInfo
    if not (api and S.mapID) then return end
    local ids = Ask(api.GetAreaPOIForMap, S.mapID)
    if type(ids) ~= "table" then return end
    local any
    for _, id in ipairs(ids) do
        local info = Ask(api.GetAreaPOIInfo, S.mapID, id)
        if type(info) == "table" then
            local nd = nodeFor(id, info)
            local x, y = xy(info)
            if nd and x and (math.abs(nd.x - x) > 0.002 or math.abs(nd.y - y) > 0.002) then nd.x, nd.y, M.moved = x, y, true end
            if nd and nd.kind ~= "flag" and nd.kind ~= "home" then
                any = true
                local st = {}
                local idx = plain(info.textureIndex) and tonumber(info.textureIndex) or nil
                if idx and BG.POI[idx] then st = BG.POI[idx] end
                local desc = Lower(info.description)
                if desc ~= "" then
                    local a, h = desc:find("alliance", 1, true), desc:find("horde", 1, true)
                    local side = (a and not h and "A") or (h and not a and "H") or nil
                    if desc:find("destroyed", 1, true) then st = { destroyed = true }
                    elseif desc:find("conflict", 1, true) or desc:find("contested", 1, true) then st = { assault = st.assault, contested = true }
                    elseif desc:find("controlled", 1, true) and side then st = { owner = side }
                    elseif desc:find("neutral", 1, true) or desc:find("uncontrolled", 1, true) then st = { neutral = true } end
                end
                if st.destroyed then
                    if not nd.destroyed then M.Burn(nd) end
                elseif st.assault or st.contested then
                    local by = st.assault or nd.assault or Other(nd.owner)
                    local left = Ask(api.GetAreaPOISecondsLeft, id)
                    M.Assault(nd, by, now, type(left) == "number" and left > 0 and left or nil)
                elseif st.owner then
                    if nd.owner ~= st.owner or nd.assault or nd.contested then M.Hold(nd, st.owner, now) end
                elseif st.neutral then
                    M.Neutral(nd)
                end
            end
        end
    end
    if any then S.firstRead = nil end
end

---------------------------------------------------------------- score and the prediction
local function widgetType(name, fallback)
    local e = Enum and Enum.UIWidgetVisualizationType
    local v = type(e) == "table" and rawget(e, name)
    return type(v) == "number" and v or fallback
end

local function num(v) return plain(v) and tonumber(v) or nil end

function M.Rate(side, held)
    local t = learned("pace")[S.key]
    local r = t and tonumber(t[held])
    if r then return r end
    return S.def.pace and S.def.pace[held] or nil
end

local function tick(side, score, now)
    local p = S.pace[side]
    local held = M.Held(side)
    if p.held ~= held then p.held, p.heldAt = held, now end
    if p.score and score > p.score and p.tickAt and (p.heldAt or 0) <= p.tickAt and held > 0 then
        local rate = (score - p.score) / math.max(0.2, now - p.tickAt)
        if rate > 0.05 and rate < 80 then
            p.samples = p.samples or {}
            local list = p.samples[held] or {}
            p.samples[held] = list
            list[#list + 1] = rate
            if #list > 7 then table.remove(list, 1) end
            if #list >= 3 then
                local sorted = { unpack(list) }
                table.sort(sorted)
                local all = learned("pace")
                all[S.key] = all[S.key] or {}
                all[S.key][held] = math.floor(sorted[math.ceil(#sorted / 2)] * 1000 + 0.5) / 1000
            end
        end
    end
    if p.score ~= score then
        if p.score and score > p.score then p.tickAt = now end
        p.score = score
        if score > 0 then S.begun = true end
        M.dirty = true
    end
    S.score[side] = score
end

function M.ReadScore(now)
    if not S or S.preview then return end
    local W = C_UIWidgetManager
    local set = W and Ask(W.GetTopCenterWidgetSetID)
    local list = set and Ask(W.GetAllWidgetsBySetID, set)
    if type(list) ~= "table" then return end
    local DOUBLE, TEXT, BAR = widgetType("DoubleStatusBar", 3), widgetType("IconAndText", 0), widgetType("StatusBar", 2)
    local singles = {}
    for i, w in ipairs(list) do
        if type(w) == "table" and plain(w.widgetID) and plain(w.widgetType) then
            if w.widgetType == DOUBLE then
                local info = Ask(W.GetDoubleStatusBarWidgetVisualizationInfo, w.widgetID)
                local a, h = type(info) == "table" and num(info.leftBarValue), type(info) == "table" and num(info.rightBarValue)
                if a and h then
                    local max = num(info.leftBarMax)
                    if S.def.goalFromBar and max and max >= 100 then S.goal = max end
                    tick("A", a, now) tick("H", h, now)
                    return
                end
            elseif w.widgetType == TEXT then
                local info = Ask(W.GetIconAndTextWidgetVisualizationInfo, w.widgetID)
                local text = type(info) == "table" and plain(info.text) and type(info.text) == "string" and info.text or nil
                local score, max = (text or ""):match("(%d+)%s*/%s*(%d+)")
                if score then singles[#singles + 1] = { score = tonumber(score), max = tonumber(max), order = num(w.orderIndex) or i, i = i } end
            elseif w.widgetType == BAR then
                local info = Ask(W.GetStatusBarWidgetVisualizationInfo, w.widgetID)
                local v = type(info) == "table" and num(info.barValue)
                if v then singles[#singles + 1] = { score = v, max = num(info.barMax), order = num(w.orderIndex) or i, i = i } end
            end
        end
    end
    if #singles >= 2 then
        table.sort(singles, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.i < b.i end)
        if S.def.goalFromBar and singles[1].max and singles[1].max >= 100 then S.goal = singles[1].max end
        tick("A", singles[1].score, now) tick("H", singles[2].score, now)
    end
end

function M.Goal() return S.goal or S.def.goal end

-- Who gets to the goal first if nothing else changes, counting the captures already running: each one
-- hands its base to the attacker when its clock ends. Returns nil while there is nothing to go on.
function M.Predict(now)
    local def = S.def
    local goal = M.Goal()
    if not (def.predict and goal and S.score.A and S.score.H) then return nil end
    local s = { A = S.score.A, H = S.score.H }
    if s.A >= goal or s.H >= goal then
        local side = s.A >= s.H and "A" or "H"
        return { side = side, left = 0, A = s.A, H = s.H, goal = goal, done = true }
    end
    local held = { A = M.Held("A"), H = M.Held("H") }
    local due = {}
    for _, nd in ipairs(S.list) do
        if nd.kind == "base" and nd.assault and nd.ends then due[#due + 1] = { at = math.max(now, nd.ends), side = nd.assault } end
    end
    table.sort(due, function(a, b) return a.at < b.at end)
    local t, i = now, 1
    for _ = 1, #due + 1 do
        local rA, rH = M.Rate("A", held.A) or 0, M.Rate("H", held.H) or 0
        local tA = rA > 0 and (goal - s.A) / rA or math.huge
        local tH = rH > 0 and (goal - s.H) / rH or math.huge
        local win = math.min(tA, tH)
        local nextAt = due[i] and due[i].at or math.huge
        if win == math.huge and nextAt == math.huge then return nil end
        if t + win <= nextAt then
            local side = tA <= tH and "A" or "H"
            local out = { side = side, left = t + win - now, goal = goal }
            local step = def.key == "AB" and 10 or 1
            local function final(x, r) return math.min(goal - 1, math.floor((x + r * win) / step) * step) end
            out.A = side == "A" and goal or final(s.A, rA)
            out.H = side == "H" and goal or final(s.H, rH)
            -- how many bases the side that is behind would need to hold from now on to turn it round
            local lose, total = Other(side), 0
            for _, nd in ipairs(S.list) do if nd.kind == "base" then total = total + 1 end end
            for n = 1, total do
                local mine, theirs = M.Rate(lose, n) or 0, M.Rate(side, total - n) or 0
                local tm = mine > 0 and (goal - S.score[lose]) / mine or math.huge
                local tt = theirs > 0 and (goal - S.score[side]) / theirs or math.huge
                if tm < tt then out.need = n break end
            end
            return out
        end
        s.A, s.H = s.A + rA * (nextAt - t), s.H + rH * (nextAt - t)
        t = nextAt
        held[due[i].side] = held[due[i].side] + 1
        i = i + 1
    end
    return nil
end

---------------------------------------------------------------- the scoreboard
function M.ReadRoster()
    if not S or S.preview then return end
    local n = Ask(GetNumBattlefieldScores) or 0
    if type(n) ~= "number" or n < 1 then return end
    local mine = BG.MySide()
    local friends, enemies, who = {}, {}, {}
    for i = 1, n do
        local e
        local info = C_PvP and Ask(C_PvP.GetScoreInfo, i)
        if type(info) == "table" then
            e = { name = info.name, faction = info.faction, class = info.classToken, kb = num(info.killingBlows), hk = num(info.honorableKills),
                deaths = num(info.deaths), honour = num(info.honorGained), damage = num(info.damageDone), healing = num(info.healingDone) }
        else
            local name, kb, hk, deaths, honour, faction, _, _, _, class, damage, healing = Ask(GetBattlefieldScore, i)
            if name then e = { name = name, faction = faction, class = class, kb = num(kb), hk = num(hk), deaths = num(deaths), honour = num(honour),
                damage = num(damage), healing = num(healing) } end
        end
        local key = e and BG.NameKey(e.name)
        if key and plain(e.faction) and (e.faction == 0 or e.faction == 1) then
            e.key, e.side = key, e.faction == 0 and "H" or "A"
            e.class = plain(e.class) and e.class or nil
            who[key] = e
            if e.side == mine then friends[#friends + 1] = e else enemies[#enemies + 1] = e end
            if BG.UnitIs("player", key) then S.me = e end
        end
    end
    S.friends, S.enemies, S.who = friends, enemies, who
    S.foes = {}
    for _, e in ipairs(enemies) do S.foes[e.key] = e end
    S.rosterAt = GetTime()
    M.rosterDirty = true
end

-- The player a line names: the longest scoreboard name found in it as a whole word.
local function playerIn(low)
    local best, len
    for key, e in pairs(S.who) do
        if #key > (len or 1) and wholeWord(low, key) then best, len = e, #key end
    end
    return best
end

---------------------------------------------------------------- flags
local function setFlag(f, state, e, name, side)
    f.state = state
    f.name = state == "held" and ((e and e.name) or name) or nil
    f.key = f.name and BG.NameKey(f.name) or nil
    f.side = state == "held" and ((e and e.side) or side) or nil
    f.class = state == "held" and e and e.class or nil
    f.since = GetTime()
    M.dirty, M.rosterDirty = true, true
end
M.SetFlag = setFlag

function M.FlagTime()
    return tonumber(learned("flagReset")[S.key]) or S.def.flagReset or 20, learned("flagReset")[S.key] ~= nil
end

-- The flag a named enemy or friend is carrying, if any.
function M.CarriedBy(key)
    if not (S and key) then return nil end
    for id, f in pairs(S.flags) do
        if f.state == "held" and f.key == key then return f, id end
    end
    return nil
end

local function flagLine(low, side, raw, now)
    local def = S.def
    local e = playerIn(low)
    local name = not e and (raw:match("by ([^!%.]+)") or raw:match("^(%S+) has ") or raw:match("^(%S+) captured")) or nil
    local actor = (e and e.side) or side
    if BG.Says(low, "reset") and not BG.Says(low, "pickup") then
        for _, f in pairs(S.flags) do setFlag(f, "home") end
        if S.flagCapAt and def.flag == "two" then
            local took = now - S.flagCapAt
            if took >= 4 and took <= 90 then learned("flagReset")[S.key] = math.floor(took + 0.5) end
        end
        S.flagCapAt, S.flagBackAt = nil, nil
        return true
    end
    if BG.Says(low, "capture") then
        if actor then S.caps[actor] = S.caps[actor] + 1 end
        for _, f in pairs(S.flags) do setFlag(f, "away") end
        S.flagCapAt = now
        S.flagBackAt = now + M.FlagTime()
        S.begun = true
        return true
    end
    if BG.Says(low, "pickup") then
        local f = def.flag == "one" and S.flags.M or (actor and S.flags[Other(actor)])
        if f then setFlag(f, "held", e, name, actor) end
        S.flagBackAt, S.begun = nil, true
        return true
    end
    local named = (low:find("alliance flag", 1, true) and "A") or (low:find("horde flag", 1, true) and "H") or nil
    if BG.Says(low, "back") then
        local f = def.flag == "one" and S.flags.M or S.flags[named or actor or ""]
        if f then setFlag(f, "home") end
        return true
    end
    if BG.Says(low, "drop") then
        local f = def.flag == "one" and S.flags.M or nil
        local key = (e and e.key) or BG.NameKey(name)
        if not f and key then f = M.CarriedBy(key) end
        f = f or S.flags[named or side or ""]
        if f then setFlag(f, "down") end
        return true
    end
    return false
end

---------------------------------------------------------------- announcements
-- side: the faction the line was announced for ("A", "H" or nil for a neutral or yelled line).
function M.Line(side, msg, now)
    if not S or S.preview or type(msg) ~= "string" or not plain(msg) then return end
    local low = msg:lower()
    local told = (low:find("alliance", 1, true) and not low:find("horde", 1, true) and "A")
        or (low:find("horde", 1, true) and not low:find("alliance", 1, true) and "H") or nil
    local nd = nodeNamed(low)
    if nd then
        local by = side or told
        if BG.Says(low, "assault") then
            if by then M.Assault(nd, by, now, nil, true) end
        elseif BG.Says(low, "burn") then M.Burn(nd, by)
        elseif BG.Says(low, "defend") or BG.Says(low, "taken") then
            if by then M.Hold(nd, by, now, true) end
        end
        S.begun = true
        M.readSoon = true
        return
    end
    if S.def.flag and flagLine(low, side, msg, now) then return end
    if BG.Says(low, "begun") then
        S.begun, S.startAt = true, nil
        M.dirty = true
        return
    end
    if not S.begun then
        local n = tonumber(low:match("(%d+)"))
        local secs
        if n and low:find("minute", 1, true) then secs = n * 60
        elseif n and low:find("second", 1, true) then secs = n
        elseif n and (n == 1 or n == 2) then secs = n * 60
        elseif n and n >= 10 and n <= 120 then secs = n
        elseif low:find("one minute", 1, true) then secs = 60 end
        if secs then M.StartsIn(secs, now) end
    end
end

function M.StartsIn(secs, now, total)
    if not S or S.begun then return end
    S.startAt = now + secs
    S.startTotal = math.max(secs, total or 0, S.startTotal or 0)
    M.dirty = true
end

---------------------------------------------------------------- the end of the match
function M.Winner()
    local w = Ask(GetBattlefieldWinner)
    if w == 0 then return "H" elseif w == 1 then return "A" elseif type(w) == "number" then return "draw" end
    return nil
end

-- A flag carrier the client shows as a unit of its own, for when the announcements can't be read.
function M.SeenCarrier(key, side)
    if not (S and S.def.flag and key) or M.CarriedBy(key) then return end
    local e = S.who[key]
    if not e then return end
    local f = S.def.flag == "one" and S.flags.M or S.flags[BG.Other(e.side)]
    if f and f.state ~= "held" then setFlag(f, "held", e) end
end

function M.Duration(now)
    local d = C_PvP and Ask(C_PvP.GetActiveMatchDuration)
    if type(d) == "number" and d > 0 then return d end
    d = Ask(GetBattlefieldInstanceRunTime)
    if type(d) == "number" and d > 0 then return d / 1000 end
    return (now or GetTime()) - S.at
end

function M.Scores(st)
    st = st or S
    if st.def.style == "flags" then return st.score.A or st.caps.A, st.score.H or st.caps.H end
    return st.score.A, st.score.H
end

function M.Finish(now)
    if not S or S.preview or S.over then return end
    local w = M.Winner()
    if not w then return end
    M.ReadRoster()
    M.ReadScore(now)
    S.over = { winner = w, at = now }
    S.overDuration = M.Duration(now)
    M.dirty = true
    if BG.Log then BG.Log.Record(S) end
end
