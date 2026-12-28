local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local K = Addon.UIKit
local Ask, plain = BG.Ask, BG.Plain

-- A small window that is only there while you are queued for a battleground: your own queue, and
-- under it the guildmates who are queued too. "Guild queue" in the settings turns it off.
--
-- Sharing is one tiny guild message, "BGQ": "1;CLASS;KEY:seconds,KEY:seconds". It says what you
-- are queued for and for how long, so that others can count up from there by themselves; an empty
-- list says you are queued for nothing any more. It goes out when that changes (a couple of
-- seconds later, so that several changes at once make one message) and again every so often while
-- you wait. Nobody answers it and nobody asks for it. Nothing is sent in combat or inside a
-- battleground, and with the option off nothing is sent and nothing is listened to.
local Q = { rows = {}, mates = {}, mine = {}, pops = {}, marks = {}, said = "" }
BG.Queue = Q
local TOPIC, FORMAT = "BGQ", "1"
local WIDTH, ROW, BAR, TEXT, HEAD = 240, 20, 20, 12, BG.HEAD
local HOLD, KEEP, STALE = 2, 75, 180
-- how long a guildmate's popped queue, and then what they did with it, stays up
local SHOW = { pop = 150, ["in"] = 10, out = 5 }   -- a pop from an older version says no time: 150 s
local MARKS = { ["!"] = "pop", ["+"] = "in", ["-"] = "out" }
local KEPT = 60

function Q.On()
    local db = BG.Store()
    return db.guildQueue and true or false
end

-- sharing my own queue is its own choice: the window works without it
local function sharing() return Q.On() and BG.Store().queueShare and true or false end
local function shownMax() return math.max(3, math.min(40, tonumber(BG.Store().queueRows) or 20)) end
-- battlegrounds left out of the list (my own queues always show)
local function hiddenBG(key)
    local h = BG.Store().queueHide
    if type(h) ~= "table" then return false end
    return h[key] and true or false
end

local function messages() return FojjiCore and FojjiCore.Messages end
local function inside()
    local M = messages()
    return M and M.InBattleground and M.InBattleground() or false
end
-- in any dungeon, raid or battleground: nothing is sent to the guild from there (in combat is fine)
local function instanced()
    local i = Ask(IsInInstance)
    return i == true
end

-- The short name a battleground goes by in the message: its key here, or its letters.
local function keyFor(name)
    local low = BG.Lower(name)
    for _, key in ipairs(BG.Order) do
        for _, word in ipairs(BG.Defs[key].match) do
            if low ~= "" and low:find(word, 1, true) then return key end
        end
    end
    local letters = type(name) == "string" and name:gsub("[^%a]", ""):sub(1, 24) or ""
    return letters ~= "" and letters or "BG"
end
local function nameFor(key) return BG.Defs[key] and BG.Defs[key].name or key end

