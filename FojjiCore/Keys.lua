local _, Addon = ...

local Keys = {}
Addon.Keybinds = Keys

local list, byId = {}, {}
local pending = false

local function store()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.keys = FojjiCoreDB.keys or {}
    return FojjiCoreDB.keys
end

function Keys.Register(e)
    if not (e and e.id and (e.run or e.set)) then return end
    if byId[e.id] then
        for k, v in pairs(e) do byId[e.id][k] = v end
        return
    end
    if e.run then
        e.button = CreateFrame("Button", "FojjiCoreKey_" .. e.id, UIParent)
        e.button:SetScript("OnClick", function() pcall(e.run) end)
    end
    list[#list + 1] = e
    byId[e.id] = e
    if Keys.ready then Keys.Apply() end
end

function Keys.Entries()
    local out = {}
    for _, e in ipairs(list) do if not e.hidden or not e.hidden() then out[#out + 1] = e end end
    table.sort(out, function(a, b)
        local ga, gb = a.group or "", b.group or ""
        if ga ~= gb then
            local oa, ob = a.groupOrder or 9, b.groupOrder or 9
            if oa ~= ob then return oa < ob end
            return ga < gb
        end
        if (a.order or 50) ~= (b.order or 50) then return (a.order or 50) < (b.order or 50) end
        if a.label ~= b.label then return a.label < b.label end
        return tostring(a.id) < tostring(b.id)
    end)
    return out
end

function Keys.Get(e)
    if e.get then return e.get() or "" end
    local v = store()[e.id]
    if v == nil then return e.default or "" end
    return v
end

function Keys.Owner(key, e)
    if not key or key == "" then return nil end
    for _, o in ipairs(list) do
        if o ~= e and Keys.Get(o) == key then return o end
    end
end

function Keys.Set(e, key)
    key = key or ""
    local other = Keys.Owner(key, e)
    if other then
        if other.set then other.set("") else store()[other.id] = "" end
    end
    if e.set then e.set(key) else store()[e.id] = key end
    Keys.Apply()
end

function Keys.Apply()
    if InCombatLockdown and InCombatLockdown() then pending = true return end
    pending = false
    for _, e in ipairs(list) do
        if e.button then
            ClearOverrideBindings(e.button)
            local key = Keys.Get(e)
            if key ~= "" then SetOverrideBindingClick(e.button, false, key, e.button:GetName()) end
        end
    end
end

function Keys.Text(key)
    if not key or key == "" then return "Not set" end
    local t = GetBindingText and GetBindingText(key)
    return type(t) == "string" and t or key
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then Keys.ready = true Keys.Apply()
    elseif pending then Keys.Apply() end
end)
