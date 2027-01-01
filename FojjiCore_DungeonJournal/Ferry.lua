local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ) then return end
local FDJ = Addon.DJ
local Kit, C = FDJ.Kit, FDJ.Colors
local RGB = Kit.RGB

-- Boat and zeppelin times. Every ship runs a fixed round trip, so one known moment (you rode it, you saw
-- it come in or leave, or someone in your guild or group did) tells where it is in its trip from then on.
local Ferry = {}
FDJ.Ferry = Ferry

local list = FDJ.Ferries or {}
local function on() return FDJ:Option("ferryTimes") and not FDJ.off end
local function sharing() return on() and FDJ:Option("ferryShare") and not FDJ.Quiet() end
local function secret(v) return FDJ.Secret and FDJ.Secret(v) or false end

---------------------------------------------------------------- what we know

-- the server restarts at the weekly reset and the ships start again, so a time from before it is no use
local function lastReset(now)
    local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilWeeklyReset and C_DateAndTime.GetSecondsUntilWeeklyReset()
    if type(left) ~= "number" or secret(left) then return now - 7 * 86400 end
    return now + left - 7 * 86400
end
local function store()
    local db = FDJ.db
    if not db then return {} end
    db.ferry = db.ferry or {}
    return db.ferry
end
-- a ship's start: the server time it was last at the start of its trip, and how we know
local function known(i, now)
    local k = store()[i]
    if not k or type(k.start) ~= "number" then return nil end
    if k.got and k.got < lastReset(now) then store()[i] = nil return nil end
    return k
end
local share
local function learn(i, start, how, quiet)
    local ship = list[i]
    if not ship or type(start) ~= "number" then return end
    local now = GetServerTime()
    local k = store()[i]
    -- a time heard from someone else never replaces one we saw ourselves
    if k and k.got and k.got >= lastReset(now) and k.how ~= "heard" and how == "heard" then return end
    store()[i] = { start = start, got = now, how = how }
    if not quiet and how ~= "heard" then share(i) end
    if Ferry.Refresh then Ferry.Refresh() end
end
Ferry.Learn = learn

-- where a ship is: seconds into its trip, or nil when it isn't timed
local function phase(i, now)
    local k = known(i, now)
    if not k then return nil end
    return (math.floor((now - k.start) * 1000 + 0.5) % math.floor(list[i].loop * 1000 + 0.5)) / 1000
end
-- at a stop: "here" with seconds until it leaves, or "coming" with seconds until it arrives
local function timeAt(stop, loop, p)
    local come, go = stop[6], stop[7]
    local into = (p - come) % loop
    if into < go - come then return "here", (go - come) - into end
    return "coming", (come - p) % loop
end
function Ferry.At(i, s, now)
    local p = phase(i, now)
    if not p then return nil end
    return timeAt(list[i].stops[s], list[i].loop, p)
