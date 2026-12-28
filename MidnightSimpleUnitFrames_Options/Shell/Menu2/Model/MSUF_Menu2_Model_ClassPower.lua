-- Class-resource settings model: saved-value bindings, value lists and apply requests. Runtime work stays behind the
-- shared apply queue.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_ClassPower.lua"
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this file calls by their global names: required here at
-- load; the apply paths use the copies resolved in Core below.
M.RequireGlobals(FILE, {
    "MSUF_UF_NormalizeShapeAlign",
    "MSUF_UF_NormalizeDetachedPowerShape",
    "MSUF_UF_NormalizePlayerHPShape",
    "MSUF_EnsureCooldownWidthObservers",
})
-- Collaborators the apply helpers reach on every slider step: resolved once here,
-- so those paths never go through MSUF.Require / MSUF.Optional.
local Core = {
    EnsureCooldownWidthObservers = MSUF.Require("MSUF_EnsureCooldownWidthObservers", FILE),
    ApplyService = MSUF.Require("MSUF_Menu2_ApplyService", FILE),
}
local AP = M.AdvancedPage or {}

local floor = math.floor
local RefreshClassPowerInlinePreview = M.RefreshProxy()
local Bars, BoolValue, NumValue, SetValue = AP.Bars, AP.BoolValue, AP.NumValue, AP.SetValue
local ControlMeta = AP.ControlMeta
local CLASSPOWER_SETTING_KEY_BY_PATH = {
    ["visibility.independent"] = "bars.classPowerIndependentVisibility",
    ["druid_forms.caster"] = "bars.classPowerCasterVisibility",
    ["druid_forms.cat"] = "bars.classPowerCatVisibility",
    ["druid_forms.bear"] = "bars.classPowerBearVisibility",
    ["druid_forms.moonkin"] = "bars.classPowerMoonkinVisibility",
    ["druid_forms.arrangement.enabled"] = "bars.druidFormResourceLayout",
    ["druid_forms.arrangement.cat1"] = "bars.druidCatResourceOrder1",
    ["druid_forms.arrangement.cat2"] = "bars.druidCatResourceOrder2",
    ["druid_forms.arrangement.cat3"] = "bars.druidCatResourceOrder3",
    ["druid_forms.arrangement.bear1"] = "bars.druidBearResourceOrder1",
    ["druid_forms.arrangement.bear2"] = "bars.druidBearResourceOrder2",
    ["druid_forms.arrangement.gap"] = "bars.druidFormResourceGap",
    ["detached_power.visibility.independent"] = "bars.playerPowerIndependentVisibility",
    ["detached_power.visibility.out_of_combat"] = "bars.playerPowerHideOOC",
    ["detached_power.visibility.when_full"] = "bars.playerPowerHideWhenFull",
    ["detached_power.visibility.when_empty"] = "bars.playerPowerHideWhenEmpty",
    ["player_hp.visibility.independent"] = "bars.playerHPBarIndependentVisibility",
    ["player_hp.visibility.out_of_combat"] = "bars.playerHPBarHideOOC",
    ["player_hp.visibility.when_full"] = "bars.playerHPBarHideWhenFull",
    ["player_hp.visibility.when_empty"] = "bars.playerHPBarHideWhenEmpty",
    ["alternative_mana.visibility.independent"] = "bars.altManaIndependentVisibility",
    ["alternative_mana.visibility.out_of_combat"] = "bars.altManaHideOOC",
    ["alternative_mana.visibility.when_full"] = "bars.altManaHideWhenFull",
    ["alternative_mana.visibility.when_empty"] = "bars.altManaHideWhenEmpty",
    ["resource_extras.visibility.independent"] = "bars.resourceExtraIndependentVisibility",
    ["resource_extras.visibility.out_of_combat"] = "bars.resourceExtraHideOOC",
    ["alternative_mana.enabled"] = "bars.showAltMana",
    ["alternative_mana.layout.height"] = "bars.altManaHeight",
    ["alternative_mana.layout.widthMode"] = "bars.altManaWidthMode",
    ["alternative_mana.layout.width"] = "bars.altManaWidth",
    ["alternative_mana.layout.x"] = "bars.altManaOffsetX",
    ["alternative_mana.layout.y"] = "bars.altManaOffsetY",
    ["alternative_mana.smooth_fill"] = "bars.altManaSmoothFill",
    ["alternative_mana.text.enabled"] = "bars.altManaTextEnabled",
    ["alternative_mana.text.mode"] = "bars.altManaTextMode",
    ["alternative_mana.text.sep"] = "bars.altManaTextSeparator",
    ["alternative_mana.text.altManaTextHidePercentSymbol"] = "bars.altManaTextHidePercentSymbol",
    ["alternative_mana.text.anchor"] = "bars.altManaTextAnchor",
    ["alternative_mana.text.size"] = "bars.altManaTextSize",
    ["alternative_mana.text.x"] = "bars.altManaTextOffsetX",
    ["alternative_mana.text.y"] = "bars.altManaTextOffsetY",
    ["behavior.anchor"] = "bars.classPowerAnchorToCooldown",
    ["behavior.charged"] = "bars.showChargedComboPoints",
    ["behavior.ebon"] = "bars.showEbonMight",
    ["behavior.sweeping"] = "bars.showSweepingStrikes",
    ["behavior.ele"] = "bars.showEleMaelstrom",
    ["behavior.ironfur"] = "bars.showGuardianIronfur",
    ["behavior.ironfurHashes"] = "bars.guardianIronfurShowHashLines",
    ["behavior.prediction"] = "bars.classPowerShowPrediction",
    ["behavior.reverse"] = "bars.classPowerFillReverse",
    ["behavior.rune"] = "bars.runeShowTime",
    ["behavior.shadow"] = "bars.showShadowMana",
    ["behavior.smooth"] = "bars.classPowerSmoothFill",
    ["behavior.text"] = "bars.classPowerShowText",
    ["detached_power.enabled"] = "player.powerBarDetached",
    ["detached_power.layout.anchor"] = "player.detachedPowerBarAnchorToClassPower",
    ["detached_power.layout.height"] = "player.detachedPowerBarHeight",
    ["detached_power.layout.layer"] = "player.detachedPowerBarFrameLevelOffset",
    ["detached_power.layout.mode"] = "bars.detachedPowerBarWidthMode",
    ["detached_power.layout.resource_source"] = "player.playerPowerSource",
    ["detached_power.layout.orbSize"] = "player.detachedPowerOrbSize",
    ["detached_power.layout.smooth_fill"] = "player.powerSmoothFill",
    ["detached_power.layout.sync"] = "player.detachedPowerBarSyncClassPower",
    ["detached_power.layout.width"] = "player.detachedPowerBarWidth",
    ["detached_power.layout.x"] = "player.detachedPowerBarOffsetX",
    ["detached_power.layout.y"] = "player.detachedPowerBarOffsetY",
    ["detached_power.text.center"] = "player.powerTextCenter",
    ["detached_power.text.layer"] = "player.powerTextLayer",
    ["detached_power.text.left"] = "player.powerTextLeft",
    ["detached_power.text.onBar"] = "player.detachedPowerBarTextOnBar",
    ["detached_power.text.powerTextCenterHidePercentSymbol"] = "player.powerTextCenterHidePercentSymbol",
    ["detached_power.text.powerTextLeftHidePercentSymbol"] = "player.powerTextLeftHidePercentSymbol",
    ["detached_power.text.powerTextRightHidePercentSymbol"] = "player.powerTextRightHidePercentSymbol",
    ["detached_power.text.right"] = "player.powerTextRight",
    ["detached_power.text.sep"] = "player.powerTextSeparator",
    ["detached_power.text.x"] = "player.powerOffsetX",
    ["detached_power.text.y"] = "player.powerOffsetY",
    ["detached_power.textures.outline"] = "bars.detachedPowerBarOutline",
    ["layout.enabled"] = "bars.showClassPower",
    ["layout.height"] = "bars.classPowerHeight",
    ["layout.level"] = "bars.classPowerFrameLevelOffset",
    ["layout.shape"] = "bars.classPowerShape",
    ["layout.shape_alignment"] = "bars.classPowerShapeAlign",
    ["layout.width"] = "bars.classPowerWidth",
    ["layout.widthMode"] = "bars.classPowerWidthMode",
    ["layout.x"] = "bars.classPowerOffsetX",
    ["layout.y"] = "bars.classPowerOffsetY",
    ["player_hp.enabled"] = "bars.playerHPBarEnabled",
    ["player_hp.layout.anchor"] = "bars.playerHPBarAnchor",
    ["player_hp.layout.gap"] = "bars.playerHPBarGap",
    ["player_hp.layout.height"] = "bars.playerHPBarHeight",
    ["player_hp.layout.layer"] = "bars.playerHPBarFrameLevelOffset",
    ["player_hp.layout.manualWidth"] = "bars.playerHPBarWidth",
    ["player_hp.layout.orbSize"] = "bars.playerHPBarOrbSize",
    ["player_hp.layout.shape"] = "bars.playerHPBarShape",
    ["player_hp.layout.smooth"] = "bars.playerHPBarSmoothFill",
    ["player_hp.layout.widthMode"] = "bars.playerHPBarWidthMode",
    ["player_hp.layout.x"] = "bars.playerHPBarOffsetX",
    ["player_hp.layout.y"] = "bars.playerHPBarOffsetY",
    ["player_hp.text.center"] = "bars.playerHPBarTextCenter",
    ["player_hp.text.enabled"] = "bars.playerHPBarTextEnabled",
    ["player_hp.text.left"] = "bars.playerHPBarTextLeft",
    ["player_hp.text.playerHPBarTextCenterHidePercentSymbol"] = "bars.playerHPBarTextCenterHidePercentSymbol",
    ["player_hp.text.playerHPBarTextLeftHidePercentSymbol"] = "bars.playerHPBarTextLeftHidePercentSymbol",
    ["player_hp.text.playerHPBarTextRightHidePercentSymbol"] = "bars.playerHPBarTextRightHidePercentSymbol",
    ["player_hp.text.reverse"] = "bars.playerHPBarTextReverse",
    ["player_hp.text.right"] = "bars.playerHPBarTextRight",
    ["player_hp.text.sep"] = "bars.playerHPBarTextSeparator",
    ["player_hp.text.size"] = "bars.playerHPBarTextSize",
    ["player_hp.text.use_player_text"] = "bars.playerHPBarUsePlayerText",
    ["player_hp.text.x"] = "bars.playerHPBarTextOffsetX",
    ["player_hp.text.y"] = "bars.playerHPBarTextOffsetY",
    ["player_hp.textures.bg"] = "bars.playerHPBarBgTexture",
    ["player_hp.textures.bgAlpha"] = "bars.playerHPBarBgAlpha",
    ["player_hp.textures.color"] = "bars.playerHPBarColorMode",
    ["player_hp.textures.fg"] = "bars.playerHPBarTexture",
    ["player_hp.textures.outline"] = "bars.playerHPBarOutline",
    ["style.opacity.bg"] = "bars.classPowerBgAlpha",
    ["style.opacity.chargedBgAlpha"] = "bars.chargedComboPointBgAlpha",
    ["style.opacity.empty"] = "bars.classPowerEmptyAlpha",
    ["style.opacity.filled"] = "bars.classPowerFilledAlpha",
    ["style.pips.gap"] = "bars.classPowerGap",
    ["style.pips.outline"] = "bars.classPowerOutline",
    ["style.pips.separator"] = "bars.classPowerTickWidth",
    ["style.resources.bgTex"] = "bars.classPowerBgTexture",
    ["style.resources.chargedBg"] = "bars.chargedComboPointBgMode",
    ["style.resources.color"] = "bars.classPowerColorByType",
    ["style.resources.comboColor"] = "bars.classPowerComboPointColorMode",
    ["style.resources.fgTex"] = "bars.classPowerTexture",
    ["style.text.mode"] = "bars.classPowerTextMode",
    ["style.text.font"] = "bars.classPowerFontSize",
    ["style.text.layer"] = "bars.classPowerTextLayer",
    ["style.text.textAnchor"] = "bars.classPowerTextAlign",
    ["style.text.textX"] = "bars.classPowerTextOffsetX",
    ["style.text.textY"] = "bars.classPowerTextOffsetY",
    ["visibility.out_of_combat"] = "bars.classPowerHideOOC",
    ["visibility.sync_player_power_ooc"] = "bars.classPowerSyncPlayerPowerOOC",
    ["visibility.when_empty"] = "bars.classPowerHideWhenEmpty",
    ["visibility.when_full"] = "bars.classPowerHideWhenFull",
}
local CLASSPOWER_ACTION_KEY_BY_PATH = {
    ["quick_setup.class_bar"] = "class_power_quick_setup",
}
local CLASSPOWER_DYNAMIC_SETTING_KEYS_BY_PATH = {
    ["detached_power.text.size"] = {
        "player.powerFontSize", "player.powerTextLeftFontSize", "player.powerTextCenterFontSize", "player.powerTextRightFontSize",
    },
    ["detached_power.text.preset"] = { "player.showPowerText", "player.powerTextMode" },
    ["detached_power.text.outline"] = {
        "player.fontOverride", "player.boldText", "player.noOutline",
    },
    ["detached_power.text.slot_offset.x"] = {
        "player.powerTextLeftOffsetX", "player.powerTextCenterOffsetX", "player.powerTextRightOffsetX",
    },
    ["detached_power.text.slot_offset.y"] = {
        "player.powerTextLeftOffsetY", "player.powerTextCenterOffsetY", "player.powerTextRightOffsetY",
    },
}
local function Meta(path, classification, exact)
    exact = type(exact) == "table" and exact or {}
    if exact.settingKey == nil then exact.settingKey = CLASSPOWER_SETTING_KEY_BY_PATH[path] end
    if exact.actionKey == nil then exact.actionKey = CLASSPOWER_ACTION_KEY_BY_PATH[path] end
    if exact.settingKey == nil and exact.actionKey == nil and CLASSPOWER_DYNAMIC_SETTING_KEYS_BY_PATH[path] then
        exact.searchSettingKeys = CLASSPOWER_DYNAMIC_SETTING_KEYS_BY_PATH[path]
    end
    return ControlMeta("classpower", "advanced", path, classification, M.ClassPowerWorkspace.Decorate(exact, path))
