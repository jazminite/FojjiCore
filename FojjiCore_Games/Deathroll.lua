do
    local Addon = FojjiCoreNS
    local Games = Addon and Addon.Games
    if not Games or not Games.Base then return end
    local FDJ = Games.Base
    local Kit, C = FDJ.Kit, FDJ.Colors
    local MEDIA = Games.Media
    local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"

    local Stage = { W = 900, H = 640, TOP = 40 }
    Games.Stage = Stage

    local FLOOR, BODY, TURN = 480, 440, 0.95
    local NEAR = { "target", "focus", "mouseover" }
    local EMOTES = {
        talk = { 60, 1.9 }, shouting = { 64, 1.9 }, bow = { 66, 2.4 }, wave = { 67, 2.2 }, cheer = { 68, 2.4 }, dance = { 69 },
        laugh = { 70, 2.7 }, rude = { 73, 2.2 }, roar = { 74, 2.2 }, kneel = { 75, 2.6 }, kiss = { 76, 2.3 }, cry = { 77, 2.8 },
        chicken = { 78, 2.6 }, beg = { 79, 2.6 }, applaud = { 80, 2.4 }, flex = { 82, 2.6 }, point = { 84, 1.8 }, salute = { 113, 2 },
        die = { 1, 2.6, 6 },
    }
    local RACES = { Human = 1, Orc = 2, Dwarf = 3, NightElf = 4, Scourge = 5, Tauren = 6, Gnome = 7, Troll = 8 }
    local root, sides, room, front
    local looks = {}
    local parts, coins = {}, {}

    local function me() return FDJ.PlayerName() end
    local function smooth(k) return k * k * (3 - 2 * k) end

    local function nameOf(unit)
        local n
        if Addon.ForeverClient and Addon.FullName then n = Addon.FullName(unit) end
        if FDJ.Secret(n) then return end
        if not n then n = Games.UnitFullName(unit) end
        if not FDJ.Secret(n) and type(n) == "string" and n ~= "" then return n end
    end
    local function yes(v) return not FDJ.Secret(v) and v and true or false end
    local function isPlayer(unit, name)
        return yes(UnitExists(unit)) and yes(UnitIsPlayer(unit)) and Games.Same(nameOf(unit), name) and true or false
    end
    local function unitFor(name)
        if not name then return end
        if Games.Same(name, me()) then return "player" end
        local raid = IsInRaid and IsInRaid()
        for i = 1, raid and 40 or 4 do
            local unit = (raid and "raid" or "party") .. i
            if isPlayer(unit, name) then return unit end
        end
        for _, unit in ipairs(NEAR) do if isPlayer(unit, name) then return unit end end
        for i = 1, 40 do
            local unit = "nameplate" .. i
            if isPlayer(unit, name) then return unit end
        end
    end
    Stage.UnitFor = unitFor

    function Stage.MyLook()
        local _, race = UnitRace("player")
        local _, class = UnitClass("player")
        if type(race) ~= "string" or not RACES[race] or type(class) ~= "string" then return end
        local gear = {}
        for _, slot in ipairs({ 1, 3, 4, 5, 6, 7, 8, 9, 10, 15, 16, 17, 19 }) do
            local item = GetInventoryItemID and GetInventoryItemID("player", slot)
            if type(item) == "number" and not (slot == 1 and ShowingHelm and not ShowingHelm()) and not (slot == 15 and ShowingCloak and not ShowingCloak()) then
                gear[#gear + 1] = item .. (slot == 17 and "o" or "")
            end
        end
        return ("%s~%d~%s~%s"):format(race, UnitSex("player") == 3 and 3 or 2, class, table.concat(gear, ","))
    end
    function Stage.Learn(name, text)
        local race, sex, class, gear = tostring(text):match("^(%a+)~([23])~(%u+)~([%do,]*)$")
        local k = race and Games.Key(name)
        if not k or not RACES[race] or not (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]) or #gear > 140 then return false end
        local look = { race = race, id = RACES[race], sex = tonumber(sex), class = class, gear = {} }
        local known = C_Item and C_Item.GetItemInfoInstant
        for item, off in gear:gmatch("(%d+)(o?)") do
            if #item > 7 or #look.gear >= 13 then break end
            item = tonumber(item)
            if not known or known(item) then look.gear[#look.gear + 1] = { item, off == "o" and "SECONDARYHANDSLOT" or nil } end
        end
        looks[k] = look
        if Games.LearnClass then Games.LearnClass(name, class) end
        if sides then for _, f in ipairs(sides) do if f.who and Games.Same(f.who, name) and f.rank < 2 then f:Look() end end end
        return true
    end

    local Fighter = {}
    Fighter.__index = Fighter

    function Fighter:Model(kind)
        local m = self[kind]
        if m == nil then
            local ok, made = pcall(CreateFrame, kind, nil, self.body)
            if not ok or not made then self[kind] = false return end
            m = made
            self[kind] = m
            m:SetAllPoints(self.body)
            m:EnableMouse(false)
            if m.SetDoBlend then pcall(m.SetDoBlend, m, true) end
            m:Hide()
            pcall(function() m:SetKeepModelOnHide(true) end)
            pcall(m.SetScript, m, "OnModelLoaded", function() self:Pose(m) end)
            pcall(m.SetScript, m, "OnAnimFinished", function() self:Finished(m) end)
        end
        return m or nil
    end
    function Fighter:Pose(m)
        if self.live ~= m then return end
        pcall(function() m:SetPortraitZoom(0) end)
        pcall(m.SetFacing, m, self.dir * (self.angle or TURN))
        if self.dress and self.bare then
            self.bare = nil
            self.dress(m)
        end
        local e = self.acting and EMOTES[self.acting]
        if e then pcall(function() m:SetAnimation(e[1]) end) end
    end
    function Fighter:Use(m, dress)
        for _, kind in ipairs({ "PlayerModel", "DressUpModel" }) do
            local o = self[kind]
            if o and o ~= m then o:Hide() end
        end
        self.live, self.dress, self.bare = m, dress, true
        self.hood:SetShown(m == nil)
        if not m then return end
        m:Show()
        if dress then dress(m) end
        self:Pose(m)
        self.bare = true
        if not dress then return end
        for _, wait in ipairs({ .5, 1.2, 3 }) do
            C_Timer.After(wait, function() if self.live == m and self.dress == dress and m:IsVisible() then dress(m) end end)
        end
    end
    local function hasModel(m)
        if not (m and m.GetModelFileID) then return m ~= nil end
        local ok, file = pcall(m.GetModelFileID, m)
        if not ok or FDJ.Secret(file) then return true end
        return file ~= nil and file ~= 0
    end
    function Fighter:Check(m, rank)
        local who = self.who
        C_Timer.After(1.4, function()
            if self.who ~= who or self.live ~= m or self.rank ~= rank or not m:IsVisible() or hasModel(m) then return end
            self.bad = rank
            self.rank = -1
            self:Look()
        end)
    end
    function Fighter:FromUnit(unit)
        local mine = unit == "player"
        if not mine and UnitIsVisible and not yes(UnitIsVisible(unit)) then return false end
        local m = self:Model(mine and "DressUpModel" or "PlayerModel")
        if not m then return false end
        m:Show()
        local ok, done = pcall(function() return m:SetUnit(unit) end)
        if not ok or done == false then m:Hide() return false end
        self:Use(m, mine and function(o) pcall(function() o:Dress() end) end or nil)
        return true
    end
    function Fighter:FromLook(look)
        local _, race = UnitRace("player")
        local twin = look.race == race and look.sex == UnitSex("player")
        local m = self:Model("DressUpModel")
        if not m or not m.TryOn or (not twin and not m.SetCustomRace) then return false end
        m:Show()
        if not pcall(function() m:SetUnit("player") end) then m:Hide() return false end
        if not twin and not pcall(function() m:SetCustomRace(look.id, look.sex - 2) end) then m:Hide() return false end
        local function dress(o)
            pcall(function() o:Undress() end)
            for _, g in ipairs(look.gear) do pcall(function() o:TryOn("item:" .. g[1], g[2]) end) end
        end
        if C_Item and C_Item.RequestLoadItemDataByID then
            for _, g in ipairs(look.gear) do pcall(C_Item.RequestLoadItemDataByID, g[1]) end
        end
        self:Use(m, dress)
        return true
    end
    local function raceOf(name)
        local look = looks[Games.Key(name) or ""]
        if look then return look.race, look.sex end
        local unit = unitFor(name)
        if unit then
            local _, race = UnitRace(unit)
            local sex = UnitSex(unit)
            if not FDJ.Secret(race) and not FDJ.Secret(sex) and type(race) == "string" then return race, sex end
        end
        if not (IsInGuild and IsInGuild() and GetGuildRosterInfo and GetPlayerInfoByGUID) then return end
        for i = 1, tonumber((GetNumGuildMembers())) or 0 do
            local n = GetGuildRosterInfo(i)
            if type(n) == "string" and not FDJ.Secret(n) and Games.Same(FDJ.Short(n), name) then
                local guid = select(17, GetGuildRosterInfo(i))
                if type(guid) ~= "string" then return end
                local ok, _, _, _, race, sex = pcall(GetPlayerInfoByGUID, guid)
                if ok and race then return race, sex end
                return
            end
        end
    end
    Stage.RaceOf = raceOf
    function Fighter:FromRace(race, sex)
        local set = Stage.DOUBLES[race or ""]
        local id = set and set[sex == 3 and 2 or 1]
        local m = id and self:Model("PlayerModel")
        if not m then return false end
        m:Show()
        if not pcall(function() m:SetDisplayInfo(id) end) then m:Hide() return false end
        self:Use(m)
        return true
    end
    Stage.DOUBLES = {
        Human = { 3167, 3292 }, Dwarf = { 3524, 9338 }, NightElf = { 2261, 2306 }, Gnome = { 3113, 10214 },
        Orc = { 4259, 1325 }, Scourge = { 2855, 2858 }, Tauren = { 2141, 2115 }, Troll = { 10357, 4523 },
    }

    function Fighter:Look()
        if not root:IsVisible() then return end
        local who = self.who
        if not who then
            self.rank = 0
            self:Use(nil)
            return
        end
        local bad = self.bad or 9
        if bad > 3 then
            local unit = unitFor(who)
            if unit and self:FromUnit(unit) then
                self.rank = 3
                self:Check(self.live, 3)
                return
            end
        end
        if self.rank == 3 and self.live and hasModel(self.live) then self.live:Show() self:Pose(self.live) return end
        local look = looks[Games.Key(who) or ""]
        if bad > 2 and self.rank < 2 and look and self:FromLook(look) then
            self.rank = 2
            self:Check(self.live, 2)
            return
        end
        if bad > 1 and self.rank < 1 then
            local race, sex = raceOf(who)
            if self:FromRace(race, sex) then
                self.rank = 1
                self:Check(self.live, 1)
                return
            end
        end
        if self.rank < 0 then
            self.rank = 0
            self:Use(nil)
        end
    end
    function Fighter:Set(who, r, g, b)
        if r then self.ring:SetVertexColor(r, g, b) self.beam:SetVertexColor(.55 + r * .45, .5 + g * .45, .42 + b * .45) end
        if who and self.who and Games.Same(who, self.who) then
            if self.rank < 3 then self:Look() end
            return
        end
        if not who and not self.who and self.rank then return end
        self:Centre()
        self.who, self.rank, self.bad, self.acting = who, -1, nil, nil
        self.token = self.token + 1
        self:Look()
    end
    function Fighter:Finished(m)
        local e = self.acting and EMOTES[self.acting]
        if self.live == m and e and e[2] and GetTime() - (self.since or 0) > .8 then self:Rest() end
    end
    function Fighter:Rest()
        local e = self.acting and EMOTES[self.acting]
        self.token = self.token + 1
        if not e then return end
        local hold = e[3]
        self.acting = nil
        local m = self.live
        if m then pcall(function() m:SetAnimation(hold or 0) end) end
    end
    function Fighter:Act(kind, secs)
        local e = EMOTES[kind]
        if not e or not root:IsVisible() then return end
        if not Games.Motion() then
            if kind == "die" then
                self:Stand()
                if self.live then pcall(self.live.SetAnimation, self.live, e[3]) else self.hood:SetAlpha(.25) end
            end
            return
        end
        local m = self.live
        if not m then
            self.hood.hop:Stop()
            if kind == "die" then self.hood.fall:Play() else self.hood.hop:Play() end
            return
        end
        if m.HasAnimation then
            local ok, has = pcall(m.HasAnimation, m, e[1])
            if ok and has == false then return end
        end
        self.token = self.token + 1
        local token = self.token
        self.acting, self.since = kind, GetTime()
        pcall(m.SetAnimation, m, e[1])
        secs = secs or e[2]
        if secs then C_Timer.After(secs, function() if self.token == token then self:Rest() end end) end
    end

    local THROW = { .11, -.14, .29, .30, .49, .21, .87, 0 }
    local WATCH = { .12, 0, .43, .15, .69, .11, .96, 0 }
    local WIN = { .50, -.48, 1.34, -.48, 2.24, 0 }
    function Fighter:Face(angle)
        if self.angle == angle then return end
        self.angle = angle
        local m = self.live
        if m then pcall(m.SetFacing, m, self.dir * angle) end
    end
    function Fighter:Centre()
        if not self.turn then return end
        self.turn = nil
        self:Face(TURN)
    end
    function Fighter:Turn(path)
        if not self.live or not Games.Motion() or not root:IsVisible() then return end
        self.turn, self.age, self.from = path, 0, (self.angle or TURN) - TURN
        root.loop:Start()
    end
    function Fighter:Step(dt)
        local path = self.turn
        local age = self.age + dt
        if age >= path[#path - 1] or not Games.Motion() then self:Centre() return end
        self.age = age
        local a, v = 0, self.from
        for i = 1, #path, 2 do
            local b, w = path[i], path[i + 1]
            if age < b then
                self:Face(TURN + v + (w - v) * smooth((age - a) / (b - a)))
                return true
            end
            a, v = b, w
        end
    end
    function Fighter:Roll()
        self:Act("point", 1.05)
        self:Turn(THROW)
        local other = self == sides[1] and sides[2] or sides[1]
        other:Turn(WATCH)
    end
    function Fighter:Celebrate()
        self:Act("cheer")
        self:Turn(WIN)
    end
    function Fighter:Stand()
        self:Centre()
        self.hood.hop:Stop()
        self.token = self.token + 1
        self.acting = nil
        self.hood.fall:Stop()
        self.hood:SetAlpha(1)
        local m = self.live
        if m then pcall(function() m:SetAnimation(0) end) end
    end
    function Fighter:Light(on)
        self.lit = on and true or false
        if not Games.Motion() or not root:IsVisible() then
            self.glow = on and 1 or 0
            self:Glow()
        elseif self.glow ~= (on and 1 or 0) then root.loop:Start() end
    end
    function Fighter:Glow()
        self.ring:SetAlpha(.30 + .65 * self.glow)
        self.beam:SetAlpha(.42 * self.glow)
    end

    local function fighter(dir)
        local f = setmetatable({ dir = dir, token = 0, rank = 0, glow = 0 }, Fighter)
        f.back = CreateFrame("Frame", nil, root)
        f.back:SetSize(BODY, BODY)
        f.shadow = f.back:CreateTexture(nil, "BACKGROUND")
        f.shadow:SetTexture(UI .. "glow-soft")
        f.shadow:SetVertexColor(0, 0, 0, .85)
        f.shadow:SetSize(250, 66)
        f.shadow:SetPoint("CENTER", f.back, "BOTTOM", 0, 44)
        f.ring = f.back:CreateTexture(nil, "BORDER")
        f.ring:SetTexture(UI .. "stage-floor")
        f.ring:SetBlendMode("ADD")
        f.ring:SetSize(280, 92)
        f.ring:SetPoint("CENTER", f.back, "BOTTOM", 0, 44)
        f.beam = f.back:CreateTexture(nil, "ARTWORK")
        f.beam:SetTexture(MEDIA .. "st-beam")
        f.beam:SetBlendMode("ADD")
        f.beam:SetSize(300, 492)
        f.beam:SetPoint("BOTTOM", f.back, "BOTTOM", 0, 30)
        f.body = CreateFrame("Frame", nil, root)
        f.body:SetSize(BODY, BODY)
        f.back:SetPoint("CENTER", f.body)
        local hood = f.body:CreateTexture(nil, "ARTWORK")
        f.hood = hood
        hood:SetTexture(MEDIA .. "st-hood", nil, nil, "TRILINEAR")
        hood:SetSize(230, 400)
        hood:SetPoint("BOTTOM", dir * -5, 34)
        if dir == 1 then hood:SetTexCoord(1, 0, 0, 1) end
        hood.hop = hood:CreateAnimationGroup()
        for i, dy in ipairs({ 9, -9, 5, -5 }) do
            local a = hood.hop:CreateAnimation("Translation")
            a:SetOffset(0, dy)
            a:SetDuration(.13)
            a:SetOrder(i)
        end
        hood.fall = hood:CreateAnimationGroup()
        local sink, fade = hood.fall:CreateAnimation("Translation"), hood.fall:CreateAnimation("Alpha")
        sink:SetOffset(0, -46)
        sink:SetDuration(.7)
        fade:SetFromAlpha(1)
        fade:SetToAlpha(.12)
        fade:SetDuration(.7)
        if hood.fall.SetToFinalAlpha then hood.fall:SetToFinalAlpha(true) end
        f.hit = CreateFrame("Button", nil, root)
        f.hit:SetSize(170, 350)
        f.hit:SetPoint("BOTTOM", f.body, 0, 44)
        f.hit:SetScript("OnClick", function() if Stage.poke then Stage.poke(f) end end)
        f.hit:RegisterForDrag("LeftButton")
        f.hit:SetScript("OnDragStart", function() if root.win then Kit.BeginDrag(root.win) end end)
        f.hit:SetScript("OnDragStop", function() Kit.EndDrag() end)
        f:Glow()
        return f
    end

    local DICE = { size = 40, spots = { { 414, 338 }, { 486, 331 } } }
    local function cell(t, row, col, flip)
        local l, u = (col % 8) / 8, (row * 4 + math.floor(col / 8)) / 8
        if flip then t:SetTexCoord(l + 1 / 8, l, u, u + 1 / 8) else t:SetTexCoord(l, l + 1 / 8, u, u + 1 / 8) end
    end
    local function placeDie(d, x, y, lift)
        d.t:ClearAllPoints()
        d.t:SetPoint("CENTER", root, "TOPLEFT", x, -(y - lift))
        d.s:ClearAllPoints()
        d.s:SetPoint("CENTER", root, "TOPLEFT", x + 2, -(y + 13))
        local far = math.min(1, lift / 110)
        d.s:SetSize(46 + 26 * far, 17 + 8 * far)
        d.s:SetAlpha(.75 * (1 - far * .75))
        d.x, d.y = x, y
    end
    local function restDie(d, face)
        cell(d.t, d.row, 20 + (d.row == 1 and 6 or 0) + face - 1)
        placeDie(d, d.home[1], d.home[2], 0)
    end
    local function makeDice()
        root.dice = {}
        for i = 1, 2 do
            local d = { row = i - 1, home = DICE.spots[i] }
            d.s = root.top:CreateTexture(nil, "BORDER")
            d.s:SetTexture(UI .. "glow-soft")
            d.s:SetVertexColor(0, 0, 0, 1)
            d.t = root.top:CreateTexture(nil, "ARTWORK", nil, i)
            d.t:SetTexture(MEDIA .. "st-dice", nil, nil, "TRILINEAR")
            d.t:SetSize(DICE.size, DICE.size)
            root.dice[i] = d
            restDie(d, i == 1 and 5 or 3)
        end
    end

    function Stage.Throw(dir, one, land)
        if not root then return end
        local faces = one and { 1, 1 } or { math.random(2, 6), math.random(2, 6) }
        if not Games.Motion() or not root:IsVisible() then
            for i, d in ipairs(root.dice) do d.go = nil restDie(d, faces[i]) end
            if land then land() end
            return
        end
        for i, d in ipairs(root.dice) do
            d.go = { t = -(i - 1) * .06, dir = dir, face = faces[i], spin = math.random(0, 19), hits = 0, x = 450 - dir * (196 + i * 9), y = 262 + i * 12 }
        end
        root.landed = land
        root.loop:Start()
    end
    local HOPS = { { 0, .44, 96 }, { .44, .68, 30 }, { .68, .84, 11 }, { .84, .92, 3 } }
    local function stepDice(dt)
        local busy
        for i, d in ipairs(root.dice) do
            local g = d.go
            if g then
                busy = true
                g.t = g.t + dt
                local t = g.t
                if t >= .92 then
                    d.go = nil
                    restDie(d, g.face)
                    if i == 2 or not (root.dice[2].go or root.dice[1].go) then
                        if not (root.dice[1].go or root.dice[2].go) and root.landed then
                            local fn = root.landed
                            root.landed = nil
                            fn()
                        end
                    end
                elseif t > 0 then
                    local lift, hop = 0, 1
                    for n, h in ipairs(HOPS) do
                        if t >= h[1] and t < h[2] then
                            local k = (t - h[1]) / (h[2] - h[1])
                            lift, hop = 4 * h[3] * k * (1 - k), n
                        end
                    end
                    if hop > g.hits + 1 then
                        g.hits = hop - 1
                        if g.hits <= 2 then Stage.Clack() end
                        Stage.Burst(d.x or 450, (d.y or 330) + 8, 3, 1, .86, .55, 60)
                    end
                    local k = 1 - (1 - math.min(1, t / .92)) ^ 2.1
                    local x = g.x + (d.home[1] - g.x) * k
                    local y = g.y + (d.home[2] - g.y) * math.min(1, t / .44)
                    placeDie(d, x, y, lift)
                    if hop >= 4 then cell(d.t, d.row, 20 + (d.row == 1 and 6 or 0) + g.face - 1)
                    else
                        g.spin = g.spin + dt * (46 - 34 * k)
                        cell(d.t, d.row, math.floor(g.spin) % 20, g.dir == -1)
                    end
                end
            end
        end
        return busy
    end
    function Stage.Clack() if Stage.clack then Stage.clack() end end

    local function spark(x, y, vx, vy, life, size, r, g, b, rise)
        local p
        for i = 1, #parts do if not parts[i].on then p = parts[i] break end end
        if not p then
            if #parts > 90 then return end
            p = { t = front:CreateTexture(nil, "OVERLAY", nil, 3) }
            p.t:SetTexture(UI .. "ui-disc")
            p.t:SetBlendMode("ADD")
            parts[#parts + 1] = p
        end
        p.on, p.x, p.y, p.vx, p.vy, p.age, p.life, p.rise = true, x, y, vx, vy, 0, life, rise
        p.t:ClearAllPoints()
        p.t:SetPoint("CENTER", root, "TOPLEFT", x, -y)
        p.t:SetAlpha(1)
        p.t:SetSize(size, size)
        p.t:SetVertexColor(r, g, b, 1)
        p.t:Show()
    end
    function Stage.Burst(x, y, n, r, g, b, speed)
        if not Games.Motion() or not (root and root:IsVisible()) then return end
        for _ = 1, n do
            local a, v = math.random() * 6.283, (speed or 120) * (.4 + math.random())
            spark(x, y, math.cos(a) * v, math.sin(a) * v - 40, .5 + math.random() * .4, 3 + math.random() * 5, r, g, b)
        end
        root.loop:Start()
    end
    function Stage.Coins(dir, from)
        if not Games.Motion() or not root:IsVisible() then if not from then root.pile:Hide() end return end
        for i = 1, 18 do
            local c = coins[i]
            if not c then
                c = { t = front:CreateTexture(nil, "OVERLAY", nil, 4) }
                c.t:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
                coins[i] = c
            end
            c.age, c.wait = 0, (i - 1) * .045
            if from then c.x0, c.y0 = 450 - from * root.spread + math.random(-26, 26), 290 + math.random(-30, 30)
            else c.x0, c.y0 = 450 + math.random(-70, 70), 300 + math.random(-18, 14) end
            c.x1, c.y1 = 450 - dir * root.spread + math.random(-34, 34), 300 + math.random(-40, 60)
            c.high, c.size = 90 + math.random(0, 90), 12 + math.random(0, 6)
            c.on = true
            c.t:Hide()
        end
        root.drain = not from and 0 or nil
        root.loop:Start()
    end
    local function stepSparks(dt)
        local busy
        for i = 1, #parts do
            local p = parts[i]
            if p.on then
                p.age = p.age + dt
                if p.age >= p.life then
                    p.on = nil
                    p.t:Hide()
                else
                    busy = true
                    if not p.rise then p.vy = p.vy + 260 * dt end
                    p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                    p.t:ClearAllPoints()
                    p.t:SetPoint("CENTER", root, "TOPLEFT", p.x, -p.y)
                    p.t:SetAlpha(1 - p.age / p.life)
                end
            end
        end
        for _, c in ipairs(coins) do
            if c.on then
                busy = true
                c.age = c.age + dt
                local k = (c.age - c.wait) / .72
                if k >= 1 then
                    c.on = nil
                    c.t:Hide()
                elseif k > 0 then
                    c.t:SetSize(math.max(2, c.size * math.abs(math.cos(k * 11 + c.wait * 40))), c.size)
                    c.t:ClearAllPoints()
                    c.t:SetPoint("CENTER", root, "TOPLEFT", c.x0 + (c.x1 - c.x0) * k, -(c.y0 + (c.y1 - c.y0) * k - 4 * c.high * k * (1 - k)))
                    c.t:SetAlpha(math.min(1, (1 - k) * 5))
                    c.t:Show()
                end
            end
        end
        if root.drain then
            root.drain = root.drain + dt
            busy = true
            root.pile:SetAlpha(math.max(0, 1 - root.drain / .7))
            if root.drain >= .7 then
                root.drain = nil
                root.pile:Hide()
                root.pile:SetAlpha(1)
            end
        end
        return busy
    end
    local function sizeCall(call, k, alpha)
        call.word:SetSize(880 * k, 220 * k)
        call.word:SetAlpha(alpha)
        call.shade:SetAlpha(.42 * alpha)
    end
    local function stepCall(dt)
        local call = root.call
        if not (call and call.age) then return end
        call.age = call.age + dt
        local a = call.age
        if a < .10 then
            local p = a / .10
            sizeCall(call, 2.6 - 1.6 * p * p, math.min(1, p * 1.5))
        elseif a < .82 then
            if not call.hit then
                call.hit = true
                Stage.Flash(1, .62, .24)
                Stage.Shake()
                Stage.Burst(449, 262, 46, 1, .62, .20, 420)
            end
            local t = a - .10
            sizeCall(call, 1 + .05 * t / .72 - .08 * math.exp(-t / .05), 1)
        elseif a < 1.04 then
            local q = (a - .82) / .22
            sizeCall(call, 1.05 + .5 * q * q, 1 - q)
        else
            call.age = nil
            call:Hide()
            return
        end
        return true
    end
    function Stage.Fight()
        if not (root and root:IsVisible()) then return end
        local call = root.call
        if not call then
            call = CreateFrame("Frame", nil, root)
            root.call = call
            call:SetAllPoints()
            call:SetFrameLevel(root.base + 60)
            call.shade = call:CreateTexture(nil, "BACKGROUND")
            call.shade:SetAllPoints()
            call.shade:SetColorTexture(0, 0, 0, 1)
            call.word = call:CreateTexture(nil, "ARTWORK")
            call.word:SetTexture(MEDIA .. "st-fight", nil, nil, "TRILINEAR")
            call.word:SetPoint("CENTER", call, "TOPLEFT", 431, -262)
        end
        call.hit = nil
        call:Show()
        if Games.Motion() then
            call.age = 0
            sizeCall(call, 2.6, 0)
            root.loop:Start()
        else
            call.age = nil
            sizeCall(call, 1, 1)
            local token = {}
            call.token = token
            C_Timer.After(.9, function() if call.token == token and not call.age then call:Hide() end end)
        end
    end
    local function clearMotion()
        if root.call then root.call.age = nil root.call:Hide() end
        for _, p in ipairs(parts) do p.on = nil p.t:Hide() end
        for _, c in ipairs(coins) do c.on = nil c.t:Hide() end
        root.landed, root.drain = nil, nil
        root.pile:SetAlpha(1)
        for _, d in ipairs(root.dice) do
            if d.go then local face = d.go.face d.go = nil restDie(d, face) end
        end
        for _, f in ipairs(sides) do f:Centre() f.glow = f.lit and 1 or 0 f:Glow() end
        root.loop:Stop()
    end
    Stage.Clear = function() if root then clearMotion() end end

    local function step(dt, loop)
        local busy = stepDice(dt)
        busy = stepSparks(dt) or busy
        busy = stepCall(dt) or busy
        for _, f in ipairs(sides) do
            if f.turn and f:Step(dt) then busy = true end
            local goal = f.lit and 1 or 0
            if f.glow ~= goal then
                local d = dt * 4
                f.glow = goal > f.glow and math.min(goal, f.glow + d) or math.max(goal, f.glow - d)
                f:Glow()
                busy = true
            end
        end
        for _, h in ipairs(Stage.huds) do if h.frame:IsVisible() and h:Step(dt) then busy = true end end
        if not busy then loop:Stop() end
    end
    Stage.huds = {}

    local function fader(t, from, secs)
        t:SetAlpha(0)
        local g = t:CreateAnimationGroup()
        local a = g:CreateAnimation("Alpha")
        a:SetFromAlpha(from)
        a:SetToAlpha(0)
        a:SetDuration(secs)
        if a.SetSmoothing then a:SetSmoothing("OUT") end
        return g
    end
    local function replay(g) if g:IsPlaying() then g:Stop() end g:Play() end
    Stage.Replay = replay
    function Stage.Flash(r, g, b)
        if not Games.Motion() then return end
        front.flash:SetVertexColor(r, g, b)
        replay(front.fade)
    end
    function Stage.Shake() if Games.Motion() and root.win and root.win.shake then root.win.shake:Play() end end
    function Stage.Danger(level)
        local t = front.danger
        if t.level == level then return end
        t.level = level
        t:SetShown(level > 0)
        t.pulse:Stop()
        t:SetAlpha(level)
        if level > .3 and Games.Motion() then
            t.beat:SetFromAlpha(level)
            t.beat:SetToAlpha(level * .55)
            t.beat:SetDuration(level > .5 and .42 or .75)
            t.pulse:Play()
        end
    end
    function Stage.Pot(gold)
        local n = not gold and 0 or gold < 100 and 1 or gold < 1000 and 2 or 3
        root.pile:SetShown(n > 0)
        root.pile:SetAlpha(1)
        if n > 0 then root.pile:SetTexCoord(0, 1, (n - 1) / 4, n / 4) end
    end

    local idle
    local function chat()
        if not (root and root:IsVisible()) then idle = nil return end
        idle = C_Timer.NewTimer and C_Timer.NewTimer(5 + math.random() * 5, chat) or C_Timer.After(7, chat)
        if not Games.Motion() or root.quiet then return end
        local f = sides[math.random(2)]
        local list = f.idle
        if f.who and f.live and not f.acting and list and #list > 0 then f:Act(list[math.random(#list)]) end
    end

    local watcher
    local function lookAgain()
        if not (root and root:IsVisible()) or watcher.last and GetTime() - watcher.last < .15 then return end
        watcher.last = GetTime()
        for _, f in ipairs(sides) do if f.who and f.rank < 3 and unitFor(f.who) then f:Look() end end
    end
    local function watch()
        if watcher then return end
        watcher = CreateFrame("Frame", nil, root)
        local events = { "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "GROUP_ROSTER_UPDATE", "PLAYER_FOCUS_CHANGED" }
        watcher:SetScript("OnEvent", lookAgain)
        watcher:SetScript("OnShow", function(self) for _, e in ipairs(events) do pcall(self.RegisterEvent, self, e) end end)
        watcher:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
        if watcher:IsVisible() then for _, e in ipairs(events) do pcall(watcher.RegisterEvent, watcher, e) end end
    end

    local function make()
        root = CreateFrame("Frame", nil, UIParent)
        root:Hide()
        Stage.root = root
        root:SetSize(Stage.W - 2, Stage.H - Stage.TOP - 1)
        if root.SetClipsChildren then root:SetClipsChildren(true) end
        room = root:CreateTexture(nil, "BACKGROUND")
        room:SetAllPoints()
        room:SetTexture(MEDIA .. "st-room", nil, nil, "TRILINEAR")
        room:SetTexCoord(1 / 900, 899 / 900, 0, 599 / 600)
        root.dim = root:CreateTexture(nil, "BORDER")
        root.dim:SetAllPoints()
        root.dim:SetColorTexture(.012, .010, .020, 1)
        root.table = CreateFrame("Frame", nil, root)
        root.table:SetAllPoints()
        local desk = root.table:CreateTexture(nil, "BACKGROUND")
        desk:SetTexture(MEDIA .. "st-table", nil, nil, "TRILINEAR")
        desk:SetPoint("TOPLEFT", 322, -272)
        desk:SetSize(256, 240)
        root.pile = root.table:CreateTexture(nil, "ARTWORK")
        root.pile:SetTexture(MEDIA .. "st-gold", nil, nil, "TRILINEAR")
        root.pile:SetPoint("TOPLEFT", 350, -240)
        root.pile:SetSize(200, 100)
        root.pile:Hide()
        root.top = CreateFrame("Frame", nil, root)
        root.top:SetAllPoints()
        front = CreateFrame("Frame", nil, root)
        root.front = front
        front:SetAllPoints()
        front.edge = front:CreateTexture(nil, "BACKGROUND")
        front.edge:SetAllPoints()
        front.edge:SetTexture(MEDIA .. "st-edge")
        front.edge:SetVertexColor(0, 0, 0, .85)
        front.danger = front:CreateTexture(nil, "BORDER")
        front.danger:SetAllPoints()
        front.danger:SetTexture(MEDIA .. "st-edge")
        front.danger:SetBlendMode("ADD")
        front.danger:SetVertexColor(.95, .10, .03)
        front.danger:Hide()
        front.danger.pulse = front.danger:CreateAnimationGroup()
        front.danger.pulse:SetLooping("BOUNCE")
        front.danger.beat = front.danger.pulse:CreateAnimation("Alpha")
        if front.danger.beat.SetSmoothing then front.danger.beat:SetSmoothing("IN_OUT") end
        front.flash = front:CreateTexture(nil, "OVERLAY")
        front.flash:SetAllPoints()
        front.flash:SetColorTexture(1, 1, 1, 1)
        front.flash:SetBlendMode("ADD")
        front.fade = fader(front.flash, .30, .38)
        Games.Loop(root, step)
        makeDice()
        sides = { fighter(1), fighter(-1) }
        Stage.left, Stage.right = sides[1], sides[2]
        watch()
        root:SetScript("OnShow", function()
            for _, f in ipairs(sides) do
                if f.who then
                    if f.rank < 3 then f.rank = -1 end
                    f.bad = nil
                end
                f:Look()
            end
            if not idle then chat() end
        end)
        root:SetScript("OnHide", function()
            clearMotion()
            Stage.Danger(0)
            front.fade:Stop()
            if root.win and root.win.shake then root.win.shake:Stop() end
        end)
    end

    local LAYERS = { back = 1, body = 2, table = 8, top = 10, hit = 12, front = 14 }
    local function layers()
        local base = root.win:GetFrameLevel() + 1
        if root.base == base then return end
        root.base = base
        root:SetFrameLevel(base)
        for i, f in ipairs(sides) do
            f.back:SetFrameLevel(base + LAYERS.back)
            f.body:SetFrameLevel(base + LAYERS.body + i)
            for _, kind in ipairs({ "PlayerModel", "DressUpModel" }) do if f[kind] then f[kind]:SetFrameLevel(base + LAYERS.body + i + 1) end end
            f.hit:SetFrameLevel(base + LAYERS.hit)
        end
        root.table:SetFrameLevel(base + LAYERS.table)
        root.top:SetFrameLevel(base + LAYERS.top)
        front:SetFrameLevel(base + LAYERS.front)
        if root.call then root.call:SetFrameLevel(base + 60) end
        if root.win.ui and root.win.ui:GetFrameLevel() ~= base + 20 then root.win.ui:SetFrameLevel(base + 20) end
    end

    function Stage.Mount(win, spread, dim)
        if not root then make() end
        local moved = root.win ~= win
        if moved then
            root.win, root.base = win, nil
            root:SetParent(win)
            root:ClearAllPoints()
            root:SetPoint("TOPLEFT", 1, -Stage.TOP + 1)
            root:Show()
        end
        layers()
        spread = spread or 260
        if root.spread ~= spread then
            root.spread = spread
            for _, f in ipairs(sides) do
                f.body:ClearAllPoints()
                f.body:SetPoint("BOTTOM", root, "TOPLEFT", 450 - f.dir * spread, -(FLOOR + 44))
            end
        end
        root.dim:SetAlpha(dim or 0)
        root.dim:SetShown((dim or 0) > 0)
        return root
    end
    function Stage.Mounted(win) return root ~= nil and root.win == win and root:IsVisible() end
    function Stage.Cast(on)
        for _, f in ipairs(sides) do
            f.back:SetShown(on)
            f.body:SetShown(on)
            f.hit:SetShown(on)
        end
    end

    function Stage.Surface(win)
        local ui = CreateFrame("Frame", nil, win)
        ui:SetFrameLevel(win:GetFrameLevel() + 21)
        ui:SetPoint("TOPLEFT", 1, -Stage.TOP + 1)
        ui:SetSize(Stage.W - 2, Stage.H - Stage.TOP - 1)
        win.ui = ui
        win.shake = win:CreateAnimationGroup()
        for i, dx in ipairs({ 4, -8, 7, -5, 2 }) do
            local a = win.shake:CreateAnimation("Translation")
            a:SetOffset(dx, 0)
            a:SetDuration(.045)
            a:SetOrder(i)
        end
        win:HookScript("OnMouseDown", function() C_Timer.After(0, function() if root and root.win == win then layers() end end) end)
        return ui
    end

    function Stage.Fit(fs, text, size, width, least)
        if fs.stText ~= text or fs.stWidth ~= width or fs.stSize ~= size then
            fs.stText, fs.stWidth, fs.stSize = text, width, size
            local plain = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local now = size
            if Addon.UIKit.TextWidth then
                while now > (least or 11) and Addon.UIKit.TextWidth(plain, now) > width do now = now - 1 end
            end
            Kit.SetFont(fs, now)
            fs.stNow = now
        end
        fs:SetText(text)
        return fs.stNow
    end
    local fit = Stage.Fit
    local function heavy(fs, depth)
        fs:SetShadowColor(0, 0, 0, .9)
        fs:SetShadowOffset(depth or 2, -(depth or 2))
        return fs
    end
    function Stage.Text(parent, x, y, size, colour, align, depth)
        align = align or "CENTER"
        local fs = heavy(Kit.Text(parent, size, colour or C.white, align), depth)
        fs:SetPoint(align, parent, "TOPLEFT", x, -y)
        return fs
    end

    function Stage.Solid(b)
        local t = b:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetAllPoints()
        t:SetColorTexture(.055, .045, .055, 1)
        return b
    end

    local Hud = {}
    Hud.__index = Hud
    local BAR_W, BAR_H = 344, 24
    local INK = { 1, .95, .86 }
    local GOLD = { 1, .81, .39 }

    local function bar(h, dir)
        local b = CreateFrame("Frame", nil, h.frame)
        b:SetSize(BAR_W, BAR_H)
        b:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * 22, -16)
        b.dir = dir
        local function tex(layer, sub, file)
            local t = b:CreateTexture(nil, layer, nil, sub)
            t:SetTexture(file and MEDIA .. file or "Interface\\Buttons\\WHITE8X8")
            return t
        end
        b.back = tex("BACKGROUND", 0, "st-bar")
        b.back:SetAllPoints()
        b.back:SetVertexColor(.03, .03, .04, .86)
        b.ghost, b.fill = tex("BORDER", 0), tex("BORDER", 1)
        b.ghost:SetVertexColor(.80, .13, .09)
        b.shine, b.shade = tex("BORDER", 2), tex("BORDER", 3)
        b.shine:SetVertexColor(1, 1, 1, .26)
        b.shade:SetVertexColor(0, 0, 0, .26)
        local corner = dir == 1 and "RIGHT" or "LEFT"
        for _, t in ipairs({ b.ghost, b.fill }) do
            t:SetPoint("TOP" .. corner)
            t:SetPoint("BOTTOM" .. corner)
            t:SetWidth(BAR_W)
        end
        b.shine:SetPoint("TOPLEFT", b.fill)
        b.shine:SetPoint("TOPRIGHT", b.fill)
        b.shine:SetHeight(7)
        b.shade:SetPoint("BOTTOMLEFT", b.fill)
        b.shade:SetPoint("BOTTOMRIGHT", b.fill)
        b.shade:SetHeight(6)
        if b.CreateMaskTexture then
            local mask = b:CreateMaskTexture()
            mask:SetAllPoints(b)
            mask:SetTexture(MEDIA .. (dir == 1 and "st-bar" or "st-bar2"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            for _, t in ipairs({ b.ghost, b.fill, b.shine, b.shade }) do t:AddMaskTexture(mask) end
        end
        b.trim = tex("ARTWORK", 0, "st-bartrim")
        b.trim:SetAllPoints()
        b.trim:SetVertexColor(1, .81, .42)
        if dir == -1 then
            b.back:SetTexture(MEDIA .. "st-bar2")
            b.trim:SetTexCoord(1, 0, 0, 1)
        end
        b.at, b.goal, b.behind = 1, 1, 1
        b.name = Stage.Text(h.frame, dir == 1 and 26 or 872, 56, 20, C.white, dir == 1 and "LEFT" or "RIGHT")
        b.value = Stage.Text(h.frame, dir == 1 and 360 or 538, 58, 26, INK, dir == 1 and "RIGHT" or "LEFT")
        b.note = Stage.Text(h.frame, dir == 1 and 26 or 872, 78, 13, GOLD, dir == 1 and "LEFT" or "RIGHT", 1)
        return b
    end
    local function paintBar(b)
        b.fill:SetWidth(math.max(.5, BAR_W * b.at))
        b.ghost:SetWidth(math.max(.5, BAR_W * b.behind))
        local some = b.at > .004
        b.fill:SetShown(some)
        b.shine:SetShown(some)
        b.shade:SetShown(some)
        b.ghost:SetShown(b.behind > .004)
    end

    function Stage.Hud(ui)
        local h = setmetatable({}, Hud)
        h.frame = CreateFrame("Frame", nil, ui)
        h.frame:SetAllPoints()
        h.sky = h.frame:CreateTexture(nil, "BACKGROUND")
        h.sky:SetPoint("TOPLEFT")
        h.sky:SetPoint("TOPRIGHT")
        h.sky:SetHeight(118)
        h.sky:SetTexture(MEDIA .. "st-fade")
        h.sky:SetVertexColor(0, 0, 0, .88)
        h.bars = { bar(h, 1), bar(h, -1) }
        h.disc = h.frame:CreateTexture(nil, "ARTWORK")
        h.disc:SetTexture(MEDIA .. "st-disc", nil, nil, "TRILINEAR")
        h.disc:SetSize(150, 75)
        h.disc:SetPoint("CENTER", h.frame, "TOPLEFT", 449, -38)
        h.stake = Stage.Text(h.frame, 449, 38, 26, GOLD)
        h.stakeNote = Stage.Text(h.frame, 449, 57, 11, C.white, "CENTER", 1)
        h.line = Stage.Text(h.frame, 449, 146, 20, INK)
        h.box = CreateFrame("Frame", nil, h.frame)
        h.box:SetSize(340, 84)
        h.box:SetPoint("CENTER", h.frame, "TOPLEFT", 449, -196)
        h.number = heavy(Kit.Text(h.box, 84, INK, "CENTER"), 3)
        h.number:SetPoint("CENTER")
        h.halo = h.frame:CreateTexture(nil, "BORDER")
        h.halo:SetTexture(UI .. "glow-soft")
        h.halo:SetVertexColor(0, 0, 0, .62)
        h.halo:SetSize(470, 230)
        h.halo:SetPoint("CENTER", h.frame, "TOPLEFT", 449, -190)
        h.note = Stage.Text(h.frame, 449, 245, 15, INK)
        h.foot = h.frame:CreateTexture(nil, "BACKGROUND")
        h.foot:SetPoint("BOTTOMLEFT")
        h.foot:SetPoint("BOTTOMRIGHT")
        h.foot:SetHeight(56)
        h.foot:SetColorTexture(.020, .017, .026, .88)
        Kit.Line(h.frame, "BOTTOM", GOLD, 0)
        h.rule = h.frame:CreateTexture(nil, "BORDER")
        h.rule:SetPoint("BOTTOMLEFT", 0, 56)
        h.rule:SetPoint("BOTTOMRIGHT", 0, 56)
        h.rule:SetHeight(1)
        h.rule:SetColorTexture(1, .81, .39, .38)
        Stage.huds[#Stage.huds + 1] = h
        return h
    end
    function Hud:Bars(on)
        for _, b in ipairs(self.bars) do
            b:SetShown(on)
            b.name:SetShown(on)
            b.value:SetShown(on)
            b.note:SetShown(on)
        end
    end
    function Hud:Side(i, name, hex, value, share, note)
        local b = self.bars[i]
        local r, g, bl = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
        b.fill:SetVertexColor(r, g, bl)
        fit(b.value, value or "", 26, 110)
        fit(b.name, "|cff" .. hex .. (name or "") .. "|r", 20, 224)
        fit(b.note, note or "", 13, 300)
        share = math.max(0, math.min(1, share or 1))
        b.goal = share
        if not Games.Motion() or not self.frame:IsVisible() or b.fresh then
            b.at, b.behind, b.fresh = share, share, nil
            paintBar(b)
        elseif b.at ~= share or b.behind ~= share then root.loop:Start() end
    end
    function Hud:Fresh() for _, b in ipairs(self.bars) do b.fresh = true end self.fall = nil end
    function Hud:Tone(c) if self.tone ~= c then self.tone = c self.number:SetTone(c) end end
    function Hud:Number(text, tone, size)
        self.box:SetShown(text ~= nil)
        if not text then return end
        fit(self.number, text, size or 84, 330)
        self:Tone(tone or INK)
    end
    function Hud:Odds(n)
        local strip = self.odds
        if not n or n < 2 or n > 10 then
            if strip then strip:Hide() strip.at = nil strip.mark:Hide() end
            return
        end
        if not strip then
            strip = CreateFrame("Frame", nil, self.frame)
            self.odds = strip
            strip:SetPoint("CENTER", self.frame, "TOPLEFT", 449, -274)
            strip.cells = {}
            strip.mark = strip:CreateTexture(nil, "BORDER")
            strip.mark:SetSize(30, 21)
        end
        strip.mark:Hide()
        strip.at = nil
        strip:Show()
        if strip.count == n then return end
        strip.count = n
        strip:SetSize(n * 33, 23)
        for i = 1, math.max(n, #strip.cells) do
            local cell = strip.cells[i]
            if not cell then
                cell = strip:CreateTexture(nil, "BACKGROUND")
                strip.cells[i] = cell
                cell:SetSize(30, 21)
                cell:SetPoint("LEFT", strip, "LEFT", (i - 1) * 33 + 1, 0)
                if i == 1 then cell:SetColorTexture(.62, .08, .04, .98)
                else cell:SetColorTexture(.04, .025, .02, .87) end
                cell.rim = strip:CreateTexture(nil, "ARTWORK")
                cell.rim:SetSize(30, 2)
                cell.rim:SetPoint("BOTTOM", cell)
                if i == 1 then cell.rim:SetColorTexture(1, .32, .2, 1)
                else cell.rim:SetColorTexture(1, .74, .4, .58) end
                cell.label = Stage.Text(strip, (i - 1) * 33 + 16, 10, 15, i == 1 and C.white or INK, "CENTER", 1)
                cell.label:SetText(tostring(i))
            end
            cell:SetShown(i <= n)
            cell.label:SetShown(i <= n)
            cell.rim:SetShown(i <= n)
        end
    end
    function Hud:Mark(n)
        local strip = self.odds
        if not strip or not strip:IsShown() or not n or n > strip.count or strip.at == n then return end
        strip.at = n
        strip.mark:ClearAllPoints()
        strip.mark:SetPoint("CENTER", strip.cells[n])
        if n == 1 then strip.mark:SetColorTexture(1, .2, .08, .86)
        else strip.mark:SetColorTexture(.73, .43, .09, .82) end
        strip.mark:Show()
    end
    function Hud:Fall(from, to, secs)
        if not Games.Motion() then self:Number(Games.Commas(to)) return end
        self.fall = { from = from, to = to, t = 0, secs = secs or .92, tick = 0 }
        self.box:Show()
        root.loop:Start()
    end
    function Hud:Step(dt)
        local busy
        for _, b in ipairs(self.bars) do
            if b.at ~= b.goal or b.behind ~= b.at then
                busy = true
                local d = (b.goal - b.at) * math.min(1, dt * 11)
                b.at = math.abs(b.goal - b.at) < .003 and b.goal or b.at + d
                if b.behind < b.at then b.behind = b.at
                else
                    b.behind = b.behind - math.max(.12, (b.behind - b.at) * 2.6) * dt
                    if b.behind <= b.at then b.behind = b.at end
                end
                paintBar(b)
            end
        end
        local f = self.fall
        if f then
            busy = true
            f.t, f.tick = f.t + dt, f.tick - dt
            local k = math.min(1, f.t / f.secs)
            if f.tick <= 0 then
                f.tick = .028 + .05 * k
                if f.from <= 10 then
                    local width = f.from - 1
                    local sweep = 2 * width * (f.from <= 3 and 2 or 1) + f.from - f.to
                    local index = math.floor(sweep * (1 - (1 - k) ^ 1.35) + .5) % (2 * width)
                    self:Mark(1 + math.abs(index - width))
                else
                    local left = (f.from - f.to) * (1 - smooth(k))
                    local roll = math.floor(f.to + left * (.55 + .45 * math.random()) + .5)
                    fit(self.number, Games.Commas(math.max(2, roll)), 84, 330)
                end
            end
            if k >= 1 then
                self.fall = nil
                self:Mark(f.to)
                fit(self.number, Games.Commas(f.to), 84, 330)
            end
        end
        return busy
    end
    function Hud:Stake(text, note, size)
        self.disc:SetShown(text ~= nil)
        self.stake:ClearAllPoints()
        self.stake:SetPoint("CENTER", self.frame, "TOPLEFT", 449, note and -32 or -38)
        self.stake:SetWordWrap(false)
        self.stake:SetWidth(0)
        fit(self.stake, text or "", size or 26, 124, 12)
        self.stakeNote:SetText(note or "")
    end
    function Hud:Line(text, tone)
        fit(self.line, text or "", 20, 360)
        self.line:SetTone(tone or INK)
    end
    function Hud:Note(text) fit(self.note, text or "", 15, 360) end

    local CLASSES = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
    local function tile(parent, size)
        local t = CreateFrame("Button", nil, parent)
        t:SetSize(size, size)
        t.back = t:CreateTexture(nil, "BACKGROUND")
        t.back:SetAllPoints()
        t.back:SetColorTexture(.075, .066, .085, .92)
        t.pic = t:CreateTexture(nil, "ARTWORK")
        t.pic:SetPoint("TOPLEFT", 2, -2)
        t.pic:SetPoint("BOTTOMRIGHT", -2, 2)
        t.letter = heavy(Kit.Text(t, math.floor(size * .46), C.white, "CENTER"), 1)
        t.letter:SetPoint("CENTER")
        t.hot = t:CreateTexture(nil, "HIGHLIGHT")
        t.hot:SetPoint("TOPLEFT", 2, -2)
        t.hot:SetPoint("BOTTOMRIGHT", -2, 2)
        t.hot:SetColorTexture(1, 1, 1, .20)
        t.hot:SetBlendMode("ADD")
        Kit.Edge(t, C.borderDim)
        t.badge = t:CreateTexture(nil, "OVERLAY")
        t.badge:SetHeight(4)
        t.badge:SetPoint("BOTTOMLEFT", 2, 2)
        t.badge:SetPoint("BOTTOMRIGHT", -2, 2)
        t.badge:Hide()
        t:SetScript("OnEnter", function(self) if self.entry then Kit.Tip(self, self.label, self.entry.lines, "ANCHOR_TOP") end end)
        t:SetScript("OnLeave", Addon.UIKit.DropTip)
        t:SetScript("OnHide", Addon.UIKit.DropTip)
        return t
    end
    local function dressTile(t, e, picked)
        t.entry = e
        t:EnableMouse(e ~= nil)
        t.letter:SetText("")
        t.badge:SetShown(e and e.badge and true or false)
        if e and e.badge then
            local hex = e.badge
            t.badge:SetColorTexture(tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255)
        end
        if not e then
            t.pic:Hide()
            t.shown = nil
            t.back:SetAlpha(1)
            Kit.EdgeColor(t, C.border, .75)
            return
        end
        t.back:SetAlpha(1)
        local hex = e.hex or Games.ClassHex(Games.Name(e.name), true)
        t.label = "|cff" .. hex .. (Games.Name(e.name) or "?") .. "|r"
        local r, g, b = tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
        if picked then Kit.EdgeColor(t, GOLD, 1) else Kit.EdgeColor(t, { r, g, b }, .75) end
        t.pic:SetAlpha(e.off and .35 or 1)
        if e.more then
            t.pic:Hide()
            t.letter:SetText(e.more)
            t.label = e.tip
            Kit.EdgeColor(t, C.border, 1)
            return
        end
        local unit = unitFor(e.name)
        if unit and UnitIsVisible and not yes(UnitIsVisible(unit)) then unit = nil end
        if unit and SetPortraitTexture and pcall(SetPortraitTexture, t.pic, unit, true) then
            t.pic:SetTexCoord(.10, .90, .10, .90)
            t.pic:Show()
            return
        end
        local known = FojjiCoreDB and FojjiCoreDB.gameClasses
        local class = e.class or known and known[Games.Key(e.name) or ""]
        local at = not FDJ.Secret(class) and class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
        if type(at) == "table" and at[4] then
            t.pic:SetTexture(CLASSES)
            local pad = .016
            t.pic:SetTexCoord(at[1] + pad, at[2] - pad, at[3] + pad, at[4] - pad)
            t.pic:Show()
        else
            t.pic:Hide()
            t.letter:SetText(((Games.Name(e.name) or "?"):match("^[%z\1-\127\194-\244][\128-\191]*") or "?"):upper())
            t.letter:SetTextColor(r, g, b)
        end
    end
    function Stage.Tiles(parent, count, cols, size, gap)
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(cols * (size + gap) - gap, math.ceil(count / cols) * (size + gap) - gap)
        row.tiles = {}
        for i = 1, count do
            local t = tile(row, size)
            t:SetPoint("TOPLEFT", ((i - 1) % cols) * (size + gap), -math.floor((i - 1) / cols) * (size + gap))
            t:SetScript("OnClick", function(self) if self.entry and row.onPick then row.onPick(self.entry, self) end end)
            row.tiles[i] = t
        end
        function row:Fill(list, picked, bare)
            for i, t in ipairs(self.tiles) do
                local e = list[i]
                if i == count and #list > count then e = { more = "+" .. (#list - count + 1), tip = "More players" } end
                dressTile(t, e, e and picked and e.name and picked(e.name))
                t:SetShown(e ~= nil or not bare)
            end
        end
        return row
    end
end

local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local FDJ = Addon.Games.Base
local Games = Addon.Games
local Kit, C = FDJ.Kit, FDJ.Colors
local Stage = Games.Stage

local DR = {}
Games.Deathroll = DR

local CHALLENGE_TIME = 60
local IDLE_TIME = 300
local game, invite, setup, view
local accepted, asking = {}, {}
local seen = {}

local function me() return FDJ.PlayerName() end
local function short(n) return n and Games.Name(n) or n end
local function key(n) return Games.Key(n) or "" end
local same = Games.Same
local function side(s, who) if same(who, s.a) then return "a" elseif same(who, s.b) then return "b" end end
local function paint(name) return "|cff" .. Games.ClassHex(short(name), true) .. (short(name) or "?") .. "|r" end
local function other(s, who) return same(who, s.a) and s.b or s.a end
local function amIn(s) return s and (same(s.a, me()) or same(s.b, me())) end
local function wagerText(s) return s.wager and (" for " .. s.wager) or "" end
local function cleanWager(value)
    if type(value) ~= "string" then return nil end
    local text = value:gsub("[~|%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    local n = 40
    while n > 0 and (text:byte(n + 1) or 0) >= 128 and text:byte(n + 1) < 192 do n = n - 1 end
    text = text:sub(1, n)
    return text ~= "" and text or nil
end

local function moneyOf(w)
    if type(w) ~= "string" then return nil end
    local gold = w:match("^%s*(%d+)%s*[gG]?%s*$")
    return gold and tonumber(gold) or nil
end
local function coins(g)
    return tostring(math.floor(g or 0)) .. "|cffffd100g|r"
end

local plainName = Games.Key
local function myStats()
    FojjiCoreDB.drStats = FojjiCoreDB.drStats or {}
    local k = Games.Slot(FojjiCoreDB.drStats, me()) or "?"
    FojjiCoreDB.drStats[k] = FojjiCoreDB.drStats[k] or { won = 0, lost = 0, w = 0, l = 0, gold = true }
    local m = FojjiCoreDB.drStats[k]
    if not m.gold then m.won, m.lost, m.gold = math.floor(m.won / 10000), math.floor(m.lost / 10000), true end
    return m
end
local function guildStore()
    FojjiCoreDB.drGuild = FojjiCoreDB.drGuild or {}
    if not FojjiCoreDB.drNames4 then
        FojjiCoreDB.drNames4 = true
        Games.Rekey(FojjiCoreDB.drGuild, function(e, was) return (e.t or 0) > (was.t or 0) end)
    end
    return FojjiCoreDB.drGuild
end
local send
local refreshBoard
local function share(force)
    if not Addon.Games.CanShare() then return end
    if not (IsInGuild and IsInGuild()) then return end
    local m = myStats()
    if m.w + m.l == 0 then return end
    if not force and time() - (m.sent or 0) < 3600 then return end
    m.sent = time()
    send("G", ("%d~%d~%d~%d"):format(m.won, m.lost, m.w, m.l), "GUILD")
end
C_Timer.After(50, function() if FojjiCoreDB then share() end end)
table.insert(Games.onOpen, function() if not (game and game.spectating) then share() end end)

local function say(text)
    local channel = FDJ.GroupChannel()
    if not (channel and not IsInRaid() and FDJ.Say(text, channel)) then FDJ.Print(text) end
end

local ROLL
do
    local fmt = type(RANDOM_ROLL_RESULT) == "string" and RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    fmt = fmt:gsub("%%%d%$", "%%")
    ROLL = "^" .. fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
local function parseRoll(text)
    text = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local who, roll, lo, hi = text:match(ROLL)
    if not who then who, roll, lo, hi = text:match("^(.-)%s+%S+%s+(%d+)%s*%((%d+)%s*%-%s*(%d+)%)") end
    return who, tonumber(roll), tonumber(lo), tonumber(hi)
end
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local SOFT = { 0.682, 0.702, 0.737 }
local PALE = { 0.82, 0.84, 0.88 }
local GOLD = { 1, 0.81, 0.39 }
local LOSS = { 1, 0.478, 0.42 }
local AMBER = { 1, 0.76, 0.30 }
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"

local function commas(n)
    n = math.floor(tonumber(n) or 0)
    if Games.Commas then return Games.Commas(n) end
    local text = tostring(n)
    while true do
        local out, k = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
        text = out
        if k == 0 then return text end
    end
end

local function put(fs, text)
    if fs.drText ~= text then
        fs.drText = text
        fs:SetText(text)
    end
end
local function tone(fs, c)
    if fs.drTone ~= c then
        fs.drTone = c
        if fs.SetTone then fs:SetTone(c) else fs:SetTextColor(c[1], c[2], c[3]) end
    end
end
local function hexOf(name) return Games.ClassHex(short(name), true) end
local function rgbOf(hex)
    return (tonumber(hex:sub(1, 2), 16) or 255) / 255, (tonumber(hex:sub(3, 4), 16) or 255) / 255, (tonumber(hex:sub(5, 6), 16) or 255) / 255
end
local SPARE = { "ffd27c", "7fd8ff", "ff9bb0" }
local function apart(x, y)
    local r, g, b = rgbOf(x)
    local R, G, B = rgbOf(y)
    return math.abs(r - R) + math.abs(g - G) + math.abs(b - B)
end
local function tint(s, who)
    local base = amIn(s) and me() or s.a
    local mine = hexOf(base)
    if same(who, base) then return mine end
    local hex = hexOf(who)
    if apart(hex, mine) >= 0.45 then return hex end
    local best, most = hex, -1
    for _, c in ipairs(SPARE) do
        local d = apart(c, mine)
        if d > most then best, most = c, d end
    end
    return best
end
local function ink(s, who) return "|cff" .. tint(s, who) .. (short(who) or "?") .. "|r" end

function DR.RiskText(n)
    if type(n) ~= "number" or n < 2 or n > 1000000 then return nil end
    local p = 100 / n
    local fmt = p >= 1 and "%.2f" or p >= 0.1 and "%.3f" or p >= 0.01 and "%.4f" or p >= 0.001 and "%.5f" or "%.6f"
    return fmt:format(p):gsub("0+$", ""):gsub("%.$", "") .. "%"
end

local VOICES = {
    Human = { 6921, 6916, 6923, 6918, 1921, 2045 },
    Dwarf = { 6901, 6895, 6903, 6894, 1635, 1699 },
    NightElf = { 6931, 6926, 6933, 6928, 2164, 2275 },
    Gnome = { 6911, 6906, 6913, 6908, 1756, 1798 },
    Orc = { 6941, 6936, 6943, 6938, 2332, 2387 },
    Scourge = { 6972, 6967, 6974, 6969, 2109, 2220 },
    Tauren = { 6951, 6946, 6953, 6948, 2488, 2489 },
    Troll = { 6961, 6956, 6963, 6958, 1866, 1990 },
}
local MURLOC, GIGGLE, COIN_BIG, COIN = 420, 6913, 567413, 567428
local voices, lastTake = {}, {}
function DR.SoundsOn() return not (FojjiCoreDB and FojjiCoreDB.drSounds == false) end
local function audible(frame, sound)
    if not (frame and frame:IsVisible()) then return false end
    if sound then return sound.On() end
    return DR.SoundsOn()
end
local function playClip(clip)
    if PlaySoundFile then pcall(PlaySoundFile, clip, "Master") end
end
function DR.Dice(kind, frame)
    if not audible(frame) then return end
    local now = GetTime()
    if lastTake.at and now >= lastTake.at and now - lastTake.at < (kind == "roll" and .32 or .2) then return end
    lastTake.at = now
    local n = math.random(3)
    if n == lastTake[kind] then n = n % 3 + 1 end
    lastTake[kind] = n
    playClip(Games.Media .. "dr-" .. kind .. n .. ".ogg")
end
local function personOf(name)
    local race, sex
    local unit = same(name, me()) and "player" or DR.UnitOf(name)
    if unit then
        local _, r = UnitRace(unit)
        race, sex = r, UnitSex(unit)
        if FDJ.Secret(race) or FDJ.Secret(sex) then return end
    else race, sex = Stage.RaceOf(name) end
    return VOICES[race or ""], sex == 3 and 1 or 0
end
function DR.Hush()
    for i = #voices, 1, -1 do
        if StopSound then pcall(StopSound, voices[i], 300) end
        voices[i] = nil
    end
    voices.show = nil
end
local function utter(kit, secs)
    if not PlaySound then return end
    local ok, _, handle = pcall(PlaySound, kit, "Master")
    if not ok or type(handle) ~= "number" then return end
    voices[#voices + 1] = handle
    if secs and StopSound then C_Timer.After(secs, function() pcall(StopSound, handle, 700) end) end
end
function DR.Verdict(frame, winner, loser, gold, sound)
    if not audible(frame, sound) then return end
    DR.Hush()
    local show = {}
    voices.show = show
    local function at(secs, fn)
        C_Timer.After(secs, function()
            if voices.show == show and audible(frame, sound) then fn() end
        end)
    end
    local sad, sadSex = personOf(loser)
    local glad, gladSex = personOf(winner)
    local cry = sad and sad[1 + sadSex] or MURLOC
    if sad and gold and math.random(2) == 1 then cry = sad[5 + sadSex] end
    if math.random(12) == 1 then cry = MURLOC end
    if gold and same(winner, me()) then
        playClip(COIN_BIG)
        at(0.16, function() playClip(COIN) end)
    end
    at(0.3, function() utter(cry, 3.2) end)
    at(1.5, function() utter(glad and glad[3 + gladSex] or GIGGLE) end)
end

local function fit(fs, text, size, width)
    if fs.drFitText == text and fs.drFitWidth == width then return end
    fs.drFitText, fs.drFitWidth = text, width
    if Addon.UIKit.TextWidth then
        while size > 10 and Addon.UIKit.TextWidth(text, size) > width do size = size - 1 end
    end
    Kit.SetFont(fs, size)
    fs:SetWidth(width)
end

local function crowdOf(s)
    local list = {}
    local set = s and DR.Crowd(s.id)
    if set then
        for _, n in pairs(set) do
            local lines, on = DR.Bets.Lines(s, n)
            list[#list + 1] = { name = n, lines = lines, badge = on and tint(s, on == 1 and s.a or s.b) }
        end
    end
    table.sort(list, function(a, b) return (Games.Key(a.name) or "") < (Games.Key(b.name) or "") end)
    return list
end

local function mainClick(self)
    local s = view.session
    if not s then return end
    if s.ended or s.done then DR.Rematch(s) return end
    if s.phase == "vs" then DR.Start() return end
    if s ~= game or s.spectating or not amIn(s) or not RandomRoll then return end
    if s.rolling and GetTime() - s.rolling < 3 then return end
    if s.phase == "rolloff" then
        if s.off[side(s, me()) or "?"] ~= nil then return end
        s.rolling = GetTime()
        RandomRoll(1, 100)
    elseif same(s.turn, me()) then
        s.rolling = GetTime()
        RandomRoll(1, s.max)
    else
        return
    end
    self:SetEnabled(false)
    C_Timer.After(3, function()
        if game == s and s.rolling and GetTime() - s.rolling >= 3 then s.rolling = nil end
        if view and view.session == s and DR.PaintView then DR.PaintView() end
    end)
end

local function canPost(s)
    return s and s.done and not s.ended and not s.spectating and amIn(s) and side(s, s.loser)
        and IsInGuild and IsInGuild()
end

local function postResult(self)
    local s = view.session
    if not canPost(s) or s.posted or not view:IsShown() then return end
    local winner = short(other(s, s.loser))
    local loser = short(s.loser)
    local gold = moneyOf(s.wager)
    local stake = gold and (commas(gold) .. "g") or s.wager
    local n = s.log and #s.log or 0
    local line = ("Deathroll: %s beat %s%s in %d %s. Started at %s."):format(winner, loser,
        stake and (" for " .. stake) or "", n, n == 1 and "roll" or "rolls", commas(s.start or 0))
    if #line > 255 or line:find("[|%c]") then
        line = ("Deathroll: %s beat %s in %d %s."):format(winner, loser, n, n == 1 and "roll" or "rolls")
    end
    if #line > 255 or line:find("[|%c]") or not FDJ.Say(line, "GUILD") then
        FDJ.Print("Deathroll: couldn't post to guild chat.")
        return
    end
    s.posted = true
    self:SetLabel("Shared")
    self:SetEnabled(false)
end

function DR.Trade(foe)
    local unit = foe and DR.UnitOf(foe)
    if not unit then FDJ.Print(("Deathroll: %s isn't in your group any more."):format(foe and short(foe) or "They")) return end
    if InCombatLockdown and InCombatLockdown() then FDJ.Print("Deathroll: you can trade once the fight is over.") return end
    local okNear, near = pcall(CheckInteractDistance, unit, 2)
    if okNear and near == false then FDJ.Print(("Deathroll: %s is too far away to trade."):format(short(foe))) return end
    if InitiateTrade then pcall(InitiateTrade, unit) end
end

local function dress(window)
    if window.head and not window.nativeChrome then
        local strip = window.head:CreateTexture(nil, "BACKGROUND", nil, 3)
        strip:SetAllPoints()
        strip:SetColorTexture(.055, .042, .050, 1)
        Kit.Line(window.head, "BOTTOM", GOLD, .55)
    end
end

local shells = {}
local function shell(f)
    shells[#shells + 1] = f
    f:HookScript("OnShow", function(self)
        for _, o in ipairs(shells) do
            if o ~= self and o:IsShown() then
                local a, _, b, x, y = o:GetPoint(1)
                if a then
                    self:ClearAllPoints()
                    self:SetPoint(a, UIParent, b, x, y)
                end
                o:Hide()
            end
        end
    end)
    local moved = f.OnMoved
    f.OnMoved = function(self)
        if moved then moved(self) end
        local spots = FojjiCoreDB.gameWindows
        local mine = spots and spots[self:GetName()]
        if not mine then return end
        for _, o in ipairs(shells) do
            if o ~= self then
                spots[o:GetName()] = { mine[1], mine[2], mine[3], mine[4] }
                o:ClearAllPoints()
                o:SetPoint(mine[1], UIParent, mine[2], mine[3], mine[4])
            end
        end
    end
end

local SOUND = { On = function() return DR.SoundsOn() end, Set = function(on)
    FojjiCoreDB.drSounds = on and true or false
    if not on then DR.Hush() end
end }
Stage.clack = function() if Stage.root.win then DR.Dice("die", Stage.root.win) end end

local ARROW = "|T" .. UI .. "icon-chevron-right:10:10:0:0:32:32:0:32:0:32:190:180:170|t"
local TAUNTS = { "laugh", "rude", "flex", "roar", "chicken", "kiss", "applaud", "bow", "cheer", "point", "beg", "cry" }

local function build()
    view = Kit.Window("FojjiCoreDeathroll", "Deathroll", Stage.W, Stage.H)
    view:SetFrameStrata("DIALOG")
    view:HookScript("OnShow", function(self) Stage.Mount(self) Stage.Cast(true) end)
    Games.Window(view, "deathroll")
    shell(view)
    dress(view)
    Games.HeaderTools(view, {
        help = {
            "Take turns rolling. Whoever rolls a 1 loses.",
            "If you roll 54, your opponent rolls 1–54.",
            "Spectators can bet with each other until the roll drops to 100 or lower. Trade the gold yourself.",
        },
        sound = SOUND,
        closeTip = function()
            local s = view.session
            if s and not s.done and not s.ended then
                return s.spectating and "Stop spectating." or "Your duel continues. Type /fc deathroll to return."
            end
        end,
    })
    view.endGame = {
        active = function()
            local s = view.session
            return s ~= nil and (s == game or s == invite or DR.Waiting(s)) and not s.done and not s.ended and amIn(s) and true or false
        end,
        finish = function() DR.End() end,
        ask = function()
            local log = view.session.log
            return log and #log > 0 and "End this game? Nobody wins." or nil
        end,
    }
    local ui = Stage.Surface(view)
    local hud = Stage.Hud(ui)
    view.hud = hud
    view.trail = Stage.Text(hud.frame, 449, 104, 17, C.white)

    local vs = CreateFrame("Frame", nil, hud.frame)
    vs:SetAllPoints()
    view.vs = vs
    vs.art = vs:CreateTexture(nil, "ARTWORK")
    vs.art:SetTexture(Games.Media .. "st-vs", nil, nil, "TRILINEAR")
    vs.art:SetSize(330, 165)
    vs.art:SetPoint("CENTER", vs, "TOPLEFT", 449, -112)
    vs.stake = Stage.Text(vs, 449, 224, 40, GOLD, "CENTER", 3)
    vs.start = Stage.Text(vs, 449, 260, 15, C.white)
    vs.names = {}
    vs.bets = {}
    for i, x in ipairs({ 189, 709 }) do
        vs.names[i] = Stage.Text(vs, x, 510, 26, C.white, "CENTER", 3)
        vs.bets[i] = Stage.Text(vs, x, 531, 13, GOLD)
    end

    local out = CreateFrame("Frame", nil, hud.frame)
    out:SetAllPoints()
    view.out = out
    out.why = Stage.Text(out, 449, 138, 17, C.white)
    out.title = Stage.Text(out, 449, 180, 48, GOLD, "CENTER", 3)
    out.gold = Stage.Text(out, 449, 232, 38, GOLD, "CENTER", 3)
    out.bet = Stage.Text(out, 449, 268, 17, GOLD)

    view.wait = Stage.Text(hud.frame, 449, 474, 18, C.white)
    view.go = Kit.Button(ui, "Roll", 270, 50, mainClick, "primary")
    Stage.Solid(view.go)
    Kit.SetFont(view.go.label, 21)
    view.go:SetPoint("CENTER", ui, "TOPLEFT", 449, -505)
    view.stopBtn = Kit.Button(ui, "End game", 140, 34, function()
        local s = view.session
        if s and s.spectating and not s.ended and not s.done then view:Hide()
        elseif s and (s.done or s.ended) then DR.Setup(true)
        else Games.EndGame(view) end
    end)
    view.stopBtn:SetPoint("BOTTOMLEFT", 22, 11)
    view.share = Kit.Button(ui, "Share to guild", 150, 34, postResult, nil, "fc:icon-export")
    view.share:RegisterForClicks("LeftButtonUp")
    view.share:SetPoint("BOTTOMRIGHT", -22, 11)
    view.tradeBtn = Kit.Button(ui, "Trade", 80, 34, function()
        local s = view.session
        DR.Trade(s and amIn(s) and other(s, me()))
    end)
    for _, b in ipairs({ view.stopBtn, view.share, view.tradeBtn }) do Kit.SetFont(b.label, 14) end
    view.crowd = Stage.Tiles(ui, 9, 9, 36, 5)
    view.crowd:SetPoint("CENTER", ui, "BOTTOMLEFT", 449, 28)
    view.eye = Kit.Glyph(view.crowd, "fc:icon-eye", 18, SOFT)
    view.eye:SetPoint("RIGHT", view.crowd, "LEFT", -12, 0)

    view:HookScript("OnShow", function() if view.session and DR.PaintView then DR.PaintView() end end)
    view:HookScript("OnHide", function()
        DR.Settle()
        DR.Hush()
        if view.session and view.session.spectating then DR.LeaveWatch() end
    end)
end

local function early(s)
    if s.done or s.ended then return false end
    return s.phase == "ask" or s.phase == "vs" or s.spectating and s.phase == "rolloff" and not (s.off.a or s.off.b or s.tie) or false
end
local function fighterOf(s, who) return same(who, s.a) and Stage.left or Stage.right end
local RED, HOT = { 1, .30, .20 }, { 1, .62, .22 }
local function heat(n) return n <= 5 and RED or n <= 20 and HOT or nil end

local MOODS = {
    ready = { "flex", "roar", "point", "wave", "shouting", "salute", "bow", "rude" },
    wait = { "talk", "laugh", "applaud", "shouting", "talk" },
    think = { "talk", "point", "shouting" },
    scared = { "beg", "cry", "kneel" },
    smug = { "laugh", "rude", "flex", "chicken", "laugh" },
}

local function paintCast(s, live)
    for i, who in ipairs({ s.a, s.b }) do
        local f = i == 1 and Stage.left or Stage.right
        local r, g, b = rgbOf(tint(s, who))
        f:Set(who, r, g, b)
        local sd = side(s, who)
        local active = live and (s.phase == "rolloff" and s.off[sd] == nil or s.phase == "play" and same(s.turn, who))
        if live then
            local soon = early(s)
            f:Light(soon or active)
            local low = s.phase == "play" and s.max <= 20
            f.idle = soon and MOODS.ready or active and (low and MOODS.scared or MOODS.think) or (low and MOODS.smug or MOODS.wait)
        else
            f:Light(s.done and not same(s.loser, who))
            f.idle = nil
        end
    end
end

local function stakeText(s)
    local gold = moneyOf(s.wager)
    return gold and commas(gold) .. "g" or s.wager or "For fun", gold
end

local function betsOn(s, i)
    local sum = DR.Bets.Total(s, i)
    return sum > 0 and "Side bets " .. commas(sum) .. "g" or ""
end
local function paintBars(s)
    local hud = view.hud
    local start = math.log(math.max(2, s.start or 1000))
    for i, who in ipairs({ s.a, s.b }) do
        local sd = side(s, who)
        local list = s.rolls[sd] or {}
        local last = list[#list]
        local value = last
        if s.phase == "rolloff" then value = s.off[sd] or not next(s.off) and s.tie
        elseif s.opening and #s.log == 0 then value = s.opening[sd] end
        if view.mask and same(who, view.mask) then value = nil end
        hud:Side(i, short(who), tint(s, who), value and commas(value) or "", last and math.log(last) / start or 1, betsOn(s, i))
        hud.bars[i].value:SetTone(last and not (s.phase == "rolloff") and heat(last) or C.white)
    end
end

local function paintTrail(s, line)
    line = line or view.trail
    local log = s.log or {}
    local n = #log
    if n == 0 then Stage.Fit(line, "", 17, 380) return end
    local from, wide = math.max(1, n - 5), 0
    for i = n, from, -1 do
        wide = wide + Addon.UIKit.TextWidth(commas(log[i][2]), 17) + 28
        if wide > 370 then from = i + 1 break end
    end
    local out = {}
    if from == 1 and log[1][3] and wide < 310 then out[1] = "|cffb9b2aa" .. commas(log[1][3]) .. "|r" end
    for i = from, n do
        local who = s.players and s.players[log[i][1]] or log[i][1] == "a" and s.a or s.b
        out[#out + 1] = "|cff" .. (log[i][2] == 1 and "ff5a40" or s.players and hexOf(who) or tint(s, who)) .. commas(log[i][2]) .. "|r"
    end
    Stage.Fit(line, table.concat(out, "  " .. ARROW .. "  "), 17, 380)
end

local function paintVersus(s)
    local vs = view.vs
    local text, gold = stakeText(s)
    Stage.Fit(vs.stake, text, gold and 40 or 22, 330, 13)
    vs.stake:SetTone(s.wager and GOLD or PALE)
    local board = DR.Bets.Shown(s)
    vs.start:SetText(FojjiCoreNS.Tr("Starts at %s"):format(commas(s.start or s.max)) .. (board and "  ·  Waiting for the first roll" or ""))
    for i, who in ipairs({ s.a, s.b }) do
        local x = board and 105 or 189
        if i == 2 then x = 898 - x end
        vs.names[i]:SetPoint("CENTER", vs, "TOPLEFT", x, -510)
        vs.bets[i]:SetPoint("CENTER", vs, "TOPLEFT", x, -531)
        Stage.Fit(vs.names[i], ink(s, who), 26, board and 184 or 236, 9)
        Stage.Fit(vs.bets[i], betsOn(s, i), 13, board and 184 or 200)
    end
    if view.vsFor ~= s.id then
        view.vsFor = s.id
        Games.Pop(vs.art, 1.5, .34)
        C_Timer.After(.12, function() if view.session == s and view:IsVisible() and vs:IsVisible() then Stage.Shake() end end)
        C_Timer.After(.7, function()
            if view.session ~= s or not view:IsVisible() then return end
            local seed = tonumber(s.id) or 0
            Stage.left:Act(MOODS.ready[seed % #MOODS.ready + 1])
            C_Timer.After(.9, function() if view.session == s and view:IsVisible() and not s.ended then Stage.right:Act(MOODS.ready[math.floor(seed / 7) % #MOODS.ready + 1]) end end)
        end)
    end
end

local function paintResult(s)
    local out = view.out
    local watching = s.spectating or not amIn(s)
    local text, gold = stakeText(s)
    local net, words = DR.Bets.Mine(s)
    Stage.Fit(out.bet, words or "", 17, 380)
    out.bet:SetTone(net and net < 0 and LOSS or GOLD)
    if not s.done then
        Stage.Fit(out.why, "", 17, 360)
        Stage.Fit(out.title, "No game", 48, 340, 20)
        out.title:SetTone(PALE)
        Stage.Fit(out.gold, s.note or "", 18, 420, 12)
        out.gold:SetTone(C.white)
        return
    end
    local lost = not watching and same(s.loser, me())
    local c = lost and LOSS or GOLD
    Stage.Fit(out.why, lost and "You rolled a 1" or FojjiCoreNS.Tr("%s rolled a 1"):format(ink(s, s.loser)), 17, 360)
    Stage.Fit(out.title, watching and FojjiCoreNS.Tr("%s wins"):format(short(other(s, s.loser))) or lost and "You lost" or "You win", 48, 340, 20)
    out.title:SetTone(c)
    Stage.Fit(out.gold, s.wager and text or "", gold and 38 or 18, 420, 12)
    out.gold:SetTone(c)
end

local function paintFoot(s, live)
    local player = amIn(s) and not s.spectating
    local over = s.done or s.ended
    local label, on, wait
    if over then
        if player then label, on = s.done and "Rematch" or "Ask again", true end
    elseif s.phase == "ask" then wait = FojjiCoreNS.Tr("Waiting for %s"):format(short(s.b))
    elseif s.phase == "vs" then
        if s == invite then label, on = "Start", true else wait = FojjiCoreNS.Tr("Waiting for %s to start"):format(short(s.a)) end
    elseif early(s) then wait = not DR.Bets.Shown(s) and "Waiting for the first roll" or nil
    else
        local opening = s.phase == "rolloff"
        local mine = player and (opening and s.off[side(s, me())] == nil or not opening and same(s.turn, me()))
        if mine then label, on = opening and "Roll 1–100" or "Roll 1–" .. commas(s.max), not s.rolling end
    end
    view.go:SetShown(label ~= nil)
    if label then
        view.go:SetLabel(label)
        view.go:SetWidth(270)
        view.go:SetEnabled(on)
    end
    Stage.Fit(view.wait, wait or "", 18, 400)
    view.stopBtn:SetLabel(over and "Back to menu" or not player and "Stop watching" or s.phase == "ask" and "Cancel" or s.phase == "vs" and "Leave" or "End game")
    view.stopBtn:SetWidth(140)
    local shareable = over and canPost(s)
    view.share:SetShown(shareable and true or false)
    view.share:SetEnabled(shareable and not s.posted or false)
    if shareable then view.share:SetLabel(s.posted and "Shared" or "Share to guild") end
    local trade = s.done and player and same(s.loser, me()) and moneyOf(s.wager) and DR.UnitOf(other(s, me()))
    view.tradeBtn:SetShown(trade and true or false)
    view.tradeBtn:ClearAllPoints()
    if shareable then view.tradeBtn:SetPoint("RIGHT", view.share, "LEFT", -8, 0) else view.tradeBtn:SetPoint("BOTTOMRIGHT", -22, 11) end
    local list = crowdOf(s)
    local soon = early(s)
    view.crowd:Fill(list, nil, not soon)
    view.crowd:SetShown(soon or #list > 0)
    view.eye:SetShown(soon or #list > 0)
end

local paintView
function paintView()
    local s = view and view.session
    if not s then return end
    if not s.ended and (view.throw or view.hold) then view.held = true return end
    view.throw, view.hold, view.held = nil, nil, nil
    if not Stage.Mounted(view) then return end
    local live = not (s.done or s.ended)
    local watching = s.spectating or not amIn(s)
    local title = watching and "Deathroll  ·  Spectating" or "Deathroll"
    if view.title:GetText() ~= title then view.title:SetText(title) end
    local soon = early(s)
    local hud = view.hud
    view.vs:SetShown(soon)
    view.out:SetShown(not live)
    hud:Bars(not soon)
    hud.halo:SetShown(not soon)
    paintCast(s, live)
    if soon then
        hud:Stake(nil)
        paintVersus(s)
    else
        local text, gold = stakeText(s)
        if gold or not s.wager then
            hud:Stake(text)
            hud.stake:SetTone(gold and GOLD or PALE)
        else
            hud:Stake("")
            hud.stake:SetWordWrap(true)
            hud.stake:SetWidth(122)
            local size = 14
            while size > 9 and math.ceil(Addon.UIKit.TextWidth(text, size) / 104) * (size + 3) > 50 do size = size - 1 end
            Kit.SetFont(hud.stake, size)
            hud.stake.stText = nil
            hud.stake:SetText(text)
            hud.stake:SetTone(GOLD)
        end
        paintBars(s)
    end
    paintTrail(soon and {} or s)
    if live and not soon then
        local opening = s.phase == "rolloff"
        local nextUp = not opening and s.turn or s.off.a and s.b or s.off.b and s.a
        local mine = not watching and (not nextUp or same(nextUp, me()))
        hud:Line(opening and (s.tie and not next(s.off) and FojjiCoreNS.Tr("Tied at %d. Roll again"):format(s.tie) or "Highest starts") or mine and "Your turn" or FojjiCoreNS.Tr("%s's turn"):format(short(s.turn)), mine and GOLD or C.white)
        hud:Number(not opening and commas(s.max) or nil, not opening and heat(s.max) or nil)
        hud:Note(not opening and "Chance of a 1   |cff" .. (s.max <= 5 and "ff6a50" or s.max <= 20 and "ffa040" or "ffcf64") .. DR.RiskText(s.max) .. "|r" or "")
    else
        hud:Line("")
        hud:Number(nil)
        hud:Note("")
    end
    if not live then paintResult(s) end
    hud:Odds(live and s.phase == "play" and s.max)
    Stage.Danger(live and s.phase == "play" and (s.max <= 5 and .62 or s.max <= 20 and .40 or s.max <= 50 and .18 or 0) or 0)
    if not s.paid then Stage.Pot(moneyOf(s.wager)) end
    paintFoot(s, live)
    DR.Bets.Paint(s)
    if not live then DR.Bets.Tell(s) end
end
DR.PaintView = function() paintView() end

Stage.pokes = Stage.pokes or {}
function DR.Taunt(f)
    local s = view and view.session
    if not (view and view:IsVisible()) then
        if f.who and not (f.poked and GetTime() - f.poked < 1.6) then
            f.poked = GetTime()
            f:Act(TAUNTS[math.random(#TAUNTS)])
        end
        return
    end
    if not (s and Stage.Mounted(view)) or s.spectating or s.done or s.ended or view.throw then return end
    if not amIn(s) or not same(f.who, me()) then return end
    if view.poked and GetTime() - view.poked < 1.6 then return end
    view.poked = GetTime()
    local kind = TAUNTS[math.random(#TAUNTS)]
    if kind == view.lastTaunt then kind = TAUNTS[math.random(#TAUNTS)] end
    view.lastTaunt = kind
    f:Act(kind)
    if s.phase ~= "ask" then send("M", s.id .. "~" .. kind, "WHISPER", other(s, me())) end
end
Stage.poke = function(f) DR.Taunt(f) end

function DR.Settled(s, loser)
    DR.Verdict(view, other(s, loser), loser, moneyOf(s.wager) ~= nil)
end

local function feel(s, who, roll, hi)
    local f, o = fighterOf(s, who), fighterOf(s, other(s, who))
    local mine, theirs
    if roll <= 5 then mine, theirs = math.random(2) == 1 and "laugh" or "point", math.random(2) == 1 and "beg" or "cry"
    elseif roll <= 20 and hi > 20 then mine, theirs = "applaud", "beg"
    elseif roll < hi * .12 then mine, theirs = "laugh", "cry"
    elseif roll > hi * .93 then mine, theirs = "rude", "cheer"
    elseif math.random(3) == 1 then theirs = "talk" end
    if mine then f:Act(mine) end
    if theirs then C_Timer.After(.35, function() if view.session == s and view:IsVisible() and not s.done and not view.throw then o:Act(theirs) end end) end
end

local function over(s)
    if not (view and view.session == s and view:IsVisible()) then return end
    view.hold = nil
    paintView()
    if not s.done or s.ended then return end
    Games.Pop(view.out.title, 1.3, .3)
    local win = fighterOf(s, other(s, s.loser))
    if moneyOf(s.wager) and not s.paid then
        s.paid = true
        Stage.Coins(win.dir)
    end
    for i = 0, 2 do C_Timer.After(i * .28, function() if view.session == s and view:IsVisible() and s.done then Stage.Burst(450 - win.dir * 262 + math.random(-60, 60), 190 + math.random(-30, 40), 12, 1, .82, .25, 170) end end) end
    C_Timer.After(1.3, function() if view.session == s and view:IsVisible() and s.done then win:Act("dance") end end)
end

local function land(s, who, roll, hi, opening)
    if not (view and view.session == s) then return end
    view.throw = nil
    local i = same(who, s.a) and 1 or 2
    local bar, hud = view.hud.bars[i], view.hud
    if opening then
        paintView()
        if s.opening then
            local best = same(s.first, s.a) and 1 or 2
            Games.Glint(hud.bars[best].value, "gold", 72)
            Games.Pop(hud.bars[best].value, 1.5, .24)
        elseif s.tie and not next(s.off) then
            Games.Glint(hud.line, "ivory", 96)
            Games.Pop(hud.line, 1.16, .2)
        else Games.Pop(bar.value, 1.5, .24) end
        return
    end
    if roll == 1 and s.done then
        view.hold = true
        paintBars(s)
        paintTrail(s)
        hud:Line("")
        hud:Note("")
        hud:Number("1", RED, 96)
        Games.Pop(hud.box, 1.7, .32)
        Stage.Flash(1, .12, .05)
        Stage.Shake()
        Stage.Danger(.62)
        Stage.Burst(449, 196, 34, 1, .28, .10, 260)
        Stage.Burst(449, 196, 12, 1, .95, .8, 300)
        fighterOf(s, s.loser):Act("die")
        fighterOf(s, other(s, s.loser)):Celebrate()
        DR.Settled(s, who)
        C_Timer.After(1.25, function() over(s) end)
        return
    end
    paintView()
    Games.Pop(hud.box, roll <= 20 and 1.42 or 1.24, .24)
    Games.Glint(hud.number, roll <= 5 and "fire" or "ivory", 92)
    if roll <= 5 then
        if hi > 5 then Stage.Flash(1, .22, .06) Stage.Shake() end
        Stage.Burst(449, 196, hi > 5 and 16 or 7, 1, .4, .1, 170)
    elseif roll <= 20 then Stage.Burst(449, 196, 9, 1, .62, .2, 120) end
    if not (s.done or s.ended) then feel(s, who, roll, hi) end
end

function DR.OnRoll(s, who, roll, hi, opening)
    if not (view and view.session == s and view:IsVisible() and Stage.Mounted(view)) then return end
    if not Games.Motion() then
        DR.Dice("die", view)
        Stage.Throw(1, not opening and roll == 1)
        if not opening and roll == 1 then
            DR.Settled(s, who)
            C_Timer.After(0, function() if view.session == s and s.done then fighterOf(s, s.loser):Act("die") end end)
        end
        return
    end
    Stage.Clear()
    view.hud.fall, view.throw, view.hold = nil, nil, nil
    if view.vs:IsShown() then
        view.mask = who
        paintView()
        view.mask = nil
    end
    view.throw = true
    view.go:Hide()
    local f = fighterOf(s, who)
    f:Roll()
    DR.Dice("roll", view)
    view.hud:Line(FojjiCoreNS.Tr("%s rolls"):format(ink(s, who)))
    view.hud:Note("")
    if not opening then
        view.hud:Tone(C.white)
        view.hud:Fall(hi, roll)
    end
    Stage.Throw(f.dir, not opening and roll == 1, function() land(s, who, roll, hi, opening) end)
end

function DR.Settle()
    if not view then return end
    view.throw, view.hold, view.held = nil, nil, nil
    view.hud.fall = nil
    Stage.Clear()
end

local WARCRY = { "roar", "flex", "shouting" }
function DR.Fight(frame)
    if not (frame and frame:IsVisible() and Stage.Mounted(frame)) then return end
    Stage.Fight()
    if audible(frame) then playClip(Games.Media .. "dr-fight.ogg") end
    local n = math.random(3)
    Stage.left:Act(WARCRY[n])
    Stage.right:Act(WARCRY[n % 3 + 1])
end

local function open(s)
    if not view then build() end
    DR.Settle()
    local other_ = view.session ~= s
    view.session = s
    view.gameKey = not s.spectating and "deathroll" or nil
    if view:IsShown() then Stage.Mount(view) else view:Show() end
    if other_ then
        if view.out:IsShown() then DR.Hush() end
        view.hud:Fresh()
        Stage.left:Stand()
        Stage.right:Stand()
    end
    paintView()
end

local function unitPlayer(u)
    local n
    if Addon.ForeverClient and Addon.FullName then n = Addon.FullName(u) end
    if FDJ.Secret(n) then return end
    if not n then n = Games.UnitFullName(u) end
    if not FDJ.Secret(n) and type(n) == "string" and n ~= "" then return n end
end

local function unitOf(name)
    if not name or name == "" then return end
    local raid = IsInRaid()
    local prefix = raid and "raid" or "party"
    for i = 1, raid and GetNumGroupMembers() or GetNumSubgroupMembers() do
        local u = prefix .. i
        if UnitExists(u) and not UnitIsUnit(u, "player") and same(unitPlayer(u), name) then return u end
    end
end
DR.UnitOf = unitOf
local function grouped(name) return unitOf(name) ~= nil end
DR.Grouped = grouped

local listener = CreateFrame("Frame")
local watch, watchToast
local WATCH_TIME = 20
local function syncListener()
    local s = game or watch
    if s and not s.stream then listener:RegisterEvent("CHAT_MSG_SYSTEM")
    else listener:UnregisterEvent("CHAT_MSG_SYSTEM") end
    if s and not s.remote then listener:RegisterEvent("GROUP_ROSTER_UPDATE")
    else listener:UnregisterEvent("GROUP_ROSTER_UPDATE") end
    if watch and watchToast then listener:RegisterEvent("PLAYER_REGEN_DISABLED")
    else listener:UnregisterEvent("PLAYER_REGEN_DISABLED") end
end

local function hideNotice()
    local toast = watchToast
    watchToast = nil
    if toast then toast.Dismiss() end
end

local function clearWatch()
    watch = nil
    hideNotice()
    syncListener()
end
DR.DismissOffers = clearWatch

function DR.SpectateOn()
    return not (FojjiCoreDB and FojjiCoreDB.drSpectate == false)
end

function DR.SetSpectate(on)
    FojjiCoreDB.drSpectate = on and true or false
    if not on and watch then clearWatch() end
end

local function watchName(a, b)
    local x, y = Games.Key(a), Games.Key(b)
    if not x or not y then return false end
    if x == y then return true end
    if FDJ.CrossRealm or (x:find(" ") and y:find(" ")) then return false end
    return x:gsub("%s", "") == y:gsub("%s", "")
end

local function watchSide(s, name)
    if watchName(name, s.a) then return s.a end
    if watchName(name, s.b) then return s.b end
end

local function inGuild()
    return IsInGuild and IsInGuild()
end
local function guildTable(players)
    if not inGuild() then return false end
    for _, name in ipairs(players) do
        if not watchName(name, me()) and not FDJ.Comm.GuildMember(Games.Key(name)) then return false end
    end
    return true
end
local function watchGroup(s)
    if IsInRaid() then return false end
    if s.channel == "GUILD" then return inGuild() end
    if FDJ.GroupChannel() ~= s.channel then return false end
    local required = s.rounds and s.audience and { s.host } or s.players
    for _, name in ipairs(required) do
        local u = unitOf(name)
        if not u or (UnitIsConnected and not UnitIsConnected(u)) then return false end
    end
    return true
end

local crowds, feeds, crowdExpiry = {}, {}, {}
local function touchFeed(host, id)
    local f = feeds[Games.Key(host) or ""]
    if not f or f.id ~= id then return end
    f.at = GetTime()
    if crowds[id] then crowdExpiry[id] = f.at + 1800 end
end
function DR.Crowd(id) return id and crowds[id] end
function DR.FeedOf(host)
    local f = feeds[Games.Key(host) or ""]
    return f and GetTime() - f.at < 900 and f.id or nil
end
local function repaintCrowd(id)
    if view and view.session and view.session.id == id and view:IsVisible() then DR.PaintView() end
    if DR.CrowdChanged then DR.CrowdChanged(id) end
end
local function sit(id, name, on)
    local k = Games.Key(name)
    if not k then return end
    local set = crowds[id]
    if not set then
        if not on then return end
        set = {}
        crowds[id] = set
        local function expire()
            local left = (crowdExpiry[id] or 0) - GetTime()
            if left > 0 then C_Timer.After(left, expire)
            else crowds[id], crowdExpiry[id] = nil, nil end
        end
        C_Timer.After(1800, expire)
    end
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    if on and not set[k] and n >= 40 then return end
    set[k] = on and name or nil
    repaintCrowd(id)
end
local function attend(s, on)
    if not (s and s.spectating and s.channel) then return end
    if on then sit(s.id, me(), true) end
    FDJ.Comm.Send("DR", "J~" .. s.id .. "~" .. (on and 1 or 0), s.channel, nil, true)
end

local function broadcast(s, payload)
    if s.toGuild and inGuild() then FDJ.Comm.Send("DR", payload, "GUILD", nil, true) end
    if s.watchChannel and s.watchChannel == FDJ.GroupChannel() then
        FDJ.Comm.Send("DR", payload, s.watchChannel, nil, true)
    end
end

local function announce(s, players, payload)
    if FDJ.ChatLocked() then return end
    s.toGuild = guildTable(players)
    local channel = FDJ.GroupChannel()
    if channel and not IsInRaid() and GetNumGroupMembers() > #players then
        local near = true
        for _, name in ipairs(players) do
            if not watchName(name, me()) and not grouped(name) then near = false break end
        end
        if near then s.watchChannel = channel end
    end
    if s.toGuild or s.watchChannel then broadcast(s, payload) end
end

local function relay(s, seat, roll, hi, final)
    if not (s.toGuild or (s.tableGame and s.watchChannel)) then return end
    s.serial = (s.serial or 0) + 1
    local packet = ("V~%s~%d~%d~%d~%d"):format(s.id, s.serial, seat, roll, hi or 0)
    local copies = final and crowds[s.id] and next(crowds[s.id]) and FDJ.Comm.Room(#packet) >= 2 and 2 or 1
    for _ = 1, copies do
        if s.tableGame then broadcast(s, packet)
        elseif inGuild() then FDJ.Comm.Send("DR", packet, "GUILD", nil, true) end
    end
end

local tableFeed
local function seats(id)
    local s = tableFeed and tableFeed.id == id and tableFeed or game and game.id == id and game or invite and invite.id == id and invite
    if not s or s.spectating or s.seating then return end
    if s ~= tableFeed and not same(s.a, me()) then return end
    s.seating = true
    C_Timer.After(.6, function()
        s.seating = nil
        local list, size = {}, 0
        for _, n in pairs(crowds[id] or {}) do
            n = Games.Wire(n)
            if n and size + #n < 190 then list[#list + 1], size = n, size + #n + 1 end
        end
        if #list > 0 then broadcast(s, "K~" .. id .. "~" .. table.concat(list, ",")) end
    end)
end
local function crowdPacket(op, rest, who, channel)
    if channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" and channel ~= "GUILD" then return end
    local id, body = rest:match("^(%d%d%d%d%d%d)~(.+)$")
    if not id or same(who, me()) then return end
    local mine = game and game.id == id and game or invite and invite.id == id and invite or tableFeed and tableFeed.id == id and tableFeed
    local guest = accepted[id]
    local fed = false
    for _, f in pairs(feeds) do if f.id == id then fed = true end end
    if not (mine or guest or fed) then return end
    if op == "J" then
        if body ~= "1" and body ~= "0" then return end
        sit(id, who, body == "1")
        if body == "1" then
            seats(id)
            DR.Bets.Seat(id)
        else DR.Bets.Left(id, who) end
        return
    end
    local host = mine and (mine.host or mine.a) or guest and guest.from
    if #body > 230 or body:find("[|%c]") or host and not same(host, who) then return end
    for n in body:gmatch("[^,]+") do if #n <= 64 then sit(id, n, true) end end
end
function DR.TableStart(players, mode, limit, stake, rounds)
    if tableFeed then DR.TableEnd() end
    local s = { tableGame = true, id = tostring(math.random(100000, 999999)) }
    local names = {}
    for i, n in ipairs(players) do names[i] = Games.Wire(n) end
    local code = mode == "group" and "G" or "H"
    if rounds and rounds ~= 1 then
        s.rounds, s.width, s.serial = rounds, #names, 0
        code = code .. rounds
    end
    tableFeed = s
    feeds[Games.Key(me()) or ""] = { id = s.id, at = GetTime() }
    local packet = ("T~%s~%s~%d~%s~%s"):format(s.id, code, limit, stake > 0 and stake .. "g" or "", table.concat(names, ","))
    announce(s, names, packet)
end
local function sessionCast(s, packet, final)
    local reach = (s.watchChannel and 1 or 0) + (s.toGuild and 1 or 0)
    local retry = final and crowds[s.id] and next(crowds[s.id]) and FDJ.Comm.Room(#packet) >= reach * 2
    broadcast(s, packet)
    if retry then broadcast(s, packet) end
end
function DR.TableRoll(seat, roll, final)
    local s = tableFeed
    if not s or not (s.toGuild or s.watchChannel) then return end
    if not s.rounds then return relay(s, seat, roll, nil, final) end
    touchFeed(me(), s.id)
    s.serial = s.serial + 1
    local step = seat .. "~" .. roll
    local packet = ("V~%s~%d~%s~0"):format(s.id, s.serial, step)
    if s.previous then packet = packet .. "." .. s.previous end
    s.previous = step
    sessionCast(s, packet, final)
end
function DR.TableNext(mask)
    local s = tableFeed
    if s and s.rounds and type(mask) == "string" and #mask == s.width and mask:match("^1[01]*1[01]*$") then
        DR.TableRoll(0, mask)
    end
end
function DR.TableEnd()
    if tableFeed then
        sessionCast(tableFeed, "Z~" .. tableFeed.id, tableFeed.rounds)
        tableFeed = nil
    end
end

local function stop()
    local s = game
    if s and not s.done and not s.spectating then broadcast(s, "Z~" .. s.id) end
    DR.Bets.Over(s)
    game = nil
    syncListener()
    Games.Notify("deathroll")
end

function DR.LeaveWatch()
    if game and game.spectating then attend(game, false) stop() end
end

local function watchEnd(s, note)
    if s == watch then clearWatch() return end
    if s ~= game or not s.spectating then return end
    s.ended, s.note = true, note
    stop()
    if s.audience then DR.CloseAudience(s.audience, note)
    elseif view and view.session == s then paintView() end
end

local function newRolls(s)
    s.t = GetTime()
    s.rolls = { a = {}, b = {} }
    s.log, s.his, s.off = {}, {}, {}
    s.phase = s.turn == "*" and "rolloff" or "play"
end

local function watchIdle(s)
    local function idle()
        if game ~= s or s.done then return end
        if GetTime() - s.t >= IDLE_TIME then
            stop()
            if s.audience then DR.CloseAudience(s.audience, "Game timed out.")
            elseif view and view.session == s then view:Hide() end
        else
            C_Timer.After(30, idle)
        end
    end
    C_Timer.After(30, idle)
end

local function unavailable()
    return game or invite or next(accepted) or (DR.GroupBusy and DR.GroupBusy())
        or not DR.SpectateOn() or IsInRaid() or Games.OtherGameBusy("deathroll")
end

local function spectate(s)
    if not s or watch ~= s then return end
    if unavailable() or GetTime() >= s.expires or not watchGroup(s) then clearWatch() return end
    if Games.Fighting() then return end
    game = s
    clearWatch()
    attend(s, true)
    if s.audience then s.audience.id = s.id DR.ShowAudience(s.audience) else open(s) end
    watchIdle(s)
    Games.Notify("deathroll")
end

local function combatNotice()
    if not watch then return end
    hideNotice()
    syncListener()
    if IsInRaid() or Games.OtherGameBusy("deathroll") then clearWatch() end
end

local nextHint = 0
local function showWatch(s)
    local title
    if s.audience then
        title = ("%s   ·   %s   ·   %d players"):format(s.mode == "group" and "Group Deathroll" or "High Low", s.host, #s.players)
    else
        title = ("Deathroll   ·   %s vs %s"):format(s.a, s.b)
    end
    if s.wager then
        if s.mode == "hilo" then title = title .. "   ·   Up to " .. (s.start - 1) .. "g"
        else title = title .. "   ·   " .. s.wager end
    end
    if Games.Fighting() or GetTime() >= nextHint then
        FDJ.Print(title .. ".  " .. FojjiCoreNS.Tr("%s to spectate."):format("|cffffd100/fc deathroll watch|r") .. "  " .. FojjiCoreNS.Tr("%s to disable notifications."):format("|cffffd100/fc deathroll off|r"))
        nextHint = GetTime() + 300
    end
    if Games.Fighting() then return end
    local toast = Games.SpectatorNotice(title, {
        { "Mute invites", function() if watch == s then DR.Command("off") end end },
        { "Dismiss", function() if watch == s then clearWatch() end end },
        { "Spectate", function() spectate(s) end },
    }, WATCH_TIME, {
        title = s.channel == "GUILD" and "LIVE IN YOUR GUILD" or "LIVE IN YOUR PARTY",
        icon = Games.Media .. (s.mode == "hilo" and "icon-hilo" or "icon-deathroll"),
    })
    watchToast = toast
    if toast and toast.HookScript and not toast.drHideHook then
        toast.drHideHook = true
        toast:HookScript("OnHide", function()
            local offered = watch
            C_Timer.After(0, function()
                if offered and watch == offered and watchToast == toast then clearWatch() end
            end)
        end)
    end
    syncListener()
end

local lastWatch = {}
local function offerWatch(op, rest, who, channel)
    if watch or game or not DR.SpectateOn() or IsInRaid() or #rest > 730 or rest:find("[|%c]") then return end
    local s = { channel = channel, host = who, spectating = true, stream = channel == "GUILD" or op == "T" }
    local limit, wager
    if op == "W" then
        if #rest > 230 then return end
        s.id, s.a, s.b, limit, s.turn, wager = rest:match("^(%d+)~([^~]+)~([^~]+)~(%d+)~([^~]+)~([^~]*)$")
        if not s.id or not watchName(who, s.a) or (s.turn ~= "*" and s.turn ~= s.a and s.turn ~= s.b) then return end
        s.players = { s.a, s.b }
    else
        local mode, rounds, roster
        s.id, mode, rounds, limit, wager, roster = rest:match("^(%d+)~([GH])(%d*)~(%d+)~([^~]*)~([^~]+)$")
        if not s.id or not DR.NewAudience or roster:find(",,", 1, true) or roster:match("^,") or roster:match(",$") then return end
        if rounds ~= "" then
            if #rounds > 3 or rounds == "1" or rounds:match("^0%d") or not DR.NextAudience then return end
            s.rounds = tonumber(rounds)
        end
        s.mode, s.players = mode == "G" and "group" or "hilo", {}
        for name in roster:gmatch("[^,]+") do s.players[#s.players+1] = name end
        if #s.players < 2 or #s.players > 10 then return end
        if wager ~= "" and (not wager:match("^%d+g$") or not moneyOf(wager) or moneyOf(wager) < 1 or moneyOf(wager) > 1000000) then return end
    end
    limit = tonumber(limit)
    if #s.id ~= 6 or limit < 2 or limit > 1000000 or #wager > 40 then return end
    local names, host = {}
    for _, name in ipairs(s.players) do
        local k = Games.Key(name)
        if not k or #name > 64 or name:find(",") or watchName(name, me()) then return end
        if watchName(who, name) then host = name end
        if not FDJ.CrossRealm then k = k:gsub("%s", "") end
        if names[k] then return end
        names[k] = true
    end
    if not host or s.rounds and host ~= s.players[1] or not watchGroup(s) then return end
    if channel == "GUILD" and not Games.Fighting() and GetNumGuildMembers and (GetNumGuildMembers() or 0) > 0 and not guildTable(s.players) then return end
    s.host = host
    local now, k = GetTime(), key(host)
    local last = lastWatch[k]
    if last and (now - last.at < 5 or (last.id == s.id and now - last.at < 60)) then return end
    if unavailable() then return end
    for name, entry in pairs(lastWatch) do if now - entry.at > 60 then lastWatch[name] = nil end end
    lastWatch[k] = { at = now, id = s.id }
    s.start, s.max, s.t, s.serial = limit, limit, now, 0
    s.wager = wager ~= "" and wager or nil
    if s.mode then
        s.audience = DR.NewAudience(s.players, s.mode, limit, s.wager and moneyOf(s.wager) or 0, s.rounds or 1)
        if not s.audience then return end
    else newRolls(s) end
    local ttl = Games.Fighting() and 90 or WATCH_TIME
    s.expires = now + ttl
    watch = s
    syncListener()
    C_Timer.After(ttl, function() if watch == s then clearWatch() end end)
    showWatch(s)
end

function DR.Command(arg)
    if arg == "on" or arg == "off" then
        DR.SetSpectate(arg == "on")
        FDJ.Print(arg == "on" and "Deathroll spectator notifications on." or "Deathroll spectator notifications off. Type /fc deathroll on to enable them.")
    elseif arg == "watch" then
        if Games.Fighting() then FDJ.Print("You can spectate after combat.")
        elseif watch then spectate(watch)
        elseif game and game.spectating then DR.Setup()
        else FDJ.Print("No Deathroll to spectate.") end
    else return false end
    return true
end

table.insert(Games.onRewatch, function()
    if watch and Games.OtherGameBusy("deathroll") then clearWatch() end
end)
table.insert(Games.onNotify, function(id)
    if watch and id ~= "deathroll" and Games.OtherGameBusy("deathroll") then clearWatch() end
end)
FDJ:On("PLAYER_GUILD_UPDATE", function()
    local s = game or watch
    if s and s.spectating and s.channel == "GUILD" and not inGuild() then watchEnd(s, "You left the guild.") end
end)

function DR.RecordGold(winner, loser, c)
    if not c or c <= 0 or c > 1000000 or (not same(winner, me()) and not same(loser, me())) then return end
    local m = myStats()
    if same(loser, me()) then m.lost, m.l = m.lost + c, m.l + 1 else m.won, m.w = m.won + c, m.w + 1 end
    share(true)
    if refreshBoard then refreshBoard() end
end

local function finish(s, loser)
    s.done, s.loser = true, loser
    if s == watch then clearWatch() return end
    if s.spectating then
        if view and view.session == s then paintView() end
        stop()
        return
    end
    local winner = other(s, loser)
    DR.RecordGold(winner, loser, moneyOf(s.wager))

    if same(s.a, me()) or s.remote then
        local line = ("Deathroll: %s wins%s!"):format(short(winner), s.wager and (" " .. s.wager) or "")
        if s.remote then FDJ.Print(line) else say(line) end
    end
    if view and view.session == s then
        paintView()
    end
    stop()
end

local groupGone
local function onRoll(s, who, roll, lo, hi)
    if not roll or not hi or lo ~= 1 or roll < 1 or roll > hi or s.done or s.ended then return end
    if s.spectating then
        who = watchSide(s, who)
        if not who then return end
    end
    if s.phase == "rolloff" then
        if lo ~= 1 or hi ~= 100 or not (same(who, s.a) or same(who, s.b)) or s.off[side(s, who) or "?"] ~= nil then return end
        relay(s, same(who, s.a) and 1 or 2, roll, hi)
        s.startMsg = nil
        s.off[side(s, who) or "?"] = roll
        if s ~= watch and DR.OnRoll then DR.OnRoll(s, who, roll, 100, true) end
        s.t = GetTime()
        if same(who, me()) then s.rolling = nil end
        local ra, rb = s.off.a, s.off.b
        if ra and rb then
            if ra == rb then
                s.off, s.tie = {}, ra
            else
                s.tie = nil
                s.turn = ra > rb and s.a or s.b
                s.first, s.opening = s.turn, { a = ra, b = rb }
                s.phase = "play"
            end
        end
        DR.Bets.Rolled(s)
        if view and view.session == s then paintView() end
        if s ~= watch then Games.Notify("deathroll") end
        return
    end
    if not same(who, s.turn) or lo ~= 1 or hi ~= s.max then return end
    local sd = side(s, who) or "?"
    local list = s.rolls[sd]
    if not list then return end
    relay(s, sd == "a" and 1 or 2, roll, hi, roll == 1)
    s.startMsg = nil
    list[#list + 1] = roll
    s.log[#s.log + 1] = { sd, roll, hi }
    s.his[sd] = hi
    if same(who, me()) then s.rolling = nil end
    if s ~= watch and DR.OnRoll then DR.OnRoll(s, who, roll, hi) end
    s.max, s.t = roll, GetTime()
    if roll == 1 then return finish(s, who) end
    s.turn = other(s, who)
    DR.Bets.Rolled(s)
    if view and view.session == s then paintView() end
    if s ~= watch then Games.Notify("deathroll") end
end

local function receiveRoll(s, rest)
    if s.rounds and #rest <= 61 then
        local head, seq, step, previous = rest:match("^(%d+)~(%d+)~(%d+~%d+~0)%.(%d+~%d+)$")
        if head == s.id then
            rest = head .. "~" .. seq .. "~" .. step
            local n = tonumber(seq)
            if n > s.serial + 1 and n <= s.serial + 8 then
                receiveRoll(s, ("%s~%d~%s~0"):format(head, n - 1, previous))
                if s.done then return end
            end
        end
    end
    if not s.stream or #rest > 46 then return end
    local id, seq, seat, roll, hi = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)~(%d+)$")
    if id ~= s.id then return end
    local mask = s.rounds and seat == "0" and roll
    seq, seat, roll, hi = tonumber(seq), tonumber(seat), tonumber(roll), tonumber(hi)
    if not seq or seq <= s.serial or seq > s.serial + 8 then return end
    if mask then
        if #mask ~= #s.players or hi ~= 0 or not mask:match("^1[01]*1[01]*$") then return end
    else
        if seat < 1 or seat > #s.players then return end
        if s.audience then
            if hi ~= 0 or roll > s.start then return end
        elseif hi < 2 or hi > 1000000 or roll < 1 or roll > hi then return end
    end
    if seq > s.serial + 1 then
        s.buffer = s.buffer or {}
        s.buffer[seq] = rest
        return
    end
    if s.audience then
        local match = s.audience
        if mask then
            if not match.done or match.cancelled then return end
            match = DR.NextAudience(match, mask)
            if not match then return end
            match.id, s.audience = s.id, match
        elseif not DR.AudienceRoll(match, seat, roll) then return end
        s.t, s.done = GetTime(), match.done
        if s.rounds then s.done = match.cancelled or match.done and s.rounds > 0 and match.round >= s.rounds end
        if game == s then
            DR.ShowAudience(match)
            if s.done then stop() end
        elseif s.done then clearWatch() end
    else
        local who = s.players[seat]
        if s.phase == "rolloff" then
            if hi ~= 100 or s.off[side(s, who)] then return end
        elseif hi ~= s.max or not watchName(who, s.turn) then return end
        onRoll(s, who, roll, 1, hi)
    end
    s.serial = seq
    if not s.done and s.buffer and s.buffer[seq+1] then
        local nextRoll = s.buffer[seq+1]
        s.buffer[seq+1] = nil
        receiveRoll(s, nextRoll)
    end
end

local function spectatorPacket(op, rest, who, channel)
    if channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" and channel ~= "GUILD" then return end
    if op == "T" then
        local id = rest:match("^(%d%d%d%d%d%d)~")
        if id then feeds[Games.Key(who) or ""] = { id = id, at = GetTime() } end
    elseif op == "V" and #rest <= 61 then
        local id = rest:match("^(%d%d%d%d%d%d)~%d+~%d+~%d+~0%.%d+~%d+$")
        if id then touchFeed(who, id) end
    end
    if op == "W" or op == "T" then
        offerWatch(op, rest, who, channel)
        return
    end
    local s = game or watch
    if not s or not s.spectating or s.channel ~= channel or not watchName(who, s.host) then return end
    if op == "V" then receiveRoll(s, rest)
    elseif op == "Z" and rest == s.id and not s.closing then
        if s.audience and game == s then
            s.closing = true
            C_Timer.After(1.5, function()
                if game == s and not s.done then watchEnd(s, "The players ended the match.") end
            end)
        else watchEnd(s, "The players ended the match.") end
    end
end

listener:SetScript("OnEvent", function(_, event, text)
    if event == "PLAYER_REGEN_DISABLED" then combatNotice() return end
    if event == "GROUP_ROSTER_UPDATE" then
        if groupGone then groupGone() end
        return
    end
    local s = game or watch
    if not s or s.stream or s.done or type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    local who, roll, lo, hi = parseRoll(text)
    if DR.debug then FDJ.Print("deathroll saw: " .. text .. " -> " .. tostring(who) .. " " .. tostring(roll) .. " (" .. tostring(lo) .. "-" .. tostring(hi) .. "), waiting for " .. tostring(s.turn) .. " 1-" .. s.max) end
    if not who then return end
    if s.remote then
        if not same(who, me()) then return end
        if amIn(s) then send("R", ("%s~%d~%d~%d"):format(s.id, roll, lo, hi), "WHISPER", other(s, me())) end
    end
    onRoll(s, who, roll, lo, hi)
end)

local function begin(s)
    if watch then clearWatch() end
    game = s
    newRolls(s)
    s.remote = amIn(s) and not grouped(other(s, me())) or false
    syncListener()
    if amIn(s) then
        open(s)
        DR.Fight(view)
    end
    watchIdle(s)
    Games.Notify("deathroll")
end

function send(kind, payload, channel, target)
    FDJ.Comm.Send("DR", kind .. "~" .. payload, channel, target)
end

local function quit(why)
    local s = game
    if not s or s.done then return end
    if s.spectating then
        stop()
        if s.audience then DR.CloseAudience(s.audience, "Stopped spectating.")
        elseif view and view.session == s then view:Hide() end
        return
    end
    if amIn(s) then send("E", s.id, "WHISPER", other(s, me())) end
    stop()
    s.ended = true
    s.note = "You started another game."
    if why then FDJ.Print(why) end
    if view and view.session == s then paintView() end
end
DR.Quit = quit

function groupGone()
    local s = game or watch
    if s and s.spectating then
        if not watchGroup(s) then watchEnd(s, "Spectating ended.") end
        return
    end
    if not s or s.done or not amIn(s) or s.remote then return end
    local foe = other(s, me())
    local u = unitOf(foe)
    if not u or (UnitIsConnected and not UnitIsConnected(u)) then
        stop()
        s.ended = true
        s.note = FojjiCoreNS.Tr("%s left the group."):format(short(foe))
        FDJ.Print(("Deathroll: %s left the group. Game over."):format(short(foe)))
        if view and view.session == s then paintView() end
    end
end

local function sendLook(id, who)
    local look = Stage.MyLook()
    if look then send("L", id .. "~" .. look, "WHISPER", who) end
end
function DR.Waiting(s)
    for _, h in pairs(accepted) do if h.s and not h.s.ended and (not s or h.s == s) then return h.s end end
end
local function leaveSeat()
    for id, h in pairs(accepted) do
        if h.s and not h.s.ended then
            accepted[id] = nil
            send("E", id, "WHISPER", h.from)
            DR.Unanswered(h.s, "You left")
        end
    end
end
local function callOff(s)
    if s.phase == "vs" then
        broadcast(s, "Z~" .. s.id)
        DR.Bets.Over(s)
    end
end

function DR.Challenge(target, max, wager, rollFirst, quick)
    target = target and target:gsub("^%s+", ""):gsub("%s+$", "") or ""
    max = math.floor(tonumber(max) or 0)
    if DR.GroupBusy and DR.GroupBusy() then DR.ResumeGroup() return end
    if #target > 64 or target:find("[~|,%c]") or target == "" or same(target, me()) then FDJ.Print("Deathroll: pick someone to challenge.") return end
    if max < 2 then FDJ.Print("Deathroll: pick a number above 1.") return end
    local u = unitOf(target)
    if u and UnitIsConnected and not UnitIsConnected(u) then FDJ.Print(FojjiCoreNS.Tr("Deathroll: %s is offline."):format(short(target))) return end
    max = math.min(max, 1000000)
    if watch then clearWatch() end
    leaveSeat()
    if invite then
        callOff(invite)
        send("X", invite.id, "WHISPER", invite.b)
        invite.ended = true
        invite = nil
    end
    if game then quit(FojjiCoreNS.Tr("Deathroll: your game with %s is over."):format(short(other(game, me())))) end
    wager = cleanWager(wager)
    invite = { id = tostring(math.random(100000, 999999)), a = me(), b = target, max = max, start = max, wager = wager, t = GetTime(), rollFirst = rollFirst,
        phase = "ask", rolls = { a = {}, b = {} }, log = {}, his = {}, off = {}, quick = quick }
    send("C", ("%s~%d~%s"):format(invite.id, max, wager or ""), "WHISPER", target)
    sendLook(invite.id, target)
    FDJ.Print(("Deathroll challenge sent to %s%s."):format(short(target), wagerText(invite)))
    local mine = invite
    C_Timer.After(CHALLENGE_TIME, function()
        if invite == mine and mine.phase == "ask" then
            invite = nil
            FDJ.Print(FojjiCoreNS.Tr("Deathroll: %s didn't answer."):format(short(target)))
            DR.Unanswered(mine, FojjiCoreNS.Tr("%s didn't answer"):format(short(target)))
        end
    end)
    open(mine)
    Games.Notify("deathroll")
    return true
end

local function startLine(s, first)
    local wire = Games.Wire
    return ("%s~%s~%s~%d~%s~%s"):format(s.id, wire(s.a), wire(s.b), s.max, first == "*" and "*" or wire(first), s.wager or "")
end
function DR.Start()
    local s = invite
    if not s or s.phase ~= "vs" then return end
    invite = nil
    if game then quit() end
    local line = grouped(s.b) and say or FDJ.Print
    if s.rollFirst then
        s.turn = "*"
        line(("Deathroll: %s vs %s%s, starting at %d. Rolling 1-100 for who goes first!"):format(short(s.a), short(s.b), wagerText(s), s.max))
    else
        s.turn = math.random(2) == 1 and s.a or s.b
        line(("Deathroll: %s vs %s%s, starting at %d. %s rolls first!"):format(short(s.a), short(s.b), wagerText(s), s.max, short(s.turn)))
    end
    local msg = startLine(s, s.turn)
    s.startedAt, s.foe, s.startMsg = GetTime(), s.b, msg
    send("S", msg, "WHISPER", s.b)
    begin(s)
    if not s.told then announce(s, { s.a, s.b }, "W~" .. msg) end
end

function DR.PopupsOn() return not (FojjiCoreDB and FojjiCoreDB.drPopups == false) end

local function askAccept(from, id, max, wager, received)
    if not max or max < 2 or max > 1000000 or #id ~= 6 or (wager and (#wager > 40 or wager:find("[~|%c]"))) then return end
    if DR.GroupBusy and DR.GroupBusy() then send("D", id, "WHISPER", from) return end
    local k = key(from)
    local was = asking[k]
    if was and was.id == id then return end
    if was and was.toast then was.toast.Dismiss() end
    wager = cleanWager(wager)
    local text = FojjiCoreNS.Tr("%s challenges you to a deathroll from %d%s."):format(paint(from), max, wager and FojjiCoreNS.Tr(" for %s"):format(FDJ.Paint("quest", wager)) or "")
    Games.PrintChallenge(text)
    local entry = { id = id, from = from, text = text, t = received or GetTime(), max = max, wager = wager }
    asking[k] = entry
    C_Timer.After(CHALLENGE_TIME - (GetTime() - entry.t), function() if asking[k] == entry then asking[k] = nil end end)
    if not DR.PopupsOn() then return end
    if Games.Fighting() then Games.AfterCombat(DR.ShowAsks) return end
    if not FDJ.Quiet() then DR.ShowAsk(k, entry) end
end

function DR.ShowAsk(k, entry, manual)
    if asking[k] ~= entry then return end
    local left = CHALLENGE_TIME - (GetTime() - entry.t)
    if left <= 0 then return end
    if entry.toast and (not manual or entry.toast:IsShown()) then return true end
    local id, from = entry.id, entry.from
    entry.toast = Kit.Toast(entry.text, {
        { "Decline", function() if asking[k] == entry then asking[k] = nil end send("D", id, "WHISPER", from) end },
        { "Accept", function()
            if asking[k] ~= entry or (DR.GroupBusy and DR.GroupBusy()) then return end
            asking[k] = nil
            if watch then clearWatch() end
            if game then quit() end
            leaveSeat()
            local s = { id = id, a = from, b = me(), max = entry.max, start = entry.max, wager = entry.wager, t = GetTime(),
                phase = "vs", rolls = { a = {}, b = {} }, log = {}, his = {}, off = {} }
            accepted[id] = { from = from, max = entry.max, wager = entry.wager, t = GetTime(), s = s }
            local held = accepted[id]
            C_Timer.After(120, function()
                if accepted[id] ~= held then return end
                accepted[id] = nil
                if not s.ended then DR.Unanswered(s, FojjiCoreNS.Tr("%s didn't start"):format(short(from))) end
            end)
            Games.Duel.AwaitStart(accepted, id, held, function()
                if not s.ended and not Games.Fighting() then send("A", id, "WHISPER", from) end
            end)
            send("A", id, "WHISPER", from)
            sendLook(id, from)
            open(s)
            Games.Notify("deathroll")
        end },
    }, left)
    return true
end
function DR.ShowAsks(manual)
    if Games.Fighting() or (not manual and (FDJ.Quiet() or not DR.PopupsOn())) then return end
    local shown = false
    for k, entry in pairs(asking) do
        if DR.ShowAsk(k, entry, manual) then shown = true end
    end
    return shown
end

FDJ:On("FDJ_COMM", function(kind, payload, who, channel, bulk, received)
    if kind ~= "DR" or type(payload) ~= "string" then return end
    local op, rest = payload:match("^(%a)~(.*)$")
    if op == "W" or op == "T" or op == "V" or op == "Z" then
        spectatorPacket(op, rest, who, channel)
        return
    elseif op == "J" or op == "K" then
        crowdPacket(op, rest, who, channel)
        return
    elseif op == "B" then
        DR.Bets.Learn(rest, who, channel)
        return

    elseif op == "G" then
        if channel ~= "GUILD" or same(who, me()) then return end
        local won, lost, w, l = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)$")
        won, lost, w, l = tonumber(won), tonumber(lost), tonumber(w), tonumber(l)
        if not won or won > 1e8 or lost > 1e8 or w + l == 0 or w + l > 100000 then return end
        local k = Games.Slot(guildStore(), who)
        if not k then return end
        local was = guildStore()[k]
        guildStore()[k] = { won = won, lost = lost, w = w, l = l, t = time(), full = Games.Fuller(was and was.full, who) }
        if refreshBoard then refreshBoard() end
        return
    elseif channel ~= "WHISPER" then return
    elseif op == "C" then
        local id, max, wager = rest:match("^(%d+)~(%d+)~(.*)$")
        if id then askAccept(who, id, tonumber(max), wager ~= "" and wager or nil, received) end
    elseif op == "X" then
        local k = key(who)
        local was = asking[k]
        if was and was.id == rest then
            asking[k] = nil
            if was.toast then was.toast.Dismiss() end
        end
        local h = accepted[rest]
        if h and same(who, h.from) then
            accepted[rest] = nil
            if h.s and not h.s.ended then
                FDJ.Print(("Deathroll: %s cancelled."):format(short(who)))
                DR.Unanswered(h.s, FojjiCoreNS.Tr("%s cancelled"):format(short(who)))
            end
        end
    elseif op == "L" then
        local id, look = rest:match("^(%d+)~(.+)$")
        if not id or #rest > 230 then return end
        local ask = asking[key(who)]
        if invite and invite.id == id and same(who, invite.b) or accepted[id] and same(who, accepted[id].from)
            or ask and ask.id == id or game and game.id == id and amIn(game) and same(who, other(game, me())) then Stage.Learn(who, look) end
    elseif op == "P" then
        DR.Bets.Heard(rest, who)
    elseif op == "M" then
        local id, kind = rest:match("^(%d+)~(%l+)$")
        local s = view and view.session
        if not id or not s or s.id ~= id or s.done or s.ended or s.spectating or not amIn(s) or not same(who, other(s, me())) then return end
        if not view:IsVisible() or view.throw or view.taunted and GetTime() - view.taunted < 1.2 then return end
        view.taunted = GetTime()
        fighterOf(s, who):Act(kind)
    elseif op == "A" and game and game.startMsg and Games.Duel.RepeatStart(game, rest, who) then
        send("S", game.startMsg, "WHISPER", game.foe)
    elseif (op == "A" or op == "D") and invite and invite.phase == "ask" and rest == invite.id and same(who, invite.b) then
        local s = invite
        if op == "D" then
            invite = nil
            FDJ.Print(FojjiCoreNS.Tr("Deathroll: %s declined."):format(short(who)))
            DR.Unanswered(s, FojjiCoreNS.Tr("%s said no"):format(short(who)))
            return
        end
        s.b, s.phase, s.t = who, "vs", GetTime()
        if s.quick then DR.Start() return end
        FDJ.Print(("Deathroll: %s accepted."):format(short(who)))
        announce(s, { s.a, s.b }, "W~" .. startLine(s, "*"))
        s.told = true
        C_Timer.After(100, function() if invite == s then DR.Start() end end)
        open(s)
        Games.Notify("deathroll")

    elseif op == "R" then
        local s = game
        local id, roll, lo, hi = rest:match("^(%d+)~(%d+)~(%d+)~(%d+)$")
        if not (s and not s.done and s.remote and s.id == id and amIn(s) and same(who, other(s, me()))) then return end
        roll, lo, hi = tonumber(roll), tonumber(lo), tonumber(hi)
        if not roll or roll < lo or roll > hi then return end
        onRoll(s, who, roll, lo, hi)
    elseif op == "E" then
        if game and game.id == rest and amIn(game) and same(who, other(game, me())) then
            local s = game
            stop()
            s.ended = true
            s.note = FojjiCoreNS.Tr("%s ended the game."):format(short(who))
            FDJ.Print(FojjiCoreNS.Tr("Deathroll: %s ended the game."):format(short(who)))
            if view and view.session == s then paintView() end
        elseif invite and invite.id == rest and same(who, invite.b) then
            local s = invite
            invite = nil
            callOff(s)
            FDJ.Print(("Deathroll: %s left."):format(short(who)))
            DR.Unanswered(s, FojjiCoreNS.TrAs("%s left", "gone"):format(short(who)))
        end
    elseif op == "S" then
        local id, a, b, max, first, wager = rest:match("^(%d+)~([^~]+)~([^~]+)~(%d+)~([^~]+)~(.*)$")
        if not id or (game and game.id == id) or seen[id] then return end
        local offer = accepted[id]
        if not (offer and same(who, offer.from)) then return end
        if GetTime() - offer.t > 120 then accepted[id] = nil return end
        max = tonumber(max)
        if not (max and max == offer.max and max >= 2 and max <= 1000000) then return end
        if (wager or "") ~= (offer.wager or "") then return end
        if not ((same(a, me()) and same(b, who)) or (same(b, me()) and same(a, who))) then return end
        if not (same(first, a) or same(first, b) or first == "*") then return end
        accepted[id] = nil
        seen[id] = true
        C_Timer.After(120, function() seen[id] = nil end)
        if game then quit() end
        local s = { id = id, a = a, b = b, max = tonumber(max), start = tonumber(max), turn = first, wager = wager ~= "" and wager or nil }
        if same(b, me()) or same(a, me()) then begin(s) end
    end
end)

function DR.Unanswered(s, note)
    s.ended, s.note = true, note
    if view and view.session == s then paintView() end
    Games.Notify("deathroll")
end

function DR.IsMe(unit)
    local mine = UnitIsUnit(unit, "player")
    return FDJ.Secret(mine) or mine
end

function DR.End()
    local s = view and view.session
    if not s then return end
    if s.spectating then view:Hide() return end
    if s == invite then
        callOff(s)
        send("X", s.id, "WHISPER", s.b)
        invite = nil
        DR.Unanswered(s, "Challenge cancelled")
        return
    end
    if DR.Waiting(s) then leaveSeat() return end
    if s == game and not s.done then
        if amIn(s) then
            local foe = other(s, me())
            send("E", s.id, "WHISPER", foe)
            if same(s.a, me()) then say(("Deathroll between %s and %s was called off."):format(short(s.a), short(s.b))) end
        end
        stop()
        s.note = "You ended the game."
    end
    s.ended = true
    paintView()
end

do
    local Bets = {}
    DR.Bets = Bets
    local books = {}
    local ALL, EACH, EVEN, TOP = 20, 5, 100, 1000000
    local NAME_BYTES = 64
    local BOOK_BYTES = 24 + ALL * (2 * NAME_BYTES + 17)

    local function ready(s)
        if not s or s.done or s.ended or s.phase == "ask" then return false end
        if s.max > EVEN then return true end
        return s.phase ~= "play" and s.off.a == nil and s.off.b == nil and not s.tie or false
    end
    local function hosted(id)
        local s = game and game.id == id and game or invite and invite.id == id and invite
        if s and not s.spectating and s.phase ~= "ask" and same(s.a, me()) and (s.toGuild or s.watchChannel) then return s end
    end
    local function newBook(id, host)
        local b = { id = id, host = host, rev = 0, n = 0, state = "o", list = {}, asks = {} }
        books[id] = b
        C_Timer.After(5400, function() if books[id] == b then books[id] = nil end end)
        return b
    end
    local function seatName(id, who)
        for _, n in pairs(DR.Crowd(id) or {}) do if watchName(n, who) then return n end end
    end
    local function count(b, name)
        local n = 0
        for _, e in ipairs(b.list) do if watchName(e.maker, name) or e.taker and watchName(e.taker, name) then n = n + 1 end end
        return n
    end
    local function strip(b, name)
        for i = #b.list, 1, -1 do
            local e = b.list[i]
            if not e.taker and (not name or watchName(e.maker, name)) then table.remove(b.list, i) end
        end
    end

    local function publish(s, b)
        repaintCrowd(s.id)
        if b.queued then return end
        b.queued = true
        C_Timer.After(.3, function()
            b.queued = nil
            b.rev = b.rev + 1
            local out = {}
            for i, e in ipairs(b.list) do
                out[i] = ("%d:%d:%d:%s:%s"):format(e.n, e.side, e.gold, Games.Wire(e.maker), e.taker and Games.Wire(e.taker) or "")
            end
            broadcast(s, ("B~%s~%d~%s~%s"):format(s.id, b.rev, b.state, table.concat(out, ",")))
        end)
    end

    local function matchingOffer(b, name, side, gold)
        for _, e in ipairs(b.list) do
            if not e.taker and e.side ~= side and e.gold == gold and not watchName(e.maker, name) then return e end
        end
    end
    function Bets.CanPlace(b, side, gold)
        return gold and not b.pending and count(b, me()) < EACH and (#b.list < ALL or matchingOffer(b, me(), side, gold) ~= nil)
    end
    local function place(b, name, side, gold)
        if side ~= 1 and side ~= 2 or not gold or gold < 1 or gold > TOP or count(b, name) >= EACH then return end
        local offer = matchingOffer(b, name, side, gold)
        if offer then offer.taker = name return end
        if #b.list >= ALL then return end
        b.n = b.n + 1
        b.list[#b.list + 1] = { n = b.n, side = side, gold = gold, maker = name }
    end
    local function take(b, name, n)
        if count(b, name) >= EACH then return end
        for _, e in ipairs(b.list) do
            if e.n == n and not e.taker and not watchName(e.maker, name) then e.taker = name return end
        end
    end
    local function withdraw(b, name, n)
        for i, e in ipairs(b.list) do
            if e.n == n and not e.taker and watchName(e.maker, name) then table.remove(b.list, i) return end
        end
    end
    function Bets.Heard(rest, who)
        local id, act, x, y = rest:match("^(%d%d%d%d%d%d)~([ptw])~(%d+)~(%d*)$")
        local s = id and #rest < 40 and hosted(id)
        local b = s and books[id]
        if not b or b.state ~= "o" or not ready(s) or watchName(who, s.a) or watchName(who, s.b) then return end
        local name = seatName(id, who)
        local k = name and Games.Key(name)
        if not k then return end
        b.asks[k] = (b.asks[k] or 0) + 1
        if b.asks[k] > 60 then return end
        x, y = tonumber(x), tonumber(y)
        if act == "p" then place(b, name, x, y)
        elseif act == "t" then take(b, name, x)
        else withdraw(b, name, x) end
        publish(s, b)
    end
    function Bets.Seat(id)
        local s = hosted(id)
        if s then publish(s, books[id] or newBook(id, s.a)) end
    end
    function Bets.Left(id, who)
        local s = hosted(id)
        local b = s and books[id]
        if b and b.state == "o" then strip(b, who) publish(s, b) end
    end
    function Bets.Rolled(s)
        local b = s and hosted(s.id) and books[s.id]
        if not b or b.state ~= "o" or ready(s) then return end
        b.state = "c"
        strip(b)
        publish(s, b)
    end
    function Bets.Over(s)
        local b = s and not s.spectating and same(s.a, me()) and books[s.id]
        if not b or b.state ~= "o" and b.state ~= "c" then return end
        b.state = s.done and (same(s.loser, s.a) and "2" or "1") or "x"
        strip(b)
        publish(s, b)
    end

    local function hexed(n) return "|cff" .. (Games.ClassHex(Games.Name(n), true) or "ffffff") .. short(n) .. "|r" end
    local function fighter(b, side) return side == 1 and b.a or b.b end
    local function mineIn(e)
        if watchName(e.maker, me()) then return e.side, e.taker end
        if e.taker and watchName(e.taker, me()) then return 3 - e.side, e.maker end
    end
    local function outcome(b, s)
        if s and s.done then return same(s.loser, s.a) and 2 or 1 end
        return tonumber(b.state) or b.state == "x" and "x" or nil
    end
    local function tell(b, s)
        local won = outcome(b, s)
        if b.told or not won then return end
        b.told = true
        local glad
        for _, e in ipairs(b.list) do
            local side, foe = mineIn(e)
            if side and foe then
                local gold = commas(e.gold) .. "g"
                if won == "x" then FDJ.Print(("Side bet: no result, so your %s bet with %s is off."):format(gold, short(foe)))
                elseif won == side then glad = true FDJ.Print(("Side bet: %s owes you %s."):format(short(foe), gold))
                else FDJ.Print(("Side bet: you owe %s %s."):format(short(foe), gold)) end
            end
        end
        if glad and audible(view) and view.session and view.session.id == b.id then playClip(COIN_BIG) end
    end
    local function known(id)
        if game and game.id == id then return game end
        if accepted[id] and accepted[id].s then return accepted[id].s end
        local s = view and view.session
        if s and s.id == id then return s end
    end
    function Bets.Learn(rest, who, channel)
        if channel ~= "PARTY" and channel ~= "INSTANCE_CHAT" and channel ~= "GUILD" then return end
        if #rest > BOOK_BYTES or rest:find("[|%c]") then return end
        local id, rev, state, body = rest:match("^(%d%d%d%d%d%d)~(%d+)~([ocx12])~(.*)$")
        if not id then return end
        local s, b = known(id), books[id]
        if not s and not b then return end
        local host = b and b.host or s.host or s.a
        if watchName(host, me()) or not watchName(host, who) then return end
        rev = tonumber(rev)
        if b and rev <= b.rev then return end
        local list, seen = {}, {}
        for part in body:gmatch("[^,]+") do
            local n, side, gold, maker, taker = part:match("^(%d+):([12]):(%d+):([^:]+):([^:]*)$")
            n, gold = tonumber(n), tonumber(gold)
            if not n or seen[n] or #list >= ALL or gold < 1 or gold > TOP or #maker > NAME_BYTES or #taker > NAME_BYTES then return end
            seen[n] = true
            list[#list + 1] = { n = n, side = tonumber(side), gold = gold, maker = maker, taker = taker ~= "" and taker or nil }
        end
        local was = b and b.list
        b = b or newBook(id, host)
        if s then b.a, b.b = s.a, s.b end
        b.rev, b.state, b.list, b.pending = rev, state, list, nil
        if was then
            local before = {}
            for _, e in ipairs(was) do before[e.n] = e.taker or false end
            for _, e in ipairs(list) do
                local side, foe = mineIn(e)
                if side and foe and not before[e.n] then
                    b.fresh = e.n
                    FDJ.Print(("Side bet: you have %s on %s, against %s."):format(commas(e.gold) .. "g", short(fighter(b, side)), short(foe)))
                    if audible(view) and view.session and view.session.id == id then playClip(COIN) end
                end
            end
        end
        local on = view and view:IsVisible() and view.session and view.session.id == id
        if on then repaintCrowd(id) else tell(b) end
    end

    local function ask(s, b, act, x, y)
        if b.pending and GetTime() - b.pending < 3 then return end
        b.pending = GetTime()
        send("P", ("%s~%s~%d~%s"):format(s.id, act, x, y or ""), "WHISPER", s.host or s.a)
        repaintCrowd(s.id)
        C_Timer.After(3.1, function() if b.pending then repaintCrowd(s.id) end end)
    end

    function Bets.Book(s) return s and books[s.id] end
    function Bets.On(s)
        local b = s and s.spectating and books[s.id]
        if not b then return end
        if b.state == "o" and ready(s) then return b, true end
        for _, e in ipairs(b.list) do if e.taker then return b, false end end
    end
    function Bets.Total(s, side)
        local b, sum = books[s.id], 0
        for _, e in ipairs(b and b.list or {}) do
            if e.side == side or e.taker then sum = sum + e.gold end
        end
        return sum
    end
    function Bets.Lines(s, name)
        local b = books[s.id]
        local lines, on = nil, nil
        for _, e in ipairs(b and b.list or {}) do
            local side, foe
            if watchName(e.maker, name) then side, foe = e.side, e.taker
            elseif e.taker and watchName(e.taker, name) then side, foe = 3 - e.side, e.maker end
            if side then
                lines, on = lines or {}, side
                lines[#lines + 1] = FojjiCoreNS.Tr(foe and "%sg on %s, against %s" or "%sg on %s"):format(commas(e.gold), short(side == 1 and s.a or s.b), foe and short(foe))
            end
        end
        return lines, on
    end
    function Bets.Ask(s, act, x, y) local b = s and books[s.id] if b then ask(s, b, act, x, y) end end
    function Bets.Tell(s) local b = s and s.spectating and books[s.id] if b then tell(b, s) end end
    function Bets.Mine(s)
        local b = s and s.spectating and books[s.id]
        local won = b and outcome(b, s)
        if not won or won == "x" then return end
        local net, n, last, gold = 0, 0, nil, 0
        for _, e in ipairs(b.list) do
            local side, foe = mineIn(e)
            if side and foe then net, n, last, gold = net + (side == won and e.gold or -e.gold), n + 1, foe, e.gold end
        end
        if n == 0 then return end
        if n == 1 then return net, net > 0 and FojjiCoreNS.Tr("%s owes you %sg"):format(short(last), commas(gold)) or FojjiCoreNS.Tr("You owe %s %sg"):format(short(last), commas(gold)) end
        return net, net == 0 and "Your side bets came out even" or FojjiCoreNS.Tr(net > 0 and "Up %sg on side bets" or "Down %sg on side bets"):format(commas(math.abs(net)))
    end
    Bets.Each, Bets.Top, Bets.Outcome, Bets.MineIn, Bets.Name = EACH, TOP, outcome, mineIn, hexed
    Bets.All = ALL
    Bets.Count = function(b) return count(b, me()) end
end

do
    local Bets = DR.Bets
    local box
    local W, HEAD, ROW, FOOT, MOST = 484, 30, 25, 44, 3
    local NAME_W = (W - 16 - 78) / 2 - 16
    local BET_W = (W - 16 - 104) / 2
    local QUIET = { .62, .60, .58 }

    local function rgb(hex) return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 end
    local function wash(t, hex, left, strong)
        local r, g, b = rgb(hex)
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        local near, far = strong and .46 or .26, .05
        if t.SetGradient and CreateColor then
            t:SetGradient("HORIZONTAL", CreateColor(r, g, b, left and near or far), CreateColor(r, g, b, left and far or near))
        else t:SetVertexColor(r, g, b, .18) end
    end
    local function amount()
        local n = tonumber(box.gold:GetText()) or 0
        return n >= 1 and n <= Bets.Top and n or nil
    end
    local function press(side)
        local s, n = box.session, amount()
        if not s or not n then return end
        box.gold:ClearFocus()
        Bets.Ask(s, "p", side, n)
    end

    local function makeRow(i)
        local r = CreateFrame("Frame", nil, box)
        r:SetSize(W - 16, ROW - 3)
        r:SetPoint("TOPLEFT", 8, -HEAD - (i - 1) * ROW)
        r.half, r.name, r.act = {}, {}, {}
        for k = 1, 2 do
            local t = r:CreateTexture(nil, "BACKGROUND")
            t:SetSize((W - 16) / 2, ROW - 3)
            t:SetPoint(k == 1 and "LEFT" or "RIGHT")
            r.half[k] = t
            local n = Kit.Text(r, 14, C.white, k == 1 and "LEFT" or "RIGHT")
            n:SetPoint(k == 1 and "LEFT" or "RIGHT", k == 1 and 9 or -9, 0)
            r.name[k] = n
            local b = Kit.Button(r, "", 92, ROW - 5, function()
                local e = r.entry
                if not e or not box.session then return end
                if e.taker then DR.Trade(r.owed) else Bets.Ask(box.session, Bets.MineIn(e) and "w" or "t", e.n) end
            end)
            b:SetPoint(k == 1 and "LEFT" or "RIGHT", k == 1 and 5 or -5, 0)
            Kit.SetFont(b.label, 13)
            r.act[k] = b
        end
        r.mid = CreateFrame("Frame", nil, r)
        r.mid:SetSize(78, ROW - 3)
        r.mid:SetPoint("CENTER")
        local bg = r.mid:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.035, .028, .036, .92)
        r.sum = Kit.Text(r.mid, 14, GOLD, "CENTER")
        r.sum:SetPoint("CENTER")
        return r
    end

    local function build()
        box = CreateFrame("Frame", nil, view.hud.frame)
        box:SetFrameLevel(view.hud.frame:GetFrameLevel() + 8)
        box:SetWidth(W)
        box:SetPoint("BOTTOM", view.hud.frame, "TOPLEFT", 449, -531)
        box:EnableMouse(true)
        local bg = box:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(.050, .040, .050, .93)
        Kit.Edge(box, C.border)
        Kit.Line(box, "TOP", GOLD, .85)
        box.title = Kit.Text(box, 15, GOLD, "CENTER")
        box.title:SetPoint("CENTER", box, "TOP", 0, -16)
        box.side = {}
        for k = 1, 2 do
            box.side[k] = Kit.Text(box, 14, C.white, k == 1 and "LEFT" or "RIGHT")
            box.side[k]:SetPoint(k == 1 and "LEFT" or "RIGHT", box, k == 1 and "TOPLEFT" or "TOPRIGHT", k == 1 and 17 or -17, -16)
        end
        box.none = Kit.Text(box, 14, QUIET, "CENTER")
        box.none:SetPoint("CENTER", box, "TOP", 0, -HEAD - ROW * MOST / 2)
        box.none:SetText("No bets yet")
        box.rows = {}
        box.bar = box:CreateTexture(nil, "OVERLAY")
        box.bar:SetWidth(3)
        box.bar:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], .75)
        box.at = 0
        box:EnableMouseWheel(true)
        box:SetScript("OnMouseWheel", function(self, d) self.at = self.at - d Bets.Paint(self.session) end)
        box.foot = CreateFrame("Frame", nil, box)
        box.foot:SetPoint("BOTTOMLEFT", 8, 8)
        box.foot:SetPoint("BOTTOMRIGHT", -8, 8)
        box.foot:SetHeight(30)
        box.bet = {}
        for k = 1, 2 do
            local b = Kit.Button(box.foot, "", BET_W, 30, function() press(k) end)
            b:RegisterForClicks("LeftButtonUp")
            b:SetPoint(k == 1 and "LEFT" or "RIGHT")
            b.mark = b:CreateTexture(nil, "OVERLAY")
            b.mark:SetHeight(2)
            b.mark:SetPoint("BOTTOMLEFT", 1, 1)
            b.mark:SetPoint("BOTTOMRIGHT", -1, 1)
            box.bet[k] = b
        end
        box.gold = Kit.Input(box.foot, 92, 30, "Gold")
        box.gold:SetPoint("CENTER")
        Kit.SetFont(box.gold, 15)
        Kit.SetFont(box.gold.hint, 15)
        box.gold:SetTextInsets(10, 26, 0, 0)
        box.gold:SetNumeric(true)
        box.gold:SetMaxLetters(7)
        box.gold:SetText("50")
        local coin = box.gold:CreateTexture(nil, "OVERLAY")
        coin:SetSize(14, 14)
        coin:SetPoint("RIGHT", -8, 0)
        coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        box.gold:HookScript("OnTextChanged", function() if box.session and box:IsVisible() then Bets.Paint(box.session) end end)
    end

    local function order(b, open)
        local out = {}
        for _, e in ipairs(b.list) do
            local rank = Bets.MineIn(e) and 0 or not e.taker and 1 or 2
            if open or e.taker then out[#out + 1] = { rank, e.n, e } end
        end
        table.sort(out, function(x, y) if x[1] ~= y[1] then return x[1] < y[1] end return x[2] > y[2] end)
        return out
    end

    local function paintRow(r, e, s, b, hexes, open, won)
        r.entry, r.owed = e, nil
        r:Show()
        local names = { e.side == 1 and e.maker or e.taker, e.side == 2 and e.maker or e.taker }
        if not e.taker then names[3 - e.side] = nil end
        local mine, foe = Bets.MineIn(e)
        local lost = foe and won and won ~= "x" and won ~= mine
        if lost and DR.UnitOf(foe) then r.owed = foe end
        for k = 1, 2 do
            local n, act = names[k], r.act[k]
            wash(r.half[k], hexes[k], k == 1, won == k)
            r.half[k]:SetAlpha(won and won ~= k and .35 or 1)
            local you = n and mine == k
            Stage.Fit(r.name[k], n and (you and "|cffffd36aYou|r" or Bets.Name(n)) or "", 14, NAME_W, 9)
            r.name[k]:SetAlpha(won and won ~= k and .8 or 1)
            local show = open and not n or r.owed and k == mine
            act:SetShown(show and true or false)
            if show then
                act:SetLabel(r.owed and "Trade" or mine and "Withdraw" or "Take")
                act:SetWidth(92)
                act:SetEnabled(r.owed ~= nil or not b.pending and (mine ~= nil or Bets.Count(b) < Bets.Each))
                r.name[k]:SetText("")
            end
        end
        Stage.Fit(r.sum, commas(e.gold) .. "g", 14, 72, 10)
        r.sum:SetTone(won == "x" and QUIET or GOLD)
        if b.fresh == e.n then
            b.fresh = nil
            Games.Pop(r.mid, 1.35, .26)
        end
    end

    function Bets.Shown(s) return s and Bets.On(s) ~= nil end
    function Bets.Paint(s)
        local b, open = Bets.On(s)
        if not b or not view.hud then
            if box then box.session = nil box:Hide() end
            return
        end
        if not box then build() end
        if box.session ~= s then box.at, box.result = 0, nil end
        box.session = s
        b.a, b.b = s.a, s.b
        if b.pending and GetTime() - b.pending >= 3 then b.pending = nil end
        local won = Bets.Outcome(b, s)
        if won and not box.result then box.at, box.result = 0, won end
        local hexes = { tint(s, s.a), tint(s, s.b) }
        local list = order(b, open)
        local most = open and MOST or 4
        local tall = open and MOST or math.min(most, #list)
        box:SetHeight(HEAD + tall * ROW + (open and FOOT or 6))
        local title = Addon.Tr((open or won) and "Side bets" or "Bets closed")
        Stage.Fit(box.title, open and title .. "  " .. #list .. "/" .. Bets.All or title, 15, 112, 10)
        for k, who in ipairs({ s.a, s.b }) do
            Stage.Fit(box.side[k], "|cff" .. hexes[k] .. short(who) .. "|r", 14, W / 2 - 78, 9)
            box.side[k]:SetAlpha(won and won ~= k and .8 or 1)
        end
        local least = math.max(0, #list - most)
        box.at = math.max(0, math.min(least, box.at))
        for i = 1, 4 do
            local item = i <= most and list[i + box.at]
            local r = box.rows[i]
            if item then
                if not r then r = makeRow(i) box.rows[i] = r end
                paintRow(r, item[3], s, b, hexes, open, won)
            elseif r then r.entry = nil r:Hide() end
        end
        box.none:SetShown(#list == 0)
        box.bar:SetShown(least > 0)
        if least > 0 then
            local room = most * ROW - 3
            local size = room * most / #list
            box.bar:SetHeight(size)
            box.bar:ClearAllPoints()
            box.bar:SetPoint("TOPRIGHT", box, "TOPRIGHT", -2, -HEAD - (room - size) * box.at / least)
        end
        box.foot:SetShown(open and true or false)
        if open then
            local gold = amount()
            local fmt = Addon.Tr("Bet on %s")
            local first, second = short(s.a), short(s.b)
            local compact = Addon.UIKit.TextWidth(fmt:format(first), 11) > BET_W - 10 or Addon.UIKit.TextWidth(fmt:format(second), 11) > BET_W - 10
            for k, btn in ipairs(box.bet) do
                local name = k == 1 and first or second
                local text = compact and name or fmt:format(name)
                btn:SetLabel(text)
                btn:SetWidth(BET_W)
                Stage.Fit(btn.label, text, 14, BET_W - 10, 9)
                btn.mark:SetColorTexture(rgb(hexes[k]))
                btn:SetEnabled(Bets.CanPlace(b, k, gold) and true or false)
            end
        end
        box:Show()
    end
    DR.Bets.Box = function() return box end
end

local PANEL_X, PANEL_W, PANEL_Y, PANEL_H, IN = 235, 428, 46, 396, 20
local FIELD_W = PANEL_W - 2 * IN
local function caption(parent, y, text)
    local t = Kit.Text(parent, 14, GOLD, "LEFT")
    t:SetPoint("LEFT", parent, "TOPLEFT", IN, -y)
    t:SetText(text)
    return t
end
local function field(parent, y, width, hint, letters)
    local e = Kit.Input(parent, width, 34, hint)
    e:SetPoint("LEFT", parent, "TOPLEFT", IN, -y)
    Kit.SetFont(e, 15)
    Kit.SetFont(e.hint, 15)
    e:SetTextInsets(12, 30, 0, 0)
    e.hint:SetPoint("LEFT", 12, 0)
    e:SetMaxLetters(letters)
    return e
end
local function coinOn(e)
    local t = e:CreateTexture(nil, "OVERLAY")
    t:SetSize(15, 15)
    t:SetPoint("RIGHT", -10, 0)
    t:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
    t:Hide()
    e.coin = t
end
local picker = Games.NamePicker
local SMALL_W = 158
local function chips(parent, y, box, list, gold, onPick)
    local out = {}
    local w = (FIELD_W - SMALL_W - 8 - 3 * 6) / 4
    for i, n in ipairs(list) do
        local b
        b = Kit.Button(parent, commas(n), w, 34, function()
            box:ClearFocus()
            box:SetText(tostring(n))
            onPick()
        end)
        b:SetPoint("LEFT", parent, "TOPLEFT", IN + SMALL_W + 8 + (i - 1) * (w + 6), -y)
        Kit.SetFont(b.label, 14)
        b.amount = n
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetSize(w - 18, 2)
        b.mark:SetPoint("BOTTOM", 0, 3)
        Kit.Paint(b.mark, gold and GOLD or C.accent)
        out[i] = b
    end
    function out:Mark(n) for _, b in ipairs(self) do b.mark:SetShown(b.amount == n) end end
    return out
end
local function stakeOf(text)
    local raw = cleanWager(text)
    if not raw then return nil, 0 end
    local digits = raw:gsub("[,%s]", ""):lower()
    local k = digits:match("^(%d+%.?%d*)kg?$")
    local n = k and tonumber(k) * 1000 or tonumber((digits:match("^(%d+)g?$")))
    if n then
        n = math.floor(n)
        if n <= 0 then return nil, 0 end
        if n > 999999 then return nil, 0, "The most you can play for is 999,999g." end
        return n .. "g", n
    end
    return raw, 0
end
local function namesIn(text)
    local out = {}
    for n in (text or ""):gmatch("[^,]+") do
        n = n:gsub("^%s+", ""):gsub("%s+$", "")
        if n ~= "" then out[#out + 1] = n end
    end
    return out
end
local function hasName(list, n)
    for i, v in ipairs(list) do if same(v, n) then return i end end
end

local COLS = { { 10, 30, "RIGHT", "#" }, { 54, 220, "LEFT", "Player" }, { 286, 84, "RIGHT", FojjiCoreNS.TrAs("Won", "gold") }, { 376, 84, "RIGHT", FojjiCoreNS.TrAs("Lost", "gold") }, { 466, 84, "RIGHT", "Net" } }
local ROW, BOARD_W, LABEL_X = 28, 564, 28
local board
local function cell(parent, c, size, color)
    local t = Kit.Text(parent, size or "small", color or C.text, c[3])
    t:SetPoint("LEFT", c[1], 0)
    t:SetWidth(c[2])
    return t
end
local function newRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.hl:SetAllPoints()
    r.cells = {}
    for k, c in ipairs(COLS) do r.cells[k] = cell(r, c, "small", k == 1 and C.dim or C.text) end
    return r
end
local function net(e)
    local n = e.won - e.lost
    if n > 0 then return FDJ.Paint("good", "+" .. commas(n) .. "g") end
    if n < 0 then return FDJ.Paint("bad", "-" .. commas(-n) .. "g") end
    return FDJ.Paint("dim", "0g")
end
local function fillRow(r, i, e)
    r.stripe:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.035 or 0)
    r.hl:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], e.me and 0.16 or 0)
    r.cells[1]:SetText(tostring(i))
    fit(r.cells[2], short(e.name), 13, COLS[2][2])
    r.cells[2]:SetText(paint(e.name))
    fit(r.cells[3], commas(e.won) .. "g", 13, COLS[3][2])
    fit(r.cells[4], commas(e.lost) .. "g", 13, COLS[4][2])
    fit(r.cells[5], "+" .. commas(math.abs(e.won - e.lost)) .. "g", 13, COLS[5][2])
    r.cells[3]:SetText(coins(e.won))
    r.cells[4]:SetText(coins(e.lost))
    r.cells[5]:SetText(net(e))
end
local function pinMe()
    local p = board
    if not (p and p.myIndex) then if p then p.pin:Hide() end return end
    local top, h = p.list:GetVerticalScroll() or 0, p.list:GetHeight() or 0
    local y = (p.myIndex - 1) * ROW
    p.pin:SetShown(y < top - 1 or y + ROW > top + h + 1)
end

local function buildBoard(p)
    board = p
    local card = CreateFrame("Frame", nil, p)
    card:SetPoint("TOPLEFT", LABEL_X, -24)
    card:SetSize(BOARD_W, 70)
    Kit.Fill(card, C.field, 0.8)
    Kit.Edge(card, C.borderDim)
    card.nums = {}
    for i, name in ipairs({ FojjiCoreNS.TrAs("Won", "gold"), FojjiCoreNS.TrAs("Lost", "gold"), "Net", FojjiCoreNS.TrAs("Games", "played") }) do
        local x = BOARD_W / 4 * (i - 0.5)
        local n = Kit.Text(card, 21, C.white, "CENTER")
        n:SetPoint("CENTER", card, "TOPLEFT", x, -26)
        n:SetWidth(136)
        local l = Kit.Text(card, 12, C.muted, "CENTER")
        l:SetPoint("CENTER", card, "TOPLEFT", x, -52)
        l:SetText(name)
        card.nums[i] = n
    end
    p.me = card
    p.guild = Kit.Text(p, 14, GOLD, "LEFT")
    p.guild:SetPoint("LEFT", p, "TOPLEFT", LABEL_X + 2, -116)
    p.guild:SetWidth(BOARD_W)
    local head = CreateFrame("Frame", nil, p)
    head:SetPoint("TOPLEFT", LABEL_X, -132)
    head:SetSize(BOARD_W, 22)
    for _, c in ipairs(COLS) do cell(head, c, 12, C.muted):SetText(c[4]) end
    local box = CreateFrame("Frame", nil, p)
    box:SetPoint("TOPLEFT", LABEL_X, -158)
    box:SetPoint("BOTTOMRIGHT", -LABEL_X, 26)
    Kit.Fill(box, C.field, 0.6)
    Kit.Edge(box, C.borderDim)
    p.list = Kit.Scroller(box)
    p.list:SetPoint("TOPLEFT", 1, -1)
    p.list:SetPoint("BOTTOMRIGHT", -1, 1)
    p.list:HookScript("OnVerticalScroll", pinMe)
    p.list:HookScript("OnSizeChanged", pinMe)
    p.rows = {}
    local pin = newRow(box)
    pin:SetPoint("BOTTOMLEFT", 1, 1)
    pin:SetPoint("BOTTOMRIGHT", -1, 1)
    pin:SetFrameLevel(p.list:GetFrameLevel() + 5)
    local under = pin:CreateTexture(nil, "BACKGROUND", nil, -1)
    under:SetAllPoints()
    Kit.Paint(under, C.frame, 0.98)
    local line = pin:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT")
    line:SetPoint("TOPRIGHT")
    Addon.UIKit.PixelLine(line)
    Kit.Paint(line, C.accent, 0.6)
    pin:Hide()
    p.pin = pin
    p.empty = Kit.Text(box, "small", C.dim, "CENTER")
    p.empty:SetPoint("CENTER")
    p.empty:SetWidth(360)
    p.empty:SetWordWrap(true)
    p:SetScript("OnShow", function() refreshBoard() end)
end

function refreshBoard()
    local p = board
    if not (p and p:IsVisible()) then return end
    local m = myStats()
    for i, n in ipairs({ m.won, m.lost, m.won - m.lost, m.w + m.l }) do
        fit(p.me.nums[i], "+" .. commas(math.abs(n)) .. "g", 21, 136)
    end
    p.me.nums[1]:SetText(coins(m.won))
    p.me.nums[2]:SetText(coins(m.lost))
    p.me.nums[3]:SetText(net(m))
    p.me.nums[4]:SetText(commas(m.w + m.l))
    local guildName = IsInGuild and IsInGuild() and GetGuildInfo and GetGuildInfo("player")
    local roster = guildName and Games.Roster() or { full = {}, firsts = {} }
    local myName = plainName(me()) or "?"
    local list = { { name = Games.Name(me()) or "?", won = m.won, lost = m.lost, me = true } }
    for name, e in pairs(guildStore()) do
        if Games.InRoster(roster, name) and name ~= myName then list[#list + 1] = { name = e.full or name, won = e.won, lost = e.lost } end
    end
    table.sort(list, function(a, b)
        local na, nb = a.won - a.lost, b.won - b.lost
        if na ~= nb then return na > nb end
        return a.name < b.name
    end)
    p.myIndex = nil
    for i, e in ipairs(list) do
        local r = p.rows[i]
        if not r then
            r = newRow(p.list.content)
            r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
            r:SetPoint("RIGHT", p.list, "RIGHT")
            p.rows[i] = r
        end
        fillRow(r, i, e)
        r:Show()
        if e.me then p.myIndex = i fillRow(p.pin, i, e) end
    end
    for i = #list + 1, #p.rows do p.rows[i]:Hide() end
    p.list:SetContentHeight(#list * ROW + 2)
    local guildTitle = guildName or "Your guild"
    fit(p.guild, guildTitle, 14, BOARD_W)
    p.guild:SetText(guildTitle)
    p.empty:SetText(not guildName and "Join a guild to see its leaderboard." or (#list <= 1 and "No one else in your guild has played for gold yet.") or "")
    pinMe()
end

local function rule(f, text)
    local t = Kit.Text(f, 17, C.white, "CENTER")
    t:SetPoint("CENTER", f, "TOP", 0, -36)
    t:SetWidth(PANEL_W - 24)
    t:SetWordWrap(true)
    t:SetSpacing(4)
    t:SetText(text)
    return t
end

local function buildDuel(win, f)
    rule(f, "Take turns rolling lower.\nRoll a 1 and you lose.")
    caption(f, 84, "Opponent")
    win.target = field(f, 112, FIELD_W, "Name", 60)
    picker(win.target, function(n) win.target:SetText(n) win.target:SetCursorPosition(0) end)
    caption(f, 150, "Playing for")
    win.stake = field(f, 178, SMALL_W, "For fun", 40)
    if win.stake.SetMaxBytes then win.stake:SetMaxBytes(41) end
    coinOn(win.stake)
    local gold = chips(f, 178, win.stake, { 10, 50, 100, 500 }, true, function() win.sync() end)
    caption(f, 216, "Starts at")
    win.num = field(f, 244, SMALL_W, "1000", 7)
    win.num:SetNumeric(true)
    win.num:SetText("1000")
    local starts = chips(f, 244, win.num, { 100, 500, 1000, 5000 }, false, function() win.sync() end)
    return function()
        local wager, amount, err = stakeOf(win.stake:GetText())
        local n = tonumber(win.num:GetText()) or 0
        local foe = win.target:GetText():match("^%s*(.-)%s*$")
        win.stake.coin:SetShown(amount > 0)
        gold:Mark(amount)
        starts:Mark(n)
        Stage.Pot(amount > 0 and amount or nil)
        if not err and (n < 2 or n > 1000000) then err = "Start from 2 to 1,000,000." end
        if not err and same(foe, me()) then err = "Pick someone else to play." end
        return not err and foe ~= "", "Challenge", err, function()
            if DR.Challenge(foe, n, wager, true) then return true end
        end
    end
end

local function toggleName(e, n)
    local list = namesIn(e:GetText())
    local at = hasName(list, n)
    if at then table.remove(list, at) else list[#list + 1] = n end
    e.last = not at and n or list[#list]
    e:SetText(table.concat(list, ", "))
    e:SetCursorPosition(0)
end
local function playersField(f)
    caption(f, 79, "Players")
    local e = field(f, 105, FIELD_W, "Names", 0)
    picker(e, function(n) toggleName(e, n) end, function(n) return hasName(namesIn(e:GetText()), n) ~= nil end)
    function e:Invited()
        local group = FDJ.GroupChannel()
        self.hint:SetText(group and (IsInRaid() and "Your raid is invited" or "Your party is invited") or "Names")
        local list = namesIn(self:GetText())
        return group ~= nil or #list > 0, list
    end
    return e
end

local function roundsField(win, f)
    caption(f, 256, "Rounds")
    local e = field(f, 282, SMALL_W, FojjiCoreNS.TrAs("Unlimited", "rounds"), 7)
    e:SetNumeric(true)
    local picks = chips(f, 282, e, { 1, 3, 5, 10 }, false, function() win.sync() end)
    function e:Rounds()
        local text = self:GetText()
        local n = text == "" and 0 or (text:match("^%d+$") and tonumber(text))
        picks:Mark(n)
        if n and n <= 999 then return n end
        return nil, "Rounds must be 1–999 or blank."
    end
    return e
end

local function buildGroup(win, f)
    rule(f, "Take turns rolling lower.\nRoll a 1 and you pay the player before you.")
    win.groupNames = playersField(f)
    caption(f, 138, "Stake per round")
    win.groupStake = field(f, 164, SMALL_W, "For fun", 6)
    win.groupStake:SetNumeric(true)
    coinOn(win.groupStake)
    local gold = chips(f, 164, win.groupStake, { 10, 50, 100, 500 }, true, function() win.sync() end)
    caption(f, 197, "Starts at")
    win.groupNum = field(f, 223, SMALL_W, "1000", 7)
    win.groupNum:SetNumeric(true)
    win.groupNum:SetText("1000")
    local starts = chips(f, 223, win.groupNum, { 100, 500, 1000, 5000 }, false, function() win.sync() end)
    win.groupRounds = roundsField(win, f)
    return function()
        local stake = tonumber(win.groupStake:GetText()) or 0
        local n = tonumber(win.groupNum:GetText()) or 0
        local rounds, err = win.groupRounds:Rounds()
        if n < 2 or n > 1000000 then err = "Start from 2 to 1,000,000." end
        local someone, list = win.groupNames:Invited()
        win.groupStake.coin:SetShown(stake > 0)
        gold:Mark(stake)
        starts:Mark(n)
        Stage.Pot(stake > 0 and stake or nil)
        return not err and someone, "Invite", err, function()
            if DR.OpenTable and DR.OpenTable({ mode = "group", limit = n, stake = stake, rounds = rounds }, list) then
                win.groupNames:SetText("")
                return true
            end
        end
    end
end

local function buildHighLow(win, f)
    rule(f, "Everyone rolls once.\nLowest pays highest the difference.")
    win.names = playersField(f)
    caption(f, 138, "Stake per round")
    win.amount = field(f, 164, SMALL_W, "For fun", 6)
    win.amount:SetNumeric(true)
    coinOn(win.amount)
    local picks = chips(f, 164, win.amount, { 50, 100, 500, 1000 }, true, function() win.sync() end)
    local rows = {}
    for i, name in ipairs({ "Rolls", "Max loss per round" }) do
        local y = 200 + (i - 1) * 27
        rows[i] = Kit.Text(f, 16, i == 2 and GOLD or C.white, "RIGHT")
        rows[i]:SetPoint("RIGHT", f, "TOPLEFT", PANEL_W - IN, -y)
        rows[i].label = caption(f, y, name)
        rows[i].label:SetTone(PALE)
    end
    win.hiloRounds = roundsField(win, f)
    return function()
        local n = tonumber(win.amount:GetText()) or 0
        local limit = n > 0 and n or 100
        local rounds, err = win.hiloRounds:Rounds()
        if n == 1 then err = "Play for at least 2g." end
        local someone, list = win.names:Invited()
        win.amount.coin:SetShown(n > 0)
        picks:Mark(n)
        rows[1]:SetText(n == 1 and "" or "1–" .. commas(limit))
        rows[2]:SetText(n > 1 and commas(n - 1) .. "g" or "")
        rows[2].label:SetShown(n > 1)
        Stage.Pot(n > 1 and n or nil)
        return not err and someone, "Invite", err, function()
            if DR.OpenTable and DR.OpenTable({ mode = "hilo", limit = limit, stake = n, rounds = rounds }, list) then
                win.names:SetText("")
                return true
            end
        end
    end
end

local function buildSetup()
    local win = Kit.Window("FojjiCoreDeathrollStart", "Deathroll", Stage.W, Stage.H)
    win:SetFrameStrata("DIALOG")
    win:HookScript("OnShow", function(self) Stage.Mount(self, 330) Stage.left:Stand() Stage.right:Stand() Stage.Danger(0) end)
    Games.Window(win)
    shell(win)
    dress(win)
    Games.HeaderTools(win, {
        help = {
            "Deathroll: take turns rolling. If you roll 54, your opponent rolls 1–54. Roll a 1 and you lose.",
            "Group Deathroll: the same, in turn around the group. Roll a 1 and you pay the player before you.",
            "High Low: everyone rolls once. The lowest roll pays the highest roll the difference. Ties for first or last roll again.",
            "Trade the gold yourself.",
        },
        sound = SOUND,
    })
    local ui = Stage.Surface(win)
    local strip = ui:CreateTexture(nil, "BACKGROUND")
    strip:SetPoint("TOPLEFT")
    strip:SetPoint("TOPRIGHT")
    strip:SetHeight(34)
    strip:SetColorTexture(.020, .017, .026, .90)
    win.lastSession = Kit.Button(ui, "Last session", nil, 26, function()
        if DR.ShowScores then DR.ShowScores(win.tabs.current) end
    end)
    win.lastSession:SetPoint("TOPRIGHT", -12, -4)
    local function showLastSession(k)
        win.lastSession:SetShown((k == "group" or k == "hilo") and DR.HasScores and DR.HasScores(k) or false)
    end
    local card = CreateFrame("Frame", nil, ui)
    card:SetPoint("TOPLEFT", PANEL_X, -PANEL_Y)
    card:SetSize(PANEL_W, PANEL_H)
    local back = card:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(.030, .025, .036, .95)
    Kit.Edge(card, GOLD, .42)
    local header = Kit.Gradient(card, "VERTICAL", GOLD, 0, .12, "BACKGROUND", 1)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(67)
    local seal = CreateFrame("Frame", nil, card)
    seal:SetPoint("CENTER", card, "TOP", 0, -290)
    seal:SetSize(FIELD_W, 34)
    win.seal = seal
    for i, dir in ipairs({ -1, 1 }) do
        local edge = Kit.Gradient(seal, "HORIZONTAL", GOLD, i == 1 and 0 or .57, i == 1 and .57 or 0)
        edge:SetPoint(i == 1 and "RIGHT" or "LEFT", seal, "CENTER", dir * 43, 0)
        edge:SetSize(148, 1)
        local die = seal:CreateTexture(nil, "ARTWORK")
        die:SetTexture(Games.Media .. "st-dice", nil, nil, "TRILINEAR")
        die:SetPoint("CENTER", dir * 16, 0)
        die:SetSize(31, 31)
        if i == 1 then die:SetTexCoord(0, 1/8, 3/8, 4/8) else die:SetTexCoord(4/8, 5/8, 7/8, 1) end
    end
    local pages, syncs = {}, {}
    for _, k in ipairs({ "duel", "group", "hilo" }) do
        local f = CreateFrame("Frame", nil, card)
        f:SetAllPoints()
        f:Hide()
        pages[k] = f
    end
    pages.board = CreateFrame("Frame", nil, ui)
    pages.board:SetPoint("TOPLEFT", (Stage.W - 2 - 620) / 2, -52)
    pages.board:SetSize(620, 526)
    pages.board:Hide()
    local under = pages.board:CreateTexture(nil, "BACKGROUND")
    under:SetAllPoints()
    under:SetColorTexture(.030, .025, .036, .95)
    Kit.Edge(pages.board, GOLD, .42)
    syncs.duel, syncs.group, syncs.hilo = buildDuel(win, pages.duel), buildGroup(win, pages.group), buildHighLow(win, pages.hilo)
    buildBoard(pages.board)
    win.problem = Kit.Text(card, 14, LOSS, "CENTER")
    win.go = Kit.Button(card, "Challenge", FIELD_W, 52, function()
        local ready, _, _, run = syncs[win.tabs.current]()
        if ready and run() then win:Hide() end
    end, "primary")
    Kit.SetFont(win.go.label, 21)
    win.go:SetPoint("BOTTOM", 0, 24)
    win.names1 = Stage.Text(ui, 119, 516, 22, C.white, "CENTER", 3)
    win.names2 = Stage.Text(ui, 779, 516, 22, C.white, "CENTER", 3)
    win.grid = Stage.Tiles(ui, 16, 8, 48, 6)
    win.grid:SetPoint("TOP", ui, "TOPLEFT", 449, -466)
    local boxes = { win.target, win.stake, win.num, win.names, win.amount, win.hiloRounds, win.groupNames, win.groupStake, win.groupNum, win.groupRounds }
    local function chosen()
        local k = win.tabs.current
        if k == "duel" then return { (win.target:GetText():match("^%s*(.-)%s*$")) } end
        return namesIn((k == "group" and win.groupNames or win.names):GetText())
    end
    function win.grid.onPick(e, anchor)
        for _, box in ipairs(boxes) do box:ClearFocus() end
        local k = win.tabs.current
        local box = k == "duel" and win.target or k == "group" and win.groupNames or win.names
        local pick = function(n)
            if k == "duel" then box:SetText(n) box:SetCursorPosition(0) else toggleName(box, n) end
            Stage.right:Act("wave")
        end
        if e.more then Games.PeopleMenu(anchor, pick, k ~= "duel" and function(n) return hasName(chosen(), n) ~= nil end or nil)
        else pick(e.name) end
    end
    function win.cast()
        local k = win.tabs.current
        if not Stage.Mounted(win) or k == "board" then return end
        local r, g, b = rgbOf(hexOf(me()))
        Stage.left:Set(me(), r, g, b)
        Stage.left:Light(true)
        Stage.left.idle, Stage.right.idle = MOODS.ready, MOODS.ready
        local list = chosen()
        local foe = k == "duel" and list[1] or k ~= "duel" and ((k == "group" and win.groupNames or win.names).last or list[#list])
        if foe == "" or same(foe, me()) then foe = nil end
        local known = foe and (Games.Key(foe) or "") ~= "" and win.known and win.known(foe)
        if foe then r, g, b = rgbOf(hexOf(foe)) else r, g, b = .75, .55, .35 end
        Stage.right:Set(known and foe or nil, r, g, b)
        if not known then Stage.right.ring:SetVertexColor(r, g, b) end
        Stage.right:Light(foe ~= nil)
        Stage.Fit(win.names1, "|cff" .. hexOf(me()) .. short(me()) .. "|r", 22, 224)
        Stage.Fit(win.names2, foe and "|cff" .. hexOf(foe) .. short(foe) .. "|r" or "", 22, 224)
        local people = win.people or {}
        win.grid:Fill(people, function(n) return hasName(list, n) ~= nil end, true)
        local count = math.min(#people, 16)
        if win.grid.count ~= count then
            win.grid.count = count
            for i = 1, count do
                local row = math.floor((i - 1) / 8)
                local cols = math.min(8, count - row * 8)
                local tile = win.grid.tiles[i]
                tile:ClearAllPoints()
                tile:SetPoint("TOP", win.grid, "TOP", ((i - 1) % 8 - (cols - 1) / 2) * 54, count > 8 and -54 * row or -27)
            end
        end
    end
    function win.known(n)
        if Stage.UnitFor(n) then return true end
        for _, e in ipairs(win.people or {}) do if same(e.name, n) then return true end end
        for _, e in ipairs(win.everyone or {}) do if same(e.name, n) then return true end end
        return false
    end
    function win.crowd()
        win.everyone = Games.People()
        win.people = win.everyone
        win.cast()
    end
    function win.sync()
        local fn = win.tabs and syncs[win.tabs.current]
        if not fn or not Stage.root then return end
        local ready, label, err = fn()
        win.go:SetLabel(label)
        win.go:SetWidth(FIELD_W)
        win.go:SetEnabled(ready and true or false)
        win.problem:SetText(err or "")
        seal:SetShown(win.tabs.current == "duel" and not err)
        win.cast()
    end
    for _, box in ipairs(boxes) do box:HookScript("OnTextChanged", function() win.sync() end) end
    win.tabs = Kit.Tabs(ui, { { "duel", "Deathroll" }, { "group", "Group Deathroll" }, { "hilo", "High Low" }, { "board", "Leaderboard" } }, function(k)
        for name, f in pairs(pages) do f:SetShown(name == k) end
        for _, box in ipairs(boxes) do box:ClearFocus() end
        win.title:SetText(k == "hilo" and "High Low" or k == "group" and "Group Deathroll" or k == "board" and "Leaderboard" or "Deathroll")
        local on = k ~= "board"
        showLastSession(k)
        win.problem:SetPoint("CENTER", card, "TOP", 0, k == "duel" and -290 or -309)
        card:SetShown(on)
        win.grid:SetShown(on)
        win.names1:SetShown(on)
        win.names2:SetShown(on)
        if Stage.Mounted(win) then Stage.Cast(on) Stage.Mount(win, 330, on and 0 or .5) end
        win.sync()
        Games.Notify("deathroll")
        Games.Notify("hilo")
    end)
    win.tabs.first:SetPoint("TOPLEFT", ui, "TOPLEFT", Kit.TabX(), -3)
    local function listen(self)
        for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED" }) do self:RegisterEvent(event) end
    end
    if win:IsShown() then listen(win) end
    win:SetScript("OnEvent", function(self)
        if not self:IsShown() or self.waiting then return end
        self.waiting = true
        C_Timer.After(.3, function() self.waiting = nil if self:IsShown() then self.crowd() self.sync() end end)
    end)
    win:HookScript("OnShow", function(self)
        listen(self)
        showLastSession(self.tabs.current)
        local on = self.tabs.current ~= "board"
        Stage.Cast(on)
        Stage.Mount(self, 330, on and 0 or .5)
        if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster) end
        self.crowd()
        self.sync()
    end)
    win:HookScript("OnHide", function(self)
        self:UnregisterAllEvents()
        Stage.Cast(true)
    end)
    win.tabs:Select("duel")
    return win
end

function DR.Rematch(s)
    local foe = other(s, me())
    if not foe then DR.Setup(true) return end
    DR.Challenge(foe, s.start or 1000, s.wager, true, s.done)
end

function DR.Setup(fresh, name)
    if DR.ResumeGroup and DR.ResumeGroup() then return end
    if game and game.audience then
        if not fresh then DR.ShowAudience(game.audience) return end
        quit()
    end
    if game and game.spectating then
        if not fresh then open(game) return end
        view:Hide()
    end
    if game and not game.done and amIn(game) then open(game) return end
    if invite and not fresh then open(invite) return end
    local seat = DR.Waiting()
    if seat and not fresh then open(seat) return end
    if not setup then setup = buildSetup() end
    if type(name) == "string" and name ~= "" then
        setup.target:SetText(name)
    else
        local target = UnitExists("target") and not DR.IsMe("target") and UnitIsPlayer("target")
        if not FDJ.Secret(target) and target then
            local n = unitPlayer("target")
            if n then setup.target:SetText(n) end
        end
    end
    setup.target:SetCursorPosition(0)
    setup:Show()
    DR.ShowAsks(true)
end

function DR.Menu(tab, arg)
    DR.Setup(arg ~= nil, arg)
    if setup and setup:IsShown() then setup.tabs:Select(tab) end
end

function DR.MenuShown() return setup and setup:IsShown() and setup.tabs.current or nil end

Games.Register({
    key = "deathroll", name = "Deathroll", category = "party", order = 10, players = "2-40",
    desc = "Take turns rolling lower. Whoever rolls a 1 loses.",
    slash = { "deathroll", "dr", "gamble" },
    icon = "Interface\\Icons\\INV_Misc_Dice_02",
    cover = "cover-deathroll",
    theme = "deathroll",
    open = function(arg) DR.Menu("duel", arg) end,
    isOpen = function()
        local tab = DR.MenuShown()
        return (view and view:IsShown()) or (tab ~= nil and tab ~= "hilo") or (DR.GroupShown and DR.GroupShown() and DR.TableOpen("group")) or false
    end,
    status = function()
        local st = {}
        if FojjiCoreDB then
            local m = myStats()
            if m.w + m.l > 0 then st.stat = FojjiCoreNS.Tr("Won %sg"):format(commas(m.won)) .. (" · %d-%d"):format(m.w, m.l) end
        end
        local s = game
        if DR.TableOpen and DR.TableOpen("group") then return DR.TableStatus("group", st) end
        if s and s.audience then return st end
        if s and s.spectating then
            st.badge, st.badgeText = "live", "Spectating"
        elseif s and not s.done and amIn(s) then
            local mine = (s.phase == "rolloff" and s.off[side(s, me()) or "?"] == nil) or (s.phase == "play" and same(s.turn, me()))
            if mine then st.badge, st.badgeText = "turn", "Your roll" else st.badge, st.badgeText = "live", "Game on" end
        elseif invite then
            st.badge, st.badgeText = "live", invite.phase == "vs" and "Ready to start" or "Challenge sent"
        end
        return st
    end,
})

DR.Parts = {
    GOLD = GOLD, LOSS = LOSS, PALE = PALE, SOFT = SOFT, SKULL = SKULL, SOUND = SOUND, UI = UI, MOODS = MOODS, RED = RED, HOT = HOT,
    trail = paintTrail, commas = commas, paint = paint, short = short, me = me, same = same, parseRoll = parseRoll, heat = heat, crowdOf = crowdOf,
    shell = shell, dress = dress, put = put, hexOf = hexOf, rgbOf = rgbOf, apart = apart, SPARE = SPARE,
    nameOf = unitPlayer,
    Busy = function() return (game or invite or next(accepted)) and true or false end,
    HideMenu = function() if setup then setup:Hide() end end,
}

function DR._open(s) open(s) end
function DR._view() return view end
function DR._setup() return setup end
function DR._state()
    return {
        game = game, invite = invite, watch = watch, view = view, setup = setup, session = view and view.session,
        looping = Stage.root and Stage.root.loop:On() or false,
    }
end
function DR._step(dt)
    if Stage.root and Stage.root.loop:On() then Stage.root.loop:Tick(dt or 0.05) end
end
