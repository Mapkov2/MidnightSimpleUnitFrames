-- classpower_hotpath_budget_smoke.lua <repoRoot> [print]
--
-- Deterministic cost budgets for the ClassPower controller hot paths, never
-- wall-clock time:
--   * Lua VM instructions per event (count hook, every instruction);
--   * bytes allocated per event, with the collector stopped.
-- The REAL ClassPower stack of each client TOC runs in tools/tests/classpower_world.lua
-- (the stubs of classpower_target_combo_trace_smoke.lua). Covered:
--   * Midnight Rogue: combo point UNIT_POWER_UPDATE (count text off and on) and the Energy
--     UNIT_POWER_FREQUENT tick the controller must drop;
--   * Mists Rogue: target-owned combo points on UNIT_POWER_FREQUENT;
--   * Midnight Death Knight: RUNE_POWER_UPDATE;
--   * Midnight Evoker: Essence on UNIT_POWER_FREQUENT;
--   * Midnight Enhancement Shaman: a Maelstrom Weapon stack change on UNIT_AURA,
--     and aura churn without one;
--   * Midnight Brewmaster Monk: central Stagger animation and OnUpdate fallback.
-- Budgets were frozen on 2026-10-02 from the cost measured before the
-- CP_Controller split, plus 2 % (AGENTS_QUALITY.md §1.2). A restructure may
-- only stay inside them. "print" reports the measured values.
--
-- Plain Lua 5.1, repo root as arg 1.

local repo = assert(arg and arg[1], "repository root argument missing"):gsub("\\", "/"):gsub("/$", "")
local printOnly = arg[2] == "print"

-- instructions, bytes per operation (8 bytes: below any per-operation table).
-- A Maelstrom Weapon stack change allocated 252 bytes before the split too:
-- the per-call refresh closure (CPAuras.RefreshActive), the deferred
-- update's timer entry and the segmented repaint. 2026-10-03: RefreshActive
-- builds no closure any more (60 bytes on every hidden-payload UNIT_AURA);
-- both Shaman paths are frozen at the new cost plus 2 %: 1984 instructions /
-- 192 bytes and 542 instructions / 0 bytes. The next-frame driver no longer
-- allocates a timer entry. Only the fixture's RGBA tuple is normalized to
-- its 96-byte size on 32-bit Lua 5.1. The original limits still apply.
local BUDGETS = {
    ["Mainline ROGUE combo UNIT_POWER_UPDATE"] = { 796, 8 },
    ["Mainline ROGUE combo UNIT_POWER_UPDATE, count text on"] = { 859, 8 },
    ["Mainline ROGUE energy UNIT_POWER_FREQUENT"] = { 64, 8 },
    ["Mists ROGUE target combo UNIT_POWER_FREQUENT"] = { 815, 8 },
    ["Mainline DEATHKNIGHT RUNE_POWER_UPDATE"] = { 1026, 8 },
    ["Mainline EVOKER essence UNIT_POWER_FREQUENT"] = { 756, 8 },
    ["Mainline SHAMAN maelstrom UNIT_AURA"] = { 2024, 196 },
    ["Mainline SHAMAN unchanged UNIT_AURA"] = { 553, 8 },
    ["Mainline MONK stagger tick"] = { 230, 8 },
    -- Frozen from the pre-painter Vengeance update (2026-10-13).
    ["Mainline DEMONHUNTER Vengeance update"] = { 712, 8 },
}

BUDGETS["Mainline MONK stagger animation tick"] = BUDGETS["Mainline MONK stagger tick"]
local WARMUP, INSTRUCTION_REPS, ALLOCATION_REPS = 40, 200, 2000
local measured = {}

local function Measure(label, operation, nativeFixture)
    assert(BUDGETS[label], "no budget for " .. label)
    for _ = 1, WARMUP do operation() end
    local ticks = 0
    debug.sethook(function() ticks = ticks + 1 end, "", 1)
    for _ = 1, INSTRUCTION_REPS do operation() end
    debug.sethook()
    if nativeFixture then nativeFixture.Begin() end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, ALLOCATION_REPS do operation() end
    local bytes = (collectgarbage("count") - before) * 1024
    collectgarbage("restart")
    if nativeFixture then bytes = nativeFixture.Finish(label, bytes, ALLOCATION_REPS) end
    measured[#measured + 1] = {
        label = label, instructions = ticks / INSTRUCTION_REPS, bytes = bytes / ALLOCATION_REPS,
    }
end

