local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit, C = FDJ.Kit, FDJ.Colors

-- Guild leaderboards for the newer games.
--
--   local board = Games.Scores.Make("WY", "wyrm", {
--       sub = "sky",                              -- optional: several boards for one game (letters and digits)
--       better = function(a, b) return a > b end, -- is a better than b? (default: higher is better)
--       format = function(value, extra) return text end,   -- how a score reads (default: 12,400)
--       daily = true,                             -- a fresh board every realm day
--       max = 1e9,                                -- anything above this from the guild is ignored
--       title = "YOUR BEST", note = "One line under the list.",
--   })
--   board:Submit(value [, extra]) -> true if it is your new best (it is then shared with the guild)
--   board:Best() -> value, extra                  your best (today's on a daily board), or nil
--   board:Rows() -> { { name, value, extra, me }, ... }   you and your guild, best first
--   board:Panel(parent) -> frame                  a ready leaderboard page; anchor or SetAllPoints it yourself
--   board:Refresh()                               repaint that page if it is on screen
--
-- value is a whole number (use tenths or seconds for times); extra is a short text without "~".
-- Scores are sent on the guild channel at most once an hour, plus once when you beat your best,
-- and only when "Share scores on guild leaderboards" is on.
-- Saved in FojjiCoreDB[storeKey].boards[sub or "main"] = { v, x, at, day, sent, guild = { [player] = { v, x, at, day, full } } }.
local Scores = {}
Games.Scores = Scores

local boards = {}
local ROW = 24
local function me() return FDJ.PlayerName() end
local function commas(n)
    n = math.floor(tonumber(n) or 0)
    local out = tostring(math.abs(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (n < 0 and "-" or "") .. (out:gsub("^,", ""))
end
Games.Commas = commas

local function data(B)
    FojjiCoreDB[B.storeKey] = FojjiCoreDB[B.storeKey] or {}
    local st = FojjiCoreDB[B.storeKey]
    st.boards = st.boards or {}
    local d = st.boards[B.sub]
    if not d then
        d = { guild = {} }
        st.boards[B.sub] = d
    end
    d.guild = d.guild or {}
    if B.daily then
        local day = Games.Today()
        if d.day ~= day then
            d.day, d.v, d.x, d.at = day, nil, nil, nil
            wipe(d.guild)
        end
    end
    return d
end
local function share(B, force)
    if not FojjiCoreDB or not Games.CanShare() or not (IsInGuild and IsInGuild()) then return end
    local d = data(B)
    if d.v == nil then return end
    local gap = time() - (d.sent or 0)
    if gap < (force and 20 or 3600) then return end
    d.sent = time()
    FDJ.Comm.Send(B.kind, ("B~%s~%d~%.0f~%s"):format(B.sub, B.daily and d.day or 0, d.v, d.x or ""), "GUILD")
end
-- any game window opening is a good moment to share again, at most hourly
table.insert(Games.onOpen, function()
    for _, list in pairs(boards) do
        for _, B in pairs(list) do share(B) end
    end
end)

local function boardRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(ROW)
    r.stripe = r:CreateTexture(nil, "BACKGROUND")
    r.stripe:SetAllPoints()
    r.n = Kit.Text(r, "small", C.dim, "RIGHT") r.n:SetPoint("LEFT", 6, 0) r.n:SetWidth(22)
    r.name = Kit.Text(r, "small", C.text, "LEFT") r.name:SetPoint("LEFT", 40, 0) r.name:SetPoint("RIGHT", -140, 0)
    r.s = Kit.Text(r, "small", C.text, "RIGHT") r.s:SetPoint("RIGHT", -12, 0) r.s:SetWidth(124)
    return r
end

function Scores.Make(kind, storeKey, opts)
    opts = opts or {}
    local B = { kind = kind, storeKey = storeKey, sub = tostring(opts.sub or "main"):gsub("[^%w]", ""), opts = opts, daily = opts.daily and true or false }
    if B.sub == "" then B.sub = "main" end
    boards[kind] = boards[kind] or {}
    boards[kind][B.sub] = B
    local better = opts.better or function(a, b) return a > b end
    B.better = better
    local function text(v, x)
        if opts.format then return opts.format(v, x) end
        return commas(v)
    end

    function B:Best()
        local d = data(self)
        return d.v, d.x
    end
    function B:Submit(value, extra)
        value = math.floor((tonumber(value) or 0) + 0.5)
        local d = data(self)
        if d.v ~= nil and not better(value, d.v) then return false end
        d.v, d.at = value, time()
        d.x = extra ~= nil and tostring(extra):gsub("[~|]", ""):sub(1, 24) or nil
        share(self, true)
        self:Refresh()
        return true
    end
    function B:Rows()
        local d = data(self)
        local list = {}
        if d.v ~= nil then list[1] = { name = Games.Name(me()) or "?", value = d.v, extra = d.x, me = true } end
        local inGuild = IsInGuild and IsInGuild()
        if inGuild then
            local roster, mine = Games.Roster(), Games.Key(me())
            for k, e in pairs(d.guild) do
                if k ~= mine and type(e) == "table" and e.v and (not self.daily or e.day == d.day) and Games.InRoster(roster, k) then
                    list[#list + 1] = { name = e.full or k, value = e.v, extra = e.x }
                end
            end
        end
        table.sort(list, function(a, b)
            if a.value ~= b.value then return better(a.value, b.value) end
            return a.name < b.name
        end)
        return list
    end
    function B:Refresh()
        local p = self.panel
        if not (p and p:IsVisible()) then return end
        local d = data(self)
        p.big:SetText(d.v ~= nil and text(d.v, d.x) or FDJ.Paint("dim", "–"))
        local list = self:Rows()
        for i, e in ipairs(list) do
            local r = p.rows[i]
            if not r then
                r = boardRow(p.list.content)
                r:SetPoint("LEFT") r:SetPoint("RIGHT", p.list, "RIGHT") r:SetPoint("TOP", 0, -(i - 1) * ROW)
                p.rows[i] = r
            end
            r.stripe:SetColorTexture(e.me and C.accent[1] or 1, e.me and C.accent[2] or 1, e.me and C.accent[3] or 1, e.me and 0.16 or (i % 2 == 0 and 0.035 or 0))
            r.n:SetText(tostring(i))
            r.name:SetText("|cff" .. Games.ClassHex(Games.Name(e.name), true) .. (Games.Name(e.name) or "?") .. "|r")
            r.s:SetText(text(e.value, e.extra))
            r:Show()
        end
        for i = #list + 1, #p.rows do p.rows[i]:Hide() end
        p.list:SetContentHeight(#list * ROW + 2)
        local inGuild = IsInGuild and IsInGuild()
        p.empty:SetText(not inGuild and "Join a guild to see its leaderboard."
            or (#list == 0 and "No scores yet. Be the first!")
            or (#list == 1 and list[1].me and "No one else in your guild has a score yet.") or "")
    end
    function B:Panel(parent)
        if self.panel then return self.panel end
        local p = CreateFrame("Frame", nil, parent)
        self.panel = p
        local card = CreateFrame("Frame", nil, p)
        card:SetPoint("TOPLEFT", 20, -12) card:SetPoint("TOPRIGHT", -20, -12)
        card:SetHeight(46)
        Games.Panel(card)
        local cap = Kit.Text(card, "small", C.muted, "LEFT")
        cap:SetPoint("LEFT", 16, 0)
        cap:SetText(opts.title or (self.daily and "YOUR BEST TODAY" or "YOUR BEST"))
        p.big = Kit.Text(card, "title", C.white, "RIGHT")
        p.big:SetPoint("RIGHT", -14, 0)
        local box = CreateFrame("Frame", nil, p)
        box:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -12)
        box:SetPoint("BOTTOMRIGHT", -20, opts.note and 34 or 16)
        Games.Panel(box)
        p.list = Kit.Scroller(box)
        p.list:SetPoint("TOPLEFT", 1, -1) p.list:SetPoint("BOTTOMRIGHT", -1, 1)
        p.rows = {}
        p.empty = Kit.Text(box, "small", C.dim, "CENTER")
        p.empty:SetPoint("CENTER")
        p.empty:SetWidth(320)
        if opts.note then
            p.note = Kit.Text(p, "tiny", C.dim, "LEFT")
            p.note:SetPoint("BOTTOMLEFT", 20, 12)
            p.note:SetPoint("RIGHT", -20, 0)
            p.note:SetText(opts.note)
        end
        p:SetScript("OnShow", function() B:Refresh() end)
        if p:IsVisible() then self:Refresh() end
        return p
    end
    return B
end

FDJ:On("FDJ_COMM", function(kind, payload, who, channel)
    local list = boards[kind]
    if not list or channel ~= "GUILD" or type(payload) ~= "string" then return end
    local sub, day, value, extra = payload:match("^B~(%w+)~(%d+)~(%-?%d+)~(.*)$")
    local B = sub and list[sub]
    if not B or not FojjiCoreDB then return end
    if Games.Key(who) == Games.Key(me()) then return end
    day, value = tonumber(day), tonumber(value)
    if not value or math.abs(value) > (B.opts.max or 1e9) then return end
    local d = data(B)
    if B.daily and (day ~= d.day or value < 0) then return end
    local k = Games.Slot(d.guild, who)
    if not k then return end
    local was = d.guild[k]
    if was and was.v and (not B.daily or was.day == day) and not B.better(value, was.v) then return end
    d.guild[k] = { v = value, x = extra ~= "" and extra:gsub("|", ""):sub(1, 24) or nil, at = time(), day = B.daily and day or nil,
        full = Games.Fuller(was and was.full, who) }
    B:Refresh()
end)