end
-- the next stop after this one, for "To <place>"
function Ferry.Next(i, s)
    local stops = list[i].stops
    return stops[s % #stops + 1][1]
end

---------------------------------------------------------------- riding it

-- while aboard, the ship's path gives the moment: a stretch of the crossing we're moving along at its speed
local rideTicker, last
local lastRide = {}
local function nearStretch(seg, x, y)
    local sx, sy = seg[4] - seg[2], seg[5] - seg[3]
    local len2 = sx * sx + sy * sy
    if len2 <= 0 then return nil end
    local f = ((x - seg[2]) * sx + (y - seg[3]) * sy) / len2
    if f < 0 or f > 1 then return nil end
    local dx, dy = seg[2] + sx * f - x, seg[3] + sy * f - y
    if dx * dx + dy * dy > 22 * 22 then return nil end
    return f, math.sqrt(len2)
end
local function position()
    local x, y, _, cont = UnitPosition("player")
    if type(x) ~= "number" or type(y) ~= "number" or type(cont) ~= "number" then return end
    if secret(x) or secret(y) or secret(cont) then return end
    return x, y, cont
end
local function tick()
    if UnitOnTaxi("player") or IsSwimming() or IsFlying() then last = nil return end
    local x, y, cont = position()
    if not x then last = nil return end
    local t = GetTime()
    if last and last.cont == cont and t > last.t then
        local dx, dy, dt = x - last.x, y - last.y, t - last.t
        local moved = math.sqrt(dx * dx + dy * dy)
        if moved > 0.5 then
            for i, ship in ipairs(list) do
                if not lastRide[i] or t - lastRide[i] > 40 then
                    for _, seg in ipairs(ship.path) do
                        if seg[1] == cont then
                            local f, len = nearStretch(seg, x, y)
                            if f then
                                local speed, ours = len / seg[7], moved / dt
                                local sx, sy = (seg[4] - seg[2]) / len, (seg[5] - seg[3]) / len
                                local heading = (dx * sx + dy * sy) / moved
                                if math.abs(ours - speed) < speed * 0.4 and heading > 0.85 then
                                    lastRide[i] = t
                                    learn(i, GetServerTime() - (seg[6] + seg[7] * f), "ride")
                                    break
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    last = { x = x, y = y, cont = cont, t = t }
end
local function watchRides(want)
    if want and not rideTicker then
        rideTicker = C_Timer.NewTicker(1, function() pcall(tick) end)
    elseif not want and rideTicker then
        rideTicker:Cancel()
        rideTicker, last = nil, nil
    end
end

---------------------------------------------------------------- sharing

local NAUTICUS = "NauticSync"
local OTHER = "FTrans2"
local asked = {}
local byNauticus = {}
for i, ship in ipairs(list) do if ship.nauticus then byNauticus[ship.nauticus] = i end end

-- guild and group get our own sightings, as "ship number:start"
function share(i)
    if not sharing() or not FDJ.Comm then return end
    local k = known(i, GetServerTime())
    if not k then return end
    local text = ("%d:%d"):format(i, math.floor(k.start + 0.5))
    if IsInGuild() then FDJ.Comm.Send("ferry", text, "GUILD") end
    local group = FDJ.GroupChannel and FDJ.GroupChannel()
    if group then FDJ.Comm.Send("ferry", text, group) end
end
-- when each ship's time last went by on the guild channel
local guildHeard = {}
local function answer(channel, skipHeard)
    local now, bits = GetServerTime(), {}
    for i in ipairs(list) do
        local k = known(i, now)
        local told = skipHeard and guildHeard[i] and GetTime() - guildHeard[i] < 20
        if k and k.how ~= "heard" and not told then bits[#bits + 1] = ("%d:%d"):format(i, math.floor(k.start + 0.5)) end
    end
    if #bits > 0 then FDJ.Comm.Send("ferry", table.concat(bits, ","), channel) end
end
FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    if not on() or type(payload) ~= "string" then return end
    if kind == "ferry" then
        local now = GetServerTime()
        for a, b in payload:gmatch("(%d+):(%d+)") do
            local i, start = tonumber(a), tonumber(b)
            if channel == "GUILD" and list[i] then guildHeard[i] = GetTime() end
            -- a start in the future, or from before the restart, is ignored
            if list[i] and start and start <= now + 5 and start >= lastReset(now) - list[i].loop then learn(i, start, "heard", true) end
        end
    elseif kind == "ferryask" and sharing() then
        local key = channel or "?"
        if asked["a" .. key] and GetTime() - asked["a" .. key] < 60 then return end
        asked["a" .. key] = GetTime()
        -- a whole guild doesn't answer at once: each waits a moment, then sends only what nobody else has
        if channel == "GUILD" then
            C_Timer.After(1 + math.random() * 9, function() if sharing() then answer(channel, true) end end)
        else
            answer(channel)
        end
    end
end)

-- NauticusClassic's messages: numbers in its own base, "ship:milliseconds into the trip" pairs and a check value
local DIGITS = "0123456789ABCDEFGHIJKLMNOPQRTUVWXYZabcdefghijklmnopqrtuvwxyz!\"#$&'()*+-./;<=>?@[\\]^_`{}~"
    .. "\001\002\003\004\005\006\007\008\011\012\014\015\016\017\018\019\020\021\022\023\024\025\026\027\028\029\030\031\127"
local BASE = #DIGITS
local digitOf = {}
for n = 1, BASE do digitOf[DIGITS:byte(n)] = n - 1 end
local function readNumber(text)
    if type(text) ~= "string" or #text == 0 or #text > 8 then return nil end
    local value, place = 0, 1
    for n = 1, #text do
        local d = digitOf[text:byte(n)]
        if not d then return nil end
        value = value + d * place
        place = place * BASE
    end
    return value
end
local function writeNumber(value)
    local out = {}
    repeat
        local d = value % BASE
        out[#out + 1] = DIGITS:sub(d + 1, d + 1)
        value = (value - d) / BASE
    until value == 0
    return table.concat(out)
end
local function check(text)
    local acc, n = 1, #text
    for p = 1, n, 3 do
        local b1, b2, b3 = text:byte(p), text:byte(p + 1), text:byte(p + 2)
        acc = (acc * 8161) % 4294967279 + b1 * 16776193 + (b2 or (n - p + 256)) * 8372226 + (b3 or (n - p + 256)) * 3932164
    end
    return acc % 4294967291
end
local nauticusAsk
do
    local ids = {}
    for id in pairs(byNauticus) do if id ~= 5 then ids[#ids + 1] = id end end
    table.sort(ids)
    for n, id in ipairs(ids) do ids[n] = writeNumber(id) end
    local body = table.concat(ids, ",")
    nauticusAsk = "KWN4 4 " .. body .. " " .. writeNumber(check(body))
end
local function heardNauticus(text)
    local body, sum = text:match("^KWN4 4 ([^ ]+) ([^ ]+)$")
    if not body or readNumber(sum) ~= check(body) then return end
    local now = GetServerTime()
    local _, _, lag = (GetNetStats or function() end)()
    lag = type(lag) == "number" and lag or 0
    for a, b in body:gmatch("([^:,]+):([^:,]+)") do
        local id, ms = readNumber(a), readNumber(b)
        -- their Bravery runs a different trip from ours
        local i = id and id ~= 5 and byNauticus[id]
        if i and ms and ms < 3.2e10 then learn(i, now - ((ms + lag) / 1000) % list[i].loop, "heard", true) end
    end
end
Ferry._wire = { write = writeNumber, read = readNumber, check = check, hear = heardNauticus, ask = function() return nauticusAsk end }
-- another Forever addon's message: "A|ship|stop|arrived at|seen at"
local function heardOther(text)
    local id, stop, arrived = text:match("^A|(%d+)|(%d+)|(%d+%.?%d*)|")
    local i = byNauticus[tonumber(id)]
    local s = i and list[i].stops[tonumber(stop)]
    if s then learn(i, tonumber(arrived) - s[6], "heard", true) end
end
FDJ:On("CHAT_MSG_ADDON", function(prefix, text, channel)
    if FDJ.Quiet() then return end
    if not on() or secret(prefix) or secret(text) or secret(channel) then return end
    if prefix == NAUTICUS then pcall(heardNauticus, text)
    elseif prefix == OTHER then pcall(heardOther, text) end
end)
local function ask(channel)
    if FDJ.Quiet() then return end
    if asked[channel] and GetTime() - asked[channel] < 120 then return end
    asked[channel] = GetTime()
    if FDJ.Comm and sharing() and channel ~= "YELL" then FDJ.Comm.Send("ferryask", "", channel) end
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then pcall(C_ChatInfo.SendAddonMessage, NAUTICUS, nauticusAsk, channel) end
end

---------------------------------------------------------------- the docks

local function myFaction() return UnitFactionGroup("player") end
local function clock(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end
local function markItems(items, i, s, label)
    local stop = list[i].stops[s]
    items[#items + 1] = { text = label or list[i].name, title = true }
    items[#items + 1] = { text = "It's arriving now", onClick = function() learn(i, GetServerTime() - stop[6], "seen") end }
    items[#items + 1] = { text = "It's leaving now", onClick = function() learn(i, GetServerTime() - stop[7], "seen") end }
end

-- a dock is one pier or tower: stops of the same kind that sit side by side share one
local NEAR, JOIN, FAR = 45, 80, 400
local docks = {}
for i, ship in ipairs(list) do
    for s, stop in ipairs(ship.stops) do
        local dock
        for _, d in ipairs(docks) do
            local dx, dy = d.x - stop[4], d.y - stop[5]
            if d.cont == stop[3] and d.kind == ship.kind and d.side == ship.side and dx * dx + dy * dy < JOIN * JOIN then dock = d break end
        end
        if not dock then
            dock = { cont = stop[3], kind = ship.kind, side = ship.side, map = stop[2], place = stop[1], x = stop[4], y = stop[5], stops = {} }
            docks[#docks + 1] = dock
        end
        local n = #dock.stops
        dock.x, dock.y = (dock.x * n + stop[4]) / (n + 1), (dock.y * n + stop[5]) / (n + 1)
        dock.stops[n + 1] = { i = i, s = s }
    end
end
Ferry.Docks = docks

-- this zone, and the zone around it when in a city
local hereMaps, view = {}, {}
local function readZone()
    wipe(hereMaps)
    view.x = nil
    local map = C_Map.GetBestMapForUnit("player")
    if not map or secret(map) then return end
    hereMaps[map] = true
    local info = C_Map.GetMapInfo(map)
    if info and info.parentMapID and info.mapType and Enum.UIMapType and info.mapType > Enum.UIMapType.Zone then hereMaps[info.parentMapID] = true end
end
local function mine(dock, side) return dock.side == "both" or dock.side == side end
local function docksHere()
    local side = myFaction()
    for _, d in ipairs(docks) do
        if hereMaps[d.map] and mine(d, side) then return true end
    end
    return false
end

-- the soonest ship at a dock: "here" or "coming" with its seconds, or nil when none is timed
local function soonest(dock, now)
    local best
    for _, e in ipairs(dock.stops) do
        local state, sec = Ferry.At(e.i, e.s, now)
        if state == "here" then return "here", sec end
        if state and (not best or sec < best) then best = sec end
    end
    if best then return "coming", best end
end
Ferry.Soonest = soonest

-- our own boat and airship shapes, on a dark disc
local ICON = { boat = "fc:icon-boat", zeppelin = "fc:icon-zeppelin" }
local TINT = { boat = { 0.45, 0.78, 1 }, zeppelin = { 1, 0.72, 0.3 } }
-- the drawn ships for map pins
local SPRITE = { boat = "fc:map-ship", zeppelin = "fc:map-airship" }
local function setSprite(pin, kind)
    local file = FDJ.Glyph(SPRITE[kind] or SPRITE.boat)
    pin.icon:SetTexture(file, nil, nil, "TRILINEAR")
    pin.shade:SetTexture(file, nil, nil, "TRILINEAR")
end
local pins, shown, over = {}, 0, nil
local function leavePin(pin)
    if over ~= pin then return end
    over = nil
    if GameTooltip:IsOwned(pin) then GameTooltip:Hide() end
end
local function tip(pin)
    local dock = pin.dock
    if not dock then return end
    local now = GetServerTime()
    GameTooltip:SetOwner(pin, pin.tipSide or "ANCHOR_LEFT")
    GameTooltip:SetText(Addon.TrText(dock.place), 1, 1, 1)
    for _, e in ipairs(dock.stops) do
        local state, sec = Ferry.At(e.i, e.s, now)
        local text, c = "–", C.dim
        if state == "here" then text, c = "Leaves " .. clock(sec), sec <= 20 and C.bad or C.good
        elseif state == "coming" then text, c = clock(sec), C.amber end
        local r, g, b = RGB(C.text)
        local wr, wg, wb = RGB(c)
        GameTooltip:AddDoubleLine(Addon.Tr("To %s"):format(Ferry.Next(e.i, e.s)), Addon.TrText(text), r, g, b, wr, wg, wb)
    end
    GameTooltip:Show()
end
-- one icon, for the minimap or the world map
local function dress(pin, size)
    pin:SetSize(size, size)
    -- a soft shadow: the ship itself in black, a pixel down and right
    pin.shade = pin:CreateTexture(nil, "BACKGROUND")
    pin.shade:SetPoint("TOPLEFT", 1, -1)
    pin.shade:SetPoint("BOTTOMRIGHT", 1, -1)
    pin.shade:SetVertexColor(0, 0, 0, 0.55)
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints()
    -- docked: the ship rocks gently on the water
    pin.bob = pin:CreateAnimationGroup()
    pin.bob:SetLooping("BOUNCE")
    local a = pin.bob:CreateAnimation("Translation")
    a:SetOffset(0, 1.5)
    a:SetDuration(0.9)
    a:SetSmoothing("IN_OUT")
    pin.when = Kit.Text(pin, "tiny", C.white, "CENTER")
    pin.when:SetPoint("TOP", pin, "BOTTOM", 0, 2)
    pin.when:SetShadowColor(0, 0, 0, 1)
    pin:EnableMouse(true)
    -- not allowed in combat; a pin made then still works, it just takes the left click too
    if pin.SetPassThroughButtons and not (InCombatLockdown and InCombatLockdown()) then pcall(pin.SetPassThroughButtons, pin, "LeftButton") end
    pin:SetScript("OnEnter", function(self) over = self tip(self) end)
    pin:SetScript("OnLeave", leavePin)
    pin:SetScript("OnMouseUp", function(self, button)
        if button ~= "RightButton" or not self.dock then return end
        local items = {}
        for _, e in ipairs(self.dock.stops) do markItems(items, e.i, e.s) end
        leavePin(self)
        Kit.Menu(self, items, 170)
    end)
end
local function setDock(pin, dock)
    if pin.dock == dock then return end
    pin.dock, pin.text = dock, nil
    pin.timerW, pin.timerH = nil, nil
    setSprite(pin, dock.kind)
    pin.when:SetText("")
end

-- Keep the combined icon and countdown inside the minimap, allowing for the
-- shadow and the small movement of a docked ship. World pins use normal anchors.
local function fitPin(pin)
    local x, y = pin.mapX, pin.mapY
    if not x then return end
    local above = y < 0
    if pin.above ~= above then
        pin.above = above
        pin.when:ClearAllPoints()
        if above then pin.when:SetPoint("BOTTOM", pin, "TOP", 0, -2)
        else pin.when:SetPoint("TOP", pin, "BOTTOM", 0, 2) end
    end
    local half = math.max(0, (pin.timerH or 0) - 2) / 2
    local w = math.max(pin:GetWidth(), pin.timerW or 0) / 2 + 2
    local h = pin:GetHeight() / 2 + half + 3
    local shift = above and half or -half
    local mw, mh = Minimap:GetWidth() / 2, Minimap:GetHeight() / 2
    y = y + shift
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local mx, my = math.max(0, mw - w), math.max(0, mh - h)
        x, y = math.max(-mx, math.min(mx, x)), math.max(-my, math.min(my, y))
    else
        -- Move along the radius only as far as the outermost corner requires.
        local radius = math.min(mw, mh)
        local a, b = x*x + y*y, math.abs(x)*w + math.abs(y)*h
        local c = w*w + h*h - radius*radius
        if a > 0 and a + 2*b + c > 0 then
            local k = c >= 0 and 0 or -c / (math.sqrt(b*b - a*c) + b)
            x, y = x*k, y*k
        end
    end
    y = y - shift
    if x ~= pin.fitX or y ~= pin.fitY then
        pin.fitX, pin.fitY = x, y
        pin:ClearAllPoints()
        pin:SetPoint("CENTER", Minimap, "CENTER", x, y)
    end
end

local function setWhen(pin, now)
    local state, sec = soonest(pin.dock, now)
    local text = ""
    if state == "here" then text = FDJ.Paint(C.good, "Now")
    elseif state == "coming" then text = clock(sec) end
    if pin.text ~= text then
        pin.text = text
        pin.when:SetText(text)
        if pin.mapX then
            pin.timerW = text ~= "" and pin.when:GetStringWidth() or 0
            pin.timerH = text ~= "" and pin.when:GetStringHeight() or 0
            fitPin(pin)
        end
    end
    local docked = state == "here"
    if docked and not pin.bob:IsPlaying() then pin.bob:Play() elseif not docked and pin.bob:IsPlaying() then pin.bob:Stop() end
end
local function newPin()
    local pin = CreateFrame("Frame", nil, Minimap)
    pin:SetFrameLevel(Minimap:GetFrameLevel() + 5)
    dress(pin, 28)
    pin:Hide()
    return pin
end
local function hidePins(from)
    for n = from, #pins do
        leavePin(pins[n])
        if pins[n]:IsShown() then pins[n]:Hide() end
    end
end

-- the same docks on the world map: zone maps with their countdowns, continent maps with the icons alone
local worldPins, worldTicker, worldOn
local spots = {}
local function spotOn(dock, mapID)
    local key = mapID .. ":" .. dock.cont .. ":" .. dock.x .. ":" .. dock.y
    local spot = spots[key]
    if spot == nil then
        spot = false
        if C_Map.GetMapPosFromWorldPos and CreateVector2D then
            local ok, got, pos = pcall(C_Map.GetMapPosFromWorldPos, dock.cont, CreateVector2D(dock.x, dock.y), mapID)
            local x, y
            if ok and got == mapID and pos then x, y = FDJ.XY(pos) end
            if x and x > 0.01 and x < 0.99 and y > 0.01 and y < 0.99 then spot = { x, y } end
        end
        spots[key] = spot
    end
    return spot
end
local function paintWorld()
    if not worldPins then return end
    local now = GetServerTime()
    for _, pin in ipairs(worldPins.used) do
        if pin.timed then setWhen(pin, now) end
    end
end
local function stopWorld()
    if over and over.tipSide then leavePin(over) end
    if worldTicker then worldTicker:Cancel() end
    worldTicker = nil
end
local function drawWorld(mapID)
    local WL = FDJ.WorldLayer
    local layer = WL and WL.Layer and WL.Layer()
    if not (layer and WL.Place) then return 0 end
    if not worldPins then
        worldPins = Kit.Pool(function()
            local pin = FDJ.NewFrame("Frame", nil, layer)
            pin:SetFrameLevel(layer:GetFrameLevel() + 6)
            dress(pin, 36)
            pin.tipSide = "ANCHOR_RIGHT"
            return pin
        end)
    end
    if over and over.tipSide then leavePin(over) end
    worldPins:Reset()
    local info = on() and mapID and not secret(mapID) and C_Map.GetMapInfo(mapID)
    local kind = info and info.mapType
    local zone, continent = Enum.UIMapType and Enum.UIMapType.Zone or 3, Enum.UIMapType and Enum.UIMapType.Continent or 2
    if not kind or kind < continent then stopWorld() return 0 end
    local side, n = myFaction(), 0
    for _, d in ipairs(docks) do
        local spot = mine(d, side) and spotOn(d, mapID)
        if spot then
            n = n + 1
            local pin = worldPins:Get()
            setDock(pin, d)
            pin.timed = kind >= zone
            pin:SetSize(pin.timed and 36 or 26, pin.timed and 36 or 26)
            if not pin.timed and pin.text ~= "" then
                pin.text = ""
                pin.when:SetText("")
            end
            if not pin.timed and pin.bob:IsPlaying() then pin.bob:Stop() end
            WL.Place(pin, spot[1], spot[2])
        end
    end
    if n == 0 then stopWorld() return 0 end
    paintWorld()
    if not worldTicker then
        worldTicker = C_Timer.NewTicker(0.5, function()
            if not (WorldMapFrame and WorldMapFrame:IsVisible()) then stopWorld() return end
            pcall(paintWorld)
            if over and over.dock and over.tipSide then pcall(tip, over) end
        end)
    end
    if not worldOn and WorldMapFrame and FDJ.WatchFrame then
        worldOn = true
        FDJ.WatchFrame(WorldMapFrame, nil, stopWorld)
    end
    return n
end
Ferry._world = drawWorld
FDJ:On("FDJ_WORLD_REFRESH", function(mapID) pcall(drawWorld, mapID) end)

-- the countdown under each icon; nothing when the dock isn't timed
local function paint()
    local now = GetServerTime()
    for n = 1, shown do setWhen(pins[n], now) end
    if over and over.dock and not over.tipSide then tip(over) end
end
function Ferry.Refresh()
    if shown > 0 then pcall(paint) end
    if worldTicker then pcall(paintWorld) end
end

-- places the icons, and watches for a ride from the moment you step onto a pier until the crossing is over
local armed, stale = nil, "zone"
local function place()
    local Way = FDJ.Way
    local enabled = on() and not IsInInstance()
    local x, y, cont
    if enabled then x, y, cont = position() end
    if not x then
        view.x = nil
        if not enabled then armed = nil end
        shown = 0
        hidePins(1)
        watchRides(armed and GetTime() < armed or false)
        return
    end
    local side, n, near = myFaction(), 0, false
    local radius, facing
    if Minimap and Way and Way.MinimapView then radius, facing = Way.MinimapView(stale) end
    local w, h
    if radius then w, h = Minimap:GetWidth(), Minimap:GetHeight() end
    if not stale and x == view.x and y == view.y and cont == view.cont and side == view.side
        and radius == view.radius and facing == view.facing and w == view.w and h == view.h then return end
    stale = nil
    for _, d in ipairs(docks) do
        if d.cont == cont and mine(d, side) then
            local east, south = y - d.y, x - d.x
            local far2 = east * east + south * south
            if radius and (hereMaps[d.map] or far2 < FAR * FAR) then
                n = n + 1
                local pin = pins[n] or newPin()
                pins[n] = pin
                setDock(pin, d)
                local edge
                pin.mapX, pin.mapY, edge = Way.MinimapOffset(east, south, radius, facing)
                fitPin(pin)
                local alpha = edge and 0.75 or 1
                if pin.opacity ~= alpha then pin:SetAlpha(alpha) pin.opacity = alpha end
                if not pin:IsShown() then pin:Show() end
            end
            if far2 < (NEAR + JOIN) * (NEAR + JOIN) then
                for _, e in ipairs(d.stops) do
                    local stop = list[e.i].stops[e.s]
                    local dx, dy = x - stop[4], y - stop[5]
                    if dx * dx + dy * dy < NEAR * NEAR then near = true end
                end
            end
        end
    end
    view.x, view.y, view.cont, view.side = x, y, cont, side
    view.radius, view.facing, view.w, view.h = radius, facing, w, h
    local fresh = n ~= shown
    shown = n
    hidePins(n + 1)
    -- long enough for the longest round trip
    if near then armed = GetTime() + 600 end
    watchRides(armed and GetTime() < armed or false)
    return fresh
end
Ferry._place = function() place() return shown, rideTicker ~= nil end

local driver, look
function Ferry.Stop()
    if look then look:Cancel() look = nil end
    if driver then driver:Hide() end
    armed, view.x, shown = nil, nil, 0
    hidePins(1)
    watchRides(false)
    if not on() then
        stopWorld()
        if worldPins then worldPins:Reset() end
    end
end
local function start()
    if not on() or IsInInstance() then
        Ferry.Stop()
        return
    end
    readZone()
    stale = "zone"
    if not driver then
        driver = CreateFrame("Frame")
        driver:Hide()
        local acc, text, shape = 1, 1, 0
        driver:SetScript("OnUpdate", function(self, dt)
            acc, text, shape = acc + dt, text + dt, shape + dt
            if acc < 0.1 then return end
            acc = 0
            if shape > 2 then shape, stale = 0, stale or true end
            local ok, fresh = pcall(place)
            if shown == 0 then self:Hide() return end
            if text >= 0.5 or (ok and fresh) then
                text = 0
                pcall(paint)
            end
        end)
    end
    if not look then
        look = C_Timer.NewTicker(1, function()
            if driver:IsShown() then return end
            stale = stale or true
            pcall(place)
            if shown > 0 then pcall(paint) driver:Show() end
        end)
    end
    if FDJ.WorldLayer and FDJ.WorldLayer.Refresh and WorldMapFrame and WorldMapFrame:IsVisible() then pcall(FDJ.WorldLayer.Refresh) end
    pcall(place)
    pcall(paint)
    if shown > 0 then driver:Show() end
    -- in a zone with a dock, ask the guild, group and anyone nearby who has a time
    if docksHere() then
        if IsInGuild() then ask("GUILD") end
        local group = FDJ.GroupChannel and FDJ.GroupChannel()
        if group then ask(group) end
        if not IsInInstance() then ask("YELL") end
    end
end
FDJ:On("PLAYER_LOGIN", function()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, NAUTICUS)
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, OTHER)
    end
    -- the old floating board's saved spot
    if FDJ.db and FDJ.db.window then FDJ.db.window.ferryBoard = nil end
end)
local function entered(delay)
    if IsInInstance() then Ferry.Stop() return end
    C_Timer.After(delay, function() pcall(start) end)
end
FDJ:On("PLAYER_ENTERING_WORLD", function() entered(2) end)
FDJ:On("ZONE_CHANGED_NEW_AREA", function() entered(1) end)
FDJ:On("ZONE_CHANGED", function() pcall(readZone) end)
FDJ:On("ZONE_CHANGED_INDOORS", function() stale = "zone" end)
FDJ:On("FDJ_OPTION", function(key)
    if key == "ferryTimes" or key == "ferryShare" then pcall(start) end
end)

---------------------------------------------------------------- the Exploration tab

function Addon.CreateFerryPage(page)
    FDJ.SyncTheme()
    local view = CreateFrame("Frame", nil, page)
    view:SetPoint("TOPLEFT", 0, -54)
    view:SetPoint("BOTTOMRIGHT", 0, 0)
    local times = Kit.Check(view, "Show boats and zeppelins on the map and minimap", function() return FDJ:Option("ferryTimes") and true or false end,
        function(v) FDJ:SetOption("ferryTimes", v and true or false) end)
    times:SetPoint("TOPLEFT", 4, -3)
    local shareBox = Kit.Check(view, "Share times with my guild and group", function() return FDJ:Option("ferryShare") and true or false end,
        function(v) FDJ:SetOption("ferryShare", v and true or false) end)
    if Addon.Search then
        Addon.Search.Note(times, "Show boats and zeppelins on the map and minimap")
        Addon.Search.Note(shareBox, "Share times with my guild and group")
    end
    local head = CreateFrame("Frame", nil, view)
    head:SetPoint("RIGHT", -10, 0)
    head:SetHeight(30)
    Kit.Fill(head, C.panel, 0.86)
    Kit.Line(head, "BOTTOM", C.borderDim, 0.75)
    local routeTitle = Kit.Text(head, "tiny", C.muted)
    routeTitle:SetPoint("LEFT", 44, 0)
    routeTitle:SetText("Route")
    local stopTitle = Kit.Text(head, "tiny", C.muted)
    stopTitle:SetText("Location")
    local stateTitle = Kit.Text(head, "tiny", C.muted, "RIGHT")
    stateTitle:SetText("Status")
    local timeTitle = Kit.Text(head, "tiny", C.muted, "RIGHT")
    timeTitle:SetPoint("RIGHT", -38, 0)
    timeTitle:SetText("Time")
    local scroll = Kit.Scroller(view)
    scroll:SetPoint("TOPLEFT", head, "BOTTOMLEFT")
    scroll:SetPoint("BOTTOMRIGHT")
    local rows = {}
    local function chooseDock(self)
        local items = {}
        for s, stop in ipairs(self.ship.stops) do markItems(items, self.i, s, Addon.Tr(stop[1])) end
        Kit.Menu(self, items, 208)
    end
    local function makeRow(i, ship)
        local row = Kit.Row(scroll.content, 52)
        row.i, row.ship = i, ship
        row.icon = Kit.Glyph(row, ICON[ship.kind] or ICON.boat, 20, TINT[ship.kind] or TINT.boat)
        row.icon:SetPoint("LEFT", 12, 0)
        row.name = Kit.Text(row, "normal", C.white)
        row.name:SetWordWrap(true)
        row.name:SetText(ship.name)
        row.route = Kit.Text(row, "tiny", C.muted)
        row.route:SetWordWrap(true)
        row.route:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
        local places = {}
        for n, st in ipairs(ship.stops) do places[n] = Addon.Tr(st[1]) end
        row.route:SetText(table.concat(places, FDJ.Paint("dim", "   ·   ")))
        row.place = Kit.Text(row, "small", C.text)
        row.place:SetWordWrap(true)
        row.state = Kit.Text(row, "small", C.muted, "RIGHT")
        row.time = Kit.Text(row, 14, C.white, "RIGHT")
        row.time:SetPoint("RIGHT", -38, 0)
        row.menu = Kit.Glyph(row, "fc:icon-chevron-down", 12, C.muted)
        row.menu:SetPoint("RIGHT", -10, 0)
        row:SetScript("OnClick", chooseDock)
        return row
    end
    local side = myFaction()
    for i, ship in ipairs(list) do
        if ship.side == "both" or ship.side == side then rows[#rows + 1] = makeRow(i, ship) end
    end
    local function layout()
        local width = math.max(420, view:GetWidth() - 10)
        shareBox:ClearAllPoints()
        local wrap = times:GetWidth() + shareBox:GetWidth() + 40 > width
        if wrap then shareBox:SetPoint("TOPLEFT", times, "BOTTOMLEFT", 0, -6)
        else shareBox:SetPoint("LEFT", times, "RIGHT", 32, 0) end
        head:SetPoint("TOPLEFT", 0, wrap and -66 or -38)
        local stateW = math.max(88, Addon.UIKit.TextWidth("Departs", 12), Addon.UIKit.TextWidth("Arrives", 12), Addon.UIKit.TextWidth("Not timed", 12))
        local left = math.max(190, math.min(math.floor(width * 0.51), width - 122 - stateW - 142))
        stopTitle:SetPoint("LEFT", left, 0)
        stateTitle:SetPoint("RIGHT", -122, 0)
        local y = 0
        for n, r in ipairs(rows) do
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetWidth(width)
            r.name:SetWidth(left - 56)
            r.route:SetWidth(left - 56)
            local lines = math.ceil(r.name:GetStringHeight() + r.route:GetStringHeight()) + 5
            local h = math.max(54, lines + 20)
            r:SetHeight(h)
            r.name:SetPoint("TOPLEFT", 44, -math.floor((h - lines) / 2))
            r.place:SetPoint("LEFT", left, 0)
            r.place:SetWidth(math.max(80, width - left - 140 - stateW))
            r.state:SetPoint("RIGHT", -122, 0)
            y = y + h
        end
        scroll:SetContentHeight(y)
    end
    local function timing(r, now)
        local p = phase(r.i, now)
        if not p then return nil end
        local best, which
        for n, stop in ipairs(r.ship.stops) do
            local state, sec = timeAt(stop, r.ship.loop, p)
            if state == "here" then return n, true, sec end
            if not best or sec < best then best, which = sec, n end
        end
        return which, false, best
    end
    local function tick()
        local now = GetServerTime()
        for _, r in ipairs(rows) do
            local stop, here, sec = timing(r, now)
            if r.stop ~= stop or r.here ~= here or not r.ready then
                r.stop, r.here, r.ready = stop, here, true
                r.place:SetText(stop and Addon.Tr(r.ship.stops[stop][1]) or "")
                r.state:SetText(stop and (here and "Departs" or "Arrives") or "Not timed")
                r.time:SetTone(stop and (here and C.good or C.amber) or C.dim)
            end
            r.time:SetText(sec and clock(sec) or "-")
        end
    end
    local function paintList()
        if not view:IsVisible() then return end
        times:Sync()
        shareBox:Sync()
        layout()
        tick()
    end
    local t = 0
    view:SetScript("OnUpdate", function(_, dt)
        t = t + dt
        if t < 1 then return end
        t = 0
        tick()
    end)
    view:SetScript("OnShow", paintList)
    view:SetScript("OnSizeChanged", paintList)
    Kit.OnRepaint(paintList)
    paintList()
end
