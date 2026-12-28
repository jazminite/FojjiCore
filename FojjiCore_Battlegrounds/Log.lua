local Addon = FojjiCoreNS
local BG = Addon and Addon.BG
if not BG then return end
local K = Addon.UIKit

-- A short record of each finished battleground, and how often each one is won.
local Log = { rows = {} }
BG.Log = Log
local ROW, TEXT = 22, 11

function Log.Record(S)
    local db = BG.Store()
    if not db.history then return end
    local a, h = BG.Match.Scores(S)
    local mine = BG.MySide()
    local w = S.over and S.over.winner
    local me = S.me or {}
    local e = {
        t = time(), bg = S.key, name = S.def.name, side = mine,
        won = (w == "draw" and "draw") or (w == mine and "won") or "lost",
        dur = math.floor((S.overDuration or 0) + 0.5), a = a and math.floor(a) or nil, h = h and math.floor(h) or nil,
        honour = me.honour, kb = me.kb, hk = me.hk, deaths = me.deaths,
    }
    -- a reload on the final scoreboard ends the same match again: it's only counted once
    local last = db.log[1]
    if last and last.bg == e.bg and last.won == e.won and math.abs((last.t or 0) - e.t) < 300 then return last end
    table.insert(db.log, 1, e)
    for i = #db.log, math.max(10, db.historyKeep or 100) + 1, -1 do db.log[i] = nil end
    if Log.frame and Log.frame:IsShown() then Log.Refresh() end
    return e
end

