-- Range fade "Affects: Health" fades every health layer of a member; leaving it, or turning the fade off,
-- brings each layer back to its own opacity.
-- Usage: lua group_range_fade_layers_smoke.lua <repoRoot> <flavor>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local inRange, secret, w, rangeQueries = true, true, nil, 0
local function RangeValue()
    if w and secret then return w.Secrets.New("boolean") end
    return inRange
end
local opaque, rangeClient, tagged = nil, nil, flavor == "Mainline"
-- A 12.2 client with capabilities may refuse a secret as a colour channel.
local refused, fxClient = false, nil
local function Refuses(...)
    for i = 1, refused and select("#", ...) or 0 do
        if w.Secrets.IsSecret((select(i, ...))) then return true end
    end
    return false
end
w = World.New(root, flavor, { beforeFile = function(path, env)
    -- Only the range module is under test. Other modules use the legacy
    -- color-curve mock from health_tick_world.
    if rangeClient then
        rangeClient.SecretCaps, rangeClient.HasSecretCaps, rangeClient = nil, nil, nil
    end
    if tagged and path:find("MSUF_UF_Group_RangeFade.lua", 1, true) then
        local client = env.MSUF_NS.Client
        rangeClient = client
        client.SecretCaps = { Toggle = 16 }
        client.HasSecretCaps = function(value, cap)
            return cap == 16 and not rawequal(value, opaque)
        end
    end
    if fxClient then fxClient.CanUseColor, fxClient = nil, nil end
    if tagged and path:find("MSUF_UF_Elements_LossFx.lua", 1, true) then
        fxClient = env.MSUF_NS.Client
        fxClient.CanUseColor = function(...) return not Refuses(...) end
    end
    env.UnitInRange = function()
        rangeQueries = rangeQueries + 1
        return RangeValue(), true
    end
    env.UnitIsVisible = function() return true end
    env.UnitPhaseReason = function() end
    rawset(env.Enum, "StatusBarInterpolation", { Immediate = 0, ExponentialEaseOut = 1 })
end })
local frame, GF, methods = w.group, w.GF, w.h.widgets.Methods
-- What the player sees per region: the client resolves a boolean write by the real range state.
local shown, writes = {}, 0
local otherBar, otherWrites = GF.FrameForUnit("raid2").hpBar, 0
local SetAlpha, SetAlphaFromBoolean = methods.SetAlpha, methods.SetAlphaFromBoolean
function methods:SetAlpha(alpha)
    shown[self], writes = alpha, writes + 1
    return SetAlpha(self, alpha)
end
function methods:SetAlphaFromBoolean(value, whenTrue, whenFalse)
    if opaque then assert(not rawequal(value, opaque), "opaque event reached native alpha") end
    if self == otherBar then otherWrites = otherWrites + 1 end
    if w.Secrets.IsSecret(value) then value = inRange end
    shown[self], writes = value and whenTrue or whenFalse, writes + 1
    SetAlpha(self, shown[self])
    return SetAlphaFromBoolean(self, value, whenTrue, whenFalse)
end
-- A texture has one opacity: the fourth value of its colour writes it as well, and without one it may be full again.
local SetVertexColor = methods.SetVertexColor
function methods:SetVertexColor(r, g, b, a)
    assert(not Refuses(r, g, b, a), "a refused secret reached a texture's colour")
    -- A secret opacity is the one this texture answered itself.
    if not w.Secrets.IsSecret(a) then shown[self] = a or 1 end
    return SetVertexColor(self, r, g, b, a)
end
local SetStatusBarColor = methods.SetStatusBarColor
function methods:SetStatusBarColor(r, g, b, a)
    assert(not Refuses(r, g, b, a), "a refused secret reached a bar's colour")
    if a ~= nil and not w.Secrets.IsSecret(a) then shown[self:GetStatusBarTexture()] = a end
    return SetStatusBarColor(self, r, g, b, a)
end
-- The health background with everything it sits in, up to its member's frame.
local function Background(member)
    local region, alpha = member.hpBarBG, 1
    while region ~= member do region, alpha = region:GetParent(), alpha * (shown[region] or 1) end
    return alpha
end

-- GetAlpha answers the opacity on screen, as a secret value where a secret range chose it.
function methods:GetAlpha()
    if secret and self.alphaBoolean ~= nil then return w.Secrets.New("number") end
    return shown[self] or 1
