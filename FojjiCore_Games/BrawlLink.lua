local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not (Brawl and Brawl.Sim) then return end

local Sim, CLASSES, TPS = Brawl.Sim, Brawl.Classes, Brawl.TPS
local E = Sim.E
local floor, min, max, exp = math.floor, math.min, math.max, math.exp
local TICK = 1 / TPS
local FREE, WIND, DASH, FIGHT, PAUSED = Sim.FREE, Sim.WIND, Sim.DASH, Sim.FIGHT, Sim.PAUSED
local UNKNOWN = -999

local HOLD = 40
local BEAT, CALM = .5, .85
local CAP, REFILL = 7, 2.85
local GATHER = .28
local GRACE, STRIKES = 10, 4
local WAIT, LOST = 1.3, 8
local MARK = 40
local AHEAD, PENDING = 60, 30
local WINDOW = 5

local LETTER = { [0] = "n", "l", "r", "g", "u", [11] = "a", [12] = "b", [13] = "c", [14] = "d", [15] = "e", [16] = "v", [17] = "j", [18] = "p" }
local CODE = {}
for k, v in pairs(LETTER) do CODE[v] = k end

local TOUCH = { [E.HIT] = true, [E.BLOCK] = true, [E.BREAK] = true }
local SHOWN = { [E.START] = true, [E.CAST] = true, [E.FEINT] = true, [E.ROLL] = true, [E.WARP] = true, [E.VEIL] = true, [E.CLASH] = true, [E.JUMP] = true, [E.SHOT] = true, [E.ZONE] = true, [E.FIGHT] = true, [E.NEXT] = true }
local LATE = { [E.KO] = true, [E.ROUND] = true, [E.OVER] = true, [E.MISS] = true }

local KEEP, WARP = 64, 400
local function trail(self, g)
    self.P = { {}, {} }
    for p = 1, 2 do for i = 0, KEEP - 1 do self.P[p][i] = g[p].x end end
    self.shown = -1
end
local function mark(self, g)
    local i = g.tick % KEEP
    self.P[1][i], self.P[2][i] = g[1].x, g[2].x
end
local function where(self, p, at)
    local i = floor(at)
    local a, b = self.P[p][i % KEEP], self.P[p][(i + 1) % KEEP]
    if at <= i then return a end
    local d = b - a
    if d > WARP or d < -WARP then return b end
    return a + d * (at - i)
end
local function shown(self, frac)
    local t = self.view.tick
    self.shown = max(self.shown, t < self.clock and t or t - 1 + frac)
    return self.shown
end

local function able(f, s, at, t)
    if at < f[s] or f.lockS == s and at < f.lockT then return false end
    if s >= 6 then return true end
    if s == 5 and f.fin < Sim.FULL then return false end
    local c = CLASSES[f.cls]
    return min(1000, f.res + Sim.REGEN[c.power] * (at - t)) >= c[s].uCost
end
local function coming(self)
    local v = self.view
    local f = v[self.me]
    if v.phase ~= FIGHT or f.act == WIND or f.act == DASH then return end
    local t, q, till = v.tick, f.nxt, f.nxtT
    local T, C, i = self.T and self.T[self.me], self.C and self.C[self.me], nil
    if T then
        i = self.N[self.me] + 1
        while i > 1 and T[i - 1] > t do i = i - 1 end
    end
    local free, ends, wait = f.act == FREE, f.t1, Sim.QUEUE
    for at = t + 1, t + 90 do
        if q == 0 and not (T and T[i]) then return end
        free = free or at >= ends
        local k = 0
        while T and T[i] and T[i] <= at do
            if C[i] > 10 then k = C[i] - 10 end
            i = i + 1
        end
        if k ~= 0 then
            if free then
                if able(f, k, at, t) then
                    if k >= 6 or CLASSES[f.cls][k].tWind == 0 then return end
                    return k, at
                end
                if at + wait >= f[k] and f[k] > at then q, till = k, at + wait end
            elseif ends - at <= wait * 2 then q, till = k, max(at, ends) + wait end
        elseif q ~= 0 then
            if at > till then q = 0
            elseif free and able(f, q, at, t) then
                if q >= 6 or CLASSES[f.cls][q].tWind == 0 then return end
                return q, at
            end
        end
    end
