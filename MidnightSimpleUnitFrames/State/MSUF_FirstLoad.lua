--- MidnightSimpleUnitFrames 6.0 first-load lifecycle.
---
--- This file loads before any code that normalizes the SavedVariables and settles
--- on the addon's ADDON_LOADED, the first moment they exist. Raw SavedVariable
--- presence is the only reliable way to distinguish a clean install from an
--- upgrade without touching the active profile.

local addonName, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or _G.MSUF or {}
_G.MSUF = _G.MSUF or MSUF

local _G = _G
local type, tostring, pairs = type, tostring, pairs
local time = time

local REVISION = 1
local CURRENT_PROFILE_SCHEMA = 600
local ProfilePolicy = MSUF.ProfilePolicy or {}
MSUF.ProfilePolicy = ProfilePolicy
ProfilePolicy.CurrentSchema = CURRENT_PROFILE_SCHEMA

function ProfilePolicy.AcceptsProfile(profile)
    return type(profile) == "table"
        and tonumber(profile._msufProfileSchema) == CURRENT_PROFILE_SCHEMA
end

local function HasCurrentSnapshotData(snapshot)
    return type(snapshot) == "table"
        and tonumber(snapshot.schema) == CURRENT_PROFILE_SCHEMA
        and type(snapshot.kind) == "string"
        and type(snapshot.payload) == "table"
end

function ProfilePolicy.AcceptsSnapshot(snapshot)
    return HasCurrentSnapshotData(snapshot)
        and snapshot.addon == "MSUF"
        and tonumber(snapshot.fmt) == 2
end

local function HasBetaProfileData(profile)
    if type(profile) ~= "table" or type(profile.general) ~= "table"
        or next(profile.general) == nil then return false end
    -- Genuine beta full profiles have real frame owners and geometry. Empty
    -- wrappers or arbitrary decoded tables are not migration candidates.
    for _, key in ipairs({ "player", "target" }) do
        local owner = profile[key]
        if type(owner) ~= "table" or type(owner.width) ~= "number" or owner.width <= 0
            or type(owner.height) ~= "number" or owner.height <= 0 then return false end
    end
    return true
end

function ProfilePolicy.SelectSupportedDecodedProfile(decoded)
    if ProfilePolicy.AcceptsProfile(decoded) or ProfilePolicy.AcceptsSnapshot(decoded) then
        return decoded
    end
    -- Wago's portable schema-1 envelope was introduced during the 6.x line.
    -- Prefer its lossless schema-600 snapshot when present, while retaining
    -- portable-only 6.x exports. An invalid embedded snapshot fails closed.
    if type(decoded) == "table"
        and decoded.addon == "MSUF"
        and tonumber(decoded.fmt) == 2
        and tonumber(decoded.schema) == 1
        and type(decoded.kind) == "string"
        and type(decoded.payload) == "table" then
        local full = decoded.msuf6
        if full == nil then return decoded end
        if HasCurrentSnapshotData(full) or (type(full) == "table" and tonumber(full.schema) == 1
            and full.kind == "all" and HasBetaProfileData(full.payload)) then
            return {
                addon = "MSUF",
                fmt = 2,
                schema = full.schema,
                kind = full.kind,
                profile = type(full.profile) == "string" and full.profile or decoded.profile,
                payload = full.payload,
            }
        end
    end
    return nil
end
local VALID_STATUS = {
    pending = true,
    active = true,
    later = true,
    completed = true,
    dismissed = true,
}
local TERMINAL_STATUS = {
    completed = true,
    dismissed = true,
}

-- The client loads SavedVariables after every Lua file of the addon ran and
-- right before it fires ADDON_LOADED for the addon, so MSUF_DB and
-- MSUF_GlobalDB are nil here even on an upgrade. The install evidence, the
-- pre-6 archive and the lifecycle state settle on ADDON_LOADED, before any
-- PLAYER_LOGIN work creates or normalizes a profile. MSUF 5.71 and older use
-- the same MSUF_DB/MSUF_GlobalDB names as 6.0, so their untouched shape is the
-- authoritative upgrade/profile signal.
--
-- Until then the early State files share one MSUF_GlobalDB root. A clean
-- install keeps it; on an upgrade the client replaces it with the saved one.
local globalDB = rawget(_G, "MSUF_GlobalDB")
-- What already existed when this file ran. In game that is nothing; a test
-- harness that seeds the SavedVariables first counts as saved data.
local preloadGlobalDB, preloadProfileDB = globalDB, rawget(_G, "MSUF_DB")
local placeholderGlobalDB
if type(globalDB) ~= "table" then
    globalDB = {}
    placeholderGlobalDB = globalDB
    _G.MSUF_GlobalDB = globalDB
