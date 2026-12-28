local Addon = FojjiCoreNS
if not (Addon and (Addon.IsForever or WOW_PROJECT_ID == WOW_PROJECT_MAINLINE)) then return end

local RN = {}
Addon.RaidNote = RN
if FojjiCore then FojjiCore.RaidNote = RN end

local find, sub, match, gsub, byte, format, lower = string.find, string.sub, string.match, string.gsub, string.byte, string.format, string.lower
local floor, concat = math.floor, table.concat

RN.MAX_SEND, RN.WARN_SEND, RN.MAX_READ = 8000, 4000, 16000

local COLOR = { rest = "ffed88", hot = "00ff00", mine = "ff0000", up = "555555", dim = "7c8089" }
RN.COLOR = COLOR
local HIDE, SHOW, DIM = 0, 1, 2
local REST, RUN, HOT, UP, OVER = 0, 1, 2, 3, 4
RN.STATE = { REST = REST, RUN = RUN, HOT = HOT, UP = UP, OVER = OVER }

local HIGH = {}
for i = 128, 158 do if i ~= 151 then HIGH["\195" .. string.char(i)] = "\195" .. string.char(i + 32) end end
for i = 144, 159 do HIGH["\208" .. string.char(i)] = "\208" .. string.char(i + 32) end
for i = 160, 175 do HIGH["\208" .. string.char(i)] = "\209" .. string.char(i - 32) end
for i = 128, 143 do HIGH["\208" .. string.char(i)] = "\209" .. string.char(i + 16) end

local function fold(s)
    s = lower(s)
    if find(s, "[\195\208]") then s = gsub(s, "[\195\208][\128-\191]", HIGH) end
    return s
end
RN.Fold = fold

local function trim(s) return (gsub(gsub(s, "^%s+", ""), "%s+$", "")) end
RN.Trim = trim

local function nameKey(name)
    if type(name) ~= "string" then return nil end
    name = gsub(fold(gsub(name, "%-.*$", "")), "%s", "")
    return name ~= "" and name or nil
end
RN.NameKey = nameKey

function RN.Clean(text, limit)
    if type(text) ~= "string" then return "" end
    text = gsub(gsub(gsub(text, "\r\n?", "\n"), "\t", " "), "[%z\1-\9\11-\31\127]", "")
    if limit and #text > limit then
        text = sub(text, 1, limit)
        text = gsub(text, "[\192-\255][\128-\191]*$", "")
    end
    if not find(text, "%S") then return "" end
    return text
end

function RN.Cut(s, chars)
    local at, count = 1, 0
    while at <= #s do
        count = count + 1
        if count > chars then return sub(s, 1, at - 1), true end
        local b = byte(s, at)
        at = at + (b >= 240 and 4 or b >= 224 and 3 or b >= 192 and 2 or 1)
    end
    return s, false
end

function RN.Checksum(text)
    if type(text) ~= "string" or text == "" then return "0" end
    local h = 5381
    for i = 1, #text do h = (h * 33 + byte(text, i)) % 4294967296 end
    return format("%x%04x", floor(h / 65536), h % 65536)
end

