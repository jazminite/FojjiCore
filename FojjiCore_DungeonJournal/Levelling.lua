local Addon = FojjiCoreNS
if not (Addon and Addon.IsForever and Addon.ForeverModules ~= false and Addon.DJ) then return end
local FDJ = Addon.DJ
local Kit, C, L = FDJ.Kit, FDJ.Colors, FDJ.L
local RGB = Kit.RGB

local Lev = {}
FDJ.Levelling = Lev
Addon.Levelling = Lev

local function readable(v) return not (issecretvalue and issecretvalue(v)) end
local function int(v, lo, hi) return readable(v) and type(v) == "number" and v >= lo and v <= hi and v == math.floor(v) end
local function short(v)
    if v >= 1000000 then return (("%.1f"):format(v / 1000000):gsub("%.0$", "")) .. "m" end
    if v >= 1000 then return (("%.1f"):format(v / 1000):gsub("%.0$", "")) .. "k" end
    return tostring(v)
end
local function clock(sec)
    sec = math.max(0, math.floor(sec + 0.5))
    if sec >= 3600 then return ("%d:%02d:%02d"):format(sec / 3600, (sec % 3600) / 60, sec % 60) end
    return ("%d:%02d"):format(sec / 60, sec % 60)
end
local function classColor(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if c then return { c.r, c.g, c.b } end
    return C.text
end
local function opt(k) return FDJ:Option(k) end
local function inGroup() return IsInGroup() and (tonumber(GetNumGroupMembers()) or 0) > 1 end
local function raidHidden() return IsInRaid() and not opt("levRaid") end

local function localRealm()
    local r = GetNormalizedRealmName and GetNormalizedRealmName()
    if not readable(r) or type(r) ~= "string" or r == "" then r = GetRealmName() end
    if readable(r) and type(r) == "string" and r ~= "" then return r end
end
local function displayKey(name, realm)
    if not readable(name) or type(name) ~= "string" or name == "" then return end
    if name:find("-", 1, true) then return name end
    if not readable(realm) then return end
    if not realm or realm == "" then realm = localRealm() end
    if type(realm) ~= "string" then return end
    return name .. "-" .. realm:gsub("%s", "")
end
-- one key per player whatever form the name comes in ("Drmz Xs", "DrmzXs-Realm", with or without a realm):
-- WoW Forever doesn't give addons the realm name, so the realm is left out and names match on their own
local function key(name)
    if not readable(name) or type(name) ~= "string" or name == "" then return nil end
    local bare = name:gsub("%-.*$", ""):gsub("%s", ""):lower()
    return bare ~= "" and bare or nil
end
-- a unit's whole name as one string ("Fojji Meow"): WoW Forever gives addons no realm, and
-- characters often share a first name, so nothing is ever cut from it
local function unitIdentity(unit)
    local name = Addon.FullName and Addon.FullName(unit)
    if not name then
        local first = UnitName(unit)
        if not readable(first) or type(first) ~= "string" or first == "" then return end
        name = first
    end
    return key(name), displayKey(name) or name
end
local myKey
local function selfKey()
    if myKey then return myKey end
    local k = unitIdentity("player")
    -- the name can be incomplete before login finishes, so it's only kept once the game says it's ready
    if k and IsLoggedIn and IsLoggedIn() then myKey = k end
    return k
end

local function capped()
    local level = UnitLevel("player")
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    return type(level) == "number" and readable(level) and level >= cap
end
Lev.Capped = capped
local function goldOn() local G = FDJ.GoldRate return G and G.Enabled and G.Enabled() or false end
-- Each panel decides for itself whether it's wanted; the window is there while any of them is.
local CAMP_WHEN = { always = true, level = true, never = true }
local function campWhen() local m = opt("campWhen") return CAMP_WHEN[m] and m or "level" end
local function xpWant() return not capped() and opt("xpShow") ~= false end
local function campWant() local m = campWhen() return m == "always" or (m == "level" and not capped()) end
local function off() return not (xpWant() or campWant() or goldOn()) end
-- Campfires not wanted: no camp scanning or sharing
local function campOff() return not campWant() end
-- the window is worth showing solo too, so it doesn't wait for a group: at max level for gold per
-- hour or Campfires, and at any level with Campfires or gold per hour set to Always
local function goldAlways() local G = FDJ.GoldRate return G and G.Mode and G.Mode() == "always" and goldOn() or false end
local function soloOpen() return campWhen() == "always" or goldAlways() or (capped() and (goldOn() or campWant())) end

local showing

local function firstName(full) return (full or "?"):match("^%s*([^%s%-]+)") or full end

local XP_PREFIX = "FOJJI_GXP_V2"
local xp = { members = {}, party = {}, roster = {}, lastSent = {}, lastSentAt = {}, lastReply = {}, dirty = true }
local function gap(ch)
    -- in a fight every kill moves your XP; the group only needs to hear it every couple of seconds
    if ch ~= "GUILD" then return InCombatLockdown() and 2 or 0.5 end
    local _, online = GetNumGuildMembers()
    return math.max(30, math.min(300, (tonumber(online) or 0) * 0.5))
end

local function observe(k, level)
    if not k then return end
    local d = xp.members[k]
    if not d then d = {} xp.members[k] = d end
    if int(level, 1, 1000) and (not d.level or level > d.level) then
        d.level, d.xpLevel, d.xp, d.max = level, nil, nil, nil
    end
    return d
end

local function xpChannels()
    local list = {}
    local group = FDJ.GroupChannel()
    if group then list[#list + 1] = group end
    if IsInGuild() and not opt("levPartyOnly") then list[#list + 1] = "GUILD" end
    return list
end

local function transmit(prefix, msg, channel)
    if FDJ.Quiet() or FDJ.ChatLocked() then return false end
    local fn = C_ChatInfo and (C_ChatInfo.SendAddonMessageLogged or C_ChatInfo.SendAddonMessage)
    if not fn then return false end
    local ok, res = pcall(fn, prefix, msg, channel)
    return ok and (res == nil or res == true or (Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.Success))
end

local function readSelf()
    local k = selfKey()
    local level, have, need = UnitLevel("player"), UnitXP("player"), UnitXPMax("player")
    if not k or not int(level, 1, 1000) or not int(have, 0, 1e10) or not int(need, 0, 1e10) then return end
    local d = observe(k, level)
    d.xpLevel, d.xp, d.max, d.updated = level, have, need, GetServerTime()
    return d, k
end

local sendXP
function sendXP(force, only)
    if FDJ.Quiet() then return end
    local d = readSelf()
    if not d then return end
    local msg = ("X1;%d;%d;%d"):format(d.level, d.xp, d.max)
    local now = GetTime()
    for _, ch in ipairs(xpChannels()) do
        if (not only or only == ch) and (force or xp.lastSent[ch] ~= msg) then
            if force or now - (xp.lastSentAt[ch] or -999) >= gap(ch) then
                if transmit(XP_PREFIX, msg, ch) then xp.lastSent[ch], xp.lastSentAt[ch] = msg, now end
            elseif not xp.pending then
                xp.pending = true
                C_Timer.After(gap(ch) - (now - xp.lastSentAt[ch]) + 0.1, function()
                    xp.pending = nil
                    if not capped() then sendXP(false) end
                end)
            end
        end
    end
end

local function refreshRoster()
    if not xp.dirty then return end
    xp.dirty = false
    xp.party = {}
    local function add(unit)
        if not UnitExists(unit) then return end
        local k, disp = unitIdentity(unit)
        if not k then return end
        local _, class = UnitClass(unit)
        observe(k, UnitLevel(unit))
        xp.party[k] = { key = k, name = disp, class = readable(class) and class or nil, online = UnitIsConnected(unit) and true or false }
    end
    add("player")
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do add("raid" .. i) end
    elseif IsInGroup() then
        for i = 1, GetNumSubgroupMembers() do add("party" .. i) end
    end
    if not (not opt("levPartyOnly") and IsInGuild()) then
        xp.roster = {}
        xp.onlineSum, xp.onlineCount = 0, 0
        return
    end
    if not xp.snapGuild then return end
    xp.snapGuild = nil
    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
    local roster, hidden, online60, total = {}, false, 0, GetNumGuildMembers() or 0
    local sum, count = 0, 0
    for i = 1, total do
        local name, _, _, level, _, _, _, _, online, _, class = GetGuildRosterInfo(i)
        if not (readable(online) and readable(level) and readable(name)) then
            hidden = true
        elseif online and type(level) == "number" then
            sum, count = sum + level, count + 1
            if level >= cap then
                online60 = online60 + 1
            else
                -- a name the realm lookup can't place still gets listed under its plain name
                local k = key(name) or (type(name) == "string" and name ~= "" and name:gsub("%s", ""):lower()) or nil
                if k then
                    observe(k, level)
                    roster[k] = { key = k, name = displayKey(name) or name, class = readable(class) and class or nil, online = true }
                end
            end
        end
    end
    -- in a dungeon the game can hide the roster: keep the list from before rather than emptying it
    if hidden and not next(roster) and next(xp.roster or {}) then return end
    if count > 0 or not hidden then xp.onlineSum, xp.onlineCount = sum, count end
    -- guildmates heard from over addon messages stay listed too
    for k, m in pairs(xp.roster or {}) do
        if m.heard and not roster[k] then roster[k] = m end
    end
    xp.roster = roster
    xp.guildAtMax, xp.guildEmpty = online60, total == 0
end

local function receiveXP(msg, channel, sender)
    if not (readable(msg) and readable(channel) and readable(sender)) or type(msg) ~= "string" or #msg > 80 then return end
    local from = key(sender)
    if not from or from == selfKey() then return end
    if channel == "GUILD" then
        if not (not opt("levPartyOnly") and IsInGuild()) then return end
    elseif channel ~= FDJ.GroupChannel() then
        return
    end
    if msg == "Q1" then
        if channel == "GUILD" or GetTime() - (xp.lastReply[channel] or -60) < 5 then return end
        xp.lastReply[channel] = GetTime()
        C_Timer.After(0.2 + math.random() * 0.6, function() sendXP(true, channel) end)
        return
    end
    local level, have, need = msg:match("^X1;(%d+);(%d+);(%d+)$")
    level, have, need = tonumber(level), tonumber(have), tonumber(need)
    if not (int(level, 1, 1000) and int(have, 0, 1e10) and int(need, 0, 1e10)) or have > need then return end
    local d = observe(from, level)
    if level < (d.level or 0) then return end
    d.xpLevel, d.xp, d.max, d.updated = level, have, need, GetServerTime()
    if channel == "GUILD" then
        if level >= (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) then return end
        if not xp.roster[from] then xp.roster[from] = { key = from, name = sender, online = true, heard = true } end
        if not (showing("XP") and Lev.GuildCounts(from, d)) then return end
    end
    if showing("XP") then Lev.Refresh() end
end

local CAMP_PREFIX = "FojjiCamp2"
local CAMP_BUFF = 1229741
local CAMP_CD = 3600
local CAMPFIRES = { 279982, 279974, 279961, 279981 }
local TIERS = { 20, 140, 300 }
local CATALOG = {
    { "Alchemy", 171, "Trade_Alchemy", { { 279956, 1 }, { 279970, 2 }, { 279990, 3 } } },
    { "Blacksmithing", 164, "Trade_BlackSmithing", { { 279944, 1 }, { 279988, 2 }, { 279955, 3 } } },
    { "Enchanting", 333, "Trade_Engraving", { { 279976, 1 }, { 279985, 2 }, { 279987, 3 } } },
    { "Engineering", 202, "Trade_Engineering", { { 279950, 1 }, { 279949, 2 }, { 279989, 3 } } },
    { "Herbalism", 182, "Trade_Herbalism", { { 279962, 1 }, { 279964, 2 }, { 279947, 3 } } },
    { "Leatherworking", 165, "Trade_LeatherWorking", { { 279978, 1 }, { 279941, 2 }, { 279945, 3 } } },
    { "Mining", 186, "Trade_Mining", { { 279960, 1 }, { 279948, 2 }, { 279952, 3 } } },
    { "Skinning", 393, "INV_Misc_Pelt_Wolf_01", { { 279979, 1 }, { 279969, 2 }, { 279938, 3 } } },
    { "Tailoring", 197, "Trade_Tailoring", { { 279972, 1 }, { 279973, 1 }, { 279943, 2 }, { 279959, 3 } } },
    { "First Aid", 129, "Spell_Holy_SealOfSacrifice", { { 279968, 1 }, { 279940, 2 }, { 279951, 3 } } },
    { "Fishing", 356, "Trade_Fishing", { { 279967, 1 }, { 279965, 2 }, { 279966, 3 } } },
}
local ITEMS, SKILL = {}, {}
for index, prof in ipairs(CATALOG) do
    SKILL[prof[2]] = index
    for _, item in ipairs(prof[4]) do
        item.flag = 2 ^ #ITEMS
        ITEMS[#ITEMS + 1] = item
    end
end
local MAXMASK = 2 ^ #ITEMS - 1

local camp = { members = {}, useSpells = {}, last = nil }

local function countItem(id)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, false, false, false, false)
    return readable(n) and type(n) == "number" and n or 0
end

local function myCamp()
    local k = selfKey()
    if not k then return end
    local d = camp.members[k]
    if not d then
        d = { expires = FDJ.char and FDJ.char.campCD or 0, mask = 0, campfire = 0, slots = { { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } } }
        camp.members[k] = d
    end
    return d
end

local function scanItems()
    local d = myCamp()
    if not d then return end
    local mask, fire = d.mask, d.campfire
    d.mask, d.campfire = 0, 0
    for _, item in ipairs(ITEMS) do
        if countItem(item[1]) > 0 then d.mask = d.mask + item.flag end
    end
    for _, id in ipairs(CAMPFIRES) do
        if countItem(id) > 0 then d.campfire = id break end
    end
    return d.mask ~= mask or d.campfire ~= fire
end

local function scanSkills()
    local d = myCamp()
    if not d then return end
    d.slots = { { 0, 0 }, { 0, 0 }, { 0, 0 }, { 0, 0 } }
    local profs, primary = GetProfessions and { GetProfessions() } or {}, 0
    local order = {}
    for pos in pairs(profs) do order[#order + 1] = pos end
    table.sort(order)
    for _, pos in ipairs(order) do
        local _, _, skill, _, _, _, line = GetProfessionInfo(profs[pos])
        local cat = SKILL[line]
        if cat then
            local slot
            if cat == 10 then slot = 3 elseif cat == 11 then slot = 4 elseif primary < 2 then primary = primary + 1 slot = primary end
            if slot then d.slots[slot] = { cat, skill or 0 } end
        end
    end
end

local function scanBuff()
    local d = myCamp()
    if not d or InCombatLockdown() or (C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret()) then return false end
    local buff = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(CAMP_BUFF)
    if not readable(buff) then return false end
    local dur, fin = 0, 0
    if buff and readable(buff.duration) and readable(buff.expirationTime) and type(buff.expirationTime) == "number" and buff.duration > 0 then
        dur = math.floor(buff.duration + 0.5)
        fin = GetServerTime() + math.floor(math.max(0, buff.expirationTime - GetTime()) + 0.5)
    end
    if d.buffKnown and d.buffDur == dur and math.abs((d.buffEnd or 0) - fin) <= 1 then return false end
    d.buffKnown, d.buffDur, d.buffEnd = true, dur, fin
    return true
end

local function learnSpells()
    for _, item in ipairs(ITEMS) do
        local spell
        if C_Item.GetItemSpell then spell = select(2, C_Item.GetItemSpell(item[1])) end
        if readable(spell) and spell then camp.useSpells[spell] = true end
    end
end

local function scanCamp()
    camp.scanned = true
    scanItems()
    scanSkills()
    scanBuff()
    return myCamp()
end

local function sendCamp(force)
    if FDJ.Quiet() then return end
    if not camp.scanned then scanCamp() end
    local d = myCamp()
    local ch = FDJ.GroupChannel()
    if not d or not ch then return end
    local f = { "S6", ("%.0f"):format(d.expires or 0), tostring(d.campfire), ("%.0f"):format(d.mask) }
    for _, s in ipairs(d.slots) do f[#f + 1] = s[1] .. ":" .. s[2] end
    f[#f + 1] = ""
    f[#f + 1] = d.buffKnown and "1" or "0"
    f[#f + 1] = ("%.0f"):format(d.buffDur or 0)
    f[#f + 1] = ("%.0f"):format(d.buffEnd or 0)
    local msg = table.concat(f, ";")
    if not force and msg == camp.last then return end
    if transmit(CAMP_PREFIX, msg, ch) then camp.last = msg end
end

local function receiveCamp(msg, channel, sender)
    if not (readable(msg) and readable(sender)) or channel ~= FDJ.GroupChannel() then return end
    local from = key(sender)
    if not from or from == selfKey() then return end
    if msg == "R" then
        C_Timer.After(0.2 + math.random() * 0.8, function() sendCamp(true) end)
        return
    end
    local f = { strsplit(";", msg) }
    if #f ~= 12 or f[1] ~= "S6" then return end
    local now = GetServerTime()
    local expires, fire, mask = tonumber(f[2]), tonumber(f[3]), tonumber(f[4])
    local bDur, bEnd = tonumber(f[11]), tonumber(f[12])
    if not (int(expires, 0, now + CAMP_CD) and int(mask, 0, MAXMASK) and int(bDur, 0, 86400) and int(bEnd, 0, now + 86400)) then return end
    local okFire = fire == 0
    for _, id in ipairs(CAMPFIRES) do if fire == id then okFire = true end end
    if not okFire then return end
    local d = { expires = expires, campfire = fire, mask = mask, slots = {}, buffKnown = f[10] == "1", buffDur = bDur, buffEnd = bEnd }
    for i = 1, 4 do
        local cat, rank = (f[i + 4] or ""):match("^(%d+):(%d+)$")
        cat, rank = tonumber(cat), tonumber(rank)
        if not cat or cat > 11 or not rank or rank > 1000 then return end
        d.slots[i] = { cat, rank }
    end
    camp.members[from] = d
    if showing("Camp") then Lev.Refresh() end
end

local function slotInfo(d, i)
    local raw = d and d.slots and d.slots[i] or { 0, 0 }
    local def = CATALOG[raw[1]]
    if not def or raw[2] < 1 then return nil end
    local s = { name = def[1], skill = raw[2], best = 0, has = false, lines = {} }
    local shown = def[4][1][1]
    for _, item in ipairs(def[4]) do
        local carried = math.floor((d.mask or 0) / item.flag) % 2 == 1
        if carried then
            s.has = true
            if raw[2] >= TIERS[item[2]] and item[2] >= s.best then
                s.best = item[2]
                shown = item[1]
            elseif s.best == 0 then
                shown = item[1]
            end
        end
        local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(item[1]) or ("#" .. item[1])
        s.lines[#s.lines + 1] = { name, carried and L.LEV_YES or L.LEV_NO, carried and C.good or C.bad }
    end
    s.icon = (shown and C_Item.GetItemIconByID(shown)) or ("Interface\\Icons\\" .. def[3])
    return s
end

local PARTY_C, GUILD_C = { 0.34, 0.70, 1.00 }, { 0.40, 0.92, 0.54 }
local CAMP_C = { 1.0, 0.58, 0.25 }
local BAR_TONE = { [PARTY_C] = { 0.11, 0.16, 0.20 }, [GUILD_C] = { 0.11, 0.19, 0.13 }, [CAMP_C] = { 0.21, 0.13, 0.08 } }
local WIDTH = 240
local hosts = {}
local ticker
local NO_ADDON_AFTER = 8

local function win()
    local w = FDJ.db.window
    w.levMin = w.levMin or {}
    w.levFold = w.levFold or {}
    if not w.levPop then
        w.levPop = true
        w.levFold.Camp = nil
    end
    w.levOpen = w.levOpen or {}
    return w
end
local function toolOn(tool)
    if tool == "Camp" then return campWant() end
    return xpWant()
end
local function hostName() return "All" end

function showing(tool)
    if not toolOn(tool) then return false end
    local f = hosts[hostName(tool)]
    if not (f and f:IsShown()) then return false end
    local w = win()
    local main = toolOn("XP") and "XP" or "Cap"
    if tool == "Camp" and main == "XP" then return not w.levFold.Camp and not w.levMin.Pop end
    return not w.levFold[main]
end
local function anyShowing() return showing("XP") or showing("Camp") end

local function makeBar(parent, slim)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(18)
    b.track = Kit.Fill(b, slim and C.header or C.panel, 0.85, "BACKGROUND", 0)
    b.fill = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.fill:SetPoint("BOTTOMLEFT")
    if slim then
        b.groove = b:CreateTexture(nil, "BORDER")
        b.groove:SetPoint("BOTTOMLEFT")
        b.groove:SetPoint("BOTTOMRIGHT")
        b.groove:SetHeight(2)
        b.groove:SetColorTexture(1, 1, 1, 0.06)
        b.fill:SetHeight(2)
        b.fill:SetDrawLayer("ARTWORK")
    else
        b.fill:SetPoint("TOPLEFT")
    end
    b.line = b:CreateTexture(nil, "BORDER")
    b.line:SetPoint("BOTTOMLEFT")
    Addon.UIKit.PixelLine(b.line)
    function b:Set(frac, color, alpha)
        local w = (self:GetWidth() or 0) * math.max(0, math.min(1, frac or 0))
        self.fill:SetShown(w >= 1)
        self.line:SetShown(w >= 1)
        if w < 1 then return end
        self.fill:SetWidth(w)
        self.fill:SetColorTexture(color[1], color[2], color[3], slim and 1 or (alpha or 0.3))
        self.line:SetShown(not slim)
        self.line:SetWidth(w)
        self.line:SetColorTexture(color[1], color[2], color[3], 0.95)
    end
    return b
end

local function adopt(item, parent)
    item:SetParent(parent)
    item:SetFrameLevel(parent:GetFrameLevel() + 1)
end

local function strong(fs, px)
    px = px or 13
    Addon.UIKit.Type(fs, px, Addon.UIKit.Style.screenShadow)
    return fs
end
local boxes = Kit.Pool(function()
    local b = CreateFrame("Frame", nil, UIParent)
    b.head = CreateFrame("Button", nil, b)
    b.head:SetPoint("TOPLEFT", 0, 0)
    b.head:SetPoint("TOPRIGHT", 0, 0)
    b.head:SetHeight(20)
    Kit.Fill(b.head, C.panel, 0.95, "BACKGROUND", 0)
    b.tint = b.head:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.tint:SetAllPoints()
    Kit.Edge(b.head, C.border)
    b.head.hl = Kit.Fill(b.head, C.white, 0, "BORDER")
    b.chev = Kit.Glyph(b.head, "fc:icon-chevron-down", 9, C.text)
    b.chev:SetPoint("LEFT", 7, 0)
    b.name = strong(Kit.Text(b.head, "small", C.white, "LEFT"))
    b.name:SetPoint("LEFT", 20, 0)
    b.avg = strong(Kit.Text(b.head, "small", C.white, "RIGHT"))
    b.avg:SetPoint("RIGHT", -7, 0)
    function b:Tone(color)
        local bg = BAR_TONE[color] or C.panel
        self.tint:SetColorTexture(bg[1], bg[2], bg[3], 1)
        Kit.EdgeColor(self.head, { bg[1] * 1.45, bg[2] * 1.45, bg[3] * 1.45 }, 1)
    end
    b.head:SetScript("OnEnter", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0.03)
        if b.tipFn then b.tipFn(self) end
    end)
    b.head:SetScript("OnLeave", function(self)
        self.hl:SetColorTexture(1, 1, 1, 0)
        if b.tipFn then Kit.HideTip() end
    end)
    return b
end)

local XP_FROM, XP_TO = { 0.52, 0.26, 0.66 }, { 0.69, 0.36, 0.76 }
local xpRows = Kit.Pool(function()
    local r = CreateFrame("Button", nil, UIParent)
    r:SetHeight(20)
    Kit.Fill(r, { 0.094, 0.094, 0.094 }, 1, "BACKGROUND", 0)
    r.div = r:CreateTexture(nil, "OVERLAY")
    r.div:SetPoint("TOPLEFT")
    r.div:SetPoint("TOPRIGHT")
    Addon.UIKit.PixelLine(r.div)
    r.div:SetColorTexture(1, 1, 1, 0.07)
    r.iconBack = r:CreateTexture(nil, "BORDER")
    r.iconBack:SetSize(20, 20)
    r.iconBack:SetPoint("LEFT", 0, 0)
    r.iconBack:SetColorTexture(0, 0, 0, 1)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18)
    r.icon:SetPoint("CENTER", r.iconBack)
    r.bar = CreateFrame("Frame", nil, r)
    r.bar:SetPoint("TOPLEFT", r.iconBack, "TOPRIGHT", 1, 0)
    r.bar:SetPoint("BOTTOMRIGHT", 0, 0)
    r.fill = r.bar:CreateTexture(nil, "BACKGROUND", nil, 2)
    r.fill:SetPoint("TOPLEFT")
    r.fill:SetPoint("BOTTOMLEFT")
    r.fill:SetColorTexture(1, 1, 1, 1)
    if r.fill.SetGradient and CreateColor then
        r.fill:SetGradient("HORIZONTAL", CreateColor(XP_FROM[1], XP_FROM[2], XP_FROM[3], 0.75), CreateColor(XP_TO[1], XP_TO[2], XP_TO[3], 0.75))
    else
        r.fill:SetColorTexture(0.69, 0.36, 0.76, 0.75)
    end
    local function edge(owner, point, r_, g, b, a)
        local t = owner:CreateTexture(nil, "ARTWORK", nil, 7)
        t:SetPoint(point .. "LEFT")
        t:SetPoint(point .. "RIGHT")
        Addon.UIKit.PixelLine(t)
        t:SetColorTexture(r_, g, b, a)
        return t
    end
    r.under = edge(r, "BOTTOM", 0, 0, 0, 0.85)
    r.under:SetDrawLayer("OVERLAY", 7)
    r.bar.under = edge(r.bar, "BOTTOM", 0, 0, 0, 0.85)
    r.bar.top = edge(r.bar, "TOP", 1, 1, 1, 0.08)
    function r.bar:Set(frac)
        local w = (self:GetWidth() or 0) * math.max(0, math.min(1, frac or 0))
        r.fill:SetShown(w >= 1)
        if w >= 1 then r.fill:SetWidth(w) end
    end
    r.level = strong(Kit.Text(r.bar, "small", C.white, "LEFT"))
    r.level:SetPoint("LEFT", 6, 0)
    r.level:SetWidth(24)
    r.right = strong(Kit.Text(r.bar, "small", C.white, "RIGHT"))
    r.right:SetPoint("RIGHT", -6, 0)
    r.name = strong(Kit.Text(r.bar, "small", C.white, "LEFT"))
    r.name:SetPoint("LEFT", r.level, "RIGHT", 5, 0)
    r.name:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
    r:SetScript("OnLeave", Kit.HideTip)
    return r
end)

local SLOT, SLOT_GAP, BAR_W = 23, 2, 120
local POP_W = 6 + 16 + 4 + BAR_W + 6
local SLOT_ORDER = { 3, 4, 1, 2 }
local campRows = Kit.Pool(function()
    local r = CreateFrame("Button", nil, UIParent)
    r:SetHeight(23)
    r.fire = r:CreateTexture(nil, "ARTWORK")
    r.fire:SetSize(16, 16)
    r.fire:SetPoint("LEFT", 0, 0)
    r.bar = makeBar(r)
    r.bar:SetPoint("LEFT", r.fire, "RIGHT", 4, 0)
    r.bar:SetWidth(BAR_W)
    r.buff = Kit.Text(r.bar, "small", C.white, "RIGHT")
    r.buff:SetPoint("RIGHT", -5, 0)
    r.name = Kit.Text(r.bar, "small", C.white, "LEFT")
    r.name:SetPoint("LEFT", 5, 0)
    r.name:SetPoint("RIGHT", r.buff, "LEFT", -4, 0)
    r.slots = {}
    for i = 1, 4 do
        local b = CreateFrame("Button", nil, r)
        b:SetSize(SLOT, SLOT)
        if i > 1 then b:SetPoint("LEFT", r.slots[i - 1], "RIGHT", SLOT_GAP, 0) end
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 1, -1)
        b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
        Addon.UIKit.Crop(b.icon)
        b.back = b:CreateTexture(nil, "BACKGROUND")
        b.back:SetAllPoints()
        b.back:SetColorTexture(0, 0, 0, 0.9)
        b.tier = Kit.Text(b, "tiny", C.white, "RIGHT", "OVERLAY")
        b.tier:SetPoint("BOTTOMRIGHT", 2, -2)
        b.tier:SetShadowColor(0, 0, 0, 1)
        b:SetScript("OnEnter", function(self)
            if self.info then Kit.Tip(self, ("%s  %d"):format(self.info.name, self.info.skill), self.info.lines) end
        end)
        b:SetScript("OnLeave", Kit.HideTip)
        r.slots[i] = b
    end
    r.cdBox = CreateFrame("Frame", nil, r)
    r.cdBox:SetHeight(SLOT)
    r.cdBack = r.cdBox:CreateTexture(nil, "BACKGROUND")
    r.cdBack:SetAllPoints()
    r.cdBack:SetColorTexture(0, 0, 0, 0.75)
    r.cd = Kit.Text(r.cdBox, "small", C.text, "LEFT")
    r.cd:SetPoint("LEFT", 6, 0)
    if r.cd.SetWordWrap then r.cd:SetWordWrap(false) end
    function r:PlaceCD(after, gap)
        local text = self.cd:GetText()
        if not text or text == "" then self.cdBox:Hide() return end
        self.cdBox:ClearAllPoints()
        self.cdBox:SetPoint("LEFT", after, "RIGHT", gap, 0)
        self.cd:SetText((text:gsub("%d", "8")))
        local w = self.cd:GetStringWidth()
        self.cd:SetText(text)
        self.cdBox:SetWidth(math.ceil(math.max(w, self.cd:GetStringWidth())) + 12)
        self.cdBox:Show()
    end
    function r:Gap(gap)
        self.slots[1]:ClearAllPoints()
        self.slots[1]:SetPoint("LEFT", self.bar, "RIGHT", gap, 0)
    end
    r:Gap(4)
    r:SetScript("OnLeave", Kit.HideTip)
    return r
end)

local function classIcon(tex, class)
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if coords then
        tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        tex:SetTexCoord(coords[1] + 0.02, coords[2] - 0.02, coords[3] + 0.02, coords[4] - 0.02)
    else
        tex:SetTexture(134400)
        Addon.UIKit.Crop(tex)
    end
end

local function silent()
    return xp.askedAt and GetTime() - xp.askedAt >= NO_ADDON_AFTER
end

local SECTION = { party = { "LEV_PARTY", PARTY_C }, guild = { "LEV_GUILD", GUILD_C } }

local SORTS = {
    high = function(a, b) return a[1] > b[1] or (a[1] == b[1] and (a[2] > b[2] or (a[2] == b[2] and a[3] < b[3]))) end,
    low = function(a, b) return a[1] < b[1] or (a[1] == b[1] and (a[2] < b[2] or (a[2] == b[2] and a[3] < b[3]))) end,
    name = function(a, b) return a[3] < b[3] end,
}
function Lev.SortMode() return SORTS[opt("levSort")] and opt("levSort") or "high" end
function Lev.SetSortMode(mode)
    FDJ:SetOption("levSort", SORTS[mode] and mode or "high")
    Lev.Refresh()
end

-- "around my level": everyone in the guild list by level, then the stretch with you in the middle
local function aroundMe(src, limit)
    local me = selfKey()
    local all = {}
    for _, m in pairs(src) do
        local d = xp.members[m.key]
        local frac = d and d.xpLevel == d.level and d.xp and d.max and d.max > 0 and d.xp / d.max or 0
        m.sortName = m.sortName or (m.name or ""):lower()
        all[#all + 1] = { d and d.level or 0, frac, m.sortName, m }
    end
    table.sort(all, SORTS.high)
    -- find you by key, by plain name (no realm on some servers), or else by your level
    local plain = FDJ.PlayerName()
    plain = readable(plain) and type(plain) == "string" and plain:gsub("%s", ""):lower() or nil
    local at
    for i, e in ipairs(all) do
        local k = e[4].key
        if k == me or (plain and k == plain) then at = i break end
    end
    if not at then
        local lvl = UnitLevel and UnitLevel("player")
        if readable(lvl) and type(lvl) == "number" then
            at = #all + 1
            for i, e in ipairs(all) do if e[1] <= lvl then at = i break end end
            at = math.min(at, #all)
        end
    end
    local first = 1
    if at then first = math.max(1, math.min(at - math.floor((limit - 1) / 2), #all - limit + 1)) end
    local list = {}
    for i = first, math.min(#all, first + limit - 1) do list[#list + 1] = all[i][4] end
    -- keep the list in the chosen order
    if Lev.SortMode() ~= "high" then
        local cmp = SORTS[Lev.SortMode()]
        local keyed = {}
        for _, m in ipairs(list) do
            local d = xp.members[m.key]
            local frac = d and d.xpLevel == d.level and d.xp and d.max and d.max > 0 and d.xp / d.max or 0
            keyed[#keyed + 1] = { d and d.level or 0, frac, m.sortName, m }
        end
        table.sort(keyed, cmp)
        for i, e in ipairs(keyed) do list[i] = e[4] end
    end
    xp.guildShown, xp.guildLast = nil, nil
    return list
end

local guildPicker
local scratch = {}
local function sectionEntries(section)
    local src = section == "party" and xp.party or xp.roster
    local cmp = SORTS[Lev.SortMode()]
    local limit = section == "guild" and Lev.GuildMax() or 40
    local top, total = {}, 0
    for _, m in pairs(src) do
        total = total + 1
        local d = xp.members[m.key]
        local frac = d and d.xpLevel == d.level and d.xp and d.max and d.max > 0 and d.xp / d.max or 0
        m.sortName = m.sortName or (m.name or ""):lower()
        local e = scratch
        e[1], e[2], e[3], e[4] = d and d.level or 0, frac, m.sortName, m
        if #top < limit or cmp(e, top[#top]) then
            e = { e[1], e[2], e[3], m }
            local i = #top + 1
            while i > 1 and cmp(e, top[i - 1]) do
                top[i] = top[i - 1]
                i = i - 1
            end
            top[i] = e
            if #top > limit then top[#top] = nil end
        end
    end
    local list = {}
    for i, e in ipairs(top) do list[i] = e[4] end
    if section == "guild" and Lev.GuildAround() then
        return aroundMe(src, limit), total
    end
    if section == "guild" then
        xp.guildShown = {}
        for _, m in ipairs(list) do xp.guildShown[m.key] = true end
        xp.guildLast = #top >= limit and top[#top] or nil
    end
    return list, total
end

function Lev.GuildCounts(k, d)
    if not xp.guildShown or xp.guildShown[k] or not xp.guildLast then return true end
    local m = xp.roster[k]
    local frac = d.xp and d.max and d.max > 0 and d.xp / d.max or 0
    return SORTS[Lev.SortMode()]({ d.level or 0, frac, m and (m.sortName or (m.name or ""):lower()) or "", m }, xp.guildLast)
end

function Lev.GuildAround() return opt("levGuildAround") and true or false end
function Lev.SetGuildAround(on)
    FDJ:SetOption("levGuildAround", on and true or false)
    xp.dirty, xp.snapGuild = true, true
    Lev.Refresh()
end
local GUILD_MAX = { [5] = true, [10] = true, [20] = true, [30] = true }
function Lev.GuildMax() return GUILD_MAX[opt("levGuildMax")] and opt("levGuildMax") or 10 end
function Lev.SetGuildMax(n)
    FDJ:SetOption("levGuildMax", GUILD_MAX[n] and n or 10)
    Lev.Refresh()
end

-- the little menus in these windows (Guild list, Campfires, GPH): items are { head = "..." },
-- { text, on, fn } (a choice, marked when on) or { text, fn, action = true } (a plain button).
-- They open in the addon's shared menu, in the window's own colour.
local function levMenu(anchor, items, tone, width)
    local Menu = Addon.OptionsMenu
    if not (Menu and Menu.Open) then return end
    Menu.Open(anchor, items, { width = width or 176, maxRows = 30, tone = tone or GUILD_C, quiet = true, bare = true })
end
-- the same small menu for other windows (the BiS Manager's weapon type picker)
Lev.Menu = function(anchor, items, width) levMenu(anchor, items, CAMP_C, width) end

local function guildMenu(anchor)
    local around, max, sort = Lev.GuildAround(), Lev.GuildMax(), Lev.SortMode()
    local items = {
        { head = "Show" },
        { text = "Highest levels", on = not around, fn = function() Lev.SetGuildAround(false) end },
        { text = "Around your level", on = around, fn = function() Lev.SetGuildAround(true) end },
        { head = "How many" },
        { text = "5 players", on = max == 5, fn = function() Lev.SetGuildMax(5) end },
        { text = "10 players", on = max == 10, fn = function() Lev.SetGuildMax(10) end },
        { text = "20 players", on = max == 20, fn = function() Lev.SetGuildMax(20) end },
        { text = "30 players", on = max == 30, fn = function() Lev.SetGuildMax(30) end },
        { head = "Order" },
        { text = "Highest level first", on = sort == "high", fn = function() Lev.SetSortMode("high") end },
        { text = "Lowest level first", on = sort == "low", fn = function() Lev.SetSortMode("low") end },
        { text = "Name", on = sort == "name", fn = function() Lev.SetSortMode("name") end },
    }
    levMenu(anchor, items, GUILD_C)
end
function guildPicker(box, show)
    local b = box.pick
    if not b then
        if not show then return end
        b = CreateFrame("Button", nil, box.head)
        b:SetSize(16, 16)
        b.glyph = Kit.Glyph(b, "fc:icon-gear", 11, C.muted)
        b.glyph:SetPoint("CENTER")
        b:SetScript("OnEnter", function(self)
            self.glyph:SetVertexColor(1, 1, 1)
            Kit.Tip(self, "Guild list", { "Show the highest-level players or those near your level." })
        end)
        b:SetScript("OnLeave", function(self) self.glyph:SetVertexColor(C.muted[1], C.muted[2], C.muted[3]) GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self) guildMenu(self) end)
        box.pick = b
    end
    b:ClearAllPoints()
    b:SetPoint("LEFT", box.name, "LEFT", box.name:GetStringWidth() + 5, 0)
    b:SetFrameLevel(box.head:GetFrameLevel() + 2)
    b:SetShown(show)
end

-- your own XP per hour, this session
local rate = {}
local function trackXP()
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if not (readable(cur) and readable(max)) or type(cur) ~= "number" or type(max) ~= "number" then return end
    if not rate.start then rate.start, rate.last, rate.lastMax, rate.gained = GetTime(), cur, max, 0 return end
    local d = cur - rate.last
    if d < 0 then d = (rate.lastMax - rate.last) + cur end
    if d > 0 then rate.gained = rate.gained + d end
    rate.last, rate.lastMax = cur, max
end
Lev.TrackXP = trackXP
local function rateText()
    local secs = rate.start and GetTime() - rate.start or 0
    if secs < 120 or (rate.gained or 0) <= 0 then return FDJ.Paint("dim", "-") end
    local per = rate.gained / secs * 3600
    local text = short(math.floor(per + 0.5)) .. FDJ.Paint("muted", " /hr")
    local cur, max = UnitXP("player"), UnitXPMax("player")
    if readable(cur) and readable(max) and type(cur) == "number" and type(max) == "number" and max > cur and per > 0 then
        local left = (max - cur) / per * 3600
        local h, m = math.floor(left / 3600), math.floor(left % 3600 / 60)
        text = text .. FDJ.Paint("muted", "  ·  " .. (h > 0 and (h .. "h " .. m .. "m") or (m .. "m")) .. " left")
    end
    return text
end

local function paintXP(body, x, y, W)
    refreshRoster()
    readSelf()
    local sections = {}
    if not opt("levPartyOnly") and IsInGuild() then sections[1] = "guild" end
    if inGroup() or #sections == 0 then sections[#sections + 1] = "party" end
    local open = win().levOpen
    for _, section in ipairs(sections) do
        local spec = SECTION[section]
        local color = spec[2]
        local list, total = sectionEntries(section)
        local sum, n = 0, 0
        if section == "guild" then
            sum, n = xp.onlineSum or 0, xp.onlineCount or 0
        else
            for _, m in ipairs(list) do
                local d = xp.members[m.key]
                if d and d.level then sum, n = sum + d.level, n + 1 end
            end
        end
        local isOpen = open[section] ~= false
        local box = boxes:Get()
        adopt(box, body)
        box:SetPoint("TOPLEFT", body, "TOPLEFT", x, -y)
        box:SetWidth(W)
        box:Tone(color)
        box.tipFn = nil
        box.head:RegisterForClicks("LeftButtonUp")
        Kit.SetGlyph(box.chev, isOpen and "fc:icon-chevron-down" or "fc:icon-chevron-right")
        box.name:SetText(FDJ.Paint(color, L[spec[1]]))
        guildPicker(box, section == "guild")
        box.avg:SetText(n > 0 and (L.LEV_AVG .. "  " .. FDJ.Paint(color, (("%.1f"):format(sum / n):gsub("%.0$", "")))) or "")
        box.head:SetScript("OnClick", function()
            open[section] = not isOpen
            if section == "guild" and not isOpen then xp.dirty, xp.snapGuild = true, true end
            Lev.Paint()
        end)
        local by = 20
        local function row()
            local r = xpRows:Get()
            adopt(r, box)
            r:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -by)
            r:SetWidth(W)
            by = by + 20
            return r
        end
        if isOpen then
            if #list == 0 then
                local r = row()
                r.icon:Hide()
                r.iconBack:Hide()
                r.bar:Set(0)
                r.level:SetText("")
                r.right:SetText("")
                local none = L.LEV_NO_GUILD
                -- say why the guild list is empty: everyone online is at max level, or the roster hasn't come in
                if section == "guild" then
                    if (xp.guildAtMax or 0) > 0 then none = "Everyone online is max level"
                    elseif xp.guildEmpty then none = "Guild list not loaded yet" end
                end
                r.name:SetText(FDJ.Paint("dim", section == "party" and L.LEV_NO_GROUP or none))
                r:SetScript("OnEnter", nil)
            end
            for _, m in ipairs(list) do
                local d = xp.members[m.key] or {}
                local known = d.xpLevel == d.level and d.xp and d.max and d.max > 0
                local r = row()
                r.icon:Show()
                r.iconBack:Show()
                classIcon(r.icon, m.class)
                r.level:SetText(d.level and tostring(d.level) or "?")
                r.name:SetText(FDJ.Paint(classColor(m.class), firstName(m.name)))
                if known then
                    r.right:SetText(short(d.xp) .. FDJ.Paint("muted", "/" .. short(d.max)) .. (" (%d%%)"):format(d.xp / d.max * 100))
                    r.bar:Set(d.xp / d.max)
                else
                    -- party members answer when asked, so silence means no FojjiCore. Guild members only
                    -- share their XP now and then (to keep guild chat quiet), so silence there proves nothing.
                    local quiet = section == "guild" and "" or (silent() and L.LEV_NO_ADDON or "")
                    -- players at the level cap have no XP to share, so their silence says nothing about the addon
                    local cap = GetMaxPlayerLevel and GetMaxPlayerLevel() or 60
                    if d.level and d.level >= cap then quiet = FDJ.Paint("quest", "Max level") end
                    r.right:SetText(FDJ.Paint("dim", m.online == false and L.LEV_OFFLINE or quiet))
                    r.bar:Set(0)
                end
                r:SetScript("OnEnter", function(self)
                    local lines = { { L.LEVEL, tostring(d.level or "?") } }
                    if known then lines[2] = { "XP", ("%s / %s"):format(BreakUpLargeNumbers(d.xp), BreakUpLargeNumbers(d.max)), C.xp }
                    elseif d.level and d.level >= (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) then lines[2] = "At the level cap"
                    elseif section == "guild" then lines[2] = L.LEV_GUILD_WAIT
                    elseif silent() then lines[2] = L.LEV_NO_DATA end
                    if d.updated then lines[#lines + 1] = { L.LEV_UPDATED, date("%H:%M", d.updated) } end
                    Kit.Tip(self, firstName(m.name), lines)
                end)
            end
            if total > #list then
                local more = boxes.more or Kit.Text(body, "tiny", C.dim, "LEFT")
                boxes.more = more
                more:SetParent(box)
                more:ClearAllPoints()
                more:SetPoint("TOPLEFT", box, "TOPLEFT", 20, -by - 1)
                more:SetText(L.LEV_MORE:format(total - #list))
                more:Show()
                by = by + 14
            end
        end
        box:SetHeight(by)
        y = y + by + 3
    end
    if Lev.XPRateOn() then
        local line = boxes.rate
        if not line then
            line = CreateFrame("Frame", nil, body)
            line:SetHeight(18)
            line.left = Kit.Text(line, "small", C.text, "LEFT")
            line.left:SetPoint("LEFT", 6, 0)
            line.left:SetText("XP per hour")
            line.right = Kit.Text(line, "small", C.white, "RIGHT")
            line.right:SetPoint("RIGHT", -6, 0)
            line.right:SetPoint("LEFT", line.left, "RIGHT", 8, 0)
            line.right:SetJustifyH("RIGHT")
            line.right:SetWordWrap(false)
            boxes.rate = line
        end
        line:SetParent(body)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", body, "TOPLEFT", x, -y)
        line:SetWidth(W)
        line.right:SetText(rateText())
        line:Show()
        y = y + 20
    elseif boxes.rate then
        boxes.rate:Hide()
    end
    return y - 3
end

local function campRowTimes(r, d, now)
    local timers = false
    local left = d and d.buffKnown and (d.buffEnd or 0) - now or 0
    if left > 0 then
        r.bar:Set(left / math.max(1, d.buffDur or CAMP_CD), r.color, 0.5)
        r.buff:SetText(clock(left))
        timers = true
    else
        r.bar:Set(0)
        r.buff:SetText(d and "" or FDJ.Paint("dim", r.offline and L.LEV_OFFLINE or silent() and L.LEV_NO_ADDON or ""))
    end
    local cd = d and (d.expires or 0) - now or 0
    if cd > 0 then
        r.cd:SetText(clock(cd) .. FDJ.Paint("dim", " CD"))
        timers = true
    else
        r.cd:SetText("")
    end
    if r.cdAfter then r:PlaceCD(r.cdAfter, r.cdGap) end
    return timers, left > 0
end

local function tickCamp()
    if not showing("Camp") then
        if ticker then ticker:Cancel() ticker = nil end
        return
    end
    local now, any = GetServerTime(), false
    for _, r in ipairs(campRows.used) do
        if r.color then
            local t, lit = campRowTimes(r, r.data, now)
            any = any or t
            if lit ~= r.lit then Lev.Refresh() end
        end
    end
    if not any and ticker then ticker:Cancel() ticker = nil end
end

local function paintCamp(body, x, y, W, gap)
    local now = GetServerTime()
    local list = {}
    local function add(unit)
        if not UnitExists(unit) then return end
        local k, disp = unitIdentity(unit)
        if not k then return end
        local _, class = UnitClass(unit)
        list[#list + 1] = { key = unit == "player" and (selfKey() or k) or k, name = disp, class = readable(class) and class or nil, unit = unit,
            online = UnitIsConnected(unit) and true or false }
    end
    add("player")
    if IsInRaid() then for i = 1, GetNumGroupMembers() do if not UnitIsUnit("raid" .. i, "player") then add("raid" .. i) end end
    elseif IsInGroup() then for i = 1, GetNumSubgroupMembers() do add("party" .. i) end end
    refreshRoster()
    local order = {}
    for n, m in ipairs((sectionEntries("party"))) do order[m.key] = n end
    for n, m in ipairs(list) do m.n = n end
    table.sort(list, function(a, b)
        local oa, ob = order[a.key] or 1000 + a.n, order[b.key] or 1000 + b.n
        return oa < ob
    end)
    local timers, widest = false, 0
    for _, m in ipairs(list) do
        local d = camp.members[m.key]
        if not d and m.unit == "player" then
            scanCamp()
            d = camp.members[m.key]
        end
        local r = campRows:Get()
        adopt(r, body)
        r:SetPoint("TOPLEFT", body, "TOPLEFT", x, -y)
        r:SetWidth(16 + 4 + BAR_W)
        r:Gap(gap or 4)
        r.data, r.color, r.offline = d, classColor(m.class), m.online == false
        if d and d.campfire and d.campfire > 0 then
            Kit.Crisp(r.fire, nil)
            r.fire:SetSize(16, 16)
            r.fire:SetTexture(C_Item.GetItemIconByID(d.campfire) or 134400)
            Addon.UIKit.Crop(r.fire)
            r.fire:SetVertexColor(1, 1, 1)
            r.fire:Show()
        elseif d then
            Kit.SetGlyph(r.fire, "ui-close")
            r.fire:SetVertexColor(RGB(C.bad))
            r.fire:Show()
        else
            r.fire:Hide()
        end
        local t, lit = campRowTimes(r, d, now)
        timers = timers or t
        r.lit = lit
        r.name:SetText(lit and firstName(m.name) or FDJ.Paint(r.color, firstName(m.name)))
        local used = 0
        for _, i in ipairs(SLOT_ORDER) do
            local s = d and slotInfo(d, i)
            if s then
                used = used + 1
                local b = r.slots[used]
                b.info = s
                b.icon:SetTexture(s.icon)
                b.icon:SetDesaturated(s.best == 0)
                b.icon:SetAlpha(s.best > 0 and 1 or 0.7)
                b.tier:SetText("")
                b:Show()
            end
        end
        for i = used + 1, 4 do
            r.slots[i].info = nil
            r.slots[i]:Hide()
        end
        if used > 0 then r.cdAfter, r.cdGap = r.slots[used], SLOT_GAP + 1 else r.cdAfter, r.cdGap = r.bar, gap or 4 end
        r:PlaceCD(r.cdAfter, r.cdGap)
        -- how far right this row reaches, so the panel can be made wide enough for it
        local right = x + 16 + 4 + BAR_W + (used > 0 and ((gap or 4) + used * SLOT + (used - 1) * SLOT_GAP) or 0)
        if r.cdBox:IsShown() then right = right + r.cdGap + (r.cdBox:GetWidth() or 0) end
        if right > widest then widest = right end
        r:SetScript("OnEnter", function(self)
            if not d then Kit.Tip(self, m.name or "?", silent() and L.LEV_CAMP_NO_DATA or nil) end
        end)
        y = y + 25
    end
    return y - 2, timers, widest
end

-- Gold per hour: your own numbers only, in the same box style as the XP lists
local GOLD_C = { 1.0, 0.82, 0.0 }
BAR_TONE[GOLD_C] = { 0.19, 0.16, 0.07 }
local goldUI
local goldMenu
goldMenu = function(anchor)
    local G = FDJ.GoldRate
    local mode = G.Mode()
    local function pick(m) return function() G.SetMode(m) end end
    levMenu(anchor, {
        { head = "GPH" },
        { text = "Reset", action = true, fn = function() G.Reset() end },
        { text = "Instance history", action = true, fn = function() Lev.History() end },
        { text = "Clear recent runs", action = true, fn = function() G.ClearRuns() Lev.HistoryRepaint() end },
        { text = "Count across logins", toggle = true, on = FDJ:Option("goldKeep") and true or false,
          fn = function() FDJ:SetOption("goldKeep", not FDJ:Option("goldKeep")) end },
        { head = "Looted items" },
        { text = "Use Vendor Price", toggle = true, on = G.VendorOn(), fn = function() G.SetItems("goldVendor", not G.VendorOn()) end },
        Addon.Auctions and { text = "Use Auction Price", toggle = true, on = G.AHOn(), fn = function() G.SetItems("goldAH", not FDJ:Option("goldAH")) end } or nil,
        { head = "In the panel" },
        { text = "Your gold", toggle = true, on = G.Show("Money"), fn = function() G.SetShow("Money", not G.Show("Money")) end },
        { text = "Items", toggle = true, on = G.Show("Loot"), fn = function() G.SetShow("Loot", not G.Show("Loot")) end },
        { text = "Dungeon runs", toggle = true, on = G.Show("Runs"), fn = function() G.SetShow("Runs", not G.Show("Runs")) end },
        { head = "Show it" },
        { text = "At max level", on = mode == "cap", fn = pick("cap") },
        { text = "Always", on = mode == "always", fn = pick("always") },
        { text = "Never", on = mode == "never", fn = pick("never") },
        (FojjiCore and FojjiCore.ToggleOptions) and { text = "More settings", action = true, fn = function() FojjiCore:ToggleOptions(Addon.Characters and "trackerOptions" or "levelling") end } or nil,
    }, GOLD_C)
end
-- the window's cog: which panels show, the same choices as the settings page
local function campMenu(anchor)
    local G = FDJ.GoldRate
    if goldOn() and not xpWant() and not campWant() and goldMenu then return goldMenu(anchor) end
    local items = { { head = "Show" } }
    if not capped() then
        items[#items + 1] = { text = "Group XP", toggle = true, on = xpWant(), fn = function() Lev.SetXPShow(not xpWant()) end }
    end
    if G and G.Mode then
        items[#items + 1] = { text = "Gold per hour", toggle = true, on = goldOn(), fn = function() Lev.SetGoldShown(not goldOn()) end }
    end
    items[#items + 1] = { head = "Campfires" }
    local m = campWhen()
    items[#items + 1] = { text = "Always", on = m == "always", fn = function() Lev.SetCampWhen("always") end }
    items[#items + 1] = { text = "While levelling", on = m == "level", fn = function() Lev.SetCampWhen("level") end }
    items[#items + 1] = { text = "Never", on = m == "never", fn = function() Lev.SetCampWhen("never") end }
    if xpWant() and campWant() then
        items[#items + 1] = { text = "Beside the window", toggle = true, on = Lev.CampOutOn(), fn = function() Lev.SetCampOut(not Lev.CampOutOn()) end }
    end
    if FojjiCore and FojjiCore.ToggleOptions then
        items[#items + 1] = { text = "More settings", action = true, fn = function() FojjiCore:ToggleOptions(Addon.Characters and "trackerOptions" or "levelling") end }
    end
    levMenu(anchor, items, CAMP_C)
end
-- the GPH lines as { label, value }, plus the rate for the header
local LOOT_SHOWN, RUNS_SHOWN = 6, 5
local GOOD_C, BAD_C = { 0.40, 0.87, 0.47 }, { 1.0, 0.40, 0.40 }
local GAIN_NAMES = { loot = "Looted gold", quest = "Quests", vendor = "Sold to vendors", mail = "Mail & auctions", other = "Other" }
local SPEND_NAMES = { repair = "Repairs", buy = "Bought from vendors", training = "Training", flight = "Flights",
    auction = "Auction house", mail = "Postage", other = "Other" }
local DASH = FDJ.Paint("dim", "-")
local function signed(G, v)
    if math.abs(v) < 1 then return DASH end
    return (v >= 0 and FDJ.Paint("good", "+") or FDJ.Paint("bad", "-")) .. G.Coins(math.abs(v))
end
local function plus(G, v) return (v or 0) >= 1 and (FDJ.Paint("good", "+") .. G.Coins(v)) or DASH end
local function minus(G, v) return (v or 0) >= 1 and (FDJ.Paint("bad", "-") .. G.Coins(v)) or DASH end
local function shortTime(sec)
    sec = math.max(0, math.floor(sec or 0))
    if sec >= 3600 then return ("%dh %02dm"):format(sec / 3600, (sec % 3600) / 60) end
    if sec >= 60 then return ("%dm %02ds"):format(sec / 60, sec % 60) end
    return ("%ds"):format(sec)
end
local function when(t)
    if not t then return "" end
    local today = date("%Y%m%d") == date("%Y%m%d", t)
    local yday = date("%Y%m%d", time() - 86400) == date("%Y%m%d", t)
    return (today and "Today" or yday and "Yesterday" or date("%d %b", t)) .. " " .. date("%H:%M", t)
end
-- a realm day key (20261122) as "Sun 22 Nov", or "Yesterday"
local DAYS_SHOWN = 7
local function dayName(key)
    local y, m, dd = math.floor(key / 10000), math.floor(key / 100) % 100, key % 100
    local t = time({ year = y, month = m, day = dd, hour = 12 })
    if not t then return tostring(key) end
    if date("%Y%m%d", time() - 86400) == date("%Y%m%d", t) then return "Yesterday" end
    return date("%a %d %b", t)
end
-- sections you can fold away by clicking their heading (remembered)
local CHEV = "Interface\\AddOns\\FojjiCore\\textures\\UI\\icon-chevron-"
local function folded(key) return FDJ:Option("goldFold" .. key) and true or false end
local function foldHead(title, key, tag)
    local f = folded(key)
    return { head = title, chev = ("|T%s%s:14:14:0:0|t "):format(CHEV, f and "right" or "down"), tag = tag, fold = key }
end
-- every dungeon and raid visit kept: when, how long, what died, what dropped and what it made
local history
local HCOLS = { { "When", 106, "LEFT" }, { "Instance", 0, "LEFT" }, { "Time", 58, "RIGHT" }, { "Mobs", 44, "RIGHT" }, { "Items", 44, "RIGHT" }, { "Gold", 110, "RIGHT" } }
local function historyCells(row)
    row.cells = {}
    local fixed = 0
    for _, c in ipairs(HCOLS) do fixed = fixed + c[2] end
    for i, c in ipairs(HCOLS) do
        local t = Kit.Text(row, "small", C.text, c[3])
        t:SetWordWrap(false)
        row.cells[i] = t
    end
    function row:Lay(w)
        local free = math.max(80, w - 20 - fixed - 8 * (#HCOLS - 1))
        local x = 10
        for i, c in ipairs(HCOLS) do
            local cw = c[2] > 0 and c[2] or free
            local t = self.cells[i]
            t:ClearAllPoints()
            t:SetPoint("LEFT", self, "LEFT", x, 0)
            t:SetWidth(cw)
            x = x + cw + 8
        end
    end
end
function Lev.History()
    local G = FDJ.GoldRate
    if not G then return end
    if not history then
        local f = Kit.Window("FojjiCoreInstanceHistory", "Instance history", 620, 440)
        f.colHead = CreateFrame("Frame", nil, f)
        f.colHead:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -4)
        f.colHead:SetPoint("TOPRIGHT", f.head, "BOTTOMRIGHT", 0, -4)
        f.colHead:SetHeight(20)
        historyCells(f.colHead)
        for i, c in ipairs(HCOLS) do f.colHead.cells[i]:SetText(FDJ.Paint("muted", c[1])) end
        f.scroll = Kit.Scroller(f)
        f.scroll:SetPoint("TOPLEFT", f.colHead, "BOTTOMLEFT", 0, -2)
        f.scroll:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -6, 40)
        f.foot = Kit.Text(f, "small", C.muted, "LEFT")
        f.foot:SetPoint("BOTTOMLEFT", 12, 14)
        f.foot:SetPoint("RIGHT", -12, 0)
        f.foot:SetWordWrap(false)
        f.rows = Kit.Pool(function()
            local row = Kit.Row(f.scroll.content, 22)
            historyCells(row)
            row:SetScript("OnEnter", function(self)
                self:Hover(true)
                if self.tip then Kit.Tip(self, self.tip[1], { unpack(self.tip, 2) }) end
            end)
            row:SetScript("OnLeave", function(self) self:Hover(false) Kit.HideTip() end)
            return row
        end)
        function f:Paint()
            self.rows:Reset()
            local s = FDJ.char and FDJ.char.goldRate
            local runs = s and s.runs or {}
            local w = self.scroll:GetWidth() or 600
            self.colHead:Lay(w)
            local y, total, hour = 0, 0, 0
            for _, e in ipairs(runs) do
                local net = G.RunNet(e)
                total = total + net
                if (e.t or 0) > time() - 3600 then hour = hour + 1 end
                local row = self.rows:Get()
                row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
                row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
                row:Lay(w)
                local c = row.cells
                c[1]:SetText(FDJ.Paint("muted", when(e.t)))
                c[2]:SetText((e.name or "?") .. (e.diff and FDJ.Paint("dim", "  " .. e.diff) or ""))
                c[3]:SetText(shortTime(e.secs))
                c[4]:SetText(tostring(G.Kills(e)))
                c[5]:SetText(tostring(G.Looted(e)))
                c[6]:SetText(signed(G, net))
                row.tip = { e.name or "?", when(e.t) .. (e.ended and (" to " .. date("%H:%M", e.ended)) or ""),
                    Addon.Tr("Earned: %s"):format((e.earned or 0) >= 1 and G.Coins(e.earned) or Addon.Tr("none")),
                    Addon.Tr("Spent: %s"):format((e.spent or 0) >= 1 and G.Coins(e.spent) or Addon.Tr("none")),
                    (e.xp or 0) > 0 and ("XP: " .. e.xp) or nil }
                y = y + 22
            end
            local cur = s and s.run
            if #runs == 0 then
                local row = self.rows:Get()
                row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, 0)
                row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
                row:Lay(w)
                for i = 1, #row.cells do row.cells[i]:SetText("") end
                row.cells[2]:SetText(FDJ.Paint("dim", "No dungeon or raid visits yet."))
                row.tip = nil
                y = 22
            end
            self.scroll:SetContentHeight(y)
            local bits = { #runs .. (#runs == 1 and " visit" or " visits") }
            if #runs > 0 then bits[#bits + 1] = Addon.Tr("Total") .. " " .. signed(G, total) end
            if #runs > 0 then bits[#bits + 1] = Addon.Tr("Average") .. " " .. signed(G, total / #runs) end
            bits[#bits + 1] = "Entered in the last hour: " .. (hour + (cur and (cur.t or 0) > time() - 3600 and 1 or 0))
            self.foot:SetText(table.concat(bits, FDJ.Paint("dim", "   ·   ")))
        end
        f:SetScript("OnShow", function(self) self:Paint() end)
        f.scroll:HookScript("OnSizeChanged", function() if f:IsShown() then f:Paint() end end)
        history = f
    end
    if history:IsShown() then history:Hide() else history:Show() end
end
function Lev.HistoryRepaint() if history and history:IsShown() then history:Paint() end end

-- The earlier days and the recent runs hardly ever change, yet the numbers are refreshed every
-- second inside a dungeon: between full repaints their rows are kept for a few seconds.
local KEEP_ROWS = 10
local kept = {}
local function keptRows(quick, key, fold)
    local k = kept[key]
    local now = GetTime()
    if quick and k and k.fold == fold and now >= k.at and now - k.at < KEEP_ROWS then return k.rows end
    return nil
end
local function keepRows(key, fold, rows)
    local k = kept[key]
    if not k then k = {} kept[key] = k end
    k.rows, k.fold, k.at = rows, fold, GetTime()
    return rows
end
-- an item's icon, colour and name as one text, made once its name is known
local itemLabels, QUALITY_BAR = {}, {}
local function itemLabel(id)
    local hit = itemLabels[id]
    if hit then return hit[1], hit[2] end
    local name, _, q = C_Item.GetItemInfo(id)
    if not name and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400
    local qc = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    local label = ("|T%s:16:16:0:0:64:64:5:59:5:59|t "):format(tostring(icon))
        .. (qc and qc.hex or "|cffffffff") .. (name or ("item " .. id)) .. "|r"
    local bar = GOLD_C
    if qc then
        bar = QUALITY_BAR[q]
        if not (bar and bar[1] == qc.r and bar[2] == qc.g and bar[3] == qc.b) then
            bar = { qc.r, qc.g, qc.b }
            QUALITY_BAR[q] = bar
        end
    end
    if name and type(name) == "string" and readable(name) and readable(icon) then itemLabels[id] = { label, bar } end
    return label, bar
end

local function goldTexts(G, quick)
    local d = G.Data()
    local net = d.earned + (d.items or 0) - d.spent
    local lines = {}
    -- gold per hour is the headline; your gold sits under it as a plain row
    lines[#lines + 1] = { "Gold per hour", (d.rate and d.rate >= 1) and (G.Coins(d.rate, 15) .. FDJ.Paint("muted", " /hr")) or DASH, hero = true }
    -- today (since the realm's midnight): what it has made, and its own rate
    if d.today then
        local t = d.today
        local all, chars = G.TodayAll()
        lines[#lines + 1] = { "Today", signed(G, t.net) .. ((t.rate and t.rate >= 1) and (FDJ.Paint("muted", "  ·  ") .. G.Coins(t.rate) .. FDJ.Paint("muted", " /hr")) or ""), sub = true,
            tip = chars > 1 and { "Today", Addon.Tr("This character: %s"):format(signed(G, t.net)), Addon.Tr("All characters: %s"):format(signed(G, all)) } or nil }
    end
    if G.Show("Money") and d.money then lines[#lines + 1] = { "Your gold", G.Coins(d.money, 14), sub = true } end
    lines[#lines + 1] = foldHead("This session", "Session", FDJ.Paint("muted", shortTime(d.secs)))
    if not folded("Session") then
        -- coins in, what your loot is worth, coins out, and what that adds up to
        lines[#lines + 1] = { "Earned", plus(G, d.earned) }
        if d.items then lines[#lines + 1] = { "Items", plus(G, d.items) } end
        lines[#lines + 1] = { "Spent", minus(G, d.spent) }
        lines[#lines + 1] = { "Total", signed(G, net) }
    end
    -- the dungeon you're in
    local r = d.run
    if r and G.Show("Runs") then
        -- folded, the heading still shows how long you've been inside
        local fRun = folded("Run")
        lines[#lines + 1] = foldHead(r.name or "?", "Run", fRun and FDJ.Paint("muted", shortTime(r.secs)) or FDJ.Paint("good", "INSIDE"))
        if not fRun then
            lines[#lines + 1] = { "Time inside", shortTime(r.secs) }
            lines[#lines + 1] = { "Mobs killed", tostring(r.kills or 0) }
            lines[#lines + 1] = { "Items looted", tostring(r.looted or 0) }
            if (r.xp or 0) > 0 then lines[#lines + 1] = { "XP", BreakUpLargeNumbers and BreakUpLargeNumbers(r.xp) or tostring(r.xp) } end
            lines[#lines + 1] = { "Earned", plus(G, r.earned) }
            if r.items then lines[#lines + 1] = { "Items", plus(G, r.items) } end
            if (r.spent or 0) >= 1 then lines[#lines + 1] = { "Spent", minus(G, r.spent) } end
            lines[#lines + 1] = { "Total", signed(G, r.net) }
        end
    end
    -- what you've looted (in this dungeon, or this session), most valuable first
    if G.Show("Loot") and #d.loot > 0 then
        local total, seen = 0, 0
        local best = d.loot[1] and d.loot[1].value or 0
        for _, e in ipairs(d.loot) do if e.value then total = total + e.value end end
        -- the total value at the top, by the heading
        lines[#lines + 1] = foldHead("Items", "Items", total >= 1 and G.Coins(total) or "")
        for i, e in ipairs(d.loot) do
            if i <= LOOT_SHOWN and not folded("Items") then
                local label, barColor = itemLabel(e.id)
                if e.n > 1 then label = label .. FDJ.Paint("muted", " x" .. e.n) end
                lines[#lines + 1] = { label, e.value and ((e.kind == "ah" and FDJ.Paint("dim", "AH  ") or "") .. G.Coins(e.value)) or FDJ.Paint("dim", "-"), item = e.id,
                    bar = (e.value and best > 0) and (e.value / best) or nil, barColor = barColor }
                seen = i
            end
        end
        if #d.loot > seen and not folded("Items") then lines[#lines + 1] = { FDJ.Paint("muted", Addon.Tr("and %d more"):format(#d.loot - seen)), "" } end
    end
    -- earlier days, newest first
    local dayFold = folded("Days")
    local dayRows = keptRows(quick, "days", dayFold)
    if not dayRows then
        dayRows = {}
        local days = G.Days(DAYS_SHOWN)
        if #days > 0 then
            local week = 0
            for _, e in ipairs(days) do week = week + e.net end
            dayRows[#dayRows + 1] = foldHead("Earlier days", "Days", signed(G, week))
            if not dayFold then
                for _, e in ipairs(days) do
                    local stamp = dayName(e.key)
                    local tip = { stamp, Addon.Tr("Time played: %s"):format(shortTime(e.secs)),
                        Addon.Tr("Earned: %s"):format((e.earned or 0) >= 1 and G.Coins(e.earned) or Addon.Tr("none")) }
                    if e.items then tip[#tip + 1] = Addon.Tr("Items: %s"):format(e.items >= 1 and G.Coins(e.items) or Addon.Tr("none")) end
                    tip[#tip + 1] = Addon.Tr("Spent: %s"):format((e.spent or 0) >= 1 and G.Coins(e.spent) or Addon.Tr("none"))
                    if e.rate and e.rate >= 1 then tip[#tip + 1] = Addon.Tr("Per hour: %s"):format(G.Coins(e.rate)) end
                    if e.all and math.abs(e.all - e.net) >= 1 then tip[#tip + 1] = "All characters: " .. signed(G, e.all) end
                    dayRows[#dayRows + 1] = { FDJ.Paint("muted", shortTime(e.secs)) .. "  " .. stamp, signed(G, e.net), tip = tip }
                end
            end
        end
        keepRows("days", dayFold, dayRows)
    end
    for i = 1, #dayRows do lines[#lines + 1] = dayRows[i] end
    -- your last few dungeon runs
    if G.Show("Runs") and #d.runs > 0 then
        local runFold = folded("Runs")
        local runRows = keptRows(quick, "runs", runFold)
        if runRows and (runRows.count ~= #d.runs or runRows.first ~= d.runs[1]) then runRows = nil end
        if not runRows then
            runRows = { count = #d.runs, first = d.runs[1] }
            runRows[#runRows + 1] = foldHead("Recent runs", "Runs", FDJ.Paint("muted", #d.runs .. (#d.runs == 1 and " run" or " runs")))
            if not runFold then
                for i = 1, math.min(RUNS_SHOWN, #d.runs) do
                    local e = d.runs[i]
                    -- name and time on the row (short enough to fit); the details on hover
                    local stamp = when(e.t):gsub("^Today ", "")
                    local mins = math.max(1, math.floor((e.secs or 0) / 60 + 0.5))
                    runRows[#runRows + 1] = { FDJ.Paint("muted", shortTime(e.secs)) .. "  " .. (e.name or "?"),
                        signed(G, G.RunNet(e)),
                        tip = { e.name or "?", (e.diff and (e.diff .. "  ·  ") or "") .. when(e.t), Addon.Tr("Time inside: %s"):format(shortTime(e.secs)),
                            Addon.Tr("Mobs killed: %s"):format(G.Kills(e)), Addon.Tr("Items looted: %s"):format(G.Looted(e)),
                            Addon.Tr("Earned: %s"):format((e.earned or 0) >= 1 and G.Coins(e.earned) or Addon.Tr("none")), Addon.Tr("Spent: %s"):format((e.spent or 0) >= 1 and G.Coins(e.spent) or Addon.Tr("none")) } }
                end
            end
            keepRows("runs", runFold, runRows)
        end
        for i = 1, #runRows do lines[#lines + 1] = runRows[i] end
    end
    -- nothing in the header until there's a rate worth showing
    return (d.rate and d.rate >= 1) and (G.Coins(d.rate) .. FDJ.Paint("muted", " /hr")) or "", lines
end

-- plain label/value rows for GPH (no icon or level column, so nothing is indented)
local goldRowPool = Kit.Pool(function()
    local r = CreateFrame("Frame", nil, UIParent)
    r:SetHeight(20)
    Kit.Fill(r, { 0.094, 0.094, 0.094 }, 1, "BACKGROUND", 0)
    r.bg = r:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.bg:SetAllPoints()
    r.div = r:CreateTexture(nil, "OVERLAY")
    r.div:SetPoint("BOTTOMLEFT", 8, 0)
    r.div:SetPoint("BOTTOMRIGHT", -6, 0)
    Addon.UIKit.PixelLine(r.div)
    -- a thin share bar along the bottom (sources, spending, top loot)
    r.bar = r:CreateTexture(nil, "ARTWORK")
    r.bar:SetPoint("BOTTOMLEFT", 8, 2)
    r.bar:SetHeight(2)
    r.bar:Hide()
    -- the gold strip down the left of the headline row
    r.accent = r:CreateTexture(nil, "ARTWORK")
    r.accent:SetPoint("TOPLEFT", 0, 0)
    r.accent:SetPoint("BOTTOMLEFT", 0, 0)
    r.accent:SetWidth(2)
    r.accent:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 0.9)
    r.accent:Hide()
    r.right = strong(Kit.Text(r, "small", C.white, "RIGHT"))
    r.right:SetPoint("RIGHT", -6, 0)
    r.name = strong(Kit.Text(r, "small", C.white, "LEFT"))
    r.name:SetPoint("LEFT", 8, 0)
    r.name:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
    r.name:SetWordWrap(false)
    r:SetScript("OnEnter", function(self)
        if self.fold then self.bg:SetColorTexture(1, 1, 1, 0.04) return end
        if not (self.item or self.tip) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.item then
            if FDJ.ItemTip then FDJ.ItemTip(self.item) else GameTooltip:SetItemByID(self.item) end
        else
            GameTooltip:SetText(Addon.TrText(self.tip[1]), 1, 0.82, 0)
            for k = 2, #self.tip do GameTooltip:AddLine(Addon.TrText(self.tip[k]), 0.85, 0.87, 0.9) end
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function(self)
        if self.fold then self.bg:SetColorTexture(0, 0, 0, 0) return end
        GameTooltip:Hide()
    end)
    -- click a section heading to fold it
    r:SetScript("OnMouseUp", function(self)
        if not self.fold then return end
        FDJ:SetOption("goldFold" .. self.fold, (not FDJ:Option("goldFold" .. self.fold)) or nil)
        if Lev.Paint then Lev.Paint() end
    end)
    return r
end)

-- only the headline rate (what goldTexts returns first), without building the rows
local function goldHead(G)
    if not G.Rate then return (goldTexts(G)) end
    local rate = G.Rate()
    return (rate and rate >= 1) and (G.Coins(rate) .. FDJ.Paint("muted", " /hr")) or ""
end

-- the rows (plus Per hour first when there's no header to show it)
local function goldRows(parent, x, y, W, withRate)
    local head, lines = goldTexts(FDJ.GoldRate)
    if withRate then table.insert(lines, 1, { "Per hour", head }) end
    local rows = {}
    local stripe = 0
    for i, line in ipairs(lines) do
        local r = goldRowPool:Get()
        adopt(r, parent)
        local h = line.hero and 30 or line.sub and 24 or (line.head and 24 or (line.bar and 21 or 19))
        if line.head and i > 1 then y = y + 4 end
        r:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
        r:SetWidth(W)
        r:SetHeight(h)
        Kit.SetFont(r.right, line.hero and "large" or line.sub and "normal" or "small")
        Kit.SetFont(r.name, line.head and "tiny" or line.hero and "normal" or "small")
        r.accent:SetShown(line.hero and true or false)
        if line.head then
            -- a section title: small gold caps over a faint gold line
            r.bg:SetColorTexture(0, 0, 0, 0)
            r.div:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 0.25)
            r.div:Show()
            r.name:SetText((line.chev or "") .. FDJ.Paint(GOLD_C, line.head:upper()))
            r.right:SetText(line.tag or "")
            stripe = 0
        else
            stripe = stripe + 1
            if line.hero then
                -- the headline: gold-tinted, gold label, big number
                r.bg:SetColorTexture(GOLD_C[1], GOLD_C[2], GOLD_C[3], 0.10)
                r.div:Hide()
                r.name:SetText(FDJ.Paint(GOLD_C, line[1]))
            else
                r.bg:SetColorTexture(1, 1, 1, line.sub and 0.03 or (stripe % 2 == 0 and 0.025 or 0))
                r.div:Hide()
                r.name:SetText(line.item and line[1] or FDJ.Paint(line.sub and "text" or "muted", line[1]))
            end
            r.right:SetText(line[2])
        end
        if line.bar and line.bar > 0 then
            local c = line.barColor or GOLD_C
            r.bar:SetColorTexture(c[1], c[2], c[3], 0.3)
            r.bar:SetWidth(math.max(2, math.floor((W - 14) * math.min(1, line.bar))))
            r.bar:Show()
        else
            r.bar:Hide()
        end
        r.item, r.tip, r.fold = line.item, line.tip, line.fold
        r.key = line.head or line.item or line[1]
        r:EnableMouse((line.item or line.tip or line.fold) and true or false)
        rows[i] = r
        y = y + h
    end
    return y, rows
end

-- refreshes only the numbers (called every few seconds and when your gold changes)
function Lev.GoldTick()
    local ui = goldUI
    if not (ui and ui.frame:IsVisible()) then return end
    -- folded to its headline: no rows to refresh, so only the rate is worked out
    if ui.rate and #ui.rows == 0 then
        ui.rate:SetText(goldHead(FDJ.GoldRate))
        return
    end
    local head, lines = goldTexts(FDJ.GoldRate, true)
    if ui.withRate then table.insert(lines, 1, { "Per hour", head }) end
    if #lines ~= #ui.rows and #ui.rows > 0 then Lev.Paint() return end
    -- same number of rows but different ones (a section came and another went): draw it again
    for i, line in ipairs(lines) do
        local r = ui.rows[i]
        if r and r.key ~= (line.head or line.item or line[1]) then Lev.Paint() return end
    end
    if ui.rate then ui.rate:SetText(head) end
    for i, line in ipairs(lines) do
        local r = ui.rows[i]
        if r then
            if line.head then r.right:SetText(line.tag or "") else r.right:SetText(line[2]) end
        end
    end
end

local SECTIONS = { { "XP", "LEV_XP_TITLE", "crisp-xp" }, { "Camp", "LEV_CAMP_TITLE", "crisp-flame" } }

local function paintHost(f)
    local w = win()
    local W = WIDTH - 12
    local xpOn, campOn = toolOn("XP"), toolOn("Camp")
    do
        local main = xpOn and "XP" or "Cap"
        f.main = main
        f.folded = w.levFold[main]
        f.title:SetText((main == "Cap" and not campOn) and "GPH" or L[main == "XP" and "LEV_XP_TITLE" or "LEV_CAMP_TITLE"])
        Kit.Crisp(f.fold.glyph, f.folded and "fc:icon-chevron-right" or "fc:icon-chevron-down", 12)
        local out = xpOn and campOn and not w.levFold.Camp
        f.camp:SetShown(xpOn and campOn)
        f.cog:ClearAllPoints()
        f.cog:SetPoint("RIGHT", (xpOn and campOn) and f.camp or f.fold, "LEFT", 0, 0)
        if f.reset then f.reset:SetShown(not xpOn and not campOn and goldOn()) end
        f.camp:SetActive(out)
        f.camp.lit:SetShown(out)
        if out then
            if not f.camp.pulse:IsPlaying() then f.camp.pulse:Play() end
        else
            f.camp.pulse:Stop()
        end
    end
    local pop = f.pop
    local y, timers = 5, false
    f:SetWidth(WIDTH)
    if f.folded then
        f.body:Hide()
    else
        f.body:Show()
        if xpOn then
            y = paintXP(f.body, 5, y, WIDTH - 10) + 5
        elseif campOn then
            -- without the XP list the campfires take over the main panel: widen it so the icons fit inside
            local widest
            y, timers, widest = paintCamp(f.body, 6, y, W, 8)
            f:SetWidth(math.max(WIDTH, math.ceil(widest or 0) + 8))
            y = y + 8
        elseif goldOn() then
            -- only gold per hour is left, so it fills the window
            local rows
            y, rows = goldRows(f.body, 5, y, WIDTH - 10, true)
            goldUI = { frame = f.body, rows = rows, withRate = true }
            y = y + 5
        end
    end
    do
        -- gold per hour sits in its own panel under the window, with its own fold
        local gp = f.gph
        if goldOn() and (xpOn or campOn) and not w.levFold.Gph then
            gp:Show()
            local folded = w.levMin.Gph
            local head = folded and goldHead(FDJ.GoldRate) or ""
            -- the rate sits in the title only while the panel is folded (open, it's the first row)
            gp.rate:SetText(folded and head or "")
            Kit.Crisp(gp.fold.glyph, folded and "fc:icon-chevron-right" or "fc:icon-chevron-down", 12)
            local rows = {}
            if folded then
                gp.body:Hide()
                gp:SetHeight(28)
            else
                gp.body:Show()
                local py
                py, rows = goldRows(gp.body, 5, 5, (f:GetWidth() or WIDTH) - 12)
                gp:SetHeight(26 + py + 5)
            end
            goldUI = { frame = gp, rate = folded and gp.rate or nil, rows = rows }
        else
            gp:Hide()
        end
    end
    do
        if xpOn and campOn and not w.levFold.Camp then
            pop:Show()
            if w.levMin.Pop then
                pop.body:Hide()
                pop:SetHeight(28)
            else
                pop.body:Show()
                local py
                py, timers = paintCamp(pop.body, 6, 6, W, 12)
                pop:SetHeight(26 + py + 8)
            end
        elseif pop then
            pop:Hide()
        end
    end
    f:SetHeight(f.folded and 28 or 26 + y)
    return timers
end

function Lev.Paint()
    if Lev.CampEvents then Lev.CampEvents() end
    if Lev.GuildEvents then Lev.GuildEvents() end
    if boxes.more then boxes.more:Hide() end
    if boxes.rate then boxes.rate:Hide() end
    boxes:Reset()
    goldUI = nil
    xpRows:Reset()
    goldRowPool:Reset()
    campRows:Reset()
    local timers = false
    for _, f in pairs(hosts) do
        if f:IsShown() and paintHost(f) then timers = true end
    end
    if timers and not ticker then
        ticker = C_Timer.NewTicker(1, tickCamp)
    elseif not timers and ticker then
        ticker:Cancel()
        ticker = nil
    end
end

function Lev.Refresh()
    if anyShowing() then FDJ.Calm("lev-paint", 0.3, Lev.Paint) end
end

local function makeHost(name)
    local f = CreateFrame("Frame", "FojjiCoreLevel" .. name, UIParent)
    f.key = name
    f:SetSize(WIDTH, 60)
    f:SetFrameStrata("MEDIUM")
    Addon.FreeWindow(f)
    f:SetMovable(true)
    f:EnableMouse(true)
    Kit.Fill(f, C.frame, 0.95)
    Kit.Edge(f, C.border)
    local head = CreateFrame("Frame", nil, f)
    head:SetPoint("TOPLEFT", 1, -1)
    head:SetPoint("TOPRIGHT", -1, -1)
    head:SetHeight(26)
    Kit.Fill(head, C.header)
    Kit.Gradient(head, "VERTICAL", C.accent, 0, 0.09, "BACKGROUND", 1)
    Kit.Line(head, "BOTTOM", C.borderDim, 0.6)
    local accent = head:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT")
    accent:SetPoint("TOPRIGHT")
    Addon.UIKit.PixelLine(accent)
    accent:SetColorTexture(RGB(C.accent, 0.8))
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function()
        f.dragged = true
        f:StartMoving()
    end)
    head:SetScript("OnMouseUp", function(_, button)
        if button == "LeftButton" and not f.dragged and f.fold and f.fold:IsEnabled() then f.fold:Click() end
        f.dragged = nil
    end)
    head:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        f:SetUserPlaced(false)
        local l, t = f:GetLeft(), f:GetTop()
        if l and t then FDJ.db.window["lev" .. name] = { l, t } end
    end)
    f.glyph = head:CreateTexture(nil, "ARTWORK")
    f.glyph:SetSize(16, 16)
    Kit.Logo(f.glyph)
    f.glyph:SetPoint("LEFT", 8, 0)
    f.title = Kit.Text(head, "small", C.white, "LEFT")
    Kit.SetFont(f.title, "normal")
    f.title:SetPoint("LEFT", f.glyph, "RIGHT", 7, 0)
    do
        f.close = Kit.IconButton(head, "ui-close", 20, CLOSE or "Close", function()
            Lev.Hide("All")
        end)
        f.close:SetPoint("RIGHT", -2, 0)
        f.fold = Kit.IconButton(head, "fc:icon-chevron-down", 20, nil, function()
            local w = win()
            w.levFold[f.main] = not w.levFold[f.main] or nil
            Lev.Paint()
        end)
        f.fold:SetPoint("RIGHT", f.close, "LEFT", 0, 0)
    end
    do
        f.camp = Kit.IconButton(head, "crisp-flame", 20, L.LEV_CAMP_TITLE, function()
            local w = win()
            w.levFold.Camp = not w.levFold.Camp or nil
            Lev.Paint()
        end)
        f.camp:SetPoint("RIGHT", f.fold, "LEFT", -2, 0)
        f.cog = Kit.IconButton(head, "fc:icon-gear", 20, nil, function(self) campMenu(self) end)
        -- when gold per hour is the only panel it fills the window, so its Reset moves up here
        f.reset = Kit.IconButton(head, "fc:icon-reset", 20, "Reset", function()
            local G = FDJ.GoldRate
            if G and G.Reset then G.Reset() end
        end)
        f.reset:SetPoint("RIGHT", f.cog, "LEFT", 0, 0)
        f.reset:Hide()
        f.camp.lit = f.camp:CreateTexture(nil, "BACKGROUND", nil, 1)
        f.camp.lit:SetAllPoints()
        f.camp.lit:SetColorTexture(RGB(C.accent, 0.16))
        f.camp.lit:Hide()
        f.camp.pulse = f.camp.lit:CreateAnimationGroup()
        f.camp.pulse:SetLooping("BOUNCE")
        local fade = f.camp.pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.35)
        fade:SetDuration(1.6)
        fade:SetSmoothing("IN_OUT")
        local pop = CreateFrame("Frame", nil, f)
        pop:SetSize(POP_W, 60)
        pop:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
        pop:EnableMouse(true)
        Kit.Fill(pop, C.frame, 0.95)
        Kit.Edge(pop, C.border)
        local ph = CreateFrame("Button", nil, pop)
        ph:SetPoint("TOPLEFT", 1, -1)
        ph:SetPoint("TOPRIGHT", -1, -1)
        ph:SetHeight(26)
        Kit.Fill(ph, C.header)
        Kit.Gradient(ph, "VERTICAL", C.accent, 0, 0.09, "BACKGROUND", 1)
        Kit.Line(ph, "BOTTOM", C.borderDim, 0.6)
        local pline = ph:CreateTexture(nil, "ARTWORK")
        pline:SetPoint("TOPLEFT")
        pline:SetPoint("TOPRIGHT")
        Addon.UIKit.PixelLine(pline)
        pline:SetColorTexture(RGB(C.accent, 0.8))
        local phl = Kit.Fill(ph, C.white, 0, "BORDER")
        ph:SetScript("OnEnter", function() phl:SetColorTexture(1, 1, 1, 0.04) end)
        ph:SetScript("OnLeave", function() phl:SetColorTexture(1, 1, 1, 0) end)
        ph:SetScript("OnClick", function()
            local w = win()
            w.levMin.Pop = not w.levMin.Pop or nil
            Lev.Paint()
        end)
        local pg = Kit.Glyph(ph, "crisp-flame", 14, C.accent)
        pg:SetPoint("LEFT", 8, 0)
        local pt = Kit.Text(ph, "small", C.white, "LEFT")
        pt:SetPoint("LEFT", pg, "RIGHT", 7, 0)
        pt:SetText(L.LEV_CAMP_TITLE)
        local tuck = Kit.IconButton(ph, "fc:icon-chevron-right", 20, nil, function()
            win().levFold.Camp = true
            Lev.Paint()
        end)
        Kit.Crisp(tuck.glyph, "fc:icon-chevron-right", 12, true)
        tuck:SetPoint("RIGHT", -2, 0)
        local pcog = Kit.IconButton(ph, "fc:icon-gear", 20, nil, function(self) campMenu(self) end)
        pcog:SetPoint("RIGHT", tuck, "LEFT", 0, 0)
        pop.body = CreateFrame("Frame", nil, pop)
        pop.body:SetPoint("TOPLEFT", ph, "BOTTOMLEFT", 0, 0)
        pop.body:SetPoint("TOPRIGHT", ph, "BOTTOMRIGHT", 0, 0)
        pop.body:SetPoint("BOTTOM", pop, "BOTTOM", 0, 1)
        pop:Hide()
        f.pop = pop
    end
    do
        local gp = CreateFrame("Frame", nil, f)
        gp:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -4)
        gp:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -4)
        gp:SetHeight(28)
        gp:EnableMouse(true)
        Kit.Fill(gp, C.frame, 0.95)
        Kit.Edge(gp, C.border)
        local gh = CreateFrame("Button", nil, gp)
        gh:SetPoint("TOPLEFT", 1, -1)
        gh:SetPoint("TOPRIGHT", -1, -1)
        gh:SetHeight(26)
        Kit.Fill(gh, C.header)
        Kit.Gradient(gh, "VERTICAL", C.accent, 0, 0.09, "BACKGROUND", 1)
        Kit.Line(gh, "BOTTOM", C.borderDim, 0.6)
        local gline = gh:CreateTexture(nil, "ARTWORK")
        gline:SetPoint("TOPLEFT")
        gline:SetPoint("TOPRIGHT")
        Addon.UIKit.PixelLine(gline)
        gline:SetColorTexture(RGB(C.accent, 0.8))
        local ghl = Kit.Fill(gh, C.white, 0, "BORDER")
        gh:SetScript("OnEnter", function() ghl:SetColorTexture(1, 1, 1, 0.04) end)
        gh:SetScript("OnLeave", function() ghl:SetColorTexture(1, 1, 1, 0) end)
        local function fold()
            local w = win()
            w.levMin.Gph = not w.levMin.Gph or nil
            Lev.Paint()
        end
        gh:SetScript("OnClick", fold)
        gh:RegisterForDrag("LeftButton")
        gh:SetScript("OnDragStart", function() f:StartMoving() end)
        gh:SetScript("OnDragStop", function()
            f:StopMovingOrSizing()
            f:SetUserPlaced(false)
            local l, t = f:GetLeft(), f:GetTop()
            if l and t then FDJ.db.window["lev" .. name] = { l, t } end
        end)
        local coin = gh:CreateTexture(nil, "ARTWORK")
        coin:SetSize(14, 14)
        coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
        coin:SetPoint("LEFT", 9, 0)
        local gt = Kit.Text(gh, "small", C.white, "LEFT")
        gt:SetPoint("LEFT", coin, "RIGHT", 7, 0)
        gt:SetText("GPH")
        gp.close = Kit.IconButton(gh, "ui-close", 20, CLOSE or "Close", function()
            win().levFold.Gph = true
            Lev.Paint()
        end)
        gp.close:SetPoint("RIGHT", -2, 0)
        gp.fold = Kit.IconButton(gh, "fc:icon-chevron-down", 20, nil, fold)
        gp.fold:SetPoint("RIGHT", gp.close, "LEFT", 0, 0)
        gp.cog = Kit.IconButton(gh, "fc:icon-gear", 20, nil, function(self) goldMenu(self) end)
        gp.cog:SetPoint("RIGHT", gp.fold, "LEFT", 0, 0)
        -- start the count again (same as Reset in the cog)
        gp.reset = Kit.IconButton(gh, "fc:icon-reset", 20, "Reset", function()
            local G = FDJ.GoldRate
            if G and G.Reset then G.Reset() end
        end)
        gp.reset:SetPoint("RIGHT", gp.cog, "LEFT", 0, 0)
        gp.rate = strong(Kit.Text(gh, "small", C.white, "RIGHT"))
        gp.rate:SetPoint("RIGHT", gp.reset, "LEFT", -4, 0)
        gp.body = CreateFrame("Frame", nil, gp)
        gp.body:SetPoint("TOPLEFT", gh, "BOTTOMLEFT", 0, 0)
        gp.body:SetPoint("TOPRIGHT", gh, "BOTTOMRIGHT", 0, 0)
        gp.body:SetPoint("BOTTOM", gp, "BOTTOM", 0, 1)
        gp:Hide()
        f.gph = gp
    end
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    f.body:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    f.body:SetPoint("BOTTOM", f, "BOTTOM", 0, 1)
    local pos = FDJ.db.window["lev" .. name]
    if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
    else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -260) end
    f:Hide()
    f:SetScript("OnShow", function()
        if toolOn("XP") then
            xp.dirty, xp.snapGuild = true, true
        end
        if not campOff() then
            scanCamp()
            local ch = FDJ.GroupChannel()
            if ch then
                sendCamp(true)
                transmit(CAMP_PREFIX, "R", ch)
            end
        end
        Lev.Paint()
    end)
    f:SetScript("OnHide", function()
        Kit.HideTip()
        Lev.CampEvents()
        Lev.GuildEvents()
        if not anyShowing() and ticker then ticker:Cancel() ticker = nil end
    end)
    hosts[name] = f
    return f
end

local events = CreateFrame("Frame")
local wasGrouped
local autoOpened = {}

function Lev.Show(tool, auto)
    if off() then return end
    if not toolOn(tool) then tool = "Camp" end
    if auto and raidHidden() then return end
    local name = hostName(tool)
    local f = hosts[name] or makeHost(name)
    if not auto then
        local w = win()
        -- the Campfires beside the XP list keep their own choice when the XP list isn't there
        if tool ~= "Camp" or xpWant() then w.levFold[tool] = nil end
        w.levFold[toolOn("XP") and "XP" or "Cap"] = nil
        if tool == "Camp" and xpWant() then w.levMin.Pop = nil end
    end
    if f:IsShown() then
        Lev.Paint()
    else
        f:Show()
        autoOpened[name] = auto or nil
    end
    if not auto then autoOpened[name] = nil end
end

function Lev.Hide(name)
    for key, f in pairs(hosts) do
        if not name or key == name then
            f:Hide()
            autoOpened[key] = nil
        end
    end
end

function Lev.IsOpen(tool)
    if tool then local f = hosts[hostName(tool)] return f ~= nil and f:IsShown() end
    for _, f in pairs(hosts) do if f:IsShown() then return true end end
    return false
end

function Lev.Toggle(tool)
    local name = hostName(tool)
    local f = hosts[name]
    if f and f:IsShown() then Lev.Hide(name) else Lev.Show(tool) end
end

local CAMP_GROUP_EVENTS = { "BAG_UPDATE_DELAYED", "SKILL_LINES_CHANGED", "PLAYER_REGEN_ENABLED" }
local campListening
local function campGroupEvents(on)
    on = ((on and not FDJ.Quiet()) or showing("Camp")) and not campOff()
    if on == campListening then return end
    campListening = on
    if on then
        events:RegisterUnitEvent("UNIT_AURA", "player")
        for _, e in ipairs(CAMP_GROUP_EVENTS) do events:RegisterEvent(e) end
    else
        events:UnregisterEvent("UNIT_AURA")
        for _, e in ipairs(CAMP_GROUP_EVENTS) do events:UnregisterEvent(e) end
    end
end
local guildListening
function Lev.GuildEvents()
    local want = not capped() and showing("XP") and not opt("levPartyOnly") and IsInGuild() and true or false
    if want == guildListening then return end
    guildListening = want
    if want then
        events:RegisterEvent("GUILD_ROSTER_UPDATE")
        -- ask the game for the roster, so the list fills without opening the guild window
        if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
    else
        events:UnregisterEvent("GUILD_ROSTER_UPDATE")
    end
end

function Lev.CampEvents()
    if not off() then campGroupEvents(inGroup() and true or false) end
end

local function onGroupChange()
    local grouped = inGroup() and true or false
    xp.dirty = true
    campGroupEvents(grouped)
    if grouped and not wasGrouped then
        if Lev.ShowMode() ~= "manual" then Lev.Open(true) end
        local ch = FDJ.GroupChannel()
        if ch then
            C_Timer.After(0.5 + math.random(), function()
                if off() then return end
                if not capped() then
                    transmit(XP_PREFIX, "Q1", ch)
                    sendXP(true, ch)
                    xp.askedAt = GetTime()
                    C_Timer.After(NO_ADDON_AFTER + 0.5, Lev.Refresh)
                end
                if campOff() then return end
                scanCamp()
                transmit(CAMP_PREFIX, "R", ch)
                sendCamp(true)
            end)
        end
    elseif not grouped and wasGrouped and Lev.ShowMode() ~= "always" and not soloOpen() then
        for name in pairs(autoOpened) do Lev.Hide(name) end
    end
    local hidden = raidHidden()
    if hidden and not Lev.raidHid then Lev.Hide()
    elseif not hidden and Lev.raidHid and grouped and Lev.ShowMode() ~= "manual" then Lev.Open(true) end
    Lev.raidHid = hidden
    wasGrouped = grouped
    Lev.Refresh()
end

local function campChanged()
    if inGroup() then sendCamp(false) end
    Lev.Refresh()
end
local function connChanged() xp.dirty = true Lev.Refresh() end
local function xpChanged() sendXP(false) Lev.Refresh() end
local function buffChanged()
    if campListening and not InCombatLockdown() and scanBuff() then campChanged() end
end
local bagsChanged = FDJ.BackgroundScan("lev-camp-bags", 1, 4.9, function()
    if campListening and scanItems() then campChanged() end
end)
local skillsChanged = FDJ.BackgroundScan("lev-camp-skills", 1, 5.7, function()
    if campListening then scanSkills() campChanged() end
end)

events:SetScript("OnEvent", function(_, event, ...)
    if event == "CHAT_MSG_ADDON" or event == "CHAT_MSG_ADDON_LOGGED" then
        if FDJ.Quiet() then return end
        local prefix, msg, channel, sender = ...
        if FDJ.Secret(prefix) then return end
        if prefix == XP_PREFIX then
            receiveXP(msg, channel, sender)
        elseif prefix == CAMP_PREFIX then
            receiveCamp(msg, channel, sender)
        end
    elseif event == "GROUP_ROSTER_UPDATE" then
        FDJ.Debounce("lev-group", 0.5, onGroupChange)
    elseif event == "UNIT_CONNECTION" then
        FDJ.Debounce("lev-conn", 0.5, connChanged)
    elseif event == "PLAYER_XP_UPDATE" then
        trackXP()
        FDJ.Calm("lev-xp-send", 0.5, xpChanged)
    elseif event == "PLAYER_LEVEL_UP" then
        C_Timer.After(1, function()
            if capped() then Lev.Apply() return end
            sendXP(true)
            Lev.Refresh()
        end)
    elseif event == "GUILD_ROSTER_UPDATE" then
        if (...) == true then xp.askRoster = true end
        FDJ.Debounce("lev-guild", win().levOpen.guild ~= false and 5 or 20, function()
            if xp.askRoster and not InCombatLockdown() and not IsInInstance() and GetTime() - (xp.askedRoster or -60) >= 30 then
                xp.askRoster, xp.askedRoster = nil, GetTime()
                if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
            end
            xp.dirty, xp.snapGuild = true, true
            -- the roster rescan waits out combat; Refresh slows itself down while fighting
            if showing("XP") and not InCombatLockdown() then Lev.Refresh() end
        end)
    elseif event == "UNIT_AURA" then
        -- auras change constantly in a fight; the check after combat ends catches the campfire buff
        if InCombatLockdown() then return end
        FDJ.Debounce("lev-camp-buff", 1, buffChanged)
    elseif event == "BAG_UPDATE_DELAYED" then
        bagsChanged()
    elseif event == "SKILL_LINES_CHANGED" then
        skillsChanged()
    elseif event == "PLAYER_REGEN_ENABLED" then
        FDJ.Debounce("lev-camp-resume", 6.6, buffChanged)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if InCombatLockdown() then return end
        local unit, _, spell = ...
        if unit ~= "player" or not readable(spell) then return end
        if not next(camp.useSpells) and GetTime() - (camp.learnedAt or -60) > 10 then
            camp.learnedAt = GetTime()
            learnSpells()
        end
        if not camp.useSpells[spell] then return end
        local d = myCamp()
        if not d then return end
        d.expires = GetServerTime() + CAMP_CD
        if FDJ.char then FDJ.char.campCD = d.expires end
        if inGroup() then sendCamp(true) end
        Lev.Refresh()
    elseif event == "PLAYER_ENTERING_WORLD" then
        trackXP()
        local grouped = inGroup() and true or false
        if grouped and not wasGrouped then onGroupChange() else campGroupEvents(grouped) end
        wasGrouped = grouped
        -- every loading screen brings it back if it should be up, even after closing it by hand
        if not Lev.IsOpen() and Lev.AutoWanted() then Lev.Open(true) end
        if not Lev.asked and not FDJ.Quiet() then
            Lev.asked = true
            C_Timer.After(2 + math.random() * 3, function()
                if capped() then return end
                local group = FDJ.GroupChannel()
                if group then
                    transmit(XP_PREFIX, "Q1", group)
                    sendXP(true, group)
                end
                xp.lastSentAt.GUILD = GetTime() - math.random() * gap("GUILD")
                xp.askedAt = GetTime()
                -- let the guild see you once after logging in, spread out so logins don't arrive together
                if IsInGuild() and not opt("levPartyOnly") then
                    C_Timer.After(10 + math.random() * 80, function()
                        if not capped() then sendXP(true, "GUILD") end
                    end)
                end
                C_Timer.After(NO_ADDON_AFTER + 0.5, Lev.Refresh)
            end)
        end
    end
end)

local function migrate()
    if FDJ.off or not FDJ.opt then return end
    if not opt("panels1") then
        if opt("campWhen") == nil then FDJ:SetOption("campWhen", "level") end
        FDJ:SetOption("panels1", true)
    end
    if not opt("panels2") then
        if opt("campWhen") == "always" then FDJ:SetOption("campWhen", "level") end
        FDJ:SetOption("panels2", true)
    end
end
-- should the window open by itself now
function Lev.AutoWanted()
    if off() or raidHidden() then return false end
    local mode = Lev.ShowMode()
    if mode == "manual" then return false end
    return mode == "always" or inGroup() or soloOpen()
end

local wanted = {}
function Lev.Apply()
    migrate()
    -- a panel that has just been turned on opens the window, as it would open by itself
    local now = { xp = xpWant(), camp = campWant(), gold = goldOn() }
    local newly = (now.xp and not wanted.xp) or (now.camp and not wanted.camp) or (now.gold and not wanted.gold)
    local first = not Lev.applied
    wanted = now
    Lev.applied = true
    events:UnregisterAllEvents()
    campListening, guildListening = nil, nil
    xp.dirty = true
    local x, cf = not capped(), not campOff()
    if off() then
        Lev.Hide()
        if ticker then ticker:Cancel() ticker = nil end
        return
    end
    if newly and not first and not Lev.IsOpen() and Lev.AutoWanted() then Lev.Open(true) end
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        if x then C_ChatInfo.RegisterAddonMessagePrefix(XP_PREFIX) end
        if cf then C_ChatInfo.RegisterAddonMessagePrefix(CAMP_PREFIX) end
    end
    events:RegisterEvent("CHAT_MSG_ADDON")
    pcall(events.RegisterEvent, events, "CHAT_MSG_ADDON_LOGGED")
    events:RegisterEvent("GROUP_ROSTER_UPDATE")
    events:RegisterEvent("UNIT_CONNECTION")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_LEVEL_UP")
    if x then
        events:RegisterEvent("PLAYER_XP_UPDATE")
    end
    if cf then
        events:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
        campGroupEvents(inGroup() and true or false)
        for _, id in ipairs(CAMPFIRES) do C_Item.RequestLoadItemDataByID(id) end
        for _, item in ipairs(ITEMS) do C_Item.RequestLoadItemDataByID(item[1]) end
    end
    Lev.Refresh()
    if Lev.IsOpen() then Lev.Paint() end
end

function Lev.On(k) return opt(k) and true or false end

function Lev.Set(k, v)
    FDJ:SetOption(k, v and true or false)
    Lev.Apply()
end

local SHOW_MODES = { always = true, group = true, manual = true }
function Lev.ShowMode() return SHOW_MODES[opt("levShow")] and opt("levShow") or "group" end
function Lev.RaidOn() return opt("levRaid") and true or false end
function Lev.SetRaid(on)
    FDJ:SetOption("levRaid", on and true or false)
    if IsInRaid() then
        if on and Lev.ShowMode() ~= "manual" then Lev.Open(true) elseif not on then Lev.Hide() end
    end
    Lev.raidHid = raidHidden()
end
function Lev.SetShowMode(mode)
    FDJ:SetOption("levShow", SHOW_MODES[mode] and mode or "group")
    mode = Lev.ShowMode()
    if Lev.AutoWanted() then Lev.Open(true) else Lev.Hide() end
end

function Lev.Open(auto) Lev.Show("XP", auto) end
-- opens the window with GPH showing (used by /fdj gold)
function Lev.ShowGold()
    win().levFold.Gph = nil
    win().levMin.Gph = nil
    Lev.Show("XP")
    Lev.Paint()
end
-- gold per hour's row in the window: is it showing, and show or hide it now
-- gold per hour alone fills the window: then showing it is showing the window
local function goldAlone() return goldOn() and not xpWant() and not campWant() end
function Lev.GoldShown() return Lev.IsOpen() and (goldAlone() or not win().levFold.Gph) end
function Lev.ToggleGold()
    if goldAlone() then
        if Lev.IsOpen() then Lev.Hide() else Lev.ShowGold() end
        return
    end
    if Lev.GoldShown() then
        win().levFold.Gph = true
        Lev.Paint()
    else
        Lev.ShowGold()
    end
end
function Lev.CampOutOn() return not win().levFold.Camp end
function Lev.SetCampOut(on)
    win().levFold.Camp = (not on) or nil
    Lev.Paint()
end
-- the panels, each on its own
function Lev.CampWhen() return campWhen() end
function Lev.SetCampWhen(m)
    FDJ:SetOption("campWhen", CAMP_WHEN[m] and m or "level")
    Lev.Apply()
    if campWant() and not Lev.IsOpen() and Lev.AutoWanted() then Lev.Open(true) end
end
function Lev.XPShow() return opt("xpShow") ~= false end
function Lev.SetXPShow(on)
    FDJ:SetOption("xpShow", on and true or false)
    Lev.Apply()
end
function Lev.XPRateOn() return opt("xpRate") ~= false end
function Lev.SetXPRate(on)
    FDJ:SetOption("xpRate", on and true or false)
    Lev.Paint()
end
-- gold per hour on or off from a toggle: off is Never, on goes back to what it was
function Lev.SetGoldShown(on)
    local G = FDJ.GoldRate
    if not (G and G.SetMode) then return end
    if on then
        win().levFold.Gph = nil
        local back = opt("goldWhenBack")
        if back ~= "cap" and back ~= "always" then back = "cap" end
        if back == "cap" and not capped() then back = "always" end
        G.SetMode(back)
    else
        local m = G.Mode()
        if m ~= "never" then FDJ:SetOption("goldWhenBack", m) end
        G.SetMode("never")
    end
end
-- the icon each panel has in the window, for the settings page
function Lev.PanelIcon(tex, key)
    if key == "Gph" then tex:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon") return end
    Kit.Crisp(tex, key == "XP" and "crisp-xp" or "crisp-flame", 16)
end
function Lev.PanelOn(key)
    if key == "XP" then return xpWant() elseif key == "Camp" then return campWant() end
    return goldOn()
end
-- old setups: "Keep Campfires at max level" off becomes Campfires while levelling
function Lev.CampCapOn() return campWhen() == "always" end
function Lev.SetCampCap(on) Lev.SetCampWhen(on and "always" or "level") end
if Addon.Keybinds then
    Addon.Keybinds.Register({ id = "groupxp", label = "Group XP window", group = "Tools", groupOrder = 2, order = 20,
        run = function() Lev.Toggle("XP") end })
end

FDJ:On("PLAYER_LOGIN", function() Lev.Apply() end)

do
    local panel, current, pulse, create
    local function hide()
        current = nil
        if panel then panel:Hide() end
        if FDJ.Lockouts then FDJ.Lockouts.PanelHidden() end
    end
    Lev.HideLockouts = hide

    local function details(f)
        if not current then return end
        GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
        GameTooltip:SetText(Addon.Tr("Dungeon lockouts"))
        GameTooltip:AddDoubleLine(Addon.Tr("Entered"), Addon.Tr("Free again (est.)"), 1, 1, 1, 1, 1, 1)
        for _, t in ipairs(current.times) do
            GameTooltip:AddDoubleLine(date("%H:%M:%S", t), date("%H:%M:%S", t + FDJ.Lockouts.window),
                C.muted[1], C.muted[2], C.muted[3], C.text[1], C.text[2], C.text[3])
        end
        GameTooltip:Show()
    end
    local function clearTip(f)
        if GameTooltip:IsOwned(f) then GameTooltip:Hide() end
    end
    local function countdown(left)
        return ("%02d:%02d"):format(math.floor(left / 60), left % 60)
    end
    local function refresh()
        local v = FDJ.Lockouts.Current()
        local last = v and v.times[v.used]
        local skip = FDJ.char.lockoutDismissed
        if not v or (type(skip) == "table" and skip.t == last and skip.name == v.name) then hide() return end
        current = v
        if not panel then create() end
        local f = panel
        f.title:SetText(v.name)
        local full = v.used >= FDJ.Lockouts.limit
        f.count:SetText(v.used .. " / " .. FDJ.Lockouts.limit)
        local tone = full and C.amber or C.accent
        f.count:SetTone(full and C.amber or C.white)
        f.clock:SetTone(full and C.amber or C.white)
        f.clock:SetText(countdown(math.max(0, v.nextAt - time())))
        local w = math.max(WIDTH, math.ceil(f.title:GetStringWidth()) + 66,
            math.ceil(f.used:GetStringWidth() + f.next:GetStringWidth()) + 136)
        f:SetWidth(w)
        local step = (w - 18) / #f.bars
        for i, bar in ipairs(f.bars) do
            bar:SetPoint("BOTTOMLEFT", 10 + (i - 1) * step, 7)
            bar:SetWidth(step - 2)
            Kit.Paint(bar, i <= v.used and tone or C.border)
        end
        f:Show()
        if GameTooltip:IsOwned(f) then details(f) end
    end
    local function tick()
        if FDJ.off or IsInRaid() or not current then hide() return end
        local left = current.nextAt - time()
        if left <= 0 then refresh() else panel.clock:SetText(countdown(left)) end
    end
    local function save(f)
        f:StopMovingOrSizing()
        f:SetUserPlaced(false)
        local l, t = f:GetLeft(), f:GetTop()
        if l and t then FDJ.db.window.lockouts = { l, t } end
    end
    create = function()
        FDJ.SyncTheme()
        local f = CreateFrame("Frame", "FojjiCoreDungeonLockouts", UIParent)
        panel = f
        f:Hide()
        f:SetSize(WIDTH, 64)
        f:SetFrameStrata("MEDIUM")
        Addon.FreeWindow(f)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) self:StartMoving() end)
        f:SetScript("OnDragStop", save)
        local pos = FDJ.db.window.lockouts
        if pos then f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", pos[1], pos[2])
        else f:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -182) end
        Kit.Fill(f, C.frame, 0.95)
        Kit.Edge(f, C.border)
        local head = CreateFrame("Frame", nil, f)
        head:SetPoint("TOPLEFT", 1, -1)
        head:SetPoint("TOPRIGHT", -1, -1)
        head:SetHeight(26)
        Kit.Fill(head, C.header)
        Kit.Gradient(head, "VERTICAL", C.accent, 0, 0.09, "BACKGROUND", 1):SetAllPoints()
        Kit.Line(head, "TOP", C.accent, 0.8)
        Kit.Line(head, "BOTTOM", C.borderDim, 0.6)
        local icon = Kit.Glyph(head, "fc:icon-reset", 16, C.accent)
        icon:SetPoint("LEFT", 8, 0)
        Kit.OnRepaint(function() icon:SetVertexColor(RGB(C.accent)) end)
        f.title = Kit.Text(head, "normal", C.white)
        f.title:SetPoint("LEFT", icon, "RIGHT", 7, 0)
        f.close = Kit.IconButton(head, "ui-close", 20, CLOSE or "Close", function()
            if current then FDJ.char.lockoutDismissed = { name = current.name, t = current.times[current.used] } end
            hide()
        end)
        f.close:SetPoint("RIGHT", -2, 0)
        f.used = Kit.Text(f, "small", C.muted)
        f.used:SetPoint("LEFT", 10, -8)
        f.used:SetText("Entries")
        f.count = Kit.Text(f, "normal", C.white)
        f.count:SetPoint("LEFT", f.used, "RIGHT", 6, 0)
        f.clock = Kit.Text(f, "normal", C.white, "RIGHT")
        f.clock:SetPoint("RIGHT", -10, -8)
        f.clock:SetText("88:88")
        f.clock:SetWidth(math.ceil(f.clock:GetStringWidth()) + 1)
        f.next = Kit.Text(f, "small", C.muted, "RIGHT")
        f.next:SetPoint("RIGHT", f.clock, "LEFT", -6, 0)
        f.next:SetText("Next slot")
        f.bars = {}
        for i = 1, FDJ.Lockouts.limit do
            local bar = f:CreateTexture(nil, "ARTWORK")
            bar:SetHeight(3)
            f.bars[i] = bar
        end
        f:SetScript("OnEnter", details)
        f:SetScript("OnLeave", clearTip)
        f:SetScript("OnShow", function()
            if not pulse then pulse = C_Timer.NewTicker(1, tick) end
        end)
        f:SetScript("OnHide", function(self)
            if pulse then pulse:Cancel() pulse = nil end
            clearTip(self)
        end)
    end
    FDJ:On("FDJ_LOCKOUTS", refresh)
    FDJ:On("FDJ_OPTION", function(key, on)
        if key ~= "dungeonLockouts" then return end
        if on then FDJ.char.lockoutDismissed = nil end
        FDJ.Lockouts.Apply()
    end)
end

-- test hooks
Lev._entries = function(section) return sectionEntries(section) end
Lev._xp = function() return xp end
Lev._roster = function() refreshRoster() end
Lev._self = function() return selfKey() end
Lev._guildMenu = function(a) guildMenu(a) end
