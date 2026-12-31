local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not (Brawl and Brawl.Sim and Games.Base and Games.Loop) then return end

local FDJ = Games.Base
local Kit, C = FDJ.Kit, FDJ.Colors
local Sim, CLASSES = Brawl.Sim, Brawl.Classes
local MEDIA = Games.Media
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local floor, max, min, abs, sin, random, exp, pi = math.floor, math.max, math.min, math.abs, math.sin, math.random, math.exp, math.pi
local IDLE = { ready = true, walk = true, back = true }

local Scene = { W = 898, H = 599, FLOOR = 470, BODY = 370 }
Brawl.Scene = Scene
local W, H, FLOOR, BODY = Scene.W, Scene.H, Scene.FLOOR, Scene.BODY
local SIDE = 1.25
local CHEST, HEAD = FLOOR - 165, FLOOR - 306

local FX = {
    frost = { .45, .82, 1 }, fire = { 1, .50, .14 }, shadow = { .66, .38, 1 }, holy = { 1, .86, .44 }, nature = { .50, .96, .38 },
    storm = { .52, .74, 1 }, arcane = { .90, .55, 1 }, steel = { 1, .95, .86 },
}
local CELL = {
    slash = { 0, 0, 256, 256 }, bubble = { 256, 0, 256, 256 }, burst = { 512, 0, 256, 256 }, ring = { 768, 0, 256, 256 },
    orb = { 0, 256, 128, 128 }, comet = { 128, 256, 128, 128 }, arrow = { 256, 256, 128, 128 }, hammer = { 384, 256, 128, 128 },
    claws = { 512, 256, 128, 128 }, smoke = { 640, 256, 128, 128 }, shard = { 768, 256, 128, 128 }, totem = { 896, 256, 128, 128 },
    flame = { 0, 384, 128, 128 }, rune = { 128, 384, 256, 128 }, bolt = { 384, 384, 256, 128 }, beam = { 640, 384, 256, 128 }, glint = { 896, 384, 128, 128 },
}
local function cut(t, name, flip)
    local c = CELL[name]
    local l, r, u, d = (c[1] + .5) / 1024, (c[1] + c[3] - .5) / 1024, (c[2] + .5) / 512, (c[2] + c[4] - .5) / 512
    if flip then l, r = r, l end
    t:SetTexCoord(l, r, u, d)
end
local function free(t)
    if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) t:SetTexelSnappingBias(0) end
end
local function art(parent, name, layer, sub, blend)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(MEDIA .. "br-fx", nil, nil, "TRILINEAR")
    free(t)
    if name then cut(t, name) end
    t:SetBlendMode(blend or "ADD")
    return t
end

local SETS = {
    WARRIOR = { 16959, 16960, 16961, 16962, 16963, 16964, 16965, 16966 },
    PALADIN = { 16951, 16952, 16953, 16954, 16955, 16956, 16957, 16958 },
    HUNTER = { 16935, 16936, 16937, 16938, 16939, 16940, 16941, 16942 },
    ROGUE = { 16832, 16905, 16906, 16907, 16908, 16909, 16910, 16911 },
    PRIEST = { 16919, 16920, 16921, 16922, 16923, 16924, 16925, 16926 },
    SHAMAN = { 16943, 16944, 16945, 16946, 16947, 16948, 16949, 16950 },
    MAGE = { 16818, 16912, 16913, 16914, 16915, 16916, 16917, 16918 },
    WARLOCK = { 16927, 16928, 16929, 16930, 16931, 16932, 16933, 16934 },
    DRUID = { 16897, 16898, 16899, 16900, 16901, 16902, 16903, 16904 },
}
local RACES = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8 }
local CASTING = {
    WARRIOR = { "Orc", 2 }, PALADIN = { "Human", 2 }, HUNTER = { "NightElf", 3 }, ROGUE = { "Human", 3 }, PRIEST = { "Troll", 3 },
    SHAMAN = { "Orc", 2 }, MAGE = { "Human", 3 }, WARLOCK = { "Scourge", 2 }, DRUID = { "NightElf", 2 },
}

local ANIM = {
    stand = { 0 }, ready = { 26, 25, 0 }, walk = { 4 }, back = { 13, 4 }, run = { 143, 5, 4 },
    duck = { 115, 141, 24, 25, 0 }, guard = { 24, 21, 20, 25, 0 }, roll = { 30, 38, 37, 0 }, leap = { 38, 37, 30, 0 }, stun = { 14, 8, 0 }, hurt = { 9, 8, 14 },
    windmelee = { 27, 28, 26, 25, 0 }, windcast = { 51, 31, 124, 0 }, windomni = { 52, 31, 125, 0 }, windbow = { 109, 105, 29, 51, 0 },
    hitquick = { 672, 16, 117, 17 }, quick = { 17, 16 }, hitheavy = { 58, 18, 17, 16 }, kick = { 95, 118, 16 }, cast = { 53, 32, 16 }, omni = { 54, 33, 32, 16 }, bow = { 46, 47, 53, 16 }, thrown = { 107, 53, 16 },
    dead = { 1, 6 }, lie = { 6, 1 }, win = { 68, 74 }, lose = { 77, 75 }, bash = { 59, 24, 17, 16 },
}
local AFTER = {
    dead = "lie", win = "stand", lose = true, duck = true, guard = true, stun = true, hitquick = "ready", quick = "ready", hitheavy = "ready", kick = "ready",
    bash = "ready", cast = "ready", omni = "ready", bow = "ready", thrown = "ready", roll = "ready",
}

local root, room, front, back, call
local actors = {}
local pool, nums = {}, {}
local shake = 0

local Actor = {}
Actor.__index = Actor

local function quiet(fn, ...) return pcall(fn, ...) end
local function yes(v) return not FDJ.Secret(v) and v and true or false end

function Actor:Model(kind)
    local m = self[kind]
    if m == nil then
        local ok, made = pcall(CreateFrame, kind, nil, self.body)
        if not ok or not made then self[kind] = false return end
        m = made
        self[kind] = m
        m:SetAllPoints(self.body)
        m:EnableMouse(false)
        m:Hide()
        m:SetFrameLevel(self.body:GetFrameLevel() + 1)
        quiet(function() m:SetKeepModelOnHide(true) end)
        pcall(m.SetScript, m, "OnModelLoaded", function() self:Loaded(m) end)
        pcall(m.SetScript, m, "OnAnimFinished", function() self:Finished(m) end)
    end
    return m or nil
end
function Actor:Loaded(m)
    if self.live ~= m then return end
    self.has, self.now, self.snap, self.punchFrame = {}, nil, nil, nil
    quiet(function() m:SetPortraitZoom(0) end)
    quiet(function() m:SetSheathed(false) end)
    quiet(function() m:SetFacing(self.angle) end)
    if self.bare and self.dress then
        self.bare = nil
        self.dress(m)
    end
    self:Play(self.pose or "stand")
end
function Actor:Finished(m)
    local after = AFTER[self.pose or ""]
    if self.live ~= m or not after or GetTime() - (self.since or 0) < .25 then return end
    if after == true then
        self.now = nil
        self:Play(self.pose)
    else pcall(m.SetAnimation, m, self:Pick(after)) end
end
function Actor:Use(m, dress)
    for _, kind in ipairs({ "PlayerModel", "DressUpModel" }) do
        local o = self[kind]
        if o and o ~= m then o:Hide() end
    end
    self.live, self.dress, self.bare, self.refit = m, dress, true, nil
    self.hood:SetShown(m == nil)
    if not m then return end
    m:Show()
    if dress then dress(m) end
    self:Loaded(m)
    self.bare = true
    if not dress then return end
    for _, wait in ipairs({ .5, 1.2, 3 }) do
        C_Timer.After(wait, function()
            if self.live ~= m or self.dress ~= dress or not m:IsVisible() then return end
            self.refit = true
            if IDLE[self.pose] or self.pose == "stand" then self:Play(self.pose) end
        end)
    end
end
local function hasModel(m)
    if not (m and m.GetModelFileID) then return m ~= nil end
    local ok, file = pcall(m.GetModelFileID, m)
    if not ok or FDJ.Secret(file) then return true end
    return file ~= nil and file ~= 0
end
function Actor:Check(m, step)
    local spec = self.spec
    C_Timer.After(1.4, function()
        if self.spec ~= spec or self.live ~= m or not m:IsVisible() or hasModel(m) then return end
        self:Look(step + 1)
    end)
