local MSUF = select(2, ...)
MSUF = MSUF or {}
local SELF = "Shell/Menu2/Model/MSUF_Menu2_Model_Unit.lua"
local Preview = MSUF.Require("MSUF", SELF).UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table",
  "MSUF: missing required dependency 'UF.Preview' required by Shell/Menu2/Model/MSUF_Menu2_Model_Unit.lua")
local validateKind = type(Preview.Validate)
assert(validateKind == "function",
  "MSUF: missing required dependency 'UF.Preview.Validate' required by Shell/Menu2/Model/MSUF_Menu2_Model_Unit.lua")
Preview.Validate(SELF)
local previewState = Preview.State

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this page calls by their global names: required here at
-- load, called through _G so a hook installed on one later still applies.
M.RequireGlobals(SELF, {
    "MSUF_SetMSUFEditModeDirect",
    "MSUF_ApplyBossUnitframePreviewState",
})

-- Menu2 Unit page definitions.
-- Declares per-unit page metadata, value lists and shared control constants; the Copy To engine (copy categories,
-- field lists, CopyUnitSettings) is Model/MSUF_Menu2_Model_UnitCopy.lua.
-- The unit editor renders the sections; UnitSections keeps the hidden entry the aura area and the frame gate read.
-- UI-free: the Copy to all prompt and the search registration of unit controls are tools (Tools/MSUF_Menu2_Tools_Unit.lua);
-- the Boss and Arena page previews are MSUF_Menu2_PagePreviews.lua's.
local floor = math.floor
local VT = M.ValueTextList
local VTR = M.ValueTextRows
local VTP = M.ValueTextPairs
local KLR, KSW, WL = M.KeyLabelRows, M.KeySetFromWords, M.WordList
local NAV_SUBPAGE_LABELS = M.navSubpageLabels or {}
local UNIT_PAGES = { uf_player = { unit = "player", title = "MSUF Player", label = NAV_SUBPAGE_LABELS.uf_player or "Player" },
    uf_target = { unit = "target", title = "MSUF Target", label = NAV_SUBPAGE_LABELS.uf_target or "Target" },
    uf_targettarget = { unit = "targettarget", title = "MSUF Target of Target", label = NAV_SUBPAGE_LABELS.uf_targettarget or "Target of Target" },
    uf_focustarget = { unit = "focustarget", title = "MSUF Focus Target", label = NAV_SUBPAGE_LABELS.uf_focustarget or "Focus Target" },
    uf_focus = { unit = "focus", title = "MSUF Focus", label = NAV_SUBPAGE_LABELS.uf_focus or "Focus" },
    uf_pet = { unit = "pet", title = "MSUF Pet", label = NAV_SUBPAGE_LABELS.uf_pet or "Pet" },
    uf_pettarget = { unit = "pettarget", title = "MSUF Pet Target", label = NAV_SUBPAGE_LABELS.uf_pettarget or "Pet Target" },
    uf_boss = { unit = "boss", title = "MSUF Boss Frames", label = NAV_SUBPAGE_LABELS.uf_boss or "Boss" },
    uf_arena = { unit = "arena", title = "MSUF Arena Frames", label = NAV_SUBPAGE_LABELS.uf_arena or "Arena" } }
-- WoW Forever runs this Mainline page without arena units, and the Classic
-- clients lack some units too (Classic Era: focus, boss and arena; TBC: boss).
-- There the pages, aura copy partners and copy targets of every unit
-- MSUF.Client.SupportsUnit rejects are dropped. Midnight keeps every unit.
local IS_CLASSIC_FAMILY = MSUF.Client.Family == "Classic"
local DROP_UNSUPPORTED_UNITS = (MSUF.Client.IsForever == true or IS_CLASSIC_FAMILY)
    and type(MSUF.Client.SupportsUnit) == "function"
