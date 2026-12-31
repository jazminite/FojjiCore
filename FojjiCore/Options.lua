local _, Addon = ...
local AuraAPI = Addon.AuraAPI or Addon.NoAuras
local defaultTab
Addon.Hidden = {}
Addon.ForeverOnRetail = false
Addon.ForeverModules = (Addon.ForeverClient or Addon.ForeverOnRetail) and true or false
local ICON = "Interface\\AddOns\\FojjiCore\\textures\\FojjiIcons\\F_icon_lightblue"
local DEFAULT_FONT = "Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf"
local FONT = Addon.LocalFont(DEFAULT_FONT)

function Addon.ResolveUIFont(choice)
    if Addon.WideFont then return STANDARD_TEXT_FONT end
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    choice = choice or (FojjiCoreDB and FojjiCoreDB.uiFont) or "auto"
    if choice == "auto" and FojjiCoreDB and FojjiCoreDB.theme == "wow" then return STANDARD_TEXT_FONT end
    if LSM then
        if choice == "auto" then
            return DEFAULT_FONT
        end
        local path = LSM:Fetch("font", choice, true)
        if path then return path end
    end
    return DEFAULT_FONT
end

local DB_VERSION = 2

local LDB = LibStub("LibDataBroker-1.1")
local DBIcon = LibStub("LibDBIcon-1.0")
local SharedMedia = LibStub("LibSharedMedia-3.0")

local COLORS = {
    accent = {0.40,0.70,1.00},
    accent2 = {0.55,0.40,1.00},
    panel = {0.14,0.142,0.15},
    title = {0.90,0.94,1.00},
    frame = {0.018,0.021,0.026},
    header = {0.022,0.026,0.032},
    sidebar = {0.025,0.032,0.040},
    content = {0.035,0.040,0.048},
    field = {0.024,0.028,0.034},
    fieldHover = {0.044,0.052,0.064},
    button = {0.052,0.058,0.068},
    buttonHover = {0.075,0.088,0.105},
    border = {0.16,0.18,0.22},
    borderDim = {0.13,0.15,0.18},
    text = {0.88,0.89,0.91},
    dim = {0.50,0.53,0.57},
    tab = {0.61,0.64,0.68},
    tabHover = {0.88,0.90,0.92},
    scroll = {0.08,0.09,0.11},
    white = {1,1,1},
    warning = {1.00,0.25,0.25},
}

local LAYOUT = {
    width = 1200,
    height = 800,
    headerHeight = 60,
    sidebarWidth = 188,
    contentLeft = 34,
    contentPadding = 20,
    fieldWidth = 410,
    fieldHeight = Addon.UIKit.Style.height.field,
    sliderWidth = 380,
    sliderHeight = 60,
    checkboxWidth = 240,
    checkboxHeight = 22,
    menuWidth = 410,
    menuContentWidth = 386,
    menuRowHeight = 30,
    menuMaxRows = 7,
    buttonHeight = Addon.UIKit.Style.height.button,
}

local DEFAULTS = {
    theme = "sunset",
    windowWidth = 1180,
    windowHeight = 800,
    optionsScale = 1,
    pixelPerfect = true,
    ttsVolume = 75,
    ttsRate = 1.8,
    ttsVoiceID = 0,
    ttsVoiceType = "custom",
    ttsVoicePack = "Arabella",
    ttsRandomFavorites = false,
    ttsVoiceFavorites = {},
    ttsSoundChannel = "Master",
    disableTTS = false,
    fontName = "Expressway",
    fontTarget = "ALL",
    auraScale = 1,
    scaleTarget = "ALL",
    anchorSizeSync = true,
    anchorAutoFit = false,
    minimap = {
        hide = false,
    },
}

local TEST_PHRASES = {
    "Interrupt",
    "Move Out",
    "Fatal Attraction",
    "Fear Soon",
    "Fixate on You",
    "Phase 2",
    "Sapper Now",
    "Shear Soon",
    "Spread Out",
    "Whirlwind",
}

local SOUND_CHANNELS = {
    {value = "Master", text = "Master", cvar = "Sound_MasterVolume"},
    {value = "SFX", text = "Sound Effects", cvar = "Sound_SFXVolume"},
    {value = "Music", text = "Music", cvar = "Sound_MusicVolume"},
    {value = "Ambience", text = "Ambience", cvar = "Sound_AmbienceVolume"},
    {value = "Dialog", text = "Dialogue", cvar = "Sound_DialogVolume"},
}

local DB
local frame, loggedIn

local pages = {}
function defaultTab()
    local want = { Addon.CreateSpeedrunPage and "speedrun" or "", Addon.AuraAPI and "tts" or "", "raidlead", "dungeonjournal", "qol", "general" }
    for _, k in ipairs(want) do
        if k ~= "" and pages[k] and not (Addon.Hidden and Addon.Hidden[k]) then return k end
    end
    return "general"
end
local tabs = {}
local controls = {}

local themeTextures = setmetatable({}, { __mode = "k" })
local themeFonts = setmetatable({}, { __mode = "k" })
local themeGlows = setmetatable({}, { __mode = "k" })
local THEME_ORDER = { "wow", "ember", "fojji", "arcane", "jade", "frost", "fel", "gold", "rose", "sunset", "void",
    "midnight", "bloodmoon", "storm", "worldtree", "abyss", "neon", "holy", "slate" }
local THEMES = {
    ember = { load = { "ej:moltencore", "ej:firelands1" }, name = "Ember", tag = "Warm forge glow", bg = { glow = { "bottomleft", 1.3, 0.120 }, glow2 = { "topright", 1.0, 0.060 } }, rgb = {1.00,0.30,0.26}, rgb2 = {1.00,0.62,0.20} },
    fojji = { load = { "wide:camelot160/main/loadscreen_camelot_easternkingdom", "ej:default" }, name = "Fojji", tag = "Soft azure light", bg = { glow = { "topright", 1.3, 0.096 }, glow2 = { "bottomleft", 1.0, 0.060 } }, rgb = {0.40,0.70,1.00}, rgb2 = {0.55,0.40,1.00} },
    arcane = { load = { "wide:camelot160/main/loadscreen_camelot_dalaran", "ej:violethold", "ej:thenexus" }, name = "Arcane", tag = "Violet light and stars", bg = { glow = { "topright", 1.3, 0.108 }, glow2 = { "bottomleft", 1.0, 0.060 } }, rgb = {0.70,0.48,1.00}, rgb2 = {0.35,0.75,1.00} },
    jade = { load = { "ej:zulgurub", "ej:templeofthejadeserpent" }, name = "Jade", tag = "Cool green light", bg = { glow = { "bottomright", 1.3, 0.096 }, glow2 = { "topleft", 1.0, 0.048 } }, rgb = {0.20,0.88,0.66}, rgb2 = {0.75,0.95,0.40} },
    frost = { load = { "ej:icecrowncitadel", "ej:utgardepinnacle", "ej:naxxramas" }, name = "Frost", tag = "Cold light and frost", bg = { glow = { "topleft", 1.3, 0.096 }, glow2 = { "bottomright", 1.0, 0.060 } }, rgb = {0.36,0.86,1.00}, rgb2 = {0.82,0.95,1.00} },
    fel = { load = { "ej:blacktemple", "ej:hellfirecitadel" }, name = "Fel", tag = "Green fel glow", bg = { glow = { "bottomleft", 1.3, 0.108 }, glow2 = { "topright", 1.0, 0.048 } }, rgb = {0.58,0.96,0.22}, rgb2 = {0.20,0.90,0.35} },
    gold = { load = { "ej:sunwellplateau", "ej:magisters terrace", "ej:magistersterrace-midnight" }, name = "Sunwell", tag = "Golden light", bg = { glow = { "topright", 1.4, 0.108 }, glow2 = { "bottomleft", 0.9, 0.048 } }, rgb = {1.00,0.78,0.30}, rgb2 = {1.00,0.52,0.20} },
    rose = { load = { "wide:camelot160/main/loadscreen_camelot_zephrasisle", "ej:terraceoftheendlessspring" }, name = "Blossom", tag = "Soft pink petals", bg = { glow = { "topright", 1.3, 0.096 }, glow2 = { "bottomleft", 1.1, 0.060 } }, rgb = {1.00,0.44,0.66}, rgb2 = {1.00,0.76,0.86} },
    sunset = { load = { "classic:loadscreenkalimdor" }, name = "Sunset", tag = "A low sun at dusk", bg = { glow = { "bottomright", 1.4, 0.120 }, glow2 = { "topleft", 1.1, 0.060 } }, rgb = {1.00,0.56,0.22}, rgb2 = {0.92,0.30,0.62} },
    void = { load = { "ej:voidspire", "ej:nyalotha", "ej:scholomance" }, name = "Void", tag = "Shadow and stars", bg = { glow = { "topright", 1.3, 0.096 }, glow2 = { "bottomleft", 1.2, 0.072 } }, rgb = {0.52,0.46,1.00}, rgb2 = {0.85,0.30,1.00}, base = -0.02, tint = 0.02 },
    midnight = { load = { "ej:midnight", "ej:darkwell", "ej:voidspire", "ej:nerubarpalace", "ej:scholomance" }, name = "Midnight", tag = "Xal'atath and the Void", bg = { glow = { "topright", 1.2, 0.084 }, glow2 = { "bottomleft", 1.0, 0.036 } }, rgb = {0.55,0.66,1.00}, rgb2 = {0.92,0.94,1.00}, base = -0.015 },
    bloodmoon = { load = { "ej:blackwinglair", "ej:onxyiaslair" }, name = "Blood Moon", tag = "Deep red glow", bg = { glow = { "topright", 1.3, 0.120 }, glow2 = { "bottomleft", 1.0, 0.048 } }, rgb = {0.95,0.16,0.22}, rgb2 = {1.00,0.42,0.30}, tint = 0.02 },
    storm = { load = { "ej:theemeraldnightmare", "ej:hallsoflightning" }, name = "Stormrage", tag = "Electric blue light", bg = { glow = { "topleft", 1.4, 0.096 }, glow2 = { "bottomright", 1.0, 0.060 } }, rgb = {0.30,0.80,1.00}, rgb2 = {0.72,0.58,1.00} },
    worldtree = { load = { "ej:emeralddream", "ej:wellofeternity", "ej:wailingcaverns" }, name = "World Tree", tag = "Hyjal greens and gold", bg = { glow = { "topright", 1.3, 0.096 }, glow2 = { "bottomleft", 1.1, 0.060 } }, rgb = {0.46,0.90,0.42}, rgb2 = {1.00,0.84,0.40} },
    abyss = { load = { "ej:throneofthetides", "ej:deadmines" }, name = "Abyss", tag = "Deep, still water", bg = { glow = { "bottomleft", 1.4, 0.096 }, glow2 = { "topright", 1.0, 0.060 } }, rgb = {0.16,0.86,0.76}, rgb2 = {0.30,0.52,1.00}, base = -0.01, tint = 0.02 },
    neon = { load = { "wide:camelot160/main/loadscreen_camelot_oldironforge", "ej:gnomeregan" }, name = "Neon", tag = "Pink and cyan glow", bg = { glow = { "bottomright", 1.3, 0.108 }, glow2 = { "topleft", 1.1, 0.072 } }, rgb = {1.00,0.28,0.80}, rgb2 = {0.20,0.88,1.00}, base = -0.01 },
    holy = { load = { "ej:trialofthecrusader", "ej:scarletmonastery" }, name = "Holy Light", tag = "Warm light from above", bg = { glow = { "topleft", 1.5, 0.108 }, glow2 = { "bottomright", 0.9, 0.036 } }, rgb = {1.00,0.86,0.52}, rgb2 = {1.00,1.00,0.92}, base = 0.02 },
    slate = { name = "Slate", tag = "Clean and plain - no art", rgb = {0.78,0.82,0.88}, rgb2 = {0.60,0.66,0.74} },
    wow = { name = "WoW Classic", rgb = {1.00,0.82,0.00}, rgb2 = {1.00,0.82,0.00}, tint = 0, blizzard = true },
}

Addon.ThemeRGB = function(key) local t = key and THEMES[key] return t and t.rgb end
function Addon.BrandName()
    local t = THEMES[FojjiCoreDB and FojjiCoreDB.theme or ""] or THEMES.sunset
    local function hex(c) return ("%02x%02x%02x"):format(math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end
    local b = t and t.rgb or { 1.00, 0.56, 0.22 }
    return "|cffffffffFojji|r|cff" .. hex(b) .. "Core|r"
end
local THEME_TEX = "Interface\\AddOns\\FojjiCore\\textures\\Themes\\"
local function syncJournal()
    local DJ = Addon.DJ
    if DJ and DJ.SyncTheme and DJ.Kit and DJ.SyncTheme() then DJ.Kit.Repaint() end
end
local applyTheme
-- a modern theme's colours, written into P (the live COLORS table, or a preview's own)
local function themePalette(theme, COLORS)
    local r,g,b = unpack(theme.rgb)
    COLORS.accent = {r,g,b}
    COLORS.accent2 = theme.rgb2 or {r,g,b}
    COLORS.title = {0.90,0.94,1}
    local k0, base = theme.tint or 0.012, theme.base or 0
    local function tint(v, k)
        local shade = v + base
        k = k * (k0 / 0.012)
        return {shade+r*k, shade+0.007+g*k, shade+0.017+b*k}
    end
    COLORS.frame = tint(0.070,0.012)
    COLORS.header = tint(0.085,0.020)
    COLORS.sidebar = tint(0.059,0.008)
    COLORS.content = tint(0.092,0.009)
    COLORS.panel = tint(0.132,0.009)
    COLORS.field = tint(0.078,0.010)
    COLORS.fieldHover = tint(0.100,0.020)
    COLORS.border = tint(0.258,0.035)
    COLORS.borderDim = tint(0.192,0.020)
    COLORS.button = tint(0.154,0.018)
    COLORS.buttonHover = tint(0.205,0.070)
    COLORS.text = {0.90,0.91,0.93}
    COLORS.dim = {0.68,0.71,0.76}
    COLORS.tab = {0.80,0.82,0.85}
    COLORS.tabHover = {1,1,1}
    COLORS.scroll = tint(0.180,0.020)
