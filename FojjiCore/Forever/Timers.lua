local _, Addon = ...
local MESSAGE_PREFIX = "FojjiTimerAddon"

C_ChatInfo.RegisterAddonMessagePrefix(MESSAGE_PREFIX)

local function handle(prefix, message, channel, sender)
    local command, value = strsplit(":", message)
    if command == "BREAK_CANCEL" then
        if Addon.AuraAPI then Addon.AuraAPI.ScanEvents("FOJJI_CORE_BREAK_TIMER", prefix, message, channel, sender) end
        Addon.Print(Addon.Tr("%s cancelled the break timer."):format(sender))
    elseif command == "BREAK" then
        local duration = tonumber(value)
        if duration and duration >= 1 and duration <= 3600 and duration % 1 == 0 then
            if Addon.AuraAPI then Addon.AuraAPI.ScanEvents("FOJJI_CORE_BREAK_TIMER", prefix, message, channel, sender) end
            Addon.Print(Addon.Tr("%s started a break timer for %d:%02d."):format(sender, math.floor(duration / 60), duration % 60))
        end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
frame:SetScript("OnEvent", function(_, _, prefix, message, channel, sender)
    if hasanysecretvalues and hasanysecretvalues(prefix, message, channel, sender) then return end
    if prefix ~= MESSAGE_PREFIX or (channel ~= "RAID" and channel ~= "PARTY") then return end
    if type(sender) ~= "string" then return end
    -- "Name-Realm" isn't always a unit; the plain name is
    local unit = Ambiguate and Ambiguate(sender, "none") or sender
    if not (UnitIsGroupLeader(unit) or UnitIsGroupAssistant(unit)) then return end
    sender = Ambiguate and Ambiguate(sender, "short") or sender
    handle(prefix, message, channel, sender)
end)

local function bossMod()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded and (loaded("DBM-Core") or loaded("BigWigs") or loaded("BigWigs_Core")) or false
end

SLASH_FOJJIPULL1 = "/pull"

SlashCmdList["FOJJIPULL"] = function(msg)
    if IsInGroup() and not (UnitIsGroupAssistant("player") or UnitIsGroupLeader("player")) then
        Addon.Print("You do not have permission.")
        return
    end

    if msg == "cancel" then
        SlashCmdList.COUNTDOWN("0")
        return
    end

    local duration = tonumber(msg)

    if duration and duration > 0 then
        SlashCmdList.COUNTDOWN(tostring(duration))
    else
        Addon.Print("Invalid pull time specified.")
    end
end

SLASH_FOJJIBREAK1 = "/break"

SlashCmdList["FOJJIBREAK"] = function(msg)
    -- works in a raid (leader or assistants), a party (leader) or on your own
    if IsInGroup() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
        Addon.Print(IsInRaid() and "Only the raid leader or assistants can send a break timer."
            or "Only the party leader can send a break timer.")
        return
    end

    msg = msg:match("^%s*(.-)%s*$"):lower()
    local message
    if msg == "cancel" then
        message = "BREAK_CANCEL::" .. UnitName("player")
    else
        local minutes, seconds = msg:match("^(%d+):(%d%d)$")
        minutes = tonumber(minutes or msg)
        seconds = tonumber(seconds) or 0
        if not minutes or minutes < 0 or minutes > 60 or minutes % 1 ~= 0 or seconds > 59 or minutes * 60 + seconds < 1 or minutes * 60 + seconds > 3600 then
            Addon.Print("Use /break 5, /break 3:30, or /break cancel. Maximum: 60 minutes.")
            return
        end
        message = ("BREAK:%d:%s"):format(minutes * 60 + seconds, UnitName("player"))
    end

    if not IsInGroup() then
        handle(MESSAGE_PREFIX, message, "SOLO", UnitName("player"))
        return
    end
    local channel = IsInRaid() and "RAID" or "PARTY"
    local ok, result = pcall(C_ChatInfo.SendAddonMessageLogged, MESSAGE_PREFIX, message, channel)
    if not ok then
        Addon.Print("The client could not send the logged break timer message.")
    elseif result ~= nil and result ~= true and not (Enum and Enum.SendAddonMessageResult and result == Enum.SendAddonMessageResult.Success) then
        local reason = tostring(result)
        for name, value in pairs(Enum and Enum.SendAddonMessageResult or {}) do
            if value == result then reason = name; break end
        end
        Addon.Print("Break timer message was not sent: " .. reason .. ".")
    end
