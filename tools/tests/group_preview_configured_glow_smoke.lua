-- Exercise configured scene slots with the real native-animation glow renderer.
local root, flavor = assert(arg[1]):gsub("/$", ""), arg[2] or "Mainline"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local aura = { isHelpful = true, auraInstanceID = 9123, spellId = 987654, icon = 134400, applications = 1, duration = 0, name = "Test" }
local curse = { isHarmful = true, auraInstanceID = 9124, spellId = 987655, icon = 134400, dispelName = "Magic", name = "Harm" }
local stealable, targetPresent
local h = Harness.New(root, flavor, { beforeBoot = function(world)
    world.env.MAX_BOSS_FRAMES = 5
    if flavor == "Vanilla" or flavor == "TBC" or flavor == "Mists" then
        local exists = world.env.UnitExists
        world.env.UnitExists = function(unit) return (targetPresent and unit == "target") or exists(unit) end
        local api = world.env.C_UnitAuras
        api.GetAuraDataByIndex = function(unit, index, filter)
            if targetPresent and unit == "target" and index == 1 then
                if filter == "HARMFUL" then return curse end
                if filter == "HELPFUL" then return stealable end
            end
        end
        api.GetAuraSlots = function(unit, filter)
            if unit == "party1" and filter:find("HELPFUL", 1, true) then return nil, 1 end
            if targetPresent and unit == "target" then
                if filter == "HARMFUL" then return nil, 2 end
                if filter == "HELPFUL" and stealable then return nil, 1 end
            end
        end
        api.GetAuraDataBySlot = function(_, slot) return slot == 2 and curse or aura end
        api.GetAuraDataByAuraInstanceID = function(_, id) return id == curse.auraInstanceID and curse or aura end
    end
    -- Native FlipBook geometry is absent from the shared widget emulator.
    local methods = world.widgets.Methods
    methods.SetFlipBookFrameWidth = function(self, width) self.flipBookFrameWidth = width end
    methods.SetFlipBookFrameHeight = function(self, height) self.flipBookFrameHeight = height end
end })
local GF, A3 = h.GF, h.core.MSUF_Auras3
local resolveAuraPreviewConfig = A3.ResolveAuraPreviewConfig
GF.EnsureDB()
local host = h.env.CreateFrame("Frame", nil, h.env.UIParent)
host:SetSize(400, 300)
local scene = GF.NewPreviewScene(host)
scene:Activate()
local group = scene:Group("party", 1, { immediate = true })
h:RunDeferred()
local frame = assert(group:Frames()[1])
local slot = { enabled = true, visual = "icon", iconEffect = "glow", size = 24,
    color = { 0.2, 0.4, 0.6, 0.8 }, icon = 134400 }
-- Supply resolved settings at the same boundary as the native config compiler.
A3.ResolveAuraPreviewConfig = function() return { spellIndicators = { enabled = true, slots = { slot } } } end
assert(GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec))
local visual = assert(frame._msufGFSpellIndicatorPreviews[1])
local classic = h.core.Client.IsClassic
local effect = classic and visual or assert(visual._msufA3PreviewIconEffectRoot, "configured slot did not use the live glow")
local glow = classic and assert(visual._msufA3ClassicIconGlow, "Classic configured slot lost its live glow")
    or assert(effect._msufA3AnimatedGlow, "configured slot has no halo/ants")
local function Playing()
    return classic and glow:IsShown() or (not classic and glow.animation:IsPlaying())
end
assert(Playing(), "configured glow is idle")
if not classic then
    assert(glow.halo:IsShown() and glow.ants:IsShown(), "native halo/ants are hidden")
    assert(glow.r == 0.2 and glow.a == 0.8, "configured glow lost its selected colour")
end
local frames, regions = #h.widgets.frames, #effect.regions
for _ = 1, 5 do assert(GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec)) end
assert(#h.widgets.frames == frames and #effect.regions == regions, "repaint grew the retained glow")
slot.hiddenVisual = true
GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec)
assert(not Playing(), "hidden configured icon kept animating")
slot.hiddenVisual = nil
GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec)
slot.iconEffect = "none"
GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec)
assert(not Playing() and (classic or not effect:IsShown()), "changing effect kept old glow alive")
slot.iconEffect = "glow"
GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec)
GF.HideSpellIndicators(frame)
assert(not Playing(), "hiding configured slots kept native animation alive")
A3.ResolveAuraPreviewConfig = resolveAuraPreviewConfig
if classic then
    frame.MSUFSpec.spellIndicators = { enabled = true, style = { }, items = {
        { includeSpellIDs = { [aura.spellId] = true }, icon = aura.icon,
            placed = { type = "icon", size = 22, stylePadding = 4 } },
    } }
    A3.BumpRuntimeConfig()
    local compiled = assert(A3.ResolveAuraPreviewConfig(frame, "party1", frame.MSUFSpec))
    local lane = assert(compiled.lanes.spellIndicator1, "Classic resolver did not compile a group spell indicator lane")
    assert(lane.width == lane.buttonWidth and lane.height == lane.buttonHeight,
        "Classic resolver did not preserve the compiled group indicator dimensions")
    local compiledWidth, compiledHeight = lane.width, lane.height
    -- The compiler currently emits the same aggregate and button dimensions for
    -- this one-slot item. Diverge them to guard the preview's button-size choice.
    lane.width, lane.height = 91, 87
    local originalWidth, originalHeight, originalButtonWidth, originalButtonHeight, originalIconStyle =
        lane.width, lane.height, lane.buttonWidth, lane.buttonHeight, lane.iconStyle
    local applySkinned = A3.ApplyIconStyleSkinned
    local skinWidth, skinHeight
    A3.ApplyIconStyleSkinned = function(icon, style, size, shape, height, width)
        skinHeight, skinWidth = height, width
        return applySkinned(icon, style, size, shape, height, width)
    end
    assert(GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec), "Classic compiled indicator lane was not previewed")
    A3.ApplyIconStyleSkinned = applySkinned
    local laneVisual = assert(frame._msufGFSpellIndicatorPreviews[1])
    assert(laneVisual._texture:IsShown() and laneVisual._texture:GetTexture() == aura.icon,
        "Classic preview ignored the compiled spell indicator icon")
    assert(laneVisual:GetWidth() == lane.buttonWidth and laneVisual:GetHeight() == lane.buttonHeight,
        "Classic preview ignored the compiled lane button dimensions")
    assert(skinWidth == lane.buttonWidth and skinHeight == lane.buttonHeight,
        "Classic icon skin painter did not receive the compiled button dimensions")
    assert(lane.width == originalWidth and lane.height == originalHeight
        and lane.buttonWidth == originalButtonWidth and lane.buttonHeight == originalButtonHeight
        and lane.iconStyle == originalIconStyle,
        "Classic preview mutated the compiled indicator lane")
    lane.width, lane.height = compiledWidth, compiledHeight
