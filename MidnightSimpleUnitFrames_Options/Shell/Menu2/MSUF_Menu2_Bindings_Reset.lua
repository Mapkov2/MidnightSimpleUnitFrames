local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 binding layer: page resets.
-- Owns the per-page "Reset to defaults" key tables, the reset handlers, the
-- runtime cache purge and apply fanout that follow a reset, and the confirm
-- popup. Split from MSUF_Menu2_Bindings.lua: it loads right after the History
-- sibling, picks the shared aliases from M and publishes the same M.* names
-- (M.PageHasReset, M.BuildPageResetWarning, M.ResetPageToDefaults,
-- M.ShowPageResetConfirm), so pages and the toolbar keep calling them.
-- M.Format comes from MSUF_Menu2_Theme.lua, which the manifest loads first.
local FILE = "Shell/Menu2/MSUF_Menu2_Bindings_Reset.lua"
local Fmt = M.Format
local KS, KSW, WL = M.KeySet, M.KeySetFromWords, M.WordList
local ApplyService = M.ApplyService or MSUF.Require("MSUF_Menu2_ApplyService", FILE)
if type(ApplyService) ~= "table" then error("MSUF Menu2 ApplyService missing") end

local DeepCopy = M.DeepCopy
local QueueMenuRefresh = M.QueueMenuRefresh
local ApplyScopedFeatureRuntime, FlushApplyServiceNow = M.ApplyScopedFeatureRuntime, M.FlushApplyServiceNow
local CaptureSetterOnlySettings, ResyncSetterOnlySettings = M.CaptureSetterOnlySettings, M.ResyncSetterOnlySettings
local UNIT_PAGE_RESETS = { uf_player = { unit = "player", label = "Player" }, uf_target = { unit = "target", label = "Target" },
    uf_targettarget = { unit = "targettarget", label = "Target of Target" }, uf_focustarget = { unit = "focustarget", label = "Focus Target" },
    uf_focus = { unit = "focus", label = "Focus" }, uf_boss = { unit = "boss", label = "Boss Frames" }, uf_arena = { unit = "arena", label = "Arena Frames" },
    uf_pet = { unit = "pet", label = "Pet" }, uf_pettarget = { unit = "pettarget", label = "Pet Target" } }
-- summary: what the question names, a text or the titles of the page's sections with settings to reset.
local function ResetInfo(label, kind, summary)
    return { label = label, kind = kind, summary = summary }
end
local GROUP_RESET_INFO = ResetInfo("Group Frames", "group",
    "Party, Raid, Mythic Raid, and Priority Frame layout, bars, auras, indicators, scope overrides and positions; character-specific Priority pins are retained"
)
local PAGE_RESET_INFO = {
    gf_editor = GROUP_RESET_INFO,
    frame_defaults = ResetInfo("All frames", "frameDefaults",
        "the shared All frames settings (bar textures, gradients, outlines, fonts, castbar and aura appearance defaults) while keeping per-frame positions"),
    opt_bars = ResetInfo("Bars", "bars", "shared bar textures, gradients, rounded frame corners, absorb display, outlines, highlight borders, " ..
        "power smoothing and all per-unit/group bar overrides"),
    opt_fonts = ResetInfo("Fonts", "fonts", "shared font family, text style, name/power text coloring, name shortening and all per-unit/group font overrides"),
    auras3_buffs = { label = "Buff Appearance", kind = "auraAppearance", appearanceKind = "buff",
        summary = "global Buff icon shape, border and shadow appearance" },
    auras3_debuffs = { label = "Debuff Appearance", kind = "auraAppearance", appearanceKind = "debuff",
        summary = "global Debuff icon shape, border and shadow appearance" },
    auras3_styling = ResetInfo("Aura Appearance", "auraAppearance", "the currently selected global Aura product appearance only"),
    opt_castbar = ResetInfo("Castbar", "castbar", "global castbar behavior, textures, boss castbar and interrupt indicator settings"),
    opt_colors = ResetInfo("Colors", "colors",
        "frame colors, group-frame colors, class/NPC colors, power colors, castbar colors, aura colors and gameplay color settings"),
    opt_misc = ResetInfo("Miscellaneous", "misc", { "Language", "Menu behavior", "MapkoSkin", "Startup", "Nickname integration",
        "External Edit Mode", "Frame highlights", "Unit frame tooltips", "Blizzard frames" }),
    classpower = ResetInfo("Class resources", "classpower",
        "class-resource layout, behavior, style, auto-hide, detached power bar and alternative mana settings"),
    gameplay = ResetInfo("Gameplay", "gameplay", { "Combat Timer", "Combat Enter/Leave", "Class-specific toggles", "Combat Crosshair" }),
    modules = ResetInfo("Modules", "modules", "MSUF Style"),
    profiles = ResetInfo("Profiles", "profile", "the entire active profile"),
}
for pageKey, info in pairs(UNIT_PAGE_RESETS) do
    PAGE_RESET_INFO[pageKey] = {
        label = info.label,
        kind = "unit",
        unit = info.unit,
        summaryFormat = "%s unit-frame settings, including layout, text, portrait, power, status icons, transparency, load conditions and this " ..
            "unit's castbar, but not auras or class resources",
    }
end
local bossAuras = MSUF.Client.SupportsUnit("boss") and MSUF.MSUF_Auras3.LaneKeySchema.UNIT_FAMILIES.boss
if bossAuras then
    PAGE_RESET_INFO.uf_boss.summaryFormat = "%s settings for all five bosses, including castbars, auras, custom containers and their spell lists, " ..
        "while keeping shared settings and applying your All frames aura defaults"
