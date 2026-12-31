local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors
local MEDIA = Games.Media

-- The games menu. Two faces, both built from Games.Register entries:
--   the full menu (FojjiCoreGamesHub)     /fc games all, the card's "All games" tile, the settings page
--   the small card (FojjiCoreGamesFlight) /fc games, and it pops up on flight paths
-- Nothing is built until one of them is first shown, and nothing runs while both are closed
-- except the three flight events (only when "Show games on flights" is on).
--   Games.Hub.Toggle() / .Show() / .Hide()      the full menu
--   Games.Hub.ShowCard()                        the small card, by hand
--   Games.Hub.ApplyFlight()                     after the flights setting changed
--   Games.Hub.Refresh([key])                    repaint (Games.Notify does this for you)
--   Games.Hub.Art(parent, entry, size) -> frame a game's icon art at any size
local Hub = {}
Games.Hub = Hub

local GOLD, PLATE = Games.Gold, Games.Plate
local BADGE = {
    turn = { color = { 1.00, 0.72, 0.30 }, text = "Your turn" },
    new = { color = { 0.30, 0.84, 0.91 }, text = "New today" },
    done = { color = { 0.40, 0.86, 0.46 }, text = "Done" },
    live = { color = { 0.40, 0.70, 1.00 }, text = "In progress" },
}
local PLAYERS = { ["1"] = "Solo", ["2"] = "2 players", ["1-2"] = "1 or 2", ["2-6"] = "2 to 6", ["1-6"] = "1 to 6", ["1-4"] = "1 to 4", ["2-4"] = "2 to 4" }
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
-- cards are the same in both looks: a near-black plate with light text
local CARD = { 0.070, 0.074, 0.084 }
local SOFT = { 0.70, 0.72, 0.76 } -- secondary text
local STAT = { 0.78, 0.80, 0.83 }

-- The games that have a cover picture (media/cover-<key>.tga, 256x128). The game client can't tell us
-- whether a file exists, so a game only gets its picture if its key is listed here; the rest get their
-- theme colours behind their icon. A second entry of the same game (a daily twin, say) can borrow the
-- picture with cover = "cover-<key>".
local COVERS = {
    runner = true, skill = true, freecell = true, ["krillion-party"] = true,
    chess = true, deathroll = true, word = true, solitaire = true, krillion = true,
    hilo = true, mines = true, starfall = true, siege = true, jewel = true,
    sudoku = true, wyrm = true, runestack = true, wordforge = true,
    tables = true, broadside = true, gryphon = true,
    sketch = true, pool = true, starglass = true, icebound = true, brawl = true,
}
local function coverOf(e)
    if e.cover == false then return nil end
    local file = type(e.cover) == "string" and e.cover or ("cover-" .. e.key)
    local key = file:match("^cover%-(.+)$")
    return key and COVERS[key] and file or nil
end
local MARKS = {
    home = "gui-grid", arcade = "icon-play", classic = "ui-layers", daily = "icon-clock",
    party = "ui-party", fav = "icon-star", settings = "icon-gear",
}
local function wash(t, c, a)
    if t.SetGradient and CreateColor then
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], a), CreateColor(c[1], c[2], c[3], 0))
    else
        t:SetColorTexture(c[1], c[2], c[3], a * 0.5)
    end
end

local function playersText(e)
    local p = tostring(e.players or "1")
    return PLAYERS[p] and Addon.Tr(PLAYERS[p]) or Addon.Tr("%s players"):format((p:gsub("%-", Addon.Translated and "–" or " to ")))
end

local function syncTheme()
    if FDJ.SyncTheme and FDJ.SyncTheme() and Kit.Repaint then Kit.Repaint() end
end
-- A game's status() is asked once per showing and remembered until the next repaint, so hovering,
-- searching and switching pages never ask again.
local stCache = {}
local function statusOf(e)
    local st = stCache[e.key]
    if st == nil then
        st = false
        if e.status then
            local ok, got = pcall(e.status)
            if ok and type(got) == "table" then st = got end
        end
        stCache[e.key] = st
    end
    return st or nil
end
-- the one thing that moves here: a slow breathing fade for "your turn"
local function pulseOn(region)
    local g = region:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.5)
    a:SetDuration(0.8)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    g:SetLooping("BOUNCE")
    return g
end
local function firstSlash(e) return e.slash and e.slash[1] end

-- Every game's small picture: one of the game client's own icons, so a tile is never empty.
-- A game that isn't listed here falls back to its own draw(tile, size), then its icon, then a die.
local ICONS = "Interface\\Icons\\"
local TILE_ICON = {
    chess = "Ability_Mount_RidingHorse",
    deathroll = "INV_Misc_Dice_02",
    word = "INV_Misc_Book_09",
    solitaire = "INV_Misc_Ticket_Darkmoon_01",
    freecell = "INV_Misc_Ticket_Tarot_Stack_01",
    wordforge = "INV_Misc_Book_11",
    ["wordforge-daily"] = "INV_Misc_Book_07",
    krillion = "INV_Misc_Fish_02",
    ["krillion-party"] = "Spell_Shadow_DemonBreath",
    hilo = "INV_Misc_Coin_01",
    mines = "INV_Misc_Bomb_04",
    starfall = "Spell_Arcane_StarFire",
    ["starfall-daily"] = "Spell_Nature_StarFall",
    siege = "Ability_Warrior_ShieldWall",
    jewel = "INV_Misc_Gem_Ruby_02",
    ["jewel-daily"] = "INV_Misc_Gem_Sapphire_02",
    sudoku = "INV_Misc_StoneTablet_05",
    ["sudoku-daily"] = "INV_Misc_StoneTablet_04",
    wyrm = "INV_Misc_Head_Dragon_01",
    runestack = "INV_Misc_Rune_01",
    gryphon = "Ability_Hunter_EagleEye",
    runner = "Ability_Rogue_Sprint",
    tables = "INV_Drink_05",
    broadside = "INV_Misc_Spyglass_03",
    skill = "INV_Misc_PocketWatch_01",
    sketch = "INV_Feather_05",
}
local function iconOf(e)
    local name = TILE_ICON[e.key]
    return name and (ICONS .. name) or nil
end

-- Games with a painted picture of their own: media/icon-<key>.tga, 64x64, drawn as one set.
local ICON_ART = {
    runner = true, poker = true,
    chess = true, deathroll = true, hilo = true, word = true, krillion = true, ["krillion-party"] = true,
    solitaire = true, mines = true, starfall = true, ["starfall-daily"] = true, siege = true,
    freecell = true, wordforge = true, ["wordforge-daily"] = true,
    jewel = true, ["jewel-daily"] = true, sudoku = true, ["sudoku-daily"] = true, wyrm = true,
    runestack = true, gryphon = true, tables = true, broadside = true,
    skill = true, sketch = true, pool = true, starglass = true, icebound = true, brawl = true,
}

-- A game's art in its own 40x40 frame, scaled to the size asked for.
function Hub.Art(parent, entry, size)
    local a = CreateFrame("Frame", nil, parent)
    a:SetSize(40, 40)
    a:SetScale((size or 40) / 40)
    a.entry = entry
    function a:Fill()
        local e = self.entry
        -- a painted icon first; then the game's own drawing; then its icon; then the middle of its cover; then a stand-in
        if ICON_ART[e.key] then
            if not self.icon then
                self.icon = self:CreateTexture(nil, "ARTWORK")
                self.icon:SetPoint("CENTER")
                self.icon:SetSize(34, 34)
                self.icon:SetTexCoord(0, 1, 0, 1)
            end
            if self.iconKey ~= e.key then
                self.iconKey = e.key
                self.icon:SetTexture(MEDIA .. "icon-" .. e.key, nil, nil, "TRILINEAR")
            end
            return
        end
        if e.draw and not self.noDraw then
            -- entry.draw guards itself with its own flag: it is called on every showing
            if pcall(e.draw, self, size or 40) then self.drawn = true return end
            self.noDraw = true -- a drawing that broke gets the next picture instead
        end
        if not self.icon then
            self.icon = self:CreateTexture(nil, "ARTWORK")
            self.icon:SetPoint("CENTER")
            self.icon:SetSize(32, 32)
            local cover = not e.icon and coverOf(e)
            if cover then
                self.icon:SetTexture(MEDIA .. cover)
                self.icon:SetTexCoord(0.25, 0.75, 0, 1)
            else
                self.icon:SetTexture(e.icon or iconOf(e) or (ICONS .. "INV_Misc_Dice_01"))
                Addon.UIKit.Crop(self.icon)
            end
        end
    end
    a:Fill()
    return a
end

