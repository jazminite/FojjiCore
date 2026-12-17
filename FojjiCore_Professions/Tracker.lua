local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local PG = Addon.ProfGuide
if not PG then return end

-- A small window of the items you track on a shopping list: how many you have of how many you
-- need, to keep open while you farm or buy.
local T = {}
Addon.ProfTracker = T
local K
local win
local ROW_H, PAD, MAX_ROWS = 28, 16, 14

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profTracker = FojjiCoreDB.profTracker or {}
    return FojjiCoreDB.profTracker
end

-- tracked items, the ones still short first
function T.List()
    local out = {}
    for id, t in pairs(FojjiCoreDB and FojjiCoreDB.profTrack or {}) do
        if type(id) == "number" and type(t) == "table" then
            local need = tonumber(t.n) or 0
            local have = PG.Have(id) or 0
            out[#out + 1] = { id = id, need = need, have = have, done = have >= need, name = PG.ItemName(id), slug = t.slug }
        end
    end
    table.sort(out, function(a, b)
        if a.done ~= b.done then return b.done end
        if a.name ~= b.name then return a.name < b.name end
        return a.id < b.id
    end)
    return out
end

-- puts a name in the auction house's search and runs it; false when the auction house isn't open
local function searchAuctions(name)
    local old = _G.AuctionFrame
    if old and old:IsShown() and _G.BrowseName and _G.AuctionFrameBrowse_Search then
        local browse = _G.AuctionFrameBrowse
        if browse and not browse:IsShown() and _G.AuctionFrameTab1 then pcall(_G.AuctionFrameTab1.Click, _G.AuctionFrameTab1) end
        _G.BrowseName:SetText(name)
        pcall(_G.AuctionFrameBrowse_Search)
        return true
    end
    local new = _G.AuctionHouseFrame
    local bar = new and new:IsShown() and new.SearchBar
    if bar and bar.SearchBox then
        bar.SearchBox:SetText(name)
        if bar.StartSearch then pcall(bar.StartSearch, bar) end
        return true
    end
    return false
end

local function countText(e)
    if e.done then return "|cff66dd77" .. e.have .. " / " .. e.need .. "|r" end
    return "|cffffffff" .. e.have .. "|r|cffa3a8b1 / |r|cffffd27a" .. e.need .. "|r"
end

local function build()
    K = Addon.UIKit
    local f = CreateFrame("Frame", "FojjiCoreProfTracker", UIParent)
    f:SetSize(240, 80)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    Addon.FreeWindow(f)
    K.Surface(f, "frame", 0.94, "border", 1)
    local pos = db()
    if pos.x and pos.y then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y) else f:SetPoint("RIGHT", UIParent, "RIGHT", -260, 80) end
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        pos.x, pos.y = self:GetLeft(), self:GetTop()
    end)
    f.title = K.T(f, 13, "accent")
    f.title:SetPoint("TOPLEFT", PAD, -9)
    f.title:SetText("Tracked items")
    f.count = K.T(f, 11, "dim", "RIGHT")
    local close = K.Button(f, "", 20, 20, nil, "close-cross")
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() T.Show(false) end)
    f.count:SetPoint("RIGHT", close, "LEFT", -8, 0)
    local rule = K.solid(f:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    Addon.UIKit.PixelLine(rule)
    rule:SetPoint("TOPLEFT", 1, -32)
    rule:SetPoint("TOPRIGHT", -1, -32)
    f.empty = K.T(f, 12, "dim")
    f.empty:SetPoint("TOPLEFT", PAD, -42)
    f.empty:SetText("Nothing tracked.")
    f.more = K.T(f, 11, "dim")
    f.rows = {}
    local function row(i)
        local r = f.rows[i]
        if r then return r end
        r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW_H)
        r:SetPoint("TOPLEFT", 1, -34 - (i - 1) * ROW_H)
        r:SetPoint("RIGHT", -1, 0)
        r.hl = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0.045)
        r.hl:SetAllPoints()
        r.hl:Hide()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", PAD - 1, 1)
        Addon.UIKit.Crop(r.icon)
        r.count = K.T(r, 12, "text", "RIGHT")
        r.count:SetPoint("RIGHT", -PAD + 1, 1)
        r.name = K.T(r, 13, "text")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.track = K.solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
        r.track:SetHeight(2)
        r.track:SetPoint("BOTTOMLEFT", PAD - 1, 1)
        r.track:SetPoint("BOTTOMRIGHT", -PAD + 1, 1)
        r.fill = K.solid(r:CreateTexture(nil, "ARTWORK", nil, 1), "accent", 1)
        r.fill:SetHeight(2)
        r.fill:SetPoint("BOTTOMLEFT", r.track, "BOTTOMLEFT", 0, 0)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r:SetScript("OnEnter", function(self)
            self.hl:Show()
            if self.id and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                GameTooltip:SetItemByID(self.id)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function(self)
            self.hl:Hide()
            if GameTooltip then GameTooltip:Hide() end
        end)
        r:SetScript("OnClick", function(self, button)
            if not self.id then return end
            if button == "RightButton" then
                local id = self.id
                K.openMenu(self, { { text = "Stop tracking", onClick = function() PG.SetTracked(id, nil) end } }, 200)
                return
            end
            if Addon.IsLinkClick and Addon.IsLinkClick(button) then return end
            searchAuctions(self.itemName)
        end)
        if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.id end) end
        f.rows[i] = r
        return r
    end
    function f:Paint()
        local list = T.List()
        local shown = math.min(#list, MAX_ROWS)
        local done, nameW, countW = 0, 0, 0
        for _, e in ipairs(list) do if e.done then done = done + 1 end end
        for i = 1, shown do
            nameW = math.max(nameW, K.TextWidth(list[i].name, 13))
            countW = math.max(countW, K.TextWidth(countText(list[i]), 12))
        end
        local head = PAD + K.TextWidth("Tracked items", 13) + 16 + K.TextWidth(#list .. " / " .. #list, 11) + 8 + 20 + 6
        local w = math.max(220, head, PAD + 18 + 8 + nameW + 14 + countW + PAD)
        for i = 1, shown do
            local e = list[i]
            local r = row(i)
            r.id, r.itemName = e.id, e.name
            r.icon:SetTexture(PG.ItemIcon(e.id, e.slug))
            r.name:SetText((e.done and "|cffa3a8b1" or "|cffffffff") .. e.name .. "|r")
            r.count:SetText(countText(e))
            local frac = e.need > 0 and math.max(0, math.min(1, e.have / e.need)) or 1
            r.fill:SetWidth(math.max(1, (w - 2 * PAD) * frac))
            r.fill:SetShown(frac > 0)
            local rr, gg, bb = K.C("accent")
            if e.done then rr, gg, bb = 0.4, 0.87, 0.47 end
            r.fill:SetVertexColor(rr, gg, bb, 1)
            r:Show()
        end
        for i = shown + 1, #self.rows do self.rows[i]:Hide() end
        self.empty:SetShown(#list == 0)
        self.count:SetText(#list > 0 and (done .. " / " .. #list) or "")
        local h = 34 + math.max(1, shown) * ROW_H + 6
        self.more:SetShown(#list > shown)
        if #list > shown then
            self.more:ClearAllPoints()
            self.more:SetPoint("TOPLEFT", PAD, -34 - shown * ROW_H - 4)
            self.more:SetText("and " .. (#list - shown) .. " more")
            h = h + 18
        end
        self:SetSize(w, h)
    end
    f:SetScript("OnShow", function(self) self:Paint() end)
    f:Hide()
    return f
end

function T.Shown() return win ~= nil and win:IsShown() end
function T.Show(on)
    if on and not win then
        if not Addon.UIKit then return end
        win = build()
    end
    db().shown = on and true or nil
    if win then win:SetShown(on and true or false) end
end
function T.Toggle() T.Show(not T.Shown()) end

local due
function T.Refresh()
    if not T.Shown() or due then return end
    due = true
    C_Timer.After(0.15, function()
        due = nil
        if T.Shown() then win:Paint() end
    end)
end

-- the window follows whatever is tracked or untracked anywhere
local setTracked, refreshTracked = PG.SetTracked, PG.RefreshTracked
function PG.SetTracked(...)
    setTracked(...)
    T.Refresh()
    if Addon.ProfAdvice and Addon.ProfAdvice.Changed then Addon.ProfAdvice.Changed() end
end
function PG.RefreshTracked(id, need, ...)
    local t = FojjiCoreDB and FojjiCoreDB.profTrack and FojjiCoreDB.profTrack[id]
    local was = t and t.n
    refreshTracked(id, need, ...)
    if was ~= need then T.Refresh() end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        if db().shown then C_Timer.After(1, function() T.Show(true) end) end
        return
    end
    T.Refresh()
end)
if PG.OnItemInfo then PG.OnItemInfo(function() T.Refresh() end) end
