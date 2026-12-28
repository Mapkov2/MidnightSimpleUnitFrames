-- Disabled indicators and stopped pool bars must resume through their real owners.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")

local function CheckHiddenFocus(cb, general, source, icon, state, Bound)
    -- Under a hidden parent, hiding the child does not fire OnHide a second time.
    local hide = icon.Hide
    function icon:Hide() self.shown = false end
    cb.FocusKick.FocusKick_ApplyCastState(nil)
    assert(not icon:IsShown() and not Bound(), "hidden focus stop retained a binding")
    cb.FocusKick.FocusKick_ApplyCastState(state)
    assert(Bound(), "new focus cast lost its timer")
    cb.FocusKick.FocusKick_PlayInterruptFeedback()
    cb.FocusKick.FocusKick_ApplyCastState(nil)
    assert(icon:IsShown() and not Bound(), "interrupt feedback retained the stopped focus timer")
    cb.FocusKick.FocusKick_ApplyCastState({ active = true, icon = state.icon })
    assert(source._msufTimeTextFollower == icon.timeText, "missing fallback follower")
    general.enableFocusKickIcon = false
    cb.Config.Invalidate()
    cb.FocusKick.FocusKick_ApplyCastState(state)
    assert(not icon:IsShown() and not Bound() and not source._msufForceLuaTimeTextFollower, "hidden disable retained the follower")
    general.enableFocusKickIcon = true
    cb.Config.Invalidate()
    icon.Hide = hide
    cb.FocusKick.FocusKick_ApplyCastState(state)
    assert(icon:IsShown() and Bound(), "re-enabled focus lost its timer")
end

local clients = arg[2] and { arg[2] } or { "Mainline", "Forever", "Vanilla", "TBC", "Mists" }

