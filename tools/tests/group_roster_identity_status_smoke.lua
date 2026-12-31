-- group_roster_identity_status_smoke.lua <root> <flavor> [raid|mythicraid]
-- Actual header attribute hooks, compiler and painters; no UNIT_NAME_UPDATE is
-- synthesized for a roster-only occupant change. The secure click unit and the
-- name/class-color sinks must agree after Blizzard rewrites the same raid token.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local kind = arg[3] or "raid"
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local secretGUID = Secrets.New("string")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local members = { raid1 = { "Mage", "MAGE" }, raid2 = { "Warrior", "WARRIOR" } }
local colors = { MAGE = { r = .1, g = .6, b = 1 }, WARRIOR = { r = .8, g = .5, b = .2 } }
local guidReads, nameReads = 0, 0
local rosterGuidReads, elementGuidReads = 0, 0
local secret = false
local helpfulAuras, consumptionReads = {}, 0
local auraAccessRestricted = false
local coverageAuras, hiddenCoverageUnit, coverageInstanceReads = {}, nil, 0
local coverageReads = 0
local blockedCoverageInstance
local rejectCombatConsumption = false
local EMPTY_AURAS = {}
-- members[unit][3] == false marks that occupant offline; transientOffline models
-- UnitIsConnected answering false for every token while the roster is in flux.
local transientOffline = false
-- "target" and "focus" name a member of the group here.
local watched = {}
local instanceType, runtimeZoneReads = "raid", 0
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    h.env.type, h.env.issecretvalue = type, issecretvalue
    h.env.GetNumClasses = function() return 13 end
    h.env.C_Secrets = setmetatable({
        ShouldAurasBeSecret = function() return auraAccessRestricted end,
        GetSpellAuraSecrecy = function(id) return id == 1459 and 0 or 1 end,
    }, { __index = h.env.C_Secrets })
    local enum = h.env.Enum
    h.env.Enum = setmetatable({ SecrecyLevel = { NeverSecret = 0 }, AddOnRestrictionType = { Combat = 1 },
        AddOnRestrictionState = { Inactive = 0, Active = 1 } }, { __index = enum })
    h.env.C_RestrictedActions = { IsAddOnRestrictionActive = function() return auraAccessRestricted end }
    h.env.UnitIsVisible = function(unit) return unit ~= hiddenCoverageUnit end
    h.env.C_UnitAuras.GetUnitAuraBySpellID = function(unit, id)
        assert(auraAccessRestricted and id == 1459, "unexpected single-spell aura lookup")
        return helpfulAuras[unit] and helpfulAuras[unit][1]
    end
    h.env.C_Secrets.ShouldUnitAuraInstanceBeSecret = function(_, id) return id == blockedCoverageInstance end
    h.env.C_UnitAuras.GetAuraDataByAuraInstanceID = function(unit, id)
        assert(not auraAccessRestricted, "instance lookup during restricted aura access")
        assert(unit ~= hiddenCoverageUnit, "instance lookup for unavailable unit")
        assert(id ~= blockedCoverageInstance, "instance lookup for restricted aura")
        coverageInstanceReads = coverageInstanceReads + 1
        for _, aura in ipairs(coverageAuras[unit] or EMPTY_AURAS) do
            if aura.auraInstanceID == id then return aura end
        end
    end
    h.env.C_UnitAuras.GetUnitAuras = function(unit, filter)
        local source = debug.getinfo(2, "S").source
        assert(not auraAccessRestricted, "GetUnitAuras blocked while aura access is restricted")
        if source:find("MSUF_UF_Status_Indicators.lua", 1, true) then
            assert(not (rejectCombatConsumption and h.env.InCombatLockdown()), "combat blocked consumption aura access")
            assert(filter == "HELPFUL", "unexpected consumption aura filter")
            consumptionReads = consumptionReads + 1
            return helpfulAuras[unit] or EMPTY_AURAS
        end
        coverageReads = coverageReads + 1
        return coverageAuras[unit] or EMPTY_AURAS
    end
    h.env.IsInInstance = function()
        local caller = debug.getinfo(2, "S")
        if caller and caller.source:find("MSUF_UF_Group_Runtime.lua", 1, true) then
            runtimeZoneReads = runtimeZoneReads + 1
        end
        return instanceType ~= "none", instanceType
    end
    h.env.GetRaidDifficultyID = function() return kind == "mythicraid" and 16 or 14 end
    h.env.UnitName = function(unit)
        nameReads = nameReads + 1
        return members[unit] and members[unit][1] or "Player"
    end
    h.env.UnitGUID = function(unit)
        guidReads = guidReads + 1
        -- Classify by the nearest group caller; shared helpers sit in between.
        for level = 2, 4 do
            local info = debug.getinfo(level, "S")
            local source = info and info.source or ""
            if source:find("MSUF_UF_Group_Runtime.lua", 1, true) or source:find("MSUF_UF_Group_Adapter.lua", 1, true) then
                rosterGuidReads = rosterGuidReads + 1
                break
            elseif source:find("MSUF_UF_Group_RangeFade.lua", 1, true) or source:find("MSUF_UF_Group_Visuals.lua", 1, true) then
                -- The identity reseed of the range self-check and the target/focus
                -- indicator bucket, the same reads every token change makes.
                elementGuidReads = elementGuidReads + 1
                break
            end
        end
        if secret then return secretGUID end
        unit = watched[unit] or unit
        return "Player-" .. (members[unit] and members[unit][1] or unit)
    end
    h.env.UnitClass = function(unit)
        local class = members[unit] and members[unit][2] or "WARRIOR"
        return class, class, 1
    end
    h.env.UnitIsPlayer = function() return true end
    h.env.UnitIsConnected = function(unit)
        local member = members[watched[unit] or unit]
        return member ~= nil and member[3] ~= false and not transientOffline
    end
    h.env.UnitIsUnit = function(unit, other) return (watched[unit] or unit) == (watched[other] or other) end
    h.env.RAID_CLASS_COLORS = colors
    h.env.GetRaidRosterInfo = function(index)
        local member = members[h.units[index]]
        if member then return member[1], 0, index, 90, member[2], member[2], nil, true end
    end
end })
local GF = h.GF
GF.EnsureDB()
local conf = GF.GetConf(kind)
conf.enabled, conf.showName, conf.gfBarMode = true, true, "class"
conf.preserveRaidGroups = false
for _, key in ipairs({ "healthFadeEnabled", "targetIndicator", "focusIndicator", "deadBgEnabled", "debuffStripeEnabled", "nameBarEnabled" }) do
    conf[key] = false