end
local CPPreview = M.ClassPowerPreview or {}
local APPLY_CLASSPOWER_GENERAL = { preview = true, applyAll = false, classpower = true, classpowerApplied = true }
local CLASSPOWER_FULL = { full = true, cdm = true }
local CLASSPOWER_VISUALS = { visuals = true }
local CLASSPOWER_SMOOTH = { visuals = true, events = true }
local CLASSPOWER_TEXT = { fonts = true, text = true }
local CLASSPOWER_QUICK_RUNTIME = { full = true, cdm = true, playerHP = true, anchor = true, syncNow = false }
local CLASSPOWER_QUICK_FLAGS = { unit = "player", preview = true, applyAll = false, power = true, classpower = true, classpowerApplied = true }
local function ApplyClassPowerRuntime(reason, runtime, flags)
    RefreshClassPowerInlinePreview()
    return Core.ApplyService.RequestClassPowerDomains(reason or "MSUF2_CLASSPOWER", runtime, flags or APPLY_CLASSPOWER_GENERAL)
end
local function ApplyClassPower() ApplyClassPowerRuntime("MSUF2_CLASSPOWER", CLASSPOWER_FULL, APPLY_CLASSPOWER_GENERAL) end
-- The Class Resource switch and its width mode also recompile the player's frame: its detached power bar takes the predicted class
-- width (UF_Config ClassPowerFallbackWidth) while no class bar is live.
local CLASSPOWER_SOURCE_FLAGS = { unit = "player", preview = true, applyAll = false, power = true, classpower = true, classpowerApplied = true }
local function ApplyClassPowerSource()
    Core.EnsureCooldownWidthObservers(true)
    ApplyClassPowerRuntime("MSUF2_CLASSPOWER", CLASSPOWER_FULL, CLASSPOWER_SOURCE_FLAGS)
