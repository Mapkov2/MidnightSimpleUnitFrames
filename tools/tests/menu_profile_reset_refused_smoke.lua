-- A profile reset the core refuses (here: a profile variant is being recorded) changes nothing in the menu either: the page
-- reset reports failure, the undo history stays and no "The profile reset" reload prompt is shown.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeCore = MenuWorld.InstallNativeUnitInputs })
local M, core = mw.M, mw.core
assert(M.Open("home"))
mw:RunTimers()
local cleared, prompts, refusalMessage = 0, 0, nil
local clear, show, feedback = M.ClearHistory, M.ShowPrompt, M.ShowStatusFeedback
M.ClearHistory = function(...)
    cleared = cleared + 1
    return clear(...)
end
M.ShowPrompt = function(...)
    prompts = prompts + 1
    return show(...)
end
M.ShowStatusFeedback = function(message, ...)
    refusalMessage = message
    return feedback(message, ...)
end
local Variants = assert(core.ProfileVariants, "no profile variants")
local canMutate = Variants.CanMutateProfile
Variants.CanMutateProfile = function() return false end
assert(M.ResetPageToDefaults("profiles") == false, flavor .. ": a refused profile reset reported success")
assert(cleared == 0, flavor .. ": a refused profile reset cleared the undo history")
assert(prompts == 0, flavor .. ": a refused profile reset showed the reload prompt")
assert(refusalMessage == "finish editing the variant first",
    flavor .. ": a refused profile reset gave no reason in the menu status line")
Variants.CanMutateProfile = canMutate
M.ShowStatusFeedback = feedback

-- The same for both delete dialogs; a deletion that ran still clears the history.
local P = core.PublicGlobals
for _, name in ipairs({ "Working", "Spare" }) do assert(P.MSUF_CopyProfile("Default", name)) end
assert(P.MSUF_SwitchProfile("Working"))
assert(M.Open("profiles"))
mw:RunTimers()
local popup, prompt
local createPopup = M.CreateMenuPopupPanel
M.CreateMenuPopupPanel = function(...)
    popup = createPopup(...)
    return popup
end
M.ShowPrompt = function(_, spec) prompt = spec end
local function Click(parent, field, value)
    for _, child in ipairs({ parent:GetChildren() }) do
        if child[field] == value then return child:Click() end
    end
    error(flavor .. ": no button " .. value)
end
local function DeleteCurrent()
    for _, widget in ipairs(M.cache.profiles.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:find("profile.delete.current", 1, true) then return widget:Click() end
    end
    error(flavor .. ": no delete button")
end
-- Select unused replaces prior picks. Reopening the dialog starts without a deletion request.
do
    assert(P.MSUF_CopyProfile("Default", "In use"))
    mw.env.MSUF_GlobalDB.char["Other-Realm"] = { activeProfile = "In use" }
    M.ProfileCleanup.Open()
    Click(popup._content, "_msuf2ProfileName", "In use")
    local unused
    for _, button in ipairs({ popup:GetChildren() }) do
        if button._msuf2Label and button._msuf2Label:GetText() == M.Tr("Select unused") then unused = button end
    end
    assert(unused, "no unused filter"):Click()
    popup._deleteBtn:Click()
    assert(prompt and prompt.text:find("Spare", 1, true) and not prompt.text:find("In use", 1, true), "unused filter kept a used profile")
    popup:Hide()
    M.ProfileCleanup.Open()
    assert(not popup._deleteBtn:IsEnabled(), "reopened cleanup kept a deletion selection")
end
local function DeleteSeveral()
    M.ProfileCleanup.Open()
    Click(popup._content, "_msuf2ProfileName", "Spare")
    popup._deleteBtn:Click()
end
for _, case in ipairs({ { "Spare", DeleteSeveral }, { "Working", DeleteCurrent } }) do
    local name, Ask = case[1], case[2]
    for _, allowed in ipairs({ false, true }) do
        Variants.CanMutateProfile = function() return allowed end
        cleared, prompt = 0, nil
        Ask()
        assert(prompt, flavor .. ": deleting " .. name .. " did not ask").onAccept()
        mw:RunTimers()
        assert((mw.env.MSUF_GlobalDB.profiles[name] == nil) == allowed, flavor .. ": wrong outcome for " .. name)
        assert((cleared > 0) == allowed, flavor .. ": deleting " .. name .. (allowed and " kept" or " was refused but cleared") .. " the undo history")
    end
end
Variants.CanMutateProfile = canMutate
print("menu_profile_reset_refused_smoke: PASS (" .. flavor .. ": a refused reset or deletion keeps the history)")
