local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not Brawl then return end

local Sim = {}
Brawl.Sim = Sim

local floor, max, min = math.floor, math.max, math.min
local CLASSES = Brawl.Classes

local LEFT, RIGHT, MID, START = 1040, 7940, 4490, 2000
local BODY = 920
local WALK, BACK, VEILED = 69, 46, 92
local WALK_SLOW, BACK_SLOW = 28, 22
local LUNGE, LUNGE_SLOW = 64, 60
local INTRO, ROUND, PAUSE = 104, 2400, 132
local QUEUE = 14
local ROLL_T, ROLL_V, ROLL_SAFE, ROLL_CD = 14, 84, 12, 104
local DASH_V = 230
local SHOVE_T = 16
local NUMB = 48
local STAGGER, BROKEN, PARRIED = 22, 18, 30
local PUSHBACK, PUSHES = 6, 2
local LOCK = 120
local FULL = 1000
local GAIN_DEAL, GAIN_TAKE, GAIN_BLOCK, GAIN_DODGE, GAIN_STOP = 50, 40, 25, 50, 80
local CHIP, THROUGH = 15, 70
local CONTACT = 380
local TOTEM_V, TOTEM_R = 126, 5200
local JUMP, JUMP_T, JUMP_CD = 7, 14, 40
local PEAK, HEIGHT, LIFT, POP = 5, 112, 54, 30
Sim.JUMP_PEAK = PEAK
local BUFFER, JAB_STUN = 3, 8
Sim.BUFFER, Sim.AIR_JAB = BUFFER, 7
local GUARD, DUCK = 3, 4
local DRAIN, REGEN_WAIT, REFILL = 10, 16, 14
Sim.JUMP, Sim.JUMP_T, Sim.JUMP_CD, Sim.GUARD, Sim.DUCK = JUMP, JUMP_T, JUMP_CD, GUARD, DUCK
local NSHOT, NZONE = 10, 6
local HIDE = 8

local FREE, WIND, REST, STUN, ROLL, DASH, SHOVE = 0, 1, 2, 3, 4, 5, 6
Sim.FREE, Sim.WIND, Sim.REST, Sim.STUN, Sim.ROLL, Sim.DASH, Sim.SHOVE = FREE, WIND, REST, STUN, ROLL, DASH, SHOVE
local READY, FIGHT, PAUSED, OVER = 0, 1, 2, 3
Sim.READY, Sim.FIGHT, Sim.PAUSED, Sim.OVER = READY, FIGHT, PAUSED, OVER
Sim.LEFT, Sim.RIGHT, Sim.MID, Sim.BODY, Sim.FULL, Sim.ROUND, Sim.INTRO, Sim.PAUSE = LEFT, RIGHT, MID, BODY, FULL, ROUND, INTRO, PAUSE
Sim.WALK, Sim.BACK, Sim.ROLL_CD, Sim.LOCK, Sim.QUEUE, Sim.ROLL_T = WALK, BACK, ROLL_CD, LOCK, QUEUE, ROLL_T

local E = {
    START = 1, CAST = 2, HIT = 3, BLOCK = 4, BREAK = 5, DODGE = 6, PARRY = 7, STOP = 8, MISS = 9, HEAL = 10, WARD = 11, TICK = 12,
    STUN = 13, KO = 14, ROUND = 15, FIGHT = 16, NEXT = 17, OVER = 18, FEINT = 19, WARP = 20, ROLL = 21, SHOT = 22, ZONE = 23, VEIL = 24, SHOVE = 25, SOAK = 26, TOUCH = 27, JUMP = 28, EXHAUST = 29, CLASH = 30, COUNTER = 31,
}
Sim.E = E

local FF = {
    "cls", "x", "dir", "hp", "max", "res", "fin", "held", "act", "slot", "t0", "t1", "pushed", "lunged", "vx", "slow", "numb",
    "dotL", "dotN", "dotD", "dotE", "hotL", "hotN", "hotD", "hotE", "veil", "edge", "parry", "ward", "wardT", "safe", "lockS", "lockT", "nxt", "nxtT",
    "dealt", "blocked", "dodged", "stopped", "best",
    "counter", "guard", "guardAt", "broken", "cancel", "airAt", "airTill", "airEdge", "streak", "chainDmg", "landed", "kick", 1, 2, 3, 4, 5, 6, 7, 8,
}
local SF = { "on", "who", "slot", "x", "v", "past", "extra", "born" }
local ZF = { "on", "who", "slot", "x", "till", "nxt" }
local GF = { "tick", "phase", "till", "round", "w1", "w2", "last", "lead", "gone" }
local NF, NS, NZ, NG = #FF, #SF, #ZF, #GF

local function blank()
    local g = { {}, {}, s = {}, z = {} }
    for i = 1, NG do g[GF[i]] = 0 end
    for p = 1, 2 do for i = 1, NF do g[p][FF[i]] = 0 end end
    for i = 1, NSHOT do g.s[i] = {} for k = 1, NS do g.s[i][SF[k]] = 0 end end
    for i = 1, NZONE do g.z[i] = {} for k = 1, NZ do g.z[i][ZF[k]] = 0 end end
    return g
end
Sim.Blank = blank

