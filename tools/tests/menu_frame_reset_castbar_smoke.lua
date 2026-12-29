-- A frame's castbar belongs to the frame: the All frames reset keeps it, the frame's own reset takes all of it.
-- The shared castbar look, the power gradient direction, the status icon style and the new icon animation go back with All
-- frames. The question names three changed settings and says how many more there are. All frames also brings the shared font
-- back on screen, in the Suite and in the swing timer, as the Fonts reset does; Undo, Redo and a session revert show theirs.
-- Pet Target goes back to what a new profile has, including inherited texture defaults and screen-relative placement.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = MenuWorld.Open(root, flavor, { keepFlush = true, beforeCore = function(world)
    MenuWorld.InstallNativeUnitInputs(world)
    local env = world.env
    env.C_EncodingUtil = codec.New()
    env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel }, { __index = env.Enum })
end })
local M, core = mw.M, mw.core
assert(M.Open("home"))
mw:RunTimers()
local g = mw.env.MSUF_DB.general
local fresh = core.MSUF_CreateFactoryDefaultProfile()
local factory, animation = fresh.general, fresh.auras3.shared.animateNewIcons
local newPetTarget = M.DeepCopy(mw.env.MSUF_DB.pettarget)

local events
for _, widget in ipairs(mw.world.widgets.frames) do
    if widget:GetName() == "MSUF_InterruptReady_EventFrame" then events = widget break end
end

-- All frames owns the same four switches. A second consumer can leave between a reset and Undo.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    if not core.UF.GetFrame("target") then core.UF.Factory.SpawnAll() end
    local owner, show, prompt = {}, M.ShowPrompt
    M.ShowPrompt = function(_, spec) prompt = spec return true end
    for _, name in ipairs({ "Target", "Focus", "Arena", "Boss" }) do
        local unit, key = name:lower(), "kickReadyShow" .. name
        if M.SupportsFrameScope(unit) then
            local function Check(what, on, listening)
                mw:RunTimers()
                assert(g[key] == on, what .. " left the wrong value for " .. key)
                assert((events.events.SPELLS_CHANGED == true) == listening, what .. " left the wrong listener state for " .. key)
            end
            local widget, row, ui = Rows.Show(mw, unit, "general." .. key)
            assert(widget:IsEnabled() and not widget:GetChecked())
            local notices = 0
            local function OnChange(reason)
                if reason == "settings" then notices = notices + 1 end
            end
            assert(core.KickReady.Register(owner, OnChange))
            widget:Click()
            Check("Switch", true, true)
            assert(notices == 1, unit .. " switch sent " .. notices .. " settings notifications")
            widget:Click()
            widget:Click()
            mw:RunTimers()
            assert(notices == 2 and g[key] and events.events.SPELLS_CHANGED, "rapid switches lost or repeated the final look")
            core.KickReady.Unregister(owner)
            M.SyncExternalHistoryState()
            prompt = nil
            ui.mod.adapter.HeaderSecondaryAction(unit).click()
            assert(prompt and prompt.text:find(row.label, 1, true), "Reset omitted " .. key)
            local unregister, resets = events.UnregisterAllEvents, 0
            events.UnregisterAllEvents = function(self)
                resets = resets + 1
                return unregister(self)
            end
            prompt.onAccept()
            Check("Frame reset", false, false)
            events.UnregisterAllEvents = unregister
            assert(resets == 1, unit .. " reset rebuilt the interrupt subscriptions " .. resets .. " times")
            assert(not Rows.Show(mw, unit, "general." .. key):GetChecked())
            assert(M.Undo())
            Check("Undo frame reset", true, true)
            assert(M.Redo())
            Check("Redo frame reset", false, false)
            -- Confirm while the switch still has a full castbar pass pending.
            widget, row, ui = Rows.Show(mw, unit, "general." .. key)
            notices, prompt = 0, nil
            assert(core.KickReady.Register(owner, OnChange))
            widget:Click()
            assert(g[key] and notices == 0)
            ui.mod.adapter.HeaderSecondaryAction(unit).click()
            prompt.onAccept()
            assert(not g[key] and notices == 1, unit .. " " .. tostring(g[key]) .. " notices " .. notices)
            Check("Early frame reset", false, false)
            assert(notices == 1, unit .. " reset published twice before the next cast")
            assert(M.Undo())
            Check("Undo early reset", true, true)
            assert(M.Redo())
            Check("Redo early reset", false, false)
            assert(notices == 3, unit .. " repeated a reset history notification")
            core.KickReady.Unregister(owner)
            assert(M.Undo())
            Check("Undo before All frames", true, true)
            assert(M.ResetPageToDefaults("frame_defaults"))
            Check("All frames", false, false)
            assert(M.Undo())
            Check("Undo All frames", true, true)
            assert(core.KickReady.Register(owner, function() end, true))
            core.KickReady.SetActive(owner, true)
            assert(M.Redo())
            Check("Redo with independent consumer", false, true)
            assert(events.events.SPELL_UPDATE_COOLDOWN)
            core.KickReady.Unregister(owner)
            Check("Unregister", false, false)
            assert(not events.events.SPELL_UPDATE_COOLDOWN)
            assert(M.Undo())
            Check("Undo after unregister", true, true)
            assert(M.Redo())
            Check("Redo after unregister", false, false)
            if unit == "boss" then
                local apply, backend = core.ApplyService, core.Castbars.Backend
                local oldBackend = backend.Resolve("target", g)
                local function PendingReset(mode)
                    widget, row, ui = Rows.Show(mw, unit, "general." .. key)
                    widget:Click()
                    Check("Before " .. mode, true, true)
                    M.SyncExternalHistoryState()
                    if mode == "full" then
                        assert(apply.RequestCastbars("BEFORE_RESET"))
                    else
                        assert(apply.RequestCastbarUnit("target", "BEFORE_RESET"))
                    end
                    prompt = nil
                    ui.mod.adapter.HeaderSecondaryAction(unit).click()
                    notices, resets = 0, 0
                    assert(core.KickReady.Register(owner, function(reason)
                        OnChange(reason)
                        if reason == "settings" and notices == 1 and mode == "subscriber" then
                            backend.Set("target", "MSUF", g)
                            assert(apply.RequestCastbarUnit("target", "AFTER_RESET"))
                        end
                    end))
                    events.UnregisterAllEvents = function(self)
                        resets = resets + 1
                        return unregister(self)
                    end
                    prompt.onAccept()
                    assert(not g[key] and notices == 1 and resets == 1 and not events.events.SPELLS_CHANGED, mode)
                    if mode == "regen" then
                        apply.Quiesce(true)
                        mw.world.widgets:SetCombat(true)
                        mw.world:FireEvent("PLAYER_REGEN_ENABLED")
                        assert(notices == 1 and resets == 1)
                        mw.world.widgets:SetCombat(false)
                        mw.world:FireEvent("PLAYER_REGEN_ENABLED")
                    end
                    Check(mode, false, mode == "subscriber")
                    events.UnregisterAllEvents = unregister
                    local expected = mode == "subscriber" and 2 or 1
                    assert(notices == expected and resets == expected, mode .. " settings/rebuilds " .. notices .. "/" .. resets)
                    core.KickReady.Unregister(owner)
                end
                PendingReset("unit")
                PendingReset("regen")
                PendingReset("full")
                g.kickReadyShowTarget = true
                backend.Set("target", "HIDE", g)
                assert(apply.RequestCastbarUnit("target", "HIDE"))
                Check("Hidden target", false, false)
                PendingReset("subscriber")
                g.kickReadyShowTarget = factory.kickReadyShowTarget
                backend.Set("target", oldBackend, g)
                assert(apply.RequestCastbarUnit("target", "RESTORE"))
                Check("Restore target", false, false)
            end
        else
            g[key] = true
            assert(M.ResetPageToDefaults("uf_" .. unit))
            assert(g[key], "unsupported frame reset took " .. key)
            g[key] = factory[key]
        end
    end
    M.ShowPrompt = show
    assert(M.ResetHistorySession())
    mw:RunTimers()