end
local function ApplyClassPowerVisuals() ApplyClassPowerRuntime("MSUF2_CLASSPOWER_VISUALS", CLASSPOWER_VISUALS, APPLY_CLASSPOWER_GENERAL) end
local function ApplyClassPowerSmoothing() ApplyClassPowerRuntime("MSUF2_CLASSPOWER_SMOOTH", CLASSPOWER_SMOOTH, APPLY_CLASSPOWER_GENERAL) end
local function ApplyClassPowerText() ApplyClassPowerRuntime("MSUF2_CLASSPOWER_TEXT", CLASSPOWER_TEXT, APPLY_CLASSPOWER_GENERAL) end
local TextureValues = M.StatusBarTextureItems
local VT, VTP = M.ValueTextList, M.ValueTextPairs
local NormalizeClassPowerShape = CPPreview.NormalizeClassShape
local NormalizeClassPowerShapeAlign = MSUF.Require("MSUF_UF_NormalizeShapeAlign", FILE)
local NormalizeDetachedPowerShape = MSUF.Require("MSUF_UF_NormalizeDetachedPowerShape", FILE)
local NormalizePlayerHPShape = MSUF.Require("MSUF_UF_NormalizePlayerHPShape", FILE)
local function ResolvePlayerHPShape(bars, db)
    local value = NormalizePlayerHPShape(bars and bars.playerHPBarShape)
    if value ~= "FOLLOW_POWER" then return CPPreview.ResolvePowerShape(value) end
    local player = db and db.player or nil
    if not (player and player.powerBarDetached == true) then return "BAR" end
    return CPPreview.ResolvePowerShape(player.detachedPowerBarShape or "BAR", bars and bars.classPowerShape)
end
local DETACHED_POWER_TEXT_PRESET_VALUES = VTP("OFF=Off|CURRENT=Current|CURMAX=Current / Max|PERCENT=Percent|CURPERCENT=Current + Percent|"
    .. "CURMAXPERCENT=Current / Max + Percent|CUSTOM=Custom Slots")
local CLASS_POWER_TEXT_MODE_VALUES = VTP("AUTO=Automatic (resource default)|CURRENT=Current|MAX=Maximum|CURMAX=Current / Maximum"
    .. (MSUF.Client.IsRetail and not MSUF.Client.IsForever and "|STAGGER_PERCENT=Stagger (percent of max health)" or ""))
local DETACHED_POWER_TEXT_OUTLINE_VALUES = VTP "OUTLINE=Outline|THICKOUTLINE=Thick Outline|NONE=None"
local PLAYER_HP_ANCHOR_VALUES = VTP("CLASS_TOP=Above Class Resource|CLASS_BOTTOM=Below Class Resource|POWER_TOP=Above Player Power|"
    .. "POWER_BOTTOM=Below Player Power")
