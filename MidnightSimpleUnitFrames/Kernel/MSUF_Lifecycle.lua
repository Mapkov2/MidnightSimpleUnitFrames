-- SavedVariables settle before migration and binding. Login consumers run only
-- after that cold boundary, in the explicit order below.
local addonName, MSUF = ...
local Lifecycle = { Bound = false }
MSUF.Lifecycle = Lifecycle

local loginOrder = {
    { "variants", function() MSUF.ProfileVariants.ResolveCurrent() end },
    { "profile_sync", function()
        MSUF.ProfileSync.Activate()
        MSUF.ProfileSync.RefreshEvents()
    end },
    { "number_format", function() MSUF.NumberFormat.Refresh() end },
}

-- Module switches. Unit Frames and Group Frames each have an off switch in the
-- profile (general.unitFramesOff, general.groupFramesOff). The bound profile's
-- choice holds for the session: an off system builds no frame and keeps no
-- event, OnUpdate or timer until the next reload. Turning a running system off
-- ends it for the session at once; turning one on starts it with the next
-- reload. "frames" means both.
local SYSTEM_FLAGS = { unitframes = "unitFramesOff", groupframes = "groupFramesOff" }
local sessionOff = {}
local ownedFrames = { unitframes = {}, groupframes = {}, frames = {} }
-- Shared event bus subscriptions are released by their key prefix.
local BUS_PREFIXES = {
    unitframes = { "MSUF_BOSS_", "MSUF_ARENA_", "MSUF_CASTBAR_", "MSUF_CP_", "MSUF_RANGE_", "MSUF_UF_DEPENDENT_ALIAS_" },
    groupframes = { "MSUF_GF_" },
    frames = { "MSUF_UF_" },
}
local stopHandlers = { unitframes = {}, groupframes = {} }

local function WantedOff(system)
    local db = MSUF_DB
    local general = type(db) == "table" and db.general
    return type(general) == "table" and general[SYSTEM_FLAGS[system]] == true
end

function Lifecycle.SystemOff(system)
    if system == "frames" then return sessionOff.unitframes == true and sessionOff.groupframes == true end
    return sessionOff[system] == true
end

function Lifecycle.SystemWantedOff(system)
    return WantedOff(system) == true
end

local function ReleaseFrame(_, frame)
    frame:UnregisterAllEvents()
    frame:SetScript("OnUpdate", nil)
    frame:Hide()
end