end

local conf = GF.GetConf("raid")
conf.hpBarAlpha, conf.hpBgAlpha, conf.rangeFadeAlpha, conf.healthGainStyle, conf.healthLossStyle = 0.6, 0.5, 0.4, "sweep", "chunked"
conf.healthEdgeStyle = "splash"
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
    local out = { frame = frame, bar = frame.hpBar, fill = frame.hpBar:GetStatusBarTexture(),
        incoming = frame.incomingHealBar:GetStatusBarTexture(),
        absorb = frame.absorbBar:GetStatusBarTexture(), stripes = frame.absorbBar._msufFillOverlay,
        healAbsorb = frame.healAbsorbBar:GetStatusBarTexture() }
    for i, part in ipairs(frame._msufHealthFxRegions) do out["part" .. i] = part end
    for name, region in pairs(out) do out[name] = shown[region] or 1 end
    if frame.healthLossTrail then
        out.loss = (shown[frame.healthLossTrail] or 1) * (shown[frame.healthLossTrail:GetStatusBarTexture()] or 1)
    else out.loss = 1 end
    out.background = Background(frame)
    -- The bright edge of a shield larger than the missing health: its frames inside the member fade it.
    out.glow = 1
    local holder = frame.overAbsorbGlowBar
    while holder ~= frame do out.glow, holder = out.glow * (shown[holder] or 1), holder:GetParent() end
    return out
end
local function Expect(label, factor)
    local now = Layers()
    for name, own in pairs({ frame = 1, bar = 1, fill = 0.6, loss = 0.6, background = 0.5, incoming = 0.6,
        absorb = 0.6, stripes = 0.6, healAbsorb = 0.6, glow = 0.6, part1 = 0.6 }) do
        local want = own
        if name ~= "frame" and name ~= "fill" then want = own * (factor or 1) end
        assert(math.abs(now[name] - want) < 1e-6, ("%s %s: %s: %s is at %s, not %s"):format(flavor, secret and "secret" or "plain",
            label, name, now[name], want))
    end
end
-- A hit starts the effects of the style: out of range they show the faded opacity.
local function HitOutOfRange(style)
    w:Fire(frame, "raid1", "UNIT_MAXHEALTH")
    w.S.pct = w.S.pct - 0.1
    w:Fire(frame, "raid1", "UNIT_HEALTH")
    assert(frame.healthEdgeFx:IsShown() and frame.healthLossTrail:IsShown(), "the hit started no effects")
    for _, part in ipairs(frame._msufHealthFxRegions) do
        local want = 0.24 * (part._msufFxStrength or 1)
        assert(math.abs((shown[part] or 1) - want) < 1e-6, ("%s %s%s: a %s hit out of range shows an effect at %s, not %s"):format(
            flavor, refused and "refused " or "", secret and "secret" or "plain", style, shown[part] or 1, want))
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
    if tagged and protected then
        local before = rangeQueries
        opaque, inRange = w.Secrets.New("boolean"), false
        w:Fire(frame, "raid1", "UNIT_IN_RANGE_UPDATE", opaque)
        assert(rangeQueries == before + 1, "an opaque range event must refresh just its own unit")
        Expect("opaque event, qualified range query", 0.4)
        opaque = nil
        Range(true)
    end
    Range(false)
    Expect("Affects Health, out of range", 0.4)
    w.S.pct = 0.3 -- the background's colour follows the health
    w:Fire(frame, "raid1", "UNIT_HEALTH")
    Expect("Affects Health, hurt out of range", 0.4)
    w.S.pct = 0.6
    w:Fire(frame, "raid1", "UNIT_HEALTH")
    for _, style in ipairs({ "chunked", "drop" }) do
        conf.healthLossStyle = style
        Apply("health")
        HitOutOfRange(style)
        refused = tagged and protected
        if refused then HitOutOfRange(style) end
        refused = false
    end
    conf.healthLossStyle = "chunked"
    Apply("health")
    w.S.pct = 0.6
    w:Fire(frame, "raid1", "UNIT_HEALTH")
    local before = rangeQueries
    GF.RefreshColors("raid")
    w.h:RunTimers()
    assert(rangeQueries == before, "a color refresh sampled range again")
    Expect("color refresh out of range", 0.4)
    conf.alphaExcludePredictionBars = true
    GF.RefreshColors("raid")
    w.h:RunTimers()
    local layers = Layers()
    assert(layers.absorb == 0.4 and layers.incoming == 0.4 and layers.part1 == 0.24,
        "color refresh lost the separate health and prediction opacities")
    conf.alphaExcludePredictionBars = false
    GF.RefreshColors("raid")
    w.h:RunTimers()
    Expect("restored prediction opacity", 0.4)
    -- At full health opacity no other element writes these layers after the colors.
    conf.hpBarAlpha = 1
    Apply("health")
    local faded = Layers()
    GF.RefreshColors("raid")
    w.h:RunTimers()
    local painted = Layers()
    assert(faded.loss == 0.4 and painted.loss == 0.4 and math.abs(faded.part1 - painted.part1) < 1e-6,
        ("a color refresh at full health opacity dropped the range fade: loss %s, effect %s"):format(painted.loss, painted.part1))
    conf.hpBarAlpha = 0.6
    Apply("health")
    Expect("restored health opacity", 0.4)
    Range(true)
    Expect("color refresh followed by return to range")
    Range(false)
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

