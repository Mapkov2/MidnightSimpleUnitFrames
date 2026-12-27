-- Idle texture motion must not enlist the health driver or restart on health writes.
local root, flavor = arg[1], arg[2] or "Mainline"
local locked, targetingPlayer, restoreUnitIsUnit = false, false
local w = dofile(root .. "/tools/tests/health_tick_world.lua").New(root, flavor, {
    beforeFile = function(path, env)
        if restoreUnitIsUnit then
            env.UnitIsUnit, restoreUnitIsUnit = restoreUnitIsUnit, nil
        elseif path:find("MSUF_UF_TextureLayer.lua", 1, true) then
            local same = env.UnitIsUnit
            restoreUnitIsUnit = same
            env.UnitIsUnit = function(a, b)
                if a == "target" and b == "player" then return targetingPlayer end
                return same(a, b)
            end
        end
        env.InCombatLockdown = function() return locked end
    end,
})
local frame, layers, conf = w.single, w.core.TextureLayer, w.env.MSUF_DB.target
local function Apply() layers.ApplyToUnitFrame(frame) end
conf.texLayerEnabled, conf.texLayerColorMode = true, "CUSTOM"
Apply()
local holder = frame._msufTexLayers[1]
assert(not holder.motion)
local function HealthCalls()
    w:Fire(frame, "target", "UNIT_HEALTH")
    w:StartCounting()
    for i = 1, 50 do w:Fire(frame, "target", "UNIT_HEALTH") end
    return w:StopCounting()
end
layers.Refresh("target")
local static = HealthCalls()
assert(not frame.hpBar._msufTenths)
conf.healthTenths, conf.powerTenths = true, true
conf.texLayerMotion = "SWEEP"
layers.Refresh("target")
assert(not frame._msufTexLayerHealthMask)
local motion = assert(holder.motion, "no sweep")
local loop = motion.group
assert(loop.looping == "REPEAT" and loop:IsPlaying())
assert(not holder.scripts.OnUpdate and motion.region == frame.hpBar:GetStatusBarTexture())
local play, stop = loop.Play, loop.Stop
local plays, stops = 0, 0
function loop:Play(...) plays = plays + 1 return play(self, ...) end
function loop:Stop(...) stops = stops + 1 return stop(self, ...) end
Apply()
local active = HealthCalls()
for api, count in pairs(active) do assert(static[api] == count, api .. " changed with motion") end
for api, count in pairs(static) do assert(active[api] == count, api .. " missing with motion") end
conf.texLayerMotionStrength = 0.6
Apply()
assert(plays == 0 and stops == 0, "restarted unchanged loop")
conf.texLayerMotionSpeed, conf.texLayerMotionReverse, conf.texLayerMotionClip = 2, true, false
Apply()
assert(plays == 1 and loop.reverse and motion.region == frame.hpBar)
assert(motion.flip:GetDuration() == 2)
holder.scripts.OnHide(holder)
assert(not loop:IsPlaying())
holder.scripts.OnShow(holder)
assert(loop:IsPlaying())
conf.texLayerMotionStrength = 0
Apply()
assert(not loop:IsPlaying())
conf.texLayerMotionStrength = 0.4
Apply()
assert(loop:IsPlaying())
for _, name in ipairs({ "FLOW", "PULSE", "SHIMMER", "MOLTEN", "WAVE", "EMBERS" }) do
    conf.texLayerMotion = name
    Apply()
    assert(holder.motion == motion and motion.style == name and loop:IsPlaying())
