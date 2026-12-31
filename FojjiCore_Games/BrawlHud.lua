local Addon = FojjiCoreNS
local Games = Addon and Addon.Games
local Brawl = Games and Games.Brawl
if not (Brawl and Brawl.Scene and Games.Stage and Games.Stage.Text) then return end

local FDJ = Games.Base
local Kit, C = FDJ.Kit, FDJ.Colors
local Stage, Scene, Sim, CLASSES, JOBS, TPS = Games.Stage, Brawl.Scene, Brawl.Sim, Brawl.Classes, Brawl.Jobs, Brawl.TPS
local MEDIA = Games.Media
local UI = "Interface\\AddOns\\FojjiCore\\textures\\UI\\"
local PLAIN = "Interface\\Buttons\\WHITE8X8"
local floor, max, min, abs, sin = math.floor, math.max, math.min, math.abs, math.sin

local Hud = {}
Brawl.Hud = Hud

local W, H = Scene.W, Scene.H
local BAR_W, BAR_H = 344, 24
local RES_W, FIN_W = 186, 118
local CAST_W, CAST_H = 158, 20
local MOVE, STEP = 54, 62
local GOLD, INK, HOT, PADDING = { 1, .81, .39 }, { 1, .95, .86 }, { 1, .34, .20 }, { .30, .27, .25 }
local POWER = { rage = { .90, .20, .13 }, energy = { 1, .86, .26 }, mana = { .24, .52, 1 } }
local NUM = {}
for i = 0, 99 do NUM[i] = ("%d"):format(i) end

local function tex(parent, layer, sub, file, blend)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetTexture(file or PLAIN, nil, nil, file and "TRILINEAR" or nil)
    if blend then t:SetBlendMode(blend) end
    return t
end
local function box(parent, layer, sub, r, g, b, a)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetColorTexture(r, g, b, a or 1)
    return t
