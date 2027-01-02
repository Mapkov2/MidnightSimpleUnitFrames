-- group_aura_lane_budget_smoke.lua <repoRoot> <Mainline|Forever>
-- Exercise a full aura edit through the real group compiler, native owners and reuse checks.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local creates, filterWrites, bindings, enables = 0, 0, 0, 0
local OnFilterWrite
local world = MenuWorld.Open(root, flavor, { page = "home", keepFlush = true, beforeCore = function(w)
    w.env.IsLoggedIn = function() return true end
    w.env.debugprofilestop = function() return 0 end
    w.env.C_AddOns.IsAddOnLoaded = function() return true end
    w.env.UnitIsPlayerControlledOrGroupMember = function(unit) return unit == "player" or unit:match("^raid%d+$") ~= nil end
    w.env.AnchorUtil = { FlowDirection = { Left = -1, Right = 1, Down = -1, Up = 1 }, FlowLayoutAxis = { Horizontal = 0, Vertical = 1 } }
    local m = w.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "AddItemEnchantment", "SetAuraSlotSortMethod", "SetFlowLayoutAnchorPoint",
        "SetFlowLayoutAxis", "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize",
        "SetAuraGroupSortMethod", "SetAuraGroupMaxFrameCount", "SetAuraGroupLayout" }) do m[name] = Noop end
    function m:SetUnit(unit) self.boundUnit = unit bindings = bindings + 1 end
    function m:GetUnit() return self.boundUnit end
    function m:SetEnabled(enabled) self.ownerEnabled = enabled enables = enables + 1 end
    local function Record(self, key, field, value)
        self._testFilters = self._testFilters or {}
        self._testFilters[key] = self._testFilters[key] or {}
        self._testFilters[key][field] = value
    end
    function m:AddAuraGroup(key, filter, opts)
        creates = creates + 1
        Record(self, key, "filter", filter)
        Record(self, key, "candidates", opts.candidateFilters)
    end
    function m:AddAuraSlot(key, filter, opts)
        creates = creates + 1
        Record(self, key, "filter", filter)
        Record(self, key, "candidates", opts.candidateFilters)
        self._testSlotOpts = self._testSlotOpts or {}
        self._testSlotOpts[key] = opts
    end
    local function Writer(field)
        return function(self, key, value)
            filterWrites = filterWrites + 1
            Record(self, key, field, value)
            if OnFilterWrite then OnFilterWrite(self) end
        end
    end
    m.SetAuraSlotFilterString, m.SetAuraSlotCandidateFilters = Writer("filter"), Writer("candidates")
    m.SetAuraGroupFilterString, m.SetAuraGroupCandidateFilters = Writer("filter"), Writer("candidates")
end })
local GF, A3, env = world.core.GF, world.core.MSUF_Auras3, world.env
GF.EnsureDB()
local conf = GF.GetConf("raid")
conf.enabled, conf.dispelEnabled, conf.hlDispelEnabled, conf.dispelOverlayEnabled = true, true, true, true
conf.dispelSymbolEnabled, conf.spellIndicators = false, { enabled = false }
local auras = conf.auras
auras.enabled, auras.buff.enabled, auras.debuff.enabled, auras.externals.enabled = true, true, true, false
auras.buff.max, auras.debuff.max = 4, 1
auras.buff.blacklist, auras.debuff.blacklist = { spells = { [17] = true } }, { spells = { [589] = true } }
GF.InvalidateCompiledSpecs("raid")