end

local function advance(self, g, idx, held, out)
    local t = g.tick + 1
    local k1, k2 = 0, 0
    for p = 1, 2 do
        local T, C, i, press = self.T[p], self.C[p], idx[p], 0
        while T[i] and T[i] <= t do
            local c = C[i]
            if c < 10 then held[p] = c else press = c - 10 end
            i = i + 1
        end
        idx[p] = i
        if p == 1 then k1 = press else k2 = press end
    end
    Sim.Step(g, held[1], k1, held[2], k2, out)
    mark(self, g)
end

local Link = { Where = where, Time = shown, Coming = coming }
Link.__index = Link
Brawl.Link = Link

function Link.New(o)
    local self = setmetatable({}, Link)
    self.me, self.foe, self.lead = o.me, 3 - o.me, o.lead
    self.start, self.now, self.sendText, self.event, self.halt = o.start, o.now, o.send, o.event, o.stop
    self.g = Sim.New(o.classes[1], o.classes[2], o.lead)
    self.v = Sim.New(o.classes[1], o.classes[2], o.lead)
    self.view = self.g
    trail(self, self.g)
    self.T, self.C, self.N = { {}, {} }, { {}, {} }, { 0, 0 }
    self.ci, self.ch, self.vi, self.vh = { 1, 1 }, { 0, 0 }, { 1, 1 }, { 0, 0 }
    self.vok = false
    self.clock, self.known, self.front, self.acked, self.sentN = 0, 0, 0, 0, 0
    self.n, self.got, self.heard, self.sentAt, self.freshAt = 0, 0, self.now(), -10, 0
    self.tokens, self.filled = CAP, self.now()
    self.want, self.pressAt, self.urgent = 0, 0, false
    self.trip, self.trips, self.mine, self.theirs, self.shifted = {}, 0, UNKNOWN, UNKNOWN, 0
    self.markT, self.markH, self.hisT, self.hisH = {}, {}, {}, {}
    self.early, self.earlyN = {}, 0
    self.strikes, self.sent, self.skips = 0, 0, 0
    self.outSure = function(t, kind, p, a, b, c)
        local key = t * 256 + kind * 4 + p
        for i = 1, self.earlyN do
            if self.early[i] == key then
                self.early[i] = self.early[self.earlyN]
                self.earlyN = self.earlyN - 1
                return
            end
        end
        self.event(t, kind, p, a, b, c)
    end
    self.outEarly = function(t, kind, p, a, b, c)
        if not (SHOWN[kind] or p == self.me and not LATE[kind]) then
            if not TOUCH[kind] or p ~= self.foe then return end
            kind = E.TOUCH
        end
        local key = t * 256 + kind * 4 + p
        for i = 1, self.earlyN do if self.early[i] == key then return end end
        self.earlyN = self.earlyN + 1
        self.early[self.earlyN] = key
        self.event(t, kind, p, a, b, c)
    end
    return self
end

function Link:Stop(why)
    if self.stopped then return end
    self.stopped = why
    if self.halt then self.halt(why) end
end

local function add(self, p, t, c)
    local n = self.N[p] + 1
    self.N[p] = n
    self.T[p][n], self.C[p][n] = t, c
end
local function full(self)
    local p = self.me
    return (self.T[p][self.N[p] - PENDING + 1] or 0) > self.acked
end
local function stamp(self, press)
    local t = max(self.clock + self.lead, self.front + 1, self.T[self.me][self.N[self.me]] or 0)
    if press then
        t = max(t, self.pressAt + 1)
        if self.view.phase == Sim.READY then t = max(t, self.view.till + 1) end
        self.pressAt = t
    end
    return t