end
function Hud.Icon(parent, size, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetSize(size, size)
    t:SetTexCoord(.07, .93, .07, .93)
    return t
end
local CLASS_ART = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
function Hud.ClassIcon(t, class)
    local at = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if type(at) ~= "table" or not at[4] then
        t:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        t:SetTexCoord(.07, .93, .07, .93)
        return
    end
    t:SetTexture(CLASS_ART)
    t:SetTexCoord(at[1] + .016, at[2] - .016, at[3] + .016, at[4] - .016)
end
local function classRGB(class)
    local hex = Hud.ClassHex(class)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
function Hud.ClassHex(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "ffffff" end
    local r, g, b = Games.Readable(c.r, c.g, c.b)
    return ("%02x%02x%02x"):format(floor(r * 255 + .5), floor(g * 255 + .5), floor(b * 255 + .5))
end
Hud.ClassRGB = classRGB

local function lifeBar(h, dir)
    local b = CreateFrame("Frame", nil, h.top)
    b:SetSize(BAR_W, BAR_H)
    b:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * 22, -14)
    local corner = dir == 1 and "RIGHT" or "LEFT"
    b.back = tex(b, "BACKGROUND", 0, MEDIA .. (dir == 1 and "st-bar" or "st-bar2"))
    b.back:SetAllPoints()
    b.back:SetVertexColor(.03, .03, .04, .88)
    b.ghost, b.fill, b.shine, b.shade = tex(b, "BORDER", 0), tex(b, "BORDER", 1), tex(b, "BORDER", 2), tex(b, "BORDER", 3)
    b.ghost:SetVertexColor(.86, .16, .10)
    b.shine:SetVertexColor(1, 1, 1, .26)
    b.shade:SetVertexColor(0, 0, 0, .28)
    for _, t in ipairs({ b.ghost, b.fill }) do
        t:SetPoint("TOP" .. corner)
        t:SetPoint("BOTTOM" .. corner)
        t:SetWidth(BAR_W)
    end
    b.shine:SetPoint("TOPLEFT", b.fill)
    b.shine:SetPoint("TOPRIGHT", b.fill)
    b.shine:SetHeight(7)
    b.shade:SetPoint("BOTTOMLEFT", b.fill)
    b.shade:SetPoint("BOTTOMRIGHT", b.fill)
    b.shade:SetHeight(6)
    if b.CreateMaskTexture then
        local mask = b:CreateMaskTexture()
        mask:SetAllPoints(b)
        mask:SetTexture(MEDIA .. (dir == 1 and "st-bar" or "st-bar2"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        for _, t in ipairs({ b.ghost, b.fill, b.shine, b.shade }) do t:AddMaskTexture(mask) end
    end
    for i = 1, 3 do
        local mark = box(b, "ARTWORK", -1, .02, .01, .03, i == 2 and .62 or .4)
        mark:SetSize(i == 2 and 2 or 1, BAR_H - 5)
        mark:SetPoint("CENTER", b, "LEFT", BAR_W * i / 4, 0)
    end
    b.label = box(b, "ARTWORK", 1, .025, .015, .025, .72)
    b.label:SetSize(52, BAR_H - 6)
    b.label:SetPoint(dir == 1 and "LEFT" or "RIGHT", dir * 5, 0)
    b.trim = tex(b, "ARTWORK", 0, MEDIA .. "st-bartrim")
    b.trim:SetAllPoints()
    b.trim:SetVertexColor(1, .81, .42)
    if dir == -1 then b.trim:SetTexCoord(1, 0, 0, 1) end
    b.life = Stage.Text(h.top, dir == 1 and 34 or W - 34, 26, 14, C.white, dir == 1 and "LEFT" or "RIGHT", 1)
    b.life:SetParent(b)
    b.at, b.goal, b.behind, b.drawn, b.drawnGhost = 1, 1, 1, -1, -1
    return b
end
local function drawLife(b)
    local w, g = floor(BAR_W * b.at * 2 + .5) / 2, floor(BAR_W * b.behind * 2 + .5) / 2
    if w ~= b.drawn then
        b.drawn = w
        local some = w > 1
        b.fill:SetWidth(max(.5, w))
        b.fill:SetShown(some)
        b.shine:SetShown(some)
        b.shade:SetShown(some)
    end
    if g ~= b.drawnGhost then
        b.drawnGhost = g
        b.ghost:SetWidth(max(.5, g))
        b.ghost:SetShown(g > 1)
    end
end
local function stepLife(b, dt)
    if b.at == b.goal and b.behind == b.at then return end
    local d = (b.goal - b.at) * min(1, dt * 13)
    b.at = abs(b.goal - b.at) < .003 and b.goal or b.at + d
    if b.behind < b.at then b.behind = b.at
    else
        b.hold = max(0, (b.hold or 0) - dt)
        if b.hold == 0 then
            b.behind = b.behind - max(.14, (b.behind - b.at) * 3) * dt
            if b.behind <= b.at then b.behind = b.at end
        end
    end
    drawLife(b)
end

local function slim(h, dir, x, w)
    local b = CreateFrame("Frame", nil, h.top)
    b:SetSize(w, 9)
    b:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * x, -42)
    b.back = box(b, "BACKGROUND", 0, .02, .02, .03, .86)
    b.back:SetAllPoints()
    Kit.Edge(b, { 0, 0, 0 }, .9)
    b.fill = tex(b, "BORDER", 1)
    b.fill:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir, -1)
    b.fill:SetPoint(dir == 1 and "BOTTOMLEFT" or "BOTTOMRIGHT", dir, 1)
    b.lit = tex(b, "BORDER", 2)
    b.lit:SetPoint("TOPLEFT", b.fill)
    b.lit:SetPoint("TOPRIGHT", b.fill)
    b.lit:SetHeight(3)
    b.lit:SetVertexColor(1, 1, 1, .28)
    b.wide, b.drawn = w - 2, -1
    return b
end
local function drawSlim(b, v)
    local w = floor(b.wide * v / 1000 * 2 + .5) / 2
    if w == b.drawn then return end
    b.drawn = w
    b.fill:SetWidth(max(.5, w))
    b.fill:SetShown(w > 0)
    b.lit:SetShown(w > 0)
end

local KINDS = 6
local function statusIcon(h, dir, k)
    local s = CreateFrame("Frame", nil, h.top)
    s:SetSize(24, 24)
    s.edge = box(s, "BACKGROUND", 0, 0, 0, 0, 1)
    s.edge:SetAllPoints()
    s.icon = Hud.Icon(s, 22)
    s.icon:SetPoint("CENTER")
    s.dark = box(s, "OVERLAY", 1, 0, 0, 0, .62)
    s.dark:SetPoint("TOPLEFT", 1, -1)
    s.dark:SetPoint("TOPRIGHT", -1, -1)
    s.dark:SetHeight(1)
    local good = k >= 4
    if k == 3 then s.edge:SetColorTexture(.34, .74, 1, 1) elseif good then s.edge:SetColorTexture(.42, .86, .40, 1) else s.edge:SetColorTexture(.92, .24, .16, 1) end
    s:Hide()
    s.dir, s.till, s.len = dir, 0, 1
    return s
end

local function side(h, i)
    local dir = i == 1 and 1 or -1
    local s = { dir = dir, bar = lifeBar(h, dir), res = slim(h, dir, 26, RES_W), fin = slim(h, dir, 26 + RES_W + 6, FIN_W), st = {} }
    s.guard = slim(h, dir, 240, 96)
    s.guard:ClearAllPoints()
    s.guard:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * 240, -72)
    s.label = Stage.Text(h.top, dir == 1 and 288 or W - 288, 62, 11, INK, "CENTER", 1)
    Stage.Fit(s.label, Addon.Tr("Guard"), 11, 94, 9)
    s.fin.fill:SetVertexColor(1, .74, .20)
    s.fin.glow = tex(s.fin, "BACKGROUND", -1, UI .. "glow-soft", "ADD")
    s.fin.glow:SetPoint("TOPLEFT", -16, 12)
    s.fin.glow:SetPoint("BOTTOMRIGHT", 16, -12)
    s.fin.glow:SetVertexColor(1, .66, .20)
    s.fin.glow:SetAlpha(0)
    local seat = box(h.top, "BACKGROUND", 1, .022, .018, .03, .81)
    seat:SetSize(318, 31)
    seat:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * 22, -53)
    s.colour = box(h.top, "BORDER", 0, 1, 1, 1)
    s.colour:SetSize(3, 31)
    s.colour:SetPoint(dir == 1 and "LEFT" or "RIGHT", seat)
    s.icon = Hud.Icon(h.top, 26)
    s.icon:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * 26, -56)
    s.name = Stage.Text(h.top, dir == 1 and 60 or W - 60, 69, 18, C.white, dir == 1 and "LEFT" or "RIGHT")
    for k = 1, KINDS do s.st[k] = statusIcon(h, dir, k) end
    s.combo = CreateFrame("Frame", nil, h.top)
    s.combo:SetSize(205, 37)
    s.combo:SetPoint(dir == 1 and "TOPLEFT" or "TOPRIGHT", dir * 22, -115)
    local shade = Kit.Gradient(s.combo, "HORIZONTAL", { .045, .021, .016 }, i == 1 and .92 or 0, i == 1 and 0 or .92)
    shade:SetAllPoints()
    local edge = box(s.combo, "BORDER", 0, 1, .71, .19)
    edge:SetSize(3, 37)
    edge:SetPoint(dir == 1 and "LEFT" or "RIGHT")
    s.chain = Stage.Text(s.combo, dir == 1 and 12 or 193, 18, 22, GOLD, dir == 1 and "LEFT" or "RIGHT", 2)
    s.combo:Hide()
    s.chain:Hide()
    s.mask = 0
    return s
