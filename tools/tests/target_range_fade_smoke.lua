local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local forever = flavor == "Forever"
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local OUT_ALPHA = .4
local FIRST_RETRY_WINDOW = .3
local ALL_RETRIES_WINDOW = 2

local function NewTarget(playerClass, known)
    local state = { reads = 0, targetReads = 0, registered = {}, hands = {}, units = {}, attackable = true, interacts = 0, swings = 0 }
    local world = World.New(root, {
        flavor = flavor,
        playerClass = playerClass,
        setup = function(env, sim)
            env.TotemFrame = false
            env.UnitCanAssist = function() return not state.attackable end
            env.UnitCanAttack = function() return state.attackable end
            env.C_Spell.GetOverrideSpell = function(id)
                if state.override and id == (state.base or 2974) then return state.override end
            end
            env.C_SwingTimer.EnableRangeCheck = function(hand, on)
                state.hands[hand] = on and true or nil
            end
            env.C_SwingTimer.IsTargetWithinSwingRange = function(hand)
                assert(forever, "native swing query outside Forever")
                state.swings = state.swings + 1
                if hand == env.Enum.PlayerSwingType.Ranged then return state.ranged end
                assert(hand == env.Enum.PlayerSwingType.MainHand)
                return state.swing
            end
            env.InCombatLockdown = function() return sim.combat end
            env.GetUnitSpeed = function() return 0 end
            env.CheckInteractDistance = function(unit, distance)
                if distance == 4 and (unit == "targettarget" or state.pair and not sim.combat) then return nil end
                assert(not sim.combat and unit == "target" and distance == 3, "unsafe minimum-range check")
                state.interacts = state.interacts + 1
                return state.near
            end
            env.UnitInRange = function(unit)
                if state.pair then
                    state.rangeReads = (state.rangeReads or 0) + 1
                    return state.pair[1], state.pair[2]
                end
                if state.group ~= nil then return state.group, true end
                return false, false
            end
            env.C_SpellBook.IsSpellKnownOrInSpellBook = function(id) return known[id] == true end
            env.C_Spell.EnableSpellRangeCheck = function(id, enable)
                state.registered[id] = enable and true or nil
            end
            env.C_Spell.IsSpellInRange = function(id, ...)
                state.reads = state.reads + 1
                state.spell = id
                state.targetArgCount = select("#", ...)
                state.targetArg = ...
                if state.targetArgCount == 0 or state.targetArg == "target" then
                    state.targetReads = state.targetReads + 1
                end
                if state.units[state.targetArg] then return state.units[state.targetArg][id] end
                if type(state.result) == "table" then return state.result[id] end
                return state.result
            end
            local evaluate = env.C_CurveUtil.EvaluateColorValueFromBoolean
            env.C_CurveUtil.EvaluateColorValueFromBoolean = function(value, ifTrue, ifFalse)
                local truth = state.truth and state.truth[value]
                if truth == nil then return evaluate(value, ifTrue, ifFalse) end
                return truth and ifTrue or ifFalse
            end
        end,
    })
    local UF = world.core.UF
    world.core.Require("MSUF_EnsureDB", "target range smoke")(true)
    local frame = world.env.CreateFrame("Button", nil, world.env.UIParent)
    frame.MSUFUnitKey = "target"
    frame.MSUFSpec = {
        alpha = UF.Shared.CompileAlpha({}, {}, false),
        range = { active = true, alpha = OUT_ALPHA },
    }
    UF.frames.target = frame
    assert(UF.Range.RegisterFrame(frame, frame.MSUFSpec), "target range registration failed")
    return world, frame, state
end

local function Acquire(world, state, result)
    state.result = result
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    return state.reads
end

