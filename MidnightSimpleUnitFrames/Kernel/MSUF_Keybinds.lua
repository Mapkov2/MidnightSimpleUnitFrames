--- Kernel/MSUF_Keybinds.lua
--- Keybinding support: binding display names, the Bindings.xml entry points
--- (MSUF_Keybind_*), the managed-binding API used by the options menu and the
--- observational SavedVariables mirror of the live binding set.
---
--- Bindings.xml is auto-discovered by WoW (NOT in the TOC) and calls the
--- MSUF_Keybind_* globals defined here. Loads right after MSUF_Util.lua.

local addonName, MSUF = ...
MSUF = MSUF or _G.MSUF_NS or _G.MSUF or {}
local ExportPublic = MSUF.ExportPublic

local type, select = type, select
local CreateFrame = CreateFrame
local InCombatLockdown, UIParent, RegisterAttributeDriver = InCombatLockdown, UIParent, RegisterAttributeDriver
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Kernel/MSUF_Keybinds.lua")

-- A hardware CLICK binding must reach a secure action directly. Calling Click
-- or UnitPopup_OpenMenu from a Lua binding loses that secure input path; using
-- the live unit frame can also run a click-casting provider's replacement.
local UnitMenus = {
    TargetBinding = "CLICK MSUF_UnitMenuTarget:LeftButton",
    PlayerBinding = "CLICK MSUF_UnitMenuPlayer:LeftButton",
}
MSUF.UnitMenus = UnitMenus

function UnitMenus.Initialize()
    if UnitMenus.Target or InCombatLockdown() then return end
    local function Button(name, unit)
        -- Create without a parent to avoid Forever's SmartNavigation rescan.
        local button = PixelLayoutRegion(CreateFrame("Button", name, nil, "SecureActionButtonTemplate"))
        button:SetParent(UIParent)
        button:SetSize(1, 1)
        button:SetPoint("CENTER", UIParent, "CENTER")
        button:EnableMouse(false)
        button:SetAttribute("type", "togglemenu")
        button:SetAttribute("unit", unit)
        button:SetAttribute("useOnKeyDown", false)
        button:RegisterForClicks("AnyDown", "AnyUp")
        return button
    end
    UnitMenus.Target = Button("MSUF_UnitMenuTarget", "target")
    UnitMenus.Player = Button("MSUF_UnitMenuPlayer", "player")
    RegisterAttributeDriver(UnitMenus.Target, "unit", "[@target,exists] target; player")
end

--- Keybinding support (Bindings.xml auto-discovered by WoW, NOT in TOC).
--- The menu language is known only once the saved locale is read at
--- ADDON_LOADED, so the translated labels are set again then. Every binding's
--- category is "BINDING_HEADER_MSUF_HEADER": the key binding UI of every client
--- shows the global of that name. "Toggle" names a switch, "Open" a window.
local function ApplyBindingLabels()
    local translate = MSUF.Translate
    BINDING_HEADER_MSUF_HEADER = translate("Midnight Simple Unit Frames (MSUF)")
    BINDING_NAME_MSUF_TOGGLE_OPTIONS = translate("Open MSUF")
    BINDING_NAME_MSUF_TOGGLE_EDITMODE = translate("Toggle Edit Mode")
    local variantLabel = translate("Toggle profile variant %d")
    _G.BINDING_NAME_MSUF_VARIANT_1 = variantLabel:format(1)
    _G.BINDING_NAME_MSUF_VARIANT_2 = variantLabel:format(2)
    _G.BINDING_NAME_MSUF_VARIANT_3 = variantLabel:format(3)
    _G.BINDING_NAME_MSUF_VARIANT_4 = variantLabel:format(4)
    _G.BINDING_NAME_MSUF_VARIANT_5 = variantLabel:format(5)
    _G.BINDING_NAME_MSUF_VARIANT_6 = variantLabel:format(6)
    _G.BINDING_NAME_MSUF_VARIANT_7 = variantLabel:format(7)
    _G.BINDING_NAME_MSUF_VARIANT_8 = variantLabel:format(8)
    BINDING_NAME_MSUF_PRIORITY_TOGGLE = translate("Toggle pin on hovered group member")
    _G["BINDING_NAME_CLICK MSUF_UnitMenuTarget:LeftButton"] = translate("Open target menu (self without a target)")
    _G["BINDING_NAME_CLICK MSUF_UnitMenuPlayer:LeftButton"] = translate("Open player menu")