--- A load-time driver of one system ("unitframes", "groupframes" or "frames"
--- for both). It is released at the bind when that system is off this session.
function Lifecycle.OwnSystemFrame(system, frame)
    local list = assert(ownedFrames[system], "MSUF: unknown system")
    if Lifecycle.Bound or Lifecycle.Phase == "failed" then
        if Lifecycle.SystemOff(system) then ReleaseFrame(nil, frame) end
    else
        list[#list + 1] = frame
    end
    return frame
end

--- Runs when the player turns a running system off: hide what can go now.
function Lifecycle.OnSystemStop(system, fn)
    local list = assert(stopHandlers[system], "MSUF: unknown system")
    list[#list + 1] = fn
end

local function RunStop(_, fn) fn() end

-- Ends a running system now: the gates read it as off, the stop handlers hide
-- what runs and the module registry re-reads every IsEnabled (castbars, class power).
local function StopSystem(system)
    sessionOff[system] = true
    MSUF.RunEach(stopHandlers[system], RunStop)
    MSUF.MSUF_ApplyModules()
end
-- [system] = the off switch as this session last saw it (bind, menu write, profile apply).
local seenOff = {}

--- Menu write. Refused in combat (false). Turning off also ends the running system now.
function Lifecycle.SetSystemWantedOff(system, off)
    local key = assert(SYSTEM_FLAGS[system], "MSUF: unknown system")
    local combatLocked = MSUF.PublicGlobals and MSUF.PublicGlobals.MSUF_IsConfigCombatLocked
    if InCombatLockdown() or (combatLocked and combatLocked()) then return false end
    local db = MSUF_DB
    if type(db) ~= "table" then return false end
    if type(db.general) ~= "table" then db.general = {} end
    db.general[key] = off and true or nil
    seenOff[system] = off == true
    if off and not sessionOff[system] then StopSystem(system) end
    return true
end

-- In prompt order. The menu switch says the same (MSUF_Menu2_LooksPage.lua).
local RELOAD_LINES = {
    { system = "unitframes", off = "Unit Frames are off. A reload unloads them completely.",
        on = "Unit Frames start after a reload." },
    { system = "groupframes", off = "Group Frames are off. A reload unloads them completely.",
        on = "Group Frames start after a reload." },
}
--- After a profile apply (switch, reset, import, restore), which MSUF runs out of
--- combat only: a switch the new profile changed acts like the menu switch. Off
--- stops the running system; whatever only a reload completes offers the reload.
function Lifecycle.ApplyProfileSystems()
    if not Lifecycle.Bound then return end
    local text
    for i = 1, #RELOAD_LINES do
        local entry = RELOAD_LINES[i]
        local system = entry.system
        local off = WantedOff(system)
        if off ~= seenOff[system] then
            seenOff[system] = off
            local line
            if off and not sessionOff[system] then
                StopSystem(system)
                line = entry.off
            elseif not off and sessionOff[system] then
                line = entry.on
            end
            if line then text = (text and text .. "\n\n" or "") .. MSUF.Translate(line) end
        end
    end
    if not text then return end
    MSUF.UI.ShowPrompt("MSUF2_MODULE_SWITCH_RELOAD", { text = text .. "\n\n" .. MSUF.Translate("Reload now?"),
        accept = MSUF.Translate("Reload"), cancel = MSUF.Translate("Not now"), reload = true })
end

local function BindSystems()
    for system in pairs(SYSTEM_FLAGS) do
        seenOff[system] = WantedOff(system)
        sessionOff[system] = not Lifecycle.Bound or seenOff[system] or nil
    end
    for system, list in pairs(ownedFrames) do
        if Lifecycle.SystemOff(system) then
            MSUF.RunEach(list, ReleaseFrame)
            local prefixes = BUS_PREFIXES[system]
            for i = 1, #prefixes do MSUF.EventBus:UnregisterAll(prefixes[i]) end
        end
        for i = #list, 1, -1 do list[i] = nil end
    end
end

-- Resolve the owner once, before choosing a profile to migrate. If the
-- player is still unknown at ADDON_LOADED, PLAYER_LOGIN supplies the identity.
local function BindProfile(_, _, atLogin)
    if atLogin then
        MSUF.FirstLoad6.ProtectSettingsAddedBeforeLogin()
    else
        Lifecycle.Phase = "settle"
        MSUF.FirstLoad6.SettleSavedVariables(true)
    end
    Lifecycle.Phase = "identify"
    local charKey, firstName, realm = MSUF.GetCharacterProfileKey(true)
    if not charKey then
        if atLogin then MSUF.ReportError("profile binding", "character identity unavailable")
        else Lifecycle.Phase = "waiting_for_identity" end
        return
    end
    Lifecycle.Phase = "migrate"
    MSUF.ClearRetiredProfilerData()
    local cleared = MSUF.ClearRetiredAssistantData()
    local startup = MSUF.ProfileBinding.Migrate(MSUF.FirstLoad6.GetLegacyProfileDB(), cleared, charKey, firstName, realm)
    Lifecycle.Phase = "bind"
    local ok, reason = MSUF.Require("MSUF_InitProfiles", "Kernel/MSUF_Lifecycle.lua")(startup)
    if ok == false then
        MSUF.ReportError("profile binding", reason)
        return
    end
    Lifecycle.Bound = true
end

local ONE = { true }
local function Bind(atLogin)
    -- A raised migration or initializer must still release the independent
    -- frame drivers before they see PLAYER_LOGIN or PLAYER_ENTERING_WORLD.
    MSUF.RunEach(ONE, BindProfile, atLogin)
    if Lifecycle.Phase == "waiting_for_identity" then return end
    if not Lifecycle.Bound then
        Lifecycle.Phase = "failed"
        MSUF_DB, MSUF_ActiveProfile, MSUF_ProfileWasUnboundAtLogin = nil, nil, nil
        MSUF.FirstLoad6.AbortFirstBinding()
    end
    BindSystems()
    if not Lifecycle.Bound then return end
    Lifecycle.Phase = "ready"
    MSUF.FirstLoad6.ArmProfileCheck()
    MSUF.FirstLoad6.ArmFirstOpen()
    if Lifecycle.FitFirstProfile then
        Lifecycle.FitFirstProfile(MSUF_DB)
        Lifecycle.FitFirstProfile = nil
    end
    local compactBackups = Lifecycle.CompactSavedBackups
    Lifecycle.CompactSavedBackups = nil
    MSUF.ProfileWorkbench.CompactStoredPoints()
    if compactBackups then compactBackups() end
end

local bus = MSUF.EventBus
bus:Register("ADDON_LOADED", "MSUF_LIFECYCLE_BIND", function(_, loadedName)
    if loadedName ~= addonName then return end
    bus:Unregister("ADDON_LOADED", "MSUF_LIFECYCLE_BIND")
    Bind(false)
end)
-- Separate bus subscribers preserve native error isolation between login
-- steps. Their registration still comes from this one ordered list.
bus:Register("PLAYER_LOGIN", "MSUF_LIFECYCLE_IDENTITY", function()
    if Lifecycle.Phase == "waiting_for_identity" then Bind(true) end
end, nil, true)
for i = 1, #loginOrder do
    local step = loginOrder[i]
    bus:Register("PLAYER_LOGIN", "MSUF_LIFECYCLE_" .. step[1], function()
        if not Lifecycle.Bound then return end
        Lifecycle.Phase = step[1]
        step[2]()
    end, nil, true)
end
bus:Register("PLAYER_LOGIN", "MSUF_LIFECYCLE_RUNNING", function()
    if Lifecycle.Bound then Lifecycle.Phase = "running" end
end, nil, true)

-- The heals, each in its own turn, put back MSUF-owned state a raise left
-- behind, before any logout handler changes or stores the profile.
-- ProfileVariantsRuntime and ProfileSync register their logout frames at login or
-- later, so this one registers when the file loads, ahead of them; the late
-- frames below come last.
local logoutHeals = {}
function Lifecycle.AddLogoutHeal(heal)
    logoutHeals[#logoutHeals + 1] = heal
end
local function RunHeal(_, heal) heal() end
local healFrame = CreateFrame("Frame")
healFrame:Hide()
healFrame:RegisterEvent("PLAYER_LOGOUT")
healFrame:SetScript("OnEvent", function()
    if Lifecycle.Bound then
        MSUF.RunEach(logoutHeals, RunHeal)
    elseif Lifecycle.Phase then
        -- No new profile owns the standalone settings. Keep them private
        -- until logout so runtime defaults cannot overwrite them.
        _G.MSUF_DB = MSUF.FirstLoad6.UnboundProfileForLogout()
    end
end)

-- The profile stays public through logout restoration and synchronization.
-- Separate native handlers preserve error isolation, including the final clear.
local logoutOrder = {
    function()
        MSUF.ProfileVariants.Restore()
        MSUF.ProfileVariants.CancelRecording(false, true)
    end,
    function() MSUF.ProfileSync.Flush() end,
    function()
        MSUF.DefaultsSchema.Persist(MSUF_GlobalDB)
        _G.MSUF_DB = nil
    end,
}
-- WoW guarantees no last-running PLAYER_LOGOUT handler. These frames register as late as the
-- lifecycle can, so every handler registered earlier (core, Options, the Suite) still reads the
-- bound MSUF_DB. An addon that registers PLAYER_LOGOUT after these frames and reads MSUF_DB sees
-- nil; no known consumer does. Accepted so the SavedVariables file stores the profile only once.
local function RegisterLateLogout()
    for i = 1, #logoutOrder do
        local step = logoutOrder[i]
        local frame = CreateFrame("Frame")
        frame:Hide()
        frame:RegisterEvent("PLAYER_LOGOUT")
        frame:SetScript("OnEvent", step)
    end
end
-- Other addons and lazy State drivers finish their login work first. No shared
-- bus subscriber clears the alias ahead of those native logout handlers.
bus:Register("PLAYER_LOGIN", "MSUF_LIFECYCLE_LOGOUT", function()
    if Lifecycle.Bound then C_Timer.After(0, RegisterLateLogout) end
end, nil, true)
