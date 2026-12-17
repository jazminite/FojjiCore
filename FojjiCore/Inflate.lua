local _, Addon = ...

local floor, byte, char, concat = math.floor, string.byte, string.char, table.concat
local unpack = unpack or table.unpack

local LEN_BASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258 }
local LEN_EXTRA = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DIST_BASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 }
local DIST_EXTRA = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local CL_ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }
local POW = {}
for i = 0, 31 do POW[i] = 2 ^ i end

local function build(lengths, n)
    local counts, offs, symbols = {}, {}, {}
    for l = 0, 15 do counts[l] = 0 end
    for s = 0, n - 1 do local l = lengths[s] or 0 counts[l] = counts[l] + 1 end
    counts[0] = 0
    local left = 1
    for l = 1, 15 do
        left = left * 2 - counts[l]
        if left < 0 then return nil end
    end
    offs[1] = 0
    for l = 1, 14 do offs[l + 1] = offs[l] + counts[l] end
    for s = 0, n - 1 do
        local l = lengths[s] or 0
        if l ~= 0 then symbols[offs[l]] = s offs[l] = offs[l] + 1 end
    end
    return { counts = counts, symbols = symbols }
end

local FIXED_LIT, FIXED_DIST
do
    local l = {}
    for s = 0, 143 do l[s] = 8 end
    for s = 144, 255 do l[s] = 9 end
    for s = 256, 279 do l[s] = 7 end
    for s = 280, 287 do l[s] = 8 end
    FIXED_LIT = build(l, 288)
    local d = {}
    for s = 0, 29 do d[s] = 5 end
    FIXED_DIST = build(d, 30)
end

local MAX_BLOCKS = 4096
function Addon.Inflate(src, maxOut)
    if type(src) ~= "string" then return nil, "no data" end
    maxOut = maxOut or 1048576
    if #src > maxOut + 1024 then return nil, "input too big" end
    local blocks, tables = 0, 0
    local pos, bitbuf, bitcnt, size = 1, 0, 0, #src
    local out, n = {}, 0

    local function bits(need)
        while bitcnt < need do
            local b = byte(src, pos)
            if not b then error("short", 0) end
            pos = pos + 1
            bitbuf = bitbuf + b * POW[bitcnt]
            bitcnt = bitcnt + 8
        end
        local p = POW[need]
        local v = bitbuf % p
        bitbuf = floor(bitbuf / p)
        bitcnt = bitcnt - need
        return v
    end

    local function decode(h)
        local code, first, index = 0, 0, 0
        local counts, symbols = h.counts, h.symbols
        for len = 1, 15 do
            code = code + bits(1)
            local count = counts[len]
            if code - count < first then return symbols[index + (code - first)] end
            index = index + count
            first = (first + count) * 2
            code = code * 2
        end
        error("bad code", 0)
    end

    local function room(k)
        if n + k > maxOut then error("too big", 0) end
    end

    local function block(lit, dist)
        while true do
            local sym = decode(lit)
            if sym < 256 then
                room(1)
                n = n + 1
                out[n] = sym
            elseif sym == 256 then
                return
            else
                sym = sym - 257
                if sym >= 29 then error("bad length", 0) end
                local len = LEN_BASE[sym + 1] + bits(LEN_EXTRA[sym + 1])
                local ds = decode(dist)
                if ds >= 30 then error("bad distance", 0) end
                local d = DIST_BASE[ds + 1] + bits(DIST_EXTRA[ds + 1])
                if d > n then error("distance too far", 0) end
                room(len)
                for _ = 1, len do
                    n = n + 1
                    out[n] = out[n - d]
                end
            end
        end
    end

    local function stored()
        bitbuf, bitcnt = 0, 0
        if pos + 3 > size then error("short", 0) end
        local a, b, c, d = byte(src, pos, pos + 3)
        pos = pos + 4
        local len = a + b * 256
        if len ~= 65535 - (c + d * 256) then error("bad stored block", 0) end
        if pos + len - 1 > size then error("short", 0) end
        room(len)
        for i = pos, pos + len - 1 do n = n + 1 out[n] = byte(src, i) end
        pos = pos + len
    end

    local function dynamic()
        tables = tables + 1
        if tables > 16 + n / 4096 then error("too many tables", 0) end
        local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
        if nlen > 286 or ndist > 30 then error("bad counts", 0) end
        local lengths = {}
        for i = 1, 19 do lengths[CL_ORDER[i]] = 0 end
        for i = 1, ncode do lengths[CL_ORDER[i]] = bits(3) end
        local lencode = build(lengths, 19)
        if not lencode then error("bad code lengths", 0) end
        local all, i = {}, 0
        while i < nlen + ndist do
            local sym = decode(lencode)
            if sym < 16 then
                all[i] = sym
                i = i + 1
            else
                local val, rep = 0, 0
                if sym == 16 then
                    if i == 0 then error("repeat with nothing", 0) end
                    val, rep = all[i - 1], 3 + bits(2)
                elseif sym == 17 then rep = 3 + bits(3)
                else rep = 11 + bits(7) end
                if i + rep > nlen + ndist then error("too many lengths", 0) end
                for _ = 1, rep do all[i] = val i = i + 1 end
            end
        end
        local lit, dist = {}, {}
        for s = 0, nlen - 1 do lit[s] = all[s] end
        for s = 0, ndist - 1 do dist[s] = all[nlen + s] end
        local litcode, distcode = build(lit, nlen), build(dist, ndist)
        if not (litcode and distcode) then error("bad tables", 0) end
        block(litcode, distcode)
    end

    local ok, err = pcall(function()
        local last
        repeat
            blocks = blocks + 1
            if blocks > MAX_BLOCKS then error("too many blocks", 0) end
            last = bits(1)
            local kind = bits(2)
            if kind == 0 then stored()
            elseif kind == 1 then block(FIXED_LIT, FIXED_DIST)
            elseif kind == 2 then dynamic()
            else error("bad block", 0) end
        until last == 1
    end)
    if not ok then return nil, err end
    local parts = {}
    for i = 1, n, 4096 do parts[#parts + 1] = char(unpack(out, i, math.min(n, i + 4095))) end
    return concat(parts)
end
