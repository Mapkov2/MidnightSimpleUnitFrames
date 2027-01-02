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

-- A portrait that is off keeps its side in its own record, so every path that carries the record carries the side.
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local ClientWorld = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local function Menu(saved)
    local world = Login(saved)
    world:LoadGraph("MidnightSimpleUnitFrames_Options",
        ClientWorld.Graph(root, ClientWorld.OptionsTOC(world.client.tocSuffix or flavor), "enUS", nil), world.options)
    return MenuWorld.Open(root, flavor, { world = world, clientScriptBindings = true })
end
local function Record(mw, scope) return mw.env.MSUF_DB[scope == "party" and "gf_party" or scope] end
local function Expect(mw, scope, mode, side, label)
    local conf = Record(mw, scope)
    assert((conf.portraitMode or "OFF") == mode and conf.portraitSide == side, ("%s: %s portrait is %s/%s, expected %s/%s"):format(
        label, scope, tostring(conf.portraitMode), tostring(conf.portraitSide), mode, tostring(side)))
end
local function Portrait(mw, scope, suffix)
    local ui = Rows.Open(mw, scope)
    local part = assert(ui.partByKey.Portrait)
    local function Is(row) return row and row.control:sub(-#suffix) == suffix and row end
    local row = Is(part.presence)
    for _, candidate in ipairs(part.settings) do row = row or Is(candidate) end
    assert(ui:Reveal(ui.scope, part.key, assert(row, scope .. " has no row " .. suffix)))
    mw:RunTimers()
    return assert(ui.unitEditorWidgets[row.key]), row, ui
end
local function Toggle(mw, scope)
    MenuWorld.FireScript(Portrait(mw, scope, "portrait.enabled"), "OnClick", "LeftButton")
    mw:RunTimers()
end
local function Place(mw, scope, side)
    if (Record(mw, scope).portraitMode or "OFF") == "OFF" then Toggle(mw, scope) end
    if scope ~= "party" then
        mw.M.UnitPage.SetPortraitValue(scope, "portraitPlacement", "ATTACHED")
        mw:RunTimers()
    end
    for _, button in ipairs(Portrait(mw, scope, "portrait.position").buttons) do
        if button._msuf2Value == side then MenuWorld.FireScript(button, "OnClick", "LeftButton") end
    end
    mw:RunTimers()
    Expect(mw, scope, side, nil, "position")
end
local function AllFrames(mw, on)
    local widget = Rows.Show(mw, "all frames", function(row) return row.control == "menu2.frame.defaults.shared.portrait.mode" end)
    widget._msuf2CommandAction.set(on and "2D" or "OFF")
    mw:RunTimers()
end
local function SavedText(mw)
    mw.world:FireEvent("PLAYER_LOGOUT")
    return { MSUF_GlobalDB = C.Copy(mw.env.MSUF_GlobalDB) }
end

-- Reload: off at Right comes back at Right, off at Left at Left, and a portrait that stays on is unchanged.
local mw = Menu({})
for scope, conf in pairs(mw.env.MSUF_DB) do
    assert(type(conf) ~= "table" or conf.portraitSide == nil, "a fresh profile writes a remembered side: " .. tostring(scope))
end
for scope, side in pairs({ target = "RIGHT", party = "RIGHT", pet = "LEFT", player = "RIGHT" }) do
    Place(mw, scope, side)
    if scope ~= "player" then Toggle(mw, scope) end
end
mw = Menu(SavedText(mw))
for scope, side in pairs({ target = "RIGHT", party = "RIGHT", pet = "LEFT" }) do
    assert((Record(mw, scope).portraitMode or "OFF") == "OFF", scope .. " portrait came back on by itself")
    Toggle(mw, scope)
    assert(Record(mw, scope).portraitMode == side, ("%s portrait returned %s after off, reload and on, expected %s"):format(
        scope, tostring(Record(mw, scope).portraitMode), side))
    Expect(mw, scope, side, nil, "on after reload")
end
Expect(mw, "player", "RIGHT", nil, "left on over the reload")

-- One step of Undo and Redo takes side and mode together.
local M, core = mw.M, mw.core
for _, scope in ipairs({ "target", "party" }) do
    local widget, saved = Portrait(mw, scope, "portrait.enabled"), (scope == "party" and "gf_party" or scope) .. ".portraitSide"
    assert(M.ControlSchema.MatchesWrite(widget._msuf2ControlSchema, saved), "the switch does not declare " .. saved)
    local steps = M.GetHistoryState().undoCount
    Toggle(mw, scope)
    Expect(mw, scope, "OFF", "RIGHT", "off")
    assert(M.GetHistoryState().undoCount == steps + 1, scope .. " switch is not one undo step")
    assert(M.Undo()) mw:RunTimers()
    Expect(mw, scope, "RIGHT", nil, "undo of off")
    assert(M.Redo()) mw:RunTimers()
    Expect(mw, scope, "OFF", "RIGHT", "redo of off")
    Toggle(mw, scope)
    Expect(mw, scope, "RIGHT", nil, "on")
    assert(M.Undo()) mw:RunTimers()
    Expect(mw, scope, "OFF", "RIGHT", "undo of on")
    assert(M.Redo()) mw:RunTimers()
end

-- The All frames switch keeps each frame's own side. It reaches the frames that show its value (off), not one set apart from it.
for _, scope in ipairs({ "target", "party", "pet" }) do Toggle(mw, scope) end
AllFrames(mw, true)
Expect(mw, "target", "RIGHT", nil, "All frames first on")
Expect(mw, "party", "RIGHT", nil, "All frames first on")
Expect(mw, "pet", "LEFT", nil, "All frames first on")
AllFrames(mw, false)
Expect(mw, "target", "OFF", "RIGHT", "All frames off")
Expect(mw, "party", "OFF", "RIGHT", "All frames off")
Expect(mw, "pet", "OFF", nil, "All frames off")
AllFrames(mw, true)
Expect(mw, "target", "RIGHT", nil, "All frames on")
Expect(mw, "party", "RIGHT", nil, "All frames on")
Expect(mw, "pet", "LEFT", nil, "All frames on")

-- A copied look takes the side along and clears one the destination remembered.
Toggle(mw, "target") Toggle(mw, "pet")
assert(M.UnitPage.CopyUnitSettings("target", "pet", { portrait = true })) mw:RunTimers()
Expect(mw, "pet", "OFF", "RIGHT", "copy of a right portrait")
Toggle(mw, "pet") Place(mw, "pet", "LEFT") Toggle(mw, "pet")
assert(M.UnitPage.CopyUnitSettings("pet", "target", { portrait = true })) mw:RunTimers()
Expect(mw, "target", "OFF", nil, "copy of a left portrait")

-- The reset of the Portrait part waits for the portrait, whose record holds no remembered side then.
for _, scope in ipairs({ "target", "party" }) do
    Place(mw, scope, "RIGHT") Toggle(mw, scope)
    Portrait(mw, scope, "portrait.enabled")
    local function PartReset()
        local _, _, ui = Portrait(mw, scope, "portrait.enabled")
        local accept
        local confirm = M.ConfirmEditorReset
        M.ConfirmEditorReset = function(_, spec) accept = spec.onAccept end
        ui.mod.adapter.ResetPart.Prompt(ui, ui.partByKey.Portrait)
        M.ConfirmEditorReset = confirm
        return accept
    end
    assert(not PartReset(), scope .. ": the part reset runs on a portrait that is off")
    Toggle(mw, scope)
    local key = scope == "party" and "portraitAlpha" or "portraitZoom"
    Record(mw, scope)[key] = key == "portraitAlpha" and 41 or 180
    assert(assert(PartReset(), scope .. ": no part reset")()) mw:RunTimers()
    assert(Record(mw, scope)[key] ~= 41 and Record(mw, scope)[key] ~= 180, scope .. ": the part reset changed nothing")
    assert(Record(mw, scope).portraitSide == nil, scope .. ": the part reset left a remembered side")
end

-- The reset of the whole frame forgets the side.
for scope, page in pairs({ target = "uf_target", party = "gf_editor" }) do
    Place(mw, scope, "RIGHT") Toggle(mw, scope)
    Expect(mw, scope, "OFF", "RIGHT", "before the frame reset")
    assert(M.ResetPageToDefaults(page)) mw:RunTimers()
    assert(Record(mw, scope).portraitSide == nil, scope .. ": the frame reset left a remembered side")
end

-- Two profiles keep separate sides, and a sync group carries the side with the mode.
local public, variants = core.PublicGlobals, core.ProfileVariants
Place(mw, "target", "RIGHT") Toggle(mw, "target")
assert(public.MSUF_CreateProfile("Second") and public.MSUF_SwitchProfile("Second")) mw:RunTimers()
Place(mw, "target", "LEFT") Toggle(mw, "target") Toggle(mw, "target")
Expect(mw, "target", "LEFT", nil, "second profile")
assert(public.MSUF_SwitchProfile("Default")) mw:RunTimers()
Toggle(mw, "target")
Expect(mw, "target", "RIGHT", nil, "first profile")
assert(core.ProfileSync.Replace({ { name = "Portraits", members = { Default = true, Second = true },
    modules = { unitframes = true, groupframes = true }, exclude = {} } }))
for _, scope in ipairs({ "target", "party" }) do
    Place(mw, scope, "RIGHT") Toggle(mw, scope)
    assert(core.ProfileSync.Flush())
    local member = mw.env.MSUF_GlobalDB.profiles.Second[scope == "party" and "gf_party" or scope]
    assert((member.portraitMode or "OFF") == "OFF" and member.portraitSide == "RIGHT", "sync lost the side of " .. scope)
    Toggle(mw, scope)
    assert(core.ProfileSync.Flush())
    member = mw.env.MSUF_GlobalDB.profiles.Second[scope == "party" and "gf_party" or scope]
    assert(member.portraitMode == "RIGHT" and member.portraitSide == nil, "sync kept an old side of " .. scope)
end
assert(core.ProfileSync.Replace({}))

-- A variant that switches the portrait off holds the side, and its end brings the base back without one.
assert(variants.Replace(mw.env.MSUF_DB, { version = 1, entries = { { name = "Off", conditions = { manual = true }, patch = {} } } }))
assert(variants.BeginRecording("Off"))
Toggle(mw, "target")
assert(variants.SaveRecording())
Expect(mw, "target", "RIGHT", nil, "base of the variant")
assert(variants.SetManual("Off")) variants.RequestApply("TEST", true) mw:RunTimers()
Expect(mw, "target", "OFF", "RIGHT", "variant")
Toggle(mw, "target")
Expect(mw, "target", "RIGHT", nil, "on inside the variant")
Toggle(mw, "target")
Expect(mw, "target", "OFF", "RIGHT", "off inside the variant")
variants.SetManual(nil) variants.RequestApply("TEST", true) mw:RunTimers()
Expect(mw, "target", "RIGHT", nil, "variant ended")
assert(variants.Replace(mw.env.MSUF_DB, nil))

-- Export and import keep the side; an older string without it still opens at Left.
Toggle(mw, "target") Toggle(mw, "party")
local exported, string = public.MSUF_ExportExternal(mw.env.MSUF_ActiveProfile)
assert(exported and public.MSUF_ImportExternal(string, "Carried") and public.MSUF_SwitchProfile("Carried")) mw:RunTimers()
for _, scope in ipairs({ "target", "party" }) do
    Expect(mw, scope, "OFF", "RIGHT", "import")
    Record(mw, scope).portraitSide = nil
    Toggle(mw, scope)
    Expect(mw, scope, "LEFT", nil, "a profile without a remembered side")
end
print("PASS " .. flavor .. " a switched-off portrait keeps its side through reload, undo, copy, reset, sync, variants and import")
