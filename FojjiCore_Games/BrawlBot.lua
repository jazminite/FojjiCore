local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not (Brawl and Brawl.Sim) then return end

local Bot = {}
Brawl.Bot = Bot

local Sim, CLASSES = Brawl.Sim, Brawl.Classes
local floor, max, min = math.floor, math.max, math.min
local FREE, WIND, REST, STUN, ROLL, DASH, SHOVE = Sim.FREE, Sim.WIND, Sim.REST, Sim.STUN, Sim.ROLL, Sim.DASH, Sim.SHOVE
local LEFT, RIGHT, FULL = Sim.LEFT, Sim.RIGHT, Sim.FULL

Bot.Levels = {
    { name = "Novice", react = 16, pace = 16, idle = 32, block = 22, dodge = 14, stop = 12, step = 10, slip = 34, wary = 25 },
    { name = "Veteran", react = 15, pace = 14, idle = 32, block = 42, dodge = 32, stop = 30, step = 24, slip = 18, wary = 38 },
    { name = "Champion", react = 12, pace = 9, idle = 12, block = 70, dodge = 62, stop = 66, step = 45, slip = 3, wary = 60 },
}

function Bot.New(level, seed)
    return { level = level, skill = Bot.Levels[level], r = floor(seed or 1) % 2147483646 + 1, held = 0, think = 0, seen = -1, answer = 0, till = 0, drift = 0, driftT = 0, wary = 0, going = 0 }
end
local function roll(m, n)
    m.r = m.r * 16807 % 2147483647
    return floor((m.r - 1) / 2147483646 * n)
end
local function chance(m, pct) return roll(m, 100) < pct end

local ANS_NONE, ANS_GUARD, ANS_ROLL, ANS_STOP, ANS_STEP, ANS_TRICK = 0, 1, 2, 3, 4, 5

local ANS_DUCK, ANS_JUMP = 6, 7

local function threat(g, p, f, o, t, react)
    local gap = o.x - f.x
    local far = gap < 0 and -gap or gap
    local when, move, key = 9999, nil, 0
    if o.act == WIND and t - o.t0 >= react and t >= o.veil then
        local m = CLASSES[o.cls][o.slot]
        local kind = m.kind
        local on
        if kind == "melee" then on = far <= m.uReach + m.uLunge - o.lunged + 60
        elseif kind == "dash" or kind == "ray" or kind == "shot" or kind == "area" or kind == "burst" then on = far <= m.uReach + 100 end
        if on and (gap < 0) == (o.dir > 0) then
            when, move, key = o.t1 - t, m, o.t0 * 8 + o.slot
            if kind == "shot" then when = when + floor(max(0, far - 800) / m.uSpeed) end
            if kind == "dash" then when = when + floor(max(0, far - 960) / 230) end
        end
    end
    for i = 1, 10 do
        local s = g.s[i]
        if s.on == 1 and s.who ~= p and s.past == 0 and t - s.born >= math.floor(react * .75) then
            local to = s.v > 0 and 1 or -1
            local d = (f.x - s.x) * to
            if d > 0 then
                local n = floor(max(0, d - 380) / (s.v * to))
                if n < when then
                    local m = CLASSES[o.cls][s.slot]
                    when, move, key = n, m, -s.born * 16 - i
                end
            end
        end
    end
    return when, move, key, far
end

local function choose(mem, g, p, f, o, m, when, far, t, projectile)
    local skill, lead = mem.skill, g.lead
    local c = CLASSES[f.cls]
    local wind = Sim.Wind
    if t < f.veil then return ANS_NONE end
    if m.height and when >= lead then
        if projectile and c[3].counter and Sim.Ready(g, f, 3, t) and chance(mem, skill.stop) then return ANS_STOP end
        if m.height > 150 and chance(mem, skill.dodge * .8) then return ANS_DUCK end
        if m.height <= 150 and f[7] <= t + when - 4 and when >= lead + 4 and chance(mem, skill.dodge) then return ANS_JUMP end
        if f.broken == 0 and f.guard > (when - lead) * 10 and chance(mem, skill.block * .8) then return ANS_GUARD end
        if f[6] <= t + when and chance(mem, skill.dodge / 2) then return ANS_ROLL end
        return ANS_NONE
    end
    if not m.brk then
        if m.kind == "burst" and chance(mem, skill.step) then return ANS_STEP end
        if f.broken == 0 and chance(mem, skill.block) and when > lead then return ANS_GUARD end
        return ANS_NONE
    end
    local trick, stop = c[4], c[3]
    if trick.kind == "parry" and Sim.Ready(g, f, 4, t) and when >= lead + wind(g, trick) and when <= lead + wind(g, trick) + 30 and chance(mem, skill.stop) then return ANS_TRICK end
    if o.act == WIND and Sim.Ready(g, f, 3, t) and far <= stop.uReach + stop.uLunge - 40 and lead + wind(g, stop) + floor(stop.uSpeed > 0 and far / stop.uSpeed or 0) < when and chance(mem, skill.stop) then return ANS_STOP end
    if f[6] <= t + when and when > lead and chance(mem, skill.dodge * .8) then return ANS_ROLL end
    if (trick.kind == "veil" or trick.kind == "blink" or trick.kind == "leap") and Sim.Ready(g, f, 4, t) and when > lead + wind(g, trick) and chance(mem, skill.dodge) then return ANS_TRICK end
    if m.kind == "melee" or m.kind == "area" then
        local need = m.uReach + m.uLunge - far
        local room = f.dir > 0 and f.x - LEFT or RIGHT - f.x
        if need < (when - lead) * Sim.BACK and room > need and chance(mem, skill.step) then return ANS_STEP end
    end
    return ANS_NONE
