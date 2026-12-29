-- Group colors, contextual pickers and compiled health specs own their scope.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, selected = arg[2] or "Mainline", arg[3]
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "opt_colors", clientScriptBindings = true,
    beforeCore = function(world) world.env.MAX_TOTEMS = 4 end })
local M, GF = mw.M, mw.core.GF
mw.env.TotemFrame = false
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, "menu_group_color_independence: " .. message)
end
local function Settle()
    for _ = 1, 12 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(500)
    end
end
Settle()
local db = M.EnsureDB()
local general = db.general
local scopes = { "party", "raid", "mythicraid" }
general.barMode, general.enableHealthGradient = "dark", false
general.barBgColorMode, general.barBgFillMode = "class", "full"
general.healthGradientLowR, general.healthGradientLowG, general.healthGradientLowB = .71, .12, .23
for _, kind in ipairs(scopes) do
    db["gf_" .. kind].gfBarMode = "GRADIENT"
end
mw.core.UF.Config.Refresh()
local function Targets(ref, scope)
    return M.ResolveContextColorReferences({ ref }, { group = true, scope = scope, healthMode = "GRADIENT" })
end
local function GlobalUntouched()
    Check(general.barMode == "dark" and general.enableHealthGradient == false, "group edit enabled unit gradient")
    Check(general.healthGradientLowR == .71 and general.healthGradientLowG == .12
        and general.healthGradientLowB == .23, "group edit changed unit stops")
    Check(general.barBgColorMode == "class" and general.barBgFillMode == "full", "group edit changed unit background")
end
if not selected or selected == "runtime" then
    for _, kind in ipairs(scopes) do
        local conf = db["gf_" .. kind]
        GF.InvalidateCompiledSpecs(kind)
        local spec = GF.GetCompiledSpec(kind)
        Check(spec.health.mode == "gradient", kind .. " gradient depends on unit enable")
        Check(spec.health.gradientLowR == .71, kind .. " lost inherited stops")
        for _, stop in ipairs({ "Low", "Mid", "High" }) do
            for i, channel in ipairs({ "R", "G", "B" }) do
                conf["healthGradient" .. stop .. channel] = i / 10
            end
        end
        conf.barBgColorMode, conf.barBgFillMode = "health_gradient", "missing"
        GF.RefreshCompiledSpecDomains(kind, GF.DIRTY_COLOR)
        local refreshed = GF.GetCompiledSpec(kind)
        Check(refreshed == spec, "color refresh discarded cached spec")
        for _, stop in ipairs({ "Low", "Mid", "High" }) do
            for i, channel in ipairs({ "R", "G", "B" }) do
                Check(spec.health["gradient" .. stop .. channel] == i / 10, kind .. " ignores scoped gradient channel")
            end
        end
        local frame = mw.env.CreateFrame("Button", nil, mw.env.UIParent)
        Check(GF.GetCompiledSpec(kind, frame, "raid1").health.gradientLowG == .2, "frame spec lost group colors")
        Check(spec.health.backgroundColorMode == "health_gradient" and spec.health.backgroundFillMode == "missing",
            kind .. " ignores scoped background")
        GF.InvalidateCompiledSpecs(kind)
        spec = GF.GetCompiledSpec(kind)
        Check(spec.health.gradientHighB == .3 and spec.health.backgroundFillMode == "missing", "fresh compile lost colors")
        for _, stop in ipairs({ "Low", "Mid", "High" }) do
            for _, channel in ipairs({ "R", "G", "B" }) do conf["healthGradient" .. stop .. channel] = nil end
        end
        conf.barBgColorMode, conf.barBgFillMode = nil, nil
    end