local frames = {}
for i = 1, 40 do
    local unit = "raid" .. i
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame:SetSize(150, 40)
    frame._msufIsGroupFrame, frame._msufGFKind = true, "raid"
    frame.MSUFUnitKey, frame.unit, frame._msufGFUnit = unit, unit, unit
    frame.MSUFSpec = GF.CompileSpec("raid", frame, unit)
    GF.frameList[#GF.frameList + 1] = frame
    GF.frames[frame] = true
    frames[i] = frame
end

local function CheckOwners()
    local first, seen = nil, {}
    for i, frame in ipairs(frames) do
        local unit = "raid" .. i
        local owner = assert(frame.Auras)
        assert(owner._msufA3Applied and owner._msufA3AppliedUnit == unit)
        for _, name in ipairs({ "Buffs", "Debuffs", "GroupSlots" }) do
            local container = assert(owner[name], name)
            assert(not seen[container], "aura container shared across roots or units: " .. name)
            seen[container] = true
            assert(container.ownerEnabled and container:GetUnit() == unit, "missing or stale " .. name)
        end
        local lane = owner._msufA3Config.lanes.buff
        assert(lane.unit == unit and lane.candidateFilters.excludeSpellIDs[17])
        if first then
            assert(lane ~= first and lane._msufA3TrackingSignature ~= first._msufA3TrackingSignature)
            assert(lane._msufA3StructuralSignature == first._msufA3StructuralSignature)
            assert(lane._msufA3LayoutSignature == first._msufA3LayoutSignature)
            assert(lane.candidateFilters ~= first.candidateFilters)
            assert(lane.candidateFilters.excludeSpellIDs ~= first.candidateFilters.excludeSpellIDs)
        end
        first = first or lane
    end
end

assert(A3.RequestUnit("raid"))
CheckOwners()
-- Native callbacks own a snapshot of the live lane, including any inherited layout.
for _, frame in ipairs(frames) do
    local owner = frame.Auras
    local lanes = owner._msufA3Config.lanes
    for _, lane in ipairs({ lanes.buff, lanes.debuff }) do
        local copy = assert(owner[lane.rootKey]._msufA3NativeButtonConfigs[lane])
        assert(copy ~= lane and copy.unit == lane.unit and copy.size == lane.size and copy.nativeFilter == lane.nativeFilter,
            "native button lost the member's filter or geometry")
    end
end
local oldCreates, oldFilters, oldBindings, oldEnables = creates, filterWrites, bindings, enables
local oldLane = frames[1].Auras._msufA3Config.lanes.buff
local count = 0
debug.sethook(function() count = count + 1 end, "", 1)
assert(A3.RequestUnit("raid"))
debug.sethook()
CheckOwners()
assert(creates == oldCreates and filterWrites == oldFilters and bindings == oldBindings and enables == oldEnables,
    "unchanged refresh rewrote native owners")
local current = frames[1].Auras._msufA3Config.lanes.buff
assert(current ~= oldLane and current._msufA3TrackingSignature == oldLane._msufA3TrackingSignature)

-- A sensor's two signatures describe one snapshot, even when the next
-- compile uses different visual settings. Explicit signatures still win.
do
    local build = A3.Runtime.OwnerConfig.GetDispelSensorRootConfig
    local visual, samples = A3.GetNativeVisualSignature, 0
    A3.GetNativeVisualSignature = function()
        samples = samples + 1
        return "visual" .. samples
    end
    local sensor = { enabled = true, unit = "raid1", kind = "dispelBorder", max = 1 }
    local function Compile()
        return assert(build({ group = true, sensors = { dispelBorder = sensor } }))
    end
    local a, b = Compile(), Compile()
    assert(samples == 2, "sensor sampled visual configuration twice per compile")
    assert(a._msufA3LayoutSignature ~= b._msufA3LayoutSignature and
        a._msufA3StructuralSignature ~= b._msufA3StructuralSignature, "sensor reused a stale layout")
    assert(a._msufA3StructuralSignature:sub(-#a._msufA3LayoutSignature) == a._msufA3LayoutSignature)
    sensor._msufA3StructuralSignature = "fixed"
    assert(Compile()._msufA3LayoutSignature:find("visual3", 1, true))
    sensor._msufA3LayoutSignature = "explicit"
    assert(Compile()._msufA3LayoutSignature == "explicit" and samples == 3)
    A3.GetNativeVisualSignature = visual
end

-- A displaced lane cannot take the indexed reuse path. The normal apply
-- path still locates each owner by its own root key.
do
    local root = frames[1].Auras
    local cfg = root._msufA3Config
    local reusable = A3.Runtime.NativeApply.RootCanReuseContainersForConfig
    assert(reusable(root, cfg), "stable raid owners failed the reuse check")
    local lanes = cfg.lanes
    lanes.buff, lanes.debuff = lanes.debuff, lanes.buff
    assert(not reusable(root, cfg), "reuse accepted displaced lanes")
    lanes.buff, lanes.debuff = lanes.debuff, lanes.buff
    assert(reusable(root, cfg), "a failed reuse check changed the existing owners")
end

-- A fresh base with the same scope must pick up both a shape edit and a new filter.
auras.buff.size = current.size + 5
auras.buff.blacklist.spells[139] = true
assert(A3.RequestUnit("raid"))
CheckOwners()
for _, frame in ipairs(frames) do
    local lane = frame.Auras._msufA3Config.lanes.buff
    assert(lane.size ~= current.size and lane.candidateFilters.excludeSpellIDs[139], "stale raid lane")
end
-- The first member compiles directly. The last member consumes the shared
-- layout. All scalar settings including disabled lanes must agree.
local function CheckLayouts()
    local first = frames[1].Auras._msufA3Config.lanes
    local last = frames[40].Auras._msufA3Config.lanes
    for _, key in ipairs({ "buff", "trackedBuff", "debuff", "external" }) do
        local left, right = assert(first[key]), assert(last[key])
        assert(left ~= right and left.unit == "raid1" and right.unit == "raid40")
        for field, value in pairs(left) do
            if type(value) ~= "table" and field ~= "unit" and field ~= "_msufA3TrackingSignature" then
                assert(value == right[field], key .. " layout mismatch on " .. field)
            end
        end
    end
end
CheckLayouts()
do
    -- The first token can compile directly. Later tokens share just the layout
    -- of this revision, never the filter hashes or per-button runtime state.
    local second = frames[2].Auras._msufA3Config.lanes.buff
    local last = frames[40].Auras._msufA3Config.lanes.buff
    local layout = assert(getmetatable(second), "40 raid members retained separate copies of the buff layout")
    assert(layout == getmetatable(last) and layout.__index.size == last.size and second ~= last)
    assert(second.candidateFilters.excludeSpellIDs ~= last.candidateFilters.excludeSpellIDs)
    local size, visual = last.size, last._msufA3NativeVisualInputs
    second.size, second._msufA3NativeVisualInputs = size + 1, {}
    assert(last.size == size and last._msufA3NativeVisualInputs == visual, "per-member writes leaked into a sibling lane")
    second.size, second._msufA3NativeVisualInputs = size, visual
end
local retired = frames[40].Auras.Debuffs
auras.debuff.enabled = false
assert(A3.RequestUnit("raid"))
assert(not retired.ownerEnabled and not frames[40].Auras.Debuffs, "disabled debuffs kept their owner")
auras.debuff.enabled = true
assert(A3.RequestUnit("raid"))
CheckOwners()

auras.buff.showAuraBars = true
auras.buff.stackSize, auras.debuff.spacing = 12, 4
assert(A3.RequestUnit("raid"))
CheckLayouts()
local firstBar, lastBar = frames[1].Auras._msufA3Config.lanes.buff, frames[40].Auras._msufA3Config.lanes.buff
assert(firstBar.auraBarFill and firstBar.width == lastBar.width, "bar geometry did not update on all tokens")
if firstBar.auraBarAppearance then assert(firstBar.auraBarAppearance ~= lastBar.auraBarAppearance) end

auras.buff.auraBarStyle = { growth = "LEFT", combineDebuffs = true, iconPlacement = "OUTSIDE_LEFT" }
auras.debuff.showAuraBars = true
assert(A3.RequestUnit("raid"))
for _, frame in ipairs(frames) do
    local cfg = frame.Auras._msufA3Config
    local buff, debuff = cfg.lanes.buff, cfg.lanes.debuff
    local geometry = assert(cfg.nativeOwnerPlan.owners.GroupAuraFlow).flowGeometry
    assert(geometry.max == buff.max + debuff.max and geometry.anchor == buff.anchor and geometry.size == buff.size,
        "combined aura bar flow lost the member's layout")
end

-- Engine Harmony: a Debuff Stripe sensor with exact-ID blacklist already carries
-- excludeSpellIDs on GroupSlots, so matching exact-ID debuff lanes share that
-- owner while pure-token buffs stay isolated from UNIT_FLAGS/UNIT_FACTION churn.
do
    local planFn = A3.Runtime.OwnerConfig.GetNativeOwnerPlan
    local pureBuff = {
        rootKey = "Buffs", unit = "raid1", enabled = true, max = 4, alpha = 1,
        _msufA3StructuralSignature = "buff-pure",
    }
    local exactDebuff = {
        rootKey = "Debuffs", unit = "raid1", enabled = true, max = 4, alpha = 1,
        candidateFilters = { excludeSpellIDs = { [589] = true } },
        _msufA3StructuralSignature = "debuff-exact",
    }
    local exactDebuffSlot = {
        rootKey = "Debuffs", unit = "raid1", enabled = true, max = 1, alpha = 1,
        candidateFilters = { excludeSpellIDs = { [589] = true } },
        _msufA3StructuralSignature = "debuff-slot-exact",
    }
    local stripeSensor = {
        enabled = true, unit = "raid1", kind = "debuffStripe", max = 1,
        candidateFilters = { excludeSpellIDs = { [589] = true } },
        _msufA3StructuralSignature = "stripe-exact", _msufA3LayoutSignature = "stripe-layout",
    }
    -- 1) Debuff Stripe with excludeSpellIDs absorbs exact-ID debuff flow and leaves pure buffs clean.
    local cfg1 = {
        group = true,
        sensors = { debuffStripe = stripeSensor },
        lanes = { buff = pureBuff, debuff = exactDebuff },
    }
    local plan1 = assert(planFn(cfg1))
    local owner1 = assert(plan1.owners.GroupSlots)
    assert(owner1.flowLane == exactDebuff, "Debuff Stripe owner did not absorb exact-ID debuff lane")
    assert(plan1.ownedLaneKeys.Debuffs and not plan1.ownedLaneKeys.Buffs,
        "pure buff lane was pulled into exact-ID Debuff Stripe container")

    -- 2) Debuff Stripe with excludeSpellIDs absorbs single-slot exact-ID debuff (zero duplicate container).
    local cfg2 = {
        group = true,
        sensors = { debuffStripe = stripeSensor },
        lanes = { debuff = exactDebuffSlot },
    }
    local plan2 = assert(planFn(cfg2))
    local owner2 = assert(plan2.owners.GroupSlots)
    assert(owner2.slotLanes and owner2.slotLanes[1] == exactDebuffSlot and plan2.ownedLaneKeys.Debuffs,
        "Debuff Stripe owner did not absorb exact-ID single-slot debuff lane")

    -- 3) SpellIndicators root prefers exact-ID debuff flow over pure-token buff flow.
    local origRootConfig = A3.SpellIndicators.RootConfig
    A3.SpellIndicators.RootConfig = function()
        return { unit = "raid1", _msufA3StructuralSignature = "si-exact" }
    end
    local cfg3 = {
        group = true,
        lanes = { buff = pureBuff, debuff = exactDebuff },
    }
    local plan3 = assert(planFn(cfg3))
    A3.SpellIndicators.RootConfig = origRootConfig
    local owner3 = assert(plan3.owners.GroupSlots)
    assert(owner3.flowLane == exactDebuff and plan3.ownedLaneKeys.Debuffs and not plan3.ownedLaneKeys.Buffs,
        "SpellIndicators owner pulled pure buffs instead of exact-ID debuffs")

    -- Wave 4 A1 & B3: Dispel sensors never allocate button.Icon or call SetIcon; reuse calls ClearIcon & hides.
    -- 0%-alpha dispel overlay/debuffStripe do not compile native sensors; 0%-alpha behind-bar debuff lane disables
    -- lane compilation while leaving its filter metadata intact for Debuff Stripe.
    local prevOverlay, prevOverlayA = conf.dispelOverlayEnabled, conf.dispelOverlayAlpha
    local prevStripe, prevStripeA = conf.debuffStripeEnabled, conf.debuffStripeAlpha
    local prevBehind, prevAlpha = auras.debuff.behindBar, auras.debuff.behindBarAlpha
    conf.dispelOverlayEnabled, conf.dispelOverlayAlpha = true, 0.5
    conf.debuffStripeEnabled, conf.debuffStripeAlpha = true, 0.6
    GF.InvalidateCompiledSpecs("raid")
    frames[1].MSUFSpec = GF.CompileSpec("raid", frames[1], "raid1")
    assert(A3.RequestUnit("raid"))
    local groupSlots = assert(frames[1].Auras.GroupSlots, "GroupSlots container missing for dispel overlay")
    local initFn
    for _, opts in pairs(groupSlots._testSlotOpts or {}) do
        if type(opts) == "table" and type(opts.initializeFrame) == "function" then
            initFn = opts.initializeFrame
            break
        end
    end
    assert(initFn, "missing dispel sensor initializeFrame callback")
    local iconsBound, iconsCleared = 0, 0
    local function MakeSensorBtn()
        local b = env.CreateFrame("Frame", nil, frames[1])
        local noop = function() end
        for _, m in ipairs({ "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar",
            "SetDurationText", "ClearDurationText", "SetApplicationCount", "ClearApplicationCount",
            "AddDispelTypeTexture", "ClearDispelTypeTextures", "SetDispelTypeText", "ClearDispelTypeText",
            "SetMouseClickEnabled", "SetMouseMotionEnabled", "SetCancelAuraButtons" }) do b[m] = noop end
        b.SetIcon = function() iconsBound = iconsBound + 1 end
        b.ClearIcon = function() iconsCleared = iconsCleared + 1 end
        return b
    end
    local freshBtn = MakeSensorBtn()
    initFn(freshBtn)
    assert(freshBtn.Icon == nil and iconsBound == 0 and iconsCleared == 1,
        "fresh dispel sensor must skip button.Icon allocation and SetIcon")
    local reusedBtn = MakeSensorBtn()
    local staleIcon = env.CreateFrame("Frame", nil, reusedBtn)
    staleIcon:Show()
    reusedBtn.Icon = staleIcon
    initFn(reusedBtn)
    assert(iconsBound == 0 and iconsCleared == 2 and not staleIcon:IsShown() and staleIcon:GetAlpha() == 0,
        "reused dispel sensor must ClearIcon and hide stale button.Icon")

    -- B3: 0% alpha disables dispelOverlay, debuffStripe, and behind-bar debuff lane without dropping debuff metadata.
    conf.dispelOverlayAlpha = 0
    conf.debuffStripeAlpha = 0
    auras.debuff.behindBar, auras.debuff.behindBarAlpha = true, 0
    GF.InvalidateCompiledSpecs("raid")
    frames[1].MSUFSpec = GF.CompileSpec("raid", frames[1], "raid1")
    assert(A3.RequestUnit("raid"))
    local zCfg = frames[1].Auras._msufA3Config
    assert(zCfg.sensors.dispelOverlay == nil, "0% alpha dispelOverlay must not compile a native sensor")
    assert(zCfg.sensors.debuffStripe == nil, "0% alpha debuffStripe must not compile a native sensor")
    assert(zCfg.lanes.debuff and not zCfg.lanes.debuff.enabled,
        "0% alpha behind-bar debuff lane must disable native lane compilation")
    -- Re-enabling debuffStripe at 0.5 while debuff lane stays 0% alpha must still inherit debuff filter metadata.
    conf.debuffStripeAlpha = 0.5
    GF.InvalidateCompiledSpecs("raid")
    frames[1].MSUFSpec = GF.CompileSpec("raid", frames[1], "raid1")
    assert(A3.RequestUnit("raid"))
    assert(frames[1].Auras._msufA3Config.sensors.debuffStripe ~= nil,
        "debuffStripe must still compile from disabled 0%-alpha debuff lane metadata")
    conf.dispelOverlayEnabled, conf.dispelOverlayAlpha = prevOverlay, prevOverlayA
    conf.debuffStripeEnabled, conf.debuffStripeAlpha = prevStripe, prevStripeA
    auras.debuff.behindBar, auras.debuff.behindBarAlpha = prevBehind, prevAlpha
    GF.InvalidateCompiledSpecs("raid")
    frames[1].MSUFSpec = GF.CompileSpec("raid", frames[1], "raid1")
    assert(A3.RequestUnit("raid"))
