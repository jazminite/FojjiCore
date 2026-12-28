local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever) then return end
local R = Addon.Recipes
if not R then return end

-- Profession cooldowns across your characters: Mooncloth, the transmutes, the Salt Shaker and any
-- other craft the game makes you wait more than an hour for. Each character's are kept when it logs in,
-- opens a profession or makes one.

local CD = {}
Addon.ProfCooldowns = CD

local LONG = 3600
local TRANSMUTE = { [17187] = true, [11479] = true, [11480] = true, [1317279] = true }
for id = 17559, 17566 do TRANSMUTE[id] = true end
local KNOWN = { [18560] = true }
for id in pairs(TRANSMUTE) do KNOWN[id] = true end
local SALT = 15846
-- Dedicated Study, a Professions legacy talent: a spell with a 23 hour cooldown
local STUDY = 1225469
KNOWN[STUDY] = true
local WRAP = 4294967.296
local function secret(v) return issecretvalue ~= nil and issecretvalue(v) == true end
local function slotOf(spell) return type(spell) == "number" and spell or nil end

local function db()
    FojjiCoreDB = FojjiCoreDB or {}
    FojjiCoreDB.profCD = FojjiCoreDB.profCD or {}
    return FojjiCoreDB.profCD
end
-- how you're told: a chat line, a banner, a sound. This is the default; a cooldown can have its own.
function CD.Alerts()
    FojjiCoreDB = FojjiCoreDB or {}
    local a = FojjiCoreDB.profCDAlert
    if type(a) ~= "table" then
        local off = FojjiCoreDB.profCDQuiet and true or false
        a = { chat = not off, banner = not off, sound = false }
        FojjiCoreDB.profCDAlert = a
        FojjiCoreDB.profCDQuiet = nil
    end
    return a
end
function CD.SetAlert(kind, on) CD.Alerts()[kind] = on and true or false end
function CD.NotifyOn() local a = CD.Alerts() return a.chat or a.banner end
function CD.SetNotify(on) local a = CD.Alerts() a.chat, a.banner = on and true or false, on and true or false end

-- Split the former shared transmute setting once. Each recipe needs its own copy.
local function splitTransmutes(e)
    local alerts = type(e) == "table" and e.alerts
    local old = type(alerts) == "table" and alerts.tm
    if type(old) ~= "table" then return end
    for spell in pairs(TRANSMUTE) do
        if not alerts[spell] then alerts[spell] = { chat = old.chat, banner = old.banner, sound = old.sound } end
    end
    alerts.tm = nil
end
local function newer(key)
    local L = Addon.Linked
    return L and L.Any() and L.Newer(key) or nil
end
local function entryOf(key)
    local e = key and db()[key]
    if type(e) == "table" and e.cds and next(e.cds) and not newer(key) then return e end
    local L = Addon.Linked
    return L and key and L.Char(key) or e