end

function Link:Hold(h)
    if h == self.want and not self.laterHold or self.stopped then return end
    local guard = h >= 3 or self.want >= 3
    if full(self) then self.laterHold = h return end
    self.laterHold = nil
    if h == self.want then return end
    self.want = h
    if self.N[self.me] == self.sentN then self.freshAt = self.now() end
    add(self, self.me, stamp(self), h)
    if guard then self.urgent = true end
end
function Link:Press(k)
    local v = self.view
    if self.stopped or v.phase ~= FIGHT and not (v.phase == Sim.READY and v.till - self.clock <= self.lead) then return end
    if full(self) or self.pressAt >= self.clock + AHEAD then return end
    if self.N[self.me] == self.sentN then self.freshAt = self.now() end
    local prev, at = self.pressAt, stamp(self, true)
    add(self, self.me, at, 10 + k)
    self.urgent = true
    return at, prev
end

local function closing(self)
    local v, front = self.view, self.front
    local reach = self.clock + self.lead
    if front >= reach then return false end
    if v.phase == PAUSED then return front < v.till - Sim.PAUSE end
    if v.phase ~= FIGHT then return false end
    if self.tokens >= 2 and self.jab and self.jab > front and self.jab <= reach then return true end
    local o, f = v[self.foe], v[self.me]
    local t = v.tick
    if o.act == WIND then
        local m = CLASSES[o.cls][o.slot]
        if (m.dmg > 0 or m.stop) and o.t1 > front and o.t1 <= reach then return true end
    elseif o.act == DASH then
        if o.t1 > front then return true end
    end
    for i = 1, 10 do
        local s = v.s[i]
        if s.on == 1 and s.who == self.foe and s.past == 0 then
            local to = s.v > 0 and 1 or -1
            local d = (f.x - s.x) * to - 380
            local at = t + max(1, floor(d / (s.v * to) + 1))
            if d > 0 and at > front and at <= reach then return true end
        end
    end
    return false
end

local function bound(self)
    local v = self.view
    local f = v[self.me]
    if v.phase ~= FIGHT or f.act == FREE or f.act == Sim.JUMP or (f.cancel or 0) > v.tick then return 0 end
    local ends = f.t1 - 1
    if f.act == WIND then
        if v.tick <= f.t0 + floor((f.t1 - f.t0) / 2) then return 0 end
        ends = ends + CLASSES[f.cls][f.slot].tRest
    end
    return min(ends, self.clock + AHEAD)
end

local parts = {}
function Link:Send(now)
    local me, T, C, N = self.me, self.T[self.me], self.C[self.me], self.N[self.me]
    local reach = max(self.clock + self.lead, T[N] or 0, bound(self))
    local from = N
    while from > 0 and T[from] > self.acked do from = from - 1 end
    local n = 0
    for i = from + 1, N do
        n = n + 1
        parts[n] = ("%d%s"):format(T[i], LETTER[C[i]])
    end
    local ht, hv = 0, 0
    for i = 1, 4 do if (self.markT[i] or 0) > ht then ht, hv = self.markT[i], self.markH[i] end end
    local text = ("%d~%d~%d~%d~%d~%d~%d~%s"):format(self.n + 1, self.clock, reach, self.known, self.mine, ht, hv % 1000003, table.concat(parts, "", 1, n))
    if not self.sendText(text) then return false end
    self.n = self.n + 1
    self.front, self.sentN, self.sentAt, self.urgent = max(self.front, reach), N, now, false
    self.tokens, self.sent = self.tokens - 1, self.sent + 1
    return true
end

