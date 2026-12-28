local _, Addon = ...

local TT = {}
Addon.Tooltips = TT

local entries, byKey = {}, {}

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.tooltips = FojjiCoreDB.tooltips or {}
    return FojjiCoreDB.tooltips
end

function TT.Register(spec)
    if not spec or not spec.key then return end
    if byKey[spec.key] then
        for k, v in pairs(spec) do byKey[spec.key][k] = v end
        return byKey[spec.key]
    end
    entries[#entries + 1] = spec
    byKey[spec.key] = spec
    table.sort(entries, function(a, b)
        if (a.group or "") ~= (b.group or "") then return (a.group or "") < (b.group or "") end
        return (a.order or 50) < (b.order or 50)
    end)
    return spec
end

function TT.Entries() return entries end

-- EllesmereUI adds its own spell and icon ID lines; ours stay off while it's loaded so the two don't clash
local OWNED_BY_ELLESMERE = { spellID = true, iconID = true }
local function loaded(name)
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not f then return false end
    local ok, on = pcall(f, name)
    return ok and on and true or false
end
function TT.Blocked(key)
    -- only while EllesmereUI's own Spell ID option is on; with it off, ours takes over
    if not OWNED_BY_ELLESMERE[key] or not loaded("EllesmereUI") then return end
    local E = _G.EllesmereUI
    local ok, active
    if E and type(E.SpellIDOn) == "function" then ok, active = pcall(E.SpellIDOn) end
    if not ok or active then
        return "EllesmereUI already adds these to tooltips. Turn them on or off in EllesmereUI's settings."
    end
end

function TT.IsOn(key)
    local e = byKey[key]
    if not e then return false end
    if TT.Blocked(key) then return false end
    if e.get then
        local ok, v = pcall(e.get)
        return ok and v and true or false
    end
    local v = db()[key]
    if v == nil then return e.default and true or false end
    return v and true or false
end

function TT.Set(key, on)
    local e = byKey[key]
    if not e then return end
    if e.set then pcall(e.set, on and true or false) return end
    db()[key] = on and true or false
end

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end

local function ours(tooltip)
    return tooltip == GameTooltip or tooltip == ItemRefTooltip or tooltip == ShoppingTooltip1 or tooltip == ShoppingTooltip2
end

local function run(kind, tooltip, value)
    if not ours(tooltip) then return end
    local done = tooltip.fcLines
    if not done then done = {} tooltip.fcLines = done end
    local added = false
    for _, e in ipairs(entries) do
        if (e.kind == kind or (e.kinds and e.kinds[kind])) and e.add and not done[e.key] and TT.IsOn(e.key) then
            done[e.key] = true
            local ok, did = pcall(e.add, tooltip, value)
            if ok and did then added = true end
        end
    end
    if added then tooltip:Show() end
end

local function itemFrom(tooltip, data)
    local id = data and data.id
    if type(id) == "number" and not secret(id) then
        local link = tooltip.GetItem and select(2, tooltip:GetItem())
        return id, (type(link) == "string" and not secret(link)) and link or nil
    end
    if not tooltip.GetItem then return nil end
    local _, link = tooltip:GetItem()
    if type(link) ~= "string" or secret(link) then return nil end
    return tonumber(link:match("item:(%d+)")), link
end

local function unitFrom(tooltip)
    if not tooltip.GetUnit then return nil end
    local _, unit = tooltip:GetUnit()
    if type(unit) ~= "string" or secret(unit) then unit = "mouseover" end
    if not UnitExists(unit) then return nil end
    return unit
end

local hooked
function TT.Hook()
    if hooked then return end
    hooked = true
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
            if not ours(tooltip) then return end
            local id, link = itemFrom(tooltip, data)
            if id then run("item", tooltip, { id = id, link = link }) end
        end)
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip)
            if not ours(tooltip) then return end
            local unit = unitFrom(tooltip)
            if unit then run("unit", tooltip, unit) end
        end)
    elseif GameTooltip and GameTooltip.HookScript then
        for _, tip in ipairs({ GameTooltip, ItemRefTooltip }) do
            pcall(tip.HookScript, tip, "OnTooltipSetItem", function(tooltip)
                local id, link = itemFrom(tooltip)
                if id then run("item", tooltip, { id = id, link = link }) end
            end)
        end
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tooltip)
            local unit = unitFrom(tooltip)
            if unit then run("unit", tooltip, unit) end
        end)
    end
    for _, tip in ipairs({ GameTooltip, ItemRefTooltip, ShoppingTooltip1, ShoppingTooltip2 }) do
        if tip and tip.HookScript then pcall(tip.HookScript, tip, "OnTooltipCleared", function(t) if t.fcLines then wipe(t.fcLines) end end) end
    end
end

local function accent()
    if Addon.GetColor then return Addon.GetColor("accent") end
    return 0.55, 0.57, 0.62
