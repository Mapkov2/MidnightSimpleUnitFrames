--- Zero-idle LoadOnDemand facade for MidnightSimpleUnitFrames_Options. No frame, hook or ticker: one
--- shared-bus subscription honors opt-in preload at the first PLAYER_ENTERING_WORLD and removes itself.
--- Only a menu-bound /msuf queues one-shot C_Timer.After(0) callbacks, on demand.

local _, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or {}

local OPTIONS_ADDON = "MidnightSimpleUnitFrames_Options"
local ExportPublic = MSUF.ExportPublic
-- WoW Forever, read once from the initialized client model.
local IS_FOREVER = MSUF.Client.IsForever == true

local menu = MSUF.MSUF2 or _G.MSUF2 or {}
MSUF.MSUF2 = menu
_G.MSUF2 = menu

local loading = false
local globalStubs = {}
local menuStubs = {}

local function IsAddonLoaded()
    local api = _G.C_AddOns
    if api and type(api.IsAddOnLoaded) == "function" then
        local loadedOrLoading, loaded = api.IsAddOnLoaded(OPTIONS_ADDON)
        return (loadedOrLoading == true or loaded == true) and true or false
    end
    if type(_G.IsAddOnLoaded) == "function" then
        return _G.IsAddOnLoaded(OPTIONS_ADDON) and true or false
    end
    return MSUF.OptionsLODReady == true
end

local function IsReady()
    return IsAddonLoaded() and MSUF.OptionsLODReady == true
end

local OptionsEnabled

--- The player line when the menu cannot open: the AddOns-list advice only when
--- the Options addon really is turned off. The cause stays out of the line and
--- is kept in MSUF.OptionsLODLastFailure for a bug report.
local function PrintLoadFailure(detail)
    MSUF.OptionsLODLastFailure = detail
    if OptionsEnabled() then
        MSUF.Chat("error", "The MSUF menu could not be loaded. Type /reload; if it happens again, please report it.")
    else
        MSUF.Chat("error", "The MSUF menu is turned off. Turn on \"Midnight Simple Unit Frames - Options\" in the AddOns list, then type /reload.")
    end
end

local ConfigurationLocked = _G.InCombatLockdown

-- Kernel/MSUF_Util.lua owns the combat lock message.
local function ShowCombatLock()
    MSUF.Require("MSUF_ShowConfigCombatLockMessage", "Kernel/MSUF_OptionsLoader.lua")()
end

local function EnsureOptionsLoaded(reason)
    if IsReady() then return true end
    if loading then return false end
    if ConfigurationLocked() then
        ShowCombatLock()
        return false
    end

    loading = true
    MSUF.OptionsLODLastReason = tostring(reason or "options-demand")
    local loader = MSUF.PublicGlobals.MSUF_EnsureAddonLoaded
    --- The normal API reports loaded=false plus a reason. The wrapper can still
    --- be supplied by another module, so protect this optional load boundary
    --- and always clear the re-entry flag.
    local ok, loaded, loadReason
    if type(loader) == "function" and not IS_FOREVER then
        ok, loaded = true, loader(OPTIONS_ADDON)
    else
        --- WoW Forever calls the client loader itself: its second return names
        --- why the addon did not load (DISABLED, MISSING, INTERFACE_VERSION, ...),
        --- which the MSUF_EnsureAddonLoaded wrapper drops.
        local api = _G.C_AddOns
        local direct = (api and api.LoadAddOn) or _G.LoadAddOn
        if type(direct) ~= "function" then direct = loader end
        if type(direct) == "function" then
            ok, loaded, loadReason = true, direct(OPTIONS_ADDON)
        else
            ok, loaded = false, "LoadAddOn unavailable"
        end
    end
    loading = false

    if ok and (loaded or IsAddonLoaded()) and IsReady() then return true end
    if IS_FOREVER and ok and type(loadReason) == "string" and loadReason ~= "" and not IsAddonLoaded() then
        -- Blizzard's own localized label for the reason (ADDON_DISABLED, ...).
        local label = _G["ADDON_" .. loadReason]
        PrintLoadFailure(type(label) == "string" and label ~= "" and label or loadReason)
        return false
    end
    PrintLoadFailure(ok and (MSUF.OptionsLODLoadError or "incomplete load") or loaded)
    return false
end

ExportPublic("MSUF_EnsureOptionsLoaded", EnsureOptionsLoaded)
ExportPublic("MSUF_IsOptionsLoaded", IsReady)
MSUF.OptionsAddonName = OPTIONS_ADDON
MSUF.OptionsLODGlobalStubs = globalStubs
MSUF.OptionsLODMenuStubs = menuStubs