-- Per-style strength and a range fade are separate multipliers. Keep the
-- fixture part's colour alpha neutral so this checks the runtime alpha path.
do
    local part = assert(frame._msufHealthFxRegions and frame._msufHealthFxRegions[1], "no health effect part to test")
    local previousStrength = part._msufFxStrength
    part._msufFxStrength = 0.8
    conf.hpBarAlpha = 1
    GF.InvalidateCompiledSpecs("raid")
    assert(w.UF.ApplySpec(frame, GF.CompileSpec("raid", frame, "raid1"), "MSUF_APPLY", true))
    Apply("health")
    Range(false)
    assert(math.abs((shown[part] or 1) - 0.32) < 1e-6,
        "0.8 style strength did not compose with the 0.4 out-of-range fade")
    Range(true)
    assert(math.abs((shown[part] or 1) - 0.8) < 1e-6,
        "the style strength did not return to 0.8 in range")
    part._msufFxStrength = previousStrength
    conf.hpBarAlpha = 0.6
    GF.InvalidateCompiledSpecs("raid")
    assert(w.UF.ApplySpec(frame, GF.CompileSpec("raid", frame, "raid1"), "MSUF_APPLY", true))
end

-- A member who joins later gets a new button that no settings change has painted again.
Range(true)
for index, layer in ipairs({ "frame", "health" }) do
    Apply(layer)
    local unit = "raid" .. 5 + index
    w.h:SetRaid(5 + index)
    w.h:Event("GROUP_ROSTER_UPDATE")
    w.h:RunTimers()
    local seen = Background(assert(GF.FrameForUnit(unit), "no button for " .. unit))
    assert(seen == 0.5, ("%s Affects %s: the background of a new member is at %s, not at the configured 0.5"):format(flavor, layer, seen))
end

