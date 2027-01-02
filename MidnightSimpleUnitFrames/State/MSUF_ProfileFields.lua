-- Sparse profile fields. Used only for explicit edits, imports and profile/context
-- transitions; no frame, timer or gameplay event belongs to this data layer.
local _, MSUF = ...
local Fields = {}
MSUF.ProfileFields = Fields
-- The one registry of profile roots variants and sync work on, each with the
-- sync module that owns it (general is split per key by ProfileSync, and
-- suiteModules belongs to its providers). A feature that keeps settings in a
-- new profile root adds the root here, or variants and sync miss its edits.
local ROOT_MODULES = {
    bars="unitframes", shortenNames="unitframes", player="unitframes", target="unitframes",
    targettarget="unitframes", focus="unitframes", focustarget="unitframes", pet="unitframes",
    pettarget="unitframes", boss="unitframes", arena="unitframes",
    gf_party="groupframes", gf_raid="groupframes", gf_mythicraid="groupframes", gf_priority="groupframes",
    classColors="colors", npcColors="colors", gameplay="gameplay", swingTimers="gameplay",
    auras2="auras", auras3="auras", classPowerPerSpec="resources", classPowerPresets="resources",
}
for i=1,5 do ROOT_MODULES["boss"..i], ROOT_MODULES["arena"..i] = "unitframes", "unitframes" end
-- A full import also carries Core's nameplate text. It is not a variant or sync module.
local ROOTS = { general=true, suiteModules=true, nameplates="review" }
for root in pairs(ROOT_MODULES) do ROOTS[root] = true end
local function IncludesRoot(root, scope)
    local owner = ROOTS[root]
    return owner == true or (owner ~= nil and owner == scope)
end
-- Roots that hold one value instead of a table; their path is the root alone.
local SCALAR_ROOTS = { shortenNames=true }
Fields.RootModules, Fields.ScalarRoots = ROOT_MODULES, SCALAR_ROOTS

-- The one owner registry for keys under profile.general. Partial profile
-- exports and imports (Unit Frames, Castbars, Colors) carry exactly the keys
-- their owner names, and profile sync asks the same owner. An owner names the
-- partial export kinds that carry its keys and the sync module that owns them:
--   unitframes     Unit Frames export (also the owner of undeclared plain keys)
--   castbars       Castbars export
--   colors         Colors export
--   castbarColors  Colors export; synced with the castbars
--   auraColors     Unit Frames and Colors exports; synced with the auras
--   profile        no partial export: the menu, the slash menu, integrations,
--                  MSUF and Blizzard Edit Mode preferences and the global UI
--                  scale stay with their profile and travel only with a full
--                  profile export
local GENERAL_OWNERS = {
    unitframes = { kinds = { unitframe = true }, sync = "unitframes" },
    castbars = { kinds = { castbar = true }, sync = "castbars" },
    colors = { kinds = { colors = true }, sync = "colors" },
    castbarColors = { kinds = { colors = true }, sync = "castbars" },
    auraColors = { kinds = { unitframe = true, colors = true }, sync = "auras" },
    profile = { kinds = {} },
}
local GENERAL_OWNER = {}
local function DeclareGeneral(owner, words)
    for key in words:gmatch("%S+") do GENERAL_OWNER[key] = owner end