end

-- A running nameplate module stays registered while its shared switch is off.
do
    local env, learned = mw.env, false
    local class, book = env.UnitClass, env.C_SpellBook
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.C_SpellBook = { IsSpellKnown = function(id) return learned and id == 2139 end }
    local ready, plates, other = core.KickReady, {}, {}
    local unregister, rebuilds, notices = events.UnregisterAllEvents, 0, 0
    assert(core.UF.spawned)
    local function OnPlateChange(reason)
        if reason == "settings" then notices = notices + 1 end
    end
    assert(ready.Register(plates, OnPlateChange))
    events.UnregisterAllEvents = function(self)
        rebuilds = rebuilds + 1
        return unregister(self)
    end
    local function Check(action, on, listening, ...)
        rebuilds, notices = 0, 0
        assert(action(...))
        mw:RunTimers()
        assert(ready.Look().show == on, "wrong nameplate switch after reset or history")
        assert((events.events.SPELLS_CHANGED == true) == listening, "wrong nameplate spellbook subscription")
        assert(rebuilds == 1 and notices == 1, "nameplate rebuilds/settings: " .. rebuilds .. "/" .. notices)
    end
    g.kickReadyShowNameplates = true
    M.GlobalPage.ApplyKickReady()
    mw:RunTimers()
    M.SyncExternalHistoryState()
    assert(events.events.SPELLS_CHANGED)
    -- The public page key is distinct from the All frames destination used by the editor.
    notices, rebuilds = 0, 0
    assert(M.ResetPageToDefaults("opt_castbar"))
    assert(not ready.Look().show and not events.events.SPELLS_CHANGED and notices == 1,
        "public castbar reset left the plate consumer enabled until the timer")
    core.ApplyService.Quiesce(true)
    mw.world.widgets:SetCombat(true)
    mw:RunTimers()
    assert(not events.events.SPELLS_CHANGED and not M.Undo())
    mw.world.widgets:SetCombat(false)
    mw.world:FireEvent("PLAYER_REGEN_ENABLED")
    mw:RunTimers()
    assert(notices == 1 and rebuilds == 1, "public castbar reset repeated after combat")
    Check(M.Undo, true, true)
    Check(M.Redo, false, false)
    Check(M.Undo, true, true)
    Check(M.ResetPageToDefaults, false, false, "frame_defaults")
    Check(M.Undo, true, true)
    assert(ready.Register(other, function() end, true))
    ready.SetActive(other, true)
    Check(M.Redo, false, true)
    assert(events.events.SPELL_UPDATE_COOLDOWN)
    ready.Unregister(other)
    assert(not events.events.SPELLS_CHANGED and not events.events.SPELL_UPDATE_COOLDOWN)
    Check(M.Undo, true, true)
    assert(ready.SlotCount() == 0)
    learned = true
    mw.world:FireEvent("SPELLS_CHANGED")
    assert(ready.Spell(1) == 2139, "Undo missed a newly learned Counterspell")
    Check(M.Redo, false, false)

    local function Toggle(key)
        M.CaptureHistory(key, "opt_castbar:toggle:" .. key, function()
            g[key] = not g[key]
            M.GlobalPage.ApplyKickReady()
        end, "general")
        mw:RunTimers()
        assert(M.GetHistoryState().canResetAll)
    end
    Toggle("kickReadyShowNameplates")
    assert(M.ClearHistory())
    Toggle("kickReadyShowNameplates")
    Check(M.CancelHistorySurface, true, true, "menu", true)
    Toggle("kickReadyShowNameplates")
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    assert(not M.ResetHistorySession() and not events.events.SPELLS_CHANGED)
    mw.world.widgets:SetCombat(true)
    assert(not M.ResetHistorySession())
    mw.world.widgets:SetCombat(false)
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    Check(M.ResetHistorySession, true, true)
    for unit, key in pairs(core.Castbars.KickReadyUnits.ShowKey) do
        if M.SupportsFrameScope(unit) then
            Toggle(key)
            assert(g[key])
            Check(M.ResetHistorySession, true, true)
            assert(not g[key])
        end
    end
    Toggle("kickReadyShowNameplates")
    Check(M.Undo, true, true)
    Check(M.Redo, false, false)
    Check(M.Undo, true, true)
    Toggle("kickReadyShowTarget")
    Check(M.Undo, true, true)
    assert(not g.kickReadyShowTarget)
    Check(M.Redo, true, true)
    assert(g.kickReadyShowTarget)
    Check(M.Undo, true, true)
    Check(M.ResetPageToDefaults, false, false, "opt_castbar")
    Check(M.Undo, true, true)
    Check(M.Redo, false, false)

    local hasPlates = core.SuiteLink.HasNameplateKickReady
    core.SuiteLink.HasNameplateKickReady = function() return true end
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    -- CDM subscribes independently of the nameplate switch.
    assert(ready.Register(other, function() end, true))
    ready.Unregister(plates)
    local locked, plateRow = Rows.Show(mw, "all frames", "general.kickReadyShowNameplates")
    assert(ready.HasConsumers() and not locked:IsEnabled(), "CDM alone unlocked the nameplate switch")
    assert(locked._msuf2DisabledReason(locked):find("Nameplates", 1, true))
    local saved = g.kickReadyShowNameplates
    locked:Click()
    mw:RunTimers()
    assert(g.kickReadyShowNameplates == saved, "CDM alone allowed a nameplate write")
    local access = M.EditorSpecs.RowAccess(plateRow, "all frames")
    assert(ready.Register(plates, OnPlateChange))
    assert(access.enabled() and not access.decl.reason(), "CDM blocked a registered nameplate consumer")
    ready.Unregister(other)
    Rows.Open(mw, "player")
    local switch, _, ui, part = Rows.Show(mw, "all frames", "general.kickReadyShowNameplates")
    assert(switch:IsEnabled())
    -- Both a direct command and the inspector reset fall back to a general history apply.
    M.SyncExternalHistoryState()
    switch._msuf2CommandAction.set(true)
    mw:RunTimers()
    Check(M.Undo, false, false)
    Check(M.Redo, true, true)
    local show, prompt = M.ShowPrompt
    M.ShowPrompt = function(_, spec) prompt = spec return true end
    assert(M.UnitEditorReset.Prompt(ui, part))
    Check(prompt.onAccept, false, false)
    Check(M.Undo, true, true)
    Check(M.Redo, false, false)
    -- Reset the whole section in one action, including the plate switch and a changed style.
    local target = Rows.Show(mw, "all frames", "general.kickReadyShowTarget")
    target:Click()
    switch:Click()
    mw:RunTimers()
    g.kickReadyStyle = "box"
    M.GlobalPage.ApplyKickReady()
    mw:RunTimers()
    M.SyncExternalHistoryState()
    local _, row = Rows.Find(ui, "general.kickReadyShowTarget")
    local command = M.EditorSpecs.RowAccess(row, "all frames").command
    local set = command.set
    command.set = function() return false end
    assert(M.UnitEditorReset.Prompt(ui, part))
    rebuilds, notices = 0, 0
    assert(not prompt.onAccept())
    command.set = set
    assert(g.kickReadyShowTarget and ready.Look().show and g.kickReadyStyle == "box")
    assert(rebuilds == 0 and notices == 0, "a refused reset published an intermediate state")
    mw:RunTimers()
    assert(M.UnitEditorReset.Prompt(ui, part))
    rebuilds, notices = 0, 0
    assert(prompt.onAccept())
    assert(not g.kickReadyShowTarget and not ready.Look().show and g.kickReadyStyle == factory.kickReadyStyle)
    assert(not events.events.SPELLS_CHANGED and notices == 1 and rebuilds == 1,
        "section reset immediate rebuilds/settings: " .. rebuilds .. "/" .. notices)
    mw.world.widgets:SetCombat(true)
    core.ApplyService.Quiesce(true)
    mw.world:FireEvent("PLAYER_REGEN_ENABLED")
    mw.world.widgets:SetCombat(false)
    mw.world:FireEvent("PLAYER_REGEN_ENABLED")
    mw:RunTimers()
    assert(rebuilds == 1 and notices == 1, "section reset repeated its settings after combat")
    Check(M.Undo, true, true)
    assert(g.kickReadyShowTarget and g.kickReadyStyle == "box")
    Check(M.Redo, false, false)
    target:Click()
    switch:Click()
    mw:RunTimers()
    assert(M.UnitEditorReset.Prompt(ui, part))
    rebuilds, notices = 0, 0
    assert(prompt.onAccept())
    assert(notices == 1 and rebuilds == 1)
    target:Click()
    mw:RunTimers()
    assert(g.kickReadyShowTarget and notices == 2 and rebuilds == 2, "reset swallowed a later castbar change")
    target:Click()
    mw:RunTimers()
    M.ShowPrompt = show
    rebuilds, notices = 0, 0
    switch:Click()
    switch:Click()
    assert(not g.kickReadyShowNameplates and notices == 2 and not events.events.SPELLS_CHANGED, "late nameplate shutdown")
    mw.world.widgets:SetCombat(true)
    core.ApplyService.Quiesce(true)
    mw.world.widgets:SetCombat(false)
    mw.world:FireEvent("PLAYER_REGEN_ENABLED")
    mw:RunTimers()
    assert(rebuilds == 2 and notices == 2, "repeated nameplate change after combat")
    -- A cast already on screen needs the final look even if combat defers the appearance pass.
    switch:Click()
    mw:RunTimers()
    local function CombatLook(key)
        core.ApplyService.Quiesce(true)
        mw.world.widgets:SetCombat(true)
        mw:RunTimers()
        assert(notices == 1, key .. " did not reach a running cast before lockdown")
        mw.world:FireEvent("PLAYER_REGEN_ENABLED")
        mw.world.widgets:SetCombat(false)
        mw.world:FireEvent("PLAYER_REGEN_ENABLED")
        mw:RunTimers()
        assert(notices == 1, key .. " repeated after combat")
    end
    local function ChangeLook(key, value, drag)
        local _, row = Rows.Show(mw, "all frames", "general." .. key)
        local command = M.EditorSpecs.RowAccess(row, "all frames").command
        notices, rebuilds = 0, 0
        if drag then
            command.set(19)
            command.set(21)
            assert(notices == 0, "drag steps repainted the plate")
        end
        command.set(value)
        assert(g[key] == value)
        CombatLook(key)
    end
    ChangeLook("kickReadyStyle", "box")
    ChangeLook("kickReadyAutoSize", false)
    ChangeLook("kickReadySize", 23, true)
    assert(ready.Look().boxSize == 23)
    assert(M.Undo())
    mw:RunTimers()
    assert(ready.Look().boxSize ~= 23)
    assert(M.Redo())
    mw:RunTimers()
    assert(ready.Look().boxSize == 23)
    ChangeLook("kickReadyAnchor", "TOP")
    ChangeLook("kickReadyOffsetX", 23, true)
    ChangeLook("kickReadyOffsetY", -11, true)
    assert(ready.Look().boxAnchor == "TOP" and ready.Look().boxOffsetX == 23 and ready.Look().boxOffsetY == -11)
    local targetSwitch, _, editor = Rows.Show(mw, "all frames", "general.kickReadyShowTarget")
    targetSwitch:Click()
    assert(M.SetCastbarPreviewUnit("target"))
    mw:RunTimers()
    local grip = assert(editor.castPreview.kickPlacementSpec)
    for _, point in ipairs({ { -6, -11 }, { -6, 13 }, { 17, 22 } }) do
        notices = 0
        assert(grip.save(point[1], point[2]) and notices == 0)
        CombatLook("preview grip")
        assert(ready.Look().boxOffsetX == point[1] and ready.Look().boxOffsetY == point[2])
    end
    assert(M.ResetPageToDefaults("frame_defaults"))
    mw:RunTimers()
    -- A new enemy cast can start before combat releases the appearance queue.
    if ready.timeProjectionSupported then
        switch:Click()
        mw:RunTimers()
        for _, field in ipairs({ "marker", "segment" }) do
            local key = field == "marker" and "kickReadyTimeMarker" or "kickReadyTimeSegment"
            local widget = Rows.Show(mw, "all frames", "general." .. key)
            assert(widget:IsEnabled() and not ready.Look()[field])
            notices, rebuilds = 0, 0
            widget:Click()
            core.ApplyService.Quiesce(true)
            mw.world.widgets:SetCombat(true)
            mw:RunTimers()
            assert(ready.Look()[field] and notices == 1, field .. " reached casts before its settings notification")
            mw.world:FireEvent("PLAYER_REGEN_ENABLED")
            mw.world.widgets:SetCombat(false)
            mw.world:FireEvent("PLAYER_REGEN_ENABLED")
            mw:RunTimers()
            assert(notices == 1 and rebuilds == 1, field .. " repeated after combat")
            widget:Click()
            mw:RunTimers()
            assert(not ready.Look()[field] and notices == 2 and rebuilds == 2)
        end
        switch:Click()
        mw:RunTimers()
    else
        assert(not M.SupportsSearchTarget("opt_castbar", "general.kickReadyTimeMarker"))
        assert(not M.SupportsSearchTarget("opt_castbar", "general.kickReadyTimeSegment"))
    end
    core.SuiteLink.HasNameplateKickReady = hasPlates

    -- Direct bridge/full pairs also deliver the final look just once.
    Check(core.NameplateSettings.Apply, true, true, { general = { kickReadyShowNameplates = true } })
    Check(core.NameplateSettings.Apply, false, false, { clear = { "general.kickReadyShowNameplates" } })
    rebuilds, notices = 0, 0
    core.ProfileRuntime.Apply("PROFILE_SWITCH", false)
    assert(rebuilds == 1 and notices == 1, "profile rebuilds/settings: " .. rebuilds .. "/" .. notices)

    -- Standalone and single-unit changes have no full appearance pass to notify consumers.
    Check(core.ApplyService.RequestCastbarUnit, false, false, "target", "TEST")
    rebuilds, notices = 0, 0
    core.PublicGlobals.MSUF_Castbars_OnSettingsChanged("TEST")
    assert(rebuilds == 1 and notices == 1)
    -- A new change from a consumer belongs to the next flush, even across combat.
    local calls = 0
    assert(ready.Register(other, function(reason)
        if reason ~= "settings" then return end
        calls = calls + 1
        if calls == 1 then core.ApplyService.RequestCastbarUnit("target", "TEST") end
    end, true))
    ready.SetActive(other, true)
    rebuilds, notices = 0, 0
    assert(core.ApplyService.RequestCastbars("TEST"))
    mw.world.widgets:SetCombat(true)
    mw:RunTimers()
    mw.world:FireEvent("PLAYER_REGEN_ENABLED")
    assert(rebuilds == 0 and notices == 0 and calls == 0)
    mw.world.widgets:SetCombat(false)
    mw.world:FireEvent("PLAYER_REGEN_ENABLED")
    assert(rebuilds == 1 and notices == 1 and calls == 1)
    mw:RunTimers()
    assert(rebuilds == 2 and notices == 2 and calls == 2 and events.events.SPELL_UPDATE_COOLDOWN)
    ready.Unregister(other)
    assert(not events.events.SPELLS_CHANGED and not events.events.SPELL_UPDATE_COOLDOWN)
    assert(M.ClearHistory())
    env.UnitClass, env.C_SpellBook = class, book
    events.UnregisterAllEvents = unregister
    ready.Unregister(plates)
    assert(M.ResetHistorySession())
    mw:RunTimers()
