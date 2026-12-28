local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ and Addon.DJ.SpellRanks) then return end
local FDJ = Addon.DJ
local SpellRanks = FDJ.SpellRanks
local L = FDJ.L

local Talents = {}
SpellRanks.Talents = Talents

local function say(text) FDJ.PrintAs("FojjiCore", text) end
local function classKey()
    local _, class = UnitClass("player")
    return class or "?"
end
local function store()
    if not FDJ.db then return nil end
    FDJ.db.talentTemplates = FDJ.db.talentTemplates or {}
    local s = FDJ.db.talentTemplates
    local old = FDJ.char and FDJ.char.talentTemplates
    if old then
        for class, list in pairs(old) do
            s[class] = s[class] or {}
            for _, tpl in ipairs(list) do
                local dupe = false
                for _, have in ipairs(s[class]) do if have.name == tpl.name then dupe = true break end end
                if not dupe then s[class][#s[class] + 1] = tpl end
            end
        end
        FDJ.char.talentTemplates = nil
    end
    return s
end

local function secret(v) return FDJ.Secret and FDJ.Secret(v) or false end

local function configID()
    if C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetCombatConfigIDForSpecGroup then
        local ok, group = pcall(C_SpecializationInfo.GetActiveSpecGroup)
        if ok and not secret(group) and group then
            local ok2, id = pcall(C_SpecializationInfo.GetCombatConfigIDForSpecGroup, group)
            if ok2 and not secret(id) and id then return id end
        end
    end
    -- some Forever clients only have C_ClassTalents
    if C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, id = pcall(C_ClassTalents.GetActiveConfigID)
        if ok and type(id) == "number" and not secret(id) then return id end
    end
end

function Talents.Available()
    return C_Traits and C_Traits.GetConfigInfo and C_Traits.GetTreeNodes and C_Traits.GetNodeInfo
        and C_Traits.PurchaseRank and C_Traits.CommitConfig and configID() ~= nil or false
end

local function tabName(t, class)
    local markers = FojjiCore and FojjiCore.SpecMarkers and FojjiCore.SpecMarkers[class or classKey()]
    if markers and markers[t] and markers[t][2] then return markers[t][2] end
    if (class and class ~= classKey()) or not GetTalentTabInfo then return "Tree " .. t end
    local r = { pcall(GetTalentTabInfo, t) }
    if not r[1] then return "Tree " .. t end
    if type(r[2]) == "number" then return tostring(r[3] or ("Tree " .. t)) end
    return tostring(r[2] or ("Tree " .. t))
end

local classes
function Talents.Classes()
    if classes then return classes end
    classes = {}
    local specFor = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfoForClassID) or GetSpecializationInfoForClassID
    local treeFor = C_ClassTalents and C_ClassTalents.GetTraitTreeForSpec
    if not (specFor and treeFor and GetClassInfo) then return classes end
    for id = 1, 11 do
        local name, file = GetClassInfo(id)
        local okS, spec = pcall(specFor, id, 1)
        local okT, tree = pcall(treeFor, okS and spec or 0)
        if name and file and okS and spec and okT and tree then
            classes[#classes + 1] = { file = file, id = id, name = name, tree = tree }
        end
    end
    table.sort(classes, function(a, b) return a.name < b.name end)
    return classes
end
local function treeOf(class)
    for _, c in ipairs(Talents.Classes()) do if c.file == class then return c.tree end end
end
function Talents.MyClass() return classKey() end

local nameCache = {}
local function nodeName(cfg, node)
    local entryID = node.activeEntry and node.activeEntry.entryID or (type(node.entryIDs) == "table" and node.entryIDs[1])
    if not entryID then return nil end
    local hit = nameCache[entryID]
    if hit then return hit[1], hit[2], hit[3], entryID end
    local okE, entry = pcall(C_Traits.GetEntryInfo, cfg, entryID)
    local defID = okE and type(entry) == "table" and entry.definitionID
    if secret(defID) or not defID then return nil end
    local okD, def = pcall(C_Traits.GetDefinitionInfo, defID)
    local spellID = okD and type(def) == "table" and def.spellID
    if secret(spellID) or not spellID then return nil end
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spellID)
    if name then nameCache[entryID] = { name, icon, spellID } end
    return name, icon, spellID, entryID
end

