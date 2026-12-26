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
local COLOR_CLASSPOWER_RUNTIME, ApplyScopedFeatureRuntime, FlushApplyServiceNow =
    M.COLOR_CLASSPOWER_RUNTIME, M.ApplyScopedFeatureRuntime, M.FlushApplyServiceNow
local CaptureSetterOnlySettings, ResyncSetterOnlySettings = M.CaptureSetterOnlySettings, M.ResyncSetterOnlySettings
local UNIT_PAGE_RESETS = { uf_player = { unit = "player", label = "Player" }, uf_target = { unit = "target", label = "Target" },
    uf_targettarget = { unit = "targettarget", label = "Target of Target" }, uf_focustarget = { unit = "focustarget", label = "Focus Target" },
    uf_focus = { unit = "focus", label = "Focus" }, uf_boss = { unit = "boss", label = "Boss Frames" }, uf_arena = { unit = "arena", label = "Arena Frames" },
    uf_pet = { unit = "pet", label = "Pet" }, uf_pettarget = { unit = "pettarget", label = "Pet Target" } }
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
    opt_misc = ResetInfo("Miscellaneous", "misc",
        "language/menu behavior, update pacing, tooltips, Blizzard-frame handling, minimap icon, sounds and range-fade settings"),
    classpower = ResetInfo("Class resources", "classpower",
        "class-resource layout, behavior, style, auto-hide, detached power bar and alternative mana settings"),
    gameplay = ResetInfo("Gameplay", "gameplay", "gameplay enhancement settings such as combat text, crosshair and click-cast behavior"),
    modules = ResetInfo("Modules", "modules", "optional style/module settings such as MSUF Style and dropdown style"),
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
local function StartsWith(value, prefix)
    return type(value) == "string" and type(prefix) == "string" and value:sub(1, #prefix) == prefix
end
-- General-root bars keys beyond BARS_SCOPE_KEYS: the Bars page resets the general
-- root through the union of both sets.
local BARS_GENERAL_KEYS = KSW [[
    showSelfHealPrediction bossTargetOutlineMode bossTargetHighlightEnabled bossTargetHighlightStyle
    roundedFramesEnabled roundedUnitFrames roundedGroupFrames
    roundedPowerBars roundedCastbars roundedClassResources roundedMouseover
    healthLossColorR healthLossColorG healthLossColorB powerLossColorR powerLossColorG powerLossColorB
    healthFxEmberColorR healthFxEmberColorG healthFxEmberColorB healthFxSparkColorR healthFxSparkColorG
    healthFxSparkColorB healthFxFlareColorR healthFxFlareColorG healthFxFlareColorB healthFxSplashColorR
    healthFxSplashColorG healthFxSplashColorB healthFxGlowColorR healthFxGlowColorG healthFxGlowColorB
    healthFxFlashColorR healthFxFlashColorG healthFxFlashColorB healthFxSweepColorR healthFxSweepColorG
    healthFxSweepColorB healthFxGhostColorR healthFxGhostColorG healthFxGhostColorB
]]
local BARS_SCOPE_KEYS = KSW [[
    healthGlossEnabled healthGlossStrength powerGlossEnabled powerGlossStrength
    healthBarColorR healthBarColorG healthBarColorB
    healthBarBackgroundTexture powerBarTexture powerBarBgTexture powerFillDirection verticalFillBars reverseFillBars reverseFill healthTenths powerTenths
    powerGradientDirection powerGradientDirRight powerGradientDirLeft powerGradientDirUp powerGradientDirDown
    hlOverride barStyle healthBarTexture hpPowerTextOverride barTextureOverride barTexture barBackgroundTexture barBgTexture
    enableAbsorbBar absorbTextMode absorbAnchorMode absorbBarTexture healAbsorbBarTexture
    absorbBarHeight absorbBarOffsetY healAbsorbEnabled healAbsorbAnchorMode healAbsorbBarHeight healAbsorbBarOffsetY
    healPredEnabled healPredAllHealers healPredAnchorMode healPredictionBarHeight healPredictionBarOffsetY healPredictionBarOpacity healPredictionBarTexture
    overAbsorbOverlay fullHealthAbsorbStripe absorbBarOpacity healAbsorbBarOpacity barOutlineThickness barOutlineLayer barOutlineStrata
    barOutlineTexture barOutlineInside highlightBorderThickness hlAggroSize
    aggroOutlineMode dispelOutlineMode dispelBorderTrigger dispelBorderShowOn
    purgeOutlineMode hlPrioEnabled hlPrioOrder highlightPrioEnabled highlightPrioOrder enableGradient enablePowerGradient gradientStrength powerGradientStrength
    gradientDirection gradientDirRight gradientDirLeft gradientDirUp gradientDirDown powerSmoothFill powerChunkedFill
    barOutlineClassColor barOutlineColorR barOutlineColorG barOutlineColorB barOutlineColorA
    frameBarShape slantedBarDirection aggroMode tempMaxHealthEnabled tempMaxHealthTexture tempMaxHealthOpacity tempMaxHealthBackgroundOpacity
    tempMaxHealthColorR tempMaxHealthColorG tempMaxHealthColorB
]]
-- The scope-table keys a Bars scope owns. Copy To reads this set so the values the
-- Custom settings flag (hlOverride) gates travel with the flag.
M.BarsScopeKeys = BARS_SCOPE_KEYS
local BARS_TABLE_KEYS = KSW [[
    barOutlineThickness barOutlineLayer barOutlineStrata barOutlineTexture barOutlineClassColor barOutlineInside
    smoothPowerBar chunkedPowerBar realtimePowerText roundedFramesEnabled
    roundedUnitFrames
    roundedGroupFrames roundedPowerBars roundedCastbars roundedClassResources roundedMouseover roundedCornerStrength slantedBarStrength powerBarTexture
    powerBarBgTexture slantedBarsEnabled slantedBarDirection slantedUnitFrames slantedGroupFrames slantedPowerBars slantedMouseover
    slantedCastbars slantedClassResources
]]
local FONT_GENERAL_KEYS = KSW [[
    fontKey boldText noOutline textBackdrop fontMonochrome fontSlug fontShadowStrength fontShadowOpacity fontShadowDistance fontTextAlpha
    fontBaselineOffset nameClassColor npcNameRed nameNpcClassColor colorPowerTextByType colorHealthTextByHealth shortenNameClipSide
    shortenNameMaxChars shortenNameShowDots nameFormat nameColorMode nameColorR nameColorG nameColorB characterNameParts
]]
local FONT_SCOPE_KEYS = KSW [[
    fontOverride fontStyle fontKey boldText noOutline textBackdrop fontMonochrome fontSlug fontShadowStrength fontShadowOpacity fontShadowDistance fontTextAlpha
    fontBaselineOffset nameClassColor npcNameRed nameNpcClassColor colorPowerTextByType powerTextColorByType colorHealthTextByHealth
    fontOutline useGlobalFontColor fontR fontG fontB nameColorMode nameColorR nameColorG nameColorB nameShortenEnabled nameClipSide
    nameMaxChars nameNoEllipsis nameFormat shortenNames shortenNameClipSide shortenNameMaxChars shortenNameShowDots
]]
-- The scope-table keys the Fonts Custom settings flag (fontOverride) gates; the Copy plan reads it like BarsScopeKeys.
M.FontScopeKeys = FONT_SCOPE_KEYS
local FONT_ROOT_KEYS = KS("shortenNames", "shortenNameClipSide", "shortenNameMaxChars", "shortenNameShowDots")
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
    focusKickIconOffsetX focusKickIconOffsetY kickReadyShowTarget kickReadyShowFocus kickReadyShowBoss kickReadyShowArena
    kickReadyShowNameplates
    kickReadyStyle kickReadySize kickReadyAutoSize kickReadyAnchor kickReadyOffsetX kickReadyOffsetY kickReadyTimeMarker kickReadyTimeSegment
    showGCDBar showGCDBarTime showGCDBarSpell gcdBarDetached gcdBarIdle gcdBarCombatOnly gcdBarWidth gcdBarHeight gcdBarX gcdBarY gcdBarOpacity
]]
-- The frame a castbar key of the general table belongs to: the selected-frame export's rule, plus the timer bars and the
-- GCD bar (both on Player > Castbar) and the focus interrupt icon (Focus > Castbar).
local UNIT_CASTBAR_OWNER = { castbarTimers = "player" }
for key in pairs(CASTBAR_GENERAL_KEYS) do
    if key:find("GCDBar", 1, true) or StartsWith(key, "gcdBar") then UNIT_CASTBAR_OWNER[key] = "player"
    elseif key:find("ocusKick", 1, true) then UNIT_CASTBAR_OWNER[key] = "focus" end