end
local function wear(list, clear)
    return function(o)
        if clear then quiet(function() o:Undress() end) end
        for _, g in ipairs(list) do quiet(function() o:TryOn("item:" .. (type(g) == "table" and g[1] or g), type(g) == "table" and g[2] or nil) end) end
    end
end
local function fetch(list)
    if not (C_Item and C_Item.RequestLoadItemDataByID) then return end
    for _, g in ipairs(list) do pcall(C_Item.RequestLoadItemDataByID, type(g) == "table" and g[1] or g) end
end
function Scene.ReadLook(text)
    local race, sex, class, gear = tostring(text):match("^(%a+)~([23])~(%u+)~([%do,]*)$")
    if not race or not RACES[race] or not CLASSES[class] or #gear > 140 then return end
    local look = { race = race, sex = tonumber(sex), class = class, gear = {} }
    for item, off in gear:gmatch("(%d+)(o?)") do
        if #item > 7 or #look.gear >= 13 then break end
        look.gear[#look.gear + 1] = { tonumber(item), off == "o" and "SECONDARYHANDSLOT" or nil }
    end
    return look
end
function Actor:Twin(race, sex, list, clear)
    local _, mine = UnitRace("player")
    local twin = race == mine and sex == UnitSex("player")
    local m = self:Model("DressUpModel")
    if not m or not m.TryOn or not twin and not m.SetCustomRace then return false end
    m:Show()
    if not quiet(function() m:SetUnit("player") end) then m:Hide() return false end
    if not twin and not quiet(function() m:SetCustomRace(RACES[race], sex - 2) end) then m:Hide() return false end
    fetch(list)
    self:Use(m, wear(list, clear))
    return true
end
function Actor:Double(race, sex)
    local set = Games.Stage and Games.Stage.DOUBLES and Games.Stage.DOUBLES[race or ""]
    local id = set and set[sex == 3 and 2 or 1]
    local m = id and self:Model("PlayerModel")
    if not m then return false end
    m:Show()
    if not quiet(function() m:SetDisplayInfo(id) end) then m:Hide() return false end
    self:Use(m)
    return true
end
function Actor:Look(step)
    local s = self.spec
    if not s or not root:IsVisible() then return end
    step = step or 1
    if s.kind == "me" then
        local m = step == 1 and self:Model("DressUpModel")
        if m then
            m:Show()
            if quiet(function() m:SetUnit("player") end) then
                local _, class = UnitClass("player")
                self:Use(m, class == s.class and function(o) quiet(function() o:Dress() end) end or wear(SETS[s.class], false))
                if class ~= s.class then fetch(SETS[s.class]) end
                self:Check(m, 1)
                return
            end
        end
    elseif s.kind == "bot" then
        local r = CASTING[s.class]
        if step == 1 and self:Twin(r[1], r[2], SETS[s.class], true) then self:Check(self.live, 1) return end
        if step <= 2 and self:Double(r[1], r[2]) then self:Check(self.live, 2) return end
    elseif s.who then
        local Stage = Games.Stage
        local unit = step == 1 and Stage and Stage.UnitFor and Stage.UnitFor(s.who)
        if unit and (not UnitIsVisible or yes(UnitIsVisible(unit))) then
            local m = self:Model("PlayerModel")
            if m then
                m:Show()
                local ok, done = pcall(function() return m:SetUnit(unit) end)
                if ok and done ~= false then
                    self:Use(m)
                    self:Check(m, 1)
                    return
                end
                m:Hide()
            end
        end
        local look = s.look
        if step <= 2 and look and self:Twin(look.race, look.sex, look.gear, true) then self:Check(self.live, 2) return end
        local race, sex
        if look then race, sex = look.race, look.sex elseif Stage and Stage.RaceOf then race, sex = Stage.RaceOf(s.who) end
        if step <= 3 and race and self:Double(race, sex) then self:Check(self.live, 3) return end
    end
    self:Use(nil)
end
function Actor:Set(spec)
    local key = spec and table.concat({ spec.kind, tostring(spec.who), spec.class or "", spec.look and spec.look.race .. spec.look.sex .. #spec.look.gear or "" }, ":") or ""
    if key == self.key and self.live ~= nil then return end
    self.key, self.spec = key, spec
    self.pose, self.now = "stand", nil
    if spec then self:Look() else self:Use(nil) end
end
function Actor:Tint(r, g, b)
    self.r, self.g, self.b = r, g, b
    self.ring:SetVertexColor(r, g, b)
    self.bubble:SetVertexColor(r, g, b)
end
function Actor:Pick(pose)
    local id = self.has[pose]
    if id then return id end
    local m, list = self.live, ANIM[pose] or ANIM.stand
    if pose == "hitquick" and not m.HasAnimation then return 16 end
    id = list[#list]
    for i = 1, #list do
        local ok, has = true, true
        if m.HasAnimation then ok, has = pcall(m.HasAnimation, m, list[i]) end
        if ok and has then id = list[i] break end
    end
    self.has[pose] = id
    return id
end
function Actor:Punch(age, span)
    local m = self.live
    if not m or not m.FreezeAnimation or self.punchFrame == false then return end
    local reach = self.now == 672 and 300 or 340
    local frame
    if age < 2 then
        local u = 1 - max(0, age) / 2
        frame = reach - (reach - 70) * u * u
    else
        local u = min(1, (age - 2) / (span - 2))
        frame = reach + 175 * u * u
    end
    frame = floor(frame + .5)
    if frame == self.punchFrame then return end
    local ok, done = pcall(m.FreezeAnimation, m, self.now, 0, frame)
    if ok and done ~= false then self.punchFrame = frame
    else
        if self.punchFrame then pcall(m.SetAnimation, m, self.now) end
        self.punchFrame = false
    end
end
function Actor:Play(pose, instant)
    local jabChanged = (self.pose == "hitquick") ~= (pose == "hitquick")
    local tucked = pose == "duck"
    local snap = instant or tucked or self.pose == "duck" or pose == "hitquick" or pose == "leap" or self.pose == "leap"
    self.pose = pose
    if tucked ~= self.tucked then
        self.tucked = tucked
        self.hood:SetHeight(tucked and 205 or 330)
    end
    local m = self.live
    if not m then return end
    if self.refit and (IDLE[pose] or pose == "stand") then
        self.refit, self.now = nil, nil
        self.dress(m)
    end
    local id = self:Pick(pose)
    local low = tucked and id ~= 115 and id ~= 141
    if self.low ~= low then
        self.low = low
        self.body:SetHeight(low and 245 or BODY)
    end
    if self.now == id and not jabChanged and not (pose == "hitquick" and instant) then return end
    if m.SetDoBlend and self.snap ~= snap then
        pcall(m.SetDoBlend, m, not snap)
        self.snap = snap
    end
    self.now, self.since, self.punchFrame = id, GetTime(), nil
    pcall(m.SetAnimation, m, id)
    if pose == "hitquick" and self.jabFrom then self:Punch(0) end
end
function Actor:Face(a)
    if self.angle == a then return end
    self.angle = a
    local m = self.live
    if m then pcall(m.SetFacing, m, a) end
end
function Actor:At(x, y)
    if self.x == x and self.y == y then return end
    self.x, self.y = x, y
    self.body:ClearAllPoints()
    self.body:SetPoint("BOTTOM", root, "TOPLEFT", x, -(FLOOR - y + BODY * .1))
    self.shadow:ClearAllPoints()
    self.shadow:SetPoint("CENTER", root, "TOPLEFT", x, -FLOOR)
    self.ring:ClearAllPoints()
    self.ring:SetPoint("CENTER", root, "TOPLEFT", x, -FLOOR)
end

local function actor(i)
    local a = setmetatable({ slot = i, angle = i == 1 and SIDE or -SIDE, has = {}, wobble = 0, guard = 0, fade = 1, push = 0, path = Brawl.Path.New() }, Actor)
    a.shadow = back:CreateTexture(nil, "BACKGROUND")
    a.shadow:SetTexture(UI .. "glow-soft")
    a.shadow:SetVertexColor(0, 0, 0, .85)
    a.shadow:SetSize(210, 56)
    free(a.shadow)
    a.ring = back:CreateTexture(nil, "BORDER")
    a.ring:SetTexture(UI .. "stage-floor")
    a.ring:SetBlendMode("ADD")
    a.ring:SetSize(218, 72)
    a.ring:SetAlpha(.75)
    free(a.ring)
    a.body = CreateFrame("Frame", nil, root)
    a.body:SetSize(BODY, BODY)
    a.hood = a.body:CreateTexture(nil, "ARTWORK")
    a.hood:SetTexture(MEDIA .. "st-hood", nil, nil, "TRILINEAR")
    a.hood:SetSize(190, 330)
    free(a.hood)
    a.hood:SetPoint("BOTTOM", i == 1 and -4 or 4, 30)
    if i == 1 then a.hood:SetTexCoord(1, 0, 0, 1) end
    a.hood:Hide()
    a.bubble = art(front, "bubble", "ARTWORK", 1)
    a.bubble:SetSize(210, 318)
    a.bubble:Hide()
    a.ward = art(front, "bubble", "ARTWORK", 2)
    a.ward:SetVertexColor(FX.holy[1], FX.holy[2], FX.holy[3])
    a.ward:SetSize(228, 336)
    a.ward:Hide()
    a.chill = art(back, "rune", "ARTWORK", 1)
    a.chill:SetVertexColor(FX.frost[1], FX.frost[2], FX.frost[3])
    a.chill:SetSize(176, 58)
    a.chill:Hide()
    a.dizzy = {}
    for k = 1, 3 do
        local s = art(front, "glint", "OVERLAY", 2)
        s:SetVertexColor(1, .86, .36)
        s:SetSize(30, 30)
        s:Hide()
        a.dizzy[k] = s
    end
    a:Tint(1, 1, 1)
    return a
end

local function grab()
    for i = 1, #pool do if not pool[i].on then return pool[i] end end
    if #pool >= 64 then return end
    local p = { t = art(front, nil, "OVERLAY", 0) }
    pool[#pool + 1] = p
    return p
end
local function puff(name, x, y, w, h, r, g, b, life, o)
    local p = grab()
    if not p then return end
    p.on, p.age, p.life, p.x, p.y, p.w, p.h = true, 0, life, x, y, w, h
    p.vx, p.vy, p.grow, p.alpha, p.fall, p.rot, p.spin, p.wait, p.pin, p.dx, p.dy = 0, 0, 0, 1, 0, 0, 0, 0, nil, 0, 0
    local flip = false
    if o then
        p.vx, p.vy, p.grow, p.alpha, p.fall = o.vx or 0, o.vy or 0, o.grow or 0, o.alpha or 1, o.fall or 0
        p.rot, p.spin, p.wait, p.pin, flip = o.rot or 0, o.spin or 0, o.wait or 0, o.pin, o.flip
        if p.pin then p.dx, p.dy = x - (p.pin.x or 0), y - FLOOR + (p.pin.lift or 0) end
    end
    if not Games.Motion() then
        p.vx, p.vy, p.spin, p.grow, p.fall = 0, 0, 0, 0, 0
        p.alpha = p.alpha * .65
    end
    cut(p.t, name, flip)
    p.t:SetBlendMode(name == "smoke" and "BLEND" or "ADD")
    p.t:SetVertexColor(r, g, b)
    p.t:SetRotation(p.rot)
    p.t:SetSize(w, h)
    p.t:SetAlpha(p.wait > 0 and 0 or p.alpha)
    p.t:ClearAllPoints()
    p.t:SetPoint("CENTER", root, "TOPLEFT", x, -y)
    p.t:Show()
    p.still = p.vx == 0 and p.vy == 0 and not p.pin
    return p
end
local function stepPuffs(dt)
    local moving = Games.Motion()
    for i = 1, #pool do
        local p = pool[i]
        if p.on then
            if p.wait > 0 then p.wait = p.wait - dt
            else
                p.age = p.age + dt
                local k = p.age / p.life
                if k >= 1 then
                    p.on = false
                    p.t:Hide()
                else
                    if p.pin then
                        p.t:ClearAllPoints()
                        p.t:SetPoint("CENTER", root, "TOPLEFT", (p.pin.x or 0) + p.dx + p.age * p.vx, -(FLOOR + p.dy - (p.pin.lift or 0) + p.age * p.vy))
                    elseif moving and not p.still then
                        p.vy = p.vy + p.fall * dt
                        p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                        p.t:ClearAllPoints()
                        p.t:SetPoint("CENTER", root, "TOPLEFT", p.x, -p.y)
                    end
                    if moving and p.grow ~= 0 then
                        local s = 1 + p.grow * (1 - (1 - k) * (1 - k))
                        p.t:SetSize(max(1, p.w * s), max(1, p.h * s))
                    end
                    if moving and p.spin ~= 0 then
                        p.rot = p.rot + p.spin * dt
                        p.t:SetRotation(p.rot)
                    end
                    p.t:SetAlpha(p.alpha * (1 - k * k))
                end
            end
        end
    end
end
local SPRAY = {}
local STREAK = { grow = -.64 }
local ANGLES = { 0, .48, -.35, .91, -.76 }
local function streaks(x, y, to, col, count, size, slope)
    if not Games.Motion() then return end
    for k = 1, count do
        local angle = ANGLES[k] + slope
        local dx, dy = math.cos(angle) * to, -sin(angle)
        local w = size * (k == 1 and 1 or k <= 3 and .74 or .52)
        STREAK.vx, STREAK.vy = dx * w * 4, dy * w * 4
        STREAK.rot, STREAK.flip, STREAK.alpha = angle * to, to < 0, k == 1 and .95 or .8
        puff("comet", x + dx * w * .28, y + dy * w * .28, w, w * .19, col[1], col[2], col[3], .16 + k * .01, STREAK)
    end
end
local function spray(x, y, n, c, speed, to)
    if not Games.Motion() then return end
    for _ = 1, n do
        local a, v = random() * 2 * pi, speed * (.35 + random() * .9)
        local s = 5 + random() * 9
        SPRAY.vx, SPRAY.vy, SPRAY.fall, SPRAY.grow = math.cos(a) * v + (to or 0) * speed * .8, sin(a) * v - speed * .3, 420, -.5
        puff("orb", x, y, s, s, c[1], c[2], c[3], .28 + random() * .34, SPRAY)
    end
end

local function word(x, y, text, size, r, g, b, life, owner, rise)
    local n
    for i = 1, #nums do if not nums[i].on then n = nums[i] break end end
    if not n then
        if #nums >= 16 then return end
        n = { fs = Kit.Text(front, 20, C.white, "CENTER") }
        n.fs:SetShadowColor(0, 0, 0, .95)
        n.fs:SetShadowOffset(2, -2)
        nums[#nums + 1] = n
    end
    n.on, n.age, n.life, n.x, n.y, n.owner, n.rise = true, 0, life or .9, x, y, owner, rise or 62
    if n.now ~= size then
        n.now = size
        Kit.SetFont(n.fs, size)
        n.fs:SetShadowColor(0, 0, 0, .95)
    end
    n.fs:SetTextColor(r, g, b)
    n.fs:SetText(text)
    n.fs:SetAlpha(1)
    n.fs:ClearAllPoints()
    n.fs:SetPoint("CENTER", root, "TOPLEFT", x, -y)
    n.fs:Show()
    if size >= 26 then Games.Pop(n.fs, 1.5, .2) end
end
local function stepWords(dt)
    for i = 1, #nums do
        local n = nums[i]
        if n.on then
            n.age = n.age + dt
            local k = n.age / n.life
            if k >= 1 then
                n.on = false
                n.fs:Hide()
            else
                if Games.Motion() then
                    n.y = n.y - n.rise * (1 - k) * dt
                    n.fs:ClearAllPoints()
                    n.fs:SetPoint("CENTER", root, "TOPLEFT", n.x, -n.y)
                end
                n.fs:SetAlpha(k < .6 and 1 or (1 - k) / .4)
            end
        end
    end
end

local WORDS = { round = { 0, 0, 195, 80 }, KO = { 0, 86, 149, 166 }, TIME = { 155, 86, 322, 166 }, DRAW = { 0, 172, 178, 252 }, PERFECT = { 184, 172, 428, 252 } }
local DIGITS = { { 196, 0, 243, 80 }, { 244, 0, 306, 80 }, { 307, 0, 367, 80 }, { 368, 0, 429, 80 }, { 430, 0, 491, 80 } }
local function lay(t, c, x, k)
    t:SetTexCoord(c[1] / 512, c[3] / 512, c[2] / 256, c[4] / 256)
    t:SetSize((c[3] - c[1]) * k, (c[4] - c[2]) * k)
    t:ClearAllPoints()
    t:SetPoint("CENTER", call, "TOPLEFT", W / 2 + x * k, -248)
end
local function sizeCall(k, alpha)
    local c = call
    if c.kind == "FIGHT" then c.fight:SetSize(700 * k, 175 * k)
    elseif c.kind == "round" then
        local d = DIGITS[c.n] or DIGITS[5]
        local wide = 195 + (d[3] - d[1])
        lay(c.a, WORDS.round, -(wide - 195) / 2 - 3, k * 1.25)
        lay(c.b, d, (wide - (d[3] - d[1])) / 2 + 3, k * 1.25)
    else lay(c.a, WORDS[c.kind], 0, k * 1.6) end
    c:SetAlpha(alpha)
end
function Scene.Say(kind, n, hold)
    local c = call
    c.kind, c.n, c.hold, c.age, c.hit = kind, n, hold or .8, 0, false
    c.fight:SetShown(kind == "FIGHT")
    c.a:SetShown(kind ~= "FIGHT")
    c.b:SetShown(kind == "round")
    c:Show()
    if Games.Motion() then sizeCall(2.4, 0) else sizeCall(1, 1) end
end
function Scene.Hush() if call then call.age = nil call:Hide() end end
local function stepCall(dt)
    local c = call
    if not c.age then return end
    c.age = c.age + dt
    local a, hold = c.age, c.hold
    if not Games.Motion() then
        if a > hold + .3 then Scene.Hush() end
        return
    end
    if a < .11 then
        local p = a / .11
        sizeCall(2.4 - 1.4 * p * p, min(1, p * 1.5))
    elseif a < hold then
        if not c.hit then
            c.hit = true
            if c.kind ~= "round" then
                Scene.Flash(1, .62, .24)
                Scene.Shake(7)
                spray(W / 2, 248, 16, FX.fire, 460)
            end
        end
        local t = a - .11
        sizeCall(1 + .05 * t / hold - .08 * exp(-t / .05), 1)
    elseif a < hold + .2 then
        local q = (a - hold) / .2
        sizeCall(1.05 + .4 * q * q, 1 - q)
    else Scene.Hush() end
end

function Scene.Flash(r, g, b)
    if not Games.Motion() then return end
    front.flash:SetVertexColor(r, g, b)
    if front.fade:IsPlaying() then front.fade:Stop() end
    front.fade:Play()
end
function Scene.Shake(px)
    if Games.Motion() then shake = max(shake, px) end
end
local shaken = 0
local function stepShake(dt)
    if shake <= 0 then return end
    shake = shake - dt * 26
    shaken = shaken + dt
    if shake <= .3 or not Games.Motion() then
        shake = 0
        root.view:SetPoint("TOPLEFT", 0, 0)
        return
    end
    root.view:SetPoint("TOPLEFT", sin(shaken * 71) * shake, sin(shaken * 53) * shake * .45)
end

local function make()
    root = CreateFrame("Frame", nil, UIParent)
    root:Hide()
    Scene.root = root
    root:SetSize(W, H)
    if root.SetClipsChildren then root:SetClipsChildren(true) end
    root.view = CreateFrame("Frame", nil, root)
    root.view:SetSize(W, H)
    root.view:SetPoint("TOPLEFT", 0, 0)
    room = root.view:CreateTexture(nil, "BACKGROUND")
    room:SetPoint("TOPLEFT", -10, 7)
    room:SetPoint("BOTTOMRIGHT", 10, -7)
    room:SetTexture(MEDIA .. "br-arena", nil, nil, "TRILINEAR")
    root.dim = root.view:CreateTexture(nil, "BORDER")
    root.dim:SetAllPoints()
    root.dim:SetColorTexture(.012, .010, .020, 1)
    root.dim:Hide()
    root.fires = {}
    for i, x in ipairs({ 71, 829 }) do
        for k = 1, 2 do
            local t = art(root.view, "flame", "ARTWORK", k)
            t:SetPoint("BOTTOM", root.view, "TOPLEFT", x + (k == 1 and -4 or 5), -232)
            t:SetSize(56, 70)
            root.fires[#root.fires + 1] = { t = t, at = i * 1.7 + k * 2.9, k = k }
        end
    end
    back = CreateFrame("Frame", nil, root)
    back:SetAllPoints(root.view)
    front = CreateFrame("Frame", nil, root)
    front:SetAllPoints(root.view)
    root.front = front
    front.edge = front:CreateTexture(nil, "BACKGROUND")
    front.edge:SetAllPoints(root)
    front.edge:SetTexture(MEDIA .. "st-edge")
    front.edge:SetVertexColor(0, 0, 0, .70)
    front.flash = front:CreateTexture(nil, "OVERLAY", nil, 7)
    front.flash:SetAllPoints(root)
    front.flash:SetColorTexture(1, 1, 1, 1)
    front.flash:SetBlendMode("ADD")
    front.flash:SetAlpha(0)
    front.fade = front.flash:CreateAnimationGroup()
    local a = front.fade:CreateAnimation("Alpha")
    a:SetFromAlpha(.30)
    a:SetToAlpha(0)
    a:SetDuration(.34)
    call = CreateFrame("Frame", nil, root)
    call:SetAllPoints(root)
    call:Hide()
    call.shade = call:CreateTexture(nil, "BACKGROUND")
    call.shade:SetTexture(UI .. "glow-soft")
    call.shade:SetVertexColor(0, 0, 0, .62)
    call.shade:SetSize(820, 330)
    call.shade:SetPoint("CENTER", call, "TOPLEFT", W / 2, -248)
    call.fight = call:CreateTexture(nil, "ARTWORK")
    call.fight:SetTexture(MEDIA .. "st-fight", nil, nil, "TRILINEAR")
    call.fight:SetPoint("CENTER", call, "TOPLEFT", W / 2 - 12, -248)
    for _, k in ipairs({ "a", "b" }) do
        call[k] = call:CreateTexture(nil, "ARTWORK", nil, k == "a" and 1 or 2)
        call[k]:SetTexture(MEDIA .. "br-words", nil, nil, "TRILINEAR")
    end
    actors[1], actors[2] = actor(1), actor(2)
    Scene.left, Scene.right = actors[1], actors[2]
    root.shots, root.zones = {}, {}
    root:SetScript("OnShow", function() for _, o in ipairs(actors) do if o.spec then o:Look() end end end)
    root:SetScript("OnHide", function() Scene.Reset() end)
end

local function layers()
    local base = root.win:GetFrameLevel() + 1
    if root.base == base then return end
    root.base = base
    root:SetFrameLevel(base)
    root.view:SetFrameLevel(base)
    back:SetFrameLevel(base + 1)
    for i, a in ipairs(actors) do
        a.body:SetFrameLevel(base + 6 - i * 2)
        for _, kind in ipairs({ "PlayerModel", "DressUpModel" }) do if a[kind] then a[kind]:SetFrameLevel(base + 7 - i * 2) end end
    end
    front:SetFrameLevel(base + 10)
    call:SetFrameLevel(base + 60)
end
function Scene.Mount(win)
    if not root then make() end
    if root.win ~= win then
        root.win, root.base = win, nil
        root:SetParent(win)
        root:ClearAllPoints()
        root:SetPoint("TOPLEFT", 1, -39)
        root:Show()
    end
    layers()
    return root
end
function Scene.Layers() if root and root.win then layers() end end
function Scene.Dim(a)
    root.dim:SetShown(a > 0)
    root.dim:SetAlpha(a)
end
function Scene.Cast(on)
    for _, a in ipairs(actors) do
        a.body:SetShown(on)
        a.shadow:SetShown(on)
        a.ring:SetShown(on)
    end
end
local function release(a)
    if a.pose == "hitquick" then a:Play("ready") end
    a.jabAt, a.jabEnd, a.priorJab, a.jabFrom = nil, nil, nil, nil
    a.jumpAt, a.takeoff, a.airborne, a.jumpCue = nil, nil, nil, nil
    a.hold, a.jolt, a.push, a.hurt = nil, nil, 0, nil
end
function Scene.Reset()
    if not root then return end
    for _, p in ipairs(pool) do p.on = false p.t:Hide() end
    for _, n in ipairs(nums) do n.on = false n.fs:Hide() end
    for _, s in pairs(root.shots) do
        s.live, s.key = false, nil
        s.trail:Hide()
        for k = 1, #s do s[k]:Hide() end
    end
    for _, z in pairs(root.zones) do
        z.key, z.x = nil, nil
        z.floor:Hide()
        z.post:Hide()
    end
    for _, a in ipairs(actors) do
        a.bubble:Hide()
        a.ward:Hide()
        a.chill:Hide()
        for k = 1, 3 do a.dizzy[k]:Hide() end
        release(a)
        a.guard, a.fade, a.mood, a.lift = 0, 1, nil, 0
        a.body:SetAlpha(1)
        a.ring:SetAlpha(.75)
        a.shadow:SetAlpha(1)
    end
    Scene.Hush()
    if front.fade:IsPlaying() then front.fade:Stop() end
    shake = 0
    root.view:SetPoint("TOPLEFT", 0, 0)
end
function Scene.Stand(x1, x2)
    for i, a in ipairs(actors) do
        a:At(i == 1 and x1 or x2, 0)
        a:Face(i == 1 and SIDE * .72 or -SIDE * .72)
        a.path:Reset()
        a.now = nil
        a:Play(a.mood or "stand")
    end
end

local function shape(m)
    local kind = m.kind
    if kind == "melee" then return "windmelee", m.slot == 3 and (m.id == 1766 and "kick" or "bash") or m.slot == 1 and "quick" or "hitheavy", 11 end
    if kind == "dash" then return "windmelee", "run", 0 end
    if kind == "parry" then return "guard", "guard", 0 end
    if m.fan or m.id == 3044 or m.id == 5116 or m.id == 19434 then return "windbow", "bow", 6 end
    if m.id == 853 or m.id == 24275 then return "windcast", "thrown", 9 end
    if kind == "area" or kind == "burst" or kind == "heal" or kind == "mend" or kind == "ward" or kind == "totem" or kind == "veil" or kind == "blink" then return "windomni", "omni", 7 end
    if kind == "leap" then return "ready", "leap", 0 end
    return "windcast", "cast", 7
end

local function posture(a, f, t, over, held)
    local act = f.act
    if over then return a.mood or "ready" end
    local spent = a.jabEnd and t >= a.jabEnd
    if a.jabAt and t < a.jabAt and not spent then return "hitquick" end
    if a.jumpAt and t < a.jumpAt then return "leap" end
    if Sim.Ducking(f, t, held) and (not a.jabAt or t >= a.jabAt) then return "duck" end
    if act == Sim.JUMP and (f.airTill or 0) > t and not spent then return "hitquick" end
    if a.hurt and (act == Sim.STUN or act == Sim.REST or act == Sim.FREE and held ~= Sim.GUARD and held ~= Sim.DUCK) then return "hurt" end
    if act == Sim.FREE or spent and act == Sim.REST and f.slot == 8 then
        if t < f.parry then return "guard" end
        if act == Sim.FREE and held == Sim.GUARD and f.broken == 0 then return "guard" end
        if held == 1 or held == 2 then
            local go = held == 1 and -1 or 1
            return t < f.veil and "run" or go == f.dir and "walk" or "back"
        end
        return "ready"
    elseif act == Sim.WIND or act == Sim.REST then
        if f.slot == 8 then return "hitquick" end
        if f.slot < 1 or f.slot > 5 then return "ready" end
        local wind, strike, early = shape(CLASSES[f.cls][f.slot])
        if act == Sim.WIND then return f.t1 - t > early and wind or strike end
        return strike == "run" and "ready" or strike
    elseif act == Sim.STUN then return "stun"
    elseif act == Sim.JUMP then return "leap"
    elseif act == Sim.ROLL then return "roll"
    elseif act == Sim.DASH then return "run"
    elseif act == Sim.SHOVE then return t < f.safe and "leap" or "run" end
    return "ready"
end

local function calm(a, pose, dt)
    if pose == a.pose or not (IDLE[pose] and IDLE[a.pose]) then a.wait = 0 return pose end
    a.wait = (a.wait or 0) + dt
    if a.wait < (a.pose == "ready" and .03 or .11) then return a.pose end
    a.wait = 0
    return pose
end

local function contact(a, duration, push)
    if not Games.Motion() then return end
    a.hold = max(a.hold or 0, duration)
    if push then a.jolt, a.joltTo = .055, push end
end
local function recoil(a, x, dt, pose)
    if not (a.hold or a.jolt or a.push ~= 0) then return end
    if not Games.Motion() then a.hold, a.jolt, a.push = nil, nil, 0 return end
    if a.hold then
        local drift = a.x - x
        if abs(drift) <= 12 and pose ~= "roll" and pose ~= "leap" and pose ~= "duck" then
            a.push = drift
            a.hold = a.hold > dt and a.hold - dt or nil
            return
        end
        a.hold = nil
    end
    local push = a.jolt and a.joltTo or 0
    if a.jolt then a.jolt = a.jolt > dt and a.jolt - dt or nil end
    local step = (push - a.push) * (1 - exp(-dt * (push ~= 0 and 30 or 13)))
    local cap = 10 * (1 - exp(-dt * 30))
    a.push = a.push + max(-cap, min(cap, step))
    if push == 0 and abs(a.push) < .05 then a.push = 0 end
end
local function opening(f, at)
    return f.act == Sim.FREE or f.act == Sim.REST and f.t1 <= at and f.nxt == 0
end
local LAND = { grow = .8, alpha = .62 }
local DUST = { vy = -42, grow = .6, alpha = .55 }
local function animate(a, f, t, at, dt, x, flip, mine, over, held)
    local lift = 0
    local active = f.act == Sim.REST and f.slot == 8 or f.act == Sim.JUMP and f.airTill > t
    if a.jabAt then
        if over or not active and (t >= a.jabAt or f.act ~= Sim.JUMP and not opening(f, a.jabAt)) then a.jabAt = nil end
    elseif active and not a.jabFrom and f[8] > t then
        local jab = CLASSES[f.cls][8]
        a.jabFrom = f[8] - jab.tCd
        a.jabEnd = a.jabFrom + (f.act == Sim.JUMP and Sim.AIR_JAB or jab.tRest)
    end
    if not active and not a.jabAt then a.jabFrom, a.jabEnd = nil, nil end
    if a.jumpAt and (over or f.act ~= Sim.JUMP and (t >= a.jumpAt or not opening(f, a.jumpAt))) then a.jumpAt = nil end
    local flying = not over and (a.jumpAt ~= nil or f.act == Sim.JUMP)
    if a.jumpAt then
        lift = Sim.Arc(at + 1 - a.jumpAt, a.jumpAt - a.takeoff)
    elseif flying then lift = Sim.Lift(f, at + 1)
    elseif f.act == Sim.ROLL then lift = sin(min(1, max(0, (at - f.t0) / Sim.ROLL_T)) * pi) * 24
    elseif f.act == Sim.SHOVE and t < f.safe then lift = sin(min(1, max(0, (at - f.t0) / 16)) * pi) * 72 end
    if flying or a.airborne and not over and f.act ~= Sim.STUN then a.lift = lift
    else a.lift = (a.lift or 0) + (lift - (a.lift or 0)) * (1 - exp(-dt * 40)) end
    if a.airborne and not flying and not over and f.act == Sim.FREE and Games.Motion() and t >= f.veil then
        puff("ring", x, FLOOR, 72, 15, a.r, a.g, a.b, .22, LAND)
        for sign = -1, 1, 2 do
            DUST.vx = sign * 121
            puff("smoke", x + sign * 18, FLOOR - 5, 43, 16, .86, .67, .43, .23, DUST)
        end
    end
    a.airborne = flying
    if a.lift < .4 and lift == 0 then a.lift = 0 end
    if a.hurt then
        a.hurt = a.hurt - dt
        if a.hurt <= 0 then a.hurt = nil end
    end
    local pose = posture(a, f, t, over, held)
    recoil(a, x, dt, pose)
    a:At(x + a.push, a.lift)
    local dir = flip and -f.dir or f.dir
    if f.act == Sim.SHOVE and t >= f.safe then dir = -dir end
    local want = dir * SIDE
    if a.angle ~= want then
        local d = want - a.angle
        local s = dt * 13
        a:Face(abs(d) <= s and want or a.angle + (d > 0 and s or -s))
    end
    a:Play(calm(a, pose, dt))
    if pose == "hitquick" and a.jabFrom then
        a:Punch(at + 1 - a.jabFrom, a.jabEnd - a.jabFrom)
    end
    local fade = t < f.veil and (mine and .38 or .04) or 1
    if a.fade ~= fade then
        local d = dt * 5
        a.fade = a.fade < fade and min(fade, a.fade + d) or max(fade, a.fade - d)
        a.body:SetAlpha(a.fade)
        a.ring:SetAlpha(.75 * a.fade)
        a.shadow:SetAlpha(a.fade)
    end
end

local function auras(a, f, t, dt, on)
    local up = on and (Sim.Guarding(f) or t < f.parry or t < f.counter)
    local charged = on and t < f.counter
    if charged ~= a.charged then
        a.charged = charged
        if charged then a.bubble:SetVertexColor(.75, .48, 1)
        else a.bubble:SetVertexColor(a.r, a.g, a.b) end
    end
    local goal = up and 1 or 0
    if a.guard ~= goal then
        a.guard = goal > a.guard and min(1, a.guard + dt * 11) or max(0, a.guard - dt * 8)
        a.bubble:SetShown(a.guard > 0)
        a.bubble:SetAlpha(a.guard * .62)
    end
    if a.guard > 0 then
        local s = t < f.parry and 1.08 or 1
        if a.bubbleAt ~= a.x or a.bubbleS ~= s then
            a.bubbleAt, a.bubbleS = a.x, s
            a.bubble:ClearAllPoints()
            a.bubble:SetPoint("CENTER", root, "TOPLEFT", a.x, -(FLOOR - 146))
            a.bubble:SetSize(210 * s, 318 * s)
        end
    end
    local ward = on and f.ward > 0 and t < f.wardT
    a.ward:SetShown(ward)
    if ward then
        a.ward:ClearAllPoints()
        a.ward:SetPoint("CENTER", root, "TOPLEFT", a.x, -(FLOOR - 146 - a.lift))
        a.ward:SetAlpha(.22 + .34 * f.ward / 140)
    end
    local cold = on and t < f.slow
    a.chill:SetShown(cold)
    if cold then
        a.chill:ClearAllPoints()
        a.chill:SetPoint("CENTER", root, "TOPLEFT", a.x, -FLOOR)
        a.chill:SetAlpha(min(1, (f.slow - t) / 20) * .85)
    end
    local dizzy = on and f.act == Sim.STUN
    if dizzy or a.reel then
        a.reel = dizzy
        a.wobble = a.wobble + dt * 7
        for k = 1, 3 do
            local s = a.dizzy[k]
            s:SetShown(dizzy)
            if dizzy then
                local p = a.wobble + k * 2.094
                s:ClearAllPoints()
                s:SetPoint("CENTER", root, "TOPLEFT", a.x + math.cos(p) * 40, -(HEAD + 26 + sin(p) * 10))
            end
        end
    end
end

local SHOT = { frost = "shard", fire = "comet", shadow = "comet", holy = "comet", nature = "comet", storm = "comet", arcane = "comet" }
local function shotLook(m)
    if m.fan or m.id == 3044 or m.id == 5116 or m.id == 19434 then return "arrow", 92 end
    if m.id == 853 or m.id == 24275 then return "hammer", m.slot == 5 and 110 or 74 end
    if m.kind == "totem" then return "comet", 48 end
    return SHOT[m.fx] or "comet", m.slot == 5 and 150 or m.slot == 2 and 112 or 78
end
local function flying(view, link, flip, frac, dt)
    local motion = Games.Motion()
    for i = 1, 10 do
        local s = view.s[i]
        local d = root.shots[i]
        if s.on == 1 and view.phase == Sim.FIGHT then
            if not d then
                d = { trail = art(front, "beam", "ARTWORK", 2) }
                root.shots[i] = d
            end
            local f = view[s.who]
            local m = CLASSES[f.cls][s.slot]
            local n = m.fan or 1
            local key = m.id * 4 + (s.v > 0 and 1 or 0) + (flip and 2 or 0)
            local right = (s.v > 0) ~= flip
            local name, size = shotLook(m)
            local x, y = (s.x + s.v * frac) / 10, FLOOR - m.height
            if flip then x = W - x end
            if d.key ~= key then
                local c = FX[m.fx] or FX.steel
                cut(d.trail, "beam", not right)
                d.trail:SetVertexColor(c[1], c[2], c[3], .68)
                d.trail:SetSize(size * 1.4, size * .42)
            end
            if not d.live or d.motion ~= motion then
                d.motion = motion
                d.trail:SetShown(motion)
            end
            if motion then
                d.trail:ClearAllPoints()
                d.trail:SetPoint("CENTER", root, "TOPLEFT", x + (right and -1 or 1) * size * .56, -y)
            end
            for k = 1, n do
                local t = d[k]
                if not t then
                    t = art(front, nil, "ARTWORK", 3)
                    d[k] = t
                end
                if d.key ~= key then
                    cut(t, name, not right)
                    local c = FX[m.fx] or FX.steel
                    t:SetVertexColor(c[1], c[2], c[3])
                    t:SetSize(size, size)
                    t:SetRotation(0)
                end
                t:Show()
                t:ClearAllPoints()
                t:SetPoint("CENTER", root, "TOPLEFT", x - (right and 1 or -1) * abs(k - (n + 1) / 2) * 14, -(y + (k - (n + 1) / 2) * 13))
                if motion and name == "hammer" then
                    d.spin = (d.spin or 0) - dt * 13 * (right and 1 or -1)
                    t:SetRotation(d.spin)
                end
            end
            for k = n + 1, #d do d[k]:Hide() end
            d.key, d.live = key, true
        elseif d and d.live then
            d.live, d.key = false, nil
            d.trail:Hide()
            for k = 1, #d do d[k]:Hide() end
        end
    end
    for i = 1, 6 do
        local z = view.z[i]
        local d = root.zones[i]
        if z.on == 1 and view.phase == Sim.FIGHT then
            local m = CLASSES[view[z.who].cls][z.slot]
            if not d then
                d = { floor = art(back, "rune", "ARTWORK", 0), post = art(front, "totem", "ARTWORK", 0, "BLEND") }
                d.post:SetSize(100, 100)
                root.zones[i] = d
            end
            local tall = m.kind == "totem"
            local t = tall and d.post or d.floor
            if d.key ~= m.id then
                d.key = m.id
                d.floor:SetShown(not tall)
                d.post:SetShown(tall)
                if not tall then
                    local c = FX[m.fx]
                    t:SetVertexColor(c[1], c[2], c[3])
                    t:SetSize(m.uReach / 5, m.uReach / 15)
                end
            end
            local x = flip and W - z.x / 10 or z.x / 10
            if d.x ~= x then
                d.x = x
                t:ClearAllPoints()
                if tall then t:SetPoint("BOTTOM", root, "TOPLEFT", x, -(FLOOR + 14)) else t:SetPoint("CENTER", root, "TOPLEFT", x, -(FLOOR + 2)) end
            end
            t:SetAlpha(min(1, (z.till - view.tick) / 16) * (tall and 1 or .62 + .22 * sin(view.tick * .22)))
        elseif d and d.key then
            d.key, d.x = nil, nil
            d.floor:Hide()
            d.post:Hide()
        end
    end
end

function Scene.Fires(dt)
    for _, f in ipairs(root.fires) do
        f.at = f.at + dt * (f.k == 1 and 7.3 or 9.1)
        f.t:SetAlpha(.58 + .30 * sin(f.at) * sin(f.at * .37 + 1))
        if Games.Motion() then f.t:SetSize(52 + 6 * sin(f.at * .7), 68 + 9 * sin(f.at * 1.3 + 1)) end
    end
end
function Scene.Quiet(dt)
    if not Games.Motion() and front.fade:IsPlaying() then front.fade:Stop() end
    Scene.Fires(dt)
    stepPuffs(dt)
    stepWords(dt)
    stepCall(dt)
    stepShake(dt)
end
local function takeoff(a)
    puff("smoke", a.x, FLOOR - 10, 112, 30, .88, .75, .58, .22, { grow = .8 })
end
local function jabHeight(a, foe)
    return CHEST - ((a.lift or 0) + (foe.lift or 0)) * .5
end
local function swing(a, foe)
    local to = foe.x >= a.x and 1 or -1
    local y = CHEST - (a.lift or 0)
    local tilt = (jabHeight(a, foe) - y) / max(80, min(116, abs(foe.x - a.x) - 20))
    local angle = -to * math.atan(tilt)
    local x = a.x + to * 54
    y = y + 54 * tilt
    puff("comet", x, y, 90, 22, a.r, a.g, a.b, .115, { pin = a, flip = to < 0, rot = angle, grow = -.38, vx = to * 265, vy = tilt * 265 })
    if Games.Motion() then
        puff("comet", x + to * 4, y - 4, 66, 9, 1, .95, .86, .09, { pin = a, flip = to < 0, rot = angle, grow = -.52, vx = to * 345, vy = tilt * 345 })
    end
end
function Scene.Press(link, k, at, prev)
    if not at or k ~= 7 and k ~= 8 then return end
    local v, a = link.view, actors[1]
    if not a or v.phase ~= Sim.FIGHT then return end
    local f = v[link.me]
    if not opening(f, at) and not (k == 8 and f.act == Sim.JUMP and at < f.t1) then return end
    local jab = CLASSES[f.cls][8]
    if prev > v.tick and not (k == 8 and prev == a.jumpAt)
        and not (prev == a.jabAt and at >= prev + (k == 7 and jab.tRest or jab.tCd)) then return end
    if not Sim.Ready(v, f, k, at) then return end
    if k == 7 then
        a.jumpAt, a.jumpCue = at, at
        a.takeoff = min(at, max(v.tick, (link.shown or -1) + 1))
        local lead = at - a.takeoff
        a.lift, a.airborne = Sim.Arc(-lead, lead), true
        a:At(a.x, a.lift)
        takeoff(a)
    else
        a.priorJab = a.jabAt
        a.jabAt, a.jabFrom = at, v.tick
        local air = f.act == Sim.JUMP or a.jumpAt and at < a.jumpAt + Sim.JUMP_T
        a.jabEnd = max(v.tick + jab.tRest, min(at + (air and Sim.AIR_JAB or 3), v.tick + 11))
        swing(a, actors[2])
    end
    a:Play(k == 7 and "leap" or "hitquick", true)
    return at
end
function Scene.Stance(link)
    local v, a = link.view, actors[1]
    if not a or v.phase ~= Sim.FIGHT then return end
    local f = v[link.me]
    if link.want == Sim.DUCK or a.tucked or link.want == 1 or link.want == 2 then
        a:Play(posture(a, f, v.tick, false, link.want))
    end
end
function Scene.Frame(link, dt, frac)
    local view, me = link.view, link.me
    local flip = me == 2
    local t, over = view.tick, view.phase ~= Sim.FIGHT
    local at = link:Time(frac)
    for i = 1, 2 do
        local p = i == 1 and me or link.foe
        local f, a = view[p], actors[i]
        local x, held = a.path:Step(link, p, at, dt)
        if i == 1 and (link.want == Sim.DUCK or f.held == Sim.DUCK or link.want == 1 or link.want == 2) then held = link.want end
        if flip then x = W - x end
        animate(a, f, t, at, dt, x, flip, i == 1, over, held or f.held)
        auras(a, f, t, dt, not over)
    end
    flying(view, link, flip, over and 0 or at - t, dt)
    Scene.Quiet(dt)
end
function Scene.Snap(link)
    if link.practice then Scene.Reset() end
    local view, flip = link.view, link.me == 2
    for i = 1, 2 do
        local f, a = view[i == 1 and link.me or link.foe], actors[i]
        release(a)
        a.mood, a.lift = nil, 0
        a.path:Reset()
        a:At(flip and W - f.x / 10 or f.x / 10, 0)
        a:Face((flip and -f.dir or f.dir) * SIDE)
    end
end
function Scene.Head(i) return actors[i].x or 0, HEAD + (actors[i].tucked and 98 or 0) - (actors[i].lift or 0) end

local function strike(a, o, m, heavy, x, y)
    local c = FX[m.fx] or FX.steel
    local to = o.x >= a.x and 1 or -1
    local kind = m.kind
    if m.slot == 8 then return end
    if kind == "melee" or kind == "dash" then
        local claw = CLASSES.DRUID[2].id == m.id or CLASSES.DRUID[3].id == m.id
        local size = heavy and 236 or 168
        puff(claw and "claws" or "slash", x - to * 30, y + 4, size * (claw and .9 or .74), size, a.r, a.g, a.b, heavy and .23 or .17, { flip = to < 0, grow = .16, rot = to * (random() * .5 - .25), vx = to * 60 })
    elseif kind == "ray" then
        local wide = max(40, abs(o.x - a.x) - 60)
        local mid = (a.x + o.x) / 2
        local name = (m.fx == "storm" or m.fx == "nature") and "bolt" or m.leech > 0 and "beam" or "comet"
        puff(name, mid, CHEST, wide, heavy and 118 or 84, c[1], c[2], c[3], m.leech > 0 and .48 or .24, { flip = to < 0 })
        if heavy and name == "bolt" then puff("bolt", mid, CHEST - 14, wide, 150, 1, 1, 1, .16, { flip = to < 0, alpha = .8 }) end
    end
end

local function impact(me, foe, m, damaged, heavy, huge, broken)
    local to = me.x >= foe.x and 1 or -1
    local close = m.kind == "melee" or m.kind == "dash"
    local jab, minor = m.slot == 8, m.kind == "totem"
    local y = jab and jabHeight(me, foe) or m.height and FLOOR - m.height or CHEST - (me.lift or 0)
    local x = me.x - to * (close and 20 or 32)
    local col = not damaged and FX.holy or broken and FX.fire or FX[m.fx] or FX.steel
    local size = huge and 218 or heavy and 182 or (jab or minor or not damaged) and 92 or 135
    strike(foe, me, m, heavy, x, y)
    puff("burst", x, y, size, size, col[1], col[2], col[3], heavy and .21 or .14, { rot = random() * 6, grow = .28, alpha = .84 })
    if heavy then
        puff("ring", x, y, 116, 116, col[1], col[2], col[3], .28, { grow = 1.4, alpha = .72 })
        Scene.Shake(huge and 10 or 5)
        if huge then Scene.Flash(col[1], col[2], col[3]) end
    end
    if not damaged or minor then return end
    local duration = huge and .070 or heavy and .060 or jab and .040 or .048
    contact(me, duration, to * (heavy and 10 or jab and 5 or 8))
    if close then contact(foe, duration) end
    me.hurt = heavy and .21 or jab and .11 or .15
    streaks(x, y, to, col, heavy and 5 or 3, huge and 136 or heavy and 108 or jab and 60 or 82, close and .18 or m.height == 54 and .45 or 0)
    if not jab then spray(x, y, heavy and 6 or 3, col, heavy and 270 or 180, to) end
end
local function deflect(me, foe, m, parry)
    local to = me.x >= foe.x and 1 or -1
    local x = me.x - to * 72
    local y = m.slot == 8 and jabHeight(me, foe) or m.height and FLOOR - m.height or CHEST
    local col = parry and FX.holy or FX.frost
    local close = m.kind == "melee" or m.kind == "dash"
    if close then
        strike(foe, me, m, false, x, y)
        contact(foe, parry and .065 or .04, -to * (parry and 10 or 5))
    end
    contact(me, parry and .065 or .04, to * (parry and 1 or 3))
    puff("burst", x, y, 96, 96, col[1], col[2], col[3], .14, { rot = random() * 6 })
    streaks(x, y, -to, col, parry and 5 or 3, parry and 106 or 78, .65)
end

local JOB = Brawl.Jobs
local function number(at, text, size, r, g, b, life, high)
    local y = high and CHEST + 12 or CHEST - 58
    for i = 1, #nums do
        local n = nums[i]
        if n.on and n.owner == at then
            y = max(y, n.y)
            n.y = n.y - max(size, n.now) * 1.05
            if not Games.Motion() then
                n.fs:ClearAllPoints()
                n.fs:SetPoint("CENTER", root, "TOPLEFT", n.x, -n.y)
            end
        end
    end
    word(at.x, y, text, size, r, g, b, life, at)
end
function Scene.Event(link, t, kind, p, a, b, c)
    local E = Sim.E
    local i = p == link.me and 1 or 2
    local me, foe = actors[i], actors[3 - i]
    if not me then return end
    local cls = p > 0 and CLASSES[link.view[p].cls]
    local other = p > 0 and CLASSES[link.view[3 - p].cls]
    if kind == E.HIT or kind == E.BREAK then
        local m = other[b]
        local huge = b == 5 and a >= 150
        local heavy = huge or b == 2 and a >= 60 or a >= 140
        impact(me, foe, m, a > 0, heavy, huge, kind == E.BREAK)
        local striker = link.view[3 - p]
        if Games.Motion() and a > 0 and striker.streak > 1 and striker.landed == t then
            local x = me.x + (foe.x > me.x and 24 or -24)
            local y = m.height and FLOOR - m.height or jabHeight(me, foe)
            puff("ring", x, y, 56, 56, foe.r, foe.g, foe.b, .24, { grow = 1.3, alpha = .80 })
            puff("glint", x, y, 98, 26, 1, .88, .53, .16, { rot = foe.x > me.x and .56 or -.56, grow = .55 })
        end
        local size = huge and 44 or heavy and 34 or 24
        if a > 0 then number(me, Games.Commas(a), size, foe.r, foe.g, foe.b, heavy and 1.15 or .85, m.height and m.height > 150 or (me.lift or 0) > 40)
        else number(me, "Absorbed", 19, FX.holy[1], FX.holy[2], FX.holy[3], .85) end
        if kind == E.BREAK then word(me.x, HEAD + 18, "Guard broken", 19, 1, .56, .22, 1.1, nil, 8)
        elseif c % 2 == 1 and heavy then word(me.x, HEAD + 18, "Punished", 17, 1, .82, .36, .9, nil, 8) end
    elseif kind == E.EXHAUST then
        puff("bubble", me.x, FLOOR - 146, 212, 318, 1, .34, .18, .24, { grow = .4 })
        word(me.x, HEAD + 18, "Guard broken", 19, 1, .56, .22, 1.1, nil, 8)
    elseif kind == E.COUNTER then
        local x, y = a / 10, FLOOR - b
        if link.me == 2 then x = W - x end
        puff("ring", x, y, 80, 80, .72, .46, 1, .27, { grow = 1.15 })
        puff("burst", x, y, 136, 136, .90, .78, 1, .21, { rot = random() * 6 })
        spray(x, y, 8, FX.arcane, 240, 0)
        number(me, "Countered", 23, .86, .72, 1, .95)
    elseif kind == E.CLASH then
        local x, y = a / 10, FLOOR - b
        if link.me == 2 then x = W - x end
        puff("ring", x, y, 80, 80, 1, .82, .42, .24, { grow = 1.1 })
        puff("burst", x, y, 140, 140, .9, .92, 1, .21, { rot = random() * 6 })
        spray(x, y, 8, FX.holy, 240, 0)
    elseif kind == E.JUMP then
        if me.jumpCue and t >= me.jumpCue and t <= me.jumpCue + Sim.BUFFER then return true end
        takeoff(me)
    elseif kind == E.BLOCK then
        puff("bubble", me.x, FLOOR - 146, 224, 330, .55, .88, 1, .19, { grow = .08, alpha = .58 })
        deflect(me, foe, other[b], false)
        number(me, "Blocked", 19, .86, .90, .96, .8)
    elseif kind == E.PARRY then
        deflect(me, foe, other[a], true)
        puff("bubble", me.x, FLOOR - 146, 236, 346, 1, .86, .44, .28, { grow = .22, alpha = .75 })
        puff("ring", me.x, CHEST, 150, 150, 1, .86, .44, .28, { grow = 1.5, alpha = .66 })
        Scene.Shake(6)
        number(me, "Parried", 28, 1, .86, .44, 1.1)
    elseif kind == E.DODGE then
        local shot = other[a]
        if shot and shot.height and t >= link.view[p].veil and Games.Motion() then
            local y, to = FLOOR - shot.height, me.x > foe.x and 1 or -1
            streaks(me.x, y, to, FX.frost, 2, 52, shot.height > 150 and .16 or -.16)
        end
        number(me, "Dodged", 19, .70, .95, 1, .8)
    elseif kind == E.STOP then
        puff("ring", me.x, HEAD + 40, 90, 90, JOB[3].color[1], JOB[3].color[2], JOB[3].color[3], .36, { grow = 1.4 })
        word(me.x, HEAD + 18, "Interrupted", 24, JOB[3].color[1], JOB[3].color[2], JOB[3].color[3], 1.2, nil, 8)
    elseif kind == E.TOUCH then
        if b == 8 then
            puff("glint", me.x + (foe.x < me.x and -24 or 24), CHEST - (me.lift or 0), 70, 70, 1, .92, .72, .10)
        else puff("glint", me.x, CHEST, 90, 90, 1, 1, 1, .16) end
    elseif kind == E.TICK then
        if a > 0 then number(me, Games.Commas(a), 17, foe.r, foe.g, foe.b, .7) end
    elseif kind == E.SOAK then puff("bubble", me.x, FLOOR - 146, 232, 340, FX.holy[1], FX.holy[2], FX.holy[3], .22, { grow = .1 })
    elseif kind == E.HEAL then
        number(me, "+" .. Games.Commas(a), a >= 60 and 26 or 18, .46, 1, .50, .95)
        for k = 1, a >= 60 and 6 or 2 do puff("glint", me.x + random(-52, 52), FLOOR - random(40, 230), 30, 30, .56, 1, .52, .6, { vy = -50, wait = k * .04 }) end
    elseif kind == E.WARD then puff("bubble", me.x, FLOOR - 146, 170, 250, FX.holy[1], FX.holy[2], FX.holy[3], .32, { grow = .36 })
    elseif kind == E.CAST then
        local m = cls[a]
        local col = FX[m.fx] or FX.steel
        me.hurt, me.hold = nil, nil
        if a == 8 then
            if me.jabAt == t or me.priorJab == t then return true end
            me.jabFrom, me.jabEnd = t, t + (c == 1 and Sim.AIR_JAB or m.tRest)
            swing(me, foe)
        elseif m.kind == "area" or m.kind == "burst" then
            puff("rune", me.x, FLOOR, m.uReach / 11, m.uReach / 33, col[1], col[2], col[3], .5, { grow = 1.3 })
            if m.kind == "area" then puff("ring", me.x, FLOOR, 190, 60, col[1], col[2], col[3], .42, { grow = 1.3 })
            else puff("ring", me.x, CHEST + 30, 130, 130, col[1], col[2], col[3], .4, { grow = 2.1 }) end
            if m.kind == "burst" then for k = 1, 5 do puff("smoke", me.x + random(-60, 60), CHEST + random(-70, 60), 80, 80, .42, .22, .62, .55, { grow = .7, vx = random(-60, 60), vy = -30 }) end end
        elseif m.kind == "shot" then puff("orb", me.x + (foe.x >= me.x and 42 or -42), FLOOR - m.height, 80, 80, col[1], col[2], col[3], .18, { grow = .4 })
        elseif m.kind == "ray" and m.leech == 0 then puff("orb", me.x + (foe.x >= me.x and 42 or -42), CHEST, 64, 64, col[1], col[2], col[3], .18, { grow = .4 }) end
    elseif kind == E.MISS then
        local m = cls[a]
        if a == 8 then return end
        if m.kind == "melee" then puff("slash", me.x + (foe.x >= me.x and 80 or -80), CHEST, 120, 160, me.r, me.g, me.b, .18, { flip = foe.x < me.x, alpha = .5 }) end
    elseif kind == E.WARP then
        local from = a / 10
        if link.me == 2 then from = W - from end
        for k = 1, 5 do puff("smoke", from + random(-34, 34), FLOOR - random(20, 240), 76, 76, c == 1 and .62 or .70, c == 1 and .56 or .46, c == 1 and .46 or .95, .46, { grow = .6, vy = -24, wait = k * .012 }) end
        if c == 0 then
            puff("ring", from, CHEST, 90, 200, FX.arcane[1], FX.arcane[2], FX.arcane[3], .34, { grow = .5 })
            me.path:Reset()
        end
    elseif kind == E.VEIL then for k = 1, 8 do puff("smoke", me.x + random(-46, 46), FLOOR - random(10, 260), 104, 104, .30, .30, .36, .62, { grow = .7, vy = -20, vx = random(-40, 40), wait = k * .015 }) end
    elseif kind == E.ROLL then puff("smoke", me.x, FLOOR - 12, 110, 46, .60, .50, .40, .42, { grow = .8 })
    elseif kind == E.KO then
        release(me)
        me.mood = "dead"
        Scene.Flash(1, .24, .10)
        Scene.Shake(16)
        puff("burst", me.x, CHEST, 380, 380, 1, .74, .36, .44, { grow = .5, rot = random() * 6 })
        spray(me.x, CHEST, 20, FX.fire, 520)
    end
end
function Scene.Ends(link, won)
    for i, a in ipairs(actors) do
        local p = i == 1 and link.me or link.foe
        if a.mood ~= "dead" then a.mood = won == p and "win" or won == 0 and "ready" or "lose" end
    end
end