end

local function castBar(h)
    local b = CreateFrame("Frame", nil, h.frame)
    b:SetSize(CAST_W, CAST_H)
    b:SetFrameLevel(h.frame:GetFrameLevel() + 2)
    b.back = box(b, "BACKGROUND", 0, .025, .022, .032, .93)
    b.back:SetAllPoints()
    b.lines = {}
    for i = 1, 4 do b.lines[i] = box(b, "BORDER", 3, 1, 1, 1, 1) end
    local l = b.lines
    l[1]:SetPoint("TOPLEFT") l[1]:SetPoint("TOPRIGHT")
    l[2]:SetPoint("BOTTOMLEFT") l[2]:SetPoint("BOTTOMRIGHT")
    Addon.UIKit.Edges(l[1], l[2], l[3], l[4])
    b.fill = tex(b, "BORDER", 1)
    b.fill:SetPoint("TOPLEFT", 1, -1)
    b.fill:SetPoint("BOTTOMLEFT", 1, 1)
    b.spark = tex(b, "ARTWORK", 1, UI .. "glow-soft", "ADD")
    b.spark:SetSize(16, 36)
    b.spark:SetPoint("CENTER", b.fill, "RIGHT")
    b.tile = CreateFrame("Frame", nil, b)
    b.tile:SetSize(28, 28)
    b.tile:SetPoint("RIGHT", b, "LEFT", 2, 0)
    b.rim = box(b.tile, "BACKGROUND", 0, 1, 1, 1, 1)
    b.rim:SetAllPoints()
    b.icon = Hud.Icon(b.tile, 26)
    b.icon:SetPoint("CENTER")
    b.name = Stage.Text(b, 0, 0, 13, C.white, "CENTER", 1)
    b.name:ClearAllPoints()
    b.name:SetPoint("CENTER", 0, 0)
    b:Hide()
    b.drawn = -1
    return b
end

local function moveButton(h, i, act)
    local b = CreateFrame("Button", nil, h.pad)
    b:SetSize(MOVE, MOVE)
    b:SetPoint("TOPLEFT", h.pad, "TOPLEFT", W / 2 - (STEP * 5 - (STEP - MOVE)) / 2 + (i - 1) * STEP, -9)
    b.glow = tex(b, "BACKGROUND", -2, UI .. "glow-soft", "ADD")
    b.glow:SetPoint("TOPLEFT", -20, 20)
    b.glow:SetPoint("BOTTOMRIGHT", 20, -20)
    local c = JOBS[i].color
    b.glow:SetVertexColor(c[1], c[2], c[3])
    b.glow:SetAlpha(0)
    b.rim = box(b, "BACKGROUND", 0, 1, 1, 1, 1)
    b.rim:SetVertexColor(c[1], c[2], c[3])
    b.rim:SetAllPoints()
    b.gap = box(b, "BACKGROUND", 1, 0, 0, 0, 1)
    b.gap:SetPoint("TOPLEFT", 2, -2)
    b.gap:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon = Hud.Icon(b, MOVE - 6)
    b.icon:SetPoint("CENTER")
    b.dark = box(b, "OVERLAY", 1, .01, .01, .02, .74)
    b.dark:SetPoint("TOPLEFT", 3, -3)
    b.dark:SetPoint("TOPRIGHT", -3, -3)
    b.dark:SetHeight(1)
    b.dark:Hide()
    b.lit = tex(b, "OVERLAY", 2, nil, "ADD")
    b.lit:SetPoint("TOPLEFT", 3, -3)
    b.lit:SetPoint("BOTTOMRIGHT", -3, 3)
    b.lit:SetVertexColor(1, 1, 1)
    b.lit:SetAlpha(0)
    b.over = CreateFrame("Frame", nil, b)
    b.over:SetAllPoints()
    b.key = Stage.Text(b.over, 6, 11, 13, C.white, "LEFT", 1)
    b.left = Stage.Text(b.over, MOVE / 2, MOVE / 2 + 2, 22, C.white, "CENTER", 2)
    b.heightHint = box(b.over, "BACKGROUND", 0, 0, 0, 0, .84)
    b.heightHint:SetSize(15, 13)
    b.heightMark = Kit.Glyph(b.over, "fc:icon-chevron-up", 12, C.white, "OVERLAY")
    b.heightMark:SetPoint("CENTER", b.heightHint)
    b:SetScript("OnEnter", function(self)
        if self.move then Kit.Tip(self, Brawl.MoveName(self.move), Brawl.Describe(self.move), "ANCHOR_TOP") end
    end)
    b:SetScript("OnLeave", Addon.UIKit.DropTip)
    b:HookScript("OnHide", Addon.UIKit.DropTip)
    b:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then Addon.UIKit.DropTip(self) act.Press(i) end
    end)
    b.drawn, b.blaze, b.ready, b.no, b.shine, b.color = -1, 0, 0, 0, 0, c
    return b
