local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end

local R = {}
Addon.Recipes = R

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function idOf(link)
    if type(link) ~= "string" or secret(link) then return nil end
    return tonumber(link:match("item:(%d+)"))
end
-- the spell behind a recipe, from its link (used to match it to the recipe list)
local function spellOf(link)
    if type(link) ~= "string" or secret(link) then return nil end
    return tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
end

-- Forever lets characters share a first name, so name-realm alone can mix two characters up.
-- The end of the character's GUID is unique to it and never changes.
local function legacyKey()
    return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end
local function charKey()
    local guid = UnitGUID and UnitGUID("player")
    local id = type(guid) == "string" and not secret(guid) and guid:match("([^%-]+)$")
    if not id then return nil end
    return legacyKey() .. "-" .. id
end
R.CharKey = charKey

local scratch = {}
function R.Store()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.professions = FojjiCoreDB.professions or {}
    local k = charKey()
    -- before the GUID is known, hand back an empty table rather than someone else's data
    if not k then return scratch end
    FojjiCoreDB.professions[k] = FojjiCoreDB.professions[k] or {}
    return FojjiCoreDB.professions[k]
end

-- data saved before the GUID was used sits under name-realm, which characters sharing a first
-- name also share. It's only taken over by a character whose skills match it: every profession
-- in it is one this character has, at or above the saved skill.
local function claimLegacy(have)
    local all = FojjiCoreDB and FojjiCoreDB.professions
    local k = charKey()
    local old = all and all[legacyKey()]
    if not (k and type(old) == "table" and next(old)) then return end
    if all[k] and next(all[k]) then return end
    for prof, e in pairs(old) do
        local cur = have[prof]
        if not cur then return end
        if type(e) == "table" and type(e.rank) == "number" and type(cur) == "number" and cur < e.rank then return end
    end
    all[k] = old
    all[legacyKey()] = nil
end