end
ApplyBindingLabels()
MSUF.RegisterLocaleCallback("MSUF_Keybinds", ApplyBindingLabels)
local MSUF_BINDING_COMMANDS = {
    "MSUF_TOGGLE_OPTIONS",
    "MSUF_TOGGLE_EDITMODE",
    "MSUF_PRIORITY_TOGGLE",
}
local MSUF_MANAGED_BINDING_COMMANDS = {}
for i = 1, #MSUF_BINDING_COMMANDS do
    MSUF_MANAGED_BINDING_COMMANDS[MSUF_BINDING_COMMANDS[i]] = true
end

local function MSUF_EnsureGlobalBindingState()
    ExportPublic("MSUF_GlobalDB", _G.MSUF_GlobalDB or {})
    local gdb = _G.MSUF_GlobalDB
    gdb.global = gdb.global or {}
    gdb.global.bindings = gdb.global.bindings or {}
    gdb.global.bindings.commands = gdb.global.bindings.commands or {}
    return gdb.global.bindings.commands
end

local function MSUF_GetBindingKeysForCommand(command)
    local keys = {}
    if type(command) ~= "string" or command == "" or type(_G.GetBindingKey) ~= "function" then
        return keys
    end

    local seen = {}
    local count = select("#", _G.GetBindingKey(command))
    for i = 1, count do
        local key = select(i, _G.GetBindingKey(command))
        if type(key) == "string" and key ~= "" and not seen[key] then
            seen[key] = true
            keys[#keys + 1] = key
        end
    end

    table.sort(keys)
    return keys
end

local function MSUF_CopyBindingKeys(keys)
    local out = {}
    if type(keys) ~= "table" then return out end

    local seen = {}
    for i = 1, #keys do
        local key = keys[i]
        if type(key) == "string" and key ~= "" and not seen[key] then
            seen[key] = true
            out[#out + 1] = key
        end
    end

    table.sort(out)
    return out
end

local function MSUF_BindingListsEqual(a, b)
    a = MSUF_CopyBindingKeys(a)
    b = MSUF_CopyBindingKeys(b)
    if #a ~= #b then return false end
    for i = 1, #a do
        if a[i] ~= b[i] then return false end
    end
    return true
end

local function MSUF_GetStoredBindingKeys(command)
    local commands = MSUF_EnsureGlobalBindingState()
    return MSUF_CopyBindingKeys(commands[command])
end

local function MSUF_SetStoredBindingKeys(command, keys)
    if type(command) ~= "string" or command == "" then return end
    local commands = MSUF_EnsureGlobalBindingState()
    commands[command] = MSUF_CopyBindingKeys(keys)
end

local function MSUF_SyncCurrentBindingsIntoGlobalStore()
    for i = 1, #MSUF_BINDING_COMMANDS do
        local command = MSUF_BINDING_COMMANDS[i]
        local liveKeys = MSUF_GetBindingKeysForCommand(command)
        if not MSUF_BindingListsEqual(liveKeys, MSUF_GetStoredBindingKeys(command)) then
            MSUF_SetStoredBindingKeys(command, liveKeys)
        end
    end
end

local BlockConfigCombatLocked = MSUF.Require("MSUF_BlockConfigCombatLocked", "Kernel/MSUF_Keybinds.lua")
local optionsOpenPending = false
local optionsOpenPage, optionsAfterOpen, optionsFocus, optionsSession

-- A cancelled deep link must not steer the next ordinary page open. A newer
-- edit may already own the focus request, even on the same page.
local function CancelFocus(request)
    if request and not request.consumed and MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest == request then
        ExportPublic("MSUF_EM2_MenuFocusRequest", nil)
    end
    return false
end

local function CancelLauncherOpen()
    optionsOpenPending = false
    local focus = optionsFocus
    optionsOpenPage, optionsAfterOpen, optionsFocus = nil, nil, nil
    return CancelFocus(focus)
end

local function QueueLauncherOpen(callback)
    local timer = _G.C_Timer
    if not (timer and timer.After) then return false end
    optionsOpenPending = true
    timer.After(0, callback)
    return true
end

local function OpenLoadedOptionsFromLauncher()
    -- A direct visit supersedes the queued launcher even if it already closed.
    local menu = MSUF.MSUF2
    if optionsOpenPending and menu and menu._msuf2MenuSessionSerial ~= optionsSession then return CancelLauncherOpen() end
    optionsOpenPending = false
    -- Check again after each yield, including the combat-start event race.
    if BlockConfigCombatLocked() then return CancelLauncherOpen() end
    local open = MSUF.PublicGlobals.MSUF_OpenStandaloneOptionsWindow
    if type(open) ~= "function" then return CancelLauncherOpen() end
    -- Even with Options preloaded, building the skinned shell can leave
    -- too little script time for OnShow's complete undo snapshot. Keep
    -- the shell hidden and the request replaceable until the next turn.
    if menu and not menu.frame and menu.PrepareLauncherWindow then
        menu.PrepareLauncherWindow()
        if menu.frame and QueueLauncherOpen(OpenLoadedOptionsFromLauncher) then return true end
    end
    local pageKey, afterOpen, focus = optionsOpenPage, optionsAfterOpen, optionsFocus
    optionsOpenPage, optionsAfterOpen, optionsFocus = nil, nil, nil
    local result = open(pageKey)
    if result == false then return CancelFocus(focus) end
    if afterOpen then afterOpen() end
    return result
end

-- Game Menu and keybind share the same demand load, hidden build and open.
-- Blizzard_FrameXML/Mainline/AlertFrames.lua (upstream/forever) also uses
-- C_Timer.After(0, ...) for work deferred until the first rendered frame.
function MSUF.OpenOptionsFromLauncher(pageKey, afterOpen)
    if optionsOpenPending then CancelFocus(optionsFocus) end
    local focus = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    optionsFocus = type(focus) == "table" and focus.explicit and focus.pageKey == pageKey and focus or nil
    optionsOpenPage, optionsAfterOpen = pageKey, afterOpen
    optionsSession = MSUF.MSUF2 and MSUF.MSUF2._msuf2MenuSessionSerial
    if optionsOpenPending then return true end
    local isLoaded = MSUF.PublicGlobals.MSUF_IsOptionsLoaded
    local ensureLoaded = MSUF.PublicGlobals.MSUF_EnsureOptionsLoaded
    if type(isLoaded) == "function" and isLoaded() ~= true
        and type(ensureLoaded) == "function" then
        if ensureLoaded("MSUF_OpenStandaloneOptionsWindow") ~= true then return CancelLauncherOpen() end
        if QueueLauncherOpen(OpenLoadedOptionsFromLauncher) then return true end
    end
    return OpenLoadedOptionsFromLauncher()
end

--- Kernel/MSUF_OptionsLoader.lua publishes the options entry points as cold
--- forwarders until the load-on-demand menu replaces them, so the window
--- controls exist whenever a key is pressed.
function MSUF_Keybind_ToggleOptions()
    local win = MSUF.PublicGlobals.MSUF_StandaloneOptionsWindow
    if win and win.IsShown and win:IsShown() then
        if MSUF.PublicGlobals.MSUF_HideStandaloneOptionsWindow then
            MSUF.PublicGlobals.MSUF_HideStandaloneOptionsWindow()
        elseif win.Hide then
            win:Hide()
        end
    else
        MSUF.OpenOptionsFromLauncher()
    end
end

--- Shell/EditMode (every core TOC) publishes the entry point after this file
--- loads, so it is resolved when the key is pressed.
function MSUF_Keybind_ToggleEditMode()
    local st = _G.MSUF_EditState
    local nextActive = true
    if st and st.active ~= nil then
        nextActive = not st.active
    end
    MSUF.Require("MSUF_SetMSUFEditModeDirect", "Kernel/MSUF_Keybinds.lua")(nextActive, nil)
end

local function MSUF_SaveCurrentBindings()
    if type(_G.SaveBindings) ~= "function" then return end
    local set = type(_G.GetCurrentBindingSet) == "function" and _G.GetCurrentBindingSet() or 1
    _G.SaveBindings(set)
end

local function MSUF_GetManagedBindingKeys(command)
    if not MSUF_MANAGED_BINDING_COMMANDS[command] then return {} end
    return MSUF_GetBindingKeysForCommand(command)
end
ExportPublic("MSUF_GetManagedBindingKeys", MSUF_GetManagedBindingKeys)

local function MSUF_SetManagedBinding(command, key, replaceConflict)
    if not MSUF_MANAGED_BINDING_COMMANDS[command] then return false, "INVALID_COMMAND" end
    if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() then
        return false, "COMBAT"
    end
    key = type(key) == "string" and key:upper() or nil
    if not key or key == "" then return false, "INVALID_KEY" end
    if type(_G.SetBinding) ~= "function" then return false, "UNAVAILABLE" end
    local action = type(_G.GetBindingAction) == "function" and _G.GetBindingAction(key) or nil
    if type(action) == "string" and action ~= "" and action ~= command and replaceConflict ~= true then
        return false, "CONFLICT", action
    end
    local live = MSUF_GetBindingKeysForCommand(command)
    if _G.SetBinding(key, command) == false then return false, "SET_FAILED" end
    local cleared = {}
    for i = 1, #live do
        local oldKey = live[i]
        if oldKey ~= key then
            if _G.SetBinding(oldKey) == false then
                for j = 1, #cleared do _G.SetBinding(cleared[j], command) end
                if action and action ~= "" and action ~= command then
                    _G.SetBinding(key, action)
                elseif action ~= command then
                    _G.SetBinding(key)
                end
                return false, "CLEAR_FAILED", oldKey
            end
            cleared[#cleared + 1] = oldKey
        end
    end
    MSUF_SetStoredBindingKeys(command, { key })
    MSUF_SaveCurrentBindings()
    return true
end
ExportPublic("MSUF_SetManagedBinding", MSUF_SetManagedBinding)

local function MSUF_ClearManagedBinding(command)
    if not MSUF_MANAGED_BINDING_COMMANDS[command] then return false, "INVALID_COMMAND" end
    if type(_G.InCombatLockdown) == "function" and _G.InCombatLockdown() then
        return false, "COMBAT"
    end
    if type(_G.SetBinding) ~= "function" then return false, "UNAVAILABLE" end
    local live = MSUF_GetBindingKeysForCommand(command)
    local cleared = {}
    for i = 1, #live do
        local key = live[i]
        if _G.SetBinding(key) == false then
            for j = 1, #cleared do _G.SetBinding(cleared[j], command) end
            return false, "CLEAR_FAILED", key
        end
        cleared[#cleared + 1] = key
    end
    MSUF_SetStoredBindingKeys(command, {})
    MSUF_SaveCurrentBindings()
    return true
end
ExportPublic("MSUF_ClearManagedBinding", MSUF_ClearManagedBinding)

--- Group frames (every core TOC) publish the toggle after this file loads.
function MSUF_Keybind_TogglePriorityFrame()
    return MSUF.Require("MSUF_GF_ToggleHoveredPriority", "Kernel/MSUF_Keybinds.lua")()
end

do
    local f = CreateFrame("Frame")
    f:RegisterEvent("PLAYER_LOGIN")
    f:RegisterEvent("UPDATE_BINDINGS")
    f:RegisterEvent("PLAYER_REGEN_ENABLED")
    f:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_LOGIN" or event == "PLAYER_REGEN_ENABLED" then
            UnitMenus.Initialize()
        end
        if event == "PLAYER_LOGIN" or event == "UPDATE_BINDINGS" then
            -- WoW owns the active account/character binding set. Keep the
            -- SavedVariables copy observational only: replaying account-wide
            -- MSUF keys here can steal spell/action bindings on another
            -- character when both use the same physical key. Explicit menu
            -- changes still use the conflict-aware managed-binding functions.
            MSUF_SyncCurrentBindingsIntoGlobalStore()
        end
    end)
end
