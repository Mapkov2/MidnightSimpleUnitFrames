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
--- ADDON_LOADED, so the translated labels are set again then. Bindings.xml hides
--- every command from the game's own key binding page; the labels name them on
--- Miscellaneous > Key bindings and in the game's message about a replaced key.
--- "Toggle" names a switch, "Open" a window.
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
-- The commands whose keys MSUF_GlobalDB mirrors.
local MSUF_MIRRORED_COMMANDS = {
    "MSUF_TOGGLE_OPTIONS",
    "MSUF_TOGGLE_EDITMODE",
    "MSUF_PRIORITY_TOGGLE",
}
-- The sections of Miscellaneous that set keys: { id, title, commands in menu order }.
local MSUF_MANAGED_BINDING_COMMANDS = {}
MSUF.KeyBindingGroups = {}
--- Gives the commands of a Bindings.xml their section and lets the menu set their keys. The Suite adds its own.
function MSUF.AddKeyBindings(id, title, commands)
    MSUF.KeyBindingGroups[#MSUF.KeyBindingGroups + 1] = { id = id, title = title, commands = commands }
    for i = 1, #commands do MSUF_MANAGED_BINDING_COMMANDS[commands[i]] = true end
end
MSUF.AddKeyBindings("misc_key_bindings", "Key bindings", {
    "MSUF_TOGGLE_OPTIONS",
    "MSUF_TOGGLE_EDITMODE",
    UnitMenus.TargetBinding,
    UnitMenus.PlayerBinding,
    "MSUF_PRIORITY_TOGGLE",
    "MSUF_VARIANT_1",
    "MSUF_VARIANT_2",
    "MSUF_VARIANT_3",
    "MSUF_VARIANT_4",
    "MSUF_VARIANT_5",
    "MSUF_VARIANT_6",
    "MSUF_VARIANT_7",
    "MSUF_VARIANT_8",
})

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
    local function Collect(...)
        for i = 1, select("#", ...) do
            local key = select(i, ...)
            if type(key) == "string" and key ~= "" and not seen[key] then
                seen[key] = true
                keys[#keys + 1] = key
            end
        end
    end
    Collect(_G.GetBindingKey(command))
    -- Forever returns gamepad keys only for their own key mode (Game/Forever/PadUnitMenu.lua).
    if MSUF.Client.IsForever then Collect(_G.GetBindingKey(command, 1)) end

    table.sort(keys)
    return keys
end

-- "PAD1", "ALT-PADRSTICK"; never "NUMPAD1".
local function MSUF_IsGamepadKey(key)
    return key:find("^PAD") ~= nil or key:find("-PAD", 1, true) ~= nil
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
    for i = 1, #MSUF_MIRRORED_COMMANDS do
        local command = MSUF_MIRRORED_COMMANDS[i]
        local liveKeys = MSUF_GetBindingKeysForCommand(command)
        if not MSUF_BindingListsEqual(liveKeys, MSUF_GetStoredBindingKeys(command)) then
            MSUF_SetStoredBindingKeys(command, liveKeys)
        end
    end
end

local BlockConfigCombatLocked = MSUF.Require("MSUF_BlockConfigCombatLocked", "Kernel/MSUF_Keybinds.lua")
-- SpinnerTemplate owns a repeating native rotation and stops it on hide.
-- The launch panel must work before Options or its theme have loaded.
local Loading = {}
MSUF.OptionsLoading = Loading

local function CreateLoadingPanel()
    local panel = CreateFrame("Frame", nil, UIParent)
    panel:Hide()
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetPoint("CENTER")
    local background = panel:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints(panel)
    background:SetColorTexture(0.025, 0.045, 0.075, 0.96)
    local spinner = CreateFrame("Frame", nil, panel, "SpinnerTemplate")
    spinner:SetSize(38, 38)
    spinner:SetPoint("LEFT", panel, "LEFT", 12, 0)
    local label = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:SetPoint("LEFT", spinner, "RIGHT", 10, 0)
    label:SetText(MSUF.Translate("Loading MSUF menu..."))
    panel:SetSize(label:GetStringWidth() + 80, 60)
    return panel
end

local loadingPanel, pendingOpen

-- A cancelled deep link must not steer the next ordinary page open. A newer
-- edit may already own the focus request, even on the same page.
local function CancelFocus(request)
    if request and not request.consumed and MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest == request then
        ExportPublic("MSUF_EM2_MenuFocusRequest", nil)
    end
    return false
end

local function FinishOpen(request)
    if pendingOpen == request then pendingOpen = nil end
    if not pendingOpen and loadingPanel then loadingPanel:Hide() end
    if not request.opened then CancelFocus(request.focus) end
    if request.shown and not pendingOpen then
        local menu = MSUF.MSUF2
        local frame = menu.frame
        if not menu.activeKey and frame:IsShown() and not frame._msuf2Minimized then
            menu.HideSlashMenuAndMinibar(frame)
        end
    end
end

local function OpenWindow(pageKey, afterOpen, focus)
    local open = MSUF.PublicGlobals.MSUF_OpenStandaloneOptionsWindow
    if type(open) ~= "function" then return CancelFocus(focus) end
    local result = open(pageKey)
    if result == false then return CancelFocus(focus) end
    if afterOpen then afterOpen() end
    return result
end

-- A new visit, close or click on the visible rail wins over a queued page.
local function VisitInterrupted(request, menu)
    return request.session ~= menu._msuf2MenuSessionSerial
        or request.shown and (menu.activeKey or not menu.frame:IsShown() or menu.frame._msuf2Minimized)
end

-- Keep the load, hidden build and first show in separate turns. A slash
-- macro also needs to leave the secure click before it can load Options.
local function AdvanceOpen(request)
    local menu = MSUF.MSUF2
    if VisitInterrupted(request, menu) then return end
    if BlockConfigCombatLocked() then return end
    if request.paint then
        request.paint = nil
        return true
    end
    local api = MSUF.PublicGlobals
    if not api.MSUF_IsOptionsLoaded() then
        local reason = request.message and "slash:/msuf" or "MSUF_OpenStandaloneOptionsWindow"
        return api.MSUF_EnsureOptionsLoaded(reason) == true
    end
    if request.window and not menu.frame then
        request.reveal = menu.PrepareLauncherWindow()
        return true
    end
    if request.window and request.reveal then
        request.reveal, request.shown = nil, true
        -- In Edit Mode the window shares the indicator's FULLSCREEN_DIALOG strata.
        loadingPanel:SetFrameLevel(menu.MENU_POPUP_FRAME_LEVEL)
        menu.ShowLauncherWindow()
        request.session = menu._msuf2MenuSessionSerial
        return menu.frame:IsShown()
    end
    -- A completion callback can issue another request of its own.
    pendingOpen = nil
    if request.message then
        request.opened = MSUF.SlashCommands.Dispatch(request.message) ~= false
    else
        request.opened = OpenWindow(request.pageKey, request.afterOpen, request.focus) ~= false
    end
end

-- RunEach passes a raised error to the client. Only a returned step can
-- request another turn, so a failed load or build releases the indicator.
local ONE = { true }
local function OpenTurn(_, _, request)
    request.more = AdvanceOpen(request)
end

local function ResumeOpen()
    local request = pendingOpen
    if not request then return end
    request.more = nil
    MSUF.RunEach(ONE, OpenTurn, request)
    if request.more then
        C_Timer.After(0, ResumeOpen)
    else
        FinishOpen(request)
    end
end

local function QueueOpen(pageKey, afterOpen, focus, message, window)
    local request = pendingOpen
    local scheduled = request ~= nil
    if request then
        if request.focus ~= focus then CancelFocus(request.focus) end
        if VisitInterrupted(request, MSUF.MSUF2) then
            request.reveal, request.shown = nil, nil
        end
    else
        request = {}
        pendingOpen = request
    end
    request.session = MSUF.MSUF2._msuf2MenuSessionSerial
    request.pageKey, request.afterOpen, request.focus = pageKey, afterOpen, focus
    request.message = message
    if window and not request.window then
        if not loadingPanel then loadingPanel = CreateLoadingPanel() end
        loadingPanel:Show()
        request.paint = true
    elseif not window and request.window then
        loadingPanel:Hide()
        request.paint = nil
    end
    request.window = window
    if not scheduled then C_Timer.After(0, ResumeOpen) end
    return true
end

function Loading.QueueSlash(message, window)
    return QueueOpen(nil, nil, nil, message, window)
end

function MSUF.OpenOptionsFromLauncher(pageKey, afterOpen)
    local focus = MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest
    focus = type(focus) == "table" and focus.explicit and focus.pageKey == pageKey and focus or nil
    if BlockConfigCombatLocked() then return CancelFocus(focus) end
    local menu, api = MSUF.MSUF2, MSUF.PublicGlobals
    if pendingOpen or not menu.frame then return QueueOpen(pageKey, afterOpen, focus, nil, true) end
    -- Keep the established synchronous refusal for an unavailable mounted menu.
    if not api.MSUF_IsOptionsLoaded() then
        if not api.MSUF_EnsureOptionsLoaded("MSUF_OpenStandaloneOptionsWindow") then return CancelFocus(focus) end
        return QueueOpen(pageKey, afterOpen, focus, nil, true)
    end
    return OpenWindow(pageKey, afterOpen, focus)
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
        -- A keyboard key and a gamepad button can both hold the command.
        if oldKey ~= key and MSUF_IsGamepadKey(oldKey) == MSUF_IsGamepadKey(key) then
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
            if MSUF.Lifecycle.Bound and _G.MSUF_GlobalDB then MSUF_SyncCurrentBindingsIntoGlobalStore() end
        end
    end)
end