function Sim.Copy(a, b)
    for i = 1, NG do local k = GF[i] b[k] = a[k] end
    for p = 1, 2 do
        local x, y = a[p], b[p]
        for i = 1, NF do local k = FF[i] y[k] = x[k] end
    end
    for i = 1, NSHOT do
        local x, y = a.s[i], b.s[i]
        if x.on == 1 or y.on == 1 then for k = 1, NS do local n = SF[k] y[n] = x[n] end end
    end
    for i = 1, NZONE do
        local x, y = a.z[i], b.z[i]
        if x.on == 1 or y.on == 1 then for k = 1, NZ do local n = ZF[k] y[n] = x[n] end end
    end
    return b
end

function Sim.Hash(g)
    local h = 17
    for i = 1, NG do h = (h * 31 + g[GF[i]] + 100003) % 2147483629 end
    for p = 1, 2 do
        local f = g[p]
        for i = 1, NF do h = (h * 31 + f[FF[i]] + 100003) % 2147483629 end
    end
    for i = 1, NSHOT do
        local s = g.s[i]
        if s.on == 1 then for k = 1, NS do h = (h * 31 + s[SF[k]] + 100003) % 2147483629 end end
    end
    for i = 1, NZONE do
        local z = g.z[i]
        if z.on == 1 then for k = 1, NZ do h = (h * 31 + z[ZF[k]] + 100003) % 2147483629 end end
    end
    return h
end

local START_RES = { rage = 300, energy = 1000, mana = 1000 }
local REGEN = { rage = 0, energy = 5, mana = 2 }
Sim.REGEN = REGEN

local function setup(g, p, keep)
    local f = g[p]
    local cls, fin = f.cls, f.fin
    for i = 1, NF do f[FF[i]] = 0 end
    local c = CLASSES[cls]
    f.cls, f.fin = cls, keep and fin or 0
    f.x, f.dir = p == 1 and MID - START or MID + START, p == 1 and 1 or -1
    f.hp, f.max = c.hp, c.hp
    f.res, f.guard = START_RES[c.power], FULL
end
local function fresh(g, keep)
    setup(g, 1, keep)
    setup(g, 2, keep)
    for i = 1, NSHOT do g.s[i].on = 0 end
    for i = 1, NZONE do g.z[i].on = 0 end
end

function Sim.New(class1, class2, lead)
    local g = blank()
    g[1].cls, g[2].cls = class1, class2
    g.lead, g.round, g.phase, g.till, g.gone = lead or 0, 1, READY, INTRO, 0
    fresh(g, false)
    return g
end

local hits = { n = 0, who = {}, move = {}, dmg = {}, kind = {}, extra = {} }
for i = 1, 16 do hits.who[i], hits.move[i], hits.dmg[i], hits.kind[i], hits.extra[i] = 0, false, 0, 0, 0 end
local DIRECT, SOFT, POISON, GROUND = 1, 2, 3, 4
local function hit(who, m, dmg, kind, extra)
    local n = hits.n + 1
    if n > 16 then return end
    hits.n = n
    hits.who[n], hits.move[n], hits.dmg[n], hits.kind[n], hits.extra[n] = who, m, dmg, kind, extra or 0
end

function Sim.Ready(g, f, s, t)
    if t < f[s] or f.lockS == s and t < f.lockT then return false end
    if s >= 6 then return true end
    if s == 5 and f.fin < FULL then return false end
    return f.res >= CLASSES[f.cls][s].uCost
end
local ready = Sim.Ready
function Sim.Takes(f, s, t)
    if s == 7 or s == 8 then
        local due = max(t, f[s], f.lockS == s and f.lockT or 0)
        if f.act == JUMP and s == 8 and t < f.t1 then
            return due < f.t1 and due <= t + BUFFER
        end
        if f.act ~= FREE then
            due = max(due, f.t1 + (f.act == WIND and CLASSES[f.cls][f.slot].tRest or 0))
        end
        return due <= t + BUFFER
    end
    local ends, cost = t, s < 6 and CLASSES[f.cls][s].uCost or 0
    if f.act ~= FREE and not (s == 6 and f.act == WIND and t <= f.t0 + floor((f.t1 - f.t0) / 2)) then
        ends = max(t, f.t1 + (f.act == WIND and CLASSES[f.cls][f.slot].tRest or 0))
        if ends - t > QUEUE * 2 then return false end
    end
    return f[s] <= ends + QUEUE and not (f.lockS == s and f.lockT > ends + QUEUE) and f.res + 60 >= cost and (s ~= 5 or f.fin >= FULL)
end

function Sim.Wind(g, m)
    if m.tWind == 0 then return 0 end
    if m.kind == "melee" or m.kind == "area" then return m.tWind end
    if m.kind == "ray" and m.slot == 4 then return m.tWind - floor(min(g.lead, HIDE) / 2) + max(0, g.lead - HIDE) end
    return max(min(5, m.tWind), m.tWind - min(g.lead, HIDE) + max(0, g.lead - HIDE))
end
local span = Sim.Wind