end

-- DBM and BigWigs own /pull and /break when they're loaded
local hand = CreateFrame("Frame")
hand:RegisterEvent("PLAYER_LOGIN")
hand:SetScript("OnEvent", function()
    if not bossMod() then return end
    SlashCmdList["FOJJIPULL"], SLASH_FOJJIPULL1 = nil, nil
    SlashCmdList["FOJJIBREAK"], SLASH_FOJJIBREAK1 = nil, nil
end)

if not Addon.ForeverClient then return end

local calls = {
    frFR = { "Citoyens et alliés.-ce jour est historique", "Peuple de la Horde.-rassemblez%-vous et célébrez", "Rend Main%-[Nn]oire", "Alliance" },
    koKR = { "역사가 이루어졌노라", "호드의 영웅을 찬양하라", "렌드 블랙핸드", "얼라이언스" },
    ruRU = { "в этот день вершилась история", "собирайтесь и поздравляйте геро", "Ренд.-Чернорук", "Альянс" },
    zhCN = { "有人创造了历史", "欢庆部落英雄的诞生", "雷德.-黑手", "联盟" },
    zhTW = { "有人創造了歷史", "歡慶部落英雄的誕生", "雷德.-黑手", "聯盟" },
    deDE = { "ist Geschichte geschrieben worden", "sammelt euch um den Held", "Rend Schwarzfaust", "Allianz" },
    esES = { "Ciudadanos y aliados.-hemos hecho historia", "Miembros de la Horda.-reúnanse para homenajear", "Rend Puño Negro", "Alianza" },
    ptBR = { "no dia de hoje, fez%-se história", "Povo da Horda.-Vamos homenagear", "Laceral Mão Negra", "Aliança" },
}
local call = calls[Addon.Locale == "esMX" and "esES" or Addon.Locale]

local onyxia = {
    frame = "FojjiCoreOnyxiaBar", label = "Onyxia buff",
    spell = 22888, effect = 1304452, duration = 15, icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01",
}
local might = {
    frame = "FojjiCoreMightBar", label = "Might of Stormwind",
    spell = 460939, effect = 1304678, duration = 6, icon = "Interface\\Icons\\Spell_Arcane_TeleportStormWind",
}

local function buffForYell(msg)
    if msg:find("|", 1, true) then
        msg = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", ""):gsub("|n", " ")
    end
    msg = msg:gsub("\194\160", " "):gsub("%s+", " ")
    if call then
        if msg:find(call[1]) or msg:find(call[2]) then return onyxia end
        if msg:find(call[4], 1, true) and msg:find(call[3]) then return might end
    end
    msg = msg:lower()
    if msg:find("citizens and allies", 1, true) and msg:find("history has been made", 1, true)
        or msg:find("people of the horde", 1, true) and msg:find("gather .-round and celebrate") then
        return onyxia
    end
    if msg:find("alliance", 1, true) and msg:find("slain rend blackhand", 1, true) then
        return might
    end
end

