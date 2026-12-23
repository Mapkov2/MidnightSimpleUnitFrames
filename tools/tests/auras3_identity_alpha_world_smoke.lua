-- Auras 3 identity alpha cache against the real Core: a 20 player raid on the emulated secure header takes roster,
-- world, faction and flag events, config re-applies, combat edges and member polarity flips (hide, refresh,
-- reveal). The alpha of every native aura container must match, step by step, the run whose gate sink writes every
-- result, and the cache must save most of the native writes. The oracle is the same source with the repeat check
-- removed, so the two runs differ in nothing else. Real geometry syncs (ButtonVisuals) are part of both runs.
-- In one more raid two members trade places: the containers must read the member who stands behind their token now.
-- Usage: lua tools/tests/auras3_identity_alpha_world_smoke.lua <repoRoot> <Mainline|Forever>
local root, flavor = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", ""), assert(arg[2], "flavor required")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local REPEAT_CHECK = "if region._msufA3GateAlpha == alpha then return true end"

local function OracleSource()
    local file = assert(io.open(root .. "/MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_Identity.lua", "rb"))
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    local first, last = source:find(REPEAT_CHECK, 1, true)
    assert(first, "the gate sink no longer has its repeat check, update this smoke")
    return source:sub(1, first - 1) .. source:sub(last + 1)
end