local newT, newC = {}, {}
function Link:Receive(text)
    if self.stopped or #text > 260 then return end
    local n, m, f, ack, tr, ht, hv, list = text:match("^(%d+)~(%d+)~(%d+)~(%d+)~(%-?%d+)~(%d+)~(%d+)~([%da-z]*)$")
    n, m, f, ack, tr, ht, hv = tonumber(n), tonumber(m), tonumber(f), tonumber(ack), tonumber(tr), tonumber(ht), tonumber(hv)
    if not n or n <= self.got then return end
    if f < self.known or f < m + self.lead or f > m + max(self.lead + 12, AHEAD) or ack > self.front or m > self.clock + 400 then return end
    if tr ~= UNKNOWN and (tr < -400 or tr > 400) then return end
    local count, last, new = 0, 0, 0
    for at, c in list:gmatch("(%d+)(%l)") do
        at, c = tonumber(at), CODE[c]
        if not c or at < last or at > f then return end
        count, last = count + 1, at
        if count > 60 then return end
        if at > self.known then
            new = new + 1
            newT[new], newC[new] = at, c
        end
    end
    local now = self.now()
    local clock = min(max(0, floor((now - self.start) * TPS)), self.known + HOLD)
    local gap = n > self.got + 1
    self.skips = self.skips + n - self.got - 1
    local slow = not gap and self.mine ~= UNKNOWN and clock - m - self.mine > GRACE and self.view.phase == FIGHT
    for i = 1, new do
        add(self, self.foe, newT[i], newC[i])
        if newC[i] == 18 then self.jab = newT[i] end
        if newT[i] <= self.v.tick then self.vok = false end
        if slow and newC[i] >= 3 and clock - newT[i] > GRACE then self.strikes = self.strikes + 1 end
    end
    self.got, self.known, self.heard, self.acked, self.theirs = n, f, now, max(self.acked, ack), tr
    self.trips = self.trips + 1
    self.trip[self.trips % WINDOW + 1] = clock - m
    local least, sum, seen = 9999, 0, min(self.trips, WINDOW)
    for i = 1, WINDOW do
        local v = self.trip[i]
        if v then
            sum = sum + v
            if v < least then least = v end
        end
    end
    self.mean = sum / seen
    self.mine = self.trips >= 4 and least or UNKNOWN
    self.shifted = self.shifted + 1
    if self.mine ~= UNKNOWN and tr ~= UNKNOWN and self.shifted > 2 then
        local v = max(0, (self.mine + tr) / 2 + self.mean - self.mine + .5) * TICK
        self.lag = self.lag and self.lag + (v - self.lag) * .25 or v
    end
    if self.mine ~= UNKNOWN and tr ~= UNKNOWN and self.shifted > WINDOW then
        local ahead = floor((least - tr) / 2)
        if ahead >= 3 then
            ahead = min(ahead - 1, HOLD)
            self.start = self.start + ahead * TICK
            for i = 1, WINDOW do if self.trip[i] then self.trip[i] = self.trip[i] - ahead end end
            self.mine, self.shifted = self.mine - ahead, 0
        end
    end
    if ht > 0 then
        local i = floor(ht / MARK) % 4 + 1
        if self.markT[i] == ht then
            if self.markH[i] % 1000003 ~= hv then self:Stop("disagree") return end
        elseif ht > (self.hisT[i] or 0) then self.hisT[i], self.hisH[i] = ht, hv end
    end
    if self.strikes >= STRIKES or self.skips > 12 + n / 5 then self:Stop("uneven") end
end