local World = assert(loadfile(repo .. "/tools/tests/classpower_world.lua"))()
local PT_MANA, PT_ENERGY, PT_COMBO, PT_ESSENCE = World.PT.MANA, World.PT.ENERGY, World.PT.COMBO, World.PT.ESSENCE
local CountSetters, Dispatcher = World.CountSetters, World.Dispatcher
local function Start(toc, class, spec, primary, bars) return World.Start(repo, toc, class, spec, primary, bars) end

-- Calibrate the ACTUAL shared fixture methods, without running addon code.
-- Warm the dummy widget before measuring its color setter.
local function FixtureBytes(operation)
    for _ = 1, WARMUP do operation() end
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, ALLOCATION_REPS do operation() end
    local bytes = (collectgarbage("count") - before) * 1024 / ALLOCATION_REPS
    collectgarbage("restart")
    return bytes
end

local function ShamanNativeFixture(t)
    local env, methods = t.env, t.env.Methods
    local setColor = methods.SetStatusBarColor
    local dummy = t.env:CreateFrame("StatusBar")
    local colorBytes = FixtureBytes(function() setColor(dummy, 1, 1, 1, 1) end)
    local scheduler, key = t.ns.Scheduler, "MSUF_CP_AURA_UPDATE"
    local frame = scheduler.frame
    local setScript, ownScript = frame.SetScript, rawget(frame, "SetScript")
    local beforeTimers, colorCalls, queued, drained
    local previousStacks, expectedColors
    -- Count in the stubs themselves, including calls through cached API references.
    local function TimerCalls()
        return env.afterCount + env.newTimerCount + env.newTickerCount
    end
    -- Watch this driver's native arm and clear calls without replacing its callback.
    local function ObserveScript(self, event, fn)
        if event == "OnUpdate" then
            if fn then
                assert(queued == drained and colorCalls == expectedColors and scheduler.head == scheduler.tail
                    and scheduler.queue[scheduler.head] == key and scheduler.pending[key], "unexpected Maelstrom queue")
                queued = queued + 1
            else
                -- Only filled pips above five change color. Going from ten to one
                -- restores five pips at once; two through five keep the base color.
                local stacks = t.S.auraStacks
                expectedColors = expectedColors + math.abs(math.max(stacks, 5) - math.max(previousStacks, 5))
                assert(queued == drained + 1 and not scheduler.pending[key] and not scheduler.nextFrameActive,
                    "Maelstrom did not drain exactly one update")
                assert(stacks ~= previousStacks and colorCalls == expectedColors, "unexpected Maelstrom pip recolor count")
                drained, previousStacks = drained + 1, stacks
            end
        end
        return setScript(self, event, fn)
    end
    return {
        Begin = function()
            beforeTimers, colorCalls, queued, drained = TimerCalls(), 0, 0, 0
            previousStacks, expectedColors = t.S.auraStacks, 0
            frame.SetScript = ObserveScript
            -- Wrap only the allocation pass: instruction ceilings continue to
            -- measure the original fixture, with no accounting overhead.
            methods.SetStatusBarColor = function(widget, r, g, b, a)
                colorCalls = colorCalls + 1
                return setColor(widget, r, g, b, a)
            end
        end,
        Finish = function(label, bytes, reps)
            frame.SetScript = ownScript
            methods.SetStatusBarColor = setColor
            local timerCalls = TimerCalls() - beforeTimers
            local expected = label == "Mainline SHAMAN maelstrom UNIT_AURA" and reps or 0
            assert(timerCalls == 0 and queued == expected and drained == expected and colorCalls == expected
                and not frame:GetScript("OnUpdate") and not scheduler.nextFrameActive and not scheduler.pending[key],
                ("Maelstrom: %d timers, %d queued, %d drained, %d colors"):format(timerCalls, queued, drained, colorCalls))
            return bytes - colorCalls * (colorBytes - 96)
        end,
    }
end

--------------------------------------------------------------------------
-- Scenarios
--------------------------------------------------------------------------