end
if type(globalDB.global) ~= "table" then
    globalDB.global = {}
end

local rawProfileDB, rawGlobalDB, hadSavedState
-- MSUF_DB as State/MSUF_Defaults.lua created it while the addon loaded (a
-- file read a setting before the SavedVariables existed). On a clean install
-- the client leaves it in place, so it is no evidence of saved data.
local sessionProfileDB

local function TableHasEntries(value)
    return type(value) == "table" and next(value) ~= nil
end

local function FirstProfile(profiles)
    if type(profiles) ~= "table" then return nil end
    for _, profile in pairs(profiles) do
        if type(profile) == "table" then return profile end
    end
end

local function DetectInstallEvidence()
    local profiles = type(rawGlobalDB) == "table" and rawGlobalDB.profiles or nil
    --- Character bindings live in MSUF_GlobalDB.char (State/MSUF_Profiles.lua).
    local chars = type(rawGlobalDB) == "table" and rawGlobalDB.char or nil
    local profile = TableHasEntries(rawProfileDB) and rawProfileDB or FirstProfile(profiles)
    local schema = tonumber(type(profile) == "table" and profile._msufProfileSchema)
    local hasProfile = type(profile) == "table"
    -- Saved profiles without the safety copy every 7.0 login takes: the first
    -- 7.0 login of an account that used an older MSUF. Read before the rollback
    -- session captures that copy.
    local pre70Account = (TableHasEntries(profiles) or TableHasEntries(rawProfileDB))
        and not (type(rawGlobalDB) == "table" and rawGlobalDB._pre70ProfileBackup ~= nil)
    local reason
    if TableHasEntries(profiles) then
        reason = schema and "saved_profiles_schema" or "legacy_saved_profiles"
    elseif TableHasEntries(rawProfileDB) then
        reason = schema and "saved_profile_schema" or "legacy_saved_profile"
    elseif TableHasEntries(chars) then
        reason = "saved_profile_bindings"
    elseif hadSavedState then
        reason = "saved_variables_present"
    else
        reason = "no_saved_variables"
    end
    return {
        reason = reason,
        hadSavedState = hadSavedState,
        hasProfile = hasProfile,
        profileSchema = schema,
        legacyProfile = hasProfile and (schema == nil or schema < CURRENT_PROFILE_SCHEMA) or false,
        rawDB = rawProfileDB ~= nil,
        rawProfiles = TableHasEntries(profiles),
        pre70Account = pre70Account,
    }
end

local installEvidence, state
ProfilePolicy.ArchivedThisLoad = 0
local settled, savedVariablesLoaded = false, false

-- Before ADDON_LOADED the menu can ask for profiles while the temporary
-- settings table is still bound. It is never a legacy SavedVariable.
function ProfilePolicy.IsSessionProfileDB(profile)
    return profile == sessionProfileDB
end
function ProfilePolicy.NoteSessionProfileDB(profile)
    if not savedVariablesLoaded then sessionProfileDB = profile end
end

-- Schema 600 is the profile contract for every MSUF 6.x release. Archive old
-- or unversioned profiles before Defaults/Profiles can normalize them.
local function EnsurePre6Archive()
    if type(globalDB.ignoredPre6Profiles) ~= "table" then
        globalDB.ignoredPre6Profiles = {}
    end
    return globalDB.ignoredPre6Profiles
end

local function StoreArchivedProfile(name, profile)
    local archive = EnsurePre6Archive()
    local key, suffix = name, 1
    while archive[key] ~= nil and archive[key] ~= profile do
        suffix = suffix + 1
        key = name .. " (" .. suffix .. ")"
    end
    archive[key] = profile
end

