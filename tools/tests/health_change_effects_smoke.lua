-- health_change_effects_smoke.lua <root> <flavor>
-- Health change styles (MSUF_UF_Elements_LossFx.lua) on the real single and
-- group health drivers, with strict secrets: the style resolver and its legacy
-- fallback, every loss, heal and edge style, switching between any two styles
-- (nothing of the old style may stay bound or running), hit collection on one
-- copy and one copy per hit in the Player pool, opacity, the menu preview and
-- no secret misuse or allocation in the write path.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "client flavor required")

local World = dofile(root .. "/tools/tests/health_tick_world.lua")
-- StatusBar:SetValue takes an interpolation on every client
-- (SimpleStatusBarAPIDocumentation.lua); the shared world leaves the enum unset.
local power
local function AddInterpolation(_, env)
    if not power then
        local exists = env.UnitExists
        env.UnitExists = function(unit) return unit == "focus" or unit == "targettarget" or unit == "pet" or exists(unit) end
        power = 100
    end
    -- A text with the current value reads the plain value, every other bar the percentage.
    env.UnitPowerPercent = function(_, _, _, curve) return curve and power or power / 100 end
    env.UnitPower = function() return power end
    env.UnitPowerMax = function() return 100 end
    env.UnitPowerType = function() return 0, "MANA" end
    if rawget(env.Enum, "StatusBarInterpolation") == nil then
        rawset(env.Enum, "StatusBarInterpolation", { Immediate = 0, ExponentialEaseOut = 1 })
    end
end
local world = World.New(root, flavor, { beforeFile = AddInterpolation })
local UF, GF, env = world.UF, world.GF, world.env
local Common = world.core.UFBarTextCommon
local SMOOTH = assert(Common.SMOOTH_INTERP, flavor .. ": smooth interpolation missing")

local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, flavor .. ": " .. message)
end

-- Record the interpolation of every native value write; GetInterpolatedValue
-- (SimpleStatusBarAPIDocumentation.lua) answers a test-controlled shown value.
local Methods = world.h.widgets.Methods
local lastInterp = setmetatable({}, { __mode = "k" })
local nativeSetValue = Methods.SetValue
Methods.SetValue = function(self, value, interpolation)
    lastInterp[self] = interpolation or false
    self._testShown = nil
    return nativeSetValue(self, value, interpolation)
end
Methods.GetInterpolatedValue = function(self)
    if self._testShown ~= nil then return self._testShown end
    return self:GetValue()
end

local function Finish(group, label)
    Check(group and group:IsPlaying(), (label or "?") .. ": expected a running animation")
    group:Finish()
    local finished = group:GetScript("OnFinished")
    if finished then finished(group) end
end
local function HasMask(texture, mask)
    for _, m in ipairs(texture.masks or {}) do if m == mask then return true end end
    return false
end
-- A WHITE mask must clamp to black, or it hides nothing outside its rect
-- (MaskTexture:SetTexture wrap arguments, SimpleMaskTextureAPIDocumentation.lua).
local nativeSetTexture = Methods.SetTexture
Methods.SetTexture = function(self, texture, wrapH, wrapV, ...)
    self.wrapH, self.wrapV = wrapH, wrapV
    return nativeSetTexture(self, texture, wrapH, wrapV, ...)
end
local function ClampsToBlack(mask)
    return mask.wrapH == "CLAMPTOBLACKADDITIVE" and mask.wrapV == "CLAMPTOBLACKADDITIVE"
end
local function PointsAt(region, relative)
    for _, point in ipairs(region.points or {}) do
        if point[2] == relative or point.relativeTo == relative then return true end
    end
    return false
end

local db = UF.Config.GetDB()
local target, raid = db.target, GF.GetConf("raid")
local function Configure(conf, loss, gain, edge)
    conf.smoothFill, conf.chunkedFill, conf.emberFill, conf.healFlash = nil, nil, nil, nil
    conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle = loss, gain, edge
end
local function Apply()
    UF.Config.Refresh()
    GF.InvalidateCompiledSpecs("raid")
    assert(UF.ApplySpec(world.single, UF.Config.GetSpec("target"), "MSUF_APPLY", true))
    assert(UF.ApplySpec(world.group, GF.CompileSpec("raid", world.group, "raid1"), "MSUF_APPLY", true))
end
local function Tick(frame, unit, fraction)
    world.S.pct = fraction
    world:Fire(frame, unit, "UNIT_HEALTH")
end

-- The resolver: new keys first, the legacy fill switches as fallback.
local resolve = assert(Common.ResolveHealthChange, "health change resolver missing")
local function Resolved(conf)
    local h = resolve(conf, {})
    return h.lossStyle, h.gainStyle, h.edgeStyle, h
end
Check(Resolved({}) == "instant", "an empty profile is not instant")
Check(Resolved({ smoothFill = true }) == "smooth", "legacy smooth fill lost")
Check(Resolved({ chunkedFill = true, smoothFill = true }) == "chunked", "legacy chunked fill lost")
Check(Resolved({ emberFill = true, chunkedFill = true }) == "ember", "legacy ember fill lost")
local _, legacyGain = Resolved({ healFlash = true })
Check(legacyGain == "glow", "legacy heal highlight lost")
local loss, gain, edge, h = Resolved({ healthLossStyle = "sparks", healthGainStyle = "sweep", healthEdgeStyle = "splash", chunkedFill = false })
Check(loss == "sparks" and gain == "sweep" and edge == "splash", "the new style keys lost")
Check(h.chunked == true and h.smooth == false and h.stepped == true, "sparks does not compile as a trail style")
loss, gain, edge = Resolved({ healthLossStyle = "bogus", healthGainStyle = "bogus", healthEdgeStyle = "bogus", smoothFill = true })
Check(loss == "smooth" and gain == "none" and edge == "none", "an unknown style did not fall back")
local _, _, _, plain = Resolved({ healthLossStyle = "smooth" })
Check(plain.smooth == true and plain.chunked == false and plain.stepped == false, "plain smooth gained a step or trail")

-- The parts a bar has bound must match its style exactly.
local function Parts(frame)
    local bar, trail = frame.hpBar, frame.healthLossTrail
    return bar, trail, frame.healthGainFlash, frame.healthGhostBar, frame.healthEdgeFx
end
local function CheckIdle(frame, label)
    local bar, trail, gainBar, ghost, edgeHost = Parts(frame)
    Check(not trail:IsShown() and not trail._msufLossAnimating, label .. ": a loss copy stayed active")
    for _, group in ipairs(trail._msufFxGroups or {}) do Check(not group:IsPlaying(), label .. ": a loss group kept running") end
    if trail._msufEmberHold then
        Check(not trail._msufEmberHold:IsPlaying() and not trail._msufEmberFade:IsPlaying(), label .. ": a slide kept running")
    end
    Check(not (gainBar and gainBar:IsShown()), label .. ": the heal part stayed visible")
    Check(not (edgeHost and edgeHost:IsShown()), label .. ": the edge part stayed visible")
    if not bar._msufGhostBar then Check(not (ghost and ghost:IsShown()), label .. ": the heal preview stayed visible") end
    Check(not (trail._msufFxChunk and trail._msufFxChunk:IsShown()), label .. ": a falling piece stayed visible")