do
    local t = World.Start(repo, "Mainline", "DRUID", 2, PT_ENERGY, {
        showAltMana = true, altManaTextEnabled = true, playerHPBarEnabled = true,
        playerHPBarTextEnabled = true, playerHPBarUsePlayerText = false, playerHPBarTextRight = "CURRENT",
        classPowerShowText = true,
    }, {
        beforeLoad = function(_, state) state.form = 1 end,
        afterCollaborators = function()
            local fixture = dofile(repo .. "/tools/tests/require_fixture.lua")
            fixture.LoadShipped(repo, "MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Apply.lua", MSUF_NS)
            for _, suffix in ipairs({ "Common", "SlotCompile", "Format" }) do
                fixture.LoadShipped(repo, "MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Text_" .. suffix .. ".lua", MSUF_NS)
            end
        end,
    })
    local cp, general = t.CP, MSUF_DB.general
    local mana = World.Upvalue(cp.ApplyFontsPublic, "AM")
    local hp = World.Upvalue(cp.ApplyFontsPublic, "PHP")
    local capture = World.Upvalue(cp.RefreshEbonStyle, "CaptureStyle")
    local function Check(flags)
        assert(mana.visible and hp.visible and cp.visible and cp.text and mana.text and hp.left and hp.center and hp.right)
        for _, text in ipairs({ cp.text, mana.text, hp.left, hp.center, hp.right }) do
            assert(select(3, text:GetFont()) == flags, "resource font should use " .. string.format("%q", flags))
        end
        assert(capture().fontFlags == flags, "Ebon style differs from shared outline")
    end
    Check("OUTLINE")
    local function Refresh(flags)
        t.ns.ExportPublic("MSUF_FontApplyEpoch", (MSUF_FontApplyEpoch or 0) + 1)
        cp.ApplyFontsPublic()
        t.env:RunTimers()
        Check(flags)
    end
    general.noOutline = true
    Refresh("")
    general.fontMonochrome = true
    Refresh("MONOCHROME")
    general.noOutline, general.fontMonochrome, general.boldText = false, false, true
    Refresh("THICKOUTLINE")
end

do
    local t = Start("Mainline", "ROGUE", 1, PT_ENERGY)
    assert(t.CP.visible and t.CP.powerType == PT_COMBO, "Midnight Rogue did not route combo points")
    local combo = 0
    local update = Dispatcher(t, "UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    Measure("Mainline ROGUE combo UNIT_POWER_UPDATE", function()
        combo = combo % 5 + 1
        t.S.combo = combo
        update()
    end)
    Measure("Mainline ROGUE energy UNIT_POWER_FREQUENT", Dispatcher(t, "UNIT_POWER_FREQUENT", "player", "ENERGY"))
end

do
    -- The count text is off by default (no FontString exists); with it on the
    -- update also paints the count.
    local t = Start("Mainline", "ROGUE", 1, PT_ENERGY, { classPowerShowText = true })
    assert(t.CP.text, "Class Resource text on created no count FontString")
    local combo = 0
    local update = Dispatcher(t, "UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    Measure("Mainline ROGUE combo UNIT_POWER_UPDATE, count text on", function()
        combo = combo % 5 + 1
        t.S.combo = combo
        update()
    end)
end

do
    local t = Start("Mists", "ROGUE", 1, PT_ENERGY)
    assert(t.CP.visible and t.CP.powerType == PT_COMBO, "Mists Rogue did not route combo points")
    local combo = 0
    local update = Dispatcher(t, "UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    Measure("Mists ROGUE target combo UNIT_POWER_FREQUENT", function()
        combo = combo % 5 + 1
        t.S.combo = combo
        update()
    end)
end

do
    local t = Start("Mainline", "DEATHKNIGHT", 1, 6)
    assert(t.CP.visible, "Midnight Death Knight did not route runes")
    local rune = 0
    local onEvent, frame = t.onEvent, t.eventFrame
    Measure("Mainline DEATHKNIGHT RUNE_POWER_UPDATE", function()
        rune = rune % 6 + 1
        onEvent(frame, "RUNE_POWER_UPDATE", rune, false)
    end)
end

do
    local t = Start("Mainline", "EVOKER", 1, PT_MANA)
    assert(t.CP.visible and t.CP.powerType == PT_ESSENCE, "Midnight Evoker did not route Essence")
    Measure("Mainline EVOKER essence UNIT_POWER_FREQUENT", Dispatcher(t, "UNIT_POWER_FREQUENT", "player", "ESSENCE"))
end

do
    local t = Start("Mainline", "SHAMAN", 2, PT_MANA)
    assert(t.CP.visible and t.CP.isAuraPower, "Midnight Enhancement did not route Maelstrom Weapon")
    local nativeFixture = ShamanNativeFixture(t)
    local stacks = 0
    local update = Dispatcher(t, "UNIT_AURA", "player", { isFullUpdate = true })
    Measure("Mainline SHAMAN maelstrom UNIT_AURA", function()
        stacks = stacks % 10 + 1
        t.S.auraStacks = stacks
        update()
        t.env:RunTimers()
    end, nativeFixture)
    -- Aura churn without a stack change: the cache compares the new aura's
    -- fields and repaints nothing.
    local variant = 0
    Measure("Mainline SHAMAN unchanged UNIT_AURA", function()
        variant = 1 - variant
        t.S.auraVariant = variant
        update()
        t.env:RunTimers()
    end, nativeFixture)
    local function Fire() update() t.env:RunTimers() end
    t.S.auraVariant = 1 - variant
    local unchanged = CountSetters(t, Fire)
    t.S.auraStacks = stacks % 10 + 1
    local changed = CountSetters(t, Fire)
    assert(unchanged == 0 and changed > 0, "Maelstrom Weapon repaint does not follow the stack count")
