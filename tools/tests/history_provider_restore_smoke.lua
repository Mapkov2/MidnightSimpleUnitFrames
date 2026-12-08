local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        MW.InstallNativeUnitInputs(world)
    end }, arg[3])
local M, W, F = mw.M, mw.core.ProfileWorkbench, mw.core.ProfileFields
assert(W, "profile workbench is loaded on every supported client")
local db = M.EnsureDB()

local H = mw.core.History
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local external, mode, target = { color = 1 }, nil, 1
local reports = {}
mw.env.geterrorhandler = function()
    return function(message) reports[#reports + 1] = message end
end
W.RegisterProvider("failure-review", {
    Capture = function() return external end,
    Restore = function(value)
        external.color = value.color
        if mode == "both" or mode and value.color == target then
            external.color = 99
            return false
        end
        return true
    end,
})
Check(mw.core.HistoryProviders.Restore({ externalProviders = {
    ["workbench:failure-review"] = { color = 2 },
} }, "tour"), "persisted provider state restores before the first Workbench snapshot")
Check(external.color == 2, "provider registration makes saved tour state immediately available")
external.color = 1
local baseWidth = db.player.width
local after = assert(W.Snapshot())
after.core.player.width = baseWidth + 7
after.providers["failure-review"].color = 2
Check(W.ApplySnapshot(after, "Provider history failure"), "initial change applies")
local state, entry = H.GetHistoryState(), H.historyUndo[#H.historyUndo]
mode = "false"
local ok, why = H.Undo()
Check(not ok and why == "history_restore_failed", "refused undo fails explicitly")
Check(db.player.width == baseWidth + 7 and external.color == 2, "rollback restores core and provider pre-undo values")
Check(H.GetHistoryState().undoCount == state.undoCount and H.GetHistoryState().redoCount == state.redoCount,
    "refused undo preserves both stacks")
Check(H.historyUndo[#H.historyUndo] == entry, "refused undo keeps exact history entry")
Check(not H.IsHistoryCapturing(), "provider refusal releases restoring state")
mode = nil
Check(H.Undo(), "same undo can be retried")
Check(db.player.width == baseWidth and external.color == 1, "retry restores both values")
-- A provider that raises in Redo: in game its turn hands the raise to the error handler and the
-- rollback runs at once. The harness has no turns, so that case is a child-process proof on the
-- full-release list.
Check(H.Redo(), "redo restores after a refused undo")
Check(db.player.width == baseWidth + 7 and external.color == 2, "redo restores final values")
mode, target = "both", 1
ok, why = H.Undo()
Check(not ok and why == "history_rollback_failed", "failed rollback is reported distinctly")
Check(db.player.width == baseWidth + 7 and external.color == 99, "core rollback succeeds despite unavailable provider rollback")
Check(H.historyUndo[#H.historyUndo] == entry and H.GetHistoryState().redoCount == state.redoCount,
    "failed rollback still keeps the history entry")
Check(not H.IsHistoryCapturing(), "failed rollback releases restoring state")
Check(reports[#reports]:find("previous settings could not be restored", 1, true), "rollback failure visibly reports incomplete recovery")
-- A raising provider with a raising error handler is the same child-process case (full-release list).
mode = nil
Check(H.Undo(), "history remains usable after a failed rollback")
Check(external.color == 1 and db.player.width == baseWidth, "post-failure undo restores both values")
local providers = mw.core.HistoryProviders
Check(H.Redo(), "prepare a failed-capture undo")
Check(providers.Register("refused-capture", function() return false end, function() return true end), "register refused capture")
local counts = H.GetHistoryState()
ok, why = H.Undo()
Check(not ok and why == "history_snapshot_failed", "explicit false capture refuses restore before any mutation")
Check(db.player.width == baseWidth + 7 and external.color == 2, "false capture preserves live values")
Check(H.GetHistoryState().undoCount == counts.undoCount and H.GetHistoryState().redoCount == counts.redoCount,
    "false capture preserves stack entries")
Check(not H.IsHistoryCapturing(), "false capture releases restoring state")
providers.Unregister("refused-capture")
Check(H.Undo(), "undo still works after failed capture is removed")
Check(db.player.width == baseWidth and external.color == 1, "capture failure leaves the cursor unchanged")
print("history_provider_restore_smoke: " .. flavor .. " passed " .. checks .. " checks")