local function Hunter()
    local world, frame, state = NewTarget("HUNTER", { [75] = true, [1130] = true })
    assert(state.registered[75] and not state.registered[1130], "Hunter must use Auto Shot")

    local scheduler = world.core.Scheduler
    local retryKey = "MSUF_UF_RangeFade_TargetRetry"
    local scheduleAfter, cancelScheduled = scheduler.ScheduleAfter, scheduler.CancelScheduled
    local arms, cancels = 0, 0
    scheduler.ScheduleAfter = function(key, ...)
        if key == retryKey then arms = arms + 1 end
        return scheduleAfter(key, ...)
    end
    scheduler.CancelScheduled = function(key)
        if key == retryKey then cancels = cancels + 1 end
        return cancelScheduled(key)
    end

    local reads = Acquire(world, state, nil)
    assert(frame:GetAlpha() == 1, "unknown initial range should remain fully opaque")
    state.result = false
    world:Advance(FIRST_RETRY_WINDOW)
    if forever then
        assert(state.reads == reads + 1 and frame:GetAlpha() == OUT_ALPHA,
            "Forever Hunter must recover a far target with one fresh check")
        assert(state.targetArgCount == 0, "Forever must check the current target without a unit argument")
    else
        assert(state.reads == reads and frame:GetAlpha() == 1, "Mainline target range should stay event driven")
        assert(state.targetArgCount == 1 and state.targetArg == "target", "Mainline must keep the explicit target unit")
    end

    local previousArms, previousCancels = arms, cancels
    local previousReads = state.reads
    reads = Acquire(world, state, false)
    assert(frame:GetAlpha() == OUT_ALPHA and reads == previousReads + 1,
        "valid false must fade on acquisition with one spell read")
    assert(arms == previousArms and cancels == previousCancels,
        "resolved acquisition without pending recovery must avoid the retry scheduler")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads, "valid initial result must not schedule recovery")
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, true, true)
    assert(frame:GetAlpha() == 1, "valid in-range spell event must restore opacity")
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, false, true)
    assert(frame:GetAlpha() == OUT_ALPHA, "valid out-of-range spell event must fade")
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, false, true)
    assert(state.reads == reads and arms == previousArms and cancels == previousCancels,
        "checked range events must avoid new spell and scheduler calls when no retry is pending")

    state.result = nil
    world.base:FireEvent("SPELLS_CHANGED")
    assert(state.reads == reads and frame:GetAlpha() == OUT_ALPHA,
        "rebuilding the same spell set must preserve the checked range")
    assert(world.core.UF.Range.RegisterFrame(frame, frame.MSUFSpec))
    assert(state.reads == reads and frame:GetAlpha() == OUT_ALPHA,
        "reapplying settings to the same target must preserve the checked range")
    if not forever then
        assert(not next(state.hands) and state.swings == 0, "no weapon changes on Mainline")
        return
    end

    reads = Acquire(world, state, nil)
    previousArms, previousCancels = arms, cancels
    world.base:FireEvent("SPELLS_CHANGED")
    assert(world.core.UF.Range.RegisterFrame(frame, frame.MSUFSpec))
    assert(state.reads == reads and arms == previousArms and cancels == previousCancels,
        "an unchanged spellbook or configuration refresh must leave pending recovery alone")
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, false, false)
    assert(frame:GetAlpha() == 1, "unchecked event must not fade")
    world:Advance(FIRST_RETRY_WINDOW)
    assert(state.reads == reads + 1 and frame:GetAlpha() == 1,
        "unchecked event must allow recovery and a repeated nil must stay opaque")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads + 3 and frame:GetAlpha() == 1, "unknown range must allow only three recovery checks")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads + 3, "unknown range must not start continuous polling")

    reads = Acquire(world, state, nil)
    world:Advance(FIRST_RETRY_WINDOW)
    assert(state.reads == reads + 1 and frame:GetAlpha() == 1, "first unknown retry must keep the frame opaque")
    state.result = false
    world:Advance(.5)
    assert(state.reads == reads + 2 and frame:GetAlpha() == OUT_ALPHA, "a later valid retry must fade the frame")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads + 2, "valid retry must stop further checks")

    reads = Acquire(world, state, nil)
    state.result = false
    assert(scheduler.IsScheduled(retryKey), "unresolved acquisition must schedule its retry")
    previousArms, previousCancels = arms, cancels
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, true, true)
    assert(not scheduler.IsScheduled(retryKey) and cancels == previousCancels + 1,
        "valid event must cancel the pending retry immediately")
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, true, true)
    assert(cancels == previousCancels + 1 and arms == previousArms, "duplicate result must avoid the scheduler")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads and frame:GetAlpha() == 1, "valid range event must win over recovery")

    Acquire(world, state, nil)
    reads = Acquire(world, state, true)
    state.result = false
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads and frame:GetAlpha() == 1, "old recovery must not affect a replacement target")

    Acquire(world, state, nil)
    world:Advance(FIRST_RETRY_WINDOW)
    reads = Acquire(world, state, nil)
    world:Advance(FIRST_RETRY_WINDOW)
    assert(state.reads == reads + 1, "a new unresolved target must restart the retry cadence")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads + 3 and not scheduler.IsScheduled(retryKey),
        "replacing an unresolved target must give it exactly its own retry budget")

    reads = Acquire(world, state, nil)
    world.exists.target = false
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads and frame:GetAlpha() == 1, "clearing the target must stop recovery")

    world.exists.target = true
    reads = Acquire(world, state, nil)
    frame:Hide()
    assert(not scheduler.IsScheduled(retryKey), "hiding the target frame must immediately cancel its retry")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads, "hidden target frame must not recheck range")

    frame:Show()
    reads = Acquire(world, state, nil)
    world.core.UF.Range.UnregisterFrame(frame)
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads, "disabled range fade must not recheck range")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function Warlock()
    local known = { [11660] = true, [686] = true, [11699] = true, [234153] = true }
    local world, frame, state = NewTarget("WARLOCK", known)
    Acquire(world, state, false)
    local expected = forever and 11660 or 234153
    assert(state.spell == expected and state.registered[expected],
        "Warlock must probe and arm the highest known Forever Shadow Bolt rank or Mainline default")
    assert(not state.registered[686] and not state.registered[11699], "secondary Warlock probes must not also arm")
    assert(frame:GetAlpha() == OUT_ALPHA, "valid Warlock result must fade on acquisition")
    if forever then
        assert(state.targetArgCount == 0, "Forever Warlock must use the native current target")
        local reads = Acquire(world, state, nil)
        state.result = false
        known[11661] = true
        world.base:FireEvent("SPELLS_CHANGED")
        assert(state.spell == 11661 and state.registered[11661] and not state.registered[11660],
            "learning the next Shadow Bolt rank must replace the previous probe")
        assert(state.reads == reads + 1 and frame:GetAlpha() == OUT_ALPHA,
            "a new rank must refresh the current target immediately even while an earlier retry is pending")

        known[11661], known[11660], known[686] = nil, nil, nil
        world.base:FireEvent("SPELLS_CHANGED")
        assert(state.spell == 11699 and state.registered[11699] and not state.registered[11661],
            "Drain Life must be available when no Shadow Bolt is known")
    end
end

