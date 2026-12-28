local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.Guild) then return end
local D = Addon.ProfessionData
if not (D and D.recipes and D.profs) then return end

-- The recipe side of guild professions: turns the recipes a character knows into a few dozen
-- characters to send, and turns what a guildmate sent back into recipes from the recipe list.
local G = Addon.Guild
local GR = {}
Addon.GuildRecipes = GR

local enc, hash, ALPHABET, VALUE = G.Enc, G.Hash, G.ALPHABET, G.VALUE

local slugOf = {}
for _, p in ipairs(D.profs) do
    for _, q in ipairs(G.PROFS) do
        if q.id == p.id then slugOf[q.code] = p.slug end
    end
end

-- a profession's recipes in a fixed order (by spell), so a position means the same recipe to everyone
-- with the same recipe list. sig tells two lists apart.
local index = {}
local function indexOf(code)
    local ix = index[code]
    if ix then return ix end
    local slug = slugOf[code]
    local list = slug and D.recipes[slug]
    if type(list) ~= "table" then return nil end
    ix = { order = {}, pos = {}, byName = {}, byItem = {}, slug = slug }
    for _, rec in ipairs(list) do
        if type(rec.s) == "number" and not ix.pos[rec.s] then
            ix.order[#ix.order + 1] = rec
            ix.pos[rec.s] = true
        end
    end
    table.sort(ix.order, function(a, b) return a.s < b.s end)
    local ids = {}
    for i, rec in ipairs(ix.order) do
        ix.pos[rec.s] = i
        ids[i] = rec.s
        if type(rec.n) == "string" then
            local lower = rec.n:lower()
            ix.byName[lower] = ix.byName[lower] or rec
        end
        if rec.i then ix.byItem[rec.i] = ix.byItem[rec.i] or rec end
    end
    ix.sig = enc(hash(table.concat(ids, ",")) % 16777216, 4)
    index[code] = ix
    return ix
end
function GR.Sig(code) local ix = indexOf(code) return ix and ix.sig or nil end
function GR.Total(code) local ix = indexOf(code) return ix and #ix.order or 0 end

local function byLevel(a, b)
    local la, lb = a.k and a.k[1] or 999, b.k and b.k[1] or 999
    if la ~= lb then return la < lb end
    return (a.n or "") < (b.n or "")
end

-- positions as a row of bits, six to a character
local function toBits(ix, has)
    local out = {}
    for c = 1, math.ceil(#ix.order / 6) do
        local v = 0
        for j = 5, 0, -1 do
            v = v * 2 + (has[(c - 1) * 6 + j + 1] and 1 or 0)
        end
        out[c] = ALPHABET:sub(v + 1, v + 1)
    end
    return (table.concat(out):gsub("0+$", ""))
end
-- the spells themselves, each as the step up from the one before: any recipe list can read this
-- extra: spells this list doesn't have (recipes newer than it), sent along so a newer list can read them
local function toList(ix, has, extra)
    local spells = {}
    for i, rec in ipairs(ix.order) do if has[i] then spells[#spells + 1] = rec.s end end
    for sp in pairs(extra or {}) do spells[#spells + 1] = sp end
    table.sort(spells)
    local out, last = {}, 0
    for _, spell in ipairs(spells) do
        if spell > last then
            local n = spell - last
            last = spell
            repeat
                local d = n % 32
                n = (n - d) / 32
                if n > 0 then d = d + 32 end
                out[#out + 1] = ALPHABET:sub(d + 1, d + 1)
            until n == 0
        end
    end
    return table.concat(out)
end

-- what one of my characters knows of a profession, ready to send. key is how FojjiCore: Professions
-- files that character; localName is what the game calls the profession in this language.
local own = {}
function GR.Own(key, code, localName)
    local ix = indexOf(code)
    if not (ix and key) then return nil end
    local all = FojjiCoreDB and FojjiCoreDB.professions
    local store = type(all) == "table" and all[key]
    if type(store) ~= "table" then return nil end
    local e = (localName and store[localName]) or store[G.ByCode[code].name]
    if type(e) ~= "table" or type(e.list) ~= "table" then return nil end
    local tag = key .. ":" .. code
    local c = own[tag]
    if c and c.src == e.list and c.n == #e.list and c.t == e.t then return c.info end
    local has, extra, n = {}, 0, 0
    local newer = {}
    for _, r in ipairs(e.list) do
        if type(r) == "table" then
            -- by spell when the game gave one; else by name, with the item settling two recipes of one name
            local named = type(r.name) == "string" and ix.byName[r.name:lower()]
            local made = r.item and ix.byItem[r.item]
            local rec = (type(r.spell) == "number" and ix.pos[r.spell] and ix.order[ix.pos[r.spell]])
                or (named and made and named ~= made and type(made.n) == "string" and made.n:lower() == r.name:lower() and made)
                or named or made
            if rec then
                if not has[ix.pos[rec.s]] then has[ix.pos[rec.s]] = true n = n + 1 end
            else
                extra = extra + 1
                if type(r.spell) == "number" and r.spell > 0 and r.spell < 33554432 then newer[r.spell] = true end
            end
        end
    end
    local info
    if n > 0 or next(newer) then
        local recs, set = {}, {}
        for i, rec in ipairs(ix.order) do
            if has[i] then recs[#recs + 1] = rec set[rec.s] = true end
        end
        table.sort(recs, byLevel)
        local list = toList(ix, has, newer)
        local h = enc(hash(list) % 262144, 3)
        if h == "000" then h = "001" end
        info = { hash = h, list = list, bits = toBits(ix, has), extra = extra, n = n, recs = recs, set = set }
    end
    own[tag] = { src = e.list, n = #e.list, t = e.t, info = info }
    return info
end

-- what a guildmate sent, as recipes. nil when it was packed against a different recipe list.
local decoded, decodedCount = {}, 0
local function decode(code, k)
    local ix = indexOf(code)
    if not ix or type(k) ~= "string" then return nil end
    local form, data = k:match("^([^:]+):(.*)$")
    if not form then return nil end
    local recs, set = {}, {}
    local function take(rec)
        if rec and not set[rec.s] then set[rec.s] = true recs[#recs + 1] = rec end
    end
    if form == "L" then
        local spell, n, mult = 0, 0, 1
        for i = 1, #data do
            local v = VALUE[data:sub(i, i)]
            if not v or mult > 33554432 then return nil end
            n = n + (v % 32) * mult
            if v >= 32 then
                mult = mult * 32
            else
                spell = spell + n
                n, mult = 0, 1
                local pos = ix.pos[spell]
                if pos then take(ix.order[pos]) end
            end
        end
    elseif form:sub(1, 1) == "B" then
        if form:sub(2) ~= ix.sig then return nil end
        for c = 1, #data do
            local v = VALUE[data:sub(c, c)]
            if not v then return nil end
            for j = 0, 5 do
                if v % 2 == 1 then take(ix.order[(c - 1) * 6 + j + 1]) end
                v = (v - v % 2) / 2
            end
        end
    else
        return nil
    end
    table.sort(recs, byLevel)
    return { recs = recs, set = set }
end
local function decodedFor(code, k)
    local tag = code .. k
    local d = decoded[tag]
    if d == nil then
        if decodedCount > 600 then decoded, decodedCount = {}, 0 end
        d = decode(code, k) or false
        decoded[tag] = d
        decodedCount = decodedCount + 1
    end
    return d or nil
end
function GR.Decode(code, k)
    local d = decodedFor(code, k)
    return d and d.recs or nil
end
-- does what they sent include this recipe?
function GR.Has(code, k, spell)
    local d = decodedFor(code, k)
    return d and d.set[spell] and true or false
end

-- recipes whose name has the text in it, across every profession
function GR.Find(text, max)
    local out = {}
    if type(text) ~= "string" then return out end
    text = text:lower()
    if #text < 2 then return out end
    max = max or 12
    for _, prof in ipairs(G.PROFS) do
        local ix = indexOf(prof.code)
        for _, rec in ipairs(ix and ix.order or {}) do
            if type(rec.n) == "string" and rec.n:lower():find(text, 1, true) then
                out[#out + 1] = { code = prof.code, rec = rec }
            end
        end
    end
    table.sort(out, function(a, b)
        -- names that start with the text first
        local sa, sb = a.rec.n:lower():sub(1, #text) == text, b.rec.n:lower():sub(1, #text) == text
        if sa ~= sb then return sa end
        return a.rec.n < b.rec.n
    end)
    local total = #out
    for i = #out, max + 1, -1 do out[i] = nil end
    return out, total
end

local function itemName(id)
    local PG = Addon.ProfGuide
    if PG and PG.ItemName then return PG.ItemName(id) end
    local d = D.items and D.items[id]
    return d and d[1] or ("item " .. id)
end
-- a recipe the way a list shows it
function GR.View(code, rec)
    local PG = Addon.ProfGuide
    local slug = slugOf[code]
    local v = { name = rec.n or "?", item = rec.i, spell = rec.s, level = rec.k and rec.k[1], made = rec.c, reagents = {} }
    v.icon = (PG and PG.ItemIcon and PG.ItemIcon(rec.i, slug)) or G.ByCode[code].icon
    v.quality = rec.i and ((PG and PG.ItemQuality and PG.ItemQuality(rec.i)) or 1) or nil
    local rg = rec.rg or {}
    for i = 1, #rg, 2 do
        v.reagents[#v.reagents + 1] = { id = rg[i], count = rg[i + 1] or 1, name = itemName(rg[i]) }
    end
    return v
end

if Addon.Recipes and Addon.Recipes.OnChange then
    Addon.Recipes.OnChange(function() G.Changed() end)
end

-- ---------------------------------------------------------------------------------------------
-- who in the guild can make what: one index from item, spell and recipe item to the crafters,
-- built the first time it's needed after the guild's data changed
-- ---------------------------------------------------------------------------------------------
local index_, indexGen
local lines, linesGen = {}, nil
local function crafterIndex()
    if index_ and indexGen == G.dataGen then return index_ end
    local ix = { item = {}, spell = {}, formula = {}, n = 0 }
    local me = G.MyKey()
    local function add(map, id, c)
        if not id then return end
        local list = map[id]
        if not list then list = {} map[id] = list end
        if list[#list] ~= c then list[#list + 1] = c end
    end
    local members = G.Members()
    table.sort(members, function(a, b) return a.name < b.name end)
    for _, e in ipairs(members) do
        -- the character you're on is left out: you know what you can make
        if e.key ~= me then
            for _, prof in ipairs(G.PROFS) do
                local p = e.p[prof.code]
                local recs = p and G.Recipes(e.key, prof.code)
                if recs then
                    local c = { key = e.key, name = e.name, class = e.class, main = e.main, mainKey = e.mainKey, mine = e.mine, code = prof.code, rank = p.r }
                    ix.n = ix.n + 1
                    for _, rec in ipairs(recs) do
                        add(ix.spell, rec.s, c)
                        add(ix.item, rec.i, c)
                        add(ix.formula, rec.b, c)
                    end
                end
            end
        end
    end
    index_, indexGen = ix, G.dataGen
    return ix
end
-- the crafters of an item ("item"), a recipe by its spell ("spell") or the people who know what a
-- recipe item teaches ("formula"). The list is shared: don't change it.
function GR.Crafters(kind, id)
    if not id then return nil end
    local map = crafterIndex()[kind]
    return map and map[id] or nil
end
function GR.CraftersOf(rec) return rec and GR.Crafters("spell", rec.s) or nil end
function GR.AnyCrafters() return crafterIndex().n > 0 end

-- crisp dots in one style: online, reachable through their owner, offline
local DOT = "|TInterface\\AddOns\\FojjiCore\\textures\\UI\\ui-disc:8:8:0:0:32:32:0:32:0:32:%d:%d:%d|t"
local ICON = { on = DOT:format(84, 214, 112), via = DOT:format(240, 176, 64), off = DOT:format(110, 114, 122) }
local function coloured(c) return G.ClassText(c.name, c.class) end
-- online first, then those whose owner is on, then the rest; each with how they're reachable
function GR.Sorted(list)
    local out, on, via = {}, 0, 0
    for pass = 1, 3 do
        for _, c in ipairs(list or {}) do
            local online, through = G.Online(c.key, c.mainKey)
            local state = online and 1 or (through and 2 or 3)
            if state == pass then
                out[#out + 1] = { c = c, state = state == 1 and "on" or (state == 2 and "via" or "off") }
                if state == 1 then on = on + 1 elseif state == 2 then via = via + 1 end
            end
        end
    end
    return out, on, via
end
local function nameOf(s)
    return ICON[s.state] .. " " .. coloured(s.c) .. (s.c.mine and " |cff8a8f98(yours)|r" or "")
end
GR.CrafterName = nameOf

-- the tooltip line for an item or spell, worked out once and kept until the guild's data or who is online changes
local function lineFor(kind, id)
    if linesGen ~= G.gen then lines, linesGen = {}, G.gen end
    local tag = kind .. id
    local l = lines[tag]
    if l == nil then
        l = false
        local list = GR.Crafters(kind, id)
        if list and #list > 0 then
            local sorted = GR.Sorted(list)
            local n = #sorted
            -- one crafter by name; more than that, just how many, so the tooltip stays narrow
            local right = n == 1 and nameOf(sorted[1]) or nil
            local left
            if kind == "formula" then
                left = n == 1 and "Known in guild" or ("Known by " .. n .. " guildmates")
            else
                left = n == 1 and "Guild crafter" or ("Multiple guild crafters (" .. n .. ")")
            end
            l = { left, right }
        end
        lines[tag] = l
    end
    return l or nil
end
GR.TooltipLine = lineFor

if Addon.Tooltips and Addon.Tooltips.Register then
    local TT = Addon.Tooltips
    TT.Register({ key = "guildCrafters", group = "Items", order = 45, kind = "item", kinds = { spell = true }, default = true,
        label = "Guild crafters",
        add = function(tooltip, what)
            local did = false
            if what.spell then
                local l = lineFor("spell", what.spell)
                if l then TT.Line(tooltip, l[1], l[2]) did = true end
                return did
            end
            local l = lineFor("item", what.id)
            if l then TT.Line(tooltip, l[1], l[2]) did = true end
            l = lineFor("formula", what.id)
            if l then TT.Line(tooltip, l[1], l[2]) did = true end
            return did
        end })
end
function GR.TooltipsOn() return Addon.Tooltips ~= nil and Addon.Tooltips.IsOn("guildCrafters") end
function GR.SetTooltips(on) if Addon.Tooltips then Addon.Tooltips.Set("guildCrafters", on) end end

-- A small chip for a recipe row: how many guildmates can make it, lit when one of them is on.
-- Hover for the names, click to see them in the Guild tab.
local chipW, chipFont
function GR.Chip(parent)
    local K = Addon.UIKit
    if chipFont ~= K.FONT then chipW, chipFont = nil, K.FONT end
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    K.Surface(b, "field", 1, "borderDim")
    b.dot = b:CreateTexture(nil, "ARTWORK")
    b.dot:SetTexture(K.WHITE)
    b.dot:SetSize(6, 6)
    b.dot:SetPoint("LEFT", 6, 0)
    b.text = K.T(b, 11, "text", "RIGHT", true)
    b.text:SetPoint("RIGHT", -5, 0)
    if not chipW then
        b.text:SetText("88")
        local w = (b.text.GetUnboundedStringWidth and b.text:GetUnboundedStringWidth()) or b.text:GetStringWidth() or 0
        if w < 8 then w = 16 end
        chipW = math.ceil(w) + 6 + 6 + 5 + 5
    end
    b:SetWidth(chipW)
    function b:Set(list, rec)
        if not list or #list == 0 then self.list = nil self:Hide() return false end
        self.list, self.rec = list, rec
        local sorted, on, via = GR.Sorted(list)
        self.sorted = sorted
        self.text:SetText(#list > 99 and "99" or tostring(#list))
        if on > 0 then self.dot:SetVertexColor(0.30, 0.85, 0.42, 1)
        elseif via > 0 then self.dot:SetVertexColor(1.00, 0.76, 0.22, 1)
        else self.dot:SetVertexColor(0.36, 0.38, 0.42, 1) end
        self:Show()
        return true
    end
    b:SetScript("OnEnter", function(self)
        self.bd:Set("accent", 1)
        if not (GameTooltip and self.sorted) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Addon.TrText(#self.sorted == 1 and "Guild crafter" or (#self.sorted .. " guild crafters")), 1, 1, 1)
        for i, s in ipairs(self.sorted) do
            if i > 12 then GameTooltip:AddLine(Addon.TrText("and " .. (#self.sorted - 12) .. " more"), 0.6, 0.62, 0.66) break end
            GameTooltip:AddDoubleLine(Addon.TrText(nameOf(s) .. (s.c.main and not s.c.mine and (" |cff8a8f98" .. s.c.main .. "|r") or "")),
                Addon.TrText(tostring(s.c.rank or "")), 1, 1, 1, 0.85, 0.87, 0.9)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self.bd:Set("borderDim", 1)
        if GameTooltip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self)
        if GameTooltip then GameTooltip:Hide() end
        if Addon.OpenGuild and self.rec then Addon.OpenGuild(self.rec.n or self.rec.name, self) end
    end)
    b:Hide()
    return b
end
GR.ChipWidth = function() return chipW or 34 end

-- the recipe an entry from your own recipe list (name, item, spell) is, in any profession
function GR.Match(entry)
    if type(entry) ~= "table" then return nil end
    for _, prof in ipairs(G.PROFS) do
        local ix = indexOf(prof.code)
        if ix then
            local rec = (type(entry.spell) == "number" and ix.pos[entry.spell] and ix.order[ix.pos[entry.spell]])
                or (entry.item and ix.byItem[entry.item])
                or (type(entry.name) == "string" and ix.byName[entry.name:lower()])
            if rec then return rec, prof.code end
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- The guild bank. The game only shows it while it's open, so what it holds is noted whenever you
-- open it (each tab as the game sends it), kept per guild with the time. Where the game has no
-- guild bank functions none of this does anything, and nothing is shown.
-- ---------------------------------------------------------------------------------------------
local function secretV(v) return issecretvalue ~= nil and issecretvalue(v) == true end
function GR.BankSupported()
    return GetGuildBankItemLink ~= nil and GetGuildBankItemInfo ~= nil and GetNumGuildBankTabs ~= nil
end
local function bankStore(create)
    local guild = G.GuildName()
    if not guild then return nil end
    local db = G.Settings()
    if type(db.bank) ~= "table" then
        if not create then return nil end
        db.bank = {}
    end
    local key = ((GetRealmName and GetRealmName()) or "") .. "/" .. guild
    if type(db.bank[key]) ~= "table" then
        if not create then return nil end
        db.bank[key] = { tabs = {} }
    end
    return db.bank[key]
end
local bankOpen, bankTotals = false, nil
local function readBank()
    if not (bankOpen and GR.BankSupported()) then return end
    local n = GetNumGuildBankTabs()
    if type(n) ~= "number" or n <= 0 then return end
    local store = bankStore(true)
    if not store then return end
    store.n = n
    local slots = tonumber(MAX_GUILDBANK_SLOTS_PER_TAB) or 98
    local current = GetCurrentGuildBankTab and GetCurrentGuildBankTab() or nil
    for tab = 1, math.min(n, 12) do
        local viewable = true
        if GetGuildBankTabInfo then
            local _, _, can = GetGuildBankTabInfo(tab)
            if can == false then viewable = false end
        end
        if viewable then
            local items, any = {}, false
            for slot = 1, slots do
                local link = GetGuildBankItemLink(tab, slot)
                if type(link) == "string" and not secretV(link) then
                    local id = tonumber(link:match("item:(%d+)"))
                    local _, count = GetGuildBankItemInfo(tab, slot)
                    if id then
                        items[id] = (items[id] or 0) + ((type(count) == "number" and not secretV(count)) and count or 1)
                        any = true
                    end
                end
            end
            -- a tab the game hasn't sent yet reads as empty, so "empty" is only believed of the tab on show
            if any or tab == current then store.tabs[tab] = { t = time(), items = items } end
        else
            store.tabs[tab] = nil
        end
    end
    for tab in pairs(store.tabs) do if type(tab) ~= "number" or tab > n then store.tabs[tab] = nil end end
    bankTotals = nil
    G.gen = (G.gen or 0) + 1
end
local function totals()
    if bankTotals then return bankTotals end
    local store = bankStore(false)
    if not store or type(store.tabs) ~= "table" or not next(store.tabs) then return nil end
    local t = { items = {}, seen = 0, n = store.n or 0, at = nil }
    for _, tab in pairs(store.tabs) do
        if type(tab) == "table" and type(tab.items) == "table" then
            t.seen = t.seen + 1
            if not t.at or (tab.t or 0) < t.at then t.at = tab.t or 0 end
            for id, count in pairs(tab.items) do t.items[id] = (t.items[id] or 0) + count end
        end
    end
    if t.seen == 0 then return nil end
    bankTotals = t
    return t
end
-- what the guild bank held when last looked at: nil when it never was (or the game has no guild bank)
function GR.BankInfo()
    if not GR.BankSupported() then return nil end
    local t = totals()
    if not t then return nil end
    return { at = t.at, seen = t.seen, tabs = t.n }
end
function GR.BankCount(id)
    if not GR.BankSupported() then return nil end
    local t = totals()
    if not t then return nil end
    return t.items[id] or 0
end
function GR.BankForget() bankTotals = nil end
-- how many of something you have yourself (bags, and your bank as last seen)
function GR.Have(id)
    local PG = Addon.ProfGuide
    if PG and PG.Have then return PG.Have(id) end
    return nil
end
do
    local f = CreateFrame("Frame")
    local pending = false
    local function soon()
        if pending then return end
        pending = true
        C_Timer.After(0.5, function() pending = false pcall(readBank) end)
    end
    local function opened()
        bankOpen = true
        -- ask for the other tabs too, a little apart: the game only sends the one on show by itself
        if QueryGuildBankTab and GetNumGuildBankTabs then
            local n = GetNumGuildBankTabs()
            for tab = 1, math.min(type(n) == "number" and n or 0, 12) do
                C_Timer.After(0.4 * tab, function() if bankOpen then pcall(QueryGuildBankTab, tab) end end)
            end
        end
        soon()
    end
    for _, e in ipairs({ "GUILDBANKFRAME_OPENED", "GUILDBANKFRAME_CLOSED", "GUILDBANKBAGSLOTS_CHANGED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
        pcall(f.RegisterEvent, f, e)
    end
    f:SetScript("OnEvent", function(_, event, kind)
        if not GR.BankSupported() then return end
        local banker = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker
        if event == "GUILDBANKFRAME_OPENED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" and banker and kind == banker) then
            opened()
        elseif event == "GUILDBANKFRAME_CLOSED" or (event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" and banker and kind == banker) then
            bankOpen = false
        elseif event == "GUILDBANKBAGSLOTS_CHANGED" then
            if not bankOpen and _G.GuildBankFrame and _G.GuildBankFrame.IsShown and _G.GuildBankFrame:IsShown() then bankOpen = true end
            if bankOpen then soon() end
        end
    end)
end