-- A range-only write on another member must not count as a health fade to release on the next apply.
conf.healthFadeEnabled = false
for _, protected in ipairs({ true, false }) do
    secret = protected
    Apply("health")
    Range(false)
    Apply("health")
    otherWrites = 0
    Apply("health")
    assert(shown[otherBar] == 0.4 and otherWrites <= (secret and 2 or 1),
        "raid2 repeated a range-only opacity on refresh: " .. otherWrites)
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
local visuals = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Visuals.lua"
local stop = w.Secrets.Watch(visuals, { strict = true })
Range(false)
local violations = stop()
assert(#violations == 0, table.concat(violations, "\n"))
assert(shown[frame.hpBar] == 0.4, "secret health did not preserve the range fade")
w.S.secret = false

-- Leaving the fade must restore the bar even if another visual keeps the element enabled.
w.S.pct = 1
for _, mode in ipairs({ "none", "frame", "health" }) do
    local layer = mode == "health" and mode or "frame"
    local range = mode ~= "none"
    local base = mode == "health" and 0.4 or 1
    conf.healthFadeEnabled, conf.healthFadeAlpha = true, 0.5
    Apply(layer, range)
    Range(false)
    w:Fire(frame, "raid1", "UNIT_HEALTH")
    assert(shown[frame.hpBar] == base * 0.5, mode .. " missing fade before disable")
    conf.healthFadeEnabled = false
    Apply(layer, range)
    assert(shown[frame.hpBar] == base, mode .. " kept the faded opacity after disable")
    conf.healthFadeEnabled = true
    Apply(layer, range)
    assert(shown[frame.hpBar] == base * 0.5, mode .. " did not fade again")
    conf.healthFadeAlpha = 1
    Apply(layer, range)
    assert(shown[frame.hpBar] == base, mode .. " kept the fade at 100% opacity")
    Range(true)
end

-- A color-only refresh does not run GroupRangeFade, so the existing boolean still owns the range factor.
conf.healthFadeAlpha = 0.5
Apply("health")
Range(false)
assert(shown[frame.hpBar] == 0.2)
conf.healthFadeEnabled = false
stop = w.Secrets.Watch(visuals, { strict = true })
GF.RefreshColors("raid")
w.h:RunTimers()
violations = stop()
assert(#violations == 0, table.concat(violations, "\n"))
assert(shown[frame.hpBar] == 0.4, "a partial apply did not return the bar to its range opacity")
conf.healthFadeEnabled = true
Range(true)
Apply("frame", false)
local spec = frame.MSUFSpec
assert(shown[frame.hpBar] == 0.5)

-- B1-1: Prediction-only refresh calls RecomposePredictionAlpha(frame) with hpAlpha == nil.
-- While Affects Health boolean range fade is active, healthLossTrail must not arithmetic-crash on nil hpAlpha.
do
    conf.healthFadeEnabled = false
    Apply("health", true)
    for _, protected in ipairs({ false, true }) do
        secret = protected
        Range(false)
        w.UF.RefreshPredictionBars("gf_raid", nil, true)
        assert(frame._msufGFRangeHealthBoolIn ~= nil, "boolean health range state should stay armed")
    end
    Range(true)
end
for _, key in ipairs({ "healthFadeEnabled", "targetIndicator", "focusIndicator", "deadBgEnabled", "debuffStripeEnabled", "nameBarEnabled" }) do
    spec.group[key] = false
end
assert(w.UF.ApplySpec(frame, spec, "MSUF_APPLY", { GroupVisuals = true }))
assert(not frame._msufActiveElements.GroupVisuals and shown[frame.hpBar] == 1, "disabling GroupVisuals left the bar faded")

-- The whole-frame fades (range, offline, out of combat) stay when only the colors are painted again. A bar opacity
-- below 100% puts the frame through the opacity element on every color refresh.
local function Colors()
    GF.RefreshColors("raid")
    w.h:RunTimers()
end
local function ExpectFrame(label, want)
    assert(shown[frame] == want, ("%s %s: %s: the frame is at %s, not %s"):format(flavor, secret and "secret" or "plain",
        label, tostring(shown[frame]), want))
end
for _, fadeIn in ipairs({ false, true }) do
    conf.fadeInOnShow = fadeIn
    local suffix = fadeIn and " (with Fade in on show)" or ""
    for _, protected in ipairs({ true, false }) do
        secret = protected
        Apply("frame")
        Range(false)
        ExpectFrame("out of range" .. suffix, 0.4)
        Colors()
        ExpectFrame("color refresh out of range" .. suffix, 0.4)
        Range(true)
        Colors()
        ExpectFrame("back in range" .. suffix, 1)
    end
    conf.offlineFadeEnabled, conf.offlineAlpha, w.S.connected = true, 0.5, false
    Apply("frame", false)
    ExpectFrame("offline member" .. suffix, 0.5)
    Colors()
    ExpectFrame("color refresh of an offline member" .. suffix, 0.5)
    conf.offlineFadeEnabled, w.S.connected = false, true
    conf.oocFadeEnabled, conf.oocFadeAlpha = true, 0.3
    Apply("frame", false)
    ExpectFrame("out of combat" .. suffix, 0.3)
    Colors()
    ExpectFrame("color refresh out of combat" .. suffix, 0.3)
    conf.oocFadeEnabled = false
    Apply("frame", false)
    ExpectFrame("every fade off" .. suffix, 1)
end
print("group_range_fade_layers_smoke: ok " .. flavor)