function Link:Update()
    if self.stopped then return end
    local now = self.now()
    self.tokens = min(CAP, self.tokens + max(0, now - self.filled) * REFILL)
    self.filled = now
    local goal = max(0, floor((now - self.start) * TPS))
    local cap = self.known + HOLD
    self.held = goal > cap and self.known > 0
    if goal > cap then
        if goal > cap + self.lead then self.start = self.start + (goal - cap - self.lead) * TICK end
        goal = cap
    end
    if goal < self.clock then goal = self.clock end
    self.clock = goal
    local g, v = self.g, self.v
    local sure = min(goal, self.known)
    if g.tick < sure and not self.done then
        while g.tick < sure do
            advance(self, g, self.ci, self.ch, self.outSure)
            if g.phase == Sim.OVER then
                self.done, self.won, self.final = true, Sim.Winner(g), Sim.Hash(g)
                break
            end
            if g.tick % MARK == 0 then
                local h = Sim.Hash(g)
                local i = floor(g.tick / MARK) % 4 + 1
                self.markT[i], self.markH[i] = g.tick, h
                if self.hisT[i] == g.tick and self.hisH[i] ~= h % 1000003 then self:Stop("disagree") return end
            end
        end
        local n = 0
        for i = 1, self.earlyN do
            if floor(self.early[i] / 256) > g.tick then
                n = n + 1
                self.early[n] = self.early[i]
            end
        end
        self.earlyN = n
    end
    if g.tick >= goal or self.done then self.view = g
    else
        if not self.vok or v.tick < g.tick then
            Sim.Copy(g, v)
            self.vi[1], self.vi[2], self.vh[1], self.vh[2] = self.ci[1], self.ci[2], self.ch[1], self.ch[2]
            self.vok = true
        end
        while v.tick < goal do advance(self, v, self.vi, self.vh, self.outEarly) end
        self.view = v
    end
    local silent = now - self.heard
    self.quiet = silent > WAIT
    if silent > LOST then self:Stop("lost") return end
    if self.laterHold and not full(self) then self:Hold(self.laterHold) end
    local beat = self.view.phase == FIGHT and BEAT or CALM
    local since = now - self.sentAt
    local spare = self.tokens
    if spare < 1 then return end
    local fresh = self.N[self.me] > self.sentN
    if self.urgent or closing(self) or spare >= 2 and since >= beat or since >= beat * 1.7
        or fresh and (spare >= 4 or spare >= 2 and now - self.freshAt >= GATHER) then self:Send(now) end
end

function Link:Delay()
    return self.lag or self.measured
end

function Link:Lean()
    local v = self.view
    local f, o = v[self.me], v[self.foe]
    if v.phase ~= FIGHT or f.act ~= FREE and f.act ~= Sim.JUMP and f.act ~= Sim.REST then return end
    local T, C, t = self.T[self.me], self.C[self.me], self.clock
    local i = self.N[self.me]
    while i > 0 and T[i] > t do i = i - 1 end
    local h, x = f.held, f.x
    local dir, nextJab = f.dir, f[8]
    local land = f.act == Sim.JUMP and f.t1 or 0
    local resume = f.act == Sim.REST and f.t1 or 0
    local queued = f.nxt ~= 0 and f.nxt ~= 7 and f.nxt ~= 8 and able(f, f.nxt, max(t + 1, resume, land), t)
    for at = t + 1, t + self.lead - 1 do
        while T[i + 1] and T[i + 1] <= at do
            i = i + 1
            local c = C[i]
            if c < 10 then h = c
            elseif c == 18 then
                if at >= nextJab then
                    local jab = CLASSES[f.cls][8]
                    nextJab = at + jab.tCd
                    if at >= land then resume = max(at, resume) + jab.tRest else queued = false end
                end
            elseif at < land then queued = c ~= 17 and able(f, c - 10, land, t)
            elseif able(f, c - 10, at, t) then
                if c == 17 then land = max(at, resume) + Sim.JUMP_T
                else resume = t + self.lead + 1 end
            end
        end
        if at >= resume and (not queued or at < land) then x = x + Sim.Walk(f, h, at, at < land) end
    end
    if t >= o.veil and t >= f.veil then
        local room = max(0, (o.x - f.x) * dir - Sim.BODY)
        if (x - f.x) * dir > room then x = f.x + dir * room end
    end
    return max(Sim.LEFT, min(Sim.RIGHT, x)) - f.x, resume > t + self.lead and 0 or h
