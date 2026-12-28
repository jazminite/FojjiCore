local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not (Brawl and Brawl.Link and Games.Duel and Games.Base) then return end

local FDJ = Games.Base
local Sim, CLASSES, Link, Solo = Brawl.Sim, Brawl.Classes, Brawl.Link, Brawl.Solo
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local Net = {}
Brawl.Net = Net

local KIND, PROTO = "CB", 2
local PINGS, SETUP, IDLE, SETTLE = 8, 20, 90, 2.5
local LEAST, MOST = 4, 18
local WHY = {
    combat = "%s entered combat", version = "%s has another version of FojjiCore", lost = "Lost the connection to %s",
    uneven = "The connection to %s was too uneven", disagree = "The two sides did not agree on the fight", left = "%s left",
    class = "%s is not that class", setup = "Couldn't reach %s", idle = "%s wasn't ready in time",
}
local MINE = { combat = "You entered combat", left = "You left" }
local TOLD = { class = "%s sees you as another class" }
local match, ticker
local duel

local function me() return FDJ.PlayerName() end
local function short(n) return n and Games.Name(n) or "?" end
local function tell(what, ...) if Brawl.UI then Brawl.UI.Heard(what, ...) end end
local function store()
    FojjiCoreDB.brawl = FojjiCoreDB.brawl or {}
    return FojjiCoreDB.brawl
end
function Net.MyClass()
    local _, class = UnitClass("player")
    if FDJ.Secret(class) or not CLASSES[class] then return "WARRIOR" end
    return class
end
function Net.Match() return match end
function Net.Duel() return duel end

local function rules() return ("%d"):format(Brawl.RulesCode()) end
local function readOpts(opts)
    local proto, code, class = tostring(opts):match("^(%d+) (%d+) (%u+)$")
    if not class or not CLASSES[class] then return end
    return tonumber(proto) == PROTO and code == rules(), class
end

local function tally(t, key)
    local e = t[key]
    if type(e) ~= "table" then
        e = { w = 0, l = 0, d = 0 }
        t[key] = e
    end
    return e
end
local function trim(foes)
    local n, oldest, at = 0, nil, nil
    for k, e in pairs(foes) do
        n = n + 1
        if not at or (e.t or 0) < at then oldest, at = k, e.t or 0 end
    end
    if n > 60 then foes[oldest] = nil end
end
function Net.Stats()
    local s = store()
    s.class, s.foes, s.bots = s.class or {}, s.foes or {}, s.bots or {}
    return s
end
function Net.Against(name)
    local k = Games.Key(name)
    return k and Net.Stats().foes[k] or nil
end
local function record(m, outcome)
    if m.practice or outcome == "none" or not FojjiCoreDB then return end
    local s, f = Net.Stats(), outcome == "win" and "w" or outcome == "loss" and "l" or "d"
    if m.solo then
        local e = tally(s.bots, m.level)
        e[f] = e[f] + 1
        return
    end
    local c = tally(s.class, m.mine)
    c[f] = c[f] + 1
    local k = Games.Key(m.foe)
    if k then
        local e = tally(s.foes, k)
        e[f], e.full, e.class, e.t = e[f] + 1, Games.Fuller(e.full, m.foe), m.theirs, time()
        trim(s.foes)
    end
    s.won = (s.won or 0) + (outcome == "win" and 1 or 0)
    if outcome == "win" and Brawl.Board then Brawl.Board:Submit(s.won) end
end

local guard = CreateFrame("Frame")
guard:SetScript("OnEvent", function(_, event)
    local m = match
    if not m or m.outcome or m.solo then return end
    Net.Stop(event == "PLAYER_LOGOUT" and "left" or "combat")
end)
local function listen(on)
    if on then
        guard:RegisterEvent("PLAYER_REGEN_DISABLED")
        guard:RegisterEvent("PLAYER_LOGOUT")
    else guard:UnregisterAllEvents() end
end
local function stopTicker()
    if ticker then ticker:Cancel() ticker = nil end
end
function Net.Settle(outcome, note)
    local m = match
    if not m or m.outcome then return end
    m.outcome, m.note, m.stage = outcome, note, "over"
    if m.link then m.link:Stop("over") end
    if not m.solo then duel:Finish(outcome) end
    record(m, outcome)
    stopTicker()
    listen(false)
    tell("over", m)
    Games.Notify("brawl")