end
local function padButton(h, x, w, spec, act)
    local b = CreateFrame("Button", nil, h.pad)
    b:SetSize(w, MOVE)
    b:SetPoint("TOPLEFT", h.pad, "TOPLEFT", x, -9)
    b.rim = box(b, "BACKGROUND", 0, 1, 1, 1, 1)
    b.rim:SetVertexColor(PADDING[1], PADDING[2], PADDING[3])
    b.rim:SetAllPoints()
    b.gap = box(b, "BACKGROUND", 1, .06, .052, .066, 1)
    b.gap:SetPoint("TOPLEFT", 1, -1)
    b.gap:SetPoint("BOTTOMRIGHT", -1, 1)
    if spec.name then
        b.title = Stage.Text(b, w / 2, MOVE - 11, 12, INK, "CENTER", 1)
        Stage.Fit(b.title, Addon.Tr(spec.name), 12, w - 4, 8)
    end
    if spec.glyph then
        b.icon = Kit.Glyph(b, spec.glyph, 22, C.white)
        b.icon:SetPoint("CENTER", 0, -3)
    elseif not spec.name then
        b.icon = Hud.Icon(b, w - 4)
        b.icon:SetHeight(MOVE - 4)
        b.icon:SetTexture("Interface\\Icons\\" .. spec.icon)
        b.icon:SetPoint("CENTER")
    end
    b.dark = box(b, "OVERLAY", 1, .01, .01, .02, .74)
    b.dark:SetPoint("TOPLEFT", 2, -2)
    b.dark:SetPoint("TOPRIGHT", -2, -2)
    b.dark:SetHeight(1)
    b.dark:Hide()
    b.lit = tex(b, "OVERLAY", 2, nil, "ADD")
    b.lit:SetPoint("TOPLEFT", 1, -1)
    b.lit:SetPoint("BOTTOMRIGHT", -1, 1)
    b.lit:SetAlpha(0)
    b.over = CreateFrame("Frame", nil, b)
    b.over:SetAllPoints()
    b.key = Stage.Text(b.over, spec.name and w / 2 or 5, spec.name and 17 or 10, spec.name and 15 or 11, spec.name and GOLD or C.white, spec.name and "CENTER" or "LEFT", 1)
    if spec.press then b.left = Stage.Text(b.over, w / 2, 17, 15, C.white, "CENTER", 2) end
    b:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        if spec.press then act.Press(spec.press) else act.Hold(spec.hold, true) end
    end)
    if spec.hold then
        b:SetScript("OnMouseUp", function() act.Hold(spec.hold, false) end)
        b:SetScript("OnHide", function() act.Hold(spec.hold, false) end)
    end
    b.drawn, b.blaze, b.ready, b.no, b.shine, b.color = -1, 0, 0, 0, 0, PADDING
    return b
end

local PAD = {
    { x = 104, w = 34, glyph = "fc:icon-chevron-left", hold = "left" },
    { x = 142, w = 34, glyph = "fc:icon-chevron-right", hold = "right" },
    { x = 675, w = 54, name = "Guard", hold = "guard" },
    { x = 733, w = 54, name = "Dodge", press = 6 },
    { x = 180, w = 49, name = "Jump", press = 7 },
    { x = 233, w = 49, name = "Duck", hold = "duck" },
    { x = 617, w = 54, name = "Jab", press = 8 },
}

function Hud.New(ui, act)
    local h = setmetatable({}, { __index = Hud })
    h.frame = CreateFrame("Frame", nil, ui)
    h.frame:SetAllPoints()
    h.top = CreateFrame("Frame", nil, h.frame)
    h.top:SetPoint("TOPLEFT")
    h.top:SetPoint("TOPRIGHT")
    h.top:SetHeight(118)
    h.sky = tex(h.top, "BACKGROUND", 0, MEDIA .. "st-fade")
    h.sky:SetAllPoints()
    h.sky:SetVertexColor(0, 0, 0, .90)
    h.disc = tex(h.top, "ARTWORK", 0, MEDIA .. "st-disc")
    h.disc:SetSize(150, 75)
    h.disc:SetPoint("CENTER", h.top, "TOPLEFT", W / 2, -38)
    h.clock = Stage.Text(h.top, W / 2, 38, 30, GOLD, "CENTER")
    h.pips = {}
    for i = 1, 4 do
        local p = CreateFrame("Frame", nil, h.top)
        p:SetSize(14, 14)
        p:SetPoint("CENTER", h.top, "TOPLEFT", W / 2 + ({ -44, -24, 24, 44 })[i], -86)
        p.back = box(p, "BACKGROUND", 0, .03, .03, .04, .9)
        p.back:SetAllPoints()
        Kit.Edge(p, GOLD, .75)
        p.on = box(p, "ARTWORK", 0, 1, .80, .34, 1)
        p.on:SetPoint("TOPLEFT", 3, -3)
        p.on:SetPoint("BOTTOMRIGHT", -3, 3)
        p.on:Hide()
        h.pips[i] = p
    end
    h.sides = { side(h, 1), side(h, 2) }
    h.casts = { castBar(h), castBar(h) }
    h.pad = CreateFrame("Frame", nil, h.frame)
    h.pad:SetPoint("BOTTOMLEFT")
    h.pad:SetPoint("BOTTOMRIGHT")
    h.pad:SetHeight(72)
    h.plate = box(h.pad, "BACKGROUND", -4, .020, .017, .026, .90)
    h.plate:SetAllPoints()
    h.rule = box(h.pad, "BACKGROUND", -3, 1, .81, .39, .38)
    h.rule:SetPoint("TOPLEFT")
    h.rule:SetPoint("TOPRIGHT")
    h.rule:SetHeight(1)
    h.moves, h.keys = {}, {}
    for i = 1, 5 do h.moves[i] = moveButton(h, i, act) end
    for i, spec in ipairs(PAD) do h.keys[i] = padButton(h, spec.x, spec.w, spec, act) end
    h.keys[5].left:Hide()
    h.keys[7].left:Hide()
    h.note = Stage.Text(h.pad, 12, 26, 14, INK, "LEFT", 1)
    h.more = Stage.Text(h.pad, 12, 46, 13, GOLD, "LEFT", 1)
    h.delay = Stage.Text(h.pad, W - 12, 36, 14, INK, "RIGHT", 1)
    h.wait = Stage.Text(h.frame, W / 2, 128, 17, GOLD, "CENTER")
    h.drill = Kit.Button(h.pad, "Target dummy", 96, 38, function() act.Drill(true) end)
    h.drill:SetPoint("LEFT", 6, 0)
    h.drill:HookScript("OnEnter", function(self)
        Kit.Tip(self, "Practice", "Switch between a dummy, a guarding opponent and a sparring partner.", "ANCHOR_TOP")
    end)
    h.drill:HookScript("OnLeave", Addon.UIKit.DropTip)
    h.drill:HookScript("OnHide", Addon.UIKit.DropTip)
    h.reset = Kit.Button(h.pad, "Reset", 96, 38, function() act.Drill(false) end)
    h.reset:SetPoint("RIGHT", -6, 0)
    h.mode = Stage.Text(h.top, W / 2, 25, 13, GOLD, "CENTER", 2)
    Stage.Fit(h.mode, Addon.Tr("Practice"), 13, 98, 9)
    h.review = Kit.Button(h.top, "Replay", 92, 24, act.Replay)
    h.review:SetPoint("TOP", 0, -37)
    h.track = box(h.top, "ARTWORK", 0, .03, .03, .06, .82)
    h.track:SetSize(154, 5)
    h.track:SetPoint("TOP", 0, -76)
    h.sequence = Stage.Text(h.top, W / 2, 95, 14, INK, "CENTER", 1)
    h.sequence:Hide()
    h.playhead = box(h.top, "ARTWORK", 1, 1, .80, .32)
    h.playhead:SetPoint("LEFT", h.track)
    h.playhead:SetSize(1, 3)
    h.track:Hide()
    h.playhead:Hide()
    h.tip = Stage.Text(h.top, W / 2, 91, 13, INK, "CENTER", 1)
    h.casts[1].t, h.casts[2].t = 0, 0
    h.pulse = 0
    return h