local hiddenGUID = {}
local function Run(oracle, memberChange)
    local writes, flip, trail = 0, {}, {}
    local h = Harness.New(root, flavor, { beforeBoot = function(h)
        local loadGraph = h.world.LoadGraph
        function h.world:LoadGraph(addon, ...)
            if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
        end
        h.env.C_AddOns.IsAddOnLoaded = function() return true end
        h.env.UnitCanAssist = function(_, unit) return not flip[unit] end
        -- Both clients have this function. It takes away the assist gates of helpful lanes, which the alpha runs are about.
        if memberChange then
            h.env.UnitIsPlayerControlledOrGroupMember = function() return true end
            local isSecret = h.env.issecretvalue
            h.env.issecretvalue = function(value) return value == hiddenGUID or isSecret(value) end
        end
        local M = h.widgets.Methods
        local function Noop() end
        for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
            "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "AddAuraSlot",
            "SetAuraSlotFilterString", "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment",
            "SetFlowLayoutAnchorPoint", "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize" }) do M[name] = Noop end
        function M:AddAuraGroup(_, filter, options)
            self.nativeFilter = filter
            self.nativeCandidates = options.candidateFilters
        end
        function M:SetEnabled(enabled) self.nativeEnabled = enabled end
        function M:GetUnit() return self.nativeUnit end
        function M:SetUnit(unit) self.nativeUnit = unit end
        local setAlpha = M.SetAlpha
        function M:SetAlpha(alpha)
            if self._msufA3NativeLaneConfig ~= nil then writes = writes + 1 end
            return setAlpha(self, alpha)
        end
        if oracle then
            local oracleSource = OracleSource()
            local loadFile = h.world.LoadFile
            function h.world:LoadFile(path, addon, namespace)
                if path:gsub("\\", "/"):find("MSUF_Auras3_Runtime_Identity.lua", 1, true) then
                    return loadFile(self, path, addon, namespace, oracleSource)
                end
                return loadFile(self, path, addon, namespace)
            end
        end
    end })

    -- The next-frame scheduler carries every reveal; unrelated queued features may trip over the offline stubs.
    local function Pump()
        for _ = 1, 3 do
            for _, frame in ipairs(h.widgets.frames) do
                local onUpdate = frame.scripts and frame.scripts.OnUpdate
                local info = onUpdate and debug.getinfo(onUpdate, "S")
                if info and info.source:find("MSUF_Scheduler.lua", 1, true) then pcall(onUpdate, frame, 0.02) end
            end
        end
    end
    local function Drain() h:RunTimers(); Pump(); h:RunTimers() end
    local function Snap(label)
        local parts = {}
        for index, frame in ipairs(h.widgets.frames) do
            if frame._msufA3NativeLaneConfig ~= nil then parts[#parts + 1] = index .. "=" .. tostring(frame.alpha) end
        end
        trail[#trail + 1] = label .. " " .. table.concat(parts, ",")
    end
    local function Reapply(conf)
        h.GF.InvalidateCompiledSpecs("raid")
        h.GF.RefreshHeaderLayout()
        Drain()
    end
    local function Burst()
        for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "UNIT_FACTION",
            "UNIT_FLAGS", "ENTERED_DIFFERENT_INSTANCE_FROM_PARTY", "PARTY_MEMBER_DISABLE", "PARTY_MEMBER_ENABLE" }) do
            h:Event(event, event:find("UNIT_", 1, true) and "player" or nil)
            Snap(event .. "+event")
            Drain()
            Snap(event .. "+timers")
        end
    end
    local function Edge(units, hostile)
        for _, unit in ipairs(units) do flip[unit] = hostile or nil end
        for _, unit in ipairs(units) do h:Event("UNIT_FLAGS", unit) end
        Snap("edge+event")
        Drain()
        Snap("edge+timers")
    end

    local conf = h.GF.GetConf("raid")
    conf.enabled = true
    conf.auras = { enabled = true }
    Reapply(conf)
    h:SetRaid(20)
    h:Event("GROUP_ROSTER_UPDATE")
    Drain()
    if memberChange then return memberChange(h, Drain) end
    Snap("raid")
    for _ = 1, 3 do
        Burst()
        Edge({ "raid3", "raid7" }, true)
        Edge({ "raid3" }, false)
        Edge({ "raid7", "raid11", "raid15" }, true)
        h:Event("UNIT_FACTION", "player")
        Drain()
        Snap("faction")
        Edge({ "raid7", "raid11", "raid15" }, false)
        h:EnterCombat()
        Edge({ "raid2" }, true)
        h:LeaveCombat()
        Drain()
        Snap("regen")
        Edge({ "raid2" }, false)
        Reapply(conf)
        Snap("reapply")
        conf.enabled = false
        Reapply(conf)
        Snap("disable")
        conf.enabled = true
        Reapply(conf)
        Snap("enable")
        h:SetRaid(8)
        h:Event("GROUP_ROSTER_UPDATE")
        Drain()
        Snap("shrink")
        h:SetRaid(20)
        h:Event("GROUP_ROSTER_UPDATE")
        Drain()
        Snap("regrow")
    end
    -- Blizzard always permits HELPFUL exact-ID filtering on the player,
    -- even when the ordinary assist result is false. An addon shadow gate
    -- would leave this native owner disabled before UNIT_AURA can update it.
    flip.player = true
    local auras = h.core.MSUF_Auras3
    h.env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    auras.EnsureDB().customContainers.perUnit.player.items[4].enabled = true
    auras.BumpRuntimeConfig()
    local player = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    player.MSUFUnitKey = "player"
    assert(auras.EnableFrame(player), tostring(auras.nativeAuraRuntimeError))
    Drain()
    local owner = assert(player.Auras.CustomAuras4, "Player defensives did not attach")
    assert(owner.nativeFilter == "HELPFUL" and owner.nativeCandidates.includeSpellIDs[5277],
        "Evasion needs the native helpful exact-ID filter")
    assert(owner.nativeEnabled and owner.alpha > 0,
        "Player defensives were disabled by the assist result")
    return trail, writes
end

local cachedTrail, cachedWrites = Run(false)
local oracleTrail, oracleWrites = Run(true)

