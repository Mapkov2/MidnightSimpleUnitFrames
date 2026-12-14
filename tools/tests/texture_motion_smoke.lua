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