end
function applyTheme(key)
    local theme = THEMES[key] or THEMES.sunset
    local r,g,b = unpack(theme.rgb)
    themePalette(theme, COLORS)
    if theme.blizzard then
        -- the game's own look: stone backdrops, dark see-through insets, gold headings, white text
        local function c(r, g, b, a) return { r, g, b, a = a } end
        -- solid surfaces: journal views stack on top of each other and need to hide what's under them
        -- warm stone tones (cold near-blacks read wrong next to the game's stone)
        COLORS.frame, COLORS.header, COLORS.sidebar = c(0.110,0.100,0.090), c(0.135,0.120,0.105), c(0.085,0.078,0.070)
        COLORS.content, COLORS.panel, COLORS.field = c(0.150,0.135,0.120), c(0.125,0.113,0.100), c(0,0,0,0.55)
        COLORS.fieldHover, COLORS.button, COLORS.buttonHover = c(0.20,0.18,0.15), c(0.170,0.150,0.125), c(0.250,0.215,0.170)
        COLORS.border, COLORS.borderDim, COLORS.scroll = {0.58,0.47,0.28}, {0.32,0.28,0.23}, {0.42,0.36,0.28}
        -- highlights are a soft white light (like the game's own), not a yellow wash
        COLORS.accent, COLORS.accent2 = {0.92,0.90,0.84}, {0.92,0.90,0.84}
        COLORS.title = {1.00,0.82,0.00}
        COLORS.text = {1.00,1.00,1.00}
        COLORS.dim = {0.66,0.66,0.66}
        COLORS.tab = {1.00,0.82,0.00}
        COLORS.tabHover = {1,1,1}
    end
    for texture, data in pairs(themeTextures) do
        local c = COLORS[data.name]
        texture:SetColorTexture(c[1],c[2],c[3],(data.alpha or 1)*(c.a or 1))
    end
    for texture in pairs(themeGlows) do
        texture:SetVertexColor(r, g, b)
    end
    for font, name in pairs(themeFonts) do
        local c = COLORS[name]
        font:SetTextColor(c[1],c[2],c[3])
    end
    if DB then DB.theme = THEMES[key] and key or "sunset" end
    if Addon.TintMinimapArc then Addon.TintMinimapArc() end
    if Addon.TintNodes then Addon.TintNodes() end
    if Addon.SpeedrunRefreshTheme then Addon.SpeedrunRefreshTheme() end
    if Addon.UIKit then Addon.UIKit.repaint() end
    syncJournal()
    if Addon.ApplyThemeFX then Addon.ApplyThemeFX(theme) end
end

local CORNER_TC = {
    topleft = { "TOPLEFT", 0.5, 1, 0.5, 1 }, topright = { "TOPRIGHT", 0, 0.5, 0.5, 1 },
    bottomleft = { "BOTTOMLEFT", 0.5, 1, 0, 0.5 }, bottomright = { "BOTTOMRIGHT", 0, 0.5, 0, 0.5 },
}
local function placeBackdrop(area, g1, g2, pat, theme, w, h, strength, yOff)
    strength = strength or 1
    yOff = yOff or 0
    local bg = theme.bg
    local function glow(t, spec, colorName)
        if not (bg and spec and CORNER_TC[spec[1]]) then t:Hide() return end
        local tc = CORNER_TC[spec[1]]
        local half = math.max(w, h) * (spec[2] or 1) / 2
        local fx, fy = math.min(1, w / half), math.min(1, h / half)
        t:SetTexture(THEME_TEX .. "glow-radial")
        t:SetBlendMode("ADD")
        local c = theme.glowRgb or (colorName == "accent2" and theme.rgb2) or theme.rgb
        t:SetVertexColor(c[1], c[2], c[3], (spec[3] or 0.12) * strength)
        t:ClearAllPoints()
        local bottom = tc[1]:find("BOTTOM")
        t:SetPoint(tc[1], area, tc[1], 0, bottom and yOff or 0)
        t:SetSize(half * fx, half * fy)
        local l, r, tp, b = tc[2], tc[3], tc[4], tc[5]
        if tc[1]:find("LEFT") then r = l + (r - l) * fx else l = r - (r - l) * fx end
        if bottom then tp = b - (b - tp) * fy else b = tp + (b - tp) * fy end
        t:SetTexCoord(l, r, tp, b)
        t:Show()
    end
    glow(g1, bg and bg.glow, "accent")
    glow(g2, bg and bg.glow2, "accent2")
    if bg and bg.pat then
        pat:SetTexture(THEME_TEX .. bg.pat[1], "REPEAT", "REPEAT")
        if pat.SetHorizTile then pat:SetHorizTile(true); pat:SetVertTile(true) end
        pat:SetTexCoord(0, w / 256, 0, h / 256)
        pat:SetBlendMode("ADD")
        local c = theme.rgb or COLORS.accent
        pat:SetVertexColor(c[1], c[2], c[3], bg.pat[2] * strength)
        pat:ClearAllPoints()
        pat:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 0)
        pat:SetSize(w, h)
        pat:Show()
    else
        pat:Hide()
    end
end

local ART_KINDS = {
    ej = { path = "Interface\\EncounterJournal\\UI-EJ-LoreBg-", region = { 0, 0.76171875, 0, 0.849609375 }, aspect = 390 / 435, top = 0, focus = 0.35, alpha = 0.075 },
    wide = { path = "Interface\\Glues\\LoadingScreens\\", region = { 0, 1, 0, 1 }, aspect = 2, top = 0, focus = 0.5, alpha = 0.06 },
    classic = { path = "Interface\\Glues\\LoadingScreens\\", region = { 0, 1, 0, 1 }, aspect = 4 / 3, top = 0.3, focus = 0.6, alpha = 0.06 },
}
local artCache = {}
local artProbe

local function artExists(path)
    if GetFileIDFromPath then return GetFileIDFromPath(path) ~= nil end
    artProbe = artProbe or UIParent:CreateTexture(nil, "BACKGROUND")
    local ok = artProbe:SetTexture(path)
    artProbe:SetTexture(nil)
    return ok and true or false
end

local function resolveArt(theme)
    if artCache[theme] ~= nil then return artCache[theme] end
    local found = false
    for _, entry in ipairs(theme.load or {}) do
        local kind, name = entry:match("^(%a+):(.+)$")
        local spec = ART_KINDS[kind or ""]
        if spec then
            local path = spec.path .. name:gsub("/", "\\")
            if artExists(path) then
                found = setmetatable({ path = path }, { __index = spec })
                break
            end
        end
    end
    artCache[theme] = found
    return found
end

local function artCoords(art, w, h)
    w, h = math.max(1, w), math.max(1, h)
    local fw, fh = 1, 1
    if w / h > art.aspect then fh = art.aspect * h / w else fw = (w / h) / art.aspect end
    local room = 1 - art.top
    if fh > room then
        fw, fh = fw * room / fh, room
    end
    local x0 = (1 - fw) / 2
    local y0 = art.top + (room - fh) * art.focus
    local r = art.region
    local ru, rv = r[2] - r[1], r[4] - r[3]
    return r[1] + x0 * ru, r[1] + (x0 + fw) * ru, r[3] + y0 * rv, r[3] + (y0 + fh) * rv
end

local function tintArt(tex, theme, alpha)
    local c = theme.artRgb or theme.rgb
    if tex.SetDesaturation then tex:SetDesaturation(0.7) else tex:SetDesaturated(true) end
    tex:SetVertexColor(0.45 + c[1] * 0.55, 0.45 + c[2] * 0.55, 0.45 + c[3] * 0.55, alpha)
end

local function placeLore(tex, area, theme, w, h, strength)
    local art = Addon.IsForever and resolveArt(theme)
    if not art then tex:Hide() return end
    tex:SetTexture(art.path)
    tex:ClearAllPoints()
    tex:SetAllPoints(area)
    tex:SetTexCoord(artCoords(art, w, h))
    tintArt(tex, theme, math.min(0.16, art.alpha * (strength or 1)))
    tex:Show()
end
Addon.PlaceThemeLore = placeLore
Addon.CurrentTheme = function() return (DB and THEMES[DB.theme]) or THEMES.sunset end

local function buildThemeFX(panel, sidebar)
    local fx = { art = {} }
    for i = 1, 3 do
        fx.art[i] = panel:CreateTexture(nil, "BACKGROUND", nil, 4 + i)
        fx.art[i]:Hide()
    end
    fx.lore = panel:CreateTexture(nil, "BACKGROUND", nil, 2)
    fx.lore:Hide()
    fx.sideLore = sidebar:CreateTexture(nil, "BACKGROUND", nil, 1)
    fx.sideLore:SetAllPoints()
    fx.sideLore:Hide()
    local GRAD = "Interface\\AddOns\\FojjiCore\\textures\\UI\\grad-v"
    fx.shade = panel:CreateTexture(nil, "BACKGROUND", nil, 3)
    fx.shade:SetTexture(GRAD)
    fx.shade:SetPoint("BOTTOMLEFT"); fx.shade:SetPoint("BOTTOMRIGHT")
    fx.shade:SetTexCoord(0, 1, 1, 0)
    fx.fadeLeft = panel:CreateTexture(nil, "BACKGROUND", nil, 3)
    fx.fadeLeft:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\grad-h")
    fx.fadeLeft:SetPoint("TOPLEFT"); fx.fadeLeft:SetPoint("BOTTOMLEFT")
    fx.fadeLeft:Hide()
    fx.sideShade = sidebar:CreateTexture(nil, "BACKGROUND", nil, 2)
    fx.sideShade:SetTexture(GRAD)
    fx.sideShade:SetPoint("BOTTOMLEFT"); fx.sideShade:SetPoint("BOTTOMRIGHT")
    fx.sideShade:SetTexCoord(0, 1, 1, 0)
    fx.sideGlow = sidebar:CreateTexture(nil, "BACKGROUND", nil, 3)
    fx.sideGlow:SetTexture(GRAD)
    fx.sideGlow:SetPoint("BOTTOMLEFT"); fx.sideGlow:SetPoint("BOTTOMRIGHT"); fx.sideGlow:SetHeight(220)
    fx.sideGlow:SetTexCoord(0, 1, 1, 0)

    local function lore(theme)
        local art = Addon.IsForever and resolveArt(theme)
        if not art then
            fx.lore:Hide(); fx.sideLore:Hide(); fx.shade:Hide(); fx.sideShade:Hide(); fx.fadeLeft:Hide()
            return
        end
        local sw, pw = sidebar:GetWidth() or 188, panel:GetWidth() or 700
        local h = panel:GetHeight() or 560
        local total = sw + pw
        local l, r, t, b = artCoords(art, total, h)
        local split = l + (r - l) * sw / total
        fx.sideLore:SetTexture(art.path)
        fx.sideLore:SetTexCoord(l, split, t, b)
        tintArt(fx.sideLore, theme, art.alpha * 0.4)
        fx.sideLore:Show()
        fx.lore:SetTexture(art.path)
        fx.lore:ClearAllPoints()
        fx.lore:SetAllPoints(panel)
        fx.lore:SetTexCoord(split, r, t, b)
        tintArt(fx.lore, theme, art.alpha)
        fx.lore:Show()
        local cc, sc = COLORS.content, COLORS.sidebar
        fx.shade:SetHeight(h * 0.75)
        fx.shade:SetVertexColor(cc[1], cc[2], cc[3], 0.95)
        fx.shade:Show()
        fx.fadeLeft:SetWidth(pw * 0.55)
        fx.fadeLeft:SetVertexColor(cc[1], cc[2], cc[3], 0.9)
        fx.fadeLeft:Show()
        fx.sideShade:SetHeight(h * 0.7)
        fx.sideShade:SetVertexColor(sc[1], sc[2], sc[3], 0.95)
        fx.sideShade:Show()
    end

    function fx:Apply(theme)
        self.theme = theme
        local showArt = DB and DB.themeArt == true
        if showArt and theme.bg then
            local w, h = panel:GetWidth() or 700, panel:GetHeight() or 560
            placeBackdrop(panel, self.art[1], self.art[2], self.art[3], theme, w, h - 48, 0.6, 48)
            lore(theme)
        else
            for _, t in ipairs(self.art) do t:Hide() end
            self.lore:Hide(); self.sideLore:Hide(); self.shade:Hide(); self.sideShade:Hide(); self.fadeLeft:Hide()
        end
        local c2 = theme.glowRgb or theme.rgb2 or theme.rgb
        self.sideGlow:SetVertexColor(c2[1], c2[2], c2[3], showArt and theme.bg and 0.05 or 0)
        if self.onTheme then self.onTheme(theme) end
        if Addon.OnThemeMark then Addon.OnThemeMark() end
    end

    panel:HookScript("OnSizeChanged", function() if fx.theme then fx:Apply(fx.theme) end end)
    return fx
end

function Addon.GetAccent()
    return COLORS.accent[1],COLORS.accent[2],COLORS.accent[3]
end

-- the 4th value is how see-through that surface is (only the WoW Classic theme uses it)
function Addon.GetColor(name)
    local c = COLORS[name] or COLORS.text
    return c[1],c[2],c[3],c.a
end

local function color(name,alpha)
    local c = COLORS[name]
    return c[1],c[2],c[3],(alpha or 1)*(c.a or 1)
end

local function createTexture(parent,layer,colorName,alpha)
    local texture = parent:CreateTexture(nil,layer)
    texture:SetColorTexture(color(colorName,alpha))
    themeTextures[texture] = { name = colorName, alpha = alpha }
    return texture
end

local function createArtwork(parent, asset, layer, tinted)
    local texture = parent:CreateTexture(nil, layer or "BACKGROUND", nil, 1)
    local kit = Addon.UIKit
    if kit and kit.Crispen and kit.IsCrisp(asset) then kit.Crispen(texture) end
    texture:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\"..asset)
    if tinted then
        texture:SetVertexColor(color("accent"))
        themeGlows[texture] = true
    end
    return texture
end

local function createText(parent,text,size,colorName)
    local font = Addon.Localize(parent:CreateFontString(nil,"OVERLAY"))
    Addon.UIKit.Type(font, math.max(11, math.floor((size or 12) + 0.5)), Addon.UIKit.Style.shadow)
    font:SetText(text or "")
    font:SetTextColor(color(colorName or "text"))
    themeFonts[font] = colorName or "text"
    return font
end

local function createBorder(parent,colorName,alpha,inset)
    inset = inset or 0
    colorName = colorName or "border"

    local border = {}

    border.top = createTexture(parent,"BORDER",colorName,alpha)
    border.top:SetPoint("TOPLEFT",inset,-inset)
    border.top:SetPoint("TOPRIGHT",-inset,-inset)
    border.bottom = createTexture(parent,"BORDER",colorName,alpha)
    border.bottom:SetPoint("BOTTOMLEFT",inset,inset)
    border.bottom:SetPoint("BOTTOMRIGHT",-inset,inset)
    border.left = createTexture(parent,"BORDER",colorName,alpha)
    border.right = createTexture(parent,"BORDER",colorName,alpha)
    Addon.UIKit.Edges(border.top, border.bottom, border.left, border.right)

    return border
end

local function setBorderColor(border,colorName,alpha)
    for _,texture in pairs(border) do
        texture:SetColorTexture(color(colorName,alpha))
    end
end

local function applyDefaults(target,defaults)
    for key,value in pairs(defaults) do
        if type(value) == "table" then
            target[key] = target[key] or {}
            applyDefaults(target[key],value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

local function migrateDB()
    if not DB.dbVersion or DB.dbVersion < DB_VERSION then
        local hide = DB.minimap and DB.minimap.hide or false

        DB.minimap = {
            hide = hide,
        }

        DB.dbVersion = DB_VERSION
    end
end

local function hideDropdown()
    Addon.OptionsMenu.Close()
end

local function createButton(parent,text,width)
    return Addon.UIKit.Button(parent, text, width, LAYOUT.buttonHeight)
end

local function createCheckbox(parent,text,onChanged)
    local button = CreateFrame("Button",nil,parent)
    button:SetSize(LAYOUT.checkboxWidth,LAYOUT.checkboxHeight)

    local box = CreateFrame("Frame",nil,button)
    box:SetSize(16,16)
    box:SetPoint("LEFT")

    local bg = createTexture(box,"BACKGROUND","field")
    bg:SetAllPoints()

    button.border = createBorder(box,"border")

    button.check = createTexture(box,"ARTWORK","accent")
    button.check:SetPoint("TOPLEFT",3,-3)
    button.check:SetPoint("BOTTOMRIGHT",-3,3)
    button.check:Hide()

    button.label = createText(button,text,12)
    button.label:SetPoint("LEFT",box,"RIGHT",9,0)

    button.checked = false
    local native = Addon.Native and Addon.Skin and Addon.Skin.Check(button, 22)
    if native then
        box:Hide()
        native:SetPoint("LEFT",-3,0)
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT",native,"RIGHT",4,1)
    end

    function button:SetChecked(value)
        self.checked = value and true or false
        self.check:SetShown(self.checked)
        if native then native:Set(self.checked, self:IsMouseOver()) end
    end

    function button:GetChecked()
        return self.checked
    end

    button:SetScript("OnClick",function(self)
        self:SetChecked(not self:GetChecked())

        if onChanged then
            onChanged(self:GetChecked())
        end
    end)

    button:SetScript("OnEnter",function(self)
        setBorderColor(self.border,"accent",0.85)
        self.label:SetTextColor(color("white"))
    end)

    button:SetScript("OnLeave",function(self)
        setBorderColor(self.border,"border")
        self.label:SetTextColor(color("text"))
    end)

    if Addon.Search then Addon.Search.Note(button,text) end
    return button
end

local function createScrollFrame(parent)
    local scroll = CreateFrame("ScrollFrame",nil,parent)
    scroll:EnableMouseWheel(true)
    local bar = CreateFrame("Slider",nil,scroll)
    bar:SetPoint("TOPLEFT",scroll,"TOPRIGHT",10,0)
    bar:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",10,0)
    bar:SetWidth(7)
    bar:SetOrientation("VERTICAL")
    bar:SetMinMaxValues(0,0)
    bar:SetValueStep(1)
    local track = createTexture(bar,"BACKGROUND","borderDim")
    track:SetAllPoints()
    local thumb = createTexture(bar,"ARTWORK","accent",0.65)
    thumb:SetSize(7,36)
    bar:SetThumbTexture(thumb)
    bar:SetScript("OnValueChanged",function(_,value) scroll:SetVerticalScroll(value) end)
    scroll:SetScript("OnScrollRangeChanged",function(_,_,range)
        bar:SetMinMaxValues(0,range)
        bar:SetShown(range > 0)
        if scroll:GetVerticalScroll() > range then scroll:SetVerticalScroll(range) end
    end)
    scroll:SetScript("OnVerticalScroll",function(_,value)
        if bar:GetValue() ~= value then bar:SetValue(value) end
    end)
    scroll:SetScript("OnMouseWheel",function(_,delta)
        scroll:SetVerticalScroll(math.max(0,math.min(scroll:GetVerticalScrollRange(),scroll:GetVerticalScroll()-delta*36)))
    end)
    return scroll
end

local function createDropdownButton(parent)
    local button = Addon.UIKit.Dropdown(parent, LAYOUT.fieldWidth)
    button:SetHeight(LAYOUT.fieldHeight)
    button.text = button.label
    return button
end

local function createDropdownMenu(button, entries)
    local items = {}
    for _, entry in ipairs(entries) do
        items[#items + 1] = {
            text = entry.text, tag = entry.tag, checked = entry.selected,
            onClick = entry.onClick, favorite = entry.favorite, onFavorite = entry.onFavorite,
        }
    end
    Addon.OptionsMenu.Open(button, items, {
        width = math.max(button.fcList and 0 or 220, button:GetWidth()), maxRows = LAYOUT.menuMaxRows, openUp = button.openUp,
    })
end

local function applyTTSSettings()
    if FojjiCore.ApplyTTSSettings then
        FojjiCore:ApplyTTSSettings()
    end
end

local function getFavoriteVoiceCount()
    local count = 0

    for _,name in ipairs(FojjiCore.voicePackOrder or {}) do
        if DB.ttsVoiceFavorites[name] then
            count = count+1
        end
    end

    return count
end

local function getSystemVoiceName(voiceID)
    for _,voice in ipairs(C_VoiceChat.GetTtsVoices() or {}) do
        if voice.voiceID == voiceID then
            return voice.name
        end
    end

    return "System Voice"
end

local function getSoundChannelName(channel)
    for _,data in ipairs(SOUND_CHANNELS) do
        if data.value == channel then
            return data.text
        end
    end

    return "Master"
end

local function updateVoiceText()
    if controls.refreshAudio then controls.refreshAudio() end
end

local function openVoiceMenu(button)
    local entries = {}

    for _,voice in ipairs(C_VoiceChat.GetTtsVoices() or {}) do
        entries[#entries+1] = {
            text = voice.name,
            selected = not DB.ttsRandomFavorites and DB.ttsVoiceType ~= "custom" and DB.ttsVoiceID == voice.voiceID,
            onClick = function()
                DB.ttsRandomFavorites = false
                DB.ttsVoiceType = "system"
                DB.ttsVoiceID = voice.voiceID
                DB.ttsVoicePack = nil
                applyTTSSettings()
                updateVoiceText()
            end,
        }
    end

    if next(FojjiCore.voicePacks or {}) then entries[#entries+1] = {
        text = "Random Favourites",
        selected = DB.ttsRandomFavorites,
        onClick = function()
            DB.ttsRandomFavorites = true
            DB.ttsVoiceType = "custom"
            applyTTSSettings()
            updateVoiceText()
        end,
    } end

    if FojjiCore.voicePacks and FojjiCore.voicePacks["Arabella"] then
        local name = "Arabella"

        entries[#entries+1] = {
            text = name,
            tag = "VOICE",
            favorite = DB.ttsVoiceFavorites[name],
            selected = not DB.ttsRandomFavorites and DB.ttsVoiceType == "custom" and DB.ttsVoicePack == name,
            onFavorite = function(value)
                DB.ttsVoiceFavorites[name] = value
                updateVoiceText()
            end,
            onClick = function()
                DB.ttsRandomFavorites = false
                DB.ttsVoiceType = "custom"
                DB.ttsVoicePack = name
                applyTTSSettings()
                updateVoiceText()
            end,
        }
    end

    for _,name in ipairs(FojjiCore.voicePackOrder or {}) do
        if name ~= "Arabella" then
            entries[#entries+1] = {
                text = name,
                tag = "VOICE",
                favorite = DB.ttsVoiceFavorites[name],
                selected = not DB.ttsRandomFavorites and DB.ttsVoiceType == "custom" and DB.ttsVoicePack == name,
                onFavorite = function(value)
                    DB.ttsVoiceFavorites[name] = value
                    updateVoiceText()
                end,
                onClick = function()
                    DB.ttsRandomFavorites = false
                    DB.ttsVoiceType = "custom"
                    DB.ttsVoicePack = name
                    applyTTSSettings()
                    updateVoiceText()
                end,
            }
        end
    end

    createDropdownMenu(button,entries)
end

local function openSoundChannelMenu(button)
    local entries = {}

    for _,channelData in ipairs(SOUND_CHANNELS) do
        local channel = channelData

        entries[#entries+1] = {
            text = channel.text,
            selected = (DB.ttsSoundChannel == "Sound Effects" and "SFX" or DB.ttsSoundChannel) == channel.value,
            onClick = function()
                DB.ttsSoundChannel = channel.value
                controls.soundChannel.text:SetText(channel.text)
                if controls.channelVolumeSync then controls.channelVolumeSync() end
            end,
        }
    end

    createDropdownMenu(button,entries)
end

local function getFonts()
    local fonts = {}

    for _,fontName in ipairs(SharedMedia:List("font") or {}) do
        fonts[#fonts+1] = fontName
    end

    table.sort(fonts,function(a,b)
        return a:lower() < b:lower()
    end)

    return fonts
end

local function getInstalledFontPatchGroups()
    local groups, seen = {}, {}

    for _,groupName in ipairs(FojjiCore.fontPatchGroups or {}) do
        local found = FojjiCore.FindAuraName and FojjiCore:FindAuraName(groupName) or (AuraAPI and AuraAPI.GetData and AuraAPI.GetData(groupName) and groupName)

        if found and not seen[found] then
            seen[found] = true
            groups[#groups+1] = found
        end
    end

    return groups
end

local function openFontMenu(button)
    local entries = {}

    for _,fontName in ipairs(getFonts()) do
        entries[#entries+1] = {
            text = fontName,
            selected = DB.fontName == fontName,
            onClick = function()
                DB.fontName = fontName
                controls.previewFont()
            end,
        }
    end

    createDropdownMenu(button,entries)
end

local function openFontTargetMenu(button)
    local entries = {
        {
            text = "All packs",
            selected = DB.fontTarget == "ALL",
            onClick = function()
                DB.fontTarget = "ALL"
                controls.previewFont()
            end,
        },
    }

    for _,groupName in ipairs(getInstalledFontPatchGroups()) do
        entries[#entries+1] = {
            text = groupName,
            selected = DB.fontTarget == groupName,
            onClick = function()
                DB.fontTarget = groupName
                controls.previewFont()
            end,
        }
    end

    createDropdownMenu(button,entries)
end

-- our own fade: Blizzard's shared fader would run addon frames inside its update and can spread taint
local function fadeIn(f, dur, to)
    if not f.fcFade then
        f.fcFade = f:CreateAnimationGroup()
        f.fcFade.a = f.fcFade:CreateAnimation("Alpha")
        if f.fcFade.SetToFinalAlpha then f.fcFade:SetToFinalAlpha(true) end
        f.fcFade:SetScript("OnFinished", function() f:SetAlpha(f.fcFadeTo or 1) end)
    end
    f.fcFadeTo = to
    f.fcFade:Stop()
    f.fcFade.a:SetFromAlpha(0)
    f.fcFade.a:SetToAlpha(to)
    f.fcFade.a:SetDuration(dur)
    f:SetAlpha(to)
    f:Show()
    f.fcFade:Play()
end
Addon.FadeIn = fadeIn
local function fadePage(page)
    fadeIn(page, 0.12, 1)
end

local SUBPAGE, pageSubs = {}, {}
-- height of the top strip: the logo on the left, the page name and window buttons on the right
local HEAD_H = 68
-- the WoW Classic look keeps its own spacing (its heading sits in the game's title bar)
local function headH() return Addon.Native and 56 or HEAD_H end
local PAGE_MIN = { dungeonjournal = { 1180, 780 }, codex = { 1100, 740 }, professions = { 1160, 760 }, exploration = { 1060, 720 }, guides = { 1060, 720 }, bis = { 1160, 760 },
    speedrun = { 980, 640 }, raidlead = { 980, 640 }, raidnote = { 1080, 700 }, raidpacks = { 1100, 700 } }
local MIN_W, MIN_H = 980, 640
local function pageFloor(name)
    local need = PAGE_MIN[name]
    if not need then return MIN_W, MIN_H end
    return math.max(MIN_W, need[1] + LAYOUT.contentLeft - LAYOUT.contentPadding), math.max(MIN_H, need[2])
end
local function readyPage(name, view)
    local K, sub = Addon.UIKit, pageSubs[name]
    K.Ready(pages[name])
    if sub then K.Ready(sub.views[view or sub.current]) end
end
local function selectTabRaw(name)
    hideDropdown()
    local subTab
    if SUBPAGE[name] and not pages[name] then name, subTab = SUBPAGE[name][1], SUBPAGE[name][2] end
    if Addon.Hidden[name] or (name == "assignments" and Addon.Hidden.raiddata) then name = defaultTab() end
    if DB and pages[name] then DB.lastTab = name end
    local page = pages[name]
    if page and page.popped then page.popped:Hide() end
    local T = Addon.Perf and Addon.Perf.tracing and Addon.Perf.Time or function(_, fn, ...) return fn(...) end
    if frame and page then
        local w, h = frame:GetWidth(), frame:GetHeight()
        local need = { pageFloor(name) }
        frame.minW, frame.minH = need[1], need[2]
        frame:SetResizeBounds(need[1], need[2], 1440, 1080)
        if w < need[1] or h < need[2] then
            if Addon.Perf and Addon.Perf.tracing then Addon.Print("  the window was grown to fit this page") end
            local left, top = frame:GetLeft(), frame:GetTop()
            w, h = math.max(w, need[1]), math.max(h, need[2])
            frame:SetSize(w, h)
            if left and top then
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            end
            if DB then DB.windowWidth, DB.windowHeight = w, h end
        end
        if frame.FitScreen then frame.FitScreen() end
    end
    if frame and frame.pageTitle and page then
        frame.pageTitle:SetText(page.titleText or "")
        if frame.displayPanel then frame.displayPanel:Hide() end
        if frame.FitHeader then frame.FitHeader() end
    end

    readyPage(name, subTab)
    local subs = subTab and pageSubs[name]
    local early = subs and page and not page:IsVisible()
    if early then subs:Select(subTab) end
    for pageName,page in pairs(pages) do
        if pageName == name then
            if not page:IsShown() then
                if Addon.Perf and Addon.Perf.tracing and Addon.Perf.Dissect then Addon.Perf.Dissect("  showing " .. pageName, page, fadePage, page) else fadePage(page) end
            end
        elseif not page.popped then
            if page:IsShown() then T("  hiding " .. pageName, page.Hide, page) end
        end
    end

    for tabName,button in pairs(tabs) do
        local active = tabName == name

        local entering = active and not button.indicator:IsShown()
        button.indicator:SetShown(active)
        button.jewel:SetShown(active)
        button.topLine:SetShown(active)
        button.baseLine:SetShown(active)
        button.topLine.inner:SetShown(active)
        button.baseLine.inner:SetShown(active)
        button.glow:SetShown(active)
        button.selected:SetShown(active)
        if active then
            button.glow:SetVertexColor(color("accent", 0.21))
            if entering then fadeIn(button.selected, 0.15, 0.23) end
        end
        button.label:SetColorName(active and "white" or "tab")
        if button.icon then button.icon:SetColorName(active and "accent" or "dim") end
    end
    if frame and frame.ShowDestination and page then frame.ShowDestination(name) end
    if subs and not early then T("  tab " .. subTab, subs.Select, subs, subTab) end
end
-- timed when /fc perf trace is on
local function selectTab(name)
    if Addon.Perf and Addon.Perf.tracing then Addon.Perf.Time("Opening " .. tostring(name), selectTabRaw, name) else selectTabRaw(name) end
end

local function updateMinimapVisibility()
    if DB.minimap.hide then
        DBIcon:Hide("FojjiCore")
    else
        DBIcon:Show("FojjiCore")
    end

    if controls.minimap then
        controls.minimap:SetChecked(not DB.minimap.hide)
    end
end

local minimapArc
local function tintMinimapArc()
    if not minimapArc then return end
    local th = THEMES[DB and DB.theme] or THEMES.sunset
    minimapArc:SetVertexColor(th.rgb[1],th.rgb[2],th.rgb[3])
end

Addon.TintMinimapArc = function() tintMinimapArc() end

local function quickEntries()
    local list = {}
    local function add(text, fn) list[#list + 1] = { text, fn } end
    if SlashCmdList.FOJJICOREDJ then add("Dungeon Journal", function() SlashCmdList.FOJJICOREDJ("") end) end
    if Addon.Games and Addon.Games.Slash then add("Games", function() Addon.Games.Slash("games", "") end) end
    if Addon.CreateGearPage then add("BiS Manager", function() FojjiCore:ToggleOptions("bis") end) end
    local T = Addon.DJ and Addon.DJ.SpellRanks and Addon.DJ.SpellRanks.Talents
    if T and T.Panel then add("Talent templates", function() T.Panel.Toggle() end) end
    if SlashCmdList.FOJJISPEEDRUN then add("Speedrun timer", function() SlashCmdList.FOJJISPEEDRUN("") end) end
    add("Settings", function() FojjiCore:ToggleOptions() end)
    return list
end
local function hideButton()
    DB.minimap.hide = true
    updateMinimapVisibility()
    if Addon.Print then Addon.Print("Minimap button hidden. Turn it back on in /fc settings.") end
end
function Addon.MinimapMenu(owner)
    if GameTooltip then GameTooltip:Hide() end
    if DBIcon.tooltip then DBIcon.tooltip:Hide() end
    local list = quickEntries()
    if MenuUtil and MenuUtil.CreateContextMenu then
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle(Addon.BrandName())
            for _, e in ipairs(list) do root:CreateButton(e[1], e[2]) end
            root:CreateDivider()
            root:CreateButton("|cff9a9ca3Hide minimap button|r", hideButton)
        end)
        return
    end
    if not (UIDropDownMenu_Initialize and ToggleDropDownMenu) then return end
    local dd = Addon.minimapDropdown
    if not dd then
        dd = CreateFrame("Frame", "FojjiCoreMinimapMenu", UIParent, "UIDropDownMenuTemplate")
        Addon.minimapDropdown = dd
    end
    UIDropDownMenu_Initialize(dd, function()
        local info = UIDropDownMenu_CreateInfo()
        info.text, info.isTitle, info.notCheckable = Addon.BrandName(), true, true
        UIDropDownMenu_AddButton(info)
        for _, e in ipairs(quickEntries()) do
            info = UIDropDownMenu_CreateInfo()
            info.text, info.notCheckable, info.func = e[1], true, e[2]
            UIDropDownMenu_AddButton(info)
        end
        info = UIDropDownMenu_CreateInfo()
        info.text, info.notCheckable, info.func = "|cff9a9ca3Hide minimap button|r", true, hideButton
        UIDropDownMenu_AddButton(info)
    end, "MENU")
    ToggleDropDownMenu(1, nil, dd, "cursor", 0, 0)
end

local function createMinimapButton()
    local launcher = LDB:NewDataObject("FojjiCore",{
        type = "launcher",
        text = "FojjiCore",
        icon = "Interface\\AddOns\\FojjiCore\\textures\\UI\\logo-small-base",
        iconCoords = {0,1,0,1},
        OnClick = function(_,button)
            if button == "LeftButton" then
                FojjiCore:ToggleOptions()
            elseif button == "RightButton" then
                -- right-click opens the Codex when it's on; Shift-right-click (or no Codex) the quick menu
                if Addon.Codex and Addon.Codex.Toggle and not IsShiftKeyDown() then
                    Addon.Codex.Toggle()
                else
                    Addon.MinimapMenu(_)
                end
            elseif button == "MiddleButton" and Addon.Games and Addon.Games.Slash then
                Addon.Games.Slash("games", "")
            end
        end,
        OnTooltipShow = function(tooltip)
            local dress = EllesmereUI and EllesmereUI._skinBlizzardTooltipFrame
            if type(dress) == "function" then
                pcall(dress, tooltip)
                if C_Timer then C_Timer.After(0, function() if tooltip:IsShown() then pcall(dress, tooltip) end end) end
            end
            tooltip:AddLine(Addon.BrandName())
            tooltip:AddLine(Addon.TrText((FojjiCore_Version or "Unknown"):gsub("%-forever%.",".")),0.60,0.62,0.66)
            local CDs = Addon.ProfCooldowns
            if CDs and CDs.Summary then
                local ok, ready, nextIn = pcall(CDs.Summary)
                if ok and (ready > 0 or nextIn) then
                    local right
                    if ready > 0 then right = ready .. " ready"
                    else
                        local d, h, m = math.floor(nextIn / 86400), math.floor(nextIn % 86400 / 3600), math.floor(nextIn % 3600 / 60)
                        right = "next in " .. (d > 0 and (d .. "d " .. h .. "h") or h > 0 and (h .. "h " .. m .. "m") or (math.max(1, m) .. "m"))
                    end
                    tooltip:AddDoubleLine(Addon.TrText("Profession cooldowns"), Addon.TrText(right), 0.65, 0.67, 0.71, ready > 0 and 0.4 or 1, ready > 0 and 0.87 or 0.82, ready > 0 and 0.47 or 0.3)
                end
            end
            tooltip:AddLine(" ")
            tooltip:AddLine(Addon.TrText("Left-click to open settings"),1,1,1)
            if Addon.Games and Addon.Games.Slash then tooltip:AddLine(Addon.TrText("Middle-click for games"),1,1,1) end
            if Addon.Codex and Addon.Codex.Toggle then
                tooltip:AddLine(Addon.TrText("Right-click for the Codex"),1,1,1)
                tooltip:AddLine(Addon.TrText("Shift-right-click for a quick menu"),1,1,1)
            else
                tooltip:AddLine(Addon.TrText("Right-click for a quick menu"),1,1,1)
            end
            local cmds = {}
            local function add(cmd, what) cmds[#cmds + 1] = { cmd, what } end
            if Addon.Games and Addon.Games.Slash then add("/fc games", "Games") end
            if Addon.CreateWorldRoutesPage then add("/fc explore", "Exploration") end
            if SlashCmdList.FOJJICOREDJ then add("/fc dj", "Dungeon Journal") end
            if Addon.DJ and Addon.DJ.SpellRanks and Addon.DJ.SpellRanks.Talents and Addon.DJ.SpellRanks.Talents.Panel then add("/fc talents", "Talent templates") end
            if Addon.CreateGearPage then add("/fc bis", "BiS Manager") end
            if Addon.CreateProfessionsPage or Addon.CreateAuctionPage or Addon.CreateRecipesPage then add("/fc prof", "Professions") end
            if Addon.OpenGuild then add("/fc guild", "Guild professions") end
            if #cmds > 0 then
                tooltip:AddLine(" ")
                for _, c in ipairs(cmds) do tooltip:AddDoubleLine(Addon.TrText(c[1]), Addon.TrText(c[2]), 1, 0.82, 0, 0.65, 0.67, 0.71) end
            end
            tooltip:AddLine(" ")
            tooltip:AddDoubleLine(Addon.TrText("/fc position reset"), Addon.TrText("Lost a window? Brings them all back"), 1, 0.82, 0, 0.65, 0.67, 0.71)
            tooltip:AddLine(" ")
            tooltip:AddLine(Addon.TrText("For more commands, see About in the settings."), 0.6, 0.62, 0.66)
        end,
    })

    DBIcon:Register("FojjiCore",launcher,DB.minimap)
    local button = DBIcon.GetMinimapButton and DBIcon:GetMinimapButton("FojjiCore")
    local icon = button and button.icon
    if icon and not minimapArc then
        minimapArc = button:CreateTexture(nil,"ARTWORK",nil,7)
        minimapArc:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\logo-small-arc")
        minimapArc:SetAllPoints(icon)
        minimapArc:SetTexCoord(icon:GetTexCoord())
        if type(icon.UpdateCoord) == "function" then
            hooksecurefunc(icon,"UpdateCoord",function(self) minimapArc:SetTexCoord(self:GetTexCoord()) end)
        end
        tintMinimapArc()
    end
    updateMinimapVisibility()
end

local function getAutoScale()
    local ui = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    if not ui or ui <= 0 then ui = 1 end
    return math.max(0.95, math.min(1.35, 0.57/ui))
end

-- With pixel-perfect on (the default), the window starts from the screen's own pixel size: one of
-- its units is one pixel (two on very tall screens), and the size setting scales from there. Text is
-- then drawn at whole pixel heights (see UIKit), which keeps it sharp at any size.
local function windowScale()
    if not DB.pixelPerfect then return (DB.optionsScale or 1)*getAutoScale() end
    local ui = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local _, ph = GetPhysicalScreenSize()
    if not (ui and ui > 0 and ph and ph > 0) then return (DB.optionsScale or 1)*getAutoScale() end
    local base = (ph >= 1800 and 2 or 1)*768/ph/ui
    return base*1.1*(DB.optionsScale or 1)
end
Addon.WindowScale = windowScale

-- rescaling keeps the window's top-left corner where it is on screen
-- Lines and text are only redone when the scale really changed (or the screen did): every text
-- and 1px line in the addon is touched, which is too much to do each time the window opens.
local function applyOptionsScale(force)
    if frame then
        -- compared with the scale we set last, not GetScale(), which can come back a hair different
        local left, top, old = frame:GetLeft(), frame:GetTop(), frame.fcScale or frame:GetScale()
        local new = windowScale()
        local changed = not frame.fcScale or math.abs(old - new) > 0.0001
        if changed then frame:SetScale(new) frame.fcScale = new end
        if changed and left and top and old and old > 0 then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left*old/new, top*old/new)
        end
        if changed or force then
            Addon.UIKit.RefreshScale()
            if Addon.OptionsMenu then Addon.OptionsMenu.Close() end
        end
        if frame.FitScreen and frame:IsShown() then frame.FitScreen() end
    end
end

-- Scale and opacity share one panel so the title has room even in a narrow window.
local function displayControls(panel, sidebar, body, divider)
    if Addon.Native then return end
    local K, mv = Addon.UIKit, frame.moveBtn
    local label = Addon.Tr("Display")
    local height, gap = 26, 5
    local btn = K.Button(frame, label, 82, height, nil, "qol-window")
    btn:SetFrameLevel(frame:GetFrameLevel()+30)
    local side = K.Button(frame, "", height, height, nil, "icon-layout")
    side:SetFrameLevel(btn:GetFrameLevel())
    side:SetPoint("RIGHT", btn, "LEFT", -gap, 0)
    side:HookScript("OnEnter", function()
        GameTooltip:SetOwner(side, "ANCHOR_BOTTOM")
        GameTooltip:SetText(Addon.Tr(sidebar:IsShown() and "Hide sidebar" or "Show sidebar"))
        GameTooltip:Show()
    end)
    side:HookScript("OnLeave", function() GameTooltip:Hide() end)
    side:SetScript("OnClick", function()
        hideDropdown()
        GameTooltip:Hide()
        local show = not sidebar:IsShown()
        sidebar:SetShown(show)
        divider:SetShown(show)
        panel:SetPoint("TOPLEFT", show and sidebar or body, show and "TOPRIGHT" or "TOPLEFT", 0, 0)
        side.fcOpen = not show
        side:Paint(false)
    end)
    local box = CreateFrame("Frame", nil, frame)
    box:Hide()
    box:SetSize(276, 120)
    box:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -8)
    box:SetFrameStrata("FULLSCREEN_DIALOG")
    box:SetFrameLevel(901)
    box:EnableMouse(true)
    box:SetClampedToScreen(true)
    K.Shade(box)
    K.Surface(box, "frame", 1, "border")
    local rule = K.solid(box:CreateTexture(nil, "ARTWORK"), "borderDim")
    rule:SetPoint("BOTTOMLEFT", 14, 44)
    rule:SetPoint("BOTTOMRIGHT", -14, 44)
    K.PixelLine(rule)
    for i, row in ipairs({frame.scaleRow, frame.opacityRow}) do
        row:ClearAllPoints()
        row:SetParent(box)
        row:SetFrameLevel(box:GetFrameLevel()+2)
        row:SetPoint("TOPLEFT", 14, -12 - (i-1)*30)
        row:SetPoint("TOPRIGHT", -14, -12 - (i-1)*30)
        row.slider:SetFrameLevel(row:GetFrameLevel()+1)
        row.slider:ClearAllPoints()
        row.slider:SetPoint("LEFT", row, "LEFT", 84, 0)
        row.slider:SetPoint("RIGHT", row.pct, "LEFT", -8, 0)
    end
    local reset = K.Button(box, "Reset", 100, 24, nil, "icon-reset")
    reset:SetPoint("BOTTOMLEFT", 14, 10)
    reset:SetScript("OnClick", function()
        frame.SetOptionsScale(1)
        frame.alphaSlider:SetValue(100)
        DB.winAlpha = 1
        if frame.fcFade then frame.fcFade:Stop() end
        frame:SetAlpha(1)
    end)
    local done = K.Button(box, "Done", 96, 24, "primary")
    done:SetPoint("BOTTOMRIGHT", -14, 10)
    done:SetScript("OnClick", function() box:Hide() end)
    btn:SetScript("OnClick", function()
        hideDropdown()
        box:SetShown(not box:IsShown())
    end)
    box:SetScript("OnEvent", function()
        if not box:IsMouseOver() and not btn:IsMouseOver() then box:Hide() end
    end)
    box:SetScript("OnShow", function()
        pcall(box.RegisterEvent, box, "GLOBAL_MOUSE_DOWN")
        btn.fcOpen = true
        btn:Paint(false)
    end)
    box:SetScript("OnHide", function()
        box:UnregisterAllEvents()
        btn.fcOpen = nil
        btn:Paint(false)
    end)
    frame:HookScript("OnHide", function() box:Hide() end)
    frame.displayPanel = box

    local function compactTip(self)
        if not self.small then return end
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(Addon.TrText(self.label:GetText()))
        GameTooltip:Show()
    end
    btn:HookScript("OnEnter", compactTip)
    btn:HookScript("OnLeave", function() if btn.small then GameTooltip:Hide() end end)
    mv:HookScript("OnEnter", compactTip)
    local function buttonWidth(b)
        return math.ceil(K.FullWidth(b.label)) + K.Style.icon.small + gap + 20
    end
    local function size(b, width, small)
        b.small = small
        b:SetSize(small and height or width, height)
        b.label:SetShown(not small)
        K.Pair(b, b.icon, b.label, gap)
        if small then
            b.icon:ClearAllPoints()
            b.icon:SetPoint("CENTER")
        end
    end
    function frame.FitHeader()
        local room = (panel:GetWidth() or 0) - (frame.pageTitle:GetStringWidth() or 0) - LAYOUT.contentLeft - 196
        local withMove = mv:IsShown()
        local full, moveW = buttonWidth(btn), buttonWidth(mv)
        local need = withMove and moveW + gap or 0
        size(btn, full, room < full + need)
        size(mv, moveW, room < height + need)
        btn:ClearAllPoints()
        btn:SetPoint("RIGHT", withMove and mv or frame.minBtn, "LEFT", withMove and -gap or -9, 0)
    end
    mv:HookScript("OnShow", frame.FitHeader)
    mv:HookScript("OnHide", frame.FitHeader)
    panel:HookScript("OnSizeChanged", frame.FitHeader)
    frame.FitHeader()
end

local function navigation(sidebar, scroll, body, footer, title, section, groups)
    local K = Addon.UIKit
    local favourites = type(DB.pageFavourites) == "table" and DB.pageFavourites or {}
    local folded = type(DB.closedSections) == "table" and DB.closedSections or {}
    local pinned = { name = "Favourites", rows = {} }
    table.insert(groups, 1, pinned)
    local current
    local function home(b)
        return favourites[b.key] and pinned or b.group
    end
    local function rule(parent, layer)
        local line = createTexture(parent, layer, "borderDim")
        K.PixelLine(line)
        return line
    end
    local track = CreateFrame("Frame", nil, sidebar)
    track:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", -1, -2)
    track:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", -1, 2)
    track:SetWidth(3)
    track:SetFrameLevel(sidebar:GetFrameLevel()+4)
    local thumb = createTexture(track, "ARTWORK", "dim", 0.44)
    K.PixelLine(thumb, true, 2)
    local function thumbPos()
        local view, total = scroll:GetHeight() or 0, body:GetHeight() or 0
        if view < 20 or total <= view then track:Hide() return end
        local size = math.max(14, (view-4)*view/total)
        local pos = math.min(1, (scroll:GetVerticalScroll() or 0)/(total-view))
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", 0, -math.floor((view-4-size)*pos+0.5))
        thumb:SetHeight(size)
        track:Show()
    end
    scroll:SetScript("OnVerticalScroll", thumbPos)
    local function reveal(b)
        local h = scroll:GetHeight() or 0
        if h < 1 then return end
        local top = scroll:GetVerticalScroll() or 0
        if b and b.offset and b:IsShown() then
            top = math.min(top, b.offset - (b.first and 32 or 4))
            top = math.max(top, b.offset+b:GetHeight()+4-h)
        end
        scroll:SetVerticalScroll(math.max(0, math.min(top, body:GetHeight()-h)))
        thumbPos()
    end
    local function layout()
        local y = 0
        for _, group in ipairs(groups) do
            local head, show = group.header, false
            local closed = folded[group.name]
            local first = true
            for _, b in ipairs(group.rows) do
                if home(b) == group then
                    if not show then
                        if y > 0 then y = y + 9 end
                        head:ClearAllPoints()
                        head:SetPoint("TOPLEFT", 10, -y)
                        head.arrow:SetTexture(K.TEX .. (closed and "icon-chevron-right" or "icon-chevron-down"))
                        y = y + head:GetHeight()
                        show = true
                    end
                    b:SetShown(not closed)
                    if not closed then
                        b.offset, b.first = y, first
                        b:ClearAllPoints()
                        b:SetPoint("TOPLEFT", 8, -y)
                        y = y + b:GetHeight()+1
                        first = false
                    end
                end
            end
            head:SetShown(show)
        end
        body:SetHeight(y+6)
        reveal()
    end
    for _, group in ipairs(groups) do
        if group ~= pinned then
            for _, b in ipairs(group.rows) do pinned.rows[#pinned.rows+1] = b end
        end
        local head = CreateFrame("Button", nil, body)
        group.header = head
        head:SetSize(LAYOUT.sidebarWidth-20, 29)
        local caption = K.T(head, 11, "accent", nil, true)
        caption:SetText(Addon.Tr(group.name):upper())
        caption:SetPoint("LEFT", 7, 0)
        local w = K.TextWidth(caption:GetText(), 11)
        if w > head:GetWidth()-30 then
            caption:SetWordWrap(true)
            caption:SetWidth(head:GetWidth()-30)
            head:SetHeight(math.max(29, math.ceil(caption:GetStringHeight())+12))
        elseif w < head:GetWidth()-52 then
            local dash = rule(head, "ARTWORK")
            dash:SetPoint("LEFT", caption, "RIGHT", 9, 0)
            dash:SetPoint("RIGHT", -23, 0)
        end
        head.arrow = K.Glyph(head, "icon-chevron-down", 12, "dim")
        head.arrow:SetPoint("RIGHT", -5, 0)
        head:SetScript("OnEnter", function() head.arrow:SetColorName("white") caption:SetColorName("white") end)
        head:SetScript("OnLeave", function() head.arrow:SetColorName("dim") caption:SetColorName("accent") end)
        head:SetScript("OnClick", function()
            folded[group.name] = not folded[group.name] or nil
            DB.closedSections = folded
            layout()
        end)
    end
    local star = CreateFrame("Button", nil, title:GetParent())
    star:SetSize(28, 28)
    star:SetPoint("LEFT", title, "RIGHT", 5, 0)
    star.icon = K.Glyph(star, "icon-star", 16, "dim")
    star.icon:SetPoint("CENTER")
    local function paintStar()
        local on = current and favourites[current.key]
        star.icon:SetTexture(K.TEX .. (on and "gui-star" or "icon-star"))
        star.icon:SetColorName(on and "accent" or "dim")
    end
    star:SetScript("OnEnter", function()
        if not current then return end
        star.icon:SetColorName("white")
        GameTooltip:SetOwner(star, "ANCHOR_BOTTOM")
        GameTooltip:SetText(Addon.Tr(favourites[current.key] and "Remove from favourites" or "Add to favourites"))
        GameTooltip:Show()
    end)
    star:SetScript("OnLeave", function() paintStar() GameTooltip:Hide() end)
    star:SetScript("OnClick", function()
        if not current then return end
        GameTooltip:Hide()
        favourites[current.key] = not favourites[current.key] or nil
        DB.pageFavourites = favourites
        folded[home(current).name] = nil
        layout()
        paintStar()
        reveal(current)
    end)

    -- Only page keys are kept. Moving back and forward never recreates a page.
    local history, at = {}, 0
    local function direction(step, icon)
        local b = CreateFrame("Button",nil,footer.travel)
        b.icon = K.Glyph(b, icon, 14, "dim")
        b.text = K.T(b, 12, "tab", "LEFT", true)
        b:SetHeight(28)
        if step < 0 then
            b.icon:SetPoint("LEFT", 2, 0)
            b.text:SetPoint("LEFT", 21, 0)
        else
            b.icon:SetPoint("RIGHT", -2, 0)
            b.text:SetPoint("RIGHT", -21, 0)
        end
        b:SetScript("OnEnter",function()
            b.icon:SetColorName("accent") b.text:SetColorName("white")
            if not b.text:IsShown() then
                GameTooltip:SetOwner(b,"ANCHOR_TOP")
                GameTooltip:SetText(Addon.TrText(b.text:GetText()))
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave",function()
            b.icon:SetColorName("dim") b.text:SetColorName("tab")
            GameTooltip:Hide()
        end)
        b:SetScript("OnClick",function()
            if not history[at+step] then return end
            at = at + step
            selectTab(history[at])
        end)
        return b
    end
    local back = direction(-1, "icon-chevron-left")
    local nextPage = direction(1, "icon-chevron-right")
    back:SetPoint("LEFT")
    local function travel()
        local both = history[at-1] and history[at+1]
        local space = (footer.travel:GetWidth() or 0)
        local each = both and (space-16)/2 or space
        local function set(b, key)
            local tab = key and tabs[key]
            if not tab or each < 24 then b:Hide() return end
            local text = tab.label:GetText() or ""
            local w = K.TextWidth(text, 12)+27
            b.text:SetText(text)
            b.text:SetShown(w <= each)
            b:SetWidth(w <= each and w or 24)
            b:Show()
        end
        set(back,history[at-1])
        set(nextPage,history[at+1])
        nextPage:ClearAllPoints()
        if both then nextPage:SetPoint("LEFT",back,"RIGHT",16,0) else nextPage:SetPoint("LEFT") end
    end
    footer.travel:SetScript("OnSizeChanged",travel)
    function frame.ShowDestination(name)
        current = tabs[name]
        star:SetShown(current ~= nil)
        section:SetText(current and Addon.Tr(current.group.name):upper() or "")
        if not current then return end
        if (at > 0 or frame:IsShown()) and history[at] ~= name then
            for i = #history, at+1, -1 do history[i] = nil end
            history[at+1] = name
            if #history > 20 then table.remove(history, 1) end
            at = #history
        end
        local group = home(current)
        if folded[group.name] then folded[group.name] = nil layout() end
        paintStar()
        travel()
        reveal(current)
    end
    frame:HookScript("OnShow", function()
        if current and at == 0 then
            at, history[1] = 1, current.key
            travel()
        end
    end)
    K.paint(function()
        if current then current.glow:SetVertexColor(color("accent",0.21)) end
    end)
    K.resnapHooks[#K.resnapHooks + 1] = function()
        for _, tab in pairs(tabs) do tab.fitLabel() end
        layout()
        reveal(current)
        travel()
        if frame.FitHeader then frame.FitHeader() end
    end
    scroll:HookScript("OnSizeChanged", function() reveal(current) end)
    scroll:HookScript("OnShow", function() reveal(current) end)
    layout()
end

local function prepareFont()
    FONT = Addon.ResolveUIFont()
    if Addon.UIKit and Addon.UIKit.SetFontPath then Addon.UIKit.SetFontPath(FONT) end
    Addon.UIFont = FONT
end

local function createOptions()
    frame = CreateFrame("Frame","FojjiCoreOptionsFrame",UIParent)
    frame.fcScale = windowScale()
    frame:SetScale(frame.fcScale)
    frame:RegisterEvent("UI_SCALE_CHANGED")
    frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
    frame:SetScript("OnEvent",function() applyOptionsScale(true) end)
    frame:SetSize(math.min(1440,math.max(MIN_W,DB.windowWidth)),math.min(1080,math.max(MIN_H,DB.windowHeight)))
    frame:SetResizable(true)
    frame.minW, frame.minH = MIN_W, MIN_H
    frame:SetResizeBounds(MIN_W,MIN_H,1440,1080)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetFrameLevel(100)
    frame:SetToplevel(true)
    -- tells the raid pack layout editor when this window opens or closes, so its labels go under it
    frame:HookScript("OnShow", function() if Addon.OnOptionsShown then Addon.OnOptionsShown(true) end end)
    frame:HookScript("OnHide", function() if Addon.OnOptionsShown then Addon.OnOptionsShown(false) end end)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",frame.StartMoving)
    frame:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        Addon.UIKit.SnapWindow(self)
        if self.SetUserPlaced then pcall(self.SetUserPlaced,self,false) end
    end)
    Addon.FreeWindow(frame)
    frame:Hide()
    local grip = CreateFrame("Button",nil,frame)
    grip:SetSize(22,22)
    grip:SetFrameLevel(frame:GetFrameLevel()+20)
    grip:SetPoint("BOTTOMRIGHT",-2,2)
    Addon.UIKit.Grip(grip)
    local stopSizing
    local function screenSize()
        local k,u = frame:GetEffectiveScale(),UIParent:GetEffectiveScale()
        return UIParent:GetWidth()*u/k,UIParent:GetHeight()*u/k
    end
    grip:SetScript("OnMouseDown",function(_,button)
        if button ~= "LeftButton" then return end
        local left,top = frame:GetLeft(),frame:GetTop()
        if not left then return end
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",left,top)
        local scale = frame:GetEffectiveScale()
        local startX,startY = GetCursorPosition()
        local startW,startH = frame:GetSize()
        grip:SetScript("OnUpdate",function()
            if not IsMouseButtonDown("LeftButton") then stopSizing() return end
            local x,y = GetCursorPosition()
            local sw,sh = screenSize()
            local w = math.max(frame.minW or MIN_W,math.min(1440,sw-left,startW+(x-startX)/scale))
            local h = math.max(frame.minH or MIN_H,math.min(1080,top,startH+(startY-y)/scale))
            frame:SetSize(math.floor(w+0.5),math.floor(h+0.5))
        end)
    end)
    local wantW, wantH, fittedW, fittedH
    function frame.FitScreen()
        local left,top = frame:GetLeft(),frame:GetTop()
        if not left then return end
        local sw,sh = screenSize()
        local roof = frame.nativeRoof or 0
        local old = frame:GetScale()
        local scale = math.min(windowScale(), sw * old / frame.minW, sh * old / (frame.minH + roof))
        local changed = math.abs(scale - old) > .0001
        if changed then
            frame:SetScale(scale)
            frame.fcScale = scale
            left, top = left * old / scale, top * old / scale
            sw, sh = screenSize()
            Addon.UIKit.RefreshScale()
        end
        local unit = Addon.UIKit.PixelUnit(frame)
        sw = math.floor(sw / unit + .0001) * unit
        sh = math.floor((sh - roof) / unit + .0001) * unit
        if not fittedW or math.abs(frame:GetWidth() - fittedW) > 1 then wantW = frame:GetWidth() end
        if not fittedH or math.abs(frame:GetHeight() - fittedH) > 1 then wantH = frame:GetHeight() end
        local w = math.min(Addon.UIKit.Round(math.max(frame.minW, wantW), unit), sw)
        local h = math.min(Addon.UIKit.Round(math.max(frame.minH, wantH), unit), sh)
        fittedW, fittedH = w, h
        local x = math.max(0, math.min(sw - w, Addon.UIKit.Round(left, unit)))
        local y = math.max(h, math.min(sh, Addon.UIKit.Round(top, unit)))
        if not changed and math.abs(w - frame:GetWidth()) + math.abs(h - frame:GetHeight()) + math.abs(x - left) + math.abs(y - top) < 0.0001 then return end
        frame:SetSize(w,h)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",x,y)
    end
    frame:HookScript("OnShow",frame.FitScreen)
    stopSizing = function()
        if not grip:GetScript("OnUpdate") then return end
        grip:SetScript("OnUpdate",nil)
        fittedW, fittedH = nil, nil
        frame.FitScreen()
        DB.windowWidth,DB.windowHeight = frame:GetWidth(),frame:GetHeight()
    end
    grip:SetScript("OnMouseUp",stopSizing)
    frame:SetScript("OnHide",function() stopSizing(); hideDropdown() end)
    local frameBG = createTexture(frame,"BACKGROUND","frame",0.99)
    frameBG:SetAllPoints()

    createBorder(frame,"border",0.85)
    Addon.EscapeCloses("FojjiCoreOptionsFrame")
    do
        local TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
        local SIZE, ALPHA = 14, 0.32
        local function piece(tex, l, r, t, b)
            local x = frame:CreateTexture(nil,"BACKGROUND",nil,-8)
            x:SetTexture(TEX..tex)
            x:SetVertexColor(0,0,0,ALPHA)
            x:SetTexCoord(l, r, t, b)
            return x
        end
        local e = piece("shadow-v", 0, 1, 0, 1)
        e:SetPoint("TOPLEFT", frame, "BOTTOMLEFT"); e:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT"); e:SetHeight(SIZE)
        e = piece("shadow-v", 0, 1, 1, 0)
        e:SetPoint("BOTTOMLEFT", frame, "TOPLEFT"); e:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT"); e:SetHeight(SIZE)
        e = piece("shadow-h", 0, 1, 0, 1)
        e:SetPoint("TOPLEFT", frame, "TOPRIGHT"); e:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT"); e:SetWidth(SIZE)
        e = piece("shadow-h", 1, 0, 0, 1)
        e:SetPoint("TOPRIGHT", frame, "TOPLEFT"); e:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT"); e:SetWidth(SIZE)
        local function corner(point, rel, l, r, t, b)
            local c = piece("shadow-corner", l, r, t, b)
            c:SetSize(SIZE, SIZE)
            c:SetPoint(point, frame, rel)
        end
        corner("BOTTOMRIGHT", "TOPLEFT", 0, 0.5, 0, 0.5)
        corner("BOTTOMLEFT", "TOPRIGHT", 0.5, 1, 0, 0.5)
        corner("TOPRIGHT", "BOTTOMLEFT", 0, 0.5, 0.5, 1)
        corner("TOPLEFT", "BOTTOMRIGHT", 0.5, 1, 0.5, 1)
    end

    local body = CreateFrame("Frame",nil,frame)
    body:SetPoint("TOPLEFT",1,-1)
    body:SetPoint("BOTTOMRIGHT",-1,1)

    local sidebar = CreateFrame("Frame",nil,body)
    sidebar:SetPoint("TOPLEFT")
    sidebar:SetPoint("BOTTOMLEFT")
    sidebar:SetWidth(LAYOUT.sidebarWidth)

    local header = CreateFrame("Frame",nil,sidebar)
    header:SetPoint("TOPLEFT")
    -- the logo's strip and the page heading end on the same line (HEAD_H down)
    header:SetSize(LAYOUT.sidebarWidth,HEAD_H)
    header:SetFrameLevel(sidebar:GetFrameLevel()+5)

    local headerBG = createArtwork(header,"header-metal","BACKGROUND")
    headerBG:SetAllPoints()
    headerBG:SetAlpha(0.55)

    local LOGO = "Interface\\AddOns\\FojjiCore\\textures\\FojjiIcons\\"
    local UITEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
    local halo = header:CreateTexture(nil,"BACKGROUND",nil,4)
    halo:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\Themes\\glow-radial")
    halo:SetBlendMode("ADD")
    halo:SetSize(84,84)
    local logo = header:CreateTexture(nil,"ARTWORK",nil,1)
    logo:SetSize(44,44)
    logo:SetPoint("LEFT",16,0)
    logo:SetTexture(LOGO.."F_logo_base_64")
    halo:SetPoint("CENTER",logo,"CENTER",0,0)
    local arc = header:CreateTexture(nil,"ARTWORK",nil,2)
    arc:SetAllPoints(logo)
    arc:SetTexture(LOGO.."F_logo_arc_64")
    local arcGlow = header:CreateTexture(nil,"ARTWORK",nil,0)
    arcGlow:SetPoint("TOPLEFT",logo,"TOPLEFT",-3,3)
    arcGlow:SetPoint("BOTTOMRIGHT",logo,"BOTTOMRIGHT",3,-3)
    arcGlow:SetTexture(LOGO.."F_logo_arc_64")
    arcGlow:SetBlendMode("ADD")
    -- the ring turns once each time the window opens
    do
        local spins = {}
        for _, tex in ipairs({ arc, arcGlow }) do
            local g = Addon.UIKit and Addon.UIKit.SpinOnce and Addon.UIKit.SpinOnce(tex)
            if g then spins[#spins + 1] = g end
        end
        frame:HookScript("OnShow", function() for _, g in ipairs(spins) do g:Stop() g:Play() end end)
    end

    local title = Addon.UIKit and Addon.UIKit.T(header,21,"white",nil,true) or createText(header,"",22)
    title:SetPoint("LEFT",logo,"RIGHT",11,8)

    local version = Addon.UIKit and Addon.UIKit.T(header,12,"dim",nil,true) or createText(header,"",10,"dim")
    version:SetPoint("LEFT",logo,"RIGHT",12,-11)

    local function paintBrand()
        title:SetText(Addon.BrandName())
        version:SetText("v"..(FojjiCore_Version or "Unknown"):gsub("%-forever%.","."))
    end

    local atmosphere = createArtwork(header,"header-light","BACKGROUND",true)
    atmosphere:SetAllPoints()
    atmosphere:SetAlpha(0.6)
    local sweep = header:CreateTexture(nil,"BACKGROUND",nil,3)
    sweep:SetTexture(UITEX.."grad-h")
    sweep:SetPoint("TOPLEFT"); sweep:SetPoint("BOTTOMLEFT"); sweep:SetWidth(LAYOUT.sidebarWidth)
    local crown = header:CreateTexture(nil,"BACKGROUND",nil,3)
    crown:SetTexture(UITEX.."grad-v")
    crown:SetPoint("TOPLEFT"); crown:SetPoint("TOPRIGHT"); crown:SetHeight(46)

    local function rule(parent, layer)
        local left = parent:CreateTexture(nil,layer or "ARTWORK")
        left:SetTexture("Interface\\Buttons\\WHITE8X8")
        local right = parent:CreateTexture(nil,layer or "ARTWORK")
        right:SetTexture("Interface\\Buttons\\WHITE8X8")
        local gem = parent:CreateTexture(nil,"OVERLAY")
        gem:SetTexture(UITEX.."ornament-diamond")
        gem:SetSize(14,14)
        Addon.UIKit.PixelLine(left); Addon.UIKit.PixelLine(right)
        left:SetPoint("RIGHT",gem,"CENTER",-6,0)
        right:SetPoint("LEFT",gem,"CENTER",6,0)
        return { left = left, right = right, gem = gem }
    end
    local function paintRule(r, c, a)
        a = a or 1
        if CreateColor and r.left.SetGradient then
            pcall(r.left.SetGradient, r.left, "HORIZONTAL", CreateColor(c[1],c[2],c[3],0), CreateColor(c[1],c[2],c[3],0.75*a))
            pcall(r.right.SetGradient, r.right, "HORIZONTAL", CreateColor(c[1],c[2],c[3],0.75*a), CreateColor(c[1],c[2],c[3],0))
        else
            r.left:SetVertexColor(c[1],c[2],c[3],0.5*a); r.right:SetVertexColor(c[1],c[2],c[3],0.5*a)
        end
        r.gem:SetVertexColor(c[1],c[2],c[3],a)
    end
    local headRule = rule(header)
    headRule.gem:SetPoint("CENTER",header,"BOTTOM",0,0)
    headRule.left:SetPoint("LEFT",header,"BOTTOMLEFT",10,0)
    headRule.right:SetPoint("RIGHT",header,"BOTTOMRIGHT",-10,0)
    frame.paintRule, frame.makeRule = paintRule, rule

    local corners = {}
    local chrome = CreateFrame("Frame",nil,frame)
    chrome:SetAllPoints()
    chrome:SetFrameLevel(frame:GetFrameLevel()+40)
    chrome:EnableMouse(false)
    local function bracket(point)
        local function arm(vertical, reverse)
            local t = chrome:CreateTexture(nil, "OVERLAY", nil, 6)
            t:SetTexture("Interface\\Buttons\\WHITE8X8")
            if vertical then t:SetHeight(26) else t:SetWidth(26) end
            Addon.UIKit.PixelLine(t, vertical, 2)
            t:SetPoint(point, frame, point)
            corners[#corners+1] = { tex = t, dir = vertical and "VERTICAL" or "HORIZONTAL", reverse = reverse }
        end
        arm(false, point:find("RIGHT") ~= nil)
        arm(true, point:find("TOP") ~= nil)
    end
    bracket("TOPLEFT"); bracket("TOPRIGHT"); bracket("BOTTOMLEFT"); bracket("BOTTOMRIGHT")

    local function themeChrome()
        if Addon.Native then
            for _, t in ipairs({ halo, sweep, crown }) do t:Hide() end
            chrome:Hide()
            if frame.nativeChrome then
                -- the window's portrait and title bar carry the logo and name
                for _, t in ipairs({ logo, arc, arcGlow, title, version, headerBG, atmosphere }) do t:Hide() end
                header:Hide()
            end
        end
        local a1, a2 = COLORS.accent, COLORS.accent2 or COLORS.accent
        paintBrand()
        arc:SetVertexColor(a1[1],a1[2],a1[3],1)
        arcGlow:SetVertexColor(a1[1],a1[2],a1[3],0.45)
        halo:SetVertexColor(a1[1],a1[2],a1[3],0.32)
        sweep:SetVertexColor(a1[1],a1[2],a1[3],0.16)
        crown:SetVertexColor(a2[1],a2[2],a2[3],0.10)
        paintRule(headRule, a1, 0.9)
        local solid = CreateColor and CreateColor(a1[1], a1[2], a1[3], 1)
        local clear = CreateColor and CreateColor(a1[1], a1[2], a1[3], 0)
        for _, c in ipairs(corners) do
            local t = c.tex
            if solid and t.SetGradient then
                t:SetGradient(c.dir, c.reverse and clear or solid, c.reverse and solid or clear)
            elseif t.SetGradientAlpha then
                t:SetGradientAlpha(c.dir, a1[1], a1[2], a1[3], c.reverse and 0 or 1,
                    a1[1], a1[2], a1[3], c.reverse and 1 or 0)
            else
                t:SetVertexColor(a1[1], a1[2], a1[3], 0.85)
            end
        end
        if frame.paintChrome then frame.paintChrome(a1, a2) end
    end
    if Addon.UIKit then Addon.UIKit.paint(themeChrome) else themeChrome() end
    frame.themeChrome = themeChrome

    local close = Addon.Native and CreateFrame("Button", nil, frame) or Addon.UIKit.WindowControl(frame, "close-cross")
    close:SetPoint("TOPRIGHT",-16,Addon.Native and -16 or -(HEAD_H-26)/2)
    close:SetFrameLevel(frame:GetFrameLevel()+30)
    if Addon.Native then
        close:SetSize(24,24)
        Addon.Skin.CloseButton(close)
        close:SetScript("OnEnter", nil)
        close:SetScript("OnLeave", nil)
        local ver = "v"..(FojjiCore_Version or ""):gsub("%-forever%.",".")
        if Addon.Skin.Window(frame, "FojjiCore  |cffa0a0a0"..ver.."|r", function() hideDropdown(); frame:Hide() end) then
            close:Hide()
            close:SetWidth(1)
        else
            Addon.Skin.Dialog(frame)
        end
    end
    close:SetScript("OnClick",function()
        hideDropdown()
        frame:Hide()
    end)

    do
        local minBtn = Addon.Native and CreateFrame("Button", nil, frame) or Addon.UIKit.WindowControl(frame, "icon-minus")
        minBtn:SetPoint("RIGHT",close,"LEFT",-2,0)
        minBtn:SetFrameLevel(frame:GetFrameLevel()+30)
        minBtn:HookScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_BOTTOM");GameTooltip:SetText(Addon.TrText("Minimize"));GameTooltip:Show()
        end)
        minBtn:HookScript("OnLeave",function() GameTooltip:Hide() end)
        if Addon.Native and Addon.Skin then
            minBtn:SetSize(24,24)
            Addon.Skin.MinimizeButton(minBtn)
            local cb = frame.nativeChrome and frame.nativeChrome.CloseButton
            if type(cb) == "table" then
                minBtn:ClearAllPoints()
                minBtn:SetParent(frame.nativeChrome)
                local cw, ch = cb:GetSize()
                minBtn:SetSize(cw and cw > 0 and cw or 24, ch and ch > 0 and ch or 24)
                minBtn:SetPoint("TOPRIGHT", cb, "TOPLEFT", 1, 0)
                minBtn:SetFrameLevel(cb:GetFrameLevel())
            end
        end
        frame.minBtn = minBtn

        local mini = CreateFrame("Button","FojjiCoreOptionsMini",UIParent)
        mini:SetSize(214,36)
        mini:SetFrameStrata("DIALOG")
        mini:SetFrameLevel(120)
        Addon.FreeWindow(mini)
        mini:SetMovable(true)
        mini:EnableMouse(true)
        mini:RegisterForDrag("LeftButton")
        mini:RegisterForClicks("LeftButtonUp")
        mini.bg = mini:CreateTexture(nil,"BACKGROUND")
        mini.bg:SetAllPoints();mini.bg:SetColorTexture(.035,.038,.045,.96)
        mini.border = createBorder(mini,"border",0.8)
        mini.accent = mini:CreateTexture(nil,"ARTWORK")
        mini.accent:SetPoint("TOPLEFT",1,-1);mini.accent:SetPoint("BOTTOMLEFT",1,1);mini.accent:SetWidth(2)
        mini.accent:SetColorTexture(color("accent"))
        mini.logo = mini:CreateTexture(nil,"ARTWORK")
        mini.logo:SetTexture(ICON);mini.logo:SetSize(22,22);mini.logo:SetPoint("LEFT",10,0)
        mini.title = createText(mini,"FojjiCore",13,"white")
        mini.title:SetPoint("LEFT",mini.logo,"RIGHT",8,0)
        mini.hint = createText(mini,"click to open",11,"dim")
        mini.hint:SetPoint("LEFT",mini.title,"RIGHT",8,-1)
        local x = Addon.UIKit.WindowControl(mini, "close-cross", 24)
        x:SetPoint("RIGHT", -5, 0)
        x:SetScript("OnClick",function() mini:Hide() end)
        mini:SetScript("OnEnter",function(self) setBorderColor(self.border,"accent",0.8) end)
        mini:SetScript("OnLeave",function(self) setBorderColor(self.border,"border",0.8) end)
        mini:SetScript("OnDragStart",function(self) self.moved = true;self:StartMoving() end)
        mini:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
        mini:Hide()
        frame.mini = mini

        local function screenTopRight(f)
            local right,top = f:GetRight(),f:GetTop()
            if not right or not top then return nil end
            local scale = f:GetEffectiveScale()
            return right*scale,top*scale
        end
        function frame.Minimize()
            hideDropdown()
            local x,y = screenTopRight(frame)
            mini:ClearAllPoints()
            if x then
                local s = mini:GetEffectiveScale()
                mini:SetPoint("TOPRIGHT",UIParent,"BOTTOMLEFT",x/s,y/s)
            else
                mini:SetPoint("CENTER")
            end
            frame:Hide()
            mini:Show()
        end
        function frame.Restore()
            if not mini:IsShown() then return end
            local x,y = screenTopRight(mini)
            mini:Hide()
            if x then
                local s = frame:GetEffectiveScale()
                frame:ClearAllPoints()
                frame:SetPoint("TOPRIGHT",UIParent,"BOTTOMLEFT",x/s,y/s)
            end
            frame:Show()
        end
        mini:SetScript("OnClick",function(self)
            if self.moved then self.moved = nil return end
            frame.Restore()
        end)
        minBtn:SetScript("OnClick",function() frame.Minimize() end)
        frame:HookScript("OnShow",function() mini:Hide() end)
    end

    do
        local mv
        if Addon.Native then
            mv = CreateFrame("Button", nil, frame)
            mv:SetSize(124,24)
            mv.icon = createArtwork(mv,"icon-unlock","ARTWORK")
            mv.icon:SetSize(16,16)
            mv.icon:SetPoint("LEFT",10,0)
            mv.label = Addon.Localize(mv:CreateFontString(nil,"OVERLAY"))
            Addon.UIKit.Type(mv.label, 12, Addon.UIKit.Style.shadow)
            mv.label:SetPoint("LEFT",mv.icon,"RIGHT",7,0)
            mv.label:SetText("Move elements")
            mv:SetScript("OnEnter",function(self) self.icon:SetVertexColor(1,1,1); self.label:SetTextColor(1,1,1) end)
            mv:SetScript("OnLeave",function(self) self.icon:SetVertexColor(.8,.82,.86); self.label:SetTextColor(.85,.87,.9) end)
            mv.icon:SetVertexColor(.8,.82,.86)
            mv.label:SetTextColor(.85,.87,.9)
        else
            mv = Addon.UIKit.Button(frame, "Move elements", 116, 26, nil, "icon-unlock")
        end
        if frame.nativeChrome then
            mv:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-18,-16)
        else
            mv:SetPoint("RIGHT",frame.minBtn,"LEFT",Addon.Native and -6 or -9,0)
        end
        mv:SetFrameLevel(frame:GetFrameLevel()+30)
        mv:SetScript("OnClick",function()
            if not (Addon.Movers and Addon.Movers.Any()) then return end
            hideDropdown()
            -- Move Elements fades this window out, and back in when it is locked
            Addon.Movers.Start()
        end)
        mv:SetScript("OnShow",function(self) self:SetShown(Addon.Movers and Addon.Movers.Any() or false) end)
        frame.moveBtn = mv
    end

    do
        local row = CreateFrame("Frame",nil,frame)
        row:SetSize(176,20)
        row:SetPoint("RIGHT",frame.moveBtn,"LEFT",-14,0)
        row:SetFrameLevel(frame:GetFrameLevel()+30)
        frame.scaleRow = row
        row:EnableMouse(true)
        local cap = createText(row,"Scale",11,"dim")
        cap:SetPoint("LEFT",0,0)
        row.cap = cap
        local pct = createText(row,"100%",11,"text")
        pct:SetPoint("RIGHT",0,0)
        pct:SetJustifyH("RIGHT")
        pct:SetWidth(36)
        local s = CreateFrame("Slider",nil,row)
        s:SetPoint("LEFT",cap,"RIGHT",10,0)
        s:SetPoint("RIGHT",pct,"LEFT",-8,0)
        row.slider, row.pct = s, pct
        s:SetHeight(16)
        s:SetOrientation("HORIZONTAL")
        s:SetMinMaxValues(70,160)
        s:SetValueStep(5)
        s:SetObeyStepOnDrag(true)
        s:EnableMouseWheel(true)
        local track = createTexture(s,"BACKGROUND","borderDim",0.9)
        track:SetPoint("LEFT"); track:SetPoint("RIGHT"); Addon.UIKit.PixelLine(track)
        local fill = createTexture(s,"ARTWORK","accent",0.7)
        fill:SetPoint("LEFT"); Addon.UIKit.PixelLine(fill)
        local thumb = s:CreateTexture(nil,"OVERLAY")
        if Addon.Native then
            thumb:SetColorTexture(1,1,1,0.85)
            thumb:SetSize(3,10)
        else
            thumb:SetTexture(Addon.UIKit.CONTROLS .. "thumb.tga")
            thumb:SetSize(12,12)
        end
        s:SetThumbTexture(thumb)
        local function show(v)
            pct:SetText(math.floor(v+0.5).."%")
            fill:SetWidth(math.max(1,(s:GetWidth() or 0)*(v-70)/90))
        end
        local function apply(v)
            v = math.floor(v/5+0.5)*5/100
            if math.abs((DB.optionsScale or 1)-v) < 0.001 then return end
            if frame.SetOptionsScale then frame.SetOptionsScale(v) else DB.optionsScale = v; applyOptionsScale() end
        end
        s:SetScript("OnValueChanged",function(_,v) show(v) end)
        s:SetScript("OnMouseUp",function(self) apply(self:GetValue() or 100) end)
        s:SetScript("OnMouseWheel",function(self,d)
            local v = math.max(70,math.min(160,(self:GetValue() or 100)+d*5))
            self:SetValue(v)
            apply(v)
        end)
        s:SetScript("OnSizeChanged",function() show(s:GetValue() or 100) end)
        s:SetValue((DB.optionsScale or 1)*100)
        show((DB.optionsScale or 1)*100)
        frame.scaleSlider = { SetValue = function(_,v) s:SetValue(v); show(v) end }
    end

    local sidebarBG = createTexture(sidebar,"BACKGROUND","sidebar")
    sidebarBG:SetAllPoints()

    local contentPanel = CreateFrame("Frame",nil,body)
    contentPanel:SetPoint("TOPLEFT",sidebar,"TOPRIGHT")
    contentPanel:SetPoint("BOTTOMRIGHT")

    close:SetParent(contentPanel)
    close:SetFrameLevel(contentPanel:GetFrameLevel()+30)
    local contentBG = createTexture(contentPanel,"BACKGROUND","content")
    contentBG:SetAllPoints()
    local grain = createArtwork(contentPanel,"panel-grain","BACKGROUND")
    grain:SetAllPoints()
    grain:SetAlpha(0.4)
    local contentMark = contentPanel:CreateTexture(nil,"BACKGROUND",nil,2)
    contentMark:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\logo-mid-base");contentMark:SetSize(170,170)
    contentMark:SetPoint("BOTTOMRIGHT",-56,70);contentMark:SetVertexColor(1,1,1,0.025)
    local contentRing = contentPanel:CreateTexture(nil,"BACKGROUND",nil,2)
    contentRing:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\logo-mid-arc")
    contentRing:SetAllPoints(contentMark)
    themeTextures[contentRing] = nil
    Addon.OnThemeMark = function()
        local show = DB.themeArt == true and not Addon.Native
        contentRing:SetShown(show)
        contentMark:SetShown(show)
        contentRing:SetVertexColor(color("accent", 0.035))
    end
    Addon.OnThemeMark()
    local topLight = contentPanel:CreateTexture(nil,"BACKGROUND",nil,3)
    topLight:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\grad-v")
    topLight:SetPoint("TOPLEFT");topLight:SetPoint("TOPRIGHT");topLight:SetHeight(120)
    topLight:SetVertexColor(1,1,1,0.035)
    local themeFX = buildThemeFX(contentPanel, sidebar)
    Addon.ApplyThemeFX = function(t) themeFX:Apply(t) end
    themeFX:Apply(THEMES[DB.theme] or THEMES.sunset)

    local pageTitle = Addon.UIKit and Addon.UIKit.T(contentPanel,Addon.UIKit.Style.type.page,"white",nil,true) or createText(contentPanel,"",20,"white")
    pageTitle:SetPoint("TOPLEFT",LAYOUT.contentLeft,Addon.Native and -22 or -29)
    local pageSub = Addon.UIKit.T(contentPanel, 11, "accent", nil, true)
    pageSub:SetPoint("TOPLEFT", LAYOUT.contentLeft, -13)
    if Addon.Native then pageSub:Hide() end
    frame.pageTitle, frame.pageSub = pageTitle, pageSub
    local titleRule = createTexture(contentPanel,"ARTWORK","borderDim")
    titleRule:SetPoint("TOPLEFT",LAYOUT.contentLeft,-headH())
    titleRule:SetPoint("TOPRIGHT",-LAYOUT.contentPadding,-headH())
    Addon.UIKit.PixelLine(titleRule)
    local titleGlow = contentPanel:CreateTexture(nil,"ARTWORK",nil,2)
    titleGlow:SetTexture("Interface\\Buttons\\WHITE8X8")
    titleGlow:SetPoint("TOPLEFT",titleRule,"TOPLEFT")
    Addon.UIKit.PixelLine(titleGlow)
    titleGlow:SetWidth(360)
    local titleHaze = contentPanel:CreateTexture(nil,"BACKGROUND",nil,4)
    titleHaze:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\grad-v")
    titleHaze:SetTexCoord(0,1,1,0)
    titleHaze:SetPoint("BOTTOMLEFT",titleRule,"TOPLEFT",-LAYOUT.contentLeft,0)
    titleHaze:SetPoint("BOTTOMRIGHT",titleRule,"TOPRIGHT",LAYOUT.contentPadding,0)
    titleHaze:SetHeight(headH())
    local sideEdge = sidebar:CreateTexture(nil,"BORDER")
    sideEdge:SetTexture("Interface\\Buttons\\WHITE8X8")
    sideEdge:SetPoint("TOPRIGHT"); sideEdge:SetPoint("BOTTOMRIGHT"); Addon.UIKit.PixelLine(sideEdge, true)
    frame.paintChrome = function(a1, a2)
        if CreateColor and titleGlow.SetGradient then
            pcall(titleGlow.SetGradient, titleGlow, "HORIZONTAL", CreateColor(a1[1],a1[2],a1[3],0.9), CreateColor(a1[1],a1[2],a1[3],0))
            pcall(sideEdge.SetGradient, sideEdge, "VERTICAL", CreateColor(a1[1],a1[2],a1[3],0.05), CreateColor(a1[1],a1[2],a1[3],0.35))
        else
            titleGlow:SetVertexColor(a1[1],a1[2],a1[3],0.6)
            sideEdge:SetVertexColor(a1[1],a1[2],a1[3],0.2)
        end
        titleHaze:SetVertexColor(a2[1],a2[2],a2[3],0.05)
    end
    if frame.themeChrome then frame.themeChrome() end
    if Addon.Native then
        titleHaze:Hide(); topLight:Hide(); grain:Hide()
        titleGlow:Hide()
        Addon.Skin.Rule(titleRule)
        sideEdge:SetVertexColor(0.52,0.43,0.28,0.8)
        if pageTitle.SetColorName then pageTitle:SetColorName("title") else pageTitle:SetTextColor(1,0.82,0) end
    end

    local footer = CreateFrame("Frame",nil,contentPanel)
    footer:SetPoint("BOTTOMLEFT");footer:SetPoint("BOTTOMRIGHT");footer:SetHeight(48)
    local footerBG = createTexture(footer,"BACKGROUND","sidebar",0.85)
    footerBG:SetAllPoints()
    if frame.nativeChrome then
        -- the game's stone backdrop shows through the options window; panels on it stay solid
        for tex, a in pairs({ [sidebarBG] = 0.30, [contentBG] = 0, [footerBG] = 0.30 }) do
            themeTextures[tex] = nil
            tex:SetColorTexture(0, 0, 0, a)
        end
    end
    local footerRule = createTexture(footer,"ARTWORK","borderDim")
    footerRule:SetPoint("TOPLEFT");footerRule:SetPoint("TOPRIGHT");Addon.UIKit.PixelLine(footerRule)
    if Addon.UIKit then
        local K = Addon.UIKit
        local closeBtn = K.Button(footer,"Close",120,30)
        closeBtn:SetPoint("RIGHT",-LAYOUT.contentPadding-4,0)
        closeBtn:SetScript("OnClick",function() hideDropdown(); frame:Hide() end)
        local reloadBtn = K.Button(footer,"Reload UI",120,30)
        reloadBtn:SetPoint("RIGHT",closeBtn,"LEFT",-8,0)
        reloadBtn:SetScript("OnClick",function() ReloadUI() end)
        if frame.nativeChrome then
            -- the title bar's X already closes the window; Reload is the one red action here
            closeBtn:Hide()
            reloadBtn:ClearAllPoints()
            reloadBtn:SetPoint("RIGHT",-LAYOUT.contentPadding,0)
            if reloadBtn.SetNativeKind then reloadBtn:SetNativeKind("primary") end
        end
        local SOCIAL = {
            { "social-paypal", "Donate", "https://www.paypal.com/donate/?hosted_button_id=6XBGL4AF4ZZ3A", "Buy Fojji a coffee through PayPal. Thank you!" },
            { "social-patreon", "Patreon", "https://www.patreon.com/c/fojjiwow", "Support FojjiCore on Patreon." },
            { "social-discord", "Fojji Discord", "https://discord.gg/fojjiwow", "Questions, ideas and bug reports." },
            { "social-twitch", "Twitch", "https://twitch.tv/fojjiwow", "Watch Fojji live." },
        }
        local anchorTo = reloadBtn
        for i, def in ipairs(SOCIAL) do
            local b = CreateFrame("Button",nil,footer)
            b:SetSize(30,30)
            b:SetPoint("RIGHT",anchorTo,"LEFT",i == 1 and -18 or -6,0)
            local g = b:CreateTexture(nil,"ARTWORK")
            g:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\"..def[1])
            g:SetSize(20,20)
            g:SetPoint("CENTER")
            g:SetDesaturated(true)
            g:SetAlpha(0.7)
            b:SetScript("OnEnter",function(self)
                g:SetDesaturated(false)
                g:SetAlpha(1)
                g:SetSize(23,23)
                GameTooltip:SetOwner(self,"ANCHOR_TOP")
                GameTooltip:SetText(Addon.TrText(def[2]),1,1,1)
                GameTooltip:AddLine(Addon.TrText(def[4]),0.8,0.8,0.8,true)
                GameTooltip:AddLine(Addon.TrText(def[3]),0.5,0.5,0.5,true)
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave",function()
                g:SetDesaturated(true)
                g:SetAlpha(0.7)
                g:SetSize(20,20)
                GameTooltip:Hide()
            end)
            b:SetScript("OnClick",function() K.CopyBox(def[2], def[3], "Press Ctrl+C, then paste it in your browser.") end)
            anchorTo = b
        end
        footer.travel = CreateFrame("Frame", nil, footer)
        footer.travel:SetPoint("LEFT", LAYOUT.contentLeft, 0)
        footer.travel:SetPoint("RIGHT", anchorTo, "LEFT", -12, 0)
        footer.travel:SetHeight(30)
    end

    local divider = createTexture(body,"ARTWORK","border")
    divider:SetPoint("TOPLEFT",sidebar,"TOPRIGHT")
    divider:SetPoint("BOTTOMLEFT",sidebar,"BOTTOMRIGHT")
    Addon.UIKit.PixelLine(divider, true)

    local content = CreateFrame("Frame",nil,contentPanel)
    content:SetPoint("TOPLEFT",LAYOUT.contentLeft,-(headH()+12))
    content:SetPoint("BOTTOMRIGHT",-LAYOUT.contentPadding,60)

    local SUBTITLES = {
        raidpacks = "Timers, alerts, sounds and colours",
        groupsetups = "Setups and builder",
        assignments = "Assignments, cooldowns, maps and roster for the raid",
        raidlead = "Versions, invites, roles, attendance and loot",
        raidnote = "One note for the whole raid, with timers and personal parts",
        speedrun = "Splits, best times and history",
        battlegrounds = "Maps, timers, the enemy team and match history",
        dungeonjournal = "Bosses, loot, maps, quests and routes",
        codex = "Loot tables, costs and standing for everything worth getting",
        djsettings = "Display, group sharing and your data",
        exploration = "Routes, pins and ways across the world",
        guides = "Questlines and collections, step by step",
        levelling = "Group XP, rested XP, characters, campfires, gold per hour and group invites",
        professions = "Any profession: recipes, trainers, levelling cost and profit",
        guild = "Your guild's professions, and who can make what",
        worldroutes = "Routes, map pins and /way waypoints",
        guide_keys = "Dungeon keys and raid attunements",
        guide_secrets = "Hidden chains for weapons, bags, toys and pets",
        tooltips = "Everything FojjiCore adds to tooltips",
        keybinds = "Keys that open FojjiCore's windows and tools",
        recipes = "Crafting costs and sale prices",
        guide_books = "Book locations and library rewards",
        spellranks = "Spell ranks, training, action bar and talent reminders",
        bis = "Best gear by slot and how to get it",
        tts = "Voice and sound channel",
        font = "One font for all your Fojji packs",
        general = "Theme, font, window and minimap",
        modules = "Turn FojjiCore's parts on or off",
        about = "Version, links and commands",
    }
    local function createPage(name,titleText)
        local page = CreateFrame("Frame",nil,content)
        page:SetPoint("TOPLEFT",content,"TOPLEFT",0,50)
        page:SetPoint("BOTTOMRIGHT",content,"BOTTOMRIGHT",0,0)
        page:Hide()
        page.titleText, page.subText = titleText, SUBTITLES[name] or ""
        pages[name] = page
        return page
    end
    local function lazy(target, label, fn, ...)
        local args, n = { ... }, select("#", ...)
        Addon.UIKit.Later(target, function()
            local ok, err = pcall(fn, unpack(args, 1, n))
            if not ok then Addon.Print(label.." failed to build: "..tostring(err)) end
        end)
    end

    local sideScroll = CreateFrame("ScrollFrame",nil,sidebar)
    sideScroll:SetPoint("TOPLEFT",0,frame.nativeChrome and -44 or -(HEAD_H+8))
    sideScroll:SetPoint("BOTTOMRIGHT",0,8)
    do
        local row = CreateFrame("Frame",nil,frame)
        row:SetSize(176,20)
        row:SetPoint("RIGHT",frame.scaleRow,"LEFT",-18,0)
        row:SetFrameLevel(frame:GetFrameLevel()+30)
        row:EnableMouse(true)
        frame.opacityRow = row
        local cap = createText(row,"Opacity",11,"dim")
        cap:SetPoint("LEFT",0,0)
        row.cap = cap
        local pct = createText(row,"100%",11,"text")
        pct:SetPoint("RIGHT",0,0)
        pct:SetJustifyH("RIGHT")
        pct:SetWidth(36)
        local s = CreateFrame("Slider",nil,row)
        s:SetPoint("LEFT",cap,"RIGHT",10,0)
        s:SetPoint("RIGHT",pct,"LEFT",-8,0)
        row.slider, row.pct = s, pct
        s:SetHeight(16)
        s:SetOrientation("HORIZONTAL")
        s:SetMinMaxValues(30,100)
        s:SetValueStep(5)
        s:SetObeyStepOnDrag(true)
        s:EnableMouseWheel(true)
        local track = createTexture(s,"BACKGROUND","borderDim",0.9)
        track:SetPoint("LEFT"); track:SetPoint("RIGHT"); Addon.UIKit.PixelLine(track)
        local fill = createTexture(s,"ARTWORK","accent",0.7)
        fill:SetPoint("LEFT"); Addon.UIKit.PixelLine(fill)
        local thumb = s:CreateTexture(nil,"OVERLAY")
        if Addon.Native then
            thumb:SetColorTexture(1,1,1,0.85)
            thumb:SetSize(3,10)
        else
            thumb:SetTexture(Addon.UIKit.CONTROLS .. "thumb.tga")
            thumb:SetSize(12,12)
        end
        s:SetThumbTexture(thumb)
        local function show(v)
            pct:SetText(math.floor(v+0.5).."%")
            local w = s:GetWidth() or 0
            fill:SetWidth(math.max(1, w*(v-30)/70))
        end
        s:SetScript("OnValueChanged",function(_,v,user)
            v = math.floor(v/5+0.5)*5
            show(v)
            if not user then return end
            DB.winAlpha = v/100
            if frame.fcFade then frame.fcFade:Stop() end
            frame:SetAlpha(DB.winAlpha)
        end)
        s:SetScript("OnMouseWheel",function(self,d)
            local v = math.max(30,math.min(100,(self:GetValue() or 100)+d*5))
            self:SetValue(v)
            DB.winAlpha = v/100
            if frame.fcFade then frame.fcFade:Stop() end
            frame:SetAlpha(DB.winAlpha)
        end)
        s:SetScript("OnSizeChanged",function() show(s:GetValue() or 100) end)
        frame.alphaSlider = { SetValue = function(_,v) s:SetValue(v); show(v) end }
    end
    displayControls(contentPanel, sidebar, body, divider)
    if not Addon.Native then
        -- These labels are built at login while the window is hidden. Refresh
        -- them at the visible scale, including when the sidebar is restored.
        local K, mv = Addon.UIKit, frame.moveBtn
        local function refreshHeader()
            if not frame:IsVisible() then return end
            K.setFont(title, 21)
            K.setFont(version, 12)
            title:Show()
            version:Show()
            paintBrand()
            K.setFont(mv.label, K.Style.type.body)
            mv.label:SetText("Move elements")
            frame.FitHeader()
        end
        frame:HookScript("OnShow", refreshHeader)
        sidebar:HookScript("OnShow", function() C_Timer.After(0, refreshHeader) end)
        K.resnapHooks[#K.resnapHooks + 1] = refreshHeader
    end
    local sideBody = CreateFrame("Frame",nil,sideScroll)
    sideBody:SetSize(LAYOUT.sidebarWidth,10)
    sideScroll:SetScrollChild(sideBody)
    sideScroll:EnableMouseWheel(true)
    sideScroll:SetScript("OnMouseWheel",function(self,delta)
        local range = math.max(0,(sideBody:GetHeight() or 0)-(self:GetHeight() or 0))
        self:SetVerticalScroll(math.max(0,math.min(range,self:GetVerticalScroll()-delta*32)))
    end)

    do
    local K = Addon.UIKit
    local groups = {}
    local NAV_SLOT = { ["icon-flag"] = 22, ["nav-worldroutes"] = 0, ["nav-dungeonjournal"] = 1, ["nav-djsettings"] = 2, ["nav-guide"] = 3, ["nav-spellranks"] = 4, ["nav-plan"] = 5, ["icon-raid"] = 6, ["icon-export"] = 7, ["icon-palette"] = 8, ["nav-raidlead"] = 9, ["nav-speedrun"] = 11, ["nav-tts"] = 12, ["nav-font"] = 13, ["nav-scale"] = 14, ["icon-spark"] = 15, ["nav-general"] = 16, ["nav-about"] = 17, ["nav-modules"] = 18, ["nav-levelling"] = 19, ["nav-professions"] = 20, ["nav-tweaks"] = 21 }
    local NAV_COUNT = 23
    local TAB_ICONS = { worldroutes = "nav-worldroutes", dungeonjournal = "nav-dungeonjournal", djsettings = "nav-djsettings", guide = "nav-guide", spellranks = "nav-spellranks", bis = "nav-plan", raidpacks = "icon-raid", groupsetups = "icon-export", assignments = "icon-layout", raidlead = "nav-raidlead", raidnote = "icon-gossip", speedrun = "nav-speedrun", tts = "nav-tts",
        font = "nav-font", scale = "nav-scale", qol = "nav-tweaks", games = "qol-dice", general = "nav-general", about = "nav-about", profiles = "icon-export", modules = "nav-modules", levelling = "nav-levelling",
        guide_keys = "icon-key", guide_secrets = "icon-search", guide_books = "nav-dungeonjournal", tooltips = "nav-about",
        auctions = "nav-plan", recipes = "icon-spark", exploration = "nav-worldroutes", guides = "nav-guide", codex = "ui-layers", professions = "nav-professions", keybinds = "icon-gear",
        battlegrounds = "icon-flag" }
    local function createTab(name,text,group)
        local button = CreateFrame("Button",nil,sideBody)
        button.key, button.group = name, group
        group.rows[#group.rows+1] = button
        button:SetSize(LAYOUT.sidebarWidth-16,31)
        local function wash(edge)
            local t = createArtwork(button, "grad-h", "BACKGROUND", true)
            t:SetPoint(edge .. "LEFT", 2, edge == "TOP" and -1 or 1)
            t:SetPoint(edge .. "RIGHT", -4, edge == "TOP" and -1 or 1)
            K.PixelLine(t)
            t:SetAlpha(0.065)
            t:Hide()
            local inner = createArtwork(button, "grad-h", "BACKGROUND", true)
            local join = edge == "TOP" and "BOTTOM" or "TOP"
            inner:SetPoint(edge .. "LEFT", t, join .. "LEFT")
            inner:SetPoint(edge .. "RIGHT", t, join .. "RIGHT")
            K.PixelLine(inner)
            inner:SetAlpha(0.16)
            inner:Hide()
            t.inner = inner
            return t
        end
        button.topLine, button.baseLine = wash("TOP"), wash("BOTTOM")
        button.selected = createArtwork(button, "grad-h", "BACKGROUND", true)
        button.selected:SetPoint("TOPLEFT", button.topLine.inner, "BOTTOMLEFT")
        button.selected:SetPoint("BOTTOMRIGHT", button.baseLine.inner, "TOPRIGHT")
        button.selected:Hide()
        button.glow = button:CreateTexture(nil, "BACKGROUND", nil, 2)
        button.glow:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\Themes\\glow-radial")
        button.glow:SetSize(48, 30)
        button.glow:SetPoint("LEFT", -3, 0)
        button.glow:Hide()
        button.indicator = createTexture(button, "ARTWORK", "accent")
        button.indicator:SetPoint("LEFT", 2, 0)
        button.indicator:SetHeight(18)
        K.PixelLine(button.indicator, true)
        button.indicator:Hide()
        button.jewel = createArtwork(button, "ornament-diamond", "OVERLAY", true)
        button.jewel:SetSize(14, 14)
        button.jewel:SetPoint("CENTER", button.indicator)
        button.jewel:Hide()

        if Addon.UIKit then
            button.label = Addon.UIKit.T(button,12,"tab",nil,true)
            button.label:SetText(text)
            if TAB_ICONS[name] then
                button.icon = Addon.UIKit.Glyph(button,TAB_ICONS[name],16,"dim")
                button.icon:SetPoint("LEFT",10,0)
                local slot = NAV_SLOT[TAB_ICONS[name]]
                if slot then
                    local icon = button.icon
                    if icon.SetSnapToPixelGrid then icon:SetSnapToPixelGrid(true) end
                    if icon.SetTexelSnappingBias then icon:SetTexelSnappingBias(0) end
                    local function crisp()
                        local _, h = GetPhysicalScreenSize()
                        local ppu = button:GetEffectiveScale() * (tonumber(h) or 1080) / 768
                        local n = math.max(14, math.min(40, math.floor(16 * ppu + 0.5)))
                        icon:SetSize(n / ppu, n / ppu)
                        if icon.navSize == n then return end
                        icon.navSize = n
                        icon:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\nav\\nav-" .. n)
                        icon:SetTexCoord(slot / NAV_COUNT, (slot + 1) / NAV_COUNT, 0, 1)
                    end
                    crisp()
                    button:HookScript("OnShow", crisp)
                    button:HookScript("OnSizeChanged", crisp)
                end
            end
        else
            button.label = createText(button,text,12,"tab")
        end
        button.label:SetPoint("LEFT",button.icon and 34 or 12,0)
        button.label:SetPoint("RIGHT",-6,0)
        button.label:SetWordWrap(true)
        button.label:SetJustifyH("LEFT")
        local function fitLabel()
            local h = math.max(31, math.ceil(button.label:GetStringHeight() or 12)+10)
            if h ~= button:GetHeight() then button:SetHeight(h) end
        end
        fitLabel()
        button.fitLabel = fitLabel

        button:SetScript("OnEnter",function(self)
            if not self.indicator:IsShown() then
                self.glow:SetVertexColor(color("accent",0.13))
                self.glow:Show()
                self.label:SetColorName("tabHover")
                if self.icon then self.icon:SetColorName("text") end
            end
        end)

        button:SetScript("OnLeave",function(self)
            if not self.indicator:IsShown() then
                self.glow:Hide()
                self.label:SetColorName("tab")
                if self.icon then self.icon:SetColorName("dim") end
            else
                self.glow:SetVertexColor(color("accent",0.21))
            end
        end)

        button:SetScript("OnClick",function()
            selectTab(name)
        end)

        tabs[name] = button
    end

    local function addSidebarHeader(text)
        groups[#groups + 1] = { name = text, rows = {} }
    end
    local function addTab(name,text)
        createTab(name,text,groups[#groups])
    end
    local qolListed
    if Addon.CreateSpeedrunPage or Addon.CreateRaidPackPage or Addon.CreateGroupSetupPage or Addon.CreateAssignmentsPage then
        addSidebarHeader("Raid Tools")
        if Addon.CreateRaidPackPage and not Addon.Hidden.raidpacks then
            addTab("raidpacks","Raid Packs")
        end
        if Addon.CreateAssignmentsPage and not Addon.Hidden.raiddata then addTab("assignments","Raid Data") end
        if Addon.CreateRaidLeadPage then addTab("raidlead","Raid Management") end
        if Addon.CreateRaidNotePage then addTab("raidnote","Raid Note") end
        if Addon.CreateSpeedrunPage then
            addTab("speedrun","Speedrun Timer")
        end
    end
    local hasExploration = Addon.CreateWorldRoutesPage or Addon.CreateFerryPage
    local hasProfessions = Addon.CreateProfessionsPage or Addon.CreateAuctionPage or Addon.CreateRecipesPage or Addon.CreateGuildPage
    if Addon.CreateDungeonJournalPage then
        addSidebarHeader("Forever Tools")
        addTab("dungeonjournal","Dungeon Journal")
        if Addon.CreateCodexPage then addTab("codex","Codex") end
        if Addon.CreateGearPage then addTab("bis","BiS Manager") end
        if Addon.CreateSpellRanksPage then addTab("spellranks","Spells & Talents") end
        if hasExploration then addTab("exploration","Exploration") end
        if Addon.CreateGuideRail then addTab("guides","Guides") end
        if hasProfessions then addTab("professions","Professions") end
        if Addon.Levelling then addTab("levelling","Trackers") end
        if Addon.CreateBattlegroundsPage then addTab("battlegrounds","Battlegrounds") end
        if Addon.Games then addTab("games","Games") end
        addTab("qol","Tweaks")
        qolListed = true
    else
        addSidebarHeader("Tools")
        if hasProfessions then addTab("professions","Professions") end
        if Addon.CreateBattlegroundsPage then addTab("battlegrounds","Battlegrounds") end
        if Addon.Games then addTab("games","Games") end
        addTab("qol","Tweaks")
        qolListed = true
    end
    if Addon.AuraAPI then
        addSidebarHeader(Addon.IsForever and "Fojji ForeverAuras" or "Fojji WeakAuras")
        addTab("tts","Audio & Voices")
        addTab("font","Aura Fonts")
        if FojjiCore.SetGroupScale then addTab("scale","Aura Scale") end
    end
    addSidebarHeader("Settings")
    if not qolListed then addTab("qol","Tweaks") end
    if Addon.Keybinds then addTab("keybinds","Keybindings") end
    addTab("general","Appearance & Profiles")
    if Addon.IsForever then addTab("modules","Modules") end
    SUBPAGE.profiles = { "general" }
    addTab("about","About")
    for _, group in ipairs(groups) do
        table.sort(group.rows, function(a, b) return a.label:GetText():lower() < b.label:GetText():lower() end)
    end
    navigation(sidebar, sideScroll, sideBody, footer, pageTitle, pageSub, groups)
    end
    -- the settings search sits between the logo and the list
    if Addon.Search and Addon.Search.Attach then
        local ok, err = pcall(Addon.Search.Attach, { frame = frame, sidebar = sidebar, list = sideScroll,
            top = frame.nativeChrome and -44 or -(HEAD_H+8), pages = pages, tabs = tabs, select = selectTab })
        if not ok then Addon.Print("Settings search failed to build: "..tostring(err)) end
    end

    if Addon.CreateSpeedrunPage then
        local speedrunPage = createPage("speedrun","Speedrun Timer")
        lazy(speedrunPage, "Speedrun settings page", Addon.CreateSpeedrunPage, speedrunPage, {
            Button = createButton, Text = createText, Texture = createTexture, Font = FONT,
            Checkbox = createCheckbox, Scroll = createScrollFrame,
            Menu = createDropdownMenu, DropdownButton = createDropdownButton,
            Panel = function(parent)
                local bg = createTexture(parent,"BACKGROUND","field")
                bg:SetAllPoints()
                createBorder(parent,"borderDim")
            end,
        })
    end

    if Addon.CreateRaidPackPage then
        local uiKit = {
            Button = createButton, Text = createText, Texture = createTexture, Font = FONT,
            Checkbox = createCheckbox, Scroll = createScrollFrame,
            Menu = createDropdownMenu, DropdownButton = createDropdownButton,
            Panel = function(parent)
                local bg = createTexture(parent,"BACKGROUND","field")
                bg:SetAllPoints()
                createBorder(parent,"borderDim")
            end,
        }
        local raidPage = createPage("raidpacks","Raid Packs")
        lazy(raidPage, "Raid Packs page", Addon.CreateRaidPackPage, raidPage, uiKit)
    end

    if Addon.CreateAssignmentsPage then
        local assignPage = createPage("assignments","Raid Data")
        lazy(assignPage, "Assignments page", Addon.CreateAssignmentsPage, assignPage, { Scroll = createScrollFrame })
    end

    if Addon.CreateRaidLeadPage then
        local leadPage = createPage("raidlead","Raid Management")
        lazy(leadPage, "Raid Management page", Addon.CreateRaidLeadPage, leadPage, { Scroll = createScrollFrame })
    end

    if Addon.CreateRaidNotePage then
        local notePage = createPage("raidnote","Raid Note")
        lazy(notePage, "Raid Note page", Addon.CreateRaidNotePage, notePage, { Scroll = createScrollFrame })
    end

    local K = Addon.UIKit
    local cardKit = { Scroll = createScrollFrame }

    local DJ_UI = {
        Button = createButton, Text = createText, Texture = createTexture, Font = FONT,
        Checkbox = createCheckbox, Scroll = createScrollFrame,
    }

    if Addon.CreateCodexPage then
        local codexPage = createPage("codex","Codex")
        lazy(codexPage, "Codex page", Addon.CreateCodexPage, codexPage)
    end
    if Addon.CreateBattlegroundsPage then
        local bgPage = createPage("battlegrounds","Battlegrounds")
        lazy(bgPage, "Battlegrounds page", Addon.CreateBattlegroundsPage, bgPage, cardKit)
    end
    local function popoutButton(strip, open)
        local b = K.Button(strip, "", 28, 24, nil, "icon-popout")
        b:SetPoint("RIGHT", 0, 2)
        K.Tip(b, "Open in its own window")
        if strip.SetEndControl then strip:SetEndControl(b) end
        b:SetScript("OnClick", function()
            hideDropdown()
            frame:Hide()
            open()
        end)
        return b
    end
    local popWins = {}
    local function popPage(name, title)
        local page = pages[name]
        if not page then return end
        local w = popWins[name]
        if not w then
            w = CreateFrame("Frame", "FojjiCore" .. title:gsub("%W", "") .. "Window", UIParent)
            DB.popWin = DB.popWin or {}
            local saved = DB.popWin[name] or {}
            w:SetScale(windowScale())
            w:SetSize(saved.w or math.max(1040, frame:GetWidth() or 1040), saved.h or math.max(720, frame:GetHeight() or 720))
            if saved.x then w:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y) else w:SetPoint("CENTER") end
            w:SetFrameStrata("HIGH")
            w:SetToplevel(true)
            K.AboveSettings(w)
            Addon.FreeWindow(w, nil, function() w:StopMovingOrSizing() DB.popWin[name] = { x = w:GetLeft(), y = w:GetTop(), w = w:GetWidth(), h = w:GetHeight() } end)
            w:SetMovable(true)
            w:SetResizable(true)
            if w.SetResizeBounds then w:SetResizeBounds(980, 600, 1800, 1300) end
            w:EnableMouse(true)
            K.Surface(w, "content", 0.99, "border", 1)
            -- the frame's dressing: a soft shadow, an accent edge along the top, and depth inside
            local WHITE8 = "Interface\\Buttons\\WHITE8x8"
            local function grad(tex, orient, name, a1, a2)
                tex:SetTexture(WHITE8)
                K.paint(function()
                    local r, g, b = K.C(name)
                    if CreateColor and tex.SetGradient then
                        tex:SetGradient(orient, CreateColor(r, g, b, a1), CreateColor(r, g, b, a2))
                    else
                        tex:SetVertexColor(r, g, b, (a1 + a2) / 2)
                    end
                end)
                return tex
            end
            local function black(tex, orient, a1, a2)
                tex:SetTexture(WHITE8)
                if CreateColor and tex.SetGradient then tex:SetGradient(orient, CreateColor(0, 0, 0, a1), CreateColor(0, 0, 0, a2))
                else tex:SetVertexColor(0, 0, 0, (a1 + a2) / 2) end
                return tex
            end
            if not Addon.Native then
                local SH = 18
                local e = black(w:CreateTexture(nil, "BACKGROUND", nil, -8), "VERTICAL", 0, 0.4)
                e:SetPoint("TOPLEFT", w, "BOTTOMLEFT", 4, 0); e:SetPoint("TOPRIGHT", w, "BOTTOMRIGHT", -4, 0); e:SetHeight(SH)
                e = black(w:CreateTexture(nil, "BACKGROUND", nil, -8), "VERTICAL", 0.25, 0)
                e:SetPoint("BOTTOMLEFT", w, "TOPLEFT", 4, 0); e:SetPoint("BOTTOMRIGHT", w, "TOPRIGHT", -4, 0); e:SetHeight(SH * 0.6)
                e = black(w:CreateTexture(nil, "BACKGROUND", nil, -8), "HORIZONTAL", 0.35, 0)
                e:SetPoint("TOPLEFT", w, "TOPRIGHT", 0, -4); e:SetPoint("BOTTOMLEFT", w, "BOTTOMRIGHT", 0, 4); e:SetWidth(SH)
                e = black(w:CreateTexture(nil, "BACKGROUND", nil, -8), "HORIZONTAL", 0, 0.35)
                e:SetPoint("TOPRIGHT", w, "TOPLEFT", 0, -4); e:SetPoint("BOTTOMRIGHT", w, "BOTTOMLEFT", 0, 4); e:SetWidth(SH)
                -- a dark line just outside the border, and a faint light one just inside it
                local o = w:CreateTexture(nil, "BACKGROUND", nil, -7)
                o:SetColorTexture(0, 0, 0, 0.9)
                o:SetPoint("TOPLEFT", -1, 1); o:SetPoint("BOTTOMRIGHT", 1, -1)
                local inner = w:CreateTexture(nil, "BORDER", nil, 1)
                inner:SetColorTexture(1, 1, 1, 0.045)
                inner:SetPoint("TOPLEFT", 1, -3); inner:SetPoint("TOPRIGHT", -1, -3)
                K.PixelLine(inner)
                -- the accent along the top edge, with a soft glow under it
                -- depth: darker towards the bottom and the sides
                local v = black(w:CreateTexture(nil, "BACKGROUND", nil, 1), "VERTICAL", 0.22, 0)
                v:SetPoint("BOTTOMLEFT", 1, 1); v:SetPoint("BOTTOMRIGHT", -1, 1); v:SetHeight(90)
                v = black(w:CreateTexture(nil, "BACKGROUND", nil, 1), "HORIZONTAL", 0.12, 0)
                v:SetPoint("TOPLEFT", 1, -1); v:SetPoint("BOTTOMLEFT", 1, 1); v:SetWidth(40)
                v = black(w:CreateTexture(nil, "BACKGROUND", nil, 1), "HORIZONTAL", 0, 0.12)
                v:SetPoint("TOPRIGHT", -1, -1); v:SetPoint("BOTTOMRIGHT", -1, 1); v:SetWidth(40)
            end
            local function remember()
                K.SnapWindow(w)
                local l, t = w:GetLeft(), w:GetTop()
                DB.popWin[name] = { x = l, y = t, w = w:GetWidth(), h = w:GetHeight() }
            end
            local bar = CreateFrame("Frame", nil, w)
            bar:SetPoint("TOPLEFT"); bar:SetPoint("TOPRIGHT")
            bar:SetHeight(38)
            bar:EnableMouse(true)
            bar:RegisterForDrag("LeftButton")
            bar:SetScript("OnDragStart", function() w:StartMoving() end)
            bar:SetScript("OnDragStop", function() w:StopMovingOrSizing() remember() end)
            local LOGO = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
            local logo = bar:CreateTexture(nil, "ARTWORK")
            logo:SetSize(20, 20)
            logo:SetPoint("LEFT", 16, 0)
            logo:SetTexture(LOGO .. "logo-small-base")
            local arc = bar:CreateTexture(nil, "ARTWORK", nil, 1)
            arc:SetAllPoints(logo)
            arc:SetTexture(LOGO .. "logo-small-arc")
            K.paint(function() arc:SetVertexColor(K.C("accent")) end)
            local spin = K.SpinOnce and K.SpinOnce(arc)
            if spin then w:HookScript("OnShow", function() spin:Stop() spin:Play() end) end
            local t = K.T(bar, K.Style.type.heading, "white", nil, true)
            t:SetPoint("LEFT", logo, "RIGHT", 10, 0)
            t:SetText(title)
            local x = K.WindowControl(bar, "close-cross")
            x:SetPoint("RIGHT", -6, 0)
            x:SetScript("OnClick", function() w:Hide() end)
            local mini = K.WindowControl(bar, "icon-minus")
            mini:SetPoint("RIGHT", x, "LEFT", -2, 0)
            K.Tip(mini, "Minimise")
            local back = K.WindowControl(bar, "icon-popout")
            back:SetPoint("RIGHT", mini, "LEFT", -2, 0)
            K.Tip(back, "Back to the FojjiCore window")
            back:SetScript("OnClick", function() w:Hide() FojjiCore:ToggleOptions(name) end)
            mini:SetScript("OnClick", Addon.MiniBar(w, title, function() popPage(name, title) end))
            local rule = K.solid(w:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            rule:SetPoint("TOPLEFT", 1, -38); rule:SetPoint("TOPRIGHT", -1, -38)
            K.PixelLine(rule)
            local fade = w:CreateTexture(nil, "ARTWORK", nil, 1)
            fade:SetTexture("Interface\\Buttons\\WHITE8x8")
            K.paint(function()
                local r, g, b = K.C("accent")
                if CreateColor and fade.SetGradient then fade:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.8), CreateColor(r, g, b, 0)) else fade:SetVertexColor(r, g, b, 0.4) end
            end)
            fade:SetPoint("TOPLEFT", 1, -38); fade:SetWidth(240)
            K.PixelLine(fade)
            w.body = CreateFrame("Frame", nil, w)
            w.body:SetPoint("TOPLEFT", 16, -50)
            w.body:SetPoint("BOTTOMRIGHT", -16, 32)
            -- a footer with the brand and version
            local foot = CreateFrame("Frame", nil, w)
            foot:SetPoint("BOTTOMLEFT", 1, 1); foot:SetPoint("BOTTOMRIGHT", -1, 1)
            foot:SetHeight(24)
            K.solid(foot:CreateTexture(nil, "BACKGROUND"), "sidebar", 0.85):SetAllPoints()
            local footRule = K.solid(foot:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            footRule:SetPoint("TOPLEFT"); footRule:SetPoint("TOPRIGHT")
            K.PixelLine(footRule)
            local footL = K.T(foot, 11, "dim")
            footL:SetPoint("LEFT", 16, 0)
            footL:SetText("FojjiCore  ·  " .. title)
            local footR = K.T(foot, 11, "dim", "RIGHT")
            footR:SetPoint("RIGHT", -30, 0)
            footR:SetText((FojjiCore_Version or ""):gsub("%-forever%.", "."))
            local grip = CreateFrame("Button", nil, w)
            grip:SetSize(20, 20)
            grip:SetPoint("BOTTOMRIGHT", -2, 2)
            grip:SetFrameLevel(foot:GetFrameLevel() + 2)
            K.Grip(grip)
            grip:SetScript("OnMouseDown", function() w:StartSizing("BOTTOMRIGHT") end)
            grip:SetScript("OnMouseUp", function() w:StopMovingOrSizing() remember() end)
            w:SetScript("OnHide", function()
                page:Hide()
                page:SetParent(content)
                page:ClearAllPoints()
                page:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 50)
                page:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", 0, 0)
                page.popped = nil
                if page.popBtn then page.popBtn:Show() end
            end)
            Addon.EscapeCloses(w:GetName())
            w.fitDisplay = K.FollowDisplay(w, 980, 600)
            popWins[name] = w
        end
        w.fitDisplay()
        page:SetParent(w.body)
        page:ClearAllPoints()
        page:SetPoint("TOPLEFT", w.body, "TOPLEFT", 0, 50)
        page:SetPoint("BOTTOMRIGHT", w.body, "BOTTOMRIGHT", 0, 0)
        page.popped = w
        if page.popBtn then page.popBtn:Hide() end
        readyPage(name)
        w:Show()
        page:Hide()
        page:Show()
        K.RefreshScale()
    end
    Addon.TogglePagePopout = function(name, title)
        local w = popWins[name]
        if w and w:IsShown() then w:Hide() return end
        hideDropdown()
        if frame:IsShown() then frame:Hide() end
        popPage(name, title)
    end

    local function tabbedPage(name, title, items)
        local page = createPage(name, title)
        local sub = K.SubTabs(page, items)
        page:HookScript("OnShow", function()
            if Addon.Perf and Addon.Perf.tracing then Addon.Perf.Time("    " .. name .. " tab " .. tostring(sub.current), sub.Select, sub, sub.current) else sub:Select(sub.current) end
        end)
        sub:Select(items[1][1])
        pageSubs[name] = sub
        for _, it in ipairs(items) do
            local key = it[3] or it[1]
            SUBPAGE[key] = { name, it[1] }
            sub.views[it[1]].subText = SUBTITLES[key]
        end
        return page, sub
    end

    if Addon.CreateDungeonJournalPage then
        local djPage, djSub = tabbedPage("dungeonjournal", "Dungeon Journal",
            { { "journal", "Journal" }, { "wishlist", "Wishlist", "djwishlist" }, { "settings", "Settings", "djsettings" } })
        local DJm = Addon.DJ
        if DJm and DJm.Journal and DJm.Journal.WishlistPage then
            DJm.Journal.ShowJournalTab = function() djSub:Select("journal") end
            DJm.Journal.ShowWishlistTab = function() djSub:Select("wishlist") end
            lazy(djSub.views.wishlist, "Wishlist", DJm.Journal.WishlistPage, djSub.views.wishlist)
        end
        if DJm and DJm.Journal and DJm.Journal.Toggle then popoutButton(djSub.strip, function() DJm.Journal.Toggle() end) end
        if Addon.EmbedDungeonJournal then
            local embedded, embedError = pcall(Addon.EmbedDungeonJournal, djSub.views.journal, -36)
            if not embedded then Addon.Print("Dungeon Journal failed to build: "..tostring(embedError)) end
            djPage:HookScript("OnShow", function()
                local w, h = frame:GetWidth(), frame:GetHeight()
                if w < 1180 or h < 780 then
                    local left, top = frame:GetLeft(), frame:GetTop()
                    w, h = math.min(1440, math.max(w, 1180)), math.min(1080, math.max(h, 780))
                    frame:SetSize(w, h)
                    if left and top then
                        frame:ClearAllPoints()
                        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
                    end
                    DB.windowWidth, DB.windowHeight = w, h
                    frame.FitScreen()
                end
            end)
        end
        lazy(djSub.views.settings, "Journal settings", Addon.CreateDungeonJournalPage, djSub.views.settings, DJ_UI)

        local sky = Addon.CreateSkybornePage and Addon.DJ and Addon.DJ.Sky and Addon.DJ.Sky.IsSkyborne()
        if Addon.CreateWorldRoutesPage or Addon.CreateFerryPage then
            local items = {}
            if Addon.CreateWorldRoutesPage then items[#items + 1] = { "routes", "Routes & Pins", "worldroutes" } end
            if sky then items[#items + 1] = { "sky", "Leylines & Convergences" } end
            if Addon.CreateFerryPage then items[#items + 1] = { "ferry", "Boats & Zeppelins" } end
            if Addon.CreateExplorationSettings then items[#items + 1] = { "settings", "Settings", "exploresettings" } end
            local _, ex = tabbedPage("exploration", "Exploration", items)
            pages.exploration.popBtn = popoutButton(ex.strip, function() Addon.TogglePagePopout("exploration", "Exploration") end)
            if ex.views.routes then
                lazy(ex.views.routes, "Routes page", Addon.CreateWorldRoutesPage, ex.views.routes)
            end
            if ex.views.settings then
                lazy(ex.views.settings, "Exploration settings", Addon.CreateExplorationSettings, ex.views.settings, DJ_UI)
            end
            if ex.views.ferry then
                lazy(ex.views.ferry, "Boats page", Addon.CreateFerryPage, ex.views.ferry)
            end
            if ex.views.sky then
                lazy(ex.views.sky, "Leylines page", Addon.CreateSkybornePage, ex.views.sky)
            end
        end
        -- questlines and collections: their own page, apart from getting around
        if Addon.CreateGuideRail then
            local _, gd = tabbedPage("guides", "Guides", { { "tier05", "Tier 0.5" }, { "keys", "Keys", "guide_keys" }, { "secrets", "Secrets", "guide_secrets" }, { "guide_books", "Library Books" } })
            pages.guides.popBtn = popoutButton(gd.strip, function() Addon.TogglePagePopout("guides", "Guides") end)
            lazy(gd.views.tier05, "Tier 0.5 page", Addon.CreateTier05Page, gd.views.tier05)
            lazy(gd.views.keys, "Keys page", Addon.CreateGuideRail, gd.views.keys, "keys")
            lazy(gd.views.secrets, "Secrets page", Addon.CreateGuideRail, gd.views.secrets, "secrets")
            lazy(gd.views.guide_books, "Library Books page", Addon.CreateGuidePage, gd.views.guide_books, Addon.DJ.BookGuide)
        end
        if Addon.CreateSpellRanksPage then
            local ranksPage = createPage("spellranks","Spells & Talents")
            lazy(ranksPage, "Spell ranks page", Addon.CreateSpellRanksPage, ranksPage, DJ_UI)
        end
        if Addon.CreateGearPage then
            local bisPage = createPage("bis","BiS Manager")
            lazy(bisPage, "BiS Manager page", Addon.CreateGearPage, bisPage)
        end
    end

    local function field(caption, widget, height)
        local f = CreateFrame("Frame")
        f.cap = K.Caption(f, caption)
        f.cap:SetPoint("TOPLEFT", 0, 0)
        widget:SetParent(f)
        widget:ClearAllPoints()
        widget:SetPoint("TOPLEFT", 0, -17)
        if widget.fill ~= false then widget:SetPoint("RIGHT", 0, 0) end
        f.h = (height or 28) + 17
        f.widget = widget
        return f
    end
    local function note(text, colorName)
        local f = CreateFrame("Frame")
        f.t = K.T(f, 12, colorName or "dim")
        f.t:SetPoint("TOPLEFT"); f.t:SetPoint("RIGHT")
        f.t:SetWordWrap(true)
        f.t:SetJustifyV("TOP")
        f.t:SetText(text)
        f.h = 30
        return f
    end
    local function dropdown(onOpen)
        local d = K.Dropdown(UIParent, 200, onOpen)
        d.text = d.label
        return d
    end
    local function switch(label, onChange)
        local r = K.SwitchRow(UIParent, label, onChange)
        r.SetChecked = r.SetValue
        r.GetChecked = function(self) return self.switch.value end
        return r
    end

    if Addon.CreateProfessionsPage or Addon.CreateAuctionPage or Addon.CreateRecipesPage or Addon.CreateGuildPage then
        local items = {}
        if Addon.CreateProfessionsPage then
            items[#items + 1] = { "browse", "Browse" }
            items[#items + 1] = { "tolevel", "Levelling" }
        end
        if Addon.CreateBagsPage then items[#items + 1] = { "bags", "Bags", "profbags" } end
        if Addon.CreateCooldownsPage then items[#items + 1] = { "cooldowns", "Cooldowns", "cooldowns" } end
        if Addon.CreateGuildPage then items[#items + 1] = { "guild", "Guild", "guild" } end
        if Addon.CreateSpecsPage then items[#items + 1] = { "specs", "Specialisations", "specs" } end
        if Addon.CreateFavorPage then items[#items + 1] = { "favor", "Merchant's Favor", "favor" } end
        if Addon.CreateRecipesPage then items[#items + 1] = { "recipes", "My Recipes", "recipes" } end
        local profPage, pr = tabbedPage("professions", "Professions", items)
        local kit = { Scroll = createScrollFrame, select = function(key) pr:Select(key) end }
        local build = {
            browse = Addon.CreateProfessionsPage and function(v) Addon.CreateProfessionsPage(v, kit, "browse") end,
            tolevel = Addon.CreateProfessionsPage and function(v) Addon.CreateProfessionsPage(v, kit, "levelling") end,
            recipes = Addon.CreateRecipesPage and function(v) Addon.CreateRecipesPage(v, kit) end,
            bags = Addon.CreateBagsPage and function(v) Addon.CreateBagsPage(v, kit) end,
            favor = Addon.CreateFavorPage and function(v) Addon.CreateFavorPage(v, kit) end,
            specs = Addon.CreateSpecsPage and function(v) Addon.CreateSpecsPage(v, kit) end,
            cooldowns = Addon.CreateCooldownsPage and function(v) Addon.CreateCooldownsPage(v, kit) end,
            guild = Addon.CreateGuildPage and function(v)
                Addon.CreateGuildPage(v, { host = profPage, select = function() pr:Select("guild") end,
                    open = function() FojjiCore:ToggleOptions("guild") end })
            end,
        }
        for key, view in pairs(pr.views) do
            if key == "guild" then build.guild(view) else lazy(view, "Professions (" .. key .. ")", build[key], view) end
        end
        -- auction prices used to have a tab of their own: anything still pointing at it lands on Browse
        if pr.views.browse then SUBPAGE.auctions = { "professions", "browse" } end
        if Addon.ToggleProfessionsWindow then popoutButton(pr.strip, function() Addon.ToggleProfessionsWindow(true) end) end
    end

    if Addon.Keybinds then
        local KB = Addon.Keybinds
        local kPage = createPage("keybinds","Keybindings")
        local kGrid
        local kRows = {}
        local capturing
        local function paintAll() for _, r in ipairs(kRows) do r:PaintKey() end end
        local function keyRow(e)
            local holder = CreateFrame("Frame")
            holder:SetSize(214, 26)
            local key = K.Button(holder, "", 180, 26)
            key:SetPoint("LEFT", 0, 0)
            local clear = K.Button(holder, "", 26, 26, nil, "close-cross")
            clear:SetPoint("LEFT", key, "RIGHT", 6, 0)
            K.Tip(clear, "Clear", "Removes this key.")
            local r = kGrid:Custom(e.label, holder, 214)
            function r:PaintKey()
                local k = KB.Get(e)
                if capturing == self then
                    key.label:SetText("|cffffffffPress a key...|r")
                    self.label:SetText(Addon.Tr(e.label) .. "  |cff8a8f98" .. Addon.Tr("Esc cancels") .. "|r")
                    return
                end
                key.label:SetText(k ~= "" and ("|cffffffff" .. KB.Text(k) .. "|r") or "|cff8a8f98Not set|r")
                local game = k ~= "" and GetBindingAction and GetBindingAction(k) or ""
                local note = ""
                if type(game) == "string" and game ~= "" and not game:find("^CLICK FojjiCore") then
                    note = "  |cff8a8f98" .. Addon.Tr("replaces %s"):format(_G["BINDING_NAME_" .. game] or game) .. "|r"
                end
                self.label:SetText(e.label .. note)
                clear:SetShown(k ~= "")
            end
            local function stop()
                capturing = nil
                key:EnableKeyboard(false)
                paintAll()
            end
            -- a fight starting mid-capture gives the keyboard back
            key:RegisterEvent("PLAYER_REGEN_DISABLED")
            key:SetScript("OnEvent", function() if capturing == r then stop() end end)
            key:SetScript("OnHide", function() if capturing == r then stop() end end)
            key:SetScript("OnClick", function(self)
                if InCombatLockdown and InCombatLockdown() then Addon.Print("Keys can't be changed in combat.") return end
                capturing = r
                self:EnableKeyboard(true)
                if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
                paintAll()
            end)
            key:SetScript("OnKeyDown", function(self, k)
                if capturing ~= r then return end
                if k:match("SHIFT$") or k:match("CTRL$") or k:match("ALT$") or k:match("META$") then return end
                if k == "ESCAPE" then stop() return end
                if k == "BACKSPACE" or k == "DELETE" then
                    KB.Set(e, "")
                else
                    KB.Set(e, (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. k)
                end
                stop()
            end)
            key:SetScript("OnHide", function() if capturing == r then stop() end end)
            clear:SetScript("OnClick", function() KB.Set(e, "") stop() end)
            key:EnableKeyboard(false)
            kRows[#kRows + 1] = r
        end
        kPage:HookScript("OnShow", function()
            if not kGrid then
                kGrid = K.Grid(kPage, -54, cardKit, { cols = 1 })
                local last
                for _, e in ipairs(KB.Entries()) do
                    local g = e.group or "Other"
                    if g ~= last then kGrid:Section(g) last = g end
                    keyRow(e)
                end
            end
            paintAll()
            kGrid:Layout()
        end)
    end

    local generalPage = createPage("general","Appearance & Profiles")
    if frame.nativeChrome and frame.opacityRow and frame.scaleRow then
        frame.opacityRow:Hide()
        frame.scaleRow:Hide()
    end
    local scaleDD, scaleInfo
    local function setOptionsScale(value)
        DB.optionsScale = value
        if scaleDD then
            scaleDD:SetText(("%d%%"):format(math.floor(value*100+0.5)))
            scaleInfo:SetText(DB.pixelPerfect and "" or Addon.Tr("Auto-adjusted for your UI scale: x%.2f"):format(getAutoScale()))
        end
        applyOptionsScale()
        if frame.scaleSlider then frame.scaleSlider:SetValue(value*100) end
    end
    frame.SetOptionsScale = setOptionsScale
    setOptionsScale(DB.optionsScale or 1)
    lazy(generalPage, "Appearance page", function()
        local gStack = K.CardStack(generalPage, -54, cardKit)
        do
            local profCard = gStack:Add(K.Card(generalPage, "Profiles"))
            profCard.wide = true
            local P = Addon.Profile
            local pickRow = CreateFrame("Frame")
            local refresh

            -- a menu of every profile but the one in use
            local function others(owner, onPick)
                local entries, active = {}, P.Active()
                for _, name in ipairs(P.List()) do
                    local n = name
                    if n ~= active then entries[#entries + 1] = { text = n, onClick = function() onPick(n) end } end
                end
                if #entries > 0 then createDropdownMenu(owner, entries) end
            end

            local pickDD = K.Dropdown(pickRow, 160, function(self)
                local entries, active = {}, P.Active()
                for _, name in ipairs(P.List()) do
                    local n = name
                    entries[#entries + 1] = { text = n, selected = n == active, onClick = function()
                        if n ~= P.Active() and P.Switch(n) then self:SetText(n) end
                    end }
                end
                createDropdownMenu(self, entries)
            end)
            local newBtn = K.Button(pickRow, "New", 79, 28, "primary", "icon-plus")
            newBtn:SetScript("OnClick", function()
                K.NameBox("New profile", P.FreeName("New profile"), "Create", function(name) return P.New(name) end)
            end)
            local copyBtn = K.Button(pickRow, "Copy", 64, 28)
            copyBtn:SetScript("OnClick", function(self)
                others(self, function(name)
                    K.AskBox("Copy profile", Addon.Tr("Copy the settings of %s over %s?"):format(name, P.Active()), "Copy", function() P.CopyFrom(name) end)
                end)
            end)
            local renameBtn = K.Button(pickRow, "Rename", 76, 28)
            renameBtn:SetScript("OnClick", function()
                local was = P.Active()
                K.NameBox("Rename profile", was, "Rename", function(name) return P.Rename(was, name) end)
            end)
            local deleteBtn = K.Button(pickRow, "Delete", 78, 28, "danger")
            deleteBtn:SetScript("OnClick", function(self)
                others(self, function(name)
                    K.AskBox("Delete profile", Addon.Tr("Delete the profile %s?"):format(name), "Delete", function() P.Delete(name) end)
                end)
            end)

            local exportBtn = K.Button(pickRow, "Export", 88, 28, nil, "icon-export")
            exportBtn:SetScript("OnClick", function() P.ShowExport() end)
            local importBtn = K.Button(pickRow, "Import", 88, 28, nil, "icon-import")
            importBtn:SetScript("OnClick", function() P.ShowImport() end)

            -- copying and deleting need a second profile to work on
            function refresh()
                pickDD:SetText(P.Active())
                local more = #P.List() > 1
                for _, b in ipairs({ copyBtn, deleteBtn }) do
                    b:SetEnabled(more)
                    b:SetAlpha(more and 1 or 0.4)
                end
            end
            P.Changed = refresh
            pickRow.flow = { pickDD, newBtn, renameBtn, copyBtn, deleteBtn, importBtn, exportBtn }
            for _, b in ipairs(pickRow.flow) do
                if b.label and b ~= pickDD then
                    b:SetWidth(math.max(b:GetWidth(), math.ceil(K.FullWidth(b.label)) + (b.glyph and 42 or 24)))
                end
            end
            local transfer = CreateFrame("Frame", nil, pickRow)
            transfer:SetSize(importBtn:GetWidth() + exportBtn:GetWidth() + 8, 28)
            importBtn:SetParent(transfer)
            exportBtn:SetParent(transfer)
            importBtn:SetPoint("LEFT")
            exportBtn:SetPoint("RIGHT")
            pickRow.flow = { pickDD, newBtn, renameBtn, copyBtn, deleteBtn, transfer }
            profCard:Add(pickRow, 28, 4)
            generalPage:HookScript("OnShow", function() refresh() gStack:Layout() end)
            refresh()
        end
        do
            local themeCard = gStack:Add(K.Card(generalPage, "Theme"))
            themeCard.wide = true
            local palette = CreateFrame("Frame")
            local tools = CreateFrame("Frame")
            local art = K.SwitchRow(tools, "Background art", function(v)
                DB.themeArt = v
                applyTheme(DB.theme)
            end)
            art:SetPoint("LEFT")
            art:SetWidth(275)
            art:SetValue(DB.themeArt == true)
            local classic = K.Button(tools, "WoW Classic", 136, 26)
            classic:SetPoint("RIGHT")
            local tiles = {}
            local function mark()
                for _, tile in ipairs(tiles) do
                    local selected = tile.key == DB.theme
                    tile.bd:Set(selected and "accent" or (tile.hot and "text" or "borderDim"), 1)
                    tile.tick:SetShown(selected)
                    tile.name:SetColorName((tile.hot or selected) and "white" or "text")
                end
                classic.fcOpen = DB.theme == "wow"
                classic:Paint(false)
                art:SetShown(THEMES[DB.theme] and THEMES[DB.theme].bg ~= nil)
            end
            local previous = Addon.OnThemePicked
            Addon.OnThemePicked = function()
                mark()
                if previous then previous() end
            end
            local function choose(key)
                if DB.theme == key then return end
                hideDropdown()
                applyTheme(key)
                Addon.OnThemePicked()
                if (key == "wow") ~= (Addon.Native == true) then
                    Addon.Print(Addon.Tr("Reload the UI to finish switching themes."))
                end
            end
            classic:SetScript("OnClick", function() choose("wow") end)
            local function swatch(key)
                local th = THEMES[key]
                local tile = CreateFrame("Button", nil, palette)
                tile.key = key
                tile:SetHeight(38)
                K.Surface(tile, "field", 1, "borderDim")
                local band = tile:CreateTexture(nil, "ARTWORK")
                band:SetPoint("TOPLEFT", 1, -1)
                band:SetPoint("BOTTOMLEFT", 1, 1)
                band:SetWidth(5)
                local light = tile:CreateTexture(nil, "BACKGROUND", nil, 2)
                light:SetPoint("TOPLEFT", 1, -1)
                light:SetPoint("BOTTOMRIGHT", -1, 1)
                local r,g,b = unpack(th.rgb)
                local u,v,w = unpack(th.rgb2 or th.rgb)
                band:SetColorTexture(1,1,1)
                light:SetColorTexture(1,1,1)
                if band.SetGradient and CreateColor then
                    band:SetGradient("VERTICAL", CreateColor(u,v,w,1), CreateColor(r,g,b,1))
                    light:SetGradient("HORIZONTAL", CreateColor(r,g,b,0.25), CreateColor(u,v,w,0.04))
                else
                    band:SetVertexColor(r,g,b)
                    light:SetVertexColor(r,g,b,0.13)
                end
                tile.name = K.T(tile,12,"text",nil,true)
                tile.name:SetPoint("LEFT",13,0)
                tile.name:SetPoint("RIGHT",-21,0)
                tile.name:SetWordWrap(true)
                tile.name:SetText(th.name)
                tile.tick = K.Glyph(tile,"icon-check",14,"accent")
                tile.tick:SetPoint("RIGHT",-5,0)
                tile:SetScript("OnClick", function() choose(key) end)
                tile:SetScript("OnEnter", function(self)
                    self.hot = true
                    self.bd:Set("text",1)
                    self.name:SetColorName("white")
                end)
                tile:SetScript("OnLeave", function(self) self.hot = nil mark() end)
                tiles[#tiles+1] = tile
            end
            local columns = 6
            local function arrange()
                local width = palette:GetWidth() or 0
                if width < 60 then return end
                local gap = 6
                for i, tile in ipairs(tiles) do
                    local col = (i-1)%columns
                    local left = math.floor((width+gap)*col/columns)
                    local right = math.floor((width+gap)*(col+1)/columns)
                    tile:ClearAllPoints()
                    tile:SetPoint("TOPLEFT", left, -math.floor((i-1)/columns)*44)
                    tile:SetWidth(math.max(1, right-left-gap))
                end
            end
            palette:SetScript("OnSizeChanged", arrange)
            generalPage:HookScript("OnShow", function()
                if #tiles == 0 then
                    for _, key in ipairs(THEME_ORDER) do if not THEMES[key].blizzard then swatch(key) end end
                end
                gStack:Layout()
                mark()
            end)
            themeCard:Add(palette, 126, 10)
            themeCard:Add(tools, 28, 6)
            local restack = themeCard.Restack
            function themeCard:Restack()
                local width = self:GetWidth()-32
                local target = 108
                for _, tile in ipairs(tiles) do
                    target = math.max(target, K.TextWidth(tile.name:GetText(),12)+42)
                end
                columns = width >= target*6 and 6 or 3
                local height = math.ceil(18/columns)*44-6
                self.items[1].h = height
                if palette:GetHeight() ~= height then palette:SetHeight(height) end
                restack(self)
                arrange()
            end
        end

        local windowCard = gStack:Add(K.Card(generalPage, "Window"))
        local scaleRow = CreateFrame("Frame")
        scaleDD = K.Dropdown(scaleRow, 150, nil)
        scaleDD:SetPoint("TOPLEFT", 0, -17)
        local scaleCap = K.Caption(scaleRow, "Scale")
        scaleCap:SetPoint("TOPLEFT", 0, 0)
        local scaleReset = K.Button(scaleRow, "Reset", 70, 28)
        scaleReset:SetPoint("LEFT", scaleDD, "RIGHT", 8, 0)
        scaleInfo = K.T(scaleRow, 12, "dim")
        scaleInfo:SetPoint("LEFT", scaleReset, "RIGHT", 12, 0)
        scaleInfo:SetPoint("RIGHT", 0, 0)
        scaleDD:SetScript("OnClick",function(self)
            local entries = {}
            for percent = 70,160,10 do
                local value = percent/100
                entries[#entries+1] = { text = percent.."%", selected = math.abs(DB.optionsScale-value)<0.001, onClick = function() setOptionsScale(value) end }
            end
            createDropdownMenu(self,entries)
        end)
        scaleReset:SetScript("OnClick",function() hideDropdown(); setOptionsScale(1) end)
        setOptionsScale(DB.optionsScale or 1)
        windowCard:Add(scaleRow, 45)
        local winRow = CreateFrame("Frame")
        local resetWindow = K.Button(winRow, "Reset window", 130, 28)
        resetWindow:SetPoint("LEFT", 0, 0)
        resetWindow:SetScript("OnClick",function()
            frame:ClearAllPoints(); frame:SetPoint("CENTER")
            frame:SetSize(LAYOUT.width,LAYOUT.height)
            DB.windowWidth,DB.windowHeight = LAYOUT.width,LAYOUT.height
            fittedW, fittedH = nil, nil
            frame.FitScreen()
        end)
        windowCard:Add(winRow, 28)
        controls.pixelPerfect = switch("Pixel-perfect scale (sharper text)", function(checked)
            DB.pixelPerfect = checked and true or false
            if frame.SetOptionsScale then frame.SetOptionsScale(DB.optionsScale or 1) else applyOptionsScale() end
        end)
        windowCard:Add(controls.pixelPerfect, 24)
        controls.pixelPerfect:SetChecked(DB.pixelPerfect == true)
        if frame.nativeChrome and frame.opacityRow and frame.scaleRow then
            local op = K.Slider(nil, "Window opacity", 30, 100, 5, function(v)
                DB.winAlpha = v / 100
                if frame.fcFade then frame.fcFade:Stop() end
                frame:SetAlpha(DB.winAlpha)
            end, function(v) return math.floor(v + 0.5) .. "%" end)
            op:SetValue(math.floor((DB.winAlpha or 1) * 100 + 0.5))
            windowCard:Add(op, 46, 6)
        end

        local fontCard = gStack:Add(K.Card(generalPage, "Interface font", "The font FojjiCore's windows use. Needs a /reload."))
        local uiFontDD = K.Dropdown(UIParent, 200, function(self)
            local entries = { { text = "Auto", selected = (DB.uiFont or "auto") == "auto",
                onClick = function() DB.uiFont = "auto"; self:SetText("Auto"); Addon.Print("Interface font changes after a /reload.") end } }
            for _, name in ipairs(getFonts()) do
                local n = name
                entries[#entries + 1] = { text = n, selected = DB.uiFont == n,
                    onClick = function() DB.uiFont = n; self:SetText(n); Addon.Print("Interface font changes after a /reload.") end }
            end
            createDropdownMenu(self, entries)
        end)
        uiFontDD:SetText((DB.uiFont and DB.uiFont ~= "auto") and DB.uiFont or "Auto")
        fontCard:Add(field("Font", uiFontDD), 45, 6)

        local miniCard = gStack:Add(K.Card(generalPage, "Minimap"))
        controls.minimap = switch("Show the minimap button", function(checked)
            DB.minimap.hide = not checked
            updateMinimapVisibility()
        end)
        miniCard:Add(controls.minimap, 24)
        controls.minimap:SetChecked(not DB.minimap.hide)
        gStack:Layout()
    end)

    if Addon.Levelling then
        local LV = Addon.Levelling
        local V = Addon.Vendor
        local QT = Addon.DJ and Addon.DJ.QuestTrack
        local lPage
        if Addon.Characters then
            local _, sub = tabbedPage("levelling", "Trackers", {
                { "trackerOptions", "Trackers" }, { "alts", "Characters" },
            })
            lPage = sub.views.trackerOptions
            Addon.Characters.Attach(sub.views.alts)
        else
            lPage = createPage("levelling","Trackers")
        end
        lazy(lPage, "Trackers page", function()
            local lGrid = K.Grid(lPage, -54, cardKit)
            local lRefresh = lGrid.refresh

            local function heading(title, panel)
                local row = lGrid:Section(title)
                local icon
                if panel and panel ~= "invite" and LV.PanelIcon then
                    icon = row:CreateTexture(nil, "ARTWORK")
                    icon:SetSize(16, 16)
                    LV.PanelIcon(icon, panel)
                else
                    icon = K.Glyph(row, panel and "icon-plus" or "icon-layout", 16, "accent")
                end
                icon:SetPoint("BOTTOMLEFT", 2, 8)
                row.t:ClearAllPoints()
                row.t:SetPoint("LEFT", icon, "RIGHT", 8, 0)
                return row
            end
            local function eyeOn(row, isShown, toggle, tip)
                local eye = K.Button(row, "", 28, 24, "ghost", "icon-eye")
                eye:SetPoint("BOTTOMRIGHT", -14, 5)
                local function paint() eye:SetKind(isShown() and "primary" or "ghost") end
                eye:SetScript("OnClick", function() toggle() C_Timer.After(0.05, paint) end)
                K.Tip(eye, tip)
                lRefresh[#lRefresh + 1] = paint
            end
            local function visibility(items, get, set, tip)
                local r = lGrid:Choice("Visibility", items, get, function(v) set(v) lGrid:Refresh() end, 176, tip)
                r.get = function() return get() ~= "never" end
                lGrid:Gate()
            end

            local win = heading("Tracker window")
            if LV.ShowMode then
                lGrid:Choice("Open tracker", { { "always", "Always" }, { "group", "In a group" }, { "manual", "Manually" } },
                    LV.ShowMode, function(v) LV.SetShowMode(v) lGrid:Refresh() end, 176, "Group XP, campfires and gold per hour share this window.")
                if LV.Toggle then eyeOn(win, LV.IsOpen, function() LV.Toggle("XP") end, "Show or hide the tracker window") end
            end
            if LV.RaidOn then lGrid:Toggle("Show in raids", LV.RaidOn, LV.SetRaid) end
            if V then
                lGrid:Column()
                lGrid:Toggle("Screenshot at max level", V.ShotOn, function(on) if on then FojjiCoreDB.capScreenshot = nil else FojjiCoreDB.capScreenshot = false end end)
            end

            if LV.SetXPShow then
                heading("Group XP", "XP")
                visibility({ { "level", "While levelling" }, { "never", "Never" } },
                    function() return LV.XPShow() and "level" or "never" end, function(v) LV.SetXPShow(v == "level") end,
                    "Show levels and XP for your group and guild.")
                lGrid:Toggle("XP per hour", LV.XPRateOn, LV.SetXPRate, "Shows your XP per hour and time to the next level.")
                lGrid:Toggle("Party only", function() return LV.On("levPartyOnly") end, function(v) LV.Set("levPartyOnly", v) end, "Hide guild members and stop sharing XP with your guild.")
                lGrid:Column()
                if LV.GuildAround then
                    lGrid:Choice("Guild list", { { false, "Highest levels" }, { true, "Near my level" } }, LV.GuildAround, LV.SetGuildAround, 176)
                end
                if LV.GuildMax then
                    lGrid:Choice("Guild members", { { 5, "Up to 5" }, { 10, "Up to 10" }, { 20, "Up to 20" }, { 30, "Up to 30" } }, LV.GuildMax, LV.SetGuildMax, 176)
                end
                if LV.SortMode then
                    lGrid:Choice("Sort by", { { "high", "Highest level first" }, { "low", "Lowest level first" }, { "name", "Name" } }, LV.SortMode, LV.SetSortMode, 176)
                end
            end

            if LV.SetCampWhen then
                heading("Campfires", "Camp")
                visibility({ { "always", "Always" }, { "level", "While levelling" }, { "never", "Never" } },
                    LV.CampWhen, LV.SetCampWhen, "Track campfire buffs, cooldowns and items for your group.")
                lGrid:Column()
                lGrid:Toggle("Separate panel while levelling", LV.CampOutOn, LV.SetCampOut, "Show campfires beside the tracker window. When off, use the flame button in the title bar.")
            end

            local GR = Addon.GoldRate
            if GR and GR.SetMode and not (Addon.DJ and Addon.DJ.off) then
                local gold = heading("Gold per hour", "Gph")
                visibility({ { "always", "Always" }, { "cap", "At max level" }, { "never", "Never" } },
                    GR.Mode, GR.SetMode, "Show gold earned per hour in the tracker window.")
                if LV.ToggleGold then eyeOn(gold, LV.GoldShown, LV.ToggleGold, "Show or hide gold per hour") end
                lGrid:Toggle("Keep totals between logins", function() return Addon.DJ:Option("goldKeep") and true or false end,
                    function(on) Addon.DJ:SetOption("goldKeep", on and true or false) end)
                lGrid:Button("Session totals", "Reset", function() GR.Reset() end, 176, nil, "icon-reset")
                lGrid:Column()
                lGrid:Toggle("Include vendor value of loot", GR.VendorOn, function(on) GR.SetItems("goldVendor", on) end)
                if Addon.Auctions then
                    lGrid:Toggle("Use auction prices for loot", GR.AHOn, function(on) GR.SetItems("goldAH", on) end,
                        "Uses your last auction scan. Items without a price use vendor value if enabled.")
                end
            end

            if V then
                heading("Group invites", "invite")
                -- rows that stand down while Raid Management's invites are in charge
                local groupRows = {}
                local function lockRows()
                    local on = V.UseRaidInvites and V.UseRaidInvites() and true or false
                    for _, r in ipairs(groupRows) do
                        r:SetAlpha(on and 0.35 or 1)
                        if not r.block then
                            r.block = CreateFrame("Button", nil, r)
                            r.block:SetAllPoints()
                            r.block:SetFrameLevel(r:GetFrameLevel() + 20)
                        end
                        r.block:SetShown(on)
                    end
                end
                if Addon.RaidLead and V.SetUseRaidInvites then
                    lGrid:Toggle("Use Raid Management for invites", V.UseRaidInvites, function(on)
                        V.SetUseRaidInvites(on)
                        lockRows()
                    end, "Raid Management handles whispers and invite requests.")
                end
                groupRows[#groupRows + 1] = lGrid:Toggle("Auto-accept invites from guild members", V.GuildInviteOn, function(on) FojjiCoreDB.guildAccept = on and true or nil end)
                lGrid:Toggle("Show invite and disband button", V.PartyOn, V.SetParty)
                lGrid:Input("Invite list", function() return FojjiCoreDB.partyNames end, function(v) V.SetPartyNames(v) end, 220)
                if V.SetKeyword then
                    lGrid:Column()
                    groupRows[#groupRows + 1] = lGrid:Toggle("Invite by whisper", V.KeywordOn, V.SetKeyword)
                    groupRows[#groupRows + 1] = lGrid:Input("Keywords", V.KeywordWords, function(v) V.SetKeywordWords(v) end, 180)
                    groupRows[#groupRows + 1] = lGrid:Toggle("Guild members only", V.KeywordGuildOnly, V.SetKeywordGuildOnly)
                end
                lRefresh[#lRefresh + 1] = lockRows
            end
            lPage:HookScript("OnShow", function() lGrid:Refresh() end)
        end)
    end

    local qolPage = createPage("qol","Tweaks")
    local qolUI
    qolPage:HookScript("OnShow", function()
        if not qolUI and Addon.QoLPage then
            local ok, res = pcall(Addon.QoLPage.Build, qolPage, { Scroll = createScrollFrame, fonts = getFonts, db = DB, skip = "games" })
            if ok then qolUI = res else Addon.Print("Tweaks page failed to build: " .. tostring(res)) end
        end
        if qolUI then qolUI.Refresh() end
    end)

    -- the minigames: play any of them, and their settings
    local gamesPage = createPage("games","Games")
    local gamesUI
    gamesPage:HookScript("OnShow", function()
        if not gamesUI and Addon.QoLPage then
            local ok, res = pcall(Addon.QoLPage.Build, gamesPage, { Scroll = createScrollFrame, fonts = getFonts, db = DB, only = "games" })
            if ok then gamesUI = res else Addon.Print("Games page failed to build: " .. tostring(res)) end
        end
        if gamesUI then gamesUI.Refresh() end
    end)

    local function fitSelectors(card)
        local restack = card.Restack
        function card:Restack()
            for _, item in ipairs(self.items) do
                local widget = item.w.widget or item.w
                if widget.arrow and widget.label and widget.SetMenuOpen then
                    local label = widget.label
                    label:SetWordWrap(true)
                    label:SetNonSpaceWrap(true)
                    local base = item.w == widget and 32 or 28
                    local h = math.max(base, math.ceil(label:GetStringHeight() or 0) + 10)
                    item.h = h + (item.w == widget and 0 or 17)
                    widget:SetHeight(h)
                    item.w:SetHeight(item.h)
                end
            end
            restack(self)
        end
    end

    local ttsPage = createPage("tts","Audio & Voices")
    lazy(ttsPage, "Audio & Voices page", function()
        local page = ttsPage
        local stack = K.CardStack(page, -54, cardKit)
        local dialog = FojjiCore.TTSUsesDialog and FojjiCore.TTSUsesDialog()
        local top = stack:Add(K.Card(page, "Voice alerts"))
        top.wide = true
        local speaker = K.Glyph(top, "icon-speaker", 18, "accent")
        speaker:SetPoint("TOPLEFT", 16, -15)
        top.title:SetPoint("TOPLEFT", 42, -16)
        local enable = K.Switch(top, function(on)
            DB.disableTTS = not on
            updateVoiceText()
        end)
        enable:SetPoint("TOPRIGHT", -16, -14)
        top.title:SetPoint("RIGHT", enable, "LEFT", -12, 0)
        local selectVoice = dropdown(function(self)
            if Addon.OptionsMenu.IsOpen(self) then hideDropdown() else openVoiceMenu(self) end
        end)
        controls.voice = selectVoice
        top:Add(selectVoice, 32, 10)
        fitSelectors(top)
        local footer = CreateFrame("Frame")
        local packsLink = K.Button(footer, "Get voice packs", 158, 26, nil, "icon-link")
        packsLink:SetPoint("RIGHT")
        packsLink:SetScript("OnClick", function()
            K.CopyBox("FojjiCore - Voice Packs", "https://www.curseforge.com/wow/addons/fojjicore-voicepacks", "Press Ctrl+C, then paste it in your browser.")
        end)
        local status = K.T(footer, 12, "dim")
        status:SetPoint("LEFT")
        status:SetPoint("RIGHT", packsLink, "LEFT", -12, 0)
        status:SetWordWrap(true)
        top:Add(footer, 30, 6)

        local playback = stack:Add(K.Card(page, "Playback"))
        local test = stack:Add(K.Card(page, "Test voice"))
        playback.col, test.col = 1, 2
        local syncing
        local function channel()
            local key = DB.ttsSoundChannel == "Sound Effects" and "SFX" or DB.ttsSoundChannel
            for _, c in ipairs(SOUND_CHANNELS) do if c.value == key then return c end end
            return SOUND_CHANNELS[1]
        end
        local function volumeCVar()
            if DB.ttsVoiceType == "custom" then return channel().cvar end
            if dialog then return "Sound_DialogVolume" end
        end
        local function volumeValue()
            local key = volumeCVar()
            if key then return (tonumber(GetCVar(key)) or 1) * 100 end
            return DB.ttsVolume or 100
        end
        local dialogue = switch("Enable dialogue", function(on)
            if FojjiCore.SetDialogueEnabled then FojjiCore.SetDialogueEnabled(on)
            else SetCVar("Sound_EnableDialog", on and "1" or "0") end
            updateVoiceText()
        end)
        playback:Add(dialogue, 24, 10)
        controls.soundChannel = dropdown(function(self)
            if Addon.OptionsMenu.IsOpen(self) then hideDropdown() else openSoundChannelMenu(self) end
        end)
        local channelRow = field("Sound channel", controls.soundChannel)
        playback:Add(channelRow, 45, 12)
        local volume = K.Slider(UIParent, "Volume", 0, 100, 1, function(value)
            if syncing then return end
            local key = volumeCVar()
            local v = math.floor(value + 0.5)
            if key then SetCVar(key, v / 100) else DB.ttsVolume = v end
            if DB.ttsVoiceType ~= "custom" then applyTTSSettings() end
        end, function(v) return math.floor(v + 0.5) .. "%" end)
        K.Tip(volume, "Volume", "Voice packs use the game's volume for the selected channel.")
        playback:Add(volume, 46, 8)
        controls.rate = K.Slider(UIParent, "Speech rate", -10, 10, 0.1, function(v)
            if syncing then return end
            DB.ttsRate = math.floor(v * 10 + 0.5) / 10
            applyTTSSettings()
        end, function(v) return string.format("%.1f", v) end)
        playback:Add(controls.rate, 46, 8)
        local sample
        local phrase = dropdown(function(self)
            if Addon.OptionsMenu.IsOpen(self) then hideDropdown() return end
            local function option(value)
                return { text = value or "Random line", selected = sample == value, onClick = function()
                    sample = value
                    self:SetText(value or "Random line")
                end }
            end
            local entries = { option(nil) }
            for _, line in ipairs(TEST_PHRASES) do entries[#entries + 1] = option(line) end
            createDropdownMenu(self, entries)
        end)
        phrase:SetText("Random line")
        test:Add(field("Test line", phrase), 45, 14)
        local actions = CreateFrame("Frame")
        controls.testButton = K.Button(actions, "Play test line", 154, 30, "primary", "icon-play")
        controls.testButton:SetPoint("LEFT")
        controls.testButton:SetScript("OnClick", function()
            if not DB.disableTTS then FojjiCore:Speak(sample or TEST_PHRASES[math.random(#TEST_PHRASES)]) end
        end)
        test:Add(actions, 30, 12)
        local info = note("")
        test:Add(info, 34, 6)
        local muted = { SFX = "Sound_EnableSFX", Music = "Sound_EnableMusic", Ambience = "Sound_EnableAmbience", Dialog = "Sound_EnableDialog" }
        local function refresh()
            if syncing then return end
            local pack = DB.ttsVoiceType == "custom"
            local random = DB.ttsRandomFavorites
            local fav = getFavoriteVoiceCount()
            local output = pack and channel().value or (dialog and "Dialog")
            local off = output and muted[output] and GetCVar(muted[output]) == "0"
            local temporary = not pack and dialog and FojjiCore.DialogueEnabled ~= nil
            if output == "Dialog" and FojjiCore.DialogueEnabled then off = not FojjiCore.DialogueEnabled() end
            local missing = pack and not random and not (FojjiCore.voicePacks and FojjiCore.voicePacks[DB.ttsVoicePack])
            local warning
            if DB.disableTTS then warning = "Voice alerts are off."
            elseif random and fav == 0 then warning = "Star a voice pack to use Random Favourites."
            elseif missing then warning = "The selected voice pack is unavailable."
            elseif GetCVar("Sound_EnableAllSound") == "0" or tonumber(GetCVar("Sound_MasterVolume")) == 0 then warning = "Game sound is muted."
            elseif (off and not temporary) or volumeValue() == 0 then warning = Addon.Tr("%s is muted."):format(Addon.Tr(output and getSoundChannelName(output) or "Voice")) end
            enable:SetValue(not DB.disableTTS)
            selectVoice:SetText(random and "Random Favourites" or (pack and DB.ttsVoicePack) or getSystemVoiceName(DB.ttsVoiceID))
            status:SetText((pack and "Voice pack" or "System voice") .. "    •    " .. fav .. (fav == 1 and " favourite" or " favourites"))
            volume.label:SetText(pack and "Channel volume" or (dialog and "Dialogue volume" or "Volume"))
            playback.title:SetText(pack and "Voice pack playback" or (dialog and "Dialogue" or "System voice"))
            channelRow:SetShown(pack)
            controls.soundChannel:SetText(channel().text)
            dialogue:SetShown(not pack and dialog and true or false)
            if not pack and dialog then dialogue:SetChecked(not off) end
            controls.rate:SetShown(not pack)
            syncing = true
            volume:SetValue(volumeValue())
            controls.rate:SetValue(DB.ttsRate or 0)
            syncing = false
            controls.testButton:SetEnabled(not DB.disableTTS)
            controls.testButton:SetAlpha(DB.disableTTS and 0.4 or 1)
            info.t:SetColorName(warning and "warning" or "dim")
            info.t:SetText(warning or (temporary and off and "Voice alerts briefly enable dialogue.")
                or (output and Addon.Tr("Plays through %s."):format(Addon.Tr(getSoundChannelName(output))) or "Uses the system voice."))
            stack:Layout()
        end
        controls.refreshAudio, controls.channelVolumeSync = refresh, refresh
        page:HookScript("OnShow", refresh)
        page:RegisterEvent("CVAR_UPDATE")
        local pending
        local function syncSound()
            pending = nil
            if page:IsVisible() then refresh() end
        end
        page:SetScript("OnEvent", function(self, _, name)
            if not pending and self:IsVisible() and type(name) == "string" and name:lower():match("^sound_") then
                pending = true
                C_Timer.After(0, syncSound)
            end
        end)
    end)

    local fontPage = createPage("font","Aura Fonts")
    lazy(fontPage, "Aura Fonts page", function()
        local stack = K.CardStack(fontPage, -54, cardKit)
        local card = stack:Add(K.Card(fontPage, "Font preview"))
        local packs = stack:Add(K.Card(fontPage, "Installed packs"))
        card.col, packs.col = 1, 2
        local sample = CreateFrame("Frame")
        K.Surface(sample, "frame", 1, "borderDim")
        local icon = K.Icon(sample, 50)
        icon:SetPoint("LEFT", 14, 0)
        icon:SetIcon("Interface\\Icons\\Spell_Frost_FrostBolt02")
        local stacks = K.T(icon, 16, "white", "RIGHT", true)
        stacks:SetPoint("BOTTOMRIGHT", -4, 4)
        stacks:SetText("3")
        local time = K.T(sample, 18, "white", "RIGHT", true)
        time:SetPoint("TOPRIGHT", -16, -18)
        time:SetText("1.8s")
        local spell = K.T(sample, 18, "white", "LEFT", true)
        spell:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -6)
        spell:SetPoint("RIGHT", time, "LEFT", -8, 0)
        spell:SetText("Frostbolt")
        local bar = K.solid(sample:CreateTexture(nil, "BACKGROUND", nil, 2), "border", 1)
        bar:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 14, 6)
        bar:SetPoint("RIGHT", -16, 0)
        bar:SetHeight(7)
        local fill = K.solid(sample:CreateTexture(nil, "ARTWORK"), "accent", 1)
        fill:SetPoint("TOPLEFT", bar)
        fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOM", 0, 0)
        card:Add(sample, 78, 16)
        controls.font = dropdown(function(self)
            if Addon.OptionsMenu.IsOpen(self) then hideDropdown() else openFontMenu(self) end
        end)
        card:Add(field("Font", controls.font), 45, 12)
        controls.fontTarget = dropdown(function(self)
            if Addon.OptionsMenu.IsOpen(self) then hideDropdown() else openFontTargetMenu(self) end
        end)
        card:Add(field("Apply to", controls.fontTarget), 45, 16)
        fitSelectors(card)
        local action = CreateFrame("Frame")
        local apply = K.Button(action, "Apply font", 136, 30, "primary")
        controls.applyFont = apply
        apply:SetPoint("LEFT")
        local hint = K.T(action, 12, "dim")
        hint:SetPoint("LEFT", apply, "RIGHT", 12, 0)
        hint:SetPoint("RIGHT")
        hint:SetWordWrap(true)
        hint:SetText("Requires a UI reload.")
        card:Add(action, 32, 10)

        local groups, rows, expanded, query = {}, {}, {}, ""
        local foldedSearch = {}
        local render
        local search = K.Search(UIParent, 200, function(value)
            query = value:lower():match("^%s*(.-)%s*$")
            foldedSearch = {}
            if render then render() end
        end)
        search.hint:SetText("Search packs or fonts")
        packs:Add(search, 28, 10)
        local list = CreateFrame("Frame")
        packs:Add(list, 20, 4)
        local listItem = packs.items[#packs.items]
        local empty = K.T(list, 12, "dim")
        empty:SetPoint("TOPLEFT", 0, -4)
        local function rowClick(self)
            if self.pack then
                DB.fontTarget = self.pack
                controls.previewFont()
            elseif self.group then
                if query ~= "" then foldedSearch[self.group] = self.open
                else expanded[self.group] = not self.open end
                render()
            end
        end
        local function newRow()
            local r = CreateFrame("Button", nil, list)
            r.tint = K.solid(r:CreateTexture(nil, "BACKGROUND"), "accent", 0.12)
            r.tint:SetAllPoints()
            local hover = K.solid(r:CreateTexture(nil, "HIGHLIGHT"), "text", 0.07)
            hover:SetAllPoints()
            r.title = K.T(r, 12, "text")
            r.title:SetWordWrap(true)
            r.count = K.T(r, 12, "accent", "RIGHT")
            r.count:SetPoint("RIGHT", -10, 0)
            r.arrow = K.Glyph(r, "icon-chevron-right", 12, "accent")
            r.arrow:SetPoint("LEFT", 8, 0)
            r.check = K.Glyph(r, "icon-check", 14, "accent")
            r.check:SetPoint("RIGHT", -10, 0)
            r:SetScript("OnClick", rowClick)
            return r
        end
        local function paintRow(r)
            local selected = r.pack == DB.fontTarget
            r.check:SetShown(selected)
            r.tint:SetShown(r.group ~= nil or selected)
            r.title:SetColorName(selected and "accent" or (r.group and "white" or "text"))
        end
        local used, y
        local function addRow(name, group, n, open)
            used = used + 1
            local r = rows[used] or newRow()
            rows[used] = r
            r.group, r.pack, r.open = group, nil, open
            if not group then r.pack = name end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, -y)
            r:SetPoint("RIGHT")
            r.title:ClearAllPoints()
            r.title:SetPoint("LEFT", group and 28 or 12, 0)
            r.title:SetPoint("RIGHT", group and -80 or -32, 0)
            r.title:SetText(name)
            r.count:SetText(n and (n .. (n == 1 and " pack" or " packs")) or "")
            r.arrow:SetShown(group ~= nil)
            if group then r.arrow:SetTexture(K.TEX .. (open and "icon-chevron-down" or "icon-chevron-right")) end
            paintRow(r)
            r:Show()
            local h = math.max(group and 32 or 26, math.ceil(r.title:GetStringHeight() or 0) + 10)
            r:SetHeight(h)
            y = y + h + 2
        end
        render = function()
            used, y = 0, 0
            for _, g in ipairs(groups) do
                local all = query == "" or g.key:find(query, 1, true)
                local n = 0
                for _, item in ipairs(g.items) do
                    item.match = all or item.key:find(query, 1, true)
                    if item.match then n = n + 1 end
                end
                if n > 0 then
                    local open = expanded[g.name]
                    if open == nil then open = n <= 5 end
                    if query ~= "" then open = not foldedSearch[g.name] end
                    addRow(g.name, g.name, n, open)
                    if open then
                        for _, item in ipairs(g.items) do if item.match then addRow(item.name) end end
                    end
                end
            end
            for i = used + 1, #rows do rows[i]:Hide() end
            empty:SetText(#groups == 0 and "No compatible packs installed." or "No matching packs.")
            empty:SetShown(used == 0)
            listItem.h = math.max(22, y)
            list:SetHeight(listItem.h)
            stack:Layout()
        end
        local listWidth
        list:HookScript("OnSizeChanged", function(self, width)
            width = width or self:GetWidth()
            if width > 0 and width ~= listWidth then
                listWidth = width
                if fontPage:IsVisible() then render() end
            end
        end)
        local pending
        local function cancel()
            pending = nil
            apply.label:SetText("Apply font")
            apply:SetKind("primary")
        end
        controls.previewFont = function()
            cancel()
            controls.font:SetText(DB.fontName)
            controls.fontTarget:SetText(DB.fontTarget == "ALL" and "All packs" or DB.fontTarget)
            local path = SharedMedia:Fetch("font", DB.fontName, true)
            K.Type(spell, 18, 0.8, path)
            K.Type(time, 18, 0.8, path)
            K.Type(stacks, 16, 0.9, path, "OUTLINE")
            for i = 1, used or 0 do paintRow(rows[i]) end
            stack:Layout()
        end
        local function refresh()
            groups = {}
            local byFont = {}
            for _, name in ipairs(getInstalledFontPatchGroups()) do
                local font = FojjiCore.GetGroupFont and FojjiCore:GetGroupFont(name) or "Unspecified"
                local g = byFont[font]
                if not g then
                    g = { name = font, key = font:lower(), items = {} }
                    byFont[font] = g
                    groups[#groups + 1] = g
                end
                g.items[#g.items + 1] = { name = name, key = name:lower() }
            end
            table.sort(groups, function(a, b)
                if #a.items ~= #b.items then return #a.items > #b.items end
                return a.name < b.name
            end)
            for _, g in ipairs(groups) do table.sort(g.items, function(a, b) return a.key < b.key end) end
            apply:SetEnabled(#groups > 0)
            apply:SetAlpha(#groups > 0 and 1 or 0.45)
            controls.previewFont()
            render()
        end
        apply:SetScript("OnClick", function()
            if #groups == 0 then return end
            if not pending or pending.font ~= DB.fontName or pending.target ~= DB.fontTarget then
                local request = { font = DB.fontName, target = DB.fontTarget }
                pending = request
                apply.label:SetText("Confirm font")
                apply:SetKind("danger")
                C_Timer.After(5, function() if pending == request then cancel() end end)
                return
            end
            cancel()
            if DB.fontTarget == "ALL" then FojjiCore:PatchFontForAll(DB.fontName)
            else FojjiCore:PatchFontForGroup(DB.fontTarget, DB.fontName) end
            refresh()
        end)
        fontPage:HookScript("OnShow", refresh)
        fontPage:HookScript("OnHide", cancel)
        stack:Layout()
    end)

    local scalePage
    if FojjiCore.SetGroupScale then
        scalePage = createPage("scale","Aura Scale")
        lazy(scalePage, "Aura Scale page", function()
            local sStack = K.CardStack(scalePage, -54, cardKit)
            local function num(v)
                return (string.format("%.2f", tonumber(v) or 1):gsub("0+$", ""):gsub("%.$", ".0"))
            end
            local refreshScale

            local quick = sStack:Add(K.Card(scalePage, "Scale for your screen"))
            quick.col = 1
            local function screenHeight()
                if GetPhysicalScreenSize then
                    local _, h = GetPhysicalScreenSize()
                    if tonumber(h) and tonumber(h) > 0 then return tonumber(h) end
                end
                local res = GetCVar and (GetCVar("gxFullscreenResolution") or GetCVar("gxWindowedResolution"))
                local h = res and tonumber(res:match("%d+x(%d+)"))
                return h or 1080
            end
            local quickRow = CreateFrame("Frame")
            local hiRes = K.Button(quickRow, "1440p / 4K  -  1.2", 170, 28)
            hiRes:SetPoint("LEFT", 0, 0)
            local loRes = K.Button(quickRow, "1080p  -  1.0", 150, 28)
            loRes:SetPoint("LEFT", hiRes, "RIGHT", 8, 0)
            local suggest = K.T(UIParent, 12, "dim")
            hiRes:SetScript("OnClick", function() DB.auraScale = 1.2; FojjiCore:SetScaleForAll(1.2); refreshScale() end)
            loRes:SetScript("OnClick", function() DB.auraScale = 1; FojjiCore:SetScaleForAll(1); refreshScale() end)
            K.Tip(hiRes, "1440p / 4K", "Sets every installed Fojji ForeverAuras pack to scale 1.2. Class UIs and raid packs follow when \"Match anchor scale\" is on.")
            K.Tip(loRes, "1080p", "Sets every installed Fojji ForeverAuras pack to scale 1.0. Class UIs and raid packs follow when \"Match anchor scale\" is on.")
            quickRow.flow = { hiRes, loRes }
            quick:Add(quickRow, 28, 8)
            local suggestRow = CreateFrame("Frame")
            suggest:SetParent(suggestRow); suggest:ClearAllPoints(); suggest:SetPoint("LEFT", 0, 0)
            quick:Add(suggestRow, 16, 6)

            if FojjiCore.SyncAnchorSizes then
                local anchorCard = sStack:Add(K.Card(scalePage, "Anchors"))
                anchorCard.col = 1
                controls.anchorSizeSync = switch("Match anchor size", function(v)
                    DB.anchorSizeSync = v and true or false
                    DB.anchorAutoFit = v and true or false
                    if v then FojjiCore:SyncAnchorSizes() end
                end)
                K.Tip(controls.anchorSizeSync, "Match anchor size", "Icons and bars match the anchor they sit on.")
                anchorCard:Add(controls.anchorSizeSync, 28, 8)
                controls.anchorScaleSync = switch("Match anchor scale", function(v)
                    DB.anchorScaleSync = v and true or false
                    if v then FojjiCore:SyncAnchorSizes() end
                end)
                K.Tip(controls.anchorScaleSync, "Match anchor scale", "Resizing anchors also resizes the attached class and raid auras.")
                anchorCard:Add(controls.anchorScaleSync, 28, 8)
                local syncRow = CreateFrame("Frame")
                local syncNow = K.Button(syncRow, "Sync aura sizes", 170, 28)
                syncNow:SetPoint("LEFT", 0, 0)
                syncNow:SetScript("OnClick", function()
                    if FojjiCore:SyncAnchorSizes(true, true) == 0 then
                        Addon.Print("Aura sizes already match your anchors.")
                    else
                        Addon.Print("Aura sizes matched to your anchors.")
                    end
                end)
                K.Tip(syncNow, "Sync aura sizes", "Match all auras to their anchors.")
                anchorCard:Add(syncRow, 28)
                local layout = FojjiCore.RaidPacks
                local posRow, classPos, raidPos
                if layout and layout.EnterLayout and layout.HasAnchors then
                    posRow = CreateFrame("Frame")
                    local caption = CreateFrame("Frame", nil, posRow)
                    caption:SetSize(122, 28)
                    local icon = K.Glyph(caption, "icon-layout", 16, "dim")
                    icon:SetPoint("LEFT")
                    local title = K.T(caption, 12, "text")
                    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
                    title:SetText("Edit positions")
                    classPos = K.Button(posRow, "Class UI", 104, 28)
                    raidPos = K.Button(posRow, "Raid packs", 104, 28)
                    K.Tip(classPos, "Edit class positions")
                    K.Tip(raidPos, "Edit raid positions")
                    classPos:SetScript("OnClick", function() layout:EnterLayout(nil, "class", "scale") end)
                    raidPos:SetScript("OnClick", function()
                        local packs = layout:GetPacks()
                        if packs[1] then layout:EnterLayout(packs[1].key, "raid", "scale") end
                    end)
                    posRow.flow = { caption, classPos, raidPos }
                    anchorCard:Add(posRow, 28)
                end
                scalePage:HookScript("OnShow", function()
                    controls.anchorSizeSync:SetChecked(DB.anchorSizeSync ~= false)
                    controls.anchorScaleSync:SetChecked(DB.anchorScaleSync == true)
                    if posRow then
                        local class = layout:HasAnchors("class")
                        local raid = layout:HasAnchors("raid") and #layout:GetPacks() > 0
                        classPos:SetShown(class)
                        raidPos:SetShown(raid)
                        posRow:SetShown(class or raid)
                        anchorCard:Restack()
                        sStack:Layout()
                    end
                end)
            end

            local scaleCard = sStack:Add(K.Card(scalePage, "Pack scale"))
            scaleCard.col = 1
            controls.auraScale = K.Slider(UIParent, "Scale", FojjiCore.SCALE_MIN, FojjiCore.SCALE_MAX, 0.01, function(value)
                DB.auraScale = math.floor(value*100+0.5)/100
            end, num)
            scaleCard:Add(controls.auraScale, 46, 12)
            local function targetText()
                return DB.scaleTarget == "ALL" and "All installed packs" or DB.scaleTarget
            end
            controls.scaleTarget = dropdown(function(self)
                if Addon.OptionsMenu.IsOpen(self) then hideDropdown() return end
                local entries = {
                    { text = "All installed packs", selected = DB.scaleTarget == "ALL", onClick = function()
                        DB.scaleTarget = "ALL"
                        controls.scaleTarget.text:SetText(targetText())
                        sStack:Layout()
                    end },
                }
                for _,groupName in ipairs(FojjiCore:GetInstalledPackGroups()) do
                    entries[#entries+1] = { text = groupName.."  |cff8a8f98"..num(FojjiCore:GetGroupScale(groupName)).."|r", selected = DB.scaleTarget == groupName, onClick = function()
                        DB.scaleTarget = groupName
                        controls.scaleTarget.text:SetText(targetText())
                        DB.auraScale = FojjiCore:GetGroupScale(groupName) or 1
                        controls.auraScale:SetValue(DB.auraScale)
                        sStack:Layout()
                    end }
                end
                createDropdownMenu(self,entries)
            end)
            scaleCard:Add(field("Apply to", controls.scaleTarget), 45, 14)
            fitSelectors(scaleCard)
            local scaleRow = CreateFrame("Frame")
            local applyScale = K.Button(scaleRow, "Apply scale", 130, 28, "primary")
            applyScale:SetPoint("LEFT", 0, 0)
            scaleCard:Add(scaleRow, 28, 10)
            local listCard = sStack:Add(K.Card(scalePage, "Installed packs"))
            listCard.col = 2
            local listHolder = CreateFrame("Frame")
            listHolder.rows = {}
            listCard:Add(listHolder, 20, 4)

            refreshScale = function()
                if DB.scaleTarget ~= "ALL" then
                    local ok = false
                    for _, g in ipairs(FojjiCore:GetInstalledPackGroups()) do if g == DB.scaleTarget then ok = true end end
                    if not ok then DB.scaleTarget = "ALL" end
                end
                controls.scaleTarget.text:SetText(targetText())
                controls.auraScale:SetValue(DB.auraScale or 1)
                local h = screenHeight()
                suggest:SetText("Your screen: "..h.."p  -  suggested "..(h >= 1440 and "1.2" or "1.0"))
                local list = FojjiCore:GetInstalledPackGroups()
                for i, groupName in ipairs(list) do
                    local row = listHolder.rows[i]
                    if not row then
                        row = CreateFrame("Frame", nil, listHolder)
                        row:SetHeight(20)
                        row.name = K.T(row, 12, "text")
                        row.name:SetPoint("LEFT", 0, 0)
                        row.name:SetPoint("RIGHT", -60, 0)
                        row.name:SetJustifyH("LEFT")
                        row.value = K.T(row, 12, "white", "RIGHT")
                        row.value:SetPoint("RIGHT", 0, 0)
                        row.value:SetWidth(56)
                        listHolder.rows[i] = row
                    end
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
                    row:SetPoint("RIGHT", 0, 0)
                    row.name:SetText(groupName)
                    row.value:SetText(num(FojjiCore:GetGroupScale(groupName)))
                    row:Show()
                end
                for i = #list + 1, #listHolder.rows do listHolder.rows[i]:Hide() end
                if not listHolder.empty then
                    listHolder.empty = K.T(listHolder, 12, "dim")
                    listHolder.empty:SetPoint("TOPLEFT", 0, 0)
                    listHolder.empty:SetText("No Fojji ForeverAuras packs installed.")
                end
                listHolder.empty:SetShown(#list == 0)
                local height = math.max(20, #list * 20)
                listHolder:SetHeight(height)
                for _, it in ipairs(listCard.items) do if it.w == listHolder then it.h = height end end
                sStack:Layout()
            end
            applyScale:SetScript("OnClick", function()
                if DB.scaleTarget == "ALL" then
                    FojjiCore:SetScaleForAll(DB.auraScale or 1)
                else
                    FojjiCore:SetGroupScale(DB.scaleTarget, DB.auraScale or 1)
                end
                refreshScale()
            end)
            scalePage:HookScript("OnShow", refreshScale)
        end)
    end

    local aboutPage = createPage("about","About")

    lazy(aboutPage, "About page", function()
        local aStack = K.CardStack(aboutPage, -54, cardKit)
        local idCard = aStack:Add(K.Card(aboutPage, "FojjiCore"))
        local idRow = CreateFrame("Frame")
        local aboutLogo = idRow:CreateTexture(nil,"ARTWORK")
        aboutLogo:SetSize(64,64)
        aboutLogo:SetPoint("LEFT",0,0)
        aboutLogo:SetTexture(ICON)
        local interfaceVersion = select(4,GetBuildInfo())
        local aboutTitle = K.T(idRow, 18, "white")
        aboutTitle:SetPoint("TOPLEFT", aboutLogo, "TOPRIGHT", 16, -6)
        aboutTitle:SetText(Addon.BrandName())
        idRow:SetScript("OnShow", function() aboutTitle:SetText(Addon.BrandName()) end)
        local info = K.T(idRow, 12, "dim")
        info:SetPoint("TOPLEFT", aboutTitle, "BOTTOMLEFT", 0, -8)
        info:SetText("Version  |cffffffff"..(FojjiCore_Version or "Unknown").."|r      Interface  |cffffffff"..tostring(interfaceVersion or "Unknown").."|r")
        idCard:Add(idRow, 64, 6)

        local thanksCard = aStack:Add(K.Card(aboutPage, "Thanks"))
        thanksCard.wide = true
        local THANKS = {
            { "Design inspiration", "|cffffffffEllesmereUI|r, for showing how good an addon can look." },
            { "Dungeon maps", "|cffffffffSantiago Reyes|r (@SR433_20 on X), who drew the original dungeon maps." },
            { "Minimap herbs & ore", "|cffffffffKrelock|r, whose NodeSight first found that the minimap's tracking dots can be read." },
            { "Boat and zeppelin times", "|cffffffffNauticusClassic|r (MIT licence), whose timings of each ship's round trip the boat and zeppelin times are worked out from." },
            { "Quest & loot data", "|cffffffffThe Questie team|r, whose QuestieDB gives the quest starters, drop sources, quest XP and boss loot." },
            { "Chess pieces", "|cffffffffColin M.L. Burnett|r, whose \"cburnett\" piece set (BSD licence) the chess board uses." },
            { "Daily Word list", "|cffffffffKevin Atkinson|r's SCOWL / Hunspell en_US dictionary, where Daily Word's guessable words come from." },
            { "Chess engine", "|cffffffffChess Craft|r and its contributors, whose engine (MIT licence) the chess bosses think with." },
            { "Skyborne leylines", "|cfffffffftr0tsky|r, whose Skyborne Leyline & Convergence Marker (MIT licence) gives the leyline and convergence spots." },
            { "The team", "|cff8788eeJazminite|r, |cffffffffEnoriya|r, |cffc41e3aLedski|r, |cff0070ddMyri|r and |cffc69b6dSnickels|r" },
        }
        for i, t in ipairs(THANKS) do
            local row = CreateFrame("Frame")
            local head = K.T(row, 13, "text")
            head:SetPoint("TOPLEFT", 0, 0)
            head:SetText(t[1])
            local body = K.T(row, 12, "dim")
            body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
            body:SetPoint("RIGHT", row, "RIGHT", 0, 0)
            body:SetJustifyH("LEFT")
            body:SetWordWrap(true)
            body:SetText(t[2])
            thanksCard:Add(row, 36, i < #THANKS and 12 or 6)
        end

        local cmdCard = aStack:Add(K.Card(aboutPage, "Commands", "Type these in chat."))
        cmdCard.wide = true
        local CMDS = {}
        local function group(title) CMDS[#CMDS+1] = { header = title } end
        local function cmd(c, d) CMDS[#CMDS+1] = { c, d } end
        local DJ = Addon.CreateDungeonJournalPage
        local G = Addon.Games
        group("Windows")
        cmd("/fc", "Open this window")
        if G and G.Slash then cmd("/fc games", "Games") end
        if pages.exploration then cmd("/fc explore", "Exploration") end
        if pages.guides then cmd("/fc guides", "Guides") end
        if DJ then cmd("/fc dj", "Dungeon Journal") end
        if DJ then cmd("/fc gold", "Gold per hour") end
        if Addon.Codex then cmd("/fc codex", "Codex") end
        if Addon.DJ and Addon.DJ.SpellRanks and Addon.DJ.SpellRanks.Talents and Addon.DJ.SpellRanks.Talents.Panel then cmd("/fc talents", "Talent templates") end
        if Addon.CreateGearPage then cmd("/fc bis", "BiS Manager") end
        if pages.professions then cmd("/fc prof", "Professions") end
        if SUBPAGE.alts then cmd("/fc alts", "Characters and rested XP") end
        if Addon.Linked and SUBPAGE.alts then cmd("/fc link", "Characters and cooldowns of your other WoW account") end
        if Addon.OpenGuild then cmd("/fc guild", "Guild professions") end
        if Addon.CreateSpeedrunPage then cmd("/fc speedrun", "Speedrun timer (start, stop, reset, lock, unlock)") end
        if Addon.CreateBattlegroundsPage then cmd("/fc bg", "Battlegrounds (history, preview, move)") end
        local MAIN = CMDS
        CMDS = {}
        if DJ then
            group("Dungeon Journal")
            cmd("/fc dj map", "Open the map at the dungeon for your level")
            cmd("/fc dj quests", "Quests for your level or current dungeon")
            cmd("/fc dj xp", "Group XP window")
            cmd("/fc dj camp", "Campfires window")
            cmd("/fc dj bar", "Show or hide the popout bar")
            cmd("/fc dj sharepin", "Post your map pin to your group")
            cmd("/fc dj sync", "Ask your group for their routes")
            cmd("/fc dj reset", "Clear boss kills for this run")
            cmd("/fc dj import", "Import a route")
            cmd("/fc dj backup", "Export your routes and notes")
            cmd("/fc dj restore", "Import a backup")
            cmd("/fc dj settings", "Journal settings")
            if Addon.DJ and Addon.DJ.SpellRanks then cmd("/fc dj spells", "Turn spell rank tracking on or off") end
            cmd("/way [zone] x y [name]", "Put a waypoint on the map (/way clear removes it)")
            cmd("/waypaste", "Paste a list of /way lines")
        end
        if G and G.Slash then
            group("Games")
            cmd("/fc games", "The games bar")
            cmd("/fc games all", "All games")
            cmd("/fc challenges", "Answer a game challenge")
            cmd("/fc join", "Join the latest group game")
            cmd("/fc resume", "Resume an interrupted game")
            if G.Each then
                for _, e in ipairs(G.Each()) do
                    local word = e.slash and e.slash[1]
                    if word then
                        cmd("/fc " .. word, e.key == "chess" and "Chess (/fc chess bot to play the computer)" or e.name)
                    end
                end
            end
        end
        if Addon.GroupSetups or Addon.RaidLead then
            group("Raid")
            if Addon.GroupSetups then
                cmd("/fc groups", "Group setups")
                cmd("/fc groups edit", "Group setup builder")
                cmd("/fc groups import", "Paste in a group setup")
                cmd("/fc groups button", "Show or hide the raid button")
            end
            if Addon.RaidLead then
                cmd("/fc raidversions", "Check who has FojjiCore and which version")
                if Addon.RaidLead.CheckOnyxia then cmd("/fc onyxia", "Check the raid for Drakefire Amulets") end
                cmd("/fc roles", "Assign saved raid roles")
                cmd("/fc invite", "Invite your imported roster (/fc invite guild for the guild)")
            end
            if Addon.RaidNote then cmd("/fc note", "Raid note") end
            if Addon.ReadyCheck then cmd("/fc ready", "Who has food, flask and buffs") end
            if Addon.RaidLoot then cmd("/fc loot", "Post the open loot in raid chat") end
        end
        group("Handy")
        if Addon.DJ and Addon.DJ.QuestItems then cmd("/fc questitems", "Show hidden quest items") end
        cmd("/fc profile [name]", "List your profiles, or switch to one")
        cmd("/fc versions", "Guild version check")
        cmd("/fc news", "What's new in this version")
        cmd("/fc export", "Copy your profile to share it")
        cmd("/fc import", "Add someone's settings as a new profile")
        cmd("/fc position reset", "Centre all FojjiCore windows")
        cmd("/fc look", "Choose between the Classic and Modern look, and pick a colour")
        if Addon.CheckWorldBuffs then cmd("/fc worldbuffs", "Preview world buff timers and check recent yells") end
        cmd("/fc ids", "Check why a spell or aura ID isn't showing")
        cmd("/fc gamepad [on|off|auto]", "Gamepad safe mode, if windows act up with a controller")
        group("Timers *")
        cmd("/pull [seconds]", "Pull timer (/pull cancel stops it)")
        cmd("/break [minutes]", "Break timer")
        CMDS[#CMDS+1] = { note = "* Needs the Fojji - Pull & Break Timers WeakAura." }
        local function cmdBlock(entries)
        local cmdList = CreateFrame("Frame")
        local y = 0
        for i, c in ipairs(entries) do
            if c.note then
                local n = K.T(cmdList, 11, "dim")
                n:SetPoint("TOPLEFT", 0, -(y + 4))
                n:SetText(c.note)
                y = y + 22
            elseif c.header then
                if i > 1 then y = y + 10 end
                local label = K.T(cmdList, 12, "accent")
                label:SetPoint("TOPLEFT", 0, -y)
                label:SetText(c.header)
                local line = cmdList:CreateTexture(nil, "ARTWORK")
                K.solid(line, "borderDim", 1)
                Addon.UIKit.PixelLine(line)
                line:SetPoint("LEFT", label, "RIGHT", 10, 0)
                line:SetPoint("RIGHT", cmdList, "RIGHT", 0, 0)
                if Addon.Native and Addon.Skin then Addon.Skin.Rule(line, 0.6) end
                y = y + 22
            else
                local row = CreateFrame("Frame", nil, cmdList)
                row:SetHeight(26)
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetPoint("RIGHT", 0, 0)
                local chip = CreateFrame("Frame", nil, row)
                chip:SetSize(250, 24)
                chip:SetPoint("LEFT", 0, 0)
                K.Surface(chip, "field", 1, "borderDim")
                local bar = chip:CreateTexture(nil, "ARTWORK")
                K.solid(bar, "accent", 0.9)
                bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT"); bar:SetWidth(2)
                local ct = K.T(chip, 12, "white")
                ct:SetPoint("LEFT", 12, 0)
                ct:SetText(c[1])
                local dt = K.T(row, 12, "text")
                dt:SetPoint("LEFT", chip, "RIGHT", 14, 0)
                dt:SetPoint("RIGHT", 0, 0)
                dt:SetText(c[2])
                y = y + 29
            end
        end
        return cmdList, y
        end
        local MORE = CMDS
        local mainList, mainH = cmdBlock(MAIN)
        cmdCard:Add(mainList, mainH, 6)
        local moreList, moreH = cmdBlock(MORE)
        local moreRow = CreateFrame("Frame")
        local moreBtn = K.Button(moreRow, "More commands", 160, 26, nil, "icon-chevron-down")
        moreBtn:SetPoint("LEFT", 0, 0)
        cmdCard:Add(moreRow, 28, 10)
        cmdCard:Add(moreList, moreH, 8)
        moreList:Hide()
        moreBtn:SetScript("OnClick", function()
            local open = not moreList:IsShown()
            moreList:SetShown(open)
            moreBtn.label:SetText(open and "Fewer commands" or "More commands")
            if moreBtn.icon then moreBtn.icon:SetTexture(K.TEX .. (open and "icon-chevron-up" or "icon-chevron-down")) end
            cmdCard:Restack()
            aStack:Layout()
        end)
        cmdCard:Restack()
        aStack:Layout()
    end)

    if Addon.IsForever then
        local MODULES = {
            { "FojjiCore_DungeonJournal", "Dungeon Journal", "The BiS Manager, Spells & Talents and Games need this.", forever = true },
            { "FojjiCore_SpellRanks", "Spells & Talents", nil, forever = true },
            { "FojjiCore_BiS", "BiS Manager", nil, forever = true },
            { "FojjiCore_Games", "Games", nil },
            { "FojjiCore_Professions", "Professions", "Profession guide, levelling routes, trainers and auction prices." },
            { "FojjiCore_Battlegrounds", "Battlegrounds", "Battleground maps, timers, the enemy team and match history." },
            { "FojjiCore_Codex", "Codex", "Loot tables for dungeons, reputations, honour, vendors, world bosses and sets.", forever = true },
            { "FojjiCore_RaidTools", "Raid Tools", nil },
        }
        local modulesPage = createPage("modules","Modules")
        lazy(modulesPage, "Modules page", function()
            local mGrid = K.Grid(modulesPage, -54, cardKit)
            local picked = {}
            local function enabled(name)
                if picked[name] ~= nil then return picked[name] end
                if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) and true or false end
                return IsAddOnLoaded and IsAddOnLoaded(name) and true or false
            end
            local function exists(name)
                if C_AddOns and C_AddOns.DoesAddOnExist then return C_AddOns.DoesAddOnExist(name) end
                return GetAddOnInfo and GetAddOnInfo(name) ~= nil
            end
            local reloadRow
            mGrid:Section("Modules")
            for _, m in ipairs(MODULES) do
                if exists(m[1]) and (Addon.ForeverClient or Addon.ForeverOnRetail or not m.forever) then
                    mGrid:Toggle(m[2], function() return enabled(m[1]) end, function(on)
                        local fn = on and ((C_AddOns and C_AddOns.EnableAddOn) or EnableAddOn) or ((C_AddOns and C_AddOns.DisableAddOn) or DisableAddOn)
                        if not fn then return end
                        pcall(fn, m[1])
                        if C_AddOns and C_AddOns.SaveAddOns then C_AddOns.SaveAddOns() elseif SaveAddOns then SaveAddOns() end
                        picked[m[1]] = on and true or false
                        if reloadRow then reloadRow:Show() mGrid:Layout() end
                    end, m[3])
                end
            end
            reloadRow = mGrid:Button("Changes take effect after a reload", "Reload UI", function()
                if C_UI and C_UI.Reload then C_UI.Reload() else ReloadUI() end
            end, 140)
            modulesPage:HookScript("OnShow", function() mGrid:Refresh() K.repaint() end)
        end)
    end

    for _, pg in ipairs({ generalPage, ttsPage, fontPage, aboutPage, scalePage }) do
        pg:HookScript("OnShow", function() K.repaint() end)
    end

    Addon.UIKit.RefreshScale()
end

local function validateFontTarget()
    if DB.fontTarget == "ALL" then
        return
    end

    local data = AuraAPI.GetData(DB.fontTarget)

    if not data then
        DB.fontTarget = "ALL"
    end
end

local function ensureOptions()
    if not frame and DB and loggedIn then createOptions() end
    return frame ~= nil
end

function Addon.OptionsShown()
    return frame ~= nil and frame:IsShown() and not (frame.mini and frame.mini:IsShown())
end

function FojjiCore:ToggleOptions(tab)
    if not ensureOptions() then
        return
    end

    if frame.mini and frame.mini:IsShown() then
        frame.Restore()
        if tab and (pages[tab] or SUBPAGE[tab]) then selectTab(tab) end
        return
    end

    if frame:IsShown() and tab and (pages[tab] or SUBPAGE[tab]) then
        selectTab(tab)
        return
    end

    if frame:IsShown() then
        hideDropdown()
        frame:Hide()
        return
    end

    validateFontTarget()
    applyTTSSettings()

    applyOptionsScale()
    updateMinimapVisibility()

    hideDropdown()
    local function known(t) return t and (pages[t] or SUBPAGE[t]) and t end
    local want = known(tab) or known(DB.lastTab) or defaultTab()
    selectTab(want)

    local winAlpha = math.max(0.3, math.min(1, tonumber(DB.winAlpha) or 1))
    if frame.alphaSlider then frame.alphaSlider:SetValue(winAlpha * 100) end
    fadeIn(frame, 0.15, winAlpha)
end

function FojjiCore:TogglePage(tab)
    if frame and frame:IsShown() and not (frame.mini and frame.mini:IsShown()) then
        local p = (SUBPAGE[tab] and not pages[tab]) and SUBPAGE[tab][1] or tab
        if pages[p] and pages[p]:IsShown() then hideDropdown(); frame:Hide(); return end
    end
    FojjiCore:ToggleOptions(tab)
end
if Addon.Keybinds then
    local KB = Addon.Keybinds
    KB.Register({ id = "window", label = "FojjiCore window", group = "Windows", groupOrder = 1, order = 1,
        run = function() FojjiCore:ToggleOptions() end })
    KB.Register({ id = "professions", label = "Professions", group = "Windows", groupOrder = 1, order = 50,
        hidden = function() return not pages.professions end,
        run = function()
            -- the key opens the Professions popout window; the page in the main window is the fallback
            if Addon.ToggleProfessionsWindow then Addon.ToggleProfessionsWindow() else FojjiCore:TogglePage("professions") end
        end })
    KB.Register({ id = "exploration", label = "Exploration", group = "Windows", groupOrder = 1, order = 60,
        hidden = function() return not Addon.CreateWorldRoutesPage end,
        run = function()
            if not Addon.TogglePagePopout and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("exploration") end
            if Addon.TogglePagePopout then Addon.TogglePagePopout("exploration", "Exploration") end
        end })
    KB.Register({ id = "guides", label = "Guides", group = "Windows", groupOrder = 1, order = 61,
        hidden = function() return not pages.guides end,
        run = function()
            if not Addon.TogglePagePopout and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("guides") end
            if Addon.TogglePagePopout then Addon.TogglePagePopout("guides", "Guides") end
        end })
end

SLASH_FOJJICORE1 = "/fojjicore"
SLASH_FOJJICORE2 = "/fc"

SlashCmdList["FOJJICORE"] = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    local lc = cmd and cmd:lower()
    if lc == "alts" and ensureOptions() and SUBPAGE.alts then
        FojjiCore:ToggleOptions("alts")
        return
    end
    if (lc == "dj" or lc == "journal") and SlashCmdList.FOJJICOREDJ then
        SlashCmdList.FOJJICOREDJ(rest or "")
        return
    end
    if lc == "speedrun" and SlashCmdList.FOJJISPEEDRUN then
        SlashCmdList.FOJJISPEEDRUN(rest or "")
        return
    end
    if (lc == "bg" or lc == "battlegrounds") and SlashCmdList.FOJJIBATTLEGROUNDS then
        SlashCmdList.FOJJIBATTLEGROUNDS(rest or "")
        return
    end
    -- these open their own (popout) windows; the page in the FojjiCore window is the fallback
    if (lc == "prof" or lc == "professions") and ensureOptions() and pages.professions then
        if Addon.ToggleProfessionsWindow then Addon.ToggleProfessionsWindow() else FojjiCore:ToggleOptions("professions") end
        return
    end
    if (lc == "cd" or lc == "cooldowns") and Addon.ProfCooldowns and Addon.ProfCooldowns.Slash then
        Addon.ProfCooldowns.Slash(rest)
        return
    end
    if lc == "link" and Addon.Linked then
        if type(rest) == "string" and rest:find("%S") then
            local ok, why = Addon.Linked.Ask(rest)
            Addon.Print(ok and Addon.Tr("Asking %s."):format(rest) or why)
        elseif Addon.Characters then
            Addon.Characters.Link()
        end
        return
    end
    if (lc == "profile" or lc == "export" or lc == "import") and Addon.Profile and Addon.Profile.Slash(lc, rest) then
        return
    end
    if lc == "bischeck" then
        local A = Addon.DJ and Addon.DJ.Gear and Addon.DJ.Gear.Advisor
        if not (A and A.Audit) then return end
        Addon.Print("Checking the pre-raid lists against every item the planner knows...")
        A.Audit(function(text, left)
            if text == "" then Addon.Print("Nothing found that beats the lists.") return end
            local K = Addon.UIKit
            K.CopyBox("Items missing from the pre-raid lists", text, left > 0 and (left .. " slots still loading.") or nil, true)
        end)
        return
    end
    if lc == "version" or lc == "versions" then
        if Addon.VersionCheck then Addon.VersionCheck.Open() end
        return
    end
    if lc == "news" or lc == "whatsnew" then
        if not (Addon.ShowNews and Addon.ShowNews()) then Addon.Print("No news for this version.") end
        return
    end
    if lc == "codex" and Addon.Codex then
        if rest ~= "" and Addon.Codex.Slash and Addon.Codex.Slash(rest) then return end
        Addon.Codex.Toggle()
        return
    end
    if lc == "guild" and Addon.OpenGuild then
        if not Addon.ToggleProfessionsWindow then ensureOptions() end
        Addon.OpenGuild(rest ~= "" and rest or nil)
        return
    end
    if (lc == "explore" or lc == "exploration") and ensureOptions() and pages.exploration then
        if Addon.TogglePagePopout then Addon.TogglePagePopout("exploration", "Exploration") else FojjiCore:ToggleOptions("exploration") end
        return
    end
    if (lc == "guides" or lc == "guide") and ensureOptions() and pages.guides then
        if Addon.TogglePagePopout then Addon.TogglePagePopout("guides", "Guides") else FojjiCore:ToggleOptions("guides") end
        return
    end
    if (lc == "plan" or lc == "bis") and Addon.CreateGearPage then
        local Plan = Addon.DJ and Addon.DJ.Plan
        if Plan and Plan.ToggleWindow then Plan.ToggleWindow() else FojjiCore:ToggleOptions("bis") end
        return
    end
    if (lc == "gold" or lc == "gph") and SlashCmdList.FOJJICOREDJ then
        SlashCmdList.FOJJICOREDJ("gold")
        return
    end
    if Addon.Games and Addon.Games.HasSlash and Addon.Games.HasSlash(lc) and Addon.Games.Slash(lc, rest) then
        return
    end
    if lc == "talents" and Addon.DJ and Addon.DJ.SpellRanks and Addon.DJ.SpellRanks.Talents and Addon.DJ.SpellRanks.Talents.Panel then
        local P = Addon.DJ.SpellRanks.Talents.Panel
        local word, arg = (rest or ""):match("^(%S*)%s*(%S*)")
        if (word or ""):lower() == "debug" then P.Debug(arg ~= "" and arg:upper() or nil) else P.Toggle() end
        return
    end
    if lc == "questitems" and Addon.DJ and Addon.DJ.QuestItems and Addon.DJ.QuestItems.ResetIgnored then
        Addon.DJ.QuestItems.ResetIgnored()
        return
    end
    if lc == "help" or lc == "commands" then FojjiCore:ToggleOptions("about") return end
    if (lc == "look" or lc == "theme" or lc == "themes") and Addon.ShowLookPicker then Addon.ShowLookPicker() return end
    if (lc == "position" or lc == "positions" or lc == "pos") and Addon.ResetWindows then
        local word = (rest or ""):lower()
        if word == "reset" then
            Addon.ResetWindows()
            Addon.Print("All FojjiCore windows are back in the middle of the screen.")
        else
            Addon.Print("Type /fc position reset to bring every FojjiCore window back to the middle of the screen.")
        end
        return
    end
    if lc == "worldbuffs" then
        if Addon.CheckWorldBuffs then Addon.CheckWorldBuffs() else Addon.Print("World buff timers are not loaded.") end
        return
    end
    if lc == "ids" and Addon.Tooltips then
        local T = Addon.Tooltips
        T.debug = not T.debug
        Addon.Print(T.debug and "ID check on: hover a buff, debuff or spell and FojjiCore says what the game gave it. /fc ids again to stop."
            or "ID check off.")
        if T.debug and C_CVar and C_CVar.GetCVar then
            Addon.Print("Spell ID option: " .. (T.IsOn("spellID") and "on" or "off") .. ", game setting tooltipShowAuraSpellIDs: " .. tostring(C_CVar.GetCVar("tooltipShowAuraSpellIDs")))
            if T.Blocked("spellID") then Addon.Print("EllesmereUI is adding the IDs, so FojjiCore's are off.") end
        end
        return
    end
    if lc == "perf" and Addon.Perf then
        Addon.Perf.Slash(rest)
        return
    end
    if lc == "gamepad" then
        local want = (rest or ""):lower()
        if want == "on" or want == "off" or want == "auto" then
            DB.gamepadUI = want ~= "auto" and want or nil
            Addon.Print(Addon.Tr("Gamepad UI safe mode: %s. Type /reload to apply."):format("|cffffd100"..want.."|r"))
            return
        end
        Addon.Print(("Gamepad UI safe mode: %s (setting: %s, game: gamepad UI %s)."):format(
            Addon.GamepadUI() and "|cff40ff40on|r" or "|cffff4040off|r", DB.gamepadUI or "auto",
            Addon.GamepadUIAuto() and "on" or "off"))
        return
    end
    if cmd and cmd:lower() == "spec" and FojjiCore.SpecReport then
        FojjiCore.SpecReport()
        return
    end
    if cmd and cmd:lower() == "groups" and Addon.GroupSetups then
        Addon.GroupSetups.Slash(rest)
        return
    end
    if cmd and Addon.Hidden.raiddata and (cmd:lower() == "raiddata" or cmd:lower() == "assign" or cmd:lower() == "assignments" or cmd:lower() == "plan") then
        FojjiCore:ToggleOptions()
        return
    end
    if cmd and (cmd:lower() == "assign" or cmd:lower() == "assignments" or cmd:lower() == "plan") and Addon.Assignments then
        Addon.Assignments:Toggle()
        return
    end
    if cmd and cmd:lower() == "note" and Addon.RaidNote then
        Addon.RaidNote.Slash(rest or "")
        return
    end
    if cmd and Addon.RaidLead and Addon.RaidLead.Slash(cmd:lower(), (rest or ""):lower()) then
        return
    end
    if Addon.RaidPackSlash and not Addon.Hidden.raidpacks and Addon.RaidPackSlash(msg) then
        return
    end
    FojjiCore:ToggleOptions()
end

-- First run: Classic (the game's own frames) or Modern (FojjiCore's style, any colour theme)
local lookPicker
local function showLookPicker()
    local K = Addon.UIKit
    if not (K and DB) then return end
    if InCombatLockdown() then
        local w = CreateFrame("Frame")
        w:RegisterEvent("PLAYER_REGEN_ENABLED")
        w:SetScript("OnEvent", function(self) self:UnregisterAllEvents() C_Timer.After(2, showLookPicker) end)
        return
    end
    if lookPicker then lookPicker:Show() lookPicker:Step(1) return end
    local T, solid, Border = K.T, K.solid, K.Border
    local f = CreateFrame("Frame", "FojjiCoreLookPicker", UIParent)
    lookPicker = f
    f:SetSize(660, 430)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetClampedToScreen(true)
    solid(f:CreateTexture(nil, "BACKGROUND"), "frame", 0.98):SetAllPoints()
    Border(f, "border")
    local glow1, glow2 = f:CreateTexture(nil, "BACKGROUND", nil, 1), f:CreateTexture(nil, "BACKGROUND", nil, 2)
    local pat = f:CreateTexture(nil, "BACKGROUND", nil, 3)
    local function paintBack()
        local th = THEMES[DB.theme] or THEMES.sunset
        if th.blizzard then th = THEMES.sunset end
        placeBackdrop(f, glow1, glow2, pat, th, f:GetWidth(), f:GetHeight(), 0.8)
    end
    f:SetScript("OnHide", function()
        DB.lookAsk = nil
        DB.lookAsked = true
        if Addon.Native ~= (DB.theme == "wow") then
            Addon.Print("Type |cffffd100/reload|r to finish switching look.")
        end
    end)
    Addon.EscapeCloses("FojjiCoreLookPicker")

    local x = K.WindowControl(f, "close-cross")
    x:SetPoint("TOPRIGHT", -8, -8)
    x:SetScript("OnClick", function() f:Hide() end)

    local head = T(f, 20, "white", nil, true)
    head:SetPoint("TOPLEFT", 26, -24)
    local sub = T(f, 12, "dim", nil, true)
    sub:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -6)
    sub:SetPoint("RIGHT", -40, 0)
    sub:SetJustifyH("LEFT")
    sub:SetJustifyV("TOP")
    sub:SetWordWrap(true)
    if sub.SetMaxLines then sub:SetMaxLines(2) end
    sub:SetHeight(30)

    local steps = {}
    for i = 1, 3 do
        local p = CreateFrame("Frame", nil, f)
        p:SetPoint("TOPLEFT", 20, -84)
        p:SetPoint("BOTTOMRIGHT", -20, 20)
        steps[i] = p
    end

    ---------------------------------------------------------------- step 1: the two looks
    local function lookCard(parent, x0, name, text)
        local c = CreateFrame("Button", nil, parent)
        c:SetSize(300, 300)
        c:SetPoint("TOPLEFT", x0, 0)
        local bg = solid(c:CreateTexture(nil, "BACKGROUND"), "panel", 0.9)
        bg:SetAllPoints()
        c.bd = Border(c, "borderDim")
        c.view = CreateFrame("Frame", nil, c)
        c.view:SetPoint("TOPLEFT", 14, -14)
        c.view:SetPoint("TOPRIGHT", -14, -14)
        c.view:SetHeight(186)
        c.name = T(c, 17, "white", nil, true)
        c.name:SetPoint("TOPLEFT", c.view, "BOTTOMLEFT", 2, -14)
        c.name:SetText(name)
        c.text = T(c, 12, "text", nil, true)
        c.text:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -6)
        c.text:SetPoint("RIGHT", -16, 0)
        c.text:SetJustifyH("LEFT")
        c.text:SetJustifyV("TOP")
        if c.text.SetWordWrap then c.text:SetWordWrap(true) end
        if c.text.SetMaxLines then c.text:SetMaxLines(4) end
        c.text:SetHeight(48)
        c.text:SetText(text)
        c:SetScript("OnEnter", function(self) self.bd:Set("accent", 1) end)
        c:SetScript("OnLeave", function(self) self.bd:Set("borderDim", 1) end)
        return c
    end
    local classic = lookCard(steps[1], 0, "Classic", "The game's own frames, buttons and fonts, like the default UI. Needs a quick reload.")
    local modern = lookCard(steps[1], 320, "Modern", Addon.Tr("FojjiCore's own clean style, with %d colour themes to pick from."):format(#THEME_ORDER - 1))

    do -- a real game window, shrunk down
        local ok, w = pcall(CreateFrame, "Frame", nil, classic.view, "PortraitFrameTemplate")
        if ok and w then
            w:SetPoint("TOPLEFT", 10, -22)
            w:SetPoint("BOTTOMRIGHT", -2, 0)
            w:EnableMouse(false)
            if w.SetBorder then pcall(w.SetBorder, w, "HeldBagLayout") end
            if w.SetPortraitTextureRaw then pcall(w.SetPortraitTextureRaw, w, "Interface\\AddOns\\FojjiCore\\textures\\FojjiIcons\\F_portrait") end
            if w.SetPortraitTextureSizeAndOffset then pcall(w.SetPortraitTextureSizeAndOffset, w, 38, -5, 0) end
            local inner = CreateFrame("Frame", nil, w)
            inner:SetAllPoints()
            inner:SetFrameLevel(w:GetFrameLevel() + 30)
            if w.SetTitle then pcall(w.SetTitle, w, "FojjiCore") end
            if type(w.CloseButton) == "table" then w.CloseButton:EnableMouse(false) end
            -- beside the portrait, below the title bar
            local h = Addon.Localize(inner:CreateFontString(nil, "OVERLAY", "GameFontNormal"))
            h:SetPoint("TOPLEFT", 64, -34)
            h:SetText("Dungeon Journal")
            local t = Addon.Localize(inner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
            t:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -6)
            t:SetText("Bosses, loot and quests")
            local okB, b = pcall(CreateFrame, "Button", nil, w, "SharedButtonTemplate")
            if not (okB and b) then okB, b = pcall(CreateFrame, "Button", nil, w, "UIPanelButtonTemplate") end
            if okB and b then
                b:SetSize(120, 26)
                b:SetPoint("BOTTOMLEFT", 12, 12)
                b:SetText(Addon.Tr("Open"))
                b:EnableMouse(false)
            end
            local okC, cb = pcall(CreateFrame, "CheckButton", nil, w, "UICheckButtonTemplate")
            if okC and cb then
                cb:SetSize(24, 24)
                cb:SetPoint("TOPLEFT", w, "TOPLEFT", 12, -72)
                cb:SetChecked(true)
                cb:EnableMouse(false)
                local l = Addon.Localize(inner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"))
                l:SetPoint("LEFT", cb, "RIGHT", 2, 1)
                l:SetText("Show quest givers")
            end
        else
            local note = T(classic.view, 13, "dim", "CENTER", true)
            note:SetPoint("CENTER")
            note:SetText("The default game look")
        end
    end

    -- a small FojjiCore window drawn in a theme's own colours and font, whatever look is active now
    local MODERN_FONT = Addon.LocalFont("Interface\\AddOns\\FojjiCore\\font\\Expressway.ttf")
    local WHITE8 = "Interface\\Buttons\\WHITE8X8"
    local function mock(parent, w, h)
        local m = CreateFrame("Frame", nil, parent)
        m:SetSize(w, h)
        local P, rects, texts = {}, {}, {}
        local function rect(owner, layer, sub, key, alpha)
            local t = owner:CreateTexture(nil, layer, nil, sub)
            t:SetTexture(WHITE8)
            rects[#rects + 1] = { t, key, alpha or 1 }
            return t
        end
        local function edge(owner, key, alpha)
            local list = {}
            for i = 1, 4 do
                local t = rect(owner, "BORDER", 0, key, alpha)
                if i <= 2 then Addon.UIKit.PixelLine(t) else Addon.UIKit.PixelLine(t, true) end
                list[i] = t
            end
            list[1]:SetPoint("TOPLEFT") list[1]:SetPoint("TOPRIGHT")
            list[2]:SetPoint("BOTTOMLEFT") list[2]:SetPoint("BOTTOMRIGHT")
            list[3]:SetPoint("TOPLEFT") list[3]:SetPoint("BOTTOMLEFT")
            list[4]:SetPoint("TOPRIGHT") list[4]:SetPoint("BOTTOMRIGHT")
            return list
        end
        local function text(owner, size, key, str)
            local fs = Addon.Localize(owner:CreateFontString(nil, "OVERLAY"))
            Addon.UIKit.Type(fs, size, nil, MODERN_FONT)
            fs:SetText(str or "")
            texts[#texts + 1] = { fs, key }
            return fs
        end
        rect(m, "BACKGROUND", 0, "content"):SetAllPoints()
        m.g1, m.g2 = m:CreateTexture(nil, "BACKGROUND", nil, 1), m:CreateTexture(nil, "BACKGROUND", nil, 2)
        m.pat = m:CreateTexture(nil, "BACKGROUND", nil, 3)
        m.lore = m:CreateTexture(nil, "BACKGROUND", nil, 4)
        edge(m, "border")
        local side = CreateFrame("Frame", nil, m)
        side:SetPoint("TOPLEFT", 1, -1)
        side:SetPoint("BOTTOMLEFT", 1, 1)
        side:SetWidth(math.floor(w * 0.32))
        rect(side, "BACKGROUND", 0, "sidebar", 0.94):SetAllPoints()
        local sideLine = rect(side, "BORDER", 0, "borderDim")
        sideLine:SetPoint("TOPRIGHT") sideLine:SetPoint("BOTTOMRIGHT") Addon.UIKit.PixelLine(sideLine, true)
        local logo = side:CreateTexture(nil, "ARTWORK")
        logo:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\FojjiIcons\\F_logo_base_64")
        logo:SetSize(20, 20)
        logo:SetPoint("TOPLEFT", 9, -9)
        local arc = side:CreateTexture(nil, "ARTWORK", nil, 1)
        arc:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\FojjiIcons\\F_logo_arc_64")
        arc:SetAllPoints(logo)
        local brand = text(side, 12, nil)
        brand:SetPoint("LEFT", logo, "RIGHT", 6, 0)
        local rows = { "Dungeons", "Raid Tools", "Games", "Appearance" }
        for i, label in ipairs(rows) do
            local r = text(side, 11, i == 1 and "white" or "tab", label)
            r:SetPoint("TOPLEFT", 16, -26 - i * 21)
            if i == 1 then
                local hl = rect(side, "BACKGROUND", 1, "accent", 0.14)
                hl:SetPoint("LEFT", side, "LEFT", 0, 0)
                hl:SetPoint("RIGHT", side, "RIGHT", -1, 0)
                hl:SetPoint("TOP", r, "TOP", 0, 5)
                hl:SetPoint("BOTTOM", r, "BOTTOM", 0, -5)
                local bar = rect(side, "ARTWORK", 0, "accent")
                bar:SetWidth(2)
                bar:SetPoint("TOPLEFT", hl, "TOPLEFT")
                bar:SetPoint("BOTTOMLEFT", hl, "BOTTOMLEFT")
            end
        end
        local body = CreateFrame("Frame", nil, m)
        body:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, -10)
        body:SetPoint("BOTTOMRIGHT", -12, 12)
        local title = text(body, 13, "white", "Dungeon Journal")
        title:SetPoint("TOPLEFT", 0, -2)
        local rule = rect(body, "ARTWORK", 0, "borderDim")
        Addon.UIKit.PixelLine(rule)
        rule:SetPoint("TOPLEFT", 0, -22) rule:SetPoint("TOPRIGHT", 0, -22)
        local card = CreateFrame("Frame", nil, body)
        card:SetPoint("TOPLEFT", 0, -32)
        card:SetPoint("RIGHT", 0, 0)
        card:SetHeight(64)
        rect(card, "BACKGROUND", 0, "panel", 0.97):SetAllPoints()
        edge(card, "borderDim")
        local ct = text(card, 11, "accent", "Quests")
        ct:SetPoint("TOPLEFT", 10, -9)
        local track = rect(card, "ARTWORK", 0, "accent", 0.85)
        track:SetSize(30, 16)
        track:SetPoint("TOPLEFT", 10, -32)
        local knob = card:CreateTexture(nil, "ARTWORK", nil, 1)
        knob:SetTexture(WHITE8)
        knob:SetSize(10, 10)
        knob:SetPoint("RIGHT", track, "RIGHT", -3, 0)
        local sl = text(card, 11, "text", "Show quest givers")
        sl:SetPoint("LEFT", track, "RIGHT", 8, 0)
        local function button(label, primary, x)
            local b = CreateFrame("Frame", nil, body)
            b:SetSize(74, 24)
            b:SetPoint("BOTTOMLEFT", x, 0)
            rect(b, "BACKGROUND", 0, "button", 1):SetAllPoints()
            if primary then rect(b, "BACKGROUND", 1, "accent", 0.13):SetAllPoints() end
            edge(b, primary and "accent" or "border", primary and 0.62 or 1)
            local t = text(b, 11, primary and "white" or "text", label)
            t:SetPoint("CENTER")
        end
        button("Save", true, 0)
        button("Cancel", false, 82)
        function m:Paint(key)
            key = key or DB.theme
            key = THEMES[key or ""] and not THEMES[key].blizzard and key or "sunset"
            local th = THEMES[key]
            themePalette(th, P)
            P.white = { 1, 1, 1 }
            for _, r in ipairs(rects) do
                local c = P[r[2]]
                r[1]:SetVertexColor(c[1], c[2], c[3], r[3])
            end
            for _, t in ipairs(texts) do
                local c = P[t[2] or "white"]
                t[1]:SetTextColor(c[1], c[2], c[3])
            end
            local a = th.rgb
            brand:SetText(("|cffffffffFojji|r|cff%02x%02x%02xCore|r"):format(math.floor(a[1]*255+0.5), math.floor(a[2]*255+0.5), math.floor(a[3]*255+0.5)))
            arc:SetVertexColor(a[1], a[2], a[3], 1)
            local ww, hh = self:GetWidth(), self:GetHeight()
            placeBackdrop(self, self.g1, self.g2, self.pat, th, ww, hh, 1.4)
            if DB.themeArt == true then placeLore(self.lore, self, th, ww, hh, 1.6) self.lore:Show() else self.lore:Hide() end
        end
        return m
    end
    local modernMock = mock(modern.view, 272, 186)
    modernMock:SetPoint("TOPLEFT")

    classic:SetScript("OnClick", function()
        if Addon.Native and DB.theme == "wow" then f:Hide() return end
        f.prevTheme = DB.theme ~= "wow" and DB.theme or f.prevTheme
        applyTheme("wow")
        if Addon.OnThemePicked then pcall(Addon.OnThemePicked) end
        f:Step(3)
    end)
    modern:SetScript("OnClick", function()
        if DB.theme == "wow" then applyTheme("sunset") end
        f:Step(2)
    end)

    ---------------------------------------------------------------- step 2: pick a colour
    local big = mock(steps[2], 320, 250)
    big:SetPoint("TOPRIGHT", 0, -4)
    local tiles = {}
    local list = {}
    for _, k in ipairs(THEME_ORDER) do if not THEMES[k].blizzard then list[#list + 1] = k end end
    local cols, tw, th_ = 3, 92, 34
    local function paintTiles()
        for _, t in ipairs(tiles) do
            local on = DB.theme == t.key
            t.bd:Set(on and "white" or (t.hot and "dim" or "borderDim"), on and 1 or t.hot and 0.6 or 0.9)
            t.label:SetTextColor(on and 1 or 0.86, on and 1 or 0.87, on and 1 or 0.9)
        end
    end
    for i, k in ipairs(list) do
        local th = THEMES[k]
        local t = CreateFrame("Button", nil, steps[2])
        t:SetSize(tw, th_)
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        t:SetPoint("TOPLEFT", col * (tw + 6), -4 - row * (th_ + 6))
        local bg = t:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.06, 0.065, 0.075, 1)
        local band = t:CreateTexture(nil, "ARTWORK")
        band:SetPoint("TOPLEFT", 1, -1)
        band:SetPoint("BOTTOMLEFT", 1, 1)
        band:SetWidth(5)
        band:SetColorTexture(1, 1, 1, 1)
        if band.SetGradient and CreateColor then
            pcall(band.SetGradient, band, "VERTICAL", CreateColor(th.rgb2[1], th.rgb2[2], th.rgb2[3], 1), CreateColor(th.rgb[1], th.rgb[2], th.rgb[3], 1))
        else
            band:SetVertexColor(th.rgb[1], th.rgb[2], th.rgb[3], 1)
        end
        local wash = t:CreateTexture(nil, "BACKGROUND", nil, 1)
        wash:SetPoint("TOPLEFT", band, "TOPRIGHT")
        wash:SetPoint("BOTTOMRIGHT", -1, 1)
        wash:SetColorTexture(1, 1, 1, 1)
        if wash.SetGradient and CreateColor then
            pcall(wash.SetGradient, wash, "HORIZONTAL", CreateColor(th.rgb[1], th.rgb[2], th.rgb[3], 0.22), CreateColor(th.rgb2[1], th.rgb2[2], th.rgb2[3], 0.02))
        else
            wash:SetVertexColor(th.rgb[1], th.rgb[2], th.rgb[3], 0.1)
        end
        t.bd = Border(t, "borderDim")
        t.label = T(t, 11, "text", nil, true)
        t.label:SetPoint("LEFT", 12, 0)
        t.label:SetPoint("RIGHT", -4, 0)
        t.label:SetJustifyH("LEFT")
        t.label:SetText(th.name)
        t.key = k
        t:SetScript("OnEnter", function(self)
            self.hot = true
            paintTiles()
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(Addon.TrText(th.name))
            if th.tag then GameTooltip:AddLine(Addon.TrText(th.tag), 0.8, 0.8, 0.8) end
            GameTooltip:Show()
        end)
        t:SetScript("OnLeave", function(self) self.hot = nil paintTiles() GameTooltip:Hide() end)
        t:SetScript("OnClick", function()
            applyTheme(k)
            if Addon.OnThemePicked then pcall(Addon.OnThemePicked) end
            big:Paint() paintBack() paintTiles()
            if PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856) end
        end)
        tiles[#tiles + 1] = t
    end
    local rowsUsed = math.ceil(#list / cols)
    local artRow = K.SwitchRow(steps[2], "Background art", function(v)
        DB.themeArt = v
        applyTheme(DB.theme)
        big:Paint()
    end)
    artRow:SetPoint("TOPLEFT", 0, -10 - rowsUsed * (th_ + 6))
    artRow:SetWidth(200)
    local back2 = K.Button(steps[2], "Back", 90, 28)
    back2:SetPoint("BOTTOMLEFT", 0, 0)
    back2:SetScript("OnClick", function() f:Step(1) end)
    local done2 = K.Button(steps[2], "Done", 110, 28, "primary")
    done2:SetPoint("BOTTOMRIGHT", 0, 0)
    done2:SetScript("OnClick", function()
        -- leaving the Classic look swaps every window's frames, which needs a reload
        if Addon.Native then DB.lookAsk = nil DB.lookAsked = true ReloadUI() return end
        f:Hide()
    end)

    ---------------------------------------------------------------- step 3: reload for Classic
    local msg = T(steps[3], 13, "text", "CENTER", true)
    msg:SetPoint("TOP", 0, -70)
    msg:SetWidth(520)
    msg:SetHeight(90)
    msg:SetJustifyV("TOP")
    msg:SetWordWrap(true)
    if msg.SetMaxLines then msg:SetMaxLines(6) end
    msg:SetText("Classic swaps every FojjiCore window over to the game's own frames, buttons and fonts.\n\nA quick reload finishes the switch.")
    local reload = K.Button(steps[3], "Reload now", 140, 30, "primary")
    reload:SetPoint("TOP", msg, "BOTTOM", -75, -30)
    reload:SetScript("OnClick", function() DB.lookAsk = nil DB.lookAsked = true ReloadUI() end)
    local later = K.Button(steps[3], "Later", 140, 30)
    later:SetPoint("LEFT", reload, "RIGHT", 10, 0)
    later:SetScript("OnClick", function() f:Hide() end)
    local back3 = K.Button(steps[3], "Back", 90, 28)
    back3:SetPoint("BOTTOMLEFT", 0, 0)
    back3:SetScript("OnClick", function()
        applyTheme(f.prevTheme or "sunset")
        if Addon.OnThemePicked then pcall(Addon.OnThemePicked) end
        f:Step(1)
    end)

    local TEXT = {
        { "Welcome to FojjiCore", "Choose a theme. Change it later in Appearance or with /fc look." },
        { "Pick a colour", "Theme changes apply immediately." },
        { "Classic look", "" },
    }
    function f:Step(n)
        for i, p in ipairs(steps) do p:SetShown(i == n) end
        head:SetText(TEXT[n][1])
        sub:SetText((n == 2 and Addon.Native) and "Click a theme to see it here. A quick reload switches every window over from the Classic look." or TEXT[n][2])
        if n == 2 then
            done2.label:SetText(Addon.Native and "Reload now" or "Done")
            artRow.switch:SetValue(DB.themeArt == true)
            paintTiles()
            big:Paint()
        elseif n == 1 then
            modernMock:Paint(DB.theme ~= "wow" and DB.theme or "sunset")
        end
        paintBack()
    end
    f:Step(1)
    f:Show()
end
Addon.ShowLookPicker = showLookPicker

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")

loader:RegisterEvent("PLAYER_LOGIN")

loader:SetScript("OnEvent",function(self,event,addonName)
    if event == "PLAYER_LOGIN" then
        if not DB then return end
        loggedIn = true
        prepareFont()
        createMinimapButton()
        syncJournal()
        local function popout(name, title)
            if ensureOptions() and Addon.TogglePagePopout ~= popout then Addon.TogglePagePopout(name, title) end
        end
        Addon.TogglePagePopout = popout
        if DB.lookAsk then C_Timer.After(4, function() if DB.lookAsk then showLookPicker() end end) end
        local packs = FojjiCore.voicePacks or {}
        if not next(packs) then
            applyTTSSettings()
            return
        end
        if DB.ttsVoiceType == "custom" and not packs[DB.ttsVoicePack] then
            DB.ttsVoicePack = DEFAULTS.ttsVoicePack
        end
        for name in pairs(DB.ttsVoiceFavorites) do
            if not packs[name] then DB.ttsVoiceFavorites[name] = nil end
        end
        if DB.ttsRandomFavorites and not next(DB.ttsVoiceFavorites) then
            DB.ttsRandomFavorites = false
        end
        applyTTSSettings()
        return
    end
    if addonName ~= "FojjiCore" then
        return
    end

    self:UnregisterEvent("ADDON_LOADED")

    FojjiCoreDB = FojjiCoreDB or {}
    DB = FojjiCoreDB
    -- everyone is asked once, from this version on (new installs and updates alike)
    if not DB.lookAsked then DB.lookAsk = true end

    migrateDB()
    applyDefaults(DB,DEFAULTS)
    if not DB.minimapShown3 then
        DB.minimap.hide = false
        DB.minimapShown3 = true
    end
    if not DB.optionsRevision or DB.optionsRevision < 9 then
        DB.theme = "sunset"
        DB.optionsRevision = 9
    end
    if DB.optionsRevision < 10 then
        DB.windowWidth,DB.windowHeight = 880,620
        DB.optionsRevision = 10
    end
    if DB.optionsRevision < 11 then
        if (DB.windowWidth or 880) <= 880 and (DB.windowHeight or 620) <= 620 then
            DB.windowWidth,DB.windowHeight = 960,680
        end
        DB.optionsRevision = 11
    end
    if DB.optionsRevision < 12 then
        DB.theme = "sunset"
        DB.optionsRevision = 12
    end
    if DB.optionsRevision < 13 then
        if (DB.windowWidth or 960) <= 960 and (DB.windowHeight or 680) <= 680 then
            DB.windowWidth,DB.windowHeight = LAYOUT.width,LAYOUT.height
        end
        DB.optionsRevision = 13
    end
    if DB.optionsRevision < 14 then
        if (DB.windowWidth or 0) < LAYOUT.width then DB.windowWidth = LAYOUT.width end
        DB.optionsRevision = 14
    end
    if DB.optionsRevision < 15 then
        if (DB.windowHeight or 0) < LAYOUT.height then DB.windowHeight = LAYOUT.height end
        DB.optionsRevision = 15
    end
    if DB.optionsRevision < 18 then
        -- a test build made the window taller for a bigger page heading; that's undone, so shrink it back
        local grew = (DB.optionsRevision == 16 and 26) or (DB.optionsRevision == 17 and 40) or 0
        if grew > 0 and DB.theme ~= "wow" and DB.windowHeight then DB.windowHeight = math.max(LAYOUT.height, DB.windowHeight - grew) end
        DB.optionsRevision = 18
    end
    applyTTSSettings()
    DB.windowScale = nil
    if not DB.pixelScaleSet then
        DB.pixelPerfect = true
        DB.pixelScaleSet = true
    end
    Addon.Native = DB.theme == "wow"
    Addon.UIKit.Style.shadow = Addon.Native and 0.55 or 0
    if DB.combatFontPath then DAMAGE_TEXT_FONT = DB.combatFontPath end
    applyTheme(DB.theme)
end)
