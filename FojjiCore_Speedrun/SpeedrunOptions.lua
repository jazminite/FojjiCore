local Addon = FojjiCoreNS
if not Addon then return end

function Addon.CreateSpeedrunPage(page, UI)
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

    local demo = UI.Button(page, "Demo run", 84)
    demo:SetPoint("TOPLEFT", 0, -50)
    demo:SetHeight(26)
    local function demoRunning() return SR.run and SR.run.demo and SR.state ~= "idle" end
    demo:SetScript("OnClick", function()
        if demoRunning() then SR:Reset(true) else SR:Demo() end
    end)
    local wait = 0
    demo:SetScript("OnUpdate", function(self, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 0.25
        local on = demoRunning() and true or false
        if self.on ~= on then
            self.on = on
            self.label:SetText(on and "Stop demo" or "Demo run")
            if on then self.label:SetTextColor(1, 0.75, 0.7) else self.label:SetTextColor(0.9, 0.92, 0.96) end
        end
    end)
    local preview = UI.Button(page, "Preview", 102)
    preview:SetPoint("LEFT", demo, "RIGHT", 6, 0)
    preview:SetHeight(26)
    preview:SetScript("OnClick", function()
        SR:TogglePreview()
    end)
    local recenter = UI.Button(page, "Reset position", 104)
    recenter:SetPoint("LEFT", preview, "RIGHT", 6, 0)
    recenter:SetHeight(26)
    recenter:SetScript("OnClick", function() if Addon.SRUI then Addon.SRUI.ResetPosition() end end)

    local g = K.Grid(page, -88, UI)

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
    g:Toggle("Show a comparison footer", get("footer"), set("footer"))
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
        { "violet", "Violet" }, { "gold", "Gold" }, { "white", "White" },
    }
    g:Choice("Timer font", fonts, get("timerFont"), set("timerFont"), 200)
    g:Choice("Text font", fonts, get("font"), set("font"), 200)
    g:Color("Background colour", get("bgColor"), set("bgColor"), { 0.071, 0.075, 0.082 })
    g:Color("Header background colour", get("headerColor"), set("headerColor"), { 0.090, 0.094, 0.104 })
    g:Column()
    g:Choice("Accent colour", COLOURS, get("accent"), set("accent"), 200)
    g:Choice("Ahead / behind colours", {
        { "classic", "Green / red" },
        { "cool", "Blue / orange (colour-blind friendly)" },
        { "mono", "White / grey" },
    }, get("colors"), set("colors"), 200)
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
    g:Toggle("Show time against the comparison run", get("deltas"), set("deltas"))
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

    g:Section("Comparison and run history")
    g:Choice("Compare my run against", {
        { "best", "My personal best" },
        { "pinned", "A run I picked from history" },
        { "import", "An imported run" },
        { "none", "Nothing" },
    }, get("compare"), set("compare"), 220)
    local historyButton = Menu.Button(UI, page, 220, 24)
    historyButton:SetLabel("Choose a run...")
    local function HistoryEntries()
        -- grouped by dungeon or raid (most recently run first), each run as its time and when it was
        local list = {}
        local pinned = db.pinned
        local groups, order = {}, {}
        for _, entry in ipairs(SR:GetHistory()) do
            if not groups[entry.key] then groups[entry.key] = {} order[#order + 1] = entry.key end
            table.insert(groups[entry.key], entry)
        end
        for _, key in ipairs(order) do
            local raid = D.raids[key]
            list[#list + 1] = { text = raid and raid.name or "?", header = true }
            for _, entry in ipairs(groups[key]) do
                local isBest = db.bests[key] and db.bests[key].id == entry.id
                local when = date("%d %b, %H:%M", entry.date or 0):gsub("^0", "")
                list[#list + 1] = {
                    text = "   " .. SR.FormatTime(entry.final, 1) .. (isBest and "   |cffffd100best|r" or ""),
                    tag = when,
                    checked = pinned[key] == entry.id,
                    onClick = function() SR:PinRun(key, entry.id) g:Refresh() end,
                    onRemove = function() SR:RemoveHistory(entry.id) g:Refresh() end,
                }
            end
        end
        if #list == 0 then list[1] = { text = "No finished runs yet", disabled = true } end
        return list
    end
    historyButton:SetScript("OnClick", function(self) Menu.Open(self, HistoryEntries, { maxRows = 14 }) end)
    g:Custom("Run history", historyButton, 220, "Click a run to compare against it, x to delete it.")

    -- the guild's fastest clears live in the Dungeon Journal, on each dungeon's Leaderboard tab
    local FDJ = Addon.DJ
    if FDJ and FDJ.ClearBoard and FDJ.Journal and FDJ.Journal.Open then
        local board = K.Button(page, "Guild dungeon leaderboard", 220, 26)
        board:SetScript("OnClick", function()
            local d = FDJ.CurrentDungeon and FDJ.CurrentDungeon()
            if not d and SR.route and D.PhysicalKey and FDJ.ByInstance then
                local same = FDJ.ByInstance[D.PhysicalKey(SR.route.key)]
                d = same and same[1]
            end
            FDJ.Journal.Open(d, "clears")
        end)
        g:Custom("Leaderboard", board, 220)
    end

    local message
    local function say(text) if message then message:SetText(text or "") end end
    local confirmBest, confirmClear = false, false
    local resetBest = K.Button(page, "Reset best time", 160, 26, nil, "icon-reset")
    resetBest:SetScript("OnClick", function(self)
        local route = SR.route
        if not route then say("Pick a raid first.") return end
        if not confirmBest then
            confirmBest = true
            self.label:SetText("Sure?")
            C_Timer.After(3, function() confirmBest = false self.label:SetText("Reset best time") end)
            return
        end
        confirmBest = false
        self.label:SetText("Reset best time")
        db.bests[route.key] = nil
        Changed()
        say("Personal best cleared for " .. (route.name or "this raid") .. ".")
    end)
    g:Custom("Personal best for this raid", resetBest, 160)
    local clearHistory = K.Button(page, "Clear all history", 160, 26, nil, "icon-trash")
    clearHistory:SetScript("OnClick", function(self)
        if not confirmClear then
            confirmClear = true
            self.label:SetText("Sure?")
            C_Timer.After(3, function() confirmClear = false self.label:SetText("Clear all history") end)
            return
        end
        confirmClear = false
        self.label:SetText("Clear all history")
        SR:ClearHistory()
        say("Run history and personal bests cleared.")
        g:Refresh()
    end)
    g:Custom("All runs", clearHistory, 160, "Clears the history and every personal best.")
    g:Column()
    local _, labelBox = g:Input("Run label", function() return db.label or "" end, function(v) db.label = (v or ""):sub(1, 40) end, 220, "Shown with a run you export.")
    labelBox.box:SetMaxLetters(40)
    local stringRow, stringBox = g:Input("Run string", function() return "" end, function() end, 220, "Paste a run string here to import it, or export one to copy.")
    stringBox.box:SetMaxLetters(4200)
    local shareBtns = CreateFrame("Frame")
    shareBtns:SetSize(340, 26)
    local function Export(which)
        local text, err = SR:Export(which)
        if not text then say(err) return end
        stringBox:SetValue(text)
        local edit = stringBox.box
        if edit.SetFocus then edit:SetFocus() end
        if edit.HighlightText then edit:HighlightText() end
        say("Press Ctrl+C to copy this run string and share it.")
    end
    local exportBest = K.Button(shareBtns, "Export best", 110, 26, nil, "icon-export")
    exportBest:SetPoint("LEFT", 0, 0)
    exportBest:SetScript("OnClick", function() Export("best") end)
    local exportLast = K.Button(shareBtns, "Export last", 110, 26, nil, "icon-export")
    exportLast:SetPoint("LEFT", exportBest, "RIGHT", 6, 0)
    exportLast:SetScript("OnClick", function() Export("last") end)
    local import = K.Button(shareBtns, "Import", 96, 26, "primary", "icon-import")
    import:SetPoint("LEFT", exportLast, "RIGHT", 6, 0)
    import:SetScript("OnClick", function()
        local edit = stringBox.box
        local text = edit.GetText and edit:GetText() or ""
        local ok, info = SR:Import(text)
        if ok then
            db.compare = "import"
            say("Imported a run for " .. info .. ". Now comparing against it.")
            stringBox:SetValue("")
            if edit.ClearFocus then edit:ClearFocus() end
            g:Refresh()
            Changed()
        else
            say(info)
        end
    end)
    g:Custom("Share a run", shareBtns, 300)
    message = K.T(page, 12, "dim")
    local msgHolder = CreateFrame("Frame")
    message:SetParent(msgHolder)
    message:SetPoint("TOPLEFT", 4, -4)
    message:SetPoint("RIGHT", -4, 0)
    message:SetJustifyH("LEFT")
    g:Wide(msgHolder, 22)

    local function UpdateStatus()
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
    page:HookScript("OnShow", function() g:Refresh() UpdateStatus() end)
    page:HookScript("OnHide", function() Menu.Close() end)
    g:Refresh()
    UpdateStatus()
end