local function MakeGlobalForwarder(name)
    local stub
    stub = function(...)
        if name == "MSUF_HideStandaloneOptionsWindow" and not IsReady() then return false end
        if not EnsureOptionsLoaded(name) then return false end
        local implementation = MSUF.PublicGlobals[name]
        if type(implementation) ~= "function" or implementation == stub then
            PrintLoadFailure(name .. " unavailable")
            return false
        end
        return implementation(...)
    end
    globalStubs[name] = stub
    return stub
end

local function MakeMenuForwarder(name)
    local stub
    stub = function(...)
        if not EnsureOptionsLoaded("MSUF2." .. name) then return false end
        local implementation = rawget(menu, name)
        if type(implementation) ~= "function" or implementation == stub then
            PrintLoadFailure("MSUF2." .. name .. " unavailable")
            return false
        end
        return implementation(...)
    end
    menuStubs[name] = stub
    return stub
end

--- Stable public entry points used by the minimap button, compartment, game
--- menu, keybinds, Edit Mode focus helpers, and changelog.
local FORWARDED_GLOBALS = {
    "MSUF2_Open",
    "MSUF2_Toggle",
    "MSUF_OpenStandaloneOptionsWindow",
    "MSUF_ShowStandaloneOptionsWindow",
    "MSUF_HideStandaloneOptionsWindow",
    "MSUF_OpenOptionsMenu",
    "MSUF_OpenPage",
    "MSUF_SwitchMirrorPage",
    "MSUF_GetCurrentMirrorPage",
    "MSUF_GetMirrorPages",
    "MSUF_OpenExactSettingControl",
}

if not IsReady() then
    --- These are MSUF-owned compatibility globals. Menu2's former eager TOC
    --- load always replaced any earlier value through ExportPublic, so the cold
    --- facade must preserve that exact ownership rule.
    for i = 1, #FORWARDED_GLOBALS do
        local name = FORWARDED_GLOBALS[i]
        ExportPublic(name, MakeGlobalForwarder(name))
    end

    for _, name in ipairs({ "Open", "Toggle", "SelectPage", "ShowLocaleReloadRequired" }) do
        menu[name] = MakeMenuForwarder(name)
    end
end

local function DispatchSlashAfterLoad(msg)
    if not EnsureOptionsLoaded("slash:/msuf") then return false end
    local commands = MSUF.SlashCommands
    return commands.Dispatch(msg)
end

--- Keep the established `/msuf help` surface complete even when the very
--- first help request happens in combat and the UI addon cannot be loaded.
--- These entries are metadata plus demand-call closures only: no frames,
--- events, hooks, timers, menu tables, or page code.
function menu.LocaleCommandDescriptor()
    return {
            name = "locale",
            aliases = { "locales", "loc" },
            group = "diagnostics",
            dev = true,
            usage = "/msuf locale",
            help = "Report how much of the current language is translated.",
        }
end

local function RegisterDeferredOptionCommands()
    local commands = MSUF.SlashCommands

    local specs = {
        {
            name = "edit",
            aliases = { "editmode", "move", "unlock" },
            group = "frames",
            usage = "/msuf edit [unit]",
            help = "Toggle MSUF Edit Mode. Add a unit such as player or target to open it there.",
        },
        {
            name = "lock",
            aliases = { "unedit" },
            group = "frames",
            usage = "/msuf lock",
            help = "Leave MSUF Edit Mode.",
        },
        {
            name = "search",
            aliases = { "find" },
            group = "general",
            usage = "/msuf search <text>",
            help = "Search the options menu and open the matching settings.",
        },
        menu.LocaleCommandDescriptor(),
        {
            name = "stutter",
            group = "diagnostics",
            usage = "/msuf stutter start/stop/report",
            help = "Start or stop the stutter monitor (on and off work too), or open its report.",
        },
        {
            name = "versiontest",
            group = "diagnostics",
            dev = true,
            usage = "/msuf versiontest",
            help = "Fake an available update to test the version-check popup.",
        },
        {
            name = "firstload",
            group = "diagnostics",
            dev = true,
            usage = "/msuf firstload [status]",
            help = "Replay the first-start frame setup.",
        },
    }

    MSUF.OptionsLODCommandSpecs = specs
    for i = 1, #specs do
        local spec = specs[i]
        local entry = {}
        for key, value in pairs(spec) do entry[key] = value end
        entry._msufOptionsLODDeferred = true
        entry.run = function(rest, fullMessage)
            if not EnsureOptionsLoaded("slash:/msuf " .. spec.name) then return false end
            local implementation = commands.Get(spec.name)
            if type(implementation) ~= "table"
                or implementation._msufOptionsLODDeferred == true
                or type(implementation.run) ~= "function"
            then
                PrintLoadFailure("slash command " .. spec.name .. " unavailable")
                return false
            end
            return implementation.run(rest or "", fullMessage or spec.name)
        end
        commands.Register(entry)
    end
end

RegisterDeferredOptionCommands()

