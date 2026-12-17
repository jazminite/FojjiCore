local _, Addon = ...

-- Graphics settings the game keeps as console variables. Nothing here is written until the player
-- picks a value: each option remembers what the game had before, and puts that back when the
-- option returns to "Game setting".
local G = {}
Addon.Graphics = G

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    local d = FojjiCoreDB.graphics
    if type(d) ~= "table" then d = {} FojjiCoreDB.graphics = d end
    -- set: the player's choice; was: the game's value before ours; put: what the game kept of ours
    if type(d.set) ~= "table" then d.set = {} end
    if type(d.was) ~= "table" then d.was = {} end
    if type(d.put) ~= "table" then d.put = {} end
    return d
end

local function read(cv)
    local ok, v
    if C_CVar and C_CVar.GetCVar then ok, v = pcall(C_CVar.GetCVar, cv) elseif GetCVar then ok, v = pcall(GetCVar, cv) end
    if ok and v ~= nil then return tostring(v) end
    return nil
end
local function write(cv, v)
    if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, cv, v) elseif SetCVar then pcall(SetCVar, cv, v) end
end
local function default(cv)
    local ok, v
    if C_CVar and C_CVar.GetCVarDefault then ok, v = pcall(C_CVar.GetCVarDefault, cv) elseif GetCVarDefault then ok, v = pcall(GetCVarDefault, cv) end
    if ok and v ~= nil then return tostring(v) end
    return nil
end
local function same(a, b)
    local x, y = tonumber(a), tonumber(b)
    if x and y then return math.abs(x - y) < 0.0001 end
    return a ~= nil and b ~= nil and tostring(a) == tostring(b)
end
local function isOn(v) return v ~= nil and v ~= "" and not same(v, 0) end

local ONOFF = { { 1, "On" }, { 0, "Off" } }
local LOW3 = { { 0, "Low" }, { 1, "Medium" }, { 2, "High" } }
local LOW4 = { { 0, "Very low" }, { 1, "Low" }, { 2, "Medium" }, { 3, "High" } }
local OFF4 = { { 0, "Off" }, { 1, "Low" }, { 2, "Medium" }, { 3, "High" } }
local TEN = {}
for i = 1, 10 do TEN[i] = { i, tostring(i) } end

-- group, key (also the console variable), label, values
local OPTIONS = {
    { "scenery", "farclip", "Scenery distance", { { 400, "Low" }, { 800, "Medium" }, { 2600, "High" }, { 7000, "Very high" } }, find = "view distance draw" },
    { "scenery", "groundEffectDensity", "Grass density", { { 32, "Low" }, { 96, "Medium" }, { 256, "High" } }, find = "ground clutter plants" },
    { "scenery", "groundEffectDist", "Grass distance", { { 40, "Low" }, { 80, "Medium" }, { 300, "High" } }, find = "ground clutter plants" },

    { "light", "shadowSoft", "Soft shadows", ONOFF, bool = true },
    { "light", "shadowTextureSize", "Shadow resolution", { { 1024, "1024" }, { 2048, "2048" } } },
    { "light", "sunShafts", "Sun shafts", { { 0, "Off" }, { 1, "Low" }, { 2, "High" } }, find = "god rays" },
    { "light", "SSAO", "Ambient occlusion", OFF4 },
    { "light", "bloomUserMult", "Bloom", { { 0, "0%" }, { 0.2, "20%" }, { 0.4, "40%" }, { 0.6, "60%" }, { 0.8, "80%" }, { 1, "100%" } }, find = "glow" },

    { "water", "volumeFog", "Volumetric fog", ONOFF, bool = true },
    { "water", "volumeFogLevel", "Volumetric fog quality", LOW4 },
    { "water", "waterDetail", "Water detail", LOW3, find = "liquid" },
    { "water", "reflectionMode", "Water reflections", OFF4 },
    { "water", "rippleDetail", "Water ripples", LOW3 },
    { "water", "skyCloudLod", "Sky detail", LOW4, find = "clouds" },

    { "effects", "ProjectedTextures", "Projected textures", ONOFF, bool = true, tip = "Spell effects drawn on the ground." },
    { "effects", "spellClutter", "Reduce spell effects", ONOFF, bool = true },
    { "effects", "particleMTDensity", "Particle density", { { 10, "10" }, { 20, "20" }, { 50, "50" }, { 100, "100" } }, find = "smoke sparks" },
    { "effects", "DepthBasedOpacity", "Depth-based transparency", ONOFF, bool = true },
    { "effects", "physicsLevel", "Physics (needs a restart)", LOW3, find = "cloth" },

    { "image", "ResampleAlwaysSharpen", "Sharpening", ONOFF, bool = true },
    { "image", "ResampleSharpness", "Sharpening strength",
        { { 0, "Very strong" }, { 0.5, "Strong" }, { 1, "Medium" }, { 1.5, "Weak" }, { 2, "Very weak" } }, tip = "Only while Sharpening is on." },
    { "image", "LowLatencyMode", "Low latency mode",
        { { 0, "Automatic" }, { 1, "Off" }, { 2, "Built-in" }, { 3, "Reflex" }, { 4, "Reflex + Boost" }, { 5, "XeLL" } }, list = true, find = "input lag nvidia intel" },
    { "image", "screenshotQuality", "Screenshot quality", TEN },

    { "camera", "cameraZoomSpeed", "Camera zoom speed", { { 10, "Slow" }, { 20, "Normal" }, { 35, "Fast" }, { 50, "Very fast" } } },
}
local byKey = {}
for _, o in ipairs(OPTIONS) do byKey[o[2]] = o end

