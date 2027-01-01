local Addon = FojjiCoreNS
if not Addon then return end
local D = Addon.SRData

local SR = { state = "idle" }
FojjiCore.Speedrun = SR

local SYNC_PREFIX = "FojjiRun1"
local MAX_HISTORY = 25
local MAX_RUN_AGE = 6 * 3600
local EXPORT_TAG = "FCSR1:"
local MAX_IMPORT_CHARS = 4000
local MAX_SEEN = 30
-- a run string says which version of the times it holds; older ones are not taken (see SpeedrunSettings)
local TIMES_VERSION = Addon.SpeedrunTimesVersion or 3

local Store = Addon.GetSpeedrunStore

local frame
-- for a few seconds after a loading screen the game's answers about the group and the place aren't settled
local graceUntil = math.huge
local leaveTimer, transition, loading, dead
local function cancelLeave()
    if leaveTimer then leaveTimer:Cancel(); leaveTimer = nil end
end
function SR:IsEnabled() return not Store().disabled end

local function Secret(...)
    if hasanysecretvalues then return hasanysecretvalues(...) end
    if issecretvalue then
        for i = 1, select("#", ...) do if issecretvalue((select(i, ...))) then return true end end
    end
    return false
end

local function recovering()
    if loading or dead then return true end
    local down = UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")
    return Secret(down) or down
end
function SR:IsBlockedHere() return false end

function SR:GetStore() return Store() end

local subscribers = {}

