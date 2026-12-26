-- Auras 3 unit presence: a target or focus that is out of view or phased switches its native owners off.
-- Real Identity, Presence and IdentityEvents sources on stub dependencies. Checked:
--  * an existing unit with UnitIsVisible false or a UnitPhaseReason disables every gated owner of that unit
--    (SetEnabled(false): no UNIT_AURA, no buttons, no tooltip); its return re-enables them, an exact-ID owner
--    only with the polarity its identity gate wrote;
--  * Spell Indicator roots, group owners and the other unit are never touched; a cleared token or a secret
--    answer never hides;
--  * cost: an unchanged answer writes nothing, UNIT_AURA is registered only while a unit is away, the rare
--    unit events only while target/focus have owners;
--  * the registration paths and the identity gate read the same presence answer;
--  * target/focus changes read presence before the identity refresh, world events before WorldTransition.
-- The last section proves the checks catch five mutants.
-- Usage: lua tools/tests/auras3_unit_presence_smoke.lua <repoRoot>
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

local SECRET = { secret = true }
local unitState = {}
UnitCanAssist = function() return true end
UnitIsVisible = function(unit) local s = unitState[unit] return s == nil or s.visible end
UnitExists = function(unit) local s = unitState[unit] return s ~= nil and s.exists end
UnitPhaseReason = function(unit) local s = unitState[unit] return s and s.phase end

local function SetUnit(unit, visible, exists, phase)
    unitState[unit] = { visible = visible, exists = exists, phase = phase }
end

local function NewFrame()
    local frame = { units = {}, registrations = 0 }
    function frame:SetScript(_, handler) self.onEvent = handler end
    function frame:RegisterUnitEvent(event, unit1, unit2)
        self.units[event] = unit2 and (unit1 .. "+" .. unit2) or unit1
        self.registrations = self.registrations + 1
    end
    function frame:UnregisterEvent(event) self.units[event] = nil end
    return frame
end

