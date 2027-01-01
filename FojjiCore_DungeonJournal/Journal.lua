local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false) then return end
local FDJ = Addon.DJ

local Kit = FDJ.Kit
local C = FDJ.Colors
local L = FDJ.L
local RGB = Kit.RGB
local Quests = FDJ.Quests
local Routes = FDJ.Routes
local Runs = FDJ.Runs

local Journal = {}
FDJ.Journal = Journal

local W, H = 1080, 720
local SIDE = 250
local HEAD = 39
local top = 0
local shell
local host
local BANNER = 92
local bannerH = BANNER
local PAD = 22
local accountWishlist

local window, sidebar, content, banner, tabs, tabRule
local pages = {}
local current
local home
local filter = "all"
local search = ""
local function bossCount(n) return n == 1 and L.BOSS_ONE or L.BOSSES_N:format(n) end
local homeMode = "dungeons"
local lockouts, askedRaids = {}, 0
local function readLockouts()
    wipe(lockouts)
    if not (GetNumSavedInstances and GetSavedInstanceInfo) then return end
    for i = 1, GetNumSavedInstances() or 0 do
        local name, _, reset, _, locked, extended, _, _, _, _, total, done, _, id = GetSavedInstanceInfo(i)
        if (locked or extended) and type(reset) == "number" and reset > 0 then
            for _, d in ipairs(FDJ.Raids) do
                if (id and id == d.mapInstance) or name == d.name or name == d.aka then
                    lockouts[d.key] = { done = done or 0, total = total and total > 0 and total or #d.bosses, ends = GetTime() + reset }
                end
            end
        end
    end
end
local function askLockouts()
    if RequestRaidInfo and GetTime() - askedRaids > 10 then
        askedRaids = GetTime()
        RequestRaidInfo()
    end
    readLockouts()
end
local function lockedFor(d)
    local lock = lockouts[d.key]
    local left = lock and lock.ends - GetTime()
    if not (left and left > 0) then return nil end
    return lock, L.RESETS_IN:format(SecondsToTime(left, left > 3600))
end
local function raidLine(d, dot)
    local text = bossCount(#d.bosses) .. dot .. L.PLAYERS_N:format(d.size)
    local lock, resets = lockedFor(d)
    if lock then
        text = text .. dot .. FDJ.Paint(lock.done >= lock.total and "good" or "accent", L.KILLED_N:format(lock.done, lock.total)) .. dot .. resets
    end
    return text
end
local tabOrder = {}
local function raidTab(d, key)
    return key == "overview" or key == "access" or (key == "quests" and #(d.quests or {}) > 0) or (key == "map" and #d.floors > 0)
end
local function layoutTabs(d)
    if not (tabs and d) then return end
    local prev
    for _, key in ipairs(tabOrder) do
        local b = tabs.buttons[key]
        local show = (not d.raid or raidTab(d, key)) and (key ~= "access" or FDJ.AccessList(d) ~= nil)
        b:SetShown(show)
        if show then
            if prev then
                b:ClearAllPoints()
                b:SetPoint("LEFT", prev, "RIGHT", 2, 0)
            end
            prev = b
        end
    end
    tabs:Icons((content:GetWidth() or 0) - 2 * PAD + 16)
end

local function matches(d)
    if filter == "level" and not FDJ.FitsLevel(d) then return false end
    if filter == "quests" then
        local s = Quests.Summary(d)
        if s.open + s.active + s.ready == 0 then return false end
    end
    if search == "" then return true end
    local needle = search:lower()
    if FDJ.DungeonTitle(d):lower():find(needle, 1, true) or d.zone:lower():find(needle, 1, true) then return true end
    for _, boss in ipairs(d.lootRows or d.bosses) do
        if boss.n:lower():find(needle, 1, true) then return true end
        for _, item in ipairs(boss.loot) do
            local name = C_Item.GetItemInfo(item)
            if name and name:lower():find(needle, 1, true) then return true end
        end
    end
    for _, qid in ipairs(d.quests) do
        if Quests.Title(qid):lower():find(needle, 1, true) then return true end
    end
    return false
end

local QUEST_ICON = "Interface\\GossipFrame\\AvailableQuestIcon"
local READY_ICON = "Interface\\GossipFrame\\ActiveQuestIcon"

local function buildSidebar()
    sidebar = CreateFrame("Frame", nil, window)
    sidebar:SetPoint("TOPLEFT", 1, -top)
    sidebar:SetPoint("BOTTOMLEFT", 1, 1)
    sidebar:SetWidth(SIDE)
    sidebar:SetScript("OnShow", function() if sidebar.stale then Journal.RefreshList() end end)
    Kit.Fill(sidebar, C.sidebar)
    Kit.Line(sidebar, "RIGHT", C.borderDim)

    local box = Kit.Input(sidebar, SIDE - 66, 30, L.SEARCH_HINT, function(_, text)
        search = text or ""
        Journal.RefreshList()
    end, nil, "fc:icon-search")
    box:SetPoint("TOPLEFT", 16, -16)
    do
        local where = Kit.IconButton(sidebar, "fc:icon-spark", 30, L.WHERE_AM_I, function()
            Journal.Select(FDJ.SuggestedDungeon())
        end, "ghost")
        where.tipBody = L.WHERE_AM_I_TIP
        where:SetPoint("LEFT", box, "RIGHT", 4, 0)
    end

    local seg = Kit.Segmented(sidebar, { { "all", L.FILTER_ALL }, { "level", L.FILTER_LEVEL }, { "quests", L.FILTER_QUESTS } }, function(key)
        filter = key
        Journal.RefreshList()
    end)
    seg:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -10)
    seg:SetPoint("RIGHT", sidebar, "RIGHT", -16, 0)
    seg:Select("all", true)

    local scroll = Kit.Scroller(sidebar)
    scroll:SetPoint("TOPLEFT", 8, -100)
    scroll:SetPoint("BOTTOMRIGHT", -6, 10)
    sidebar.scroll = scroll

    sidebar.rows = Kit.Pool(function()
        local row = CreateFrame("Button", nil, scroll.content)
        row:SetHeight(30)
        row.glow = Kit.Gradient(row, "HORIZONTAL", C.accent, 0.26, 0, "BACKGROUND", 1)
        row.glow:SetAllPoints()
        row.hl = Kit.Fill(row, C.white, 0, "BACKGROUND", 2)
        row.mark = row:CreateTexture(nil, "ARTWORK")
        row.mark:SetPoint("TOPLEFT")
        row.mark:SetPoint("BOTTOMLEFT")
        row.mark:SetWidth(3)
        Kit.Paint(row.mark, C.accent)
        row.name = Kit.Text(row, "small", C.text)
        row.side = row:CreateTexture(nil, "ARTWORK")
        row.side:SetTexture(FDJ.media .. "ui-dot")
        row.side:SetSize(6, 6)
        row.side:SetPoint("RIGHT", row.name, "LEFT", -5, 0)
        row.range = Kit.Text(row, "tiny", C.muted, "RIGHT")
        row.range:SetPoint("RIGHT", -10, 0)
        row.badge = Kit.Badge(row, C.quest)
        row.badge:SetPoint("RIGHT", row.range, "LEFT", -10, 0)
        row.name:SetPoint("RIGHT", row.badge, "LEFT", -6, 0)
        row:SetScript("OnEnter", function(self)
            if not self.dungeon then return end
            if self.dungeon ~= current then self.hl:SetColorTexture(1, 1, 1, 0.04) end
            local s = Quests.Summary(self.dungeon)
            Kit.Tip(self, FDJ.DungeonTitle(self.dungeon), {
                { L.ZONE, self.dungeon.zone },
                { L.LEVELS, self.dungeon.range[1] .. "-" .. self.dungeon.range[2] },
                { L.BOSSES, tostring(#self.dungeon.bosses) },
                { L.QUESTS, L.QUEST_SUMMARY:format(s.open, s.active + s.ready, s.done) },
            })
        end)
        row:SetScript("OnLeave", function(self)
            self.hl:SetColorTexture(1, 1, 1, 0)
            Kit.HideTip()
        end)
        row:SetScript("OnClick", function(self)
            if self.dungeon then Journal.Select(self.dungeon) end
        end)
        return row
    end)
end

local sortedDungeons
local function byLevel()
    if sortedDungeons then return sortedDungeons end
    local famMin, index, list = {}, {}, {}
    for i, d in ipairs(FDJ.Dungeons) do
        index[d], list[i] = i, d
        if d.family then famMin[d.family] = math.min(famMin[d.family] or 999, d.range[1]) end
    end
    table.sort(list, function(a, b)
        local ga, gb = a.family and famMin[a.family] or a.range[1], b.family and famMin[b.family] or b.range[1]
        if ga ~= gb then return ga < gb end
        if (a.family or "") ~= (b.family or "") then return (a.family or "") < (b.family or "") end
        if a.range[1] ~= b.range[1] then return a.range[1] < b.range[1] end
        if a.range[2] ~= b.range[2] then return a.range[2] < b.range[2] end
        return index[a] < index[b]
    end)
    sortedDungeons = list
    return list
end

function Journal.RefreshList()
    if not sidebar then return end
    -- the sidebar is hidden in the journal's current layout; rebuild it only when it's actually on screen
    if not sidebar:IsVisible() then
        sidebar.stale = true
        return
    end
    sidebar.stale = nil
    sidebar.rows:Reset()
    local y, lastFamily = 0, nil
    local list = sidebar.scroll.content
    for _, d in ipairs(byLevel()) do
        if matches(d) then
            if d.family and d.family ~= lastFamily then
                local head = sidebar.rows:Get()
                head.dungeon = nil
                head:SetHeight(24)
                head:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
                head:SetPoint("RIGHT", list, "RIGHT")
                head.name:ClearAllPoints()
                head.name:SetPoint("BOTTOMLEFT", 12, 6)
                head.name:SetPoint("RIGHT", -10, 0)
                Kit.SetFont(head.name, "tiny")
                head.name:SetTone(C.muted)
                head.name:SetText(d.family:upper())
                head.range:SetText("")
                head.badge:Hide()
                head.side:Hide()
                head.mark:Hide()
                head.glow:Hide()
                y = y + 24
            end
            lastFamily = d.family
            local row = sidebar.rows:Get()
            row.dungeon = d
            row:SetHeight(25)
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y)
            row:SetPoint("RIGHT", list, "RIGHT")
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", d.family and 26 or 14, 0)
            row.name:SetPoint("RIGHT", row.badge, "LEFT", -6, 0)
            Kit.SetFont(row.name, 11)
            row.name:SetText(d.family and d.name or FDJ.DungeonTitle(d))
            local side = FDJ.DungeonSide(d)
            row.side:SetShown(side ~= nil)
            if side then
                local c = side == "Alliance" and C.alliance or C.horde
                row.side:SetVertexColor(c[1], c[2], c[3], 0.9)
            end
            local selected = d == current and not (home and home:IsShown())
            row.name:SetTone(selected and C.white or C.text)
            row.range:SetText(d.range[1] .. "-" .. d.range[2])
            row.range:SetTone(FDJ.ListRangeColor(d, C.dim))
            local s = Quests.Summary(d)
            if s.ready > 0 then
                row.badge:Set(s.ready, C.quest, READY_ICON)
            else
                row.badge:Set(s.open + s.active, C.quest, QUEST_ICON)
            end
            row.mark:SetShown(selected)
            row.glow:SetShown(selected)
            y = y + 25
        end
    end
    sidebar.scroll:SetContentHeight(y + 8)
    if home and home:IsShown() then Journal.RefreshHome() end
end

local function buildBanner()
    banner = CreateFrame("Frame", nil, content)
    banner:SetPoint("TOPLEFT")
    banner:SetPoint("TOPRIGHT")
    banner:SetHeight(BANNER)
    banner:SetClipsChildren(true)
    banner.art = banner:CreateTexture(nil, "BACKGROUND", nil, 1)
    banner.art:SetAllPoints()
    banner.fade = Kit.Gradient(banner, "HORIZONTAL", C.content, 1, 0.15, "BACKGROUND", 2)
    banner.fade:SetPoint("TOPLEFT")
    banner.fade:SetPoint("BOTTOMLEFT")
    banner.fade:SetPoint("RIGHT", banner, "CENTER", 120, 0)
    banner.fade2 = Kit.Gradient(banner, "HORIZONTAL", C.content, 0.15, 0, "BACKGROUND", 2)
    banner.fade2:SetPoint("TOPLEFT", banner.fade, "TOPRIGHT")
    banner.fade2:SetPoint("BOTTOMRIGHT")
    banner.under = Kit.Gradient(banner, "VERTICAL", C.content, 1, 0, "BACKGROUND", 3)
    banner.under:SetPoint("BOTTOMLEFT")
    banner.under:SetPoint("BOTTOMRIGHT")
    banner.under:SetHeight(64)
    banner.over = Kit.Gradient(banner, "VERTICAL", C.content, 0, 0.55, "BACKGROUND", 3)
    banner.over:SetPoint("TOPLEFT")
    banner.over:SetPoint("TOPRIGHT")
    banner.over:SetHeight(34)

    local back = CreateFrame("Button", nil, banner)
    back.glyph = Kit.Glyph(back, "fc:icon-chevron-right", 10, C.muted)
    if not Kit.Crisp(back.glyph, "fc:icon-chevron-right", 10, true) then back.glyph:SetTexCoord(1, 0, 0, 1) end
    back.glyph:SetPoint("LEFT")
    back.text = Kit.Text(back, "small", C.muted)
    back.text:SetPoint("LEFT", back.glyph, "RIGHT", 5, 0)
    back.text:SetText(L.ALL_DUNGEONS or "All dungeons")
    back:SetSize(back.text:GetStringWidth() + 22, 18)
    back:SetPoint("TOPLEFT", PAD - 2, -12)
    back:SetScript("OnEnter", function(self) self.text:SetTone(C.white); self.glyph:SetVertexColor(1, 1, 1) end)
    back:SetScript("OnLeave", function(self) self.text:SetTone(C.muted); self.glyph:SetVertexColor(C.muted[1], C.muted[2], C.muted[3]) end)
    back:SetScript("OnClick", function() Journal.Home() end)
    banner.back = back

    banner.name = Addon.Localize(banner:CreateFontString(nil, "OVERLAY"))
    Addon.UIKit.Type(banner.name, 19, Addon.UIKit.Style.artShadow, nil, "")
    banner.name:SetTextColor(1, 0.82, 0)
    banner.name:SetShadowColor(0, 0, 0, 1)
    banner.name:SetPoint("TOPLEFT", PAD, -36)
    banner.badge = Journal.MakeBadge(banner, 30)
    banner.badge:SetPoint("RIGHT", banner.name, "LEFT", -10, -1)
    banner.meta = Kit.Text(banner, "small", C.text)
    banner.meta:SetPoint("TOPLEFT", banner.name, "BOTTOMLEFT", 1, -8)

    -- the entrance: a map pin and a waypoint, like everywhere else
    local function entrance()
        local spot = current and FDJ.EntranceSpot(current.key)
        if spot then return spot.m, spot.x, spot.y, FDJ.DungeonTitle(current) end
    end
    local worldPin = Kit.MapPinButton(banner, 26, entrance)
    worldPin:SetPoint("TOPRIGHT", -PAD, -14)
    local world = Kit.WaypointButton(banner, 26, entrance)
    world:SetPoint("RIGHT", worldPin, "LEFT", -6, 0)
    function world.Refresh()
        local here = FDJ.CurrentMapInstance()
        local show = current ~= nil and not (here and here.key == current.key) and FDJ.EntranceSpot(current.key) ~= nil
        world:SetShown(show)
        worldPin:SetShown(show)
    end
    FDJ:On("FDJ_ENTERED", world.Refresh)
    FDJ:On("PLAYER_ENTERING_WORLD", world.Refresh)
    banner.world = world
    banner.worldPin = worldPin
    banner:SetScript("OnSizeChanged", function() if current then Journal.PaintBannerArt() layoutTabs(current) end end)
end

-- a wide strip of a dungeon's art without stretching it: the loading screen when there is one, else
-- the big art or the cover, cropped around the middle to the strip's shape and filtered smoothly
function Journal.PaintWideArt(art, d, w, h)
    if not (art and d) or not w or w < 10 then if art then art:Hide() end return false end
    local tex, u1, u2, vMid, vPerPx
    local cover = Journal.CoverFor(d)
    local screen = FDJ.LoadScreens and FDJ.LoadScreens[d.key]
    if screen then
        art:SetTexture(screen, nil, nil, "TRILINEAR")
        local id = art.GetTextureFileID and art:GetTextureFileID()
        if not id or id == 0 then screen = nil end
    end
    if screen then
        -- loading screens are 4:3 pictures filling their texture, so a strip keeps that shape
        tex, u1, u2, vMid = screen, 0.02, 0.98, 0.50
        vPerPx = 0.96 * (4 / 3) / w
    elseif d.art then
        -- the big art is a square file, so a unit across is as many pixels as a unit down
        tex, u1, u2, vMid = d.art[2], 0, 0.70, 0.34
        vPerPx = 0.70 / w
    elseif cover then
        tex, u1, u2, vMid = cover, 0, 1, 0.5
        vPerPx = (256 / 140) / w
    elseif d.raid and Journal.RaidScreen(d) then
        local raid = Journal.RaidScreen(d)
        if raid.wide then
            tex, u1, u2, vMid = raid.id, 0, 1, 0.5
            vPerPx = 2 / w
        else
            tex, u1, u2, vMid = raid.id, 0.02, 0.98, 0.50
            vPerPx = 0.96 * (4 / 3) / w
        end
    end
    if not tex then art:Hide() return false end
    local span = math.min(0.6, h * vPerPx)
    art:SetTexture(tex, nil, nil, "TRILINEAR")
    art:SetTexCoord(u1, u2, vMid - span / 2, vMid + span / 2)
    art:Show()
    return true
end

function Journal.PaintTallArt(art, d, w, h)
    if not d or not w or w < 10 or not h or h < 10 then art:Hide() return false end
    local screen = FDJ.LoadScreens and FDJ.LoadScreens[d.key]
    if screen then
        art:SetTexture(screen, nil, nil, "TRILINEAR")
        local id = art.GetTextureFileID and art:GetTextureFileID()
        if not id or id == 0 then screen = nil end
    end
    local tex, aspect, left, right, top, bottom = screen, 4 / 3, 0.07, 0.93, 0.20, 0.80
    if not tex and d.art then tex, aspect, left, right, top, bottom = d.art[2], 1, 0, 0.70, 0.04, 0.64 end
    if not tex and d.raid and Journal.RaidScreen(d) then
        local raid = Journal.RaidScreen(d)
        tex, aspect = raid.id, raid.wide and 2 or 4 / 3
        if raid.wide then top, bottom = 0.02, 0.98 end
    end
    if not tex then
        tex = Journal.CoverFor(d)
        aspect, left, right, top, bottom = 256 / 140, 0.04, 0.96, 0.18, 0.82
    end
    if not tex then art:Hide() return false end
    local across, down = right - left, bottom - top
    local want = down * (w / h) / aspect
    if want > across then down = down * across / want want = across end
    local x, y = (left + right) / 2, (top + bottom) / 2
    art:SetTexture(tex, nil, nil, "TRILINEAR")
    art:SetTexCoord(x - want / 2, x + want / 2, y - down / 2, y + down / 2)
    art:Show()
    return true
end

function Journal.PaintBannerArt()
    local d = current
    if not d then return end
    if Journal.PaintWideArt(banner.art, d, banner:GetWidth(), bannerH) then banner.art:SetAlpha(0.85) end
end

function Journal.LayoutBanner()
    if not banner then return end
    local small = bannerH ~= BANNER
    local side = current and FDJ.DungeonSide(current)
    banner:SetHeight(bannerH)
    banner.back:ClearAllPoints()
    banner.back:SetPoint("TOPLEFT", PAD - 2, small and -8 or -12)
    banner.back:Show()
    banner.worldPin:ClearAllPoints()
    banner.worldPin:SetPoint("TOPRIGHT", -PAD, small and -28 or -14)
    Addon.UIKit.Type(banner.name, small and 17 or 19, Addon.UIKit.Style.artShadow, nil, "")
    banner.name:ClearAllPoints()
    banner.name:SetPoint("TOPLEFT", side and (PAD + 40) or PAD, small and -30 or -34)
    banner.meta:ClearAllPoints()
    if small then
        banner.meta:SetPoint("LEFT", banner.name, "RIGHT", 16, -1)
    else
        banner.meta:SetPoint("TOPLEFT", banner.name, "BOTTOMLEFT", 1, -6)
    end
    banner.under:SetHeight(small and 30 or 64)
end

local function paintBanner()
    local d = current
    if not d then return end
    banner.name:SetText(FDJ.DungeonTitle(d))
    local side = FDJ.DungeonSide(d)
    banner.badge:SetSide(side, FDJ.IsEnemyDungeon(d))
    Journal.LayoutBanner()
    local dot = FDJ.Paint("dim", "   ·   ")
    local tag = FDJ.FactionTag(d)
    local key = FDJ.KeyBadge(d)
    if d.raid then
        banner.meta:SetText(raidLine(d, dot) .. (key and (dot .. key) or ""))
    else
        banner.meta:SetText(d.zone .. (tag and (dot .. tag) or "") .. dot .. L.LEVELS .. " " .. FDJ.Paint(FDJ.RangeColor(d), d.range[1] .. "-" .. d.range[2]) .. dot .. (d.soon and FDJ.Paint("warn", "Not open yet") or bossCount(#d.bosses)) .. (key and (dot .. key) or ""))
    end
    banner.back.text:SetText(d.raid and L.ALL_RAIDS or L.ALL_DUNGEONS)
    banner.back:SetWidth(banner.back.text:GetStringWidth() + 22)
    layoutTabs(d)
    Journal.PaintBannerArt()
end

local focused = false

local function anchorPage(f)
    f:ClearAllPoints()
    local top = focused and -14 or (f.tall and -(bannerH + 4)) or (f.snug and -(bannerH + 34)) or -(bannerH + 44)
    f:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, top)
    f:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT", -PAD, f.snug and 8 or 16)
end

function Journal.AnchorPages()
    for _, page in pairs(pages) do anchorPage(page) end
end

local function pageFrame()
    local f = CreateFrame("Frame", nil, content)
    anchorPage(f)
    f:Hide()
    return f
end

local function buildOverview()
    local f = pageFrame()
    f.book = FDJ.BossOverview.New(f)
    function f:Refresh() self.book:SetDungeon(current) end
    pages.overview = f
end

local function classMarkup(class, size)
    local def = class and Routes.MarkByKey["c_" .. class:lower()]
    if not def then return "" end
    return Routes.MarkIcon(def, size) .. " "
end

local function wishlistView(f, here)
    local scroll = Kit.Scroller(f)
    scroll:SetPoint("TOPLEFT", 0, 0)
    scroll:SetPoint("BOTTOMRIGHT")
    f.empty = Kit.Text(scroll, "normal", C.muted, "CENTER")
    f.empty:SetPoint("TOPLEFT", 10, -40)
    f.empty:SetPoint("TOPRIGHT", -10, -40)
    f.empty:SetWordWrap(true)
    f.empty:SetText(L.WISHLIST_EMPTY)
    f.heads = Kit.Pool(function()
        local h = CreateFrame("Frame", nil, scroll.content)
        h:SetHeight(38)
        h.bg = Kit.Fill(h, C.panel, 0.7)
        Kit.Line(h, "BOTTOM", C.borderDim)
        h.name = Kit.Text(h, "normal", C.white)
        h.name:SetPoint("LEFT", 8, 0)
        h.meta = Kit.Text(h, "small", C.muted, "RIGHT")
        h.meta:SetPoint("RIGHT", -10, 0)
        return h
    end)
    f.rows = Kit.Pool(function()
        local row = Kit.Row(scroll.content, 40)
        row.rule:SetAlpha(0.3)
        row.icon = Kit.ItemIcon(row, 28)
        row.icon:SetPoint("LEFT", 14, 0)
        row.icon:EnableMouse(false)
        row.name = Kit.Text(row, "small", C.text)
        row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -2)
        row.name:SetPoint("RIGHT", -150, 0)
        row.from = Kit.Text(row, "tiny", C.muted)
        row.from:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -4)
        row.from:SetPoint("RIGHT", -150, 0)
        row.odds = Kit.Text(row, "small", C.white, "RIGHT")
        row.odds:SetPoint("RIGHT", -10, 0)
        row.track = row:CreateTexture(nil, "ARTWORK")
        row.track:SetSize(64, 3)
        row.track:SetPoint("RIGHT", -60, 0)
        row.track:SetColorTexture(RGB(C.field, 1))
        row.fill = row:CreateTexture(nil, "ARTWORK", nil, 1)
        row.fill:SetHeight(3)
        row.fill:SetPoint("LEFT", row.track, "LEFT")
        -- the item tooltip only over the item (icon and name), not the whole row
        local function overItem(self)
            local x, y = GetCursorPosition()
            local sc = self:GetEffectiveScale()
            x, y = x / sc, y / sc
            local l, b, t, nl = self.icon:GetLeft(), self:GetBottom(), self:GetTop(), self.name:GetLeft()
            if not (l and b and t and nl) then return false end
            local right = nl + math.max(self.name:GetStringWidth() or 0, self.from:GetStringWidth() or 0) + 6
            return x >= l - 2 and x <= right and y >= b and y <= t
        end
        row:SetScript("OnEnter", function(self)
            self:Hover(true)
            self.tipOn = false
            local wait = 0
            self:SetScript("OnUpdate", function(me, dt)
                wait = wait - dt
                if wait > 0 then return end
                wait = 0.05
                local over = me.itemID and overItem(me)
                if over and not me.tipOn then
                    me.tipOn = true
                    GameTooltip:SetOwner(me.icon, "ANCHOR_RIGHT")
                    FDJ.ItemTip(me.itemID)
                    GameTooltip:AddLine(" ")
                    GameTooltip:AddLine(Addon.TrText(me.bis and L.WISHLIST_BIS_HINT or L.WISHLIST_ROW_HINT), 0.6, 0.6, 0.65)
                    GameTooltip:Show()
                elseif not over and me.tipOn then
                    me.tipOn = false
                    Kit.HideTip()
                end
            end)
        end)
        row:SetScript("OnLeave", function(self)
            self:Hover(false)
            self:SetScript("OnUpdate", nil)
            if self.tipOn then self.tipOn = false Kit.HideTip() end
        end)
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" and IsControlKeyDown() and self.itemID then FDJ.PreviewItem(self.itemID) return end
            if button == "RightButton" then
                if self.bis then
                    if FDJ.Plan and FDJ.Plan.ToggleWindow then FDJ.Plan.ToggleWindow() end
                else
                    Runs.ToggleWish(self.itemID, self.charKey)
                end
                return
            end
            local _, link = C_Item.GetItemInfo(self.itemID)
            if link and IsModifiedClick() then
                HandleModifiedItemClick(link)
                return
            end
            if self.boss then
                if not here and Journal.ShowJournalTab then Journal.ShowJournalTab() end
                Journal.Open(self.boss.dungeon, "overview", self.boss)
            end
        end)
        return row
    end)
    function f:Refresh()
        self.heads:Reset()
        self.rows:Reset()
        local y = 0
        local any = false
        local chars = Runs.WishCharacters()
        local bis = {}
        if FDJ.Gear and FDJ.Gear.Wanted then
            for itemID, plan in pairs(FDJ.Gear.Wanted()) do
                local ok, have = pcall(Runs.Owns, itemID)
                if not (ok and have) then bis[itemID] = plan end
            end
        end
        if next(bis) and not (chars[1] and chars[1].me) then
            table.insert(chars, 1, { key = FDJ.charKey, wishes = {}, class = select(2, UnitClass("player")), name = FDJ.PlayerName(), me = true })
        end
        for _, who in ipairs(chars) do
            local items, seen = {}, {}
            local function add(itemID, plan)
                if seen[itemID] then return end
                seen[itemID] = true
                local source = FDJ.LootSources[itemID] and FDJ.LootSources[itemID][1]
                if here and not (current and source and source.boss and source.boss.dungeon == current) then return end
                items[#items + 1] = { itemID = itemID, boss = source and source.boss, odds = source and source.odds, plan = plan }
            end
            for itemID in pairs(who.wishes) do add(itemID) end
            if who.me then for itemID, plan in pairs(bis) do add(itemID, plan) end end
            table.sort(items, function(a, b)
                local da = a.boss and a.boss.dungeon.index or 999
                local db = b.boss and b.boss.dungeon.index or 999
                if da ~= db then return da < db end
                return a.itemID < b.itemID
            end)
            if #items > 0 then
                any = true
                local h = self.heads:Get()
                h:SetPoint("TOPLEFT", 0, -y)
                h:SetPoint("RIGHT", scroll.content, "RIGHT")
                local c = FDJ.Party.ClassColor(who.class)
                h.name:SetText(classMarkup(who.class, 18) .. FDJ.Paint(c, who.name) .. (who.me and FDJ.Paint("dim", "  " .. L.WISHLIST_YOU) or ""))
                h.meta:SetText(L.ITEMS_N:format(#items))
                y = y + 42
                for _, w in ipairs(items) do
                    local row = self.rows:Get()
                    row.itemID, row.boss, row.charKey, row.bis = w.itemID, w.boss, who.key, w.plan ~= nil
                    row:SetPoint("TOPLEFT", 0, -y)
                    row:SetPoint("RIGHT", scroll.content, "RIGHT")
                    row.icon:SetItem(w.itemID)
                    local name, quality = FDJ.ItemLabel(w.itemID)
                    row.name:SetText(name)
                    local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                    if qc then row.name:SetTextColor(qc.r, qc.g, qc.b) else row.name:SetTextColor(RGB(C.text)) end
                    local from = ""
                    if w.boss then
                        local d = w.boss.dungeon
                        from = (here and "" or FDJ.DungeonTitle(d) .. "  " .. FDJ.Paint(FDJ.RangeColor(d), d.range[1] .. "-" .. d.range[2]) .. FDJ.Paint("dim", "   ·   ")) .. w.boss.n
                    elseif w.plan and FDJ.Gear.QuestFor then
                        local q, qid = FDJ.Gear.QuestFor(w.itemID)
                        if q then from = L.WISHLIST_QUEST:format(FDJ.Quests.Title(qid)) end
                    end
                    if w.plan then
                        from = from .. (from ~= "" and FDJ.Paint("dim", "   ·   ") or "") .. FDJ.Paint("accent", L.WISHLIST_BIS:format(w.plan))
                    end
                    row.from:SetText(from)
                    local odds = tonumber(w.odds)
                    row.odds:SetText(odds and (FDJ.DropPercent(odds) .. "%") or "")
                    row.track:SetShown(odds ~= nil)
                    row.fill:SetShown(odds ~= nil)
                    if odds then
                        row.fill:SetWidth(math.max(2, 64 * math.min(1, odds / 100)))
                        row.fill:SetColorTexture(RGB(odds >= 15 and C.good or odds >= 5 and C.warn or C.bad, 1))
                    end
                    y = y + 40
                end
                y = y + 12
            end
        end
        self.empty:SetText(here and L.WISHLIST_EMPTY_HERE or L.WISHLIST_EMPTY)
        self.empty:SetShown(not any)
        scroll:SetContentHeight(y)
    end
    FDJ:On("FDJ_WISHES", function() if f:IsVisible() then f:Refresh() end end)
    FDJ:On("BAG_UPDATE_DELAYED", function() if f:IsVisible() then FDJ.Debounce("wishpage", 0.5, function() f:Refresh() end) end end)
    FDJ:On("PLAYER_EQUIPMENT_CHANGED", function() if f:IsVisible() then FDJ.Debounce("wishpage", 0.5, function() f:Refresh() end) end end)
    FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok)
        if ok ~= false and f:IsVisible() then FDJ.Debounce("wishpage", 0.2, function() f:Refresh() end) end
    end)
    return f
end

local function buildWishlist()
    local f = wishlistView(pageFrame(), true)
    pages.wishlist = f
end

function FDJ.AccessList(d)
    return d and FDJ.Access and FDJ.Access[d.key]
end

function FDJ.AccessHas(entry) return FDJ.Guide.Has(entry) end

function FDJ.AccessRequired(d)
    for _, entry in ipairs(FDJ.AccessList(d) or {}) do
        if entry.need == "required" then return entry end
    end
end

local KEY_ICON = "Interface\\AddOns\\FojjiCore\\textures\\UI\\icon-key"
function FDJ.KeyBadge(d, size)
    local entry = FDJ.AccessRequired(d)
    if not entry then return nil end
    size = size or 14
    local has = FDJ.AccessHas(entry)
    local label = d.raid and (C_Item.GetItemNameByID(entry.item) or Addon.Tr(entry.name)) or has and L.ACCESS_KEY or L.ACCESS_NO_KEY
    return ("|T%s:%d:%d:0:0:64:64:0:64:0:64:%s|t "):format(KEY_ICON, size, size, has and "255:209:76" or "140:140:150") .. FDJ.Paint(has and "good" or "bad", label)
end

local function buildAccess()
    local f = pageFrame()
    f.chain = FDJ.Guide.ChainView(f, true)
    f.chain:SetAllPoints()
    function f:Refresh() self.chain:SetGuide(FDJ.Guide.OfKey(current.key)) end
    pages.access = f
end

function Journal.PostAbilities(boss)
    local parts = {}
    for _, spell in ipairs(boss.spells or {}) do
        local link = C_Spell.GetSpellLink and C_Spell.GetSpellLink(spell)
        parts[#parts + 1] = link or C_Spell.GetSpellName(spell) or tostring(spell)
    end
    local lines, line = {}, boss.n .. ":"
    for _, part in ipairs(parts) do
        if #line + #part + 1 > 240 then
            lines[#lines + 1] = line
            line = part
        else
            line = line .. " " .. part
        end
    end
    lines[#lines + 1] = line
    FDJ.Say(lines)
end

local palette

local function buildPalette(chart, onPick, parent)
    local f = CreateFrame("Frame", nil, parent or window)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetSize(6 * 32 + 12, 10)
    f:EnableMouse(true)
    Kit.Fill(f, C.slab, 0.98)
    Kit.Edge(f, C.accent, 0.6)
    f:Hide()
    local title = Kit.Text(f, "small", C.muted)
    title:SetPoint("TOPLEFT", 8, -8)
    title:SetText(L.MARKERS)
    local y = -26
    for i, def in ipairs(Routes.Stamps) do
        local col, row = (i - 1) % 6, math.floor((i - 1) / 6)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(28, 28)
        b:SetPoint("TOPLEFT", 6 + col * 32, y - row * 32)
        b.bg = Kit.Fill(b, C.raised)
        Kit.Edge(b, C.edge)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -3)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        Routes.ApplyIcon(b.icon, def)
        b:SetScript("OnEnter", function(self)
            Kit.EdgeColor(self, C.accent)
            Kit.Tip(self, L["MARK_" .. def.key:upper()] or L.MARKER)
        end)
        b:SetScript("OnLeave", function(self)
            Kit.EdgeColor(self, chart.markKind == def.key and C.accent or C.edge)
            Kit.HideTip()
        end)
        b:SetScript("OnClick", function()
            f:Hide()
            onPick(def.key)
        end)
        b.key = def.key
        f[#f + 1] = b
    end
    local rows = math.ceil(#Routes.Stamps / 6)
    f:SetHeight(26 + rows * 32 + 6)
    function f:Sync()
        for _, b in ipairs(self) do Kit.EdgeColor(b, chart.markKind == b.key and C.accent or C.edge) end
    end
    return f
end

FDJ.MarkPalette = buildPalette

local function buildMap()
    local f = pageFrame()
    f.snug = true
    anchorPage(f)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT")
    bar:SetPoint("TOPRIGHT")
    bar:SetHeight(30)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("BOTTOMRIGHT")
    function f:ShowTools(on)
        FDJ.db.window.mapTools = on and true or nil
        bar:SetShown(on)
        holder:ClearAllPoints()
        holder:SetPoint("BOTTOMRIGHT")
        if on then holder:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -6) else holder:SetPoint("TOPLEFT") end
        if self.routesToggle then self.routesToggle:SetActive(on) end
    end
    local chart = FDJ.Chart.New(holder, 760)
    chart.view:SetPoint("TOP", holder, "TOP", 0, 0)
    chart.onBossClick = function(boss) Journal.Open(current, "overview", boss) end
    holder:SetScript("OnSizeChanged", function(_, w, h) chart:Resize(w, h) end)
    f.chart = chart

    local pick = Kit.Button(bar, L.NO_ROUTE, 200, 28)
    pick:SetPoint("LEFT")
    pick.label:ClearAllPoints()
    pick.label:SetPoint("LEFT", 22, 0)
    pick.label:SetPoint("RIGHT", -8, 0)
    pick.label:SetJustifyH("LEFT")
    pick.swatch = pick:CreateTexture(nil, "ARTWORK")
    pick.swatch:SetSize(8, 8)
    pick.swatch:SetPoint("LEFT", 8, 0)
    pick.tip = L.ROUTE_PICK_TIP
    f.pick = pick

    local function ensureRoute()
        if chart.route then return chart.route end
        local route = Routes.Create("chart", current.key, FDJ.RouteTitle(L.ROUTE_DEFAULT, FDJ.DungeonTitle(current)))
        chart:SetRoute(route)
        return route
    end

    local tools = {}
    local function toolButton(key, glyph, tip)
        local b = Kit.IconButton(bar, glyph, 28, tip, function()
            if key ~= "view" then ensureRoute() end
            if key == "mark" then
                palette = palette or buildPalette(chart, function(kind)
                    chart.markKind = kind
                    chart:SetTool("mark")
                end)
                palette:ClearAllPoints()
                palette:SetPoint("TOPLEFT", tools.mark, "BOTTOMLEFT", 0, -4)
                palette:Sync()
                palette:SetShown(not palette:IsShown())
                if chart.tool ~= "mark" then chart:SetTool("mark") end
                return
            end
            if palette then palette:Hide() end
            chart:SetTool(chart.tool == key and "view" or key)
        end)
        tools[key] = b
        return b
    end
    toolButton("view", "ui-cursor", L.TOOL_VIEW):SetPoint("LEFT", pick, "RIGHT", 10, 0)
    toolButton("draw", "ui-brush", L.TOOL_DRAW):SetPoint("LEFT", tools.view, "RIGHT", 3, 0)
    toolButton("stops", "ui-route", L.TOOL_STOPS):SetPoint("LEFT", tools.draw, "RIGHT", 3, 0)
    toolButton("mark", "ui-stamp", L.TOOL_MARK):SetPoint("LEFT", tools.stops, "RIGHT", 3, 0)
    toolButton("text", "fc:icon-font", L.TOOL_TEXT):SetPoint("LEFT", tools.mark, "RIGHT", 3, 0)
    toolButton("erase", "ui-eraser", L.TOOL_ERASE):SetPoint("LEFT", tools.text, "RIGHT", 3, 0)

    local width = Kit.IconButton(bar, "ui-dot", 28, L.BRUSH_SIZE, function()
        chart.brush = chart.brush % #Routes.Widths + 1
        FDJ.opt.brush = chart.brush
        f:Tools()
    end)
    width:SetPoint("LEFT", tools.erase, "RIGHT", 10, 0)
    local ink = CreateFrame("Button", nil, bar)
    ink:SetSize(28, 28)
    ink:SetPoint("LEFT", width, "RIGHT", 3, 0)
    Kit.Fill(ink, C.raised)
    Kit.Edge(ink, C.edge)
    ink.swatch = ink:CreateTexture(nil, "ARTWORK")
    ink.swatch:SetPoint("TOPLEFT", 6, -6)
    ink.swatch:SetPoint("BOTTOMRIGHT", -6, 6)
    ink:SetScript("OnEnter", function(self) Kit.Tip(self, L.INK_COLOR, L.INK_COLOR_TIP) end)
    ink:SetScript("OnLeave", Kit.HideTip)
    ink:SetScript("OnClick", function(self)
        local items = { { text = L.INK_ROUTE, checked = chart.brushColor == nil, onClick = function()
            chart.brushColor, chart.markColor = nil, nil
            f:Tools()
        end } }
        for i, c in ipairs(FDJ.RouteColors) do
            items[#items + 1] = { text = FDJ.Paint(c, L.INK_N:format(i)), checked = chart.brushColor == i, onClick = function()
                chart.brushColor, chart.markColor = i, i
                f:Tools()
            end }
        end
        Kit.Menu(self, items, 150)
    end)
    f.ink = ink
    f.width = width

    local function action(glyph, tip, fn)
        local b = Kit.IconButton(bar, glyph, 28, tip, fn)
        return b
    end
    f.bFocus = action("ui-expand", L.FOCUS_TIP, function() Journal.SetFocus(not focused) end)
    f.bFocus:SetPoint("RIGHT")
    f.bShare = action("ui-party", L.SHARE_ROUTE_TIP, function() if chart.route then Routes.Share(chart.route) end end)
    f.bShare:SetPoint("RIGHT", f.bFocus, "LEFT", -10, 0)
    f.bExport = action("fc:icon-export", L.EXPORT_TIP, function() if chart.route then FDJ.RouteList.Export(chart.route) end end)
    f.bExport:SetPoint("RIGHT", f.bShare, "LEFT", -3, 0)
    f.bMore = action("fc:icon-gear", L.MORE_TIP, function(b)
        if chart.route then FDJ.RouteList.Menu(b, chart.route, function(route, edit) Journal.ShowRoute(route, edit) end) end
    end)
    f.bMore:SetPoint("RIGHT", f.bExport, "LEFT", -3, 0)
    f.bClear = action("ui-trash", L.CLEAR_TIP, function()
        local route = chart.route
        if route then Kit.Confirm(L.CLEAR_ROUTE:format(route.name), function() Routes.Clear(route) end) end
    end)
    f.bClear:SetPoint("RIGHT", f.bMore, "LEFT", -3, 0)
    f.bUndo = action("ui-undo", L.UNDO_TIP, function() Routes.Undo(chart.route) end)
    f.bUndo:SetPoint("RIGHT", f.bClear, "LEFT", -3, 0)

    pick:SetScript("OnClick", function(_, button)
        if not current then return end
        FDJ.RouteList.OpenPicker(pick, button, current, chart.route, function(route)
            chart:SetRoute(route, true)
            chart:SetTool("view")
        end, {
            { text = L.NEW_ROUTE_DOTS, color = C.accent, onClick = function() Journal.NewChartRoute() end },
            { text = L.IMPORT_DOTS, color = C.accent, onClick = function()
                FDJ.RouteList.ImportDialog(function(route) Journal.ShowRoute(route, false) end)
            end },
        })
    end)

    chart.brush = FDJ.opt.brush or 2
    chart.onTool = function() f:Tools() end

    function f:Tools()
        local route = chart.route
        pick:SetLabel(route and route.name or L.NO_ROUTE)
        pick.label:SetTextColor(RGB(route and C.text or C.muted))
        pick.swatch:SetColorTexture(RGB(route and Routes.Color(route) or C.dim))
        for key, b in pairs(tools) do b:SetActive(chart.tool == key or (key == "view" and not chart:Editing())) end
        for _, b in ipairs({ self.bClear, self.bMore, self.bExport, self.bShare }) do b:SetEnabled(route ~= nil) end
        self.bUndo:SetEnabled(Routes.CanUndo(route))
        local size = 8 + (chart.brush - 1) * 4
        self.width.glyph:ClearAllPoints()
        self.width.glyph:SetPoint("CENTER")
        self.width.glyph:SetSize(size, size)
        self.width.tip = L.BRUSH_SIZE .. ": " .. L["BRUSH_" .. chart.brush]
        self.ink.swatch:SetColorTexture(RGB(chart.brushColor and FDJ.RouteColors[chart.brushColor] or (route and Routes.Color(route)) or C.accent))
        self.bFocus:SetActive(focused)
    end

    function f:Refresh()
        if chart.dungeon ~= current then
            chart:SetRoute(nil)
            chart:SetDungeon(current, 1)
            local list = Routes.ForChart(current)
            if #list > 0 then chart:SetRoute(list[1]) end
        else
            chart:Draw()
        end
        self:Tools()
    end
    f:SetScript("OnHide", function() if palette then palette:Hide() end end)
    FDJ:On("FDJ_ROUTES", function() if f:IsVisible() then f:Tools() end end)
    local toggle = Kit.Button(holder, L.ROUTES or "Routes", nil, 26, function()
        f:ShowTools(not bar:IsShown())
        if not bar:IsShown() and chart:Editing() then chart:SetTool("view") end
    end, nil, "ui-route")
    toggle:SetFrameLevel(chart.view:GetFrameLevel() + 20)
    toggle:SetPoint("TOPRIGHT", chart.view, "TOPRIGHT", -8, -8)
    Kit.Fill(toggle, C.header, 0.92, "BACKGROUND", -8)
    f.routesToggle = toggle
    f:ShowTools(FDJ.db.window.mapTools)
    pages.map = f
end

function Journal.NewChartRoute()
    if not current then return end
    Kit.Prompt(L.NAME_ROUTE, FDJ.RouteTitle(L.ROUTE_DEFAULT, FDJ.DungeonTitle(current)), function(text)
        local route = Routes.Create("chart", current.key, text ~= "" and text or nil)
        Journal.ShowRoute(route, true)
    end)
end

function Journal.ShowRoute(route, edit)
    if route.scope == "world" then
        FDJ:Emit("FDJ_SHOW_WORLD_ROUTE", route, edit)
        return
    end
    local d = FDJ.ChartDungeon(route.key)
    if not d then return end
    Journal.Open(d, "map")
    local map = pages.map
    local chart = map.chart
    chart:SetRoute(route, true)
    chart:SetTool(edit and "draw" or "view")
    map:ShowTools(true)
    map:Tools()
end

local function buildQuests()
    local f = pageFrame()
    f.list = FDJ.QuestList.New(f, false)
    f.list.frame:SetAllPoints(f)
    function f:Refresh() self.list:SetDungeon(current) end
    pages.quests = f
end

local function buildParty()
    local f = pageFrame()
    f.grid = FDJ.PartyGrid.New(f, false)
    f.grid.frame:SetAllPoints(f)
    function f:Refresh() self.grid:SetDungeon(current) end
    pages.party = f
end

local function buildRoutes()
    local f = pageFrame()
    f.list = FDJ.RouteList.New(f, false, { "chart" })
    f.list.frame:SetAllPoints(f)
    f.list.onOpen = Journal.ShowRoute
    f.list.onCreate = function(scope)
        if scope == "chart" then
            Journal.NewChartRoute()
        else
            FDJ.NewWorldRoute(FDJ.ZoneMap(current.zone))
        end
    end
    function f:Refresh()
        self.list:SetSource(function() return Routes.ForChart(current) end)
    end
    pages.routes = f
end

local function buildClears()
    local f = pageFrame()
    f.board = FDJ.ClearBoard.New(f)
    f.board.frame:SetAllPoints(f)
    function f:Refresh() self.board:SetDungeon(current) end
    pages.clears = f
end

function Journal.Settings()
    if FojjiCore and FojjiCore.ToggleOptions then
        if shell then shell:Hide() end
        FojjiCore:ToggleOptions("djsettings")
    end
end

function Journal.SetFocus(on)
    focused = on and true or false
    if not window then return end
    banner:SetShown(not focused)
    sidebar:Hide()
    content:ClearAllPoints()
    content:SetPoint("TOPLEFT", 1, -top)
    content:SetPoint("BOTTOMRIGHT", -1, 1)
    tabRule:SetShown(not focused)
    for _, b in pairs(tabs.buttons) do b:SetShown(not focused) end
    for _, page in pairs(pages) do anchorPage(page) end
    if focused and tabs.current ~= "map" then tabs:Select("map") end
    pages.map:Tools()
end

local function frameWindow()
    window = CreateFrame("Frame", "FojjiCoreDungeonJournal", host or UIParent)
    window:SetAllPoints(host or UIParent)
    Kit.Fill(window, C.frame, 1)
    Kit.Edge(window, C.borderDim)
end

local function makeShell()
    if shell then return shell end
    shell = Kit.Window("FojjiCoreDungeonJournalWindow", FDJ.title, W, H)
    shell:SetFrameStrata("MEDIUM")
    if Addon.UIKit and Addon.UIKit.AboveSettings then Addon.UIKit.AboveSettings(shell) end
    local icon = shell.head:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("LEFT", 14, 0)
    Kit.Logo(icon)
    shell.title:ClearAllPoints()
    shell.title:SetPoint("LEFT", icon, "RIGHT", 10, 0)
    shell.title:SetText("Dungeon Journal")
    local CORE = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
    local metal = shell.head:CreateTexture(nil, "BACKGROUND", nil, 2)
    metal:SetAllPoints()
    metal:SetTexture(CORE .. "header-metal")
    metal:SetAlpha(0.35)
    local wash = Kit.Gradient(shell.head, "HORIZONTAL", C.accent, 0.22, 0, "BACKGROUND", 3)
    wash:SetPoint("TOPLEFT")
    wash:SetPoint("BOTTOMLEFT")
    wash:SetWidth(320)
    local topRule = shell:CreateTexture(nil, "OVERLAY")
    topRule:SetPoint("TOPLEFT", 1, -1)
    topRule:SetPoint("TOPRIGHT", -1, -1)
    topRule:SetHeight(2)
    Kit.Paint(topRule, C.accent, 0.9)
    local headRule = shell.head:CreateTexture(nil, "OVERLAY")
    headRule:SetPoint("BOTTOMLEFT")
    headRule:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.PixelLine(headRule)
    Kit.Paint(headRule, C.accent, 0.35)
    Kit.EdgeColor(shell, C.accent, 0.45)
    icon:SetSize(20, 20)
    local gear = Kit.IconButton(shell.head, "fc:icon-gear", 28, L.SETTINGS, function() Journal.Settings() end)
    gear:SetPoint("RIGHT", shell.close, "LEFT", -4, 0)
    local mini = Kit.Minimizable(shell, "Dungeon Journal")
    if mini then
        gear:ClearAllPoints()
        gear:SetPoint("RIGHT", mini, "LEFT", -4, 0)
    end
    shell.body = CreateFrame("Frame", nil, shell)
    shell.body:SetPoint("TOPLEFT", 0, -HEAD)
    shell.body:SetPoint("BOTTOMRIGHT", 0, 0)
    local pos = FDJ.db.window
    local scale = Addon.WindowScale()
    local factor = 1 / 1.1
    shell:SetScale(scale * factor)
    if not pos.scaled then
        for _, k in ipairs({ "w", "h", "x", "y" }) do if pos[k] then pos[k] = pos[k] / scale end end
        pos.scaled = true
    end
    if pos.w and pos.h then shell:SetSize(math.max(pos.w, 940), math.max(pos.h, 620)) end
    if pos.x and pos.y then
        shell:ClearAllPoints()
        shell:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x / factor, pos.y / factor)
    end
    Addon.UIKit.FollowDisplay(shell, 940, 620, factor)()
    function shell:OnMoved()
        local x, y = self:GetLeft(), self:GetTop()
        if x and y then pos.x, pos.y = x * factor, y * factor end
    end
    Kit.Resizable(shell, 940, 620, function(self)
        pos.w, pos.h = self:GetWidth(), self:GetHeight()
        self:OnMoved()
    end)
    if shell.grip then shell.grip:SetFrameLevel(shell:GetFrameLevel() + 90) end
    FDJ.EscapeCloses("FojjiCoreDungeonJournalWindow")
    return shell
end

-- the journal's own window: its Wishlist tab covers the journal with the wishlist of every dungeon
function Journal.ShellWishlist(on)
    if not shell then return end
    if on and not shell.wish then
        local w = CreateFrame("Frame", nil, shell.body)
        w:SetAllPoints()
        w:SetFrameLevel(shell.body:GetFrameLevel() + 60)
        w:EnableMouse(true)
        Kit.Fill(w, C.content)
        local list = CreateFrame("Frame", nil, w)
        list:SetPoint("TOPLEFT", PAD, -16)
        list:SetPoint("BOTTOMRIGHT", -PAD, 14)
        accountWishlist(list)
        w.list = list
        shell.wish = w
    end
    if shell.wish then
        shell.wish:SetShown(on and true or false)
        if on then shell.wish.list:Refresh() end
    end
    if shell.tabJournal then shell.tabJournal:SetOn(not on) shell.tabWish:SetOn(on and true or false) end
end

local function attach(target)
    local changed = window:GetParent() ~= target
    window:SetParent(target)
    window:ClearAllPoints()
    window:SetAllPoints(target)
    window:SetFrameLevel(target:GetFrameLevel() + 1)
    if home then
        local own = target ~= host
        home.tabWish:SetShown(own)
        home.wishBar:SetShown(own)
        if not own and home.wish and home.wish:IsShown() then home.showList(homeMode) end
    end
    window:Show()
    if changed then Addon.UIKit.RefreshScale() end
end

local CARD_COORDS = { 0, 0.68359375, 0, 0.7421875 }
local CARD_W, CARD_GAP = 258, 12
-- the game's own loading screens for the Forever dungeons (LoadingScreens.MainImageFileDataID)
local COVERS = {
    hallofthanes = 7963781,
    lordaeron = 7963782,
    excavation = 7963777,
    dalaran = 7963775,
    drowned = 7963741,
    kroldok = 7963780,
    alcaz = 7963734,
    blackmaw = 7963784,
    shaper = 7963783,
}
local COVER_COORDS = { 0.16, 0.84, 0.17, 0.83 }
local ATLASES = {
    Horde = { "MountJournalIcons-Horde", "QuestPortraitIcon-Horde-small", "honorsystem-portrait-horde", "HordeSymbol" },
    Alliance = { "MountJournalIcons-Alliance", "QuestPortraitIcon-Alliance-small", "honorsystem-portrait-alliance", "AllianceSymbol" },
}
local CRESTS = {
    Horde = {
        { "Interface\\Timer\\Horde-Logo", 0.12, 0.88, 0.12, 0.88 },
        { "Interface\\TargetingFrame\\UI-PVP-Horde", 0.09, 0.55, 0.04, 0.50 },
        { "Interface\\FriendsFrame\\PlusManz-Horde" },
    },
    Alliance = {
        { "Interface\\Timer\\Alliance-Logo", 0.12, 0.88, 0.12, 0.88 },
        { "Interface\\TargetingFrame\\UI-PVP-Alliance", 0.09, 0.55, 0.04, 0.50 },
        { "Interface\\FriendsFrame\\PlusManz-Alliance" },
    },
}
local RING = { Horde = { 0.80, 0.18, 0.12 }, Alliance = { 0.25, 0.50, 0.95 } }
local atlasPick = {}

local function crestAtlas(side)
    if atlasPick[side] ~= nil then return atlasPick[side] or nil end
    atlasPick[side] = false
    if C_Texture and C_Texture.GetAtlasInfo then
        for _, name in ipairs(ATLASES[side] or {}) do
            if C_Texture.GetAtlasInfo(name) then atlasPick[side] = name break end
        end
    end
    return atlasPick[side] or nil
end

local crestPick = {}
local function setCrest(tex, side)
    local pick = crestPick[side]
    if pick then
        tex:SetTexture(pick[1])
        tex:SetTexCoord(pick[2] or 0, pick[3] or 1, pick[4] or 0, pick[5] or 1)
        return
    end
    for _, c in ipairs(CRESTS[side]) do
        tex:SetTexture(c[1])
        local id = tex.GetTextureFileID and tex:GetTextureFileID()
        if id and id ~= 0 then
            crestPick[side] = c
            tex:SetTexCoord(c[2] or 0, c[3] or 1, c[4] or 0, c[5] or 1)
            return
        end
    end
    crestPick[side] = CRESTS[side][#CRESTS[side]]
    setCrest(tex, side)
end

function Journal.MakeBadge(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    f.shadow = f:CreateTexture(nil, "OVERLAY", nil, 1)
    f.shadow:SetPoint("TOPLEFT", -2, 2)
    f.shadow:SetPoint("BOTTOMRIGHT", 2, -2)
    f.shadow:SetTexture(FDJ.Glyph("fc:badge-disc"))
    f.shadow:SetVertexColor(0, 0, 0, 0.55)
    f.disc = f:CreateTexture(nil, "OVERLAY", nil, 2)
    f.disc:SetAllPoints()
    f.disc:SetTexture(FDJ.Glyph("fc:badge-disc"))
    f.disc:SetVertexColor(0.03, 0.03, 0.04, 0.92)
    f.crest = f:CreateTexture(nil, "OVERLAY", nil, 3)
    f.crest:SetPoint("CENTER")
    f.ring = f:CreateTexture(nil, "OVERLAY", nil, 4)
    f.ring:SetAllPoints()
    f.ring:SetTexture(FDJ.Glyph("fc:badge-ring"))
    function f:SetSide(side)
        if not RING[side] then self:Hide() return end
        local atlas = crestAtlas(side)
        self.crest:SetDesaturated(false)
        self.crest:SetAlpha(1)
        if atlas then
            self.crest:SetTexCoord(0, 1, 0, 1)
            self.crest:SetAtlas(atlas)
            self.crest:SetSize(size, size)
            self.disc:Hide()
            self.ring:Hide()
        else
            setCrest(self.crest, side)
            self.crest:SetSize(size * 0.86, size * 0.86)
            local c = RING[side]
            self.ring:SetVertexColor(c[1], c[2], c[3], 1)
            self.disc:Show()
            self.ring:Show()
        end
        self:Show()
    end
    f:Hide()
    return f
end

function Journal.CoverFor(d) return d and COVERS[d.key] end

local SCREENS = "Interface\\Glues\\LoadingScreens\\"
local RAID_SCREENS = {
    raid_onyxia = { "camelot160/main/loadscreen_camelot_onyxiaslair", "camelot160/main/loadscreen_camelot_onyxia",
        "LoadScreenRaid" },
    raid_barrow = { "camelot160/main/loadscreen_camelot_barrowdeeps", "camelot160/main/loadscreen_camelot_barrowdeep",
        "camelot160/main/loadscreen_camelot_barrowdens" },
    raid_hyjal = { "camelot160/main/loadscreen_camelot_mounthyjal", "camelot160/main/loadscreen_camelot_hyjal",
        "camelot160/main/loadscreen_camelot_hyjalsummit" },
}
local raidScreens = {}
function Journal.ScreenFile(name)
    if type(name) ~= "string" or name == "" or not GetFileIDFromPath then return nil end
    local ok, id = pcall(GetFileIDFromPath, SCREENS .. name)
    if ok and type(id) == "number" and id > 0 then return id end
end
function Journal.RaidScreen(d)
    if not (d and d.raid) then return nil end
    local hit = raidScreens[d.key]
    if hit == nil then
        hit = false
        for _, name in ipairs(RAID_SCREENS[d.key] or {}) do
            local id = Journal.ScreenFile(name)
            if id then
                hit = { id = id, name = name, wide = name:find("/", 1, true) ~= nil }
                break
            end
        end
        if not hit and d.picture then hit = { id = FDJ.media .. d.picture, name = d.picture, wide = true } end
        raidScreens[d.key] = hit
    end
    return hit or nil
end
local RAID_WIDE = { 0.04, 0.96, 0, 1 }
local RAID_TALL = { 0.07, 0.93, 0.185, 0.808 }

local function cardArt(b, d, zoom)
    for _, t in ipairs(b.tiles) do t:Hide() end
    if d.raid then
        local screen = Journal.RaidScreen(d)
        if not screen then b.art:Hide() return end
        b.art:SetTexture(screen.id)
        local c = screen.wide and RAID_WIDE or RAID_TALL
        local x1, x2, y1, y2 = c[1], c[2], c[3], c[4]
        local w, h = b:GetSize()
        local taller = w and w > 0 and h / w / (95 / 175) or 1
        if screen.wide then
            local half = (x2 - x1) / 2 / math.max(1, taller)
            x1, x2 = 0.5 - half, 0.5 + half
        else
            local half = math.min(0.5, (y2 - y1) / 2 * taller)
            y1, y2 = 0.5 - half, 0.5 + half
        end
        if zoom then
            local dx, dy = (x2 - x1) * 0.04, (y2 - y1) * 0.04
            x1, x2, y1, y2 = x1 + dx, x2 - dx, y1 + dy, y2 - dy
        end
        b.art:SetTexCoord(x1, x2, y1, y2)
        b.art:Show()
        return
    end
    local cover = not d.art and COVERS[d.key]
    if d.art or cover then
        b.art:SetTexture(cover or d.art[1])
        local c = cover and COVER_COORDS or CARD_COORDS
        local x1, x2, y1, y2 = c[1], c[2], c[3], c[4]
        if zoom then
            local dx, dy = (x2 - x1) * 0.04, (y2 - y1) * 0.04
            x1, x2, y1, y2 = x1 + dx, x2 - dx, y1 + dy, y2 - dy
        end
        b.art:SetTexCoord(x1, x2, y1, y2)
        b.art:Show()
        return
    end
    b.art:Hide()
    local mapID = FDJ.ZoneMap(d.zone)
    local list, info = FDJ.ChartTiles(mapID or 0)
    if not list then return end
    local cols = (info and info.wide) or 4
    local rows = math.ceil(#list / cols)
    local w, h = b:GetWidth(), b:GetHeight()
    local t = w / (cols * 1002 / 1024)
    local mapH = rows * t * (668 / 768)
    local oy = math.max(0, (mapH - h) / 2)
    for i, fid in ipairs(list) do
        local tex = b.tiles[i]
        if not tex then
            tex = b:CreateTexture(nil, "BACKGROUND", nil, 1)
            b.tiles[i] = tex
        end
        local c, r = (i - 1) % cols, math.floor((i - 1) / cols)
        tex:SetTexture(fid)
        tex:SetSize(t, t)
        tex:ClearAllPoints()
        tex:SetPoint("TOPLEFT", b, "TOPLEFT", c * t, -r * t + oy)
        tex:SetDesaturated(true)
        tex:SetVertexColor(0.8, 0.8, 0.8)
        tex:Show()
    end
end

local function makeCard()
    local b = CreateFrame("Button", nil, home.scroll.content)
    b:SetClipsChildren(true)
    Kit.Fill(b, C.field)
    b.tiles = {}
    b.art = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.art:SetAllPoints()
    b.shade = Kit.Gradient(b, "VERTICAL", C.shadow, 0.92, 0, "BACKGROUND", 3)
    b.shade:SetPoint("BOTTOMLEFT"); b.shade:SetPoint("BOTTOMRIGHT"); b.shade:SetHeight(76)
    b.topShade = Kit.Gradient(b, "VERTICAL", C.shadow, 0, 0.55, "BACKGROUND", 3)
    b.topShade:SetPoint("TOPLEFT"); b.topShade:SetPoint("TOPRIGHT"); b.topShade:SetHeight(28)
    b.hl = Kit.Fill(b, C.white, 0, "ARTWORK")
    Kit.Edge(b, C.borderDim)
    b.family = Kit.Text(b, 10, C.muted)
    b.family:SetPoint("BOTTOMLEFT", 11, 54)
    b.name = Addon.Localize(b:CreateFontString(nil, "OVERLAY"))
    Addon.UIKit.Type(b.name, 17, Addon.UIKit.Style.artShadow, nil, "OUTLINE")
    b.name:SetTextColor(1, 0.82, 0)
    b.name:SetShadowColor(0, 0, 0, 1)
    b.name:SetPoint("BOTTOMLEFT", 11, 33)
    b.name:SetPoint("RIGHT", -11, 0)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.range = Kit.Text(b, 12, C.white)
    b.range:SetPoint("BOTTOMLEFT", 11, 11)
    b.kills = Kit.Text(b, 12, C.text, "RIGHT")
    b.kills:SetPoint("BOTTOMRIGHT", -11, 11)
    b.pill = CreateFrame("Frame", nil, b)
    b.pill:SetSize(40, 22)
    b.pill:SetPoint("BOTTOMRIGHT", -6, 5)
    Kit.Fill(b.pill, C.shadow, 0.8)
    Kit.Edge(b.pill, C.quest, 0.7)
    b.pill.icon = b.pill:CreateTexture(nil, "ARTWORK")
    b.pill.icon:SetSize(14, 14)
    b.pill.icon:SetPoint("LEFT", 5, 0)
    b.pill.icon:SetTexture("Interface\\GossipFrame\\AvailableQuestIcon")
    b.pill.text = Kit.Text(b.pill, 12, C.quest, "LEFT")
    b.pill.text:SetPoint("LEFT", b.pill.icon, "RIGHT", 3, 0)
    b.access = setmetatable({}, { __index = function(list, k)
        local f = CreateFrame("Frame", nil, b)
        f:SetSize(26, 26)
        f:EnableMouse(true)
        f.bg = Kit.Fill(f, C.shadow, 0.8)
        f.edge = Kit.Edge(f, C.borderDim)
        f.icon = f:CreateTexture(nil, "ARTWORK")
        f.icon:SetPoint("TOPLEFT", 2, -2)
        f.icon:SetPoint("BOTTOMRIGHT", -2, 2)
        Addon.UIKit.Crop(f.icon)
        f:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(Addon.TrText(C_Item.GetItemInfo(e.item) or Addon.Tr(e.name or "")), 1, 0.82, 0.3)
            GameTooltip:AddLine(Addon.Tr(e.why or ""), 0.8, 0.8, 0.8, true)
            local has = FDJ.AccessHas(e)
            local missing = e.need == "required" and not self:GetParent().dungeon.raid and L.ACCESS_NO_KEY or L.ACCESS_MISSING
            GameTooltip:AddLine(Addon.TrText(has and L.ACCESS_HAVE or missing), RGB(has and C.good or C.bad))
            GameTooltip:Show()
        end)
        f:SetScript("OnLeave", function() Kit.HideTip() end)
        f:SetScript("OnMouseUp", function(self)
            if self:GetParent().dungeon then Journal.Select(self:GetParent().dungeon, "access") end
        end)
        f:Hide()
        list[k] = f
        return f
    end })
    b.side = Journal.MakeBadge(b, 32)
    b.side:SetPoint("TOPLEFT", 9, -9)
    b.here = Kit.Text(b, 9, C.accent)
    b.here:SetPoint("TOPLEFT", 20, -7)
    b:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.06)
        Kit.EdgeColor(self, C.accent)
        if self.dungeon then cardArt(self, self.dungeon, true) end
        local d = self.dungeon
        if d then
            local body = d.raid and { { L.BOSSES, tostring(#d.bosses) } }
                or { { L.LEVELS, d.range[1] .. "-" .. d.range[2] }, { L.BOSSES, tostring(#d.bosses) }, { d.zone } }
            if d.soon then body[#body + 1] = { "Not open yet: what's known so far", nil, C.warn } end
            Kit.Tip(self, FDJ.DungeonTitle(d), body)
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        Kit.EdgeColor(self, self.isHere and C.accent or C.borderDim)
        if self.dungeon then cardArt(self, self.dungeon, false) end
        Kit.HideTip()
    end)
    b:SetScript("OnClick", function(self)
        if self.dungeon then Journal.Select(self.dungeon, "overview") end
    end)
    return b
end

local SLOT_ORDER = { INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CLOAK = 4, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
    INVTYPE_WRIST = 6, INVTYPE_HAND = 7, INVTYPE_WAIST = 8, INVTYPE_LEGS = 9, INVTYPE_FEET = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12,
    INVTYPE_WEAPON = 13, INVTYPE_2HWEAPON = 13, INVTYPE_WEAPONMAINHAND = 13, INVTYPE_WEAPONOFFHAND = 14, INVTYPE_SHIELD = 14,
    INVTYPE_HOLDABLE = 14, INVTYPE_RANGED = 15, INVTYPE_RANGEDRIGHT = 15, INVTYPE_THROWN = 15, INVTYPE_RELIC = 15 }
local function slotOf(itemID)
    local _, _, _, loc = C_Item.GetItemInfoInstant(itemID)
    if type(loc) ~= "string" or loc == "" then return nil, 99 end
    local name = _G[loc]
    return type(name) == "string" and name or nil, SLOT_ORDER[loc] or 50
end

accountWishlist = function(f)
    f.state = f.state or { who = "all", group = "dungeon", query = "", set = "all" }
    local st = f.state

    local top = CreateFrame("Frame", nil, f)
    top:SetPoint("TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", 0, 0)
    top:SetHeight(46)
    Kit.Fill(top, C.panel, 0.9)
    local totals = Kit.Text(top, "small", C.muted)
    totals:SetPoint("LEFT", 14, 0)
    local best = CreateFrame("Button", nil, top)
    best:SetPoint("TOPRIGHT")
    best:SetPoint("BOTTOMLEFT", top, "BOTTOM", -50, 0)
    best:SetClipsChildren(true)
    best.tiles = {}
    best.art = best:CreateTexture(nil, "BACKGROUND", nil, 1)
    best.art:SetAllPoints()
    best.fade = Kit.Gradient(best, "HORIZONTAL", C.panel, 1, 0.35, "BACKGROUND", 3)
    best.fade:SetAllPoints()
    best.cap = Kit.Text(best, "tiny", C.accent)
    best.cap:SetPoint("LEFT", 14, 0)
    best.cap:SetText("Suggested run")
    best.name = Kit.Text(best, "normal", C.white)
    best.name:SetPoint("LEFT", best.cap, "RIGHT", 12, 0)
    best.name:SetPoint("RIGHT", -80, 0)
    best.name:SetWordWrap(true)
    best.pin = Kit.MapPinButton(best, 26, function()
        local spot = best.d and FDJ.EntranceSpot(best.d.key)
        if spot then return spot.m, spot.x, spot.y, FDJ.DungeonTitle(best.d) end
    end)
    best.pin:SetPoint("RIGHT", -12, 0)
    best.way = Kit.WaypointButton(best, 26, function()
        local spot = best.d and FDJ.EntranceSpot(best.d.key)
        if spot then return spot.m, spot.x, spot.y, FDJ.DungeonTitle(best.d) end
    end)
    best.way:SetPoint("RIGHT", best.pin, "LEFT", -4, 0)
    best:SetScript("OnClick", function(self)
        if not self.d then return end
        if Journal.ShowJournalTab then Journal.ShowJournalTab() end
        Journal.Select(self.d, "overview")
    end)
    best:SetScript("OnEnter", function(self) if self.d then Kit.Tip(self, FDJ.DungeonTitle(self.d), self.detail) end end)
    best:SetScript("OnLeave", function() Kit.HideTip() end)

    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -10)
    bar:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT", 0, -10)
    bar:SetHeight(28)
    local whoBtn
    whoBtn = Kit.Button(bar, "All characters", 170, 28, function(self)
        local items = { { text = "All characters", checked = st.who == "all", onClick = function() st.who = "all" f:Refresh() end } }
        for _, who in ipairs(Runs.WishCharacters()) do
            items[#items + 1] = { text = FDJ.Paint(FDJ.Party.ClassColor(who.class), who.name) .. (who.me and FDJ.Paint("dim", "  (you)") or ""),
                checked = st.who == who.key, onClick = function() st.who = who.key f:Refresh() end }
        end
        if st.who ~= "all" and st.who ~= FDJ.charKey then
        end
        Kit.Menu(self, items, 200)
    end, "dropdown")
    whoBtn:SetPoint("LEFT", 0, 0)
    local seg = Kit.Segmented(bar, { { "dungeon", "By dungeon" }, { "slot", "By slot" } }, function(key)
        st.group = key
        f:Refresh()
    end)
    seg:SetSize(200, 28)
    seg:SetPoint("LEFT", whoBtn, "RIGHT", 8, 0)
    -- which BiS plan the list shows: all of them, one, or only what was wished for by hand
    local function setLabel(key)
        if key == "hand" then return L.WISHLIST_SET_HAND end
        if key == "all" then return L.WISHLIST_SET_ALL end
        return L.WISHLIST_BIS:format(key)
    end
    local setBtn
    setBtn = Kit.Button(bar, L.WISHLIST_SET_ALL, nil, 28, function(self)
        local function pick(key) return function() st.set = key f:Refresh() end end
        local items = { { text = L.WISHLIST_SET_ALL, checked = st.set == "all", onClick = pick("all") } }
        local names = FDJ.Gear and FDJ.Gear.SetNames and FDJ.Gear.SetNames() or {}
        if #names > 0 then items[#items + 1] = { text = L.WISHLIST_SET_PLANS, title = true } end
        for _, name in ipairs(names) do
            items[#items + 1] = { text = FDJ.Paint("accent", name), checked = st.set == name, onClick = pick(name) }
        end
        items[#items + 1] = { text = L.WISHLIST_SET_HAND, checked = st.set == "hand", onClick = pick("hand") }
        local w = 180
        local UK = Addon.UIKit
        for _, it in ipairs(items) do if UK and UK.TextWidth then w = math.max(w, UK.TextWidth(it.text, 13) + 60) end end
        Kit.Menu(self, items, w)
    end, "dropdown")
    setBtn.minWidth = 130
    setBtn:SetPoint("LEFT", seg, "RIGHT", 8, 0)
    local tidy = Kit.IconButton(bar, "fc:icon-trash", 28, "Remove owned items", function()
        Kit.Confirm("Remove the items you own from your wishlist?", function()
            Runs.ClearOwned()
            f:Refresh()
        end)
    end)
    tidy:SetPoint("RIGHT", 0, 0)
    local search = Kit.Input(bar, 200, 28, "Search the wishlist...", function(_, text)
        st.query = (text or ""):lower()
        FDJ.Debounce("wishsearch", 0.2, function() f:Refresh() end)
    end, nil, "fc:icon-search")
    search:SetPoint("LEFT", setBtn, "RIGHT", 8, 0)
    search:SetPoint("RIGHT", tidy, "LEFT", -8, 0)
    tidy.tip, tidy.tipBody = "Remove owned items", "Takes everything you already own (bags, bank or worn) off this character's wishlist."

    local scroll = Kit.Scroller(f)
    scroll:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -10)
    scroll:SetPoint("BOTTOMRIGHT", 0, 0)
    local empty = Kit.Text(f, "normal", C.muted, "CENTER")
    empty:SetWordWrap(true)
    local collapsed = {}
    local cards = Kit.Pool(function()
        local c = CreateFrame("Frame", nil, scroll.content)
        Kit.Fill(c, C.panel, 0.97)
        c.head = CreateFrame("Button", nil, c)
        c.head:SetPoint("TOPLEFT")
        c.head:SetPoint("TOPRIGHT")
        c.head:SetHeight(34)
        Kit.Fill(c.head, C.accent, 0.075)
        c.arrow = Kit.Glyph(c.head, "fc:icon-chevron-down", 12, C.muted)
        c.arrow:SetPoint("LEFT", 10, 0)
        c.title = Kit.Text(c.head, "normal", C.white)
        c.title:SetPoint("LEFT", 32, 0)
        c.meta = Kit.Text(c.head, "tiny", C.muted)
        c.meta:SetPoint("LEFT", c.title, "RIGHT", 12, 0)
        c.head:SetScript("OnClick", function()
            if c.key then
                collapsed[c.key] = not collapsed[c.key]
                f:Refresh()
            end
        end)
        c.head:SetScript("OnEnter", function() c.title:SetTone(C.accent) end)
        c.head:SetScript("OnLeave", function() c.title:SetTone(C.white) end)
        c.open = Kit.Button(c.head, "Open", 70, 24, function()
            if not c.d then return end
            if Journal.ShowJournalTab then Journal.ShowJournalTab() end
            Journal.Select(c.d, "overview")
        end, "ghost")
        c.open:SetPoint("RIGHT", -12, 0)
        c.open.tip, c.open.tipBody = "Open in the journal", "Its bosses, loot and quests."
        c.pin = Kit.MapPinButton(c.head, 24, function()
            local spot = c.d and FDJ.EntranceSpot(c.d.key)
            if spot then return spot.m, spot.x, spot.y, FDJ.DungeonTitle(c.d) end
        end)
        c.pin:SetPoint("RIGHT", c.open, "LEFT", -8, 0)
        c.way = Kit.WaypointButton(c.head, 24, function()
            local spot = c.d and FDJ.EntranceSpot(c.d.key)
            if spot then return spot.m, spot.x, spot.y, FDJ.DungeonTitle(c.d) end
        end)
        c.way:SetPoint("RIGHT", c.pin, "LEFT", -4, 0)
        c.rule = Kit.Line(c.head, "BOTTOM", C.borderDim, 0.8)
        return c
    end)
    local rows = Kit.Pool(function()
        local r = CreateFrame("Button", nil, scroll.content)
        r:SetHeight(42)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.hl = r:CreateTexture(nil, "BACKGROUND", nil, 2)
        r.hl:SetAllPoints()
        r.hl:SetColorTexture(1, 1, 1, 0)
        r.icon = Kit.ItemIcon(r, 30)
        r.icon:SetPoint("LEFT", 14, 0)
        r.icon:EnableMouse(false)
        r.name = Kit.Text(r, "normal", C.text)
        r.name:SetPoint("TOPLEFT", 56, -6)
        r.name:SetWordWrap(true)
        r.sub = Kit.Text(r, "tiny", C.muted)
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)
        r.sub:SetWordWrap(true)
        r.del = Kit.IconButton(r, "fc:icon-trash", 26, "Remove from the wishlist", function() r:Remove() end)
        r.del:SetPoint("RIGHT", -12, 0)
        r.look = Kit.IconButton(r, "fc:icon-eye", 26, "Preview it", function() if r.itemID then FDJ.PreviewItem(r.itemID) end end)
        r.look:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
        r.odds = Kit.Text(r, "small", C.muted, "RIGHT")
        r.odds:SetPoint("RIGHT", r.look, "LEFT", -16, 0)
        r.name:SetPoint("RIGHT", r, "RIGHT", -150, 0)
        r.sub:SetPoint("RIGHT", r, "RIGHT", -150, 0)
        r.rule = Kit.Line(r, "BOTTOM", C.borderDim, 0.35)
        function r:Remove()
            local e = self.e
            if not e then return end
            local function drop()
                for _, w in ipairs(e.wanters) do
                    if w.plan then
                        if FDJ.Gear and FDJ.Gear.RemoveItem then FDJ.Gear.RemoveItem(e.itemID) end
                    else
                        Runs.ToggleWish(e.itemID, w.key)
                    end
                end
                FDJ:Emit("FDJ_WISHES")
            end
            local plan
            for _, w in ipairs(e.wanters) do if w.plan then plan = w.plan end end
            if plan then
                local name = C_Item.GetItemInfo(e.itemID) or "this item"
                Kit.Confirm(Addon.Tr("Take %s out of your BiS plan \"%s\"?"):format(name, plan), drop)
            else
                drop()
            end
        end
        r:SetScript("OnEnter", function(self)
            self.hl:SetColorTexture(1, 1, 1, 0.04)
            if not self.itemID then return end
            GameTooltip:SetOwner(self.icon, "ANCHOR_RIGHT")
            FDJ.ItemTip(self.itemID)
            if self.e.plan then GameTooltip:AddLine(L.WISHLIST_BIS:format(self.e.plan), RGB(C.accent)) end
            GameTooltip:Show()
        end)
        local function leave(self)
            self.hl:SetColorTexture(1, 1, 1, 0)
            if GameTooltip:IsOwned(self.icon) then Kit.HideTip() end
        end
        r:SetScript("OnLeave", leave)
        r:SetScript("OnHide", leave)
        r:SetScript("OnClick", function(self, button)
            local e = self.e
            if not e then return end
            local _, link = C_Item.GetItemInfo(e.itemID)
            if button == "LeftButton" and link and IsModifiedClick() then HandleModifiedItemClick(link) return end
            if button == "RightButton" then
                local items = {
                    { text = "Remove from the wishlist", onClick = function() self:Remove() end },
                    { text = "Preview", onClick = function() FDJ.PreviewItem(e.itemID) end },
                }
                if e.boss then items[#items + 1] = { text = "Show its boss", onClick = function()
                    if Journal.ShowJournalTab then Journal.ShowJournalTab() end
                    Journal.Open(e.boss.dungeon, "overview", e.boss)
                end } end
                if e.plan and FDJ.Plan and FDJ.Plan.ToggleWindow then items[#items + 1] = { text = "Open the BiS Manager", onClick = function() FDJ.Plan.ToggleWindow() end } end
                Kit.Menu(self, items, 200)
                return
            end
            if e.boss then
                if Journal.ShowJournalTab then Journal.ShowJournalTab() end
                Journal.Open(e.boss.dungeon, "overview", e.boss)
            end
        end)
        return r
    end)

    local function collect()
        local byItem, list = {}, {}
        local chars = Runs.WishCharacters()
        local function want(itemID, who, plan)
            local e = byItem[itemID]
            if not e then
                local src = FDJ.LootSources[itemID] and FDJ.LootSources[itemID][1]
                e = { itemID = itemID, boss = src and src.boss, odds = src and src.odds, wanters = {} }
                byItem[itemID] = e
                list[#list + 1] = e
            end
            if plan then e.plan = plan else e.hand = true end
            e.wanters[#e.wanters + 1] = { key = who.key, name = who.name, class = who.class, me = who.me, plan = plan }
        end
        local me = { key = FDJ.charKey, name = FDJ.PlayerName(), class = select(2, UnitClass("player")), me = true }
        for _, who in ipairs(chars) do
            if st.who == "all" or st.who == who.key then
                for itemID in pairs(who.wishes) do want(itemID, who) end
            end
        end
        if (st.who == "all" or st.who == FDJ.charKey) and FDJ.Gear and FDJ.Gear.Wanted then
            for itemID, plan in pairs(FDJ.Gear.Wanted()) do
                local ok, have = pcall(Runs.Owns, itemID)
                if not (ok and have) then want(itemID, me, plan) end
            end
        end
        if st.set ~= "all" then
            local keep = {}
            for _, e in ipairs(list) do
                local hit = st.set == "hand" and e.hand
                if not hit and e.plan and st.set ~= "hand" and FDJ.Gear and FDJ.Gear.SetsWith then
                    for _, name in ipairs(FDJ.Gear.SetsWith(e.itemID)) do if name == st.set then hit = true break end end
                end
                if hit then keep[#keep + 1] = e end
            end
            list = keep
        end
        if st.query ~= "" then
            local keep = {}
            for _, e in ipairs(list) do
                local name = (C_Item.GetItemInfo(e.itemID) or ""):lower()
                local hay = name .. " " .. (e.boss and (e.boss.n or ""):lower() or "") .. " " .. (e.boss and FDJ.DungeonTitle(e.boss.dungeon):lower() or "")
                if hay:find(st.query, 1, true) then keep[#keep + 1] = e end
            end
            list = keep
        end
        return list
    end

    function f:Refresh()
        cards:Reset()
        rows:Reset()
        seg:Select(st.group, true)
        local whoName = "All characters"
        for _, who in ipairs(Runs.WishCharacters()) do if who.key == st.who then whoName = who.name end end
        if st.who == FDJ.charKey then whoName = FDJ.PlayerName() end
        whoBtn:SetLabel(whoName)
        if st.set ~= "all" and st.set ~= "hand" then
            local still
            for _, name in ipairs(FDJ.Gear and FDJ.Gear.SetNames and FDJ.Gear.SetNames() or {}) do if name == st.set then still = true end end
            if not still then st.set = "all" end
        end
        setBtn:SetLabel(setLabel(st.set))

        local list = collect()
        local groups, byKey = {}, {}
        for _, e in ipairs(list) do
            local key, title, order, d
            if st.group == "slot" then
                local sname, sorder = slotOf(e.itemID)
                key, title, order = "s" .. sorder .. (sname or ""), sname or "Other items", sorder
            elseif e.boss then
                d = e.boss.dungeon
                key, title, order = "d" .. tostring(d.key), FDJ.DungeonTitle(d), d.range and d.range[1] or 0
            else
                key, title, order = "other", "From quests and elsewhere", 999
            end
            local g = byKey[key]
            if not g then
                g = { key = key, title = title, order = order, d = d, items = {} }
                byKey[key] = g
                groups[#groups + 1] = g
            end
            g.items[#g.items + 1] = e
        end
        table.sort(groups, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.title < b.title
        end)

        local level = FDJ.Level()
        local nDungeons, bestG, bestN = 0, nil, 0
        for _, g in ipairs(groups) do
            if g.d then
                nDungeons = nDungeons + 1
                local d = g.d
                local fits = d.range and level >= d.range[1] - 3 and level <= d.range[2] + 6
                local n = #g.items + (fits and 100 or 0)
                if n > bestN then bestG, bestN = g, n end
            end
        end
        if st.group == "slot" then
            local seen = {}
            nDungeons = 0
            for _, e in ipairs(list) do
                if e.boss and not seen[e.boss.dungeon] then seen[e.boss.dungeon] = true nDungeons = nDungeons + 1 end
            end
        end
        totals:SetText(FDJ.Paint("white", #list) .. "  " .. Addon.Tr("Items wanted")
            .. FDJ.Paint("dim", "     /     ") .. FDJ.Paint("white", nDungeons) .. "  " .. Addon.Tr("Dungeons to run"))
        best:SetShown(bestG ~= nil)
        if bestG and bestG.d then
            local d = bestG.d
            best.d = d
            best.name:SetText(FDJ.DungeonTitle(d))
            best.detail = (d.zone or "") .. "   ·   " .. L.ITEMS_N:format(#bestG.items)
            if best:GetWidth() > 1 then cardArt(best, d, false) best.art:SetAlpha(0.55) end
            local spot = FDJ.EntranceSpot(d.key)
            best.pin:SetShown(spot ~= nil)
            best.way:SetShown(spot ~= nil)
        else
            best.d = nil
        end

        local y, width = 0, math.max(300, scroll:GetWidth() - 10)
        scroll.content:SetWidth(width)
        for _, g in ipairs(groups) do
            table.sort(g.items, function(a, b)
                if st.group == "slot" then
                    local da = a.boss and a.boss.dungeon.range and a.boss.dungeon.range[1] or 999
                    local db = b.boss and b.boss.dungeon.range and b.boss.dungeon.range[1] or 999
                    if da ~= db then return da < db end
                else
                    local _, sa = slotOf(a.itemID)
                    local _, sb = slotOf(b.itemID)
                    if sa ~= sb then return sa < sb end
                end
                return a.itemID < b.itemID
            end)
            local c = cards:Get()
            c.d = g.d
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -y)
            c:SetWidth(width)
            c.key = g.key
            local folded = collapsed[g.key] and st.query == "" and st.set == "all" and st.who == "all"
            if st.query ~= "" or st.set ~= "all" or st.who ~= "all" then
                folded = collapsed[g.key .. ":filtered"]
                c.key = g.key .. ":filtered"
            end
            Kit.Crisp(c.arrow, folded and "fc:icon-chevron-right" or "fc:icon-chevron-down", 12)
            c.title:SetTone(C.white)
            c.title:SetText(g.title)
            local d = g.d
            if d then
                c.meta:SetText(d.range and (d.range[1] .. "–" .. d.range[2]) or "")
                local here = FDJ.CurrentMapInstance()
                local spot = FDJ.EntranceSpot(d.key) and not (here and here.key == d.key)
                c.way:SetShown(spot and true or false)
                c.pin:SetShown(spot and true or false)
                c.open:Show()
            else
                c.meta:SetText("")
                c.way:Hide() c.pin:Hide() c.open:Hide()
            end
            local ry = y + 34
            if not folded then
            for i, e in ipairs(g.items) do
                local r = rows:Get()
                r.e, r.itemID = e, e.itemID
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -ry)
                r:SetWidth(width)
                r:SetFrameLevel(c:GetFrameLevel() + 2)
                r.icon:SetItem(e.itemID)
                local name, quality = FDJ.ItemLabel(e.itemID)
                r.name:SetText(name)
                local qc = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
                if qc then r.name:SetTextColor(qc.r, qc.g, qc.b) else r.name:SetTextColor(RGB(C.text)) end
                local parts = {}
                local sname = slotOf(e.itemID)
                if sname and st.group ~= "slot" then parts[#parts + 1] = sname end
                if e.boss then
                    if st.group == "slot" then parts[#parts + 1] = FDJ.DungeonTitle(e.boss.dungeon) end
                    parts[#parts + 1] = FDJ.Paint("text", e.boss.n)
                elseif FDJ.Gear and FDJ.Gear.QuestFor then
                    local q, qid = FDJ.Gear.QuestFor(e.itemID)
                    if q then parts[#parts + 1] = L.WISHLIST_QUEST:format(FDJ.Quests.Title(qid)) end
                end
                if st.who == "all" then
                    local painted = {}
                    for _, w in ipairs(e.wanters) do
                        local dup
                        for _, p in ipairs(painted) do if p.k == w.key then dup = true end end
                        if not dup then painted[#painted + 1] = { k = w.key, t = FDJ.Paint(FDJ.Party.ClassColor(w.class), w.name) } end
                    end
                    local txt = {}
                    for _, p in ipairs(painted) do if p.k ~= FDJ.charKey or #painted > 1 then txt[#txt + 1] = p.t end end
                    if #txt > 0 then parts[#parts + 1] = table.concat(txt, ", ") end
                end
                r.sub:SetText(table.concat(parts, FDJ.Paint("dim", "   ·   ")))
                local odds = tonumber(e.odds)
                r.odds:SetText(odds and (FDJ.DropPercent(odds) .. "%") or "")
                r.rule:SetShown(i < #g.items)
                local height = math.max(42, math.ceil(r.name:GetStringHeight() + r.sub:GetStringHeight()) + 14)
                r:SetHeight(height)
                ry = ry + height
            end
            end
            c:SetHeight(ry - y)
            y = ry + 8
        end
        local none = #list == 0 and st.query == "" and st.who == "all" and st.set == "all"
        top:SetShown(not none)
        bar:SetShown(not none)
        if #list == 0 then
            empty:SetText(st.query ~= "" and "Nothing matches that search." or L.WISHLIST_EMPTY)
            empty:SetPoint("TOPLEFT", none and f or scroll, "TOPLEFT", 20, -50)
            empty:SetPoint("TOPRIGHT", none and f or scroll, "TOPRIGHT", -20, -50)
        end
        empty:SetShown(#list == 0)
        scroll:SetContentHeight(y)
    end
    FDJ:On("FDJ_WISHES", function() if f:IsVisible() then f:Refresh() end end)
    FDJ:On("BAG_UPDATE_DELAYED", function() if f:IsVisible() then FDJ.Debounce("wishall", 0.5, function() f:Refresh() end) end end)
    FDJ:On("GET_ITEM_INFO_RECEIVED", function(_, ok) if ok ~= false and f:IsVisible() then FDJ.Debounce("wishall", 0.2, function() f:Refresh() end) end end)
    f:HookScript("OnSizeChanged", function() if f:IsVisible() then FDJ.Debounce("wishall", 0.05, function() f:Refresh() end) end end)
    return f
end

function Journal.WishlistPage(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, -50)
    f:SetPoint("BOTTOMRIGHT", -18, 8)
    accountWishlist(f)
    f:SetScript("OnShow", function(self) self:Refresh() end)
    return f
end

local function buildHome()
    home = CreateFrame("Frame", nil, window)
    home:SetPoint("TOPLEFT", content, "TOPLEFT")
    home:SetPoint("BOTTOMRIGHT", content, "BOTTOMRIGHT")
    home:SetFrameLevel(content:GetFrameLevel() + 40)
    home:EnableMouse(true)
    Kit.Fill(home, C.content)
    home.title = Kit.Text(home, "huge", C.white)
    home.title:SetPoint("TOPLEFT", PAD + 2, -20)
    home.title:SetText("")
    home.title:Hide()
    -- Dungeons | Wishlist: two tabs in place of the page title, the theme line under the open one
    local function bigTab(text)
        local b = CreateFrame("Button", nil, home)
        b:SetHeight(34)
        b.label = Kit.Text(b, "large", C.muted)
        b.label:SetPoint("LEFT", 2, 2)
        b.label:SetText(text)
        b:SetWidth(math.floor((b.label:GetStringWidth() or 80) + 6))
        b.line = b:CreateTexture(nil, "OVERLAY")
        b.line:SetHeight(2)
        b.line:SetPoint("BOTTOMLEFT", 0, 0)
        b.line:SetPoint("BOTTOMRIGHT", 0, 0)
        Kit.Paint(b.line, C.accent, 1)
        b:SetScript("OnEnter", function(self) if not self.on then self.label:SetTone(C.text) end end)
        b:SetScript("OnLeave", function(self) if not self.on then self.label:SetTone(C.muted) end end)
        function b:SetOn(on)
            self.on = on
            self.label:SetTone(on and C.white or C.muted)
            self.line:SetShown(on)
        end
        return b
    end
    home.tabDungeons = bigTab(L.BROWSE_DUNGEONS or "Dungeons")
    home.tabDungeons:SetPoint("TOPLEFT", PAD, -12)
    local bar = home:CreateTexture(nil, "ARTWORK")
    bar:SetHeight(18)
    Addon.UIKit.PixelLine(bar, true)
    bar:SetPoint("LEFT", home.tabDungeons, "RIGHT", 12, 2)
    Kit.Paint(bar, C.border, 0.9)
    home.tabRaids = bigTab(L.BROWSE_RAIDS)
    home.tabRaids:SetPoint("LEFT", bar, "RIGHT", 12, -2)
    local bar2 = home:CreateTexture(nil, "ARTWORK")
    bar2:SetHeight(18)
    Addon.UIKit.PixelLine(bar2, true)
    bar2:SetPoint("LEFT", home.tabRaids, "RIGHT", 12, 2)
    Kit.Paint(bar2, C.border, 0.9)
    home.wishBar = bar2
    home.tabWish = bigTab(L.WISHLIST)
    home.tabWish:SetPoint("LEFT", bar2, "RIGHT", 12, -2)
    home.tabDungeons:SetOn(homeMode == "dungeons")
    home.tabRaids:SetOn(homeMode == "raids")
    home.tabWish:SetOn(false)
    home.toolbar = {}
    local where = Kit.Button(home, "Best for me", 104, 28, function()
        Journal.Select(FDJ.SuggestedDungeon(), "overview")
    end)
    where.tip = L.WHERE_AM_I_TIP
    where:SetPoint("TOPRIGHT", -PAD, -16)
    home.toolbar[#home.toolbar + 1] = where
    local seg = Kit.Segmented(home, { { "all", L.FILTER_ALL }, { "level", L.FILTER_LEVEL }, { "quests", L.FILTER_QUESTS } }, function(key)
        filter = key
        Journal.RefreshList()
    end)
    seg:SetSize(230, 28)
    seg:SetPoint("RIGHT", where, "LEFT", -8, 0)
    home.seg = seg
    home.toolbar[#home.toolbar + 1] = seg
    local box = Kit.Input(home, 220, 28, L.SEARCH_HINT, function(_, text)
        search = text or ""
        Journal.RefreshList()
    end, nil, "fc:icon-search")
    box:SetPoint("RIGHT", seg, "LEFT", -8, 0)
    home.toolbar[#home.toolbar + 1] = box
    function home:FitToolbar()
        local cell = 0
        for _, b in ipairs(seg.buttons) do cell = math.max(cell, Addon.UIKit.FullWidth(b.t)) end
        seg:SetWidth(math.max(230, math.ceil(cell + 18) * #seg.buttons))
        where:SetWidth(math.max(104, math.ceil(Addon.UIKit.FullWidth(where.label or where.text)) + 24))
        local tabs = PAD
        for _, t in ipairs({ self.tabDungeons, self.tabRaids, self.tabWish }) do
            if t:IsShown() then tabs = tabs + t:GetWidth() + 25 end
        end
        local room = self:GetWidth() - tabs - PAD - where:GetWidth() - seg:GetWidth() - 24
        local hint = Addon.Tr(L.SEARCH_HINT)
        local wide = math.max(220, math.ceil(Addon.UIKit.TextWidth(hint, 13, box.hint)) + 46)
        box:SetWidth(math.max(90, math.min(wide, room)))
        box.hint:SetText(Addon.UIKit.PickFit(box:GetWidth() - 40, 13, hint, Addon.Tr("Search")))
    end
    local wishBtn = Kit.Button(home, L.WISHLIST, 110, 28, function()
        if not home.wish then
            local w = CreateFrame("Frame", nil, home)
            w:SetAllPoints()
            w:SetFrameLevel(home:GetFrameLevel() + 20)
            w:EnableMouse(true)
            Kit.Fill(w, C.content)
            w:ClearAllPoints()
            w:SetPoint("TOPLEFT", 0, -54)
            w:SetPoint("BOTTOMRIGHT")
            local list = CreateFrame("Frame", nil, w)
            list:SetPoint("TOPLEFT", PAD, -6)
            list:SetPoint("BOTTOMRIGHT", -PAD, 14)
            accountWishlist(list)
            w.list = list
            home.wish = w
        end
        home.wish:Show()
        home.wish.list:Refresh()
        home.tabDungeons:SetOn(false)
        home.tabRaids:SetOn(false)
        home.tabWish:SetOn(true)
        for _, t in ipairs(home.toolbar) do t:Hide() end
    end, nil, "gui-star")
    local function showList(mode)
        homeMode = mode
        if home.wish then home.wish:Hide() end
        home.tabDungeons:SetOn(mode == "dungeons")
        home.tabRaids:SetOn(mode == "raids")
        home.tabWish:SetOn(false)
        for _, t in ipairs(home.toolbar) do t:SetShown(mode == "dungeons") end
        home.scroll:To(0)
        Journal.RefreshHome()
    end
    home.showList = showList
    home.tabDungeons:SetScript("OnClick", function() showList("dungeons") end)
    home.tabRaids:SetScript("OnClick", function() showList("raids") end)
    home.tabWish:SetScript("OnClick", function() wishBtn:GetScript("OnClick")(wishBtn) end)
    wishBtn:SetPoint("RIGHT", box, "LEFT", -8, 0)
    wishBtn:Hide()
    if wishBtn.glyph then wishBtn.glyph:SetVertexColor(RGB(C.amber)) end
    home.scroll = Kit.Scroller(home)
    FDJ:On("UPDATE_INSTANCE_INFO", function()
        if not (window and window:IsVisible()) then return end
        readLockouts()
        if home:IsShown() and homeMode == "raids" then Journal.RefreshHome() elseif current and current.raid then paintBanner() end
    end)
    home.scroll:SetPoint("TOPLEFT", PAD, -62)
    home.scroll:SetPoint("BOTTOMRIGHT", -PAD + 8, 14)
    home.empty = Kit.Text(home, "normal", C.muted, "CENTER")
    home.empty:SetPoint("TOP", home.scroll, "TOP", 0, -50)
    home.empty:SetText(L.NO_MATCH or "No dungeons match.")
    home.cards = Kit.Pool(makeCard)
    home:SetScript("OnSizeChanged", function() if home:IsShown() then FDJ.Debounce("djhome", 0.05, Journal.RefreshHome) end end)
    home:Hide()
    hooksecurefunc(home, "Show", function() content:Hide() end)
    hooksecurefunc(home, "Hide", function() content:Show() end)
end

function Journal.RefreshHome()
    if not (home and home:IsShown()) then return end
    home.cards:Reset()
    if home.seg and home.seg.Select then home.seg:Select(filter, true) end
    if homeMode == "dungeons" then home:FitToolbar() end
    local width = math.max(300, home.scroll:GetWidth() - 10)
    home.scroll.content:SetWidth(width)
    local raids = homeMode == "raids"
    if raids then askLockouts() end
    local cols = raids and #FDJ.Raids or 4
    local cw = math.floor((width - CARD_GAP * (cols - 1)) / cols)
    local ch = math.floor(cw * (raids and 0.72 or 95 / 175))
    local here = FDJ.CurrentMapInstance()
    local level = FDJ.Level()
    local i = 0
    for _, d in ipairs(raids and FDJ.Raids or byLevel()) do
        if raids or matches(d) then
            local b = home.cards:Get()
            b.dungeon = d
            local col, row = i % cols, math.floor(i / cols)
            b:SetSize(cw, ch)
            local px = raids and 21 or cw < 200 and 13 or cw < 250 and 15 or 17
            local title = d.family and d.name or FDJ.DungeonTitle(d)
            while px > 13 and Addon.UIKit.TextWidth(title, px, b.name) > cw - 22 do px = px - 1 end
            if b.namePx ~= px then b.namePx = px Addon.UIKit.Type(b.name, px, Addon.UIKit.Style.artShadow, nil, "OUTLINE") end
            b:SetPoint("TOPLEFT", home.scroll.content, "TOPLEFT", col * (cw + CARD_GAP), -row * (ch + CARD_GAP))
            cardArt(b, d, false)
            local far = not raids and (level < d.range[1] - 6 or level > d.range[2] + 8)
            b.art:SetDesaturated(far)
            b.art:SetAlpha(far and 0.55 or 1)
            b.family:SetText(d.family and d.family:upper() or "")
            b.name:SetText(title)
            b.range:SetText(raids and (bossCount(#d.bosses) .. FDJ.Paint("dim", "   ·   ") .. L.PLAYERS_N:format(d.size)) or FDJ.Paint(FDJ.ListRangeColor(d, C.muted), d.range[1] .. "-" .. d.range[2]))
            local qs = Quests.Summary(d)
            local n = qs.open + qs.active + qs.ready
            b.pill:SetShown(n > 0)
            local list = FDJ.AccessList(d) or {}
            local prevIcon
            for k = 1, 2 do
                local e = list[k]
                local f = e and b.access[k] or rawget(b.access, k)
                if f then f.entry = e end
                if e then
                    local has = FDJ.AccessHas(e)
                    f.icon:SetTexture(C_Item.GetItemIconByID(e.item) or 134400)
                    f.icon:SetDesaturated(not has)
                    f.icon:SetAlpha(1)
                    if has then f.icon:SetVertexColor(1, 1, 1) else f.icon:SetVertexColor(0.9, 0.9, 0.9) end
                    for _, t in ipairs(f.edge or {}) do t:SetColorTexture(RGB(has and C.amber or C.muted, has and 1 or 0.7)) end
                    f:ClearAllPoints()
                    if prevIcon then f:SetPoint("RIGHT", prevIcon, "LEFT", -3, 0) else f:SetPoint("TOPRIGHT", -6, -6) end
                    prevIcon = f
                    f:Show()
                elseif f then
                    f:Hide()
                end
            end
            b.pill.text:SetText(tostring(n))
            b.pill:SetWidth(b.pill.text:GetStringWidth() + 30)
            b.kills:ClearAllPoints()
            if n > 0 then b.kills:SetPoint("RIGHT", b.pill, "LEFT", -6, 0) else b.kills:SetPoint("BOTTOMRIGHT", -9, 8) end
            local kills = raids and 0 or Runs.Count(d)
            b.kills:SetText(kills > 0 and (kills .. "/" .. #d.bosses) or "")
            local lock, resets = nil, nil
            if raids then lock, resets = lockedFor(d) end
            if lock and not b.lock then
                b.lock = Kit.Text(b, 13, C.white)
                b.lock:SetPoint("TOPLEFT", 11, -11)
                b.resets = Kit.Text(b, 12, C.text)
                b.resets:SetPoint("TOPLEFT", b.lock, "BOTTOMLEFT", 0, -5)
                b.done = b:CreateTexture(nil, "OVERLAY")
                b.done:SetPoint("BOTTOMLEFT", 1, 1)
                b.done:SetHeight(3)
            end
            if b.lock then
                b.lock:SetShown(lock ~= nil)
                b.resets:SetShown(lock ~= nil)
                b.done:SetShown(lock ~= nil and lock.done > 0)
            end
            b.topShade:SetHeight(lock and 64 or 28)
            if lock then
                local all = lock.done >= lock.total
                b.lock:SetText(L.KILLED_N:format(lock.done, lock.total))
                b.lock:SetTone(all and C.good or C.accent)
                b.resets:SetText(resets)
                b.done:SetWidth(math.max(3, (cw - 2) * math.min(1, lock.done / lock.total)))
                b.done:SetColorTexture(RGB(all and C.good or C.accent))
            end
            local side = FDJ.DungeonSide(d)
            b.side:SetSide(side, FDJ.IsEnemyDungeon(d))
            b.here:ClearAllPoints()
            if raids then b.here:SetPoint("TOPRIGHT", -11, -11) else b.here:SetPoint("TOPLEFT", side and 40 or 9, side and -16 or -8) end
            b.isHere = d == here
            b.here:SetText(b.isHere and (L.YOU_ARE_HERE or "YOU ARE HERE") or "")
            Kit.EdgeColor(b, b.isHere and C.accent or C.borderDim)
            i = i + 1
        end
    end
    home.empty:SetShown(i == 0 and not raids)
    home.scroll:SetContentHeight(math.ceil(i / cols) * (ch + CARD_GAP))
end

-- A suggestion is a starting point. Keep the player's choice until their next level.
local function remember(key)
    if FDJ.char and FDJ:Option("autoDungeon") then
        FDJ.char.journalChoice, FDJ.char.journalLevel = key, FDJ.Level()
    end
end

local function arrive()
    local here = FDJ.CurrentMapInstance()
    if here then
        Journal.Select(here, nil, true)
        return
    end
    local last = FDJ.ByKey[FDJ.db.window.dungeon or ""]
    if FDJ:Option("autoDungeon") then
        local level, char = FDJ.Level(), FDJ.char
        local key = char and char.journalLevel == level and char.journalChoice
        local pick = key and (FDJ.ByKey[key] or (FDJ.RaidByKey and FDJ.RaidByKey[key]))
        if not pick and key ~= "home" and level < 60 then pick = FDJ.BestDungeon() end
        if pick then
            Journal.Select(pick, nil, true)
        else
            if not current then Journal.Select(last or FDJ.SuggestedDungeon(), nil, true) end
            Journal.Home(true)
        end
        return
    end
    if last and FDJ.db.window.atHome == false then
        Journal.Select(last)
    else
        if not current then Journal.Select(last or FDJ.SuggestedDungeon()) end
        Journal.Home()
    end
end

function Journal.Home(automatic)
    if not window then return end
    if not automatic then remember("home") end
    FDJ.db.window.atHome = true
    if current and home.showList and (current.raid and "raids" or "dungeons") ~= homeMode and not (home.wish and home.wish:IsShown()) then
        homeMode = current.raid and "raids" or "dungeons"
        home.tabDungeons:SetOn(homeMode == "dungeons")
        home.tabRaids:SetOn(homeMode == "raids")
        for _, t in ipairs(home.toolbar) do t:SetShown(homeMode == "dungeons") end
    end
    home:Show()
    Journal.RefreshHome()
    Journal.RefreshList()
end

local function build()
    FDJ.SyncTheme()
    frameWindow()

    content = CreateFrame("Frame", nil, window)
    content:SetPoint("TOPLEFT", 1, -top)
    content:SetPoint("BOTTOMRIGHT", -1, 1)
    Kit.Fill(content, C.content)

    buildSidebar()
    buildBanner()
    buildOverview()
    buildMap()
    buildQuests()
    buildParty()
    buildRoutes()
    buildWishlist()
    buildAccess()

    local defs = {
        { "overview", L.TAB_OVERVIEW, "fc:icon-layout" },
        { "map", L.TAB_MAP, "fc:icon-map" },
        { "quests", L.TAB_QUESTS, "fc:icon-scroll" },
        { "party", L.TAB_PARTY, "ui-party" },
        { "routes", L.TAB_ROUTES, "ui-route" },
        { "wishlist", L.WISHLIST, "ui-stamp" },
        { "access", L.TAB_ACCESS, "fc:icon-key" },
    }
    -- clear times come from the speedrun timer, so the board is only there with it
    if FDJ.Clears.Ready() then
        buildClears()
        table.insert(defs, 6, { "clears", L.TAB_CLEARS, "da-i-crown" })
    end
    for i, def in ipairs(defs) do tabOrder[i] = def[1] end
    tabs = Kit.Tabs(content, defs, function(key)
        for k, page in pairs(pages) do page:SetShown(k == key) end
        FDJ.db.window.tab = key
        if current and pages[key] then pages[key]:Refresh() end
    end, true)
    tabs.first:SetPoint("TOPLEFT", content, "TOPLEFT", PAD - (Addon.Native and 8 or 11), Addon.Native and -(bannerH + 2) or -(bannerH - 4))
    tabRule = content:CreateTexture(nil, "BORDER")
    tabRule:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(bannerH + 28))
    tabRule:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD, -(bannerH + 28))
    Addon.UIKit.PixelLine(tabRule)
    Kit.Paint(tabRule, C.borderDim)
    if Addon.Native and Addon.Skin then Addon.Skin.Rule(tabRule) end

    buildHome()
    sidebar:Hide()

    window:SetScript("OnShow", function()
        Journal.RefreshList()
        if Journal.opening then return end
        arrive()
    end)

    local function refreshAll()
        if not window:IsVisible() then return end
        FDJ.Stagger("journal", function()
            if not window:IsVisible() then return end
            Journal.RefreshList()
            paintBanner()
        end)
    end
    FDJ:On("FDJ_QUESTS", refreshAll)
end

function Journal.Embed(frame)
    if host then return end
    host = frame
    frame:HookScript("OnShow", function()
        local fresh = not window
        if fresh then build() end
        if shell then shell:Hide() end
        attach(frame)
        arrive()
    end)
end

local function reveal()
    if not window then build() end
    if host and window:GetParent() == host and window:IsVisible() then return end
    makeShell()
    attach(shell.body)
    local over = FojjiCoreOptionsFrame and FojjiCoreOptionsFrame:IsShown() and FojjiCoreOptionsFrame
    if over then
        shell:SetFrameStrata(over:GetFrameStrata())
        shell:SetFrameLevel(over:GetFrameLevel() + 40)
    elseif shell:GetFrameStrata() ~= "MEDIUM" then
        shell:SetFrameStrata("MEDIUM")
    end
    shell:Show()
    shell:Raise()
end

function Journal.Select(d, tab, automatic)
    if not window then build() end
    if not d then return end
    if not automatic then remember(d.key) end
    if shell and shell.wish and shell.wish:IsShown() then Journal.ShellWishlist(false) end
    current = d
    banner.world.Refresh()
    FDJ.Prefetch(d)
    if d.raid then
        askLockouts()
        FDJ.db.window.atHome = true
    else
        FDJ.db.window.dungeon = d.key
        FDJ.db.window.atHome = false
    end
    if home and home:IsShown() then
        for _, page in pairs(pages) do page:Hide() end
        home:Hide()
    end
    paintBanner()
    Journal.RefreshList()
    tab = tab or tabs.current or FDJ.db.window.tab
    if tab == "loot" or not pages[tab] then tab = "overview" end
    if d.raid and not raidTab(d, tab) then tab = "overview" end
    if tab == "access" and not FDJ.AccessList(d) then tab = "overview" end
    tabs:Select(tab)
end

function Journal.Open(d, tab, boss)
    if boss and boss.under then boss = boss.under end
    Journal.opening = true
    reveal()
    Journal.opening = nil
    if not d and not tab then
        arrive()
        return
    end
    if tab == "loot" then tab = "overview" end
    Journal.Select(d or current or FDJ.ByKey[FDJ.db.window.dungeon or ""] or FDJ.SuggestedDungeon(), tab)
    if boss then
        if tabs.current == "overview" then
            pages.overview.book:Pick(boss)
        elseif tab == "map" then
            pages.map.chart:FocusBoss(boss)
        end
    end
end

function Journal.OpenQuest(d, qid)
    Journal.Open(d, "quests")
    local list = pages.quests.list
    list.open[qid] = true
    list:Refresh()
    for _, row in ipairs(list.rows.used) do
        if row.qid == qid then
            local _, _, _, _, y = row:GetPoint(1)
            if y then list.scroll:To(-y) end
            break
        end
    end
end

function Journal.Toggle()
    if shell and shell:IsShown() then
        shell:Hide()
    else
        Journal.Open()
    end
end

function Journal.HideWindow()
    if shell and shell:IsShown() then shell:Hide() end
end

function Journal.IsShown()
    return window ~= nil and window:IsVisible()
end

function Journal.Current()
    return current
end

FDJ:On("FDJ_ENTERED", function(d)
    if window and window:IsVisible() then Journal.Select(d, nil, true) end
end)
