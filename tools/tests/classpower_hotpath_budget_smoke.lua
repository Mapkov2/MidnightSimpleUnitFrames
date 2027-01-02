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
            MSUF_ResolveFontShadowMetrics = dofile(repo .. "/tools/tests/classpower_collaborators.lua").SourceFunction(repo,
                "MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_Migrations.lua", "MSUF_ResolveFontShadowMetrics")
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

    -- "Text shadow" alone advances no font epoch: every resource text still takes its state, opacity and distance.
    -- The Ebon Might time stands in for the Player Power text and takes the shadow of the Player frame.
    local texts = { count = cp.text, mana = mana.text, left = hp.left, center = hp.center, right = hp.right }
    local player = { fontShadow = true, fontShadowAlpha = 0.4, fontShadowX = 2, fontShadowY = -2 }
    MSUF_player.MSUFSpec = player
    local function CheckShadow(label, alpha, offset)
        for name, text in pairs(texts) do
            local x, y = text:GetShadowOffset()
            assert(x == offset and y == -offset and (offset == 0 or select(4, text:GetShadowColor()) == alpha),
                ("%s: the %s text has shadow %s,%s"):format(label, name, tostring(x), tostring(y)))
        end
    end
    local function CheckEbon(alpha, offset)
        local style = capture()
        assert(style.shadowA == alpha and style.shadowX == offset and style.shadowY == -offset, "Ebon Might has another shadow")
    end
    CheckShadow("default", 1, 1)
    for _, case in ipairs({ { false, 1, 1 }, { true, 0.2, 2 }, { true, 1, 1 } }) do
        general.textBackdrop, general.fontShadowOpacity, general.fontShadowDistance = unpack(case)
        cp.ApplyFontsPublic()
        CheckShadow("shadow " .. tostring(case[1]), case[2], case[1] and case[3] or 0)
    end
    CheckEbon(0.4, 2)
    player.fontShadow = false
    CheckEbon(0, 0)
    player.fontShadow, general.fontSlug = true, true
    Refresh("OUTLINE,SLUG")
    CheckShadow("Slug", 0, 0)
    CheckEbon(0, 0)
    -- Before the Player frame has its settings: no shadow with Slug, else the default one.
    MSUF_player.MSUFSpec = nil
    CheckEbon(0, 0)
    general.fontSlug = nil
    CheckEbon(1, 1)
    MSUF_player.MSUFSpec, general.fontSlug = player, true
    -- Unchanged settings write no text style again.
    local styles = 0
    for _, name in ipairs({ "SetShadowColor", "SetShadowOffset", "SetFont" }) do
        local set = mana.text[name]
        mana.text[name] = function(...) styles = styles + 1 return set(...) end
    end
    cp.ApplyFontsPublic()
    assert(styles == 0, "an unchanged Mana text was styled again")
    -- Font, outline and shadow come from one lookup per resource: the class resource, the health bar and the Mana bar.
    local function CheckLookups(label, apply, expected)
        local calls, getinfo = { [MSUF_GetFontPath] = 0, [MSUF_GetFontFlags] = 0 }, debug.getinfo
        debug.sethook(function()
            local func = getinfo(2, "f").func
            if calls[func] then calls[func] = calls[func] + 1 end
        end, "c")
        apply()
        debug.sethook()
        local path, flags = calls[MSUF_GetFontPath], calls[MSUF_GetFontFlags]
        assert(path == expected and flags == expected,
            ("%s: %d font and %d outline lookups, wants %d"):format(label, path, flags, expected))
    end
    CheckLookups("unchanged health bar layout", function() t.ns.UF.PlayerHP.Refresh(MSUF_player) end, 1)
    CheckLookups("unchanged fonts", cp.ApplyFontsPublic, 3)
    general.fontSlug = nil
    Refresh("THICKOUTLINE")
    assert(styles == 3, "a changed Mana text was not styled once")
end

