-- MSUF host API v1: the documented entry points another addon (the MSUF
-- Suite) uses for settings MSUF owns, instead of writing them into MSUF_DB.
--
--   MSUF_HostAPI.version                      1
--   MSUF_HostAPI.ApplyUIScaleProfile(spec)    -> ok, reason
--       spec = { msufScale = number (default 1),
--                global = nil | { preset = "pixel" | "custom", scale = number } }
--       reason: "combat", "unavailable" (no scale owner or settings) or
--       "invalid" (a malformed spec); a refusal writes nothing. "failed": one
--       of MSUF's scale appliers raised; the error is reported, MSUF's scale
--       settings are put back as they were and MSUF's scale is applied from
--       them again.
--   MSUF_HostAPI.SetResourceStack(mode, force) -> changed, applied
--       mode "cooldown": class resource and detached player power bar on the
--       cooldown manager. changed: a stack value was written; applied: the four
--       appliers ran (always when changed, and with force also when nothing
--       changed). Unknown modes and a missing database change nothing.
--   MSUF_HostAPI.GetResourceStack()           -> "cooldown" | nil
--   MSUF_HostAPI.GetKickReady()               -> table | nil
--       The interrupt-ready engine for consumers outside MSUF's castbars
--       (MSUF.KickReady, documented in Castbars/MSUF_InterruptReady.lua);
--       added 2026-10-07 without a version change, so callers test for the
--       function. nil only on a build without that engine.
--   MSUF_HostAPI.GetIconSkins()               -> table | nil
--       The icon skins for painters outside MSUF's auras (the Suite's cooldown
--       manager and action bars): the interface table documented in
--       Auras3/MSUF_Auras3_IconSkins_Host.lua, with its own version (1).
--       Added 2026-10-17 without a version change, so callers test for the
--       function. nil on Classic clients and on a build without icon skins.
--   MSUF_HostAPI.GetStutterMonitor(load)      -> table | nil
--       The stutter monitor (MSUF_Menu2_StutterMonitor.lua in the Options
--       addon, its own version 1): Start(), Stop(), IsRunning(), ShowReport()
--       and GetReport(). load = true loads the Options addon first. Added
--       2026-11-28 without a version change, so callers test for the function.
--   MSUF_HostAPI.GetFrameShapes()             -> table
--       The frame shapes in the Suite's terms (family, size and lean per part:
--       Parts, Label, Get, Set, Revision; Open and SetFollowSource for the
--       menu's Frame shape part): the interface table documented in
--       Runtime/MSUF_FrameShapes.lua, with its own version (1). Added
--       2026-12-19 without a version change, so callers test for the function.
--
-- The same table is MSUF.HostAPI, and its functions are on the addon
-- namespace too. Every owner below loads before this file; they are resolved
-- once, at the first call (after the whole core has loaded), and kept here.
-- The interrupt-ready engine and the frame shapes load after this file and the
-- icon skin interface only on Mainline clients; all three are read at each call.
local _, MSUF = ...
local type = type
local UtilInCombat = MSUF.Util.InCombat
local UnitAffectingCombat = UnitAffectingCombat
local pairs, tonumber = pairs, tonumber
local Optional = MSUF.Optional
-- Each scale step runs in its own turn (MSUF.RunEach): a raise goes to the
-- error handler and the apply goes on. The write sets scaleWritten last, so it
-- stays false after a raise; read and reset at once, so a nested apply cannot
-- answer for this one.
local RunEach = MSUF.RunEach
local ONE_STEP = { true }
local scaleWritten = false
local function RunStep(_, _, step, ...)
    step(...)
end

local HOST_API_FILE = "Runtime/MSUF_HostAPI.lua"
-- The clamps of ApplyMsufScale and SetGlobalUiScale (Runtime/MSUF_UIScaleRuntime.lua).
local MSUF_SCALE_MIN, MSUF_SCALE_MAX = 0.25, 2.0
local GLOBAL_SCALE_MIN, GLOBAL_SCALE_MAX = 0.3, 1.5
local RESOURCE_STACK_COOLDOWN = "cooldown"
-- MSUF_ClassPower_Apply only reads its options, so one table serves every call.
local CLASS_POWER_PLAYER_HP = { playerHP = true }