end
local function void(m, why, fromThem)
    if m ~= match or m.outcome then return end
    local text = not fromThem and MINE[why] or fromThem == "told" and TOLD[why] or WHY[why]
    if why == "idle" and not m.ready then text = "You weren't ready in time" end
    Net.Settle("none", text and text:format(short(m.foe)) or nil)
end
function Net.Stop(why)
    local m = match
    if not m or m.outcome then return end
    if m.solo then Net.Settle("none") return end
    duel:Send("N", why)
    void(m, why)
end
function Net.GiveUp()
    local m = match
    if not m or m.outcome then return end
    if m.solo then Net.Settle("none") return end
    if m.stage ~= "fight" then
        duel:Leave()
        return
    end
    duel:Resign()
end

local function decided(m)
    local g = m.link and m.link.g
    local w = g and Sim.Winner(g) or 0
    if w == 0 then return end
    return w == m.link.me and "win" or "loss"
end
local function onStop(why)
    local m = match
    if not m or m.outcome or why == "over" then return end
    local d = why ~= "disagree" and decided(m)
    if d then Net.Settle(d) return end
    duel:Send("N", why)
    void(m, why, true)
end
local function agreed(m)
    if m.outcome or not m.final then return end
    if m.word then
        if m.word ~= m.final then
            void(m, "disagree", true)
            return
        end
    elseif GetTime() - m.finalAt < SETTLE then return end
    Net.Settle(m.won == 0 and "draw" or m.won == m.link.me and "win" or "loss")
end
local function finished(m)
    local l = m.link
    m.won, m.final, m.finalAt = l.won, ("%d~%d"):format(l.won, l.final), GetTime()
    l:Send(m.finalAt)
    duel:Send("Z", m.final)
    agreed(m)
end

local function hello(s)
    if duel:Session() ~= s then return end
    duel:Send("H", PROTO, rules(), Net.MyClass(), Games.Stage and Games.Stage.MyLook and Games.Stage.MyLook() or "")
end
local function beat()
    local m = match
    if not m or m.outcome then stopTicker() return end
    local now = GetTime()
    if m.stage == "vs" then
        if not m.theirs and now - m.t > SETUP then Net.Stop("setup") return end
        if now - m.t > IDLE then Net.Stop("idle") return end
        if not m.known and now - m.helloAt > 3 then
            m.helloAt = now
            hello(m.s)
        end
        if m.ready and now - m.readyAt > 3 then
            m.readyAt = now
            duel:Send("K")
        end
        if m.host and m.theirs and m.asked < PINGS + 60 and (m.asked < PINGS or now - m.pinged > 4) and FDJ.Comm.Room(40) >= 1 then
            m.asked, m.pinged = m.asked + 1, now
            FDJ.Comm.Send(KIND, ("P~%s~%d~%.0f"):format(m.s.id, m.asked, now * 1000), "WHISPER", m.s.foe, true)
        end
        if m.ready and m.hisReady then Net.Start() end
        return
    end
    local l = m.link
    if not l then return end
    if m.go and l.got == 0 and now - m.goAt > .7 then
        m.goAt = now
        duel:Send("G", m.go)
    end
    l:Update()
    if m.outcome then return end
    if m.final then agreed(m) elseif l.done then finished(m) end
end