end

-- The Boss page also edits the shared marker and the interrupt indicator on Boss castbars.
do
    local api, query = M.Search._CoreAPI, "Highlight style"
    api.RunSearchInputQuery(query, false)
    mw:RunTimers()
    local hit
    for _, row in ipairs(api.SearchPages(query)) do
        if row.key == "uf_boss" then hit = row break end
    end
    assert((hit ~= nil) == core.Client.SupportsUnit("boss"), flavor .. ": wrong Boss search availability")
    if hit then
        local opened, _, exact = api.OpenSearchTarget(hit.key, query, hit.label, nil, hit.route, hit.exactTarget)
        mw:RunTimers()
        local ui = M.cache[M.activeKey].editorUI
        assert(opened and exact and ui.scope == "boss" and ui.inspectedSetting.savedKey == "general.bossTargetHighlightStyle")
        local function Access(key)
            for _, part in ipairs(ui.parts) do
                for _, row in ipairs(part.pending or part.settings) do
                    if row.savedKey == key then return assert(M.EditorSpecs.RowAccess(row, "boss")) end
                end
            end
            error("missing Boss setting " .. key)
        end
        local style = Access("general.bossTargetHighlightStyle")
        local frame = core.UF.GetFrame("boss1") or core.UF.Factory.SpawnAll() and core.UF.GetFrame("boss1")
        local show, prompt = M.ShowPrompt
        M.ShowPrompt = function(_, spec) prompt = spec return true end
        local function Ask()
            prompt = nil
            ui.mod.adapter.HeaderSecondaryAction("boss").click()
            return assert(prompt)
        end
        local db = M.EnsureDB()
        local function Default(why)
            local b = frame.MSUFSpec.border
            for _, key in ipairs({ "bossTargetHighlightStyle", "bossTargetOutlineMode", "bossTargetHighlightEnabled",
                "bossTargetHighlightColor", "kickReadyShowBoss" }) do
                assert(core.ProfileFields.Equal(g[key], factory[key]), flavor .. ": " .. why .. " left " .. key)
            end
            assert(style.get() == "BORDER" and core.BossTargetIndicator.HasBorder(b) and not core.BossTargetIndicator.HasMarker(b))
            assert(b.bossTargetR == factory.bossTargetHighlightColor[1] and b.bossTargetSize == 24 and not b.bossTargetMultipleOnly)
            assert(b.bossTargetAnchor == "LEFT" and b.bossTargetDirection == "RIGHT" and b.bossTargetLayout == "SINGLE")
            assert(b.bossTargetX == -28 and b.bossTargetY == 0)
            assert(not events.events.SPELLS_CHANGED, why .. " kept the Boss interrupt listener")
        end
        for _, key in ipairs({ "kickReadyShowTarget", "kickReadyShowFocus", "kickReadyShowArena", "enableFocusKickIcon" }) do
            g[key] = false
        end
        core.Castbars.KickReady.KickReady_RefreshAll()
        Default("fresh profile")
        g.cooldownAnchorLayoutY, g.bossCastbarTestMode, db.target.width = -321, true, 321
        g.npcTypeBoss, db.auras3.shared.animateNewIcons = false, not animation
        style.set("ARROW")
        Access("boss.bossTargetIndicatorSize").set(40)
        Access("boss.bossTargetIndicatorAnchor").set("TOP")
        Access("boss.bossTargetIndicatorDirection").set("UP")
        Access("boss.bossTargetIndicatorLayout").set("BOTH_IN")
        Access("boss.bossTargetIndicatorOffsetX").set(11)
        Access("boss.bossTargetIndicatorOffsetY").set(12)
        Access("boss.bossTargetMultipleOnly").set(true)
        Access("general.bossTargetHighlightColor").set(.23, .44, .77)
        Access("general.kickReadyShowBoss").set(true)
        mw:RunTimers()
        M.SyncExternalHistoryState()
        local function Edited()
            local b = frame.MSUFSpec.border
            assert(style.get() == "ARROW" and core.BossTargetIndicator.HasMarker(b) and b.bossTargetSize == 40)
            assert(b.bossTargetMultipleOnly and b.bossTargetR == .23 and g.kickReadyShowBoss and events.events.SPELLS_CHANGED)
            assert(b.bossTargetAnchor == "TOP" and b.bossTargetDirection == "UP" and b.bossTargetLayout == "BOTH_IN")
            assert(b.bossTargetX == 11 and b.bossTargetY == 12)
        end
        Edited()
        db.boss.oocFadeEnabled = not fresh.boss.oocFadeEnabled
        M.SyncExternalHistoryState()
        ui:SelectPart("Opacity")
        mw:RunTimers()
        assert(M.UnitEditorReset.Prompt(ui, ui.partByKey.Opacity))
        assert(prompt.onAccept())
        mw:RunTimers()
        assert(db.boss.oocFadeEnabled == fresh.boss.oocFadeEnabled)
        Edited()
        local canceled = Ask()
        assert(canceled.text:find("On Boss castbars", 1, true), canceled.text)
        canceled.onCancel()
        assert(canceled.onAccept() == false)
        Edited()
        local pending = Ask()
        core.Util.InCombat("PLAYER_REGEN_DISABLED")
        assert(pending.onAccept() == false)
        mw.world.widgets:SetCombat(true)
        assert(not M.ShowPageResetConfirm("uf_boss") and not M.ResetPageToDefaults("uf_boss"))
        mw.world.widgets:SetCombat(false)
        core.Util.InCombat("PLAYER_REGEN_ENABLED")
        Edited()
        Ask().onAccept()
        mw:RunTimers()
        Default("Reset Boss")
        assert(g.cooldownAnchorLayoutY == -321 and g.bossCastbarTestMode and db.target.width == 321)
        assert(g.npcTypeBoss == false and db.auras3.shared.animateNewIcons == not animation)
        assert(M.Undo())
        mw:RunTimers()
        Edited()
        assert(M.Redo())
        mw:RunTimers()
        Default("Redo")
        style.set("OFF")
        mw:RunTimers()
        assert(not frame.MSUFSpec.border.bossTarget and g.bossTargetHighlightEnabled == false)
        M.SyncExternalHistoryState()
        Ask().onAccept()
        mw:RunTimers()
        Default("Reset from Off")
        assert(M.Undo())
        mw:RunTimers()
        assert(style.get() == "OFF" and g.bossTargetHighlightEnabled == false and g.bossTargetOutlineMode == 0)
        assert(M.Redo())
        mw:RunTimers()
        Default("Redo from Off")
        g.bossTargetOutlineMode, g.bossTargetHighlightEnabled, g.bossTargetHighlightColor = nil, nil, nil
        g.kickReadyShowBoss, db.boss.bossTargetOutlineMode = nil, 0
        M.SyncExternalHistoryState()
        Ask().onAccept()
        mw:RunTimers()
        Default("missing keys and local override")
        assert(db.boss.bossTargetOutlineMode == fresh.boss.bossTargetOutlineMode)
        M.ShowPrompt = show
        assert(M.ResetHistorySession())
        mw:RunTimers()
    end