-- The client shows the target frame one update after PLAYER_TARGET_CHANGED, and range events only report
-- changes: the range of a target has to be read once when its frame appears.
local function Reveal(protected)
    local world, frame, state = NewTarget("HUNTER", { [75] = true })
    local range = world.core.UF.Range
    if protected then
        -- UnitInRange answers an addon with two protected values; for an enemy they say "not checked".
        state.pair = { world.Secrets.New("boolean"), world.Secrets.New("boolean") }
        state.truth = { [state.pair[1]] = false, [state.pair[2]] = false }
        function frame:SetAlphaFromBoolean(value, ifTrue, ifFalse) self:SetAlpha(state.truth[value] and ifTrue or ifFalse) end
    end
    local dependent = world.env.CreateFrame("Button", nil, world.env.UIParent)
    dependent.MSUFUnitKey, dependent.MSUFSpec = "targettarget", frame.MSUFSpec
    world.core.UF.frames.targettarget = dependent
    world.exists.targettarget = false
    assert(range.RegisterFrame(dependent, dependent.MSUFSpec))

    local function HideTarget()
        Acquire(world, state, true)
        frame:Hide()
        world.exists.target = false
        world.base:FireEvent("PLAYER_TARGET_CHANGED")
        world:Advance(.1)
        world.exists.target = true
        state.result = false
        return state.targetReads
    end

    local reads = HideTarget()
    frame:Show()
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    world:Advance(.1)
    assert(state.targetReads == reads + 1 and frame:GetAlpha() == OUT_ALPHA,
        "revealing a target followed by its change event must use a single spell read")

    reads = HideTarget()
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    frame:Show()
    world:Advance(.1)
    assert(state.targetReads == reads + 1 and frame:GetAlpha() == OUT_ALPHA,
        "revealing a target after its change event must still seed range")

    -- The near target is dropped and a far one taken before the next frame.
    Acquire(world, state, true)
    frame:Hide()
    state.result = false
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    frame:Show()
    world:Advance(.1)
    assert(frame:GetAlpha() == OUT_ALPHA, "a far target kept the range of the near one it replaced")

    range.UnregisterFrame(frame)
    world:Advance(.1)
    assert(frame:GetAlpha() == 1, "switching range fade off must restore full opacity")
    assert(range.RegisterFrame(frame, frame.MSUFSpec))
    assert(frame:GetAlpha() == OUT_ALPHA, "switching range fade on must fade a target that is already far away")

    -- /reload with a target: the client can answer only once the world is there.
    Acquire(world, state, nil)
    state.result = false
    world.base:FireEvent("PLAYER_ENTERING_WORLD")
    assert(frame:GetAlpha() == OUT_ALPHA, "a far target must fade as soon as the world is entered")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

-- A new specialization brings another enemy spell. It has no answer of its own yet, and that of Pick Pocket, which
-- stays armed, says nothing about its range.
local function ReplacedProbe()
    local first, second = forever and 2094 or 36554, forever and 1752 or 185763
    for _, pickPocket in ipairs({ false, true }) do
        for _, near in ipairs({ false, true }) do
            local known = { [first] = true, [921] = pickPocket }
            local world, frame, state = NewTarget("ROGUE", known)
            Acquire(world, state, { [first] = not near, [second] = near, [921] = false })
            assert(frame:GetAlpha() == (near and OUT_ALPHA or 1), "the first spell must decide while it is known")
            known[first], known[second] = nil, true
            world.base:FireEvent("SPELLS_CHANGED")
            assert(state.registered[second] and not state.registered[first], "the new enemy spell must be armed")
            assert(frame:GetAlpha() == (near and 1 or OUT_ALPHA), ("a new enemy spell must be read at once (%s target, Pick Pocket %s)")
                :format(near and "near" or "far", pickPocket and "known" or "unknown"))
            assert(#world.errors == 0, table.concat(world.errors, "\n"))
        end
    end
end

local function RangeEvent(world, frame, spell, value, expected, checked)
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", spell, value, checked ~= false)
    assert(frame:GetAlpha() == expected, "wrong target alpha after spell " .. spell .. ": " .. frame:GetAlpha())
end

local function Warrior()
    local known = { [355] = true, [100] = true, [6178] = true, [11578] = true }
    local world, frame, state = NewTarget("WARRIOR", known)
    local armed = state.registered
    if not forever then
        assert(armed[355] and not armed[100] and not armed[11578], "Mainline Warrior keeps its existing Taunt check")
        return
    end
    assert(armed[355] and armed[11578] and not armed[100] and not armed[6178], "need melee and highest Charge rank")
    local reads = Acquire(world, state, { [11578] = false, [355] = false })
    assert(frame:GetAlpha() == OUT_ALPHA, "far target must fade")
    RangeEvent(world, frame, 11578, true, 1)
    state.near = true
    RangeEvent(world, frame, 11578, false, 1) -- too close to charge, still outside melee
    RangeEvent(world, frame, 355, true, 1)
    state.near = false
    RangeEvent(world, frame, 11578, false, 1)
    RangeEvent(world, frame, 355, false, OUT_ALPHA)
    RangeEvent(world, frame, 11578, true, 1)
    RangeEvent(world, frame, 355, false, 1)
    RangeEvent(world, frame, 11578, false, OUT_ALPHA)
    assert(state.reads == reads, "movement must use the registered spell events")
    world.combat = true
    state.result = { [11578] = false, [355] = true }
    known[11578] = nil
    state.result[6178] = false
    world.base:FireEvent("SPELLS_CHANGED")
    assert(armed[6178] and not armed[11578] and frame:GetAlpha() == 1, "rank change must recheck both probes")
    RangeEvent(world, frame, 355, false, OUT_ALPHA)
    RangeEvent(world, frame, 11578, true, OUT_ALPHA)
    known[5246] = true
    state.result[5246] = true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(armed[5246] and frame:GetAlpha() == 1, "a learned short-range spell must cover the gap immediately")
    RangeEvent(world, frame, 5246, false, OUT_ALPHA)
    RangeEvent(world, frame, 6178, true, 1)
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function MinimumRange(class, primary, melee)
    local known = { [primary] = true, [melee] = true }
    local world, frame, state = NewTarget(class, known)
    local armed = state.registered
    if not forever then
        assert(armed[primary] and not armed[melee], "no additional Mainline spell")
        return
    end
    assert(armed[primary] and armed[melee], class .. " must cover both distances")
    world.combat = true
    local reads = Acquire(world, state, { [primary] = false, [melee] = true })
    assert(frame:GetAlpha() == 1 and state.targetArgCount == 0, "acquiring a melee target must stay opaque")
    RangeEvent(world, frame, melee, false, OUT_ALPHA)
    RangeEvent(world, frame, primary, true, 1)
    RangeEvent(world, frame, melee, true, 1)
    RangeEvent(world, frame, primary, false, 1)
    RangeEvent(world, frame, melee, false, OUT_ALPHA, false)
    RangeEvent(world, frame, melee, true, 1)
    RangeEvent(world, frame, melee, false, OUT_ALPHA)
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads and state.interacts == 0, "no spell polling or interaction checks in combat")
    Acquire(world, state, { [primary] = false, [melee] = false })
    assert(frame:GetAlpha() == OUT_ALPHA, "no melee state may survive retargeting")
    reads = Acquire(world, state, { [melee] = false })
    assert(frame:GetAlpha() == 1, "a melee miss cannot resolve an unknown ranged probe")
    state.result[primary] = false
    world:Advance(FIRST_RETRY_WINDOW)
    assert(frame:GetAlpha() == OUT_ALPHA and state.reads == reads + 2, "unknown primary should recover")
    RangeEvent(world, frame, primary, false, OUT_ALPHA)
    world.combat = false
    state.near = true
    Acquire(world, state, false)
    assert(frame:GetAlpha() == 1, "attackable target in minimum range gap must not fade")
    state.attackable = false
    local interacts = state.interacts
    Acquire(world, state, nil)
    assert(frame:GetAlpha() == 1 and state.interacts == interacts, "skip friendly targets")
    world.core.UF.Range.UnregisterFrame(frame)
    assert(not next(armed), "disabling fade must release both checks")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function Overrides()
    local world, frame, state = NewTarget("HUNTER", { [75] = true, [2974] = true })
    state.override = 14267
    world.base:FireEvent("SPELLS_CHANGED")
    world.combat = true
    Acquire(world, state, { [75] = false, [14267] = true })
    assert(frame:GetAlpha() == 1 and state.registered[14267], "effective Wing Clip must work")
    RangeEvent(world, frame, 14267, false, OUT_ALPHA)
    state.override = nil
    state.result[2974] = true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(state.registered[2974] and not state.registered[14267] and frame:GetAlpha() == 1, "restore base spell")