local function ArchivePre6Profiles()
    local retiredNames
    local archivedCount = 0
    if type(globalDB.profiles) == "table" then
        for name, profile in pairs(globalDB.profiles) do
            if not ProfilePolicy.AcceptsProfile(profile) then
                StoreArchivedProfile(name, profile)
                globalDB.profiles[name] = nil
                retiredNames = retiredNames or {}
                retiredNames[name] = true
                archivedCount = archivedCount + 1
            end
        end
    end
    if rawProfileDB ~= nil and not ProfilePolicy.AcceptsProfile(rawProfileDB) then
        StoreArchivedProfile("__standalone", rawProfileDB)
        _G.MSUF_DB = nil
        archivedCount = archivedCount + 1
    end
    if retiredNames then
        if type(globalDB.char) == "table" then
            for _, binding in pairs(globalDB.char) do
                if type(binding) == "table" then
                    if retiredNames[binding.activeProfile] then binding.activeProfile = nil end
                    if type(binding.specProfileMap) == "table" then
                        for specID, profileName in pairs(binding.specProfileMap) do
                            if retiredNames[profileName] then binding.specProfileMap[specID] = nil end
                        end
                    end
                end
            end
        end
        if retiredNames[globalDB.global.defaultProfileForNewChars] then
            globalDB.global.defaultProfileForNewChars = nil
        end
        -- An archived profile is no sync member any more; a stale name would
        -- later claim a module a new profile of that name joins.
        local syncGroups = globalDB.global.profileSyncGroups
        if type(syncGroups) == "table" then
            for _, group in pairs(syncGroups) do
                if type(group) == "table" and type(group.members) == "table" then
                    for name in pairs(retiredNames) do group.members[name] = nil end
                end
            end
        end
    end
    ProfilePolicy.ArchivedThisLoad = archivedCount
end

local function Now()
    return type(time) == "function" and time() or 0
end

--- One shared accessor, MSUF.GetAddonVersion from Game/Shared/Initialize.lua:
--- the version is resolved once from the TOC this client loaded, so no consumer
--- asks a TOC again.
local function AddonVersion()
    local getVersion = MSUF.GetAddonVersion
    local version = type(getVersion) == "function" and getVersion() or nil
    if type(version) == "string" and version ~= "" then return version end
    return "6.0"
end

local function SettleLifecycleState()
    state = globalDB.global.firstLoad6
    if type(state) ~= "table" or state.revision ~= REVISION then
        state = {
            schema = 1,
            revision = REVISION,
            installKind = hadSavedState and "upgrade" or "fresh",
            status = "pending",
            step = "welcome",
            firstSeenVersion = AddonVersion(),
            firstSeenAt = Now(),
            installReason = installEvidence.reason,
            existingProfileDetected = installEvidence.hasProfile,
            legacyProfileDetected = installEvidence.legacyProfile,
            detectedProfileSchema = installEvidence.profileSchema,
        }
        globalDB.global.firstLoad6 = state
    else
        state.schema = 1
        state.installKind = state.installKind == "fresh" and "fresh" or "upgrade"
        if not VALID_STATUS[state.status] then
            state.status = "pending"
        end
        -- A stale beta/debug lifecycle must not overrule untouched 5.71-or-older
        -- profile data. Current 6.0 profiles carry schema 600, so this correction
        -- is narrow and cannot turn a real new 6.0 default profile into an upgrade.
        if state.status == "pending" and state.installKind == "fresh" and installEvidence.legacyProfile then
            state.installKind = "upgrade"
            state.installReason = "reclassified_" .. tostring(installEvidence.reason)
            state.existingProfileDetected = true
            state.legacyProfileDetected = true
            state.detectedProfileSchema = installEvidence.profileSchema
        end
        if type(state.step) ~= "string" or state.step == "" then
            state.step = "welcome"
        end
        if type(state.firstSeenVersion) ~= "string" or state.firstSeenVersion == "" then
            state.firstSeenVersion = AddonVersion()
        end
        if type(state.installReason) ~= "string" or state.installReason == "" then
            state.installReason = state.installKind == "upgrade" and installEvidence.reason or "persisted_fresh_install"
        end
        if state.existingProfileDetected == nil and state.installKind == "upgrade" then
            state.existingProfileDetected = installEvidence.hasProfile
        end
        if state.legacyProfileDetected == nil and state.installKind == "upgrade" then
            state.legacyProfileDetected = installEvidence.legacyProfile
        end
        if state.detectedProfileSchema == nil and state.installKind == "upgrade" then
            state.detectedProfileSchema = installEvidence.profileSchema
        end
    end
