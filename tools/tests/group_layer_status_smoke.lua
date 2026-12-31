-- Real group compiler, status painter and event dispatch on every supported client.
local root, flavor = assert(arg[1]), arg[2] or "Forever"
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local secret = Secrets.New("number")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local reasons, offline, npc = {}, {}, {}
local inside, phaseReads, observedUnit = false, 0, nil
local afk = false
local pulseTime, timing = 100, false
local h = Harness.New(root, flavor, { beforeBoot = function(world)
    local env = world.env
    env.GetTimePreciseSec = function()
        if timing then pulseTime = pulseTime + 1 / 1024 end
        return pulseTime
    end
    env.type, env.issecretvalue = type, issecretvalue
    env.Enum = setmetatable({ PhaseReason = { Sharding = 1, Phasing = 2 } }, { __index = env.Enum })
    env.IsInInstance = function() return inside, inside and "party" or "none" end
    env.UnitPhaseReason = function(unit)
        if unit == observedUnit and debug.getinfo(2, "S").source:find("MSUF_UF_Status_GroupRuntime.lua", 1, true) then
            phaseReads = phaseReads + 1
        end
        return reasons[unit]
    end
    env.UnitIsConnected = function(unit) return not offline[unit] end
    env.UnitIsPlayer = function(unit) return not npc[unit] end
    env.UnitIsAFK = function(unit) return afk and unit == observedUnit end
end })
local GF, forever = h.GF, flavor == "Forever"
if flavor == "Mainline" then
    local menu = dofile(root .. "/tools/tests/menu_core_world.lua")
    local token = { player = "P", focus = "A", target = "B", focustarget = "B", targettarget = "X" }
    local away, awayE, scans = false, false, 0
    local maskedGUID, maskedAFK
    local function FromLedger()
        return debug.getinfo(3, "S").source:find("MSUF_UF_Elements_StatusAFKTimer.lua", 1, true)
    end
    local w = Harness.New(root, flavor, { beforeBoot = function(host)
        menu.InstallNativeUnitInputs(host.world)
        menu.InstallEmptyAuraContainer(host.world)
        local env = host.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitExists = function(unit)
            if unit == "raid40" and FromLedger() then
                scans = scans + 1
            end
            return token[unit] ~= nil
        end
        env.UnitIsUnit = function(a, b) return token[a] ~= nil and token[a] == token[b] end
        env.UnitGUID = function(unit)
            if maskedGUID and unit == "focustarget" and FromLedger() then maskedGUID = maskedGUID + 1 end
            return token[unit] and "Player-1-0000000" .. token[unit]
        end
        env.UnitName = function(unit) return token[unit], nil end
        env.UnitIsAFK = function(unit)
            if maskedAFK and unit == "focustarget" and FromLedger() then maskedAFK = maskedAFK + 1 end
            return (away and token[unit] == "B") or (awayE and token[unit] == "E")
        end
        env.UnitIsConnected, env.UnitIsPlayer, env.UnitIsVisible = env.UnitExists, env.UnitExists, env.UnitExists
        env.UnitIsDeadOrGhost = function() return false end
        env.UnitIsDead, env.UnitIsGhost, env.UnitIsDND = env.UnitIsDeadOrGhost, env.UnitIsDeadOrGhost, env.UnitIsDeadOrGhost
        env.IsInInstance = function() return false, "none" end
        local dispatch = host.Event
        function host:Event(event, ...)
            if event == "PLAYER_LOGIN" then
                local db = self.UF.Config.GetDB()
                for _, conf in ipairs({ db.focustarget, db.targettarget }) do
                    conf.enabled, conf.statusAFKTimerEnabled, conf.statusDeadTextEnabled = true, true, true
                end
                self.UF.Config.Refresh()
            end
            return dispatch(self, event, ...)
        end
    end })
    local function Settle()
        for _ = 1, 4 do
            w:RunTimers()
            local scheduler = w.core.Scheduler.frame
            local update = scheduler and scheduler:GetScript("OnUpdate")
            if update then update(scheduler, 1 / 60) end
        end
    end
    local dependent, ledger = assert(w.UF.frames.focustarget), w.core.UFAFKTimer
    -- The shared client leaves RegisterUnitWatch inert.
    local second = assert(w.UF.frames.targettarget)
    local function UnitWatch(frame, shown)
        if frame:IsShown() ~= shown then
            frame:SetShown(shown)
            frame:GetScript(shown and "OnShow" or "OnHide")(frame)
        end
        assert(frame._msufCoreVisible == shown, "unit watch did not update Core visibility")
    end
    UnitWatch(dependent, true)
    UnitWatch(second, true)
    w:Event("PLAYER_ENTERING_WORLD")
    w:Event("PLAYER_FOCUS_CHANGED")
    w:Event("PLAYER_TARGET_CHANGED")
    w:Event("UNIT_TARGET", "focus")
    Settle()
    assert(dependent:IsShown() and dependent._msufCoreVisible and dependent._msufDependentEventAlias == "target")
    away = true
    w:Event("PLAYER_FLAGS_CHANGED", "target")
    Settle()
    local text = assert(dependent.statusAFKTimerText)
    assert(text:IsShown() and text:GetText() == "<1m")
    local function ActiveTicker()
        for _, ticker in ipairs(w.widgets.tickers) do
            if not ticker.cancelled and ticker.delay == 10 and
                debug.getinfo(ticker.callback, "S").source:find("MSUF_UF_Elements_StatusAFKTimer.lua", 1, true) then
                return ticker
            end
        end
    end
    local function Tick(seconds, expected, region)
        region = region or text
        w.widgets:AdvanceTime(seconds)
        local ticker = assert(ActiveTicker(), "no active AFK ticker")
        ticker.callback()
        Settle()
        assert(region:IsShown() and region:GetText() == expected, "wrong visible AFK duration")
    end
    Tick(70, "1m")
    token.focus = "D"
    w:Event("PLAYER_FOCUS_CHANGED")
    Settle()
    assert(ledger.ResolveText("focustarget") == "1m", "direct target failed to preserve the stamp")
    token.target = "C"
    w:Event("PLAYER_TARGET_CHANGED")
    Settle()
    assert(dependent:IsShown() and w.env.UnitIsAFK("focustarget"))
    assert(ledger.ResolveText("focustarget") == "1m", "losing the target alias erased the focus target's AFK start")
    Tick(60, "2m")
    token.focustarget = "E"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    assert(not text:IsShown(), "the replacement focus target kept the timer")
    token.focustarget = "B"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    assert(not ledger.ResolveText("focustarget") and not text:IsShown(),
        "the last dependent lost B but the old AFK start returned")
    local function FreshStart()
        away, token.target = false, "B"
        w:Event("PLAYER_TARGET_CHANGED")
        Settle()
        away = true
        w:Event("PLAYER_FLAGS_CHANGED", "target")
        Settle()
        token.target = "C"
        w:Event("PLAYER_TARGET_CHANGED")
        Settle()
        assert(ledger.ResolveText("focustarget") == "<1m" and text:IsShown(), "fresh AFK start missing")
    end
    FreshStart()
    token.focus, token.focustarget = "A", nil
    w:Event("PLAYER_FOCUS_CHANGED")
    token.target = "B"
    w:Event("PLAYER_TARGET_CHANGED")
    assert(not ledger.ResolveText("target"), "a returning player kept an unobserved AFK start")
    token.focus, token.focustarget = "D", "B"
    w:Event("PLAYER_FOCUS_CHANGED")
    Settle()
    FreshStart()
    w:SetRaid(40)
    for i = 1, 40 do token["raid" .. i] = i == 1 and "P" or "R" .. i end
    local function Health(value)
        w.core.UFStatusRuntime.UpdateStatusText(dependent, dependent.MSUFSpec.status, "UNIT_HEALTH", value)
    end
    maskedGUID, maskedAFK = 0, 0
    for _ = 1, 3 do Health(0) end
    assert(maskedGUID <= 3 and maskedAFK <= 3, "repeated masks reread identity or flags")
    maskedGUID, maskedAFK = nil, nil
    assert(dependent._msufStatusTextValue == "DEAD" and not text:IsShown(), "DEAD did not mask the AFK timer")
    Health(100)
    assert(text:IsShown() and text:GetText() == "<1m", "unmasking the same B lost its start")
    Health(0)
    assert(scans == 0, "masking an unchanged player rescanned the raid")
    token.focustarget = "E"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    token.focustarget = "B"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    assert(not ledger.ResolveText("focustarget") and not text:IsShown(), "already hidden timer revived a stale AFK start")
    assert(scans == 1, "losing the masked player must prune once")
    local function RapidReturn(mask)
        FreshStart()
        if mask then Health(0) end
        scans, token.focustarget = 0, "E"
        w:Event("UNIT_TARGET", "focus")
        token.focustarget = "B"
        w:Event("UNIT_TARGET", "focus")
        Settle()
        if mask then Health(100) end
        assert(not ledger.ResolveText("focustarget") and not text:IsShown(), "two queued edges revived B's AFK start")
        assert(scans == 1, "rapid replacement must prune once")
    end
    RapidReturn(false)
    RapidReturn(true)
    FreshStart()
    scans, token.focustarget = 0, "E"
    w:Event("UNIT_TARGET", "focus")
    token.target = "B"
    w:Event("PLAYER_TARGET_CHANGED")
    Settle()
    assert(scans == 1 and not ledger.ResolveText("target"), "a direct reacquisition revived a lost start")
    token.focustarget = "B"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    FreshStart()
    token.targettarget = "B"
    w:Event("UNIT_TARGET", "target")
    Settle()
    assert(second.statusAFKTimerText:IsShown())
    scans, token.focustarget = 0, "E"
    w:Event("UNIT_TARGET", "focus")
    token.focustarget = "B"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    assert(scans == 0 and ledger.ResolveText("targettarget") == "<1m", "rapid handoff lost B or scanned the raid")
    FreshStart()
    scans, token.focustarget = 0, "E"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    assert(scans == 0 and ledger.ResolveText("targettarget") == "<1m", "dependent handoff lost B or scanned the raid")
    local function FocusHandoff(focus, unitFirst)
        token.focustarget = "B"
        w:Event("UNIT_TARGET", "focus")
        Settle()
        FreshStart()
        scans, token.focus, token.focustarget = 0, focus, "E"
        if unitFirst then
            w:Event("UNIT_TARGET", "focus")
            assert(scans == 0, "a proven handoff swept the raid before the focus event")
        end
        w:Event("PLAYER_FOCUS_CHANGED")
        if not unitFirst then w:Event("UNIT_TARGET", "focus") end
        Settle()
        assert(scans == 1, "paired target and focus events must sweep the raid once")
        assert(ledger.ResolveText("targettarget") == "<1m" and second.statusAFKTimerText:IsShown(),
            "a focus change lost B on the unchanged target of target")
    end
    FocusHandoff("A", true)
    FocusHandoff("D", false)
    local function ReleaseHandoff(mode)
        token.focustarget = "B"
        w:Event("UNIT_TARGET", "focus")
        Settle()
        FreshStart()
        if mode == "masked" then Health(0) end
        scans = 0
        if mode == "disable" then
            w.UF.elements.StatusIndicators.Disable(dependent)
        else
            token.focustarget = nil
            UnitWatch(dependent, false)
            w:Event("UNIT_TARGET", "focus")
            Settle()
        end
        assert(scans == 0 and ledger.ResolveText("targettarget") == "<1m" and second.statusAFKTimerText:IsShown(),
            mode .. " failed to transfer directly to the other dependent")
        if mode == "disable" then
            w.UF.elements.StatusIndicators.Apply(dependent, dependent.MSUFSpec)
        else
            token.focustarget = "B"
            UnitWatch(dependent, true)
        end
        Settle()
    end
    ReleaseHandoff("hide")
    ReleaseHandoff("masked")
    ReleaseHandoff("disable")
    for _, unitFirst in ipairs({ true, false }) do
        token.targettarget = "B"
        w:Event("UNIT_TARGET", "target")
        Settle()
        FreshStart()
        token.focustarget = "X"
        w:Event("UNIT_TARGET", "focus")
        Settle()
        token.focustarget = "B"
        w:Event("UNIT_TARGET", "focus")
        Settle()
        scans, token.target, token.targettarget = 0, "A", "E"
        if unitFirst then
            w:Event("UNIT_TARGET", "target")
            assert(scans == 0, "the focus target could take over B without a raid sweep")
        end
        w:Event("PLAYER_TARGET_CHANGED")
        if not unitFirst then w:Event("UNIT_TARGET", "target") end
        Settle()
        assert(scans == 1 and ledger.ResolveText("focustarget") == "<1m" and text:IsShown(),
            "a target change lost B on the focus target or repeated the scan")
    end
    token.targettarget = "X"
    w:Event("UNIT_TARGET", "target")
    Settle()
    FreshStart()
    scans, token.focustarget = 0, nil
    UnitWatch(dependent, false)
    assert(scans == 1 and not ActiveTicker(), "a sole hidden owner did not release its start and ticker")
    token.focustarget = "B"
    UnitWatch(dependent, true)
    Settle()
    assert(not ledger.ResolveText("focustarget") and not text:IsShown(), "an unobserved start survived a hide")
    local function DirectHandoff(parent, unitFirst, hide)
        token.focus, token.focustarget, token.targettarget = "A", "B", "X"
        w:Event("PLAYER_FOCUS_CHANGED")
        w:Event("UNIT_TARGET", "target")
        Settle()
        FreshStart()
        local changed, region = "PLAYER_FOCUS_CHANGED", text
        if parent == "target" then
            token.focustarget, token.targettarget = "X", "B"
            w:Event("UNIT_TARGET", "focus")
            w:Event("UNIT_TARGET", "target")
            Settle()
            changed, region = "PLAYER_TARGET_CHANGED", second.statusAFKTimerText
        end
        Tick(70, "1m", region)
        local child = parent .. "target"
        local frame = w.UF.frames[child]
        scans, token[parent], token[child] = 0, "B", "E"
        if hide then token[child] = nil end
        if hide == "early" then
            UnitWatch(frame, false)
            assert(scans == 0, child .. " hide swept the raid before the direct event")
        end
        if unitFirst then
            w:Event("UNIT_TARGET", parent)
            assert(scans == 0, parent .. " takeover swept the raid before the direct event")
        end
        w:Event(changed)
        if not unitFirst then w:Event("UNIT_TARGET", parent) end
        if hide == "late" then UnitWatch(frame, false) end
        Settle()
        assert(scans == 1, parent .. " takeover must sweep the raid once")
        assert(ledger.ResolveText(parent) == "1m", parent .. " lost the elapsed time on takeover")
        if hide then
            assert(not frame:IsShown() and not ActiveTicker(), child .. " retained a ticker while hidden")
            token[child] = "E"
            UnitWatch(frame, true)
            Settle()
        end
        assert(not region:IsShown() and not ledger.ResolveText(child), child .. " kept B's time on E")
    end
    for _, parent in ipairs({ "focus", "target" }) do
        for _, unitFirst in ipairs({ true, false }) do
            DirectHandoff(parent, unitFirst)
            DirectHandoff(parent, unitFirst, "early")
            DirectHandoff(parent, unitFirst, "late")
        end
    end
    -- B and E each have their own start. Disable the first owner before its change to E paints.
    token.focustarget = "B"
    w:Event("UNIT_TARGET", "focus")
    Settle()
    token.target, token.targettarget = "E", "X"
    w:Event("PLAYER_TARGET_CHANGED")
    Settle()
    awayE = true
    w:Event("PLAYER_FLAGS_CHANGED", "target")
    Settle()
    token.target, token.targettarget = "C", "E"
    w:Event("PLAYER_TARGET_CHANGED")
    Settle()
    assert(text:IsShown() and second.statusAFKTimerText:IsShown())
    scans, token.focustarget = 0, "E"
    w:Event("UNIT_TARGET", "focus")
    assert(dependent:DisableElement("StatusIndicators", true))
    assert(dependent:DisableElement("StatusTextIndicator"))
    assert(scans == 1, "pending replacement and disable rescanned the raid")
    Settle()
    token.target = "B"
    w:Event("PLAYER_TARGET_CHANGED")
    Settle()
    assert(not ledger.ResolveText("target"), "pending replacement retained the departed B")
    Tick(70, "1m", second.statusAFKTimerText)
    scans = 0
    w.UF.elements.StatusIndicators.Disable(second)
    assert(scans == 1 and not ledger.ResolveText("targettarget"), "disabling the last observer must prune once")
    assert(#w.eventErrors == 0, w.eventErrors[1])
    assert(#w.violations == 0, w.violations[1])
end

local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Status_GroupRuntime.lua", { strict = true })
local function Configure(kind, enabled)
    local conf = GF.GetConf(kind)
    conf.enabled, conf.layerStatusText = true, enabled
    conf.layerStatusTextSize, conf.layerStatusTextAnchor = 12, "BOTTOM"
    conf.layerStatusTextX, conf.layerStatusTextY = 6, 3
    for _, key in ipairs({ "roleIcon", "leaderIcon", "assistIcon", "raidMarker", "readyCheckIcon", "summonIcon",
        "resurrectIcon", "pvpIcon", "phaseIcon", "statusText", "statusGhostText", "statusAFKText", "statusAFKTimerText",
        "statusDNDText", "statusConsumptionText", "levelText", "threatText", "showGroupNumber" }) do
        conf[key] = false
    end
    GF.InvalidateCompiledSpecs(kind)
    GF.RefreshHeaderLayout()
    return conf
end
local function Check(frame, expected)
    local text = frame.layerStatusText
    assert((text ~= nil and text:IsShown()) == (expected ~= nil), flavor .. ": wrong layer visibility for " .. tostring(expected))
    if expected then
        assert(text:GetText() == h.core.Translate(expected), "wrong layer text: " .. tostring(text:GetText()) .. " / " .. expected)
    end
end
Configure("party", false)
local priorStatus = GF.CompileSpec("party").status
assert(#priorStatus.groupRuntimeEvents == 0 and #priorStatus.groupRuntimeUnitlessEvents == 0, "empty fixture")
Configure("raid", true)
GF.CompileSpec("raid")
assert(#priorStatus.groupRuntimeEvents == 0 and #priorStatus.groupRuntimeUnitlessEvents == 0, "shared empty events mutated")
Configure("raid", false)
local disabledStatus = GF.CompileSpec("raid").status
assert(#disabledStatus.groupRuntimeEvents == 0 and #disabledStatus.groupRuntimeUnitlessEvents == 0, "disabled layer kept events")
if forever then
    -- Eating/drinking text alone appends UNIT_AURA to the unit list; the shared empty lists stay empty.
    GF.GetConf("raid").statusConsumptionText = true
    GF.InvalidateCompiledSpecs("raid")
    local consumption = GF.CompileSpec("raid").status
    assert(consumption.groupRuntimeEvents[1] == "UNIT_AURA" and #consumption.groupRuntimeUnitlessEvents == 0,
        "eating/drinking text compiled the wrong events")
    assert(#priorStatus.groupRuntimeEvents == 0 and #priorStatus.groupRuntimeUnitlessEvents == 0,
        "eating/drinking text mutated the shared empty events")
    Configure("raid", false)
end
for _, kind in ipairs({ "party", "raid" }) do
    Configure(kind, true)
    if kind == "party" then h:SetRoster({ "player", "party1", "party2" }) else h:SetRaid(2) end
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    local unit = kind == "party" and "party1" or "raid1"
    observedUnit = unit
    local frame = assert(GF.FrameForUnit(unit), "missing " .. unit)
    local function Apply(enabled)
        GF.GetConf(kind).layerStatusText = enabled
        GF.InvalidateCompiledSpecs(kind)
        assert(GF.ApplyButton(frame, kind, "MSUF_GF_LAYER_TEST"))
    end
    reasons[unit] = 1
    Apply(true)
    if not forever then
        Check(frame, nil)
        assert(frame.MSUFSpec.status.layerStatus == nil, "Forever configuration leaked to " .. flavor)
    else
        Check(frame, "Different layer")
        assert(frame.MSUFSpec.status.layerStatus.size == 12, "font size did not compile")
        assert(frame.MSUFSpec.status.layerStatus.anchor == "BOTTOM", "anchor did not compile")
        reasons[unit] = 2
        h:Event("UNIT_CTR_OPTIONS", unit)
        Check(frame, "Different phase")
        reasons[unit] = nil
        h:Event("UNIT_PHASE", unit)
        Check(frame, nil)
        reasons[unit] = 1
        h:Event("UNIT_OTHER_PARTY_CHANGED", unit)
        Check(frame, "Different layer")
        local before = phaseReads
        for _ = 1, 10 do h:Event("UNIT_HEALTH", unit) end
        assert(phaseReads == before, "health updates resample layer status")
        inside = true
        h:Event("PLAYER_ENTERING_WORLD")
        h:RunTimers()
        Check(frame, nil)
        before = phaseReads
        h:Event("UNIT_PHASE", unit)
        assert(phaseReads == before, "instance samples phase for hidden text")
        inside = false
        h:Event("PLAYER_ENTERING_WORLD")
        h:RunTimers()
        Check(frame, "Different layer")
        reasons[unit] = secret
        h:Event("UNIT_PHASE", unit)
        Check(frame, nil)
        reasons[unit] = 1
        h:Event("SHARD_TRANSFER")
        Check(frame, "Different layer")
        offline[unit] = true
        h:Event("UNIT_CONNECTION", unit)
        Check(frame, nil)
        offline[unit] = nil
        h:Event("UNIT_CONNECTION", unit)
        Check(frame, "Different layer")
        h:EnterCombat()
        reasons[unit] = 2
        h:Event("UNIT_PHASE", unit)
        Check(frame, "Different phase")
        h:LeaveCombat()
        h:Event("PLAYER_LEAVING_WORLD")
        Check(frame, nil)
        h:Event("PLAYER_ENTERING_WORLD")
        h:RunTimers()
        Check(frame, "Different phase")
        h.core.UFStatusRuntime.PaintLayerStatus(frame, frame.MSUFSpec.status, true, false)
        Check(frame, "Different layer")
    end
    Apply(false)
    Check(frame, nil)
    local before = phaseReads
    h:Event("UNIT_PHASE", unit)
    h:Event("SHARD_TRANSFER")
    assert(phaseReads == before, "disabled layer status samples phase")
end
-- A color refresh lays the status regions out without a status event: the phase icon keeps the art the player chose.
do
    local conf = Configure("party", false)
    local own, pack = "Interface\\Icons\\INV_Misc_Orb_01", GF.GetStatusIconTexture("NEON_OUTLINE", "phase", 2)
    h:SetRoster({ "player", "party1" })
    h:Event("GROUP_ROSTER_UPDATE")
    conf.phaseIcon, reasons.party1 = true, 2
    for _, art in ipairs({ own, pack }) do
        conf.phaseIconCustomIcon, conf.phaseIconStyle = art == own and own or "", art == pack and "NEON_OUTLINE" or "DEFAULT"
        GF.InvalidateCompiledSpecs("party")
        GF.RefreshVisuals("party", GF.DIRTY_ALL)
        h:RunTimers()
        h:Event("UNIT_PHASE", "party1")
        local icon = assert(GF.FrameForUnit("party1")).phaseIcon
        assert(icon:IsShown() and icon:GetTexture() == art, flavor .. ": the phase event painted " .. tostring(icon:GetTexture()))
        GF.RefreshColors("party")
        h:RunTimers()
        assert(icon:IsShown() and icon:GetTexture() == art, flavor .. ": a color refresh painted " .. tostring(icon:GetTexture()))
    end
    reasons.party1 = nil
end
-- World-entry still refreshes every existing status while layout is deferred.
Configure("party", false)
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
observedUnit = "party1"
local frame = assert(GF.FrameForUnit(observedUnit))
GF.GetConf("party").statusAFKText = true
GF.InvalidateCompiledSpecs("party")
assert(GF.ApplyButton(frame, "party", "MSUF_GF_LAYER_LIFECYCLE_TEST"))
assert(not frame.statusIndicatorText:IsShown(), "AFK fixture starts clear")
h:EnterCombat()
afk = true
h:Event("PLAYER_ENTERING_WORLD")
h:RunTimers()
assert(frame.statusIndicatorText:IsShown(), "world entry lost the existing AFK refresh")
assert(frame.statusIndicatorText:GetText() == h.core.Translate("AFK"), "world entry has stale AFK text")
h:LeaveCombat()
if forever then
    GF.GetConf("party").layerStatusText = true
    GF.InvalidateCompiledSpecs("party")
    local parent = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    parent:SetSize(500, 400)
    local owner = GF.NewPreviewScene(parent)
    local group = owner:Group("party", 4)
    owner:Activate()
    h:RunDeferred()
    local sample = group:Frames()[4]
    Check(sample, "Different layer")
    group:SetLayerFilter({ status = false }, nil)
    Check(sample, nil)
    group:SetLayerFilter({}, nil)
    Check(sample, "Different layer")
    group:SetSample({ name = "Selected", class = "MAGE",
        statusRegions = { { field = "layerStatusText", shown = false, text = "Different layer" } } })
    Check(sample, nil)
    group:SetSample(nil)
    Check(sample, "Different layer")
    owner:Release()
end
local violations = stop()

-- Each successful /msufgp on starts a fresh window, including after route restoration.
do
    local pulse = assert(h.env.SlashCmdList.MSUFGROUPPULSE)
    local route = assert(frame.UNIT_HEALTH)
    local function Dump(at)
        pulseTime = at
        local prints = h.world.prints
        local first = #prints + 1
        pulse("dump")
        return table.concat(prints, "\n", first)
    end
    local function Empty(at)
        local out = Dump(at)
        assert(out:find("1.0s window, event routes total 0.00ms (0.000ms/s), 0 dispatches", 1, true)
            and not out:find("UNIT_HEALTH") and not out:find("inside routes:"), "stale GroupPulse window: " .. out)
    end
    pulse("on")
    Empty(101)
    timing = true
    frame:GetScript("OnEvent")(frame, "UNIT_HEALTH", "party1")
    timing = false
    local first = Dump(110)
    assert(first:find("10.0s window", 1, true) and first:find("1 dispatches", 1, true)
        and first:match("UNIT_HEALTH%s+[%d%.]+ms%s+1 calls") and not first:find("total 0.00ms", 1, true))
    pulse("off")
    assert(frame.UNIT_HEALTH == route and Dump(111):find("UNIT_HEALTH"), "off lost the last sample or route")
    pulseTime = 200
    pulse("on")
    Empty(201)
    frame:GetScript("OnEvent")(frame, "UNIT_HEALTH", "party1")
    local fresh = Dump(202)
    assert(fresh:find("total 0.00ms (0.000ms/s), 1 dispatches", 1, true) and fresh:find("UNIT_HEALTH"),
        "cached route lost a call or retained old time")
    pulse("reset")
    Empty(203)
    frame:GetScript("OnEvent")(frame, "UNIT_HEALTH", "party1")
    pulse("on")
    Empty(204)
    pulse("off")
    assert(frame.UNIT_HEALTH == route)
end
assert(#violations == 0, table.concat(violations, "\n"))
assert(#h.violations == 0, "protected write: " .. tostring(h.violations[1]))
print("group_layer_status_smoke: PASS (" .. flavor .. ": party/raid, events, instance, secrets, combat, disabled)")
