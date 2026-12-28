local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local FDJ = Games.Base
if not FDJ then return end
local Kit = FDJ.Kit

-- A small shared lobby for party games. The host opens a lobby, group members
-- with FojjiCore get a toast and join, the host starts, and from then on every
-- message carries the session id so stray or old messages are ignored.
--   "O~sid"          host opened a lobby        "J~sid"   someone joined
--   "L~sid"          someone left               "S~sid~a,b,c"  host started with these players
--   "Z~sid"          host closed the lobby/game other "X~sid~..." messages belong to the game
-- Players outside your group can be invited by name. They get the same messages as whispers under
-- the kind with a "G" on the end, so a whisper meant for everyone is never taken for a private one.
local Party = {}
Games.Party = Party

local GROUP = { PARTY = true, RAID = true, INSTANCE_CHAT = true }
local key = Games.Key
local function me() return FDJ.PlayerName() end
local function newSid() return ("%x%x"):format(math.random(0, 0xfff), GetTime() * 1000 % 0xfff) end

local lobbies, relayed = {}, {}
function Party.Active()
    for _, lobby in pairs(lobbies) do
        if lobby.sid then return true end
    end
    return false
end
local invitation = 0
function FDJ.IsLobbyPacket(text)
    if #text > 96 then return false end
    local kind, op = text:match("^(%w+)~%x+~1~1~([OJKZ])~%x+")
    return kind and relayed[kind] ~= nil and op ~= nil
end

local function reset(L)
    L.sid, L.host, L.players, L.started, L.invited, L.hostNear = nil, nil, nil, nil, nil, nil
    L.remote, L.viaRelay, L.hello, L.pendingRoll, L.fast, L.guest, L.terms = nil, nil, nil, nil, nil, nil, nil
end