function SR:Subscribe(fn) subscribers[#subscribers + 1] = fn end

local function Safe(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

local function Emit(event, ...)
    if not SR:IsEnabled() then return end
    local api = Addon.AuraAPI
    if api and api.ScanEvents then Safe(api.ScanEvents, event, ...) end
    for _, fn in ipairs(subscribers) do Safe(fn, event, ...) end
end

local function Copy(t)
    local out = {}
    for k, v in pairs(t or {}) do out[k] = v end
    return out
end

local Poll, pollQueued
local function Changed(persist)
    if persist ~= false then SR:Persist() end
    if not pollQueued and Poll then
        pollQueued = true
        C_Timer.After(0.2, function() pollQueued = nil; Poll() end)
    end
    if SR.OnChanged then Safe(SR.OnChanged) end
    Emit("FOJJI_CORE_SPEEDRUN_UPDATED")
end

function SR:Notify() Changed(false) end

function SR.FormatTime(seconds, decimals)
    if type(seconds) ~= "number" then return "--:--" end
    if seconds < 0 then seconds = 0 end
    decimals = decimals or 0
    local tenths = math.floor(seconds * 10 + 0.000001)
    local whole = math.floor(tenths / 10)
    local h = math.floor(whole / 3600)
    local m = math.floor((whole % 3600) / 60)
    local s = whole % 60
    local text
    if h > 0 then text = string.format("%d:%02d:%02d", h, m, s)
    else text = string.format("%02d:%02d", m, s) end
    if decimals > 0 then text = text .. "." .. tostring(tenths % 10) end
    return text
end

-- Splits store elapsed minus target. Display the time gained as positive.
function SR.FormatDelta(delta, decimals)
    if type(delta) ~= "number" then return "" end
    local n = math.abs(delta)
    local tenths = (decimals or 0) > 0 or (n > 0 and n < 1)
    local scale = tenths and 10 or 1
    local rounded = math.floor(n * scale + 0.500001) / scale
    local sign = rounded == 0 and "" or delta < 0 and "+" or "-"
    return sign .. SR.FormatTime(rounded, tenths and 1 or 0)
end

local function InstanceInfo()
    local inInstance, kind = IsInInstance()
    if Secret(inInstance, kind) or not inInstance then return nil end
    local name, _, difficulty, _, _, _, _, id = GetInstanceInfo()
    -- right after a /reload the game can answer before it knows where you are: no number yet
    if Secret(name, id, kind, difficulty) or type(id) ~= "number" or id <= 0 then return nil end
    if not D.raids[id] and D.byName and type(name) == "string" then id = D.byName[name:lower()] or id end
    return id, name, kind, difficulty
end

local prompt, askedFor, askedAt

local function SameDifficulty(a, b)
    return not a or not b or a == 0 or b == 0 or a == b
end

local function SavedRaid(id, name, difficulty)
    if not GetNumSavedInstances or not GetSavedInstanceInfo then return end
    local ok, n = pcall(GetNumSavedInstances)
    if not ok or Secret(n) or type(n) ~= "number" or n > 1000 then return end
    for i = 1, n do
        local read, zone, _, reset, diff, locked, extended, _, raid, _, _, total, done, _, map = pcall(GetSavedInstanceInfo, i)
        if read and not Secret(zone, reset, diff, locked, extended, raid, total, done, map)
            and raid and (locked or extended) and type(reset) == "number" and reset > 0
            and type(done) == "number" and done > 0
            and SameDifficulty(difficulty, diff) then
            local match = map == id
            if (not map or map == 0) and type(zone) == "string" and zone ~= "" then
                match = zone == name or (D.byName and D.byName[zone:lower()] == id)
            end
            if match then return done, total, i end
        end
    end
end

local function RecordPrior(run, route, pending, done, total, index)
    if type(done) ~= "number" or done <= 0 or done > 100 or done % 1 ~= 0 then return end
    if total ~= nil and (type(total) ~= "number" or total < done or total > 100 or total % 1 ~= 0) then return end
    local recorded = 0
    for id in pairs(run.splits) do recorded = recorded + 1 end
    local extra = done - recorded
    if extra <= 0 then return end
    local n = extra - (pending and 1 or 0)
    local changed
    local read = index and GetSavedInstanceEncounterInfo or (not index and GetInstanceLockTimeRemainingEncounter)
    local known = 0
    if run.prior then for id in pairs(run.prior) do known = known + 1 end end
    if total and read and known < extra then
        for j = 1, total do
            local ok, name, _, dead
            if index then ok, name, _, dead = pcall(read, index, j)
            else ok, name, _, dead = pcall(read, j) end
            if ok and not Secret(name, dead) and dead and type(name) == "string" then
                local key = D.Norm(name)
                local boss = key ~= "" and route.byName[key]
                if boss and boss.id ~= pending and not run.splits[boss.id] and not boss.extra then
                    run.prior = run.prior or {}
                    if not run.prior[boss.id] then
                        run.prior[boss.id] = true
                        known = known + 1
                        changed = true
                        if known >= extra then break end
                    end
                end
            end
        end
    end
    n = math.max(n, math.min(known, extra))
    if n > (run.priorCount or 0) then
        run.priorCount = n
        run.late, run.ref, run.refKind = "lockout", nil, nil
        changed = true
    end
    return changed
end

local function LiveProgress(run, route, pending)
    if GetInstanceLockTimeRemaining then
        local ok, left, extending, total, done = pcall(GetInstanceLockTimeRemaining)
        if ok and not Secret(left, extending, total, done) and not extending and type(left) == "number" and left >= 0 then
            return RecordPrior(run, route, pending, done, total)
        end
    end
end

local function ReadRaid(self, ask, onPrompt)
    local route, run = self.route, self.run
    if loading or not route or (run and (run.demo or self.state ~= "running")) then return end
    if D.raids[route.key] and D.raids[route.key].expansion == "Dungeon" then return end
    if not run and not onPrompt then return end
    local id, name, kind, difficulty = InstanceInfo()
    if kind ~= "raid" or id ~= D.PhysicalKey(route.key) then return end
    if ask and RequestRaidInfo and (id ~= askedFor or GetTime() - askedAt > 10) then
        askedFor, askedAt = id, GetTime()
        pcall(RequestRaidInfo)
    end
    local changed
    if not run then
        run = { key = route.key, difficulty = difficulty, splits = {} }
    elseif prompt then
        if prompt.key == run.key and SameDifficulty(difficulty, prompt.difficulty) and not run.priorCount and not next(run.splits) then
            run.prior, run.priorCount = prompt.prior, prompt.priorCount
            run.late, run.ref, run.refKind = "lockout", nil, nil
            changed = true
        end
        prompt = nil
    end
    local pending = self.engaged and not run.splits[self.engaged.id] and self.engaged.id
    changed = LiveProgress(run, route, pending) or changed
    if not self.run then
        if changed then prompt = run end
        return
    end
    return RecordPrior(run, route, pending, SavedRaid(id, name, difficulty)) or changed
end

local function RouteKeyForInstance()
    local id, name, kind, difficulty = InstanceInfo()
    if not id then return nil end
    if D.heroic[id] and difficulty ~= 1 and difficulty ~= 2 then return nil end
    if D.wings[id] and SR.route and D.PhysicalKey(SR.route.key) == id then
        id = SR.route.key
    else
        id = D.DifficultyKey(id, difficulty)
    end
    if kind == "raid" then return id, name, kind end
    if kind == "party" and Store().visibility ~= "raid" then return id, name, kind end
end

local function SeenList(key)
    return key and Store().seen[key] or nil
end

local function RememberBoss(key, id, name)
    if not key or type(id) ~= "number" or type(name) ~= "string" then return end
    local db = Store()
    local list = db.seen[key]
    if not list then list = {}; db.seen[key] = list end
    for _, item in ipairs(list) do if item.id == id then return end end
    if #list < MAX_SEEN then list[#list + 1] = { id = id, name = name:gsub("[%c|]", ""):sub(1, 60) } end
end

function SR:GetState() return self.state end
function SR:IsRunning() return self.state == "running" end

function SR:GetElapsed()
    local run = self.run
    if not run then return 0 end
    if self.state == "running" then return math.max(0, GetTime() - run.startTime) end
    return run.elapsed or 0
end

function SR:GetRules(key)
    local rules = Store().rules
    rules[key] = rules[key] or {}
    return rules[key]
end

function SR:GetBossOrder(key) return Store().bossOrder[key] end
function SR:SetBossOrder(key, order)
    local db = Store()
    if order and #order > 0 then db.bossOrder[key] = order else db.bossOrder[key] = nil end
    if self.route and self.route.key == key then self.route = D.NewRoute(key, nil, SeenList(key), order) end
    Changed(false)
end
function SR:MoveBoss(key, id, delta)
    local src = D.raids[key]
    if not src or src.dynamic then return end
    local order = self:GetBossOrder(key)
    local list = {}
    if order then for _, v in ipairs(order) do list[#list + 1] = v end
    else for _, boss in ipairs(src.bosses) do list[#list + 1] = boss.id end end
    local at
    for i, v in ipairs(list) do if v == id then at = i; break end end
    if not at then return end
    local to = at + delta
    if to < 1 or to > #list then return end
    list[at], list[to] = list[to], list[at]
    self:SetBossOrder(key, list)
end

local function benchmarkRaid(key)
    return Addon.ForeverClient and (key == 3052 or key == 2981) and D.raids[key]
end

function SR:Persist()
    -- nothing is written until the saved run has been read back at login, so an early call can't lose it
    if not self.restored then return end
    local db = Store()
    local run, state, route = self.run, self.state, self.route
    if db.disabled or not run or state == "idle" or run.demo then db.active = nil; return end
    db.active = {
        state = state, key = run.key, routeName = route and route.name,
        startEpoch = run.startEpoch, elapsed = run.elapsed, splits = run.splits, pulls = run.pulls,
        attempts = run.attempts, order = run.order, extra = run.extra, grouped = run.grouped,
        wipes = run.wipes, isPB = run.isPB, owner = UnitGUID("player"), mode = run.mode,
        zoneName = run.zoneName, resetOnExit = run.resetOnExit,
        late = run.late, exitAfter = run.exitAfter,
        prior = run.prior, priorCount = run.priorCount,
        refKind = benchmarkRaid(run.key) and run.refKind or nil,
        ref = benchmarkRaid(run.key) and run.ref or nil,
    }
end

function SR:ComparisonTitle(key, kind, label)
    if not benchmarkRaid(key) then return end
    if kind == "custom" then return label end
    if kind == "best" then return Addon.Tr("Personal Best") end
    if kind == "pinned" then return Addon.Tr("Pinned") end
    if kind == "import" then return label and label ~= "" and label or Addon.Tr("Imported") end
end

function SR:GetBenchmark(key)
    if not benchmarkRaid(key) then return end
    local saved = Store().benchmarks
    return saved and saved[key]
end

function SR.ParseBenchmarkTime(text)
    local s = strtrim(tostring(text or "")):gsub(",", ".")
    if s == "" then return nil end
    local whole, fraction = s:match("^(.-)%.(%d+)$")
    if fraction and #fraction > 3 then return false end
    s = whole or s
    local h, m, sec = s:match("^(%d+):(%d%d?):(%d%d?)$")
    if not h then m, sec = s:match("^(%d+):(%d%d?)$") end
    if not m then sec = s:match("^%d+$") end
    if not sec or m and tonumber(sec) >= 60 or h and tonumber(m) >= 60 then return false end
    local t = (tonumber(h) or 0) * 3600 + (tonumber(m) or 0) * 60 + tonumber(sec)
    if t >= 86400 then return false end
    return t + (fraction and tonumber("0." .. fraction) or 0)
end

function SR:SetBenchmark(key, title, pulls, splits)
    local raid = benchmarkRaid(key)
    if not raid then return false, "Choose a raid" end
    local label = type(title) == "string" and strtrim((title:gsub("[%c|]", ""))) or ""
    if label == "" or #label > 160 then return false, "Enter a run title." end
    local record = { label = label, enabled = true, pulls = {}, splits = {} }
    local total, last = 0, 0
    for _, boss in ipairs(raid.bosses) do
        local id = boss.id
        local pull = SR.ParseBenchmarkTime(pulls and pulls[id])
        local kill = SR.ParseBenchmarkTime(splits and splits[id])
        if pull == false then return false, "Check the pull time.", id, "pull" end
        if kill == false or kill == 0 then return false, "Check the kill time.", id, "kill" end
        if pull and kill and kill <= pull then return false, "The kill must be after the pull.", id, "kill" end
        record.pulls[id], record.splits[id] = pull, kill
        if kill then total, last = total + 1, math.max(last, kill) end
    end
    if total == 0 and not next(record.pulls) then return false, "Enter at least one pull or kill time." end
    if total == #raid.bosses then record.final = last end
    local db = Store()
    db.benchmarks = db.benchmarks or {}
    db.benchmarks[key] = record
    Changed(false)
    return true
end

function SR:UseBenchmark(key, enabled)
    local record = self:GetBenchmark(key)
    if not record then return false end
    record.enabled = not not enabled
    Changed(false)
    return true
end

function SR:ClearBenchmark(key)
    if not self:GetBenchmark(key) then return false end
    Store().benchmarks[key] = nil
    Changed(false)
    return true
end

-- 4.1.38 stopped at Sonya. Keep those splits in history, but the total
-- cannot be a personal best or a target for an Umbrinoth finish.
local function endedAtSonya(key, record)
    local splits = key == 3052 and record and record.splits
    return splits and splits[3490] and not splits[3488]
end

local function comparison(key, ref, kind)
    if kind == "custom" and ref then
        ref = Copy(ref)
        if key == 3052 and Store().finishMode == "final" then ref.final = ref.splits[D.raids[key].final] end
    elseif endedAtSonya(key, ref) then
        ref = Copy(ref)
        ref.final = nil
    end
    return ref, kind
end

function SR:GetReference(key, demo)
    if demo then return self.demoRef, "demo" end
    local db = Store()
    local route = self.route
    if route and route.key == key then
        D.NormalizeRecord(route, db.bests[key])
        D.NormalizeRecord(route, db.imports[key])
        for _, entry in ipairs(db.history) do
            if entry.key == key then D.NormalizeRecord(route, entry) end
        end
        if self.run and self.run.key == key then D.NormalizeRecord(route, self.run) end
    end
    local mode = db.compare
    if mode == "none" then return nil, "none" end
    local custom = self:GetBenchmark(key)
    if custom and custom.enabled then return comparison(key, custom, "custom") end
    if mode == "import" and db.imports[key] then return comparison(key, db.imports[key], "import") end
    if mode == "pinned" then
        local id = db.pinned[key]
        if id then
            for _, entry in ipairs(db.history) do
                if entry.id == id then
                    return comparison(key, { final = entry.final, splits = entry.splits, pulls = entry.pulls, label = date("%d %b %H:%M", entry.date or 0) }, "pinned")
                end
            end
        end
    end
    return db.bests[key], "best"
end

function SR:GetActiveReference()
    if self.run then return self.run.ref, self.run.refKind end
    if self.route then return self:GetReference(self.route.key) end
end

-- Compare the bosses killed before this point in each run. The same boss
-- can be first on a shortcut and sixth on a full clear.
local function SameProgress(splits, at, targets, targetAt)
    for id, t in pairs(splits) do
        if t < at and (not targets[id] or targets[id] >= targetAt) then return false end
    end
    for id, t in pairs(targets) do
        if t < targetAt and (not splits[id] or splits[id] >= at) then return false end
    end
    return true
end

local function SplitDelta(run, ref, id)
    local t = run and run.splits[id]
    local target = ref and ref.splits and ref.splits[id]
    if not t or not target then return nil end
    if run.refKind == "custom" then return t - target end
    -- Completed splits are fixed. Cache misses too, until the wing changes.
    local gaps = run.gaps
    if not gaps or gaps.ref ~= ref then
        gaps = { ref = ref }
        run.gaps = gaps
    end
    if gaps[id] == nil then
        gaps[id] = SameProgress(run.splits, t, ref.splits, target) and (t - target) or false
    end
    return gaps[id] or nil
end

function SR:GetDelta(encounterID)
    return SplitDelta(self.run, self.run and self.run.ref, encounterID)
end

function SR:MatchesPull(id)
    local run = self.run
    if not run then return true end
    local ref = run.ref
    if not ref or not ref.splits then return false end
    local at = (ref.pulls and ref.pulls[id]) or ref.splits[id]
    return at ~= nil and (run.refKind == "custom" or SameProgress(run.splits, math.huge, ref.splits, at))
end

local function otherInstance(key, run)
    return key and (D.PhysicalKey(key) ~= D.PhysicalKey(run.key) or D.Difficulty(key) ~= D.Difficulty(run.key))
end

local function changeDungeon(t, encounter)
    local mode = Store().startMode
    local since = t and (mode == "instance" and t.entered or mode == "combat" and t.combat)
    SR:Reset(true, true)
    Addon.Print("Run timer reset: you entered a different instance or difficulty.")
    if not Store().routeOverride and mode ~= "manual" and (since or encounter) then
        SR:Start("auto", since and GetTime() - since or 0, { mode = since and mode or "pull" })
    end
end

local function arrival(run, key)
    local prior = run.interrupted
    if prior and prior.key == key and GetTime() - prior.combat < 300 then
        return { run = run, key = key, entered = prior.entered, combat = prior.combat }
    end
    return { run = run, key = key, entered = run.entered, combat = run.earlyCombat }
end

local function confirmChange(run, key, combat)
    if recovering() then transition = nil; return end
    local now = GetTime()
    local t = transition
    if not t or t.run ~= run or t.key ~= key then
        t = arrival(run, key)
        transition = t
        local wait = math.max(1.5, graceUntil - now)
        C_Timer.After(wait + .05, function()
            if transition ~= t or SR.run ~= run or not SR:IsEnabled() then return end
            transition = nil
            if recovering() or not Store().resetOnZone or RouteKeyForInstance() ~= key then return end
            changeDungeon(t)
        end)
    end
    if combat then t.combat = t.combat or now end
end

function SR:RefreshRoute(entering)
    if not self:IsEnabled() then return false end
    local db = Store()
    if not self.seenCleaned then
        self.seenCleaned = true
        D.CleanSeen(db.seen)
    end
    local key, name, kind = RouteKeyForInstance()
    local raidEntry = kind == "raid" and (entering or key ~= self.lastInstanceKey)
    if key and (entering or key ~= self.lastInstanceKey) and not self.showOnly then self.preview = nil end
    if entering then
        self.arrivalUntil = self.state == "idle" and GetTime() + 10 or nil
        self.manuallyHidden, self.dismissedKey = nil, nil
    end
    self.lastInstanceKey = key

    local run = self.run
    if run and entering then run.entered, run.earlyCombat = GetTime(), nil end
    local outside = run and not key and not loading and (entering or GetTime() > graceUntil) and not IsInInstance()
    if outside and not run.demo and run.exitAfter ~= #run.order then
        run.exitAfter = #run.order
        self:Persist()
    end
    if outside and run.resetOnExit and db.resetOnZone then
        self:Reset(true, true)
        Addon.Print("Run timer reset: the dungeon was reset.")
        return
    end
    if run and not run.demo and db.resetOnZone and otherInstance(key, run) then
        confirmChange(run, key)
    else
        if run and (key or outside) and GetTime() > graceUntil then
            run.entered, run.earlyCombat = nil, nil
            if not recovering() then run.interrupted = nil end
        end
        transition = nil
    end
    if self.state == "idle" then
        local want = db.routeOverride or key
        if want and (D.raids[want] or want == key) then

            self.route = D.NewRoute(want, want == key and name or nil, SeenList(want), db.bossOrder[want])
        else
            self.route = nil
        end

        if db.startMode == "instance" and key and not recovering() and self.arrivalUntil and GetTime() < self.arrivalUntil and not db.routeOverride then
            self.arrivalUntil = nil
            self:Start("auto")
            return
        end
    end
    if raidEntry and ReadRaid(self, true, true) then self:Persist() end
    Changed(false)
    if key and self.route and Addon.SRUI and Addon.SRUI.Prepare then Addon.SRUI.Prepare(self.route.expectedBosses or #self.route.bosses) end
end

function SR:SetRouteOverride(key)
    Store().routeOverride = key
    if self.state == "idle" then self.route = nil end
    self:RefreshRoute()
end

function SR:ShouldShow()
    if not self:IsEnabled() then return false end
    local db = Store()
    if self.preview then return true end
    if self.manuallyHidden then return false end
    local mode = db.visibility
    if mode == "never" then return false end
    if self.state ~= "idle" then
        local run = self.run
        if self.state ~= "running" and db.hideAfterFinish > 0 and run and run.endedAt and GetTime() - run.endedAt > db.hideAfterFinish then
            return false
        end
        return true
    end
    if mode == "always" then return true end
    if mode == "run" then return false end
    local id, _, kind = InstanceInfo()
    if mode == "group" then return IsInRaid() end
    if not id then return false end
    if mode == "raid" then return kind == "raid" end

    return kind == "raid" or kind == "party"
end

local function MemberUnit(sender)
    if type(sender) ~= "string" then return end
    local short = Ambiguate(sender, "short")
    if Secret(short) or not short or short == "" then return end
    local joined = Addon.IsForever and short:gsub("%s", ""):lower()
    local raid = IsInRaid()
    local found
    for index = 1, raid and GetNumGroupMembers() or 4 do
        local unit = (raid and "raid" or "party") .. index
        if joined then
            local name = Addon.FullName(unit)
            if name and name:gsub("%s", ""):lower() == joined then
                if found then return end
                found = unit
            end
        else
            local name = UnitName(unit)
            if not Secret(name) and name and (name == short or (Addon.FullName and Addon.FullName(unit) == short)) then return unit end
        end
    end
    return found
end

-- A raid hears its leader and assistants start and reset the run ("S:<seconds>", "R"). Any group hears
-- its leader say a dungeon was reset ("D:<dungeon>"): the leader is the one the game tells.
local function SendSync(message)
    if not SR:IsEnabled() or InCombatLockdown() then return end
    local channel
    if IsInRaid() then
        if UnitIsGroupLeader("player") or UnitIsGroupAssistant("player") then channel = "RAID" end
    elseif message ~= "R" and message:sub(1, 1) ~= "S" and IsInGroup() and UnitIsGroupLeader("player") then
        channel = "PARTY"
    end
    if not channel then return end
    local send = C_ChatInfo.SendAddonMessage or C_ChatInfo.SendAddonMessageLogged
    if send then pcall(send, SYNC_PREFIX, message, channel) end
end

local function OnSync(prefix, message, channel, sender)
    if not SR:IsEnabled() then return end
    if Secret(prefix, message, channel, sender) then return end
    if prefix ~= SYNC_PREFIX or type(message) ~= "string" or #message > 24 then return end
    local dungeon = tonumber(message:match("^D:(%-?%d+)$"))
    if channel ~= "RAID" and not (channel == "PARTY" and dungeon) then return end
    if not Store().follow then return end
    local unit = MemberUnit(sender)
    if not unit then return end
    local mine, leader = UnitIsUnit(unit, "player"), UnitIsGroupLeader(unit)
    if Secret(mine, leader) or mine then return end
    if dungeon then
        if leader then SR:DungeonReset(dungeon) end
        return
    end
    if not leader then
        local assistant = UnitIsGroupAssistant(unit)
        if Secret(assistant) or not assistant then return end
    end
    if message == "R" then
        if SR.state ~= "idle" then
            SR:Reset(true, true)
            Addon.Print(Addon.Tr("%s reset the run timer."):format(Ambiguate(sender, "short")))
        end
        return
    end
    local offset = tonumber(message:match("^S:(%d+%.?%d*)$"))
    if offset and offset < MAX_RUN_AGE and SR.state ~= "running" then
        SR:Start("sync", offset)
        Addon.Print(Addon.Tr("%s started the run timer."):format(Ambiguate(sender, "short")))
    end
end

function SR:Start(source, offset, opts)
    if not self:IsEnabled() then return false end
    if self.state == "running" then return false end
    -- Clearing the last few mobs after dismissing a result isn't a new run.
    if source == "auto" and self.dismissedKey and self.route then
        local key = self.route.key
        if key == self.dismissedKey or (D.wings[key] and key == D.PhysicalKey(self.dismissedKey)) then return false end
    end
    if self.state ~= "idle" then self:Reset(true, true) end
    offset = math.max(0, tonumber(offset) or 0)
    local demo = opts and opts.demo
    local db = Store()
    if not demo then

        local key, name = RouteKeyForInstance()
        if not key then
            local id, instanceName, _, difficulty = InstanceInfo()
            key, name = D.DifficultyKey(id, difficulty), instanceName
        end
        key = db.routeOverride or key
        if not self.route or self.route.key ~= key then
            self.route = D.NewRoute(key or 0, name, SeenList(key), db.bossOrder[key])
        end
    elseif not self.route then
        self.route = D.NewRoute(0, "Custom run")
    end
    self.run = {
        key = self.route.key,
        startTime = GetTime() - offset,
        startEpoch = time() - math.floor(offset),
        splits = {}, pulls = {}, attempts = {}, order = {}, extra = {}, wipes = 0,
        grouped = IsInGroup(), source = source or "manual", demo = demo,
        -- the game's own name for the place, to match its "has been reset" line against
        zoneName = not demo and select(2, InstanceInfo()) or nil,
        -- what set an automatic run going: "combat", "instance" or "pull"
        mode = source == "auto" and (opts and opts.mode or db.startMode) or nil,
    }
    if not self.showOnly then self.preview = nil end
    self.run.ref, self.run.refKind = self:GetReference(self.route.key, demo)
    self.state = "running"
    ReadRaid(self, true)
    self.manuallyHidden, self.dismissedKey = nil, nil
    Emit("FOJJI_CORE_SPEEDRUN_START", self.run.key, self.run.startEpoch)
    if source == "manual" then SendSync(string.format("S:%.1f", offset)) end
    Changed()
    return true
end

function SR:Stop()
    if self.state ~= "running" then return end
    self.run.elapsed = self:GetElapsed()
    self.run.endedAt = GetTime()
    self.state = "stopped"
    self.engaged = nil

    if self.run.demo then
        local run = self.run
        C_Timer.After(4, function() if SR.run == run then SR:Reset(true, true) end end)
    end
    Emit("FOJJI_CORE_SPEEDRUN_STOP", self.run.key, self.run.elapsed)
    Changed()
end

local function RecomputeBest(key)
    local db = Store()
    local best
    for _, entry in ipairs(db.history) do
        if entry.key == key and not endedAtSonya(key, entry) and (not best or entry.final < best.final) then best = entry end
    end
    if best then
        db.bests[key] = { id = best.id, final = best.final, splits = Copy(best.splits), pulls = Copy(best.pulls), date = best.date, name = best.name }
    else
        db.bests[key] = nil
    end
end

local function CommitFinish(run, ended)
    local isPB = false
    if not run.demo and run.late ~= "lockout" then
        local db = Store()
        local best = db.bests[run.key]
        local id = db.nextRunId
        db.nextRunId = id + 1
        if not best or run.elapsed < best.final then
            isPB = true
            db.bests[run.key] = { id = id, final = run.elapsed, splits = Copy(run.splits), pulls = Copy(run.pulls), date = ended, name = UnitName("player") }
        end
        table.insert(db.history, 1, { id = id, key = run.key, final = run.elapsed, date = ended, pb = isPB, splits = Copy(run.splits), pulls = Copy(run.pulls), name = UnitName("player") })
        local index = #db.history
        while #db.history > MAX_HISTORY and index > 0 do
            local entry = db.history[index]
            if not (db.bests[entry.key] and db.bests[entry.key].id == entry.id) and db.pinned[entry.key] ~= entry.id then
                table.remove(db.history, index)
            end
            index = index - 1
        end
    end
    run.isPB = isPB

    if run.demo then
        C_Timer.After(4, function() if SR.run == run then SR:Reset(true, true) end end)
    end
    Emit("FOJJI_CORE_SPEEDRUN_FINISH", run.key, run.elapsed, isPB)
    Changed()
end

function SR:Finish(at)
    if self.state ~= "running" then return end
    local run = self.run
    run.elapsed = at or self:GetElapsed()
    run.endedAt = GetTime()
    self.state = "finished"
    self.engaged = nil
    local route, ended = self.route, time()
    if not run.demo and run.late ~= "lockout" and (GetInstanceLockTimeRemaining or (GetNumSavedInstances and GetSavedInstanceInfo))
        and route and not route.expectedBosses and route.final and run.splits[route.final]
        and #run.order < #route.bosses and Store().finishMode == "final" then
        local id, name, kind, difficulty = InstanceInfo()
        if kind == "raid" and id == D.PhysicalKey(run.key) and D.raids[run.key] and D.raids[run.key].expansion ~= "Dungeon" then
            local history = Store().history
            run.checkingFinish = true
            C_Timer.After(1, function()
                run.checkingFinish = nil
                if self.run ~= run or self.state ~= "finished" or not self:IsEnabled() then return end
                if Store().history ~= history then
                    if run.dismissAfterCheck then self:EndRun() end
                    return
                end
                if not loading and GetInstanceLockTimeRemaining then
                    local map, _, kindNow, diff = InstanceInfo()
                    if map == id and kindNow == "raid" and SameDifficulty(diff, difficulty) then LiveProgress(run, route) end
                end
                RecordPrior(run, route, nil, SavedRaid(id, name, difficulty))
                CommitFinish(run, ended)
                if run.dismissAfterCheck and self.run == run then self:EndRun() end
            end)
            Changed()
            return
        end
    end
    CommitFinish(run, ended)
end

function SR:Reset(silent, fromSync)
    if not self:IsEnabled() then return false end
    if self.dismissedKey then self.manuallyHidden, self.dismissedKey = nil, nil end
    if self._dropParked then self._dropParked() end
    cancelLeave()
    transition, self.arrivalUntil, prompt = nil, nil, nil
    self.run = nil
    self.route = nil
    self.state = "idle"
    self.engaged = nil
    Store().active = nil
    if not silent and not fromSync then SendSync("R") end
    Emit("FOJJI_CORE_SPEEDRUN_RESET")
    self:RefreshRoute()
end

function SR:EndRun()
    if self.state ~= "finished" and self.state ~= "stopped" then return false end
    local completed = self.state == "finished" and self.run and not self.run.demo and self.run.key
    self.showOnly, self.preview, self.arrivalUntil = nil, nil, nil
    if self.run and self.run.checkingFinish then
        self.run.dismissAfterCheck = true
        self.manuallyHidden = true
        Changed()
        return true
    end
    self:Reset(true)
    self.dismissedKey = completed or nil
    self.manuallyHidden = true
    Changed()
    return true
end

function SR:GetHistory(key)
    local out = {}
    for _, entry in ipairs(Store().history) do
        if not key or entry.key == key then out[#out + 1] = entry end
    end
    return out
end

function SR:RemoveHistory(id)
    local db = Store()
    for index, entry in ipairs(db.history) do
        if entry.id == id then
            table.remove(db.history, index)
            if db.pinned[entry.key] == id then db.pinned[entry.key] = nil end
            if db.bests[entry.key] and db.bests[entry.key].id == id then RecomputeBest(entry.key) end
            Changed(false)
            return true
        end
    end
end

function SR:ClearHistory(key)
    local db = Store()
    local keep = {}
    for _, entry in ipairs(db.history) do
        if key and entry.key ~= key then keep[#keep + 1] = entry end
    end
    db.history = keep
    for k in pairs(db.bests) do if not key or k == key then db.bests[k] = nil end end
    for k in pairs(db.pinned) do if not key or k == key then db.pinned[k] = nil end end
    Changed(false)
end

function SR:PinRun(key, id)
    local db = Store()
    db.pinned[key] = id
    if db.benchmarks and db.benchmarks[key] then db.benchmarks[key].enabled = false end
    db.compare = "pinned"
    Changed(false)
end

function SR:GetKillCount()
    if not self.run then return 0 end
    local count = self.run.priorCount or 0
    if self.route and self.route.key == 2981 then
        for _, boss in ipairs(self.route.bosses) do
            if not boss.extra and self.run.splits[boss.id] then count = count + 1 end
        end
        return count
    end
    for id in pairs(self.run.splits) do
        local boss = self.route and self.route.byID[id]
        if not (self.route and self.route.expectedBosses and boss and boss.optional) then
            count = count + 1
        end
    end
    return count
end

function SR:CheckFinish(boss, at)
    local run, route = self.run, self.route
    local mode = Store().finishMode
    -- A lockout count alone cannot confirm Umbrinoth died in this run.
    if route.key == 3052 and not run.splits[route.final] then return end
    -- "final", for the dungeons with a set end boss: the run ends when it dies, even if some were skipped
    if mode == "final" and route.endEarly and not route.dynamic and route.final and boss.id == route.final then
        self:Finish(at)
        return
    end
    if route.expectedBosses and (mode == "final" or mode == "all") then
        local killed = self:GetKillCount()
        if killed >= route.expectedBosses then self:Finish(at) end
        return
    end
    if mode == "final" then
        if not route.dynamic and boss.id == route.final then self:Finish(at) end
    elseif mode == "all" then
        if route.dynamic then return end
        if run.priorCount and self:GetKillCount() >= #route.bosses then self:Finish(at); return end
        local counted = 0
        for _, b in ipairs(route.bosses) do
            if not b.optional then
                counted = counted + 1
                if not run.splits[b.id] and not (run.prior and run.prior[b.id]) then return end
            end
        end
        if counted > 0 then self:Finish(at) end
    end
end

function SR:RecordSplit(boss)
    local run = self.run
    if not run or run.splits[boss.id] then return end
    local t = self:GetElapsed()
    run.splits[boss.id] = t
    run.order[#run.order + 1] = boss.id
    ReadRaid(self)
    local engaged = self.engaged
    if engaged and engaged.id == boss.id and engaged.pull then run.pulls[boss.id] = engaged.pull end
    Emit("FOJJI_CORE_SPEEDRUN_SPLIT", boss.id, boss.name, t, self:GetDelta(boss.id))
    Changed()
    self:CheckFinish(boss)
end

function SR:BossFor(id, name)
    local boss = D.FindBoss(self.route, id, name)
    if boss then return boss end
    boss = D.AddExtra(self.route, id, name)
    if not boss then return nil end
    if self.run then self.run.extra[#self.run.extra + 1] = { id = id, name = boss.name } end
    Addon.Print(Addon.Tr("Unlisted encounter added to this run: %s (ID %s)."):format(boss.name, tostring(id)))
    return boss
end

function SR:SelectDungeonWing(id, name)
    if Store().routeOverride or not self.route or self.run and self.run.demo then return end
    local physical = InstanceInfo()
    local moved
    if not D.wings[self.route.key] then
        -- Already on a wing. A boss from another wing of the same place means
        -- the group has moved on, so the timer follows them.
        local cur = self.route.key
        if not physical or not D.wings[physical] or D.PhysicalKey(cur) ~= physical then return end
        local other = D.WingForEncounter(physical, id, name)
        if not other or other == cur then return end
        moved = self.state ~= "idle"
        self:Reset(true)
        if not self.route or self.route.key ~= physical then return end
        Addon.Print(Addon.Tr("Run timer: now timing %s."):format(D.raids[other].name))
    end
    if self.state ~= "idle" and self.state ~= "running" then return end
    if physical ~= self.route.key then return end
    local key = D.WingForEncounter(physical, id, name, Store().seen)
    if not key then return end
    self.route = D.NewRoute(key, nil, SeenList(key), Store().bossOrder[key])
    if self.run then
        self.run.key = key
        for _, extra in ipairs(self.run.extra) do D.AddExtra(self.route, extra.id, extra.name) end
        self.run.ref, self.run.refKind = self:GetReference(key)
    end
    -- a run was going in the old wing, so the new wing's run starts on this pull
    local nextWing = self.dismissedKey and self.dismissedKey ~= key and Store().startMode == "combat"
    if (moved or nextWing) and self.state == "idle" and Store().startMode ~= "manual" then self:Start("auto", 0, { mode = "pull" }) end
    Changed()
end

local AGAIN_AFTER = 60
function SR:FoughtAgain(id, name)
    local run, route = self.run, self.route
    if not run or run.demo or self.state == "idle" or not route or not Store().resetOnZone then return false end
    if not run.exitAfter or recovering() or InstanceInfo() ~= D.PhysicalKey(run.key) then return false end
    local boss = D.FindBoss(route, id, name)
    local at = boss and run.splits[boss.id]
    if type(at) ~= "number" or boss.extra or route.byName[D.Norm(name)] ~= boss then return false end
    local prior = false
    for i = 1, math.min(#run.order, run.exitAfter) do
        if run.order[i] == boss.id then prior = true; break end
    end
    local since = (self.state == "running" and self:GetElapsed() or time() - (run.startEpoch or time())) - at
    if not prior or since < AGAIN_AFTER then return false end
    self:Reset(true, true)
    Addon.Print(Addon.Tr("Run timer reset: %s is alive again, so the dungeon was reset."):format(boss.name))
    if self.state == "idle" and self.route and Store().startMode ~= "manual" then
        self:Start("auto", 0, { mode = "pull" })
    end
    return true
end

local function acceptEncounter(self, id, name, starting)
    local run, route = self.run, self.route
    if not route or run and run.demo then return true end
    local current = route.key
    local physical = D.PhysicalKey(current)
    local wing = D.WingForEncounter(physical, id, name)
    if wing and wing ~= current and not D.wings[current] then
        if not starting or recovering() or InstanceInfo() ~= physical then return false end
    end
    if not run or not Store().resetOnZone then return true end
    local key = RouteKeyForInstance()
    if not otherInstance(key, run) then return true end
    if route.byName[D.Norm(name)] or route.byID[id] then return true end
    if not starting or recovering() then return false end
    local destination = D.NewRoute(key, nil, SeenList(key), Store().bossOrder[key])
    if not D.FindBoss(destination, id, name) and not D.WingForEncounter(D.PhysicalKey(key), id, name) then
        confirmChange(run, key)
        return false
    end
    changeDungeon(transition and transition.key == key and transition or arrival(run, key), true)
    return true
end

function SR:OnEncounterStart(id, name)
    if not self:IsEnabled() then return false end
    if Secret(id, name) or type(id) ~= "number" or type(name) ~= "string" then return end
    if D.IsExcluded((self.route and self.route.key) or RouteKeyForInstance(), id, name) then return end
    if not acceptEncounter(self, id, name, true) then return end
    self:FoughtAgain(id, name)
    self:SelectDungeonWing(id, name)
    local db = Store()
    local physKey = RouteKeyForInstance()

    if not (self.run and self.run.demo) then RememberBoss((self.route and self.route.key) or physKey, id, name) end

    if self.state == "idle" and self.route and physKey and self.route.key == physKey then
        if db.startMode == "pull" then
            self:Start("auto")
        end
    end
    local attempt = 1
    local boss
    if self.state == "running" and self.route then
        boss = self:BossFor(id, name)
        if not boss then return end
        if ReadRaid(self) then self:Persist() end
        attempt = (self.run.attempts[boss.id] or 0) + 1
        self.run.attempts[boss.id] = attempt
    end
    self.engaged = {
        id = boss and boss.id or id, name = name, startTime = GetTime(), attempt = attempt,
        pull = self.state == "running" and self:GetElapsed() or nil,
    }
    Emit("FOJJI_CORE_SPEEDRUN_PULL", self.engaged.id, name, self.engaged.pull, attempt)
    Changed(false)
end

function SR:OnEncounterEnd(id, name, _, _, success)
    if not self:IsEnabled() then return false end
    if Secret(id, name, success) then return end
    if D.IsExcluded((self.route and self.route.key) or RouteKeyForInstance(), id, name) then return end
    local killed = success == 1 or success == true
    if not acceptEncounter(self, id, name, false) then return end
    if type(id) == "number" and type(name) == "string" then self:SelectDungeonWing(id, name) end
    local engaged = self.engaged
    if type(id) == "number" and type(name) == "string" then
        RememberBoss((self.route and self.route.key) or RouteKeyForInstance(), id, name)
    end
    if self.state ~= "running" then
        self.engaged = nil
        Changed(false)
        return
    end
    local boss = D.FindBoss(self.route, id, name)
    if not killed then
        self.run.wipes = self.run.wipes + 1
        Emit("FOJJI_CORE_SPEEDRUN_WIPE", boss and boss.id or id, name, self:GetElapsed(), boss and self.run.attempts[boss.id] or 1)
        self.engaged = nil
        ReadRaid(self)
        Changed()
        return
    end
    boss = boss or self:BossFor(id, name)
    if not boss then return end
    if not engaged or engaged.id ~= boss.id then

        self.engaged = { id = boss.id, name = name, startTime = GetTime(), attempt = self.run.attempts[boss.id] or 1 }
    end
    self:RecordSplit(boss)
    if self.engaged and self.engaged.id == boss.id then self.engaged = nil end
    Changed(false)
end

local function buildRows(self, ref, order, unkilled, sampleTime)
    local rows = {}
    local route, run = self.route, self.run
    if not route then return rows end
    local now = sampleTime or GetTime()
    for index, boss in ipairs(route.bosses) do
        local t = run and run.splits[boss.id]
        local prior = run and run.prior and run.prior[boss.id] and not t or false
        local pull = run and run.pulls[boss.id]
        local refTime = ref and ref.splits and ref.splits[boss.id]
        local engagedNow = self.engaged and self.engaged.id == boss.id and not t
        rows[#rows + 1] = {
            index = index, id = boss.id, name = boss.name, icon = D.IconPath(boss, route),
            optional = boss.optional and true or false, rare = D.RARE[boss.name] or false, extra = boss.extra and true or false,
            prior = prior, killed = t ~= nil, time = t, pull = pull, fight = (t and pull) and (t - pull) or nil,
            attempts = run and run.attempts[boss.id] or 0,
            refTime = refTime, refPull = ref and ref.pulls and ref.pulls[boss.id] or nil,
            delta = t and SplitDelta(run, ref, boss.id) or nil,
            engaged = engagedNow and true or false,
            attempt = engagedNow and self.engaged.attempt or nil,
            fightTime = engagedNow and (now - self.engaged.startTime) or nil,
        }
    end
    if unkilled == false then
        local kept = {}
        for _, row in ipairs(rows) do if row.killed or row.prior or row.engaged then kept[#kept + 1] = row end end
        rows = kept
    end
    if order == "kills" then
        table.sort(rows, function(a, b)
            if a.prior ~= b.prior then return a.prior end
            if a.killed ~= b.killed then return a.killed end
            if a.killed then return a.time < b.time end
            if a.engaged ~= b.engaged then return a.engaged end
            local tried, other = a.attempts > 0, b.attempts > 0
            if tried ~= other then return tried end
            return a.index < b.index
        end)
    end
    return rows
end

-- An example drawn by the tracker only. Never put it in SR.run, the public
-- snapshot, saved variables or the encounter event stream.
local example
function Addon.SpeedrunPreview(order, unkilled)
    if not example then
        example = {
            route = D.NewRoute(550),
            run = {
                splits = { [730] = 244, [731] = 484 },
                pulls = { [730] = 94, [731] = 360 },
                attempts = { [730] = 1, [731] = 1, [732] = 1 },
            },
            ref = {
                final = 1122,
                splits = { [730] = 239, [731] = 496, [732] = 833, [733] = 1122 },
                pulls = { [730] = 92, [731] = 354, [732] = 697, [733] = 925 },
            },
            engaged = { id = 732, startTime = 690, attempt = 1, pull = 690 },
        }
    end
    return {
        sample = true, state = "running", elapsed = 758, route = example.route,
        key = 550, name = example.route.name, bossCount = #example.route.bosses,
        killed = 2, wipes = 0, refKind = "sample", refFinal = example.ref.final,
        engaged = example.engaged, lastDelta = SplitDelta(example.run, example.ref, 731),
        rows = buildRows(example, example.ref, order, unkilled, 758),
    }
end

function SR:TogglePreview()
    if not self:IsEnabled() then return end
    if not self.preview and self.state ~= "idle" then
        Addon.Print("Preview is available between runs.")
        return
    end
    self.preview = not self.preview
    self.showOnly = nil
    if self.OnChanged then Safe(self.OnChanged) end
end

function SR:GetRows(order, unkilled)
    return buildRows(self, self:GetActiveReference(), order, unkilled)
end

-- A tracker redraw needs the same reference and rows as the snapshot.
-- Without arguments the public snapshot still includes all bosses in route order.
function SR:GetSnapshot(order, unkilled)
    local route, run = self.route, self.run
    local ref, refKind = self:GetActiveReference()
    local killed = self:GetKillCount()
    local engaged = self.engaged
    local lastDelta, differentRoute
    if run and ref and ref.splits then
        if run.refKind == "custom" then
            local last = run.order[#run.order]
            if self.state == "running" and last then lastDelta = SplitDelta(run, ref, last) end
        elseif self.state == "finished" then
            differentRoute = not SameProgress(run.splits, math.huge, ref.splits, math.huge)
        elseif self.state == "running" then
            local last = run.order[#run.order]
            if last then lastDelta = SplitDelta(run, ref, last) end
            if engaged then
                differentRoute = not self:MatchesPull(engaged.id)
            elseif last then
                differentRoute = lastDelta == nil
            end
        end
    end
    return {
        state = self.state, elapsed = self:GetElapsed(), visible = self:ShouldShow(),
        lastDelta = lastDelta, differentRoute = differentRoute,
        key = route and route.key, name = route and route.name, short = route and route.short,
        bossCount = route and (route.expectedBosses or #route.bosses) or 0, killed = killed,
        wipes = run and run.wipes or 0, isPB = run and run.isPB or false,
        refFinal = ref and ref.final, refLabel = ref and (ref.label or ref.name),
        partial = run and run.late == "lockout" or false,
        refKind = refKind or (run and run.late == "lockout" and "none" or Store().compare),
        engaged = engaged and { id = engaged.id, name = engaged.name, attempt = engaged.attempt, fightTime = GetTime() - engaged.startTime } or nil,
        rows = buildRows(self, ref, order, unkilled),
    }
end

function SR:Demo()
    if not self:IsEnabled() then return false end
    if self.state == "running" then Addon.Print("Stop or reset the current run first."); return end
    if InstanceInfo() then
        Addon.Print("Leave the dungeon or raid to preview a run.")
        return
    end
    self:Reset(true, true)
    self.route = D.NewRoute(550, nil, nil, Store().bossOrder[550])
    self.demoRef = {
        final = 34, name = "Demo pace", label = "Demo pace",
        splits = { [730] = 9, [731] = 16, [732] = 27, [733] = 34 },
        pulls = { [730] = 2, [731] = 10, [732] = 19, [733] = 28 },
    }
    self:Start("demo", 0, { demo = true })
    local script = {
        { 730, "Al'ar", 2, 8 }, { 731, "Void Reaver", 11, 17 },
        { 732, "High Astromancer Solarian", 20, 26 }, { 733, "Kael'thas Sunstrider", 29, 36 },
    }
    local run = self.run
    for _, step in ipairs(script) do
        C_Timer.After(step[3], function()
            if SR.run == run and SR.state == "running" then SR:OnEncounterStart(step[1], step[2], 0, 25) end
        end)
        C_Timer.After(step[4], function()
            if SR.run == run and SR.state == "running" then SR:OnEncounterEnd(step[1], step[2], 0, 25, 1) end
        end)
    end

end

local function Libs()
    local Serialize = LibStub("LibSerialize", true)
    local Deflate = LibStub:GetLibrary("LibDeflate", true)
    return Serialize, Deflate
end

local function Clean(text, limit)
    text = tostring(text or ""):gsub("[%c|]", ""):gsub("^%s+", ""):gsub("%s+$", "")
    return text:sub(1, limit or 40)
end

function SR:Export(which, selectedKey)
    local Serialize, Deflate = Libs()
    if not Serialize or not Deflate then return nil, "Compression libraries are not available." end
    local db = Store()
    local key = selectedKey or (self.route and self.route.key)
    local source
    if type(which) == "number" then
        for _, entry in ipairs(db.history) do if entry.id == which then source = entry; break end end
    elseif which == "last" then
        for _, entry in ipairs(db.history) do
            if not key or entry.key == key then source = entry; break end
        end
    else
        source = key and db.bests[key]
    end
    if not source then return nil, "No finished run to export for this raid yet." end
    local label = Clean(db.label, 40)
    if label == "" then label = source.name or UnitName("player") or "Run" end
    local payload = { v = TIMES_VERSION, key = source.key or key, name = label, final = source.final, splits = source.splits, pulls = source.pulls, date = source.date }
    return EXPORT_TAG .. Deflate:EncodeForPrint(Deflate:CompressDeflate(Serialize:Serialize(payload)))
end

local function CleanTimes(input, limit)
    local out, count = {}, 0
    if type(input) ~= "table" then return out, 0 end
    for id, t in pairs(input) do
        if type(id) == "number" and type(t) == "number" and t > 0 and t < 86400 and count < limit then
            out[id] = t
            count = count + 1
        end
    end
    return out, count
end

function SR:Import(text)
    local Serialize, Deflate = Libs()
    if not Serialize or not Deflate then return false, "Compression libraries are not available." end
    text = tostring(text or ""):gsub("%s+", "")
    local body = text:match("^" .. EXPORT_TAG .. "(.+)$")
    if not body then return false, "That is not a FojjiCore run string (it should start with FCSR1:)." end
    if #body > MAX_IMPORT_CHARS then return false, "That string is too long to be a run." end
    local packed = Deflate:DecodeForPrint(body)
    local serialized = packed and Addon.Inflate and Addon.Inflate(packed, 256 * 1024)
    if not serialized then return false, "The run string is damaged." end
    local ok, data = Serialize:Deserialize(serialized)
    if not ok or type(data) ~= "table" or type(data.v) ~= "number" then return false, "The run string is damaged." end
    if data.v < TIMES_VERSION then return false, "That run is from an older FojjiCore and is no longer used." end
    if data.v > TIMES_VERSION then return false, "That run is from a newer FojjiCore. Update to use it." end
    local key = data.key
    if type(key) ~= "number" or not D.raids[key] then return false, "This run is for a raid this version does not know." end
    local splits, count = CleanTimes(data.splits, 40)
    if count == 0 then return false, "The run has no valid splits." end
    local pulls = CleanTimes(data.pulls, 40)
    local final = type(data.final) == "number" and data.final > 0 and data.final < 86400 and data.final or nil
    local db = Store()
    local label = Clean(data.name, 40)
    if db.benchmarks and db.benchmarks[key] then db.benchmarks[key].enabled = false end
    db.imports[key] = { final = final, splits = splits, pulls = pulls, date = tonumber(data.date), name = label, label = label }
    Changed(false)
    return true, D.raids[key].name, key
end

frame = CreateFrame("Frame")

local LEFT_FOR = 10
local function CheckGroupLeft()
    local run = SR.run
    if not run or SR.state == "idle" or IsInGroup() then
        cancelLeave()
        if run and SR.state ~= "idle" then run.grouped = true end
        return
    end
    if not (run.grouped and Store().resetOnLeave) or recovering() then cancelLeave(); return end
    if leaveTimer then return end
    -- Roster changes often arrive in bursts. Only the current run can be reset.
    local wait = math.max(0, graceUntil - GetTime()) + LEFT_FOR
    leaveTimer = C_Timer.NewTimer(wait, function()
        leaveTimer = nil
        if SR.run ~= run or not SR:IsEnabled() or IsInGroup() or not Store().resetOnLeave or recovering() then return end
        SR:Reset(true, true)
        Addon.Print("Run timer reset: you left the group.")
    end)
end

local function groupKind()
    if IsInRaid() then return "raid" end
    return IsInGroup() and "party" or "solo"
end
local lastGroup

local function Restore()
    local db = Store()
    if endedAtSonya(3052, db.bests[3052]) then RecomputeBest(3052) end
    local a = db.active
    db.active = nil
    if db.disabled then return end
    if type(a) ~= "table" or type(a.key) ~= "number" or type(a.startEpoch) ~= "number" then return end
    if a.state == "finished" then return end
    local me = UnitGUID("player")
    if a.owner and me and a.owner ~= me then return end
    local elapsed = a.state == "running" and (time() - a.startEpoch) or a.elapsed or 0
    if elapsed < 0 or elapsed > MAX_RUN_AGE then return end
    SR.route = D.NewRoute(a.key, a.routeName, SeenList(a.key), Store().bossOrder[a.key])
    for _, extra in ipairs(a.extra or {}) do
        if type(extra) == "table" and type(extra.id) == "number" then D.AddExtra(SR.route, extra.id, extra.name) end
    end
    SR.state = (a.state == "finished" or a.state == "stopped") and a.state or "running"
    SR.run = {
        key = a.key, startEpoch = a.startEpoch, startTime = GetTime() - elapsed,
        elapsed = SR.state ~= "running" and elapsed or nil, endedAt = SR.state ~= "running" and GetTime() or nil,
        splits = a.splits or {}, pulls = a.pulls or {}, attempts = a.attempts or {}, order = a.order or {},
        extra = a.extra or {}, wipes = a.wipes or 0, grouped = a.grouped, source = "restored", isPB = a.isPB,
        mode = a.mode, late = a.late, exitAfter = type(a.exitAfter) == "number" and a.exitAfter or nil,
        prior = a.late == "lockout" and type(a.prior) == "table" and a.prior or nil,
        priorCount = a.late == "lockout" and tonumber(a.priorCount) or nil,
        zoneName = type(a.zoneName) == "string" and a.zoneName or nil, resetOnExit = a.resetOnExit and true or nil,
    }
    D.NormalizeRecord(SR.route, SR.run)
    if SR.run.late ~= "lockout" then
        if benchmarkRaid(a.key) and a.refKind then
            SR.run.ref, SR.run.refKind = comparison(a.key, a.ref, a.refKind)
        else SR.run.ref, SR.run.refKind = SR:GetReference(a.key) end
    end
    if SR.state == "running" then
        ReadRaid(SR, true)
        local lastID, lastT
        for id, t in pairs(SR.run.splits) do
            if type(t) == "number" and (not lastT or t > lastT) then lastID, lastT = id, t end
        end
        local boss = lastID and SR.route.byID[lastID]
        if boss then SR:CheckFinish(boss, lastT) end
    end
    SR:Persist()
end

local resetPattern
local function ResetLine(text)
    if not resetPattern then
        local line = INSTANCE_RESET_SUCCESS
        if type(line) ~= "string" then return end
        line = line:gsub("%%1%$s", "%%s")
        if not line:find("%%s") then return end
        resetPattern = "^" .. line:gsub("([%%%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
    return text:match(resetPattern)
end

-- The dungeon this run is in was reset: by the game's own line (place, its name) or by the leader's
-- word (dungeon, its number). Outside it the run ends now. Inside it you are still in the old copy,
-- so the run carries on and ends when you leave. A reset of some other dungeon changes nothing.
function SR:DungeonReset(dungeon, place)
    local run = self.run
    if not run or run.demo or self.state == "idle" or not Store().resetOnZone then return false end
    local mine = D.PhysicalKey(run.key)
    local here = InstanceInfo()
    local inside = here ~= nil and here == mine
    if dungeon then
        if dungeon ~= mine then return false end
    elseif run.zoneName then
        if place ~= run.zoneName then return false end
    else
        return false
    end
    if place and type(mine) == "number" then SendSync("D:" .. mine) end
    if inside then
        run.resetOnExit = true
        self:Persist()
        return true
    end
    self:Reset(true, true)
    Addon.Print("Run timer reset: the dungeon was reset.")
    return true
end

local function UpdateRaid(onPrompt)
    if not ReadRaid(SR, false, onPrompt) then return end
    local run = SR.run
    local last = run.order[#run.order]
    local boss = last and SR.route.byID[last]
    if boss and not SR.engaged then SR:CheckFinish(boss, run.splits[last]) end
    Changed()
end

SR._frame = frame
frame:SetScript("OnEvent", function(_, event, ...)
    if event ~= "PLAYER_LOGIN" and not SR:IsEnabled() then return end
    if event == "PLAYER_LOGIN" then
        Store()
        if not SR:IsEnabled() then SR.restored = true; SR:SetDisabled(true); return end
        SR:SetDisabled(false, true)
        Restore()
        SR.restored = true
        SR:Persist()
        SR:RefreshRoute()
        if Addon.SRUI then
            local ok, err = pcall(Addon.SRUI.Create)
            if not ok then Addon.Print("Speedrun tracker failed to load: " .. tostring(err)) end
        end
        Changed(false)

        C_Timer.After(1.5, function() SR:RefreshRoute() end)
        C_Timer.After(4, function() SR:RefreshRoute() end)
    elseif event == "PLAYER_LOGOUT" then
        SR:Persist()
    elseif event == "PLAYER_LEAVING_WORLD" then
        loading, transition, prompt = true, nil, nil
        cancelLeave()
    elseif event == "PLAYER_DEAD" then
        if transition and transition.run == SR.run and transition.combat then
            SR.run.interrupted = { key = transition.key, entered = transition.entered, combat = transition.combat }
        end
        dead, transition = true, nil
        cancelLeave()
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        dead = nil
        graceUntil = GetTime() + 6
        cancelLeave()
        CheckGroupLeft()
        SR:RefreshRoute()
    elseif event == "PLAYER_ENTERING_WORLD" then
        local initial, reloading = ...
        graceUntil = GetTime() + 6
        loading, transition = nil, nil
        dead = nil
        cancelLeave()
        CheckGroupLeft()
        SR:RefreshRoute(not initial and not reloading)
        -- once more when the loading screen has settled (a dungeon reset while you were inside ends the run here)
        C_Timer.After(7, function() SR:RefreshRoute(); CheckGroupLeft() end)
        C_Timer.After(1.5, function() SR:RefreshRoute() end)
    elseif event == "ZONE_CHANGED_NEW_AREA" or event == "LOADING_SCREEN_DISABLED" then
        SR:RefreshRoute()
    elseif event == "INSTANCE_LOCK_START" then
        UpdateRaid(true)
    elseif event == "UPDATE_INSTANCE_INFO" then
        local run = SR.run
        if run and SR.state == "running" and not run.raidQueued and not run.demo then
            run.raidQueued = true
            C_Timer.After(0, function()
                run.raidQueued = nil
                if SR.run == run then UpdateRaid() end
            end)
        end
    elseif event == "PLAYER_DIFFICULTY_CHANGED" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        Poll()
    elseif event == "GROUP_ROSTER_UPDATE" then
        CheckGroupLeft()
        -- The timer depends on party/raid membership, not individual roster slots.
        local kind = groupKind()
        if kind ~= lastGroup then
            lastGroup = kind
            Changed(false)
        end
    elseif event == "PLAYER_REGEN_DISABLED" then
        local key = RouteKeyForInstance()
        local run = SR.run
        if run and not run.demo and Store().resetOnZone then
            if run.entered and GetTime() <= graceUntil and not recovering() and IsInInstance() then
                run.earlyCombat = run.earlyCombat or GetTime()
            end
            if otherInstance(key, run) then confirmChange(run, key, true) end
        elseif SR.state == "idle" and Store().startMode == "combat" and SR.route and SR.route.key == key and not recovering() then
            SR:Start("auto")
        end
    elseif event == "CHAT_MSG_SYSTEM" then
        -- "<dungeon> has been reset." The old run is over, so the timer is ready and waiting
        -- when you walk back in, instead of still counting until the new copy is noticed.
        local text = ...
        if SR.state == "idle" or not SR.run or SR.run.demo or not Store().resetOnZone then return end
        if type(text) ~= "string" or Secret(text) then return end
        local place = ResetLine(text)
        if place then SR:DungeonReset(nil, place) end
    elseif event == "ENCOUNTER_START" then
        SR:OnEncounterStart(...)
    elseif event == "ENCOUNTER_END" then
        SR:OnEncounterEnd(...)
    elseif event == "CHAT_MSG_ADDON" or event == "CHAT_MSG_ADDON_LOGGED" then
        OnSync(...)
    end
end)
local events = { "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "UPDATE_INSTANCE_INFO", "INSTANCE_LOCK_START",
    "ZONE_CHANGED_NEW_AREA", "LOADING_SCREEN_DISABLED", "CHAT_MSG_SYSTEM",
    "PLAYER_DIFFICULTY_CHANGED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS",
    "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED", "ENCOUNTER_START", "ENCOUNTER_END", "CHAT_MSG_ADDON", "CHAT_MSG_ADDON_LOGGED" }
function Poll()
    if not SR:IsEnabled() then return end
    local key = RouteKeyForInstance()
    if key ~= SR.lastInstanceKey then SR:RefreshRoute() end
end

function SR:SetDisabled(disabled, initializing)
    local db = Store()
    db.disabled = not not disabled
    frame:UnregisterAllEvents()
    cancelLeave()
    transition, loading, dead, prompt = nil, nil, nil, nil
    lastGroup = groupKind()
    if db.disabled then
        self.run, self.route, self.engaged, self.demoRef = nil, nil, nil, nil
        self.showOnly = nil
        self.preview, self.manuallyHidden, self.arrivalUntil, self.lastInstanceKey = nil, nil, nil, nil
        self.dismissedKey = nil
        self.state = "idle"
        db.active = nil
        if Addon.OptionsMenu then Addon.OptionsMenu.Close() end
        if Addon.SRUI then Addon.SRUI.SetEnabled(false) end
    else
        C_ChatInfo.RegisterAddonMessagePrefix(SYNC_PREFIX)
        for _, name in ipairs(events) do pcall(frame.RegisterEvent, frame, name) end
        graceUntil = GetTime() + 6
        if not initializing then
            if Addon.SRUI then Addon.SRUI.Create(); Addon.SRUI.SetEnabled(true) end
            self:RefreshRoute()
        end
    end
end
frame:RegisterEvent("PLAYER_LOGIN")

SLASH_FOJJISPEEDRUN1 = "/speedrun"
SLASH_FOJJISPEEDRUN2 = "/fsr"
SlashCmdList["FOJJISPEEDRUN"] = function(msg)
    local cmd = strtrim(msg or ""):lower()
    local db = Store()
    if cmd == "enable" then SR:SetDisabled(false); return end
    if cmd == "disable" then SR:SetDisabled(true); return end
    if db.disabled then Addon.Print("Speedrun Timer is disabled. Untick Disable Speedrun Timer in settings or use /fc speedrun enable."); return end
    if cmd == "start" then
        if not SR:Start("manual") then Addon.Print("A run is already in progress.") end
    elseif cmd == "stop" then SR:Stop()
    elseif cmd == "reset" then SR:Reset()
    elseif cmd == "demo" then SR:Demo()
    elseif cmd == "preview" then SR:TogglePreview()
    elseif cmd == "lock" then db.locked = true; Changed(false); Addon.Print("Tracker locked.")
    elseif cmd == "unlock" then db.locked = false; Changed(false); Addon.Print("Tracker unlocked: drag it to move.")
    elseif cmd == "" or cmd == "toggle" then
        SR.manuallyHidden, SR.dismissedKey = nil, nil
        if db.visibility == "never" then db.visibility = db.lastVisibility or "instance"
        else db.lastVisibility = db.visibility; db.visibility = "never" end
        Changed(false)
    elseif cmd == "show" then
        if db.visibility == "never" then db.visibility = db.lastVisibility or "instance" end
        SR.manuallyHidden, SR.dismissedKey = nil, nil
        SR.showOnly, SR.preview = true, true; Changed(false)
        Addon.Print("Showing the tracker. /fc speedrun preview turns the preview off.")
    elseif cmd == "hide" then
        SR.showOnly, SR.preview = nil, false
        if db.visibility ~= "never" then db.lastVisibility = db.visibility end
        db.visibility = "never"; Changed(false)
    else
        Addon.Print("/fc speedrun  [enable | disable | start | stop | reset | demo | show | hide | preview | lock | unlock]")
    end
end
