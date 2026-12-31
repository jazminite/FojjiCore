local _, Addon = ...

-- Settings search: one box in the window's sidebar that finds any setting, section, tab or page and
-- takes you to it. Controls report themselves as they are made (Note, Gate); where each one lives is
-- worked out from its parents when a search needs it, so pages don't have to say.
local S = {}
Addon.Search = S

local MAX_RESULTS = 30
local POP_W, HEAD_ROW = 430, 28
local TEXT_X, PAD_R = 34, 12
local SEP = "  ·  "

local ctx
local noted = {}
local heads = setmetatable({}, { __mode = "k" })
local gates = setmetatable({}, { __mode = "k" })
local dirty = true

------------------------------------------------------------------ what controls report

-- a labelled control: obj is its frame (or its label), grid the K.Grid it is a row or heading of
function S.Note(obj, label, tip, kind, grid)
    if type(obj) ~= "table" or type(label) ~= "string" or label == "" then return end
    local rec = { obj = obj, label = label, tip = type(tip) == "string" and tip ~= "" and tip or nil, kind = kind or "row" }
    if rec.kind == "section" or rec.kind == "card" then heads[obj] = label end
    local items = type(grid) == "table" and grid.items
    if items then
        if rec.kind == "section" then
            rec.item = items[#items]
        else
            for i = #items, 1, -1 do
                if items[i].kind == "section" then rec.item = items[i] break end
            end
        end
    end
    noted[#noted + 1] = rec
    dirty = true
end

-- a frame that only shows after open() is called (a tab's view)
function S.Gate(frame, label, open)
    if type(frame) ~= "table" or type(open) ~= "function" then return end
    gates[frame] = { label = type(label) == "string" and label or "", open = open }
    dirty = true
end

------------------------------------------------------------------ the index

local function plain(s)
    s = tostring(s or "")
    if s:find("|", 1, true) then
        s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|n", " "):gsub("|", "")
    end
    s = s:gsub("%s+", " ")
    return (s:gsub("^ ", ""):gsub(" $", ""))
end

local function tr(s)
    if Addon.Tr then return Addon.Tr(s) end
    return s
end

local function usable(page)
    return ctx and ctx.pages[page] and ctx.tabs[page] and not (Addon.Hidden and Addon.Hidden[page]) and true or false
end

local function pageTitle(page)
    local p = ctx.pages[page]
    return plain(tr(p and p.titleText or page))
end

local fixed
local entries, byKey = {}, {}

local function add(list, e)
    if not usable(e.page) then return nil end
    local raw = e.label
    e.label = plain(tr(raw))
    if e.label == "" then return nil end
    e.low = e.label:lower()
    local alt = plain(raw):lower()
    e.alt = alt ~= e.low and alt or nil
    if e.desc then
        e.desc = plain(tr(e.desc))
        if e.desc == "" then e.desc = nil end
    end
    e.descLow = e.desc and e.desc:lower() or nil
    e.crumb = e.crumb ~= "" and e.crumb or nil
    e.title = pageTitle(e.page)
    e.ctxLow = (e.title .. " " .. (e.crumb or "")):lower()
    e.findLow = e.find and e.find:lower() or nil
    e.key = e.page .. "\1" .. (e.crumb or "") .. "\1" .. e.low
    local had = byKey[e.key]
    if had then
        -- the same setting met twice: keep one result, pointing at the control that exists
        if e.target then had.target, had.path, had.item = e.target, e.path, e.item end
        if not had.desc and e.desc then had.desc, had.descLow = e.desc, e.descLow end
        return had
    end
    e.words, e.at = {}, {}
    for at, word in e.low:gmatch("()([%w\128-\255]+)") do
        e.words[#e.words + 1] = word
        e.at[#e.at + 1] = at
    end
    byKey[e.key] = e
    list[#list + 1] = e
    e.order = #list
    return e
end

local function crumbOf(...)
    local out
    for i = 1, select("#", ...) do
        local part = select(i, ...)
        if part and part ~= "" then out = out and (out .. SEP .. part) or part end
    end
    return out
end

-- the Tweaks and Games pages build on first open; their settings are read from the same list they use
local function tweakReveal(page, cat, group, label)
    return function()
        local P = Addon.QoLPage
        local api = P and P.built and P.built[ctx.pages[page]]
        -- the second value says the page was there to ask
        if api and api.Reveal then return api.Reveal(cat, group, label), true end
    end
end

local TWEAK_KINDS = { toggle = true, choice = true, slider = true, input = true, test = true }
local function addTweaks(list, page, opts)
    local P = Addon.QoLPage
    if not (P and P.Build and usable(page)) then return end
    opts.index, opts.db = true, FojjiCoreDB or {}
    opts.fonts = function() return {} end
    local ok, cats = pcall(P.Build, nil, opts)
    if not ok or type(cats) ~= "table" then return end
    local single = #cats == 1
    for _, c in ipairs(cats) do
        local catName = not single and plain(tr(c.title)) or nil
        if catName then
            add(list, { label = c.title, page = page, kind = "section", reveal = tweakReveal(page, c.key) })
        end
        for _, g in ipairs(c.groups or {}) do
            local group = g[1]
            if type(group) == "string" then
                add(list, { label = group, desc = g.sub, page = page, kind = "section", crumb = catName,
                    reveal = tweakReveal(page, c.key, group) })
                for _, def in ipairs(type(g[2]) == "table" and g[2] or {}) do
                    local kind, label = def[1], def[2]
                    if TWEAK_KINDS[kind] and type(label) == "string" then
                        local tip = ((kind == "choice" or kind == "slider") and def[6]) or (kind == "test" and def[3]) or def[5]
                        add(list, { label = label, desc = type(tip) == "string" and tip or nil, find = def.find,
                            page = page, kind = "row", crumb = crumbOf(catName, plain(tr(group))),
                            reveal = tweakReveal(page, c.key, group, label) })
                    end
                end
            end
        end
    end
end

local function addFixed()
    local list = {}
    local names = {}
    for name in pairs(ctx.pages) do names[#names + 1] = name end
    table.sort(names)
    for _, name in ipairs(names) do
        local p = ctx.pages[name]
        add(list, { label = p.titleText or name, desc = p.subText, page = name, kind = "page" })
    end
    addTweaks(list, "qol", { skip = "games" })
    addTweaks(list, "games", { only = "games" })
    -- the Keybindings page lists its keys the first time it opens
    local KB = Addon.Keybinds
    if KB and KB.Entries and usable("keybinds") then
        local ok, keys = pcall(KB.Entries)
        for _, e in ipairs(ok and keys or {}) do
            if type(e.label) == "string" then
                add(list, { label = e.label, page = "keybinds", kind = "row", crumb = plain(tr(e.group or "Other")) })
            end
        end
    end
    return list
end

-- from a control up to its page: the page's name, the tabs on the way and the card it sits in
local function locate(obj, pageOf)
    local f = obj
    if f.IsObjectType and (f:IsObjectType("FontString") or f:IsObjectType("Texture")) then f = f:GetParent() end
    local target, path, head = f, nil, nil
    local n = 0
    while type(f) == "table" and n < 40 do
        local page = pageOf[f]
        if page then return target, page, path, head end
        if gates[f] then
            path = path or {}
            table.insert(path, 1, f)
        end
        if not head and f ~= target and heads[f] then head = heads[f] end
        f = f.GetParent and f:GetParent()
        n = n + 1
    end
end

local function tabCrumb(path, upTo)
    local out
    for i = 1, upTo do
        local label = plain(tr(gates[path[i]].label))
        if label ~= "" then out = out and (out .. SEP .. label) or label end
    end
    return out
end

local function rebuild()
    if not ctx then return end
    entries, byKey = {}, {}
    if not fixed then
        fixed = addFixed()
        byKey = {}
    end
    for i = 1, #fixed do
        local e = fixed[i]
        entries[i], byKey[e.key], e.order = e, e, i
    end
    local pageOf = {}
    for name, page in pairs(ctx.pages) do pageOf[page] = name end
    for frame, gate in pairs(gates) do
        local target, page, path = locate(frame, pageOf)
        if page and gate.label ~= "" then
            add(entries, { label = gate.label, desc = frame.subText, page = page, kind = "tab", path = path, target = target,
                crumb = tabCrumb(path, #path - 1) })
        end
    end
    for i = 1, #noted do
        local rec = noted[i]
        local target, page, path, head = locate(rec.obj, pageOf)
        if page then
            local section = rec.item and rec.item.f ~= target and heads[rec.item.f] or head
            add(entries, { label = rec.label, desc = rec.tip, page = page, kind = rec.kind == "card" and "section" or rec.kind,
                path = path, target = target, item = rec.item,
                crumb = crumbOf(path and tabCrumb(path, #path), section and plain(tr(section))) })
        end
    end
    dirty = false
end

------------------------------------------------------------------ matching

local function wordByte(b)
    return b ~= nil and ((b >= 97 and b <= 122) or (b >= 48 and b <= 57) or (b >= 65 and b <= 90) or b >= 128)
end

-- 2 when needle starts a word in hay, 1 when it sits inside one; then where
local function spot(hay, needle)
    local from, inside = 1, nil
    while true do
        local i = hay:find(needle, from, true)
        if not i then break end
        if i == 1 or not wordByte(hay:byte(i - 1)) then return 2, i end
        inside = inside or i
        from = i + 1
    end
    if inside then return 1, inside end
end

-- edit distance with swapped neighbours counted once; gives up past the limit
local rowA, rowB, rowC = {}, {}, {}
local function distance(a, b, limit)
    local la, lb = #a, #b
    if la - lb > limit or lb - la > limit then return limit + 1 end
    local prev2, prev, cur = rowA, rowB, rowC
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        cur[0] = i
        local ai, best = a:byte(i), i
        for j = 1, lb do
            local bj = b:byte(j)
            local v = prev[j - 1] + (ai == bj and 0 or 1)
            if prev[j] + 1 < v then v = prev[j] + 1 end
            if cur[j - 1] + 1 < v then v = cur[j - 1] + 1 end
            if i > 1 and j > 1 and ai == b:byte(j - 1) and a:byte(i - 1) == bj and prev2[j - 2] + 1 < v then
                v = prev2[j - 2] + 1
            end
            cur[j] = v
            if v < best then best = v end
        end
        if best > limit then return limit + 1 end
        prev2, prev, cur = prev, cur, prev2
    end
    return prev[lb]
end

-- a word of the label the typed word is a near miss of (a slip of one letter, two in long words)
local function near(e, w)
    local n = #w
    if n < 4 then return nil end
    local limit = n >= 8 and 2 or 1
    local first = w:byte(1)
    for i = 1, #e.words do
        local word = e.words[i]
        if word:byte(1) == first and #word >= n - limit then
            if distance(w, word, limit) <= limit or (#word > n and distance(w, word:sub(1, n), limit) <= limit) then
                return i
            end
        end
    end
end

-- a heading is a fair answer, but the setting itself comes first
local KIND_BIAS = { page = 8, tab = 6, section = -40, row = 0 }

local function score(e, words, n, whole, fuzzy)
    local total, own = 0, false
    for i = 1, n do
        local w = words[i]
        local s = 0
        local k, at = spot(e.low, w)
        if k then
            s = (k == 2 and 100 or 70) + (at == 1 and 12 or 0)
            own = true
        elseif e.alt and e.alt:find(w, 1, true) then
            s, own = 70, true
        else
            k = spot(e.ctxLow, w)
            if k then s = k == 2 and 40 or 28 end
            if e.descLow then
                k = spot(e.descLow, w)
                local d = k and (k == 2 and 34 or 22) or 0
                if d > 0 then own = true end
                if d > s then s = d end
            end
            if e.findLow and e.findLow:find(w, 1, true) then
                own = true
                if s < 34 then s = 34 end
            end
            if s == 0 and fuzzy and near(e, w) then s, own = 18, true end
        end
        if s == 0 then return nil end
        total = total + s
    end
    if not own then return nil end
    if n > 1 and e.low:find(whole, 1, true) then total = total + 40 end
    local cover = math.floor(20 * #whole / (#e.low + 1))
    return total + (cover > 20 and 20 or cover) + (KIND_BIAS[e.kind] or 0)
end

local function better(a, b)
    if a.score ~= b.score then return a.score > b.score end
    if #a.low ~= #b.low then return #a.low < #b.low end
    if a.low ~= b.low then return a.low < b.low end
    return a.order < b.order
end

local qWords = {}
local function split(text)
    text = plain(text):lower()
    local n = 0
    for w in text:gmatch("%S+") do
        n = n + 1
        qWords[n] = w
    end
    for i = n + 1, #qWords do qWords[i] = nil end
    return text, n
end

-- the best matches for what was typed, best first
function S.Find(text)
    if dirty then rebuild() end
    local whole, n = split(text)
    local hits = {}
    if n == 0 then return hits, qWords, 0 end
    for i = 1, #entries do
        local e = entries[i]
        local s = score(e, qWords, n, whole, false)
        e.score = s
        if s then hits[#hits + 1] = e end
    end
    if #hits < 3 then
        for i = 1, #entries do
            local e = entries[i]
            if not e.score then
                local s = score(e, qWords, n, whole, true)
                e.score = s
                if s then hits[#hits + 1] = e end
            end
        end
    end
    table.sort(hits, better)
    for i = #hits, MAX_RESULTS + 1, -1 do hits[i] = nil end
    return hits, qWords, n
end

-- the label with the matched letters in the accent colour
local function marked(e, words, n, hex)
    local from, to, count = {}, {}, 0
    for i = 1, n do
        local w = words[i]
        local _, at = spot(e.low, w)
        local len = #w
        if not at then
            local wi = near(e, w)
            if wi then at, len = e.at[wi], math.min(#w, #e.words[wi]) end
        end
        if at then
            count = count + 1
            from[count], to[count] = at, at + len - 1
        end
    end
    if count == 0 then return e.label end
    -- put the spans in reading order, then join any that touch
    for i = 2, count do
        local f, t, j = from[i], to[i], i - 1
        while j >= 1 and from[j] > f do
            from[j + 1], to[j + 1] = from[j], to[j]
            j = j - 1
        end
        from[j + 1], to[j + 1] = f, t
    end
    local out, pos = {}, 1
    local i = 1
    while i <= count do
        local f, t = from[i], to[i]
        while i < count and from[i + 1] <= t + 1 do
            i = i + 1
            if to[i] > t then t = to[i] end
        end
        if f > pos then out[#out + 1] = e.label:sub(pos, f - 1) end
        out[#out + 1] = hex .. e.label:sub(f, t) .. "|r"
        pos = t + 1
        i = i + 1
    end
    if pos <= #e.label then out[#out + 1] = e.label:sub(pos) end
    return table.concat(out)
end
S.Marked = marked

------------------------------------------------------------------ going to a result

local glow
local function flash(target)
    local K = Addon.UIKit
    if not glow then
        glow = CreateFrame("Frame")
        glow:Hide()
        glow:EnableMouse(false)
        glow.fill = glow:CreateTexture(nil, "BACKGROUND")
        glow.fill:SetTexture(K.TEX .. "grad-h")
        glow.fill:SetAllPoints()
        glow.fill:SetBlendMode("ADD")
        glow.edge = K.Border(glow, "accent", 1)
        glow.bar = K.solid(glow:CreateTexture(nil, "ARTWORK"), "accent", 1)
        glow.bar:SetPoint("TOPLEFT")
        glow.bar:SetPoint("BOTTOMLEFT")
        glow.bar:SetWidth(2)
        K.paint(function()
            local r, g, b = K.C("accent")
            glow.fill:SetVertexColor(r, g, b, 0.30)
        end)
        local ag = glow:CreateAnimationGroup()
        local function step(order, from, to, dur)
            local a = ag:CreateAnimation("Alpha")
            a:SetOrder(order)
            a:SetFromAlpha(from)
            a:SetToAlpha(to)
            a:SetDuration(dur)
        end
        -- in, a dip and back, a short hold, then away
        step(1, 0, 1, 0.16)
        step(2, 1, 0.4, 0.35)
        step(3, 0.4, 1, 0.3)
        step(4, 1, 1, 0.35)
        step(5, 1, 0, 0.9)
        if ag.SetToFinalAlpha then ag:SetToFinalAlpha(true) end
        ag:SetScript("OnFinished", function() glow:Hide() end)
        glow:SetScript("OnHide", function(self)
            ag:Stop()
            self:Hide()
        end)
        glow.ag = ag
    end
    glow.ag:Stop()
    glow:Hide()
    glow:SetParent(target)
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", target, "TOPLEFT", -1, 1)
    glow:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 1, -1)
    glow:SetFrameLevel((target:GetFrameLevel() or 1) + 8)
    glow:SetAlpha(0)
    glow:Show()
    glow.ag:Play()
end

local function scrollTo(scroll, child, target)
    local top, a, b = child:GetTop(), target:GetTop(), target:GetBottom()
    local view = scroll:GetHeight()
    if not (top and a and b and view and view > 0) then return false end
    local at, h = top - a, a - b
    local range = math.max(0, (child:GetHeight() or 0) - view)
    local cur = scroll:GetVerticalScroll() or 0
    if at < cur + 6 or at + h > cur + view - 6 then
        scroll:SetVerticalScroll(math.max(0, math.min(range, math.floor(at - (view - h) * 0.3))))
    end
    return true
end

-- scrolls every list the control sits in until it is in view
local function bring(target)
    if not (target.IsVisible and target:IsVisible()) then return false end
    local child, p = target, target:GetParent()
    local n = 0
    while type(p) == "table" and p ~= ctx.frame and n < 40 do
        if p.GetScrollChild and p:GetScrollChild() == child and not scrollTo(p, child, target) then return false end
        child, p = p, p.GetParent and p:GetParent()
        n = n + 1
    end
    return true
end

local function lit(target)
    return glow ~= nil and glow:IsShown() and glow:GetParent() == target
end

-- a page may build, lay itself out or fold its sections open a frame or two after it is picked, so
-- the control is looked for again until it is on screen, then kept in view while the page settles
local SETTLE_STEP, SETTLE_TRIES, SETTLE_HOLD, REVEAL_MAX = 0.05, 30, 6, 4

local visit = 0
local function openEntry(e)
    if not (ctx and e and usable(e.page)) then return end
    visit = visit + 1
    local my = visit
    ctx.select(e.page)
    local page = ctx.pages[e.page]
    local live, target, opened, done
    local asked = 0

    -- finds the control: a page that builds on first open is asked for it, any other has its tabs
    -- and its section opened
    local function resolve()
        if e.reveal then
            if asked >= REVEAL_MAX or (target and target.IsVisible and target:IsVisible()) then return end
            local ok, found, built = pcall(e.reveal)
            if not ok then done = true return end
            if built then
                asked = asked + 1
                target = type(found) == "table" and found or nil
                -- a category has nothing of its own to light up
                if not target then done = true end
            end
            return
        end
        if not (live and live.target) then
            live = e
            if not e.target and e.kind ~= "page" then
                -- its page has just built: the control is known now
                if dirty then rebuild() end
                live = byKey[e.key] or e
            end
        end
        target = live.target
        local mark = target or live
        if opened ~= mark then
            opened = mark
            for _, frame in ipairs(live.path or {}) do
                local gate = gates[frame]
                if gate then pcall(gate.open) end
            end
            local item = live.item
            if item and item.open == false and item.f and item.f.GetScript then
                local click = item.f:GetScript("OnClick")
                if click then pcall(click, item.f) end
            end
        end
        if live.kind == "page" or (live.kind == "tab" and target) then done = true end
    end

    local tries, held = 0, 0
    local function settle()
        if my ~= visit then return end
        -- the window was closed or another page picked: leave it be
        if not (page and page:IsVisible()) then return end
        tries = tries + 1
        resolve()
        if done then return end
        if target and bring(target) then
            if not lit(target) then flash(target) end
            held = held + 1
            if held > SETTLE_HOLD then return end
        end
        if tries < SETTLE_TRIES then C_Timer.After(SETTLE_STEP, settle) end
    end
    resolve()
    if not done then C_Timer.After(SETTLE_STEP, settle) end
end
S.Open = openEntry

------------------------------------------------------------------ the box and its results

local ui

local function recent()
    FojjiCoreDB = FojjiCoreDB or {}
    if type(FojjiCoreDB.searchRecent) ~= "table" then FojjiCoreDB.searchRecent = {} end
    return FojjiCoreDB.searchRecent
end

local function remember(e)
    local list = recent()
    for i = #list, 1, -1 do
        if list[i] == e.key then table.remove(list, i) end
    end
    table.insert(list, 1, e.key)
    for i = #list, 6, -1 do list[i] = nil end
end

local function headRow(i)
    local K = Addon.UIKit
    local f = ui.heads[i]
    if f then return f end
    f = CreateFrame("Frame", nil, ui.child)
    f:SetHeight(HEAD_ROW)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    if f.icon.SetSnapToPixelGrid then f.icon:SetSnapToPixelGrid(true) end
    if f.icon.SetTexelSnappingBias then f.icon:SetTexelSnappingBias(0) end
    f.icon:SetSize(16, 16)
    f.icon:SetPoint("LEFT", 12, -2)
    K.paint(function() f.icon:SetVertexColor(K.C("accent")) end)
    f.title = K.T(f, 11, "tab")
    f.title:SetPoint("LEFT", TEXT_X, -2)
    f.rule = K.Hairline(f)
    f.rule:SetPoint("BOTTOMLEFT", 12, 0)
    f.rule:SetPoint("BOTTOMRIGHT", -PAD_R, 0)
    ui.heads[i] = f
    return f
end

local function paintRow(r)
    r.wash:SetShown(r.picked)
    r.bar:SetShown(r.picked)
    r.hover:SetShown(r.over and not r.picked)
end

local pick
local function resultRow(i)
    local K = Addon.UIKit
    local r = ui.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, ui.child)
    r.wash = r:CreateTexture(nil, "BACKGROUND")
    r.wash:SetTexture(K.TEX .. "grad-h")
    r.wash:SetAllPoints()
    K.paint(function()
        local cr, cg, cb = K.C("accent")
        r.wash:SetVertexColor(cr, cg, cb, 0.22)
    end)
    r.hover = r:CreateTexture(nil, "BACKGROUND")
    r.hover:SetTexture(K.WHITE)
    r.hover:SetAllPoints()
    r.hover:SetVertexColor(1, 1, 1, 0.04)
    r.bar = K.solid(r:CreateTexture(nil, "ARTWORK"), "accent", 1)
    r.bar:SetPoint("TOPLEFT")
    r.bar:SetPoint("BOTTOMLEFT")
    r.bar:SetWidth(2)
    r.name = K.T(r, 13, "text")
    r.where = K.T(r, 11, "tab")
    r.note = K.T(r, 11, "dim")
    for _, fs in ipairs({ r.name, r.where, r.note }) do
        fs:SetWordWrap(true)
        fs:SetJustifyV("TOP")
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(true) end
    end
    r:SetScript("OnEnter", function(self) self.over = true paintRow(self) end)
    r:SetScript("OnLeave", function(self) self.over = false paintRow(self) end)
    r:SetScript("OnHide", function(self) self.over = false end)
    r:SetScript("OnClick", function(self) if self.entry then pick(self.entry) end end)
    paintRow(r)
    ui.rows[i] = r
    return r
end

local function tall(fs, least)
    local h = fs.GetStringHeight and fs:GetStringHeight()
    h = math.ceil(tonumber(h) or 0)
    return h < least and least or h
end

local function wide(fs)
    local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or (fs.GetStringWidth and fs:GetStringWidth())
    return math.ceil(tonumber(w) or 0)
end

local function copyIcon(tex, page)
    local tab = ctx.tabs[page]
    local src = tab and tab.icon
    local file = src and src.GetTexture and src:GetTexture()
    if not file then tex:Hide() return end
    tex:SetTexture(file)
    tex:SetTexCoord(src:GetTexCoord())
    local w, h = src:GetSize()
    if w and h and w > 0 and h > 0 then tex:SetSize(w, h) end
    tex:Show()
end

local function keepInView(r)
    local view = ui.viewH or 0
    local range = math.max(0, (ui.childH or 0) - view)
    local cur = ui.scroll:GetVerticalScroll() or 0
    local to = cur
    if r.y - (r.first and HEAD_ROW or 0) < cur then
        to = r.y - (r.first and HEAD_ROW or 0) - 4
    elseif r.y + r.h > cur + view then
        to = r.y + r.h - view + 4
    end
    to = math.max(0, math.min(range, to))
    if to ~= cur then ui.scroll:SetVerticalScroll(to) end
end

local function choose(i, follow)
    ui.sel = i
    for n = 1, ui.shown do
        local r = ui.rows[n]
        r.picked = n == i
        paintRow(r)
    end
    if follow and ui.rows[i] and i <= ui.shown then keepInView(ui.rows[i]) end
end

local function close()
    if ui then ui.pop:Hide() end
end

-- lays the results out: a heading for each page, then its matches; every line is as tall as its text
local function render()
    local K = Addon.UIKit
    local hits = ui.hits
    if #hits == 0 and not ui.blank then close() return end
    ui.pop:Show()
    local w = POP_W - 22
    local textW = w - TEXT_X - PAD_R
    ui.child:SetWidth(w)
    ui.none:SetShown(#hits == 0)
    local y, headN = 4, 0
    if #hits == 0 then
        ui.none:SetWidth(w - 40)
        ui.none:SetText(ui.blank)
        y = 22 + tall(ui.none, 13) + 22
    end
    local r, g, b = K.C("accent")
    local hex = ("|cff%02x%02x%02x"):format(math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
    -- pages in the order of their best match
    local order, byPage = {}, {}
    for _, e in ipairs(hits) do
        if not byPage[e.page] then
            byPage[e.page] = {}
            order[#order + 1] = e.page
        end
        table.insert(byPage[e.page], e)
    end
    local n = 0
    for _, page in ipairs(order) do
        headN = headN + 1
        local head = headRow(headN)
        if headN > 1 then y = y + 6 end
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", 0, -y)
        head:SetWidth(w)
        head.title:SetText(K.Caps(pageTitle(page)))
        copyIcon(head.icon, page)
        head:Show()
        y = y + HEAD_ROW + 2
        for i, e in ipairs(byPage[page]) do
            n = n + 1
            local row = resultRow(n)
            row.entry, row.index, row.first = e, n, i == 1
            row:Show()
            row.where:SetWidth(0)
            row.where:SetText(e.crumb or "")
            local crumbW = e.crumb and wide(row.where) or 0
            row.name:SetWidth(0)
            row.name:SetText(marked(e, ui.words, ui.wordN, hex))
            local beside = crumbW > 0 and wide(row.name) + crumbW + 16 <= textW
            row.name:ClearAllPoints()
            row.name:SetPoint("TOPLEFT", TEXT_X, -7)
            row.name:SetWidth(beside and (textW - crumbW - 16) or textW)
            local h = 7 + tall(row.name, 13)
            row.where:ClearAllPoints()
            row.where:SetShown(crumbW > 0)
            if beside then
                row.where:SetJustifyH("RIGHT")
                row.where:SetWidth(crumbW + 2)
                row.where:SetPoint("TOPRIGHT", -PAD_R, -9)
            elseif crumbW > 0 then
                row.where:SetJustifyH("LEFT")
                row.where:SetWidth(textW)
                row.where:SetPoint("TOPLEFT", TEXT_X, -(h + 3))
                h = h + 3 + tall(row.where, 11)
            end
            row.note:SetShown(e.desc ~= nil)
            if e.desc then
                row.note:ClearAllPoints()
                row.note:SetPoint("TOPLEFT", TEXT_X, -(h + 3))
                row.note:SetWidth(textW)
                row.note:SetText(e.desc)
                h = h + 3 + tall(row.note, 11)
            end
            h = h + 7
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetSize(w, h)
            row.y, row.h = y, h
            y = y + h
        end
    end
    for i = headN + 1, #ui.heads do ui.heads[i]:Hide() end
    for i = n + 1, #ui.rows do ui.rows[i]:Hide() end
    ui.shown = n
    y = y + 4
    ui.child:SetHeight(y)
    ui.childH = y
    local room = math.max(160, math.min(560, (ctx.frame:GetHeight() or 600) - 170))
    ui.viewH = math.min(y, room)
    ui.pop:SetHeight(ui.viewH + 6)
    ui.scroll:SetVerticalScroll(0)
    choose(n > 0 and 1 or nil)
end

local function run()
    if not ui then return end
    ui.pending = nil
    if not ui.box:HasFocus() then close() return end
    local text = ui.box:GetText() or ""
    local hits, words, n = S.Find(text)
    ui.words, ui.wordN, ui.blank = words, n, nil
    if n == 0 then
        -- nothing typed: the settings you last went to, if any
        hits = {}
        for _, key in ipairs(recent()) do
            if byKey[key] then hits[#hits + 1] = byKey[key] end
        end
    elseif #hits == 0 then
        ui.blank = "No settings match."
    end
    ui.hits = hits
    render()
end

local wave = 0
local function queue()
    wave = wave + 1
    local my = wave
    ui.pending = true
    C_Timer.After(0.08, function() if my == wave and ui.pending then run() end end)
end

pick = function(e)
    remember(e)
    wave = wave + 1
    ui.pending = nil
    ui.box:ClearFocus()
    ui.box:SetText("")
    ui.leave()
    if Addon.OptionsMenu and Addon.OptionsMenu.Close then Addon.OptionsMenu.Close() end
    openEntry(e)
end

local function build()
    local K = Addon.UIKit
    local side = ctx.sidebar
    local field = K.Input(side, nil)
    field:SetPoint("TOPLEFT", 12, ctx.top - 4)
    field:SetPoint("TOPRIGHT", -12, ctx.top - 4)
    field:SetHeight(28)
    field:SetFrameLevel(side:GetFrameLevel() + 6)
    ctx.list:SetPoint("TOPLEFT", 0, ctx.top - 40)
    local box = field.box
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 28, -2)
    box:SetPoint("BOTTOMRIGHT", -24, 2)
    box:SetMaxLetters(48)
    if box.SetAltArrowKeyMode then box:SetAltArrowKeyMode(false) end
    local icon = K.Glyph(field, "icon-search", 14, "dim")
    icon:SetPoint("LEFT", 8, 0)
    local hint = K.T(field, 12, "dim")
    hint:SetPoint("LEFT", 28, 0)
    hint:SetPoint("RIGHT", -8, 0)
    hint:SetText("Search settings")
    local clear = CreateFrame("Button", nil, field)
    clear:SetSize(20, 20)
    clear:SetPoint("RIGHT", -4, 0)
    clear:SetFrameLevel(field:GetFrameLevel() + 3)
    clear.x = K.Glyph(clear, "close-cross", 10, "dim")
    clear.x:SetPoint("CENTER")
    clear:SetScript("OnEnter", function(self) self.x:SetColorName("white") end)
    clear:SetScript("OnLeave", function(self) self.x:SetColorName("dim") end)
    clear:Hide()

    local pop = CreateFrame("Frame", nil, ctx.frame)
    pop:SetFrameLevel(ctx.frame:GetFrameLevel() + 120)
    pop:SetSize(POP_W, 100)
    pop:SetPoint("TOPLEFT", field, "BOTTOMLEFT", 0, -4)
    pop:EnableMouse(true)
    pop:Hide()
    K.Surface(pop, "frame", 0.985, "border", 1)
    local shade = pop:CreateTexture(nil, "BACKGROUND", nil, -8)
    shade:SetColorTexture(0, 0, 0, 0.45)
    shade:SetPoint("TOPLEFT", -1, 1)
    shade:SetPoint("BOTTOMRIGHT", 3, -4)
    local top = K.solid(pop:CreateTexture(nil, "ARTWORK"), "accent", 0.9)
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    K.PixelLine(top)
    local scroll = K.ScrollFrame(pop)
    scroll:SetPoint("TOPLEFT", 1, -3)
    scroll:SetPoint("BOTTOMRIGHT", -21, 3)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(POP_W - 22, 10)
    scroll:SetScrollChild(child)
    local none = K.T(child, 13, "dim", "CENTER")
    none:SetPoint("TOP", 0, -22)
    none:SetWordWrap(true)
    none:Hide()

    ui = { field = field, box = box, pop = pop, scroll = scroll, child = child, none = none,
        heads = {}, rows = {}, hits = {}, shown = 0, words = {}, wordN = 0 }

    -- a click anywhere else puts the box away
    local watch = CreateFrame("Frame")
    local function leave()
        watch:UnregisterAllEvents()
        close()
    end
    ui.leave = leave
    watch:SetScript("OnEvent", function()
        if (pop:IsVisible() and pop:IsMouseOver()) or field:IsMouseOver() then return end
        box:ClearFocus()
        leave()
    end)

    box:SetScript("OnTextChanged", function(self)
        local text = self:GetText() or ""
        hint:SetShown(text == "")
        clear:SetShown(text ~= "")
        if not self:HasFocus() then return end
        if text == "" then wave = wave + 1 run() else queue() end
    end)
    box:SetScript("OnEditFocusGained", function()
        field.bd:Set("accent", 1)
        icon:SetColorName("accent")
        pcall(watch.RegisterEvent, watch, "GLOBAL_MOUSE_DOWN")
        run()
        K.ReadyAll(function(done) if done and box:HasFocus() then dirty = true run() end end)
    end)
    box:SetScript("OnEditFocusLost", function()
        field.bd:Set("border", 1)
        icon:SetColorName("dim")
        wave = wave + 1
        ui.pending = nil
        -- pressing a result can take the focus before the click lands: the list stays up for it
        if pop:IsVisible() and pop:IsMouseOver() then return end
        leave()
    end)
    box:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then self:SetText("") return end
        self:ClearFocus()
        leave()
    end)
    box:SetScript("OnEnterPressed", function()
        if ui.pending then wave = wave + 1 run() end
        local r = ui.sel and ui.pop:IsShown() and ui.rows[ui.sel]
        if r and r.entry and ui.sel <= ui.shown then pick(r.entry) end
    end)
    pcall(box.SetScript, box, "OnArrowPressed", function(_, key)
        if not pop:IsShown() or ui.shown == 0 then return end
        local step = (key == "DOWN" and 1) or (key == "UP" and -1)
        if not step then return end
        local i = (ui.sel or 0) + step
        if i < 1 then i = ui.shown elseif i > ui.shown then i = 1 end
        choose(i, true)
    end)
    clear:SetScript("OnClick", function()
        box:SetText("")
        box:SetFocus()
    end)
    field:EnableMouse(true)
    field:SetScript("OnMouseDown", function() box:SetFocus() end)
    ctx.sidebar:HookScript("OnHide", function()
        box:ClearFocus()
        box:SetText("")
        leave()
    end)
    -- a new theme: the matched letters take the new accent
    K.paint(function() if ui and pop:IsShown() then render() end end)
end

-- called by the window once its sidebar and pages exist
function S.Attach(c)
    if ctx or type(c) ~= "table" or not (c.frame and c.sidebar and c.list and c.pages and c.tabs and c.select) then return end
    ctx = c
    ctx.top = tonumber(c.top) or -76
    dirty = true
    if Addon.UIKit then build() end
end
