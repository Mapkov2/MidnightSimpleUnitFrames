-- Run the real group-frame routes with controlled native combat/threat timing.
local root = assert(arg[1], "repository root required"):gsub("\\", "/")
local flavor = assert(arg[2], "client flavor required")
local missingVisualEvents = arg[3] == "missing-visual-events"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local unit
local memberCombat, threat, role = false, nil, "TANK"
local combatReads, threatReads = 0, 0
local opaque, checks, counting = {}, 0, false
local applyErrors = {}
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    local env = harness.env
    local isSecret = env.issecretvalue
    env.issecretvalue = function(value)
        if counting then checks = checks + 1 end
        return rawequal(value, opaque) or isSecret(value)
    end
    if missingVisualEvents then
        env.MAX_BOSS_FRAMES = 5
        local report = env.geterrorhandler()
        env.geterrorhandler = function()
            return function(message)
                if tostring(message):find("GROUP_THREAT_EVENT", 1, true) then applyErrors[#applyErrors + 1] = message end
                report(message)
            end
        end
    end
    env.UnitGroupRolesAssigned = function() return role end
    env.UnitAffectingCombat = function(token)
        if token == unit then
            combatReads = combatReads + 1
            return memberCombat
        end
        return false
    end
    env.UnitThreatSituation = function(token)
        if token == unit then
            threatReads = threatReads + 1
            return threat
        end
    end
end, afterFile = missingVisualEvents and function(harness, path)
    if path:match("/MSUF_UF_Visuals_Common%.lua$") then
        local visuals = assert(harness.world.core.UFVisuals)
        visuals.GROUP_THREAT_EVENT, visuals.GROUP_THREAT_EVENTS = nil, nil
    end
end or nil })
local function Check(frame, corner, label, expectedBorder, expectedCorner)
    assert(frame._msufBorderVisualSource == expectedBorder, label .. ": wrong border")
    assert(corner:IsShown() == expectedCorner, label .. ": wrong corner")
end

