local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local RN = Games.Runner
if not (RN and RN.Sim) then return end

-- Stormwind Run: what carries over between runs. The coins you bank buy upgrades, and three
-- missions at a time pay out more coins. Everything here works on the saved table it is handed
-- (FojjiCoreDB.runner) and draws nothing.
--   st.bank coins to spend, st.up = { magnet = 0..2, double = 0..2, boots = 0..2, wings = 0..2, head = 0..2 },
--   st.missions = { { id, tier, p }, x3 }, st.mtier = { [id] = next tier }, st.mseq a counter
local Meta = {}
RN.Meta = Meta

local floor, min = math.floor, math.min

local UPGRADES = {
    { key = "magnet", name = "Magnet", cost = { 150, 450 }, value = { 8, 11, 14 }, unit = "%d s" },
    { key = "double", name = "Double score", cost = { 200, 550 }, value = { 10, 14, 18 }, unit = "%d s" },
    { key = "boots", name = "Spring boots", cost = { 150, 450 }, value = { 10, 14, 18 }, unit = "%d s" },
    { key = "wings", name = "Wings", cost = { 300, 800 }, value = { 6, 8, 10 }, unit = "%d s" },
    { key = "head", name = "Flying start", cost = { 400, 1000 }, value = { 0, 3, 5 }, unit = "%d s", none = "None" },
}
Meta.Upgrades = UPGRADES
local byKey = {}
for _, u in ipairs(UPGRADES) do byKey[u.key] = u end

local function prep(st)
    st.bank = tonumber(st.bank) or 0
    if type(st.up) ~= "table" then st.up = {} end
    if type(st.missions) ~= "table" then st.missions = {} end
    if type(st.mtier) ~= "table" then st.mtier = {} end
    st.mseq = tonumber(st.mseq) or 0
    return st
end
Meta.Prep = prep