local scaleResolved, applyMsufScale, resetGlobalScale, setGlobalScale, applyProfileGlobalScale
local resourcesResolved, ensureCooldownObservers, applyPowerLayout, applyClassPower, notifyConfigChanged

-- The scale owner is optional to the caller: without it the setter answers
-- "unavailable", as the Suite's own code did with an older host.
local function ScaleExport(name)
    local value = Optional(name)
    if type(value) == "function" then return value end
    return nil
end

local function ResolveScale()
    scaleResolved = true
    applyMsufScale = ScaleExport("MSUF_ApplyMsufScale")
    resetGlobalScale = ScaleExport("MSUF_ResetGlobalUiScale")
    setGlobalScale = ScaleExport("MSUF_SetGlobalUiScale")
    applyProfileGlobalScale = ScaleExport("MSUF_ApplyCurrentProfileGlobalUiScale")
end

-- The resource appliers are the host's own hard dependencies. A missing one
-- raises before any write, on every call, until all four resolve.
local function ResolveResources()
    local Require = MSUF.Require
    ensureCooldownObservers = Require("MSUF_EnsureCooldownWidthObservers", HOST_API_FILE)
    applyPowerLayout = Require("MSUF_ApplyPowerBarEmbedLayout_ForUnitKey", HOST_API_FILE)
    applyClassPower = Require("MSUF_ClassPower_Apply", HOST_API_FILE)
    notifyConfigChanged = Require("MSUF_UFCore_NotifyConfigChanged", HOST_API_FILE)
    resourcesResolved = true
end

-- A finite number inside [minimum, maximum] (NaN and both infinities fail).
local function InRange(value, minimum, maximum)
    return type(value) == "number" and value >= minimum and value <= maximum
end