assert(#cachedTrail == #oracleTrail and #cachedTrail > 50, "the scenario must run to the end in both worlds")
local states = {}
for step = 1, #cachedTrail do
    assert(cachedTrail[step] == oracleTrail[step],
        ("container alpha diverged at step %d:\n  cached %s\n  oracle %s"):format(step, cachedTrail[step], oracleTrail[step]))
    states[cachedTrail[step]:match("%S+$")] = true
end
local distinct = 0
for _ in pairs(states) do distinct = distinct + 1 end
assert(distinct >= 3, "the scenario never hid or revealed an owner: " .. distinct .. " alpha states")
assert(cachedWrites * 2 < oracleWrites,
    ("the cache saved too little: %d native alpha writes against %d when every result is written"):format(cachedWrites, oracleWrites))

-- Two raid members trade places. The secure header keeps raid2 and raid3 on their frames and the client sends no
-- UNIT_AURA for it, so the containers of exactly these two frames have to read their new member, each of them once.
Run(false, function(h, Drain)
    local seat, guid, reads = {}, h.env.UnitGUID, nil
    h.env.UnitGUID = function(unit) return guid(seat[unit] or unit) end
    function h.widgets.Methods:UpdateAllAuras() reads[self] = (reads[self] or 0) + 1 end
    function h.widgets.Methods:GetOnUpdateMode() return 2 end -- a working container has its update scheduled right after a request
    local function Roster(when, changed, pull)
        reads = {}
        h:Event("GROUP_ROSTER_UPDATE")
        if pull then h:EnterCombat() end
        Drain()
        local lanes = {}
        for _, frame in ipairs(h.widgets.frames) do
            local unit = frame._msufA3NativeLaneConfig ~= nil and frame:IsVisible() and frame.nativeUnit
            if unit then
                local expected = changed and (unit == "raid2" or unit == "raid3") and 1 or 0
                assert((reads[frame] or 0) == expected, ("%s: a container of %s read its auras %d times instead of %d"):format(
                    when, unit, reads[frame] or 0, expected))
                lanes[unit] = (lanes[unit] or 0) + 1
            end
        end
        assert(lanes.raid2 >= 3 and lanes.raid20 == lanes.raid2, "the raid has no aura containers to read")
    end
    local function Trade() seat.raid2, seat.raid3 = seat.raid3 or "raid3", seat.raid2 or "raid2" end
    Roster("same members", false)
    Trade()
    Roster("raid2 and raid3 traded places", true)
    Roster("same members after the trade", false)
    h:EnterCombat()
    Trade()
    Roster("raid2 and raid3 traded places in combat", true)
    Roster("same members after the trade in combat", false)
    h:LeaveCombat()
    Roster("after combat", false)
    -- A pull can land between the roster event and its coalesced callback.
    -- A second pull can catch the callback reserved by PLAYER_REGEN_ENABLED.
    local position, mapReads = h.env.UnitPosition, 0
    h.env.UnitPosition = function(...)
        mapReads = mapReads + 1
        if position then return position(...) end
    end
    local identity = h.core.MSUF_Auras3.Runtime.Identity
    local assist, passes = identity.ScheduleGroupAuraAssistRefreshAll, 0
    identity.ScheduleGroupAuraAssistRefreshAll = function(...)
        passes = passes + 1
        return assist(...)
    end
    Trade()
    Roster("trade immediately before pull", true, true)
    assert(mapReads == 0, "pre-pull roster did map work in combat")
    h:LeaveCombat()
    Trade()
    Roster("trade during a short combat break", true, true)
    assert(mapReads == 0, "a second pull let map work through")
    assert(passes == 2, "each pending roster needs one assist pass")
    h:LeaveCombat()
    h:EnterCombat()
    local readGUID = h.env.UnitGUID
    h.env.UnitGUID = function(unit)
        if unit == "raid2" then return hiddenGUID end
        return readGUID(unit)
    end
    reads = {}
    Drain()
    h.env.UnitGUID = readGUID
    assert(not next(reads) and passes == 2, "a pull without a new roster repeated the refresh")
    assert(mapReads == 0, "a rapid pull ran the deferred map check")
    h:LeaveCombat()
    Drain()
    assert(mapReads > 0, "combat dropped the pending map check")
    Roster("settled after the pulls", false)
end)

print(("auras3_identity_alpha_world_smoke: OK (%d steps, %d alpha states, %d writes against %d)"):format(
    #cachedTrail, distinct, cachedWrites, oracleWrites))