local function begin(g, p, f, s, t, out)
    local m = CLASSES[f.cls][s]
    f.act, f.slot, f.t0, f.t1 = WIND, s, t, t + span(g, m)
    f.pushed, f.lunged, f.nxt, f.nxtT = 0, 0, 0, 0
    if out and f.t1 > t then out(t, E.START, p, s, f.t1 - t, 0) end
end
local function roll(g, p, f, t, out)
    local go = f.held == 1 and -1 or f.held == 2 and 1 or -f.dir
    f.act, f.slot, f.t0, f.t1, f.vx = ROLL, 6, t, t + ROLL_T, go * ROLL_V
    f.safe, f[6], f.nxt, f.nxtT = t + ROLL_SAFE, t + ROLL_CD, 0, 0
    if out then out(t, E.ROLL, p, go, 0, 0) end
end

local function press(g, p, f, s, t, out)
    if s == 7 or s == 8 then
        if not Sim.Takes(f, s, t) then return end
        if f.act == JUMP and s == 8 then
            if ready(g, f, s, t) then f.airAt, f.nxt, f.nxtT = t, 0, 0
            else f.nxt, f.nxtT = s, min(t + BUFFER, f.t1 - 1) end
            return
        end
        if f.act ~= FREE or not ready(g, f, s, t) then
            f.nxt, f.nxtT = s, t + BUFFER
            return
        end
    end
    if s == 1 and t < f.cancel and (f.act == FREE or f.act == REST and f.slot == 8) and ready(g, f, s, t) then
        f.nxt, f.nxtT = 1, f.cancel
        return
    end
    if f.act == FREE then
        if ready(g, f, s, t) then
            f.cancel = 0
            if s == 6 then roll(g, p, f, t, out)
            elseif s == 7 then
                f.act, f.slot, f.t0, f.t1 = JUMP, 7, t, t + JUMP_T
                f[7], f.nxt, f.nxtT = t + JUMP_CD, 0, 0
                if out then out(t, E.JUMP, p, 0, 0, 0) end
            else begin(g, p, f, s, t, out) end
        elseif t + QUEUE >= f[s] and f[s] > t then f.nxt, f.nxtT = s, t + QUEUE end
        return
    end
    if s == 6 and f.act == WIND and t <= f.t0 + floor((f.t1 - f.t0) / 2) and ready(g, f, 6, t) then
        if out then out(t, E.FEINT, p, f.slot, 0, 0) end
        f[f.slot] = max(f[f.slot], t + 16)
        roll(g, p, f, t, out)
        return
    end
    local ends = f.t1
    if f.act == WIND then ends = ends + CLASSES[f.cls][f.slot].tRest end
    if ends - t <= QUEUE * 2 then f.nxt, f.nxtT = s, max(t, ends) + QUEUE end
end

local function aerial(g, p, f, o, t, out)
    if f.act ~= JUMP then
        f.airAt, f.airTill = 0, 0
        return
    end
    local m = CLASSES[f.cls][8]
    if f.airAt > 0 and t >= f.airAt then
        f.airAt, f.airTill, f[8] = 0, min(f.t1, t + Sim.AIR_JAB), t + m.tCd
        f.lunged = 0
        f.airEdge = (t < f.veil or t < f.edge) and 1 or 0
        f.veil, f.edge = 0, 0
        if out then out(t, E.CAST, p, 8, f.airEdge, 1) end
    end
    if f.airTill > t and f.lunged == 0 then
        local gap = (o.x - f.x) * f.dir
        if gap >= 0 and gap <= m.uReach + 80 then
            f.lunged = 1
            hit(p, m, m.airDmg, DIRECT, f.airEdge)
        elseif t + 1 == f.airTill and out then out(t, E.MISS, p, 8, 0, 1) end
    end
end

local function shot(g, p, slot, x, v, extra)
    for i = 1, NSHOT do
        local s = g.s[i]
        if s.on == 0 then
            s.on, s.who, s.slot, s.x, s.v, s.past, s.extra = 1, p, slot, x, v, 0, extra
            s.born = g.tick
            return i
        end
    end
end
local function zone(g, p, slot, x, till, nxt)
    local pick
    for i = 1, NZONE do
        local z = g.z[i]
        if z.on == 1 and z.who == p and z.slot == slot then pick = z break end
        if z.on == 0 and not pick then pick = z end
    end
    if pick then pick.on, pick.who, pick.slot, pick.x, pick.till, pick.nxt = 1, p, slot, x, till, nxt end
end

local function warp(f, ox, x)
    if x < LEFT then x = LEFT elseif x > RIGHT then x = RIGHT end
    local d = x - ox
    if d < BODY and d > -BODY then
        x = d >= 0 and ox + BODY or ox - BODY
        if x > RIGHT then x = ox - BODY elseif x < LEFT then x = ox + BODY end
    end
    f.x = x
end

local function heal(g, p, f, n, t, out)
    local was = f.hp
    f.hp = min(f.max, was + n)
    if out and f.hp > was then out(t, E.HEAL, p, f.hp - was, 0, 0) end
end