-- The host API's combat question for its refusals; Menu2's page-reset
-- providers ask it too. The shared helper answers from the lockdown (and, on
-- clients that track it, this frame's combat edge). The player's combat flag
-- closes the gap while PLAYER_REGEN_DISABLED is dispatched, when
-- InCombatLockdown() still answers false: Blizzard's AssistedCombatManager
-- reads UnitAffectingCombat("player") in that handler as the new state. Not a
-- guard for protected writes, which still ask InCombatLockdown().
local function PlayerInCombat()
    return UtilInCombat() == true or UnitAffectingCombat("player") == true
end

-- MSUF's scale settings, saved before ApplyUIScaleProfile writes them and put
-- back when an applier raises: the setter's own fields, and the ones the scale
-- owner writes too (EnsureGlobalUiScaleTable sets disableScaling; UIScale keeps
-- its identity and gets its saved contents back). Held in upvalues and one
-- reused table, so an apply allocates nothing.
local savedMsufUiScale, savedUiScale, savedPreset, savedValue, savedDisableScaling, savedUIScale
local savedUIScaleFields = {}

local function ClearTable(t)
    for key in pairs(t) do t[key] = nil end
end

local function SaveScaleSettings(general)
    savedMsufUiScale, savedUiScale = general.msufUiScale, general.uiScale
    savedPreset, savedValue = general.globalUiScalePreset, general.globalUiScaleValue
    savedDisableScaling, savedUIScale = general.disableScaling, general.UIScale
    ClearTable(savedUIScaleFields)
    if type(savedUIScale) == "table" then
        for key, value in pairs(savedUIScale) do savedUIScaleFields[key] = value end
    end
end

local function PutScaleSettingsBack(general)
    general.msufUiScale, general.uiScale = savedMsufUiScale, savedUiScale
    general.globalUiScalePreset, general.globalUiScaleValue = savedPreset, savedValue
    general.disableScaling = savedDisableScaling
    if type(savedUIScale) == "table" then
        ClearTable(savedUIScale)
        for key, value in pairs(savedUIScaleFields) do savedUIScale[key] = value end
    end
    general.UIScale = savedUIScale
end

-- The fields and the applier order of the Suite's former Installer code.
local function WriteScaleProfile(_, _, general, msufScale, global)
    general.msufUiScale = msufScale
    general.uiScale = nil
    applyMsufScale(msufScale)
    resetGlobalScale(true)
    if global then
        general.UIScale = type(general.UIScale) == "table" and general.UIScale or {}
        general.UIScale.Enabled = true
        general.UIScale.Scale = global.scale
        general.globalUiScalePreset = global.preset
        general.globalUiScaleValue = global.scale
        setGlobalScale(global.scale, true)
    end
    scaleWritten = true
end

local function ApplyUIScaleProfile(spec)
    if PlayerInCombat() then return false, "combat" end
    if not scaleResolved then ResolveScale() end
    local db = MSUF_DB
    local general = type(db) == "table" and db.general
    if not (applyMsufScale and resetGlobalScale) or type(general) ~= "table" then return false, "unavailable" end
    if type(spec) ~= "table" then return false, "invalid" end
    local msufScale = spec.msufScale
    if msufScale == nil then msufScale = 1 end
    if not InRange(msufScale, MSUF_SCALE_MIN, MSUF_SCALE_MAX) then return false, "invalid" end
    local global = spec.global
    if global ~= nil then
        if type(global) ~= "table" or (global.preset ~= "pixel" and global.preset ~= "custom")
            or not InRange(global.scale, GLOBAL_SCALE_MIN, GLOBAL_SCALE_MAX) then
            return false, "invalid"
        end
        if not setGlobalScale then return false, "unavailable" end
    end
    SaveScaleSettings(general)
    scaleWritten = false
    RunEach(ONE_STEP, WriteScaleProfile, general, msufScale, global)
    local written = scaleWritten
    scaleWritten = false
    if written then
        savedUIScale = nil
        return true
    end
    -- The settings go back; MSUF's scale is applied from them again (the frame
    -- scale in GetSavedMsufScale's fallback order, then the global scale as a
    -- profile load applies it, each tried on its own); the settings go back once
    -- more, since the re-apply itself writes UIScale and disableScaling.
    PutScaleSettingsBack(general)
    RunEach(ONE_STEP, RunStep, applyMsufScale, tonumber(savedMsufUiScale) or tonumber(savedUiScale) or 1)
    if applyProfileGlobalScale then RunEach(ONE_STEP, RunStep, applyProfileGlobalScale) end
    PutScaleSettingsBack(general)
    savedUIScale = nil
    return false, "failed"
end

-- The player half of the cooldown stack.
local function PlayerOnCooldownStack(player)
    return player.showPowerBar == true and player.powerBarDetached == true
        and player.detachedPowerBarAnchorToClassPower == true and player.detachedPowerBarSyncClassPower == true
        and player.detachedPowerBarAnchorMode == "CENTER"
        and player.detachedPowerBarOffsetX == 0 and player.detachedPowerBarOffsetY == -4
end

-- Every field SetResourceStack writes already holds its value.
local function CooldownStackComplete(bars, player)
    return bars.showClassPower == true and bars.classPowerAnchorToCooldown == true
        and bars.classPowerCooldownTopAnchor == true
        and bars.classPowerWidthMode == "cooldown" and bars.detachedPowerBarWidthMode == "cooldown"
        and bars.classPowerOffsetX == 0 and bars.classPowerOffsetY == 0
        and PlayerOnCooldownStack(player)
end

local function GetResourceStack()
    local db = MSUF_DB
    if type(db) ~= "table" or type(db.bars) ~= "table" or type(db.player) ~= "table" then return nil end
    if db.bars.classPowerAnchorToCooldown == true and PlayerOnCooldownStack(db.player) then
        return RESOURCE_STACK_COOLDOWN
    end
    return nil