end
conf.texLayer2Enabled, conf.texLayer2Motion = true, "WAVE"
conf.texLayer3Enabled, conf.texLayer3Motion = true, "PULSE"
conf.texLayerMotion = "NONE"
Apply()
assert(not loop:IsPlaying() and not motion.style)
assert(frame._msufTexLayers[2].motion.group:IsPlaying() and frame._msufTexLayers[3].motion.group:IsPlaying())
conf.texLayer2Enabled, conf.texLayer3Motion = false, "bogus"
Apply()
assert(not frame._msufTexLayers[2].motion.group:IsPlaying() and not frame._msufTexLayers[3].motion.group:IsPlaying())
local hp, power = frame.hpBar, assert(frame.targetPowerBar)
local grid, mana = assert(hp._msufTenths), assert(power._msufTenths)
local kit, db = w.core.RoundedSurfaceKit, w.env.MSUF_DB
assert(grid:IsShown() and mana:IsShown())
db.bars.slantedBarsEnabled, db.bars.slantedUnitFrames, db.bars.slantedPowerBars = true, true, true
kit.UpdateSlantedBarState()
conf.frameBarShape = "SLANTED"
for _, dir in ipairs({"RIGHT_UP", "RIGHT_DOWN", "LEFT_UP", "LEFT_DOWN", "BOTH_UP", "BOTH_DOWN"}) do
    conf.slantedBarDirection = dir
    Apply()
    assert(grid._axis == dir and mana._axis == dir, dir)
    assert(frame._msufRUF_MaskPathByOwner[grid] == kit.SLANTED_MASK_PATHS[dir])
    assert(frame._msufRUF_MaskPathByOwner[mana] == kit.SLANTED_MASK_PATHS[dir])
end
conf.frameBarShape = "ROUNDED"
Apply()
assert(grid._axis == "HORIZONTAL" and frame._msufRUF_MaskedTextures[grid])
assert(frame._msufRUF_MaskPathByOwner[grid] == kit.SurfaceMaskPath(frame))
hp._msufOrientation, power._msufPowerOrientation = "VERTICAL", "VERTICAL"
power._msufGlossMaskPath = "DetachedShape"
Apply()
assert(frame._msufRUF_MaskPathByOwner[mana] == "DetachedShape")
assert(grid._axis == "VERTICAL" and mana._axis == "VERTICAL")
conf.frameBarShape, power._msufGlossMaskPath = "SQUARE", nil
conf.healthTenths = false
Apply()
assert(not grid:IsShown() and mana:IsShown() and not frame._msufRUF_MaskedTextures[mana])
conf.healthTenths, conf.powerTenths = true, false
Apply()
assert(hp._msufTenths == grid and grid:IsShown() and not mana:IsShown())

-- Reparenting a layer invalidates its cached frame level: SetParent can reset
-- the holder level to its new parent's level even when the desired level is unchanged.
do
    local levelHolder = frame._msufTexLayers[1]
    w.core.UF.EnsureHealthVisualRoot(frame)
    local parent = assert(frame._msufHealthVisualRoot, "missing health visual root for follow-alpha test")
    local originalSetParent = levelHolder.SetParent
    function levelHolder:SetParent(newParent)
        originalSetParent(self, newParent)
        self:SetFrameLevel(newParent:GetFrameLevel())
    end
    conf.texLayerFollowFrameAlpha = false
    Apply()
    local independent = assert(frame._msufHealthIndependentVisualRoot, "missing independent visual root")
    assert(levelHolder:GetParent() == independent, "follow-alpha off did not detach the layer from the alpha-following root")
    local desired = assert(levelHolder._msufTexLayerLevel, "texture layer did not cache its desired level")
    assert(levelHolder:GetFrameLevel() == desired, "detached texture layer did not restore its desired frame level")
    conf.texLayerFollowFrameAlpha = true
    Apply()
    assert(levelHolder:GetParent() == parent, "follow-alpha on did not restore the visual-root parent")
    assert(levelHolder:GetFrameLevel() == desired, "reparented texture layer retained a stale frame level")
    levelHolder.SetParent = originalSetParent
    levelHolder:SetParent(frame)
    levelHolder._msufTexLayerLevel = nil
    frame._msufHealthVisualRoot, frame._msufHealthIndependentVisualRoot = nil, nil
end