local function release(g, p, f, ox, t, out)
    local s = f.slot
    local m = CLASSES[f.cls][s]
    f.res = min(1000, f.res - m.uCost + m.uGain)
    f[s] = t + m.tCd
    if s == 5 then f.fin = 0 end
    f.act, f.t0, f.t1 = REST, t, t + m.tRest
    local extra = 0
    if t < f.veil then
        if m.dmg > 0 then extra, f.edge, f.veil = 1, 0, 0 end
    elseif t < f.edge and m.dmg > 0 then extra, f.edge = 1, 0 end
    if m.counter then f.counter = t + m.tCounter end
    if out then out(t, E.CAST, p, s, extra, 0) end
    local kind = m.kind
    local gap = (ox - f.x) * f.dir
    local far = gap < 0 and -gap or gap
    if kind == "melee" or kind == "ray" then
        if gap > 0 and gap <= m.uReach then hit(p, m, m.dmg, DIRECT, extra)
        elseif out and not m.counter then out(t, E.MISS, p, s, 0, 0) end
    elseif kind == "area" or kind == "burst" then
        if far <= m.uReach then hit(p, m, m.dmg, DIRECT, extra) elseif out then out(t, E.MISS, p, s, 0, 0) end
        if m.zone then
            zone(g, p, s, f.x, t + m.zone.tLast, t + m.zone.t)
            if out then out(t, E.ZONE, p, s, f.x, m.zone.tLast) end
        end
    elseif kind == "shot" then
        shot(g, p, s, f.x + f.dir * 420, f.dir * m.uSpeed, extra)
        if out then out(t, E.SHOT, p, s, 0, 0) end
    elseif kind == "dash" then
        f.act, f.t0, f.t1, f.vx = DASH, t, t + max(2, floor(min(max(0, far - BODY), m.uReach) / DASH_V) + 2), f.dir * DASH_V
    elseif kind == "parry" then f.parry = t + m.tLast
    elseif kind == "veil" then
        f.veil, f.edge, f.slow = t + m.tLast, t + m.tLast + 14, 0
        if out then out(t, E.VEIL, p, m.tLast, 0, 0) end
    elseif kind == "blink" or kind == "leap" then
        local from = f.x
        local go = f.held == 1 and -1 or f.held == 2 and 1 or -f.dir
        local x = from + go * m.uFar
        local room = go < 0 and from - LEFT or RIGHT - from
        if go ~= f.dir and room < 1300 then x = ox + f.dir * (BODY + 700) end
        warp(f, ox, x)
        f.slow = 0
        if kind == "leap" then
            x = f.x - from
            f.x = from
            f.act, f.t0, f.t1, f.safe = SHOVE, t, t + SHOVE_T, t + SHOVE_T
            f.vx = x < 0 and -floor(-x / (SHOVE_T - 1)) or floor(x / (SHOVE_T - 1))
        else f.dir = ox > f.x and 1 or -1 end
        if out then out(t, E.WARP, p, from, f.x, kind == "leap" and 1 or 0) end
    elseif kind == "heal" then heal(g, p, f, m.heal, t, out)
    elseif kind == "mend" then f.hotL, f.hotN, f.hotD, f.hotE = m.mend.n, t + m.mend.t, m.mend.heal, m.mend.t
    elseif kind == "ward" then
        f.ward, f.wardT = m.ward, t + m.tLast
        if out then out(t, E.WARD, p, m.ward, m.tLast, 0) end
    elseif kind == "totem" then
        zone(g, p, s, f.x + f.dir * 300, t + m.zone.tLast, t + 20)
        if out then out(t, E.ZONE, p, s, f.x + f.dir * 300, m.zone.tLast) end
    end
end

local function walk(f, h, t, jumping)
    if h ~= 1 and h ~= 2 then return 0 end
    local go = h == 1 and -1 or 1
    if jumping then return go * (t < f.slow and WALK_SLOW or WALK) end
    if t < f.veil then return go * VEILED end
    local on = go == f.dir
    if t < f.slow then return go * (on and WALK_SLOW or BACK_SLOW) end
    return go * (on and WALK or BACK)
end
Sim.Walk = walk

local function stride(f, o, t)
    local act = f.act
    if act == FREE or act == JUMP then
        return walk(f, f.held, t, act == JUMP)
    elseif act == WIND then
        local m = CLASSES[f.cls][f.slot]
        if m.uLunge > 0 and f.lunged < m.uLunge then
            local gap = (o.x - f.x) * f.dir
            if gap > m.uReach - 260 then
                local v = min(LUNGE, m.uLunge - f.lunged, gap - BODY)
                if t < f.slow then v = min(v, LUNGE_SLOW) end
                if v > 0 then
                    f.lunged = f.lunged + v
                    return f.dir * v
                end
            end
        end
        return 0
    elseif act == ROLL or act == DASH or act == SHOVE then return f.vx end
    return 0
end

local function clamp(x) if x < LEFT then return LEFT elseif x > RIGHT then return RIGHT end return x end
local function settle(a, b, da, db, through)
    local s = b.x >= a.x and 1 or -1
    local x, y = clamp(a.x + da), clamp(b.x + db)
    if through then
        a.x, b.x = x, y
        return
    end
    local over = BODY - (y - x) * s
    if over > 0 then
        local ta, tb = da * s > 0, db * s < 0
        if ta == tb then
            local half = floor((over + 1) / 2)
            x, y = x - s * half, y + s * half
        elseif ta then x = x - s * over
        else y = y + s * over end
        x, y = clamp(x), clamp(y)
        over = BODY - (y - x) * s
        if over > 0 then
            if x == LEFT or x == RIGHT then y = clamp(y + s * over) else x = clamp(x - s * over) end
        end
    end
    a.x, b.x = x, y