end
UNIT_CASTBAR_OWNER.gcdBarColorEnabled, UNIT_CASTBAR_OWNER.gcdBarColor = "player", "player"
-- Edit Mode's own preview switches, not settings of the frame.
local CASTBAR_VIEW_KEYS = KSW "castbarPlayerPreviewEnabled bossCastbarTestMode arenaCastbarTestMode"
local function CastbarOwner(key)
    if CASTBAR_VIEW_KEYS[key] then return nil end
    return UNIT_CASTBAR_OWNER[key] or MSUF.ProfileFields.UnitOwner(key)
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
local function FactoryDefaults(unit)
    local create = MSUF.MSUF_CreateFactoryDefaultProfile
    local defaults = type(create) == "function" and create() or nil
    if type(defaults) ~= "table" then return nil end
    if unit and defaults[unit] == nil then defaults[unit] = MSUF.Defaults.Get(nil, unit) end
    return defaults
end
-- The saved-variable name of the active profile; the namespace has no mirror of it.
local function ActiveProfileName()
    return MSUF_ActiveProfile or "Default"
end
local function ResetUnitPage(db, defaults, unit)
    ReplaceRootTable(db, defaults, unit)
    RetireLegacyUnitAliases(db)
    ResetRootFiltered(db, defaults, "general", function(key) return CastbarOwner(key) == unit end)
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
    ResetRootFiltered(db, defaults, "general", function(key) return BARS_GENERAL_KEYS[key] == true or BARS_SCOPE_KEYS[key] == true end)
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
        return BARS_GENERAL_KEYS[key] == true or BARS_SCOPE_KEYS[key] == true
            or FONT_GENERAL_KEYS[key] == true or key == "statusIconsUseMidnightStyle"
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

