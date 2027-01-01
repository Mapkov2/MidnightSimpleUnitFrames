--- ClassPower/MSUF_CP_Controller.lua - class resource controller
--- Features:
--- 1. ClassPower (segmented): Combo Points, Holy Power, Soul Shards (incl.
--- fractional for Destruction), Arcane Charges, Chi, Essence.
--- 2. DK Runes: individual per-rune cooldown animation + sort order.
--- 3. DH Devourer: Soul Fragments (aura-based, normalized 0-1, dual color).
--- 4. Enh Shaman: Maelstrom Weapon stacks (aura-based segments).
--- 5. Vehicle: auto-switch to combo points in vehicle UI.
--- 6. AltMana: extra Mana bar for dual-resource specs.
--- 7. Stagger: Brewmaster Monk stagger bar (3-color threshold).
--- Architecture:
--- - Self-contained: own event frame, own DB defaults, own layout.
--- - This file orchestrates: refresh stages, event dispatch and the public
---   API. Cold configuration, colours, surfaces, the player-aura cache, the
---   central OnUpdate driver and the event bindings live in the
---   MSUF_CP_Controller_*.lua modules it binds at load.
--- - Independent overlay (Unhalted approach): no HP bar reservation.
--- - Render modes: each class/spec resolves to a render mode at FullRefresh.
--- Hot-path dispatch is a single mode check - zero branching for inactive.
--- - Secret-safe: raw UnitPower/UnitPowerMax (2 args), nil-guarded.
--- - Max performance: Rune and Essence use native 12.1 duration objects;
--- Ebon is fully AuraContainer-owned. Lua polling remains only for active
--- Stagger or a degraded non-Ebon API path.


local MSUF = select(2, ...)
if MSUF.PublicGlobals.__MSUF_ClassPower_Loaded then return end
MSUF.ExportPublic("__MSUF_ClassPower_Loaded", true)
local FILE = "ClassPower/MSUF_CP_Controller.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local ExportPublic = MSUF.ExportPublic

local CoreUnitFrame = MSUF.Require("MSUF_CP_CoreUnitFrame", FILE)

local type, tonumber, tostring, pairs = type, tonumber, tostring, pairs

local GetUnitChargedPowerPoints = GetUnitChargedPowerPoints
local math_floor = math.floor
local math_min = math.min
local wipe = wipe
local CreateFrame = CreateFrame
local UnitPower, UnitPowerMax = UnitPower, UnitPowerMax
local NativeUnitPowerMax = UnitPowerMax
local UnitPowerDisplayMod = UnitPowerDisplayMod
local UnitHasVehicleUI = UnitHasVehicleUI
local InCombatLockdown = InCombatLockdown
local InCombat = MSUF.Util.InCombat
local GetTime = GetTime
local C_Timer = C_Timer
local GetBarTexture = MSUF.Require("MSUF_GetBarTexture", FILE)
local ScheduleOnce = MSUF.Require("MSUF_ScheduleOnce", FILE)
local SMOOTH_INTERP = Enum and Enum.StatusBarInterpolation
SMOOTH_INTERP = SMOOTH_INTERP and SMOOTH_INTERP.ExponentialEaseOut or nil

--- Spell API (player-only class resources; unitframe aura display is native 12.1)
local C_Spell = C_Spell

--- Secret-value guard (Midnight/12.1)
local NotSecret = MSUF.Secrets.NotSecret
local IsSecret = issecretvalue

local CanAccessTableValue = MSUF.Secrets.CanAccessTable


local GetSpec = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization)
    or GetSpecialization


local PLAYER_CLASS = select(2, UnitClass("player"))

-- A Classic resource can be inactive in the current form/spec but still needs
-- an Edit Mode anchor. Keep the eligibility tied to the resources each flavor
-- actually implements; a Warrior should not acquire a phantom Combo mover.
local function CP_CanEditInactiveClassResource()
    local client = MSUF.Client
    if client.IsForever or client.IsVanilla or client.IsTBC then
        return PLAYER_CLASS == "ROGUE" or PLAYER_CLASS == "DRUID"
    end
    if client.IsMists then
        return PLAYER_CLASS == "ROGUE" or PLAYER_CLASS == "DRUID"
            or PLAYER_CLASS == "DEATHKNIGHT" or PLAYER_CLASS == "PALADIN"
            or PLAYER_CLASS == "WARLOCK" or PLAYER_CLASS == "MAGE"
            or PLAYER_CLASS == "MONK" or PLAYER_CLASS == "PRIEST"
    end
    return false
end


local CPConst = MSUF.Require("MSUF_CP_CONST", FILE)
local CPK = CPConst.CPK or {
    MODE = { NONE = 0, SEGMENTED = 1, FRACTIONAL = 2, RUNE_CD = 3, AURA_SEGMENTED = 4, AURA_SINGLE = 5,
        CONTINUOUS = 6, TIMER_BAR = 8, STAGGER = 9, IRONFUR = 10, NATIVE_AURA = 11 },
    SPEC = {}, SPELL = {}, BAL = {}, THRESH = {},
}
local TIP = CPConst.TIP or {}
local PT = CPConst.PT or {}
local POWER_TYPE_TOKENS = CPConst.POWER_TYPE_TOKENS or {}


local ClientCP = MSUF.CPClient
local IS_CLASSIC = MSUF.Client.IsClassic == true
if IS_CLASSIC then
    ClientCP = assert(MSUF.CPClassicRouting, "Classic ClassPower routing must load first")
    UnitPower = ClientCP.UnitPower or UnitPower
    UnitPowerDisplayMod = ClientCP.UnitPowerDisplayMod or UnitPowerDisplayMod
    UnitPowerMax = ClientCP.UnitPowerMax or UnitPowerMax
end
-- The provider's own optional table (WoW Forever routes target-combo checks through it), read once.
local ClientCPProvider = ClientCP and ClientCP.Client

--- Resolved once, on the Classic clients only: no Classic game type loads a
--- Blizzard call site for this entry point, so the Classic build must not
--- assume it and keeps the client decision off the refresh path. Midnight and
--- WoW Forever keep the direct call below.
local ClassicSpellMaxApplications
if IS_CLASSIC then
    local maxApplications = C_Spell and C_Spell.GetSpellMaxCumulativeAuraApplications
    if type(maxApplications) == "function" then ClassicSpellMaxApplications = maxApplications end
end


local CPCoreBuilders = CPConst.BuilderRegistry("MSUF_CP_CORE_BUILDERS")
local CPModeBuilders = CPConst.BuilderRegistry("MSUF_CP_MODE_BUILDERS")
local CPFeatureBuilders = CPConst.BuilderRegistry("MSUF_CP_FEATURE_BUILDERS")

-- Internal load contracts. Lazy Ironfur validates its builder now and its
-- instance on first enabled refresh, preserving the default-off frame budget.
local CP_BuilderContracts = {
    CONTROLLER_CONFIG = "_cpDB:table RefreshConfig ClassPowerEnabled PlayerHPBarEnabled PlayerManaOverrideEnabled "
        .. "AnyFeatureEnabled EnsureDefaults GetClassPowerType GetModeEventProfile ComputeStructuralSignature "
        .. "ResolveTexture ResolveClassPowerHeight DruidFormVisibility",
    CONTROLLER_COLORS = "ResolveMWAbove5Color ResolveClassPowerColor ResolveClassPowerBgColor InvalidateCaches ResetTokens "
        .. "ResolveChargedColor ResolveChargedBgColor ResolveSlotColorMode ResolveSlotColor ResolveFullResourceColor",
    CONTROLLER_AURAS = "Get Rebuild ProcessUnitAuraUpdate RefreshActive bySpell:table",
    BUILD = "CP_EnsureBars CP_Create CP_EnsureRuneText CP_EnsureMainText",
    LAYOUT = "CP_Layout PlaceContainer",
    PRESENTATION = "CDM_GetScaledWidth CP_ApplyFont CP_ApplyColors CP_RefreshTexture",
    CONTROLLER_SURFACE = "ClearAugCompositeState ApplyRuneSortOrder ResolveEbonHost GetEbonStyle EnsureHiddenAnchorGeometry",
    EBON_MIGHT = "ApplyTextStyle RefreshStyle SetActive",
    CONTROLLER_TICKER = "Stop SyncRuntimeOnUpdates IsActive",
    ALT_MANA = "NeedsAltManaBar AM_Create AM_Layout AM_ApplyColor AM_UpdateValue AM_RefreshTexture AM_ApplyText",
    PLAYER_HP = "PHP:table Refresh ApplyFont RefreshTextures Hide",
    PLAYER_HP_REQUIRE = "",
    CONTROLLER_EVENTS = "SetStructuralEventsBound RefreshEventBindings ShouldUseFrequentPowerEvents ShouldUseLiteBindings StructuralEventsBound",
    SEGMENTED = "Update StopEssenceOnUpdates RuntimeTick",
    FRACTIONAL = "Update",
    AURA = "UpdateSegmented UpdateSingle",
    CONTINUOUS = "Update",
    STAGGER = "Update RuntimeTick",
    RUNE = "Update StopOnUpdates RuntimeTick",
    TIMER = "Update",
    IRONFUR = "Update SetActive InvalidateLayout RefreshVisual RefreshVisibility",
    SPECIALS = "OnWarlockCastStart OnWarlockCastEnd OnTipOfTheSpearSpellCast OnSpellTrackerReset",
    RUNTIME = "OnPowerUpdate OnAuraUpdate OnRuneUpdate OnSpellcastStart OnSpellcastEnd OnManaUpdate "
        .. "HandleMaxPowerEvent HandleDisplayPowerEvent HandleRareStructuralEvent",
}
local function CP_RequireBuilder(registry, name)
    local builder = registry[name]
    if type(builder) ~= "function" then
        error("MSUF: missing required ClassPower builder '" .. name .. "' required by " .. FILE, 2)
    end
    return builder
end
local function CP_CallBuilder(registry, name, env)
    local result = CP_RequireBuilder(registry, name)(env)
    local expected = name == "PLAYER_HP_REQUIRE" and "function" or "table"
    if type(result) ~= expected then
        error("MSUF: invalid return from ClassPower builder '" .. name .. "': expected " .. expected, 2)
    end
    if expected == "table" then
        for field, kind in CP_BuilderContracts[name]:gmatch("([%w_]+):?([%w_]*)") do
            if kind == "" then kind = "function" end
            if type(result[field]) ~= kind then
                error("MSUF: invalid ClassPower builder '" .. name .. "' return." .. field .. ": expected " .. kind, 2)
            end
        end
        if name == "CONTINUOUS" and IS_CLASSIC and type(result.UpdateSigned) ~= "function" then
            error("MSUF: invalid ClassPower builder 'CONTINUOUS' return.UpdateSigned", 2)
        end
    end
    return result
end
if MSUF.Client.SupportsClassResource("IRONFUR") then CP_RequireBuilder(CPModeBuilders, "IRONFUR") end

local function CP_Noop() end


--- Hunter Survival: Tip of the Spear (talent 260285)
--- Evoker Augmentation: native 12.1 Ebon Might duration text.


local NeedsAltManaBar = CP_Noop

local CPConfig = CP_CallBuilder(CPCoreBuilders, "CONTROLLER_CONFIG", {
    CPConst = CPConst,
    CPK = CPK,
    PT = PT,
    TIP = TIP,
    PLAYER_CLASS = PLAYER_CLASS,
    GetSpec = GetSpec,
    NotSecret = NotSecret,
    NeedsAltManaBar = function() return NeedsAltManaBar() end,
    GetClassPowerType = ClientCP and ClientCP.GetClassPowerType or nil,
    Client = ClientCPProvider,
})
local _cpDB = CPConfig._cpDB
local CP_GetModeEventProfile = CPConfig.GetModeEventProfile

local CPColors = CP_CallBuilder(CPCoreBuilders, "CONTROLLER_COLORS", {
    _cpDB = _cpDB,
    POWER_TYPE_TOKENS = POWER_TYPE_TOKENS,
})

local CP

local supportsCharged = MSUF.Client.SupportsClassResource("CHARGED")
local supportsRunes = MSUF.Client.SupportsClassResource("RUNES")
local function RefreshChargedPoints()
    if not supportsCharged then return end
    for index in pairs(CP.chargedMap) do
        CP.chargedMap[index] = nil
    end
    CP.chargedAny = false
    if type(GetUnitChargedPowerPoints) ~= "function" then return end

    local indices = GetUnitChargedPowerPoints("player")
    if not CanAccessTableValue(indices) or #indices == 0 then return end

    for i = 1, #indices do
        local idx = indices[i]
        if not IsSecret(idx) and type(idx) == "number" then
            CP.chargedMap[idx] = true
            CP.chargedAny = true
        end
    end
end