-- ---------------------------------------------------------------- the small card
-- The multiplayer row fits ten games plus All games. Longer lists wrap below.
-- Nothing here runs on its own: the hover pop, the glows and the "your turn" dot are animation
-- groups, and every one of them is stopped when the bar is hidden.
local fly
local fillCard, hub -- set further down
local TILE, GAP, PAD, SLOTS = 34, 4, 8, 10
local TILES_Y = 50 -- where the tiles start, under the title and the category buttons
local TILE_PLATE = { 0.118, 0.124, 0.142 } -- the dark plate a tile's picture sits on
local TILE_HOT = { 0.165, 0.172, 0.196 }
local POP = 1.07 -- how far a tile grows under the mouse

local function headButton(parent, size, glyph, tip, onClick)
    local x = CreateFrame("Button", nil, parent)
    x:SetSize(size, size)
    x.icon = Kit.Glyph(x, glyph, 14, C.muted)
    x.icon:SetPoint("CENTER")
    x:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(1, 1, 1)
        Kit.Tip(self, tip)
    end)
    x:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(C.muted[1], C.muted[2], C.muted[3])
        if GameTooltip then GameTooltip:Hide() end
    end)
    x:SetScript("OnClick", onClick)
    return x
end
-- the "allow in combat" swords, shared by the card and the full menu
local function swordsButton(parent)
    local function combatOK() return not Games.CombatHideOn() end
    local swords = headButton(parent, 20, "crisp-sword", "Games in combat", nil)
    function swords:Paint()
        local c = self.hot and C.white or (combatOK() and C.accent or C.muted)
        self.icon:SetVertexColor(c[1], c[2], c[3])
    end
    local function tip(self)
        Kit.Tip(self, "Games in combat: " .. (combatOK() and "on" or "off"),
            combatOK() and "Games stay open in combat. Click to change." or "Games close in combat. Click to change.")
    end
    swords:SetScript("OnEnter", function(self) self.hot = true self:Paint() tip(self) end)
    swords:SetScript("OnLeave", function(self)
        self.hot = false
        self:Paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    swords:SetScript("OnClick", function(self)
        FojjiCoreDB.chessCombatHide = combatOK()
        Games.Rewatch()
        self:Paint()
        if self.hot then tip(self) end
    end)
    swords:Paint()
    return swords
end
-- the "show on flights" wing: lit when the bar pops up on flight paths, struck through when it doesn't
local function wingButton(b)
    local wing = headButton(b, 20, "fc:icon-plane", "Show on flights", nil)
    function wing:Paint()
        local on = Games.FlightOn()
        local c = self.hot and C.white or (on and C.accent or C.muted)
        self.icon:SetVertexColor(c[1], c[2], c[3])
    end
    local function tip(self)
        local on = Games.FlightOn()
        Kit.Tip(self, "Show on flights: " .. (on and "on" or "off"),
            on and "This bar pops up while you fly. Click to turn that off." or "This bar stays away while you fly. Click to turn it on.")
    end
    wing:SetScript("OnEnter", function(self) self.hot = true self:Paint() tip(self) end)
    wing:SetScript("OnLeave", function(self)
        self.hot = false
        self:Paint()
        if GameTooltip then GameTooltip:Hide() end
    end)
    wing:SetScript("OnClick", function(self)
        if Games.FlightOn() then
            FojjiCoreDB.chessFlight = false
            FDJ.Print("Games won't show on flights any more. Turn them back on in the Games settings.")
            if not b.manual then
                -- it came up for this flight, so it leaves now
                if GameTooltip then GameTooltip:Hide() end
                b:Hide()
            end
        else
            FojjiCoreDB.chessFlight = nil
            FDJ.Print("Games will show on flights again.")
        end
        Hub.ApplyFlight()
        self:Paint()
        if self.hot and b:IsShown() then tip(self) end
    end)
    wing:Paint()
    return wing
end

-- The buttons along the top of the card, one per category plus favourites. It opens on your
-- favourites when you have some, otherwise on today's dailies.
local CARD_TABS = {
    { key = "fav", name = "Favourites" },
    { key = "daily" }, { key = "arcade" }, { key = "party" }, { key = "classic" },
}
local EMPTY = { fav = "Right-click a game to add it here." }
local function cardOrder(tab)
    local out, notes = {}, {}
    local fav = Games.HubStore().fav
    local function add(e)
        out[#out + 1] = e
        notes[e.key] = statusOf(e)
    end
    if tab == "fav" then
        for _, e in ipairs(Games.Each()) do if fav[e.key] then add(e) end end
    else
        for _, e in ipairs(Games.Each(tab)) do add(e) end
    end
    return out, notes
end
local function startTab()
    local fav = Games.HubStore().fav
    for _, e in ipairs(Games.Each()) do if fav[e.key] then return "fav" end end
    return "daily"
end

local function flightSpot(b)
    b:ClearAllPoints()
    local p = FojjiCoreDB and FojjiCoreDB.gamesCardPos
    if p and p.point then
        b:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x or 0, p.y or 0)
    else
        b:SetPoint("TOP", UIParent, "TOP", 0, -190)
    end
end

local function fadeIn(region, secs, from)
    local g = region:CreateAnimationGroup()
    local a = g:CreateAnimation("Alpha")
    a:SetFromAlpha(from or 0)
    a:SetToAlpha(1)
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("OUT") end
    return g
end
-- grow holds its size for as long as the mouse stays (a long end delay), shrink lets go gently
local function scaleTo(frame, from, to, secs, hold)
    local g = frame:CreateAnimationGroup()
    local a = g:CreateAnimation("Scale")
    if a.SetScaleFrom then
        a:SetScaleFrom(from, from)
        a:SetScaleTo(to, to)
    else
        a:SetScale(to / from, to / from)
    end
    if a.SetOrigin then a:SetOrigin("CENTER", 0, 0) end
    a:SetDuration(secs)
    if a.SetSmoothing then a:SetSmoothing("OUT") end
    if hold and a.SetEndDelay then a:SetEndDelay(hold) end
    g.canHold = a.SetScaleFrom ~= nil and a.SetEndDelay ~= nil
    return g
end
-- a hairline that fades out towards both ends
local function softLine(parent, color, alpha, half, layer)
    local l = Kit.Gradient(parent, "HORIZONTAL", color, 0, alpha, layer or "ARTWORK")
    local r = Kit.Gradient(parent, "HORIZONTAL", color, alpha, 0, layer or "ARTWORK")
    l:SetSize(half, 1)
    r:SetSize(half, 1)
    r:SetPoint("TOPLEFT", l, "TOPRIGHT")
    r:SetPoint("BOTTOMLEFT", l, "BOTTOMRIGHT")
    if Addon.UIKit and Addon.UIKit.PixelLine then
        Addon.UIKit.PixelLine(l)
        Addon.UIKit.PixelLine(r)
    end
    return l, r
end
local function stopAnim(g) if g and g:IsPlaying() then g:Stop() end end

local function tileHover(t, on)
    local e = t.game
    local c = e and Games.Category(e.category).color or C.accent
    if on then
        t.ring:SetVertexColor(c[1], c[2], c[3], 1)
        t.plate:SetVertexColor(TILE_HOT[1], TILE_HOT[2], TILE_HOT[3], 1)
        t.glow:SetVertexColor(c[1], c[2], c[3], 0.55)
        t.glow:Show()
        if t.grid then t.grid:SetVertexColor(1, 1, 1) end
    else
        t.ring:SetVertexColor(C.border[1], C.border[2], C.border[3], 1)
        t.plate:SetVertexColor(TILE_PLATE[1], TILE_PLATE[2], TILE_PLATE[3], 1)
        t.glow:Hide()
        if t.grid then t.grid:SetVertexColor(SOFT[1], SOFT[2], SOFT[3]) end
    end
end

-- the small card, as it always looked: a dark box, an accent line, a row of game tiles,
-- with a row of category buttons on top
local CARD_W = PAD * 2 + (SLOTS + 1) * TILE + SLOTS * GAP
local BTN_Y, BTN_H = 24, 21
local function buildCard()
    if fly then return fly end
    local b = CreateFrame("Frame", "FojjiCoreGamesFlight", UIParent)
    b:SetSize(CARD_W, TILES_Y + TILE + 6)
    b:SetFrameStrata("MEDIUM")
    if Addon.FreeWindow then Addon.FreeWindow(b) end
    b:SetMovable(true)
    b:EnableMouse(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self) self:StartMoving() end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint(1)
        FojjiCoreDB.gamesCardPos = { point = point, relPoint = relPoint, x = x, y = y }
    end)
    Kit.Fill(b, C.frame, 0.94)
    b.edges = Kit.Edge(b, C.borderDim)
    local line = b:CreateTexture(nil, "ARTWORK")
    line:SetPoint("TOPLEFT", 1, -1)
    line:SetPoint("TOPRIGHT", -1, -1)
    line:SetHeight(2)
    Kit.Paint(line, C.accent)
    local title = Kit.Text(b, "tiny", C.muted, "LEFT")
    title:SetPoint("TOPLEFT", PAD + 1, -8)
    title:SetText("GAMES")
    local x = headButton(b, 20, "ui-close", "Close", function()
        if not b.manual then b.dismissed = true end
        b.manual = nil
        b:Hide()
    end)
    x:SetPoint("TOPRIGHT", -3, -2)
    b.combat = swordsButton(b)
    b.combat:SetPoint("RIGHT", x, "LEFT", -2, 0)
    b.flight = wingButton(b)
    b.flight:SetPoint("RIGHT", b.combat, "LEFT", -2, 0)
    b.tab = "daily"
    b.tabs = {}
    local bar = CreateFrame("Frame", nil, b)
    bar:SetPoint("TOPLEFT", PAD, -BTN_Y)
    bar:SetPoint("TOPRIGHT", -PAD, -BTN_Y)
    bar:SetHeight(BTN_H)
    Kit.Line(bar, "BOTTOM", C.borderDim)
    b.bar = bar
    local span = CARD_W - PAD * 2
    for i, d in ipairs(CARD_TABS) do
        local cat = d.key ~= "fav" and Games.Category(d.key) or nil
        local color = cat and cat.color or GOLD
        local tab = CreateFrame("Button", nil, bar)
        tab.key, tab.color = d.key, color
        tab.caption = d.name or (cat and cat.name) or d.key
        tab.stroke = tab:CreateTexture(nil, "ARTWORK")
        tab.stroke:SetPoint("BOTTOM")
        Addon.UIKit.PixelLine(tab.stroke, false, 2)
        tab.stroke:SetColorTexture(color[1], color[2], color[3], 1)
        tab.stroke:Hide()
        tab.text = Kit.Text(tab, 11, SOFT, "CENTER")
        tab.text:SetPoint("CENTER", 8, 1)
        tab.text:SetText(tab.caption)
        tab.dot = Kit.Glyph(tab, MARKS[d.key], 12, color)
        function tab:Paint()
            local on = b.tab == self.key
            self.stroke:SetShown(on)
            self.dot:SetAlpha((on or self.hot) and 1 or 0.77)
            self.text:SetTone((on or self.hot) and C.white or SOFT)
        end
        tab:SetScript("OnEnter", function(self) self.hot = true self:Paint() end)
        tab:SetScript("OnLeave", function(self) self.hot = false self:Paint() end)
        tab:SetScript("OnClick", function(self)
            if b.tab == self.key then return end
            b.tab = self.key
            if GameTooltip then GameTooltip:Hide() end
            fillCard(b, true)
        end)
        tab:RegisterForDrag("LeftButton")
        tab:SetScript("OnDragStart", function() b:StartMoving() end)
        tab:SetScript("OnDragStop", function() b:GetScript("OnDragStop")(b) end)
        b.tabs[i] = tab
    end
    local function layoutTabs()
        local free, needed = 0, 0
        local segment = span / #b.tabs
        for _, tab in ipairs(b.tabs) do
            tab.text:SetText(tab.caption)
            tab.text:SetAlpha(1)
            tab.text:Show()
            tab.titleWidth = math.ceil(Addon.UIKit.FullWidth(tab.text))
            tab.minWidth = tab.titleWidth + 22
            free = free + math.max(0, segment - tab.minWidth)
            needed = needed + tab.minWidth
        end
        local left, edge = 0, 0
        for _, tab in ipairs(b.tabs) do
            local spare = math.max(0, segment - tab.minWidth)
            edge = edge + tab.minWidth + (span - needed) * (free > 0 and spare / free or 1 / #b.tabs)
            local right = math.floor(edge + 0.5)
            local w = right - left
            tab:SetSize(w, BTN_H)
            tab:ClearAllPoints()
            tab:SetPoint("TOPLEFT", left, 0)
            tab.text:SetSize(w - 16, BTN_H - 2)
            local title = math.min(w - 17, tab.titleWidth)
            tab.dot:ClearAllPoints()
            tab.dot:SetPoint("CENTER", tab, "CENTER", -math.floor(title / 2) - 3, 1)
            tab.stroke:SetWidth(title + 18)
            tab:Paint()
            left = right
        end
    end
    b:HookScript("OnShow", layoutTabs)
    Addon.UIKit.ScaleLayout(bar, layoutTabs)
    -- one line for a page with nothing on it, beside the All games tile
    b.empty = Kit.Text(b, 11, SOFT, "LEFT")
    b.empty:SetPoint("LEFT", b, "TOPLEFT", PAD + TILE + GAP + 4, -(TILES_Y + TILE / 2))
    b.tiles = {}
    b.title = title
    function b:MakeTile(i)
        local t = CreateFrame("Button", nil, b)
        t:SetSize(TILE, TILE)
        t:SetPoint("TOPLEFT", PAD + (i - 1) * (TILE + GAP), -TILES_Y)
        -- a soft light in the game's colour, only under the mouse
        t.glow = t:CreateTexture(nil, "BACKGROUND", nil, -2)
        t.glow:SetPoint("CENTER")
        t.glow:SetSize(TILE * 1.5, TILE * 1.5)
        t.glow:SetTexture(MEDIA .. "hub-tile-glow", nil, nil, "TRILINEAR")
        t.glow:SetBlendMode("ADD")
        t.glow:Hide()
        t.glowIn = fadeIn(t.glow, 0.18)
        -- a rounded plate, lit from above, inside a thin rounded frame
        t.plate = t:CreateTexture(nil, "BACKGROUND")
        t.plate:SetAllPoints()
        t.plate:SetTexture(MEDIA .. "hub-tile", nil, nil, "TRILINEAR")
        t.ring = t:CreateTexture(nil, "BORDER")
        t.ring:SetAllPoints()
        t.ring:SetTexture(MEDIA .. "hub-tile-ring", nil, nil, "TRILINEAR")
        t.arts = {}
        -- a short stroke in the category's colour under the picture
        t.rule = t:CreateTexture(nil, "OVERLAY")
        t.rule:SetPoint("BOTTOM", 0, 1)
        t.rule:SetSize(14, 2)
        t.rule:Hide()
        -- the badge dot rides on its own frame so it sits above the art and can breathe
        t.dotBox = CreateFrame("Frame", nil, t)
        t.dotBox:SetSize(11, 11)
        t.dotBox:SetPoint("TOPRIGHT", 2, 2)
        t.dotBox:SetFrameLevel(t:GetFrameLevel() + 5)
        t.dotBack = t.dotBox:CreateTexture(nil, "ARTWORK")
        t.dotBack:SetAllPoints()
        t.dotBack:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
        t.dotBack:SetVertexColor(PLATE[1], PLATE[2], PLATE[3], 1)
        t.dot = t.dotBox:CreateTexture(nil, "OVERLAY")
        t.dot:SetSize(7, 7)
        t.dot:SetPoint("CENTER")
        t.dot:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
        t.pulse = pulseOn(t.dot)
        t.dotBox:Hide()
        -- a small gold star on your favourites, top left
        t.starBox = CreateFrame("Frame", nil, t)
        t.starBox:SetSize(12, 12)
        t.starBox:SetPoint("TOPLEFT", -2, 2)
        t.starBox:SetFrameLevel(t:GetFrameLevel() + 5)
        t.starBack = t.starBox:CreateTexture(nil, "ARTWORK")
        t.starBack:SetAllPoints()
        t.starBack:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
        t.starBack:SetVertexColor(PLATE[1], PLATE[2], PLATE[3], 1)
        t.star = t.starBox:CreateTexture(nil, "OVERLAY")
        t.star:SetSize(9, 9)
        t.star:SetPoint("CENTER")
        t.star:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
        t.star:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        t.starBox:Hide()
        -- the pop under the mouse
        t.grow = scaleTo(t, 1, POP, 0.12, 3600)
        t.shrink = scaleTo(t, POP, 1, 0.14)
        t:RegisterForDrag("LeftButton")
        t:SetScript("OnDragStart", function() b:StartMoving() end)
        t:SetScript("OnDragStop", function() b:GetScript("OnDragStop")(b) end)
        t:SetScript("OnEnter", function(self)
            local e = self.game
            self.hot = true
            tileHover(self, true)
            stopAnim(self.shrink)
            stopAnim(self.glowIn)
            if Games.Motion() then self.glowIn:Play() end
            stopAnim(self.grow)
            if Games.Motion() then self.grow:Play() end
            title:SetText(e and (e.name .. "   |cffabb6c3" .. playersText(e) .. "|r") or "All games")
            if self.all then
                Kit.Tip(self, "All games", "Every game in one place.")
            elseif e then
                local st = self.status
                local bd = st and st.badge and BADGE[st.badge]
                local fav = Games.HubStore().fav[e.key]
                -- one colour a line: what the game is, its state today, your best, then the hint
                local lines = { "|cffd9dbe0" .. (e.desc or "") .. "|r" }
                if bd then
                    local bc = bd.color or bd.c or C.good
                    lines[#lines + 1] = ("|cff%02x%02x%02x%s|r"):format(math.floor(bc[1] * 255 + 0.5), math.floor(bc[2] * 255 + 0.5), math.floor(bc[3] * 255 + 0.5), st.badgeText or bd.text or "")
                end
                if st and st.stat then lines[#lines + 1] = "|cffffd24a" .. st.stat .. "|r" end
                lines[#lines + 1] = "|cff7d8089" .. (fav and "Right-click to remove from favourites" or "Right-click to add to favourites") .. "|r"
                Kit.Tip(self, (fav and "|TInterface\\Common\\FavoritesIcon:14:14|t " or "") .. e.name, lines)
            end
        end)
        t:SetScript("OnLeave", function(self)
            title:SetText("GAMES")
            self.hot = false
            tileHover(self, false)
            stopAnim(self.glowIn)
            local held = self.grow:IsPlaying()
            stopAnim(self.grow)
            if held and self.grow.canHold and self:IsVisible() then self.shrink:Play() end
            if GameTooltip then GameTooltip:Hide() end
        end)
        t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        t:SetScript("OnClick", function(self, button)
            if self.all then
                Hub.Show()
            elseif self.game and button == "RightButton" then
                local fav = Games.HubStore().fav
                local favKey = self.game.key -- filling the bar again can leave this tile empty
                fav[self.game.key] = (not fav[self.game.key]) or nil
                if GameTooltip then GameTooltip:Hide() end
                fillCard(b, true)
                if hub and hub:IsShown() and Hub.Refresh then Hub.Refresh() end
                Games.FavChanged(favKey, "hub")
            elseif self.game then
                self.game.open()
            end
        end)
        b.tiles[i] = t
    end
    b.fade = b:CreateAnimationGroup()
    local a = b.fade:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(1)
    a:SetDuration(0.25)
    if b.fade.SetToFinalAlpha then b.fade:SetToFinalAlpha(true) end
    b:HookScript("OnHide", function(self)
        title:SetText("GAMES")
        for _, tab in ipairs(self.tabs) do tab.hot = nil end
        for _, t in ipairs(self.tiles) do
            stopAnim(t.pulse)
            stopAnim(t.grow)
            stopAnim(t.shrink)
            stopAnim(t.glowIn)
            if t.hot then
                t.hot = false
                tileHover(t, false)
            end
        end
    end)
    b:Hide()
    fly = b
    if Games.Chess and Games.Chess._card then Games.Chess._card(b) end
    return b
end

-- Every painted icon can reuse a single frame per slot. Reserve separate
-- frames only for custom drawings that can have their own child regions.
local function slotArt(owner, e, size)
    local key = ICON_ART[e.key] and 1 or e.key
    local art = owner.arts[key]
    if not art then
        art = Hub.Art(owner, e, size)
        owner.arts[key] = art
        return art, true
    end
    art.entry = e
    art:Fill()
    return art, false
end

function fillCard(b, keep)
    if not keep then wipe(stCache) end
    local list, notes = cardOrder(b.tab)
    for _, tab in ipairs(b.tabs) do tab:Paint() end
    b.empty:SetText(#list == 0 and (EMPTY[b.tab] or "No games here yet.") or "")
    local fav = Games.HubStore().fav
    local n, cols = #list + 1, SLOTS + 1
    local rows = math.ceil(n / cols)
    b:SetHeight(TILES_Y + TILE + 6 + (rows - 1) * (TILE + GAP))
    for i = #b.tiles + 1, n do b:MakeTile(i) end
    for i, t in ipairs(b.tiles) do
        local e = list[i]
        for _, art in pairs(t.arts) do art:Hide() end
        t.game, t.status, t.all = e, e and notes[e.key] or nil, false
        if e then
            local art, fresh = slotArt(t, e, TILE)
            if fresh then art:SetPoint("CENTER") end
            art:Show()
            t.starBox:SetShown(fav[e.key] and true or false)
            local cat = Games.Category(e.category)
            t.rule:SetColorTexture(cat.color[1], cat.color[2], cat.color[3], 1)
            t.rule:Show()
            tileHover(t, t.hot == true)
            local st = t.status
            local bd = st and st.badge and BADGE[st.badge]
            local turn = false
            if bd and st.badge ~= "done" then
                t.dot:SetVertexColor(bd.color[1], bd.color[2], bd.color[3], 1)
                t.dotBox:Show()
                turn = st.badge == "turn"
            else
                t.dotBox:Hide()
            end
            if turn and Games.Motion() then
                if not t.pulse:IsPlaying() then t.pulse:Play() end
            elseif t.pulse:IsPlaying() then
                t.pulse:Stop()
            end
            t:Show()
        elseif i == #list + 1 then
            -- the tile after the last game opens the full menu
            t.all = true
            if not t.grid then
                t.grid = t:CreateTexture(nil, "ARTWORK")
                t.grid:SetPoint("CENTER")
                t.grid:SetSize(20, 20)
                t.grid:SetTexture(MEDIA .. "gui-grid", nil, nil, "TRILINEAR")
                t.grid:SetVertexColor(SOFT[1], SOFT[2], SOFT[3])
            end
            t.grid:Show()
            t.starBox:Hide()
            t.rule:Hide()
            tileHover(t, t.hot == true)
            t.dotBox:Hide()
            if t.pulse:IsPlaying() then t.pulse:Stop() end
            t:Show()
        else
            if t.pulse:IsPlaying() then t.pulse:Stop() end
            t:Hide()
        end
        if t.grid and not t.all then t.grid:Hide() end
        if t.hot then
            b.title:SetText(e and (e.name .. "   |cffabb6c3" .. playersText(e) .. "|r") or t.all and "All games" or "GAMES")
        end
    end
    -- Balance the last row when a large favourites list wraps.
    for i = 1, n do
        local row = math.floor((i - 1) / cols)
        local count = math.min(cols, n - row * cols)
        local x0 = n == 1 and PAD or math.floor((b:GetWidth() - count * (TILE + GAP) + GAP) / 2)
        local t = b.tiles[i]
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", x0 + (i - 1) % cols * (TILE + GAP), -TILES_Y - row * (TILE + GAP))
    end
end
local function showCard(b)
    syncTheme()
    b.tab = startTab()
    fillCard(b)
    if b.combat then b.combat:Paint() end
    if b.flight and b.flight.Paint then b.flight:Paint() end
    b:Show()
    b.fade:Stop()
    if Games.Motion() then b:SetAlpha(0) b.fade:Play() else b:SetAlpha(1) end
end

local function onTaxi() return UnitOnTaxi and UnitOnTaxi("player") end
local flightCheck
local landWatch
local function watchLanding(on)
    if on and not landWatch then
        landWatch = C_Timer.NewTicker(1, function() if not onTaxi() then flightCheck() end end)
    elseif not on and landWatch then
        landWatch:Cancel()
        landWatch = nil
    end
end
function flightCheck()
    local on = Games.FlightOn() and onTaxi()
    if on then
        local b = buildCard()
        if not b:IsShown() and not b.dismissed then
            b.manual = nil
            flightSpot(b)
            showCard(b)
        end
        watchLanding(true)
    else
        if fly and not fly.manual then fly:Hide() fly.dismissed = nil end
        watchLanding(false)
    end
end

local function raidInvites()
    if not FDJ.Quiet() or Games.Fighting() then return end
    if Games.Duel then Games.Duel.ShowAsks(true) end
    if Games.Deathroll and Games.Deathroll.PopupsOn() then Games.Deathroll.ShowAsks(true) end
end

function Hub.ShowCard()
    local b = buildCard()
    if b:IsShown() and b.manual then b:Hide() return end
    b.manual, b.dismissed = true, nil
    flightSpot(b)
    showCard(b)
    raidInvites()
end
local flightEvents = CreateFrame("Frame")
flightEvents:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_CONTROL_LOST" then
        if onTaxi() then flightCheck() else C_Timer.After(1.5, flightCheck) end
    else
        flightCheck()
    end
end)
function Hub.ApplyFlight()
    if Games.FlightOn() then
        flightEvents:RegisterEvent("PLAYER_CONTROL_LOST")
        flightEvents:RegisterEvent("PLAYER_CONTROL_GAINED")
        flightEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
    else
        flightEvents:UnregisterAllEvents()
    end
    flightCheck()
end
FDJ:On("PLAYER_LOGIN", Hub.ApplyFlight)
Hub._flightCheck = function() flightCheck() end
Hub._card = function() return fly end

-- ---------------------------------------------------------------- the full menu
-- (hub is declared with the small card above)
local CARD_W, CARD_H, CARD_GAP, COLS = 180, 150, 12, 3
local CHIP_W, CHIP_H, CHIP_GAP, CHIPS = 135, 52, 8, 4
local RAIL_W, SIDE = 160, 16
local WIDE = COLS * CARD_W + (COLS - 1) * CARD_GAP -- 564: the width everything lines up to

local function matches(e, q)
    if q == "" then return true end
    if e.name:lower():find(q, 1, true) then return true end
    if Addon.Tr(e.name):lower():find(q, 1, true) then return true end
    if e.desc and Addon.Tr(e.desc):lower():find(q, 1, true) then return true end
    if e.desc and e.desc:lower():find(q, 1, true) then return true end
    if e.cardDesc and e.cardDesc:lower():find(q, 1, true) then return true end
    for _, w in ipairs(e.slash or {}) do if tostring(w):lower():find(q, 1, true) then return true end end
    return false
end
local function clickSound()
    if PlaySoundFile and Games.SoundsOn() then pcall(PlaySoundFile, MEDIA .. "arc-click.ogg", "Master") end
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function setText(fs, text)
    if fs.shownText ~= text then
        fs.shownText = text
        fs:SetText(text)
    end
end

-- hover only touches the edge, the brightness and the star: no status call, no relayout
local function hoverCard(card)
    local e = card.entry
    if not e then return end
    local cat = Games.Category(e.category)
    local fav = Games.HubStore().fav[e.key]
    local hot = card.hot
    card.star.icon:SetVertexColor(fav and GOLD[1] or 0.86, fav and GOLD[2] or 0.87, fav and GOLD[3] or 0.90, 1)
    card.star:SetAlpha((fav or hot) and 1 or 0)
    card.play:SetShown(hot and not card.badge:IsShown())
    card.cover:SetAlpha(hot and 1 or 0.92)
    card.wash:SetAlpha(hot and 1 or 0.88)
    card.fill:SetColorTexture(CARD[1] + (hot and 0.025 or 0), CARD[2] + (hot and 0.025 or 0), CARD[3] + (hot and 0.03 or 0), 0.97)
    Kit.EdgeColor(card, hot and cat.color or C.borderDim, 1)
end

local function paintCard(card)
    local e = card.entry
    if not e then return end
    local cat = Games.Category(e.category)
    local st = statusOf(e)
    wash(card.rule, cat.color, 0.96)
    card.play.icon:SetVertexColor(cat.color[1], cat.color[2], cat.color[3], 1)
    Games.Stage.Fit(card.name, Addon.Tr(e.name), 14, CARD_W - 20, 11)
    card.desc:SetText(e.cardDesc or e.desc or "")
    local players = playersText(e)
    local stat = st and st.stat or ""
    local space = CARD_W - 25 - Addon.UIKit.TextWidth(players, 11)
    card.players:SetText(players)
    Games.Stage.Fit(card.stat, stat, 11, space, 10)
    card.stat:SetShown(Addon.UIKit.FullWidth(card.stat) <= space)
    local bd = st and st.badge and st.badge ~= "new" and BADGE[st.badge]
    if bd then
        local text = st.badgeText or bd.text
        card.badge.text:SetText(text)
        card.badge.text:SetTextColor(bd.color[1], bd.color[2], bd.color[3])
        card.badge:SetEdge(bd.color[1], bd.color[2], bd.color[3], 1)
        local tick = st.badge == "done"
        card.badge.tick:SetShown(tick)
        card.badge.text:ClearAllPoints()
        card.badge.text:SetPoint("CENTER", tick and 7 or 0, 0)
        card.badge:SetWidth((card.badge.text:GetStringWidth() or 50) + (tick and 28 or 14))
        card.badge:Show()
        if st.badge == "turn" and Games.Motion() then
            if not card.badge.pulse:IsPlaying() then card.badge.pulse:Play() end
        elseif card.badge.pulse:IsPlaying() then
            card.badge.pulse:Stop()
        end
    else
        if card.badge.pulse:IsPlaying() then card.badge.pulse:Stop() end
        card.badge:Hide()
    end
    -- cover: the game's own picture if it has one, else its colours behind its icon
    for _, art in pairs(card.arts) do art:Hide() end
    local file = coverOf(e)
    if file then
        card.cover:SetTexture(MEDIA .. file)
        card.cover:Show()
        card.wash:Hide()
        card.glow:Hide()
    else
        local th = Games.Themes[e.theme or e.key] or Games.Themes.hub
        local a, hd = th.accent, th.head
        if card.wash.SetGradient and CreateColor then
            pcall(card.wash.SetGradient, card.wash, "VERTICAL",
                CreateColor(hd[1] * 0.7, hd[2] * 0.7, hd[3] * 0.7, 1),
                CreateColor(hd[1] + a[1] * 0.30, hd[2] + a[2] * 0.30, hd[3] + a[3] * 0.30, 1))
        else
            card.wash:SetColorTexture(hd[1] + a[1] * 0.12, hd[2] + a[2] * 0.12, hd[3] + a[3] * 0.12, 1)
        end
        card.glow:SetVertexColor(a[1], a[2], a[3], 0.30)
        card.cover:Hide()
        card.wash:Show()
        card.glow:Show()
        local art, fresh = slotArt(card, e, 44)
        if fresh then art:SetPoint("CENTER", card.wash, "CENTER", 0, 8 * 40 / 44) end
        art:Show()
    end
    hoverCard(card)
end

local function toggleFav(e)
    local fav = Games.HubStore().fav
    fav[e.key] = (not fav[e.key]) and true or nil
    Hub.Refresh(e.key)
    Games.FavChanged(e.key, "hub")
end
local function gameTip(owner, e, st)
    local word = firstSlash(e)
    local bd = st and st.badge and BADGE[st.badge]
    local lines = { e.desc or "" }
    if st and st.stat and st.stat ~= "" then lines[#lines + 1] = st.stat end
    if bd then lines[#lines + 1] = st.badgeText or bd.text end
    if word then lines[#lines + 1] = Addon.Tr("Type /fc %s"):format(word) end
    Kit.Tip(owner, e.name, lines)
end

local function newCard(parent)
    local card = CreateFrame("Button", nil, parent)
    card:SetSize(CARD_W, CARD_H)
    card.fill = card:CreateTexture(nil, "BACKGROUND")
    card.fill:SetAllPoints()
    card.fill:SetColorTexture(CARD[1], CARD[2], CARD[3], 0.97)
    Kit.Edge(card, C.borderDim)
    card.rule = card:CreateTexture(nil, "ARTWORK", nil, 4)
    card.rule:SetPoint("TOPLEFT", 1, -1)
    card.rule:SetPoint("TOPRIGHT", -1, -1)
    Addon.UIKit.PixelLine(card.rule, false, 2)
    -- two layers, so a picture is never tinted by the colours of the card that used this slot before
    card.wash = card:CreateTexture(nil, "ARTWORK", nil, 0)
    card.wash:SetPoint("TOPLEFT", 1, -3)
    card.wash:SetPoint("TOPRIGHT", -1, -3)
    card.wash:SetHeight(89)
    card.wash:SetColorTexture(1, 1, 1, 1)
    card.cover = card:CreateTexture(nil, "ARTWORK", nil, 1)
    card.cover:SetAllPoints(card.wash)
    card.glow = card:CreateTexture(nil, "ARTWORK", nil, 1)
    card.glow:SetTexture(UI .. "glow-soft")
    card.glow:SetBlendMode("ADD")
    card.glow:SetSize(150, 84)
    card.glow:SetPoint("CENTER", card.wash, "CENTER", 0, 8)
    -- the name sits on the cover, on a dark plate that fades in from clear
    card.shade = card:CreateTexture(nil, "ARTWORK", nil, 3)
    card.shade:SetTexture(MEDIA .. "hub-shade")
    card.shade:SetPoint("BOTTOMLEFT", card.wash, "BOTTOMLEFT")
    card.shade:SetPoint("BOTTOMRIGHT", card.wash, "BOTTOMRIGHT")
    card.shade:SetHeight(46)
    card.arts = {}
    card.name = Kit.Text(card, 14, C.white, "LEFT")
    card.name:SetPoint("BOTTOMLEFT", card.wash, "BOTTOMLEFT", 8, 6)
    card.name:SetPoint("RIGHT", card, "RIGHT", -9, 0)
    card.name:SetShadowColor(0, 0, 0, 0.9)
    card.desc = Kit.Text(card, 11, SOFT, "LEFT")
    card.desc:SetPoint("TOPLEFT", 9, -98)
    card.desc:SetWidth(CARD_W - 18)
    card.desc:SetJustifyV("TOP")
    card.desc:SetWordWrap(true)
    if card.desc.SetMaxLines then card.desc:SetMaxLines(2) end
    if card.desc.SetSpacing then card.desc:SetSpacing(1) end
    card.play = CreateFrame("Frame", nil, card)
    card.play:SetPoint("TOPRIGHT", -7, -8)
    card.play:SetSize(22, 22)
    card.play.fill = Kit.Fill(card.play, PLATE, 0.93)
    card.play.icon = Kit.Glyph(card.play, "icon-play", 14)
    card.play.icon:SetPoint("CENTER")
    card.players = Kit.Text(card, 11, SOFT, "RIGHT")
    card.players:SetPoint("BOTTOMRIGHT", -9, 8)
    card.stat = Kit.Text(card, 11, STAT, "LEFT")
    card.stat:SetPoint("BOTTOMLEFT", 9, 8)
    card.badge = Games.Chip(card, 70, 20)
    card.badge:SetPoint("TOPRIGHT", -6, -8)
    card.badge:SetFrameLevel(card:GetFrameLevel() + 3)
    card.badge.tick = card.badge:CreateTexture(nil, "OVERLAY")
    card.badge.tick:SetSize(12, 12)
    card.badge.tick:SetPoint("LEFT", 6, 0)
    card.badge.tick:SetTexture(MEDIA .. "hub-tick", nil, nil, "TRILINEAR")
    card.badge.tick:SetVertexColor(BADGE.done.color[1], BADGE.done.color[2], BADGE.done.color[3])
    card.badge.tick:Hide()
    card.badge.pulse = pulseOn(card.badge)
    card.star = CreateFrame("Button", nil, card)
    card.star:SetSize(24, 24)
    card.star:SetPoint("TOPLEFT", 5, -7)
    card.star:SetFrameLevel(card:GetFrameLevel() + 4)
    card.star.plate = card.star:CreateTexture(nil, "BACKGROUND")
    card.star.plate:SetAllPoints()
    card.star.plate:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
    card.star.plate:SetVertexColor(PLATE[1], PLATE[2], PLATE[3], 0.82)
    card.star.icon = card.star:CreateTexture(nil, "ARTWORK")
    card.star.icon:SetPoint("CENTER")
    card.star.icon:SetSize(16, 16)
    card.star.icon:SetTexture(MEDIA .. "gui-star", nil, nil, "TRILINEAR")
    card.star:SetScript("OnClick", function(self)
        if not card.entry then return end
        local adding = not Games.HubStore().fav[card.entry.key]
        if adding then Games.Glint(self, "gold", 29, true) end
        clickSound()
        toggleFav(card.entry)
    end)
    card.star:SetScript("OnEnter", function(self)
        card.hot = true
        hoverCard(card)
        local fav = card.entry and Games.HubStore().fav[card.entry.key]
        Kit.Tip(self, fav and "Remove from favourites" or "Add to favourites", "Favourites show up first.")
    end)
    card.star:SetScript("OnLeave", function()
        card.hot = card:IsMouseOver() and true or false
        hoverCard(card)
        hideTip()
    end)
    card:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    card:SetScript("OnEnter", function(self)
        self.hot = true
        hoverCard(self)
        if self.entry then gameTip(self, self.entry, statusOf(self.entry)) end
    end)
    card:SetScript("OnLeave", function(self)
        self.hot = false
        hoverCard(self)
        hideTip()
    end)
    card:SetScript("OnClick", function(self, button)
        local e = self.entry
        if not e then return end
        if button == "RightButton" then toggleFav(e) return end
        clickSound()
        e.open()
    end)
    return card
end

-- "Jump back in": a small chip per recent game
local layout -- set further down
local function paintChip(chip)
    local e = chip.entry
    if not e then return end
    local cat = Games.Category(e.category)
    local st = statusOf(e)
    Games.Stage.Fit(chip.name, Addon.Tr(e.name), 12, CHIP_W - 51, 10)
    local stat = st and st.stat
    chip.stat:SetText(stat and Addon.UIKit.TextWidth(stat, 11) <= CHIP_W - 51 and stat or cat.name)
    wash(chip.rule, cat.color, chip.hot and 0.24 or 0.12)
    for _, art in pairs(chip.arts) do art:Hide() end
    local art, fresh = slotArt(chip, e, 34)
    if fresh then art:SetPoint("LEFT", chip, "LEFT", 8, 0) end
    art:Show()
    local bd = st and st.badge and st.badge ~= "done" and BADGE[st.badge]
    if bd then
        chip.dot:SetVertexColor(bd.color[1], bd.color[2], bd.color[3], 1)
        chip.dot:Show()
    else
        chip.dot:Hide()
    end
    Kit.EdgeColor(chip, chip.hot and cat.color or C.borderDim, 1)
    chip.fill:SetColorTexture(CARD[1] + (chip.hot and 0.03 or 0), CARD[2] + (chip.hot and 0.03 or 0), CARD[3] + (chip.hot and 0.035 or 0), 0.97)
end
local function newChip(parent)
    local chip = CreateFrame("Button", nil, parent)
    chip:SetSize(CHIP_W, CHIP_H)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints()
    Kit.Edge(chip, C.borderDim)
    chip.rule = chip:CreateTexture(nil, "ARTWORK")
    chip.rule:SetPoint("TOPLEFT", 1, -1)
    chip.rule:SetPoint("BOTTOMRIGHT", -1, 1)
    chip.arts = {}
    chip.name = Kit.Text(chip, 12, C.white, "LEFT")
    chip.name:SetPoint("TOPLEFT", 45, -14)
    chip.name:SetWidth(CHIP_W - 51)
    chip.stat = Kit.Text(chip, 11, SOFT, "LEFT")
    chip.stat:SetPoint("TOPLEFT", 45, -30)
    chip.stat:SetPoint("RIGHT", -6, 0)
    chip.dot = chip:CreateTexture(nil, "OVERLAY")
    chip.dot:SetSize(8, 8)
    chip.dot:SetPoint("TOPLEFT", 33, -8)
    chip.dot:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
    chip.dot:Hide()
    chip:SetScript("OnEnter", function(self)
        self.hot = true
        paintChip(self)
        if self.entry then gameTip(self, self.entry, statusOf(self.entry)) end
    end)
    chip:SetScript("OnLeave", function(self)
        self.hot = false
        paintChip(self)
        hideTip()
    end)
    chip:SetScript("OnClick", function(self)
        if not self.entry then return end
        clickSound()
        self.entry.open()
    end)
    -- a small x to take the game off this list
    chip.x = CreateFrame("Button", nil, chip)
    chip.x:SetSize(15, 14)
    chip.x:SetPoint("TOPRIGHT", -1, -1)
    chip.x:SetFrameLevel(chip:GetFrameLevel() + 3)
    chip.x.icon = chip.x:CreateTexture(nil, "OVERLAY")
    chip.x.icon:SetPoint("CENTER")
    chip.x.icon:SetSize(9, 9)
    chip.x.icon:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\close-cross")
    chip.x.icon:SetVertexColor(SOFT[1], SOFT[2], SOFT[3])
    chip.x:SetScript("OnEnter", function(self)
        self.icon:SetVertexColor(1, 1, 1)
        Kit.Tip(self, "Remove from this list")
    end)
    chip.x:SetScript("OnLeave", function(self)
        self.icon:SetVertexColor(SOFT[1], SOFT[2], SOFT[3])
        hideTip()
    end)
    chip.x:SetScript("OnClick", function(self)
        local e = self:GetParent().entry
        if not e then return end
        local recent = Games.HubStore().recent
        for i = #recent, 1, -1 do if recent[i] == e.key then table.remove(recent, i) end end
        hideTip()
        if layout then layout(true) end
    end)
    return chip
end

-- "Today": a ringed pip per daily game, a green tick on the ones already done
local function paintPip(pip)
    local e = pip.entry
    if not e then return end
    local st = statusOf(e)
    local done = st and st.badge == "done"
    local c = done and BADGE.done.color or BADGE.new.color
    pip.done = done
    pip.ring:SetVertexColor(c[1], c[2], c[3], (done or pip.hot) and 1 or 0.75)
    pip.tickPlate:SetShown(done)
    pip.tick:SetShown(done)
    for _, art in pairs(pip.arts) do art:Hide() end
    local art, fresh = slotArt(pip, e, 18)
    if fresh then art:SetPoint("CENTER") end
    art:Show()
end
local function newPip(parent)
    local pip = CreateFrame("Button", nil, parent)
    pip:SetSize(26, 26)
    pip.back = pip:CreateTexture(nil, "BACKGROUND")
    pip.back:SetAllPoints()
    pip.back:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
    pip.back:SetVertexColor(PLATE[1], PLATE[2], PLATE[3], 1)
    pip.ring = pip:CreateTexture(nil, "OVERLAY")
    pip.ring:SetPoint("TOPLEFT", -2, 2)
    pip.ring:SetPoint("BOTTOMRIGHT", 2, -2)
    pip.ring:SetTexture(MEDIA .. "hub-ring", nil, nil, "TRILINEAR")
    pip.tickPlate = pip:CreateTexture(nil, "OVERLAY", nil, 2)
    pip.tickPlate:SetSize(14, 14)
    pip.tickPlate:SetPoint("BOTTOMRIGHT", 5, -4)
    pip.tickPlate:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
    pip.tickPlate:SetVertexColor(0.10, 0.30, 0.14, 1)
    pip.tick = pip:CreateTexture(nil, "OVERLAY", nil, 3)
    pip.tick:SetSize(10, 10)
    pip.tick:SetPoint("CENTER", pip.tickPlate, "CENTER")
    pip.tick:SetTexture(MEDIA .. "hub-tick", nil, nil, "TRILINEAR")
    pip.tick:SetVertexColor(0.62, 1.00, 0.66, 1)
    pip.arts = {}
    pip:SetScript("OnEnter", function(self)
        self.hot = true
        paintPip(self)
        if self.entry then Kit.Tip(self, self.entry.name, { self.done and "Done for today." or "Ready to play.", self.entry.desc }) end
    end)
    pip:SetScript("OnLeave", function(self)
        self.hot = false
        paintPip(self)
        hideTip()
    end)
    pip:SetScript("OnClick", function(self)
        if not self.entry then return end
        clickSound()
        self.entry.open()
    end)
    return pip
end
local function nextText()
    local _, left = Games.NextIn()
    left = tonumber(left) or 0
    local h, m = math.floor(left / 3600), math.floor(left / 60) % 60
    if h > 0 then return Addon.Tr("Next in %dh %02dm"):format(h, m) end
    if m > 0 then return Addon.Tr("Next in %dm"):format(m) end
    return "Next in under a minute"
end
local function paintToday(f)
    local strip = f.today
    local list = Games.Each("daily")
    local done = 0
    for _, e in ipairs(list) do
        local st = statusOf(e)
        if st and st.badge == "done" then done = done + 1 end
    end
    setText(strip.count, done >= #list and (#list == 1 and "Done for today" or Addon.Tr("All %d done today"):format(#list)) or Addon.Tr("%d of %d done today"):format(done, #list))
    strip.count:SetTextColor(done >= #list and BADGE.done.color[1] or 1, done >= #list and BADGE.done.color[2] or 1, done >= #list and BADGE.done.color[3] or 1)
    setText(strip.next, nextText())
    setText(f.banner.count, strip.count:GetText())
end

function layout(keep)
    local f = hub
    if not f then return end
    if not keep then wipe(stCache) end
    local store = Games.HubStore()
    local tab = f.tab or "home"
    local q = (f.search and f.search:GetText() or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    f.cards:Reset()
    f.heads:Reset()
    f.chips:Reset()
    f.pips:Reset()
    f.today:Hide()
    f.banner:Hide()
    f.day = Games.Today()
    local content, y, shown = f.scroll.content, 12, 0
    local function section(title, color, note)
        local h = f.heads:Get()
        h:SetParent(content)
        h:SetPoint("TOPLEFT", content, "TOPLEFT", SIDE, -y)
        h:SetWidth(WIDE)
        h.text:SetText(title)
        h.pip:SetColorTexture(color[1], color[2], color[3], 1)
        h.note:SetText(note or "")
        y = y + 28
    end
    local function grid(list)
        local n = 0
        for _, e in ipairs(list) do
            if matches(e, q) then
                local card = f.cards:Get()
                card:SetParent(content)
                card.entry = e
                local col, row = n % COLS, math.floor(n / COLS)
                card:SetPoint("TOPLEFT", content, "TOPLEFT", SIDE + col * (CARD_W + CARD_GAP), -(y + row * (CARD_H + CARD_GAP)))
                card.hot = card:IsMouseOver() and true or false
                paintCard(card)
                n = n + 1
            end
        end
        if n > 0 then y = y + math.ceil(n / COLS) * (CARD_H + CARD_GAP) + 10 end
        shown = shown + n
        return n
    end
    local function countOf(list)
        local n = 0
        for _, e in ipairs(list) do if matches(e, q) then n = n + 1 end end
        return n
    end
    local function category(cat)
        local list = Games.Each(cat.key)
        local n = countOf(list)
        if n == 0 then return end
        section(cat.name:upper(), cat.color, n == 1 and "1 game" or (n .. " games"))
        grid(list)
    end
    local function picked(keys, title, color)
        local list = {}
        for _, k in ipairs(keys) do
            local e = Games.registry[k]
            if e and matches(e, q) then list[#list + 1] = e end
        end
        if #list == 0 then return end
        section(title, color)
        grid(list)
    end
    local favs = {}
    for _, e in ipairs(Games.Each()) do if store.fav[e.key] then favs[#favs + 1] = e.key end end

    if q ~= "" then
        for _, cat in ipairs(Games.Categories) do category(cat) end
    elseif tab == "home" then
        -- jump back in
        local n = 0
        for _, k in ipairs(store.recent) do
            local e = Games.registry[k]
            if e and n < CHIPS then
                if n == 0 then section("JUMP BACK IN", C.accent) end
                local chip = f.chips:Get()
                chip:SetParent(content)
                chip.entry, chip.hot = e, false
                chip:SetPoint("TOPLEFT", content, "TOPLEFT", SIDE + n * (CHIP_W + CHIP_GAP), -y)
                paintChip(chip)
                n = n + 1
            end
        end
        if n > 0 then y = y + CHIP_H + 16 end
        -- today
        local daily = Games.Each("daily")
        if #daily > 0 then
            local cat = Games.Category("daily")
            section("TODAY", cat.color)
            local strip = f.today
            strip:SetParent(content)
            strip:ClearAllPoints()
            strip:SetPoint("TOPLEFT", content, "TOPLEFT", SIDE, -y)
            strip:Show()
            for i, e in ipairs(daily) do
                if i > 9 then break end
                local pip = f.pips:Get()
                pip:SetParent(strip)
                pip.entry, pip.hot = e, false
                pip:SetPoint("LEFT", strip, "LEFT", 14 + (i - 1) * 38, 0)
                paintPip(pip)
            end
            paintToday(f)
            y = y + 46 + 16
        end
        picked(favs, "FAVOURITES", GOLD)
        for _, cat in ipairs(Games.Categories) do category(cat) end
    elseif tab == "fav" then
        picked(favs, "FAVOURITES", GOLD)
    else
        local cat = Games.Category(tab)
        local b = f.banner
        b:SetParent(content)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", content, "TOPLEFT", SIDE, -y)
        b.bar:SetColorTexture(cat.color[1], cat.color[2], cat.color[3], 1)
        b.title:SetText(cat.name)
        b.blurb:SetText(cat.blurb or "")
        if tab == "daily" then paintToday(f) end
        b.count:SetShown(tab == "daily")
        b:Show()
        y = y + 52
        grid(Games.Each(cat.key))
    end
    f.empty:SetText(shown == 0 and (q ~= "" and "No games match that."
        or tab == "fav" and "No favourites yet.\nClick a game's star to add one."
        or "No games here yet.") or "")
    f.scroll:SetContentHeight(y + 6)
    -- the rail: counts, the chosen row, and a dot where something is waiting
    for _, row in ipairs(f.rail) do
        local on = row.key == tab and q == ""
        row.on = on
        row.bar:SetShown(on)
        row.fill:SetAlpha(on and 1 or 0)
        row.label:SetTextColor(on and 1 or C.tab[1], on and 1 or C.tab[2], on and 1 or C.tab[3])
        if row.cat then
            local list, waiting = Games.Each(row.key), false
            setText(row.count, tostring(#list))
            for _, e in ipairs(list) do
                local st = statusOf(e)
                if st and (st.badge == "turn" or st.badge == "new") then waiting = true break end
            end
            row.dot:SetShown(waiting)
        elseif row.key == "fav" then
            setText(row.count, #favs > 0 and tostring(#favs) or "")
        end
    end
    if f.combat then f.combat:Paint() end
end

local function buildHub()
    if hub then return hub end
    local f = Kit.Window("FojjiCoreGamesHub", "Games", 760, 560)
    hub = f
    f:SetFrameStrata("HIGH")
    Games.Window(f)
    f.tab = Games.HubStore().tab or "home"
    local topInset = 39

    -- header: search and the combat toggle
    f.search = Kit.Input(f.head, 180, 24, "Search games", function() if f:IsVisible() then f.scroll:To(0) layout(true) end end, nil, "fc:icon-search")
    f.combat = swordsButton(f.head)
    if f.nativeChrome or not f.close then
        f.combat:SetPoint("RIGHT", f.head, "RIGHT", f.nativeChrome and -30 or -10, 0)
    else
        f.combat:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
    end
    f.search:SetPoint("RIGHT", f.combat, "LEFT", -8, 0)

    -- rail
    local rail = CreateFrame("Frame", nil, f)
    rail:SetPoint("TOPLEFT", 1, -topInset)
    rail:SetPoint("BOTTOMLEFT", 1, 1)
    rail:SetWidth(RAIL_W)
    Kit.Fill(rail, C.sidebar, 0.96)
    Kit.Line(rail, "RIGHT", C.borderDim)
    f.rail = {}
    local function railRow(key, label, color, y, onClick, tip)
        local row = CreateFrame("Button", nil, rail)
        row:SetHeight(34)
        row:SetPoint("TOPLEFT", 0, y)
        row:SetPoint("TOPRIGHT", -1, y)
        row.key = key
        row.fill = row:CreateTexture(nil, "BACKGROUND")
        row.fill:SetAllPoints()
        wash(row.fill, color, 0.24)
        row.fill:SetAlpha(0)
        row.hover = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.hover:SetAllPoints()
        row.hover:SetColorTexture(1, 1, 1, 0.045)
        row.hover:Hide()
        row.bar = row:CreateTexture(nil, "ARTWORK")
        row.bar:SetPoint("TOPLEFT", 0, -3)
        row.bar:SetPoint("BOTTOMLEFT", 0, 3)
        Addon.UIKit.PixelLine(row.bar, true, 2)
        row.bar:SetColorTexture(color[1], color[2], color[3], 1)
        row.bar:Hide()
        row.pip = Kit.Glyph(row, MARKS[key], 15, color)
        row.pip:SetPoint("LEFT", 12, 0)
        row.label = Kit.Text(row, "normal", C.tab, "LEFT")
        row.label:SetPoint("LEFT", 34, 0)
        Games.Stage.Fit(row.label, Addon.Tr(label), 13, RAIL_W - 74, 10)
        row.count = Kit.Text(row, "small", C.muted, "RIGHT")
        row.count:SetPoint("RIGHT", -12, 0)
        row.dot = row:CreateTexture(nil, "OVERLAY")
        row.dot:SetSize(6, 6)
        row.dot:SetPoint("RIGHT", row, "RIGHT", -32, 0)
        row.dot:SetTexture(MEDIA .. "hub-disc", nil, nil, "TRILINEAR")
        row.dot:SetVertexColor(BADGE.turn.color[1], BADGE.turn.color[2], BADGE.turn.color[3], 1)
        row.dot:Hide()
        row:SetScript("OnEnter", function(self)
            self.hover:Show()
            if not self.on then self.label:SetTextColor(1, 1, 1) end
            if tip then Kit.Tip(self, label, tip) end
        end)
        row:SetScript("OnLeave", function(self)
            self.hover:Hide()
            if not self.on then self.label:SetTextColor(C.tab[1], C.tab[2], C.tab[3]) end
            hideTip()
        end)
        row:SetScript("OnClick", onClick or function()
            f.tab = key
            Games.HubStore().tab = key
            if f.search:GetText() ~= "" then f.search:SetText("") end
            f.search:ClearFocus()
            f.scroll:To(0)
            layout(true)
        end)
        return row
    end
    local y = -8
    f.rail[#f.rail + 1] = railRow("home", "Home", C.accent, y)
    y = y - 34
    for _, cat in ipairs(Games.Categories) do
        local row = railRow(cat.key, cat.name, cat.color, y, nil, cat.blurb)
        row.cat = cat
        f.rail[#f.rail + 1] = row
        y = y - 34
    end
    f.rail[#f.rail + 1] = railRow("fav", "Favourites", GOLD, y)
    local settings = railRow("settings", "Settings", C.muted, 0, function()
        if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("games") end
    end, "Sounds, flights and combat.")
    settings:ClearAllPoints()
    settings:SetPoint("BOTTOMLEFT", 0, 8)
    settings:SetPoint("BOTTOMRIGHT", -1, 8)
    Kit.Line(settings, "TOP", C.borderDim)
    f.settings = settings

    -- content
    local body = CreateFrame("Frame", nil, f)
    body:SetPoint("TOPLEFT", RAIL_W + 1, -topInset)
    body:SetPoint("BOTTOMRIGHT", -1, 1)
    f.scroll = Kit.Scroller(body)
    f.scroll:SetPoint("TOPLEFT", 0, -1)
    f.scroll:SetPoint("BOTTOMRIGHT", -2, 1)
    local content = f.scroll.content
    f.empty = Kit.Text(body, "normal", SOFT, "CENTER")
    f.empty:SetPoint("CENTER")
    f.empty:SetWidth(360)
    f.empty:SetWordWrap(true)
    f.cards = Kit.Pool(function() return newCard(content) end)
    f.chips = Kit.Pool(function() return newChip(content) end)
    f.heads = Kit.Pool(function()
        local h = CreateFrame("Frame", nil, content)
        h:SetHeight(20)
        h.pip = h:CreateTexture(nil, "ARTWORK")
        h.pip:SetSize(3, 12)
        h.pip:SetPoint("LEFT", 0, 0)
        h.text = Kit.Text(h, 12, C.text, "LEFT")
        h.text:SetPoint("LEFT", 10, 0)
        h.note = Kit.Text(h, 11, SOFT, "RIGHT")
        h.note:SetPoint("RIGHT", 0, 0)
        h.line = h:CreateTexture(nil, "BACKGROUND")
        Addon.UIKit.PixelLine(h.line)
        h.line:SetPoint("LEFT", h.text, "RIGHT", 10, 0)
        h.line:SetPoint("RIGHT", h.note, "LEFT", -10, 0)
        Kit.Paint(h.line, C.borderDim, 0.9)
        return h
    end)
    -- the heading of a category page
    local b = CreateFrame("Frame", nil, content)
    b:SetSize(WIDE, 42)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetPoint("TOPLEFT", 0, -2)
    b.bar:SetPoint("BOTTOMLEFT", 0, 4)
    b.bar:SetWidth(3)
    b.count = Kit.Text(b, 12, Games.Category("daily").color, "RIGHT")
    b.count:SetPoint("TOPRIGHT", -2, -5)
    b.title = Kit.Text(b, 17, C.white, "LEFT")
    b.title:SetPoint("TOPLEFT", 12, -1)
    b.blurb = Kit.Text(b, 12, SOFT, "LEFT")
    b.blurb:SetPoint("TOPLEFT", 12, -23)
    b:Hide()
    f.banner = b
    -- the "Today" strip
    local strip = CreateFrame("Frame", nil, content)
    strip:SetSize(WIDE, 46)
    strip.fill = strip:CreateTexture(nil, "BACKGROUND")
    strip.fill:SetAllPoints()
    strip.fill:SetColorTexture(CARD[1], CARD[2], CARD[3], 0.97)
    Kit.Edge(strip, C.borderDim)
    local teal = Games.Category("daily").color
    strip.rule = strip:CreateTexture(nil, "ARTWORK")
    strip.rule:SetPoint("TOPLEFT", 1, -1)
    strip.rule:SetPoint("BOTTOMLEFT", 1, 1)
    strip.rule:SetWidth(2)
    strip.rule:SetColorTexture(teal[1], teal[2], teal[3], 1)
    strip.count = Kit.Text(strip, 13, C.white, "RIGHT")
    strip.count:SetPoint("TOPRIGHT", -12, -8)
    strip.next = Kit.Text(strip, 11, SOFT, "RIGHT")
    strip.next:SetPoint("TOPRIGHT", -12, -26)
    strip:Hide()
    f.today = strip
    f.pips = Kit.Pool(function() return newPip(strip) end)

    -- the countdown: one slow ticker, only while the menu is open
    local function tick()
        if not f:IsVisible() then return end
        if f.day ~= Games.Today() then
            layout() -- a new day: fresh puzzles
        elseif f.today:IsShown() then
            setText(f.today.next, nextText())
        end
    end
    f:HookScript("OnShow", function()
        syncTheme()
        layout()
        if not f.clock then f.clock = C_Timer.NewTicker(20, tick) end
    end)
    f:HookScript("OnHide", function()
        if f.clock then
            f.clock:Cancel()
            f.clock = nil
        end
        for _, list in ipairs({ f.cards.used, f.cards.spare }) do
            for _, card in ipairs(list) do
                if card.badge.pulse:IsPlaying() then card.badge.pulse:Stop() end
            end
        end
        if f.search:GetText() ~= "" then f.search:SetText("") end
        f.search:ClearFocus()
        hideTip()
    end)
    f._tick = tick
    return f
end

function Hub.Show()
    local f = buildHub()
    raidInvites()
    if f:IsShown() then layout() else f:Show() end
    if f.Raise then f:Raise() end
end
function Hub.Hide() if hub then hub:Hide() end end
function Hub.Toggle()
    if hub and hub:IsShown() then hub:Hide() else Hub.Show() end
end
function Hub.IsShown() return (hub ~= nil and hub:IsShown()) or false end
-- Repaints whatever is on screen; a cheap no-op when both faces are closed. With a key only that
-- game's status is asked for again.
function Hub.Refresh(key)
    local hubUp, flyUp = hub and hub:IsVisible(), fly and fly:IsVisible()
    if not (hubUp or flyUp) then return end
    if key then stCache[key] = nil else wipe(stCache) end
    if hubUp then layout(true) end
    if flyUp then fillCard(fly, true) end
end
table.insert(Games.onNotify, Hub.Refresh)
-- a favourite changed somewhere else (the settings page): show it here too
table.insert(Games.onFav, function(key, from) if from ~= "hub" then Hub.Refresh(key) end end)
Hub._hub = function() return hub end
Hub._covers = COVERS
Hub._tileIcons = TILE_ICON
Hub._iconArt = ICON_ART
Hub._coverOf = function(e) return coverOf(e) end