end

local function damage(g, p, f, o, n, t, out)
    if o.ward > 0 and t < o.wardT then
        local soak = min(o.ward, n)
        o.ward, n = o.ward - soak, n - soak
        if out and soak > 0 then out(t, E.SOAK, 3 - p, soak, o.ward, 0) end
    end
    o.hp = o.hp - n
    f.dealt = f.dealt + n
    if n > f.best then f.best = n end
    f.fin = min(FULL, f.fin + floor(n * GAIN_DEAL / 100))
    o.fin = min(FULL, o.fin + floor(n * GAIN_TAKE / 100))
    if CLASSES[f.cls].power == "rage" then f.res = min(1000, f.res + floor(n * 6 / 10)) end
    if CLASSES[o.cls].power == "rage" then o.res = min(1000, o.res + floor(n * 4 / 10)) end
    return n
end

local function stun(o, p, ticks, t, out)
    if t < o.numb then return false end
    o.act, o.t0, o.t1, o.slot = STUN, t, t + ticks, 0
    o.numb = t + ticks + NUMB
    o.nxt = 0
    if out then out(t, E.STUN, p, ticks, 0, 0) end
    return true
end

function Sim.Arc(age, lead)
    if age >= JUMP_T then return 0 end
    if age >= PEAK then
        local u = (age - PEAK) / (JUMP_T - PEAK)
        return HEIGHT * (1 - u * u)
    end
    local rise = HEIGHT - LIFT
    local slope = 2 * rise / PEAK
    if lead and lead > 0 then
        local span = LIFT - POP
        slope = min(slope, span / lead)
        if age < 0 then
            local u = min(1, -age / lead)
            return LIFT - u * (slope * lead + (span - slope * lead) * u)
        end
    elseif age < 0 then return 0 end
    local u = age / PEAK
    return HEIGHT - (1 - u) * (1 - u) * (rise + (2 * rise - PEAK * slope) * u * (1 - u))
end

function Sim.Lift(f, t)
    return f.act == JUMP and Sim.Arc(t - f.t0) or 0
end

function Sim.Ducking(f, t, held)
    return (held or f.held) == DUCK and (f.act == FREE or
        f.act == REST and f.slot > 0 and t >= f.t0 + 4 and t + 5 >= f.t1)
end

function Sim.Guarding(f)
    return f.act == FREE and f.held == GUARD and f.broken == 0 and f.guard > 0
end

local function exhaust(f, p, t, out)
    f.guard, f.broken, f.guardAt = 0, 1, t + 36
    stun(f, p, BROKEN, t, out)
end

local function shield(f, p, t, out)
    if Sim.Guarding(f) then
        f.guard, f.guardAt = f.guard - DRAIN, t + REGEN_WAIT
        if f.guard <= 0 then
            exhaust(f, p, t, out)
            if out then out(t, E.EXHAUST, p, 0, 0, 0) end
        end
    elseif f.held ~= GUARD and f.guard < FULL and t >= f.guardAt then
        f.guard = min(FULL, f.guard + REFILL)
        if f.guard >= 250 then f.broken = 0 end
    end
end

local mend = { 0, 0 }
local pre = { {}, {} }
local function note(q, f, t)
    q.jumping = f.act == JUMP
    q.air = Sim.Lift(f, t) >= 55
    q.guard = Sim.Guarding(f)
    q.safe = t < f.safe
    q.parry = t < f.parry
    q.veil = t < f.veil
    q.wind = f.act == WIND
    q.open = f.act == WIND or f.act == REST
    q.slot = f.slot
    q.hp = f.hp
end