end

local LOSS_STYLES = { "instant", "smooth", "chunked", "smoothtrail", "slide", "ember", "liquid", "drop", "flash", "sparks" }
local GLIDES = { smooth = true, smoothtrail = true, ember = true, liquid = true }
local TRAILS = { chunked = true, smoothtrail = true, slide = true, ember = true, liquid = true, drop = true, flash = true,
    sparks = true }

local function ExpectBinding(frame, lossStyle, gainStyle, edgeStyle, label)
    local bar, trail = Parts(frame)
    local needsWriter = (TRAILS[lossStyle] and lossStyle ~= "chunked") or gainStyle ~= "none" or edgeStyle ~= "none"
    Check((bar.SetValue == Common.LossFxSetValue) == (needsWriter == true), label .. ": wrong value writer")
    local glide = GLIDES[lossStyle] or gainStyle == "ghost"
    Check((bar._msufLiveGlide == SMOOTH) == (glide == true), label .. ": wrong live glide")
    Check((bar._msufLossTrail ~= nil) == (TRAILS[lossStyle] == true), label .. ": wrong loss copy binding")
    local glow = trail._msufEmberGlow
    Check((glow ~= nil and glow:IsShown()) == (lossStyle == "ember"), label .. ": ember glow shown wrongly")
    local sparkHost = trail._msufFxSparkHost
    Check((sparkHost ~= nil and sparkHost:IsShown()) == (lossStyle == "sparks"), label .. ": sparks shown wrongly")
    local liquid = trail._msufFxLiquid
    Check((liquid ~= nil and liquid:IsShown() and liquid._msufEdgeRim:IsShown()) == (lossStyle == "liquid"),
        label .. ": the liquid surface shown wrongly")
    -- Every WHITE mask a style uses clamps to black.
    local clip = trail._msufLossClipMask
    if clip then Check(ClampsToBlack(clip), label .. ": the loss copy's clip does not clamp to black") end
    for _, region in ipairs(frame._msufHealthFxRegions or {}) do
        for _, mask in ipairs(region.masks or {}) do
            if mask.texture == Common.WHITE then
                Check(ClampsToBlack(mask), label .. ": a style mask does not clamp to black")
            end
        end
    end
    Check((bar._msufGainFx ~= nil) == (gainStyle == "glow" or gainStyle == "flash" or gainStyle == "sweep"),
        label .. ": wrong heal part binding")
    Check((bar._msufGhostBar ~= nil) == (gainStyle == "ghost"), label .. ": wrong heal preview binding")
    Check((bar._msufEdgeFx ~= nil) == (edgeStyle ~= "none"), label .. ": wrong edge binding")
end

