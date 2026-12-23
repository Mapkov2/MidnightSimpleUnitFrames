-- group_aura_lane_budget_smoke.lua <repoRoot> <Mainline|Forever>
-- Exercise a full aura edit through the real group compiler, native owners and reuse checks.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local creates, filterWrites, bindings, enables = 0, 0, 0, 0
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
    function m:AddAuraGroup() creates = creates + 1 end
    m.AddAuraSlot = m.AddAuraGroup
    local function WriteFilter() filterWrites = filterWrites + 1 end
    m.SetAuraSlotFilterString, m.SetAuraSlotCandidateFilters = WriteFilter, WriteFilter
    m.SetAuraGroupFilterString, m.SetAuraGroupCandidateFilters = WriteFilter, WriteFilter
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

-- Before layout reuse and skipping absent owners this same Lua 5.1 fixture
-- cost 852040 / 887223 instructions including the widget stubs.
local limit = assert(({ Mainline = 715000, Forever = 750000 })[flavor])
assert(count <= limit, ("%s raid refresh used %d instructions, limit %d"):format(flavor, count, limit))
print(("group_aura_lane_budget_smoke %s: %d instructions, no repeat owner writes"):format(flavor, count))