-- Per battleground: played, won, and the share won (draws count as played).
function Log.Stats()
    local out, order = {}, {}
    for _, e in ipairs(BG.Store().log) do
        local s = out[e.bg]
        if not s then
            s = { bg = e.bg, name = e.name, played = 0, won = 0 }
            out[e.bg] = s
            order[#order + 1] = s
        end
        s.played = s.played + 1
        if e.won == "won" then s.won = s.won + 1 end
    end
    for _, s in ipairs(order) do s.rate = s.played > 0 and math.floor(s.won / s.played * 100 + 0.5) or 0 end
    table.sort(order, function(x, y) if x.played ~= y.played then return x.played > y.played end return x.name < y.name end)
    return order, out
end

local COLS = { { "when", "When", "LEFT" }, { "name", "Battleground", "LEFT" }, { "result", "Result", "LEFT" }, { "time", "Time", "RIGHT" },
    { "score", "Score", "RIGHT" }, { "honour", "Honour", "RIGHT" } }

local function build()
    local f = CreateFrame("Frame", "FojjiCoreBattlegroundLog", UIParent)
    Log.frame = f
    f:SetSize(500, 400)
    f:SetPoint("CENTER", 0, 40)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    Addon.UIKit.AboveSettings(f)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:Hide()
    K.Surface(f, "frame", 0.97, "border", 1)
    local toBar = Addon.MiniBar and Addon.MiniBar(f, "Battleground history")
    BG.Header(f, {
        close = function() f:Hide() end,
        fold = toBar and function(b) toBar(b or f.fold) end or nil,
        foldTip = "Minimise",
        dropped = function() end,
        headFolds = false,
    })
    if f.fold then f.fold:SetIcon("icon-minus") end
    f.title:SetText("Battleground history")
    f.stats = {}
    for i = 1, 4 do
        local c = CreateFrame("Frame", nil, f)
        c:SetHeight(40)
        K.Surface(c, "panel", 0.97, "borderDim", 1)
        c.name = Addon.BG.T(c, TEXT, "accent", "LEFT", true)
        c.name:SetPoint("TOPLEFT", 7, -6)
        c.line = Addon.BG.T(c, TEXT, "text", "LEFT", true)
        c.line:SetPoint("BOTTOMLEFT", 7, 6)
        f.stats[i] = c
    end
    f.none = Addon.BG.T(f, 12, "dim", "CENTER", true)
    f.none:SetPoint("CENTER", 0, -20)
    f.none:SetText("No battlegrounds finished yet.")
    f.heads = {}
    for i, col in ipairs(COLS) do
        f.heads[i] = Addon.BG.T(f, TEXT, "dim", col[3], true)
        f.heads[i]:SetText(col[2])
    end
    f.rule = K.Hairline(f)
    f.scroll = K.ScrollFrame(f)
    f.scroll:SetPoint("TOPLEFT", 12, -112)
    f.scroll:SetPoint("BOTTOMRIGHT", -24, 12)
    f.body = CreateFrame("Frame", nil, f.scroll)
    f.body:SetSize(460, 10)
    f.scroll:SetScrollChild(f.body)
    tinsert(UISpecialFrames, "FojjiCoreBattlegroundLog")
    if Addon.FreeWindow then Addon.FreeWindow(f, "FojjiCoreBattlegroundLog") end
end

local function row(i)
    local r = Log.rows[i]
    if r then return r end
    local f = Log.frame
    r = CreateFrame("Frame", nil, f.body)
    r:SetHeight(ROW)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
    r:SetPoint("TOPRIGHT", 0, -(i - 1) * ROW)
    if i % 2 == 0 then
        r.bg = K.solid(r:CreateTexture(nil, "BACKGROUND"), "panel", 0.5)
        r.bg:SetAllPoints()
    end
    r.cells = {}
    for c, col in ipairs(COLS) do r.cells[c] = Addon.BG.T(r, TEXT, "text", col[3], true) end
    Log.rows[i] = r
    return r
end

function Log.Refresh()
    local f = Log.frame
    local log = BG.Store().log
    -- columns as wide as what they hold; the window grows when they need more than it has
    local texts, width = {}, {}
    for c, col in ipairs(COLS) do width[c] = K.TextWidth(col[2], TEXT) end
    for i, e in ipairs(log) do
        local score = (e.a and e.h) and (e.a .. " : " .. e.h) or "-"
        local t = { date("%d %b %H:%M", e.t or 0), e.name or e.bg or "?", (e.won == "won" and "Won") or (e.won == "draw" and "Draw") or "Lost",
            BG.Clock(e.dur or 0), score, e.honour and tostring(e.honour) or "-" }
        texts[i] = t
        for c = 1, #COLS do if c ~= 2 then width[c] = math.max(width[c], K.TextWidth(t[c], TEXT)) end end
    end
    local fixed = 0
    for c = 1, #COLS do if c ~= 2 then fixed = fixed + width[c] + 12 end end
    local nameMin = K.TextWidth("Darkspear Islands", TEXT)
    f:SetWidth(math.max(500, fixed + nameMin + 12 + 14 + 24 + 8))
    local inner = f:GetWidth() - 24
    -- win rates along the top
    local stats = Log.Stats()
    local n = math.min(4, #stats)
    local gap = 6
    local cw = n > 0 and math.floor((inner - (n - 1) * gap) / n) or 0
    for i = 1, 4 do
        local c, s = f.stats[i], stats[i]
        c:SetShown(s ~= nil and i <= n)
        if s and i <= n then
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 12 + (i - 1) * (cw + gap), -40)
            c:SetWidth(cw)
            c.name:SetText(BG.Fit(s.name, TEXT, cw - 14))
            c.line:SetText(K.PickFit(cw - 14, TEXT, Addon.Tr("%d of %d won, %d%%"):format(s.won, s.played, s.rate),
                ("%d of %d, %d%%"):format(s.won, s.played, s.rate), ("%d/%d"):format(s.won, s.played)))
        end
    end
    f.none:SetShown(#log == 0)
    local body = inner - 14
    width[2] = math.max(nameMin, body - fixed - 12)
    local x, at = 4, {}
    for c = 1, #COLS do at[c] = x x = x + width[c] + 12 end
    for c, col in ipairs(COLS) do
        local h = f.heads[c]
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", 12 + at[c], -92)
        h:SetWidth(width[c])
        h:SetShown(#log > 0)
    end
    f.rule:ClearAllPoints()
    f.rule:SetPoint("TOPLEFT", 12, -108)
    f.rule:SetPoint("TOPRIGHT", -12, -108)
    f.body:SetWidth(body)
    f.body:SetHeight(math.max(10, #log * ROW))
    for i, e in ipairs(log) do
        local r = row(i)
        local t = texts[i]
        t[2] = BG.Fit(t[2], TEXT, width[2])
        for c = 1, #COLS do
            local cellT = r.cells[c]
            cellT:ClearAllPoints()
            cellT:SetPoint("LEFT", at[c], 0)
            cellT:SetWidth(width[c])
            cellT:SetText(t[c])
        end
        if e.won == "won" then r.cells[3]:SetTextColor(0.42, 0.86, 0.50)
        elseif e.won == "draw" then r.cells[3]:SetTextColor(K.C("dim"))
        else r.cells[3]:SetTextColor(0.95, 0.42, 0.40) end
        r:Show()
    end
    for i = #log + 1, #Log.rows do Log.rows[i]:Hide() end
end

function Log.Reset()
    if Log.frame then Log.frame:Hide() end
    Log.frame, Log.rows = nil, {}
end

function Log.Toggle(show)
    if not Log.frame then build() end
    local f = Log.frame
    if show == nil then show = not f:IsShown() end
    if show then
        Log.Refresh()
        f:Show()
        if f.Raise then f:Raise() end
    else
        f:Hide()
    end
    return f
end

function Log.Clear()
    wipe(BG.Store().log)
    if Log.frame and Log.frame:IsShown() then Log.Refresh() end
end