end

-- A whole Boss reset includes every numbered aura lane and the family's custom containers.
if M.SupportsFrameScope("boss") then
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local key = "auras3.perUnit.boss1.layoutShared.buffCooldownDecimalSeconds"
    local slider, row, ui = Rows.Show(mw, "boss", key)
    local db, a3 = M.EnsureDB(), core.MSUF_Auras3
    local model, read = a3.MenuModel, M.UnitEditorReset.Read
    local show, prompt = M.ShowPrompt
    M.ShowPrompt = function(_, spec) prompt = spec return true end
    local function Ask()
        prompt = nil
        ui.mod.adapter.HeaderSecondaryAction("boss").click()
        return assert(prompt)
    end
    MenuWorld.FireScript(slider, "OnValueChanged", 7)
    mw:RunTimers()
    assert(read(db, key) == 7)
    M.SyncExternalHistoryState()
    local question = Ask()
    question.onAccept()
    mw:RunTimers()
    assert(read(db, key) == read(fresh, key), "Boss page reset kept the buff threshold")
    assert(question.text:find(row.label, 1, true) and question.text:find("7 > 3", 1, true), question.text)
    assert(not question.text:find("not auras", 1, true) and question.text:find("custom containers", 1, true))
    db.auras3.perUnit.boss5.layoutShared.buffCooldownDecimalSeconds = 12
    local sibling = Ask()
    assert(sibling.text:find("Boss 5", 1, true) and sibling.text:find("12 > 3", 1, true), sibling.text)
    sibling.onCancel()
    db.auras3.perUnit.boss5.layoutShared.buffCooldownDecimalSeconds = 3
    assert(M.Undo())
    mw:RunTimers()
    assert(read(db, key) == 7)

    local custom = "auras3.customContainers.perUnit.boss.items.1.enabled"
    local button = Rows.Show(mw, "boss", custom)
    button:Click()
    mw:RunTimers()
    assert(read(db, custom))
    local customQuestion = Ask()
    assert(customQuestion.text:find("Custom container 1", 1, true) and customQuestion.text:find("On > Off", 1, true), customQuestion.text)
    customQuestion.onCancel()
    local a = db.auras3
    model.CustomContainer("boss", 1, true).spellIDs = "774"
    model.CustomContainer("boss", 4, true).enabled = true
    model.CustomContainer("target", 1, true).spellIDs = "123"
    a.customDisplays.shared.items = { { enabled = true, spellIDs = "345" } }
    a.customDisplays.perUnit.boss = { override = true, items = { { enabled = true, spellIDs = "678" } } }
    g.frameDefaults = { cooldownDecimalSeconds = 4, showStackCount = false }
    a.perUnit.boss2.layoutShared.buffCooldownDecimalSeconds = 6
    a.perUnit.boss3.layoutShared.buffCooldownDecimalSeconds = 4
    a.perUnit.boss4.layoutShared.showBuffs = false
    a.perUnit.boss5.layoutShared.debuffCooldownDecimalSeconds = 11
    a.perUnit.boss5.overrideStyle, a.perUnit.boss1.overrideFilters = false, false
    a.perUnit.boss1.blacklist = { buffs = { hidePermanent = true } }
    a.showBoss, a.shared.roundUpDurationText = false, true
    g.kickReadyShowBoss = true
    a3.BumpRuntimeConfig()
    M.SyncExternalHistoryState()
    local before = M.DeepCopy(a)
    local function Check(edited)
        local now = db.auras3
        assert(core.ProfileFields.Equal(now.shared, before.shared) and core.ProfileFields.Equal(now.perUnit.target, before.perUnit.target))
        assert(now.customContainers.perUnit.target.items[1].spellIDs == "123" and now.customDisplays.shared.items[1].spellIDs == "345")
        assert(g.frameDefaults.cooldownDecimalSeconds == 4 and g.frameDefaults.showStackCount == false)
        assert(g.kickReadyShowBoss == edited and now.showBoss == not edited)
        if edited then
            assert(core.ProfileFields.Equal(now.perUnit, before.perUnit) and core.ProfileFields.Equal(now.customContainers, before.customContainers))
            assert(core.ProfileFields.Equal(now.customDisplays, before.customDisplays))
            return
        end
        for _, unit in ipairs(a3.LaneKeySchema.UNIT_FAMILIES.boss) do
            local record = now.perUnit[unit]
            assert(record.overrideStyle == fresh.auras3.perUnit[unit].overrideStyle and record.blacklist == nil)
            for _, kind in ipairs({ "buff", "debuff" }) do
                assert(record.layoutShared[kind .. "CooldownDecimalSeconds"] == 4 and record.layoutShared[kind .. "ShowStackCount"] == false)
            end
        end
        assert(now.perUnit.boss4.layoutShared.showBuffs and now.perUnit.boss1.overrideFilters)
        assert(not now.customDisplays.perUnit.boss)
        for index = 1, 4 do
            local item = model.CustomContainer("boss", index, true)
            assert(not item.enabled and item.spellIDs == "" and item.placed.cooldownDecimalSeconds == 4 and item.placed.showStacks == false)
        end
    end
    local cancel = Ask()
    assert(cancel.text:find("7 > 4", 1, true), cancel.text)
    cancel.onCancel()
    Check(true)
    local blocked = Ask()
    core.Util.InCombat("PLAYER_REGEN_DISABLED")
    assert(blocked.onAccept() == false)
    core.Util.InCombat("PLAYER_REGEN_ENABLED")
    Check(true)
    Ask().onAccept()
    mw:RunTimers()
    Check(false)
    assert(M.Undo())
    mw:RunTimers()
    Check(true)
    assert(M.Redo())
    mw:RunTimers()
    Check(false)
    assert(Rows.Show(mw, "boss", key)._msuf2CommandAction.get() == 4)
    M.ShowPrompt = show
    assert(M.ResetHistorySession())
    mw:RunTimers()
