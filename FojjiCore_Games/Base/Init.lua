local Addon = FojjiCoreNS
if not Addon then return end

local B = {}
Addon.GamesBase = B
local DJ = Addon.DJ

B.core = Addon
B.coreMedia = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
B.media = "Interface\\AddOns\\FojjiCore\\textures\\DungeonJournal\\"
B.icon = "Interface\\AddOns\\FojjiCore\\textures\\F_icon_teal.png"

B.Colors = DJ and DJ.Colors or {
    frame = { 0.071, 0.075, 0.082 }, header = { 0.090, 0.094, 0.104 }, sidebar = { 0.073, 0.077, 0.084 },
    content = { 0.113, 0.117, 0.125 }, panel = { 0.142, 0.146, 0.154 }, field = { 0.079, 0.083, 0.090 },
    fieldHover = { 0.102, 0.108, 0.120 }, border = { 0.240, 0.248, 0.264 }, borderDim = { 0.183, 0.188, 0.199 },
    button = { 0.167, 0.172, 0.182 }, buttonHover = { 0.210, 0.222, 0.245 }, scroll = { 0.182, 0.187, 0.197 },
    title = { 0.90, 0.94, 1.00 }, white = { 1, 1, 1 }, text = { 0.90, 0.91, 0.93 }, tab = { 0.80, 0.82, 0.85 },
    muted = { 0.64, 0.66, 0.70 }, dim = { 0.46, 0.48, 0.52 }, accent = { 0.40, 0.70, 1.00 }, accent2 = { 0.55, 0.40, 1.00 },
    amber = { 1.0, 0.72, 0.30 }, good = { 0.40, 0.86, 0.46 }, warn = { 1.0, 0.82, 0.25 }, bad = { 0.95, 0.40, 0.40 },
    info = { 0.45, 0.70, 1.0 }, quest = { 1.0, 0.82, 0.0 }, xp = { 1.0, 0.52, 0.80 }, alliance = { 0.25, 0.55, 1.0 },
    horde = { 0.90, 0.22, 0.19 }, shadow = { 0, 0, 0 },
}
local C = B.Colors
B.RouteColors = DJ and DJ.RouteColors or { { 0.40, 0.70, 1.00 }, { 1.0, 0.72, 0.30 }, { 0.95, 0.40, 0.55 }, { 0.50, 0.90, 0.40 } }
B.L = DJ and DJ.L or setmetatable({}, { __index = function(_, k) return k end })

local THEME = {
    frame = "frame", header = "header", sidebar = "sidebar", content = "content", panel = "panel",
    field = "field", fieldHover = "fieldHover", border = "border", borderDim = "borderDim",
    button = "button", buttonHover = "buttonHover", scroll = "scroll", title = "title",
    text = "text", tab = "tab", muted = "dim", accent = "accent", accent2 = "accent2",
}
function B.SyncTheme()
    if DJ and DJ.SyncTheme then return DJ.SyncTheme() end
    if not Addon.GetColor then return false end
    local changed = false
    for key, name in pairs(THEME) do
        local ok, r, g, b, a = pcall(Addon.GetColor, name)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            local c = C[key]
            if c[1] ~= r or c[2] ~= g or c[3] ~= b or c.a ~= a then c[1], c[2], c[3], c.a = r, g, b, a changed = true end
        end
    end
    local m, d = C.muted, C.dim
    d[1], d[2], d[3] = m[1] * 0.72, m[2] * 0.72, m[3] * 0.72
    return changed
end

local function hex(c)
    return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
B.Hex = hex
function B.Paint(color, text)
    if type(color) == "string" then color = C[color] end
    return "|cff" .. hex(color) .. tostring(text) .. "|r"
end
function B.Font() return Addon.UIFont or (Addon.UIKit and Addon.UIKit.FONT) or STANDARD_TEXT_FONT end
function B.Glyph(name)
    if not name or type(name) == "number" then return name end
    if name:find("\\", 1, true) then return name end
    if name:sub(1, 3) == "fc:" then return B.coreMedia .. name:sub(4) end
    return B.media .. name
end