-- Each loss style on the single and the group frame: one hit, a second hit
-- inside the hold, the native timeline to the end.
local function ExerciseLoss(frame, unit, style, label)
    local bar, trail = Parts(frame)
    world:Prime(frame, unit)
    bar:SetValue(80)
    CheckIdle(frame, label .. " snap")
    bar:SetValue(50, SMOOTH)
    Check(lastInterp[bar] == (GLIDES[style] and SMOOTH or false), label .. ": wrong fill motion on a hit")
    if not TRAILS[style] then
        Check(not trail:IsShown(), label .. ": a style without a loss part showed the copy")
        return
    end
    Check(trail:IsShown() and trail:GetValue() == 80, label .. ": the lost part did not keep the old value")
    bar:SetValue(40, SMOOTH)
    Check(trail:GetValue() == 80, label .. ": a second hit during the hold restarted the copy")
    if style == "chunked" or style == "smoothtrail" or style == "sparks" then
        if style == "sparks" then
            local sparks, host = trail._msufFxSparks, trail._msufFxSparkHost
            Check(#sparks == 10, label .. ": sparks missing")
            Check(host:GetFrameLevel() > bar:GetFrameLevel(), label .. ": the sparks fly under the bar")
            -- The gate: the old value's fill and the part past the live edge,
            -- both reaching far past the bar across it.
            local inner, past = host._msufFxInner, host._msufFxPast
            Check(PointsAt(inner, trail:GetStatusBarTexture()) and PointsAt(past, bar:GetStatusBarTexture()),
                label .. ": the spark gate does not follow the old and the live edge")
            local up, down = 0, 0
            for _, spark in ipairs(sparks) do
                Check(spark._msufFxRise:IsPlaying(), label .. ": a spark did not fly")
                Check(HasMask(spark, inner) and HasMask(spark, past), label .. ": a spark is not gated to the lost part")
                Check(spark._msufFxFree == true, label .. ": a spark would be cut to the bar shape")
                Check(spark.texture and spark.texture:find("msuf_fx_spark", 1, true), label .. ": a spark lost its texture")
                local dy = spark._msufFxMove.offset[2]
                if dy > 0 then up = up + 1 elseif dy < 0 then down = down + 1 end
            end
            Check(up >= 5 and down >= 3, label .. ": the sparks do not burst up and down")
        end
        Finish(trail._msufLossAnimation, label)
    elseif style == "slide" or style == "ember" or style == "liquid" then
        Check(trail._msufEmberPhase == 1, label .. ": the hold did not start")
        local body = trail._msufFxLiquid
        if style == "liquid" then
            -- The surface rolls past the copy's own edge, on the lost part only.
            local rim, past = body._msufEdgeRim, trail._msufFxLiquidPast
            Check(body._msufEdgeMotion:IsPlaying() and rim._msufEdgeMotion:IsPlaying(), label .. ": the liquid surface did not roll")
            Check(HasMask(body, past) and HasMask(rim, past) and HasMask(body, trail._msufLossClipMask)
                and HasMask(rim, trail._msufLossClipMask), label .. ": the liquid surface is not kept on the lost part")
            Check(PointsAt(past, trail:GetStatusBarTexture()) and PointsAt(body, trail:GetStatusBarTexture()),
                label .. ": the liquid surface does not follow the draining copy")
            Check(ClampsToBlack(past), label .. ": the liquid mask does not clamp to black")
        end
        Finish(trail._msufEmberHold, label)
        Check(trail:GetValue() == 40 and lastInterp[trail] == SMOOTH, label .. ": the copy did not slide natively to the fill")
        Finish(trail._msufEmberFade, label)
        if style == "ember" then
            Check(HasMask(trail._msufEmberGlow, trail._msufLossClipMask), label .. ": the glow is not clipped at the live edge")
        end
        if body and style == "liquid" then
            Check(not body._msufEdgeMotion:IsPlaying(), label .. ": the liquid surface kept rolling after the copy ended")
        end
    elseif style == "drop" then
        local chunk = trail._msufFxChunk
        local piece, cutBar = chunk._msufFxPiece, chunk._msufFxCutBar
        Check(chunk:IsShown() and chunk._msufFxFall:IsPlaying(), label .. ": the piece did not break off")
        Check(piece:GetValue() == 80 and cutBar:GetValue() == 50, label .. ": the piece does not span old to new")
        local r, g, b = bar:GetStatusBarColor()
        Check(r ~= nil and piece.sr == r and piece.sg == g and piece.sb == b, label .. ": the piece lost the bar colour")
        Check(chunk._msufFxHopMove.offset[2] > 0 and chunk._msufFxFallMove.offset[2] < -20,
            label .. ": the piece does not hop and fall out of the bar")
        Check(chunk:GetFrameLevel() > bar:GetFrameLevel(), label .. ": the piece falls under the bar")
        -- The cut lives inside the falling frame: past the new value's edge.
        local fill = piece:GetStatusBarTexture()
        Check(HasMask(fill, chunk._msufFxCut) and PointsAt(chunk._msufFxCut, cutBar:GetStatusBarTexture()),
            label .. ": the piece is not cut at the new value")
        Check(not PointsAt(chunk._msufFxCut, bar:GetStatusBarTexture()), label .. ": the falling cut follows the live bar")
        Check(fill._msufFxFree == true and chunk._msufFxLit._msufFxFree == true, label .. ": the piece would be cut to the bar shape")
        Check(chunk:GetParent() ~= trail, label .. ": the piece fades with the in-place flash")
        Finish(chunk._msufFxFall, label)
        Check(not chunk:IsShown(), label .. ": the piece stayed after its fall")
        Finish(trail._msufFxDrop, label)
        -- A heal plays too (Lua cannot tell), but the piece then holds nothing:
        -- the new value lies past the old one.
        bar:SetValue(30)
        bar:SetValue(70, SMOOTH)
        Check(cutBar:GetValue() == 70 and piece:GetValue() == 30, label .. ": a heal gave the piece a body")
        Finish(chunk._msufFxFall, label)
        Finish(trail._msufFxDrop, label)
    elseif style == "flash" then
        local r, g, b = trail:GetStatusBarColor()
        Check(r > 0.9 and g > 0.8 and b > 0.6, label .. ": the flash copy is not bright")
        Finish(trail._msufFxFlash, label)
    end
    CheckIdle(frame, label .. " end")
end

for _, style in ipairs(LOSS_STYLES) do
    Configure(target, style)
    Configure(raid, style)
    Apply()
    ExpectBinding(world.single, style, "none", "none", "target " .. style)
    ExpectBinding(world.group, style, "none", "none", "raid1 " .. style)
    if TRAILS[style] and style ~= "chunked" then
        ExerciseLoss(world.single, "target", style, "target " .. style)
        ExerciseLoss(world.group, "raid1", style, "raid1 " .. style)
    end
end

-- Heal styles: the healed part lights from the shown edge; the preview ghost
-- holds the newest value and makes the fill glide.
local function ExerciseGain(frame, unit, style, label)
    local bar, _, gainBar, ghost = Parts(frame)
    world:Prime(frame, unit)
    bar:SetValue(40)
    bar:SetValue(70, SMOOTH)
    if style == "ghost" then
        Check(ghost:IsShown() and ghost:GetValue() == 70, label .. ": the heal preview does not hold the new value")
        Check(lastInterp[bar] == SMOOTH, label .. ": the fill does not glide into the heal preview")
        Check(ghost:GetFrameLevel() < bar:GetFrameLevel(), label .. ": the heal preview draws over the fill")
        -- Only past the live edge: at rest it tints nothing.
        local past = ghost._msufFxPastMask
        Check(HasMask(ghost:GetStatusBarTexture(), past) and ClampsToBlack(past)
            and PointsAt(past, bar:GetStatusBarTexture()), label .. ": the heal preview shows under the fill")
        bar:SetValue(30)
        Check(ghost:GetValue() == 30, label .. ": a snap left the heal preview behind")
        return
    end
    Check(gainBar:IsShown() and gainBar:GetValue() == 40, label .. ": the heal part did not start at the old edge")
    Check(gainBar._msufGainFlash:IsPlaying(), label .. ": the heal fade did not start")
    local light, band = gainBar._msufGainLight, gainBar._msufGainBand
    if style == "sweep" then
        Check(not light:IsShown() and band:IsShown() and gainBar._msufGainRun:IsPlaying(), label .. ": the light band did not run")
        Check(HasMask(band, gainBar._msufGainMask) and HasMask(band, gainBar._msufGainFillMask),
            label .. ": the light band is not kept inside the healed part")
    else
        Check(light:IsShown() and not (band and band:IsShown()), label .. ": the heal light is missing")
        local r, g = light.vertexColor and light.vertexColor[1], light.vertexColor and light.vertexColor[2]
        if r then Check((style == "glow") == (r > g), label .. ": wrong heal color") end
    end
    bar._testShown = 55
    bar:SetValue(75, SMOOTH)
    if bar._msufLiveGlide then Check(gainBar:GetValue() == 55, label .. ": the heal edge ignored the shown value") end
    Finish(gainBar._msufGainFlash, label)
    Check(not gainBar:IsShown(), label .. ": the heal part stayed visible")
end

for _, style in ipairs({ "glow", "flash", "sweep", "ghost" }) do
    for _, lossStyle in ipairs({ "instant", "chunked", "ember" }) do
        Configure(target, lossStyle, style)
        Configure(raid, lossStyle, style)
        Apply()
        ExpectBinding(world.single, lossStyle, style, "none", "target " .. lossStyle .. "+" .. style)
        ExpectBinding(world.group, lossStyle, style, "none", "raid1 " .. lossStyle .. "+" .. style)
        ExerciseGain(world.single, "target", style, "target " .. lossStyle .. "+" .. style)
        ExerciseGain(world.group, "raid1", style, "raid1 " .. lossStyle .. "+" .. style)
    end
end

-- Edge styles light the fill edge on any change and reset on a snap.
for _, style in ipairs({ "flare", "splash" }) do
    Configure(target, "smooth", "none", style)
    Configure(raid, "chunked", "none", style)
    Apply()
    for _, pair in ipairs({ { world.single, "target" }, { world.group, "raid1" } }) do
        local frame, label = pair[1], pair[2] .. " " .. style
        local bar, _, _, _, host = Parts(frame)
        ExpectBinding(frame, pair[2] == "target" and "smooth" or "chunked", "none", style, label)
        local part = host._msufEdgePart
        Check(HasMask(part, host._msufEdgeClip) and ClampsToBlack(host._msufEdgeClip), label .. ": the edge part is not clipped to the bar")
        local rim = part._msufEdgeRim
        if style == "splash" then
            -- Body and rim only past the live edge, travelling along it.
            local past = host._msufEdgePast
            Check(rim and HasMask(part, past) and HasMask(rim, past) and HasMask(rim, host._msufEdgeClip),
                label .. ": the wave paints over the fill")
            Check(PointsAt(past, bar:GetStatusBarTexture()), label .. ": the wave is not cut at the live edge")
            Check(part.texture:find("msuf_fx_wave_body", 1, true) and rim.texture:find("msuf_fx_wave_rim", 1, true),
                label .. ": the wave lost its textures")
            Check(part._msufEdgeMotion._msufWaveMove.offset[2] < 0, label .. ": the wave does not travel along the edge")
            Check(not (host._msufEdgeFlare and host._msufEdgeFlare:IsShown()), label .. ": the flare stayed with the wave")
        else
            Check(rim == nil and not (host._msufEdgeWave and host._msufEdgeWave:IsShown()), label .. ": the wave stayed with the flare")
        end
        bar:SetValue(80)
        bar:SetValue(80, SMOOTH)
        Check(not host:IsShown() and not part._msufEdgeFade:IsPlaying(), label .. ": a repeated value played the edge")
        bar:SetValue(60, SMOOTH)
        Check(host:IsShown() and part._msufEdgeFade:IsPlaying() and part._msufEdgeMotion:IsPlaying(), label .. ": the edge did not play")
        if rim then
            Check(rim._msufEdgeMotion:IsPlaying(), label .. ": the rim did not travel")
            local r, g, b = bar:GetStatusBarColor()
            Check(r ~= nil and part.vr == r and part.vg == g and part.vb == b, label .. ": the wave body did not take the fill colour")
        end
        bar:SetValue(60)
        Check(not host:IsShown() and not part._msufEdgeFade:IsPlaying(), label .. ": a snap left the edge playing")
        if rim then Check(not rim._msufEdgeMotion:IsPlaying(), label .. ": a snap left the rim travelling") end
    end
end

-- Switching between any two styles: nothing of the old style stays bound or
-- running. Ember to Chunked, to Instant and to Smooth come first.
local COMBOS = {
    { "ember", "glow", "flare" }, { "chunked", "glow", "none" }, { "ember", "none", "none" }, { "instant", "none", "none" },
    { "ember", "sweep", "splash" }, { "smooth", "none", "none" }, { "ember", "ghost", "none" }, { "chunked", "none", "none" },
    { "sparks", "flash", "flare" }, { "drop", "ghost", "splash" }, { "slide", "sweep", "none" }, { "smoothtrail", "glow", "flare" },
    { "flash", "none", "splash" }, { "instant", "glow", "none" }, { "smooth", "ghost", "flare" }, { "instant", "none", "none" },
}
for i, combo in ipairs(COMBOS) do
    Configure(target, combo[1], combo[2], combo[3])
    Configure(raid, combo[1], combo[2], combo[3])
    Apply()
    local label = ("switch %d %s/%s/%s"):format(i, combo[1], combo[2], combo[3])
    for _, pair in ipairs({ { world.single, "target" }, { world.group, "raid1" } }) do
        ExpectBinding(pair[1], combo[1], combo[2], combo[3], pair[2] .. " " .. label)
        CheckIdle(pair[1], pair[2] .. " " .. label)
        -- Leave the style mid-animation so the next switch must stop it.
        local bar = pair[1].hpBar
        bar:SetValue(90)
        bar:SetValue(45, SMOOTH)
        bar:SetValue(70, SMOOTH)
    end
end
Check(world.single.hpBar._msufChunkedLoss == false and world.single.hpBar._msufSmoothInterp == nil,
    "switching every style off kept a trail or a glide")
-- A style change stops the old style's parts even when no value refresh follows
-- (an apply alone, as a preview scene or a deferred apply does).
Configure(target, "drop")
Apply()
do
    local bar, trail = world.single.hpBar, world.single.healthLossTrail
    bar:SetValue(90)
    bar:SetValue(40, SMOOTH)
    Check(trail._msufFxDrop:IsPlaying(), "the drop did not start")
    local fx = world.single._msufHealthLossFx
    fx.loss = "slide"
    Common.SetBarSmoothing(bar, false, true, trail, fx)
    Check(not trail._msufFxDrop:IsPlaying() and not trail:IsShown(), "a style change without a refresh left the old style running")
    Check(bar._msufTrailPlay ~= nil and trail._msufEmberHold ~= nil, "the new style did not bind")
end

-- The light band runs itself (its group belongs to the band) and follows a resize.
Configure(target, "smooth", "sweep")
Apply()
do
    local gainBar, bar = world.single.healthGainFlash, world.single.hpBar
    local band = gainBar._msufGainBand
    Check(gainBar._msufGainRun:GetParent() == band, "the light sweep moves the heal frame instead of its band")
    local sized = bar:GetScript("OnSizeChanged")
    Check(sized ~= nil, "a light sweep bar does not watch its size")
    bar:SetWidth(400)
    sized(bar)
    Check(band._msufFxMove.offset[1] == 428, "the light sweep run did not follow a resize")
end

-- Vertical bars move edge parts along their own axis.
target.verticalFillBars = true
Configure(target, "smooth", "none", "splash")
Apply()
do
    local part = world.single.healthEdgeFx._msufEdgePart
    Check(part._msufEdgeMotionV and part._msufEdgeMotion == part._msufEdgeMotionV, "a vertical bar kept the horizontal edge motion")
    Check(part._msufEdgeMotion._msufWaveMove.offset[1] < 0 and part._msufEdgeMotion._msufWaveMove.offset[2] == 0,
        "a vertical wave does not travel along its edge")
    Check(part._msufEdgeRim._msufEdgeMotion == part._msufEdgeRim._msufEdgeMotionV, "a vertical rim kept the horizontal motion")
    local c = part.texCoord or {}
    Check(c[1] == 1 and c[2] == 0 and c[3] == 0 and c[4] == 0, "a vertical wave does not turn its bulge up")
end
target.verticalFillBars = nil

-- A dependent-target poll tick with a secret value cannot tell a change from a
-- repeat: it moves the fill the style's way and starts no part.
Configure(target, "ember", "glow", "flare")
Apply()
do
    local frame = world.single
    world:Prime(frame, "target")
    Tick(frame, "target", 0.6)
    frame.hpBar:SetValue(60)
    world.S.secret = true
    world.S.pct = 0.4
    UF.elements.Health.Update(frame, "MSUF_DEPENDENT_TARGET_POLL", "target")
    world.S.secret = false
    Check(not frame.healthLossTrail:IsShown() and not frame.healthEdgeFx:IsShown() and not frame.healthGainFlash:IsShown(),
        "a poll tick started style parts")
    Check(lastInterp[frame.hpBar] == SMOOTH, "a poll tick did not glide the Ember fill")
end

-- A gliding bar that holds a secret answers its shown value untagged. Before 12.2 SetValue takes it and the heal
-- starts at the shown edge; from 12.2 SetValue refuses it and the heal starts at the value the bar was last handed.
-- LossFx caches the client flag, so the test turns that cached flag for each case.
local function Upvalue(fn, wanted)
    for index = 1, 200 do
        local name, value = debug.getupvalue(fn, index)
        if not name then return end
        if name == wanted then return index, value end
    end
end
local _, startGain = Upvalue(Common.LossFxSetValue, "StartGain")
local taggedAt = startGain and Upvalue(startGain, "taggedSecrets")
Check(taggedAt, "StartGain no longer reads the cached 12.2 flag")
local clientFlag = select(2, debug.getupvalue(startGain, taggedAt))
Check(clientFlag == world.core.Client.TaggedSecrets, "LossFx reads another 12.2 flag than the client's")
local function HealEdge(tagged)
    debug.setupvalue(startGain, taggedAt, tagged)
    Configure(target, "ember", "glow", "none")
    Apply()
    local frame = world.single
    world:Prime(frame, "target")
    local bar, _, gainBar = Parts(frame)
    bar:SetValue(40)
    bar:SetValue(70, SMOOTH)
    local shown = world.Secrets.New("number")
    bar._testShown = shown
    bar:SetValue(75, SMOOTH)
    debug.setupvalue(startGain, taggedAt, clientFlag)
    return gainBar:GetValue(), shown
end
local edgeValue, shownSecret = HealEdge(false)
Check(rawequal(edgeValue, shownSecret), "before 12.2 a heal on a gliding bar did not start at its shown edge")
edgeValue = HealEdge(true)
Check(edgeValue == 70, "from 12.2 a heal on a gliding bar with a secret shown edge did not start at the last handed value")

-- A style change on a bar that holds a secret has nothing to seed the copies with. Its next write is a snap: it
-- must not light the whole bar as a heal (the old seed was 0, so 0 -> value read as a gain). The rebind runs on its
-- own here: a spec apply repaints the bar afterwards, which hides the seed.
local function RebindWhileSecret(first, second)
    Configure(target, first, "glow", "none")
    Apply()
    local frame = world.single
    world:Prime(frame, "target")
    local bar, trail, gainBar = Parts(frame)
    bar:SetValue(world.Secrets.New("number"))
    local _, _, _, h = Resolved({ healthLossStyle = second, healthGainStyle = "glow", healthEdgeStyle = "none" })
    local fx = frame._msufHealthLossFx
    fx.loss = second
    Common.SetBarSmoothing(bar, h.smooth == true, h.chunked == true, trail, fx)
    Check(bar._msufShownValue == nil, first .. " -> " .. second .. ": a rebind on a secret bar seeded a shown value")
    bar:SetValue(70, SMOOTH)
    Check(not gainBar:IsShown(), first .. " -> " .. second .. ": the first write after a rebind on a secret bar lit the bar as a heal")
    bar:SetValue(90, SMOOTH)
    Check(gainBar:IsShown(), first .. " -> " .. second .. ": a plain gain after that snap started no heal part")
end
RebindWhileSecret("ember", "drop")
RebindWhileSecret("smooth", "slide")

-- The same on the chunked writer, with secrets on every write: the first write after the rebind snaps (no glide,
-- no trail), and once the bar holds a secret value the next hit trails from it without ever comparing it.
local function ChunkedRebindOnSecretBar()
    local bar = env.CreateFrame("StatusBar", nil, world.single)
    bar:SetMinMaxValues(0, 100)
    local trail = Common.CreateLossTrail(world.single, Common.WHITE, 0)
    bar:SetValue(world.Secrets.New("number"))
    Common.SetBarSmoothing(bar, true, true, trail, nil)
    Check(bar._msufShownUnknown == true, "a chunked rebind on a secret bar did not mark its shown value unknown")
    bar:SetValue(world.Secrets.New("number"), SMOOTH)
    Check(lastInterp[bar] == false, "the first chunked write after a rebind on a secret bar glided")
    Check(not trail:IsShown() and not trail._msufLossAnimating, "the chunked writer trailed from zero after a rebind on a secret bar")
    Check(not bar._msufShownUnknown, "the first chunked write kept the unknown shown value")
    bar:SetValue(world.Secrets.New("number"), SMOOTH)
    Check(trail._msufLossAnimating, "the chunked writer started no trail from a secret shown value")
end
ChunkedRebindOnSecretBar()

-- Secrets pass through every style's write path, watched line by line. A line hook is one per thread, so each
-- owned file gets its own pass (two watchers at once leave only the last one running).
local SECRET_COMBOS = { { "chunked", "none", "none" }, { "ember", "glow", "flare" }, { "sparks", "sweep", "splash" },
    { "drop", "ghost", "none" }, { "slide", "flash", "none" }, { "smoothtrail", "none", "splash" } }
local function SecretPass(path, extra)
    local stop = world.Watch(path)
    world.S.secret = true
    for _, combo in ipairs(SECRET_COMBOS) do
        Configure(target, combo[1], combo[2], combo[3])
        Configure(raid, combo[1], combo[2], combo[3])
        Apply()
        for _, pair in ipairs({ { world.single, "target" }, { world.group, "raid1" } }) do
            local frame, unit = pair[1], pair[2]
            world:Prime(frame, unit)
            Tick(frame, unit, 0.7)
            Tick(frame, unit, 0.3)
            local trail = frame.healthLossTrail
            if trail._msufEmberHold and trail._msufEmberHold:IsPlaying() then Finish(trail._msufEmberHold) end
            Tick(frame, unit, 0.9)
        end
    end
    if extra then extra() end
    world.S.secret = false
    return stop()
end
-- The watcher matches a chunk by its source name: the path the world loaded it from, not the root as typed.
local function LoadedFrom(fn)
    local path = debug.getinfo(fn, "S").source:match("^@(.+)$")
    assert(path, "no source file")
    return path
end
local violations = SecretPass(LoadedFrom(Common.LossFxSetValue))
for _, violation in ipairs(SecretPass(LoadedFrom(Common.SetBarSmoothing), ChunkedRebindOnSecretBar)) do
    violations[#violations + 1] = violation
end
Check(#violations == 0, "secret misuse in the style paths: " .. table.concat(violations, "; "))

-- No allocation per value write with the busiest styles.
Configure(target, "sparks", "sweep", "splash")
Apply()
local bar, trail = world.single.hpBar, world.single.healthLossTrail
local function Burst(count)
    for i = 1, count do
        bar:SetValue(i % 2 == 0 and 30 or 60, SMOOTH)
        if i % 3 == 0 and trail._msufLossAnimation:IsPlaying() then Finish(trail._msufLossAnimation) end
    end
end
Burst(64)
collectgarbage("collect")
collectgarbage("stop")
local before = collectgarbage("count")
Burst(400)
local grown = collectgarbage("count") - before
collectgarbage("restart")
Check(grown < 8, ("style writes allocated %.2f KB"):format(grown))

-- Native cost per hit: every call the busiest combinations make into the
-- client for one value write (Apply and the snap before it are not counted).
local COUNTED = { "Play", "Stop", "Show", "Hide", "SetValue", "SetAlpha", "SetVertexColor", "SetStatusBarColor",
    "GetValue", "GetStatusBarColor", "GetInterpolatedValue", "SetMinMaxValues" }
local HIT_BUDGET = 40
do
    local calls, saved = 0, {}
    for _, name in ipairs(COUNTED) do
        local original = Methods[name]
        saved[name] = original
        Methods[name] = function(...)
            calls = calls + 1
            return original(...)
        end
    end
    local worst, worstLabel, plain = 0, "", {}
    for _, lossStyle in ipairs(LOSS_STYLES) do
        for _, gainStyle in ipairs({ "none", "glow", "sweep", "ghost" }) do
            for _, edgeStyle in ipairs({ "none", "flare", "splash" }) do
                Configure(target, lossStyle, gainStyle, edgeStyle)
                Apply()
                local hpBar = world.single.hpBar
                hpBar:SetValue(90)
                calls = 0
                hpBar:SetValue(50, SMOOTH)
                if gainStyle == "none" and edgeStyle == "none" then plain[#plain + 1] = lossStyle .. " " .. calls end
                if calls > worst then worst, worstLabel = calls, lossStyle .. "+" .. gainStyle .. "+" .. edgeStyle end
            end
        end
    end
    for name, original in pairs(saved) do Methods[name] = original end
    print(("health change native calls per hit: %s; worst %d (%s)"):format(table.concat(plain, ", "), worst, worstLabel))
    Check(worst <= HIT_BUDGET, ("a style combination makes %d native calls per hit (%s)"):format(worst, worstLabel))
end

-- Style colors: the general settings reach every part on unit and group
-- frames; unset keys read the defaults.
do
    local general = db.general
    local PICKS = {
        healthFxEmberColor = { 0.11, 0.12, 0.13 }, healthFxSparkColor = { 0.21, 0.22, 0.23 },
        healthFxGlowColor = { 0.31, 0.32, 0.33 }, healthFxFlashColor = { 0.41, 0.42, 0.43 },
        healthFxSweepColor = { 0.51, 0.52, 0.53 }, healthFxGhostColor = { 0.61, 0.62, 0.63 },
        healthFxFlareColor = { 0.71, 0.72, 0.73 }, healthFxSplashColor = { 0.81, 0.82, 0.83 },
    }
    local function SetColor(prefix, c)
        general[prefix .. "R"], general[prefix .. "G"], general[prefix .. "B"] = c and c[1], c and c[2], c and c[3]
    end
    local function Near(r, g, b, c)
        return r and math.abs(r - c[1]) < 1e-6 and math.abs(g - c[2]) < 1e-6 and math.abs(b - c[3]) < 1e-6
    end
    for prefix, c in pairs(PICKS) do SetColor(prefix, c) end
    for _, pair in ipairs({ { world.single, target, "target" }, { world.group, raid, "raid1" } }) do
        local frame, conf, label = pair[1], pair[2], pair[3]
        local trail = frame.healthLossTrail
        Configure(conf, "ember", "glow", "flare")
        Apply()
        Check(Near(trail.sr, trail.sg, trail.sb, PICKS.healthFxEmberColor), label .. ": Ember ignores its color")
        local light = frame.healthGainFlash._msufGainLight
        Check(Near(light.vr, light.vg, light.vb, PICKS.healthFxGlowColor), label .. ": Golden glow ignores its color")
        local flare = frame.healthEdgeFx._msufEdgeFlare
        Check(Near(flare.vr, flare.vg, flare.vb, PICKS.healthFxFlareColor), label .. ": Flare ignores its color")
        Configure(conf, "sparks", "flash", "splash")
        Apply()
        local spark = trail._msufFxSparks[1]
        Check(Near(spark.vr, spark.vg, spark.vb, PICKS.healthFxSparkColor), label .. ": Sparks ignore their color")
        Check(Near(light.vr, light.vg, light.vb, PICKS.healthFxFlashColor), label .. ": Green flash ignores its color")
        local rim = frame.healthEdgeFx._msufEdgeWave._msufEdgeRim
        Check(Near(rim.vr, rim.vg, rim.vb, PICKS.healthFxSplashColor), label .. ": Splash ignores its color")
        Configure(conf, "liquid", "sweep", "none")
        Apply()
        local band = frame.healthGainFlash._msufGainBand
        Check(Near(band.vr, band.vg, band.vb, PICKS.healthFxSweepColor), label .. ": Light sweep ignores its color")
        local body = trail._msufFxLiquid
        Check(Near(body.vr, body.vg, body.vb, { general.healthLossColorR or 1, general.healthLossColorG or 0.55,
            general.healthLossColorB or 0.08 }), label .. ": Liquid does not wear the Health loss glow color")
        Check(Near(body._msufEdgeRim.vr, body._msufEdgeRim.vg, body._msufEdgeRim.vb, PICKS.healthFxSplashColor),
            label .. ": the Liquid surface ignores the Splash color")
        Configure(conf, "smooth", "ghost", "none")
        if label == "raid1" then conf.hpBarAlpha = 0.8 end
        Apply()
        local ghost = frame.healthGhostBar
        Check(Near(ghost.sr, ghost.sg, ghost.sb, PICKS.healthFxGhostColor), label .. ": Heal preview ignores its color")
        if label == "target" then
            Check(math.abs(ghost:GetStatusBarTexture():GetAlpha() - 0.4) < 1e-6,
                "full health opacity shows the heal preview at full strength")
        end
        if label == "raid1" then
            local fill = ghost:GetStatusBarTexture()
            Check(fill._msufFxStrength == 0.4 and ghost.sa == 1,
                "the group ghost did not separate its 0.4 strength from the neutral status-bar color alpha")
            Check(math.abs(fill:GetAlpha() - 0.32) < 1e-6,
                "80% health opacity did not compose with the 40% ghost strength")
            conf.hpBarAlpha = nil
        end
    end
    -- A colour change alone reaches the group frame without a full compile, and so does its reset. A plain fill
    -- keeps the shared default palette, which no refresh may write.
    local DEFAULTS = { healthFxEmberColor = { 1, 0.55, 0.08 }, healthFxGlowColor = { 1, 0.86, 0.45 }, healthFxFlareColor = { 1, 0.95, 0.8 } }
    Configure(raid, "instant")
    Apply()
    assert(GF.RefreshColors("raid"), "the group colour refresh did not run")
    local plain = GF.CompileSpec("raid").health.fxColors
    Check(Near(plain.emberR, plain.emberG, plain.emberB, DEFAULTS.healthFxEmberColor), "a plain group fill wrote the default palette")
    Configure(raid, "ember", "glow", "flare")
    Apply()
    for _, colors in ipairs({ { healthFxEmberColor = { 0.9, 0, 0.1 }, healthFxGlowColor = { 0, 0.9, 0.1 },
        healthFxFlareColor = { 0, 0.1, 0.9 } }, DEFAULTS }) do
        for prefix, c in pairs(colors) do SetColor(prefix, colors ~= DEFAULTS and c or nil) end
        assert(GF.RefreshColors("raid"), "the group colour refresh did not run")
        local trail = world.group.healthLossTrail
        local light, flare = world.group.healthGainFlash._msufGainLight, world.group.healthEdgeFx._msufEdgeFlare
        Check(Near(trail.sr, trail.sg, trail.sb, colors.healthFxEmberColor), "raid1: Ember misses a colour change")
        Check(Near(light.vr, light.vg, light.vb, colors.healthFxGlowColor), "raid1: Golden glow misses a colour change")
        Check(Near(flare.vr, flare.vg, flare.vb, colors.healthFxFlareColor), "raid1: Flare misses a colour change")
    end
    for prefix in pairs(PICKS) do SetColor(prefix, nil) end
    Configure(target, "sparks")
    Apply()
    local spark = world.single.healthLossTrail._msufFxSparks[1]
    Check(Near(spark.vr, spark.vg, spark.vb, { 1, 0.78, 0.38 }), "an unset spark color does not read the default")
end

-- Health opacity reaches every listed part.
local single = world.single
Configure(target, "ember", "sweep", "flare")
target.hpBarAlpha = 0.4
Apply()
local Alpha = UF.elements.Alpha
if Alpha and Alpha.SceneApply then Alpha.SceneApply(single, single.MSUFSpec) end
local fillAlpha = single.healthLossTrail:GetStatusBarTexture():GetAlpha()
Check(fillAlpha < 1, "health opacity did not reach the loss copy")
Check(#(single._msufHealthFxRegions or {}) > 0, "no style parts are listed")
for _, region in ipairs(single._msufHealthFxRegions) do
    Check(math.abs(region:GetAlpha() - fillAlpha * (region._msufFxStrength or 1)) < 1e-6,
        "a style part loses its strength or health opacity")
end
-- A texture has one opacity and its colour writes it too. Colours painted without the opacity element keep it.
do
    local setVertexColor, setStatusBarColor = Methods.SetVertexColor, Methods.SetStatusBarColor
    function Methods:SetVertexColor(r, g, b, a)
        self:SetAlpha(a or 1)
        return setVertexColor(self, r, g, b, a)
    end
    function Methods:SetStatusBarColor(r, g, b, a)
        if a ~= nil then self:GetStatusBarTexture():SetAlpha(a) end
        return setStatusBarColor(self, r, g, b, a)
    end
    local function SameOpacity(label, opacity)
        Check(math.abs(single.healthLossTrail:GetStatusBarTexture():GetAlpha() - opacity) < 1e-6, label .. ": the loss copy lost the health opacity")
        for _, region in ipairs(single._msufHealthFxRegions) do
            Check(math.abs(region:GetAlpha() - opacity * (region._msufFxStrength or 1)) < 1e-6, label .. ": a style part lost the health opacity")
        end
    end
    UF.frames.target = single
    for _, style in ipairs({ { "ember", "sweep", "flare" }, { "sparks", "ghost", "splash" }, { "liquid", "glow", "none" },
        { "flash", "flash", "none" }, { "drop", "none", "none" }, { "chunked", "none", "none" } }) do
        Configure(target, style[1], style[2], style[3])
        Apply()
        for _, refresh in ipairs({ "RefreshColors", "RefreshIdentityColors" }) do
            UF[refresh]("target")
            SameOpacity(style[1] .. " " .. refresh, 0.4)
        end
        world.S.pct = 1
        UF.RunLeanIdentity(single, "MSUF_UF_ONSHOW")
        Tick(single, "target", 0.7)
        SameOpacity(style[1] .. " hit", 0.4)
        if UF.ApplyRangeBoolean then
            single._msufAlphaRangeHealthLayer, single._msufRangeOutAlpha = true, 0.5
            if UF.ApplyRangeBoolean(single, false, true) then
                for _, region in ipairs(single._msufHealthFxRegions) do region.alphaBoolean = nil end
                UF.RefreshColors("target")
                for _, region in ipairs(single._msufHealthFxRegions) do
                    Check(region.alphaBoolean ~= nil, style[1] .. ": a colour refresh replaced the range fade of a style part")
                end
                UF.ApplyRangeModifier(single, 1)
            end
        end
    end
    UF.frames.target = nil
    Methods.SetVertexColor, Methods.SetStatusBarColor = setVertexColor, setStatusBarColor
end
target.hpBarAlpha = nil

-- Another target or focus with the same health or power is another unit: what the previous one started ends with it.
do
    local swaps = { { "target", "PLAYER_TARGET_CHANGED" }, { "target", "MSUF_UF_ONSHOW" },
        { "targettarget", "UNIT_TARGET", "target" }, { "pet", "UNIT_PET", "player" } }
    if flavor ~= "Vanilla" then swaps[#swaps + 1] = { "focus", "PLAYER_FOCUS_CHANGED" } end
    for _, swap in ipairs(swaps) do
        local unit, event = swap[1], swap[2]
        local frame, conf = single, db[unit]
        if unit ~= "target" then
            frame = env.CreateFrame("Button", "MSUF_" .. unit, env.UIParent)
            frame.MSUFUnitKey = unit
            UF.AttachFrame(frame, { scope = "single" })
        end
        conf.enabled, conf.showPowerBar, conf.powerChunkedFill, conf.powerSmoothFill = true, true, true, false
        conf.powerTextLeft, conf.powerTextCenter = "NONE", "NONE"
        Configure(conf, "chunked", "glow", "splash")
        local side = { conf.textLeft, conf.textCenter, conf.textRight }
        conf.textLeft, conf.textCenter = "NONE", "NONE"
        local powerTexts = { CURPERCENT = "CURRENT", PERCENT = "PERCENT", CURRENT = "NONE", CURMAX = "CURPERCENT" }
        for _, text in ipairs({ "CURPERCENT", "PERCENT", "CURRENT", "CURMAX" }) do
            conf.textRight, conf.powerTextRight = text, powerTexts[text]
            UF.Config.Refresh()
            assert(UF.ApplySpec(frame, UF.Config.GetSpec(unit), "MSUF_APPLY", true))
            world.S.pct, power = 1, 100
            UF.RunLeanIdentity(frame, "MSUF_UF_ONSHOW")
            Tick(frame, unit, 0.7)
            Tick(frame, unit, 0.8)
            local label = unit .. " " .. event .. " " .. text .. ", power text " .. conf.powerTextRight
            Check(frame.healthLossTrail:IsShown() and frame.healthGainFlash:IsShown() and frame.healthEdgeFx:IsShown(),
                label .. ": the previous unit started no effects")
            power = 70
            world:Fire(frame, unit, "UNIT_POWER_UPDATE", "MANA")
            Check(frame.powerLossTrail:IsShown(), label .. ": the previous unit started no power loss")
            if event == "MSUF_UF_ONSHOW" then UF.RunLeanIdentity(frame, event)
            else world:Fire(frame, swap[3], event) end
            -- Target of target follows on the next frame.
            local nextFrame = world.core.Scheduler.frame
            local flush = nextFrame:GetScript("OnUpdate")
            if flush then flush(nextFrame, 1 / 60) end
            Check(not frame.healthLossTrail:IsShown() and not frame.healthGainFlash:IsShown() and not frame.healthEdgeFx:IsShown(),
                label .. ": effects of the previous unit play on the new one")
            Check(frame.hpBar:GetValue() == (text:find("^CUR[RM]") and 80000 or 80), label .. ": the new unit shows a wrong value")
            Check(not frame.powerLossTrail:IsShown() and frame.targetPowerBar:GetValue() == 70,
                label .. ": the power loss of the previous unit plays on the new one")
        end
        conf.textLeft, conf.textCenter, conf.textRight = side[1], side[2], side[3]
    end
end
-- A raid button that takes over another member of the same power, without and with a percent text.
do
    local conf, button = GF.GetConf("raid"), world.group
    local bar, chunked, shown, left = conf.powerBarEnabled, conf.powerChunkedFill, conf.showPowerText, conf.powerTextLeft
    conf.powerBarEnabled, conf.powerHeight, conf.powerChunkedFill = true, 6, true
    for _, role in ipairs({ "Tank", "Healer", "Damager" }) do conf["powerShow" .. role] = true end
    for _, text in ipairs({ "NONE", "PERCENT" }) do
        conf.showPowerText, conf.powerTextLeft = text ~= "NONE", text
        GF.InvalidateCompiledSpecs()
        assert(UF.ApplySpec(button, GF.CompileSpec("raid", button, "raid1"), "MSUF_APPLY", true))
        power = 100
        UF.RefreshGroupFrameState(button, "MSUF_GF_UNIT_IDENTITY")
        power = 70
        world:Fire(button, "raid1", "UNIT_POWER_UPDATE", "MANA")
        Check(button.powerLossTrail:IsShown(), "raid1, power text " .. text .. ": no power loss started")
        UF.RefreshGroupFrameState(button, "MSUF_GF_UNIT_IDENTITY")
        Check(button.powerLossTrail:IsShown(), "raid1, power text " .. text .. ": a roster event ended the loss of the same member")
        button.MSUFUnitKey = "raid2"
        UF.RefreshGroupFrameState(button, "MSUF_GF_UNIT_IDENTITY")
        Check(not button.powerLossTrail:IsShown() and button.targetPowerBar:GetValue() == 70,
            "raid2, power text " .. text .. ": the power loss of raid1 plays on raid2")
        button.MSUFUnitKey = "raid1"
    end
    conf.powerBarEnabled, conf.powerChunkedFill, conf.showPowerText, conf.powerTextLeft = bar, chunked, shown, left
    GF.InvalidateCompiledSpecs()
    assert(UF.ApplySpec(button, GF.CompileSpec("raid", button, "raid1"), "MSUF_APPLY", true))
end

-- Heal styles alone keep a snapping fill and a snapping missing-health background.
target.barBgFillMode = "missing"
Configure(target, "instant", "glow")
Apply()
Check(single.hpBar._msufLossTrail == nil and single.hpBar._msufLiveGlide == nil, "heal-only bound a copy or a glide")
Check(single._msufHealthBackgroundNeedsValue == true, "missing-health background not active")
world:Prime(single, "target")
Tick(single, "target", 0.5)
Tick(single, "target", 0.8)
Check(lastInterp[single.healthBackgroundBar] == false, "a snapping bar left its missing-health background gliding")
target.barBgFillMode = nil

-- The menu preview lights a synthetic heal without claiming the loss copy and
-- plays the loss style on a synthetic hit.
local general = db.general
local backgroundColorMode = general.barBgColorMode
general.barBgColorMode = "custom"
local Health = UF.elements.Health
for _, style in ipairs({ "chunked", "sparks", "ember" }) do
    Configure(target, style, "glow", "flare")
    Apply()
    Health.PaintSample(single, "target", 50, 100, false)
    Health.PaintSample(single, "target", 80, 100, true)
    Check(single.healthGainFlash:IsShown() and single.healthGainFlash:GetValue() == 50, style .. ": preview heal did not light")
    Check(not single.healthLossTrail:IsShown(), style .. ": preview heal claimed the loss copy")
    Check(single.hpBar._msufTrailPlay ~= nil, style .. ": the preview lost the loss style")
    Health.PaintSample(single, "target", 40, 100, true)
    Check(single.healthLossTrail:IsShown() and single.healthLossTrail:GetValue() == 80, style .. ": preview hit did not play")
end
general.barBgColorMode = backgroundColorMode

-- The Player keeps one blended loss copy per hit; group cells showing the player do not.
local player = env.CreateFrame("Button", "MSUF_player", env.UIParent)
player.MSUFUnitKey = "player"
Configure(db.player, "slide")
local pool
do
    local oldR, oldG, oldB = general.healthLossColorR, general.healthLossColorG, general.healthLossColorB
    general.healthLossColorR, general.healthLossColorG, general.healthLossColorB = 0.13, 0.26, 0.81
    UF.Config.Refresh()
    UF.AttachFrame(player, { scope = "single" })
    local writes, setColor = {}, Methods.SetStatusBarColor
    function Methods:SetStatusBarColor(...)
        -- The standalone trail gets its own initial colour before the pool exists.
        if self._msufLossTrailPool or self._msufLossTrailRoot then
            writes[self] = (writes[self] or 0) + 1
        end
        return setColor(self, ...)
    end
    assert(UF.ApplySpec(player, UF.Config.GetSpec("player"), "MSUF_APPLY", true))
    Methods.SetStatusBarColor = setColor
    general.healthLossColorR, general.healthLossColorG, general.healthLossColorB = oldR, oldG, oldB
    pool = player.healthLossTrail._msufLossTrailPool
    Check(pool and #pool == 4, "the Player health trail is not a pool of four copies")
    for i, copy in ipairs(pool) do
        local r, g, b, a = copy:GetStatusBarColor()
        Check(writes[copy] == 1, "expected one colour write on expansion for Player copy " .. i)
        Check(r == 0.13 and g == 0.26 and b == 0.81 and a == 1, "wrong loss colour on Player copy " .. i)
        Check(copy._msufEmberHold and copy._msufLossOwner == player.hpBar, "a Player copy lacks its slide parts")
        Check(copy._msufLossBlendMode == "BLEND", "pooled Player copies would add up in brightness")
    end
end
player.hpBar:SetValue(90)
for _, value in ipairs({ 80, 70, 60, 50, 40, 30 }) do player.hpBar:SetValue(value, SMOOTH) end
local running = 0
for i = 1, #pool do
    if pool[i]._msufEmberPhase == 1 then running = running + 1 end
end
Check(running == 4, "six Player hits did not reuse the four copies")
Configure(db.player, "sparks")
UF.Config.Refresh()
assert(UF.ApplySpec(player, UF.Config.GetSpec("player"), "MSUF_APPLY", true))
for i = 1, #pool do
    Check(not pool[i]:IsShown() and #(pool[i]._msufFxSparks or {}) == 10, "switching the Player pool left a slide or lacks sparks")
end
local cell = env.CreateFrame("Button", nil, env.UIParent)
cell.MSUFUnitKey, cell._msufIsGroupFrame = "player", true
Health.Create(cell, { scope = "group" })
Check(cell.healthLossTrail._msufLossTrailPool == nil, "a group cell showing the player built the Player pool")

-- Edit Mode Motion repaints every preview frame at 20 Hz. A frame with a health
-- change style gets stepped values (MSUF_UF_PreviewAnimation.lua) and an unchanged
-- value starts nothing, so each change plays once instead of on every tick.
-- Last in this file: the driver keeps the frame until Edit Mode restores it.
do
    local PA = world.core.PreviewAnimation
    Configure(target, "chunked", "none", "flare")
    Apply()
    local frame = world.single
    world:Prime(frame, "target")
    local fade = frame.healthEdgeFx._msufEdgeFlare._msufEdgeFade
    local plays, play = 0, fade.Play
    fade.Play = function(self, ...)
        plays = plays + 1
        return play(self, ...)
    end
    PA.enabled = true
    local ticks = 0
    for tick = 1, 40 do
        PA.elapsed = tick * 0.05
        if PA.ApplyUnitFrame(frame, 1, "target") then ticks = ticks + 1 end
    end
    PA.enabled, PA.elapsed = false, 0
    fade.Play = nil
    Check(ticks == 40, "the Motion preview skipped the target frame")
    Check(plays >= 1 and plays <= 4, ("two seconds of Motion played the edge %d times"):format(plays))
end

print(("health_change_effects_smoke: %s %d checks passed"):format(flavor, checks))