--- Load-time only. Takes a { value = unit } list and returns the kept rows, or
--- a table keyed by unit (or holding { unit = ... } pages) and prunes it in place.
local function DropUnsupportedUnits(units)
    if not DROP_UNSUPPORTED_UNITS then return units end
    local supportsUnit = MSUF.Client.SupportsUnit
    if units[1] ~= nil then
        local kept = {}
        for i = 1, #units do
            if supportsUnit(units[i].value) then kept[#kept + 1] = units[i] end
        end
        return kept
    end
    for key, entry in pairs(units) do
        if not supportsUnit(type(entry) == "table" and entry.unit or key) then units[key] = nil end
    end
    return units
end
UNIT_PAGES = DropUnsupportedUnits(UNIT_PAGES)
-- Castbar settings live in general DB rather than each unit DB. Keep this map as the one
-- place where unit pages translate a unit key into the correct castbar field names.
-- Player, Target and Focus castbars share one key pattern ("castbarTargetBarWidth"), Boss
-- and Arena another ("bossCastbarWidth"); $U is the capitalized unit, $u the unit key.
local CASTBAR_FIELDS = (function()
    local patterns = {
        { units = "player target focus", stylePrefix = "castbar$U", enable = "enable$UCastbar",
            backend = "castbar$UBackend", providerMemory = "castbar$UBackendBeforeHide", time = "show$UCastTime",
            icon = "castbar$UShowIcon", text = "castbar$UShowSpellName", targetName = "castbar$UShowTargetName",
            timeFormat = "castbar$UTimeFormat", w = "castbar$UBarWidth", h = "castbar$UBarHeight",
            match = "castbar$UMatchWidth", detached = "castbar$UDetached", offsetX = "castbar$UOffsetX",
            offsetY = "castbar$UOffsetY" },
        { units = "boss arena", stylePrefix = "$uCast", enable = "enable$UCastbar", backend = "$uCastbarBackend",
            providerMemory = "$uCastbarBackendBeforeHide", time = "show$UCastTime", icon = "show$UCastIcon",
            text = "show$UCastName", targetName = "show$UCastTargetName", timeFormat = "$uCastTimeFormat",
            w = "$uCastbarWidth", h = "$uCastbarHeight", match = "$uCastbarMatchWidth",
            detached = "$uCastbarDetached", offsetX = "$uCastbarOffsetX", offsetY = "$uCastbarOffsetY" },
    }
    local fields = {}
    for _, pattern in ipairs(patterns) do
        for _, unit in ipairs(WL(pattern.units)) do
            local capitalized = unit:sub(1, 1):upper() .. unit:sub(2)
            local entry = {}
            for field, template in pairs(pattern) do
                if field ~= "units" then entry[field] = template:gsub("%$U", capitalized):gsub("%$u", unit) end
            end
            fields[unit] = entry
        end
    end
    return fields
end)()
local LOAD_CONDITIONS = KLR [[
loadCondHideInHousing=Housing
loadCondHideInCombat=In combat
loadCondHideInGroup=In group
loadCondHideInInstance=In instance
loadCondHideInVehicle=In vehicle
loadCondHideMounted=Mounted
loadCondHideNoTarget=No target
loadCondHideOutOfCombat=Out of combat
loadCondHideOutOfCombatNoTarget=Out of combat and no target
loadCondHideResting=Resting
loadCondHideSolo=Solo
loadCondHideStealthed=Stealthed
]]
local STATUS_ANCHORS = VTP("TOPLEFT=Top Left|TOPRIGHT=Top Right|BOTTOMLEFT=Bottom Left|BOTTOMRIGHT=Bottom Right|CENTER=Center|TOP=Top|BOTTOM=Bottom|" ..
    "LEFT=Left|RIGHT=Right")
local STATUS_CORNER_ANCHORS = STATUS_ANCHORS
local function WithNameAnchors(rightText, leftText)
    local out = VT("NAMERIGHT", rightText, "NAMELEFT", leftText)
    for i = 1, #STATUS_ANCHORS do out[#out + 1] = STATUS_ANCHORS[i] end
    return out
end
local STATUS_LEVEL_ANCHORS = WithNameAnchors("Right to name", "Left to name")
local RAID_GROUP_NAME_ANCHORS = WithNameAnchors("Right to name", "Left to name")
local COMBAT_SYMBOLS = VTP("DEFAULT=Default|weapon_axes_crossed=Axes|weapon_bows_crossed=Bows|weapon_crossbows_crossed=Crossbows|" ..
    "weapon_daggers_crossed=Daggers|weapon_fishing_poles_crossed=Fishing|weapon_fist_crossed=Fist|weapon_guns_crossed=Guns|" ..
    "weapon_maces_crossed=Maces|weapon_polearms_crossed=Polearms|weapon_shuriken=Shuriken|weapon_staves_crossed=Staves|weapon_swords_crossed=Swords|" ..
    "weapon_thrown_crossed=Thrown|weapon_wands_crossed=Wands|weapon_warglaives_crossed=Warglaives")
local RESTED_SYMBOLS = VTP("DEFAULT=Default|rested_blizzard_animated=Blizzard animated Zzz|rested_moonzzz=Moon (3 z)|rested_moonzzzz=Moon (4 z)|" ..
    "rested_sleep_zzzz=Sleep ZzzZ|rested_zzz_compact=Compact Zzz|rested_zzz_diag=Diagonal Zzz|rested_zzz_stack=Stacked Zzz")
local RESS_SYMBOLS = VTP "DEFAULT=Default|resurrection_ankh=Ankh|resurrection_cross=Cross|resurrection_soul=Soul|resurrection_wings=Angelic Wings"
local DEFAULT_SYMBOLS = VT("DEFAULT", "Default")
local UnitPage = M.UnitPage or {}
M.UnitPage = UnitPage
local function StatusControl(value, text, show, defaultShow, prefix, defaultSize, defaultAnchor, anchors, defaultX, defaultY, defaultLayer, refresh, extra)
    local spec = {
        value = value, text = text, show = show, defaultShow = defaultShow,
        size = prefix .. "Size", defaultSize = defaultSize, anchor = prefix .. "Anchor", defaultAnchor = defaultAnchor, anchors = anchors,
        x = prefix .. "OffsetX", defaultX = defaultX, y = prefix .. "OffsetY", defaultY = defaultY,
        layer = prefix .. "Layer", defaultLayer = defaultLayer,
        refresh = refresh,
    }
    if extra then for k, v in pairs(extra) do spec[k] = v end end
    return spec
end
local STATUS_CONTROLS = {
    StatusControl("leader", "Leader Icon", "showLeaderIcon", true, "leaderIcon", 14, "TOPLEFT", STATUS_CORNER_ANCHORS, 0, 3, 7,
        "MSUF_RefreshLeaderIconFrames",
        { allowed = function(unit) return unit == "player" or unit == "target" end, iconStyle = "leaderIconStyle", defaultIconStyle = "BLIZZARD",
        customIcon = "leaderIconCustomIcon" }),
    StatusControl("assist", "Assist Icon", "showLeaderIcon", true, "leaderIcon", 14, "TOPLEFT", STATUS_CORNER_ANCHORS, 0, 3, 7,
        "MSUF_RefreshLeaderIconFrames",
        { allowed = function(unit) return unit == "player" or unit == "target" end, iconStyle = "assistIconStyle", defaultIconStyle = "BLIZZARD",
        customIcon = "assistIconCustomIcon" }),
    StatusControl("raidmarker", "Raid Marker", "showRaidMarker", true, "raidMarker", 18, "TOPLEFT", STATUS_CORNER_ANCHORS, 16, 3, 7,
        "MSUF_RefreshRaidMarkerFrames", { iconStyle = "raidMarkerIconStyle", defaultIconStyle = "BLIZZARD", customIcon = "raidMarkerCustomIcon" }),
    StatusControl("level", "Level Text", "showLevelIndicator", true, "levelIndicator", 14, "NAMERIGHT", STATUS_LEVEL_ANCHORS, 0, 0, 7,
        "MSUF_RefreshIdentityTextFrames",
        { textIndicator = true, colorPrefix = "levelIndicator" }),
    StatusControl("bossNumber", "Boss Number", "showBossNumberIndicator", false, "bossNumberIndicator", 14, "TOPLEFT", STATUS_CORNER_ANCHORS, 4, -4, 7,
        "MSUF_RefreshStatusIndicators", { allowed = function(unit) return unit == "boss" end, textIndicator = true, colorPrefix = "bossNumberIndicator" }),
    StatusControl("raceText", "Race Text", "showRaceIndicator", false, "raceIndicator", 14, "NAMERIGHT", STATUS_LEVEL_ANCHORS, 0, 0, 7,
        "MSUF_RefreshIdentityTextFrames",
        { textIndicator = true, colorPrefix = "raceIndicator" }),
    StatusControl("classText", "Class Text", "showClassTextIndicator", false, "classTextIndicator", 14, "NAMERIGHT", STATUS_LEVEL_ANCHORS, 0, 0, 7,
        "MSUF_RefreshIdentityTextFrames",
        { textIndicator = true, colorPrefix = "classTextIndicator" }),
    StatusControl("raidgroupname", "Raid Group", "showRaidGroupInName", false, "raidGroupName", 14, "NAMERIGHT", RAID_GROUP_NAME_ANCHORS, 3, 0, 5,
        "MSUF_RefreshRaidGroupNameFrames",
        { allowed = function(unit) return unit == "player" or unit == "target" or unit == "targettarget" or unit == "focustarget" or unit == "pettarget"
        or unit == "focus" end, inlineName = true, legacyLayer = "nameTextLayer", colorPrefix = "raidGroupName", copyProps = "show size anchor x y layer",
        copyExtra = WL("raidGroupNameStyle") }),
    StatusControl("eliteicon", "Elite / Rare", "showEliteIcon", true, "eliteIcon", 20, "TOPRIGHT", STATUS_LEVEL_ANCHORS, 2, 2, 7,
        "MSUF_RefreshEliteIconFrames",
        { allowed = function(unit) return unit == "target" or unit == "focus" or unit == "targettarget" or unit == "focustarget" or unit == "pettarget"
        or unit == "boss" end, iconStyle = "eliteIconStyle", defaultIconStyle = "BLIZZARD", customIcon = "eliteIconCustomIcon" }),
    StatusControl("statusText", "Dead / Offline Text", "statusDeadTextEnabled", true, "statusText", 16, "CENTER", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusTextRefresh",
        { statusRuntime = true, statusTextState = "DEAD", colorPrefix = "statusText", legacyShow = "statusTextEnabled", legacyState = "showDead",
        nameSizeOffset = 2 }),
    StatusControl("statusGhostText", "Ghost Text", "statusGhostTextEnabled", true, "statusGhostText", 16, "CENTER", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusTextRefresh",
        { statusRuntime = true, statusTextState = "GHOST", colorPrefix = "statusGhostText", legacyShow = "statusTextEnabled", legacyState = "showGhost",
        legacySize = "statusTextSize", legacyAnchor = "statusTextAnchor", legacyX = "statusTextOffsetX", legacyY = "statusTextOffsetY",
        legacyLayer = "statusTextLayer", nameSizeOffset = 2 }),
    StatusControl("statusAFKText", "AFK Text", "statusAFKTextEnabled", false, "statusAFKText", 16, "CENTER", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusTextRefresh",
        { statusRuntime = true, statusTextState = "AFK", colorPrefix = "statusAFKText", legacyShow = "statusTextEnabled", legacyState = "showAFK",
        legacySize = "statusTextSize", legacyAnchor = "statusTextAnchor", legacyX = "statusTextOffsetX", legacyY = "statusTextOffsetY",
        legacyLayer = "statusTextLayer", nameSizeOffset = 2 }),
    StatusControl("statusAFKTimer", "AFK Timer", "statusAFKTimerEnabled", false, "statusAFKTimer", 12, "CENTER", STATUS_CORNER_ANCHORS, 0, -14, 7,
        "MSUF_RequestStatusTextRefresh",
        { statusRuntime = true, statusTextState = "AFKTIMER", colorPrefix = "statusAFKTimer" }),
    StatusControl("statusDNDText", "DND Text", "statusDNDTextEnabled", false, "statusDNDText", 16, "CENTER", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusTextRefresh",
        { statusRuntime = true, statusTextState = "DND", colorPrefix = "statusDNDText", legacyShow = "statusTextEnabled", legacyState = "showDND",
        legacySize = "statusTextSize", legacyAnchor = "statusTextAnchor", legacyX = "statusTextOffsetX", legacyY = "statusTextOffsetY",
        legacyLayer = "statusTextLayer", nameSizeOffset = 2 }),
    StatusControl("statusCombat", "Combat", "showCombatStateIndicator", true, "combatStateIndicator", 18, "TOPLEFT", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusCombatIndicatorRefresh",
        { allowed = function(unit) return unit == "player" or unit == "target" end, symbol = "combatStateIndicatorSymbol", symbols = COMBAT_SYMBOLS,
        statusRuntime = true, iconStyle = "combatStateIndicatorIconStyle", defaultIconStyle = "BLIZZARD", customIcon = "combatStateIndicatorCustomIcon" }),
    StatusControl("statusResting", "Rested (player only)", "showRestingIndicator", true, "restedStateIndicator", 39, "TOPLEFT", STATUS_CORNER_ANCHORS, -40,
        50, 25, "MSUF_RequestStatusRestingIndicatorRefresh",
        { allowed = function(unit) return unit == "player" end, symbol = "restedStateIndicatorSymbol", symbols = RESTED_SYMBOLS, statusRuntime = true,
        iconStyle = "restedStateIndicatorIconStyle", defaultIconStyle = "BLIZZARD", customIcon = "restedStateIndicatorCustomIcon" }),
    StatusControl("statusIncomingRes", "Incoming Rez", "showIncomingResIndicator", true, "incomingResIndicator", 18, "TOPRIGHT", STATUS_CORNER_ANCHORS, 0, 0,
        7, "MSUF_RequestStatusIncomingResIndicatorRefresh",
        { allowed = function(unit) return unit == "player" or unit == "target" end, symbol = "incomingResIndicatorSymbol", symbols = RESS_SYMBOLS,
        statusRuntime = true, iconStyle = "incomingResIndicatorIconStyle", defaultIconStyle = "BLIZZARD", customIcon = "incomingResIndicatorCustomIcon" }),
    StatusControl("stance", "Stance", "showStanceIndicator", false, "stanceIndicator", 12, "TOP", STATUS_LEVEL_ANCHORS, 0, -2, 7,
        "MSUF_RequestStatusIconsRefreshForCurrent",
        { allowed = function(unit) return unit == "player" end, statusRuntime = true, textIndicator = true, colorPrefix = "stanceIndicator" }),
    StatusControl("statusPvp", "PvP Flag (War Mode/PvP)", "showPvpIndicator", true, "pvpIndicator", 18, "TOPRIGHT", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusPvpIndicatorRefresh",
        { allowed = function(unit) return unit == "player" or unit == "target" or unit == "focus" or unit == "targettarget" or unit == "focustarget"
        or unit == "pettarget" end, statusRuntime = true, iconStyle = "pvpIndicatorIconStyle", defaultIconStyle = "BLIZZARD",
        customIcon = "pvpIndicatorCustomIcon" }),
}
if MSUF.Client.IsForever == true then
    STATUS_CONTROLS[#STATUS_CONTROLS + 1] = StatusControl("statusConsumptionText", "Eating / Drinking Text",
        "statusConsumptionTextEnabled", false, "statusConsumptionText", 16, "CENTER", STATUS_CORNER_ANCHORS, 0, 0, 7,
        "MSUF_RequestStatusTextRefresh", {
            allowed = function(unit) return unit == "player" or unit == "target" or unit == "focus" end,
            statusRuntime = true, statusTextState = "DRINKING", colorPrefix = "statusConsumptionText",
        })
end
-- Hunter pet happiness exists again on WoW Forever, Classic Era and TBC, which
-- all load this page. Midnight and Mists have none, so the control is only
-- added where the client supports it.
if MSUF.Client.SupportsPetHappiness == true then
    STATUS_CONTROLS[#STATUS_CONTROLS + 1] = StatusControl("statusPetHappiness", "Pet Happiness", "showPetHappinessIndicator", true, "petHappinessIndicator",
        24, "RIGHT", STATUS_CORNER_ANCHORS, -7, -4, 7, "MSUF_RequestPetHappinessIndicatorRefresh",
        { allowed = function(unit) return unit == "pet" end, statusRuntime = true })
end
-- Classic registers the element only when the native pet experience API exists.
if MSUF.UF.elements.PetXPBar then
    STATUS_CONTROLS[#STATUS_CONTROLS + 1] = StatusControl("statusPetXP", "Pet XP Bar", "showPetXPBar", true, "petXPBar", 8, "BOTTOM", STATUS_CORNER_ANCHORS,
        0, -5, 7, "MSUF_RequestPetXPBarRefresh",
        { allowed = function(unit) return unit == "pet" end, statusRuntime = true, width = "petXPBarWidth", defaultWidth = 80 })
end
-- The threat percentage text exists on WoW Forever, Classic Era and TBC, which
-- all load this page; Midnight and Mists have none. statusTextState gives it the
-- status text color shortcut without the name-font size fallback of textIndicator.
if MSUF.Client.SupportsThreatText == true then
    STATUS_CONTROLS[#STATUS_CONTROLS + 1] = StatusControl("statusThreat", "Threat %", "showThreatIndicator", true, "threatIndicator", 11, "BOTTOMLEFT",
        STATUS_CORNER_ANCHORS, 6, 2, 7, "MSUF_RequestThreatIndicatorRefresh",
        { allowed = function(unit) return unit == "target" or unit == "focus" or unit == "boss" end, statusRuntime = true, statusTextState = "THREAT",
        colorPrefix = "threatIndicator" })
end
-- LEFT/CENTER/RIGHT were legacy 5.77 tokens for the top row. Profiles migrate
-- those values to TOPLEFT/TOP/TOPRIGHT; FRAME* keeps the new middle row
-- unambiguous even when an old profile is imported later.
local TEXT_ANCHORS = VTP "TOPLEFT=Top Left|TOP=Top Center|TOPRIGHT=Top Right|FRAMELEFT=Left|FRAMECENTER=Center|FRAMERIGHT=Right"
local HP_MODES = VTP("HEALTHLABEL=Health Label|" ..
    "ABSORB=Absorb|CURRENTABSORB=Current + Absorb|FULLVALUEABSORB=Full Value + Absorb|MAXABSORB=Max + Absorb|DEFICITABSORB=Deficit " ..
    "+ Absorb|CURMAXABSORB=Current / Max + Absorb|PERCENTABSORB=Percent + Absorb|CURPERCENTABSORB=Current / Percent + Absorb|" ..
    "CURMAXPERCENTABSORB=Current / Max / Percent + Absorb|MAXPERCENTABSORB=Max / Percent + Absorb|PERCENTCURABSORB=Percent / Current + Absorb|" ..
    "PERCENTMAXABSORB=Percent / Max + Absorb|PERCENTCURMAXABSORB=Percent / Current / Max + Absorb|PERCENT=Percent|CURRENT=Current|FULLVALUE=Full " ..
    "Value|MAX=Max|DEFICIT=Deficit|CURMAX=Current / Max|CURPERCENT=Current / Percent|CURMAXPERCENT=Current / Max / Percent|MAXPERCENT=Max / Percent|" ..
    "PERCENTCUR=Percent / Current|PERCENTMAX=Percent / Max|PERCENTCURMAX=Percent / Current / Max|NONE=None")
local POWER_MODES = VTP("POWERLABEL=Power Label|SHORTLABEL=Short Label|" ..
    "CURRENT=Current|MAX=Max|CURMAX=Current / Max|PERCENT=Percent|CURPERCENT=Current / Percent|CURMAXPERCENT=Current / Max / " ..
    "Percent|NONE=None")
local BOSS_LAYOUT_OPTIONS = VTP("VERTICAL_DOWN=Vertical (top -> bottom)|VERTICAL_UP=Vertical (bottom -> top)|HORIZONTAL_RIGHT=Horizontal (left -> " ..
    "right)|HORIZONTAL_LEFT=Horizontal (right -> left)")
local BOSS_LAYOUT_VALID = KSW("VERTICAL_DOWN VERTICAL_UP HORIZONTAL_RIGHT HORIZONTAL_LEFT")
local PortableControlToken = M.PortableControlToken
local function UnitControlMeta(ctx, semanticPath, classification)
    local pageKey = PortableControlToken(ctx and ctx.key or M.activeKey, "uf_unknown")
    local path = PortableControlToken(semanticPath, "control")
    local identity = "unit." .. path
    local meta = {
        controlId = "menu2." .. pageKey .. ".unit." .. path,
        pageKey = pageKey,
        identityKey = identity,
        controlPath = identity:gsub("%.", "/"),
        classification = classification or "setting",
    }
    -- Unit controls execute against the page/runtime scope. The semantic role
    -- is a stable control identity, not a globally resolvable Search action.
    return meta
end
local function UnitSettingMeta(ctx, semanticPath, unit, key)
    local meta = UnitControlMeta(ctx, semanticPath, "setting")
    unit, key = tostring(unit or ""), tostring(key or "")
    if unit ~= "" and key ~= "" then meta.settingKey = unit .. "." .. key end
    return meta
end
local SEPARATORS = VTR [[
=space
-=-
/=/
\=\
|=|
<=<
>=>
~=~
:=:
]]
-- The runtime adds one space on each side of a bare symbol. Match
-- both spellings in the picker without changing imported or custom text.
local UNIT_DELIMITERS, GROUP_DELIMITERS = { [" "] = "" }, { [""] = " " }
for _, item in ipairs(SEPARATORS) do
    local symbol = item.value
    if symbol ~= "" then
        local padded = " " .. symbol .. " "
        UNIT_DELIMITERS[padded], GROUP_DELIMITERS[symbol] = symbol, padded
    end
end
function M.TextDelimiterOption(value, group)
    return (group and GROUP_DELIMITERS or UNIT_DELIMITERS)[value] or value
end

local PORTRAIT_RENDER = VTP "2D=2D portrait|3D=3D portrait|CLASS=Class portrait"
local PORTRAIT_SHAPES = VTP "SQUARE=Square|CIRCLE=Circle|ROUNDED=Rounded|DIAMOND=Diamond|SHIELD=Shield portrait|BLIZZARD=Blizzard ring"
local PORTRAIT_BORDERS = VTP "NONE=No border|SOLID=Solid|CLASS_COLOR=Class color|REACTION=Reaction color|CUSTOM=Custom color"
-- db: read that profile (the factory one) instead of the live one; it is never written.
local function GetConf(unit, db)
    if db then return db[unit] end
    return M.GetUnitDB(unit)
end
local function GetGeneral(db)
    if db then return db.general end
    return M.GetGeneralDB()
end
function UnitPage.GetBars()
    local db = M.EnsureDB()
    db.bars = db.bars or {}
    return db.bars
end

local DeepCopy = M.DeepCopy
-- TBC and Mists field five arena opponents, Classic Era and WoW Forever none,
-- Midnight three (MSUF.Client.MaxArenaOpponents, published as MSUF_MAX_ARENA_FRAMES).
local ARENA_SLOTS = tonumber(MSUF.Client.MaxArenaOpponents)
    or (IS_CLASSIC_FAMILY and tonumber(MSUF_MAX_ARENA_FRAMES)) or 3
local UNIT_LABELS = { player = "Player", target = "Target", targettarget = "Target of Target", focustarget = "Focus Target", focus = "Focus", pet = "Pet",
    pettarget = "Pet Target", boss = "Boss Frames", arena = "Arena Frames" }
local function UnitTopLabel(unit)
    local label = UNIT_LABELS[unit] or tostring(unit or "")
    return (M.Tr and M.Tr(label)) or label
end
local UNIT_KEY_SET = KSW("player target targettarget focustarget focus pet pettarget boss arena")
local function CanonUnitKey(key)
    if type(key) ~= "string" then return key end
    key = key:lower()
    if key == "tot" or key == "targetoftarget" or key == "target_of_target" then return "targettarget" end
    if key == "focus_target" or key == "focustargettarget" then return "focustarget" end
    if key:match("^boss") then return "boss" end
    if key:match("^arena") then return "arena" end
    return key
end
-- Older profiles stored these units' tables under other names; the first one found moves over.
local UNIT_DB_ALIASES = { targettarget = WL "tot targetoftarget target_of_target", focustarget = WL "focus_target focustargettarget" }
-- db: the profile to read (nil: the active one); the copy window runs the copy on a private one.
local function EnsureUnitDB(key, db)
    db = db or M.EnsureDB()
    key = CanonUnitKey(key)
    if not UNIT_KEY_SET[key] then return nil, nil end
    local aliases = UNIT_DB_ALIASES[key]
    if aliases then
        if type(db[key]) ~= "table" then
            local found
            for i = 1, #aliases do
                if not found and type(db[aliases[i]]) == "table" then found = db[aliases[i]] end
            end
            db[key] = found or {}
        end
        for i = 1, #aliases do db[aliases[i]] = nil end
        return db[key], key
    end
    db[key] = db[key] or {}
    return db[key], key
end
function UnitPage.ToggleEditMode(unit)
    if M.BlockCombatAction() then return end
    if InCombatLockdown and InCombatLockdown() then
        M.ShowConfigCombatLockMessage()
        return
    end
    local active = previewState.editMode == true
    MSUF.Require("MSUF_SetMSUFEditModeDirect", SELF)(not active, CanonUnitKey(unit))
end
function UnitPage.IsEditModeActive()
    return previewState.editMode == true
end
function UnitPage.ReadBool(unit, key, default)
    local conf = GetConf(unit)
    local value = conf[key]
    if value == nil then return default and true or false end
    return value and true or false
end
local statusColors = { levelIndicatorDifficultyColor = "levelIndicatorColorR", threatIndicatorColorCurve = "threatIndicatorColorR" }
local function InheritedStatusBool(conf, key, default, db)
    local g = GetGeneral(db)
    if g[key] ~= nil then return not not g[key] end
    local color = statusColors[key]
    if color then return conf[color] == nil and g[color] == nil end
    return not not default
end
function UnitPage.SetBool(unit, key, value, reason, opts, read)
    value = not not value
    if read then
        local conf = GetConf(unit)
        if statusColors[key] then
            value = MSUF.ProfileFields.SwitchValue(conf, key, value, InheritedStatusBool(conf, key))
        else
            value = MSUF.ProfileFields.SwitchValue(conf, key, value, false, read)
        end
    end
    return M.SetUnitValue(unit, key, value, reason, opts)
end
function UnitPage.ReadNumber(unit, key, default)
    local conf = GetConf(unit)
    local value = tonumber(conf[key])
    if value == nil then value = default or 0 end
    return value
end
function UnitPage.SetNumber(unit, key, value, reason, opts)
    value = tonumber(value)
    if value == nil then return end
    if math.abs(value - floor(value + 0.5)) < 0.001 then value = floor(value + 0.5) end
    M.SetUnitValue(unit, key, value, reason, opts)
end
function UnitPage.SetString(unit, key, value, reason, opts)
    M.SetUnitValue(unit, key, tostring(value or ""), reason, opts)
end
function UnitPage.ReadGeneralBool(key, default)
    local g = GetGeneral()
    local value = g[key]
    if value == nil then return default and true or false end
    return value and true or false
end
function UnitPage.SetGeneralBool(key, value, reason, opts)
    M.SetGeneralValue(key, value and true or false, reason, opts)
end
function UnitPage.ClampStatusLayer(value, default)
    value = tonumber(value) or default or 7
    value = floor(value + 0.5)
    if value < 0 then return 0 end
    if value > 30 then return 30 end
    return value
end
local function StatusAllowed(unit, spec)
    return spec and (not spec.allowed or spec.allowed(unit))
end
function UnitPage.StatusValues(unit)
    local values = {}
    for i = 1, #STATUS_CONTROLS do
        local spec = STATUS_CONTROLS[i]
        if StatusAllowed(unit, spec) then values[#values + 1] = { value = spec.value, text = spec.text } end
    end
    return values
end
local STATUS_LOOKUP = { byValue = {}, firstByUnit = {} }
for i = 1, #STATUS_CONTROLS do
    STATUS_LOOKUP.byValue[STATUS_CONTROLS[i].value] = STATUS_CONTROLS[i]
end
local function FindStatusSpec(unit, value)
    if value ~= nil then
        local spec = STATUS_LOOKUP.byValue[value]
        if spec and StatusAllowed(unit, spec) then return spec end
    end
    if unit ~= nil then
        local first = STATUS_LOOKUP.firstByUnit[unit]
        if first ~= nil then return first or nil end
    end
    for i = 1, #STATUS_CONTROLS do
        local spec = STATUS_CONTROLS[i]
        if StatusAllowed(unit, spec) then
            if unit ~= nil then STATUS_LOOKUP.firstByUnit[unit] = spec end
            return spec
        end
    end
    if unit ~= nil then STATUS_LOOKUP.firstByUnit[unit] = false end
    return nil
end
function UnitPage.CurrentStatusSpec(unit)
    if M.editorUnitStatus and M.editorUnitStatus.unit == unit then return FindStatusSpec(unit, M.editorUnitStatus.value) end
    M.unitStatusSelection = M.unitStatusSelection or {}
    local spec = FindStatusSpec(unit, M.unitStatusSelection[unit])
    if spec then M.unitStatusSelection[unit] = spec.value end
    return spec
end
function UnitPage.ReadStatusBool(unit, key, default, db)
    local conf = GetConf(unit, db)
    if conf[key] ~= nil then return not not conf[key] end
    return InheritedStatusBool(conf, key, default, db)
end
function UnitPage.ReadStatusNumber(unit, key, default, legacyKey, db)
    local conf = GetConf(unit, db)
    local g = GetGeneral(db)
    local value = tonumber(conf[key])
    if value == nil and legacyKey then value = tonumber(conf[legacyKey]) end
    if value == nil then value = tonumber(g[key]) end
    if value == nil and legacyKey then value = tonumber(g[legacyKey]) end
    if value == nil then value = default or 0 end
    return value
end
function UnitPage.ReadStatusString(unit, key, default, legacyKey, db)
    local conf = GetConf(unit, db)
    local g = GetGeneral(db)
    local value = conf[key]
    if (type(value) ~= "string" or value == "") and legacyKey then value = conf[legacyKey] end
    if type(value) ~= "string" or value == "" then value = g[key] end
    if (type(value) ~= "string" or value == "") and legacyKey then value = g[legacyKey] end
    if type(value) ~= "string" or value == "" then value = default end
    return value or ""
end
-- Core refresh entry points by global name, resolved on first use: this runs on every
-- status setting change, a slider drag included.
local StatusRuntimeFns = {}
function UnitPage.RefreshStatusRuntime(unit, spec, requested)
    local runtimeRefreshed = false
    if spec and spec.refresh then
        local refresh = StatusRuntimeFns[spec.refresh] or MSUF.Require(spec.refresh, SELF)
        StatusRuntimeFns[spec.refresh] = refresh
        runtimeRefreshed = true, refresh(unit, "MSUF2_STATUS_INDICATOR")
    end
    if spec and spec.statusRuntime and not runtimeRefreshed then
        local indicators = StatusRuntimeFns.MSUF_RefreshStatusIndicators or MSUF.Require("MSUF_RefreshStatusIndicators", SELF)
        StatusRuntimeFns.MSUF_RefreshStatusIndicators = indicators
        indicators(unit, "MSUF2_STATUS_INDICATOR")
    end
    if spec and spec.value == "level" then
        if unit == "boss" and previewState.boss == true then
            local preview = StatusRuntimeFns.MSUF_ApplyBossUnitframePreviewState or MSUF.Require("MSUF_ApplyBossUnitframePreviewState", SELF)
            StatusRuntimeFns.MSUF_ApplyBossUnitframePreviewState = preview
            preview(true, "MSUF2_LEVEL_INDICATOR")
        end
    end
    -- A write that carried these domains itself (the Enabled switch) has asked already; a second request would repeat it.
    if requested then return end
    M.RequestUnitDomains(unit, "MSUF2_STATUS_INDICATOR", { preview = true, text = true, fonts = spec and spec.value == "level" })
end
-- Text keys are read with a general fallback (ReadText), so no seeding step
-- writes the general values into the unit config.
function UnitPage.ReadText(unit, key, default)
    local conf = GetConf(unit)
    if conf[key] ~= nil then return conf[key] end
    local g = GetGeneral()
    if g[key] ~= nil then return g[key] end
    return default
end
local DIRECT_NAME_POINTS = {
    TOPLEFT = "TOPLEFT", TOP = "TOP", TOPRIGHT = "TOPRIGHT",
    FRAMELEFT = "LEFT", FRAMECENTER = "CENTER", FRAMERIGHT = "RIGHT",
}
local NAME_ANCHORS_FROM_DIRECT = {}
for anchor, point in pairs(DIRECT_NAME_POINTS) do NAME_ANCHORS_FROM_DIRECT[point] = anchor end

function UnitPage.DirectNameAnchor(point)
    return NAME_ANCHORS_FROM_DIRECT[point]
end

function UnitPage.ReadNameAnchor(unit)
    local conf = GetConf(unit)
    if conf.directTextLayout == true then
        local point = type(conf.directNamePoint) == "string" and conf.directNamePoint:upper() or "CENTER"
        local anchor = UnitPage.DirectNameAnchor(point)
        if anchor then return anchor end
    end
    return UnitPage.ReadText(unit, "nameTextAnchor", "TOPLEFT")
end

function UnitPage.SetText(unit, key, value, reason)
    local conf = GetConf(unit)
    local directPoint = key == "nameTextAnchor" and conf.directTextLayout == true and DIRECT_NAME_POINTS[value]
    local directChanged = directPoint and (conf.directNamePoint ~= directPoint or conf.directNameRelativePoint ~= directPoint)
    if conf[key] == value and not directChanged then return end
    conf[key] = value
    if directChanged then
        conf.directNamePoint = directPoint
        conf.directNameRelativePoint = directPoint
    end
    conf.hpPowerTextOverride = nil
    M.RequestUnitDomains(unit, reason or "MSUF2_TEXT", { text = true, preview = true })
end
function UnitPage.NormalizePortrait(unit)
    local conf = GetConf(unit)
    local value = conf.portraitMode or "OFF"
    if value ~= "LEFT" and value ~= "RIGHT" then value = "OFF" end
    return value
end
-- The mode a portrait switch writes. portraitMode loses the side when it says OFF, so the record keeps a right one until it is on again.
function UnitPage.SwitchPortrait(conf, on)
    local side = conf.portraitMode
    if side ~= "LEFT" and side ~= "RIGHT" then side = conf.portraitSide end
    side = side == "RIGHT" and "RIGHT" or "LEFT"
    conf.portraitSide = not on and side == "RIGHT" and side or nil
    return on and side or "OFF"
end
function UnitPage.SetPortraitValue(unit, key, value, reason)
    if key == "portraitMode" then value = MSUF.ProfileFields.SwitchValue(GetConf(unit), key, value, "OFF") end
    M.SetUnitValue(unit, key, value, reason or "MSUF2_PORTRAIT", { preview = true })
end
-- The size mode, inferred for a profile that never chose one.
function UnitPage.PortraitSeparate(conf)
    local mode = conf.portraitSizeMode
    if mode == "SEPARATE" then return true end
    if mode == "UNIFORM" or (tonumber(conf.portraitSizeOverride) or 0) > 0 then return false end
    return (tonumber(conf.portraitWidth) or 0) > 0 or (tonumber(conf.portraitHeight) or 0) > 0
end
-- The size the frame draws the portrait in: an unset one follows the frame's height, an unset axis the uniform size.
function UnitPage.PortraitSize(conf)
    local size = tonumber(conf.portraitSizeOverride) or 0
    if size <= 0 then size = math.max(16, (tonumber(conf.height) or 40) - 4) end
    if not UnitPage.PortraitSeparate(conf) then return size, size end
    local w, h = tonumber(conf.portraitWidth) or 0, tonumber(conf.portraitHeight) or 0
    return w > 0 and w or size, h > 0 and h or size
end
-- One number for the portrait: its height. A portrait with a width of its own keeps its proportions.
function UnitPage.SetPortraitHeight(unit, value)
    local conf = GetConf(unit)
    if not UnitPage.PortraitSeparate(conf) then
        return UnitPage.SetPortraitValue(unit, "portraitSizeOverride", math.min(128, value), "MSUF2_PORTRAIT_SIZE")
    end
    local w, h = UnitPage.PortraitSize(conf)
    value = math.min(value, 256 * h / w)
    UnitPage.SetPortraitValue(unit, "portraitWidth", math.max(8, math.floor(w * value / h + 0.5)), "MSUF2_PORTRAIT_WIDTH")
    UnitPage.SetPortraitValue(unit, "portraitHeight", math.max(8, math.floor(value + 0.5)), "MSUF2_PORTRAIT_HEIGHT")
end
local function Across(point)
    return type(point) == "string" and (point:find("LEFT", 1, true) and -0.5 or point:find("RIGHT", 1, true) and 0.5) or 0
end
-- The side a free portrait stands on, from its points and offset: the stored side only places an attached one.
function UnitPage.PortraitSide(unit)
    local conf = GetConf(unit)
    if conf.portraitPlacement ~= "DETACHED" then return UnitPage.NormalizePortrait(unit) == "RIGHT" and "RIGHT" or "LEFT" end
    local center = Across(conf.portraitDetachedTo or "LEFT") * (tonumber(conf.width) or 250) + (tonumber(conf.portraitOffsetX) or 0)
        - Across(conf.portraitDetachedPoint or "RIGHT") * (UnitPage.PortraitSize(conf))
    return center > 0 and "RIGHT" or "LEFT", center
end
local function Mirror(point)
    return (point:gsub("%u+", { LEFT = "RIGHT", RIGHT = "LEFT", TOPLEFT = "TOPRIGHT", TOPRIGHT = "TOPLEFT",
        BOTTOMLEFT = "BOTTOMRIGHT", BOTTOMRIGHT = "BOTTOMLEFT" }))
end
-- Moves a free portrait to the same place on the other side. One in the middle has no other side and goes next to the frame.
function UnitPage.SetDetachedPortraitSide(unit, side)
    local conf = GetConf(unit)
    local current, center = UnitPage.PortraitSide(unit)
    if not center or center ~= 0 and current == side then return end
    local point, to, x = Mirror(conf.portraitDetachedPoint or "RIGHT"), Mirror(conf.portraitDetachedTo or "LEFT"), -(tonumber(conf.portraitOffsetX) or 0)
    if center == 0 then point, to, x = Mirror(side), side, 0 end
    UnitPage.SetPortraitValue(unit, "portraitDetachedPoint", point, "MSUF2_PORTRAIT_DETACHED_POINT")
    UnitPage.SetPortraitValue(unit, "portraitDetachedTo", to, "MSUF2_PORTRAIT_DETACHED_TO")
    UnitPage.SetPortraitValue(unit, "portraitOffsetX", x, "MSUF2_PORTRAIT_MODE")
end
function UnitPage.NormalizeBossLayoutMode(value, legacyInvert)
    if type(value) == "string" and BOSS_LAYOUT_VALID[value] then return value end
    if legacyInvert == true then return "VERTICAL_UP" end
    return "VERTICAL_DOWN"
end
function UnitPage.UpdateLoadActive(unit)
    local conf = GetConf(unit)
    local active = conf.loadCondShowWhenInjured == true
    for i = 1, #LOAD_CONDITIONS do
        if conf[LOAD_CONDITIONS[i].key] == true then
            active = true
            break
        end
    end
    conf.loadCondActive = active or nil
end
-- Status icon helpers the unit and group status pages share.
--- Every icon asset the status preview entries offer (the first entry's
--- list first, no repeats), or the single "Use default icon" row.
local assetValuesFn
function UnitPage.StatusIconAssetValues(entries)
    local out = { { value = "", text = "Use default icon", texturePath = "icon" } }
    if type(entries) ~= "table" then return out end
    assetValuesFn = assetValuesFn or MSUF.Require("MSUF_GetStatusIconAssetValues", SELF)
    local valuesFn = assetValuesFn
    local used = { [""] = true }
    for i = 1, #entries do
        local entry = entries[i]
        local values = valuesFn(entry[1], entry[2], false, true)
        for j = 1, #(values or {}) do
            local item = values[j]
            local value = item and item.value
            if type(value) == "string" and not used[value] then
                used[value] = true
                out[#out + 1] = item
            end
        end
    end
    return out
end

M.Assign(UnitPage, {
    UNIT_PAGES = UNIT_PAGES,
    CASTBAR_FIELDS = CASTBAR_FIELDS,
    LOAD_CONDITIONS = LOAD_CONDITIONS,
    STATUS_ANCHORS = STATUS_ANCHORS,
    DEFAULT_SYMBOLS = DEFAULT_SYMBOLS,
    STATUS_CONTROLS = STATUS_CONTROLS,
    TEXT_ANCHORS = TEXT_ANCHORS,
    HP_MODES = HP_MODES,
    POWER_MODES = POWER_MODES,
    BOSS_LAYOUT_OPTIONS = BOSS_LAYOUT_OPTIONS,
    SEPARATORS = SEPARATORS,
    PORTRAIT_RENDER = PORTRAIT_RENDER,
    PORTRAIT_SHAPES = PORTRAIT_SHAPES,
    PORTRAIT_BORDERS = PORTRAIT_BORDERS,
    GetConf = GetConf,
    GetGeneral = GetGeneral,
    DeepCopy = DeepCopy,
    UnitTopLabel = UnitTopLabel,
    -- The raw key of UnitTopLabel, for widgets that translate their own label.
    UnitTopLabelKey = function(unit) return UNIT_LABELS[unit] or tostring(unit or "") end,
    ControlMeta = UnitControlMeta,
    SettingMeta = UnitSettingMeta,
    -- Call sites keep Retail's disposition and reason arguments; nothing reads them.
    ReviewedMeta = UnitControlMeta,
    FindStatusSpec = FindStatusSpec,
    -- The arena frame count the aura copy walk reads.
    ARENA_SLOTS = ARENA_SLOTS,
    -- Read at load by the Copy To engine (Model/MSUF_Menu2_Model_UnitCopy.lua).
    DropUnsupportedUnits = DropUnsupportedUnits,
    CanonUnitKey = CanonUnitKey,
    EnsureUnitDB = EnsureUnitDB,
    -- Hides the Cooldown Manager anchor switch on clients that can never host a Cooldown Manager.
    CooldownAnchorSupported = MSUF.Require("MSUF_CooldownAnchorSupported", SELF),
})