local function steps(values)
    local list, seen = {}, {}
    for _, v in ipairs(values) do if not seen[v] then seen[v] = true; list[#list + 1] = v end end
    table.sort(list)
    local gaps = {}
    for i = 2, #list do if list[i] - list[i - 1] > 0 then gaps[#gaps + 1] = list[i] - list[i - 1] end end
    table.sort(gaps)
    local mid = gaps[math.ceil(#gaps / 2)] or 0
    local big = {}
    for _, g in ipairs(gaps) do if g >= mid * 0.2 then big[#big + 1] = g end end
    local slack = (big[math.ceil(#big / 2)] or 0) * 0.4
    local map, step, last = {}, 0, nil
    for _, v in ipairs(list) do
        if not last or v - last > slack then step = step + 1 end
        map[v], last = step, v
    end
    return map, step
end

local function nodeRank(node)
    if secret(node.ranksPurchased) or secret(node.activeRank) or secret(node.currentRank) then return nil end
    return math.max(tonumber(node.ranksPurchased) or 0, tonumber(node.activeRank) or 0, tonumber(node.currentRank) or 0)
end

local function readTrees(class)
    local cfg = configID()
    if not cfg or not Talents.Available() then return nil end
    local mine = not class or class == classKey()
    local treeIDs
    if mine then
        local ok, config = pcall(C_Traits.GetConfigInfo, cfg)
        if not ok or type(config) ~= "table" or type(config.treeIDs) ~= "table" then return nil end
        treeIDs = config.treeIDs
    else
        local tree = treeOf(class)
        if not tree then return nil end
        treeIDs = { tree }
    end
    local nodes, ranksKnown = {}, true
    for _, treeID in ipairs(treeIDs) do
        local okT, ids = pcall(C_Traits.GetTreeNodes, treeID)
        for _, nodeID in ipairs(okT and type(ids) == "table" and ids or {}) do
            local okN, node = pcall(C_Traits.GetNodeInfo, cfg, nodeID)
            if okN and type(node) == "table" and node.ID and node.ID ~= 0 and type(node.posX) == "number" and not secret(node.posX) then
                local rank = nodeRank(node)
                if not rank then ranksKnown = false end
                if not mine or not rank then rank = 0 end
                local name, icon, spellID, entryID = nodeName(cfg, node)
                local need
                if C_Traits.GetConditionInfo and type(node.conditionIDs) == "table" then
                    for _, condID in ipairs(node.conditionIDs) do
                        local okC, cond = pcall(C_Traits.GetConditionInfo, cfg, condID)
                        local amount = okC and type(cond) == "table" and cond.spentAmountRequired
                        if type(amount) == "number" and not secret(amount) and amount > 0 then need = math.max(need or 0, amount) end
                    end
                end
                nodes[#nodes + 1] = { id = nodeID, x = node.posX, y = node.posY or 0, rank = rank, max = node.maxRanks or 1, need = need,
                    can = mine and node.canPurchaseRank and true or false, name = name or ("#" .. nodeID), icon = icon, treeID = treeID,
                    spell = spellID, entry = entryID,
                    edges = type(node.visibleEdges) == "table" and node.visibleEdges or nil }
            end
        end
    end
    if #nodes < 3 then return nil end
    local near = {}
    for i, a in ipairs(nodes) do
        local best
        for j, b in ipairs(nodes) do
            if i ~= j then
                local d = math.max(math.abs(a.x - b.x), math.abs(a.y - b.y))
                if not best or d < best then best = d end
            end
        end
        near[i] = best or 0
    end
    local sorted = {}
    for i, d in ipairs(near) do sorted[i] = d end
    table.sort(sorted)
    local usual = sorted[math.ceil(#sorted / 2)] or 0
    if usual > 0 then
        local kept = {}
        for i, n in ipairs(nodes) do if near[i] <= usual * 3 then kept[#kept + 1] = n end end
        if #kept >= 3 then nodes = kept end
    end
    local xs, seen = {}, {}
    for _, n in ipairs(nodes) do if not seen[n.x] then seen[n.x] = true; xs[#xs + 1] = n.x end end
    table.sort(xs)
    local cut1, cut2 = math.huge, math.huge
    if #xs >= 3 then
        local gaps = {}
        for i = 2, #xs do gaps[#gaps + 1] = { at = (xs[i - 1] + xs[i]) / 2, size = xs[i] - xs[i - 1] } end
        table.sort(gaps, function(a, b) return a.size > b.size end)
        cut1, cut2 = math.min(gaps[1].at, gaps[2].at), math.max(gaps[1].at, gaps[2].at)
        local function sizes(c1, c2)
            local a, b, c = 0, 0, 0
            for _, n in ipairs(nodes) do if n.x < c1 then a = a + 1 elseif n.x < c2 then b = b + 1 else c = c + 1 end end
            return math.min(a, b, c)
        end
        local floor, found = #nodes * 0.15, false
        for i = 1, math.min(#gaps, 6) do
            for j = i + 1, math.min(#gaps, 6) do
                local c1, c2 = math.min(gaps[i].at, gaps[j].at), math.max(gaps[i].at, gaps[j].at)
                if not found and sizes(c1, c2) >= floor then cut1, cut2, found = c1, c2, true end
            end
        end
    end
    class = mine and classKey() or class
    local out = { cfg = cfg, class = class, mine = mine, trees = {}, byID = {}, ranksKnown = ranksKnown }
    for t = 1, 3 do out.trees[t] = { name = tabName(t, class), points = 0, list = {} } end
    local ys, xsOf = {}, { {}, {}, {} }
    for _, n in ipairs(nodes) do
        n.tab = n.x < cut1 and 1 or (n.x < cut2 and 2 or 3)
        ys[#ys + 1] = n.y
        table.insert(xsOf[n.tab], n.x)
    end
    local tierOf, tiers = steps(ys)
    local colOf = {}
    for t = 1, 3 do colOf[t] = steps(xsOf[t]) end
    out.tiers = tiers
    for _, n in ipairs(nodes) do
        n.tier = tierOf[n.y] or 1
        n.row = n.tier
        n.col = colOf[n.tab][n.x] or 1
        local tree = out.trees[n.tab]
        tree.list[n.id] = n
        tree.points = tree.points + n.rank
        out.byID[n.id] = n
    end
    out.needs = {}
    for _, n in ipairs(nodes) do
        for _, e in ipairs(n.edges or {}) do
            local to = type(e) == "table" and e.targetNode
            local t = to and out.byID[to]
            if t then
                -- a talent always needs the one above it. Some trees list the link from the lower
                -- talent instead, so the direction is taken from the rows, not from the link.
                if t.row < n.row then out.needs[n.id] = t.id
                else out.needs[to] = n.id end
            end
        end
    end
    return out
end
Talents.Read = readTrees

function Talents.DebugNodes(class)
    local cfg = configID()
    local tree
    if class and class ~= classKey() then tree = treeOf(class) end
    if class ~= classKey() and not tree then FDJ.Print("no tree for " .. tostring(class)) return end
    local ids
    if tree then
        local ok, list = pcall(C_Traits.GetTreeNodes, tree)
        ids = ok and list or {}
    else
        local ok, config = pcall(C_Traits.GetConfigInfo, cfg)
        local okT, list = pcall(C_Traits.GetTreeNodes, ok and config and config.treeIDs and config.treeIDs[1])
        ids = okT and list or {}
    end
    local n, valid, xs, ys, hidden, samples = 0, 0, {}, {}, 0, {}
    for _, nodeID in ipairs(ids or {}) do
        n = n + 1
        local okN, node = pcall(C_Traits.GetNodeInfo, cfg, nodeID)
        if okN and type(node) == "table" and node.ID and node.ID ~= 0 then
            valid = valid + 1
            xs[tostring(node.posX)] = true
            ys[tostring(node.posY)] = true
            if node.isVisible == false then hidden = hidden + 1 end
            if #samples < 10 then samples[#samples + 1] = ("%s:%s,%s%s"):format(nodeID, tostring(node.posX), tostring(node.posY), node.isVisible == false and "h" or "") end
        end
    end
    local function count(t) local c = 0 for _ in pairs(t) do c = c + 1 end return c end
    FDJ.Print(("%s tree %s: %d nodes, %d with info, %d distinct x, %d distinct y, %d not visible"):format(tostring(class), tostring(tree or "mine"), n, valid, count(xs), count(ys), hidden))
    FDJ.Print(table.concat(samples, "  "))
    local d = readTrees(class)
    if not d then FDJ.Print("layout: nothing read") return end
    local per, maxc, rows, sample = { 0, 0, 0 }, 0, {}, {}
    for id, tal in pairs(d.byID) do
        per[tal.tab] = per[tal.tab] + 1
        maxc = math.max(maxc, tal.col or 0)
        rows[tal.tier or 0] = true
        if #sample < 8 then sample[#sample + 1] = ("%d:t%d r%s c%s"):format(id, tal.tab, tostring(tal.tier), tostring(tal.col)) end
    end
    FDJ.Print(("layout: trees %d/%d/%d, rows %d (%d used), widest column %d"):format(per[1], per[2], per[3], d.tiers or 0, count(rows), maxc))
    local needs = {}
    for _, tal in pairs(d.byID) do
        if tal.need and #needs < 12 then needs[#needs + 1] = ("%s=%d (t%d row%d)"):format(tal.name or "?", tal.need, tal.tab, tal.row or 0) end
    end
    FDJ.Print("needs from the game: " .. (#needs > 0 and table.concat(needs, ", ") or "none"))
    FDJ.Print(table.concat(sample, "  "))
end

local function unspent(data)
    if data and C_Traits.GetTreeCurrencyInfo then
        local ok, config = pcall(C_Traits.GetConfigInfo, data.cfg)
        local treeID = ok and type(config) == "table" and type(config.treeIDs) == "table" and config.treeIDs[1]
        if treeID then
            local okC, list = pcall(C_Traits.GetTreeCurrencyInfo, data.cfg, treeID, false)
            local c = okC and type(list) == "table" and list[1]
            if c and type(c.quantity) == "number" and not secret(c.quantity) then return c.quantity end
        end
    end
    -- The class API can have the point count before the tree is populated.
    -- A yes/no answer alone is insufficient to authorise a purchase.
    if C_ClassTalents and C_ClassTalents.HasUnspentTalentPoints then
        local ok, has, class, spec = pcall(C_ClassTalents.HasUnspentTalentPoints)
        if ok and not secret(has) and not secret(class) and not secret(spec) then
            if has == false then return 0 end
            if has == true and type(class) == "number" and type(spec) == "number" and class + spec > 0 then
                return class + spec
            end
        end
    end
    if UnitCharacterPoints then
        local n = UnitCharacterPoints("player")
        if type(n) == "number" and not secret(n) then return n end
    end
    return nil
end

local function summary(tpl, byID)
    -- A levelling order lists successive ranks. A saved build can instead
    -- contain just the final rank. Count each point once in either format.
    local counts, total, ranks = {}, 0, {}
    for _, p in ipairs(tpl.picks) do
        local node = byID and byID[p.id]
        local tab = node and node.tab or p.tab
        local before = ranks[p.id] or 0
        local rank = math.min(p.rank, node and node.max or p.rank)
        if rank > before and tab and (not byID or node) then
            counts[tab] = (counts[tab] or 0) + rank - before
            total = total + rank - before
            ranks[p.id] = rank
        end
    end
    return ("%d/%d/%d"):format(counts[1] or 0, counts[2] or 0, counts[3] or 0), total
end
Talents.Summary = summary

function Talents.List(class)
    local s = store()
    if not s then return {} end
    class = class or classKey()
    s[class] = s[class] or {}
    return s[class]
end

function Talents.Add(name, picks, class)
    class = class or classKey()
    local list = Talents.List(class)
    name = (name or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" then name = L.TAL_DEFAULT_NAME:format(#list + 1) end
    local tpl = { name = name:sub(1, 40), class = class, picks = picks }
    list[#list + 1] = tpl
    FDJ:Emit("FDJ_TALENTS")
    return tpl
end

function Talents.SaveCurrent(name)
    local data = readTrees()
    if not data then say(L.TAL_NO_API) return nil end
    local picks = {}
    for _, tal in pairs(data.byID) do
        if tal.rank > 0 then picks[#picks + 1] = { id = tal.id, rank = tal.rank, tab = tal.tab, tier = tal.row or tal.tier } end
    end
    if #picks == 0 then say(L.TAL_NOTHING) return nil end
    table.sort(picks, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.tab ~= b.tab then return a.tab < b.tab end
        return a.id < b.id
    end)
    return Talents.Add(name, picks)
end

local pendingLevel
function Talents.Delete(tpl)
    local list = Talents.List(tpl.class)
    for i, t in ipairs(list) do
        if t == tpl then table.remove(list, i) break end
    end
    -- a deleted plan can't be followed any more (the follow is stored by name)
    if FDJ.char and FDJ.char.talentFollow == tpl.name and (not tpl.class or tpl.class == classKey()) then
        pendingLevel = nil
        FDJ.char.talentFollow, FDJ.char.talentFollowConfig = nil, nil
    end
    FDJ:Emit("FDJ_TALENTS")
end

local busy = false
-- nil means the client cannot answer yet. Never treat it as a clean build.
local function staged(cfg)
    if C_Traits.ConfigHasStagedChanges then
        local ok, edited = pcall(C_Traits.ConfigHasStagedChanges, cfg)
        if ok and not secret(edited) and type(edited) == "boolean" then return edited end
    elseif C_Traits.GetStagedChanges then
        -- No return values means no purchases, refunds or selections pending.
        local ok, buys, refunds, swaps = pcall(C_Traits.GetStagedChanges, cfg)
        if ok and not secret(buys) and not secret(refunds) and not secret(swaps) then
            return buys ~= nil or refunds ~= nil or swaps ~= nil
        end
    end
end

-- Layout hides non-grid nodes. Spending must compare actual invested ranks
-- and must not skip the next pick because a coordinate hasn't loaded.
local function levelNodes(cfg)
    local ok, info = pcall(C_Traits.GetConfigInfo, cfg)
    if not ok or type(info) ~= "table" or type(info.treeIDs) ~= "table" then return end
    local byID = {}
    for _, tree in ipairs(info.treeIDs) do
        local got, ids = pcall(C_Traits.GetTreeNodes, tree)
        if not got or type(ids) ~= "table" or not ids[1] then return end
        for _, id in ipairs(ids) do
            local valid, node = pcall(C_Traits.GetNodeInfo, cfg, id)
            if not valid then return end
            -- GetTreeNodes also lists nodes outside the active spec. Their
            -- details can be nil. Every invested and planned ID is checked below.
            if type(node) == "table" and node.ID and node.ID ~= 0 then
                local rank = nodeRank(node)
                if not rank then return end
                byID[id] = { id = id, rank = rank, max = node.maxRanks or 1,
                    can = not secret(node.canPurchaseRank) and node.canPurchaseRank, raw = node }
            end
        end
    end
    if next(byID) then return { cfg = cfg, byID = byID } end
end

local function spend(tpl, limit, job)
    local quiet = job ~= nil
    if busy or (tpl.class and tpl.class ~= classKey()) then return end
    if InCombatLockdown() then if not quiet then say(L.TAL_COMBAT) end return end
    if not Talents.Available() then say(L.TAL_NO_API) return end
    local data
    if job then
        if C_Traits.CanEditConfig then
            local ok, can = pcall(C_Traits.CanEditConfig, job.cfg)
            if not ok or secret(can) or can ~= true then return "waiting" end
        end
        data = levelNodes(job.cfg)
        if not data then return "waiting" end
    else
        data = readTrees()
        if not data then say(L.TAL_NO_API) return end
    end
    local left = unspent(data)
    if tpl.cfg and tpl.cfg ~= data.cfg then return end
    if (quiet or C_Traits.ConfigHasStagedChanges or C_Traits.GetStagedChanges) and staged(data.cfg) ~= false then
        if not quiet then say("Apply or undo your talent changes first.") end
        return
    end
    if job then
        if configID() ~= job.cfg or left ~= job.owed then return end
        -- Every previously invested point must still be in the same talent.
        for id, rank in pairs(job.ranks) do
            if not data.byID[id] then return "waiting" end
            if data.byID[id].rank ~= rank then return end
        end
        for id, tal in pairs(data.byID) do
            if tal.rank > 0 and not job.ranks[id] then return end
        end
    end
    if left and left <= 0 then if not quiet then say(L.TAL_NO_POINTS) end return end
    local bought, names = 0, {}
    while bought < limit do
        if left and left <= 0 then break end
        local pick
        for _, p in ipairs(tpl.picks) do
            local tal = data.byID[p.id]
            if job and not tal then return "waiting" end
            if tal and tal.rank < p.rank then
                if job and not tal.can and C_Traits.CanPurchaseRank then
                    local ids = tal.raw.entryIDs
                    if ids and #ids == 1 then
                        local ok, can = pcall(C_Traits.CanPurchaseRank, data.cfg, tal.id, ids[1])
                        tal.can = ok and not secret(can) and can == true
                    end
                end
                if tal.can then pick = tal break end
                -- Currency can arrive before the next node becomes purchasable.
                -- Preserve the plan's order. Never retry a purchase attempt.
                if job then return "waiting" end
            end
        end
        if not pick then break end
        if job then pick.name = nodeName(data.cfg, pick.raw) or ("#" .. pick.id) end
        local ok, done = pcall(C_Traits.PurchaseRank, data.cfg, pick.id)
        if not ok or secret(done) or done ~= true then
            if job then say(L.TAL_STUCK:format(pick.name)) end
            break
        end
        bought = bought + 1
        if job then job.bought = pick.id end
        names[#names + 1] = ("%s %d/%d"):format(pick.name, pick.rank + 1, pick.max)
        if job or bought == limit then break end
        for _, p in ipairs(tpl.picks) do
            local tal = data.byID[p.id]
            local okN, node = pcall(C_Traits.GetNodeInfo, data.cfg, p.id)
            if tal and okN and type(node) == "table" then
                tal.rank = nodeRank(node) or tal.rank
                tal.can = node.canPurchaseRank and true or false
            end
        end
        left = unspent(data)
    end
    if bought == 0 then
        -- builds saved before a talent update can point at talents that are gone
        local gone = 0
        for _, p in ipairs(tpl.picks) do if not data.byID[p.id] then gone = gone + 1 end end
        if gone > 0 and left and left > 0 then
            if not quiet or not tpl.warnedGone then
                tpl.warnedGone = true
                say(L.TAL_GONE:format(tpl.name, gone))
            end
        elseif not quiet then
            say(L.TAL_DONE:format(tpl.name))
        end
        return
    end
    busy = true
    local okC, committed = pcall(C_Traits.CommitConfig, data.cfg)
    C_Timer.After(2, function() busy = false end)
    if not okC or committed == false then
        -- don't leave the purchases staged: they'd look learned without being learned
        if C_Traits.RollbackConfig then pcall(C_Traits.RollbackConfig, data.cfg) end
        say(L.TAL_STUCK:format(names[#names]))
        return
    end
    say(L.TAL_APPLIED:format(bought, tpl.name) .. "  " .. FDJ.Paint("dim", table.concat(names, ", ")) .. (job and "  ·  Auto-spend on level-up  /fc talents" or ""))
    FDJ:Emit("FDJ_TALENTS")
    if job then
        job.ranks[job.bought] = (job.ranks[job.bought] or 0) + 1
        return "spent"
    end
end

-- A manual purchase cannot exceed the number shown on the Learn button.
function Talents.Apply(tpl, count)
    pendingLevel = nil
    if type(count) ~= "number" or count < 1 or count > 80 or count % 1 ~= 0 then return end
    spend(tpl, count)
end

function Talents.Export(tpl)
    local parts = {}
    for _, p in ipairs(tpl.picks) do parts[#parts + 1] = ("%d.%d.%d.%d"):format(p.id, p.rank, p.tab or 1, p.tier or 1) end
    return ("FCT2~%s~%s~%s"):format(tpl.class, tpl.name:gsub("~", "-"), table.concat(parts, ","))
end

function Talents.Import(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local class, name, body = text:match("^FCT2~(%u+)~([^~]*)~([%d%.,]+)$")
    if not class then say(L.TAL_BAD_IMPORT) return nil end
    if not treeOf(class) then say(L.TAL_BAD_IMPORT) return nil end
    local picks = {}
    for a, b, c, d in body:gmatch("(%d+)%.(%d+)%.(%d+)%.(%d+)") do
        picks[#picks + 1] = { id = tonumber(a), rank = tonumber(b), tab = tonumber(c), tier = tonumber(d) }
    end
    if #picks == 0 then say(L.TAL_BAD_IMPORT) return nil end
    return Talents.Add(name, picks, class)
end

function Talents.LiveRank(nodeID)
    local cfg = configID()
    if not cfg then return nil end
    local ok, node = pcall(C_Traits.GetNodeInfo, cfg, nodeID)
    if not ok or type(node) ~= "table" then return nil end
    return nodeRank(node)
end

function Talents.Following()
    local name = FDJ.char and FDJ.char.talentFollow
    if not name or (FDJ.opt and FDJ.opt.talentTemplates == false) then return nil end
    if not FDJ.char.talentFollowConfig or FDJ.char.talentFollowConfig ~= configID() then return nil end
    local match
    for _, tpl in ipairs(Talents.List(classKey())) do
        if tpl.name == name then
            if match then return nil end
            match = tpl
        end
    end
    return match
end
-- how many points of the followed plan aren't learned yet (nil when nothing is followed)
local leftCache, leftAt, leftTpl
function Talents.FollowLeft()
    local now = GetTime()
    local tpl0 = Talents.Following()
    if leftAt and now - leftAt < 1 and leftTpl == tpl0 then return leftCache, leftTpl end
    leftAt, leftTpl = now, tpl0
    leftCache = Talents._followLeft()
    return leftCache, leftTpl
end
FDJ:On("FDJ_TALENTS", function() leftAt = nil end)
FDJ:On("TRAIT_CONFIG_UPDATED", function() leftAt = nil end)
function Talents._followLeft()
    local tpl = Talents.Following()
    if not tpl or not Talents.Available() then return nil end
    local data = readTrees()
    if not data then return nil end
    local want = {}
    for _, p in ipairs(tpl.picks or {}) do
        if data.byID[p.id] then want[p.id] = math.max(want[p.id] or 0, p.rank) end
    end
    local left = 0
    for id, r in pairs(want) do left = left + math.max(0, r - (data.byID[id].rank or 0)) end
    return left
end
local lastLevel, previous
local function playerLevel()
    local n = UnitLevel and UnitLevel("player")
    if type(n) == "number" and not secret(n) and n > 0 then return n end
end

-- Legacy characters can have extra talent points. Remember the committed
-- build with no spare points, before a level-up can grant a new one.
local function rememberBuild()
    if pendingLevel or FDJ.off or not FDJ.char or not FDJ.char.talentFollow then return end
    local level, cfg = playerLevel(), configID()
    if not level or not cfg or not Talents.Available() then return "waiting" end
    if lastLevel and level ~= lastLevel then return "waiting" end
    local tpl = Talents.Following()
    if not tpl then return end
    if staged(cfg) ~= false then return "waiting" end
    local saved = { char = FDJ.char, cfg = cfg, level = level, ranks = {}, tpl = tpl, picks = tpl.picks }
    local left = unspent(saved)
    if not left then return "waiting" end
    if left ~= 0 then
        -- Currency can arrive just before PLAYER_LEVEL_UP. Don't carry
        -- a single banked point forward to a later level.
        if left ~= 1 then previous = nil
        elseif previous and not previous.creditAt then previous.creditAt = GetTime() end
        return
    end
    local data = levelNodes(cfg)
    if not data then return "waiting" end
    for id, tal in pairs(data.byID) do
        if tal.rank > 0 then saved.ranks[id] = tal.rank end
    end
    lastLevel, previous = level, saved
end

-- Character data can arrive after the initial world event, or after the last
-- update from a manual commit. Retry only incomplete reads, for a short time.
local queueBuild, retries = nil, 0
local function retryBuild()
    if retries > 0 and not pendingLevel then queueBuild() end
end
queueBuild = FDJ.BackgroundScan("talentFollowRanks", 0.25, 0.25, function()
    if rememberBuild() == "waiting" and retries < 4 then
        retries = retries + 1
        C_Timer.After(0.5 * retries, retryBuild)
    else
        retries = 0
    end
end)
local function refreshBuild()
    if not pendingLevel and FDJ.char and FDJ.char.talentFollow then
        retries = 0
        queueBuild()
    end
end

function Talents.Follow(tpl)
    local char = FDJ.char
    if not char then return end
    pendingLevel = nil
    local cfg = tpl and configID()
    if tpl then
        if not cfg or not Talents.Available() then say(L.TAL_NO_API) return end
        local saved
        for _, t in ipairs(Talents.List(classKey())) do
            if t.name == tpl.name then
                if saved then say("Two plans have this name. Rename one before enabling auto-spend.") return end
                saved = t
            end
        end
        if saved ~= tpl or not tpl.picks or not tpl.picks[1] then return end
        lastLevel = playerLevel()
    end
    char.talentFollow = tpl and tpl.name or nil
    char.talentFollowConfig = cfg
    previous = nil
    FDJ:Emit("FDJ_TALENTS")
    if tpl then
        local left = unspent({ cfg = cfg }) or 0
        say(Addon.Tr("Auto-spend on level-up enabled for %s."):format(tpl.name) .. (left > 0 and "  " .. Addon.Tr(left == 1 and "Spend your spare point first." or "Spend your %d spare points first."):format(left) or ""))
    end
end

local function cancelLevel()
    pendingLevel = nil
    refreshBuild()
end
FDJ:On("FDJ_TALENTS", cancelLevel)
FDJ:On("TRAINER_SHOW", cancelLevel)
local function specChanged()
    pendingLevel, previous = nil, nil
    refreshBuild()
end
FDJ:On("ACTIVE_TALENT_GROUP_CHANGED", specChanged)
FDJ:On("ACTIVE_COMBAT_CONFIG_CHANGED", function(cfg)
    local saved = pendingLevel or previous
    if not saved or secret(cfg) or (cfg or configID()) ~= saved.cfg then specChanged() end
end)
FDJ:On("PLAYER_LEAVING_WORLD", function() pendingLevel, lastLevel, previous = nil, nil, nil end)
FDJ:On("PLAYER_ENTERING_WORLD", function()
    pendingLevel, lastLevel, previous = nil, playerLevel(), nil
    -- A name saved without a spec cannot authorise purchases in the current tree.
    local char = FDJ.char
    if char and char.talentFollow and not char.talentFollowConfig then Talents.Follow(nil) end
    refreshBuild()
end)
FDJ:On("CONFIRM_TALENT_WIPE", function()
    pendingLevel = nil
    if FDJ.char and FDJ.char.talentFollow then
        Talents.Follow(nil)
        say("Auto-spend off. Your talent plan is still saved.")
    end
end)
local function checkRefund()
    local job = pendingLevel
    if not job then refreshBuild() return end
    if busy then return end
    local cfg = configID()
    if GetTime() > job.expires or (cfg and cfg ~= job.cfg) or staged(job.cfg) == true then cancelLevel() return end
    local left = unspent(job)
    if left and left > job.owed then cancelLevel() end
end
FDJ:On("TRAIT_CONFIG_UPDATED", checkRefund)
FDJ:On("CHARACTER_POINTS_CHANGED", checkRefund)
FDJ:On("TRAIT_TREE_CURRENCY_INFO_UPDATED", checkRefund)
FDJ:On("PLAYER_TALENT_UPDATE", checkRefund)
FDJ:On("TRAIT_NODE_CHANGED", function() if pendingLevel then checkRefund() end end)

-- Only PLAYER_LEVEL_UP creates a request. The server can update the level and
-- the point separately, and a killing blow often leaves us in combat.
local LEVEL_WAIT, FIGHT_WAIT = 15, 1800
local function skipped(tpl)
    local name = tpl.name
    C_Timer.After(3, function()
        local now = Talents.Following()
        if FDJ.off or pendingLevel or busy or not now or now.name ~= name then return end
        local cfg = configID()
        local left = cfg and unspent({ cfg = cfg }) or 0
        if left > 0 then
            say(Addon.Tr(left == 1 and "Auto-spend skipped: %d unspent point. Spend it to resume.  /fc talents" or "Auto-spend skipped: %d unspent points. Spend them to resume.  /fc talents"):format(left))
        end
    end)
end
local function checkLevel(job)
    if pendingLevel ~= job then return end
    if busy then C_Timer.After(0.5, function() checkLevel(job) end) return end
    pendingLevel = nil
    if FDJ.off or FDJ.char ~= job.char or GetTime() > job.expires then return end
    if job.tpl.picks ~= job.picks or FDJ.char.talentFollow ~= job.tpl.name or FDJ.char.talentFollowConfig ~= job.cfg then return end
    if InCombatLockdown() then
        job.inCombat, job.expires = true, job.combatLimit
        pendingLevel = job
        return
    end
    local cfg, level = configID(), playerLevel()
    if cfg and cfg ~= job.cfg then return end
    local left, edits
    if cfg and Talents.Available() then
        if Talents.Following() ~= job.tpl then return end
        edits = staged(cfg)
        if edits == true then return end
        left = unspent(job)
    end
    if left and left > job.owed then skipped(job.tpl) return end
    if level == job.level and left == job.owed and edits == false then
        local result = spend(job.tpl, 1, job)
        if result == "spent" then
            if job.owed > 1 then
                job.owed, job.expires = job.owed - 1, GetTime() + LEVEL_WAIT
                pendingLevel = job
                C_Timer.After(0.5, function() checkLevel(job) end)
            else
                previous = { char = job.char, cfg = job.cfg, level = job.level, ranks = job.ranks, tpl = job.tpl, picks = job.picks }
            end
        end
        if result ~= "waiting" then return end
    end
    if (not level or level <= job.level) and GetTime() + 0.5 <= job.expires then
        pendingLevel = job
        C_Timer.After(0.5, function() checkLevel(job) end)
    elseif left == 0 then
        -- The player may have spent the point while we waited.
        refreshBuild()
    elseif left and left > 0 and level == job.level then
        say(Addon.Tr("Couldn’t learn the next talent in %s. Check the plan with /fc talents."):format(job.tpl.name))
    end
end

FDJ:On("PLAYER_REGEN_ENABLED", function()
    local job = pendingLevel
    if not (job and job.inCombat) then return end
    job.inCombat = nil
    job.expires = math.min(job.combatLimit, GetTime() + LEVEL_WAIT)
    C_Timer.After(0.5, function() checkLevel(job) end)
end)

FDJ:On("PLAYER_LEVEL_UP", function(level)
    if secret(level) then return end
    level = tonumber(level)
    if not level or level % 1 ~= 0 then return end
    local before = lastLevel
    if before and level <= before then return end
    local now, open = GetTime(), pendingLevel
    if open and before and level == before + 1 and open.level == before and open.char == FDJ.char then
        lastLevel, open.level, open.owed = level, level, open.owed + 1
        open.combatLimit = now + FIGHT_WAIT
        open.expires = open.inCombat and open.combatLimit or now + LEVEL_WAIT
        return
    end
    -- If the player enabled following just before levelling, the deferred
    -- scan might still be queued. Only the old level and zero points qualify.
    if not previous and before and level == before + 1 and not InCombatLockdown() then rememberBuild() end
    local saved = previous
    pendingLevel, previous = nil, nil
    if not before or level ~= before + 1 then lastLevel = playerLevel(); refreshBuild() return end
    lastLevel = level
    if FDJ.off then return end
    if not saved or saved.char ~= FDJ.char or saved.level ~= before then
        local follow = Talents.Following()
        if follow then skipped(follow) end
        refreshBuild()
        return
    end
    if saved.creditAt and now - saved.creditAt > 1 then skipped(saved.tpl) return end
    if level < 10 and not next(saved.ranks) then refreshBuild() return end
    local tpl, cfg = saved.tpl, saved.cfg
    if FDJ.char.talentFollow ~= tpl.name or FDJ.char.talentFollowConfig ~= cfg or tpl.picks ~= saved.picks then return end
    if FDJ.opt and FDJ.opt.talentTemplates == false then return end
    local active = configID()
    if (active and active ~= cfg) or (not busy and staged(cfg) == true) then return end
    local job = { char = FDJ.char, cfg = cfg, tpl = tpl, picks = tpl.picks, level = level, ranks = saved.ranks, owed = 1,
        expires = now + LEVEL_WAIT, combatLimit = now + FIGHT_WAIT }
    pendingLevel = job
    C_Timer.After(1, function() checkLevel(job) end)
end)
