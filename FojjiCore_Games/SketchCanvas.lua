local Addon = FojjiCoreNS
if not (Addon and Addon.Games) then return end
local Games = Addon.Games
local SKT = Games.Sketch
if not SKT then return end

-- Draw Aggro, part two: the drawing itself, and the small sums the game is built on.
--
-- THE CANVAS. The game client has no canvas to paint on, so a drawing is made of its own pieces: every
-- stretch of a stroke is one Line, with a round dot where a stroke starts, ends and turns sharply. All
-- of it is pooled and nothing is made while a stroke is being drawn that was not already there, unless
-- the drawing is bigger than any before it.
--   Strokes of one colour that follow each other share a layer: a small frame with up to CHUNK lines
--   and CHUNK dots of its own. A new colour (or a full layer) gets the next frame up, so later paint
--   always covers earlier paint. That puts a hard limit on what a drawing can ever cost:
--   LAYERS x CHUNK lines and as many dots, and MAX_LINES in use at once.
--   The eraser is a stroke in the paper's colour. The grain of the paper is laid over the top, so a
--   rubbed-out patch looks like paper again. Fill changes the colour of the paper.
--
-- THE WIRE. A drawing travels as text, in an alphabet of 91 printable characters (no "~", "|" or "\"):
--   start of a stroke   [90][colour * 4 + size][x high][x low][y high][y low]
--   the next point      [dx + 44][dy + 44]            both between -44 and 44
--   undo / clear        [89][0]  /  [89][1]
--   fill                [89][2][colour]
-- Points are whole numbers on a 520 x 390 grid. The pen leaves out points that add nothing (see Pen),
-- and a long reach is cut into steps of 44 or less.
-- A turn's drawing is one long run of this text, sent a piece at a time. Each piece says how much of
-- the run comes before it, so pieces may arrive in any order, twice, or packed together differently
-- the second time (see Outbox and Inbox).

local floor, min, max, abs, sqrt = math.floor, math.min, math.max, math.abs, math.sqrt
local byte, char = string.byte, string.char
local MEDIA = Games.Media

local CW, CH = 520, 390
local LAYERS, CHUNK, MAX_LINES, MAX_STROKES = 96, 48, 3000, 700
local BASE, REACH, CMD, START = 91, 44, 89, 90
local SIZES = { [0] = 3, 6, 12, 22 }
local LINE_K, DOT_K = 16 / 12, 32 / 28   -- the soft edge of the two textures is outside the stroke's own width
local PAPER = { 0.955, 0.925, 0.835 }
-- 0 is the paper itself (the eraser); the rest is the paint box
local PALETTE = {
    [0] = PAPER,
    { 0.09, 0.09, 0.10 }, { 0.36, 0.37, 0.40 }, { 0.66, 0.67, 0.70 }, { 1.00, 1.00, 1.00 }, { 0.42, 0.25, 0.13 },
    { 0.72, 0.50, 0.30 }, { 0.98, 0.80, 0.64 }, { 0.62, 0.10, 0.12 }, { 0.90, 0.18, 0.17 }, { 0.97, 0.52, 0.14 },
    { 0.99, 0.82, 0.16 }, { 0.62, 0.84, 0.25 }, { 0.20, 0.63, 0.25 }, { 0.09, 0.38, 0.22 }, { 0.35, 0.80, 0.90 },
    { 0.16, 0.50, 0.88 }, { 0.12, 0.22, 0.58 }, { 0.50, 0.26, 0.72 }, { 0.80, 0.50, 0.90 }, { 0.96, 0.50, 0.68 },
}
SKT.CW, SKT.CH, SKT.Palette, SKT.Sizes, SKT.Paper = CW, CH, PALETTE, SIZES, PAPER
SKT.Limits = { layers = LAYERS, chunk = CHUNK, lines = MAX_LINES, strokes = MAX_STROKES, reach = REACH }

-- ---------------------------------------------------------------- the alphabet
local ENC, DEC = {}, {}
do
    local n = 0
    for b = 33, 126 do
        if b ~= 92 and b ~= 124 and b ~= 126 then
            ENC[n], DEC[b] = char(b), n
            n = n + 1
        end
    end
end
SKT.Enc, SKT.Dec = ENC, DEC
local PAIR = {}
local function pair(dx, dy)
    local k = (dx + REACH) * BASE + dy + REACH
    local s = PAIR[k]
    if not s then
        s = ENC[dx + REACH] .. ENC[dy + REACH]
        PAIR[k] = s
    end
    return s
end
local UNDO, CLEAR = ENC[CMD] .. ENC[0], ENC[CMD] .. ENC[1]

-- ---------------------------------------------------------------- writing a drawing down
-- local e = SKT.Encoder()
--   e:Start(colour, size, x, y)  e:Delta(dx, dy)  e:Undo()  e:Clear()  e:Fill(colour)
--   e:Take(room) -> the next piece of text, never longer than room and never cut inside a token; nil when empty
--   e:Pending() -> characters waiting
local Encoder = {}
Encoder.__index = Encoder
function SKT.Encoder()
    return setmetatable({ parts = {}, head = 1, n = 0, bytes = 0 }, Encoder)
end
local function push(e, s)
    local n = e.n + 1
    e.n, e.parts[n], e.bytes = n, s, e.bytes + #s
end
function Encoder:Start(colour, size, x, y)
    push(self, ENC[START] .. ENC[colour * 4 + size] .. ENC[floor(x / BASE)] .. ENC[x % BASE] .. ENC[floor(y / BASE)] .. ENC[y % BASE])
end
function Encoder:Delta(dx, dy) push(self, pair(dx, dy)) end
function Encoder:Undo() push(self, UNDO) end
function Encoder:Clear() push(self, CLEAR) end
function Encoder:Fill(colour) push(self, ENC[CMD] .. ENC[2] .. ENC[colour]) end
function Encoder:Pending() return self.bytes end
function Encoder:Reset() self.head, self.n, self.bytes = 1, 0, 0 end
function Encoder:Take(room)
    local parts, i, len = self.parts, self.head, 0
    local last = self.n
    if i > last then return nil end
    while i <= last and len + #parts[i] <= room do
        len = len + #parts[i]
        i = i + 1
    end
    if i == self.head then return nil end
    local s = table.concat(parts, "", self.head, i - 1)
    self.bytes = self.bytes - len
    if i > last then self.head, self.n = 1, 0 else self.head = i end
    return s
end

-- ---------------------------------------------------------------- reading it back
-- local r = SKT.Reader()
--   r:Push(text) -> false if the text is not ours (too long, or a character outside the alphabet)
--   r:Step(canvas, most) -> plays up to `most` tokens onto the canvas; returns how many it played
--   r:Backlog() -> characters still to play        r:Reset()
-- Anything that does not parse is dropped with the rest of its piece; nothing here trusts the sender.
local Reader = {}
Reader.__index = Reader
function SKT.Reader()
    return setmetatable({ q = {}, head = 1, n = 0, pos = 1, backlog = 0, x = 0, y = 0, pen = false }, Reader)
end
function Reader:Reset()
    for i = 1, self.n do self.q[i] = nil end
    self.head, self.n, self.pos, self.backlog, self.pen = 1, 0, 1, 0, false
end
function Reader:Backlog() return self.backlog end
function Reader:Push(text)
    if type(text) ~= "string" or #text > 220 then return false end
    for i = 1, #text do
        if not DEC[byte(text, i)] then return false end
    end
    if #text == 0 then return true end
    local n = self.n + 1
    self.n, self.q[n], self.backlog = n, text, self.backlog + #text
    return true
end
local function dropPiece(r, s)
    r.backlog = r.backlog - (#s - r.pos + 1)
    r.q[r.head] = nil
    r.head, r.pos = r.head + 1, 1
    if r.head > r.n then r.head, r.n = 1, 0 end
end
function Reader:Step(cv, most)
    local done = 0
    while done < most and self.head <= self.n do
        local s = self.q[self.head]
        local pos, len = self.pos, #s
        if pos > len then
            dropPiece(self, s)
        else
            local v = DEC[byte(s, pos)]
            if v < CMD then
                if pos + 1 > len then
                    dropPiece(self, s)
                else
                    local w = DEC[byte(s, pos + 1)]
                    if w >= CMD then
                        dropPiece(self, s)
                    else
                        if self.pen then
                            local x, y = self.x + v - REACH, self.y + w - REACH
                            x = x < 0 and 0 or x >= CW and CW - 1 or x
                            y = y < 0 and 0 or y >= CH and CH - 1 or y
                            self.x, self.y = x, y
                            if not cv:Extend(x, y) then self.pen = false end
                        end
                        self.pos, self.backlog = pos + 2, self.backlog - 2
                        done = done + 1
                    end
                end
            elseif v == START then
                if pos + 5 > len then
                    dropPiece(self, s)
                else
                    local tool = DEC[byte(s, pos + 1)]
                    local x = DEC[byte(s, pos + 2)] * BASE + DEC[byte(s, pos + 3)]
                    local y = DEC[byte(s, pos + 4)] * BASE + DEC[byte(s, pos + 5)]
                    local colour, size = floor(tool / 4), tool % 4
                    if colour > #PALETTE then
                        self.pen = false
                    else
                        x = x >= CW and CW - 1 or x
                        y = y >= CH and CH - 1 or y
                        self.x, self.y = x, y
                        self.pen = cv:Begin(colour, size, x, y) and true or false
                    end
                    self.pos, self.backlog = pos + 6, self.backlog - 6
                    done = done + 1
                end
            else
                local what = pos + 1 <= len and DEC[byte(s, pos + 1)] or -1
                if what == 0 then
                    self.pen = false
                    cv:Undo()
                    self.pos, self.backlog = pos + 2, self.backlog - 2
                    done = done + 1
                elseif what == 1 then
                    self.pen = false
                    cv:Clear()
                    self.pos, self.backlog = pos + 2, self.backlog - 2
                    done = done + 1
                elseif what == 2 and pos + 2 <= len and DEC[byte(s, pos + 2)] <= #PALETTE then
                    self.pen = false
                    cv:Fill(DEC[byte(s, pos + 2)])
                    self.pos, self.backlog = pos + 3, self.backlog - 3
                    done = done + 1
                else
                    dropPiece(self, s)
                end
            end
        end
    end
    return done
end

-- ---------------------------------------------------------------- the pieces, sent and received
-- What the artist has sent this turn, kept so that any of it can be sent again.
-- local o = SKT.Outbox()
--   o:Add(text) -> how much was sent before it       o:Total() -> characters sent so far
--   o:From(at, room) -> text, start: whole pieces from the one holding character at + 1, as many as
--                       fit in room (always one); nil when there is nothing after at
local Outbox = {}
Outbox.__index = Outbox
function SKT.Outbox()
    return setmetatable({ parts = {}, start = {}, n = 0, total = 0 }, Outbox)
end
function Outbox:Reset()
    for i = 1, self.n do self.parts[i], self.start[i] = nil, nil end
    self.n, self.total = 0, 0
end
function Outbox:Total() return self.total end
function Outbox:Add(text)
    local n, at = self.n + 1, self.total
    self.n, self.parts[n], self.start[n], self.total = n, text, at, at + #text
    return at
end
function Outbox:From(at, room)
    if at < 0 or at >= self.total then return nil end
    local start, lo, hi = self.start, 1, self.n
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if start[mid] <= at then lo = mid else hi = mid - 1 end
    end
    local last, len = lo, #self.parts[lo]
    while last < self.n and len + #self.parts[last + 1] <= room do
        last = last + 1
        len = len + #self.parts[last]
    end
    return table.concat(self.parts, "", lo, last), start[lo]
end

-- What a guesser has of it. A piece that starts further on than what is held is put aside until the
-- gap before it is filled; one that overlaps gives only its new part.
-- local b = SKT.Inbox()
--   b:Take(at, text, reader) -> true if it (or part of it) was new and went to the reader
--   b.have -> characters held, with no gaps       b:Waiting() -> true while pieces are put aside
local Inbox = {}
Inbox.__index = Inbox
local ASIDE, AHEAD = 40, 9000
function SKT.Inbox()
    return setmetatable({ have = 0, aside = {}, n = 0 }, Inbox)
end
function Inbox:Reset()
    for k in pairs(self.aside) do self.aside[k] = nil end
    self.have, self.n = 0, 0
end
function Inbox:Waiting() return self.n > 0 end
local function accept(b, at, text, reader)
    local skip = b.have - at
    if skip < 0 or skip >= #text then return false end
    if skip > 0 then text = text:sub(skip + 1) end
    b.have = b.have + #text
    if reader then reader:Push(text) end
    return true
end
function Inbox:Take(at, text, reader)
    if type(at) ~= "number" or type(text) ~= "string" or at < 0 or at ~= floor(at) or #text == 0 or at + #text <= self.have then return false end
    if at > self.have then
        if at > self.have + AHEAD or self.aside[at] then return false end
        if self.n >= ASIDE then return false end
        self.aside[at], self.n = text, self.n + 1
        return false
    end
    accept(self, at, text, reader)
    -- anything put aside that now joins on; what has been overtaken is let go
    local again = self.n > 0
    while again do
        again = false
        for k, v in pairs(self.aside) do
            if k <= self.have then
                self.aside[k], self.n = nil, self.n - 1
                accept(self, k, v, reader)
                again = self.n > 0
                break
            end
        end
    end
    return true
end

-- ---------------------------------------------------------------- the canvas
-- local cv = SKT.NewCanvas(parent)          cv.frame is 520 x 390; x runs right, y runs up
--   cv:Begin(colour, size, x, y) -> true if the stroke could start
--   cv:Extend(x, y) -> true if there was room for it
--   cv:Undo()  cv:Clear()  cv:Fill(colour)
--   cv:Tail(x, y) / cv:TailOff()    the artist's own bit of line from the last point to the cursor
--   cv:Room() -> 0..1, how full it is         cv:Signature() -> the drawing as text, for comparing two
local Canvas = {}
Canvas.__index = Canvas
local LINE_TEX, DOT_TEX = MEDIA .. "da-line", MEDIA .. "da-dot"

function SKT.NewCanvas(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(CW, CH)
    if f.SetClipsChildren then f:SetClipsChildren(true) end
    local cv = setmetatable({ frame = f, layers = {}, nLayers = 0, ns = 0, bg = 0, usedLines = 0, usedDots = 0,
        madeLines = 0, madeDots = 0, sLayer = {}, sNl = {}, sNd = {}, sKind = {}, sCol = {}, sSize = {}, sPts = {}, sSum = {},
        open = false }, Canvas)
    cv.paper = f:CreateTexture(nil, "BACKGROUND")
    cv.paper:SetAllPoints()
    cv.paper:SetColorTexture(PAPER[1], PAPER[2], PAPER[3], 1)
    cv.level = f:GetFrameLevel() or 1
    -- the layers are stacked once, here, so their order can never change afterwards
    for n = 1, LAYERS do
        local lf = CreateFrame("Frame", nil, f)
        lf:SetAllPoints(f)
        lf:SetFrameLevel(cv.level + n)
        lf:Hide()
        cv.layers[n] = { f = lf, lines = {}, dots = {}, nl = 0, nd = 0 }
    end
    -- the artist's own line to the cursor, over the paint and under the grain
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints(f)
    top:SetFrameLevel(cv.level + LAYERS + 1)
    cv.top = top
    cv.tail = top:CreateLine(nil, "ARTWORK")
    cv.tail:SetTexture(LINE_TEX)
    cv.tail:Hide()
    cv.tailDot = top:CreateTexture(nil, "ARTWORK", nil, 1)
    cv.tailDot:SetTexture(DOT_TEX)
    cv.tailDot:Hide()
    local grain = CreateFrame("Frame", nil, f)
    grain:SetAllPoints(f)
    grain:SetFrameLevel(cv.level + LAYERS + 2)
    cv.grain = grain:CreateTexture(nil, "ARTWORK")
    cv.grain:SetAllPoints()
    cv.grain:SetTexture(MEDIA .. "da-paper")
    return cv
end

local function colourOf(cv, c)
    local p = PALETTE[c == 0 and cv.bg or c] or PAPER
    return p[1], p[2], p[3]
end
local function pushLayer(cv, colour)
    local n = cv.nLayers + 1
    if n > LAYERS then return nil end
    local L = cv.layers[n]
    L.colour, L.nl, L.nd = colour, 0, 0
    L.f:Show()
    cv.nLayers = n
    return L
end
-- the layer to paint on now: the top one if it is this colour and has room, or a new one
local function layerFor(cv, colour, lines, dots)
    local L = cv.layers[cv.nLayers]
    if cv.nLayers > 0 and L.colour == colour and L.nl + lines <= CHUNK and L.nd + dots <= CHUNK then return L end
    return pushLayer(cv, colour)
end
local function putDot(cv, L, x, y, px)
    local n = L.nd + 1
    local d = L.dots[n]
    if not d then
        d = L.f:CreateTexture(nil, "ARTWORK", nil, 1)
        d:SetTexture(DOT_TEX)
        L.dots[n] = d
        cv.madeDots = cv.madeDots + 1
    end
    L.nd, cv.usedDots = n, cv.usedDots + 1
    d:SetSize(px * DOT_K, px * DOT_K)
    d:SetVertexColor(colourOf(cv, L.colour))
    d:SetPoint("CENTER", cv.frame, "BOTTOMLEFT", x, y)
    d:Show()
    return d
end
local function putLine(cv, L, x1, y1, x2, y2, px)
    local n = L.nl + 1
    local l = L.lines[n]
    if not l then
        l = L.f:CreateLine(nil, "ARTWORK")
        l:SetTexture(LINE_TEX)
        L.lines[n] = l
        cv.madeLines = cv.madeLines + 1
    end
    L.nl, cv.usedLines = n, cv.usedLines + 1
    l:SetThickness(px * LINE_K)
    l:SetVertexColor(colourOf(cv, L.colour))
    l:SetStartPoint("BOTTOMLEFT", cv.frame, x1, y1)
    l:SetEndPoint("BOTTOMLEFT", cv.frame, x2, y2)
    l:Show()
end
-- take a layer back to nl lines and nd dots
local function trim(cv, L, nl, nd)
    for i = L.nl, nl + 1, -1 do L.lines[i]:Hide() end
    for i = L.nd, nd + 1, -1 do L.dots[i]:Hide() end
    cv.usedLines, cv.usedDots = cv.usedLines - (L.nl - nl), cv.usedDots - (L.nd - nd)
    L.nl, L.nd = nl, nd
end
local function record(cv, kind, colour, size)
    local i = cv.ns + 1
    local top = cv.layers[cv.nLayers]
    cv.ns = i
    cv.sLayer[i], cv.sNl[i], cv.sNd[i] = cv.nLayers, top and cv.nLayers > 0 and top.nl or 0, top and cv.nLayers > 0 and top.nd or 0
    cv.sKind[i], cv.sCol[i], cv.sSize[i], cv.sPts[i], cv.sSum[i] = kind, colour, size, 0, 0
    return i
end
local function note(cv, x, y)
    local i = cv.ns
    cv.sPts[i], cv.sSum[i] = cv.sPts[i] + 1, (cv.sSum[i] * 31 + x * 521 + y) % 1000003
end

function Canvas:Room()
    local a, b, c = self.usedLines / MAX_LINES, self.nLayers / LAYERS, self.ns / MAX_STROKES
    return a > b and (a > c and a or c) or (b > c and b or c)
end
function Canvas:Begin(colour, size, x, y)
    self.open = false
    self:TailOff()
    if self.ns >= MAX_STROKES or self.usedLines >= MAX_LINES or not PALETTE[colour] or not SIZES[size] then return false end
    record(self, 0, colour, size)
    local L = layerFor(self, colour, 0, 2)
    if not L then
        self.ns = self.ns - 1
        return false
    end
    local px = SIZES[size]
    putDot(self, L, x, y, px)
    note(self, x, y)
    self.open, self.px, self.colour, self.x, self.y, self.dx, self.dy, self.cap = true, px, colour, x, y, 0, 0, nil
    return true
end
function Canvas:Extend(x, y)
    if not self.open then return false end
    local lx, ly = self.x, self.y
    if x == lx and y == ly then return true end
    if self.usedLines >= MAX_LINES then
        self.open = false
        return false
    end
    local L = layerFor(self, self.colour, 1, 1)
    if not L then
        self.open = false
        return false
    end
    local px = self.px
    local dx, dy = x - lx, y - ly
    -- a corner in a broad stroke needs rounding off: the dot that was the end stays where it is
    -- (the broader the stroke, the gentler the corner that needs it; the broadest gets one at every point)
    local cap = self.cap
    if cap and px >= 20 then
        cap = nil
    elseif cap and px >= 6 and (self.dx ~= 0 or self.dy ~= 0) then
        local dot = (dx * self.dx + dy * self.dy) / sqrt((dx * dx + dy * dy) * (self.dx * self.dx + self.dy * self.dy))
        if dot < (px >= 12 and 0.996 or 0.966) then cap = nil end
    end
    putLine(self, L, lx, ly, x, y, px)
    if cap and cap.layer == L then
        cap:SetPoint("CENTER", self.frame, "BOTTOMLEFT", x, y)
    else
        cap = putDot(self, L, x, y, px)
        cap.layer = L
    end
    self.cap, self.x, self.y, self.dx, self.dy = cap, x, y, dx, dy
    note(self, x, y)
    return true
end
function Canvas:Undo()
    self.open = false
    self:TailOff()
    local i = self.ns
    if i < 1 then return false end
    self.ns = i - 1
    if self.sKind[i] == 1 then
        self:SetPaper(self.sCol[i])
        return true
    end
    local keep = self.sLayer[i]
    for n = self.nLayers, keep + 1, -1 do
        local L = self.layers[n]
        trim(self, L, 0, 0)
        L.f:Hide()
    end
    self.nLayers = keep
    if keep > 0 then trim(self, self.layers[keep], self.sNl[i], self.sNd[i]) end
    return true
end
function Canvas:Clear()
    self.open = false
    self:TailOff()
    for n = self.nLayers, 1, -1 do
        local L = self.layers[n]
        trim(self, L, 0, 0)
        L.f:Hide()
    end
    self.nLayers, self.ns, self.usedLines, self.usedDots = 0, 0, 0, 0
    self:SetPaper(0)
end
-- the paper's colour; everything rubbed out follows it
function Canvas:SetPaper(colour)
    if not PALETTE[colour] then colour = 0 end
    self.bg = colour
    local r, g, b = colourOf(self, 0)
    self.paper:SetColorTexture(r, g, b, 1)
    for n = 1, self.nLayers do
        local L = self.layers[n]
        if L.colour == 0 then
            for i = 1, L.nl do L.lines[i]:SetVertexColor(r, g, b) end
            for i = 1, L.nd do L.dots[i]:SetVertexColor(r, g, b) end
        end
    end
end
function Canvas:Fill(colour)
    self.open = false
    self:TailOff()
    if not PALETTE[colour] or self.ns >= MAX_STROKES then return false end
    local i = record(self, 1, self.bg, 0)
    self.sSum[i] = colour
    self:SetPaper(colour)
    return true
end
function Canvas:Tail(x, y)
    if not self.open then return end
    local t, d = self.tail, self.tailDot
    local r, g, b = colourOf(self, self.colour)
    if x == self.x and y == self.y then
        t:Hide()
    else
        t:SetThickness(self.px * LINE_K)
        t:SetVertexColor(r, g, b)
        t:SetStartPoint("BOTTOMLEFT", self.frame, self.x, self.y)
        t:SetEndPoint("BOTTOMLEFT", self.frame, x, y)
        t:Show()
    end
    d:SetSize(self.px * DOT_K, self.px * DOT_K)
    d:SetVertexColor(r, g, b)
    d:SetPoint("CENTER", self.frame, "BOTTOMLEFT", x, y)
    d:Show()
end
function Canvas:TailOff()
    self.tail:Hide()
    self.tailDot:Hide()
    if self.guide then
        for i = 1, self.nGuide do self.guide[i]:Hide() end
        self.nGuide = 0
    end
end
function Canvas:Signature()
    local out = { "bg" .. self.bg }
    for i = 1, self.ns do
        out[#out + 1] = ("%d:%d:%d:%d:%d"):format(self.sKind[i], self.sCol[i], self.sSize[i], self.sPts[i], self.sSum[i])
    end
    return table.concat(out, " ")
end

-- ---------------------------------------------------------------- the pen
-- Turns where the mouse goes into as few points as will still look like the stroke.
-- local pen = SKT.Pen(canvas, encoder or nil)
--   pen:Down(x, y, colour, size) -> true if a stroke began      pen:Move(x, y)      pen:Up()
--   pen:Undo()  pen:Clear()  pen:Fill(colour)                   pen.down, pen.full
-- A point is kept when the mouse has left the straight line it was on: every point passed since the
-- last kept one must lie within a hair of the line to where the mouse is now. Fewer are kept as the
-- canvas fills and while text is waiting to be sent; with HOLD characters waiting none are kept at all
-- until some have gone (the line simply cuts the corner), so the queue can never run away.
local Pen = {}
Pen.__index = Pen
local KEEP, HOLD = 24, 340
SKT.Limits.hold = HOLD
function SKT.Pen(cv, enc)
    return setmetatable({ cv = cv, enc = enc, down = false, full = false, sx = {}, sy = {}, n = 0, ax = 0, ay = 0, px = 0, py = 0 }, Pen)
end
local function round(v) return floor(v + 0.5) end
local function commit(pen, x, y)
    local cv, enc = pen.cv, pen.enc
    local ax, ay = pen.ax, pen.ay
    local dx, dy = x - ax, y - ay
    local steps = max(1, math.ceil(max(abs(dx), abs(dy)) / REACH))
    local lx, ly = ax, ay
    for i = 1, steps do
        local nx, ny = ax + round(dx * i / steps), ay + round(dy * i / steps)
        if nx ~= lx or ny ~= ly then
            if not cv:Extend(nx, ny) then
                pen.down, pen.full = false, true
                cv:TailOff()
                pen.ax, pen.ay = lx, ly
                return false
            end
            if enc then enc:Delta(nx - lx, ny - ly) end
            lx, ly = nx, ny
        end
    end
    pen.ax, pen.ay, pen.n = x, y, 0
    return true
end
-- Outline drafts live entirely on the artist's overlay. Reuse up to 40 lines,
-- then commit one ordinary stroke with the same delta bounds as the pencil.
local function outline(p, x, y)
    local cv, xs, ys = p.cv, p.sx, p.sy
    local x0, y0 = p.ax, p.ay
    local w, h = x - x0, y - y0
    local n = 1
    xs[0], ys[0], xs[1], ys[1] = x0, y0, x, y
    if w ~= 0 and h ~= 0 then
        if p.shape == "box" then
            n = 4
            xs[1], ys[1], xs[2], ys[2] = x, y0, x, y
            xs[3], ys[3], xs[4], ys[4] = x0, y, x0, y0
        else
            n = min(40, max(20, 4 * math.ceil(max(abs(w), abs(h)) / 52)))
            for i = 0, n do
                local angle = i * (2 * math.pi / n)
                xs[i] = round(x0 + w * .5 * (1 + math.cos(angle)))
                ys[i] = round(y0 + h * .5 * (1 + math.sin(angle)))
            end
        end
    end
    p.n = n
    local r, g, b = colourOf(cv, p.colour)
    local used, steps = 0, 0
    for i = 1, n do
        local d = max(abs(xs[i] - xs[i - 1]), abs(ys[i] - ys[i - 1]))
        if d > 0 then
            steps = steps + math.ceil(d / REACH)
            used = used + 1
            local line = cv.guide[used]
            if not line then
                line = cv.top:CreateLine(nil, "ARTWORK")
                line:SetTexture(LINE_TEX)
                cv.guide[used] = line
            end
            line:SetThickness(SIZES[p.size] * LINE_K)
            line:SetVertexColor(r, g, b, .85)
            line:SetStartPoint("BOTTOMLEFT", cv.frame, xs[i - 1], ys[i - 1])
            line:SetEndPoint("BOTTOMLEFT", cv.frame, xs[i], ys[i])
            line:Show()
        end
    end
    for i = used + 1, cv.nGuide do cv.guide[i]:Hide() end
    cv.nGuide, p.cost = used, steps
end
function Pen:Down(x, y, colour, size, shape)
    local cv = self.cv
    x, y = round(x), round(y)
    x = x < 0 and 0 or x >= CW and CW - 1 or x
    y = y < 0 and 0 or y >= CH and CH - 1 or y
    self.shape = nil
    if shape == "box" or shape == "oval" then
        if not PALETTE[colour] or not SIZES[size] then return false end
        cv:TailOff()
        cv.guide, cv.nGuide = cv.guide or {}, 0
        self.shape, self.size, self.colour = shape, size, colour
        self.down, self.full, self.ax, self.ay, self.px, self.py = true, false, x, y, x, y
        outline(self, x, y)
        return true
    end
    if not cv:Begin(colour, size, x, y) then
        self.full = true
        return false
    end
    if self.enc then self.enc:Start(colour, size, x, y) end
    self.straight = false
    self.down, self.full, self.ax, self.ay, self.px, self.py, self.n, self.size = true, false, x, y, x, y, 0, size
    cv:Tail(x, y)
    return true
end
function Pen:Move(x, y)
    if not self.down then return end
    x, y = round(x), round(y)
    x = x < 0 and 0 or x >= CW and CW - 1 or x
    y = y < 0 and 0 or y >= CH and CH - 1 or y
    if x == self.px and y == self.py then return end
    if self.shape then
        self.px, self.py = x, y
        outline(self, x, y)
        return
    end
    local cv = self.cv
    -- Only the artist sees the guide. Up commits a normal, bounded stroke.
    if self.straight then
        self.px, self.py = x, y
        cv:Tail(x, y)
        return
    end
    -- how fussy to be: less so as the canvas fills and as the queue to the others grows
    local waiting = self.enc and self.enc:Pending() or 0
    local slack = max(0, cv:Room() - 0.5) * 2 + min(1, waiting / HOLD)
    local tol = 0.75 + slack * 1.5
    local near = (self.size >= 2 and 3 or 2) + slack * 4
    local ax, ay = self.ax, self.ay
    local n = self.n
    if n > 0 then
        local vx, vy = x - ax, y - ay
        local len2 = vx * vx + vy * vy
        local fits = n < KEEP and len2 > 0 and len2 <= 1936
        if fits then
            local sx, sy = self.sx, self.sy
            local lim = tol * tol * len2
            for i = 1, n do
                local wx, wy = sx[i] - ax, sy[i] - ay
                local cross = wx * vy - wy * vx
                -- off the line, or not between its ends (the mouse has turned back)
                local along = wx * vx + wy * vy
                if cross * cross > lim or along > len2 or along < 0 then
                    fits = false
                    break
                end
            end
        end
        if not fits then
            if waiting >= HOLD then
                self.n = 0
            elseif not commit(self, self.px, self.py) then
                return
            end
            ax, ay, n = self.ax, self.ay, 0
        end
    end
    self.px, self.py = x, y
    local dx, dy = x - ax, y - ay
    if dx * dx + dy * dy >= near * near then
        n = n + 1
        self.sx[n], self.sy[n], self.n = x, y, n
    end
    cv:Tail(x, y)
end
function Pen:Up()
    if not self.down then return end
    if self.shape then
        local cv, n, cost = self.cv, self.n, self.cost
        self.shape, self.down = nil, false
        cv:TailOff()
        local last = cv.layers[cv.nLayers]
        if cv.usedLines + cost > MAX_LINES or cv.nLayers == LAYERS and
            (last.colour ~= self.colour or last.nl + cost > CHUNK or last.nd + cost + 1 > CHUNK) then
            self.full = true
            return
        end
        if self:Down(self.sx[0], self.sy[0], self.colour, self.size) then
            for i = 1, n do
                if not commit(self, self.sx[i], self.sy[i]) then break end
            end
        end
    elseif self.px ~= self.ax or self.py ~= self.ay then
        commit(self, self.px, self.py)
    end
    self.down = false
    self.cv:TailOff()
end
function Pen:Undo()
    self:Up()
    if self.cv:Undo() and self.enc then self.enc:Undo() end
    self.full = false
end
function Pen:Clear()
    self:Up()
    self.cv:Clear()
    if self.enc then self.enc:Clear() end
    self.full = false
end
function Pen:Fill(colour)
    self:Up()
    if self.cv:Fill(colour) and self.enc then self.enc:Fill(colour) end
end

-- ---------------------------------------------------------------- words, guesses and sums
-- what a guess is compared by: lower case letters and digits only
function SKT.Norm(s)
    if type(s) ~= "string" then return "" end
    return (s:lower():gsub("[^a-z0-9]", ""))
end
-- Text typed by someone else, made safe to show: no escape codes, no control characters, one line,
-- not too long, and never ending half way through a letter.
function SKT.Clean(s, cap)
    if type(s) ~= "string" then return "" end
    s = s:sub(1, 400):gsub("|", ""):gsub("[%c\127]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    cap = cap or 32
    if #s > cap then
        s = s:sub(1, cap)
        -- a cut inside a multi-byte letter leaves its start behind: take that off too
        local tail = s:match("[\192-\255][\128-\191]*$")
        if tail then
            local lead = byte(tail)
            local want = lead >= 240 and 4 or lead >= 224 and 3 or 2
            if #tail < want then s = s:sub(1, #s - #tail) end
        end
        s = s:gsub(" $", "")
    end
    return s
end

local function h24(s, seed, mult)
    local h = seed
    for i = 1, #s do h = (h * mult + byte(s, i) + 7) % 16777213 end
    return h
end
local function four(h)
    return ENC[h % 64] .. ENC[floor(h / 64) % 64] .. ENC[floor(h / 4096) % 64] .. ENC[floor(h / 262144) % 64]
end
-- a short fingerprint of a word: 4 characters, or 8 with wide = true
function SKT.Hash(s, salt, wide)
    local t = salt .. ":" .. s .. ":" .. salt
    local a = four(h24(t, 5381, 131))
    if not wide then return a end
    return a .. four(h24(t, 40503, 257))
end
-- The near misses of a word: itself with one letter gone, or two neighbours swapped. Two words are one
-- slip apart when these lists share an entry, which can be checked from fingerprints alone.
local function near(w, fn)
    for i = 1, #w do fn(w:sub(1, i - 1) .. w:sub(i + 1)) end
end
function SKT.CloseList(word, salt)
    local w = SKT.Norm(word)
    if #w < 4 then return "" end
    local out, seen = {}, {}
    local function add(v)
        local h = SKT.Hash(v, salt .. "c")
        if not seen[h] then
            seen[h] = true
            out[#out + 1] = h
        end
    end
    add(w)
    near(w, add)
    for i = 1, #w - 1 do
        local a, b = w:sub(i, i), w:sub(i + 1, i + 1)
        if a ~= b then add(w:sub(1, i - 1) .. b .. a .. w:sub(i + 2)) end
    end
    return table.concat(out, "", 1, min(#out, 30))
end
function SKT.CloseSet(list)
    local set = {}
    if type(list) == "string" then
        for h in list:gmatch("....") do set[h] = true end
    end
    return set
end
-- is this guess one slip from the word? (set from SKT.CloseSet; the guess is not the word itself)
function SKT.IsClose(guess, salt, set)
    local g = SKT.Norm(guess)
    if #g < 3 or not next(set) then return false end
    local s = salt .. "c"
    if set[SKT.Hash(g, s)] then return true end
    for i = 1, #g do
        if set[SKT.Hash(g:sub(1, i - 1) .. g:sub(i + 1), s)] then return true end
    end
    return false
end
-- what a guesser shows that only someone who knows the word could have made
function SKT.Proof(word, salt, seat) return SKT.Hash(SKT.Norm(word), salt .. "p" .. seat) end

-- the word as its shape: "Fel Reaver" -> "3 6", "Zul'Gurub" -> "3'5"
function SKT.Shape(word)
    local out = word:gsub("%a+", function(run) return tostring(#run) end)
    return (out:gsub("[^%d %-']", ""))
end
-- the shape back as what to show: a list of "_" and the marks between
function SKT.Blanks(shape, into)
    into = into or {}
    local n = 0
    if type(shape) ~= "string" or #shape > 24 then return into, 0 end
    local i = 1
    while i <= #shape and n < 24 do
        local run = shape:match("^%d+", i)
        if run then
            for _ = 1, min(tonumber(run) or 0, 24 - n) do
                n = n + 1
                into[n] = "_"
            end
            i = i + #run
        else
            n = n + 1
            into[n] = shape:sub(i, i)
            i = i + 1
        end
    end
    for k = n + 1, #into do into[k] = nil end
    return into, n
end

local MULT = { 1, 1.25, 1.5 }
SKT.Mult = MULT
local function five(v) return floor(v / 5 + 0.5) * 5 end
-- A right guess: 100 to 300 by how much time was left, times the word's shelf, and 50 for being first.
function SKT.GuessPoints(tenths, secs, tier, first)
    local left = 1 - max(0, min(1, (tonumber(tenths) or 0) / (secs * 10)))
    return five((100 + 200 * left) * (MULT[tier] or 1)) + (first and 50 or 0)
end
-- The artist: 300 times the shelf if everyone got it, and a share of that if only some did.
function SKT.ArtistPoints(right, guessers, tier)
    if guessers < 1 or right < 1 then return 0 end
    return five(300 * (MULT[tier] or 1) * min(1, right / guessers))
end
-- how many letters are given away during a turn, and when (as shares of the time)
SKT.HintAt = { 0.45, 0.65, 0.82 }
function SKT.HintCount(word)
    local n = #SKT.Norm(word)
    return n <= 3 and 0 or n <= 5 and 1 or n <= 8 and 2 or 3
end
-- three words for an artist, one from each shelf, none of them seen yet this game
function SKT.Offer(set, used, rng)
    local out = {}
    for tier = 1, 3 do
        local list = SKT.WordList(set, tier)
        local pick
        for _ = 1, 40 do
            pick = list[rng(1, #list)]
            if not (used and used[SKT.Norm(pick)]) then break end
        end
        out[tier] = pick
    end
    return out
end
