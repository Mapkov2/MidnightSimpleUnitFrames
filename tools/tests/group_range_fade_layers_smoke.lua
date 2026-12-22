-- Range fade "Affects: Health" fades every health layer of a member; leaving it, or turning the fade off,
-- brings each layer back to its own opacity.
-- Usage: lua group_range_fade_layers_smoke.lua <repoRoot> <flavor>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local inRange, secret, w = true, true, nil
local function RangeValue()
    if w and secret then return w.Secrets.New("boolean") end
    return inRange
end
w = World.New(root, flavor, { beforeFile = function(_, env)
    env.UnitInRange = function() return RangeValue(), true end
    env.UnitIsVisible = function() return true end
    env.UnitPhaseReason = function() end
    rawset(env.Enum, "StatusBarInterpolation", { Immediate = 0, ExponentialEaseOut = 1 })
end })
local frame, GF, methods = w.group, w.GF, w.h.widgets.Methods
-- What the player sees per region: the client resolves a boolean write by the real range state.
local shown, writes = {}, 0
local SetAlpha, SetAlphaFromBoolean = methods.SetAlpha, methods.SetAlphaFromBoolean
function methods:SetAlpha(alpha)
    shown[self], writes = alpha, writes + 1
    return SetAlpha(self, alpha)
end
function methods:SetAlphaFromBoolean(value, whenTrue, whenFalse)
    if w.Secrets.IsSecret(value) then value = inRange end
    shown[self], writes = value and whenTrue or whenFalse, writes + 1
    return SetAlphaFromBoolean(self, value, whenTrue, whenFalse)
end

local conf = GF.GetConf("raid")
conf.hpBarAlpha, conf.rangeFadeAlpha, conf.healthGainStyle = 0.6, 0.4, "sweep"
w.S.absorb, w.S.incoming = 0.3, 0.1
GF.InvalidateCompiledSpecs("raid")
assert(w.UF.ApplySpec(frame, GF.CompileSpec("raid", frame, "raid1"), "MSUF_APPLY", true))
local function Apply(layer, enabled)
    conf.rangeFadeLayerMode, conf.rangeFadeEnabled = layer, enabled ~= false
    GF.RefreshVisuals("raid", GF.DIRTY_VISUAL)
    w.h:RunTimers()
end
local function Range(value)
    inRange = value
    w:Fire(frame, "raid1", "UNIT_IN_RANGE_UPDATE", RangeValue())
end
local function Layers()
    local out = { frame = frame, bar = frame.hpBar, fill = frame.hpBar:GetStatusBarTexture(), background = frame.bg,
        barBackground = frame.hpBarBG, incoming = frame.incomingHealBar:GetStatusBarTexture(),
        absorb = frame.absorbBar:GetStatusBarTexture(), stripes = frame.absorbBar._msufFillOverlay,
        healAbsorb = frame.healAbsorbBar:GetStatusBarTexture() }
    for i, part in ipairs(frame._msufHealthFxRegions) do out["part" .. i] = part end
    for name, region in pairs(out) do out[name] = shown[region] or 1 end
    return out
end
local function Expect(label, factor)
    local now = Layers()
    for name, own in pairs({ frame = 1, bar = 1, fill = 0.6, background = 1, barBackground = 1, incoming = 0.6,
        absorb = 0.6, stripes = 0.6, healAbsorb = 0.6, part1 = 0.6 }) do
        local want = own
        if name ~= "frame" and name ~= "fill" then want = own * (factor or 1) end
        assert(math.abs(now[name] - want) < 1e-6, ("%s %s: %s: %s is at %s, not %s"):format(flavor, secret and "secret" or "plain",
            label, name, now[name], want))
    end
end

for _, protected in ipairs({ true, false }) do
    secret = protected
    Apply("frame")
    w:Prime(frame, "raid1")
    Range(true)
    Expect("Affects Frame, in range")
    Apply("health")
    Range(false)
    Apply("frame")
    Range(true)
    w:Fire(frame, "raid1", "UNIT_HEALTH")
    Expect("Affects Health to Frame while out of range")

    -- The settings (or a reload) may meet a member who is already out of range.
    Range(false)
    Apply("health")
    Expect("Affects Health, applied out of range", 0.4)
    Range(true)
    Expect("Affects Health, back in range")
    Range(false)
    Expect("Affects Health, out of range", 0.4)
    Apply("health", false)
    Expect("range fade off while out of range")

    Apply("frame")
    writes = 0
    Apply("frame")
    local first = writes
    writes = 0
    Apply("frame")
    assert(writes == first, "an unchanged refresh wrote more opacities: " .. first .. " -> " .. writes)
end

-- The health fade owns the same bar opacity. It must come back over the restored bar.
conf.healthFadeEnabled, conf.healthFadeThreshold, conf.healthFadeAlpha = true, 10, 0.5
Apply("frame")
w:Fire(frame, "raid1", "UNIT_HEALTH")
assert(shown[frame.hpBar] == 0.5, "the health fade did not start")
conf.healthFadeEnabled = false
Apply("health")
conf.healthFadeEnabled = true
Apply("frame")
w:Fire(frame, "raid1", "UNIT_HEALTH")
assert(shown[frame.hpBar] == 0.5, "the health fade was lost over the restored bar")

-- UnitHealthPercent without a curve returns a fraction. Apply and range changes have no health event seed.
conf.healthFadeThreshold, w.S.pct = 95, 0.95
Range(true)
Apply("health")
assert(shown[frame.hpBar] == 0.5, "a member at the threshold did not fade on apply")
for _, protected in ipairs({ false, true }) do
    secret = protected
    Range(false)
    assert(shown[frame.hpBar] == 0.2, "range change dropped the threshold fade")
    Range(true)
    assert(shown[frame.hpBar] == 0.5, "in-range member lost the threshold fade")
end
w.S.pct = 0.94
Apply("health")
assert(shown[frame.hpBar] == 1, "a member below the threshold faded")
w.S.secret = true
local stop = w.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Visuals.lua")
Range(false)
local violations = stop()
assert(#violations == 0, table.concat(violations, "\n"))
assert(shown[frame.hpBar] == 0.4, "secret health did not preserve the range fade")
w.S.secret = false
print("group_range_fade_layers_smoke: ok " .. flavor)