end

-- Opening the page and changing screen height can rescale untouched offsets, including rounding on a second move.
do
    assert(mw:Select("uf_pettarget"))
    local screen, height = mw.env.UIParent, mw.env.UIParent:GetHeight()
    local show, prompt = M.ShowPrompt
    M.ShowPrompt = function(_, spec) prompt = spec return true end
    local function Untouched()
        local pet = mw.env.MSUF_DB.pettarget
        local before = M.DeepCopy(pet)
        assert(M.ShowPageResetConfirm("uf_pettarget"))
        assert(prompt.text == M.BuildPageResetWarning("uf_pettarget"), flavor .. ": untouched Pet Target at " .. screen:GetHeight() .. ":\n" .. prompt.text)
        assert(core.ProfileFields.Equal(pet, before), "the question changed Pet Target")
        prompt.onCancel()
    end
    for _, h in ipairs({ height, 768, 1440, height }) do
        screen:SetHeight(h)
        Untouched()
        core.UF.Config.CompileSpec("pettarget", {}, false)
        Untouched()
    end

    if flavor == "Forever" then
        local db, config = mw.env.MSUF_DB, core.UF.Config
        local function Compare(unit, moved)
            local page = "uf_" .. unit
            assert(mw:Select(page))
            config.CompileSpec(unit, {}, false)
            local conf = db[unit]
            local before = M.DeepCopy(conf)
            M.SyncExternalHistoryState()
            assert(M.ShowPageResetConfirm(page))
            assert(db[unit] == conf and core.ProfileFields.Equal(conf, before), "the question changed " .. unit)
            local text = prompt.text
            prompt.onAccept()
            mw:RunTimers()
            config.CompileSpec(unit, {}, false)
            for _, axis in ipairs({ "X", "Y" }) do
                local key = "offset" .. axis
                local old, new = before[key], db[unit][key]
                assert((math.abs(old - new) >= 1e-6) == moved, unit .. " " .. axis .. " unexpected reset " .. old .. " > " .. new)
                local said = tonumber(text:match("Anchor " .. axis .. "   %S+ > (%S+)"))
                assert(moved and said and math.abs(said - new) < 1e-6 or not moved and not said,
                    unit .. " " .. axis .. " reset " .. old .. " > " .. new .. ", question:\n" .. text)
            end
        end
        -- A 6.50 upgrade clears the reference, which attached frames never regain.
        config.PreserveUpgradePositions(db)
        for _, unit in ipairs({ "focus", "pet", "targettarget" }) do
            assert(not db[unit].screenPositionHeight)
            Compare(unit, false)
        end
        db.focus.anchorToUnitframe, db.focus.anchorFrameName = "FREE", nil
        db.focus.offsetX, db.focus.offsetY = -600, 300
        Compare("focus", true)

        -- The reset keeps the global anchor but replaces the frame's own anchor.
        config.CompileSpec("pettarget", {}, false)
        local anchor = db.general.anchorName
        mw.env.ResetAnchor = mw.env.CreateFrame("Frame", "ResetAnchor", screen)
        db.general.anchorName = "ResetAnchor"
        Compare("pettarget", true)
        db.general.anchorName = anchor
        config.CompileSpec("pettarget", {}, false)
        db.pettarget.anchorToUnitframe, db.pettarget.offsetX = "player", 10
        screen:SetHeight(768)
        Compare("pettarget", true)
        screen:SetHeight(height)
        config.CompileSpec("pettarget", {}, false)
    end

    M.ShowPrompt = show