end
function TT.Line(tooltip, left, right)
    local r, g, b = accent()
    if right then
        tooltip:AddDoubleLine(Addon.TrText(left), Addon.TrText(right), r, g, b, 0.85, 0.87, 0.9)
    else
        tooltip:AddLine(Addon.TrText(left), r, g, b)
    end
    return true
end

TT.Register({ key = "itemID", group = "Items", order = 90, kind = "item", default = false,
    label = "Show the item ID",
    add = function(tooltip, item) return TT.Line(tooltip, "Item ID", tostring(item.id)) end })
TT.Register({ key = "npcID", group = "Creatures & players", order = 90, kind = "unit", default = false,
    label = "Show the NPC ID",
    add = function(tooltip, unit)
        if UnitIsPlayer(unit) then return end
        local guid = UnitGUID(unit)
        if type(guid) ~= "string" or secret(guid) then return end
        local kind, _, _, _, _, npcID = strsplit("-", guid)
        if (kind == "Creature" or kind == "Vehicle" or kind == "Pet") and npcID then
            return TT.Line(tooltip, "NPC ID", npcID)
        end
    end })
-- on unless turned off, as EllesmereUI does: the spell ID on spells, action bars, macros, buffs and debuffs
TT.Register({ key = "spellID", group = "Spells", order = 90, default = true,
    label = "Show the spell ID (spells, buffs and debuffs)",
    set = function(on) db().spellID = on and true or false if TT.SyncAuraCVar then TT.SyncAuraCVar(not on) end end,
    get = function() return db().spellID ~= false end })
TT.Register({ key = "iconID", group = "Spells", order = 91, default = true,
    label = "Show the icon ID (spells and items)" })

local WHITE = { 0.85, 0.87, 0.9 }
local function already(tooltip, tag)
    local name = tooltip.GetName and tooltip:GetName()
    if not name then return false end
    local n = tooltip:NumLines() or 0
    for i = n, math.max(1, n - 5), -1 do
        local fs = _G[name .. "TextLeft" .. i]
        local t = fs and fs:GetText()
        if type(t) == "string" and not secret(t) and t:gsub("%s", ""):find("^" .. tag:gsub("%s", "")) then return true end
    end
    return false
end
TT.debug = false
local function dbg(...)
    if TT.debug and Addon.Print then Addon.Print("|cff8a8f98[ids]|r " .. table.concat({ tostringall(...) }, "  ")) end
end
local function idLines(tooltip, spellID, iconID)
    local added = false
    if TT.debug then
        dbg("lines: spell", tostring(spellID), "option", TT.IsOn("spellID") and "on" or "off",
            "already there", already(tooltip, "Spell ID") and "yes" or "no", "lines", tostring(tooltip:NumLines()))
    end
    if not secret(spellID) and spellID and TT.IsOn("spellID") and not already(tooltip, "Spell ID") then
        TT.Line(tooltip, "Spell ID", tostring(spellID))
        added = true
    end
    if not secret(iconID) and iconID and TT.IsOn("iconID") and not already(tooltip, "Icon ID") then
        TT.Line(tooltip, "Icon ID", tostring(iconID))
        added = true
    end
    if added then tooltip:Show() end
end
local function spellIcon(id)
    -- one value only: the game also hands back the original icon, which must not spill into the next argument
    if C_Spell and C_Spell.GetSpellTexture then return (C_Spell.GetSpellTexture(id)) end
    return GetSpellTexture and (GetSpellTexture(id))
end
local auraCVar
function TT.SyncAuraCVar(turnedOff)
    if auraCVar == nil then
        auraCVar = C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("tooltipShowAuraSpellIDs") ~= nil or false
    end
    if not auraCVar then return end
    -- the game's own setting is remembered, and put back when Spell ID is turned off
    local d = db()
    if TT.IsOn("spellID") then
        local cur = C_CVar.GetCVar("tooltipShowAuraSpellIDs")
        if cur ~= "1" then
            if d.auraWas == nil then d.auraWas = cur end
            pcall(C_CVar.SetCVar, "tooltipShowAuraSpellIDs", "1")
        end
    elseif turnedOff then
        pcall(C_CVar.SetCVar, "tooltipShowAuraSpellIDs", d.auraWas or "0")
        d.auraWas = nil
    end
end
local function onSpell(tooltip, data)
    if not (tooltip and tooltip.AddDoubleLine) then return end
    local id = data and data.id
    -- lines other parts of FojjiCore add to spell tooltips (kinds = { spell = true })
    local what = data and data.type
    if secret(what) then what = nil end
    if ours(tooltip) and type(id) == "number" and not secret(id) and (what == nil or not (Enum and Enum.TooltipDataType) or what == Enum.TooltipDataType.Spell) then
        run("spell", tooltip, { spell = id })
    end
    if not (TT.IsOn("spellID") or TT.IsOn("iconID")) then return end
    if TT.debug then dbg("tooltip", what, "id", secret(id) and "hidden by the game" or tostring(id)) end
    if type(id) ~= "number" or secret(id) then return end
    idLines(tooltip, id, spellIcon(id))