end

local Path = {}
Path.__index = Path
Brawl.Path = Path
local FADE, GLIDE, EASE, SNAP = 9, 4500, .35, 2600
function Path.New() return setmetatable({ off = 0, lean = 0, ease = 0, l0 = 0, l1 = 0 }, Path) end
function Path:Reset() self.at, self.off, self.lean, self.ease, self.l0, self.l1, self.lt = nil, 0, 0, 0, 0, 0, nil end
function Path:Step(link, p, at, dt)
    local x, off = link:Where(p, at), self.off
    if self.at then
        off = at - self.at < 40 and off + self.x - link:Where(p, self.at) or 0
        if off > SNAP or off < -SNAP then off = 0 end
    end
    self.at, self.x = at, x
    local hold
    if p == link.me and link.lead > 0 then
        local t, want = link.view.tick, nil
        want, hold = link:Lean()
        if want then
            if t ~= self.lt then self.l0, self.lt = self.lt == t - 1 and self.l1 or want, t end
            self.l1 = want
            self.ease = min(1, self.ease + dt / EASE)
            local lean = (self.l0 + (want - self.l0) * max(0, min(1, at - t + 1))) * self.ease
            local d, most = lean - self.lean, dt * TPS * 110
            if d > most then off = off - d + most elseif d < -most then off = off - d - most end
            self.lean = lean
        else off, self.lean, self.ease, self.lt = off + self.lean, 0, 0, nil end
    end
    local back = off * (1 - exp(-dt * FADE))
    self.off = off - max(-dt * GLIDE, min(dt * GLIDE, back))
    return max(Sim.LEFT, min(Sim.RIGHT, x + self.lean + self.off)) / 10, hold
end

local Solo = { Where = where, Time = shown, Coming = coming }
Solo.__index = Solo
Brawl.Solo = Solo

function Solo.New(o)
    local self = setmetatable({}, Solo)
    self.me, self.foe, self.lead = 1, 2, 0
    self.start, self.now, self.event = o.start, o.now, o.event
    self.g = Sim.New(o.classes[1], o.classes[2], 0)
    self.view, self.clock = self.g, 0
    trail(self, self.g)
    self.bot = Brawl.Bot.New(o.level, o.seed)
    self.want, self.queue, self.qn = 0, {}, 0
    self.solo = true
    if o.practice then self:Reset(1) end
    return self
end
local SPAN, BLOCKS = TPS, 4
local function remember(self, h, k, other, move)
    local film, g = self.film, self.g
    local offset = g.tick - film.first
    local block = floor(offset / SPAN) % BLOCKS + 1
    local at = offset % SPAN + 1
    local clip = film[block]
    if not clip then
        clip = { start = Sim.Blank(), {}, {}, {}, {} }
        film[block] = clip
    end
    if at == 1 then Sim.Copy(g, clip.start) end
    clip[1][at], clip[2][at], clip[3][at], clip[4][at] = h, k, other, move
end
function Solo:EndReplay()
    if not self.review then return end
    self.view, self.clock, self.review = self.g, self.g.tick, nil
    self.start = self.now() - self.clock * TICK
    self.want, self.qn = 0, 0
    trail(self, self.g)
end
function Solo:Replay()
    if self.review then self:EndReplay() return true end
    if not self.practice or self.pausedAt or self.stopped then return end
    local film, now = self.film, self.g.tick
    if now - film.first < 8 then return end
    local first = max(0, floor((now - film.first - 1) / SPAN) - BLOCKS + 1)
    local clip = film[first % BLOCKS + 1]
    film.copy = Sim.Copy(clip.start, film.copy or Sim.Blank())
    self.view, self.clock, self.review = film.copy, film.copy.tick, film.copy.tick
    self.want, self.qn, self.subtick = 0, 0, 0
    self.k1, self.k2, self.k3, self.k4, self.keyAt = nil, nil, nil, nil, nil
    self.start = self.now()
    trail(self, self.view)
    return true
