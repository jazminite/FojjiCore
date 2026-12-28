local Addon = FojjiCoreNS
if not Addon then return end

local function fitColumns(g)
    local need
    local function fit()
        if not need then return end
        local cols = g.scroll:GetWidth() >= need and 2 or 1
        if g.cols == cols then return end
        g.cols = cols
        g:Layout()
    end
    g.refresh[#g.refresh + 1] = function()
        need = 760
        for _, it in ipairs(g.items) do
            local row = it.f
            if it.kind == "row" and row.control then
                local label = Addon.UIKit.TextWidth(row.label:GetText(), 13, row)
                need = math.max(need, 8 + 2 * (label + (row.snug or row.control:GetWidth()) + 46))
            end
        end
        fit()
    end
    g.scroll:HookScript("OnSizeChanged", fit)
end

local function buildTimer(page, UI, strip)
    local SR = FojjiCore.Speedrun
    local D = Addon.SRData
    local Menu = Addon.OptionsMenu
    local K = Addon.UIKit
    local SharedMedia = LibStub("LibSharedMedia-3.0")
    local db = SR:GetStore()

    local function Changed() SR:Notify() end
    local function get(key) return function() return db[key] end end
    local function set(key, after) return function(v) db[key] = v if after then after(v) end Changed() end end
    local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end

    local actions = CreateFrame("Frame", nil, page)
    actions:SetPoint("RIGHT", strip, "RIGHT", 0, 3)
    local demo = UI.Button(actions, "Demo run", math.max(84, K.TextWidth("Stop demo", 13) + 18))
    demo:SetPoint("LEFT")
    demo:SetHeight(26)
    local function demoRunning() return SR.run and SR.run.demo and SR.state ~= "idle" end
    demo:SetScript("OnClick", function()
        if demoRunning() then SR:Reset(true) else SR:Demo() end
    end)
    local preview = UI.Button(actions, "Preview", math.max(102, K.TextWidth("Close preview", 13) + 18, K.TextWidth("Hide timer", 13) + 18))
    preview:SetPoint("LEFT", demo, "RIGHT", 6, 0)
    preview:SetHeight(26)
    preview:SetScript("OnClick", function()
        SR:TogglePreview()
    end)
    local recenter = UI.Button(actions, "Reset position", 104)
    recenter:SetPoint("LEFT", preview, "RIGHT", 6, 0)
    recenter:SetHeight(26)
    recenter:SetScript("OnClick", function() if Addon.SRUI then Addon.SRUI.ResetPosition() end end)

    actions:SetSize(demo:GetWidth() + preview:GetWidth() + recenter:GetWidth() + 12, 26)
    if not strip.endControl or actions:GetWidth() > strip.endControl:GetWidth() then strip:SetEndControl(actions) end

    local g = K.Grid(page, -38, UI)

    g:Section("Speedrun Timer")
    g:Toggle("Use the Speedrun Timer", function() return not db.disabled end, function(v) SR:SetDisabled(not v) end)
    if g.Gate then g:Gate() end
    -- the same kind of picker as the Group XP window and the dungeon bar
    local WHEN = { "always", "instance", "run", "never" }
    g:Segment("Show", { "Always", "In instances", "During a run", "Never" },
        function()
            for i, k in ipairs(WHEN) do if k == db.visibility then return i end end
            return nil
        end,
        function(i) db.visibility = WHEN[i] Changed() end, 340,
        "In instances: raids and dungeons. During a run: only while the timer runs. Never: the timer still works, it just isn't shown.")
    g:Column()
    g:Slider("Hide it after a run ends", 0, 120, 5, get("hideAfterFinish"), set("hideAfterFinish"),
        function(v) return v == 0 and "stay" or (v .. "s") end, "0 keeps it up. A running or finished run always keeps it visible until you reset it.")

    g:Section("Timer rules")
    g:Choice("Start the timer", {
        { "combat", "On the first combat inside" },
        { "pull", "On the first boss pull" },
        { "instance", "When I enter the instance" },
        { "manual", "Only when I press Start" },
    }, get("startMode"), set("startMode"), 230)
    g:Choice("Finish the run", {
        { "final", "At the dungeon total / final boss" },
        { "all", "At the dungeon total / all bosses" },
        { "manual", "Only when I press Stop" },
    }, get("finishMode"), set("finishMode"), 230)
    g:Column()
    g:Toggle("Reset when I leave the group", get("resetOnLeave"), set("resetOnLeave"))
    g:Toggle("Reset when I enter a different instance", get("resetOnZone"), set("resetOnZone"))
    g:Toggle("Follow the leader's start and reset", get("follow"), set("follow"), "The leader's and assistants'. Dying and running back never resets the timer.")

    g:Section("Layout")
    g:Segment("View", { "Full route", "Combat focus" },
        function() return db.collapsed and 2 or 1 end, function(i) db.collapsed = i == 2 Changed() end, 240)
    g:Toggle("Instance artwork", get("instanceArt"), set("instanceArt"))
    g:Toggle("Instance name and boss count", get("statusLine"), set("statusLine"))
    g:Toggle("Show controls", get("buttons"), set("buttons"))
    g:Toggle("Show the border", get("border"), set("border"))
    g:Toggle("Show tenths of a second", function() return (db.decimals or 0) > 0 end, function(v) db.decimals = v and 1 or 0 Changed() end)
    g:Toggle("Expand upwards", get("growUp"), set("growUp"))
    g:Toggle("Lock position", get("locked"), set("locked"))
    g:Column()
    g:Slider("Scale", 0.5, 1.8, 0.05, get("scale"), set("scale"), function(v) return ("%.2f"):format(v) end)
    g:Slider("Width", 150, 420, 5, get("width"), set("width"))
    g:Slider("Timer text size", 10, 40, 1, get("timerSize"), set("timerSize"))
    g:Slider("Header text size", 8, 18, 1, get("headerSize"), set("headerSize"))
    g:Slider("Boss text size", 8, 16, 1, get("textSize"), set("textSize"))
    g:Slider("Window opacity", 0.3, 1, 0.05, get("alpha"), set("alpha"), pct)
    g:Slider("Background opacity", 0, 1, 0.05, get("bgAlpha"), set("bgAlpha"), pct)
    g:Slider("Header opacity", 0, 1, 0.05, get("headerAlpha"), set("headerAlpha"), pct)

    g:Section("Appearance")
    local function fonts()
        local list = {}
        for _, name in ipairs(SharedMedia:List("font") or {}) do list[#list + 1] = { name, name } end
        table.sort(list, function(a, b) return a[2]:lower() < b[2]:lower() end)
        if #list == 0 then list[1] = { "Expressway", "Expressway" } end
        return list
    end
    local COLOURS = {
        { "theme", "Follow the window theme" },
        { "blue", "Blue" }, { "red", "Red" }, { "jade", "Jade" },
        { "violet", "Violet" }, { "gold", Addon.TrAs("Gold", "colour") }, { "white", "White" },
    }
    g:Choice("Timer font", fonts, get("timerFont"), set("timerFont"), 200)
    g:Choice("Text font", fonts, get("font"), set("font"), 200)
    g:Color("Background colour", get("bgColor"), set("bgColor"), { 0.071, 0.075, 0.082 })
    g:Color("Header background colour", get("headerColor"), set("headerColor"), { 0.090, 0.094, 0.104 })
    g:Column()
    g:Choice("Accent colour", COLOURS, get("accent"), set("accent"), 200)
    g:Toggle("Colour the boss I'm fighting", get("colorEngaged"), set("colorEngaged"))
    g:Choice("Colour for the current fight", COLOURS, get("engagedColor"), set("engagedColor"), 200)

    g:Section("Boss list")
    g:Choice("Order", {
        { "route", "Raid order" },
        { "kills", "Order killed" },
    }, get("order"), set("order"), 200)
    g:Choice("Row style", {
        { "clean", "Highlight current boss" },
        { "tint", "Tinted rows (green / red)" },
        { "minimal", "Minimal (coloured text only)" },
    }, get("rowStyle"), set("rowStyle"), 200)
    g:Toggle("Show bosses I haven't killed yet", get("showUnkilled"), set("showUnkilled"))
    g:Toggle("Show boss icons", get("icons"), set("icons"))
    g:Toggle("Show pull counts", get("attempts"), set("attempts"))
    g:Column()
    g:Slider("Row height", 12, 30, 1, get("rowHeight"), set("rowHeight"))
    g:Slider("Rows before it scrolls", 0, 20, 1, get("maxRows"), set("maxRows"),
        function(v) return v == 0 and "all" or tostring(v) end, "Scroll the list with the mouse wheel. It follows the boss you pull.")

    g:Section("Boss order")
    local orderKey
    for _, key in ipairs(D.order) do if not D.raids[key].dynamic and D.InMode(key) then orderKey = key break end end
    local function raidName() local raid = D.raids[orderKey] return raid and raid.name or "No raids available" end
    local raidPick = Menu.Button(UI, page, 240, 24)
    local orderRow = g:Custom("Raid", raidPick, 240, "The order its bosses show in. Dungeons and unlisted raids show bosses in the order you kill them.")
    local orderBox = CreateFrame("Frame")
    g:Wide(orderBox, 30)
    local orderItem = g.items[#g.items]
    local orderRows = {}
    local orderReset = UI.Button(orderBox, "Reset to the default order", 190)
    orderReset:SetHeight(24)
    local function RenderOrder()
        local raid = D.raids[orderKey]
        local bosses = raid and D.OrderedBosses(raid, db.bossOrder[orderKey]) or {}
        local half = math.ceil(#bosses / 2)
        local w = math.max(300, (orderBox:GetWidth() or 600))
        local colW = math.floor((w - 8) / 2)
        for index, boss in ipairs(bosses) do
            local row = orderRows[index]
            if not row then
                row = CreateFrame("Frame", nil, orderBox)
                row:SetHeight(26)
                row.bg = K.solid(row:CreateTexture(nil, "BACKGROUND"), "panel", 0.85)
                row.bg:SetAllPoints()
                row.num = K.T(row, 12, "dim")
                row.num:SetPoint("LEFT", 12, 0)
                row.name = K.T(row, 13, "text")
                row.name:SetPoint("LEFT", 36, 0)
                row.name:SetPoint("RIGHT", -62, 0)
                row.up = K.Button(row, "", 26, 22, nil, "icon-chevron-up")
                row.up:SetPoint("RIGHT", -32, 0)
                row.down = K.Button(row, "", 26, 22, nil, "icon-chevron-down")
                row.down:SetPoint("RIGHT", -4, 0)
                orderRows[index] = row
            end
            row.num:SetText(index)
            row.name:SetText(boss.name)
            row.up:SetScript("OnClick", function() SR:MoveBoss(orderKey, boss.id, -1) RenderOrder() end)
            row.down:SetScript("OnClick", function() SR:MoveBoss(orderKey, boss.id, 1) RenderOrder() end)
            row.up:SetShown(index > 1)
            row.down:SetShown(index < #bosses)
            local right = index > half
            local r = right and (index - half - 1) or (index - 1)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", right and (colW + 8) or 0, -(r * 30))
            row:SetWidth(colW)
            row:Show()
        end
        for index = #bosses + 1, #orderRows do orderRows[index]:Hide() end
        local h = half * 30
        local custom = db.bossOrder[orderKey] ~= nil
        orderReset:SetShown(custom)
        orderReset:ClearAllPoints()
        orderReset:SetPoint("TOPLEFT", 0, -(h + 4))
        if custom then h = h + 34 end
        orderBox:SetHeight(math.max(10, h))
        orderItem.h = math.max(10, h)
        raidPick:SetLabel(raidName())
        g:Layout()
    end
    orderReset:SetScript("OnClick", function() SR:SetBossOrder(orderKey, nil) RenderOrder() end)
    raidPick:SetLabel(raidName())
    raidPick:SetScript("OnClick", function(self)
        Menu.Open(self, function()
            local list = {}
            for _, key in ipairs(D.order) do
                local raid = D.raids[key]
                if not raid.dynamic and D.InMode(key) then
                    list[#list + 1] = { text = raid.name, tag = Addon.IsForever and (raid.expansion == "Dungeon" and "Dungeon" or "Raid") or raid.expansion, checked = key == orderKey, onClick = function()
                        orderKey = key
                        RenderOrder()
                    end }
                end
            end
            return list
        end, { maxRows = 12 })
    end)
    orderBox:SetScript("OnSizeChanged", function() if orderBox:IsVisible() then RenderOrder() end end)
    g.refresh[#g.refresh + 1] = RenderOrder
    if not orderKey then orderRow:Hide() end

    local function UpdateStatus()
        local on = demoRunning() and true or false
        if demo.on ~= on then
            demo.on = on
            demo.label:SetText(on and "Stop demo" or "Demo run")
            demo:SetKind(on and "primary" or "ghost")
        end
        local label = SR.preview and (SR.showOnly and "Hide timer" or "Close preview") or "Preview"
        if preview.lastLabel ~= label then
            preview.lastLabel = label
            preview.label:SetText(label)
        end
    end
    local acc = 0
    page:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc > 0.25 then acc = 0 UpdateStatus() end
    end)
    fitColumns(g)
    page:HookScript("OnShow", function() g:Refresh() UpdateStatus() end)
    page:HookScript("OnHide", function() Menu.Close() end)
    g:Refresh()
    UpdateStatus()
end

local function timeText(t)
    if not t then return "" end
    local total = math.floor(t * 1000 + 0.5)
    local whole, ms = math.floor(total / 1000), total % 1000
    local suffix = ms > 0 and string.format(".%03d", ms):gsub("0+$", "") or ""
    return FojjiCore.Speedrun.FormatTime(whole) .. suffix
end

local function buildBenchmarks(g)
    local SR, D, K = FojjiCore.Speedrun, Addon.SRData, Addon.UIKit
    if not Addon.ForeverClient or not D.raids[3052] or not D.raids[2981] then return end
    local keys = { 3052, 2981 }
    local key = SR.route and SR.route.key == 2981 and 2981 or 3052
    local db, drafts, fields = SR:GetStore(), {}, {}
    local panel = CreateFrame("Frame", nil, g.body)
    g:Wide(panel, 400)
    local item = g.items[#g.items]
    local rows, changing, refresh, loadRaid = {}, false
    local function caption(parent, label, size, colour, side)
        local fs = K.T(parent, size, colour, side)
        fs:SetText(label)
        return fs
    end
    local function focus(input)
        input.box:SetFocus()
        input.box:HighlightText()
    end
    local function input(parent, n, limit)
        local field = K.Input(parent)
        field:SetHeight(26)
        local edit = field.box
        edit:SetMaxLetters(limit)
        local function nextBox()
            local at = n + (IsShiftKeyDown() and -1 or 1)
            if fields[at] then focus(fields[at]) else edit:ClearFocus() end
        end
        edit:SetScript("OnTabPressed", nextBox)
        edit:SetScript("OnEnterPressed", nextBox)
        edit:HookScript("OnEditFocusGained", function()
            local scroll = g.scroll
            if not (scroll:GetTop() and field:GetTop()) then return end
            local by = field:GetTop() - scroll:GetTop() + 6
            if by < 0 then by = math.max(0, scroll:GetBottom() + 6 - field:GetBottom())
            else by = -by end
            if by ~= 0 then scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() + by))) end
        end)
        return field
    end
    local function draft()
        local saved = SR:GetBenchmark(key)
        local d = drafts[key]
        if not d or d.saved ~= saved then
            d = { saved = saved, title = saved and saved.label or "", pulls = {}, kills = {} }
            if saved then
                for id, t in pairs(saved.pulls) do d.pulls[id] = timeText(t) end
                for id, t in pairs(saved.splits) do d.kills[id] = timeText(t) end
            end
            drafts[key] = d
        end
        return d
    end
    local pick = K.Segmented(panel, { D.raids[keys[1]].name, D.raids[keys[2]].name }, function(index)
        loadRaid(keys[index])
    end)
    pick:SetPoint("TOPLEFT", 0, -4)
    pick:SetWidth(286)
    local active = caption(panel, "", 12, "accent", "RIGHT")
    active:SetPoint("TOPLEFT", pick, "TOPRIGHT", 12, -8)
    active:SetPoint("TOPRIGHT", -4, -12)
    active:SetWordWrap(true)
    if active.SetNonSpaceWrap then active:SetNonSpaceWrap(true) end
    local title = input(panel, 1, 40)
    local name = caption(panel, "Run title", 12, "text")
    name:SetPoint("TOPLEFT", 2, -51)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", math.ceil(K.FullWidth(name)) + 15, -44)
    local save = K.Button(panel, "Save and use", 115, 26, nil, "icon-check")
    local remove = K.Button(panel, "", 28, 26, nil, "icon-trash")
    remove:SetPoint("TOPRIGHT", 0, -44)
    K.Tip(remove, "Delete benchmark")
    local mode = caption(panel, "Use custom times", 12, "text")
    mode:SetPoint("RIGHT", remove, "LEFT", -14, 0)
    local use = K.Switch(panel, function(on)
        SR:UseBenchmark(key, on)
        refresh()
    end)
    if Addon.Search then
        Addon.Search.Note(title, "Run title", "Comparison")
        Addon.Search.Note(use, "Use custom times")
    end
    use:SetPoint("RIGHT", mode, "LEFT", -7, 0)
    save:SetPoint("RIGHT", use, "LEFT", -18, 0)
    title:SetPoint("RIGHT", save, "LEFT", -8, 0)
    local help = caption(panel, "", 11, "dim")
    help:SetPoint("TOPLEFT", 2, -80)
    help:SetPoint("RIGHT", -2, 0)
    help:SetWordWrap(true)
    local head = CreateFrame("Frame", nil, panel)
    head:SetPoint("TOPLEFT", 0, -109)
    head:SetPoint("TOPRIGHT", 0, -109)
    head:SetHeight(24)
    K.solid(head:CreateTexture(nil, "BACKGROUND"), "field", 0.75):SetAllPoints()
    caption(head, "Boss", 11, "dim"):SetPoint("LEFT", 10, 0)
    local cols = { "Personal Best", "Pull", "Kill", "Fight length" }
    local function column(fs, i)
        fs:SetPoint("CENTER", fs:GetParent(), "RIGHT", -61 - (4 - i) * 119, 0)
    end
    for i, label in ipairs(cols) do
        local col = caption(head, label, 11, (i == 2 or i == 3) and "accent" or "dim", "CENTER")
        col:SetWidth(118)
        column(col, i)
    end
    local function duration(r, d)
        local pull, kill = SR.ParseBenchmarkTime(d.pulls[r.id]), SR.ParseBenchmarkTime(d.kills[r.id])
        local valid = pull ~= false and kill ~= false and kill ~= 0 and (not pull or not kill or kill > pull)
        r.length:SetText(valid and (pull and kill and timeText(kill - pull) or "–") or "|cffff8b78!|r")
    end
    local function makeRow(i)
        local r = CreateFrame("Frame", nil, panel)
        r:SetHeight(32)
        r:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -(i - 1) * 32)
        r:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -(i - 1) * 32)
        if i % 2 == 0 then K.solid(r:CreateTexture(nil, "BACKGROUND"), "panel", 0.58):SetAllPoints() end
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(22, 22)
        r.icon:SetPoint("LEFT", 10, 0)
        r.name = caption(r, "", 12, "text")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 9, 0)
        r.best = caption(r, "", 12, "dim", "CENTER")
        r.best:SetWidth(112)
        column(r.best, 1)
        r.name:SetPoint("RIGHT", r.best, "LEFT", -4, 0)
        r.length = caption(r, "", 12, "dim", "CENTER")
        r.length:SetWidth(112)
        column(r.length, 4)
        local function cell(n, list)
            local f = input(r, i * 2 + n - 2, 12)
            f:SetWidth(110)
            column(f, n)
            f.box:SetJustifyH("CENTER")
            f.box:SetScript("OnTextChanged", function(self)
                if changing then return end
                local d = draft()
                d[list][r.id] = self:GetText()
                duration(r, d)
            end)
            return f
        end
        r.pull, r.kill = cell(2, "pulls"), cell(3, "kills")
        rows[i] = r
        return r
    end
    title.box:SetScript("OnTextChanged", function(self)
        if not changing then draft().title = self:GetText() end
    end)
    local function say(text, errorText)
        help:SetText(text)
        if errorText then help:SetTextColor(1, 0.55, 0.47) else help:SetColorName("dim") end
    end
    refresh = function()
        local saved = SR:GetBenchmark(key)
        local enabled = saved and saved.enabled
        use:SetValue(enabled)
        use:SetEnabled(saved and db.compare ~= "none" and true or false)
        mode:SetAlpha(use:IsEnabled() and 1 or 0.5)
        remove:SetEnabled(saved and true or false)
        local ref, kind = SR:GetReference(key)
        local label = SR:ComparisonTitle(key, kind, ref and ref.label) or Addon.Tr("No comparison")
        local set = active.trSetText or active.SetText
        set(active, Addon.Tr("Active") .. "   |cffffffff" .. label .. "|r")
        local best = db.bests[key]
        for _, r in ipairs(rows) do
            local split = best and best.splits and best.splits[r.id]
            r.best:SetText(split and SR.FormatTime(split, db.decimals) or "–")
        end
        save.label:SetText(db.compare == "none" and "Save" or "Save and use")
        if db.compare == "none" then say("No comparison")
        elseif SR.run and SR.run.key == key then say("Changes apply to your next run.")
        else say("Time from start   ·   mm:ss   /   h:mm:ss") end
    end
    loadRaid = function(selected)
        for _, f in ipairs(fields) do f.box:ClearFocus() end
        key = selected
        local d = draft()
        changing = true
        pick:SetValue(key == keys[1] and 1 or 2)
        title:SetValue(d.title)
        fields = { title }
        local list = D.OrderedBosses(D.raids[key], db.bossOrder[key])
        for i, boss in ipairs(list) do
            local r = rows[i] or makeRow(i)
            r.id = boss.id
            r.name:SetText(boss.name)
            local face = D.FaceFor(boss.id, boss.name)
            if not (face and SetPortraitTextureFromCreatureDisplayID and pcall(SetPortraitTextureFromCreatureDisplayID, r.icon, face)) then
                r.icon:SetTexture(D.IconPath(boss, D.raids[key]))
            end
            K.Crop(r.icon)
            r.pull:SetValue(d.pulls[boss.id])
            r.kill:SetValue(d.kills[boss.id])
            fields[#fields + 1] = r.pull
            fields[#fields + 1] = r.kill
            duration(r, d)
            r:Show()
        end
        for i = #list + 1, #rows do rows[i]:Hide() end
        changing = false
        item.h = 133 + #list * 32
        panel:SetHeight(item.h)
        refresh()
        g:Layout()
    end
    save:SetScript("OnClick", function()
        local d = draft()
        local ok, err, id, colName = SR:SetBenchmark(key, d.title, d.pulls, d.kills)
        if ok then
            loadRaid(key)
            if db.compare ~= "none" and not (SR.run and SR.run.key == key) then say("Benchmark saved.") end
            return
        end
        for _, r in ipairs(rows) do
            if id and r.id == id then
                say(r.name:GetText() .. "   " .. Addon.Tr(err), true)
                focus(r[colName])
                return
            end
        end
        say(err, true)
        focus(err == "Enter a run title." and title or rows[1].pull)
    end)
    remove:SetScript("OnClick", function()
        local target, record = key, SR:GetBenchmark(key)
        if not record then return end
        K.AskBox("Delete benchmark", D.raids[target].name .. "   ·   " .. record.label, "Delete", function()
            if SR:GetBenchmark(target) ~= record then return end
            SR:ClearBenchmark(target)
            drafts[target] = nil
            if key == target then loadRaid(key) end
        end)
    end)
    panel:HookScript("OnHide", function()
        for _, f in ipairs(fields) do f.box:ClearFocus() end
    end)
    g.refresh[#g.refresh + 1] = function() loadRaid(key) end
end


local function buildComparison(page, UI, strip)
    local SR, D = FojjiCore.Speedrun, Addon.SRData
    local K, Menu = Addon.UIKit, Addon.OptionsMenu
    local db = SR:GetStore()
    local g = K.Grid(page, -38, UI)
    local function get(key) return function() return db[key] end end
    local function set(key) return function(v) db[key] = v SR:Notify() end end

    buildBenchmarks(g)
    g:Section("Comparison")
    local comparison = g:Choice("Default comparison", {
        { "best", "My personal best" },
        { "pinned", "A run I picked from history" },
        { "import", "An imported run" },
        { "none", "Nothing" },
    }, get("compare"), function(v) db.compare = v SR:Notify() g:Refresh() end)
    local colours = g:Choice("Ahead / behind colours", {
        { "classic", "Green / red" },
        { "cool", "Blue / orange (colour-blind friendly)" },
        { "mono", "White / grey" },
    }, get("colors"), set("colors"))
    local fieldWidth = math.max(220, comparison.snug, colours.snug)
    g:Column()
    g:Toggle("Show time against the comparison run", get("deltas"), set("deltas"))
    g:Toggle("Show a comparison footer", get("footer"), set("footer"))
    g:Section("Run history")
    local selected
    local places = Menu.Button(UI, page, fieldWidth, 26)
    local history = Menu.Button(UI, page, fieldWidth, 26)
    g:Custom("Dungeon or raid", places, fieldWidth)
    g:Custom("Run", history, fieldWidth)
    g:Column()
    local reset = K.Button(page, "Reset best time", 160, 26, nil, "icon-reset")
    local clear = K.Button(page, "Clear all history", 160, 26, nil, "icon-trash")
    local personal = g:Custom("Personal best", reset, 160)
    g:Custom("All runs", clear, 160, "Clears the history and every personal best.")

    g:Section("Share a run")
    local _, label = g:Input("Export label", get("label"), function(v) db.label = (v or ""):sub(1, 40) end, fieldWidth)
    label.box:SetMaxLetters(40)
    local draft = ""
    local _, code = g:Input("Run string", function() return draft end, function(v) draft = v end, fieldWidth)
    code.box:SetMaxLetters(4200)
    local actions = g:Wide(CreateFrame("Frame"), 26)
    local exportBest = K.Button(actions, "Export best", 110, 26, nil, "icon-export")
    exportBest:SetPoint("LEFT")
    local exportLast = K.Button(actions, "Export last", 110, 26, nil, "icon-export")
    exportLast:SetPoint("LEFT", exportBest, "RIGHT", 6, 0)
    local import = K.Button(actions, "Import", 96, 26, "primary", "icon-import")
    import:SetPoint("RIGHT")
    local footer = g:Wide(CreateFrame("Frame"), 26)
    local message = K.T(footer, 12, "dim")
    message:SetPoint("LEFT", 4, 0)
    message:SetJustifyH("LEFT")
    message:SetWordWrap(true)
    local FDJ = Addon.DJ
    if FDJ and FDJ.ClearBoard and FDJ.Journal and FDJ.Journal.Open then
        local board = K.Button(page, "Guild dungeon leaderboard", 220, 26)
        if Addon.Search then Addon.Search.Note(board, "Guild dungeon leaderboard") end
        board:SetPoint("RIGHT", strip, "RIGHT", 0, 3)
        if not strip.endControl or board:GetWidth() > strip.endControl:GetWidth() then strip:SetEndControl(board) end
        board:SetScript("OnClick", function()
            local same = selected and D.PhysicalKey and FDJ.ByInstance and FDJ.ByInstance[D.PhysicalKey(selected)]
            local d = same and same[1] or FDJ.CurrentDungeon and FDJ.CurrentDungeon()
            FDJ.Journal.Open(d, "clears")
        end)
    end
    message:SetPoint("RIGHT", -4, 0)

    local pending
    local function cancel()
        if not pending then return end
        pending.button.label:SetText(pending.button == reset and "Reset best time" or "Clear all history")
        pending = nil
    end
    local function confirm(button, target)
        local ready = pending and pending.button == button and pending.target == target
        cancel()
        if ready then return true end
        local request = { button = button, target = target }
        pending = request
        button.label:SetText("Sure?")
        C_Timer.After(3, function() if pending == request then cancel() end end)
        return false
    end
    local function name(key)
        local raid = D.raids[key]
        return raid and raid.name or Addon.Tr("Custom run") .. " " .. tostring(key)
    end
    local function placeList()
        local list, seen = {}, {}
        local function add(key)
            if not key or seen[key] then return end
            seen[key] = true
            local best = db.bests[key]
            list[#list + 1] = {
                text = name(key), checked = key == selected, tag = best and SR.FormatTime(best.final, 1),
                onClick = function() selected = key message:SetText("") g:Refresh() end,
            }
        end
        for _, entry in ipairs(db.history) do add(entry.key) end
        for key in pairs(db.bests) do add(key) end
        return list
    end
    local function runText(entry)
        local when = date("%d %b, %H:%M", entry.date or 0):gsub("^0", "")
        return SR.FormatTime(entry.final, 1) .. "   " .. when
    end
    local function historyList()
        local list = {}
        local key = selected
        local best = db.bests[key]
        for _, entry in ipairs(SR:GetHistory(key)) do
            list[#list + 1] = {
                text = runText(entry), checked = db.pinned[key] == entry.id,
                tag = best and best.id == entry.id and Addon.Tr("Best") or nil,
                onClick = function() SR:PinRun(key, entry.id) g:Refresh() end,
                onRemove = function()
                    SR:RemoveHistory(entry.id)
                    g:Refresh()
                    if selected ~= key then Menu.Close() end
                end,
                deleteTip = "Delete",
            }
        end
        return list
    end
    places:SetScript("OnClick", function(self) Menu.Open(self, placeList, { maxRows = 12 }) end)
    history:SetScript("OnClick", function(self) Menu.Open(self, historyList, { maxRows = 12 }) end)
    reset:SetScript("OnClick", function(self)
        if not db.bests[selected] or not confirm(self, db.bests[selected]) then return end
        db.bests[selected] = nil
        message:SetText(Addon.Tr("Personal best cleared for %s."):format(name(selected)))
        SR:Notify()
        g:Refresh()
    end)
    clear:SetScript("OnClick", function(self)
        if not confirm(self, db.history) then return end
        SR:ClearHistory()
        message:SetText("Run history and personal bests cleared.")
        g:Refresh()
    end)
    local function available(key)
        if db.bests[key] then return true end
        for _, entry in ipairs(db.history) do if entry.key == key then return true end end
    end
    page:HookScript("OnHide", function()
        cancel()
        label.box:ClearFocus()
        code.box:ClearFocus()
    end)
    g.refresh[#g.refresh + 1] = function()
        cancel()
        local active = SR.route and SR.route.key
        local first = db.history[1]
        if not available(selected) then
            selected = available(active) and active or first and first.key or next(db.bests)
        end
        local best = db.bests[selected]
        local recent, pinned
        for _, entry in ipairs(db.history) do
            if entry.key == selected then
                recent = recent or entry
                if db.pinned[selected] == entry.id then pinned = entry end
            end
        end
        places:SetLabel(selected and name(selected) or "No finished runs yet")
        places:SetEnabled(selected ~= nil)
        history:SetLabel(pinned and runText(pinned) or recent and "Choose a run..." or "No runs yet")
        local width = math.max(fieldWidth, K.TextWidth(places.label:GetText(), 13, places) + 44,
            K.TextWidth(history.label:GetText(), 13, history) + 44)
        comparison.snug, comparison.wide = width, width
        colours.snug, colours.wide = width, width
        places:SetWidth(width)
        history:SetWidth(width)
        label:SetWidth(width)
        code:SetWidth(width)
        history:SetEnabled(recent ~= nil)
        personal.label:SetText(best and (Addon.Tr("Personal best") .. "   " .. SR.FormatTime(best.final, 1)) or "Personal best")
        reset:SetEnabled(best ~= nil)
        clear:SetEnabled(selected ~= nil)
        exportBest:SetEnabled(best ~= nil)
        exportLast:SetEnabled(recent ~= nil)
    end

    local function export(which)
        label.box:ClearFocus()
        local text, err = SR:Export(which, selected)
        if not text then message:SetText(err) return end
        code.box:ClearFocus()
        draft = text
        code:SetValue(text)
        code.box:SetFocus()
        code.box:HighlightText()
        message:SetText("Press Ctrl+C to copy this run string and share it.")
    end
    exportBest:SetScript("OnClick", function() export("best") end)
    exportLast:SetScript("OnClick", function() export("last") end)
    import:SetScript("OnClick", function()
        local ok, info = SR:Import(code.box:GetText())
        if not ok then message:SetText(info) return end
        db.compare = "import"
        message:SetText(Addon.Tr("Imported a run for %s. Now comparing against it."):format(info))
        code.box:ClearFocus()
        draft = ""
        g:Refresh()
        SR:Notify()
    end)

    fitColumns(g)
    page:HookScript("OnShow", function() g:Refresh() end)
    page:HookScript("OnHide", function() Menu.Close() end)
    g:Refresh()
end

function Addon.CreateSpeedrunPage(page, UI)
    local K = Addon.UIKit
    local tabs = K.SubTabs(page, { { "timer", "Timer" }, { "comparison", "Comparison" } })
    page.speedrunTabs = tabs
    K.Later(tabs.views.timer, function() buildTimer(tabs.views.timer, UI, tabs.strip) end)
    K.Later(tabs.views.comparison, function() buildComparison(tabs.views.comparison, UI, tabs.strip) end)
    page:HookScript("OnShow", function() tabs:Select(tabs.current) end)
    tabs:Select("timer")
end