end
if not selected or selected == "shortcut" then
    for _, kind in ipairs(scopes) do
        local key, conf = "gf_" .. kind, db["gf_" .. kind]
        local targets = Targets("health.current", key)
        Check(#targets == 3, "gradient shortcut needs three stops")
        for i, target in ipairs(targets) do
            local before = target.captureState()
            if i == 1 then Check(target.getRGB() == .71, "shortcut lost inherited RGB") end
            target.setRGB(.31, .42, .53)
            local stop = ({ "Low", "Mid", "High" })[i]
            Check(conf["healthGradient" .. stop .. "R"] == .31, "shortcut edits the wrong owner")
            for _, other in ipairs(scopes) do
                if other ~= kind then Check(db["gf_" .. other]["healthGradient" .. stop .. "R"] == nil, "shortcut edited sibling") end
            end
            GlobalUntouched()
            target.restoreState(before)
            Check(conf["healthGradient" .. stop .. "R"] == nil, "cancel seeded an inherited color")
        end
        conf.barBgColorMode = "health_gradient"
        targets = Targets("health.background.current", key)
        Check(#targets == 3 and targets[1]._msuf2ContextColorId:find(key, 1, true), "background shortcut ignores scoped mode")
        conf.barBgColorMode = "custom"
        targets = Targets("health.background.current", key)
        local target = assert(targets[1])
        local before, oldR, oldOverride = target.captureState(), conf.bgR, conf.barBgColorOverride
        target.setRGB(.19, .29, .39)
        Check(conf.bgR == .19, "background shortcut missed its scope")
        Check(conf.barBgColorOverride == true, "background shortcut left RGB inactive")
        for _, other in ipairs(scopes) do
            if other ~= kind then Check(db["gf_" .. other].bgR ~= .19, "background shortcut edited sibling") end
        end
        target.restoreState(before)
        Check(conf.bgR == oldR and conf.barBgColorOverride == oldOverride and conf.barBgColorMode == "custom",
            "background cancel lost original value")
        conf.barBgColorMode = nil
    end
end
if not selected or selected == "controls" then
    M.ColorsEnsureCategoryBuilt("colors_group_frames")
    M.ColorsOnPainterCategory("group_frames")
    Settle()
    local function Control(suffix)
        for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
            local record = widget._msuf2RuntimeControlRecord
            if record and record.controlId:sub(-#suffix) == suffix then return widget end
        end
        error("group control missing: " .. suffix)
    end
    -- Party CLASS must not lock the shared gradient editor when Raid uses it.
    db.gf_party.gfBarMode = "CLASS"
    M.Refresh()
    local low = Control("group.frame.color.health.gradient.low")
    Check(low:IsEnabled(), "group gradient editor depends on selected unit/group mode")
    local schema = assert(M.ControlSchema)
    for _, stop in ipairs({ "Low", "Mid", "High" }) do
        local declaration = Control("group.frame.color.health.gradient." .. stop:lower())._msuf2ControlSchema
        for _, kind in ipairs(scopes) do
            for _, channel in ipairs({ "R", "G", "B" }) do
                Check(schema.MatchesWrite(declaration, "gf_" .. kind .. ".healthGradient" .. stop .. channel),
                    "group gradient write is undeclared")
            end
        end
        Check(not schema.MatchesWrite(declaration, "general.healthGradient" .. stop .. "R"),
            "inherited unit gradient was declared writable")
    end
    for _, row in ipairs({ { "color", "barBgColorMode" }, { "fill", "barBgFillMode" } }) do
        local declaration = Control("group.frame.background." .. row[1] .. ".mode")._msuf2ControlSchema
        for _, kind in ipairs(scopes) do
            Check(schema.MatchesWrite(declaration, "gf_" .. kind .. "." .. row[2]), "group background write is undeclared")
        end
        Check(not schema.MatchesWrite(declaration, "general." .. row[2]), "unit background was declared writable")
    end
    local tint = Control("group.frame.color.bg")
    local mode = Control("group.frame.background.color.mode")
    local original = tint:_msuf2CaptureColorState()
    tint._msuf2OnColorChanged(.22, .44, .66)
    Settle()
    Check(mode:GetValue() == "custom", "shared tint left mode dropdown stale")
    for _, kind in ipairs(scopes) do
        local root = "gf_" .. kind
        local conf = db[root]
        Check(conf.barBgColorOverride and conf.barBgColorMode == "custom" and conf.bgG == .44, "shared background missed " .. root)
        Check(schema.MatchesWrite(tint._msuf2ControlSchema, root .. ".barBgColorOverride")
            and schema.MatchesWrite(tint._msuf2ControlSchema, root .. ".barBgColorMode"), "undeclared background write")
        Check(schema.MatchesWrite(mode._msuf2ControlSchema, root .. ".barBgColorOverride"), "undeclared mode override")
    end
    tint:_msuf2RestoreColorState(original)
    Settle()
    Check(mode:GetValue() == "GLOBAL", "shared tint cancel left mode dropdown stale")
    for _, kind in ipairs(scopes) do
        local conf = db["gf_" .. kind]
        Check(not conf.barBgColorOverride and conf.barBgColorMode == nil and conf.bgG ~= .44, "shared background cancel missed " .. kind)
    end
    GlobalUntouched()
    M.SyncExternalHistoryState()
    low._msuf2OnColorChanged(.11, .22, .33)
    Settle()
    for _, kind in ipairs(scopes) do
        Check(db["gf_" .. kind].healthGradientLowR == .11, "shared picker missed " .. kind)
        if not M.SupportsFrameScope or M.SupportsFrameScope(kind) then
            Check(GF.GetCompiledSpec(kind).health.gradientLowR == .11, "UI change did not refresh compiled " .. kind)
        end
    end
    GlobalUntouched()
    Check(M.Undo(), "group color is not undoable")
    Settle()
    db, general = M.EnsureDB(), M.EnsureDB().general
    Check(db.gf_raid.healthGradientLowR == nil, "undo lost inheritance")
    Check(M.Redo(), "group color is not redoable")
    Settle()
    db, general = M.EnsureDB(), M.EnsureDB().general
    Check(db.gf_raid.healthGradientLowR == .11, "redo lost group color")
    Control("group.frame.background.color.mode")._msuf2CommandAction.set("health_gradient")
    Control("group.frame.background.fill.mode")._msuf2CommandAction.set("missing")
    Settle()
    for _, kind in ipairs(scopes) do
        Check(db["gf_" .. kind].barBgColorMode == "health_gradient" and db["gf_" .. kind].barBgFillMode == "missing",
            "group background controls missed " .. kind)
    end
    GlobalUntouched()
    Control("group.frame.background.color.mode")._msuf2CommandAction.set("GLOBAL")
    Control("group.frame.background.fill.mode")._msuf2CommandAction.set("GLOBAL")
    Settle()
    for _, kind in ipairs(scopes) do
        Check(db["gf_" .. kind].barBgColorMode == nil and db["gf_" .. kind].barBgFillMode == nil,
            "Follow Global Style seeded a group override")
        if not M.SupportsFrameScope or M.SupportsFrameScope(kind) then
            local health = GF.GetCompiledSpec(kind).health
            Check(health.backgroundColorMode == "class" and health.backgroundFillMode == "full",
                "Follow Global Style did not refresh the group")
        end
    end
    Control("group.frame.background.color.mode")._msuf2CommandAction.set("health_gradient")
    Control("group.frame.background.fill.mode")._msuf2CommandAction.set("missing")
    Settle()
    local defaults = mw.core.ProfileFields.CopySnapshot(db)
    for _, kind in ipairs(scopes) do
        defaults["gf_" .. kind].healthGradientLowR = nil
        defaults["gf_" .. kind].barBgColorMode = nil
        defaults["gf_" .. kind].barBgColorOverride = nil
        db["gf_" .. kind].barBgColorOverride = true
        defaults["gf_" .. kind].barBgFillMode = nil
    end
    mw.core.MSUF_CreateFactoryDefaultProfile = function() return defaults end
    -- The menu's own accent belongs to Miscellaneous: only that page's reset takes it.
    defaults.general.menuAccent, defaults.general.menuAccentColor = "blue", nil
    general.menuAccent, general.menuAccentColor, general.healthGradientLowR = "custom", "ff00aa", .33
    M.SyncExternalHistoryState()
    local accent = M.Theme.MenuAccentSignature(general)
    local function Accent() return M.Theme.MenuAccentSignature(M.EnsureDB().general) end
    Check(M.ResetPageToDefaults("opt_colors"), "Colors reset failed")
    Check(M.EnsureDB().general.healthGradientLowR == .71, "Colors reset missed a frame color")
    Check(M.EnsureDB().general.menuAccentColor == "ff00aa" and Accent() == accent, "Colors reset took the menu accent: " .. Accent())
    for _, kind in ipairs(scopes) do
        local conf = M.EnsureDB()["gf_" .. kind]
        Check(conf.healthGradientLowR == nil and conf.barBgColorMode == nil and conf.barBgFillMode == nil
            and conf.barBgColorOverride == nil,
            "Colors reset missed scoped colors")
    end
    Settle()
    Check(M.Undo() and M.EnsureDB().general.healthGradientLowR == .33 and Accent() == accent, "Colors reset is not undoable")
    Settle()
    -- A full Undo queues a class power apply this world cannot run: no timer runs from here on.
    -- The menu draws its accent and appearance preset once per session: a reset or Undo that changes them asks for the reload.
    local T, ACCENT, PRESET = M.Theme, "MSUF2_ACCENT_RELOAD_REQUIRED", "MSUF2_APPEARANCE_RELOAD_REQUIRED"
    T._menuAccentApplied, T.menuAppearancePreset = accent, T.GetMenuAppearancePreset(M.EnsureDB().general)
    defaults.general.menuAppearancePreset = T.menuAppearancePreset
    M.EnsureDB().general.menuAppearancePreset = T.menuAppearancePreset
    M.SyncExternalHistoryState()
    Check(M.ResetPageToDefaults("opt_misc") and M.EnsureDB().general.menuAccentColor == nil and Accent() ~= accent,
        "Miscellaneous reset kept the menu accent")
    Check(M.IsPromptShown(ACCENT), "the reset changed the menu accent without the reload question")
    Check(M.Undo() and Accent() == accent and not M.IsPromptShown(ACCENT), "the question stayed after Undo brought the drawn accent back")
    Check(M.Redo() and M.IsPromptShown(ACCENT), "Redo changed the menu accent without the reload question")
    M.HidePrompt(ACCENT)
    M.EnsureDB().general.muteMenuSounds = M.EnsureDB().general.muteMenuSounds ~= true
    M.SyncExternalHistoryState()
    Check(M.Undo() and not M.IsPromptShown(ACCENT), "Undo of another setting repeated the declined reload question")
    Check(M.Undo() and Accent() == accent, "the Miscellaneous reset is not undoable")
    defaults.general.menuAppearancePreset = T.menuAppearancePreset == "midnightDark" and "classicGlass" or "midnightDark"
    Check(M.ResetPageToDefaults("opt_misc") and M.IsPromptShown(PRESET) and not M.IsPromptShown(ACCENT),
        "a reset of preset and accent did not ask the one appearance question")
    Check(M.Undo() and not M.IsPromptShown(PRESET) and not M.IsPromptShown(ACCENT), "Undo left a reload question for the drawn look")
end
do
    local raid, mythic = GF.GetConf("raid"), GF.GetConf("mythicraid")
    raid.fontOverride, raid.useGlobalFontColor, raid.fontR, raid.fontG, raid.fontB = true, false, .53, .42, .31
    mythic.fontOverride, mythic.useGlobalFontColor, mythic.fontR, mythic.fontG, mythic.fontB = true, false, .23, .33, .43
    raid.fontStyle = { fontR = true, fontG = true, fontB = true, useGlobalFontColor = true }
    mythic.fontStyle = { fontR = false, fontG = false, fontB = false, useGlobalFontColor = false }
    local before = GF.ResolveFontColor("mythicraid")
    local target = M.ResolveContextColorReferences("font.default.current", { scope = "gf_raid" })[1]
    local saved = target.captureState()
    target.setRGB(.08, .15, .17)
    Check(GF.ResolveFontColor("mythicraid") == .08, "group color edit did not reach Mythic Raid")
    mythic.fontStyle.fontOutline = true
    target.restoreState(saved)
    Check(GF.ResolveFontColor("mythicraid") == before and mythic.fontR == .23, "Cancel activated a dormant Mythic Raid tint")
    for _, key in ipairs({ "fontR", "fontG", "fontB", "useGlobalFontColor" }) do
        Check(mythic.fontStyle[key] == false and raid.fontStyle[key] == true, "Cancel lost ownership of " .. key)
    end
    Check(mythic.fontStyle.fontOutline == true, "Cancel reset an unrelated mark")
end
print("menu_group_color_independence: " .. flavor .. " " .. checks .. " checks passed")