end

function Hud:Keys(labels)
    self.letters = labels
    for i = 1, 5 do Stage.Fit(self.moves[i].key, labels[i] or "", 13, 40, 9) end
    Stage.Fit(self.keys[1].key, labels.left or "", 11, 40, 8)
    Stage.Fit(self.keys[2].key, labels.right or "", 11, 40, 8)
    Stage.Fit(self.keys[3].key, labels.guard or "", 15, 48, 8)
    Stage.Fit(self.keys[4].key, labels.dodge or "", 15, 48, 8)
    Stage.Fit(self.keys[5].key, labels[7] or "", 15, 44, 8)
    Stage.Fit(self.keys[6].key, labels.duck or "", 15, 44, 8)
    Stage.Fit(self.keys[7].key, labels[8] or "", 15, 48, 8)
    Stage.Fit(self.tip, Addon.Tr("Jab") .. "  |cffffce63" .. (labels[8] or "") .. "|r   +   " .. Addon.Tr("Quick hit") .. "  |cffffce63" .. (labels[1] or "") .. "|r", 13, 280, 9)
end

local function first(cls, field)
    for s = 1, 5 do if cls[s][field] then return cls[s] end end
end
local function firstSlow(cls)
    for s = 1, 5 do if cls[s].tSlow > 0 then return cls[s] end end
end
local function firstKind(cls, kind)
    for s = 1, 5 do if cls[s].kind == kind then return cls[s] end end
end

function Hud:Open(link, names)
    self.training, self.playing, self.available = nil, nil, nil
    self.review:SetShown(link.practice ~= nil)
    self.sequence:Hide()
    self.track:Hide()
    self.playhead:Hide()
    for _, widget in ipairs({self.drill, self.reset, self.tip, self.mode}) do widget:SetShown(link.practice ~= nil) end
    for _, widget in ipairs({self.note, self.more, self.delay, self.clock}) do widget:SetShown(not link.practice) end
    for _, pip in ipairs(self.pips) do pip:SetShown(not link.practice) end
    local v = link.view
    for i = 1, 2 do
        local p = i == 1 and link.me or link.foe
        local s, cls, foe = self.sides[i], CLASSES[v[p].cls], CLASSES[v[3 - p].cls]
        local r, g, b = classRGB(cls.key)
        s.bar.fill:SetVertexColor(r, g, b)
        s.colour:SetColorTexture(r, g, b)
        self.pips[i * 2 - 1].on:SetColorTexture(r, g, b)
        self.pips[i * 2].on:SetColorTexture(r, g, b)
        local pc = POWER[cls.power]
        s.res.fill:SetVertexColor(pc[1], pc[2], pc[3])
        Hud.ClassIcon(s.icon, cls.key)
        Stage.Fit(s.name, "|cff" .. Hud.ClassHex(cls.key) .. names[i] .. "|r", 18, 174, 9)
        local from = { first(foe, "dot"), firstSlow(foe), false, first(cls, "mend"), firstKind(cls, "ward"), firstKind(cls, "veil") }
        for k = 1, KINDS do
            local m = from[k]
            if m then s.st[k].icon:SetTexture(Brawl.MoveIcon(m)) end
            s.st[k].move, s.st[k].till = m or nil, 0
        end
        s.cls = cls
        s.life = nil
    end
    local mine = CLASSES[v[link.me].cls]
    for i = 1, 5 do
        local b, m = self.moves[i], mine[i]
        b.move = m
        b.icon:SetTexture(Brawl.MoveIcon(m))
        b.heightMark:SetShown(m.height ~= nil)
        b.heightHint:SetShown(m.height ~= nil)
        if m.height then
            local high = m.height > 150
            b.heightHint:ClearAllPoints()
            b.heightHint:SetPoint(high and "TOPRIGHT" or "BOTTOMRIGHT", -3, high and -3 or 3)
            Kit.SetGlyph(b.heightMark, high and "fc:icon-chevron-up" or "fc:icon-chevron-down")
        end
        self.moves[i].cd, self.moves[i].tint, self.moves[i].num = nil, nil, nil
        self.moves[i].left:SetText("")
    end
    self.casts[1]:Hide()
    self.casts[2]:Hide()
    self.casts[1].key, self.casts[2].key = nil, nil
    self.second, self.waiting, self.sent = nil, nil, nil
    self.delay:SetText("")
    self.wait:SetText("")
    self:Fresh()
    self.pad:Show()
    self:Score(0, 0)