end
DeclareGeneral("profile", [[
    UIScale locale menuLocale menuFontKey hideAdvancedMenu showGameMenuButton slashMenuScale
    versionCheckEnabled showWelcomeMessage showMinimapIcon minimapIconDB
    slashMenuSnapEnabled disableScaling globalUiScalePreset globalUiScaleValue
    blizzardEditModeIntegration blizzardEditModeSnapshot dandersEditModeIntegration
    detailsEditModeIntegration dominosEditModeIntegration ellesmereEditModeIntegration
    grid2EditModeIntegration nsrtNicknameIntegration
]])
-- Menu preferences: the options window geometry, dropdown style, tips, preview
-- guides and motion, and the selector the bar text editors remember.
DeclareGeneral("profile", [[
    flashFullW flashFullH flashFullPoint flashFullRelPoint flashFullX flashFullY flashFullXpx flashFullYpx
    msuf2WindowW msuf2WindowH dropdownStyleMode pendingDropdownStyleMode tipCycleIndex
    unitPreviewGuidesEnabled classPowerPreviewGuidesEnabled classPowerPreviewAnimate previewDragHintAnimationEnabled
    showNavigationIcons reduceMotion muteMenuSounds hpPowerTextSelectedKey preloadOptionsAtLogin
]])
-- MSUF Edit Mode preferences: grid, snapping, popup and the Blizzard Edit Mode link.
DeclareGeneral("profile", [[
    editModeBgAlpha editModeGridEnabled editModeGridStep editModeHideWhiteArrows editModeSnapEnabled
    editModeSnapMode editModeSnapModeFrames editModeSnapModeGrid editModeSnapToGrid editModePopupPos
    editModePopupScale linkEditModes
]])
-- The Unit Frames and Group Frames off switches (Kernel/MSUF_Lifecycle.lua) stay with their profile.
DeclareGeneral("profile", "unitFramesOff groupFramesOff")
DeclareGeneral("auraColors", "aurasOwnBuffHighlightColor aurasOwnDebuffHighlightColor aurasStackCountColor")
-- The Colors page also owns the player castbar colour override switches and
-- the custom channels the colour API (Runtime/MSUF_Colors.lua) stores.
DeclareGeneral("castbarColors", [[
    castbarLatencyR castbarLatencyG castbarLatencyB castbarLatencyA
    focusCastbarOverrideEnabled focusCastbarOverrideColor gcdBarColorEnabled gcdBarColor
    gcdBarSpellColor gcdBarTimeColor focusKickTextColor
    castbarInterruptColor castbarInterruptibleColor castbarNonInterruptibleColor empowerColorStages
    playerCastbarOverrideEnabled playerCastbarOverrideMode playerCastbarOverrideR playerCastbarOverrideG
    playerCastbarOverrideB castbarInterruptibleR castbarInterruptibleG castbarInterruptibleB
    castbarNonInterruptibleR castbarNonInterruptibleG castbarNonInterruptibleB castbarInterruptFeedbackR
    castbarInterruptFeedbackG castbarInterruptFeedbackB castbarInterruptUnavailableR
    castbarInterruptUnavailableG castbarInterruptUnavailableB castbarTargetNameR castbarTargetNameG
    castbarTargetNameB
]])
-- Castbars page and unit castbar sections: the GCD bar, the kick-ready
-- indicator, the focus kick icon and the cast time switches.
DeclareGeneral("castbars", [[
    castbarTextFont castbarTextOutline castbarTextRendering castbarTextShadow castbarTextShadowOpacity castbarTextShadowDistance castbarTextOwn
    castbarTimerTextFont castbarTimerTextOutline castbarTimerTextRendering castbarTimerTextShadow
    castbarTimerTextShadowOpacity castbarTimerTextShadowDistance castbarTimerTextOwn
    gcdBarSpellOwn gcdBarTimeOwn focusKickTextOwn
    castbarPlayerSpellNameOwn castbarPlayerTimeOwn castbarPlayerTargetNameOwn
    castbarTargetSpellNameOwn castbarTargetTimeOwn castbarTargetTargetNameOwn
    castbarFocusSpellNameOwn castbarFocusTimeOwn castbarFocusTargetNameOwn
    bossCastSpellNameOwn bossCastTimeOwn bossCastTargetNameOwn arenaCastSpellNameOwn arenaCastTimeOwn arenaCastTargetNameOwn
    showGCDBar showGCDBarSpell showGCDBarTime gcdBarCombatOnly gcdBarDetached gcdBarHeight gcdBarIdle
    gcdBarSpellFont gcdBarSpellFontSize gcdBarSpellOutline gcdBarSpellRendering gcdBarSpellShadow gcdBarSpellShadowOpacity gcdBarSpellShadowDistance
    gcdBarTimeFont gcdBarTimeFontSize gcdBarTimeOutline gcdBarTimeRendering gcdBarTimeShadow gcdBarTimeShadowOpacity gcdBarTimeShadowDistance
    focusKickTextFont focusKickTextOutline focusKickTextRendering focusKickTextShadow focusKickTextShadowOpacity focusKickTextShadowDistance
    gcdBarOpacity gcdBarWidth gcdBarAnchor gcdBarX gcdBarY kickReadyAnchor kickReadyAutoSize kickReadyOffsetX
    kickReadyOffsetY kickReadyShowArena kickReadyShowBoss kickReadyShowFocus kickReadyShowNameplates kickReadyShowTarget
    kickReadySize kickReadyStyle kickReadyTimeMarker kickReadyTimeSegment enableFocusKickIcon
    focusKickIconHeight focusKickIconAnchor focusKickIconOffsetX focusKickIconOffsetY focusKickIconShape focusKickIconWidth
    focusKickShowCastbar focusKickTextSize showPlayerCastTime showTargetCastTime showFocusCastTime
]])
-- Unit frame settings whose names read like colours to the fallback rule.
DeclareGeneral("groupframes", "groupFrameText")
DeclareGeneral("unitframes", [[
    unitFrameText
    healthGlossEnabled healthGlossStrength powerGlossEnabled powerGlossStrength
    useBarBorder portraitFillBorder dispelBorderTrigger fontSlug fontTextAlpha
    opacityEnabled hpBarAlpha powerBarAlpha hpBgAlpha powerBarBgAlpha alphaExcludeTextPortrait alphaExcludePredictionBars
]])
DeclareGeneral("colors", [[
    absorbBarColorMigrationV2 barBgClassColor barBgColorMode barBgMatchHPColor barMode
    bossTargetHighlightColor classBarBgR classBarBgG classBarBgB colorHealthTextByHealth
    colorPowerTextByType darkBarTone darkBgBrightness darkBgCustomColor darkMode
    enableHealthGradient fontColor fontColorCustomR fontColorCustomG fontColorCustomB
    gradientStrength healthBarGradientColorR healthBarGradientColorG healthBarGradientColorB
    healthGradientHighR healthGradientHighG healthGradientHighB healthGradientLowR
    healthGradientLowG healthGradientLowB healthGradientMidR healthGradientMidG healthGradientMidB
    healthLossColorR healthLossColorG healthLossColorB highlightColor kickNotReadyColor kickReadyColor
    healthFxEmberColorR healthFxEmberColorG healthFxEmberColorB healthFxSparkColorR healthFxSparkColorG
    healthFxSparkColorB healthFxFlareColorR healthFxFlareColorG healthFxFlareColorB healthFxSplashColorR
    healthFxSplashColorG healthFxSplashColorB healthFxGlowColorR healthFxGlowColorG healthFxGlowColorB
    healthFxFlashColorR healthFxFlashColorG healthFxFlashColorB healthFxSweepColorR healthFxSweepColorG
    healthFxSweepColorB healthFxGhostColorR healthFxGhostColorG healthFxGhostColorB
    nameClassColor nameNpcClassColor npcClassColorBar npcColorMode npcNameRed npcTypeColorBar
    npcTypeColorText portraitBgColorR portraitBgColorG portraitBgColorB portraitBgColorA
    portraitBorderColorR portraitBorderColorG portraitBorderColorB portraitBorderColorA
    powerBarGradientColorR powerBarGradientColorG powerBarGradientColorB powerLossColorR
    powerLossColorG powerLossColorB tempMaxHealthColorR tempMaxHealthColorG tempMaxHealthColorB
    useClassColors useCustomFontColor
]])
-- Colors page settings whose names do not read like colours.
DeclareGeneral("colors", [[
    unifiedBarR unifiedBarG unifiedBarB darkBarR darkBarG darkBarB darkBarGray barBgFillMode
    npcTypeBoss npcTypeFocus npcTypeTarget npcTypeToT tapDeniedGray aurasCooldownTextUseBuckets
    aurasCooldownTextSafeSeconds aurasCooldownTextWarningSeconds aurasCooldownTextUrgentSeconds
]])