end

-- The appliers keep their own combat deferral of protected work; this setter
-- adds no combat rule. A stack that is already complete writes nothing and,
-- unless forced (the Suite's installer re-applies its stack), runs no applier.
local function SetResourceStack(mode, force)
    if mode ~= RESOURCE_STACK_COOLDOWN then return false, false end
    local db = MSUF_DB
    if type(db) ~= "table" or type(db.bars) ~= "table" or type(db.player) ~= "table" then return false, false end
    local bars, player = db.bars, db.player
    local changed = not CooldownStackComplete(bars, player)
    if not changed and force ~= true then return false, false end
    if not resourcesResolved then ResolveResources() end
    -- The fields and the applier order of the Suite's former Profiles code.
    bars.showClassPower = true
    bars.classPowerAnchorToCooldown = true
    bars.classPowerCooldownTopAnchor = true
    bars.classPowerWidthMode = "cooldown"
    bars.detachedPowerBarWidthMode = "cooldown"
    bars.classPowerOffsetX, bars.classPowerOffsetY = 0, 0
    player.showPowerBar = true
    player.powerBarDetached = true
    player.detachedPowerBarAnchorToClassPower = true
    player.detachedPowerBarSyncClassPower = true
    player.detachedPowerBarAnchorMode = "CENTER"
    player.detachedPowerBarOffsetX, player.detachedPowerBarOffsetY = 0, -4
    ensureCooldownObservers()
    applyPowerLayout("player", true)
    applyClassPower(CLASS_POWER_PLAYER_HP)
    notifyConfigChanged("player", false, true, "SuiteResourceStack")
    return changed, true
end

local function GetKickReady()
    return MSUF.KickReady
end

local function GetIconSkins()
    local auras = MSUF.MSUF_Auras3
    local skins = auras and auras.IconSkins
    return skins and skins.Host or nil
end

-- Plain name formatting is shared with optional Suite consumers. Resolve only
-- after core load; the text engine loads after this host facade.
local nameFormatter
local function SampleNameColor(state, npcKind)
    local spec = state.MSUFSpec
    local text = spec.text
    if npcKind then
        if text.nameColor then
            local color = text.nameColor
            return color.r, color.g, color.b, color.a
        end
        local typeColor = text.npcColorMode == "type" and text.npcTypeColorText ~= false
        if typeColor or text.nameNpcColor or text.nameNpcClassColor then
            local r, g, b = MSUF.UFText.NPCColor(typeColor and "npcCaster" or npcKind)
            return r, g, b, spec.textColor.a
        end
        local color = spec.textColor
        return color.r, color.g, color.b, color.a
    end
    return MSUF.UFText.NameTextColor(state)
end
local function NameplateDisplayName(value, unit)
    local names = MSUF.CharacterNames
    if names then return names.Compose(unit, value) end
    return value
end
local function NameColorRevision()
    local config = MSUF.UF.Config
    local cache = config.settingsCache
    if not config.settingsCacheDirty and cache.dbRef == MSUF_DB and cache.settingsSerial == (config.serial or 0) then
        return cache.nameColorRevision
    end
end

local function GetNameFormatter()
    if not nameFormatter then
        nameFormatter = { version = 1, Resolve = MSUF.UFText.ResolveNameFormat,
            Format = MSUF.UFText.FormatName, Shared = MSUF.UF.Config.ResolveSharedFont, Nameplates = MSUF.UF.Config.ResolveNameplateFont,
            NameColor = MSUF.UFText.NameTextColor, NameColorRevision = NameColorRevision,
            SampleColor = SampleNameColor, DisplayName = NameplateDisplayName, ApplyScale = MSUF.Require("MSUF_ApplyFontScaleAnimationMode", HOST_API_FILE) }
    end
    return nameFormatter
end

-- FirstLoad is account-wide. Returning false on a new character tells the
-- Suite to keep frames even when Default was only assigned automatically.
local function OpenNewCharacterSetup()
    if MSUF_ActiveProfile ~= "Default" or not MSUF.SuiteLink.CanOpenInstaller() then return false end
    local key = MSUF.GetCharacterProfileKey()
    local char = key and MSUF_GlobalDB.char[key]
    if not char or not (MSUF_ProfileWasUnboundAtLogin or char.pendingFrameSetup) then return false end
    if MSUF.Require("MSUF_GetDefaultProfileForNewCharacters", HOST_API_FILE)() then return false end
    if MSUF.SuiteLink.OpenInstaller() ~= true then return false end
    -- Closing without installing must survive a reload. A profile switch clears this.
    char.pendingFrameSetup = true
    return true
end

local function OpenUnitFrameSetup(freshOnly)
    if PlayerInCombat() then return false end
    local firstLoad = MSUF.FirstLoad6
    local state = freshOnly and firstLoad and firstLoad:GetState()
    if freshOnly and not (state and state.installKind == "fresh" and state.status == "pending") then
        return OpenNewCharacterSetup()
    end
    if not MSUF.OpenOptionsFromLauncher then return false end
    -- The already loaded menu can open successfully without returning a value.
    local opened = MSUF.OpenOptionsFromLauncher("home", function() MSUF.MSUF2.OpenUnitFrameSetup() end)
    -- The delayed first open must not reopen Core over the pending Suite preview.
    if state and opened ~= false then firstLoad.NoteFirstOpen() end
    return opened ~= false
end

local TOOLTIP_KEYS = {
    unitTooltipProvider = { GAME = true, MSUF = true },
    unitTooltipAnchor = { EXTERNAL = true, FIXED = true, CURSOR = true },
    unitTooltipMode = { ALWAYS = true, OOC = true, COMBAT_MODIFIER = true, MODIFIER = true, NEVER = true },
    unitTooltipModifier = { ALT = true, CTRL = true, SHIFT = true },
}

local function GetUnitFrameTooltipSetting(key)
    if MSUF.Util.IsSecret(key) or type(key) ~= "string" or not TOOLTIP_KEYS[key] then return end
    return MSUF.Tooltips.GetGeneral()[key]
end

-- Whether this host knows a tooltip choice: the Suite's page offers only those.
local function AcceptsUnitFrameTooltipSetting(key, value)
    if MSUF.Util.IsSecret(key) or MSUF.Util.IsSecret(value) then return false end
    if type(key) ~= "string" or type(value) ~= "string" then return false end
    local allowed = TOOLTIP_KEYS[key]
    return allowed ~= nil and allowed[value] == true
end

local function SetUnitFrameTooltipSetting(key, value)
    if PlayerInCombat() or not AcceptsUnitFrameTooltipSetting(key, value) then return false end
    local tooltips = MSUF.Tooltips
    local general = tooltips.GetGeneral()
    general[key] = value
    tooltips.Normalize(general)
    tooltips.Refresh()
    if key == "unitTooltipProvider" or key == "unitTooltipAnchor" then
        local auras = MSUF.MSUF_Auras3
        if auras and auras.RequestApply then auras.RequestApply("shared", "SUITE_UNIT_TOOLTIP") end
    end
    return true
end

local function PartyCastAnchor(unit)
    if MSUF.Util.IsSecret(unit) or type(unit) ~= "string" or not unit:match("^party[1-4]$") then return end
    local group = MSUF.GF
    local frame = group and group.FrameForUnit and group.FrameForUnit(unit)
    if frame and frame._msufGFKind == "party" then return frame end
end

local function SetPlayerSpellCastColors(text)
    local player = MSUF.Castbars and MSUF.Castbars.Player
    if player and player.SetSpellColors then return player.SetSpellColors(text) end
    return false
end

-- The monitor lives in the load-on-demand Options addon; load loads it
-- (outside combat, through the normal Options loader) when it is absent.
local function GetStutterMonitor(load)
    if load == true and not MSUF.StutterMonitor then
        local ensure = MSUF.PublicGlobals.MSUF_EnsureOptionsLoaded
        if ensure then ensure("stutter monitor") end
    end
    return MSUF.StutterMonitor
end

local function TargetHealthAnchor()
    local frame = MSUF.UF.GetFrame("target")
    return frame and frame.Health
end

-- Only an opened installer may demand Options. Older hosts have no such parts.
local function SetupPart(key)
    if PlayerInCombat() then return end
    if not MSUF.OptionsLODReady and not MSUF.PublicGlobals.MSUF_EnsureOptionsLoaded("setup preview") then return end
    return MSUF.MSUF2[key]
end

local API = {
    version = 1,
    OpenUnitFrameSetup = OpenUnitFrameSetup,
    GetSetupPreview = function() return SetupPart("SetupPreview") end,
    GetProfileTransfer = function() return SetupPart("ProfileTransfer") end,
    PlaySetupSound = MSUF.PlaySetupSound,
    QuickSetup = function(open) return MSUF.FirstLoad6.QuickSetup(open) end,
    GetBlizzardUiScale = MSUF.GetBlizzardUiScale,
    ApplyUIScaleProfile = ApplyUIScaleProfile,
    SetResourceStack = SetResourceStack,
    SetClassPowerPlate = function(parent, width, height, legacy)
        MSUF.ClassPowerConfig.SetPlate(parent, width, height, legacy)
    end,
    GetResourceStack = GetResourceStack,
    GetKickReady = GetKickReady,
    GetNameplateSettings = function() return MSUF.NameplateSettings end,
    GetIconSkins = GetIconSkins,
    GetFrameShapes = function() return MSUF.FrameShapes.Host end,
    GetNameFormatter = GetNameFormatter,
    TargetHealthAnchor = TargetHealthAnchor,
    PartyCastAnchor = PartyCastAnchor,
    SetPlayerSpellCastColors = SetPlayerSpellCastColors,
    -- Optional v1 getter for the native owner after anchoring and before SetUnit.
    GetSharedUnitTooltipOwner = MSUF.Tooltips and MSUF.Tooltips.GetSharedUnitTooltipOwner,
    GetNativeUnitFrameTooltip = function() return MSUF.Tooltips.NativeUnitTooltip end,
    GetUnitFrameTooltipSetting = GetUnitFrameTooltipSetting,
    SetUnitFrameTooltipSetting = SetUnitFrameTooltipSetting,
    AcceptsUnitFrameTooltipSetting = AcceptsUnitFrameTooltipSetting,
    SetUnitFrameTooltipPanelStyler = function(styler) return MSUF.Tooltips.SetPanelStyler(styler) end,
    -- Optional v1 diagnostic shared by the slash command and Suite Dev Mode.
    GetTaintReport = function() return MSUF.TaintReport end,
    GetStutterMonitor = GetStutterMonitor,
    GetProfileWorkbench = function() return MSUF.ProfileWorkbench end,
    -- The Suite's Unit Frames fallbacks (class power on its target plate, Blizzard player auras) follow this.
    UnitFramesOff = function()
        return MSUF.Lifecycle.SystemOff("unitframes") or MSUF.Lifecycle.SystemWantedOff("unitframes")
    end,
    Profiles_BeginImport = function(text, name, legacyRetail)
        return MSUF.ProfileImportReview.BeginImport(text, name, legacyRetail)
    end,
}
MSUF.HostAPI = API
MSUF.HostAPIPlayerInCombat = PlayerInCombat
MSUF.ApplyUIScaleProfile = ApplyUIScaleProfile
MSUF.SetResourceStack = SetResourceStack
MSUF.GetResourceStack = GetResourceStack
MSUF.ExportPublic("MSUF_HostAPI", API)