-- The extra Player health bar stands on a shown class resource or a place kept for Player Power, else on the Player frame:
-- in a running session exactly as after a login with the same settings.
do
    local KEPT = { powerBarDetached = true, detachedPowerBarAnchorToClassPower = true }
    local function Login(toc, class, spec, primary, form, classOn, playerDB, targetCopy)
        local t = World.Start(repo, toc, class, spec, primary, {
            showClassPower = classOn, classPowerWidthMode = "custom", classPowerWidth = 120, classPowerOffsetY = 60,
            playerHPBarEnabled = true, showTargetClassPower = targetCopy,
        }, {
            beforeLoad = function(_, state) state.form = form end,
            afterCollaborators = function() MSUF_player:SetSize(275, 40) end,
        })
        if playerDB then
            MSUF_DB.player = playerDB
            t.CP.RefreshPublic()
            t.env:RunTimers()
        end
        return t
    end
    local function Place(t)
        local bar = t.ns.UF.PlayerHP.State.frame
        local _, region = bar:GetPoint(1)
        return (region == MSUF_player and "player" or region == t.CP.container and "class" or "other") .. " " .. bar:GetWidth()
    end
    local function Check(t, expected, label)
        assert(Place(t) == expected, ("extra health bar: %s, wants %s %s"):format(Place(t), expected, label))
    end
    for _, toc in ipairs({ "Mainline", "Vanilla" }) do
        -- The copy on the target keeps the resource running; the Player's own bar is hidden all the same.
        for _, copy in ipairs({ false, true }) do
            local label = toc .. (copy and ", shown on the target," or "") .. " class resource "
            Check(Login(toc, "ROGUE", 1, PT_ENERGY, nil, false, nil, copy), "player 275", label .. "off at login")
            local t = Login(toc, "ROGUE", 1, PT_ENERGY, nil, true, nil, copy)
            for _, on in ipairs({ true, false, true, false, true }) do
                MSUF_DB.bars.showClassPower = on
                MSUF_ClassPower_Apply({ full = true, cdm = true })
                t.env:RunTimers()
                Check(t, on and "class 120" or "player 275", label .. (on and "on" or "off"))
                assert(t.CP.visible == (on or copy), label .. "runs for the target")
            end
        end
    end

    Check(Login("Mainline", "MAGE", 2, PT_MANA, nil, true), "player 275", "login as Fire")
    local mage = Login("Mainline", "MAGE", 1, PT_MANA, nil, true)
    Check(mage, "class 120", "as Arcane")
    mage.S.spec = 2
    Dispatcher(mage, "PLAYER_SPECIALIZATION_CHANGED", "player")()
    mage.env:RunTimers()
    Check(mage, "player 275", "from Arcane to Fire")

    for _, kept in ipairs({ false, true }) do
        local caster = kept and "class 120" or "player 275"
        Check(Login("Mainline", "DRUID", 2, PT_MANA, nil, true, kept and KEPT), caster, "login in caster form")
        local druid = Login("Mainline", "DRUID", 2, PT_ENERGY, 1, true, kept and KEPT)
        local function Form(primary, form)
            druid.S.primary, druid.S.form = primary, form
            druid.env:FireEvent("UPDATE_SHAPESHIFT_FORM")
            druid.env:AdvanceTime(0.2)
            druid.env:RunTimers()
        end
        Check(druid, "class 120", "in Cat Form")
        Form(PT_MANA, nil)
        Check(druid, caster, "after leaving Cat Form")
        Form(PT_ENERGY, 1)
        Check(druid, "class 120", "back in Cat Form")
        -- In a fight a bar something secure hangs on stays; the place follows at its end.
        local bar, moves = druid.ns.UF.PlayerHP.State.frame, 0
        bar.IsProtected = function() return druid.S.inCombat == true end
        local setPoint, setSize = bar.SetPoint, bar.SetSize
        bar.SetPoint = function(...) moves = moves + 1 return setPoint(...) end
        bar.SetSize = function(...) moves = moves + 1 return setSize(...) end
        druid.S.inCombat = true
        druid.env:FireEvent("PLAYER_REGEN_DISABLED")
        Form(PT_MANA, nil)
        assert(moves == 0, "a form change in combat moved a protected extra health bar")
        Check(druid, "class 120", "after leaving Cat Form in combat")
        druid.S.inCombat = false
        druid.env:FireEvent("PLAYER_REGEN_ENABLED")
        druid.env:RunTimers()
        Check(druid, caster, "after combat")
        moves = 0
        druid.CP.RefreshPublic()
        druid.env:RunTimers()
        assert(moves == 0, "an unchanged place was laid out again")
    end
