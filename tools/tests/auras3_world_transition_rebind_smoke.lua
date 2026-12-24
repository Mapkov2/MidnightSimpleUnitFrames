local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local source = root .. "/MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_WorldTransition.lua"

local function BuildWorld(interface, retail)
    local ns = { Client = { Interface = interface, IsRetail = retail ~= false } }
    local a3 = { Runtime = { WorldTransition = {} }, SpellIndicators = {} }
    local calls = {}
    local function Hit(key, container)
        calls[#calls + 1] = { key, container }
    end
    local function FullRebind(container)
        Hit("native refresh", container)
        container.pendingAuraRefresh = true
    end
    a3.Runtime.Containers = {
        ManagedAuraContainerSupportsGeometryRepair = function() return true end,
        NativeContainerVisible = function(container) return container.visible end,
        SyncManagedAuraContainerGeometry = function(container, force)
            assert(force == true)
            Hit("geometry", container)
            container._msufA3ForceManagedAuraGeometry = nil
            return true
        end,
    }
    a3.Runtime.Identity = { UpdateGroupAuraAssistState = function(unit, changed, force, silent, adopt)
        assert(unit == "raid1" and changed == false and force == true and silent == false)
        Hit(adopt and "adopt assist" or "keep assist pending")
    end }
    a3.Runtime.IdentityRefresh = { ScheduleDirectIdentityRefreshAll = function(group, force, skip)
        assert(group == false and force == true)
        Hit(skip and "schedule geometry" or "schedule reload")
    end }
    a3.Runtime.NativeApply = { ReplaceIfStuck = function(container) Hit("stuck check", container) end }
    a3.Runtime.Presence = { ScheduleGroupAuraPresenceRefreshAll = function(force, recompute)
        assert(force == true and recompute == true)
        Hit("schedule presence")
    end }
    a3.SpellIndicators.Recreate = function(container) Hit("spell recreate", container); return {} end
    assert(loadfile(source))("MidnightSimpleUnitFrames", ns)
    local transition = ns.Auras3RuntimeFactories.WorldTransition("MidnightSimpleUnitFrames", ns, a3, {}, function() end, {
        Identity = {
            IsLiveGroupAuraFrame = function(frame) return frame.isGroup end,
            ContainerOwnsHelpfulAuras = function(container) return container.helpful end,
        },
        Presence = { SyncCuratedBigDefensiveContainer = function(container)
            if not container.filterChanged then return false end
            Hit("filter refresh", container)
            return true
        end },
    })
    transition.Bind({
        ApplyLane = function(_, lane, frame, recreate)
            assert(lane and recreate == true)
            Hit("unit recreate", frame)
            return {}
        end,
        RecreateGroupSlots = function(container) Hit("group recreate", container); return {} end,
    })
    local function NewOwner(group, helpful, visible, canRefresh)
        local owner = {
            _msufA3GroupSlotsRoot = group,
            _msufA3NativeLaneConfig = {},
            _msufA3ParentFrame = { isGroup = group },
            _msufA3Root = {},
            helpful = helpful,
            visible = visible,
        }
        if canRefresh ~= false then owner.UpdateAllAuras = FullRebind end
        return owner
    end
    local function Count(key, container)
        local found = 0
        for i = 1, #calls do
            if calls[i][1] == key and (container == nil or calls[i][2] == container) then found = found + 1 end
        end
        return found
    end
    return transition, NewOwner, Count, a3
end

-- First native rebind, last 12.1 patch and the 12.2 full-rebuild path.
for _, interface in ipairs({ 120105, 120107, 120200 }) do
    local transition, Owner, Count, a3 = BuildWorld(interface)
    local group, unit = Owner(true, true, true), Owner(false, true, false)
    local changed, harmful = Owner(true, true, true), Owner(true, false, true)
    local hiddenHarmful, unsupported = Owner(true, false, false), Owner(true, true, true, false)
    local spell = Owner(true, true, true)
    changed.filterChanged, spell._msufA3SpellIndicatorRoot = true, true
    local owners = { [group] = true, [unit] = true, [changed] = true, [harmful] = true,
        [hiddenHarmful] = true, [unsupported] = true, [spell] = true }
    assert(transition.HandleEvent("PLAYER_ENTERING_WORLD", false, true))
    assert(a3._directIdentityRefreshRecreateHelpfulAuras == true and Count("schedule reload") == 1)
    assert(transition.RefreshUnit("raid1", owners, true, false, true))
    assert(Count("native refresh", group) == 1 and Count("group recreate", group) == 0,
        "Retail must reuse a helpful group container and request a full rebind")
    assert(Count("native refresh", unit) == 1 and Count("unit recreate") == 0 and unit.pendingAuraRefresh)
    assert(Count("geometry", group) == 1 and group.pendingAuraRefresh)
    assert(Count("filter refresh", changed) == 1 and Count("native refresh", changed) == 1 and changed.pendingAuraRefresh)
    assert(Count("native refresh", harmful) == 1 and Count("native refresh", hiddenHarmful) == 0)
    assert(Count("group recreate", unsupported) == 1 and Count("spell recreate", spell) == 1)
    assert(Count("keep assist pending") == 1)
    for owner in pairs(owners) do
        assert(Count("stuck check", owner) == Count("native refresh", owner), "a refreshed container was not checked for being stuck")
    end
    assert(transition.HandleEvent("PLAYER_ENTERING_WORLD", false, false) and Count("schedule geometry") == 1)
    assert(transition.RefreshUnit("raid1", { [group] = true }, false, true, false))
    assert(Count("native refresh", group) == 1 and Count("geometry", group) == 2)
end

for _, flavor in ipairs({ {120100, true}, {120107, false}, {nil, true} }) do
    local transition, Owner, Count = BuildWorld(flavor[1], flavor[2])
    local group, unit = Owner(true, true, true), Owner(false, true, true)
    assert(transition.RefreshUnit("raid1", { [group] = true, [unit] = true }, true, false, true))
    assert(Count("group recreate", group) == 1 and Count("unit recreate", unit._msufA3ParentFrame) == 1)
    assert(Count("native refresh") == 0 and Count("keep assist pending") == 1)
end
print("PASS Auras3 world transition: native rebind, compatibility fallback, and unchanged geometry routing")