function Meta.Level(st, key)
    local u = byKey[key]
    if not u then return 0 end
    local l = floor(tonumber(prep(st).up[key]) or 0)
    if l < 0 then l = 0 end
    return min(l, #u.cost)
end
function Meta.Value(st, key)
    local u = byKey[key]
    return u and u.value[Meta.Level(st, key) + 1] or 0
end
-- what the next level costs, or nil at the top
function Meta.Cost(st, key)
    local u = byKey[key]
    return u and u.cost[Meta.Level(st, key) + 1] or nil
end
function Meta.Describe(st, key)
    local u = byKey[key]
    if not u then return "" end
    local v = Meta.Value(st, key)
    if v == 0 and u.none then return u.none end
    if v == 1 and u.one then return u.one end
    return u.unit:format(v)
end
function Meta.Buy(st, key)
    local cost = Meta.Cost(st, key)
    if not cost or prep(st).bank < cost then return false end
    st.bank = st.bank - cost
    st.up[key] = Meta.Level(st, key) + 1
    return true
end
-- what a new run starts with
function Meta.Options(st)
    return { magnetT = Meta.Value(st, "magnet"), doubleT = Meta.Value(st, "double"), bootsT = Meta.Value(st, "boots"),
        flyT = Meta.Value(st, "wings"), headStart = Meta.Value(st, "head") }
end

-- ---------------------------------------------------------------- missions
-- sum = true adds up over runs; the others must be done in one run. stat is a field of the run.
local PLACES = { [2] = "the Deadmines", [4] = "Booty Bay", [6] = "Blackrock Depths", [7] = "Stormwind again" }
local POOL = {
    { id = "coins", text = "Collect %s coins", stat = "coins", sum = true, goal = { 150, 300, 600, 1000 }, pay = { 60, 100, 160, 240 } },
    { id = "far", text = "Run %s m in one go", stat = "metres", goal = { 500, 1000, 1800, 3000 }, pay = { 60, 120, 200, 320 } },
    { id = "score", text = "Score %s in one run", stat = "score", goal = { 2000, 5000, 10000, 20000 }, pay = { 70, 130, 220, 340 } },
    { id = "top", text = "Run %s m along wagon tops", stat = "topM", sum = true, goal = { 40, 100, 200, 400 }, pay = { 60, 100, 160, 240 } },
    { id = "rolls", text = "Roll %s times", stat = "rolls", sum = true, goal = { 15, 30, 60, 100 }, pay = { 50, 90, 140, 200 } },
    { id = "jumps", text = "Jump %s times", stat = "jumps", sum = true, goal = { 25, 50, 100, 160 }, pay = { 50, 90, 140, 200 } },
    { id = "power", text = "Grab %s pickups", stat = "picks", sum = true, goal = { 4, 8, 12, 16 }, pay = { 60, 100, 150, 200 } },
    { id = "wings", text = "Take to the air %s times", stat = "flights", sum = true, goal = { 2, 4, 7, 10 }, pay = { 70, 120, 180, 240 } },
    { id = "clean", text = "Run %s m without a stumble", stat = "clean", goal = { 300, 600, 1000, 1600 }, pay = { 70, 120, 200, 300 } },
    { id = "stage", text = "Reach %s", stat = "stages", names = PLACES, goal = { 2, 4, 6, 7 }, pay = { 80, 160, 260, 380 } },
    { id = "gems", text = "Collect %s sapphires", stat = "gems", sum = true, goal = { 6, 12, 24, 45 }, pay = { 60, 100, 160, 250 } },
    { id = "near", text = "Make %s last-second dodges", stat = "nears", sum = true, goal = { 5, 10, 25, 50 }, pay = { 60, 100, 160, 250 } },
}
Meta.Pool = POOL
local poolBy = {}
for _, m in ipairs(POOL) do poolBy[m.id] = m end

local function fresh(st, taken)
    -- the next one in a shuffled walk through the list that isn't already up
    for _ = 1, #POOL * 2 do
        st.mseq = st.mseq + 1
        local def = POOL[(st.mseq * 7 + floor(st.mseq / #POOL) * 3) % #POOL + 1]
        if not taken[def.id] then
            local tier = min(floor(tonumber(st.mtier[def.id]) or 1), #def.goal)
            if tier < 1 then tier = 1 end
            return { id = def.id, tier = tier, p = 0 }
        end
    end
    return { id = POOL[1].id, tier = 1, p = 0 }
end
-- the three missions that are up (made, or mended, on the way)
function Meta.Missions(st)
    prep(st)
    local list, taken = st.missions, {}
    for i = #list, 1, -1 do
        local m = list[i]
        local def = type(m) == "table" and poolBy[m.id]
        if not def or taken[m.id] or i > 3 then
            table.remove(list, i)
        else
            taken[m.id] = true
            m.tier = min(math.max(1, floor(tonumber(m.tier) or 1)), #def.goal)
            m.p = tonumber(m.p) or 0
        end
    end
    while #list < 3 do
        local m = fresh(st, taken)
        taken[m.id] = true
        list[#list + 1] = m
    end
    return list
end
-- how one reads: the line, how far along ("120 / 300"), what it pays, and how far along as 0..1
function Meta.Read(m, commas)
    local def = poolBy[m.id]
    if not def then return "", "", 0 end
    commas = commas or tostring
    local goal = def.goal[m.tier]
    local what = def.names and def.names[goal] or commas(goal)
    local p = min(m.p or 0, goal)
    local progress = def.names and (p >= goal and "Done" or "") or (commas(p) .. " / " .. commas(goal))
    return Addon.Tr(def.text):format(what), progress, def.pay[m.tier], p / goal
end
-- Counts a finished run towards the missions. Returns how many were done and the coins they paid
-- (already added to the bank); finished ones are swapped for new ones.
function Meta.Apply(st, run)
    local list = Meta.Missions(st)
    local done, paid, gone = 0, 0, {}
    for i = 1, #list do
        local m = list[i]
        local def = poolBy[m.id]
        local got = tonumber(run[def.stat]) or 0
        if def.sum then m.p = m.p + got elseif got > m.p then m.p = got end
        if m.p >= def.goal[m.tier] then
            done, paid = done + 1, paid + def.pay[m.tier]
            st.mtier[m.id] = min(m.tier + 1, #def.goal)
            gone[m.id] = true
            list[i] = false
        end
    end
    if done > 0 then
        -- a mission just done doesn't come straight back
        local taken = {}
        for i = 1, #list do
            if list[i] then taken[list[i].id] = true end
        end
        for id in pairs(gone) do taken[id] = true end
        for i = 1, #list do
            if not list[i] then
                local m = fresh(st, taken)
                taken[m.id] = true
                list[i] = m
            end
        end
        st.bank = st.bank + paid
    end
    return done, paid
end