end

local OWN = {
    player = { castbarPlayerOffsetX = 77, castbarPlayerOffsetY = -240, castbarPlayerBarWidth = 420, castbarPlayerBarHeight = 30,
        castbarPlayerDetached = true, castbarPlayerIconZoom = 80, castbarPlayerMatchWidth = "utility", castbarPlayerShowTargetName = true,
        castbarPlayerTargetNameFontSize = 22, showGCDBar = true, gcdBarDetached = true, gcdBarX = 12, gcdBarWidth = 333,
        gcdBarColorEnabled = true, gcdBarColor = { .91, .12, .34 } },
    target = { castbarTargetOffsetY = 60, castbarTargetBarWidth = 350, enableTargetCastbar = false, castbarTargetBackend = "HIDE" },
    focus = { castbarFocusBarWidth = 300, enableFocusKickIcon = true, focusKickIconOffsetX = 55 },
    boss = { bossCastbarOffsetX = -40, bossCastbarWidth = 260 },
}
local SHARED = { castbarShakeStrength = 3, powerGradientDirUp = true, powerGradientDirRight = false, powerGradientDirection = "UP",
    statusIconsUseMidnightStyle = true }
local function Seed()
    for _, keys in pairs(OWN) do for key, value in pairs(keys) do g[key] = value end end
    for key, value in pairs(SHARED) do g[key] = value end
end
local function Check(keys, reset, why)
    for key, value in pairs(keys) do
        local want
        if reset then want = factory[key] else want = value end
        assert(g[key] == want or (not want and not g[key]),
            flavor .. ": " .. why .. ": " .. key .. " is " .. tostring(g[key]) .. ", not " .. tostring(want))
    end
end

Seed()
g.bossTargetHighlightStyle = "DIAMOND"
mw.env.MSUF_DB.auras3.shared.animateNewIcons = not animation
assert(M.ResetPageToDefaults("frame_defaults"))
mw:RunTimers()
for unit, keys in pairs(OWN) do Check(keys, false, "All frames reset took the castbar of " .. unit) end
Check(SHARED, true, "All frames reset left a shared setting")
assert(g.bossTargetHighlightStyle == factory.bossTargetHighlightStyle, "All frames reset left the Boss marker")
assert(mw.env.MSUF_DB.auras3.shared.animateNewIcons == animation, "All frames reset left the new icon animation")

do
    local db = mw.env.MSUF_DB
    M.GlobalBarsParts.ApplySlantedPreset(M.cache.frame_defaults.editorUI.ctx)
    assert(db.player.frameBarShape == "SLANTED" and db.gf_party.frameBarShape == "SLANTED",
        "the real Slanted bars preset did not mark unit and group frames")
    db.bars.slantedBarStrength = 0.63
    assert(M.ResetPageToDefaults("frame_defaults"), "All frames reset failed after slanting bars")
    mw:RunTimers()
    local factoryProfile = core.MSUF_CreateFactoryDefaultProfile()
    for _, scope in ipairs({ "player", "gf_party" }) do
        local expected = factoryProfile[scope] and factoryProfile[scope].frameBarShape
        assert(db[scope].frameBarShape == expected,
            "All frames reset left the " .. scope .. " SLANTED override")
    end
    assert(db.bars.slantedBarStrength == factoryProfile.bars.slantedBarStrength,
        "All frames reset left the slanted bar strength")
end

for unit in pairs(OWN) do
    Seed()
    g.bossTargetHighlightStyle = "CROSS"
    assert(M.ResetPageToDefaults("uf_" .. unit))
    mw:RunTimers()
    for other, keys in pairs(OWN) do Check(keys, other == unit, "Reset " .. unit .. ", castbar of " .. other) end
    Check(SHARED, false, "Reset " .. unit .. " changed a shared setting")
    if unit ~= "boss" or not core.Client.SupportsUnit("boss") then
        assert(g.bossTargetHighlightStyle == "CROSS", unit .. " reset changed an unrelated Boss marker")
    end
end

Seed()
local player, factoryPlayer = mw.env.MSUF_DB.player, core.MSUF_CreateFactoryDefaultProfile().player
player.showName, player.showHP = not factoryPlayer.showName, not factoryPlayer.showHP
M.SelectPage("uf_player")
mw:RunTimers()
local asked
M.ShowPrompt = function(_, spec) asked = spec.text return true end
assert(M.ShowPageResetConfirm("uf_player"))
local listed = asked:match("^(.-)\n\n")
local _, lines = listed:gsub("\n", "")
assert(lines == 3 and listed:match("\nand %d+ more$"), "the question hides further changes:\n" .. listed)

