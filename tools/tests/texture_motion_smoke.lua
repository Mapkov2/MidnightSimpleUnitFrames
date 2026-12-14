-- Idle texture motion must not enlist the health driver or restart on health writes.
local root, flavor = arg[1], arg[2] or "Mainline"
local locked = false
local w = dofile(root .. "/tools/tests/health_tick_world.lua").New(root, flavor, {
    beforeFile = function(_, env)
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
print("PASS idle texture motion and fixed tenths", flavor)
