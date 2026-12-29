--- EditMode/MSUF_EditMode_State.lua - Edit Mode state machine
--- Manages: enter/exit lifecycle, combat lockdown, AnyEditMode listeners,
--- boss preview, Blizzard EM sync, and keeps all legacy globals in sync.
local _, MSUF = ...
local Preview = MSUF.Require("MSUF", "Shell/EditMode/MSUF_EditMode_State.lua").UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table",
  "MSUF: missing required dependency 'UF.Preview' required by Shell/EditMode/MSUF_EditMode_State.lua")
local validateKind = type(Preview.Validate)
assert(validateKind == "function",
  "MSUF: missing required dependency 'UF.Preview.Validate' required by Shell/EditMode/MSUF_EditMode_State.lua")
Preview.Validate("Shell/EditMode/MSUF_EditMode_State.lua")
local SetEditModeOn = Preview.Bind("editMode", true)
local SetEditModeOff = Preview.Bind("editMode", false)
local SetAllOn = Preview.Bind("all", true)
local SetAllOff = Preview.Bind("all", false)
local SetBossOff = Preview.Bind("boss", false)
local SetArenaOff = Preview.Bind("arena", false)
local SetBossPageClear = Preview.Bind("bossPage", nil)
local SetArenaPageClear = Preview.Bind("arenaPage", nil)
local SetUnitPageOn = Preview.Bind("unitPage", true)
local SetUnitPageOff = Preview.Bind("unitPage", false)
local ExportPublic = MSUF.ExportPublic
local function PublishCompat(name, value)
    return ExportPublic(name, value)
end
local CALLER = "Shell/EditMode/MSUF_EditMode_State.lua"
local Scheduler = MSUF.Require("MSUF_Scheduler", CALLER)
local EM2 = MSUF.Require("MSUF_EM2", CALLER)
local Util = EM2.Util

--- Calls a collaborator that loads later or may be absent, resolved per call
--- so a hook on its global still applies. Returns true when it ran.
local ApplyGroupSettingsForKeySafe = Util.ApplyGroupSettingsForKeySafe
local ProfileIdentity, IsCurrentProfile = Util.ProfileIdentity, Util.IsCurrentProfile
local SharedHistoryService = Util.SharedHistoryService

local State = {}
EM2.State = State
MSUF.EditMode = State
if MSUF.EventBus then MSUF.EventBus:DefineEvent("EDITMODE_STATE") end
local ENTER_DEFER_DELAY = 0.03

--- Internal state
local active      = false
local unitKey     = nil
local provider    = nil
local externalPreviewSuspended, pendingExternalDiscard = false, false
local combatFrame = nil
local combatEventMode = nil
local pendingCombatExitApply = false

local IsConfigCombatLocked = Util.IsConfigCombatLocked
local ShowConfigCombatLockMessage = Util.ShowConfigCombatLockMessage