end
assert(A3.ResolveAuraPreviewConfig == resolveAuraPreviewConfig, "configured preview test left a resolver stub installed")
local sampleOwner = h.env.CreateFrame("Frame", nil, frame)
local bar = GF.PreviewSpellSample(frame, sampleOwner,
    { enabled = true, visual = "bar", size = 24, width = 100, color = { 0.2, 0.4, 0.6, 0.8 } })
assert(bar._durationBar:IsShown() and bar._durationBar:GetWidth() == 68, "bar sample lost its partial duration fill")
assert(not bar._msufA3ClassicIndicatorSwatch or not bar._msufA3ClassicIndicatorSwatch:IsShown(),
    "icon glow adapter covered the bar sample with a solid swatch")
GF.PreviewSpellIndicators(frame, "party", frame.MSUFSpec)
scene:Deactivate()
assert(not Playing(), "closing preview kept native animation alive")
print("group_preview_configured_glow_smoke " .. flavor .. ": configured halo/ants reuse and idle cleanup passed")

if classic then
    h:SetRoster({ "player", "party1" })
    local entry = { includeSpellIDs = { [aura.spellId] = true }, frame = { type = "border" } }
    local member = h.env.CreateFrame("Frame", nil, host)
    member.MSUFUnitKey, member._msufIsGroupFrame, member._msufGFKind = "party1", true, "party"
    member.hpBar = h.env.CreateFrame("StatusBar", nil, member)
    member.MSUFSpec = { scope = "group", spellIndicators = { enabled = true, style = { showStacks = true }, items = { entry } } }
    local function Display(kind)
        entry.placed = kind and { type = kind, size = 14 } or nil
        A3.BumpRuntimeConfig()
        h.UF.ApplyElementToFrame(member, "Auras")
        local lane = assert(member._msufA3State.lanes.spellIndicator1)
        return assert(lane[1]), lane.config
    end
    for _, kind in ipairs({ false, "icon", false }) do
        local button, cfg = Display(kind)
        assert(button._msufA3ClassicFrameEffectRoot:IsShown())
        assert(button.Icon:IsShown() == (kind == "icon"), "frame-only spell drew an icon")
        assert(cfg.showTooltip == (kind == "icon"), "invisible indicator captured mouseover")
    end
    print("PASS Classic frame-only spell")
    for count = 0, 2 do
        aura.applications = count
        local number = Display("number")
        assert(tonumber(number.Count:GetText()) == count)
        local button = Display("icon")
        local expected = count > 1 and tostring(count) or ""
        assert(button == number and tostring(button.Count:GetText() or "") == expected, "stale Number text on Icon")
        h.UF.elements.Auras.Update(member, "UNIT_AURA", "party1", { updatedAuraInstanceIDs = { aura.auraInstanceID } })
        assert(tostring(button.Count:GetText() or "") == expected, "stale stack text on refresh")
    end
    print("PASS Classic indicator stack reuse")
    targetPresent = true
    local target = h.env.CreateFrame("Frame", nil, host)
    local border = { purge = true, dispel = true, dispelTrigger = "DISPEL_TYPE", prioEnabled = true, prioOrder = { "purge", "dispel" } }
    target.MSUFUnitKey, target.MSUFSpec = "target", { border = border }
    aura.isStealable, stealable = true, aura
    A3.BumpRuntimeConfig()
    h.UF.ApplyElementToFrame(target, "Auras")
    assert(target._msufA3PurgeActive and target._msufA3DispelActive, "both sensors must start active")
    border.dispel = false
    A3.InvalidateUnitRuntimeConfig("target")
    h.UF.ApplyElementToFrame(target, "Auras")
    assert(target._msufA3PurgeActive and not target._msufA3DispelActive, "disabling Dispel cleared Purge")
    h.UF.elements.Auras.Update(target, "UNIT_AURA", "target", { updatedAuraInstanceIDs = { aura.auraInstanceID } })
    assert(target._msufA3PurgeActive)
    stealable = nil
    h.UF.elements.Auras.Update(target, "UNIT_AURA", "target", { removedAuraInstanceIDs = { aura.auraInstanceID } })
    assert(not target._msufA3PurgeActive, "Purge outlived its buff")
    print("PASS Classic independent Purge")
end
