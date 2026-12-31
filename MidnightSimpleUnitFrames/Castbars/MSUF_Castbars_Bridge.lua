-- Backend ownership, Blizzard frame suppression and the castbar module lifecycle.
-- Player, Driver and Pools own the cast implementations.

local _, ns = ...
local IsSecret = issecretvalue
local Castbars = ns.Require("MSUF", "Castbars/MSUF_Castbars_Bridge.lua").Castbars
local Config = Castbars.Config
local Anchors = Castbars.Anchors
local Backend = Castbars.Backend
local Bridge = Castbars.Bridge
local ChannelTicks = Castbars.ChannelTicks
local Driver = Castbars.Driver
local FocusDriver = Castbars.FocusDriver
local Frames = Castbars.Frames
local KickReady = Castbars.KickReady
local Manager = Castbars.Manager
local PublicAPI = Castbars.PublicAPI

local Publish = PublicAPI.Publish

ns.UF = ns.UF or {}

-- State/MSUF_Defaults.lua and Kernel/MSUF_Modules.lua load before this file.
local EnsureDB = ns.Optional("MSUF_EnsureDB")
local RegisterModule = ns.Require("MSUF_RegisterModule", "Castbars/MSUF_Castbars_Bridge.lua")

local function GeneralDB()
    if type(EnsureDB) == "function" then
        EnsureDB()
    end

    return (Config.Read().general) or {}
end

local function GetBackend(unit)
    unit = Backend.Unit(unit)
    local record = unit and Config.Read(unit)
    return record and record.backend
end

local function ShouldUseMSUF(unit)
    return GetBackend(unit) == "MSUF"
end

local function ShouldUseBlizzard(unit)
    return unit == "player" and GetBackend(unit) == "BLIZZARD"
end

local IsCastbarEnabledForUnit = Bridge.IsCastbarEnabledForUnit
if type(IsCastbarEnabledForUnit) ~= "function" then
    IsCastbarEnabledForUnit = function(unit)
        return ShouldUseMSUF(unit)
    end
end
Bridge.IsCastbarEnabledForUnit = IsCastbarEnabledForUnit

--- Reversible ownership for Blizzard's player castbar. PetCastingBarFrame is
--- owned by Blizzard's PetFrame lifecycle and must stay outside this bridge;
--- coupling it to the player backend can leave Blizzard dispatching
--- PLAYER_ENTERING_WORLD with a nil pet unit. A shared OnShow guard is
--- installed once per player frame and is a no-op whenever Blizzard owns it.
local nativeOwnershipPending = false
local eventFrame
local nativeRecords = setmetatable({}, { __mode = "k" })

ns.Castbars = ns.Castbars or {}
local NativeOwner = ns.Castbars.NativeOwner or {}
ns.Castbars.NativeOwner = NativeOwner

local function SetBlizzardPlayerCastbarAllowed(allowed)
    ns.UF.blizzardCastbarOwner = allowed and "Blizzard" or GetBackend("player")
end

--- The cast events CastingBarMixin:SetUnit registers for its unit, the same
--- thirteen unit events plus PLAYER_ENTERING_WORLD on every client
--- (Blizzard_UIPanels_Game/Shared/CastingBarFrame.lua on ptr2, live, forever,
--- classic, classic_anniversary and classic_era). The release hands exactly
--- these back.
local NATIVE_CAST_EVENTS = {
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
    "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
    "UNIT_SPELLCAST_EMPOWER_START", "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP",
    "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
}

--- WoW Forever defines a second player castbar, GamepadPlayerCastingBarFrame,
--- that handles cast events only while the Gamepad UI style is active (and
--- PlayerCastingBarFrame then ignores them). It is owned like the main bar; no
--- other client defines it, so the lookup is a no-op there.
local function ForEachBlizzardPlayerCastbar(callback)
    local player = PlayerCastingBarFrame
    local legacyPlayer = CastingBarFrame
    local gamepadPlayer = GamepadPlayerCastingBarFrame
    if player then callback(player) end
    if legacyPlayer and legacyPlayer ~= player then callback(legacyPlayer) end
    if gamepadPlayer and gamepadPlayer ~= player and gamepadPlayer ~= legacyPlayer then
        callback(gamepadPlayer)
    end
end