local MARK_WORDS = {
    { "star", "stern", "\195\169toile", "stella", "\208\183\208\178\208\181\208\183\208\180\208\176", "dorado", "dourado" },
    { "circle", "kreis", "cercle", "cerchio", "\208\186\209\128\209\131\208\179", "naranja", "laranja" },
    { "diamond", "diamant", "losange", "rombo", "\209\128\208\190\208\188\208\177", "morado", "roxo" },
    { "triangle", "dreieck", "triangolo", "\209\130\209\128\208\181\209\131\208\179\208\190\208\187\209\140\208\189\208\184\208\186", "verde" },
    { "moon", "mond", "lune", "luna", "\208\191\208\190\208\187\209\131\208\188\208\181\209\129\209\143\209\134", "plateado", "prateado" },
    { "square", "quadrat", "carr\195\169", "quadrato", "\208\186\208\178\208\176\208\180\209\128\208\176\209\130", "azul" },
    { "cross", "kreuz", "croix", "croce", "\208\186\209\128\208\181\209\129\209\130", "rojo", "vermelho" },
    { "skull", "totensch\195\164del", "cr\195\162ne", "teschio", "\209\135\208\181\209\128\208\181\208\191", "blanco", "branco" },
}
RN.MARKS = {}
local marks = {}
for i, words in ipairs(MARK_WORDS) do
    RN.MARKS[i] = words[1]
    for _, w in ipairs(words) do marks[w] = i end
    marks["rt" .. i] = i
    local own = _G["RAID_TARGET_" .. i]
    if type(own) == "string" and own ~= "" and not marks[fold(own)] then marks[fold(own)] = i end
end

local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
RN.CLASSES = CLASSES
local CLASS_WORDS = {
    warrior = "WARRIOR", war = "WARRIOR", ["1"] = "WARRIOR", paladin = "PALADIN", pal = "PALADIN", ["2"] = "PALADIN",
    hunter = "HUNTER", hun = "HUNTER", ["3"] = "HUNTER", rogue = "ROGUE", rog = "ROGUE", ["4"] = "ROGUE",
    priest = "PRIEST", pri = "PRIEST", ["5"] = "PRIEST", deathknight = "DEATHKNIGHT", dk = "DEATHKNIGHT", ["6"] = "DEATHKNIGHT",
    shaman = "SHAMAN", sham = "SHAMAN", ["7"] = "SHAMAN", mage = "MAGE", ["8"] = "MAGE", warlock = "WARLOCK", lock = "WARLOCK", ["9"] = "WARLOCK",
    monk = "MONK", ["10"] = "MONK", druid = "DRUID", dru = "DRUID", ["11"] = "DRUID", demonhunter = "DEMONHUNTER", dh = "DEMONHUNTER", ["12"] = "DEMONHUNTER",
    evoker = "EVOKER", dragon = "EVOKER", ["13"] = "EVOKER",
}
local CLASS_ICON = {}
local classIcons = {}
for _, c in ipairs(CLASSES) do
    CLASS_ICON[c] = "Interface\\Icons\\ClassIcon_" .. sub(c, 1, 1) .. lower(sub(c, 2))
    classIcons[lower(c)] = c
end
RN.CLASS_ICON = CLASS_ICON
for _, names in ipairs({ LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {} }) do
    for class, name in pairs(names) do
        if type(name) == "string" and name ~= "" then
            local w = fold(name)
            if not CLASS_WORDS[w] then CLASS_WORDS[w] = class end
            if CLASS_ICON[class] and not classIcons[w] then classIcons[w] = class end
        end
    end
end
RN.CLASS_WORDS = CLASS_WORDS

local UI_TEX = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local WORD_ICONS = {
    tank = { UI_TEX .. "role-tank", 110, 168, 255 },
    healer = { UI_TEX .. "role-healer", 96, 226, 128 },
    dps = { UI_TEX .. "role-damage", 255, 112, 96 },
    alliance = { "Interface\\Icons\\INV_BannerPVP_02" },
    horde = { "Interface\\Icons\\INV_BannerPVP_01" },
}
RN.ROLE_ICON = { tank = WORD_ICONS.tank, healer = WORD_ICONS.healer, dps = WORD_ICONS.dps }

local CLOSERS = { ["/0"] = "0", ["/h"] = "h", ["/t"] = "t", ["/d"] = "d", ["/p"] = "p", ["/c"] = "c", ["/g"] = "g",
    ["/race"] = "race", ["/z"] = "z", ["/e"] = "e", ["/classunique"] = "u" }
RN.CLOSE_WORD = { ["0"] = "{/0}", h = "{/h}", t = "{/t}", d = "{/d}", p = "{/p}", c = "{/c}", g = "{/g}", race = "{/race}", z = "{/z}", e = "{/e}", u = "{/classunique}" }