---------------------------------------------------------------- my own queues
local function readMine(now)
    local list = {}
    Q.pops = {}
    if inside() then return list end
    local max = Ask(GetMaxBattlefieldID) or 3
    for i = 1, math.min(8, type(max) == "number" and max or 3) do
        local status, name = Ask(GetBattlefieldStatus, i)
        if status == "queued" then
            name = type(name) == "string" and plain(name) and name or "Battleground"
            local waited = Ask(GetBattlefieldTimeWaited, i)
            local est = Ask(GetBattlefieldEstimatedWaitTime, i)
            list[#list + 1] = { key = keyFor(name), name = name, began = now - (type(waited) == "number" and waited / 1000 or 0),
                estimate = type(est) == "number" and est > 0 and est / 1000 or nil }
        elseif status == "confirm" then
            -- the queue popped: worth telling the guild about straight away
            name = type(name) == "string" and plain(name) and name or "Battleground"
            local key = keyFor(name)
            Q.pops[#Q.pops + 1] = key
            -- how long the game holds the place: sent along, so the others know when it runs out
            local left = Ask(GetBattlefieldPortExpiration, i)
            Q.popLeft = Q.popLeft or {}
            Q.popLeft[key] = type(left) == "number" and left > 0 and (now + left) or nil
        end
    end
    return list
end

local function signature(list)
    local keys = {}
    for i, q in ipairs(list) do keys[i] = q.key end
    table.sort(keys)
    return table.concat(keys, ",")
end

local function popSig(pops)
    local keys = {}
    for i, k in ipairs(pops or {}) do keys[i] = "!" .. k end
    table.sort(keys)
    return table.concat(keys, ",")
end

-- "KEY:seconds" for each queue, "!KEY:0" for a queue that has popped, then "+KEY:0" for one I went
-- into or "-KEY:0" for one I let go
local function payload(list, now, pops)
    local _, class = Ask(UnitClass, "player")
    local parts = {}
    for i = 1, math.min(3, #list) do
        parts[i] = list[i].key .. ":" .. math.max(0, math.floor(now - list[i].began + 0.5))
    end
    for i = 1, math.min(2, #(pops or {})) do
        local ends = Q.popLeft and Q.popLeft[pops[i]]
        parts[#parts + 1] = "!" .. pops[i] .. ":" .. (ends and math.max(0, math.floor(ends - now + 0.5)) or 0)
    end
    if pops then
        for key, m in pairs(Q.marks) do
            if now - m.at < 15 and #parts < 6 then parts[#parts + 1] = m.s .. key .. ":0" end
        end
    end
    return FORMAT .. ";" .. (type(class) == "string" and plain(class) and class:match("^%u+$") or "") .. ";" .. table.concat(parts, ",")
end

---------------------------------------------------------------- guildmates
local function count()
    local n = 0
    for _ in pairs(Q.mates) do n = n + 1 end
    return n
end

local function prune(now)
    for name, m in pairs(Q.mates) do
        for key, p in pairs(m.pops or {}) do
            if now >= (p.ends or (p.at + (SHOW[p.s] or 10))) then m.pops[key] = nil Q.changed = true end
        end
        if now - m.at > STALE or (#m.list == 0 and not next(m.pops or {})) then Q.mates[name] = nil Q.changed = true end
    end
end

local function heard(message, short, channel, _, fromMe)
    if fromMe or channel ~= "GUILD" or not Q.On() then return end
    if type(message) ~= "string" or type(short) ~= "string" or #message > 120 or short == "" then return end
    local class, rest = message:match("^" .. FORMAT .. ";(%u*);(.*)$")
    if not class then return end
    local now = GetTime()
    local list, pops = {}, {}
    local old = Q.mates[short]
    for mark, key, waited in rest:gmatch("([!+-]?)(%w+):(%d+)") do
        waited = tonumber(waited)
        if mark ~= "" then
            local was = old and old.pops and old.pops[key]
            local state = MARKS[mark]
            if #key <= 24 and state then
                -- a popped queue keeps its clock; went in or let go starts a new one
                pops[key] = (was and was.s == state) and was or { s = state, at = now }
                -- a pop lasts as long as the game holds it (a moment more for the message to arrive)
                if state == "pop" and waited and waited > 0 and waited < 600 then pops[key].ends = now + waited + 3 end
            end
        elseif #list < 3 and #key <= 24 and waited and waited < 86400 then
            list[#list + 1] = { key = key, began = now - waited }
        end
    end
    -- what happened to a pop stays up for its few seconds even when the next message leaves it out
    if old and old.pops then
        for key, p in pairs(old.pops) do
            if not pops[key] and p.s ~= "pop" and now - p.at < (SHOW[p.s] or 10) then pops[key] = p end
        end
    end
    if #list == 0 and not next(pops) then
        if Q.mates[short] then Q.mates[short] = nil Q.changed = true end
        return
    end
    if not Q.mates[short] then
        if count() >= KEPT then prune(now) end
        if count() >= KEPT then return end
    end
    local db = BG.Store()
    if db.queueSound and PlaySound then
        local before, mine = {}, {}
        for _, q in ipairs(Q.mates[short] and Q.mates[short].list or {}) do before[q.key] = true end
        for _, q in ipairs(Q.mine) do mine[q.key] = true end
        for _, q in ipairs(list) do
            if mine[q.key] and not before[q.key] then
                pcall(PlaySound, type(SOUNDKIT) == "table" and SOUNDKIT.IG_PLAYER_INVITE or 880, "Master")
                Q.chimed = (Q.chimed or 0) + 1
                break
            end
        end
    end
    Q.mates[short] = { name = short, class = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] and class or nil, list = list, pops = pops, at = now }
    Q.changed = true
    -- I'm queued too: show them now, not at the next queue change
    if #Q.mine > 0 and BG.Wake then BG.Wake() end
end

-- "Name has gone offline.": the game's own line, in whatever language it is in
local offline
local function wentOffline(text)
    if type(text) ~= "string" or not plain(text) then return end
    if offline == nil then
        local line = type(ERR_FRIEND_OFFLINE_S) == "string" and ERR_FRIEND_OFFLINE_S:find("%s", 1, true) and ERR_FRIEND_OFFLINE_S or "%s has gone offline."
        offline = "^" .. line:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"
    end
    local name = text:match(offline)
    name = name and name:match("|h%[?([^%]|]+)%]?|h") or name
    name = name and name:match("^([^%-]+)")
    if name and Q.mates[name] then Q.mates[name] = nil Q.changed = true end
end

local ears = CreateFrame("Frame")
ears:SetScript("OnEvent", function(_, _, text) wentOffline(text) end)
local function listen(on)
    if on == (Q.listening or false) then return end
    Q.listening = on or nil
    local M = messages()
    if on then
        if M then M.Listen(Q, TOPIC, heard, { guild = true }) end
        pcall(ears.RegisterEvent, ears, "CHAT_MSG_SYSTEM")
    else
        if M then M.Unlisten(Q, TOPIC) end
        pcall(ears.UnregisterEvent, ears, "CHAT_MSG_SYSTEM")
        if next(Q.mates) then wipe(Q.mates) Q.changed = true end
    end
end

---------------------------------------------------------------- telling the guild
-- What the guild should know now: my queues with the option on, nothing with it off.
local function want()
    if not sharing() then return "" end
    local a, b = signature(Q.mine), popSig(Q.pops)
    return (b ~= "" and (a .. "|" .. b)) or a
end

-- Looks at my queues and decides whether there is something to say.
function Q.Read(now)
    now = now or GetTime()
    local on = Q.On()
    listen(on)
    local before, popsBefore = signature(Q.mine), popSig(Q.pops)
    local wasPopped = {}
    for _, k in ipairs(Q.pops or {}) do wasPopped[k] = true end
    Q.mine = readMine(now)
    -- a pop that is gone with no word of going in: let go, or run out
    if not inside() then
        local still = {}
        for _, k in ipairs(Q.pops) do still[k] = true end
        for k in pairs(wasPopped) do
            if not still[k] and not (Q.marks[k] and now - Q.marks[k].at < 15) then
                Q.marks[k] = { s = "-", at = now }
                if sharing() then Q.sendAt = now end
            end
        end
    end
    for k, m in pairs(Q.marks) do if now - m.at >= 15 then Q.marks[k] = nil end end
    if signature(Q.mine) ~= before then Q.changed = true end
    local popNow = popSig(Q.pops)
    if popNow ~= popsBefore and popNow ~= "" and sharing() and not inside() then
        -- a pop goes out at once: there are only seconds before they are inside
        Q.sendAt = now
    end
    if on then prune(now) end
    local w = want()
    if inside() then
        -- nothing can be said in here: whoever heard of my queue forgets it by itself
        Q.sendAt, Q.said = nil, ""
    elseif w ~= Q.said then
        Q.sendAt = Q.sendAt or (now + HOLD)
    elseif w ~= "" and Q.saidAt and now - Q.saidAt >= KEEP then
        Q.sendAt = Q.sendAt or now
    elseif Q.sendAt and w == Q.said and not (Q.saidAt and now - Q.saidAt >= KEEP) then
        -- changed and changed back before anything was said
        Q.sendAt = nil
    end
    if Q.Busy() and BG.Wake then BG.Wake() end
end

local flush
-- Going in or letting a popped queue go: said at once, while there is still time to say it.
function Q.Answered(index, accept)
    if not (Q.On() and sharing()) then return end
    local status, name = Ask(GetBattlefieldStatus, index)
    if status ~= "confirm" and status ~= "active" and status ~= "none" then return end
    name = type(name) == "string" and plain(name) and name or nil
    if not name then return end
    local key = keyFor(name)
    local now = GetTime()
    Q.marks[key] = { s = accept and "+" or "-", at = now }
    for i, k in ipairs(Q.pops) do if k == key then table.remove(Q.pops, i) break end end
    Q.sendAt = now
    flush(now)
end
if hooksecurefunc and AcceptBattlefieldPort then
    hooksecurefunc("AcceptBattlefieldPort", function(index, accept) pcall(Q.Answered, index, accept) end)
end

flush = function(now)
    if not Q.sendAt or now < Q.sendAt then return end
    local w = want()
    if inside() then Q.sendAt, Q.said = nil, "" return end
    -- in a dungeon or raid: hold it, and say it once out
    if instanced() then Q.sendAt = now + HOLD return end
    local M = messages()
    if not (M and Ask(IsInGuild)) then
        Q.sendAt, Q.said, Q.saidAt = nil, w, now
        return
    end
    if M.Send(TOPIC, payload(sharing() and Q.mine or {}, now, sharing() and Q.pops or nil), "GUILD") then
        Q.sendAt, Q.said, Q.saidAt = nil, w, now
        Q.sent = (Q.sent or 0) + 1
    else
        Q.sendAt = now + HOLD
    end
end

---------------------------------------------------------------- the cog
local function changed()
    Q.changed = true
    Q.Read(GetTime())
    if BG.Wake then BG.Wake() end
end
function Q.MenuItems()
    local db = BG.Store()
    local function toggle(text, key)
        return { text = text, toggle = true, on = db[key] and true or false, fn = function()
            db[key] = not db[key]
            changed()
        end }
    end
    local items = {
        { head = "Guild queue" },
        toggle("Share my queue", "queueShare"),
        toggle("Only battlegrounds I'm queued for", "queueSame"),
        toggle("Show when nobody else is queued", "queueAlone"),
        toggle("Show the estimate", "queueEstimate"),
        toggle("Sound when someone joins my queue", "queueSound"),
        { head = "Show at most" },
    }
    for _, n in ipairs({ 10, 20, 30 }) do
        items[#items + 1] = { text = n .. " guildmates", on = shownMax() == n, fn = function()
            BG.Store().queueRows = n
            changed()
        end }
    end
    items[#items + 1] = { head = "Battlegrounds" }
    for _, key in ipairs(BG.Order) do
        items[#items + 1] = { text = BG.Defs[key].name, toggle = true, on = not hiddenBG(key), fn = function()
            local d = BG.Store()
            if type(d.queueHide) ~= "table" then d.queueHide = {} end
            d.queueHide[key] = not d.queueHide[key] or nil
            changed()
        end }
    end
    items[#items + 1] = { head = "More" }
    items[#items + 1] = { text = "All settings", action = true, fn = function()
        if FojjiCore and FojjiCore.ToggleOptions then FojjiCore:ToggleOptions("battlegrounds") end
    end }
    items[#items + 1] = { text = "Hide the guild queue", action = true, fn = function()
        BG.Store().guildQueue = false
        changed()
        Addon.Print("The guild queue is hidden. Turn it back on in /fc, Battlegrounds.")
    end }
    return items
end
function Q.Menu(owner) BG.Menu(owner, Q.MenuItems(), 250) end

---------------------------------------------------------------- the window
local function build()
    local f = CreateFrame("Frame", "FojjiCoreBattlegroundQueue", UIParent)
    Q.frame = f
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:Hide()
    K.Surface(f, "frame", 0.95, "border", 1)
    BG.Header(f, {
        which = "queue",
        fold = function()
            local db = BG.Store()
            db.queueMini = not db.queueMini or nil
            Q.changed = true
            if BG.Wake then BG.Wake() end
        end,
        foldTip = function() return BG.Store().queueMini and "Expand" or "Minimise" end,
        cog = function(self) Q.Menu(self) end,
    })
    f.title:SetText("Guild queue")
    f.count = BG.T(f.head, TEXT, "dim", "LEFT", true)
    f.count:SetPoint("LEFT", f.title, "RIGHT", 7, 0)
    f.note = BG.T(f, TEXT - 1, "dim", "LEFT", true)
end

-- One line of the list: a battleground's bar (click to fold) or a guildmate under it.
local function row(i)
    local r = Q.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, Q.frame)
    r:SetHeight(ROW)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetTexture(K.WHITE)
    r.bg:SetPoint("TOPLEFT", 3, -1)
    r.bg:SetPoint("BOTTOMRIGHT", -3, 0)
    r.hl = r:CreateTexture(nil, "BORDER")
    r.hl:SetTexture(K.WHITE)
    r.hl:SetAllPoints(r.bg)
    r.hl:SetVertexColor(1, 1, 1, 0)
    -- a battleground I am queued for: a stripe in the theme colour
    r.stripe = K.solid(r:CreateTexture(nil, "ARTWORK"), "accent", 1)
    r.stripe:SetPoint("TOPLEFT", 3, -1)
    r.stripe:SetPoint("BOTTOMLEFT", 3, 0)
    r.stripe:SetWidth(2)
    r.arrow = K.Glyph(r, "icon-chevron-down", 10, "dim")
    r.arrow:SetPoint("LEFT", 10, 0)
    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetSize(14, 14)
    r.mark:SetPoint("LEFT", 22, 0)
    r.mark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = BG.T(r, TEXT, "white", "LEFT", true)
    r.time = BG.T(r, TEXT, "white", "RIGHT", true)
    r.time:SetPoint("RIGHT", -10, 0)
    r.sub = BG.T(r, TEXT - 1, "dim", "LEFT", true)
    r:SetScript("OnEnter", function(self) if self.key then self.hl:SetVertexColor(1, 1, 1, 0.05) end end)
    r:SetScript("OnLeave", function(self) self.hl:SetVertexColor(1, 1, 1, 0) end)
    r:SetScript("OnClick", function(self)
        if not self.key then return end
        local db = BG.Store()
        if type(db.queueFold) ~= "table" then db.queueFold = {} end
        db.queueFold[self.key] = not db.queueFold[self.key] or nil
        Q.changed = true
        if BG.Wake then BG.Wake() end
        Q.Tick(GetTime())
    end)
    Q.rows[i] = r
    return r
end

function Q.Reset()
    if Q.frame then Q.frame:Hide() end
    Q.frame, Q.rows, Q.changed = nil, {}, true
end
-- keeps the clock running: something to send, something to show, or my own queue to keep alive
function Q.Busy() return Q.sendAt ~= nil or (sharing() and #Q.mine > 0) or Q.Wanted() end

local function zeros(text) return (text:gsub("%d", "0")) end

-- Everyone queued, by battleground: mine first, then the busiest. Each group: key, name, mine (my
-- queue there, if any) and people (guildmates, with when they joined or that it popped).
function Q.Groups(now)
    now = now or GetTime()
    local db = BG.Store()
    local mine = Q.sample and Q.sample.mine or Q.mine
    local mates = Q.sample and Q.sample.mates or Q.mates
    local groups, by = {}, {}
    local function group(key)
        local g = by[key]
        if not g then
            g = { key = key, name = nameFor(key), people = {} }
            by[key] = g
            groups[#groups + 1] = g
        end
        return g
    end
    for _, q in ipairs(mine) do
        local g = group(q.key)
        g.mine, g.name = q, q.name or g.name
    end
    -- my queue popped: it stays up, saying so, until I go in or it runs out
    if not Q.sample then
        for _, key in ipairs(Q.pops or {}) do
            local g = group(key)
            g.mine = g.mine or { key = key, popped = true, ends = Q.popLeft and Q.popLeft[key] }
        end
    end
    local people = {}
    for _, m in pairs(mates) do
        for key, p in pairs(m.pops or {}) do
            if now < (p.ends or (p.at + (SHOW[p.s] or 10))) and (by[key] or not (db.queueSame or hiddenBG(key))) then
                local g = group(key)
                g.people[#g.people + 1] = { m = m, popped = p.at, state = p.s }
                people[m.name] = true
            end
        end
        for _, q in ipairs(m.list) do
            if (by[q.key] and by[q.key].mine) or not (db.queueSame or hiddenBG(q.key)) then
                local g = group(q.key)
                g.people[#g.people + 1] = { m = m, began = q.began }
                people[m.name] = true
            end
        end
    end
    for _, g in ipairs(groups) do
        table.sort(g.people, function(a, b)
            if (a.popped ~= nil) ~= (b.popped ~= nil) then return a.popped ~= nil end
            if a.began and b.began and a.began ~= b.began then return a.began < b.began end
            return a.m.name < b.m.name
        end)
    end
    table.sort(groups, function(a, b)
        if (a.mine ~= nil) ~= (b.mine ~= nil) then return a.mine ~= nil end
        if #a.people ~= #b.people then return #a.people > #b.people end
        return a.name < b.name
    end)
    local n = 0
    for _ in pairs(people) do n = n + 1 end
    return groups, n
end

-- Whether there is anything to keep the clock running for.
function Q.Wanted()
    if not Q.On() then return false end
    if Q.sample then return true end
    if not ((#Q.mine > 0 or #(Q.pops or {}) > 0) and not inside() and not (BG.state and not BG.state.preview)) then return false end
    -- "Show when nobody else is queued" off: only once someone is
    if not BG.Store().queueAlone then
        -- counted at most once a second (or when something changed)
        local sec = math.floor(GetTime())
        if Q.othersSec ~= sec or Q.changed then Q.othersSec, Q.others = sec, select(2, Q.Groups()) end
        if Q.others == 0 then return false end
    end
    return true
end

local POP_C = { 0.42, 0.86, 0.52 }
local function paint(now)
    local f = Q.frame
    local db = BG.Store()
    local folds = type(db.queueFold) == "table" and db.queueFold or {}
    local groups, people = Q.Groups(now)
    local SHOWN = shownMax()
    -- the heading counts guildmates, not me
    f.count:SetText(people > 0 and tostring(people) or "")
    f.fold:SetIcon(db.queueMini and "icon-chevron-right" or "icon-chevron-down")
    local inner = WIDTH - 2
    local n, listed, hidden = 0, 0, 0
    local y = HEAD + 2
    local function place(r, h)
        r:ClearAllPoints()
        r:SetHeight(h)
        r:SetPoint("TOPLEFT", 1, -y)
        r:SetPoint("TOPRIGHT", -1, -y)
        y = y + h
        r:Show()
    end
    if not db.queueMini then
        for _, g in ipairs(groups) do
            -- the battleground's bar
            n = n + 1
            local r = row(n)
            place(r, BAR)
            r.key = g.key
            local open = not folds[g.key]
            r.arrow:Show()
            r.arrow:SetTexture(K.TEX .. (open and "icon-chevron-down" or "icon-chevron-right"))
            r.stripe:SetShown(g.mine ~= nil)
            if g.mine then
                r.bg:SetVertexColor(0.21, 0.13, 0.08, 0.95)
            else
                r.bg:SetVertexColor(0.11, 0.16, 0.20, 0.95)
            end
            local text = ""
            if g.mine and g.mine.popped then
                local left = g.mine.ends and math.max(0, math.floor(g.mine.ends - now))
                text = "|cff6bdb85Queue popped|r" .. (left and left > 0 and ("  " .. BG.Clock(left)) or "")
            elseif g.mine then
                local waited = BG.Clock(now - g.mine.began)
                text = (g.mine.estimate and db.queueEstimate) and K.PickFit(inner * 0.45, TEXT, waited .. " / " .. BG.Clock(g.mine.estimate), waited) or waited
            end
            r.time:SetText(text ~= "" and ((text:gsub(" / ", "|cff8c8c8c / ", 1)) .. "|r") or "")
            r.time:SetTextColor(1, 1, 1, 1)
            local many = #g.people > 0 and tostring(#g.people) or ""
            local timeW = text ~= "" and K.TextWidth(zeros(text), TEXT) + 8 or 0
            local manyW = many ~= "" and K.TextWidth(many, TEXT - 1) + 6 or 0
            local icon = BG.MarkIcon and BG.MarkIcon(g.key)
            r.mark:SetTexture(icon)
            r.mark:SetShown(icon ~= nil)
            local left = icon and 42 or 24
            r.name:ClearAllPoints()
            r.name:SetPoint("LEFT", left, 0)
            r.name:SetText(BG.Fit(g.name, TEXT, inner - left - 10 - timeW - manyW))
            r.name:SetTextColor(1, 1, 1, 1)
            r.sub:ClearAllPoints()
            r.sub:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
            r.sub:SetText(many)
            r.sub:Show()
            -- the guildmates in it
            if open then
                for _, p in ipairs(g.people) do
                    if listed >= SHOWN then hidden = hidden + 1 else
                        listed = listed + 1
                        n = n + 1
                        local m = row(n)
                        place(m, ROW)
                        m.key = nil
                        m.arrow:Hide() m.stripe:Hide() m.sub:Hide() m.mark:Hide()
                        m.bg:SetVertexColor(K.C("field"))
                        m.bg:SetAlpha(0.9)
                        local t
                        if p.state == "in" then
                            t = "Joined"
                            m.time:SetTextColor(K.C("accent"))
                        elseif p.state == "out" then
                            t = "Left"
                            m.time:SetTextColor(0.85, 0.45, 0.42, 1)
                        elseif p.popped then
                            t = K.PickFit(inner * 0.5, TEXT, "Queue popped", "Popped")
                            m.time:SetTextColor(POP_C[1], POP_C[2], POP_C[3], 1)
                        else
                            t = BG.Clock(now - p.began)
                            m.time:SetTextColor(K.C("text"))
                        end
                        m.time:SetText(t)
                        m.name:ClearAllPoints()
                        m.name:SetPoint("LEFT", 24, 0)
                        m.name:SetText(BG.Fit(p.m.name, TEXT, inner - 24 - 10 - K.TextWidth(p.popped and t or zeros(t), TEXT) - 8))
                        m.name:SetTextColor(BG.ClassColor(p.m.class))
                    end
                end
            end
        end
    end
    for i = n + 1, #Q.rows do Q.rows[i]:Hide() end
    local note = ""
    if not db.queueMini then
        if people == 0 then
            note = K.PickFit(inner - 22, TEXT - 1, "No guildmates in a queue", "Nobody else queued", "Nobody else")
        elseif hidden > 0 then
            note = K.PickFit(inner - 22, TEXT - 1, Addon.Tr("and %d more"):format(hidden), ("+%d"):format(hidden))
        end
    end
    f.note:SetText(note)
    f.note:SetShown(note ~= "")
    local h = HEAD + 1
    if not db.queueMini then
        h = y
        if note ~= "" then
            f.note:ClearAllPoints()
            f.note:SetPoint("LEFT", f, "TOPLEFT", 12, -(h + ROW / 2))
            h = h + ROW
        end
        h = h + 3
    end
    if f.h ~= h or f.w ~= WIDTH then
        f.h, f.w = h, WIDTH
        f:SetSize(WIDTH, h)
    end
end

function Q.Tick(now)
    flush(now)
    if not Q.Wanted() then
        if Q.frame and Q.frame:IsShown() then Q.frame:Hide() end
        return
    end
    if not Q.frame then build() Q.changed = true end
    local f = Q.frame
    local sec = math.floor(now)
    if Q.changed or Q.sec ~= sec or Q.font ~= K.FONT then
        Q.changed, Q.sec, Q.font = nil, sec, K.FONT
        paint(now)
    end
    if not f:IsShown() then
        f:Show()
        if BG.Place then BG.Place("queue") end
    end
end

-- Sample rows, for the preview. What is really sent is not touched by it.
function Q.Sample(on)
    Q.sample = nil
    Q.changed = true
    if not (on and Q.On()) then return end
    local now = GetTime()
    Q.sample = {
        mine = { { key = "AB", name = "Arathi Basin", began = now - 95, estimate = 240 } },
        mates = {
            Aldric = { name = "Aldric", class = "PALADIN", list = { { key = "AB", began = now - 142 } }, at = now },
            Maribel = { name = "Maribel", class = "PRIEST", list = { { key = "WSG", began = now - 61 } }, at = now },
            Nightwhisper = { name = "Nightwhisper", class = "DRUID", list = { { key = "AV", began = now - 318 }, { key = "AB", began = now - 20 } }, at = now },
            Torvak = { name = "Torvak", class = "WARRIOR", list = {}, pops = { WSG = { s = "pop", at = now + 1e6 } }, at = now },
        },
    }
end
