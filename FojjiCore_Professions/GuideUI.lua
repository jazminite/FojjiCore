local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local PG = Addon.ProfGuide
if not PG then return end

local AH = Addon.Auctions
local D = Addon.ProfessionData or {}
local K = Addon.UIKit
local function money(c) return AH and AH.Money(c) or tostring(c) end
local DIM = "|cffa3a8b1"
local function accentCode()
    local r, g, b = Addon.UIKit.C("accent")
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

-- bags plus this character's bank (remembered from the last visit)
local function haveCount(id)
    local PGx = Addon.ProfGuide
    if PGx and PGx.Have then return PGx.Have(id) end
    local get = (C_Item and C_Item.GetItemCount) or GetItemCount
    if not (get and id) then return 0 end
    local ok, n = pcall(get, id, true)
    return ok and tonumber(n) or 0
end
local function haveNeed(id, need, have)
    have = have or haveCount(id)
    if have >= need then return "|cff66dd77" .. need .. " / " .. need .. "|r" end
    return (have > 0 and "|cffffffff" .. have .. "|r" or (DIM .. "0|r")) .. DIM .. " / |r|cffffd27a" .. need .. "|r"
end

local function haveParts(id, need)
    local have = haveCount(id)
    if have >= need then return "|cff66dd77" .. need .. " /|r", "|cff66dd77" .. need .. "|r" end
    return (have > 0 and "|cffffffff" .. have .. "|r" or (DIM .. "0|r")) .. DIM .. " /|r", "|cffffd27a" .. need .. "|r"
end

local pinnable = setmetatable({}, { __mode = "k" })
local function spotButtons(parent, size, getT)
    local DK = Addon.DJ and Addon.DJ.Kit
    local function spot()
        local t = getT()
        if t and t.map and t.x then
            local at = pinnable[t]
            if not at or at.map ~= t.map or at.fromX ~= t.x or at.fromY ~= t.y then
                local m, x, y = PG.Pinnable(t.map, t.x / 100, t.y / 100)
                if not m then return t.map, t.x / 100, t.y / 100, t.pin or t.name end
                at = { map = t.map, fromX = t.x, fromY = t.y, m = m, x = x, y = y }
                pinnable[t] = at
            end
            return at.m, at.x, at.y, t.pin or t.name
        end
    end
    if DK and DK.MapPinButton then
        return DK.MapPinButton(parent, size, spot), DK.WaypointButton(parent, size, spot)
    end
    local b = K.Button(parent, "", size, size, nil, "icon-pin")
    b:SetScript("OnClick", function() local t = getT() if t then PG.Pin(t) end end)
    K.Tip(b, "Set the map pin here")
    return b, nil
end

PG.SpotButtons = spotButtons