end

-- One profile check per account that brings pre-7.0 profiles. Accounts without
-- them record a baseline and never see it. The record survives the profile
-- pool; only an answer in the prompt retires it.
local function SettleProfileCheck()
    local record = globalDB.global.profileCheck70
    if type(record) == "table" and type(record.status) == "string" then return end
    globalDB.global.profileCheck70 = { status = installEvidence.pre70Account and "pending" or "baseline" }
end

-- Settles on the addon's ADDON_LOADED in game (loadedNow). A caller that asks
-- for the lifecycle before that event (a harness without it) gets a lifecycle
-- from what existed when this file ran; the event, when it comes, settles again
-- from the SavedVariables.
local function SettleSavedVariables(loadedNow)
    if loadedNow then
        if savedVariablesLoaded then return end
        savedVariablesLoaded = true
        rawProfileDB = rawget(_G, "MSUF_DB")
        rawGlobalDB = rawget(_G, "MSUF_GlobalDB")
        -- Still the load-time tables: the client found nothing to load.
        if rawProfileDB == sessionProfileDB then rawProfileDB = nil end
        if rawGlobalDB == placeholderGlobalDB then rawGlobalDB = nil end
        sessionProfileDB = nil
    else
        if settled then return end
        rawProfileDB, rawGlobalDB = preloadProfileDB, preloadGlobalDB
    end
    settled = true
    hadSavedState = rawProfileDB ~= nil or rawGlobalDB ~= nil
    installEvidence = DetectInstallEvidence()
    local live = rawget(_G, "MSUF_GlobalDB")
    if type(live) ~= "table" then
        live = globalDB
        _G.MSUF_GlobalDB = live
    end
    globalDB = live
    if type(globalDB.global) ~= "table" then
        globalDB.global = {}
    end
    if loadedNow then MSUF.DefaultsSchema.BeginRollbackSession(globalDB, rawProfileDB) end
    ArchivePre6Profiles()
    SettleLifecycleState()
    SettleProfileCheck()
    -- Decide before setup creates profiles. A fresh install must stay exempt
    -- even when the first menu open is on a later login or another character.
    if globalDB.global.menuStyle8 == nil then
        globalDB.global.menuStyle8 = hadSavedState and "pending" or "fresh"
    end
end

local FirstLoad = MSUF.FirstLoad6 or {}
MSUF.FirstLoad6 = FirstLoad
function FirstLoad:SetStateChangedCallback(callback)
    self.stateChangedCallback = callback
end
function FirstLoad.SettleSavedVariables(loadedNow)
    SettleSavedVariables(loadedNow)
    -- The legacy value remains private install/migration evidence. Consumers
    -- get no runtime alias until Kernel's explicit bind phase publishes it.
    if loadedNow then MSUF_DB = nil end
end
function FirstLoad.GetLegacyProfileDB()
    return ProfilePolicy.AcceptsProfile(rawProfileDB) and rawProfileDB or nil
end

-- A full reset can be followed by a menu read which creates a different
-- root. The private legacy profile belongs only to the original account.
function FirstLoad.UnboundProfileForLogout()
    local original = type(rawGlobalDB) == "table" and rawGlobalDB or placeholderGlobalDB
    if original and original == MSUF_GlobalDB then return FirstLoad.GetLegacyProfileDB() end
end

-- A profile or setting can be added between ADDON_LOADED and PLAYER_LOGIN.
-- Only the two records created above belong to initial detection.
function FirstLoad.ProtectSettingsAddedBeforeLogin()
    local root = placeholderGlobalDB
    if hadSavedState or not root or root ~= MSUF_GlobalDB then return end
    if type(root.global) ~= "table" then placeholderGlobalDB = nil return end
    for key in pairs(root) do
        if key ~= "global" then placeholderGlobalDB = nil return end
    end
    for key in pairs(root.global) do
        if key ~= "firstLoad6" and key ~= "profileCheck70" then placeholderGlobalDB = nil return end
    end