local function CheckPetTarget(want, why)
    local saved, wrong = M.DeepCopy(mw.env.MSUF_DB.pettarget), {}
    -- Compare the reset at the current screen height. Undo must restore the exact saved values.
    if want == newPetTarget then
        local filled = core.PublicGlobals.MSUF_NormalizeProfileDefaults({ pettarget = M.DeepCopy(saved) }, true).pettarget
        for key in pairs(want) do
            if key:match("^texLayer") and saved[key] == nil then saved[key] = filled[key] end
        end
        if want.screenPositionMode == "relativeHeight" then
            want = M.DeepCopy(want)
            local height = mw.env.UIParent:GetHeight()
            core.ProfileFields.ScaleScreenPlace(want, height / want.screenPositionHeight)
            want.screenPositionHeight = height
        end
    end
    for key, value in pairs(want) do
        if type(value) ~= "table" and saved[key] ~= value then wrong[#wrong + 1] = key end
    end
    table.sort(wrong)
    assert(core.UF.Config.CompileSpec("pettarget", {}, false).enabled == want.enabled, flavor .. ": " .. why .. ": Pet Target is wrongly on or off")
    assert(#wrong == 0, flavor .. ": " .. why .. ": Pet Target has " .. #wrong .. " wrong settings: " .. table.concat(wrong, " "))
end
assert(newPetTarget.enabled == false and newPetTarget.offsetX, "a new profile has no Pet Target place")
local petTarget = mw.env.MSUF_DB.pettarget
petTarget.enabled, petTarget.offsetX, petTarget.offsetY, petTarget.width, petTarget.showName = true, 111, 222, 333, false
local ownPetTarget = M.DeepCopy(petTarget)
M.SyncExternalHistoryState()
M.SelectPage("uf_pettarget")
mw:RunTimers()
local accept
M.ShowPrompt = function(_, spec) asked, accept = spec.text, spec.onAccept return true end
assert(M.ShowPageResetConfirm("uf_pettarget"))
local question = asked
accept()
mw:RunTimers()
CheckPetTarget(newPetTarget, "Reset page")
local restored = mw.env.MSUF_DB.pettarget
assert(question:find("   111 > " .. restored.offsetX, 1, true) and question:find("   222 > " .. restored.offsetY, 1, true),
    flavor .. ": the question does not name the moved Pet Target and its reset position:\n" .. question)
assert(M.Undo())
mw:RunTimers()
CheckPetTarget(ownPetTarget, "Undo of Reset page")

-- The Edit Mode reset stores the same fresh place for a castbar on its frame, and 0/0 for a player castbar on the
-- Utility row, which only Retail and Forever have.
local em = core.EditModeController
local utility = core.Client.Family == "Mainline"
for _, unit in ipairs({ "player", "target", "focus", "boss", "arena" }) do
    local fields = core.Castbars.UNIT_CASTBAR[unit]
    g[fields.detached] = nil
    local moved = { [fields.x] = 40, [fields.y] = 200 }
    for key, value in pairs(moved) do g[key] = value end
    M.SyncExternalHistoryState()
    assert(em.CastPopup.ResetPosition(unit))
    mw:RunTimers()
    Check(moved, true, "Edit Mode reset, castbar of " .. unit)
    em.Undo.DoUndo()
    Check(moved, false, "Undo of the Edit Mode reset, castbar of " .. unit)
end
g.castbarPlayerAnchorToUtility = true
assert(em.CastPopup.ResetPosition("player"))
Check({ castbarPlayerOffsetX = 0, castbarPlayerOffsetY = 0 }, not utility, "Edit Mode reset with the Utility row on")

local public, swing = core.PublicGlobals, core.SwingTimer
local work = { suite = 0, swing = 0 }
mw.env.MSUFSuite_ApplyFontsFromMSUF = function() work.suite = work.suite + 1 end
if swing then
    local apply = swing.ApplyFonts
    swing.ApplyFonts = function(...) work.swing = work.swing + 1 return apply(...) end
end
-- The font on screen after `act`, and the followers it called.
local function Shown(act, ...)
    work.suite, work.swing = 0, 0
    assert(act(...) ~= false)
    for _ = 1, 12 do if #mw.world.widgets.timers > 0 then mw:RunTimers(500) end end
    return public.MSUF_FontPathKey, work.suite, work.swing
end
local function Arial()
    mw.env.MSUF_DB.general.fontKey = "ARIALN"
    public.MSUF_UpdateAllFonts_Immediate()
    M.SyncExternalHistoryState()
end
mw.env.MSUF_DB.general.fontKey = factory.fontKey
local own = Shown(public.MSUF_UpdateAllFonts_Immediate)
local arial = Shown(Arial)
assert(arial ~= own)
local font, suite, timer = Shown(M.ResetPageToDefaults, "opt_fonts")
assert(font == own and suite > 0 and (timer > 0) == (swing ~= nil), "the Fonts reset left the font on screen")
local function Expect(want, why, act, ...)
    local got, suiteCalls, swingCalls = Shown(act, ...)
    assert(got == want, flavor .. ": " .. why .. " left the font on screen at " .. tostring(got))
    assert(suiteCalls == suite and swingCalls == timer, flavor .. ": " .. why .. " did other font work than the Fonts reset: Suite "
        .. suiteCalls .. "/" .. suite .. ", swing timer " .. swingCalls .. "/" .. timer)
end
Shown(Arial)
local kept, unrelated = Shown(M.ResetPageToDefaults, "opt_bars")
assert(kept == arial and unrelated == 0, flavor .. ": the Bars reset did font work")
-- The Bars reset also takes a frame's own shield textures and highlight order.
do
    local scopes, new = { "player", "boss", "gf_party", "gf_raid" }, core.MSUF_CreateFactoryDefaultProfile()
    local own = { absorbBarTexture = "Own shield", healAbsorbBarTexture = "Own heal absorb", highlightPrioEnabled = true,
        highlightPrioOrder = { "purge", "dispel", "aggro" }, hlPrioOrder = { "purge", "dispel", "aggro" } }
    for _, scope in ipairs(scopes) do
        for key, value in pairs(own) do mw.env.MSUF_DB[scope][key] = M.DeepCopy(value) end
    end
    M.SyncExternalHistoryState()
    Shown(M.ResetPageToDefaults, "opt_bars")
    for _, scope in ipairs(scopes) do
        for key, value in pairs(own) do
            local now, want = mw.env.MSUF_DB[scope][key], (new[scope] or {})[key]
            assert(not core.ProfileFields.Equal(now, value) and (now == nil or want == nil or core.ProfileFields.Equal(now, want)),
                flavor .. ": the Bars reset kept " .. scope .. "." .. key)
        end
    end
    Shown(Arial)
end
-- The Bars reset and its Undo show on the frame at once: fill direction, own health colour and power segments. The reset
-- also takes the boss marker style.
do
    local general, player = mw.env.MSUF_DB.general, mw.env.MSUF_DB.player
    local frame = core.UF.GetFrame("player") or core.UF.Factory.SpawnAll() and core.UF.GetFrame("player")
    local health, power = assert(frame.hpBar), assert(frame.targetPowerBar or frame.powerBar)
    local function Look()
        local r, green, b = health:GetStatusBarColor()
        local tenths = power._msufTenthsContainer or power._msufTenths or power._msufPowerTenths
        return ("%s/%s %s %.2f,%.2f,%.2f %s"):format(health:GetOrientation(), tostring(health:GetReverseFill()),
            tostring(power:GetReverseFill()), r, green, b, tostring(tenths ~= nil and tenths:IsShown()))
    end
    local function Paint()
        core.ApplyService.RequestGeneralDomains("TEST", { applyAll = true, colors = true, power = true })
        mw:RunTimers()
        M.SyncExternalHistoryState()
        return Look()
    end
    local mode = general.barMode
    general.barMode, player.showPowerBar = "unified", true
    local plain = Paint()
    for key, value in pairs({ verticalFillBars = true, reverseFillBars = true, powerFillDirection = "rl", powerTenths = true,
        healthBarColorR = 0.1, healthBarColorG = 0.9, healthBarColorB = 0.2 }) do player[key] = value end
    general.bossTargetHighlightStyle = "ARROW"
    local edited = Paint()
    assert(edited ~= plain, "the edit does not show")
    Shown(M.ResetPageToDefaults, "opt_bars")
    assert(Look() == plain, flavor .. ": the Bars reset shows " .. Look() .. ", not " .. plain)
    assert(general.bossTargetHighlightStyle == factory.bossTargetHighlightStyle, flavor .. ": the Bars reset kept the boss marker")
    Shown(M.Undo)
    assert(Look() == edited, flavor .. ": Undo of the Bars reset shows " .. Look() .. ", not " .. edited)
    general.barMode = mode
    Shown(Arial)
end
Expect(own, "All frames reset", M.ResetPageToDefaults, "frame_defaults")
Expect(arial, "Undo of the All frames reset", M.Undo)
Expect(own, "Redo of the All frames reset", M.Redo)
Shown(M.Undo)
Expect(own, "the session revert", M.ResetHistorySession)

-- A detached castbar goes to the same spot on screen as one on its frame and stays detached: with the Edit Mode reset, and
-- with Reset position below the menu preview. Nothing is cast, so the live castbars are hidden.
g = mw.env.MSUF_DB.general
g.castbarPlayerAnchorToUtility = nil
mw.world:FireEvent("PLAYER_ENTERING_WORLD")
mw:RunTimers()
-- The left bottom corner of a frame, from its first anchor.
local function Corner(frame)
    local anchor = frame.points[1]
    if not anchor then return 0, 0 end
    local x, y = Corner(anchor.relativeTo)
    local function Add(owner, point, sign)
        local across = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5
        local up = point:find("BOTTOM") and 0 or point:find("TOP") and 1 or 0.5
        x, y = x + sign * across * owner:GetWidth(), y + sign * up * owner:GetHeight()
    end
    Add(anchor.relativeTo, anchor.relativePoint, 1)
    Add(frame, anchor.point, -1)
    return x + anchor.x, y + anchor.y
end
local function CheckDetached(unit, how, reset)
    local fields = core.Castbars.UNIT_CASTBAR[unit]
    local bar = core.Castbars.Frames.Get(unit, (unit == "boss" or unit == "arena") and 1 or nil)
    if not bar then return end
    bar.GetLeft = function(self) return (Corner(self)) end
    bar.GetBottom = function(self) return select(2, Corner(self)) end
    bar.GetRight = function(self) return self:GetLeft() + self:GetWidth() end
    bar.GetTop = function(self) return self:GetBottom() + self:GetHeight() end
    g[fields.detached] = nil
    assert(em.CastPopup.ResetPosition(unit))
    mw:RunTimers()
    local x, y = Corner(bar)
    local moved = { [fields.detached] = true, [fields.x] = 40, [fields.y] = 200 }
    for key, value in pairs(moved) do g[key] = value end
    M.SyncExternalHistoryState()
    bar:Hide()
    reset(unit)
    mw:RunTimers()
    local label = flavor .. ": " .. how .. ", detached castbar of " .. unit
    assert(g[fields.detached] == true, label .. " is attached again")
    local toX, toY = Corner(bar)
    assert(math.abs(toX - x) <= 1 and math.abs(toY - y) <= 1,
        ("%s stands at %.1f/%.1f, not on its place at the frame, %.1f/%.1f"):format(label, toX, toY, x, y))
    em.Undo.DoUndo()
    Check(moved, false, "Undo of the " .. how .. ", detached castbar of " .. unit)
    -- On the anchor it ships with, the reset writes the shipped offsets themselves.
    g[fields.detached] = factory[fields.detached]
    reset(unit)
    mw:RunTimers()
    for _, key in ipairs({ fields.x, fields.y, fields.detached }) do
        assert((g[key] or false) == (factory[key] or false), ("%s: %s left %s at %s, a new profile has %s"):format(flavor, how, key, tostring(g[key]),
            tostring(factory[key])))
    end
end
local shell = em.ExternalProviders.Get("ellesmere")
for _, unit in ipairs({ "player", "target", "focus", "boss", "arena" }) do
    CheckDetached(unit, "Edit Mode reset", em.CastPopup.ResetPosition)
    if shell then
        CheckDetached(unit, "EllesmereUI reset", function()
            local key = "castbar_" .. unit
            shell:ClearPosition("test-" .. key, em.Registry.Get(key), key)
        end)
    end
end
-- The shipped place depends on the screen height. After a UI scale change a reset goes where a new profile has the bar now.
do
    local fields, screen = core.Castbars.UNIT_CASTBAR.player, mw.env.UIParent
    local getHeight = screen.GetHeight
    for _, height in ipairs({ 768, 1200 }) do
        screen.GetHeight = function() return height end
        local want = core.MSUF_CreateFactoryDefaultProfile().general
        g[fields.detached] = want[fields.detached]
        assert(em.CastPopup.ResetPosition("player"))
        mw:RunTimers()
        assert(g[fields.x] == want[fields.x] and g[fields.y] == want[fields.y], ("%s: on a screen of height %d the reset left the castbar at %s/%s, not %s/%s")
            :format(flavor, height, g[fields.x], g[fields.y], want[fields.x], want[fields.y]))
    end
    screen.GetHeight = getHeight
end
local box = assert(M.EditorPilot.Open("player", "Castbar")).unitBox
CheckDetached("player", "menu reset", function()
    box:RequestRefresh("TEST")
    mw:RunTimers()
    assert(box.handleCastbar:IsShown() and M.PreviewSelectionBar.SelectHandle(box, box.handleCastbar), "no castbar in the preview")
    mw:RunTimers()
    box._msuf2SelectionBar.resetButton:Click()
end)
-- The class resource goes back to the place of its Edit Mode popup: a new profile's, on the cooldown row right on the row, in
-- Player width flush with the frame. An untouched one keeps its exact offsets.
do
    local view = assert(M.EditorPilot.Open("player", "Class resource")).unitBox
    mw:RunTimers()
    local bars, shipped = mw.env.MSUF_DB.bars, fresh.bars
    for _, case in ipairs({ { false, "custom", shipped.classPowerOffsetX, shipped.classPowerOffsetY }, { true, "custom", 0, 0 },
        { false, "player", 0, shipped.classPowerOffsetY } }) do
        bars.classPowerAnchorToCooldown, bars.classPowerWidthMode = case[1], case[2]
        view:RequestRefresh("TEST")
        mw:RunTimers()
        for _, moved in ipairs({ false, true }) do
            bars.classPowerOffsetX, bars.classPowerOffsetY = moved and 40 or case[3], moved and 12 or case[4]
            assert(view.handleClassPower:IsShown() and M.PreviewSelectionBar.SelectHandle(view, view.handleClassPower), "no class resource in the preview")
            view._msuf2SelectionBar.resetButton:Click()
            mw:RunTimers()
            assert(bars.classPowerOffsetX == case[3] and bars.classPowerOffsetY == case[4], ("%s: the menu reset stored %s/%s for the class resource, not %s/%s")
                :format(flavor, bars.classPowerOffsetX, bars.classPowerOffsetY, case[3], case[4]))
        end
    end
    bars.classPowerAnchorToCooldown, bars.classPowerWidthMode = false, shipped.classPowerWidthMode
    -- Its text is a part of its own: the text goes back, the bar stays.
    local text = view.handleClassPowerText
    bars.classPowerShowText = true
    view:RequestRefresh("TEST")
    mw:RunTimers()
    local xKey, yKey = text._fields.barsX, text._fields.barsY
    local x, y = bars[xKey], bars[yKey]
    bars.classPowerOffsetX, bars.classPowerOffsetY, bars[xKey], bars[yKey] = 40, 12, 9, 7
    assert(text:IsShown() and M.PreviewSelectionBar.SelectHandle(view, text), "no class resource text in the preview")
    view._msuf2SelectionBar.resetButton:Click()
    mw:RunTimers()
    assert(bars.classPowerOffsetX == 40 and bars.classPowerOffsetY == 12 and (bars[xKey] or 0) == (x or 0) and (bars[yKey] or 0) == (y or 0),
        ("%s: resetting the class resource text left it at %s/%s and the bar at %s/%s"):format(flavor, tostring(bars[xKey]), tostring(bars[yKey]),
            bars.classPowerOffsetX, bars.classPowerOffsetY))
    bars.classPowerOffsetX, bars.classPowerOffsetY = shipped.classPowerOffsetX, shipped.classPowerOffsetY
end

-- Reset position of a name, health or power text: back to the place a new profile gives it, which is a direct offset of its own.
-- The Player's power text hangs on its detached bar and has none.
local resets = 0
local function CheckTextReset(unit, preview, handle)
    local prefixes, shipped = core.UFPreview.DirectTextMovePrefixesForKey(handle._key), fresh[unit]
    local x = prefixes and #prefixes == 1 and prefixes[1] .. "OffsetX"
    if not (handle:IsShown() and x and shipped[x]) then return end
    local conf, y = mw.env.MSUF_DB[unit], prefixes[1] .. "OffsetY"
    for _, moved in ipairs({ 0, 30 }) do
        conf[x], conf[y] = shipped[x] + moved, shipped[y] - moved
        assert(M.PreviewSelectionBar.SelectHandle(preview, handle))
        preview._msuf2SelectionBar.resetButton:Click()
        mw:RunTimers()
        assert(conf[x] == shipped[x] and conf[y] == shipped[y], ("%s: reset left %s of %s at %s/%s, a new profile has %s/%s"):format(
            flavor, prefixes[1], unit, tostring(conf[x]), tostring(conf[y]), shipped[x], shipped[y]))
        resets = resets + 1
    end
end
for _, unit in ipairs({ "player", "target", "focus", "pet", "targettarget", "boss", "arena" }) do
    for _, part in ipairs(M.SupportsUnitPage("uf_" .. unit) and { "Name and texts", "HP Text", "Power Text" } or {}) do
        local view = not (unit == "player" and part == "Power Text") and M.EditorPilot.Open(unit, part)
        mw:RunTimers()
        for _, handle in ipairs(view and view.unitBox.handles or {}) do CheckTextReset(unit, view.unitBox, handle) end
    end
end
assert(resets >= 10, flavor .. ": only " .. resets .. " text resets ran")
print("menu_frame_reset_castbar_smoke " .. flavor .. ": ok")
