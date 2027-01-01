-- A full profile retains absent per-unit overrides and explicit values through import and reload.
local root, flavor = assert(arg[1]):gsub("\\", "/"), assert(arg[2])
local C = dofile(root .. "/tools/profile_corpus_golden.lua")
local function Login(saved)
    local world = C.NewWorld(root, flavor, "Tester-Realm")
    C.Login(world, saved)
    return world
end

-- /msuf reset gives every frame the name, health and power text of a fresh profile: saved, on the frame and after a reload.
-- Other text settings, on/off switches, group frames and units this client lacks keep their values.
do
    local world = Login({})
    local core, db = world.core, world.env.MSUF_DB
    local dispatch, supports = core.SlashCommands.Dispatch, core.Client.SupportsUnit
    local factory = assert(core.PublicGlobals.MSUF_CreateFactoryDefaultProfile())
    core.PublicGlobals.MSUF_NormalizeProfileDefaults(factory, true)
    assert(factory.player.showPowerText == true and factory.targettarget.showPowerText == false,
        "control, the factory no longer has both power text defaults")
    local units = { "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }
    local switches = { { "showName", "showName" }, { "showHP", "showHealthText" }, { "showPowerText", "showPowerText" } }
    local wrong = {}
    local function Expect(actual, expected, label)
        if actual ~= expected then
            wrong[#wrong + 1] = ("%s is %s, not %s"):format(label, tostring(actual), tostring(expected))
        end
    end
    local function Spec(from, unit) return from.core.UF.Config.CompileSpec(unit, {}) end
    local function Shown(from, unit, text)
        for _, side in ipairs({ "Left", "Center", "Right" }) do
            local region = from.core.UF.frames[unit][text .. side]
            if region and region:IsShown() then return true end
        end
        return false
    end
    local function ExpectLive(from, shown, moment)
        for _, unit in ipairs({ "player", "target" }) do
            Expect(Shown(from, unit, "hpText"), shown, "control, " .. moment .. ": " .. unit .. " health text on the frame")
            Expect(Shown(from, unit, "powerText"), shown, moment .. ": " .. unit .. " power text on the frame")
        end
    end
    local function ExpectFactory(from, moment)
        local profile = from.env.MSUF_DB
        for _, switch in ipairs(switches) do
            local key, field = switch[1], switch[2]
            local label = (key == "showPowerText" and "" or "control, ") .. moment .. ": "
            for _, unit in ipairs(units) do
                if supports(unit) then Expect(profile[unit][key], factory[unit][key], label .. unit .. "." .. key) end
            end
            for _, unit in ipairs({ "player", "target", "targettarget" }) do
                Expect(Spec(from, unit)[field], factory[unit][key], label .. unit .. " spec " .. field)
            end
        end
        ExpectLive(from, true, moment)
        Expect(profile.focus.powerFontSize, 17, "control, " .. moment .. ": focus.powerFontSize")
        Expect(profile.focus.showPowerBar, false, "control, " .. moment .. ": focus.showPowerBar")
        Expect(profile.focus.enabled, false, "control, " .. moment .. ": focus.enabled")
        Expect(profile.pettarget.enabled, false, "control, " .. moment .. ": pettarget.enabled")
        Expect(profile.gf_party.showPowerText, true, "control, " .. moment .. ": gf_party.showPowerText")
    end
    for _, unit in ipairs({ "player", "target" }) do
        assert(Shown(world, unit, "hpText") and Shown(world, unit, "powerText"), "control, a fresh " .. unit .. " frame shows no texts")
    end
    for _, unit in ipairs(units) do
        for _, switch in ipairs(switches) do db[unit][switch[1]] = not factory[unit][switch[1]] end
    end
    db.focus.powerFontSize, db.focus.showPowerBar, db.focus.enabled = 17, false, false
    db.pettarget.enabled, db.gf_party.showPowerText = true, true
    core.UF.Apply(nil)
    for _, unit in ipairs({ "player", "target" }) do
        assert(not Shown(world, unit, "hpText") and not Shown(world, unit, "powerText"), "control, " .. unit .. " kept a hidden text")
    end
    dispatch("reset")
    assert(db.player.showHP == false and db.player.showPowerText == false, "control, the reset did not wait for its confirmation")
    dispatch("reset confirm")
    assert(world.env.MSUF_DB == db, "control, the reset replaced the profile")
    ExpectFactory(world, "after the reset")
    for _, unit in ipairs(units) do
        if not supports(unit) then
            for _, switch in ipairs(switches) do
                Expect(db[unit][switch[1]], not factory[unit][switch[1]], "control, unsupported " .. unit .. "." .. switch[1])
            end
        end
    end
    world:FireEvent("PLAYER_LOGOUT")
    local reloaded = Login({ MSUF_GlobalDB = C.Copy(world.env.MSUF_GlobalDB), MSUF_DB = C.Copy(world.env.MSUF_DB) })
    ExpectFactory(reloaded, "after the reload")
    -- An old profile has only showPower, which the frame still reads.
    local old = reloaded.env.MSUF_DB
    for unit, shown in pairs({ player = false, targettarget = true }) do
        old[unit].showPowerText, old[unit].showPower = nil, shown
        Expect(Spec(reloaded, unit).showPowerText, shown, "control, old profile: " .. unit .. " spec showPowerText")
    end
    reloaded.core.SlashCommands.Dispatch("reset")
    reloaded.core.SlashCommands.Dispatch("reset confirm")
    for _, unit in ipairs({ "player", "targettarget" }) do
        Expect(old[unit].showPower, factory[unit].showPower, "control, old profile after the reset: " .. unit .. ".showPower")
        Expect(Spec(reloaded, unit).showPowerText, factory[unit].showPowerText,
            "old profile after the reset: " .. unit .. " spec showPowerText")
    end
    assert(#wrong == 0, flavor .. ": /msuf reset did not restore the text switches\n" .. table.concat(wrong, "\n"))
end

local source, destination = Login({}), Login({})
local db = source.env.MSUF_DB
for _, key in ipairs({ "gcdBarColorEnabled", "gcdBarColor", "gcdBarSpellColor", "gcdBarTimeColor", "focusKickTextColor" }) do
    assert(source.core.ProfileFields.GeneralSyncOwner(key) == "castbars", "GCD castbar sync lost " .. key)
    assert(source.core.ProfileFields.GeneralKeyInKind(key, "colors"), "GCD color export lost " .. key)
end
for _, key in ipairs({ "gcdBarSpellFont", "gcdBarTimeShadow", "focusKickTextShadowOpacity", "arenaCastTargetNameRendering" }) do
    assert(source.core.ProfileFields.GeneralSyncOwner(key) == "castbars"
        and source.core.ProfileFields.GeneralKeyInKind(key, "castbar"), "incorrect castbar style owner " .. key)
end
local fadeScopes = { "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }
local featureDefaults = { castbarFadeEnabled = false, castbarPlayerShowSpellRank = false, castbarPlayerShowTargetName = false,
    castbarPlayerTargetNamePosition = "BELOW", castbarPlayerTargetNameFontSize = 10, castbarPlayerTargetNameAlign = "RIGHT",
    castbarPlayerTargetNameOffsetX = 0, castbarPlayerTargetNameOffsetY = 1 }
for _, scope in ipairs(fadeScopes) do db[scope].fadeInOnShow = nil end
for key in pairs(featureDefaults) do db.general[key] = nil end
source.core.ProfileIOEnsureCompleteProfileDB()
for _, scope in ipairs(fadeScopes) do assert(db[scope].fadeInOnShow == false, "current profile lacks fade default: " .. scope) end
for key, value in pairs(featureDefaults) do assert(db.general[key] == value, "current profile lacks castbar default: " .. key) end
db.player.fadeInOnShow, db.target.fadeInOnShow = true, false
db.general.castbarFadeEnabled, db.general.castbarPlayerShowSpellRank, db.general.castbarPlayerShowTargetName = true, false, true
db.general.castbarPlayerTargetNameFontSize, db.general.castbarPlayerTargetNameOffsetX = 13, 0
db.general.castbarPlayerTargetNameOffsetY = -9
db.general.castbarTargetGlowMode = "OFF"
db.general.castbarTargetTimeRendering, db.general.castbarTargetTimeShadow = "SHARP", false
db.general.castbarPlayerTargetNameShadowOpacity, db.general.castbarPlayerTargetNameShadowDistance = .45, 2
db.player.colorHealthTextByHealth, db.player.healthTextColorR = "CUSTOM", .38
db.player.fontStyle = { colorHealthTextByHealth = true, healthTextColorR = true }
db.focus.powerTextColorByType, db.focus.powerTextColorG = "CUSTOM", .53
db.focus.fontStyle = { powerTextColorByType = true, powerTextColorG = true }
-- Transfer a mixture of legacy sparse, linked and intentionally dormant text.
db.general.unitFrameText = { enabled = true, fontKey = "ARIALN", textBackdrop = true, fontTextAlpha = .8 }
db.general.groupFrameText = { enabled = false, fontKey = "FRIZQT", textBackdrop = false }
db.target.textBackdrop, db.target.fontStyle = false, { textBackdrop = false }
db.target.savedFontStyle = { textBackdrop = true, fontMonochrome = false }
db.general.castbarTimerTextOwn, db.general.castbarTimerTextShadow = true, false
db.general.castbarTimers = { feign = { timeOwn = false, timeShadow = true } }
db.bars.classPowerTextStyles = { shared = { Own = true, Shadow = false }, mana = { Own = false, Shadow = true } }
db.gameplay = db.gameplay or {}
db.gameplay.combatTimerOwn, db.gameplay.combatStateOwn, db.gameplay.combatStateShadow = true, false, false
db.general.gcdBarColorEnabled, db.general.gcdBarColor = true, { .21, .34, .55 }
db.bars.classPowerTextAlign, db.target.eliteIconAnchor = "RIGHT", "NAMELEFT"
local layout = db.auras3.perUnit.target.layout
layout.buffIconOpacityPercent, layout.debuffIconOpacityPercent = 0, 68
local function CheckFeatureDefaults(world)
    local profile = world.env.MSUF_DB
    assert(profile.player.fadeInOnShow == true and profile.target.fadeInOnShow == false, "explicit appearance overrides were lost")
    for _, scope in ipairs(fadeScopes) do assert(profile[scope].fadeInOnShow ~= nil, "roundtrip lacks fade default: " .. scope) end
    local g = profile.general
    assert(g.castbarTargetTimeRendering == "SHARP" and g.castbarTargetTimeShadow == false
        and g.castbarPlayerTargetNameShadowOpacity == .45 and g.castbarPlayerTargetNameShadowDistance == 2,
        "castbar text overrides lost")
    assert(profile.player.colorHealthTextByHealth == "CUSTOM" and profile.player.healthTextColorR == .38
        and profile.player.fontStyle.healthTextColorR and profile.focus.powerTextColorByType == "CUSTOM"
        and profile.focus.powerTextColorG == .53 and profile.focus.fontStyle.powerTextColorG,
        "sparse text color ownership lost")
    local target = world.core.UF.Config.CompileSpec("target", {})
    assert(target.font == world.core.MSUF_GetFontPathForKey("ARIALN") and target.textColor.a == .8 and target.fontShadow,
        "target failed to inherit the active unit family")
    assert(profile.target.textBackdrop == false and profile.target.fontStyle.textBackdrop == false
        and profile.target.savedFontStyle.textBackdrop and profile.target.savedFontStyle.fontMonochrome == false,
        "a dormant text style or explicit false disappeared")
    assert(g.groupFrameText.enabled == false and g.groupFrameText.textBackdrop == false,
        "dormant group family was enabled or lost")
    assert(g.castbarTimerTextOwn and g.castbarTimerTextShadow == false and g.castbarTimers.feign.timeOwn == false
        and g.castbarTimers.feign.timeShadow, "timer ownership lost")
    local resources = profile.bars.classPowerTextStyles
    assert(resources.shared.Own and resources.shared.Shadow == false and resources.mana.Own == false and resources.mana.Shadow,
        "resource inheritance was flattened")
    assert(profile.gameplay.combatTimerOwn and profile.gameplay.combatStateOwn == false
        and profile.gameplay.combatStateShadow == false, "gameplay text restyled on transfer")
    assert(g.castbarTargetGlowMode == "OFF" and g.gcdBarColorEnabled and g.gcdBarColor[2] == .34, "castbar overrides lost")
    assert(profile.bars.classPowerTextAlign == "RIGHT" and profile.target.eliteIconAnchor == "NAMELEFT", "text or elite anchor lost")
    local lane = profile.auras3.perUnit.target.layout
    assert(lane.buffIconOpacityPercent == 0 and lane.debuffIconOpacityPercent == 68, "aura lane opacities lost")
    assert(g.castbarFadeEnabled == true and g.castbarPlayerShowSpellRank == false and g.castbarPlayerShowTargetName == true,
        "explicit castbar feature choices were lost")
    assert(g.castbarPlayerTargetNamePosition == "BELOW" and g.castbarPlayerTargetNameAlign == "RIGHT"
        and g.castbarPlayerTargetNameFontSize == 13 and g.castbarPlayerTargetNameOffsetX == 0 and g.castbarPlayerTargetNameOffsetY == -9,
        "cast recipient defaults or explicit zero changed")
end
local function Read(world)
    return world.core.UF.Config.CompileSpec("target", {})
end
local factory = Read(source)
local x, y, layer, alpha = factory.status.elite.x, factory.status.elite.y, factory.status.elite.layer, factory.range.alpha
db.general.eliteIconOffsetX, db.general.eliteIconOffsetY, db.general.eliteIconLayer = 41, 11, 4
db.general.eliteIconSize = factory.status.elite.size + 9
db.general.rangeFadeAlpha = 0.67
db.target.eliteIconOffsetX, db.target.eliteIconOffsetY, db.target.eliteIconLayer = nil, 0, nil
db.target.eliteIconSize = factory.status.elite.size
db.target.rangeFadeEnabled, db.target.rangeFadeAlpha = false, nil

-- A frame's own One color (healthBarColorR/G/B) wins on that frame only, also under its own Unified scheme. Frames without
-- one, a frame whose scheme is not Unified and the unified power bar keep the All frames color.
local g = db.general
g.barMode, g.unifiedBarR, g.unifiedBarG, g.unifiedBarB = "unified", .2, .3, .4
-- The old field is a fallback. Check it alone, then transfer a profile whose current choice disagrees with it.
g.powerColorMode, g.powerBarColorMode = nil, "unified"
local legacy = source.core.UF.Config.CompileSpec("player", {}).power
assert(legacy.mode == "unified" and legacy.r == .2 and legacy.g == .3 and legacy.b == .4, "legacy unified power color lost")
g.powerColorMode, g.powerBarColorMode = "unified", "class"
db.player.healthBarColorR, db.player.healthBarColorG, db.player.healthBarColorB = .7, .1, .5
db.target.healthColorMode, db.target.healthBarColorR, db.target.healthBarColorG, db.target.healthBarColorB = "DARK", .9, .9, .9
db.targettarget.healthColorMode, db.targettarget.healthBarColorR, db.targettarget.healthBarColorG, db.targettarget.healthBarColorB =
    "UNIFIED", .6, .5, .4
local function Color(part, r, gg, b) return part.r == r and part.g == gg and part.b == b end
local function CheckOwnColor(world)
    local Config, profile = world.core.UF.Config, world.env.MSUF_DB
    local player, target = Config.CompileSpec("player", {}), Config.CompileSpec("target", {})
    local own, pet = Config.CompileSpec("targettarget", {}), Config.CompileSpec("pet", {})
    assert(player.health.mode == "unified" and Color(player.health, .7, .1, .5), "the frame's own health color lost")
    assert(Color(own.health, .6, .5, .4), "the own color ignored the frame's own Unified scheme")
    assert(pet.health.mode == "unified" and Color(pet.health, .2, .3, .4), "a frame without its own color left All frames")
    assert(target.health.mode == "dark" and not Color(target.health, .9, .9, .9), "the own color leaked into Dark")
    assert(profile.general.powerColorMode == "unified", "current power color setting lost")
    assert(player.power.mode == "unified" and Color(player.power, .2, .3, .4), "the power bar took the health color")
    assert(profile.pet.healthBarColorR == nil and profile.player.healthBarColorB == .5, "the own color changed in transfer")
end

local function Check(world, expectedX)
    CheckFeatureDefaults(world)
    CheckOwnColor(world)
    local target = world.env.MSUF_DB.target
    local spec = Read(world)
    assert(spec.status.elite.x == expectedX and spec.status.elite.y == 0 and spec.status.elite.layer == 4,
        "target elite icon lost inherited geometry or explicit zero")
    assert(spec.status.elite.size == factory.status.elite.size and spec.range.enabled == false,
        "explicit factory-equal size or disabled range fade was lost")
    assert(spec.range.alpha == 0.67, "target range opacity stopped inheriting the global setting")
    assert(target.eliteIconOffsetX == nil and target.eliteIconLayer == nil and target.rangeFadeAlpha == nil,
        "full-profile import converted inherited values to explicit overrides")
end
Check(source, 41)
local send, receive = source.core.PublicGlobals, destination.core.PublicGlobals
local ok, text = send.MSUF_ExportExternal(source.env.MSUF_ActiveProfile)
assert(ok and type(text) == "string")
assert(receive.MSUF_ImportExternal(text, "Transferred"))
assert(receive.MSUF_SwitchProfile("Transferred"))
Check(destination, 41)
receive.MSUF_EnsureDB(true)
destination.env.MSUF_DB.general.eliteIconOffsetX = 57
Check(destination, 57)
destination:FireEvent("PLAYER_LOGOUT")
local reloaded = Login({ MSUF_GlobalDB = C.Copy(destination.env.MSUF_GlobalDB), MSUF_DB = C.Copy(destination.env.MSUF_DB) })
Check(reloaded, 57)
local untouched = Read(Login({}))
assert(untouched.status.elite.x == x and untouched.status.elite.y == y and untouched.status.elite.layer == layer
    and untouched.range.alpha == alpha, "import changed the fresh profile defaults")
local fresh = Login({})
local own = fresh.env.MSUF_DB.player
assert(own.healthBarColorR == nil and own.healthBarColorG == nil and own.healthBarColorB == nil, "a fresh profile wrote an own color")
print("PASS " .. flavor .. " full profile keeps inherited target geometry and range opacity through reload")
