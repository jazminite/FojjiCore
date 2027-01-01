local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end

-- The Battlegrounds page in the FojjiCore window, in three tabs:
--   Battlegrounds  the windows inside a battleground, for all of them or one at a time
--   Queues         the guild queue and the queue bars
--   General        on or off, other battlegrounds, positions and the history
function Addon.CreateBattlegroundsPage(page, UI)
    local K = Addon.UIKit
    local db = BG.Store()
    local NAME = { AB = "Arathi Basin", DS = "Darkspear Islands", WSG = "Warsong Gulch", AV = "Alterac Valley" }
    local function redraw()
        if BG.Hud.chart then BG.Hud.chart.laid = nil end
        BG.Redraw()
        BG.Place("hud") BG.Place("bars") BG.Place("queue")
        BG.Bars.changed = true
    end
    local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end

    -- which battleground's settings the Battlegrounds tab shows: nil for All
    local sel
    local function cfg() return BG.CfgFor(sel) end
    local function where(key) return BG.PER[key] and cfg() or db end
    local repaint
    local function get(key) return function() return where(key)[key] end end
    local function set(key) return function(v) where(key)[key] = v redraw() if repaint then repaint() end end end

    -- the preview runs while the Battlegrounds tab is up, and stops when it isn't
    -- the preview: a button on the Battlegrounds tab; it stops when you leave the tab or the page
    local head
    local function previewOff() if BG.Previewing() then BG.Leave() end if head and head.paintPrev then head.paintPrev() end end
    local sub = K.SubTabs(page, { { "bg", "Battlegrounds" }, { "queues", "Queues" }, { "general", "History" } }, function(key)
        if key ~= "bg" then previewOff() end
        if head and head.prev then head.prev:SetShown(key == "bg") end
        if head and head.reset then head.reset:SetShown(key == "bg" and head.own and true or false) end
    end)
    local grids = {}

    ---------------------------------------------------------------- Battlegrounds
    local view = sub.views.bg
    local HEAD = 66 + 14   -- the boxes
    head = CreateFrame("Frame", nil, view)
    head:SetPoint("TOPLEFT", 0, -46)
    head:SetPoint("TOPRIGHT", -18, -46)
    head:SetHeight(HEAD)
    local g = K.Grid(view, -(46 + HEAD - 8), UI)
    grids[#grids + 1] = g

    -- every per-battleground row: an orange dot when this battleground differs from All, and a
    -- right-click that puts it back
    local marks = {}
    local function show(v)
        if type(v) == "boolean" then return v and "On" or "Off" end
        if type(v) == "number" then return (v % 1 == 0) and tostring(v) or ("%.2f"):format(v) end
        if type(v) == "string" then return v:sub(1, 1):upper() .. v:sub(2) end
        return tostring(v)
    end
    local function differs(key)
        local p = sel and BG.Own(sel)
        return p and p[key] ~= nil and p[key] ~= db[key] or false
    end
    local function mark(r, key)
        if not r then return r end
        r.dot = K.solid(r:CreateTexture(nil, "OVERLAY"), "accent", 1)
        r.dot:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc")
        r.dot:SetSize(6, 6)
        r.dot:SetPoint("RIGHT", r.label, "LEFT", -4, 0)
        r.dot:Hide()
        local click = r:GetScript("OnMouseUp")
        r:SetScript("OnMouseUp", function(self, button)
            if button == "RightButton" then
                if differs(key) then
                    BG.Own(sel)[key] = db[key]
                    redraw()
                    repaint()
                    for _, gg in ipairs(grids) do gg:Refresh() end
                end
                return
            end
            if click then click(self, button) end
        end)
        r:HookScript("OnEnter", function(self)
            if not (differs(key) and GameTooltip) then return end
            if not GameTooltip:IsOwned(self) then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(Addon.TrText(self.label:GetText() or ""), 1, 1, 1)
            end
            GameTooltip:AddLine(Addon.Tr("All uses %s. Right-click to match it."):format(show(db[key])), 1, 0.58, 0.25, true)
            GameTooltip:Show()
        end)
        marks[#marks + 1] = { r = r, key = key }
        return r
    end

    -- the boxes: All, then each battleground with its Mark of Honor
    local TABS = { false, "AB", "DS", "WSG", "AV" }
    local BOX = 66
    head.tabs = {}
    for i, key in ipairs(TABS) do
        local b = CreateFrame("Button", nil, head)
        b.key = key or nil
        b.bg = K.solid(b:CreateTexture(nil, "BACKGROUND"), "panel", 0.97)
        b.bg:SetAllPoints()
        b.tint = b:CreateTexture(nil, "BACKGROUND", nil, 1)
        b.tint:SetTexture(K.WHITE)
        b.tint:SetAllPoints()
        b.edges = {}
        for j, pts in ipairs({ { "TOPLEFT", "TOPRIGHT", "h" }, { "BOTTOMLEFT", "BOTTOMRIGHT", "h" }, { "TOPLEFT", "BOTTOMLEFT", "v" }, { "TOPRIGHT", "BOTTOMRIGHT", "v" } }) do
            local t = b:CreateTexture(nil, "BORDER")
            t:SetTexture(K.WHITE)
            t:SetPoint(pts[1]) t:SetPoint(pts[2])
            b.edges[j] = t
        end
        K.Edges(unpack(b.edges))
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetSize(28, 28)
        b.icon:SetPoint("TOP", 0, -9)
        Addon.UIKit.Crop(b.icon)
        b.icon:SetTexture(key and BG.MarkIcon(key) or "Interface\\Icons\\INV_BannerPVP_02")
        b.name = K.T(b, 12, "text", "CENTER")
        b.name:SetPoint("BOTTOM", 0, 8)
        -- a dot in the corner: this battleground has settings of its own
        b.own = K.solid(b:CreateTexture(nil, "OVERLAY"), "accent", 1)
        b.own:SetTexture("Interface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc")
        b.own:SetSize(7, 7)
        b.own:SetPoint("TOPRIGHT", -6, -6)
        b:SetScript("OnEnter", function(self) self.hover = true repaint() end)
        b:SetScript("OnLeave", function(self) self.hover = nil repaint() end)
        b:SetScript("OnClick", function(self)
            sel = self.key
            -- the preview follows: a battleground's box shows that battleground
            if sel and BG.Previewing() and BG.Previewing() ~= sel then BG.Preview(sel, true) end
            repaint()
            g:Refresh()
        end)
        head.tabs[i] = b
    end
    -- beside Preview: going back to All, when a battleground has its own
    head.reset = K.Button(sub.strip, "Use All", 100, 24)
    head.reset:SetScript("OnClick", function()
        if sel then BG.SetOwn(sel, false) end
        redraw()
        repaint()
        g:Refresh()
    end)
    K.Tip(head.reset, "Use All", "Clear this battleground’s overrides and use the shared settings.")
    local stopWidth = K.TextWidth("Stop preview", K.Style.type.body, sub.strip) + K.Style.icon.small + 27
    head.prev = K.Button(sub.strip, "Preview", math.max(120, stopWidth), 24, nil, "icon-eye")
    head.prev:SetPoint("RIGHT", sub.strip, "RIGHT", 0, 2)
    head.prev:SetScript("OnClick", function()
        if BG.Previewing() then
            BG.Leave()
        elseif BG.state then
            Addon.Print("Leave the battleground to start a preview.")
        else
            BG.Preview(sel or "AB", true)
        end
        head.paintPrev()
    end)
    K.Tip(head.prev, "Preview", "Shows the battleground picked below with sample data, so you can see each change.")
    function head.paintPrev()
        local on = BG.Previewing() and true or false
        head.prev.label:SetText(on and "Stop preview" or "Preview")
    end

    repaint = function()
        local w = head:GetWidth() or 600
        if w < 50 then w = 600 end
        local gap = 8
        local bw = math.floor((w - gap * (#TABS - 1)) / #TABS)
        for i, b in ipairs(head.tabs) do
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", (i - 1) * (bw + gap), 0)
            b:SetSize(bw, BOX)
            local full = b.key and NAME[b.key] or "All battlegrounds"
            b.name:SetText(K.PickFit(bw - 12, 12, full, b.key or "All"))
            local on = b.key == sel
            local er, eg, eb = K.C(on and "accent" or "borderDim")
            for _, t in ipairs(b.edges) do t:SetVertexColor(er, eg, eb, on and 1 or (b.hover and 0.9 or 0.6)) end
            local tr, tg, tb = K.C("accent")
            b.tint:SetVertexColor(tr, tg, tb, on and 0.12 or (b.hover and 0.05 or 0))
            b.name:SetColorName(on and "white" or (b.hover and "text" or "dim"))
            b.icon:SetDesaturated(not on and not b.hover)
            b.icon:SetAlpha((on or b.hover) and 1 or 0.75)
            b.own:SetShown(b.key ~= nil and BG.Own(b.key) ~= nil)
        end
        local own = sel and BG.Own(sel)
        head.paintPrev()
        head.reset:ClearAllPoints()
        head.reset:SetPoint("RIGHT", head.prev, "LEFT", -8, 0)
        head.own = own and true or false
        head.reset:SetShown(head.own and head.prev:IsShown())
        for _, m in ipairs(marks) do m.r.dot:SetShown(differs(m.key)) end
    end
    head:SetScript("OnSizeChanged", function() repaint() end)

    g:Section("Map window")
    mark(g:Toggle("Show the map window", get("hud"), set("hud"), "The window with the score, the map and the flag carriers."), "hud")
    g:Gate()
    mark(g:Toggle("Win prediction", get("predict"), set("predict"), "Arathi Basin and Darkspear Islands: who wins, when, and the likely final score. Captures still running are counted."), "predict")
    mark(g:Toggle("Flag carriers and their health", get("carriers"), set("carriers")), "carriers")
    g:Column()
    mark(g:Toggle("Alterac Valley generals", get("generals"), set("generals"), "Their health, once you or a team mate has one in sight."), "generals")
    mark(g:Slider("Scale", 0.6, 1.6, 0.05, get("scale"), set("scale"), function(v) return ("%.2f"):format(v) end), "scale")
    mark(g:Slider("Background", 0.3, 1, 0.05, get("backdrop"), set("backdrop"), pct), "backdrop")

    g:Section("Map")
    mark(g:Toggle("Show the map", get("map"), set("map"), "The map inside the window. Off leaves the score."), "map")
    g:Gate()
    mark(g:Toggle("Capture timers", get("captureTimers"), set("captureTimers"), "Beside whatever is under attack."), "captureTimers")
    mark(g:Toggle("Team mates", get("teamDots"), set("teamDots")), "teamDots")
    mark(g:Toggle("Flags", get("flagsOnMap"), set("flagsOnMap")), "flagsOnMap")
    g:Column()
    mark(g:Slider("Map size", 170, 440, 10, get("mapSize"), set("mapSize")), "mapSize")
    mark(g:Slider("Map art", 0.3, 1, 0.05, get("artAlpha"), set("artAlpha"), pct), "artAlpha")
    mark(g:Segment("Map style", { "Dark", "Colour" },
        function() return cfg().mapStyle == "colour" and 2 or 1 end,
        function(i) cfg().mapStyle = i == 2 and "colour" or "dark" redraw() repaint() end, 150,
        "Dark dims the map. Colour keeps the original colours."), "mapStyle")
    local NAMES = { "auto", "all", "off" }
    mark(g:Segment("Objective names", { "Auto", "All", "Off" },
        function() for i, k in ipairs(NAMES) do if cfg().names == k then return i end end return 1 end,
        function(i) cfg().names = NAMES[i] or "auto" redraw() repaint() end, 180,
        "Auto shows the names where there is room for them. In Alterac Valley only the capture timers stand on the map, and the names come up while the mouse is on it."), "names")

    g:Section("Timer bars")
    mark(g:Toggle("Show timer bars", get("bars"), set("bars")), "bars")
    g:Gate()
    mark(g:Toggle("Spirit healer", get("spiritBar"), set("spiritBar"), "The next wave, while you are dead."), "spiritBar")
    mark(g:Toggle("Flags returning", get("flagBar"), set("flagBar")), "flagBar")
    mark(g:Toggle("Start of the battle", get("startBar"), set("startBar")), "startBar")
    mark(g:Toggle("Hide the game's countdown", get("hideGameStart"), set("hideGameStart"), "The countdown in the middle of the screen, while the start bar is showing."), "hideGameStart")
    mark(g:Slider("Bar width", 150, 340, 10, get("barWidth"), set("barWidth")), "barWidth")

    g:Section("Enemy team")
    mark(g:Toggle("Show the enemy team", get("enemies"), set("enemies"), "Arathi Basin, Darkspear Islands and Warsong Gulch. Alterac Valley has too many."), "enemies")
    g:Gate()
    mark(g:Toggle("Health", get("enemyHealth"), set("enemyHealth"), "Shown for enemies you or your team can see: targets, nameplates, mouseover."), "enemyHealth")
    mark(g:Toggle("Click a name to target", get("clickTarget"), function(v)
        cfg().clickTarget = v
        BG.Enemies.needSync = true
        redraw()
        repaint()
    end, "Set up outside combat. Someone who joins mid-fight can be clicked once the fight is over."), "clickTarget")
    g:Column()
    mark(g:Slider("Width", 110, 240, 5, get("enemyWidth"), set("enemyWidth")), "enemyWidth")
    mark(g:Slider("Keep last health", 0, 15, 1, get("keepSeen"), set("keepSeen"), function(v) return v == 0 and "off" or (v .. "s") end,
        "How long to show an enemy’s last known health after they leave sight.", 180), "keepSeen")

    ---------------------------------------------------------------- Queues
    local q = K.Grid(sub.views.queues, -38, UI)
    grids[#grids + 1] = q
    local function queue(key) return function(v)
        db[key] = v
        BG.Queue.Sample(BG.Previewing() and true or false)
        BG.Queue.Read(GetTime())
        redraw()
    end end
    q:Section("Guild queue")
    q:Toggle("Show the guild queue", get("guildQueue"), queue("guildQueue"),
        "A small window while you are queued: your own queue, and the guildmates who are queued too.")
    q:Gate()
    q:Toggle("Share my queue", get("queueShare"), queue("queueShare"),
        "Tells your guild what you are queued for. Turn it off to only see others.")
    q:Toggle("Only battlegrounds I'm queued for", get("queueSame"), queue("queueSame"), "Leaves out guildmates who are waiting for a different battleground from you.")
    q:Toggle("Show when nobody else is queued", get("queueAlone"), queue("queueAlone"))
    q:Column()
    q:Toggle("Show the estimate", get("queueEstimate"), queue("queueEstimate"))
    q:Toggle("Sound when someone joins my queue", get("queueSound"), queue("queueSound"))
    q:Slider("Guildmates shown", 5, 40, 5, get("queueRows"), queue("queueRows"))
    q:Section("Queue bars")
    q:Toggle("Queue bar", get("queueBar"), set("queueBar"), "Time waited, against the game's estimate.")
    q:Toggle("Time left to enter", get("enterBar"), set("enterBar"))
    q:Gate()
    q:Column()
    q:Toggle("Sound at 10 seconds left to enter", get("enterSound"), set("enterSound"))

    ---------------------------------------------------------------- General
    local gen = K.Grid(sub.views.general, -38, UI)
    grids[#grids + 1] = gen
    gen:Section("History")
    gen:Button("Past matches", "History", function() BG.Log.Toggle(true) end, 150, "Results, scores, honour and how often you win each battleground.")
    gen:Column()
    gen:Toggle("Keep a history", get("history"), set("history"), "Records each match you finish.")
    gen:Gate()
    gen:Slider("Matches kept", 20, 300, 10, get("historyKeep"), set("historyKeep"))

    ---------------------------------------------------------------- showing it
    local function refreshAll()
        repaint()
        for _, gg in ipairs(grids) do gg:Refresh() end
    end
    page:HookScript("OnShow", function()
        refreshAll()
        K.repaint()
    end)
    page:HookScript("OnHide", previewOff)
    page.bgGrid = { Refresh = function() refreshAll() end }
    page.bgGrids = grids
    page.bgStrip = head
    page.bgTabs = sub
    Addon.bgPage = page
    sub:Select("bg")
    refreshAll()
end