function R.Known()
    local list = {}
    for name in pairs(R.Store()) do list[#list + 1] = name end
    table.sort(list)
    return list
end

function R.Get(prof) return R.Store()[prof] end

-- who each saved character is, kept apart from the recipe store (whose keys are professions)
function R.NoteMe()
    local k = charKey()
    if not k then return end
    FojjiCoreDB.profChars = FojjiCoreDB.profChars or {}
    local e = FojjiCoreDB.profChars[k] or {}
    local who = Addon.FullName and Addon.FullName("player") or UnitName("player")
    if type(who) == "string" and not secret(who) and who ~= "" then e.who = who end
    local _, class = UnitClass("player")
    if type(class) == "string" and not secret(class) then e.class = class end
    FojjiCoreDB.profChars[k] = e
end
function R.ClassText(name, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return name end
    return ("|cff%02x%02x%02x%s|r"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5), name)
end
function R.CharInfo(key)
    local e = FojjiCoreDB and FojjiCoreDB.profChars and FojjiCoreDB.profChars[key]
    local who = e and e.who or (type(key) == "string" and key:match("^([^%-]+)")) or "?"
    return who, e and e.class
end

-- every character with saved recipes: { key, name, class, me }, yours first
function R.Chars()
    local all = FojjiCoreDB and FojjiCoreDB.professions or {}
    local me, out = charKey(), {}
    local named = FojjiCoreDB and FojjiCoreDB.profChars or {}
    for k, v in pairs(all) do
        local has = false
        if type(v) == "table" then
            for _, e in pairs(v) do if type(e) == "table" and type(e.list) == "table" and #e.list > 0 then has = true break end end
        end
        -- a key from before full names were kept only shows once that character has logged in again
        local known = k == me or named[k] or (k:match("^([^%-]+)") or ""):find(" ")
        if has and known and k:find("%-%x+$") then
            local who, class = R.CharInfo(k)
            out[#out + 1] = { key = k, name = who, class = class, me = k == me }
        end
    end
    -- The realm's name is part of the key, and WoW Forever has renamed its realms: a character saved
    -- again under the new name is still listed under the old one. The same character (same name and
    -- id) is shown once: as it is saved under the realm's name now, else as it was read last.
    local realm = GetRealmName and GetRealmName() or ""
    local best = {}
    for _, c in ipairs(out) do
        local name, r, id = c.key:match("^([^%-]+)%-(.*)%-(%x+)$")
        c.twin = name and (name .. "#" .. id) or c.key
        c.current = c.me or r == realm
        c.read = 0
        for _, e in pairs(all[c.key]) do
            if type(e) == "table" and type(e.t) == "number" and e.t > c.read then c.read = e.t end
        end
        local b = best[c.twin]
        if not b or (c.current and not b.current) or (c.current == b.current and c.read > b.read) then best[c.twin] = c end
    end
    for i = #out, 1, -1 do
        if best[out[i].twin] ~= out[i] then table.remove(out, i) end
    end
    table.sort(out, function(a, b)
        if a.me ~= b.me then return a.me end
        return a.name < b.name
    end)
    return out
end
function R.StoreOf(key)
    if not key or key == charKey() then return R.Store() end
    local all = FojjiCoreDB and FojjiCoreDB.professions
    return all and type(all[key]) == "table" and all[key] or {}
end

local listeners = {}
function R.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed(prof) for _, fn in ipairs(listeners) do pcall(fn, prof) end end

local function incomplete(reagents)
    if #reagents == 0 then return true end
    for i = 2, #reagents do
        for j = 1, i - 1 do
            if reagents[i][1] == reagents[j][1] then return true end
        end
    end
end

local function readModern()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic) then return nil end
    local info = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
    local prof = info and info.professionName
    if type(prof) ~= "string" or prof == "" then return nil end
    local list = {}
    local complete = true
    for _, recipeID in ipairs(T.GetAllRecipeIDs() or {}) do
        local ri = T.GetRecipeInfo and T.GetRecipeInfo(recipeID)
        if not ri then
            -- A listed recipe without its details is still loading.
            complete = false
        elseif ri.learned and not ri.isDummyRecipe then
            local sch = T.GetRecipeSchematic(recipeID, false)
            if sch then
                local reagents, unresolved = {}, false
                local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    if not basic or slot.reagentType == basic then
                        local id = slot.reagents and slot.reagents[1] and slot.reagents[1].itemID
                        local count = slot.quantityRequired
                        if type(id) == "number" and id > 0 and type(count) == "number" and count > 0 then
                            reagents[#reagents + 1] = { id, count }
                        else unresolved = true end
                    end
                end
                local lo, hi = sch.quantityMin, sch.quantityMax
                list[#list + 1] = { name = ri.name, item = sch.outputItemID, spell = recipeID, made = ((lo or hi or 1) + (hi or lo or 1)) / 2,
                    reagents = reagents, icon = ri.icon, color = ri.relativeDifficulty, unresolved = unresolved or incomplete(reagents) }
            else
                -- a learned recipe the game hasn't sent yet: keep what was saved for it
                complete = false
            end
        end
    end
    local rank, max
    if T.GetProfessionInfoBySkillLineID and info.professionID then
        local pi = T.GetProfessionInfoBySkillLineID(info.professionID)
        rank, max = pi and pi.skillLevel, pi and pi.maxSkillLevel
    end
    return prof, list, rank, max, complete
end

local DIFF = { optimal = "orange", medium = "yellow", easy = "green", trivial = "grey" }

local function checked(name)
    local b = _G[name]
    return b and b.GetChecked and b:GetChecked() and true or false
end
local function typed(name)
    local b = _G[name]
    local t = b and b.GetText and b:GetText()
    return type(t) == "string" and t ~= "" and t ~= (_G.SEARCH or "Search")
end
local function filtersOff(subFilter, slotFilter, checks, boxes)
    for _, n in ipairs(checks) do if checked(n) then return false end end
    for _, n in ipairs(boxes) do if typed(n) then return false end end
    if subFilter then local ok, all = pcall(subFilter, 0) if ok and all == false then return false end end
    if slotFilter then local ok, all = pcall(slotFilter, 0) if ok and all == false then return false end end
    return true
end

local function readTradeSkill()
    if not (GetTradeSkillLine and GetNumTradeSkills and GetTradeSkillInfo) then return nil end
    local prof, rank, max = GetTradeSkillLine()
    if type(prof) ~= "string" or prof == "" or prof == "UNKNOWN" then return nil end
    local list = {}
    local complete = filtersOff(_G.GetTradeSkillSubClassFilter, _G.GetTradeSkillInvSlotFilter,
        { "TradeSkillFrameAvailableFilterCheckButton" }, { "TradeSkillFrameEditBox", "TradeSkillFrameSearchBox" })
    for i = 1, GetNumTradeSkills() or 0 do
        local name, kind, _, expanded = GetTradeSkillInfo(i)
        if (kind == "header" or kind == "subheader") and expanded == false then complete = false end
        if name and kind ~= "header" and kind ~= "subheader" then
            local reagents, unresolved = {}, false
            for r = 1, GetTradeSkillNumReagents(i) or 0 do
                local _, _, count = GetTradeSkillReagentInfo(i, r)
                local id = idOf(GetTradeSkillReagentItemLink(i, r))
                if id and type(count) == "number" and count > 0 then reagents[#reagents + 1] = { id, count } else unresolved = true end
            end
            local lo, hi = GetTradeSkillNumMade(i)
            list[#list + 1] = { name = name, item = idOf(GetTradeSkillItemLink(i)), spell = spellOf(GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)), made = ((lo or hi or 1) + (hi or lo or 1)) / 2,
                reagents = reagents, icon = GetTradeSkillIcon and GetTradeSkillIcon(i), color = DIFF[kind], unresolved = unresolved or incomplete(reagents) }
        end
    end
    return prof, list, rank, max, complete
end

local function readCraft()
    if not (GetNumCrafts and GetCraftInfo) then return nil end
    local prof, rank, max
    if GetCraftDisplaySkillLine then prof, rank, max = GetCraftDisplaySkillLine() end
    if (type(prof) ~= "string" or prof == "") and GetCraftName then prof = GetCraftName() end
    if type(prof) ~= "string" or prof == "" then return nil end
    local list = {}
    local complete = filtersOff(nil, nil, { "CraftFrameAvailableFilterCheckButton" }, { "CraftFrameSearchBox" })
    for i = 1, GetNumCrafts() or 0 do
        local name, _, kind, _, expanded = GetCraftInfo(i)
        if kind == "header" and expanded == false then complete = false end
        if name and kind ~= "header" then
            local reagents, unresolved = {}, false
            for r = 1, (GetCraftNumReagents and GetCraftNumReagents(i)) or 0 do
                local _, _, count = GetCraftReagentInfo(i, r)
                local id = idOf(GetCraftReagentItemLink and GetCraftReagentItemLink(i, r))
                if id and type(count) == "number" and count > 0 then reagents[#reagents + 1] = { id, count } else unresolved = true end
            end
            local link = GetCraftItemLink and GetCraftItemLink(i)
            list[#list + 1] = { name = name, item = idOf(link), spell = spellOf(link) or spellOf(GetCraftRecipeLink and GetCraftRecipeLink(i)), made = 1,
                reagents = reagents, icon = GetCraftIcon and GetCraftIcon(i), color = DIFF[kind], unresolved = unresolved or incomplete(reagents) }
        end
    end
    return prof, list, rank, max, complete
end

local function foreign()
    local T = C_TradeSkillUI
    local function yes(fn) if not fn then return false end local ok, v = pcall(fn) return ok and v and true or false end
    if T and (yes(T.IsTradeSkillLinked) or yes(T.IsTradeSkillGuild) or yes(T.IsNPCCrafting)) then return true end
    return yes(_G.IsTradeSkillLinked) or yes(_G.IsTradeSkillGuild)
end

-- Crafting and moving materials can both fire trade-skill updates without
-- changing the recipes. Keep the previous list and its derived caches then.
local function sameRecipes(before, list)
    if not before or #before ~= #list then return false end
    for i, e in ipairs(list) do
        local old = before[i]
        if not old or old.name ~= e.name or old.spell ~= e.spell or old.item ~= e.item
            or old.made ~= e.made or old.icon ~= e.icon or old.color ~= e.color
            or old.unresolved ~= e.unresolved then return false end
        local a, b = old.reagents, e.reagents
        if a ~= b then
            if not (a and b) or #a ~= #b then return false end
            for j, pair in ipairs(b) do
                if not a[j] or a[j][1] ~= pair[1] or a[j][2] ~= pair[2] then return false end
            end
        end
    end
    return true
end
local function save(prof, list, rank, max, complete)
    if not prof or not list or #list == 0 then return end
    local store = R.Store()
    local old = store[prof]
    if old and old.list then
        -- a recipe whose materials didn't all arrive keeps the last full read of it
        local before
        for i, e in ipairs(list) do
            if e.unresolved then
                if not before then
                    before = {}
                    for _, prev in ipairs(old.list) do
                        if prev.name and not prev.unresolved then before[prev.spell or prev.name] = prev end
                    end
                end
                local prev = before[e.spell or e.name]
                if prev then list[i] = prev end
            end
        end
    end
    if old and old.list and not complete then
        local seen = {}
        for _, e in ipairs(list) do seen[e.name or ""] = true end
        for _, e in ipairs(old.list) do
            if e.name and not seen[e.name] then list[#list + 1] = e seen[e.name] = true end
        end
    end
    if old and R.current == prof and old.rank == rank and old.max == max and sameRecipes(old.list, list) then
        old.t = time()
        return
    end
    store[prof] = { list = list, rank = rank, max = max, t = time() }
    R.current = prof
    changed(prof)
end

function R.ReadOpen(kind)
    if foreign() then return nil end
    local ok, prof, list, rank, max, complete
    if kind == "craft" then
        ok, prof, list, rank, max, complete = pcall(readCraft)
    else
        ok, prof, list, rank, max, complete = pcall(readModern)
        if not (ok and prof) then ok, prof, list, rank, max, complete = pcall(readTradeSkill) end
    end
    if ok and prof then save(prof, list, rank, max, complete) end
    return ok and prof or nil
end

-- every profession the character has, from both APIs. GetProfessions leaves gaps (no second
-- profession, no archaeology) so its slots are read by position, not until the first empty one.
local function addProfessions(names, ...)
    for i = 1, select("#", ...) do
        local idx = select(i, ...)
        local name = idx and GetProfessionInfo(idx)
        if type(name) == "string" and not secret(name) then names[name] = true end
    end
end
local function skillNames()
    local names = {}
    if GetProfessions and GetProfessionInfo then addProfessions(names, GetProfessions()) end
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() or 0 do
            local name, header, expanded, rank = GetSkillLineInfo(i)
            -- a collapsed section hides what's in it, so don't prune anything this time
            if header and not expanded then return nil end
            if type(name) == "string" and not header and not secret(name) then names[name] = type(rank) == "number" and rank or true end
        end
    end
    return next(names) and names or nil
end
function R.Prune()
    if not (FojjiCoreDB and type(FojjiCoreDB.professions) == "table") then return end
    local have = skillNames()
    if not have then return end
    claimLegacy(have)
    local me = charKey()
    if not me then return end
    -- the same character saved under an older name (the GUID tail is the same): fold it into this one
    local all = FojjiCoreDB.professions
    local tail = me:match("%-(%x+)$")
    local olds = {}
    for k in pairs(all) do
        if k ~= me and tail and k:sub(-#tail - 1) == "-" .. tail then olds[#olds + 1] = k end
    end
    for _, k in ipairs(olds) do
        local v = all[k]
        all[k] = nil
        if not (all[me] and next(all[me])) and type(v) == "table" then all[me] = v end
        if FojjiCoreDB.profChars then FojjiCoreDB.profChars[k] = nil end
    end
    local store, gone = R.Store(), false
    for prof in pairs(store) do
        if not have[prof] then store[prof] = nil gone = true end
    end
    if gone then changed() end
end
-- The realm's name is part of the key, and WoW Forever has changed what it calls its realms (it gives
-- addons no name at all now). R.Prune folds the character you're on; this does the same for the
-- others, once after login: a character saved twice (same name and same end of its GUID, under two
-- realm names) keeps one copy. That is the one under the realm's name now when it holds recipes,
-- else the one read last. A character saved once is never touched, and neither is the one you're on.
function R.TidyRealms()
    local all = FojjiCoreDB and FojjiCoreDB.professions
    if type(all) ~= "table" then return 0 end
    local realm = GetRealmName and GetRealmName()
    if type(realm) ~= "string" or secret(realm) then return 0 end
    local me, groups = charKey(), {}
    for k, v in pairs(all) do
        local name, r, tail
        if type(k) == "string" then name, r, tail = k:match("^([^%-]+)%-(.*)%-(%x+)$") end
        if name and type(v) == "table" then
            local read, filled = 0, false
            for _, e in pairs(v) do
                if type(e) == "table" then
                    if type(e.t) == "number" and e.t > read then read = e.t end
                    if type(e.list) == "table" and #e.list > 0 then filled = true end
                end
            end
            local id = name .. "#" .. tail
            groups[id] = groups[id] or {}
            table.insert(groups[id], { key = k, read = read, filled = filled, now = r == realm })
        end
    end
    local removed = 0
    for _, list in pairs(groups) do
        local mine = false
        for _, e in ipairs(list) do if e.key == me then mine = true end end
        if #list > 1 and not mine then
            local keep = list[1]
            for i = 2, #list do
                local e = list[i]
                local better
                if e.filled ~= keep.filled then better = e.filled
                elseif e.now ~= keep.now then better = e.now
                else better = e.read > keep.read end
                if better then keep = e end
            end
            local names = FojjiCoreDB.profChars
            for _, e in ipairs(list) do
                if e ~= keep then
                    all[e.key] = nil
                    if type(names) == "table" then
                        if names[e.key] and not names[keep.key] then names[keep.key] = names[e.key] end
                        names[e.key] = nil
                    end
                    removed = removed + 1
                end
            end
        end
    end
    return removed
end

local skills = CreateFrame("Frame")
skills:RegisterEvent("PLAYER_LOGIN")
pcall(skills.RegisterEvent, skills, "SKILL_LINES_CHANGED")
local tidied, queued, waiting
local function updateSkills()
    queued = nil
    if InCombatLockdown and InCombatLockdown() then
        waiting = true
        skills:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    pcall(R.Prune)
    pcall(R.NoteMe)
    if not tidied then
        tidied = true
        pcall(R.TidyRealms)
    end
end
skills:SetScript("OnEvent", function(self, event)
    if event == "PLAYER_REGEN_ENABLED" then
        waiting = nil
        self:UnregisterEvent(event)
    end
    if queued or waiting then return end
    queued = true
    C_Timer.After(2, updateSkills)
end)

local pending = {}
local f = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "CRAFT_SHOW", "CRAFT_UPDATE" }) do pcall(f.RegisterEvent, f, e) end
f:SetScript("OnEvent", function(_, event)
    local kind = (event == "CRAFT_SHOW" or event == "CRAFT_UPDATE") and "craft" or "trade"
    if pending[kind] then return end
    pending[kind] = true
    C_Timer.After(0.4, function()
        pending[kind] = nil
        R.ReadOpen(kind)
    end)
end)

local AH_CUT = 0.05

function R.Cost(recipe)
    local AH = Addon.Auctions
    local total, missing = 0, 0
    for _, r in ipairs(recipe.reagents or {}) do
        local v = AH and AH.Value(r[1])
        if v then total = total + v * r[2] else missing = missing + 1 end
    end
    -- some materials aren't known yet, so the cost (and any profit) isn't either
    if recipe.unresolved or not recipe.reagents or #recipe.reagents == 0 then missing = missing + 1 end
    return total, missing
end

-- the better of the auction house (after the cut) and a vendor; the second value says which
function R.Sells(recipe)
    local AH = Addon.Auctions
    if not (AH and recipe.item) then return nil end
    local count = recipe.made or 1
    local p = AH.Price(recipe.item)
    local ah = p and p * count * (1 - AH_CUT)
    local v = AH.VendorSell and AH.VendorSell(recipe.item)
    local vendor = v and v * count
    if vendor and (not ah or vendor >= ah) then return vendor, "vendor" end
    return ah, ah and "ah" or nil
end

function R.MaterialBatches(recipe)
    local PG = Addon.ProfGuide
    if not (PG and PG.Have) or recipe.unresolved or not recipe.reagents or #recipe.reagents == 0 then return end
    local batches, needs = nil, {}
    for _, pair in ipairs(recipe.reagents) do
        if not pair[1] or not pair[2] or pair[2] <= 0 then return end
        needs[pair[1]] = (needs[pair[1]] or 0) + pair[2]
    end
    for id, count in pairs(needs) do
        local n = math.floor(PG.Have(id) / count)
        if n == 0 then return 0 end
        batches = math.min(n, batches or n)
    end
    return batches
end

function R.CraftReturns(item, made, cost, net, via)
    if not item or not cost or cost <= 0 or not made or made <= 0 then return end
    local floor = math.ceil(cost * 100 / ((100 - AH_CUT * 100) * made))
    local rate = net and net / cost * 100
    local average, days
    if via == "ah" and Addon.Auctions and Addon.Auctions.Average then average, days = Addon.Auctions.Average(item) end
    local history = average and (days or 0) >= 2 and (average * made * (1 - AH_CUT) - cost) or nil
    return rate, floor, history
end

function R.Profit(recipe)
    local cost, missing = R.Cost(recipe)
    local sells, via = R.Sells(recipe)
    if not sells or missing > 0 then return nil, cost, sells, missing, via end
    return sells - cost, cost, sells, missing, via
end
