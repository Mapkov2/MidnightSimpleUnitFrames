-- classpower_balance_aura_budget_smoke.lua <repoRoot>
--
-- Native aura queries per Balance Druid UNIT_AURA (ClassPower/MSUF_CP_BalanceDruid.lua).
-- The Balance runtime tracks six Eclipse auras. Every C_UnitAuras getter call
-- it makes on a UNIT_AURA is a native call, so they are counted, not timed:
--   * a full update (or a restricted payload) rebuilds the six from the client;
--   * an empty incremental update only refreshes the eclipse colour.
-- The eclipse refresh after a rebuild reuses the rebuild's answers, and an
-- absent eclipse costs one query per getter (the controller's getter already
-- asked GetPlayerAuraBySpellID). Before wave 4 the same events cost 30, 30, 15
-- and 15 queries; the early-removal fix (the controller no longer caches
-- Eclipse auras) briefly raised them to 31, 36, 18 and 18.
-- The eclipse colour is checked too, so a runtime that stopped looking at the
-- auras cannot pass on a low count.
--
-- Runs the real ClassPower stack (tools/tests/classpower_world.lua).
-- Plain Lua 5.1, repo root as arg 1.

local repo = assert(arg and arg[1], "repository root argument missing"):gsub("\\", "/"):gsub("/$", "")
local World = assert(loadfile(repo .. "/tools/tests/classpower_world.lua"))()

local SOLAR = 1233346
local BUDGETS = {
    ["full update, Solar present"] = 11,
    ["full update, no eclipse"] = 12,
    ["empty incremental update, Solar present"] = 10,
    ["empty incremental update, no eclipse"] = 12,
}