end

function FirstLoad.AbortFirstBinding()
    -- Release the failed attempt now. A profile explicitly created later
    -- owns its own root and must survive logout.
    if hadSavedState == false and MSUF_GlobalDB == placeholderGlobalDB then
        _G.MSUF_GlobalDB = nil
    end
end

-- Session-only guard on top of the persisted status. It keeps the scene hidden
-- for the rest of this session even if the persisted status is restored to
-- "pending" (for example by undo of a first-load action).
FirstLoad.deferredThisSession = false

-- Some profile/bootstrap paths can repair or replace the SavedVariables root
-- after this early module has loaded. Always follow the currently exported
-- root before reading or mutating onboarding state, otherwise the menu can
-- render a stale `pending` table even though the saved state is completed.
function FirstLoad.ResolveLiveGlobalDB(fallback)
    local liveDB = MSUF_GlobalDB
    -- Only a full reset takes the root away. The old one stays private: published, it would save the deleted profiles again.
    if type(liveDB) ~= "table" then return fallback, false end
    if type(liveDB.global) ~= "table" then liveDB.global = {} end
    return liveDB, true
end

-- First 7.0 login of an existing account: a warning that names the profile
-- this character uses and opens Profiles on request. Both buttons answer it;
-- closing the game without an answer shows it again on the next login.
-- Nothing is registered when the account has no pending check.
local PROFILE_CHECK_KEY = "MSUF_PROFILE_CHECK_70"
local function ProfileCheckRecord()
    local liveDB = FirstLoad.ResolveLiveGlobalDB(globalDB)
    local record = liveDB.global.profileCheck70
    return type(record) == "table" and record or nil, liveDB
end

local function AnswerProfileCheck(result)
    local record = ProfileCheckRecord()
    if not record then return end
    record.status, record.result, record.answeredAt = "done", result, Now()
end

local function ProfileCheckText(liveDB)
    local Tr = MSUF.Translate
    local active = MSUF_ActiveProfile
    if type(active) ~= "string" or active == "" then active = "Default" end
    local text = "|cffff4040" .. Tr("MSUF 7.0: Please check your profile") .. "|r\n\n"
        .. string.format(Tr("This character uses the profile %s."), "|cff38c7f0" .. active:gsub("|", "||") .. "|r")
        .. "\n\n" .. Tr("If your frames do not look like before, open Profiles and select your profile there. All your previous profiles are still listed.")
    if type(liveDB._pre70ProfileBackup) == "table" then
        text = text .. "\n\n" .. Tr("MSUF also kept a full copy of your pre-7.0 profiles: /msuf restorebackup")
    end
    return text
end

local function FinishOpeningProfiles()
    local menu = MSUF.MSUF2
    if menu.activeKey ~= "profiles" or not menu.frame or not menu.frame:IsShown() then return end
    local entry = menu.cache.profiles
    if not (entry and entry.wrapper:IsShown() and MSUF.UI.IsPromptShown(PROFILE_CHECK_KEY)) then return end
    AnswerProfileCheck("opened")
    MSUF.UI.HidePrompt(PROFILE_CHECK_KEY)
end

local function OpenProfilesPage()
    MSUF.OpenOptionsFromLauncher("profiles", FinishOpeningProfiles)
end

-- force (true only) shows it again for testing: /run MSUF.FirstLoad6.ShowProfileCheck(true)
local function ShowProfileCheck(force)
    local record, liveDB = ProfileCheckRecord()
    if force ~= true and not (record and record.status == "pending") then return false end
    if MSUF.Util.InCombat() then
        MSUF.EventBus:Register("PLAYER_REGEN_ENABLED", PROFILE_CHECK_KEY, ShowProfileCheck, nil, true)
        return false
    end
    local Tr = MSUF.Translate
    MSUF.UI.ShowPrompt(PROFILE_CHECK_KEY, {
        text = ProfileCheckText(liveDB),
        accept = Tr("Open Profiles"),
        cancel = Tr("Profile is correct"),
        owned = true,
        showAlert = true,
        hideOnEscape = false,
        canAnswer = function() return not MSUF.Util.InCombat() end,
        keepOpenOnAccept = true,
        onAccept = OpenProfilesPage,
        onCancel = function() AnswerProfileCheck("confirmed") end,
    })
    return true