--- Blizzard's player castbar is a managed frame on every client (mirror:
--- BottomManagedFrameTemplate on Mainline and Forever, UIParentBottomManaged-
--- FrameTemplate on the Classic clients): its OnHide runs the bottom managed
--- container layout, which also places ExtraAbilityContainer. Hide() from
--- addon code runs that layout tainted, so a shown managed bar is concealed
--- instead: alpha 0 and no mouse. Its cast events are gone, so it shows no cast;
--- Blizzard hides it itself (Edit Mode exit) and MSUF's release restores it.
--- Hiding stays for a bar outside the container (Forever's GamepadPlayer-
--- CastingBarFrame: its OnHide lays nothing out), and a hidden bar is left alone.
--- Previews (MSUF_HideBlizzardPlayerCastbar) conceal through the same helper.
local function ConcealNativeFrame(frame)
    local shown = frame.IsShown and frame:IsShown()
    if IsSecret(shown) or not shown then return end
    if frame.isManagedFrame ~= true then
        frame:Hide()
        return
    end
    local record = nativeRecords[frame]
    if not record then
        record = {}
        nativeRecords[frame] = record
    end
    local alpha = frame:GetAlpha()
    -- GetAlpha can lose Color in 12.2. Keep the last readable snapshot
    -- across repeated suppression, or restore normal visibility on release.
    if IsSecret(alpha) then
        record.alpha = record.alpha or 1
        frame:SetAlpha(0)
    elseif alpha > 0 then
        record.alpha = alpha
        frame:SetAlpha(0)
    elseif record.alpha == nil then
        -- Preserve an initially transparent bar if a later read is restricted.
        record.alpha = 0
    end
    if frame:IsMouseEnabled() then
        record.mouse = true
        frame:EnableMouse(false)
    end
end
NativeOwner.Conceal = ConcealNativeFrame

local function RevealNativeFrame(frame, record)
    if record.alpha ~= nil then
        if record.alpha > 0 then frame:SetAlpha(record.alpha) end
        record.alpha = nil
    end
    if record.mouse then
        frame:EnableMouse(true)
        record.mouse = nil
    end
end

local function DeferNativeOwnership()
    nativeOwnershipPending = true
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function HideSuppressedNativeFrame(frame)
    local record = nativeRecords[frame]
    if not record or not record.suppressed then return end
    if record.forceOff and ns.Util.InCombat() then
        DeferNativeOwnership()
        return
    end
    ConcealNativeFrame(frame)
end

local function EnsureNativeHideGuard(frame, record)
    if record.hideGuardInstalled or type(frame.HookScript) ~= "function" then
        return
    end

    frame:HookScript("OnShow", HideSuppressedNativeFrame)
    record.hideGuardInstalled = true
end

--- Force Off may take over a castbar that an external addon already muted.
--- Track just the native events we remove so selecting Blizzard again does
--- not restore subscriptions that we never detached.
local function DetachForceOffEvents(frame, record)
    local events = record.forceOffEvents
    for index = 1, #NATIVE_CAST_EVENTS do
        local event = NATIVE_CAST_EVENTS[index]
        if frame:IsEventRegistered(event) then
            if not events then
                events = {}
                record.forceOffEvents = events
            end
            frame:UnregisterEvent(event)
            events[event] = true
        end
    end
    if frame:IsEventRegistered("PLAYER_ENTERING_WORLD") then
        frame:UnregisterEvent("PLAYER_ENTERING_WORLD")
        record.forceOffWorldEvent = true
    end
end

local function SetNativeFrameSuppressed(frame, suppressed, forceOff)
    if not frame then return false end

    local record = nativeRecords[frame]

    if suppressed then
        record = record or {}
        nativeRecords[frame] = record
        if not record.suppressed then
            local unit = frame.unit
            record.unit = not IsSecret(unit) and type(unit) == "string" and unit ~= "" and unit or nil
            EnsureNativeHideGuard(frame, record)
            if not forceOff and type(frame.UnregisterAllEvents) == "function" then
                frame:UnregisterAllEvents()
                record.detached = true
            end
        end
        if forceOff then DetachForceOffEvents(frame, record) end
        ConcealNativeFrame(frame)
        record.suppressed = true
        record.forceOff = forceOff
        return true
    end

    -- A bar the previews concealed has a record without the suppression.
    if record then RevealNativeFrame(frame, record) end
    if not (record and (record.suppressed or record.detached or record.forceOffEvents or record.forceOffWorldEvent)) then
        return false
    end

    -- The release registers the bar's cast events again through its own widget
    -- API, exactly as SetUnit would, and never calls SetUnit: that mixin method
    -- writes unit, spellID, casting and the other cast fields from MSUF code,
    -- every later cast reads them tainted (CastingBarMixin:OnEvent) and its
    -- OnShow lays out the bottom managed container, where ExtraActionButton1
    -- is protected. Only restore a CastingBarMixin bar still bound to the
    -- same unit. An external owner can clear or replace it during suppression.
    -- Blizzard takes over on the next cast, without a SetUnit resync.
    local castUnit = frame.unit
    if type(frame.SetUnit) == "function" and record.unit and not IsSecret(castUnit) and castUnit == record.unit then
        local events = record.forceOffEvents
        if record.detached or events then
            for index = 1, #NATIVE_CAST_EVENTS do
                local event = NATIVE_CAST_EVENTS[index]
                if record.detached or events[event] then frame:RegisterUnitEvent(event, castUnit) end
            end
        end
        if record.detached or record.forceOffWorldEvent then frame:RegisterEvent("PLAYER_ENTERING_WORLD") end
    end
    record.unit = nil
    record.detached = nil
    record.forceOff = nil
    record.forceOffEvents = nil
    record.forceOffWorldEvent = nil
    record.suppressed = nil
    return true
