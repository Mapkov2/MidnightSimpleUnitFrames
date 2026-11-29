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
local function AddInterpolation(_, env)
    if rawget(env.Enum, "StatusBarInterpolation") == nil then
        rawset(env.Enum, "StatusBarInterpolation", { Immediate = 0, ExponentialEaseOut = 1 })
    end
end
local world = World.New(root, flavor, { beforeFile = AddInterpolation })
local UF, GF, env = world.UF, world.GF, world.env
local Common = world.core.UFBarTextCommon
local SMOOTH = assert(Common.SMOOTH_INTERP, flavor .. ": smooth interpolation missing")
local LOSS_FX = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_LossFx.lua"
local BARS_COMMON = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua"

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
end

local LOSS_STYLES = { "instant", "smooth", "chunked", "smoothtrail", "slide", "ember", "drop", "flash", "sparks" }
local GLIDES = { smooth = true, smoothtrail = true, ember = true }
local TRAILS = { chunked = true, smoothtrail = true, slide = true, ember = true, drop = true, flash = true, sparks = true }

local function ExpectBinding(frame, lossStyle, gainStyle, edgeStyle, label)
    local bar, trail = Parts(frame)
    local needsWriter = (TRAILS[lossStyle] and lossStyle ~= "chunked") or gainStyle ~= "none" or edgeStyle ~= "none"
    Check((bar.SetValue == Common.LossFxSetValue) == (needsWriter == true), label .. ": wrong value writer")
    local glide = GLIDES[lossStyle] or gainStyle == "ghost"
    Check((bar._msufLiveGlide == SMOOTH) == (glide == true), label .. ": wrong live glide")
    Check((bar._msufLossTrail ~= nil) == (TRAILS[lossStyle] == true), label .. ": wrong loss copy binding")
    local glow = trail._msufEmberGlow
    Check((glow ~= nil and glow:IsShown()) == (lossStyle == "ember"), label .. ": ember glow shown wrongly")
    for _, spark in ipairs(trail._msufFxSparks or {}) do
        Check(spark:IsShown() == (lossStyle == "sparks"), label .. ": sparks shown wrongly")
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
            local sparks = trail._msufFxSparks
            Check(#sparks == 6, label .. ": sparks missing")
            for _, spark in ipairs(sparks) do
                Check(spark._msufFxRise:IsPlaying(), label .. ": a spark did not rise")
                Check(HasMask(spark, trail._msufLossClipMask) and HasMask(spark, trail._msufFxInnerMask),
                    label .. ": a spark is not kept inside the lost part")
            end
        end
        Finish(trail._msufLossAnimation, label)
    elseif style == "slide" or style == "ember" then
        Check(trail._msufEmberPhase == 1, label .. ": the hold did not start")
        Finish(trail._msufEmberHold, label)
        Check(trail:GetValue() == 40 and lastInterp[trail] == SMOOTH, label .. ": the copy did not slide natively to the fill")
        Finish(trail._msufEmberFade, label)
        if style == "ember" then
            Check(HasMask(trail._msufEmberGlow, trail._msufLossClipMask), label .. ": the glow is not clipped at the live edge")
        end
    elseif style == "drop" then
        local move = trail._msufFxFall._msufFxMove
        Check(move.offset and move.offset[2] < 0 and trail._msufFxFall:IsPlaying(), label .. ": the lost part did not sink")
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
        Check(HasMask(part, host._msufEdgeClip), label .. ": the edge part is not clipped to the bar")
        bar:SetValue(60, SMOOTH)
        Check(host:IsShown() and part._msufEdgeFade:IsPlaying() and part._msufEdgeMotion:IsPlaying(), label .. ": the edge did not play")
        bar:SetValue(60)
        Check(not host:IsShown() and not part._msufEdgeFade:IsPlaying(), label .. ": a snap left the edge playing")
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

-- Secrets pass through every style's write path, watched line by line.
local stopFx, stopBars = world.Watch(LOSS_FX), world.Watch(BARS_COMMON)
world.S.secret = true
for _, combo in ipairs({ { "ember", "glow", "flare" }, { "sparks", "sweep", "splash" }, { "drop", "ghost", "none" },
    { "slide", "flash", "none" }, { "smoothtrail", "none", "splash" } }) do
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
world.S.secret = false
local violations = stopFx()
for _, violation in ipairs(stopBars()) do violations[#violations + 1] = violation end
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
    Check(region:GetAlpha() == fillAlpha, "a style part ignores health opacity")
end
target.hpBarAlpha = nil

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
UF.Config.Refresh()
UF.AttachFrame(player, { scope = "single" })
assert(UF.ApplySpec(player, UF.Config.GetSpec("player"), "MSUF_APPLY", true))
local pool = player.healthLossTrail._msufLossTrailPool
Check(pool and #pool == 4, "the Player health trail is not a pool of four copies")
for i = 1, #pool do
    Check(pool[i]._msufEmberHold and pool[i]._msufLossOwner == player.hpBar, "a Player copy lacks its slide parts")
    Check(pool[i]._msufLossBlendMode == "BLEND", "pooled Player copies would add up in brightness")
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
    Check(not pool[i]:IsShown() and #(pool[i]._msufFxSparks or {}) == 6, "switching the Player pool left a slide or lacks sparks")
end
local cell = env.CreateFrame("Button", nil, env.UIParent)
cell.MSUFUnitKey, cell._msufIsGroupFrame = "player", true
Health.Create(cell, { scope = "group" })
Check(cell.healthLossTrail._msufLossTrailPool == nil, "a group cell showing the player built the Player pool")

print(("health_change_effects_smoke: %s %d checks passed"):format(flavor, checks))