end
FirstLoad.ShowProfileCheck = ShowProfileCheck

function FirstLoad.ArmProfileCheck()
    local record = ProfileCheckRecord()
    if not (record and record.status == "pending") then return false end
    -- After the login screen settles, like the other one-time login prompts.
    MSUF.EventBus:Register("PLAYER_ENTERING_WORLD", PROFILE_CHECK_KEY, function()
        MSUF.Scheduler.ScheduleAfter(PROFILE_CHECK_KEY, 2, ShowProfileCheck)
    end, nil, true)
    return true
end

-- A fresh install opens the frame picker once on clients with onboarding.
-- Closing it keeps setup available on /msuf. The Suite can open it before
-- the delayed login callback, so both paths record the same first open.
local FIRST_OPEN_KEY = "MSUF_FIRST_OPEN_70"
local suiteLaunch
function FirstLoad.NoteFirstOpen()
    state.firstOpenAt = state.firstOpenAt or Now()
end

local function ShowFirstOpen()
    if state.firstOpenAt or state.installKind ~= "fresh" or not FirstLoad:ShouldShowDashboard() then return false end
    if MSUF.Util.InCombat() then
        MSUF.EventBus:Register("PLAYER_REGEN_ENABLED", FIRST_OPEN_KEY, ShowFirstOpen, nil, true)
        return false
    end
    local launch = suiteLaunch
    suiteLaunch = nil
    if launch and launch() then
        FirstLoad.NoteFirstOpen()
        return true
    end
    FirstLoad.NoteFirstOpen()
    return MSUF.OpenOptionsFromLauncher()
end

-- Use the normal login greeting after chat initialization, once per setup.
function FirstLoad.TakeMoveHint()
    local current = FirstLoad:GetState()
    if not current.moveHint then return false end
    current.moveHint = nil
    return true
end

function FirstLoad.ArmFirstOpen()
    if hadSavedState or state.firstOpenAt or state.installKind ~= "fresh" or state.status ~= "pending" then return false end
    -- Login can close special windows after world entry but before the first
    -- rendered frame. Both events are one-shot and may arrive in either order.
    local remaining = MSUF.Client.IsRetail and 2 or 1
    local function Ready()
        remaining = remaining - 1
        if remaining == 0 then MSUF.Scheduler.ScheduleAfter(FIRST_OPEN_KEY, 2, ShowFirstOpen) end
    end
    MSUF.EventBus:Register("PLAYER_ENTERING_WORLD", FIRST_OPEN_KEY, Ready, nil, true)
    if MSUF.Client.IsRetail then MSUF.EventBus:Register("FIRST_FRAME_RENDERED", FIRST_OPEN_KEY, Ready, nil, true) end
    return true
end

local function SyncLiveState()
    if not settled then SettleSavedVariables() end
    local liveDB, live = MSUF.FirstLoad6.ResolveLiveGlobalDB(globalDB)
    if not live then return state end
    globalDB = liveDB
    local liveState = globalDB.global.firstLoad6
    if liveState ~= state then
        if type(liveState) == "table" and liveState.revision == REVISION and VALID_STATUS[liveState.status] then
            state = liveState
        else
            globalDB.global.firstLoad6 = state
        end
    end
    return state
end

function FirstLoad:GetState()
    return SyncLiveState()
end

function FirstLoad:GetInstallKind()
    SyncLiveState()
    return state.installKind
end

function FirstLoad:GetDetection()
    SyncLiveState()
    return {
        installKind = state.installKind,
        reason = state.installReason,
        existingProfile = state.existingProfileDetected == true,
        legacyProfile = state.legacyProfileDetected == true,
        profileSchema = state.detectedProfileSchema,
        hadSavedState = installEvidence.hadSavedState,
        rawDB = installEvidence.rawDB,
        rawProfiles = installEvidence.rawProfiles,
    }
end

function FirstLoad:IsTerminal()
    SyncLiveState()
    return TERMINAL_STATUS[state.status] == true
end

-- The fresh frame picker also works on Forever without the older onboarding scenes.
local function ClientShowsOnboarding()
    local client = MSUF.Client
    return type(client) ~= "table" or client.SupportsOnboardingScenes ~= false or client.IsForever == true
