local Addon = FojjiCoreNS
local RN = Addon and Addon.RaidNote
if not RN then return end

local K = Addon.UIKit
local floor, max, min, ceil = math.floor, math.max, math.min, math.ceil

local LEFT, GAP, ROW = 178, 12, 28
local ICON = 24

local function stamp(at)
    if type(at) ~= "number" or at <= 0 then return nil end
    local now = GetServerTime()
    if date("%Y%m%d", at) == date("%Y%m%d", now) then return date("%H:%M", at) end
    return date("%d/%m %H:%M", at)
end

local function raw(text) return (text or ""):gsub("\r\n?", "\n") end

local function safe(text)
    if not text:find("|", 1, true) then return text end
    return (text:gsub("||", "\1"):gsub("|", "||"):gsub("\1", "||"))
end

local function iconButton(parent, title, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(ICON, ICON)
    b.bg = K.solid(b:CreateTexture(nil, "BACKGROUND"), "button", 1)
    b.bg:SetAllPoints()
    b.bd = K.Border(b, "borderDim", 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4)
    b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b:SetScript("OnEnter", function(self) self.bd:Set("accent", 0.9) end)
    b:SetScript("OnLeave", function(self) self.bd:Set("borderDim", 1) end)
    b:SetScript("OnClick", onClick)
    K.Tip(b, title)
    return b
end

local function lay(list, from, to, x, y, gap)
    for i = from, to do
        local w = list[i]
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", x, -y)
        x = x + w:GetWidth() + (w.after or gap)
    end
    return x
end

local function buildEditor(root)
    local ed = { frame = root }
    local cur = { kind = "main" }
    local eb, loading
    local undo = {}
    local who, phase
    local openDoc

    local function key(t)
        t = t or cur
        return t.kind == "draft" and "d" .. t.id or t.kind
    end
    local function note()
        local d = RN.DB()
        if cur.kind == "draft" then return RN.Draft(cur.id) end
        if cur.kind == "main" then return d.work.main or d.main end
    end
    local function workMain()
        local d = RN.DB()
        if not d.work.main then
            local m = d.main
            d.work.main = { text = m.text, name = m.name, boss = m.boss, bossName = m.bossName, raid = m.raid }
        end
        return d.work.main
    end
    local function settleMain()
        local d = RN.DB()
        local w, m = d.work.main, d.main
        if w and w.text == m.text and (w.name or "") == (m.name or "") and w.boss == m.boss and w.bossName == m.bossName then d.work.main = nil end
    end
    local function current() return eb:GetText() end

    local left = CreateFrame("Frame", nil, root)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT", 0, 54)
    left:SetWidth(LEFT)
    K.Surface(left, "panel", 0.97, "borderDim", 1)
    local add = K.Button(left, "New draft", LEFT - 16, 26, nil, "icon-plus")
    add:SetPoint("BOTTOM", 0, 8)
    local listScroll = K.ScrollFrame(left)
    listScroll:SetPoint("TOPLEFT", 1, -6)
    listScroll:SetPoint("BOTTOMRIGHT", -1, 42)
    listScroll.bar:ClearAllPoints()
    listScroll.bar:SetPoint("TOPRIGHT", listScroll, "TOPRIGHT", -2, 0)
    listScroll.bar:SetPoint("BOTTOMRIGHT", listScroll, "BOTTOMRIGHT", -2, 0)
    listScroll.bar:SetWidth(4)
    local listBody = CreateFrame("Frame", nil, listScroll)
    listBody:SetSize(LEFT - 2, 10)
    listScroll:SetScrollChild(listBody)
    local rows = {}

    local right = CreateFrame("Frame", nil, root)
    right:SetPoint("TOPRIGHT")
    right:SetPoint("BOTTOMRIGHT", 0, 54)
    local mid = CreateFrame("Frame", nil, root)
    mid:SetPoint("TOPLEFT", left, "TOPRIGHT", GAP, 0)
    mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT", -GAP, 0)

    local nameBox = K.Input(mid)
    nameBox.box:SetMaxLetters(60)
    local nameHint = K.T(nameBox, 12, "dim")
    nameHint:SetPoint("LEFT", 9, 0)
    nameHint:SetText("Name")
    local bossDD = K.Dropdown(mid, 170)
    local moreDD = K.Dropdown(mid, 78)
    moreDD:SetText("More")
    local undoBtn = iconButton(mid, "Undo")
    undoBtn:SetSize(ROW, ROW)
    undoBtn.icon:Hide()
    undoBtn.glyph = K.Glyph(undoBtn, "icon-reset", 14, "text")
    undoBtn.glyph:SetPoint("CENTER")
    local personalTitle = K.T(mid, 13, "white")
    personalTitle:SetPoint("TOPLEFT", 2, -8)
    personalTitle:SetText("Only on your screen")

    local tools = CreateFrame("Frame", nil, mid)
    local toolList = {}

    local field = CreateFrame("Frame", nil, mid)
    K.Surface(field, "field", 1, "border", 1)
    local scroll = K.ScrollFrame(field)
    scroll:SetPoint("TOPLEFT", 10, -8)
    scroll:SetPoint("BOTTOMRIGHT", -14, 8)
    scroll.bar:ClearAllPoints()
    scroll.bar:SetPoint("TOPRIGHT", field, "TOPRIGHT", -4, -6)
    scroll.bar:SetPoint("BOTTOMRIGHT", field, "BOTTOMRIGHT", -4, 6)
    scroll.bar:SetWidth(5)
    eb = CreateFrame("EditBox", nil, scroll)
    eb:SetMultiLine(true)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(0)
    if eb.SetMaxBytes then eb:SetMaxBytes(0) end
    K.Type(eb, 13)
    if eb.SetSpacing then eb:SetSpacing(2) end
    eb:SetTextColor(0.94, 0.95, 0.98)
    eb:SetWidth(200)
    scroll:SetScrollChild(eb)
    ed.box = eb
    scroll:SetScript("OnSizeChanged", function(_, w) eb:SetWidth(max(60, w)) end)
    field:EnableMouse(true)
    field:SetScript("OnMouseDown", function() eb:SetFocus() end)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:HookScript("OnEditFocusGained", function() field.bd:Set("accent", 0.8) end)
    eb:HookScript("OnEditFocusLost", function() field.bd:Set("border", 1) end)
    eb:SetScript("OnCursorChanged", function(_, _, y, _, h)
        local top, view = scroll:GetVerticalScroll() or 0, scroll:GetHeight() or 0
        y, h = -(y or 0), h or 0
        if y < top then scroll:SetVerticalScroll(max(0, y))
        elseif y + h > top + view then scroll:SetVerticalScroll(max(0, y + h - view)) end
    end)

    local check = CreateFrame("Button", nil, mid)
    check:SetHeight(20)
    check:SetPoint("BOTTOMLEFT", 2, 0)
    check.text = K.T(check, 11, "dim")
    check.text:SetPoint("LEFT")
    check.text:SetPoint("RIGHT")
    check.text:SetWordWrap(true)
    local bytes = K.T(mid, 11, "dim", "RIGHT")
    bytes:SetPoint("BOTTOMRIGHT", -2, 4)
    check:SetPoint("RIGHT", bytes, "LEFT", -12, 0)

    local head = CreateFrame("Frame", nil, right)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    head:SetHeight(ROW)
    local asDD = K.Dropdown(head, 200)
    asDD:SetPoint("TOPLEFT")
    asDD:SetHeight(ROW)
    local testBtn = K.Button(head, "", ROW, ROW, nil, "icon-play")
    testBtn:SetPoint("TOPRIGHT")
    asDD:SetPoint("RIGHT", testBtn, "LEFT", -6, 0)
    K.Tip(testBtn, "Run the timers")

    local phaseRow = CreateFrame("Frame", nil, right)
    phaseRow:SetPoint("TOPLEFT", 0, -(ROW + 6))
    phaseRow:SetPoint("TOPRIGHT", 0, -(ROW + 6))
    phaseRow:SetHeight(24)
    local phaseButtons = {}

    local view = CreateFrame("Frame", nil, right)
    view.back = view:CreateTexture(nil, "BACKGROUND")
    view.back:SetAllPoints()
    view.back:SetColorTexture(0.045, 0.05, 0.06, 1)
    K.Border(view, "borderDim", 1)
    local vScroll = K.ScrollFrame(view)
    vScroll:SetPoint("TOPLEFT", 10, -9)
    vScroll:SetPoint("BOTTOMRIGHT", -12, 8)
    vScroll.bar:ClearAllPoints()
    vScroll.bar:SetPoint("TOPRIGHT", view, "TOPRIGHT", -4, -6)
    vScroll.bar:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -4, 6)
    vScroll.bar:SetWidth(4)
    local pane = RN.NewPane(vScroll, true)
    pane.host = view
    pane:SetSize(100, 10)
    vScroll:SetScrollChild(pane)
    vScroll:HookScript("OnSizeChanged", function(_, w) pane:SetWidth(max(40, w)) end)
    ed.pane = pane
    local nothing = K.T(view, 12, "dim", "CENTER")
    nothing:SetPoint("CENTER")
    nothing:SetText("Nothing to show")

    local people = CreateFrame("Frame", nil, right)
    people:SetPoint("BOTTOMLEFT")
    people:SetPoint("BOTTOMRIGHT")
    people:SetHeight(150)
    K.Surface(people, "panel", 0.97, "borderDim", 1)
    view:SetPoint("BOTTOMLEFT", people, "TOPLEFT", 0, 8)
    view:SetPoint("BOTTOMRIGHT", people, "TOPRIGHT", 0, 8)
    local pScroll = K.ScrollFrame(people)
    pScroll:SetPoint("TOPLEFT", 8, -7)
    pScroll:SetPoint("BOTTOMRIGHT", -12, 6)
    pScroll.bar:ClearAllPoints()
    pScroll.bar:SetPoint("TOPRIGHT", people, "TOPRIGHT", -4, -6)
    pScroll.bar:SetPoint("BOTTOMRIGHT", people, "BOTTOMRIGHT", -4, 6)
    pScroll.bar:SetWidth(4)
    local pBody = CreateFrame("Frame", nil, pScroll)
    pBody:SetSize(100, 10)
    pScroll:SetScrollChild(pBody)
    local source = "group"

    local foot = CreateFrame("Frame", nil, root)
    foot:SetPoint("BOTTOMLEFT")
    foot:SetPoint("BOTTOMRIGHT")
    foot:SetHeight(44)
    local rule = K.Hairline(foot)
    rule:SetPoint("TOPLEFT", 0, 3)
    rule:SetPoint("TOPRIGHT", 0, 3)
    local send = K.Button(foot, "Send to raid", 132, 30, "primary")
    send:SetPoint("BOTTOMRIGHT", 0, 4)
    local fill = send:CreateTexture(nil, "ARTWORK", nil, 3)
    fill:SetPoint("TOPLEFT")
    fill:SetPoint("BOTTOMLEFT")
    fill:SetColorTexture(1, 1, 1, 0.28)
    fill:Hide()
    local mine = K.Button(foot, "Use for me only", 124, 30)
    mine:SetPoint("RIGHT", send, "LEFT", -8, 0)
    local drop = K.Button(foot, "Discard changes", 124, 30)
    drop:SetPoint("RIGHT", mine, "LEFT", -8, 0)
    local reach = K.T(foot, 12, "text")
    reach:SetPoint("TOPLEFT", 2, -4)
    reach:SetWordWrap(true)
    local status = K.T(foot, 11, "dim")
    status:SetPoint("TOPLEFT", reach, "BOTTOMLEFT", 0, -3)
    status:SetWordWrap(true)

    local paintFoot, paintList, paintTop, paintPreview, paintPeople, layout, load

    local function pushUndo()
        local k = key()
        local s = undo[k]
        if not s then s = { at = 0 } undo[k] = s end
        local text = current()
        if s[#s] == text then return end
        s[#s + 1] = text
        if #s > 40 then table.remove(s, 1) end
    end
    local function paintUndo()
        local s = undo[key()]
        local can = s and (#s > 1 or (s[1] and s[1] ~= current())) or false
        undoBtn:SetEnabled(can)
        undoBtn.glyph:SetAlpha(can and 1 or 0.35)
    end

    local function commitPersonal()
        ed.personalDue = nil
        if cur.kind == "personal" then RN.SetPersonal(current()) end
    end

    local due = false
    local function settle()
        due = false
        if not root:IsVisible() then return end
        pushUndo()
        paintUndo()
        if cur.kind == "main" then settleMain() end
        paintPreview()
        paintFoot()
        paintList()
    end
    local function soon()
        if due then return end
        due = true
        C_Timer.After(0.2, settle)
    end

    local function store(text)
        if cur.kind == "personal" then
            if not ed.personalDue then
                ed.personalDue = true
                C_Timer.After(0.5, function() if ed.personalDue then commitPersonal() end end)
            end
        elseif cur.kind == "draft" then
            local e = RN.Draft(cur.id)
            if e then e.text, e.at = text, GetServerTime() end
        else
            workMain().text = text
        end
    end

    eb:SetScript("OnTextChanged", function(self)
        local text = self:GetText()
        if loading or text == ed.seen then return end
        ed.seen = text
        if text:find("[\r\t]") then text = raw(text):gsub("\t", " ") end
        store(text)
        soon()
    end)
    eb:SetScript("OnKeyDown", function(_, k)
        if k == "Z" and IsControlKeyDown and IsControlKeyDown() then ed.Undo() end
    end)

    function ed.Undo()
        local s = undo[key()]
        if not s then return end
        local now = current()
        while s[#s] == now do s[#s] = nil end
        local text = s[#s]
        if not text then s[1] = now paintUndo() return end
        loading, ed.seen = true, text
        eb:SetText(text)
        loading = false
        store(text)
        settle()
    end
    undoBtn:SetScript("OnClick", ed.Undo)

    local function insert(text, tail)
        pushUndo()
        local before = eb:GetText()
        loading = true
        eb:Insert("")
        loading = false
        local after = eb:GetText()
        local picked = ""
        if #after < #before then
            local at = eb:GetCursorPosition() or #after
            picked = before:sub(at + 1, at + #before - #after)
        end
        eb:Insert(text .. (tail and picked .. tail or ""))
        if tail and picked == "" and eb.GetCursorPosition then
            local at = eb:GetCursorPosition()
            if at then eb:SetCursorPosition(max(0, at - #tail)) end
        end
        eb:SetFocus()
        soon()
    end
    ed.Insert = insert

    local function tool(w, after)
        w:SetParent(tools)
        w.after = after
        toolList[#toolList + 1] = w
        return w
    end
    for i, word in ipairs(RN.MARKS) do
        local b = tool(iconButton(tools, _G["RAID_TARGET_" .. i] or (word:sub(1, 1):upper() .. word:sub(2)), function() insert("{" .. word .. "}") end), i == 8 and 10 or nil)
        b.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i)
    end
    for i, r in ipairs({ { "tank", "Tank" }, { "healer", "Healer" }, { "dps", "Damage" } }) do
        local b = tool(iconButton(tools, r[2], function() insert("{" .. r[1] .. "}") end), i == 3 and 10 or nil)
        local ic = RN.ROLE_ICON[r[1]]
        b.icon:SetTexture(ic[1])
        b.icon:SetVertexColor(ic[2] / 255, ic[3] / 255, ic[4] / 255)
    end
    for i, class in ipairs(RN.CLASSES) do
        local b = tool(iconButton(tools, (LOCALIZED_CLASS_NAMES_MALE or {})[class] or class, function() insert("{icon:" .. RN.CLASS_ICON[class] .. "}") end), i == #RN.CLASSES and 10 or nil)
        b.icon:SetTexture(RN.CLASS_ICON[class])
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetPoint("TOPLEFT", 3, -3)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    end
    local function menu(text, width, entries)
        local b = tool(K.Dropdown(tools, max(width, K.TextWidth(text, K.Style.type.body) + 38), function(self) K.openMenu(self, entries(), 210) end))
        b:SetHeight(ICON)
        b:SetText(text)
        return b
    end
    local function classLabel(class) return (LOCALIZED_CLASS_NAMES_MALE or {})[class] or class end
    local function rgb(hex) return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 } end

    local spellPop
    local spellBtn = tool(K.Button(tools, "Spell", 56, ICON))
    spellBtn:SetScript("OnClick", function()
        if spellPop and spellPop:IsShown() then spellPop:Hide() return end
        if not spellPop then
            local p = CreateFrame("Frame", nil, root)
            spellPop = p
            p:SetFrameLevel(root:GetFrameLevel() + 40)
            p:EnableMouse(true)
            K.Surface(p, "frame", 0.99, "accent", 0.7)
            p.id = K.Input(p)
            p.id:SetPoint("TOPLEFT", 10, -10)
            p.id:SetWidth(96)
            p.id.box:SetMaxLetters(8)
            if p.id.box.SetNumeric then p.id.box:SetNumeric(true) end
            p.hint = K.T(p.id, 12, "dim")
            p.hint:SetPoint("LEFT", 9, 0)
            p.hint:SetText("Spell ID")
            p.icon = K.Icon(p, 26)
            p.icon:SetPoint("LEFT", p.id, "RIGHT", 8, 0)
            p.name = K.T(p, 12, "text")
            p.name:SetPoint("LEFT", p.icon, "RIGHT", 8, 0)
            p.ok = K.Button(p, "Insert", 62, 26, "primary")
            p.ok:SetPoint("TOPRIGHT", -10, -12)
            p.name:SetPoint("RIGHT", p.ok, "LEFT", -8, 0)
            p.name:SetWordWrap(true)
            local function id() return tonumber(p.id.box:GetText()) end
            local function look()
                local n = id()
                local name = n and n > 0 and RN.SpellName(n)
                p.hint:SetShown(p.id.box:GetText() == "")
                p.icon:SetShown(name ~= nil and name ~= false)
                if name then p.icon:SetIcon(RN.SpellIcon(n)) end
                p.name:SetText(name or (n and "Not a spell") or "")
                p.ok:SetEnabled(name and true or false)
            end
            local function take(n) p:Hide() insert("{spell:" .. n .. "}") end
            p.id.box:SetScript("OnTextChanged", look)
            p.id.box:SetScript("OnEnterPressed", function() if p.ok:IsEnabled() then take(id()) end end)
            p.id.box:SetScript("OnEscapePressed", function() p:Hide() end)
            p.ok:SetScript("OnClick", function() if id() then take(id()) end end)
            local x, y, wide = 10, 48, 0
            for _, set in ipairs(RN.SPELLS) do
                local names = {}
                for i = 2, #set do
                    local n = set[i]
                    local name = RN.SpellName(n)
                    if type(name) == "string" and name ~= "" and not names[name] then
                        names[name] = true
                        local b = iconButton(p, name, function() take(n) end)
                        b:SetSize(26, 26)
                        b.icon:SetTexture(RN.SpellIcon(n))
                        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                        b.icon:SetPoint("TOPLEFT", 2, -2)
                        b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
                        local c = RN.ClassHex(set[1])
                        if c then
                            local v = rgb(c)
                            local bar = b:CreateTexture(nil, "OVERLAY")
                            bar:SetPoint("BOTTOMLEFT")
                            bar:SetPoint("BOTTOMRIGHT")
                            bar:SetHeight(2)
                            bar:SetColorTexture(v[1], v[2], v[3], 0.9)
                        end
                        if x + 26 > 330 then x, y = 10, y + 30 end
                        b:SetPoint("TOPLEFT", x, -y)
                        x = x + 30
                        wide = max(wide, x)
                    end
                end
            end
            p:SetSize(338, y + 36)
            p.look = look
        end
        spellPop:ClearAllPoints()
        spellPop:SetPoint("TOPRIGHT", spellBtn, "BOTTOMRIGHT", 0, -4)
        spellPop.id.box:SetText("")
        spellPop.look()
        spellPop:Show()
        spellPop.id.box:SetFocus()
    end)
    root:HookScript("OnHide", function() if spellPop then spellPop:Hide() end end)

    menu("Timer", 74, function()
        return {
            { text = "After the pull", onClick = function() insert("{time:1:00}") end },
            { text = "In phase 2", onClick = function() insert("{time:0:30,p2}") end },
            { text = "With a glow", tag = "last 5 seconds", onClick = function() insert("{time:1:00,glow}") end },
            { text = "Started by you", tag = "/fc note sync adds", onClick = function() insert("{time:0:30,e,adds}") end },
        }
    end)
    menu("Colour", 82, function()
        local out = {}
        for _, c in ipairs({ { "Red", "ff4040" }, { "Orange", "ff9933" }, { "Yellow", "ffee44" }, { "Green", "44ff66" }, { "Light blue", "66ccff" },
            { "Blue", "5588ff" }, { "Purple", "bb77ff" }, { "Pink", "ff77cc" }, { "Grey", "9a9fa8" } }) do
            out[#out + 1] = { text = c[1], color = rgb(c[2]), onClick = function() insert("||cff" .. c[2], "||r") end }
        end
        out[#out + 1] = { text = "Classes", header = true }
        for _, class in ipairs(RN.CLASSES) do
            local hex = RN.ClassHex(class)
            if hex then out[#out + 1] = { text = classLabel(class), color = rgb(hex), onClick = function() insert("||cff" .. hex, "||r") end } end
        end
        return out
    end)
    menu("Only for", 86, function()
        local out = {}
        local function block(text, open, close, color) out[#out + 1] = { text = text, color = color, onClick = function() insert(open, close) end } end
        out[#out + 1] = { text = "Role", header = true }
        block("Tanks", "{t}", "{/t}")
        block("Healers", "{h}", "{/h}")
        block("Damage dealers", "{d}", "{/d}")
        out[#out + 1] = { text = "Phase", header = true }
        for i = 1, 4 do block("Phase " .. i, "{p" .. i .. "}", "{/p}") end
        out[#out + 1] = { text = "Class", header = true }
        for _, class in ipairs(RN.CLASSES) do block(classLabel(class), "{c:" .. class:lower() .. "}", "{/c}", RN.ClassHex(class) and rgb(RN.ClassHex(class))) end
        out[#out + 1] = { text = "Raid group", header = true }
        for i = 1, 8 do block("Group " .. i, "{g" .. i .. "}", "{/g}") end
        out[#out + 1] = { text = "Nobody", header = true }
        block("Comment", "{0}", "{/0}")
        return out
    end)
    menu("Insert", 76, function()
        local n = note() or {}
        local map, plan = RN.MapNote(n), RN.PlanLines(n)
        local out = {
            { text = "Map note", tag = RN.BossLabel(n), disabled = not map, onClick = function() insert(map .. "\n") end },
            { text = "Cooldown plan", disabled = not plan, onClick = function() insert(plan .. "\n") end },
            { text = "Personal note", disabled = cur.kind == "personal", onClick = function() insert("{self}") end },
        }
        local routes = RN.RouteEntries(n)
        if #routes > 0 then
            out[#out + 1] = { text = "Routes", header = true }
            for _, route in ipairs(routes) do
                local size = #route.text + 1
                local tooLong = size > RN.MAX_SEND
                out[#out + 1] = { text = route.name, glyph = "ui-route", disabled = tooLong,
                    tip = tooLong and Addon.Tr("The note is too long: %d of %d bytes"):format(size, RN.MAX_SEND) or nil,
                    onClick = function() insert(route.text .. "\n") end }
            end
        end
        local groups = {}
        for _, m in ipairs(RN.Group.members) do
            groups[m.group] = groups[m.group] or {}
            table.insert(groups[m.group], m.name)
        end
        if RN.InRaid() then
            out[#out + 1] = { text = "Names", header = true }
            for i = 1, 8 do
                local g = groups[i]
                if g then out[#out + 1] = { text = "Group " .. i, tag = tostring(#g), onClick = function() insert(table.concat(g, ", ")) end } end
            end
        end
        return out
    end)

    local nameButtons, groupLabels = {}, {}
    local function nameClick(self, button)
        local m = self.member
        if button == "RightButton" then insert("{p:" .. m.name .. "}", "{/p}")
        else insert(RN.NameText(m, IsShiftKeyDown and IsShiftKeyDown()) .. " ") end
    end
    local function nameButton(i)
        local b = nameButtons[i]
        if b then return b end
        b = CreateFrame("Button", nil, pBody)
        b:SetHeight(17)
        b.t = K.T(b, 12, "text")
        b.t:SetPoint("LEFT", 3, 0)
        b.hl = b:CreateTexture(nil, "BACKGROUND")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.09)
        b.hl:Hide()
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnEnter", function(self) self.hl:Show() end)
        b:SetScript("OnLeave", function(self) self.hl:Hide() end)
        b:SetScript("OnClick", nameClick)
        nameButtons[i] = b
        return b
    end
    local function rosterList()
        local GS = Addon.GroupSetups
        local names = GS and GS.RosterNames and GS:RosterNames() or {}
        local out = {}
        for i, n in ipairs(names) do out[i] = { name = n, group = 1 } end
        return out
    end
    paintPeople = function()
        local width = pScroll:GetWidth() or 0
        if width < 40 then return end
        local roster = rosterList()
        local grouped = RN.InGroup()
        if not grouped and #roster > 0 then source = "roster" elseif #roster == 0 then source = "group" end
        local list = source == "roster" and roster or RN.Group.members
        local by, order = {}, {}
        for _, m in ipairs(list) do
            if not by[m.group] then by[m.group] = {} order[#order + 1] = m.group end
            table.insert(by[m.group], m)
        end
        table.sort(order)
        local raid = source == "group" and RN.InRaid()
        local n, y = 0, 0
        pBody:SetWidth(width)
        for gi, g in ipairs(order) do
            local x0 = raid and 16 or 0
            local x = x0
            local l = groupLabels[gi]
            if raid then
                if not l then
                    l = K.T(pBody, 11, "accent")
                    groupLabels[gi] = l
                end
                l:ClearAllPoints()
                l:SetPoint("TOPLEFT", 1, -y - 3)
                l:SetText(tostring(g))
                l:Show()
            end
            for _, m in ipairs(by[g]) do
                n = n + 1
                local b = nameButton(n)
                b.member = m
                b.t:SetText(m.name)
                if m.hex then
                    local c = rgb(m.hex)
                    b.t:SetTextColor(c[1], c[2], c[3])
                else b.t:SetTextColor(K.C("text")) end
                b.t:SetAlpha(m.online == false and 0.45 or 1)
                b:SetWidth(ceil(b.t:GetStringWidth() or 40) + 7)
                if x > x0 and x + b:GetWidth() > width then x, y = x0, y + 18 end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, -y)
                b:Show()
                x = x + b:GetWidth() + 2
            end
            y = y + 18 + (raid and 2 or 0)
        end
        for i = n + 1, #nameButtons do nameButtons[i]:Hide() end
        for i = (raid and #order or 0) + 1, #groupLabels do groupLabels[i]:Hide() end
        pBody:SetHeight(max(10, y))
        local want = min(y + 14, floor((right:GetHeight() or 400) * 0.36))
        people:SetHeight(max(34, want))
    end

    local function phaseButton(i)
        local b = phaseButtons[i]
        if b then return b end
        b = CreateFrame("Button", nil, phaseRow)
        b:SetHeight(24)
        b.bg = K.solid(b:CreateTexture(nil, "BACKGROUND"), "button", 1)
        b.bg:SetAllPoints()
        b.t = K.T(b, 12, "text", "CENTER")
        b.t:SetPoint("CENTER")
        b:SetScript("OnClick", function(self)
            phase = self.phase
            paintPreview()
        end)
        phaseButtons[i] = b
        return b
    end

    local function share(first, last, room)
        local n, need, total, tight = last - first + 1, {}, 0, false
        for i = first, last do
            need[i] = K.TextWidth(toolList[i].label:GetText(), K.Style.type.body) + (toolList[i].arrow and 38 or 12)
            total, tight = total + need[i], tight or need[i] > room / n
        end
        for i = first, last do toolList[i]:SetWidth(floor(tight and need[i] + (room - total) / n or room / n)) end
    end
    layout = function()
        local w, h = root:GetWidth() or 0, root:GetHeight() or 0
        if w < 200 or h < 100 then return end
        local rest = w - LEFT - GAP * 2
        right:SetWidth(max(270, min(520, floor(rest * 0.38))))
        local midW = rest - right:GetWidth()
        local y = 0
        local named = cur.kind ~= "personal"
        nameBox:SetShown(named)
        bossDD:SetShown(named)
        personalTitle:SetShown(not named)
        moreDD:ClearAllPoints()
        moreDD:SetPoint("TOPRIGHT", mid, "TOPRIGHT", 0, 0)
        moreDD:SetHeight(ROW)
        undoBtn:ClearAllPoints()
        undoBtn:SetPoint("RIGHT", moreDD, "LEFT", -6, 0)
        bossDD:ClearAllPoints()
        bossDD:SetPoint("RIGHT", undoBtn, "LEFT", -6, 0)
        ed.fitBoss()
        nameBox:ClearAllPoints()
        nameBox:SetPoint("TOPLEFT")
        nameBox:SetPoint("RIGHT", bossDD, "LEFT", -6, 0)
        nameBox:SetHeight(ROW)
        y = ROW + 8
        tools:ClearAllPoints()
        tools:SetPoint("TOPLEFT", 0, -y)
        tools:SetPoint("RIGHT")
        local th = ICON
        local wide = midW >= 532
        toolList[8].after, toolList[11].after = wide and 8 or 10, wide and 8 or 10
        local x = lay(toolList, 1, 11, 0, 0, wide and 2 or 3)
        if wide then
            lay(toolList, 12, 20, x, 0, 2)
            share(21, 25, min(midW, 640) - 20)
            lay(toolList, 21, 25, 0, ICON + 5, 5)
            th = ICON * 2 + 5
        else
            x = lay(toolList, 12, 20, 0, ICON + 4, 3)
            toolList[21]:SetWidth(max(56, midW - x))
            lay(toolList, 21, 21, x, ICON + 4, 5)
            share(22, 25, midW - 15)
            lay(toolList, 22, 25, 0, ICON * 2 + 9, 5)
            th = ICON * 3 + 9
        end
        tools:SetHeight(th)
        y = y + th + 8
        field:ClearAllPoints()
        field:SetPoint("TOPLEFT", 0, -y)
        field:SetPoint("BOTTOMRIGHT", 0, 26)
        paintPeople()
        paintPreview()
    end

    local function row(i)
        local b = rows[i]
        if b then return b end
        b = CreateFrame("Button", nil, listBody)
        b.sel = K.solid(b:CreateTexture(nil, "BACKGROUND"), "accent", 0.11)
        b.sel:SetAllPoints()
        b.hl = b:CreateTexture(nil, "BACKGROUND")
        b.hl:SetAllPoints()
        b.hl:SetColorTexture(1, 1, 1, 0.05)
        b.hl:Hide()
        b.line = K.solid(b:CreateTexture(nil, "ARTWORK"), "accent", 1)
        b.line:SetPoint("TOPLEFT")
        b.line:SetPoint("BOTTOMLEFT")
        K.PixelLine(b.line, true, 2)
        b.t = K.T(b, 12, "text")
        b.t:SetPoint("TOPLEFT", 12, -6)
        b.t:SetWordWrap(true)
        b.dot = K.solid(b:CreateTexture(nil, "ARTWORK"), "accent", 1)
        b.dot:SetSize(5, 5)
        b.dot:SetPoint("RIGHT", -12, 0)
        b:SetScript("OnEnter", function(self) if self.target then self.hl:Show() end end)
        b:SetScript("OnLeave", function(self) self.hl:Hide() end)
        b:SetScript("OnClick", function(self) if self.target then load(self.target) end end)
        rows[i] = b
        return b
    end
    paintList = function()
        local d = RN.DB()
        local n, y = 0, 0
        local function put(text, target, dot)
            n = n + 1
            local b = row(n)
            b.target = target
            local on = target and key(target) == key()
            b:SetWidth(LEFT - 2)
            b.t:SetWidth(LEFT - (dot and 38 or 28))
            K.setFont(b.t, target and 12 or 11)
            b.t:SetText(text)
            b.t:SetTextColor(K.C(not target and "accent" or on and "white" or "text"))
            b.sel:SetShown(on or false)
            b.line:SetShown(on or false)
            b.dot:SetShown(dot or false)
            local h = max(26, ceil(b.t:GetStringHeight() or 12) + 13)
            if not target then y = y + 8 h = ceil(b.t:GetStringHeight() or 11) + 10 end
            b:SetHeight(h)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 1, -y)
            b:EnableMouse(target ~= nil)
            b:Show()
            y = y + h
        end
        put("Raid note", { kind = "main" }, d.work.main ~= nil)
        put("Personal note", { kind = "personal" })
        for _, g in ipairs(RN.DraftRows()) do
            put(g.name)
            for _, r in ipairs(g.rows) do put(RN.DraftTitle(r.note), { kind = "draft", id = r.note.id }) end
        end
        for i = n + 1, #rows do rows[i]:Hide() end
        listBody:SetHeight(max(10, y + 4))
    end

    paintTop = function()
        local n = note() or {}
        nameBox:SetValue(n.name or "")
        nameHint:SetShown(nameBox.box:GetText() == "" and not nameBox.box:HasFocus())
        bossDD:SetText(RN.BossLabel(n) or "No boss")
        ed.fitBoss()
    end
    function ed.fitBoss()
        local room = (mid:GetWidth() or 400) - 124
        local need = ceil((bossDD.label.GetUnboundedStringWidth and bossDD.label:GetUnboundedStringWidth() or bossDD.label:GetStringWidth() or 80)) + 42
        bossDD:SetSize(min(room - 80, max(130, need, floor(room * 0.4))), ROW)
    end

    local ME = {}
    paintPreview = function()
        if not root:IsVisible() then return end
        local text = current()
        local d = RN.DB()
        local own = cur.kind ~= "personal" and not who and d.personal or ""
        openDoc = RN.Parse(text, own, d.personalAt == "window")
        local phases = RN.Phases(openDoc)
        local running = RN.Fight() and RN.Fight().test
        local found = false
        for _, p in ipairs(phases) do if p == phase then found = true end end
        if not found then phase = nil end
        local x, py, rowW = 0, 0, right:GetWidth() or 270
        phaseRow:SetShown(#phases > 0 and not running)
        for i = 0, max(#phases, #phaseButtons - 1) do
            local show = #phases > 0 and i <= #phases
            local b = phaseButton(i + 1)
            b:SetShown(show)
            if show then
                b.phase = phases[i]
                b.t:SetText(i == 0 and "Before the pull" or (tonumber(phases[i]) and "Phase " or "") .. phases[i])
                local on = b.phase == phase
                b.t:SetTextColor(K.C(on and "white" or "dim"))
                local r, g, bl = K.C(on and "accent" or "button")
                b.bg:SetVertexColor(r, g, bl, on and 0.3 or 1)
                b:SetWidth(ceil(b.t:GetStringWidth() or 30) + 16)
                if x > 0 and x + b:GetWidth() > rowW then x, py = 0, py + 27 end
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", x, -py)
                x = x + b:GetWidth() + 3
            end
        end
        phaseRow:SetHeight(py + 24)
        view:SetPoint("TOPLEFT", 0, -(ROW + 6 + (phaseRow:IsShown() and py + 30 or 0)))
        view:SetPoint("TOPRIGHT", 0, -(ROW + 6 + (phaseRow:IsShown() and py + 30 or 0)))
        local ctx = RN.PreviewContext(who, not running and phase or nil)
        if running then ctx.fight = RN.Fight() end
        local o = RN.Options()
        local shown = RN.Layout(openDoc, ctx, o)
        for _, line in ipairs(shown.timers or ME) do line.state, line.sec = RN.TimerState(line.timer, ctx.fight and ctx.fight.start and ctx.fight or nil, GetTime()) end
        pane.hidePassed = d.hidePassed
        pane:SetStyle(d.size, d.outline)
        pane:SetView(shown)
        pane:Refresh()
        nothing:SetShown(#shown.lines == 0)
        local label = "As you"
        if who then label = who.label end
        asDD:SetText(label)
        testBtn.icon:SetTexture(K.TEX .. (running and "icon-stop" or "icon-play"))
        testBtn:SetEnabled(openDoc.clocks > 0 or running or false)

        local clean = RN.Clean(text)
        ed.found = RN.Check(clean)
        local first = ed.found[1]
        if first then
            local more = #ed.found - 1
            check.text:SetText(Addon.Tr("|cffffc24dLine %d:|r %s%s"):format(first.line, first.text:gsub("|", "||"), more > 0 and ("  |cffffc24d+%d|r"):format(more) or ""))
        else
            check.text:SetText("")
        end
        check:SetEnabled(first ~= nil)
        check:SetHeight(max(20, ceil(check.text:GetStringHeight() or 12) + 6))
        field:SetPoint("BOTTOMRIGHT", 0, check:GetHeight() + 6)
        local size = #clean
        bytes:SetText(size == 0 and "" or ("%s / %s"):format(BreakUpLargeNumbers and BreakUpLargeNumbers(size) or size, BreakUpLargeNumbers and BreakUpLargeNumbers(RN.MAX_SEND) or RN.MAX_SEND))
        bytes:SetTextColor(K.C(size > RN.MAX_SEND and "warning" or "dim"))
        if running then RN.Run() end
    end

    check:SetScript("OnEnter", function(self) self.text:SetAlpha(1) end)
    check:SetScript("OnClick", function(self)
        local function go(line)
            local text, at = eb:GetText(), 0
            for _ = 2, line do at = text:find("\n", at + 1, true) or at end
            eb:SetFocus()
            if eb.SetCursorPosition then eb:SetCursorPosition(at) end
        end
        if #ed.found == 1 then go(ed.found[1].line) return end
        local out = {}
        for i, e in ipairs(ed.found) do
            if i > 30 then break end
            out[i] = { text = e.text:gsub("|", "||"), tag = "Line " .. e.line, onClick = function() go(e.line) end }
        end
        K.openMenu(self, out, max(320, self:GetWidth()))
    end)

    local LABEL = { RAID = "Send to raid", PARTY = "Send to party", INSTANCE_CHAT = "Send to group" }
    paintFoot = function()
        local d = RN.DB()
        local m = d.main
        local ch = RN.Channel()
        local can, why = RN.CanSend()
        local state, part = RN.Sending()
        local personal = cur.kind == "personal"
        send:SetShown(not personal)
        local text = LABEL[ch or "RAID"]
        if state == "sending" then text = Addon.Tr("Sending %d%%"):format(floor(part * 100))
        elseif state == "waiting" then text = "Waiting"
        elseif RN.sentAt and GetTime() - RN.sentAt < 4 then text = "Sent" end
        send.label:SetText(text)
        fill:SetShown(state == "sending")
        if state == "sending" then fill:SetWidth(max(1, send:GetWidth() * part)) end
        local size = #RN.Clean(current())
        send:SetEnabled(can and size <= RN.MAX_SEND and state ~= "sending" and (size > 0 or m.text ~= ""))
        local edited = cur.kind == "main" and d.work.main ~= nil
        local differs = edited or (cur.kind == "draft" and RN.Clean(current()) ~= m.text)
        mine:SetShown(not personal and differs)
        drop:SetShown(edited)
        local room = (foot:GetWidth() or 700) - 8
        for _, b in ipairs({ send, mine, drop }) do if b:IsShown() then room = room - b:GetWidth() - 8 end end
        reach:SetWidth(max(80, room))
        status:SetWidth(max(80, room))
        local line
        if personal then line = d.personalAt == "window" and "In its own window" or "Below the raid note"
        elseif state == "waiting" then line = "Goes out after the fight"
        elseif RN.sendError then line = "|cffff7a66" .. RN.sendError .. "|r"
        elseif not can then line = why
        else
            local n = RN.Members() - 1
            line = Addon.Tr(n == 1 and "%d player online" or "%d players online"):format(n)
        end
        reach:SetText(line)
        local shown
        if not RN.Live() then shown = "No note on screen"
        else
            local at = stamp(m.at)
            local title = m.name and ("\"" .. m.name .. "\"") or Addon.Tr("On screen")
            if m.mineOnly then shown = Addon.Tr("%s: only on your screen"):format(title)
            elseif m.unsent then shown = Addon.Tr("%s: not sent"):format(title)
            elseif m.by then shown = Addon.Tr("%s: sent by %s%s"):format(title, m.by, at and ", " .. at or "")
            else shown = title end
            if m.partial then shown = shown .. ", " .. Addon.Tr("incomplete") end
        end
        if RN.other and not d.anyway then shown = "MRT is loaded and shows the note" end
        status:SetText(shown)
    end

    load = function(target)
        if ed.personalDue then commitPersonal() end
        if target.kind == "draft" and not RN.Draft(target.id) then target = { kind = "main" } end
        cur = target
        if spellPop then spellPop:Hide() end
        RN.DB().work.open = target.kind == "draft" and target.id or target.kind
        local n = note()
        local text = cur.kind == "personal" and RN.DB().personal or n and n.text or ""
        text = safe(text)
        loading, ed.seen = true, text
        eb:SetText(text)
        if eb.SetCursorPosition then eb:SetCursorPosition(0) end
        loading = false
        scroll:SetVerticalScroll(0)
        vScroll:SetVerticalScroll(0)
        phase = nil
        RN.sendError = nil
        if not undo[key()] then undo[key()] = {} end
        pushUndo()
        paintUndo()
        paintTop()
        layout()
        paintList()
        paintFoot()
    end
    ed.Load = load
    function ed.Current() return cur end

    nameBox.box:SetScript("OnTextChanged", function(self, user)
        nameHint:SetShown(self:GetText() == "" and not self:HasFocus())
        if not user then return end
        local n = cur.kind == "main" and workMain() or note()
        if n then
            local v = self:GetText()
            n.name = v ~= "" and v or nil
            nameBox.value = v
            soon()
        end
    end)
    nameBox.box:HookScript("OnEditFocusGained", function() nameHint:Hide() end)
    nameBox.box:HookScript("OnEditFocusLost", function(self) nameHint:SetShown(self:GetText() == "") end)

    bossDD.onOpen = function(self)
        local n = note() or {}
        local function pick(b)
            local w = cur.kind == "main" and workMain() or note()
            if not w then return end
            w.boss, w.bossName, w.raid = b and b.id or nil, b and b.name or nil, b and b.raid or nil
            paintTop()
            settle()
        end
        local out = { { text = "No boss", checked = not (n.boss or n.bossName), onClick = function() pick() end } }
        for _, r in ipairs(RN.Raids()) do
            out[#out + 1] = { text = r.name, header = true }
            for _, b in ipairs(r.bosses) do
                out[#out + 1] = { text = b.name, checked = (n.boss and n.boss == b.id) or (not n.boss and n.bossName == b.name) or false, onClick = function() pick(b) end }
            end
        end
        K.openMenu(self, out, 230)
    end

    asDD.onOpen = function(self)
        local out = { { text = "As you", checked = not who, onClick = function() who = nil paintPreview() end } }
        local function add(label, w, color, on)
            w.label = "As " .. label
            out[#out + 1] = { text = label, color = color, checked = on, onClick = function() who = w paintPreview() end }
        end
        if RN.InGroup() then
            out[#out + 1] = { text = "Players", header = true }
            local list = {}
            for i, m in ipairs(RN.Group.members) do list[i] = m end
            table.sort(list, function(a, b) if a.group ~= b.group then return a.group < b.group end return a.name < b.name end)
            for _, m in ipairs(list) do add(m.name, { member = m }, m.hex and rgb(m.hex), who and who.member == m) end
        end
        out[#out + 1] = { text = "Classes", header = true }
        for _, c in ipairs(RN.CLASSES) do
            local tint = RN.ClassHex(c) and rgb(RN.ClassHex(c))
            for _, r in ipairs(({ WARRIOR = { "t", "d" }, PALADIN = { "t", "h", "d" }, PRIEST = { "h", "d" }, SHAMAN = { "h", "d" }, DRUID = { "t", "h", "d" } })[c] or { "d" }) do
                local role = ({ t = "tank", h = "healer", d = "damage" })[r]
                local single = c == "HUNTER" or c == "ROGUE" or c == "MAGE" or c == "WARLOCK"
                add(classLabel(c) .. (single and "" or ", " .. role), { class = c, role = r }, tint, who and who.class == c and who.role == r)
            end
        end
        K.openMenu(self, out, max(200, self:GetWidth()))
    end

    testBtn:SetScript("OnClick", function()
        local ok, reason = RN.Test()
        if not ok then RN.Say(reason) end
        paintPreview()
    end)

    local function draftFrom(n, text)
        return RN.NewDraft({ text = text or n.text, name = n.name, boss = n.boss, bossName = n.bossName, raid = n.raid })
    end
    add:SetScript("OnClick", function()
        local e = RN.NewDraft({})
        load({ kind = "draft", id = e.id })
        nameBox.box:SetFocus()
    end)

    moreDD.onOpen = function(self)
        local out = {}
        local n = note() or {}
        local text = current()
        local empty = not text:find("%S")
        if cur.kind == "draft" then
            out[#out + 1] = { text = "Duplicate", onClick = function() load({ kind = "draft", id = draftFrom(n).id }) end }
        else
            out[#out + 1] = { text = "Save as draft", disabled = empty, onClick = function() load({ kind = "draft", id = draftFrom(n, text).id }) end }
        end
        if cur.kind ~= "personal" then
            out[#out + 1] = { text = "Copy to personal note", disabled = empty, onClick = function() RN.SetPersonal(text) load({ kind = "personal" }) end }
            if RN.ChatRunning() then out[#out + 1] = { text = "Stop writing in chat", onClick = RN.StopChat }
            else out[#out + 1] = { text = "Write in group chat", disabled = empty or not RN.Channel() or RN.Locked(), onClick = function() RN.WriteChat(text) end } end
        end
        if cur.kind == "draft" then
            out[#out + 1] = { text = "Delete", color = { 1, 0.45, 0.4 }, onClick = function()
                local id = cur.id
                local function go() RN.DeleteDraft(id) load({ kind = "main" }) end
                if empty then go() else K.AskBox("Delete this draft?", RN.DraftTitle(n), "Delete", go) end
            end }
        end
        if cur.kind == "main" then
            local list = RN.History()
            if #list > 0 then
                out[#out + 1] = { text = "Earlier notes", header = true }
                for _, e in ipairs(list) do
                    out[#out + 1] = { text = RN.DraftTitle(e), tag = (stamp(e.at) or "") .. (e.by and "  " .. e.by or ""), onClick = function()
                        local w = workMain()
                        w.text, w.name, w.boss, w.bossName, w.raid = e.text, e.name, e.boss, e.bossName, e.raid
                        load({ kind = "main" })
                        settle()
                    end }
                end
            end
        end
        K.openMenu(self, out, 260)
    end

    send:SetScript("OnClick", function()
        local n = note()
        if not n then return end
        local ok, why = RN.Send({ text = current(), name = n.name, boss = n.boss, bossName = n.bossName, raid = n.raid })
        if not ok then RN.sendError = why paintFoot() return end
        if cur.kind == "main" then RN.DB().work.main = nil end
        eb:ClearFocus()
        C_Timer.After(4.1, function() if root:IsVisible() then paintFoot() end end)
        settle()
    end)
    mine:SetScript("OnClick", function()
        local n = note()
        if not n then return end
        RN.SetMain(current(), { name = n.name, boss = n.boss, bossName = n.bossName, raid = n.raid, by = RN.MyName(), mineOnly = true })
        if cur.kind == "main" then RN.DB().work.main = nil end
        settle()
    end)
    drop:SetScript("OnClick", function()
        pushUndo()
        RN.DB().work.main = nil
        load({ kind = "main" })
    end)

    root:SetScript("OnSizeChanged", layout)
    root:HookScript("OnShow", function()
        RN.editing = true
        local open = RN.DB().work.open
        RN.ReadGroup()
        RN.Raids(true)
        load(type(open) == "number" and { kind = "draft", id = open } or { kind = open == "personal" and "personal" or "main" })
        RN.ShowWindows()
    end)
    root:HookScript("OnHide", function()
        RN.editing = nil
        if ed.personalDue then commitPersonal() end
        local f = RN.Fight()
        if f and f.test and next(f.named) == nil then RN.Test(false) end
        RN.ShowWindows()
    end)
    local out = CreateFrame("Frame")
    out:RegisterEvent("PLAYER_LOGOUT")
    out:SetScript("OnEvent", function() if ed.personalDue then RN.DB().personal = RN.Clean(current(), RN.MAX_READ) end end)

    RN.OnChange(function(what)
        if not root:IsVisible() then return end
        if what == "note" then
            if cur.kind == "main" and not RN.DB().work.main and eb:GetText() ~= safe(RN.Text()) then load({ kind = "main" }) return end
            paintFoot()
            paintPreview()
        elseif what == "send" then paintFoot()
        elseif what == "drafts" then paintList()
        elseif what == "group" then
            who = who and who.class and who or nil
            paintPeople()
            paintPreview()
            paintFoot()
        elseif what == "fight" or what == "settings" then paintPreview() paintFoot() end
    end)
    K.paint(function() if root:IsVisible() then paintList() paintPreview() end end)
    return ed
end

local function buildSettings(root, UI)
    local g = K.Grid(root, 0, UI)
    local function get(k) return function() return RN.DB()[k] end end
    local function set(k) return function(v) RN.Set(k, v) end end
    local function toggle(label, k, tip) return g:Toggle(label, get(k), set(k), tip) end

    g:Section("Window")
    toggle("Show the raid note", "on")
    g:Choice("When", { { "always", "Always" }, { "group", "In a group" }, { "raid", "In raids" }, { "mine", "When it mentions me" } }, get("show"), set("show"), 190)
    g:Choice("In combat", { { "always", "Stays" }, { "out", "Hidden in combat" }, { "in", "Only in combat" } }, get("combat"), set("combat"), 190)
    g:Choice("Personal note", { { "below", "Below the raid note" }, { "window", "In its own window" }, { "only", "Instead of the raid note" } }, get("personalAt"), set("personalAt"), 190)
    toggle("Locked", "locked")
    g:Button("Position and size", "Reset", function() RN.ResetPlace() end, 110)

    g:Section("Look")
    g:Slider("Text size", 8, 32, 1, get("size"), set("size"))
    g:Slider("Background", 0, 100, 5, function() return floor(RN.DB().back * 100 + 0.5) end, function(v) RN.Set("back", v / 100) end, function(v) return v .. "%" end)
    toggle("Outlined text", "outline")

    g:Section("Timers")
    toggle("Run the timers in a fight", "timers", "Off: the note shows the written times and nothing runs in a fight.")
    g:Choice("Glow in the last 5 seconds", { { "note", "When the note asks for it" }, { "mine", "For all my timers" }, { "off", "Never" } }, get("glow"), set("glow"), 200)
    toggle("Only my timers", "onlyMine", "Timer lines without your name are hidden.")
    toggle("Hide timers that are over", "hidePassed")
    g:Choice("My role", { { "auto", "From my talents" }, { "tank", "Tank" }, { "healer", "Healer" }, { "damage", "Damage" } }, get("role"), set("role"), 190)

    g:Section("Notes from others")
    toggle("Take notes from everyone in the raid", "acceptAll", "Off: only from the raid leader and assistants.")
    toggle("Keep them as drafts", "keep")
    toggle("Flash when a note arrives", "flash")
    toggle("Say in chat who sent it", "say")
    local anyway = g:Toggle("Show it although MRT is loaded", get("anyway"), set("anyway"))
    root:HookScript("OnShow", function()
        anyway:SetShown(RN.other and true or false)
        g:Refresh()
    end)
    return g
end

function Addon.CreateRaidNotePage(page, UI)
    local views, built = {}, {}
    local tabs
    local function open(key)
        if built[key] or not page:IsVisible() then return end
        built[key] = true
        local root = CreateFrame("Frame", nil, tabs.views[key])
        root:Hide()
        root:SetPoint("TOPLEFT", 0, -44)
        root:SetPoint("BOTTOMRIGHT")
        views[key] = key == "note" and buildEditor(root) or buildSettings(root, UI)
        root:Show()
        K.repaint()
    end
    tabs = K.SubTabs(page, { { "note", "Note" }, { "settings", "Settings" } }, open)
    tabs:Select("note")
    page:HookScript("OnShow", function() open(tabs.current) end)
    Addon.RaidNotePage = { frame = page, views = views, SelectView = function(key) tabs:Select(key) end }
end