local function Lines(parent, kit)
    -- whether rows carry a waypoint button beside the map pin (the Dungeon Journal's kit gives both)
    local DKx = Addon.DJ and Addon.DJ.Kit
    local WAY_BUTTONS = DKx ~= nil and DKx.MapPinButton ~= nil and DKx.WaypointButton ~= nil
    local scroll = kit and kit.Scroll and kit.Scroll(parent) or CreateFrame("ScrollFrame", nil, parent)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(400, 10)
    scroll:SetScrollChild(body)
    scroll:EnableMouseWheel(true)
    if not (kit and kit.Scroll) then
        scroll:SetScript("OnMouseWheel", function(self, d)
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 40)))
        end)
    end
    local L = { scroll = scroll, body = body, pool = {}, n = 0, y = 0 }
    -- only the rows in view (and a screen either side) are shown: a list of hundreds of recipes
    -- made the page slow to open, since every row had to be drawn even when scrolled away
    local MARGIN = 300
    function L:Cull()
        local top = scroll:GetVerticalScroll() or 0
        local h = scroll:GetHeight() or 600
        if h < 50 then h = 600 end
        for i = 1, self.n do
            local r = self.pool[i]
            local y0 = r.fcTop or 0
            local y1 = y0 + (r:GetHeight() or 28)
            r:SetShown(y1 >= top - MARGIN and y0 <= top + h + MARGIN)
        end
    end
    scroll:HookScript("OnSizeChanged", function(_, w) body:SetWidth(w) L:Cull() end)
    scroll:HookScript("OnVerticalScroll", function() L:Cull() end)
    local function row()
        L.n = L.n + 1
        local r = L.pool[L.n]
        if not r then
            r = CreateFrame("Button", nil, body)
            -- rows sit flush as one muted panel, a fine line between them
            r.band = K.solid(r:CreateTexture(nil, "BACKGROUND", nil, -1), "panel", 0.97)
            r.band:SetAllPoints()
            r.div = K.solid(r:CreateTexture(nil, "BORDER"), "borderDim", 0.7)
            r.div:SetPoint("TOPLEFT", 0, 0)
            r.div:SetPoint("TOPRIGHT", 0, 0)
            K.PixelLine(r.div)
            r.div:Hide()
            r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "white", 0)
            r.bg:SetAllPoints()
            -- the picked row: a thin orange edge on the left, joining it to the details beside it
            r.edge = K.solid(r:CreateTexture(nil, "ARTWORK", nil, 2), "accent", 1)
            r.edge:SetPoint("TOPLEFT") r.edge:SetPoint("BOTTOMLEFT")
            r.edge:SetWidth(2)
            r.edge:Hide()
            r.lead = K.T(r, 11, "text", "LEFT", true)
            r.mid = K.T(r, 12, "dim", "RIGHT", true)
            r.icon = r:CreateTexture(nil, "ARTWORK")
            r.icon:SetSize(18, 18)
            r.icon:SetPoint("LEFT", 4, 0)
            Addon.UIKit.Crop(r.icon)
            r.left = K.T(r, 12, "text", "LEFT", true)
            r.sub = K.T(r, 11, "dim", "LEFT", true)
            r.right = K.T(r, 12, "text", "RIGHT", true)
            r.right:SetPoint("RIGHT", -6, 0)
            -- the button and the map buttons are only made for a row that comes to need them: most
            -- rows of a long list never do, and each costs far more than the rest of the row
            function r.needBtn()
                if r.btn then return end
                r.btn = K.Button(r, "", 70, 20)
                r.btn:SetPoint("RIGHT", -4, 0)
            end
            function r.needPins()
                if r.pinB then return end
                r.pinB, r.wayB = spotButtons(r, 22, function() return r.spotT end)
                r.pinB:SetPoint("RIGHT", -4, 0)
                if r.wayB then r.wayB:SetPoint("RIGHT", r.pinB, "LEFT", -2, 0) end
            end
            r:SetScript("OnEnter", function(self)
                if self.hl then self.bg:SetVertexColor(1, 1, 1, math.max(self.base or 0, 0.045)) end
                if self.starB and self.starB:IsShown() and not self.starB.on and not self.starB.blank then self.starB.t:SetAlpha(0.45) end
                if self.item and GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetItemByID(self.item)
                    if self.itemNote then GameTooltip:AddLine(Addon.TrText(self.itemNote), 0.6, 0.62, 0.66, true) end
                    GameTooltip:Show()
                elseif self.spell and GameTooltip and GameTooltip.SetSpellByID then
                    -- a recipe that makes no item (an enchant): what the spell does
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetSpellByID(self.spell)
                    GameTooltip:Show()
                elseif self.tip and GameTooltip then
                    -- a plain text tip only when the row can't show it all
                    local function cut(fs) return fs and fs:IsShown() and fs.IsTruncated and fs:IsTruncated() end
                    local canTell = self.left and self.left.IsTruncated ~= nil
                    if not canTell or cut(self.left) or cut(self.right) or cut(self.mid) or self.tipAlways then
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:AddLine(Addon.TrText(self.tip), 1, 1, 1, true)
                        GameTooltip:Show()
                    end
                end
            end)
            r:SetScript("OnLeave", function(self)
                self.bg:SetVertexColor(1, 1, 1, self.base or 0)
                if self.starB and not self.starB.on and not self.starB:IsMouseOver() then self.starB.t:SetAlpha(0) end
                if GameTooltip then GameTooltip:Hide() end
            end)
            r:SetScript("OnClick", function(self, button)
                -- a shift-click on an item row links it in chat instead
                if self.item and Addon.IsLinkClick and Addon.IsLinkClick(button) then return end
                if self.onClick then self.onClick(button) end
            end)
            r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.item end) end
            L.pool[L.n] = r
        end
        r:ClearAllPoints()
        r.fcTop = L.y
        r:SetPoint("TOPLEFT", 0, -L.y)
        r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
        r.item, r.tip, r.onClick, r.hl, r.base, r.itemNote, r.spell = nil, nil, nil, nil, 0, nil, nil
        r.bg:SetVertexColor(1, 1, 1, 0)
        if r.edge then r.edge:Hide() end
        if r.tint then r.tint:Hide() end
        if r.rule then r.rule:Hide() end
        r.div:Hide()
        if r.chev then r.chev:Hide() end
        if r.prog then r.prog:Hide() r.progFill:Hide() end
        if r.bandT then
            for _, t in ipairs(r.bandT) do t.bar:Hide() t.text:Hide() end
            r.bandMark:Hide()
        end
        if r.btn then
            r.btn:Hide()
            r.btn:ClearAllPoints()
            r.btn:SetPoint("RIGHT", -4, 0)
            r.btn:SetHeight(20)
        end
        if r.pinB then r.pinB:Hide() end
        if r.starB then r.starB:Hide() end
        if r.wayB then r.wayB:Hide() end
        r.spotT = nil
        if r.chip then r.chip:Hide() end
        r.band:Hide()
        r.lead:SetText("")
        r.sub:SetText("")
        r.sub:Hide()
        r.sub:SetWordWrap(false)
        r.left:SetWordWrap(false)
        r.mid:SetText("")
        if r.detailWidth then
            r.left:SetWidth(0)
            r.sub:SetWidth(0)
            r.detailWidth = nil
        end
        r.left:SetTextColor(K.C("text"))
        r.right:ClearAllPoints()
        r.right:SetPoint("RIGHT", -16, 0)
        r:Show()
        return r
    end
    function L:Clear()
        self.n, self.y, self.joined = 0, 0, nil
    end
    function L:Head(text, gap, right, chev)
        self.y = self.y + (gap or (self.y > 0 and 14 or 0))
        self.joined = nil
        local r = row()
        -- a section heading: normal case in the accent, what it holds on the right, a fine line under it
        K.setFont(r.left, 12)
        if not r.rule then
            r.rule = K.solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            r.rule:SetPoint("BOTTOMLEFT", 0, 0)
            r.rule:SetPoint("BOTTOMRIGHT", 0, 0)
            K.PixelLine(r.rule)
        end
        r.rule:Show()
        r:SetHeight(28)
        r.left:SetWordWrap(false)
        r.left.fcElide = nil
        r.icon:Hide()
        r.left:ClearAllPoints()
        r.left:SetPoint("BOTTOMLEFT", 16, 8)
        K.setFont(r.right, 10)
        r.right:ClearAllPoints()
        if chev then
            if not r.chev then
                r.chev = r:CreateTexture(nil, "ARTWORK")
                r.chev:SetSize(12, 12)
                r.chev:SetPoint("BOTTOMRIGHT", -16, 8)
            end
            r.chev:SetTexture(K.TEX .. (chev == "open" and "icon-chevron-up" or "icon-chevron-down"))
            r.chev:SetVertexColor(K.C("accent"))
            r.chev:Show()
            r.right:SetPoint("BOTTOMRIGHT", r.chev, "BOTTOMLEFT", -6, -1)
        else
            r.right:SetPoint("BOTTOMRIGHT", -16, 8)
        end
        r.right:SetWidth(0)
        r.right:SetText(right or "")
        if right and right ~= "" then r.left:SetPoint("RIGHT", r.right, "LEFT", -8, 0) else r.left:SetPoint("RIGHT", -6, 0) end
        r.left:SetText(text)
        r.left:SetTextColor(K.C("accent"))
        self.y = self.y + 28
        return r
    end
    -- a thin bar along a heading's rule: how much of that section is done
    function L:Progress(r, frac)
        if not r.prog then
            r.prog = K.solid(r:CreateTexture(nil, "ARTWORK", nil, 1), "borderDim", 1)
            r.prog:SetHeight(2)
            r.prog:SetPoint("BOTTOMLEFT", 0, 0)
            r.prog:SetPoint("BOTTOMRIGHT", 0, 0)
            r.progFill = K.solid(r:CreateTexture(nil, "ARTWORK", nil, 2), "accent", 1)
            r.progFill:SetHeight(2)
            r.progFill:SetPoint("BOTTOMLEFT", r.prog, "BOTTOMLEFT", 0, 0)
        end
        if r.rule then r.rule:Hide() end
        r.prog:Show()
        local w = math.max(1, self.body:GetWidth() or 300)
        r.progFill:SetWidth(math.max(1, w * math.max(0, math.min(1, frac or 0))))
        r.progFill:SetShown((frac or 0) > 0)
    end
    -- a recipe's skill colours as a bar: a block for each colour it passes through with the skill it
    -- starts at underneath, and a tick where your own skill sits
    local BAND_RGB = { orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 }, green = { 0.25, 0.75, 0.25 }, grey = { 0.5, 0.5, 0.5 }, red = { 1, 0.19, 0.19 } }
    function L:Bands(bands, skill)
        local r = row()
        r.icon:Hide()
        r.left:SetText("")
        r.right:SetText("")
        r:SetHeight(30)
        if not r.bandT then
            r.bandT = {}
            for i = 1, 4 do
                local t = { bar = r:CreateTexture(nil, "ARTWORK"), text = K.T(r, 10, "dim", "LEFT", true) }
                t.bar:SetTexture(K.WHITE)
                t.bar:SetHeight(5)
                r.bandT[i] = t
            end
            r.bandMark = r:CreateTexture(nil, "OVERLAY")
            r.bandMark:SetTexture(K.WHITE)
            r.bandMark:SetSize(2, 11)
        end
        local n = math.min(4, #bands)
        local w = math.max(60, (self.body:GetWidth() or 300) - 32)
        local cw = math.floor((w - (n - 1) * 2) / math.max(1, n))
        local at, frac
        for i = 1, 4 do
            local t, b = r.bandT[i], bands[i]
            t.bar:SetShown(b ~= nil)
            t.text:SetShown(b ~= nil)
            if b then
                local c = BAND_RGB[b.color] or BAND_RGB.grey
                t.bar:ClearAllPoints()
                t.bar:SetPoint("TOPLEFT", 16 + (i - 1) * (cw + 2), -6)
                t.bar:SetWidth(cw)
                t.bar:SetVertexColor(c[1], c[2], c[3], 0.9)
                t.text:ClearAllPoints()
                t.text:SetPoint("TOPLEFT", t.bar, "BOTTOMLEFT", 0, -4)
                t.text:SetText(tostring(b.value))
                t.text:SetTextColor(c[1], c[2], c[3])
                if skill and skill >= b.value then
                    local nxt = bands[i + 1]
                    if not nxt then at, frac = i, 0.5
                    elseif skill < nxt.value then at, frac = i, (skill - b.value) / math.max(1, nxt.value - b.value) end
                end
            end
        end
        r.bandMark:SetShown(at ~= nil)
        if at then
            r.bandMark:ClearAllPoints()
            r.bandMark:SetPoint("TOPLEFT", 16 + (at - 1) * (cw + 2) + math.floor(frac * (cw - 2)), -3)
        end
        self.joined = nil
        self.y = self.y + 32
        return r
    end
    function L:Text(text, height, size)
        self.joined = nil
        self.y = self.y + 4
        local r = row()
        K.setFont(r.left, size or self.size or 11)
        r.icon:Hide()
        r.left:ClearAllPoints()
        r.left:SetPoint("TOPLEFT", 16, -2)
        r.left:SetPoint("RIGHT", -16, 0)
        r.left:SetWordWrap(true)
        r.left.fcElide = nil
        r.left:SetText(text)
        r.right:SetText("")
        local h = height or math.max(self.size and 16 or 18, (r.left:GetStringHeight() or 14) + 4)
        r:SetHeight(h)
        self.y = self.y + h + 2
        return r
    end
    local function wrappedExtra(fs, label, sz, room)
        local wrap = K.TextWidth(label or "", sz) > room
        fs.fcElide = nil
        fs:SetWordWrap(wrap)
        if not wrap then return 0 end
        -- Word boundaries can require more rows than width divided by column size.
        return math.max(sz + 3, math.ceil(fs:GetStringHeight() or 0) - sz)
    end
    function L:Line(icon, text, right, opts)
        opts = opts or {}
        local r = row()
        local h = opts.h or self.rowH or 30
        -- a second line needs the room for both lines, whatever height was asked for
        if opts.sub then
            local sz = opts.size or self.size or 12
            h = math.max(h, opts.tight and (5 + (sz + 3) + 2 + (sz + 2) + 5) or (8 + (sz + 3) + 5 + (sz + 2) + 4))
        end
        r:SetHeight(h)
        r.band:SetShown(opts.band ~= false)
        -- rows of one panel touch, with a line between them
        r.div:SetShown(self.joined == true and opts.band ~= false)
        self.joined = opts.band ~= false
        local x = 16 + (opts.indent or 0)
        r.lead:ClearAllPoints()
        if opts.lead then
            r.lead:SetPoint("LEFT", x, 0)
            r.lead:SetWidth(opts.leadW or 60)
            r.lead:SetText(opts.lead)
            x = x + (opts.leadW or 60) + 6
        end
        local isz = opts.iconSize or 18
        r.icon:SetSize(isz, isz)
        r.icon:ClearAllPoints()
        r.icon:SetPoint("LEFT", x, 0)
        r.icon:SetShown(icon ~= nil)
        if icon then r.icon:SetTexture(icon) x = x + isz + 8 end
        -- a list may set its own body size (the side panes run a step smaller)
        local body = self.size or 11
        -- names a step larger than the values beside them
        local nameSize = opts.size or self.size or 12
        K.setFont(r.left, nameSize)
        K.setFont(r.right, opts.rightSize or body)
        K.setFont(r.mid, opts.midSize or body)
        K.setFont(r.sub, body - 1)
        r.left:ClearAllPoints()
        r.sub:ClearAllPoints()
        if opts.sub then
            r.left:SetPoint("TOPLEFT", x, opts.tight and -5 or -8)
            r.sub:SetPoint("TOPLEFT", r.left, "BOTTOMLEFT", 0, opts.tight and -2 or -5)
            r.sub:SetPoint("RIGHT", r, "RIGHT", -16, 0)
            r.sub:SetText(opts.sub)
            r.sub:Show()
        else
            r.left:SetPoint("LEFT", x, 0)
            r.sub:Hide()
        end
        r.left:SetWordWrap(false)
        -- a row with a tooltip may shorten its text; the tooltip says the rest
        r.left.fcElide = (opts.item ~= nil or opts.tip ~= nil or opts.spell ~= nil) or nil
        r.left:SetText(text or "")
        r.right:SetText(right or "")
        if opts.spot then
            r.needPins()
            r.spotT = opts.spot
            r.pinB:Show()
            if r.wayB then r.wayB:Show() end
            r.right:ClearAllPoints()
            r.right:SetPoint("RIGHT", r.wayB or r.pinB, "LEFT", -8, 0)
        elseif opts.pinSpace then
            r.right:ClearAllPoints()
            r.right:SetPoint("RIGHT", -(4 + (WAY_BUTTONS and 46 or 22) + 8), 0)
        elseif opts.star then
            if not r.starB then
                local b = CreateFrame("Button", nil, r)
                b:SetSize(20, 20)
                b:SetPoint("RIGHT", -6, 0)
                b.t = b:CreateTexture(nil, "ARTWORK")
                b.t:SetTexture(K.TEX .. "ui-star-32")
                b.t:SetPoint("CENTER")
                b.t:SetSize(14, 14)
                b:SetScript("OnClick", function(self) if self.toggle then self.toggle() end end)
                b:SetScript("OnEnter", function(self)
                    self.t:SetAlpha(1)
                    if GameTooltip then
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:AddLine(Addon.TrText(self.on and "Stop tracking" or "Track this item"), 1, 1, 1)
                        GameTooltip:AddLine(Addon.TrText("Tracked items show how many you have and need on their tooltip."), 0.7, 0.72, 0.76, true)
                        GameTooltip:Show()
                    end
                end)
                b:SetScript("OnLeave", function(self)
                    self.t:SetAlpha(self.on and 1 or (r:IsMouseOver() and 0.45 or 0))
                    if GameTooltip then GameTooltip:Hide() end
                end)
                r.starB = b
            end
            local b = r.starB
            b.on, b.toggle = opts.star.on, opts.star.toggle
            -- a tracked item's star always shows; the others only while the row is under the mouse
            if b.on then b.t:SetVertexColor(K.C("accent")) b.t:SetAlpha(1)
            else b.t:SetVertexColor(0.6, 0.62, 0.66) b.t:SetAlpha(0) end
            b:Show()
            b:EnableMouse(not opts.star.blank)
            b.blank = opts.star.blank
            r.right:ClearAllPoints()
            r.right:SetPoint("RIGHT", b, "LEFT", -6, 0)
        elseif opts.button then
            r.needBtn()
            r.btn:Show()
            r.btn.label:SetText(opts.button)
            r.btn:SetWidth(opts.buttonW or 70)
            r.btn:SetScript("OnClick", opts.onButton)
            r.right:ClearAllPoints()
            r.right:SetPoint("RIGHT", r.btn, "LEFT", -8, 0)
        end
        local anchor = r.right
        local rw = (right and right ~= "") and (K.TextWidth(right, opts.rightSize or body) + 2) or 1
        r.right:SetWidth(math.max(opts.rightW or 0, rw))
        r.right:SetJustifyH("RIGHT")
        -- the middle column is never narrower than what it has to show
        local midW = opts.mid and math.max(opts.midW or 40, K.TextWidth(opts.mid, opts.midSize or body) + 2) or 0
        if r.mid2 then r.mid2:Hide() end
        if opts.mid then
            r.mid:ClearAllPoints()
            if opts.mid2 then
                r.mid2 = r.mid2 or K.T(r, 12, "dim", "LEFT", true)
                K.setFont(r.mid2, opts.midSize or body)
                r.mid2:ClearAllPoints()
                r.mid2:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
                r.mid2:SetWidth(opts.mid2W or 30)
                r.mid2:SetJustifyH("LEFT")
                r.mid2:SetText(opts.mid2)
                r.mid2:Show()
                r.mid:SetPoint("RIGHT", r.mid2, "LEFT", -4, 0)
            else
                r.mid:SetPoint("RIGHT", r.right, "LEFT", -12, 0)
            end
            r.mid:SetJustifyH("RIGHT")
            r.mid:SetWidth(midW)
            r.mid:SetText(opts.mid)
            anchor = r.mid
        end
        -- who in the guild can make it: a small chip between the name and the columns
        local GR = Addon.GuildRecipes
        if opts.crafters and GR and GR.Chip then
            if not r.chip then r.chip = GR.Chip(r) end
            if r.chip:Set(opts.crafters, opts.rec) then
                r.chip:ClearAllPoints()
                r.chip:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
                anchor = r.chip
            end
        end
        r.left:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
        if opts.sub then
            r.sub:ClearAllPoints()
            r.sub:SetPoint("TOPLEFT", r.left, "BOTTOMLEFT", 0, opts.tight and -2 or -5)
            r.sub:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
        end
        -- a row that wraps its name instead of cutting it: the room is what the columns leave,
        -- and the row grows a line for each extra line of text
        if opts.wrap then
            local size = nameSize
            local used = 16
            if opts.spot or opts.pinSpace then used = used + 58 end
            if right and right ~= "" then used = used + math.max(opts.rightW or 0, K.TextWidth(right, opts.rightSize or body)) + 8 end
            if opts.mid then used = used + midW + 12 end
            if opts.button then used = used + (opts.buttonW or 70) + 12 end
            if opts.star then used = used + 26 end
            if anchor == r.chip then used = used + r.chip:GetWidth() + 8 end
            if not right or right == "" then used = used + 9 end
            if opts.mid2 then used = used + (opts.mid2W or 30) + 4 end
            local width = self.body:GetWidth() or 300
            local room = width - x - used - 4
            if (opts.recipeRow and room < 138) or (opts.stockRow and room < 104) then
                -- Narrow list: a full-width recipe name above its figures.
                h = 46
                r.icon:ClearAllPoints()
                r.icon:SetPoint("LEFT", 16, 0)
                r.left:ClearAllPoints()
                r.left:SetPoint("TOPLEFT", 44, -6)
                r.left:SetPoint("RIGHT", -16, 0)
                if opts.stockRow then
                    if opts.sub then
                        r.sub:ClearAllPoints()
                        r.sub:SetPoint("TOPLEFT", r.left, "BOTTOMLEFT", 0, -2)
                        r.sub:SetPoint("RIGHT", -16, 0)
                        h = h + body + 4
                    end
                    r.mid:ClearAllPoints()
                    if midW + math.max(rw, opts.rightW or 0) + 70 > width then
                        r.mid:SetPoint("BOTTOMLEFT", 44, 22)
                        h = h + 16
                    else
                        r.mid:SetPoint("BOTTOMLEFT", 44, 6)
                    end
                    r.mid:SetJustifyH("LEFT")
                else
                    r.lead:ClearAllPoints()
                    r.lead:SetPoint("BOTTOMLEFT", 44, 6)
                end
                r.right:ClearAllPoints()
                r.right:SetPoint("BOTTOMRIGHT", -16, 6)
                room = width - 64
            end
            room = math.max(1, room)
            if opts.fitDetail or opts.stockRow then
                -- Measure wrapped headings and material names before positioning the next line.
                r.detailWidth = true
                r.left:SetWidth(room)
                if opts.sub then r.sub:SetWidth(room) end
            end
            h = h + wrappedExtra(r.left, text, size, room)
            if opts.sub then h = h + wrappedExtra(r.sub, opts.sub, body - 1, room) end
            r:SetHeight(h)
        end
        r.item, r.tip, r.onClick, r.itemNote, r.tipAlways, r.spell = opts.item, opts.tip, opts.onClick, opts.itemNote, opts.tipAlways, opts.spell
        r.hl = opts.onClick ~= nil or opts.item ~= nil
        r.base = 0
        r.bg:SetVertexColor(1, 1, 1, 0)
        self.y = self.y + h
        return r
    end
    function L:Done()
        for i = self.n + 1, #self.pool do self.pool[i]:Hide() end
        body:SetHeight(math.max(10, self.y + 6))
        self:Cull()
    end
    return L
end
Addon.ProfLines = Lines

local function ProfPick(parent, getSlug, setSlug, craftsOnly)
    local d = K.Dropdown(parent, 190, function(self)
        -- every profession A to Z with its icon; yours in white with your skill beside it, the rest dimmed
        local mine, list, items = {}, {}, {}
        for _, slug in ipairs(PG.Mine()) do mine[slug] = true end
        for _, p in ipairs(PG.Profs()) do
            if not (craftsOnly and PG.NO_ROUTE[p.slug]) then list[#list + 1] = p end
        end
        -- learnt first, then the rest; A to Z within each, under a heading
        table.sort(list, function(a, b)
            local x, y = mine[a.slug] and 0 or 1, mine[b.slug] and 0 or 1
            if x ~= y then return x < y end
            return a.name < b.name
        end)
        local group
        for _, p in ipairs(list) do
            local g = mine[p.slug] and "Learnt" or "Not learnt"
            if g ~= group then
                group = g
                items[#items + 1] = { text = g, header = true }
            end
            local icon = PG.PROF_ICON and PG.PROF_ICON[p.slug]
            local text = (icon and ("|T" .. icon .. ":14:14:0:0:64:64:5:59:5:59|t  ") or "") .. p.name
            local rank, max = PG.Skill(p.slug)
            items[#items + 1] = { text = text, checked = getSlug() == p.slug,
                color = (not mine[p.slug]) and { K.C("dim") } or nil,
                tag = mine[p.slug] and type(rank) == "number" and ("|cffff9640" .. rank .. "|r" .. (type(max) == "number" and (" / " .. max) or "")) or nil,
                onClick = function() setSlug(p.slug) end }
        end
        K.openMenu(self, items)
    end)
    -- a big profession header: its icon, the name large, and your skill underneath
    d:SetHeight(44)
    d:SetWidth(240)
    d.label:Hide()
    d.iconBox = CreateFrame("Frame", nil, d)
    local edge = K.Border(d.iconBox, "border", 1)
    d.profIcon = d.iconBox:CreateTexture(nil, "ARTWORK")
    K.InsetIcon(d.profIcon, edge)
    if d.fcFace then
        local function layout()
            local u = K.PixelUnit(d)
            local gap = K.Round(6, u)
            local side = K.Round(d:GetHeight(), u) - 2 * gap
            d.iconBox:SetSize(side, side)
            d.iconBox:SetPoint("TOPLEFT", d.fcFace[1], "TOPLEFT", gap, -gap)
            d.arrow:SetPoint("RIGHT", -12, 0)
        end
        d:HookScript("OnShow", layout)
        K.ScaleLayout(d.iconBox, layout)
        layout()
    else
        d.iconBox:SetSize(34, 34)
        d.iconBox:SetPoint("LEFT", 6, 0)
    end
    if d.nativeDropdown then
        -- in the Classic look this big header is just the icon, the name and the game's arrow button
        d.nativeArtPinned = true
        d.nativeDropdown:Hide()
        d.nativeDropdown.Show = function() end
        local arrow = d:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        arrow:SetSize(26, 26)
        arrow:SetPoint("RIGHT", -2, 0)
        local hl = d:CreateTexture(nil, "HIGHLIGHT")
        hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
        hl:SetBlendMode("ADD")
        hl:SetAllPoints(arrow)
        d:HookScript("OnMouseDown", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down") end)
        d:HookScript("OnMouseUp", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up") end)
    end
    d.name = K.T(d, 15, "white", "LEFT", true)
    d.name:SetPoint("LEFT", d.iconBox, "RIGHT", 10, 7)
    d.name:SetPoint("RIGHT", -39, 7)
    d.sub = K.T(d, 11, "dim", "LEFT", true)
    d.sub:SetPoint("LEFT", d.iconBox, "RIGHT", 10, -8)
    d.sub:SetPoint("RIGHT", -39, -8)
    function d:SetText(t) self.name:SetText(t) end
    local paintField = d.Paint
    function d:Paint(hover)
        paintField(self, hover)
        local slug = getSlug()
        local p = PG.Prof(slug)
        self.name:SetText(p and p.name or "Profession")
        self.profIcon:SetTexture(PG.PROF_ICON[slug] or 134400)
        local rank, max = PG.Skill(slug)
        if rank and rank > 0 then
            self.sub:SetText(Addon.Tr("Skill |cffffd27a%d|r / %d"):format(rank, max or PG.Cap(slug) or 300))
        else
            self.sub:SetText("Not learnt")
        end
    end
    return d
end

-- the last profession picked on each page, kept per character
local function lastPicks()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profLast = FojjiCoreDB.profLast or {}
    local who = (Addon.Recipes and Addon.Recipes.CharKey and Addon.Recipes.CharKey()) or ((UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or ""))
    FojjiCoreDB.profLast[who] = FojjiCoreDB.profLast[who] or {}
    return FojjiCoreDB.profLast[who]
end
local function remember(page, slug) lastPicks()[page] = slug end

local function defaultSlug(craftsOnly, page)
    local last = page and lastPicks()[page]
    if last and PG.Prof(last) and not (craftsOnly and PG.NO_ROUTE[last]) then return last end
    local cur = Addon.Recipes and Addon.Recipes.current and PG.ForName(Addon.Recipes.current)
    if cur and not (craftsOnly and PG.NO_ROUTE[cur.slug]) then return cur.slug end
    for _, slug in ipairs(PG.Mine()) do
        if not (craftsOnly and PG.NO_ROUTE[slug]) then return slug end
    end
    return PG.Profs()[1].slug
end

local function trainerLine(L, slug, need, label, max, spell)
    max = max or 5
    local list = PG.Trainers(slug, need, spell)
    if #list == 0 then
        L:Line(nil, DIM .. "No trainer listed|r", "", { wrap = true })
        return
    end
    local here = PG.MyZone()
    if label then L:Text(label .. (here and (DIM .. "   ·   " .. Addon.Tr("Nearest to %s"):format(here) .. "|r") or "")) end
    for i = 1, math.min(max, #list) do
        local t = list[i]
        local where = (t.pin or t.zone or "?") .. (t.x and (" (%.1f, %.1f)"):format(t.x, t.y) or "")
        L:Line(nil, (i == 1 and "|cffffffff" or "|cffc9ccd2") .. t.name .. "|r", "", {
            spot = t.map and t or nil, sub = where, wrap = true, tight = true,
        })
        if t.note then L:Text(DIM .. t.note .. "|r") end
    end

end

local browseState
-- A view repaints on show only when something it shows changed while it was hidden (or its width
-- did): repainting a whole profession on every open is what made opening the window hitch.
local function showWhenChanged(view, label)
    local paint, dirty, lastW = view.refresh, true, nil
    view.refresh = function(...)
        dirty = false
        lastW = view:GetWidth()
        return paint(...)
    end
    view.markDirty = function() dirty = true end
    if PG.OnItemInfo then PG.OnItemInfo(function() if not view:IsVisible() then dirty = true end end) end
    view:HookScript("OnShow", function()
        if dirty or view:GetWidth() ~= lastW then Addon.Perf.Time(label, view.refresh) end
    end)
end

-- The summary reflows to two columns or a list for long prices and narrow panes.
local function browseFigures(list)
    local bar = CreateFrame("Frame", nil, list.body)
    K.Surface(bar, "frame", 0.64, false)
    local cells = {}
    for i = 1, 4 do
        local c = { title = K.T(bar, 11, "dim", "LEFT", true), value = K.T(bar, 14, "white", "LEFT", true) }
        if i > 1 then
            c.line = K.solid(bar:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
            K.PixelLine(c.line, true)
        end
        cells[i] = c
    end
    function bar:Paint(data)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", 0, -list.y)
        self:SetPoint("TOPRIGHT", 0, -list.y)
        local width = math.max(150, list.body:GetWidth() or 300)
        local gap = 12
        local widest, count = 0, #data
        for i, c in ipairs(cells) do
            local f = data[i]
            c.title:SetShown(f ~= nil)
            c.value:SetShown(f ~= nil)
            if f then
                c.title:SetText(f[1])
                c.value:SetText(f[2])
                c.titleW = K.TextWidth(f[1], 11)
                c.valueW = K.TextWidth(f[2], 14) + 4
                widest = math.max(widest, c.titleW, c.valueW)
            end
        end
        local columns = count
        if widest + gap * 2 > math.floor(width / count) then
            columns = count == 4 and widest + gap * 2 <= math.floor(width / 2) and 2 or 0
        end
        local y = 6
        for i, c in ipairs(cells) do
            if c.line then c.line:SetShown(columns > 0 and i <= count and (i - 1) % columns ~= 0) end
            if i <= count then
                c.title:ClearAllPoints()
                c.value:ClearAllPoints()
                if columns > 0 then
                    local x = math.floor(width * ((i - 1) % columns) / columns)
                    local top = 50 * math.floor((i - 1) / columns)
                    if c.line then
                        c.line:ClearAllPoints()
                        c.line:SetPoint("TOPLEFT", x, -top - 10)
                        c.line:SetHeight(30)
                    end
                    c.title:SetPoint("TOPLEFT", x + gap, -top - 8)
                    c.value:SetPoint("TOPLEFT", x + gap, -top - 24)
                else
                    c.title:SetPoint("LEFT", self, "TOPLEFT", gap, -y - 11)
                    if c.titleW + c.valueW + 8 > width - 2 * gap then y = y + 17 end
                    c.value:SetPoint("RIGHT", self, "TOPRIGHT", -gap, -y - 11)
                    y = y + 22
                end
            end
        end
        local h = columns > 0 and 50 * math.ceil(count / columns) or y + 6
        self:SetHeight(h)
        self:Show()
        list.y = list.y + h
        list.joined = nil
    end
    bar:Hide()
    return bar
end

local function craftQuantity(list, onChange)
    local bar = CreateFrame("Frame", nil, list.body)
    local label = K.T(bar, 12, "text", "LEFT", true)
    label:SetPoint("LEFT", 12, 0)
    label:SetText("Crafts")
    local step = K.Stepper(bar, 1, 999, 1, onChange, "")
    step:SetWidth(106)
    step:SetPoint("LEFT", label, "RIGHT", 10, 0)
    local presets = {}
    local anchor
    for _, qty in ipairs({ "Max", 20, 5, 1 }) do
        local b = K.Button(bar, tostring(qty), qty == "Max" and 48 or 32, 26)
        b:SetPoint("RIGHT", anchor or bar, anchor and "LEFT" or "RIGHT", anchor and -4 or -12, 0)
        b:SetScript("OnClick", function() onChange(qty == "Max" and bar.limit or qty) end)
        anchor = b
        presets[#presets + 1] = b
    end
    K.Tip(presets[1], "Crafts covered by materials in your bags and bank")
    function bar:Paint(count, limit)
        self.limit = math.min(999, limit or 0)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", 0, -list.y)
        self:SetPoint("TOPRIGHT", 0, -list.y)
        self:SetHeight(44)
        step:SetValue(count)
        local spare = (list.body:GetWidth() or 300) - 24 - K.TextWidth("Crafts", 12) - 10 - step:GetWidth() - 6
        for _, b in ipairs(presets) do
            spare = spare - b:GetWidth() - 4
            b:SetShown(spare >= 0)
        end
        presets[1]:SetEnabled(self.limit > 0)
        self:Show()
        list.y = list.y + 44
        list.joined = nil
    end
    bar:Hide()
    return bar
end

local function buildBrowse(view, kit)
    local st = { slug = defaultSlug(false, "browse"), filter = 1, query = "" }
    browseState = { st = st, view = view }
    view.browseState = browseState
    local pick = ProfPick(view, function() return st.slug end, function(s) st.slug = s; st.sel = nil; remember("browse", s); view.refresh() end)
    pick:SetPoint("TOPLEFT", 0, -42)
    pick:HookScript("OnEnter", function(self)
        if not (self.needsRecipes and GameTooltip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Addon.TrText("Recipes not synced"), 1, 1, 1)
        GameTooltip:AddLine(Addon.TrText("Open a profession window first"), 0.75, 0.78, 0.82, true)
        GameTooltip:Show()
    end)
    pick:HookScript("OnLeave", K.DropTip)
    pick:HookScript("OnHide", K.DropTip)
    pick:HookScript("OnClick", K.DropTip)
    local search = K.Search(view, 220, function(text) st.query = (text or ""):lower(); if view.refresh then view.refresh() end end)
    search:SetPoint("TOPRIGHT", view, "TOPRIGHT", -18, -51)
    search:SetHeight(26)
    search.hint:SetText("Recipes, materials or prices")
    search.hint.fcElide = true
    search.hint:SetPoint("RIGHT", -8, 0)
    view.searchBox = search
    local seg = K.Segmented(view, { "All", "Not learnt", "Learnt" }, function(v) st.filter = v; view.refresh() end)
    local segW = 210
    for _, label in ipairs({ "All", "Not learnt", "Learnt" }) do segW = math.max(segW, 3 * (K.TextWidth(label, 13) + 14)) end
    seg:SetWidth(segW)
    for _, b in ipairs(seg.buttons or {}) do if b.t then K.setFont(b.t, 12) end end
    seg:SetValue(1)
    local QUALITIES = { { nil, "All qualities" } }
    for qn = 1, 4 do
        local c = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[qn]
        local hex = type(c) == "table" and type(c.hex) == "string" and c.hex or "|cffffffff"
        local name = _G["ITEM_QUALITY" .. qn .. "_DESC"]
        if type(name) ~= "string" then name = ({ "Common", "Uncommon", "Rare", "Epic" })[qn] end
        QUALITIES[#QUALITIES + 1] = { qn, hex .. name .. "|r" }
    end

    local RANK_PIPS = { [75] = 1, [150] = 2, [225] = 3, [300] = 4 }
    local function rangeOf(b)
        return b == 75 and 0 or (b - 75), b == 300 and 9999 or (b - 1)
    end
    -- Trainers: one slim row, a segment for each rank. What doesn't fit in a segment (the trainer's
    -- name first, then the range and the smaller buttons) is in its tooltip and its menu instead.
    local strip = CreateFrame("Frame", nil, view)
    strip:SetPoint("TOPLEFT", pick, "BOTTOMLEFT", 0, -10)
    strip:SetPoint("RIGHT", view, "RIGHT", -18, 0)
    strip:SetHeight(30)
    view.trainerStrip = strip
    local cells = {}
    -- the trainer a rank shows: the one you picked from its list, or the nearest
    st.picked = {}
    local paintTrainers
    local function nearest(b)
        local list = PG.Trainers(st.slug, b)
        local want = st.picked[st.slug .. b]
        if want then for _, t in ipairs(list) do if t.name == want then return t, false end end end
        for _, t in ipairs(list) do if t.map then return t, true end end
    end
    -- the rank to train next: the first one above the skill cap you have now
    local function dueRank()
        local rank, max = PG.Skill(st.slug)
        if not rank then return PG.BRACKETS[1] end
        if type(max) ~= "number" then return nil end
        for _, b in ipairs(PG.BRACKETS) do if b > max then return b end end
    end
    local function rangeText(b)
        local lo = rangeOf(b)
        return b == 300 and "225+" or (math.max(1, lo) .. "-" .. b)
    end
    for i, b in ipairs(PG.BRACKETS) do
        local c = CreateFrame("Button", nil, strip)
        K.Surface(c, "panel", 0.97, "borderDim")
        c.b = b
        c.edge = K.solid(c:CreateTexture(nil, "ARTWORK"), "accent", 1)
        c.edge:SetPoint("TOPLEFT", 1, -1)
        c.edge:SetPoint("BOTTOMLEFT", 1, 1)
        c.edge:SetWidth(2)
        c.pips = K.solid(c:CreateTexture(nil, "ARTWORK"), "accent", 1)
        c.pips:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\rank-" .. RANK_PIPS[b])
        c.pips:SetSize(16, 16)
        c.rank = K.T(c, 12, "white", "LEFT", true)
        c.rank.fcElide = true
        c.rank:SetText(PG.BRACKET_NAME[b])
        c.range = K.T(c, 10, "dim", "LEFT", true)
        c.range:SetText(rangeText(b))
        c.near = K.T(c, 10, "dim", "LEFT", true)
        c.near.fcElide = true
        c.pin, c.way = spotButtons(c, 20, function() return c.trainer end)
        c.more = K.Button(c, "", 20, 20, nil, "icon-chevron-down")
        c.more:SetPoint("RIGHT", -4, 0)
        c.more:SetScript("OnClick", function(self)
            local items = {}
            local shown = nearest(b)
            -- the map buttons, when the segment was too narrow to show them
            if shown and not c.pin:IsShown() then
                items[#items + 1] = { text = Addon.Tr("Set the map pin at %s"):format(shown.name), onClick = function()
                    local go = c.pin:GetScript("OnClick")
                    if go then go(c.pin, "LeftButton") end
                end }
            end
            if shown and c.way and not c.way:IsShown() then
                items[#items + 1] = { text = Addon.Tr("Set a waypoint to %s"):format(shown.name), onClick = function()
                    local go = c.way:GetScript("OnClick")
                    if go then go(c.way, "LeftButton") end
                end }
            end
            for k, t in ipairs(PG.Trainers(st.slug, b)) do
                items[#items + 1] = { text = t.name .. "  " .. DIM .. (t.zone or "?") .. "|r", disabled = not t.map, checked = shown and shown.id == t.id,
                    tag = k == 1 and "nearest" or nil,
                    onClick = function() st.picked[st.slug .. b] = (k ~= 1) and t.name or nil paintTrainers() end }
            end
            if #items == 0 then items[1] = { text = "None known for your side", disabled = true } end
            K.openMenu(self, items, 280)
        end)
        c:SetScript("OnClick", function()
            st.range = st.range ~= b and b or nil
            view.refresh()
        end)
        c:SetScript("OnEnter", function(self)
            if not self.on then self.bd:Set("border", 1) end
            if not GameTooltip then return end
            local list = PG.Trainers(st.slug, b)
            local t, isNearest = nearest(b)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            local bookName = list[1] and list[1].bookName
            local quest = D.rankQuests and D.rankQuests[st.slug] and D.rankQuests[st.slug][b]
            GameTooltip:AddDoubleLine(bookName or (quest and Addon.Tr("Quest: %s"):format(quest[2])) or Addon.Tr("%s trainers"):format(Addon.Tr(PG.BRACKET_NAME[b])), Addon.TrText("skill " .. rangeText(b)), 1, 1, 1, 0.75, 0.78, 0.82)
            if self.due then GameTooltip:AddLine(Addon.TrText("Your next rank"), K.C("accent")) end
            if #list == 0 then
                GameTooltip:AddLine(Addon.TrText("No trainers for your side"), 0.75, 0.78, 0.82)
            else
                local noun = bookName and "seller" or "trainer"
                GameTooltip:AddLine(Addon.TrText((#list == 1 and ("1 " .. noun) or (#list .. " " .. noun .. "s")) .. (t and (isNearest and ", nearest:" or ", your pick:") or "")), 0.75, 0.78, 0.82)
                if t then GameTooltip:AddDoubleLine(Addon.TrText(t.name), Addon.TrText(t.zone or "?"), 1, 0.82, 0, 0.75, 0.78, 0.82) end
                if t and t.note then GameTooltip:AddLine(Addon.TrText(t.note), 0.75, 0.78, 0.82, true) end
            end
            GameTooltip:AddLine(Addon.TrText("Click to show only these recipes."), 0.6, 0.62, 0.66)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function(self)
            self.bd:Set(self.on and "accent" or "borderDim", 1)
            if GameTooltip then GameTooltip:Hide() end
        end)
        cells[i] = c
    end
    view.trainerCells = cells
    local function layoutTrainers()
        local w = strip:GetWidth() or 600
        local cw = math.floor((w - 3 * 6) / 4)
        local nameW, rangeW = 0, 0
        for _, c in ipairs(cells) do
            nameW = math.max(nameW, K.OwnWidth(c.rank))
            rangeW = math.max(rangeW, K.OwnWidth(c.range))
        end
        -- always: the rank and the menu. Then, while there is room: pin, rank icon, waypoint, range, trainer's name.
        local room = cw - (8 + nameW + 6 + 20 + 4)
        local showPin, showPips, showWay, showRange, showNear = false, false, false, false, false
        if room >= 22 then showPin = true room = room - 22 end
        if room >= 22 then showPips = true room = room - 22 end
        if room >= 22 and cells[1].way then showWay = true room = room - 22 end
        if room >= rangeW + 6 then showRange = true room = room - rangeW - 6 end
        if room >= 80 then showNear = true end
        for i, c in ipairs(cells) do
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", (i - 1) * (cw + 6), 0)
            c:SetSize(cw, 30)
            local has = c.trainer ~= nil
            local x = 8
            c.pips:ClearAllPoints()
            c.pips:SetShown(showPips)
            if showPips then c.pips:SetPoint("LEFT", x, 0) x = x + 22 end
            local right = cw - 4 - 20
            c.pin:ClearAllPoints()
            c.pin:SetShown(showPin and has)
            if showPin then c.pin:SetPoint("RIGHT", c, "LEFT", right - 2, 0) right = right - 22 end
            if c.way then
                c.way:ClearAllPoints()
                c.way:SetShown(showWay and has)
                if showWay then c.way:SetPoint("RIGHT", c, "LEFT", right - 2, 0) right = right - 22 end
            end
            right = right - 6
            c.rank:ClearAllPoints()
            c.rank:SetPoint("LEFT", x, 0)
            c.rank:SetWidth(math.max(10, math.min(nameW, right - x)))
            x = x + nameW + 6
            c.range:ClearAllPoints()
            c.range:SetShown(showRange)
            if showRange then c.range:SetPoint("LEFT", c, "LEFT", x, 0) x = x + rangeW + 8 end
            c.near:ClearAllPoints()
            c.near:SetShown(showNear and has)
            if showNear then
                c.near:SetPoint("LEFT", c, "LEFT", x, 0)
                c.near:SetPoint("RIGHT", c, "LEFT", right, 0)
            end
        end
    end
    strip:SetScript("OnSizeChanged", layoutTrainers)
    paintTrainers = function()
        local due = dueRank()
        for i, b in ipairs(PG.BRACKETS) do
            local c = cells[i]
            local t = nearest(b)
            c.trainer = t
            c.near:SetText(t and t.name or "")
            local on = st.range == b
            c.on, c.due = on, due == b
            c.bd:Set(on and "accent" or "borderDim", 1)
            local r, g, bl = K.C(on and "accent" or "panel")
            c.bg:SetVertexColor(r, g, bl, on and 0.22 or 0.97)
            -- the rank you train next is the one that stands out
            c.edge:SetShown(c.due)
            c.rank:SetColorName(c.due and "accent" or "white")
            c.pips:SetAlpha((st.range == nil or on or c.due) and 1 or 0.35)
        end
        layoutTrainers()
    end
    view.paintTrainers = function() paintTrainers() end

    st.sort = st.sort or "skill"
    local function menuDD(width, list, key)
        local dd = K.Dropdown(view, width, function(self)
            local items = {}
            for _, it in ipairs(list) do
                items[#items + 1] = { text = it[2], checked = st[key] == it[1], onClick = function() st[key] = it[1] self:SetText(it[2]) view.refresh() end }
            end
            K.openMenu(self, items)
        end)
        dd:SetHeight(26)
        for _, it in ipairs(list) do if it[1] == st[key] then dd:SetText(it[2]) end end
        return dd
    end
    seg:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -10)
    local SOURCES = { { nil, "Anywhere" }, { "t", "|cff6fb7ffTrainer|r" }, { "b", "|cffc69bffRecipe|r" }, { "a", "|cff66dd77Start|r" } }
    QUALITIES[1][2] = "Any quality"
    local RANKS = { { nil, "Any rank" } }
    for _, b in ipairs(PG.BRACKETS) do RANKS[#RANKS + 1] = { b, PG.BRACKET_NAME[b] } end
    local GROUPS = {
        { "Skill level", "lvl", {} },
        { "Learnt from", "source", SOURCES },
        { "Quality", "quality", QUALITIES },
        { "Trainer rank", "range", RANKS },
    }
    GROUPS[2][3][1][2], GROUPS[3][3][1][2], GROUPS[4][3][1][2] = "Any", "Any", "Any"
    local function pill(parent, text)
        local b = CreateFrame("Button", nil, parent)
        K.Surface(b, "field", 1, "borderDim")
        b:SetHeight(24)
        b.text = K.T(b, 12, "text")
        b.text:SetPoint("CENTER", 0, 0)
        b.text:SetText(text)
        b:SetWidth(math.floor((b.text:GetStringWidth() or 40) + 24))
        function b:SetOn(on)
            self.on = on
            self.bd:Set(on and "accent" or "borderDim", 1)
            local r, g, bl = K.C(on and "accent" or "field")
            self.bg:SetVertexColor(r, g, bl, on and 0.22 or 1)
            self.text:SetTextColor(K.C(on and "white" or "text"))
        end
        b:SetScript("OnEnter", function(self) if not self.on then self.bd:Set("border", 1) end end)
        b:SetScript("OnLeave", function(self) if not self.on then self.bd:Set("borderDim", 1) end end)
        return b
    end
    local filterBtn, chips, paintFilter = nil, {}, nil
    local function activeFilters()
        return ((st.lvlLo or st.lvlHi) and 1 or 0) + (st.source and 1 or 0) + (st.quality and 1 or 0) + (st.range and 1 or 0)
    end
    local pop = CreateFrame("Frame", "FojjiCoreProfFilters", view)
    pop:SetFrameStrata("FULLSCREEN_DIALOG")
    pop:SetToplevel(true)
    pop:EnableMouse(true)
    K.Surface(pop, "frame", 0.98, "border")
    pop:Hide()
    if UISpecialFrames then tinsert(UISpecialFrames, "FojjiCoreProfFilters") end
    -- a click anywhere outside the box closes it. This listens for the click instead of laying a
    -- full-screen frame underneath, which could end up on top of the box's own buttons.
    local outside = CreateFrame("Frame")
    local watching = pcall(outside.RegisterEvent, outside, "GLOBAL_MOUSE_DOWN")
    if watching then outside:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
    outside:SetScript("OnEvent", function()
        if pop:IsShown() and not pop:IsMouseOver() and not (filterBtn and filterBtn:IsMouseOver()) then pop:Hide() end
    end)
    pop:SetScript("OnShow", function(self)
        -- keep every control above the box's own background
        local lvl = self:GetFrameLevel()
        for _, kid in ipairs({ self:GetChildren() }) do kid:SetFrameLevel(lvl + 2) end
        if watching then outside:RegisterEvent("GLOBAL_MOUSE_DOWN") end
    end)
    pop:SetScript("OnHide", function() if watching then outside:UnregisterEvent("GLOBAL_MOUSE_DOWN") end end)
    local pills = {}
    local y = -12
    local popW = 0
    for _, g in ipairs(GROUPS) do
        local cap = K.T(pop, 13, "accent")
        cap:SetPoint("TOPLEFT", 14, y)
        cap:SetText(g[1])
        y = y - 24
        local x = 14
        for _, it in ipairs(g[3]) do
            local b = pill(pop, it[2])
            b:SetPoint("TOPLEFT", x, y)
            x = x + b:GetWidth() + 6
            b.key, b.value = g[2], it[1]
            b:SetScript("OnClick", function(self)
                st[self.key] = self.value
                paintFilter()
                view.refresh()
            end)
            pills[#pills + 1] = b
        end
        -- recipes from one skill level to another: a box on the left, a box on the right
        if g[2] == "lvl" then
            local function box(tip, key)
                local bx = K.Input(pop, function(v)
                    local n = tonumber(v)
                    st[key] = (n and n >= 1 and n <= 450) and math.floor(n) or nil
                    paintFilter()
                    view.refresh()
                end)
                bx:SetSize(64, 24)
                bx.box:SetMaxLetters(3)
                if bx.box.SetNumeric then bx.box:SetNumeric(true) end
                return bx
            end
            local lo = box("The lowest skill a recipe needs. Leave it empty for no lower limit.", "lvlLo")
            lo:SetPoint("TOPLEFT", x, y)
            local to = K.T(pop, 12, "dim")
            to:SetPoint("LEFT", lo, "RIGHT", 10, 0)
            to:SetText("to")
            local hi = box("The highest skill a recipe needs. Leave it empty for no upper limit.", "lvlHi")
            hi:SetPoint("LEFT", to, "RIGHT", 10, 0)
            view.lvlLo, view.lvlHi = lo, hi
            x = x + 64 + 10 + (to:GetStringWidth() or 14) + 10 + 64
        end
        popW = math.max(popW, x + 8)
        y = y - 34
    end
    if AH and AH.HasTSM and (AH.HasTSM() or not AH.TSMEnabled()) then
        local tsm = K.SwitchRow(pop, "Use TradeSkillMaster prices", AH.SetTSM, 12)
        tsm:SetPoint("TOPLEFT", 14, y)
        tsm:SetPoint("RIGHT", -14, 0)
        tsm:SetValue(AH.TSMEnabled())
        pop:HookScript("OnShow", function() tsm:SetValue(AH.TSMEnabled()) end)
        y = y - 34
    end
    local reset = K.Button(pop, "Clear filters", 110, 24, nil, "icon-trash")
    reset:SetPoint("TOPLEFT", 14, y - 2)
    reset:SetScript("OnClick", function()
        st.lvlLo, st.lvlHi, st.source, st.quality, st.range = nil, nil, nil, nil, nil
        paintFilter()
        view.refresh()
    end)
    local done = K.Button(pop, "Done", 70, 24, "primary")
    done:SetPoint("TOPRIGHT", -12, y - 2)
    done:SetScript("OnClick", function() pop:Hide() end)
    pop:SetSize(math.max(380, popW), -y + 40)

    paintFilter = function()
        local n = activeFilters()
        filterBtn:SetText(n > 0 and ("Filters  |cffffd27a" .. n .. "|r") or "Filters")
        for _, b in ipairs(pills) do b:SetOn(st[b.key] == b.value) end
        if view.lvlLo then view.lvlLo:SetValue(st.lvlLo) view.lvlHi:SetValue(st.lvlHi) end
        reset:SetEnabled(n > 0)
        reset:SetAlpha(n > 0 and 1 or 0.4)
        -- what's on, as small chips beside the sort: click one to take it off
        local i = 0
        local chipX = (seg:GetWidth() or 210) + 8 + (filterBtn:GetWidth() or 120)
        local prev = view.sortRowEnd
        local shownChips = {}
        st.lvl = (st.lvlLo or st.lvlHi) and true or nil
        for _, g in ipairs(GROUPS) do
            if g[2] == "lvl" then
                if st.lvl then
                    local label = (st.lvlLo and st.lvlHi) and ("Skill " .. st.lvlLo .. "-" .. st.lvlHi)
                        or st.lvlLo and ("Skill " .. st.lvlLo .. "+") or ("Skill up to " .. st.lvlHi)
                    shownChips[#shownChips + 1] = { "Skill level", "lvl", { { true, label } } }
                end
            else
                shownChips[#shownChips + 1] = g
            end
        end
        for _, g in ipairs(shownChips) do
            local v = st[g[2]]
            if v ~= nil then
                local label
                for _, it in ipairs(g[3]) do if it[1] == v then label = it[2] end end
                i = i + 1
                local c = chips[i]
                if not c then
                    c = pill(view, "")
                    c.x = c:CreateTexture(nil, "OVERLAY")
                    c.x:SetTexture(K.TEX .. "close-cross")
                    c.x:SetSize(8, 8)
                    c.x:SetPoint("RIGHT", -8, 0)
                    c.text:ClearAllPoints()
                    c.text:SetPoint("LEFT", 10, 0)
                    c:SetScript("OnClick", function(self)
                        if self.key == "lvl" then st.lvlLo, st.lvlHi = nil, nil end
                        st[self.key] = nil
                        paintFilter()
                        view.refresh()
                    end)
                    chips[i] = c
                end
                c.key = g[2]
                c.text:SetText(label or "?")
                c:SetWidth(math.floor((c.text:GetStringWidth() or 40) + 34))
                c:SetOn(true)
                c:SetHeight(22)
                c:ClearAllPoints()
                if prev then c:SetPoint("LEFT", prev, "RIGHT", i == 1 and 14 or 6, 0) end
                -- the ones that don't fit on the row stay in the Filters box (its button counts them)
                chipX = chipX + (i == 1 and 14 or 6) + c:GetWidth()
                c:SetShown(chipX <= (view:GetWidth() or 800) - 18)
                prev = c
            end
        end
        for k = i + 1, #chips do chips[k]:Hide() end
        if view.paintPrice then view.paintPrice() end
    end
    filterBtn = K.Dropdown(view, 120, function(self)
        if pop:IsShown() then pop:Hide() return end
        pop:ClearAllPoints()
        pop:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, -4)
        pop:Show()
    end)
    filterBtn:SetHeight(26)
    K.setFont(filterBtn.label, 12)
    filterBtn:SetPoint("LEFT", seg, "RIGHT", 8, 0)
    view.paintFilter = function() paintFilter() end
    view.sortRowEnd = filterBtn

    -- Auction prices at a glance, at the end of the filter row: how fresh, how many, when the next
    -- scan is allowed. It says as much as fits beside the filters; hovering it says everything.
    local price
    local paintPrice = function() end
    if AH and AH.Store then
        price = CreateFrame("Button", nil, view)
        K.Surface(price, "field", 1, "borderDim")
        price:SetHeight(26)
        price:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT", 0, -10)
        -- a thin bar in the freshness colour, a coin, then the numbers
        price.dot = price:CreateTexture(nil, "ARTWORK")
        price.dot:SetTexture(K.WHITE)
        price.dot:SetPoint("TOPLEFT", 1, -1)
        price.dot:SetPoint("BOTTOMLEFT", 1, 1)
        price.dot:SetWidth(2)
        price.coin = price:CreateTexture(nil, "ARTWORK")
        price.coin:SetTexture("Interface\\Minimap\\Tracking\\Auctioneer")
        price.coin:SetSize(15, 15)
        price.coin:SetPoint("LEFT", 8, 0)
        price.text = K.T(price, 11, "text", "LEFT", true)
        price.text:SetPoint("LEFT", 27, 0)
        view.priceChip = price
        -- counting every priced item is only done again when a scan has changed them
        local countedAt, counted
        local function facts()
            local store = AH.Store()
            local stamp = (store.scanned or 0) .. ":" .. (store.partial or 0) .. ":" .. (store.atrAt or 0) .. ":" .. tostring(AH.Scanning())
            if countedAt ~= stamp then
                countedAt, counted = stamp, AH.Count()
            end
            local n = counted
            local last = AH.LastScan and AH.LastScan() or math.max(store.scanned or 0, store.partial or 0)
            local imported = AH.AuctionatorLatest and AH.AuctionatorLatest()
            local age = (imported or last) > 0 and (time() - (imported or last)) or nil
            -- freshness: green under an hour, amber under a day, red after that
            local fr, fg, fb = 1, 0.36, 0.36
            if age and age < 3600 then fr, fg, fb = 0.4, 0.87, 0.47 elseif age and age < 86400 then fr, fg, fb = 1, 0.82, 0.48 end
            local count = n > 0 and BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
            local state, nextText = AH.ScanState()
            local nr, ng, nb = 0.72, 0.75, 0.81
            if AH.Scanning() then nr, ng, nb = 1, 0.82, 0.48
            elseif state == "ready" then nr, ng, nb = 0.4, 0.87, 0.47 end
            return { n = n, count = count, ago = AH.Ago(last), imported = imported, fr = fr, fg = fg, fb = fb,
                state = state, nextText = nextText, nr = nr, ng = ng, nb = nb, scanning = AH.Scanning() }
        end
        paintPrice = function()
            local f = facts()
            -- the room between the last filter chip and the right edge
            local used = (seg:GetWidth() or 210) + 8 + (filterBtn:GetWidth() or 120)
            for k, c in ipairs(chips) do if c:IsShown() then used = used + (k == 1 and 14 or 6) + (c:GetWidth() or 0) end end
            local room = (view:GetWidth() or 800) - 18 - used - 12 - 27 - 10
            local function hex(r, g, b) return ("|cff%02x%02x%02x"):format(math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)) end
            local SEP, MUTE = "  |cff4f545c\226\128\162|r  ", "|cff8d929b"
            local nxt = hex(f.nr, f.ng, f.nb) .. f.nextText .. "|r"
            local text, source, short
            if AH.UseTSM and AH.UseTSM() then
                source, short = Addon.Tr("Prices from TSM"), "TSM"
            elseif f.imported then
                source = Addon.Tr("Auctionator import: %s"):format(AH.Ago(f.imported))
                short = Addon.Tr("Auctionator import")
            elseif f.n == 0 then
                source = MUTE .. Addon.Tr("No AH scan") .. "|r"
            else
                source = Addon.Tr("Prices updated %s"):format(f.ago)
                short = Addon.Tr("Updated %s"):format(f.ago)
            end
            if f.scanning then
                local action = AH.Phase() == "auctionator" and Addon.Tr("Importing...") or Addon.Tr("Full scan")
                text = K.PickFit(room, 11, action .. SEP .. AH.StatusText(), nxt)
            elseif f.state == "closed" then
                text = K.PickFit(room, 11, source, short)
            else
                local status = f.state == "ready" and nxt or Addon.Tr("Full scan") .. SEP .. nxt
                text = K.PickFit(room, 11, source .. SEP .. status, short and short .. SEP .. status, status, nxt)
            end
            price.text:SetText(text)
            price.dot:SetVertexColor(f.fr, f.fg, f.fb, 1)
            price:SetWidth(text == "" and 26 or (27 + K.TextWidth(text, 11) + 10))
            -- no room even for the coin: the row is all filters
            price:SetShown(room + 27 + 10 >= 26)
        end
        local function priceTip(self)
            if not GameTooltip then return end
            local f = facts()
            if GameTooltip:IsOwned(self) then GameTooltip:ClearLines() else GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT") end
            GameTooltip:AddLine(Addon.TrText("Auction prices"), 1, 0.82, 0)
            GameTooltip:AddDoubleLine(Addon.TrText("Last FojjiCore scan"), Addon.TrText(f.ago), 0.75, 0.78, 0.82, 1, 1, 1)
            local imported = AH.Store().atrAt
            if imported then GameTooltip:AddDoubleLine(Addon.TrText("Auctionator import"), AH.Ago(imported), 0.75, 0.78, 0.82, 1, 1, 1) end
            GameTooltip:AddDoubleLine(Addon.TrText("Items priced"), Addon.TrText(f.count), 0.75, 0.78, 0.82, 1, 1, 1)
            if f.scanning then
                GameTooltip:AddLine(AH.StatusText(true), f.nr, f.ng, f.nb, true)
            elseif f.state == "closed" then
                GameTooltip:AddLine(f.nextText, f.nr, f.ng, f.nb, true)
            elseif f.state == "blocked" then
                GameTooltip:AddLine(Addon.Tr("The auction house is not allowing a full scan yet."), f.nr, f.ng, f.nb, true)
            else
                local when = f.state == "ready" and Addon.Tr("Available now") or f.nextText
                GameTooltip:AddDoubleLine(Addon.Tr("Full scan"), when, 1, 1, 1, f.nr, f.ng, f.nb)
                GameTooltip:AddLine(Addon.Tr("Checks current buyouts and stock."), 0.75, 0.78, 0.82, true)
            end
            if AH.HasTSM and AH.HasTSM() then GameTooltip:AddLine(Addon.TrText("TradeSkillMaster prices can be changed in Filters."), 0.6, 0.62, 0.66, true) end
            GameTooltip:Show()
        end
        price:SetScript("OnEnter", function(self)
            self.bd:Set("border", 1)
            priceTip(self)
        end)
        price:SetScript("OnClick", function()
            AH.Scan()
            paintPrice()
        end)
        local elapsed = 0
        price:SetScript("OnUpdate", function(self, dt)
            elapsed = elapsed + dt
            if elapsed < 1 then return end
            elapsed = 0
            paintPrice()
            if GameTooltip and GameTooltip:IsOwned(self) then priceTip(self) end
        end)
        price:SetScript("OnLeave", function(self)
            self.bd:Set("borderDim", 1)
            if GameTooltip then GameTooltip:Hide() end
        end)
    end
    view.paintPrice = function() paintPrice() end
    local rule = K.solid(view:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    Addon.UIKit.PixelLine(rule)
    rule:SetPoint("TOPLEFT", seg, "BOTTOMLEFT", 0, -10)
    rule:SetPoint("RIGHT", view, "RIGHT", -18, 0)

    local listHost = CreateFrame("Frame", nil, view)
    listHost:SetPoint("TOPLEFT", rule, "BOTTOMLEFT", 0, -10)
    listHost:SetPoint("BOTTOMLEFT", 0, 0)
    local detailHost = CreateFrame("Frame", nil, view)
    detailHost:SetPoint("TOPLEFT", listHost, "TOPRIGHT", 14, 0)
    detailHost:SetPoint("BOTTOMRIGHT", -18, 0)
    K.Surface(detailHost, "panel", 0.97, "borderDim")
    -- In a narrow window the list and the detail take turns: the list fills the tab until
    -- something is picked, then the detail does, with a way back.
    local back = K.Button(detailHost, "Back", 60, 22)
    back:SetPoint("BOTTOMLEFT", 12, 10)
    back:SetWidth(K.OwnWidth(back.label) + 24)
    back:Hide()
    back:SetScript("OnClick", function() st.sel, st.item = nil, nil view.refresh() end)
    view.backBtn = back
    local function layoutPanes()
        local w = view:GetWidth() or 800
        local narrow = w < 640
        local picked = st.sel ~= nil or st.item ~= nil
        st.narrow = narrow
        detailHost:ClearAllPoints()
        if narrow then
            listHost:SetWidth(math.max(200, w - 18))
            listHost:SetShown(not picked)
            detailHost:SetPoint("TOPLEFT", rule, "BOTTOMLEFT", 0, -10)
            detailHost:SetPoint("BOTTOMRIGHT", -18, 0)
            detailHost:SetShown(picked)
            back:SetShown(picked)
            if view.detScroll then view.detScroll:SetPoint("BOTTOMRIGHT", -20, 40) end
        else
            if view.detScroll then view.detScroll:SetPoint("BOTTOMRIGHT", -20, 12) end
            listHost:SetWidth(math.max(340, math.floor(w * 0.55)))
            listHost:Show()
            detailHost:SetPoint("TOPLEFT", listHost, "TOPRIGHT", 14, 0)
            detailHost:SetPoint("BOTTOMRIGHT", -18, 0)
            detailHost:Show()
            back:Hide()
        end
    end
    view.layoutPanes = layoutPanes
    view:HookScript("OnSizeChanged", layoutPanes)
    listHost:SetWidth(440)

    -- click a column heading to sort by it, click it again to flip the order (like Merchant's Favor)
    local SORT_KEYS = { "skill", "name", "profit", "source" }
    local head
    local function paintHead()
        local any = false
        for i, k in ipairs(SORT_KEYS) do if k == st.sort then head:Paint(i, st.desc) any = true end end
        if not any then head:Paint(0, st.desc) end
        if head.crafters then head.crafters:Paint() end
    end
    head = Addon.ProfSortHeader(listHost, { "Skill", "Recipe", "Profit", Addon.TrAs("From", "source") }, function(i)
        if st.sort == SORT_KEYS[i] then st.desc = not st.desc else st.sort, st.desc = SORT_KEYS[i], SORT_KEYS[i] == "profit" end
        paintHead()
        view.refresh()
    end)
    head:SetPoint("TOPRIGHT", listHost, "TOPRIGHT", -10, 0)
    -- what Profit counts
    head.btns[3]:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(Addon.TrText("Profit"), 1, 1, 1)
        GameTooltip:AddLine(Addon.TrText("What it sells for, less the cost of its materials. Auction prices have the auction house's 5% cut taken off already. Where a vendor pays more, the vendor price is used."), 0.85, 0.87, 0.9, true)
        GameTooltip:Show()
    end)
    head.btns[3]:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- over the guild count beside each recipe: sorts by how many can make it
    do
        local b = CreateFrame("Button", nil, head)
        b:SetHeight(24)
        b:SetPoint("RIGHT", head.btns[3], "LEFT", -4, 0)
        b.hl = K.solid(b:CreateTexture(nil, "ARTWORK"), "white", 0.05)
        b.hl:SetAllPoints()
        b.hl:Hide()
        b.arrow = K.Glyph(b, "icon-chevron-down", 10, "dim")
        b.arrow:SetPoint("RIGHT", -4, 0)
        b.text = K.T(b, 10, "dim", "RIGHT", true)
        b.text:SetText("Crafters")
        b.text:SetPoint("RIGHT", b.arrow, "LEFT", -4, 0)
        b:SetWidth(K.OwnWidth(b.text) + 26)
        function b:Paint()
            local on = st.sort == "crafters"
            self.text:SetColorName((on or self.hover) and "white" or "dim")
            self.arrow:SetTexture(K.TEX .. ((on and not st.desc) and "icon-chevron-up" or "icon-chevron-down"))
            self.arrow:SetColorName(on and "accent" or (self.hover and "white" or "dim"))
            self.arrow:SetShown(on or self.hover or false)
            self.hl:SetShown(self.hover and true or false)
        end
        b:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
        b:SetScript("OnLeave", function(self) self.hover = nil self:Paint() end)
        b:SetScript("OnClick", function()
            if st.sort == "crafters" then st.desc = not st.desc else st.sort, st.desc = "crafters", true end
            paintHead()
            view.refresh()
        end)
        b:SetFrameLevel(head.btns[2]:GetFrameLevel() + 3)
        b:Hide()
        head.crafters = b
    end
    head.btns[1].text:ClearAllPoints()
    head.btns[1].text:SetPoint("LEFT", 2, 0)
    local recipeB = head.btns[2]
    recipeB.text:ClearAllPoints()
    recipeB.text:SetPoint("LEFT", 4, 0)
    recipeB.arrow:ClearAllPoints()
    recipeB.arrow:SetPoint("LEFT", recipeB.text, "RIGHT", 5, 0)
    -- the From column is as wide as its widest word (and the tick for a recipe you know)
    local fromW = 56
    local function placeHead(w)
        w = w or listHost:GetWidth() or 440
        fromW = 56
        for _, word in ipairs({ "Trainer", "Recipe", Addon.TrAs("Start", "place"), "Vendor", "Quest", "Object", "Drop", "Pickpocket", "Fishing", "World drop", "Auction" }) do fromW = math.max(fromW, K.TextWidth(word, 11) + 30) end
        head:Place(1, 14, 62)
        local nameX = math.max(62, 28 + K.TextWidth("Skill", 11))
        head:Place(2, nameX, math.max(120, w - 80 - nameX - fromW))
        if head.crafters and head.crafters:IsShown() then head.btns[2]:SetPoint("BOTTOMRIGHT", head.crafters, "BOTTOMLEFT", -4, 0) end
        head:Place(3, math.max(120, w - 142 - fromW), w - 30 - fromW)
        head:Place(4, w - 30 - fromW, w - 16)
    end
    listHost:HookScript("OnSizeChanged", function(_, w) placeHead(w) end)
    placeHead()
    paintHead()
    local list = Lines(listHost, kit)
    list.scroll:SetPoint("TOPLEFT", 0, -28)
    list.scroll:SetPoint("BOTTOMRIGHT", -10, 0)
    local det = Lines(detailHost, kit)
    det.scroll:SetPoint("TOPLEFT", 12, -12)
    det.scroll:SetPoint("BOTTOMRIGHT", -20, 12)
    det.size, det.rowH = 11, 26
    view.detScroll = det.scroll

    local function fact(label, value)
        return det:Line(nil, label, value, { wrap = true })
    end
    local function missedNote(e)
        if not (e and e.atLeast) then return nil end
        return e.before and Addon.Tr("Last scan missed some auctions: %d confirmed up, %d the time before."):format(e.n or 0, e.before) or Addon.Tr("Last scan missed some auctions: %d confirmed up."):format(e.n or 0)
    end
    local figures = browseFigures(det)
    local otherFigures = {}
    local showDetail
    local quantity = craftQuantity(det, function(count)
        if not (st.sel or st.item) or not count or count == st.quantity then return end
        st.quantity = math.max(1, math.min(999, math.floor(count)))
        showDetail()
    end)
    local function price(v, rough)
        if not v then return DIM .. "Unknown|r" end
        return (rough and (DIM .. "~|r") or "") .. Addon.Money(v, 12, true, false, true)
    end
    local function change(v, rough)
        if not v then return DIM .. "Unknown|r" end
        local sign = v < 0 and "|cffff7d73-" or v > 0 and "|cff66dd77+" or "|cffffffff"
        return (rough and (DIM .. "~|r") or "") .. sign .. Addon.Money(math.abs(v), 12, false, false, true) .. "|r"
    end

    -- Totals cover every item made in the batch. Stock only reduces the shopping bill.
    local function craftBreakdown(rec, qty, bar, adjustable)
        local rg = rec.rg or {}
        local cost, missing, guessed = 0, (rec.unresolved or #rg == 0) and 1 or 0, false
        local enough, stocked, buy, noPrice, estimate = nil, 0, 0, rec.unresolved, false
        local haveW, costW = K.TextWidth("Have / need", 11) + 2, 58
        local materials = {}
        for i = 1, #rg, 2 do
            local id, each = rg[i], rg[i + 1]
            local need = each * qty
            local have = haveCount(id)
            local shortage = math.max(0, need - have)
            local can = math.floor(have / math.max(1, each))
            if not enough or can < enough then enough = can end
            local v, kind = PG.Price(id)
            if v then cost = cost + each * v else missing = missing + 1 end
            if kind == "guess" then guessed = true end
            if shortage == 0 then
                stocked = stocked + 1
            elseif not v then
                noPrice = true
            else
                buy = buy + shortage * v
                if kind == "guess" then estimate = true end
            end
            local counts = shortage == 0 and ("|cff66dd77" .. have .. " / " .. need .. "|r") or haveNeed(id, need, have)
            local total = v and price(v * need, kind == "guess") or (DIM .. "No price|r")
            local source = kind == "vendor" and "Vendor" or kind == "guess" and "Estimate" or nil
            local unit = v and (price(v, need > 1 and Addon.RoundCopper(v) ~= v) .. " each") or nil
            if unit and source then unit = unit .. "   ·   " .. source end
            haveW = math.max(haveW, K.TextWidth(counts, 11) + 2)
            costW = math.max(costW, K.TextWidth(total, 11) + 2)
            materials[#materials + 1] = { id = id, counts = counts, total = total, unit = unit, short = shortage }
        end
        if adjustable and #materials > 0 then quantity:Paint(qty, not rec.unresolved and enough or 0) end
        local sells, via, unit, source = PG.Sells(rec, true)
        local yield = (rec.c or 1) * qty
        local sale = sells and sells * qty
        local spend = missing == 0 and cost * qty or nil
        local net = sale and spend and sale - spend
        local rough = via == "ah" and source and source ~= "buyout"
        local bill = price(not noPrice and buy or nil, estimate)
        local stats = { { "Craft cost", price(spend, guessed) } }
        if rec.i then
            if via == "ah" and unit then
                stats[#stats + 1] = { rough and "Est. sale" or "Sell price", price(unit * yield) }
            end
            stats[#stats + 1] = { via == "vendor" and "Vendor sale" or "After 5% AH cut", price(sale, rough) }
            stats[#stats + 1] = { net and net < 0 and "Loss" or "Profit", change(net, guessed or rough) }
        elseif #materials > 0 then
            stats[2] = { "Still to buy", bill }
        end
        if rec.i or #materials > 0 then bar:Paint(stats) end
        if via == "ah" and unit and (yield > 1 or rough) then
            local label = source == "tsm" and "TSM market" or source == "auctionator" and "Auctionator"
                or source == "last" and "Last buyout" or rough and "Estimate" or "Lowest buyout"
            fact(Addon.Tr("%s each"):format(Addon.Tr(label)), price(unit))
        end
        local complete = stocked == #materials and not rec.unresolved
        local sub = #materials > 0 and (complete and "|cff66dd77In stock|r" or ("In stock  " .. stocked .. " / " .. #materials)) or nil
        local heading = det:Head("Materials", 6, sub)
        local stacked = det.body:GetWidth() < haveW + costW + 187
        if #materials > 0 then
            det:Progress(heading, stocked / #materials)
            if not stacked then
                det:Line(nil, DIM .. "Item|r", DIM .. "Total|r", { h = 22, band = false, size = 10,
                    mid = DIM .. "Have / need|r", midW = haveW, midSize = 10, rightW = costW, rightSize = 10 })
            end
        end
        for _, mat in ipairs(materials) do
            det:Line(PG.ItemIcon(mat.id, rec.slug or st.slug), PG.ItemText(mat.id), mat.total, {
                item = mat.id, stockRow = true, wrap = true, h = 36, mid = (stacked and (DIM .. "Have |r") or "") .. mat.counts, midW = haveW, rightW = costW,
                sub = mat.unit, tight = true, iconSize = 22, itemNote = mat.short > 0 and ("Short by " .. mat.short) or nil })
        end
        if rec.i and #materials > 0 and not complete then fact("Still to buy", bill) end
        local rate, floor, history = Addon.Recipes.CraftReturns(rec.i, yield, spend, net, via)
        if floor then
            det:Head("Crafting", 6)
            fact("AH break-even per item", price(floor, guessed or Addon.RoundCopper(floor) ~= floor))
            if rate then
                local tint = rate > 0 and "|cff66dd77" or rate < 0 and "|cffff6666" or DIM
                fact("Return on cost", tint .. ((guessed or rough) and "~" or "") .. ("%.1f%%|r"):format(rate))
            end
            if history then fact("Profit at average price", change(history, guessed)) end
        end
        if #materials == 0 or rec.unresolved then det:Text(DIM .. "Material list incomplete.|r") end
        return cost, missing, guessed
    end

    -- Auction matches can have recipes outside the profession selected on the left.
    local function showItem(id)
        local e = AH.Store().items[id]
        local known = D.items and D.items[id]
        local makers = PG.MakersOf(id)
        local single = #makers == 1 and makers[1]
        local function craftLabel(rec, qty)
            local prof = PG.Prof(rec.slug)
            local name = prof and prof.name or "Crafting"
            local skill = rec.k and rec.k[1]
            return name .. (skill and (" |cffffffff" .. skill .. "|r") or "") .. "   ·   Makes |cffffffff" .. (rec.c or 1) * qty .. "|r"
        end
        local title = (known or not (e and e.name)) and PG.ItemText(id) or ("|cffffffff" .. e.name .. "|r")
        local note = single and craftLabel(single, st.quantity) or (#makers > 1 and (#makers .. " recipes") or nil)
        det:Line(PG.ItemIcon(id, single and single.slug or st.slug), title, nil, {
            item = id, itemNote = missedNote(e), h = 52, iconSize = 36, size = 15, wrap = true, fitDetail = true, band = false, sub = note })
        for i, rec in ipairs(makers) do
            local bar = figures
            if i > 1 then
                otherFigures[i] = otherFigures[i] or browseFigures(det)
                bar = otherFigures[i]
            end
            if not single then
                det:Line(PG.PROF_ICON[rec.slug], rec.n or PG.ItemName(id), nil, {
                    sub = craftLabel(rec, 1), spell = rec.s, h = 44, iconSize = 24, size = 12, wrap = true, fitDetail = true, band = false })
            end
            craftBreakdown(rec, single and st.quantity or 1, bar, single)
        end
        det:Head("Auction house", nil, e and AH.Seen(e))
        if e then
            fact(e.atr and "Auctionator price" or e.n == 0 and "Last buyout" or "Lowest buyout", price(e.min))
            local avg = AH.Average(id)
            fact("7-day average", price(avg))
            local up = AH.CountText and AH.CountText(id)
            if up then fact("On the auction house", up) end
            local missed = missedNote(e)
            if missed then det:Text(DIM .. missed .. "|r", nil, 10) end
        else
            det:Text(DIM .. "No auction price yet.|r")
        end
        local vendor = AH.VendorSell and AH.VendorSell(id)
        if vendor then fact("Vendor price", price(vendor)) end
        local Adv = Addon.ProfAdvice
        local held = Adv and Adv.Held and Adv.Held(id)
        if held then
            det:Head("In your bags", nil, "x" .. held.count)
            local adv = Adv.For(id, held.link, held.count, held.bound)
            if adv then
                fact("Advice", Adv.Short(adv))
                if adv.why and adv.why ~= "" then det:Text(DIM .. adv.why .. "|r", nil, 10) end
            else
                det:Text(DIM .. "No advice for this.|r", nil, 10)
            end
        end
        local makes, uses = {}, {}
        for _, rec in ipairs(PG.BrowseRecipes(st.slug)) do
            if rec.i == id then makes[#makes + 1] = rec end
            local rg = rec.rg or {}
            for k = 1, #rg, 2 do if rg[k] == id then uses[#uses + 1] = rec break end end
        end
        local function recipeLines(label, list)
            if #list == 0 then return end
            det:Head(label)
            for k = 1, math.min(#list, 8) do
                local rec = list[k]
                det:Line(PG.ItemIcon(rec.i, st.slug), rec.n or "?", rec.k and rec.k[1] and tostring(rec.k[1]) or "", { h = 24, wrap = true,
                    onClick = function() st.sel, st.item = rec, nil view.refresh() end })
            end
            if #list > 8 then det:Text(DIM .. "and " .. (#list - 8) .. " more|r", nil, 10) end
        end
        recipeLines("Made by", makes)
        recipeLines("Used in", uses)
        det:Done()
    end


    showDetail = function()
        local rec = st.sel
        st.stockStale = nil
        if rec ~= st.batchFor or st.item ~= st.priceFor then
            st.batchFor, st.priceFor, st.quantity = rec, st.item, 1
            det.scroll:SetVerticalScroll(0)
        end
        if detailHost:IsShown() then
            local wanted = math.max(10, detailHost:GetWidth() - 32)
            if det.body:GetWidth() ~= wanted then det.body:SetWidth(wanted) end
        end
        quantity:Hide()
        figures:Hide()
        for _, bar in pairs(otherFigures) do bar:Hide() end
        det:Clear()
        if not rec and st.item and AH and AH.Store then
            showItem(st.item)
            return
        end
        if not rec then
            -- nothing picked: the profession at a glance
            local prof = PG.Prof(st.slug)
            local rank, max = PG.Skill(st.slug)
            local name = prof and prof.name or "Profession"
            local recs = PG.BrowseRecipes(st.slug)
            local progress = rank and ("Skill  |cffffffff" .. rank .. "|r / " .. (max or PG.Cap(st.slug))) or "Not learnt"
            det:Line(PG.PROF_ICON[st.slug] or 134400, "|cffffffff" .. name .. "|r", nil,
                { h = 54, iconSize = 36, size = 15, sub = progress, wrap = true, band = false })
            if #recs > 0 then
                local known, haveKnown = PG.Known(st.slug)
                local nKnown, trained, bought = 0, 0, 0
                for _, r in ipairs(recs) do
                    if known[r.n] then nKnown = nKnown + 1 end
                    if r.m == "t" then trained = trained + 1 elseif r.m == "b" then bought = bought + 1 end
                end
                figures:Paint({ { "Recipes", tostring(#recs) }, { "Trainer", "|cff6fb7ff" .. trained .. "|r" },
                    { "Recipe items", "|cffc69bff" .. bought .. "|r" } })
                if haveKnown then
                    local title = det:Head("Learnt", 8, nKnown .. " / " .. #recs)
                    det:Progress(title, nKnown / #recs)
                    if nKnown < #recs then
                        det:Line(nil, "Still to learn", tostring(#recs - nKnown), { h = 30, wrap = true, onClick = function()
                            st.filter = 2
                            seg:SetValue(2)
                            view.refresh()
                        end })
                    end
                end
                if not rank then
                    local added = 0
                    for _, r in ipairs(recs) do
                        if r.m == "a" and r.n and (not r.k or (r.k[1] or 1) <= 1) then
                            if added == 0 then det:Head("Starting recipes") end
                            local rec = r
                            local p, missing, guessed = PG.CraftCost(rec)
                            local price = missing == 0 and ((guessed and "~" or "") .. money(p)) or ""
                            det:Line(PG.ItemIcon(rec.i, st.slug), rec.i and PG.ItemText(rec.i) or rec.n, price, {
                                item = rec.i, spell = not rec.i and rec.s or nil, wrap = true, iconSize = 22, h = 34,
                                onClick = function() st.sel, st.item = rec, nil view.refresh() end })
                            added = added + 1
                            if added == 4 then break end
                        end
                    end
                end
                if rank and PG.BestNow then
                    local best, counts, haveList = PG.BestNow(st.slug, rank)
                    local b = best[1]
                    if b and b.per then
                        det:Head("Cheapest skill point")
                        det:Line(PG.ItemIcon(b.rec.i, st.slug), "|cffffffff" .. b.rec.n .. "|r", (b.guessed and (DIM .. "~|r") or "") .. (b.per < 0 and ("|cff66dd77+|r" .. money(-b.per)) or money(b.per)), {
                            item = b.rec.i, spell = (not b.rec.i) and b.rec.s or nil, wrap = true, size = 12, iconSize = 26,
                            sub = DIM .. Addon.Tr("%d%% chance"):format(math.floor(b.chance * 100 + 0.5)) .. ((not b.known and b.rec.m == "t") and " · " .. Addon.Tr("from a trainer") or "") .. "|r",
                            onClick = function() st.sel, st.item = b.rec, nil view.refresh() end })
                    end
                    if haveList then
                        det:Head("Difficulty", nil, "Skill " .. rank)
                        for _, c in ipairs({ "orange", "yellow", "green", "grey" }) do
                            fact(PG.COLORS[c] .. c:sub(1, 1):upper() .. c:sub(2) .. "|r", tostring(counts[c]))
                        end
                    end
                end
            end
            if not rank then
                det:Head("Apprentice trainers")
                trainerLine(det, st.slug, 75, nil, 3)
            end
            det:Done()
            return
        end
        local skill = PG.Skill(st.slug)
        local known, haveKnown = PG.Known(st.slug)
        local qty = st.quantity or 1
        local prof = PG.Prof(st.slug)
        local need = rec.k and rec.k[1]
        local status = known[rec.n] and "|cff66dd77Learnt|r" or ((haveKnown or not skill) and "Not learnt" or "Not checked")
        local req = prof and prof.name or "Skill"
        if need then req = req .. " |cffffffff" .. need .. "|r" end
        local yield = rec.i and (rec.c or 1) * qty
        local output = yield and yield > 1 and ("   ·   |cffffffff" .. yield .. "|r items") or ""
        det:Line(PG.ItemIcon(rec.i, st.slug), rec.i and PG.ItemText(rec.i) or rec.n, nil, {
            item = rec.i, spell = not rec.i and rec.s or nil, sub = req .. "   ·   " .. status .. output,
            h = 52, iconSize = 36, size = 15, wrap = true, fitDetail = true, band = false })
        local bands = PG.Bands(rec)
        if #bands > 1 then det:Bands(bands, skill) end

        local cost, missing, guessed = craftBreakdown(rec, qty, figures, true)
        det:Head("Recipe source")
        det:Text(rec.m == "a" and (Addon.Tr("Included when you learn %s"):format(prof and prof.name or Addon.Tr("the profession"))) or PG.LearnText(rec))
        if rec.m == "t" or rec.m == "a" then
            trainerLine(det, st.slug, PG.Bracket(rec.k and rec.k[1] or 1), "|cffffffffProfession trainer|r", 1, rec.s)
        end
        local lines, who, kinds = PG.Sources(rec)
        kinds = kinds or {}
        -- one row per source: who and where, its price or drop chance on the right, cheapest vendor first
        local order = {}
        for i in ipairs(lines) do order[#order + 1] = i end
        local function rank(i)
            local k = kinds[i]
            if not k then return 5, 0 end
            if k.kind == "vendor" then return 1, k.price or 1e9 end
            if k.kind == "quest" then return 2, 0 end
            if k.kind == "drop" then return 3, -(k.chance or 0) end
            return 4, 0
        end
        table.sort(order, function(a, b)
            local ra, va = rank(a)
            local rb, vb = rank(b)
            if ra ~= rb then return ra < rb end
            if va ~= vb then return va < vb end
            return a < b
        end)
        local SRCW = { vendor = "Vendor", drop = "Drop", quest = "Quest", object = "Object", fishing = "Fishing", pickpocket = "Pickpocket" }
        for n, i in ipairs(order) do
            local k = kinds[i]
            if k then
                local subBits = { SRCW[k.kind] or k.kind }
                if k.zone then subBits[#subBits + 1] = k.zone end
                if k.limited then subBits[#subBits + 1] = "limited stock" end
                if k.rep then subBits[#subBits + 1] = Addon.Tr("at %s"):format(Addon.Tr(k.rep:match("^%a+") or k.rep)) end
                if k.cost then subBits[#subBits + 1] = k.cost end
                local right = (k.kind == "vendor" and k.price) and money(k.price)
                    or (k.kind == "drop" and k.chance) and (DIM .. (k.chance >= 10 and ("%.0f%%"):format(k.chance) or ("%.2g%%"):format(k.chance)) .. "|r") or ""
                local line = det:Line(nil, "|cffffffff" .. (k.name or "?") .. "|r", right, { spot = who[i] or nil, pinSpace = true,
                    sub = DIM .. table.concat(subBits, " · ") .. "|r", band = false, h = 42, wrap = true })
                if n == 1 and k.kind == "vendor" and line.edge then line.edge:Show() end
            else
                det:Line(nil, lines[i], "", { band = false, h = 24, wrap = true })
            end
        end
        if rec.m == "b" and rec.b and AH then
            local p = AH.Price(rec.b)
            if p then det:Line(nil, "|cffffffffAuction house|r", money(p), { band = false, h = 24, rightW = 70, pinSpace = true }) end
        end

        -- your other characters with this profession: who knows it, who could learn it
        local Adv = Addon.ProfAdvice
        if Adv and Adv.Context and rec.n then
            local need = rec.k and rec.k[1] or 1
            local first = true
            for _, ch in ipairs(Adv.Context().chars) do
                local p = ch.profs[st.slug]
                if p and not ch.me then
                    local state
                    if p.known[rec.n] or (rec.s and p.known[rec.s]) then state = "|cff66dd77Knows it|r"
                    elseif type(p.rank) == "number" and p.rank >= need then state = "|cffffd27aCan learn it|r"
                    else state = DIM .. "From skill " .. need .. "|r" end
                    if first then det:Head("Your other characters") first = false end
                    det:Line(nil, Addon.Recipes.ClassText(ch.name, ch.class), state, { band = false, h = 20, wrap = true })
                end
            end
        end

        local GRx = Addon.GuildRecipes
        local crafters = GRx and GRx.CraftersOf and GRx.CraftersOf(rec)
        if crafters and #crafters > 0 then
            det:Head("Guild crafters")
            local sorted = GRx.Sorted(crafters)
            -- six still fit; past that, a click shows them all
            local limit = (#sorted <= 6 or st.allCrafters) and #sorted or 5
            for i = 1, limit do
                local s = sorted[i]
                det:Line(nil, GRx.CrafterName(s) .. ((s.c.main and not s.c.mine) and ("  " .. DIM .. s.c.main .. "|r") or ""), s.c.rank and (DIM .. Addon.Tr("Skill") .. "|r " .. s.c.rank) or "", { band = false, h = 20, wrap = true,
                    -- only worth a line when it isn't what the dot already says
                    tip = s.state == "via" and (s.c.mine and "One of your characters" or ((s.c.main or "Their owner") .. " is online")) or nil, tipAlways = true })
            end
            if limit < #sorted then
                det:Line(nil, "|cffff9640Show all " .. #sorted .. "|r", "", { band = false, h = 20,
                    onClick = function() st.allCrafters = true showDetail() end })
            elseif st.allCrafters and #sorted > 6 then
                det:Line(nil, "|cffff9640Show fewer|r", "", { band = false, h = 20,
                    onClick = function() st.allCrafters = nil showDetail() end })
            end
        end

        -- what a skill point costs in materials at your skill
        local chance = skill and PG.Chance(rec, skill) or 0
        if chance > 0 then
            det:Head("Skill gain", nil, "Skill " .. skill)
            fact("Chance per craft", math.floor(chance * 100 + 0.5) .. "%")
            if missing == 0 then fact("Cost per skill point", (chance < 1 and (DIM .. "about|r ") or "") .. money(cost / chance) .. (guessed and (DIM .. " est.|r") or "")) end
        end
        det:Done()
    end

    -- Picking a recipe only moves the highlight and repaints the detail beside it; the list itself
    -- (hundreds of rows, each with a profit worked out) is left as it is.
    local rowFor, turn = {}, 0
    local function mark(line, on)
        if not line.tint and on then
            line.tint = K.solid(line:CreateTexture(nil, "BACKGROUND", nil, -1), "accent", 0.16)
            line.tint:SetAllPoints()
        end
        if line.tint then line.tint:SetShown(on) end
        if line.edge then line.edge:SetShown(on) end
    end
    local function pickRecipe(rec)
        if st.sel ~= rec then st.allCrafters = nil end
        local old, new = st.sel and rowFor[st.sel], rowFor[rec]
        if st.item or st.narrow or not new or (st.sel and not old) then
            st.sel, st.item = rec, nil
            view.refresh()
            return
        end
        st.sel = old ~= new and rec or nil
        if old then mark(old, false) end
        if st.sel then mark(new, true) end
        showDetail()
        local mem = lastPicks()
        mem.browseSel, mem.browseItem = st.sel and (rec.s or rec.n) or nil, nil
    end

    view.refresh = function()
        pick:Paint()
        paintTrainers()
        layoutPanes()
        st.lastWidth = view:GetWidth()
        list.body:SetWidth(math.max(10, listHost:GetWidth() - 10))
        placeHead()
        local skill = PG.Skill(st.slug)
        local known, haveList = PG.Known(st.slug)
        local q = st.query
        local recs = PG.BrowseRecipes(st.slug)
        pick.needsRecipes = skill and skill > 0 and not haveList and #recs > 0
        if not pick.needsRecipes then K.DropTip(pick) end
        local shown, nKnown = 0, 0
        list:Clear()
        wipe(rowFor)
        if view.paintFilter then view.paintFilter() end
        local profitOf, profitGuess = {}, {}
        local function profit(rec)
            local v = profitOf[rec]
            if v == nil then
                local sells, via, _, source = PG.Sells(rec, true)
                local cost, missing, guessed = PG.CraftCost(rec)
                v = (sells and missing == 0) and (sells - cost) or false
                profitOf[rec] = v
                profitGuess[rec] = (guessed or (via == "ah" and source ~= "buyout")) and true or nil
            end
            return v or nil, profitGuess[rec]
        end
        local GRx = Addon.GuildRecipes
        local guildOn = GRx and GRx.CraftersOf and GRx.AnyCrafters() or false
        -- the heading needs room beside RECIPE; on a narrow list the counts speak for themselves
        head.crafters:SetShown(guildOn and (listHost:GetWidth() or 440) >= 470 or false)
        placeHead()
        if st.sort == "crafters" and not guildOn then st.sort, st.desc = "skill", false paintHead() end
        local ordered = recs
        if st.sort ~= "skill" or st.desc then
            ordered = {}
            for i, rec in ipairs(recs) do ordered[i] = rec end
            local SRC_ORDER = { start = 1, trainer = 2, vendor = 3, quest = 4, object = 5, drop = 6, pickpocket = 7, fishing = 8, world = 9, ah = 10, recipe = 11 }
            local pos = {}
            for i, rec in ipairs(recs) do pos[rec] = i end
            local function q(rec) return rec.i and PG.ItemQuality(rec.i) or 1 end
            local counts = {}
            local function crafterCount(rec)
                local n = counts[rec]
                if not n then
                    local l = guildOn and GRx.CraftersOf(rec)
                    n = l and #l or 0
                    counts[rec] = n
                end
                return n
            end
            -- the picked column decides; its direction follows the arrow; rows with no value go last
            local function key(rec)
                if st.sort == "profit" then return profit(rec)
                elseif st.sort == "name" then return rec.n or ""
                elseif st.sort == "rarity" then return q(rec)
                elseif st.sort == "crafters" then return crafterCount(rec)
                elseif st.sort == "source" then return SRC_ORDER[select(2, PG.SourceWord(rec))] or 99
                end
                return rec.k and rec.k[1] or nil
            end
            local keys = {}
            for _, rec in ipairs(ordered) do keys[rec] = key(rec) end
            table.sort(ordered, function(a, b)
                local x, y = keys[a], keys[b]
                if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
                if x ~= nil and x ~= y then
                    if st.desc then return x > y else return x < y end
                end
                return pos[a] < pos[b]
            end)
        end
        -- The search also looks up auction prices: any priced item whose name matches. They go under
        -- the recipes when the search names a recipe, and above them when it only names an item
        -- (a material, say), so a price is never buried under every recipe that uses the thing.
        local priced = 0
        -- what crafting it would earn: what it sells for less its materials, by the best recipe that makes it
        local function craftProfit(id)
            local best, bestGuess
            for _, rec in ipairs(PG.MakersOf(id)) do
                local value, guessed = profit(rec)
                if value and (not best or value > best) then best, bestGuess = value, guessed end
            end
            return best, bestGuess
        end
        local function addPrices()
            if not (AH and AH.Store and #q >= 2) then return end
            local hits = AH.Search(q)
            table.sort(hits, function(a, b) return a.e.name < b.e.name end)
            priced = #hits
            if priced > 0 then
                list:Head(K.PickFit((listHost:GetWidth() or 440) - 24, 12, "Auction prices  " .. DIM .. "profit if crafted, else unit price|r", "Auction prices"))
                local seenW = 0
                for k = 1, math.min(priced, 30) do seenW = math.max(seenW, K.TextWidth(AH.Seen(hits[k].e), 11)) end
                for k = 1, math.min(priced, 30) do
                    local h = hits[k]
                    -- a crafted item shows what crafting it earns; anything else shows its lowest buyout
                    local p, guess = craftProfit(h.id)
                    local mid = p and ((guess and (DIM .. "~|r") or "") .. (p >= 0 and "|cff66dd77+" or "|cffff6666-") .. "|r" .. money(math.abs(p)))
                        or (DIM .. money(h.e.min) .. "|r")
                    local line = list:Line(PG.ItemIcon(h.id, st.slug), h.e.name, DIM .. AH.Seen(h.e) .. "|r", {
                        wrap = true, rightSize = 10, rightW = math.max(fromW, seenW), midW = 96, mid = mid, item = h.id, itemNote = missedNote(h.e),
                        onClick = function(button)
                            if button == "LeftButton" and IsModifiedClick and IsModifiedClick("CHATLINK") then return end
                            st.sel, st.item = nil, h.id
                            view.refresh()
                        end,
                    })
                    if st.item == h.id and not st.sel then mark(line, true) end
                end
                if priced > 30 then list:Text(DIM .. Addon.Tr("Showing 30 of %d. Type more to narrow it down."):format(priced) .. "|r") end
            end
        end
        local pricesFirst = false
        if #q >= 2 then
            pricesFirst = true
            for _, rec in ipairs(recs) do
                if (rec.n or ""):lower():find(q, 1, true) then pricesFirst = false break end
            end
        end
        if pricesFirst then addPrices() end
        local rows = {}
        for _, rec in ipairs(ordered) do
            local isKnown = known[rec.n] == true
            if isKnown then nKnown = nKnown + 1 end
            local pass = (st.filter == 1) or (st.filter == 2 and not isKnown) or (st.filter == 3 and isKnown)
            if pass and st.source and rec.m ~= st.source then pass = false end
            if pass and st.quality and (rec.i and PG.ItemQuality(rec.i) or 1) ~= st.quality then pass = false end
            -- no known skill level: left out whenever a level is asked for
            if pass and not (rec.k and rec.k[1]) and (st.lvlLo or st.lvlHi or st.range) then pass = false end
            if pass and (st.lvlLo or st.lvlHi) then
                local l = rec.k and rec.k[1] or 0
                pass = l >= (st.lvlLo or 0) and l <= (st.lvlHi or 999)
            end
            if pass and st.range then
                local lo, hi = rangeOf(st.range)
                local l = rec.k and rec.k[1] or 0
                pass = l >= lo and l <= hi
            end
            if pass and #q >= 2 then
                pass = (rec.n or ""):lower():find(q, 1, true) ~= nil
                if not pass then
                    local rg = rec.rg or {}
                    for i = 1, #rg, 2 do if PG.ItemName(rg[i]):lower():find(q, 1, true) then pass = true break end end
                end
            end
            if pass then rows[#rows + 1] = rec end
        end
        shown = #rows
        if pricesFirst and priced > 0 and shown > 0 then list:Head("Recipes") end
        local function draw(rec)
            local isKnown = known[rec.n] == true
            local difficulty = skill and PG.Color(rec, skill)
            local col = difficulty == "grey" and DIM or (skill and PG.COLORS[difficulty or "red"] or "|cffffffff")
            local lvl = rec.k and rec.k[1] and (col .. rec.k[1] .. "|r") or (DIM .. "-|r")
            local word = PG.SourceWord(rec)
            local tag = rec.m == "t" and ("|cff6fb7ff" .. word .. "|r") or rec.m == "a" and ("|cff66dd77" .. word .. "|r") or ("|cffc9ccd2" .. word .. "|r")
            local qc = type(ITEM_QUALITY_COLORS) == "table" and ITEM_QUALITY_COLORS[rec.i and PG.ItemQuality(rec.i) or 1]
            local qhex = type(qc) == "table" and type(qc.hex) == "string" and qc.hex or "|cffffffff"
            local line = list:Line(PG.ItemIcon(rec.i, st.slug), qhex .. (rec.n or "?") .. "|r",
                (isKnown and K.InlineTick(12) .. " " or "") .. tag, {
                    recipeRow = true, size = 11, lead = lvl, leadW = 26, wrap = true, iconSize = 20,
                    rightSize = 10, rightW = fromW, midW = 82, h = 32,
                    item = rec.i, tip = (not rec.i) and rec.n or nil,
                    crafters = guildOn and GRx.CraftersOf(rec) or nil, rec = rec,
                    mid = (function()
                        local p, guess = profit(rec)
                        if not p then return DIM .. "-|r" end
                        -- a material priced from a guess: marked as rough
                        return (guess and (DIM .. "~|r") or "") .. (p >= 0 and "|cff66dd77+" or "|cffff6666-") .. "|r" .. money(math.abs(p))
                    end)(),
                    onClick = function() pickRecipe(rec) end,
                })
            rowFor[rec] = line
            if st.sel == rec then mark(line, true) end
        end
        local function finish()
            if #recs == 0 then
                list:Text(DIM .. (PG.GATHERING[st.slug] and "A gathering profession: no recipes. See the Levelling tab for its trainers." or "No recipes.") .. "|r")
            end
            if not pricesFirst then addPrices() end
            if #q >= 2 and shown == 0 and priced == 0 and #recs > 0 then
                list:Text(DIM .. "No recipe or priced item matches.|r")
            end
            list:Done()
        end
        local at, held = 0, list.body:GetHeight() or 0
        local needed = (list.scroll:GetVerticalScroll() or 0) + (list.scroll:GetHeight() or 600) + 100
        turn = turn + 1
        local mine = turn
        local function slice(last)
            while at < #rows and (at < last or list.y < needed) do
                at = at + 1
                draw(rows[at])
            end
            if at == #rows then finish() return end
            list:Done()
            list.body:SetHeight(math.max(list.body:GetHeight(), held))
            C_Timer.After(0, function() if mine == turn then slice(at + 40) end end)
        end
        slice(24)
        showDetail()
    end
    if Addon.Recipes then Addon.Recipes.OnChange(function() if view:IsVisible() then view.refresh() else view.markDirty() end end) end
    if Addon.Guild and Addon.Guild.OnChange then Addon.Guild.OnChange(function() if view:IsVisible() then view.refresh() else view.markDirty() end end) end
    -- auction prices: while a scan runs changes arrive five times a second, so only the status is
    -- repainted then, once a second at most; the list follows when the scan is done
    if AH and AH.OnChange then
        local lastPaint = 0
        AH.OnChange(function()
            if not view:IsVisible() then view.markDirty() return end
            if AH.Scanning() then
                if GetTime() - lastPaint < 1 then return end
                lastPaint = GetTime()
                view.paintPrice()
            else
                view.refresh()
            end
        end)
    end
    -- Wrap the columns once the drag has settled rather than rebuilding on every pixel.
    local function reflow()
        st.reflow = nil
        if not view:IsVisible() or st.lastWidth == view:GetWidth() then return end
        if st.resizeAt ~= view:GetWidth() then
            st.resizeAt, st.reflow = view:GetWidth(), true
            C_Timer.After(0.12, reflow)
        else
            view.refresh()
        end
    end
    view:HookScript("OnSizeChanged", function()
        if st.reflow or not view:IsVisible() or st.lastWidth == view:GetWidth() then return end
        st.resizeAt, st.reflow = view:GetWidth(), true
        C_Timer.After(0.12, reflow)
    end)
    -- the recipe or item you had open and the filter come back after closing the window or a reload
    do
        local inner, restored = view.refresh, false
        view.refresh = function(...)
            local mem = lastPicks()
            if not restored then
                restored = true
                if mem.browseFilter and mem.browseFilter ~= st.filter then st.filter = mem.browseFilter seg:SetValue(st.filter) end
                if mem.browseFor == st.slug and not (st.sel or st.item) then
                    local key = mem.browseSel
                    if key then
                        for _, rec in ipairs(PG.BrowseRecipes(st.slug) or {}) do
                            if rec.s == key or (not rec.s and rec.n == key) then st.sel = rec break end
                        end
                    elseif mem.browseItem then
                        st.item = mem.browseItem
                    end
                end
            end
            local r = inner(...)
            mem.browseFor = st.slug
            mem.browseSel = st.sel and (st.sel.s or st.sel.n) or nil
            mem.browseItem = (not st.sel) and st.item or nil
            mem.browseFilter = st.filter
            return r
        end
    end
    showWhenChanged(view, "Professions: Browse")
    -- Update stock on the selected recipe without sorting the whole catalogue again.
    local stock = CreateFrame("Frame", nil, view)
    local function updateStock()
        stock.pending = nil
        stock:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if not (st.sel or st.item) or not view:IsVisible() then return end
        if InCombatLockdown() then stock:RegisterEvent("PLAYER_REGEN_ENABLED") return end
        showDetail()
    end
    stock:SetScript("OnEvent", function()
        if not (st.sel or st.item) or stock.pending then return end
        if InCombatLockdown() then stock:RegisterEvent("PLAYER_REGEN_ENABLED") return end
        stock.pending = true
        C_Timer.After(0.25, updateStock)
    end)
    view:HookScript("OnShow", function()
        stock:RegisterEvent("BAG_UPDATE_DELAYED")
        if (st.sel or st.item) and not stock.pending and st.stockStale then updateStock() end
    end)
    view:HookScript("OnHide", function() stock:UnregisterAllEvents() st.stockStale = true end)
    if view:IsVisible() then stock:RegisterEvent("BAG_UPDATE_DELAYED") end
end

local function costSummary(parent)
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("TOPLEFT")
    box:SetPoint("TOPRIGHT", -12, 0)
    box:SetHeight(84)
    K.Surface(box, "panel", 0.97, false)
    local title = K.T(box, 13, "accent", "LEFT", true)
    title:SetPoint("TOPLEFT", 16, -11)
    title:SetText("Total")
    local total = K.T(box, 14, "white", "RIGHT", true)
    local rule = K.solid(box:CreateTexture(nil, "ARTWORK"), "border", 0.75)
    K.PixelLine(rule)
    local fields = {}
    for i, name in ipairs({ "Materials", "Training", "Recipes" }) do
        local field = { label = K.T(box, 11, "dim", "LEFT", true), value = K.T(box, 12, "white", "LEFT", true) }
        field.label:SetText(name)
        if i > 1 then
            field.line = K.solid(box:CreateTexture(nil, "ARTWORK"), "border", 0.75)
            K.PixelLine(field.line, true)
        end
        fields[i] = field
    end
    local missing = K.T(box, 11, "dim", nil, true)
    local note = K.T(box, 11, "dim", nil, true)
    missing:SetWordWrap(true)
    note:SetWordWrap(true)
    local function extra(label, y)
        local text = label:GetText()
        if not text or text == "" then label:Hide() return y end
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", 16, -y - 6)
        label:SetPoint("RIGHT", -16, 0)
        label:Show()
        return y + 6 + math.max(14, math.ceil(label:GetStringHeight() or 0))
    end
    local function layout()
        local room = (box:GetWidth() or 0) - 32
        if room <= 0 then return end
        local y = 36
        total:ClearAllPoints()
        if title:GetStringWidth() + total:GetStringWidth() + 12 > room then
            total:SetPoint("TOPRIGHT", -16, -31)
            y = 58
        else
            total:SetPoint("RIGHT", box, "TOPRIGHT", -16, -18)
        end
        rule:ClearAllPoints()
        rule:SetPoint("TOPLEFT", 16, -y)
        rule:SetPoint("TOPRIGHT", -16, -y)
        rule:SetShown(not box.gathering)
        local col = (room + 24) / 3
        local rows = false
        for _, field in ipairs(fields) do
            if math.max(field.label:GetStringWidth(), field.value:GetStringWidth()) + 3 > col - 24 then rows = true end
        end
        for i, field in ipairs(fields) do
            local label, value = field.label, field.value
            label:SetShown(not box.gathering)
            value:SetShown(not box.gathering)
            if field.line then field.line:SetShown(not rows and not box.gathering) end
            if not box.gathering then
                label:ClearAllPoints()
                value:ClearAllPoints()
                if rows then
                    label:SetPoint("TOPLEFT", 16, -y - 8)
                    if label:GetStringWidth() + value:GetStringWidth() + 8 > room then
                        y = y + 16
                        value:SetPoint("TOPRIGHT", -16, -y - 8)
                    else
                        value:SetPoint("RIGHT", box, "TOPRIGHT", -16, -y - 15)
                    end
                    y = y + 20
                else
                    local x = 16 + math.floor((i - 1) * col + 0.5)
                    label:SetPoint("TOPLEFT", x, -y - 9)
                    value:SetPoint("TOPLEFT", x, -y - 25)
                    if field.line then
                        field.line:ClearAllPoints()
                        field.line:SetPoint("TOPLEFT", x - 12, -y - 10)
                        field.line:SetHeight(28)
                    end
                end
            end
        end
        if not box.gathering then y = y + (rows and 5 or 41) end
        y = extra(missing, y)
        y = extra(note, y)
        if box:GetHeight() ~= y + 10 then box:SetHeight(y + 10) end
    end
    function box:SetCosts(mats, training, plans, unpriced, info)
        self.gathering = not mats
        if mats then
            total:SetText(Addon.Money(mats + training + plans, 11, false, false, true))
            fields[1].value:SetText(Addon.Money(mats, 11, false, false, true))
            fields[2].value:SetText(training > 0 and Addon.Money(training, 11, false, false, true) or "-")
            fields[3].value:SetText(plans > 0 and Addon.Money(plans, 11, false, false, true) or "-")
        else
            total:SetText("-")
        end
        missing:SetText(unpriced and unpriced > 0 and ("|cffffd27a" .. unpriced .. (unpriced == 1 and " recipe not priced" or " recipes not priced") .. "|r") or "")
        note:SetText(info or "")
        layout()
    end
    box:SetScript("OnSizeChanged", function(self, width)
        if width and width ~= self.lastWidth then self.lastWidth = width layout() end
    end)
    box:SetScript("OnShow", layout)
    K.resnapHooks[#K.resnapHooks + 1] = function() if box:IsVisible() then layout() end end
    return box
end

local function buildLevelling(view, kit)
    local st = { slug = defaultSlug(true, "level"), plans = true }
    -- the range and step you were on come back after closing the window or a reload
    do
        local mem = lastPicks()
        if mem.levelFor == st.slug then
            st.from, st.fromSet = mem.levelFrom, mem.levelFrom and true or nil
            st.to, st.step = mem.levelTo, mem.levelStep
        end
    end
    local pick = ProfPick(view, function() return st.slug end, function(s) st.slug = s; st.from, st.to, st.step, st.fromSet = nil, nil, nil, nil; remember("level", s); view.refresh() end, true)
    pick:SetPoint("TOPLEFT", 0, -42)
    local skillCap = K.T(view, 12, "dim")
    skillCap:SetText("Skill")
    local from = K.Stepper(view, 1, 375, 5, function(v) st.from = v; st.fromSet = true; st.step = nil; view.refresh() end, "")
    from:SetWidth(100)
    local toCap = K.T(view, 12, "dim")
    toCap:SetText("to")
    local to = K.Stepper(view, 2, 375, 5, function(v) st.to = v; st.step = nil; view.refresh() end, "")
    to:SetWidth(100)
    local route
    FojjiCoreDB = FojjiCoreDB or {}
    st.mode = FojjiCoreDB.profRoute == "cost" and "cost" or "guide"
    local modeSeg = K.Segmented(view, { "Levelling guide", "Cheapest cost" }, function(v)
        st.mode = v == 2 and "cost" or "guide"
        FojjiCoreDB.profRoute = st.mode
        st.step = nil
        view.refresh()
    end)
    modeSeg:SetPoint("TOPRIGHT", view, "TOPRIGHT", -18, -51)
    modeSeg:SetWidth(2 * (math.max(K.TextWidth("Levelling guide", 12), K.TextWidth("Cheapest cost", 12)) + 30))
    for _, b in ipairs(modeSeg.buttons or {}) do if b.t then K.setFont(b.t, 12) end end
    modeSeg:SetValue(st.mode == "cost" and 2 or 1)
    -- one toolbar row: the profession header, a fine divider, then the skill range; the route switch on the right
    local divider = K.solid(view:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    divider:SetHeight(28)
    Addon.UIKit.PixelLine(divider, true)
    divider:SetPoint("LEFT", pick, "RIGHT", 20, 0)
    skillCap:SetPoint("LEFT", divider, "RIGHT", 20, 0)
    from:SetPoint("LEFT", skillCap, "RIGHT", 10, 0)
    toCap:SetPoint("LEFT", from, "RIGHT", 8, 0)
    to:SetPoint("LEFT", toCap, "RIGHT", 8, 0)
    K.Tip(modeSeg, "Which route", "Levelling guide: the steps from the wow-professions.com Forever guides.\nCheapest cost: the cheapest recipe for every point, worked out from your auction house prices.")

    local bar = CreateFrame("Frame", nil, view)
    bar:SetPoint("TOPLEFT", 0, -100)
    bar:SetPoint("RIGHT", view, "RIGHT", -18, 0)
    bar:SetHeight(32)
    K.Surface(bar, "panel", 0.97, false)
    bar.dot = bar:CreateTexture(nil, "ARTWORK")
    bar.dot:SetTexture(K.WHITE)
    bar.dot:SetSize(3, 18)
    bar.dot:SetPoint("LEFT", 10, 0)
    bar.text = K.T(bar, 12, "text")
    bar.text:SetPoint("LEFT", bar.dot, "RIGHT", 10, 0)
    bar.text:SetJustifyH("LEFT")
    bar.text:SetWordWrap(false)
    local plans = K.SwitchRow(bar, "Include drop and vendor recipes", function(v) st.plans = v; st.step = nil; view.refresh() end, 12)
    plans:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
    plans:SetWidth(240)
    plans:SetValue(true)
    bar.text:SetPoint("RIGHT", plans, "LEFT", -12, 0)
    local function paintBar()
        local r, g, b = 0.4, 0.7, 1
        local text
        if st.mode == "guide" then
            plans:Hide()
            bar.text:SetPoint("RIGHT", bar, "RIGHT", -10, 0)
            local upTo = route and route.guided
            if not (D.guides and D.guides[st.slug]) then
                text = Addon.Tr("No guide for this profession yet, so this is the cheapest route.")
            elseif upTo and upTo < st.to then
                text = Addon.Tr("Steps from the |cffffffffwow-professions.com|r guide up to %d. Past that it picks the cheapest recipes."):format(upTo)
            else
                text = Addon.Tr("Steps from the |cffffffffwow-professions.com|r Forever guide.")
            end
            text = text .. DIM .. "  " .. Addon.Tr("Costs use your auction prices.") .. "|r"
        else
            plans:Show()
            bar.text:SetPoint("RIGHT", plans, "LEFT", -12, 0)
            local st = AH and AH.Store() or {}
            local at = math.max(st.scanned or 0, st.partial or 0)
            local age = at > 0 and (time() - at) or nil
            if AH and AH.Scanning and AH.Scanning() then
                r, g, b = 1, 0.72, 0.25
                text = (AH.Phase() == "auctionator" and Addon.Tr("Importing...") or Addon.Tr("Full scan")) .. "  " .. DIM .. AH.StatusText() .. "|r"
            elseif AH and AH.UseTSM and AH.UseTSM() then
                r, g, b = 0.4, 0.87, 0.47
                text = "Prices from TradeSkillMaster (DBMarket), and your auction scan where TSM has none."
            elseif AH and AH.AuctionatorLatest and AH.AuctionatorLatest() then
                r, g, b = 0.4, 0.87, 0.47
                text = Addon.Tr("Auctionator prices imported %s."):format(AH.Ago(AH.AuctionatorLatest()))
            elseif not age then
                r, g, b = 1, 0.4, 0.4
                text = "|cffff6666No auction scan yet.|r Open the auction house and click Full scan for current prices."
            elseif age < 86400 then
                r, g, b = 0.4, 0.87, 0.47
                text = Addon.Tr("Prices from your auction scan %s."):format(AH.Ago(at))
            elseif age < 3 * 86400 then
                r, g, b = 1, 0.82, 0.3
                text = Addon.Translated and "|cffffd24d" .. Addon.Tr("Prices from your auction scan %s."):format(AH.Ago(at)) .. "|r " .. Addon.Tr("A new scan gives a better route.")
                    or "|cffffd24dPrices are " .. AH.Ago(at):gsub(" ago", "") .. " old.|r A new scan gives a better route."
            else
                r, g, b = 1, 0.4, 0.4
                text = Addon.Translated and "|cffff6666" .. Addon.Tr("Prices from your auction scan %s."):format(AH.Ago(at)) .. "|r " .. Addon.Tr("Scan the auction house again before you buy.")
                    or "|cffff6666Prices are " .. AH.Ago(at):gsub(" ago", "") .. " old.|r Scan the auction house again before you buy."
            end
        end
        bar.dot:SetVertexColor(r, g, b, 1)
        bar.text:SetText(text)
    end

    local left = CreateFrame("Frame", nil, view)
    left:SetPoint("TOPLEFT", 0, -142)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    local right = CreateFrame("Frame", nil, view)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 16, 0)
    right:SetPoint("BOTTOMRIGHT", -18, 0)
    view:HookScript("OnSizeChanged", function(_, w) left:SetWidth(math.max(360, math.floor((w or 900) * 0.6))) end)
    left:SetWidth(560)

    local card = CreateFrame("Frame", nil, left)
    card:SetPoint("TOPLEFT", 0, 0)
    card:SetPoint("RIGHT", -6, 0)
    K.Surface(card, "panel", 0.97, false)
    card.stepNo = K.T(card, 12, "accent")
    card.stepNo:SetPoint("TOPLEFT", 16, -14)
    card.range = K.T(card, 18, "white")
    card.range:SetPoint("TOPLEFT", card.stepNo, "BOTTOMLEFT", 0, -6)
    card.prev = K.Button(card, "Previous", 84, 26)
    card.next = K.Button(card, "Next", 70, 26, "primary")
    card.next:SetPoint("TOPRIGHT", -14, -14)
    card.prev:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
    card.mine = K.Button(card, "My skill", 80, 26)
    card.mine:SetPoint("RIGHT", card.prev, "LEFT", -6, 0)
    -- the step line stops short of the buttons
    card.stepNo:SetPoint("RIGHT", card.mine, "LEFT", -10, 0)
    card.stepNo:SetJustifyH("LEFT")
    if card.stepNo.SetWordWrap then card.stepNo:SetWordWrap(false) end
    card.track = K.solid(card:CreateTexture(nil, "ARTWORK"), "field", 1)
    card.track:SetPoint("TOPLEFT", 16, -64)
    card.track:SetPoint("RIGHT", -16, 0)
    card.track:SetHeight(4)
    card.fill = K.solid(card:CreateTexture(nil, "OVERLAY"), "accent", 1)
    card.fill:SetPoint("TOPLEFT", card.track, "TOPLEFT")
    card.fill:SetHeight(4)
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(40, 40)
    card.icon:SetPoint("TOPLEFT", 16, -82)
    Addon.UIKit.Crop(card.icon)
    card.iconHit = CreateFrame("Frame", nil, card)
    card.iconHit:SetAllPoints(card.icon)
    card.iconHit:EnableMouse(true)
    card.iconHit:SetScript("OnEnter", function(self)
        if card.item and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT") GameTooltip:SetItemByID(card.item) GameTooltip:Show() end
    end)
    card.iconHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    if Addon.ShiftLinkItem then Addon.ShiftLinkItem(card.iconHit, function() return card.item end) end
    card.name = K.T(card, 14, "white")
    card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 12, -2)
    card.name:SetJustifyH("LEFT")
    card.craft = K.T(card, 12, "text")
    card.craft:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -6)
    -- two columns: materials on the left (colR), where to learn on the right (colL)
    local TOP = 136
    card.colL = CreateFrame("Frame", nil, card)
    card.colL:SetPoint("TOPLEFT", card, "TOP", 12, -TOP)
    card.colL:SetPoint("RIGHT", -16, 0)
    card.colL:SetHeight(1)
    card.colR = CreateFrame("Frame", nil, card)
    card.colR:SetPoint("TOPLEFT", 16, -TOP)
    card.colR:SetPoint("RIGHT", card, "CENTER", -12, 0)
    card.colR:SetHeight(1)
    card.split = K.solid(card:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    Addon.UIKit.PixelLine(card.split, true)
    card.split:SetPoint("TOP", card, "TOP", 0, -TOP)
    card.split:SetPoint("BOTTOM", 0, 14)
    card.whereHead = K.T(card, 13, "accent")
    card.whereHead:SetPoint("TOPLEFT", card.colL, "TOPLEFT", 0, 0)
    card.whereHead:SetText("Where to learn")
    card.whereRule = K.Rule(card)
    card.whereRule:SetPoint("TOPLEFT", card.whereHead, "BOTTOMLEFT", 0, -3)
    card.whereRule:SetWidth(K.RULE_W)
    card.learn = K.T(card, 12, "text")
    card.learn:SetPoint("TOPLEFT", card.colL, "TOPLEFT", 0, -26)
    card.learn:SetPoint("RIGHT", card.colL, "RIGHT", 0, 0)
    card.learn:SetJustifyH("LEFT")
    card.learn:SetWordWrap(false)
    card.alts = K.T(card, 11, "dim")
    card.alts:SetPoint("TOPLEFT", card.learn, "BOTTOMLEFT", 0, -6)
    card.alts:SetPoint("RIGHT", card.colL, "RIGHT", 0, 0)
    card.alts:SetJustifyH("LEFT")
    card.alts:SetWordWrap(false)
    card.matsHead = K.T(card, 13, "accent")
    card.matsHead:SetPoint("TOPLEFT", card.colR, "TOPLEFT", 0, 0)
    card.matsHead:SetText("Materials")
    card.matsRule = K.Rule(card)
    card.matsRule:SetPoint("TOPLEFT", card.matsHead, "BOTTOMLEFT", 0, -3)
    card.matsRule:SetWidth(K.RULE_W)
    card.cost = K.T(card, 12, "white", "RIGHT")
    card.cost:SetPoint("TOPRIGHT", card.track, "BOTTOMRIGHT", 0, -8)
    -- what the step's crafts fetch on the auction house, and what that leaves after the materials
    card.profit = K.T(card, 11, "dim", "RIGHT")
    card.profit:SetPoint("TOPRIGHT", card.cost, "BOTTOMRIGHT", 0, -5)
    card.name:SetPoint("RIGHT", card.cost, "LEFT", -12, 0)
    card.craft:SetPoint("RIGHT", card.profit, "LEFT", -12, 0)
    card.craft:SetJustifyH("LEFT")
    card.mats = {}
    local function matRow(i)
        local r = card.mats[i]
        if r then return r end
        r = CreateFrame("Frame", nil, card)
        r:SetHeight(28)
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND", nil, 1), "field", 0.35)
        r.bg:SetAllPoints()
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(20, 20)
        r.icon:SetPoint("LEFT", 8, 0)
        Addon.UIKit.Crop(r.icon)
        r.count = K.T(r, 12, "white", "RIGHT")
        r.count:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.count:SetWidth(52)
        r.name = K.T(r, 12, "text")
        r.name:SetPoint("LEFT", r.count, "RIGHT", 10, 0)
        r.price = K.T(r, 12, "text", "RIGHT")
        r.price:SetPoint("RIGHT", -10, 0)
        r.name:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) if self.id and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT") GameTooltip:SetItemByID(self.id) GameTooltip:Show() end end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.id end) end
        card.mats[i] = r
        return r
    end

    -- other recipes that cover the same skill range, under the materials
    card.altHead = K.T(card, 11, "dim")
    card.altHead:SetText("Or craft instead")
    card.altRows = {}
    local function altRow(i)
        local r = card.altRows[i]
        if r then return r end
        r = CreateFrame("Frame", nil, card)
        r:SetHeight(24)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT", 8, 0)
        Addon.UIKit.Crop(r.icon)
        r.count = K.T(r, 12, "dim", "RIGHT")
        r.count:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
        r.count:SetWidth(52)
        r.name = K.T(r, 12, "text")
        r.name:SetPoint("LEFT", r.count, "RIGHT", 10, 0)
        r.name:SetPoint("RIGHT", -10, 0)
        r.name:SetJustifyH("LEFT")
        r.name:SetWordWrap(false)
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self) if self.id and GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT") GameTooltip:SetItemByID(self.id) GameTooltip:Show() end end)
        r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        if Addon.ShiftLinkItem then Addon.ShiftLinkItem(r, function(self) return self.id end) end
        card.altRows[i] = r
        return r
    end

    local L = Lines(left, kit)
    L.scroll:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -10)
    L.scroll:SetPoint("BOTTOMRIGHT", -12, 0)

    local totals = costSummary(right)
    local R = Lines(right, kit)
    local SHOP_SORTS = { { "level", "By step" }, { "n", "Amount" }, { "cost", "Cost" }, { "name", "Name" } }
    -- the list's controls are quiet text and a small glyph on the heading's line, not framed buttons
    local function glyphButton(icon, size)
        local b = CreateFrame("Button", nil, R.body)
        b:SetSize(size + 6, 18)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(size, size)
        b.icon:SetPoint("CENTER")
        b.icon:SetTexture(K.TEX .. icon)
        b.icon:SetVertexColor(K.C("dim"))
        b:SetScript("OnEnter", function(self) self.icon:SetVertexColor(K.C("accent")) end)
        b:HookScript("OnLeave", function(self) self.icon:SetVertexColor(K.C("dim")) end)
        return b
    end
    -- the recipes to get sit in a box of their own, apart from the shopping list
    local recBox = CreateFrame("Frame", nil, R.body)
    K.Surface(recBox, "panel", 0.97, "borderDim")
    recBox:Hide()
    local shopDD = CreateFrame("Button", nil, R.body)
    shopDD:SetHeight(18)
    shopDD.text = K.T(shopDD, 11, "dim", "RIGHT", true)
    shopDD.text:SetPoint("RIGHT", -14, 0)
    shopDD.chev = shopDD:CreateTexture(nil, "ARTWORK")
    shopDD.chev:SetSize(10, 10)
    shopDD.chev:SetPoint("RIGHT", 0, 0)
    shopDD.chev:SetTexture(K.TEX .. "icon-chevron-down")
    shopDD.chev:SetVertexColor(K.C("dim"))
    function shopDD:SetText(t)
        self.text:SetText(t)
        self:SetWidth(K.TextWidth(t, 11) + 16)
    end
    shopDD:SetScript("OnEnter", function(self) self.text:SetTextColor(K.C("accent")) self.chev:SetVertexColor(K.C("accent")) end)
    shopDD:SetScript("OnLeave", function(self) self.text:SetTextColor(K.C("dim")) self.chev:SetVertexColor(K.C("dim")) end)
    shopDD:SetScript("OnClick", function(self)
        local items = {}
        for _, it in ipairs(SHOP_SORTS) do
            items[#items + 1] = { text = it[2], checked = st.shopSort == it[1], onClick = function() st.shopSort = it[1] view.refresh() end }
        end
        items[#items + 1] = { text = "Reverse order", checked = st.shopDesc == true, onClick = function() st.shopDesc = not st.shopDesc view.refresh() end }
        K.openMenu(self, items, 150)
    end)
    local shopDir = CreateFrame("Frame", nil, R.body)
    shopDir.icon = shopDir:CreateTexture()
    shopDir:Hide()
    local shopOut = glyphButton("icon-export", 13)
    K.Tip(shopOut, "Export for Auctionator")
    shopOut:SetScript("OnClick", function()
        if not route then return end
        local parts = { (PG.Prof(st.slug).name or "Profession") .. " " .. st.from .. "-" .. st.to }
        for _, it in ipairs(route.shopping) do
            local name = PG.ItemName(it.id)
            -- things you craft yourself aren't bought; their materials are already on the list. Threads,
            -- vials and the like come from a trade vendor, not the auction house
            local still = math.max(0, it.n - haveCount(it.id))
            if still > 0 and name and not name:find("^item ") and not it.made and not PG.VENDOR_SOLD[it.id] then
                parts[#parts + 1] = ('"%s";;0;0;0;0;0;0;0;0;;#;;%d'):format(name, still)
            end
        end
        K.CopyBox("Shopping list for Auctionator", table.concat(parts, "^"))
    end)
    -- opens the small window of tracked items
    local shopTrack = glyphButton("icon-popout", 13)
    K.Tip(shopTrack, "Tracked items window")
    shopTrack:SetScript("OnClick", function() if Addon.ProfTracker then Addon.ProfTracker.Toggle() end end)
    shopDD:Hide() shopDir:Hide() shopOut:Hide() shopTrack:Hide()
    L.size, R.size, R.rowH = 11, 11, 26
    R.scroll:SetPoint("TOPLEFT", totals, "BOTTOMLEFT", 0, -10)
    R.scroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -12, 0)

    local SRC_SHORT = { drop = "Drop", vendor = "Vendor", quest = "Quest", object = "Object", fishing = "Fishing", pickpocket = "Pickpocket", world = "World drop" }

    -- where to learn a step's recipe: up to 4 lines (trainers or sources), each with a pin and a waypoint
    local function whereLines(rec, rankTrainer)
        local out = {}
        if rec.m == "t" then
            if PG.Known(st.slug)[rec.n] then return { { "|cff66dd77Learnt|r" } } end
            -- the nearest trainer on its own line; below it a dropdown to point at any other trainer
            local list = PG.Trainers(st.slug, PG.Bracket(rec.k and rec.k[1] or 1), rec.s)
            if rankTrainer then
                for _, teacher in ipairs(list) do
                    if teacher.id == rankTrainer.id then return out end
                end
            end
            local t = list[1]
            if t then
                out[#out + 1] = { "|cffffffff" .. t.name .. "|r  " .. DIM .. (t.zone or "?") .. (t.note and ("\n" .. t.note) or "") .. "|r",
                    t.map and t or nil, flat = true, tag = (#list > 1 and not t.note) and "Nearest" or nil }
                -- a higher-rank trainer won't teach anything until your skill is up to theirs
                local skill = PG.Skill(st.slug)
                if t.min and skill and skill < t.min and PG.CRAFT_RANKS[st.slug] then
                    out[#out + 1] = { "|cffff8866Teaches you from skill " .. t.min .. "|r  " .. DIM .. "(you have " .. skill .. ")|r" }
                end
            end
            if #list > 1 then
                local want = st.trainerPick and st.trainerPick[st.slug]
                local picked
                for k = 2, #list do if list[k].name == want then picked = list[k] break end end
                out[#out + 1] = { "", picked and picked.map and picked or nil, menu = list, picked = picked, key = st.slug, what = "trainers", flat = true }
            end
        elseif rec.m == "b" then
            local known = PG.Known(st.slug)
            -- learnt already: say so, and still show where it comes from
            if known[rec.n] then out[#out + 1] = { "|cff66dd77Learnt|r" }
            elseif rec.b and haveCount(rec.b) > 0 then return { { "|cff66dd77In bags|r" } } end
            if rec.rp then out[#out + 1] = { PG.LearnText(rec) } end
            local lines0, who0, kinds0 = PG.Sources(rec)
            -- cheapest vendor first, then quests, then drops by chance; the auction house comes last
            local order = {}
            for i in ipairs(lines0) do order[#order + 1] = i end
            local function rank(i)
                local k = kinds0[i]
                if not k then return 5, 0 end
                if k.kind == "vendor" then return 1, k.price or 1e9 end
                if k.kind == "quest" then return 2, 0 end
                if k.kind == "drop" then return 3, -(k.chance or 0) end
                return 4, 0
            end
            table.sort(order, function(a, b)
                local ra, va = rank(a)
                local rb, vb = rank(b)
                if ra ~= rb then return ra < rb end
                if va ~= vb then return va < vb end
                return a < b
            end)
            local lines, who, kinds = {}, {}, {}
            for n, i in ipairs(order) do lines[n], who[n], kinds[n] = lines0[i], who0 and who0[i] or nil, kinds0[i] end
            -- recipes many vendors sell (cooking mostly): the nearest vendor on its own, the rest in a dropdown
            local vendors = {}
            for i in ipairs(lines) do
                local kd = kinds[i]
                if kd and kd.kind == "vendor" then vendors[#vendors + 1] = i end
            end
            local fold = #vendors >= 3
            local list
            if fold then
                list = {}
                for _, i in ipairs(vendors) do
                    local sp = who and who[i] or nil
                    list[#list + 1] = { i = i, name = kinds[i].name or "?", zone = kinds[i].zone, dist = PG.ZoneDist(kinds[i].zone),
                        map = sp and sp.map, x = sp and sp.x, y = sp and sp.y }
                end
                table.sort(list, function(a, b)
                    if (a.dist ~= nil) ~= (b.dist ~= nil) then return a.dist ~= nil end
                    if a.dist and b.dist and a.dist ~= b.dist then return a.dist < b.dist end
                    return a.i < b.i
                end)
            end
            local function split(line)
                -- who on the first line, the zone on the second, and any cost or reputation on a third
                local first, zone, rest = line:match("^(.-) |cff8a8f98%((.-)%)|r(.*)$")
                if first then
                    rest = strtrim(rest or "")
                    return first .. "\n|cff8a8f98" .. zone .. "|r" .. (rest ~= "" and ("\n" .. rest) or "")
                end
                return line
            end
            local vendorDone = false
            for i, line in ipairs(lines) do
                local isVendor = fold and kinds[i] and kinds[i].kind == "vendor"
                if not isVendor then
                    out[#out + 1] = { split(line), who and who[i] or nil }
                elseif not vendorDone then
                    vendorDone = true
                    local near = list[1]
                    local nk = kinds[near.i]
                    local text = "|cffffffff" .. (nk.name or "?") .. "|r  " .. DIM .. (nk.zone or "?") .. "|r"
                    out[#out + 1] = { text, who and who[near.i] or nil, flat = true, tag = nk.price and money(nk.price) or "Nearest" }
                    local key = "v:" .. tostring(rec.n)
                    local want = st.trainerPick and st.trainerPick[key]
                    local picked
                    for k = 2, #list do if list[k].name == want then picked = list[k] break end end
                    out[#out + 1] = { "", picked and picked.map and picked or nil, menu = list, picked = picked, key = key, what = "vendors", flat = true }
                end
            end
            if rec.b and AH then
                local price = AH.Price(rec.b)
                if price then out[#out + 1] = { "|cffffffffAuction house|r", nil, flat = true, tag = money(price) } end
            end
            if #out == 0 then out[1] = { DIM .. "No source known.|r" } end
        end
        if #out > 5 then
            local more = #out - 4
            for k = #out, 5, -1 do out[k] = nil end
            out[5] = { DIM .. "and " .. more .. " more on the Browse tab|r" }
        end
        return out
    end
    -- a step that runs past your skill cap: the next rank's trainer first, with the skill they want
    local function trainLines(s2, rec)
        local rank, max = PG.Skill(st.slug)
        if not (s2 and rec and type(max) == "number" and type(rank) == "number") then return nil end
        local b
        for _, x in ipairs(PG.BRACKETS) do if x > max then b = x break end end
        if not b then return nil end
        -- a book rank shows from the skill it can be read at (skill stops rising at the cap without it)
        local book = D.rankBooks and D.rankBooks[st.slug] and D.rankBooks[st.slug][b]
        local from = PG.RankMin(b) or max
        if not ((s2.to and s2.to > max) or (book and rank >= from)) then return nil end
        local t = PG.Trainers(st.slug, b)[1]
        if not t then return nil end
        if t.book then
            return { { "|cffffd27a" .. Addon.Tr("Buy %s"):format(t.bookName) .. "|r\n|cffffffff" .. t.name .. "|r  " .. DIM .. (t.zone or "?") .. "|r",
                t.map and t or nil, tag = "needed past " .. max } }
        end
        local quest = D.rankQuests and D.rankQuests[st.slug] and D.rankQuests[st.slug][b]
        if quest then
            local title = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(quest[1])
            if type(title) ~= "string" or title == "" then title = quest[2] end
            local out = { { "|cffffd27a" .. Addon.Tr("Quest") .. " " .. title .. "|r\n|cffffffff" .. t.name .. "|r  " .. DIM .. (t.zone or "?") .. "|r",
                t.map and t or nil, tag = "level " .. quest[3] .. ", skill " .. (t.min or max) } }
            if quest[4] then
                local parts = {}
                for _, it in ipairs(quest[4]) do
                    local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(it[1])
                    if not name then PG.RequestItem(it[1]) end
                    parts[#parts + 1] = it[2] .. " " .. (name or it[3])
                end
                out[2] = { DIM .. Addon.Tr("Bring") .. "|r  |cffffffff" .. table.concat(parts, "\n") .. "|r", nil }
            end
            return out
        end
        return { { "|cffffd27a" .. Addon.Tr("Train %s"):format(Addon.Tr(PG.BRACKET_NAME[b] or "the next rank")) .. "|r  |cffffffff" .. t.name .. "|r  " .. DIM .. (t.zone or "?") .. (t.note and ("\n" .. t.note) or "") .. "|r",
            t.map and t or nil, flat = true, tag = t.min and ("from " .. t.min) or nil } }
    end
    local function stepLines(s2, rec)
        local tl = trainLines(s2, rec)
        -- Don't send players to a second town if the rank trainer teaches the recipe too.
        local out = whereLines(rec, tl and tl[1][2])
        if tl then
            for k = #tl, 1, -1 do table.insert(out, 1, tl[k]) end
        end
        return out
    end
    card.srcs = {}
    local paintStep
    local textRuler, tagRuler
    local function sideTag(wl)
        if wl.tag and (wl.menu or not tostring(wl[1]):find("\n")) then return wl.tag end
    end
    local function srcText(wl)
        if wl.menu then
            local p = wl.picked
            return p and ("|cffffffff" .. p.name .. "|r  " .. DIM .. (p.zone or "?") .. "|r")
                or (Addon.Tr(wl.what == "vendors" and "Other vendors" or "Other trainers") .. "  " .. DIM .. (#wl.menu - 1) .. "|r")
        end
        if wl.tag and not sideTag(wl) then return tostring(wl[1]) .. "\n" .. DIM .. wl.tag .. "|r" end
        return wl[1]
    end
    local function srcRoom(wl, wayW)
        if not tagRuler then
            tagRuler = K.T(card, 11, "dim", "RIGHT")
            tagRuler:SetWordWrap(false)
            tagRuler:Hide()
        end
        local right = 0
        if wl[2] then right = 6 + 18 + wayW end
        if wl.menu then right = right + (wl[2] and 2 or 0) + 6 + 12 end
        local tag = sideTag(wl)
        if tag then
            tagRuler:SetText(tag)
            right = right + 8 + math.ceil(tagRuler:GetStringWidth() or 0)
        end
        right = right > 0 and (right + 8) or 10
        local wide = card.colL:GetWidth() or 0
        if wide < 120 then return nil end
        return math.max(60, math.floor(wide - 10 - right))
    end
    local function srcHeight(wl, wayW)
        if not textRuler then
            textRuler = K.T(card, 12, "text")
            textRuler:SetJustifyH("LEFT")
            textRuler:SetWordWrap(true)
            textRuler:Hide()
        end
        local text = tostring(srcText(wl))
        local _, n = text:gsub("\n", "")
        local least = wl.flat and 30 or (16 + (n + 1) * 15)
        local room = srcRoom(wl, wayW)
        if not room then return least, nil, text end
        textRuler:SetWidth(room)
        textRuler:SetText(text)
        local tall = textRuler:GetStringHeight()
        if type(tall) ~= "number" then tall = 0 end
        return math.max(least, math.ceil(tall) + 16), room, text
    end
    local function srcRow(i)
        local r = card.srcs[i]
        if r then return r end
        r = CreateFrame("Frame", nil, card)
        r:SetHeight(28)
        -- same look as the material rows: a soft strip, one line, pin and waypoint on the right
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND", nil, 1), "field", 0.35)
        r.bg:SetPoint("TOPLEFT", 0, 0)
        r.bg:SetPoint("BOTTOMRIGHT", 0, 2)
        r.text = K.T(r, 12, "text")
        r.text:SetJustifyH("LEFT")
        r.text:SetWordWrap(true)
        r.tag = K.T(r, 11, "dim", "RIGHT")
        r.pin, r.way = spotButtons(r, 18, function() return r.spot end)
        r.pin:SetPoint("RIGHT", -6, 1)
        if r.way then r.way:SetPoint("RIGHT", r.pin, "LEFT", -2, 0) end
        -- the row under the nearest one opens the full list
        r.pick = CreateFrame("Button", nil, r)
        r.pick:SetPoint("TOPLEFT", 0, 0)
        r.pick:SetPoint("BOTTOMLEFT", 0, 2)
        r.pick.hl = r.pick:CreateTexture(nil, "HIGHLIGHT")
        r.pick.hl:SetAllPoints()
        r.pick.hl:SetColorTexture(1, 1, 1, 0.05)
        r.pick.arrow = K.Glyph(r.pick, "icon-chevron-down", 12, "dim")
        r.pick.arrow:SetPoint("RIGHT", -6, 0)
        r.pick:SetScript("OnEnter", function(self) self.arrow:SetColorName("accent") end)
        r.pick:SetScript("OnLeave", function(self) self.arrow:SetColorName("dim") end)
        r.pick:SetScript("OnClick", function(self)
            local items = { { text = "Nearest only", checked = r.picked == nil, onClick = function()
                if st.trainerPick and r.key then st.trainerPick[r.key] = nil end
                if paintStep then paintStep() end
            end } }
            for k = 2, #(r.menu or {}) do
                local t = r.menu[k]
                items[#items + 1] = { text = t.name .. "  |cff8a8f98" .. (t.zone or "?") .. "|r", checked = r.picked == t, onClick = function()
                    st.trainerPick = st.trainerPick or {}
                    st.trainerPick[r.key] = t.name
                    if paintStep then paintStep() end
                end }
            end
            K.openMenu(self, items)
        end)
        r.pick:Hide()
        card.srcs[i] = r
        return r
    end

    paintStep = function()
        local steps = route and route.steps or {}
        local n = #steps
        if n == 0 then
            card.stepNo:SetText("Route")
            card.range:SetText(DIM .. "Nothing to do|r")
            card.name:SetText("") card.craft:SetText("") card.learn:SetText("") card.cost:SetText("") card.profit:SetText("")
            card.icon:Hide() card.fill:Hide() card.matsHead:Hide() card.matsRule:Hide()
            card.whereHead:Hide() card.whereRule:Hide() card.split:Hide() card.alts:SetText("")
            for _, r in ipairs(card.mats) do r:Hide() end
            for _, r in ipairs(card.srcs) do r:Hide() end
            for _, r in ipairs(card.altRows) do r:Hide() end
            card.altHead:Hide()
            card:SetHeight(100)
            return
        end
        st.step = math.max(1, math.min(st.step or 1, n))
        local s = steps[st.step]
        local rec = s.rec
        card.icon:Show() card.matsHead:Show() card.matsRule:Show() card.fill:Show()
        card.whereHead:Show() card.whereRule:Show() card.split:Show()
        local needPlan = rec.m == "b" and not PG.Known(st.slug)[rec.n] and not (rec.b and haveCount(rec.b) > 0)
        local sold = false
        if needPlan then
            for _, src in ipairs(rec.src or {}) do if src[1] == "vendor" then sold = true end end
        end
        card.whereHead:SetText(needPlan and (sold and "Buy the recipe" or "Recipe needed") or "Where to learn")
        local room = (card:GetWidth() or 600) - 16 - 260
        card.stepNo:SetText(K.PickFit(room, 12, Addon.Tr("Step %d of %d"):format(st.step, n) .. ((st.mode == "guide" and not s.guide) and (DIM .. "   " .. (s.waitFor and Addon.Tr("until %s can be learnt"):format(s.waitFor.n) or Addon.Tr("past the guide: cheapest recipe")) .. "|r") or ""), Addon.Tr("Step %d of %d"):format(st.step, n)))
        -- the instruction first and largest; the skill it covers under the recipe
        card.range:SetText(Addon.Tr("Craft about %d"):format(s.n))
        local w = math.max(1, card.track:GetWidth() or 300)
        card.fill:SetWidth(math.max(2, w * st.step / n))
        card.item = rec.i
        card.icon:SetTexture(PG.ItemIcon(rec.i, st.slug))
        card.name:SetText(rec.n)
        card.craft:SetText(Addon.Tr("Skill |cffffd27a%d|r to |cffffd27a%d|r%s"):format(s.from, s.to, (rec.c or 1) > 1 and (DIM .. "  ·  " .. Addon.Tr("makes %d each"):format(rec.c) .. "|r") or ""))
        local how
        if rec.m == "t" then how = "|cff6fb7ffTrainer|r" .. (rec.cost and rec.cost > 0 and ("  " .. money(rec.cost)) or "")
        elseif rec.m == "b" then
            how = "|cffc69bff" .. Addon.Tr("Recipe") .. "|r  " .. (rec.b and PG.ItemText(rec.b) or "")
        else how = "|cff66dd77Known when you learn the profession|r" end
        local altText = ""
        if s.alts and #s.alts > 0 then
            local alt = {}
            for _, a in ipairs(s.alts) do alt[#alt + 1] = a.n .. "x " .. a.rec.n end
            altText = "Or |cffc9ccd2" .. table.concat(alt, DIM .. ", |r|cffc9ccd2") .. "|r"
        end
        card.learn:SetText(how)
        card.alts:SetText("")
        card.cost:SetText(Addon.Tr("Step cost") .. "   " .. (s.u.missing > 0 and (DIM .. Addon.Tr("some prices unknown") .. "|r") or money(s.cost)))
        local each = rec.i and PG.Sells(rec)
        if each and each > 0 and s.n and s.n > 0 then
            local sells = math.floor(each * s.n + 0.5)
            local text = DIM .. Addon.Tr("Sells for") .. "|r  " .. money(sells)
            if s.u.missing == 0 then
                local net = sells - s.cost
                text = text .. DIM .. "   ·   |r" .. (net >= 0 and ("|cff66dd77+|r" .. money(net)) or ("|cffff6655-|r" .. money(-net)))
            end
            card.profit:SetText(text)
        else
            card.profit:SetText("")
        end
        local wayW = srcRow(1).way and 20 or 0
        local function leftHeight(st2, rec2)
            local h = 26 + 20
            local rows = stepLines(st2, rec2)
            local sum = 0
            for _, wl in ipairs(rows) do sum = sum + srcHeight(wl, wayW) end
            return h + (#rows > 0 and (6 + sum) or 0)
        end
        local where = stepLines(s, rec)
        local y = 26 + 20 + 6
        for i, wl in ipairs(where) do
            local r = srcRow(i)
            r.spot = wl[2]
            r.pin:SetShown(wl[2] ~= nil)
            if r.way then r.way:SetShown(wl[2] ~= nil) end
            r.menu, r.picked, r.key = wl.menu, wl.picked, wl.key
            local tall, room, text = srcHeight(wl, wayW)
            r.text:SetText(text)
            r.bg:SetShown(wl[2] ~= nil or wl.menu ~= nil or wl.flat or tostring(text):find("\n") ~= nil)
            local tag = sideTag(wl)
            r.tag:SetText(tag or "")
            r.tag:SetShown(tag ~= nil)
            r.pick:SetShown(wl.menu ~= nil)
            local icons = wl[2] and (r.way or r.pin) or nil
            local edge = icons
            if wl.menu then
                r.pick:SetPoint("RIGHT", icons or r, icons and "LEFT" or "RIGHT", icons and -2 or 0, 0)
                edge = r.pick.arrow
            end
            r.tag:ClearAllPoints()
            if tag then
                if edge then r.tag:SetPoint("RIGHT", edge, "LEFT", -8, 0) else r.tag:SetPoint("RIGHT", r, "RIGHT", -10, 0) end
                edge = r.tag
            end
            r.text:ClearAllPoints()
            r.text:SetPoint("LEFT", r, "LEFT", 10, 1)
            if room then
                r.text:SetWidth(room)
            elseif edge then
                r.text:SetPoint("RIGHT", edge, "LEFT", -8, 0)
            else
                r.text:SetPoint("RIGHT", r, "RIGHT", -10, 0)
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", card.colL, "TOPLEFT", 0, -y)
            r:SetPoint("RIGHT", card.colL, "RIGHT", 0, 0)
            r:SetHeight(tall)
            r:Show()
            y = y + tall
        end
        for i = #where + 1, #card.srcs do card.srcs[i]:Hide() end
        local my = 26
        local needW = 52
        for _, m in ipairs(s.mats or {}) do needW = math.max(needW, K.TextWidth(haveNeed(m.id, m.n), 12) + 2) end
        for i, m in ipairs(s.mats or {}) do
            local r = matRow(i)
            r.id = m.id
            r.icon:SetTexture(PG.ItemIcon(m.id, st.slug))
            r.count:SetWidth(needW)
            r.count:SetText(haveNeed(m.id, m.n))
            r.name:SetText(PG.ItemName(m.id))
            local v = PG.Price(m.id)
            local need = m.n - (m.used or 0)
            if need == 0 then
                r.price:SetText("|cff7fd17f" .. (m.step and ("from step " .. m.step) or "from steps") .. "|r")
            else
                r.price:SetText(v and money(v * need) or (DIM .. "?|r"))
            end
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", card.colR, "TOPLEFT", 0, -my)
            r:SetPoint("RIGHT", card.colR, "RIGHT", 0, 0)
            r:Show()
            my = my + 30
        end
        for i = #(s.mats or {}) + 1, #card.mats do card.mats[i]:Hide() end
        local alts = s.alts or {}
        card.altHead:SetShown(#alts > 0)
        if #alts > 0 then
            card.altHead:ClearAllPoints()
            card.altHead:SetPoint("TOPLEFT", card.colR, "TOPLEFT", 0, -(my + 8))
            my = my + 8 + 18
        end
        for i, a in ipairs(alts) do
            local r = altRow(i)
            r.id = a.rec.i
            r.icon:SetTexture(PG.ItemIcon(a.rec.i, st.slug))
            r.count:SetText("x" .. a.n)
            r.name:SetText(a.rec.n)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", card.colR, "TOPLEFT", 0, -my)
            r:SetPoint("RIGHT", card.colR, "RIGHT", 0, 0)
            r:Show()
            my = my + 24
        end
        for i = #alts + 1, #card.altRows do card.altRows[i]:Hide() end
        -- the tallest step sets the height, so the list below doesn't jump as you page through
        local most = 0
        for _, other in ipairs(steps) do
            local na = #(other.alts or {})
            most = math.max(most, leftHeight(other, other.rec), 26 + #(other.mats or {}) * 30 + (na > 0 and (26 + na * 24) or 0))
        end
        card:SetHeight(TOP + most + 14)
        card.prev:SetEnabled(st.step > 1)
        card.next:SetEnabled(st.step < n)
        card.prev:SetAlpha(st.step > 1 and 1 or 0.4)
        card.next:SetAlpha(st.step < n and 1 or 0.4)
    end

    local function paintList()
        L:Clear()
        local steps = route and route.steps or {}
        local mySkill = PG.Skill(st.slug)
        -- the cheapest skill point at the skill you have now, whatever the route says
        local best, counts, haveList = {}, nil, false
        local atCap = mySkill and mySkill >= (PG.Cap and PG.Cap(st.slug) or 300)
        if mySkill and not atCap and PG.BestNow and not PG.GATHERING[st.slug] then best, counts, haveList = PG.BestNow(st.slug, mySkill) end
        if #best > 0 then
            local open = lastPicks().bestOpen ~= false
            local head = L:Head("Best right now", 0, "skill " .. mySkill, open and "open" or "closed")
            head.hl = true
            head.onClick = function() lastPicks().bestOpen = not open paintList() end
            if open then
                local bits = {}
                if haveList then
                    for _, c in ipairs({ "orange", "yellow", "green", "grey" }) do
                        if counts[c] > 0 then bits[#bits + 1] = PG.COLORS[c] .. counts[c] .. " " .. c .. "|r" end
                    end
                end
                if #bits > 0 then L:Text(table.concat(bits, DIM .. "  ·  |r"), nil, 10) end
                local limit = (st.bestAll or #best <= 6) and #best or 5
                local perW = 60
                for i = 1, limit do
                    local b = best[i]
                    if b.per then perW = math.max(perW, K.TextWidth(money(math.abs(b.per)), 12) + 14) end
                end
                for i = 1, limit do
                    local b = best[i]
                    local per = DIM .. "no price|r"
                    if b.per then
                        per = (b.guessed and (DIM .. "~|r") or "") .. (b.per < 0 and ("|cff66dd77+|r" .. money(-b.per)) or money(b.per))
                    end
                    L:Line(PG.ItemIcon(b.rec.i, st.slug), "|cffffffff" .. b.rec.n .. "|r" .. ((not b.known and b.rec.m == "t") and (DIM .. "  " .. Addon.Tr("from a trainer") .. "|r") or ""), per, {
                        item = b.rec.i, spell = (not b.rec.i) and b.rec.s or nil, h = 26, wrap = true, rightW = perW,
                        mid = (PG.COLORS[b.color] or "|cffffffff") .. math.floor(b.chance * 100 + 0.5) .. "%|r", midW = 40,
                    })
                end
                if limit < #best then
                    L:Line(nil, "|cffff9640Show all " .. #best .. "|r", "", { band = false, h = 22, onClick = function() st.bestAll = true paintList() end })
                elseif st.bestAll and #best > 6 then
                    L:Line(nil, "|cffff9640Show fewer|r", "", { band = false, h = 22, onClick = function() st.bestAll = nil paintList() end })
                end
            end
        end
        if #steps > 0 then
            local crafts = 0
            for _, sv in ipairs(steps) do crafts = crafts + sv.n end
            L:Head("All steps", #best > 0 and 14 or 0, Addon.Tr("%d steps · ~%s crafts"):format(#steps, tostring(crafts)))
            local timesW = 24
            for _, sv in ipairs(steps) do timesW = math.max(timesW, K.TextWidth("x" .. sv.n, 12) + 2) end
            for i, s in ipairs(steps) do
                local on = i == st.step
                local done = mySkill and s.to <= mySkill
                local nameCol = on and "|cffffffff" or done and DIM or "|cffc9ccd2"
                local line = L:Line(PG.ItemIcon(s.rec.i, st.slug), (done and K.InlineTick(12) .. " " or "") .. nameCol .. s.rec.n .. "|r", DIM .. "x" .. s.n .. "|r", {
                    lead = (done and DIM or "|cffffd27a") .. ("%d-%d|r"):format(s.from, s.to), leadW = 58, h = 26, rightW = timesW,
                    crafters = Addon.GuildRecipes and Addon.GuildRecipes.CraftersOf and Addon.GuildRecipes.CraftersOf(s.rec) or nil, rec = s.rec,
                    onClick = function() st.step = i paintStep() paintList() if view.paintRight then view.paintRight() end end,
                })
                if on then line.bg:SetVertexColor(1, 1, 1, 0.08) end
            end
        end
        for _, g in ipairs(route and route.gaps or {}) do
            L:Line(nil, Addon.Tr("|cffff6666%d-%d|r  %sno recipe gives skill here|r"):format(g.from, g.to, DIM), "", { h = 26 })
        end
        L:Done()
    end

    local function stepForSkill()
        local skill = PG.Skill(st.slug)
        if not (skill and route) then return 1 end
        for i, s in ipairs(route.steps) do if skill >= s.from and skill < s.to then return i end end
        return skill >= ((route.steps[#route.steps] or {}).to or 0) and #route.steps or 1
    end
    card.prev:SetScript("OnClick", function() st.step = (st.step or 1) - 1 paintStep() paintList() if view.paintRight then view.paintRight() end end)
    card.next:SetScript("OnClick", function() st.step = (st.step or 1) + 1 paintStep() paintList() if view.paintRight then view.paintRight() end end)
    card.mine:SetScript("OnClick", function() st.step = stepForSkill() paintStep() paintList() if view.paintRight then view.paintRight() end end)
    card:SetScript("OnSizeChanged", function() if view:IsVisible() then paintStep() end end)

    local function paintRight()
        R:Clear()
        shopDD:Hide() shopDir:Hide() shopOut:Hide() shopTrack:Hide() recBox:Hide()
        if not route then R:Done() return end
        local recs = {}
        for _, rec in ipairs(route.plans or {}) do
            local pl = PG.PlanLine(rec)
            pl.rec = rec
            pl.owned = rec.b and haveCount(rec.b) > 0 or false
            recs[#recs + 1] = pl
        end
        table.sort(recs, function(a, b)
            if a.owned ~= b.owned then return b.owned end
            local x, y = a.rec.k and a.rec.k[1] or 0, b.rec.k and b.rec.k[1] or 0
            if x ~= y then return x < y end
            return (a.name or "") < (b.name or "")
        end)
        -- recipes to get: a box of its own, folded to one line until opened (remembered), so it
        -- reads apart from the shopping list's heading below it
        local open = lastPicks().recOpen == true
        if #recs > 0 then
            local got, cost = 0, 0
            for _, pl in ipairs(recs) do
                if pl.owned then got = got + 1 elseif pl.price then cost = cost + pl.price end
            end
            local chev = "|T" .. K.TEX .. (open and "icon-chevron-down" or "icon-chevron-right") .. ":12:12|t"
            R.y = R.y + 2
            local first = R:Line("Interface\\Icons\\INV_Scroll_03", "|cffffffffRecipes to get|r  " .. DIM .. got .. "/" .. #recs .. "|r  " .. chev,
                cost > 0 and money(cost) or (got == #recs and "|cff66dd77all in bags|r" or ""), {
                h = 26, band = false, indent = 2, rightW = 90, iconSize = 18,
                onClick = function() lastPicks().recOpen = not open paintRight() end,
            })
            local last = first
            if open then
                for _, pl in ipairs(recs) do
                    local rec = pl.rec
                    local stepAt
                    for si, sv in ipairs(route.steps) do if sv.rec == rec then stepAt = si break end end
                    local note = pl.sub
                    if #pl.lines > 0 then note = (note and (note .. "\n") or "") .. table.concat(pl.lines, "\n") end
                    -- the name, and under it where it comes from, wrapping onto more lines if it must
                    last = R:Line(PG.ItemIcon(rec.b or rec.i, st.slug), (pl.owned and DIM or "|cffffffff") .. pl.name .. "|r",
                        pl.owned and "|cff66dd77in bags|r" or (pl.price and money(pl.price) or (DIM .. "no price|r")), {
                        item = rec.b or rec.i, h = 22, iconSize = 16, wrap = true, band = false, indent = 4, tight = true,
                        lead = DIM .. (rec.k and rec.k[1] or "") .. "|r", leadW = 28, rightW = 70,
                        sub = (pl.short or pl.sub) and (DIM .. (pl.short or pl.sub) .. "|r") or nil,
                        itemNote = note,
                        onClick = stepAt and function()
                            st.step = stepAt
                            paintStep() paintList() paintRight()
                        end or nil,
                    })
                end
                R.y = R.y + 2
            end
            recBox:ClearAllPoints()
            recBox:SetPoint("TOPLEFT", first, "TOPLEFT", 0, 2)
            recBox:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", 0, open and -2 or 0)
            recBox:SetFrameLevel(math.max(0, first:GetFrameLevel() - 1))
            recBox:Show()
            R.y = R.y + 8
        end
        if #route.shopping > 0 then
            local head = R:Head("Shopping list", #recs > 0 and nil or 0)
            st.shopSort = st.shopSort or "level"
            for _, it in ipairs(SHOP_SORTS) do if it[1] == st.shopSort then shopDD:SetText(it[2]) end end
            shopDD:ClearAllPoints()
            shopDD:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", -8, 4)
            shopDD:SetFrameLevel(head:GetFrameLevel() + 5)
            shopOut:ClearAllPoints()
            shopOut:SetPoint("RIGHT", shopDD, "LEFT", -10, 0)
            shopOut:SetFrameLevel(head:GetFrameLevel() + 5)
            shopDD:Show() shopOut:Show()
            if Addon.ProfTracker then
                shopTrack:ClearAllPoints()
                shopTrack:SetPoint("RIGHT", shopOut, "LEFT", -6, 0)
                shopTrack:SetFrameLevel(head:GetFrameLevel() + 5)
                shopTrack:Show()
            end
            local shop = {}
            for i, it in ipairs(route.shopping) do shop[i] = it end
            table.sort(shop, function(a, b)
                if st.shopSort == "level" then
                    if (a.first or 999) ~= (b.first or 999) then return (a.first or 999) < (b.first or 999) end
                elseif st.shopSort == "cost" then
                    local function left(it) return math.max(0, it.n - math.min(haveCount(it.id), it.n)) end
                    local x, y = a.made and 0 or (a.each or 0) * left(a), b.made and 0 or (b.each or 0) * left(b)
                    if x ~= y then return x > y end
                elseif st.shopSort == "name" then
                    local x, y = PG.ItemName(a.id), PG.ItemName(b.id)
                    if x ~= y then return x < y end
                end
                if a.n ~= b.n then return a.n > b.n end
                return (a.id or 0) < (b.id or 0)
            end)
            if st.shopDesc then
                local n = #shop
                for i = 1, math.floor(n / 2) do shop[i], shop[n - i + 1] = shop[n - i + 1], shop[i] end
            end
            local countW, needW = 20, 14
            for _, it in ipairs(shop) do
                local a, b = haveParts(it.id, it.n)
                countW = math.max(countW, K.TextWidth(a, 12) + 2)
                needW = math.max(needW, K.TextWidth(b, 12) + 2)
            end
            local function row(it, crafted)
                local on = PG.Tracked(it.id)
                if on then PG.RefreshTracked(it.id, it.n, st.slug) end
                local have = math.min(haveCount(it.id), it.n)
                local still = math.max(0, it.n - have)
                local cost = crafted and haveNeed(it.id, it.n) or (still == 0 and "")
                    or (it.each and money(it.each * still) or (DIM .. "?|r"))
                local note
                if crafted and it.made and it.made.rg then
                    local bits = {}
                    if it.crafts then
                        for i = 1, #it.made.rg, 2 do bits[#bits + 1] = (it.made.rg[i + 1] * it.crafts) .. " " .. PG.ItemName(it.made.rg[i]) end
                        note = Addon.Tr("Craft %dx %s"):format(it.crafts, it.made.n) .. "\n" .. table.concat(bits, ", ")
                    end
                end
                local name = PG.ItemName(it.id)
                local haveT, needT = haveParts(it.id, it.n)
                local line = R:Line(PG.ItemIcon(it.id, st.slug), (still == 0 and DIM or "|cffffffff") .. name .. "|r", cost, {
                    item = it.id, h = 24, iconSize = 16, itemNote = note,
                    mid = not crafted and haveT or nil, midW = countW, mid2 = not crafted and needT or nil, mid2W = needW, rightW = 76,
                    onClick = function()
                        PG.SetTracked(it.id, not on and it.n or nil, st.slug)
                        view.refresh()
                    end,
                })
                if on and line.edge then line.edge:Show() end
            end
            local bought, crafted, vendor = {}, {}, {}
            for _, it in ipairs(shop) do
                if it.made then crafted[#crafted + 1] = it
                -- threads, dyes, vials and the like: any trade supplies vendor has them
                elseif PG.VENDOR_SOLD[it.id] then vendor[#vendor + 1] = it
                else bought[#bought + 1] = it end
            end
            local function done(it) return haveCount(it.id) >= it.n end
            local function sink(list)
                local open, full = {}, {}
                for _, it in ipairs(list) do if done(it) then full[#full + 1] = it else open[#open + 1] = it end end
                for _, it in ipairs(full) do open[#open + 1] = it end
                return open, #full
            end
            local nFull
            bought, nFull = sink(bought)
            head.left:SetText("Shopping list  " .. DIM .. nFull .. "/" .. #bought .. "|r")
            R:Progress(head, #bought > 0 and nFull / #bought or 0)
            local split
            for _, it in ipairs(bought) do
                if done(it) and not split and nFull < #bought then
                    split = true
                    R:Line(nil, DIM .. "Have all|r", "", { h = 20, band = false, size = 10 })
                end
                row(it, false)
            end
            if #vendor > 0 then
                local vFull
                vendor, vFull = sink(vendor)
                local total = 0
                for _, it in ipairs(vendor) do
                    local still = math.max(0, it.n - math.min(haveCount(it.id), it.n))
                    total = total + (it.each or 0) * still
                end
                R:Head("Sold by trade vendors", nil, DIM .. vFull .. "/" .. #vendor .. "|r" .. (total > 0 and ("   " .. money(total)) or ""))
                for _, it in ipairs(vendor) do row(it, false) end
            end
            if #crafted > 0 then
                local cFull
                crafted, cFull = sink(crafted)
                R:Head("Crafted materials", nil, DIM .. cFull .. "/" .. #crafted .. "|r")
                for _, it in ipairs(crafted) do row(it, true) end
            end
        end
        R:Done()
    end
    view.paintRight = paintRight
    view.paintList = paintList

    view.refresh = function()
        pick:Paint()
        local p = PG.Prof(st.slug)
        local skill = PG.Skill(st.slug)
        local top = PG.Cap(st.slug)
        from:SetRange(1, top - 1)
        to:SetRange(2, top)
        -- the start follows your skill as it goes up, unless you picked one yourself
        if skill and not st.fromSet and st.from ~= skill then st.from = skill st.step = nil end
        st.from = math.max(1, math.min(st.from or skill or 1, top - 1))
        st.to = math.max(st.from + 1, math.min(st.to or top, top))
        from:SetValue(st.from)
        to:SetValue(st.to)
        if PG.GATHERING[st.slug] then
            route = nil
            totals:SetCosts(nil, nil, nil, nil, Addon.Tr("%s is levelled by gathering. The trainers are on the Browse tab."):format(Addon.Tr(p.name)))
        else
            route = PG.Route(st.slug, st.from, st.to, { plans = st.mode == "guide" or st.plans, guide = st.mode == "guide" })
            if not st.step then st.step = stepForSkill() end
            local held = 0
            for _, it in ipairs(route.shopping or {}) do
                if it.each and it.n and not it.made then held = held + math.min(haveCount(it.id), it.n) * it.each end
            end
            local mats = math.max(0, (route.total or 0) - held)
            local planCost, unpriced, owned = 0, 0, 0
            for _, rec in ipairs(route.plans or {}) do
                if rec.b and haveCount(rec.b) > 0 then owned = owned + 1
                else
                    local v = PG.PlanPrice(rec)
                    if v then planCost = planCost + v else unpriced = unpriced + 1 end
                end
            end
            totals:SetCosts(mats, route.training or 0, planCost, unpriced,
                (route.unknown > 0 or route.guessed) and "Some prices are estimates until you scan the auction house." or "")
        end
        paintBar()
        bar:SetShown(st.mode == "cost")
        left:ClearAllPoints()
        -- clear of the profession picker (ends at -86) and the cost bar (ends at -132)
        left:SetPoint("TOPLEFT", 0, st.mode == "cost" and -142 or -98)
        left:SetPoint("BOTTOMLEFT", 0, 0)
        paintStep()
        paintList()
        paintRight()
    end
    if Addon.Recipes then Addon.Recipes.OnChange(function() if view:IsVisible() then view.refresh() else view.markDirty() end end) end
    if AH then AH.OnChange(function()
        if not view:IsVisible() then view.markDirty() return end
        if AH.Scanning and AH.Scanning() then paintBar() else view.refresh() end
    end) end
    do
        local inner = view.refresh
        view.refresh = function(...)
            local r = inner(...)
            local mem = lastPicks()
            mem.levelFor = st.slug
            mem.levelFrom = st.fromSet and st.from or nil
            mem.levelTo = st.to
            mem.levelStep = st.step
            return r
        end
    end
    showWhenChanged(view, "Professions: Levelling")
    local bags = CreateFrame("Frame", nil, view)
    bags:RegisterEvent("BAG_UPDATE_DELAYED")
    pcall(bags.RegisterEvent, bags, "SKILL_LINES_CHANGED")
    bags:SetScript("OnEvent", function(self)
        if not view:IsVisible() then view.markDirty() return end
        if self.wait then return end
        self.wait = true
        C_Timer.After(0.4, function()
            self.wait = nil
            if view:IsVisible() then view.refresh() else view.markDirty() end
        end)
    end)
end

function Addon.CreateProfessionsPage(view, kit, mode)
    if mode == "levelling" then buildLevelling(view, kit) else buildBrowse(view, kit) end
end

local pop
local function plainScroll(parent)
    return Addon.UIKit.ScrollFrame(parent)
end
local function buildPop()
    local f = CreateFrame("Frame", "FojjiCoreProfessionsWindow", UIParent)
    f:SetSize(1000, 700)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    K.AboveSettings(f)
    Addon.FreeWindow(f)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    if f.SetResizeBounds then f:SetResizeBounds(860, 560, 1500, 1100) end
    K.Surface(f, "frame", 0.97, "border", 1)
    tinsert(UISpecialFrames, "FojjiCoreProfessionsWindow")
    local db = FojjiCoreDB
    db.profWindow = db.profWindow or {}
    local pos = db.profWindow
    if pos.w then f:SetSize(pos.w, pos.h) end
    if pos.x then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos.x, pos.y) else f:SetPoint("CENTER") end
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(40)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() f:StartMoving() end)
    head:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        -- the small bar remembers its top-right corner; the full window its top-left
        if pos.min then pos.mr, pos.mt = f:GetRight(), f:GetTop()
        else pos.x, pos.y = f:GetLeft(), f:GetTop() end
    end)
    local mark = head:CreateTexture(nil, "OVERLAY")
    mark:SetSize(7, 7)
    mark:SetPoint("LEFT", 18, 0)
    K.solid(mark, "accent", 1)
    if mark.SetRotation then mark:SetRotation(math.rad(45)) end
    local title = K.T(head, 17, "white")
    title:SetPoint("LEFT", mark, "RIGHT", 10, 0)
    title:SetText("Professions")
    if K.Dress then K.Dress(f, head) end
    local close = K.WindowControl(head, "close-cross", 26)
    close:SetPoint("RIGHT", -8, 0)
    close:SetScript("OnClick", function() f:Hide() end)
    -- minimise folds the window down to its title bar; the size it had comes back on restore
    local mini = K.WindowControl(head, "icon-minus", 26)
    mini:SetPoint("RIGHT", close, "LEFT", -4, 0)
    -- window opacity, kept between sessions
    local alphaRow = CreateFrame("Frame", nil, head)
    alphaRow:SetSize(176, 20)
    alphaRow:SetPoint("RIGHT", mini, "LEFT", -16, 0)
    alphaRow:EnableMouse(true)
    do
        local cap = K.T(alphaRow, 11, "dim")
        cap:SetPoint("LEFT", 0, 0)
        cap:SetText("Opacity")
        local pct = K.T(alphaRow, 11, "text")
        pct:SetPoint("RIGHT", 0, 0)
        pct:SetJustifyH("RIGHT")
        pct:SetWidth(36)
        local s = CreateFrame("Slider", nil, alphaRow)
        s:SetPoint("LEFT", cap, "RIGHT", 10, 0)
        s:SetPoint("RIGHT", pct, "LEFT", -8, 0)
        s:SetHeight(16)
        s:SetOrientation("HORIZONTAL")
        s:SetMinMaxValues(30, 100)
        s:SetValueStep(5)
        s:SetObeyStepOnDrag(true)
        s:EnableMouseWheel(true)
        local track = K.solid(s:CreateTexture(nil, "BACKGROUND"), "borderDim", 0.9)
        track:SetPoint("LEFT") track:SetPoint("RIGHT") track:SetHeight(1)
        if K.PixelLine then K.PixelLine(track) end
        local fill = K.solid(s:CreateTexture(nil, "ARTWORK"), "accent", 0.7)
        fill:SetPoint("LEFT") fill:SetHeight(1)
        if K.PixelLine then K.PixelLine(fill) end
        local thumb = s:CreateTexture(nil, "OVERLAY")
        thumb:SetColorTexture(1, 1, 1, 0.85)
        thumb:SetSize(3, 10)
        s:SetThumbTexture(thumb)
        local function show(v)
            pct:SetText(math.floor(v + 0.5) .. "%")
            fill:SetWidth(math.max(1, math.floor((s:GetWidth() or 0) * (v - 30) / 70 + 0.5)))
        end
        local function apply(v)
            v = math.max(30, math.min(100, math.floor(v / 5 + 0.5) * 5))
            pos.alpha = v < 100 and v / 100 or nil
            f:SetAlpha(v / 100)
            show(v)
        end
        s:SetScript("OnValueChanged", function(_, v, user)
            if user then apply(v) else show(math.floor(v / 5 + 0.5) * 5) end
        end)
        s:SetScript("OnMouseWheel", function(self, d)
            local v = math.max(30, math.min(100, (self:GetValue() or 100) + d * 5))
            self:SetValue(v)
            apply(v)
        end)
        s:SetScript("OnSizeChanged", function() show(s:GetValue() or 100) end)
        local start = math.floor((pos.alpha or 1) * 100 + 0.5)
        s:SetValue(start)
        show(start)
        f:SetAlpha(start / 100)
        alphaRow:SetWidth(math.ceil(cap:GetUnboundedStringWidth()) + 10 + 110 + 8 + 36)
    end
    local function tip(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(Addon.TrText(pos.min and "Restore" or "Minimise"))
        GameTooltip:Show()
    end
    mini:HookScript("OnEnter", tip)
    mini:HookScript("OnLeave", function() GameTooltip:Hide() end)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    K.Grip(grip)
    grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        pos.w, pos.h, pos.x, pos.y = f:GetWidth(), f:GetHeight(), f:GetLeft(), f:GetTop()
    end)
    local page = CreateFrame("Frame", nil, f)
    page:SetPoint("TOPLEFT", 16, 4)
    page:SetPoint("BOTTOMRIGHT", -14, 14)
    local items = {}
    if Addon.CreateProfessionsPage then
        items[#items + 1] = { "browse", "Browse" }
        items[#items + 1] = { "tolevel", "Levelling" }
    end
    if Addon.CreateBagsPage then items[#items + 1] = { "bags", "Bags" } end
    if Addon.CreateCooldownsPage then items[#items + 1] = { "cooldowns", "Cooldowns" } end
    if Addon.CreateGuildPage then items[#items + 1] = { "guild", "Guild" } end
    if Addon.CreateSpecsPage then items[#items + 1] = { "specs", "Specialisations" } end
    if Addon.CreateFavorPage then items[#items + 1] = { "favor", "Merchant's Favor" } end
    if Addon.CreateRecipesPage then items[#items + 1] = { "recipes", "My Recipes" } end
    local sub
    sub = K.SubTabs(page, items, function(key) lastPicks().tab = key end)
    local kitP = { Scroll = plainScroll, select = function(key) if sub then sub:Select(key) end end }
    for key, view in pairs(sub.views) do
        local ok, e = pcall(function()
            if key == "browse" then Addon.CreateProfessionsPage(view, kitP, "browse") f.browse = view.browseState
            elseif key == "tolevel" then Addon.CreateProfessionsPage(view, kitP, "levelling")
            elseif key == "recipes" then Addon.CreateRecipesPage(view, kitP)
            elseif key == "bags" then Addon.CreateBagsPage(view, kitP)
            elseif key == "favor" then Addon.CreateFavorPage(view, kitP)
            elseif key == "cooldowns" then Addon.CreateCooldownsPage(view, kitP)
            elseif key == "specs" then Addon.CreateSpecsPage(view, kitP)
            elseif key == "guild" then
                Addon.CreateGuildPage(view, { host = f, popout = true, select = function() sub:Select("guild") end,
                    open = function()
                        Addon.ToggleProfessionsWindow(true)
                        if f.SetMinimised and FojjiCoreDB.profWindow and FojjiCoreDB.profWindow.min then f.SetMinimised(false) end
                        sub:Select("guild")
                    end })
            end
        end)
        if not ok then Addon.Print("Professions window (" .. key .. "): " .. tostring(e)) end
    end
    -- open on the tab you last used
    local lastTab = lastPicks().tab
    if not (lastTab and sub.views[lastTab]) then lastTab = items[1] and items[1][1] end
    sub:Select(lastTab)
    f:HookScript("OnShow", function() if not pos.min then sub:Select(sub.current) end end)
    f.sub = sub
    local MINI_W = 240
    function f.SetMinimised(on, loading)
        local fullW, fullH = pos.w or 1000, pos.h or 700
        -- the top-right corner stays put both ways, so the bar tucks into the window's corner
        local right, top = f:GetRight(), f:GetTop()
        -- on login the frame still sits where the full window was; the bar may have been moved since
        if loading and pos.mr then right, top = pos.mr, pos.mt end
        if not (right and top) then
            if on and pos.mr then right, top = pos.mr, pos.mt
            elseif pos.x then right, top = pos.x + (pos.min and MINI_W or fullW), pos.y end
        end
        pos.min = on or nil
        page:SetShown(not on)
        alphaRow:SetShown(not on)
        grip:SetShown(not on)
        -- the header art hangs below the title bar, so it goes while the window is a bar
        if f.dress and f.dress.band then f.dress.band:SetShown(not on) end
        -- the resize limits would stop the window shrinking, so they're loosened while it's small
        if on then
            if f.SetResizeBounds then f:SetResizeBounds(MINI_W, 40, 1500, 1100) end
            f:SetSize(MINI_W, 40)
        else
            if f.SetResizeBounds then f:SetResizeBounds(860, 560, 1500, 1100) end
            f:SetSize(fullW, fullH)
        end
        if right and top then
            local left = right - (on and MINI_W or fullW)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
            if on then pos.mr, pos.mt = right, top else pos.x, pos.y = left, top end
        end
        mini.glyph:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\" .. (on and "icon-plus" or "icon-minus"))
        if not on and f:IsShown() then sub:Select(sub.current) end
        if mini:IsMouseOver() then tip(mini) end
    end
    mini:SetScript("OnClick", function() f.SetMinimised(not pos.min) end)
    if pos.min then f.SetMinimised(true, true) end
    f:Hide()
    return f
end

function Addon.ToggleProfessionsWindow(show)
    if not pop then pop = buildPop() end
    if show == nil then show = not pop:IsShown() end
    pop:SetShown(show)
    if show then pop:Raise() end
    return pop
end

function Addon.OpenProfessionGuide(name)
    local f = Addon.ToggleProfessionsWindow(true)
    -- the window opens where you left it; a profession is only picked for you when nothing was open before
    if lastPicks().tab then return f end
    local p = name and PG.ForName(name)
    if f.browse and p then f.browse.st.slug = p.slug f.browse.st.sel = nil end
    if f.sub and f.sub.views.browse then f.sub:Select("browse") end
    if f.browse and f.browse.view:IsVisible() then f.browse.view.refresh() end
end

local sideTab
local function themeIcon()
    local key = FojjiCoreDB and FojjiCoreDB.theme
    if not (Addon.ThemeRGB and Addon.ThemeRGB(key)) then key = "sunset" end
    return "Interface\\AddOns\\FojjiCore\\textures\\UI\\chat\\chat-" .. key
end
local function tabPositions()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profTabPositions = FojjiCoreDB.profTabPositions or {}
    return FojjiCoreDB.profTabPositions
end
-- Save offsets in the button's units so a separately scaled window can still move with it.
local function tabOrigin(host)
    local right, top = host:GetRight(), host:GetTop()
    if not (right and top) then return end
    local scale = host:GetEffectiveScale() / sideTab:GetEffectiveScale()
    return right * scale, top * scale, scale
end
local function positionSideTab(host)
    local pos = tabPositions()[sideTab.hostKey]
    if pos and type(pos.x) == "number" and type(pos.y) == "number" then
        sideTab:ClearAllPoints()
        sideTab:SetPoint("TOPLEFT", host, "TOPRIGHT", pos.x, pos.y)
        return
    end
    local right, top, scale = tabOrigin(host)
    local y = -4
    if right and top then
        local height = host:GetHeight() * scale
        -- Poisons can be added separately from the profession tabs after the book opens.
        if host ~= _G.AuctionHouseFrame and host ~= _G.AuctionFrame and select(2, UnitClass("player")) == "ROGUE" then
            y = math.min(y, sideTab:GetHeight() + 4 - height)
        end
        local function look(depth, ...)
            for i = 1, select("#", ...) do
                local c = select(i, ...)
                if c ~= sideTab and c ~= _G.FojjiCoreAuctionScanButton and not (c.IsForbidden and c:IsForbidden()) and c.IsShown and c:IsShown() then
                    local l, r, t, bt = c:GetLeft(), c:GetRight(), c:GetTop(), c:GetBottom()
                    local s = c:GetEffectiveScale() / sideTab:GetEffectiveScale()
                    if l and r and t and bt and l*s < right + 42 and r*s > right and t*s <= top + 8
                        and t*s > top - height and (r-l)*s <= 100 and (t-bt)*s <= 100 then
                        y = math.min(y, math.floor(bt*s - top - 6))
                    elseif depth > 0 and c.GetChildren and (not r or r*s >= right - 12) then
                        look(depth - 1, c:GetChildren())
                    end
                end
            end
        end
        look(2, host:GetChildren())
    end
    sideTab:ClearAllPoints()
    sideTab:SetPoint("TOPLEFT", host, "TOPRIGHT", 2, y)
end
local function placeBelowTabs(host)
    if sideTab.dragging then return end
    positionSideTab(host)
    if Addon.PlacePricesTab then Addon.PlacePricesTab(sideTab) end
end
local function stopTabDrag(self)
    if not self.dragging then return end
    self.dragging = nil
    self:StopMovingOrSizing()
    local right, top = tabOrigin(self.host)
    local x, y = self:GetLeft(), self:GetTop()
    if right and top and x and y then
        tabPositions()[self.hostKey] = { x = math.floor(x - right + 0.5), y = math.floor(y - top + 0.5) }
    end
    placeBelowTabs(self.host)
end
local function placeSideTab(host, key)
    if not sideTab then
        sideTab = CreateFrame("Button", "FojjiCoreProfessionsTab", UIParent)
        sideTab:SetSize(36, 36)
        K.Surface(sideTab, "header", 1, "border", 1)
        sideTab.icon = sideTab:CreateTexture(nil, "ARTWORK")
        sideTab.icon:SetSize(26, 26)
        sideTab.icon:SetPoint("CENTER")
        sideTab:SetMovable(true)
        sideTab:SetClampedToScreen(true)
        sideTab:RegisterForDrag("LeftButton")
        sideTab:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        sideTab:SetScript("OnDragStart", function(self)
            if InCombatLockdown() then return end
            if GameTooltip then GameTooltip:Hide() end
            self.dragging = true
            self:StartMoving()
        end)
        sideTab:SetScript("OnDragStop", stopTabDrag)
        sideTab:SetScript("OnHide", stopTabDrag)
        sideTab:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                if not InCombatLockdown() then
                    tabPositions()[self.hostKey] = nil
                    placeBelowTabs(self.host)
                end
                return
            end
            if pop and pop:IsShown() then pop:Hide() return end
            local host = self.host
            if host and (host == _G.AuctionHouseFrame or host == _G.AuctionFrame) then
                -- from the auction house, open on Browse, where the prices and the price search are
                Addon.ToggleProfessionsWindow(true)
                return
            end
            Addon.OpenProfessionGuide(Addon.Recipes and Addon.Recipes.current)
        end)
        sideTab:SetScript("OnEnter", function(self)
            self.bd:Set("accent", 1)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Addon.TrText("FojjiCore Professions"), 1, 1, 1)
                GameTooltip:AddLine(Addon.TrText("Drag to move. Right-click to reset."), 0.75, 0.78, 0.82, true)
                GameTooltip:Show()
            end
        end)
        sideTab:SetScript("OnLeave", function(self) self.bd:Set("border", 1) if GameTooltip then GameTooltip:Hide() end end)
    end
    local kit = Addon.DJ and Addon.DJ.Kit
    if kit and kit.Logo then kit.Logo(sideTab.icon) else sideTab.icon:SetTexture(themeIcon()) end
    sideTab:SetParent(UIParent)
    sideTab:SetFrameStrata("HIGH")
    sideTab:SetFrameLevel(50)
    stopTabDrag(sideTab)
    sideTab.host, sideTab.hostKey = host, key
    sideTab:Show()
    placeBelowTabs(host)
    -- the window's own side tabs can arrive a moment after it opens
    if C_Timer and C_Timer.After then C_Timer.After(0.2, function() if sideTab.host == host and host:IsShown() then placeBelowTabs(host) end end) end
end
local HOSTS = { "ProfessionsBookFrame", "ProfessionsFrame", "TradeSkillFrame", "CraftFrame", "AuctionHouseFrame", "AuctionFrame" }
local hooked = {}
local function hookHosts()
    for _, name in ipairs(HOSTS) do
        local frame = _G[name]
        if frame and not hooked[frame] and frame.HookScript then
            hooked[frame] = true
            frame:HookScript("OnShow", function(self) placeSideTab(self, name) end)
            frame:HookScript("OnHide", function(self)
                if not sideTab or sideTab.host ~= self then return end
                sideTab:Hide()
                for i = #HOSTS, 1, -1 do
                    local other = _G[HOSTS[i]]
                    if other and other ~= self and other:IsVisible() then placeSideTab(other, HOSTS[i]) return end
                end
            end)
            if frame:IsShown() then placeSideTab(frame, name) end
        end
    end
end
local hookFrame = CreateFrame("Frame")
hookFrame:RegisterEvent("ADDON_LOADED")
hookFrame:RegisterEvent("PLAYER_LOGIN")
hookFrame:RegisterEvent("TRADE_SKILL_SHOW")
pcall(hookFrame.RegisterEvent, hookFrame, "CRAFT_SHOW")
pcall(hookFrame.RegisterEvent, hookFrame, "AUCTION_HOUSE_SHOW")
hookFrame:SetScript("OnEvent", function() pcall(hookHosts) end)