function B.Print(text, invite)
    local prefix = Addon and Addon.ChatPrefix and Addon.ChatPrefix() or "FojjiCore: "
    local line = prefix .. tostring(Addon and Addon.TrText and Addon.TrText(text) or text)
    DEFAULT_CHAT_FRAME:AddMessage(line)
    if invite ~= true then return end
    local selected = _G.SELECTED_CHAT_FRAME or (FCF_GetCurrentChatFrame and FCF_GetCurrentChatFrame())
    if selected and selected ~= DEFAULT_CHAT_FRAME and selected ~= ChatFrame2 and selected.AddMessage
        and (not selected.IsVisible or selected:IsVisible()) then
        pcall(selected.AddMessage, selected, line)
    end
end

local listeners = {}
local hub = CreateFrame("Frame")
B.hub = hub
function B:On(event, fn)
    local list = listeners[event]
    if not list then
        list = {}
        listeners[event] = list
        if not event:find("^FDJ_") then pcall(hub.RegisterEvent, hub, event) end
    end
    list[#list + 1] = fn
end
function B:Emit(event, ...)
    local list = listeners[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok and Addon.Report then Addon.Report(err) end
    end
end
hub:SetScript("OnEvent", function(_, event, ...) B:Emit(event, ...) end)

local function gamepadUI() return Addon.GamepadUI and Addon.GamepadUI() or false end
B.GamepadUI = gamepadUI
function B.NewFrame(kind, name, parent, template, id)
    if not parent or not gamepadUI() then return CreateFrame(kind, name, parent, template, id) end
    local f = CreateFrame(kind, name, nil, template, id)
    f:SetParent(parent)
    f:SetFrameStrata(parent:GetFrameStrata())
    f:SetFrameLevel(parent:GetFrameLevel() + 1)
    return f
end
function B.EscapeCloses(name)
    if name and UISpecialFrames and not gamepadUI() then table.insert(UISpecialFrames, name) end
end
function B.PlayerName()
    if DJ and DJ.FullName then
        local n = DJ.FullName()
        if type(n) == "string" and not B.Secret(n) and n ~= "" then return n end
        return UnitName("player")
    end
    if Addon.ForeverClient and Addon.FullName then
        local full = Addon.FullName("player")
        if full then return full end
    end
    if not UnitFullName then return UnitName("player") end
    local first, second = UnitFullName("player")
    if type(first) ~= "string" or B.Secret(first) or B.Secret(second) then return UnitName("player") end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(second) == "string" and second ~= "" and second ~= realm then return first .. " " .. second end
    return first
end
B.CrossRealm = not Addon.ForeverClient and type(WOW_PROJECT_ID) == "number"
    and (WOW_PROJECT_ID == WOW_PROJECT_MAINLINE or (WOW_PROJECT_MISTS_CLASSIC ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MISTS_CLASSIC))
function B.MyRealm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(r) ~= "string" or r == "" then r = GetRealmName and GetRealmName() end
    return type(r) == "string" and (r:gsub("[%s%-']", "")) or nil
end
function B.RealmName(name, realm, always)
    if type(name) ~= "string" then return name end
    if not realm then name, realm = name:match("^([^%-]+)%-?(.*)$") end
    if not name then return nil end
    realm = type(realm) == "string" and realm:gsub("[%s%-']", "") or ""
    local mine = B.MyRealm()
    if realm == "" then realm = always and mine or "" end
    if realm == "" or (realm == mine and not always) then return name end
    return name .. "-" .. realm
end
function B.Short(name)
    if not name then return nil end
    if B.CrossRealm then return B.RealmName(name) end
    return (name:gsub("%s*%-.*$", ""))
end
function B.WhisperTarget(name)
    if B.CrossRealm and type(name) == "string" then return B.RealmName(name) end
    return name
end
function B.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end
function B.Secret(value) return issecretvalue ~= nil and issecretvalue(value) or false end
function B.ChatLocked()
    return C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown() or false
end
-- says a line in chat, through whichever chat call this client has; false when chat is locked
function B.Say(text, channel)
    if B.ChatLocked() then return false end
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    if not send then return false end
    return pcall(send, text, channel) and true or false
end
function B.Quiet()
    return IsInRaid and IsInRaid() or false
end
function B.GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end
function B.InsertLink(link)
    if not link then return false end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then return ChatFrameUtil.InsertLink(link) and true or false end
    if ChatEdit_InsertLink then return ChatEdit_InsertLink(link) and true or false end
    return false
end
