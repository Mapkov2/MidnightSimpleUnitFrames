--- Runtime/MSUF_SlashCommands.lua
--- Slash command registry, the /msuf sub-commands, lightweight debug print
--- helpers, and the reset commands. Unit tooltips live in
--- MSUF_UnitTooltips.lua, the Blizzard Edit Mode bridge in
--- MSUF_BlizzEditModeBridge.lua.
---
--- This is the user-command edge of the addon. Keep gameplay/runtime mutation
--- behind existing public helpers where possible, and keep destructive commands
--- guarded by combat checks and explicit confirmation.
local addonName, MSUF = ...
local ExportPublic = MSUF.ExportPublic
local Optional = MSUF.Optional
local function PublishCompat(name, value)
    return ExportPublic(name, value)
end

local Tr = MSUF.Translate

MSUF.Debug = MSUF.Debug or {}
local Debug = MSUF.Debug

Debug.IsGFHoverEnabled = function()
    return Debug.gfHover == true
end

Debug.PrintGFHover = function(message, ...)
    if Debug.gfHover ~= true then return end
    local prefix = "|cff7aa2f7MSUF GFDBG|r "
    if select("#", ...) > 0 then
        print(prefix .. string.format(message, ...))
        return
    end
    print(prefix .. tostring(message))
end
--- REQUIRED: State/MSUF_Defaults.lua is listed unconditionally in the TOC and
--- exports MSUF_EnsureDB at its top level, far ahead of this file. Slash
--- commands that repair or read the DB must not degrade into a no-op when the
--- export is renamed or dropped.
local EnsureDB = MSUF.Require("MSUF_EnsureDB", "Runtime/MSUF_SlashCommands.lua")
--- REQUIRED: the profile lifecycle API. State/MSUF_Profiles.lua is listed
--- unconditionally in the TOC ahead of this file and is the single top-level
--- writer of all five globals. The /msuf profile commands are the user-facing
--- half of that API, so a rename has to surface at login rather than as a
--- "profiles system unavailable" message that blames the user's install.
local CopyProfile = MSUF.Require("MSUF_CopyProfile", "Runtime/MSUF_SlashCommands.lua")
local SwitchProfile = MSUF.Require("MSUF_SwitchProfile", "Runtime/MSUF_SlashCommands.lua")
local DeleteProfile = MSUF.Require("MSUF_DeleteProfile", "Runtime/MSUF_SlashCommands.lua")
local ResetProfile = MSUF.Require("MSUF_ResetProfile", "Runtime/MSUF_SlashCommands.lua")
local GetAllProfiles = MSUF.Require("MSUF_GetAllProfiles", "Runtime/MSUF_SlashCommands.lua")
local function MSUF_Chat_RunEnsureDB()
    EnsureDB()
    return true
end
local function MSUF_Chat_RunApplyAllSettings()
    local UF = MSUF and MSUF.UF
    if UF and UF.Apply then
        UF.Apply(nil)
        -- An open editor repaints only the parts-list rows that scroll into view, so it must hear about these writes.
        local menu = Optional("MSUF2")
        if menu and menu.RequestRefresh and menu.frame and menu.frame:IsShown() then menu.RequestRefresh(nil, "slash-write") end
        return true
    end
    return false
end

--- /msuf reset puts each frame's size, position, layout and text visibility
--- back to the factory default profile (MSUF_CreateFactoryDefaultProfile, the
--- profile a new install, a new profile and "reset profile" start from). A
--- hand-kept copy of these values had drifted far from it.
local MSUF_RESET_UNITS = { "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena" }
local MSUF_RESET_FRAME_KEYS = { "width", "height", "offsetX", "offsetY", "showName", "showHP", "showPower" }
local MSUF_RESET_GROUP_KEYS = { "spacing", "bossLayoutMode" }
local MSUF_RESET_GROUP_UNITS = { boss = true, arena = true }
--- Pet target is off by default and the reset always turns it off; every other
--- frame keeps the player's on/off choice and gets the default only without one.
local MSUF_RESET_FORCES_ENABLED = { pettarget = true }
local function MSUF_ResetCopyKeys(target, source, keys)
    for i = 1, #keys do
        local value = source[keys[i]]
        if value ~= nil then target[keys[i]] = value end
    end
