local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local forever = flavor == "Forever"
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local OUT_ALPHA = .4
local FIRST_RETRY_WINDOW = .3
local ALL_RETRIES_WINDOW = 2

local function NewTarget(playerClass, known)
    local state = { reads = 0, targetReads = 0, registered = {}, attackable = true, interacts = 0, swings = 0 }
    local world = World.New(root, {
        flavor = flavor,
        playerClass = playerClass,
        setup = function(env, sim)
            env.TotemFrame = false
            env.UnitCanAssist = function() return not state.attackable end
            env.UnitCanAttack = function() return state.attackable end
            env.C_Spell.GetOverrideSpell = function(id)
                if state.override and id == 2974 then return state.override end
            end
            env.C_SwingTimer.IsTargetWithinSwingRange = function(hand)
                assert(hand == env.Enum.PlayerSwingType.MainHand)
                state.swings = state.swings + 1
                return state.swing
            end
            env.InCombatLockdown = function() return sim.combat end
            env.CheckInteractDistance = function(unit, distance)
                if unit == "targettarget" and distance == 4 then return nil end
                assert(not sim.combat and unit == "target" and distance == 3, "unsafe minimum-range check")
                state.interacts = state.interacts + 1
                return state.near
            end
            env.UnitInRange = function() return false, false end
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
                if type(state.result) == "table" then return state.result[id] end
                return state.result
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
    if not forever then return end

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

local function Reveal()
    local world, frame, state = NewTarget("HUNTER", { [75] = true })
    local range = world.core.UF.Range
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

local function Overlap()
    local known = { [75] = true, [14267] = true, [2974] = true, [1513] = true, [14326] = true }
    local world, frame, state = NewTarget("HUNTER", known)
    world.combat = true
    Acquire(world, state, { [75] = false, [14267] = false, [14326] = true })
    assert(frame:GetAlpha() == 1 and not state.registered[2974] and not state.registered[1513], "highest short-range ranks")
    RangeEvent(world, frame, 14326, false, OUT_ALPHA, false)
    RangeEvent(world, frame, 14267, true, 1)
    RangeEvent(world, frame, 75, false, 1)
    RangeEvent(world, frame, 14267, false, OUT_ALPHA)
    known[19503] = true
    state.result[19503] = true
    world.base:FireEvent("SPELLS_CHANGED")
    assert(frame:GetAlpha() == 1 and state.registered[19503] and not state.registered[14326], "Scatter Shot covers the gap")
    frame:Hide()
    world:Advance(.1)
    assert(not next(state.registered), "hidden target must drop range subscriptions")
end

if forever then
    Overrides()
    CombatEdge()
    Recovery()
    Unrelated()
    Overlap()
end
Warrior()
MinimumRange("WARRIOR", 100, 772)
MinimumRange("HUNTER", 75, 2974)
MinimumRange("HUNTER", 75, 2973)

Hunter()
Warlock()
if forever then Reveal() end
print("Target range fade passed (" .. flavor .. ")")