-- Splitting must punch through empty and full HP without touching power.
do
    local methods, attached, writes = w.h.widgets.Methods, {}, 0
    local add, remove = methods.AddMaskTexture, methods.RemoveMaskTexture
    function methods:AddMaskTexture(mask)
        if mask.texture:find("tenths_gap") then
            assert(not attached[self], "duplicate gap mask")
            attached[self], writes = mask, writes + 1
        end
    end
    function methods:RemoveMaskTexture(mask)
        if attached[self] == mask then attached[self], writes = nil, writes + 1 end
    end
    local fill = hp:GetStatusBarTexture()
    conf.healthTenths = "split"
    locked = true
    Apply()
    assert(not attached[fill] and w.core.__msufRoundedPending, "created gaps in combat")
    locked = false
    Apply()
    local mask = assert(attached[fill], "missing split fill")
    assert(mask.allPoints == hp and attached[frame.bg] and not attached[power:GetStatusBarTexture()])
    assert(not grid:IsShown() and mask.texture:find("_vertical"))
    local before = writes
    w.core.__msufRoundedPending = nil
    locked = true
    Apply()
    locked = false
    assert(not w.core.__msufRoundedPending, "unchanged split queued a global combat refresh")
    Apply()
    local split = HealthCalls()
    assert(writes == before, "steady layout or health tick rewrote masks")
    for api, count in pairs(static) do assert(split[api] == count, api .. " missing with gaps") end
    for api, count in pairs(split) do assert(static[api] == count, api .. " changed with gaps") end
    local glossSpec = {enabled = true, strength = 0.6}
    local gloss = w.core.UFBarTextCommon.ApplyBarGloss(frame, hp, glossSpec, "hpGloss")
    kit.ApplyUnitShape(frame)
    assert(attached[gloss.upper] and attached[gloss.lower])
    w.core.UFBarTextCommon.ApplyBarGloss(frame, hp, glossSpec, "hpGloss")
    assert(attached[gloss.upper] and attached[gloss.lower], "gloss reset square gaps")
    hp._msufOrientation, conf.healthTenths = "HORIZONTAL", "wide"
    conf.frameBarShape = "SLANTED"
    for _, dir in ipairs({"RIGHT_UP", "RIGHT_DOWN", "LEFT_UP", "LEFT_DOWN", "BOTH_UP", "BOTH_DOWN"}) do
        conf.slantedBarDirection = dir
        Apply()
        local axis = dir:lower()
        assert(attached[fill] == mask and mask.texture:find("_wide_" .. axis), dir)
    end
    local powerSpec = frame.MSUFSpec.power
    frame.MSUFSpec.power = {enabled = true, embed = true, height = 6}
    kit.ApplyUnitShape(frame)
    assert(mask.allPoints == frame, "slanted seam changed with embedded power")
    assert(attached[frame.bg] and not attached[frame.powerBarBG])
    local oldHeight = frame.MSUFSpec.height
    hp._msufOrientation, frame.MSUFSpec.height = "VERTICAL", 30
    Apply()
    assert(mask.allPoints == hp and mask.texture:find("_p1.png", 1, true), "vertical slant ignored embedded power height")
    frame.MSUFSpec.height = oldHeight
    conf.frameBarShape = "ROUNDED"
    Apply()
    assert(mask.allPoints == hp and mask.texture:find("_top.png", 1, true))
    frame.MSUFSpec.power = powerSpec
    hp._msufOrientation = "HORIZONTAL"
    local absorb = w.env.CreateFrame("StatusBar", nil, frame)
    absorb:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local saved = frame.absorbBar
    frame.absorbBar = absorb
    conf.frameBarShape = "ROUNDED"
    layers.RefreshTenths(frame)
    assert(attached[absorb:GetStatusBarTexture()] and attached[fill] == mask)
    absorb._msufPredictionMode = 4
    kit.ApplyUnitShape(frame)
    assert(not attached[absorb:GetStatusBarTexture()], "clipped overflow")
    frame.absorbBar = saved
    conf.frameBarShape = "SQUARE"
    Apply()
    local deco = hp:CreateTexture()
    kit.ApplyHealthClip(frame, deco, true)
    assert(attached[deco])
    deco._msufStaticDecoration = true
    kit.ApplyHealthClip(frame, deco, true)
    assert(not attached[deco], "motion mask leaked into static decoration")
    -- An already-requested clip repeated during combat must not queue a full post-combat shape pass.
    w.core.__msufRoundedPending = nil
    locked = true
    kit.ApplyHealthClip(frame, deco, true)
    assert(not w.core.__msufRoundedPending, "repeated combat clip request queued a global shape pass")
    local fresh = hp:CreateTexture()
    kit.ApplyHealthClip(frame, fresh, true)
    assert(w.core.__msufRoundedPending == true, "first combat clip request did not queue a shape pass")
    w.core.__msufRoundedPending = nil
    kit.ApplyHealthClip(frame, fresh, false)
    assert(w.core.__msufRoundedPending == true, "combat clip removal did not queue a shape pass")
    locked = false
    kit.ApplyHealthClip(frame, fresh, false)
    w.core.__msufRoundedPending = nil
    local savedBars, profiles = db.bars, {}
    db.bars = { roundedFramesEnabled = false, roundedClassResources = true }
    for key, config in pairs(db) do
        if type(config) == "table" and config.frameBarShape then
            profiles[key] = config.frameBarShape
            config.frameBarShape = "SQUARE"
        end
    end
    kit.UpdateSlantedBarState()
    assert(not kit.IsEnabled() and kit.IsEnabled(true), "HP gaps activated unrelated rounded resources")
    for key, style in pairs(profiles) do db[key].frameBarShape = style end
    db.bars = savedBars
    kit.UpdateSlantedBarState()
    frame._msufHealthBackgroundFillMissing = false
    kit.ApplyUnitShape(frame)
    assert(frame.healthBackgroundBar._msufSplitTrack == hp)
    frame._msufHealthBackgroundFillMissing = true
    conf.frameBarShape, conf.healthTenths = "SQUARE", true
    Apply()
    assert(not frame.healthBackgroundBar._msufSplitTrack, "full background kept stale split anchors")
    assert(grid:IsShown() and not next(attached), "left a stale mask")
    local oldActive = w.core.UF.Decorators.RoundedFrames.active
    w.core.UF.SetDecoratorActive("RoundedFrames", false)
    local tex = holder.tex
    frame._msufRUF_ClipRequests[tex], tex._msufTextureLayerRoundedClip = true, true
    conf.texLayerRoundedClip = false
    Apply()
    assert(not frame._msufRUF_ClipRequests[tex], "stale clip after last gap was disabled")
    w.core.UF.SetDecoratorActive("RoundedFrames", oldActive)
    methods.AddMaskTexture, methods.RemoveMaskTexture = add, remove