-- Every key whose name holds castbar, bossCast, arenaCast or empower is a
-- castbars key (castbarColors when it is a colour) without a row of its own.
-- Any other undeclared key (a migration stamp, a key a menu writes but no
-- default seeds) is decided by the name rule the exports used before this
-- registry; general_key_ownership_smoke requires a row for every seeded key
-- that rule would not place in unitframes or castbars.
local function FallbackGeneralOwner(key)
    local lower = key:lower()
    if lower:find("menu", 1, true) or lower:find("slash", 1, true) or lower:find("integration", 1, true)
        or lower:find("blizzardeditmode", 1, true) then return "profile" end
    local castbar = lower:find("castbar", 1, true) or lower:find("bosscast", 1, true)
        or lower:find("arenacast", 1, true) or lower:find("empower", 1, true)
        or lower:find("spellnamefontsize", 1, true) or lower:find("timefontsize", 1, true)
    local color = lower:find("color", 1, true) or lower == "barmode" or lower == "darkmode"
        or lower == "darkbartone" or lower == "darkbgbrightness" or lower == "enablehealthgradient"
        or lower == "gradientstrength" or lower == "npcnamered"
    if not color then
        local last = lower:sub(-1)
        if last == "r" or last == "g" or last == "b" or last == "a" then
            color = lower:find("font", 1, true) or lower:find("bg", 1, true) or lower:find("border", 1, true)
                or lower:find("outline", 1, true) or lower:find("gradient", 1, true)
        end
    end
    if castbar then return color and "castbarColors" or "castbars" end
    return color and "colors" or "unitframes"
end
Fields.FallbackGeneralOwner = FallbackGeneralOwner

-- The owner of profile.general[key]: its declaration, else the fallback rule.
function Fields.GeneralOwner(key)
    if type(key) ~= "string" then return nil end
    return GENERAL_OWNER[key] or FallbackGeneralOwner(key)
end
function Fields.IsDeclaredGeneralKey(key)
    return GENERAL_OWNER[key] ~= nil
end
-- Whether a partial export kind ("unitframe", "castbar", "colors") carries the key.
function Fields.GeneralKeyInKind(key, kind)
    local owner = GENERAL_OWNERS[Fields.GeneralOwner(key)]
    return owner ~= nil and owner.kinds[kind] == true
end
-- The profile sync module that owns the key, nil for a profile-local key.
function Fields.GeneralSyncOwner(key)
    local owner = GENERAL_OWNERS[Fields.GeneralOwner(key)]
    return owner and owner.sync
end
-- The one record of every bar and font setting, so Undo, page resets and Copy To agree on it. A new setting joins the
-- record that fits; setting_records_smoke names a row of the Bars and Fonts pages that has none. A record says
--   page           the page whose reset restores it: "bars" or "fonts" (none: the page of its feature does)
--   general, bars, root, frames
--                  only with a page, where that reset restores it: profile.general, profile.bars, the profile itself, every
--                  unit and group frame. Copy To moves the frames ones with the frame's own-settings switch (hlOverride,
--                  fontOverride)
--   repaint        the apply flag (MSUF_ApplyService.lua) Undo asks for when the value changed
--   repaintShared  the same, only for the value in profile.general
-- Built on the first use, so loading the addon does not pay for it.
local settings
local function DeclareSettings(record, words)
    for key in words:gmatch("%S+") do settings[key] = record end
end
-- The keys a page's reset restores in one place.
function Fields.SettingKeys(page, place)
    local keys = {}
    for key, record in pairs(Fields.SettingRecords()) do
        if record.page == page and record[place] then keys[key] = true end
    end
    return keys