end

local function SwingEvent(world, hand, value, checked)
    world.base:FireEvent("PLAYER_SWING_RANGE_UPDATE", hand, value, checked)
end

local function CombatEdge()
    local world, frame, state = NewTarget("HUNTER", { [75] = true })
    Acquire(world, state, false)
    local before, swings = state.interacts, state.swings
    RangeEvent(world, frame, 75, false, OUT_ALPHA)
    assert(state.swings == swings and state.interacts == before, "duplicate miss must not query distance again")
    -- Run the range driver first, before other consumers record the combat edge.
    local driver
    for _, widget in ipairs(world.widgets.frames) do
        if rawget(widget, "_msufRangeUnitFirst") == 1 and widget.events.SPELL_RANGE_CHECK_UPDATE then driver = widget end
    end
    assert(driver, "range driver not registered")
    driver.scripts.OnEvent(driver, "PLAYER_REGEN_DISABLED")
    assert(state.interacts == before, "combat entry before lockdown must skip interaction distance")
    world.combat = true
    state.swing = true
    Acquire(world, state, false)
    assert(frame:GetAlpha() == 1, "native melee range must cover a missing close spell")
    state.swing = world.Secrets.New("boolean")
    local stop = world.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Range/MSUF_UF_RangeFade.lua", { strict = true })
    Acquire(world, state, false)
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, state.swing, true)
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, true, state.swing)
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", world.Secrets.New("number"), true, true)
    state.ranged = state.swing
    SwingEvent(world, world.env.Enum.PlayerSwingType.Ranged, state.ranged, true)
    SwingEvent(world, world.env.Enum.PlayerSwingType.MainHand, true, state.swing)
    SwingEvent(world, world.Secrets.New("number"), true, true)
    Acquire(world, state, false)
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(frame:GetAlpha() == OUT_ALPHA, "secret swing must not override a measured miss")
    world.combat = false
    state.near = true
    world.base:FireEvent("PLAYER_REGEN_ENABLED")
    assert(frame:GetAlpha() == 1 and state.interacts > before, "recheck short distance when combat ends")
end

local function Recovery()
    local world, frame, state = NewTarget("HUNTER", { [75] = true, [2974] = true })
    local reads = Acquire(world, state, { [2974] = true })
    state.result = false
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 2974, false, true)
    world:Advance(FIRST_RETRY_WINDOW)
    assert(frame:GetAlpha() == OUT_ALPHA and state.reads == reads + 2, "recover when losing the only known positive")
    world:Advance(ALL_RETRIES_WINDOW)
    assert(state.reads == reads + 2, "stop after a valid answer")
end

local function Unrelated()
    local known = { [11660] = true }
    local world, frame, state = NewTarget("WARLOCK", known)
    local reads = Acquire(world, state, false)
    state.result = nil
    known[5697] = true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(state.reads == reads and frame:GetAlpha() == OUT_ALPHA, "learning a friendly spell must preserve Shadow Bolt")
end