end
local function replay(self)
    local film, g = self.film, self.view
    if g.tick >= self.g.tick then self:EndReplay() return end
    local time = self.review + (self.now() - self.start) * TPS * .5
    local target = min(self.g.tick, floor(time), g.tick + 8)
    while g.tick < target do
        local offset = g.tick - film.first
        local clip = film[floor(offset / SPAN) % BLOCKS + 1]
        local at = offset % SPAN + 1
        if g.phase == FIGHT then g.till = g.tick + Sim.ROUND end
        self.want = clip[1][at]
        local press = clip[2][at]
        if press ~= 0 then
            self.k1, self.k2, self.k3, self.k4, self.keyAt = self.k2, self.k3, self.k4, press, g.tick + 1
        end
        Sim.Step(g, self.want, press, clip[3][at], clip[4][at], self.event)
        mark(self, g)
    end
    self.clock, self.subtick = g.tick, max(0, min(1, time - g.tick))
end
function Solo:Reset(mode)
    self:EndReplay()
    local old = self.g
    local g = Sim.New(old[1].cls, old[2].cls, 0)
    self.practice, self.g, self.view, self.qn = mode, g, g, 0
    self.film = self.film or {}
    self.film.first = old.tick
    g.tick, g.phase, g.till = old.tick, Sim.FIGHT, old.tick + Sim.ROUND
    if mode ~= 3 then
        g[1].x, g[2].x = Sim.MID - 610, Sim.MID + 610
        g[1].res, g[1].fin = 1000, Sim.FULL
    end
    self.bot = Brawl.Bot.New(self.bot.level, self.bot.r)
    trail(self, g)
    if old.tick > 0 then self.event(g.tick, E.NEXT, 0, 1, 0, 0) end
end
function Solo:Hold(h) if not self.review then self.want = h end end
function Solo:Press(k)
    if self.review or self.qn >= 3 then return end
    self.qn = self.qn + 1
    self.queue[self.qn] = k
    local at = self.g.tick + self.qn
    return at, at - 1
end
function Solo:Stop() self.stopped = true end
function Solo:Pause(on)
    if on and not self.pausedAt then self.pausedAt = self.now()
    elseif not on and self.pausedAt then self.start, self.pausedAt = self.start + self.now() - self.pausedAt, nil end
end
function Solo:Update()
    if self.stopped or self.pausedAt then return end
    if self.review then replay(self) return end
    local g = self.g
    local goal = max(0, floor((self.now() - self.start) * TPS))
    if goal - g.tick > 8 then
        self.start = self.start + (goal - g.tick - 8) * TICK
        goal = g.tick + 8
    end
    while g.tick < goal do
        if self.practice then
            if g.phase == PAUSED and g.tick >= g.till - Sim.PAUSE + TPS then
                self:Reset(self.practice)
                g = self.g
            end
            if g.phase == FIGHT then g.till = g.tick + Sim.ROUND end
        end
        local h, k = 0, 0
        if not self.practice or self.practice == 3 then h, k = Brawl.Bot.Act(self.bot, g, 2)
        elseif self.practice == 2 and g[2].broken == 0 and (g[2].held == Sim.GUARD or g[2].guard == Sim.FULL) then h = Sim.GUARD end
        local press = 0
        if g.phase ~= FIGHT and (g.phase ~= Sim.READY or g.till - g.tick > 6) then self.qn = 0 end
        if self.qn > 0 and g.phase == FIGHT then
            press = self.queue[1]
            for i = 2, self.qn do self.queue[i - 1] = self.queue[i] end
            self.qn = self.qn - 1
        end
        if self.practice then remember(self, self.want, press, h, k) end
        Sim.Step(g, self.want, press, h, k, self.event)
        mark(self, g)
    end
    self.clock = g.tick
end
function Solo:Delay() return 0 end