for _, scope in ipairs({ "party", "raid" }) do
    local conf = h.GF.GetConf(scope)
    conf.enabled, conf.showPlayer = true, true
    conf.ciEnabled, conf.ciSlotTL, conf.aggroMode = true, "aggro", "ALL"
    local general = h.env.MSUF_DB.general
    local savedGeneralMode, savedGroupMode, savedGroupOverrides = general.aggroMode, conf.aggroMode, conf.hlOverride
    general.aggroMode, conf.aggroMode, conf.hlOverride = "TANK", "ALL", nil
    local compiled = h.GF.CompileSpecFromConf(scope, conf)
    assert(compiled.border.aggroMode == "TANK" and compiled.cornerIndicators.aggroMode == "TANK",
        scope .. ": All frames role filter did not reach border and corner indicators")
    conf.aggroMode, conf.barStyle = "HEALER", { aggroMode = true }
    compiled = h.GF.CompileSpecFromConf(scope, conf)
    assert(compiled.border.aggroMode == "HEALER" and compiled.cornerIndicators.aggroMode == "HEALER",
        scope .. ": explicit group role filter did not override All frames")
    general.aggroMode, conf.aggroMode, conf.hlOverride, conf.barStyle = savedGeneralMode, savedGroupMode, savedGroupOverrides, nil
    unit = scope .. "1"
    h.GF.RefreshHeaderLayout()
    if scope == "raid" then
        h:SetRaid(5)
    else
        if missingVisualEvents then
            h:Event("PLAYER_LEAVING_WORLD")
            h.env.IsInInstance = function() return true, "party" end
        end
        h:SetRoster({ "player", "party1", "party2" })
        if missingVisualEvents then h:Event("PLAYER_ENTERING_WORLD", false, false) end
    end
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    assert(#applyErrors == 0, table.concat(applyErrors, "\n"))
    local frame = assert(h.GF.FrameForUnit(unit))
    local corner = assert(frame.MSUFGFCornerIndicators.TL)

    Check(frame, corner, "baseline", "normal", false)
    memberCombat, threat = true, 3
    local pair = h.world.core.UFVisuals.ResolveGroupAggroPair
    local function Pair(status, assigned, expectedBorder, expectedCorner, limit)
        threat, role, checks, counting = status, assigned, 0, true
        local border, indicator = pair(frame, unit, "TANK", "NON_TANK")
        counting = false
        assert(border == expectedBorder and indicator == expectedCorner, "wrong role filter")
        assert(checks <= limit, "paired threat checks: " .. checks)
    end
    Pair(3, "TANK", true, false, 3)
    Pair(3, "HEALER", false, true, 3)
    Pair(3, opaque, false, false, 3)
    Pair(3, nil, false, false, 3)
    Pair(opaque, "TANK", false, false, 1)
    threat, role = 3, "TANK"
    h:EnterCombat()
    threatReads, combatReads = 0, 0
    local threatRoute = assert(frame.UNIT_THREAT_SITUATION_UPDATE)
    threatRoute(frame, "UNIT_THREAT_SITUATION_UPDATE", unit)
    Check(frame, corner, "positive threat", "aggro", true)
    assert(threatReads == 1 and combatReads == 1, "paired event must share native reads")

    memberCombat, threat = false, nil
    h:LeaveCombat()
    Check(frame, corner, "regen without a final threat event", "normal", false)

    threat = 3
    h:Event("UNIT_THREAT_SITUATION_UPDATE", unit)
    Check(frame, corner, "late positive threat out of combat", "normal", false)

    memberCombat = true
    h:EnterCombat()
    h:Event("UNIT_THREAT_SITUATION_UPDATE", unit)
    h:LeaveCombat()
    Check(frame, corner, "member still fighting when player leaves combat", "aggro", true)

    memberCombat = false
    h:Event("UNIT_FLAGS", unit)
    Check(frame, corner, "member-only combat exit with stale threat", "normal", false)
    h:Event("UNIT_THREAT_LIST_UPDATE", unit)
    Check(frame, corner, "late threat list event after flags", "normal", false)
    memberCombat = true
    h:Event("UNIT_FLAGS", unit)
    Check(frame, corner, "combat flag arrives after threat in ALL mode", "aggro", true)

    -- Check independent role predicates in both the direct and mixed routes.
    frame._msufBorderRuntimeAggroMode = "TANK"
    frame._msufGFCornerPreparedCfg.runtimeAggroMode = "NON_TANK"
    h:Event("UNIT_THREAT_SITUATION_UPDATE", unit)
    Check(frame, corner, "distinct role modes via threat", "aggro", false)
    role = "DAMAGER"
    local flagsRoute = assert(frame.UNIT_FLAGS)
    threatReads = 0
    flagsRoute(frame, "UNIT_FLAGS", unit)
    Check(frame, corner, "distinct role modes via flags", "normal", true)
    assert(threatReads == 1, "mixed routes must share the raw threat read")
    role = "TANK"
    frame._msufGFCornerPreparedCfg.runtimeAggroMode = "ALL"

    -- Resetting prepared textures must invalidate the visibility cache.
    h.UF.elements.GroupCornerIndicators.Apply(frame)
    assert(corner:IsShown() == true, "reapply must restore an active corner")

    -- A layer change moves the drawn corner; regions are never freed in game.
    for _, layer in ipairs({ 5, 8, 7 }) do
        conf.ciLayer = layer
        h.GF.RefreshVisuals(scope, h.GF.DIRTY_VISUAL)
        assert(frame.MSUFGFCornerIndicators.TL == corner, "a layer change made another corner texture")
        local holder = corner:GetParent()
        assert(holder:GetFrameLevel() == h.UF.Layers.FrameElementLevel(frame, layer, 7, 8), "corner layer not applied")
        assert(select(2, corner:GetPoint(1)) == holder and corner:IsShown(), "the moved corner lost its place")
    end
    assert(select(2, corner:GetDrawLayer()) == 7, "corner sublayer not applied")
    memberCombat, threat = false, nil
    combatReads = 0
    threatRoute(frame, "UNIT_THREAT_SITUATION_UPDATE", unit)
    assert(combatReads == 0, "clear or unavailable threat should skip the combat query")
    Check(frame, corner, "threat lost", "normal", false)

    -- "Group threat visuals show for": a group shows the roles chosen on All frames until it owns the choice itself.
    local general = h.env.MSUF_DB.general
    local function Roles(label, shared, stored, owner, expected)
        general.aggroMode, conf.aggroMode = shared, stored
        conf.barStyle, conf.hlOverride = owner == "own" and { aggroMode = true } or nil, owner == "custom settings"
        h.world.core.ApplyService.RequestGroupAggroRole(nil, owner and scope or "shared")
        h:RunTimers()
        for _, assigned in ipairs({ "TANK", "HEALER" }) do
            local shown = expected[assigned] == true
            memberCombat, threat, role = true, 3, assigned
            h:Event("UNIT_THREAT_SITUATION_UPDATE", unit)
            Check(frame, corner, scope .. " " .. assigned .. " with aggro, " .. label, shown and "aggro" or "normal", shown)
            memberCombat, threat = false, nil
            h:Event("UNIT_THREAT_SITUATION_UPDATE", unit)
        end
    end
    Roles("Tanks only on All frames", "TANK", "ALL", nil, { TANK = true })
    Roles("the group's own All roles beside Tanks only on All frames", "TANK", "ALL", "own", { TANK = true, HEALER = true })
    Roles("the group's own Healers only", "ALL", "HEALER", "own", { HEALER = true })
    Roles("an older profile's group with Custom settings", "ALL", "HEALER", "custom settings", { HEALER = true })
    Roles("All roles on All frames after the group gave its Healers only up", "ALL", "HEALER", nil, { TANK = true, HEALER = true })
    general.aggroMode, conf.aggroMode = nil, "HEALER"
    conf.barStyle, conf.hlOverride = { aggroMode = false }, true
    h.world.core.ApplyService.RequestGroupAggroRole(nil, scope)
    h:RunTimers()
    assert(frame._msufBorderRuntimeAggroMode == "ALL"
        and frame._msufGFCornerPreparedCfg.runtimeAggroMode == "ALL",
        scope .. ": an unowned old aggro value overrode the fallback when All frames had no value")
end
assert(#h.violations == 0, "group aggro refresh wrote a protected object")
print("group aggro recovery (" .. flavor .. "): ok")