local function NativeHunter()
    local known = { [75] = true, [2973] = true, [1513] = true, [14326] = true }
    local world, frame, state = NewTarget("HUNTER", known)
    local hands = world.env.Enum.PlayerSwingType
    world.combat = true
    state.swing, state.ranged = false, false
    Acquire(world, state, { [75] = false, [2973] = true, [14326] = true })
    assert(frame:GetAlpha() == OUT_ALPHA, "next-swing or creature-only spells cannot pin a distant Hunter target")
    assert(state.hands[hands.MainHand] and state.hands[hands.Ranged] and not state.hands[hands.OffHand])
    assert(not state.registered[2973] and not state.registered[14326] and not state.registered[1513])
    RangeEvent(world, frame, 75, true, OUT_ALPHA)
    local reads = state.reads
    state.ranged = true
    SwingEvent(world, hands.Ranged, true, true)
    assert(frame:GetAlpha() == 1, "ranged attack enters reach")
    RangeEvent(world, frame, 75, false, 1)
    state.ranged = false
    SwingEvent(world, hands.Ranged, false, true)
    assert(frame:GetAlpha() == OUT_ALPHA, "ranged attack exits reach")
    state.swing = true
    SwingEvent(world, hands.MainHand, true, true)
    assert(frame:GetAlpha() == 1, "entering melee works without a melee spell")
    state.swing = false
    SwingEvent(world, hands.MainHand, false, true)
    assert(frame:GetAlpha() == OUT_ALPHA and state.reads == reads, "native changes need no extra spell reads")
    state.ranged = true
    state.hands[hands.Ranged] = nil
    world.base:FireEvent("PLAYER_EQUIPMENT_CHANGED", 18, true)
    world:Advance(.1)
    assert(state.hands[hands.Ranged], "rearm after losing the shared check on a weapon change")
    state.hands[hands.MainHand] = nil
    world.base:FireEvent("CVAR_UPDATE", "showSwingTimer", "0")
    world:Advance(.1)
    assert(state.hands[hands.MainHand], "rearm after Blizzard drops its checks")
    assert(frame:GetAlpha() == 1, "equipping a ranged weapon refreshes reach")
    state.ranged = false
    world.base:FireEvent("PLAYER_STARTED_MOVING")
    world.base:FireEvent("PLAYER_STOPPED_MOVING")
    assert(frame:GetAlpha() == OUT_ALPHA, "movement must recover a missed range event")
    world.dead.target = true
    world.base:FireEvent("UNIT_FLAGS", "target")
    RangeEvent(world, frame, 75, false, 1)
    assert(not next(state.hands), "death without retargeting releases weapon checks")
    world.dead.target = false
    world.base:FireEvent("UNIT_FLAGS", "target")
    assert(state.hands[hands.Ranged] and frame:GetAlpha() == OUT_ALPHA, "revival without retargeting")
    state.ranged = nil
    Acquire(world, state, true)
    assert(frame:GetAlpha() == 1, "Auto Shot covers unavailable native range")
    state.result = false
    world.base:FireEvent("PLAYER_STOPPED_MOVING")
    assert(frame:GetAlpha() == OUT_ALPHA, "settling rechecks the spell fallback if a range event went missing")
    known[14267], known[2974] = true, true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(state.registered[14267] and not state.registered[2974], "highest learned Wing Clip")
    state.ranged = false
    Acquire(world, state, { [75] = true, [14267] = true })
    assert(frame:GetAlpha() == OUT_ALPHA, "checked native misses beat stale shot and melee positives")
    state.swing = nil
    Acquire(world, state, { [75] = false, [14267] = true })
    assert(frame:GetAlpha() == 1, "Wing Clip can cover unknown melee")
    known[19503] = true
    state.swing, state.result[19503] = false, true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(frame:GetAlpha() == 1 and state.registered[19503] and not state.registered[14267], "Scatter Shot covers the gap")
    frame:Hide()
    world:Advance(.1)
    assert(not next(state.registered) and not next(state.hands), "hidden target must drop range subscriptions")
    frame:Show()
    world:Advance(.1)
    assert(state.hands[hands.Ranged] and state.hands[hands.MainHand])
    world.exists.target = false
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    assert(not next(state.hands) and frame:GetAlpha() == 1, "clear old target checks")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function CasterOverride()
    local world, frame, state = NewTarget("MAGE", { [116] = true, [1459] = true })
    state.base, state.override = 116, 10181
    world.base:FireEvent("SPELLS_CHANGED")
    Acquire(world, state, { [10181] = true, [1459] = false })
    assert(state.registered[10181] and not state.registered[116], "only effective Frostbolt may be armed")
    RangeEvent(world, frame, 10181, false, OUT_ALPHA)
    local reads = state.reads
    state.result[10181] = false
    RangeEvent(world, frame, 10181, false, 1, false)
    RangeEvent(world, frame, 10181, false, 1, false)
    world:Advance(FIRST_RETRY_WINDOW)
    assert(state.reads == reads + 1 and frame:GetAlpha() == OUT_ALPHA, "recover when a primary becomes unchecked")
    RangeEvent(world, frame, 1459, true, OUT_ALPHA)
    Acquire(world, state, { [1459] = false })
    state.result[10181] = false
    world:Advance(FIRST_RETRY_WINDOW)
    assert(frame:GetAlpha() == OUT_ALPHA, "friendly checks must not cancel recovery on an enemy")
    state.swing = true
    Acquire(world, state, {})
    state.result[10181], state.swing = false, false
    SwingEvent(world, world.env.Enum.PlayerSwingType.MainHand, false, true)
    world:Advance(FIRST_RETRY_WINDOW)
    assert(frame:GetAlpha() == OUT_ALPHA, "short reach must not lose pending spell recovery")
    state.override = nil
    state.result[116] = true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(state.registered[116] and not state.registered[10181] and frame:GetAlpha() == 1, "restore caster base")
    RangeEvent(world, frame, 10181, false, 1)
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function UnitSpellChecks()
    for _, row in ipairs({ { "WARRIOR", 11578, 355 }, { "WARLOCK", 11660, 686 } }) do
        local class, primary, second = unpack(row)
        local world, frame, state = NewTarget(class, { [primary] = true, [second] = true })
        local uf = world.core.UF
        local boss = world.env.CreateFrame("Button", nil, world.env.UIParent)
        boss.MSUFUnitKey, boss.MSUFSpec = "boss1", frame.MSUFSpec
        world.combat, world.exists.boss1, uf.frames.boss1 = true, true, boss
        state.swing, state.ranged = true, true
        state.units.boss1 = { [primary] = true, [second] = false }
        assert(uf.Range.RegisterFrame(boss, boss.MSUFSpec))
        assert(boss:GetAlpha() == 1 and state.targetArg == "boss1", "use highest known rank on a boss")
        state.units.boss1 = { [primary] = false, [second] = false }
        uf.Range.Refresh("boss1")
        assert(boss:GetAlpha() == OUT_ALPHA, "a boss is not the target")
        state.units.boss1[second] = true
        uf.Range.Refresh("boss1")
        assert(boss:GetAlpha() == (class == "WARRIOR" and 1 or OUT_ALPHA), "only a close check covers minimum range")
        assert(#world.errors == 0, table.concat(world.errors, "\n"))
    end
end

local function MissingPrimary()
    local world, frame, state = NewTarget("HUNTER", { [75] = true, [2974] = true })
    world.combat = true
    state.swing = false
    local reads = Acquire(world, state, { [2974] = true })
    state.result[75] = false
    world:Advance(FIRST_RETRY_WINDOW)
    assert(state.reads == reads + 2 and frame:GetAlpha() == OUT_ALPHA, "stale Wing Clip blocked Auto Shot retry")
    reads = Acquire(world, state, {})
    RangeEvent(world, frame, 2974, true, 1)
    state.result[75] = false
    world:Advance(FIRST_RETRY_WINDOW)
    assert(state.reads == reads + 2 and frame:GetAlpha() == OUT_ALPHA, "melee event canceled Auto Shot recovery")
    state.ranged = false
    reads = Acquire(world, state, {})
    world:Advance(ALL_RETRIES_WINDOW)
    assert(frame:GetAlpha() == OUT_ALPHA and state.reads == reads, "native ranged result needs no spell retry")
end

local function GroupRange()
    local world, frame, state = NewTarget("MAGE", { [116] = true, [1459] = true })
    state.swing = false
    Acquire(world, state, false)
    state.attackable, state.group = false, true
    Acquire(world, state, {})
    RangeEvent(world, frame, 116, false, 1)
    state.group = false
    world.base:FireEvent("UNIT_IN_RANGE_UPDATE", "target", false)
    RangeEvent(world, frame, 1459, true, OUT_ALPHA)
    assert(not next(state.hands) and #world.errors == 0, "friendly group range is authoritative")
end

local function OtherUnits()
    local world, target, state = NewTarget("HUNTER", { [75] = true, [2974] = true, [2973] = true })
    local uf = world.core.UF
    world.combat = true
    state.ranged, state.swing = true, false
    Acquire(world, state, true)
    local before = state.swings
    for _, unit in ipairs({ "focus", "targettarget", "focustarget", "pettarget", "boss1", "boss2", "boss3", "boss4", "boss5" }) do
        local frame = world.env.CreateFrame("Button", nil, world.env.UIParent)
        frame.MSUFUnitKey = unit
        frame.MSUFSpec = { alpha = target.MSUFSpec.alpha, range = { active = true, alpha = OUT_ALPHA, updateRate = 4 } }
        world.exists[unit], uf.frames[unit] = true, frame
        state.units[unit] = { [75] = false, [2974] = false, [2973] = true }
        assert(uf.Range.RegisterFrame(frame, frame.MSUFSpec))
        assert(state.targetArg == unit and frame:GetAlpha() == OUT_ALPHA, unit .. " must check its own distance")
        state.units[unit][2974] = true
        assert(uf.Range.RegisterFrame(frame, frame.MSUFSpec))
        assert(frame:GetAlpha() == 1, unit .. " should stay visible in melee")
    end
    assert(state.swings == before, "no target-only swing reads for other units")
    state.units.boss1[2974] = false
    world:Advance(.35)
    assert(uf.frames.boss1:GetAlpha() == OUT_ALPHA and uf.frames.boss2:GetAlpha() == 1, "boss poll isolation")
    state.units.targettarget[2974] = false
    world.base:FireEvent("UNIT_TARGET", "target")
    assert(uf.frames.targettarget:GetAlpha() == OUT_ALPHA and target:GetAlpha() == 1, "ToT replacement")
    state.units.focus[2974] = false
    world.base:FireEvent("PLAYER_FOCUS_CHANGED")
    assert(uf.frames.focus:GetAlpha() == OUT_ALPHA and uf.frames.focustarget:GetAlpha() == 1, "focus replacement")
    uf.Range.UnregisterFrame(target)
    assert(not next(state.hands), "boss-only consumers do not hold the target checks")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function ClassRanges()
    local spells = { WARRIOR = 11578, ROGUE = 2094, MAGE = 116, WARLOCK = 11660,
        SHAMAN = 403, PRIEST = 585, PALADIN = 20271, DRUID = 5176 }
    for class, id in pairs(spells) do
        local world, frame, state = NewTarget(class, { [id] = true })
        local hand = world.env.Enum.PlayerSwingType.MainHand
        world.combat = true
        state.swing, state.ranged = false, true
        Acquire(world, state, false)
        assert(state.registered[id] and frame:GetAlpha() == OUT_ALPHA, class .. " must check class reach")
        assert(state.hands[hand] and not state.hands[world.env.Enum.PlayerSwingType.Ranged], class)
        RangeEvent(world, frame, id, true, 1)
        RangeEvent(world, frame, id, false, OUT_ALPHA)
        state.swing = true
        SwingEvent(world, hand, true, true)
        assert(frame:GetAlpha() == 1, class .. " native melee")
        state.swing = false
        SwingEvent(world, hand, false, true)
        assert(frame:GetAlpha() == OUT_ALPHA, class .. " leaving melee")
        assert(#world.errors == 0, table.concat(world.errors, "\n"))
    end
    for _, class in ipairs({ "WARRIOR", "ROGUE", "HUNTER" }) do
        local world, frame, state = NewTarget(class, { [78] = true, [2973] = true })
        state.swing, state.ranged = false, false
        Acquire(world, state, true)
        assert(frame:GetAlpha() == OUT_ALPHA and not next(state.registered), class .. " without class probes")
        state.swing = true
        SwingEvent(world, world.env.Enum.PlayerSwingType.MainHand, true, true)
        assert(frame:GetAlpha() == 1, class .. " no-spell native update")
        state.attackable = false
        Acquire(world, state, nil)
        assert(not next(state.hands) and frame:GetAlpha() == 1, "friendly target releases weapon checks")
    end
end

local POLL_KEY = "MSUF_UF_RangeFade_Poll"

local function AddUnit(world, target, unit, updateRate)
    local uf = world.core.UF
    local frame = world.env.CreateFrame("Button", nil, world.env.UIParent)
    frame.MSUFUnitKey = unit
    frame.MSUFSpec = { alpha = target.MSUFSpec.alpha, range = { active = true, alpha = OUT_ALPHA, updateRate = updateRate } }
    uf.frames[unit] = frame
    assert(uf.Range.RegisterFrame(frame, frame.MSUFSpec))
    return frame
end

-- Every speed sample reads zero: the unit walks and stops between two checks.
local function StillUnits()
    local world, target, state = NewTarget("MAGE", { [116] = true })
    Acquire(world, state, true)
    state.units.focus = { [116] = true }
    local focus = AddUnit(world, target, "focus")
    world:Advance(.1)
    assert(focus:GetAlpha() == 1, "near focus must start opaque")
    local targetReads = state.targetReads
    for _, near in ipairs({ false, true }) do
        state.units.focus[116] = near
        world:Advance(2.1)
        assert(focus:GetAlpha() == (near and 1 or OUT_ALPHA), "a focus that moved between two still samples kept its old range")
    end
    assert(state.targetReads == targetReads, "the idle check must leave the event-driven target alone")
    world.core.UF.Range.UnregisterFrame(focus)
    assert(not world.core.Scheduler.IsScheduled(POLL_KEY), "an event-driven target alone must not keep the range timer")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

-- Tab targeting rebuilds the poll set on every change; the units it does not touch keep their checks.
local function TargetChurn()
    local world, target, state = NewTarget("MAGE", { [116] = true })
    Acquire(world, state, true)
    state.units.focus, state.units.boss1 = { [116] = true }, { [116] = true }
    local focus, boss = AddUnit(world, target, "focus"), AddUnit(world, target, "boss1", 1)
    world:Advance(.1)
    assert(focus:GetAlpha() == 1 and boss:GetAlpha() == 1, "near units must start opaque")
    local bossReads = 0
    state.units.focus[116] = false
    state.units.boss1 = setmetatable({}, { __index = function() bossReads = bossReads + 1 return false end })
    for _ = 1, 10 do
        world.base:FireEvent("PLAYER_TARGET_CHANGED")
        world:Advance(.4)
    end
    assert(boss:GetAlpha() == OUT_ALPHA and bossReads >= 3 and bossReads <= 5,
        "changing targets must not hold back the one-second boss checks: " .. bossReads)
    assert(focus:GetAlpha() == OUT_ALPHA, "changing targets must not hold back the focus check")
    -- A faster rate wins at once over the deadline of the old one.
    boss.MSUFSpec.range.updateRate = 10
    assert(world.core.UF.Range.RegisterFrame(boss, boss.MSUFSpec))
    bossReads = 0
    world:Advance(.35)
    assert(bossReads >= 3, "a faster boss rate must not wait for the old deadline")
    world.core.UF.Range.UnregisterFrame(boss)
    world.core.UF.Range.UnregisterFrame(focus)
    assert(not world.core.Scheduler.IsScheduled(POLL_KEY), "the range timer outlived its last unit")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function OOCFadeCastbar()
    for _, oocAlpha in ipairs({ 0.25, OUT_ALPHA }) do
        local world, frame, state = NewTarget("HUNTER", { [75] = true })
        local UF = world.core.UF
        local castbar = world.env.CreateFrame("Frame", nil, world.env.UIParent)
        castbar:SetAlpha(1)
        world.core.Castbars.Frames.Register("target", nil, castbar)
        frame.MSUFSpec.alpha = UF.Shared.CompileAlpha({}, { oocFadeEnabled = true, oocFadeAlpha = oocAlpha }, false)
        UF.Elements.Alpha.Apply(frame, frame.MSUFSpec)
        Acquire(world, state, true)
        assert(frame:GetAlpha() == oocAlpha and castbar:GetAlpha() == 1,
            "OOC fade (" .. oocAlpha .. ") initial range alpha wrong: " .. tostring(castbar:GetAlpha()))
        world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, false, true)
        assert(frame:GetAlpha() == oocAlpha and castbar:GetAlpha() == OUT_ALPHA,
            "OOC fade (" .. oocAlpha .. ") froze target castbar going out of range: " .. tostring(castbar:GetAlpha()))
        world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, true, true)
        assert(frame:GetAlpha() == oocAlpha and castbar:GetAlpha() == 1,
            "OOC fade (" .. oocAlpha .. ") froze target castbar returning to range: " .. tostring(castbar:GetAlpha()))
        assert(#world.errors == 0, table.concat(world.errors, "\n"))
    end
end

-- "Affects: HP" fades the bars of a far target, "Affects: Whole" the frame itself. Switching between them while
-- the target is far must leave no bar faded behind.
local function AffectsSwitch()
    local world, frame, state = NewTarget("HUNTER", { [75] = true })
    local fills = {}
    for _, key in ipairs({ "hpBar", "incomingHealBar", "absorbBar", "healAbsorbBar" }) do
        frame[key] = world.env.CreateFrame("StatusBar", nil, frame)
        frame[key]:SetStatusBarTexture("test")
        fills[key] = frame[key]:GetStatusBarTexture()
    end
    fills.stripes = frame.absorbBar:CreateTexture()
    frame.absorbBar._msufFillOverlay = fills.stripes
    local function Affects(layer)
        frame.MSUFSpec.range.layerMode = layer
        assert(world.core.UF.Range.RegisterFrame(frame, frame.MSUFSpec))
    end
    local function Expect(when, whole, bars)
        assert(frame:GetAlpha() == whole, when .. ": frame opacity " .. frame:GetAlpha() .. ", not " .. whole)
        for key, fill in pairs(fills) do
            assert(fill:GetAlpha() == bars, when .. ": " .. key .. " opacity " .. fill:GetAlpha() .. ", not " .. bars)
        end
    end
    Affects("frame")
    Acquire(world, state, false)
    Expect("Affects Whole, far target", OUT_ALPHA, 1)
    Affects("health")
    Expect("Affects HP, far target", 1, OUT_ALPHA)
    Affects("frame")
    Expect("back to Affects Whole, target still far", OUT_ALPHA, 1)
    world.base:FireEvent("SPELL_RANGE_CHECK_UPDATE", 75, true, true)
    Expect("Affects Whole, target back in range", 1, 1)
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

local function TargetRangeDuringEditMode()
    local world, frame, state = NewTarget("HUNTER", { [75] = true })
    Acquire(world, state, true)
    assert(frame:GetAlpha() == 1, "near target baseline was not opaque")
    world.env.MSUF_UnitEditModeActive = true
    state.result = false
    world.base:FireEvent("PLAYER_TARGET_CHANGED")
    assert(frame:GetAlpha() == 1, "Target preview faded while Edit Mode was active")
    world.env.MSUF_UnitEditModeActive = nil
    assert(world.core.UF.Range.RegisterFrame(frame, frame.MSUFSpec), "Target range did not resume after Edit Mode")
    assert(frame:GetAlpha() == OUT_ALPHA,
        "live Target reused the previous target's in-range result after Edit Mode")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

-- In combat UnitInRange answers with two protected booleans. Every friendly
-- frame hands them to the native alpha writer, also without a friendly spell.
local function ProtectedGroupRange()
    local world, target, state = NewTarget("DEATHKNIGHT", {})
    local uf, frames = world.core.UF, {}
    local function Answer(inRange, checked)
        state.pair, state.truth = {}, {}
        for i, plain in ipairs({ inRange, checked }) do
            state.pair[i] = world.Secrets.New("boolean")
            state.truth[state.pair[i]] = plain
        end
    end
    local function Expect(alpha, when)
        for unit, frame in pairs(frames) do
            assert(frame:GetAlpha() == alpha, unit .. " alpha " .. frame:GetAlpha() .. " " .. when)
        end
    end
    uf.Range.UnregisterFrame(target)
    state.attackable, state.pair = false, { false, true }
    for _, unit in ipairs({ "focus", "targettarget", "focustarget", "pet", "pettarget" }) do
        local frame = world.env.CreateFrame("Button", nil, world.env.UIParent)
        frame.MSUFUnitKey, frame.MSUFSpec = unit, target.MSUFSpec
        function frame:SetAlphaFromBoolean(value, ifTrue, ifFalse)
            state.writes = (state.writes or 0) + 1
            self:SetAlpha(state.truth[value] and ifTrue or ifFalse)
        end
        world.exists[unit], uf.frames[unit], frames[unit] = true, frame, frame
        assert(uf.Range.RegisterFrame(frame, frame.MSUFSpec))
    end
    Expect(OUT_ALPHA, "out of range before combat")

    local stop = world.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Range/MSUF_UF_RangeFade.lua", { strict = true })
    Answer(false, true)
    world.base:FireEvent("PLAYER_REGEN_DISABLED")
    world.combat = true
    world.base:FireEvent("PLAYER_FOCUS_CHANGED")
    Expect(OUT_ALPHA, "out of range after combat entry")
    world.base:FireEvent("PLAYER_STARTED_MOVING")
    Answer(true, true)
    local reads, writes = state.rangeReads, state.writes
    world:Advance(1)
    for unit, frame in pairs(frames) do
        assert(frame:GetAlpha() == (unit == "pet" and OUT_ALPHA or 1), unit .. " range poll in combat")
    end
    assert(state.rangeReads == reads + 4 and state.writes == writes + 4, "a poll costs one read and one write per alias frame")
    world.base:FireEvent("UNIT_IN_RANGE_UPDATE", "pet", state.pair[1])
    Expect(1, "back in range")
    Answer(false, true)
    world.base:FireEvent("UNIT_IN_RANGE_UPDATE", world.Secrets.New("string"), state.pair[1])
    assert(frames.focus:GetAlpha() == OUT_ALPHA and frames.pet:GetAlpha() == OUT_ALPHA, "protected unit token")
    Answer(false, false)
    uf.Range.Refresh()
    Expect(1, "for a unit without a group range check")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))

    state.pair, world.combat = { false, true }, false
    world.base:FireEvent("PLAYER_REGEN_ENABLED")
    Expect(OUT_ALPHA, "after combat")
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end

if forever then
    MissingPrimary()
    GroupRange()
    CasterOverride()
    NativeHunter()
    Overrides()
    CombatEdge()
    Recovery()
    Unrelated()
    UnitSpellChecks()
    OtherUnits()
    ClassRanges()
end
Warrior()
MinimumRange("WARRIOR", 100, 772)
MinimumRange("HUNTER", 75, 2974)
if not forever then MinimumRange("HUNTER", 75, 2973) end

Hunter()
Warlock()
StillUnits()
TargetChurn()
OOCFadeCastbar()
AffectsSwitch()
TargetRangeDuringEditMode()
Reveal(false)
Reveal(true)
ReplacedProbe()
ProtectedGroupRange()
print("Target range fade passed (" .. flavor .. ")")
