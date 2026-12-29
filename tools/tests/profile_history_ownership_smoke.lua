local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
-- Before boot: the frame files cache both at load, and an undo's unit-frame apply reads them.
world.env.MAX_BOSS_FRAMES = 5
world.env.UnitPowerMax = function() return 100 end
world:Boot()
assert(not world:FirstFailure(), "real core did not boot")
local core, env = world.core, world.env
env.InCombatLockdown = function() return false end
env.UnitAffectingCombat = function() return false end
local H, F, W = core.History, core.ProfileFields, core.ProfileWorkbench
local db = { general = {} }
env.MSUF_GlobalDB = { profiles = { Default = db }, global = {} }
env.MSUF_DB, env.MSUF_ActiveProfile = db, "Default"
H.EnsureDB()
do
    -- A window drag changes one provider coordinate alongside a large, stable Core profile.
    local data = {}
    db.historyBudgetFixture = data
    for section = 1, 16 do
        local fields = {}
        data["block" .. section] = fields
        for i = 1, 1200 do
            local sample = i
            if i % 5 == 0 then sample = i % 3 == 0
            elseif i % 11 == 0 then sample = "value-" .. i end
            fields["setting" .. i] = sample
        end
        fields[0], fields[false] = false, 0
    end
    local windows = { positions = { CharacterFrame = { x = 10, y = 20 } } }
    local providerKey = "workbench:suiteSkin"
    assert(H.RegisterHistoryProvider(providerKey, function()
        return { profile = { windowControls = windows } }
    end, function(snapshot)
        windows = snapshot.profile.windowControls
        return true
    end))
    local function Move(x, limit)
        local ticks = 0
        debug.sethook(function() ticks = ticks + 1 end, "", 100)
        local saved = H.RunWithHistory("Move Character", "suite:skin.windowControls.positions.CharacterFrame", function()
            windows.positions.CharacterFrame.x = x
            return true
        end)
        debug.sethook()
        assert(saved and ticks * 100 <= limit, ("window move exceeded history budget: %d > %d"):format(ticks * 100, limit))
        local diff = H.historyUndo[#H.historyUndo].diff
        assert(#diff == 1 and diff[1].path[1] == "externalProviders" and diff[1].path[2] == providerKey
            and diff[1].path[#diff[1].path] == "x", "window move recorded unrelated profile settings")
    end
    Move(15, 1550000)
    assert(H.StartHistorySession("window-history-budget"))
    Move(21, 725000)
    assert(H.Undo() and windows.positions.CharacterFrame.x == 15, "window undo lost the previous coordinate")
    assert(H.Redo() and windows.positions.CharacterFrame.x == 21, "window redo lost the saved coordinate")
    assert(db.historyBudgetFixture.block1[false] == 0 and db.historyBudgetFixture.block1[0] == false)
    H.EndHistorySession("window-history-budget")
    H.UnregisterHistoryProvider(providerKey)
    db.historyBudgetFixture = nil
    H.ClearHistory()

    -- Separately copied subtrees must share the total byte limit of one record.
    assert(H.StartHistorySession("history-byte-budget"))
    local text = ("x"):rep(4 * 1024 * 1024)
    assert(H.CaptureHistory("Oversized settings", "test:history-byte-budget", function()
        db.firstBudgetBranch, db.secondBudgetBranch = { text = text }, { text = text }
        return true
    end))
    assert(H.GetHistoryState().undoCount == 0, "two copied branches bypassed the cumulative history byte budget")
    db.firstBudgetBranch, db.secondBudgetBranch = nil, nil
    H.EndHistorySession("history-byte-budget")
    H.ClearHistory()
end
-- A provider can lend the immediate copy/diff a read-only view. Nothing
-- retained for history may refer back to the mutable settings.
do
    local live, captures, views = { settings = { enabled = false, size = 10 } }, 0, 0
    local key = "workbench:view-fixture"
    assert(W.RegisterProvider("view-fixture", {
        OwnsRoots = {},
        OwnsSnapshot = function() return true end,
        Capture = function() captures = captures + 1 return F.CopySnapshot(live) end,
        CaptureHistoryView = function() views = views + 1 return live end,
        Restore = function(snapshot) live = F.CopySnapshot(snapshot) return true end,
    }))
    assert(H.StartHistorySession("view-test"))
    assert(views == 1 and captures == 0, "session baseline copied the provider twice")
    local saved = assert(H.CaptureGuidedTourRestorePoint())
    assert(saved.externalProviders[key].settings ~= live.settings, "a view escaped the capture")
    assert(H.CaptureHistory("Size", "fixture", function()
        live.settings.size, live.settings.extra = 11, { x = 1 }
        return true
    end, "provider:" .. key))
    assert(views == 3 and captures == 0, "scoped change materialized a second snapshot")
    -- An in-game change between menu steps must survive both Undo and Redo.
    -- Settling the previous scoped edit already compared the full profile.
    local previous = captures
    assert(H.SyncExternalHistoryState())
    assert(captures == previous + 1, "settling a scoped edit captured every provider twice")
    local priorViews = views
    assert(H.SyncExternalHistoryState(false, "provider:" .. key, true))
    assert(views == priorViews and captures == previous + 1, "an idle cursor needs no extra snapshot")
    live.settings.offset = 15
    assert(H.SyncExternalHistoryState(false, "provider:" .. key))
    assert(views == priorViews + 1 and captures == previous + 1, "external change did not use one scoped view")
    local step = assert(H.historyUndo[#H.historyUndo])
    for _, change in ipairs(step.diff) do
        assert(change.after ~= live.settings.extra, "live data retained in the undo stack")
    end
    assert(H.Undo() and live.settings.size == 10 and live.settings.extra == nil)
    assert(live.settings.offset == 15, "Undo took back the external position")
    assert(H.Redo() and live.settings.size == 11 and live.settings.extra.x == 1 and live.settings.enabled == false)
    assert(live.settings.offset == 15, "Redo took back the external position")
    local scope = "provider:" .. key
    assert(H.CaptureHistory("Enable", "fixture", function()
        live.settings.enabled = true
        return true
    end, scope))
    previous = captures
    assert(H.SyncExternalHistoryState(false, scope, true) and captures == previous + 1,
        "an external edit did not settle the preceding scoped menu step exactly once")
    live.settings.offset = 21
    assert(H.SyncExternalHistoryState(false, scope))
    assert(H.Undo() and not live.settings.enabled and live.settings.offset == 21)
    assert(H.Redo() and live.settings.enabled and live.settings.offset == 21)
    H.EndHistorySession("view-test")
    H.ClearHistory()
    live.settings.bad = math.huge
    assert(H.CaptureGuidedTourRestorePoint() == nil, "invalid borrowed data accepted")
    live.settings.bad = nil
    H.UnregisterHistoryProvider(key)
end
local value, full = { amount = 1, enabled = false }, true
local calls = { root = 0, full = 0, restoreRoot = 0, restoreFull = 0 }
F.RegisterExternal("suiteModules", {
    Resolve = function() return value end,
    Snapshot = function(source) calls.root = calls.root + 1 return source, true end,
    Restore = function(_, source) calls.restoreRoot = calls.restoreRoot + 1 value = source return true end,
})
assert(H.StartHistorySession("ownership"))
assert(H.CaptureHistory("Legacy root edit", "ownership", function() value.amount = 2 return true end))
H.FlushDeferredHistory()
local legacyRoot = assert(H.CaptureGuidedTourRestorePoint())
local aliases, roots = { "legacy-full-owner" }, { suiteModules = true }
local mergeMutation
local metadata = { roots = roots, aliases = aliases,
    covers = function(state) if state.invalid then return nil end return state.modules ~= nil end,
    merge = function(state, profile)
        if mergeMutation then
            state.modules.amount, profile.suiteModules.amount = 777, 888
            return false
        end
        state.modules = F.CopySnapshot(profile.suiteModules)
        return state
    end }
local function Capture()
    calls.full = calls.full + 1
    return { modules = full and F.CopySnapshot(value) or nil, savedFalse = false }
end
local function Restore(state)
    calls.restoreFull = calls.restoreFull + 1
    if state.modules then value = F.CopySnapshot(state.modules) end
    return state.fail ~= true
end
assert(H.RegisterHistoryProvider("full-owner", Capture, Restore, metadata))
-- The public declaration is copied at registration, including alias strings.
roots.suiteModules, aliases[1] = false, "mutated-alias"
local beforeRoot = calls.root
local point = assert(H.CaptureGuidedTourRestorePoint())
assert(calls.root == beforeRoot and point.profileDB.suiteModules == nil, "full owner did not exclude duplicate root capture")
assert(point.externalProviders["full-owner"].savedFalse == false, "owner lost explicit false")
assert(H.Undo() and value.amount == 1, "late full owner hid an earlier root-only undo")
H.FlushDeferredHistory()
assert(not H.GetHistoryState().canResetAll, "late sparse undo left a false dirty session")
assert(H.Redo() and value.amount == 2, "late owner root-only redo did not restore")
local oldAlias = F.CopySnapshot(point)
oldAlias.externalProviders["legacy-full-owner"] = oldAlias.externalProviders["full-owner"]
oldAlias.externalProviders["full-owner"] = nil
value.amount = 3
assert(H.RestoreGuidedTourRestorePoint(oldAlias) and value.amount == 2, "saved provider alias did not restore")
value.amount = 4
assert(H.RestoreGuidedTourRestorePoint(legacyRoot) and value.amount == 2, "old root-only snapshot lost its fallback")
local partial = assert(H.CaptureGuidedTourRestorePoint())
full = false
local ownerReads = calls.full
assert(H.SyncExternalHistoryState(false, "provider:legacy-full-owner"))
assert(calls.full == ownerReads + 2, "a change of root ownership skipped the full comparison")
beforeRoot = calls.root
partial = assert(H.CaptureGuidedTourRestorePoint())
assert(calls.root == beforeRoot + 1 and partial.profileDB.suiteModules.amount == 2, "partial provider hid root fallback")
value.amount = 9
assert(H.RestoreGuidedTourRestorePoint(partial) and value.amount == 2, "partial owner did not restore external fallback")
full = true
local failure = assert(H.CaptureGuidedTourRestorePoint())
failure.externalProviders["full-owner"].modules.amount = 99
failure.externalProviders["full-owner"].fail = true
value.amount = 7
local saved = F.CopySnapshot(failure)
assert(H.RestoreGuidedTourRestorePoint(failure) == false and value.amount == 7, "failed owner was not rolled back")
assert(F.Equal(failure, saved), "restore mutated its stored provider payload")
local missing = F.CopySnapshot(point)
missing.externalProviders.unknown = { data = 1 }
value.amount = 8
assert(H.RestoreGuidedTourRestorePoint(missing) == false and value.amount == 8, "unknown owner changed state or reported success")
for _, bad in ipairs({ { roots = true }, { aliases = false }, { aliases = { "legacy-full-owner" }, covers = true },
    { aliases = { [2] = "sparse" }, covers = function() return false end },
    { roots = { unknown = true }, covers = function() return true end } }) do
    assert(H.RegisterHistoryProvider("bad-metadata", Capture, Restore, bad) == false, "invalid public metadata was accepted")
end
assert(H.RegisterHistoryProvider("legacy-full-owner", Capture, Restore) == false, "alias collision overwrote its owner")
assert(H.RegisterHistoryProvider("collision", Capture, Restore, {
    roots = { suiteModules = true }, covers = function() return true end }) == false, "root collision was accepted")
-- Sparse legacy history can introduce a synthetic root beside a full owner.
-- A refused merge must keep both retained inputs and the live cursor intact.
H.FlushDeferredHistory()
local mergePoint = assert(H.CaptureGuidedTourRestorePoint())
mergePoint.profileDB.suiteModules = { amount = 3, enabled = false }
local pointBefore, valueBefore = F.CopySnapshot(mergePoint), F.CopySnapshot(value)
local coreBeforeMerge, cursorBeforeMerge = F.CopySnapshot(env.MSUF_DB), F.CopySnapshot(H.GetHistoryState())
-- A raising merge ends the restore's turn; the harness has no turns, so that case is a
-- child-process proof on the full-release list.
for _, refusal in ipairs({ "false" }) do
    mergeMutation = refusal
    assert(H.RestoreGuidedTourRestorePoint(mergePoint) == false, "mutating merge refusal reported success")
    assert(F.Equal(mergePoint, pointBefore), "mutating merge changed retained payload or root")
    assert(F.Equal(value, valueBefore) and F.Equal(env.MSUF_DB, coreBeforeMerge), "mutating merge changed live state")
    assert(F.Equal(H.GetHistoryState(), cursorBeforeMerge), "mutating merge changed history cursor state")
end
mergeMutation = nil
local refuseCapture = false
assert(H.RegisterHistoryProvider("refusing-owner", function() if refuseCapture then return false end return {} end, Restore))
refuseCapture = true
local coreBefore = F.CopySnapshot(env.MSUF_DB)
assert(H.CaptureGuidedTourRestorePoint() == nil and F.Equal(coreBefore, env.MSUF_DB), "guided capture refusal changed settings")
H.UnregisterHistoryProvider("refusing-owner")
-- A callback can unregister another owner; a prepared plan refuses the stale
-- registration deterministically instead of indexing its missing record.
assert(H.RegisterHistoryProvider("first-remover", function() return {} end, function()
    H.UnregisterHistoryProvider("second-remover") return true end))
assert(H.RegisterHistoryProvider("second-remover", function() return {} end, function()
    H.UnregisterHistoryProvider("first-remover") return true end))
local dynamic = { externalProviders = { ["first-remover"] = {}, ["second-remover"] = {} } }
assert(core.HistoryProviders.Restore(dynamic) == false, "provider removal during planned restore reported success")
H.UnregisterHistoryProvider("first-remover")
H.UnregisterHistoryProvider("second-remover")
-- DiffTable fast path for unchanged scalars must still reject non-finite numbers and functions written to MSUF_DB.
do
    H.EndHistorySession("ownership")
    H.ClearHistory()
    assert(H.StartHistorySession("diff-validation"))
    local undoBefore = H.GetHistoryState().undoCount
    for _, bad in ipairs({ math.huge, -math.huge, 0 / 0, function() end }) do
        local prev = env.MSUF_DB.player.width
        H.CaptureHistory("bad-value", "test:bad", function() env.MSUF_DB.player.width = bad end)
        assert(H.GetHistoryState().undoCount == undoBefore, "DiffTable accepted invalid value: " .. tostring(bad))
        env.MSUF_DB.player.width = prev
    end
    local prev = env.MSUF_DB.player.width
    H.CaptureHistory("valid-width", "test:valid", function() env.MSUF_DB.player.width = prev + 7 end)
    assert(H.GetHistoryState().undoCount == undoBefore + 1, "DiffTable missed valid scalar change")
    assert(H.Undo() and env.MSUF_DB.player.width == prev, "Undo did not restore scalar change")
    assert(H.Redo() and env.MSUF_DB.player.width == prev + 7, "Redo did not restore scalar change")
    assert(H.Undo() and env.MSUF_DB.player.width == prev, "Second undo did not restore scalar change")
    H.EndHistorySession("diff-validation")
end
-- Reset positions, /msuf absorb and the answer to "Attach your unit frames?" write the profile without a step of their own. Undo
-- and Redo of a menu change before, after or around them move only that change, also when combat closed the menu before its step
-- was complete. A drag of the live interrupt icon is a step of its own while a history runs, and never part of another one.
do
    local profile, general = env.MSUF_DB, env.MSUF_DB.general
    local function Written()
        return profile.player.offsetX .. "/" .. profile.player.width .. "/" .. tostring(general.enableAbsorbBar)
            .. "/" .. tostring(general.anchorToCooldown) .. "/" .. tostring(general.focusKickIconOffsetX)
    end
    local function NameSize(scope)
        H.CaptureHistory("Name size", "advanced:nameFontSize", function() general.nameFontSize = 21 return true end, scope)
    end
    local function CombatCloses()
        world:EnterCombat()
        H.EndHistorySession("commands")
        world:LeaveCombat()
    end
    local CHANGES = {
        ["after a scoped change"] = function(command) NameSize("general.nameFontSize") command() end,
        ["after a change"] = function(command) NameSize() command() end,
        ["before a scoped change"] = function(command) command() NameSize("general.nameFontSize") end,
        ["before a change"] = function(command) command() NameSize() end,
        ["while a change is open"] = function(command)
            assert(H.BeginHistoryTransaction("Name size", "advanced:nameFontSize"))
            general.nameFontSize = 21
            command()
            H.CommitHistoryTransaction()
        end,
        ["after combat closed the menu"] = function(command) NameSize("general.nameFontSize") CombatCloses() command() end,
        ["after combat cut a drag"] = function(command)
            assert(H.BeginHistoryTransaction("Name size", "advanced:nameFontSize"))
            general.nameFontSize = 21
            CombatCloses()
            command()
        end,
    }
    local commands, api = core.SlashCommands, core.PublicGlobals
    local factory = api.MSUF_CreateFactoryDefaultProfile
    -- This world cannot decode the factory string: the reset only needs a profile to read its sizes from.
    api.MSUF_CreateFactoryDefaultProfile = function() return { general = {}, player = { width = 209 } } end
    local WRITERS = { ["reset"] = commands.ResetPositions, ["absorb"] = function() commands.Dispatch("absorb") end }
    if core.Client.Family == "Mainline" then
        local ShowPrompt, isLoaded = api.MSUF_UI.ShowPrompt, env.C_AddOns.IsAddOnLoaded
        api.MSUF_UI.ShowPrompt = function(_, spec) WRITERS["attach answer"] = spec.onAccept end
        env.C_AddOns.IsAddOnLoaded = function(addon)
            if addon == "CooldownManagerCentered" then return true, true end
            return isLoaded(addon)
        end
        general.anchorToCooldown = false
        -- The question waits for the frame setup and comes when that closes.
        core.SetFrameSetupVisible(true)
        core.SetFrameSetupVisible(false)
        api.MSUF_UI.ShowPrompt, env.C_AddOns.IsAddOnLoaded = ShowPrompt, isLoaded
        assert(WRITERS["attach answer"], "the cooldown addon did not ask to attach the frames")
        general.enableFocusKickIcon = true
        core.Castbars.Config.Invalidate()
        api.MSUF_UpdateFocusKickIconOptions()
        local icon = assert(core.Castbars.Frames.focusKick, "no live interrupt icon")
        icon.GetCenter = function() return 640, 360 end
        WRITERS["interrupt icon drag"] = function() icon:GetScript("OnDragStop")(icon) end
    end
    local dragSteps = 0
    for name, command in pairs(WRITERS) do
        for when, change in pairs(CHANGES) do
            profile.player.offsetX, profile.player.width, general.enableAbsorbBar, general.nameFontSize = -111, 333, true, 12
            general.anchorToCooldown, general.focusKickIconOffsetX = false, 5
            local own = Written()
            assert(H.ClearHistory() and H.StartHistorySession("commands"))
            change(command)
            local written = Written()
            assert(written ~= own, name .. " wrote nothing")
            local steps, moved = H.StartHistorySession("commands") and #H.historyUndo, 0
            for _ = 1, steps do
                local size, place = general.nameFontSize, Written()
                assert(H.Undo(), name .. " " .. when .. ": Undo refused")
                if Written() ~= place then
                    moved = moved + 1
                    assert(general.nameFontSize == size, name .. " " .. when .. ": Undo took the command back with the change")
                end
            end
            assert(steps == moved + 1 and general.nameFontSize == 12, name .. " " .. when .. ": the change is not one undo step")
            assert(moved == 0 or name == "interrupt icon drag" and Written() == own, name .. " " .. when .. ": Undo took the command back, "
                .. Written() .. " instead of " .. written)
            for _ = 1, steps do assert(H.Redo(), name .. " " .. when .. ": Redo refused") end
            assert(general.nameFontSize == 21 and Written() == written, name .. " " .. when .. ": Redo changed more than its steps")
            dragSteps = dragSteps + moved
            H.EndHistorySession("commands")
        end
    end
    assert(not WRITERS["interrupt icon drag"] or dragSteps >= 4, "a drag of the interrupt icon beside the open menu is no undo step")
    H.ClearHistory()
    api.MSUF_CreateFactoryDefaultProfile = factory
end
-- The history holds the character's spec assignments, which name profiles. Deleting or renaming a profile keeps the undo steps,
-- and none of them brings its name back or moves the assignments along with another change.
do
    local api, account, commands, player = core.PublicGlobals, env.MSUF_GlobalDB, core.SlashCommands, env.MSUF_DB.player
    local function Assigned() return tostring(api.MSUF_GetSpecProfile(102)) .. " " .. tostring(api.MSUF_GetSpecProfile(103)) end
    local function Width() H.CaptureHistory("Width", "test:width", function() player.width = 234 return true end, "player.width") end
    local REMOVALS = {
        ["/msuf delete"] = function() commands.Dispatch("delete Raid") commands.Dispatch("delete Raid") end,
        ["delete list"] = function() assert(api.MSUF_DeleteProfiles({ "Raid" }) == 1) end,
        ["rename"] = function() assert(api.MSUF_RenameProfile("Raid", "Mythic")) end,
    }
    local MOMENTS = {
        ["after a change"] = function(remove) Width() remove() end,
        ["while a change is open"] = function(remove)
            assert(H.BeginHistoryTransaction("Width", "test:width"))
            player.width = 234
            remove()
            H.CommitHistoryTransaction()
        end,
        ["in combat"] = function(remove) Width() world:EnterCombat() remove() world:LeaveCombat() end,
    }
    local function Start()
        for _, profile in ipairs({ "Raid", "Heal" }) do account.profiles[profile] = F.CopySnapshot(env.MSUF_DB) end
        account.profiles.Mythic, player.width, player.offsetX = nil, 200, -50
        api.MSUF_SetSpecProfile(102, "Raid") api.MSUF_SetSpecProfile(103, "Raid")
        assert(H.ClearHistory() and H.StartHistorySession("routing"))
    end
    for name, remove in pairs(REMOVALS) do
        for moment, run in pairs(MOMENTS) do
            local label = name .. " " .. moment
            Start()
            assert(H.CaptureHistory("Spec profile", "test:spec", function() api.MSUF_SetSpecProfile(103, "Heal") return true end))
            run(remove)
            assert(not account.profiles.Raid, label .. " kept the profile")
            local kept = name == "rename" and "Mythic" or "nil"
            assert(Assigned() == kept .. " Heal", label .. " left the assignments at " .. Assigned())
            assert(#H.historyUndo == 2, label .. " left " .. #H.historyUndo .. " undo steps instead of 2")
            assert(H.Undo() and player.width == 200, label .. ": Undo kept the width")
            assert(Assigned() == kept .. " Heal", label .. ": Undo of the width set the assignments to " .. Assigned())
            assert(H.Undo() and Assigned() == kept .. " nil", label .. ": Undo of the assignment set " .. Assigned())
            assert(H.Redo() and H.Redo() and player.width == 234 and Assigned() == kept .. " Heal", label .. ": Redo set " .. Assigned())
            H.EndHistorySession("routing")
        end
    end
    Start()
    assert(H.StartHistorySession("edit_mode"))
    assert(H.CaptureHistory("Move", "edit_mode:move", function() player.offsetX = -999 return true end))
    commands.Dispatch("delete Heal") commands.Dispatch("delete Heal")
    assert(not account.profiles.Heal and H.CancelHistorySurface("edit_mode", true) and player.offsetX == -50,
        "deleting a profile took Edit Mode's Cancel away")
    H.EndHistorySession("routing")
    H.ClearHistory()
end
print("PASS profile history ownership " .. flavor .. ": late sparse undo/redo, aliases, partial fallback, rollback, metadata, refusal")