local PLAYER_HP_WIDTH_VALUES = VTP "class=Class Resource|power=Player Power|player=Player Frame|custom=Custom"
local ALT_MANA_WIDTH_VALUES = VTP "player=Player Frame|custom=Custom"
local PLAYER_HP_SHAPE_VALUES = VTP "BAR=Bar|FOLLOW_POWER=Follow Player Power|ROUND=Round|CRYSTAL=Crystal|ORB=Orb"
local PLAYER_HP_COLOR_VALUES = VTP "GLOBAL=Global|CLASS=Class Color|DARK=Dark Mode|GRADIENT=Health gradient"
local PLAYER_HP_TEXT_VALUES = VTP("HEALTHLABEL=Health Label|CUSTOMTEXT=Custom Text|" ..
    "PERCENT=Percent|CURRENT=Current|MAX=Max|DEFICIT=Deficit|CURMAX=Current / Max|CURPERCENT=Current / Percent|"
    .. "CURMAXPERCENT=Current / Max / Percent|MAXPERCENT=Max / Percent|PERCENTCUR=Percent / Current|PERCENTMAX=Percent / Max|"
    .. "PERCENTCURMAX=Percent / Current / Max|NONE=None")
local DETACHED_POWER_SLOT_VALUES = VTP("POWERLABEL=Power Label|SHORTLABEL=Short Label|CUSTOMTEXT=Custom Text|" ..
    "CURRENT=Current|MAX=Max|CURMAX=Current / Max|PERCENT=Percent|CURPERCENT=Current / Percent|"
    .. "CURMAXPERCENT=Current / Max / Percent|NONE=None")
local DETACHED_POWER_SEPARATORS = VT("", "space", "-", "-", "/", "/", "\\", "\\", "|", "|", "<", "<", ">", ">", "~", "~", ":", ":")
local TEXT_SLOT_VALUES = VT("left", "Left", "center", "Center", "right", "Right")
local DETACHED_POWER_TEXT_PRESETS = M.KeySetFromWords "CURRENT CURMAX PERCENT CURPERCENT CURMAXPERCENT"
local CLASS_POWER_PREVIEW_SPECS = {
    { key = "deathknight_runes", specIndex = 1, label = "Death Knight - Runes", token = "RUNES", mode = "rune", segments = 6, value = 3,
        previewText = "3", runeDuration = 10 },
    --- Devourer's Soul Fragment maximum is talent-dependent and far above the
    --- ten-pip ceiling, so the live bar is one continuous fill whose fragment
    --- boundaries are drawn as separator notches. `fragments` previews that
    --- division at a representative maximum.
    { key = "demonhunter_devourer", specIndex = 3,
        label = "Demon Hunter - Soul Fragments", token = "SOUL_FRAGMENTS", mode = "aura_single", segments = 1, value = 0.5,
        previewText = "20", fragments = 40 },
    { key = "demonhunter_vengeance", specIndex = 2,
        label = "Demon Hunter - Vengeance Fragments", token = "SOUL_FRAGMENTS_VENG", mode = "aura_segmented", segments = 6, value = 4, previewText = "4 / 6" },
    { key = "druid_feral", specIndex = 2, primaryPower = 3,
        label = "Druid - Feral Combo Points", token = "COMBO_POINTS", mode = "segmented", segments = 5, value = 3, previewText = "3" },
    { key = "druid_guardian", specIndex = 3, primaryPower = 1,
        label = "Druid - Guardian Ironfur", token = "IRONFUR", mode = "ironfur", segments = 1, value = 0.72, previewText = "3" },
    { key = "druid_balance", specIndex = 1,
        primaryPower = MSUF.Client.IsRetail and not MSUF.Client.IsForever and 8 or 0,
        label = "Druid - Balance (no class bar)", mode = "none", enabled = false },
    { key = "evoker_essence", specIndex = 1, label = "Evoker - Essence", token = "ESSENCE", mode = "segmented", segments = 6, value = 4, previewText = "4" },
    { key = "evoker_augmentation_ebon", specIndex = 3, label = "Evoker - Augmentation Ebon Might", token = "ESSENCE", mode = "segmented", segments = 6,
        value = 4, previewText = "4",
        secondaryTimer = { token = "EBON_MIGHT", mode = "timer_bar", segments = 1, value = 0.6, previewText = "12.0", nativeDurationText = true } },
    { key = "hunter_survival_tip", specIndex = 3,
        label = "Hunter - Survival Tip of the Spear", token = "TIP_OF_THE_SPEAR", mode = "aura_segmented", segments = 3, value = 2, previewText = "2" },
    { key = "mage_arcane", specIndex = 1,
        label = "Mage - Arcane Charges", token = "ARCANE_CHARGES", mode = "segmented", segments = 4, value = 3, previewText = "3" },
    { key = "mage_frost", specIndex = 3,
        label = "Mage - Frost Icicles", token = "ICICLES", mode = "aura_segmented", segments = 5, value = 3, previewText = "3" },
    { key = "monk_brewmaster", specIndex = 1, label = "Monk - Brewmaster Stagger", token = "STAGGER_YELLOW", mode = "stagger", segments = 1,
        value = 0.42, previewText = "14K" },
    { key = "monk_windwalker", specIndex = 3, label = "Monk - Windwalker Chi", token = "CHI", mode = "segmented", segments = 6, value = 4, previewText = "4" },
    { key = "paladin_holy_power", specIndex = 1,
        label = "Paladin - Holy Power", token = "HOLY_POWER", mode = "segmented", segments = 5, value = 3, previewText = "3" },
    { key = "priest_shadow", specIndex = 3, label = "Priest - Shadow Insanity", token = "INSANITY", mode = "continuous", segments = 1, value = 0.62,
        previewText = "62 / 100" },
    { key = "rogue_combo", specIndex = 1,
        label = "Rogue - Combo Points", token = "COMBO_POINTS", mode = "segmented", segments = 7, value = 5, previewText = "5",
        chargedSlots = { [1] = true, [2] = true } },
    { key = "shaman_elemental", specIndex = 1,
        label = "Shaman - Elemental Maelstrom", token = "MAELSTROM_POWER", mode = "continuous", segments = 1, value = 0.68,
        previewText = "68 / 100" },
    { key = "shaman_enhancement", specIndex = 2,
        label = "Shaman - Enhancement Maelstrom Weapon", token = "MAELSTROM", mode = "aura_segmented", segments = 10, value = 7, previewText = "7",
        threshold = 5, thresholdToken = "MAELSTROM_ABOVE_5" },
    { key = "warlock_soul_shards", specIndex = 1,
        label = "Warlock - Soul Shards", token = "SOUL_SHARDS", mode = "segmented", segments = 5, value = 3, previewText = "3" },
    { key = "warlock_destruction", specIndex = 3, label = "Warlock - Destruction Soul Shards", token = "SOUL_SHARDS", mode = "fractional", segments = 5,
        value = 3.4, previewText = "3.4" },
    { key = "warrior_whirlwind", specIndex = 2,
        label = "Warrior - Whirlwind Stacks", token = "WHIRLWIND", mode = "aura_segmented", segments = 4, value = 2, previewText = "2" },
    { key = "warrior_sweeping", specIndex = 1,
        label = "Warrior - Sweeping Strikes", token = "SWEEPING_STRIKES", mode = "aura_segmented", segments = 18, value = 12, previewText = "12" },
}
-- Preview the active provider's resources, including its Classic variants.
if MSUF.Client.IsMists then
    local replacements = {
        druid_balance = { token = "ECLIPSE_SOLAR", label = "Druid - Eclipse", mode = "continuous", segments = 1, value = 0.65,
            previewText = "65", enabled = true },
        mage_arcane = { mode = "aura_segmented" },
        monk_windwalker = { label = "Monk - Chi", segments = 5, value = 3, previewText = "3" },
        priest_shadow = { label = "Priest - Shadow Orbs", token = "SHADOW_ORBS", mode = "segmented", segments = 3, value = 2, previewText = "2" },
        warlock_soul_shards = { segments = 4 },
        warlock_destruction = { label = "Warlock - Burning Embers", token = "BURNING_EMBERS", segments = 4, value = 2.4, previewText = "2.4" },
    }
    for _, spec in ipairs(CLASS_POWER_PREVIEW_SPECS) do
        for key, value in pairs(replacements[spec.key] or {}) do spec[key] = value end
    end
    CLASS_POWER_PREVIEW_SPECS[#CLASS_POWER_PREVIEW_SPECS + 1] = {
        key = "warlock_demonic_fury", specIndex = 2, label = "Warlock - Demonic Fury", token = "DEMONIC_FURY",
        mode = "continuous", segments = 1, value = 0.65, previewText = "650 / 1000",
    }