end
local function onMacro(tooltip)
    if not (TT.IsOn("spellID") or TT.IsOn("iconID")) or not tooltip.GetTooltipData then return end
    local ok, info = pcall(tooltip.GetTooltipData, tooltip)
    local id = ok and type(info) == "table" and info.lines and info.lines[1] and info.lines[1].tooltipID
    if type(id) ~= "number" or secret(id) then return end
    idLines(tooltip, id, spellIcon(id))
end
local function onItemIcon(tooltip, data)
    if not TT.IsOn("iconID") then return end
    local id = data and data.id
    if type(id) ~= "number" or secret(id) then return end
    local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    idLines(tooltip, nil, icon)
end

local function hookInstances()
    if not (GameTooltip and hooksecurefunc and C_UnitAuras and C_UnitAuras.GetAuraDataByAuraInstanceID) then return end
    for _, method in ipairs({ "SetUnitBuffByAuraInstanceID", "SetUnitDebuffByAuraInstanceID", "SetUnitAuraByAuraInstanceID" }) do
        if GameTooltip[method] then
            hooksecurefunc(GameTooltip, method, function(tooltip, unit, instance)
                if not (TT.IsOn("spellID") or TT.IsOn("iconID")) then return end
                if secret(unit) or secret(instance) then return end
                local ok, a = pcall(C_UnitAuras.GetAuraDataByAuraInstanceID, unit, instance)
                local id = ok and a and a.spellId
                if TT.debug then dbg(method, "id", secret(id) and "hidden by the game" or tostring(id)) end
                if type(id) ~= "number" or secret(id) then return end
                local icon = a.icon
                if secret(icon) then icon = nil end
                idLines(tooltip, id, icon or spellIcon(id))
            end)
        end
    end
end

-- The game's own action bars: their tooltips don't always come through as a spell, so the slot is
-- read straight off the bar (a spell, or the spell a macro casts). The line is only added once.
local function actionSpell(slot)
    if not GetActionInfo or secret(slot) or not slot then return nil end
    local ok, kind, id = pcall(GetActionInfo, slot)
    if not ok or secret(kind) or secret(id) then return nil end
    if kind == "spell" and type(id) == "number" then return id end
    if kind == "macro" and type(id) == "number" and GetMacroSpell then
        local okM, spell = pcall(GetMacroSpell, id)
        if okM and type(spell) == "number" and not secret(spell) then return spell end
    end
    return nil
end
local function hookActions()
    if not (GameTooltip and hooksecurefunc and GameTooltip.SetAction) then return end
    hooksecurefunc(GameTooltip, "SetAction", function(tooltip, slot)
        if not (TT.IsOn("spellID") or TT.IsOn("iconID")) then return end
        local id = actionSpell(slot)
        if TT.debug and not secret(slot) then dbg("SetAction", slot, "id", tostring(id)) end
        if id then idLines(tooltip, id, spellIcon(id)) end
    end)
end

function TT.HookIDs()
    pcall(hookInstances)
    pcall(hookActions)
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
        local T = Enum.TooltipDataType
        for _, k in ipairs({ "Spell", "UnitAura", "PetAction" }) do
            if T[k] then TooltipDataProcessor.AddTooltipPostCall(T[k], onSpell) end
        end
        if T.Macro then TooltipDataProcessor.AddTooltipPostCall(T.Macro, onMacro) end
        if T.Item then TooltipDataProcessor.AddTooltipPostCall(T.Item, onItemIcon) end
    elseif GameTooltip and hooksecurefunc then
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetSpell", function(tooltip)
            local _, id = tooltip:GetSpell()
            if type(id) == "number" and not secret(id) then
                run("spell", tooltip, { spell = id })
                if TT.IsOn("spellID") or TT.IsOn("iconID") then idLines(tooltip, id, spellIcon(id)) end
            end
        end)
        pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetItem", function(tooltip)
            local _, link = tooltip:GetItem()
            local id = type(link) == "string" and not secret(link) and tonumber(link:match("item:(%d+)"))
            if id then onItemIcon(tooltip, { id = id }) end
        end)
        local function auraSpell(unit, index, filter)
            if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
                local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, index, filter)
                return ok and a and a.spellId
            end
            if UnitAura then return select(10, UnitAura(unit, index, filter)) end
        end
        local function hook(method, filter)
            if not GameTooltip[method] then return end
            hooksecurefunc(GameTooltip, method, function(tooltip, unit, index, f)
                if not (TT.IsOn("spellID") or TT.IsOn("iconID")) then return end
                local id = auraSpell(unit, index, filter or f)
                if type(id) == "number" and not secret(id) then idLines(tooltip, id, spellIcon(id)) end
            end)
        end
        hook("SetUnitAura")
        hook("SetUnitBuff", "HELPFUL")
        hook("SetUnitDebuff", "HARMFUL")
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        TT.Hook()
        TT.HookIDs()
    else
        TT.SyncAuraCVar()
    end
end)