end

do
    local t = Start("Mainline", "DEMONHUNTER", 2, 17)
    local CP = t.CP
    assert(CP.powerType == "SOUL_FRAGMENTS_VENG", "Vengeance did not route Soul Fragments")
    Measure("Mainline DEMONHUNTER Vengeance update", function() CP.updateFn(CP.powerType, CP.currentMax) end)
end

do
    -- Animation groups are not frames. Capture the running loop during startup only.
    local driver, play
    local function ObserveLoop(env)
        play = env.Methods.Play
        env.Methods.Play = function(group, ...)
            if group:GetScript("OnLoop") then
                assert(not driver or driver == group, "multiple central Stagger loops")
                driver = group
            end
            return play(group, ...)
        end
    end
    local t = World.Start(repo, "Mainline", "MONK", 1, PT_ENERGY, nil, { afterCollaborators = ObserveLoop })
    t.env.Methods.Play = play
    assert(t.CP.visible and t.CP.modeDescriptor.tick == "stagger", "Brewmaster did not select Stagger")
    assert(driver and driver:IsPlaying() and driver.looping == "REPEAT" and #driver.animations == 1
        and driver.animations[1]:GetDuration() == 1 / 30, "Stagger needs one repeating 30 Hz animation")
    local frame, loop = driver:GetParent(), assert(driver:GetScript("OnLoop"))
    assert(frame:IsShown() and not frame:GetScript("OnUpdate"), "unexpected Stagger driver state")
    local function Tick() loop(driver) end
    Measure("Mainline MONK stagger animation tick", Tick)
    t.S.stagger = 650
    assert(CountSetters(t, Tick) > 0, "Stagger animation ignored a changed value")
    assert(driver:IsPlaying() and frame:IsShown() and driver:GetScript("OnLoop") == loop
        and not frame:GetScript("OnUpdate"), "Stagger animation stopped before the spec change")
    t.S.spec = 3
    t.CP.RefreshPublic()
    t.env:RunTimers()
    assert(not driver:IsPlaying() and not frame:IsShown() and not frame:GetScript("OnUpdate"),
        "Stagger animation outlived Brewmaster")
end

do
    -- Run the original elapsed-time scenario without the optional animation API.
    local t = World.Start(repo, "Mainline", "MONK", 1, PT_ENERGY, nil, {
        afterCollaborators = function(env) env.Methods.CreateAnimationGroup = nil end,
    })
    assert(t.CP.visible, "Midnight Brewmaster did not route Stagger")
    local tickFrame
    for _, frame in ipairs(t.env.frames or {}) do
        if frame.scripts and frame.scripts.OnUpdate and frame ~= t.eventFrame then tickFrame = frame end
    end
    assert(tickFrame, "Brewmaster has no running central tick")
    local onUpdate = tickFrame.scripts.OnUpdate
    Measure("Mainline MONK stagger tick", function() onUpdate(tickFrame, 0.05) end)
    -- The central tick runs its mode at 30 Hz at most.
    t.S.stagger = 650
    local early = CountSetters(t, function() onUpdate(tickFrame, 0.02) end)
    local due = CountSetters(t, function() onUpdate(tickFrame, 0.02) end)
    assert(early == 0 and due > 0, "the central tick does not throttle Stagger to 30 Hz")
    assert(tickFrame:IsShown() and tickFrame:GetScript("OnUpdate") == onUpdate,
        "Stagger fallback stopped before the spec change")
    -- Leaving Brewmaster stops the central tick: no OnUpdate is left running.
    t.S.spec = 3
    t.CP.RefreshPublic()
    t.env:RunTimers()
    assert(tickFrame.scripts.OnUpdate == nil and not tickFrame.shown, "the central tick outlived Stagger")
end

--------------------------------------------------------------------------
-- Verdict
--------------------------------------------------------------------------

local failures = {}
for _, row in ipairs(measured) do
    local budget = BUDGETS[row.label]
    local line = ("%-48s %8.1f instructions (budget %d)  %7.1f bytes (budget %d)"):format(
        row.label, row.instructions, budget[1], row.bytes, budget[2])
    if printOnly then
        print(line)
    elseif row.instructions > budget[1] or row.bytes > budget[2] then
        failures[#failures + 1] = line
    end
end
if printOnly then return end
if #failures > 0 then
    error("classpower_hotpath_budget_smoke: over budget:\n  " .. table.concat(failures, "\n  "), 0)
end
print(("classpower_hotpath_budget_smoke: ok (%d hot paths within budget)"):format(#measured))