end

-- An aura tint follows the rectangular HP fill. The native button must
-- already have its own silhouette before Blizzard seals the descendants.
if flavor == "Forever" or flavor == "Mainline" then
    local spells = w.core.MSUF_Auras3.SpellIndicators
    local attached, methods = {}, w.h.widgets.Methods
    local add, remove = methods.AddMaskTexture, methods.RemoveMaskTexture
    function methods:AddMaskTexture(mask) attached[self] = mask end
    function methods:RemoveMaskTexture(mask) if attached[self] == mask then attached[self] = nil end end
    local effect = { type = "healthtint", color = { .72, .30, .20, .24 } }
    local function Tint()
        local owner = w.env.CreateFrame("Frame", nil, frame)
        function owner:AddPandemicRegion(region)
            self.onHandoff = attached[self._msufA3SpellIndicatorHealthTint]
        end
        assert(spells.BindPandemicFrameEffect(owner, effect, frame))
        return owner, assert(owner._msufA3SpellIndicatorHealthTint)
    end
    local oldFrame, oldVisual = kit.DispelFrameSignature(frame), kit.DispelVisualSignature()
    conf.healthTenths = "split"
    local gapped = Tint()
    assert(gapped.onHandoff and gapped.onHandoff.texture:find("tenths_gap"))
    assert(gapped.onHandoff.allPoints == hp)
    assert(kit.DispelFrameSignature(frame) ~= oldFrame and kit.DispelVisualSignature() ~= oldVisual)
    conf.healthTenths = true
    local square = Tint()
    assert(not square.onHandoff)
    for _, shape in ipairs({ "SLANTED", "ROUNDED" }) do
        conf.frameBarShape, conf.slantedBarDirection = shape, "LEFT_DOWN"
        local owner, tint = Tint()
        local mask = assert(owner.onHandoff, "aura tint overflows " .. shape)
        assert(mask.texture == kit.SurfaceMaskPath(frame))
        assert(tint.allPoints == hp:GetStatusBarTexture())
        assert(mask.allPoints == (kit.RoundedPowerBarsEnabled(frame) and kit.PowerIsEmbedded(frame) and frame or hp))
        assert(not (frame._msufRUF_ClipRequests and frame._msufRUF_ClipRequests[tint]))
        assert(spells.BindPandemicFrameEffect(owner, effect, frame) and attached[tint] == mask)
    end
    locked = true
    local late = w.env.CreateFrame("Frame", nil, frame)
    function late:AddPandemicRegion() error("unmasked combat tint") end
    assert(not spells.BindPandemicFrameEffect(late, effect, frame))
    assert(frame._msufA3PendingTintMask and not late._msufA3SpellIndicatorHealthTint:IsShown())
    locked = false
    local fresh = Tint()
    assert(fresh.onHandoff)
    frame._msufA3PendingTintMask = nil
    methods.AddMaskTexture, methods.RemoveMaskTexture = add, remove
    conf.frameBarShape = "SQUARE"