end
if MSUF.Client.SupportsClassResource and not MSUF.Client.SupportsClassResource("CHARGED") then
    for _, spec in ipairs(CLASS_POWER_PREVIEW_SPECS) do
        if spec.key == "rogue_combo" then
            spec.segments, spec.value, spec.previewText, spec.chargedSlots = 5, 3, "3", nil
        end
    end
end
local CLASS_POWER_PREVIEW_BY_KEY = {}
local CLASS_POWER_PREVIEW_VALUES = {}
for i = 1, #CLASS_POWER_PREVIEW_SPECS do
    local spec = CLASS_POWER_PREVIEW_SPECS[i]
    if not MSUF.Client.SupportsClassResource or MSUF.Client.SupportsClassResource(spec.token or "NO_CLASS_BAR") then
        CLASS_POWER_PREVIEW_BY_KEY[spec.key] = spec
        CLASS_POWER_PREVIEW_VALUES[#CLASS_POWER_PREVIEW_VALUES + 1] = { value = spec.key, text = spec.label }
    end
end
local function NormalizeClassPowerPreviewSpecKey(key)
    key = tostring(key or "rogue_combo")
    return CLASS_POWER_PREVIEW_BY_KEY[key] and key or "rogue_combo"
end
local CLASS_POWER_PREVIEW_CLASS_BY_PREFIX = { deathknight = "DEATHKNIGHT", demonhunter = "DEMONHUNTER", druid = "DRUID", evoker = "EVOKER", hunter = "HUNTER",
    mage = "MAGE", monk = "MONK", paladin = "PALADIN", priest = "PRIEST", rogue = "ROGUE", shaman = "SHAMAN", warlock = "WARLOCK", warrior = "WARRIOR" }
local function ClassPowerPreviewClassTokenForSpec(spec)
    if spec and spec.classToken then return tostring(spec.classToken):upper() end
    if spec and spec.class then return tostring(spec.class):upper() end
    local key = tostring(spec and spec.key or M.GetClassPowerPreviewSpecKey())
    local prefix = key:match("^([^_]+)")
    return prefix and CLASS_POWER_PREVIEW_CLASS_BY_PREFIX[prefix] or nil
end
-- The character's own class resource, as the game shows it: the runtime resolver picks it from class, spec, form,
-- talents and the resource options, and the list above only supplies the preview counts. A spec without a class
-- resource shows its class's plain segmented sample (a Druid's combo points), else the saved pick: the part keeps a
-- bar to place and edit in the preview. Option-gated samples (Whirlwind, Sweeping Strikes) would draw nothing.
local PLAYER_CLASS = select(2, UnitClass("player"))
-- A resource the list has no sample for: the scene still draws the class's own resource, with these counts.
local OWN_RESOURCE = { key = "player", mode = "segmented", segments = 5, value = 3, classToken = PLAYER_CLASS }
-- The class's sample with this token (nil: a plain segmented one), the spec's own first; anyClass: another class's.
local function ClassSample(token, spec, anyClass)
    local first
    for _, entry in ipairs(CLASS_POWER_PREVIEW_SPECS) do
        if (token and entry.token == token or not token and entry.mode == "segmented") and CLASS_POWER_PREVIEW_BY_KEY[entry.key]
            and (anyClass or ClassPowerPreviewClassTokenForSpec(entry) == PLAYER_CLASS) then
            if entry.specIndex == spec then return entry end
            first = first or entry
        end
    end
    return first
end
local function PlayerClassPowerPreviewSpec()
    local builders = MSUF.CPBuilders
    local resolve = builders and builders.ClassPowerType
    if not (resolve and PLAYER_CLASS) then return nil end
    local K = MSUF.Require("MSUF_CP_CONST", FILE)
    local power, mode = resolve()
    local spec = builders.Spec and builders.Spec()
    if power == nil or mode == K.CPK.MODE.NONE then return ClassSample(nil, spec) end
    local token = power == K.PT_STAGGER and "STAGGER_YELLOW" or K.CLASS_COLOR_TOKENS[power] or K.POWER_TYPE_TOKENS[power] or power
    -- Mists Balance draws its Eclipse bar, which the list samples under the solar token.
    if token == "BALANCE" then token = "ECLIPSE_SOLAR" end
    -- A resource only another class samples: that sample; one nobody samples: the class's own (OWN_RESOURCE).
    local first = ClassSample(token, spec) or ClassSample(token, nil, true)
    if first then return first end
    OWN_RESOURCE.specIndex = spec or 1
    return OWN_RESOURCE