end
function Fields.SettingRecords()
    if settings then return settings end
    settings = {}
    DeclareSettings({ page="bars", general=true, frames=true }, [[
        healthBarColorR healthBarColorG healthBarColorB healthBarTexture healthBarBackgroundTexture
        barTextureOverride barTexture barBackgroundTexture barBgTexture barStyle hpPowerTextOverride
        powerFillDirection verticalFillBars reverseFillBars reverseFill powerTenths powerSmoothFill powerChunkedFill
        enableAbsorbBar absorbTextMode absorbAnchorMode absorbBarHeight absorbBarOffsetY absorbBarOpacity
        absorbBarTexture overAbsorbOverlay fullHealthAbsorbStripe
        healAbsorbEnabled healAbsorbAnchorMode healAbsorbBarHeight healAbsorbBarOffsetY healAbsorbBarOpacity
        healAbsorbBarTexture
        healPredEnabled healPredAllHealers healPredAnchorMode healPredictionBarHeight healPredictionBarOffsetY
        healPredictionBarOpacity healPredictionBarTexture aggroMode
    ]])
    DeclareSettings({ page="bars", general=true, frames=true, bars=true }, "powerBarTexture powerBarBgTexture")
    DeclareSettings({ page="bars", general=true }, [[
        showSelfHealPrediction
        healthLossColorR healthLossColorG healthLossColorB powerLossColorR powerLossColorG powerLossColorB
        healthFxEmberColorR healthFxEmberColorG healthFxEmberColorB healthFxSparkColorR healthFxSparkColorG
        healthFxSparkColorB healthFxFlareColorR healthFxFlareColorG healthFxFlareColorB healthFxSplashColorR
        healthFxSplashColorG healthFxSplashColorB healthFxGlowColorR healthFxGlowColorG healthFxGlowColorB
        healthFxFlashColorR healthFxFlashColorG healthFxFlashColorB healthFxSweepColorR healthFxSweepColorG
        healthFxSweepColorB healthFxGhostColorR healthFxGhostColorG healthFxGhostColorB
    ]])
    DeclareSettings({ page="bars", bars=true }, "smoothPowerBar chunkedPowerBar realtimePowerText")
    DeclareSettings({ page="bars", general=true, frames=true, repaint="healthDivisions" }, "healthTenths")
    DeclareSettings({ page="bars", general=true, frames=true, repaint="aggroBorder" }, "aggroOutlineMode")
    DeclareSettings({ page="bars", general=true, frames=true, repaint="visual" }, [[
        tempMaxHealthEnabled tempMaxHealthTexture tempMaxHealthOpacity tempMaxHealthBackgroundOpacity
        tempMaxHealthColorR tempMaxHealthColorG tempMaxHealthColorB
    ]])
    DeclareSettings({ page="bars", general=true, frames=true, repaint="barGradients" }, [[
        healthGlossEnabled healthGlossStrength powerGlossEnabled powerGlossStrength
        enableGradient gradientStrength gradientDirection gradientDirRight gradientDirLeft gradientDirUp gradientDirDown
        enablePowerGradient powerGradientStrength powerGradientDirection
        powerGradientDirRight powerGradientDirLeft powerGradientDirUp powerGradientDirDown
    ]])
    DeclareSettings({ repaint="barGradients" }, [[
        gradientOverride gradientOverrideVersion gradientOverrideKeys enableHealthGradient
        healthGradientLowR healthGradientLowG healthGradientLowB healthGradientMidR healthGradientMidG healthGradientMidB
        healthGradientHighR healthGradientHighG healthGradientHighB
        healthBarGradientColorR healthBarGradientColorG healthBarGradientColorB
        powerBarGradientColorR powerBarGradientColorG powerBarGradientColorB
        texLayerGradientEnabled texLayerGradient2R texLayerGradient2G texLayerGradient2B
        texLayerGradientDirRight texLayerGradientDirLeft texLayerGradientDirUp texLayerGradientDirDown
        texLayer2GradientEnabled texLayer2Gradient2R texLayer2Gradient2G texLayer2Gradient2B
        texLayer2GradientDirRight texLayer2GradientDirLeft texLayer2GradientDirUp texLayer2GradientDirDown
        texLayer3GradientEnabled texLayer3Gradient2R texLayer3Gradient2G texLayer3Gradient2B
        texLayer3GradientDirRight texLayer3GradientDirLeft texLayer3GradientDirUp texLayer3GradientDirDown
    ]])
    DeclareSettings({ page="bars", general=true, frames=true, bars=true, repaint="barOutline" }, [[
        barOutlineThickness barOutlineLayer barOutlineStrata barOutlineTexture barOutlineClassColor barOutlineInside
    ]])
    DeclareSettings({ page="bars", general=true, frames=true, repaint="barOutline" }, [[
        barOutlineColorR barOutlineColorG barOutlineColorB barOutlineColorA
    ]])
    DeclareSettings({ repaint="barOutline" }, [[
        barOutlineColorMode castbarOutlineThickness detachedPowerBarOutline playerHPBarOutline
    ]])
    -- A highlight border repaints with every other one and with the aura sensors that draw the dispel and purge borders.
    DeclareSettings({ page="bars", general=true, frames=true, repaint="dispelPurgeBorder" }, [[
        dispelOutlineMode dispelBorderTrigger dispelBorderShowOn purgeOutlineMode
        hlOverride highlightBorderThickness hlAggroSize hlPrioEnabled hlPrioOrder highlightPrioEnabled highlightPrioOrder
    ]])
    DeclareSettings({ page="bars", general=true, repaint="dispelPurgeBorder" }, [[
        bossTargetOutlineMode bossTargetHighlightEnabled bossTargetHighlightStyle
    ]])
    DeclareSettings({ repaint="dispelPurgeBorder" }, [[
        bossTargetHighlightColor aurasOwnBuffHighlightColor aurasOwnDebuffHighlightColor
        enableAggroHighlight hlAggroEnabled hlAggroColorR hlAggroColorG hlAggroColorB
        hlDispelEnabled hlDispelBorderEnabled hlPurgeBorderEnabled hlPurgeColorR hlPurgeColorG hlPurgeColorB
        hlFocusEnabled hlFocusSize hlFocusOffset hlFocusColorR hlFocusColorG hlFocusColorB hlHoverSize
    ]])
    DeclareSettings({ page="bars", general=true, frames=true, repaint="roundedBars" }, "frameBarShape")
    DeclareSettings({ page="bars", general=true, frames=true, bars=true, repaint="roundedBars" }, "slantedBarDirection")
    DeclareSettings({ page="bars", general=true, bars=true, repaint="roundedBars" }, [[
        roundedFramesEnabled roundedUnitFrames roundedGroupFrames roundedPowerBars roundedCastbars
        roundedClassResources roundedMouseover
    ]])
    DeclareSettings({ page="bars", bars=true, repaint="roundedBars" }, [[
        roundedCornerStrength slantedBarsEnabled slantedBarStrength slantedUnitFrames slantedGroupFrames slantedPowerBars
        slantedMouseover slantedCastbars slantedClassResources
    ]])
    DeclareSettings({ repaint="roundedBars" }, "texLayerRoundedClip texLayer2RoundedClip texLayer3RoundedClip")
    -- Player stores the width mode in bars, other detached bars in their own unit records.
    DeclareSettings({ repaint="power" }, "detachedPowerBarWidthMode")
    DeclareSettings({ repaintShared="mouseoverHighlight" }, [[
        highlightEnabled enableHighlightOnHover highlightStyle highlightThickness highlightColor
    ]])
    DeclareSettings({ page="fonts", general=true, frames=true, repaintShared="fonts" }, [[
        fontKey boldText noOutline textBackdrop fontMonochrome fontSlug fontShadowStrength fontShadowOpacity
        fontShadowDistance fontTextAlpha fontBaselineOffset
        nameClassColor npcNameRed nameNpcClassColor nameFormat nameColorMode nameColorR nameColorG nameColorB
        npcNameColorR npcNameColorG npcNameColorB healthTextColorR healthTextColorG healthTextColorB powerTextColorR powerTextColorG powerTextColorB
    ]])
    DeclareSettings({ page="fonts", general=true, repaintShared="fonts" }, "unitFrameText groupFrameText")
    DeclareSettings({ page="fonts", general=true, frames=true, root=true, repaintShared="fonts" }, [[
        shortenNameClipSide shortenNameMaxChars shortenNameShowDots
    ]])
    DeclareSettings({ page="fonts", general=true, frames=true }, "colorPowerTextByType colorHealthTextByHealth")
    DeclareSettings({ page="fonts", general=true }, "characterNameParts")
    DeclareSettings({ page="fonts", frames=true, root=true }, "shortenNames")
    DeclareSettings({ page="fonts", frames=true }, [[
        fontOverride fontStyle savedFontStyle fontFamily fontOutline useGlobalFontColor fontR fontG fontB
        nameShortenEnabled nameClipSide nameMaxChars nameNoEllipsis shortenNameFrontMaskPx powerTextColorByType
    ]])
    DeclareSettings({ repaintShared="fonts" }, [[
        fontSize nameFontSize fontColor useCustomFontColor fontColorCustomR fontColorCustomG fontColorCustomB
    ]])
    return settings