end

-- "Big Defensive" swaps Blizzard's flag for MSUF's list on friendly units. The row's Full-Frame Effect, its reminder slots
-- and Custom Priority have to select what the icons select, also after the target's reaction changes.
do
    local M, IdentityRefresh = A3.MenuModel, A3.Runtime.IdentityRefresh
    local LISTED, BOTH, UNLISTED, FLAGGED = flavor == "Forever" and 1966 or 185311, 22812, 1459, 999001
    local catalog, flagged = A3.GetBigDefensiveSpellIDHash(), { [BOTH] = true, [FLAGGED] = true }
    assert(catalog[LISTED] and catalog[BOTH] and not catalog[UNLISTED] and not catalog[FLAGGED])
    local assist, unitFrames, failures = true, {}, {}
    env.UnitExists = function() return true end
    env.UnitCanAssist = function(_, unit) return unit == "player" or assist end
    A3.EnsureDB().showPlayer, A3.EnsureDB().showTarget = true, true
    local function Expect(got, want, label)
        if got ~= want then failures[#failures + 1] = ("%s: %s, expected %s"):format(label, tostring(got), tostring(want)) end
    end
    -- Blizzard's matcher: every token, and exact IDs only where the unit is assistable.
    local function Picks(container, friendly)
        local out = {}
        for _, spell in ipairs({ { "listed", LISTED }, { "both", BOTH }, { "unlisted", UNLISTED }, { "flagged", FLAGGED } }) do
            for _, entry in pairs(container and container._testFilters or {}) do
                local include = entry.candidates and entry.candidates.includeSpellIDs
                if entry.filter:find("HELPFUL", 1, true)
                    and (flagged[spell[2]] or not entry.filter:find("BIG_DEFENSIVE", 1, true))
                    and (not include or friendly and include[spell[2]]) then
                    out[#out + 1] = spell[1]
                    break
                end
            end
        end
        return table.concat(out, " ")
    end
    local function Apply(unit)
        local frame = unitFrames[unit]
        if not frame then
            frame = env.CreateFrame("Button", nil, env.UIParent)
            frame:SetSize(200, 50)
            frame.MSUFUnitKey, frame.unit = unit, unit
            frame.MSUFSpec = { width = 200, height = 50, portrait = { shape = "CIRCLE" } }
            unitFrames[unit] = frame
        end
        A3.InvalidateUnitRuntimeConfig(unit)
        A3.BumpRuntimeConfig()
        assert(A3.EnableFrame(frame), unit)
        return frame.Auras
    end
    local function React(friendly)
        assist = friendly
        IdentityRefresh.DirectIdentityRefreshUnit("target")
    end
    -- Judged as if the unit were still assistable: no single write may pass an aura that neither end state shows.
    local wide
    local function NeverWide(container)
        if Picks(container, true):find("unlisted", 1, true) then wide = true end
    end
    local function CheckFlips(root, keys, friendly, hostile, label)
        local built = creates
        for _, state in ipairs({ true, false, true }) do
            wide, OnFilterWrite = false, NeverWide
            React(state)
            OnFilterWrite = nil
            Expect(wide, false, label .. ": unlisted aura let through on the way to " .. (state and "friendly" or "hostile"))
            local writes = filterWrites
            React(state)
            assert(filterWrites == writes, label .. ": an unchanged target rewrote its filters")
            for _, key in ipairs(keys) do
                Expect(Picks(root[key], state), state and friendly or hostile, label .. " " .. key .. (state and " friendly" or " hostile"))
            end
        end
        assert(creates == built, label .. ": a reaction change built new native owners")
    end

    for _, unit in ipairs({ "player", "target" }) do
        M.WriteValue(unit, "buffFrameEffectType", "border")
        M.WriteFilter(unit, "buff", "enabled", true)
        M.WriteFilter(unit, "buff", "bigDefensive", true)
        local root = Apply(unit)
        for _, key in ipairs({ "Buffs", "LaneEffects" }) do Expect(Picks(root[key], true), "listed both", unit .. " " .. key) end
        if unit == "target" then
            CheckFlips(root, { "Buffs", "LaneEffects" }, "listed both", "both flagged", "row")
            M.WriteFilter(unit, "buff", "bigDefensive", false)
            M.WriteFilter(unit, "buff", "externalDefensive", true)
            Apply(unit)
            local writes = filterWrites
            React(false)
            React(true)
            assert(filterWrites == writes, "a reaction change rewrote a row without Big Defensive")
            M.WriteFilter(unit, "buff", "externalDefensive", false)
        end
        M.WriteValue(unit, "buffFrameEffectType", "none")
        M.WriteFilter(unit, "buff", "bigDefensive", false)

        M.ResetCustomContainer(unit, 1)
        local item = M.CustomContainer(unit, 1, true)
        item.enabled, item.auraType = true, "BUFF"
        item.spellIDs, item.prioritySpellIDs = LISTED .. ", " .. BOTH .. ", " .. UNLISTED, { UNLISTED, LISTED, BOTH }
        item.filters.enabled, item.frame.type = true, "border"
        local keys = { "CustomAuras1", "SpellIndicators" }
        for _, order in ipairs({ "DEFAULT", "CUSTOM_PRIORITY" }) do
            item.placed.sortMethod = order
            for _, big in ipairs({ false, true, false, true }) do
                item.filters.bigDefensive = big
                root = Apply(unit)
                for _, key in ipairs(keys) do
                    Expect(Picks(root[key], true), big and "listed both" or "listed both unlisted",
                        ("%s custom %s, Big Defensive %s, %s"):format(unit, order, tostring(big), key))
                end
            end
            if unit == "target" then CheckFlips(root, keys, "listed both", "", "custom " .. order) end
        end
        -- The groups keep the player's order. The one off the list stays in its place and shows nothing.
        local groups = root.CustomAuras1._msufA3PriorityGroupKeys
        assert(#groups == 3, "a priority spell lost its group")
        for i, want in ipairs({ UNLISTED, LISTED, BOTH }) do
            local include = root.CustomAuras1._testFilters[groups[i]].candidates.includeSpellIDs
            Expect(include[want] == true, want ~= UNLISTED, unit .. " priority group " .. i)
        end
        item.placed.sortMethod, item.placed.reminderEnabled, item.frame.type = "DEFAULT", true, "none"
        Expect(Picks(Apply(unit).SpellIndicators, true), "listed both", unit .. " reminder")
        M.ResetCustomContainer(unit, 1)
    end
    assert(#failures == 0, "Big Defensive differs from the icons:\n  " .. table.concat(failures, "\n  "))
end

-- Before layout reuse and skipping absent owners this same Lua 5.1 fixture
-- cost 852040 / 887223 instructions including the widget stubs.
local limit = assert(({ Mainline = 715000, Forever = 750000 })[flavor])
assert(count <= limit, ("%s raid refresh used %d instructions, limit %d"):format(flavor, count, limit))
print(("group_aura_lane_budget_smoke %s: %d instructions, no repeat owner writes"):format(flavor, count))
