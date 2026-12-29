-- Auras 3 identity gates write a region's alpha only when it changes.
-- Identity.SetAssistAlpha is the one sink of the Unit identity gate, the Group assist gate and the Group presence
-- container gate. A result the region already shows is not written again (2026-10-26 raid trace: 1,710 writes);
-- every hide, reveal, state change and config change still is. A hidden result is cached only on owners whose alpha
-- nothing but the gates writes: ButtonVisuals.SyncContainerGeometry restores lane.alpha on plain lane containers.
-- Real Identity and Presence sources on stub dependencies; the last section proves the checks catch four mutants.
-- Usage: lua tools/tests/auras3_identity_alpha_smoke.lua <repoRoot>
local repo = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local dir = repo .. "/MidnightSimpleUnitFrames/Auras3/Runtime/"

local function Read(name)
    local file = assert(io.open(dir .. name, "rb"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end

local function Mutate(source, from, to)
    local first, last = source:find(from, 1, true)
    assert(first, "mutant anchor missing, update this smoke: " .. from)
    return source:sub(1, first - 1) .. to .. source:sub(last + 1)
end

local function Compile(source, name)
    return assert(loadstring(source, "@" .. name))
end

local SECRET = { secret = true }
local Secrets = dofile(repo .. "/tools/tests/classpower_secrets.lua")
local presencePath = dir .. "MSUF_Auras3_Runtime_Presence.lua"
UnitCanAssist = function() return true end

-- One world = the Identity and Presence modules built from (optionally mutated) sources.
local function NewWorld(mutate)
    local identitySource, presenceSource = Read("MSUF_Auras3_Runtime_Identity.lua"), Read("MSUF_Auras3_Runtime_Presence.lua")
    if mutate then identitySource = mutate(identitySource) end
    local ns = {}
    function ns.Require() return function(unit) return type(unit) == "string" and unit:find("^raid%d+$") ~= nil end end
    Compile(identitySource, "Identity")("MidnightSimpleUnitFrames", ns)
    Compile(presenceSource, presencePath)("MidnightSimpleUnitFrames", ns)
    Compile(Read("MSUF_Auras3_Runtime_IdentityEvents.lua"), "IdentityEvents")("MidnightSimpleUnitFrames", ns)
    local world = { pending = {}, assist = {}, spell = 0, refreshes = {} }
    local A3 = { Runtime = { Identity = {}, Presence = {}, IdentityRefresh = {} }, SpellIndicators = {} }
    function A3.Runtime.IdentityRefresh.DirectIdentityRefreshUnit(unit) world.refreshes[#world.refreshes + 1] = unit end
    function A3.SpellIndicators.ApplyGroupAssistGate() return false end
    function A3.SpellIndicators.ApplyUnitIdentityGate() return false end
    function A3.SpellIndicators.ApplyGroupPresenceGate() return false end
    local deps = {
        Platform = {
            RunNextFrame = function(fn) world.pending[#world.pending + 1] = fn end,
            issecretvalue = function(value) return Secrets.IsSecret(value) or (type(value) == "table" and value.secret == true) end,
            InCombat = function() return world.combat == true end,
        },
        OwnerConfig = { GetGroupSlotsRootConfig = function(cfg) return cfg and cfg.groupSlotsRoot end },
        ConfigValues = {
            IsGroupFrame = function(frame) return frame ~= nil and frame.group == true end,
            UnitCanAssistForAuraIdentity = function(unit) return world.assist[unit] end,
        },
        Containers = { UpdateAuraGroupEffectiveFilters = function() end, UpdateAuraSlotEffectiveFilters = function() end },
    }
    local factories = ns.Auras3RuntimeFactories
    deps.Identity = factories.Identity("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)
    deps.Presence = factories.Presence("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)
    deps.IdentityTopology = {}
    A3._directIdentityRefreshAllEvents = {}
    world.OnEvent = factories.IdentityEvents("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps).OnEvent
    world.A3, world.Identity, world.Presence = A3, deps.Identity, deps.Presence
    function world.Flush()
        local queued = world.pending
        world.pending = {}
        for i = 1, #queued do queued[i]() end
    end
    return world
end

-- A native region double: counts the writes of the gates and models other writers separately.
local function Region(fields, alphaOnly)
    local region = fields or {}
    region.alpha, region.writes = 1, 0
    if alphaOnly then
        function region:SetAlpha(alpha) self.alpha, self.writes = alpha, self.writes + 1 end
    else
        function region:SetAlphaFromBoolean(value, whenTrue, whenFalse)
            self.writes = self.writes + 1
            if value then self.alpha = whenTrue else self.alpha = whenFalse end
        end
    end
    function region:SetEnabled(enabled) self.enabled = enabled end
    return region
end
local function Owner(mode) return Region({ _msufA3GroupSlotsRoot = true, _msufA3NativeLaneConfig = { identityCandidateMode = mode } }) end
local function SensorRoot(mode) return Region({ _msufA3NativeLaneConfig = { sensorRoot = true, identityCandidateMode = mode } }) end
local function SpellRoot(mode) return Region({ _msufA3SpellIndicatorRoot = true, _msufA3NativeLaneConfig = { identityCandidateMode = mode } }) end
local function Lane(mode, alpha) return Region({ _msufA3NativeLaneConfig = { kind = "buff", identityCandidateMode = mode, alpha = alpha } }) end
-- ButtonVisuals.SyncContainerGeometry: another writer, restoring the lane's own opacity.
local function RestoreLaneAlpha(region) region.alpha = region._msufA3NativeLaneConfig.alpha or 1 end

local function Expect(region, writes, alpha, what)
    assert(region.writes == writes, ("%s: %d writes, expected %d"):format(what, region.writes, writes))
    assert(region.alpha == alpha, ("%s: alpha %s, expected %s"):format(what, tostring(region.alpha), tostring(alpha)))
end

local function CheckGates(world)
    local Identity, Presence, A3 = world.Identity, world.Presence, world.A3
    local Set = Identity.SetAssistAlpha

    -- Sink: repeated state = one write, every state or opacity change = one write, on each region kind. -----------
    for name, make in pairs({ owner = Owner, sensorRoot = SensorRoot, spellRoot = SpellRoot }) do
        local region = make("assist")
        for _ = 1, 4 do assert(Set(region, true, 1) == true) end
        Expect(region, 1, 1, name .. " repeated visible")
        Set(region, false, 1)
        Set(region, false, 1)
        Set(region, false, 0.4)
        Expect(region, 2, 0, name .. " repeated hidden (sole writer)")
        Set(region, true, 1)
        Set(region, true, 0.5)
        Set(region, true, 0.5)
        Expect(region, 4, 0.5, name .. " config change rewrites once")
    end
    do
        local lane = Lane("assist", 0.5)
        Set(lane, true, 0.5)
        Set(lane, true, 0.5)
        Expect(lane, 1, 0.5, "lane repeated visible")
        Set(lane, false, 0.5)
        Set(lane, false, 0.5)
        Expect(lane, 3, 0, "lane hidden always writes (another writer restores lane.alpha)")
        RestoreLaneAlpha(lane)
        Set(lane, false, 0.5)
        Expect(lane, 4, 0, "hide after the geometry sync restored the lane")
        RestoreLaneAlpha(lane)
        Set(lane, true, 0.5)
        Set(lane, true, 0.5)
        Expect(lane, 5, 0.5, "visible after the geometry sync")
        local fallback = Region({}, true)
        Set(fallback, true, 1)
        Set(fallback, true, 1)
        Set(fallback, false, 1)
        Expect(fallback, 2, 0, "SetAlpha fallback sink")
        assert(Set(nil, true, 1) == false and Set({}, true, 1) == false, "a missing sink must report false")
    end
    do
        local region = Owner("assist")
        Set(region, true, 1)
        assert(Set(region, SECRET, 1) == true and Set(region, SECRET, 1) == true)
        Expect(region, 3, region.alpha, "a secret flag is forwarded every time and never cached")
        Set(region, true, 1)
        assert(region.writes == 4, "the plain flag after a secret write must write")
    end

    -- Unit identity owner: hide and reveal still write, a settled owner does not. --------------------------------
    for name, make in pairs({ owner = Owner, sensorRoot = SensorRoot, spellRoot = SpellRoot, lane = function(mode) return Lane(mode, 1) end }) do
        local friendly, hostile = make("assist"), make("hostile")
        friendly._msufA3NativeRegistered = true
        for _ = 1, 3 do
            Identity.SetUnitAuraIdentityOwnerReady(friendly, true, false)
            Identity.SetUnitAuraIdentityOwnerReady(friendly, true, true)
            Identity.SetUnitAuraIdentityOwnerReady(hostile, true, false)
            Identity.SetUnitAuraIdentityOwnerReady(hostile, true, true)
        end
        Expect(friendly, 6, 1, name .. " visible owner: every hide and reveal is a state change")
        assert(friendly.enabled == true, name .. ": the native enable flag must keep following the polarity")
        Expect(hostile, name == "lane" and 6 or 1, 0, name .. " polarity-hidden owner")
    end

    -- Revision cancellation survives: a stale reveal must not show the owner. ---------------------------------------
    do
        local owner = Owner("assist")
        A3._unitAuraIdentityOwnersByUnit = { target = { [owner] = true } }
        local state = Identity.EnsureUnitAuraIdentityState("target")
        state.revision, state.assistKnown, state.canAssist = 2, true, true
        Identity.SetUnitAuraIdentityOwnerReady(owner, true, false)
        Identity.ScheduleUnitAuraIdentityReveal("target", 1)
        world.Flush()
        Expect(owner, 1, 0, "stale reveal revision")
        Identity.ScheduleUnitAuraIdentityReveal("target", 2)
        world.Flush()
        Expect(owner, 2, 1, "current reveal revision")
        A3._unitAuraIdentityOwnersByUnit, A3._unitAuraIdentityState = nil, nil
    end

    -- Group assist gate and presence container gate. -----------------------------------------------------------------
    do
        local frame = { group = true }
        local primary = Owner(nil)
        primary._msufA3ParentFrame = frame
        local groupSlots = { rootKey = "GroupSlots", assistGated = true, identityCandidateMode = "assist" }
        primary._msufA3NativeLaneConfig = groupSlots
        frame.Auras = Region({ _msufA3NativeRoot = true, _msufA3Config = { group = true, enabled = true, groupSlotsRoot = groupSlots } })
        frame.Auras.GroupSlots = primary
        A3._directIdentityAuraContainers = { raid1 = { [primary] = true } }
        for _ = 1, 3 do assert(Identity.ApplyGroupAuraAssistStateToUnit("raid1", true) == true) end
        Expect(primary, 1, 1, "repeated group assist apply")
        Identity.HideGroupAuraAssistOwners("raid1", true)
        Identity.ApplyGroupAuraAssistStateToUnit("raid1", true)
        Expect(primary, 3, 1, "group hide then reveal")
        Identity.ApplyGroupAuraAssistStateToUnit("raid1", false)
        Identity.ApplyGroupAuraAssistStateToUnit("raid1", false)
        Expect(primary, 4, 0, "group assist state change")

        local plain = Owner(nil)
        plain._msufA3ParentFrame = frame
        plain._msufA3NativeLaneConfig = { kind = "groupAuraOwner" }
        A3._directIdentityAuraContainers = { raid1 = { [plain] = true } }
        for _ = 1, 3 do assert(Presence.ApplyGroupAuraPresenceStateToUnit("raid1", true, 1) == true) end
        Expect(plain, 1, 1, "repeated presence apply")
        assert(frame.Auras.writes == 3, "the presence root write is untouched: Edit Mode drag writes that root too")
        Presence.ApplyGroupAuraPresenceStateToUnit("raid1", false, 2)
        Presence.ApplyGroupAuraPresenceStateToUnit("raid1", false, 2)
        Presence.ApplyGroupAuraPresenceStateToUnit("raid1", true, 3)
        Expect(plain, 3, 1, "presence state change")
        A3._directIdentityAuraContainers = nil
    end
end

local function Checks(world)
    CheckGates(world)
    local A3, Presence, Set = world.A3, world.Presence, world.Identity.SetAssistAlpha
    -- A cold scan must preserve UnitIsConnected == false.
    do
        local connectedByUnit = { raid1 = true }
        local savedConn, savedPhase, savedOther, savedGUID = UnitIsConnected, UnitPhaseReason, UnitInOtherParty, UnitGUID
        UnitIsConnected = function(u) return connectedByUnit[u] end
        UnitPhaseReason = function() return nil end
        UnitInOtherParty = function() return false end
        UnitGUID = function(u) return "Player-1-" .. u end
        local frame = { group = true, MSUFUnitKey = "raid1" }
        local plain = Owner(nil)
        plain._msufA3ParentFrame = frame
        plain._msufA3NativeLaneConfig = { kind = "groupAuraOwner" }
        frame.Auras = Region({ _msufA3NativeRoot = true, _msufA3Config = { group = true, enabled = true } })
        A3._directIdentityAuraContainers = { raid1 = { [plain] = true } }
        A3._directIdentityGroupOwnerCounts = { raid1 = 1 }
        A3._directIdentityGroupOwnerCount = 1
        A3._groupAuraPresenceState = nil
        -- Offline outside combat: cold scan must hide both root and owner.
        connectedByUnit.raid1 = false
        Presence.UpdateGroupAuraPresenceState("raid1", true, false, 1, true)
        assert(plain.alpha == 0 and frame.Auras.alpha == 0,
            "OOC offline scan revealed group aura owner (alpha=" .. tostring(plain.alpha) .. ", root=" .. tostring(frame.Auras.alpha) .. ")")
        -- Reconnect restores alpha 1.
        connectedByUnit.raid1 = true
        Presence.UpdateGroupAuraPresenceState("raid1", false, false, 1, true)
        assert(plain.alpha == 1 and frame.Auras.alpha == 1, "reconnected member did not restore alpha 1")
        -- Disconnect via connection event then cold OOC regen scan must stay alpha 0.
        connectedByUnit.raid1 = false
        Presence.UpdateGroupAuraPresenceConnectionState("raid1", false, false)
        assert(plain.alpha == 0 and frame.Auras.alpha == 0, "UNIT_CONNECTION false did not hide offline member")
        Presence.UpdateGroupAuraPresenceState("raid1", true, false, 1, true)
        assert(plain.alpha == 0 and frame.Auras.alpha == 0,
            "post-combat OOC scan erased offline state (alpha=" .. tostring(plain.alpha) .. ")")
        A3._directIdentityAuraContainers, A3._directIdentityGroupOwnerCounts, A3._directIdentityGroupOwnerCount = nil, nil, 0
        A3._groupAuraPresenceState = nil
        UnitIsConnected, UnitPhaseReason, UnitInOtherParty, UnitGUID = savedConn, savedPhase, savedOther, savedGUID
    end

    -- Model check: any gate and geometry-sync sequence leaves the same alpha as writing every result. -------------
    do
        local seed = 20261026
        local function Random(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
        local kinds = { Owner, SensorRoot, SpellRoot, function(mode) return Lane(mode, 0.5) end, function(mode) return Lane(mode, 1) end }
        local live, reference = {}, {}
        for i = 1, #kinds * 2 do live[i], reference[i] = kinds[(i - 1) % #kinds + 1]("assist"), kinds[(i - 1) % #kinds + 1]("assist") end
        local liveWrites, referenceWrites = 0, 0
        for _ = 1, 4000 do
            local i = Random(#live)
            local config = live[i]._msufA3NativeLaneConfig
            if config.kind == "buff" and Random(4) == 1 then
                RestoreLaneAlpha(live[i])
                RestoreLaneAlpha(reference[i])
            else
                local visible = Random(2) == 1
                local alpha = config.kind == "buff" and config.alpha or (Random(3) == 1 and 0.5 or 1)
                Set(live[i], visible, alpha)
                reference[i]:SetAlphaFromBoolean(visible, alpha, 0)
            end
            for j = 1, #live do
                assert(live[j].alpha == reference[j].alpha,
                    ("region %d diverged after step: alpha %s, expected %s"):format(j, tostring(live[j].alpha), tostring(reference[j].alpha)))
            end
        end
        for j = 1, #live do liveWrites, referenceWrites = liveWrites + live[j].writes, referenceWrites + reference[j].writes end
        assert(liveWrites < referenceWrites, "the cache saved nothing: " .. liveWrites .. " vs " .. referenceWrites)
    end
end

local function CheckMemberHints(world)
    local A3, Presence = world.A3, world.Presence
    local guid, reads = "Player-1-B", 0
    local savedConn, savedPhase, savedOther, savedGUID = UnitIsConnected, UnitPhaseReason, UnitInOtherParty, UnitGUID
    UnitIsConnected = function() return true end
    UnitPhaseReason = function() return nil end
    UnitInOtherParty = function() return false end
    UnitGUID = function(unit)
        if unit == "raid2" then
            reads = reads + 1
            return guid
        end
        return "Player-1-A"
    end
    local frame = { group = true, MSUFUnitKey = "raid2", Auras = Region({ _msufA3NativeRoot = true }) }
    local owner = Owner(nil)
    owner._msufA3ParentFrame = frame
    owner._msufA3NativeLaneConfig = { kind = "groupAuraOwner" }
    local function Fire(event) world.OnEvent(nil, event, "raid2") end
    local function FirstSeed(nextGUID, secondDisable)
        A3._directIdentityAuraContainers = { raid1 = { [Owner(nil)] = true } }
        A3._directIdentityGroupOwnerCounts = { raid1 = 1 }
        A3._directIdentityGroupOwnerCount = 1
        A3._groupAuraPresenceState = nil
        guid = "Player-1-B"
        assert(Presence.SetGroupAuraPresenceDisabled("raid2", true) == true, "pre-seed DISABLE was rejected")
        guid = nextGUID
        if secondDisable then Fire("PARTY_MEMBER_DISABLE") end
        A3._directIdentityAuraContainers.raid2 = { [owner] = true }
        A3._directIdentityGroupOwnerCounts.raid2 = 1
        A3._directIdentityGroupOwnerCount = 2
        Presence.SeedGroupAuraPresenceGate(frame, "raid2", false)
        world.Flush()
    end
    FirstSeed("Player-1-B", false)
    assert(owner.alpha == 0 and frame.Auras.alpha == 0, "first seed forgot pre-registration DISABLE for same GUID")
    Fire("PARTY_MEMBER_ENABLE")
    assert(owner.alpha == 0, "ENABLE revealed a member before the full refresh")
    world.Flush()
    assert(owner.alpha == 1 and frame.Auras.alpha == 1, "ENABLE did not reveal raid2")
    FirstSeed("Player-1-C", false)
    assert(owner.alpha == 1 and frame.Auras.alpha == 1, "stale DISABLE was not cleared for a different member GUID")
    FirstSeed("Player-1-C", true)
    assert(owner.alpha == 0 and frame.Auras.alpha == 0, "first seed lost the replacement member's own DISABLE")

    -- A disabled replacement can arrive before an already queued roster pass.
    local state = A3._groupAuraPresenceState.raid2
    state.offline, state.phaseAbsent, state.mapMismatch, state.otherParty = true, true, true, true
    local writes, rootWrites = owner.writes, frame.Auras.writes
    -- The containers of a token have to read its auras again when, and only when, another member may stand behind it.
    local function Refreshes(expected, when)
        local units = table.concat(world.refreshes, ",")
        assert(units == expected, ("%s: auras read again for '%s', expected '%s'"):format(when, units, expected))
        world.refreshes = {}
    end
    world.refreshes = {}
    Fire("PARTY_MEMBER_DISABLE")
    assert(state.offline and state.phaseAbsent and state.mapMismatch and state.otherParty, "same GUID lost presence reasons")
    Refreshes("", "same member")
    guid = "Player-1-D"
    world.OnEvent(nil, "GROUP_ROSTER_UPDATE")
    reads = 0
    Fire("PARTY_MEMBER_DISABLE")
    assert(reads == 1 and state.guid == guid and state.disabled, "DISABLE did not bind the new roster member")
    assert(not (state.offline or state.phaseAbsent or state.mapMismatch or state.otherParty), "replacement inherited absence reasons")
    world.Flush()
    assert(owner.alpha == 0 and frame.Auras.alpha == 0, "roster flush revealed the disabled replacement")
    assert(owner.writes == writes and frame.Auras.writes == rootWrites, "identity change briefly revealed a disabled replacement")
    Refreshes("raid2", "another member behind raid2")

    local stop = Secrets.Watch(presencePath, { strict = true })
    guid = Secrets.New("string")
    Fire("PARTY_MEMBER_DISABLE")
    world.Flush()
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(state.guid == "Player-1-D" and state.disabled and owner.alpha == 0, "restricted GUID replaced the known member")
    Refreshes("raid2", "unreadable GUID behind raid2")

    -- A connection hint may precede the first readable GUID for this slot.
    A3._groupAuraPresenceState.raid2 = nil
    Presence.UpdateGroupAuraPresenceConnectionState("raid2", false, false)
    guid = "Player-1-E"
    Fire("PARTY_MEMBER_DISABLE")
    state = A3._groupAuraPresenceState.raid2
    assert(state.guid == guid and state.offline and state.disabled, "first readable hint discarded an unconfirmed absence")

    -- Combat never runs the full reader. A member who returns during the fight is visible again as soon as the
    -- combat-live readers allow it, and no later than at the first readable connection or phase edge.
    local connected, phase, mapReads, savedPosition = true, nil, 0, UnitPosition
    UnitIsConnected = function() return connected end
    UnitPhaseReason = function() return phase end
    UnitPosition = function() mapReads = mapReads + 1 end
    local function Alpha(expected, when)
        assert(owner.alpha == expected and frame.Auras.alpha == expected,
            ("%s: owner %s, root %s, expected %d"):format(when, tostring(owner.alpha), tostring(frame.Auras.alpha), expected))
    end
    FirstSeed("Player-1-C", false)
    Alpha(1, "member before the fight")
    world.combat, mapReads = true, 0
    Fire("PARTY_MEMBER_DISABLE")
    Alpha(0, "member gone in combat")
    local revealWrites = owner.writes
    Fire("PARTY_MEMBER_ENABLE")
    Alpha(1, "connected member back in combat")
    assert(owner.writes == revealWrites + 1, "the combat reveal must write the owner once")
    Fire("PARTY_MEMBER_DISABLE")
    connected = false
    Fire("PARTY_MEMBER_ENABLE")
    Alpha(0, "ENABLE of a member who is still offline")
    world.OnEvent(nil, "UNIT_CONNECTION", "raid2", true)
    Alpha(1, "connection edge after ENABLE")
    -- The same order with a phase reason that the client reports for the offline unit only.
    Fire("PARTY_MEMBER_DISABLE")
    connected, phase = false, 1
    Fire("PARTY_MEMBER_ENABLE")
    Alpha(0, "ENABLE of an offline member with a phase reason")
    connected, phase = true, nil
    world.OnEvent(nil, "UNIT_CONNECTION", "raid2", true)
    Alpha(1, "connection edge after the phase reason of an offline member")
    connected, phase = true, 1
    Fire("PARTY_MEMBER_DISABLE")
    Fire("PARTY_MEMBER_ENABLE")
    Alpha(0, "ENABLE of a member in another phase")
    phase = nil
    world.OnEvent(nil, "UNIT_PHASE", "raid2")
    Alpha(1, "phase edge after ENABLE")
    A3._groupAuraPresenceState.raid2.mapMismatch = true
    Fire("PARTY_MEMBER_DISABLE")
    Fire("PARTY_MEMBER_ENABLE")
    Alpha(0, "ENABLE of a member last seen on another map")
    assert(mapReads == 0, "the combat release read a map")
    world.combat = nil
    world.OnEvent(nil, "GROUP_ROSTER_UPDATE")
    world.Flush()
    Alpha(1, "full read after the fight")
    -- ENABLE outside combat, but the pull lands before its coalesced reader.
    Fire("PARTY_MEMBER_DISABLE")
    world.Flush()
    Fire("PARTY_MEMBER_ENABLE")
    Alpha(0, "ENABLE before the full reader")
    world.combat = true
    world.Flush()
    Alpha(1, "pull between ENABLE and its reader")
    world.combat, UnitPosition = nil, savedPosition
    UnitIsConnected, UnitPhaseReason, UnitInOtherParty, UnitGUID = savedConn, savedPhase, savedOther, savedGUID
end

Checks(NewWorld())
CheckMemberHints(NewWorld())

-- The checks must catch a cache that is missing, too eager, or blind to secrets. ----------------------------------
local mutants = {
    ["no cache"] = function(source)
        return Mutate(source, "if region._msufA3GateAlpha == alpha then return true end", "")
    end,
    ["hidden cached on plain lanes"] = function(source)
        return Mutate(source, "(alpha ~= 0 or GatesOwnAlpha(region)) and alpha or nil", "alpha")
    end,
    ["secret flag cached"] = function(source)
        return Mutate(source, "if issecretvalue(value) == true then", "if false then")
    end,
    ["trueAlpha ignored"] = function(source)
        return Mutate(source, "local alpha = value and trueAlpha or 0", "local alpha = value and 1 or 0")
    end,
}
for name, mutate in pairs(mutants) do
    local ok = pcall(Checks, NewWorld(mutate))
    assert(not ok, "mutant survived: " .. name)
end

print("auras3_identity_alpha_smoke: OK")