end
function Hud:Fresh()
    self.keys[5].preview, self.keys[7].preview = nil, nil
    for i = 1, 2 do
        local b = self.sides[i].bar
        b.at, b.behind, b.goal = 0, 0, 1
        self.sides[i].life, self.sides[i].last = nil, nil
        self.sides[i].combo:Hide()
        self.sides[i].chain:Hide()
        drawLife(b)
    end
end
function Hud:Score(mine, theirs)
    local p = self.pips
    p[2].on:SetShown(mine >= 1)
    p[1].on:SetShown(mine >= 2)
    p[3].on:SetShown(theirs >= 1)
    p[4].on:SetShown(theirs >= 2)
end
function Hud:Note(a, b)
    Stage.Fit(self.note, a or "", 14, 86, 9)
    Stage.Fit(self.more, b or "", 13, 86, 9)
    self.note:ClearAllPoints()
    self.note:SetPoint("LEFT", self.pad, "TOPLEFT", 12, b and -27 or -36)
end
function Hud:Tap(i, takes, preview)
    local b = i <= 5 and self.moves[i] or self.keys[i == 7 and 5 or i == 8 and 7 or 4]
    if preview then b.preview = preview end
    if takes then b.blaze = 1 return end
    b.no = 1
    b.left:SetTone(HOT)
    b.rim:SetVertexColor(HOT[1], HOT[2], HOT[3])
    b.rim:SetAlpha(1)
end
function Hud:Holding(name, on)
    local b = self.keys[name == "left" and 1 or name == "right" and 2 or name == "duck" and 6 or 3]
    if b.down == on then return end
    b.down = on
    b.lit:SetAlpha(on and .30 or 0)
end

local function place(s)
    local x = 60
    for k = 1, KINDS do
        local o = s.st[k]
        if o:IsShown() then
            o:ClearAllPoints()
            o:SetPoint(s.dir == 1 and "TOPLEFT" or "TOPRIGHT", s.dir * x, -86)
            x = x + 28
        end
    end
end
local function status(s, f, t)
    local changed = false
    for k = 1, KINDS do
        local o = s.st[k]
        local till = 0
        if k == 1 then if f.dotL > 0 then till = f.dotN + (f.dotL - 1) * f.dotE end
        elseif k == 2 then till = f.slow
        elseif k == 3 then till = f.lockT
        elseif k == 4 then if f.hotL > 0 then till = f.hotN + (f.hotL - 1) * f.hotE end
        elseif k == 5 then if f.ward > 0 then till = f.wardT end
        else till = f.veil end
        local on = till > t and (o.move ~= nil or k == 3)
        if on ~= o.on then
            o.on = on
            o:SetShown(on)
            changed = true
            if on then o.till = 0 end
        end
        if on then
            if till ~= o.till then
                if till > o.till then o.len = max(1, till - t) end
                o.till = till
                if k == 3 then
                    o.icon:SetTexture(Brawl.MoveIcon(s.cls[max(1, min(5, f.lockS))]))
                    o.icon:SetVertexColor(.55, .55, .62)
                end
            end
            local px = floor(22 * (1 - (till - t) / o.len) + .5)
            if px ~= o.px then
                o.px = px
                o.dark:SetHeight(max(1, px))
                o.dark:SetShown(px > 0)
            end
        end
    end
    if changed then place(s) end
end

local function cast(h, i, link, f, p, now, dt)
    local b = h.casts[i]
    local slot, start, till
    if f.act == Sim.WIND and f.slot >= 1 and f.slot <= 5 then slot, start, till = f.slot, f.t0, f.t1
    elseif p == link.me then
        slot, start = link:Coming()
        if slot then till = start + Sim.Wind(link.view, CLASSES[f.cls][slot]) end
    end
    if not slot then
        if b.key then
            b.key = nil
            b.out = b.share and b.share > .9 and .18 or .08
            if b.out == .18 then
                local c = b.color
                b.fill:SetWidth(CAST_W - 2)
                b.fill:SetVertexColor(c[1], c[2], c[3], 1)
                b.spark:Hide()
            end
        end
        if b.out then
            b.out = b.out - dt
            if b.out <= 0 then
                b.out = nil
                b:Hide()
            else b:SetAlpha(min(1, b.out / .12)) end
        end
        return
    end
    b.up = true
    if b.key ~= slot or p ~= link.me and start >= b.till then
        b.key, b.out, b.share = slot, nil, 0
        b.from, b.till = p == link.me and min(now, start) or start, till
        local m = CLASSES[f.cls][slot]
        local c = JOBS[slot].color
        b.color = c
        b.icon:SetTexture(Brawl.MoveIcon(m))
        Stage.Fit(b.name, Brawl.MoveName(m), 13, CAST_W - 14, 9)
        b.fill:SetVertexColor(c[1] * .74, c[2] * .74, c[3] * .74, 1)
        b.rim:SetVertexColor(c[1], c[2], c[3])
        for k = 1, 4 do b.lines[k]:SetVertexColor(c[1], c[2], c[3]) end
        b.spark:SetVertexColor(c[1], c[2], c[3])
        b.spark:Show()
        b:SetAlpha(1)
        b:Show()
    end
    if till ~= b.till then
        b.till = till
        if b.share < .98 then b.from = (now - b.share * till) / (1 - b.share) end
    end
    local share = max(b.share, min(1, (now - b.from) / max(1, till - b.from)))
    b.share = share
    local w = floor((CAST_W - 2) * share * 2 + .5) / 2
    if w ~= b.drawn then
        b.drawn = w
        b.fill:SetWidth(max(.5, w))
    end
