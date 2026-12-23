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
local renewals, renewedColor = 0
W.RegisterProvider("failure-review", {
    Capture = function() return external end,
    OwnsSnapshot = function() return false end,
    RenewHistory = function(value)
        renewals, renewedColor = renewals + 1, value.color
    end,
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

-- A refused selection leaves the existing menu and its provider on their original profile.
local env, api, runtime = mw.env, mw.core.PublicGlobals, mw.core.ProfileRuntime
local profiles = env.MSUF_GlobalDB.profiles
-- Opening Profiles queries specialization routing after the session snapshot.
-- Missing settings must not turn into a pending edit just by being read.
local char = assert(env.MSUF_GlobalDB.char[api.MSUF_GetCharKey()])
char.specAutoSwitch, char.specProfileMap = nil, nil
Check(not api.MSUF_IsSpecAutoSwitchEnabled() and not api.MSUF_GetSpecProfile(99)
    and char.specAutoSwitch == nil and char.specProfileMap == nil, "reading missing specialization settings wrote defaults")
char.specAutoSwitch = true
api.MSUF_ApplySpecProfileIfEnabled("TEST")
Check(char.specAutoSwitch and char.specProfileMap == nil, "missing mapping changed on an automatic check")
api.MSUF_SetSpecAutoSwitchEnabled(false)
api.MSUF_SetSpecProfile(99, "Default")
Check(char.specAutoSwitch == false and api.MSUF_GetSpecProfile(99) == "Default", "explicit specialization settings lost")
api.MSUF_SetSpecProfile(99, nil)
Check(not api.MSUF_GetSpecProfile(99) and char.specAutoSwitch == false, "clearing a mapping changed the saved toggle")
char.specAutoSwitch, char.specProfileMap = nil, nil
profiles.HistoryTarget = assert(F.CopySnapshot(db))
-- Older Suite builds request a fresh undo session from the selection callback.
local function clearBeforeConfirmation()
    Check(not H.ClearHistory(), "a pending selection cleared history before confirmation")
end
env.MSUFSuite = { OnMSUFProfileChanged = function() clearBeforeConfirmation() return false, "refused" end }
Check(H.Redo() and H.StartHistorySession("second"), "open a second surface with an existing undo step")
Check(H.CaptureHistory("Second change", "ownership", function() db.player.width = baseWidth + 17 return true end)
    and H.Undo(), "prepare undo and redo before the veto")
local held = assert(H.PrepareHistoryChange("Old gesture", "ownership"))
local identity, undo, redo = runtime.Identity(), H.historyUndo[1], H.historyRedo[1]
ok, why = api.MSUF_SwitchProfile("HistoryTarget")
Check(ok == false and why == "refused" and env.MSUF_DB == db, "the owner refused the new binding")
Check(renewals == 1 and renewedColor == 2, "the retained provider cursor was not renewed exactly once")
Check(not runtime.IsCurrentIdentity(identity) and not H.BeginPreparedHistory(held), "the veto revived a stale gesture")
state = H.GetHistoryState()
Check(state.canResetAll and undo and redo and H.historyUndo[1] == undo and H.historyRedo[1] == redo, "veto dropped retained steps")
Check(H.Redo() and db.player.width == baseWidth + 17, "redo after veto")
Check(H.CancelHistorySurface("second", true) and H.EndHistorySession("second") and db.player.width == baseWidth + 7,
    "discard after veto restored the wrong surface")
-- Interrupt a live drag and a combat-deferred edit. The old token is dead,
-- but the changes written before the refusal still belong to this session.
for _, deferred in ipairs({ false, true }) do
    local ok, token = H.BeginHistoryTransaction("Drag", "menu:slider")
    Check(ok, "open a drag before the veto")
    db.player.width = baseWidth + 18
    if deferred then
        mw.core.Util.InCombat("PLAYER_REGEN_DISABLED")
        H.CommitHistoryTransaction()
        mw.core.Util.InCombat("PLAYER_REGEN_ENABLED")
    end
    Check(api.MSUF_SwitchProfile("HistoryTarget") == false and not H.IsHistoryTransactionActive(token), "veto left a stale drag active")
    Check(H.Undo() and db.player.width == baseWidth + 7 and H.historyUndo[1] == undo, "the interrupted drag lost the prior undo")
end
Check(H.Undo() and db.player.width == baseWidth and external.color == 1, "undo after veto lost its original provider")
Check(H.Redo() and H.ResetHistorySession() and db.player.width == baseWidth and external.color == 1, "reset after veto")
local beforeSwitch = renewals
env.MSUFSuite.OnMSUFProfileChanged = function() clearBeforeConfirmation() return true end
Check(H.CaptureHistory("Before switch", "ownership", function() db.player.width = baseWidth + 9 return true end)
    and api.MSUF_SwitchProfile("HistoryTarget"), "accept a selection after a veto")
state = H.GetHistoryState()
Check(renewals == beforeSwitch, "accepted selection renewed the previous provider cursor")
Check(not state.canUndo and not state.canRedo and not state.canResetAll and not H.Undo(), "accepted selection retained history")

-- Reuse the name after deletion. Neither an old restore point nor a late
-- gesture may write to the replacement or clear its new undo stack.
local point = assert(H.CaptureGuidedTourRestorePoint())
local copied = assert(F.CopySnapshot(point))
local gesture = assert(H.PrepareHistoryChange("Late gesture", "ownership"))
Check(api.MSUF_DeleteProfile("HistoryTarget") and not profiles.HistoryTarget, "delete active profile")
profiles.HistoryTarget = assert(F.CopySnapshot(db))
Check(api.MSUF_SwitchProfile("HistoryTarget"), "select the replacement")
local replacement = env.MSUF_DB
Check(H.CaptureGuidedTourRestorePoint(), "capture the replacement under the reused name")
Check(H.CaptureHistory("New edit", "ownership", function() replacement.player.width = baseWidth + 34 return true end), "edit replacement")
Check(not H.RestoreGuidedTourRestorePoint(point) and not H.RestoreGuidedTourRestorePoint(copied)
    and replacement.player.width == baseWidth + 34, "a late restore overwrote the replacement")
Check(not H.CommitPreparedHistory(gesture) and not H.DeferPreparedHistory(gesture)
    and H.Undo() and replacement.player.width == baseWidth + 9, "a late gesture discarded the replacement's history")
-- An in-place import can invalidate a profile without changing its table or name.
runtime.BeforeMutation()
env.MSUFSuite.OnMSUFProfileChanged = function() return false, "refused" end
Check(api.MSUF_SwitchProfile("Default") == false and env.MSUF_DB == replacement and not H.Redo(),
    "a veto revived a step from a different generation")

print("history_provider_restore_smoke: " .. flavor .. " passed " .. checks .. " checks")