end
function M.GetClassPowerPreviewSpecKey() return NormalizeClassPowerPreviewSpecKey(M._msuf2ClassPowerPreviewSpecKey or "rogue_combo") end
-- An explicit pick (a test, a tool) wins; otherwise the preview shows the character's own resource.
function M.GetClassPowerPreviewSpec()
    if M._msuf2ClassPowerPreviewSpecKey == nil then
        local own = PlayerClassPowerPreviewSpec()
        if own then return own end
    end
    return CLASS_POWER_PREVIEW_BY_KEY[M.GetClassPowerPreviewSpecKey()]
end
function M.GetClassPowerPreviewClassToken() return ClassPowerPreviewClassTokenForSpec(M.GetClassPowerPreviewSpec()) end
M.ClassPowerPreviewClassTokenForSpec = ClassPowerPreviewClassTokenForSpec
M.ClassPowerPreviewSpecValues = CLASS_POWER_PREVIEW_VALUES
M.ClassPowerPreviewSpecs = CLASS_POWER_PREVIEW_BY_KEY
RefreshClassPowerInlinePreview = RefreshClassPowerInlinePreview(function()
    local preview = M._msuf2ClassPowerInlinePreview
    if preview and preview.Refresh then preview:Refresh() end
end)
local APPLY_DETACHED_POWER = { preview = true, power = true, detachedPowerBar = true, applyAll = false, unit = "player", classpowerApplied = true }
local APPLY_DETACHED_POWER_TEXT = { preview = true, power = true, text = true, fonts = true, applyAll = false, unit = "player", classpowerApplied = true }
-- detachedPowerBarWidthMode lives in the shared bars table and is compiled for
-- Player, Target, and Focus. Route only this global control through the
-- all-Power cold path; the remaining controls on this page stay Player-scoped.
local APPLY_DETACHED_POWER_WIDTH_MODE = { preview = true, power = true, applyAll = false, classpowerApplied = true }
local APPLY_PLAYER_HP = { preview = true, applyAll = false, classpower = true, classpowerApplied = true }
local CP_APPLY_DETACHED_POWER = { anchor = true, cdm = true, playerHP = true, syncNow = false }
local CP_APPLY_PLAYER_HP = { playerHP = true }
local CP_APPLY_PLAYER_HP_TEXTURES = { playerHPTextures = true }

local function ApplyClassPowerPage(reason, flags, runtime)
    RefreshClassPowerInlinePreview()
    return Core.ApplyService.RequestClassPowerDomains(reason or "MSUF2_CLASSPOWER_PAGE", runtime, flags)
end
local function ApplyDetachedPowerBar() ApplyClassPowerPage("MSUF2_DETACHED_POWER_BAR", APPLY_DETACHED_POWER, CP_APPLY_DETACHED_POWER) end
local function ApplyDetachedPowerSource()
    Core.EnsureCooldownWidthObservers(true)
    ApplyDetachedPowerBar()
end
local function ApplyDetachedPowerWidthMode()
    Core.EnsureCooldownWidthObservers(true)
    ApplyClassPowerPage("MSUF2_DETACHED_POWER_WIDTH_MODE", APPLY_DETACHED_POWER_WIDTH_MODE, CP_APPLY_DETACHED_POWER)
end
-- Quick Setup also writes the width mode that Target and Focus share.
local function QuickRefreshAll(reason)
    ApplyDetachedPowerWidthMode()
    return Core.ApplyService.RequestClassPowerDomains(reason or "ClassPowerQuickSetup", CLASSPOWER_QUICK_RUNTIME, CLASSPOWER_QUICK_FLAGS)
end
--- Forward declaration: the smoothing handler below runs before the accessor
--- is defined further down, so the name has to exist as a local first.
local Player
local function ApplyDetachedPlayerPowerSmoothing()
    local player = Player()
    if player.powerSmoothFill == true then player.powerChunkedFill = false end
    RefreshClassPowerInlinePreview()
    M.RequestUnitDomains("player", "MSUF2_CLASSPOWER_PLAYER_POWER_SMOOTH", {
        preview = true, applyAll = false, power = true, classpowerApplied = true,
    })
end
local function ApplyDetachedPowerText()
    local db = M.EnsureDB()
    if db and db.player then
        db.player.hpPowerTextOverride = nil
        if type(M.SyncDirectPowerTextOffsets) == "function" then M.SyncDirectPowerTextOffsets(db.player) end
    end
    ApplyClassPowerPage("MSUF2_DETACHED_POWER_TEXT", APPLY_DETACHED_POWER_TEXT, CP_APPLY_PLAYER_HP)
end
local function ApplyDetachedPowerBarOutline()
    Core.ApplyService.RequestBarOutline("MSUF2_DETACHED_POWER_OUTLINE", "player")
    ApplyDetachedPowerBar()
end
local function ApplyPlayerHPBar() ApplyClassPowerPage("MSUF2_CLASSPOWER_PLAYER_HP", APPLY_PLAYER_HP, CP_APPLY_PLAYER_HP) end
local function ApplyPlayerHPTextures() ApplyClassPowerPage("MSUF2_CLASSPOWER_PLAYER_HP_TEXTURES", APPLY_PLAYER_HP, CP_APPLY_PLAYER_HP_TEXTURES) end
local function ApplyPlayerHPText() ApplyClassPowerPage("MSUF2_CLASSPOWER_PLAYER_HP_TEXT", APPLY_PLAYER_HP, CP_APPLY_PLAYER_HP) end
function Player()
    local db = M.EnsureDB()
    db.player = db.player or {}
    return db.player