local function CheckPreviewKeyboard(world, cb)
    local toggle = cb.FocusKick.FocusKick_SetPreviewEnabled
    toggle(true)
    local preview = assert(world:Named("MSUF_FocusKickPreviewFrame"))
    assert(preview:IsShown() and preview.events.PLAYER_REGEN_DISABLED and preview.events.PLAYER_REGEN_ENABLED, "open preview events")
    local enabled, propagated = {}, 0
    function preview:EnableKeyboard(on) enabled[#enabled + 1] = on end
    function preview:SetPropagateKeyboardInput(on) assert(on) propagated = propagated + 1 end
    toggle(false)
    assert(not preview:IsShown() and not preview.events.PLAYER_REGEN_DISABLED and not preview.events.PLAYER_REGEN_ENABLED,
        "closed preview retained combat listeners")
    assert(enabled[#enabled] == false, "closing left keyboard armed")
    toggle(true)
    assert(preview.events.PLAYER_REGEN_DISABLED and preview.events.PLAYER_REGEN_ENABLED, "reopen lost combat listeners")
    local first, before = #enabled, propagated
    world:Fire(preview, "PLAYER_REGEN_DISABLED")
    world:Fire(preview, "PLAYER_REGEN_ENABLED")
    assert(#enabled == first + 2 and enabled[first + 1] == false and enabled[first + 2] == true and propagated == before + 2,
        "reopened preview did not release and reacquire keyboard")
    toggle(false)
end

local function Run(flavor)
    local discoveries = 0
    local world = World.New(root, { flavor = flavor, setup = function(env)
        local unitClass = env.UnitClass
        env.UnitClass = function(...)
            discoveries = discoveries + 1
            return unitClass(...)
        end
    end })
    local ns, env = world.core, world.env
    env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
    ns.Require("MSUF_EnsureDB", "idle castbar lifecycle")(true)
    -- Let the login profile settle before configuring this session's indicators.
    world:Advance(1)
    local general = env.MSUF_DB.general
    for _, key in ipairs({ "kickReadyShowTarget", "kickReadyShowFocus", "kickReadyShowBoss", "kickReadyShowArena",
        "enableFocusKickIcon", "kickReadyShowNameplates" }) do general[key] = false end
    general.kickReadyStyle, general.showGCDBar = "box", false
    general.enableFocusKickIcon = true
    local cb, ready = ns.Castbars, ns.Castbars.KickReady
    cb.Config.Invalidate()
    ns.Require("MSUF_Castbars_OnSettingsChanged", "idle castbar lifecycle")()
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
    local frame = assert(cb.Frames.Get("target"))
    local stopWatch = world.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_InterruptReady.lua", { strict = true })

    -- Rebinding A -> B -> A at the same revision must retire B's visuals.
    frame.MSUF_castActive, frame.isNotInterruptible, frame.MSUF_kickInterruptibleConfirmed = true, false, true
    ready.KickReady_RefreshFrame(frame)
    ready.KickReady_RefreshFrame(frame)
    assert(not frame.kickReadyBox, "disabled target created an indicator")
    frame.unit = "focus"
    ready.KickReady_RefreshFrame(frame)
    assert(frame.kickReadyBox and frame.kickReadyBox:IsShown(), "focus override did not activate after rebind")
    frame.unit = "target"
    ready.KickReady_RefreshFrame(frame)
    assert(not frame.kickReadyBox:IsShown(), "rebound disabled target retained the focus indicator")

    world:StartCast("focus", "Frostbolt", 10, 52)
    local state = { active = true, icon = 136243, isNotInterruptible = false,
        durationObj = env.UnitCastingDuration and env.UnitCastingDuration("focus") }
    cb.FocusKick.FocusKick_ApplyCastState(state)
    local events = assert(world:Named("MSUF_InterruptReady_EventFrame"))
    local warmed = discoveries
    for _ = 1, 10 do
        cb.FocusKick.FocusKick_ApplyCastState(state)
        cb.FocusKick.FocusKick_RefreshReadyColor()
    end
    assert(discoveries == warmed, "focus repaints repeated interrupt discovery")
    world:Fire(events, "SPELLS_CHANGED")
    assert(discoveries > warmed, "spell changes no longer refresh interrupt discovery")
    local icon = assert(cb.Frames.focusKick)
    local source = assert(cb.Frames.Get("focus"))
    local function Bound()
        local binding = icon._msufDurationTextBinding
        return binding and binding.enabled or source._msufTimeTextFollower == icon.timeText
    end
    assert(icon:IsShown() and Bound(), "focus time fixture")
    assert(icon:GetScript("OnHide"))(icon)
    assert(icon:IsShown() and Bound(), "parent hide detached the focus time driver")
    CheckHiddenFocus(cb, general, source, icon, state, Bound)
    cb.FocusKick.FocusKick_ApplyCastState(nil)
    assert(not icon:IsShown() and not Bound(), "real focus stop retained a binding")

    local oldEnabled = env.MSUF_DB.focus.enabled
    env.MSUF_DB.focus.enabled = false
    source.MSUF_castActive, source.isNotInterruptible, source.MSUF_kickInterruptibleConfirmed = true, false, true
    local function FocusSetting(style, independent)
        general.kickReadyStyle, general.kickReadyShowFocus = style, independent
        cb.Config.Invalidate()
        ready.KickReady_RefreshAll(true)
        ready.KickReady_RefreshFrame(source, state)
    end
    for _, style in ipairs({ "box", "fill" }) do
        FocusSetting(style, false)
        assert(not (source.kickReadyBox and source.kickReadyBox:IsShown()), "disabled tracker forced the focus box")
        assert(not events.events.SPELL_UPDATE_COOLDOWN, "disabled tracker kept the " .. style .. " subscription")
        FocusSetting(style, true)
        assert(events.events.SPELL_UPDATE_COOLDOWN, "lost explicit focus readiness for " .. style)
        if style == "box" then assert(source.kickReadyBox:IsShown(), "explicit focus box missing") end
    end
    source.MSUF_castActive = false
    env.MSUF_DB.focus.enabled = oldEnabled
    FocusSetting("box", false)
    world.casting.focus = nil

    CheckPreviewKeyboard(world, cb)

    -- A new profile revision must activate a previously disabled frame.
    general.kickReadyShowTarget = true
    cb.Config.Invalidate()
    ready.KickReady_RefreshFrame(frame)
    assert(frame.kickReadyBox:IsShown(), "profile enable did not reactivate the indicator")
    general.kickReadyShowTarget = false
    cb.Config.Invalidate()
    ready.KickReady_RefreshFrame(frame)
    assert(not frame.kickReadyBox:IsShown(), "profile disable retained an existing indicator")
    local violations = stopWatch()
    assert(#violations == 0, table.concat(violations, "\n"))
    frame.MSUF_castActive = false

    -- Lifecycle bursts must be quiet after cleanup, while a new cast and an
    -- interrupt hold must still run terminal cleanup and detach active owners.
    cb.Pools.ApplyBossCastbarsEnabled()
    local boss = cb.Frames.Get("boss", 1)
    if boss then
        local runtime, calls = cb.Runtime, 0
        local reset = runtime.CB_ResetStateOnStop
        runtime.CB_ResetStateOnStop = function(...)
            calls = calls + 1
            return reset(...)
        end
        local function ExpectStopped()
            assert(boss.MSUF_castActive == false and not boss:IsShown() and not boss.interrupted,
                "pool stop retained a cast or interrupt hold")
            assert(not boss.events.UNIT_HEALTH, "stopped pool retained active health subscription")
            assert(not runtime._activeDurationFrames[boss], "stopped pool retained duration ownership")
        end
        cb.Pools.Stop(boss)
        ExpectStopped()
        local before = calls
        for _ = 1, 3 do cb.Pools.Stop(boss) end
        assert(calls == before, "idle lifecycle burst repeated complete cleanup")
        world:StartCast("boss1", "Frostbolt", 10, 41)
        world:Fire(boss, "UNIT_SPELLCAST_START", world:Payload("UNIT_SPELLCAST_START", "boss1", 41))
        assert(boss.MSUF_castActive == true and boss:IsShown(), "new cast did not resume a stopped pool bar")
        boss.isNotInterruptible = true
        boss._msufApiNotInterruptibleRaw = true
        boss.MSUF_kickInterruptibleConfirmed = nil
        boss._msufCastState.isNotInterruptible = true
        boss._msufCastState.apiNotInterruptibleRaw = true
        cb.Pools.Stop(boss)
        assert(calls == before + 1, "new cast was skipped by idle-stop reuse")
        world:StartCast("boss1", "Replacement Frostbolt", 10, 43, { notInterruptible = false })
        assert(cb.Pools.kinds.boss.RefreshFromUnit(boss, false),
            "slot refresh without START did not read the replacement cast")
        assert(boss.MSUF_castActive == true and boss.isNotInterruptible ~= true
            and boss._msufCastState.isNotInterruptible == false,
            "replacement cast inherited the previous occupant's interruptibility")
        -- A slot that passes to a unit which already casts: neither STOP nor START reaches the running bar.
        world:Fire(boss, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "boss1")
        world:StartCast("boss1", "Next Unit's Frostbolt", 10, 44, { notInterruptible = false })
        assert(cb.Pools.kinds.boss.RefreshFromUnit(boss, false), "slot change did not read the next unit's cast")
        assert(boss.isNotInterruptible ~= true and boss._msufCastState.isNotInterruptible == false,
            "a running bar kept the previous unit's interruptibility")
        -- The same cast, locked while it runs, stays locked through a pass.
        world.casting.boss1.notInterruptible = true
        world:Fire(boss, "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "boss1")
        assert(cb.Pools.kinds.boss.RefreshFromUnit(boss, false), "pass over the running cast")
        do
            local raw = boss.isNotInterruptible == true or boss._msufApiNotInterruptibleRaw
            assert(raw == true or world.Secrets.IsSecret(raw), "a pass lost the lock of the running cast")
        end
        cb.Pools.Stop(boss)
        world.casting.boss1 = nil
        ExpectStopped()
        world:StartCast("boss1", "Frostbolt", 10, 42)
        world:Fire(boss, "UNIT_SPELLCAST_START", world:Payload("UNIT_SPELLCAST_START", "boss1", 42))
        world:Fire(boss, "UNIT_SPELLCAST_INTERRUPTED", world:Payload("UNIT_SPELLCAST_INTERRUPTED", "boss1", 42))
        assert(boss.interrupted and boss:IsShown(), "fixture did not enter interrupt feedback")
        world.casting.boss1 = nil
        cb.Pools.ApplyBossCastbarsEnabled()
        assert(boss.interrupted and boss:IsShown(), "settings pass erased active interrupt feedback")
        world:Advance(5)
        assert(not boss:IsShown() and not boss.interrupted,
            "settings pass left an empty interrupted boss bar visible")
        cb.Pools.Stop(boss)
        ExpectStopped()
        world.casting.boss1 = nil
        runtime.CB_ResetStateOnStop = reset
    end

    -- A bar that goes off for good must not come back for the unit's next cast through a stop
    -- re-check or start retry that was still open.
    for _, case in ipairs({ "boss off stop", "boss off start", "boss end stop", "boss end start", "arena off stop", "arena off start" }) do
        local kind, how, open = case:match("(%a+) (%a+) (%a+)")
        local pool, unit, bar = cb.Pools.kinds[kind], kind .. "1", cb.Frames.Get(kind, 1)
        if bar then
            world.exists[unit] = true
            if open == "stop" then
                world:StartChannel(unit, "Drain", 3, 51, { spellID = 15407 })
                world:Fire(bar, "UNIT_SPELLCAST_CHANNEL_START", unit, "a", 15407, 51)
                assert(bar:IsShown(), case .. ": the channel did not show")
                world:Advance(0.5)
                world.channeling[unit] = nil
                world:Fire(bar, "UNIT_SPELLCAST_CHANNEL_STOP", unit, "a", 15407, nil, 51)
                world:Advance(0.18)
                assert(bar._msufStopTimer2 and bar._msufStopTimer3, case .. ": no stop re-check is open")
            else
                world:Fire(bar, "UNIT_SPELLCAST_START", unit, "b", 133, 52)
                assert(bar._msufStartRetryPending, case .. ": no start retry is open")
            end
            if how == "off" then
                cb.Backend.Set(kind, "HIDE", env.MSUF_DB.general)
                ns.Require("MSUF_Castbars_OnSettingsChanged", "idle castbar lifecycle")()
            else
                pool.HandleLifecycle("ENCOUNTER_END")
            end
            world:StartCast(unit, "Bolt", 3, 52, { spellID = 133 })
            world:Advance(1.5)
            assert(not bar:IsShown() and not bar.MSUF_castActive, case .. ": the stopped bar came back for the next cast")
            world.casting[unit] = nil
            cb.Backend.Set(kind, "MSUF", env.MSUF_DB.general)
            ns.Require("MSUF_Castbars_OnSettingsChanged", "idle castbar lifecycle")()
        end
    end
    assert(#world.errors == 0, table.concat(world.errors, "\n"))

    -- The focus kick icon must play interrupt feedback once when an empowered cast is kicked
    -- via UNIT_SPELLCAST_EMPOWER_STOP (complete=false, or secret complete with interrupter).
    if flavor == "Mainline" then
        local focus = assert(cb.Frames.Get("focus"))
        local focusKick = cb.FocusKick
        local feedbackCalls = 0
        local origFeedback = focusKick.FocusKick_PlayInterruptFeedback
        focusKick.FocusKick_PlayInterruptFeedback = function(...)
            feedbackCalls = feedbackCalls + 1
            return origFeedback(...)
        end
        local function EmpowerStop(castBarID, complete, interruptedBy)
            world.channeling.focus = nil
            world:Fire(focus, "UNIT_SPELLCAST_EMPOWER_STOP", "focus", "cast-" .. castBarID, 357208, complete, interruptedBy, castBarID)
        end
        -- Interrupted empower via EMPOWER_STOP alone: 1 feedback call.
        world:StartChannel("focus", "Fire Breath", 2.0, 701, { empowered = true, spellID = 357208 })
        world:Fire(focus, "UNIT_SPELLCAST_EMPOWER_START", "focus", "cast-701", 357208, 701)
        EmpowerStop(701, false, "Player-1-0001")
        assert(feedbackCalls == 1, "EMPOWER_STOP (complete=false) gave " .. feedbackCalls .. " focus kick feedback calls (expected 1)")
        -- A trailing UNIT_SPELLCAST_INTERRUPTED for the same cast must not double-trigger.
        world:Fire(focus, "UNIT_SPELLCAST_INTERRUPTED", "focus", "cast-701", 357208, "Player-1-0001", 701)
        assert(feedbackCalls == 1, "trailing INTERRUPTED double-triggered focus kick feedback (" .. feedbackCalls .. ")")
        -- Completed empower must NOT trigger interrupt feedback.
        feedbackCalls = 0
        world:StartChannel("focus", "Fire Breath", 2.0, 702, { empowered = true, spellID = 357208 })
        world:Fire(focus, "UNIT_SPELLCAST_EMPOWER_START", "focus", "cast-702", 357208, 702)
        EmpowerStop(702, true, nil)
        assert(feedbackCalls == 0, "completed empower triggered focus kick feedback (" .. feedbackCalls .. ")")
        -- Secret completion with interrupter must trigger feedback once.
        feedbackCalls = 0
        world:StartChannel("focus", "Fire Breath", 2.0, 703, { empowered = true, spellID = 357208 })
        world:Fire(focus, "UNIT_SPELLCAST_EMPOWER_START", "focus", "cast-703", 357208, 703)
        EmpowerStop(703, world.Secrets.New("boolean"), "Player-1-0001")
        assert(feedbackCalls == 1, "secret EMPOWER_STOP with interrupter gave " .. feedbackCalls .. " feedback calls (expected 1)")
        focusKick.FocusKick_PlayInterruptFeedback = origFeedback
    end

    -- Re-enabling a target or focus castbar mid-cast must immediately reseed
    -- the in-progress cast without waiting for a new START, and repeated applies must not restart it.
    do
        local target = assert(cb.Frames.Get("target"))
        world:StartCast("target", "Portal", 10, 710)
        cb.Backend.Set("target", "HIDE")
        cb.Driver.CastbarDriver_ApplyBackendState("target")
        assert(not target:IsShown() and target.MSUF_castActive ~= true, "disabled target bar stayed active")
        cb.Backend.Set("target", "MSUF")
        cb.Driver.CastbarDriver_ApplyBackendState("target")
        assert(target:IsShown() and target.MSUF_castActive == true,
            "re-enabling target castbar mid-cast missed the cast already in progress")
        local tokenBefore = target._msufCastToken
        cb.Driver.CastbarDriver_ApplyBackendState("target")
        assert(target._msufCastToken == tokenBefore and target:IsShown(),
            "repeated ApplyDriverBackendState restarted an already-running target castbar")
        world.casting.target = nil
        world:Fire(target, "UNIT_SPELLCAST_STOP", world:Payload("UNIT_SPELLCAST_STOP", "target", 710))
    end

    print("PASS castbar idle lifecycle: " .. flavor)
end

local function CheckKickStop()
    local world = World.New(root, { flavor = "Mainline", playerClass = "MAGE" })
    local ns, env = world.core, world.env
    env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
    ns.Require("MSUF_EnsureDB", "kick stop")(true)
    world:Advance(1)
    world.secretCasts, world.secretCooldowns = false, false
    local g, cb = env.MSUF_DB.general, ns.Castbars
    g.enableTargetCastbar, g.enableFocusCastbar = true, true
    g.kickReadyShowTarget, g.kickReadyShowFocus, g.enableFocusKickIcon = true, true, false
    g.kickReadyStyle, g.castbarFadeEnabled, g.reducedMotion = "box", true, false
    cb.Config.Invalidate()
    ns.Require("MSUF_Castbars_OnSettingsChanged", "kick stop")()
    local target, focus = cb.Frames.Get("target"), cb.Frames.Get("focus")
    local events = assert(world:Named("MSUF_InterruptReady_EventFrame"))
    local function Cast(bar, id, action)
        local event = "UNIT_SPELLCAST_" .. action
        if action == "START" then world:StartCast(bar.unit, "Bolt", 10, id, { notInterruptible = false })
        else world.casting[bar.unit] = nil end
        world:Fire(bar, event, world:Payload(event, bar.unit, id))
    end
    local function Armed()
        for frame in pairs(world.cooldownFrames) do if frame.cooldownArmed then return true end end
        return false
    end
    local cd = "SPELL_UPDATE_COOLDOWN"
    local kick = assert(cb.KickReady.KickReady_GetSpellID())
    Cast(target, 71, "START")
    world:Fire(events, cd, kick)
    assert(events.events[cd] and target.kickReadyBox:IsShown())
    Cast(target, 71, "STOP")
    assert(target.MSUF_castActive and events.events[cd], "pending stop released the active kick")
    world:Advance(.15)
    assert(not target.MSUF_castActive and target:IsShown() and target.kickReadyBox:IsShown(), "fade lost its indicator")
    assert(not events.events[cd], "confirmed stop retained the last kick subscription")
    world:Advance(1)
    assert(not target:IsShown())

    Cast(target, 72, "START")
    world:Fire(events, cd, kick)
    Cast(target, 72, "SUCCEEDED")
    assert(not events.events[cd])
    world.cooldowns[kick] = { startTime = world.clock, total = 12 }
    local before = world.counts.GetSpellCooldownDuration
    Cast(target, 73, "START")
    assert(world.counts.GetSpellCooldownDuration > before and Armed() and target._msufKickReadyVisualReady == false,
        "same-frame restart reused readiness from before the gap")
    Cast(focus, 74, "START")
    Cast(target, 73, "STOP")
    world:Advance(.2)
    assert(events.events[cd] and Armed() and focus.MSUF_castActive, "target stop released a live focus")
    Cast(focus, 74, "STOP")
    world:Advance(.2)
    assert(not events.events[cd] and not Armed(), "last focus stop retained a cooldown wake")
    g.kickReadyStyle = "fill"
    cb.Config.Invalidate()
    ns.Require("MSUF_Castbars_OnSettingsChanged", "kick stop")()
    Cast(target, 75, "START")
    assert(events.events[cd])
    Cast(target, 75, "STOP")
    world:Advance(.2)
    assert(not events.events[cd] and not Armed(), "fill retained a cooldown subscription")
    local owner = {}
    ns.KickReady.Register(owner, function() end, true)
    ns.KickReady.SetActive(owner, true)
    Cast(target, 76, "START")
    Cast(target, 76, "STOP")
    world:Advance(.2)
    assert(events.events[cd] and Armed(), "cast stop released an independent consumer")
    ns.KickReady.Unregister(owner)
    assert(not events.events[cd] and not Armed(), "consumer teardown left a stopped cast attached")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

for _, flavor in ipairs(clients) do
    Run(flavor)
    if flavor == "Mainline" then CheckKickStop() end
end