local function ApplyGroupPageResetRuntime(reason)
    if ApplyService.RequestGroupReset then
        return ApplyService.RequestGroupReset(reason or "MSUF2_RESET_GROUP") ~= false
    end
    local gf = MSUF and MSUF.GF
    if not gf then return false end
    if type(gf.InvalidateConfCache) == "function" then gf.InvalidateConfCache() end
    if type(gf.RefreshAll) == "function" then
        gf.RefreshAll()
    elseif type(gf.RebuildAll) == "function" then
        gf.RebuildAll()
    elseif type(gf.RefreshVisuals) == "function" then
        gf.RefreshVisuals(nil, gf.DIRTY_ALL or gf.DIRTY_CONFIG or gf.DIRTY_VISUAL)
    end
    if type(gf.RequestAuraRefresh) == "function" then gf.RequestAuraRefresh() end
    if type(gf.RefreshPreviewLayout) == "function" then gf.RefreshPreviewLayout() end
    return true
end

local function ApplyAurasPageResetRuntime(reason, visuals)
    if visuals and ApplyService.RequestAuraFonts then
        return ApplyService.RequestAuraFonts("shared", reason or "MSUF2_RESET_AURA_VISUALS") ~= false
    end
    if ApplyService.RequestAuras then
        return ApplyService.RequestAuras("shared", reason or "MSUF2_RESET_AURAS", visuals and { visuals = true } or nil) ~= false
    end
    local auras = MSUF and MSUF.MSUF_Auras3
    if auras and type(auras.RequestApply) == "function" then
        auras.RequestApply("shared", reason or "MSUF2_RESET_AURAS")
        return true
    end
    if auras and type(auras.RefreshAll) == "function" then
        auras.RefreshAll()
        return true
    end
    return false
end

local DOMAIN_REQUESTS = { bars = "RequestBars", fonts = "RequestFonts" }
local function ApplyDomainPageResetRuntime(info, reason)
    if not info then return false end
    local kind = info.kind
    if kind == "group" then
        return ApplyGroupPageResetRuntime(reason)
    end
    local requestName = DOMAIN_REQUESTS[kind]
    if requestName then
        local request = ApplyService[requestName]
        if request then return request(reason) ~= false end
        if M.RequestGeneralDomains then
            return M.RequestGeneralDomains(reason, { preview = true, applyAll = false, [kind] = true }) ~= false
        end
        return false
    end
    if kind == "colors" then
        local did = false
        if ApplyService.RequestColors then
            did = ApplyService.RequestColors(reason) ~= false or did
        elseif M.RequestGeneralDomains then
            M.RequestGeneralDomains(reason, { preview = true, applyAll = false, colors = true })
            did = true
        end
        did = ApplyAurasPageResetRuntime(reason, true) or did
        if ApplyService.RequestClassPowerDomains then
            ApplyService.RequestClassPowerDomains(reason or "MSUF2_RESET_COLORS", COLOR_CLASSPOWER_RUNTIME)
            did = true
        else
            MSUF.Require("MSUF_ClassPower_InvalidateColors", FILE)()
            did = true
        end
        return did
    end
    if kind == "auraAppearance" then
        return ApplyAurasPageResetRuntime(reason)
    end
    return false
end