end

local function CheckClassMarks(toc, vehicle)
    local client = dofile(repo .. "/tools/tests/client_world.lua").New(repo, toc)
    local originalHook, originalMax, originalType = hooksecurefunc, UnitPowerMax, UnitPowerType
    local maximum, vehicleMax, comboReads = 5, 5, 0
    local emberPower
    local rule = { target = "CLASS", mode = "PERCENT", value = 50, mark = true }
    local t = World.Start(repo, toc, "ROGUE", 1, PT_ENERGY, {
        classPowerShape = "CIRCLE", classPowerShapeAlign = "LEFT", classPowerHeight = 12,
        classPowerGap = 0, classPowerWidthMode = "custom", classPowerWidth = 300, resourceMarks = { rule },
    }, { beforeLoad = function(env, state)
        state.vehicle = vehicle
        env.defaultShown, hooksecurefunc = true, client.env.hooksecurefunc
        UnitPowerType = function() return PT_ENERGY, "ENERGY" end
        local unitMax = UnitPowerMax
        UnitPowerMax = function(unit, power, unmodified)
            if power == PT_COMBO then
                if unit == "vehicle" then return vehicleMax end
                comboReads = comboReads + 1
                return maximum
            end
            if emberPower and power == emberPower then return unmodified and 40 or 8 end
            return unitMax(unit, power, unmodified)
        end
    end })
    local cp, b = t.CP, MSUF_DB.bars
    local mark
    for _, child in ipairs({ cp.container:GetChildren() }) do
        if child.marks then mark = child.marks[1] end
    end
    local function Check(expected)
        t.env:RunTimers()
        assert(mark and mark.rule == rule and mark:IsShown() and mark:GetParent():IsShown())
        local _, _, edge, x = mark:GetPoint()
        if edge == "TOPRIGHT" then x = cp.container:GetWidth() + x end
        assert(math.abs(x - expected) < 0.001, "class mark at " .. x .. ", expected " .. expected)
    end
    local refreshLayout = t.ns.Require("MSUF_ClassPower_RefreshLayout", "class marks")
    Check(30)
    -- Registration order can differ from the fixture's frame creation order.
    local listener
    for _, frame in ipairs(t.env.frames) do
        if frame:IsEventRegistered("UNIT_MAXPOWER") and debug.getinfo(frame.scripts.OnEvent, "S").source:find("MSUF_CP_ResourceMarks.lua", 1, true) then
            listener = frame
        end
    end
    assert(listener)
    local builds, placements = 0, 0
    local unregister, clear = listener.UnregisterAllEvents, mark.ClearAllPoints
    listener.UnregisterAllEvents = function(self)
        builds = builds + 1
        return unregister(self)
    end
    local function Dispatch(frame)
        assert(frame:IsEventRegistered("UNIT_MAXPOWER"))
        frame.scripts.OnEvent(frame, "UNIT_MAXPOWER", "player", "COMBO_POINTS")
    end
    -- Waiting for six combo points must leave the separate Energy line alone.
    local playerBar = t.env:CreateFrame("StatusBar", nil, cp._pf)
    playerBar:SetSize(300, 10)
    cp._pf.targetPowerBar = playerBar
    b.resourceMarks[2] = { target = "PLAYER", mode = "PERCENT", value = 50, mark = true }
    rule.mode, rule.value, rule.mark, rule.threshold = "ABSOLUTE", 6, false, true
    rule.color = { 0.123, 0.321, 0.456 }
    assert(refreshLayout())
    local playerMark
    for _, child in ipairs({ playerBar:GetChildren() }) do
        if child.marks then playerMark = child.marks[1] end
    end
    assert(playerMark and playerMark:IsShown() and not mark:IsShown())
    local clearPlayer = playerMark.ClearAllPoints
    playerMark.ClearAllPoints = function(self)
        placements = placements + 1
        return clearPlayer(self)
    end
    if not vehicle then
        assert(t.eventFrame:IsEventRegistered("PLAYER_TALENT_UPDATE"))
        t.env:RunTimers()
        maximum, builds, placements = 4, 0, 0
        t.env:FireEvent("PLAYER_TALENT_UPDATE")
        t.env:RunTimers()
        assert(cp.currentMax == 4 and builds == 0 and placements == 0 and playerMark:IsShown(),
            "ineligible talent change rebuilt Energy")
    end
    local function WaitingMax(value, marksFirst)
        if vehicle then
            vehicleMax = value
            t.env:FireEvent("UNIT_MAXPOWER", "vehicle", "COMBO_POINTS")
        else
            maximum = value
            Dispatch(marksFirst and listener or t.eventFrame)
            Dispatch(marksFirst and t.eventFrame or listener)
        end
        t.env:RunTimers()
    end
    local function CheckWaiting(first)
        t.env:RunTimers()
        builds, placements, comboReads = 0, 0, 0
        for i = 1, 3 do WaitingMax(5, first) end
        if not vehicle then
            assert(comboReads == 3, "waiting MAX reread player combo points")
            comboReads = 0
            t.env:FireEvent("PLAYER_TALENT_UPDATE")
            t.env:RunTimers()
            assert(comboReads == 1, "waiting talent reread player combo points")
        end
        assert(builds == 0 and placements == 0 and playerMark:IsShown(), "waiting class rule rebuilt Energy")
        WaitingMax(7, first)
        assert(builds == 1 and placements == 1)
        t.S.combo = 6
        t.env:FireEvent("UNIT_POWER_FREQUENT", vehicle and "vehicle" or "player", "COMBO_POINTS")
        assert(cp.bars[1]:GetStatusBarColor() == rule.color[1], "waiting class threshold did not activate")
        t.S.combo = 3
        WaitingMax(5, first)
        assert(cp.bars[1]:GetStatusBarColor() ~= rule.color[1])
    end
    CheckWaiting(true)
    if not vehicle then
        CheckWaiting(false)
        if toc == "Mists" then
            -- The same provider converts unmodified embers to slots. The mark
            -- denominator still comes from the separate native display read.
            local constants = t.ns.Require("MSUF_CP_CONST", "class marks")
            emberPower = constants.PT.BurningEmbers
            local resolve = t.ns.ClassPowerConfig.CreateMaxResolver(t.ns.CPClient.UnitPowerMax)
            local count, raw = resolve(emberPower, constants.CPK.MODE.FRACTIONAL)
            assert(count == 4 and raw == nil and UnitPowerMax("player", emberPower) == 8)
            playerMark.ClearAllPoints, listener.UnregisterAllEvents = clearPlayer, unregister
            hooksecurefunc, UnitPowerMax, UnitPowerType = originalHook, originalMax, originalType
            return
        end
        -- Keep spell subscriptions even when the spell cannot use combo points.
        local spell = { target = "PLAYER", mode = "SPELL", resource = "MANA", spellID = 123, mark = true }
        b.resourceMarks[3] = spell
        assert(refreshLayout() and listener:IsEventRegistered("SPELLS_CHANGED"))
        CheckWaiting(true)

        local info, cost = C_Spell.GetSpellInfo, C_Spell.GetSpellPowerCost
        local known, bank = C_SpellBook.IsSpellInSpellBook, Enum.SpellBookSpellBank
        local energy = b.resourceMarks[2]
        local power, price, samples = PT_ENERGY, 35, 0
        Enum.SpellBookSpellBank = bank or { Player = 1 }
        C_SpellBook.IsSpellInSpellBook = function() return true end
        C_Spell.GetSpellInfo = function(id) return { spellID = id } end
        C_Spell.GetSpellPowerCost = function(id)
            samples = samples + 1
            return { { type = power, cost = id == 456 and 9 or price } }
        end
        b.resourceMarks[2], b.resourceMarks[3] = spell, nil
        spell.resource = "ENERGY"
        assert(refreshLayout() and select(4, playerMark:GetPoint()) == 105)
        CheckWaiting(false)
        price = 40
        t.env:FireEvent("UNIT_MAXPOWER", "player", "ENERGY")
        t.env:RunTimers()
        assert(select(4, playerMark:GetPoint()) == 120)

        -- Recheck each cost once without moving Energy until a spell becomes affordable.
        spell.target, spell.resource, power = "CLASS", "COMBO_POINTS", PT_COMBO
        b.resourceMarks[2], b.resourceMarks[3] = energy, spell
        local function CheckWaitingSpells(initial, first, count)
            price = initial
            assert(refreshLayout())
            t.env:RunTimers()
            assert(not mark:IsShown() and playerMark:IsShown() and listener:IsEventRegistered("SPELLS_CHANGED"))
            builds, placements, samples = 0, 0, 0
            for i = 1, 3 do WaitingMax(5, first) end
            assert(samples == 3 * count and builds == 0 and placements == 0, "waiting spell rebuilt Energy")
            price, samples = 4, 0
            WaitingMax(5, first)
            assert(samples == count and builds == 1 and placements == 1, "duplicate spell cost or missing refresh")
            assert(mark:IsShown() and mark.rule == spell and select(4, mark:GetPoint()) == 48)
        end
        for _, first in ipairs({ true, false }) do
            CheckWaitingSpells(8, first, 1)
            CheckWaitingSpells({ __secret = true }, first, 1)
        end
        rule.enabled = false
        CheckWaitingSpells({ __secret = true }, true, 1)
        -- Returning to a previous maximum can unlock a spell without resizing the row.
        local function RecoverWaiting(value, initialPrice, interim, newPrice, expected, interimSamples)
            price = initialPrice
            WaitingMax(value, true)
            local count = cp.currentMax
            price, builds, placements = newPrice, 0, 0
            for _, first in ipairs({ true, false }) do
                comboReads, samples = 0, 0
                WaitingMax(interim, first)
                assert(comboReads == 1 and samples == (interimSamples or 0), "redundant waiting MAX read")
            end
            for i = 1, 2 do
                comboReads, samples = 0, 0
                t.env:FireEvent("PLAYER_TALENT_UPDATE")
                t.env:RunTimers()
                assert(comboReads == 1 and samples == 0, "redundant waiting talent read")
            end
            assert(cp.currentMax == count and not mark:IsShown() and builds == 0 and placements == 0)
            maximum, samples, comboReads = value, 0, 0
            t.env:FireEvent("PLAYER_TALENT_UPDATE")
            t.env:RunTimers()
            assert(cp.currentMax == count and comboReads == 1 and samples == 1 and builds == 1 and placements == 1)
            assert(mark:IsShown() and mark.rule == spell and select(4, mark:GetPoint()) == expected)
        end
        RecoverWaiting(7, 8, { __secret = true }, 4, 48)
        RecoverWaiting(7, 8, nil, 4, 48)
        RecoverWaiting(12, 13, 10, 11, 110, 1)
        RecoverWaiting(1, 2, 0, 1, 12)
        price = 8
        WaitingMax(5, true)
        WaitingMax(4, false)
        samples, builds, placements = 0, 0, 0
        for i = 1, 3 do t.env:FireEvent("PLAYER_TALENT_UPDATE") end
        t.env:RunTimers()
        assert(samples == 0 and builds == 0 and placements == 0)
        price = 4
        WaitingMax(4, true)
        assert(samples == 1 and builds == 1 and mark:IsShown() and select(4, mark:GetPoint()) == 48)
        WaitingMax(5, false)
        b.resourceMarks[4] = { target = "CLASS", mode = "SPELL", spellID = 456, mark = true }
        CheckWaitingSpells(8, false, 2)
        rule.enabled, b.resourceMarks[3], b.resourceMarks[4] = nil, nil, nil
        C_Spell.GetSpellInfo, C_Spell.GetSpellPowerCost = info, cost
        C_SpellBook.IsSpellInSpellBook, Enum.SpellBookSpellBank = known, bank
    end
    playerMark.ClearAllPoints = clearPlayer
    rule.mode, rule.value, rule.mark, rule.threshold = "PERCENT", 50, true, nil
    b.resourceMarks[2], cp._pf.targetPowerBar = nil, nil
    assert(refreshLayout())
    Check(30)
    mark.ClearAllPoints = function(self)
        placements = placements + 1
        return clear(self)
    end
    if vehicle then
        -- The controller sizes the row from player power. Its marks read the vehicle's maximum.
        assert(cp.isVehicle and t.eventFrame:IsEventRegistered("UNIT_MAXPOWER"))
        local function Fire(unit, count, expectedBuilds, expectedPlacements)
            builds, placements = 0, 0
            t.env:FireEvent("UNIT_MAXPOWER", unit, "COMBO_POINTS")
            t.env:RunTimers()
            local last = cp.bars[count]
            assert(cp.currentMax == count and last:IsShown())
            assert(not cp.bars[count + 1] or not cp.bars[count + 1]:IsShown())
            local edge = select(4, last:GetPoint()) + last:GetWidth()
            Check(edge / 2)
            assert(builds == expectedBuilds and placements == expectedPlacements)
        end
        maximum = 4
        Fire("player", 4, 0, 1)
        Fire("player", 4, 0, 0)
        maximum = 5
        Fire("player", 5, 0, 1)
        maximum = 0
        Fire("player", 1, 0, 1)
        Fire("player", 1, 0, 0)
        b.classPowerWidthMode = "auto_pips"
        assert(refreshLayout())
        t.env:RunTimers()
        maximum = 4
        Fire("player", 4, 0, 1)
        Fire("player", 4, 0, 0)
        rule.mode, rule.value = "ABSOLUTE", 3
        assert(refreshLayout())
        Check(48 * 3 / 5)
        vehicleMax = 6
        Fire("vehicle", 4, 1, 1)
        listener.UnregisterAllEvents, mark.ClearAllPoints = unregister, clear
        hooksecurefunc, UnitPowerMax, UnitPowerType = originalHook, originalMax, originalType
        return
    end

    b.classPowerShapeAlign, b.classPowerGap, rule.value = "CENTER", 2, 20
    assert(refreshLayout())
    Check(116 + 68 * 0.2)
    b.classPowerShapeAlign, b.classPowerFillReverse = "RIGHT", true
    assert(refreshLayout())
    Check(300 - 68 * 0.2)
    local previousViewer = EssentialCooldownViewer
    EssentialCooldownViewer = t.env:CreateFrame("Frame", nil, UIParent)
    EssentialCooldownViewer:SetSize(300, 30)
    b.classPowerWidthMode, b.classPowerShapeAlign = "cooldown", "LEFT"
    cp.CDMWidthSyncLayouts(true)
    assert(cp.bars[1]:GetWidth() == 12 and select(4, cp.bars[1]:GetPoint()) == -232)
    Check(68 * 0.8)
    EssentialCooldownViewer, b.classPowerWidthMode = previousViewer, "custom"
    b.classPowerShape = "BAR"
    assert(refreshLayout())
    Check(240)

    local function OrderedMax(value, marksFirst, expected)
        t.env:RunTimers()
        maximum, builds, placements = value, 0, 0
        Dispatch(marksFirst and listener or t.eventFrame)
        Dispatch(marksFirst and t.eventFrame or listener)
        t.env:RunTimers()
        assert(cp.currentMax == value)
        if expected then Check(expected) else assert(not mark:IsShown()) end
        assert(builds == 1 and placements == (expected and 1 or 0), "duplicate or missing class mark refresh")
    end
    b.classPowerShape, b.classPowerGap, b.classPowerFillReverse = "CIRCLE", 0, false
    b.classPowerShapeAlign, rule.mode, rule.value = "LEFT", "ABSOLUTE", 2
    assert(refreshLayout())
    for _, first in ipairs({ true, false }) do
        OrderedMax(7, first, 24)
        OrderedMax(5, first, 24)
        rule.value = 6
        assert(refreshLayout())
        assert(not mark:IsShown())
        OrderedMax(7, first, 72)
        OrderedMax(5, first, nil)
        rule.mode, rule.value = "PERCENT", 50
        assert(refreshLayout())
        OrderedMax(7, first, 42)
        OrderedMax(5, first, 30)
        b.classPowerWidthMode, rule.mode, rule.value = "auto_pips", "ABSOLUTE", 2
        assert(refreshLayout())
        OrderedMax(7, first, 24)
        OrderedMax(5, first, 24)
        b.classPowerWidthMode = "custom"
        assert(refreshLayout())
    end
    -- Different denominators can produce the same fallback or clamped pip count.
    -- Check the talent event in isolation, then repeat it and confirm with MAX.
    local function SameCount(value, count, expected)
        maximum, builds, placements = value, 0, 0
        for _, event in ipairs({ "PLAYER_TALENT_UPDATE", "PLAYER_TALENT_UPDATE", "UNIT_MAXPOWER" }) do
            if event == "UNIT_MAXPOWER" then t.env:FireEvent(event, "player", "COMBO_POINTS")
            else t.env:FireEvent(event) end
            t.env:RunTimers()
            assert(cp.currentMax == count)
            if expected then Check(expected) else assert(not mark:IsShown(), "stale class denominator") end
            if event == "PLAYER_TALENT_UPDATE" then
                assert(builds == 1 and placements == (expected and 1 or 0), "missing or repeated talent refresh")
            end
        end
    end
    rule.value = 6
    assert(refreshLayout())
    OrderedMax(7, true, 72)
    SameCount({ __secret = true }, 7, nil)
    SameCount(7, 7, 72)
    maximum = 12
    t.env:FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS")
    Check(60)
    SameCount(15, 10, 48)
    listener.UnregisterAllEvents, mark.ClearAllPoints = unregister, clear

    -- A talent change can resize the row before the next maximum event.
    local function ChangeMax(value, event)
        maximum = value
        t.env:FireEvent(event, "player", "COMBO_POINTS")
        t.env:RunTimers()
        assert(cp.currentMax == value)
    end
    local function CheckThreshold()
        t.S.combo = 1
        t.env:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
        assert(cp.bars[1]:GetStatusBarColor() ~= rule.color[1])
        t.S.combo = 2
        t.env:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
        assert(cp.bars[1]:GetStatusBarColor() == rule.color[1], "stale class threshold")
    end
    ChangeMax(7, "UNIT_MAXPOWER")
    b.classPowerWidth = 84
    rule.mode, rule.value, rule.threshold, rule.color = "ABSOLUTE", 2, true, { 0.123, 0.321, 0.456 }
    t.S.combo = 2
    assert(refreshLayout())
    Check(24)
    ChangeMax(5, "PLAYER_TALENT_UPDATE")
    Check(24)
    CheckThreshold()
    ChangeMax(5, "UNIT_MAXPOWER")
    Check(24)
    b.classPowerWidth = 300
    assert(refreshLayout())
    ChangeMax(7, "PLAYER_TALENT_UPDATE")
    Check(24)
    CheckThreshold()
    ChangeMax(7, "UNIT_MAXPOWER")
    Check(24)
    ChangeMax(5, "UNIT_MAXPOWER")
    rule.value, b.classPowerFillReverse, b.classPowerShapeAlign = 6, true, "RIGHT"
    assert(refreshLayout())
    assert(not mark:IsShown())
    ChangeMax(7, "PLAYER_TALENT_UPDATE")
    Check(300 - 6 * 12)
    ChangeMax(5, "PLAYER_TALENT_UPDATE")
    assert(not mark:IsShown())
    ChangeMax(7, "UNIT_MAXPOWER")
    Check(300 - 6 * 12)
    rule.value, rule.mark = 2, false
    assert(refreshLayout())
    ChangeMax(5, "PLAYER_TALENT_UPDATE")
    ChangeMax(7, "PLAYER_TALENT_UPDATE")
    CheckThreshold()
    assert(not mark:IsShown())
    b.resourceMarks = nil
    assert(refreshLayout())
    assert(not mark:IsShown() and not cp.RefreshClassMarkMaximum)
    hooksecurefunc, UnitPowerMax, UnitPowerType = originalHook, originalMax, originalType