end
--- An unset detached width falls through to the Player frame width at runtime
--- (see the Power element's width precedence), so the slider has to show that
--- rather than a constant, or it would advertise a width the bar never had.
local function PlayerFrameWidth()
    local width = tonumber(Player().width)
    if not width or width < 20 then width = 250 elseif width > 800 then width = 800 end
    return floor(width + 0.5)
end
local function PlayerPowerOutline()
    local outline = tonumber(Bars().detachedPowerBarOutline)
    if outline == nil then
        local player = Player()
        outline = player.powerBarBorderEnabled == true and (tonumber(player.powerBarBorderThickness) or 1) or 0
    end
    if outline < 0 then return 0 end
    if outline > 8 then return 8 end
    return floor(outline + 0.5)
end
local function SetPlayerPowerOutline(value, apply)
    value = floor((tonumber(value) or 0) + 0.5)
    if value < 0 then value = 0 elseif value > 8 then value = 8 end
    local function Write()
        local bars, player = Bars(), Player()
        local enabled, changed = value > 0, false
        if bars.detachedPowerBarOutline ~= value then bars.detachedPowerBarOutline, changed = value, true end
        if player.powerBarBorderEnabled ~= enabled then player.powerBarBorderEnabled, changed = enabled, true end
        if enabled and player.powerBarBorderThickness ~= value then player.powerBarBorderThickness, changed = value, true end
        if changed and type(apply) == "function" then apply() end
        return changed
    end
    if type(M.RunWithHistory) == "function" then
        return M.RunWithHistory("detachedPowerBarOutline", "classpower:detachedPowerBarOutline", Write)
    end
    return Write()
end
local function SetPlayerTextValue(key, value, apply)
    local player = Player()
    if player[key] == value then return end
    local function Write()
        local target = Player()
        if target[key] == value then return false end
        target[key] = value
        target.hpPowerTextOverride = nil
        if type(apply) == "function" then apply() end
        return true
    end
    if type(M.RunWithHistory) == "function" then return M.RunWithHistory(tostring(key), "classpower:detachedPowerText:" .. tostring(key), Write) end
    return Write()
end
local function PlayerPowerTextShown(player)
    player = player or Player()
    if player.showPowerText ~= nil then return player.showPowerText ~= false end
    return player.showPower ~= false
end
local function SetPlayerPowerTextShown(player, shown)
    player = player or Player()
    player.showPowerText = shown and true or false
end
local function NormalizeDetachedPowerTextPreset(player)
    player = player or Player()
    if not PlayerPowerTextShown(player) then return "OFF" end
    local left = tostring(player.powerTextLeft or "NONE"):upper()
    local center = tostring(player.powerTextCenter or player.powerTextMode or "CURPERCENT"):upper()
    local right = tostring(player.powerTextRight or "NONE"):upper()
    if left == "NONE" and right == "NONE" and DETACHED_POWER_TEXT_PRESETS[center] then return center end
    return "CUSTOM"
end
local function SetDetachedPowerTextPreset(value)
    value = tostring(value or "CURPERCENT"):upper()
    local player = Player()
    if value == "CUSTOM" then
        SetPlayerPowerTextShown(player, true)
        return
    end
    if value == "OFF" then
        SetPlayerPowerTextShown(player, false)
        return
    end
    if not DETACHED_POWER_TEXT_PRESETS[value] then value = "CURPERCENT" end
    SetPlayerPowerTextShown(player, true)
    player.detachedPowerBarTextOnBar = true
    player.powerTextLeft = "NONE"
    player.powerTextCenter = value
    player.powerTextRight = "NONE"
    player.powerTextMode = value
end
local Page = {}

local function HasPercent(mode) return tostring(mode or ""):find("PERCENT", 1, true) ~= nil end
local function HidePercentValue(source, key)
    if source and source[key] ~= nil then return source[key] == true end
    local db = M.EnsureDB and M.EnsureDB()
    return db and db.general and db.general.hidePercentSymbol == true
end
-- A previously selected label can disappear when its mode changes to None.
-- Read, write, copy and nudge the same visible slot without changing the saved layout.
local function VisiblePowerSlot(selected)
    local conf, general = Player(), M.EnsureDB().general or {}
    local left = (conf.powerTextLeft or "NONE") ~= "NONE"
    local center = (conf.powerTextCenter or "NONE") ~= "NONE"
    local right = (conf.powerTextRight or conf.powerTextMode or general.powerTextMode or "CURPERCENT") ~= "NONE"
    if selected == "left" and left or selected == "right" and right then return selected end
    if center then return "center" end
    if right then return "right" end
    if left then return "left" end
    return selected
end
Page.DetachedTextSlots = M.UnitSectionsShared.MakeTextSlotState(M, function() return "player" end,
    "unitTextSlotSelection", "unitTextMoveTogether", VisiblePowerSlot)
local function CurrentDetachedTextSlot()
    return Page.DetachedTextSlots.CurrentSlot("power")
end
function Page.DetachedTextFontSize()
    local player, general = Player(), M.EnsureDB().general or {}
    local fallback = tonumber(player.powerFontSize) or tonumber(general.powerFontSize) or tonumber(general.fontSize) or 14
    return Page.DetachedTextSlots.FontSize("power", player, general, fallback)
end
local function DetachedTextOffsetKeys()
    if type(M.TextSlotOffsetKeys) == "function" then return M.TextSlotOffsetKeys("power", CurrentDetachedTextSlot()) end
    return "powerTextCenterOffsetX", "powerTextCenterOffsetY"
end
-- Lexical collaborators shared by the responsibility modules below this load site.
M.ClassPowerPageParts = {
    floor = floor,
    Bars = Bars,
    BoolValue = BoolValue,
    NumValue = NumValue,
    SetValue = SetValue,
    CLASSPOWER_SETTING_KEY_BY_PATH = CLASSPOWER_SETTING_KEY_BY_PATH,
    Meta = Meta,
    ApplyClassPower = ApplyClassPower,
    ApplyClassPowerSource = ApplyClassPowerSource,
    ApplyClassPowerVisuals = ApplyClassPowerVisuals,
    ApplyClassPowerSmoothing = ApplyClassPowerSmoothing,
    ApplyClassPowerText = ApplyClassPowerText,
    TextureValues = TextureValues,
    VT = VT,
    NormalizeClassPowerShape = NormalizeClassPowerShape,
    NormalizeClassPowerShapeAlign = NormalizeClassPowerShapeAlign,
    NormalizeDetachedPowerShape = NormalizeDetachedPowerShape,
    NormalizePlayerHPShape = NormalizePlayerHPShape,
    ResolvePlayerHPShape = ResolvePlayerHPShape,
    DETACHED_POWER_TEXT_PRESET_VALUES = DETACHED_POWER_TEXT_PRESET_VALUES,
    CLASS_POWER_TEXT_MODE_VALUES = CLASS_POWER_TEXT_MODE_VALUES,
    DETACHED_POWER_TEXT_OUTLINE_VALUES = DETACHED_POWER_TEXT_OUTLINE_VALUES,
    PLAYER_HP_ANCHOR_VALUES = PLAYER_HP_ANCHOR_VALUES,
    PLAYER_HP_WIDTH_VALUES = PLAYER_HP_WIDTH_VALUES,
    ALT_MANA_WIDTH_VALUES = ALT_MANA_WIDTH_VALUES,
    PLAYER_HP_SHAPE_VALUES = PLAYER_HP_SHAPE_VALUES,
    PLAYER_HP_COLOR_VALUES = PLAYER_HP_COLOR_VALUES,
    PLAYER_HP_TEXT_VALUES = PLAYER_HP_TEXT_VALUES,
    DETACHED_POWER_SLOT_VALUES = DETACHED_POWER_SLOT_VALUES,
    DETACHED_POWER_SEPARATORS = DETACHED_POWER_SEPARATORS,
    TEXT_SLOT_VALUES = TEXT_SLOT_VALUES,
    ApplyDetachedPowerBar = ApplyDetachedPowerBar,
    ApplyDetachedPowerSource = ApplyDetachedPowerSource,
    ApplyDetachedPowerWidthMode = ApplyDetachedPowerWidthMode,
    Player = Player,
    ApplyDetachedPlayerPowerSmoothing = ApplyDetachedPlayerPowerSmoothing,
    ApplyDetachedPowerText = ApplyDetachedPowerText,
    ApplyDetachedPowerBarOutline = ApplyDetachedPowerBarOutline,
    ApplyPlayerHPBar = ApplyPlayerHPBar,
    ApplyPlayerHPTextures = ApplyPlayerHPTextures,
    ApplyPlayerHPText = ApplyPlayerHPText,
    PlayerFrameWidth = PlayerFrameWidth,
    PlayerPowerOutline = PlayerPowerOutline,
    SetPlayerPowerOutline = SetPlayerPowerOutline,
    SetPlayerTextValue = SetPlayerTextValue,
    PlayerPowerTextShown = PlayerPowerTextShown,
    NormalizeDetachedPowerTextPreset = NormalizeDetachedPowerTextPreset,
    SetDetachedPowerTextPreset = SetDetachedPowerTextPreset,
    QuickRefreshAll = QuickRefreshAll,
    Page = Page,
    HasPercent = HasPercent,
    HidePercentValue = HidePercentValue,
    DetachedTextOffsetKeys = DetachedTextOffsetKeys,
}
-- Alternative Mana Power Text (ClassPower/MSUF_CP_AltMana.lua): opt-in, one
-- text with the bar's own Mana. The row values the Alt mana specs share.
Page.ALT_MANA_TEXT_VALUES = VTP("PERCENT=Percent|CURRENT=Current|CURMAX=Current / Max|CURPERCENT=Current / Percent|"
    .. "CURMAXPERCENT=Current / Max / Percent")
Page.ALT_MANA_TEXT_JOINED = M.KeySetFromWords "CURMAX CURPERCENT CURMAXPERCENT"
function Page.RowAccessors(page, row, source, apply)
    local key, default, kind, policy = row.field, row[3], row[1], row.policy
    apply = row.apply or apply
    row.source, row.apply = source, apply
    row.roundStep = kind == "slider"
    if not policy then return end
    row.workspace = "classpower"
    if policy == "comboColorMode" then
        row.companionWrites = { "bars.classPowerSlotColorModes.COMBO_POINTS" }
        return function() return M.ColorsPage.GetClassPowerSlotMode("COMBO_POINTS") end,
            function(value) M.ColorsPage.SetClassPowerSlotMode("COMBO_POINTS", value) end
    elseif policy == "playerPowerOutline" then
        row.companionWrites = { "player.powerBarBorderEnabled", "player.powerBarBorderThickness" }
        row.meta.historyScope = false -- writes both bars and player: a step of bars alone would lose the border
        row.roundStep = false
        return PlayerPowerOutline, function(value) SetPlayerPowerOutline(value, apply) end
    elseif policy == "alpha" then
        row[3] = (default or 0) * 100
        row.write = { call = SetValue, source = Bars, args = { apply },
            convert = function(value)
                value = tonumber(value) or ((default or 0) * 100)
                if value < 0 then value = 0 elseif value > 100 then value = 100 end
                return value / 100
            end } --[[schema setter: J5.ClassPower.Alpha]]
        return function()
            local value = NumValue(Bars(), key, default or 0)
            if value <= 1 then value = value * 100 end
            if value < 0 then value = 0 elseif value > 100 then value = 100 end
            return floor(value + 0.5)
        end
    elseif policy == "customWidth" then
        local minimum, maximum, mode = row[4][2], row[4][3], key .. "Mode"
        return function()
            local bars = source()
            local width = tonumber(bars[key]) or 0
            if bars[mode] ~= "custom" then return width end
            if width < minimum then
                width = tonumber(Player().width) or 275
                if key ~= "playerHPBarWidth" then width = width - 4 end
            end
            return math.max(minimum, math.min(maximum, floor(width + 0.5)))
        end
    elseif policy == "detachedPowerWidth" then
        row.companionWrites = { "player.detachedPowerBarSyncClassPower" }
        row[3] = nil
        return function() return tonumber(source()[key]) or PlayerFrameWidth() end,
            function(value)
                local player = source()
                player.detachedPowerBarSyncClassPower = false
                SetValue(player, key, value, apply)
            end
    elseif policy == "nilDefaultDropdown" then
        row.write = { source = source, convert = function(value) return value ~= default and value or nil end,
            after = apply } --[[schema setter: J5.ClassPower.NilDropdown]]
        return function() return source()[key] or default end
    elseif policy == "detachedTextOnBar" then
        local function WriteRecord(record, field, value)
            local function Write()
                local changed = record[field] ~= value
                if changed then record[field] = value apply() end
                return changed
            end
            return M.RunWithHistory(tostring(field), "classpower:detachedPowerText:" .. field, Write)
        end
        row.write = { source = source, call = WriteRecord, boolean = true, returns = true
        } --[[schema setter: J5.ClassPower.TextOnBar]]
        return function() return BoolValue(source(), key, default) end
    elseif policy == "detachedTextSize" then
        row.companionWrites = { "player.hpPowerTextOverride" }
        row.write = { call = SetPlayerTextValue, keyOnly = true, args = { apply },
            resolve = function() return "player." .. Page.DetachedTextSlots.SlotFontSizeKey("power") end }
        return Page.DetachedTextFontSize
    elseif policy == "detachedTextPreset" then
        return function() return NormalizeDetachedPowerTextPreset(Player()) end,
            function(value)
                SetDetachedPowerTextPreset(value)
                apply()
                page.refresh()
            end
    end
end