end

-- Fresh installs offer the frame setup on supported clients, including standalone MSUF.
local function SetupSceneOwed()
    if FirstLoad.deferredThisSession or state.installKind ~= "fresh" then return false end
    return state.installReason == "debug_forced_fresh" or (not hadSavedState and ClientShowsOnboarding())
end

function FirstLoad:ShouldShowDashboard()
    SyncLiveState()
    if not SetupSceneOwed() then return false end
    -- Successful imports persist an independent receipt so the setup cannot
    -- reappear if an older/stale lifecycle table survived the profile switch.
    -- Fresh installs that already have a named active profile predate that
    -- receipt; treat that explicit setup choice as completed as well. An
    -- explicit debug reset must bypass this recovery, otherwise
    -- `/msuf firstload` immediately completes itself again for the very
    -- imported profile it is supposed to preview.
    local activeProfile = rawget(_G, "MSUF_ActiveProfile")
    local importReceipt = globalDB.global.firstLoad6ProfileImported == true
    local recoveredNamedProfile = state.status == "pending"
        and state.installKind == "fresh"
        and state.installReason ~= "debug_forced_fresh"
        and type(activeProfile) == "string"
        and activeProfile ~= ""
        and activeProfile ~= "Default"
    if importReceipt or recoveredNamedProfile then
        self:CompleteProfileImport(recoveredNamedProfile and "import_recovered" or "import")
    end
    -- Any explicit route choice (import, defaults, "not now", full settings)
    -- moves the status away from "pending" and retires this one-time setup
    -- for good.
    return state.status == "pending"
end

-- MSUF's own first run still owns the screen: the one-time setup would show.
-- Unlike ShouldShowDashboard this never writes, because Transition asks it in
-- the middle of a change.
local function FirstRunPending()
    return SetupSceneOwed() and state.status == "pending"
end

--- The optional MSUF Suite reads this at login and holds its own installer
--- while it is true; SettleSuiteHandOff below calls the installer afterwards.
function FirstLoad:IsFirstRunPending()
    SyncLiveState()
    return FirstRunPending() or self.suiteHandOffOwed == true
end

-- Leaving the pending first run (completed, dismissed, later) hands off to the
-- Suite installer once per session, one frame later so a Suite error cannot
-- abort the MSUF action that got here. Another active step, the profile import
-- route, keeps the hand-off owed until that route completes.
local function SettleSuiteHandOff()
    if FirstRunPending() or state.status == "active" or state.status == "pending" then
        FirstLoad.suiteHandOffOwed = true
        return
    end
    FirstLoad.suiteHandOffOwed = nil
    if FirstLoad.suiteHandedOff then return end
    FirstLoad.suiteHandedOff = true
    -- The shared setup moves to Suite through its explicit Continue action: nothing to schedule, also when combat closed it.
    local link = MSUF.SuiteLink
    if link.CanContinueSetup and link.CanContinueSetup() then return end
    local ShowSuiteInstaller = link.MaybeShowInstaller
    local timer = _G.C_Timer
    local after = type(timer) == "table" and timer.After or nil
    if type(after) == "function" then after(0, ShowSuiteInstaller) else ShowSuiteInstaller() end
end

local function Transition(status, step)
    SyncLiveState()
    if not VALID_STATUS[status] then
        return false
    end
    local suiteWaits = FirstLoad.suiteHandOffOwed == true or FirstRunPending()
    state.status = status
    if type(step) == "string" and step ~= "" then
        state.step = step
    end
    state.updatedAt = Now()
    -- A preset brings its own profile and UI scale: the menu fits itself to the screen again.
    if state.menuScaleSeeded ~= MSUF_ActiveProfile then
        state.menuScaleSeeded, state.menuScaleOwed = nil, true
    end
    local onStateChanged = FirstLoad.stateChangedCallback
    if onStateChanged then onStateChanged(status) end
    if suiteWaits then SettleSuiteHandOff() end
    return true
end

function FirstLoad:Start(step)
    -- Completion/dismissal closes the one-time onboarding lifecycle for good.
    if self:IsTerminal() then return false, state.status end
    self.deferredThisSession = false
    return Transition("active", step or "personalize")