local function begin(m, lead, start)
    m.stage, m.lead = "fight", lead
    local classes = m.host and { CLASSES[m.mine].index, CLASSES[m.theirs].index } or { CLASSES[m.theirs].index, CLASSES[m.mine].index }
    m.link = Link.New({
        me = m.host and 1 or 2, classes = classes, lead = lead, start = start, now = GetTime, stop = onStop,
        event = function(...) tell("event", m, ...) end,
        send = function(text)
            if FDJ.Comm.Room(#text + 12) < 1 then return false end
            return FDJ.Comm.Send(KIND, ("F~%s~%s"):format(m.s.id, text), "WHISPER", m.s.foe, true)
        end,
    })
    m.link.measured = m.delay
    if ticker then ticker:Cancel() end
    ticker = C_Timer.NewTicker(.2, beat)
    tell("begin", m)
    Games.Notify("brawl")
end

function Net.Measure(m)
    local list = {}
    for _, r in ipairs(m.samples) do list[#list + 1] = r end
    if #list == 0 then return end
    table.sort(list)
    return list[ceil(#list / 2)], list[max(1, ceil(#list * .9))], #list
end
function Net.Start()
    local m = match
    if not m or m.stage ~= "vs" or not m.host or not m.theirs then return false end
    if Games.Fighting() then return false end
    local mid, high, n = Net.Measure(m)
    if not n or n < 5 then return false end
    local lead = max(LEAST, min(MOST, ceil((mid / 2 + (high - mid) / 2 + .03) * Brawl.TPS)))
    local start = GetTime() + 1.4
    m.go, m.goAt = ("%d~%.0f"):format(lead, (start + m.offset) * 1000), GetTime()
    duel:Send("G", m.go)
    begin(m, lead, start)
    return true
end

function Net.Ready()
    local m = match
    if not m or m.stage ~= "vs" or m.ready or not m.theirs then return false end
    if Games.Fighting() then return false end
    m.ready, m.readyAt = true, GetTime()
    duel:Send("K")
    tell("vs", m)
    if m.hisReady then Net.Start() end
    return true
end

function Net.Fight(class, foe, level, practice)
    if match and not match.outcome then return false end
    if duel.invite then duel:Cancel() end
    if duel:Session() then duel:Leave() end
    local m = { solo = true, practice = practice, mine = class, theirs = foe, level = level, stage = "fight", t = GetTime(), foe = Brawl.Bot.Levels[level].name .. " " .. Brawl.ClassName(foe) }
    match = m
    m.link = Solo.New({ practice = practice, classes = { CLASSES[class].index, CLASSES[foe].index }, level = level, seed = floor(GetTime() * 1000) % 1000000 + 1, start = GetTime() + (practice and 0 or .5), now = GetTime, event = function(...) tell("event", m, ...) end })
    tell("begin", m)
    Games.Notify("brawl")
    return true
end
function Net.Tick()
    local m = match
    if not m or m.outcome or not m.link then return end
    if m.solo then
        local l = m.link
        l:Update()
        if l.g.phase == Sim.OVER then
            local w = Sim.Winner(l.g)
            Net.Settle(w == 0 and "draw" or w == 1 and "win" or "loss")
        end
        return
    end
    m.link:Update()
    if match ~= m or m.outcome then return end
    if m.final then agreed(m) elseif m.link.done then finished(m) end
end
function Net.Clear()
    if match and not match.outcome then return end
    match = nil
end
function Net.Again()
    local m = match
    if not m or not m.outcome then return false end
    if m.solo then
        match = nil
        return Net.Fight(m.mine, m.theirs, m.level)
    end
    if duel.invite then return false end
    local s = duel:Session()
    if s and s.over and not s.gone then return duel:Rematch() end
    return duel:Challenge(m.foe)
end
function Net.Asked()
    local m = match
    local k = m and not m.solo and Games.Key(m.foe)
    return k and duel:Incoming()[k] ~= nil or false
end
function Net.Challenge(name)
    if match and not match.outcome then return false end
    return duel:Challenge(name)
end
function Net.Cancel()
    local m = match
    if duel.invite then duel:Cancel() end
    if m and m.stage == "vs" and not m.outcome then Net.Stop("left") end
end

local function live(name, class)
    local unit = Games.Stage and Games.Stage.UnitFor and Games.Stage.UnitFor(name)
    if not unit then return true end
    local _, c = UnitClass(unit)
    if FDJ.Secret(c) or type(c) ~= "string" then return true end
    return c == class
end

local HEAR = {}
function HEAR.H(m, rest)
    local proto, code, class, look = rest:match("^(%d+)~(%d+)~(%u+)~(.*)$")
    if m.theirs then return end
    if not class or tonumber(proto) ~= PROTO or code ~= rules() then Net.Stop("version") return end
    if not CLASSES[class] then return end
    if not live(m.s.foe, class) then Net.Stop("class") return end
    m.theirs, m.look = class, Brawl.Scene and Brawl.Scene.ReadLook(look) or nil
    if Games.LearnClass then Games.LearnClass(m.s.foe, class) end
    tell("vs", m)
end
function HEAR.P(m, rest)
    local k, t = rest:match("^(%d+)~(%d+)$")
    if not k or m.host or m.stage ~= "vs" or #rest > 30 then return end
    m.known = true
    if not m.theirs then return end
    if FDJ.Comm.Room(60) >= 1 then
        FDJ.Comm.Send(KIND, ("O~%s~%s~%s~%.0f"):format(m.s.id, k, t, GetTime() * 1000), "WHISPER", m.s.foe, true)
    end
end
function HEAR.O(m, rest)
    local k, t, his = rest:match("^(%d+)~(%d+)~(%d+)$")
    k, t, his = tonumber(k), tonumber(t), tonumber(his)
    if not k or not m.host or m.stage ~= "vs" or k > m.asked or m.seen[k] then return end
    m.seen[k], m.known = true, true
    local now = GetTime()
    local trip = now - t / 1000
    if trip < 0 or trip > 5 then return end
    m.samples[#m.samples + 1] = trip
    if #m.samples > 24 then table.remove(m.samples, 1) end
    if not m.best or trip <= m.best then m.best, m.offset = trip, his / 1000 - (now + t / 1000) / 2 end
    m.delay = Net.Measure(m) / 2
    tell("vs", m)
    if m.ready and m.hisReady then Net.Start() end
end
function HEAR.K(m)
    if m.stage ~= "vs" or m.hisReady then return end
    m.hisReady = true
    tell("vs", m)
    if m.ready then Net.Start() end
end
function HEAR.G(m, rest)
    local lead, at = rest:match("^(%d+)~(%d+)$")
    lead, at = tonumber(lead), tonumber(at)
    if not lead or m.host or m.stage ~= "vs" or not m.theirs then return end
    at = at / 1000
    local now = GetTime()
    if lead < LEAST or lead > MOST or at < now - 4 or at > now + 8 then Net.Stop("setup") return end
    if Games.Fighting() then Net.Stop("combat") return end
    begin(m, lead, at)
end
function HEAR.F(m, rest) if m.link then m.link:Receive(rest) end end
function HEAR.Z(m, rest)
    if m.stage ~= "fight" or #rest > 40 or m.word then return end
    m.word = rest
    agreed(m)
end
function HEAR.N(m, rest)
    if m.outcome or not WHY[rest] then return end
    local d = decided(m)
    if d and rest ~= "disagree" then Net.Settle(d) return end
    void(m, rest, "told")
end

duel = Games.Duel.Make(KIND, "Class Brawl", {
    store = "brawl",
    options = function() return ("%d %s %s"):format(PROTO, rules(), Net.MyClass()) end,
    rematch = function() return ("%d %s %s"):format(PROTO, rules(), Net.MyClass()) end,
    describe = function(opts)
        local same, class = readOpts(opts)
        if not same then return Addon.Tr("another version") end
        return Addon.Tr(Brawl.ClassName(class))
    end,
    onStart = function(s, resumed)
        if FojjiCoreDB and FojjiCoreDB.brawl then FojjiCoreDB.brawl.live = nil end
        if resumed then
            if match and match.s == s and not match.outcome then tell("show", match) end
            return
        end
        if match and not match.outcome then Net.Settle("none") end
        local m = { s = s, foe = s.foe, host = s.host, mine = Net.MyClass(), stage = "vs", t = GetTime(), samples = {}, seen = {}, asked = 0, pinged = 0, helloAt = GetTime() }
        match = m
        local same = readOpts(s.opts)
        if not same then Net.Stop("version") tell("show", m) return end
        if Games.Fighting() then Net.Stop("combat") return end
        listen(true)
        hello(s)
        stopTicker()
        ticker = C_Timer.NewTicker(.2, beat)
        tell("show", m)
        Games.Notify("brawl")
    end,
    onMessage = function(s, sub, rest)
        local m = match
        if not m or m.s ~= s or m.outcome and sub ~= "Z" or not HEAR[sub] or #rest > 300 then return end
        HEAR[sub](m, rest)
    end,
    onEnd = function(s, why, mine)
        local m = match
        if not m or m.s ~= s or m.outcome then return end
        local d = decided(m)
        if d then Net.Settle(d) return end
        if why == "resign" and m.stage == "fight" then Net.Settle(mine and "loss" or "win", mine and "You gave up" or short(s.foe) .. " gave up")
        else void(m, "left", not mine) end
    end,
    onGone = function() tell("gone") end,
    onInvite = function(_, state, name)
        Net.invite = state == "sent" and { name = name, t = GetTime() } or nil
        tell("invite", state, name)
        Games.Notify("brawl")
    end,
    restore = function(s)
        s.gone = true
        duel:Leave()
    end,
})

FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if kind ~= KIND or channel ~= "WHISPER" or type(payload) ~= "string" then return end
    local sub, id = payload:match("^(%u)~(%d+)")
    if sub == "C" then
        FDJ.Comm.Send(KIND, "I~" .. id, "WHISPER", who)
        tell("asked")
    elseif sub == "W" or sub == "X" then tell("asked")
    elseif sub == "I" and Net.invite and duel.invite and duel.invite.id == id and Games.Same(who, Net.invite.name) then
        Net.invite.heard = true
        tell("invite", "heard", who)
    end
end)

