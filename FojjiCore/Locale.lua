local _, Addon = ...
local loc = GetLocale and GetLocale() or "enUS"
if loc == "enGB" then loc = "enUS" end
Addon.Locale = loc
Addon.TR = {}
Addon.Translated = false
Addon.WideFont = loc == "zhCN" or loc == "zhTW" or loc == "koKR" or loc == "ruRU"

local TR = Addon.TR

function Addon.Tr(text)
    if type(text) ~= "string" then return text end
    return TR[text] or text
end

function Addon.TrAs(text, sense)
    return TR[text .. "|" .. sense] or TR[text] or text
end

local BREAKS = { "\194\183", "\226\128\162", "\n" }
local known, kept = {}, 0
local function counted(text)
    local n = {}
    local key = text:gsub("%%", "%%%%"):gsub("%d[%d,%.:]*", function(s)
        local last = s:match("[,%.:]+$") or ""
        n[#n + 1] = s:sub(1, #s - #last)
        return "%d" .. last
    end)
    if not n[1] then return end
    local t, i = TR[key], 0
    if not t then t = TR[(key:gsub("%%d", "%%s"))] end
    return t and (t:gsub("%%(%d?)%$?([ds%%])", function(at, kind)
        if kind == "%" then return "%" end
        i = i + 1
        return n[tonumber(at) or i] or ""
    end))
end
local function section(out, from)
    for i = from, #out do
        local run = out[i]
        if type(run) == "table" and run.word:find("%a") then
            run.new = TR[run.word] or counted(run.word)
            if not run.new then
                for k = from, #out do if type(out[k]) == "table" then out[k] = out[k].text end end
                return
            end
        end
    end
    for i = from, #out do
        local run = out[i]
        if type(run) == "table" then out[i] = run.lead .. (run.new or run.word) .. run.tail end
    end
end
local function pieces(text)
    local out, from, i, n = {}, 1, 1, #text
    while i <= n do
        local bar, dot, mark = text:find("|", i, true) or n + 1, n + 1, nil
        for _, b in ipairs(BREAKS) do
            local at = text:find(b, i, true)
            if at and at < dot then dot, mark = at, b end
        end
        if bar == i then
            local code = text:match("^|c%x%x%x%x%x%x%x%x", i) or text:match("^|T.-|t", i) or text:match("^|A.-|a", i) or text:match("^|H.-|h", i) or text:sub(i, i + 1)
            out[#out + 1] = code
            i = i + #code
        elseif dot == i then
            section(out, from)
            out[#out + 1] = mark
            i, from = i + #mark, #out + 1
        else
            local run = text:sub(i, math.min(bar, dot) - 1)
            local lead, word, tail = run:match("^(%s*)(.-)(%s*)$")
            out[#out + 1] = { text = run, lead = lead, word = word, tail = tail }
            i = i + #run
        end
    end
    section(out, from)
    return table.concat(out)
end
function Addon.TrText(text)
    if not Addon.Translated or type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return text end
    local t = TR[text]
    if t then return t end
    if not text:find("%a") or not text:find("[|%d\n\194\226]") then return text end
    t = known[text]
    if not t then
        if kept >= 500 then wipe(known) kept = 0 end
        t = pieces(text)
        known[text], kept = t, kept + 1
    end
    return t
end

local function setText(self, text, ...)
    return self.trSetText(self, Addon.TrText(text), ...)
end

function Addon.Localize(fs)
    if not Addon.Translated or not fs or fs.trSetText then return fs end
    fs.trSetText = fs.SetText
    fs.SetText = setText
    return fs
end

function Addon.LocalFont(path)
    if Addon.WideFont then return STANDARD_TEXT_FONT end
    return path
end

function Addon.GamepadUIAuto()
    if C_InputInterfaceStyle and C_InputInterfaceStyle.GetCurrentStyle and Enum and Enum.InputDeviceInterfaceType then
        local ok, style = pcall(C_InputInterfaceStyle.GetCurrentStyle)
        if ok then return style == Enum.InputDeviceInterfaceType.Gamepad end
    end
    if InputUtil and InputUtil.IsGamepadUIEnabled then
        local ok, on = pcall(InputUtil.IsGamepadUIEnabled)
        if ok then return on and true or false end
    end
    return false
end
function Addon.GamepadUI()
    local set = FojjiCoreDB and FojjiCoreDB.gamepadUI
    if set == "on" then return true elseif set == "off" then return false end
    return Addon.GamepadUIAuto()
end

function Addon.EscapeCloses(name)
    if name and UISpecialFrames and not Addon.GamepadUI() then table.insert(UISpecialFrames, name) end
end

do
    local f, atLogin = CreateFrame("Frame"), nil
    f:RegisterEvent("PLAYER_LOGIN")
    if not (C_EventUtils and C_EventUtils.IsEventValid) or C_EventUtils.IsEventValid("INPUT_DEVICE_INTERFACE_TRANSITION") then
        pcall(f.RegisterEvent, f, "INPUT_DEVICE_INTERFACE_TRANSITION")
    end
    f:SetScript("OnEvent", function(_, event)
        local now = Addon.GamepadUIAuto()
        if event == "PLAYER_LOGIN" then atLogin = now return end
        if atLogin == nil or now == atLogin or (FojjiCoreDB and FojjiCoreDB.gamepadUI) then return end
        atLogin = now
        if Addon.Print then Addon.Print("Gamepad UI switched. Type |cffffd100/reload|r so FojjiCore can adjust to it.") end
    end)
end
