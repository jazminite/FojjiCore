local Addon = FojjiCoreNS

local ART_ROOT = "Interface\\AddOns\\FojjiCore\\textures\\Speedrun\\boss\\"
local BOSS_ART = {
    ["Akil'zon"] = "akilzon",
    ["Al'ar"] = "alar",
    ["Anetheron"] = "anetheron",
    ["Anub'Rekhan"] = "n1107",
    ["Archimonde"] = "archimonde",
    ["Azgalor"] = "azgalor",
    ["Brutallus"] = "brutallus",
    ["Entropius"] = "muru",
    ["Fathom-Lord Karathress"] = "karathress",
    ["Felmyst"] = "felmyst",
    ["Gluth"] = "n1108",
    ["Gothik the Harvester"] = "n1109",
    ["Grand Warlock Alythess"] = "twins",
    ["Grand Widow Faerlina"] = "n1110",
    ["Grobbulus"] = "n1111",
    ["Gruul"] = "gruul",
    ["Gruul the Dragonkiller"] = "gruul",
    ["Gurtogg Bloodboil"] = "gurtogg",
    ["Heigan the Unclean"] = "n1112",
    ["Hex Lord Malacrass"] = "malacrass",
    ["High Astromancer Solarian"] = "solarian",
    ["High Warlord Naj'entus"] = "najentus",
    ["Hydross the Unstable"] = "hydross",
    ["Illidan"] = "illidan",
    ["Illidan Stormrage"] = "illidan",
    ["Instructor Razuvious"] = "n1113",
    ["Jan'alai"] = "janalai",
    ["Kael'thas"] = "kaelthas",
    ["Kael'thas Sunstrider"] = "kaelthas",
    ["Kalecgos"] = "kalecgos",
    ["Sathrovarr the Corruptor"] = "kalecgos",
    ["Madrigosa"] = "brutallus",
    ["Kaz'rogal"] = "kazrogal",
    ["Kel'Thuzad"] = "n1114",
    ["Kil'jaeden"] = "kiljaedan",
    ["Lady Sacrolash"] = "twins",
    ["Lady Vashj"] = "vashj",
    ["Leotheras the Blind"] = "leotheras",
    ["Loatheb"] = "n1115",
    ["M'uru"] = "muru",
    ["Maexxna"] = "n1116",
    ["Magtheridon"] = "magtheridon",
    ["Morogrim Tidewalker"] = "tidewalker",
    ["Mother Shahraz"] = "shahraz",
    ["Nalorakk"] = "nalorakk",
    ["Noth the Plaguebringer"] = "n1117",
    ["Opera Hall"] = "opera",
    ["Patchwerk"] = "n1118",
    ["Prince Malchezaar"] = "malchezar",
    ["Rage Winterchill"] = "ragewinterchill",
    ["Reliquary of Souls"] = "reliquary",
    ["Sapphiron"] = "n1119",
    ["Shade of Akama"] = "akama",
    ["Supremus"] = "supremus",
    ["Teron Gorefiend"] = "teron",
    ["Thaddius"] = "n1120",
    ["The Eredar Twins"] = "twins",
    ["Eredar Twins"] = "twins",
    ["The Four Horsemen"] = "n1121",
    ["The Illidari Council"] = "council",
    ["The Lurker Below"] = "lurker",
    ["Void Reaver"] = "voidreaver",
    ["Zul'jin"] = "zuljin",
}
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end
if not Addon.AuraAPI then return end
local K = Addon.UIKit
local W = K
local FONT, WHITE, QUESTION = K.FONT, K.WHITE, K.QUESTION
local C, paint, repaint, solid, setFont, T, Border, Surface, Tip, Icon = K.C, K.paint, K.repaint, K.solid, K.setFont, K.T, K.Border, K.Surface, K.Tip, K.Icon
local Caption, openMenu, Glyph, Sheen = K.Caption, K.openMenu, K.Glyph, K.Sheen
do
    local KT = T
    T = function(parent, size, colorName, justify) return KT(parent, size, colorName, justify, true) end
end
local CHANNELS = { "Master", "SFX", "Dialog", "Music", "Ambience" }

