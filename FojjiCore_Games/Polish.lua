local Games = FojjiCoreNS and FojjiCoreNS.Games
if not Games then return end

-- Motion used to communicate a rule (moving targets, timers, etc.) stays intact.
local fields = {}
function Games.Motion()
    return not (FojjiCoreDB and FojjiCoreDB.gamesReduceMotion)
end
function Games.WatchMotion(field)
    fields[#fields + 1] = field
end
function Games.ReduceMotion(on)
    FojjiCoreDB.gamesReduceMotion = on and true or false
    for _, layer in ipairs(fields) do
        if on then layer._stop() elseif layer:IsVisible() then layer._start() end
    end
end

-- The landing ring and four highlights belong to the surface that drew them.
-- No timer or frame driver. Reuse the same regions on consecutive moves.
local palette = {
    gold = {1, .78, .34}, mint = {.47, 1, .79}, sky = {.45, .81, 1},
    fire = {1, .5, .21}, violet = {.8, .64, 1}, ivory = {1, .91, .75},
}
local X, Y = {-.42, .34, -.29, .45}, {.23, .38, -.36, -.13}
local function piece(parent, ring, slot)
    local t = parent:CreateTexture(nil, "OVERLAY", nil, 6)
    t:SetTexture(Games.Media .. (ring and "arc-pulse" or "arc-spark"), nil, nil, "TRILINEAR")
    t:SetBlendMode("ADD")
    t:SetAlpha(0)
    local a = t:CreateAnimationGroup()
    local fade = a:CreateAnimation("Alpha")
    local scale = a:CreateAnimation("Scale")
    local length = ring and .26 or .29 + slot * .037
    fade:SetFromAlpha(ring and .54 or .94)
    fade:SetToAlpha(0)
    fade:SetDuration(length)
    scale:SetDuration(length)
    local start, finish = ring and .62 or 1, ring and 1.14 or .12
    if scale.SetScaleFrom then
        scale:SetScaleFrom(start, start)
        scale:SetScaleTo(finish, finish)
    else
        scale:SetScale(finish / start, finish / start)
    end
    if scale.SetSmoothing then scale:SetSmoothing("OUT") end
    if not ring then
        local drift = a:CreateAnimation("Translation")
        drift:SetOffset(X[slot] * 19, Y[slot] * 16 + 7)
        drift:SetDuration(length)
        if drift.SetSmoothing then drift:SetSmoothing("OUT") end
    end
    t.playback = a
    return t
end
local function stop(t)
    if t.playback:IsPlaying() then t.playback:Stop() end
end
local function hide(f)
    local fx = f.fcLanding
    stop(fx.ring)
    for i = 1, #fx do stop(fx[i]) end
end
local function show(t, target, rgb, size, x, y, height)
    stop(t)
    t:ClearAllPoints()
    t:SetPoint("CENTER", target, "CENTER", x, y)
    t:SetSize(size, height or size)
    t:SetVertexColor(rgb[1], rgb[2], rgb[3])
    t.playback:Play()
end
function Games.Glint(target, tint, size, sparks, impact)
    if not (Games.Motion() and target and target.GetParent and target:IsVisible()) then return end
    local parent = target:GetParent()
    if not (parent and parent.CreateTexture and parent.HookScript) then return end
    local fx = parent.fcLanding
    if not fx then
        fx = { ring = piece(parent, true) }
        parent.fcLanding = fx
        parent:HookScript("OnHide", hide)
    end
    local c = palette[tint] or palette.gold
    size = size or 44
    -- Numbers stay readable. Light underneath a score, a low impact ripple
    -- on the board for pieces landing, and a round halo on other targets.
    local score = target.GetObjectType and target:GetObjectType() == "FontString"
    if fx.score ~= score then
        fx.score = score
        fx.ring:SetTexture(Games.Media .. (score and "arc-sheen" or "arc-pulse"), nil, nil, "TRILINEAR")
    end
    if score then
        show(fx.ring, target, c, size * 1.42, 0, -math.min(15, (target:GetHeight() or 16) * .45), 11)
    elseif impact then
        show(fx.ring, target, c, size * 1.28, 0, -size * .26, size * .56)
    else
        show(fx.ring, target, c, size, 0, 0)
    end
    if not sparks and fx[1] then
        for i = 1, 4 do stop(fx[i]) end
    elseif sparks then
        for i = 1, 4 do
            if not fx[i] then fx[i] = piece(parent, false, i) end
            show(fx[i], target, c, size * (i % 2 == 0 and .38 or .28), X[i] * size, Y[i] * size)
        end
    end
end