CP = {
    chargedMap = {},
    chargedAny = false,
    filledAlpha = 1.0,
    emptyAlpha = 0.3,
    autoHideActive = false,
    bars      = {},      --- [i] = StatusBar
    ticks     = {},      --- [i] = Texture (separator lines)
    bgTex     = nil,     --- background texture
    container = nil,     --- parent frame
    textFrame = nil,     --- Shared elevated overlay for resource and Rune text
    text      = nil,     --- FontString: resource count (e.g. "4")
    maxBars   = 0,       --- currently allocated bar count
    currentMax = 0,      --- current max power (e.g. 5 combo pts)
    powerType = nil,     --- current Enum.PowerType or string token
    renderMode = CPK.MODE.NONE,  --- active render mode
    modeDescriptor = CPConst.ModeDescriptors[CPK.MODE.NONE],
    isAuraPower = false, --- true ? driven by UNIT_AURA
    updateFn   = nil,    --- cached active mode update fn (avoids hot-path table lookups)
    modeProfile = nil,   --- cached active mode event profile for lite runtime bindings
    structuralFlags = nil, --- allocation-free structural state for rare/display-power checks
    structuralPowerType = nil,
    structuralRenderMode = nil,
    isVehicle = false,   --- true ? vehicle combo points active
    visible   = false,
    height    = 4,
    --- Warlock shard prediction state (Jay's approach: predicted post-cast value)
    wlPredDelta = 0,       --- shard delta for active cast (0 = no prediction)
    wlCastBarID = nil,     --- identity of the predicted cast, set with the delta
    wlCastGUID  = nil,
    runeOUAAny  = false,   --- true if any rune bar currently has an OnUpdate
    runeNativeAny = false, --- true while any Rune bar uses a native duration
    essenceOUAAny = false, --- true if Essence recharge pip has an OnUpdate
    essenceNativeAny = false, --- true while one Essence pip uses a native duration
    powerToken  = nil,     --- cached POWER_TYPE_TOKENS[powerType] for hot event filters
    visual      = nil,     --- compiled static visual runtime values for active mode
    slotR       = {},      --- persistent compiled per-slot colors (no refresh allocations)
    slotG       = {},
    slotB       = {},
    augCompositeActive = false, --- Ebon Might owns the Player Power bar
    ebonSensorDesired = false,
    ebonTextLayerRetryPending = false,
    ebonStyleRetryPending = false,
    augLifecycleRetryPending = false,
    augLifecycleDisablePending = false,
    augLifecycleTarget = nil,
    --- Spell Tracker state (Tip of the Spear only - Whirlwind is native aura-owned)
    spStacks    = 0,       --- current stack count
    spExpires   = nil,     --- GetTime() expiry timestamp (nil = no timer)
}

local CPAuras = assert(CP_CallBuilder(CPCoreBuilders, "CONTROLLER_AURAS", {
    CPConst = CPConst,
    CPK = CPK,
    IS_CLASSIC = IS_CLASSIC,
    NotSecret = NotSecret,
    CanAccessTableValue = CanAccessTableValue,
    CanAccessOptionalTableValue = MSUF.Secrets.CanAccessOptionalTable,
    C_UnitAuras = C_UnitAuras,
    GetTime = GetTime,
    wipe = wipe,
}), "MSUF_CP_Controller_Auras.lua must load first")

ExportPublic("MSUF_CP_GetTrackedPlayerAura", CPAuras.Get)

function MSUF.ClassPowerConfig.CreateVisualCompiler(CP, _cpDB, CPColors)
return function(powerType, renderMode, maxP)
    local b = _cpDB.bars or {}
    local visual = CP.visual
    if not visual then
        visual = {}
        CP.visual = visual
    elseif wipe then
        wipe(visual)
    else
        for k in pairs(visual) do visual[k] = nil end
    end

    local colorByType = _cpDB.colorByType ~= false
    local baseR, baseG, baseB
    if colorByType then
        baseR, baseG, baseB = CPColors.ResolveClassPowerColor(powerType)
    else
        baseR, baseG, baseB = 1, 1, 1
    end
    local bgR, bgG, bgB = CPColors.ResolveClassPowerBgColor(powerType)
    local chargedR, chargedG, chargedB = CPColors.ResolveChargedColor()

    visual.powerType = powerType
    CP.visualVersion = (CP.visualVersion or 0) + 1
    visual.version = CP.visualVersion
    visual.powerToken = POWER_TYPE_TOKENS[powerType] or (type(powerType) == "string" and powerType or nil)
    visual.renderMode = renderMode
    visual.maxP = maxP
    visual.colorByType = colorByType
    visual.showText = _cpDB.showText == true
    visual.showPrediction = _cpDB.showPrediction ~= false
    visual.showCharged = _cpDB.showCharged ~= false
    visual.smoothInterp = _cpDB.classSmooth and SMOOTH_INTERP or nil
    visual.filledAlpha = CP.filledAlpha
    visual.emptyAlpha = CP.emptyAlpha
    visual.bgAlpha = _cpDB.bgAlpha or 0.3
    visual.baseR, visual.baseG, visual.baseB = baseR, baseG, baseB
    visual.bgR, visual.bgG, visual.bgB = bgR, bgG, bgB
    visual.chargedR, visual.chargedG, visual.chargedB = chargedR, chargedG, chargedB
    visual.chargedBgR, visual.chargedBgG, visual.chargedBgB, visual.chargedBgA =
        CPColors.ResolveChargedBgColor(chargedR, chargedG, chargedB)
    visual.runeShowTime = b.runeShowTime ~= false
    visual.timerShowText = b.classPowerShowText == true
    local slotMode = CPColors.ResolveSlotColorMode(visual.powerToken)
    local segmentedMode = CPConst.ModeDescriptors[renderMode].pipColors
    visual.useSlotColors = segmentedMode and (slotMode == "ramp" or slotMode == "custom")
    visual.useFullColor, visual.fullR, visual.fullG, visual.fullB = CPColors.ResolveFullResourceColor(
        visual.powerToken, baseR, baseG, baseB)
    if not segmentedMode then visual.useFullColor = false end

    if visual.useSlotColors then
        visual.slotR, visual.slotG, visual.slotB = CP.slotR, CP.slotG, CP.slotB
        for i = 1, math_min(tonumber(maxP) or 0, 10) do
            local r, g, bl = CPColors.ResolveSlotColor(visual.powerToken, i, baseR, baseG, baseB)
            visual.slotR[i], visual.slotG[i], visual.slotB[i] = r, g, bl
        end
    end

    return visual
end
end
local CP_CompileVisual = MSUF.ClassPowerConfig.CreateVisualCompiler(CP, _cpDB, CPColors)

local CP_EnsureBars
local CP_Create
local CP_EnsureRuneText
local CP_EnsureMainText

do
    local build = CP_CallBuilder(CPCoreBuilders, "BUILD", {
            CP = CP,
            _cpDB = _cpDB,
            PLAYER_CLASS = PLAYER_CLASS,
            CreateFrame = CreateFrame,
            CP_ResolveTexture = CPConfig.ResolveTexture,
        })
    CP_EnsureBars = build.CP_EnsureBars
    CP_Create = build.CP_Create
    CP_EnsureRuneText = build.CP_EnsureRuneText
    CP_EnsureMainText = build.CP_EnsureMainText
end

local CP_ApplyFont
local CP_ApplyColors
local CP_RunActiveUpdate
local CP_RefreshTexture


-- Only combat, Edit Mode and Class Resource lifecycle changes can flip this
-- flag. The Power element owns the visual surfaces; it never reads power values
-- or adds an event/ticker for this preference.
-- The Power element's one alpha lane serves two requests: this out-of-combat
-- sync and the WoW Forever Druid form arrangement (a form without Player Power).
local function CP_ApplyPlayerPowerGate(frame, sync)
    local hidden = CP._playerPowerOocHidden == true or CP._formPowerHidden == true
    if CP._playerPowerGateHidden == hidden and CP._playerPowerOocFrame == frame then return end
    CP._playerPowerGateHidden = hidden
    CP._playerPowerOocFrame = frame
    sync(frame, hidden)
end

local function PlayerPowerVisibilitySetter()
    local sync = MSUF.UF and MSUF.UF.SetPlayerPowerClassResourceHidden
    if type(sync) == "function" then return sync end
end

local function CP_SyncPlayerPowerOOC(hidden)
    hidden = hidden == true
    local frame = CoreUnitFrame("player")
    if not frame then return end
    if CP._playerPowerOocHidden == hidden and CP._playerPowerOocFrame == frame then return end
    local sync = PlayerPowerVisibilitySetter()
    if not sync then return end
    CP._playerPowerOocHidden = hidden
    CP_ApplyPlayerPowerGate(frame, sync)
end

function CP.SetFormPlayerPowerHidden(hidden)
    hidden = hidden == true or nil
    if CP._formPowerHidden == hidden then return end
    CP._formPowerHidden = hidden
    local frame = CoreUnitFrame("player")
    local sync = PlayerPowerVisibilitySetter()
    if frame and sync then CP_ApplyPlayerPowerGate(frame, sync) end
end

-- Form rules compose with the container's normal Auto-Hide rules. Their
-- two owned child layers never need a power event or an OnUpdate. A Forever
-- form arrangement that leaves the Class Resource out hides bar and text.
function CP.RefreshDruidFormVisibility(editMode)
    if not CP.druidVisual then return end
    if editMode == nil then editMode = MSUF_UnitEditModeActive == true end
    local mode = (editMode or CP.isVehicle == true) and 1
        or (CP.formClassHidden and 4) or CPConfig.DruidFormVisibility()
    if CP.druidVisibilityMode == mode then return end
    CP.druidVisibilityMode = mode
    local barAlpha = (mode == 2 or mode == 4) and 0 or 1
    CP.druidVisual:SetAlpha(barAlpha)
    if CP.druidVisual._cpPaint then CP.druidVisual:_cpPaint("SetAlpha", barAlpha) end
    if CP.druidMarkVisual then CP.druidMarkVisual:SetAlpha(barAlpha) end
    if CP.textFrame then
        CP.textFrame:SetAlpha((mode == 3 or mode == 4) and 0 or 1)
        if CP.textFrame._cpPaint then CP.textFrame:_cpPaint("SetAlpha", (mode == 3 or mode == 4) and 0 or 1) end
    end
end

local CP_SetContainerShown

local function CP_SetContainerAlpha(alpha)
    local container = CP.container
    if container and container._msufCPAlpha ~= alpha then
        container:SetAlpha(alpha)
        if container._cpPaint then container:_cpPaint("SetAlpha", alpha) end
        container._msufCPAlpha = alpha
    end
end

local function CP_IsContainerProtected(container)
    local protected = container and container.IsProtected and container:IsProtected()
    if IsSecret and IsSecret(protected) then return true end
    return protected == true
end

local function CP_SetOocContainerHidden(hidden, b)
    local container = CP.container
    if not container then return false end
    if hidden then
        -- Protected containers stay on the alpha path even OOC so combat entry
        -- can never strand them hidden behind lockdown.
        if CP_IsContainerProtected(container) then
            if CP._oocContainerHidden then CP_SetOocContainerHidden(false, b) end
            CP_SetContainerAlpha(0)
            return false
        end
        if not CP._oocContainerHidden then
            if CP_SetContainerShown(false) then
                CP._oocContainerHidden = true
                container._msufOocHidden = true
            else
                CP_SetContainerAlpha(0)
                return false
            end
        end
        if container._msufCPAlpha ~= 1 then
            container:SetAlpha(1)
            container._msufCPAlpha = 1
        end
        if container._cpPaint then container:_cpPaint("SetAlpha", 0) end
        return true
    end
    if CP._oocContainerHidden then
        local bars = b or (_cpDB and _cpDB.bars) or {}
        if not CP_SetContainerShown(bars.showClassPower ~= false) then
            return false
        end
        CP._oocContainerHidden = nil
        container._msufOocHidden = nil
        if container._cpPaint then container:_cpPaint("SetAlpha", 1) end
    end
    return true
end

local function CP_CheckAutoHide(cur, maxP)
    if not CP.visible or not CP.container then return end
    if not CP.autoHideActive then
        CP_SetOocContainerHidden(false)
        if CP._playerPowerOocHidden then CP_SyncPlayerPowerOOC(false) end
        return
    end

    if MSUF_UnitEditModeActive == true then
        CP_SetOocContainerHidden(false)
        CP_SetContainerAlpha(1)
        if CP._playerPowerOocHidden then CP_SyncPlayerPowerOOC(false) end
        return
    end

    local b = _cpDB.bars or {}

    --- The combat event can arrive before lockdown. Aura-only resources such
    --- as Whirlwind may have no later power event to correct their visibility.
    if b.classPowerHideOOC and not InCombat() then
        if b.showClassPower ~= false and b.classPowerSyncPlayerPowerOOC then CP_SyncPlayerPowerOOC(true)
        elseif CP._playerPowerOocHidden then CP_SyncPlayerPowerOOC(false) end
        CP_SetOocContainerHidden(true, b)
        return
    end
    CP_SetOocContainerHidden(false, b)
    if CP._playerPowerOocHidden then CP_SyncPlayerPowerOOC(false) end

    local hideFull, hideEmpty = b.classPowerHideWhenFull, b.classPowerHideWhenEmpty
    if (hideFull or hideEmpty) and not IsSecret(cur) and cur ~= nil then
        if hideFull and not IsSecret(maxP) and maxP ~= nil and cur >= maxP and maxP > 0 then
            CP_SetContainerAlpha(0)
            return
        end
        if hideEmpty and cur <= 0 then
            CP_SetContainerAlpha(0)
            return
        end
    end

    --- Visible: restore alpha
    CP_SetContainerAlpha(1)
end

local CP_Layout

do
    local layout = CP_CallBuilder(CPCoreBuilders, "LAYOUT", {
            CP = CP,
            _cpDB = _cpDB,
            CPConst = CPConst,
            math_floor = math_floor,
            tonumber = tonumber,
            CreateFrame = CreateFrame,
            ResolveClassPowerBgColor = CPColors.ResolveClassPowerBgColor,
        })
    CP_Layout = layout.CP_Layout
    CP.PlaceContainer = layout.PlaceContainer
end

--- Secret-safe value update + per-bar coloring (charged/empowered support)
--- Phase 2 CP split: segmented / fractional / aura mode runners now live in
--- ClassPower/MSUF_CP_Modes.lua. The builders share CP state and bind their
--- API collaborators once at controller load.
local CP_UpdateValues
local CP_UpdateValues_Fractional
local CP_UpdateValues_AuraSegmented
local CP_UpdateValues_AuraSingle
local CP_UpdateValues_Continuous
local CP_UpdateValues_RuneCD
local CP_UpdateEbonHost
local CP_UpdateValues_Stagger
local CP_StopEssenceOnUpdates
local _essenceRuntimeTick
local _staggerRuntimeTick

do
    local commonEnv = {
        CP = CP,
        _cpDB = _cpDB,
        CPConst = CPConst,
        CPK = CPK,
        PT = PT,
        PLAYER_CLASS = PLAYER_CLASS,
        UnitPower = ClientCP and ClientCP.UnitPower or UnitPower,
        UnitPartialPower = UnitPartialPower,
        UnitPowerDisplayMod = UnitPowerDisplayMod,
        C_UnitAuras = C_UnitAuras,
        GetTrackedPlayerAura = CPAuras.Get,
        C_Spell = C_Spell,
        GetSpec = GetSpec,
        GetTime = GetTime,
        NotSecret = NotSecret,
        RefreshChargedPoints = RefreshChargedPoints,
        ResolveClassPowerColor = CPColors.ResolveClassPowerColor,
        ResolveClassPowerBgColor = CPColors.ResolveClassPowerBgColor,
        ResolveChargedColor = CPColors.ResolveChargedColor,
        ResolveSlotColor = CPColors.ResolveSlotColor,
        ResolveFullResourceColor = CPColors.ResolveFullResourceColor,
        ResolveMWAbove5Color = CPColors.ResolveMWAbove5Color,
        CP_CheckAutoHide = CP_CheckAutoHide,
        TIP = TIP,
        GetPowerRegenForPowerType = GetPowerRegenForPowerType,
        C_DurationUtil = C_DurationUtil,
        C_StringUtil = C_StringUtil,
        Enum = Enum,
        EnsureRuneText = CP_EnsureRuneText,
        EnsureMainText = CP_EnsureMainText,
        ApplyFont = function() CP_ApplyFont() end,
    }
    local segmented = CP_CallBuilder(CPModeBuilders, "SEGMENTED", commonEnv)
    CP_UpdateValues = segmented.Update
    CP_StopEssenceOnUpdates = segmented.StopEssenceOnUpdates
    _essenceRuntimeTick = segmented.RuntimeTick
    local fractional = CP_CallBuilder(CPModeBuilders, "FRACTIONAL", commonEnv)
    CP_UpdateValues_Fractional = fractional.Update
    local aura = CP_CallBuilder(CPModeBuilders, "AURA", commonEnv)
    CP_UpdateValues_AuraSegmented = aura.UpdateSegmented
    CP_UpdateValues_AuraSingle = aura.UpdateSingle

    commonEnv.UnitPower = UnitPower
    commonEnv.UnitPowerMax = UnitPowerMax
    commonEnv.TrackedPlayerAuras = CPAuras.bySpell
    local continuous = CP_CallBuilder(CPModeBuilders, "CONTINUOUS", commonEnv)
    CP_UpdateValues_Continuous = continuous.Update
    if IS_CLASSIC then CP.UpdateSignedContinuous = continuous.UpdateSigned end

    commonEnv.UnitStagger = UnitStagger
    commonEnv.UnitHealthMax = UnitHealthMax
    commonEnv.STAGGER_CONST = CPConst.STAGGER or {}
    local stagger = CP_CallBuilder(CPModeBuilders, "STAGGER", commonEnv)
    CP_UpdateValues_Stagger = stagger.Update
    _staggerRuntimeTick = stagger.RuntimeTick
    --- Ironfur is built lazily on the first enabled Guardian/Bear refresh so
    --- the default-off feature creates no frames and binds no events.
    CP.ironfur = nil
    CP.BuildIronfur = MSUF.Client.SupportsClassResource("IRONFUR") and PLAYER_CLASS == "DRUID" and function()
        return CP_CallBuilder(CPModeBuilders, "IRONFUR", {
            PLAYER_CLASS = PLAYER_CLASS,
            CP = CP,
            CPK = CPK,
            _cpDB = _cpDB,
            GetTime = GetTime,
            CP_CheckAutoHide = CP_CheckAutoHide,
            EnsureMainText = CP_EnsureMainText,
            ApplyFont = function() CP_ApplyFont() end,
        })
    end or nil
end

do
    local presentation = CP_CallBuilder(CPCoreBuilders, "PRESENTATION", {
            CP = CP,
            _cpDB = _cpDB,
            PT = PT,
            math_floor = math_floor,
            tonumber = tonumber,
            ResolveClassPowerColor = CPColors.ResolveClassPowerColor,
            ResolveClassPowerBgColor = CPColors.ResolveClassPowerBgColor,
            CP_ResolveTexture = CPConfig.ResolveTexture,
            RunActiveUpdate = function(powerType, maxP) return CP_RunActiveUpdate(powerType, maxP) end,
        })
    ExportPublic("MSUF_CDM_GetScaledWidth", presentation.CDM_GetScaledWidth)
    CP_ApplyFont = presentation.CP_ApplyFont
    CP_ApplyColors = presentation.CP_ApplyColors
    CP_RefreshTexture = presentation.CP_RefreshTexture
end

--- Apply-time surface helpers live in ClassPower/MSUF_CP_Controller_Surface.lua:
--- the Ebon Might host/style on the Player Power bar, the Aug composite reset,
--- the hidden anchor for a detached Power bar, the DK Rune display order and the
--- cooldown-frame width sync. The builder installs CP.GetEbonTextLevel and the
--- CP.CDMWidth* helpers on the shared state table; it runs after BUILD and
--- LAYOUT so the bound create/layout closures can be passed by value.
local CPSurface = CP_CallBuilder(CPCoreBuilders, "CONTROLLER_SURFACE", {
    CP = CP,
    _cpDB = _cpDB,
    CPConst = CPConst,
    ResolveClassPowerColor = CPColors.ResolveClassPowerColor,
    CP_ResolveTexture = CPConfig.ResolveTexture,
    CP_Create = CP_Create,
    CP_EnsureBars = CP_EnsureBars,
    CP_Layout = CP_Layout,
})

if not IS_CLASSIC then
    CP.ebonNative = CP_CallBuilder(CPCoreBuilders, "EBON_MIGHT", {
        CP = CP,
        EBON = CPConst.EBON or {},
        _cpDB = _cpDB,
        CreateFrame = CreateFrame,
        GetHost = CPSurface.ResolveEbonHost,
        GetStyle = CPSurface.GetEbonStyle,
        GetTextLevel = CP.GetEbonTextLevel,
    })
end
--- Classic: no Classic client has Evokers and no Classic TOC loads the Ebon
--- Might module that installs these hooks; the Aug lifecycle and the font and
--- visual refreshes call them unguarded.
if IS_CLASSIC and CP.SetEbonSensorActive == nil then
    CP.SetEbonSensorActive = function() return false end
    CP.ApplyEbonTextStyle = CP_Noop
end
--- MSUF_ClassPower_MountEbonMight (the Power element's mount callback) is
--- exported by the CONTROLLER_SURFACE builder next to the host resolver.



--- Rune cooldown animation and the Stagger fallback share one central driver.
--- Ebon Might is fully native in 12.1 and never enters this driver.
local CP_StopRuneOnUpdates

local _runeRuntimeTick

do
    local commonEnv = {
        CP = CP,
        _cpDB = _cpDB,
        CPK = CPK,
        NotSecret = NotSecret,
        GetTime = GetTime,
        GetRuneCooldown = GetRuneCooldown,
        --- Mists Death Knight rune types from the Classic routing; nil elsewhere.
        RuneTypes = ClientCP and ClientCP.RuneTypes or nil,
        UnitHasVehicleUI = UnitHasVehicleUI,
        ResolveClassPowerColor = CPColors.ResolveClassPowerColor,
        ResolveClassPowerBgColor = CPColors.ResolveClassPowerBgColor,
        CP_CheckAutoHide = CP_CheckAutoHide,
        CP_ApplyRuneSortOrder = CPSurface.ApplyRuneSortOrder,
        EnsureRuneText = CP_EnsureRuneText,
        ApplyFont = function() CP_ApplyFont() end,
    }

    local rune = CP_CallBuilder(CPModeBuilders, "RUNE", commonEnv)
    CP_UpdateValues_RuneCD = rune.Update
    CP_StopRuneOnUpdates = rune.StopOnUpdates
    _runeRuntimeTick = rune.RuntimeTick

    local timer = CP_CallBuilder(CPModeBuilders, "TIMER", commonEnv)
    CP_UpdateEbonHost = timer.Update
end

local CPTicker = assert(CP_CallBuilder(CPCoreBuilders, "CONTROLLER_TICKER", {
    CP = CP,
    CPK = CPK,
    CreateFrame = CreateFrame,
    PixelLayoutRegion = PixelLayoutRegion,
    StopRuneOnUpdates = CP_StopRuneOnUpdates,
    StopEssenceOnUpdates = CP_StopEssenceOnUpdates,
    RuneRuntimeTick = _runeRuntimeTick,
    EssenceRuntimeTick = _essenceRuntimeTick,
    StaggerRuntimeTick = _staggerRuntimeTick,
}), "MSUF_CP_Controller_Ticker.lua must load first")
local CP_StopCentralTick = CPTicker.Stop
local CP_SyncRuntimeOnUpdates = CPTicker.SyncRuntimeOnUpdates


local OnWarlockCastStart
local OnWarlockCastEnd
local OnTipOfTheSpearSpellCast
local OnSpellTrackerReset
local OnPowerUpdate
local OnAuraUpdate
local OnRuneUpdate
local OnSpellcastStart
local OnSpellcastEnd
local OnManaUpdate
local CP_HandleMaxPowerEvent
local CP_HandleDisplayPowerEvent
local CP_HandleRareStructuralEvent

do
    local specials = CP_CallBuilder(CPFeatureBuilders, "SPECIALS", {
            CP = CP,
            _cpDB = _cpDB,
            CPConst = CPConst,
            TIP = TIP,
            PLAYER_CLASS = PLAYER_CLASS,
            GetSpec = GetSpec,
            GetTime = GetTime,
            math_min = math_min,
            C_SpellBook = C_SpellBook,
            C_Timer = C_Timer,
            RunActiveUpdate = function() return CP_RunActiveUpdate(CP.powerType, CP.currentMax) end,
            RunAuraSegmentedUpdate = function()
                if CP_UpdateValues_AuraSegmented then
                    return CP_UpdateValues_AuraSegmented(CP.powerType, CP.currentMax)
                end
            end,
        })
    OnWarlockCastStart = specials.OnWarlockCastStart
    OnWarlockCastEnd = specials.OnWarlockCastEnd
    OnTipOfTheSpearSpellCast = specials.OnTipOfTheSpearSpellCast
    OnSpellTrackerReset = specials.OnSpellTrackerReset

end


local CP_RefreshEventBindings

--- A container is normally a plain child, but an external protected frame can
--- make it a protected anchor target. Keep combat visibility changes queued in
--- that case and apply the last requested state when lockdown ends.
CP_SetContainerShown = function(shown)
    local container = CP.container
    if not container then return false end
    shown = shown == true
    local protected = container.IsProtected and container:IsProtected()
    if InCombatLockdown and InCombatLockdown()
        and (IsSecret and IsSecret(protected) or protected == true) then
        CP.containerVisibilityPending = shown
        if CP_RefreshEventBindings then CP_RefreshEventBindings() end
        return false
    end
    CP.containerVisibilityPending = nil
    container:SetShown(shown)
    return true
end

-- Lazily allocate only the active class's native slots. No aura/cast event feed.
function CP.SyncNativeAuras()
    if not CP.nativeAuras and PLAYER_CLASS == "WARRIOR" then
        local build = MSUF.CPBuilders and MSUF.CPBuilders.NativeAuras
        if build then
            CP.nativeAuras = build({ CP = CP, db = _cpDB, Texture = CPConfig.ResolveTexture })
        end
    end
    if CP.nativeAuras then
        local maximum = CP.nativeAuras.Sync()
        if CP.outputs.linked then CP.outputs.Native(maximum) end
        if CP_RefreshEventBindings then CP_RefreshEventBindings() end
    end
end

--- Bind each descriptor to its renderer once; FullRefresh caches the active one.
local MODE_UPDATE_FN = CPConst.BindModeRunners({
    NativeAura = function() CP_CheckAutoHide(nil, nil) end,
    Segmented = CP_UpdateValues,
    Fractional = CP_UpdateValues_Fractional,
    Rune = CP_UpdateValues_RuneCD,
    AuraSegmented = CP_UpdateValues_AuraSegmented,
    AuraSingle = CP_UpdateValues_AuraSingle,
    Continuous = CP_UpdateValues_Continuous,
    Timer = CP_UpdateEbonHost,
    Stagger = CP_UpdateValues_Stagger,
    SignedContinuous = CP.UpdateSignedContinuous,
})

CP_RunActiveUpdate = function(powerType, maxP, sampled, points)
    local updateFn = CP.updateFn
    if not updateFn then return false end
    if not CP.visual then
        CP_CompileVisual(powerType or CP.powerType, CP.renderMode, maxP or CP.currentMax)
    end
    local timerActive = (updateFn(powerType or CP.powerType, maxP or CP.currentMax, sampled, points) == true)
    CP_SyncRuntimeOnUpdates(timerActive)
    return timerActive
end

--- Forward declaration (AM defined later)
local AM

--- AltMana visual: single StatusBar (created lazily on player frame)
AM = {
    bar       = nil,
    container = nil,
    bgTex     = nil,
    visible   = false,
}

local AM_Create
local AM_Layout
local AM_ApplyColor
local AM_UpdateValue
local AM_RefreshTexture
local AM_ApplyText

do
    local altMana = CP_CallBuilder(CPCoreBuilders, "ALT_MANA", {
            AM = AM,
            _cpDB = _cpDB,
            PT = PT,
            PLAYER_CLASS = PLAYER_CLASS,
            GetSpec = GetSpec,
            NotSecret = NotSecret,
            UnitPowerType = UnitPowerType,
            UnitPower = UnitPower,
            UnitPowerMax = UnitPowerMax,
            Enum = Enum,
            tonumber = tonumber,
            CreateFrame = CreateFrame,
            ResolveClassPowerColor = CPColors.ResolveClassPowerColor,
            ResolveClassPowerBgColor = CPColors.ResolveClassPowerBgColor,
            GetBarTexture = function()
                return GetBarTexture() or"Interface\\Buttons\\WHITE8x8"
            end,
        })
    NeedsAltManaBar = altMana.NeedsAltManaBar
    AM_Create = altMana.AM_Create
    AM_Layout = altMana.AM_Layout
    AM_ApplyColor = altMana.AM_ApplyColor
    AM_UpdateValue = altMana.AM_UpdateValue
    AM_RefreshTexture = altMana.AM_RefreshTexture
    AM_ApplyText = altMana.AM_ApplyText
end

--- Master show/hide + layout integration

CP.outputs = MSUF.CPFactoryShared.Core.NewOutputs(CP, _cpDB, CPColors, PLAYER_CLASS, CPConst)

local function GetPlayerFrame()
    return CoreUnitFrame("player") or nil
end

--- The first layout runs before SetShown. Compare the anchor Power actually
--- used with the one now available, even if width sync is off or the new
--- resource has exactly the same dimensions. The unit pipeline defers in combat.
function CP.RefreshDetachedPower(playerFrame, anchor)
    playerFrame = playerFrame or GetPlayerFrame()
    local spec = playerFrame and playerFrame.MSUFSpec
    local power = spec and spec.power
    if not (power and power.enabled == true and power.detached == true) then return false end
    local bar = playerFrame.targetPowerBar
    local reanchor = power.detachedAnchorClass == true and bar and bar._msufDetachedClassAnchor ~= anchor
    if not reanchor and power.detachedSyncClass ~= true then return false end
    if reanchor or (InCombatLockdown and InCombatLockdown()) then
        return MSUF.Require("MSUF_ApplyPowerBarEmbedLayout_ForUnitKey", FILE)("player") and true or false
    end
    local elements = MSUF and MSUF.UF and MSUF.UF.Elements
    local element = elements and elements.Power
    local refresh = element and element.RefreshDetachedSyncedWidth
    if type(refresh) ~= "function" then return false end
    return refresh(playerFrame, power) and true or false
end

--- Layout-only refreshes and Edit Mode can also create the first hidden anchor.
function CP.EnsureHiddenAnchor(playerFrame, height, forEditMode)
    local built = CP.container ~= nil
    local placed, maintained = CPSurface.EnsureHiddenAnchorGeometry(playerFrame, height, forEditMode)
    CP.hiddenPlace = placed
    --- Built for an anchored element alone, it is no class resource to the Player Health bar yet.
    if maintained then CP.placeOnly = nil elseif placed and not built then CP.placeOnly = true end
    if CP.container then CP.container._msufAnchorOnly = maintained or nil end
    if maintained then CP.RefreshDetachedPower(playerFrame, CP.container) end
    return placed, maintained
end

--- WoW Forever Druid form arrangement (Game/Forever/ClassPower.lua). Every
--- other client and class has no stack and returns at once.
function CP.RefreshDruidFormStack(relaid, editMode)
    local stack = CP.formStack
    if stack == nil then
        local provider = MSUF.CPClient
        stack = provider and provider.CreateDruidFormStack and provider.CreateDruidFormStack({
            CP = CP, AM = AM, GetPlayerFrame = GetPlayerFrame, SetPowerHidden = CP.SetFormPlayerPowerHidden,
            Resume = function() CP.RefreshDruidFormStack() end,
        }) or false
        CP.formStack = stack
    end
    if not stack then return end
    stack.Apply(relaid, editMode)
    CP.RefreshDruidFormVisibility(editMode)
end

local PHP
local CP_PlayerHPRefresh
local CP_PlayerHPApplyFont = CP_Noop

local function CP_PlayerHPNeedsRefresh()
    return PHP.visible == true or CPConfig.PlayerHPBarEnabled()
end

function CP.RefreshClassWidthPlayerHP()
    MSUF.UF.PlayerHP.FollowWidth("class", GetPlayerFrame())
end

do
    local validate = assert(CP_CallBuilder(CPCoreBuilders, "PLAYER_HP_REQUIRE", MSUF.UF.PlayerHP),
        "MSUF: missing required dependency 'UF.PlayerHP readiness' required by ClassPower/MSUF_CP_Controller.lua")
    local playerHP = CP_CallBuilder(CPCoreBuilders, "PLAYER_HP", {
            CP = CP,
            _cpDB = _cpDB,
            UnitHealth = UnitHealth,
            UnitHealthMax = UnitHealthMax,
            UnitClass = UnitClass,
            RAID_CLASS_COLORS = RAID_CLASS_COLORS,
            CreateFrame = CreateFrame,
            GetPlayerFrame = GetPlayerFrame,
            ResolveTexture = CPConfig.ResolveTexture,
            tonumber = tonumber,
            type = type,
            tostring = tostring,
            pairs = pairs,
            math_floor = math_floor,
            string_format = string.format,
        })
    validate(playerHP)
        PHP = playerHP.PHP
        CP.PlayerHP = playerHP
        CP_PlayerHPRefresh = playerHP.Refresh
        CP_PlayerHPApplyFont = playerHP.ApplyFont
        CP.PlayerHPHide = playerHP.Hide
end

--- Full refresh (called on spec change, form change, config change)
--- FullRefresh runs a fixed sequence of cold stages. The stage functions live
--- on one table, so they cost a single main-chunk local. Execution order is
--- unchanged: every stage runs exactly where its body used to sit inline.
local Refresh = {}

--- A continuous Maelstrom or Insanity row leaves the Player bar to Mana.
function MSUF.ClassPowerConfig.ResolveAutoMana(enabled, class, powerType, renderMode)
    if not enabled or renderMode ~= CPK.MODE.CONTINUOUS then return false, false end
    return class == "SHAMAN" and powerType == PT.Maelstrom, class == "PRIEST" and powerType == PT.Insanity
end

--- Player Power source override. Missing/AUTO preserves the exact existing
--- profile behavior below (Elemental/Shadow row ownership and Aug Ebon
--- Might). MANA is explicit, applies only to a real player Mana pool, and
--- yields to vehicle power until the structural exit event fires.
function Refresh.ResolveDisplayOwnership(cpEnabled, powerType, renderMode)
    local inVehicle = (UnitHasVehicleUI and UnitHasVehicleUI("player")) or false
    local playerManaEnabled = CPConfig.PlayerManaOverrideEnabled(inVehicle)
    local playerManaOverride = playerManaEnabled and not inVehicle or false
    local wasDisplayMana = CPConst.PowerOwnership.displayMana == true
    local isEleMaelstrom, isShadowMana = MSUF.ClassPowerConfig.ResolveAutoMana(cpEnabled, PLAYER_CLASS, powerType, renderMode)
    local displayManaChanged = wasDisplayMana
        ~= (playerManaOverride or isEleMaelstrom or isShadowMana)
    CPConst.PowerOwnership:SetDisplay(CPConst.PowerOwnership.playerManaOverride, isEleMaelstrom, isShadowMana)
    return playerManaEnabled, playerManaOverride, displayManaChanged
end

--- Augmentation uses a two-resource model: segmented Essence remains active
--- while Ebon Might occupies a native companion row. The
--- hidden Player Power bar carries their combined geometry; optional Mana
--- remains available through AltMana.
--- Yields false when the hand-off was deferred to PLAYER_REGEN_ENABLED; the
--- caller must then stop the refresh at once.
function Refresh.ApplyAugLifecycle(b, cpEnabled, powerType, playerManaOverride, displayManaChanged)
    local wantsAugComposite = (not playerManaOverride
        and cpEnabled and powerType == PT.Essence
        and PLAYER_CLASS == "EVOKER"
        and GetSpec and GetSpec() == CPK.SPEC.EVOKER_AUG
        and b.showEbonMight ~= false) or false
    local wasAugComposite = CP.augCompositeActive == true

    --- Creating the native AuraContainer is restricted work, and the Power
    --- element cannot re-skin or re-anchor its bar during lockdown either. Keep
    --- both sides of the hand-off on one PLAYER_REGEN_ENABLED pass.
    local augTransition = wasAugComposite ~= wantsAugComposite
    if augTransition and InCombatLockdown and InCombatLockdown() then
        CP.augLifecycleRetryPending = true
        CP.augLifecycleTarget = wantsAugComposite
        if CP_RefreshEventBindings then CP_RefreshEventBindings() end
        return false
    end
    if CP.augLifecycleRetryPending == true then
        --- A second structural change can return to the already-published side
        --- before regen (vehicle enter -> exit, or spec/settings reversal).
        --- Clear the obsolete hand-off and finish the ordinary refresh: vehicle,
        --- class-resource and event state may still have changed underneath it.
        CP.augLifecycleRetryPending = false
        CP.augLifecycleTarget = nil
    end

    -- Publish only after any protected Aug/Ebon hand-off can happen. During a
    -- combat-deferred transition the old flag must continue to describe the
    -- surface that is actually still mounted.
    CPConst.PowerOwnership:SetDisplay(playerManaOverride, CPConst.PowerOwnership.eleMaelstrom, CPConst.PowerOwnership.shadowMana)

    --- Publish the intent before the Power element re-applies: it reads the
    --- ownership state to decide whether this bar renders Ebon Might or ordinary
    --- Mana, and calls back into MSUF_ClassPower_MountEbonMight once its bar is
    --- laid out - which is the first moment the host is guaranteed to exist.
    if wantsAugComposite or not wasAugComposite then
        CP.ebonSensorDesired = wantsAugComposite
    end
    local augChanged = wantsAugComposite ~= wasAugComposite
        or wantsAugComposite ~= (CPConst.PowerOwnership.augEvoker == true)
    if wantsAugComposite then
        --- Entry order is state -> Power -> sensor: the element reads the public
        --- ownership state to decide whether this bar renders Ebon Might or Mana, and calls
        --- back into MSUF_ClassPower_MountEbonMight once its bar is laid out,
        --- which is the first moment the host is guaranteed to exist.
        if augChanged then
            CP.augCompositeActive = true
            CPConst.PowerOwnership:SetAug(true)
            CPConst.PowerOwnership:NotifyChanged()
        end
        CP.SetEbonSensorActive(true)
        if CP.ebonSensor == nil then
            --- Blizzard_AuraContainer could not be created (notably a UI start
            --- in combat). Fall back to an ordinary Mana bar instead of leaving
            --- an empty one behind; the event driver retries after regen.
            CP.augCompositeActive = false
            CPConst.PowerOwnership:SetAug(false)
            CPConst.PowerOwnership:NotifyChanged()
        end
    else
        --- Exit order is state -> sensor -> Power, matching CP.DisableNow: the
        --- ownership state has to be down before the element re-applies, or the bar would
        --- immediately re-enter Ebon mode.
        if augChanged then
            CP.augCompositeActive = false
            CPConst.PowerOwnership:SetAug(false)
        end
        CP.SetEbonSensorActive(false)
        if augChanged then CPConst.PowerOwnership:NotifyChanged() end
    end

    --- Aug entry/exit already reapplied the same Player surface.
    if displayManaChanged and not augChanged then CPConst.PowerOwnership:NotifyChanged() end
    return true
end

--- Resolve max power based on render mode: the one segment-count rule of the
--- full refresh and of the light refresh (RUNTIME's GetResolvedVisibleMax).
--- fallbackMax answers a segmented resource whose maximum is secret or
--- missing: the full refresh guesses 5, a light refresh keeps its count.
--- The second result is the native maximum, false if unavailable, nil if unsampled.
function MSUF.ClassPowerConfig.CreateMaxResolver(UnitPowerMax, C_Spell, ClassicSpellMaxApplications)
-- Only the provider that owns this reader can declare a single converted power.
local nativeReader = UnitPowerMax == NativeUnitPowerMax
local convertedPower = ClientCPProvider and UnitPowerMax == ClientCPProvider.UnitPowerMax
    and ClientCPProvider.ConvertedMaxPowerType
return function(powerType, renderMode, fallbackMax)
    local descriptor = CPConst.ModeDescriptors[renderMode]
    local maxP, rawMax
    if descriptor and descriptor.barCount then
        maxP = descriptor.barCount
    elseif renderMode == CPK.MODE.AURA_SEGMENTED then
        if powerType == "MAELSTROM_WEAPON" then
            --- Maelstrom Weapon: max stacks from spell data
            maxP = 10  --- default
            local spellMax
            if not IS_CLASSIC then
                spellMax = C_Spell.GetSpellMaxCumulativeAuraApplications(CPK.SPELL.MAELSTROM_WEAPON)
            elseif ClassicSpellMaxApplications then
                spellMax = ClassicSpellMaxApplications(CPK.SPELL.MAELSTROM_WEAPON)
            end
            if not IsSecret(spellMax) and spellMax ~= nil then
                local resolvedMax = tonumber(spellMax)
                if resolvedMax and resolvedMax > 0 then maxP = resolvedMax end
            end
        elseif powerType == "SOUL_FRAGMENTS_VENG" then
            maxP = 6  --- Vengeance: 6 soul fragment segments
        elseif powerType == "TIP_OF_THE_SPEAR" then
            maxP = TIP.MAX_STACKS  --- Survival Hunter: 3 Tip of the Spear stacks
        elseif powerType == "ICICLES" then
            maxP = CPConst.ICICLES and CPConst.ICICLES.MAX_STACKS or 5
        elseif IS_CLASSIC and powerType == "MISTS_ARCANE_CHARGES" then
            maxP = CPConst.MISTS_ARCANE_CHARGES.MAX_STACKS
        else
            maxP = 10
        end
    else
        --- Standard / Fractional: UnitPowerMax
        local nativeMaximum = nativeReader or (convertedPower and powerType ~= convertedPower)
        maxP = UnitPowerMax("player", powerType)
        if IsSecret(maxP) or maxP == nil then
            if nativeMaximum then rawMax = false end
            --- Heuristic fallback (safe; most are 5-6)
            if powerType == PT.Runes then maxP = 6
            elseif powerType == PT.ComboPoints then maxP = 7
            else maxP = fallbackMax or 5 end
        elseif nativeMaximum then
            rawMax = maxP
        end
    end
    maxP = math_floor(maxP)
    if maxP < 1 then maxP = 1 end
    if maxP > CPConst.MAX_CLASS_POWER then maxP = CPConst.MAX_CLASS_POWER end
    return maxP, rawMax
end
end
Refresh.ResolveMaxPower = MSUF.ClassPowerConfig.CreateMaxResolver(UnitPowerMax, C_Spell, ClassicSpellMaxApplications)

function Refresh.ClearShardPrediction()
    CP.wlPredDelta, CP.wlCastBarID, CP.wlCastGUID = 0, nil, nil
end

--- A layout change may keep a prediction, but only START can create one.
function Refresh.ShardCastIsCurrent()
    if not _cpDB.showPrediction or CP.powerType ~= PT.SoulShards then return false end
    local guid, _, spellID, barID = select(7, UnitCastingInfo("player"))
    if not NotSecret(spellID) or not spellID then return false end
    local spec = GetSpec and GetSpec()
    local deltas = spec and CPConst.WL_SHARD_DELTAS[spec]
    if not deltas or deltas[spellID] ~= CP.wlPredDelta then return false end
    if CP.wlCastBarID and barID then return CP.wlCastBarID == barID end
    return CP.wlCastGUID and NotSecret(guid) and CP.wlCastGUID == guid
end

--- Active branch: build, lay out, compile and dispatch the first update.
function Refresh.ShowClassPower(playerFrame, b, cpHeight, powerType, renderMode, isAuraPower)
    CP_Create(playerFrame)

    local maxP = Refresh.ResolveMaxPower(powerType, renderMode)
    -- A layout refresh keeps tracking the same unexpired stacks.
    if powerType == "TIP_OF_THE_SPEAR" and (not CP.visible or CP.powerType ~= powerType) then
        CP.spStacks = 0
        CP.spExpires = nil
    end

    CP_EnsureBars(playerFrame, maxP)
    CP._outlineEdge = -1  --- force outline rebuild on mode/size changes
    -- Layout selects the dividers for the incoming resource, even when it reuses a bar.
    CP.modeDescriptor = CPConst.ModeDescriptors[renderMode]
    CP_Layout(playerFrame, maxP, cpHeight, powerType)
    --- Cache layout params for lightweight CDM relayout (avoids FullRefresh)
    CP._pf = playerFrame
    CP._layoutH = cpHeight
    CP.powerType = powerType
    CP.powerToken = POWER_TYPE_TOKENS[powerType] or (type(powerType) == "string" and powerType or nil)
    CP.renderMode = renderMode
    --- Layout switches geometry and clipping, while presentation owns the
    --- actual media paths and picks them by the resource assigned above. Refresh
    --- immediately so CIRCLE/DIAMOND/HEX -> BAR cannot retain a pip fill/background
    --- texture until the next reload.
    if CP_RefreshTexture then CP_RefreshTexture() end
    CP.isAuraPower = isAuraPower
    CP.isVehicle = (UnitHasVehicleUI and UnitHasVehicleUI("player")) or false
    CP.updateFn = CP.modeDescriptor.updateFn
    CP.modeProfile = CP_GetModeEventProfile(renderMode, powerType, isAuraPower)
    CP_CompileVisual(powerType, renderMode, maxP)

    --- Seed the v6.1 charged map only for active Rogue Combo Points.
    if PLAYER_CLASS == "ROGUE" and renderMode == CPK.MODE.SEGMENTED
        and powerType == PT.ComboPoints
        and CP.visual and CP.visual.showCharged == true
    then
        RefreshChargedPoints()
    end

    if PLAYER_CLASS == "WARLOCK" and (CP.wlPredDelta ~= 0 or CP.wlCastBarID or CP.wlCastGUID)
        and (CP.wlPredDelta == 0 or not Refresh.ShardCastIsCurrent()) then
        Refresh.ClearShardPrediction()
    end

    --- Runtime OnUpdate policy: only the active mode may keep a tick path alive.
    if renderMode ~= CPK.MODE.RUNE_CD and CP_StopRuneOnUpdates then
        CP_StopRuneOnUpdates(true)
    end
    if (renderMode ~= CPK.MODE.SEGMENTED or powerType ~= PT.Essence) and CP_StopEssenceOnUpdates then
        CP_StopEssenceOnUpdates()
    end

    if (b.classPowerShowText == true or CP.augCompositeActive == true) and CP_EnsureMainText then
        CP_EnsureMainText()
    end
    CP_ApplyFont()
    CP.outputs.Refresh()

    --- Mark the bar active before the first update: CP_CheckAutoHide gates on
    --- CP.visible, so the refresh that turns Class Power on (login, spec swap,
    --- feature toggle) would otherwise skip its own auto-hide evaluation and
    --- leave the bar at the alpha 1 reset below until the next runtime event.
    CP.visible = true
    if MSUF.ResourceVisibility then
        MSUF.ResourceVisibility.Bind(CP.container, playerFrame._msufHealthVisualRoot or playerFrame,
            b, "classPower", "class")
    end

    --- Reset container alpha before update (auto-hide in updateFn may override)
    CP._oocContainerHidden = nil
    CP.container._msufOocHidden = nil
    CP.container._msufCPAlpha = 1
    CP.container:SetAlpha(1)
    if CP.container._cpPaint then CP.container:_cpPaint("SetAlpha", 1) end
    CP.RefreshDruidFormVisibility()

    if CP.ironfur and CP.ironfur.SetActive then
        CP.ironfur.SetActive(powerType == "IRONFUR")
    end

    --- Dispatch to correct update function
    CP_RunActiveUpdate(powerType, maxP)

    CP.container._msufAnchorOnly = nil
    CP.placeOnly = nil
    CP_SetContainerShown(b.showClassPower ~= false and not CP._oocContainerHidden)
    CP.SyncNativeAuras()
    if CP.augCompositeActive == true then
        --- Keep-alive only. The host is the Player Power bar, so its
        --- geometry and visibility belong to the Power element.
        CP.SetEbonSensorActive(true)
    end
    CP.RefreshDetachedPower(playerFrame, b.showClassPower ~= false and CP.container or nil)
    --- Belt-and-suspenders: ensure outline survives parent Hide/Show cycle
    if CP._outline then
        local outlineBars = _cpDB.bars or {}
        local outlineShape = renderMode == CPK.MODE.NATIVE_AURA and "BAR"
            or tostring(outlineBars.classPowerShape or "BAR"):upper()
        local outlineSize = tonumber(outlineBars.classPowerOutline) or 1
        if outlineShape == "BAR" and outlineSize > 0 and CP._msufRoundedOutlineSuppressed ~= true then
            CP._outline:Show()
        else
            CP._outline:Hide()
        end
    end
end

--- Hidden branch: clean up resource runtime state when hiding.
--- The Aug exit (state -> sensor -> Power) has already run in ApplyAugLifecycle,
--- so the sensor teardown here is unconditional.
function Refresh.HideClassPower(playerFrame, cpHeight)
    CP._oocContainerHidden = nil
    if CP.container then CP.container._msufOocHidden = nil end
    CP.outputs.Hide()
    if MSUF.ResourceVisibility then MSUF.ResourceVisibility.Unbind(CP.container) end
    if CP._playerPowerOocHidden then CP_SyncPlayerPowerOOC(false) end
    CP.SetEbonSensorActive(false)
    if CP.ironfur and CP.ironfur.SetActive then CP.ironfur.SetActive(false) end
    CP.visual = nil
    if (CP.renderMode == CPK.MODE.RUNE_CD or CP.runeOUAAny or CP.runeNativeAny) and CP_StopRuneOnUpdates then
        CP_StopRuneOnUpdates(true)
    end
    if (CP.essenceOUAAny or CP.essenceNativeAny) and CP_StopEssenceOnUpdates then CP_StopEssenceOnUpdates() end
    CP_StopCentralTick()
    local _, maintainedAnchor = CP.EnsureHiddenAnchor(
        playerFrame, cpHeight, CP_CanEditInactiveClassResource())
    CP.visible = false
    if CP.container then CP_SetContainerShown(false) end
    if CP.nativeAuras then CP.nativeAuras.Disable() end
    if not maintainedAnchor then CP.RefreshDetachedPower(playerFrame, nil) end
    CP.powerType = nil
    CP.powerToken = nil
    CP.renderMode = CPK.MODE.NONE
    CP.modeDescriptor = CPConst.ModeDescriptors[CPK.MODE.NONE]
    CP.isAuraPower = false
    CP.isVehicle = false
    CP.updateFn = nil
    CP.modeProfile = nil
    if PLAYER_CLASS == "WARLOCK" and (CP.wlPredDelta ~= 0 or CP.wlCastBarID or CP.wlCastGUID) then
        Refresh.ClearShardPrediction()
    end
    CP.spStacks = 0
    CP.spExpires = nil
end

--- --- AltMana ---
function Refresh.ApplyAltMana(playerFrame, amEnabled, inEditMode)
    local needsAlt = amEnabled and NeedsAltManaBar() or false

    if amEnabled and needsAlt and not inEditMode then
        AM_Create(playerFrame)
        AM_Layout(playerFrame)
        AM_ApplyColor()
        AM_UpdateValue()
        AM.container:Show()
        AM.visible = true
        if MSUF.ResourceVisibility then
            MSUF.ResourceVisibility.Bind(AM.container, playerFrame._msufHealthVisualRoot or playerFrame,
                _cpDB.bars, "altMana", "mana")
        end
    else
        if AM.container then AM.container:Hide() end
        AM.visible = false
        if MSUF.ResourceVisibility then MSUF.ResourceVisibility.Unbind(AM.container) end
    end
end

local CP_SetStructuralEventsBound = CP_Noop
local CP_ShouldUseFrequentPowerEvents
local function ClassPowerUnit()
    return IS_CLASSIC and CP.isVehicle == true and CP.powerType == PT.ComboPoints and "vehicle" or "player"
end
local function FullRefresh()
    if not MSUF_DB then return end
    CPConfig.RefreshConfig()  --- P0: rebuild cached config
    local b = _cpDB.bars or {}
    --- A module disable requested during combat keeps the complete, still-valid
    --- Aug surface alive until regen. Settings/public refreshes must not tear a
    --- piece of it down while that lifecycle transition is pending.
    if CP.augLifecycleDisablePending == true then
        CP.augLifecycleRetryPending = true
        if CP_RefreshEventBindings then CP_RefreshEventBindings() end
        return
    end
    --- Unit Frames turned off while playing leave their frames behind: a refresh builds nothing on them.
    local playerFrame = not MSUF.Lifecycle.SystemOff("unitframes") and GetPlayerFrame()
    if not playerFrame then return end

    --- Edit mode: keep class power visible as live preview so bars-menu
    --- adjustments (width, height, offsets) are visible immediately.
    --- Alt-mana remains a live Menu2/runtime surface, not an Edit Mode mover.
    local inEditMode = (MSUF_UnitEditModeActive == true)

    --- --- ClassPower ---
    local cpEnabled = (b.showClassPower ~= false)
    local resourceNeeded = cpEnabled or MSUF.ClassPowerConfig.OutputEnabled(b)
    CPAuras.Rebuild(IS_CLASSIC or resourceNeeded)
    local amEnabled = (b.showAltMana == true)
    local powerType, renderMode, isAuraPower
    if resourceNeeded then
        powerType, renderMode, isAuraPower = CPConfig.GetClassPowerType()
    else
        renderMode = CPK.MODE.NONE
        isAuraPower = false
    end
    if powerType == "IRONFUR" and not CP.ironfur then
        CP.ironfur = CP.BuildIronfur and CP.BuildIronfur() or nil
        if CP.ironfur then CP.BuildIronfur = nil end
        MODE_UPDATE_FN[CPK.MODE.IRONFUR] = CP.ironfur and CP.ironfur.Update or nil
    end
    if CP.ironfur and CP.ironfur.SetActive and powerType ~= "IRONFUR" then
        CP.ironfur.SetActive(false)
    end
    local cpHeight = CPConfig.ResolveClassPowerHeight(b)

    --- Hook player frame resize only when ClassPower can use it. Once hooked,
    --- the callback exits without DB work while ClassPower is disabled.
    if cpEnabled and not playerFrame._msufCPSizeHooked then
        playerFrame._msufCPSizeHooked = true
        playerFrame:HookScript("OnSizeChanged", function()
            if not CPConfig.ClassPowerEnabled() then return end
            local apply = MSUF.Optional("MSUF_ClassPower_Apply")
            if apply then
                apply({ anchor = true, cdm = true, syncNow = false })
            else
                MSUF.Require("MSUF_ClassPower_Refresh", FILE)()
            end
        end)
    end

    local playerManaEnabled, playerManaOverride, displayManaChanged =
        Refresh.ResolveDisplayOwnership(cpEnabled, powerType, renderMode)
    if not Refresh.ApplyAugLifecycle(b, cpEnabled, powerType, playerManaOverride, displayManaChanged) then
        return
    end

    if resourceNeeded and powerType and renderMode ~= CPK.MODE.NONE then
        Refresh.ShowClassPower(playerFrame, b, cpHeight, powerType, renderMode, isAuraPower)
    else
        Refresh.HideClassPower(playerFrame, cpHeight)
    end

    if MSUF.UF.RefreshAnchor then MSUF.UF.RefreshAnchor("classpower") end
    Refresh.ApplyAltMana(playerFrame, amEnabled, inEditMode)
    CP.RefreshDruidFormStack("all", inEditMode)

    if not CP.resourceExtras and MSUF.CPBuilders and MSUF.CPBuilders.ResourceExtras
        and MSUF.CPBuilders.ResourceExtrasWanted(b) then
        CP.resourceExtras=MSUF.CPBuilders.ResourceExtras({db=_cpDB,CP=CP,AM=AM,
            GetPlayerFrame=GetPlayerFrame,GetSpec=GetSpec,PLAYER_CLASS=PLAYER_CLASS,
            ClassPowerReader=ClientCP and ClientCP.UnitPower,
            ClassPowerUnit=ClassPowerUnit,
            ClassPowerEvent=function() return CP_ShouldUseFrequentPowerEvents(true) and "UNIT_POWER_FREQUENT" or "UNIT_POWER_UPDATE" end,
            ClassNeedsTargetChanged=ClientCPProvider and ClientCPProvider.NeedsTargetChanged,
            AcceptPowerToken=ClientCP and ClientCP.AcceptPowerToken,
            SupportsEvent=MSUF.Client.SupportsEvent,
            NotSecret=NotSecret,Texture=function(key) return CPConfig.ResolveTexture(key) end})
    end
    if CP.resourceExtras then CP.resourceExtras.Refresh() end

    if CP_PlayerHPNeedsRefresh() then
        CP_PlayerHPRefresh(playerFrame)
    end

    --- Classic: Game/Classic/BlizzardFrames.lua hides the client's own class
    --- resource frames while this bar is shown.
    if IS_CLASSIC and MSUF.Compat and type(MSUF.Compat.SetBlizzardClassResourcesSuppressed) == "function" then
        MSUF.Compat.SetBlizzardClassResourcesSuppressed(CP.visible == true)
    end

    CP.structuralFlags, CP.structuralPowerType, CP.structuralRenderMode = CPConfig.ComputeStructuralSignature()
    CP_RefreshEventBindings()
    local anyFeatureEnabled = CPConfig.AnyFeatureEnabled(playerManaEnabled)
    CP_SetStructuralEventsBound(anyFeatureEnabled)
    if CP.SyncControllerEvents then CP.SyncControllerEvents(anyFeatureEnabled) end
    --- The Balance runtime loads for Druids on Midnight only.
    local refreshBalance = MSUF.Optional("MSUF_BAL_RefreshRuntime")
    if refreshBalance then refreshBalance() end
end

--- Event-driven updates (hot path: minimal work)
--- Runtime handlers now come from the CP runtime feature builder below.

--- Phase 6 CP split: runtime/light-refresh handlers now live in the RUNTIME
--- builder of ClassPower/MSUF_CP_Core.lua. The core keeps event-frame wiring,
--- while hot-path glue and structural light-refresh helpers live in that
--- feature builder to keep the orchestrator chunk thin.

local ThrottledFullRefresh
local CP_ShouldUseLiteBindings

--- Event frame (single frame handles all events)
local eventFrame = MSUF.Lifecycle.OwnSystemFrame("unitframes", CreateFrame("Frame"))
--- Event binding policy lives in ClassPower/MSUF_CP_Controller_Events.lua:
--- the structural events, the per-mode hot-path bindings and the startup
--- events, all on this one event frame.
local CPEvents = assert(CP_CallBuilder(CPCoreBuilders, "CONTROLLER_EVENTS", {
    eventFrame = eventFrame,
    CP = CP,
    AM = AM,
    PHP = PHP,
    _cpDB = _cpDB,
    CPK = CPK,
    PT = PT,
    PLAYER_CLASS = PLAYER_CLASS,
    ClientCP = ClientCP,
    IS_CLASSIC = IS_CLASSIC,
    supportsCharged = supportsCharged,
    supportsRunes = supportsRunes,
    CP_GetModeEventProfile = CP_GetModeEventProfile,
    ClassPowerUnit = ClassPowerUnit,
}), "MSUF_CP_Controller_Events.lua must load first")
CP_SetStructuralEventsBound = CPEvents.SetStructuralEventsBound
CP_RefreshEventBindings = CPEvents.RefreshEventBindings
CP.RefreshEventBindings = CP_RefreshEventBindings
CP_ShouldUseFrequentPowerEvents = CPEvents.ShouldUseFrequentPowerEvents
CP_ShouldUseLiteBindings = CPEvents.ShouldUseLiteBindings

--- Throttle for rare events (spec/form changes). A structural event inside the
--- window still describes a state the bar must show: one trailing FullRefresh
--- runs when the window ends instead of dropping it.
local _lastFullRefresh = 0
local FULL_REFRESH_THROTTLE = 0.15
local _trailingRefreshPending = false

local function TrailingFullRefresh()
    _trailingRefreshPending = false
    _lastFullRefresh = GetTime()
    FullRefresh()
end

ThrottledFullRefresh = function()
    local now = GetTime()
    local elapsed = now - _lastFullRefresh
    if elapsed < FULL_REFRESH_THROTTLE then
        if not _trailingRefreshPending then
            _trailingRefreshPending = true
            C_Timer.After(FULL_REFRESH_THROTTLE - elapsed, TrailingFullRefresh)
        end
        return
    end
    _lastFullRefresh = now
    FullRefresh()
end

do
    local runtime = CP_CallBuilder(CPFeatureBuilders, "RUNTIME", {
            CP = CP,
            AM = AM,
            _cpDB = _cpDB,
            CPK = CPK,
            PT = PT,
            POWER_TYPE_TOKENS = POWER_TYPE_TOKENS,
            PLAYER_CLASS = PLAYER_CLASS,
            NotSecret = NotSecret,
            tonumber = tonumber,
            C_Timer = C_Timer,
            GetPlayerFrame = GetPlayerFrame,
            CP_EnsureBars = CP_EnsureBars,
            CP_Layout = CP_Layout,
            CP_CompileVisual = CP_CompileVisual,
            RefreshChargedPoints = RefreshChargedPoints,
            RunActiveUpdate = CP_RunActiveUpdate,
            RunAuraSegmentedUpdate = function()
                if CP_UpdateValues_AuraSegmented then
                    return CP_UpdateValues_AuraSegmented(CP.powerType, CP.currentMax)
                end
            end,
            ResolveMaxPower = Refresh.ResolveMaxPower,
            AM_UpdateValue = AM_UpdateValue,
            CP_ComputeStructuralSignature = CPConfig.ComputeStructuralSignature,
            CP_RefreshEventBindings = function() return CP_RefreshEventBindings() end,
            ThrottledFullRefresh = function() return ThrottledFullRefresh() end,
            FullRefresh = function() return FullRefresh() end,
            CP_SyncRuntimeOnUpdates = CP_SyncRuntimeOnUpdates,
            CP_ShouldUseLiteBindings = function() return CP_ShouldUseLiteBindings() end,
            CP_UpdateValues_Stagger = CP_UpdateValues_Stagger,
            CP_UpdateValues_RuneCD = CP_UpdateValues_RuneCD,
            OnWarlockCastStart = OnWarlockCastStart,
            OnWarlockCastEnd = OnWarlockCastEnd,
            OnTipOfTheSpearSpellCast = OnTipOfTheSpearSpellCast,
            OnSpellTrackerReset = OnSpellTrackerReset,
            AcceptPowerToken = ClientCP and ClientCP.AcceptPowerToken or nil,
            --- The reader the segmented renderer paints combo points from.
            UnitPower = ClientCP and ClientCP.UnitPower or UnitPower,
        })
    OnPowerUpdate = runtime.OnPowerUpdate
    OnAuraUpdate = runtime.OnAuraUpdate
    OnRuneUpdate = runtime.OnRuneUpdate
    OnSpellcastStart = runtime.OnSpellcastStart
    OnSpellcastEnd = runtime.OnSpellcastEnd
    OnManaUpdate = runtime.OnManaUpdate
    CP_HandleMaxPowerEvent = runtime.HandleMaxPowerEvent
    CP_HandleDisplayPowerEvent = runtime.HandleDisplayPowerEvent
    CP_HandleRareStructuralEvent = runtime.HandleRareStructuralEvent

end

--- Pre-allocated callback for deferred PBEmbedLayout re-layout after zone transitions.
--- Frame geometry may not have settled on the first FullRefresh; this second pass
--- clears the stamp cache so the detached power bar picks up final dimensions.
--- Defined once at file scope - zero closure allocations per PLAYER_ENTERING_WORLD.
local function _CP_DeferredPBRelayout()
    if not (CP.visible or AM.visible or PHP.visible or CP.CDMWidthWantsSync()) then return end
    local fr = CoreUnitFrame("player")
    if fr and fr._msufStampCache then
        fr._msufStampCache["PBEmbedLayout"] = nil
    end
    local apply = MSUF.Optional("MSUF_ClassPower_Apply")
    if apply then
        apply({ anchor = true, cdm = true, syncNow = false })
    else
        FullRefresh()
    end
end

local _cpAuraDeferred = false
local function CP_RunDeferredAuraUpdate()
    _cpAuraDeferred = false
    local profile = CP.modeProfile or CP_GetModeEventProfile(CP.renderMode, CP.powerType, CP.isAuraPower)
    if CP._liteBindingsActive == false or (CP.visible and profile and profile.aura == true) then
        OnAuraUpdate("player")
    end
end

local function CP_DeferAuraUpdate()
    if _cpAuraDeferred then return end
    _cpAuraDeferred = true
    ScheduleOnce("MSUF_CP_AURA_UPDATE", CP_RunDeferredAuraUpdate)
end

local function CP_FlushPendingContainerVisibility()
    local pendingShown = CP.containerVisibilityPending
    if pendingShown == nil then return end
    if CP_SetContainerShown(pendingShown) and pendingShown == true and CP._oocContainerHidden then
        CP._oocContainerHidden = nil
        if CP.container then
            CP.container._msufOocHidden = nil
            if CP.container._cpPaint then CP.container:_cpPaint("SetAlpha", 1) end
        end
    end
end

--- Rare events: vehicle, combat, death, structural, target and startup.
--- ClassPowerOnEvent hands them over once every hot event has returned.
local function ClassPowerOnRareEvent(event, arg1)
    --- Vehicle enter/exit: rebuild everything (CP type may change)
    if event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE" then
        if arg1 == "player" then
            C_Timer.After(0.1, FullRefresh)
        end
        return
    end

    --- Combat state change: re-evaluate auto-hide (OOC toggle)
    if event == "PLAYER_REGEN_ENABLED" or event == "PLAYER_REGEN_DISABLED" then
        InCombat(event)
        if event == "PLAYER_REGEN_ENABLED" then
            if CP.outputPending then
                FullRefresh()
                return
            end
            if CP.nativeAuraPending then CP.SyncNativeAuras() end
            if CP.augLifecycleDisablePending == true and CP.DisableNow then
                CP.DisableNow()
                return
            end
            if CP.augLifecycleRetryPending == true
                or CP.ebonSensorRetryPending == true
                or CP.ebonTextLayerRetryPending == true
                or CP.ebonStyleRetryPending == true
            then
                CP.augLifecycleRetryPending = false
                CP.augLifecycleTarget = nil
                --- The Ebon Might restyle re-queues itself if still denied.
                CP.ebonStyleRetryPending = nil
                FullRefresh()
                return
            end
            CP_FlushPendingContainerVisibility()
        end
        CP_RefreshEventBindings()
        if event == "PLAYER_REGEN_ENABLED" then
            CP.CDMWidthSyncLayouts(true)
        end
        if CP.autoHideActive and CP.visible and CP.container then
            --- Re-run the current mode's update to trigger CP_CheckAutoHide
            CP_RunActiveUpdate(CP.powerType, CP.currentMax)
            if CP.renderMode == CPK.MODE.IRONFUR then CP.ironfur.RefreshVisibility() end
        end
        return
    end

    --- Death/resurrection: reset spell tracker state (Sensei pattern)
    if event == "PLAYER_DEAD" or event == "PLAYER_ALIVE" then
        OnSpellTrackerReset()
        if CP.visible then
            CP_RunActiveUpdate(CP.powerType, CP.currentMax)
        end
        return
    end

    -- Different specs can share the same generator and render mode.
    if PLAYER_CLASS == "WARLOCK" and (CP.wlPredDelta ~= 0 or CP.wlCastBarID or CP.wlCastGUID)
        and (event == "PLAYER_ENTERING_WORLD" or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED"
            or (event == "PLAYER_SPECIALIZATION_CHANGED" and arg1 == "player")) then
        Refresh.ClearShardPrediction()
    end

    --- Rare: only rebuild on actual structural changes; otherwise do a light re-sync.
    if event == "PLAYER_SPECIALIZATION_CHANGED"
    or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED"
    or event == "PLAYER_TALENT_UPDATE"
    or event == "TRAIT_CONFIG_UPDATED"
    or event == "UPDATE_SHAPESHIFT_FORM"
    then
        if event == "PLAYER_SPECIALIZATION_CHANGED" and arg1 ~= "player" then return end
        if event == "UPDATE_SHAPESHIFT_FORM" then
            CP.RefreshDruidFormVisibility()
            CP.RefreshDruidFormStack()
        end
        CP_HandleRareStructuralEvent(true)
        return
    end

    --- WoW Forever and the Classic flavors (never registered on Midnight):
    --- target-owned combo points change with the target, or move to a new one,
    --- without a power event.
    if event == "PLAYER_TARGET_CHANGED" or event == "COMBO_TARGET_CHANGED" then
        if CP.visible and CP.powerType == PT.ComboPoints then
            CP_RunActiveUpdate(CP.powerType, CP.currentMax)
        end
        return
    end

    if event == "PLAYER_ENTERING_WORLD" then
        CPConfig.EnsureDefaults()
        --- Retry until the Core player frame is available after login load.
        local retries = 0
        local function TryRefresh()
            retries = retries + 1
            local pf = CoreUnitFrame("player")
            if pf then
                FullRefresh()
                --- Deferred re-layout: frame dimensions and CDM frames may not
                --- have settled on the first FullRefresh. Schedule a second pass
                --- that clears the PBEmbedLayout stamp so the detached power bar
                --- re-computes its width from the now-correct frame geometry.
                --- Uses pre-allocated _CP_DeferredPBRelayout (zero closures).
                if CP.visible or AM.visible or PHP.visible or CP.CDMWidthWantsSync() then
                    C_Timer.After(0.35, _CP_DeferredPBRelayout)
                end
            elseif retries < 20 then
                --- Not ready yet - retry quickly (total max about 1s)
                C_Timer.After(0.05, TryRefresh)
            end
        end
        C_Timer.After(0.05, TryRefresh)
        return
    end

    if event == "PLAYER_LOGIN" then
        CPConfig.EnsureDefaults()
        return
    end

    if event == "ADDON_LOADED" then
        if arg1 ~= "Blizzard_CooldownViewer" and arg1 ~= "Blizzard_EditMode" then return end
        if CP.CDMWidthHasConfiguredSync and CP.CDMWidthHasConfiguredSync() then
            if type(CP.RefreshCDMWidthBindings) == "function" then
                CP.RefreshCDMWidthBindings(false)
            else
                CPConfig.RefreshConfig()
                if CP_RefreshEventBindings then CP_RefreshEventBindings() end
            end
        end
        return
    end

    --- Classic provider structural extra (Mists Warlock): rebuild only when a
    --- learned or lost spell really changes the route, e.g. the Affliction
    --- shard gate. Every Mainline event returns above.
    if IS_CLASSIC and event == "SPELLS_CHANGED" then
        local flags, powerType, renderMode = CPConfig.ComputeStructuralSignature()
        if flags ~= CP.structuralFlags
            or powerType ~= CP.structuralPowerType
            or renderMode ~= CP.structuralRenderMode then
            ThrottledFullRefresh()
        end
        return
    end
end

local function ClassPowerOnEvent(_, event, arg1, arg2, arg3, arg4, arg5)
    if event == "UNIT_POWER_UPDATE" then
        if arg1 == "player" then
            OnPowerUpdate(arg2)
            OnManaUpdate(arg2)
        end
        return
    end

    if event == "UNIT_POWER_FREQUENT" then
        if arg1 == "player" then
            OnPowerUpdate(arg2)
            OnManaUpdate(arg2)
        elseif IS_CLASSIC and arg1 == "vehicle" then
            --- Registered for the vehicle unit only while vehicle combo points show.
            OnPowerUpdate(arg2)
        end
        return
    end

    if event == "UNIT_AURA" then
        if arg1 == "player" then
            --- Stagger uses UNIT_AURA only as a lightweight change signal and
            --- never reads aura payloads. Avoid rebuilding the aura cache for it.
            local resourceChanged = false
            if CP.isAuraPower or (IS_CLASSIC and CP.renderMode == CPK.MODE.SIGNED_CONTINUOUS) then
                resourceChanged = CPAuras.ProcessUnitAuraUpdate(arg2, CP.powerType, CP.renderMode)
            end
            if resourceChanged or CP.renderMode == CPK.MODE.STAGGER then
                CP_DeferAuraUpdate()
            end
        end
        return
    end

    if event == "RUNE_POWER_UPDATE" or event == "RUNE_TYPE_UPDATE" then
        --- arg1 = runeID (1-6), arg2 = energize boolean (RUNE_POWER_UPDATE only)
        --- Only RUNE_TYPE_UPDATE (Mists) makes the rune mode re-read rune types.
        if event == "RUNE_TYPE_UPDATE" then CP.runeTypesDirty = true end
        OnRuneUpdate(arg1, arg2)
        return
    end

    --- Spellcast: Warlock shard prediction + Balance Druid AP prediction
    --- arg1 = unitTarget, arg2 = castGUID, arg3 = spellID, arg4 = castBarID
    --- (INTERRUPTED: arg4 = interruptedBy, arg5 = castBarID)
    if event == "UNIT_SPELLCAST_START" then
        if arg1 == "player" then
            OnSpellcastStart(arg2, arg3, arg4)
        end
        return
    end
    if event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_FAILED"
       or event == "UNIT_SPELLCAST_INTERRUPTED" then
        if arg1 == "player" then
            OnSpellcastEnd(event, arg2, arg4, arg5)
        end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if arg1 == "player" then
            --- Warlock: clear prediction when the predicted cast succeeds
            OnSpellcastEnd(event, arg2, arg4)
            --- Tip of the Spear: spell-tracked via main handler
            if CP.visible and CP.powerType == "TIP_OF_THE_SPEAR" then
                OnTipOfTheSpearSpellCast(arg3)
            end
            --- Whirlwind has no addon-owned cast tracker.
            --- DH Vengeance: soul fragment count changes on spellcast
            if CP.visible and CP.powerType == "SOUL_FRAGMENTS_VENG" then
                CP_UpdateValues_AuraSegmented(CP.powerType, CP.currentMax)
            end
        end
        return
    end

    if event == "UNIT_MAXPOWER" then
        if arg1 == "player" then
            CP_HandleMaxPowerEvent(arg2)
        end
        return
    end

    if event == "UNIT_POWER_POINT_CHARGE" then
        if arg1 == "player" then
            --- Rebuild the v6.1 charged map on the dedicated Rogue point event.
            if CP.visible and CP.renderMode == CPK.MODE.SEGMENTED
                and PLAYER_CLASS == "ROGUE"
                and CP.powerType == PT.ComboPoints
                and CP.visual and CP.visual.showCharged == true
            then
                RefreshChargedPoints()
                CP_UpdateValues(CP.powerType, CP.currentMax)
            end
        end
        return
    end

    if event == "UNIT_DISPLAYPOWER" then
        if arg1 == "player" then
            if CP_ShouldUseLiteBindings() then
                CP_HandleDisplayPowerEvent()
            else
                ThrottledFullRefresh()
            end
        end
        return
    end

    --- Stagger: health changes affect threshold colors + bar max
    if event == "UNIT_HEALTH" then
        if arg1 == "player" then
            --- CP stagger: max health = bar max, threshold recalculation
            if CP.visible and CP.renderMode == CPK.MODE.STAGGER then
                CP_RunActiveUpdate(CP.powerType, CP.currentMax)
            end
        end
        return
    end

    --- Both are bound for the player only. The unit stays unread: the payload of
    --- UNIT_MAX_HEALTH_MODIFIERS_CHANGED is secret, comparing it raises an error.
    if event == "UNIT_MAXHEALTH" or event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then
        if CP.visible and CP.renderMode == CPK.MODE.STAGGER then
            CP_RunActiveUpdate(CP.powerType, CP.currentMax)
        end
        return
    end

    return ClassPowerOnRareEvent(event, arg1)
end

-- Bound directly: the handler already takes the (frame, event, arg1..arg5)
-- shape OnEvent hands it, so a forwarding closure would only add a call frame
-- to every UNIT_POWER_FREQUENT.
eventFrame:SetScript("OnEvent", ClassPowerOnEvent)

--- Startup events exist only while at least one Class Resource feature is enabled.
--- The saved profile does not exist while this file loads, so they are bound
--- here and the first FullRefresh (PLAYER_ENTERING_WORLD) drops them when every
--- feature of the saved profile is off.
CP.SyncControllerEvents(true)

--- Public API (for Options, Edit Mode, and other modules)

-- A form or vehicle hides the class resource, not its place: what is anchored to it stays, as on a hidden unit frame.
-- A refresh keeps the hidden place laid out while something hangs on it; the first follower can ask before one did.
function MSUF.ClassPowerConfig.AnchorFrame()
    if not CPConfig.ClassPowerEnabled() then return end
    if not CP.visible and not CP.hiddenPlace then
        CPConfig.RefreshConfig()
        local height = CPConfig.ResolveClassPowerHeight(_cpDB.bars)
        if not CP.EnsureHiddenAnchor(GetPlayerFrame(), height) then return end
    end
    return CP.container
end

CP.IsRuntimeActive = function()
    return CP.visible == true
        or AM.visible == true
        or PHP.visible == true
        or CPTicker.IsActive() == true
        or CPEvents.StructuralEventsBound() == true
end
ExportPublic("MSUF_ClassPower_IsRuntimeActive", CP.IsRuntimeActive)

--- The resolver FullRefresh picks the class resource with (powerType,
--- renderMode, isAuraPower). Cold only: the resource mark menu sizes its value
--- slider to the maximum of the resource this bar shows.
--- The editor preview reads both to show the character's own resource.
if MSUF.CPBuilders then MSUF.CPBuilders.ClassPowerType, MSUF.CPBuilders.Spec = CPConfig.GetClassPowerType, GetSpec end

--- Force full refresh (call after changing DB values)
function MSUF.ClassPowerConfig.SetPlate(parent, width, height, legacy)
    local config, b = MSUF.ClassPowerConfig, MSUF_DB and MSUF_DB.bars
    -- Import once per profile. An explicit off in Core always wins.
    local import = legacy and legacy.targetUnitFrameResource == true and b and b.showTargetClassPower == nil
    if import then
        b.showTargetClassPower = true
        b.targetClassPowerWidth = b.targetClassPowerWidth or legacy.targetUnitFrameResourceWidth
        b.targetClassPowerHeight = b.targetClassPowerHeight or legacy.targetUnitFrameResourceHeight
        b.targetClassPowerOffsetY = b.targetClassPowerOffsetY or legacy.targetUnitFrameResourceY
    end
    if parent then CP.outputs.ResizePlate(width, height) end
    if config.plate == parent and not import then return end
    config.plate = parent
    FullRefresh()
end

CP.RefreshPublic = function()
    CPColors.InvalidateCaches()
    FullRefresh()
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_ClassPower_Refresh")
end
ExportPublic("MSUF_ClassPower_Refresh", CP.RefreshPublic)

CP.RefreshCDMWidthBindings = function(syncNow)
    CPConfig.RefreshConfig()
    if CP_PlayerHPNeedsRefresh() then
        CP_PlayerHPRefresh(GetPlayerFrame())
    end
    CP_RefreshEventBindings()
    if syncNow == true and (CP.visible or AM.visible or CP.CDMWidthWantsSync()) then
        CP.CDMWidthSyncLayouts(true)
    end
end

CP.PlayerHPRefreshPublic = function()
    CPConfig.RefreshConfig()
    CP_PlayerHPRefresh(GetPlayerFrame())
    CP_RefreshEventBindings()
    CP_SetStructuralEventsBound(CPConfig.AnyFeatureEnabled())
end

CP.PlayerHPRefreshTextures = function()
    CPConfig.RefreshConfig()
    if PHP.visible then
        CP.PlayerHP.RefreshTextures(GetPlayerFrame())
    end
end

CP.RefreshLayoutCurrent = function(refreshScale)
    local playerFrame = GetPlayerFrame()
    if not playerFrame then
        return false
    end
    local b = _cpDB.bars or {}
    if refreshScale and MSUF.ResourceVisibility then MSUF.ResourceVisibility.RefreshScale() end
    local cpHeight = CPConfig.ResolveClassPowerHeight(b)
    if not CP.visible then
        local anchored = CP.EnsureHiddenAnchor(
            playerFrame, cpHeight, CP_CanEditInactiveClassResource())
        --- Bear Form stacks Alternative Mana on Player Power without a class resource.
        CP.RefreshDruidFormStack(anchored and "class")
        return anchored
    end
    if not CP_Layout then return false end
    local maxP = tonumber(CP.currentMax) or 0
    if maxP <= 0 then
        return false
    end
    if not CP_Layout(playerFrame, maxP, cpHeight, CP.powerType, true) then return false end
    CP.RefreshDruidFormStack("class")
    if CP.ironfur and CP.ironfur.InvalidateLayout then
        CP.ironfur.InvalidateLayout()
    end
    CP._pf = playerFrame
    CP._layoutH = cpHeight
    CP.SyncNativeAuras()
    if CP.resourceExtras then CP.resourceExtras.Refresh() end
    return true
end

ExportPublic("MSUF_ClassPower_RefreshLayout", function(refreshScale)
    CPConfig.RefreshConfig()
    local refreshed = CP.RefreshLayoutCurrent(refreshScale == true)
    if refreshed and refreshScale == true and CP.visible then
        CP_RunActiveUpdate(CP.powerType, CP.currentMax)
    end
    return refreshed
end)

-- Called only while Edit Mode is building its resource movers. A Druid outside
-- Cat Form (or a spec with no active resource) has no live container yet.
ExportPublic("MSUF_ClassPower_EnsureEditModeAnchor", function()
    if MSUF_UnitEditModeActive ~= true or not CP_CanEditInactiveClassResource()
        or (InCombatLockdown and InCombatLockdown()) then return false end
    if CP.visible and CP.container then return true end
    CPConfig.RefreshConfig()
    local b = _cpDB.bars or {}
    if b.showClassPower == false then return false end
    local playerFrame = GetPlayerFrame()
    if not playerFrame then return false end
    return (CP.EnsureHiddenAnchor(
        playerFrame, CPConfig.ResolveClassPowerHeight(b), true))
end)

-- Source-size callbacks already run against the live profile table. Avoid the
-- generic ClassPower apply/config/event path and redistribute only the visible
-- resource layout whose configured cooldown source actually changed.
ExportPublic("MSUF_ClassPower_RefreshExternalWidth", function(sourceName)
    local b = _cpDB and _cpDB.bars
    local sources = CPConst and CPConst.CDM_FRAMES
    if not (b and sources and sources[b.classPowerWidthMode or ""] == sourceName) then
        return false
    end
    local refreshed = CP.RefreshLayoutCurrent()
    if refreshed then CP.RefreshClassWidthPlayerHP() end
    return refreshed
end)

--- Refresh class power text font (called from UpdateAllFonts)
CP.ApplyFontsPublic = function()
    CPConfig.RefreshConfig()
    CP.outputs.Style()
    if CP.visible then
        --- CP_ApplyFont re-applies on its own font-serial / apply-epoch stamps;
        --- every global font change advances one of them. It writes the count's
        --- own colour, so the painter has to put a low shard warning back.
        CP_ApplyFont()
        CP._segLastCur = nil
        if CP.bars[1] then CP.bars[1]._msufContLastCur = nil end
        -- A recharging Essence skips the count while its pip carries the current visual stamp.
        for i = 1, CP.maxBars do CP.bars[i]._msufCPVisualVersion = nil end
        CP_RunActiveUpdate(CP.powerType, CP.currentMax)
        CP.SetEbonSensorActive(CP.augCompositeActive == true)
        if CP.RefreshEbonStyle then CP.RefreshEbonStyle() end
        CP.ApplyEbonTextStyle()
        CP.SyncNativeAuras()
        --- A restyle the restricted slot denied waits for combat end.
        if CP.ebonStyleRetryPending == true then CP_RefreshEventBindings() end
    end
    if PHP.visible then
        CP_PlayerHPApplyFont()
    end
    --- Alternative Mana Power Text follows the shared font face and outline.
    if AM.visible then AM_ApplyText() end
    if CP.resourceExtras then CP.resourceExtras.Refresh() end
end
ExportPublic("MSUF_ClassPower_ApplyFonts", CP.ApplyFontsPublic)

CP.RefreshVisualsPublic = function()
    CPConfig.RefreshConfig()
    CPColors.InvalidateCaches()
    CP.outputs.Style()
    if CP.visible then
        CP_CompileVisual(CP.powerType, CP.renderMode, CP.currentMax)
        if CP_RefreshTexture then CP_RefreshTexture() end
        if CP_ApplyFont then CP_ApplyFont() end
        if CP_ApplyColors then CP_ApplyColors(CP.powerType) end
        if CP.RefreshEbonStyle then CP.RefreshEbonStyle() end
        CP.ApplyEbonTextStyle()
        CP.SyncNativeAuras()
        if CP.ebonStyleRetryPending == true then CP_RefreshEventBindings() end
        if CP.powerType == "IRONFUR" and CP.ironfur and CP.ironfur.RefreshVisual then
            CP.ironfur.RefreshVisual()
        end
    end
    if AM.visible then
        AM_ApplyColor()
        AM_RefreshTexture()
    end
    if PHP.visible then
        CP.PlayerHP.RefreshTextures(GetPlayerFrame(), true)
    end
    if CP.resourceExtras then CP.resourceExtras.Refresh() end
end
--- The shared bar texture changed (Runtime/MSUF_TextureRuntime.lua).
ExportPublic("MSUF_ClassPower_RefreshTextures", CP.RefreshVisualsPublic)

CP.ApplyRoundedSurfacePublic = function(masterEnabled)
    local rounded = MSUF and MSUF.RoundedSurface
    local applyAltMana = rounded and rounded.ApplyAltMana
    if type(applyAltMana) == "function" then applyAltMana(AM, masterEnabled) end
    local applyClassPower = rounded and rounded.ApplyClassPower
    if type(applyClassPower) ~= "function" then return false end
    -- The shape pass (MSUF_UF_RoundedFrames.lua ApplyAll) passes the master
    -- switch; there the target and nameplate copies take the new shape now.
    -- A player layout passes nothing: the copies shape on their own layout.
    if masterEnabled ~= nil then
        local target, plate = CP.outputs.target, CP.outputs.plate
        if target and target.visible then applyClassPower(target, masterEnabled) end
        if plate and plate.visible then applyClassPower(plate, masterEnabled) end
    end
    -- The Player health bar redraws once the class resources' shape changed, or
    -- on the shape pass after combat when combat made it draw square.
    local active, maskPath = applyClassPower(CP, masterEnabled)
    if PHP.visible and ((maskPath or false) ~= PHP._classShapeKey or masterEnabled ~= nil and PHP._msufRPHPPending) then
        CP.PlayerHP.Refresh(GetPlayerFrame())
    end
    return active
end
ExportPublic("MSUF_ClassPower_ApplyRoundedSurface", CP.ApplyRoundedSurfacePublic)

CP.ApplyPublic = function(opts)
    --- Unit Frames off this session: the full refresh builds nothing and only tells the listeners.
    if type(opts) ~= "table" or MSUF.Lifecycle.SystemOff("unitframes") then
        CP.RefreshPublic()
        return true
    end

    local did = false
    if opts.full == true or opts.structure == true or opts.layout == true then
        CP.RefreshPublic()
        did = true
    else
        local visuals = opts.visuals == true or opts.colors == true or opts.textures == true
        if visuals then
            local invalidateBalance = opts.colors == true and MSUF.Optional("MSUF_BAL_InvalidateColors")
            if invalidateBalance then invalidateBalance() end
            CP.RefreshVisualsPublic()
            did = true
        end
        if (opts.fonts == true or opts.text == true) and not visuals then
            CP.ApplyFontsPublic()
            did = true
        end
        if opts.anchor == true or opts.reanchor == true or opts.geometry == true then
            local refreshLayout = MSUF.Optional("MSUF_ClassPower_RefreshLayout")
            if refreshLayout and refreshLayout() then
                did = true
            end
        end
    end

    if opts.playerHPTextures == true then
        CP.PlayerHPRefreshTextures()
        did = true
    elseif opts.playerHP == true then
        CP.PlayerHPRefreshPublic()
        did = true
    end

    if opts.cdm == true or opts.width == true then
        CP.RefreshCDMWidthBindings(opts.syncNow ~= false)
        did = true
    elseif opts.events == true then
        CPConfig.RefreshConfig()
        CP_RefreshEventBindings()
        CP_SetStructuralEventsBound(CPConfig.AnyFeatureEnabled())
        did = true
    end

    if not did then
        CPConfig.RefreshConfig()
    end
    MSUF.EventBus:Publish("CONFIG_APPLIED", "MSUF_ClassPower_Apply")
    return true
end
ExportPublic("MSUF_ClassPower_Apply", CP.ApplyPublic)

do
    MSUF.Require("MSUF_RegisterAnyEditModeListener", FILE)(function(active)
        if MSUF.Lifecycle.SystemOff("unitframes") then return end
        --- A full refresh during an Edit Mode session hides Alt Mana
        --- (Refresh.ApplyAltMana); leaving Edit Mode shows it again.
        if active ~= true and not AM.visible and _cpDB.bars and _cpDB.bars.showAltMana == true then
            local playerFrame = GetPlayerFrame()
            if playerFrame then
                Refresh.ApplyAltMana(playerFrame, true, false)
                if AM.visible then
                    CP.structuralFlags, CP.structuralPowerType, CP.structuralRenderMode = CPConfig.ComputeStructuralSignature()
                    CP_RefreshEventBindings()
                end
            end
        end
        CP.RefreshDruidFormStack(nil, active == true)
        if not (CP.visible and CP.container) then return end
        CP.RefreshDruidFormVisibility(active == true)
        if active == true then
            CP_SetOocContainerHidden(false)
            CP.container._msufCPAlpha = 1
            CP.container:SetAlpha(1)
            if CP.container._cpPaint then CP.container:_cpPaint("SetAlpha", 1) end
            if CP._playerPowerOocHidden then CP_SyncPlayerPowerOOC(false) end
        else
            CP_RunActiveUpdate(CP.powerType, CP.currentMax)
            if CP.renderMode == CPK.MODE.IRONFUR then CP.ironfur.RefreshVisibility() end
        end
    end)
end

do
    if MSUF and MSUF.UF and type(MSUF.UF.RegisterVisualRefreshCallback) == "function" then
        MSUF.UF.RegisterVisualRefreshCallback("ClassPower", function(unit)
            if unit == "player" then
                CP.ApplyPublic({ visuals = true, playerHP = true })
            end
        end)
    end
end

--- Complete the ClassPower module teardown. Active Aug is never routed here in
--- combat: Disable() retains the live surface and the event driver calls this
--- once on PLAYER_REGEN_ENABLED. Clear every Player-power ownership flag before
--- the refresh so no class-resource identity survives module shutdown.
function CP.DisableNow()
    --- As in Edit Mode: the owners' own placement, whatever the option says.
    CP.RefreshDruidFormStack(nil, true)
    CPConfig.RefreshConfig()
    CP.augLifecycleRetryPending = false
    CP.augLifecycleDisablePending = false
    CP.augLifecycleTarget = nil

    local augWasActive = CP.augCompositeActive == true or CPConst.PowerOwnership.augEvoker == true
    local displayPowerWasOverridden = CPConst.PowerOwnership.displayMana == true
    CPConst.PowerOwnership:SetDisplay(false, false, false)

    CP_RefreshEventBindings()
    CP_SetStructuralEventsBound(false)
    CP.SyncControllerEvents(false)
    CPSurface.ClearAugCompositeState()
    Refresh.HideClassPower()
    Refresh.ApplyAltMana()
    if CP.resourceExtras then CP.resourceExtras.Disable() end
    --- The second Player HP bar lives in PHP.frame plus a sibling outline host.
    CP.PlayerHPHide()
    if augWasActive or displayPowerWasOverridden then CPConst.PowerOwnership:NotifyChanged() end
end
--- Login starts class power past the module registry, so its pass alone finds nothing to turn off.
MSUF.Lifecycle.OnSystemStop("unitframes", function()
    CP.DisableNow()
    --- Font and texture changes would start the helpers again.
    CP.resourceExtras = nil
end)

--- Phase 4: Module Registration
do
    do
        MSUF.Require("MSUF_RegisterModule", FILE)("ClassPower", {
            order = 30,
            IsEnabled = function()
                -- Unit Frames off this session: class power never starts.
                return not MSUF.Lifecycle.SystemOff("unitframes") and CPConfig.AnyFeatureEnabled()
            end,
            Enable = function()
                --- Re-enable before regen cancels a deferred module teardown.
                --- FullRefresh below either keeps the still-correct composite or
                --- arms the ordinary transition retry for the new live state.
                CP.augLifecycleDisablePending = false
                CP.augLifecycleRetryPending = false
                CP.augLifecycleTarget = nil
                CP.SyncControllerEvents(true)
                FullRefresh()
            end,
            Disable = function()
                if CP.augCompositeActive == true
                    and InCombatLockdown and InCombatLockdown()
                then
                    CP.augLifecycleDisablePending = true
                    CP.augLifecycleRetryPending = true
                    CP.augLifecycleTarget = false
                    CP_RefreshEventBindings()
                    return
                end
                CP.DisableNow()
            end,
            RefreshSettings = function(_, source)
                CPColors.ResetTokens()
                FullRefresh()
            end,
            Shutdown = function()
                CPColors.ResetTokens()
                if IS_CLASSIC and MSUF.Compat and type(MSUF.Compat.SetBlizzardClassResourcesSuppressed) == "function" then
                    MSUF.Compat.SetBlizzardClassResourcesSuppressed(false)
                end
            end,
        })
    end
end

--- Balance Druid prediction/runtime moved to ClassPower\\MSUF_CP_BalanceDruid.lua.