end
local function hang(h, b, x, y)
    x, y = floor(x * 2 + .5) / 2, max(134, y)
    if x == b.x and y == b.y then return end
    b.x, b.y = x, y
    b:ClearAllPoints()
    b:SetPoint("CENTER", h.frame, "TOPLEFT", x, -y)
end
local GAP = CAST_W + 34
local function spread(h)
    local a, b = h.casts[1], h.casts[2]
    if not (a.up or a.out) and not (b.up or b.out) then return end
    local ax, ay = Scene.Head(1)
    local bx, by = Scene.Head(2)
    local least, most = CAST_W / 2 + 34, W - CAST_W / 2 - 8
    ax, bx = max(least, min(most, ax + 13)), max(least, min(most, bx + 13))
    ay, by = floor(ay - 21.5), floor(by - 21.5)
    if (a.up or a.out) and (b.up or b.out) and abs(ax - bx) < GAP then
        local mid = max(least + GAP / 2, min(most - GAP / 2, (ax + bx) / 2))
        local s = ax <= bx and 1 or -1
        ax, bx = mid - s * GAP / 2, mid + s * GAP / 2
    end
    if a.up or a.out then hang(h, a, ax, ay) end
    if b.up or b.out then hang(h, b, bx, by) end
    a.up, b.up = nil, nil
end

local function cooling(b, size, left, len, least, on)
    local share = max(least, left > 0 and min(1, left / max(1, len)) or 0)
    local px = floor(size * share + .5)
    if px ~= b.drawn then
        b.drawn = px
        b.dark:SetHeight(max(1, px))
        b.dark:SetShown(px > 0)
    end
    local secs = left > 0 and floor((left + TPS - 1) / TPS) or nil
    if secs ~= b.num then
        if on and b.num and not secs and least == 0 then b.ready = 1 end
        b.num = secs
        b.left:SetText(secs and NUM[min(99, secs)] or "")
    end
end
local function shine(b, dt)
    local a = 0
    if b.blaze > 0 then
        b.blaze = max(0, b.blaze - dt * 6)
        a = b.blaze * .45
    end
    if b.ready > 0 then
        b.ready = max(0, b.ready - dt * 3)
        a = max(a, b.ready * .55)
        if b.glow and not b.hot then b.glow:SetAlpha(b.ready * .8) end
    end
    if a ~= b.shine then
        b.shine = a
        b.lit:SetAlpha(a)
    end
    if b.no > 0 then
        b.no = max(0, b.no - dt * 4)
        if b.no == 0 then
            b.left:SetTone(C.white)
            b.rim:SetVertexColor(b.color[1], b.color[2], b.color[3])
            b.tint = nil
        end
    end
end

local function buttons(h, link, f, t, dt)
    local view = link.view
    local cls = CLASSES[f.cls]
    local on = view.phase == Sim.FIGHT
    t = t + link.lead
    for i = 1, 5 do
        local b, m = h.moves[i], cls[i]
        local locked = f.lockS == i and f.lockT > t
        local left = on and max(f[i] - t, locked and f.lockT - t or 0) or 0
        local empty = i == 5 and f.fin < Sim.FULL
        cooling(b, MOVE - 6, left, locked and max(Sim.LOCK, m.tCd) or m.tCd, empty and 1 - f.fin / Sim.FULL or 0, on)
        shine(b, dt)
        local tint = locked and 3 or f.res < m.uCost and 2 or (left > 0 or empty) and 1 or 0
        if tint ~= b.tint and b.no == 0 then
            b.tint = tint
            if tint == 3 then b.icon:SetVertexColor(1, .35, .30) elseif tint == 2 then b.icon:SetVertexColor(.42, .46, .95) elseif tint == 1 then b.icon:SetVertexColor(.72, .72, .74) else b.icon:SetVertexColor(1, 1, 1) end
            b.rim:SetAlpha(tint == 0 and 1 or .34)
        end
    end
    local quick = h.moves[1]
    local linkHit = on and f.cancel > view.tick and (f.act == Sim.FREE or f.slot == 8 and f.act == Sim.REST) and Sim.Ready(view, f, 1, t)
    if quick.linkHit ~= linkHit then
        quick.linkHit = linkHit
        quick.glow:SetVertexColor(1, .77, .22)
        quick.glow:SetAlpha(linkHit and .93 or 0)
    end
    local fin = h.moves[5]
    local full = f.fin >= Sim.FULL and view.phase == Sim.FIGHT
    if full or fin.hot then
        fin.hot = full
        fin.glow:SetAlpha(full and (Games.Motion() and .62 + .30 * sin(h.pulse * 6) or .72) or 0)
    end
    for i = 6, 8 do
        local d = h.keys[i == 6 and 4 or i == 7 and 5 or 7]
        local cd = i == 6 and Sim.ROLL_CD or i == 7 and Sim.JUMP_CD or cls[8].tCd
        if d.preview and (view.tick >= d.preview or not on) then d.preview = nil end
        local untilTick = d.preview and d.preview + cd or f[i]
        local nextTick = i >= 7 and max(t, view.tick + 1) or t
        cooling(d, MOVE - 4, on and max(0, untilTick - nextTick) or 0, cd, 0, on)
        d.key:SetShown(i >= 7 or not d.num)
        shine(d, dt)
    end
    local guard = h.keys[3]
    local hurt = f.broken == 1
    if guard.broken ~= hurt then
        guard.broken = hurt
        guard.key:SetTone(hurt and HOT or GOLD)
        guard.title:SetTone(hurt and HOT or INK)
    end
end