end

local function score(mem, g, p, f, o, far, t)
    local c, lead = CLASSES[f.cls], g.lead
    local best, pick = mem.skill.idle + roll(mem, 24), 0
    local guarding = Sim.Guarding(o)
    local open = (o.act == STUN or o.act == SHOVE) and o.t1 - t > lead + 4 or o.act == REST and o.t1 - t > lead + 6
    local ghost = t < o.veil
    local warded = t < o.parry or o.act == WIND and CLASSES[o.cls][o.slot].kind == "parry"
    local close = far < 2300
    local escape = CLASSES[o.cls][4].kind
    if mem.level > 1 and c[4].kind == "veil" and t < f.veil and (escape == "blink" or escape == "leap") and not ghost then
        if t < o.safe then return 0 end
        if far > 1550 and t + 14 < f.veil then return 0 end
        if far <= 1650 and Sim.Ready(g, f, 2, t + lead) then return 2 end
    end
    for s = 1, 5 do
        if Sim.Ready(g, f, s, t + lead) then
            local m = c[s]
            local kind = m.kind
            local v = -100
            local at = kind == "melee" and m.uReach + m.uLunge - 80 or m.uReach
            local strike = kind == "melee" or kind == "ray" or kind == "shot" or kind == "dash" or kind == "area" or kind == "burst"
            if strike then
                if far <= at and not ghost and not (warded and kind ~= "shot") then
                    if s == 1 then v = guarding and 8 or 52
                    elseif s == 2 then
                        v = guarding and 78 or 40
                        if open then v = v + 34 end
                        if not close then v = v + 16 end
                        if close and o.act == FREE and not c.near then v = v - 12 end
                    elseif s == 3 then
                        v = guarding and 4 or m.stun and 34 or m.shove and close and not c.near and 44 or 9
                        if kind == "dash" then v = far > 2000 and 58 or 14 end
                        if o.act == WIND then v = v + 10 end
                    elseif s == 5 then
                        v = 44
                        if guarding then v = v + 16 end
                        if open then v = v + 44 end
                        if o[6] > t + m.tWind then v = v + 26 end
                        if o.hp * 3 < o.max then v = v + 14 end
                    else v = f.hp < f.max * 9 / 10 and 54 or 30 end
                end
            elseif kind == "heal" or kind == "mend" then
                local miss = floor((f.max - f.hp) * 100 / f.max)
                if miss > 12 then v = 14 + miss + ((far > 2600 or open) and 22 or kind == "mend" and 14 or -16) end
            elseif kind == "ward" then v = f.ward > 0 and -10 or 50
            elseif kind == "totem" then v = 56
            elseif kind == "blink" or kind == "leap" then
                if close and not open then v = 62 + (t < f.slow and 14 or 0) elseif t < f.slow then v = 16 end
            elseif kind == "veil" then v = t < f.veil and -10 or far > 1950 and 80 or f.fin >= FULL and 60 or 40
            elseif kind == "parry" then v = close and o.act == FREE and 6 or -20 end
            if m.height and Sim.Ducking(o, t) then
                if m.height > 150 then v = -100 else v = v + 24 end
            end
            if v > 0 then
                v = v + roll(mem, 26)
                if v > best then best, pick = v, s end
            end
        end
    end
    if pick == 0 and far <= c[8].uReach and not guarding and not ghost and not warded and f[8] <= t + lead then return 9 end
    if t >= f.veil and f.broken == 0 and f.guard >= 350 and close and not open and not ghost and chance(mem, mem.skill.wary) then
        local v = 20 + (t + lead < f[1] and 22 or 0) + (o.act == FREE and 8 or -20) + (o.fin >= FULL and -14 or 0) + roll(mem, 34)
        if v > best then return 7 end
    end
    if close and not c.near and not open and f[6] <= t and far < 1700 and chance(mem, mem.skill.step) and best < 74 then return 8 end
    if pick == 0 and chance(mem, mem.skill.slip) then
        pick = 1 + roll(mem, 5)
        if not Sim.Ready(g, f, pick, t + lead) then pick = 0 end
    end
    return pick