local function resolve(g, t, out)
    if hits.n == 0 then return end
    local a, b = g[1], g[2]
    note(pre[1], a, t)
    note(pre[2], b, t)
    mend[1], mend[2] = 0, 0
    for i = 1, hits.n do
        local p = hits.who[i]
        local q = 3 - p
        local f, o, was = g[p], g[q], pre[q]
        local m, n, kind, extra = hits.move[i], hits.dmg[i], hits.kind[i], hits.extra[i]
        if kind == DIRECT and (was.safe or was.veil or was.parry or was.guard or was.air and m.kind == "area") then f.streak = 0 end
        if kind == POISON then
            n = damage(g, p, f, o, n, t, out)
            if out then out(t, E.TICK, q, n, m.slot, 0) end
        elseif kind == GROUND then
            if not (was.safe or was.veil or was.air) then
                n = damage(g, p, f, o, n, t, out)
                if out then out(t, E.TICK, q, n, m.slot, 1) end
            end
        elseif was.safe or was.veil or was.air and m.kind == "area" then
            if kind == DIRECT or kind == SOFT then
                if was.safe or was.air and m.kind == "area" then
                    o.dodged = o.dodged + 1
                    o.fin = min(FULL, o.fin + GAIN_DODGE)
                end
                if out then out(t, E.DODGE, q, m.slot, 0, 0) end
            end
        elseif was.parry and kind == DIRECT then
            o.blocked = o.blocked + 1
            o.res = min(1000, o.res + 200)
            o.fin = min(FULL, o.fin + GAIN_DODGE)
            local near = f.x - o.x
            if near < 0 then near = -near end
            if near <= 1900 then stun(f, p, PARRIED, t, out) end
            if out then out(t, E.PARRY, q, m.slot, 0, 0) end
        elseif was.guard and o.guard > 0 and not m.brk then
            o.guard = max(0, o.guard - (kind == SOFT and 70 or m.slot == 5 and 640 or m.slot == 2 and 385 or 165))
            if o.guard == 0 then
                exhaust(o, q, t, out)
                if out then out(t, E.EXHAUST, q, 0, 0, 0) end
            end
            n = damage(g, p, f, o, floor(n * CHIP / 100), t, out)
            o.blocked = o.blocked + 1
            o.fin = min(FULL, o.fin + GAIN_BLOCK)
            if kind == DIRECT and m.kind == "melee" and f.act == REST then f.t1 = f.t1 + 6 end
            if kind == DIRECT then o.kick = (o.x >= f.x and 1 or -1) * (m.slot == 8 and 24 or 36) end
            if out then out(t, E.BLOCK, q, n, m.slot, 0) end
        else
            local broke = was.guard and o.guard > 0
            local flags = 0
            if m.missing > 0 then n = n + floor((o.max - max(0, was.hp)) * m.missing / 100) end
            if broke then
                o.guard, o.broken, o.guardAt = 0, 1, t + 36
                n = floor(n * THROUGH / 100)
            elseif was.open and kind == DIRECT then n, flags = floor(n * 6 / 5), 1 end
            if extra == 1 then n, flags = floor(n * 7 / 5), flags + 2 end
            local cut = m.stop and was.wind and kind == DIRECT
            if cut then flags = flags + 4 end
            n = damage(g, p, f, o, n, t, out)
            if kind == DIRECT and n > 0 then
                if f.streak == 0 or t - f.landed > 24 then f.streak, f.chainDmg = 0, 0 end
                f.streak, f.chainDmg, f.landed = f.streak + 1, f.chainDmg + n, t
                o.streak, o.cancel = 0, 0
                if m.slot == 8 then
                    if not pre[p].jumping then f.cancel = t + 10 end
                    if o.act == FREE or was.jumping or o.act == REST and o.t1 < t + JAB_STUN then
                        o.act, o.slot, o.t0, o.t1 = STUN, 0, t, t + JAB_STUN
                        o.nxt = 0
                    end
                end
            end
            if out then out(t, broke and E.BREAK or E.HIT, q, n, m.slot, flags) end
            if kind == DIRECT then
                if m.tSlow > 0 then o.slow = max(o.slow, t + m.tSlow) end
                if m.leech > 0 then mend[p] = mend[p] + m.leech end
                if m.dot then
                    if o.dotL > 0 then o.dotN = min(o.dotN, t + m.dot.t) else o.dotN = t + m.dot.t end
                    o.dotL, o.dotD, o.dotE = m.dot.n, m.dot.dmg, m.dot.t
                end
                if cut then
                    f.stopped = f.stopped + 1
                    f.fin = min(FULL, f.fin + GAIN_STOP)
                    o.lockS, o.lockT = was.slot, t + LOCK
                    if was.slot == 5 then o.fin = floor(o.fin / 2) end
                    o.act, o.t0, o.t1, o.slot, o.nxt = STUN, t, t + STAGGER, 0, 0
                    if out then out(t, E.STOP, q, was.slot, 0, 0) end
                end
                if m.uShove > 0 then
                    o.act, o.t0, o.t1, o.slot, o.nxt = SHOVE, t, t + SHOVE_T, 0, 0
                    o.vx = (o.x >= f.x and 1 or -1) * floor(m.uShove / (SHOVE_T - 1))
                    if out then out(t, E.SHOVE, q, 0, 0, 0) end
                elseif m.tStun > 0 then stun(o, q, m.tStun, t, out)
                elseif broke then stun(o, q, BROKEN, t, out)
                elseif not cut and o.act == WIND and o.pushed < PUSHES and CLASSES[o.cls][o.slot].tWind >= 20 then
                    o.pushed, o.t1 = o.pushed + 1, o.t1 + PUSHBACK
                end
            end
        end
    end
    if a.landed == t and b.landed == t then
        a.streak, b.streak, a.cancel, b.cancel = 0, 0, 0, 0
    end
    hits.n = 0
    if mend[1] > 0 and a.hp > 0 then heal(g, 1, a, mend[1], t, out) end
    if mend[2] > 0 and b.hp > 0 then heal(g, 2, b, mend[2], t, out) end
end

local function finish(g, t, won, out)
    g.last, g.gone = won, max(0, g.till - t)
    if won == 1 then g.w1 = g.w1 + 1 elseif won == 2 then g.w2 = g.w2 + 1 end
    g.phase, g.till = PAUSED, t + PAUSE
    if out then out(t, E.ROUND, won, g.w1, g.w2, 0) end
end

