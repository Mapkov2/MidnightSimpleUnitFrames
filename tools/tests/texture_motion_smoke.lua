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
-- Dispatch visibility scripts down the shown subtree, including when a parent hides.
local M = w.h.widgets.Methods
local function Visible(widget)
    while widget do
        if not widget.shown then return false end
        widget = widget.parent
    end
    return true
end
local function FireVisibility(widget, script)
    local handler = widget.scripts[script]
    if handler then handler(widget) end
    for _, child in ipairs(widget.children) do
        if child.parent == widget and child.shown then FireVisibility(child, script) end
    end
end
M.IsVisible = Visible
function M:SetShown(shown)
    local before = Visible(self)
    self.shown = not not shown
    if before ~= Visible(self) then FireVisibility(self, shown and "OnShow" or "OnHide") end
end
function M:Hide() self:SetShown(false) end
function M:Show() self:SetShown(true) end
w.env.UIParent.shown = true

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
do
    local old = w.env.MSUF_DB.target
    local trial = {}
    for key, value in pairs(old) do trial[key] = value end
    w.env.MSUF_DB.target = trial
    local path = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\msuf_texlayer_"
    trial.texLayerSourceMode, trial.texLayerCustomTexturePath = "PACK", path .. "midnight_vector.png"
    trial.texLayerAnchorTarget, trial.texLayerSizeMode = "HEALTH_FIT", "MANUAL"
    trial.texLayerWidth, trial.texLayerHeight = 17, 7
    trial.texLayerOffsetX, trial.texLayerOffsetY = 250, -90
    local bar = frame.hpBar
    local bw, bh = bar:GetWidth(), bar:GetHeight()
    bar:SetSize(335, 36)
    layers.Refresh("target")
    local point, parent, relative, x, y = holder:GetPoint(1)
    assert(parent == bar and point == "CENTER" and relative == "CENTER", "fit must use the whole HP track")
    assert(holder:GetWidth() > 385 and holder:GetWidth() < 430 and holder:GetHeight() < 175 and holder:GetHeight() > 100)
    assert(holder.joint and holder.joint:IsShown() and holder.joint:GetTexture():find("_joint.png", 1, true))
    assert(math.abs(x) < 10 and math.abs(y) < 4 and not holder.scripts.OnUpdate)
    local fill = bar:GetStatusBarTexture()
    local original = assert(frame._msufArtBound[fill])
    assert(original:GetTexture():find("midnight_vector_0.png", 1, true))
    do
        -- A fill effect never displaces explicitly selected artwork.
        local faults = {}
        local function check(ok, label) if not ok then faults[#faults+1] = label end end
        local saved = trial.texLayerMotion
        trial.texLayerMotion = "SWEEP"
        Apply()
        local overlay = holder.fillEffect
        check(holder.tex:GetTexture() == trial.texLayerCustomTexturePath and holder.joint:IsShown(), "artwork replaced")
        check(frame._msufArtBound and frame._msufArtBound[fill] and overlay and frame._msufArtBound[overlay.tex], "lost HP contour")
        check(overlay and overlay.motion.group:IsPlaying() and not overlay.scripts.OnUpdate, "missing independent sweep")
        trial.texLayerMotion = saved
        Apply()
        check(not overlay or (not overlay:IsShown() and not overlay.motion.group:IsPlaying()
            and not frame._msufArtBound[overlay.tex]), "stale sweep after Off")
        trial.texLayerVisibility = "FADE_OOC"
        trial.texLayerTransition, trial.texLayerTransitionSpeed = "LEFT", 2
        layers.Refresh("target")
        local fade = holder._msufFade
        local dispatch = w.UF.Decorators.TextureLayer.OnEvent
        dispatch(nil, "PLAYER_REGEN_DISABLED")
        check(fade.slide and fade.slide:GetDuration() == .1 and fade.blend:GetDuration() == .1, "no native exit")
        fade.group:Stop()
        fade.group:GetScript("OnFinished")(fade.group)
        dispatch(nil, "PLAYER_REGEN_ENABLED")
        check(fade.slide and fade.slide:GetDuration() == .18 and fade.blend:GetDuration() == .18, "no native entrance")
        trial.texLayerVisibility, trial.texLayerTransition, trial.texLayerTransitionSpeed = "ALWAYS", nil, nil
        layers.Refresh("target")
        local kit = w.core.RoundedSurfaceKit
        trial.healthTenths = "angled"
        local cut = kit.HealthGapPath(frame, trial)
        check(cut and cut:find("_angled.png", 1, true), "no slanted segments")
        trial.healthTenths = nil
        trial.texLayerNameBanner = true
        Apply()
        local banner = frame._msufNameBanner
        check(banner and banner:IsShown() and banner.stripe:IsShown(), "missing name banner")
        local mode,r,g,b=trial.nameColorMode,trial.nameColorR,trial.nameColorG,trial.nameColorB
        trial.nameColorMode,trial.nameColorR,trial.nameColorG,trial.nameColorB="CUSTOM",1,1,1
        Apply()
        check(banner.dark and banner:GetFrameLevel()>bar:GetFrameLevel(), "default white label has no contrast")
        trial.nameColorR,trial.nameColorG,trial.nameColorB=.04,.08,.14
        Apply()
        check(not banner.dark, "dark label needs light ribbon")
        trial.nameColorMode,trial.nameColorR,trial.nameColorG,trial.nameColorB=mode,r,g,b
        trial.showName = false
        Apply()
        check(not banner:IsShown(), "banner without a name")
        trial.showName = true
        local parent = frame._msufHealthVisualRoot
        frame._msufHealthVisualRoot = w.env.CreateFrame("Frame", nil, frame)
        local clip = frame._msufNameClipFrame
        frame._msufNameClipFrame = w.env.CreateFrame("Frame", nil, frame)
        Apply()
        check(banner:GetParent() == frame._msufHealthVisualRoot, "banner ignores root")
        check(select(2,banner.strip:GetPoint(1)) == frame._msufNameClipFrame, "oversized label")
        frame._msufHealthVisualRoot, frame._msufNameClipFrame = parent, clip
        trial.texLayerVisibility = "FADE_OOC"
        layers.PaintSample(frame, "target", 40, 100, "MAGE", trial)
        check(holder._msufFade and holder._msufFade:IsShown(), "dormant preview after reattach")
        frame._msufSceneHP, frame._msufTexturePreviewConf, frame._msufSceneClass = nil,nil,nil
        trial.texLayerVisibility = "FADE_COMBAT"
        layers.Refresh("target")
        local inverse = holder._msufFade
        check(inverse and inverse.goal == 0, "combat-only idle")
        w.env.MSUF_UnitEditModeActive=true
        Apply()
        check(inverse and inverse.goal == 1 and inverse:IsShown(), "invisible in edit mode")
        w.env.MSUF_UnitEditModeActive=false
        Apply()
        dispatch(nil, "PLAYER_REGEN_DISABLED")
        check(inverse and inverse.goal == 1 and inverse:IsShown(), "combat-only enter")
        dispatch(nil, "PLAYER_REGEN_ENABLED")
        trial.texLayerVisibility = "ALWAYS"
        layers.Refresh("target")
        check(w.UF.Shared.NormalizePortraitShape("SHIELD") == "SHIELD", "shield portrait option")
        trial.texLayerNameBanner = nil
        Apply()
        check(not banner or not banner:IsShown(), "banner persisted after reset")
        assert(#faults == 0, table.concat(faults, ", "))
    end
    local width, height = holder:GetWidth(), holder:GetHeight()
    trial.texLayerMirrorH, trial.texLayerMirrorV = true, true
    bar:SetSize(670, 72)
    Apply()
    local _, _, _, mx, my = holder:GetPoint(1)
    assert(frame._msufArtBound[fill] == original and original:GetTexture():find("midnight_vector_3.png", 1, true))
    assert(mx == -2*x and my == -2*y and holder:GetWidth() == 2*width and holder:GetHeight() == 2*height)
    bar:SetSize(bw, bh)
    local function SameCost()
        assert(not frame._msufTexLayerHealthMask and not holder.scripts.OnUpdate)
        local calls = HealthCalls()
        for api, count in pairs(calls) do assert(static[api] == count, api .. " extra cost") end
        for api, count in pairs(static) do assert(calls[api] == count, api .. " changed") end
    end
    Apply()
    SameCost()
    -- Only a real embedded power track shares the frame opening.
    local spec, previousBar, previousBG = frame.MSUFSpec, frame.targetPowerBar, frame.powerBarBG
    local oldPower, missing = spec.power, frame._msufPowerResourceMissing
    local power = w.env.CreateFrame("StatusBar", nil, frame)
    power:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local powerFill = assert(power:GetStatusBarTexture())
    frame.targetPowerBar, frame.powerBarBG = power, power:CreateTexture(nil, "BACKGROUND")
    spec.power = { enabled = true, embed = true }
    frame._msufPowerResourceMissing = nil
    trial.powerTenths = true
    local function CheckFit(both)
        Apply()
        local anchor = both and frame or bar
        assert(select(2, holder:GetPoint(1)) == anchor, "wrong power fit anchor")
        assert(frame._msufArtAnchor == anchor and frame._msufArtBound[fill])
        assert((frame._msufArtBound[powerFill] ~= nil) == both, "power mask")
        assert((frame._msufArtBound[frame.powerBarBG] ~= nil) == both, "power background")
        local grid = assert(power._msufTenths)
        assert((frame._msufArtBound[grid] ~= nil) == both, "power marks must follow the power mask")
        assert(math.abs(holder:GetHeight() - height * anchor:GetHeight() / 36) < .001)
    end
    CheckFit(false)
    trial.texLayerIncludePower = true
    CheckFit(true)
    SameCost()
    do
        local prev = frame._msufBarLayoutAnchor
        local snapped = w.env.CreateFrame("Frame", nil, frame)
        snapped:SetSize(333, 35)
        frame._msufBarLayoutAnchor = snapped
        Apply()
        assert(frame._msufArtAnchor == snapped and select(2, holder:GetPoint(1)) == snapped, "fit ignores the actual bar inset")
        assert(frame._msufArtBound[powerFill] and frame._msufArtBound[fill])
        if flavor == "Mainline" then
            local borders = w.UF.elements.Borders
            local overlay = frame.MSUFBorderOverlay
            frame.MSUFBorderOverlay = overlay or snapped
            borders.RefreshPixelGeometry(frame, true, 1, 1)
            assert(frame._msufBarLayoutAnchor == nil and frame._msufArtAnchor == frame, "stale mask on pixel anchor change")
            assert(select(2, holder:GetPoint(1)) == frame, "artwork kept the old snap offset")
            frame.MSUFBorderOverlay = overlay
            w.UF.elements.Health.SetLayoutAnchor(frame, prev)
            Apply()
        end
        trial.texLayerVisibility = "FADE_OOC"
        layers.Refresh("target")
        local fade = assert(holder._msufFade, "no native combat blend")
        local hover = assert(frame._msufArtHover)
        w.core.Highlight.UnitEnter(frame)
        assert(hover:IsShown() and not (frame._msufHL and frame._msufHL:IsShown()))
        w.core.Highlight.UnitLeave(frame)
        assert(not hover:IsShown())
        -- The headless clock has no animation sampler. Reverse at 40% of the exit.
        function fade.blend:GetProgress() return .4 end
        local bound = frame._msufArtBound[fill]
        assert(bound and not fade.group:IsPlaying() and fade:IsShown())
        locked = true
        w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_DISABLED")
        assert(fade.group:IsPlaying() and fade.goal == 0 and not fade.scripts.OnUpdate)
        assert(frame._msufArtBound[fill] == bound and frame._msufArtBound[powerFill])
        SameCost()
        locked = false
        w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_ENABLED")
        assert(fade.goal == 1 and fade:IsShown())
        assert(fade:GetAlpha() == fade.start)
        assert(fade.start == .6 and math.abs(fade.blend:GetDuration() - .144) < .001)
        local function Finish()
            fade.group:Stop()
            fade.group:GetScript("OnFinished")(fade.group)
        end
        Finish()
        assert(fade:IsShown() and fade:GetAlpha() == 1)
        w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_DISABLED")
        Finish()
        assert(not fade:IsShown() and fade:GetAlpha() == 0 and frame._msufArtBound[fill] == bound)
        w.core.Highlight.UnitEnter(frame)
        assert(hover:IsVisible() and hover:GetParent() == bar and frame._msufArtBound[hover], "combat hover")
        w.core.Highlight.UnitLeave(frame)
        w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_ENABLED")
        assert(fade:IsShown() and fade.start == 0 and fade.group:IsPlaying())
        trial.texLayerVisibility = "ALWAYS"
        frame._msufBarLayoutAnchor = prev
        layers.Refresh("target")
        assert(not fade.group:IsPlaying() and holder:IsShown() and holder:GetParent() ~= fade)
        trial.texLayerVisibility = "FADE_OOC"
        layers.Refresh("target")
        assert(holder._msufFade == fade and fade:IsShown() and holder:GetParent() == fade)
        trial.texLayerVisibility = "ALWAYS"
        layers.Refresh("target")
    end
    do
        -- A second layer may still need live health while the first is hidden.
        trial.texLayerVisibility = "FADE_OOC"
        trial.texLayerHealthLowAlphaEnabled = true
        trial.texLayerHealthLowAlpha, trial.texLayerHealthThreshold = .22, .55
        trial.texLayerRoundedClip, trial.texLayerEdgeSoftness = true, .12
        layers.Refresh("target")
        local joint = assert(holder.joint)
        local soft = holder.softEdgeMaskedTextures and holder.softEdgeMaskedTextures[joint]
        local clipped = joint._msufTextureLayerRoundedClip
        local dispatch = w.UF.Decorators.TextureLayer.OnEvent
        assert(frame._msufTexLayerHealthMask == 1)
        locked = true
        dispatch(nil, "PLAYER_REGEN_DISABLED")
        local asleep = not frame._msufTexLayerHealthMask and not frame._msufSurfaceHealthUpdate
        assert(asleep and soft and clipped, "hidden HP idle=" .. tostring(asleep)
            .. ", joint soft=" .. tostring(not not soft) .. ", joint clip=" .. tostring(not not clipped))
        SameCost()
        locked = false
        dispatch(nil, "PLAYER_REGEN_ENABLED")
        assert(frame._msufTexLayerHealthMask == 1 and frame._msufSurfaceHealthUpdate)
        trial.texLayer2Enabled, trial.texLayer2HealthCondition = true, "BELOW"
        layers.Refresh("target")
        assert(frame._msufTexLayerHealthMask == 3)
        locked = true
        dispatch(nil, "PLAYER_REGEN_DISABLED")
        assert(frame._msufTexLayerHealthMask == 2 and frame._msufSurfaceHealthUpdate)
        locked = false
        dispatch(nil, "PLAYER_REGEN_ENABLED")
        assert(frame._msufTexLayerHealthMask == 3)
        trial.texLayer2Enabled, trial.texLayer2HealthCondition = false, nil
        trial.texLayerHealthLowAlphaEnabled, trial.texLayerVisibility = false, "ALWAYS"
        trial.texLayerRoundedClip, trial.texLayerEdgeSoftness = false, 0
        layers.Refresh("target")
        assert(not joint._msufTextureLayerRoundedClip and not holder.softEdgeMaskedTextures[joint])
        SameCost()
    end
    spec.power.detached = true
    CheckFit(false)
    spec.power.detached, spec.power.embed = false, false
    CheckFit(false)
    spec.power.embed, spec.power.enabled = true, false
    CheckFit(false)
    spec.power.enabled, frame._msufPowerResourceMissing = true, true
    -- Hidden resource: full-size HP and stable outer bounds through its return.
    CheckFit(true)
    frame._msufPowerResourceMissing = false
    CheckFit(true)
    trial.texLayerIncludePower = false
    CheckFit(false)
    trial.texLayerIncludePower, trial.powerTenths = nil, nil
    frame.targetPowerBar, frame.powerBarBG = previousBar, previousBG
    spec.power, frame._msufPowerResourceMissing = oldPower, missing
    -- Light on the filled portion is a separate texture. It must not
    -- illuminate the empty corners of a slanted frame.
    trial.texLayer2Enabled, trial.texLayer2Motion = true, "SWEEP"
    trial.texLayer2MotionClip = true
    local fx, free = bar:CreateTexture(), bar:CreateTexture()
    free._msufFxFree = true
    local effects = frame._msufHealthFxRegions
    frame._msufHealthFxRegions = { fx, free }
    Apply()
    local second = frame._msufTexLayers[2]
    local beam = second.tex
    assert(frame._msufArtBound[beam], "HP animation escapes the artwork contour")
    assert(frame._msufArtBound[fx] and not frame._msufArtBound[free], "in-bar flash or free particles")
    assert(second.motion.region == fill and not second.scripts.OnUpdate)
    local firstBeam = frame._msufArtBound[beam]
    trial.texLayer2Motion = "WAVE"
    Apply()
    assert(frame._msufArtBound[beam] == firstBeam, "motion replacement recreated a mask")
    trial.texLayer2Motion = "NONE"
    Apply()
    assert(not frame._msufArtBound[beam], "former HP overlay still clips decoration")
    -- A new flat layer has no gradients. Once used, all gradient regions
    -- must retire both on disable and when changing to a moving fill.
    assert(not second.grads)
    trial.texLayer2GradientEnabled, trial.texLayer2GradientDirLeft = true, true
    Apply()
    local gradients = assert(second.grads)
    assert(gradients.right:IsShown() and gradients.left:IsShown())
    trial.texLayer2GradientEnabled = false
    Apply()
    assert(not gradients.right:IsShown() and not gradients.left:IsShown())
    trial.texLayer2GradientEnabled, trial.texLayer2GradientDirLeft = true, false
    Apply()
    assert(gradients.right:IsShown() and not gradients.left:IsShown())
    trial.texLayer2Motion = "SWEEP"
    Apply()
    assert(not gradients.right:IsShown())
    trial.texLayer2Motion, trial.texLayer2GradientEnabled = "NONE", false
    Apply()
    frame._msufHealthFxRegions = effects
    trial.texLayer2Motion, trial.texLayer2Enabled = nil, false
    trial.texLayerMotion = "FRAME_GLOW"
    Apply()
    local glow = assert(holder.frameGlow, "missing native frame animation")
    assert(glow.group:IsPlaying() and glow.group.looping == "BOUNCE" and not holder.motion)
    SameCost()
    trial.texLayerMotionStrength = 0
    Apply()
    assert(not glow.group:IsPlaying())
    trial.texLayerMotionStrength = 0.6
    Apply()
    assert(glow.group:IsPlaying())
    holder.scripts.OnHide(holder)
    assert(not glow.group:IsPlaying())
    holder.scripts.OnShow(holder)
    assert(glow.group:IsPlaying())
    trial.texLayerRoundedClip = true
    Apply()
    trial.texLayerRoundedClip = false
    trial.texLayerMotion = "NONE"
    Apply()
    assert(not glow.tex._msufTextureLayerRoundedClip, "retired glow kept a clip request")
    trial.texLayerMotion, trial.texLayerMotionReverse = "FRAME_SCAN", true
    trial.texLayerMirrorH, trial.texLayerMirrorV = false, false
    Apply()
    local rail = assert(holder.rail, "missing rail")
    assert(rail.active and rail.group:IsPlaying() and rail.reverse and not glow.group:IsPlaying())
    assert(rail.mask:GetTexture():find("midnight_vector_0.png", 1, true) and rail.tex ~= holder.tex)
    assert(not frame._msufArtBound[rail.tex] and not holder.scripts.OnUpdate)
    trial.texLayerAlpha, trial.texLayerHealthLowAlphaEnabled, trial.texLayerHealthLowAlpha = 0, true, 0
    Apply()
    assert(not rail.group:IsPlaying(), "both opacity endpoints are zero")
    trial.texLayerAlpha, trial.texLayerHealthLowAlphaEnabled = 1, false
    Apply()
    local scan = rail.group
    SameCost()
    trial.texLayerMirrorH = true
    Apply()
    assert(rail.mask:GetTexture():find("midnight_vector_1.png", 1, true))
    holder.scripts.OnHide(holder)
    assert(not scan:IsPlaying())
    holder.scripts.OnShow(holder)
    assert(scan:IsPlaying())
    trial.texLayerMotion = "FRAME_BEACON"
    Apply()
    assert(rail.group ~= scan and rail.group:IsPlaying() and not scan:IsPlaying() and not rail.reverse)
    trial.texLayerMotionStrength = 0
    Apply()
    assert(not rail.group:IsPlaying() and not rail.tex:IsShown())
    trial.texLayerMotionStrength = .6
    trial.texLayerCustomTexturePath = "Interface\\Example\\Art"
    Apply()
    assert(not rail.active and glow.group:IsPlaying(), "unknown frame must retain glow")
    local stop = glow.group.Stop
    glow.group.Stop = function() error("unchanged fallback glow was stopped") end
    Apply()
    glow.group.Stop = stop
    trial.texLayerCustomTexturePath = path .. "midnight_vector.png"
    trial.texLayerMotion = "NONE"
    Apply()
    assert(not rail.active and not glow.group:IsPlaying())
    trial.texLayer3Enabled, trial.texLayer3Visibility = true, "COMBAT"
    trial.texLayer3AnchorTarget, trial.texLayer3Motion = "HEALTH_FIT", "FRAME_GLOW"
    trial.texLayer3SourceMode, trial.texLayer3CustomTexturePath = "PACK", trial.texLayerCustomTexturePath
    layers.Refresh("target")
    local prepared = assert(frame._msufTexLayers[3], "missing combat artwork")
    local pulse = assert(prepared.frameGlow, "first combat reveal creates a glow")
    assert(not prepared:IsShown() and not pulse.group:IsPlaying())
    locked = true
    w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_DISABLED")
    assert(prepared:IsShown() and prepared.frameGlow == pulse and pulse.group:IsPlaying())
    locked = false
    w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_ENABLED")
    assert(not prepared:IsShown() and not pulse.group:IsPlaying())
    trial.texLayer3Motion = "FRAME_SCAN"
    layers.Refresh("target")
    local hidden = assert(prepared.rail)
    assert(not hidden.group:IsPlaying())
    locked = true
    trial.texLayer3Visibility, trial.texLayer3MirrorV = "OOC", true
    layers.Refresh("target")
    assert(hidden.orientation == 1)
    locked = false
    w.h:Event("PLAYER_REGEN_ENABLED")
    assert(hidden.orientation == 3 and hidden.group:IsPlaying(), "prewarm after lockdown")
    trial.texLayer3Visibility = "COMBAT"
    layers.Refresh("target")
    locked = true
    w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_DISABLED")
    assert(hidden.group:IsPlaying() and prepared.rail == hidden)
    locked = false
    w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_ENABLED")
    assert(not hidden.group:IsPlaying())
    trial.texLayer3Enabled = false
    trial.texLayerSourceMode, trial.texLayerTexture = "SHAREDMEDIA", "Flat"
    Apply()
    assert(not glow.group:IsPlaying() and not glow.tex:IsShown())
    assert(not frame._msufArtBound)
    trial.texLayerSourceMode = "PACK"
    trial.texLayerCustomTexturePath = path .. "min_base_eclipse_arc.png"
    locked = true
    layers.Refresh("target")
    assert(not frame._msufArtBound, "created a protected mask in combat")
    w.h:Event("PLAYER_REGEN_ENABLED")
    assert(not frame._msufArtBound, "lockdown race")
    locked = false
    w.h:Event("PLAYER_REGEN_ENABLED")
    assert(frame._msufArtBound[fill]:GetTexture():find("eclipse_arc", 1, true))
    trial.texLayerTargetOnly = true
    Apply()
    assert(not frame._msufArtBound, "hidden frame left a cutout")
    trial.texLayerTargetOnly, trial.texLayerSourceMode = false, "SHAREDMEDIA"
    Apply()
    assert(holder:GetWidth() == bw and holder:GetHeight() == bh, "stale frame aperture after switching source")
    trial.texLayerAnchorTarget = "FRAME"
    Apply()
    assert(holder:GetWidth() == 17 and holder:GetHeight() == 7, "lost manual values")
    w.env.MSUF_DB.target = old
    layers.Refresh("target")
end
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

    -- Retiring a fill effect removes its shape mask even though the child survives.
    local oldPlayer, oldConfig = w.UF.frames.player, db.player
    local function CheckIdleLayout(player)
        local methods = w.h.widgets.Methods
        local add, remove, tint = methods.AddMaskTexture, methods.RemoveMaskTexture, methods.SetVertexColor
        local function unexpected() error("unchanged hidden artwork was repainted") end
        methods.AddMaskTexture, methods.RemoveMaskTexture, methods.SetVertexColor = unexpected, unexpected, unexpected
        layers.ApplyToUnitFrame(player)
        methods.AddMaskTexture, methods.RemoveMaskTexture, methods.SetVertexColor = add, remove, tint
    end
    local function CheckMasks(shape, motion, clipped)
        local player = w.env.CreateFrame("Button", nil, w.env.UIParent)
        player.MSUFUnitKey = "player"
        player.hpBar = w.env.CreateFrame("StatusBar", nil, player)
        local settings = { frameBarShape = shape }
        w.UF.frames.player, db.player = player, settings
        for i, key in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
            settings[key .. "Enabled"], settings[key .. "TargetOnly"] = true, true
            settings[key .. "AnchorTarget"], settings[key .. "Motion"] = "HEALTH", "SWEEP"
            settings[key .. "SourceMode"], settings[key .. "CustomTexturePath"] = "CUSTOM", [[Interface\Buttons\WHITE8x8]]
            settings[key .. "RoundedClip"] = i ~= 3
        end
        layers.Refresh("player")
        local slots = player._msufTexLayers
        local child = slots[1].fillEffect
        local function Check(slot, base, effect)
            local masks = player._msufRUF_MaskedTextures or {}
            local h = slots[slot]
            assert((masks[h.tex] ~= nil) == base, shape .. " base mask " .. slot .. " " .. motion)
            assert((masks[h.fillEffect.tex] ~= nil) == effect, shape .. " effect mask " .. slot .. " " .. motion)
        end
        Check(1, true, true)
        Check(2, true, true)
        Check(3, false, true)
        settings.texLayerEnabled = false
        settings.texLayer2Motion, settings.texLayer3Motion = motion, motion
        layers.Refresh("player")
        assert(not child.active and not player._msufRUF_MaskedTextures[child.tex])
        settings.texLayerEnabled = true
        settings.texLayer2RoundedClip, settings.texLayer3RoundedClip = false, true
        layers.Refresh("player")
        local function CheckPrepared()
            Check(1, true, true)
            assert(slots[1].fillEffect == child and child.active)
            Check(2, false, motion == "SWEEP")
            Check(3, true, motion == "SWEEP")
        end
        CheckPrepared()
        CheckIdleLayout(player)
        w.h:EnterCombat()
        locked, targetingPlayer = true, true
        w.h:Event("PLAYER_TARGET_CHANGED")
        CheckPrepared()
        assert(slots[1]:IsShown() and child.motion.group:IsPlaying() and slots[2]:IsShown() and slots[3]:IsShown())
        locked = false
        w.h:LeaveCombat()
        settings.texLayerSourceMode, settings.texLayerTexture, settings.texLayerRoundedClip = "SHAREDMEDIA", "", false
        layers.Refresh("player")
        assert(slots[1].motion.group:IsPlaying() and player._msufRUF_MaskedTextures[slots[1].tex])
        targetingPlayer = false
        w.h:Event("PLAYER_TARGET_CHANGED")
        CheckIdleLayout(player)

        -- Change who carries the motion without changing the clip at the same time.
        local second = slots[2].fillEffect
        settings.texLayerRoundedClip, settings.texLayer2RoundedClip = clipped, clipped
        settings.texLayer2Motion = "SWEEP"
        settings.texLayerSourceMode = "CUSTOM"
        layers.Refresh("player")
        Check(1, clipped, true)
        Check(2, clipped, true)
        CheckIdleLayout(player)

        settings.texLayerSourceMode, settings.texLayerCustomTexturePath = "SHAREDMEDIA", ""
        settings.texLayer2Motion = "NONE"
        layers.Refresh("player")
        local function CheckRetired()
            Check(1, true, false)
            Check(2, clipped, false)
            assert(not child.active and not second.active and not w.core.__msufRoundedPending)
        end
        CheckRetired()
        CheckIdleLayout(player)
        w.h:EnterCombat()
        locked, targetingPlayer = true, true
        w.h:Event("PLAYER_TARGET_CHANGED")
        CheckRetired()
        assert(slots[1]:IsShown() and slots[1].motion.group:IsPlaying())
        assert(slots[2]:IsShown() and not second.motion.group:IsPlaying())
        locked = false
        w.h:LeaveCombat()
        targetingPlayer = false
        w.h:Event("PLAYER_TARGET_CHANGED")
        settings.texLayer2Motion = "SWEEP"
        layers.Refresh("player")
        assert(slots[2].fillEffect == second and second.active)
        Check(2, clipped, true)
        CheckIdleLayout(player)
    end
    local function CheckSplitMotion(shape)
        local player = w.env.CreateFrame("Button", nil, w.env.UIParent)
        player.MSUFUnitKey = "player"
        player.hpBar = w.env.CreateFrame("StatusBar", nil, player)
        local path = [[Interface\Buttons\WHITE8x8]]
        player.hpBar:SetStatusBarTexture(path)
        player.hpBar:SetSize(250, 30)
        local settings = { frameBarShape = shape, healthTenths = "split", texLayer3HealthLowAlphaEnabled = true }
        w.UF.frames.player, db.player = player, settings
        w.UF.frameList[#w.UF.frameList + 1] = player
        local function Configure(key, motion, image)
            settings[key .. "Enabled"], settings[key .. "TargetOnly"] = true, true
            settings[key .. "AnchorTarget"], settings[key .. "RoundedClip"] = "HEALTH", key ~= "texLayer3"
            settings[key .. "Motion"] = motion
            settings[key .. "SourceMode"] = image and "CUSTOM" or "SHAREDMEDIA"
            settings[key .. "CustomTexturePath"], settings[key .. "Texture"] = image and path or "", ""
        end
        local function RefreshHidden()
            layers.Refresh("player")
            CheckIdleLayout(player)
        end
        for _, key in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do Configure(key, "SWEEP", true) end
        kit.RefreshHealthDivisions("player")
        RefreshHidden()
        local slots = player._msufTexLayers
        local gap, outline = player._msufHealthGap, kit.SurfaceMaskPath(player)
        assert(gap and outline and gap ~= outline)
        local function Mask(i) return player._msufRUF_MaskedTextures[slots[i].tex].texture end
        Configure("texLayer", "SWEEP", false)
        Configure("texLayer2", "NONE", true)
        Configure("texLayer3", "SWEEP", false)
        RefreshHidden()
        assert(Mask(1) == gap and Mask(2) == outline)
        local layer = slots[3]
        local group, effect = layer.motion.group, layer.fillEffect.motion.group
        local function CountStrength()
            local writes, alpha = 0, M.SetAlpha
            M.SetAlpha = function(self, value)
                if self == layer.tex or self == layer.fillEffect.tex then writes = writes + 1 end
                return alpha(self, value)
            end
            layers.SetHealthMotionFactor(.45)
            layers.SetHealthMotionFactor(1)
            M.SetAlpha = alpha
            return writes
        end
        local function CheckIdleGroup(label, image)
            local reads, writes, playing = 0, 0, M.IsPlaying
            M.IsPlaying = function(self)
                if self == group or self == effect then reads = reads + 1 end
                return playing(self)
            end
            w.h:Event("PLAYER_TARGET_CHANGED")
            CheckIdleLayout(player)
            player._msufTexLayerHealthUpdate(player, "player", 50, 100)
            settings.texLayer3Enabled = false
            RefreshHidden()
            writes = writes + CountStrength()
            settings.texLayer3Enabled = true
            RefreshHidden()
            Configure("texLayer3", "SWEEP", not image)
            RefreshHidden()
            writes = writes + CountStrength()
            Configure("texLayer3", "SWEEP", image)
            RefreshHidden()
            writes = writes + CountStrength()
            M.IsPlaying = playing
            assert(writes == 0, "changed " .. label .. " strength " .. writes .. " times")
            assert(reads == 0, "queried " .. label .. " motion " .. reads .. " times")
        end
        local function CheckStrength(owner)
            local animation = owner.motion.group
            assert(animation:IsPlaying() and owner.tex.alpha == .35 * .45)
            local play = animation.Play
            animation.Play = function() error("strength change restarted motion") end
            layers.SetHealthMotionFactor(1)
            animation.Play = play
            assert(animation:IsPlaying() and owner.tex.alpha == .35)
        end
        local function CheckParent(owner)
            player:Hide()
            assert(not owner.motion.group:IsPlaying() and CountStrength() == 2)
            layers.SetHealthMotionFactor(.45)
            player:Show()
            CheckStrength(owner)
        end
        local function CheckMuted(owner)
            local function Check(label)
                layers.Refresh("player")
                local animation = owner.motion.group
                assert(layer.matched and not animation:IsPlaying())
                local play = animation.Play
                animation.Play = function() error("started " .. label .. " motion") end
                local writes = CountStrength()
                animation.Play = play
                assert(writes == 0, "rewrote selected " .. label .. " strength")
            end
            settings.texLayer3MotionStrength = 0
            Check("muted")
            settings.texLayer3MotionStrength = nil
            settings.texLayer3Alpha, settings.texLayer3HealthLowAlpha = 0, 0
            Check("invisible")
            settings.texLayer3Alpha, settings.texLayer3HealthLowAlpha = nil, nil
            layers.SetHealthMotionFactor(.45)
            layers.Refresh("player")
            CheckStrength(owner)
        end
        settings.texLayer3MotionStrength, settings.texLayer3MotionSpeed = 0, 1.5
        CheckIdleGroup("never-shown muted", false)
        settings.texLayer3MotionStrength, settings.texLayer3MotionSpeed = nil, nil
        CheckIdleGroup("never-shown", false)
        -- With clipping still enabled both base textures change mask, even without an effect child.
        Configure("texLayer", "NONE", true)
        Configure("texLayer2", "SWEEP", false)
        RefreshHidden()
        local function CheckRoles()
            assert(Mask(1) == outline and Mask(2) == gap, shape .. " switched split masks")
        end
        CheckRoles()
        -- Re-select the image before the first match. The direct group is retained for reuse.
        Configure("texLayer3", "SWEEP", true)
        RefreshHidden()
        layers.SetHealthMotionFactor(.45)
        assert(not slots[3].motion.style and not group:IsPlaying())
        w.h:EnterCombat()
        locked, targetingPlayer = true, true
        w.h:Event("PLAYER_TARGET_CHANGED")
        CheckRoles()
        CheckStrength(layer.fillEffect)
        CheckParent(layer.fillEffect)
        CheckMuted(layer.fillEffect)
        assert(slots[1]:IsShown() and slots[2].motion.group:IsPlaying() and not group:IsPlaying())
        targetingPlayer = false
        w.h:Event("PLAYER_TARGET_CHANGED")
        assert(not slots[2].motion.group:IsPlaying() and not effect:IsPlaying() and not layer:IsShown())
        assert(CountStrength() == 0, "updated unmatched layer.fillEffect strength")
        locked = false
        w.h:LeaveCombat()

        CheckIdleGroup("replaced", true)
        Configure("texLayer3", "SWEEP", false)
        RefreshHidden()
        layers.SetHealthMotionFactor(.45)
        w.h:EnterCombat()
        locked, targetingPlayer = true, true
        w.h:Event("PLAYER_TARGET_CHANGED")
        CheckStrength(layer)
        CheckParent(layer)
        CheckMuted(layer)
        assert(layer.motion.group == group and not effect:IsPlaying())
        targetingPlayer = false
        w.h:Event("PLAYER_TARGET_CHANGED")
        assert(not group:IsPlaying())
        assert(CountStrength() == 0, "updated unmatched layer strength")
        locked = false
        w.h:LeaveCombat()

        -- A visible child stops once via OnHide. Retiring it under a hidden parent needs no second stop.
        targetingPlayer = true
        w.h:Event("PLAYER_TARGET_CHANGED")
        local stops, stop = 0, effect.Stop
        effect.Stop = function(self) stops = stops + 1 return stop(self) end
        Configure("texLayer3", "SWEEP", true)
        layers.Refresh("player")
        assert(effect:IsPlaying() and not group:IsPlaying())
        Configure("texLayer3", "SWEEP", false)
        layers.Refresh("player")
        assert(stops == 1 and not effect:IsPlaying() and group:IsPlaying())
        Configure("texLayer3", "SWEEP", true)
        layers.Refresh("player")
        assert(effect:IsPlaying())
        settings.texLayer3Enabled = false
        layers.Refresh("player")
        assert(stops == 2 and not effect:IsPlaying())
        settings.texLayer3Enabled = true
        layers.Refresh("player")
        assert(effect:IsPlaying())
        player:Hide()
        assert(stops == 3 and not effect:IsPlaying())
        settings.texLayer3Enabled = false
        layers.Refresh("player")
        player:Show()
        assert(stops == 3 and not effect:IsPlaying())
        effect.Stop = stop
        targetingPlayer = false
        w.h:Event("PLAYER_TARGET_CHANGED")
        table.remove(w.UF.frameList)
    end
    for _, shape in ipairs({ "ROUNDED", "SLANTED" }) do
        Profile(shape)
        CheckMasks(shape, "SWEEP", false)
        CheckMasks(shape, "NONE", true)
        CheckSplitMotion(shape)
    end
    w.UF.frames.player, db.player = oldPlayer, oldConfig
    layers.Refresh("player")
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
-- A selected image needs a separate fill animation before its first target match in combat.
do
    local player = w.env.CreateFrame("Button", nil, w.env.UIParent)
    local oldFrame, oldConf = w.UF.frames.player, db.player
    player.MSUFUnitKey = "player"
    player.hpBar = w.env.CreateFrame("StatusBar", nil, player)
    assert(w.UF.EnsureHealthVisualRoot(player))
    local path = [[Interface\Buttons\WHITE8x8]]
    w.UF.frames.player, db.player = player, {
        texLayerEnabled = true, texLayerTargetOnly = true, texLayerAnchorTarget = "HEALTH", texLayerFollowFrameAlpha = false,
        texLayerHealthLowAlphaEnabled = true, texLayerEdgeSoftness = .12,
        texLayerVisibility = "ALWAYS", texLayerMotion = "SWEEP", texLayerSourceMode = "CUSTOM", texLayerCustomTexturePath = path,
        texLayer2Enabled = true, texLayer2TargetOnly = true, texLayer2AnchorTarget = "FRAME",
        texLayer2Visibility = "COMBAT", texLayer2Motion = "FLOW", texLayer2SourceMode = "SHAREDMEDIA", texLayer2Texture = "Flat",
        texLayer3Enabled = true, texLayer3TargetOnly = true, texLayer3AnchorTarget = "HEALTH",
        texLayer3Motion = "SWEEP", texLayer3SourceMode = "SHAREDMEDIA", texLayer3Texture = "",
    }
    layers.Refresh("player")
    assert(player._msufPreparedIndependentRoot and not player._msufHealthIndependentVisualRoot,
        "hidden artwork activated its alpha parent")
    local prepared = player._msufTexLayers or {}
    local sweep, flow = prepared[1] and prepared[1].fillEffect, prepared[2] and prepared[2].fillEffect
    assert(not prepared[3], "plain motion was prepared unnecessarily")
    local waiting = assert(prepared[1], "missing prepared artwork")
    local mask = assert(waiting.softEdgeMask, "missing prepared soft edge")
    local isShown, hide, maskHide, parent = waiting.IsShown, waiting.Hide, mask.Hide, waiting.GetParent
    local calls = 0
    waiting.GetParent = function(...) calls = calls + 1 return parent(...) end
    waiting.IsShown = function(...) calls = calls + 1 return isShown(...) end
    waiting.Hide = function(...) calls = calls + 1 return hide(...) end
    mask.Hide = function(...) calls = calls + 1 return maskHide(...) end
    player._msufTexLayerHealthUpdate(player, "player", 50, 100)
    w.h:Event("PLAYER_TARGET_CHANGED")
    db.player.texLayerEnabled = false
    layers.Refresh("player")
    layers.Refresh("player")
    db.player.texLayerEnabled = true
    layers.Refresh("player")
    waiting.IsShown, waiting.Hide, mask.Hide, waiting.GetParent = isShown, hide, maskHide, parent
    assert(calls == 0, "unseen artwork was queried or hidden again")
    db.player.texLayerFollowFrameAlpha = true
    layers.Refresh("player")
    assert(waiting:GetParent() == player._msufHealthVisualRoot, "hidden artwork missed the normal parent")
    db.player.texLayerFollowFrameAlpha = false
    layers.Refresh("player")
    assert(waiting:GetParent() == player._msufPreparedIndependentRoot, "hidden artwork missed the prepared parent")
    w.h:EnterCombat()
    locked, targetingPlayer = true, true
    w.h:Event("PLAYER_TARGET_CHANGED")
    local slots = player._msufTexLayers
    assert(slots[1]:GetParent() == player._msufHealthIndependentVisualRoot, "shown artwork missed its alpha parent")
    assert(slots[3].motion.group:IsPlaying() and not slots[3].fillEffect, "plain motion lost its direct animation")
    assert(slots[1]:IsShown() and slots[1].tex:GetTexture() == path, "missing target artwork")
    assert(slots[1].softEdgeMask:IsShown(), "shown artwork lost its soft edge")
    assert(sweep and slots[1].fillEffect == sweep and sweep.motion.group:IsPlaying(), "missing first combat sweep over artwork")
    assert(slots[2]:IsShown() and flow and slots[2].fillEffect == flow and flow.motion.group:IsPlaying(), "missing first combat flow")
    targetingPlayer = false
    w.h:Event("PLAYER_TARGET_CHANGED")
    assert(not slots[1]:IsShown() and not slots[2]:IsShown())
    locked = false
    w.h:LeaveCombat()
    w.UF.frames.player, db.player = oldFrame, oldConf
    layers.Refresh("player")
end
-- Color-only target changes must leave prepared combat artwork alone until it is shown.
do
    local env, frames = w.env, w.UF.frames
    local oldFrame, oldConf, oldColors = frames.target, db.target, db.classColors
    local class, exists, token = env.UnitClass, env.UnitExists, "PRIEST"
    env.UnitClass = function(unit) if unit == "target" then return token, token end return class(unit) end
    env.UnitExists = function(unit) if unit == "target" then return true end return exists(unit) end
    db.classColors = { WARRIOR = { r = .7, g = .6, b = .4 }, MAGE = { r = .2, g = .7, b = .9 } }
    local target = env.CreateFrame("Button", nil, env.UIParent)
    target.MSUFUnitKey = "target"
    target.hpBar = env.CreateFrame("StatusBar", nil, target)
    frames.target, db.target = target, {
        texLayerEnabled = true, texLayerVisibility = "COMBAT", texLayerTargetOnly = false, texLayerColorMode = "CLASS",
        texLayerAnchorTarget = "HEALTH", texLayerMotion = "SWEEP", texLayerSourceMode = "CUSTOM",
        texLayerCustomTexturePath = [[Interface\Buttons\WHITE8x8]],
    }
    w.UF.Config.Refresh()
    layers.Refresh("target")
    assert(target._msufTexLayerTargetColorMask == 1 and not target._msufTexLayerTargetMask)
    local layer = assert(target._msufTexLayers[1])
    local reads, shown = 0, layer.IsShown
    layer.IsShown = function(...) reads = reads + 1 return shown(...) end
    token = "MAGE"
    w.h:Event("PLAYER_TARGET_CHANGED")
    db.target.texLayerEnabled = false
    layers.Refresh("target")
    db.target.texLayerEnabled = true
    layers.Refresh("target")
    token = "WARRIOR"
    w.h:Event("PLAYER_TARGET_CHANGED")
    layer.IsShown = shown
    assert(reads == 0, "target color queried hidden combat artwork")
    assert(layer._msufTexLayerBaseR ~= .7, "hidden artwork was recolored")
    w.h:EnterCombat()
    assert(layer:IsShown() and layer.fillEffect.motion.group:IsPlaying(), "combat artwork did not start")
    assert(layer._msufTexLayerBaseR == .7, "stale combat color")
    token = "MAGE"
    w.h:Event("PLAYER_TARGET_CHANGED")
    assert(layer._msufTexLayerBaseR == .2, "visible target color did not update")
    w.h:LeaveCombat()
    env.UnitClass, env.UnitExists = class, exists
    frames.target, db.target, db.classColors = oldFrame, oldConf, oldColors
    w.UF.Config.Refresh()
    layers.Refresh("target")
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
-- Exercise the real edge renderer with identical colours on a source change.
do
    local borders = w.UF.elements.Borders
    local refresh = w.core.Require("MSUF_RefreshSquareFrameBorderVisual", "texture_motion_smoke")
    local db = w.env.MSUF_DB.target
    db.texLayerEnabled, db.texLayerVisibility = true, "ALWAYS"
    db.texLayerAnchorTarget, db.texLayerSourceMode, db.texLayerMotion = "HEALTH_FIT", "PACK", "NONE"
    db.texLayerCustomTexturePath = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\msuf_texlayer_midnight_vector.png"
    db.texLayerTargetOnly, db.texLayerHealthLowAlphaEnabled, db.texLayerAlpha = false, false, 1
    db.texLayerHealthCondition, db.texLayerCropMode = "ALWAYS", "FULL"
    if not frame.MSUFBorderEdges then borders.Create(frame) end
    frame._msufBorderShown, frame._msufBorderVisualSource = true, "normal"
    frame._msufBorderR, frame._msufBorderG, frame._msufBorderB, frame._msufBorderA = 0, 0, 0, 1
    frame._msufRUFModernBorderSuppressed = nil
    refresh(frame)
    Apply()
    assert(frame._msufArtPath and not frame.MSUFBorderEdges.left:IsShown(), "square normal outline over fitted art")
    frame._msufBorderVisualSource = "aggro"
    refresh(frame)
    assert(frame.MSUFBorderEdges.left:IsShown(), "lost warning border")
    frame._msufBorderVisualSource = "normal"
    refresh(frame)
    db.texLayerEnabled = false
    Apply()
    assert(not frame._msufArtHover and frame.MSUFBorderEdges.left:IsShown(), "outline did not return")
    -- Resolve the actual eight-piece media directly for the renderer.
    -- RefreshUnit can still return the previous spec within a combat edge.
    local mode, key, texture = w.core.BorderStyles.ResolveFrame("BORDER:GLOW")
    assert(texture and mode == w.core.BorderStyles.FRAME_BORDER, "expected eight-piece glow")
    frame._msufBorderRuntimeTextureKey = key
    frame._msufBorderRuntimeTexture, frame._msufBorderRuntimeTextureMode = texture, mode
    refresh(frame)
    local pieces = assert(frame.MSUFBorderTexturePieces)
    for _, active in ipairs({false, true, false}) do
        db.texLayerEnabled = active
        Apply()
        for i = 1, 8 do
            assert(pieces[i]:IsShown() == not active, "textured outline part " .. i)
        end
        assert(not frame.MSUFBorderEdges.left:IsShown(), "two outline renderers active")
    end
    local previousMode = w.env.MSUF_UnitEditModeActive
    db.texLayerEnabled, db.texLayerVisibility = true, "FADE_OOC"
    db.texLayerHealthLowAlphaEnabled = true
    w.env.MSUF_UnitEditModeActive = true
    layers.Refresh("target")
    locked = true
    w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_DISABLED")
    w.env.MSUF_UnitEditModeActive = previousMode
    assert(holder._msufFade.goal == 0 and not frame._msufTexLayerHealthMask,
        "edit mode listener ran after the texture driver and cancelled combat fade")
    locked = false
    w.UF.Decorators.TextureLayer.OnEvent(nil, "PLAYER_REGEN_ENABLED")
end
-- Turning Maximum-health loss on adds its bar to finished frames by an element refresh alone. The bar takes the frame's shape
-- and the fitted artwork's outline at once; the refreshes after it lay out no surface again.
do
    local UF, group, bars = w.UF, w.group, w.env.MSUF_DB.bars
    local all, db = w.env.MSUF_DB, w.env.MSUF_DB.target
    assert(not frame.tempMaxHealthBar and not group.tempMaxHealthBar, "the fixture built the bar too early")
    db.texLayerEnabled, db.texLayerVisibility, db.texLayerHealthLowAlphaEnabled = true, "ALWAYS", false
    bars.slantedBarsEnabled, bars.slantedUnitFrames, bars.slantedGroupFrames = true, true, true
    db.frameBarShape, all.gf_raid.frameBarShape = "ROUNDED", "SLANTED"
    w.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
    Apply()
    assert(frame._msufArtBound and w.core.RoundedSurfaceKit.IsEnabled(), "the fixture has no fitted artwork or no shape")
    local notify, passes = UF.Surface.OnVisualChanged, {}
    UF.Surface.OnVisualChanged = function(f, event, ...)
        if event == "tempMaxHealth" then passes[f] = (passes[f] or 0) + 1 end
        return notify(f, event, ...)
    end
    -- The target gets its bar in a factory batch after the login, the group frame in a session with Unit Frames off, which
    -- never spawns one. Only the login's batch may leave the shape to the pass after it.
    local function Refresh()
        UF.Config.Refresh()
        local wasSpawned = UF.spawned
        UF.spawned, UF.Surface.batch = true, true
        local unit = UF.RefreshTempMaxHealth("target")
        UF.spawned, UF.Surface.batch = nil, false
        local raid = UF.RefreshTempMaxHealth("raid")
        UF.spawned = wasSpawned
        assert(unit and raid, "the maximum-health loss was not refreshed")
    end
    all.general.tempMaxHealthEnabled, all.general.tempMaxHealthOpacity = true, 1
    -- Clients without the reduced maximum show the bar in its test mode only.
    w.core.Require("MSUF_SetAbsorbTextureTestMode", "texture_motion_smoke")(true, "shared", "tempMaxHealth")
    Refresh()
    for _, case in ipairs({ { frame, "_msufRUF_MaskedTextures" }, { group, "_msufRGF_MaskedTextures" } }) do
        local f, masked = case[1], case[1][case[2]]
        assert(f.tempMaxHealthBar and f.tempMaxHealthBar:IsShown(), f.MSUFUnitKey .. ": no maximum-health loss")
        assert(masked[f.tempMaxHealthBar:GetStatusBarTexture()] and masked[f.tempMaxHealthBackground],
            f.MSUFUnitKey .. ": the maximum-health loss stayed square on a shaped frame")
    end
    assert(frame._msufArtBound[frame.tempMaxHealthBar:GetStatusBarTexture()] and frame._msufArtBound[frame.tempMaxHealthBackground],
        "the maximum-health loss sticks out of the fitted artwork")
    all.general.tempMaxHealthOpacity = 0.5
    Refresh()
    assert(passes[frame] == 1 and passes[group] == 1, "a later refresh laid the surfaces out again")
    UF.Surface.OnVisualChanged = notify
end
print("PASS idle texture motion and fixed tenths", flavor)