-- Group frames follow a bars, fonts, colors or misc page reset through the
-- dirty mask of that kind, else the coarse request, else the direct GF refreshes.
local GROUP_RESET_MODES = { fonts = "fonts", colors = "colors" }
local function ApplyGroupScopedResetRuntime(kind, reason)
    local mode = GROUP_RESET_MODES[kind] or "visual"
    if ApplyService.RequestGroupDirtyMask then
        local gf = MSUF.GF
        local dirty = gf and ((kind == "fonts" and gf.DIRTY_FONT) or (kind == "colors" and gf.DIRTY_COLOR) or gf.DIRTY_VISUAL)
        if dirty then
            ApplyService.RequestGroupDirtyMask("group", dirty, reason)
        elseif ApplyService.RequestGroup then
            ApplyService.RequestGroup("group", mode, reason)
        end
    elseif ApplyService.RequestGroup then
        ApplyService.RequestGroup("group", mode, reason)
    else
        local gf = MSUF.GF
        if gf then
            if type(gf.InvalidateConfCache) == "function" then gf.InvalidateConfCache() end
            if kind == "fonts" and type(gf.RefreshFonts) == "function" then
                gf.RefreshFonts()
            elseif kind == "colors" and type(gf.RefreshColors) == "function" then
                gf.RefreshColors()
            elseif type(gf.RefreshVisuals) == "function" then
                gf.RefreshVisuals(nil, gf.DIRTY_VISUAL or 2)
            elseif type(gf.RebuildAll) == "function" then
                gf.RebuildAll()
            end
            if type(gf.RequestAuraRefresh) == "function" then gf.RequestAuraRefresh() end
        end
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
        elseif info.unit == "focus" then
            M.GlobalPage.FocusKickToggled(M.EnsureDB().general.enableFocusKickIcon == true)
        end
        if M.RequestUnitDomains then
            M.RequestUnitDomains(info.unit, reason, {
                history = false, preview = true, power = true, castbar = true, auras = true,
                classpowerApplied = info.unit == "player",
            })
        end
        FinishPageResetApply(pageKey, info)
        return
    end
    if info and ApplyScopedFeatureRuntime(kind, reason) then
        FinishPageResetApply(pageKey, info)
        return
    end
    if ApplyDomainPageResetRuntime(info, reason) then
        FinishPageResetApply(pageKey, info)
        return
    end
    if M.RequestGeneralDomains then M.RequestGeneralDomains(reason, { preview = true, alpha = true, castbar = true, frames = true,
        fonts = kind == "frameDefaults" }) end
    if kind == "gameplay" then M.ApplyGameplay() end
    -- Page reset fanout is intentionally keyed by page kind so a unit reset does not rebuild
    -- secure group headers or Auras3 lanes unnecessarily.
    if kind == "auras" or kind == "colors" or kind == "frameDefaults" then
        ApplyAurasPageResetRuntime(reason, kind == "colors")
    end
    if kind == "group" then
        ApplyGroupPageResetRuntime(reason)
    elseif kind == "bars" or kind == "fonts" or kind == "colors" or kind == "misc" or kind == "frameDefaults" then
        ApplyGroupScopedResetRuntime(kind == "frameDefaults" and "bars" or kind, reason)
    end
    if kind == "modules" then MSUF.Require("MSUF_ApplyModules", FILE)() end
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
    ResyncSetterOnlySettings(setterOnly)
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
        tostring(info.summaryFormat and Fmt(info.summaryFormat, M.Tr(info.label or title))
            or (M.Tr and M.Tr(info.summary or title)) or info.summary or title)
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
    local factory, profile = FactoryDefaults(info.unit), M.EnsureDB()
    if not factory then return end
    local target, own = factory[info.unit], profile[info.unit]
    if type(target) == "table" and target.screenPositionMode == "relativeHeight" and type(own) == "table" then
        -- Resolve each place as on the next compile. A screen change may still be pending for the saved frame.
        local config, current = MSUF.UF.Config, setmetatable({}, { __index = own })
        config.AdaptScreenPosition(target, config.ResolveAnchorSettings(target, profile.general))
        config.AdaptScreenPosition(current, config.ResolveAnchorSettings(own, profile.general))
        for key in pairs(MSUF.ProfileFields.ScreenPlace) do
            local value, now = target[key], current[key]
            if type(value) == "number" and type(now) == "number" and math.abs(value - now) < 1e-6 then target[key] = own[key] end
        end
    end
    local reset, changes, seen = M.UnitEditorReset, {}, {}
    local prefix = info.unit .. "."
    local function Owned(path)
        return path:sub(1, #prefix) == prefix or path:sub(1, 8) == "general." and CastbarOwner(path:sub(9)) == info.unit
    end
    local function Add(part, row, value, default)
        local path = row.savedKey
        if not (row.label and path and Owned(path)) or seen[path] then return end
        if value == nil or default == nil or type(value) ~= type(default) or type(value) == "table" or value == default then return end
        seen[path] = true
        local label = row.localizedLabel and row.label or M.Tr(row.label)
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