end
local function each()
    local list, seen, i = {}, {}, 0
    for key, e in pairs(db()) do
        if type(e) == "table" and type(e.cds) == "table" and not newer(key) then
            list[#list + 1] = { key, e }
            if next(e.cds) then seen[key] = true end
        end
    end
    if Addon.Linked then
        for key, e, id in Addon.Linked.Each() do
            if not seen[key] then list[#list + 1] = { key, e, id } end
        end
    end
    return function()
        i = i + 1
        if list[i] then return list[i][1], list[i][2], list[i][3] end
    end
end
function CD.AlertFor(key, kind)
    local e = entryOf(key)
    if TRANSMUTE[kind] then splitTransmutes(e) end
    local own = type(e) == "table" and type(e.alerts) == "table" and e.alerts[kind]
    if type(own) == "table" then return own, true end
    return CD.Alerts(), false
end

local tracked
local function mine()
    local k = R.CharKey and R.CharKey()
    if not k then return nil end
    local all = db()
    local e = all[k]
    if not e then e = { cds = {} } all[k] = e end
    e.who = Addon.FullName and Addon.FullName("player") or UnitName("player")
    local _, class = UnitClass("player")
    e.class = class
    local old = {}
    for k, c in pairs(e.cds) do
        if type(k) == "string" and k ~= "i" .. SALT then old[#old + 1] = k end
    end
    for _, k in ipairs(old) do
        local c = e.cds[k]
        e.cds[k] = nil
        if type(c) == "table" and type(c.spell) == "number" and k ~= "Transmute" and not e.cds[c.spell] then e.cds[c.spell] = c end
    end
    tracked = e.cds
    return e
end

function CD.Sane(left, dur)
    if type(left) ~= "number" or type(dur) ~= "number" or dur <= 0 then return left end
    local n = 0
    while left > dur + 1 and n < 4 do
        left = left - WRAP
        n = n + 1
    end
    if left > dur + 1 or left < -1 then return nil end
    return math.max(0, left)
end

local listeners = {}
function CD.OnChange(fn) listeners[#listeners + 1] = fn end
local function changed() for _, fn in ipairs(listeners) do pcall(fn) end end

-- what: "chat", "banner" or "sound" to switch one, "off" for none, nil to go back to the default
function CD.SetAlertFor(key, kind, what, on)
    if not key or kind == nil then return end
    local all = db()
    local e = entryOf(key)
    if TRANSMUTE[kind] then splitTransmutes(e) end
    if what == nil then
        if type(e) == "table" and type(e.alerts) == "table" then
            e.alerts[kind] = nil
            if not next(e.alerts) then e.alerts = nil end
        end
    else
        if type(e) ~= "table" then e = { cds = {} } all[key] = e end
        if type(e.alerts) ~= "table" then e.alerts = {} end
        local own = e.alerts[kind]
        if type(own) ~= "table" then
            local a = CD.Alerts()
            own = { chat = a.chat and true or false, banner = a.banner and true or false, sound = a.sound and true or false }
            e.alerts[kind] = own
        end
        if what == "off" then own.chat, own.banner, own.sound = false, false, false
        elseif what == "chat" or what == "banner" or what == "sound" then own[what] = on and true or false end
    end
    changed()
end

-- seconds left on a craft's cooldown, from the game; nil when it can't say
local function spellLeft(spell)
    if type(spell) ~= "number" then return nil end
    local start, dur
    if C_Spell and C_Spell.GetSpellCooldown then
        local ok, c = pcall(C_Spell.GetSpellCooldown, spell)
        if ok and type(c) == "table" then start, dur = c.startTime, c.duration end
    elseif GetSpellCooldown then
        local ok, s, d = pcall(GetSpellCooldown, spell)
        if ok then start, dur = s, d end
    end
    if secret(start) or secret(dur) or type(start) ~= "number" or type(dur) ~= "number" then return nil end
    if dur <= 60 or start <= 0 then return nil end
    return CD.Sane(start + dur - GetTime(), dur), dur
end
local function recipeLeft(spell)
    local T = C_TradeSkillUI
    if not (T and T.GetRecipeCooldown and type(spell) == "number") then return nil end
    local ok, cd = pcall(T.GetRecipeCooldown, spell)
    if not ok or secret(cd) then return nil end
    return type(cd) == "number" and cd or 0
end

local function set(e, name, icon, spell, left, slot, dur)
    slot = slot or slotOf(spell)
    if not slot or type(name) ~= "string" then return end
    local c = e.cds[slot] or {}
    e.cds[slot] = c
    c.n, c.icon, c.spell = name, icon or c.icon, spell or c.spell
    if type(dur) == "number" and dur > 60 then c.dur = math.floor(dur + 0.5) end
    if left and left > 0 then
        c.ready = time() + math.floor(left + 0.5)
        c.told = nil
    elseif left == 0 then
        if not c.ready or c.ready > time() then c.ready = time() end
    end
end

-- what the character's saved recipe lists hold that has a cooldown
local function cooldownRecipes()
    local out = {}
    for _, p in pairs(R.Store()) do
        for _, rec in ipairs(type(p) == "table" and p.list or {}) do
            if KNOWN[rec.spell] then out[#out + 1] = rec end
        end
    end
    return out
end

-- an open profession window: every recipe's cooldown as the game has it
local function readWindow()
    local e = mine()
    if not e then return end
    local T = C_TradeSkillUI
    if T and T.GetAllRecipeIDs and T.GetRecipeCooldown then
        for _, id in ipairs(T.GetAllRecipeIDs() or {}) do
            local ri = T.GetRecipeInfo and T.GetRecipeInfo(id)
            if ri and ri.learned and not secret(ri.name) then
                local left = recipeLeft(id)
                if KNOWN[id] or (left and left > LONG) then
                    local _, dur = spellLeft(id)
                    set(e, ri.name, ri.icon, id, left, nil, dur)
                end
            end
        end
    else
        for _, rec in ipairs(cooldownRecipes()) do
            local left, dur = spellLeft(rec.spell)
            set(e, rec.name, rec.icon, rec.spell, left, nil, dur)
        end
    end
    changed()
end

-- at login: what the game can tell without the window open
local function readLogin()
    local e = mine()
    if not e then return end
    for _, rec in ipairs(cooldownRecipes()) do
        local slot = slotOf(rec.spell)
        local left, dur = spellLeft(rec.spell)
        if left and left > 0 then set(e, rec.name, rec.icon, rec.spell, left, nil, dur)
        elseif not e.cds[slot] then set(e, rec.name, rec.icon, rec.spell, nil) end
    end
    changed()
end

-- Dedicated Study counts as a profession cooldown for a character that has the talent
local function knowsSpell(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        local ok, on = pcall(C_SpellBook.IsSpellKnown, id)
        if ok and on == true then return true end
    end
    if IsPlayerSpell then
        local ok, on = pcall(IsPlayerSpell, id)
        if ok and on == true then return true end
    end
    if IsSpellKnown then
        local ok, on = pcall(IsSpellKnown, id)
        if ok and on == true then return true end
    end
    return false
end
local function readStudy()
    local e = mine()
    if not e then return end
    if not knowsSpell(STUDY) then
        if e.cds[STUDY] then e.cds[STUDY] = nil changed() end
        return
    end
    local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(STUDY)
    local name = info and not secret(info.name) and info.name or "Dedicated Study"
    local icon = info and not secret(info.iconID) and info.iconID or 133740
    local left, dur = spellLeft(STUDY)
    if left and left > 0 then set(e, name, icon, STUDY, left, nil, dur)
    else set(e, name, icon, STUDY, nil) end
    changed()
end

-- at login: drop what this character can no longer make. The same character saved under an older
-- key (before the GUID was used, or a renamed realm) is folded away, and a craft from a profession
-- it has dropped, or a recipe it no longer knows, is removed.
local function pruneMine()
    local me = R.CharKey and R.CharKey()
    if not me then return end
    local all, gone = db(), false
    local tail = me:match("%-(%x+)$")
    local legacy = tail and me:sub(1, #me - #tail - 1)
    for k in pairs(all) do
        if k ~= me and ((tail and k:sub(-#tail - 1) == "-" .. tail) or (legacy and k == legacy)) then
            all[k] = nil
            gone = true
        end
    end
    local e = all[me]
    local store = R.Store()
    if type(e) == "table" and type(e.cds) == "table" and next(store) then
        local known = {}
        for _, p in pairs(store) do
            for _, rec in ipairs(type(p) == "table" and p.list or {}) do
                if rec.spell then known[rec.spell] = true end
            end
        end
        for slot, c in pairs(e.cds) do
            local spell = type(c) == "table" and c.spell
            if type(slot) == "number" and slot ~= STUDY and type(spell) == "number" and not known[spell] then
                e.cds[slot] = nil
                gone = true
            end
        end
    end
    if gone then changed() end
end

local function readSalt()
    local e = mine()
    if not e then return end
    local count = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(SALT, true) or (GetItemCount and GetItemCount(SALT, true)) or 0
    local slot = "i" .. SALT
    if secret(count) or type(count) ~= "number" or count <= 0 then
        if e.cds[slot] then e.cds[slot] = nil changed() end
        return
    end
    local get = C_Container and C_Container.GetItemCooldown or GetItemCooldown
    local ok, start, dur = false, nil, nil
    if get then ok, start, dur = pcall(get, SALT) end
    local left
    if ok and not secret(start) and not secret(dur) and type(start) == "number" and type(dur) == "number" then
        if start > 0 and dur > 60 then left = CD.Sane(start + dur - GetTime(), dur) else left = 0 end
    end
    local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(SALT)
    if secret(name) or type(name) ~= "string" then name = (e.cds[slot] and e.cds[slot].n) or "Salt Shaker" end
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(SALT)
    set(e, name, icon, nil, left, slot, ok and type(dur) == "number" and not secret(dur) and dur or nil)
    changed()
end

-- Discover new long cooldowns outside combat. Keep known crafts queued if a fight starts.
local castDue, castWaiting = {}, false
local function castRead(spell)
    local left, dur = recipeLeft(spell), nil
    if not (left and left > 0) then left, dur = spellLeft(spell) end
    if not ((left and left > LONG) or (KNOWN[spell] and left and left > 0)) then return end
    local e = mine()
    if not e then return end
    local name, icon
    for _, p in pairs(R.Store()) do
        for _, rec in ipairs(type(p) == "table" and p.list or {}) do
            if rec.spell == spell then name, icon = rec.name, rec.icon break end
        end
        if name then break end
    end
    if not name then
        local info = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(spell)
        name = info and not secret(info.name) and info.name or nil
        icon = info and info.iconID
    end
    if not name then return end
    set(e, name, icon, spell, left, nil, dur or (left + 1))
    changed()
end
local function castCheck()
    castWaiting = false
    if InCombatLockdown() then return end
    local now, soonest = GetTime(), nil
    for spell, due in pairs(castDue) do
        if due <= now + 0.05 then
            castDue[spell] = nil
            local ok, err = pcall(castRead, spell)
            if not ok and Addon.Report then Addon.Report(err) end
        elseif not soonest or due < soonest then
            soonest = due
        end
    end
    if soonest then
        castWaiting = true
        C_Timer.After(math.max(0.05, soonest - now), castCheck)
    end
end
local function scheduleCasts()
    if castWaiting or not next(castDue) then return end
    castWaiting = true
    C_Timer.After(1, castCheck)
end
local function cast(spell)
    if secret(spell) or type(spell) ~= "number" then return end
    local combat = InCombatLockdown()
    if combat and not KNOWN[spell] and not (tracked and tracked[spell]) then return end
    if not castDue[spell] then castDue[spell] = GetTime() + 1 end
    if not combat then scheduleCasts() end
end

local recBySpell
local function recipeOf(spell)
    if not recBySpell then
        recBySpell = {}
        local D = Addon.ProfessionData
        for _, list in pairs(D and D.recipes or {}) do
            for _, rec in ipairs(list) do if rec.s and KNOWN[rec.s] then recBySpell[rec.s] = rec end end
        end
    end
    return recBySpell[spell]
end
CD.RecipeOf = recipeOf

local QUESTION = 134400
local function usable(icon) return icon and not secret(icon) and icon ~= QUESTION and icon or nil end
function CD.IconOf(c, slot)
    local kept = usable(c.icon)
    if slot == "i" .. SALT then
        return usable(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(SALT)) or kept or QUESTION
    end
    if TRANSMUTE[c.spell] and kept then return kept end
    local PG, rec = Addon.ProfGuide, c.spell and recipeOf(c.spell)
    return usable(rec and rec.i and PG and PG.ItemIcon and PG.ItemIcon(rec.i)) or kept
        or usable(c.spell and C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(c.spell)) or QUESTION
end

local function sortRows(rows, now)
    table.sort(rows, function(a, b)
        local ra = a.ready and math.max(0, a.ready - now) or math.huge
        local rb = b.ready and math.max(0, b.ready - now) or math.huge
        if ra ~= rb then return ra < rb end
        return (a.name or "") < (b.name or "")
    end)
end

-- The Characters tab only needs recorded timers, without scanning every saved recipe.
function CD.ForCharacter(key, now, linked)
    local all = FojjiCoreDB and FojjiCoreDB.profCD
    local entry = linked or type(all) == "table" and all[key]
    local timers = type(entry) == "table" and entry.cds
    local rows, ready, soonest = {}, 0, nil
    if type(timers) ~= "table" then return ready, soonest, rows end
    now = now or time()
    for slot, cd in pairs(timers) do
        local at = type(cd) == "table" and cd.ready
        if type(at) == "number" and at > 0 and type(cd.n) == "string" then
            rows[#rows + 1] = { name = cd.n, icon = CD.IconOf(cd, slot), ready = at, spell = cd.spell,
                item = slot == "i" .. SALT and SALT or nil }
            if at <= now then ready = ready + 1
            elseif not soonest or at < soonest then soonest = at end
        end
    end
    if #rows > 1 then sortRows(rows, now) end
    return ready, soonest, rows
end
function CD.Together(rows, now)
    local out, seen = {}, {}
    for _, r in ipairs(rows) do
        local at = TRANSMUTE[r.spell] and math.max(now, r.ready)
        local same
        for i, q in pairs(at and seen or {}) do if math.abs(q - at) <= 5 then same = i break end end
        if not same then
            out[#out + 1] = r
            if at then seen[#out] = at end
        elseif r.spell == 17187 then
            out[same] = r
        end
    end
    return out
end

-- one card per character: its cooldowns, and the cooldown recipes it knows but hasn't been seen using
function CD.Cards(ownOnly)
    local now, me, cards, byKey = time(), R.CharKey and R.CharKey(), {}, {}
    local function fill(c, e)
        for slot, cd in pairs(e.cds) do
            c.seen[cd.spell or slot] = true
            c.rows[#c.rows + 1] = { name = cd.n, icon = CD.IconOf(cd, slot), ready = cd.ready, dur = cd.dur, spell = cd.spell, item = slot == "i" .. SALT and SALT or nil,
                rec = cd.spell and recipeOf(cd.spell) or nil, kind = cd.spell or slot }
        end
    end
    local function card(k)
        local c = byKey[k]
        if c then return c end
        local who, class = R.CharInfo(k)
        local e = db()[k]
        if e and e.who then who = e.who end
        if e and e.class then class = e.class end
        local profs = {}
        for name, p in pairs(R.StoreOf(k)) do
            if type(p) == "table" and p.rank then profs[#profs + 1] = { name = name, rank = p.rank } end
        end
        table.sort(profs, function(x, y) return x.name < y.name end)
        c = { key = k, who = who or "?", class = class, me = k == me, profs = profs, rows = {}, seen = {} }
        byKey[k] = c
        cards[#cards + 1] = c
        return c
    end
    for k, e in pairs(db()) do
        if type(e) == "table" and type(e.cds) == "table" and next(e.cds) and (ownOnly or not newer(k)) then
            fill(card(k), e)
        end
    end
    for _, ch in ipairs(R.Chars and R.Chars() or {}) do
        for _, p in pairs((ownOnly or not newer(ch.key)) and R.StoreOf(ch.key) or {}) do
            for _, rec in ipairs(type(p) == "table" and p.list or {}) do
                if KNOWN[rec.spell] then
                    local c = card(ch.key)
                    if not c.seen[rec.spell] then
                        c.seen[rec.spell] = true
                        c.rows[#c.rows + 1] = { name = rec.name, icon = CD.IconOf(rec), spell = rec.spell, rec = recipeOf(rec.spell), kind = rec.spell }
                    end
                end
            end
        end
    end
    if Addon.Linked and not ownOnly then
        for k, e, id in Addon.Linked.Each() do
            if next(e.cds) and not byKey[k] then
                local c = { key = k, who = e.who or "?", class = e.class, linked = id, profs = e.profs or {}, rows = {}, seen = {} }
                byKey[k] = c
                cards[#cards + 1] = c
                fill(c, e)
            end
        end
    end
    for _, c in ipairs(cards) do
        sortRows(c.rows, now)
        local first = c.rows[1]
        c.soon = first and first.ready and math.max(0, first.ready - now) or math.huge
        c.ready = 0
        for _, r in ipairs(c.rows) do if r.ready and r.ready <= now then c.ready = c.ready + 1 end end
    end
    table.sort(cards, function(a, b)
        if (a.ready > 0) ~= (b.ready > 0) then return a.ready > 0 end
        if a.soon ~= b.soon then return a.soon < b.soon end
        if a.me ~= b.me then return a.me end
        return a.who < b.who
    end)
    return cards
end

-- how many are ready, and when the next one is
function CD.Summary()
    local now, ready, soonest = time(), 0, nil
    for _, e in each() do
        for _, c in pairs(e.cds) do
            if c.ready then
                if c.ready <= now then ready = ready + 1
                elseif not soonest or c.ready < soonest then soonest = c.ready end
            end
        end
    end
    return ready, soonest and (soonest - now) or nil
end

-- kept for anything still asking for a flat list
function CD.Rows()
    local rows = {}
    for _, c in ipairs(CD.Cards()) do
        for _, r in ipairs(c.rows) do
            r.key, r.who, r.class, r.me = c.key, c.who, c.class, c.me
            rows[#rows + 1] = r
        end
    end
    return rows
end

function CD.Forget(key)
    db()[key] = nil
    changed()
end

-- the banner: one card near the top of the screen, a row for each cooldown that came ready
local BAN = { PAD = 14, EDGE = 3, ICON = 34, ROW = 44, TOP = 30, MAX = 6, Y = -260, GHOST_W = 300, GHOST_H = 84 }
local banner

local function bannerPlace(f, dy)
    local rise = Addon.UIKit.Round(dy, f.unit)
    if rise == f.rise then return end
    f.rise = rise
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", f.left, f.top + rise)
end

-- Snap the absolute corner, not just the offset from the centre. A card with an
-- odd pixel width can otherwise land halfway across a pixel on both sides.
local function bannerLayout(f)
    if not f.list then return end
    local UI = Addon.UIKit
    local u, round = UI.PixelUnit(f), UI.Round
    local w, h = round(f.widthUI, u), round(f.heightUI, u)
    f:SetSize(w, h)
    local s = FojjiCoreDB and FojjiCoreDB.profCDBanner
    local left, top = (UIParent:GetWidth() - w) / 2, BAN.Y
    if type(s) == "table" and type(s[3]) == "number" and type(s[4]) == "number" then
        left = left + s[3]
        top = s[4] + BAN.GHOST_H / 2 - UIParent:GetHeight() / 2
    end
    f.unit, f.left, f.top = u, round(left, u), round(top, u)
    local rise = f.rise or 0
    f.rise = nil
    bannerPlace(f, rise)

    local x, side = round(BAN.PAD, u) + BAN.EDGE * u, round(BAN.ICON, u)
    f.eyebrow:SetPoint("TOPLEFT", x, -round(11, u))
    f.more:SetPoint("BOTTOMLEFT", x, round(10, u))
    for i = 1, math.min(#f.list, BAN.MAX) do
        local icon = f.rows[i].icon
        icon:SetSize(side, side)
        icon:SetPoint("TOPLEFT", x, -round(BAN.TOP + (i - 1) * BAN.ROW, u))
    end
    f.clip:SetPoint("TOPLEFT", BAN.EDGE * u, -u)
    f.clip:SetPoint("BOTTOMRIGHT", -u, u)
    if f.shine then f.shine:SetSize(h * 2.4, h * 2.4) end
end

-- runs only while the banner slides in, shines or fades out
local function bannerTick(f, dt)
    dt = math.min(dt or 0, 0.05)
    local busy = false
    if f.tIn then
        f.tIn = f.tIn + dt
        local p = math.min(1, f.tIn / 0.32)
        local e = 1 - (1 - p) ^ 3
        if not f.tOut then f:SetAlpha(e) end
        bannerPlace(f, (1 - e) * 16)
        local q = math.min(1, f.tIn / 0.95)
        if f.shine then
            local w, h = f:GetWidth() or 0, f:GetHeight() or 0
            f.shine:ClearAllPoints()
            f.shine:SetPoint("CENTER", f.clip, "LEFT", -h + (w + 2 * h) * q, 0)
            f.shine:SetAlpha(math.sin(q * math.pi))
        end
        if f.flash then f.flash:SetAlpha((1 - q) * 0.9) end
        if q >= 1 then
            f.tIn = nil
            if f.shine then f.shine:SetAlpha(0) end
        else
            busy = true
        end
    end
    if f.tOut then
        f.tOut = f.tOut + dt
        local p = math.min(1, f.tOut / 0.5)
        f:SetAlpha(1 - p)
        if p >= 1 then
            f.tOut, f.tIn, f.list = nil, nil, nil
            f:Hide()
        else
            busy = true
        end
    end
    if not busy then f:SetScript("OnUpdate", nil) end
end

local function bannerLeave(f, after)
    if f.timer then f.timer:Cancel() end
    f.timer = C_Timer.NewTimer(after, function()
        f.timer = nil
        if f.over or not f:IsShown() then return end
        f.tOut = 0
        f:SetScript("OnUpdate", bannerTick)
    end)
end

local function bannerClose(f)
    if f.timer then f.timer:Cancel() f.timer = nil end
    f.tOut, f.tIn, f.list = nil, nil, nil
    f:SetScript("OnUpdate", nil)
    f:Hide()
end

function CD.Open()
    if not Addon.ToggleProfessionsWindow then return end
    local f = Addon.ToggleProfessionsWindow(true)
    if type(f) == "table" and f.sub and f.sub.views and f.sub.views.cooldowns then f.sub:Select("cooldowns") end
end

local function bannerRow(f, i)
    local r = f.rows[i]
    if r then return r end
    local UI = Addon.UIKit
    r = { icon = UI.Icon(f, BAN.ICON), name = UI.T(f, 15, "white", "LEFT", true), who = UI.T(f, 12, "dim", "LEFT", true) }
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 11, -1)
    r.who:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 11, 2)
    f.rows[i] = r
    return r
end

local function bannerBuild()
    local UI = Addon.UIKit
    local f = CreateFrame("Button", nil, UIParent)
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(40)
    f:SetClampedToScreen(true)
    f:Hide()
    UI.Surface(f, "header", 0.96, "border", 1)
    -- Keep the tint inside the rim. Only the short arrival flash colours the border.
    if UI.Sheen then
        local sheen = UI.Sheen(f, 34, 0.09)
        sheen:ClearAllPoints()
        sheen:SetPoint("TOPLEFT", f.bd[3], "TOPRIGHT")
        sheen:SetPoint("TOPRIGHT", f.bd[4], "TOPLEFT")
    end
    f.edge = UI.solid(f:CreateTexture(nil, "ARTWORK", nil, 2), "accent", 1)
    f.edge:SetPoint("TOPLEFT") f.edge:SetPoint("BOTTOMLEFT")
    UI.PixelLine(f.edge, true, BAN.EDGE)
    f.eyebrow = UI.T(f, 10, "accent", "LEFT", true)
    f.eyebrow:SetText("READY TO CRAFT")
    f.more = UI.T(f, 11, "dim", "LEFT", true)
    -- arrival: the accent border flashes and fades, a soft light crosses the card
    f.flash = CreateFrame("Frame", nil, f)
    f.flash:SetAllPoints()
    UI.Border(f.flash, "accent", 1)
    f.flash:SetAlpha(0)
    f.clip = CreateFrame("Frame", nil, f)
    if f.clip.SetClipsChildren then
        f.clip:SetClipsChildren(true)
        f.shine = f.clip:CreateTexture(nil, "OVERLAY")
        f.shine:SetTexture(UI.TEX .. "glow-soft")
        f.shine:SetBlendMode("ADD")
        UI.paint(function() local r, g, b = UI.C("accent") f.shine:SetVertexColor(r, g, b, 0.3) end)
        f.shine:SetAlpha(0)
    end
    f.rows = {}
    UI.ScaleLayout(f, bannerLayout)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:SetScript("OnClick", function(self, button)
        bannerClose(self)
        if button ~= "RightButton" then pcall(CD.Open) end
    end)
    f:SetScript("OnEnter", function(self)
        self.over = true
        if self.timer then self.timer:Cancel() self.timer = nil end
        if self.tOut then self.tOut = nil self:SetAlpha(1) end
    end)
    f:SetScript("OnLeave", function(self)
        self.over = false
        bannerLeave(self, 2.5)
    end)
    return f
end

-- entries: { name, who, class, icon }. Ones that arrive while it's up join the rows already there.
local function bannerShow(entries)
    local UI = Addon.UIKit
    if not UI then error("no kit") end
    banner = banner or bannerBuild()
    local f = banner
    local list = f:IsShown() and not f.tOut and f.list or {}
    for _, e in ipairs(entries) do list[#list + 1] = e end
    f.list = list
    local n = math.min(#list, BAN.MAX)
    local wide = UI.TextWidth("READY TO CRAFT", 10)
    for i = 1, n do
        local e, r = list[i], bannerRow(f, i)
        local who = e.who or "?"
        r.icon:SetIcon(e.icon or 134400)
        r.name:SetText(e.name or "?")
        r.who:SetText(R.ClassText and R.ClassText(who, e.class) or who)
        r.icon:Show() r.name:Show() r.who:Show()
        wide = math.max(wide, BAN.ICON + 11 + math.max(UI.TextWidth(e.name or "?", 15), UI.TextWidth(who, 12)))
    end
    for i = n + 1, #f.rows do
        local r = f.rows[i]
        r.icon:Hide() r.name:Hide() r.who:Hide()
    end
    local extra = #list - n
    f.more:SetText(extra > 0 and ("+" .. extra .. " more") or "")
    f.more:SetShown(extra > 0)
    if extra > 0 then wide = math.max(wide, UI.TextWidth(f.more:GetText(), 11)) end
    f.widthUI = math.max(280, BAN.EDGE + BAN.PAD * 2 + wide + 6)
    f.heightUI = BAN.TOP + n * BAN.ROW + (extra > 0 and 18 or 0) + 2
    f.rise = 16
    bannerLayout(f)
    f.tOut, f.tIn, f.over = nil, 0, f:IsMouseOver() and f:IsShown() or false
    f:SetAlpha(0)
    f:Show()
    f:SetScript("OnUpdate", bannerTick)
    if not f.over then bannerLeave(f, 6.4) end
end

if Addon.Movers and Addon.Movers.Register then
    Addon.Movers.Register({
        id = "profCDBanner", label = "Cooldown ready banner", w = BAN.GHOST_W, h = BAN.GHOST_H, order = 35,
        icon = "Interface\\Icons\\INV_Fabric_MoonRag_01",
        default = { "TOP", "TOP", 0, BAN.Y },
        get = function() return FojjiCoreDB and FojjiCoreDB.profCDBanner end,
        set = function(v) FojjiCoreDB = FojjiCoreDB or {} FojjiCoreDB.profCDBanner = v end,
        apply = function() if banner and banner:IsShown() then bannerLayout(banner) end end,
    })
end

-- the banner and sound wait for combat to end
local held
local function loudNow(entries, sound)
    if #entries > 0 then
        table.sort(entries, function(x, y)
            if (x.who or "") ~= (y.who or "") then return (x.who or "") < (y.who or "") end
            return (x.name or "") < (y.name or "")
        end)
        -- should the card ever fail to build, the game's own notice still says it
        if not pcall(bannerShow, entries) then
            local bits = {}
            for _, e in ipairs(entries) do bits[#bits + 1] = ("%s (%s)"):format(e.name or "?", e.who or "?") end
            local text = Addon.Tr("Ready to craft: %s."):format(table.concat(bits, ", "))
            if RaidNotice_AddMessage and RaidWarningFrame then
                pcall(RaidNotice_AddMessage, RaidWarningFrame, text, { r = 1, g = 0.82, b = 0.3 })
            elseif UIErrorsFrame then
                UIErrorsFrame:AddMessage(text, 1, 0.82, 0.3)
            end
        end
    end
    if sound and PlaySound and SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master") end
end
local function loud(entries, sound)
    if #entries == 0 and not sound then return end
    if InCombatLockdown and InCombatLockdown() then
        held = held or { bits = {}, sound = false }
        for _, b in ipairs(entries) do held.bits[#held.bits + 1] = b end
        held.sound = held.sound or sound
    else
        loudNow(entries, sound)
    end
end

-- one cooldown in the chat line: its picture, its name, and whose it is in their class colour
local function chatBit(name, icon, who, class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    local hex = (c and c.colorStr) or (c and c.r and ("ff%02x%02x%02x"):format(math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))) or "ffffffff"
    local pic = icon and ("|T%s:14:14:0:0:64:64:5:59:5:59|t "):format(tostring(icon)) or ""
    return { key = (who or "") .. (name or ""),
        text = pic .. "|cffffd27a" .. (name or "?") .. "|r |cff8a8f98(|r|c" .. hex .. (who or "?") .. "|r|cff8a8f98)|r" }
end

-- what's ready and hasn't been said yet. Each ready time gets its chat line once ("told") and its
-- banner and sound once ("loud"), whether it came ready while you played or while you were away.
-- At a fresh login everything still ready is said again, on whichever character you log in to.
local announce
local function askThere(id)
    Addon.Linked.Check(id, function(there)
        if not there then announce(false, id) return end
        local now = time()
        for _, e, from in each() do
            if from == id then
                for _, c in pairs(e.cds) do if c.ready and c.ready <= now then c.told, c.loud = c.ready, c.ready end end
            end
        end
    end)
end
announce = function(again, gone)
    local now, chat, banner, sound = time(), {}, {}, false
    local there
    for key, e, id in each() do
        local again, known = again and not id, not id or Addon.Linked.Settled(id)
        if known and id and id ~= gone and Addon.Linked.Online(id) then
            for _, c in pairs(e.cds) do
                if c.ready and c.ready <= now and c.told ~= c.ready then
                    there = there or {}
                    there[id] = true
                end
            end
        elseif known then
            local who = e.who or "?"
            local tmChat, tmBanner = {}, {}
            for slot, c in pairs(e.cds) do
                if type(c) == "table" and c.n and ((c.ready and c.ready <= now and (again or c.told ~= c.ready or c.loud ~= c.ready)) or (again and not c.ready)) then
                    local a = CD.AlertFor(key, c.spell or slot)
                    local tm = TRANSMUTE[c.spell]
                    if again or c.told ~= c.ready then
                        c.told = c.ready
                        if a.chat then
                            if tm then tmChat[#tmChat + 1] = { c.n, CD.IconOf(c, slot) } else chat[#chat + 1] = chatBit(c.n, CD.IconOf(c, slot), who, e.class) end
                        end
                    end
                    if again or c.loud ~= c.ready then
                        c.loud = c.ready
                        if a.banner then
                            local entry = { name = c.n, who = who, class = e.class, icon = CD.IconOf(c, slot) }
                            if tm then tmBanner[#tmBanner + 1] = entry else banner[#banner + 1] = entry end
                        end
                        if a.sound then sound = true end
                    end
                end
            end
            if #tmChat == 1 then chat[#chat + 1] = chatBit(tmChat[1][1], tmChat[1][2], who, e.class)
            elseif #tmChat > 1 then chat[#chat + 1] = chatBit("Transmutes", tmChat[1][2], who, e.class) end
            if #tmBanner == 1 then banner[#banner + 1] = tmBanner[1]
            elseif #tmBanner > 1 then
                tmBanner[1].name = "Transmutes"
                banner[#banner + 1] = tmBanner[1]
            end
        end
    end
    if #chat > 0 then
        table.sort(chat, function(x, y) return x.key < y.key end)
        local list = {}
        for i, b in ipairs(chat) do list[i] = b.text end
        Addon.Print("|cff4ee06a" .. Addon.Tr("Ready to craft:") .. "|r " .. table.concat(list, "|cff8a8f98, |r"))
    end
    loud(banner, sound)
    for id in pairs(there or {}) do askThere(id) end
end

-- the next one to come ready while you're online gets its own line
local timer
local function schedule()
    if timer then timer:Cancel() timer = nil end
    local now, soonest = time(), nil
    for _, e in each() do
        for _, c in pairs(e.cds) do
            if c.ready and c.ready > now and (not soonest or c.ready < soonest) then soonest = c.ready end
        end
    end
    if not soonest then return end
    timer = C_Timer.NewTimer(math.min(soonest - now + 1, 6 * 3600), function()
        timer = nil
        announce()
        schedule()
        changed()
    end)
end
CD.OnChange(schedule)
if Addon.Linked then
    local told
    CD.OnChange(function() if not told then Addon.Linked.Push() end end)
    Addon.Linked.OnChange(function() told = true changed() told = nil end)
    Addon.Linked.OnSettled(function() if CD.greeted then announce() end end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("TRADE_SKILL_SHOW")
f:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
f:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
f:RegisterEvent("BAG_UPDATE_COOLDOWN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("SPELLS_CHANGED")
local started
local waiting = {}
local function background(fn, delay, resumeDelay)
    local pending
    local function run()
        pending = nil
        if InCombatLockdown() then waiting[run] = resumeDelay return end
        waiting[run] = nil
        pcall(fn)
    end
    return function()
        if pending or waiting[run] ~= nil then return end
        if InCombatLockdown() then waiting[run] = resumeDelay return end
        pending = true
        C_Timer.After(delay, run)
    end
end
local queueWindow = background(readWindow, 1, 1.8)
local queueStudy = background(readStudy, 2, 3.9)
local queueSalt = background(readSalt, 2, 4.3)
f:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_REGEN_ENABLED" then
        if held then local h = held held = nil loudNow(h.bits, h.sound) end
        scheduleCasts()
        for run, delay in pairs(waiting) do
            if delay then
                waiting[run] = false
                C_Timer.After(delay, run)
            end
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        -- once per login or reload, a few seconds after the world is on screen
        if not started then
            started = true
            -- a fresh login says everything still ready again; a reload only says what's new
            local _, isReload = ...
            local again = isReload ~= true
            C_Timer.After(6, function()
                pcall(pruneMine)
                pcall(readLogin)
                pcall(readSalt)
                pcall(readStudy)
                pcall(announce, again)
                CD.greeted = true
                schedule()
            end)
        end
    elseif event == "SPELLS_CHANGED" then
        -- the talent can be learnt or unlearnt while you play
        if started then queueStudy() end
    elseif event == "BAG_UPDATE_COOLDOWN" then
        queueSalt()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local _, _, spell = ...
        cast(spell)
    else
        queueWindow()
    end
end)

-- /fc cd test shows the banner with your own cooldowns (a sample when there are none)
function CD.TestBanner()
    local entries = {}
    for _, card in ipairs(CD.Cards()) do
        for _, row in ipairs(card.rows) do
            if #entries < 3 then
                entries[#entries + 1] = { name = row.name, who = card.who, class = card.class, icon = row.icon }
            end
        end
    end
    if #entries == 0 then
        local _, class = UnitClass("player")
        entries[1] = { name = "Mooncloth", who = UnitName("player") or "?", class = class, icon = "Interface\\Icons\\INV_Fabric_MoonRag_01" }
    end
    if banner and banner:IsShown() then bannerClose(banner) end
    loud(entries, CD.Alerts().sound == true)
end
function CD.Slash(rest)
    if type(rest) == "string" and rest:lower():match("^%s*test") then CD.TestBanner() else CD.Open() end
end

CD._test = { pruneMine = pruneMine, readStudy = readStudy, readSalt = readSalt, readWindow = readWindow, readLogin = readLogin, cast = cast, announce = announce, set = set, mine = mine }


---------------------------------------------------------------- the tab

local K = Addon.UIKit
local DIM, GREEN = "|cffa3a8b1", "|cff66dd77"
local DOT = DIM .. "  ·  |r"
local function clock(sec)
    sec = math.max(0, math.floor(sec))
    local d, h, m = math.floor(sec / 86400), math.floor(sec % 86400 / 3600), math.floor(sec % 3600 / 60)
    if d > 0 then return ("%dd %dh"):format(d, h) end
    if h > 0 then return ("%dh %dm"):format(h, m) end
    return ("%dm"):format(math.max(1, m))
end
local function money(c) local AH = Addon.Auctions return AH and AH.Money(c) or tostring(c) end

local HEAD_H, ROW_H, GAP, STRIP_H = 36, 46, 10, 56
local NAME_X, PAD_R, COL_GAP = 56, 16, 16
local TRACK_H, STATE_W = 4, 76
-- how long the game makes you wait, for a cooldown whose length hasn't been read yet
local USUAL = { [18560] = 345600, ["i" .. SALT] = 259200 }

local ALERTS = { { "chat", "Chat line" }, { "banner", "Banner" }, { "sound", "Sound" } }
local function alertWords(a)
    local on = {}
    if a.chat then on[#on + 1] = Addon.Tr("Chat") end
    if a.banner then on[#on + 1] = Addon.Tr("Banner") end
    if a.sound then on[#on + 1] = Addon.Tr("Sound") end
    return #on > 0 and table.concat(on, " + ") or Addon.Tr("Off")
end

local function defaultMenu()
    local items, a = {}, CD.Alerts()
    for _, it in ipairs(ALERTS) do
        items[#items + 1] = { text = it[2], checked = a[it[1]] == true, keepOpen = true, onClick = function()
            CD.SetAlert(it[1], not CD.Alerts()[it[1]])
            changed()
        end }
    end
    items[#items + 1] = { text = "Off", checked = not (a.chat or a.banner or a.sound), onClick = function()
        for _, it in ipairs(ALERTS) do CD.SetAlert(it[1], false) end
        changed()
    end }
    return items
end

-- one cooldown's own alerts: the default, any mix of the three, or none
local function rowMenu(key, kind)
    return function()
        local a, own = CD.AlertFor(key, kind)
        local items = {
            { text = "Use default alerts", checked = not own, tag = alertWords(CD.Alerts()), onClick = function() CD.SetAlertFor(key, kind) end },
            { text = "Custom alerts", header = true },
        }
        for _, it in ipairs(ALERTS) do
            items[#items + 1] = { text = it[2], checked = a[it[1]] == true, keepOpen = true, onClick = function()
                local now = CD.AlertFor(key, kind)
                CD.SetAlertFor(key, kind, it[1], not now[it[1]])
            end }
        end
        items[#items + 1] = { text = "Off", checked = own and not (a.chat or a.banner or a.sound), onClick = function()
            CD.SetAlertFor(key, kind, "off")
        end }
        return items
    end
end

local function newPill(c)
    local p = CreateFrame("Frame", nil, c)
    p:SetHeight(18)
    p.text = K.T(p, 11, "dim", "CENTER", true)
    p.text:SetPoint("CENTER", 0, 0)
    return p
end

local function newCard(parent)
    local c = CreateFrame("Frame", nil, parent)
    K.Surface(c, "panel", 0.97, "borderDim", 1)
    c:EnableMouse(true)
    c.bar = c:CreateTexture(nil, "ARTWORK", nil, 2)
    c.bar:SetPoint("TOPLEFT") c.bar:SetPoint("BOTTOMLEFT") c.bar:SetWidth(3)
    c.who = K.T(c, 12, "white", "LEFT", true)
    c.who:SetPoint("TOPLEFT", 16, -11)
    c.link = K.Glyph(c, "icon-link", 12, "dim")
    c.link:Hide()
    c.seen = K.T(c, 10, "dim", "LEFT", true)
    c.seen:SetPoint("LEFT", c.link, "RIGHT", 6, 0)
    c.count = K.T(c, 10, "dim", "RIGHT", true)
    c.count:SetPoint("TOPRIGHT", -PAD_R, -11)
    c.forget = K.Button(c, "Forget", 60, 20)
    c.forget:Hide()
    function c.hover(over)
        if over and not c.me and not c.linked then c.forget:Show()
        elseif not c:IsMouseOver() then c.forget:Hide() end
    end
    c:SetScript("OnEnter", function() c.hover(true) end)
    c:SetScript("OnLeave", function() c.hover(false) end)
    c.forget:HookScript("OnLeave", function() c.hover(false) end)
    c.forget:SetScript("OnClick", function() if c.key then CD.Forget(c.key) end end)
    c.rule = K.Rule(c, 0.5)
    c.rows, c.pills = {}, {}
    return c
end

-- the character's name, its professions as pills (onto a second line when they don't fit) and
-- how many of its cooldowns are ready; gives back the header's height
local function paintHead(c, d, W)
    c.me, c.key, c.linked = d.me, d.key, d.linked
    if c.me or c.linked then c.forget:Hide() end
    local col = d.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[d.class]
    if col then c.bar:SetColorTexture(col.r, col.g, col.b, 1) else c.bar:SetColorTexture(0.6, 0.6, 0.6, 1) end
    c.who:SetText(R.ClassText and R.ClassText(d.who, d.class) or d.who)
    local count = #d.rows > 1 and d.ready > 0 and (GREEN .. d.ready .. " ready|r") or ""
    c.count:SetText(count)
    local countW = count ~= "" and (K.TextWidth(count, 12) + 10) or 0
    c.forget:ClearAllPoints()
    c.forget:SetPoint("TOPRIGHT", -(PAD_R + countW), -8)
    local limit = W - PAD_R - countW - (d.me and 0 or 68)
    local x, line = 14 + K.TextWidth(d.who, 14) + 10, 0
    c.link:SetShown(d.linked ~= nil)
    if d.linked then
        x = 16 + K.TextWidth(d.who, 12) + 8
        c.link:ClearAllPoints()
        c.link:SetPoint("LEFT", c, "TOPLEFT", x, -18)
        x = x + 20
    end
    local last = d.linked and not Addon.Linked.Online(d.linked) and Addon.Linked.Seen(d.linked)
    c.seen:SetShown(last and true or false)
    if last then
        local text = Addon.Tr("seen %s"):format(Addon.DJ.Ago(last))
        c.seen:SetText(text)
        x = x + K.TextWidth(text, 10) + 10
    end
    for i, p in ipairs(d.profs) do
        local pill = c.pills[i] or newPill(c)
        c.pills[i] = pill
        local text = p.name .. " |cffffffff" .. p.rank .. "|r"
        local w = K.TextWidth(text, 11) + 14
        if x + w > limit and x > 14 then
            line, x = line + 1, 14
            limit = W - PAD_R
        end
        pill.text:SetText(text)
        pill:SetWidth(w)
        pill:ClearAllPoints()
        pill:SetPoint("TOPLEFT", x, -(9 + line * 22))
        pill:Show()
        x = x + w + 6
    end
    for i = #d.profs + 1, #c.pills do c.pills[i]:Hide() end
    local h = HEAD_H + line * 22
    c.rule:ClearAllPoints()
    c.rule:SetPoint("TOPLEFT", 10, -h)
    c.rule:SetPoint("TOPRIGHT", -10, -h)
    return h
end

local function rowTip(self)
    if not (GameTooltip and self.tipItem) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.tipItem)
    if self.reagents then
        GameTooltip:AddLine(" ")
        for _, line in ipairs(self.reagents) do GameTooltip:AddLine(Addon.TrText(line), 0.8, 0.82, 0.86) end
    end
    GameTooltip:Show()
end

local function newMeter(r)
    local m = CreateFrame("Frame", nil, r)
    m:SetHeight(28)
    r.prog = m
    r.state = K.T(m, 11, "text", "LEFT", true)
    r.pct = K.T(m, 10, "dim", "RIGHT", true)
    r.pct:SetPoint("TOPRIGHT", 0, -1)
    r.track = K.solid(m:CreateTexture(nil, "BORDER"), "borderDim", 1)
    r.track:SetHeight(TRACK_H)
    r.track:SetPoint("BOTTOMLEFT", 0, 3)
    r.track:SetPoint("BOTTOMRIGHT", 0, 3)
    r.fill = m:CreateTexture(nil, "ARTWORK")
    r.fill:SetTexture(K.WHITE)
    r.fill:SetPoint("TOPLEFT", r.track, "TOPLEFT", 0, 0)
    r.fill:SetPoint("BOTTOMLEFT", r.track, "BOTTOMLEFT", 0, 0)
end

local function newRow(c)
    local r = CreateFrame("Frame", nil, c)
    r:SetHeight(ROW_H)
    r:EnableMouse(true)
    r.wash = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.wash:SetTexture(K.WHITE)
    r.wash:SetVertexColor(0.4, 0.87, 0.47, 0.05)
    r.wash:SetPoint("TOPLEFT", 3, 0)
    r.wash:SetPoint("BOTTOMRIGHT", -1, 0)
    r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 2)
    r.hover:SetTexture(K.WHITE)
    r.hover:SetVertexColor(1, 1, 1, 0.045)
    r.hover:SetAllPoints(r.wash)
    r.hover:Hide()
    r.line = K.solid(r:CreateTexture(nil, "ARTWORK"), "borderDim", 0.7)
    r.line:SetPoint("TOPLEFT", 3, 0)
    r.line:SetPoint("TOPRIGHT", -1, 0)
    K.PixelLine(r.line)
    r.icon = K.Icon(r, 30)
    r.icon:SetPoint("TOPLEFT", 16, -8)
    r.name = K.T(r, 12, "white", "LEFT", true)
    r.sub = K.T(r, 10, "dim", "LEFT", true)
    newMeter(r)
    r.alert = K.T(r, 11, "text", "RIGHT", true)
    r.alert:SetText("Alert")
    r.scope = K.T(r, 10, "dim", "RIGHT", true)
    r.chip = K.Dropdown(r, 120, function(self)
        if r.key and r.kind ~= nil then K.openMenu(self, rowMenu(r.key, r.kind)) end
    end)
    r.chip:SetHeight(26)
    r.chip:SetPoint("BOTTOMRIGHT", -PAD_R, 10)
    K.setFont(r.chip.label, 12)
    r.alert:SetPoint("RIGHT", r.chip, "LEFT", -10, 7)
    r.scope:SetPoint("RIGHT", r.chip, "LEFT", -10, -7)
    r:SetScript("OnEnter", function(self) self.hover:Show() c.hover(true) rowTip(self) end)
    r:SetScript("OnLeave", function(self)
        self.hover:Hide()
        c.hover(false)
        if GameTooltip then GameTooltip:Hide() end
    end)
    r.chip:HookScript("OnEnter", function() c.hover(true) end)
    r.chip:HookScript("OnLeave", function() c.hover(false) end)
    return r
end

-- what it makes, what that sells for and whether you hold the materials; the longest that fits
local function subLine(r, d, me, room)
    local PG, rec = Addon.ProfGuide, d.rec
    r.tipItem = rec and rec.i or d.item
    r.reagents = nil
    if not (rec and rec.i and PG) then return "" end
    local made = PG.ItemName(rec.i)
    local v = PG.Sells and PG.Sells(rec)
    local worth = v and money(v) or nil
    local mats, matsShort
    if me and rec.rg and PG.Have then
        local all, short = true, {}
        r.reagents = {}
        for i = 1, #rec.rg, 2 do
            local have, need = PG.Have(rec.rg[i]) or 0, rec.rg[i + 1]
            local name = PG.ItemName(rec.rg[i])
            if have < need then
                all = false
                short[#short + 1] = "|cffffb35c" .. (need - have) .. " " .. name .. "|r"
            end
            r.reagents[#r.reagents + 1] = ("%s  %d / %d"):format(name, math.min(have, need), need)
        end
        mats = all and (GREEN .. "Materials ready|r") or (DIM .. Addon.Tr("Needs") .. "|r " .. table.concat(short, DIM .. ", |r"))
        matsShort = not all and "Missing materials" or nil
    end
    if type(made) ~= "string" or made == "" or made == d.name then made = nil end
    local function join(a, b, c)
        local t = {}
        if a then t[#t + 1] = a end
        if b then t[#t + 1] = b end
        if c then t[#t + 1] = c end
        return #t > 0 and table.concat(t, DOT) or nil
    end
    return K.PickFit(room, 11, join(made, worth, mats), join(worth, mats), mats, join(worth, matsShort), join(made, worth), worth, matsShort, made)
end

-- the meter: a track that fills as the cooldown recharges, with the time left above it
local function paintMeter(r, d, now, L)
    local left = d.ready and (d.ready - now)
    local ready = left ~= nil and left <= 0
    local dur = d.dur or USUAL[d.kind]
    if dur and left and left > dur then dur = nil end
    local frac = ready and 1 or (left and dur and dur > 0 and math.max(0, math.min(1, 1 - left / dur))) or nil
    local bar = L.track and not ready and frac ~= nil
    r.prog:SetWidth(L.block)
    r.state:ClearAllPoints()
    if L.track then
        r.state:SetJustifyH("LEFT")
        if bar then r.state:SetPoint("TOPLEFT", 0, 0) else r.state:SetPoint("LEFT", 0, 0) end
    else
        r.state:SetJustifyH("RIGHT")
        r.state:SetPoint("RIGHT", 0, 0)
    end
    if ready then r.state:SetText(GREEN .. "Ready|r")
    elseif left then r.state:SetText("|cffffffff" .. clock(left) .. "|r")
    else r.state:SetText(DIM .. "Not seen|r") end
    r.track:SetShown(bar)
    r.fill:SetShown(bar)
    r.pct:SetShown(bar and not ready)
    if bar then
        r.fill:SetWidth(math.max(1, math.floor(L.block * frac + 0.5)))
        local cr, cg, cb = K.C("accent")
        r.fill:SetVertexColor(cr, cg, cb, 1)
        r.pct:SetText(math.floor(frac * 100) .. "%")
    end
    r.wash:SetShown(ready)
end

local function paintRow(r, d, card, now, L, first)
    local PG = Addon.ProfGuide
    r.key, r.kind = card.key, d.kind
    r.icon:SetIcon(d.icon)
    r.line:SetShown(not first)
    local name = d.name or "?"
    local sub = subLine(r, d, card.me, L.name)
    r.name:SetText(name)
    r.name:ClearAllPoints()
    r.sub:ClearAllPoints()
    r.name:SetWidth(L.name)
    local wrap = K.TextWidth(name, 13) > L.name
    r.name:SetWordWrap(wrap)
    if r.name.SetMaxLines then r.name:SetMaxLines(wrap and 3 or 1) end
    if wrap or sub == "" then
        r.name:SetPoint("LEFT", r.icon, "LEFT", NAME_X - 16, 0)
        r.sub:Hide()
    else
        r.name:SetPoint("TOPLEFT", r, "TOPLEFT", NAME_X, -9)
        r.sub:SetPoint("BOTTOMLEFT", r, "TOPLEFT", NAME_X, 9 - ROW_H)
        r.sub:SetWidth(L.name)
        r.sub:SetText(sub)
        r.sub:Show()
    end
    r:SetHeight(L.row)
    r.prog:ClearAllPoints()
    r.prog:SetPoint("TOPRIGHT", -PAD_R - (L.stacked and 0 or L.alerts + COL_GAP), -9)
    paintMeter(r, d, now, L)
    local a, own = CD.AlertFor(card.key, d.kind)
    r.chip:SetWidth(L.chip)
    r.chip:SetText(alertWords(a))
    r.scope:SetText(own and "Custom" or "Default")
    r.scope:SetColorName(own and "accent" or "dim")
end

-- column widths for every row on the page, from what they have to hold: the meter gives way first
-- (shorter, then just the time) so a name is never cut short
local function columns(list, W)
    local nameW = 0
    for _, d in ipairs(list) do
        for _, row in ipairs(d.rows) do
            nameW = math.max(nameW, K.TextWidth(row.name or "?", 13))
        end
    end
    local labelW = math.max(K.TextWidth("Default", 10), K.TextWidth("Custom", 10), K.TextWidth("Alert", 11)) + 12
    local all = alertWords({ chat = true, banner = true, sound = true })
    local chipW = math.min(math.max(134, K.TextWidth(all, 12) + 46), W - PAD_R * 2 - labelW)
    local L = { chip = chipW, alerts = chipW + labelW, row = ROW_H }
    local free = W - NAME_X - PAD_R - COL_GAP
    if free - L.alerts - COL_GAP < 145 + STATE_W then
        L.stacked, L.row = true, ROW_H + 36
    else
        free = free - L.alerts - COL_GAP
    end
    for _, block in ipairs({ 190, 150, 110 }) do
        if free - block >= math.max(nameW, 150) then
            L.block, L.track = block, true
            break
        end
    end
    if not L.block then L.block, L.track = STATE_W, false end
    L.name = math.max(60, free - L.block)
    return L
end

local function newStat(strip, caption, x)
    local s = {}
    s.value = K.T(strip, 16, "white", "LEFT", true)
    s.value:SetPoint("TOPLEFT", x, -9)
    s.cap = K.T(strip, 10, "dim", "LEFT", true)
    s.cap:SetPoint("TOPLEFT", x, -34)
    s.cap:SetText(caption)
    return s
end

-- the strip above the cards: how many are ready, when the next one is, and the default alerts
local function newStrip(page)
    local strip = CreateFrame("Frame", nil, page)
    K.Surface(strip, "panel", 0.97, "borderDim", 1)
    if K.Sheen then K.Sheen(strip, 30, 0.05) end
    strip:SetPoint("TOPLEFT", 0, -56)
    strip:SetPoint("RIGHT", page, "RIGHT", -18, 0)
    strip:SetHeight(STRIP_H)
    -- the banner's wash and accent line, as on the Bags tab
    strip.wash = strip:CreateTexture(nil, "BACKGROUND", nil, 1)
    strip.wash:SetTexture(K.TEX .. "grad-h", nil, nil, "TRILINEAR")
    strip.wash:SetPoint("TOPLEFT")
    strip.wash:SetPoint("BOTTOMLEFT")
    strip.wash:SetWidth(420)
    strip.under = strip:CreateTexture(nil, "ARTWORK", nil, 5)
    strip.under:SetTexture(K.TEX .. "grad-h", nil, nil, "TRILINEAR")
    strip.under:SetPoint("BOTTOMLEFT", 1, 1)
    strip.under:SetPoint("BOTTOMRIGHT", -1, 1)
    Addon.UIKit.PixelLine(strip.under)
    K.paint(function()
        local r, g, b = K.C("accent")
        strip.wash:SetVertexColor(r, g, b, 0.10)
        strip.under:SetVertexColor(r, g, b, 0.9)
    end)
    strip.ready = newStat(strip, "Ready", 16)
    local split = K.solid(strip:CreateTexture(nil, "ARTWORK"), "borderDim", 1)
    split:SetPoint("TOPLEFT", 84, -10)
    split:SetPoint("BOTTOMLEFT", strip, "TOPLEFT", 84, 10 - STRIP_H)
    K.PixelLine(split, true)
    strip.next = newStat(strip, "Next ready", 100)
    strip.what = K.T(strip, 11, "dim", "LEFT", true)
    strip.what:SetPoint("LEFT", strip.next.value, "RIGHT", 10, 0)
    strip.caption = K.T(strip, 12, "text", "RIGHT", true)
    strip.caption:SetText("Default alerts")
    strip.alerts = K.Dropdown(strip, 160, function(self)
        K.openMenu(self, defaultMenu)
    end)
    strip.alerts:SetHeight(26)
    K.setFont(strip.alerts.label, 12)
    if Addon.Linked and Addon.Characters then
        strip.link = K.Button(strip, "", 26, 26, "ghost", "icon-link")
        strip.link:SetScript("OnClick", Addon.Characters.LinkMenu)
        K.Tip(strip.link, "Linked accounts")
    end
    return strip
end

local function paintStrip(strip, list, now, L)
    local ready, soon, soonRow, soonWho = 0, nil, nil, nil
    for _, d in ipairs(list) do
        ready = ready + d.ready
        for _, row in ipairs(d.rows) do
            if row.ready and row.ready > now and (not soon or row.ready < soon) then soon, soonRow, soonWho = row.ready, row, d.who end
        end
    end
    strip.ready.value:SetText(ready > 0 and (GREEN .. ready .. "|r") or (DIM .. "0|r"))
    local when = soon and clock(soon - now) or (DIM .. "-|r")
    strip.next.value:SetText(when)
    local width = strip:GetWidth() or 0
    local controls = L.chip + K.TextWidth("Default alerts", 12) + 18
    local linkW = strip.link and 36 or 0
    local stack = width - controls - linkW < 230
    local tight = stack and width - controls < PAD_R * 2
    strip:SetHeight(STRIP_H + (tight and 55 or stack and 35 or 0))
    strip.alerts:SetWidth(L.chip)
    strip.alerts:SetText(alertWords(CD.Alerts()))
    strip.alerts:ClearAllPoints()
    strip.alerts:SetPoint("BOTTOMRIGHT", -PAD_R - 4, stack and 9 or 15)
    strip.caption:ClearAllPoints()
    if tight then strip.caption:SetPoint("BOTTOMRIGHT", strip.alerts, "TOPRIGHT", 0, 4)
    else strip.caption:SetPoint("RIGHT", strip.alerts, "LEFT", -10, 0) end
    if strip.link then
        strip.link:ClearAllPoints()
        if stack then strip.link:SetPoint("TOPRIGHT", -PAD_R, -15)
        else strip.link:SetPoint("RIGHT", strip.caption, "LEFT", -12, 0) end
    end
    local what = ""
    if soonRow then
        local x = 100 + K.TextWidth(when, 16) + 10
        local room = width - x - (stack and 0 or controls) - PAD_R - 14 - linkW
        local name = soonRow.name or "?"
        what = K.PickFit(room, 12, name .. "  ·  " .. (soonWho or "?"), name)
    end
    strip.what:SetText(what)
end

local function newEmpty(page, strip)
    local e = CreateFrame("Frame", nil, page)
    e:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -GAP)
    e:SetPoint("RIGHT", page, "RIGHT", -18, 0)
    e:SetHeight(120)
    K.Surface(e, "panel", 0.97, "borderDim", 1)
    e.title = K.T(e, 12, "accent", "CENTER", true)
    e.title:SetPoint("CENTER", 0, 10)
    e.title:SetText("No cooldowns yet")
    e.line = K.T(e, 11, "dim", "CENTER", true)
    e.line:SetPoint("TOPLEFT", e, "LEFT", 16, -8)
    e.line:SetPoint("TOPRIGHT", e, "RIGHT", -16, -8)
    e.line:SetWordWrap(true)
    e.line:SetText("Mooncloth, transmutes and the Salt Shaker appear here.")
    e:Hide()
    return e
end

function Addon.CreateCooldownsPage(page)
    local strip = newStrip(page)
    local scroll = Addon.ProfScroll(page)
    scroll:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -GAP)
    scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    local body = scroll.content
    local empty = newEmpty(page, strip)
    local cards = {}
    local ticker
    local function paint()
        if not page:IsVisible() then return end
        local now = time()
        local W = math.max(300, (scroll:GetWidth() or 600) - 4)
        body:SetWidth(W)
        local list, y = CD.Cards(), 0
        local L = columns(list, W)
        paintStrip(strip, list, now, L)
        for i, d in ipairs(list) do
            local c = cards[i] or newCard(body)
            cards[i] = c
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -y)
            c:SetWidth(W)
            local head = paintHead(c, d, W)
            for j, row in ipairs(d.rows) do
                local r = c.rows[j] or newRow(c)
                c.rows[j] = r
                r:ClearAllPoints()
                r:SetPoint("TOPLEFT", 0, -(head + 2 + (j - 1) * L.row))
                r:SetPoint("RIGHT", c, "RIGHT", 0, 0)
                paintRow(r, row, d, now, L, j == 1)
                r:Show()
            end
            for j = #d.rows + 1, #c.rows do c.rows[j]:Hide() end
            local h = head + 4 + #d.rows * L.row
            c:SetHeight(h)
            c:Show()
            y = y + h + GAP
        end
        for i = #list + 1, #cards do cards[i]:Hide() end
        body:SetHeight(math.max(1, y))
        empty:SetShown(#list == 0)
    end
    CD.OnChange(function() if page:IsVisible() then paint() end end)
    local PG = Addon.ProfGuide
    if PG and PG.OnItemInfo then PG.OnItemInfo(function() if page:IsVisible() then paint() end end) end
    page:HookScript("OnShow", function()
        if Addon.Linked then Addon.Linked.Look() end
        paint()
        if not ticker then ticker = C_Timer.NewTicker(30, paint) end
    end)
    page:HookScript("OnHide", function() if ticker then ticker:Cancel() ticker = nil end end)
    scroll:HookScript("OnSizeChanged", function() if page:IsVisible() then paint() end end)
end