local spellIcons = {}
local function spellIcon(id)
    local icon = spellIcons[id]
    if icon then return icon end
    if C_Spell and C_Spell.GetSpellTexture then icon = C_Spell.GetSpellTexture(id)
    elseif GetSpellTexture then icon = GetSpellTexture(id) end
    if icon then spellIcons[id] = icon end
    return icon or 134400
end
RN.SpellIcon = spellIcon

local function texture(tex, size, r, g, b)
    if r then return format("|T%s:%d:%d:0:0:64:64:0:64:0:64:%d:%d:%d|t", tex, size, size, r, g, b) end
    return size > 0 and format("|T%s:%d:%d|t", tex, size, size) or format("|T%s:0|t", tex)
end
RN.Texture = texture

local function iconToken(tex, size, r, g, b)
    return { k = "icon", s = texture(tex, size, r, g, b),
        dim = texture(tex, size, floor((r or 255) * 0.42), floor((g or 255) * 0.42), floor((b or 255) * 0.42)), size = size }
end

local function list(text)
    local out = {}
    for item in string.gmatch(text .. ",", "([^,]*),") do
        local t = trim(item)
        if t ~= "" then out[#out + 1] = t end
        if t ~= item then out.spaced = true end
    end
    return out
end

local EVENTS = { scc = true, scs = true, saa = true, sar = true }
RN.EVENTS = EVENTS

local function timerToken(body)
    local parts = {}
    for item in string.gmatch(body .. ",", "([^,]*),") do parts[#parts + 1] = item end
    local a, b = match(parts[1], "^%s*(%d+%.?%d*)%s*:?%s*(%d*%.?%d*)")
    local first, second = tonumber(a), tonumber(b)
    if not first then return nil end
    local t = { k = "timer", total = math.min(second and first * 60 + second or first, 35999) }
    local i = 2
    while i <= #parts do
        local raw = parts[i]
        local word = trim(raw)
        local w = lower(word)
        local start, known = nil, true
        if w == "" then known = word ~= raw or nil
        elseif w == "e" then
            i = i + 1
            start = { kind = "e", key = fold(trim(parts[i] or "")) }
        elseif match(w, "^pg%d+$") then start = { kind = "pg", key = tonumber(sub(w, 3)) }
        elseif match(w, "^p:?.") then start = { kind = "p", key = fold(trim(match(w, "^p:?(.*)$"))) }
        elseif EVENTS[match(w, "^(%a+):") or ""] then start = { kind = "log" }
        elseif w == "glow" then t.glow = true
        elseif w == "glowall" then t.glowall, t.all = true, true
        elseif w == "all" then t.all = true
        elseif match(w, "^wa:.") then
            t.wa = t.wa or {}
            if #t.wa < 8 then t.wa[#t.wa + 1] = match(word, "^..:(.+)$") end
        elseif w == "off" or match(w, "^diff:") or match(w, "^difflen:") then known = true
        else known = false end
        if start then
            if t.start then t.twice = true else t.start = start end
        end
        if not known then t.unknown = t.unknown or word end
        if word ~= raw then t.spaced = true end
        if word ~= w and not (w:find("^wa:") or start and (start.kind == "e" or start.kind == "log")) then
            local exact = start and start.kind == "p" and sub(word, 1, 1) == "p"
            if not exact then t.caps = t.caps or word end
        end
        i = i + 1
    end
    return t
end

local function playerList(text)
    return list((gsub(gsub(text, "|?|c%x%x%x%x%x%x%x%x", ""), "|?|r", "")))
end

local function classify(inner)
    if inner == "0" then return { k = "open", kind = "0", close = "0" } end
    if inner == "self" then return { k = "self" } end
    if inner == "everyone" then return { k = "all" } end
    local word = fold(inner)
    local closer = CLOSERS[word]
    if closer then return { k = "close", close = closer } end
    local mark = marks[word]
    if mark then
        local t = iconToken("Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. mark, 0)
        t.mark, t.loose, t.pword = mark, word ~= inner or nil, sub(word, 1, 1) == "p" or nil
        return t
    end
    local w = WORD_ICONS[word]
    if w then
        local t = iconToken(w[1], 16, w[2], w[3], w[4])
        t.loose = word ~= inner or nil
        return t
    end
    local class = classIcons[word]
    if class then
        local t = iconToken(CLASS_ICON[class], 16)
        t.class, t.pword = class, sub(word, 1, 1) == "p" or nil
        return t
    end
    local path = match(inner, "^icon:([%w%s\\/_%-%.]+)$")
    if path and #path <= 160 then return iconToken(path, 16) end
    local id, size = match(inner, "^spell:(%d+):(%d+)$")
    id = id or match(inner, "^spell:(%d+)$")
    if id then
        id = tonumber(id)
        if id > 0 and id < 100000000 then
            local t = iconToken(spellIcon(id), math.min(40, tonumber(size) or 16))
            t.spell = id
            return t
        end
    end
    local body = match(inner, "^time:(%d.*)$")
    if body then
        local t = timerToken(body)
        if t then return t end
    end
    if word == "h" or word == "t" or word == "d" then return { k = "open", kind = word, close = word } end
    local neg, rest = match(word, "^(!?)(.*)$")
    neg = neg == "!"
    local rawRest = neg and sub(inner, 2) or inner
    local arg = match(rest, "^p:(.*)$")
    if arg then return { k = "open", kind = "p", close = "p", neg = neg, list = playerList(sub(rawRest, 3)) } end
    arg = match(rest, "^c:(.*)$")
    if arg then return { k = "open", kind = "c", close = "c", neg = neg, list = list(arg) } end
    arg = match(rest, "^race:(.*)$")
    if arg then return { k = "open", kind = "race", close = "race", neg = neg, list = list(arg) } end
    arg = match(rest, "^g(%d+)$")
    if arg then return { k = "open", kind = "g", close = "g", neg = neg, digits = arg } end
    if not neg then
        arg = match(rest, "^classunique:(.*)$")
        if arg then return { k = "open", kind = "u", close = "u", list = list(arg) } end
        arg = match(rest, "^z:(.*)$")
        if arg then return { k = "open", kind = "z", close = "z", list = list(arg) } end
        arg = match(rest, "^e:(.*)$")
        if arg then return { k = "open", kind = "e", close = "e", list = list(arg) } end
    end
    if match(rest, "^p,") then return { k = "open", kind = "log", close = "p", neg = neg } end
    arg = match(rawRest, "^[pP]g(%d+)$")
    if arg then return { k = "open", kind = "pg", close = "p", neg = neg, stage = tonumber(arg) } end
    arg = match(rest, "^p(.+)$")
    if arg and #arg <= 24 and not find(arg, "|", 1, true) then return { k = "open", kind = "phase", close = "p", neg = neg, phase = trim(arg) } end
    return { k = "gone", unknown = true }
end

local CODES = { T = "^|T[^\n]-|t", A = "^|A[^\n]-|a", K = "^|K[^\n]-|k", H = "^|H[^\n]-|h" }

local function scan(text)
    local raw, n, pos, line, size = {}, 0, 1, 1, #text
    local function push(t, tag)
        n = n + 1
        t.line, t.tag = line, tag
        raw[n] = t
    end
    local function plain(s)
        local last = raw[n]
        if last and last.k == "text" and last.line == line then last.s = last.s .. s else push({ k = "text", s = s }) end
    end
    while pos <= size do
        local at = find(text, "[{|\n]", pos)
        if not at then plain(sub(text, pos)) break end
        if at > pos then plain(sub(text, pos, at - 1)) end
        local c = byte(text, at)
        if c == 10 then
            push({ k = "nl" })
            line = line + 1
            pos = at + 1
        elseif c == 124 then
            local hex = match(text, "^||c%x%x(%x%x%x%x%x%x)", at)
            if hex then
                push({ k = "col", hex = lower(hex) })
                pos = at + 11
            elseif match(text, "^||r", at) then
                push({ k = "end" })
                pos = at + 3
            elseif match(text, "^||", at) then
                plain("||")
                pos = at + 2
            else
                hex = match(text, "^|c%x%x(%x%x%x%x%x%x)", at)
                if hex then
                    push({ k = "col", hex = lower(hex) })
                    pos = at + 10
                elseif match(text, "^|r", at) then
                    push({ k = "end" })
                    pos = at + 2
                else
                    local code = CODES[sub(text, at + 1, at + 1)]
                    local _, stop = find(text, code or "^|[%a]", at)
                    if not stop then _, stop = find(text, "^|[%a]?", at) end
                    push({ k = "gone" })
                    pos = stop + 1
                end
            end
        else
            local inner = match(text, "^{([^{}\n]*)}", at)
            if inner then
                push(classify(inner), inner)
                pos = at + #inner + 2
            else
                local whole = match(text, "^%b{}", at)
                if whole and not find(whole, "\n", 1, true) then
                    push({ k = "gone", unknown = true }, sub(whole, 2, -2))
                    pos = at + #whole
                else
                    plain("{")
                    pos = at + 1
                end
            end
        end
    end
    local open = {}
    for i = 1, n do
        local t = raw[i]
        if t.k == "open" then open[#open + 1] = t
        elseif t.k == "close" then
            for j = #open, 1, -1 do
                if open[j].close == t.close then
                    open[j].closed, t.opener = true, open[j]
                    table.remove(open, j)
                    break
                end
            end
        end
    end
    return raw, line
end
RN.Scan = scan

local NONE = {}
local function without(cond, block)
    local out = {}
    for i = 1, #cond do if cond[i] ~= block then out[#out + 1] = cond[i] end end
    return #out > 0 and out or NONE
end
local function with(cond, block)
    local out = {}
    for i = 1, #cond do out[i] = cond[i] end
    out[#out + 1] = block
    return out
end

local DEEPEST = 10
function RN.Parse(text, personal, noBelow)
    local doc = { tokens = {}, clocks = 0 }
    local out = doc.tokens
    local function emit(source, cond, inner)
        for _, t in ipairs(scan(source)) do
            local k = t.k
            if k == "open" then
                if t.closed and #cond < DEEPEST then
                    cond = with(cond, t)
                    if t.kind == "phase" or t.kind == "pg" then doc.phases = true
                    elseif t.kind == "log" then doc.log = true
                    elseif t.kind == "e" then doc.fights = true
                    elseif t.kind == "z" then doc.zones = true end
                end
                out[#out + 1] = { k = "gone", cond = cond }
            elseif k == "close" then
                if t.opener then cond = without(cond, t.opener) end
                out[#out + 1] = { k = "gone", cond = cond }
            elseif k == "self" then
                out[#out + 1] = { k = "gone", cond = cond }
                if not inner and not doc.self then
                    doc.self = true
                    if personal and personal ~= "" then emit(personal, cond, true) end
                end
            else
                t.cond = cond
                if k == "timer" then
                    doc.clocks = doc.clocks + 1
                    local kind = t.start and t.start.kind
                    if kind == "p" or kind == "pg" then doc.phases = true end
                end
                out[#out + 1] = t
            end
        end
    end
    emit(text or "", NONE)
    if personal and personal ~= "" and not doc.self and not noBelow then
        if text and text ~= "" then out[#out + 1] = { k = "nl", cond = NONE } end
        emit(personal, NONE, true)
    end
    return doc
end

function RN.IsMe(ctx, name)
    local me = ctx.me
    local key = nameKey(name)
    if not (me and me.key and key) then return false end
    if key == me.key then return true, "whole" end
    if not find(trim(name), "%s") and key == me.first and ctx.firsts[key] == 1 then return true, "first" end
    return false
end

local function anyClass(b, class)
    for _, w in ipairs(b.list) do if class and CLASS_WORDS[w] == class then return true end end
    return false
end

local function anyRace(b, ctx)
    for _, w in ipairs(b.list) do
        w = gsub(w, "%s", "")
        if w == "undead" then w = "scourge" end
        if w == ctx.race or w == ctx.raceName then return true end
    end
    return false
end

local function phaseMatch(b, fight)
    if b.kind == "pg" then return fight.stage == b.stage end
    return fight.phase == b.phase
end

local function weigh(b, ctx)
    local kind = b.kind
    if kind == "0" then return HIDE end
    if kind == "h" or kind == "t" or kind == "d" then
        if not ctx.roles then return SHOW end
        return ctx.roles[kind] and SHOW or HIDE, ctx.roles[kind]
    end
    if b.list and #b.list == 0 then return SHOW end
    if kind == "p" then
        local hit = false
        for _, name in ipairs(b.list) do if RN.IsMe(ctx, name) then hit = true break end end
        return hit ~= b.neg and SHOW or HIDE, hit
    elseif kind == "c" then
        local hit = anyClass(b, ctx.me and ctx.me.class)
        return hit ~= b.neg and SHOW or HIDE, hit
    elseif kind == "u" then
        for _, w in ipairs(b.list) do
            local class = CLASS_WORDS[w]
            if class and ctx.classes[class] then
                local hit = ctx.me ~= nil and ctx.me.class == class
                return hit and SHOW or HIDE, hit
            end
        end
        return HIDE
    elseif kind == "g" then
        local hit = find(b.digits, tostring(ctx.me and ctx.me.group or 1), 1, true) ~= nil
        return hit ~= b.neg and SHOW or HIDE, hit and not ctx.alone
    elseif kind == "race" then
        return anyRace(b, ctx) ~= b.neg and SHOW or HIDE
    elseif kind == "z" then
        for _, w in ipairs(b.list) do if w == ctx.zone or w == ctx.zoneID then return SHOW end end
        return HIDE
    end
    local fight = ctx.fight
    if kind == "e" then
        if fight then for _, w in ipairs(b.list) do if w == fight.id or w == fight.name then return SHOW end end end
        return ctx.preview and DIM or HIDE
    elseif not fight then
        return SHOW
    elseif kind == "log" then
        return b.neg and SHOW or HIDE
    end
    if phaseMatch(b, fight) ~= b.neg then return SHOW end
    return fight.known and HIDE or DIM
end

local epoch = 0
local function look(cond, ctx)
    local state = SHOW
    for i = 1, #cond do
        local b = cond[i]
        if b.epoch ~= epoch then
            b.state, b.forMe = weigh(b, ctx)
            b.epoch = epoch
        end
        if b.state == HIDE then return HIDE end
        if b.state == DIM then state = DIM end
    end
    return state
end

local WORD = "[%w\128-\255]+"
local function names(atoms, s, ctx, hex, dim)
    local index = ctx.names
    local low, pos, last = fold(s), 1, 1
    while true do
        local a, b = find(low, WORD, pos)
        if not a then break end
        local hit, stop
        for _, c in ipairs(index[sub(low, a, b)] or NONE) do
            stop = a + #c.text - 1
            if sub(low, a, stop) == c.text and not find(low, "^" .. WORD, stop + 1) then hit = c.member break end
        end
        if hit then
            if a > last then atoms[#atoms + 1] = { s = sub(s, last, a - 1), hex = hex, dim = dim } end
            atoms[#atoms + 1] = { s = sub(s, a, stop), hex = hex, dim = dim, who = hit }
            last, pos = stop + 1, stop + 1
        else
            pos = b + 1
        end
    end
    if last <= #s then atoms[#atoms + 1] = { s = sub(s, last), hex = hex, dim = dim } end
end

local buffer = {}
local function render(atoms, from, to, mode, me)
    local n, cur = 0, nil
    local function paint(hex)
        if hex == cur then return end
        if cur then n = n + 1 buffer[n] = "|r" end
        if hex then n = n + 1 buffer[n] = "|cff" .. hex end
        cur = hex
    end
    for i = from, to do
        local a = atoms[i]
        if a.icon then
            n = n + 1
            buffer[n] = a.dim and a.dimmed or a.icon
        elseif mode == HOT then
            if a.who and a.who == me then
                paint(COLOR.mine)
                n = n + 1
                buffer[n] = ">" .. a.s .. "<"
            else
                paint(COLOR.hot)
                n = n + 1
                buffer[n] = a.s
            end
        else
            local hex
            if mode == UP then hex = COLOR.up
            elseif a.dim then hex = COLOR.dim
            else hex = a.hex or (a.who and a.who.hex) end
            if hex or find(a.s, "%S") then paint(hex) end
            n = n + 1
            buffer[n] = a.s
        end
    end
    paint(nil)
    return concat(buffer, "", 1, n)
end

local function keepMine(atoms, from, me)
    local lead = atoms[from]
    if not (lead and lead.s and find(lead.s, "^%s*%d+:%d%d")) then return atoms end
    local cut, at
    for i = from, #atoms do
        local s = atoms[i].s
        if s then
            local p = 1
            while true do
                local a, b = find(s, "- ", p, true)
                if not a then break end
                cut, at, p = i, b, b + 1
            end
        end
    end
    if not cut then return atoms end
    local out, tail = {}, {}
    for i = 1, cut - 1 do out[i] = atoms[i] end
    local c = atoms[cut]
    out[cut] = { s = sub(c.s, 1, at), hex = c.hex, dim = c.dim }
    if at < #c.s then tail[1] = { s = sub(c.s, at + 1), hex = c.hex, dim = c.dim } end
    for i = cut + 1, #atoms do tail[#tail + 1] = atoms[i] end
    local found, keep, before = false, true, ""
    for _, a in ipairs(tail) do
        if a.who and sub(before, -1) ~= "@" then
            found = true
            keep = a.who == me
        end
        if keep then out[#out + 1] = a end
        if a.s and find(a.s, "%S") then before = a.s elseif a.icon then before = "" end
    end
    return found and out or atoms
end

local function finish(view, cur, ctx, opt)
    local atoms, timer = cur.atoms, cur.timer
    local shown = timer ~= nil
    if not shown then
        for i = 1, #atoms do
            local a = atoms[i]
            if a.icon or find(a.s, "%S") then shown = true break end
        end
    end
    if not shown and (cur.gone or cur.hidden) then return end
    local me = ctx.me
    local line = { size = cur.size }
    for i = 1, #atoms do if atoms[i].who and atoms[i].who == me then view.forMe = true break end end
    if timer then
        local from, everyone = cur.after, cur.everyone and cur.everyone >= cur.after
        for i = from, #atoms do if atoms[i].who and atoms[i].who == me then line.mine = true break end end
        line.timer = timer
        line.glow = timer.glowall or (line.mine and (timer.glow or opt.glowMine)) or false
        line.quiet = opt.onlyMine and not (line.mine or timer.all or everyone) or nil
        if opt.onlyMine and opt.onlyMyNames and not line.quiet then atoms = keepMine(atoms, from, me) end
        line.left = render(atoms, 1, from - 1)
        line.right = render(atoms, from, #atoms)
        local first = atoms[from]
        line.gap = first and not (first.s and find(first.s, "^%s")) and " " or ""
        line.hot = render(atoms, from, #atoms, HOT, me)
        line.up = render(atoms, from, #atoms, UP)
        if line.left == "" and line.gap == "" then line.up = gsub(line.up, "^(|cff%x%x%x%x%x%x)%s+", "%1") end
        view.timers = view.timers or {}
        view.timers[#view.timers + 1] = line
        if line.quiet then return end
    else
        line.text = render(atoms, 1, #atoms)
    end
    view.lines[#view.lines + 1] = line
end

function RN.Layout(doc, ctx, opt)
    epoch = epoch + 1
    opt = opt or NONE
    local view = { lines = {}, forMe = false }
    local colours = {}
    local cur = { atoms = {}, size = 0 }
    for _, t in ipairs(doc.tokens) do
        local state = look(t.cond, ctx)
        local k = t.k
        if state == HIDE then
            cur.hidden, cur.drop = true, true
        else
            local dim = state == DIM or nil
            if k == "nl" then
                finish(view, cur, ctx, opt)
                cur = { atoms = {}, size = 0 }
            elseif k == "gone" then
                cur.gone, cur.drop = true, true
            elseif k == "all" then
                cur.gone, cur.drop, cur.everyone = true, true, #cur.atoms + 1
            elseif k == "col" then colours[#colours + 1] = t.hex
            elseif k == "end" then colours[#colours] = nil
            elseif k == "icon" then
                cur.atoms[#cur.atoms + 1] = { icon = t.s, dimmed = t.dim, dim = dim }
                if t.size > cur.size then cur.size = t.size end
                cur.drop = nil
            elseif k == "timer" then
                cur.timer, cur.after, cur.drop = t, #cur.atoms + 1, nil
            elseif t.s ~= "" then
                local s = t.s
                if cur.drop then
                    local last = cur.atoms[#cur.atoms]
                    if (not last and not cur.timer) or (last and last.s and find(last.s, "%s$")) then s = gsub(s, "^ ", "") end
                    cur.drop = nil
                end
                if s ~= "" then names(cur.atoms, s, ctx, colours[#colours], dim) end
                for i = 1, #t.cond do
                    local b = t.cond[i]
                    if b.forMe and not b.neg then view.forMe = true end
                end
            end
        end
    end
    finish(view, cur, ctx, opt)
    while true do
        local last = view.lines[#view.lines]
        if not last or last.timer or find(last.text, "%S") then break end
        view.lines[#view.lines] = nil
    end
    return view
end

local function began(timer, fight)
    local s = timer.start
    if not s then return fight.start end
    if s.kind == "p" then
        local at = fight.phaseAt[s.key]
        if at and fight.phase ~= s.key then return nil, true end
        return at
    elseif s.kind == "pg" then
        local at = fight.stageAt[s.key]
        if at and fight.stage ~= s.key then return nil, true end
        return at
    elseif s.kind == "e" then
        return fight.named[s.key]
    end
end

function RN.TimerState(timer, fight, now)
    if not fight then return REST end
    local at, over = began(timer, fight)
    if not at then return over and OVER or REST end
    local left = timer.total - (now - at)
    if left < -0.0005 then return UP, nil, left end
    if left < 0 then left = 0 end
    return left <= 10.0005 and HOT or RUN, floor(left + 0.0005), left
end

local clockText = {}
local function clock(sec)
    sec = floor(sec)
    local s = clockText[sec]
    if not s then
        s = format("%d:%02d", floor(sec / 60), sec % 60)
        clockText[sec] = s
    end
    return s
end
RN.Clock = clock

local FORMAT = "%s|cff%s%s|r%s%s"
RN.FORMAT = FORMAT
function RN.LineParts(line, state, sec)
    if state == UP then return line.left, line.up end
    if state == HOT then return line.left, COLOR.hot, clock(sec), line.gap, line.hot end
    return line.left, COLOR.rest, clock(state == RUN and sec or line.timer.total), line.gap, line.right
end

function RN.LineText(line, state, sec)
    if not line.timer then return line.text end
    if state == UP then return line.left .. line.up end
    return format(FORMAT, RN.LineParts(line, state or REST, sec))
end