end
local MSUF_RESET_ANCHOR_UNITS = { "player", "target", "focus", "focustarget", "pet", "pettarget", "targettarget", "boss", "arena" }
local MSUF_FullResetPending = false
local function MSUF_ResetPositionAnchorsToScreen()
    local db = MSUF_DB
    if type(db) ~= "table" then return end

    db.general = db.general or {}
    local g = db.general
    g.anchorToCooldown = false
    MSUF.Castbars.Config.Invalidate()
    g.anchorName = "UIParent"

    for i = 1, #MSUF_RESET_ANCHOR_UNITS do
        local unit = MSUF_RESET_ANCHOR_UNITS[i]
        local conf = db[unit]
        if type(conf) == "table" then
            conf.anchorFrameName = nil
            conf.anchorToUnitframe = "GLOBAL"
        end
    end
end
--- Full reset intentionally clears SavedVariables references and asks for a
--- reload so defaults/migrations rebuild state from a clean profile.
local function MSUF_DoFullReset(opts)
    opts = opts or {}
    local skipReload = (opts.skipReload == true)
    if InCombatLockdown and InCombatLockdown() then
        print(Tr("|cffff0000MSUF:|r Cannot do FULL reset while in combat."))
         return
    end
    MSUF_DB = nil
    MSUF_GlobalDB = nil
    ExportPublic("MSUF_ActiveProfile", nil)
    print(Tr("|cffff0000MSUF:|r FULL RESET executed - all MSUF profiles & settings deleted for this account."))
    if skipReload then
        print(Tr("|cffffff00MSUF:|r Reset staged. Please type |cff00ff00/reload|r OR use: MSUF Menu > Advanced > Factory Reset."))
         return
    end
    print(Tr("|cffffff00MSUF:|r Reloading UI to rebuild clean defaults..."))
	--- NOTE: C_UI.Reload() is protected; addons may get ADDON_ACTION_BLOCKED.
	--- ReloadUI() is the safe public API for addons.
	if type(ReloadUI) == "function" then
		ReloadUI()
	end
 end
--- Expose for the Slash Menu (button click = hardware event, safe for ReloadUI)
PublishCompat("MSUF_DoFullReset", MSUF_DoFullReset)
--- ==========================================================================
--- Slash command registry
---
--- Every /msuf sub-command registers itself here: the generic ones below, the
--- menu-owned ones from the Options addon's Shell/Menu2/MSUF_Menu2_API.lua
--- once that LoadOnDemand addon has loaded,
--- and the standalone diagnostic commands from the files that own them.
--- Dispatch and the help text read the same table, so a command can never
--- exist without being listed, and help can never advertise something that is
--- not actually loaded (the old hand-written list drifted into both).
---
--- Cost model: building this table is load-time only. Nothing here registers
--- an event, hooks a frame, or schedules a ticker, so the whole command
--- surface costs exactly zero while the player is in combat.
--- ==========================================================================
local Commands = MSUF.SlashCommands or {}
MSUF.SlashCommands = Commands
Commands.order = Commands.order or {}
Commands.byWord = Commands.byWord or {}
Commands.external = Commands.external or {}
--- Namespaced mirror of the _G export above; new internal callers should use
--- this instead of the global.
Commands.DoFullReset = Commands.DoFullReset or MSUF_DoFullReset

local COMMAND_GROUPS = { "general", "frames", "profiles", "diagnostics" }
local COMMAND_GROUP_TITLES = {
    general = "General",
    frames = "Frames and Edit Mode",
    profiles = "Profiles and resets",
    diagnostics = "Diagnostics",
}