local anchorId = "Fojji Anchors - Boss Timers"
local bossBarId = "BT:[%s][All] Boss Timers"
local width, height, scale = 220, 20, 1.2
local home = { "CENTER", "CENTER", 384 * scale, (74 + height / 2) * scale }
local texture = "Interface\\AddOns\\FojjiCore\\statusbar\\FojjiForever.tga"
local blue, black = { 0.247, 0.565, 1 }, { 0, 0, 0, 0.75 }
local points = { BOTTOM = true, TOP = true, CENTER = true, LEFT = true, RIGHT = true,
    TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
local function buffIcon(buff)
    local get = C_Spell and C_Spell.GetSpellTexture
    return get and (get(buff.spell) or get(buff.effect)) or buff.icon
end
local function position()
    local p = FojjiCoreDB and FojjiCoreDB.onyxiaBar
    if type(p) == "table" and type(p[3]) == "number" and type(p[4]) == "number" then return p end
end

local function bossTimers()
    local api, rp = Addon.AuraAPI, FojjiCore and FojjiCore.RaidPacks
    if not (api and api.GetData and api.GetRegion and rp and rp.packs) then return end
    local data = api.GetData(anchorId)
    if not data or data.load and data.load.use_never then return end
    local region = api.GetRegion(anchorId)
    if not (region and region.GetEffectiveScale and region.GetCenter and region:GetCenter()) then return end
    local pack
    for key, p in pairs(rp.packs) do
        if p.bosses and next(p.bosses) and (not pack or key < pack) then pack = key end
    end
    if not pack then return end
    local sample = data.controlledChildren and data.controlledChildren[1]
    local bar = api.GetData(bossBarId:format(pack)) or sample and api.GetData(sample)
    local color
    if rp.GetGlobal and rp:GetGlobal(pack, "barColorMode") == 2 then
        color = rp:GetGlobal(pack, "barColor")
    end
    return region, data, bar, color
end

local function timerAnchor()
    local ok, region, data, bar, color = pcall(bossTimers)
    if ok and region then return region, data, bar, color end
end

local function paintBar(f, bar, color, w, h)
    local K = Addon.UIKit
    local media = LibStub and LibStub("LibSharedMedia-3.0", true)
    local sub
    for _, s in ipairs(bar and bar.subRegions or {}) do
        if s.type == "subtext" then sub = s break end
    end
    local tex = media and bar and bar.texture and media:Fetch("statusbar", bar.texture, true) or texture
    local font = media and sub and sub.text_font and media:Fetch("font", sub.text_font, true)
    local flags = sub and sub.text_fontType or "OUTLINE"
    if flags == "None" then flags = "" end
    local size = math.max(8, math.min(tonumber(sub and sub.text_fontSize) or 12, h - 3))
    K.Type(f.time, size, nil, Addon.LocalFont(font), flags)
    K.Type(f.title, size, nil, Addon.LocalFont(font), flags)
    f.time:SetText("8.8")
    local reserved = K.FullWidth(f.time) + 16
    f.title:SetWidth(0)
    f.title:SetText(Addon.Tr(onyxia.label))
    local longest = K.FullWidth(f.title)
    f.title:SetText(Addon.Tr(might.label))
    longest = math.max(longest, K.FullWidth(f.title))
    w = math.max(w, math.ceil((h + reserved + longest) / f.unit + 2) * f.unit)
    f.span = w - h - 2 * f.unit
    local room = f.span - reserved
    local prefix = f.preview and Addon.Tr("Preview") .. " · " or ""
    f.title:SetText(prefix .. f.name)
    if K.FullWidth(f.title) > room then f.title:SetText(prefix .. Addon.Tr(f.short)) end
    if K.FullWidth(f.title) > room then f.title:SetText(Addon.Tr(f.preview and "Preview" or f.short)) end
    f.title:SetWidth(math.max(1, room))
    f.tenth = nil
    color = color or bar and bar.barColor or blue
    local bg = bar and bar.backgroundColor or black
    f.track:SetTexture(tex)
    f.track:SetVertexColor(bg[1], bg[2], bg[3], bg[4] or 1)
    f.fill:SetTexture(tex)
    f.fill:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    local inset = math.max(0, math.min(0.45, (tonumber(bar and bar.zoom) or 0.32) / 2))
    f.icon:SetTexCoord(inset, 1 - inset, inset, 1 - inset)
    return w
end

local stop
local function tick(f)
    local left = f.ends - GetTime()
    if left <= 0 then stop(f) return end
    local tenth = math.max(1, math.ceil(left * 10 - 0.00001))
    if tenth ~= f.tenth then
        f.tenth = tenth
        f.time:SetText(tenth >= 50 and tostring(math.ceil(tenth / 10)) or ("%.1f"):format(tenth / 10))
    end
    local w = math.max(f.unit, Addon.UIKit.Round(f.span * left / f.duration, f.unit))
    if f.lastWidth ~= w then
        f.lastWidth = w
        f.fill:SetWidth(w)
    end
    local age = f.duration - left
    if age < 0.2 or left < 0.2 or f.fading then
        f.fading = age < 0.2 or left < 0.2
        f:SetAlpha(math.max(0, math.min(1, age * 5, left * 5)))
    end
end

local function layout(f)
    if not f.ends or f.ends <= GetTime() then return end
    local K = Addon.UIKit
    local region, data, bar, color = timerAnchor()
    local s = region and region:GetEffectiveScale() / UIParent:GetEffectiveScale() or scale
    f:SetScale(s)
    local u = K.PixelUnit(f)
    local h = K.Round(math.max(12, tonumber(bar and bar.height) or height), u)
    local w = K.Round(math.max(h + 90, tonumber(bar and bar.width) or width), u)
    f.unit = u
    w = paintBar(f, bar, color, w, h)
    f:SetSize(w, h)
    f.icon:SetSize(h - 2 * u, h - 2 * u)
    f.icon:SetPoint("LEFT", u, 0)
    f.divider:SetPoint("LEFT", h - u, 0)
    f.divider:SetSize(2 * u, h)
    f.track:SetPoint("TOPLEFT", h + u, -u)
    f.track:SetPoint("BOTTOMRIGHT", -u, u)
    f:ClearAllPoints()
    if region then
        local point = points[data.selfPoint] and data.selfPoint or "BOTTOM"
        f:SetPoint(point, region, point, 0, 0)
    else
        local p = position() or home
        f:SetPoint("CENTER", UIParent, "CENTER", p[3] / s, p[4] / s)
    end
    if f.stacked then
        local gap = math.max(0, tonumber(data and data.space) or 0)
        local grow = data and data.grow or "UP"
        local across = grow == "RIGHT" or grow == "LEFT" or grow == "HORIZONTAL"
        local step = (across and w or h) + gap
        local low = across and f:GetLeft() or f:GetBottom()
        local high = across and f:GetRight() or f:GetTop()
        local edge = (across and UIParent:GetWidth() or UIParent:GetHeight()) / s
        if low >= step and (grow == "DOWN" or grow == "LEFT" or high + step > edge) then step = -step end
        local point, parent, relative, x, y = f:GetPoint()
        f:ClearAllPoints()
        f:SetPoint(point, parent, relative, x + (across and step or 0), y + (across and 0 or step))
    end
    tick(f)
end

Addon.Movers.Register({
    id = "onyxiaBar", label = "World buffs", w = width * scale, h = height * scale, order = 36,
    icon = function() return buffIcon(onyxia) end, default = home, get = position,
    hidden = function() return timerAnchor() ~= nil end,
    set = function(v) FojjiCoreDB = FojjiCoreDB or {} FojjiCoreDB.onyxiaBar = v end,
    apply = function()
        if onyxia.bar and onyxia.bar:IsShown() then layout(onyxia.bar) end
        if might.bar and might.bar:IsShown() then layout(might.bar) end
    end,
})

stop = function(f)
    f:Hide()
    f:SetScript("OnUpdate", nil)
    f:UnregisterEvent("PLAYER_LEAVING_WORLD")
    f:UnregisterEvent("UNIT_AURA")
    f.preview, f.previousExpiry, f.ends = nil, nil, 0
    local other = (f == might.bar and onyxia or might).bar
    if other and other.stacked and other:IsShown() then
        other.stacked = nil
        layout(other)
    end
end

local function createBar(buff)
    local K = Addon.UIKit
    local f = CreateFrame("Frame", buff.frame, UIParent)
    f:Hide()
    f.ends, f.duration = 0, buff.duration
    f:SetClampedToScreen(true)
    f:SetFrameStrata("FULLSCREEN")
    f:EnableMouse(false)
    local function edge()
        local t = f:CreateTexture(nil, "BORDER")
        t:SetColorTexture(0, 0, 0, 1)
        return t
    end
    local top, bottom = edge(), edge()
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("BOTTOMRIGHT")
    K.Edges(top, bottom, edge(), edge())
    f.divider = edge()
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.track = f:CreateTexture(nil, "BACKGROUND")
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", f.track)
    f.fill:SetPoint("BOTTOMLEFT", f.track)
    f.title = f:CreateFontString(nil, "OVERLAY")
    f.title:SetWordWrap(false)
    f.title:SetTextColor(1, 1, 1)
    f.title:SetJustifyH("LEFT")
    f.title:SetPoint("LEFT", f.track, "LEFT", 5, 0)
    f.time = f:CreateFontString(nil, "OVERLAY")
    f.time:SetTextColor(1, 1, 1)
    f.time:SetPoint("RIGHT", f.track, "RIGHT", -4, 0)
    K.ScaleLayout(f, layout)
    return f
end

local function mightExpiry()
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not get then return end
    local ok, aura = pcall(get, might.spell)
    if not ok or issecretvalue and issecretvalue(aura) then return end
    if not aura then return 0 end
    if type(aura) ~= "table" then return end
    local expires = aura.expirationTime
    if issecretvalue and issecretvalue(expires) then return end
    if type(expires) == "number" then return expires end
end

local function barEvent(f, event)
    if event == "PLAYER_LEAVING_WORLD" then stop(f) return end
    if not f.previousExpiry then return end
    local expires = mightExpiry()
    if expires and expires > f.previousExpiry then stop(f) end
end

local function active(buff, now)
    local f = buff.bar
    return f and not f.preview and f:IsShown() and f.ends > now
end

local function start(buff, now, preview)
    local bar = buff.bar
    if not bar then
        bar = createBar(buff)
        buff.bar = bar
        bar:SetScript("OnEvent", barEvent)
    end
    local other = (buff == might and onyxia or might).bar
    bar.stacked = other and other:IsShown() and other.ends > now and not other.stacked
    local spellName = C_Spell and C_Spell.GetSpellName
    local name = spellName and (spellName(buff.spell) or spellName(buff.effect))
    bar.icon:SetTexture(buffIcon(buff))
    bar.preview = preview
    bar.short = buff.label
    bar.name = name or Addon.Tr(buff.label)
    bar.ends = now + buff.duration
    if buff == might and not preview then
        bar.previousExpiry = mightExpiry()
        if bar.previousExpiry then bar:RegisterUnitEvent("UNIT_AURA", "player") end
    end
    layout(bar)
    bar:RegisterEvent("PLAYER_LEAVING_WORLD")
    bar:SetScript("OnUpdate", tick)
    bar:Show()
    if not preview then buff.starts = (buff.starts or 0) + 1 end
end

local function clearPreview()
    if onyxia.bar and onyxia.bar.preview then stop(onyxia.bar) end
    if might.bar and might.bar.preview then stop(might.bar) end
end

local received, restricted = 0, 0
local yells = CreateFrame("Frame")
yells:RegisterEvent("CHAT_MSG_MONSTER_YELL")
yells:SetScript("OnEvent", function(_, _, msg)
    if IsInInstance() then return end
    received = received + 1
    if issecretvalue and issecretvalue(msg) or hasanysecretvalues and hasanysecretvalues(msg) then
        restricted = restricted + 1
        return
    end
    if type(msg) ~= "string" then return end
    local buff = buffForYell(msg)
    if not buff then return end
    local now = GetTime()
    if active(buff, now) then return end
    clearPreview()
    start(buff, now)
end)

function Addon.CheckWorldBuffs()
    Addon.Print(Addon.Tr("Since reload  ·  Outdoor NPC yells %d  ·  Restricted %d  ·  Onyxia %d  ·  Might of Stormwind %d"):format(
        received, restricted, onyxia.starts or 0, might.starts or 0))
    local now = GetTime()
    if active(onyxia, now) or active(might, now) then return end
    clearPreview()
    start(onyxia, now, true)
    start(might, now, true)
end