end
local function StartsWith(value, prefix)
    return type(value) == "string" and type(prefix) == "string" and value:sub(1, #prefix) == prefix
end
-- What the Bars and Fonts pages reset, by the place it is stored in (State/MSUF_ProfileFields.lua).
local SettingKeys = MSUF.ProfileFields.SettingKeys
local BARS_GENERAL_KEYS, BARS_SCOPE_KEYS, BARS_TABLE_KEYS =
    SettingKeys("bars", "general"), SettingKeys("bars", "frames"), SettingKeys("bars", "bars")
-- Restore the legacy outline switch with its shared width, never as a per-frame override.
BARS_TABLE_KEYS.showBarBorder = true
local FONT_GENERAL_KEYS, FONT_SCOPE_KEYS, FONT_ROOT_KEYS =
    SettingKeys("fonts", "general"), SettingKeys("fonts", "frames"), SettingKeys("fonts", "root")
-- Copy To reads the scope sets, so the values a frame's own-settings switch (hlOverride, fontOverride) gates travel with it.
M.BarsScopeKeys, M.FontScopeKeys = BARS_SCOPE_KEYS, FONT_SCOPE_KEYS
local UNIT_AND_GROUP_RESET_KEYS = WL [[player target targettarget focustarget focus pet pettarget boss arena gf_party gf_raid gf_mythicraid]]
local MISC_GENERAL_KEYS = KSW [[
    menuLocale numberAbbrevStyle slashMenuSnapEnabled hideAdvancedMenu showGameMenuButton menuFontKey
    reduceMotion muteMenuSounds menuAccent menuAccentColor menuAccentTintSurfaces menuAppearancePreset menuBackgroundOpacity
    mapkoSkinMenus
    showWelcomeMessage versionCheckEnabled disableUnitInfoTooltips
    unitInfoTooltipStyle unitTooltipProvider unitTooltipAnchor unitTooltipMode unitTooltipModifier tooltipShowAuraSpellIDs
    tooltipShowAuraCasterNames
    showMinimapIcon showNavigationIcons previewDragHintAnimationEnabled playTargetSelectLostSounds playerResourcePingEnabled
    ellesmereEditModeIntegration grid2EditModeIntegration detailsEditModeIntegration dominosEditModeIntegration
    dandersEditModeIntegration blizzardEditModeIntegration
    nsrtNicknameIntegration
    highlightEnabled highlightStyle highlightThickness
]]
local MISC_UNIT_KEYS = {}
local MISC_UNIT_RESET_KEYS = WL [[target focus boss]]
local CASTBAR_GENERAL_KEYS = KSW [[
    empowerColorStages enableFocusKickIcon focusKickShowCastbar focusKickIconWidth focusKickIconHeight focusKickIconShape focusKickTextSize
    focusKickIconAnchor focusKickIconOffsetX focusKickIconOffsetY kickReadyShowTarget kickReadyShowFocus kickReadyShowBoss kickReadyShowArena
    kickReadyShowNameplates
    kickReadyStyle kickReadySize kickReadyAutoSize kickReadyAnchor kickReadyOffsetX kickReadyOffsetY kickReadyTimeMarker kickReadyTimeSegment
    showGCDBar showGCDBarTime showGCDBarSpell gcdBarDetached gcdBarIdle gcdBarCombatOnly gcdBarWidth gcdBarHeight gcdBarAnchor gcdBarX gcdBarY gcdBarOpacity
]]
-- The frame a castbar key of the general table belongs to is the selected-frame export's rule.
-- Edit Mode's own preview switches, not settings of the frame.
local CASTBAR_VIEW_KEYS = KSW "castbarPlayerPreviewEnabled bossCastbarTestMode arenaCastbarTestMode"
local function CastbarOwner(key)
    if CASTBAR_VIEW_KEYS[key] then return nil end
    return MSUF.ProfileFields.UnitOwner(key)
end
-- These controls also appear on shared pages. Keep them out of the castbar exclusions for All frames.
local UNIT_PAGE_OWNER = { petFrameUsePlayerClassColor = "pet" }
for unit, key in pairs(MSUF.Castbars.KickReadyUnits.ShowKey) do
    if MSUF.Client.SupportsUnit(unit) then UNIT_PAGE_OWNER[key] = unit end
end
if bossAuras then
    for _, key in ipairs(WL "bossTargetHighlightStyle bossTargetOutlineMode bossTargetHighlightEnabled bossTargetHighlightColor") do
        UNIT_PAGE_OWNER[key] = "boss"
    end
end
local function UnitPageOwnsGeneral(unit, key)
    return UNIT_PAGE_OWNER[key] == unit or CastbarOwner(key) == unit
end
local MODULES_GENERAL_KEYS = KS("styleEnabled")
local COLOR_GENERAL_KEYS = KSW [[gcdBarColorEnabled gcdBarColor focusCastbarOverrideEnabled playerCastbarOverrideEnabled playerCastbarOverrideMode
    npcClassColorBar npcTypeTarget npcTypeFocus npcTypeBoss npcTypeToT]]
local COLOR_GAMEPLAY_KEYS = KS("combatStateColorSync")
local COLOR_GAMEPLAY_EXCLUDED = KS("enableCombatCrosshairMeleeRangeColor", "shownGameplayColorsTip")
local COLOR_BARS_KEYS = KS("classPowerComboPointColorMode", "classPowerSlotColorModes", "classPowerFullColorEnabled")
local GROUP_COLOR_KEYS = KSW [[
    gfBarMode healthColorMode healthCustomR healthCustomG healthCustomB gfDarkR gfDarkG gfDarkB
    healthGradientLowR healthGradientLowG healthGradientLowB
    healthGradientMidR healthGradientMidG healthGradientMidB
    healthGradientHighR healthGradientHighG healthGradientHighB barBgFillMode barBgColorMode barBgColorOverride
    gfUnifiedR gfUnifiedG gfUnifiedB bgR bgG bgB
    tempMaxHealthColorR tempMaxHealthColorG tempMaxHealthColorB
    deadBgEnabled deadBgOffline deadBgR deadBgG deadBgB deadBgA
    debuffStripeAlpha debuffStripeColorR debuffStripeColorG debuffStripeColorB targetR targetG targetB
    hlFocusColorR hlFocusColorG hlFocusColorB groupBorderR groupBorderG groupBorderB groupBorderA
    ciAggroColorR ciAggroColorG ciAggroColorB healerManaTextR healerManaTextG healerManaTextB
]]
-- SetGeneralAndUnitRGB writes these colors to general and every unit table.
local UNIT_LAYER_COLOR_KEYS = KSW [[
    texLayerColorR texLayerColorG texLayerColorB texLayerGradient2R texLayerGradient2G texLayerGradient2B
    texLayer2ColorR texLayer2ColorG texLayer2ColorB texLayer2Gradient2R texLayer2Gradient2G texLayer2Gradient2B
    texLayer3ColorR texLayer3ColorG texLayer3ColorB texLayer3Gradient2R texLayer3Gradient2G texLayer3Gradient2B
]]
local function ResetTableToDefaults(dst, src)
    if type(dst) ~= "table" then return end
    for key in pairs(dst) do
        dst[key] = nil
    end
    if type(src) ~= "table" then return end
    for key, value in pairs(src) do
        dst[key] = DeepCopy(value)
    end
end
local function ReplaceRootTable(db, defaults, key)
    if type(db) ~= "table" then return end
    db[key] = db[key] or {}
    ResetTableToDefaults(db[key], type(defaults) == "table" and defaults[key] or nil)
end
local function ResetKeySet(dst, src, keys)
    if type(dst) ~= "table" or type(keys) ~= "table" then return end
    for key in pairs(keys) do
        if type(src) == "table" and src[key] ~= nil then
            dst[key] = DeepCopy(src[key])
        else
            dst[key] = nil
        end
    end
end
local function ResetFilteredKeys(dst, src, filter)
    if type(dst) ~= "table" or type(filter) ~= "function" then return end
    for key in pairs(dst) do
        if filter(key) then dst[key] = nil end
    end
    if type(src) ~= "table" then return end
    for key, value in pairs(src) do
        if filter(key) then dst[key] = DeepCopy(value) end
    end
end
local function ResetRootFiltered(db, defaults, rootKey, filter)
    if type(db) ~= "table" then return end
    db[rootKey] = db[rootKey] or {}
    ResetFilteredKeys(db[rootKey], type(defaults) == "table" and defaults[rootKey] or nil, filter)
end
local function ResetUnitFiltered(db, defaults, unit, filter)
    if type(db) ~= "table" or type(unit) ~= "string" then return end
    db[unit] = db[unit] or {}
    ResetFilteredKeys(db[unit], type(defaults) == "table" and defaults[unit] or nil, filter)
end
local function RetireLegacyUnitAliases(db)
    if type(db) ~= "table" then return end
    db.tot = nil
    db.targetoftarget = nil
    db.target_of_target = nil
    db.focus_target = nil
    db.focustargettarget = nil
end
-- Whether the lowercase key holds any of the plain substrings.
local function HasKeyPart(lower, parts)
    for i = 1, #parts do
        if lower:find(parts[i], 1, true) then return true end
    end
    return false
end
-- Lowercase names a colour setting carries without "color" in them.
local COLOR_KEY_NAMES = KSW [[
    barmode darkmode darkbartone darkbgbrightness useclasscolors enablehealthgradient gradientstrength
    fontcolor highlightcolor usecustomfontcolor nameclasscolor npcnamered
]]
-- Stems that make a capital R/G/B/A last letter a colour channel.
local COLOR_CHANNEL_STEMS = WL "font bg border outline gradient castbar"
local function IsColorKey(key)
    if type(key) ~= "string" then return false end
    if COLOR_GENERAL_KEYS[key] == true then return true end
    local lower = string.lower(key)
    if lower:find("color", 1, true) or COLOR_KEY_NAMES[lower] then return true end
    -- A channel is a capital R/G/B/A closing a colour stem (classBarBgR,
    -- castbarBorderA); a lowercase last letter ends a word (fontSlug, useBarBorder).
    local last = key:sub(-1)
    return (last == "R" or last == "G" or last == "B" or last == "A") and HasKeyPart(lower, COLOR_CHANNEL_STEMS)
end
local CASTBAR_KEY_PARTS = WL "castbar bosscast arenacast empower spellnamefontsize timefontsize"
local function IsCastbarKey(key)
    if type(key) ~= "string" then return false end
    if CASTBAR_GENERAL_KEYS[key] == true then return true end
    return HasKeyPart(string.lower(key), CASTBAR_KEY_PARTS)
end
-- Further bars settings the Class Resources page writes: the Ironfur hash lines,
-- the resource marks and the client-only Additional resources. Their colours
-- belong to the Colors page.
local CLASSPOWER_EXTRA_BARS_KEYS = KSW [[
    guardianIronfurShowHashLines resourceMarks showIgnorePain ignorePainTimeMarker showArcaneWindow
    arcaneWindowText arcaneWindowTextFrom arcaneWindowWarnSeconds arcaneWindowWarnLastGCD manaRegenPause manaGainPulse
    manaRegenStyle manaRegenSparkWidth manaRegenSparkAlpha
]]
local CLASSPOWER_BARS_PREFIXES = WL "classPower playerPower detachedPowerBar altMana playerHPBar resourceExtra"
local CLASSPOWER_BARS_NAMES = KSW [[
    showClassPower showChargedComboPoints runeShowTime showEleMaelstrom showEbonMight showShadowMana
    showGuardianIronfur showSweepingStrikes manaUpcomingCost showAltMana classPowerComboPointColorMode
]]
local function IsClassPowerBarsKey(key)
    if type(key) ~= "string" then return false end
    for i = 1, #CLASSPOWER_BARS_PREFIXES do
        if StartsWith(key, CLASSPOWER_BARS_PREFIXES[i]) then return true end
    end
    return CLASSPOWER_EXTRA_BARS_KEYS[key] == true or CLASSPOWER_BARS_NAMES[key] == true
end
-- The shipped factory string has no Pet Target: a new profile gets that frame from the defaults fill, so its reset does too.
local function FactoryDefaults(unit, preview)
    local create = MSUF.MSUF_CreateFactoryDefaultProfile
    local defaults = type(create) == "function" and create() or nil
    if type(defaults) ~= "table" then return nil end
    if unit and defaults[unit] == nil then defaults[unit] = MSUF.Defaults.Get(nil, unit) end
    if unit == "boss" and bossAuras then
        M.UnitEditorAuraRows.PaintPreviewAuras(defaults, M.FrameDefaults.BossAuras, M.EnsureDB(), preview)
    end
    return defaults
end
-- The saved-variable name of the active profile; the namespace has no mirror of it.
local function ActiveProfileName()
    return MSUF_ActiveProfile or "Default"
end
local function ResetUnitPage(db, defaults, unit)
    ReplaceRootTable(db, defaults, unit)
    if unit == "boss" and bossAuras then
        local current, target = db.auras3, defaults.auras3
        current.showBoss = target.showBoss
        for _, name in ipairs(bossAuras) do current.perUnit[name] = target.perUnit[name] end
        local write = MSUF.ProfileFields.Write
        write(db, { "auras3", "customContainers", "perUnit", "boss" }, target.customContainers.perUnit.boss)
        write(db, { "auras3", "customDisplays", "perUnit", "boss" }, target.customDisplays.perUnit.boss)
    end
    RetireLegacyUnitAliases(db)
    ResetRootFiltered(db, defaults, "general", function(key) return UnitPageOwnsGeneral(unit, key) end)
end
local function ResetGroupFrames(db, defaults)
    local gf = MSUF and MSUF.GF
    if gf and type(gf.ResetAllToDefaults) == "function" then
        local result = gf.ResetAllToDefaults(defaults, true)
        return result
    end
    MSUF.ProfileVariants.ClearModuleOverrides(db, "groupframes")
    ReplaceRootTable(db, defaults, "gf_party")
    ReplaceRootTable(db, defaults, "gf_raid")
    ReplaceRootTable(db, defaults, "gf_mythicraid")
    ReplaceRootTable(db, defaults, "gf_priority")
    return true
end
local function ResetBarsPage(db, defaults)
    ResetRootFiltered(db, defaults, "general", function(key) return BARS_GENERAL_KEYS[key] == true end)
    ResetRootFiltered(db, defaults, "bars", function(key) return BARS_TABLE_KEYS[key] == true end)
    for _, key in ipairs(UNIT_AND_GROUP_RESET_KEYS) do
        ResetUnitFiltered(db, defaults, key, function(scopeKey) return BARS_SCOPE_KEYS[scopeKey] == true end)
    end
    RetireLegacyUnitAliases(db)
end
local function ResetFontsPage(db, defaults)
    ResetUnitFiltered(db, defaults, "nameplates", function(key)
        return FONT_SCOPE_KEYS[key] == true or key == "fontColorR" or key == "fontColorG" or key == "fontColorB"
    end)
    ResetRootFiltered(db, defaults, "general", function(key) return FONT_GENERAL_KEYS[key] == true end)
    ResetKeySet(db, defaults, FONT_ROOT_KEYS)
    for _, key in ipairs(UNIT_AND_GROUP_RESET_KEYS) do
        ResetUnitFiltered(db, defaults, key, function(scopeKey) return FONT_SCOPE_KEYS[scopeKey] == true end)
    end
    RetireLegacyUnitAliases(db)
end
local AURA_APPEARANCE_KINDS = KS("buff", "debuff", "playerDefensives", "targetDots", "externals")
local function ActiveAuraAppearanceKind(info)
    local kind = info and info.appearanceKind or M.auraAppearanceContainer
    kind = tostring(kind or "buff")
    return AURA_APPEARANCE_KINDS[kind] and kind or "buff"
end
local AURA_APPEARANCE_LABELS = {
    buff = "Buff Appearance",
    debuff = "Debuff Appearance",
    playerDefensives = "Player Defensives Appearance",
    targetDots = "Dots on Target Appearance",
    externals = "External Defensives",
}
local function ResolvePageResetInfo(pageKey)
    local base = PAGE_RESET_INFO[pageKey or ""]
    if not base or base.kind ~= "auraAppearance" then return base end
    local info = {}
    for key, value in pairs(base) do info[key] = value end
    info.appearanceKind = ActiveAuraAppearanceKind(info)
    info.label = AURA_APPEARANCE_LABELS[info.appearanceKind] or info.label
    local blizzardAuraScope = info.appearanceKind == "buff" or info.appearanceKind == "debuff"
    local summary = blizzardAuraScope
        and "only the global %s icon shape, border and shadow settings, plus the shared Blizzard Buff/Debuff visibility settings; other Aura " ..
            "types and all Unit/Group lane settings stay unchanged"
        or "only the global %s icon shape, border and shadow settings; other Aura types and all Unit/Group lane settings stay unchanged"
    info.summary = M.Format(summary, M.Tr(info.label))
    return info
end
local function ResetAuraAppearancePage(db, defaults, info)
    db.auras3 = type(db.auras3) == "table" and db.auras3 or {}
    db.auras3.shared = type(db.auras3.shared) == "table" and db.auras3.shared or {}
    local dst = db.auras3.shared
    local src = type(defaults) == "table" and type(defaults.auras3) == "table"
        and type(defaults.auras3.shared) == "table" and defaults.auras3.shared or {}
    local kind = ActiveAuraAppearanceKind(info)
    dst.appearanceIconShapes = type(dst.appearanceIconShapes) == "table" and dst.appearanceIconShapes or {}
    dst.appearanceIconStyles = type(dst.appearanceIconStyles) == "table" and dst.appearanceIconStyles or {}
    local srcShapes = type(src.appearanceIconShapes) == "table" and src.appearanceIconShapes or {}
    local srcStyles = type(src.appearanceIconStyles) == "table" and src.appearanceIconStyles or {}
    if kind == "externals" then
        -- Unset Externals follow the Buff Appearance again (Menu_Appearance).
        dst.appearanceIconShapes.externals, dst.appearanceIconStyles.externals = nil, nil
        return
    end
    dst.appearanceIconShapes[kind] = DeepCopy(srcShapes[kind])
        or (kind == "playerDefensives" and "FOLLOW_PORTRAIT" or "RECTANGLE")
    dst.appearanceIconStyles[kind] = DeepCopy(srcStyles[kind]) or {}
    if kind == "buff" then dst.showWeaponEnchants = src.showWeaponEnchants == true end
    if kind == "buff" or kind == "debuff" then
        dst.hideBlizzardAuraFrames = nil
        dst.hideBlizzardBuffFrame = src.hideBlizzardBuffFrame == true
        dst.hideBlizzardDebuffFrame = src.hideBlizzardDebuffFrame == true
        local UF = MSUF and MSUF.UF
        if UF and type(UF.ApplyBlizzardAuraVisibility) == "function" then
            UF.ApplyBlizzardAuraVisibility()
        end
    end
end
local function ResetCastbarPage(db, defaults)
    ResetRootFiltered(db, defaults, "general", function(key)
        return CASTBAR_GENERAL_KEYS[key] == true or (IsCastbarKey(key) and not IsColorKey(key))
    end)
end
local function ResetColorsPage(db, defaults)
    ResetRootFiltered(db, defaults, "general", function(key)
        return not MISC_GENERAL_KEYS[key] and (MSUF.ProfileFields.GeneralSyncOwner(key) == "colors" or IsColorKey(key))
    end)
    ReplaceRootTable(db, defaults, "classColors")
    ReplaceRootTable(db, defaults, "npcColors")
    ResetRootFiltered(db, defaults, "gameplay", function(key)
        return COLOR_GAMEPLAY_KEYS[key] == true or (not COLOR_GAMEPLAY_EXCLUDED[key] and IsColorKey(key))
    end)
    local extraColors = M.ResourceExtrasPage.ColorKeys()
    ResetRootFiltered(db, defaults, "bars", function(key)
        return COLOR_BARS_KEYS[key] == true or extraColors[key] == true
    end)
    local marks = db.bars and db.bars.resourceMarks
    if type(marks) == "table" then
        local markColor = M.ControlSchema.MarkDefaults.color
        for i = 1, #marks do
            if type(marks[i]) == "table" then marks[i].color = DeepCopy(markColor) end
        end
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        ResetUnitFiltered(db, defaults, key, function(scopeKey) return GROUP_COLOR_KEYS[scopeKey] == true end)
    end
    for _, key in ipairs(UNIT_AND_GROUP_RESET_KEYS) do
        M.AdvancedColorsParts.ClearGradientRGB(db[key], "healthBarGradientColor")
        M.AdvancedColorsParts.ClearGradientRGB(db[key], "powerBarGradientColor")
    end
    -- Each unit frame also stores its Status Text Colors, one RGB triple per indicator the page offers.
    local unitColors = DeepCopy(UNIT_LAYER_COLOR_KEYS)
    for prefix in pairs(M._statusTextColor.prefixKeys) do
        for channel in ("RGB"):gmatch(".") do unitColors[prefix .. "Color" .. channel] = true end
    end
    for _, key in ipairs(M.ControlSchema.ALL_UNIT_COLOR_ROWS) do
        if key ~= "general" then ResetKeySet(db[key], defaults[key], unitColors) end
    end
end
local function ResetMiscPage(db, defaults)
    ResetRootFiltered(db, defaults, "general", function(key) return MISC_GENERAL_KEYS[key] == true end)
    for _, key in ipairs(MISC_UNIT_RESET_KEYS) do
        ResetUnitFiltered(db, defaults, key, function(unitKey) return MISC_UNIT_KEYS[unitKey] == true end)
    end
end
local function ResetClassPowerPage(db, defaults)
    ResetRootFiltered(db, defaults, "bars", IsClassPowerBarsKey)
    -- Player Power is exposed on both the Player Unit Frame and Class Resources
    -- pages, but it remains a Player setting. Reset only this shared key here so
    -- a Class Resources reset neither misses its visible control nor replaces
    -- unrelated Player-frame configuration.
    db.player = type(db.player) == "table" and db.player or {}
    local defaultPlayer = type(defaults) == "table" and type(defaults.player) == "table"
        and defaults.player or {}
    db.player.playerPowerSource = defaultPlayer.playerPowerSource
end
local function ResetGameplayPage(db, defaults)
    MSUF.MSUF_EnsureGameplayDefaults(defaults)
    ReplaceRootTable(db, defaults, "gameplay")
end
local function ResetModulesPage(db, defaults)
    ResetRootFiltered(db, defaults, "general", function(key) return MODULES_GENERAL_KEYS[key] == true end)
end
local function ResetFrameDefaultsPage(db, defaults)
    local owned = M.FrameDefaults.Reset(db)
    ResetRootFiltered(db, defaults, "general", function(key)
        -- A frame's own castbar stays with the frame: its reset takes it. All frames shows only Target's fill direction.
        if owned and owned(key) or key ~= "castbarOpositeDirectionTarget" and CastbarOwner(key) then return false end
        return BARS_GENERAL_KEYS[key] == true or FONT_GENERAL_KEYS[key] == true or key == "statusIconsUseMidnightStyle"
            or CASTBAR_GENERAL_KEYS[key] == true or (IsCastbarKey(key) and not IsColorKey(key))
    end)
    ResetRootFiltered(db, defaults, "bars", function(key) return BARS_TABLE_KEYS[key] == true end)
    for _, scope in ipairs(UNIT_AND_GROUP_RESET_KEYS) do
        ResetUnitFiltered(db, defaults, scope, function(key) return key == "frameBarShape" end)
    end
    ResetKeySet(db, defaults, FONT_ROOT_KEYS)
    for _, kind in ipairs({ "buff", "debuff", "playerDefensives", "targetDots", "externals" }) do
        ResetAuraAppearancePage(db, defaults, { appearanceKind = kind })
    end
    db.auras3.shared.animateNewIcons = MSUF.Defaults.Get("auras3", "shared").animateNewIcons == true
    if MSUF.Client.IsRetail then db.auras3.shared.roundUpDurationText = nil end
    RetireLegacyUnitAliases(db)
end
local PAGE_RESET_HANDLERS = {
    unit = function(db, defaults, info) ResetUnitPage(db, defaults, info.unit) end,
    group = ResetGroupFrames,
    frameDefaults = ResetFrameDefaultsPage,
    bars = ResetBarsPage,
    fonts = ResetFontsPage,
    auraAppearance = ResetAuraAppearancePage,
    castbar = ResetCastbarPage,
    colors = ResetColorsPage,
    misc = ResetMiscPage,
    classpower = ResetClassPowerPage,
    gameplay = ResetGameplayPage,
    modules = ResetModulesPage,
}
-- The reset page on screen repaints in place from the restored defaults. A
-- whole-profile reset replaces lists the Profiles page builds rows for, so it
-- rebuilds; so does a page that rebuilds itself (M.RepaintPageAfterDataChange).
-- A reset of a page that is not on screen opens it freshly built.
local PROFILE_RESET_REPAINT = { rebuild = true }
local function FinishPageResetApply(pageKey, info)
    M.ApplyLocaleSelection(M.GetLocaleSelection and M.GetLocaleSelection() or "auto")
    if M.ApplyMenuFrameScale and M.frame then M.ApplyMenuFrameScale(M.frame) end
    local repaint = info and info.kind == "profile" and PROFILE_RESET_REPAINT or nil
    if pageKey and M.RepaintPageAfterDataChange(pageKey, "page-reset", repaint) then return end
    if pageKey and M.frame and M.frame.IsShown and M.frame:IsShown() then
        M.InvalidatePage(pageKey)
        M.activeKey = nil
        M.SelectPage(pageKey)
    else
        QueueMenuRefresh()
    end
end

local function ApplyAfterPageReset(pageKey, info)
    local reason = "MSUF2_RESET_" .. tostring(pageKey or "PAGE")
    local kind = info and info.kind
    if kind == "unit" and info.unit then
        if info.unit == "player" then
            ApplyScopedFeatureRuntime("classpower", reason)
            -- The timer bars only listen for config changes while one is on.
            MSUF.TimerBars.Apply()
            MSUF.Require("MSUF_GCDBar_RefreshLayout", FILE)()
        end
        if M.RequestUnitDomains then
            M.RequestUnitDomains(info.unit, reason, {
                history = false, preview = true, text = true, power = true, castbar = true, auras = true,
                classpowerApplied = info.unit == "player",
            })
        end
        FinishPageResetApply(pageKey, info)
        return
    end
    if info and ApplyScopedFeatureRuntime(kind, reason) then
        -- The castbar bridge owns the reset's listener changes. Finish them before combat can suspend the menu.
        if kind == "castbar" then FlushApplyServiceNow() end
        FinishPageResetApply(pageKey, info)
        return
    end
    if kind == "auraAppearance" then
        ApplyService.RequestAuras("shared", reason)
        FinishPageResetApply(pageKey, info)
        return
    end
    if M.RequestGeneralDomains then M.RequestGeneralDomains(reason, { preview = true, alpha = true, castbar = true, frames = true,
        fonts = kind == "frameDefaults" }) end
    if kind == "gameplay" then M.ApplyGameplay() end
    -- Page reset fanout is intentionally keyed by page kind so a unit reset does not rebuild
    -- secure group headers or Auras3 lanes unnecessarily.
    if kind == "frameDefaults" then ApplyService.RequestAuras("shared", reason) end
    if kind == "frameDefaults" or kind == "misc" then
        ApplyService.RequestGroupDirtyMask("group", MSUF.GF.DIRTY_VISUAL, reason)
    end
    FlushApplyServiceNow()
    FinishPageResetApply(pageKey, info)
end
local function ResetProfilePage()
    -- A refused reset (variant recording, failed checkpoint) changed nothing. Keep
    -- the history and tell the user why the confirmation did not take effect.
    local reset, why = MSUF.Require("MSUF_ResetProfile", FILE)(ActiveProfileName())
    if reset == false then
        local message = why or "Reset unavailable"
        if M.ShowStatusFeedback then M.ShowStatusFeedback(message, "danger", 1.8)
        else MSUF.Chat("error", message) end
        return false
    end
    M.ClearHistory()
    ApplyAfterPageReset("profiles", PAGE_RESET_INFO.profiles)
    MSUF.Require("MSUF_ShowReloadRecommendedPopup", FILE)("The profile reset")
    return true
end
-- A deliberate "Reset to defaults" must leave no stale runtime cache behind, or
-- the user keeps seeing pre-reset geometry (aura lane offsets, spell-indicator
-- anchors, unit-frame positions) even though the saved values are already back
-- to factory. The normal apply path trusts these caches for speed, so the reset
-- drops them here before ApplyAfterPageReset re-reads the fresh defaults. Every
-- call below is cold-path only: generation bumps and flag sets, no layout pass.
local function PurgeRuntimeCachesForReset(info)
    -- The aura/SI/GF/castbar invalidations run for EVERY page kind, not just the
    -- page that was reset: bump the revision counters, flag geometry and wipe the
    -- small resolver tables so ApplyAfterPageReset below repopulates each cache
    -- from the fresh defaults. A reset is deliberate and rare, so invalidating a
    -- cache the page did not touch only costs one recompute and guarantees no
    -- scope keeps pre-reset values. Everything here is cold-path only.
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 then
        -- A global bump is intended here (unlike a single-control edit): a page
        -- reset means every scope's cached aura lane layout should recompute.
        a3.BumpRuntimeConfig()
        -- The spell-indicator renderer is a Midnight/Forever module; Classic
        -- flavors never load Auras3/MSUF_Auras3_SpellIndicators.lua.
        local siRuntime = a3.SpellIndicators
        if siRuntime and siRuntime.RequestGeometryRepair then siRuntime.RequestGeometryRepair() end
    end
    local gf = MSUF and MSUF.GF
    if gf then
        gf.InvalidateConfCache()
        local si = gf.SpellIndicators
        si.InvalidateRuntimeCaches()
    end
    -- Castbars and bars keep their own resolver caches: the resolved statusbar
    -- texture table (shared by every bar and castbar) and the revision-keyed
    -- castbar style cache (texture, fill direction, reverse fill). Without
    -- dropping both, a reset frame keeps its old texture/style even though the
    -- saved values are already back to factory.
    MSUF.Require("MSUF_ClearResolvedStatusbarTextureCache", FILE)()
    MSUF.Require("MSUF_BumpCastbarStyleRevision", FILE)()
    -- Unit-frame screen positions sit in a per-frame anchor cache the hot apply
    -- path short-circuits against, so a reset frame would otherwise stay put.
    -- Only unit resets move a unit frame; drop the cache and force a re-anchor
    -- from the fresh defaults. (Group headers reposition through the GF reset.)
    if info and info.kind == "unit" then
        MSUF.Require("MSUF_ForceReanchorAllUnitFrames_Once", FILE)()
    end
end
local function ResetPageImpl(pageKey)
    local info = ResolvePageResetInfo(pageKey)
    if not info then return false end
    if info.kind == "profile" then return ResetProfilePage() end
    local defaults = FactoryDefaults(info.unit)
    if type(defaults) ~= "table" then
        if M.ShowStatusFeedback then
            M.ShowStatusFeedback("Reset failed: defaults unavailable", "danger", 1.8)
        else
            MSUF.Chat("error", "Reset failed: defaults unavailable")
        end
        return false
    end
    local db = M.EnsureDB()
    local handler = PAGE_RESET_HANDLERS[info.kind]
    if not handler then return false end
    -- Setter-only settings (minimap icon, Edit Mode integrations, ...) follow
    -- through their setters, ahead of the apply fanout that reads the rest.
    local setterOnly = CaptureSetterOnlySettings()
    if handler(db, defaults, info) == false then return false end
    MSUF.Castbars.Config.Invalidate()
    RetireLegacyUnitAliases(db)
    PurgeRuntimeCachesForReset(info)
    ResyncSetterOnlySettings(setterOnly, nil, info.kind)
    ApplyAfterPageReset(pageKey, info)
    if M.ShowStatusFeedback then
        M.ShowStatusFeedback(Fmt("%s reset", M.Tr(tostring(info.label or pageKey))), "ok", 1.4, true)
    else
        MSUF.Chat("info", "%s reset", M.Tr(tostring(info.label or pageKey)))
    end
    return true
end
-- Host API v1: the provider that owns a page key, registered through
-- MSUF_Menu2_PageResetProviders.lua. A key without one keeps the code below.
local PageResetProviders = {}
M.PageResetProviders = PageResetProviders
-- Called by an optional Aura menu provider inside the host's reset/history boundary.
function M.ResetBlizzardAuraVisibility()
    local shared = MSUF.Defaults.Get("auras3", "shared")
    local model = MSUF.MSUF_Auras3.MenuModel
    model.WriteHideBlizzardBuffFrame(shared.hideBlizzardBuffFrame == true)
    model.WriteHideBlizzardDebuffFrame(shared.hideBlizzardDebuffFrame == true)
    return true
end
function M.PageHasReset(pageKey)
    local provider = PageResetProviders[pageKey]
    if provider then return provider.canReset(pageKey) == true end
    return PAGE_RESET_INFO[pageKey or ""] ~= nil
end
local function ResetSummary(info, title)
    if info.summaryFormat then return Fmt(info.summaryFormat, M.Tr(info.label or title)) end
    if type(info.summary) ~= "table" then return M.Tr(info.summary or title) end
    local names = {}
    for i, section in ipairs(info.summary) do names[i] = M.Tr(section) end
    return table.concat(names, ", ")
end
function M.BuildPageResetWarning(pageKey)
    local provider = PageResetProviders[pageKey]
    local providerWarning = provider and M.ProviderPageResetWarning(pageKey, provider, PAGE_RESET_INFO[pageKey] ~= nil)
    if providerWarning ~= nil then return providerWarning end
    local info = ResolvePageResetInfo(pageKey)
    if not info then return nil end
    local title = info.label or ((M.pages and M.pages[pageKey] and M.pages[pageKey].title) or pageKey or "this menu")
    title = M.Tr and M.Tr(title) or title
    if info.kind == "profile" then
        return string.format(
            M.Tr("Reset %s to defaults?\n\nThis resets the entire active profile '%s' to the current MSUF factory defaults. Every menu in that " ..
                "profile will be affected. This cannot be undone."),
            tostring(title),
            tostring(ActiveProfileName())
        )
    end
    return string.format(
        M.Tr("Reset %s to defaults?\n\nThis resets %s for the active profile. Defaults are read from the current MSUF factory profile, so future " ..
            "default changes are used automatically."),
        tostring(title),
        ResetSummary(info, title)
    )
end
function M.ResetPageToDefaults(pageKey)
    local provider = PageResetProviders[pageKey]
    if provider then return M.ResetProviderPage(pageKey, provider) end
    if M.BlockCombatAction() then return false end
    local info = ResolvePageResetInfo(pageKey)
    if not info then return false end
    if info.kind == "profile" then return ResetPageImpl(pageKey) end
    -- The undo entry's name, like the provider path: "Reset %s" over the
    -- translated page title.
    local label = M.TranslatedHistoryLabel(string.format(M.Tr("Reset %s"), M.Tr(tostring(info.label or pageKey))))
    return M.RunWithHistory(label, "page:reset:" .. tostring(pageKey), function()
        return ResetPageImpl(pageKey)
    end)
end
-- An editor confirmation belongs to the page, frame and profile that opened it.
-- Even a delayed accept from a dismissed dialog cannot act on a later visit.
local pendingReset
function M.CancelEditorReset()
    local pending = pendingReset
    if not pending then return end
    pendingReset = nil
    if pending.generic then StaticPopup_Hide("GENERIC_CONFIRMATION", pending.generic)
    else M.HidePrompt(pending.key) end
end
function M.ConfirmEditorReset(key, spec)
    M.CancelEditorReset()
    local page, profile, name = M.activeKey, M.EnsureDB(), ActiveProfileName()
    local accept, request = spec.onAccept, { key = key }
    pendingReset = request
    spec.onCancel = function() if pendingReset == request then pendingReset = nil end end
    spec.onAccept = function()
        if pendingReset ~= request then return false end
        pendingReset = nil
        if M.activeKey ~= page or ActiveProfileName() ~= name or M.EnsureDB() ~= profile or M.BlockCombatAction() then return false end
        return accept()
    end
    local pad = MSUF.PadNavigation
    if spec.generic and not (pad and pad.IsGamepadUI()) then
        request.generic = { text = "%s", text_arg1 = spec.text, callback = spec.onAccept }
        return StaticPopup_ShowCustomGenericConfirmation(request.generic)
    end
    return M.ShowPrompt(key, spec)
end

-- List recognizable changed fields only, the first three by name. Keep the scope warning for uncatalogued
-- settings, composite values and defaults that are resolved by the renderer.
local function FrameChanges(info)
    local entry = M.cache and M.cache[M.activeKey]
    local ui = entry and entry.editorUI
    if not (info and ui and ui.scope == info.unit and ui.parts) then return end
    local factory, profile = FactoryDefaults(info.unit, true), M.EnsureDB()
    if not factory then return end
    local target, own = factory[info.unit], profile[info.unit]
    if type(target) == "table" and target.screenPositionMode == "relativeHeight" and type(own) == "table" then
        -- Resolve each place as on the next compile. A screen change may still be pending for the saved frame.
        local config, current = MSUF.UF.Config, setmetatable({}, { __index = own })
        local scale = tonumber(profile.general and profile.general.msufUiScale) or 1
        local anchor, unit = config.ResolveAnchorSettings(target, profile.general)
        config.AdaptScreenPosition(target, anchor, unit, scale)
        anchor, unit = config.ResolveAnchorSettings(own, profile.general)
        config.AdaptScreenPosition(current, anchor, unit, scale)
        for key in pairs(MSUF.ProfileFields.ScreenPlace) do
            local value, now = target[key], current[key]
            if type(value) == "number" and type(now) == "number" and math.abs(value - now) < 1e-6 then target[key] = own[key] end
        end
    end
    local reset, changes, seen = M.UnitEditorReset, {}, {}
    local prefix = info.unit .. "."
    local lanes = info.unit == "boss" and bossAuras
    local function Owned(path)
        if lanes and (StartsWith(path, "auras3.perUnit.boss1.") or StartsWith(path, "auras3.customContainers.perUnit.boss.")) then return true end
        return path:sub(1, #prefix) == prefix or path:sub(1, 8) == "general." and UnitPageOwnsGeneral(info.unit, path:sub(9))
    end
    local function Add(part, row, value, default, sibling)
        local path = row.savedKey
        if not (row.label and path and Owned(path)) or seen[path] then return end
        if value == nil or default == nil or type(value) ~= type(default) or type(value) == "table" or value == default then return end
        seen[path] = true
        local label = row.localizedLabel and row.label or M.Tr(row.label)
        if sibling then label = label .. " (" .. M.Tr("Boss") .. " " .. sibling .. ")" end
        if row.textSlot then
            local slot = M.Tr((row.textSlot:gsub("^%l", string.upper)))
            if not label:find(slot, 1, true) then label = label .. " (" .. slot .. ")" end
        end
        changes[#changes + 1] = M.Tr(part.label or part.key) .. " · " .. label .. reset.ValueChange(value, default)
    end
    -- The open part knows the actual inherited value even for a missing factory key.
    local current = ui.partByKey[ui.inspectedKey]
    if current and not current.utility then
        local fields = {}
        reset.Count(ui, current, fields, factory)
        for _, change in ipairs(fields) do
            local target = change.default
            if target == nil then target = change.effective end
            Add(current, change.setting, change.value, target)
        end
    end
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.pending or part.settings or {}) do
            local path = row.savedKey
            if path and Owned(path) and not seen[path] then
                local value, default = reset.Read(profile, path), reset.Read(factory, path)
                if part == current and default == nil then default = reset.InheritedTextSize(profile, row, info.unit, value) end
                Add(part, row, value, default)
                if lanes and not seen[path] and StartsWith(path, "auras3.perUnit.boss1.") then
                    local field = path:sub(#"auras3.perUnit.boss1." + 1)
                    for i = 2, #lanes do
                        local saved, fresh = profile.auras3.perUnit[lanes[i]], factory.auras3.perUnit[lanes[i]]
                        if saved and fresh then Add(part, row, reset.Read(saved, field), reset.Read(fresh, field), i) end
                        if seen[path] then break end
                    end
                end
            end
        end
    end
    if #changes > 3 then changes[4] = M.Format("and %d more", #changes - 3) end
    if #changes > 0 then return table.concat(changes, "\n", 1, math.min(#changes, 4)) end
end
function M.ShowPageResetConfirm(pageKey)
    local provider = PageResetProviders[pageKey]
    if provider then return M.ShowProviderPageResetConfirm(pageKey, provider) end
    if M.BlockCombatAction() then return false end
    if not M.PageHasReset(pageKey) then return false end
    local message = M.BuildPageResetWarning(pageKey)
    if not message then return false end
    local unit = UNIT_PAGE_RESETS[pageKey]
    local changes = FrameChanges(unit)
    M.ConfirmEditorReset("MSUF2_PAGE_RESET_CONFIRM", {
        text = changes and changes .. "\n\n" .. message or message,
        accept = unit and M.Tr("Reset") .. " · " .. M.Tr(unit.label) or M.Tr("Reset"),
        cancel = CANCEL or M.Tr("Cancel"),
        onAccept = function() M.ResetPageToDefaults(pageKey) end,
    })
    return true
end