function Hud:Update(link, dt, frac)
    local v = link.view
    local t = v.tick
    local now = link.clock + frac
    self.pulse = self.pulse + dt
    for i = 1, 2 do
        local p = i == 1 and link.me or link.foe
        local f, s = v[p], self.sides[i]
        local age = t - f.landed
        if f.streak > 1 and age < 42 then
            if s.last ~= f.landed or s.damage ~= f.chainDmg then
                s.last, s.damage = f.landed, f.chainDmg
                Stage.Fit(s.chain, Addon.Tr("%d hits"):format(f.streak) .. "  |cfffff4d9" .. f.chainDmg .. "|r", 22, 185, 13)
                s.combo:Show()
                s.chain:Show()
                if Games.Motion() then Games.Pop(s.chain, 1.18, .16) end
            end
            s.combo:SetAlpha(min(1, (42 - age) / 10))
        elseif s.last then s.chain:Hide() s.combo:Hide() s.last = nil end
        local hp = max(0, f.hp)
        if hp ~= s.life then
            if s.life and hp < s.life then s.bar.hold = .26 end
            s.life = hp
            s.bar.goal = hp / f.max
            s.bar.life:SetText(Games.Commas(hp))
        end
        stepLife(s.bar, dt)
        drawSlim(s.res, f.res)
        drawSlim(s.fin, f.fin)
        drawSlim(s.guard, f.guard)
        local state = f.broken == 1 and (f.held == Sim.GUARD and 0 or -1) or f.guard < 300 and 1 or 2
        if s.defence ~= state then
            s.defence = state
            if state == 2 then s.guard.fill:SetVertexColor(.32, .9, .92)
            else s.guard.fill:SetVertexColor(1, .38, .20) end
            local text = state == 0 and (p == link.me and "Release guard" or "Guard broken") or state == -1 and "Recovering" or "Guard"
            Stage.Fit(s.label, Addon.Tr(text), 11, 94, 9)
            s.label:SetTone(state <= 0 and HOT or INK)
        end
        local full = f.fin >= Sim.FULL
        if full or s.hot then
            s.hot = full
            s.fin.glow:SetAlpha(full and (Games.Motion() and .60 + .35 * sin(self.pulse * 6) or .72) or 0)
        end
        local low = hp > 0 and hp * 4 <= f.max
        if low ~= s.low then
            s.low = low
            if low then s.bar.trim:SetVertexColor(1, .30, .18) else s.bar.trim:SetVertexColor(1, .81, .42) end
        end
        status(s, f, t)
        cast(self, i, link, f, p, now, dt)
    end
    spread(self)
    buttons(self, link, v[link.me], t, dt)
    if link.practice and link.practice ~= self.training then
        self.training = link.practice
        self.drill:SetLabel(link.practice == 1 and "Target dummy" or link.practice == 2 and "Guard" or "Sparring")
        Stage.Fit(self.drill.label, Addon.Tr(link.practice == 1 and "Target dummy" or link.practice == 2 and "Guard" or "Sparring"), 13, 86, 9)
        Stage.Fit(self.reset.label, Addon.Tr("Reset"), 13, 86, 9)
    end
    if link.practice then
        local running = link.review ~= nil
        local ready = running or t - link.film.first >= 8
        if ready ~= self.available then
            self.available = ready
            self.review:SetEnabled(ready)
        end
        if running ~= self.playing then
            self.playing = running
            self.review:SetLabel(running and "Stop" or "Replay")
            Stage.Fit(self.review.label, Addon.Tr(running and "Stop" or "Replay"), 13, 80, 9)
            Stage.Fit(self.mode, running and (Addon.Tr("Replay") .. "  50%") or Addon.Tr("Practice"), 13, 98, 9)
            self.track:SetShown(running)
            self.playhead:SetShown(running)
            self.tip:SetShown(not running)
            self.sequence:SetShown(running)
            self.sequence:SetText("")
            self.keyAt = nil
        end
        if running then
            self.playhead:SetWidth(max(1, 154 * (t - link.review) / (link.g.tick - link.review)))
            if link.keyAt and self.keyAt ~= link.keyAt then
                self.keyAt = link.keyAt
                local names = self.letters
                local text = "|cffffce63" .. (names[link.k4 == 6 and "dodge" or link.k4] or "") .. "|r"
                for i = 3, 1, -1 do
                    local key = i == 3 and link.k3 or i == 2 and link.k2 or link.k1
                    if not key then break end
                    text = (names[key == 6 and "dodge" or key] or "") .. "    " .. text
                end
                Stage.Fit(self.sequence, text, 14, 242, 9)
            end
        end
    end
    local sec = Sim.Clock(v)
    if sec ~= self.second then
        self.second = sec
        self.clock:SetText(NUM[sec] or "")
        self.clock:SetTone(sec <= 10 and HOT or GOLD)
        if sec <= 10 and v.phase == Sim.FIGHT then
            Games.Pop(self.clock, 1.3, .2)
            if self.onSecond then self.onSecond(sec) end
        end
    end
    if not link.solo then
        local real = link:Delay()
        local ms = real and floor(real * 100 + .5) * 10
        if ms and ms ~= self.sent then
            self.sent = ms
            Stage.Fit(self.delay, Addon.Tr("Delay %d ms"):format(ms), 13, 92, 9)
            self.delay:SetTone(ms <= 180 and INK or ms <= 320 and GOLD or HOT)
        end
        local quiet = link.quiet and not link.done or false
        if quiet ~= self.waiting then
            self.waiting = quiet
            self.wait:SetText(quiet and self.waitText or "")
        end
    end
end
function Hud:Settle(dt)
    for i = 1, 2 do stepLife(self.sides[i].bar, dt) end
end
function Hud:Rest()
    for i = 1, 2 do
        local s = self.sides[i]
        s.fin.glow:SetAlpha(0)
        s.chain:Hide()
        for k = 1, KINDS do
            s.st[k].on = false
            s.st[k]:Hide()
        end
        self.casts[i]:Hide()
        self.casts[i].key, self.casts[i].out = nil, nil
    end
    self.wait:SetText("")
end