--- One owner for the session's one-shot timers. Keys are stable identities
--- (the Scheduler's rule) and the last call per key wins; Exit and Cancel All
--- drop every pending timer, so none runs after Edit Mode closes.
local sessionTimerKeys = {}
function State.After(key, delay, fn)
    sessionTimerKeys[key] = true
    return Scheduler.ScheduleAfter(key, delay, fn)
end

function State.IsTimerPending(key)
    return Scheduler.IsScheduled(key)
end

--- Called after the popups closed: their OnHide focus refresh is one of the
--- dropped timers, and its result (no popup open) is set here instead.
local function CancelSessionTimers()
    for key in pairs(sessionTimerKeys) do
        Scheduler.CancelScheduled(key)
        sessionTimerKeys[key] = nil
    end
    State.SetPopupOpen(false)
end

--- Legacy global sync (contract with 30+ external files)
local function SyncLegacy()
    local previewActive = active and not externalPreviewSuspended
    local changed = (previewActive and SetEditModeOn or SetEditModeOff)()
    if changed then MSUF.UF.RefreshOocFadeFrames(true) end
    PublishCompat("MSUF_CurrentEditUnitKey", unitKey)
    local st = MSUF.Optional("MSUF_EditState")
    if st then
        st.active  = previewActive
        st.unitKey = unitKey
    end
end

-- Subscribers may open or close another session; notify only after synchronous work finishes.
local function PublishState()
    if MSUF.EventBus then
        MSUF.EventBus:Publish("EDITMODE_STATE", active, unitKey, provider, externalPreviewSuspended)
    end
end

--- Ensure MSUF_EditState table exists (other files rawget it)
local editState = MSUF.Optional("MSUF_EditState")
if type(editState) ~= "table" then
    editState = {
        active              = false,
        unitKey             = nil,
        popupOpen           = false,
        arrowBindingsActive = false,
        fatalDisabled       = false,
    }
end
PublishCompat("MSUF_EditState", editState)

--- AnyEditMode listener notifications
local anyEditModeListeners = MSUF.Optional("MSUF_AnyEditModeListeners")
if type(anyEditModeListeners) ~= "table" then anyEditModeListeners = {} end
PublishCompat("MSUF_AnyEditModeListeners", anyEditModeListeners)

local function MSUF_RegisterAnyEditModeListener(fn)
    if type(fn) ~= "function" then return end
    local t = MSUF.Require("MSUF_AnyEditModeListeners", CALLER)
    t[#t + 1] = fn
end
ExportPublic("MSUF_RegisterAnyEditModeListener", MSUF_RegisterAnyEditModeListener)

-- Each listener in its own turn: lastNotified is set first, so a raise must
-- not keep the later listeners from hearing this state.
local function NotifyAnyListener(_, fn, previewActive)
    if type(fn) == "function" then fn(previewActive) end
end

local lastNotified = nil
local function NotifyListeners()
    local previewActive = active and not externalPreviewSuspended
    if lastNotified == previewActive then return end
    lastNotified = previewActive
    local t = MSUF.Optional("MSUF_AnyEditModeListeners")
    if not t then return end
    MSUF.RunEach(t, NotifyAnyListener, previewActive)
end

local function EnsureDB()
    if MSUF_DB then return true end
    local fn = MSUF.Optional("MSUF_EnsureDB")
    if type(fn) == "function" then
        fn()
        return MSUF_DB ~= nil
    end
    local nsEnsureDB = MSUF.MSUF_EnsureDB or MSUF.EnsureDB
    if type(nsEnsureDB) == "function" then
        nsEnsureDB()
        return MSUF_DB ~= nil
    end
    return false
end
local ApplyAllSettingsSafe = Util.ApplyAllSettingsSafe
local ApplySettingsForKeySafe = Util.ApplySettingsForKeySafe
--- Public read-only accessors
function State.IsActive()      return active end
function State.GetUnitKey()    return unitKey end
function State.GetProvider()   return provider end
function State.IsExternalPreviewSuspended() return externalPreviewSuspended end

--- An aura group is selected beside the unit key; like SetUnitKey it takes the arrow keys from a clicked preview.
function State.SelectAuraGroup(unit, kind)
    MSUF.Require("MSUF_EM2_SetPreviewNudgeTarget", CALLER)(nil)
    ExportPublic("MSUF_EM2_ActiveAuraUnit", unit)
    ExportPublic("MSUF_EM2_ActiveAuraGroup", kind)
end

function State.SetUnitKey(key)
    --- A preview's own arrow-key target outranks the unit key; a group sets its own after this call.
    MSUF.Require("MSUF_EM2_SetPreviewNudgeTarget", CALLER)(nil)
    if type(key) ~= "string" or key:sub(1, 5) ~= "aura_" then
        if EM2.AuraPopup and EM2.AuraPopup.IsOpen() then EM2.AuraPopup.Close() end
        ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
        ExportPublic("MSUF_EM2_ActiveAuraUnit", nil)
    end
    unitKey = key
    SyncLegacy()
    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(key, nil, nil, { source = "state", syncState = false })
    end
    PublishState()
end

function State.SetPopupOpen(open)
    local st = MSUF.Optional("MSUF_EditState")
    if st then st.popupOpen = open and true or false end
end

--- Global snapshot for Cancel All (restore pre-edit-mode state). This is the
--- complete active profile, not only geometry keys: Menu2 can remain open
--- while Edit Mode is active, so Cancel All must also roll back settings made
--- from that surface during the same Edit Mode session.
local _snapshot = nil
local _snapshotProfile = nil

local function SnapshotDB()
    local db = MSUF_DB
    if not db then
        _snapshot = nil
        _snapshotProfile = nil
        return
    end
    _snapshot = MSUF.Require("MSUF_DeepCopy", CALLER)(db)
    _snapshotProfile = ProfileIdentity()
end

local function RestoreSnapshotTable(dst, src, seen)
    if type(dst) ~= "table" or type(src) ~= "table" then return false end
    seen = seen or {}
    seen[src] = dst
    for key in pairs(dst) do
        if src[key] == nil then dst[key] = nil end
    end
    for key, value in pairs(src) do
        if type(value) == "table" then
            if seen[value] then
                dst[key] = seen[value]
            else
                if type(dst[key]) ~= "table" then dst[key] = {} end
                RestoreSnapshotTable(dst[key], value, seen)
            end
        else
            dst[key] = value
        end
    end
    return true
end

local function HardHideEditModePreviews()
    SetUnitPageOff()
    SetAllOff()
    SetBossOff()
    SetBossPageClear()
    --- Arena mirrors the boss preview flags. Leaving them raised keeps the
    --- secure "[nocombat] show" driver on arena1-N after exit.
    SetArenaOff()
    SetArenaPageClear()
    MSUF.UF.ClearEditModeOpponents()

    MSUF.Require("MSUF_HideAllCastbarPreviews", CALLER)()
    MSUF.Require("MSUF_GF_EM2_HidePreview", CALLER)()
end

local function PlayLogoIntro()
    MSUF.Require("MSUF_PlayEditModeLogoIntro", CALLER)()
end

local function StopLogoIntro()
    MSUF.Require("MSUF_StopEditModeLogoIntro", CALLER)()
end

local function RestoreGameplayAnchors()
    local timer = MSUF.MSUF_Gameplay_ApplyCombatTimerAnchorFn
    local gameplayState = MSUF.MSUF_Gameplay_ApplyCombatStatePosition
    if timer then timer() end
    if gameplayState then gameplayState() end
end

local function RestoreRuntimeAfterEditModeExit()
    RestoreGameplayAnchors()
    --- The arena preview writes synthetic opponent data into the real arena
    --- buttons; its owner strips that data (combat-safe) and re-applies the
    --- arena visibility, alpha, aura and castbar-preview lanes.
    MSUF.Require("MSUF_SyncArenaUnitframePreviewWithUnitEdit", CALLER)()
    MSUF.Require("MSUF_RefreshAllUnitVisibilityDrivers", CALLER)(false)
    MSUF.Require("MSUF_UpdateBossCastbarPreview", CALLER)()
    --- Inside an arena preparation room the preview replaced the prep
    --- opponent identity; re-seed it exactly as PLAYER_ENTERING_WORLD does.
    MSUF.Require("MSUF_ArenaMatch_SyncPrepDisplay", CALLER)()
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 and type(a3.RefreshEditPreview) == "function" then
        a3.RefreshEditPreview()
    elseif a3 and type(a3.RefreshAll) == "function" then
        a3.RefreshAll()
    end
end

--- After combat: restore the runtime. When combat itself closed Edit Mode, say
--- so once, on the PLAYER_REGEN_ENABLED the pending restore already listens for.
local function RestoreAfterCombatExit()
    local closedByCombat = pendingCombatExitApply == "combat"
    pendingCombatExitApply = false
    HardHideEditModePreviews()
    ApplyAllSettingsSafe()
    RestoreRuntimeAfterEditModeExit()
    if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end
    if not closedByCombat then return end
    local message = "Edit Mode was closed by combat."
    local text = "|cffffd700MSUF:|r " .. ((MSUF.Translate or tostring)(message) or message)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then
        UIErrorsFrame:AddMessage(text, 1, 0.82, 0.1)
    else
        print(text)
    end
end

local function RestoreDB()
    if type(_snapshot) ~= "table" then return false end
    local db = MSUF_DB
    if not db then
        return false
    end
    if not IsCurrentProfile(_snapshotProfile) then
        _snapshot, _snapshotProfile = nil, nil
        return false
    end
    RestoreSnapshotTable(db, _snapshot)
    _snapshot, _snapshotProfile = nil, nil
    return true
end

--- A focused popup box applies its text on OnEditFocusLost, which the client
--- also fires when the popup hides. Cancel All and the combat exit drop that
--- half-typed text before anything else (EditPopupUI Quick.DiscardFocusedEdits).
local function DiscardFocusedPopupEdits()
    local quick = EM2.QuickPopup
    if quick and quick.DiscardFocusedEdits then quick.DiscardFocusedEdits() end
end

local function ExternalEditModeAPI()
    local api = MSUF.EditModeAPI
    return type(api) == "table" and api or nil
end

-- External entry notifications wait until profile and owner snapshots are
-- ready. Without Options the local copy precedes every third-party callback.
local function StartEditSession(requestedProvider)
    local history = SharedHistoryService()
    local hasHistory = history and type(history.StartHistorySession) == "function"
    _snapshot, _snapshotProfile = nil, nil
    if not hasHistory then SnapshotDB() end
    local providers = EM2.ExternalProviders
    if providers and providers.RetryActivations then providers.RetryActivations() end
    local api = requestedProvider == "msuf" and ExternalEditModeAPI()
    if api and type(api._BeginSession) == "function" then api._BeginSession(true) end
    local historyStarted = hasHistory and history.StartHistorySession("edit_mode") == true
    if hasHistory and not historyStarted then SnapshotDB() end
    if api then api._NotifySessionStarted() end
end

--- ENTER Edit Mode
function State.Enter(key, opts)
    if IsConfigCombatLocked() then
        ShowConfigCombatLockMessage()
        return false
    end

    local requestedProvider = type(opts) == "table" and opts.provider or "msuf"
    if requestedProvider ~= "ellesmere" then requestedProvider = "msuf" end

    if active then
        if provider ~= requestedProvider then return false end
        --- Already active: just switch unit
        if key then
            if EM2.Popups and EM2.Popups.CloseAll then EM2.Popups.CloseAll() end
            State.SetUnitKey(key)
            EM2.OnUnitChanged(key)
            PublishState()
        end
        return true
    end
    if not EnsureDB() then return end

    -- Reconcile gameplay anchors against the current profile before the previews show.
    RestoreGameplayAnchors()
    StartEditSession(requestedProvider)

    active  = true
    --- The flag is up from here, the listeners hear it with the deferred work
    --- below. Forget what they heard last, so an exit in between still reaches them.
    lastNotified = nil
    unitKey = key or "player"
    provider = requestedProvider
    externalPreviewSuspended = false
    local ownsNativeShell = provider == "msuf"
    SyncLegacy()
    if ownsNativeShell then PlayLogoIntro() end
    if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end

    --- Arrow key nudge
    if ownsNativeShell then MSUF.Require("MSUF_EnableArrowKeyNudge", CALLER)(true) end

    --- Preview must be active before the apply pipeline queues its boss sync.
    SetUnitPageOn()

    --- Start ticker (zero overhead when stopped)
    if ownsNativeShell and EM2.Ticker and EM2.Ticker.Start then EM2.Ticker.Start() end

    --- Show grid + HUD + focus synchronously for instant visual feedback.
    if ownsNativeShell then
        if EM2.Grid   and EM2.Grid.Show   then EM2.Grid.Show()   end
        -- The HUD marks the focused frame when it shows.
        if EM2.Focus  and EM2.Focus.Show  then EM2.Focus.Show(unitKey) end
        if EM2.HUD    and EM2.HUD.Show    then EM2.HUD.Show()    end
    end

    local function EntryPreviewReady()
        return active and not externalPreviewSuspended and not IsConfigCombatLocked()
    end

    --- Let the logo and shell paint before the heavier preview/listener work.
    State.After("EditMode.Enter", ENTER_DEFER_DELAY, function()
        if not EntryPreviewReady() then return end

        --- (Auras3 is refreshed inside MSUF_SyncAllUnitPreviews below; calling it
        --- here too just doubled the work on the entry frame and spiked the click.)

        --- Entering edit mode changes no actual settings - it only flips preview
        --- and visibility flags. A full ApplyAllSettings (re-apply every element on
        --- every frame) was the dominant entry CPU spike. We only need frames that
        --- are normally hidden (e.g. target with no target) to appear, which is a
        --- visibility-driver refresh - far cheaper. The heavier per-frame preview
        --- pass runs deferred via MSUF_SyncAllUnitPreviews on the next frame.
        --- Flip preview-all forcing before the visibility-driver refresh so
        --- LoadConditions sees ForcedUnits == true on the first pass (letting
        --- SyncAllUnitPreviewsAsync skip its duplicate visibility pass).
        SetAllOn()
        MSUF.Require("MSUF_RefreshAllUnitVisibilityDrivers", CALLER)(true)

        local function SyncUnitPreviewsAfterEnter()
            if not EntryPreviewReady() then return end
            MSUF.Require("MSUF_SyncAllUnitPreviewsAsync", CALLER)({ skipVisibility = true, fromEnter = true })
        end

        local function ReforceUnitPreviewsAfterEnter()
            if not EntryPreviewReady() then return end
            MSUF.Require("MSUF_EM2_ReforcePreviewFrames", CALLER)()
            if ownsNativeShell then Util.SyncMovers() end
        end

        --- Preview: defer the (heavy) preview sync to the next frame so the click
        --- that opens edit mode stays responsive. Later settle passes only re-force
        --- preview frames and mover bounds; repeating the full sync reruns Auras3,
        --- castbar previews, visibility drivers, and boss preview work.
        State.After("EditMode.EnterSync", 0, SyncUnitPreviewsAfterEnter)
        State.After("EditMode.EnterReforce", 0.1, ReforceUnitPreviewsAfterEnter)
        State.After("EditMode.EnterReforceLate", 0.25, ReforceUnitPreviewsAfterEnter)

        --- Notify listeners (Auras3 previews etc.)
        NotifyListeners()

        --- Movers can create a frame per registered element on first entry; defer
        --- that to the next frame so it doesn't pile onto the entry spike. Guard
        --- against an immediate exit before the timer fires.
        State.After("EditMode.EnterMovers", 0, function()
            if not EntryPreviewReady() then return end
            if ownsNativeShell and EM2.Movers and EM2.Movers.Show then EM2.Movers.Show() end
        end)
    end)
    PublishState()
    return true
end

--- EXIT Edit Mode
function State.Exit(source)
    if not active then return end
    -- A second close (including a direct API close) must not turn an already
    -- accepted discard into a save while the alternate shell waits for regen.
    if pendingExternalDiscard and source ~= "profile" then return end
    local exitingProvider = provider
    --- PLAYER_REGEN_DISABLED is delivered before InCombatLockdown() turns
    --- true, so a combat exit takes the combat path on the source alone; the
    --- restore below would otherwise run protected work at the combat edge.
    local combatLocked = source == "combat" or ((InCombatLockdown and InCombatLockdown()) and true or false)

    --- Combat start cannot apply a half-typed popup value (protected writes)
    --- and the history closes below, so the text is dropped.
    if combatLocked then DiscardFocusedPopupEdits() end

    --- Stop ticker FIRST (zero overhead from this point). A drag that is still
    --- held keeps its position: the ticker commits an external element's
    --- previewed position while the session is open (on a combat exit this is
    --- still inside PLAYER_REGEN_DISABLED, before lockdown).
    if EM2.Ticker and EM2.Ticker.Stop then EM2.Ticker.Stop(true) end

    --- Combat may interrupt an active drag or a debounced nudge. Cancel its
    --- timers before hiding widgets can fire OnHide commits. The shared
    --- history service retains the before-state and finalizes it only after
    --- combat, without taking a DB snapshot here.
    if combatLocked and EM2.Undo and EM2.Undo.CancelChange then EM2.Undo.CancelChange(true) end

    --- Hide movers + HUD + grid + snap guides first (visual instant response, zero combat OnUpdate)
    if EM2.Snap   and EM2.Snap.HideGuides then EM2.Snap.HideGuides(true) end
    if EM2.Movers and EM2.Movers.Hide then EM2.Movers.Hide() end
    if EM2.HUD    and EM2.HUD.Hide    then EM2.HUD.Hide()    end
    if EM2.Grid   and EM2.Grid.Hide   then EM2.Grid.Hide()   end
    if EM2.Focus  and EM2.Focus.Hide   then EM2.Focus.Hide()  end

    --- Close all popups
    if EM2.Popups and EM2.Popups.CloseAll then
        EM2.Popups.CloseAll()
    end

    --- Flip state
    active  = false
    unitKey = nil
    provider = nil
    externalPreviewSuspended, pendingExternalDiscard = false, false
    --- Only Cancel All of an active session reads the profile copy taken at
    --- Enter; a saved session would otherwise hold it until the next Enter.
    _snapshot, _snapshotProfile = nil, nil
    SetBossOff()
    SetArenaOff()
    SetAllOff()
    SyncLegacy()
    StopLogoIntro()

    --- Arrow keys off
    MSUF.Require("MSUF_EnableArrowKeyNudge", CALLER)(false)

    --- Preview state must be cleared exactly once. In combat, protected frames
    --- cannot be safely re-shown/re-anchored, so defer the full restore until
    --- PLAYER_REGEN_ENABLED.
    HardHideEditModePreviews()
    if combatLocked then pendingCombatExitApply = source == "combat" and "combat" or true end
    CancelSessionTimers()

    --- Notify listeners
    NotifyListeners()
    local history = SharedHistoryService()
    if history and type(history.EndHistorySession) == "function" then
        history.EndHistorySession("edit_mode")
    end
    if exitingProvider == "msuf" then
        local api = ExternalEditModeAPI()
        if api and type(api._EndSession) == "function" then api._EndSession("save") end
    end
    if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end
    PublishState()
    --- The runtime restore runs in this call, after the listeners as before.
    --- A listener that opened a new session owns the runtime from then on.
    if combatLocked or active then return end
    ApplyAllSettingsSafe()
    if not active then RestoreRuntimeAfterEditModeExit() end
end

--- Profile boundary (MSUF.ProfileRuntime.BeforeMutation): profile storage is
--- about to switch, reset, rename, delete or import into the active profile.
--- The session ends against the profile it edited, and pending undo work is
--- dropped first so no deferred commit lands in the next profile.
function State.ExitForProfileChange()
    if not active then return false end
    if EM2.Undo and EM2.Undo.CancelChange then EM2.Undo.CancelChange() end
    State.Exit("profile")
    return true
end

--- CANCEL ALL - restore DB to pre-edit-mode state, then exit
function State.CancelAll()
    if not active then return end
    if IsConfigCombatLocked() then
        if provider ~= "ellesmere" then return false end
        -- The alternate shell has already closed. Use its existing suspended
        -- session and regeneration event to finish the discard after combat.
        pendingExternalDiscard = true
        State.SuspendExternalPreview()
        return true
    end
    pendingExternalDiscard = false
    local exitingProvider = provider

    --- Drop half-typed popup text before the restore: closing the popups
    --- afterwards would commit it on top of the restored profile.
    DiscardFocusedPopupEdits()

    --- Stop ticker FIRST so no OnUpdate can write offsets after restore.
    if EM2.Ticker and EM2.Ticker.Stop then EM2.Ticker.Stop() end

    if EM2.Undo and EM2.Undo.CancelChange then EM2.Undo.CancelChange() end

    local history = SharedHistoryService()
    local api = exitingProvider == "msuf" and ExternalEditModeAPI()
    local discardExternal = api and type(api._EndSession) == "function"
    local restored, discarded
    if history and type(history.CancelHistorySurface) == "function" then
        restored, discarded = history.CancelHistorySurface("edit_mode", true, discardExternal)
    end
    if restored then
        _snapshot = nil
    else
        --- Menu2 history can be unavailable during an early load failure. Keep
        --- the complete local profile snapshot as a fail-safe Cancel All path.
        restored = RestoreDB()
    end
    if not restored then
        -- A rejected profile transaction has rolled back. Keep the editor
        -- and its opening point available so the user can retry or save.
        if exitingProvider == "ellesmere" then
            -- An external shell cannot retry after closing. Keep the steps
            -- available to the menu and release the external session.
            State.Exit("discard-failed")
        elseif EM2.Ticker and EM2.Ticker.Start then
            EM2.Ticker.Start()
        end
        return false
    end

    --- Teardown UI
    if EM2.Snap   and EM2.Snap.HideGuides then EM2.Snap.HideGuides(true) end
    if EM2.Movers and EM2.Movers.Hide then EM2.Movers.Hide() end
    if EM2.HUD    and EM2.HUD.Hide    then EM2.HUD.Hide()    end
    if EM2.Grid   and EM2.Grid.Hide   then EM2.Grid.Hide()   end
    if EM2.Focus  and EM2.Focus.Hide   then EM2.Focus.Hide()  end
    if EM2.Popups and EM2.Popups.CloseAll then EM2.Popups.CloseAll() end

    active  = false
    unitKey = nil
    provider = nil
    externalPreviewSuspended = false
    SetBossOff()
    SetArenaOff()
    SetAllOff()
    SetUnitPageOff()
    SyncLegacy()
    StopLogoIntro()

    MSUF.Require("MSUF_EnableArrowKeyNudge", CALLER)(false)
    CancelSessionTimers()

    --- Apply synchronously - the async path can silently drop when a
    --- pending commit is already scheduled.
    ApplyAllSettingsSafe()

    --- Belt-and-suspenders: force SetPoint on every unit frame with
    --- the restored offsetX/Y from the DB.
    MSUF.Require("MSUF_ForceReanchorAllUnitFrames_Once", CALLER)()
    -- Cancel replaces the top-level config tables. Force the dedicated
    -- Priority Frames owner to reacquire gf_priority and restore its secure
    -- header/anchor immediately, just like unit frames above.
    ApplyGroupSettingsForKeySafe("priority")

    HardHideEditModePreviews()
    RestoreRuntimeAfterEditModeExit()

    NotifyListeners()
    if history and type(history.EndHistorySession) == "function" then
        history.EndHistorySession("edit_mode")
    end
    if discardExternal then api._EndSession("discard", discarded) end
    if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end
    PublishState()
end

--- EllesmereUI owns the unlock shell but keeps MSUF's preview transaction open.
--- Its combat behavior suspends instead of closing Unlock Mode, so these two
--- cold-path hooks hide and restore only preview visuals without committing or
--- discarding the MSUF database snapshot.
function State.SuspendExternalPreview()
    if not active or provider ~= "ellesmere" or externalPreviewSuspended then return false end
    -- As at the combat exit: drop typed text, and no keyboard-enabled popup stays open in combat.
    DiscardFocusedPopupEdits()
    if EM2.Ticker and EM2.Ticker.Stop then EM2.Ticker.Stop() end
    if EM2.Popups and EM2.Popups.CloseAll then EM2.Popups.CloseAll() end
    local suspendBridge = MSUF.Optional("MSUF_EllesmereEditMode_SuspendPreview")
    if type(suspendBridge) == "function" then
        suspendBridge()
    else
        -- The EllesmereUI bridge loads on the Mainline TOC only.
        local clearMoveState = MSUF.Optional("MSUF_EllesmereEditMode_ClearMoveState")
        if clearMoveState then clearMoveState() end
    end
    externalPreviewSuspended = true
    SyncLegacy()
    NotifyListeners()
    HardHideEditModePreviews()
    if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end
    PublishState()
    return true
end

function State.ResumeExternalPreview()
    if not active or provider ~= "ellesmere" or not externalPreviewSuspended then return false end
    if IsConfigCombatLocked() then return false end
    RestoreGameplayAnchors()
    externalPreviewSuspended = false
    SyncLegacy()
    SetUnitPageOn()
    MSUF.Require("MSUF_RefreshAllUnitVisibilityDrivers", CALLER)(true)
    MSUF.Require("MSUF_SyncAllUnitPreviewsAsync", CALLER)()
    NotifyListeners()
    local resumeBridge = MSUF.Optional("MSUF_EllesmereEditMode_ResumePreview")
    if type(resumeBridge) == "function" then resumeBridge() end
    if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end
    PublishState()
    return true
end

--- Combat guard: native Edit Mode exits; EllesmereUI sessions suspend and resume.
--- Events are registered only for the active edit session or a pending restore,
--- so normal combat has no Edit Mode shell event overhead.
function State.EnsureCombatListener()
    if combatFrame then return end
    combatFrame = CreateFrame("Frame")
    combatFrame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" and active then
            -- The configuration lock with the event marks the combat edge
            -- (Kernel Util.InCombat): the lockdown starts after this dispatch,
            -- and the exit below commits history through that lock, which
            -- must already refuse.
            IsConfigCombatLocked(event)
            if provider == "ellesmere" then
                State.SuspendExternalPreview()
            else
                State.Exit("combat")
            end
        elseif event == "PLAYER_REGEN_ENABLED" and pendingCombatExitApply then
            RestoreAfterCombatExit()
        elseif event == "PLAYER_REGEN_ENABLED" and active
            and provider == "ellesmere" and externalPreviewSuspended then
            if pendingExternalDiscard then
                IsConfigCombatLocked(event)
                State.CancelAll()
            else
                -- EllesmereUI restores its own Unlock Mode movers after 0.5s.
                State.After("EditMode.ExternalResume", 0.55, State.ResumeExternalPreview)
            end
        end
        if State.UpdateCombatListenerRegistration then State.UpdateCombatListenerRegistration() end
    end)
end

function State.UpdateCombatListenerRegistration()
    local wantedMode
    if active and provider == "ellesmere" then
        wantedMode = externalPreviewSuspended and "external-regen" or "external"
    elseif active then
        wantedMode = "active"
    elseif pendingCombatExitApply then
        wantedMode = "regen"
    end
    if combatEventMode == wantedMode then return end
    State.EnsureCombatListener()
    if combatFrame and combatEventMode then
        combatFrame:UnregisterEvent("PLAYER_REGEN_DISABLED")
        combatFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    end
    combatEventMode = wantedMode
    if wantedMode == "active" then
        combatFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
        combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif wantedMode == "external" then
        combatFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    elseif wantedMode == "regen" or wantedMode == "external-regen" then
        combatFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

--- Stub: called when unit selection changes while already active
function EM2.OnUnitChanged(key)
    if EM2.HUD    and EM2.HUD.RefreshUnitSelector then EM2.HUD.RefreshUnitSelector() end
    if EM2.Movers and EM2.Movers.RefreshSelection then EM2.Movers.RefreshSelection(key) end
    if EM2.Focus  and EM2.Focus.SetSelection then EM2.Focus.SetSelection(key, nil, nil, { source = "state", syncState = false }) end
end

-- Legacy entry names and the namespace funnel share the same lifecycle.
State.Open = State.Enter
State.Close = State.Exit