-- what to write for a choice. A switch that is on keeps the game's own "on" value where it has one.
local function wanted(o, v)
    if not o.bool then return tostring(v) end
    if same(v, 0) then return "0" end
    local d = db()
    local was = d.was[o[2]]
    if isOn(was) then return was end
    local def = default(o[2])
    if isOn(def) then return def end
    return "1"
end
local function holds(o, v, cur)
    if o.bool and not same(v, 0) then return isOn(cur) end
    return same(cur, wanted(o, v))
end

local waiting = false
local watcher = CreateFrame("Frame")
local function busy() return InCombatLockdown and InCombatLockdown() and true or false end

-- brings the game in line with the player's choices; returns false for an option the game refused
local function sync(only)
    if busy() then
        waiting = true
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        return true
    end
    waiting = false
    local d = db()
    local accepted = true
    for _, o in ipairs(OPTIONS) do
        local key = o[2]
        if not only or only == key then
            local v = d.set[key]
            local cur = read(key)
            if cur == nil then
                -- the game doesn't have this setting: nothing to write, nothing to put back
                if v == nil then d.was[key], d.put[key] = nil, nil end
            elseif v ~= nil then
                if d.was[key] == nil then d.was[key] = cur end
                if not holds(o, v, cur) then
                    write(key, wanted(o, v))
                    local now = read(key)
                    if only and same(now, cur) and not holds(o, v, now) then
                        accepted = false
                    end
                    cur = now or cur
                end
                d.put[key] = cur
            elseif d.was[key] ~= nil then
                -- only undo our own value: one changed elsewhere since is the player's and stays
                local put = d.put[key]
                if put ~= nil and same(cur, put) and not same(cur, d.was[key]) then write(key, d.was[key]) end
                d.was[key], d.put[key] = nil, nil
            end
        end
    end
    return accepted
end

watcher:RegisterEvent("PLAYER_LOGIN")
watcher:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        if waiting then sync() end
        return
    end
    local d = type(FojjiCoreDB) == "table" and FojjiCoreDB.graphics
    if type(d) ~= "table" then return end
    if (type(d.set) == "table" and next(d.set)) or (type(d.was) == "table" and next(d.was)) then sync() end
end)

function G.Has(key) return byKey[key] ~= nil and read(key) ~= nil end
function G.Get(key)
    local d = type(FojjiCoreDB) == "table" and FojjiCoreDB.graphics
    return type(d) == "table" and type(d.set) == "table" and d.set[key] or nil
end
function G.Set(key, v)
    local o = byKey[key]
    if not o then return end
    local d = db()
    local before = d.set[key]
    d.set[key] = v
    if sync(key) then return end
    -- the game kept its own value: go back to what was chosen before
    d.set[key] = before
    if before == nil then d.was[key], d.put[key] = nil, nil end
    if Addon.Print then Addon.Print("The game did not accept that graphics setting.") end
end

-- the Tweaks page's rows for one group, leaving out anything this game client doesn't have.
-- On/off settings are switches and ordered ones are sliders; both show the game's own value until
-- the player takes one over, and hand it back through the row's reset.
function G.Rows(group)
    local rows = {}
    for _, o in ipairs(OPTIONS) do
        if o[1] == group and read(o[2]) ~= nil then
            local key = o[2]
            local find = key .. (o.find and (" " .. o.find) or "")
            local function changed() return G.Get(key) ~= nil end
            local function reset() G.Set(key, nil) end
            local row
            if o.bool then
                row = { "toggle", o[3],
                    function()
                        local v = G.Get(key)
                        if v ~= nil then return not same(v, 0) end
                        return isOn(read(key))
                    end,
                    function(on) G.Set(key, on and 1 or 0) end, o.tip }
                row.reset = reset
            elseif o.list then
                local list = { { "off", "Game setting" } }
                for _, it in ipairs(o[4]) do list[#list + 1] = it end
                row = { "choice", o[3], list,
                    function()
                        local v = G.Get(key)
                        if v == nil then return "off" end
                        for _, it in ipairs(o[4]) do if same(it[1], v) then return it[1] end end
                        return "off"
                    end,
                    function(v) if v == "off" then G.Set(key, nil) else G.Set(key, v) end end, o.tip }
            else
                row = { "slider", o[3], o[4],
                    function() return G.Get(key) end,
                    function(v) G.Set(key, v) end, o.tip }
                row.reset = reset
                -- the step nearest to what the game has now
                row.current = function()
                    local cur = tonumber(read(key))
                    local best, gap
                    for _, it in ipairs(o[4]) do
                        local d = cur and math.abs(it[1] - cur)
                        if d and (gap == nil or d < gap) then best, gap = it[1], d end
                    end
                    return best
                end
            end
            row.changed, row.find = changed, find
            rows[#rows + 1] = row
        end
    end
    return rows
end