end

function FirstLoad:DeferForSession(step)
    if self:IsTerminal() then return false, state.status end
    local changed = Transition("later", step or "welcome")
    self.deferredThisSession = true
    return changed
end

-- An installed frame addon is a possible overlap, not evidence that the user
-- enabled a particular module. Leave both addons and their settings alone.
function FirstLoad.FrameNotice()
    if not MSUF.Client.IsRetail or not C_AddOns or not C_AddOns.IsAddOnLoaded then return end
    for _, name in ipairs({ "ElvUI", "EllesmereUIUnitFrames", "ShadowedUnitFrames", "PitBull4", "Cell",
        "XPerl", "ZPerl", "LUI" }) do
        local loaded = C_AddOns.IsAddOnLoaded(name)
        if not MSUF.Util.IsSecret(loaded) and loaded == true then
            return MSUF.Translate("%s is loaded. Check for duplicate frames."):format(name)
        end
    end
end

-- 8.0 owns the account decision. A newly installed Suite or a new character
-- with an automatically assigned Default profile is not a new account.
function FirstLoad.QuickSetup(open)
    FirstLoad:GetState()
    if state.firstOpenAt or not FirstLoad:ShouldShowDashboard() then return false end
    if MSUF.Require("MSUF_GetDefaultProfileForNewCharacters", "FirstLoad")() then return false end
    -- Use the same post-login boundary as standalone. The startup UI can
    -- still close special windows during the first world-entry dispatch.
    if suiteLaunch then return true end
    if not open then return false end
    local session = {
        quick = true,
        -- Options can finish loading the language pack after this offer.
        modeLabels = function() return MSUF.Translate("Quick setup"), MSUF.Translate("Full setup") end,
        frameNotice = FirstLoad.FrameNotice(),
        onBack = function()
            if state.status == "pending" then FirstLoad:DeferForSession("dashboard") end
        end,
        onInstall = function() FirstLoad:Complete("unitframes", true) end,
        onLater = function() MSUF.OpenOptionsFromLauncher("home") end,
        onImport = function()
            MSUF.OpenOptionsFromLauncher("home", function() MSUF.MSUF2.OpenSetupImport() end)
        end,
    }
    -- Use the Suite installer directly. Opening Home first would add a
    -- second preset picker in front of the one that owns the pending install.
    suiteLaunch = function() return open(session) end
    return true
end

function FirstLoad:Complete(step, quickSetup)
    SyncLiveState()
    self.deferredThisSession = false
    -- A successful preset import can have completed the lifecycle already.
    if quickSetup then state.moveHint = true end
    state.completedAt = Now()
    return Transition("completed", step or "defaults")
end

-- A player can import from the Profiles page without first choosing the import
-- route of the setup. Treat that successful direct import as the same explicit
-- setup choice.
function FirstLoad:CompleteProfileImport(step)
    SyncLiveState()
    globalDB.global.firstLoad6ProfileImported = true
    if self:IsTerminal() then return false, state.status end
    if state.status ~= "pending" and not (state.status == "active" and state.step == "import") then
        return false, state.status
    end
    return self:Complete(step or "import")
end

function FirstLoad:Dismiss(step)
    SyncLiveState()
    self.deferredThisSession = false
    state.dismissedAt = Now()
    return Transition("dismissed", step or "full_settings")
end

--- Testing/preview helper (`/msuf firstload`): re-arms the one-time frame setup
--- as if the addon had just been installed. Deliberately bypasses the
--- terminal-status guard.
function FirstLoad:Reset()
    SyncLiveState()
    state = {
        schema = 1,
        revision = REVISION,
        installKind = "fresh",
        status = "pending",
        step = "welcome",
        firstSeenVersion = AddonVersion(),
        firstSeenAt = Now(),
        installReason = "debug_forced_fresh",
        existingProfileDetected = false,
        legacyProfileDetected = false,
    }
    globalDB.global.firstLoad6 = state
    globalDB.global.firstLoad6ProfileImported = nil
    self.deferredThisSession = false
    self.suiteHandOffOwed, self.suiteHandedOff = nil, nil
    local onStateChanged = self.stateChangedCallback
    if onStateChanged then onStateChanged(state.status) end
    return true
end