end
h.env.MSUF_DB.general.barBgColorMode = "class"
GF.InvalidateCompiledSpecs(kind)
GF.RefreshHeaderLayout()
h:SetRaid(2)
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local children = h:Children(GF.headers.raid)
assert(#children == 2, "two real raid children required")
assert(children[1]._msufGFKind == kind, "wrong raid scope")
assert(children[1].MSUFSpec.health.backgroundColorMode == "class", "class background fixture not active")
local function Check(label)
    local failures = {}
    for _, frame in ipairs(children) do
        local unit = frame:GetAttribute("unit")
        local member = assert(members[unit])
        local color = colors[member[2]]
        local r, g, b = frame.hpBar:GetStatusBarColor()
        local br, bg, bb = frame.bg:GetVertexColor()
        if frame.nameText:GetText() ~= member[1] then failures[#failures + 1] = unit .. " stale name" end
        if r ~= color.r or g ~= color.g or b ~= color.b then failures[#failures + 1] = unit .. " stale class color" end
        if br ~= color.r or bg ~= color.g or bb ~= color.b then failures[#failures + 1] = unit .. " stale background class color" end
        assert(frame.MSUFUnitKey == unit and GF.FrameForUnit(unit) == frame, "secure/visual/index unit mismatch")
    end
    assert(#failures == 0, label .. ": " .. table.concat(failures, ", "))
    assert(#h.violations == 0, "protected write: " .. tostring(h.violations[1]))
    assert(#h.callMethodErrors == 0, "child initialization error")
end
local function Roster()
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
end
local function Swap()
    members.raid1, members.raid2 = members.raid2, members.raid1
end
Check("initial")

if flavor == "Forever" and kind == "raid" then
    local spellAPI = h.env.C_Spell
    h.env.C_Spell = setmetatable({ GetSpellTexture = function() return nil end }, { __index = spellAPI })
    local preview = h.env.CreateFrame("Frame")
    local previewCoverage = { buffCoverageEnabled = true }
    for _, buff in ipairs(GF.BUFF_COVERAGE_BUFFS) do previewCoverage[buff.setting] = true end
    GF.RenderBuffCoveragePreview(preview, previewCoverage, 1)
    local icons = assert(preview._msufBuffCoverage).icons
    for slot, texture in ipairs({ 136078, 136104, 135932, 135906, 135987, 135898 }) do
        assert(icons[slot]:GetTexture() == texture, "missing buff coverage artwork at slot " .. slot)
    end
    local policy = GF.BlessingPriorities
    for family, texture in ipairs({ 135906, 135970, 135995 }) do
        assert(policy.Texture(family) == texture, "missing artwork for blessing priority " .. family)
    end
    -- The client has no Salvation, Light or Sanctuary: nobody may be asked for one, by default or by an old saved choice.
    conf.buffCoverageEnabled, conf.buffCoverageBlessingPriorities, conf.buffCoverageBlessingTank1 = true, true, 6
    policy.Sync()
    policy.RefreshKnown()
    assert(policy.Desired(conf, "HEALER") == 2, "the healer's first choice is no longer Wisdom")
    assert(policy.Desired(conf, "DAMAGER") == nil and policy.Desired(conf, "TANK") == nil, "a blessing the client no longer has is asked for")
    conf.buffCoverageEnabled, conf.buffCoverageBlessingPriorities, conf.buffCoverageBlessingTank1 = nil, nil, nil
    policy.Sync()
    h.env.C_Spell = spellAPI
    local mage = assert(GF.FrameForUnit("raid1"))
    conf.buffCoverageEnabled, conf.buffCoverageCombat, conf.buffCoverageIntellect = true, true, true
    for _, buff in ipairs(GF.BUFF_COVERAGE_BUFFS) do
        conf[buff.setting] = buff.key == "Intellect"
    end
    GF.RefreshBuffCoverage()
    h:RunTimers()
    local holder = assert(mage._msufBuffCoverage, "missing Intellect did not get a coverage icon")
    assert(holder:IsShown(), "missing Intellect was hidden")
    auraAccessRestricted = true
    h:EnterCombat()
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
    helpfulAuras.raid1 = { { spellId = 1459 } }
    h:Event("UNIT_AURA", "raid1", { isFullUpdate = true })
    h:RunTimers()
    assert(not holder:IsShown(), "readable Intellect gain in combat did not clear the reminder")
    helpfulAuras.raid1 = nil
    auraAccessRestricted = false
    h:LeaveCombat()
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    h:RunTimers()
    assert(holder:IsShown(), "unrestricted rescan did not restore the missing Intellect reminder")
    conf.buffCoverageEnabled = false
    GF.RefreshBuffCoverage()
    h:RunTimers()

    local oldPriest, oldRogue = members.raid1, members.raid2
    local oldPriestColor, oldRogueColor = colors.PRIEST, colors.ROGUE
    colors.PRIEST, colors.ROGUE = colors.MAGE, colors.WARRIOR
    members.raid1, members.raid2 = { "Priest", "PRIEST" }, { "Rogue", "ROGUE" }
    conf.buffCoverageEnabled = true
    conf.buffCoverageCombat = false
    conf.buffCoverageIntellect = false
    conf.buffCoverageStamina = true
    Roster()
    local rogue = assert(GF.FrameForUnit("raid2"))
    local reminders = assert(rogue._msufBuffCoverage, "missing Fortitude did not get a reminder")
    assert(reminders:IsShown(), "missing Fortitude reminder is hidden")
    local fortitude = { spellId = 1244, auraInstanceID = 9144, isHelpful = true }
    local coverageSource = root .. "/MidnightSimpleUnitFrames/Game/Forever/GroupFrames/MSUF_GroupFrames_BuffCoverage.lua"
    local stopWatch = Secrets.Watch(coverageSource, { strict = true })
    blockedCoverageInstance = 9144
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { 9144 } })
    assert(reminders:IsShown(), "restricted instance changed the reminder")
    blockedCoverageInstance = nil
    hiddenCoverageUnit = "raid2"
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { 9144 } })
    h:Event("PARTY_MEMBER_DISABLE", "raid2")
    h:RunTimers()
    assert(not reminders:IsShown(), "unavailable member kept a stale Fortitude reminder")
    coverageAuras.raid2 = { fortitude }
    hiddenCoverageUnit = nil
    h:Event("PARTY_MEMBER_ENABLE", "raid2")
    h:RunTimers()
    assert(not reminders:IsShown(), "returning member is already buffed")
    coverageAuras.raid2 = nil
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, removedAuraInstanceIDs = { 9144 } })
    h:RunTimers()
    assert(reminders:IsShown(), "removal after a presence change did not show the reminder")

    h:SetRaid(1)
    Roster()
    coverageAuras.raid2 = { fortitude }
    h:SetRaid(2)
    Roster()
    rogue = assert(GF.FrameForUnit("raid2"))
    reminders = rogue._msufBuffCoverage
    assert(not reminders or not reminders:IsShown(), "reused roster token kept the old missing Fortitude result")

    coverageAuras.raid2 = nil
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = true })
    h:RunTimers()
    reminders = assert(rogue._msufBuffCoverage)
    assert(reminders:IsShown(), "missing Fortitude reminder did not return")
    coverageAuras.raid2 = { { spellId = 1244, auraInstanceID = 9145, isHelpful = false } }
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { 9145 } })
    h:RunTimers()
    assert(reminders:IsShown(), "harmful update was mistaken for helpful Fortitude")
    local previousLookups = coverageInstanceReads
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { 9145 } })
    h:RunTimers()
    assert(coverageInstanceReads == previousLookups, "known unrelated aura was queried again")
    coverageAuras.raid2 = { fortitude }
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { 9144 } })
    h:RunTimers()
    assert(not reminders:IsShown(), "refresh of an untracked Fortitude did not clear the reminder")
    previousLookups = coverageInstanceReads
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { 9144 } })
    h:RunTimers()
    assert(coverageInstanceReads == previousLookups, "known Fortitude was queried again")
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = false, updatedAuraInstanceIDs = { Secrets.New("number") } })
    h:RunTimers()
    assert(not reminders:IsShown(), "secret aura instance update resurrected the reminder")
    local violations = stopWatch()
    assert(#violations == 0, table.concat(violations, "\n"))
    conf.buffCoverageEnabled = false
    coverageAuras.raid2 = nil
    members.raid1, members.raid2 = oldPriest, oldRogue
    colors.PRIEST, colors.ROGUE = oldPriestColor, oldRogueColor
    Roster()
end

local function CheckConsumption(scope, unit)
    local frame = assert(GF.FrameForUnit(unit))
    local settings = GF.GetConf(scope)
    local oldToggle = settings.statusConsumptionText
    local fullUpdate = { isFullUpdate = true }
    local function Apply(enabled)
        settings.statusConsumptionText = enabled
        GF.InvalidateCompiledSpecs(scope)
        assert(GF.ApplyButton(frame, scope, "MSUF_GF_APPLY_CONSUMPTION_TEST"))
    end
    local function HasAuraRoute()
        for _, event in ipairs(frame.MSUFSpec.status.groupRuntimeEvents or {}) do
            if event == "UNIT_AURA" then return true end
        end
        return false
    end
    local function CheckText(expected)
        assert(frame._msufStatusTextValue == expected,
            unit .. " must render " .. tostring(expected) .. ", got " .. tostring(frame._msufStatusTextValue))
        local text = frame.statusIndicatorText
        assert(text and text:IsShown() == (expected ~= nil), unit .. " consumption text visibility")
        if expected then
            assert(text:GetText() == h.core.Translate(expected), unit .. " translation did not reach the font string")
        end
    end

    local before = consumptionReads
    helpfulAuras[unit] = { { spellId = 433 } }
    Apply(nil)
    assert(not HasAuraRoute(), unit .. " consumption event is registered by default")
    h:Event("UNIT_AURA", unit, fullUpdate)
    CheckText(nil)
    assert(consumptionReads == before, unit .. " default-off consumption read helpful auras")

    Apply(true)
    local forever = flavor == "Forever"
    assert(HasAuraRoute() == forever, unit .. " must gate its consumption aura route on Forever")
    if forever then
        CheckText("EATING")
        helpfulAuras[unit] = { { spellId = 430 } }
        h:Event("UNIT_AURA", unit, fullUpdate)
        CheckText("DRINKING")
        before = consumptionReads
        h.UF.elements.GroupStatusRuntime.UpdateState(frame, "UNIT_HEALTH", unit, 100)
        assert(consumptionReads == before, unit .. " health event read helpful auras")
        CheckText("DRINKING")

        -- Restrictions can be active independently of the protected-frame
        -- combat lock. A structural apply must still complete.
        auraAccessRestricted = true
        Apply(true)
        CheckText(nil)
        assert(consumptionReads == before, unit .. " restricted apply queried helpful auras")
        h:Event("UNIT_AURA", unit, { isFullUpdate = false, addedAuras = helpfulAuras[unit] })
        CheckText(nil)
        assert(consumptionReads == before, unit .. " restricted aura event queried helpful auras")
        auraAccessRestricted = false
        h:Event("UNIT_AURA", unit, { isFullUpdate = false })
        CheckText("DRINKING")
        assert(consumptionReads == before + 1, unit .. " first readable delta did not reseed consumption auras")

        h:EnterCombat()
        local protectedWrites = #h.violations
        helpfulAuras[unit] = { { spellId = Secrets.New("number") } }
        local renderer = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Status_Indicators.lua"
        local stopWatch = Secrets.Watch(renderer, { strict = true })
        h:Event("UNIT_AURA", unit, fullUpdate)
        local violations = stopWatch()
        assert(#violations == 0, unit .. " touched restricted aura data: " .. table.concat(violations, ", "))
        CheckText(nil)
        assert(#h.violations == protectedWrites, unit .. " consumption aura update touched protected state")
        h:LeaveCombat()
        h:RunTimers()

        before = consumptionReads
        local otherAura = { spellId = 6673, auraInstanceID = 12 }
        helpfulAuras[unit] = { otherAura }
        h:Event("UNIT_AURA", unit, { isFullUpdate = false, addedAuras = { otherAura } })
        CheckText(nil)
        assert(consumptionReads == before, unit .. " unrelated aura delta read the aura list")

        local repeated = { isFullUpdate = false, updatedAuraInstanceIDs = { 12 } }
        for i = 1, 30 do h:Event("UNIT_AURA", unit, repeated) end
        CheckText(nil)
        assert(consumptionReads == before, unit .. " known unrelated aura refresh read the full list")

        h:Event("UNIT_AURA", unit, { isFullUpdate = false, removedAuraInstanceIDs = { 12 } })
        helpfulAuras[unit] = { { spellId = 433, auraInstanceID = 12 } }
        h:Event("UNIT_AURA", unit, repeated)
        CheckText("EATING")
        assert(consumptionReads == before + 1, unit .. " unknown aura update did not rescan")
        helpfulAuras[unit] = {}
        h:Event("UNIT_AURA", unit, fullUpdate)
        CheckText(nil)
        before = consumptionReads

        local drink = { spellId = 430, auraInstanceID = 13 }
        helpfulAuras[unit] = { drink }
        h:Event("UNIT_AURA", unit, { isFullUpdate = false, addedAuras = { drink } })
        CheckText("DRINKING")
        assert(consumptionReads == before, unit .. " new drink delta read the aura list")
        Apply(false)
        assert(not HasAuraRoute(), unit .. " disabling consumption did not remove its event")
        CheckText(nil)
    else
        CheckText(nil)
        assert(consumptionReads == before, unit .. " non-Forever consumption read helpful auras")
    end
    helpfulAuras[unit] = nil
    Apply(oldToggle)
end

CheckConsumption(kind, "raid1")
secret = true
-- Moving subgroup rows can rewrite different tokens; this existing path is green.
h.units[1], h.units[2] = h.units[2], h.units[1]
Roster()
Check("changed tokens")
-- Native roster indices can instead retain their token while acquiring another
-- occupant. This is red on 6.501 for BOTH text and class-colored health bars.
Swap()
Roster()
Check("same tokens, different occupants")
h:EnterCombat()
assert(h.env.InCombatLockdown() == true, "combat fixture must actually be locked down")
-- Prove the harness catches each protected operation used by the roster path.
-- Native header writes remain secure; only insecure addon writes are violations.
for _, method in ipairs({ "Show", "Hide", "SetPoint", "SetAttribute" }) do
    local child, before = children[1], #h.violations
    if method == "SetPoint" then child:SetPoint("CENTER", h.widgets.UIParent, "CENTER", 0, 0)
    elseif method == "SetAttribute" then child:SetAttribute("unit", child:GetAttribute("unit"))
    else child[method](child) end
    assert(#h.violations > before, "protected-call sentinel missed " .. method)
    for i = #h.violations, before + 1, -1 do h.violations[i] = nil end
end
h.RunSecure(children[1].Show, children[1])
Swap()
Roster()
assert(h.env.InCombatLockdown() == true and #h.violations == 0, "combat settle wrote protected state")
Check("combat occupant change")
-- GetTime is constant in this fixture: two distinct identities in one rendered
-- frame must both refresh, unlike repeated writes for the same identity.
Swap()
Roster()
Check("second change in same frame")
local refreshes = 0
local refresh = h.UF.RefreshGroupFrameState
h.UF.RefreshGroupFrameState = function(...)
    refreshes = refreshes + 1
    return refresh(...)
end
guidReads, nameReads = 0, 0
for _ = 1, 100 do
    for _, frame in ipairs(children) do
        h.RunSecure(frame.SetAttribute, frame, "unit", frame:GetAttribute("unit"))
    end
end
assert(refreshes == 0 and nameReads == 0, "unchanged identities repainted")
assert(guidReads == 0, "raid attribute hook still reads GUID")
-- Measure the actual insecure hook alone, excluding the emulator's secure-call
-- tables. A warmed, unchanged raid member must allocate nothing.
local frame = children[1]
local hook = frame:GetScript("OnAttributeChanged")
local function Measure()
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 1000 do hook(frame, "unit", frame:GetAttribute("unit")) end
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    return kb
end
assert(math.min(Measure(), Measure()) <= .1, "unchanged raid identities allocate memory")
guidReads = 0
for _ = 1, 100 do frame:GetScript("OnEvent")(frame, "UNIT_HEALTH", frame.MSUFUnitKey) end
assert(guidReads == 0, "identity detection leaked onto health ticks")
-- Roster bursts paint the final occupant once after the native headers finish.
refreshes, guidReads, elementGuidReads = 0, 0, 0
local registrations, auraRebinds = 0, 0
for _, child in ipairs(children) do
    local register = child.RegisterUnitEvent
    child.RegisterUnitEvent = function(...) registrations = registrations + 1; return register(...) end
end
local aura = h.core.MSUF_Auras3
local rebindAura = aura.OnFrameUnitChanged
aura.OnFrameUnitChanged = function(...) auraRebinds = auraRebinds + 1; return rebindAura(...) end
for _ = 1, 19 do Swap(); h:Event("GROUP_ROSTER_UPDATE") end
assert(refreshes == 0, "roster refresh ran before native event dispatch settled")
local queued = 0
for _, entry in ipairs(h.widgets.timers) do
    if debug.getinfo(entry.callback, "S").source:find("MSUF_UF_Group_Runtime.lua", 1, true) then queued = queued + 1 end
end
assert(queued == 1, "roster burst queued more than one settle callback")
h:RunTimers()
assert(refreshes == #children, "roster burst must refresh each live frame once")
assert(registrations == 0 and auraRebinds == 0, "same-token roster repaint rebound event or aura ownership")
assert(rosterGuidReads == 0, "roster repaint depends on GUID")
-- The settle is an identity pass: only the range self-check and the target/focus
-- indicator bucket reseed from the GUID, once each per frame, as on a token change.
if flavor == "Mainline" or flavor == "Forever" then
    assert(guidReads == elementGuidReads and elementGuidReads <= 2 * #children, "Retail roster pass read GUID")
end
Check("burst final occupant")
-- Cover the opposite native/addon event registration order as well.
local frames, runtimeIndex, headerIndex = h.widgets.frames
for i, candidate in ipairs(frames) do
    local handler = candidate.scripts and candidate.scripts.OnEvent
    local source = handler and debug.getinfo(handler, "S").source or ""
    if source:find("MSUF_UF_Group_Runtime.lua", 1, true) then runtimeIndex = i end
    if candidate == GF.headers.raid then headerIndex = i end
end
assert(runtimeIndex and headerIndex, "real runtime/header handlers required")
frames[runtimeIndex], frames[headerIndex] = frames[headerIndex], frames[runtimeIndex]
Swap(); Roster(); Check("opposite event order")
frames[runtimeIndex], frames[headerIndex] = frames[headerIndex], frames[runtimeIndex]
-- Entering combat between scheduling and flushing must not lose visual work.
h:LeaveCombat(); h:RunTimers()
Swap(); h:Event("GROUP_ROSTER_UPDATE"); h:EnterCombat(); h:RunTimers()
Check("combat starts before flush")
-- A second burst within the same GetTime value must not be suppressed.
Swap(); Roster(); Check("second completed flush in same frame")
-- Health/power and role-only notifications must not become full roster paints.
refreshes = 0
for _ = 1, 100 do
    frame:GetScript("OnEvent")(frame, "UNIT_HEALTH", frame.MSUFUnitKey)
    frame:GetScript("OnEvent")(frame, "UNIT_POWER_UPDATE", frame.MSUFUnitKey, "MANA")
end
assert(refreshes == 0, "roster repaint leaked onto health/power ticks")
h:LeaveCombat(); h:RunTimers()
refreshes = 0
h:Event("PLAYER_ROLES_ASSIGNED"); h:RunTimers()
assert(refreshes == 0, "role event caused a full roster repaint")
-- Preview/hidden frames do not consume the live roster pass.
local hidden, preview = children[1], children[2]
h:EnterCombat()
h:Event("GROUP_ROSTER_UPDATE")
h.RunSecure(hidden.Hide, hidden)
preview._msufGFIsPreviewFrame = true
refreshes = 0
h:RunTimers()
assert(refreshes == 0, "hidden/preview frame consumed live roster refresh")
preview._msufGFIsPreviewFrame = nil
h.RunSecure(hidden.Show, hidden)
Roster(); Check("visible after hidden/preview")
-- No secret GUID may reach an identity comparison anywhere in the changed files.
local stopRuntime = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Runtime.lua", { strict = true })
local stopAdapter = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Adapter.lua", { strict = true })
Swap(); Roster()
assert(#stopRuntime() == 0 and #stopAdapter() == 0, "secret identity operation")
Check("secret GUID independent refresh")
-- Exercise the roster callback's optional identity-painter boundary after a
-- successful compiled refresh. Missing element state must not raise here.
local iterate, rosterCallback = GF.ForEachFrame
GF.ForEachFrame = function(callback, hiddenFrames, reason)
    if reason == "MSUF_GF_UNIT_IDENTITY" then rosterCallback = callback end
    return iterate(callback, hiddenFrames, reason)
end
Roster()
GF.ForEachFrame = iterate
assert(rosterCallback, "real roster callback was not exercised")
local originalRefresh, elements = h.UF.RefreshGroupFrameState, h.UF.elements
h.UF.RefreshGroupFrameState = function() return true end
assert(rosterCallback({}, nil, kind, "GROUP_ROSTER_UPDATE"), "missing active elements refused refresh")
h.UF.elements = nil
assert(rosterCallback({ _msufActiveElements = { Health = true } }, nil, kind, "GROUP_ROSTER_UPDATE"),
    "missing element registry refused refresh")
h.UF.elements, h.UF.RefreshGroupFrameState = elements, originalRefresh
-- Native recycling detaches the old unit before reusing the same child.
local unit = frame:GetAttribute("unit")
h.RunSecure(frame.SetAttribute, frame, "unit", nil)
h.RunSecure(frame.SetAttribute, frame, "unit", unit)
Check("recycled child")
h:LeaveCombat()
h:RunTimers()
Check("after combat")
-- Out of combat the settle must reseed status from the current occupant too:
-- a same-token shift may not keep the previous occupant's OFFLINE label, and a
-- disconnected answer read mid-roster may not outlive the settled roster.
conf.statusText = true
GF.InvalidateCompiledSpecs(kind)
GF.RefreshHeaderLayout()
Roster()
local function FrameOf(name)
    for _, child in ipairs(children) do
        local member = members[child:GetAttribute("unit")]
        if member and member[1] == name then return child end
    end
end
local function CheckStatus(label)
    for _, child in ipairs(children) do
        local member = assert(members[child:GetAttribute("unit")])
        local shown = child._msufStatusTextValue == "OFFLINE"
        assert(shown == (member[3] == false), label .. ": " .. member[1] .. (shown and " shows" or " lacks") .. " OFFLINE")
    end
end
CheckStatus("status fixture")
local mage = FrameOf("Mage")
members[mage:GetAttribute("unit")][3] = false
mage:GetScript("OnEvent")(mage, "UNIT_CONNECTION", mage.MSUFUnitKey, false)
assert(mage._msufStatusTextValue == "OFFLINE", "status fixture did not paint OFFLINE")
CheckStatus("occupant disconnected")
Swap(); Roster(); CheckStatus("same tokens, offline occupant moved")
h.units[1], h.units[2] = h.units[2], h.units[1]
transientOffline = true
h:Event("GROUP_ROSTER_UPDATE")
transientOffline = false
h:RunTimers()
CheckStatus("disconnected read during the roster update")
local function OfflineWait()
    -- Own clock; the stand-in keeps the scheduler's rule that the last call for a key wins.
    local clock, due, scheduler = 1000, {}, h.core.Scheduler
    local scheduleAfter, cancelScheduled, worldTime = scheduler.ScheduleAfter, scheduler.CancelScheduled, h.widgets.GetTime
    h.widgets.GetTime = function() return clock end
    scheduler.ScheduleAfter = function(key, delay, fn)
        for _, child in ipairs(children) do
            if child._msufGFOfflineDelayExpiry == key then due[key] = clock + delay; return end
        end
        return scheduleAfter(key, delay, fn)
    end
    scheduler.CancelScheduled = function(key) due[key] = nil; return cancelScheduled(key) end
    local function Advance(seconds)
        clock = clock + seconds
        for key, at in pairs(due) do
            if at <= clock then due[key] = nil; key() end
        end
    end
    local function Connect(name, connected)
        local child = FrameOf(name)
        members[child:GetAttribute("unit")][3] = connected
        child:GetScript("OnEvent")(child, "UNIT_CONNECTION", child.MSUFUnitKey, connected)
    end
    local function HideAfter(seconds)
        conf.hideOfflineEnabled, conf.hideOfflineDelay = seconds ~= nil, seconds or 0
        GF.RefreshVisuals(kind, GF.DIRTY_VISUAL)
        h:RunTimers()
    end
    local function Hidden(name, expected, label)
        local alpha = FrameOf(name):GetAlpha()
        assert(alpha == (expected and 0 or .5), label .. ": " .. name .. " has alpha " .. tostring(alpha))
    end
    local offlineAlpha = conf.offlineAlpha
    conf.offlineAlpha = .5
    HideAfter(5)
    Connect("Mage", true)
    Connect("Mage", false)
    Advance(2)
    HideAfter(120)
    Advance(10)
    Hidden("Mage", false, "longer delay chosen while waiting")
    HideAfter(20)
    Advance(7)
    Hidden("Mage", false, "shorter delay chosen while waiting")
    HideAfter(20)
    Advance(1)
    Hidden("Mage", true, "20 s after the disconnect")
    HideAfter(60)
    Hidden("Mage", false, "longer delay chosen while hidden")
    HideAfter(0)
    Hidden("Mage", true, "no delay")
    HideAfter(20)
    Hidden("Mage", true, "delay chosen after it had already passed")

    -- The wait belongs to the player, whatever token or frame a roster change puts them on.
    secret = false
    Connect("Mage", true)
    Connect("Mage", false)
    Advance(15)
    Roster()
    Hidden("Mage", false, "roster change while waiting")
    Advance(5)
    Hidden("Mage", true, "20 s with a roster change in between")
    Roster()
    Hidden("Mage", true, "unchanged roster")
    local before = FrameOf("Mage")
    Swap(); Roster()
    assert(FrameOf("Mage") ~= before, "fixture: the offline member kept the frame")
    Hidden("Mage", true, "offline member on another frame")
    h:Event("PARTY_MEMBER_DISABLE", FrameOf("Warrior"):GetAttribute("unit"))
    h:RunTimers()
    Hidden("Mage", true, "party event of another member")
    local token, gone = FrameOf("Mage"):GetAttribute("unit"), nil
    gone, members[token] = members[token], { "Newcomer", "MAGE", false }
    Roster()
    Hidden("Newcomer", false, "another offline member on the same token")
    for i = 1, 20 do
        members[token] = { "Guest" .. i, "MAGE", false }
        Roster()
    end
    members[token] = gone
    Roster()
    Hidden("Mage", false, "rejoined offline after leaving the roster")
    Advance(20)
    Hidden("Mage", true, "new wait after rejoining")
    gone[3] = true
    Roster()
    assert(FrameOf("Mage"):GetAlpha() ~= 0, "returned member stayed hidden")
    gone[3] = false
    Roster()
    Hidden("Mage", false, "second disconnect")
    Advance(20)
    Hidden("Mage", true, "20 s after the second disconnect")

    local rangePath = root .. "/MidnightSimpleUnitFrames/UnitFrames/Range/MSUF_UF_Group_RangeFade.lua"
    secret = true
    local stopRange = Secrets.Watch(rangePath, { strict = true })
    Connect("Mage", true)
    assert(#stopRange() == 0, "secret GUID touched on reconnect")
    assert(FrameOf("Mage"):GetAlpha() ~= 0, "restricted reconnect stayed hidden")
    secret = false
    Connect("Mage", false)
    Hidden("Mage", false, "disconnect after a restricted reconnect")
    Advance(20)
    Hidden("Mage", true, "new wait after a restricted reconnect")

    Connect("Mage", true)
    local reads = elementGuidReads
    Roster()
    assert(elementGuidReads - reads <= 2 * #children, "all-online roster still probed departed members")
    Connect("Mage", false)
    Advance(20)

    secret = true
    HideAfter(nil)
    secret = false
    HideAfter(20)
    Hidden("Mage", false, "re-enabled after restricted disable")
    Advance(20)
    Hidden("Mage", true, "new wait after re-enabling")
    secret = true
    stopRange = Secrets.Watch(rangePath, { strict = true })
    Roster()
    assert(#stopRange() == 0, "secret GUID touched by the offline wait")
    Hidden("Mage", false, "unreadable identity")
    Advance(20)
    h:Event("PARTY_MEMBER_DISABLE", FrameOf("Warrior"):GetAttribute("unit"))
    h:RunTimers()
    Hidden("Mage", true, "party event of another member with unreadable identities")

    -- Alt-Z or a cinematic hides every frame, and a hidden frame gets no UNIT_CONNECTION.
    HideAfter(0)
    local function WhileHidden(name, connected)
        for _, child in ipairs(children) do child:GetScript("OnHide")(child) end
        members[FrameOf(name):GetAttribute("unit")][3] = connected
        for _, child in ipairs(children) do child:GetScript("OnShow")(child) end
    end
    secret = false
    Connect("Mage", true)
    Connect("Mage", false)
    Hidden("Mage", true, "offline before the interface was hidden")
    WhileHidden("Mage", true)
    assert(FrameOf("Mage"):GetAlpha() ~= 0, "member who came back while the interface was hidden stayed hidden")
    WhileHidden("Mage", false)
    Hidden("Mage", true, "member who dropped while the interface was hidden")

    -- Without an offline option a show has nothing to read again.
    local offlineFade = conf.offlineFadeEnabled
    conf.offlineFadeEnabled = false
    HideAfter(nil)
    local mageFrame = FrameOf("Mage")
    assert(h.UF.elements.GroupRangeFade.Update(mageFrame, "MSUF_GF_ONSHOW", mageFrame.MSUFUnitKey) ~= true,
        "a show without an offline option painted the opacity again")
    conf.offlineFadeEnabled = offlineFade

    HideAfter(nil)
    conf.offlineAlpha = offlineAlpha
    scheduler.ScheduleAfter, scheduler.CancelScheduled, h.widgets.GetTime = scheduleAfter, cancelScheduled, worldTime
end
OfflineWait()
-- The highlight belongs to the watched member: hidden while they are offline, back when they return,
-- and gone as soon as somebody else is watched.
local function WatchedMemberReconnects()
    conf.targetIndicator, conf.targetIndicatorStyle, conf.focusIndicator = true, "SOLID", true
    GF.RefreshVisuals(kind, GF.DIRTY_VISUAL)
    h:RunTimers()
    local mage, warrior = FrameOf("Mage"):GetAttribute("unit"), FrameOf("Warrior"):GetAttribute("unit")
    local function Connect(connected)
        members[mage][3] = connected
        h:Event("UNIT_CONNECTION", mage, connected)
    end
    for token, shownKey in pairs({ target = "_msufGFTargetVisualShown", focus = "_msufGFFocusVisualShown" }) do
        local function Watch(unit)
            watched[token] = unit
            h:Event(token == "target" and "PLAYER_TARGET_CHANGED" or "PLAYER_FOCUS_CHANGED")
        end
        local function Highlighted(expected, label)
            for _, child in ipairs(children) do
                local unit = child:GetAttribute("unit")
                assert((child[shownKey] == true) == (unit == expected),
                    token .. ", " .. label .. ": wrong highlight on " .. members[unit][1])
            end
        end
        for _, rosterFollows in ipairs({ false, true }) do
            Connect(false)
            Watch(mage)
            Highlighted(nil, "offline member")
            Connect(true)
            Highlighted(mage, "member who came back")
            if rosterFollows then
                Roster()
                Highlighted(mage, "roster update after the return")
            end
            Connect(false)
            Highlighted(nil, "member who dropped again")
            Connect(true)
            Watch(warrior)
            Highlighted(warrior, "somebody else after the return")
            Watch(nil)
            Highlighted(nil, "nobody")
        end
    end
    Connect(false)
    conf.targetIndicator, conf.targetIndicatorStyle, conf.focusIndicator = false, nil, false
    GF.RefreshVisuals(kind, GF.DIRTY_VISUAL)
    h:RunTimers()
end
WatchedMemberReconnects()
-- A new slot must be born in the same native dispatch in the open world.
-- The addon must still defer its protected layout pass until regen.
local function EnterZone(location, event)
    instanceType = location
    h:Event(event or "ZONE_CHANGED_NEW_AREA")
    h:RunTimers()
end
-- Reproduce the visible native button whose cached OnShow state is still false
-- when the cold live structure attaches in combat.
local attach = h.UF.AttachFrame
h.UF.AttachFrame = function(frame, options)
    local result = attach(frame, options)
    if instanceType == "none" and h.env.InCombatLockdown() and frame.MSUFUnitKey and options and options.scope == "group" then
        frame._msufCoreVisible = false
        frame._msufCoreEventsSuspended = true
    end
    return result
end
local function AssertCombatPaint(unit, memberName)
    local child = assert(GF.FrameForUnit(unit), "combat join was not bound")
    assert(child:GetAttribute("unit") == unit and child.MSUFUnitKey == unit, "visual/click unit mismatch")
    assert(child:IsVisible() and child._msufCoreVisible == true and not child._msufCoreEventsSuspended,
        "visible combat slot kept stale show state")
    assert(child.hpBar, "new combat slot has no health bar")
    assert(child.nameText and child.nameText:GetText() == memberName,
        flavor .. ": new combat slot has no painted name")
    if memberName ~= "Joiner" then
        local hp = child.hpTextLeft or child.hpTextCenter or child.hpTextRight
        assert(hp and type(hp:GetText()) == "string" and hp:GetText() ~= "", "new Party slot has no painted HP text")
    end
    assert(h.env.InCombatLockdown() == true and #h.violations == 0, "combat join wrote protected state")
    return child
end
members.raid3 = { "Joiner", "MAGE", false }
conf.sortMode, conf.showPlayer = "INDEX", true
for _, location in ipairs({ "none", "raid", "party", "pvp", "arena", "scenario", "none" }) do
    EnterZone(location, location == "raid" and "PLAYER_ENTERING_WORLD" or nil)
    h:SetRaid(2)
    Roster()
    local beforePull = runtimeZoneReads
    h:EnterCombat(function()
        assert(GF._raidRosterCombatActive, "pre-lockdown layout guard was not armed")
    end)
    local immediate = location == "none"
    assert(runtimeZoneReads == beforePull + 1, flavor .. "/" .. location .. ": wrong zone reads at pull")
    local reused = assert(GF.FrameForUnit("raid1"))
    if immediate then
        reused._msufCoreVisible = false
        reused._msufCoreEventsSuspended = true
    end
    local beforeZoneReads = runtimeZoneReads
    h:SetRaid(3)
    h:Event("GROUP_ROSTER_UPDATE")
    local child = GF.headers.raid:GetAttribute("child3")
    assert((child ~= nil and child:GetAttribute("unit") == "raid3") == immediate,
        flavor .. "/" .. location .. ": wrong secure Raid join timing")
    h:RunTimers()
    if immediate then
        local frame = AssertCombatPaint("raid3", "Joiner")
        assert(frame._msufStatusTextValue == "OFFLINE", "combat join did not paint status text")
        assert(reused._msufCoreVisible == true and not reused._msufCoreEventsSuspended,
            "already bound slot did not recover after native show")
    else
        assert(runtimeZoneReads == beforeZoneReads, "instance roster polled the zone")
        assert(GF.FrameForUnit("raid3") == nil, "instance raid updated before regen")
    end
    assert(#h.violations == 0, "join wrote protected state: " .. tostring(h.violations[1]))
    h:LeaveCombat()
    h:RunTimers()
    assert(GF.FrameForUnit("raid3"), "regen failed to catch up the raid roster")
end

-- Raid-wide roles can assign a player from subgroup 2 to block 1. Switching
-- to native subgroup membership here would remove an existing member.
instanceType = "none"
conf.preserveRaidGroups, conf.sortRolesAcrossRaid, conf.maxColumns = true, true, 1
conf.sortMode = "ROLE"
h:SetRaid(2)
Roster()
local roleBlock = assert(GF.headers.raid)
local roleList = assert(roleBlock:GetAttribute("nameList"), "raid-wide roles need a name list")
h:EnterCombat()
assert(roleBlock:GetAttribute("nameList") == roleList, "combat changed raid-wide role block membership")
h:LeaveCombat()
h:RunTimers()

-- Party normally has no secure header while solo. Prepare one before
-- lockdown only outdoors, and keep the existing instance behavior.
local party = GF.GetConf("party")
party.enabled, party.showSolo, party.showPlayer = true, false, false
party.sortMode = "INDEX"
members.party1, members.party2 = { "PartyOne", "MAGE" }, { "PartyTwo", "WARRIOR" }
for _, location in ipairs({ "none", "party" }) do
    EnterZone(location)
    h:SetRoster({ "player" })
    Roster()
    assert(GF.headers.party == nil, "solo should not start with a Party header")
    local checkConsumption = location == "none" and flavor == "Forever"
    if checkConsumption then party.statusConsumptionText = true end
    h:EnterCombat()
    local immediate = location == "none"
    assert((GF.headers.party ~= nil) == immediate, "wrong Party standby scope")
    assert(GF.FrameForUnit("player") == nil, "standby displayed the solo player")
    if immediate then
        h:LeaveCombat()
        h:RunTimers()
        assert(GF.headers.party == nil, "unused Party standby survived combat")
        h:EnterCombat()
    end
    -- With Show Player off, the first join fills the header's hidden standby slot.
    local standby = immediate and GF.headers.party:GetAttribute("child1")
    if immediate then assert(standby and not standby:IsShown(), "standby slot should begin hidden") end
    rejectCombatConsumption = checkConsumption
    h:SetRoster({ "player", "party1" })
    h:Event("GROUP_ROSTER_UPDATE")
    if immediate then
        h:SetRoster({ "player" })
        h:Event("GROUP_ROSTER_UPDATE")
        h:RunTimers()
        assert(not GF.FrameForUnit("party1"), "left member was bound from a pending slot")
        h:SetRoster({ "player", "party1" })
        h:Event("GROUP_ROSTER_UPDATE")
    end
    h:RunTimers()
    if immediate then
        assert(AssertCombatPaint("party1", "PartyOne") == standby, "first join did not reuse the hidden standby slot")
    else
        assert(GF.FrameForUnit("party1") == nil, "wrong first Party join timing")
    end
    rejectCombatConsumption = false
    if checkConsumption then helpfulAuras.party1 = { { spellId = 433 } } end
    h:LeaveCombat()
    h:RunTimers()
    local joined = assert(GF.FrameForUnit("party1"), "regen failed to catch up the Party roster")
    if checkConsumption then
        assert(joined._msufStatusTextValue == "EATING", "regen failed to restore consumption scans")
        party.statusConsumptionText, helpfulAuras.party1 = nil, nil
        GF.InvalidateCompiledSpecs("party")
    end
end

CheckConsumption("party", "party1")

-- The ordinary Party event already works with a native sort. A custom order
-- using a static name filter needs a live sort in combat and restoration
-- after regen, including a fight with no roster changes.
EnterZone("none")
party.sortMode, party.playerFirstInRole = "ROLE", true
Roster()
local partyHeader = assert(GF.headers.party)
assert(partyHeader:GetAttribute("nameList"), "Party name-list fixture missing")
h:EnterCombat()
assert(partyHeader:GetAttribute("nameList") == nil, "outdoor Party kept its fixed sort")
h:LeaveCombat()
h:RunTimers()
assert(partyHeader:GetAttribute("nameList"), "regen did not restore Party sort")
h:EnterCombat()
h:SetRoster({ "player", "party1", "party2" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
AssertCombatPaint("party2", "PartyTwo")
h:LeaveCombat()
h:RunTimers()
assert(GF.FrameForUnit("party2") and partyHeader:GetAttribute("nameList"), "Party sort or roster not restored")
assert(#h.violations == 0, "join wrote protected state: " .. tostring(h.violations[1]))

do
    -- Retiring a Party header detaches its slots but leaves their compiled
    -- specs behind. Both the first invite and a later join must reattach them.
    party.sortMode, party.playerFirstInRole = "INDEX", false
    Roster()
    local first = assert(GF.FrameForUnit("party1"))
    local spare = assert(GF.FrameForUnit("party2"))
    h:SetRoster({ "player" })
    Roster()
    assert(not GF.headers.party and first.MSUFSpec and not h.UF.attachedFrames[first], "retired Party fixture")
    assert(spare.MSUFSpec and not h.UF.attachedFrames[spare], "retired spare fixture")
    h:EnterCombat()
    members.party1, members.party2 = { "Rejoin", "WARRIOR" }, { "LateTwo", "MAGE" }
    h:SetRoster({ "player", "party1" })
    Roster()
    assert(h.UF.attachedFrames[first], "first pooled Party slot stayed detached")
    assert(AssertCombatPaint("party1", "Rejoin") == first, "first join did not reuse the pooled slot")
    h:SetRoster({ "player", "party1", "party2" })
    Roster()
    assert(h.UF.attachedFrames[spare], "second pooled Party slot stayed detached")
    assert(AssertCombatPaint("party2", "LateTwo") == spare, "later join did not reuse the pooled slot")
    h:LeaveCombat()
    h:RunTimers()

    -- An already active instance Party keeps its existing roster route.
    EnterZone("party")
    party.sortMode, party.playerFirstInRole = "INDEX", false
    Roster()
    h:EnterCombat()
    local instanced = assert(GF.FrameForUnit("party1"))
    instanced._msufCoreVisible = false
    local before = runtimeZoneReads
    Roster()
    assert(instanced._msufCoreVisible == false, "open-world reconciliation ran in an instance")
    assert(runtimeZoneReads == before, "instance Party polled the zone")
    h:LeaveCombat()
    h:RunTimers()

    -- A loading screen invalidates the open-world selection before entry.
    EnterZone("none")
    h:Event("PLAYER_LEAVING_WORLD")
    instanceType = "party"
    local beforePull = runtimeZoneReads
    h:EnterCombat()
    assert(runtimeZoneReads == beforePull + 1 and not GF._openWorldCombatRoster, "loading transition retained the world handler")
    h:LeaveCombat()
    h:RunTimers()

    -- The pull samples the new instance even if its zone event has yet to arrive.
    EnterZone("none")
    instanceType = "party"
    beforePull = runtimeZoneReads
    h:EnterCombat()
    assert(runtimeZoneReads == beforePull + 1 and not GF._openWorldCombatRoster, "stale world handler did not fall back")
    h:LeaveCombat()
    h:RunTimers()

    -- A queued world binding cannot drain after an instance transition.
    EnterZone("none")
    members.party3 = { "LateJoin", "MAGE" }
    h:EnterCombat()
    h:SetRoster({ "player", "party1", "party2", "party3" })
    h:Event("GROUP_ROSTER_UPDATE")
    assert(not GF.FrameForUnit("party3"), "new unit should still be queued before settle")
    instanceType = "party"
    h:RunTimers()
    assert(not GF.FrameForUnit("party3") and not GF._openWorldCombatRoster, "world queue leaked into an instance")
    h:LeaveCombat()
    h:RunTimers()
end

if flavor == "Forever" and kind == "raid" then
    -- The Party layout beside a raid keeps player and partyN. Only layouts that show
    -- reminders are watched, while a caster of any subgroup still counts.
    local party = GF.GetConf("party")
    local function Reminder(unit)
        local reminder = assert(GF.FrameForUnit(unit), "no frame for " .. unit)._msufBuffCoverage
        return reminder ~= nil and reminder:IsShown() == true
    end
    local function FromCoverage(fn)
        return type(fn) == "function" and debug.getinfo(fn, "S").source:find("BuffCoverage.lua", 1, true) ~= nil
    end
    local function Listeners(event)
        local count = 0
        for _, frame in ipairs(h.widgets.frames) do
            if frame.events and frame.events[event or "UNIT_AURA"] and FromCoverage(frame.scripts and frame.scripts.OnEvent) then count = count + 1 end
        end
        return count
    end
    local function Layout(show, player)
        party.showPartyInRaid, party.showPlayer = show, player
        GF.RefreshHeaderLayout()
        h:RunDeferred()
        Roster()
    end
    colors.PRIEST = colors.MAGE
    local fortitude = { spellId = 1244, auraInstanceID = 9144, isHelpful = true }
    members.raid1, members.raid2, members.raid3 = { "Mage", "MAGE" }, { "Warrior", "WARRIOR" }, { "Priest", "PRIEST" }
    members.player, members.party1 = members.raid1, members.raid2
    instanceType = "raid"
    party.enabled, party.smallRaidAsParty, party.buffCoverageEnabled = true, false, true
    for _, buff in ipairs(GF.BUFF_COVERAGE_BUFFS) do party[buff.setting] = buff.key == "Stamina" end
    h:SetRaid(3, { 2 })
    Layout(true, true)
    assert(Reminder("player") and Reminder("party1"), "the Party layout beside a raid lost its buff reminders")
    assert(not Reminder("raid1") and not Reminder("raid2"), "a raid layout with coverage off shows reminders")
    assert(Listeners() == 1, "only the two shown party tokens may be watched")
    coverageAuras.party1 = { fortitude }
    h:Event("UNIT_AURA", "party1", { isFullUpdate = false, addedAuras = { fortitude } })
    h:RunTimers()
    assert(Reminder("player") and not Reminder("party1"), "a buff on a subgroup member did not reach the Party layout")
    coverageAuras.party1 = nil

    local function RefreshCoverage()
        coverageReads = 0
        GF.RefreshBuffCoverage()
        h:RunTimers()
    end
    conf.buffCoverageEnabled = true
    for _, buff in ipairs(GF.BUFF_COVERAGE_BUFFS) do conf[buff.setting] = buff.key == "Stamina" end
    RefreshCoverage()
    assert(Listeners() == 3 and Reminder("raid2") and Reminder("player"), "both layouts need reminders")
    h:Event("UNIT_AURA", "raid2", { isFullUpdate = true })
    conf.buffCoverageStamina = false
    RefreshCoverage()
    assert(Listeners() == 1 and coverageReads == 0 and not Reminder("raid2") and Reminder("player"),
        "empty raid selection kept a pending read or lost the party's raid caster")
    coverageAuras.raid2 = { fortitude }
    conf.buffCoverageStamina = true
    RefreshCoverage()
    assert(coverageReads == 3 and Reminder("raid1") and not Reminder("raid2"), "reactivation used old raid auras")
    coverageAuras.raid2 = nil

    local warrior = members.raid2
    members.raid2 = { "Paladin", "PALADIN" }
    local kings = { spellId = 20217, auraInstanceID = 9146, isHelpful = true }
    conf.buffCoverageBlessingMAGE, conf.buffCoverageBlessingPRIEST = 3, 3
    conf.buffCoverageCombat, party.buffCoverageCombat = true, true
    coverageAuras.raid1 = { kings }
    conf.buffCoverageBlessingPriorities, conf.buffCoverageBlessings = true, true
    RefreshCoverage()
    assert(Listeners("SPELLS_CHANGED") == 1 and GF.BlessingPriorities.enabled, "priorities did not start")
    local function FirstIcon(unit)
        local holder = GF.FrameForUnit(unit)._msufBuffCoverage
        return holder and holder:IsShown() and holder.icons[1]:GetTexture()
    end
    assert(FirstIcon("raid1") == 135987 and FirstIcon("raid3") == 135995, "initial Kings selection is wrong")
    conf.buffCoverageBlessings = false
    RefreshCoverage()
    assert(Listeners("SPELLS_CHANGED") == 0 and not GF.BlessingPriorities.enabled and conf.buffCoverageBlessingPriorities
        and coverageReads == 0 and Reminder("raid1"), "deselected blessings kept spell tracking or reset other buffs")

    -- Kings moves while family tracking is off. Restriction starts before the queued selection applies.
    coverageAuras.raid1, coverageAuras.raid3 = { { spellId = 19742, auraInstanceID = 9147, isHelpful = true } }, { kings }
    conf.buffCoverageBlessings = true
    GF.RefreshBuffCoverage()
    auraAccessRestricted = true
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
    local function CheckDeferred()
        assert(FirstIcon("raid1") == 135987 and FirstIcon("raid3") == 135987 and FirstIcon("player") == 135987,
            "restricted priority activation lost Fortitude or used unseeded Kings counts")
        assert(coverageReads == 0 and Listeners() == 0, "restricted priority activation requested aura data")
    end
    CheckDeferred()
    h:RunTimers()
    CheckDeferred()
    RefreshCoverage()
    CheckDeferred()
    auraAccessRestricted = false
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    h:RunTimers()
    assert(coverageReads == 5 and FirstIcon("raid1") == 135995 and FirstIcon("raid3") == 135987
        and FirstIcon("player") == 135987, "restriction release did not reseed current blessing families")
    auraAccessRestricted = true
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
    RefreshCoverage()
    assert(coverageReads == 0 and FirstIcon("raid1") == 135995, "already seeded Kings disappeared under restriction")
    auraAccessRestricted = false
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    h:RunTimers()
    members.raid2, coverageAuras.raid1, coverageAuras.raid3 = warrior, nil, nil
    conf.buffCoverageBlessings = false
    RefreshCoverage()
    party.buffCoverageBlessingPriorities, party.buffCoverageBlessings = true, true
    RefreshCoverage()
    assert(Listeners("SPELLS_CHANGED") == 1 and coverageReads == 5, "party priorities did not reseed blessing families")
    party.buffCoverageBlessings, conf.buffCoverageStamina = false, false
    RefreshCoverage()
    Layout(false, true)
    coverageReads = 0
    h:Event("PLAYER_ENTERING_WORLD")
    Roster()
    assert(Listeners() == 0 and coverageReads == 0, "a raid without reminders is still watched")

    party.buffCoverageStamina = false
    conf.buffCoverageStamina = true
    RefreshCoverage()
    assert(Reminder("raid2") and Listeners() == 2)
    conf.buffCoverageStamina = false
    RefreshCoverage()
    assert(not Reminder("raid2") and Listeners() == 0 and Listeners("PARTY_MEMBER_ENABLE") == 0,
        "the last deselection did not retire coverage")
    local mythic = GF.GetConf("mythicraid")
    mythic.buffCoverageEnabled, mythic.buffCoverageStamina = true, true
    RefreshCoverage()
    assert(Listeners("PARTY_MEMBER_ENABLE") == 0 and Listeners("PARTY_MEMBER_DISABLE") == 0 and Listeners() == 0
        and coverageReads == 0 and mythic.buffCoverageEnabled, "saved Mythic settings activated coverage on Forever")
    h:Event("PLAYER_ENTERING_WORLD")
    Roster()
    assert(coverageReads == 0 and Listeners() == 0, "world entry restarted empty coverage")
    party.buffCoverageStamina = true
    members.player = { "Priest", "PRIEST" }
    h:SetRoster({ "player", "party1" })
    Layout(false, false)
    assert(Reminder("party1"), "the hidden player no longer counts as a caster")
    local shell
    for _, frame in ipairs(h:Children(GF.headers.party)) do
        if frame:GetAttribute("unit") == "party1" then shell = frame end
    end
    local function CheckReleased(operation)
        h:RunTimers()
        assert(not GF.FrameForUnit("party1"), "old child still indexed")
        coverageReads = 0
        h:Event("UNIT_AURA", "party1", { isFullUpdate = true })
        h:RunTimers()
        assert(Listeners() == 0 and coverageReads == 0, operation .. " left the last party child watched")
    end
    assert(shell and Listeners() == 1)
    shell:SetAttribute("unit", nil)
    CheckReleased("suspend")
    shell:SetAttribute("unit", "party1")
    h:RunTimers()
    assert(Reminder("party1") and Listeners() == 1, "the party watch did not return on rebind")
    GF.UntrackFrame(shell)
    CheckReleased("untrack")

    party.buffCoverageEnabled = false
    GF.RefreshBuffCoverage()
    h:RunTimers()
    local each, visits = GF.ForEachFrame, 0
    GF.ForEachFrame = function(fn, ...)
        if FromCoverage(fn) then visits = visits + 1 end
        return each(fn, ...)
    end
    auraAccessRestricted = true
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
    auraAccessRestricted = false
    h:Event("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
    h:RunTimers()
    GF.ForEachFrame = each
    assert(visits == 0, "a fight repaints reminders although coverage is off")
end

print("group_roster_identity_status_smoke: PASS (" .. flavor .. "/" .. kind .. ": names/bar/background colors, OFFLINE status, roster ordering, coalesced bursts, combat, GUID-free roster path, hidden/preview, recycle)")