local failures = {}
local function Check(condition, message)
    if not condition then failures[#failures + 1] = message end
end

local solarUntil
local queries = 0
local aura
local t = World.Start(repo, "Mainline", "DRUID", 1, 8, nil, { beforeLoad = function()
    local function Answer(spellID)
        queries = queries + 1
        if spellID == SOLAR and solarUntil then
            aura = aura or { spellId = spellID, auraInstanceID = 77, duration = 15 }
            aura.expirationTime = solarUntil
            return aura
        end
        return nil
    end
    C_UnitAuras.GetPlayerAuraBySpellID = Answer
    C_UnitAuras.GetUnitAuraBySpellID = function(_, spellID) return Answer(spellID) end
    C_UnitAuras.GetAuraDataByAuraInstanceID = function() queries = queries + 1 return nil end
    C_UnitAuras.GetUnitAuras = function() queries = queries + 1 return {} end
end })

local playerFrame = MSUF_NS.UF.GetFrame("player")
local bar = CreateFrame("StatusBar", nil, playerFrame)
playerFrame.targetPowerBar = bar
bar:SetStatusBarColor(0.3, 0.52, 0.9, 1)
bar._msufR, bar._msufG, bar._msufB, bar._msufA = 0.3, 0.52, 0.9, 1

local balanceFrame
for _, frame in ipairs(t.env.frames) do
    if frame ~= t.eventFrame and frame.events and frame.events.UNIT_AURA and frame.events.UPDATE_SHAPESHIFT_FORM then
        balanceFrame = frame
    end
end
assert(balanceFrame, "the Balance runtime did not bind its events")

local EMPTY = { addedAuras = {}, updatedAuraInstanceIDs = {}, removedAuraInstanceIDs = {} }
local function Measure(label, payload)
    queries = 0
    balanceFrame.scripts.OnEvent(balanceFrame, "UNIT_AURA", "player", payload)
    t.env:RunTimers()
    Check(queries <= BUDGETS[label], ("%s: %d aura queries (budget %d)"):format(label, queries, BUDGETS[label]))
    return queries
end

local function Solar() return bar.color and bar.color[1] == 0.82 and bar.color[3] == 0.25 end

solarUntil = GetTime() + 15
Measure("full update, Solar present", { isFullUpdate = true })
local measured = {}
measured[1] = Measure("full update, Solar present", { isFullUpdate = true })
Check(Solar(), "a Solar Eclipse did not colour the Player Power bar")
measured[2] = Measure("empty incremental update, Solar present", EMPTY)
Check(Solar(), "an empty aura update dropped the Solar Eclipse colour")
solarUntil = nil
measured[3] = Measure("full update, no eclipse", { isFullUpdate = true })
Check(not Solar(), "the eclipse colour outlived the eclipse")
measured[4] = Measure("empty incremental update, no eclipse", EMPTY)
-- A restricted payload takes the rebuild path too.
Measure("full update, no eclipse", { isFullUpdate = { __secret = true } })

-- ClassPower & Detached Power hideOOC zero-render contracts (unprotected & protected hosts).
do
    local combatFlag, lockdownFlag = false, false
    local r = World.Start(repo, "Mainline", "ROGUE", 1, World.PT.ENERGY, { classPowerHideOOC = true }, {
        beforeLoad = function()
            _G.UnitAffectingCombat = function() return combatFlag end
            _G.InCombatLockdown = function() return lockdownFlag end
        end,
    })
    local CP = r.CP
    local container = assert(CP.container, "missing ClassPower container")
    Check(CP.visible and not container.shown and container._msufOocHidden == true and container:GetAlpha() == 1,
        "unprotected ClassPower container with classPowerHideOOC must truly hide OOC with _msufOocHidden")
    -- Detached Power ResolveDetachedWidth still reads container width while _msufOocHidden == true.
    container:SetWidth(244)
    _G.MSUF_ClassPowerContainer = container
    local ns = _G.MSUF_NS
    local Power = assert(ns.UF and ns.UF.elements and ns.UF.elements.Power, "missing Power element")
    local w = Power.ResolveDetachedWidth(ns.UF.GetFrame("player"), {
        detachedSyncClass = true, detachedWidth = 111,
    })
    Check(w == 244, "detached power lost ClassPower width while _msufOocHidden == true (got " .. tostring(w) .. ")")
    -- Entering combat restores the container and clears _msufOocHidden.
    combatFlag = true
    r.onEvent(r.eventFrame, "PLAYER_REGEN_DISABLED")
    Check(container.shown and container._msufOocHidden == nil and container:GetAlpha() == 1,
        "combat start did not show OOC-hidden ClassPower container")
    combatFlag = false
    r.onEvent(r.eventFrame, "PLAYER_REGEN_ENABLED")
    Check(not container.shown and container._msufOocHidden == true,
        "combat exit did not re-hide ClassPower container OOC")
    -- Hidden OOC container becomes protected OOC: next OOC paint restores shown + alpha 0 so lockdown cannot strand it.
    container.IsProtected = function() return true end
    r.onEvent(r.eventFrame, "PLAYER_REGEN_ENABLED")
    Check(container.shown and container._msufOocHidden == nil and container:GetAlpha() == 0,
        "newly protected OOC-hidden ClassPower container must restore to shown + alpha 0 OOC")
    combatFlag, lockdownFlag = true, true
    r.onEvent(r.eventFrame, "PLAYER_REGEN_DISABLED")
    Check(container.shown and container:GetAlpha() == 1,
        "protected ClassPower container failed to wake cleanly under lockdown")
    -- Hidden OOC container becomes protected right before combat lockdown: flags wait for CP_FlushPendingContainerVisibility.
    container.IsProtected = nil
    combatFlag, lockdownFlag = false, false
    r.onEvent(r.eventFrame, "PLAYER_REGEN_ENABLED")
    Check(not container.shown and container._msufOocHidden == true,
        "ClassPower container did not re-hide OOC before lockdown flush test")
    container.IsProtected = function() return true end
    combatFlag, lockdownFlag = true, true
    r.onEvent(r.eventFrame, "PLAYER_REGEN_DISABLED")
    Check(CP.containerVisibilityPending == true and CP._oocContainerHidden == true and container._msufOocHidden == true,
        "blocked Show under lockdown must keep _oocContainerHidden/_msufOocHidden pending")
    combatFlag, lockdownFlag = false, false
    r.onEvent(r.eventFrame, "PLAYER_REGEN_ENABLED")
    Check(CP.containerVisibilityPending == nil and container.shown and container._msufOocHidden == nil and container:GetAlpha() == 0,
        "CP_FlushPendingContainerVisibility did not restore container and clear OOC flags after combat")
    container.IsProtected = nil
    combatFlag, lockdownFlag = false, false

    -- Detached Power MSUF.ResourceVisibility host (kind == "power"): unprotected hides OOC,
    -- protected stays alpha 0 OOC and wakes even under lockdown.
    local V = assert(ns.ResourceVisibility, "missing ResourceVisibility")
    local owner = r.env:CreateFrame("Frame", nil, UIParent)
    local host = r.env:CreateFrame("Frame", nil, owner)
    host.shown = true
    V.Bind(host, owner, { playerPowerHideOOC = true }, "playerPower", "power")
    Check(not host.shown and host:GetAlpha() == 1, "unprotected power host must truly hide OOC")
    local visEventFrame
    for i = #r.env.frames, 1, -1 do
        local f = r.env.frames[i]
        if f.scripts and f.scripts.OnEvent and f ~= r.eventFrame and f.events and f.events.PLAYER_REGEN_DISABLED then
            visEventFrame = f
            break
        end
    end
    Check(visEventFrame ~= nil, "missing ResourceVisibility event frame")
    if visEventFrame then
        combatFlag = true
        visEventFrame.scripts.OnEvent(visEventFrame, "PLAYER_REGEN_DISABLED")
        Check(host.shown and host:GetAlpha() == 1, "unprotected power host did not wake on combat start")
        combatFlag = false
        visEventFrame.scripts.OnEvent(visEventFrame, "PLAYER_REGEN_ENABLED")
        Check(not host.shown and host:GetAlpha() == 1, "unprotected power host did not re-hide OOC")
        -- Hidden OOC power host becomes protected OOC: next OOC paint restores shown + alpha 0.
        host.IsProtected = function() return true end
        visEventFrame.scripts.OnEvent(visEventFrame, "PLAYER_REGEN_ENABLED")
        Check(host.shown and host:GetAlpha() == 0,
            "newly protected OOC-hidden power host must restore to shown + alpha 0 OOC")
        combatFlag, lockdownFlag = true, true
        visEventFrame.scripts.OnEvent(visEventFrame, "PLAYER_REGEN_DISABLED")
        Check(host.shown and host:GetAlpha() == 1,
            "newly protected power host failed to wake cleanly under lockdown")
        host.IsProtected = nil
        combatFlag, lockdownFlag = false, false
        V.Unbind(host)
        Check(host.shown and host:GetAlpha() == 1, "Unbind did not restore hidden power host")

        local protHost = r.env:CreateFrame("Frame", nil, owner)
        protHost.shown = true
        protHost.IsProtected = function() return true end
        V.Bind(protHost, owner, { playerPowerHideOOC = true }, "playerPower", "power")
        Check(protHost.shown and protHost:GetAlpha() == 0, "protected power host must stay shown at alpha 0 OOC")
        combatFlag, lockdownFlag = true, true
        visEventFrame.scripts.OnEvent(visEventFrame, "PLAYER_REGEN_DISABLED")
        Check(protHost.shown and protHost:GetAlpha() == 1, "protected power host failed to wake under lockdown")
        combatFlag, lockdownFlag = false, false
        V.Unbind(protHost)
    end
end

if #failures > 0 then
    error("classpower_balance_aura_budget_smoke:\n  " .. table.concat(failures, "\n  "), 0)
end
print(("classpower_balance_aura_budget_smoke: ok (aura queries per UNIT_AURA: full %d/%d, empty %d/%d)")
    :format(measured[1], measured[3], measured[2], measured[4]))