end

function NativeOwner:Apply(event)
    local player = Config.Read("player")
    local suppress = player.backend ~= "BLIZZARD"
    local forceOff = player.backend == "HIDE" and Backend.IsForceOff("player", player.general)
    SetBlizzardPlayerCastbarAllowed(not suppress)

    if (forceOff and ns.Util.InCombat(event)) or (type(InCombatLockdown) == "function" and InCombatLockdown()) then
        DeferNativeOwnership()
        if suppress and not forceOff then ForEachBlizzardPlayerCastbar(ConcealNativeFrame) end
        return false
    end

    local hadPending = nativeOwnershipPending
    nativeOwnershipPending = true
    local foundAny = false
    ForEachBlizzardPlayerCastbar(function(frame)
        foundAny = true
        SetNativeFrameSuppressed(frame, suppress, forceOff)
    end)
    nativeOwnershipPending = false
    if hadPending then eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    return foundAny
end

local function SuppressBlizzardPlayerCastbars()
    return NativeOwner:Apply()
end
Bridge.SuppressBlizzardPlayerCastbars = SuppressBlizzardPlayerCastbars
Publish("MSUF_SuppressBlizzardPlayerCastbars", Bridge.SuppressBlizzardPlayerCastbars)

eventFrame = MSUF.Lifecycle.OwnSystemFrame("unitframes", CreateFrame("Frame"))

local function RegisterOwnershipEvents()
    eventFrame:RegisterEvent("PLAYER_LOGIN")
    eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    eventFrame:RegisterEvent("ADDON_LOADED")
end

local function SyncBlizzardCastbarEvents()
    local wanted = not ShouldUseBlizzard("player")
    eventFrame:UnregisterAllEvents()
    if wanted then RegisterOwnershipEvents() end
    if nativeOwnershipPending then eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
    return wanted
end
-- Not SyncBlizzardCastbarEvents at file load: the client loads the
-- SavedVariables after every file ran, so the backend read there answered the
-- default (MSUF owns the player castbar). Until login the events are the ones
-- that default asked for; PLAYER_LOGIN resyncs them from the saved profile.
RegisterOwnershipEvents()

local appliedPlayerBackend
local function ApplyPlayerBackend()
    local backend = GetBackend("player")
    SyncBlizzardCastbarEvents()
    SuppressBlizzardPlayerCastbars()

    local applyPlayerState = Manager.PlayerCastbar_ApplyBackendState
    if type(applyPlayerState) == "function" then applyPlayerState() end
    if appliedPlayerBackend and (appliedPlayerBackend == "BLIZZARD") ~= (backend == "BLIZZARD")
        and ns.UF.ApplyBlizzardPlayerFrame then
        ns.UF.ApplyBlizzardPlayerFrame("CASTBAR_PROVIDER")
    end
    if not nativeOwnershipPending then appliedPlayerBackend = backend end
end

eventFrame:SetScript("OnEvent", function(_, event, addonName)
    -- The first event with the saved profile: keep the events it asks for.
    if event == "PLAYER_LOGIN" then
        Config.SyncPlayerFrameSetting()
        ApplyPlayerBackend()
        return
    end
    if event == "ADDON_LOADED"
        and addonName ~= "Blizzard_CastingBarFrame"
        and addonName ~= "Blizzard_CastingBar"
        and addonName ~= "Blizzard_UnitFrame"
    then
        return
    end

    NativeOwner:Apply(event)
end)

-- The unit-frame apply queue has already passed its combat fence.
function Bridge.ApplyPlayerFrameChange()
    Config.SyncPlayerFrameSetting()
    local backend = GetBackend("player")
    if appliedPlayerBackend == backend then return false end
    ApplyPlayerBackend()
    if backend ~= "MSUF" then
        Anchors.UpdateCastbarWidthSourceSync(Config.Read().general, "player")
    end
    return true
end

local AreAnyCastbarsEnabled = Bridge.AreAnyCastbarsEnabled
if type(AreAnyCastbarsEnabled) ~= "function" then
    AreAnyCastbarsEnabled = function()
        if ShouldUseMSUF("player") or ShouldUseMSUF("target") or ShouldUseMSUF("focus") then
            return true
        end

        if ShouldUseMSUF("boss") and not (Config.Read() and Config.Read().boss and Config.Read().boss.enabled == false) then
            return true
        end

        if ShouldUseMSUF("arena") and not (Config.Read() and Config.Read().arena and Config.Read().arena.enabled == false) then
            return true
        end

        return false
    end