--- Same cold-open boundary as MSUF.OpenOptionsFromLauncher (Kernel/MSUF_Keybinds.lua).
--- A /msuf action-bar macro runs inside the secure UseAction click, whose script
--- budget cannot cover the Options load plus the first skinned window build
--- ("script ran too long"). The click only stores the message; the load and the
--- dispatch each run in their own later frame. Last message within a frame wins.
local queuedSlash
local RunQueuedSlash

local function QueueSlashFrame()
    local timer = C_Timer
    if not (timer and timer.After) then return false end
    timer.After(0, RunQueuedSlash)
    return true
end

RunQueuedSlash = function()
    local msg = queuedSlash
    if msg == nil then return end
    if not IsReady() then
        if not EnsureOptionsLoaded("slash:/msuf") then
            queuedSlash = nil
            return
        end
        if QueueSlashFrame() then return end
    end
    queuedSlash = nil
    return MSUF.SlashCommands.Dispatch(msg)
end

local function QueueSlash(msg)
    local scheduled = queuedSlash ~= nil
    queuedSlash = msg
    if scheduled or QueueSlashFrame() then return true end
    queuedSlash = nil
    return DispatchSlashAfterLoad(msg)
end

local function DispatchSlash(msg)
    msg = tostring(msg or "")
    local word = msg:match("^%s*(%S+)")
    local commands = MSUF.SlashCommands
    local entry = word and commands.Get(word) or nil
    --- Core-owned commands do not need the options UI. Keep them genuinely
    --- lightweight; `help` is the exception because its established output
    --- includes Menu2-owned commands after the Options module registers them.
    --- Cold Options stubs (edit, search, tour, ...) load the UI, so they queue.
    if entry and entry._msufOptionsLODDeferred ~= true and tostring(word):lower() ~= "help" then
        return commands.Dispatch(msg)
    end
    --- In combat nothing loads or builds: preserve already-loaded core
    --- diagnostics and answer menu/page/search/edit commands immediately with
    --- the established configuration-lock message.
    if ConfigurationLocked() then
        if entry then return commands.Dispatch(msg) end
        return DispatchSlashAfterLoad(msg)
    end
    return QueueSlash(msg)
end

if _G.SlashCmdList == nil then
    --- Headless smoke stubs only. In the client Blizzard defines SlashCmdList
    --- before any addon loads, and reassigning that global (even with the same
    --- table) taints the variable slot: secure chat dispatch re-reads it on
    --- every slash command (ChatFrameUtil.ImportAllListsToHash), which would
    --- carry MSUF taint into protected handlers (/pvp -> C_PvP.TogglePVP()
    --- => ADDON_ACTION_FORBIDDEN). Never write this global when it exists.
    _G.SlashCmdList = {}
end
_G.SLASH_MSUF2OPTIONS1 = "/msuf"
_G.SlashCmdList.MSUF2OPTIONS = DispatchSlash
_G.SLASH_MSUFOPTIONS1 = _G.SLASH_MSUFOPTIONS1 or "/msufoptions"
if not _G.SlashCmdList.MSUFOPTIONS then
    _G.SlashCmdList.MSUFOPTIONS = DispatchSlash
    MSUF.OptionsLODMSUFOptionsStub = DispatchSlash
end

local function MenuCheckSlash(...)
    if not EnsureOptionsLoaded("slash:/msufmenucheck") then return false end
    local implementation = _G.SlashCmdList and _G.SlashCmdList.MSUFMENUCHECK
    if type(implementation) == "function" and implementation ~= MenuCheckSlash then
        return implementation(...)
    end
    return false
end

_G.SLASH_MSUFMENUCHECK1 = "/msufmenucheck"
_G.SlashCmdList.MSUFMENUCHECK = MenuCheckSlash

--- Blizzard_AddOnList (AddonList_InitAddon) reads an enabled LoadOnDemand addon as reason DEMAND_LOADED.
--- No character argument: the player's GUID can be secret, and LoadAddOn applies this character's switch.
OptionsEnabled = function()
    local loadable, reason = C_AddOns.IsAddOnLoadable(OPTIONS_ADDON)
    return loadable or reason == "DEMAND_LOADED"
        and C_AddOns.GetAddOnEnableState(OPTIONS_ADDON) > Enum.AddOnEnableState.None
end

--- Options stay load-on-demand by default so login and combat memory exclude
--- the menu, search index and Suite editors until opened. Opt-in via
--- MSUF_DB.general.preloadOptionsAtLogin == true preloads on the loading screen.
local function PreloadOptions()
    local db = MSUF_DB
    local general = db and db.general
    if not (general and general.preloadOptionsAtLogin == true) then return end
    if IsAddonLoaded() or MSUF.HostAPIPlayerInCombat() or not OptionsEnabled() then return end
    C_AddOns.LoadAddOn(OPTIONS_ADDON)
end
MSUF.EventBus:Register("PLAYER_ENTERING_WORLD", "MSUF_OPTIONS_PRELOAD", PreloadOptions, nil, true)