local function busy(f, t)
    local act = f.act
    if act == FREE then return end
    if act == WIND or act == DASH then return end
    if t >= f.t1 then f.act, f.slot, f.vx = FREE, 0, 0 end
end

local function turn(f, o, t)
    if o.x ~= f.x and t >= o.veil and (f.act == FREE or f.act == REST or f.act == STUN or f.act == JUMP) then f.dir = o.x > f.x and 1 or -1 end
end

local function flow(g, p, f, t)
    f.res = min(1000, f.res + REGEN[CLASSES[f.cls].power])
    if f.dotL > 0 and t >= f.dotN then
        f.dotL, f.dotN = f.dotL - 1, t + f.dotE
        hit(3 - p, CLASSES[g[3 - p].cls][5], f.dotD, POISON, 0)
    end
end

local function input(g, p, f, h, k, t, out)
    if h == GUARD and f.held ~= GUARD and f.broken == 0 and f.act == WIND and t <= f.t0 + floor((f.t1 - f.t0) / 2) then
        if out then out(t, E.FEINT, p, f.slot, 0, 0) end
        f[f.slot] = max(f[f.slot], t + 16)
        f.act, f.slot, f.t0, f.t1 = FREE, 0, t, t
    end
    f.held = h
    if k ~= 0 then press(g, p, f, k, t, out) end
    if f.nxt == 1 and t < f.cancel and (f.act == FREE or f.slot == 8 and f.act == REST and t >= f.t0 + 3) and ready(g, f, 1, t) then
        begin(g, p, f, 1, t, out)
        f.cancel = 0
        f.t1 = min(f.t1, t + 4)
    elseif k == 0 and f.nxt ~= 0 then
        if t > f.nxtT then f.nxt = 0
        elseif (f.act == FREE or f.act == JUMP and f.nxt == 8) and ready(g, f, f.nxt, t) then
            local s = f.nxt
            f.nxt = 0
            press(g, p, f, s, t, out)
        end
    end
end

local function dash(g, p, f, o, t, out)
    local gap = (o.x - f.x) * f.dir
    local m = CLASSES[f.cls][3]
    if gap > 0 and gap <= BODY + 40 then
        hit(p, m, m.dmg, DIRECT, 0)
        f.act, f.t0, f.t1, f.vx = REST, t, t + m.tRest, 0
    elseif t >= f.t1 then
        f.act, f.t0, f.t1, f.vx = REST, t, t + m.tRest, 0
        if out then out(t, E.MISS, p, 3, 0, 0) end
    end
end

local function clash(g, s, i, m, t, out)
    if s.past == 1 then return end
    for j = i + 1, NSHOT do
        local other = g.s[j]
        if other.on == 1 and other.past == 0 and other.who ~= s.who and s.v * other.v < 0 then
            local gap = (other.x - s.x) * (s.v > 0 and 1 or -1)
            if gap >= 0 and gap <= math.abs(s.v - other.v) + 180 then
                local n = CLASSES[g[other.who].cls][other.slot]
                if n.height == m.height then
                    if out then out(t, E.CLASH, s.who, floor((s.x + other.x) / 2), m.height, 0) end
                    local a, b = m.slot == 5 and 2 or m.kind == "totem" and 0 or 1, n.slot == 5 and 2 or n.kind == "totem" and 0 or 1
                    if b <= a then other.on = 0 end
                    if a <= b then s.on = 0 return end
                end
            end
        end
    end
end

local function counter(g, p, t, out)
    local f = g[p]
    local first, soonest
    for i = 1, NSHOT do
        local s = g.s[i]
        if s.on == 1 and s.who ~= p and s.past == 0 and s.v ~= 0 then
            local gap = (f.x - s.x) * (s.v > 0 and 1 or -1)
            if gap >= 0 and (not first or gap * math.abs(first.v) < soonest * math.abs(s.v)) then
                first, soonest = s, gap
            end
        end
    end
    if not first then return end
    f.counter, first.on = 0, 0
    f.stopped, f.fin = f.stopped + 1, min(FULL, f.fin + GAIN_STOP)
    if out then
        local m = CLASSES[g[first.who].cls][first.slot]
        out(t, E.COUNTER, p, first.x, m.height or 145, first.slot)
    end
end

local function shots(g, t, out)
    if t < g[1].counter then counter(g, 1, t, out) end
    if t < g[2].counter then counter(g, 2, t, out) end
    for i = 1, NSHOT do
        local s = g.s[i]
        if s.on == 1 then
            local o = g[3 - s.who]
            local to = s.v > 0 and 1 or -1
            local m = CLASSES[g[s.who].cls][s.slot]
            clash(g, s, i, m, t, out)
            s.x = s.x + s.v
            if s.on == 1 and s.past == 0 then
                local gap = (o.x - s.x) * to
                if gap <= CONTACT and gap >= -CONTACT then
                    local clear = m.height > 150 and Sim.Ducking(o, t) or Sim.Lift(o, t) > m.height + 8
                    if clear then
                        s.past = 1
                        o.dodged, o.fin = o.dodged + 1, min(FULL, o.fin + GAIN_DODGE)
                        if out then out(t, E.DODGE, 3 - s.who, m.slot, 0, 0) end
                    else
                        if t < o.safe or t < o.veil then s.past = 1 else s.on = 0 end
                        if m.kind == "totem" then hit(s.who, m, m.zone.dmg, SOFT, 0) else hit(s.who, m, m.dmg, DIRECT, s.extra) end
                    end
                elseif gap < -CONTACT then s.past = 1 end
            end
            if s.x < -400 or s.x > 9400 then s.on = 0 end
        end
    end