local Picker
local function buildPicker()
    local ROWS, ROW_H, W_ = 13, 24, 340
    local p = CreateFrame("Frame", "FojjiCoreSoundPicker", UIParent)
    p:SetSize(W_, 420)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetClampedToScreen(true)
    p:EnableMouse(true)
    Surface(p, "frame", 0.98, "accent", 0.8)
    Sheen(p, 60, 0.10)
    p:Hide()
    if Addon.EscapeCloses then Addon.EscapeCloses("FojjiCoreSoundPicker") end

    local catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("FULLSCREEN")
    catcher:Hide()
    catcher:SetScript("OnClick", function() p:Hide() end)
    p:SetScript("OnHide", function() catcher:Hide() end)

    p.title = T(p, 14, "white")
    p.title:SetPoint("TOPLEFT", 14, -12)
    p.title:SetText("Choose a sound")
    p.sub = T(p, 11, "dim")
    p.sub:SetPoint("TOPLEFT", 14, -30)
    p.sub:SetPoint("RIGHT", -14, 0)
    p.search = W.Search(p, W_ - 28, function() p.offset = 0; p:Filter() end)
    p.search:SetPoint("TOPLEFT", 14, -50)

    p.rows = {}
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, p)
        r:SetSize(W_ - 44, ROW_H)
        r:SetPoint("TOPLEFT", 14, -86 - (i - 1) * ROW_H)
        r.hl = solid(r:CreateTexture(nil, "BACKGROUND"), "accent", 0.16)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.sel = solid(r:CreateTexture(nil, "ARTWORK"), "accent", 1)
        r.sel:SetWidth(2)
        r.sel:SetPoint("TOPLEFT"); r.sel:SetPoint("BOTTOMLEFT")
        r.t = T(r, 12, "text")
        r.t:SetPoint("LEFT", 10, 0)
        r.t:SetPoint("RIGHT", -34, 0)
        r.play = W.Button(r, "", 26, 20, nil, "icon-play")
        r.play:SetPoint("RIGHT", -2, 0)
        Tip(r.play, "Preview")
        r.play:SetScript("OnClick", function()
            local e = r.entry
            if not e or not e.value or e.value == "none" then return end
            if e.path then PlaySoundFile(e.path, p.channel or "Master") return end
            FojjiCore.RaidPacks:PlaySoundValue(e.value, (p.text and p.text ~= "") and p.text or "Debuff", p.channel)
        end)
        r:SetScript("OnEnter", function(self) if self.entry and not self.entry.header then self.hl:Show() end end)
        r:SetScript("OnLeave", function(self) self.hl:Hide() end)
        r:SetScript("OnClick", function(self)
            local e = self.entry
            if not e or e.header then return end
            p:Hide()
            if p.onPick then p.onPick(e.value) end
        end)
        r:EnableMouseWheel(true)
        r:SetScript("OnMouseWheel", function(_, d) p:Scroll(d) end)
        p.rows[i] = r
    end
    p:EnableMouseWheel(true)
    p:SetScript("OnMouseWheel", function(_, d) p:Scroll(d) end)

    local bar = CreateFrame("Slider", nil, p)
    bar:SetPoint("TOPRIGHT", -12, -86)
    bar:SetSize(8, ROWS * ROW_H)
    bar:SetOrientation("VERTICAL")
    bar:SetValueStep(1)
    bar:SetObeyStepOnDrag(true)
    local track = solid(bar:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
    track:SetAllPoints()
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetSize(8, 40)
    paint(function() local r, g, b = C("accent"); thumb:SetVertexColor(r, g, b, 0.85) end)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged", function(_, v)
        v = math.floor(v + 0.5)
        if v ~= p.offset then p.offset = v; p:Render(true) end
    end)
    p.bar = bar

    function p:Scroll(d)
        local maxOff = math.max(0, #self.view - ROWS)
        self.offset = math.max(0, math.min(maxOff, (self.offset or 0) - d * 3))
        self:Render()
    end

    function p:BuildAll()
        local all = {}
        if self.voice then
            for _, l in ipairs(FojjiCore.RaidPacks:VoiceLines()) do
                all[#all + 1] = { value = "say:" .. l.name, text = "fojjiTTS |cFFFF0000" .. l.name .. "|r", find = "fojjitts " .. l.name:lower(), path = l.path }
            end
            self.all = all
            return
        end
        if self.withTTS then
            all[#all + 1] = { header = true, text = "VOICE" }
            all[#all + 1] = { value = "tts", text = "TTS" }
        end
        all[#all + 1] = { value = "none", text = "No sound" }
        local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
        local cues = self.cues or {}
        if LSM or #cues > 0 then
            all[#all + 1] = { header = true, text = "SOUNDS" }
            for _, v in ipairs(cues) do all[#all + 1] = { value = v, text = v:match("^cue:(.+)$") } end
            if LSM then
                for _, name in ipairs(LSM:List("sound")) do
                    if name ~= "None" then all[#all + 1] = { value = "lsm:" .. name, text = name } end
                end
            end
        end
        self.all = all
    end

    function p:Filter()
        local q = (self.search.box:GetText() or ""):lower()
        local view, lastHeader = {}, nil
        for _, e in ipairs(self.all) do
            if e.header then
                lastHeader = e
            elseif q == "" or (e.find or e.text:lower()):find(q, 1, true) then
                if lastHeader then view[#view + 1] = lastHeader; lastHeader = nil end
                view[#view + 1] = e
            end
        end
        self.view = view
        self:Render()
    end

    function p:Render(fromBar)
        local off = self.offset or 0
        for i, r in ipairs(self.rows) do
            local e = self.view[off + i]
            r.entry = e
            if e then
                r:Show()
                r.t:SetText(e.text)
                if e.header then
                    setFont(r.t, 10)
                    r.t:SetColorName("accent")
                    r.play:Hide()
                    r.sel:Hide()
                else
                    setFont(r.t, 12)
                    r.t:SetColorName(e.value == self.current and "white" or "text")
                    r.play:SetShown(e.value ~= "none" and not self.noPlay)
                    r.sel:SetShown(e.value == self.current)
                end
            else
                r:Hide()
            end
        end
        local maxOff = math.max(0, #self.view - ROWS)
        self.bar:SetShown(maxOff > 0)
        self.bar:SetMinMaxValues(0, maxOff)
        if not fromBar then self.bar:SetValue(off) end
        thumb:SetHeight(math.max(24, ROWS * ROW_H * ROWS / math.max(ROWS, #self.view)))
    end

    function p:Open(owner, o)
        self.current, self.text, self.channel, self.onPick = o.current, o.text or "", o.channel, o.onPick
        self.sub:SetText(o.name and Addon.Tr("for %s"):format(o.name) or "")
        self.title:SetText(o.title or "Choose a sound")
        self.noPlay = o.items ~= nil
        local cues, seen = {}, {}
        if o.withTTS then
            local offered = { "cue:Debuff", o.default or false, o.current or false }
            for i = 1, 3 do
                local v = offered[i]
                if type(v) == "string" and v:find("^cue:.") and not seen[v] then seen[v] = true; cues[#cues + 1] = v end
            end
        end
        local cueSig = table.concat(cues, "|")
        if o.items then
            self.all, self.custom = o.items, true
        elseif o.voice or self.voice or self.custom or self.withTTS ~= (o.withTTS and true or false) or not self.all or cueSig ~= self.cueSig then
            self.custom = nil
            self.voice = o.voice and true or false
            self.withTTS = o.withTTS and true or false
            self.cues, self.cueSig = cues, cueSig
            self:BuildAll()
        end
        self.search.box:SetText("")
        self.offset = 0
        self:Filter()
        for i, e in ipairs(self.view) do
            if e.value == self.current then self.offset = math.max(0, math.min(#self.view - ROWS, i - 4)) break end
        end
        self:Render()
        self:ClearAllPoints()
        local bottom = owner.GetBottom and owner:GetBottom()
        local scale = owner.GetEffectiveScale and owner:GetEffectiveScale() or 1
        if bottom and bottom * scale < 440 then
            self:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 4)
        else
            self:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -4)
        end
        catcher:Show()
        self:Show()
        self:Raise()
    end
    return p
end

local function openPicker(owner, o)
    Picker = Picker or buildPicker()
    Picker:Open(owner, o)
end

local AUDIO_LABELS = { "TTS", "Sound" }
local LIST_W = 268
local HEAD_H = 28
local ITEM_H = 23
local CAP_W = 112
local SEC_PAD = 12
local CAP_TOP = 17

local PLAY_CHOICES = { "Text to speech", "Sound file" }
local ICON_LOOKS = { "text", "icon", "largeicon", "barlarge", "bar", "barsmall", "special", "list" }
local TEXT_LOOKS = { "text", "soon", "countdown", "barlarge", "bar", "barsmall", "special", "list", "circle", "icon", "largeicon" }
local CAST_BAR_LOOKS = { "barlarge", "bar", "barsmall" }
local function lookExtras(sf, dep)
    local pw = sf == "pwStyle"
    local list = {
        { t = "color", f = pw and "pwRingColor" or "ringColor", label = "Ring colour", fallback = { 1, 0.92, 0 }, half = true, dep = dep, look = true, whenLook = { sf, { "circle" } } },
        { t = "check", f = pw and "pwRingBg" or "ringBg", label = "Background ring", half = true, dep = dep, look = true, whenLook = { sf, { "circle" } } },
    }
    if not pw then
        table.insert(list, 1, { t = "input", f = "icon", label = "Custom icon", iconPreview = true, half = true, dep = dep, look = true, whenLook = { sf, ICON_LOOKS } })
    end
    return list
end
local function rows(list)
    local out = {}
    for _, r in ipairs(list) do
        if r.extras then for _, e in ipairs(r.extras) do out[#out + 1] = e end else out[#out + 1] = r end
    end
    return out
end
local function soundRows(sw, mode, say, file, speak, extra)
    local label = sw == "tts" and "On cast" or sw == "ttsPrewarn" and "Pre-Warning" or "Sound"
    local t = {
        { t = "sound3", f = mode, sw = sw, label = label, half = true },
        { t = "input", f = say, label = "Spoken Text", dep = sw, depEq = { mode, 1 }, speak = speak, half = true },
        { t = "sound", f = file, label = "Sound file", dep = sw, depEq = { mode, 2 }, half = true },
    }
    for k, v in pairs(extra or {}) do for _, r in ipairs(t) do r[k] = v end end
    return t
end

-- the parts of an ability's timer, picked and switched on like the displays of the other tabs
local TIMER_PARTS = {
    { key = "timer", name = "Boss timer", sw = "timer", anchor = "Fojji Anchors - Boss Timers" },
    { key = "emph", name = "Emphasised", sw = "emphasize", anchor = "Fojji Anchors - Boss Timers Emphasize" },
    { key = "count", name = "Countdown", sw = "ttsCountdown" },
    { key = "active", name = "Effect bar", sw = "active", anchor = "Fojji Anchors - Progress Bars [Center]" },
}
local TABS = {
    { key = "display", name = "Display", sws = { "alert", "cast" }, also = { "style", "castStyle" }, rules = true, rows = rows({
        { t = "chips", f = "display", label = "Show as" },
        { t = "showfor", f = "display", label = "Timing", half = true, look = true },
        { t = "input", f = "alertText", label = "Text", half = true, look = true, mode = "alert" },
        { t = "input", f = "castText", label = "Text", half = true, look = true, mode = "cast" },
        { t = "color", f = "textColor", label = "Text colour", half = true, look = true, whenLook = { "display", TEXT_LOOKS } },
        { t = "color", f = "castColor", label = "Bar colour", half = true, look = true, mode = "cast", whenLook = { "display", CAST_BAR_LOOKS } },
        { extras = lookExtras("display") },
        { t = "percent", f = "alpha", label = "Opacity", half = true, look = true },
        { t = "stepper", f = "displayTime", label = "Duration", min = 0, max = 60, step = 0.5, zero = "Default duration", half = true, look = true },
        { t = "input", f = "tauntText", label = "Off-tank text", half = true, look = true, mode = "alert" },
        { t = "check", f = "who", label = "Show who it targets" },
        { t = "head", text = "Sound", needs = { "tts" } },
        { extras = soundRows("tts", "castAudio", "ttsText", "castSoundFile", "") },
        { t = "stepper", f = "soundDelay", label = "Plays", dep = "tts", min = 0, max = 10, step = 0.5, timing = true, half = true },
        { t = "sounds", f = "sounds", label = "Timed sounds" },
        { t = "head", text = "When it ends", needs = { "endAudio" }, needsCast = true },
        { extras = soundRows("endAudio", "endAudioMode", "endTtsText", "endSoundFile", " done", { needsCast = true }) },
    }) },
    { key = "prewarn", name = "Pre-Warning", sw = "prewarn", rules = true, rows = rows({
        { t = "chips", f = "pwStyle", moment = "prewarn", label = "Show as" },
        { t = "input", f = "pwText", label = "Text", half = true, look = true },
        { t = "color", f = "pwTextColor", label = "Text colour", half = true, look = true, whenLook = { "pwStyle", TEXT_LOOKS } },
        { extras = lookExtras("pwStyle") },
        { t = "stepper", f = "pwt", label = "Seconds before", min = 1, max = 30, step = 0.5, half = true, look = true },
        { t = "percent", f = "pwAlpha", label = "Opacity", half = true, look = true },
        { t = "head", text = "Sound", needs = { "ttsPrewarn" } },
        { extras = soundRows("ttsPrewarn", "pwAudio", "ttsPrewarnText", "pwSoundFile", " soon") },
        { t = "stepper", f = "pwAudioAt", label = "Seconds before", dep = "ttsPrewarn", min = 0.5, max = 30, step = 0.5, half = true },
    }) },
    { key = "timer", name = "Timer", sw = "timer", rows = {
        { t = "chips", f = "timerPart", items = TIMER_PARTS },
        { t = "input", f = "label", label = "Custom name", half = true, look = true, whenLook = { "timerPart", { "timer" } } },
        { t = "color", f = "barColor", label = "Bar colour", half = true, look = true, whenLook = { "timerPart", { "timer" } } },
        { t = "input", f = "icon", label = "Custom icon", iconPreview = true, half = true, look = true, whenLook = { "timerPart", { "timer" } } },
        { t = "stepper", f = "emphasizeAt", label = "Emphasise at", min = 3, max = 30, step = 1, half = true, look = true, whenLook = { "timerPart", { "emph" } } },
        { t = "color", f = "emphColor", label = "Emphasised colour", half = true, look = true, whenLook = { "timerPart", { "emph" } } },
        { t = "percent", f = "timerAlpha", label = "Opacity", half = true, look = true, whenLook = { "timerPart", { "timer", "emph" } } },
        { t = "stepper", f = "countdownFrom", label = "Count from", min = 3, max = 10, step = 1, suffix = "", half = true, look = true, whenLook = { "timerPart", { "count" } } },
    } },
    { key = "load", name = "Load", rows = {
        { t = "note", text = "|cFFffe066Load needs a newer version of this raid pack: import its latest version.|r", missing = { "loadRole", "roleOnly" } },
        { t = "pills", f = "loadRole", label = "Role", items = "roles" },
        { t = "classspec", f = "loadClass", label = "Class and specialization" },
        { t = "head", text = "Display", needs = { "roleOnly" } },
        { t = "check", f = "roleOnly", label = "Only for the role it's for (tanks: the tank who has to act)" },
    } },
}

local ROLE_TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\role-"
local CLASS_TEX = "Interface\\TargetingFrame\\UI-Classes-Circles"
local LOAD_ITEMS = {
    roles = {
        { key = "TANK", name = "Tank", tex = ROLE_TEX .. "tank" },
        { key = "HEALER", name = "Healer", tex = ROLE_TEX .. "healer" },
        { key = "DPS", name = "Damage", tex = ROLE_TEX .. "damage" },
    },
    classes = {},
}
do
    local roles = LOAD_ITEMS.roles
    local extended = {
        roles[1], roles[2], roles[3],
        { key = "LEADER", name = "Raid Leader", tex = ROLE_TEX .. "leader" },
        { key = "ASSIST", name = "Assist", tex = ROLE_TEX .. "assist" },
    }
    LOAD_ITEMS.roles = function(pack)
        return pack and pack.loadLeadership and extended or roles
    end
    local GRID = { WARRIOR = { 0, 0 }, MAGE = { 1, 0 }, ROGUE = { 2, 0 }, DRUID = { 3, 0 }, HUNTER = { 0, 1 },
        SHAMAN = { 1, 1 }, PRIEST = { 2, 1 }, WARLOCK = { 3, 1 }, PALADIN = { 0, 2 } }
    for _, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
        local g = GRID[class]
        local name = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or (class:sub(1, 1) .. class:sub(2):lower())
        LOAD_ITEMS.classes[#LOAD_ITEMS.classes + 1] = { key = class, name = name, tex = CLASS_TEX,
            coords = { g[1] / 4 + 0.02, (g[1] + 1) / 4 - 0.02, g[2] / 4 + 0.02, (g[2] + 1) / 4 - 0.02 } }
    end
end

local function Flash(b)
    local f = b:CreateTexture(nil, "OVERLAY", nil, 7)
    f:SetTexture(WHITE)
    f:SetAllPoints()
    f:SetBlendMode("ADD")
    f:Hide()
    local g = f:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(0.3); a:SetToAlpha(0)
    a:SetDuration(0.3)
    a:SetSmoothing("OUT")
    if g.SetToFinalAlpha then g:SetToFinalAlpha(true) end
    g:SetScript("OnFinished", function() f:Hide() end)
    g:SetScript("OnStop", function() f:Hide() end)
    paint(function() local r, gg, bb = C("accent"); f:SetVertexColor(r, gg, bb, 1) end)
    b:HookScript("OnClick", function()
        g:Stop()
        f:SetAlpha(0.3)
        f:Show()
        g:Play()
    end)
end

local CTRL_H = K.Style.height.compact

local function CustomColor(parent, onChange)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(180, CTRL_H)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.box = CreateFrame("Frame", nil, b)
    b.box:SetSize(40, CTRL_H)
    b.box:SetPoint("LEFT")
    Surface(b.box, "frame", 1, "border", 1)
    b.sw = b.box:CreateTexture(nil, "ARTWORK")
    b.sw:SetTexture(WHITE)
    b.sw:SetPoint("TOPLEFT", 2, -2); b.sw:SetPoint("BOTTOMRIGHT", -2, 2)
    b.t = T(b, 12, "text")
    b.t:SetPoint("LEFT", b.box, "RIGHT", 8, 0)
    function b:SetValue(rgb, fallback)
        self.value = type(rgb) == "table" and rgb[1] and rgb or nil
        self.fallback = fallback
        local c = self.value or fallback or { 1, 1, 1 }
        self.sw:SetVertexColor(c[1], c[2], c[3], 1)
        self.sw:SetAlpha(self.value and (c[4] or 1) or 1)
        local txt = self.value and ("#%02X%02X%02X"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) or "Pack default"
        if self.value and c[4] and c[4] < 1 then txt = txt .. "  |cFF8a8f98" .. math.floor(c[4] * 100 + 0.5) .. "%|r" end
        self.t:SetText(txt)
        self.t:SetColorName(self.value and "text" or "dim")
    end
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then onChange(false) return end
        if K.OpenColorPicker then K.OpenColorPicker(self.value or self.fallback, function(c) onChange(c) end) end
    end)
    b:SetScript("OnEnter", function(self) self.box.bd:Set("accent", 1) end)
    b:SetScript("OnLeave", function(self) self.box.bd:Set("border", 1) end)
    Tip(b, "Colour", "Click to pick. Right-click: back to the pack's colour.")
    return b
end

local function PercentSlider(parent, minV, onChange)
    local c = CreateFrame("Frame", nil, parent)
    c:SetSize(176, CTRL_H)
    c.box = CreateFrame("Frame", nil, c)
    c.box:SetSize(48, CTRL_H)
    c.box:SetPoint("RIGHT")
    Surface(c.box, "frame", 1, "border", 1)
    c.t = T(c.box, 12, "white", "CENTER")
    c.t:SetAllPoints()
    local s = CreateFrame("Slider", nil, c)
    s:SetPoint("LEFT", 0, 0)
    s:SetPoint("RIGHT", c.box, "LEFT", -10, 0)
    s:SetHeight(18)
    s:SetOrientation("HORIZONTAL")
    s:SetMinMaxValues(minV, 100)
    s:SetValueStep(1)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    s:EnableMouseWheel(true)
    local track = solid(s:CreateTexture(nil, "BACKGROUND"), "border", 1)
    track:SetPoint("LEFT"); track:SetPoint("RIGHT"); track:SetHeight(4)
    local fill = solid(s:CreateTexture(nil, "ARTWORK"), "accent", 1)
    fill:SetPoint("LEFT")
    fill:SetHeight(4)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(WHITE)
    thumb:SetVertexColor(1, 1, 1, 1)
    thumb:SetSize(8, 16)
    s:SetThumbTexture(thumb)
    local function whole() return math.max(minV, math.min(100, math.floor((s:GetValue() or 100) + 0.5))) end
    local function draw()
        local v = whole()
        c.t:SetText(v .. "%")
        fill:SetWidth(math.max(1, (s:GetWidth() or 0) * (v - minV) / (100 - minV)))
    end
    local function commit()
        local v = whole()
        if v ~= c.value then c.value = v; onChange(v / 100) end
    end
    s:SetScript("OnValueChanged", draw)
    s:SetScript("OnSizeChanged", draw)
    s:SetScript("OnMouseUp", commit)
    s:SetScript("OnMouseWheel", function(self, d)
        self:SetValue(math.max(minV, math.min(100, whole() + d * 5)))
        commit()
    end)
    s:SetScript("OnEnter", function() c.box.bd:Set("accent", 1) end)
    s:SetScript("OnLeave", function() c.box.bd:Set("border", 1) end)
    c.slider = s
    function c:SetValue(fraction)
        local v = math.max(minV, math.min(100, math.floor((tonumber(fraction) or 1) * 100 + 0.5)))
        self.value = v
        s:SetValue(v)
        draw()
    end
    return c
end

local function BoxSwitch(parent, onChange)
    return W.Switch(parent, onChange)
end

local function Check(parent, label, onChange, onReset)
    -- an on/off setting: the pill switch used everywhere else in FojjiCore, with its label
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(CTRL_H)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.sw = BoxSwitch(b, function(v) b.value = v and true or false; onChange(b.value) end)
    b.sw:SetPoint("LEFT", 0, 0)
    b.t = T(b, 13, "text")
    b.t:SetPoint("LEFT", b.sw, "RIGHT", 10, 0)
    b.t:SetPoint("RIGHT", b, "RIGHT", -14, 0)
    b.t:SetText(label or "")
    b.reset = Glyph(b, "icon-reset", 10, "warning")
    b.reset:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.reset:Hide()
    function b:Paint()
        self.t:SetColorName(self.hover and "white" or "text")
        self.sw.hover = self.hover
        self.sw:Paint()
    end
    function b:SetValue(v) self.value = v and true or false; self.sw:SetValue(self.value); self:Paint() end
    function b:SetCustom(v) self.reset:SetShown(v and true or false) end
    function b:SetLabel(text) self.t:SetText(text) end
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then if onReset then onReset() end return end
        self.sw:Click()
    end)
    b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
    paint(function() b:Paint() end)
    return b
end

local function specItems(classList)
    local out = {}
    local markers = FojjiCore and FojjiCore.SpecMarkers
    if not markers then return out end
    local picked
    if type(classList) == "string" and classList ~= "" then
        picked = {}
        for c in classList:gmatch("[^,]+") do picked[c] = true end
    end
    for _, item in ipairs(LOAD_ITEMS.classes) do
        local class = item.key
        if not picked or picked[class] then
            for _, sp in ipairs(markers[class] or {}) do
                local key, name, spells = sp[1], sp[2], sp[3]
                local icon, best = nil, -1
                for id, depth in pairs(spells or {}) do
                    if depth > best then
                        local t = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) or (GetSpellTexture and GetSpellTexture(id))
                        if t then icon, best = t, depth end
                    end
                end
                out[#out + 1] = { key = class .. ":" .. key, class = class, name = picked and name or (name .. " " .. item.name),
                    tex = icon or item.tex, coords = icon and { 0.08, 0.92, 0.08, 0.92 } or item.coords }
                if class == "DRUID" and key == "feralcombat" then
                    for _, build in ipairs({ { "DRUID_FERAL_BEAR", "Feral Bear", 5487 }, { "DRUID_FERAL_CAT", "Feral Cat", 768 } }) do
                        local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(build[3]) or (GetSpellTexture and GetSpellTexture(build[3]))
                        out[#out + 1] = { key = build[1], class = class, extra = true, name = picked and build[2] or (build[2] .. " " .. item.name),
                            tex = tex or item.tex, coords = tex and { 0.08, 0.92, 0.08, 0.92 } or item.coords }
                    end
                end
            end
        end
    end
    return out
end
LOAD_ITEMS.specs = specItems

local function LoadPills(parent, items, onChange)
    local c = CreateFrame("Frame", nil, parent)
    c.btns = {}
    c.h = 26
    local function button(i)
        local b = c.btns[i]
        if b then return b end
        b = CreateFrame("Button", nil, c)
        Surface(b, "frame", 1, "border", 1)
        b.ic = b:CreateTexture(nil, "ARTWORK")
        K.Crispen(b.ic)
        b.ic:SetSize(K.Style.icon.small, K.Style.icon.small)
        b.ic:SetPoint("LEFT", K.Style.gap.control, 0)
        b.t = T(b, K.Style.type.body, "dim", nil, true)
        b.t:SetPoint("LEFT", b.ic, "RIGHT", 6, 0)
        function b:Paint()
            if self.on then
                local r, g, bl = C("accent")
                self.bg:SetVertexColor(r, g, bl, self.hover and 0.32 or 0.2)
                self.bd:Set("accent", 0.9)
                self.t:SetColorName("white")
                self.ic:SetDesaturated(false); self.ic:SetAlpha(1)
            else
                local r, g, bl = C("frame")
                self.bg:SetVertexColor(r, g, bl, 1)
                self.bd:Set(self.hover and "dim" or "border", self.hover and 0.6 or 1)
                self.t:SetColorName(self.hover and "text" or "dim")
                self.ic:SetDesaturated(not self.hover); self.ic:SetAlpha(self.hover and 0.9 or 0.6)
            end
        end
        b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
        K.Feedback(b)
        b:SetScript("OnClick", function(self)
            local out = {}
            for _, o in ipairs(c.btns) do
                if o:IsShown() and ((o == self) ~= (o.on and true or false)) then out[#out + 1] = o.key end
            end
            for _, key in ipairs(c.unknown) do out[#out + 1] = key end
            onChange(table.concat(out, ","))
        end)
        c.btns[i] = b
        return b
    end
    c.unknown = {}
    function c:SetItems(list)
        if self.items == list then return end
        self.items, self.keys = list, {}
        for i, it in ipairs(list) do
            self.keys[it.key] = true
            local b = button(i)
            b.key = it.key
            b.ic:SetTexture(it.tex)
            if it.coords then b.ic:SetTexCoord(unpack(it.coords)) end
            b.t:SetText(it.name)
            b:Show()
        end
        for i = #list + 1, #c.btns do c.btns[i]:Hide() end
        self.count = #list
    end
    function c:Layout()
        local w = self:GetWidth() or 300
        if w < 50 then w = 300 end
        local x, y = 0, 0
        for i = 1, self.count or 0 do
            local b = self.btns[i]
            local bw = math.ceil(b.t:GetStringWidth() + 36)
            if x > 0 and x + bw > w then x = 0; y = y + CTRL_H + K.Style.gap.tight end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, -y)
            b:SetSize(bw, CTRL_H)
            x = x + bw + K.Style.gap.tight
        end
        local h = y + CTRL_H
        if self.h ~= h then self.h = h; self:SetHeight(h); if self.onResize then self.onResize(h) end end
    end
    function c:SetValue(list)
        local have = {}
        wipe(self.unknown)
        if type(list) == "string" then
            for part in list:gmatch("[^,]+") do
                if not self.keys[part] and not have[part] then self.unknown[#self.unknown + 1] = part end
                have[part] = true
            end
        end
        for i = 1, self.count or 0 do local b = self.btns[i]; b.on = have[b.key] or false; b:Paint() end
    end
    if type(items) == "table" then c:SetItems(items) end
    c:SetScript("OnSizeChanged", function(self) self:Layout() end)
    return c
end

local function ClassSpecGrid(parent, onChange)
    local c = CreateFrame("Frame", nil, parent)
    c.h = CTRL_H
    c.lines = {}
    local function pill(owner)
        local b = CreateFrame("Button", nil, owner)
        Surface(b, "frame", 1, "border", 1)
        b.ic = b:CreateTexture(nil, "ARTWORK")
        K.SnapTexture(b.ic)
        b.ic:SetSize(K.Style.icon.small, K.Style.icon.small)
        b.ic:SetPoint("LEFT", K.Style.gap.control, 0)
        b.t = T(b, K.Style.type.body, "dim", nil, true)
        b.t:SetPoint("LEFT", b.ic, "RIGHT", 6, 0)
        function b:Paint()
            local lit = self.on or self.inherit
            if lit then
                local r, g, bl = C("accent")
                self.bg:SetVertexColor(r, g, bl, self.on and (self.hover and 0.32 or 0.2) or 0.1)
                self.bd:Set("accent", self.on and 0.9 or 0.45)
                self.t:SetColorName(self.on and "white" or "text")
                self.ic:SetDesaturated(false); self.ic:SetAlpha(1)
            else
                local r, g, bl = C("frame")
                self.bg:SetVertexColor(r, g, bl, 1)
                self.bd:Set(self.hover and "dim" or "border", self.hover and 0.6 or 1)
                self.t:SetColorName(self.hover and "text" or "dim")
                self.ic:SetDesaturated(not self.hover); self.ic:SetAlpha(self.hover and 0.9 or 0.6)
            end
        end
        b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
        K.Feedback(b)
        return b
    end
    local function split(str)
        local t = {}
        if type(str) == "string" then for part in str:gmatch("[^,]+") do t[part] = true end end
        return t
    end
    local function join(t, order)
        local out = {}
        for _, k in ipairs(order) do if t[k] then out[#out + 1] = k end end
        return table.concat(out, ",")
    end
    function c:Build()
        if self.built then return end
        self.built = true
        local all = specItems(nil)
        self.specOrder = {}
        for _, it in ipairs(LOAD_ITEMS.classes) do
            local line = { class = it.key, specs = {} }
            line.cb = pill(self)
            line.cb.ic:SetTexture(it.tex); line.cb.ic:SetTexCoord(unpack(it.coords))
            line.cb.t:SetText(it.name)
            line.cb:SetScript("OnClick", function() self:Toggle(line, nil) end)
            for _, sp in ipairs(all) do
                local cls = sp.class
                if cls == it.key then
                    local b = pill(self)
                    b.key = sp.key
                    b.extra = sp.extra
                    b.ic:SetTexture(sp.tex); b.ic:SetTexCoord(unpack(sp.coords or { 0, 1, 0, 1 }))
                    b.t:SetText((sp.name:gsub("%s+" .. it.name .. "$", "")))
                    b:SetScript("OnClick", function() self:Toggle(line, b) end)
                    line.specs[#line.specs + 1] = b
                    self.specOrder[#self.specOrder + 1] = sp.key
                end
            end
            self.lines[#self.lines + 1] = line
        end
        self.classOrder = {}
        for _, it in ipairs(LOAD_ITEMS.classes) do self.classOrder[#self.classOrder + 1] = it.key end
    end
    function c:Toggle(line, spec)
        local cls, sps = split(self.classes), split(self.specs)
        if not spec then
            cls[line.class] = not cls[line.class] or nil
            for _, b in ipairs(line.specs) do sps[b.key] = nil end
        elseif cls[line.class] then
            cls[line.class] = nil
            for _, b in ipairs(line.specs) do
                if spec.extra then
                    if b.extra then sps[b.key] = (b ~= spec) or nil
                    elseif b.key == "DRUID:feralcombat" then sps[b.key] = nil
                    else sps[b.key] = true end
                else
                    sps[b.key] = (not b.extra and b ~= spec) or nil
                end
            end
        else
            sps[spec.key] = not sps[spec.key] or nil
            if sps.DRUID_FERAL_BEAR and sps.DRUID_FERAL_CAT then
                sps.DRUID_FERAL_BEAR, sps.DRUID_FERAL_CAT = nil, nil
                sps["DRUID:feralcombat"] = true
            elseif spec.key == "DRUID:feralcombat" and sps[spec.key] then
                sps.DRUID_FERAL_BEAR, sps.DRUID_FERAL_CAT = nil, nil
            elseif spec.extra and sps[spec.key] then
                sps["DRUID:feralcombat"] = nil
            end
            local every = #line.specs > 0
            for _, b in ipairs(line.specs) do if not b.extra and not sps[b.key] then every = false end end
            if every then
                cls[line.class] = true
                for _, b in ipairs(line.specs) do sps[b.key] = nil end
            end
        end
        onChange(join(cls, self.classOrder), join(sps, self.specOrder))
    end
    function c:SetValue(classes, specs)
        self.classes, self.specs = classes or "", specs or ""
        local cls, sps = split(self.classes), split(self.specs)
        for _, line in ipairs(self.lines) do
            line.cb.on = cls[line.class] or false
            line.cb:Paint()
            for _, b in ipairs(line.specs) do
                b.on = sps[b.key] or false
                b.inherit = line.cb.on
                b:Paint()
            end
        end
    end
    function c:Layout()
        local w = self:GetWidth() or 400
        if w < 50 then w = 400 end
        local cw = 0
        for _, line in ipairs(self.lines) do cw = math.max(cw, math.ceil(line.cb.t:GetStringWidth() + 36)) end
        cw = math.max(cw, 96)
        local y = 0
        for _, line in ipairs(self.lines) do
            line.cb:ClearAllPoints()
            line.cb:SetPoint("TOPLEFT", 0, -y)
            line.cb:SetSize(cw, CTRL_H)
            local x0 = cw + K.Style.gap.control
            local x = x0
            for _, b in ipairs(line.specs) do
                local bw = math.ceil(b.t:GetStringWidth() + 36)
                if x > x0 and x + bw > w then x = x0; y = y + CTRL_H + K.Style.gap.tight end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, -y)
                b:SetSize(bw, CTRL_H)
                x = x + bw + K.Style.gap.tight
            end
            y = y + CTRL_H + 4
        end
        local h = math.max(CTRL_H, y - 4)
        if self.h ~= h then self.h = h; self:SetHeight(h); if self.onResize then self.onResize(h) end end
    end
    c:SetScript("OnSizeChanged", function(self) self:Layout() end)
    return c
end

local OPACITY_FIELDS = { alpha = true, pwAlpha = true, timerAlpha = true, displayTime = true, sounds = true, who = true }

local function allowed(ab, field)
    if not field then return true end
    if field == "timerPart" or field == "display" then return true end
    if field == "soundDelay" then field = "tts" end
    if field == "mapTo" then return ab.duration ~= nil end
    if not ab.fields then return not OPACITY_FIELDS[field] end
    for _, f in ipairs(ab.fields) do if f == field then return true end end
    return false
end

-- The rim marks the format being edited. Each check marks an enabled format.
-- The switch in the editor controls availability independently of the selection.
local RAIL_H = 26
local function LookChips(parent, onToggle, onSelect)
    local c = CreateFrame("Frame", nil, parent)
    c:SetHeight(RAIL_H)
    c.chips, c.pool = {}, {}
    c.onToggle = onToggle

    -- Static samples. Only the spell texture changes between abilities.
    local function sample(b, prewarn)
        local k = b.key
        local function box(x, y, w, h, colour, alpha, sub)
            local t = solid(b:CreateTexture(nil, "ARTWORK", nil, sub or 0), colour, alpha)
            K.SnapTexture(t)
            t:SetSize(w, h)
            t:SetPoint("CENTER", b, "TOP", x, y - 17)
        end
        local function spell(x, size)
            local t = b:CreateTexture(nil, "ARTWORK", nil, 3)
            K.Crop(t)
            t:SetSize(size, size)
            t:SetPoint("CENTER", b, "TOP", x, -17)
            b.image = t
        end
        local function letters(label, size, colour, offset)
            local t = T(b, size, colour, "CENTER")
            t:SetPoint("CENTER", b, "TOP", 0, -17 + (offset or 0))
            t:SetText(label)
        end
        if k == "icon" or k == "largeicon" then
            local size = k == "icon" and 16 or 24
            box(0, 0, size + 2, size + 2, "border", 1)
            spell(0, size)
        elseif k == "text" or k == "soon" then
            letters(prewarn and k == "text" and "Aa  3" or "Aa", 17, "white")
        elseif prewarn and k == "countdown" then
            letters("3", 20, "white", 3)
            box(0, -10, 22, 2, "accent", 1)
        elseif k == "circle" then
            Glyph(b, "ui-ring", 24, "accent"):SetPoint("CENTER", b, "TOP", 0, -17)
            letters("3", 12, "white")
        elseif k == "count" then
            letters("3  2  1", 15, "warning")
        elseif k == "list" then
            for i = 0, 2 do
                local y, width = 7 - i * 7, 30 - i * 5
                box(-16, y, 5, 5, "accent", 1 - i * 0.2)
                box(-10 + width / 2, y, width, 3, "text", 0.85 - i * 0.2)
            end
        else
            local width, height, colour, fill = 44, 10, "accent", 0.65
            if k == "barlarge" then width, height = 54, 14
            elseif k == "barsmall" then width, height = 36, 7
            elseif k == "special" then width, height, colour = 52, 12, "warning"
            elseif k == "timer" then width, height, fill = 52, 10, 0.8
            elseif k == "emph" then width, height, colour, fill = 54, 14, "warning", 0.42
            elseif k == "active" then width, height, colour = 50, 10, "accent2"
            elseif k ~= "bar" then
                Glyph(b, "icon-layout", 18, "dim"):SetPoint("CENTER", b, "TOP", 0, -17)
                return
            end
            local track = width - height - 2
            local progress = math.floor(track * fill)
            local left = width / 2 - track
            box(0, 0, width + 2, height + 2, "border", 0.7)
            box(left + track / 2, 0, track, height, "frame", 1, 1)
            box(left + progress / 2, 0, progress, height, colour, 0.95, 2)
            spell((height - width) / 2, height)
        end
    end

    local function makeChip(key, prewarn)
        local b = CreateFrame("Button", nil, c)
        b.key = key
        Surface(b, "field", 0.85, "borderDim", 1)
        b.wash = solid(b:CreateTexture(nil, "BACKGROUND", nil, 1), "accent", 1)
        b.wash:SetAllPoints()
        b.t = T(b, onToggle and 12 or 13, "dim", "CENTER")
        b.t:SetWordWrap(true)
        if b.t.SetNonSpaceWrap then b.t:SetNonSpaceWrap(true) end
        if onToggle then
            sample(b, prewarn)
            b.check = K.Crispen(b:CreateTexture(nil, "OVERLAY"))
            b.check:SetTexture(K.TEX .. "icon-check")
            b.check:SetSize(14, 14)
            b.check:SetPoint("TOPRIGHT", -4, -3)
            b.t:SetPoint("TOP", 0, -32)
        else
            b.t:SetPoint("CENTER")
        end
        function b:Paint()
            if self.check then self.check:SetShown(self.on) end
            self.wash:SetAlpha(self.picked and (self.hover and 0.18 or 0.12) or (self.hover and 0.07 or 0))
            self.bd:Set(self.picked and "accent" or (self.hover and "border" or "borderDim"), 1)
            self.t:SetColorName(self.picked and "white" or ((self.on or self.hover) and "text" or "dim"))
        end
        b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
        b:SetScript("OnHide", function(self) self.hover = false end)
        b:SetScript("OnClick", function(self) onSelect(self.key) end)
        return b
    end
    function c:Build(looks, icon, prewarn)
        -- A pack may omit or reorder formats. Keep a single button for each key.
        for _, b in ipairs(self.chips) do b.used = false end
        for i, look in ipairs(looks) do
            local b = self.pool[look.key]
            if not b then
                b = makeChip(look.key, prewarn)
                self.pool[look.key] = b
            end
            if b.image and b.texture ~= icon then
                b.image:SetTexture(icon)
                b.texture = icon
            end
            b.t:SetText(look.name)
            self.chips[i], b.used = b, true
            b:Show()
        end
        for _, b in pairs(self.pool) do if not b.used then b:Hide() end end
        for i = #self.chips, #looks + 1, -1 do self.chips[i] = nil end
    end
    function c:Layout(w)
        local n = #self.chips
        w = math.floor(w or self:GetWidth() or 400)
        if w < 50 then w = 400 end
        local gap, i, y = 5, 1, 0
        local capacity = math.max(1, math.floor((w + gap) / (94 + gap)))
        while i <= n do
            -- Balance the last two rows. Short text selectors use natural widths.
            local count, height = 0, self.cellH or RAIL_H
            if onToggle then
                local left = n - i + 1
                count = math.ceil(left / math.ceil(left / capacity))
            else
                local used = 0
                for j = i, n do
                    local b = self.chips[j]
                    b.natural = math.min(w, math.ceil(K.TextWidth(b.t:GetText(), 13)) + 24)
                    if j > i and used + b.natural > w then break end
                    used, count = used + b.natural + gap, count + 1
                end
            end
            local x = 0
            for j = 1, count do
                local b = self.chips[i + j - 1]
                local bw = onToggle and (math.floor(j * (w + gap) / count) - x - gap) or b.natural
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, -y)
                b:SetWidth(bw)
                b.t:SetWidth(math.max(1, bw - 10))
                height = math.max(height, (onToggle and 39 or 10) + math.ceil(b.t:GetStringHeight() or 12))
                x = x + bw + gap
            end
            for j = i, i + count - 1 do self.chips[j]:SetHeight(height) end
            i, y = i + count, y + height + gap
        end
        self.h = math.max(1, y - gap)
        self:SetHeight(self.h)
    end
    function c:SetValue(have, picked, disabled)
        for _, b in ipairs(self.chips) do
            b.on = have[b.key] and true or false
            if b.check then
                if disabled then b.check:SetVertexColor(C("dim"))
                else b.check:SetVertexColor(0.36, 0.9, 0.5, 1) end
            end
            b.picked = b.key == picked
            b:Paint()
        end
    end
    return c
end

function Addon.CreateRaidPackPage(page, UI)
    local RP = FojjiCore.RaidPacks
    page.UI = UI
    -- mode: the list shows "abilities" (bosses with their abilities) or "sounds" (bosses for their aura sounds)
    local st = { pack = nil, sel = nil, query = "", tab = "display", mode = "abilities", collapsed = {}, variant = {}, expanded = {}, lookMode = {} }
    st.varTabs = { display = st.variant }
    function st.timesLabel(spec) return RP:CastsLabel(spec) end
    function st.setTab(key)
        st.tab = key
        st.varTabs[key] = st.varTabs[key] or {}
        st.variant = st.varTabs[key]
    end
    page.state = st
    local refresh, relayout

    local function castTime(ab) return ab.castTime or RP:GetCastTime(st.pack, ab.key) end
    local function soundLabel(v)
        if type(v) ~= "string" or v == "" or v == "none" then return "Choose a sound..." end
        return RP:SoundLabel(v)
    end
    local function openSound(owner, d)
        openPicker(owner, { current = RP:Get(st.pack, d.key, "sound"), text = RP:Get(st.pack, d.key, "text"), withTTS = true,
            default = RP:GetDefault(st.pack, d.key, "sound"),
            channel = RP:GetGlobal(st.pack, "soundChannel"), name = d.name,
            onPick = function(value) RP:Set(st.pack, d.key, "sound", value) end })
    end
    local function openLine(owner, d)
        local text = RP:Get(st.pack, d.key, "text")
        openPicker(owner, { current = (type(text) == "string" and text ~= "") and ("say:" .. text) or nil, voice = true,
            title = "Choose a voice line", channel = RP:GetGlobal(st.pack, "soundChannel"), name = d.name,
            onPick = function(value)
                local line = type(value) == "string" and value:match("^say:(.+)$")
                if line then RP:Set(st.pack, d.key, "text", line) end
            end })
    end
    local function lineLabel(pack, key)
        local text = RP:Get(pack, key, "text")
        if RP:VoiceLinePath(text) then return text end
        return "Choose a line..."
    end
    local function bossIcon(boss)
        if boss.icon then return boss.icon end
        local art = BOSS_ART[boss.name or ""] or BOSS_ART[boss.matchName or ""]
        if art then return ART_ROOT .. art end
        for _, ab in ipairs(RP:GetAbilities(st.pack, boss.key)) do
            if ab.icon and ab.icon ~= QUESTION then return ab.icon end
        end
        -- no art and no abilities yet: the pack's own icon before the question mark
        local p = RP.packs[st.pack]
        return (p and p.icon) or QUESTION
    end
    local TYPE_NAMES = {}
    for _, t in ipairs(RP.TYPES) do TYPE_NAMES[t.key] = t.name end

    local packCap = T(page, 13, "dim")
    packCap:SetPoint("TOPLEFT", 0, -61)
    packCap:SetText("")
    packCap:Hide()
    local packDD = W.Dropdown(page, 260, function(self)
        local entries = {}
        if st.pack then
            entries[1] = { text = "All packs", menuIcon = self:Artwork(), selected = st.all and true or false, onClick = function()
                st.all = true
                if not (st.sel and st.sel.kind == "pack") then
                    st.lastSel = st.sel
                    st.sel = { kind = "pack", key = "pack" }
                end
                refresh()
            end }
        end
        for _, p in ipairs(RP:GetPacks()) do
            local key = p.key
            entries[#entries + 1] = { text = p.name or key, menuIcon = self:Artwork(p), tag = p.version and ("v" .. p.version) or nil,
                selected = st.pack == key and not st.all,
                onClick = function() st.all = nil; st.pack = key; st.sel = nil; st.lastSel = nil; refresh() end }
        end
        Addon.OptionsMenu.Open(self, entries, { width = self.ideal or 260, maxRows = 10, singleLine = true })
    end)
    packDD:SetPoint("TOPLEFT", 0, -54)
    packDD:SetHeight(CTRL_H)
    packDD.packIcon = packDD:CreateTexture(nil, "ARTWORK")
    packDD.packIcon:SetSize(16, 16)
    packDD.packIcon:SetPoint("LEFT", 8, 0)
    K.Crop(packDD.packIcon)
    packDD.version = T(packDD, 11, "dim", "RIGHT")
    packDD.version:SetPoint("RIGHT", -32, 0)
    packDD.label:SetWordWrap(false)
    function packDD:Artwork(p)
        if not p then return K.TEX .. "icon-raid" end
        if p.icon and p.icon ~= 0 and p.icon ~= "" then return p.icon end
        if p.instance == 2981 then return "Interface\\Icons\\Spell_Nature_Tranquility" end
        if p.instance == 3052 then return "Interface\\Icons\\Spell_Shadow_Twilight" end
        if p.instance == 249 then return "Interface\\Icons\\INV_Misc_Head_Dragon_01" end
        return "Interface\\Icons\\INV_Misc_Book_09"
    end
    function packDD:Sync(p, packs)
        local version = p and not st.all and p.version and ("v" .. p.version)
        self.packIcon:SetShown(p ~= nil)
        if p then self.packIcon:SetTexture(self:Artwork(not st.all and p or nil)) end
        self.version:SetText(version or "")
        self.version:SetShown(version and true or false)
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", p and 32 or 9, 0)
        if version then self.label:SetPoint("RIGHT", self.version, "LEFT", -10, 0)
        else self.label:SetPoint("RIGHT", -32, 0) end
        self:SetText(not p and "No packs detected" or st.all and "All packs" or p.name or p.key)
        -- Reserve room for the widest pack so the adjacent buttons stay put.
        local want = p and 260 or 170
        for _, item in ipairs(packs) do
            local tag = item.version and K.TextWidth("v" .. item.version, 11) or 0
            want = math.max(want, K.TextWidth(Addon.Tr(item.name or item.key), 12) + tag + 102)
        end
        self.ideal = math.min(460, math.ceil(want))
    end
    local search = W.Search(page, LIST_W, function(text) st.query = (text or ""):lower(); refresh() end)
    search:SetPoint("TOPLEFT", 0, -102)
    search:SetHeight(CTRL_H)

    local layoutBtn = W.Button(page, "Edit Positions", 132, CTRL_H, nil, "icon-layout")
    layoutBtn:SetPoint("TOPRIGHT", -18, -54)
    layoutBtn:SetScript("OnClick", function() if st.pack and RP.EnterLayout then RP:EnterLayout(st.pack) end end)
    local settingsBtn = W.Button(page, "Pack settings", 122, CTRL_H, nil, "icon-gear")
    settingsBtn:SetPoint("RIGHT", layoutBtn, "LEFT", -6, 0)
    settingsBtn:Hide()
    settingsBtn:SetScript("OnClick", function()
        if not st.pack then return end
        if st.sel and st.sel.kind == "pack" then st.sel = st.lastSel; st.lastSel = nil
        else st.lastSel = st.sel; st.sel = { kind = "pack", key = "pack" } end
        refresh()
    end)
    -- the boss the current selection belongs to
    local function selectedBoss()
        local sel, p = st.sel, st.pack and RP.packs[st.pack]
        if not (sel and p) then return nil end
        if sel.kind == "pack" then sel = st.lastSel end
        if not sel then return nil end
        if sel.kind == "boss" or sel.kind == "dsounds" then return p.bosses[sel.key] end
        local e = (sel.kind == "ability" and p.abilities[sel.key]) or (sel.kind == "debuff" and p.debuffs[sel.key])
        return e and p.bosses[e.boss] or nil
    end

    local none = T(page, 13, "text")
    none:SetPoint("TOPLEFT", 0, -110)
    none:SetPoint("RIGHT", -18, 0)
    none:SetWordWrap(true)
    none:SetText("Import a Fojji raid pack and it shows up here.")

    -- The page's three views, as tabs in the top bar beside the pack: Abilities, Aura sounds and
    -- Pack settings. The open one is white with a line under it.
    local modeSeg = CreateFrame("Frame", nil, page)
    modeSeg:SetHeight(72 - CTRL_H)
    modeSeg:SetPoint("LEFT", packDD, "RIGHT", 20, 0)
    modeSeg.buttons = {}
    function modeSeg:Paint() for _, b in ipairs(self.buttons) do b:Paint() end end
    function modeSeg:SetValue(v) self.value = v; self:Paint() end
    function modeSeg.pick(i)
        if not st.pack then return end
        if i ~= 3 then st.all = nil end
        if i == 3 then
            if not (st.sel and st.sel.kind == "pack") then
                st.lastSel = st.sel
                st.sel = { kind = "pack", key = "pack" }
            end
            refresh()
            return
        end
        st.mode = i == 2 and "sounds" or "abilities"
        local boss = selectedBoss()
        if st.sel and st.sel.kind == "pack" then st.sel = st.lastSel; st.lastSel = nil end
        if st.sel and st.sel.kind == "all" then -- All stays All
        elseif boss then st.sel = { kind = st.mode == "sounds" and "dsounds" or "boss", key = boss.key }
        else st.sel = nil end
        refresh()
    end
    do
        local x = 0
        local ICONS = { "rp-list", "rp-speaker", "rp-gear" }
        for i, name in ipairs({ "Abilities", "Aura sounds", "Pack settings" }) do
            local b = CreateFrame("Button", nil, modeSeg)
            b.glyph = Glyph(b, ICONS[i], 14, "dim")
            b.glyph:SetPoint("LEFT", 0, 0)
            b.t = T(b, 13, "dim")
            b.t:SetPoint("LEFT", 21, 0)
            b.t:SetText(name)
            b.line = solid(b:CreateTexture(nil, "ARTWORK"), "accent", 1)
            K.PixelLine(b.line, false, 2)
            b.line:SetPoint("BOTTOMLEFT")
            b.line:SetPoint("BOTTOMRIGHT")
            b:SetPoint("TOPLEFT", x, 0)
            b:SetPoint("BOTTOMLEFT", x, 0)
            b:SetWidth(math.ceil((b.t:GetStringWidth() or 70) + 21))
            x = x + b:GetWidth() + (i < 3 and 24 or 0)
            function b:Paint()
                local on = modeSeg.value == i
                self.line:SetShown(on)
                self.t:SetColorName((on or self.hover) and "white" or "dim")
                self.glyph:SetColorName(on and "accent" or self.hover and "white" or "dim")
            end
            b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
            b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
            b:SetScript("OnClick", function() modeSeg.pick(i) end)
            modeSeg.buttons[i] = b
        end
        modeSeg:SetWidth(x)
    end
    modeSeg.rule = solid(page:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    Addon.UIKit.PixelLine(modeSeg.rule)
    modeSeg.rule:SetPoint("TOPLEFT", 0, -90)
    modeSeg.rule:SetPoint("TOPRIGHT", -18, -90)
    paint(function() modeSeg:Paint() end)
    modeSeg:SetValue(1)
    local list = CreateFrame("Frame", nil, page)
    list:SetPoint("TOPLEFT", 0, -134)
    list:SetPoint("BOTTOMLEFT", 0, 0)
    list:SetWidth(LIST_W)
    Surface(list, "sidebar", 0.6, "borderDim")
    local listScroll = UI.Scroll(list)
    listScroll:SetPoint("TOPLEFT", 4, -4)
    listScroll:SetPoint("BOTTOMRIGHT", -12, 4)
    local listBody = CreateFrame("Frame", nil, listScroll)
    listBody:SetSize(LIST_W - 18, 10)
    listScroll:SetScrollChild(listBody)
    listScroll:HookScript("OnSizeChanged", function(_, w) listBody:SetWidth(w) end)

    local CHILD_X = 18
    local rows = {}
    local function bossMenu(r)
        local boss = r.item
        if not boss then return end
        local p = RP.packs[st.pack]
        local entries = {
            { text = "Demo this boss", onClick = function() RP:StartDemo(st.pack, boss.key) end },
            { text = "Reset this boss", onClick = function()
                W.AskBox("Reset boss", Addon.Tr("Every ability and aura sound of %s goes back to the pack's defaults."):format(boss.name or boss.key), "Reset",
                    function() RP:ResetBoss(st.pack, boss.key); RP:ResetBoss(st.pack, boss.key, true) end)
            end },
        }
        if p and boss.dynamic then
            entries[#entries + 1] = { text = "Forget this boss", onClick = function()
                W.AskBox("Forget boss", Addon.Tr("Removes %s, its learned timers and your names for them. It comes back the next time you pull it."):format(boss.name or boss.key), "Forget",
                    function() RP:ForgetBoss(st.pack, boss.key); st.sel = nil; refresh() end)
            end }
        end
        openMenu(r, entries)
    end
    local function listRow(i)
        local r = rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, listBody)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.bg = solid(r:CreateTexture(nil, "BACKGROUND"), "panel", 0.5)
        r.bg:SetPoint("TOPLEFT", 0, 0)
        r.bg:SetPoint("BOTTOMRIGHT", 0, 1)
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hl:SetTexture(WHITE)
        r.hl:SetAllPoints(r.bg)
        r.stripe = r:CreateTexture(nil, "ARTWORK")
        r.stripe:SetTexture(WHITE)
        K.PixelLine(r.stripe, true, 2)
        r.stripe:SetPoint("TOPLEFT", r.bg, "TOPLEFT")
        r.stripe:SetPoint("BOTTOMLEFT", r.bg, "BOTTOMLEFT")
        r.guide = solid(listBody:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        Addon.UIKit.PixelLine(r.guide, true)
        r.changed = r:CreateTexture(nil, "OVERLAY")
        r.changed:SetTexture(WHITE)
        r.changed:SetVertexColor(1, 0.85, 0.3, 1)
        r.changed:SetSize(5, 5)
        r.chev = Glyph(r, "icon-chevron-right", 12, "dim")
        r.fold = CreateFrame("Button", nil, r)
        r.fold:SetPoint("TOPLEFT"); r.fold:SetPoint("BOTTOMLEFT")
        r.fold:SetWidth(18)
        r.fold:SetScript("OnClick", function()
            if r.kind ~= "boss" or not r.item then return end
            st.collapsed[r.item.key] = (st.collapsed[r.item.key] == false)
            refresh()
        end)
        r.fold:SetScript("OnEnter", function() r.chev:SetColorName("white", 1) end)
        r.fold:SetScript("OnLeave", function() r:Paint() end)
        r.icon = Icon(r, 18)
        r.name = T(r, 12, "text")
        r.tag = T(r, 12, "dim", "RIGHT")
        r.speaker = Glyph(r, "icon-speaker", 12, "dim", 0.9)
        function r:Paint()
            local kind = self.kind
            local folder = kind == "boss" or kind == "all"
            if kind == "head" then
                self.bg:Hide(); self.stripe:Hide(); self.hl:SetVertexColor(0, 0, 0, 0)
                self.name:SetColorName("dim")
                return
            end
            local sel = st.sel and self.item and st.sel.key == self.item.key
                and (st.sel.kind == kind or (kind == "boss" and st.sel.kind == "dsounds"))
            self.bg:SetShown(not folder and kind ~= "dsounds")
            local pr, pg, pb = C("panel")
            self.bg:SetVertexColor(pr, pg, pb, 0.5)
            local ar, ag, ab = C("accent")
            if sel then self.hl:SetVertexColor(ar, ag, ab, 0.16)
            elseif self.hover then self.hl:SetVertexColor(1, 1, 1, 0.05)
            else self.hl:SetVertexColor(0, 0, 0, 0) end
            self.stripe:SetVertexColor(ar, ag, ab, 1)
            self.stripe:SetShown(sel and true or false)
            if kind == "boss" then
                self.name:SetColorName((sel or self.hover) and "white" or (self.dim and "dim" or "text"))
            elseif kind == "all" then
                self.name:SetColorName((sel or self.hover) and "white" or "text")
            elseif kind == "dsounds" then
                self.name:SetColorName((sel or self.hover) and "white" or "text")
                self.chev:SetColorName((sel or self.hover) and "white" or "accent", 1)
                return
            else
                self.name:SetColorName((sel or self.hover) and "white" or (self.dim and "dim" or "text"))
            end
            self.chev:SetColorName(self.hover and "white" or "accent", 0.9)
        end
        r:SetScript("OnEnter", function(self)
            self.hover = true
            self:Paint()
            -- what the number and the yellow mark on a boss mean
            if self.kind == "boss" and self.item and GameTooltip then
                local key = self.item.key
                local nA, nD = #RP:GetAbilities(st.pack, key), #RP:GetDebuffs(st.pack, key)
                local changed = RP:CountCustomized(st.pack, key) + RP:CountCustomizedDebuffs(st.pack, key)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Addon.TrText(self.item.name or key), 1, 1, 1)
                GameTooltip:AddLine(Addon.TrText(nA .. (nA == 1 and " ability" or " abilities") .. ", " .. nD .. (nD == 1 and " aura sound" or " aura sounds")), 0.75, 0.78, 0.82)
                if changed > 0 then GameTooltip:AddLine(Addon.TrText(changed .. " changed"), 1, 0.88, 0.4) end
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            self.hover = false
            self:Paint()
            if GameTooltip and GameTooltip:GetOwner() == self then GameTooltip:Hide() end
        end)
        r:SetScript("OnClick", function(self, button)
            if not self.item or self.kind == "head" then return end
            local kind = self.kind
            if kind == "boss" then
                if button == "RightButton" then bossMenu(self) return end
                local kindNow = st.mode == "sounds" and "dsounds" or "boss"
                local same = st.sel and st.sel.kind == kindNow and st.sel.key == self.item.key
                st.folded = (same and st.folded ~= self.item.key) and self.item.key or nil
                st.sel = { kind = kindNow, key = self.item.key }
            elseif kind == "all" then
                st.sel = { kind = "all", key = "all" }
            elseif kind == "ability" or kind == "dsounds" then
                st.folded = nil
                st.sel = { kind = kind, key = self.item.key }
            elseif kind == "pack" then
                st.sel = { kind = "pack", key = "pack" }
            end
            refresh()
        end)
        rows[i] = r
        return r
    end

    local function matches(item)
        local q = st.query
        if not q or q == "" then return true end
        return (item.name or ""):lower():find(q, 1, true) ~= nil or tostring(item.spellID or ""):find(q, 1, true) ~= nil
            or (RP:GetName(st.pack, item.key) or ""):lower():find(q, 1, true) ~= nil
    end

    local function refreshList()
        local entries = {}
        local function add(kind, item, depth)
            entries[#entries + 1] = { kind = kind, item = item, depth = depth or 0 }
        end
        local q = st.query ~= ""
        local open = selectedBoss()
        local sounds = st.mode == "sounds"
        local all = st.sel and st.sel.kind == "all"
        do
            local total = 0
            for _, b in ipairs(RP:GetBosses(st.pack)) do
                total = total + (sounds and #RP:GetDebuffs(st.pack, b.key) or #RP:GetAbilities(st.pack, b.key))
            end
            local p_ = RP.packs[st.pack]
            add("all", { key = "all", name = "All bosses", icon = p_ and p_.icon or QUESTION, count = total })
        end
        for _, boss in ipairs(RP:GetBosses(st.pack)) do
            local abilities, debuffs = {}, {}
            for _, ab in ipairs(RP:GetAbilities(st.pack, boss.key)) do if matches(ab) then abilities[#abilities + 1] = ab end end
            for _, d in ipairs(RP:GetDebuffs(st.pack, boss.key)) do if matches(d) then debuffs[#debuffs + 1] = d end end
            local hits = sounds and #debuffs or #abilities
            if not q or hits > 0 or matches(boss) then
                add("boss", boss)
                -- only the selected boss shows its abilities (all matches while searching)
                if not sounds and (q or (open and open.key == boss.key and st.folded ~= boss.key)) then
                    for _, ab in ipairs(abilities) do add("ability", ab, 1) end
                end
            end
        end
        local y = 0
        local w = listBody:GetWidth() or (LIST_W - 18)
        for i, e in ipairs(entries) do
            local r = listRow(i)
            r.kind, r.item = e.kind, e.item
            local folder = e.kind == "boss" or e.kind == "all"
            local h = folder and 23 or (e.kind == "head" and 22 or 21)
            if e.kind == "boss" and i > 1 then y = y + 2 end
            if e.kind == "dsounds" then y = y + 3 end

            local x = e.depth == 0 and 0 or (CHILD_X + (e.depth - 1) * 14)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", x, -y)
            r:SetSize(w - x, h)
            for _, part in ipairs({ r.icon, r.name, r.tag, r.changed, r.speaker, r.chev }) do part:ClearAllPoints() end
            r.chev:Hide(); r.icon:Show(); r.changed:Hide(); r.speaker:Hide(); r.dim = false
            r.fold:Hide()
            r.tag:SetText("")
            setFont(r.name, 11)
            r.guide:ClearAllPoints()
            if e.depth > 0 then
                r.guide:SetPoint("TOPLEFT", listBody, "TOPLEFT", x - 9, -y)
                r.guide:SetHeight(h)
                r.guide:Show()
            else
                r.guide:Hide()
            end
            if r.line then r.line:Hide() end
            if e.kind == "head" then
                r.icon:Hide()
                r.name:SetPoint("LEFT", 6, -1)
                setFont(r.name, 11)
                r.name:SetText("BOSS ENCOUNTERS")
                if not r.line then r.line = solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 1); Addon.UIKit.PixelLine(r.line) end
                r.line:ClearAllPoints()
                r.line:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
                r.line:SetPoint("RIGHT", -6, 0)
                r.line:Show()
            elseif e.kind == "dsounds" then
                r.icon:Hide()
                r.chev:Show()
                r.chev:SetTexture(K.TEX .. "icon-speaker")
                r.chev:SetSize(14, 14)
                r.chev:SetPoint("LEFT", 8, 0)
                r.name:SetPoint("LEFT", 30, 0)
                r.name:SetPoint("RIGHT", -40, 0)
                r.name:SetText("Debuff Sounds")
                local on, changed = 0, false
                for _, d in ipairs(RP:GetDebuffs(st.pack, e.item.key)) do
                    if RP:Get(st.pack, d.key, "enabled") then on = on + 1 end
                    if RP:IsCustomized(st.pack, d.key) then changed = true end
                end
                r.tag:SetPoint("RIGHT", -7, 0)
                r.tag:SetText(on .. "/" .. e.item.count)
                if changed then r.changed:SetPoint("RIGHT", r.tag, "LEFT", -5, 0); r.changed:Show() end
            elseif folder then
                local item = e.item
                r.icon:SetSize(16, 16)
                r.icon:SetPoint("LEFT", 6, 0)
                r.name:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
                r.name:SetPoint("RIGHT", -40, 0)
                r.tag:SetPoint("RIGHT", -6, 0)
                if e.kind == "boss" then
                    setFont(r.name, 12)
                    r.icon:SetIcon(bossIcon(item))
                    r.name:SetText(item.name or item.key)
                    local n = RP:CountCustomized(st.pack, item.key) + RP:CountCustomizedDebuffs(st.pack, item.key)
                    if st.mode == "sounds" then
                        local ds, on = RP:GetDebuffs(st.pack, item.key), 0
                        for _, d in ipairs(ds) do if RP:Get(st.pack, d.key, "enabled") then on = on + 1 end end
                        r.tag:SetText(tostring(#ds))
                        r.dim = #ds == 0
                        n = RP:CountCustomizedDebuffs(st.pack, item.key)
                    else
                        r.tag:SetText(tostring(#RP:GetAbilities(st.pack, item.key)))
                        r.dim = #RP:GetAbilities(st.pack, item.key) == 0
                        n = RP:CountCustomized(st.pack, item.key)
                    end
                    if n > 0 then
                        r.changed:SetPoint("RIGHT", r.tag, "LEFT", -6, 0)
                        r.changed:Show()
                    end
                    if RP:IsDemoRunning(st.pack, item.key) then r.tag:SetText("|cFF5cff8ademo|r") end
                else
                    r.icon:SetIcon(item.icon)
                    r.name:SetText(item.name)
                    setFont(r.name, 12)
                    r.tag:SetText(tostring(item.count))
                end
            else
                local item = e.item
                r.icon:SetSize(14, 14)
                r.icon:SetPoint("LEFT", 7, 0)
                r.icon:SetIcon(item.icon)
                r.name:SetPoint("LEFT", r.icon, "RIGHT", 7, 0)
                r.name:SetPoint("RIGHT", -18, 0)
                if e.kind == "ability" then
                    r.name:SetText(RP:GetName(st.pack, item.key))
                    r.dim = RP:IsOff(st.pack, item.key)
                    local mapped = item.duration and RP:GetDurationMap(st.pack, item.boss, item.duration)
                    if mapped then
                        r.name:SetPoint("RIGHT", -8, 0)
                        r.name:SetText(RP:GetName(st.pack, item.key) .. "  |cFF8a8f98= " .. RP:GetName(st.pack, mapped) .. "|r")
                    end
                else
                    r.name:SetText(item.name)
                    local on = RP:Get(st.pack, item.key, "enabled")
                    r.speaker:SetShown(on and true or false)
                    r.dim = not on
                end
                if RP:IsCustomized(st.pack, item.key) then
                    r.changed:SetPoint("RIGHT", -8, 0)
                    r.changed:Show()
                end
            end
            -- a long name wraps onto more lines instead of being cut
            if e.kind == "boss" or e.kind == "ability" then
                r.name:SetWordWrap(true)
                local th = r.name:GetStringHeight() or 0
                if th > 17 then
                    h = math.ceil(th + 9)
                    r:SetHeight(h)
                    if e.depth > 0 then r.guide:SetHeight(h) end
                end
            else
                r.name:SetWordWrap(false)
            end
            r:Show()
            r:Paint()
            y = y + h
        end
        for i = #entries + 1, #rows do rows[i]:Hide(); rows[i].guide:Hide(); rows[i].item = nil end
        listBody:SetHeight(math.max(10, y + 6))
    end

    local EDITOR_MAX = 690
    local editor = CreateFrame("Frame", nil, page)
    editor:SetPoint("TOPLEFT", search, "TOPRIGHT", 12, 0)
    editor:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 12, 0)
    editor:SetWidth(EDITOR_MAX)

    local current, layer
    local head = CreateFrame("Frame", nil, editor)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(38)
    head.icon = Icon(head, 34)
    head.icon:SetPoint("TOPLEFT", 0, -2)
    head.name = T(head, 16, "white", nil, true)
    head.name:SetPoint("TOPLEFT", head.icon, "TOPRIGHT", 10, -1)
    head.sub = T(head, 10, "dim")
    head.sub:SetPoint("BOTTOMLEFT", head.icon, "BOTTOMRIGHT", 10, 1)
    function head.sub:SetTags(tags)
        local out = {}
        for _, tag in ipairs(tags) do
            local c = tag.color
            out[#out + 1] = c and ("|cFF%02x%02x%02x%s|r"):format(math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255), tag.text) or tag.text
        end
        self:SetText(table.concat(out, "  ·  "))
    end
    head.btns = CreateFrame("Frame", nil, head)
    head.btns:SetPoint("RIGHT", 0, 0)
    head.btns:SetSize(10, CTRL_H)
    head.name:SetPoint("RIGHT", head.btns, "LEFT", -8, 0)
    head.sub:SetPoint("RIGHT", head.btns, "LEFT", -8, 0)
    local YELLOW, ORANGE, BLUE = { 1, 0.88, 0.4 }, { 1, 0.6, 0.24 }, { 0.31, 0.76, 0.97 }
    local preview = W.Button(head.btns, "Preview", 86, CTRL_H, nil, "icon-play")
    local view = W.Button(head.btns, "View", 70, CTRL_H, nil, "icon-eye")
    view:SetScript("OnClick", function()
        if RP:IsViewing() then RP:StopView()
        else
            local ab = current()
            if ab then
                local vi = layer(ab)
                local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
                RP:ViewAbility(st.pack, ab.key, v and RP:CastsExample(v.casts) or nil)
            end
        end
        refresh()
    end)
    local resetOne = W.Button(head.btns, "Reset ability", 124, CTRL_H, nil, "icon-reset")
    local demoBoss = W.Button(head.btns, "Demo", 82, CTRL_H, nil, "icon-play")
    local resetBoss = W.Button(head.btns, "Reset boss", 104, CTRL_H, nil, "icon-reset")
    local forgetBoss = W.Button(head.btns, "Forget boss", 112, CTRL_H, nil, "icon-minus")
    local resetDs = W.Button(head.btns, "Reset boss", 104, CTRL_H, nil, "icon-reset")
    resetDs:SetScript("OnClick", function()
        local boss = selectedBoss()
        if not boss then return end
        W.AskBox("Reset aura sounds", Addon.Tr("Every aura sound of %s goes back to the pack's defaults."):format(boss.name or boss.key), "Reset",
            function() RP:ResetBoss(st.pack, boss.key, true) end)
    end)
    Tip(resetOne, "Reset ability", "Restore all pack defaults for this ability, including its cast rules.")
    local function VolumeControl(parent, label, read, setOn, setVolume)
        local dg = CreateFrame("Frame", nil, parent)
        local BAR_W = 150
        dg.sw = BoxSwitch(dg, function(v)
            setOn(v and true or false)
            dg:Sync()
        end)
        dg.sw:SetPoint("LEFT", 0, 0)
        if label then
            dg.t = T(dg, 13, "text")
            dg.t:SetPoint("LEFT", dg.sw, "RIGHT", 8, 0)
            dg.t:SetText(label)
        end
        dg.bar = CreateFrame("Frame", nil, dg)
        dg.bar:SetSize(BAR_W, CTRL_H)
        dg.bar:SetPoint("RIGHT", 0, 0)
        Surface(dg.bar, "frame", 1, "border", 1)
        local s = CreateFrame("Slider", nil, dg.bar)
        s:SetPoint("TOPLEFT", 1, -1)
        s:SetPoint("BOTTOMRIGHT", -1, 1)
        s:SetOrientation("HORIZONTAL")
        s:SetMinMaxValues(0, 100)
        s:SetValueStep(1)
        s:SetObeyStepOnDrag(true)
        s:EnableMouseWheel(true)
        local fill = solid(s:CreateTexture(nil, "ARTWORK"), "accent", 0.5)
        fill:SetPoint("TOPLEFT")
        fill:SetPoint("BOTTOMLEFT")
        local thumb = s:CreateTexture(nil, "OVERLAY")
        thumb:SetTexture(WHITE)
        thumb:SetSize(2, CTRL_H - 2)
        s:SetThumbTexture(thumb)
        dg.pct = T(s, 12, "white", "RIGHT")
        dg.pct:SetPoint("RIGHT", -8, 0)
        local function show(v)
            dg.pct:SetText(math.floor(v + 0.5) .. "%")
            fill:SetWidth(math.max(1, (BAR_W - 2) * v / 100))
        end
        s:SetScript("OnValueChanged", function(_, v)
            v = math.floor(v + 0.5)
            show(v)
            if dg.loading then return end
            setVolume(v / 100)
        end)
        s:SetScript("OnMouseWheel", function(self, d)
            self:SetValue(math.max(0, math.min(100, (self:GetValue() or 0) + d * 5)))
        end)
        s:SetScript("OnEnter", function() dg.bar.bd:Set("accent", 1) end)
        s:SetScript("OnLeave", function() dg.bar.bd:Set("border", 1) end)
        dg.slider = s
        Tip(s, "Volume")
        function dg:Sync()
            local on, volume = read()
            local v = math.floor((tonumber(volume) or 1) * 100 + 0.5)
            self:SetSize(self.sw:GetWidth() + (label and (8 + K.TextWidth(label, 13)) or 0) + 12 + BAR_W, CTRL_H)
            self.sw:SetValue(on and true or false)
            self.loading = true
            s:SetValue(v)
            self.loading = false
            show(v)
            self.bar:SetAlpha(on and 1 or 0.45)
            return self
        end
        return dg
    end
    local CHANNEL_VOLUME = { Master = "Sound_MasterVolume", SFX = "Sound_SFXVolume", Dialog = "Sound_DialogVolume",
        Music = "Sound_MusicVolume", Ambience = "Sound_AmbienceVolume" }
    local function auraVolumeCVar()
        return CHANNEL_VOLUME[st.pack and RP:GetGlobal(st.pack, "soundChannel") or "Master"] or "Sound_MasterVolume"
    end
    head.aura = VolumeControl(head.btns, "Aura Sound",
        function() return st.pack and RP:GetGlobal(st.pack, "debuffSounds"), GetCVar(auraVolumeCVar()) end,
        function(v) if st.pack then RP:SetGlobal(st.pack, "debuffSounds", v) end end,
        function(v) SetCVar(auraVolumeCVar(), v) end)
    head.aura:Hide()
    st.ttsControl = function(parent)
        return VolumeControl(parent, nil,
            function()
                -- Voice alerts share the Audio & Voices preference. Ctrl+S only changes game audio.
                return not (FojjiCoreDB and FojjiCoreDB.disableTTS), GetCVar("Sound_DialogVolume")
            end,
            function(v) if FojjiCoreDB then FojjiCoreDB.disableTTS = not v end end,
            function(v)
                SetCVar("Sound_DialogVolume", v)
                if FojjiCore.ApplyTTSSettings then FojjiCore:ApplyTTSSettings() end
            end)
    end
    head.master = CreateFrame("Button", nil, head.btns)
    head.master:SetHeight(CTRL_H)
    head.master.sw = BoxSwitch(head.master, function(v)
        local ab = current()
        if ab then RP:SetOff(st.pack, ab.key, not v) end
    end)
    head.master.sw:SetPoint("RIGHT", -4, 0)
    head.master.t = T(head.master, 13, "white", "RIGHT")
    head.master.t:SetPoint("RIGHT", head.master.sw, "LEFT", -10, 0)
    head.master:SetScript("OnClick", function(self) self.sw:Click() end)
    head.master.sw:SetFrameLevel(head.master:GetFrameLevel() + 1)
    head.master:Hide()
    local function paintDemo(boss)
        local running = boss and RP:IsDemoRunning(st.pack, boss.key)
        demoBoss.label:SetText(running and "Stop demo" or "Demo")
        demoBoss:SetWidth(math.ceil((demoBoss.label:GetStringWidth() or 40) + 42))
        demoBoss:SetKind(running and "primary" or "ghost")
        local list = RP:DemoBosses(st.pack) or {}
        local has = false
        for _, k in ipairs(boss and list or {}) do if k == boss.key then has = true end end
        local ok = running or (RP:DemoAura() and has)
        demoBoss:SetEnabled(ok and true or false)
        demoBoss:SetAlpha(ok and 1 or 0.45)
        return ok, has
    end
    function head:FitAction(b, minW, maxW)
        local label = b.label
        local need = math.ceil(math.max(K.TextWidth(label:GetText(), 12), label:GetStringWidth())) + 4
        local icon = b.icon and need + 34 <= maxW
        if b.icon then
            b.icon:SetShown(icon)
            label:ClearAllPoints()
            label:SetPoint("LEFT", icon and 28 or 6, 0)
            label:SetPoint("RIGHT", -6, 0)
        end
        b:SetWidth(math.min(maxW, math.max(minW, need + (icon and 34 or 12))))
    end
    local function placeButtons(list_)
        local x = 0
        for _, b in ipairs({ preview, view, resetOne, demoBoss, resetBoss, forgetBoss, resetDs, head.master, head.aura }) do b:Hide() end
        local hw = head:GetWidth() or 0
        local total, below = -6, nil
        for _, b in ipairs(list_) do total = total + b:GetWidth() + 6 end
        if hw > 0 and total > hw and #list_ > 1 and list_[#list_] == head.aura then below = head.aura end
        for i = #list_, 1, -1 do
            local b = list_[i]
            if b ~= below then
                b:ClearAllPoints()
                b:SetPoint("RIGHT", -x, 0)
                b:Show()
                x = x + b:GetWidth() + 6
            end
        end
        head.btns:SetWidth(math.max(10, x - 6))
        if below then
            below:ClearAllPoints()
            below:SetPoint("TOPRIGHT", head.btns, "BOTTOMRIGHT", 0, -6)
            below:Show()
        end
        local extra = below and (CTRL_H + 6) or 0
        -- when the name and its tags don't fit beside the buttons, the buttons go on a line of their own
        local nameW = head.name.GetUnboundedStringWidth and head.name:GetUnboundedStringWidth() or head.name:GetStringWidth() or 0
        local subW = head.sub.GetUnboundedStringWidth and head.sub:GetUnboundedStringWidth() or head.sub:GetStringWidth() or 0
        if head.master:IsShown() then subW = 0 end
        local wrap = hw > 0 and x > 0 and (hw - 44 - x - 8 < math.max(nameW, subW))
        head.btns:ClearAllPoints()
        head.name:ClearAllPoints()
        head.sub:ClearAllPoints()
        head.name:SetPoint("TOPLEFT", head.icon, "TOPRIGHT", 10, -1)
        head.sub:SetPoint("BOTTOMLEFT", head.icon, "BOTTOMRIGHT", 10, 1)
        if wrap then
            head.btns:SetPoint("BOTTOMRIGHT", 0, extra)
            head.name:SetPoint("RIGHT", head, "RIGHT", 0, 0)
            head.sub:SetPoint("RIGHT", head, "RIGHT", 0, 0)
            head:SetHeight(38 + CTRL_H + 8 + extra)
        else
            head.btns:SetPoint("TOPRIGHT", 0, -6)
            head.name:SetPoint("RIGHT", head.btns, "LEFT", -8, 0)
            head.sub:SetPoint("RIGHT", head.btns, "LEFT", -8, 0)
            head:SetHeight(38 + extra)
        end
    end

    local rulesBar = CreateFrame("Frame", nil, editor)
    rulesBar:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
    rulesBar:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8)
    rulesBar:SetHeight(CTRL_H)
    local addRule = W.Button(rulesBar, "Add rule", 96, CTRL_H, nil, "icon-plus")
    local removeRule = W.Button(rulesBar, "Reset cast rule", 132, CTRL_H, nil, "icon-reset")
    removeRule:SetPoint("LEFT", addRule, "RIGHT", 6, 0)
    local ruleRow = CreateFrame("Frame", nil, editor)
    ruleRow:SetHeight(58)
    local ruleInput = W.Input(ruleRow, nil)
    ruleInput:SetHeight(26)
    ruleInput:SetPoint("TOPLEFT", 0, 0)
    ruleInput:SetPoint("TOPRIGHT", -78, 0)
    local ruleHint = T(ruleInput, 12, "dim")
    ruleHint:SetPoint("LEFT", 9, 0)
    ruleHint:SetText("Casts (1, 3 or 2-4 or 3+)")
    ruleInput.box:SetScript("OnTextChanged", function(self) ruleHint:SetShown(self:GetText() == "") end)
    local ruleAdd = W.Button(ruleRow, "Add", 72, 26, "primary")
    ruleAdd:SetPoint("TOPRIGHT", 0, 0)
    local ruleOdd = W.Button(ruleRow, "Odd", 56, 26)
    ruleOdd:SetPoint("BOTTOMLEFT", 0, 0)
    local ruleEven = W.Button(ruleRow, "Even", 60, 26)
    ruleEven:SetPoint("LEFT", ruleOdd, "RIGHT", 6, 0)
    local ruleCancel = W.Button(ruleRow, "Cancel", 70, 26)
    ruleCancel:SetPoint("LEFT", ruleEven, "RIGHT", 10, 0)
    ruleCancel:SetScript("OnClick", function() st.addingRule = nil; ruleInput.box:ClearFocus(); ruleInput:SetValue(""); refresh() end)

    local tabBar = CreateFrame("Frame", nil, editor)
    tabBar:SetHeight(35)
    local tabLine = solid(tabBar:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
    Addon.UIKit.PixelLine(tabLine)
    tabLine:SetPoint("BOTTOMLEFT"); tabLine:SetPoint("BOTTOMRIGHT")
    local rulesDD = W.Dropdown(rulesBar, 150, function(self)
        local ab = current()
        if not ab then return end
        local vi = layer(ab)
        local entries = { { text = "All casts", selected = vi == nil, onClick = function() st.variant[ab.key] = nil; refresh() end } }
        for i, v in ipairs(RP:GetVariants(st.pack, ab.key)) do
            local set_ = RP:IsVariantSet(st.pack, ab.key, i)
            entries[#entries + 1] = { text = st.timesLabel(v.casts), tag = (not set_) and "empty" or nil, selected = vi == i,
                onClick = function() st.variant[ab.key] = i; refresh() end }
        end
        openMenu(self, entries)
    end)
    local rulesCap = T(rulesBar, 12, "dim", "LEFT")
    rulesCap:SetText("Applies to")
    rulesBar:Hide()
    ruleRow:Hide()
    local tabBtns = {}
    local function placeTabs(w)
        w = (w and w > 50) and w or 600
        local total, widest = 0, 0
        for _, b in ipairs(tabBtns) do
            if b:IsShown() then
                total = total + 1
                widest = math.max(widest, b.want or 84)
            end
        end
        if total == 0 then return 1 end
        local cols = (widest * total <= w) and total or math.min(2, total)
        local n = 0
        for _, b in ipairs(tabBtns) do
            if b:IsShown() then
                local col, row = n % cols, math.floor(n / cols)
                local x = math.floor(w * col / cols)
                b:SetWidth(math.floor(w * (col + 1) / cols) - x)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, -row * (CTRL_H + 2))
                n = n + 1
            end
        end
        return math.ceil(n / cols) * (CTRL_H + 2) - 2
    end
    tabBar:SetScript("OnSizeChanged", function(self, w)
        if self:GetParent() == editor and self:GetHeight() > 2 then
            local h = placeTabs(w)
            if math.abs(h - self:GetHeight()) > 0.5 then self:SetHeight(h) end
        end
    end)
    for i, tab in ipairs(TABS) do
        local b = CreateFrame("Button", nil, tabBar)
        b:SetHeight(CTRL_H)
        Surface(b, "frame", 1, "border", 1)
        b.t = T(b, 12, "dim", "CENTER")
        b.t:SetPoint("CENTER", 0, 0)
        b.t:SetText(tab.name)
        -- Reserve both indicator positions even when off, so edits never move the tabs.
        b.dot = b:CreateTexture(nil, "OVERLAY")
        b.dot:SetTexture(WHITE)
        b.dot:SetSize(5, 5)
        b.dot:SetPoint("RIGHT", b.t, "LEFT", -6, 0)
        b.dot:Hide()
        b.mark = b:CreateTexture(nil, "OVERLAY")
        b.mark:SetTexture(WHITE)
        b.mark:SetSize(5, 5)
        b.mark:SetPoint("LEFT", b.t, "RIGHT", 6, 0)
        b.mark:SetVertexColor(1, 0.88, 0.4, 1)
        b.mark:Hide()
        b.sws, b.fields = {}, {}
        for _, r in ipairs(tab.rows or {}) do
            if (r.t == "head" or r.t == "sound3") and r.sw then b.sws[#b.sws + 1] = r.sw end
            if r.sw then b.fields[#b.fields + 1] = r.sw end
            if r.f == "timerPart" then
                -- The timer tab has four independent switches, including its main switch.
                for _, part in ipairs(r.items) do
                    if part.sw ~= tab.sw then
                        b.sws[#b.sws + 1] = part.sw
                        b.fields[#b.fields + 1] = part.sw
                    end
                end
            elseif r.t == "classspec" then
                b.fields[#b.fields + 1] = "loadSpec"
            elseif r.t == "sounds" then
                b.sws[#b.sws + 1] = r.f
            end
            if r.f and r.f ~= "display" then b.fields[#b.fields + 1] = r.f end
        end
        for _, f in ipairs(tab.sws or {}) do b.sws[#b.sws + 1] = f; b.fields[#b.fields + 1] = f end
        for _, f in ipairs(tab.also or {}) do b.fields[#b.fields + 1] = f end
        st.tabFields = st.tabFields or {}
        st.tabFields[tab.key] = b.fields
        if tab.sw then b.sws[#b.sws + 1] = tab.sw; b.fields[#b.fields + 1] = tab.sw end
        function b:Paint()
            local on = st.tab == tab.key
            if not self.line then
                self.line = self:CreateTexture(nil, "OVERLAY")
                self.line:SetTexture(WHITE)
                self.line:SetHeight(2)
                self.line:SetPoint("BOTTOMLEFT", 0, 0)
                self.line:SetPoint("BOTTOMRIGHT", 0, 0)
            end
            local pr, pg, pb = C("panel")
            if on then
                local ar, ag, ab = C("accent")
                self.bg:SetVertexColor(pr + (ar - pr) * 0.11, pg + (ag - pg) * 0.11, pb + (ab - pb) * 0.11, 1)
            else self.bg:SetVertexColor(1, 1, 1, self.hover and 0.06 or 0.025) end
            self.bd:Set("borderDim", 0)
            self.line:SetShown(on)
            self.line:SetVertexColor(C("accent"))
            self.t:SetColorName(on and "white" or (self.hover and "text" or "dim"))
        end
        Flash(b)
        b:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
        b:SetScript("OnClick", function() st.setTab(tab.key); refresh() end)
        b.def = tab
        tabBtns[i] = b
    end

    local scroll = UI.Scroll(editor)
    scroll:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(500, 10)
    scroll:SetScrollChild(body)
    page.scroll = scroll
    local layoutEditor
    scroll:SetScript("OnSizeChanged", function(_, w) body:SetWidth(w); if layoutEditor then layoutEditor() end end)

    function current()
        local sel = st.sel
        local p = sel and RP.packs[st.pack]
        if not p then return nil end
        if sel.kind == "ability" then return p.abilities[sel.key] end
        if sel.kind == "boss" then
            local k = st.expanded[sel.key]
            return k and p.abilities[k]
        end
    end
    function layer(ab)
        local vi = st.variant[ab.key]
        if vi and not RP:GetVariants(st.pack, ab.key)[vi] then st.variant[ab.key] = nil; vi = nil end
        return vi
    end
    -- Scope is part of the fixed header. Display and Pre-Warning keep separate selections.
    function rulesBar:Place(ab)
        self:Hide()
        ruleRow:Hide()
        if st.addingRule and (not ab or st.addingRule ~= ab.key or st.addingTab ~= st.tab) then
            st.addingRule = nil
            ruleInput.box:ClearFocus()
            ruleInput:SetValue("")
        end
        if not ab then return head end
        if st.addingRule then
            ruleRow:ClearAllPoints()
            ruleRow:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -8)
            ruleRow:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -8)
            ruleRow:Show()
            return ruleRow
        end
        local vi = layer(ab)
        local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
        local w, h = head:GetWidth(), CTRL_H
        head:FitAction(addRule, 96, math.floor(w * 0.43))
        if v then head:FitAction(removeRule, 132, w - addRule:GetWidth() - 6) end
        local label = math.ceil(rulesCap:GetStringWidth()) + 10
        local buttons = addRule:GetWidth() + (v and (removeRule:GetWidth() + 6) or 0)
        local wrap = w < label + 120 + 8 + buttons
        local space = w - label - (wrap and 0 or buttons + 8)
        self:SetHeight(wrap and (2 * h + 6) or h)
        rulesCap:ClearAllPoints()
        rulesCap:SetPoint("LEFT", self, "TOPLEFT", 0, -h / 2)
        rulesDD:ClearAllPoints()
        rulesDD:SetPoint("TOPLEFT", label, 0)
        rulesDD:SetSize(wrap and space or math.min(196, space), h)
        rulesDD:SetText(v and ("|cFFffe066" .. st.timesLabel(v.casts) .. "|r") or "All casts")
        addRule:ClearAllPoints()
        if wrap then addRule:SetPoint("TOPLEFT", 0, -h - 6)
        else addRule:SetPoint("LEFT", rulesDD, "RIGHT", 8, 0) end
        removeRule:SetShown(v ~= nil)
        self:Show()
        return self
    end
    local function get(ab, field)
        local vi = layer(ab)
        if vi then return RP:GetVariantValue(st.pack, ab.key, vi, field) end
        return RP:Get(st.pack, ab.key, field, true, true)
    end
    local function isCustom(ab, field)
        local vi = layer(ab)
        if vi then return RP:IsVariantSet(st.pack, ab.key, vi, field) end
        return RP:IsCustomized(st.pack, ab.key, field)
    end
    -- the display being edited in a "Show as" row, and whether it is switched on
    st.look = {}
    st.lookSwitch = { style = "alert", castStyle = "cast", pwStyle = "prewarn" }
    -- the displays of a part that are on (none while the part itself is off)
    st.partItems = { timerPart = TIMER_PARTS }
    -- the choices a row offers: the pack's looks, or (Timer) its parts
    function st.modes(ab, key)
        local m = {}
        if allowed(ab, "style") then
            for _, l in ipairs(RP:GetLooks("alert", st.pack)) do if l.key == key then m.alert = true end end
        end
        if allowed(ab, "castStyle") and castTime(ab) then
            for _, l in ipairs(RP:GetLooks("cast", st.pack)) do if l.key == key then m.cast = true end end
        end
        return m
    end
    function st.modeOf(ab, key)
        if not key then return "alert" end
        local m = st.modes(ab, key)
        if m.cast and st.looksOn(ab, "castStyle")[key] then return "cast" end
        if m.alert and st.looksOn(ab, "style")[key] then return "alert" end
        local want = st.lookMode[ab.key .. "|" .. key]
        if want and m[want] then return want end
        if m.alert and m.cast and RP:GetDefault(st.pack, ab.key, "cast") then
            local packCast = "," .. tostring(RP:GetDefault(st.pack, ab.key, "castStyle") or "") .. ","
            local packAlert = "," .. tostring(RP:GetDefault(st.pack, ab.key, "style") or "") .. ","
            local inAlert = RP:GetDefault(st.pack, ab.key, "alert") and packAlert:find("," .. key .. ",", 1, true)
            if packCast:find("," .. key .. ",", 1, true) and not inAlert then return "cast" end
        end
        return m.alert and "alert" or "cast"
    end
    function st.realField(ab, field)
        if field ~= "display" then return field end
        return st.modeOf(ab, (st.pickLook(ab, "display"))) == "cast" and "castStyle" or "style"
    end
    function st.choices(ab, field)
        if field == "display" then
            local out, seen = {}, {}
            for _, moment in ipairs({ "alert", "cast" }) do
                for _, l in ipairs(RP:GetLooks(moment, st.pack)) do
                    if not seen[l.key] and st.modes(ab, l.key)[moment] then seen[l.key] = true; out[#out + 1] = l end
                end
            end
            return out
        end
        local items = st.partItems[field]
        if not items then return RP:GetLooks(RP.LOOK_FIELDS[field], st.pack) end
        local out = {}
        for _, it in ipairs(items) do if allowed(ab, it.sw) then out[#out + 1] = it end end
        return out
    end
    function st.looksOn(ab, field)
        local have = {}
        if field == "display" then
            if allowed(ab, "style") then have = st.looksOn(ab, "style") end
            if allowed(ab, "castStyle") and castTime(ab) then
                for k in pairs(st.looksOn(ab, "castStyle")) do have[k] = true end
            end
            return have
        end
        if st.partItems[field] then
            for _, it in ipairs(st.partItems[field]) do if get(ab, it.sw) then have[it.key] = true end end
            return have
        end
        if get(ab, st.lookSwitch[field]) then
            for part in (get(ab, field) or ""):gmatch("[^,]+") do have[part] = true end
        end
        return have
    end
    function st.pickLook(ab, field)
        local have = st.looksOn(ab, field)
        local cur, first, firstOn = st.look[field], nil, nil
        for _, l in ipairs(st.choices(ab, field)) do
            if l.key == cur then return cur, have[cur] or false end
            first = first or l.key
            if have[l.key] and not firstOn then firstOn = l.key end
        end
        local k = firstOn or first
        return k, (k and have[k]) or false
    end
    local viewTimer
    local function liveView()
        if not RP:IsViewing() then return end
        if viewTimer then viewTimer:Cancel() end
        viewTimer = C_Timer.NewTimer(0.15, function()
            viewTimer = nil
            if not RP:IsViewing() then return end
            local ab = page:IsVisible() and current()
            if not ab then RP:StopView() return end
            local vi = layer(ab)
            local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
            RP:ViewAbility(st.pack, ab.key, v and RP:CastsExample(v.casts) or nil)
        end)
    end
    local function set(ab, field, value)
        liveView()
        local vi = layer(ab)
        if vi then RP:SetVariantField(st.pack, ab.key, vi, field, value) return end
        RP:Set(st.pack, ab.key, field, value)
    end
    local function reset(ab, field)
        liveView()
        local vi = layer(ab)
        if vi then RP:SetVariantField(st.pack, ab.key, vi, field, nil) return end
        RP:Set(st.pack, ab.key, field, RP:GetDefault(st.pack, ab.key, field))
    end

    function st.listSet(ab, field, key, on)
        local sw = st.lookSwitch[field]
        local have = st.looksOn(ab, field)
        if (have[key] or false) == (on and true or false) then return end
        have[key] = on or nil
        if not next(have) then set(ab, sw, false) return end
        local out = {}
        for _, l in ipairs(RP:GetLooks(RP.LOOK_FIELDS[field], st.pack)) do
            if have[l.key] then out[#out + 1] = l.key; have[l.key] = nil end
        end
        for k in pairs(have) do out[#out + 1] = k end
        set(ab, field, table.concat(out, ","))
        if not get(ab, sw) then set(ab, sw, true) end
    end
    function st.toggleDisplay(ab, key)
        local mode = st.modeOf(ab, key)
        if st.looksOn(ab, "display")[key] then
            st.lookMode[ab.key .. "|" .. key] = mode
            st.listSet(ab, "style", key, false)
            st.listSet(ab, "castStyle", key, false)
        else
            st.listSet(ab, mode == "cast" and "castStyle" or "style", key, true)
            st.look.display = key
        end
    end
    function st.setMode(ab, key, mode)
        if not (key and st.modes(ab, key)[mode]) then return end
        local on = st.looksOn(ab, "display")[key]
        st.lookMode[ab.key .. "|" .. key] = mode
        if on then
            st.listSet(ab, mode == "cast" and "style" or "castStyle", key, false)
            st.listSet(ab, mode == "cast" and "castStyle" or "style", key, true)
        end
    end

    local inputs = {}
    local function commitFocus()
        for _, w in ipairs(inputs) do
            if w.box:HasFocus() then w.box:ClearFocus() end
        end
    end
    local function setBound(b, field, value)
        if not b then return end
        if b.key and RP.packs[b.pack] and RP.packs[b.pack].abilities[b.key] then liveView() end
        if b.vi then RP:SetVariantField(b.pack, b.key, b.vi, field, value) return end
        RP:Set(b.pack, b.key, field, value)
    end

    local function makeRow(def)
        local r = CreateFrame("Frame", nil, body)
        r.def = def
        local function onChange(v) local ab = current(); if ab then set(ab, def.f, v) end end
        local function onReset() local ab = current(); if ab then reset(ab, def.f) end end
        if def.t == "head" then
            r.h = (def.text and 24 or 0) + (def.sw and (CTRL_H + 4) or 0)
            if def.text then
                r.title = T(r, 13, "accent")
                r.title:SetPoint("TOPLEFT", 0, -5)
                r.title:SetText(def.text)
                r.line = solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
                Addon.UIKit.PixelLine(r.line)
                r.line:SetPoint("LEFT", r.title, "RIGHT", 8, 0)
                r.line:SetPoint("RIGHT", r, "RIGHT", 0, 0)
            end
            if def.sw then
                r.cb = Check(r, def.check or def.text, function(v) local ab = current(); if ab then set(ab, def.sw, v) end end,
                    function() local ab = current(); if ab then reset(ab, def.sw) end end)
                r.cb:SetPoint("BOTTOMLEFT", 0, 2)
                r.cb:SetPoint("RIGHT")
            end
            function r:Bind(ab)
                if def.sw then
                    self.cb:SetValue(get(ab, def.sw))
                    self.cb:SetCustom(isCustom(ab, def.sw))
                    if def.check == "Enable" then self.cb:SetLabel(get(ab, def.sw) and "Enabled" or "Off") end
                end
            end
            return r
        end
        if def.t == "note" then
            r.h = 18
            r.text = T(r, 11, "dim")
            r.text:SetPoint("TOPLEFT", 0, -2)
            r.text:SetPoint("RIGHT")
            r.text:SetWordWrap(true)
            r.text:SetText(def.text)
            function r:Bind() end
            return r
        end
        if def.t == "check" then
            r.h = def.half and (CTRL_H + CAP_TOP) or (CTRL_H + 2)
            r.w = Check(r, def.label, onChange, onReset)
            r.w:SetPoint("BOTTOMLEFT", 0, 0)
            r.w:SetPoint("RIGHT")
            if def.tip then Tip(r.w, def.label, def.tip) end
            function r:Bind(ab)
                self.w:SetValue(get(ab, def.f))
                self.w:SetCustom(isCustom(ab, def.f))
            end
            return r
        end
        r.cap = T(r, 12, "dim")
        r.cap:SetPoint("TOPLEFT", 0, 0)
        r.cap:SetText(def.label or "")
        r.reset = W.ResetMark(r, onReset)
        r.reset:SetPoint("LEFT", r.cap, "RIGHT", 4, 0)
        r.reset:SetScale(0.8)
        r.h = CAP_TOP + CTRL_H
        if def.t == "classspec" then
            r.w = ClassSpecGrid(r, function(classes, specs)
                local ab = current()
                if not ab then return end
                set(ab, "loadClass", classes)
                set(ab, "loadSpec", specs)
            end)
            r.reset:SetScript("OnClick", function()
                local ab = current()
                if ab then reset(ab, "loadClass"); reset(ab, "loadSpec") end
            end)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT")
            r.w.onResize = function(h)
                r.h = h + CAP_TOP
                if r:IsShown() and layoutEditor and not st.laying then layoutEditor() end
            end
            function r:Bind(ab)
                self.w:Build()
                self.w:Layout()
                self.w:SetValue(get(ab, "loadClass"), get(ab, "loadSpec"))
                self.reset:SetShown(isCustom(ab, "loadClass") or isCustom(ab, "loadSpec"))
                self.h = (self.w.h or CTRL_H) + CAP_TOP
            end
        elseif def.t == "pills" then
            r.w = LoadPills(r, type(LOAD_ITEMS[def.items]) == "table" and LOAD_ITEMS[def.items] or {}, onChange)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT")
            r.w.onResize = function(h)
                r.h = h + CAP_TOP
                if r:IsShown() and layoutEditor and not st.laying then layoutEditor() end
            end
            function r:Bind(ab)
                if type(LOAD_ITEMS[def.items]) == "function" then
                    self.w:SetItems(LOAD_ITEMS[def.items](RP.packs[st.pack]))
                end
                self.w:Layout()
                self.w:SetValue(get(ab, def.f))
                self.reset:SetShown(isCustom(ab, def.f))
                self.h = (self.w.h or CTRL_H) + CAP_TOP
            end
        elseif def.t == "chips" then
            r.w = LookChips(r, function(key)
                local ab = current()
                if not ab then return end
                if def.f == "display" then st.toggleDisplay(ab, key) return end
                if def.items then
                    for _, it in ipairs(def.items) do
                        if it.key == key then set(ab, it.sw, not get(ab, it.sw)) end
                    end
                    st.look[def.f] = key
                    return
                end
                -- a part is on while at least one of its displays is: the first one switched on
                -- switches the part on, the last one switched off switches it off
                local sw = st.lookSwitch[def.f]
                local have = st.looksOn(ab, def.f)
                if have[key] then
                    have[key] = nil
                    if not next(have) then set(ab, sw, false) return end
                else
                    have[key] = true
                    st.look[def.f] = key
                end
                local out = {}
                for k in pairs(have) do out[#out + 1] = k end
                set(ab, def.f, table.concat(out, ","))
                if not get(ab, sw) then set(ab, sw, true) end
            end, function(key)
                st.look[def.f] = key
                refresh()
            end)
            r.w:SetPoint("TOPLEFT", 0, 0)
            r.cap:Hide()
            function r:Bind(ab)
                local looks = st.choices(ab, def.f)
                local vi = layer(ab)
                local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
                local icon = RP:IconFor(st.pack, ab.key, v and RP:CastsExample(v.casts) or nil)
                self.w:Build(looks, icon or ab.icon or QUESTION, def.f == "pwStyle")
                self.w:SetWidth(self:GetWidth())
                self.w:Layout(self:GetWidth())
                self.w:SetValue(st.looksOn(ab, def.f), (st.pickLook(ab, def.f)), RP:IsOff(st.pack, ab.key))
                self.reset:Hide()
                self.h = self.w.h or RAIL_H
            end
        elseif def.t == "sound3" then
            r.w = LookChips(r, nil, function(key)
                local ab = current()
                if not ab then return end
                if key == "none" then set(ab, def.sw, false)
                else
                    set(ab, def.f, key == "file" and 2 or 1)
                    if not get(ab, def.sw) then set(ab, def.sw, true) end
                end
                refresh()
            end)
            r.w.cellH = CTRL_H
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            function r:Bind(ab)
                self.w:Build({ { key = "none", name = "None" }, { key = "voice", name = "Voice" }, { key = "file", name = "Sound file" } })
                local cur = (not get(ab, def.sw)) and "none" or ((get(ab, def.f) == 2) and "file" or "voice")
                self.w:SetValue({}, cur, false)
                self.w:SetWidth(self:GetWidth())
                self.w:Layout(self:GetWidth())
                self.reset:SetShown(isCustom(ab, def.sw) or isCustom(ab, def.f))
                self.h = (self.w.h or CTRL_H) + CAP_TOP
            end
            r.reset:SetScript("OnClick", function()
                local ab = current()
                if ab then reset(ab, def.sw); reset(ab, def.f) end
            end)
        elseif def.t == "showfor" then
            r.w = LookChips(r, nil, function(key)
                local ab = current()
                if ab then st.setMode(ab, (st.pickLook(ab, "display")), key); refresh() end
            end)
            r.w.cellH = CTRL_H
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            function r:Bind(ab)
                self.w:Build({ { key = "alert", name = "On cast" }, { key = "cast", name = "During cast" } })
                self.w:SetWidth(self:GetWidth())
                self.w:SetValue({}, st.modeOf(ab, (st.pickLook(ab, "display"))), false)
                self.w:Layout(self:GetWidth())
                self.reset:Hide()
                self.h = (self.w.h or CTRL_H) + CAP_TOP
            end
        elseif def.t == "sounds" then
            local MAX, GAP_Y = 6, 4
            local MODE_W, TIME_W = 104, 176
            local ACTION_W = 2 * CTRL_H + 8
            r.lines = {}
            local function stored(b)
                local cur
                if b.vi then cur = RP:GetVariantValue(b.pack, b.key, b.vi, def.f) else cur = RP:Get(b.pack, b.key, def.f, true, true) end
                local out = {}
                for i, e in ipairs(type(cur) == "table" and cur or {}) do
                    out[i] = { at = tonumber(e.at) or 0, from = e.from == "end" and "end" or "start", mode = e.mode == "file" and "file" or "voice",
                        text = type(e.text) == "string" and e.text or "", file = type(e.file) == "string" and e.file or "" }
                end
                return out
            end
            local function change(i, fn)
                local b = r.bound
                if not b then return end
                local list = stored(b)
                if fn(list, list[i]) == false then return end
                setBound(b, def.f, list)
            end
            local function num(v) return (v % 1 == 0) and ("%d"):format(v) or ("%.1f"):format(v) end
            local function line(i)
                local l = CreateFrame("Frame", nil, r)
                l.mode = W.Dropdown(l, MODE_W, function(self)
                    local e = r.bound and stored(r.bound)[i]
                    if not e then return end
                    openMenu(self, {
                        { text = "Voice", selected = e.mode == "voice", onClick = function() change(i, function(_, row) if row then row.mode = "voice" end end) end },
                        { text = "Sound file", selected = e.mode == "file", onClick = function() change(i, function(_, row) if row then row.mode = "file" end end) end },
                    })
                end)
                l.mode:SetHeight(CTRL_H)
                l.mode:SetPoint("TOPLEFT")
                l.del = W.Button(l, "", CTRL_H, CTRL_H, nil, "icon-minus")
                l.del:SetPoint("BOTTOMRIGHT")
                Tip(l.del, "Remove")
                l.del:SetScript("OnClick", function() change(i, function(list) table.remove(list, i) end) end)
                l.play = W.Button(l, "", CTRL_H, CTRL_H, nil, "icon-play")
                l.play:SetPoint("RIGHT", l.del, "LEFT", -4, 0)
                Tip(l.play, "Listen")
                l.play:SetScript("OnClick", function()
                    local b = r.bound
                    local e = b and stored(b)[i]
                    if not e then return end
                    if e.mode == "file" then
                        RP:PlaySoundValue(e.file, nil, RP:GetGlobal(b.pack, "soundChannel"))
                    else
                        local txt = l.say.box:GetText()
                        if txt and txt ~= "" and FojjiCore.Speak then FojjiCore:Speak(txt) end
                    end
                end)
                l.when = W.Stepper(l, -20.5, 30, 0.5, function(v)
                    change(i, function(_, row)
                        if not row then return false end
                        if v < 0 then row.from, row.at = "end", -v - 0.5 else row.from, row.at = "start", v end
                    end)
                end)
                l.when:SetHeight(CTRL_H)
                l.when.minus:SetSize(22, CTRL_H - 2); l.when.plus:SetSize(22, CTRL_H - 2)
                l.when:SetPoint("RIGHT", l.play, "LEFT", -4, 0)
                l.when.format = function(v)
                    if v == 0 then return "As it happens" end
                    if v > 0 then return num(v) .. "s after" end
                    if v == -0.5 then return "When it ends" end
                    return num(-v - 0.5) .. "s before the end"
                end
                l.say = W.Input(l, function(v) change(i, function(_, row) if not row then return false end row.text = v end) end)
                l.say:SetHeight(CTRL_H)
                inputs[#inputs + 1] = l.say
                l.file = W.Dropdown(l, 120, function(self)
                    local b = r.bound
                    local e = b and stored(b)[i]
                    local ab = current()
                    if not e or not ab then return end
                    openPicker(self, { current = e.file, name = ab.name, channel = RP:GetGlobal(b.pack, "soundChannel"),
                        onPick = function(v) change(i, function(_, row) if not row then return false end row.file = v end) end })
                end)
                l.file:SetHeight(CTRL_H)
                return l
            end
            r.add = W.Button(r, "Add sound", 116, CTRL_H, nil, "icon-plus")
            r.add:SetScript("OnClick", function()
                change(0, function(list)
                    if #list >= MAX then return false end
                    list[#list + 1] = { at = 0, from = "start", mode = "voice", text = "", file = "" }
                end)
            end)
            function r:Bind(ab)
                self.bound = { pack = st.pack, key = ab.key, vi = layer(ab) }
                local list = stored(self.bound)
                -- Keep every cue in the same columns. In a narrow panel give
                -- timing and its two actions their own line below the value.
                local width, valueW = self:GetWidth(), 144
                for _, e in ipairs(list) do
                    if e.mode == "file" then valueW = math.max(valueW, K.TextWidth(soundLabel(e.file), 12) + 44) end
                end
                local stacked = width < MODE_W + valueW + TIME_W + ACTION_W + 8
                local lineH = stacked and (CTRL_H * 2 + 4) or CTRL_H
                local gap = stacked and 10 or GAP_Y
                local y = CAP_TOP
                for i, e in ipairs(list) do
                    local l = self.lines[i]
                    if not l then l = line(i); self.lines[i] = l end
                    l:ClearAllPoints()
                    l:SetPoint("TOPLEFT", 0, -y)
                    l:SetPoint("TOPRIGHT", 0, -y)
                    l:SetHeight(lineH)
                    l.when:SetWidth(stacked and (width - ACTION_W) or TIME_W)
                    local value = e.mode == "file" and l.file or l.say
                    value:ClearAllPoints()
                    value:SetPoint("TOPLEFT", l.mode, "TOPRIGHT", 4, 0)
                    if stacked then value:SetPoint("TOPRIGHT")
                    else value:SetPoint("TOPRIGHT", l.when, "TOPLEFT", -4, 0) end
                    l.mode:SetText(e.mode == "file" and "Sound file" or "Voice")
                    l.say:SetShown(e.mode ~= "file")
                    l.file:SetShown(e.mode == "file")
                    l.say:SetValue(e.text)
                    l.file:SetText(soundLabel(e.file))
                    l.when:SetValue(e.from == "end" and (-e.at - 0.5) or e.at)
                    l:Show()
                    y = y + lineH + gap
                end
                for i = #list + 1, #self.lines do self.lines[i]:Hide() end
                self.add:ClearAllPoints()
                self.add:SetPoint("TOPLEFT", 0, -y)
                self.add:SetShown(#list < MAX)
                if #list < MAX then y = y + CTRL_H else y = y - gap end
                self.reset:SetShown(isCustom(ab, def.f))
                self.h = y
            end
        elseif def.t == "percent" then
            r.w = PercentSlider(r, 10, onChange)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            function r:Bind(ab)
                self.w:SetValue(get(ab, def.f))
                self.reset:SetShown(isCustom(ab, def.f))
            end
        elseif def.t == "stepper" then
            r.w = W.Stepper(r, def.min, def.max, def.step, onChange, def.suffix)
            r.w:SetSize(def.zero and 178 or 110, CTRL_H)
            r.w.minus:SetSize(22, CTRL_H - 2); r.w.plus:SetSize(22, CTRL_H - 2)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            if def.zero then
                r.w.format = function(v)
                    if v <= 0 then return def.zero end
                    return ((v % 1 == 0) and ("%d"):format(v) or ("%.1f"):format(v)) .. "s"
                end
            end
            if def.timing then
                r.w:SetWidth(150)
                r.w.format = function(v)
                    if v <= 0 then return "As it happens" end
                    local ct = r.castT or 0
                    local s_ = (v % 1 == 0) and tostring(v) or ("%.1f"):format(v)
                    if ct > 0 and math.abs(v - ct) < 0.01 then return "When it ends" end
                    if ct > 0 and v > ct then
                        local a = v - ct
                        return "End +" .. ((a % 1 == 0) and tostring(a) or ("%.1f"):format(a)) .. "s"
                    end
                    return s_ .. "s after"
                end
            end
            function r:Bind(ab)
                if def.timing then
                    self.castT = tonumber(castTime(ab)) or 0
                    self.w:SetRange(0, self.castT + 10)
                end
                self.w:SetValue(get(ab, def.f) or 0)
                self.reset:SetShown(isCustom(ab, def.f))
            end
        elseif def.t == "input" then
            r.w = W.Input(r, function(v) setBound(r.bound, def.f, v) end)
            r.w:SetHeight(CTRL_H)
            inputs[#inputs + 1] = r.w
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT", (def.speak or def.iconPreview) and -(CTRL_H + 4) or 0, 0)
            if def.iconPreview then
                r.prev = Icon(r, CTRL_H)
                r.prev:SetPoint("TOPRIGHT", 0, -CAP_TOP)
            end
            if def.speak then
                r.play = W.Button(r, "", CTRL_H, CTRL_H, nil, "icon-play")
                r.play:SetPoint("TOPRIGHT", 0, -CAP_TOP)
                Tip(r.play, "Listen")
                r.play:SetScript("OnClick", function()
                    local ab = current()
                    if not ab then return end
                    local txt = r.w.box:GetText()
                    if not txt or txt == "" then txt = RP:GetName(st.pack, ab.key) .. def.speak end
                    if FojjiCore.Speak then FojjiCore:Speak(txt) end
                end)
            end
            function r:Bind(ab)
                if self.prev then
                    local vi = layer(ab)
                    local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
                    self.prev:SetIcon(RP:IconFor(st.pack, ab.key, v and RP:CastsExample(v.casts) or nil))
                end
                self.bound = { pack = st.pack, key = ab.key, vi = layer(ab) }
                self.w:SetValue(get(ab, def.f))
                self.reset:SetShown(isCustom(ab, def.f))
            end
        elseif def.t == "choice" then
            r.w = W.Dropdown(r, 160, function(self)
                local ab = current()
                if not ab then return end
                local cur = tonumber(get(ab, def.f)) or 1
                local entries = {}
                for i, label in ipairs(def.labels) do
                    entries[#entries + 1] = { text = label, selected = cur == i, onClick = function() onChange(i) end }
                end
                openMenu(self, entries)
            end)
            r.w:SetHeight(CTRL_H)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT")
            function r:Bind(ab)
                self.w:SetText(def.labels[tonumber(get(ab, def.f)) or 1] or "")
                self.reset:SetShown(isCustom(ab, def.f))
            end
        elseif def.t == "sound" then
            r.w = W.Dropdown(r, 200, function(self)
                local ab = current()
                if not ab then return end
                openPicker(self, { current = get(ab, def.f), name = ab.name, channel = RP:GetGlobal(st.pack, "soundChannel"), onPick = onChange })
            end)
            r.w:SetHeight(CTRL_H)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT", -(CTRL_H + 4), 0)
            r.play = W.Button(r, "", CTRL_H, CTRL_H, nil, "icon-play")
            r.play:SetPoint("TOPRIGHT", 0, -CAP_TOP)
            Tip(r.play, "Listen")
            r.play:SetScript("OnClick", function()
                local ab = current()
                if ab then RP:PlaySoundValue(get(ab, def.f), nil, RP:GetGlobal(st.pack, "soundChannel")) end
            end)
            function r:Bind(ab)
                self.w:SetText(soundLabel(get(ab, def.f)))
                self.reset:SetShown(isCustom(ab, def.f))
            end
        elseif def.t == "color" then
            r.w = CustomColor(r, function(v) if v == false and def.f == "castColor" then onReset() else onChange(v) end end)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            function r:Bind(ab)
                local fallback
                if def.f == "barColor" or def.f == "emphColor" then
                    local was = get(ab, def.f)
                    fallback = type(was) ~= "table" and RP:GetBarColor(st.pack, ab.key, def.f == "emphColor") or nil
                    if not fallback then
                        local emph = def.f == "emphColor"
                        local d = RP.LookRenderers and RP:LookRenderers(emph and "Fojji Anchors - Boss Timers Emphasize" or "Fojji Anchors - Boss Timers")[1]
                        local c = d and type(d.barColor) == "table" and d.barColor or (emph and RP.GLOBAL_FIELDS.emphColor or RP.GLOBAL_FIELDS.barColor)
                        fallback = { c[1], c[2], c[3] }
                    end
                elseif def.f == "textColor" or def.f == "pwTextColor" then
                    local field = def.whenLook and def.whenLook[1] or "display"
                    local key, anchor = st.pickLook(ab, field), nil
                    local moment = RP.LOOK_FIELDS[st.realField(ab, field)]
                    for _, l in ipairs(moment and RP:GetLooks(moment, st.pack) or {}) do if l.key == key then anchor = l.anchor end end
                    local c = anchor and RP.LookTextColor and RP:LookTextColor(anchor, key)
                    fallback = c and { c[1], c[2], c[3] } or { 1, 1, 1 }
                elseif def.f == "castColor" then
                    local key, anchor = st.pickLook(ab, "display"), nil
                    for _, l in ipairs(RP:GetLooks("cast", st.pack)) do if l.key == key then anchor = l.anchor end end
                    local d = anchor and RP.LookRenderer and RP:LookRenderer(anchor, key)
                    local c = d and type(d.barColor) == "table" and d.barColor or { 0.3, 0.55, 1 }
                    fallback = { c[1], c[2], c[3] }
                else
                    fallback = def.fallback or { 1, 1, 1 }
                end
                self.w:SetValue(get(ab, def.f), fallback)
                self.reset:SetShown(isCustom(ab, def.f))
            end
        elseif def.t == "map" then
            r.w = W.Dropdown(r, 220, function(self)
                local ab = current()
                if not ab then return end
                local cur = RP:GetDurationMap(st.pack, ab.boss, ab.duration)
                local entries = { { text = "Unknown", selected = cur == nil,
                    onClick = function() RP:SetDurationMap(st.pack, ab.boss, ab.duration, nil) end } }
                for _, other in ipairs(RP:GetAbilities(st.pack, ab.boss)) do
                    if not other.duration then
                        local k = other.key
                        entries[#entries + 1] = { text = RP:GetName(st.pack, k), selected = cur == k,
                            onClick = function() RP:SetDurationMap(st.pack, ab.boss, ab.duration, k) end }
                    end
                end
                openMenu(self, entries)
            end)
            r.w:SetHeight(CTRL_H)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT")
            r.reset:SetScript("OnClick", function()
                local ab = current()
                if ab then RP:SetDurationMap(st.pack, ab.boss, ab.duration, nil) end
            end)
            function r:Bind(ab)
                local m = RP:GetDurationMap(st.pack, ab.boss, ab.duration)
                self.w:SetText(m and RP:GetName(st.pack, m) or "Unknown")
                self.reset:SetShown(m ~= nil)
            end
        end
        if def.tip then
            if r.w and r.w.box then Tip(r.w.box, def.label or "", def.tip)
            else Tip(r, def.label or "", def.tip) end
        end
        return r
    end

    local tabRows = {}
    for _, tab in ipairs(TABS) do
        tabRows[tab.key] = {}
        for i, def in ipairs(tab.rows) do tabRows[tab.key][i] = makeRow(def) end
    end

    local function rowVisible(ab, def)
        if def.needsCast and not castTime(ab) then return false end
        if def.t == "chips" and not st.pickLook(ab, def.f) then return false end
        if def.t == "sound3" and not allowed(ab, def.sw) then return false end
        if def.mode or def.t == "showfor" then
            local key = st.pickLook(ab, "display")
            if not key then return false end
            if def.mode and st.modeOf(ab, key) ~= def.mode then return false end
            if def.t == "showfor" then
                local m = st.modes(ab, key)
                if key == "text" or not (m.alert and m.cast) then return false end
            end
        end
        local f = def.t == "head" and def.sw or def.f
        if f and not allowed(ab, f) then return false end
        if def.missing then
            for _, n in ipairs(def.missing) do if allowed(ab, n) then return false end end
            return true
        end
        if def.needs then
            local any = false
            for _, n in ipairs(def.needs) do if allowed(ab, n) then any = true end end
            if not any then return false end
        end
        local mapped = ab.duration and RP:GetDurationMap(st.pack, ab.boss, ab.duration)
        if mapped and def.f ~= "mapTo" then return false end
        if layer(ab) and (def.f == "label" or def.f == "mapTo" or def.sw == "timer" or def.f == "barColor" or def.f == "timerAlpha") then return false end
        if def.dep and not get(ab, def.dep) then return false end
        if def.items == "specs" and #LOAD_ITEMS.specs(get(ab, "loadClass")) == 0 then return false end
        if def.whenLook then
            -- only the settings of the display being edited
            local picked = st.pickLook(ab, def.whenLook[1])
            local any = false
            for _, l in ipairs(def.whenLook[2]) do if l == picked then any = true end end
            if not any then return false end
        end
        if def.depLook then
            local any = false
            for _, m in ipairs({ { "prewarn", "pwStyle" }, { "alert", "style" }, { "cast", "castStyle" } }) do
                if get(ab, m[1]) and (get(ab, m[2]) or ""):find(def.depLook, 1, true) then any = true end
            end
            if not any then return false end
        end
        if def.depEq and (tonumber(get(ab, def.depEq[1])) or 1) ~= def.depEq[2] then return false end
        return true
    end

    local dbf = CreateFrame("Frame", nil, body)
    Surface(dbf, "panel", 0.45, "borderDim")
    do
        local P = SEC_PAD
        local function cap(text, y)
            local c = T(dbf, 12, "text")
            c:SetPoint("TOPLEFT", P, -y)
            c:SetText(text)
            return c
        end
        local band = dbf:CreateTexture(nil, "BACKGROUND", nil, 1)
        band:SetTexture(K.TEX .. "grad-h")
        band:SetPoint("TOPLEFT", 1, -1); band:SetPoint("TOPRIGHT", -1, -1)
        band:SetHeight(31)
        paint(function() local rr, g, b = C("accent"); band:SetVertexColor(rr, g, b, 0.16) end)
        local bl = solid(dbf:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        Addon.UIKit.PixelLine(bl)
        bl:SetPoint("TOPLEFT", 1, -32); bl:SetPoint("TOPRIGHT", -1, -32)
        local t = T(dbf, 14, "white")
        t:SetPoint("LEFT", dbf, "TOPLEFT", P, -16)
        t:SetText("Sound")
        local n = T(dbf, 11, "dim")
        n:SetPoint("LEFT", t, "RIGHT", 10, 0)
        n:SetText("")
        dbf.on = W.SwitchRow(dbf, "Play a sound", function(v) if dbf.d then RP:Set(st.pack, dbf.d.key, "enabled", v) end end)
        dbf.on:SetPoint("TOPLEFT", P + CAP_W, -42)
        dbf.on:SetPoint("RIGHT", -P, 0)
        dbf.on.onReset = function() if dbf.d then RP:Set(st.pack, dbf.d.key, "enabled", RP:GetDefault(st.pack, dbf.d.key, "enabled")) end end
        dbf.soundCap = cap(Addon.TrAs("Play", "sound"), 80)
        dbf.pick = W.Dropdown(dbf, 220, function(self)
            local d = dbf.d
            if not d then return end
            openSound(self, d)
        end)
        dbf.pick:SetPoint("TOPLEFT", P + CAP_W, -74)
        dbf.pick:SetPoint("RIGHT", -(P + 34), 0)
        dbf.play = W.Button(dbf, "", 28, 28, nil, "icon-play")
        dbf.play:SetPoint("TOPRIGHT", -P, -74)
        dbf.play:SetScript("OnClick", function() if dbf.d then RP:PreviewDebuffSound(st.pack, dbf.d.key) end end)
        dbf.lineCap = cap("Say", 114)
        dbf.line = W.Dropdown(dbf, 220, function(self) if dbf.d then openLine(self, dbf.d) end end)
        dbf.line:SetPoint("TOPLEFT", P + CAP_W, -108)
        dbf.line:SetPoint("RIGHT", -P, 0)
        dbf.note = T(dbf, 11, "dim")
        dbf.note:SetPoint("TOPLEFT", P, -152)
        dbf.note:SetPoint("RIGHT", -P, 0)
        dbf.note:SetWordWrap(true)
        dbf:Hide()
    end
    local function bindDebuff(d)
        dbf.d = d
        dbf.bound = { pack = st.pack, key = d.key }
        local pack = st.pack
        local enabled = RP:Get(pack, d.key, "enabled")
        dbf.on:SetValue(enabled)
        dbf.on:SetCustom(RP:IsCustomized(pack, d.key, "enabled"))
        local sound = RP:Get(pack, d.key, "sound")
        local tts = sound == "tts"
        for _, w in ipairs({ dbf.soundCap, dbf.pick, dbf.play }) do w:SetShown(enabled) end
        dbf.lineCap:SetShown(enabled and tts)
        dbf.line:SetShown(enabled and tts)
        dbf.pick:SetText(tts and "TTS" or soundLabel(sound))
        if tts then dbf.line:SetText(lineLabel(pack, d.key)) end
        local notes = {}
        if d.note then notes[#notes + 1] = d.note end
        notes[#notes + 1] = "On screen it shows on the Large icons row when the game marks it as a priority debuff, otherwise on the Icons row (move them in Edit Positions)."
        if not RP:GetGlobal(pack, "debuffSounds") then notes[#notes + 1] = "|cFFffe066Aura sounds are off for this pack.|r" end
        dbf.note:SetText(table.concat(notes, "\n"))
        local top = enabled and (tts and 152 or 118) or 84
        dbf.note:ClearAllPoints()
        dbf.note:SetPoint("TOPLEFT", SEC_PAD, -top)
        dbf.note:SetPoint("RIGHT", -SEC_PAD, 0)
        dbf.noteTop = top
    end

    -- the aura sounds table: one panel, a header line and a hairline between rows
    -- Shared look of the overview pages: one flat panel, small-caps section labels with a rule,
    -- one line per item at 12pt, the same as the ability editor.
    local V_PAD, V_ROW = 12, 32
    local function sectionLabel(parent)
        local f = CreateFrame("Frame", nil, parent)
        f:SetHeight(26)
        f.t = T(f, 11, "dim")
        f.t:SetPoint("BOTTOMLEFT", 0, 7)
        f.line = solid(f:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        Addon.UIKit.PixelLine(f.line)
        f.line:SetPoint("LEFT", f.t, "RIGHT", 8, 0)
        f.line:SetPoint("RIGHT", f, "RIGHT", 0, 0)
        f.count = T(f, 11, "dim", "RIGHT")
        f.demo = W.Button(f, "Demo", 70, 20, nil, "icon-play")
        f.demo:SetPoint("BOTTOMRIGHT", 0, 2)
        f.demo:Hide()
        f.demo:SetScript("OnClick", function()
            if not (f.boss and st.pack) then return end
            if RP:IsDemoRunning(st.pack, f.boss) then RP:StopDemo(st.pack) else RP:StartDemo(st.pack, f.boss) end
            refresh()
        end)
        -- a boss heading can carry its own Demo button
        function f:SetBoss(bossKey)
            self.boss = bossKey
            local has = false
            for _, k in ipairs(bossKey and RP:DemoAura() and RP:DemoBosses(st.pack) or {}) do if k == bossKey then has = true end end
            self.demo:SetShown(has)
            if has then
                local running = RP:IsDemoRunning(st.pack, bossKey)
                self.demo.label:SetText(running and "Stop" or "Demo")
                self.demo:SetKind(running and "primary" or "ghost")
                self.line:SetPoint("RIGHT", self.demo, "LEFT", -8, 0)
            end
        end
        function f:Set(text, count)
            self.t:SetText((text or ""):upper())
            self.count:SetText(count or "")
            self.line:ClearAllPoints()
            self.line:SetPoint("LEFT", self.t, "RIGHT", 8, 0)
            if count and count ~= "" then
                self.count:ClearAllPoints()
                self.count:SetPoint("BOTTOMRIGHT", 0, 7)
                self.line:SetPoint("RIGHT", self.count, "LEFT", -8, 0)
            else
                self.line:SetPoint("RIGHT", self, "RIGHT", 0, 0)
            end
        end
        return f
    end

    local dsView = CreateFrame("Frame", nil, body)
    dsView:Hide()
    Surface(dsView, "panel", 0.6, "borderDim", 1)
    dsView.rows, dsView.labels = {}, {}
    dsView.note = T(dsView, 11, "dim")
    dsView.note:SetWordWrap(true)
    dsView.note:SetJustifyV("TOP")
    dsView.note:SetJustifyH("LEFT")
    local WHEN_W, DS_GAP, SOUND_W, TTS_W = 96, 6, 276, 68
    local function dsRow(i)
        local r = dsView.rows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, dsView)
        r.hl = r:CreateTexture(nil, "BACKGROUND")
        r.hl:SetTexture(WHITE)
        r.hl:SetPoint("TOPLEFT", -6, 0); r.hl:SetPoint("BOTTOMRIGHT", 6, 0)
        r.hl:SetVertexColor(1, 1, 1, 0)
        -- the first line of a row; its controls are centred on it
        r.top = CreateFrame("Frame", nil, r)
        r.top:SetPoint("TOPLEFT"); r.top:SetPoint("TOPRIGHT")
        r.sw = BoxSwitch(r, function(v) if r.d then RP:Set(st.pack, r.d.key, "enabled", v) end end)
        r.sw:SetPoint("LEFT", r.top, "LEFT", 0, 0)
        r.icon = Icon(r, 20)
        r.icon:SetPoint("LEFT", r.top, "LEFT", 44, 0)
        r.name = T(r, 12, "text")
        r.name:SetWordWrap(true)
        r.name:SetJustifyH("LEFT")
        -- one button: plays the sound and shows the debuff on its row
        r.play = W.Button(r, "", CTRL_H, CTRL_H, nil, "icon-play")
        r.play:SetPoint("RIGHT", r.top, "RIGHT", 0, 0)
        Tip(r.play, "Preview")
        r.play:SetScript("OnClick", function()
            local d = r.d
            if not d then return end
            if RP.PreviewDebuff and RP:Get(st.pack, d.key, "enabled") then RP:PreviewDebuff(st.pack, d.spellID)
            else RP:PreviewDebuffSound(st.pack, d.key) end
        end)
        r.when = W.Dropdown(r, WHEN_W, function(self)
            local d = r.d
            if not d then return end
            local cur = RP:Get(st.pack, d.key, "when") or "apply"
            openMenu(self, {
                { text = "Applied", selected = cur == "apply", onClick = function() RP:Set(st.pack, d.key, "when", "apply") end },
                { text = "Removed", selected = cur == "remove", onClick = function() RP:Set(st.pack, d.key, "when", "remove") end },
            })
        end)
        r.when:SetHeight(CTRL_H)
        Tip(r.when, "When to play")
        r.dd = W.Dropdown(r, 110, function(self)
            local d = r.d
            if not d then return end
            openSound(self, d)
        end)
        r.dd:SetHeight(CTRL_H)
        Tip(r.dd, "Sound")
        r.line = W.Dropdown(r, 110, function(self) if r.d then openLine(self, r.d) end end)
        r.line:SetHeight(CTRL_H)
        Tip(r.line, "Voice line")
        r.reset = W.ResetMark(r, function()
            local d = r.d
            if not d then return end
            for _, f in ipairs({ "enabled", "sound", "text", "when" }) do RP:Set(st.pack, d.key, f, RP:GetDefault(st.pack, d.key, f)) end
        end)
        r:SetScript("OnEnter", function(self) self.hl:SetVertexColor(1, 1, 1, 0.03) end)
        r:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0) end)
        dsView.rows[i] = r
        return r
    end
    local ROLE_NAMES = { TANK = "Tank", HEALER = "Healer", DAMAGER = "Damage" }
    local function bindDebuffSounds(bossKey, width)
        local pack = st.pack
        local all = bossKey == "ALL"
        local w = width - 2 * V_PAD
        -- wide: everything on one line; narrow: the controls go under the name
        local wide = w >= 500
        local ctrlW = SOUND_W + DS_GAP + WHEN_W + DS_GAP + CTRL_H
        local nameX = 72
        local nameW = wide and (w - nameX - ctrlW - 22) or (w - nameX)
        local y, n, nl = 6, 0, 0
        local bosses = all and RP:GetBosses(pack) or { { key = bossKey } }
        for _, boss in ipairs(bosses) do
          local list = RP:GetDebuffs(pack, boss.key)
          -- in All, each boss's sounds sit under its name
          if all and #list > 0 then
            nl = nl + 1
            local lab = dsView.labels[nl]
            if not lab then lab = sectionLabel(dsView); dsView.labels[nl] = lab end
            local on = 0
            for _, d in ipairs(list) do if RP:Get(pack, d.key, "enabled") then on = on + 1 end end
            lab:Set(boss.name or boss.key)
            lab:ClearAllPoints()
            lab:SetPoint("TOPLEFT", V_PAD, -y)
            lab:SetWidth(w)
            lab:Show()
            y = y + 28
          end
          for _, d in ipairs(list) do
            n = n + 1
            local r = dsRow(n)
            r.d = d
            r.bound = { pack = pack, key = d.key }
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", V_PAD, -y)
            r:SetWidth(w)
            local on = RP:Get(pack, d.key, "enabled") and true or false
            local sound = RP:Get(pack, d.key, "sound")
            local tts = sound == "tts"
            r.sw:SetValue(on)
            r.icon:SetIcon(d.icon)
            -- after the name, dim: who it's for, Mythic, the pack's note, and how a word without a
            -- recording will be played
            local tags = {}
            if d.role and ROLE_NAMES[d.role] then tags[#tags + 1] = ROLE_NAMES[d.role] end
            if d.mythic then tags[#tags + 1] = "|cFFff9a3dMythic|r" end
            if on and sound ~= "none" and not RP:NativeSoundPath(pack, d.key) then tags[#tags + 1] = "|cFFff6b6bno sound|r" end
            r.name:SetWidth(nameW)
            r.name:SetText(d.name .. (#tags > 0 and ("   |cFF80868f" .. table.concat(tags, "  ·  ") .. "|r") or ""))
            r.name:SetColorName(on and "text" or "dim")
            local nameH = tonumber(r.name:GetStringHeight()) or 13
            local topH = math.max(V_ROW, math.ceil(nameH + 14))
            r.top:SetHeight(topH)
            r.name:ClearAllPoints()
            r.name:SetPoint("LEFT", r.top, "LEFT", nameX, 0)
            r.dd:ClearAllPoints(); r.when:ClearAllPoints(); r.line:ClearAllPoints(); r.reset:ClearAllPoints(); r.play:ClearAllPoints()
            local h = topH
            if wide then
                r.play:SetPoint("RIGHT", r.top, "RIGHT", 0, 0)
                r.when:SetPoint("RIGHT", r.play, "LEFT", -DS_GAP, 0)
                r.dd:SetPoint("LEFT", r.top, "RIGHT", -ctrlW, 0)
                if tts then
                    r.dd:SetWidth(TTS_W)
                    r.line:SetPoint("LEFT", r.dd, "RIGHT", DS_GAP, 0)
                    r.line:SetPoint("RIGHT", r.when, "LEFT", -DS_GAP, 0)
                else
                    r.dd:SetPoint("RIGHT", r.when, "LEFT", -DS_GAP, 0)
                end
                r.reset:SetPoint("RIGHT", r.dd, "LEFT", -6, 0)
            else
                local cy = -(topH + CTRL_H / 2)
                r.play:SetPoint("RIGHT", r, "TOPRIGHT", 0, cy)
                r.when:SetPoint("RIGHT", r.play, "LEFT", -DS_GAP, 0)
                r.dd:SetPoint("LEFT", r, "TOPLEFT", nameX, cy)
                if tts then
                    r.dd:SetWidth(TTS_W)
                    r.line:SetPoint("LEFT", r.dd, "RIGHT", DS_GAP, 0)
                    r.line:SetPoint("RIGHT", r.when, "LEFT", -DS_GAP, 0)
                else
                    r.dd:SetPoint("RIGHT", r.when, "LEFT", -DS_GAP, 0)
                end
                r.reset:SetPoint("RIGHT", r.dd, "LEFT", -6, 0)
                h = topH + CTRL_H + 8
            end
            r.dd:SetText(tts and "TTS" or soundLabel(sound))
            r.when:SetText((RP:Get(pack, d.key, "when") == "remove") and "Removed" or "Applied")
            r.line:SetShown(tts)
            if tts then r.line:SetText(lineLabel(pack, d.key)) end
            r:SetHeight(h)
            for _, c in ipairs({ r.dd, r.when, r.line, r.play, r.icon }) do c:SetAlpha(on and 1 or 0.4) end
            local custom = false
            for _, f in ipairs({ "enabled", "sound", "text", "when" }) do if RP:IsCustomized(pack, d.key, f) then custom = true end end
            r.reset:SetShown(custom)
            r:Show()
            y = y + h
          end
        end
        for i = n + 1, #dsView.rows do dsView.rows[i]:Hide(); dsView.rows[i].d = nil end
        for i = nl + 1, #dsView.labels do dsView.labels[i]:Hide() end
        local panelH = y + 6
        local notes = {}
        if not RP:GetGlobal(pack, "debuffSounds") then notes[#notes + 1] = "|cFFffe066Aura sounds are off for this pack.|r" end
        dsView.note:ClearAllPoints()
        dsView.note:SetPoint("TOPLEFT", dsView, "BOTTOMLEFT", 2, -10)
        dsView.note:SetWidth(width - 4)
        dsView.note:SetText(table.concat(notes, "\n\n"))
        dsView:SetSize(width, panelH)
        return panelH + (#notes > 0 and (10 + (tonumber(dsView.note:GetStringHeight()) or 14)) or 0) + 10
    end

    local bossView = CreateFrame("Frame", nil, body)
    bossView.text = T(bossView, 12, "text")
    bossView.text:SetPoint("TOPLEFT", 0, -4)
    bossView.text:SetPoint("RIGHT")
    bossView.text:SetWordWrap(true)
    bossView.text:SetJustifyV("TOP")
    bossView:Hide()

    local packView = CreateFrame("Frame", nil, editor)
    packView:SetPoint("TOPLEFT", 0, 0)
    packView:SetPoint("BOTTOMRIGHT", 0, 0)
    local pScroll = UI.Scroll(packView)
    pScroll:SetPoint("TOPLEFT", 0, 0)
    pScroll:SetPoint("BOTTOMRIGHT", 0, 0)
    local pBody = CreateFrame("Frame", nil, pScroll)
    pBody:SetSize(500, 10)
    pScroll:SetScrollChild(pBody)
    pScroll:HookScript("OnSizeChanged", function(_, w) pBody:SetWidth(w) end)
    local pv = { secs = {}, fits = {}, ROW = 38, GAP = 4, GUT = 8, CH = 26, PAD_L = 16, PAD_R = 14, SW = 22,
        COLOUR_MODES = { "Pack default", "One colour", "By type" }, EMPH_MODES = { "Same as normal", "One colour" } }

    pv.head = CreateFrame("Frame", nil, pBody)
    pv.head.icon = Icon(pv.head, 34)
    pv.head.icon:SetPoint("TOPLEFT", 0, 0)
    pv.head.name = T(pv.head, 16, "white", nil, true)
    pv.head.name:SetWordWrap(true)
    pv.head.name:SetJustifyH("LEFT")
    pv.head.sub = T(pv.head, 12, "dim")
    pv.head.sub:SetWordWrap(true)
    pv.head.sub:SetJustifyH("LEFT")
    pv.head.items = {}

    function pv.section(title, show)
        local s = { rows = {}, show = show }
        s.f = CreateFrame("Frame", nil, pBody)
        s.f:SetHeight(30)
        s.f.t = T(s.f, 12, "accent")
        s.f.t:SetPoint("BOTTOMLEFT", 2, 9)
        s.f.t:SetWordWrap(true)
        s.f.t:SetJustifyH("LEFT")
        s.f.t:SetText(title)
        s.f.rule = K.Hairline(s.f)
        s.f.rule:SetPoint("BOTTOMLEFT", 0, 3)
        s.f.rule:SetPoint("BOTTOMRIGHT", 0, 3)
        pv.secs[#pv.secs + 1] = s
        return s
    end

    function pv.layRow(self, w, forceStack)
        local inner = w - pv.PAD_L - pv.PAD_R
        local fixed, n, flex = 0, 0, nil
        for _, it in ipairs(self.items) do
            if it:IsShown() then
                n = n + 1
                if it.min then flex = it else fixed = fixed + it:GetWidth() end
            end
        end
        local slotOn = false
        for _, sw in ipairs(self.slot or {}) do slotOn = slotOn or sw:IsShown() end
        if self.slot then fixed, n = fixed + self.slotW, n + 1 end
        local gaps = math.max(0, n - 1) * 6
        local capW = self.capW or pv.tw(self.cap)
        local stack = forceStack and n > 0
        if flex then
            local fw = math.floor(math.min(flex.nat, inner - fixed - gaps - capW - 12))
            if fw < flex.min or stack then
                stack = true
                if self.slot and not slotOn then fixed, gaps = fixed - self.slotW, gaps - 6 end
                fw = math.floor(math.max(40, inner - fixed - gaps))
            end
            flex:SetWidth(fw)
            if flex.Layout then flex:Layout() end
            fixed = fixed + fw
        elseif n > 0 and capW > inner - fixed - gaps - 12 and inner - fixed - gaps - 12 < 72 then
            stack = true
        end
        local capRoom = (stack or n == 0) and inner or (inner - fixed - gaps - 12)
        self.cap:ClearAllPoints()
        self.cap:SetWidth(math.max(20, capRoom))
        local capH = math.ceil(tonumber(self.cap:GetStringHeight()) or 12)
        local h, anchor, cy
        if stack then
            self.cap:SetPoint("TOPLEFT", pv.PAD_L, -11)
            cy = 11 + capH + 8 + pv.CH / 2
            h = 11 + capH + 8 + pv.CH + 11
            anchor = "TOPRIGHT"
        else
            self.cap:SetPoint("LEFT", pv.PAD_L, 0)
            h = math.max(pv.ROW, capH + 16)
            anchor, cy = "RIGHT", 0
        end
        local x = pv.PAD_R
        for i = #self.items, 1, -1 do
            local it = self.items[i]
            if it:IsShown() then
                it:ClearAllPoints()
                it:SetPoint("RIGHT", self, anchor, -x, -cy)
                x = x + it:GetWidth() + 6
            end
        end
        if self.slot then
            for _, sw in ipairs(self.slot) do
                sw:ClearAllPoints()
                sw:SetPoint("RIGHT", self, anchor, -x, -cy)
            end
        end
        self.stacked = stack
        return h
    end
    function pv.row(sec, label, show, clickable, parent)
        local r = CreateFrame(clickable and "Button" or "Frame", nil, parent or pBody)
        r.band = solid(r:CreateTexture(nil, "BACKGROUND"), "panel", 0.97)
        r.band:SetAllPoints()
        r.cap = T(r, 12, "text")
        r.cap:SetWordWrap(true)
        r.cap:SetJustifyH("LEFT")
        r.cap:SetText(label or "")
        r.items, r.show = {}, show
        r.Lay = pv.layRow
        if sec then sec.rows[#sec.rows + 1] = r end
        return r
    end
    function pv.add(r, widget)
        widget:SetParent(r)
        r.items[#r.items + 1] = widget
        return widget
    end
    function pv.get(field)
        if st.all then return (RP:GetAllGlobal(field)) end
        return RP:GetGlobal(st.pack, field)
    end
    function pv.set(field, value)
        if st.all then RP:SetAllGlobal(field, value) return end
        if st.pack then RP:SetGlobal(st.pack, field, value) end
    end
    function pv.toggle(sec, field, label, show)
        local r = pv.row(sec, label, show, true)
        local sw = pv.add(r, W.Switch(r, function(v) pv.set(field, v) end))
        r.half = true
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 1)
        r.hl:SetTexture(WHITE)
        r.hl:SetAllPoints()
        r.hl:SetVertexColor(1, 1, 1, 0)
        r:SetScript("OnClick", function() sw:Click() end)
        r:SetScript("OnEnter", function(self) self.hl:SetVertexColor(1, 1, 1, 0.025); sw.hover = true; sw:Paint() end)
        r:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0); sw.hover = false; sw:Paint() end)
        pv[field] = sw
        return r
    end
    function pv.swatch(parent, onChange)
        local b = CustomColor(parent, onChange)
        b:SetSize(pv.SW, pv.SW)
        b.box:SetSize(pv.SW, pv.SW)
        b.t:Hide()
        b:SetScript("OnEnter", function(self) self.box.bd:Set("accent", 1) end)
        b:SetScript("OnLeave", function(self) self.box.bd:Set("border", 1) end)
        return b
    end
    function pv.tw(fs) return K.TextWidth(fs:GetText(), 12) end
    function pv.fitted(widget, fit)
        widget.fit = fit
        pv.fits[#pv.fits + 1] = widget
        fit(widget)
        return widget
    end
    function pv.drop(r, texts, onOpen)
        local d = pv.add(r, W.Dropdown(r, 120, onOpen))
        d:SetHeight(pv.CH)
        return pv.fitted(d, function(self)
            local wd = pv.tw(self.label)
            for _, t in ipairs(texts) do wd = math.max(wd, K.TextWidth(t, 12)) end
            self:SetWidth(wd + 38)
        end)
    end
    function pv.button(r, text, icon, widest)
        local b = pv.add(r, W.Button(r, text, 100, pv.CH, nil, icon))
        return pv.fitted(b, function(self)
            local wd = math.max(pv.tw(self.label), K.TextWidth(widest or text, 12))
            self:SetWidth(wd + (icon and 46 or 28))
        end)
    end
    function pv.slider(r, col, onChange)
        local c = pv.add(r, CreateFrame("Frame", nil, r))
        local step = col.step or 1
        c:SetSize(150 + 10 + (col.box or 46), pv.CH)
        c.box = CreateFrame("Button", nil, c)
        c.box:SetPoint("RIGHT")
        c.box:SetSize(col.box or 46, 22)
        Surface(c.box, "frame", 1, "border", 1)
        c.value = T(c.box, 12, "white", "CENTER")
        c.value:SetPoint("LEFT", 3, 0)
        c.value:SetPoint("RIGHT", -3, 0)
        local s = CreateFrame("Slider", nil, c)
        c.slider = s
        s:SetPoint("LEFT", 0, 0)
        s:SetPoint("RIGHT", c.box, "LEFT", -10, 0)
        s:SetHeight(18)
        s:SetOrientation("HORIZONTAL")
        s:SetMinMaxValues(col.min, col.max)
        s:SetValueStep(step)
        if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
        s:EnableMouseWheel(true)
        local track = solid(s:CreateTexture(nil, "BACKGROUND"), "border", 1)
        track:SetPoint("LEFT")
        track:SetPoint("RIGHT")
        track:SetHeight(3)
        local fill = s:CreateTexture(nil, "ARTWORK")
        fill:SetTexture(WHITE)
        fill:SetPoint("LEFT")
        fill:SetHeight(3)
        local thumb = s:CreateTexture(nil, "OVERLAY")
        if Addon.Native then
            thumb:SetTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
            thumb:SetSize(32, 32)
        else
            thumb:SetTexture(K.TEX .. "ui-disc", nil, nil, "TRILINEAR")
            thumb:SetSize(14, 14)
        end
        s:SetThumbTexture(thumb)
        local syncing, hover, held, dirty = false, false, false, false
        local function clamp(v) return math.max(col.min, math.min(col.max, math.floor((tonumber(v) or col.min) / step + 0.5) * step)) end
        local function whole(v) return ("%d"):format(math.floor((tonumber(v) or 0) + 0.5)) end
        local function text(v) return col.format and col.format(v) or whole(v) end
        local function draw()
            local w = s:GetWidth() or 0
            local pct = col.max > col.min and (clamp(s:GetValue()) - col.min) / (col.max - col.min) or 0
            fill:SetShown(pct > 0)
            fill:SetWidth(math.max(1, w * pct))
            local cr, cg, cb = C("accent")
            fill:SetVertexColor(cr, cg, cb, 1)
            if not Addon.Native then
                local size = (hover or held) and 16 or 14
                thumb:SetSize(size, size)
                if held then thumb:SetVertexColor(cr, cg, cb, 1) else thumb:SetVertexColor(1, 1, 1, 1) end
            end
            c.box.bd:Set((hover or held or c.box.hover) and "accent" or "border", 1)
        end
        local function commit()
            if not dirty then return end
            dirty = false
            local v = clamp(s:GetValue())
            if v ~= c.committed then
                c.committed = v
                onChange(v)
            end
        end
        local function release()
            held = false
            if c.tick then c.tick:Cancel(); c.tick = nil end
            commit()
            draw()
        end
        s:SetScript("OnValueChanged", function()
            draw()
            if syncing then return end
            c.value:SetText(text(clamp(s:GetValue())))
            dirty = true
        end)
        s:SetScript("OnMouseDown", function()
            held = true
            if c.tick then c.tick:Cancel() end
            c.tick = C_Timer.NewTicker(0.15, commit)
            draw()
        end)
        s:SetScript("OnMouseUp", release)
        s:SetScript("OnHide", function() hover = false; release() end)
        s:SetScript("OnMouseWheel", function(_, d)
            s:SetValue(clamp(clamp(s:GetValue()) + d * step))
            commit()
        end)
        s:SetScript("OnEnter", function() hover = true; draw() end)
        s:SetScript("OnLeave", function() hover = false; draw() end)
        s:SetScript("OnSizeChanged", draw)
        c.edit = CreateFrame("EditBox", nil, c.box)
        c.edit:SetPoint("TOPLEFT", 3, 0)
        c.edit:SetPoint("BOTTOMRIGHT", -3, 0)
        K.Type(c.edit, K.Style.type.body)
        c.edit:SetJustifyH("CENTER")
        c.edit:SetAutoFocus(false)
        c.edit:SetMaxLetters(4)
        c.edit:Hide()
        local function closeEdit()
            c.edit:Hide()
            c.value:Show()
        end
        c.edit:SetScript("OnEnterPressed", function(self)
            local n = tonumber(self:GetText())
            closeEdit()
            if not n then return end
            n = clamp(n)
            s:SetValue(n)
            c.value:SetText(text(n))
            dirty = true
            commit()
        end)
        c.edit:SetScript("OnEscapePressed", closeEdit)
        c.edit:SetScript("OnEditFocusLost", closeEdit)
        c.box:SetScript("OnClick", function()
            c.value:Hide()
            c.edit:SetText(whole(c.shown or clamp(s:GetValue())))
            c.edit:Show()
            c.edit:SetFocus()
            c.edit:HighlightText()
        end)
        c.box:SetScript("OnEnter", function(self) self.hover = true; draw() end)
        c.box:SetScript("OnLeave", function(self) self.hover = false; draw() end)
        function c:SetValue(v)
            if held or self.edit:IsShown() then return end
            v = tonumber(v) or col.min
            self.shown = v
            self.committed = clamp(v)
            syncing = true
            s:SetValue(clamp(v))
            syncing = false
            dirty = false
            self.value:SetText(text(v))
            draw()
        end
        return c
    end
    function pv.mark(parent, onClick)
        local b = W.ResetMark(parent, onClick)
        b:SetScript("OnEnter", function(self)
            self.t:SetColorName("accent")
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:AddLine(Addon.TrText("Reset"), 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        return b
    end

    pv.sTimers = pv.section("Boss timers")
    pv.preview = W.Button(pv.sTimers.f, "Preview", 100, pv.CH, nil, "icon-play")
    pv.preview:SetScript("OnClick", function()
        if not st.pack then return end
        if RP:IsTimerPreview() then RP:StopTimerPreview() else RP:StartTimerPreview(st.pack) end
        refresh()
    end)
    pv.sTimers.btn = pv.preview
    pv.noAnchors = T(pv.sTimers.f, 12, "dim", "RIGHT")
    pv.noAnchors:SetPoint("RIGHT", pv.preview, "LEFT", -10, 0)
    pv.noAnchors:SetText("Raid Pack Anchors not imported")

    pv.grid = CreateFrame("Frame", nil, pBody)
    pv.grid.block = true
    pv.grid.scope = "pack"
    pv.HEAD_SIZE = 14
    pv.KINDS = { { id = "Fojji Anchors - Boss Timers", name = "Normal" }, { id = "Fojji Anchors - Boss Timers Emphasize", name = "Emphasised", emph = true } }
    pv.COLS = { { f = "w", name = "Width", min = 20, max = 500 }, { f = "h", name = "Height", min = 4, max = 80 },
        { lay = "space", name = "Spacing", min = -10, max = 40 }, { f = "size", name = "Text size", min = 6, max = 32 },
        { lay = "limit", name = "Bars shown", min = 1, max = 12 }, { name = "Growth direction", grow = true }, { name = "Bar colour", colour = true } }
    function pv.colourCell(band, kind)
        local c = CreateFrame("Frame", nil, band)
        local labels = kind.emph and pv.EMPH_MODES or pv.COLOUR_MODES
        local field = kind.emph and "emphColorMode" or "barColorMode"
        c.sw = pv.swatch(c, function(col)
            if not st.pack then return end
            RP:SetGlobal(st.pack, kind.emph and "emphColor" or "barColor", col or nil)
            if RP.KickSamples then RP:KickSamples() end
        end)
        c.sw:SetPoint("LEFT", 0, 0)
        if not kind.emph then
            c.pack = pv.swatch(c, function() end)
            c.pack:SetPoint("LEFT", 0, 0)
            c.pack:EnableMouse(false)
            c.pack.box.bd:Set("borderDim", 1)
        end
        c.dd = W.Dropdown(c, 120, function(self)
            if not st.pack then return end
            local cur = RP:GetGlobal(st.pack, field) or 1
            local e = {}
            for i, text in ipairs(labels) do
                e[#e + 1] = { text = text, selected = cur == i, onClick = function()
                    RP:SetGlobal(st.pack, field, i)
                    if RP.KickSamples then RP:KickSamples() end
                end }
            end
            openMenu(self, e)
        end)
        c.dd:SetHeight(pv.CH)
        c.dd:SetPoint("LEFT", pv.SW + 6, 0)
        function c:fit()
            local wd = 0
            for _, list in ipairs({ pv.COLOUR_MODES, pv.EMPH_MODES }) do
                for _, text in ipairs(list) do wd = math.max(wd, K.TextWidth(text, 12)) end
            end
            self.dd:SetWidth(wd + 38)
            self:SetSize(pv.SW + 6 + wd + 38, pv.CH)
        end
        pv.fits[#pv.fits + 1] = c
        c:fit()
        return c
    end
    for i, kind in ipairs(pv.KINDS) do
        local l = { rows = {}, cells = {}, dashes = {} }
        l.head = pv.row(nil, kind.name, nil, false, pv.grid)
        l.head.cap:SetColorName("white")
        K.setFont(l.head.cap, pv.HEAD_SIZE)
        l.reset = pv.mark(l.head, function()
            for _, col in ipairs(pv.COLS) do
                if col.f then RP:ResetStyle(kind.id, col.f) end
                if col.lay then RP:ResetLayoutField(kind.id, col.lay) end
            end
            RP:ResetLayoutField(kind.id, "grow")
        end)
        for k, col in ipairs(pv.COLS) do
            local r = pv.row(nil, col.name, nil, false, pv.grid)
            if col.f then
                l.cells[k] = pv.slider(r, col, function(v) RP:SetStyle(kind.id, col.f, v) end)
            elseif col.lay then
                l.cells[k] = pv.slider(r, col, function(v) RP:SetLayoutValue(kind.id, col.lay, v) end)
            elseif col.grow then
                local names = {}
                for _, g in ipairs(RP.LAYOUT_GROWTH) do names[#names + 1] = g[2] end
                l.cells[k] = pv.drop(r, names, function(self)
                    local cur = RP:LayoutValue(kind.id, "grow")
                    local e = {}
                    for _, g in ipairs(RP.LAYOUT_GROWTH) do
                        e[#e + 1] = { text = g[2], selected = cur == g[1], onClick = function() RP:SetLayoutValue(kind.id, "grow", g[1]) end }
                    end
                    openMenu(self, e)
                end)
            else
                l.cells[k] = pv.add(r, pv.colourCell(r, kind))
                l.colour = l.cells[k]
            end
            l.dashes[k] = T(r, 12, "dim", "RIGHT")
            l.dashes[k]:SetPoint("RIGHT", -pv.PAD_R, 0)
            l.dashes[k]:SetText("-")
            l.rows[k] = r
        end
        kind.l = l
    end
    function pv.grid:Lay(width, two, half)
        local any, has = {}, {}
        for i, kind in ipairs(pv.KINDS) do
            has[i] = {}
            for _, f in ipairs(RP.StyleFields and RP:StyleFields(kind.id) or {}) do has[i][f] = true end
            for k, col in ipairs(pv.COLS) do
                local ok = (col.f and has[i][col.f]) or (col.grow and RP:CanGrow(kind.id)) or col.colour
                    or (col.lay and RP:CanGrow(kind.id) and RP:LayoutValue(kind.id, col.lay) ~= nil)
                has[i][k] = ok and true or false
                if ok then any[k] = true end
            end
        end
        local bottom = 0
        for i, kind in ipairs(pv.KINDS) do
            local l = kind.l
            local x = two and (i - 1) * (half + pv.GUT) or 0
            local w = two and (i == 2 and (width - x) or half) or width
            local y = two and 4 or (bottom + (i > 1 and 0 or 4))
            l.head.capW = K.TextWidth(l.head.cap:GetText(), pv.HEAD_SIZE)
            local hh = l.head:Lay(w)
            l.head:ClearAllPoints()
            l.head:SetPoint("TOPLEFT", x, -y)
            l.head:SetSize(w, hh)
            l.reset:ClearAllPoints()
            l.reset:SetPoint("LEFT", l.head, "LEFT", pv.PAD_L + l.head.capW + 8, 0)
            y = y + hh + pv.GAP
            local changed = RP:IsLayoutSet(kind.id, "grow") or RP:IsLayoutSet(kind.id, "space") or RP:IsLayoutSet(kind.id, "limit")
            for k, col in ipairs(pv.COLS) do
                local r, cell = l.rows[k], l.cells[k]
                r:SetShown(any[k] and true or false)
                if col.f and has[i][k] and RP:IsStyleSet(kind.id, col.f) then changed = true end
                if any[k] then
                    local on = has[i][k]
                    cell:SetShown(on)
                    l.dashes[k]:SetShown(not on)
                    if on and col.f then
                        cell:SetValue(RP:GetStyle(kind.id, col.f) or 0)
                        if RP:IsStyleSet(kind.id, col.f) then changed = true end
                    elseif on and col.lay then
                        cell:SetValue(RP:LayoutValue(kind.id, col.lay) or 0)
                    elseif on and col.grow then
                        local cur = RP:LayoutValue(kind.id, "grow")
                        local label = cur
                        for _, g in ipairs(RP.LAYOUT_GROWTH) do if g[1] == cur then label = g[2] end end
                        cell:SetText(label or "")
                    end
                    local h = r:Lay(w)
                    r:ClearAllPoints()
                    r:SetPoint("TOPLEFT", x, -y)
                    r:SetSize(w, h)
                    y = y + h + pv.GAP
                end
            end
            l.reset:SetShown(changed)
            bottom = math.max(bottom, y)
        end
        self.rule:ClearAllPoints()
        self.rule:SetPoint("TOPLEFT", 0, -(bottom + 6))
        self.rule:SetPoint("TOPRIGHT", self, "TOPLEFT", width, -(bottom + 6))
        return bottom + 7
    end
    pv.grid.rule = K.Hairline(pv.grid)
    pv.grid.after = 10
    pv.sTimers.rows[1] = pv.grid

    pv.types = CreateFrame("Frame", nil, pBody)
    pv.types.block = true
    pv.types.scope = "pack"
    pv.types.show = function() return RP:GetGlobal(st.pack, "barColorMode") == 3 end
    pv.typeSw = {}
    for i, t in ipairs(RP.TYPES) do
        local kind = t.key
        local cell = CreateFrame("Frame", nil, pv.types)
        cell.band = solid(cell:CreateTexture(nil, "BACKGROUND"), "panel", 0.97)
        cell.band:SetAllPoints()
        local sw = pv.swatch(cell, function(c) if c then RP:SetTypeColor(st.pack, kind, c) end end)
        sw:SetPoint("RIGHT", -pv.PAD_R, 0)
        cell.cap = T(cell, 12, "text")
        cell.cap:SetWordWrap(true)
        cell.cap:SetJustifyH("LEFT")
        cell.cap:SetPoint("LEFT", pv.PAD_L, 0)
        cell.cap:SetText(t.name)
        sw.cell = cell
        pv.typeSw[i] = sw
    end
    function pv.types:Lay(width)
        local need = 0
        for _, sw in ipairs(pv.typeSw) do need = math.max(need, pv.tw(sw.cell.cap)) end
        local used = pv.PAD_L + 12 + pv.SW + pv.PAD_R
        need = need + used
        local hw = math.floor((width - pv.GUT) / 2)
        local qw = math.floor((hw - pv.GUT) / 2)
        local per = (qw >= need and 4) or (hw >= need and 2) or 1
        local y, lineH = 0, 0
        for i, sw in ipairs(pv.typeSw) do
            local c = (i - 1) % per
            if c == 0 then
                y = y + lineH
                lineH = pv.ROW
                for j = i, math.min(#pv.typeSw, i + per - 1) do
                    local cap = pv.typeSw[j].cell.cap
                    cap:SetWidth(math.max(20, (per == 4 and qw or per == 2 and hw or width) - used))
                    lineH = math.max(lineH, math.ceil(tonumber(cap:GetStringHeight()) or 12) + 16)
                end
                if i > 1 then y = y + pv.GAP end
            end
            local x, w = 0, width
            if per == 2 then
                x = c * (hw + pv.GUT)
                w = c == 1 and (width - x) or hw
            elseif per == 4 then
                local hx = math.floor(c / 2) * (hw + pv.GUT)
                local hEnd = c >= 2 and width or hw
                x = hx + (c % 2) * (qw + pv.GUT)
                w = (c % 2 == 1) and (hEnd - x) or qw
            end
            sw.cell:ClearAllPoints()
            sw.cell:SetPoint("TOPLEFT", x, -y)
            sw.cell:SetSize(w, lineH)
        end
        return y + lineH
    end
    pv.sTimers.rows[#pv.sTimers.rows + 1] = pv.types
    pv.rEmphAll = pv.toggle(pv.sTimers, "emphasizeAll", "Emphasise every timer")
    pv.rEmphAt = pv.row(pv.sTimers, "Emphasise from (seconds)", function() return pv.get("emphasizeAll") and true or false end)
    pv.rEmphAt.half = true
    pv.emphAt = pv.slider(pv.rEmphAt, { min = 3, max = 30 }, function(v) pv.set("emphasizeAllAt", v) end)
    function pv.declares(field)
        if st.all then return true end
        local p = RP.packs[st.pack]
        return p and type(p.globalDefaults) == "table" and p.globalDefaults[field] ~= nil
    end
    pv.rShowFrom = pv.row(pv.sTimers, "Show timers from (seconds)", function() return pv.declares("timerShowFrom") end)
    pv.rShowFrom.half = true
    pv.showFrom = pv.slider(pv.rShowFrom, { min = 0, max = 120, step = 5, box = 58, format = function(v) return (tonumber(v) or 0) <= 0 and "Always" or ("%d"):format(v) end },
        function(v) pv.set("timerShowFrom", v) end)
    pv.rSimple = pv.toggle(pv.sTimers, "simpleTimers", "Simple timers", function() return pv.declares("simpleTimers") end)

    function pv.timerTip(row, text)
        local function attach(owner)
            Tip(owner, row.cap:GetText(), text)
            owner:HookScript("OnHide", K.DropTip)
        end
        local control = row.items[1]
        if control.slider then
            row:EnableMouse(true)
            attach(control.slider)
            attach(control.box)
            control.box:HookScript("OnClick", K.DropTip)
        else
            attach(control)
        end
        attach(row)
    end
    pv.timerTip(pv.rEmphAll, "Moves each boss timer to the Emphasised group for its final seconds. Abilities with their own emphasis settings keep their timing.")
    pv.timerTip(pv.rEmphAt, "Moves the bar to the Emphasised group when this many seconds remain.")
    pv.timerTip(pv.rShowFrom, "Hides normal bars until this many seconds remain. 'Always' shows them from the start. Warnings and emphasis keep their own timing.")
    pv.timerTip(pv.rSimple, "New bars use short names like 'Roots' for 'Entangling Roots' and match the warning colour. Your own names and colour settings take priority.")

    pv.sDebuffs = pv.section("Debuffs", function()
        if st.all then return true end
        for _, sw in ipairs(RP.DEBUFF_SWITCHES or {}) do
            if RP:AuraExists(sw.id:format(st.pack or "")) then return true end
        end
        return false
    end)
    for _, sw in ipairs(RP.DEBUFF_SWITCHES or {}) do
        pv.toggle(pv.sDebuffs, sw.field, sw.name, function() return st.all or RP:AuraExists(sw.id:format(st.pack or "")) end)
    end

    pv.sSound = pv.section("Sound")
    pv.ttsRow = pv.row(pv.sSound, "TTS Sound")
    pv.tts = pv.add(pv.ttsRow, st.ttsControl(pv.ttsRow))
    pv.tts:Sync()

    pv.sRaid = pv.section("Raid settings", function() local p = RP.packs[st.pack]; return st.all or (p and p.instance ~= nil) end)
    pv.toggle(pv.sRaid, "autoGossip", "Auto-select gossip")
    pv.toggle(pv.sRaid, "skipCinematics", "Skip cinematics")
    pv.gossipRow = pv.row(pv.sRaid, "", function() return RP:CountLearnedGossip(st.pack) > 0 end)
    pv.gossipRow.half = true
    pv.gossipRow.scope = "pack"
    pv.gosForget = pv.button(pv.gossipRow, "Forget gossip choices", "icon-reset")
    pv.gosForget:SetScript("OnClick", function() if st.pack then RP:ForgetGossip(st.pack) end end)

    pv.import = pv.button(pv.head, "Import", "icon-import")
    pv.import:SetScript("OnClick", function()
        local pack = st.pack
        local p = RP.packs[pack]
        if st.all or not p then return end
        commitFocus()
        local name = p.name or pack
        W.PasteBox("Import pack settings", Addon.Tr("Paste the settings exported from %s."):format(name), "Review", function(text)
            local summary, err = RP:ReviewImport(pack, text)
            if not summary then
                local box = _G.FojjiCoreCopyBox
                if box and box.note then box.note:SetText("|cffff9966" .. err .. "|r")
                elseif Addon.Print then Addon.Print(err) end
                return false
            end
            W.AskBox("Import pack settings", summary, "Import", function()
                if st.all or st.pack ~= pack or RP.packs[pack] ~= p then
                    if Addon.Print then Addon.Print("Pack selection changed. No settings were imported.") end
                    return
                end
                local ok, reason = RP:ImportDefaults(pack, text)
                if ok then
                    for _, rules in pairs(st.varTabs) do
                        for key in pairs(rules) do if p.abilities[key] then rules[key] = nil end end
                    end
                end
                if Addon.Print then Addon.Print(ok and Addon.Tr("Imported settings for %s."):format(name) or reason) end
            end)
            -- The confirmation reuses the paste window.
            return false
        end)
    end)
    pv.export = pv.button(pv.head, "Export", "icon-export")
    pv.export:SetScript("OnClick", function()
        if st.all or not st.pack then return end
        commitFocus()
        local text = RP:ExportDefaults(st.pack)
        if text then K.CopyBox("Export pack settings", text, RP.packs[st.pack].name or st.pack, true) end
    end)
    pv.resetAll = pv.button(pv.head, "Reset all", "icon-reset")
    pv.resetAll:SetScript("OnClick", function()
        if not st.pack then return end
        if st.all then
            W.AskBox("Reset all", "Reset shared settings? Individual pack settings stay the same.", "Reset", function() RP:ResetAllGlobals() end)
            return
        end
        W.AskBox("Reset all", "Everything you changed in this pack goes back to its defaults.", "Reset", function()
            RP:ResetPack(st.pack)
            for id in pairs(RP.SIZE_ANCHORS or {}) do
                for _, f in ipairs({ "w", "h", "size" }) do RP:ResetStyle(id, f) end
                for _, f in ipairs({ "grow", "space", "limit" }) do RP:ResetLayoutField(id, f) end
            end
        end)
    end)

    function pv.layout()
        local width = math.floor(math.max(220, math.min((pBody:GetWidth() or 500) - 14, 900)))
        local head = pv.head
        local hasIcon = head.icon:IsShown()
        local tx = hasIcon and 44 or 0
        for _, widget in ipairs(pv.fits) do widget:fit() end
        pv.import:SetShown(not st.all)
        pv.export:SetShown(not st.all)
        local bw = pv.resetAll:GetWidth()
        if not st.all then bw = bw + pv.import:GetWidth() + pv.export:GetWidth() + 12 end
        local nameNeed = math.max(K.TextWidth(head.name:GetText() or "", 16), K.TextWidth((head.sub:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), 12))
        local beside = width - tx - bw - 16 >= math.min(nameNeed, 260)
        local textW = beside and (width - tx - bw - 16) or (width - tx)
        head.name:ClearAllPoints()
        head.name:SetPoint("TOPLEFT", tx, -1)
        head.name:SetWidth(textW)
        local nameH = tonumber(head.name:GetStringHeight()) or 16
        head.sub:ClearAllPoints()
        head.sub:SetPoint("TOPLEFT", tx, -(nameH + 6))
        head.sub:SetWidth(textW)
        local headH = math.ceil(math.max(hasIcon and 34 or 0, nameH + 6 + (tonumber(head.sub:GetStringHeight()) or 12)))
        local x, top = beside and (width - bw) or 0, beside and 4 or (headH + 8)
        for _, b in ipairs(head.items) do
            b:ClearAllPoints()
            if b:IsShown() then
                if not beside and x > 0 and x + b:GetWidth() > width then
                    x, top = 0, top + pv.CH + 6
                end
                b:SetPoint("TOPLEFT", x, -top)
                x = x + b:GetWidth() + 6
            end
        end
        headH = math.max(headH, top + pv.CH)
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", 0, -2)
        head:SetSize(width, headH)
        local y = 2 + headH
        local two = width >= 480
        local half = two and math.floor((width - pv.GUT) / 2) or width
        local function put(r, x, w, h)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", x, -y)
            r:SetSize(w, h)
        end
        local function isHalf(r)
            local hf = r and r.half
            if type(hf) == "function" then hf = hf() end
            return two and hf and true or false
        end
        local function scoped(x) return not x.scope or (x.scope == "all") == (st.all and true or false) end
        for _, s in ipairs(pv.secs) do
            local on = scoped(s) and (not s.show or s.show())
            if s.btn then s.btn:SetShown(not st.all) end
            local vis = {}
            for _, r in ipairs(s.rows) do
                local rs = on and scoped(r) and (not r.show or r.show()) and true or false
                r:SetShown(rs)
                if rs then vis[#vis + 1] = r end
            end
            s.f:SetShown(#vis > 0)
            if #vis > 0 then
                s.f.t:SetWidth(width - 4 - (s.btn and (s.btn:GetWidth() + 10) or 0))
                local hh = 30 + math.max(0, math.ceil(tonumber(s.f.t:GetStringHeight()) or 12) - 16) + (s.btn and 8 or 0)
                if s.btn then
                    s.f.t:ClearAllPoints()
                    s.f.t:SetPoint("BOTTOMLEFT", 2, 15)
                    s.btn:ClearAllPoints()
                    s.btn:SetPoint("BOTTOMRIGHT", 0, 8)
                end
                y = y + 10
                put(s.f, 0, width, hh)
                y = y + hh
                local i = 1
                while i <= #vis do
                    local r, nx = vis[i], vis[i + 1]
                    if r.block then
                        local h = r:Lay(width, two, half)
                        put(r, 0, width, h)
                        y = y + h + (r.after or pv.GAP)
                        i = i + 1
                    elseif isHalf(r) and isHalf(nx) and not nx.block then
                        local rx = half + pv.GUT
                        local h = math.max(r:Lay(half), nx:Lay(width - rx))
                        put(r, 0, half, h)
                        put(nx, rx, width - rx, h)
                        y = y + h + pv.GAP
                        i = i + 2
                    else
                        local rw = isHalf(r) and half or width
                        local rx = (rw < width and r.right) and (half + pv.GUT) or 0
                        if rx > 0 then rw = width - rx end
                        local h = r:Lay(rw)
                        put(r, rx, rw, h)
                        y = y + h + pv.GAP
                        i = i + 1
                    end
                end
            end
        end
        pBody:SetHeight(y + 12)
    end

    local function refreshPackView()
        local pack = st.pack
        local p = RP.packs[pack]
        local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
        pv.head.icon:SetShown(p.icon ~= nil and not st.all)
        if p.icon then pv.head.icon:SetIcon(p.icon) end
        pv.head.name:SetText(st.all and "All packs" or (p.name or p.key))
        local n = RP:CountCustomized(pack) + RP:CountCustomizedDebuffs(pack)
        local parts = {}
        if st.all then
            parts[1] = "A pack's own setting wins"
        else
            if p.version then parts[#parts + 1] = "Version " .. p.version end
            parts[#parts + 1] = n > 0 and ("|cFFffe066" .. plural(n, "change", "changes") .. "|r") or "No changes"
        end
        if RP:TimelineOff() then parts[#parts + 1] = "|cFFffe066The game's boss timeline is switched off|r" end
        pv.head.sub:SetText(table.concat(parts, "  ·  "))

        local mode = RP:GetGlobal(pack, "barColorMode") or 1
        local normal, emph = pv.KINDS[1].l.colour, pv.KINDS[2].l.colour
        normal.dd:SetText(pv.COLOUR_MODES[mode] or "")
        normal.sw:SetValue(RP:GetGlobal(pack, "barColor"), { 0.25, 0.56, 1 })
        normal.sw:SetShown(mode == 2)
        local timerBar = RP.LookRenderers and RP:LookRenderers("Fojji Anchors - Boss Timers")[1]
        local packColour = timerBar and type(timerBar.barColor) == "table" and timerBar.barColor or RP.GLOBAL_FIELDS.barColor
        normal.pack:SetValue({ packColour[1], packColour[2], packColour[3] })
        normal.pack:SetShown(mode == 1)
        for i, t in ipairs(RP.TYPES) do pv.typeSw[i]:SetValue(RP:GetTypeColor(pack, t.key)) end
        local emode = RP:GetGlobal(pack, "emphColorMode") or 1
        emph.dd:SetText(pv.EMPH_MODES[emode] or "")
        emph.sw:SetValue(RP:GetGlobal(pack, "emphColor"), { 1, 0.28, 0.33 })
        emph.sw:SetShown(emode == 2)
        local canPreview = RP:DemoAura() ~= nil
        local previewing = RP.IsTimerPreview and RP:IsTimerPreview()
        pv.preview.label:SetText(previewing and "Stop" or "Preview")
        pv.preview:SetKind(previewing and "primary" or "ghost")
        pv.preview:SetEnabled(canPreview)
        pv.preview:SetAlpha(canPreview and 1 or 0.45)
        pv.noAnchors:SetShown(not canPreview and not st.all)
        for _, f in ipairs({ "emphasizeAll", "simpleTimers", "autoGossip", "skipCinematics" }) do pv[f]:SetValue(pv.get(f)) end
        pv.emphAt:SetValue(pv.get("emphasizeAllAt") or 10)
        pv.showFrom:SetValue(pv.get("timerShowFrom") or 0)
        for _, sw in ipairs(RP.DEBUFF_SWITCHES or {}) do pv[sw.field]:SetValue(pv.get(sw.field)) end
        pv.gossipRow.cap:SetText(plural(RP:CountLearnedGossip(pack), "gossip choice", "gossip choices"))
        pv.tts:Sync()
        pv.layout()
    end
    pScroll:HookScript("OnSizeChanged", function() if packView:IsShown() and st.pack then pv.layout() end end)

    local layAbility
    local LOOK_NAME = { text = "Text", soon = "Text, no countdown", countdown = "Countdown", icon = "Icon", largeicon = "Large icon", barlarge = "Large bar", bar = "Bar", barsmall = "Small bar", special = "Special bar", circle = "Circle", list = "List",
        timer = "Boss timer", emph = "Emphasised", count = "Countdown", active = "Effect bar" }
    local function looksOf(ab, field)
        local out = {}
        for part in (RP:Get(st.pack, ab.key, field, true) or ""):gmatch("[^,]+") do out[#out + 1] = LOOK_NAME[part] or part end
        return table.concat(out, ", ")
    end
    local function moments(ab)
        local out = {}
        local function add(on, label, field)
            if RP:Get(st.pack, ab.key, on) then out[#out + 1] = { label = label, look = field and looksOf(ab, field) or nil } end
        end
        add("alert", "Alert", "style")
        if castTime(ab) then add("cast", "Cast", "castStyle") end
        add("prewarn", "Pre-warning", "pwStyle")
        add("timer", "Timer")
        if #out == 0 then out[1] = { label = "Nothing switched on" } end
        return out
    end
    local function summary(ab)
        local parts = {}
        local function add(on, label, field)
            if RP:Get(st.pack, ab.key, on) then parts[#parts + 1] = "|cFF9aa3ad" .. label .. "|r " .. looksOf(ab, field) end
        end
        add("alert", "Alert", "style")
        if castTime(ab) then add("cast", "Cast", "castStyle") end
        add("prewarn", "Pre-warning", "pwStyle")
        if RP:Get(st.pack, ab.key, "timer") then parts[#parts + 1] = "|cFF9aa3adTimer|r" end
        if #parts == 0 then return "|cFF7a828cNothing switched on|r" end
        return table.concat(parts, "   ")
    end
    -- The overview: one line per ability. Its columns say what each moment shows as.
    local MOMENT_COLS = {
        { title = "ALERT", on = "alert", field = "style" },
        { title = "CAST", on = "cast", field = "castStyle", needsCast = true },
        { title = "PRE-WARNING", on = "prewarn", field = "pwStyle" },
        { title = "TIMER", on = "timer" },
    }
    local ovPlate = CreateFrame("Frame", nil, body)
    Surface(ovPlate, "panel", 0.6, "borderDim", 1)
    ovPlate:Hide()
    ovPlate.cols = {}
    for i, col in ipairs(MOMENT_COLS) do
        ovPlate.cols[i] = T(ovPlate, 11, "dim")
        ovPlate.cols[i]:SetText(col.title)
    end
    ovPlate.colName = T(ovPlate, 11, "dim")
    ovPlate.colName:SetText("ABILITY")
    local cards = {}
    local function card(i)
        local c = cards[i]
        if c then return c end
        c = CreateFrame("Button", nil, ovPlate)
        c.hl = c:CreateTexture(nil, "BACKGROUND")
        c.hl:SetTexture(WHITE)
        c.hl:SetPoint("TOPLEFT", -6, 0); c.hl:SetPoint("BOTTOMRIGHT", 6, 0)
        -- the ability's type colour
        c.kind = c:CreateTexture(nil, "ARTWORK")
        c.kind:SetTexture(WHITE)
        c.kind:SetSize(3, 34)
        c.kind:SetPoint("LEFT", 0, 0)
        c.icon = Icon(c, 34)
        c.icon:SetPoint("LEFT", 11, 0)
        c.name = T(c, 15, "text")
        c.name:SetPoint("LEFT", c.icon, "RIGHT", 8, 0)
        c.name:SetWordWrap(true)
        c.name:SetJustifyH("LEFT")
        c.cells = {}
        for k = 1, #MOMENT_COLS do
            c.cells[k] = T(c, 11, "dim")
            c.cells[k]:SetWordWrap(true)
            c.cells[k]:SetJustifyH("LEFT")
        end
        -- narrow windows: the moments go on a line under the name
        c.sub = T(c, 10, "dim")
        c.sub:SetWordWrap(true)
        c.sub:SetJustifyH("LEFT")
        c.changed = c:CreateTexture(nil, "OVERLAY")
        c.changed:SetTexture(WHITE)
        c.changed:SetVertexColor(1, 0.85, 0.3, 1)
        c.changed:SetSize(5, 5)
        c.changed:SetPoint("RIGHT", -22, 0)
        c.chev = Glyph(c, "icon-chevron-right", 12, "dim")
        c.chev:SetPoint("RIGHT", -2, 0)
        function c:Paint()
            self.hl:SetVertexColor(1, 1, 1, self.hover and 0.05 or 0)
            self.chev:SetColorName(self.hover and "white" or "dim")
            self.name:SetColorName(self.hover and "white" or "text")
        end
        c:SetScript("OnEnter", function(self) self.hover = true; self:Paint() end)
        c:SetScript("OnLeave", function(self) self.hover = false; self:Paint() end)
        c:SetScript("OnClick", function(self)
            -- a click opens that ability on its own page
            local sel = st.sel
            if not (sel and (sel.kind == "boss" or sel.kind == "all") and self.key) then return end
            st.sel = { kind = "ability", key = self.key }
            refresh()
        end)
        Flash(c)
        cards[i] = c
        return c
    end
    local allHeads = {}
    local function layBoss(bossKey, y, width)
        local n, h = 0, 0
        local all = bossKey == "ALL"
        local w = width - 2 * V_PAD
        local wide = false
        local cellW = math.floor(math.max(80, math.min(104, (w - 190) / 4)))
        local cellsX = w - 34 - 4 * cellW
        local nameW = (w - 34) - 57 - 12
        local py = 6
        ovPlate.colName:SetShown(wide)
        for k, t in ipairs(ovPlate.cols) do
            t:SetShown(wide)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", V_PAD + cellsX + (k - 1) * cellW, -12)
        end
        ovPlate.colName:ClearAllPoints()
        ovPlate.colName:SetPoint("TOPLEFT", V_PAD + 36, -12)
        if wide then py = 32 end
        local bosses = all and RP:GetBosses(st.pack) or { { key = bossKey } }
        for _, boss in ipairs(bosses) do
          local abilities = RP:GetAbilities(st.pack, boss.key)
          if all and #abilities > 0 then
            h = h + 1
            local lab = allHeads[h]
            if not lab then lab = sectionLabel(ovPlate); allHeads[h] = lab end
            lab:Set(boss.name or boss.key)
            lab:SetBoss(boss.key)
            lab:ClearAllPoints()
            lab:SetPoint("TOPLEFT", V_PAD, -py)
            lab:SetWidth(w)
            lab:Show()
            py = py + 28
          end
          for _, ab in ipairs(abilities) do
            n = n + 1
            local c = card(n)
            c.key = ab.key
            c.icon:SetIcon(RP:IconFor(st.pack, ab.key) or ab.icon)
            c.name:SetWidth(nameW)
            c.name:SetText(RP:GetName(st.pack, ab.key))
            local kc = RP:GetTypeColor(st.pack, RP:GetKind(st.pack, ab.key))
            c.kind:SetShown(type(kc) == "table")
            if type(kc) == "table" then c.kind:SetVertexColor(kc[1], kc[2], kc[3], 1) end
            local rowH = math.max(48, math.ceil((tonumber(c.name:GetStringHeight()) or 16) + 18))
            local parts = {}
            for k, col in ipairs(MOMENT_COLS) do
                local cell = c.cells[k]
                local on = RP:Get(st.pack, ab.key, col.on) and not (col.needsCast and not castTime(ab))
                local text = on and (col.field and looksOf(ab, col.field) or "On") or nil
                if on then parts[#parts + 1] = col.title:sub(1, 1) .. col.title:sub(2):lower() .. (col.field and (" " .. text) or "") end
                cell:SetShown(wide)
                if wide then
                    cell:SetWidth(cellW - 8)
                    cell:SetText(text or "-")
                    cell:SetColorName(on and "text" or "dim")
                    cell:SetAlpha(on and 0.9 or 0.45)
                    cell:ClearAllPoints()
                    cell:SetPoint("LEFT", c, "LEFT", cellsX + (k - 1) * cellW, 0)
                    rowH = math.max(rowH, math.ceil((tonumber(cell:GetStringHeight()) or 12) + 14))
                end
            end
            -- under the name: what kind of ability it is, in its type colour, and its cast time
            do
                local bits = {}
                local kind = RP:GetKind(st.pack, ab.key)
                if not (ab.discovered and kind == "UNKNOWN") then
                    local tc = type(kc) == "table" and kc or { 0.7, 0.72, 0.76 }
                    bits[#bits + 1] = ("|cFF%02x%02x%02x%s|r"):format(math.floor(tc[1] * 255), math.floor(tc[2] * 255), math.floor(tc[3] * 255), TYPE_NAMES[kind] or kind)
                end
                if ab.mythic then bits[#bits + 1] = "|cFFff9a3dMythic|r" end
                if castTime(ab) then bits[#bits + 1] = Addon.Tr("Cast %.1fs"):format(castTime(ab)) end
                c.sub:SetShown(#bits > 0)
                c.sub:SetWidth(nameW)
                c.sub:SetText(table.concat(bits, "  ·  "))
                local nh = math.ceil(tonumber(c.name:GetStringHeight()) or 16)
                local sh = #bits > 0 and (math.ceil(tonumber(c.sub:GetStringHeight()) or 12) + 4) or 0
                rowH = math.max(48, nh + sh + 16)
                c.name:ClearAllPoints()
                c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 57, -math.floor((rowH - nh - sh) / 2))
                c.sub:ClearAllPoints()
                c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -4)
            end
            if true then
            else
                c.sub:SetWidth(nameW)
                c.sub:SetText(#parts > 0 and table.concat(parts, "  ·  ") or "Nothing switched on")
                c.name:SetPoint("TOPLEFT", c, "TOPLEFT", 36, -7)
                c.sub:ClearAllPoints()
                c.sub:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -3)
                rowH = math.ceil((tonumber(c.name:GetStringHeight()) or 13) + 3 + (tonumber(c.sub:GetStringHeight()) or 12) + 14)
            end
            c.changed:SetShown(RP:IsCustomized(st.pack, ab.key) and true or false)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", V_PAD, -py)
            c:SetSize(w, rowH)
            c:Show(); c:Paint()
            py = py + rowH
          end
        end
        local customs = (not all) and RP.CustomAlerts and RP:CustomAlerts(st.pack, bossKey) or {}
        ovPlate.custom = ovPlate.custom or {}
        if #customs > 0 then
            local head = ovPlate.customHead
            if not head then
                head = T(ovPlate, 13, "accent")
                head:SetText("Custom alerts")
                ovPlate.customHead = head
            end
            py = py + (n > 0 and 14 or 4)
            head:ClearAllPoints()
            head:SetPoint("TOPLEFT", V_PAD, -py)
            head:Show()
            py = py + 24
            for i, it in ipairs(customs) do
                local r = ovPlate.custom[i]
                if not r then
                    r = CreateFrame("Button", nil, ovPlate)
                    r.sw = BoxSwitch(r, function(v) if r.id and st.pack then RP:SetCustomAlert(st.pack, r.id, v) end end)
                    r.sw:SetPoint("RIGHT", -4, 0)
                    r.name = T(r, 13, "text")
                    r.name:SetPoint("LEFT", 2, 0)
                    r.name:SetPoint("RIGHT", r.sw, "LEFT", -10, 0)
                    r.name:SetWordWrap(true)
                    r.name:SetJustifyH("LEFT")
                    r.sub = T(r, 11, "dim")
                    r.sub:SetWordWrap(true)
                    r.sub:SetJustifyH("LEFT")
                    r.div = solid(r:CreateTexture(nil, "BACKGROUND"), "borderDim", 1)
                    Addon.UIKit.PixelLine(r.div)
                    r.div:SetPoint("TOPLEFT")
                    r.div:SetPoint("TOPRIGHT")
                    r:SetScript("OnClick", function() r.sw:Click() end)
                    ovPlate.custom[i] = r
                end
                r.id = it.id
                r.name:SetText(it.name)
                r.name:SetColorName(it.on and "text" or "dim")
                r.sw:SetValue(it.on)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", V_PAD, -py)
                r:SetWidth(w)
                local subText = (it.where and it.info) and (it.where .. "  ·  " .. it.info) or it.where or it.info
                r.name:ClearAllPoints()
                r.sub:ClearAllPoints()
                r.sub:SetShown(subText ~= nil)
                local rh
                if subText then
                    r.sub:SetText(subText)
                    r.name:SetPoint("TOPLEFT", 2, -8)
                    r.name:SetPoint("RIGHT", r.sw, "LEFT", -10, 0)
                    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
                    r.sub:SetPoint("RIGHT", r.sw, "LEFT", -10, 0)
                    rh = math.ceil((tonumber(r.name:GetStringHeight()) or 14) + (tonumber(r.sub:GetStringHeight()) or 12) + 21)
                else
                    r.name:SetPoint("LEFT", 2, 0)
                    r.name:SetPoint("RIGHT", r.sw, "LEFT", -10, 0)
                    rh = math.max(32, math.ceil((tonumber(r.name:GetStringHeight()) or 14) + 16))
                end
                r:SetHeight(rh)
                r:Show()
                py = py + rh
            end
        elseif ovPlate.customHead then
            ovPlate.customHead:Hide()
        end
        for i = #customs + 1, #ovPlate.custom do ovPlate.custom[i]:Hide() end
        for i = h + 1, #allHeads do allHeads[i]:Hide() end
        for i = n + 1, #cards do cards[i]:Hide() end
        if n == 0 and #customs == 0 then
            ovPlate:Hide()
            bossView.text:SetText("No abilities yet.")
            bossView:ClearAllPoints()
            bossView:SetPoint("TOPLEFT", 0, -y)
            bossView:SetSize(width, 30)
            bossView:Show()
            return y + 30
        end
        ovPlate:ClearAllPoints()
        ovPlate:SetPoint("TOPLEFT", 0, -y)
        ovPlate:SetSize(width, py + 6)
        ovPlate:Show()
        return y + py + 6 + 10
    end

    local secs = {}
    local secN
    local abPlate = CreateFrame("Frame", nil, body)
    Surface(abPlate, "panel", 0.6, "borderDim", 1)
    abPlate:SetFrameLevel(math.max(0, body:GetFrameLevel()))
    abPlate:Hide()
    -- The sample and its playback buttons stay above the settings scroll frame.
    local strip = CreateFrame("Frame", nil, editor)
    Surface(strip, "frame", 0.84, "borderDim", 1)
    strip:Hide()
    strip.cells = {}
    strip.moments = {
        display = { key = "display", f = "display" },
        prewarn = { key = "prewarn", f = "pwStyle", text = "pwText" },
        timer = { key = "timer", f = "timerPart" },
    }
    strip.title = T(strip, 12, "text")
    strip.title:SetPoint("LEFT", strip, "TOPLEFT", 12, -(CTRL_H / 2 + 6))
    strip.title:SetWordWrap(false)
    Tip(view, "View", "Keep the alert on screen while you edit.")
    Tip(preview, "Preview", "Play the ability once with its sounds and timing.")
    function strip.cell(i)
        local c = strip.cells[i]
        if c then return c end
        c = CreateFrame("Frame", nil, strip)
        c:SetClipsChildren(true)
        c.text = T(c, 20, "white", "CENTER")
        c.text.colorName = nil
        c.number = T(c, 32, "white", "CENTER")
        c.number.colorName = nil
        c.number:SetPoint("TOP", c, "TOP", 0, -3)
        c.icons = { Icon(c, 30), Icon(c, 42) }
        c.ringBg = c:CreateTexture(nil, "ARTWORK", nil, 1)
        c.ringBg:SetTexture(K.TEX .. "ui-ring", nil, nil, "TRILINEAR")
        c.ring = c:CreateTexture(nil, "ARTWORK", nil, 2)
        c.ring:SetTexture(K.TEX .. "ui-ring", nil, nil, "TRILINEAR")
        c.bars = {}
        for k = 1, 2 do
            local b = CreateFrame("Frame", nil, c)
            b.bg = b:CreateTexture(nil, "BACKGROUND")
            b.bg:SetTexture(WHITE)
            b.bg:SetAllPoints()
            b.fill = b:CreateTexture(nil, "BORDER")
            b.fill:SetTexture(WHITE)
            b.fill:SetPoint("TOPLEFT")
            b.fill:SetPoint("BOTTOMLEFT")
            b.icon = b:CreateTexture(nil, "ARTWORK")
            Addon.UIKit.Crop(b.icon)
            b.icon:SetPoint("LEFT", 2, 0)
            b.t = T(b, 11, "white")
            b.t:SetWordWrap(true)
            b.t:SetJustifyH("LEFT")
            b.time = T(b, 11, "white", "RIGHT")
            b.time:SetPoint("RIGHT", -6, 0)
            c.bars[k] = b
        end
        c.list = T(c, 11, "text")
        c.list:SetWordWrap(true)
        c.list:SetJustifyH("LEFT")
        strip.cells[i] = c
        return c
    end
    -- the anchor a display of a part is drawn at ("Fojji Anchors - Text [Vertical]")
    function strip.anchorOf(field, key)
        for _, it in ipairs(st.partItems[field] or {}) do
            if it.key == key then return it.anchor end
        end
        if not RP.LOOK_FIELDS[field] then return nil end
        for _, l in ipairs(RP:GetLooks(RP.LOOK_FIELDS[field], st.pack)) do
            if l.key == key then return l.anchor end
        end
    end

    -- The selected format has its own switch beneath the thumbnails.
    function strip.layLookHead(ab, rail, x, y, w)
        local h = strip.head
        if not h then
            h = CreateFrame("Frame", nil, body)
            h:SetHeight(RAIL_H)
            h.name = T(h, 14, "white")
            h.name:SetPoint("LEFT", 0, 0)
            h.sw = BoxSwitch(h, function() if h.rail and h.key then h.rail.w.onToggle(h.key) end end)
            h.sw:SetPoint("RIGHT", 0, 0)
            h.state = T(h, 13, "text", "RIGHT")
            h.state:SetPoint("RIGHT", h.sw, "LEFT", -10, 0)
            h.click = CreateFrame("Button", nil, h)
            h.click:SetPoint("TOPLEFT", h.state, "TOPLEFT", -6, 6)
            h.click:SetPoint("BOTTOMRIGHT", h.sw, "BOTTOMRIGHT", 0, -6)
            h.click:SetScript("OnClick", function() h.sw:Click() end)
            h.sw:SetFrameLevel(h.click:GetFrameLevel() + 1)
            h.line = solid(h:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            Addon.UIKit.PixelLine(h.line)
            h.line:SetPoint("BOTTOMLEFT")
            h.line:SetPoint("BOTTOMRIGHT")
            strip.head = h
        end
        local key, isOn = st.pickLook(ab, rail.def.f)
        h.rail, h.key = rail, key
        h.name:SetText(LOOK_NAME[key] or key or "")
        h.sw:SetValue(isOn)
        h.state:SetText(isOn and "Enabled" or "Off")
        h.state:SetColorName(isOn and "white" or "dim")
        strip.lookOff = not isOn
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", x, -y)
        h:SetWidth(w)
        h:Show()
        return y + RAIL_H + 10
    end

    -- Style: how every display of this kind looks. Read from the pack's own aura and written back
    -- to it, so what is set here is what shows in the fight.
    strip.styleRows = {}
    strip.styleDefs = {
        font = { label = "Font", kind = "list", media = "font", title = "Choose a font" },
        size = { label = "Font size", kind = "step", min = 6, max = 72 },
        outline = { label = "Outline", kind = "menu", items = { { "None", "None" }, { "OUTLINE", "Outline" }, { "THICKOUTLINE", "Thick outline" } } },
        texture = { label = "Bar texture", kind = "list", media = "statusbar", title = "Choose a bar texture" },
        w = { label = "Width", kind = "step", min = 4, max = 800 },
        h = { label = "Height", kind = "step", min = 4, max = 400 },
    }
    function strip.hideStyle()
        for _, r in pairs(strip.styleRows) do r:Hide() end
        if strip.styleHead then strip.styleHead:Hide() end
        if strip.head then strip.head:Hide() end
        strip.lookOff = nil
    end
    function strip.styleRow(field)
        local r = strip.styleRows[field]
        if r then return r end
        local def = strip.styleDefs[field]
        r = CreateFrame("Frame", nil, body)
        r:SetHeight(CAP_TOP + CTRL_H)
        r.cap = T(r, 12, "dim")
        r.cap:SetPoint("TOPLEFT", 0, 0)
        r.cap:SetText(def.label)
        r.reset = W.ResetMark(r, function() if r.anchor then RP:ResetStyle(r.anchor, field) end end)
        r.reset:SetPoint("LEFT", r.cap, "RIGHT", 4, 0)
        r.reset:SetScale(0.8)
        local function change(v) if r.anchor then RP:SetStyle(r.anchor, field, v) end end
        if def.kind == "step" then
            r.w = W.Stepper(r, def.min, def.max, 1, change, "")
            r.w:SetSize(110, CTRL_H)
            r.w.minus:SetSize(22, CTRL_H - 2); r.w.plus:SetSize(22, CTRL_H - 2)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
        else
            r.w = W.Dropdown(r, 160, function(self)
                if def.kind == "menu" then
                    local entries = {}
                    for _, it in ipairs(def.items) do
                        entries[#entries + 1] = { text = it[2], selected = r.value == it[1], onClick = function() change(it[1]) end }
                    end
                    openMenu(self, entries)
                    return
                end
                local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
                local items = {}
                for _, name in ipairs(LSM and LSM:List(def.media) or {}) do items[#items + 1] = { value = name, text = name } end
                openPicker(self, { current = r.value, items = items, title = def.title, onPick = change })
            end)
            r.w:SetHeight(CTRL_H)
            r.w:SetPoint("TOPLEFT", 0, -CAP_TOP)
            r.w:SetPoint("RIGHT")
        end
        strip.styleRows[field] = r
        return r
    end
    -- lays the style rows of the picked display in two columns; returns the new y
    function strip.layStyle(ab, def, x, y, w)
        local key = st.pickLook(ab, def.f)
        local anchor = key and strip.anchorOf(st.realField(ab, def.f), key)
        local fields = anchor and RP.StyleFields and RP:StyleFields(anchor) or {}
        if #fields == 0 then return y end
        local h = strip.styleHead
        if not h then
            h = CreateFrame("Frame", nil, body)
            h:SetHeight(24)
            h.t = T(h, 13, "accent")
            h.t:SetPoint("TOPLEFT", 0, -6)
            h.t:SetText("Style")
            h.line = solid(h:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            Addon.UIKit.PixelLine(h.line)
            h.line:SetPoint("LEFT", h.t, "RIGHT", 8, 0)
            h.line:SetPoint("RIGHT", h, "RIGHT", 0, 0)
            strip.styleHead = h
        end
        y = y + 4
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", x, -y)
        h:SetWidth(w)
        h:SetAlpha(strip.lookOff and 0.4 or 1)
        h:Show()
        y = y + 24 + 8
        local colW = math.floor((w - 16) / 2)
        for i, field in ipairs(fields) do
            local r = strip.styleRow(field)
            local sd = strip.styleDefs[field]
            r.anchor = anchor
            r.value = RP:GetStyle(anchor, field)
            if sd.kind == "step" then
                r.w:SetValue(tonumber(r.value) or sd.min)
            elseif sd.kind == "menu" then
                local text = tostring(r.value or "")
                for _, it in ipairs(sd.items) do if it[1] == r.value then text = it[2] end end
                r.w:SetText(text)
            else
                r.w:SetText(tostring(r.value or ""))
            end
            r.reset:SetShown(RP:IsStyleSet(anchor, field))
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", x + ((i - 1) % 2) * (colW + 16), -(y + math.floor((i - 1) / 2) * (CAP_TOP + CTRL_H + 8)))
            r:SetWidth(colW)
            r:SetAlpha(strip.lookOff and 0.4 or 1)
            r:Show()
        end
        return y + math.ceil(#fields / 2) * (CAP_TOP + CTRL_H + 8)
    end

    -- Drawing a display the way its aura really looks: font, size, outline, bar texture, sizes and
    -- the places of its texts all come from the pack's display aura.
    function strip.font(fs, name, size, flags, color)
        local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
        local path = LSM and name and LSM:Fetch("font", name, true) or STANDARD_TEXT_FONT
        if flags == "None" then flags = "" end
    Addon.UIKit.Type(fs, size or 12, 1, path, flags or "")
        if color then fs:SetTextColor(color[1] or 1, color[2] or 1, color[3] or 1, color[4] or 1) end
    end
    -- the texts an aura puts on or around a bar, icon or ring
    function strip.subtexts(host, d, words)
        host.subs = host.subs or {}
        local n, above, below = 0, 0, 0
        for _, sr in ipairs(type(d.subRegions) == "table" and d.subRegions or {}) do
            if type(sr) == "table" and sr.type == "subtext" and sr.text_visible ~= false then
                local txt = tostring(sr.text_text or "")
                if words.picked then txt = txt:gsub("|c%x%x%x%x%x%x%x%x([^|]-%%text)", "%1") end
                txt = txt:gsub("%%text", words.text):gsub("%%%d*%.?n", words.name):gsub("%%%d*%.?[pt]", words.time)
                txt = txt:gsub("%%%d*%.?%a+", "")
                local bare = txt:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[%s«»]", "")
                if bare ~= "" then
                    n = n + 1
                    local fs = host.subs[n]
                    if not fs then
                        fs = host:CreateFontString(nil, "OVERLAY")
                        host.subs[n] = fs
                    end
                    local size = tonumber(sr.text_fontSize) or 12
                    strip.font(fs, sr.text_font, size, sr.text_fontType, sr.text_color)
                    fs:SetText(txt)
                    local ap = tostring(sr.anchor_point or "CENTER")
                    local ox, oy = tonumber(sr.text_anchorXOffset) or 0, tonumber(sr.text_anchorYOffset) or 0
                    fs:ClearAllPoints()
                    local hh = (host:GetHeight() or 0) / 2
                    if ap == "TOP" or ap:find("OUTER_TOP", 1, true) then
                        fs:SetPoint("BOTTOM", host, "TOP", ox, oy)
                        above = math.max(above, oy + size + 4)
                    elseif ap == "BOTTOM" or ap:find("OUTER_BOTTOM", 1, true) then
                        fs:SetPoint("TOP", host, "BOTTOM", ox, oy)
                        below = math.max(below, -oy + size + 4)
                    else
                        if ap:find("LEFT", 1, true) then fs:SetPoint("LEFT", host, "LEFT", (host.textLeft or 0) + 4 + ox, oy)
                        elseif ap:find("RIGHT", 1, true) then fs:SetPoint("RIGHT", host, "RIGHT", -4 + ox, oy)
                        else fs:SetPoint("CENTER", host, "CENTER", ox, oy) end
                        above = math.max(above, oy + size / 2 + 2 - hh)
                        below = math.max(below, -oy + size / 2 + 2 - hh)
                    end
                    fs:Show()
                end
            end
        end
        for i = n + 1, #host.subs do host.subs[i]:Hide() end
        return math.max(0, above), math.max(0, below)
    end
    -- draws the picked display of the open part from its aura; returns the height, or nil when
    -- the aura can't be found (then the plain sketch is drawn instead)
    function strip.real(c, ab, m, key, w)
        local anchor = (m.f and strip.anchorOf(m.f, key)) or (m.key == "timer" and "Fojji Anchors - Boss Timers") or nil
        local d = anchor and RP.LookRenderers and (RP:LookRenderer(anchor, key) or RP:LookRenderers(anchor)[1])
        if not d then return nil end
        local kind = d.regionType
        if kind ~= "text" and kind ~= "aurabar" and kind ~= "icon" and kind ~= "progresstexture" then return nil end
        local vi = layer(ab)
        local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
        local name = RP:GetName(st.pack, ab.key)
        local icon = RP:IconFor(st.pack, ab.key, v and RP:CastsExample(v.casts) or nil) or ab.icon
        local txt = m.text and get(ab, m.text)
        if type(txt) ~= "string" or txt == "" then txt = name end
        local words = { text = txt, name = name, time = m.key == "timer" and "24" or "2.1" }
        local pw = m.key == "prewarn"
        local picked = get(ab, pw and "pwTextColor" or "textColor")
        if kind ~= "text" and m.key ~= "timer" and type(picked) == "table" and picked[1] then
            words.text = ("|cFF%02x%02x%02x"):format(math.floor(picked[1] * 255 + 0.5), math.floor(picked[2] * 255 + 0.5), math.floor(picked[3] * 255 + 0.5)) .. txt .. "|r"
            words.picked = true
        end
        local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
        for _, o in ipairs({ c.text, c.number, c.icons[1], c.icons[2], c.ring, c.ringBg, c.bars[1], c.bars[2], c.list }) do o:Hide() end
        if not c.host then
            c.host = CreateFrame("Frame", nil, c)
            c.host.bg = c.host:CreateTexture(nil, "BACKGROUND")
            c.host.fill = c.host:CreateTexture(nil, "BORDER")
            c.host.icon = c.host:CreateTexture(nil, "ARTWORK")
            Addon.UIKit.Crop(c.host.icon)
        end
        local host = c.host
        host.bg:Hide(); host.fill:Hide(); host.icon:Hide()
        for _, fs in ipairs(host.subs or {}) do fs:Hide() end
        local y = 6
        if kind == "text" then
            host:Hide()
            local tc = picked
            if not (type(tc) == "table" and tc[1]) then
                tc = RP.LookTextColor and RP:LookTextColor(anchor, key) or (type(d.color) == "table" and d.color) or { 1, 1, 1 }
            end
            c.text:Show()
            strip.font(c.text, d.font, tonumber(d.fontSize) or 18, d.outline, tc)
            c.text:SetWordWrap(true)
            c.text:SetWidth(w - 20)
            c.text:SetText(txt)
            c.text:ClearAllPoints()
            c.text:SetPoint("TOP", c, "TOP", 0, -y)
            local th = math.ceil(tonumber(c.text:GetStringHeight()) or 22)
            if not c.sides then
                c.sides = {}
                for i = 1, 2 do
                    c.sides[i] = c:CreateTexture(nil, "ARTWORK")
                    c.sides[i]:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                end
            end
            local size = math.max(12, math.min(th, tonumber(d.fontSize) or 18))
            local half = math.min(w - 20, tonumber(c.text:GetStringWidth()) or 0) / 2 + 6 + size / 2
            for i, side in ipairs(pw and {} or c.sides) do
                side:SetTexture(icon)
                side:SetSize(size, size)
                side:ClearAllPoints()
                side:SetPoint("CENTER", c.text, "CENTER", i == 1 and -half or half, 0)
                side:Show()
            end
            return y + th + 6
        end
        host:Show()
        local hw, hh = tonumber(d.width) or 200, tonumber(d.height) or 24
        -- shown at its real size; only made smaller when it wouldn't fit the panel
        local scale = math.min(1, (w - 24) / hw, 130 / hh)
        host:SetScale(scale)
        host:SetSize(hw, hh)
        host.textLeft = 0
        if kind == "aurabar" then
            local bc = d.barColor
            if m.key == "timer" and key ~= "active" then bc = RP:GetBarColor(st.pack, ab.key, key == "emph") or bc end
            if m.f == "castStyle" and (key == "barlarge" or key == "bar" or key == "barsmall") then
                local cc = get(ab, "castColor")
                if type(cc) == "table" and cc[1] then bc = cc end
            end
            if type(bc) ~= "table" then bc = { 0.3, 0.55, 1 } end
            local bg = type(d.backgroundColor) == "table" and d.backgroundColor or { 0, 0, 0, 0.6 }
            host.bg:Show()
            host.bg:SetTexture(WHITE)
            host.bg:ClearAllPoints()
            host.bg:SetAllPoints()
            host.bg:SetVertexColor(bg[1], bg[2], bg[3], bg[4] or 1)
            local showIcon = d.icon and true or false
            local left = 0
            if showIcon then
                host.icon:Show()
                host.icon:SetSize(hh, hh)
                host.icon:ClearAllPoints()
                host.icon:SetPoint(d.icon_side == "RIGHT" and "RIGHT" or "LEFT", 0, 0)
                host.icon:SetTexture(icon)
                left = hh
            end
            local fx = (showIcon and d.icon_side ~= "RIGHT") and left or 0
            host.textLeft = fx
            host.fill:Show()
            host.fill:SetTexture((LSM and d.texture and LSM:Fetch("statusbar", d.texture, true)) or WHITE)
            host.fill:SetVertexColor(bc[1], bc[2], bc[3], bc[4] or 1)
            host.fill:ClearAllPoints()
            host.fill:SetPoint("TOPLEFT", fx, 0)
            host.fill:SetPoint("BOTTOMLEFT", fx, 0)
            host.fill:SetWidth(math.max(1, (hw - left) * 0.62))
        elseif kind == "icon" then
            host.icon:Show()
            host.icon:SetSize(hw, hh)
            host.icon:ClearAllPoints()
            host.icon:SetPoint("CENTER")
            host.icon:SetTexture(icon)
        else
            local rc = get(ab, pw and "pwRingColor" or "ringColor")
            if not (type(rc) == "table" and rc[1]) then rc = type(d.foregroundColor) == "table" and d.foregroundColor or { 1, 0.92, 0 } end
            host.fill:Show()
            host.fill:SetTexture(d.foregroundTexture or (K.TEX .. "ui-ring"))
            host.fill:ClearAllPoints()
            host.fill:SetAllPoints()
            host.fill:SetVertexColor(rc[1], rc[2], rc[3], rc[4] or 1)
            if get(ab, pw and "pwRingBg" or "ringBg") ~= false then
                local bg = type(d.backgroundColor) == "table" and d.backgroundColor or { 0, 0, 0, 0.6 }
                host.bg:Show()
                host.bg:SetTexture(d.backgroundTexture or d.foregroundTexture or (K.TEX .. "ui-ring"))
                host.bg:ClearAllPoints()
                host.bg:SetAllPoints()
                host.bg:SetVertexColor(bg[1], bg[2], bg[3], bg[4] or 1)
            end
        end
        local above, below = strip.subtexts(host, d, words)
        local room = strip.H - 12
        if (above + hh + below) * scale > room then
            scale = room / (above + hh + below)
            host:SetScale(scale)
        end
        host:ClearAllPoints()
        host:SetPoint("TOP", c, "TOP", 0, -(y / scale + above))
        return y + (above + hh + below) * scale + 6
    end

    -- draws one part into a cell of the given width; returns the height it needs
    function strip.fade(c, ab, m, part)
        local field = (m.key == "prewarn" and "pwAlpha") or (m.key == "timer" and part ~= "active" and "timerAlpha") or "alpha"
        local op = 1
        if allowed(ab, field) and not (field == "timerAlpha" and part and part ~= "timer" and part ~= "emph") then
            op = math.max(0.1, math.min(1, tonumber(get(ab, field)) or 1))
        end
        for _, o in ipairs({ c.text, c.number, c.icons[1], c.icons[2], c.ring, c.ringBg, c.bars[1], c.bars[2], c.list }) do o:SetAlpha(op) end
        if c.host then c.host:SetAlpha(op) end
        for _, side in ipairs(c.sides or {}) do side:SetAlpha(op) end
    end
    function strip.draw(c, ab, m, w)
        local vi = layer(ab)
        local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
        local name = RP:GetName(st.pack, ab.key)
        local icon = RP:IconFor(st.pack, ab.key, v and RP:CastsExample(v.casts) or nil) or ab.icon
        local k, isOn = st.pickLook(ab, m.f)
        local have = { [k] = true, timerbar = m.key == "timer" and k ~= "count" or nil }
        local label = LOOK_NAME[k] or k
        if m.f == "display" then
            local cast = st.modeOf(ab, k) == "cast"
            m = { key = "display", f = cast and "castStyle" or "style", text = cast and "castText" or "alertText" }
            label = (cast and "During cast" or "On cast") .. "  ·  " .. label
        end
        strip.title:SetText(label)
        c:SetAlpha((isOn and not RP:IsOff(st.pack, ab.key)) and 1 or 0.45)
        for _, side in ipairs(c.sides or {}) do side:Hide() end
        local countdown = m.key == "prewarn" and k == "countdown"
        c.number:SetShown(countdown)
        if k ~= "count" and not countdown then
            local rh = strip.real(c, ab, m, k, w)
            if rh then strip.fade(c, ab, m, k) return rh end
        end
        -- A pack can offer a format without an installed renderer.
        if c.host then c.host:Hide() end
        local displayName = m.text and get(ab, m.text)
        if type(displayName) ~= "string" or displayName == "" then displayName = name end
        local barC = RP:GetBarColor(st.pack, ab.key, k == "emph") or RP:GetTypeColor(st.pack, RP:GetKind(st.pack, ab.key))
        if type(barC) ~= "table" then barC = { 0.3, 0.55, 1 } end
        local y = 6
        local line = {}
        c.icons[1]:SetShown(have.icon and true or false)
        c.icons[2]:SetShown(have.largeicon and true or false)
        if have.icon then c.icons[1]:SetIcon(icon); line[#line + 1] = c.icons[1] end
        if have.largeicon then c.icons[2]:SetIcon(icon); line[#line + 1] = c.icons[2] end
        c.ring:SetShown(have.circle and true or false)
        local pw = m.key == "prewarn"
        c.ringBg:SetShown(have.circle and get(ab, pw and "pwRingBg" or "ringBg") and true or false)
        if have.circle then
            local rc = get(ab, pw and "pwRingColor" or "ringColor")
            if not (type(rc) == "table" and rc[1]) then rc = { 1, 0.92, 0 } end
            c.ring:SetSize(42, 42)
            c.ring:SetVertexColor(rc[1], rc[2], rc[3], 1)
            c.ringBg:SetSize(46, 46)
            c.ringBg:SetVertexColor(0, 0, 0, 0.55)
            line[#line + 1] = c.ring
        end
        if #line > 0 then
            local total = -10
            for _, o in ipairs(line) do total = total + o:GetWidth() + 10 end
            local x = (w - total) / 2
            for _, o in ipairs(line) do
                o:ClearAllPoints()
                o:SetPoint("LEFT", c, "TOPLEFT", x, -(y + 21))
                x = x + o:GetWidth() + 10
            end
            if have.circle then c.ringBg:ClearAllPoints(); c.ringBg:SetPoint("CENTER", c.ring, "CENTER") end
            y = y + 42 + 8
        end
        local showText = have.text or have.soon or have.count or countdown
        c.text:SetShown(showText and true or false)
        if showText then
            local txt = have.count and tostring(get(ab, "countdownFrom") or 5) or displayName
            local tc = get(ab, pw and "pwTextColor" or "textColor")
            if countdown and not (type(tc) == "table" and tc[1]) and RP.LookTextColor then
                tc = RP:LookTextColor(strip.anchorOf(m.f, k), k)
            end
            if not (type(tc) == "table" and tc[1]) then tc = { 1, 1, 1 } end
            local labelSize = countdown and math.max(12, math.floor(strip.H * 0.21)) or 20
            K.Type(c.text, labelSize, K.Style.shadow)
            c.text:SetTextColor(tc[1], tc[2], tc[3])
            c.text:SetWordWrap(true)
            c.text:SetWidth(w - 20)
            c.text:SetText(txt)
            local th = math.ceil(tonumber(c.text:GetStringHeight()) or labelSize)
            if countdown then
                local size = math.min(math.floor(strip.H * 0.55), math.max(16, strip.H - th - 10))
                K.Type(c.number, size, K.Style.shadow)
                c.number:SetTextColor(tc[1], tc[2], tc[3])
                c.number:SetText(tostring(math.min(3, math.ceil(tonumber(get(ab, "pwt")) or 3))))
                y = 4 + math.ceil(c.number:GetStringHeight())
            end
            c.text:ClearAllPoints()
            c.text:SetPoint("TOP", c, "TOP", 0, -y)
            y = y + th + (countdown and 5 or 8)
        end
        local function bar(k, show, h, time, barC)
            local b = c.bars[k]
            b:SetShown(show and true or false)
            if not show then return end
            local bw = math.min(300, w - 20)
            b.t:SetWidth(bw - 26 - 44)
            b.t:SetText(displayName)
            h = math.max(h, math.ceil(tonumber(b.t:GetStringHeight()) or 12) + 8)
            b:ClearAllPoints()
            b:SetPoint("TOP", c, "TOP", 0, -y)
            b:SetSize(bw, h)
            b.bg:SetVertexColor(barC[1] * 0.28, barC[2] * 0.28, barC[3] * 0.28, 0.9)
            b.fill:SetWidth(math.floor(bw * 0.62))
            b.fill:SetVertexColor(barC[1], barC[2], barC[3], 1)
            b.icon:SetSize(18, 18)
            b.icon:SetTexture(icon)
            b.t:ClearAllPoints()
            b.t:SetPoint("LEFT", 26, 0)
            b.time:SetText(time)
            y = y + h + 8
        end
        local castC = m.f == "castStyle" and get(ab, "castColor")
        if type(castC) ~= "table" or not castC[1] then castC = barC end
        bar(1, have.special, 26, "2.1", barC)
        bar(2, have.bar or have.barlarge or have.barsmall or have.timerbar, 22, have.timerbar and "0:24" or "2.1", castC)
        c.list:SetShown(have.list and true or false)
        if have.list then
            c.list:SetWidth(w - 20)
            c.list:SetText(displayName .. "   2.1")
            c.list:ClearAllPoints()
            c.list:SetPoint("TOPLEFT", 10, -y)
            y = y + math.ceil(tonumber(c.list:GetStringHeight()) or 12) + 8
        end
        strip.fade(c, ab, m, k)
        return y - 2
    end
    function strip:LoadLabel(ab)
        local names = {}
        local function add(field, items)
            local value = get(ab, field)
            if not value or value == "" then return end
            local list = "," .. value .. ","
            for _, item in ipairs(items) do
                if list:find("," .. item.key .. ",", 1, true) then names[#names + 1] = item.name end
            end
        end
        add("loadRole", LOAD_ITEMS.roles(RP.packs[st.pack]))
        add("loadClass", LOAD_ITEMS.classes)
        local specs = get(ab, "loadSpec")
        if specs and specs ~= "" then
            self.specNames = self.specNames or LOAD_ITEMS.specs("")
            add("loadSpec", self.specNames)
        end
        return #names > 0 and table.concat(names, "  ·  ") or "Everyone"
    end

    function strip:Place(ab)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -6)
        self:SetPoint("TOPRIGHT", tabBar, "BOTTOMRIGHT", 0, -6)
        local w = math.max(250, editor:GetWidth())
        local m = self.moments[st.tab]
        if ab.duration and RP:GetDurationMap(st.pack, ab.boss, ab.duration) then m = nil end
        if m and not st.pickLook(ab, m.f) then m = nil end
        local barH = CTRL_H + 12
        local room = editor:GetHeight() - head:GetHeight() - tabBar:GetHeight() - barH - 24
        if rulesBar:IsShown() then room = room - rulesBar:GetHeight() - 8 end
        if ruleRow:IsShown() then room = room - ruleRow:GetHeight() - 8 end
        local h = m and room > 160 and math.floor(math.max(56, math.min(92, room * 0.19))) or 0
        self.H = h
        self:SetHeight(barH + h)
        head:FitAction(view, 70, math.floor(w * 0.35))
        head:FitAction(preview, 86, math.floor(w * 0.4))
        self.title:SetPoint("RIGHT", self, "TOPRIGHT", -view:GetWidth() - preview:GetWidth() - 22, -barH / 2)
        if preview:GetParent() ~= self then preview:SetParent(self) end
        preview:ClearAllPoints()
        preview:SetPoint("TOPRIGHT", -6, -6)
        if view:GetParent() ~= self then view:SetParent(self) end
        view:ClearAllPoints()
        view:SetPoint("RIGHT", preview, "LEFT", -6, 0)
        preview:Show()
        view:Show()
        local c = self.cells[1]
        if m and h > 0 then
            c = c or self.cell(1)
            local need = self.draw(c, ab, m, w)
            local offset = math.max(0, math.floor((h - need) / 2))
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -barH - offset)
            c:SetSize(w, h - offset)
            c:Show()
        else
            if c then c:Hide() end
            self.title:SetText(st.tab == "load" and allowed(ab, "loadRole") and self:LoadLabel(ab) or RP:GetName(st.pack, ab.key))
        end
        self:Show()
    end

    function layAbility(ab, y, width, x0)
        x0 = x0 or 0
        st.laying = true
        local GAP, COLGAP = 10, 16
        abPlate.split = nil
        local colW = math.floor((width - COLGAP) / 2)
        local paired = colW >= 204
        local col, lineH = 0, 0
        local any, audio = false, false
        local function newLine()
            if col > 0 then y = y + lineH + GAP end
            col, lineH = 0, 0
        end
        strip.hideStyle()
        for _, r in ipairs(tabRows[st.tab] or {}) do
            local def = r.def
            if rowVisible(ab, def) then
                local half = def.half and paired
                if not half then newLine() end
                if not audio and (def.t == "sound3" or def.t == "sounds" or
                    (def.t == "head" and (def.text == "Sound" or def.needsCast))) then
                    newLine()
                    audio = true
                    if any then
                        abPlate.split = y + 2
                        y = y + 24
                    end
                elseif def.t == "head" and any then y = y + 4 end
                r:SetAlpha((def.look and strip.lookOff) and 0.48 or 1)
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", x0 + col * (colW + COLGAP), -y)
                r:SetWidth(half and colW or width)
                if def.t == "chips" then r.w:SetWidth(width) end
                r:Bind(ab)
                r:SetHeight(r.h)
                r:Show()
                any = true
                if half then
                    lineH = math.max(lineH, r.h)
                    col = col + 1
                    if col == 2 then newLine() end
                else
                    y = y + r.h + GAP
                    if def.t == "chips" then y = strip.layLookHead(ab, r, x0, y, width) end
                end
            end
        end
        newLine()
        st.laying = false
        if not any then
            local mapped = ab.duration and RP:GetDurationMap(st.pack, ab.boss, ab.duration)
            bossView.text:SetText(mapped and Addon.Tr("This timer is %s: it uses that ability's settings (Timer tab)."):format("|cFFffffff" .. RP:GetName(st.pack, mapped) .. "|r") or "Nothing to set here for this ability.")
            bossView:ClearAllPoints()
            bossView:SetPoint("TOPLEFT", x0, -y)
            bossView:SetSize(width, 40)
            bossView:Show()
            y = y + 40
        end
        return y
    end

    function layoutEditor()
        local width = body:GetWidth()
        if not width or width < 50 then width = 480 end
        local y = 4
        for _, list_ in pairs(tabRows) do for _, r in ipairs(list_) do r:Hide() end end
        for _, sec in ipairs(secs) do sec:Hide() end
        dbf:Hide(); bossView:Hide(); dsView:Hide()
        ovPlate:Hide()
        local sel = st.sel
        secN = 0
        abPlate:Hide()
        if abPlate.second then abPlate.second:Hide() end
        strip.hideStyle()
        if sel and sel.kind == "ability" then
            local ab = current()
            if ab then
                local top = y
                y = layAbility(ab, y + 12, width - 24, 12) + 4
                local split = abPlate.split
                abPlate:ClearAllPoints()
                abPlate:SetPoint("TOPLEFT", 0, -top)
                abPlate:SetSize(width, (split or y) - top)
                abPlate:Show()
                if split then
                    if not abPlate.second then
                        abPlate.second = CreateFrame("Frame", nil, body)
                        Surface(abPlate.second, "panel", 0.6, "borderDim", 1)
                        abPlate.second:SetFrameLevel(abPlate:GetFrameLevel())
                    end
                    abPlate.second:ClearAllPoints()
                    abPlate.second:SetPoint("TOPLEFT", 0, -(split + 10))
                    abPlate.second:SetSize(width, y - split - 10)
                    abPlate.second:Show()
                end
                y = y + 10
            end
        elseif sel and sel.kind == "dsounds" then
            if #RP:GetDebuffs(st.pack, sel.key) == 0 then
                bossView.text:SetText("No aura sounds for this boss.")
                bossView:ClearAllPoints()
                bossView:SetPoint("TOPLEFT", 0, -y)
                bossView:SetSize(width, 30)
                bossView:Show()
                y = y + 30
            else
                dsView:ClearAllPoints()
                dsView:SetPoint("TOPLEFT", 0, -y)
                local h = bindDebuffSounds(sel.key, width)
                dsView:Show()
                y = y + h
            end
        elseif sel and sel.kind == "debuff" then
            dbf:ClearAllPoints()
            dbf:SetPoint("TOPLEFT", 0, -y)
            dbf:SetWidth(width)
            dbf:Show()
            local nh = dbf.note:GetStringHeight() or 40
            dbf:SetHeight((dbf.noteTop or 84) + nh + 12)
            y = y + dbf:GetHeight()
        elseif sel and sel.kind == "boss" then
            y = layBoss(sel.key, y, width)
        elseif sel and sel.kind == "all" then
            if st.mode == "sounds" then
                dsView:ClearAllPoints()
                dsView:SetPoint("TOPLEFT", 0, -y)
                y = y + bindDebuffSounds("ALL", width)
                dsView:Show()
            else
                y = layBoss("ALL", y, width)
            end
        end
        body:SetHeight(math.max(10, y + 10))
    end

    local previewTimer, previewDone
    -- Each tab remembers its own cast rule. Looking at a rule on one tab must
    -- not change the indicators on the others, or mask their base settings.
    function st.tabState(ab, b)
        local pack, key = st.pack, ab.key
        local rules = b.def.rules and st.varTabs[b.def.key]
        local vi = rules and rules[key]
        if vi and not RP:GetVariants(pack, key)[vi] then vi = nil end
        local on = false
        if not RP:IsOff(pack, key) then
            for _, f in ipairs(b.sws) do
                if allowed(ab, f) and ((f ~= "cast" and f ~= "endAudio") or castTime(ab)) then
                    local value
                    if vi then value = RP:GetVariantValue(pack, key, vi, f)
                    else value = RP:Get(pack, key, f, true, true) end
                    if f == "sounds" then
                        -- A newly added empty cue has nothing to play yet.
                        if type(value) == "table" then
                            for _, cue in ipairs(value) do
                                local text = cue.text
                                if cue.mode == "file" then text = cue.file end
                                if type(text) == "string" and text:find("%S") and (cue.mode ~= "file" or text ~= "none") then
                                    on = true
                                    break
                                end
                            end
                        end
                    elseif value then on = true end
                    if on then break end
                end
            end
        end
        for _, f in ipairs(b.fields) do
            if vi then
                if RP:IsVariantSet(pack, key, vi, f) then return on, true end
            elseif RP:IsCustomized(pack, key, f) then return on, true end
        end
        return on, false
    end

    local function bindHeader()
        local sel, pack = st.sel, st.pack
        local p = RP.packs[pack]
        local showRules, showTabs = false, false
        body:SetAlpha((sel.kind == "ability" and RP:IsOff(pack, sel.key)) and 0.45 or 1)
        if sel.kind == "ability" then
            local ab = current()
            head.icon:SetIcon(ab.icon)
            head.name:SetText(RP:GetName(pack, ab.key))
            local tags = {}
            local kind = RP:GetKind(pack, ab.key)
            if not (ab.discovered and kind == "UNKNOWN") then tags[#tags + 1] = { text = TYPE_NAMES[kind] or kind, color = RP:GetTypeColor(pack, kind) } end
            if ab.mythic then tags[#tags + 1] = { text = "Mythic", color = ORANGE } end
            if castTime(ab) then tags[#tags + 1] = { text = Addon.Tr("Cast %.1fs"):format(castTime(ab)) } end
            if RP:IsCustomized(pack, ab.key) then tags[#tags + 1] = { text = "Changed", color = YELLOW } end
            head.sub:SetTags(tags)
            local off = RP:IsOff(pack, ab.key)
            head.master.sw:SetValue(not off)
            head.master.t:SetText(off and "Disabled" or "Enabled")
            head.master.t:SetColorName(off and "dim" or "white")
            head.master:SetWidth(math.ceil(math.max(K.TextWidth(Addon.Tr("Disabled"), 13), K.TextWidth(Addon.Tr("Enabled"), 13), head.master.t:GetStringWidth())) + 18 + (head.master.sw:GetWidth() or 34))
            if st.previewing and st.previewing ~= ab.key then previewDone() end
            preview.label:SetText(st.previewing and "Stop" or "Preview")
            preview:SetKind(st.previewing and "primary" or "ghost")
            view.label:SetText(RP:IsViewing() and "Hide" or "View")
            view:SetKind(RP:IsViewing() and "primary" or "ghost")
            local changed = RP:IsCustomized(pack, ab.key)
            head:FitAction(resetOne, 124, math.max(100, head:GetWidth() - head.master:GetWidth() - 6))
            resetOne:SetEnabled(changed)
            resetOne:SetAlpha(changed and 1 or 0.45)
            placeButtons({ head.master, resetOne })
            showRules, showTabs = true, true
        elseif sel.kind == "dsounds" then
            local boss = p.bosses[sel.key]
            head.icon:SetIcon(bossIcon(boss))
            head.name:SetText(boss.name or boss.key)
            local list = RP:GetDebuffs(pack, boss.key)
            local on = 0
            for _, d in ipairs(list) do if RP:Get(pack, d.key, "enabled") then on = on + 1 end end
            local changed = RP:CountCustomizedDebuffs(pack, boss.key)
            local tags = {}
            if #list == 0 then tags[1] = { text = "No aura sounds" } end
            if changed > 0 then tags[#tags + 1] = { text = changed .. " changed", color = YELLOW } end
            head.sub:SetTags(tags)
            paintDemo(boss)
            local btns = { demoBoss }
            if changed > 0 then btns[#btns + 1] = resetDs end
            btns[#btns + 1] = head.aura:Sync()
            placeButtons(btns)
        elseif sel.kind == "debuff" then
            local d = p.debuffs[sel.key]
            head.icon:SetIcon(d.icon)
            head.name:SetText(d.name)
            local tags = {}
            local b = p.bosses[d.boss]
            if b then tags[#tags + 1] = { text = b.name } end
            tags[#tags + 1] = { text = "Debuff on you" }
            tags[#tags + 1] = { text = "ID " .. d.spellID }
            if d.mythic then tags[#tags + 1] = { text = "Mythic", color = ORANGE } end
            if RP:IsCustomized(pack, d.key) then tags[#tags + 1] = { text = "Changed", color = YELLOW } end
            head.sub:SetTags(tags)
            preview:SetParent(head.btns)
            resetOne:SetEnabled(true)
            resetOne:SetAlpha(1)
            placeButtons(RP:IsCustomized(pack, d.key) and { preview, resetOne } or { preview })
        elseif sel.kind == "all" then
            head.icon:SetIcon(p.icon or QUESTION)
            head.name:SetText("All bosses")
            local nA, nD, on = 0, 0, 0
            for _, b in ipairs(RP:GetBosses(pack)) do
                nA = nA + #RP:GetAbilities(pack, b.key)
                for _, d in ipairs(RP:GetDebuffs(pack, b.key)) do
                    nD = nD + 1
                    if RP:Get(pack, d.key, "enabled") then on = on + 1 end
                end
            end
            local changed = RP:CountCustomized(pack) + RP:CountCustomizedDebuffs(pack)
            local sub = st.mode == "sounds" and {} or { { text = nA .. (nA == 1 and " ability" or " abilities") } }
            if changed > 0 then sub[#sub + 1] = { text = changed .. " changed", color = YELLOW } end
            if RP:TimelineOff() then sub[#sub + 1] = { text = "The game's boss timeline is switched off", color = YELLOW } end
            head.sub:SetTags(sub)
            placeButtons(st.mode == "sounds" and { head.aura:Sync() } or {})
        elseif sel.kind == "boss" then
            local boss = p.bosses[sel.key]
            head.icon:SetIcon(bossIcon(boss))
            head.name:SetText(boss.name or boss.key)
            local nA, nD = #RP:GetAbilities(pack, boss.key), #RP:GetDebuffs(pack, boss.key)
            local changed = RP:CountCustomized(pack, boss.key) + RP:CountCustomizedDebuffs(pack, boss.key)
            local sub = { { text = nA .. (nA == 1 and " ability" or " abilities") } }
            if nD > 0 then sub[#sub + 1] = { text = nD .. (nD == 1 and " aura sound" or " aura sounds") } end
            sub[#sub + 1] = changed > 0 and { text = changed .. " changed", color = YELLOW } or { text = "Pack defaults" }
            if RP:IsDemoRunning(pack, boss.key) then sub[#sub + 1] = { text = "Demo running", color = { 0.36, 1, 0.54 } } end
            local _, hasDemo = paintDemo(boss)
            if not RP:DemoAura() then sub[#sub + 1] = { text = "Raid Pack Anchors missing", color = YELLOW }
            elseif not hasDemo then sub[#sub + 1] = { text = "No demo timings" } end
            if RP:IsLegacyLooks(pack) then sub[#sub + 1] = { text = "Older pack: fewer looks", color = YELLOW } end
            if RP:TimelineOff() then sub[#sub + 1] = { text = "The game's boss timeline is switched off", color = YELLOW } end
            head.sub:SetTags(sub)
            local btns = { demoBoss }
            if changed > 0 then btns[#btns + 1] = resetBoss end
            if boss.dynamic then btns[#btns + 1] = forgetBoss end
            placeButtons(btns)
        end
        local ab = showRules and current()
        local ruled = false
        for _, t in ipairs(TABS) do if t.key == st.tab and t.rules then ruled = ab and true or false end end
        local top = rulesBar:Place(ruled and ab or nil)
        strip:Hide()
        scroll:ClearAllPoints()
        scroll:SetPoint("BOTTOMRIGHT", 0, 0)
        if sel.kind == "boss" then
            tabBar:SetParent(body)
            tabBar:SetWidth(math.max(200, (body:GetWidth() or 500) - 20))
            tabBar:SetHeight(35)
            tabBar:SetShown(showTabs and true or false)
            scroll:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -8)
        else
            tabBar:SetParent(editor)
            tabBar:ClearAllPoints()
            tabBar:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -9)
            tabBar:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -9)
            tabBar:SetHeight(showTabs and CTRL_H or 1)
            if not showTabs then scroll:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -8) end
        end
        for _, b in ipairs(tabBtns) do
            local show = showTabs and (not b.def.needsField or allowed(ab, b.def.needsField))
            if show and b.def.needsCast and not castTime(ab) then show = false end
            if show and b.def.needsAny then
                show = false
                for _, n in ipairs(b.def.needsAny) do if allowed(ab, n) then show = true end end
            end
            b:SetShown(show and true or false)
            if show then
                local on, changed = st.tabState(ab, b)
                b.dot:SetShown(on)
                b.dot:SetVertexColor(0.36, 0.9, 0.5, 1)
                b.mark:SetShown(changed)
                b.want = math.max(64, math.floor(b.t:GetStringWidth() + 38))
                b:Paint()
            end
        end
        if sel.kind ~= "boss" then tabBar:SetHeight(showTabs and placeTabs(tabBar:GetWidth()) or 1) end
        if showTabs then
            local okTab = false
            for _, b in ipairs(tabBtns) do if b:IsShown() and b.def.key == st.tab then okTab = true end end
            if not okTab then st.setTab("display"); for _, b in ipairs(tabBtns) do b:Paint() end end
            strip:Place(ab)
            scroll:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -4)
        end
    end

    addRule:SetScript("OnClick", function()
        local ab = current()
        if not ab then return end
        st.addingRule, st.addingTab = ab.key, st.tab
        ruleInput:SetValue("")
        refresh()
        ruleInput.box:SetFocus()
    end)
    local function commitRule(spec)
        local ab = current()
        if not ab then return end
        spec = RP:CleanCasts(spec)
        if not spec then
            if Addon.Print then Addon.Print("Rules use numbers: 3   or   1, 3   or   2-4   or   3+   (or Odd / Even).") end
            return
        end
        st.variant[ab.key] = RP:AddVariant(st.pack, ab.key, spec)
        st.addingRule = nil
        ruleInput:SetValue("")
        refresh()
    end
    ruleInput.box:SetScript("OnEnterPressed", function(self) commitRule(self:GetText()); self:ClearFocus() end)
    ruleAdd:SetScript("OnClick", function() commitRule(ruleInput.box:GetText()) end)
    ruleOdd:SetScript("OnClick", function() commitRule("odd") end)
    ruleEven:SetScript("OnClick", function() commitRule("even") end)
    removeRule:SetScript("OnClick", function()
        commitFocus()
        local ab, pack, tab = current(), st.pack, st.tab
        local vi = ab and layer(ab)
        local rule = vi and RP:GetVariants(pack, ab.key)[vi]
        if not rule then return end
        local scope = tab == "prewarn" and "Pre-Warning" or "Display"
        local label = st.timesLabel(rule.casts)
        W.AskBox("Reset cast rule", Addon.Tr("Reset %s for %s on %s?"):format(Addon.Tr(scope), label, RP:GetName(pack, ab.key)) .. "\n\n" ..
            Addon.Tr("This restores the All casts settings for this tab. Other tabs are unchanged."), "Reset cast rule", function()
            if st.pack ~= pack or current() ~= ab or st.tab ~= tab or layer(ab) ~= vi or RP:GetVariants(pack, ab.key)[vi] ~= rule then return end
            for _, field in ipairs(st.tabFields[tab]) do
                if rule.set[field] ~= nil then RP:SetVariantField(pack, ab.key, vi, field, nil) end
            end
            st.variant[ab.key] = nil
            if not RP:IsVariantSet(pack, ab.key, vi) then
                RP:RemoveVariant(pack, ab.key, vi)
                -- The remaining rules moved up one index, including selections on other tabs.
                for _, selected in pairs(st.varTabs) do
                    local index = selected[ab.key]
                    if index == vi then selected[ab.key] = nil
                    elseif index and index > vi then selected[ab.key] = index - 1 end
                end
            end
            refresh()
        end)
    end)
    function previewDone()
        if previewTimer then previewTimer:Cancel(); previewTimer = nil end
        st.previewing = nil
    end
    preview:SetScript("OnClick", function()
        local sel = st.sel
        if not sel then return end
        if st.previewing then
            RP:StopDemo(st.pack)
            previewDone()
            refresh()
            return
        end
        if sel.kind == "ability" then
            local ab = current()
            if not ab then return end
            local vi = st.variant[ab.key]
            local v = vi and RP:GetVariants(st.pack, ab.key)[vi]
            if RP:PreviewAbility(st.pack, sel.key, v and RP:CastsExample(v.casts) or nil) then
                local len = 4 + (get(ab, "prewarn") and (tonumber(get(ab, "pwt")) or 4) or 0) + (castTime(ab) or 0)
                st.previewing = sel.key
                previewTimer = C_Timer.NewTimer(len, function() previewTimer = nil; st.previewing = nil; refresh() end)
            end
        elseif sel.kind == "debuff" then
            local d = RP.packs[st.pack].debuffs[sel.key]
            if d and RP.PreviewDebuff then RP:PreviewDebuff(st.pack, d.spellID) end
        end
        refresh()
    end)
    resetOne:SetScript("OnClick", function()
        commitFocus()
        local pack, sel = st.pack, st.sel
        if not sel then return end
        if sel.kind == "debuff" then RP:ResetAbility(pack, sel.key); return end
        local ab = current()
        if not ab then return end
        W.AskBox("Reset ability", Addon.Tr("Restore the pack defaults for %s?"):format(RP:GetName(pack, ab.key)) .. "\n\n" ..
            Addon.Tr("This clears all changes to this ability, including every cast rule."), "Reset ability", function()
            if st.pack ~= pack or current() ~= ab then return end
            for _, selected in pairs(st.varTabs) do selected[ab.key] = nil end
            st.addingRule = nil
            RP:ResetAbility(pack, ab.key)
            refresh()
        end)
    end)
    demoBoss:SetScript("OnClick", function()
        local boss = selectedBoss()
        if boss then
            if RP:IsDemoRunning(st.pack, boss.key) then RP:StopDemo(st.pack) else RP:StartDemo(st.pack, boss.key) end
        end
        refresh()
    end)
    resetBoss:SetScript("OnClick", function()
        local boss = selectedBoss()
        if not boss then return end
        W.AskBox("Reset boss", Addon.Tr("Every ability and aura sound of %s goes back to the pack's defaults."):format(boss.name or boss.key), "Reset",
            function() RP:ResetBoss(st.pack, boss.key); RP:ResetBoss(st.pack, boss.key, true) end)
    end)
    forgetBoss:SetScript("OnClick", function()
        local boss = selectedBoss()
        if not boss then return end
        W.AskBox("Forget boss", Addon.Tr("Removes %s, its learned timers and your names for them. It comes back the next time you pull it."):format(boss.name or boss.key), "Forget",
            function() RP:ForgetBoss(st.pack, boss.key); st.sel = nil; refresh() end)
    end)

    local refreshing, lastSig, lastPick = false, nil, nil
    function refresh()
        if not page:IsVisible() or refreshing then return end
        refreshing = true
        local sel = st.sel
        local sig = tostring(st.pack) .. "|" .. (sel and (sel.kind .. ":" .. sel.key) or "") .. "|" .. st.tab
            .. "|" .. tostring(sel and st.variant[sel.key]) .. "|" .. tostring(sel and st.expanded[sel.key])
        if sig ~= lastSig then
            commitFocus()
            local pick = sel and sel.kind == "ability" and (tostring(st.pack) .. sel.key .. tostring(st.variant[sel.key]))
            if pick ~= lastPick and RP:IsViewing() then
                if pick then liveView() else RP:StopView() end
            end
            lastPick = pick
            lastSig = sig
        end
        local ok, err = pcall(page.Render)
        refreshing = false
        if not ok and Addon.Report then Addon.Report(err) end
    end
    function page.Render()
        local packs = RP:GetPacks()
        if not st.pack or not RP.packs[st.pack] then
            st.pack = packs[1] and packs[1].key
            for _, each in ipairs(packs) do
                if (each.name or each.key):lower():find("hyjal", 1, true) then st.pack = each.key break end
            end
        end
        if RP.IsTimerPreview and RP:IsTimerPreview() and not (st.sel and st.sel.kind == "pack") then
            C_Timer.After(0, function() RP:StopTimerPreview() end)
        end
        if st.rulePack ~= st.pack then
            st.rulePack = st.pack
            st.varTabs, st.lookMode = {}, {}
            st.setTab(st.tab)
            st.addingRule = nil
        end
        local has = st.pack ~= nil
        none:SetShown(not has)
        list:SetShown(has)
        modeSeg:SetShown(has)
        editor:SetShown(has)
        search:SetShown(has)
        layoutBtn:SetShown(has)
        modeSeg.rule:SetShown(has)
        if not has then
            packDD:Sync(nil, packs)
            relayout()
            return
        end
        local p = RP.packs[st.pack]
        if st.all and not (st.sel and st.sel.kind == "pack") then st.all = nil end
        packDD:Sync(p, packs)
        relayout()
        local inSettings = st.sel and st.sel.kind == "pack"
        settingsBtn:SetKind(inSettings and "primary" or "ghost")
        local sel = st.sel
        if sel then
            if (sel.kind == "ability" and not p.abilities[sel.key]) or (sel.kind == "debuff" and not p.debuffs[sel.key])
                or (sel.kind == "all" and #RP:GetBosses(st.pack) == 0)
                or (sel.kind == "boss" and not p.bosses[sel.key]) then
                sel = nil
            end
        end
        if sel and sel.kind == "debuff" then
            local d = p.debuffs[sel.key]
            sel = d and { kind = "dsounds", key = d.boss } or nil
        end
        if sel and sel.kind == "dsounds" and not p.bosses[sel.key] then sel = nil end
        if not sel then
            if RP:GetBosses(st.pack)[1] then sel = { kind = "all", key = "all" }
            else sel = { kind = "pack", key = "pack" } end
        end
        st.sel = sel
        -- the list switch follows what is open
        if sel.kind == "dsounds" then st.mode = "sounds" elseif sel.kind == "boss" or sel.kind == "ability" then st.mode = "abilities" end
        modeSeg:SetValue(sel.kind == "pack" and 3 or (st.mode == "sounds" and 2 or 1))
        refreshList()
        relayout()
        if sel.kind == "pack" then
            strip:Hide(); head:Hide(); rulesBar:Hide(); ruleRow:Hide(); tabBar:Hide(); scroll:Hide()
            packView:Show()
            refreshPackView()
            return
        end
        packView:Hide()
        head:Show(); tabBar:Show(); scroll:Show()
        bindHeader()
        if sel.kind == "debuff" then bindDebuff(p.debuffs[sel.key]) end
        layoutEditor()
        if st.lastPack ~= st.pack or st.lastKind ~= sel.kind or st.lastKey ~= sel.key or st.lastTab ~= st.tab then
            st.lastPack, st.lastKind, st.lastKey, st.lastTab = st.pack, sel.kind, sel.key, st.tab
            scroll:SetVerticalScroll(0)
        end
    end
    page.Refresh = refresh
    Addon.RaidPackPage = page

    function page.SetMode(mode)
        if mode ~= "debuffs" or not st.pack then return end
        st.mode = "sounds"
        for _, boss in ipairs(RP:GetBosses(st.pack)) do
            if RP:GetDebuffs(st.pack, boss.key)[1] then
                st.sel = { kind = "dsounds", key = boss.key }
                break
            end
        end
        refresh()
    end

    -- fits the toolbar, list and editor to the page; run on resize and every time the page opens,
    -- since the page can get its real size before this hook exists or while it is hidden
    function relayout(w)
        w = w or page:GetWidth()
        if not w or w <= 0 then return end
        local lw = w < 700 and 220 or LIST_W
        -- the pack name is never cut: the picker is as wide as its text, up to the room left
        local right = layoutBtn:GetWidth() + 18 + 16 + modeSeg:GetWidth() + 22
        local room = w - right
        local want = packDD.ideal or 260
        packDD:SetWidth(math.max(150, math.min(want, room)))
        list:SetWidth(lw)
        search:SetWidth(lw)
        local packMode = st.sel ~= nil and st.sel.kind == "pack"
        list:SetShown(st.pack ~= nil and not packMode)
        search:SetShown(st.pack ~= nil and not packMode)
        editor:ClearAllPoints()
        if packMode then
            editor:SetPoint("TOPLEFT", search, "TOPLEFT", 0, 0)
            editor:SetPoint("BOTTOMLEFT", list, "BOTTOMLEFT", 0, 0)
            editor:SetWidth(math.max(300, math.min(900, w - 8)))
        else
            editor:SetPoint("TOPLEFT", search, "TOPRIGHT", 12, 0)
            editor:SetPoint("BOTTOMLEFT", list, "BOTTOMRIGHT", 12, 0)
            editor:SetWidth(math.max(300, math.min(EDITOR_MAX, w - lw - 30)))
        end
    end
    page.relayout = function() relayout() end
    local resizeQueued
    page:HookScript("OnSizeChanged", function(_, w)
        relayout(w)
        if resizeQueued or not page:IsVisible() then return end
        resizeQueued = true
        C_Timer.After(0.05, function()
            resizeQueued = nil
            if page:IsVisible() and st.pack then refresh() end
        end)
    end)
    local refreshQueued
    local function queueRefresh()
        if refreshQueued then return end
        refreshQueued = true
        C_Timer.After(0, function()
            refreshQueued = nil
            if page:IsVisible() then relayout() refresh() end
        end)
    end
    RP:RegisterCallback(function() if page:IsVisible() then queueRefresh() end end)
    page:HookScript("OnHide", function()
        if viewTimer then viewTimer:Cancel(); viewTimer = nil end
        if RP.IsViewing and RP:IsViewing() then RP:StopView() end
        if RP.IsTimerPreview and RP:IsTimerPreview() then RP:StopTimerPreview() end
    end)
    page:HookScript("OnShow", function()
        local now = GetTime()
        if RP.ScanInstalledPacks and (not page.lastScan or now - page.lastScan > 5) then
            page.lastScan = now
            RP:ScanInstalledPacks()
        end
        relayout()
        repaint(); refresh()
        queueRefresh()
    end)
end

function Addon.RaidPackSlash(msg)
    local RP = FojjiCore.RaidPacks
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "packs" and rest:lower() == "check" then
        local saved = Addon.AuraSaved or ForeverAurasSaved
        if not (saved and saved.displays) then Addon.Print("Raid packs: no ForeverAuras saved data found.") return true end
        RP:ScanInstalledPacks()
        local r = RP.lastScan or {}
        Addon.Print(("Raid packs: %d auras, %d named \"Fojji - ...\", %d boss parts found, %d set to never load, %d failed to read, %d pack%s registered."):format(
            r.auras or 0, r.fojji or 0, r.found or 0, r.never or 0, r.failed or 0, #RP:GetPacks(), #RP:GetPacks() == 1 and "" or "s"))
        local listed, live = 0, 0
        for _, pk in ipairs(RP:GetPacks()) do for _ in pairs(RP.packs[pk.key].debuffs or {}) do listed = listed + 1 end end
        for _ in pairs(RP.auraSoundIDs or {}) do live = live + 1 end
        Addon.Print(("Aura sounds: %d listed, %d registered with the game right now."):format(listed, live))
        return true
    end
    if cmd == "packs" then FojjiCore:ToggleOptions("raidpacks") return true end
    if cmd == "sounds" then
        FojjiCore:ToggleOptions("raidpacks")
        if Addon.RaidPackPage and Addon.RaidPackPage.SetMode then Addon.RaidPackPage.SetMode("debuffs") end
        return true
    end
    if cmd ~= "demo" then return false end
    local packs = RP:GetPacks()
    if #packs == 0 then Addon.Print("No Fojji raid pack detected.") return true end
    local arg1, arg2 = rest:match("^(%S*)%s*(%S*)$")
    arg1 = (arg1 or ""):lower()
    if arg1 == "stop" then
        for _, p in ipairs(packs) do RP:StopDemo(p.key) end
        Addon.Print("Demo stopped.")
        return true
    end
    local length = tonumber(arg2) or tonumber(arg1)
    for _, p in ipairs(packs) do
        if arg1 == "" or arg1 == "all" or tonumber(arg1) then
            RP:StartDemo(p.key, "ALL", length)
            return true
        end
        for _, b in ipairs(RP:GetBosses(p.key)) do
            if b.key:lower():find(arg1, 1, true) or (b.name or ""):lower():find(arg1, 1, true) then
                RP:StartDemo(p.key, b.key, length)
                return true
            end
        end
    end
    Addon.Print("Unknown boss '" .. arg1 .. "'. Usage: /fc demo [boss|all] [seconds], /fc demo stop")
    return true
end