-- One world = Identity, Presence and IdentityEvents built from (optionally mutated) sources.
local function NewWorld(mutate)
    local sources = {
        Identity = Read("MSUF_Auras3_Runtime_Identity.lua"),
        Presence = Read("MSUF_Auras3_Runtime_Presence.lua"),
        IdentityEvents = Read("MSUF_Auras3_Runtime_IdentityEvents.lua"),
    }
    if mutate then mutate(sources) end
    local ns = {}
    function ns.Require() return function(unit) return type(unit) == "string" and unit:find("^party%d$") ~= nil end end
    for _, name in ipairs({ "Identity", "Presence", "IdentityEvents" }) do
        assert(loadstring(sources[name], "@" .. name))("MidnightSimpleUnitFrames", ns)
    end
    local world = { pending = {}, frames = {}, order = {}, assist = { target = true, focus = true } }
    local A3 = {
        Runtime = { Identity = {}, Presence = {}, IdentityRefresh = {} },
        SpellIndicators = {},
    }
    function A3.SpellIndicators.ApplyUnitIdentityGate() return false end
    function A3.SpellIndicators.ApplyGroupAssistGate() return false end
    function A3.SpellIndicators.ApplyGroupPresenceGate() return false end
    function A3.Runtime.IdentityRefresh.DirectIdentityRefreshUnit(unit) world.order[#world.order + 1] = "refresh:" .. unit end
    local deps = {
        Platform = {
            RunNextFrame = function(fn) world.pending[#world.pending + 1] = fn end,
            issecretvalue = function(value) return type(value) == "table" and value.secret == true end,
            InCombat = function() return false end,
            CreateFrame = function()
                local frame = NewFrame()
                world.frames[#world.frames + 1] = frame
                return frame
            end,
        },
        OwnerConfig = { GetGroupSlotsRootConfig = function(cfg) return cfg and cfg.groupSlotsRoot end },
        ConfigValues = {
            IsGroupFrame = function(frame) return frame ~= nil and frame.group == true end,
            UnitCanAssistForAuraIdentity = function(unit) return world.assist[unit] end,
        },
        Containers = { UpdateAuraGroupEffectiveFilters = function() end, UpdateAuraSlotEffectiveFilters = function() end },
        WorldTransition = { HandleEvent = function(event) world.order[#world.order + 1] = "world:" .. event end },
        IdentityTopology = { SyncDirectIdentityRefreshEvents = function() end, SetDirectIdentityRefreshEvent = function() end },
    }
    local factories = ns.Auras3RuntimeFactories
    deps.Identity = factories.Identity("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)
    deps.Presence = factories.Presence("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)
    world.Events = factories.IdentityEvents("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)
    world.A3, world.Identity, world.Presence = A3, deps.Identity, deps.Presence
    function world.Flush()
        local queued = world.pending
        world.pending = {}
        for i = 1, #queued do queued[i]() end
        return #queued
    end
    -- Presence reads must precede the identity refresh: record each reader call.
    local read = deps.Presence.ReadUnitAuraPresent
    deps.Presence.ReadUnitAuraPresent = function(unit)
        world.order[#world.order + 1] = "presence:" .. tostring(unit)
        return read(unit)
    end
    return world
end

local function Owner(unit, fields)
    local owner = fields or {}
    owner.unit, owner._msufA3NativeRegistered, owner.writes, owner.enabled = unit, true, 0, true
    function owner:SetEnabled(enabled)
        assert(type(enabled) == "boolean", "SetEnabled must receive a plain boolean")
        self.enabled, self.writes = enabled, self.writes + 1
    end
    function owner:SetAlphaFromBoolean() end
    return owner
end

local function Expect(owner, writes, enabled, what)
    assert(owner.writes == writes, ("%s: %d SetEnabled writes, expected %d"):format(what, owner.writes, writes))
    assert(owner.enabled == enabled, ("%s: enabled %s, expected %s"):format(what, tostring(owner.enabled), tostring(enabled)))
end

local function Fire(frame, event, unit) frame.onEvent(frame, event, unit) end

local function Checks(world)
    local A3, Presence, Identity = world.A3, world.Presence, world.Identity
    SetUnit("target", true, true, nil)
    SetUnit("focus", true, true, nil)
    local lane = Owner("target", { _msufA3NativeLaneConfig = { kind = "buff" } })
    local gated = Owner("target", {
        _msufA3DirectIdentityUnitGated = true,
        _msufA3NativeLaneConfig = { kind = "buff", identityCandidateMode = "assist" },
    })
    local spellRoot = Owner("target", { _msufA3SpellIndicatorRoot = true, _msufA3NativeLaneConfig = {} })
    local focusLane = Owner("focus", { _msufA3NativeLaneConfig = { kind = "debuff" } })
    local partyLane = Owner("party1", { _msufA3NativeLaneConfig = {}, _msufA3ParentFrame = { group = true } })
    A3._directIdentityAuraContainers = {
        target = { [lane] = true, [gated] = true, [spellRoot] = true },
        focus = { [focusLane] = true },
        party1 = { [partyLane] = true },
    }
    A3._unitAuraIdentityState = { target = { assistKnown = true, canAssist = true, revision = 1, initialized = true } }
    A3._unitAuraIdentityOwnersByUnit = { target = { [gated] = true } }
    local all = { lane, gated, spellRoot, focusLane, partyLane }
    local function Writes()
        local sum = 0
        for i = 1, #all do sum = sum + all[i].writes end
        return sum
    end

    -- Topology: rare events follow the owners, nothing is written for present units. -----------------------
    assert(Presence.SyncUnitAuraPresenceEvents(true, true) == true)
    local frame = assert(world.frames[1], "the presence frame is created with the first owner")
    for _, event in ipairs({ "UNIT_PHASE", "UNIT_CTR_OPTIONS", "UNIT_CONNECTION", "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" }) do
        assert(frame.units[event] == "target+focus", event .. " must watch target and focus")
    end
    assert(frame.units.UNIT_AURA == nil, "UNIT_AURA must not be observed while every unit is present")
    assert(Writes() == 0, "present units must not be written")
    local registrations = frame.registrations
    assert(Presence.SyncUnitAuraPresenceEvents(true, true) == false and frame.registrations == registrations,
        "an unchanged topology must not re-register")

    -- Target leaves the view: its gated owners switch off, nothing else moves. -----------------------------
    SetUnit("target", false, true, nil)
    Fire(frame, "UNIT_PORTRAIT_UPDATE", "target")
    Expect(lane, 1, false, "away lane")
    Expect(gated, 1, false, "away exact-ID owner")
    Expect(spellRoot, 0, true, "Spell Indicator root")
    Expect(focusLane, 0, true, "focus while only the target is away")
    Expect(partyLane, 0, true, "group owner")
    assert(frame.units.UNIT_AURA == "target", "UNIT_AURA probes exactly the away unit")
    assert(Presence.UnitAuraOwnerPresent(lane) == false, "registration paths must keep an away owner off")
    assert(Presence.UnitAuraOwnerPresent(spellRoot) == true and Presence.UnitAuraOwnerPresent(focusLane) == true)

    -- Steady state while away: repeated events and the probe cost no write. --------------------------------
    local before = Writes()
    Fire(frame, "UNIT_AURA", "target")
    Fire(frame, "UNIT_MODEL_CHANGED", "target")
    Fire(frame, "UNIT_PHASE", "focus")
    assert(Writes() == before, "an unchanged answer must not write")

    -- The identity gate cannot re-enable an away owner. -----------------------------------------------------
    Identity.SetUnitAuraIdentityOwnerReady(gated, true, true)
    Expect(gated, 2, false, "identity gate while away")

    -- Return: the probe re-enables; the exact-ID owner re-reads its identity and is revealed next frame. -------
    SetUnit("target", true, true, nil)
    Fire(frame, "UNIT_AURA", "target")
    Expect(lane, 2, true, "returned lane")
    Expect(gated, 3, true, "returned exact-ID owner (assist, friendly)")
    assert(frame.units.UNIT_AURA == nil, "the probe ends with the return")
    assert(world.Flush() == 1, "the return schedules one identity reveal")
    Expect(gated, 4, true, "revealed exact-ID owner")

    world.assist.target = false
    SetUnit("target", false, true, nil)
    Fire(frame, "UNIT_CONNECTION", "target")
    SetUnit("target", true, true, nil)
    Fire(frame, "UNIT_AURA", "target")
    world.Flush()
    Expect(gated, 7, false, "an exact-ID owner whose unit turned hostile while away stays off")
    world.assist.target = true

    -- The identity answer cached while away was unknown: the return reads it again. ------------------------
    SetUnit("target", false, true, nil)
    Fire(frame, "UNIT_PORTRAIT_UPDATE", "target")
    A3._unitAuraIdentityState.target.assistKnown, A3._unitAuraIdentityState.target.canAssist = false, nil
    SetUnit("target", true, true, nil)
    Fire(frame, "UNIT_MODEL_CHANGED", "target")
    world.Flush()
    Expect(gated, 10, true, "a stale identity answer must not keep the returned owner off")
    Expect(lane, 6, true, "lane after three away/return cycles")

    -- Phase, cleared token and secret answers. ---------------------------------------------------------------
    SetUnit("focus", true, true, 2)
    Fire(frame, "UNIT_PHASE", "focus")
    Expect(focusLane, 1, false, "phased focus")
    SetUnit("focus", true, true, SECRET)
    Fire(frame, "UNIT_PHASE", "focus")
    Expect(focusLane, 2, true, "a secret phase reason never hides")
    before = Writes()
    SetUnit("focus", false, false, nil)
    Fire(frame, "UNIT_PORTRAIT_UPDATE", "focus")
    SetUnit("focus", SECRET, true, nil)
    Fire(frame, "UNIT_PORTRAIT_UPDATE", "focus")
    SetUnit("focus", false, SECRET, nil)
    Fire(frame, "UNIT_PORTRAIT_UPDATE", "focus")
    assert(Writes() == before, "a cleared token or a secret answer must not hide")
    SetUnit("focus", false, true, nil)
    Fire(frame, "UNIT_PORTRAIT_UPDATE", SECRET)
    Expect(focusLane, 3, false, "a secret payload re-reads both units")

    -- Topology loss drops state and events. ------------------------------------------------------------------
    assert(frame.units.UNIT_AURA == "focus")
    A3._directIdentityAuraContainers.focus = nil
    Presence.SyncUnitAuraPresenceEvents(true, false)
    assert(frame.units.UNIT_PHASE == "target" and frame.units.UNIT_AURA == nil, "focus events leave with its owners")
    assert(not (A3._unitAuraPresenceAbsent and A3._unitAuraPresenceAbsent.focus), "focus state leaves with its owners")
    Presence.SyncUnitAuraPresenceEvents(false, false)
    for event, units in pairs(frame.units) do error(event .. " still registered for " .. tostring(units)) end
    A3._directIdentityAuraContainers.focus = { [focusLane] = true }

    -- Event order: presence is read before the identity refresh and before WorldTransition. --------------------
    Presence.SyncUnitAuraPresenceEvents(true, true)
    world.order = {}
    world.Events.OnEvent(frame, "PLAYER_TARGET_CHANGED")
    assert(world.order[1] == "presence:target" and world.order[2] == "refresh:target",
        "target change order: " .. table.concat(world.order, ","))
    world.order = {}
    world.Events.OnEvent(frame, "PLAYER_FOCUS_CHANGED")
    assert(world.order[1] == "presence:focus" and world.order[2] == "refresh:focus",
        "focus change order: " .. table.concat(world.order, ","))
    world.order = {}
    world.Events.OnEvent(frame, "ZONE_CHANGED_NEW_AREA")
    assert(world.order[#world.order] == "world:ZONE_CHANGED_NEW_AREA" and world.order[1] == "presence:target",
        "world order: " .. table.concat(world.order, ","))
    for _, event in ipairs({ "UNIT_PHASE", "UNIT_CTR_OPTIONS" }) do
        world.order = {}
        world.Events.OnEvent(frame, event, "player")
        local seen = table.concat(world.order, ",")
        assert(seen:find("presence:target", 1, true) and seen:find("presence:focus", 1, true),
            "the player's " .. event .. " must re-read target and focus: " .. seen)
    end
end

-- Wiring that the stub world does not execute: topology and both registration paths read presence.
local function SourceChecks()
    local topology = Read("MSUF_Auras3_Runtime_IdentityTopology.lua")
    local sync = topology:find("Presence.SyncUnitAuraPresenceEvents(hasTarget, hasFocus)", 1, true)
    local early = topology:find("if not hasAny then return false end", 1, true)
    assert(sync and early and sync < early, "the topology sync must reach presence before its no-owner exit")
    assert(topology:find("Presence.SyncUnitAuraPresenceEvents(false, false)", 1, true), "the last owner must clear presence")
    local native = Read("MSUF_Auras3_Runtime_NativeApply.lua")
    local _, count = native:gsub("container:SetEnabled%(Presence%.UnitAuraOwnerPresent%(container%)%)", "")
    assert(count == 2, "both RegisterNativeContainer enable paths must read presence, found " .. count)
end

-- The shared driver carries the player's own phase edge, so it listens while Target or Focus has owners, in a group or not.
local function TopologyChecks()
    local ns = { UF = { IsBossUnit = function() return false end } }
    assert(loadstring(Read("MSUF_Auras3_Runtime_IdentityTopology.lua"), "@IdentityTopology"))("MidnightSimpleUnitFrames", ns)
    local world = NewWorld()
    local A3, noop = world.A3, function() end
    A3.Runtime.IdentityTopology = {}
    A3.Runtime.IdentityRefresh.SyncUnitAuraIdentityRefreshRoute = noop
    A3.Runtime.IdentityRefresh.UpdateDirectIdentityPlayerTaxiState = function() return false, false end
    local driver
    local topology = ns.Auras3RuntimeFactories.IdentityTopology("MidnightSimpleUnitFrames", ns, A3, ns.UF, noop, {
        Identity = world.Identity, Presence = world.Presence, WorldTransition = {},
        ConfigValues = { IsGroupFrame = function() return false end },
        OwnerConfig = { GetGroupSlotsRootConfig = noop }, Containers = {},
        Platform = { RunNextFrame = noop, InCombat = noop, issecretvalue = noop, CreateFrame = function()
            driver = NewFrame()
            function driver:RegisterEvent(event) self.units[event] = "all" end
            function driver:UnregisterAllEvents() self.units = {} end
            return driver
        end },
    })
    topology.Bind({ OnEvent = noop })
    local function Observes(unit, wanted)
        local owner = Owner(unit, { _msufA3NativeLaneConfig = { kind = "buff" } })
        topology.RegisterDirectIdentityRefreshContainer(owner)
        for _, event in ipairs({ "UNIT_PHASE", "UNIT_CTR_OPTIONS" }) do
            assert(driver.units[event] == wanted, ("solo with %s auras: the player's %s is %s"):format(unit, event,
                driver.units[event] and "observed" or "not observed"))
        end
        topology.UnregisterDirectIdentityRefreshContainer(owner)
    end
    Observes("target", "player")
    Observes("focus", "player")
    Observes("player", nil)
end

local function Run(mutate)
    unitState = {}
    Checks(NewWorld(mutate))
end

Run()
SourceChecks()
TopologyChecks()

local mutants = {
    { "the reader always answers present", function(s)
        s.Presence = Mutate(s.Presence, "Presence.ReadUnitAuraPresent = function(unit)\n",
            "Presence.ReadUnitAuraPresent = function(unit)\n    do return true end\n")
    end },
    { "the identity gate ignores presence", function(s)
        s.Identity = Mutate(s.Identity, "polarityVisible == true and Presence.UnitAuraOwnerPresent(container)",
            "polarityVisible == true")
    end },
    { "Spell Indicator roots are gated", function(s)
        s.Presence = Mutate(s.Presence, "container._msufA3SpellIndicatorRoot ~= true\n        and ", "")
    end },
    { "UNIT_AURA is observed for present units", function(s)
        s.Presence = Mutate(s.Presence,
            "UnitPresenceKey(UnitPresenceAbsent(\"target\"), UnitPresenceAbsent(\"focus\"))", "\"both\"")
    end },
    { "the target change refreshes before presence", function(s)
        s.IdentityEvents = Mutate(s.IdentityEvents, "        Presence.UpdateUnitAuraPresence(units[1])\n", "")
    end },
    { "the return keeps the identity answer cached while away", function(s)
        s.Presence = Mutate(s.Presence, "present and Identity.RefreshUnitAuraIdentityState(unit) or nil",
            "present and A3._unitAuraIdentityState and A3._unitAuraIdentityState[unit] or nil")
    end },
    { "Chromie Time phase edges are not observed", function(s)
        s.Presence = Mutate(s.Presence, "\"UNIT_PHASE\", \"UNIT_CTR_OPTIONS\", ", "\"UNIT_PHASE\", ")
    end },
    { "the player's phase edge is ignored", function(s)
        s.IdentityEvents = Mutate(s.IdentityEvents, "        Presence.UpdateAllUnitAuraPresence()\n    end\n\n", "    end\n\n")
    end },
}
for i = 1, #mutants do
    local ok = pcall(Run, mutants[i][2])
    assert(not ok, "mutant survived: " .. mutants[i][1])
end

print("auras3_unit_presence_smoke: OK (" .. #mutants .. " mutants caught)")
