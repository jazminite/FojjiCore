local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit = FDJ.Kit

-- Two-player games over whispers: one player challenges, the other accepts, and from then on
-- both sides swap numbered moves. Whispers only ever arrive from guild and group members.
--
--   local D = Games.Duel.Make("C4", "Four Totems", {
--       store = "totems",                    -- FojjiCoreDB[store].live / .recent are kept here
--       options = function() return "7x6" end,          -- default options text for a challenge (no "~")
--       describe = function(opts) return "7 by 6" end,  -- optional: shown in the invite
--       onStart = function(s, resumed) end,  -- a game began (or the player reopened a resumed one)
--       onMove = function(s, n, data) end,   -- the OTHER player's move number n arrived
--       onEnd = function(s, why, mine) end,  -- why = "resign" | "leave"; mine = true if you did it
--       onMessage = function(s, sub, rest) end,         -- your own extra messages (see D:Send)
--       onInvite = function(D, state, name) end,        -- "sent" "declined" "expired" "cancelled"
--       snapshot = function(s) return str end,          -- the whole position as text, for resuming
--       restore = function(s, str) end,      -- rebuild from that text (and repaint if open)
--   })
--   D:Challenge(name [, opts]) -> true if sent     D:Cancel()
--   D:Move(data) -> n          your move; data is text. Not echoed back to onMove.
--   D:Finish(result)           the game ended by its own rules (both sides work that out themselves)
--   D:Resign()   D:Leave()     D:Rematch() -> true if offered
--   D:Send(sub, ...)           an extra message; sub is one capital letter not in C A D X S M R E W Q Y
--   D:Session() -> s or nil    D:Active() -> true while a game is being played
--   D:MyTurn()                 for games where players simply take turns
--   D:Recent() -> names        people you played lately (for Games.NameBox)
--
-- The session s: s.id, s.foe (their name), s.first (true if you move first), s.host (true if you
-- sent the challenge), s.opts, s.n (moves made so far by both), s.over, s.result, s.resumed,
-- s.gone (they left after the end, so no rematch), s.data (yours to fill).
--
-- On the wire (kind is the first argument of Make): "C~id~opts" challenge, "A~id" accept,
-- "D~id" decline, "X~id" cancel, "S~id~first~opts" start, "M~id~n~data" move, "R~id" resign,
-- "E~id" leave, "W~oldid~id~opts" rematch offer, "Q~id~n" resume request, "Y~id~n~snapshot" reply.
local Duel = {}
Games.Duel = Duel

local CHALLENGE_TIME = 60
local RESUME_TIME = 30 * 60
local RESERVED = "CADXSMREWQY"
local duels = {}
local key, same = Games.Key, Games.Same

local function me() return FDJ.PlayerName() end
local function short(n) return n and Games.Name(n) or "?" end
local function paint(n) return "|cff" .. Games.ClassHex(short(n), true) .. short(n) .. "|r" end
local function gold(text) return "|cffffd100" .. tostring(text) .. "|r" end
local function clean(text) return (tostring(text or ""):gsub("[~|]", ""):sub(1, 60)) end
local function newId() return tostring(math.random(100000, 999999)) end
local function call(D, name, ...)
    local fn = D.cb[name]
    if not fn then return end
    local ok, got = pcall(fn, ...)
    if ok then return got end
    if Addon.Report then Addon.Report(got) end
end
local function whenCalm(fn)
    if Games.Fighting() then Games.AfterCombat(fn) else fn() end
end
local function wire(D, target, sub, ...)
    if not target then return end
    local parts = { sub }
    for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
    FDJ.Comm.Send(D.kind, table.concat(parts, "~"), "WHISPER", target)
end
-- only whisper someone we can see is around: a whisper to an offline player prints an error in chat
local function reachable(name)
    if not name then return false end
    if Games.Near(name) or Games.Near(short(name)) then return true end
    if IsInGuild and IsInGuild() and GetGuildRosterInfo then
        for i = 1, (tonumber(GetNumGuildMembers and GetNumGuildMembers()) or 0) do
            local n, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
            if type(n) == "string" and online and same(n, name) then return true end
        end
    end
    return false
end

local function store(D)
    if not (D.cb.store and FojjiCoreDB) then return D.mem end
    FojjiCoreDB[D.cb.store] = FojjiCoreDB[D.cb.store] or {}
    return FojjiCoreDB[D.cb.store]