end

-- Removing the last split track turns the shapes off. A shaped profile must turn
-- them on again, and a square one must turn off what a split track turned on.
do
    local surface, group = w.core.UF.Surface, w.group
    local savedBars, savedModules, saved = db.bars, w.core.MSUF_Modules, { [w.GF.GetConf("raid")] = false }
    for _, config in pairs(db) do
        if type(config) == "table" and config.frameBarShape then saved[config] = config.frameBarShape end
    end
    w.UF.frameList[#w.UF.frameList + 1] = frame
    w.core.MSUF_Modules = { w.core.MSUF_ModulesByKey.roundedUnitframes }
    local function Profile(shape)
        db.bars = { roundedFramesEnabled = shape == "ROUNDED", slantedBarsEnabled = shape == "SLANTED" }
        for config in pairs(saved) do config.frameBarShape = shape == "SLANTED" and shape or nil end
        w.core.MSUF_ApplyModules()
    end
    local function Shaped()
        local unitMasks, groupMasks = frame._msufRUF_MaskedTextures, group._msufRGF_MaskedTextures
        return (unitMasks and unitMasks[hp:GetStatusBarTexture()]) ~= nil,
            (groupMasks and groupMasks[group.health:GetStatusBarTexture()]) ~= nil
    end
    conf.healthTenths = nil
    Profile("SQUARE")
    w.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
    for _, shape in ipairs({ "ROUNDED", "SLANTED" }) do
        conf.healthTenths = "split"
        Profile("SQUARE")
        assert(surface.IsDecoratorActive("RoundedFrames"))
        conf.healthTenths = nil
        kit.RefreshHealthDivisions("target")
        assert(not surface.IsDecoratorActive("RoundedFrames"))
        Profile(shape)
        local unit, raid = Shaped()
        assert(unit and raid, "square frames in a " .. shape .. " profile after the last split track went")
        Profile("SQUARE")
        unit, raid = Shaped()
        assert(not unit and not raid and not surface.IsDecoratorActive("RoundedFrames"))
    end
    conf.healthTenths = "wide"
    kit.RefreshHealthDivisions("target")
    assert(surface.IsDecoratorActive("RoundedFrames"))
    conf.healthTenths = nil
    Profile("SQUARE")
    assert(not surface.IsDecoratorActive("RoundedFrames"), "a square profile kept the shapes of a split track")

    -- A layer painted on square frames asks for the shape a later profile brings.
    local raidConf = w.GF.GetConf("raid")
    local function Layers(clipped)
        conf.texLayerEnabled, conf.texLayerMotion = true, clipped and "SWEEP" or "NONE"
        conf.texLayer2Enabled, conf.texLayer2Motion = true, "NONE"
        conf.texLayer2RoundedClip, conf.texLayer2GradientEnabled = clipped, true
        conf.texLayer3Enabled, conf.texLayer3Motion = true, "NONE"
        layers.Refresh("target")
    end
    local function Clipped()
        local masks, slots = frame._msufRUF_MaskedTextures or {}, frame._msufTexLayers
        return masks[slots[1].tex] ~= nil, masks[slots[2].tex] ~= nil, masks[slots[2].grads.right] ~= nil,
            masks[slots[3].tex] ~= nil
    end
    for _, route in ipairs({ "ROUNDED", "SLANTED", "split raid first" }) do
        Profile("SQUARE")
        locked = true
        Layers(true)
        locked = false
        assert(not w.core.__msufRoundedPending, "a layer without a shape queued work for after combat")
        local moving, static, gradient, plain = Clipped()
        assert(not moving and not static and not gradient and not plain)
        if route == "split raid first" then
            raidConf.healthTenths = "split"
            kit.RefreshHealthDivisions("gf_raid")
        end
        Profile(route == "SLANTED" and route or "ROUNDED")
        moving, static, gradient, plain = Clipped()
        assert(moving and static and gradient, "square texture layer on a shaped bar: " .. route)
        assert(not plain, "clipped a layer that did not ask for it")
        raidConf.healthTenths = nil
    end
    Profile("SQUARE")
    Layers(true)
    Layers(false)
    Profile("ROUNDED")
    local moving, static, gradient = Clipped()
    assert(not moving and not static and not gradient, "a withdrawn wish clipped a layer")
    table.remove(w.UF.frameList)
    db.bars, w.core.MSUF_Modules = savedBars, savedModules
    for config, shape in pairs(saved) do config.frameBarShape = shape or nil end
    w.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
end

local container = w.env.CreateFrame("Frame", nil, frame)
local bar = w.env.CreateFrame("StatusBar", nil, container)
local cp = { container = container, bars = {bar}, modeDescriptor = {}, currentMax = 1 }
db.player.resourceTenths = true
db.bars.slantedClassResources, db.player.slantedBarDirection = true, "LEFT_UP"
kit.UpdateSlantedBarState()
bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
bar._bg = bar:CreateTexture()
cp.bgTex = container:CreateTexture()
w.core.RoundedSurface.ApplyClassPower(cp, true)
locked = true
cp.modeDescriptor.updateKey = "Continuous"
w.core.RoundedSurface.ApplyClassPower(cp, true)
assert(not bar._msufTenths)
assert(w.core.__msufRoundedPending)
locked = false
for _, mode in ipairs({"Continuous", "SignedContinuous", "Stagger", "Rune", "Segmented", "Timer", "Fractional"}) do
    cp.modeDescriptor.updateKey = mode
    w.core.RoundedSurface.ApplyClassPower(cp, true)
    local wanted = mode == "Continuous" or mode == "SignedContinuous" or mode == "Stagger"
    assert(bar._msufTenths:IsShown() == wanted, mode)
    if wanted then
        assert(bar._msufTenths._axis == "LEFT_UP" and container._msufRCPMaskedTextures[bar._msufTenths])
    end
end
cp.modeDescriptor.updateKey = "Continuous"
cp._msufNoTenths = true
w.core.RoundedSurface.ApplyClassPower(cp, true)
assert(not bar._msufTenths:IsShown())
cp._msufNoTenths = false
w.core.RoundedSurface.ApplyClassPower(cp, true)
assert(bar._msufTenths:IsShown())
if flavor == "Mainline" then
    local surface = w.core.UF.PreviewSurfaces.ClassPower
    local bars = { showEleMaelstrom = true, showClassPower = true, classPowerHeight = 12 }
    local sample = { class = "SHAMAN", spec = 1, bars = bars }
    local scene = { root = { parent = w.env.UIParent }, opts = { scale = 1, sample = sample } }
    scene.frame = surface.Create(scene)
    for _, shape in ipairs({"BAR", "CIRCLE", "DIAMOND", "HEX", "BAR"}) do
        bars.classPowerShape = shape
        surface.Paint(scene)
        assert(scene.CP.bars[1]._msufTenths:IsShown() == (shape == "BAR"), shape)
    end
end

-- One undo over several scopes: the last split tracks go together, on the live group frames as well.
do
    local group = w.group
    db.bars = { roundedFramesEnabled = false, slantedBarsEnabled = false }
    for _, config in pairs(db) do
        if type(config) == "table" then config.frameBarShape, config.healthTenths = nil, nil end
    end
    w.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
    local fill = group.hpBar:GetStatusBarTexture()
    local function Split() return group._msufHealthGap and group._msufRGF_MaskedTextures[fill] ~= nil end
    for _, other in ipairs({ "target", "gf_party" }) do
        db.gf_raid.healthTenths, db[other].healthTenths = "split", "split"
        kit.RefreshHealthDivisions("gf_raid")
        kit.RefreshHealthDivisions(other)
        assert(Split(), "raid health was not split")
        local before = w.core.History.CaptureSetterOnlySettings()
        db.gf_raid.healthTenths, db[other].healthTenths = nil, nil
        w.core.History.ResyncSetterOnlySettings(before)
        assert(not kit.IsEnabled(true) and not group._msufHealthGap and not (group._msufRGF_MaskedTextures or {})[fill],
            "undo left the raid health split, together with " .. other)
    end
    local before = w.core.History.CaptureSetterOnlySettings()
    db.gf_raid.healthTenths, db.target.healthTenths = "wide", "wide"
    w.core.History.ResyncSetterOnlySettings(before)
    assert(Split(), "redo left the raid health whole")
end
-- UNIT_PET puts another unit behind the pet frame: a class colored layer takes its color, also when no pet was out before.
do
    local env, UF, pet = w.env, w.core.UF, nil
    local exists, class = env.UnitExists, env.UnitClass
    env.UnitExists = function(unit) if unit == "pet" then return pet ~= nil end return exists(unit) end
    env.UnitClass = function(unit) if unit == "pet" then return pet, pet end return class(unit) end
    db.classColors = { WARRIOR = { r = 0.7, g = 0.6, b = 0.4 }, MAGE = { r = 0.2, g = 0.7, b = 0.9 } }
    db.pet.texLayerEnabled, db.pet.texLayerColorMode = true, "CLASS"
    local own = env.CreateFrame("Button", "MSUF_pet", env.UIParent)
    own.MSUFUnitKey = "pet"
    UF.AttachFrame(own, { scope = "single" })
    UF.frames.pet = own
    UF.Config.Refresh()
    UF.ApplySpec(own, UF.Config.GetSpec("pet"), "MSUF_APPLY", true)
    layers.Refresh("pet")
    for _, token in ipairs({ "WARRIOR", "MAGE" }) do
        pet = token
        w.h:Event("UNIT_PET", "player")
        assert(own._msufTexLayers[1]._msufTexLayerBaseR == db.classColors[token].r, "the pet's layer kept the old class color: " .. token)
    end
    local read, reads = env.UnitClass, 0
    env.UnitClass = function(unit) if unit == "pet" then reads = reads + 1 end return read(unit) end
    w.h:Event("UNIT_TARGET", "pet")
    assert(reads == 0, "a new target of the pet repainted the pet's own layer")
    db.pet.texLayerEnabled = false
    layers.Refresh("pet")
    reads = 0
    w.h:Event("UNIT_PET", "player")
    assert(reads == 0, "a disabled layer still follows a new pet")
    env.UnitExists, env.UnitClass, UF.frames.pet, db.classColors = exists, class, nil, nil
end
-- A new class color reaches a class colored layer together with the bars, from the Colors page and from a scoped request.
do
    local env, core = w.env, w.core
    local class, exists = env.UnitClass, env.UnitExists
    env.UnitClass = function(unit) if unit == "target" then return "Mage", "MAGE", 8 end return class(unit) end
    env.UnitExists = function(unit) if unit == "target" then return true end return exists(unit) end
    conf = db.target
    for _, slot in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do conf[slot .. "Enabled"] = false end
    conf.texLayerEnabled, conf.texLayerColorMode, conf.texLayerVisibility = true, "CLASS", "ALWAYS"
    db.classColors = { MAGE = { r = 0.2, g = 0.7, b = 0.9 } }
    core.UF.Config.Refresh()
    layers.Refresh("target")
    local layer = frame._msufTexLayers[1]
    assert(layer:IsShown() and layer._msufTexLayerBaseR == 0.2, "the class colored layer was not painted")
    local colors = core._colorsAPI
    colors.SetClassColor("MAGE", 0.4, 0.5, 0.6)
    w.h:RunTimers()
    assert(layer._msufTexLayerBaseR == 0.4 and layer._msufTexLayerBaseB == 0.6, "an edited class color missed the layer")
    colors.ResetAllClassColors()
    w.h:RunTimers()
    local stock = core.UF.Config.ClassColor("MAGE")
    assert(stock ~= 0.4 and layer._msufTexLayerBaseR == stock, "reset class colors missed the layer")
    db.classColors = { MAGE = { r = 0.3, g = 0.5, b = 0.6 } }
    core.ApplyService.RequestColors("MSUF2_COLORS", "target")
    w.h:RunTimers()
    assert(layer._msufTexLayerBaseR == 0.3, "a scoped color request missed the layer")
    locked = true
    w.h:EnterCombat()
    colors.SetClassColor("MAGE", 0.8, 0.5, 0.6)
    w.h:RunTimers()
    assert(layer._msufTexLayerBaseR == 0.3, "a class color was applied in combat")
    locked = false
    w.h:LeaveCombat()
    w.h:RunTimers()
    assert(layer._msufTexLayerBaseR == 0.8, "the class color edited in combat missed the layer afterwards")
    local paints, setColor = 0, layer.tex.SetVertexColor
    layer.tex.SetVertexColor = function(...) paints = paints + 1 return setColor(...) end
    core.UF.RefreshColors()
    assert(paints == 0, "an unchanged class color repainted the layer")
    layer.tex.SetVertexColor = nil
    env.UnitClass, env.UnitExists, db.classColors = class, exists, nil
end
-- A hidden layer can first match its target after lockdown, including after a change of parent.
do
    local UF, player = w.core.UF, w.env.CreateFrame("Button", nil, w.env.UIParent)
    local oldFrame, oldConf = UF.frames.player, db.player
    player.MSUFUnitKey = "player"
    local normal = assert(UF.EnsureHealthVisualRoot(player))
    local settings = { texLayerFollowFrameAlpha = false, texLayerTargetOnly = true, texLayerVisibility = "ALWAYS" }
    UF.frames.player, db.player = player, settings
    layers.Refresh("player")
    assert(not player._msufHealthIndependentVisualRoot and not player._msufPreparedIndependentRoot, "disabled layer created a parent")
    settings.texLayerEnabled, settings.texLayerFollowFrameAlpha = true, true
    layers.Refresh("player")
    assert(not player._msufHealthIndependentVisualRoot and not player._msufPreparedIndependentRoot, "following layer created a parent")
    local load = UF.elements.LoadConditions
    local spec = { unit = "player", enabled = true, load = { active = true, showWhenInjured = true } }
    player.MSUFSpec = spec
    load.Apply(player, spec)
    local tick = load.SelectEventUpdate(player, spec, "UNIT_HEALTH")
    local function CheckIdle(enabled, follow)
        settings.texLayerEnabled, settings.texLayerFollowFrameAlpha = enabled, follow
        layers.Refresh("player")
        w:StartCounting()
        tick(player)
        local calls = w:StopCounting()
        assert(calls.SetAlpha == 1, "unused texture parent received a health alpha write")
    end
    CheckIdle(true, false)
    CheckIdle(false, false)
    CheckIdle(true, true)
    local oldPct = w.S.pct
    w.S.pct = 1
    tick(player)
    assert(normal:GetAlpha() == 0, "full health must hide the normal parent")
    for _, follow in ipairs({ false, true, false }) do
        settings.texLayerFollowFrameAlpha = follow
        layers.Refresh("player")
        w.h:EnterCombat()
        locked, targetingPlayer = true, true
        w.h:Event("PLAYER_TARGET_CHANGED")
        local layer = player._msufTexLayers and player._msufTexLayers[1]
        assert(layer and layer:IsShown(), "first target in combat missed the hidden layer")
        local parent = follow and normal or assert(player._msufHealthIndependentVisualRoot)
        assert(layer:GetParent() == parent and parent:GetParent() == player, "wrong alpha parent")
        assert(layer:GetFrameLevel() == layer._msufTexLayerLevel, "wrong level after changing parent")
        assert(parent:GetAlpha() == 0, "target bypassed the full-health condition")
        w.S.pct = 0.5
        tick(player)
        assert(parent:GetAlpha() == 1, "injured target did not reveal the texture")
        w.S.pct = 1
        tick(player)
        locked = false
        w.h:LeaveCombat()
        assert(layer:IsShown(), "target lost on leaving combat")
        targetingPlayer = false
        w.h:Event("PLAYER_TARGET_CHANGED")
        assert(not layer:IsShown(), "old target kept its layer")
    end
    w.S.pct = oldPct
    UF.frames.player, db.player = oldFrame, oldConf
    layers.Refresh("player")
end
print("PASS idle texture motion and fixed tenths", flavor)
