--- Menu2 key capture button: shows the keys of one MSUF command and takes a new one from the keyboard, the mouse, the
--- wheel or a gamepad. Priority Frames and Miscellaneous > Key bindings use it; Kernel/MSUF_Keybinds.lua owns the keys.
local _, MSUF = ...
local M = MSUF.MSUF2
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_KeyBinding.lua"
-- Required here at load, resolved through MSUF.Require when called so a hook installed on one later still applies.
M.RequireGlobals(FILE, {
    "MSUF_GetManagedBindingKeys",
    "MSUF_SetManagedBinding",
    "MSUF_ClearManagedBinding",
})

local T = M.Theme
local Tr = M.Tr

--- The name the game shows for a command: Kernel/MSUF_Keybinds.lua names MSUF's own.
function M.KeyBindingLabel(command)
    return _G["BINDING_NAME_" .. command] or command
end

-- Blizzard's generic confirmation (M.ShowPrompt); nothing is written to
-- StaticPopupDialogs.
local function ShowConflictPrompt(fullKey, action, commit)
    M.ShowPrompt("MSUF2_KEY_BINDING_CONFLICT", {
        text = string.format(Tr("%s is currently bound to %s. Replace that binding?"),
            GetBindingText(fullKey), M.KeyBindingLabel(action)),
        accept = ACCEPT or Tr("Replace"),
        cancel = CANCEL or Tr("Cancel"),
        onAccept = function() commit(fullKey, true) end,
    })
end

local function ShowFailure(code)
    M.ShowStatusFeedback(code == "COMBAT" and "Keybindings cannot be changed during combat."
        or "Could not update that keybinding.", "danger", 1.8)
end

-- Ends the capture of the one button that listens for a key.
local stopCapture
-- The input scripts exist only while the button listens for a key, as on Blizzard's page: setting one turns its input
-- on, and an idle row would keep the player's keys and the wheel from the game and the page.
local function SetKeyCapture(button, onKey, onWheel)
    button:SetScript("OnKeyDown", onKey)
    button:SetScript("OnGamePadButtonDown", onKey)
    button:SetScript("OnMouseWheel", onWheel)
    local on = onKey ~= nil
    button:EnableKeyboard(on)
    button:EnableMouseWheel(on)
    button:EnableGamePadButton(on)
end
-- WoW Forever's menu navigation (Game/Forever/PadNavigation.lua) would keep the button to bind for itself.
local function PausePadNavigation(on)
    local navigation = MSUF.PadNavigation
    if navigation then navigation.SetPaused(on) end
end

--- label names the command in the menu search. changed(reason) runs after a key was set ("set", "replaced") or
--- cleared ("cleared").
function M.BuildKeyBindingButton(ctx, parent, command, label, width, changed)
    local button = T.Button(parent, "Not bound", width, 26)
    button._msuf2StableSearchLabel = label
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    -- A captured key stays here: Escape ends the capture, not the menu.
    button:SetPropagateKeyboardInput(false)
    -- Two long keys end at the button's edge.
    local text = button._msuf2Label
    text:ClearAllPoints()
    text:SetPoint("LEFT", button, "LEFT", 8, 0)
    text:SetPoint("RIGHT", button, "RIGHT", -8, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)

    local listening = false
    -- Keys runs on every page refresh (RefreshLabel): resolve the provider exactly once.
    local getKeys
    local function Keys()
        getKeys = getKeys or MSUF.Require("MSUF_GetManagedBindingKeys", FILE)
        return getKeys(command)
    end
    local function RefreshLabel()
        if listening then return end
        local keys = Keys()
        for i = 1, #keys do keys[i] = GetBindingText(keys[i]) end
        button:SetText(keys[1] and table.concat(keys, ", ") or Tr("Not bound"), true)
    end
    local function StopListening()
        if not listening then return end
        listening, stopCapture = false, nil
        SetKeyCapture(button)
        PausePadNavigation(false)
        RefreshLabel()
    end
    local function ClearBinding()
        if stopCapture then stopCapture() end
        if not Keys()[1] then return end
        local ok, code = MSUF.Require("MSUF_ClearManagedBinding", FILE)(command)
        RefreshLabel()
        if ok then changed("cleared") else ShowFailure(code) end
    end
    local function ApplyKey(key, replaceConflict)
        local ok, code, action = MSUF.Require("MSUF_SetManagedBinding", FILE)(command, key, replaceConflict == true)
        RefreshLabel()
        if ok then
            changed(replaceConflict and "replaced" or "set")
        elseif code == "CONFLICT" then
            ShowConflictPrompt(key, action, ApplyKey)
        else
            ShowFailure(code)
        end
    end
    local function CommitKey(input)
        -- Start on a gamepad is its Escape.
        if input == "ESCAPE" or input == "PADFORWARD" then return StopListening() end
        local key = GetConvertedKeyOrButton(input)
        if IsKeyPressIgnoredForBinding(key) then return end
        key = CreateKeyChordStringUsingMetaKeyState(key)
        if key == "BACKSPACE" or key == "DELETE" then return ClearBinding() end
        StopListening()
        ApplyKey(key)
    end
    local function OnKey(_, key) CommitKey(key) end
    local function OnWheel(_, delta) CommitKey(delta >= 0 and "MOUSEWHEELUP" or "MOUSEWHEELDOWN") end
    local function BeginListening()
        if stopCapture then stopCapture() end
        listening, stopCapture = true, StopListening
        button:SetText("Press a key...")
        SetKeyCapture(button, OnKey, OnWheel)
        PausePadNavigation(true)
    end

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            ClearBinding()
        elseif listening then
            StopListening()
        else
            BeginListening()
        end
    end)
    button:HookScript("OnMouseDown", function(_, mouseButton)
        if listening and mouseButton ~= "LeftButton" and mouseButton ~= "RightButton" then CommitKey(mouseButton) end
    end)
    button:HookScript("OnHide", StopListening)
    M.TrackRefresh(ctx, RefreshLabel)
    return button
end