end
local function save(D)
    local s, st = D.session, store(D)
    if not s or s.over then st.live = nil return end
    local snap = ""
    if D.cb.snapshot then
        local ok, text = pcall(D.cb.snapshot, s)
        if ok and text ~= nil then snap = tostring(text) end
    end
    st.live = { id = s.id, foe = s.foe, n = s.n, snap = snap, t = time(), first = s.first, host = s.host, opts = s.opts }
end
local function remember(D, name)
    local st = store(D)
    st.recent = st.recent or {}
    for i = #st.recent, 1, -1 do if same(st.recent[i], name) then table.remove(st.recent, i) end end
    table.insert(st.recent, 1, name)
    while #st.recent > 8 do table.remove(st.recent) end
end
local function finish(D, s, result)
    s.over, s.result = true, result
    if D.session == s then store(D).live = nil end
end
local function begin(D, id, foe, first, opts, host)
    if D.invite then D:Cancel() end
    for k in pairs(D.accepted) do D.accepted[k] = nil end
    local old = D.session
    if old and not old.over then
        wire(D, old.foe, "E", old.id)
        finish(D, old, "leave")
        call(D, "onEnd", old, "leave", true)
    end
    local s = { id = id, foe = foe, me = me(), first = first and true or false, host = host and true or false,
        opts = opts or "", n = 0, over = false, data = {} }
    if host then s.startedAt = GetTime() end
    D.session = s
    remember(D, foe)
    save(D)
    call(D, "onStart", s, false)
    return s
end

function FDJ.IsDuelKind(kind) return duels[kind] ~= nil end

local function showAsk(D, k, entry, manual)
    if D.asking[k] ~= entry then return end
    local left = CHALLENGE_TIME - (GetTime() - entry.t)
    if left <= 0 then return end
    if entry.toast and (not manual or entry.toast:IsShown()) then return true end
    entry.toast = Kit.Toast(entry.text, {
        { "Decline", function()
            if D.asking[k] == entry then D.asking[k] = nil end
            wire(D, entry.from, "D", entry.id)
        end },
        { "Accept", function() if D.asking[k] == entry then D:Accept(entry.from) end end },
    }, left)
    return true
end
-- shows every invite that is still waiting (they queue up during combat)
function Duel.ShowAsks(manual)
    if Games.Fighting() or (not manual and FDJ.Quiet()) then return end
    local shown = false
    for _, D in pairs(duels) do
        for k, entry in pairs(D.asking) do
            if showAsk(D, k, entry, manual) then shown = true end
        end
    end
    return shown
end
local function ask(D, from, id, opts, rematch, received)
    local k = key(from)
    if not k then return end
    local was = D.asking[k]
    if was and was.id == id then return end
    if was and was.toast and was.toast.Dismiss then was.toast.Dismiss() end
    local extra = ""
    if D.cb.describe then
        local ok, text = pcall(D.cb.describe, opts)
        if ok and type(text) == "string" and text ~= "" then extra = " (" .. text .. ")" end
    end
    local text = rematch and Addon.Tr("%s wants a rematch of %s%s."):format(paint(from), gold(D.label), extra)
        or Addon.Tr("%s challenges you to a game of %s%s."):format(paint(from), gold(D.label), extra)
    if D:Active() then text = text .. " " .. Addon.Tr("Your game with %s would end."):format(paint(D.session.foe)) end
    Games.PrintChallenge(text)
    local entry = { id = id, from = from, opts = opts, text = text, t = received or GetTime() }
    D.asking[k] = entry
    C_Timer.After(CHALLENGE_TIME - (GetTime() - entry.t), function() if D.asking[k] == entry then D.asking[k] = nil end end)
    if Games.Fighting() then Games.AfterCombat(Duel.ShowAsks) return end
    if not FDJ.Quiet() then showAsk(D, k, entry) end
end

-- someone you've played any of these games with lately
function Duel.Knows(name)
    if not name then return false end
    for _, D in pairs(duels) do
        for _, n in ipairs(store(D).recent or {}) do if same(n, name) then return true end end
    end
    return false
end

function Duel.AwaitStart(pending, id, offer, retry)
    for k in pairs(pending) do pending[k] = nil end
    pending[id] = offer
    local function again()
        if pending[id] == offer and GetTime() - offer.t < 20 and reachable(offer.from) then retry() end
    end
    C_Timer.After(3, again)
    C_Timer.After(9, again)
    C_Timer.After(120, function() if pending[id] == offer then pending[id] = nil end end)
