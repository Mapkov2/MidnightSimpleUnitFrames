-- A profile reset the core refuses (here: a profile variant is being recorded) changes nothing in the menu either: the page
-- reset reports failure, the undo history stays and no "The profile reset" reload prompt is shown.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor)
local M, core = mw.M, mw.core
assert(M.Open("home"))
mw:RunTimers()
local cleared, prompts = 0, 0
local clear, show = M.ClearHistory, M.ShowPrompt
M.ClearHistory = function(...)
    cleared = cleared + 1
    return clear(...)
end
M.ShowPrompt = function(...)
    prompts = prompts + 1
    return show(...)
end
local Variants = assert(core.ProfileVariants, "no profile variants")
local canMutate = Variants.CanMutateProfile
Variants.CanMutateProfile = function() return false end
assert(M.ResetPageToDefaults("profiles") == false, flavor .. ": a refused profile reset reported success")
assert(cleared == 0, flavor .. ": a refused profile reset cleared the undo history")
assert(prompts == 0, flavor .. ": a refused profile reset showed the reload prompt")
Variants.CanMutateProfile = canMutate
print("menu_profile_reset_refused_smoke: PASS (" .. flavor .. ": a refused reset keeps the history and shows nothing)")