end

local function zones(g, t, out)
    for i = 1, NZONE do
        local z = g.z[i]
        if z.on == 1 then
            local f, o = g[z.who], g[3 - z.who]
            local m = CLASSES[f.cls][z.slot]
            if t >= z.nxt then
                z.nxt = t + m.zone.t
                local gap = o.x - z.x
                local far = gap < 0 and -gap or gap
                if m.kind == "totem" then
                    if far <= TOTEM_R then
                        local to = gap >= 0 and 1 or -1
                        shot(g, z.who, z.slot, z.x + to * 120, to * TOTEM_V, 0)
                        if out then out(t, E.SHOT, z.who, z.slot, z.x, 1) end
                    end
                elseif far <= m.uReach then hit(z.who, m, m.zone.dmg, GROUND, 0) end
            end
            if t >= z.till then z.on = 0 end
        end
    end
end

function Sim.Step(g, h1, k1, h2, k2, out)
    local t = g.tick + 1
    g.tick = t
    local a, b = g[1], g[2]
    if g.phase ~= FIGHT then
        a.held, b.held = h1, h2
        if t < g.till then return end
        if g.phase == READY then
            g.phase, g.till = FIGHT, t + ROUND
            if out then out(t, E.FIGHT, 0, g.round, 0, 0) end
        elseif g.phase == PAUSED then
            if g.w1 >= 2 or g.w2 >= 2 or g.round >= 5 then
                g.phase, g.till = OVER, 2000000000
                if out then out(t, E.OVER, Sim.Winner(g), g.w1, g.w2, 0) end
            else
                g.round, g.phase, g.till = g.round + 1, READY, t + INTRO
                fresh(g, true)
                a.held, b.held = h1, h2
                if out then out(t, E.NEXT, 0, g.round, 0, 0) end
            end
        end
        return
    end
    hits.n = 0
    flow(g, 1, a, t)
    flow(g, 2, b, t)
    busy(a, t)
    busy(b, t)
    turn(a, b, t)
    turn(b, a, t)
    input(g, 1, a, h1, k1, t, out)
    input(g, 2, b, h2, k2, t, out)
    shield(a, 1, t, out)
    shield(b, 2, t, out)
    local da, db = stride(a, b, t), stride(b, a, t)
    if a.kick ~= 0 or b.kick ~= 0 then
        da, db = da + a.kick, db + b.kick
        a.kick = a.kick < 0 and -floor(-a.kick / 2) or floor(a.kick / 2)
        b.kick = b.kick < 0 and -floor(-b.kick / 2) or floor(b.kick / 2)
    end
    settle(a, b, da, db, t < a.veil or t < b.veil or a.act == SHOVE and t < a.safe or b.act == SHOVE and t < b.safe)
    local ra = a.act == WIND and t >= a.t1
    local rb = b.act == WIND and t >= b.t1
    if ra or rb then
        local ax, bx = a.x, b.x
        if ra then release(g, 1, a, bx, t, out) end
        if rb then release(g, 2, b, ax, t, out) end
        if t >= a.veil and t >= b.veil and t >= a.safe and t >= b.safe then settle(a, b, 0, 0) end
    end
    if a.act == DASH then dash(g, 1, a, b, t, out) end
    if b.act == DASH then dash(g, 2, b, a, t, out) end
    aerial(g, 1, a, b, t, out)
    aerial(g, 2, b, a, t, out)
    shots(g, t, out)
    zones(g, t, out)
    resolve(g, t, out)
    for p = 1, 2 do
        local f = g[p]
        if f.hotL > 0 and t >= f.hotN and f.hp > 0 then
            f.hotL, f.hotN = f.hotL - 1, t + f.hotE
            heal(g, p, f, f.hotD, t, out)
        end
    end
    local da0, db0 = a.hp <= 0, b.hp <= 0
    if da0 or db0 then
        if out then
            if da0 then out(t, E.KO, 1, 0, 0, 0) end
            if db0 then out(t, E.KO, 2, 0, 0, 0) end
        end
        finish(g, t, da0 and db0 and 0 or da0 and 2 or 1, out)
    elseif t >= g.till then
        local x, y = a.hp * b.max, b.hp * a.max
        finish(g, t, x == y and 0 or x > y and 1 or 2, out)
    end
end

function Sim.Winner(g)
    if g.phase ~= OVER and not (g.w1 >= 2 or g.w2 >= 2) then return 0 end
    return g.w1 == g.w2 and 0 or g.w1 > g.w2 and 1 or 2
end
function Sim.Clock(g)
    if g.phase == READY then return 60 end
    if g.phase == FIGHT then return max(0, floor((g.till - g.tick + 39) / 40)) end
    return max(0, floor((g.gone + 39) / 40))
end