function Party.Make(kind, label, cb)
    local L = { kind = kind, label = label, cb = cb or {} }
    lobbies[kind] = L
    relayed[kind .. "G"] = L

    -- To your group, and as whispers to the players who joined from outside it (the host marks them).
    -- Someone who joined from outside themselves whispers everyone.
    local function out(self, bulk, sub, ...)
        if not self.sid then return end
        local parts = { sub, self.sid }
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        local text = table.concat(parts, "~")
        local remote = self.remote or {}
        if not self.viaRelay and FDJ.GroupChannel() then FDJ.Comm.Send(kind, text, FDJ.GroupChannel(), nil, bulk) end
        for _, p in ipairs(self.players or {}) do
            local k = key(p)
            if k ~= key(me()) and (self.viaRelay or remote[k]) then FDJ.Comm.Send(kind .. "G", text, "WHISPER", p, bulk) end
        end
    end
    function L:Send(sub, ...)
        -- A guild lobby can have nine separate whisper destinations. Keep the ordered
        -- sequence on the rate-limited bulk lane, including its final roster and start.
        out(self, self.fast or false, sub, ...)
    end
    -- the same, on the lane kept for bulk data
    function L:SendBulk(sub, ...) out(self, true, sub, ...) end
    -- how many messages one Send costs: one for the group, and one for each player outside it
    function L:Reach()
        local n, remote = 0, self.remote or {}
        if not self.viaRelay and FDJ.GroupChannel() then n = 1 end
        for _, p in ipairs(self.players or {}) do
            local k = key(p)
            if k ~= key(me()) and (self.viaRelay or remote[k]) then n = n + 1 end
        end
        return n
    end
    -- how many SendBulks of this size could go right now without waiting
    function L:Room(size)
        local reach = self:Reach()
        if reach < 1 then return 99 end
        return math.floor(FDJ.Comm.Room((size or 0) + #(self.sid or "") + 3) / reach)
    end
    -- the player list as it goes out: the ones from outside the group marked with a "!"
    function L:Roll()
        local list, remote = {}, self.remote or {}
        for i, p in ipairs(self.players or {}) do list[i] = (remote[key(p)] and "!" or "") .. p end
        return table.concat(list, ",")
    end
    -- the host asks someone by name; they get the same offer as the group does
    function L:Invite(name)
        if not (self.sid and self:IsHost() and not self.started and name) then return false end
        name = Games.Wire(name)
        local k, sid = key(name), self.sid
        if not k or self:Has(name) or #name > 64 or name:find("[~|%c]") then return false end
        self.invited = self.invited or {}
        if self.invited[k] and self.invited[k].pending then return false end
        invitation = invitation % 65535 + 1
        local ticket = { name = name, id = tostring(invitation), pending = true }
        self.invited[k] = ticket
        function ticket.valid()
            return self.sid == sid and not self.started and self.invited and self.invited[k] == ticket
                and ticket.pending and not self:Has(name)
        end
        function ticket.failed()
            if not ticket.valid() then return end
            self.invited[k] = nil
            FDJ.Print(Addon.Tr("Couldn't send the %s invite to %s."):format(label, name))
        end
        -- Old clients ignore the extra field and can still join normally.
        if not FDJ.Comm.Send(kind .. "G", "O~" .. sid .. "~" .. ticket.id .. (self.offerMode and "~" .. self.offerMode or ""), "WHISPER", name, false, ticket) then
            ticket.failed()
        end
        if self.invited[k] ~= ticket then return false end
        C_Timer.After(15, function()
            if not ticket.valid() then return end
            ticket.pending = nil
            FDJ.Print(Addon.Tr("No %s invite confirmation from %s."):format(label, name))
        end)
        return true
    end
    -- a private message to one player in the game (their own dice, say)
    function L:Whisper(target, sub, ...)
        if not self.sid or not target then return end
        local parts = { sub, self.sid }
        for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
        FDJ.Comm.Send(kind, table.concat(parts, "~"), "WHISPER", target)
    end
    function L:IsHost() return self.sid and self.host and key(self.host) == key(me()) end
    function L:Active() return self.sid ~= nil end
    function L:Players() return self.players or {} end
    function L:Has(name)
        local k = key(name)
        for _, p in ipairs(self.players or {}) do if key(p) == k then return true end end
        return false
    end
    local function changed() if L.cb.onLobby then pcall(L.cb.onLobby, L) end end

    function L:RefreshRoster()
        if self.pendingRoll then return end
        local sid = self.sid
        self.pendingRoll = sid
        C_Timer.After(self.cb.rosterDelay or 0.65, function()
            if self.pendingRoll ~= sid or self.sid ~= sid then return end
            self.pendingRoll = nil
            if self:IsHost() and not self.started then
                out(self, self:Reach() > 1, "P", self:Roll())
            end
        end)
    end

    -- alone is fine too when the game invites by name
    function L:Host(alone, mode)
        self.offerMode = mode
        if not FDJ.GroupChannel() and not alone then return false end
        self.sid, self.host, self.players, self.started, self.invited = newSid(), Games.Wire(me()), { Games.Wire(me()) }, false, nil
        self.remote, self.viaRelay, self.hostNear, self.guest, self.terms = {}, nil, nil, {}, mode
        self.hello, self.fast, self.pendingRoll = {}, nil, nil
        if FDJ.GroupChannel() then
            if self.offerMode then self:Send("O", self.offerMode) else self:Send("O") end
        end
        changed()
        return true
    end
    function L:Join(sid, host, viaRelay)
        self.sid, self.host, self.players, self.started = sid, host, { host, Games.Wire(me()) }, false
        self.viaRelay, self.remote = viaRelay and true or nil, {}
        self.hostNear = Games.Near(host) or Games.Near(Games.Name(host))
        self.hello, self.fast, self.pendingRoll = {}, nil, nil
        if self.cb.hello then self:Send("J", self.cb.hello) else self:Send("J") end
        changed()
    end
    function L:Start()
        if not self:IsHost() or self.started then return end
        if self.cb.canStart and not self.cb.canStart(self) then return end
        local bulk = self:Reach() > 1 or (self.cb.bulkStart and #self.players > 4)
        self.fast = self.cb.fastRelay and bulk
        self.started = true
        -- S includes the full roster even if the host skipped the final P.
        out(self, bulk, "S", self:Roll())
        if self.cb.onStart then pcall(self.cb.onStart, self) end
    end
    function L:Leave(quiet)
        if not self.sid then return end
        if not quiet then
            self:Send(self:IsHost() and "Z" or "L")
            -- the ones asked by name who never joined drop the offer too
            if self:IsHost() then
                for _, ticket in pairs(self.invited or {}) do
                    if not self:Has(ticket.name) then FDJ.Comm.Send(kind .. "G", "Z~" .. self.sid, "WHISPER", ticket.name) end
                end
            end
        end
        reset(self)
        changed()
    end
    return L
end

-- the newest lobby someone opened, for /fc join and for a toast held back by combat
local OFFER_TIME = 120
local offer

local function join(L, sid, host, viaRelay, terms)
    if L.sid then L:Leave() end
    L:Join(sid, host, viaRelay)
    L.terms = terms
    if L.cb.onJoined then pcall(L.cb.onJoined, L) end
end

local function fresh(o) return o and o == offer and GetTime() - o.t < OFFER_TIME end

-- Every new offer replaces its predecessor. Queue one callback for the current
-- offer rather than holding all the old offers until combat ends.
local function showToast()
    local o = offer
    if not fresh(o) or o.toast or FDJ.Quiet() then return end
    if Games.Fighting() then Games.AfterCombat(showToast) return end
    if o.L.cb.hush and o.L.cb.hush(o) then return end
    local L = o.L
    o.toast = Kit.Toast(Addon.Tr(o.asked and "%s invited you to %s. Join in?" or "%s started a game of %s. Join in?"):format(o.who, "|cffffd100" .. o.label .. "|r"), {
        { "Join", function() if fresh(o) then offer = nil join(L, o.sid, o.host, o.asked, o.terms) end end },
    }, 25)
end

local function tellInvite(o)
    o.notified = true
    FDJ.Print(Addon.Tr("%s invited you to %s. Type |cffffd100/fc join|r to play."):format(o.who, "|cffffd100" .. o.label .. "|r"), true)
end

local function announce(L, sid, host, asked, mode, received)
    local label = L.label
    if L.cb.offerLabel then
        label = L.cb.offerLabel(mode)
        if not label then return end
    end
    local name = "|cff" .. Games.ClassHex(Games.Name(host)) .. (Games.Name(host) or "?") .. "|r"
    if offer and offer.toast and offer.toast.Dismiss then offer.toast.Dismiss() end
    offer = { L = L, sid = sid, host = host, who = name, t = received or GetTime(), asked = asked, label = label, terms = mode }
    -- the chat line always goes out, so nobody misses an invite (a toast can be hidden or come during a fight)
    if asked then
        tellInvite(offer)
    elseif not L.cb.offerLabel then
        FDJ.Print(Addon.Tr("%s opened a %s lobby. Type |cffffd100/fc join|r to play."):format(name, "|cffffd100" .. label .. "|r"), true)
    end
    if L.cb.onOffer then L.cb.onOffer(L, offer) end
    showToast()
end

local function dropOffer(L, sid)
    if offer and offer.L == L and offer.sid == sid then
        if offer.toast and offer.toast.Dismiss then offer.toast.Dismiss() end
        offer = nil
        if L.cb.onOffer then L.cb.onOffer(L) end
    end
end

-- /fc join: joins the lobby someone opened most recently
function Party.JoinLatest()
    if not fresh(offer) then
        FDJ.Print("There's no game lobby to join right now.")
        return false
    end
    local o = offer
    offer = nil
    if o.toast and o.toast.Dismiss then o.toast.Dismiss() end
    join(o.L, o.sid, o.host, o.asked, o.terms)
    return true
end
function Party.Offer(kind)
    if fresh(offer) and offer.L.kind == kind then return offer end
end

FDJ:On("FDJ_COMM", function(kind, payload, who, channel, bulk, received)
    local L = lobbies[kind]
    -- a whisper under the "G" kind is a message meant for everyone in the game
    local relay = not L and channel == "WHISPER" and relayed[kind]
    if relay then L = relay end
    if not L or type(payload) ~= "string" then return end
    local sub, sid, rest = payload:match("^(%u)~(%x+)~?(.*)$")
    if not sub then return end
    -- an invite by name, or a message from a game you're in
    if relay then
        if sub == "O" then
            local mode
            if L.cb.offerLabel then
                local id, terms = rest:match("^(%d+)~(%w+)$")
                if id then rest, mode = id, terms end
            end
            local request = rest:match("^%d+$")
            if request and #request > 5 then return end
            local host = Games.Wire(who)
            if not key(host) then return end
            local busy = L.sid and L.started
            local same = fresh(offer) and offer.L == L and offer.sid == sid and key(offer.host) == key(host)
            if not busy and not (L.sid == sid and key(L.host) == key(host)) then
                -- Keep the group route if this player already has the group invitation.
                if not same or GetTime() - offer.t >= 10 then announce(L, sid, host, true, mode, received)
                elseif not offer.notified and L.cb.offerLabel and mode == offer.terms then tellInvite(offer) end
            end
            if request then
                FDJ.Comm.Send(kind, "K~" .. sid .. "~" .. request .. (busy and "~busy" or "~ok"), "WHISPER", host)
            end
            return
        end
        if sub == "K" then
            local ticket = L.invited and L.invited[key(who)]
            local id, state = rest:match("^(%d+)~(%a+)$")
            if sid ~= L.sid or not ticket or id ~= ticket.id or not ticket.valid() then return end
            if state == "ok" then
                FDJ.Print(Addon.Tr("%s received your %s invite."):format(ticket.name, L.label))
            elseif state == "busy" then
                FDJ.Print(Addon.Tr("%s is already playing %s."):format(ticket.name, L.label))
            else return end
            ticket.pending = nil
            return
        end
        if sub == "Z" and sid ~= L.sid then dropOffer(L, sid) return end
        if sid ~= L.sid then return end
    elseif channel == "WHISPER" then
        -- whispers only ever carry game messages for the game you're in
        if sid == L.sid and L.started and L.cb.onMessage and not ("OJLZSP"):find(sub, 1, true) then
            pcall(L.cb.onMessage, L, sub, rest, who, true)
        end
        return
    end
    if not relay and not GROUP[channel] then return end
    if sub == "O" then
        if L.sid and L.started then return end -- busy in a game already
        announce(L, sid, Games.Wire(who), false, rest)
        return
    end
    -- a lobby we were offered closed or started without us
    if (sub == "Z" or sub == "S") and sid ~= L.sid then dropOffer(L, sid) end
    if sid ~= L.sid then return end
    if sub == "F" and relay and L.cb.hello and not L.started and Games.Same(who, L.host) then
        reset(L)
        if L.cb.onClosed then pcall(L.cb.onClosed, L, rest == "busy" and "That game has started." or "That lobby is full.") end
        if L.cb.onLobby then pcall(L.cb.onLobby, L) end
    elseif sub == "J" and L:IsHost() then
        local k = key(who)
        if not k then return end
        local plain = k:gsub("%s", "")
        for g in pairs(not L.started and L.guest or {}) do
            if g:gsub("%s", "") == plain then
                for i, p in ipairs(L.players) do if key(p) == g then L.players[i] = Games.Wire(who) end end
                L.guest[g] = nil
                if relay then L.remote[k] = true end
                L:RefreshRoster()
                if L.cb.onLobby then pcall(L.cb.onLobby, L) end
                return
            end
        end
        if L:Has(who) then return end
        if L.started or #L.players >= (L.cb.max or 10) then
            if L.cb.hello and rest == tostring(L.cb.hello) then
                FDJ.Comm.Send(L.kind .. "G", "F~" .. sid .. (L.started and "~busy" or "~full"), "WHISPER", who, true)
            end
            return
        end
        L.hello[k] = tonumber(rest)
        L.players[#L.players + 1] = Games.Wire(who)
        if L.invited then L.invited[k] = nil end
        if relay then L.remote[k] = true end
        L:RefreshRoster()
        if L.cb.onLobby then pcall(L.cb.onLobby, L) end
    elseif sub == "P" and not L.started and not L:IsHost() and Games.Same(who, L.host) then
        local list, remote = {}, {}
        for n in rest:gmatch("[^,]+") do
            local far, name = n:match("^(!?)(.+)$")
            list[#list + 1] = name
            if far == "!" then remote[key(name)] = true end
        end
        L.players, L.remote = list, remote
        if L.cb.onLobby then pcall(L.cb.onLobby, L) end
    elseif sub == "L" and L:Has(who) then
        for i = #(L.players or {}), 1, -1 do if Games.Same(L.players[i], who) then table.remove(L.players, i) end end
        local k = key(who)
        if k and L.remote then L.remote[k] = nil end
        if k and L.hello then L.hello[k] = nil end
        if not L.started and L:IsHost() then L:RefreshRoster() end
        if L.cb.onLeft then pcall(L.cb.onLeft, L, who) end
        if L.cb.onLobby then pcall(L.cb.onLobby, L) end
    elseif sub == "Z" and Games.Same(who, L.host) then
        reset(L)
        if L.cb.onClosed then pcall(L.cb.onClosed, L, "The host ended the game.") end
        if L.cb.onLobby then pcall(L.cb.onLobby, L) end
    elseif sub == "S" and Games.Same(who, L.host) and not L.started then
        -- Match the host's start lane. On an older host the ordinary start message
        -- can still be queued for other seats when a fast guest would answer.
        L.fast = L.cb.fastRelay and bulk or false
        local list, remote = {}, {}
        for n in rest:gmatch("[^,]+") do
            local far, name = n:match("^(!?)(.+)$")
            list[#list + 1] = name
            if far == "!" then remote[key(name)] = true end
        end
        L.players, L.started, L.remote = list, true, remote
        if not L:Has(me()) then reset(L) return end
        if L.cb.onStart then pcall(L.cb.onStart, L) end
    elseif L.cb.onMessage then
        pcall(L.cb.onMessage, L, sub, rest, who)
    end
end)

-- the host leaving the group ends the game for everyone else. The group list is looked at a few
-- seconds later, as it reads empty for a moment around a loading screen.
local rosterCheck, due
local function watchingHost()
    for _, L in pairs(lobbies) do
        if L.sid and L.hostNear then return true end
    end
end
local function checkHosts()
    rosterCheck = nil
    if not watchingHost() then return end
    local wait = due - GetTime()
    if Games.InTransit and Games.InTransit() then wait = 3 end
    if wait > 0 then
        rosterCheck = C_Timer.NewTimer(wait, checkHosts)
        return
    end
    for _, L in pairs(lobbies) do
        if L.sid and L.hostNear and not L:IsHost() and not Games.Near(L.host) and not Games.Near(Games.Name(L.host)) then
            reset(L)
            if L.cb.onClosed then pcall(L.cb.onClosed, L, "The host left the group.") end
            if L.cb.onLobby then pcall(L.cb.onLobby, L) end
        end
    end
end
FDJ:On("GROUP_ROSTER_UPDATE", function()
    if not watchingHost() then return end
    -- Push the deadline back without allocating a timer on every roster event.
    due = GetTime() + 3
    if not rosterCheck then rosterCheck = C_Timer.NewTimer(3, checkHosts) end
end)