end
Bridge.AreAnyCastbarsEnabled = AreAnyCastbarsEnabled

local CastbarsForceHideAll = Bridge.Castbars_ForceHideAll
if type(CastbarsForceHideAll) ~= "function" then
    CastbarsForceHideAll = function()
        local function Hide(frame)
            if frame and frame.Hide then
                frame:Hide()
            end
        end

        Hide(Frames.player)
        Hide(Frames.target)
        Hide(Frames.focus)

        -- Boss and arena: every built pool (MSUF_CastbarPools.lua).
        local pools = ns.Castbars and ns.Castbars.Pools
        local poolOrder = pools and pools.order
        for poolIndex = 1, poolOrder and #poolOrder or 0 do
            local castbars = poolOrder[poolIndex].Castbars()
            if type(castbars) == "table" then
                for index = 1, #castbars do
                    Hide(castbars[index])
                end
            end
        end
    end
end
Bridge.Castbars_ForceHideAll = CastbarsForceHideAll

--- One refresh entry for menus/profile changes. It syncs legacy backend flags,
--- applies ownership changes, and hides stale frames if no castbar feature is on.
local CastbarsOnSettingsChanged = Bridge.Castbars_OnSettingsChanged
if type(CastbarsOnSettingsChanged) ~= "function" then
    CastbarsOnSettingsChanged = function(_, current, fullApplyPending, interruptApplied)
        if not current then Config.Invalidate() end
        local syncBackend = Backend.SyncCastbarBackendLegacyFlags
        if type(syncBackend) == "function" then
            syncBackend(Config.Source(true).general)
        end

        if not ns.Util.InCombat() then Config.SyncPlayerFrameSetting() end
        ApplyPlayerBackend()
        -- The castbar files below load after this one, before any settings
        -- change: the focus kick state driver, the castbar driver and the
        -- interrupt-ready indicator.
        FocusDriver.FocusKickDriver_ForceUpdate()
        Driver.CastbarDriver_SyncLifecycle(true)
        if not interruptApplied then
            if fullApplyPending then
                -- The full appearance pass notifies consumers after applying the new look.
                KickReady.RefreshEngine()
            else
                KickReady.KickReady_RefreshAll(true)
            end
        end

        local applyUnitState = Driver.CastbarDriver_ApplyBackendState
        if type(applyUnitState) == "function" then
            applyUnitState("target")
            applyUnitState("focus")
        end

        -- Boss, then arena: backend flags, lifecycle and frames of each pool.
        local pools = ns.Castbars and ns.Castbars.Pools
        local poolOrder = pools and pools.order
        for poolIndex = 1, poolOrder and #poolOrder or 0 do
            poolOrder[poolIndex].ApplyEnabled()
        end

        -- Castbars/MSUF_CastbarAnchors.lua and _ChannelTicks.lua (after this file).
        Anchors.UpdateCastbarWidthSourceSync(GeneralDB())
        ChannelTicks.ApplyPlayerChannelTickMarkers()

        if not AreAnyCastbarsEnabled() then
            CastbarsForceHideAll()
        end
    end
end
Bridge.Castbars_OnSettingsChanged = CastbarsOnSettingsChanged
Publish("MSUF_Castbars_OnSettingsChanged", Bridge.Castbars_OnSettingsChanged)
-- Unit Frames turned off while running: every unit now resolves to Blizzard's or no castbar.
MSUF.Lifecycle.OnSystemStop("unitframes", function() CastbarsOnSettingsChanged() end)

local function RunNextFrame(callback)
    if type(callback) ~= "function" then
        return
    end

    C_Timer.After(0, callback)
end

local CastbarsRunNextFrame = Bridge.Castbars_RunNextFrame
if type(CastbarsRunNextFrame) ~= "function" then
    CastbarsRunNextFrame = RunNextFrame
end
Bridge.Castbars_RunNextFrame = CastbarsRunNextFrame

--- Module registration lets the kernel disable/shutdown castbars without
--- knowing about individual player/target/focus/boss implementation files.
RegisterModule("Castbars", {
    order = 40,
    IsEnabled = function()
        return AreAnyCastbarsEnabled()
    end,
    Enable = function() end,
    Disable = function()
        CastbarsOnSettingsChanged("module_disable")
        CastbarsForceHideAll()
    end,
    Shutdown = function()
        CastbarsOnSettingsChanged("module_shutdown")
        CastbarsForceHideAll()
    end,
    RefreshSettings = function(_, reason)
        CastbarsOnSettingsChanged(reason or "module_refresh")
        ChannelTicks.ApplyPlayerChannelTickMarkers()
    end,
})