end

function Duel.RepeatStart(s, id, who)
    if not (s and s.startedAt and not s.over and s.id == id and same(who, s.foe)) then return false end
    local now = GetTime()
    if now - s.startedAt > 25 or now - (s.sentAt or s.startedAt) < 1 or (s.replies or 0) >= 2 then return false end
    s.sentAt, s.replies = now, (s.replies or 0) + 1
    return true
end

local function rememberOffer(D, id, from, opts)
    Duel.AwaitStart(D.accepted, id, { from = from, opts = opts, t = GetTime() }, function() wire(D, from, "A", id) end)
end

function Duel.Make(kind, label, cb)
    local D = { kind = kind, label = label, cb = cb or {}, asking = {}, accepted = {}, mem = {} }
    duels[kind] = D

    function D:Session() return self.session end
    function D:Active() return self.session ~= nil and not self.session.over end
    function D:MyTurn()
        local s = self.session
        return s ~= nil and not s.over and ((s.n % 2 == 0) == s.first)
    end
    function D:Recent() return store(self).recent or {} end
    function D:Incoming() return self.asking end

    local function offer(target, opts, rematchOf)
        for k in pairs(D.accepted) do D.accepted[k] = nil end
        if D.invite then wire(D, D.invite.to, "X", D.invite.id) end
        local inv = { id = newId(), to = target, opts = opts, t = GetTime(), rematch = rematchOf ~= nil }
        -- in a rematch the other player gets the first move this time
        if rematchOf then inv.first = not rematchOf.first end
        D.invite = inv
        if rematchOf then wire(D, target, "W", rematchOf.id, inv.id, opts) else wire(D, target, "C", inv.id, opts) end
        C_Timer.After(CHALLENGE_TIME, function()
            if D.invite == inv then
                D.invite = nil
                FDJ.Print(Addon.Tr("%s: %s didn't answer."):format(D.label, short(target)))
                call(D, "onInvite", D, "expired", target)
            end
        end)
        call(D, "onInvite", D, "sent", target)
        return true
    end

    function D:Challenge(target, opts)
        target = type(target) == "string" and target:gsub("^%s+", ""):gsub("%s+$", "") or ""
        if target == "" or same(target, me()) then
            FDJ.Print(Addon.Tr("%s: pick someone to play against."):format(self.label))
            return false
        end
        if opts == nil and self.cb.options then opts = self.cb.options() end
        offer(target, clean(opts))
        FDJ.Print(Addon.Tr("%s challenge sent to %s."):format(self.label, short(target)))
        return true
    end
    function D:Cancel()
        local inv = self.invite
        if not inv then return false end
        self.invite = nil
        wire(self, inv.to, "X", inv.id)
        call(self, "onInvite", self, "cancelled", inv.to)
        return true
    end
    -- accepts the waiting invite from this player (the toast's Accept button does the same)
    function D:Accept(from)
        local k = key(from)
        local entry = k and self.asking[k]
        if not entry then return false end
        self.asking[k] = nil
        if entry.toast and entry.toast.Dismiss then entry.toast.Dismiss() end
        rememberOffer(self, entry.id, entry.from, entry.opts)
        wire(self, entry.from, "A", entry.id)
        return true
    end

    function D:Move(data)
        local s = self.session
        if not s or s.over then return nil end
        s.n, s.behind = s.n + 1, nil
        if s.host and s.n == 1 then s.opening = data end
        wire(self, s.foe, "M", s.id, s.n, data == nil and "" or data)
        save(self)
        return s.n
    end
    function D:Send(sub, ...)
        local s = self.session
        if not s or type(sub) ~= "string" or #sub ~= 1 or RESERVED:find(sub, 1, true) then return false end
        wire(self, s.foe, sub, s.id, ...)
        return true
    end
    -- saves the position again without a move (after an extra message changed it, say)
    function D:Save() save(self) end
    function D:Finish(result)
        local s = self.session
        if not s or s.over then return false end
        finish(self, s, result or "done")
        return true
    end
    function D:Resign()
        local s = self.session
        if not s or s.over then return false end
        wire(self, s.foe, "R", s.id)
        s.gaveUp = true
        finish(self, s, "resign")
        call(self, "onEnd", s, "resign", true)
        return true
    end
    function D:Leave()
        for id in pairs(self.accepted) do self.accepted[id] = nil end
        self:Cancel()
        local s = self.session
        if not s then return false end
        if not s.gone then wire(self, s.foe, "E", s.id) end
        self.session = nil
        store(self).live = nil
        if not s.over then
            s.over, s.result = true, "leave"
            call(self, "onEnd", s, "leave", true)
        end
        return true
    end
    function D:Rematch()
        local s = self.session
        if not s or not s.over or s.gone then return false end
        -- they already asked: saying yes is the same thing
        local k = key(s.foe)
        if k and self.asking[k] then return self:Accept(s.foe) end
        offer(s.foe, self.cb.rematch and clean(self.cb.rematch()) or s.opts, s)
        return true
    end
    return D
end

local function resumeToast(D, s)
    whenCalm(function()
        if D.session ~= s or s.over then return end
        Kit.Toast(Addon.Tr("Your game of %s with %s is still going."):format(gold(D.label), paint(s.foe)), {
            { "Open", function() if D.session == s then call(D, "onStart", s, true) end end },
        }, 40)
    end)
end
-- brings back a game that was running when the player logged out or reloaded
local function revive(D)
    if D.session then return D.session end
    local live = store(D).live
    if type(live) ~= "table" or not live.id or not live.foe then return nil end
    if time() - (tonumber(live.t) or 0) > RESUME_TIME then store(D).live = nil return nil end
    local s = { id = tostring(live.id), foe = live.foe, me = me(), first = live.first and true or false, host = live.host and true or false,
        opts = live.opts or "", n = tonumber(live.n) or 0, over = false, resumed = true, behind = true, data = {} }
    D.session = s
    call(D, "restore", s, live.snap or "")
    return s
end
-- /fc resume: every two-player game still going comes back up; returns how many
function Duel.Resume()
    local n = 0
    for _, D in pairs(duels) do
        local s = D.session or revive(D)
        if s and not s.over then
            n = n + 1
            call(D, "onStart", s, true)
            if s.resumed and reachable(s.foe) then wire(D, s.foe, "Q", s.id, s.n) end
        end
    end
    return n
end

FDJ:On("PLAYER_LOGIN", function()
    for _, D in pairs(duels) do
        if D.cb.store and FojjiCoreDB and type(FojjiCoreDB[D.cb.store]) == "table" and FojjiCoreDB[D.cb.store].live then
            local s = revive(D)
            if s then
                resumeToast(D, s)
                -- a little later, once the guild and group lists have loaded
                C_Timer.After(8, function()
                    if D.session == s and not s.over and reachable(s.foe) then wire(D, s.foe, "Q", s.id, s.n) end
                end)
            end
        end
    end
end)

local hear
hear = function(kind, payload, who, channel, bulk, received)
    local D = duels[kind]
    if not D or channel ~= "WHISPER" or type(payload) ~= "string" then return end
    local sub, rest = payload:match("^(%u)~(.*)$")
    if not sub then return end
    local s = D.session
    if sub == "C" or sub == "W" then
        local id, opts, again
        if sub == "W" then
            local old
            old, id, opts = rest:match("^(%d+)~(%d+)~(.*)$")
            local ours = id and s ~= nil and s.id == old and same(who, s.foe)
            if ours and not s.over and not s.checked then
                local later = { id = id }
                s.checked, D.later = true, later
                wire(D, who, "Q", s.id, s.n)
                C_Timer.After(3, function()
                    if D.later ~= later then return end
                    D.later = nil
                    hear(kind, payload, who, channel, bulk, received)
                end)
                return
            end
            again = ours and s.over
        else
            id, opts = rest:match("^(%d+)~(.*)$")
        end
        if not id then return end
        opts = clean(opts)
        local inv = D.invite
        if inv and same(who, inv.to) then
            -- both asked each other at once: the later name in the alphabet says yes to the other
            if (key(me()) or "") < (key(who) or "") then return end
            D.invite = nil
            rememberOffer(D, id, who, opts)
            wire(D, who, "A", id)
            return
        end
        ask(D, who, id, opts, again, received)
    elseif sub == "X" then
        local accepted = D.accepted[rest]
        if accepted and same(who, accepted.from) then D.accepted[rest] = nil end
        local k = key(who)
        local was = k and D.asking[k]
        if D.later and D.later.id == rest then D.later = nil end
        if was and was.id == rest then
            D.asking[k] = nil
            if was.toast and was.toast.Dismiss then was.toast.Dismiss() end
        end
    elseif sub == "A" or sub == "D" then
        local inv = D.invite
        if not (inv and rest == inv.id and same(who, inv.to)) then
            if sub == "A" and Duel.RepeatStart(s, rest, who) then
                wire(D, who, "S", s.id, s.first and "a" or "b", s.opts)
                if s.n == 1 and s.opening ~= nil then wire(D, who, "M", s.id, 1, s.opening) end
            end
            return
        end
        D.invite = nil
        if sub == "D" then
            FDJ.Print(Addon.Tr("%s: %s declined."):format(D.label, short(who)))
            call(D, "onInvite", D, "declined", who)
            return
        end
        local first = inv.first
        if first == nil then first = math.random(2) == 1 end
        wire(D, who, "S", inv.id, first and "a" or "b", inv.opts)
        begin(D, inv.id, who, first, inv.opts, true)
    elseif sub == "S" then
        local id, first, opts = rest:match("^(%d+)~(%a)~(.*)$")
        local offer = id and D.accepted[id]
        if not (offer and same(who, offer.from)) then return end
        D.accepted[id] = nil
        if GetTime() - offer.t > 120 or clean(opts) ~= offer.opts or (s and s.id == id) then return end
        begin(D, id, who, first == "b", offer.opts, false)
    elseif sub == "Q" then
        local id, n = rest:match("^(%d+)~(%d+)$")
        if not id then return end
        if not s then
            local live = store(D).live
            if type(live) == "table" and tostring(live.id) == id and same(who, live.foe) then s = revive(D) end
        end
        if not (s and s.id == id and same(who, s.foe)) then return end
        if s.over and s.gaveUp then wire(D, who, "R", s.id) return end
        if s.over and (not D.cb.final or s.result == "resign" or s.result == "leave") then return end
        local snap = ""
        if D.cb.snapshot then
            local ok, text = pcall(D.cb.snapshot, s)
            if ok and text ~= nil then snap = tostring(text) end
        end
        wire(D, who, "Y", s.id, s.n, snap)
        if s.over then call(D, "onAsked", s) end
        if not s.over and tonumber(n) > s.n and GetTime() - (s.askedAt or -60) > 10 then
            s.askedAt = GetTime()
            wire(D, who, "Q", s.id, s.n)
        end
    elseif not (s and same(who, s.foe)) then
        return
    elseif sub == "M" then
        local id, n, data = rest:match("^(%d+)~(%d+)~(.*)$")
        if id ~= s.id or s.over then return end
        n = tonumber(n)
        if n == s.n + 1 then
            s.n, s.behind = n, nil
            call(D, "onMove", s, n, data)
            if D.session == s then save(D) end
        elseif n > s.n + 1 then
            -- we missed something: ask for the whole position
            if GetTime() - (s.askedAt or -60) > 10 then
                s.askedAt = GetTime()
                wire(D, who, "Q", s.id, s.n)
            end
        elseif D.cb.snapshot then
            -- they are behind us: send them the position
            local ok, text = pcall(D.cb.snapshot, s)
            if ok and text ~= nil then wire(D, who, "Y", s.id, s.n, tostring(text)) end
        end
    elseif sub == "Y" then
        local id, n, snap = rest:match("^(%d+)~(%d+)~(.*)$")
        if id ~= s.id or s.over then return end
        n = tonumber(n)
        if n > s.n then
            local was = s.n
            s.n = n
            if call(D, "restore", s, snap) == false then s.n = was return end
            s.behind = nil
            if D.session == s then save(D) end
        end
    elseif sub == "R" then
        if rest ~= s.id or s.over then return end
        finish(D, s, "resign")
        call(D, "onEnd", s, "resign", false)
    elseif sub == "E" then
        if rest ~= s.id then return end
        s.gone = true
        if not s.over then
            finish(D, s, "leave")
            call(D, "onEnd", s, "leave", false)
        elseif D.cb.onGone then
            call(D, "onGone", s)
        end
    else
        local id, more = rest:match("^(%d+)~?(.*)$")
        if id == s.id and not RESERVED:find(sub, 1, true) then call(D, "onMessage", s, sub, more) end
    end
end
FDJ:On("FDJ_COMM", hear)