end

local function steer(mem, g, p, f, o, far, t)
    local c = CLASSES[f.cls]
    local want = c.near and 1090 or CLASSES[o.cls].near and 2950 or 1950
    if t >= mem.driftT then
        mem.driftT = t + 18 + roll(mem, 40)
        local r = roll(mem, 100)
        mem.drift = r < 16 and -1 or r < 30 and 0 or 1
    end
    local toward = o.x >= f.x and 2 or 1
    local away = 3 - toward
    if t < o.veil then return chance(mem, 50) and 3 or away end
    local room = toward == 2 and f.x - LEFT or RIGHT - f.x
    local near = c.near
    if c.near and (t < f.veil or not CLASSES[o.cls].near) and far > want then return toward end
    if mem.drift ~= 0 then
        if far > want + (mem.going == toward and (near and 0 or -500) or near and 60 or 200) then return toward end
        if not near and far < want - (mem.going == away and 200 or 900) and room > 300 then return away end
    end
    if near and CLASSES[o.cls].near and mem.drift < 0 and far < (mem.going == away and 3000 or 2000) and t < f[2] and room > 500 then return away end
    return 0
end

function Bot.Act(mem, g, p)
    local t = g.tick + 1
    if g.phase ~= Sim.FIGHT then
        mem.held, mem.think, mem.answer, mem.seen = 0, t + 6 + roll(mem, 12), 0, -1
        return 0, 0
    end
    local f, o = g[p], g[3 - p]
    local skill, lead = mem.skill, g.lead
    local when, m, key, far = threat(g, p, f, o, t, skill.react)
    if mem.level > 1 then
        if f.cancel == t + (mem.level == 3 and 7 or 6) and f.slot == 8 and Sim.Ready(g, f, 1, t) then return mem.held, 1 end
        if f.act == Sim.JUMP and t == max(f.t0 + 1, f.t0 + Sim.JUMP_PEAK - lead) and t + lead < f.t1 and far <= 1650 and f[8] <= t + lead then return mem.held, 8 end
        if f.act == FREE and o.act == Sim.JUMP and t >= o.t0 + min(skill.react, Sim.JUMP_T - 4) and far <= 1320 and f[8] <= t then return 0, 8 end
    end
    if m and key ~= mem.seen and (f.act == FREE or f.act == REST or f.act == ROLL) then
        mem.seen = key
        mem.answer = choose(mem, g, p, f, o, m, when, far, t, key < 0)
        mem.till = t + when + 3
    end
    if t > mem.till then mem.answer = ANS_NONE end
    local a = mem.answer
    if a ~= ANS_NONE and m then
        if a == ANS_JUMP and when <= lead + Sim.JUMP_PEAK and f.act == FREE and f[7] <= t + lead then
            mem.answer = ANS_NONE
            mem.held = CLASSES[f.cls].near and (o.x > f.x and 2 or 1) or 0
            return mem.held, 7
        elseif a == ANS_DUCK and when <= lead + 6 then
            mem.held = Sim.DUCK
            return mem.held, 0
        elseif a == ANS_GUARD and when <= lead + 6 then
            mem.held = 3
            return 3, 0
        elseif a == ANS_ROLL then
            if when - lead <= 7 and f.act == FREE then
                mem.answer = ANS_NONE
                return mem.held >= 3 and 0 or mem.held, 6
            end
        elseif a == ANS_STOP then
            mem.answer = ANS_NONE
            return mem.held >= 3 and 0 or mem.held, 3
        elseif a == ANS_TRICK then
            local wind = lead + Sim.Wind(g, CLASSES[f.cls][4])
            if when <= wind + 10 then
                mem.answer = ANS_NONE
                return mem.held >= 3 and 0 or mem.held, 4
            end
        elseif a == ANS_STEP then
            mem.held = o.x >= f.x and 1 or 2
            return mem.held, 0
        end
    end
    if t < mem.think then
        if mem.held == Sim.DUCK or mem.held == 3 and t >= mem.wary then mem.held = 0 end
        return mem.held, 0
    end
    mem.think = t + skill.pace + roll(mem, skill.pace)
    mem.held = steer(mem, g, p, f, o, far, t)
    mem.going = mem.held >= 3 and 0 or mem.held
    if f.act == FREE or f.act ~= WIND and f.t1 - t <= lead + 4 then
        local s = score(mem, g, p, f, o, far, t)
        if s == 9 then return mem.held, 8 end
        if s == 7 then
            mem.held, mem.think = 3, t + 14 + roll(mem, 18)
            mem.wary = mem.think
            return 3, 0
        elseif s == 8 then
            mem.held = o.x >= f.x and 1 or 2
            return mem.held, 6
        end
        if s > 0 then return mem.held >= 3 and 0 or mem.held, s end
    end
    return mem.held, 0
end
