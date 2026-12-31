local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Broadside: a sea battle on two 10 by 10 charts. Hide five ships, then take turns firing at the
-- other side's waters. Play the computer (three strengths) or a friend over whispers.
-- You sail your own faction's fleet (Horde or Alliance); the other side sails theirs.
--
-- With a friend nobody ever sends their ship positions during the game. Each side first sends a
-- fingerprint of its layout, answers every shot with miss / hit / sunk, and shows the layout at the
-- end so the other side can check the fingerprint and every answer. If something doesn't add up the
-- game doesn't count.
--
-- On the wire (Games.Duel kind "BS"):
--   P~id~fingerprint          my fleet is placed (sent once)
--   M~id~n~F<cells>           fire: cells are two digits each (00 to 99), joined by "."
--   M~id~n~R<answers>         the answer to that: "07m" miss, "07h" hit, "07s3" + col row h|v when ship 3 sinks
--   V~id~layout~salt          after the end: my layout and the salt that went into the fingerprint
--   N~id                      something didn't add up on my side: this game doesn't count
--   T~id~H|A                  which fleet I sail, Horde or Alliance (only changes what you see)
local BS = {}
Games.Broadside = BS

local MEDIA = Games.Media
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local floor, max, min, sin, pi = math.floor, math.max, math.min, math.sin, math.pi

local N = 10
local SHIPS = {
    { len = 5, art = "5" },
    { len = 4, art = "4" },
    { len = 3, art = "3a" },
    { len = 3, art = "3b" },
    { len = 2, art = "2" },
}
-- the same five sizes for both factions, each with its own ships and art (media/bs-h*, bs-a*)
local FLEETS = {
    Horde = { art = "bs-h", label = "Horde fleet", stolen = "Stolen Horde fleet", wire = "H",
        names = { "Juggernaut", "Zeppelin", "Destroyer", "War Barge", "Giant Turtle" } },
    Alliance = { art = "bs-a", label = "Alliance fleet", stolen = "Stolen Alliance fleet", wire = "A",
        names = { "Battleship", "Gunship", "Frigate", "Submarine", "Gryphon Rider" } },
}
local LEVELS = { { "easy", "Swabby" }, { "medium", "Captain" }, { "hard", "Fleet Master" } }
local LEVEL_NAME = { easy = "Bloodsail Swabby", medium = "Captain Stillwater", hard = "Fleet Master Firallon" }
local GOLD, RED = Games.Gold, Games.SoftRed
local SOFT = { 0.78, 0.80, 0.84 }
local HELP = {
    "Hide your ships, then sink theirs.",
    "Drag ships into place. Right-click to turn one.",
    "Left-click to fire. In Salvo, pick targets then press Fire.",
    "Right-click an empty square to add or remove a private marker.",
}

local D            -- the two-player session helper
local win          -- the window, built on first open
local games = {}   -- games.solo and games.duel
local view         -- the game on screen (games[tab])
local tab = "solo"
local snd

local function num(n) return ("%d"):format(n) end
local function sfx(what) if snd then snd.Play(what) end end

local function store()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.broadside = FojjiCoreDB.broadside or {}
    local s = FojjiCoreDB.broadside
    if s.level ~= "easy" and s.level ~= "hard" then s.level = "medium" end
    s.stats = s.stats or {}
    return s
end
local function tally(key)
    local st = store().stats
    st[key] = st[key] or { w = 0, l = 0 }
    return st[key]
end

-- Which fleet each side sails. Yours follows your faction. A friend's follows theirs once they
-- have said so; until then, and against the computer, the other side sails the other faction's.
local myFleet
local function mineFleet()
    if not myFleet then
        local faction = UnitFactionGroup and UnitFactionGroup("player")
        myFleet = faction == "Horde" and "Horde" or "Alliance"
    end
    return myFleet
end
local function fleetKey(g, who)
    local mine = mineFleet()
    if who == "me" then return mine end
    if g and g.mode == "duel" and FLEETS[g.foeFleet] then return g.foeFleet end
    return mine == "Horde" and "Alliance" or "Horde"
end
local function shipArt(key, i) return MEDIA .. FLEETS[key].art .. SHIPS[i].art end
local function shipName(g, who, i) return FLEETS[fleetKey(g, who)].names[i] end

---------------------------------------------------------------- rules

local function cellAt(c, r) return (r - 1) * N + c end
local function colOf(cell) return (cell - 1) % N + 1 end
local function rowOf(cell) return floor((cell - 1) / N) + 1 end
local function inside(c, r) return c >= 1 and c <= N and r >= 1 and r <= N end

-- the cell under piece k (0 = stern) of a ship whose stern is at c, r
local function piece(c, r, v, k)
    if v then return cellAt(c, r + k) end
    return cellAt(c + k, r)
end
local function fits(i, c, r, v)
    local len = SHIPS[i].len
    if type(c) ~= "number" or type(r) ~= "number" or c < 1 or r < 1 or c ~= floor(c) or r ~= floor(r) then return false end
    if v then return c <= N and r + len - 1 <= N end
    return r <= N and c + len - 1 <= N
end
local function emptyFleet()
    local f = {}
    for i = 1, #SHIPS do f[i] = { v = false } end
    return f
end
local function copyFleet(fleet)
    local f = {}
    for i = 1, #SHIPS do f[i] = { c = fleet[i].c, r = fleet[i].r, v = fleet[i].v and true or false } end
    return f
end
local function gridOf(fleet)
    local g = {}
    for i, s in ipairs(fleet) do
        if s.c then
            for k = 0, SHIPS[i].len - 1 do g[piece(s.c, s.r, s.v, k)] = i end
        end
    end
    return g
end
local taken = {}
-- ships may sit side by side, but never on top of each other
local function canPlace(fleet, i, c, r, v)
    if not fits(i, c, r, v) then return false end
    wipe(taken)
    for j, s in ipairs(fleet) do
        if j ~= i and s.c then
            for k = 0, SHIPS[j].len - 1 do taken[piece(s.c, s.r, s.v, k)] = true end
        end
    end
    for k = 0, SHIPS[i].len - 1 do
        if taken[piece(c, r, v, k)] then return false end
    end
    return true
end
local function complete(fleet)
    for i = 1, #SHIPS do
        if not (fleet[i] and fleet[i].c) then return false end
    end
    return true
end
local function scatter(rnd)
    rnd = rnd or math.random
    local fleet = emptyFleet()
    for i = 1, #SHIPS do
        local s = fleet[i]
        for _ = 1, 2000 do
            local v = rnd(1, 2) == 1
            local c, r = rnd(1, N), rnd(1, N)
            if canPlace(fleet, i, c, r, v) then
                s.c, s.r, s.v = c, r, v
                break
            end
        end
        if not s.c then return scatter(rnd) end
    end
    return fleet
end

-- a layout as text: three characters a ship (column, row, h or v), ships in order
local function encode(fleet)
    local out = {}
    for i = 1, #SHIPS do
        local s = fleet[i]
        out[i] = num(s.c - 1) .. num(s.r - 1) .. (s.v and "v" or "h")
    end
    return table.concat(out)
end
local function decode(text)
    if type(text) ~= "string" or #text ~= #SHIPS * 3 then return nil end
    local fleet = emptyFleet()
    for i = 1, #SHIPS do
        local c, r, o = text:sub(i * 3 - 2, i * 3):match("^(%d)(%d)([hv])$")
        if not c then return nil end
        c, r = tonumber(c) + 1, tonumber(r) + 1
        if not canPlace(fleet, i, c, r, o == "v") then return nil end
        fleet[i].c, fleet[i].r, fleet[i].v = c, r, o == "v"
    end
    return fleet
end

-- the fingerprint: two 32-bit running sums stirred together, as 16 hex digits
local TWO32 = 4294967296
local function bxor(a, b) return bit.bxor(a, b) % TWO32 end
local function times(h, p)
    local lo = h % 65536
    local hi = (h - lo) / 65536
    return ((hi * p) % 65536 * 65536 + lo * p) % TWO32
end
local function hex8(h) return ("%04x%04x"):format(floor(h / 65536), h % 65536) end
local function fingerprint(text)
    local a, b = 2166136261, 3339675911
    for round = 1, 2 do
        for i = 1, #text do
            local ch = text:byte(i)
            a = times(bxor(a, ch), 16777619)
            b = times(bxor(b, (ch * 7 + i * 131 + round) % 256), 2246822519)
            b = bxor(b, floor(a / 8192))
        end
        a = bxor(a, floor(b / 32))
    end
    return hex8(a) .. hex8(b)
