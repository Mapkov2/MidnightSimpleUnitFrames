local _, MSUF = ...
local M = MSUF.MSUF2
-- Which saved settings are a look (Unit Frames and Group Frames > All frames > look cards). A look is appearance only: textures,
-- colors and color rules, shape, borders, gloss, gradients, fonts, text formats and their places inside the frame, portrait,
-- power bar, castbar and status icon look, aura icon look, extra textures, opacity. Everything else stays: where a frame is
-- and how big, the order of groups, castbar place and size, when a frame or a feature shows, clicks and tooltips, aura
-- filters, blacklists, tracked spells and custom containers, Edit Mode and menu data, profile bookkeeping.
-- Started from the unit copy categories (Model_UnitCopy), the group copy, the Frame Defaults fields and the owner registry of
-- profile.general (State/MSUF_ProfileFields.lua: owner "profile" keeps, the color owners are look).
-- Each family lists lines "look|keep|walk <Lua patterns>" matched against the key path below the family's root, the first
-- match wins. A table whose path no pattern names (or "walk" names) is walked into; a value no pattern names is kept and
-- fails tools/tests/menu_looks_smoke.lua. "@owner" tests the general owner registry. On/off switches of a frame part (power
-- bar, tooltips) are keep: a look never turns anything on or off, status icons and indicators included (only text
-- switches such as showName, showHPText follow it). Power bar heights are size: kept. Group frames also keep their font
-- sizes and outline ("Size, position and font stay").
-- A display's switch and its per-field ownership stay together, even when the preset has no local value.
local DISPLAY_RULES = [[
keep ^barStyle%.unitDispel ^barStyle%.hlDispel ^barStyle%.dispel
keep %f[%a]enableAbsorbBar$ %f[%a]absorbTextMode$ %f[%a]healAbsorbEnabled$ %f[%a]healPredEnabled$ %f[%a]healPredAllHealers$ %f[%a]tempMaxHealthEnabled$
keep %f[%a]overAbsorbOverlay$ %f[%a]fullHealthAbsorbStripe$ %f[%a]showSelfHealPrediction$
keep %f[%a]aggroOutlineMode$ %f[%a]purgeOutlineMode$ %f[%a]bossTargetOutlineMode$ %f[%a]bossTargetHighlightEnabled$
keep ^highlightEnabled$ ^aggroEnabled$ ^hlFocusEnabled$ ^healerManaEnabled$ ^showPetXPBar$ ^nameBarEnabled$
]]
-- A cold repair can enable bars from the old duration settings when the switch is absent.
local GROUP_AURA_BARS = MSUF.Client.IsRetail and [[
keep ^auras%.buff%.showDurationBar$ ^auras%.buff%.durationBarDisplay$ ^auras%.debuff%.showDurationBar$ ^auras%.debuff%.durationBarDisplay$
keep ^auras%.%a+%.showAuraBars$ ^auras%.%a+%.auraBarStyle%.growth$ ^auras%.%a+%.auraBarStyle%.combineDebuffs$
walk ^auras%.%a+%.auraBarStyle$
]] or ""
local UNIT_AURA_BARS = MSUF.Client.IsRetail and [[
keep ShowAuraBars$ AuraBarStyle%.combineDebuffs$ ShowDurationBar$ DurationBarDisplay$
walk AuraBarStyle$
]] or ""
M.LookRules = {
    roots = {
        player = "unit", target = "unit", targettarget = "unit", focus = "unit", focustarget = "unit", pet = "unit",
        pettarget = "unit", boss = "unit", arena = "unit",
        gf_party = "group", gf_raid = "group", gf_mythicraid = "group", gf_priority = "group",
        general = "general", bars = "bars", auras3 = "auras3",
    },
    -- On "All groups" a look changes the group roots and these keys only.
    groupShared = { bars = { roundedGroupFrames = true, slantedGroupFrames = true } },
    root = [[
keep ^_ ^gameplay$ ^swingTimers$ ^auras2$ ^classPowerPerSpec$ ^classPowerPresets$ ^profileVariants$ ^suiteModules$
look ^classColors$ ^npcColors$ ^shortenNames$
]],
    unit = DISPLAY_RULES .. [[
keep ^unitDispel ^dispel ^hlDispel ^hlOverride$
walk ^barStyle$
keep ^powerBarHeight$ ^leaderIcon$ ^assistIcon$ ^roleIcon$ ^roleIconShow ^raidMarker$ ^phaseIcon$ ^pvpIcon$ ^readyCheckIcon$
keep ^resurrectIcon$ ^summonIcon$ ^targetIndicator$ ^show%a*Icon$ ^show%a*Indicator$ ^showRaidMarker$ ^showGroupNumber$ ^showTrinket$
keep ^_ %._ ^enabled$ ^useBlizzardFrame$ ^loadCond
keep ^point$ ^relativePoint$ ^offsetX$ ^offsetY$ ^anchor ^screenPosition ^cooldownAnchor ^width$ ^height$ ^spacing$
keep ^bossLayout ^invertBossOrder$ ^castbar%. ^showInterrupt$ ^showInterruptSource$
keep ^powerBarDetached$ ^detachedPowerBarWidth$ ^detachedPowerBarHeight$ ^detachedPowerBarOffsetX$ ^detachedPowerBarOffsetY$
keep ^detachedPowerBarOrigin[XY]$ ^detachedPowerBarWidthMode$
keep ^detachedPowerBarAnchorMode$ ^detachedPowerBarAnchorToClassPower$ ^detachedPowerBarSyncClassPower$ ^detachedPowerOrbSize$
keep ^detachedPowerBarFrameLevelOffset$ ^portraitClickable$ ^stateIconsTestMode$ ^statusIconsTestMode$
keep ^petXPBarAnchor$ ^petXPBarOffset[XY]$ ^petXPBarWidth$ ^petXPBarSize$ ^petXPBarLayer$ ^showPowerBar$ ^showPower$
keep ^playerPowerSource$ ^petHoTs ^rightClickFocusInCombat$ ^bossTargetMultipleOnly$
look ^opacityEnabled$ ^portrait ^texLayer ^direct ^hp ^power ^detachedPowerBar ^embedPowerBar ^name ^text ^font ^boldText$ ^noOutline$
look ^health ^heal ^absorb ^overAbsorb ^fullHealthAbsorb ^tempMaxHealth ^resourceTenths$
look ^bar ^bg[RGBA]$ ^frameBarShape$ ^slanted ^reverseFill ^verticalFill ^smoothFill$ ^chunkedFill$ ^emberFill$
look ^enableGradient$ ^enablePowerGradient$ ^gradient ^alphaExclude ^hl ^highlight ^aggro ^purge
look ^oocFade ^rangeFade ^fadeInOnShow$ ^show ^status ^combatState ^eliteIcon ^incomingRes ^leader ^level ^petHappiness
look ^pvp ^raidGroupName ^raidMarker ^threat ^trinket ^tot ^shortenName ^colorHealthText ^colorPowerText ^useGlobalFontColor$ ^petXP
look ^assistIcon ^npcNameRed$ ^npcNameColor[RGB]$ ^classTextIndicator ^raceIndicator ^stanceIndicator ^rest%a+Indicator
look ^bossNumberIndicator ^bossTargetIndicator
]],
    group = DISPLAY_RULES .. [[
walk ^barStyle$
keep ^hlOverride$ ^dispel ^hlDispel ^debuffStripeEnabled$ ^auras%.blizzardDispel ^auras%.%a+%.dispel ^auras%.%a+%.showDispel
keep [Ff]ontSize$ TextSize$ fontKey$ ^font$ fontOutline$ fontMonochrome$ fontSlug$ ^powerHeight$
keep ^powerBarHeight$ ^leaderIcon$ ^assistIcon$ ^roleIcon$ ^roleIconShow ^raidMarker$ ^phaseIcon$ ^pvpIcon$ ^readyCheckIcon$
keep ^resurrectIcon$ ^summonIcon$ ^targetIndicator$ ^show%a*Icon$ ^show%a*Indicator$ ^showRaidMarker$ ^showGroupNumber$ ^levelText$
walk ^fontStyle$
keep ^powerBarEnabled$ ^powerShow%a+$ [Ss]howTooltip$
keep ^_ %._ ^enabled$ ^hideInClientScene$ ^hideInHousing$ ^hideOffline ^showPartyInRaid$ ^showPlayer$ ^showSolo$
keep ^smallRaidAsParty$ ^hideMythicGroupsFiveToEight$ ^raidManagerMode$ ^blizzardFallbackMode$ ^clickCastEnabled$ ^portraitClickable$
keep ^point$ ^relativePoint$ ^offsetX$ ^offsetY$ ^anchor ^attach ^position ^screenPosition ^centerSolo$
keep ^width$ ^height$ ^spacing$ ^unitsPerColumn$ ^maxColumns$ ^maxFrames$ ^tier ^layoutTiers ^frameScale ^scaleAt%d+$ ^scaleOver25$ ^autoScale
keep ^growth$ ^groupGrowth$ ^sort ^classOrder$ ^roleOrder$ ^playerFirstInRole$ ^collapseEmptyGroups$ ^excludeHiddenGroups$
keep ^preserveRaidGroups$ ^autoTanks$ ^powerBarDetached$ ^detachedPowerBarWidth$ ^detachedPowerBarHeight$
keep ^detachedPowerBarOffsetX$ ^detachedPowerBarOffsetY$
keep ^auras%.enabled$ ^auras%.renderer$ ^auras%.showTooltip$ ^auras%.dynamicScale$ ^auras%.profileModelRevision$
keep ^auras%.blizzardTypes ^auras%.blizzardContainer ^auras%.blizzardOrganizationType$
look ^auras%.iconZoom$ ^auras%.blizzardIconSize$ ^auras%.blizzardShowCooldownText$
keep ^auras%.%a+%.filterToken$ ^auras%.%a+%.blacklist ^auras%.%a+%.autoBlacklist ^auras%.%a+%.max$ ^auras%.%a+%.enabled$
keep ^auras%.%a+%.sortMethod$ ^auras%.%a+%.sortReverse$ ^auras%.%a+%.showTooltip$ ^auras%.%a+%.anchor$ ^auras%.%a+%.x$
keep ^auras%.%a+%.y$ ^auras%.%a+%.growth$ ^auras%.%a+%.perRow$ ^auras%.%a+%.hideBlizzardHidden$
]] .. GROUP_AURA_BARS .. [[
look ^auras%.%a+%.
keep ^privateAuras%.enabled$ ^privateAuras%.max$ ^privateAuras%.anchor$ ^privateAuras%.x$ ^privateAuras%.y$
keep ^privateAuras%.direction$
look ^privateAuras%.
keep ^spellIndicators%.specs ^spellIndicators%.spec$ ^spellIndicators%.multiSpecs ^spellIndicators%.enabled$ ^spellIndicators%.sortOrder$
walk ^spellIndicators%.style$
look ^spellIndicators%.
keep ^ciSlot ^ciCustom ^ciEnabled$
keep ^buffCoverageEnabled$ ^buffCoverageCombat$ ^buffCoverageBlessing ^buffCoverageIntellect$ ^buffCoverageSpirit$
keep ^buffCoverageStamina$ ^buffCoverageThorns ^buffCoverageWild$
keep ^targetsEnabled$ ^targetsAttach ^targetsX$ ^targetsY$ ^targetsWidth$ ^targetsHeight$ ^targetsColumns$ ^targetsSpacing$
keep ^targetsIncludePlayer$ ^healerMana[XY]$ ^healerManaWidth$ ^healerManaHeight$
look ^petsTextSize$ ^friendlyBossTextSize$
keep ^pets ^friendlyBoss
look ^opacityEnabled$ ^ci ^buffCoverage ^targets ^portrait ^health ^hp ^power ^detachedPowerBar ^embedPowerBar ^name ^text ^font ^heal ^absorb
look ^overAbsorb ^tempMaxHealth ^bar ^bg[RGBA]$ ^border ^groupBorder ^frameBarShape$ ^slanted ^reverseFill$ ^verticalFillBars$ ^smoothFill$
look ^chunkedFill$ ^gfBarMode$ ^gfDark ^gfUnified[RGB]$ ^alphaExclude ^aggro ^debuffStripe ^deadBg ^hlFocus ^target[RGB]$
look ^oocFade ^rangeFade ^offline ^fadeInOnShow$ ^show ^hideNameOnDeadOffline$ ^iconStyle$ ^useMidnightIcons$
look ^useGlobalFontColor$ ^npcNameRed$ ^npcNameColor[RGB]$ ^colorHealthText ^healerMana ^status ^threatText ^layerStatusText ^levelText ^groupNumber
look ^assistIcon ^leaderIcon ^phase ^pvpIcon ^raidMarker ^readyCheck ^resurrect ^roleIcon ^summon ^nameBar
look ^targetIndicator ^highlight ^hlAggroSize$ ^hlPrio ^enableGradient$ ^enablePowerGradient$ ^gradient ^colorPowerText
]],
    general = DISPLAY_RULES .. [[
keep ^_ %._ @profile ^unitDispel ^dispel ^hlDispel ^absorbBarColorMigrationV2$
keep ^powerBarHeight$ ^show%a*Icon$ ^show%a*Indicator$ ^showRaidMarker$ ^showGroupNumber$
look ^frameDefaults$ ^frameDefaultOverrides$
keep Backend$ TestMode$ PreviewEnabled$ ^enable%a+Castbar$ Detached$ MatchUnitWidth$ MatchWidth$ ^castbarPlayerAnchorToUtility$
keep ^castbar%a+BarHeight$ ^castbar%a+BarWidth$ ^castbarPlayerOffset[XY]$ ^castbarTargetOffset[XY]$ ^castbarFocusOffset[XY]$ ^castbarGlobal
keep ^bossCastbarHeight$ ^bossCastbarWidth$ ^bossCastbarOffset[XY]$ ^arenaCastbarHeight$ ^arenaCastbarWidth$ ^arenaCastbarOffset[XY]$
keep ^castbarHide ^castbarTimers$ ^anchorName$ ^anchorToCooldown$
keep BackendBeforeHide$ ^castbarShowLatency ^castbarShowPushback$ ^castbarShowChannelTicks$ ^castbarChannelTickSound$ ^castbarAccentLastTick$
keep ^castbar%a+ShowIcon$ ^castbarPlayerShowSpellRank$ ^kickReadyTime
look ^gcdBarOpacity$ ^showGCDBarSpell$ ^showGCDBarTime$ ^focusKickIconShape$ ^focusKickTextSize$
keep ^gcdBar ^showGCDBar$ ^focusKick ^enableFocusKickIcon$ ^kickReadyShow
keep ^unitTooltip ^unitInfoTooltipStyle$ ^disableUnitInfoTooltips$ ^tooltip ^playTargetSelectLostSounds$ ^playerResourcePingEnabled$
keep ^minimapIconDB ^showMinimapIcon$ ^showWelcomeMessage$ ^msufUiScale$ ^mapkoSkinMenus$ ^menu ^quickSetupClassBarOffered$
keep ^stateIconsTestMode$ ^characterNameParts$
look @colors @castbarColors @auraColors
look ^castbar ^bossCast ^arenaCast ^empower ^playerCastbarOverride ^font ^name ^hp ^power ^health ^heal ^absorb ^tempMaxHealth
look ^portrait ^bar ^gradient ^enableGradient$ ^enableHealthGradient$ ^enablePowerGradient$ ^overAbsorb
look ^fullHealthAbsorb ^aggro ^highlight ^bossTarget ^npc ^dark ^unified ^classBarBg ^classPowerColorOverrides
look ^classPowerBgColorOverrides ^useBarBorder$ ^useClassColors$ ^useCustomFontColor$ ^textBackdrop$ ^noOutline$ ^boldText$
look ^shortenName ^numberAbbrevStyle$ ^colorHealthText ^colorPowerText ^show ^statusIndicators%. ^combatState ^incomingRes
look ^leader ^level ^pvp ^raidGroupName ^rested ^kick ^auraFontSize$ ^rangeFade ^hlAggroSize$ ^hlPrio ^slanted ^statusIconsUseMidnightStyle$
keep ^cooldownAnchorPosition$ ^cooldownAnchorLayoutY$ ^cooldownAnchorLayoutPlayerY$ ^cooldownAnchorLayoutTargetY$
]],
    bars = [[
keep ^_ ^powerBarHeight$ ^altManaHeight$ ^altManaOffsetX$ ^altManaOffsetY$ ^altManaWidth$ ^altManaWidthMode$
keep ^classPowerAnchorToCooldown$ ^classPowerCooldownTopAnchor$ ^classPowerFrameLevelOffset$ ^classPowerHeight$
keep ^classPowerOffsetX$ ^classPowerOffsetY$ ^classPowerWidth$ ^classPowerWidthMode$ ^classPowerHide ^classPowerSyncPlayerPowerOOC$
keep ^playerHPBarAnchor$ ^playerHPBarEnabled$ ^playerHPBarFrameLevelOffset$ ^playerHPBarGap$ ^playerHPBarHeight$
keep ^playerHPBarOffsetX$ ^playerHPBarOffsetY$ ^playerHPBarWidth$ ^playerHPBarWidthMode$ ^playerHPBarOrbSize$
keep ^detachedPowerBarWidthMode$ ^staggerHeight$ ^staggerOffsetY$
keep ^classPower%a+Visibility$ ^altManaIndependentVisibility$ ^playerHPBarIndependentVisibility$ ^altManaHide ^playerHPBarHide
keep ^playerPowerIndependentVisibility$ ^playerPowerHide ^resourceExtra ^resourceMarks$ ^druid%a+Resource
keep ^classPowerShowPrediction$ ^guardianIronfurShowHashLines$ ^manaRegenPause$ ^manaGainPulse$ ^manaUpcomingCost$ ^ignorePainTimeMarker$
keep ^arcaneWindow ^chargedComboPointBg
look ^showBarBorder$
keep ^show
look ^altMana ^barBackgroundAlpha$ ^barOutline ^chunkedPowerBar$ ^classPower ^detachedPowerBar ^embedPowerBarIntoHealth$
look ^manaRegen ^playerHPBar ^powerBar ^realtimePowerText$ ^rounded ^rune ^slanted ^smoothPowerBar$
]],
    auras3 = [[
keep ^_ %._ ^enabled$ ^show%a+$ ^profileModelRevision$ ^customContainers ^customDisplays ^shared%.filters
keep ^perUnit%.[^.]+%.filters ^perUnit%.[^.]+%.overrideFilters$ ^perUnit%.[^.]+%.overrideLayout$
keep ^perUnit%.[^.]+%.overrideSharedLayout$ ^perUnit%.[^.]+%.blacklist$ ^perUnit%.[^.]+%.overrideBlacklist$
look ^perUnit%.[^.]+%.overrideStyle$ FrameEffect
keep %.buffAnchor$ %.debuffAnchor$ GroupOffset[XY]$ Growth[XY]$ %.growth$ PerRow$ %.perRow$ Layer$ Strata$ Sort
keep %.maxBuffs$ %.maxDebuffs$ %.showBuffs$ %.showDebuffs$ %.showWeaponEnchants$ %.showTooltip$ ShowTooltip$ %.showInEditMode$ %.hideBlizzard
keep %.arenaEditTogether$ %.bossEditTogether$
]] .. UNIT_AURA_BARS .. [[
look ^perUnit%.[^.]+%.layout[^.]*%. ^shared%.
]],
}