end
-- A unit frame's own on/off switch (player.enabled, boss.enabled, ...). Variants
-- record and apply it like any field; the Factory keeps a frame a variant
-- switches attached while it is off, so it comes back without a reload.
local UNIT_ROOTS = { player=true, target=true, targettarget=true, focus=true, focustarget=true,
    pet=true, pettarget=true, boss=true, arena=true }
for i=1,5 do UNIT_ROOTS["boss"..i], UNIT_ROOTS["arena"..i] = true, true end
function Fields.UnitSwitchRoot(path)
    if type(path) == "table" and #path == 2 and path[2] == "enabled" and UNIT_ROOTS[path[1]] == true then
        return path[1]
    end
end
local function Scalar(value)
    local kind = type(value)
    return kind == "boolean" or (kind == "string" and #value <= 8192)
        or (kind == "number" and value == value and value > -math.huge and value < math.huge)
end
-- Numeric keys are list indexes and spell IDs (aura lists, spell indicators).
-- Spell IDs pass 1,000,000 on current clients, so the bound is the signed
-- 32-bit range the client's IDs live in.
local MAX_NUMERIC_KEY = 2147483647
local function Key(value)
    return (type(value) == "string" and #value > 0 and #value <= 128)
        or (type(value) == "number" and value >= 1 and value <= MAX_NUMERIC_KEY and value == math.floor(value))
end
-- A leading underscore marks metadata, migration stamps and session caches; they never travel as fields. Two such keys
-- are settings: a custom group spell's "Only show my casts" counts only together with its marker, and the group frame
-- compiler places and shortens names by the other.
local SETTING_MARKERS = { _msufCustomOnlyOwnExplicit = true, _msufLegacyNameAnchorToFrame = true }
local function Private(key)
    return type(key) == "string" and key:match("^_") ~= nil and not SETTING_MARKERS[key]
end
Fields.IsPrivateKey = Private

-- Screen offsets and their viewport travel together. Older profiles only
-- recorded the height. Raid tiers and a detached bar share the same space.
local SCREEN_PLACE = {}
for key in ([[offsetX offsetY x y tier10X tier10Y tier20X tier20Y tier25X tier25Y tier40X tier40Y
    detachedPowerBarOriginX detachedPowerBarOriginY detachedPowerBarOffsetX detachedPowerBarOffsetY]]):gmatch("%S+") do
    SCREEN_PLACE[key] = true
end
Fields.ScreenPlace = SCREEN_PLACE
function Fields.ScreenWidth()
    local w = UIParent and UIParent.GetWidth and UIParent:GetWidth()
    if not MSUF.Util.IsSecret(w) and type(w) == "number" and w >= 100 and w <= 64000 then return w end
end

-- Map the space between the inner edge and the screen center, not the
-- center of a fixed-size frame. A pair with a gap stays separated and a
-- frame flush with the outside edge stays there. The mapping is reversible.
local function CenterOffset(value, size, before, after, scale)
    if not size or size <= 0 or before <= 2 * size * scale or after <= 2 * size * scale then return value * after / before end
    local distance, half = math.abs(value), size / 2
    if distance <= half then return value end
    local gap = (distance - half) * (after - 2 * size * scale) / (before - 2 * size * scale)
    return (value < 0 and -1 or 1) * (half + gap)
end

function Fields.ScaleScreenPlace(conf, factor, width, scale, dimensions)
    dimensions = dimensions or conf
    local previous = tonumber(conf.screenPositionWidth)
    local viewport = type(width) == "number" and width >= 100 and width <= 64000 and previous and previous >= 100 and previous <= 64000
    local xFactor = viewport and width / previous or factor
    local centered = viewport and type(scale) == "number" and scale >= .25 and scale <= 2 and (not conf.point or conf.point == "CENTER")
        and (not conf.relativePoint or conf.relativePoint == "CENTER")
    -- A free bar stands at its origin plus its offsets; on the Class Resource they are only a gap.
    local freeBar = type(conf.detachedPowerBarOriginX) == "number" and conf.detachedPowerBarAnchorToClassPower ~= true
    for key in pairs(SCREEN_PLACE) do
        local value = conf[key]
        if type(value) == "number" and (freeBar or not key:find("^detachedPowerBarOffset")) then
            if centered and (key == "offsetX" or key == "x") then
                conf[key] = CenterOffset(value, tonumber(dimensions.width or dimensions.frameWidth), previous, width, scale)
            elseif centered and (key == "offsetY" or key == "y") then
                local height = tonumber(conf.screenPositionHeight)
                conf[key] = CenterOffset(value, tonumber(dimensions.height or dimensions.frameHeight), height, height * factor, scale)
            else
                conf[key] = value * ((key == "x" or key:sub(-1) == "X") and xFactor or factor)
            end
        end
    end
end

function Fields.Path(path, scope)
    if type(path) ~= "table" or getmetatable(path) ~= nil or #path > 12 or not IncludesRoot(path[1], scope)
        or #path < (SCALAR_ROOTS[path[1]] and 1 or 2) then return false end
    for i = 1, #path do
        if not Key(path[i]) or Private(path[i]) then return false end
    end
    for key in pairs(path) do
        if type(key) ~= "number" or key < 1 or key > #path or key ~= math.floor(key) then return false end
    end
    return true
end

function Fields.ID(path)
    local result = {}
    for i = 1, #path do
        local text = tostring(path[i])
        result[i] = type(path[i]):sub(1,1) .. #text .. ":" .. text
    end
    return table.concat(result, "|")
end

function Fields.Read(db, path)
    local value
    if Fields.ProfileRoot then value=Fields.ProfileRoot(db,path[1],false) else value=db[path[1]] end
    for i = 2, #path do
        if type(value) ~= "table" then return nil end
        value = value[path[i]]
    end
    return value
end

-- Only a switch that started unset can return to nil. Track the physical record across row rebuilds and Undo.
local unsetSwitches = setmetatable({}, { __mode = "k" })
function Fields.UnsetSwitchDefault(record, key)
    local unset = unsetSwitches[record]
    return unset and unset[key]
end
function Fields.SwitchValue(record, key, value, default, read, ...)
    local own, unset = record[key], unsetSwitches[record]
    if own ~= nil then
        if not unset or unset[key] == nil then return value end
        if own == unset[key] then
            -- An explicit default supplied elsewhere must survive a round trip.
            unset[key] = nil
            return value
        end
    elseif not unset then
        unset = {}
        unsetSwitches[record] = unset
    end
    if read then
        -- An inherited value can change between clicks.
        record[key] = nil
        default = not not read(...)
        record[key] = own
    end
    if own == nil then unset[key] = default end
    if value ~= default then return value end
end

function Fields.Write(db, path, value)
    if #path==1 then db[path[1]]=value
        return end
    local owner
    if Fields.ProfileRoot then owner=Fields.ProfileRoot(db,path[1],value~=nil)
    else
        owner=db[path[1]]
        if type(owner)~="table" and value~=nil then owner={}
            db[path[1]]=owner end
    end
    Fields.WriteInRoot(owner, path, value)
end

function Fields.WriteInRoot(owner, path, value)
    if type(owner)~="table" then return end
    for i = 2, #path - 1 do
        local child = owner[path[i]]
        if type(child) ~= "table" then
            if value == nil then return end
            child = {}
            owner[path[i]] = child
        end
        owner = child
    end
    owner[path[#path]] = value
end

function Fields.Copy(value, depth, seen, budget)
    if value == nil or Scalar(value) then return value, true end
    if type(value) ~= "table" or getmetatable(value) ~= nil
        or (depth or 0) >= (budget and budget.maxDepth or 12) then return nil, false end
    seen, budget = seen or {}, budget or { count=0 }
    if seen[value] then return nil, false end
    seen[value] = true
    local out = {}
    for key, entry in pairs(value) do
        budget.count = budget.count + 1
        if not Key(key) or budget.count > (budget.limit or 16384) then seen[value]=nil
            return nil, false end
        local copy, valid = Fields.Copy(entry, (depth or 0)+1, seen, budget)
        if not valid then seen[value]=nil
            return nil, false end
        out[key] = copy
    end
    seen[value] = nil
    return out, true
end

-- Complete saved/native profile snapshots are not sparse imported patches.
-- Native Edit Mode settings legitimately use enum keys such as zero. A failed
-- copy also returns why: "number" (not finite), "value" (cannot be saved),
-- "cycle" (a table inside itself) or "limits".
function Fields.CopySnapshot(value, budget)
    budget=budget or {count=0,limit=131072,maxDepth=32,bytes=0,maxBytes=8388608}
    -- Keep per-entry counters in registers. Nested copies return both counters even on rejection.
    local limit, maxDepth, maxBytes = budget.limit or 131072, budget.maxDepth or 32, budget.maxBytes or 8388608
    local huge = math.huge
    local type, pairs, getmetatable = type, pairs, getmetatable
    local why
    local function Copy(entry,depth,seen,count,bytes)
        local type, lower, upper, limit, maxBytes = type, -huge, huge, limit, maxBytes
        local kind=type(entry)
        if kind=="string" then
            bytes=bytes+#entry
            if bytes>maxBytes then why="limits"
                return nil,false,count,bytes end
            return entry,true,count,bytes
        end
        if entry==nil or kind=="boolean" or kind=="number" and entry > lower and entry < upper then return entry,true,count,bytes end
        if kind=="number" then why="number"
            return nil,false,count,bytes end
        if kind~="table" or getmetatable(entry)~=nil then why="value"
            return nil,false,count,bytes end
        if seen[entry] then why="cycle"
            return nil,false,count,bytes end
        if depth>=maxDepth then why="limits"
            return nil,false,count,bytes end
        seen[entry]=true
        local out={}
        for key,item in pairs(entry) do
            local keyKind=type(key)
            if keyKind == "string" then bytes = bytes + #key
            elseif keyKind ~= "boolean" and not (keyKind == "number" and key > lower and key < upper) then
                why = keyKind == "number" and "number" or "value"
                return nil, false, count, bytes
            end
            count=count+1
            if count>limit or bytes>maxBytes then why="limits"
                return nil,false,count,bytes end
            local itemKind = type(item)
            if itemKind ~= "boolean" then
                if itemKind == "number" then
                    if not (item > lower and item < upper) then why = "number"
                        return nil, false, count, bytes end
                elseif itemKind == "table" then
                    local valid
                    item, valid, count, bytes = Copy(item, depth + 1, seen, count, bytes)
                    if not valid then return nil, false, count, bytes end
                elseif itemKind == "string" then
                    bytes = bytes + #item
                    if bytes > maxBytes then why = "limits"
                        return nil, false, count, bytes end
                else why = "value"
                    return nil, false, count, bytes end
            end
            out[key]=item
        end
        seen[entry]=nil
        return out,true,count,bytes
    end
    local copy, valid, count, bytes = Copy(value, 0, {}, budget.count, budget.bytes or 0)
    budget.count, budget.bytes = count, bytes
    return copy,valid,why
end

function Fields.Equal(a, b, depth)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    if (depth or 0) >= 32 then return false end
    for key, value in pairs(a) do if not Fields.Equal(value,b[key],(depth or 0)+1) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

-- The status preview (<unit>.stateIconsTestMode and its former name) belongs to the open menu. No patch carries it.
local STATUS_PREVIEW = { stateIconsTestMode=true, statusIconsTestMode=true }

-- Imported patches are copied before use and cannot contain expressions,
-- metatables, cyclic values, non-finite numbers or overlapping parent paths.
function Fields.ValidatePatch(patch, limit, scope)
    limit = math.min(8192, limit or 512)
    if type(patch) ~= "table" or #patch > limit then return nil, "too many fields" end
    local clean, ids = {}, {}
    for key in pairs(patch) do
        if type(key) ~= "number" or key < 1 or key > #patch or key ~= math.floor(key) then return nil, "invalid field list" end
    end
    for i = 1, #patch do
        local entry = patch[i]
        if type(entry) ~= "table" or getmetatable(entry) ~= nil or not Fields.Path(entry.path, scope) then return nil, "invalid setting path" end
        local path = Fields.Copy(entry.path)
        local id = Fields.ID(path)
        if ids[id] then return nil, "duplicate setting path" end
        ids[id] = true
        local value, valid = Fields.Copy(entry.value)
        if not valid or (value == nil and entry.remove ~= true)
            or (value ~= nil and entry.remove == true) then return nil, "invalid setting value" end
        if not STATUS_PREVIEW[path[2]] then clean[#clean+1] = { path=path, value=value, remove=entry.remove == true } end
    end
    for _, entry in ipairs(clean) do
        local prefix = {}
        for i = 1, #entry.path - 1 do
            prefix[i] = entry.path[i]
            if ids[Fields.ID(prefix)] then return nil, "overlapping setting paths" end
        end
    end
    table.sort(clean, function(a,b) return Fields.ID(a.path) < Fields.ID(b.path) end)
    return clean
end

-- State normalizers that rewrite settings saved under former names register a
-- translator (patch -> patch). A variant patch names settings field by field and
-- is applied after profile normalization, so it is translated whenever it is
-- validated: when a variant is saved, imported or applied. A translator returns
-- the patch it was given when it has nothing to change; otherwise a new field list.
local patchTranslators = {}
function Fields.RegisterPatchTranslator(translate)
    patchTranslators[#patchTranslators + 1] = translate
end
function Fields.TranslatePatch(patch)
    local translated = patch
    for i = 1, #patchTranslators do translated = patchTranslators[i](translated) end
    if translated == patch then return patch end
    return Fields.ValidatePatch(translated)
end

local function FrameFonts(root)
    return UNIT_ROOTS[root] or ROOT_MODULES[root] == "groupframes"
end
local function SwingHand(root, hand)
    return root == "swingTimers" and (hand == "main" or hand == "off" or hand == "ranged")
end
function Fields.ReviewFontGroup(root, key)
    if root == "general" and (key == "unitFrameText" or key == "groupFrameText") then return true end
    return (key == "fontStyle" or key == "savedFontStyle") and FrameFonts(root) or SwingHand(root, key)
end
-- Text sizes whose names say neither font nor text. Icon sizes end the same way, so each one is listed.
local FRAME_TEXT_SIZES = {}
for key in ([[levelIndicatorSize bossNumberIndicatorSize raceIndicatorSize classTextIndicatorSize raidGroupNameSize
    stanceIndicatorSize threatIndicatorSize statusAFKTimerSize groupNumberSize]]):gmatch("%S+") do
    FRAME_TEXT_SIZES[key] = true
end
-- The linked font attributes of one text, <text><attribute> (MSUF.FontLayers). Bars and borders have outlines too.
local STYLE_ATTRIBUTES = { "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance", "Own" }
local STYLE_TEXTS = { "[Tt]ext", "[Tt]ime", "SpellName", "TargetName", "gcdBarSpell", "combatTimer", "combatState" }
local function LinkedTextStyle(name)
    if type(name) ~= "string" then return false end
    for _, attribute in ipairs(STYLE_ATTRIBUTES) do
        local text = name:match("^(.+)" .. attribute .. "$")
        if text then
            for _, ending in ipairs(STYLE_TEXTS) do if text:find(ending .. "$") then return true end end
        end
    end
    return false
end
function Fields.ReviewFontStyle(path, provider)
    local name = path[#path]
    if not provider then
        if #path == 2 and FRAME_TEXT_SIZES[name] and (path[1] == "general" or FrameFonts(path[1])) then return true end
        if path[1] == "bars" and path[2] == "classPowerTextStyles" or LinkedTextStyle(name) then return true end
    end
    if name == "outline" then return not provider and #path == 3 and SwingHand(path[1], path[2]) end
    if name ~= "boldText" and name ~= "noOutline" and name ~= "textBackdrop" then return false end
    if path[#path - 1] == "nameplates" then return true end
    if provider then return false end
    if #path == 3 and path[1] == "general" and Fields.ReviewFontGroup(path[1], path[2]) then return true end
    if #path == 2 then return path[1] == "general" or FrameFonts(path[1]) end
    return #path == 3 and path[2] == "fontStyle" and FrameFonts(path[1])
end

-- Diff only known settings roots. Metadata, migrations and session caches never
-- become variant fields. Numeric table keys retain their type in saved patches.
-- The copy of Blizzard's layout is keyed by its setting numbers from zero up,
-- which no path can name: it is no field, and an import review lists it whole.
function Fields.Diff(before, after, limit, scope)
    limit = math.min(8192, limit or 512)
    local patch, path, failed, skipped = {}, {}, false, 0
    local function Visit(a,b,depth)
        if failed or path[depth] == "blizzardEditModeSnapshot" or Fields.Equal(a,b) then return end
        if depth > 12 or #patch >= limit then failed=true
            return end
        -- Both frame overrides and swing bars can add or remove font and non-font settings together.
        if scope == "review" and depth == 2 and (a == nil or b == nil) and type(a or b) == "table" and next(a or b)
            and Fields.ReviewFontGroup(path[1], path[2]) then
            a, b = a or {}, b or {}
        end
        if type(a) == "table" and type(b) == "table" then
            local keys = {}
            for key in pairs(a) do keys[key]=true end
            for key in pairs(b) do keys[key]=true end
            for key in pairs(keys) do
                if Key(key) and not Private(key) then
                    path[depth+1]=key
                    Visit(a[key],b[key],depth+1)
                    path[depth+1]=nil
                elseif not Key(key) and not Fields.Equal(a[key],b[key]) then
                    -- A change under a key a field path cannot name (an enum
                    -- zero, a long string) is counted, never dropped silently.
                    skipped = skipped + 1
                end
            end
        elseif depth >= 2 then
            local value, valid = Fields.Copy(b)
            if not valid then failed=true
                return end
            patch[#patch+1] = { path=Fields.Copy(path), value=value, remove=b==nil }
        end
    end
    for root in pairs(ROOTS) do
        path[1]=root
        if SCALAR_ROOTS[root] then
            local a, b = before[root], after[root]
            if a ~= b and type(a) ~= "table" and type(b) ~= "table" and (b == nil or Scalar(b)) then
                patch[#patch+1] = { path={ root }, value=b, remove=b==nil }
            end
        elseif IncludesRoot(root, scope) then
            Visit(before[root] or {}, after[root] or {}, 1)
        end
    end
    if failed then return nil, "variant exceeds field limits" end
    local clean, why = Fields.ValidatePatch(patch, limit, scope)
    return clean, why, skipped
end

function Fields.Overlaps(path, other)
    for i = 1, math.min(#path,#other) do if path[i] ~= other[i] then return false end end
    return true
end