--- entry = { name, aliases, usage, help, group, dev, run(rest, fullMessage) }
function Commands.Register(entry)
    if type(entry) ~= "table" then return false, "invalid entry" end
    local name = tostring(entry.name or ""):lower()
    if name == "" or type(entry.run) ~= "function" then return false, "invalid command" end
    local words = { name }
    if type(entry.aliases) == "table" then
        for i = 1, #entry.aliases do words[#words + 1] = tostring(entry.aliases[i]):lower() end
    end
    --- Validate before publishing: a half-registered command would answer to
    --- some of its words and fall through to the page/search fallback on others.
    for i = 1, #words do
        if Commands.byWord[words[i]] then return false, "duplicate command word: " .. words[i] end
    end
    entry.name = name
    entry.group = COMMAND_GROUP_TITLES[entry.group] and entry.group or "general"
    entry.usage = entry.usage or ("/msuf " .. name)
    for i = 1, #words do Commands.byWord[words[i]] = entry end
    Commands.order[#Commands.order + 1] = entry
    return true
end

--- Standalone slash commands (/rl and the diagnostics) list themselves from the
--- file that owns them, so a command that ships unloaded never reaches help.
function Commands.RegisterExternal(entry)
    if type(entry) ~= "table" or type(entry.usage) ~= "string" then return false end
    Commands.external[#Commands.external + 1] = entry
    return true
end

function Commands.Get(word)
    return Commands.byWord[tostring(word or ""):lower()]
end

--- Menu2 installs the fallback for bare /msuf, page names, and unknown words.
function Commands.SetFallback(fn)
    if type(fn) ~= "function" then return false end
    Commands.fallback = fn
    return true
end

local function PrintCommandLine(usage, help)
    print("  |cffffff00" .. tostring(usage) .. "|r  " .. Tr(help or ""))
end

function Commands.PrintHelp(includeDev)
    print(Tr("|cff00ff00MSUF commands:|r"))
    local shown = 0
    for groupIndex = 1, #COMMAND_GROUPS do
        local group = COMMAND_GROUPS[groupIndex]
        local header = false
        for i = 1, #Commands.order do
            local entry = Commands.order[i]
            if entry.group == group and (includeDev or not entry.dev) then
                if not header then
                    header = true
                    print("|cff7aa2f7" .. Tr(COMMAND_GROUP_TITLES[group]) .. "|r")
                end
                shown = shown + 1
                PrintCommandLine(entry.usage, entry.help)
            end
        end
    end
    local externalHeader = false
    for i = 1, #Commands.external do
        local entry = Commands.external[i]
        if includeDev or not entry.dev then
            if not externalHeader then
                externalHeader = true
                print("|cff7aa2f7" .. Tr("Other commands") .. "|r")
            end
            shown = shown + 1
            PrintCommandLine(entry.usage, entry.help)
        end
    end
    if not includeDev then
        print(Tr("Type /msuf help all to also list the diagnostic commands."))
    end
    return shown
end

function Commands.Dispatch(msg)
    msg = tostring(msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local word, rest = msg:match("^(%S+)%s*(.-)$")
    local entry = word and Commands.byWord[word:lower()] or nil
    --- Only the command word is lowercased. Arguments keep their original case
    --- because profile names are free text and stored verbatim.
    if entry then return entry.run(rest or "", msg) end
    if type(Commands.fallback) == "function" then return Commands.fallback(msg) end
    Commands.PrintHelp(false)
end

local function MSUF_PrintHelp(includeDev)
    return Commands.PrintHelp(includeDev == true)
end
PublishCompat("MSUF_PrintHelp", MSUF_PrintHelp)

local function MSUF_FrameDebugName(frame)
    if not frame then return "nil" end
    local name = frame.GetName and frame:GetName()
    if type(name) == "string" and name ~= "" then return name end
    return tostring(frame)
end

local function MSUF_SafeGetKeyboardPropagation(frame)
    if not (frame and frame.GetPropagateKeyboardInput) then return nil end
    return frame:GetPropagateKeyboardInput()
end

--- Diagnostic command for stuck movement/keybind reports. It only prints state;
--- it must not change keyboard propagation or frame focus.
local function MSUF_PrintInputDebug()
    print("|cff7aa2f7MSUF INPUT|r keyboard diagnostics")
    print("Bindings: W=" .. tostring(GetBindingAction and GetBindingAction("W") or "?")
        .. " SPACE=" .. tostring(GetBindingAction and GetBindingAction("SPACE") or "?"))

    local focus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus()
    print("Keyboard focus: " .. MSUF_FrameDebugName(focus))

    local st = Optional("MSUF_EditState")
    print("MSUF edit: active=" .. tostring(st and st.active)
        .. " popupOpen=" .. tostring(st and st.popupOpen)
        .. " unit=" .. tostring(st and st.unitKey))

    if type(EnumerateFrames) ~= "function" then
        print("EnumerateFrames unavailable.")
        return
    end

    local found, scanned = 0, 0
    local frame = EnumerateFrames()
    while frame and scanned < 12000 do
        scanned = scanned + 1
        local keyboard = frame.IsKeyboardEnabled and frame:IsKeyboardEnabled()
        if keyboard then
            local shown = (not frame.IsShown) or frame:IsShown()
            local propagate = MSUF_SafeGetKeyboardPropagation(frame)
            if shown or propagate == false then
                found = found + 1
                if found <= 20 then
                    print(string.format("%02d %s shown=%s propagate=%s strata=%s level=%s",
                        found,
                        MSUF_FrameDebugName(frame),
                        tostring(shown),
                        tostring(propagate),
                        tostring(frame.GetFrameStrata and frame:GetFrameStrata() or "?"),
                        tostring(frame.GetFrameLevel and frame:GetFrameLevel() or "?")))
                end
            end
        end
        frame = EnumerateFrames(frame)
    end
    if found == 0 then
        print("No shown keyboard-enabled frames found.")
    elseif found > 20 then
        print("... " .. tostring(found - 20) .. " more keyboard-enabled frames hidden.")
    end
end
--- ==========================================================================
--- Generic command registrations
---
--- Menu-owned commands (edit mode, search, page navigation) are
--- registered from the Options addon's Shell/Menu2/MSUF_Menu2_API.lua, which
--- loads on first configuration demand.
--- ==========================================================================
local function CommandsInCombat()
    return (InCombatLockdown and InCombatLockdown()) and true or false
end

--- One shared accessor, MSUF.GetAddonVersion from Game/Shared/Initialize.lua:
--- the version is resolved once from the TOC this client loaded, so no consumer
--- asks a TOC again.
local function CommandsAddonVersion()
    local getVersion = MSUF.GetAddonVersion
    local version = getVersion()
    if type(version) == "string" and version ~= "" then return version end
    return "unknown"
end

local function CommandsProfileList()
    local list = GetAllProfiles()
    return (type(list) == "table") and list or nil
end

--- Profile names are free text, so a chat argument matches exactly first, then
--- case-insensitively, then by unique prefix. More than one case-insensitive
--- or prefix match must never silently pick one: loading or deleting the
--- wrong profile is a destructive-feeling surprise.
local function CommandsResolveProfile(name)
    local list = CommandsProfileList()
    if not list then return nil, "unavailable" end
    name = tostring(name or "")
    if name == "" then return nil, "empty" end
    local lowered = name:lower()
    local folded, prefix, foldedCount, prefixCount = nil, nil, 0, 0
    for i = 1, #list do
        local candidate = list[i]
        if candidate == name then return candidate end
        local lower = candidate:lower()
        if lower == lowered then
            folded, foldedCount = candidate, foldedCount + 1
        elseif lower:sub(1, #lowered) == lowered then
            prefix, prefixCount = candidate, prefixCount + 1
        end
    end
    if foldedCount > 1 then return nil, "ambiguous" end
    if folded then return folded end
    if prefixCount > 1 then return nil, "ambiguous" end
    if prefix then return prefix end
    return nil, "unknown"
end

local function CommandsProfilesUnavailable()
    print(Tr("|cffff0000MSUF:|r The profile module is not loaded."))
end

--- CommandsResolveProfile for the commands that act on the typed name: when it
--- does not resolve, the reason is reported and nil comes back.
local function CommandsResolveProfileOrReport(rest)
    local name, reason = CommandsResolveProfile(rest)
    if name then return name end
    if reason == "ambiguous" then
        print(string.format(Tr("|cffff0000MSUF:|r '%s' matches more than one profile. Type the full name."), rest))
    elseif reason == "unavailable" then
        CommandsProfilesUnavailable()
    else
        print(string.format(Tr("|cffff0000MSUF:|r Unknown profile '%s'. Type /msuf profile to list them."), rest))
    end
end

Commands.Register({
    name = "help",
    aliases = { "commands" },
    group = "general",
    usage = "/msuf help [all]",
    help = "List every MSUF command that is currently loaded.",
    run = function(rest)
        rest = rest:lower()
        Commands.PrintHelp(rest == "all" or rest == "full" or rest == "dev")
    end,
})

Commands.Register({
    name = "version",
    aliases = { "ver", "status" },
    group = "general",
    usage = "/msuf version",
    help = "Print the addon version, the active profile and the Edit Mode state.",
    run = function()
        local list = CommandsProfileList()
        -- Shell/EditMode/MSUF_EditMode_Movers.lua publishes the Edit Mode state.
        local editing = MSUF.Require("MSUF_IsInEditMode", "Runtime/MSUF_SlashCommands.lua")() == true
        print("|cff00b7ebMSUF|r " .. CommandsAddonVersion())
        print(string.format(Tr("  Profile: %s (%d saved)"),
            tostring(MSUF_ActiveProfile or "?"), list and #list or 0))
        print(string.format(Tr("  Edit Mode: %s - In combat: %s"),
            editing and "|cff73dacaON|r" or "|cfff7768eOFF|r",
            CommandsInCombat() and "|cff73dacaYES|r" or "|cfff7768eNO|r"))
    end,
})

Commands.Register({
    name = "clientinfo",
    aliases = { "client" },
    group = "diagnostics",
    usage = "/msuf clientinfo",
    help = "Print the client, game mode and Blizzard addon facts for a bug report.",
    --- Print-only English, like the login diagnostic it extends: it works in
    --- combat, needs no Options addon and reads no unit data. The facts come
    --- from Game/Shared/Initialize.lua, which every TOC loads first.
    run = function()
        local client = MSUF.Client
        local describe = client.DescribeLines
        local lines = describe()
        print("|cff00b7ebMSUF|r client info")
        for i = 1, #lines do
            print("  " .. tostring(lines[i]))
        end
    end,
})

Commands.Register({
    name = "reload",
    group = "general",
    usage = "/msuf reload",
    help = "Reload the interface, same as /rl.",
    run = function()
        if type(ReloadUI) == "function" then ReloadUI() end
    end,
})

Commands.Register({
    name = "absorb",
    group = "frames",
    usage = "/msuf absorb",
    help = "Toggle the absorb bars on and off.",
    run = function()
        --- The toggle runs the full apply pipeline, which writes layout. The
        --- old routing leaned on Menu2's blanket combat check for this.
        if CommandsInCombat() then
            print(Tr("|cffff0000MSUF:|r Cannot change absorb bars while in combat."))
            return
        end
        MSUF_Chat_RunEnsureDB()
        local db = MSUF_DB
        local g = (type(db) == "table" and type(db.general) == "table") and db.general or nil
        if not g then
            print(Tr("|cffff0000MSUF:|r DB not initialized."))
            return
        end
        g.enableAbsorbBar = not (g.enableAbsorbBar == true)
        g.absorbTextMode = g.enableAbsorbBar and 2 or 1
        g.showTotalAbsorbAmount = false
        MSUF_Chat_RunApplyAllSettings()
        if g.enableAbsorbBar then
            print(Tr("|cff00ff00MSUF:|r Absorb bars ENABLED."))
        else
            print(Tr("|cff00ff00MSUF:|r Absorb bars DISABLED."))
        end
    end,
})

Commands.Register({
    name = "compatsave",
    group = "profiles",
    usage = "/msuf compatsave [off]",
    help = "Save every profile in full 6.50-compatible format at the next logout or reload.",
    run = function(rest)
        rest = rest:lower()
        if rest ~= "" and rest ~= "off" then
            print(Tr("MSUF: Usage: /msuf compatsave [off]."))
            return
        end
        local enabled = rest ~= "off"
        if not MSUF.DefaultsSchema.SetCompatSave(MSUF_GlobalDB, enabled) then return end
        if enabled then
            print(Tr("MSUF: Compatibility save armed: next logout/reload saves ALL profiles in full revision-17 format for unchanged 6.50x."))
            print(Tr("MSUF: Switch versions after that save. Your next 7.0 login resumes sparse saving; /msuf compatsave off cancels."))
        else
            print(Tr("MSUF: Compatibility save off. The next logout or reload uses normal sparse storage."))
        end
    end,
})

do
    local pending = false
    Commands.Register({
        name = "restorebackup",
        group = "profiles",
        usage = "/msuf restorebackup [confirm|cancel]",
        help = "Restore the one-time pre-7.0 account profile safety copy after confirmation.",
        run = function(rest)
            rest = rest:lower()
            if rest == "cancel" then pending = false return end
            if CommandsInCombat() then
                pending = false
                print(Tr("MSUF: Cannot restore the profile safety copy while in combat."))
                return
            end
            if rest == "" then
                if type(MSUF_GlobalDB) ~= "table" or type(MSUF_GlobalDB._pre70ProfileBackup) ~= "table" then
                    print(Tr("MSUF: No pre-7.0 profile safety copy is available."))
                    return
                end
                pending = true
                print(Tr("MSUF: Restore replaces ALL account profiles and character profile bindings. Later edits and profiles will be lost."))
                print(Tr("MSUF: Type /msuf restorebackup confirm to restore the one-time safety copy, or /msuf restorebackup cancel."))
                return
            end
            if rest ~= "confirm" or not pending then
                print(Tr("MSUF: Type /msuf restorebackup first to review and confirm the account profile restore."))
                return
            end
            pending = false
            if MSUF.RestorePre70ProfileBackup() then
                print(Tr("MSUF: Profile safety copy restored. Compatibility save is armed for the next logout/reload; the safety copy is unchanged."))
            else
                print(Tr("MSUF: The profile safety copy could not be restored; no backup data was changed."))
            end
        end,
    })
end

Commands.Register({
    name = "profile",
    aliases = { "profiles" },
    group = "profiles",
    usage = "/msuf profile [name]",
    help = "List your profiles, or save the current settings as a new profile.",
    run = function(rest)
        local list = CommandsProfileList()
        if not list then return CommandsProfilesUnavailable() end
        local active = tostring(MSUF_ActiveProfile or "")
        if rest == "" then
            print(Tr("|cff00b7ebMSUF|r profiles:"))
            for i = 1, #list do
                if list[i] == active then
                    print("  |cff00ff00> " .. list[i] .. "|r")
                else
                    print("    " .. list[i])
                end
            end
            print(Tr("  /msuf load <name> switches profile, /msuf profile <name> saves a new one."))
            return
        end
        --- Saving the current settings copies the active profile (as the menu's
        --- "Copy current profile" does), then switches to the copy. Copying only
        --- copies a table, but the switch runs the full apply pipeline, so the
        --- whole command stays out of combat.
        if CommandsInCombat() then
            print(Tr("|cffff0000MSUF:|r Cannot change profiles while in combat."))
            return
        end
        if CopyProfile(active, rest) then SwitchProfile(rest) end
    end,
})

Commands.Register({
    name = "load",
    aliases = { "use", "switch" },
    group = "profiles",
    usage = "/msuf load <name>",
    help = "Load one of your saved profiles.",
    run = function(rest)
        if rest == "" then
            print(Tr("|cffffcc00MSUF:|r Usage: /msuf load <name>. Type /msuf profile to list them."))
            return
        end
        if CommandsInCombat() then
            print(Tr("|cffff0000MSUF:|r Cannot change profiles while in combat."))
            return
        end
        local name = CommandsResolveProfileOrReport(rest)
        if not name then return end
        if name == MSUF_ActiveProfile then
            print(string.format(Tr("|cffffd700MSUF:|r Profile '%s' is already active."), name))
            return
        end
        SwitchProfile(name)
    end,
})

local MSUF_PendingProfileDelete
Commands.Register({
    name = "delete",
    aliases = { "deleteprofile" },
    group = "profiles",
    usage = "/msuf delete <name>",
    help = "Delete one of your saved profiles. Repeat the command to confirm.",
    run = function(rest)
        if rest == "" then
            print(Tr("|cffffcc00MSUF:|r Usage: /msuf delete <name>. Type /msuf profile to list them."))
            return
        end
        --- Deleting the active profile switches to a survivor, which runs the
        --- apply pipeline, so this is combat-guarded like every profile write.
        if CommandsInCombat() then
            print(Tr("|cffff0000MSUF:|r Cannot change profiles while in combat."))
            return
        end
        local name = CommandsResolveProfileOrReport(rest)
        if not name then return end
        if MSUF_PendingProfileDelete ~= name then
            MSUF_PendingProfileDelete = name
            print(string.format(Tr("|cffffcc00MSUF:|r Repeat |cffffff00/msuf delete %s|r to delete that profile for good."), name))
            return
        end
        MSUF_PendingProfileDelete = nil
        DeleteProfile(name)
    end,
})

Commands.Register({
    name = "reset",
    group = "profiles",
    usage = "/msuf reset",
    help = "Reset all frame positions and visibility to the defaults.",
    run = function()
        if CommandsInCombat() then
            print(Tr("|cffff0000MSUF:|r Cannot reset while in combat."))
            return
        end
        MSUF_Chat_RunEnsureDB()
        local factory = MSUF.Require("MSUF_CreateFactoryDefaultProfile", "Runtime/MSUF_SlashCommands.lua")()
        if type(factory) ~= "table" then
            print(Tr("|cffff0000MSUF:|r Factory defaults are not available; nothing was reset."))
            return
        end
        -- The defaults pass gives every frame its code default where the factory
        -- snapshot has none (Pet Target), exactly as a fresh profile gets it.
        MSUF.Require("MSUF_NormalizeProfileDefaults", "Runtime/MSUF_SlashCommands.lua")(factory, true)
        local db = MSUF_DB
        if db then
            local client = MSUF.Client
            for i = 1, #MSUF_RESET_UNITS do
                local unit = MSUF_RESET_UNITS[i]
                local defaults = type(factory[unit]) == "table" and factory[unit] or {}
                -- A unit this client cannot show (arena on Era and Forever, boss
                -- on Era and TBC) keeps its stored settings.
                if not (client and client.SupportsUnit) or client.SupportsUnit(unit) then
                    db[unit] = db[unit] or {}
                    local t = db[unit]
                    MSUF_ResetCopyKeys(t, defaults, MSUF_RESET_FRAME_KEYS)
                    if MSUF_RESET_GROUP_UNITS[unit] then MSUF_ResetCopyKeys(t, defaults, MSUF_RESET_GROUP_KEYS) end
                    if MSUF_RESET_FORCES_ENABLED[unit] or t.enabled == nil then
                        t.enabled = defaults.enabled == true
                    end
                end
            end
            MSUF_ResetPositionAnchorsToScreen()
        end
        MSUF_Chat_RunApplyAllSettings()
        -- UnitFrames/Engine/MSUF_UF_Factory.lua loads after this file.
        MSUF.Require("MSUF_ForceReanchorAllUnitFrames_Once", "Runtime/MSUF_SlashCommands.lua")()
        local updateFonts = Optional("MSUF_UpdateAllFonts")
        if type(updateFonts) == "function" then
            updateFonts()
        end
        print(Tr("|cff00ff00MSUF:|r Positions and visibility reset to defaults."))
    end,
})

local MSUF_ProfileResetPending = false
Commands.Register({
    name = "default",
    aliases = { "defaults", "resetprofile" },
    group = "profiles",
    usage = "/msuf default [confirm]",
    help = "Reset every setting in the active profile back to the defaults.",
    run = function(rest)
        if CommandsInCombat() then
            print(Tr("|cffff0000MSUF:|r Cannot reset a profile while in combat."))
            return
        end
        local active = tostring(MSUF_ActiveProfile or "")
        if rest:lower() ~= "confirm" then
            MSUF_ProfileResetPending = MSUF.ProfileRuntime.Identity()
            print(string.format(Tr("|cffffcc00MSUF:|r This resets every setting in profile '%s', not just positions."), active))
            print(Tr("|cffffcc00MSUF:|r Type |cffffff00/msuf default confirm|r to go ahead."))
            return
        end
        if not MSUF.ProfileRuntime.IsCurrentIdentity(MSUF_ProfileResetPending) then
            print(Tr("|cffffcc00MSUF:|r Type |cffffff00/msuf default|r first, then confirm it."))
            return
        end
        MSUF_ProfileResetPending = false
        ResetProfile(active ~= "" and active or nil)
    end,
})

--- Should clean this up since we have now a button for full reset.
Commands.Register({
    name = "fullreset",
    group = "profiles",
    usage = "/msuf fullreset [confirm]",
    help = "Delete every MSUF profile and setting on this account.",
    run = function(rest)
        if not MSUF_FullResetPending then
            MSUF_FullResetPending = true
            print(Tr("|cffff0000MSUF WARNING:|r This will delete |cffff0000ALL|r MSUF profiles & settings for this account."))
            print(Tr("|cffffcc00MSUF:|r Type |cffffff00/msuf fullreset confirm|r to stage the reset."))
            print(Tr("|cffffcc00MSUF:|r Then click: MSUF Menu > Advanced > Factory Reset (or type /reload)."))
            return
        end
        if rest:lower() ~= "confirm" then
            MSUF_FullResetPending = false
            print(Tr("|cffffcc00MSUF:|r Full reset cancelled. If you still want it, type:"))
            print("  /msuf fullreset")
            print("  /msuf fullreset confirm")
            print(Tr("  (then /reload OR MSUF Menu > Advanced > Factory Reset)"))
            return
        end
        MSUF_FullResetPending = false
        MSUF_DoFullReset({ skipReload = true })
    end,
})

Commands.Register({
    name = "analytics",
    group = "general",
    --- "/" and not "|" between the choices: the usage is printed inside a
    --- |cRRGGBB colour block and a stray pipe starts an escape sequence there.
    usage = "/msuf analytics on/off/status",
    help = "Turn the Wago Analytics beta telemetry on or off.",
    run = function(rest)
        -- The telemetry module is optional by design; say so when it is absent.
        local handleSlash = MSUF.Optional("MSUF_Analytics_HandleSlash")
        if handleSlash then
            handleSlash(rest)
        else
            print(Tr("|cffff0000MSUF:|r Analytics module not loaded."))
        end
    end,
})

Commands.Register({
    name = "gfhoverdebug",
    group = "diagnostics",
    dev = true,
    usage = "/msuf gfhoverdebug on/off/status",
    help = "Debug the group-frame hover and tooltip paths.",
    run = function(rest)
        local arg = rest:lower()
        if arg == "" or arg == "toggle" then
            Debug.gfHover = not (Debug.gfHover == true)
        elseif arg == "on" then
            Debug.gfHover = true
        elseif arg == "off" then
            Debug.gfHover = false
        elseif arg == "status" then
            --- no-op, only print below
        else
            print(Tr("|cffff0000MSUF:|r Usage: /msuf gfhoverdebug on|off|status"))
            return
        end
        print(string.format("|cff7aa2f7MSUF|r: Group-frame hover debug is %s.", Debug.gfHover == true and "|cff73dacaON|r" or "|cfff7768eOFF|r"))
    end,
})

Commands.Register({
    name = "inputdebug",
    group = "diagnostics",
    dev = true,
    usage = "/msuf inputdebug",
    help = "Print the keyboard-capture frames for movement-lock diagnosis.",
    run = function()
        MSUF_PrintInputDebug()
    end,
})

Commands.Register({
    name = "castdebug",
    group = "diagnostics",
    dev = true,
    usage = "/msuf castdebug",
    help = "Toggle player cast-event and interrupt-feedback diagnostics.",
    run = function()
        local enabled = MSUF.Castbars.Player.ToggleCastDebug()
        print("MSUF castdebug: " .. (enabled and "ON" or "OFF"))
    end,
})

--- The old "!msuf help" chat trigger is gone: it kept 12 CHAT_MSG_* events
--- registered for the whole session (every trade/guild/say line paid string
--- work) to duplicate what /msuf help already does.
SLASH_MIDNIGHTSUF1 = "/msufold"
--- Kernel/MSUF_OptionsLoader.lua publishes Commands.Route (the /msuf router), so
--- menu-bound commands leave a macro click before Options loads or builds.
SlashCmdList["MIDNIGHTSUF"] = function(msg)
    local route = Commands.Route
    if route then return route(msg) end
    return Commands.Dispatch(msg)
end
--- "/rl" is a shared convenience token rather than ours: ElvUI and others
--- register it under their own SlashCmdList key, so a second claim does not
--- collide at the key level and both survive until Blizzard folds every SLASH_*
--- token into hash_SlashCmdList. There the last key walked wins, and that walk
--- is unordered, so the reload command would belong to whichever addon the hash
--- happened to reach last. Claim the token only while it is still free.
--- Deliberately a plain table read on the load path: the command surface has to
--- stay inert (no frame, no event, no ticker -- slash_command_registry_smoke).
local function SlashTokenClaimed(token)
    local hash = hash_SlashCmdList
    if type(hash) == "table" and hash[token] ~= nil then
        return true
    end
    local list = SlashCmdList
    if type(list) ~= "table" then
        return false
    end
    -- Blizzard wipes SlashCmdList into a proxy on each hash import, so this walk
    -- sees exactly the registrations made since then -- which is where a
    -- competing addon's "/rl" lives when it loaded ahead of MSUF.
    for key in pairs(list) do
        local index = 1
        local tag = _G["SLASH_" .. key .. index]
        while type(tag) == "string" do
            if tag:upper() == token then
                return true
            end
            index = index + 1
            tag = _G["SLASH_" .. key .. index]
        end
    end
    return false
end

if not SlashTokenClaimed("/RL") then
    SLASH_MSUFRELOADUI1 = "/rl"
    SlashCmdList["MSUFRELOADUI"] = function()
        if type(ReloadUI) == "function" then
            ReloadUI()
        end
    end
end
--- Listed either way: when the token was already taken the other addon still
--- reloads the interface, so the help entry stays truthful.
Commands.RegisterExternal({ usage = "/rl", help = "Reload the interface." })