end
local function commitOf(layout, salt, id) return fingerprint(layout .. "/" .. salt .. "/" .. tostring(id)) end
local SALT = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
local function newSalt()
    local out = {}
    for i = 1, 14 do
        local k = math.random(1, #SALT)
        out[i] = SALT:sub(k, k)
    end
    return table.concat(out)
end

-- One side of the battle: a fleet (unknown for a friend's side until the end) and the shots that
-- have landed in its waters. shots[cell] = "m" miss, "h" hit, "s" part of a sunk ship.
local function newSide(fleet)
    return { fleet = fleet, grid = fleet and gridOf(fleet) or nil, shots = {}, seen = {}, log = {},
        hitsOn = { 0, 0, 0, 0, 0 }, sunk = {}, sunkAt = {}, sunkSeen = {}, left = #SHIPS, taken = 0, hits = 0 }
end
local function sink(side, idx, c, r, v)
    side.sunk[idx] = { c = c, r = r, v = v and true or false }
    side.left = side.left - 1
    for k = 0, SHIPS[idx].len - 1 do
        local cell = piece(c, r, v, k)
        side.shots[cell] = "s"
        side.sunkAt[cell] = idx
    end
end
-- a shot lands on a side whose fleet we know -> "m" | "h" | "s", ship number
local function receive(side, cell)
    if side.shots[cell] or not side.grid then return nil end
    local idx = side.grid[cell]
    side.log[#side.log + 1] = cell
    side.taken = side.taken + 1
    if not idx then
        side.shots[cell] = "m"
        return "m"
    end
    side.hits = side.hits + 1
    side.hitsOn[idx] = side.hitsOn[idx] + 1
    side.shots[cell] = "h"
    if side.hitsOn[idx] >= SHIPS[idx].len then
        local s = side.fleet[idx]
        sink(side, idx, s.c, s.r, s.v)
        return "s", idx
    end
    return "h", idx
end
-- the other player told us what our shot did -> false if the answer can't be true
local function mark(side, cell, res, idx, c, r, v)
    if side.shots[cell] then return false end
    if res == "s" then
        if not idx or side.sunk[idx] or not fits(idx, c, r, v) then return false end
        local found = false
        for k = 0, SHIPS[idx].len - 1 do
            local at = piece(c, r, v, k)
            if at == cell then found = true elseif side.shots[at] ~= "h" then return false end
        end
        if not found then return false end
    elseif res ~= "m" and res ~= "h" then
        return false
    end
    side.log[#side.log + 1] = cell
    side.taken = side.taken + 1
    side.shots[cell] = res == "m" and "m" or "h"
    if res ~= "m" then side.hits = side.hits + 1 end
    if res == "s" then sink(side, idx, c, r, v) end
    return true
end
local function two(cell) return ("%02d"):format(cell - 1) end
local function token(side, cell, res, idx)
    if res == "s" then
        local p = side.sunk[idx]
        return two(cell) .. "s" .. num(idx) .. num(p.c - 1) .. num(p.r - 1) .. (p.v and "v" or "h")
    end
    return two(cell) .. res
end
local function parseToken(tok)
    local at, res, rest = tok:match("^(%d%d)([mhs])(.*)$")
    if not at then return nil end
    local cell = tonumber(at) + 1
    if res ~= "s" then
        if rest ~= "" then return nil end
        return cell, res
    end
    local idx, c, r, o = rest:match("^([1-5])(%d)(%d)([hv])$")
    if not idx then return nil end
    return cell, "s", tonumber(idx), tonumber(c) + 1, tonumber(r) + 1, o == "v"
end
local function parseCells(text)
    local cells, seenCell = {}, {}
    for at in (text .. "."):gmatch("([^%.]*)%.") do
        if not at:match("^%d%d$") then return nil end
        local cell = tonumber(at) + 1
        if seenCell[cell] then return nil end
        seenCell[cell] = true
        cells[#cells + 1] = cell
    end
    if #cells == 0 then return nil end
    return cells
end
local function joinCells(cells)
    local out = {}
    for i, cell in ipairs(cells) do out[i] = two(cell) end
    return table.concat(out, ".")
end
-- every shot on a side, in order, in the same form as the answers (used to save and resume)
local function history(side)
    if not side then return "" end
    local out, count = {}, { 0, 0, 0, 0, 0 }
    for i, cell in ipairs(side.log) do
        local m = side.shots[cell]
        if m == "m" then
            out[i] = two(cell) .. "m"
        else
            local idx = side.sunkAt[cell]
            if idx then count[idx] = count[idx] + 1 end
            if idx and count[idx] == SHIPS[idx].len then out[i] = token(side, cell, "s", idx) else out[i] = two(cell) .. "h" end
        end
    end
    return table.concat(out, ".")
end

---------------------------------------------------------------- the computer's gunnery

local DC, DR = { 1, -1, 0, 0 }, { 0, 0, 1, -1 }
local weight, cands = {}, {}

-- How many ways the ships still afloat could lie across each open square, given everything seen
-- so far. Ways that run through a hit that hasn't sunk anything yet count for far more.
-- Returns true if there is such a hit on the chart.
local function density(side, blocked, only)
    local wounded = false
    for cell = 1, N * N do
        weight[cell] = 0
        if side.shots[cell] == "h" then wounded = true end
    end
    for i = 1, #SHIPS do
        if (not only or only == i) and not side.sunk[i] then
            local len = SHIPS[i].len
            for o = 0, 1 do
                local v = o == 1
                local maxC, maxR = v and N or N - len + 1, v and N - len + 1 or N
                for r = 1, maxR do
                    for c = 1, maxC do
                        local ok, hits = true, 0
                        for k = 0, len - 1 do
                            local cell = v and cellAt(c, r + k) or cellAt(c + k, r)
                            local m = side.shots[cell]
                            if m == "h" then
                                hits = hits + 1
                            elseif m or (blocked and blocked[cell]) then
                                ok = false
                                break
                            end
                        end
                        if ok and hits < len then
                            local w = hits == 0 and 1 or 60 * hits * hits
                            for k = 0, len - 1 do
                                local cell = v and cellAt(c, r + k) or cellAt(c + k, r)
                                if not side.shots[cell] then weight[cell] = weight[cell] + w end
                            end
                        end
                    end
                end
            end
        end
    end
    return wounded
end
local function open(side, blocked, cell)
    return not side.shots[cell] and not (blocked and blocked[cell])
end
local function anyOpen(side, blocked, rnd)
    local n = 0
    for cell = 1, N * N do
        if open(side, blocked, cell) then n = n + 1 cands[n] = cell end
    end
    if n == 0 then return nil end
    return cands[rnd(1, n)]
end
-- open squares next to a hit that hasn't sunk anything yet
local function besideHits(side, blocked)
    local n = 0
    for cell = 1, N * N do
        if side.shots[cell] == "h" then
            local c, r = colOf(cell), rowOf(cell)
            for d = 1, 4 do
                local c2, r2 = c + DC[d], r + DR[d]
                if inside(c2, r2) and open(side, blocked, cellAt(c2, r2)) then n = n + 1 cands[n] = cellAt(c2, r2) end
            end
        end
    end
    return n
end
-- open squares that carry on a line of two or more such hits
local function lineEnds(side, blocked)
    local n = 0
    for cell = 1, N * N do
        if side.shots[cell] == "h" then
            local c, r = colOf(cell), rowOf(cell)
            for d = 1, 4 do
                local c2, r2 = c + DC[d], r + DR[d]
                local c0, r0 = c - DC[d], r - DR[d]
                if inside(c2, r2) and side.shots[cellAt(c2, r2)] == "h" and inside(c0, r0) and open(side, blocked, cellAt(c0, r0)) then
                    n = n + 1
                    cands[n] = cellAt(c0, r0)
                end
            end
        end
    end
    return n
end
local function smallestAfloat(side)
    local len = 5
    for i = 1, #SHIPS do
        if not side.sunk[i] and SHIPS[i].len < len then len = SHIPS[i].len end
    end
    return len
end

-- Swabby: fires anywhere, and only sometimes follows up a hit.
local function pickEasy(side, blocked, rnd)
    if rnd(1, 100) <= 50 then
        local n = besideHits(side, blocked)
        if n > 0 then return cands[rnd(1, n)] end
    end
    return anyOpen(side, blocked, rnd)
end
-- Captain: searches every other square (wide enough for the smallest ship afloat) and works along
-- a ship once it has found one.
local function pickMedium(side, blocked, rnd)
    local n = 0
    if rnd(1, 100) <= 70 then n = lineEnds(side, blocked) end
    if n == 0 then n = besideHits(side, blocked) end
    if n > 0 then return cands[rnd(1, n)] end
    local step = smallestAfloat(side)
    for cell = 1, N * N do
        if open(side, blocked, cell) and (colOf(cell) + rowOf(cell)) % step == 0 then n = n + 1 cands[n] = cell end
    end
    if n > 0 then return cands[rnd(1, n)] end
    return anyOpen(side, blocked, rnd)
end
-- Fleet Master: always fires where a ship is most likely to be.
local function pickHard(side, blocked, rnd)
    local wounded = density(side, blocked)
    local best = 0
    for cell = 1, N * N do
        if weight[cell] > best and open(side, blocked, cell) then best = weight[cell] end
    end
    if best <= 0 then return anyOpen(side, blocked, rnd) end
    -- while searching, any square close to the best will do, so the opening isn't always the same
    local floorAt = wounded and best or best * 0.93
    local n = 0
    for cell = 1, N * N do
        if weight[cell] >= floorAt and open(side, blocked, cell) then n = n + 1 cands[n] = cell end
    end
    return cands[rnd(1, n)]
end
local PICK = { easy = pickEasy, medium = pickMedium, hard = pickHard }
-- the computer's shots for one turn: never a square that was fired at before, never the same twice
local function aiShots(side, level, count, rnd)
    rnd = rnd or math.random
    local pick = PICK[level] or pickMedium
    local out, blocked = {}, nil
    for j = 1, count do
        local cell = pick(side, blocked, rnd)
        if not cell then break end
        out[j] = cell
        if count > 1 then
            blocked = blocked or {}
            blocked[cell] = true
        end
    end
    return out
end

---------------------------------------------------------------- one battle

local paintAll, paintInfo, paintShips, paintBoard, paintMark, kick, flush, openCard

local function newGame(mode)
    local st = store()
    return { mode = mode, phase = mode == "duel" and "lobby" or "place", fleet = emptyFleet(), picks = {}, npicks = 0, pins = {},
        salvo = st.salvo and true or false, level = st.level }
end
local function canArrange(g)
    return g ~= nil and (g.phase == "place" or g.phase == "lobby") and not g.ready
end
local function shotsAllowed(g, who)
    local shooter, target = g[who], g[who == "me" and "foe" or "me"]
    local n = g.salvo and shooter.left or 1
    return max(1, min(n, N * N - target.taken))
end
local function foeName(g)
    if g.mode == "solo" then return LEVEL_NAME[g.level] or LEVEL_NAME.medium end
    return g.foeName
end
local function classHex(n)
    local ok, hex = pcall(Games.ClassHex, n, true)
    return ok and type(hex) == "string" and hex or "ffffff"
end
local function paintName(g, who)
    if who == "me" then
        local n = Games.Name(FDJ.PlayerName() or "You")
        return "|cff" .. classHex(n) .. n .. "|r"
    end
    local n = foeName(g)
    if not n then return "|cffaeb3bcNo opponent yet|r" end
    if g.mode == "solo" then return "|cffffd100" .. n .. "|r" end
    return "|cff" .. classHex(n) .. n .. "|r"
end

-- things that happen a little later: cannonballs landing, the computer taking its turn
local queue, clock = {}, 0
local function schedule(delay, ev)
    ev.at = clock + delay
    local at = #queue + 1
    while at > 1 and queue[at - 1].at > ev.at do at = at - 1 end
    table.insert(queue, at, ev)
    if kick then kick() end
    return ev
end
local FLIGHT, STAGGER = 0.42, 0.15

local function reveal(side, shot)
    if not side.seen[shot.cell] then
        side.latest, side.lastResult = shot.cell, shot.res
    end
    side.seen[shot.cell] = true
    if shot.res == "s" then side.sunkSeen[shot.idx] = true end
end
local function onScreen(g) return win ~= nil and win:IsVisible() and view == g end
-- shows a volley landing on g[key]'s waters; the outcome is already settled
local function volley(g, key, shots)
    local side = g[key]
    if not onScreen(g) then
        for _, shot in ipairs(shots) do reveal(side, shot) end
        if win and view == g then paintBoard(key) paintShips() paintInfo() end
        return
    end
    for j, shot in ipairs(shots) do
        schedule((j - 1) * STAGGER, { kind = "launch", g = g, key = key, shot = shot })
        schedule((j - 1) * STAGGER + FLIGHT, { kind = "impact", g = g, key = key, shot = shot })
    end
    g.fxEnd = clock + (#shots - 1) * STAGGER + FLIGHT
end

local function count(g, won)
    if g.counted then return end
    local t = tally(g.mode == "solo" and g.level or "friend")
    if won then t.w = t.w + 1 else t.l = t.l + 1 end
    g.counted = won and "w" or "l"
end
local function uncount(g)
    if not g.counted then return end
    local t = tally(g.mode == "solo" and g.level or "friend")
    if g.counted == "w" then t.w = max(0, t.w - 1) else t.l = max(0, t.l - 1) end
    g.counted = nil
end
local function showFleet(g)
    if g.mode == "duel" and g.ready and g.layout and not g.shown and D:Session() and D:Session().id == g.sid then
        g.shown = true
        D:Send("V", g.layout, g.salt)
    end
end
local function cardSoon(g)
    if onScreen(g) then
        schedule(max(0, (g.fxEnd or clock) - clock) + 0.9, { kind = "card", g = g })
    elseif win and view == g then
        paintAll()
    end
end
-- winner: "me", "foe" or nil (called off). why: nil (all ships sunk), "resign", "leave"
local function finish(g, winner, why, mine)
    if g.phase == "over" then return end
    local fought = g.phase == "play"
    g.phase, g.winner, g.why, g.byMe, g.turn, g.pend = "over", fought and winner or nil, why, mine, nil, nil
    wipe(g.picks)
    wipe(g.pins)
    g.npicks = 0
    if g.mode == "solo" then
        count(g, winner == "me")
        if fought and winner == "me" and not why then
            local record = tally(g.level)
            local key = g.salvo and "fewestSalvo" or "fewestClassic"
            if not record[key] or g.foe.taken < record[key] then
                g.newRecord = record[key] ~= nil
                record[key] = g.foe.taken
            end
        end
    elseif fought then
        -- a loss is yours straight away; a win waits until their fleet has been checked
        if winner == "foe" or why then count(g, winner == "me") end
        if not why then D:Finish(winner == "me" and "win" or "loss") end
        if why ~= "leave" then showFleet(g) end
    end
    Games.Notify("broadside")
    cardSoon(g)
    if win and view == g then paintInfo() end
end
-- the fleets didn't match up: nobody wins
local function void(g, tell)
    if g.void then return end
    g.void = true
    uncount(g)
    if g.phase ~= "over" then
        g.phase, g.winner, g.turn, g.pend = "over", nil, nil, nil
        D:Finish("void")
    else
        g.winner = nil
    end
    if tell then D:Send("N") end
    FDJ.Print(("Broadside: something didn't add up. Your game with %s doesn't count."):format(g.foeName or "them"))
    Games.Notify("broadside")
    g.carded = nil
    cardSoon(g)
    if win and view == g then paintInfo() end
end

local function resolve(g, key, cells)
    local side, shots = g[key], {}
    for j, cell in ipairs(cells) do
        local res, idx = receive(side, cell)
        shots[j] = { cell = cell, res = res, idx = idx }
    end
    return shots
end
local function aiTurn(g)
    if g.phase ~= "play" or g.turn ~= "foe" or g.mode ~= "solo" then return end
    local cells = aiShots(g.me, g.level, shotsAllowed(g, "foe"), g.rnd)
    volley(g, "me", resolve(g, "me", cells))
    if g.me.left == 0 then
        finish(g, "foe")
    else
        g.turn = "me"
    end
    if win and view == g then paintInfo() end
end
local function fire(g, cells)
    if g.phase ~= "play" or g.turn ~= "me" or #cells < 1 or #cells > shotsAllowed(g, "me") then return false end
    local dup = {}
    for _, cell in ipairs(cells) do
        if type(cell) ~= "number" or cell < 1 or cell > N * N or cell ~= floor(cell) or g.foe.shots[cell] or dup[cell] then return false end
        dup[cell] = true
    end
    -- Pins are visible on this chart only. They never enter a volley, save or replay.
    for _, cell in ipairs(cells) do g.pins[cell] = nil end
    wipe(g.picks)
    g.npicks = 0
    if g.mode == "solo" then
        volley(g, "foe", resolve(g, "foe", cells))
        if g.foe.left == 0 then
            finish(g, "me")
        else
            g.turn = "foe"
            schedule((#cells - 1) * STAGGER + FLIGHT + 0.75, { kind = "ai", g = g })
        end
    else
        g.turn, g.pend = "wait", {}
        for _, cell in ipairs(cells) do g.pend[cell] = true end
        g.pendList = cells
        D:Move("F" .. joinCells(cells))
        Games.Notify("broadside")
    end
    if win and view == g then
        if g.mode == "duel" then paintBoard("foe") end
        paintInfo()
    end
    return true
end
-- a click on their waters: fires at once, or in salvo marks the square for the next volley
local function clickCell(cell)
    local g = view
    if not g or g.phase ~= "play" or g.turn ~= "me" or g.foe.shots[cell] then return false end
    if not g.salvo then return fire(g, { cell }) end
    if g.picks[cell] then
        local slot = g.picks[cell]
        g.picks[cell] = nil
        g.npicks = g.npicks - 1
        for other, order in pairs(g.picks) do
            if order > slot then g.picks[other] = order - 1 end
        end
    elseif g.npicks < shotsAllowed(g, "me") then
        g.npicks = g.npicks + 1
        g.picks[cell] = g.npicks
        sfx("arc-stone")
    else
        sfx("jewel-bad")
        return false
    end
    if win then paintMark("foe", cell) paintInfo() end
    return true
end
local function fireSalvo()
    local g = view
    if not g or not g.salvo or g.npicks < 1 then return false end
    local cells = {}
    for cell, order in pairs(g.picks) do cells[order] = cell end
    return fire(g, cells)
end

---------------------------------------------------------------- placing ships

local function place(g, i, c, r, v)
    if not canArrange(g) or not SHIPS[i] or not canPlace(g.fleet, i, c, r, v) then return false end
    local s = g.fleet[i]
    s.c, s.r, s.v = c, r, v and true or false
    return true
end
-- turns a placed ship on the spot, sliding it along if that's what it takes to fit
local function rotate(g, i)
    if not canArrange(g) or not SHIPS[i] then return false end
    local s = g.fleet[i]
    if not s.c then
        s.v = not s.v
        return true
    end
    local v = not s.v
    for k = 0, SHIPS[i].len - 1 do
        for sign = 1, -1, -2 do
            local c, r = s.c, s.r
            if v then r = r - k * sign else c = c - k * sign end
            if canPlace(g.fleet, i, c, r, v) then
                s.c, s.r, s.v = c, r, v
                return true
            end
        end
    end
    return false
end
local function scatterFleet(g)
    if not canArrange(g) then return false end
    g.fleet = scatter()
    return true
end
local function clearFleet(g)
    if not canArrange(g) then return false end
    g.fleet = emptyFleet()
    return true
end

local function startSolo()
    local g = games.solo
    if not g or g.phase ~= "place" or not complete(g.fleet) then return false end
    g.me = newSide(copyFleet(g.fleet))
    g.foe = newSide(scatter())
    g.phase, g.turn = "play", "me"
    sfx("chess-start")
    if win and view == g then paintAll() end
    return true
end
local function newSolo()
    local old = games.solo
    local g = newGame("solo")
    -- the last arrangement is kept so a new battle is one click away
    if old and old.fleet and complete(old.fleet) then g.fleet = copyFleet(old.fleet) end
    for i = #queue, 1, -1 do
        if queue[i].g == old then table.remove(queue, i) end
    end
    games.solo = g
    if tab == "solo" then flush() view = g end
    if win then
        if win.card then win.card:Close() end
        paintAll()
    end
    return g
end

---------------------------------------------------------------- playing a friend

local function beginDuelPlay(g, s)
    g.me = newSide(copyFleet(g.fleet))
    g.foe = newSide(nil)
    g.phase = "play"
    g.turn = s.first and "me" or "foe"
    sfx("chess-start")
end
local function ready()
    local g, s = games.duel, D:Session()
    if not (g and s and not s.over and g.phase == "place" and complete(g.fleet)) then return false end
    g.layout, g.salt = encode(g.fleet), newSalt()
    g.myCommit = commitOf(g.layout, g.salt, s.id)
    g.ready = true
    store().secret = { id = s.id, layout = g.layout, salt = g.salt }
    D:Send("P", g.myCommit)
    local function retry()
        if games.duel == g and D:Session() == s and not s.over and not g.acked and s.n == 0 then D:Send("P", g.myCommit) end
    end
    C_Timer.After(5, retry)
    C_Timer.After(12, retry)
    D:Send("T", FLEETS[mineFleet()].wire)
    if g.foeCommit then beginDuelPlay(g, s) else g.phase = "wait" end
    D:Save()
    Games.Notify("broadside")
    if win and view == g then paintAll() end
    return true
end
-- answers a volley that landed in my waters
local function answer(g, cells)
    local shots = resolve(g, "me", cells)
    local out = {}
    for j, shot in ipairs(shots) do out[j] = token(g.me, shot.cell, shot.res, shot.idx) end
    D:Move("R" .. table.concat(out, "."))
    volley(g, "me", shots)
    if g.me.left == 0 then
        finish(g, "foe")
    else
        g.turn = "me"
        if not onScreen(g) then FDJ.Print(("Broadside: %s has fired. Your turn."):format(g.foeName or "Your opponent")) end
    end
end
local function validVolley(g, cells)
    if not cells or #cells > shotsAllowed(g, "foe") then return false end
    for _, cell in ipairs(cells) do
        if g.me.shots[cell] then return false end
    end
    return true
end
local function checkFleet(g, layout, salt)
    local fleet = decode(layout)
    if not fleet or not g.foeCommit or commitOf(layout, salt or "", g.sid) ~= g.foeCommit then return false end
    local foe = g.foe
    if not foe then return true end
    local test = newSide(fleet)
    for _, cell in ipairs(foe.log) do receive(test, cell) end
    for _, cell in ipairs(foe.log) do
        if test.shots[cell] ~= foe.shots[cell] then return false end
    end
    foe.fleet, foe.grid = fleet, test.grid
    return true
end

local function showDuel()
    if not win then BS.Open() return end
    if tab ~= "friend" then win.tabs:Select("friend") end
    if not win:IsShown() then win:Show() end
    paintAll()
end
local function showDuelSoon()
    if Games.Fighting() and Games.CombatHideOn() then
        Games.AfterCombat(showDuel)
    else
        showDuel()
    end
end
local function freshDuel(s, keep)
    local g = newGame("duel")
    if s then
        g.phase, g.sid, g.foeName, g.salvo = "place", s.id, Games.Name(s.foe), s.opts == "salvo"
        local seen = store().foeFleet
        if type(seen) == "table" and seen.id == s.id and FLEETS[seen.fleet] then g.foeFleet = seen.fleet end
    end
    if keep and keep.fleet and canArrange(keep) then g.fleet = keep.fleet end
    for i = #queue, 1, -1 do
        if queue[i].g == games.duel then table.remove(queue, i) end
    end
    games.duel = g
    if tab == "friend" then view = g end
    if win and win.card and tab == "friend" then win.card:Close() end
    return g
end
local function fields(text)
    local out = {}
    for part in (text .. ";"):gmatch("([^;]*);") do out[#out + 1] = part end
    return out
end

D = Games.Duel.Make("BS", "Broadside", {
    store = "broadside",
    options = function() return store().salvo and "salvo" or "classic" end,
    describe = function(opts) return opts == "salvo" and "salvo rules" or nil end,
    onStart = function(s, resumed)
        if not resumed then
            local old = games.duel
            freshDuel(s, old and old.phase == "lobby" and old or nil)
            store().secret = nil
            store().foeFleet = nil
            D:Send("T", FLEETS[mineFleet()].wire)
        end
        showDuelSoon()
    end,
    onMove = function(s, _, data)
        local g = games.duel
        if not g or g.sid ~= s.id or g.phase ~= "play" or type(data) ~= "string" then return end
        local kind, rest = data:sub(1, 1), data:sub(2)
        if kind == "F" then
            if g.turn ~= "foe" then return end
            local cells = parseCells(rest)
            if not validVolley(g, cells) then return end
            answer(g, cells)
        elseif kind == "R" then
            if g.turn ~= "wait" or not g.pendList then return end
            local shots, j = {}, 0
            for tok in (rest .. "."):gmatch("([^%.]*)%.") do
                j = j + 1
                local cell, res, idx, c, r, v = parseToken(tok)
                if not cell or cell ~= g.pendList[j] or not mark(g.foe, cell, res, idx, c, r, v) then
                    void(g, true)
                    return
                end
                shots[j] = { cell = cell, res = res, idx = idx }
            end
            if j ~= #g.pendList then void(g, true) return end
            g.pend, g.pendList = nil, nil
            volley(g, "foe", shots)
            if g.foe.left == 0 then finish(g, "me") else g.turn = "foe" end
        end
        Games.Notify("broadside")
        if win and view == g then paintInfo() end
    end,
    onMessage = function(s, sub, rest)
        local g = games.duel
        if not g or g.sid ~= s.id then return end
        if sub == "K" then
            if g.ready and rest == g.myCommit then g.acked = true end
        elseif sub == "P" then
            if not rest:match("^%x+$") or #rest ~= 16 or g.phase == "over" then return end
            if g.foeCommit and g.foeCommit ~= rest then return end
            if (g.replies or 0) < 3 and GetTime() - (g.ackAt or -2) > 1 then
                g.replies, g.ackAt = (g.replies or 0) + 1, GetTime()
                D:Send("K", rest)
            end
            if g.foeCommit then return end
            g.foeCommit = rest
            if g.ready and g.phase == "wait" then beginDuelPlay(g, s) end
            D:Save()
            Games.Notify("broadside")
            if win and view == g then paintAll() end
        elseif sub == "V" then
            if g.checked or g.void then return end
            local layout, salt = rest:match("^([^~]*)~(.*)$")
            g.checked = true
            if checkFleet(g, layout, salt) then
                if g.winner == "me" then count(g, true) end
                if win and view == g then paintAll() end
            elseif g.foe then
                void(g, true)
            end
        elseif sub == "N" then
            void(g, false)
        elseif sub == "T" then
            local fleet = rest == "H" and "Horde" or rest == "A" and "Alliance" or nil
            if not fleet or g.foeFleet == fleet then return end
            g.foeFleet = fleet
            store().foeFleet = { id = s.id, fleet = fleet }
            if win and view == g then paintAll() end
        end
    end,
    onEnd = function(s, why, mine)
        local g = games.duel
        if not g or g.sid ~= s.id then return end
        if mine and why == "leave" then
            freshDuel(nil)
            if win and tab == "friend" then paintAll() end
            return
        end
        finish(g, mine and "foe" or "me", why, mine)
        if win and view == g then paintAll() end
    end,
    onInvite = function(_, state, name)
        local g = games.duel
        if g and g.phase == "lobby" then
            g.invite = state == "sent" and Games.Name(name) or nil
            g.note = state == "declined" and Addon.Tr("%s said no this time."):format(Games.Name(name)) or state == "expired" and Addon.Tr("%s didn't answer."):format(Games.Name(name)) or nil
        end
        if win and tab == "friend" then paintInfo() end
    end,
    onGone = function()
        if win and tab == "friend" then paintInfo() end
    end,
    -- what both players may know: the two fingerprints and every shot so far. "a" is whoever sent
    -- the challenge. My own layout stays in FojjiCoreDB.broadside.secret and is never part of this.
    snapshot = function(s)
        local g = games.duel
        if not g or g.sid ~= s.id or g.phase == "lobby" then return "" end
        local mineIs, theirs = s.host and "a" or "b", s.host and "b" or "a"
        local stage = "p"
        if g.phase == "play" then
            stage = g.turn == "me" and ("f" .. mineIs) or g.turn == "wait" and ("r" .. theirs) or ("f" .. theirs)
        end
        local a, b = g.myCommit or "", g.foeCommit or ""
        local sa, sb = history(g.me), history(g.foe)
        if not s.host then a, b, sa, sb = b, a, sb, sa end
        return table.concat({ "1", stage, a, b, sa, sb, g.pendList and joinCells(g.pendList) or "" }, ";")
    end,
    restore = function(s, text)
        local old = games.duel
        local g = freshDuel(s)
        local p = fields(text or "")
        local known = p[1] == "1" and #p >= 7
        local stage, a, b, sa, sb, pend = "p", "", "", "", "", ""
        if known then stage, a, b, sa, sb, pend = p[2], p[3], p[4], p[5], p[6], p[7] end
        if not s.host then a, b, sa, sb = b, a, sb, sa end
        local mineIs = s.host and "a" or "b"
        g.foeCommit = b:match("^%x+$") and #b == 16 and b or (old and old.sid == s.id and old.foeCommit) or nil
        local sec = store().secret
        local fleet = type(sec) == "table" and sec.id == s.id and decode(sec.layout) or nil
        if fleet then
            g.fleet, g.layout, g.salt, g.ready = fleet, sec.layout, sec.salt, true
            g.myCommit = commitOf(sec.layout, sec.salt, s.id)
            if a ~= g.myCommit then D:Send("P", g.myCommit) end
        elseif a ~= "" then
            FDJ.Print("Broadside: that game couldn't be picked up again.")
            D:Leave()
            return
        end
        if g.ready and g.foeCommit then
            g.me, g.foe, g.phase = newSide(copyFleet(g.fleet)), newSide(nil), "play"
            for tok in (sa .. "."):gmatch("([^%.]*)%.") do
                local cell = parseToken(tok)
                if cell then
                    local res, idx = receive(g.me, cell)
                    if res then reveal(g.me, { cell = cell, res = res, idx = idx }) end
                end
            end
            for tok in (sb .. "."):gmatch("([^%.]*)%.") do
                local cell, res, idx, c, r, v = parseToken(tok)
                if cell and mark(g.foe, cell, res, idx, c, r, v) then reveal(g.foe, { cell = cell, res = res, idx = idx }) end
            end
            if stage == "f" .. mineIs then
                g.turn = "me"
            elseif stage:sub(1, 1) == "f" then
                g.turn = "foe"
            elseif stage == "r" .. mineIs then
                g.turn = "foe"
                local cells = parseCells(pend)
                if validVolley(g, cells) then answer(g, cells) end
            elseif stage:sub(1, 1) == "r" then
                local cells = parseCells(pend)
                if cells then
                    g.turn, g.pend, g.pendList = "wait", {}, cells
                    for _, cell in ipairs(cells) do g.pend[cell] = true end
                else
                    g.turn = "me"
                end
            else
                g.turn = s.first and "me" or "foe"
            end
        elseif g.ready then
            g.phase = "wait"
        end
        Games.Notify("broadside")
        if win and tab == "friend" then paintAll() end
    end,
})

local function challengeNow(name)
    local g = games.duel
    if not g or g.phase ~= "lobby" then return false end
    return D:Challenge(name, store().salvo and "salvo" or "classic")
end
local function leaveDuel()
    if D:Session() then
        D:Leave()
    else
        D:Cancel()
    end
    if not games.duel or games.duel.phase ~= "lobby" then freshDuel(nil) end
    if win and tab == "friend" then paintAll() end
end

---------------------------------------------------------------- the window

local CELL, GRID = 30, 300
local WIN_W, WIN_H = 704, 546
local PLATE_Y, PLATE_H = -80, 48
local BOARD, GUT = 326, 20
local BOARD_Y = -134
local BOARD_X = { me = 20, foe = 358 }
local STRIP_Y = BOARD_Y - BOARD - 4
local DOCK_Y, DOCK_STEP = -72, 32
local SQUAD = { me = { .31, .85, .98 }, foe = { 1, .64, .31 } }

local function cellXY(key, cell)
    return BOARD_X[key] + GUT + (colOf(cell) - 0.5) * CELL, BOARD_Y - GUT - (rowOf(cell) - 0.5) * CELL
end
local function setText(fs, text)
    if fs.shownText ~= text then
        fs.shownText = text
        fs:SetText(text)
    end
end
local function shipCoords(tex, v)
    if v then tex:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0) else tex:SetTexCoord(0, 1, 0, 1) end
end
local function outline(frame, layer)
    local l = {}
    for i = 1, 4 do
        l[i] = frame:CreateTexture(nil, layer or "OVERLAY")
        l[i]:SetColorTexture(1, 1, 1, 1)
    end
    l[1]:SetPoint("TOPLEFT") l[1]:SetPoint("TOPRIGHT")
    l[2]:SetPoint("BOTTOMLEFT") l[2]:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.Edges(l[1], l[2], l[3], l[4])
    function l:Color(r, g, b, a)
        for i = 1, 4 do self[i]:SetVertexColor(r, g, b, a or 1) end
    end
    return l
end

-- effects: a small fixed set of textures, moved by the loop while something is in the air
local fx = { parts = {}, balls = {}, chips = {}, live = 0, shake = 0, shakeKey = nil, shakeAmp = 0 }
local drag = {}

local function spawn(kind, x, y, vx, vy, life, s0, s1, r, g, b, a)
    if not Games.Motion() then return end
    for _, p in ipairs(fx.parts) do
        if not p.live then
            p.live, p.t, p.life = true, 0, life
            p.x, p.y, p.vx, p.vy, p.s0, p.s1, p.a = x, y, vx, vy, s0, s1, a or 1
            p.grav = kind == "drop" and 260 or 0
            local art = kind == "ring" and (MEDIA .. "bs-ring") or kind == "flash" and (UI .. "glow-soft") or (MEDIA .. "bs-dot")
            if p.art ~= art then
                p.art = art
                p.tex:SetTexture(art)
            end
            p.tex:SetBlendMode(kind == "ring" and "BLEND" or "ADD")
            p.tex:SetVertexColor(r, g, b)
            p.tex:SetAlpha(p.a)
            p.tex:SetSize(s0, s0)
            p.tex:ClearAllPoints()
            p.tex:SetPoint("CENTER", win, "TOPLEFT", x, y)
            p.tex:Show()
            fx.live = fx.live + 1
            return p
        end
    end
end
local function burst(n, x, y, speed, life, size, r, g, b)
    if not Games.Motion() then return end
    for _ = 1, n do
        local ang, sp = math.random() * 2 * pi, speed * (0.4 + math.random() * 0.6)
        spawn("drop", x, y, math.cos(ang) * sp, sin(ang) * sp + speed * 0.5, life * (0.6 + math.random() * 0.4), size, size * 0.4, r, g, b, 1)
    end
end
local function floatText(key, x, y, text, color)
    if not Games.Motion() then return end
    for _, chip in ipairs(fx.chips) do
        if not chip.live then
            chip.text:SetText(text)
            chip.text:SetTextColor(color[1], color[2], color[3])
            chip:SetEdge(color[1], color[2], color[3], 0.9)
            local width = max(44, chip.text:GetStringWidth() + 18)
            local left = BOARD_X[key] + GUT
            x = max(left + width / 2, min(left + GRID - width / 2, x))
            local dir = y > BOARD_Y - BOARD / 2 and -1 or 1
            y = y + dir * CELL
            for i = 1, 4 do
                local busy = false
                for _, other in ipairs(fx.chips) do
                    if other.live and math.abs(other.x - x) < (other:GetWidth() + width) / 2 + 2 and math.abs(other.y - y) < CELL then
                        busy = true
                        break
                    end
                end
                if not busy then break end
                y = y + dir * CELL
            end
            chip.live, chip.t, chip.x, chip.y = true, 0, x, y
            chip:SetWidth(width)
            chip:SetAlpha(1)
            chip:ClearAllPoints()
            chip:SetPoint("CENTER", win, "TOPLEFT", x, y)
            chip:Show()
            fx.live = fx.live + 1
            return
        end
    end
end
local function launchBall(key, cell)
    for _, ball in ipairs(fx.balls) do
        if not ball.live then
            ball.live, ball.t = true, 0
            ball.x0 = key == "foe" and (BOARD_X.me + BOARD - 24) or (BOARD_X.foe + 24)
            ball.y0 = BOARD_Y - BOARD / 2
            ball.x1, ball.y1 = cellXY(key, cell)
            ball.tex:Show()
            fx.live = fx.live + 1
            return
        end
    end
end
local function shake(key, secs, amp)
    if not Games.Motion() then return end
    fx.shake, fx.shakeKey, fx.shakeAmp = secs, key, amp
end
local function settleBoard(key)
    local b = win.boards[key]
    b.panel:ClearAllPoints()
    b.panel:SetPoint("TOPLEFT", win, "TOPLEFT", BOARD_X[key], BOARD_Y)
end
local function clearFx()
    if not win then return end
    for _, p in ipairs(fx.parts) do p.live = false p.tex:Hide() end
    for _, ball in ipairs(fx.balls) do ball.live = false ball.tex:Hide() end
    for _, chip in ipairs(fx.chips) do chip.live = false chip:Hide() end
    fx.live = 0
    if fx.shake > 0 and fx.shakeKey then settleBoard(fx.shakeKey) end
    fx.shake = 0
end

local function impact(ev)
    local g, key, shot = ev.g, ev.key, ev.shot
    local side = g[key]
    reveal(side, shot)
    if view ~= g or not win then return end
    local x, y = cellXY(key, shot.cell)
    if shot.res == "m" then
        paintMark(key, shot.cell)
        spawn("ring", x, y, 0, 0, 0.55, 10, 52, 1, 1, 1, 0.95)
        burst(6, x, y, 70, 0.5, 6, 0.85, 0.95, 1)
        floatText(key, x, y, Addon.TrAs("Miss", "ship"), SOFT)
        sfx("arc-splash")
    else
        spawn("flash", x, y, 0, 0, 0.4, 30, 110, 1, 0.72, 0.3, 1)
        burst(shot.res == "s" and 16 or 9, x, y, 110, 0.6, 7, 1, 0.62, 0.2)
        if shot.res == "s" then
            paintBoard(key)
            paintShips()
            shake(key, 0.32, 3)
            spawn("ring", x, y, 0, 0, 0.8, 20, 150, 1, 0.8, 0.5, 0.9)
            local label = Addon.Tr(key == "me" and "%s lost" or "%s sunk!"):format(Addon.Tr(shipName(g, key, shot.idx)))
            floatText(key, x, y, label, key == "me" and RED or GOLD)
            sfx("arc-cannon")
        else
            paintMark(key, shot.cell)
            shake(key, 0.16, 1.5)
            floatText(key, x, y, Addon.TrAs("Hit", "ship"), key == "me" and RED or GOLD)
            sfx("arc-impact")
        end
        local t = win.boards[key].marks[shot.cell]
        if t then
            Games.Pop(t, 1.24, .21)
            if shot.res == "s" then Games.Glint(t, "fire", 51, true) end
        end
    end
    paintInfo()
end
local function run(ev)
    local g = ev.g
    if ev.kind == "ai" then
        if games.solo == g then aiTurn(g) end
    elseif ev.kind == "launch" then
        if view == g and win then
            if Games.Motion() then launchBall(ev.key, ev.shot.cell) end
            sfx("sb-launch")
        end
    elseif ev.kind == "impact" then
        impact(ev)
    elseif ev.kind == "card" then
        if view == g and g.phase == "over" and not g.carded and win and win:IsVisible() then openCard(g) end
    end
end

local dragStep
local function step(dt)
    clock = clock + dt
    while queue[1] and queue[1].at <= clock do
        run(table.remove(queue, 1))
    end
    if win then
        if fx.live > 0 then
            for _, p in ipairs(fx.parts) do
                if p.live then
                    p.t = p.t + dt
                    local k = p.t / p.life
                    if k >= 1 then
                        p.live = false
                        p.tex:Hide()
                        fx.live = fx.live - 1
                    else
                        if p.vx ~= 0 or p.vy ~= 0 then
                            p.vy = p.vy - p.grav * dt
                            p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
                            p.tex:SetPoint("CENTER", win, "TOPLEFT", p.x, p.y)
                        end
                        local s = p.s0 + (p.s1 - p.s0) * (1 - (1 - k) * (1 - k))
                        p.tex:SetSize(s, s)
                        p.tex:SetAlpha(p.a * (1 - k * k))
                    end
                end
            end
            for _, ball in ipairs(fx.balls) do
                if ball.live then
                    ball.t = ball.t + dt
                    local k = ball.t / FLIGHT
                    if k >= 1 then
                        ball.live = false
                        ball.tex:Hide()
                        fx.live = fx.live - 1
                    else
                        local arc = sin(k * pi)
                        local s = 11 + arc * 10
                        ball.tex:SetSize(s, s)
                        ball.tex:SetPoint("CENTER", win, "TOPLEFT", ball.x0 + (ball.x1 - ball.x0) * k, ball.y0 + (ball.y1 - ball.y0) * k + arc * 46)
                    end
                end
            end
            for _, chip in ipairs(fx.chips) do
                if chip.live then
                    chip.t = chip.t + dt
                    local k = chip.t / 1.2
                    if k >= 1 then
                        chip.live = false
                        chip:Hide()
                        fx.live = fx.live - 1
                    else
                        chip:SetPoint("CENTER", win, "TOPLEFT", chip.x, chip.y + k * 8)
                        chip:SetAlpha(k < 0.7 and 1 or (1 - k) / 0.3)
                    end
                end
            end
        end
        if fx.shake > 0 then
            fx.shake = fx.shake - dt
            local b = win.boards[fx.shakeKey]
            if fx.shake <= 0 then
                settleBoard(fx.shakeKey)
            else
                local amp = fx.shakeAmp * min(1, fx.shake / 0.25)
                b.panel:SetPoint("TOPLEFT", win, "TOPLEFT", BOARD_X[fx.shakeKey] + (math.random() * 2 - 1) * amp, BOARD_Y + (math.random() * 2 - 1) * amp)
            end
        end
        if drag.i then dragStep() end
        if #queue == 0 and fx.live <= 0 and fx.shake <= 0 and not drag.i and win.loop then win.loop:Stop() end
    end
end
function kick()
    if not (win and win.loop) or win.loop:On() or not win:IsVisible() then return end
    if #queue > 0 or fx.live > 0 or fx.shake > 0 or drag.i then win.loop:Start() end
end
-- everything still in the air lands at once (the window was closed or the tab changed)
function flush()
    local i = 1
    while i <= #queue do
        local ev = queue[i]
        if ev.kind == "ai" then
            i = i + 1
        else
            if ev.kind == "impact" then reveal(ev.g[ev.key], ev.shot) end
            table.remove(queue, i)
        end
    end
    clearFx()
end

---------------------------------------------------------------- painting

local function fleetOf(g)
    if g.me and g.me.fleet then return g.me.fleet end
    return g.fleet
end
local function layoutShip(b, i, c, r, v)
    local len = SHIPS[i].len
    b:ClearAllPoints()
    b:SetSize(v and CELL or len * CELL, v and len * CELL or CELL)
    b:SetPoint("TOPLEFT", win.boards.me.grid, "TOPLEFT", (c - 1) * CELL, -(r - 1) * CELL)
    shipCoords(b.tex, v)
end
function paintShips()
    if not (win and view) then return end
    local g = view
    local fleet = fleetOf(g)
    local arranging = canArrange(g)
    for i, b in ipairs(win.ships) do
        if drag.i ~= i then
            local s = fleet[i]
            if s.c then
                layoutShip(b, i, s.c, s.r, s.v)
                if arranging then
                    local label = win.setup.berths[i].coord
                    if label.c ~= s.c or label.r ~= s.r or label.v ~= s.v then
                        label.c, label.r, label.v = s.c, s.r, s.v
                        local span = SHIPS[i].len - 1
                        local x, y = s.c + (s.v and 0 or span), s.r + (s.v and span or 0)
                        setText(label, ("%s%d  –  %s%d"):format(string.char(64 + s.c), s.r, string.char(64 + x), y))
                    end
                end
                local lost = g.me and g.me.sunkSeen[i]
                if lost then b.tex:SetVertexColor(0.42, 0.34, 0.34) else b.tex:SetVertexColor(1, 1, 1) end
                b:SetAlpha(1)
                b:Show()
            elseif arranging then
                b:ClearAllPoints()
                b:SetSize(SHIPS[i].len * CELL, CELL)
                b:SetPoint("TOPLEFT", win.setup, "TOPLEFT", 10, DOCK_Y - (i - 1) * DOCK_STEP)
                shipCoords(b.tex, false)
                b.tex:SetVertexColor(1, 1, 1)
                b:SetAlpha(1)
                b:Show()
            else
                b:Hide()
            end
            b:EnableMouse(arranging)
            b:SetFrameLevel(win.shipLevel)
        end
    end
end
local function pendingImpacts(g)
    for _, ev in ipairs(queue) do
        if ev.g == g and ev.kind == "impact" then return true end
    end
    return false
end
function paintMark(key, cell)
    local g = view
    local side = g and g[key]
    local b = win.boards[key]
    local t = b.marks[cell]
    -- Only mark shots after impact. In a salvo, other targets may already be resolved internally.
    if side and side.latest == cell then
        if not b.latest then
            b.latest = b.marksFrame:CreateTexture(nil, "OVERLAY", nil, 3)
            b.latest:SetTexture(MEDIA .. "board-reticle", nil, nil, "TRILINEAR")
            b.latest:SetSize(CELL, CELL)
        end
        b.latest:ClearAllPoints()
        b.latest:SetPoint("CENTER", b.grid, "TOPLEFT", (colOf(cell) - 0.5) * CELL, -(rowOf(cell) - 0.5) * CELL)
        if side.shots[cell] == "m" then b.latest:SetVertexColor(.53, .91, 1) else b.latest:SetVertexColor(1, .71, .28) end
        b.latest:Show()
    elseif not (side and side.latest) and b.latest then b.latest:Hide() end
    local m = side and side.seen[cell] and side.shots[cell] or nil
    if m == "s" and not side.sunkSeen[side.sunkAt[cell]] then m = "h" end
    local art, size, gold
    if m == "m" then
        art, size = "bs-miss", 26
    elseif m == "h" then
        art, size = "bs-hit", 30
    elseif m == "s" then
        art, size = "bs-wreck", 28
    elseif key == "foe" and g and ((g.picks and g.picks[cell]) or (g.pend and g.pend[cell])) then
        art, size, gold = g.picks[cell] and "board-reticle" or "bs-aim", 24, true
    elseif key == "foe" and g and g.phase == "play" and g.pins[cell] then
        art, size = "bs-pin", 23
    end
    if not art then
        if t then t:Hide() end
        return
    end
    if not t then
        t = b.marksFrame:CreateTexture(nil, "OVERLAY")
        t:SetPoint("CENTER", b.grid, "TOPLEFT", (colOf(cell) - 0.5) * CELL, -(rowOf(cell) - 0.5) * CELL)
        b.marks[cell] = t
    end
    if t.art ~= art then
        t.art = art
        t:SetTexture(MEDIA .. art, nil, nil, "TRILINEAR")
        t:SetSize(size, size)
        if gold then t:SetVertexColor(GOLD[1], GOLD[2], GOLD[3]) else t:SetVertexColor(1, 1, 1) end
    end
    t:Show()
end
function paintBoard(key)
    if not (win and view) then return end
    local g = view
    for cell = 1, N * N do paintMark(key, cell) end
    if key ~= "foe" then return end
    -- their ships show once sunk, and all of them once the battle is over and their layout is known
    local foe = g.foe
    local all = g.phase == "over" and foe and foe.fleet and not pendingImpacts(g)
    for i, t in ipairs(win.boards.foe.ships) do
        local at = foe and ((foe.sunkSeen[i] and foe.sunk[i]) or (all and foe.fleet[i])) or nil
        if at and at.c then
            local len = SHIPS[i].len
            t:ClearAllPoints()
            t:SetSize(at.v and CELL or len * CELL, at.v and len * CELL or CELL)
            t:SetPoint("TOPLEFT", win.boards.foe.grid, "TOPLEFT", (at.c - 1) * CELL, -(at.r - 1) * CELL)
            shipCoords(t, at.v)
            if foe.sunk[i] then t:SetVertexColor(0.42, 0.34, 0.34) else t:SetVertexColor(1, 1, 1) end
            t:Show()
        else
            t:Hide()
        end
    end
end

local function statusLine(g)
    local foe = foeName(g) or "your opponent"
    if g.phase == "lobby" then
        if g.invite then return Addon.Tr("Waiting for %s. Place your ships while you wait."):format(g.invite) end
        return g.note or "Pick an opponent and send the challenge."
    elseif g.phase == "place" then
        if not complete(g.fleet) then return "Drag your ships into place, or press Scatter for me." end
        return g.mode == "solo" and "All set! Press Start battle." or "All set! Press Ready."
    elseif g.phase == "wait" then
        return Addon.Tr("Waiting for %s to place their ships."):format(foe)
    elseif g.phase == "play" then
        if g.turn == "me" then
            if g.salvo then
                local n = shotsAllowed(g, "me")
                return Addon.Tr("%d / %d targets   -   %s"):format(g.npicks, n, Addon.Tr(g.npicks == n and "Press Fire to launch." or "Right-click to mark."))
            end
            return "Click to fire. Right-click to mark. Shift-right-click clears all marks."
        elseif g.turn == "wait" then
            return "Shot away..."
        end
        return Addon.Tr("%s is taking aim."):format(foe)
    end
    if g.void then return "Something didn't add up. This game doesn't count." end
    if not g.winner then return "Called off before the battle began." end
    if g.winner == "me" then
        if g.why == "resign" then return Addon.Tr("%s gave up. The sea is yours."):format(foe) end
        if g.why == "leave" then return Addon.Tr("%s left the battle. The sea is yours."):format(foe) end
        return "Every enemy ship is at the bottom of the sea. Victory!"
    end
    if g.why then return "You gave up this battle." end
    return Addon.Tr("%s sank your whole fleet."):format(foe)
end
local function afloatSeen(side)
    local n = #SHIPS
    for i = 1, #SHIPS do
        if side.sunkSeen[i] then n = n - 1 end
    end
    return n
end
local function setButton(b, label, fn, enabled, primary)
    if not label then b:Hide() return end
    b:SetLabel(label)
    b:SetWidth(label == "Fire!" and 96 or 118)
    b.onPick = fn
    b:SetKind(primary and "primary" or nil)
    if b.SetEnabled then b:SetEnabled(enabled ~= false) end
    b.off = enabled == false
    b:Show()
end
local function resignNow() D:Resign() end
local function giveUp() Kit.Confirm("Give up this battle?", resignNow) end
local function cancelInvite() D:Cancel() end
local function askRematch() D:Rematch() end
local function sendChallenge()
    local name = win.setup.name:GetText() or ""
    name = name:gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then
        games.duel.note = "Type a name, or pick someone below."
        paintInfo()
        return
    end
    challengeNow(name)
end

-- each side's ships in its own fleet's art; only touched when the fleet on show changes
local function paintArt(g)
    local mine, theirs = fleetKey(g, "me"), fleetKey(g, "foe")
    if win.artMe ~= mine then
        win.artMe = mine
        for i = 1, #SHIPS do
            win.ships[i].tex:SetTexture(shipArt(mine, i), nil, nil, "TRILINEAR")
            win.strips.me.ships[i]:SetTexture(shipArt(mine, i), nil, nil, "TRILINEAR")
        end
        setText(win.plates.me.cap, FLEETS[mine].label)
    end
    if win.artFoe ~= theirs then
        win.artFoe = theirs
        for i = 1, #SHIPS do
            win.boards.foe.ships[i]:SetTexture(shipArt(theirs, i), nil, nil, "TRILINEAR")
            win.strips.foe.ships[i]:SetTexture(shipArt(theirs, i), nil, nil, "TRILINEAR")
        end
    end
    -- the Bloodsail sail whatever they could steal
    local cap = g.mode == "solo" and FLEETS[theirs].stolen or g.sid and FLEETS[theirs].label or ""
    setText(win.plates.foe.cap, cap)
end

local function fleetCaption(plate, side)
    local n = afloatSeen(side)
    local fleet = Addon.Tr("%d of %d afloat"):format(n, #SHIPS)
    if not side.latest then setText(plate.count, fleet) return end
    local coord = string.char(64 + colOf(side.latest)) .. rowOf(side.latest)
    local result = side.lastResult
    local action = Addon.TrAs(result == "m" and "Miss" or result == "s" and "Sunk" or "Hit", "ship")
    local text = ("%s %s   ·   %s"):format(coord, action, fleet)
    if plate.cap:GetStringWidth() + Addon.UIKit.TextWidth(text, 12) > BOARD - 50 then
        text = ("%s %s  ·  %d/%d"):format(coord, action, n, #SHIPS)
    end
    setText(plate.count, text)
end

function paintInfo()
    if not (win and view) then return end
    local g = view
    paintArt(g)
    local s = D:Session()
    local playing = g.phase == "play" or g.phase == "over"
    -- the two player plates and whose turn it is
    local mine, theirs = win.plates.me, win.plates.foe
    setText(mine.name, paintName(g, "me"))
    setText(theirs.name, paintName(g, "foe"))
    if g.me then
        fleetCaption(mine, g.me)
        fleetCaption(theirs, g.foe)
    else
        local placed = 0
        for i = 1, #SHIPS do
            if g.fleet[i].c then placed = placed + 1 end
        end
        setText(mine.count, g.ready and "Fleet ready" or Addon.Tr("%d of %d placed"):format(placed, #SHIPS))
        setText(theirs.count, g.mode == "duel" and g.sid and (g.foeCommit and "Fleet ready" or "Placing ships") or "")
    end
    local myTurn = g.phase == "play" and g.turn == "me"
    local theirTurn = g.phase == "play" and g.turn == "foe"
    for key, plate in pairs(win.plates) do
        local on = (key == "me" and myTurn) or (key == "foe" and theirTurn)
        if plate.countKey ~= plate.count.shownText or plate.capKey ~= plate.cap.shownText then
            plate.countKey, plate.capKey = plate.count.shownText, plate.cap.shownText
            local room = max(1, BOARD - 24 - plate.cap:GetStringWidth())
            local width = plate.count.GetUnboundedStringWidth and plate.count:GetUnboundedStringWidth() or plate.count:GetStringWidth()
            plate.count:SetWidth(min(room, (width or 0) + 18))
        end
        if plate.nameKey ~= plate.name.shownText then
            plate.nameKey = plate.name.shownText
            local size = 15
            Kit.SetFont(plate.name, size)
            while size > 10 and plate.name:GetStringWidth() + plate.tag:GetWidth() > BOARD - 30 do
                size = size - 1
                Kit.SetFont(plate.name, size)
            end
        end
        if plate.on ~= on then
            plate.on = on
            plate.tag:SetShown(on)
            plate.glow:SetShown(on)
            if on then
                plate:SetEdge(GOLD[1], GOLD[2], GOLD[3], 1)
                if Games.Motion() then plate.pulse:Play() end
            else
                plate:SetEdge(C.borderDim[1], C.borderDim[2], C.borderDim[3], 1)
                plate.pulse:Stop()
            end
        end
    end
    -- the chart you fire at lights up when it's your turn
    local target = win.boards.foe
    if target.lit ~= myTurn then
        target.lit = myTurn
        if myTurn then target.edge:Color(GOLD[1], GOLD[2], GOLD[3], 1) else target.edge:Color(SQUAD.foe[1], SQUAD.foe[2], SQUAD.foe[3], .72) end
    end
    target.panel:SetShown(playing)
    win.setup:SetShown(not playing)
    if not myTurn then win.clearSight() win.scan:Clear() end
    win.scan:Orders(g)
    -- fleet strips
    for key, strip in pairs(win.strips) do
        local side = g[key]
        strip:SetShown(playing or key == "me")
        for i, t in ipairs(strip.ships) do
            local gone = side and side.sunkSeen[i]
            if gone then t:SetVertexColor(0.36, 0.30, 0.30) else t:SetVertexColor(1, 1, 1) end
            strip.cuts[i]:SetShown(gone and true or false)
            local section = win.plates[key].hulls[i]
            local afloat = side and not gone or not side and (key == "me" and g.fleet[i].c or key == "foe" and g.foeCommit)
            local state = gone and 2 or afloat and 1 or 0
            if section.state ~= state then
                section.state = state
                if state == 2 then section:SetColorTexture(.9, .22, .16, .45)
                elseif state == 1 then section:SetColorTexture(unpack(SQUAD[key]))
                else section:SetColorTexture(.55, .65, .74, .21) end
            end
        end
    end
    -- the setup panel
    if not playing then
        local u = win.setup
        local arranging = canArrange(g)
        local lobby = g.phase == "lobby"
        setText(u.title, g.ready and "Fleet ready" or "Place your fleet")
        setText(u.hint, g.ready and Addon.Tr("The battle starts when %s is ready."):format(foeName(g) or "your opponent")
            or "Drag ships onto your waters. Right-click to turn one.")
        for i, label in ipairs(u.labels) do
            label:SetShown(arranging)
            local berth = u.berths[i]
            berth:SetShown(arranging)
            berth.coord:SetShown(arranging and g.fleet[i].c ~= nil)
            if arranging then
                local ship = g.fleet[i]
                if ship.c then
                    berth:SetColorTexture(.12, .38, .32, .26)
                else
                    berth:SetColorTexture(.19, .42, .64, .20)
                end
                local name = shipName(g, "me", i)
                setText(label, g.fleet[i].c and ("|cff8fd694" .. Addon.Tr("%s placed"):format(Addon.Tr(name)) .. "|r") or Addon.Tr("%s, %d long"):format(Addon.Tr(name), SHIPS[i].len))
            end
        end
        u.scatter:SetShown(arranging)
        u.clear:SetShown(arranging)
        u.salvo:SetShown(g.mode == "solo" or lobby)
        if u.salvo:IsShown() then u.salvo:Sync() end
        u.levels:SetShown(g.mode == "solo")
        u.levelCap:SetShown(g.mode == "solo" or (g.mode == "duel" and not lobby))
        u.name:SetShown(lobby)
        if g.mode == "solo" then
            setText(u.levelCap, "Opponent")
            if u.levels.value ~= g.level then u.levels:Select(g.level, true) end
        elseif not lobby then
            setText(u.levelCap, ("Playing %s, %s rules."):format(paintName(g, "foe"), g.salvo and "salvo" or "classic"))
        end
    end
    -- footer
    setText(win.msg, statusLine(g))
    local a, b = win.buttonA, win.buttonB
    if g.mode == "solo" then
        if g.phase == "place" then
            setButton(a, "Start battle", startSolo, complete(g.fleet), true)
            setButton(b)
        elseif g.phase == "play" then
            if g.salvo then setButton(a, "Fire!", fireSalvo, g.turn == "me" and g.npicks == shotsAllowed(g, "me"), true) else setButton(a) end
            setButton(b, "New battle", newSolo)
        else
            setButton(a, "New battle", newSolo, true, true)
            setButton(b)
        end
    elseif g.phase == "lobby" then
        if g.invite then
            setButton(a, "Cancel challenge", cancelInvite)
        else
            setButton(a, "Send challenge", sendChallenge, true, true)
        end
        setButton(b)
    elseif g.phase == "place" then
        setButton(a, "Ready", ready, complete(g.fleet), true)
        setButton(b, "Leave game", leaveDuel)
    elseif g.phase == "wait" then
        setButton(a)
        setButton(b, "Leave game", leaveDuel)
    elseif g.phase == "play" then
        if g.salvo then setButton(a, "Fire!", fireSalvo, g.turn == "me" and g.npicks == shotsAllowed(g, "me"), true) else setButton(a) end
        setButton(b, "Give up", giveUp)
    else
        local canAgain = s and s.id == g.sid and s.over and not s.gone
        if canAgain then setButton(a, "Rematch", askRematch, true, true) else setButton(a) end
        setButton(b, "Leave game", leaveDuel)
    end
    -- a hidden main button lets the second one take its place
    b:ClearAllPoints()
    if a:IsShown() then b:SetPoint("RIGHT", a, "LEFT", -8, 0) else b:SetPoint("BOTTOMRIGHT", win.foot, "BOTTOMRIGHT", -12, 9) end
end

function openCard(g)
    if not (win and win.card) then return end
    g.carded = true
    local foe = foeName(g) or "Your opponent"
    local spec = { buttons = {} }
    if g.void then
        spec.title = "No result"
        spec.lines = { "Something didn't add up.", "This game doesn't count." }
    elseif not g.winner then
        spec.title = "Game called off"
        spec.lines = { g.byMe and "You left before the battle began." or Addon.Tr("%s left before the battle began."):format(foe) }
    else
        local shots, hits = g.foe.taken, g.foe.hits
        local t = tally(g.mode == "solo" and g.level or "friend")
        local record = g.mode == "solo" and Addon.Tr("Won %d, lost %d against %s."):format(t.w, t.l, foe) or Addon.Tr("Won %d, lost %d against friends."):format(t.w, t.l)
        if g.winner == "me" then
            spec.title, spec.tone = "Victory!", "win"
            if g.why then
                spec.lines = { g.why == "resign" and Addon.Tr("%s gave up."):format(foe) or Addon.Tr("%s left the battle."):format(foe), record }
            else
                spec.big = shots .. " shots"
                spec.stars = g.me.left >= 4 and 3 or g.me.left >= 2 and 2 or 1
                spec.lines = { Addon.Tr("%d%% of your shots hit. %d of your ships afloat."):format(shots > 0 and floor(hits * 100 / shots + 0.5) or 0, g.me.left), record }
            end
            sfx("sf-win")
        else
            spec.title, spec.tone = g.why and "You gave up" or "Your fleet is sunk", "lose"
            spec.lines = { Addon.Tr(g.foe.left == 1 and "%s still had %d ship afloat." or "%s still had %d ships afloat."):format(foe, g.foe.left), record }
            sfx("sf-lose")
        end
    end
    spec.buttons[1] = { "Close" }
    if g.mode == "solo" then
        spec.buttons[2] = { "Arrange", newSolo }
        spec.buttons[3] = { "Rematch", function()
            if view ~= g or games.solo ~= g or g.phase ~= "over" then return end
            newSolo()
            startSolo()
        end }
        if g.winner and not g.why then
            local best = tally(g.level)[g.salvo and "fewestSalvo" or "fewestClassic"]
            if best then spec.lines[3] = Addon.Tr("%s best: %d shots"):format(Addon.Tr(g.salvo and "Salvo" or "Classic"), best) end
            if g.newRecord then spec.best = "Fewest shots!" end
        end
    else
        local s = D:Session()
        if s and s.id == g.sid and s.over and not s.gone and not g.void then spec.buttons[2] = { "Rematch", askRematch } end
    end
    paintBoard("foe")
    win.card:Open(spec)
end

function paintAll()
    if not (win and view) then return end
    paintShips()
    paintBoard("me")
    paintBoard("foe")
    paintInfo()
    local g = view
    if g.phase == "over" and not g.carded and not pendingImpacts(g) and win:IsVisible() then
        openCard(g)
    elseif g.phase ~= "over" and win.card and win.card:IsOpen() then
        win.card:Close()
    end
end

---------------------------------------------------------------- dragging ships

local function cursor()
    local x, y = GetCursorPosition()
    local s = win:GetEffectiveScale()
    if not s or s == 0 then s = 1 end
    return x / s, y / s
end
local function tintDrag()
    local b = win.ships[drag.i]
    if drag.c and not drag.ok then b.tex:SetVertexColor(1, 0.4, 0.36) else b.tex:SetVertexColor(1, 1, 1) end
    b:SetAlpha(drag.c and 1 or 0.85)
end
local function beginDrag(i)
    local g = view
    if not canArrange(g) or drag.i then return end
    local s, b, len = g.fleet[i], win.ships[i], SHIPS[i].len
    local x, y = cursor()
    local k
    if s.c and s.v then k = floor(((b:GetTop() or y) - y) / CELL) else k = floor((x - (b:GetLeft() or x)) / CELL) end
    drag.i, drag.k, drag.v = i, max(0, min(len - 1, k)), s.c and s.v or false
    drag.c0, drag.r0, drag.v0 = s.c, s.r, s.v
    drag.c, drag.r, drag.ok, drag.dirty = nil, nil, false, true
    s.c, s.r = nil, nil
    b:SetFrameLevel(win.shipLevel + 30)
    if GameTooltip then GameTooltip:Hide() end
    kick()
end
local function endDrag(cancel)
    local i = drag.i
    if not i then return end
    drag.i = nil
    local g = view
    local s = g and g.fleet and g.fleet[i]
    if s and canArrange(g) then
        if drag.c and drag.ok and not cancel then
            s.c, s.r, s.v = drag.c, drag.r, drag.v
            sfx("arc-stone")
        elseif drag.c or cancel then
            -- no room there: back to where it came from
            s.c, s.r, s.v = drag.c0, drag.r0, drag.v0 and true or false
            if not cancel then sfx("jewel-bad") end
        else
            s.c, s.r, s.v = nil, nil, false
        end
    end
    paintShips()
    paintInfo()
end
local function turnDrag()
    if not drag.i then return end
    drag.v = not drag.v
    drag.dirty = true
    sfx("jewel-swap")
end
function dragStep()
    local i = drag.i
    if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then endDrag() return end
    local g = view
    local b, len = win.ships[i], SHIPS[i].len
    local grid = win.boards.me.grid
    local x, y = cursor()
    local left, top = grid:GetLeft(), grid:GetTop()
    if not (left and top) then return end
    local col, row = floor((x - left) / CELL) + 1, floor((top - y) / CELL) + 1
    if col >= 0 and col <= N + 1 and row >= 0 and row <= N + 1 then
        local c, r = col, row
        if drag.v then r = r - drag.k else c = c - drag.k end
        c = max(1, min(c, drag.v and N or N - len + 1))
        r = max(1, min(r, drag.v and N - len + 1 or N))
        if c ~= drag.c or r ~= drag.r or drag.dirty then
            drag.c, drag.r, drag.dirty = c, r, false
            drag.ok = canPlace(g.fleet, i, c, r, drag.v)
            layoutShip(b, i, c, r, drag.v)
            tintDrag()
        end
    else
        if drag.c or drag.dirty then
            drag.c, drag.r, drag.dirty = nil, nil, false
            b:SetSize(drag.v and CELL or len * CELL, drag.v and len * CELL or CELL)
            shipCoords(b.tex, drag.v)
            tintDrag()
        end
        local wl, wt = win:GetLeft() or 0, win:GetTop() or 0
        b:ClearAllPoints()
        if drag.v then
            b:SetPoint("TOPLEFT", win, "TOPLEFT", x - wl - CELL / 2, y - wt + (drag.k + 0.5) * CELL)
        else
            b:SetPoint("TOPLEFT", win, "TOPLEFT", x - wl - (drag.k + 0.5) * CELL, y - wt + CELL / 2)
        end
    end
end
local function turnShip(i)
    if drag.i then turnDrag() return end
    local g = view
    if not canArrange(g) or not g.fleet[i].c then return end
    if rotate(g, i) then sfx("jewel-swap") else sfx("jewel-bad") end
    paintShips()
end

---------------------------------------------------------------- building the window

local function buildBoard(f, key)
    local b = { marks = {}, ships = {}, columns = {}, rows = {} }
    local panel = CreateFrame("Frame", nil, f)
    panel:SetSize(BOARD, BOARD)
    panel:SetPoint("TOPLEFT", f, "TOPLEFT", BOARD_X[key], BOARD_Y)
    Games.Panel(panel, "dark")
    b.panel = panel
    local grid = CreateFrame("Frame", nil, panel)
    grid:SetSize(GRID, GRID)
    grid:SetPoint("TOPLEFT", GUT, -GUT)
    b.grid = grid
    local water = grid:CreateTexture(nil, "BACKGROUND")
    water:SetAllPoints()
    water:SetTexture(MEDIA .. "bs-water")
    if key == "foe" then water:SetVertexColor(.86, .85, 1) end
    local tint = SQUAD[key]
    local north = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
    north:SetPoint("TOPLEFT", GUT, -1)
    north:SetSize(GRID, GUT - 1)
    north:SetColorTexture(tint[1], tint[2], tint[3], .14)
    local west = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
    west:SetPoint("TOPLEFT", 1, -GUT)
    west:SetSize(GUT - 1, GRID)
    west:SetColorTexture(tint[1], tint[2], tint[3], .14)
    local shade = grid:CreateTexture(nil, "BACKGROUND", nil, 1)
    shade:SetAllPoints()
    shade:SetColorTexture(0, 0, 0, key == "foe" and 0.18 or 0.12)
    for i = 1, N - 1 do
        local v = grid:CreateTexture(nil, "BORDER")
        v:SetColorTexture(.86, .92, 1, i == 5 and .41 or .21)
        v:SetPoint("TOPLEFT", i * CELL, 0)
        v:SetSize(1, GRID)
        local h = grid:CreateTexture(nil, "BORDER")
        h:SetColorTexture(.86, .92, 1, i == 5 and .41 or .21)
        h:SetPoint("TOPLEFT", 0, -i * CELL)
        h:SetSize(GRID, 1)
    end
    b.edge = outline(grid, "BORDER")
    b.edge:Color(tint[1], tint[2], tint[3], .72)
    for i = 1, N do
        local col = Kit.Text(panel, 11, SOFT, "CENTER")
        col:SetPoint("CENTER", grid, "TOPLEFT", (i - 0.5) * CELL, 10)
        col:SetText(("ABCDEFGHIJ"):sub(i, i))
        local row = Kit.Text(panel, 11, SOFT, "CENTER")
        row:SetPoint("CENTER", grid, "TOPLEFT", -10, -(i - 0.5) * CELL)
        row:SetText(num(i))
        b.columns[i], b.rows[i] = col, row
    end
    if key == "foe" then
        for i = 1, #SHIPS do
            local t = grid:CreateTexture(nil, "ARTWORK")
            t:Hide()
            b.ships[i] = t
        end
    end
    b.marksFrame = CreateFrame("Frame", nil, grid)
    b.marksFrame:SetAllPoints()
    b.marksFrame:SetFrameLevel(f:GetFrameLevel() + 12)
    return b
end

local function buildCells(f)
    local b = f.boards.foe
    f.aim = b.marksFrame:CreateTexture(nil, "OVERLAY", nil, 2)
    f.aim:SetTexture(MEDIA .. "bs-aim", nil, nil, "TRILINEAR")
    f.aim:SetSize(28, 28)
    f.aim:Hide()
    -- Two strips serve every target. Keep the markers and silhouettes above them.
    local across = b.grid:CreateTexture(nil, "BACKGROUND", nil, 3)
    local down = b.grid:CreateTexture(nil, "BACKGROUND", nil, 3)
    across:SetSize(GRID, CELL)
    down:SetSize(CELL, GRID)
    across:SetColorTexture(.52, .93, 1, .15)
    down:SetColorTexture(.52, .93, 1, .15)
    across:Hide()
    down:Hide()
    local scan = CreateFrame("Frame", nil, b.grid)
    scan:SetAllPoints()
    scan:SetFrameLevel(b.grid:GetFrameLevel() + 1)
    f.scan = scan
    scan.dots, scan.labels, scan.ships = {}, {}, {}
    local pulse = scan:CreateAnimationGroup()
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(.62)
    fade:SetToAlpha(1)
    fade:SetDuration(.8)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    pulse:SetLooping("BOUNCE")
    function scan:Clear(preview)
        if not preview then self.locked = nil end
        if self.at then
            self.ships[self.at].edge:Hide()
            self.at = nil
        end
        pulse:Stop()
        self:Hide()
    end
    local chart = { shots = {} }
    function scan:Plot(idx)
        self:Clear(true)
        local g = view
        if not idx or not g or g.mode ~= "solo" or g.phase ~= "play" or g.turn ~= "me" then return end
        local side = g.foe
        if side.sunkSeen[idx] or pendingImpacts(g) then return end
        chart.sunk = side.sunkSeen
        for i = 1, N * N do chart.shots[i] = side.seen[i] and side.shots[i] or nil end
        density(chart, nil, idx)
        local peak = 1
        for i = 1, N * N do peak = max(peak, weight[i]) end
        for i = 1, N * N do
            local dot = self.dots[i]
            local score = weight[i]
            if score > 0 then
                if not dot then
                    dot = self:CreateTexture(nil, "ARTWORK")
                    dot:SetPoint("CENTER", b.cells[i])
                    dot:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc", nil, nil, "TRILINEAR")
                    self.dots[i] = dot
                end
                local hot = score >= 60
                local strength = (score / peak) ^ .5
                local size = hot and 7 + strength * 7 or 2 + strength * strength * 8
                dot:SetSize(size, size)
                if hot then dot:SetVertexColor(1, .72, .24, .93)
                else dot:SetVertexColor(.32, .91, 1, .40 + .4 * strength) end
                dot:Show()
            elseif dot then dot:Hide() end
        end
        self.at = idx
        self.ships[idx].edge:Show()
        self:Show()
        if Games.Motion() then pulse:Play() end
    end
    function scan:Orders(g)
        for k = g.npicks + 1, #self.labels do self.labels[k]:Hide() end
        if g.npicks < 1 then return end
        for cell, order in pairs(g.picks) do
            local label = self.labels[order]
            if not label then
                label = Kit.Text(b.marksFrame, 13, GOLD, "CENTER")
                label:SetShadowOffset(1, -1)
                label:SetShadowColor(0, 0, 0, 1)
                label:SetText(num(order))
                self.labels[order] = label
            end
            label:ClearAllPoints()
            label:SetPoint("CENTER", b.cells[cell])
            label:Show()
        end
    end
    for i, t in ipairs(f.strips.foe.ships) do
        local btn = CreateFrame("Button", nil, f.strips.foe)
        btn:SetPoint("TOPLEFT", t, -4, 5)
        btn:SetPoint("BOTTOMRIGHT", t, 4, -5)
        btn.edge = btn:CreateTexture(nil, "OVERLAY")
        btn.edge:SetColorTexture(.38, .92, 1, 1)
        btn.edge:SetPoint("BOTTOMLEFT")
        btn.edge:SetPoint("BOTTOMRIGHT")
        btn.edge:SetHeight(2)
        btn.edge:Hide()
        btn:SetScript("OnEnter", function() scan:Plot(i) end)
        btn:SetScript("OnLeave", function()
            if scan.locked ~= scan.at then scan:Plot(scan.locked) end
        end)
        btn:SetScript("OnClick", function()
            if scan.locked == i then scan:Clear()
            elseif scan.at == i then scan.locked = i end
        end)
        scan.ships[i] = btn
    end
    scan:Hide()
    local lastCol, lastRow
    local lanes = {}
    b.lanes = lanes
    local function plot(g, cell)
        local side = g.foe
        if not side.seen[cell] or side.shots[cell] ~= "h" or pendingImpacts(g) then return end
        local c, r = colOf(cell), rowOf(cell)
        for dir = 1, 4 do
            local dc, dr = dir == 1 and -1 or dir == 2 and 1 or 0, dir == 3 and -1 or dir == 4 and 1 or 0
            local nextCell, run, start, stop
            for k = -4, 4 do
                local x, y = c + dc * k, r + dr * k
                local target = inside(x, y) and cellAt(x, y)
                if not target or (side.seen[target] and side.shots[target] ~= "h") then
                    if k > 0 then break end
                    start = nil
                else
                    start, stop = start or k, k
                    if k > 0 and not nextCell and not side.seen[target] then nextCell, run = target, k end
                end
            end
            if nextCell and not g.picks[nextCell] then
                for i, ship in ipairs(SHIPS) do
                    if not side.sunkSeen[i] and run < ship.len and stop - start + 1 >= ship.len then
                        local mark = lanes[dir]
                        if not mark then
                            mark = b.marksFrame:CreateTexture(nil, "OVERLAY", nil, 1)
                            mark:SetTexture(MEDIA .. "board-reticle", nil, nil, "TRILINEAR")
                            mark:SetSize(CELL - 4, CELL - 4)
                            lanes[dir] = mark
                        end
                        mark.cell = nextCell
                        mark:ClearAllPoints()
                        mark:SetPoint("CENTER", b.cells[nextCell], "CENTER")
                        if run > 1 then mark:SetVertexColor(1, .77, .23, .95)
                        else mark:SetVertexColor(.35, .91, 1, .8) end
                        mark:Show()
                        break
                    end
                end
            end
        end
    end
    local function leave()
        for _, mark in pairs(lanes) do mark:Hide() end
        if not lastCol then return end
        b.columns[lastCol]:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        b.rows[lastRow]:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
        lastCol, lastRow = nil, nil
        across:Hide()
        down:Hide()
        f.aim:Hide()
    end
    f.clearSight = leave
    local function enter(self)
        leave()
        local g = view
        if not g or g.phase ~= "play" or g.turn ~= "me" or g.picks[self.cell] then return end
        if g.foe.shots[self.cell] then plot(g, self.cell) return end
        lastCol, lastRow = colOf(self.cell), rowOf(self.cell)
        b.columns[lastCol]:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        b.rows[lastRow]:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        across:SetPoint("TOPLEFT", b.grid, "TOPLEFT", 0, -(lastRow - 1) * CELL)
        down:SetPoint("TOPLEFT", b.grid, "TOPLEFT", (lastCol - 1) * CELL, 0)
        across:Show()
        down:Show()
        f.aim:ClearAllPoints()
        f.aim:SetPoint("CENTER", self, "CENTER")
        f.aim:Show()
    end
    local function click(self, button)
        if button == "RightButton" then
            local g, cell = view, self.cell
            if g and g.phase == "play" and IsShiftKeyDown and IsShiftKeyDown() then
                wipe(g.pins)
                leave()
                paintBoard("foe")
                sfx("arc-click")
                return
            end
            if not g or g.phase ~= "play" or g.foe.shots[cell] or g.picks[cell] or (g.pend and g.pend[cell]) then return end
            g.pins[cell] = not g.pins[cell] or nil
            leave()
            paintMark("foe", cell)
            sfx("arc-click")
        elseif clickCell(self.cell) then
            leave()
        end
    end
    b.cells = {}
    for cell = 1, N * N do
        local btn = CreateFrame("Button", nil, b.grid)
        btn:SetSize(CELL, CELL)
        btn:SetPoint("TOPLEFT", (colOf(cell) - 1) * CELL, -(rowOf(cell) - 1) * CELL)
        btn:SetFrameLevel(f:GetFrameLevel() + 8)
        btn.cell = cell
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        btn:SetScript("OnEnter", enter)
        btn:SetScript("OnLeave", leave)
        btn:SetScript("OnClick", click)
        b.cells[cell] = btn
    end
end

local function buildPlate(f, key)
    local plate = Games.Chip(f, BOARD, PLATE_H)
    plate:SetPoint("TOPLEFT", f, "TOPLEFT", BOARD_X[key], PLATE_Y)
    plate.text:Hide()
    local light = Kit.Gradient(plate, "HORIZONTAL", SQUAD[key], .19, .015, "BACKGROUND", 1)
    light:SetPoint("TOPLEFT", 1, -1)
    light:SetPoint("BOTTOMRIGHT", -1, 1)
    plate.hulls = {}
    for i = 1, #SHIPS do
        local bar = plate:CreateTexture(nil, "ARTWORK")
        bar:SetSize(62, 3)
        bar:SetPoint("BOTTOMLEFT", 2 + (i - 1) * 65, 1)
        plate.hulls[i] = bar
    end
    plate.glow = plate:CreateTexture(nil, "BACKGROUND", nil, 1)
    plate.glow:SetTexture(UI .. "glow-soft")
    plate.glow:SetBlendMode("ADD")
    plate.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.5)
    plate.glow:SetPoint("TOPLEFT", -6, 6)
    plate.glow:SetPoint("BOTTOMRIGHT", 6, -6)
    plate.glow:Hide()
    plate.pulse = plate.glow:CreateAnimationGroup()
    plate.pulse:SetLooping("BOUNCE")
    local fade = plate.pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(0.25)
    fade:SetToAlpha(0.85)
    fade:SetDuration(0.8)
    if fade.SetSmoothing then fade:SetSmoothing("IN_OUT") end
    plate.name = Kit.Text(plate, 15, C.white, "LEFT")
    plate.name:SetPoint("TOPLEFT", 12, -8)
    plate.cap = Kit.Text(plate, 11, SOFT, "LEFT")
    plate.cap:SetPoint("BOTTOMLEFT", 12, 8)
    plate.count = Kit.Text(plate, 12, C.white, "CENTER")
    plate.count:SetWordWrap(false)
    plate.count:SetPoint("BOTTOMRIGHT", -4, 8)
    plate.tag = Games.Chip(plate, key == "me" and 88 or 96, 18)
    plate.tag:SetPoint("TOPRIGHT", -10, -6)
    plate.tag:SetEdge(GOLD[1], GOLD[2], GOLD[3], 1)
    plate.tag.text:SetText(key == "me" and "YOUR TURN" or "THEIR TURN")
    plate.tag.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    plate.tag:Hide()
    plate.on = false
    return plate
end

local function buildStrip(f, key)
    local strip = CreateFrame("Frame", nil, f)
    strip:SetSize(BOARD, 24)
    strip:SetPoint("TOPLEFT", f, "TOPLEFT", BOARD_X[key], STRIP_Y)
    Games.Panel(strip, "dark")
    strip.cap = Kit.Text(strip, 11, SOFT, "LEFT")
    strip.cap:SetPoint("LEFT", 10, 0)
    strip.cap:SetText(key == "me" and "Your fleet" or "Their fleet")
    strip.ships, strip.cuts = {}, {}
    local x, unit = 92, 10
    for i = 1, #SHIPS do
        local w = SHIPS[i].len * unit
        local t = strip:CreateTexture(nil, "ARTWORK")
        t:SetSize(w, unit + 2)
        t:SetPoint("LEFT", x, 0)
        strip.ships[i] = t
        -- a sunk ship is struck through as well as darkened
        local cut = strip:CreateTexture(nil, "OVERLAY")
        cut:SetColorTexture(RED[1], RED[2], RED[3], 1)
        cut:SetSize(w + 6, 2)
        cut:SetPoint("CENTER", t, "CENTER")
        cut:Hide()
        strip.cuts[i] = cut
        x = x + w + 12
    end
    return strip
end

local function buildSetup(f)
    local u = CreateFrame("Frame", nil, f)
    u:SetSize(BOARD, BOARD)
    u:SetPoint("TOPLEFT", f, "TOPLEFT", BOARD_X.foe, BOARD_Y)
    Games.Panel(u, "dark")
    local flag = u:CreateTexture(nil, "BACKGROUND", nil, 1)
    flag:SetTexture(MEDIA .. "cover-broadside", nil, nil, "TRILINEAR")
    flag:SetPoint("TOPRIGHT", -1, -1)
    flag:SetSize(134, 67)
    flag:SetAlpha(.50)
    local shadow = Kit.Gradient(u, "HORIZONTAL", { .025, .038, .061 }, 1, 0, "BACKGROUND", 2)
    shadow:SetAllPoints(flag)
    u.title = Kit.Text(u, 17, SQUAD.me, "LEFT")
    u.title:SetPoint("TOPLEFT", 12, -10)
    u.hint = Kit.Text(u, 11, SOFT, "LEFT")
    u.hint:SetPoint("TOPLEFT", 12, -32)
    u.hint:SetWidth(BOARD - 64)
    u.hint:SetWordWrap(true)
    if u.hint.SetJustifyV then u.hint:SetJustifyV("TOP") end
    u.labels, u.berths = {}, {}
    for i = 1, #SHIPS do
        local row = u:CreateTexture(nil, "BACKGROUND", nil, 1)
        row:SetPoint("TOPLEFT", 7, DOCK_Y - (i - 1) * DOCK_STEP)
        row:SetSize(BOARD - 14, CELL)
        row.coord = Kit.Text(u, 13, SQUAD.me, "CENTER")
        row.coord:SetPoint("CENTER", row, "LEFT", 77, 0)
        u.berths[i] = row
        local label = Kit.Text(u, 11, C.white, "LEFT")
        label:SetPoint("LEFT", u, "TOPLEFT", 166, DOCK_Y - (i - 1) * DOCK_STEP - CELL / 2)
        label:SetWidth(BOARD - 177)
        label:SetSpacing(2)
        label:SetWordWrap(true)
        u.labels[i] = label
    end
    u.scatter = Kit.Button(u, "Scatter for me", 116, 24, function()
        endDrag(true)
        if scatterFleet(view) then
            sfx("jewel-swap")
            paintShips()
            paintInfo()
        end
    end)
    u.scatter:SetPoint("TOPLEFT", 12, -236)
    u.clear = Kit.Button(u, "Clear", 64, 24, function()
        endDrag(true)
        if clearFleet(view) then
            paintShips()
            paintInfo()
        end
    end)
    u.clear:SetPoint("LEFT", u.scatter, "RIGHT", 6, 0)
    u.salvo = Kit.Check(u, "Salvo", function() return store().salvo and true or false end, function(on)
        store().salvo = on and true or nil
        local g = view
        if g and (g.phase == "lobby" or (g.mode == "solo" and g.phase == "place")) then g.salvo = on and true or false end
    end, "Fire one shot for every ship you still have.")
    u.salvo:SetPoint("LEFT", u.clear, "RIGHT", 16, 0)
    u.levelCap = Kit.Text(u, 11, SOFT, "LEFT")
    u.levelCap:SetPoint("TOPLEFT", 12, -272)
    u.levelCap:SetWidth(BOARD - 24)
    u.levels = Kit.Segmented(u, LEVELS, function(k)
        store().level = k
        local g = games.solo
        if g and g.phase == "place" then g.level = k end
        paintInfo()
    end)
    u.levels:SetSize(BOARD - 24, 26)
    u.levels:SetPoint("TOPLEFT", 12, -290)
    u.levels:Layout()
    u.levels:Select(store().level, true)
    u.name = Games.NameBox(u, BOARD - 24, 28, "Player name", function(_, text)
        text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if text ~= "" then challengeNow(text) end
    end, function()
        if games.duel then games.duel.note = nil end
        paintInfo()
    end, function() return D:Recent() end)
    u.name:SetPoint("TOPLEFT", 12, -278)
    return u
end

local function buildShips(f)
    f.ships = {}
    f.shipLevel = f:GetFrameLevel() + 6
    for i = 1, #SHIPS do
        local b = CreateFrame("Button", nil, f)
        b:SetFrameLevel(f.shipLevel)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then beginDrag(i) elseif button == "RightButton" then turnShip(i) end
        end)
        b:SetScript("OnMouseUp", function(_, button)
            if button == "LeftButton" and drag.i == i then endDrag() end
        end)
        if b.EnableMouseWheel then b:EnableMouseWheel(true) end
        b:SetScript("OnMouseWheel", function() if canArrange(view) then turnShip(i) end end)
        b:SetScript("OnEnter", function(self)
            if canArrange(view) and not drag.i then Kit.Tip(self, shipName(view, "me", i), "Drag to move. Right-click to turn.") end
        end)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        f.ships[i] = b
    end
end

local function buildFx(f)
    local layer = CreateFrame("Frame", nil, f)
    layer:SetPoint("TOPLEFT", f, "TOPLEFT", BOARD_X.me, BOARD_Y)
    layer:SetSize(BOARD_X.foe + BOARD - BOARD_X.me, BOARD)
    if layer.SetClipsChildren then layer:SetClipsChildren(true) end
    layer:SetFrameLevel(f:GetFrameLevel() + 40)
    f.fx = layer
    for i = 1, 56 do
        local t = layer:CreateTexture(nil, "ARTWORK")
        t:Hide()
        fx.parts[i] = { tex = t, live = false }
    end
    for i = 1, 6 do
        local t = layer:CreateTexture(nil, "OVERLAY")
        t:SetTexture(MEDIA .. "bs-ball", nil, nil, "TRILINEAR")
        t:SetSize(12, 12)
        t:Hide()
        fx.balls[i] = { tex = t, live = false }
    end
    for i = 1, 6 do
        local chip = Games.Chip(layer, 60, 20)
        chip:Hide()
        chip.live = false
        fx.chips[i] = chip
    end
end

local function build()
    Games.Themes.broadside.path = MEDIA .. "bs-bg"
    local f = Kit.Window("FojjiCoreBroadside", "Broadside", WIN_W, WIN_H)
    local th = Games.Dress(f, "broadside")
    f.accent = th and th.accent or C.accent
    f:SetFrameStrata("DIALOG")
    snd = Games.Sound("broadside", f)
    -- Ending a battle against the computer sets a new one up, uncounted. Against a friend it is the
    -- same as Give up once the shooting has started, and the same as Leave game before that.
    Games.HeaderTools(f, { help = HELP, sound = "broadside", endGame = {
        active = function()
            local g = view
            if not g then return false end
            if g.mode == "solo" then return g.phase == "play" end
            return g.phase == "place" or g.phase == "wait" or g.phase == "play"
        end,
        finish = function()
            local g = view
            if g.mode == "solo" then newSolo()
            elseif g.phase == "play" then resignNow()
            else leaveDuel() end
        end,
        ask = function()
            local g = view
            if g.mode == "solo" then return "End this battle?" end
            return g.phase == "play" and "Give up this battle?" or "Leave this game?"
        end,
        tip = function()
            local g = view
            if g and g.mode == "duel" then return g.phase == "play" and "Give up this battle." or "Leave this game." end
            return "Stop this battle and set up a new one."
        end,
    } })

    -- a dark band so the tabs never sit straight on the painting
    local band = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    band:SetPoint("TOPLEFT", 1, -39)
    band:SetPoint("TOPRIGHT", -1, -39)
    band:SetHeight(34)
    band:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.8)
    f.ready = false
    f.tabs = Kit.Tabs(f, { { "solo", "Against the computer" }, { "friend", "Against a friend" } }, function(k)
        if not f.ready or tab == k then return end
        endDrag(true)
        f.scan:Clear()
        f.clearSight()
        flush()
        tab = k
        view = games[k == "solo" and "solo" or "duel"]
        if f.card then f.card:Close() end
        paintAll()
        kick()
    end)
    f.tabs.first:SetPoint("TOPLEFT", f, "TOPLEFT", Kit.TabX(), -38)
    local rule = f:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 1, -72)
    rule:SetPoint("TOPRIGHT", -1, -72)
    Addon.UIKit.PixelLine(rule)
    Kit.Paint(rule, C.borderDim)

    f.plates = { me = buildPlate(f, "me"), foe = buildPlate(f, "foe") }
    f.boards = { me = buildBoard(f, "me"), foe = buildBoard(f, "foe") }
    f.strips = { me = buildStrip(f, "me"), foe = buildStrip(f, "foe") }
    f.setup = buildSetup(f)
    buildCells(f)
    buildShips(f)
    buildFx(f)

    -- the result card sits over both charts
    f.field = CreateFrame("Frame", nil, f)
    f.field:SetPoint("TOPLEFT", f, "TOPLEFT", BOARD_X.me, BOARD_Y)
    f.field:SetSize(BOARD_X.foe + BOARD - BOARD_X.me, BOARD)
    f.field:SetFrameLevel(f:GetFrameLevel() + 20)
    f.card = Games.ResultCard(f.field)

    local foot = CreateFrame("Frame", nil, f)
    foot:SetPoint("BOTTOMLEFT", 1, 1)
    foot:SetPoint("BOTTOMRIGHT", -1, 1)
    foot:SetHeight(42)
    local plate = foot:CreateTexture(nil, "BACKGROUND")
    plate:SetAllPoints()
    plate:SetColorTexture(Games.Plate[1], Games.Plate[2], Games.Plate[3], 0.88)
    f.foot = foot
    f.msg = Kit.Text(foot, 12, { 0.90, 0.91, 0.93 }, "LEFT")
    f.msg:SetPoint("LEFT", 14, 0)
    f.msg:SetWidth(WIN_W - 300)
    f.msg:SetWordWrap(true)
    if f.msg.SetMaxLines then f.msg:SetMaxLines(2) end
    local function pick(self)
        if self.off then return end
        if self.onPick then self.onPick() end
    end
    f.buttonA = Kit.Button(foot, "", 118, 24, pick, "primary")
    f.buttonA:SetPoint("BOTTOMRIGHT", -12, 9)
    f.buttonB = Kit.Button(foot, "", 118, 24, pick)
    f.buttonB:SetPoint("RIGHT", f.buttonA, "LEFT", -8, 0)

    Games.Loop(f, step)
    Games.Keys(f, function(key) if key == "R" then turnDrag() end end, nil, function(key) return key == "R" and drag.i ~= nil end)
    f:HookScript("OnShow", function()
        paintAll()
        kick()
    end)
    f:HookScript("OnHide", function()
        endDrag(true)
        f.scan:Clear()
        f.clearSight()
        flush()
        f.loop:Stop()
    end)
    Games.Window(f, "broadside")

    win = f
    games.solo = games.solo or newGame("solo")
    games.duel = games.duel or newGame("duel")
    tab = (D:Active() or games.duel.phase ~= "lobby") and "friend" or "solo"
    view = games[tab == "solo" and "solo" or "duel"]
    f.tabs:Select(tab)
    f.ready = true
    return f
end

---------------------------------------------------------------- opening, the games menu, test hooks

-- /fc broadside            opens the window
-- /fc broadside Name       opens it ready to challenge that player
function BS.Open(arg)
    if not win then build() end
    if type(arg) == "string" and arg ~= "" then
        if tab ~= "friend" then win.tabs:Select("friend") end
        if games.duel and games.duel.phase == "lobby" then win.setup.name:SetText(arg) end
    end
    if not win:IsShown() then win:Show() else paintAll() end
end
function BS.Toggle()
    if win and win:IsShown() then win:Hide() else BS.Open() end
end

local function drawTile(tile)
    if tile.bsArt then return end
    tile.bsArt = true
    local sea = tile:CreateTexture(nil, "BACKGROUND")
    sea:SetAllPoints()
    sea:SetTexture(MEDIA .. "bs-water")
    sea:SetTexCoord(0, 0.4, 0, 0.4)
    local ship = tile:CreateTexture(nil, "ARTWORK")
    ship:SetTexture(shipArt(mineFleet(), 5), nil, nil, "TRILINEAR")
    ship:SetSize(34, 17)
    ship:SetPoint("CENTER", -1, -5)
    local hit = tile:CreateTexture(nil, "OVERLAY")
    hit:SetTexture(MEDIA .. "bs-hit", nil, nil, "TRILINEAR")
    hit:SetSize(20, 20)
    hit:SetPoint("CENTER", 8, 8)
end

Games.Register({
    key = "broadside", name = "Broadside", category = "party", order = 60, players = "1-2",
    desc = "Hide your fleet, then sink theirs. Friend or computer.",
    draw = drawTile, cover = "cover-broadside", theme = "broadside",
    open = function(arg) BS.Open(arg) end,
    isOpen = function() return win ~= nil and win:IsShown() end,
    slash = { "broadside", "ships", "fleet", "sea" },
    status = function()
        local s, g = D:Session(), games.duel
        if s and not s.over and g and g.sid == s.id then
            local who = Addon.Tr("vs %s"):format(Games.Name(s.foe))
            if (g.phase == "place" and not g.ready) or (g.phase == "play" and g.turn == "me") then
                return { stat = who, badge = "turn", badgeText = "Your turn" }
            end
            return { stat = who, badge = "live" }
        end
        local st = FojjiCoreDB and FojjiCoreDB.broadside and FojjiCoreDB.broadside.stats
        local won = 0
        if st then
            for _, t in pairs(st) do won = won + (tonumber(t.w) or 0) end
        end
        if won > 0 then return { stat = won == 1 and "1 battle won" or (won .. " battles won") } end
        return nil
    end,
})

BS._logic = { SHIPS = SHIPS, FLEETS = FLEETS, fleetKey = fleetKey, shipName = shipName, fits = fits, canPlace = canPlace, complete = complete, scatter = scatter, encode = encode, decode = decode,
    fingerprint = fingerprint, commitOf = commitOf, newSide = newSide, receive = receive, mark = mark, token = token, parseToken = parseToken,
    history = history, aiShots = aiShots, density = density, weight = weight, gridOf = gridOf, checkFleet = checkFleet, emptyFleet = emptyFleet }
BS._duel = D
function BS._state(which) if which then return games[which] end return view end
function BS._games() return games end
function BS._win() return win end
function BS._queue() return queue end
function BS._step(dt) step(dt or 0.05) end
function BS._fleet(k) if FLEETS[k] then myFleet = k end return mineFleet() end
function BS._tab(k) if win then win.tabs:Select(k) end end
function BS._place(i, c, r, v) local ok = place(view, i, c, r, v) if win then paintShips() paintInfo() end return ok end
function BS._rotate(i) local ok = rotate(view, i) if win then paintShips() end return ok end
function BS._scatter() local ok = scatterFleet(view) if win then paintShips() paintInfo() end return ok end
function BS._clear() local ok = clearFleet(view) if win then paintShips() paintInfo() end return ok end
function BS._start() return startSolo() end
function BS._new() return newSolo() end
function BS._ready() return ready() end
function BS._click(cell) return clickCell(cell) end
function BS._fire() return fireSalvo() end
function BS._challenge(name) return challengeNow(name) end
function BS._leave() return leaveDuel() end