end
CheckClassMarks("Mainline", false)
CheckClassMarks("Mists", false)
CheckClassMarks("Mists", true)

-- A combat form change suspends the numeric binding until regen. Ironfur has
-- a fixed slot count and no numeric power type for the old mark to sample.
do
    local client = dofile(repo .. "/tools/tests/client_world.lua").New(repo, "Mainline")
    local originalHook, originalPower, originalMax = hooksecurefunc, UnitPower, UnitPowerMax
    local rule = { target = "CLASS", mode = "ABSOLUTE", value = 2, mark = true }
    local t = World.Start(repo, "Mainline", "DRUID", 3, PT_ENERGY, {
        showGuardianIronfur = true, classPowerShape = "CIRCLE", classPowerShapeAlign = "LEFT",
        classPowerHeight = 12, classPowerGap = 0, classPowerWidthMode = "custom",
        classPowerWidth = 300, resourceMarks = { rule },
    }, { beforeLoad = function(env, state)
        state.form = 1
        env.defaultShown, hooksecurefunc = true, client.env.hooksecurefunc
        World.StrictPowerTypes()
    end })
    local cp = t.CP
    local mark = assert(cp.druidMarkVisual:GetParent().marks[1])
    local function CheckCat()
        assert(cp.powerType == PT_COMBO and cp.RefreshClassMarkMaximum)
        assert(mark.rule == rule and mark:IsShown() and select(4, mark:GetPoint()) == 24,
            "Cat combo mark should occupy two of five 12px slots")
    end
    local function ChangeForm(primary, form)
        t.S.primary, t.S.form = primary, form
        t.env:FireEvent("UPDATE_SHAPESHIFT_FORM")
        t.env:AdvanceTime(0.2)
        t.env:RunTimers()
    end
    CheckCat()
    local bound = cp.RefreshClassMarkMaximum
    assert(cp._liteBindingsActive and t.eventFrame:IsEventRegistered("UPDATE_SHAPESHIFT_FORM"))
    t.S.inCombat = true
    t.env:FireEvent("PLAYER_REGEN_DISABLED")
    ChangeForm(World.PT.RAGE, 5)
    assert(cp.powerType == "IRONFUR" and cp.structuralPowerType == cp.powerType and cp.currentMax == 1)
    assert(cp.RefreshClassMarkMaximum == bound and mark.rule == rule and not mark:IsShown())
    ChangeForm(World.PT.RAGE, 5)
    assert(cp.RefreshClassMarkMaximum == bound and mark.rule == rule and not mark:IsShown(),
        "the suspended Cat mark must stay bound without rebuilding in combat")
    t.S.inCombat = false
    t.env:FireEvent("PLAYER_REGEN_ENABLED")
    t.env:RunTimers()
    assert(not cp.RefreshClassMarkMaximum and not mark.rule and not mark:IsShown(),
        "regen should retire the Cat binding for Ironfur")
    ChangeForm(PT_ENERGY, 1)
    CheckCat()
    hooksecurefunc, UnitPower, UnitPowerMax = originalHook, originalPower, originalMax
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
