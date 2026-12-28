-- arena_prep_name_smoke.lua <repoRoot> <flavor>
-- The spec belongs to preparation, even when the live name has never been enabled.
local root = assert(arg and arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
local RETAIL = flavor == "Mainline"
local WAITING, ENGAGED = 1, 3

local function Room(showName, delegate, cold, deferred, login, health)
    local world = World.New(root, flavor)
    local env, core = world.env, world.core
    local label = flavor .. (delegate and " delegate" or " plain") .. (showName and " name on: " or " name off: ")
    local secret, reads = Secrets.New("string"), 0
    env.issecretvalue = Secrets.IsSecret
    if RETAIL and deferred then env.GetBuildInfo = function() return "12.2.0", "71569", "", 120200 end end
    local count = 2
    local live, state = { player = true }, WAITING
    env.UnitExists = function(unit) return live[unit] == true end
    env.UnitName = function(unit) return live[unit] and "Real_" .. unit or nil end
    env.UnitGUID = function(unit) return live[unit] and "Player-1-" .. unit or nil end
    env.UnitIsConnected = env.UnitExists
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.UnitRace = function() return "Orc", "Orc", 2 end
    env.UnitPowerType = function() return 0, "MANA" end
    env.UnitLevel = function() return 80 end
    env.UnitEffectiveLevel = env.UnitLevel
    for _, name in ipairs({ "UnitPower", "UnitPowerMax", "UnitPowerPercent", "UnitHealth", "UnitHealthMax", "UnitHealthPercent",
        "UnitGetTotalAbsorbs", "UnitGetIncomingHeals", "UnitGetTotalHealAbsorbs" }) do
        env[name] = function() return 100 end
    end
    if health then
        local function sample(unit, value)
            if unit == "arena1" and not live[unit] then return 0 end
            return value
        end
        env.UnitHealth = function(unit) return sample(unit, health.value) end
        env.UnitHealthMax = function(unit) return sample(unit, health.max) end
        if health.max == 100 then
            env.UnitHealthPercent = function(unit) return sample(unit, health.percent or health.value) end
        else
            env.UnitHealthPercent = false
        end
    end
    env.TotemFrame, env.MAX_BOSS_FRAMES = false, 5
    env.GetNumArenaOpponentSpecs = function() reads = reads + 1; return count end
    env.GetArenaOpponentSpec = function() return 64, 2 end
    env.GetSpecializationInfoByID = function() return 64, "Frost", "", 1, "DAMAGER", "MAGE", "Mage" end
    env.IsActiveBattlefieldArena = function() return true end
    -- Only Retail announces the match state; elsewhere the first opponent update starts the match.
    rawset(env, "C_EventUtils", { IsEventValid = function(event) return RETAIL or event ~= "PVP_MATCH_STATE_CHANGED" end })
    local spec, displays = "Frost", 0
    rawset(env, "UnitFrameUtil", delegate and {
        UpdateArenaOpponentSpecDisplay = function(elements)
            displays = displays + 1
            if elements.specNameText then elements.specNameText:SetText(spec) end
            return secret
        end,
        UpdateArenaOpponentSpecDisplayName = function(text) text:SetText(deferred and secret or spec ~= "" and spec or "Mage") end,
    } or nil)
    if login == "recovery" then
        env.UnitCastingInfo = function() end
        env.UnitChannelInfo = function() end
    end
    world:Boot()
    local failure = world:FirstFailure()
    assert(not failure, failure and failure.file .. ": " .. failure.message)
    -- Fresh tables: the world's own are stubs every world shares.
    rawset(env, "Enum", setmetatable({ PvPMatchState = { Waiting = WAITING, StartUp = 2, Engaged = ENGAGED } }, { __index = env.Enum }))
    rawset(env, "C_PvP", RETAIL and {
        IsMatchConsideredArena = function() return true end,
        GetActiveMatchState = function() return state end,
        IsMatchActive = function() return state == ENGAGED end,
        IsMatchComplete = function() return false end,
        RequestCrowdControlSpell = function() end,
    } or nil)
    for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
    if login then
        world:LoadSavedVariables("MidnightSimpleUnitFrames", {})
    else
        core.PublicGlobals.MSUF_InitProfiles()
    end
    local conf = env.MSUF_DB.arena
    conf.nameFontSize, conf.nameOffsetX, conf.nameTextAnchor = 14, 7, "TOPLEFT"
    env.MSUF_DB.general.nameClassColor = true
    if cold then
        conf.enabled, conf.showName, conf.showHP, conf.showPowerText = true, false, false, false
        core.UF.Config.Refresh()
    else
        conf.enabled, conf.showName = true, true
    end
    if login then
        conf.showName = showName
        if login == "recovery" then
            env.MSUF_DB.general.enableTargetCastbar = true
            env.IsLoggedIn = function() return true end
        end
        world:EnterCombat()
        world:FireEvent("PLAYER_LOGIN")
        assert(core.UF.Factory.spawnPending and not core.UF.frames.arena1, "login built protected slots")
    else
        core.UF.Factory.SpawnAll()
        if cold then assert(not core.UF.frames.arena1.nameText, "cold case created a live name") end
        conf.showName = showName
        core.UF.Config.Refresh()
        core.UF.Apply("arena")
    end

    local room = { env = env, frame = core.UF.frames.arena1, world = world }
    function room.Settle()
        for _ = 1, 16 do
            world.widgets:RunTimers(600)
            local tick = core.Scheduler.frame:GetScript("OnUpdate")
            if not tick then return end
            tick(core.Scheduler.frame, 0.016)
        end
    end
    function room.Fire(...) world:FireEvent(...); room.Settle() end
    function room.Engage()
        state = ENGAGED
        if RETAIL then room.Fire("PVP_MATCH_STATE_CHANGED") end
    end
    function room.Seen()
        live.arena1 = true
        room.frame:Show() -- the secure unit watch
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "seen")
    end
    function room.Expect(when)
        local text = room.frame.nameText
        assert(room.frame:IsShown(), label .. "the opponent frame is hidden " .. when)
        assert(not room.frame._msufArenaPrepText:IsShown(), label .. "the spec remains " .. when)
        assert((text ~= nil and text:IsShown() == true) == showName, label .. (showName and "the name is missing " or "the switched-off name shows ")
            .. when .. " (" .. tostring(text and text:GetText()) .. ")")
        assert(not showName or text:GetText() == "Real_arena1", label .. "the name still reads " .. tostring(text and text:GetText()) .. " " .. when)
    end
    function room.CheckPrep()
        local frame = room.frame
        local text = frame._msufArenaPrepText
        assert(text == frame._msufArenaPrepLabel and text ~= frame.nameText, "prep depends on the live name")
        assert(frame._msufArenaPrepForced and frame:IsShown() and text and text:IsShown(), label .. "missing prep label")
        assert(rawequal(text:GetText(), delegate and (deferred and secret or "Frost") or "Frost - Mage"), label .. "wrong spec")
        assert(text:GetFont() and text:GetPoint(1), label .. "unstyled or unanchored spec")
        assert(conf.showName == showName and frame.MSUFSpec.showName == showName, "prep changed live names")
        assert(not frame.nameText or frame.nameText == text or not frame.nameText:IsShown() or frame.nameText:GetAlpha() == 0,
            "live name overlaps the spec")
    end
    function room.CheckDelegates()
        local util, text = env.UnitFrameUtil, room.frame._msufArenaPrepLabel
        local bar = room.frame.hpBar
        local getFill, gets, fill = bar.GetStatusBarTexture, 0, {}
        bar.GetStatusBarTexture = function()
            gets = gets + 1
            return fill
        end
        local name, setText, writes = util.UpdateArenaOpponentSpecDisplayName, text.SetText, 0
        text.SetText = function(self, value)
            writes = writes + 1
            setText(self, value)
        end
        local function check(writer, value, expected)
            util.UpdateArenaOpponentSpecDisplayName, spec = writer, value
            writes, displays, gets = 0, 0, 0
            room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
            assert(gets == 1, "prep texture reads: " .. gets)
            assert(room.frame._msufArenaPrepElements.barTexture == fill, "stale prep texture")
            assert(displays == count, "bar delegate skipped")
            assert(writes == 1, "prep text written " .. writes .. " times")
            assert(rawequal(text:GetText(), expected), "wrong prep fallback")
        end
        check(nil, "Frost", "Frost")
        check(name, "", deferred and secret or "Mage")
        fill = nil
        check(name, "Frost", deferred and secret or "Frost")
        bar.GetStatusBarTexture, text.SetText = getFill, setText
    end
    local function DeliverArenaLast()
        local frames = world.widgets.frames
        for i, frame in ipairs(frames) do
            if frame == core.EventBus.driver then
                table.remove(frames, i)
                frames[#frames + 1] = frame
                return
            end
        end
        error("missing arena driver")
    end
    local function InterruptRegen(afterArena)
        local listener = env.CreateFrame("Frame")
        listener:RegisterEvent("PLAYER_REGEN_ENABLED")
        listener:SetScript("OnEvent", function(self, event)
            self:UnregisterEvent(event)
            world:EnterCombat()
        end)
        local frames = world.widgets.frames
        assert(table.remove(frames) == listener)
        for i, frame in ipairs(frames) do
            if frame == core.EventBus.driver then
                table.insert(frames, afterArena and i + 1 or i, listener)
                world:LeaveCombat()
                assert(env.InCombatLockdown(), "combat did not resume")
                return
            end
        end
        error("missing arena driver")
    end
    local function FailSlot(unit)
        local apply = core.UF.ApplySpec
        core.UF.ApplySpec = function(frame, ...)
            if frame.MSUFUnitKey == unit then return false end
            return apply(frame, ...)
        end
        return apply
    end
    function room.CheckLogin()
        local uf = core.UF
        room.Fire("PLAYER_ENTERING_WORLD", false, true)
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        world:FireEvent("PLAYER_REGEN_ENABLED")
        assert(not uf.frames.arena1 and reads == 0, "locked login consumed prep")
        if login == "last" then DeliverArenaLast() end
        local fail = login == "partial" and "arena2" or (login == "target" or login == "arena2") and login
        local apply = fail and FailSlot(fail)
        world:LeaveCombat()
        room.Settle()
        if fail and login ~= "partial" then
            assert(uf.Factory.spawnPending and uf.spawned and reads == 0, "missing partial spawn")
            assert(not uf.Apply() and uf.Factory.spawnPending, "failed retry released spawn")
            uf.ApplySpec = apply
            assert(uf.Apply("arena") and uf.Apply(nil, {}) and uf.Apply(nil, { Health = true }))
            assert(uf.Factory.spawnPending and reads == 0, "limited apply consumed spawn")
            local attempts = 0
            uf.ApplySpec = function(frame, spec, reason, mask)
                if frame.MSUFUnitKey == fail then
                    attempts = attempts + 1
                    assert(mask == uf.Metadata.coordinatedApplyMask, "profile follower mask lost")
                end
                return apply(frame, spec, reason, mask)
            end
            assert(core.Require("MSUF_CopyProfile", "arena test")("Default", "Next"))
            assert(env.MSUF_SwitchProfile("Next"))
            conf = env.MSUF_DB.arena
            room.Settle()
            uf.ApplySpec = apply
            assert(attempts == 1, "repeated profile apply: " .. attempts)
            assert(reads == 1 and not uf.Factory.spawnPending and not next(uf.pendingApply), "successful profile left spawn pending")
            room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
            assert(reads == 2, "fresh roster blocked")
        elseif login == "partial" then
            assert(uf.Factory.spawnPending and reads == 0 and not uf.frames.arena1._msufArenaPrepForced, "partial spawn consumed prep")
            uf.ApplySpec = apply
            DeliverArenaLast()
            world:EnterCombat()
            world:LeaveCombat()
            room.Settle()
        end
        room.frame = assert(uf.frames.arena1)
        assert(reads == (fail and login ~= "partial" and 2 or 1) and not uf.Factory.spawnPending, "login roster reads: " .. reads)
        room.CheckPrep()
        assert(uf.frames.arena2._msufArenaPrepLabel:IsShown() and not uf.frames.arena3._msufArenaPrepForced, "wrong login roster")
        room.Engage()
        room.Seen()
        room.Expect("after combat login")
    end
    function room.CheckHealth()
        local bar = room.frame.hpBar
        local function check(stage)
            local lo, hi = bar:GetMinMaxValues()
            assert(lo == 0 and hi == health.max and rawequal(bar:GetValue(), health.value),
                stage .. ": wrong health range " .. tostring(hi))
        end
        local before, writes = reads, 0
        local setRange, setValue = bar.SetMinMaxValues, bar.SetValue
        bar.SetMinMaxValues = function(...)
            writes = writes + 1
            return setRange(...)
        end
        bar.SetValue = function(...)
            writes = writes + 1
            return setValue(...)
        end
        local function checkPrepBar(stage)
            room.Settle()
            room.CheckPrep()
            local lo, hi = bar:GetMinMaxValues()
            assert(lo == 0 and hi == 1 and bar:GetValue() == 1, stage .. ": lost the full prep bar")
            assert(writes == 0 and reads == before, stage .. ": rewrote prep health or queried the roster")
        end
        core.UF.Config.Refresh()
        assert(core.UF.Apply("arena"))
        checkPrepBar("arena apply")
        assert(core.Require("MSUF_CopyProfile", "arena test")("Default", "Next"))
        assert(env.MSUF_SwitchProfile("Next"))
        conf = env.MSUF_DB.arena
        checkPrepBar("profile switch")
        room.Fire("UNIT_HEALTH", "arena1")
        checkPrepBar("unitless health update")
        core.UF.elements.Health.Update(room.frame, "MSUF_STATUS_TEXT_CLEAR", "arena1")
        checkPrepBar("direct health update")
        bar.SetMinMaxValues, bar.SetValue = setRange, setValue
        -- The first real sample can precede both the match and the opponent event.
        live.arena1 = true
        room.Fire("UNIT_HEALTH", "arena1")
        check("live before seen")
        room.Engage()
        room.Seen()
        room.Fire("UNIT_HEALTH", "arena1")
        check("initial opponent")
        live.arena1, state = nil, WAITING
        room.frame:Hide()
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        assert(select(2, bar:GetMinMaxValues()) == 1 and bar:GetValue() == 1, "missing prep bar")
        world:EnterCombat()
        room.frame:Hide()
        room.Engage()
        room.Seen()
        room.Fire("UNIT_HEALTH", "arena1")
        check("same health after prep")
        health.value = health.max * 41 / 100
        room.Fire("UNIT_HEALTH", "arena1")
        check("first damage in combat")
        if RETAIL and delegate then
            health.value = Secrets.New("number")
            room.Fire("UNIT_HEALTH", "arena1")
            check("opaque health in combat")
            health.value = 41
        end
        world:LeaveCombat()
        room.Settle()
        check("after combat")
        if health.max == 100 then
            -- A text-only apply changes the health plan without rebuilding the bar.
            health.value, health.max, health.percent = 420, 1000, 42
            conf.showHP, conf.showHPText = true, true
            conf.textLeft, conf.textCenter = "NONE", "NONE"
            local function changeMode(mode, value, maximum)
                conf.textRight = mode
                assert(core.UF.RefreshTextLayout("arena"))
                room.Fire("UNIT_HEALTH", "arena1")
                local lo, hi = bar:GetMinMaxValues()
                assert(lo == 0 and hi == maximum and bar:GetValue() == value, mode .. ": stale bar after text-only apply")
            end
            for _, mode in ipairs({ "CURMAX", "CURRENT" }) do
                changeMode(mode, 420, 1000)
                changeMode("PERCENT", 42, 100)
                changeMode(mode, 420, 1000)
            end
        end
    end
    function room.CheckLockdown()
        local frame, writes = room.frame, 0
        for _, op in ipairs({ "Hide", "Show" }) do
            local original = frame[op]
            frame[op] = function(self, ...)
                if env.InCombatLockdown() then writes = writes + 1 end
                return original(self, ...)
            end
        end
        world:EnterCombat()
        InterruptRegen(false)
        assert(env.InCombatLockdown() and writes == 0, "protected show after renewed lockdown")
        world:LeaveCombat()
        room.Settle()
        room.CheckPrep()
        world:EnterCombat()
        count = 0
        world:FireEvent("PLAYER_REGEN_ENABLED")
        assert(writes == 0 and frame._msufArenaPrepForced and not frame._msufArenaPrepLabel, "early protected hide")
        world:LeaveCombat()
        room.Settle()
        assert(not frame._msufArenaPrepForced and not frame:IsShown() and writes == 0, "missed final hide")
    end
    local function OffVariant(variants, db)
        db.profileVariants = assert(variants.ValidateForProfile(db, { version = 1, entries = {
            { name = "Off", conditions = { manual = true }, patch = { { path = { "arena", "enabled" }, value = false } } }
        } }))
        return function(name)
            assert(variants.SetManual(name))
            variants.RequestApply("PROFILE_VARIANT_CONTEXT", true)
            room.Settle()
        end
    end
    function room.CheckInterruptedSpawn(stop)
        local uf, pub, factory = core.UF, core.PublicGlobals, core.UF.Factory
        local health, run, errors = uf.elements.Health, core.RunEach, 0
        local apply = health.Apply
        health.Apply = function(frame, ...)
            if frame.MSUFUnitKey == "target" then
                health.Apply = apply
                error("interrupted target")
            end
            return apply(frame, ...)
        end
        core.RunEach = function(list, callback, ...)
            for key, value in next, list do
                local ok, err = pcall(callback, key, value, ...)
                if not ok then
                    assert(tostring(err):find("interrupted target", 1, true), err)
                    errors = errors + 1
                end
            end
        end
        world:LeaveCombat()
        core.RunEach = run
        room.Settle()
        local target = assert(uf.frames.target)
        assert(errors == 1 and target._msufElementApplyFailed and factory.spawnPending, "missing interrupted element")
        if stop then
            local driver = assert(factory.deferredDriver)
            assert(core.Lifecycle.SetSystemWantedOff("unitframes", true))
            assert(not factory.spawnPending and not driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "stop retained spawn")
            world:EnterCombat()
            local groups = 0
            env.MSUF_DB.gf_party = { anchorToFrame = "EssentialCooldownViewer" }
            core.GF.RefreshHeaderLayout = function() groups = groups + 1 return true, true end
            assert(factory.ScheduleExternalAnchorRefresh("EssentialCooldownViewer") and groups == 0)
            world:LeaveCombat()
            assert(groups == 1 and not driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "group replay failed to drain")
            world:EnterCombat()
            world:LeaveCombat()
            assert(groups == 1 and not factory.spawnPending and not next(uf.pendingApply), "stopped work returned")
            return
        end
        local bar = assert(core.Castbars.Frames.target)
        local unitApply, allApply = pub.MSUF_ApplyCastbarUnitAndSync, pub.MSUF_ApplyAllCastbarsAndSync
        local units, passes = 0, 0
        pub.MSUF_ApplyCastbarUnitAndSync = function(unit, ...)
            if unit == "target" then units = units + 1 end
            return unitApply(unit, ...)
        end
        pub.MSUF_ApplyAllCastbarsAndSync = function(...)
            passes = passes + 1
            return allApply(...)
        end
        assert(core.Require("MSUF_CopyProfile", "arena test")("Default", "Recovery"))
        assert(env.MSUF_SwitchProfile("Recovery"))
        room.Settle()
        assert(not target._msufElementApplyFailed and target._msufActiveElements.Castbars, "bridge not restored")
        assert(bar == core.Castbars.Frames.target and bar._msufDriverEventsRegistered, "target driver lost")
        assert(passes == 1 and units == 0, "target applied again after profile recovery")
        local function queue() uf.elements.Castbars.Apply(target, target.MSUFSpec) end
        queue()
        room.Settle()
        assert(units == 1, "standalone request lost")
        local ready = core.Castbars.KickReady
        local notify = ready.KickReady_NotifySettings
        ready.KickReady_NotifySettings = function() error("aborted full pass") end
        queue()
        local ok, message = pcall(allApply)
        ready.KickReady_NotifySettings = notify
        assert(not ok and tostring(message):find("aborted full pass", 1, true), message)
        room.Settle()
        assert(units == 2, "aborted pass consumed target")
        ready.KickReady_NotifySettings = function(...) queue() return notify(...) end
        queue()
        allApply()
        ready.KickReady_NotifySettings = notify
        room.Settle()
        assert(units == 3, "new request lost during full pass")
        queue()
        allApply()
        queue()
        room.Settle()
        assert(units == 4, "later request lost before scheduler drain")
        queue()
        local anchors = core.Castbars.Anchors
        local reanchor = anchors.ReanchorTargetCastBarBase
        anchors.ReanchorTargetCastBarBase = function() end
        allApply()
        anchors.ReanchorTargetCastBarBase = reanchor
        room.Settle()
        assert(units == 5, "incomplete target consumed a request")
    end
    function room.CheckUnseenLogin()
        local uf, pub = core.UF, core.PublicGlobals
        env.ARENA_UNIT_STEALTHED = "Stealthed"
        room.Fire("PLAYER_ENTERING_WORLD", false, true)
        room.Engage()
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        room.Fire("ARENA_OPPONENT_UPDATE", "arena2", "unseen")
        assert(not pub.MSUF_ArenaStealthOverlay1, "overlay created before combat login finished")
        if login == "last" then DeliverArenaLast() end
        if login == "seen" then room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "seen") end
        if login == "world" then room.Fire("PLAYER_ENTERING_WORLD", false, false) end
        if login == "off" then conf.enabled = false end
        local apply = login == "retry" and FailSlot("arena1")
        world:LeaveCombat()
        room.Settle()
        if login == "world" or login == "off" then
            assert(not pub.MSUF_ArenaStealthOverlay1 and not pub.MSUF_ArenaStealthOverlay2, "stale login overlay")
            return
        end
        assert(pub.MSUF_ArenaStealthOverlay2 and pub.MSUF_ArenaStealthOverlay2:IsShown(), "successful slot missed unseen")
        if login == "seen" then
            assert(not pub.MSUF_ArenaStealthOverlay1, "seen did not supersede unseen")
            return
        end
        if apply then
            assert(uf.Factory.spawnPending and not pub.MSUF_ArenaStealthOverlay1, "failed slot displayed early")
            uf.ApplySpec = apply
            world:EnterCombat()
            world:LeaveCombat()
            room.Settle()
        end
        local overlay = pub.MSUF_ArenaStealthOverlay1
        assert(overlay and overlay:IsShown() and select(2, overlay:GetPoint(1)) == uf.frames.arena1, "login lost unseen")
    end
    function room.CheckStealth(early)
        local uf, pub, variants = core.UF, core.PublicGlobals, core.ProfileVariants
        env.ARENA_UNIT_STEALTHED = "Stealthed"
        room.Engage()
        world:EnterCombat()
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        local overlay = assert(pub.MSUF_ArenaStealthOverlay1)
        assert(overlay:IsShown(), "missing active stealth overlay")
        local anchors, visibility = 0, 0
        for _, name in ipairs({ "ClearAllPoints", "SetPoint", "Show", "Hide", "SetShown" }) do
            local method, geometry = overlay[name], name == "ClearAllPoints" or name == "SetPoint"
            overlay[name] = function(...)
                if geometry then anchors = anchors + 1 else visibility = visibility + 1 end
                return method(...)
            end
        end
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        room.Fire("ARENA_OPPONENT_UPDATE", "arena2", "seen")
        assert(anchors == 0 and visibility == 0, "unchanged stealth overlay rewritten")
        for _, button in ipairs({ uf.frames.arena2, room.frame }) do
            uf.frames.arena1 = button
            pub.MSUF_ArenaMatch_SyncStealthOverlays()
            assert(anchors == 3 and visibility == 0 and select(2, overlay:GetPoint(1)) == button, "overlay did not follow replacement")
            anchors = 0
        end
        live.arena1 = true
        room.Fire("ARENA_OPPONENT_UPDATE", "arena2", "seen")
        assert(not overlay:IsShown(), "other slot did not recheck existence")
        live.arena1 = nil
        room.Fire("ARENA_OPPONENT_UPDATE", "arena2", "seen")
        assert(overlay:IsShown() and anchors == 0, "existence change lost anchor")
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "seen")
        assert(not overlay:IsShown(), "seen did not release stealth")
        visibility = 0
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "seen")
        assert(visibility == 0, "hidden overlay rewritten")
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        world:LeaveCombat()
        room.Settle()
        local db = env.MSUF_DB
        local selectVariant = OffVariant(variants, db)
        if early then
            conf.enabled = false
            uf.Config.Refresh()
            uf.RefreshVisibilityDrivers("arena")
            assert(room.frame._msufCoreSpecEnabled == false and overlay:IsShown(), "missing early visibility transition")
            assert(uf.Apply("arena"))
        else
            selectVariant("Off")
        end
        assert(room.frame._msufVariantOff and not overlay:IsShown(), "variant left a visible stealth overlay")
        if early then
            conf.enabled = true
            uf.Config.Refresh()
            assert(uf.Apply("arena"))
        else
            selectVariant(nil)
        end
        assert(not room.frame._msufVariantOff and overlay:IsShown(), "returning variant lost unseen state")
        db.profileVariants = nil
        local function set(enabled)
            conf.enabled = enabled
            uf.Config.Refresh()
            if early and not enabled then
                uf.RefreshVisibilityDrivers("arena")
                assert(room.frame._msufCoreSpecEnabled == false and overlay:IsShown(), "visibility did not precede detach")
            end
            assert(uf.Apply("arena"))
            room.Settle()
        end
        set(false)
        assert(room.frame._msufDisabledByConfig and not uf.attachedFrames[room.frame], "arena remained attached")
        assert(not overlay:IsShown(), "detached slot retained stealth overlay")
        room.Fire("ARENA_OPPONENT_UPDATE", "arena2", "seen")
        set(true)
        assert(room.frame._msufDisabledByConfig and not uf.attachedFrames[room.frame], "reload hold missing")
        world:EnterCombat()
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        room.Fire("ARENA_OPPONENT_UPDATE", "arena2", "unseen")
        assert(not overlay:IsShown() and not pub.MSUF_ArenaStealthOverlay2, "detached slot acquired stealth overlay")
        world:LeaveCombat()
        visibility = 0
        assert(core.Lifecycle.SetSystemWantedOff("unitframes", true))
        assert(visibility == 0 and not overlay:IsShown(), "stop rewrote a hidden overlay")
    end
    function room.CheckDetached(duringOff)
        local frame, uf = room.frame, core.UF
        local preview = core.PublicGlobals.MSUF_ApplyArenaUnitframePreviewState
        local function set(enabled)
            conf.enabled = enabled
            uf.Config.Refresh()
            uf.Apply("arena")
            room.Settle()
        end
        preview(true)
        set(false)
        preview(false)
        if duringOff then room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS") end
        assert(frame._msufDisabledByConfig and not uf.attachedFrames[frame], "arena was not detached")
        preview(true)
        set(true)
        preview(false)
        room.Settle()
        local function check()
            assert(not frame._msufArenaPrepForced and not frame._msufArenaPrepLabel, "detached prep retained")
            assert(not frame._msufUnitWatched and not frame._msufVisibilityExpr and not frame:IsShown(), "detached visibility restored")
            assert(not uf.attachedFrames[frame] and not frame._msufActiveElements.LoadConditions, "detached element restored")
            assert(not core.PublicGlobals.MSUF_ArenaPrepVisibilityCount, "detached visibility requested")
        end
        check()
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        check()
        room.Engage()
        live.arena1 = true
        room.Fire("ARENA_OPPONENT_UPDATE", "arena1", "seen")
        check()
    end
    function room.CheckFailedRegen(variant, busLast, requeue)
        local runtime, variants = core.ProfileRuntime, core.ProfileVariants
        if variant then
            local db = env.MSUF_DB
            db.profileVariants = assert(variants.ValidateForProfile(db, { version = 1, entries = {
                { name = "Test", conditions = { manual = true }, patch = { { path = { "general", "darkMode" }, value = true } } }
            } }))
            variants.ResolveCurrent()
        else
            assert(core.Require("MSUF_CopyProfile", "arena test")("Default", "Next"))
        end
        world:EnterCombat()
        if variant then
            assert(variants.SetManual("Test"))
            variants.RequestApply("PROFILE_VARIANT_HOTKEY", true)
        else
            assert(env.MSUF_SwitchProfile("Next"))
        end
        if busLast then DeliverArenaLast() end
        local owner = busLast and core.Castbars.Config or core.EditModeController
        local key = busLast and "Invalidate" or "RefreshAfterHistoryRestore"
        local original, run, errors = owner[key], core.RunEach, 0
        owner[key] = function()
            owner[key] = original
            if requeue then
                world:EnterCombat()
                runtime.Apply("PROFILE_APPLY", false)
            end
            error("profile callback failure")
        end
        -- Model the client's error delivery for the failed turn and the event itself.
        local function deliver(callback, ...)
            local ok, err = pcall(callback, ...)
            if not ok then
                assert(tostring(err):find("profile callback failure", 1, true), err)
                errors = errors + 1
            end
        end
        core.RunEach = function(list, callback, ...)
            for k, value in next, list do deliver(callback, k, value, ...) end
        end
        deliver(world.LeaveCombat, world)
        core.RunEach = run
        assert(errors == 1, "callback failures reported: " .. errors)
        if requeue then
            assert(runtime.HasPendingApply() and runtime.regenPending, "new apply lost during failed regen")
            world:LeaveCombat()
        end
        assert(not runtime.HasPendingApply() and not variants.regenPending, "profile still queued")
        runtime.Apply("PROFILE_APPLY", false)
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        room.CheckPrep()
        room.Engage()
        room.Seen()
        room.Expect("after a failed queued apply")
        assert(not runtime.regenPending and not runtime.resumeArenaPrep, "stale regen owner")
    end
    function room.CheckVariant(switch, busLast, partial)
        local variants, db = core.ProfileVariants, env.MSUF_DB
        local selectVariant = OffVariant(variants, db)
        if switch then assert(core.Require("MSUF_CopyProfile", "arena test")("Default", "Next")) end
        selectVariant("Off")
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        local before = reads
        assert(room.frame._msufVariantOff and not room.frame._msufArenaPrepForced, "variant did not release prep")
        local refresh, compiled = core.UF.Config.RefreshUnit, 0
        core.UF.Config.RefreshUnit = function(unit, ...)
            if unit and unit:match("^arena") then compiled = compiled + 1 end
            return refresh(unit, ...)
        end
        if delegate or switch then
            world:EnterCombat()
            displays = 0
            if switch then
                env.MSUF_GlobalDB.profiles.Next.profileVariants = nil
                assert(env.MSUF_SwitchProfile("Next"))
                conf = env.MSUF_DB.arena
            else
                local regen = core.EventBus.handlers.PLAYER_REGEN_ENABLED
                local list = regen.list
                selectVariant(nil)
                for i = 1, 4 do variants.RequestApply("PROFILE_VARIANT_CONTEXT") end
                assert(list == regen.list, "variant queue copied the shared subscriptions")
            end
            assert(room.frame._msufVariantOff and reads == before, "combat rebuilt the arena")
            if busLast then DeliverArenaLast() end
            if switch == "interrupted" then
                InterruptRegen(true)
                assert(env.InCombatLockdown() and reads == before, "interrupted profile consumed prep")
                DeliverArenaLast()
            end
            local apply = partial and FailSlot("arena2")
            world:LeaveCombat()
            room.Settle()
            if partial then
                assert(core.UF.frames.arena2._msufVariantOff and reads == before, "paint before all slots returned")
                core.UF.ApplySpec = apply
                DeliverArenaLast()
                world:EnterCombat()
                world:LeaveCombat()
                room.Settle()
            end
        else
            selectVariant(nil)
        end
        core.UF.Config.RefreshUnit = refresh
        if not switch then assert(compiled == 0, "prep recompiled the newly applied arena specs") end
        if delegate then assert(displays == count, "display delegate calls: " .. displays) end
        for i = 1, count do
            local frame = core.UF.frames["arena" .. i]
            assert(frame.hpBar:GetValue() == 1 and frame._msufVisibilityExpr:find("[nocombat] show", 1, true), "incomplete prep bar")
            assert(frame._msufArenaPrepLabel:IsShown() and not frame._msufVariantOff, "slot still held")
        end
        assert(reads == before + 1 and core.PublicGlobals.MSUF_ArenaPrepVisibilityCount == count, "variant did not reseed prep once")
        room.CheckPrep()
        assert(core.UF.frames.arena2._msufArenaPrepForced and not core.UF.frames.arena3._msufArenaPrepForced, "wrong prep slots")
        core.UF.Apply("arena")
        room.Settle()
        assert(reads == before + 1, "ordinary apply queried the roster")
    end
    function room.CheckHandoff()
        local frame, sync = room.frame, core.PublicGlobals.MSUF_ArenaMatch_SyncPrepDisplay
        local text, force = frame.nameText, frame.ForceUpdate
        local setShown, writes = text.SetShown, 0
        text.SetShown = function(self, shown)
            writes = writes + 1
            setShown(self, shown)
        end
        local function transition(mode)
            live.arena1 = true
            core.UFText.UpdateName(frame, "UNIT_NAME_UPDATE", "arena1")
            assert(not text:IsShown(), "identity exposed the name in prep")
            writes = 0
            sync()
            assert(writes == 1, mode .. " name visibility writes: " .. writes)
            room.Expect(mode)
            sync()
            assert(writes == 1, "repeated handoff")
        end
        frame.ForceUpdate = nil
        transition("without ForceUpdate")
        live.arena1 = nil
        sync()
        frame.ForceUpdate = function() return false end
        transition("with a skipped ForceUpdate")
        frame.ForceUpdate = force
        live.arena1 = nil
        sync()
        transition("with synchronous ForceUpdate")
        live.arena1 = nil
        sync()
        world:EnterCombat()
        frame.ForceUpdate = function() error("full handoff in combat") end
        transition("in combat")
        frame.ForceUpdate, text.SetShown = force, setShown
        world:LeaveCombat()
        room.Settle()
        room.Expect("after handoff and regen")
    end
    function room.Restyle()
        local frame, before = room.frame, reads
        local text = assert(frame._msufArenaPrepLabel)
        if showName then
            core.PublicGlobals.MSUF_ApplyArenaUnitframePreviewState(true)
            assert(frame._msufArenaPreviewForced, "arena page did not open")
            room.CheckPrep()
        end
        local font, size = text:GetFont()
        assert(size == 14 and select(4, text:GetPoint(1)) == 7, "wrong initial prep layout")
        local r, g, b = text:GetTextColor()
        env.MSUF_DB.general.fontKey = "MORPHEUS"
        conf.nameFontSize, conf.nameOffsetX = 23, 37
        core.UF.Config.Refresh()
        core.UF.Apply("arena")
        room.Settle()
        room.CheckPrep()
        assert(reads == before and frame._msufArenaPrepLabel == text, "layout rebuilt preparation")
        local newFont, newSize = text:GetFont()
        assert(newSize == 23 and select(4, text:GetPoint(1)) == 37, label .. "stale prep size or offset")
        assert(newFont ~= font and newFont == frame.MSUFSpec.font, label .. "stale prep font")
        local nr, ng, nb = text:GetTextColor()
        assert(r == nr and g == ng and b == nb, "restyling changed the spec color")
        if showName then
            core.PublicGlobals.MSUF_ApplyArenaUnitframePreviewState(false)
            room.Settle()
            room.CheckPrep()
        end
        if cold then assert(not frame.nameText, "restyling created a disabled live name") end
    end
    function room.Recolor(scope)
        local menu = core.MSUF2
        local invoke = menu.UnitEditorRows.ScopedInvoker("editorFontScope", scope)
        local opacity = menu.GlobalFontsParts.Rows.opacity
        local picker = menu.Widgets.EditorNameColorTarget(scope, invoke)
        local frame, before = room.frame, reads
        local text = assert(frame._msufArenaPrepLabel)
        local r, g, b = text:GetTextColor()
        local writes, setColor = 0, text.SetTextColor
        text.SetTextColor = function(self, ...)
            writes = writes + 1
            setColor(self, ...)
        end
        local function check(red, green, blue, alpha)
            room.Settle()
            room.CheckPrep()
            local nr, ng, nb, na = text:GetTextColor()
            assert(text == frame._msufArenaPrepLabel and frame.MSUFSpec.textColor.a == alpha, "wrong prep label or settings")
            assert(na == alpha, label .. scope .. " stale prep opacity " .. na)
            assert(nr == red and ng == green and nb == blue, label .. scope .. " stale prep color " .. nr)
        end
        assert(invoke(opacity.enabled))
        for _, alpha in ipairs({ .70, .85 }) do
            invoke(opacity.set, alpha)
            check(r, g, b, alpha)
        end
        invoke(opacity.set, 1)
        check(r, g, b, 1)
        invoke(opacity.set, .85)
        picker.setRGB(.25, .52, .43)
        check(.25, .52, .43, .85)
        invoke(opacity.set, 1)
        check(.25, .52, .43, 1)
        for _, red in ipairs({ .31, .64 }) do
            picker.setRGB(red, .52, .43)
            check(red, .52, .43, 1)
        end
        assert(before == reads, "color change queried the roster")
        writes = 0
        conf.nameOffsetX = conf.nameOffsetX + 1
        core.UF.Config.Refresh()
        core.UF.Apply("arena")
        check(.64, .52, .43, 1)
        assert(select(4, text:GetPoint(1)) == conf.nameOffsetX and writes == 0, "moving the spec repainted it: " .. writes)
        conf.nameFontSize = conf.nameFontSize + 1
        core.UF.Config.Refresh()
        core.UF.Apply("arena")
        check(.64, .52, .43, 1)
        assert(writes == 1, "font change must restore the final spec color once")
        writes = 0
        core.ApplyService.RequestFonts("MSUF2_FONT_TEXT_ALPHA", scope)
        room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        check(.64, .52, .43, 1)
        assert(writes == 0, "unchanged prep color repainted")
        text.SetTextColor = setColor
        invoke(menu.GlobalPage.FontTextColorModeSetFor, scope, "name", "DEFAULT")
        local base = frame.MSUFSpec.textColor
        check(base.r, base.g, base.b, 1)
        invoke(menu.GlobalPage.FontTextColorModeSetFor, scope, "name", "CLASS")
        check(r, g, b, 1)
    end
    function room.Toggle()
        showName = not showName
        conf.showName = showName
        core.UF.Config.Refresh()
        core.UF.Apply("arena")
        room.Settle()
        room.CheckPrep()
    end
    function room.Repeats()
        local text = room.frame._msufArenaPrepText
        local setShown, before, writes = text.SetShown, reads, 0
        text.SetShown = function(self, shown)
            writes = writes + 1
            setShown(self, shown)
        end
        for i = 1, 10 do world:FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "seen") end
        text.SetShown = setShown
        assert(writes == 0, "repeated prep visibility write")
        assert(before == reads, "opponent updates keep polling after handoff")
    end
    if login then return room end
    if cold and delegate then
        count = Secrets.New("number")
        local finish = Secrets.Watch(world.root .. "/MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_ArenaMatch.lua", { strict = true })
        core.PublicGlobals.MSUF_ArenaMatch_SyncPrepDisplay()
        local errors = finish()
        assert(#errors == 0, table.concat(errors, "\n"))
        assert(not room.frame._msufArenaPrepForced, "secret count forced a slot")
        count = 2
    end
    if deferred then world:EnterCombat() end
    room.Fire("PLAYER_ENTERING_WORLD", false, false)
    room.Fire("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
    if deferred then
        assert(not room.frame._msufArenaPrepForced and not room.frame._msufArenaPrepText, "prep built in combat")
        world:LeaveCombat()
        room.Settle()
    end
    room.CheckPrep()
    if delegate and (cold or deferred) then room.CheckDelegates() end
    return room
end

local function CheckLateGroupStop(queued)
    local room = Room(false, true)
    local core = room.world.core
    local uf, pub = core.UF, core.PublicGlobals
    room.Settle()
    room.env.MSUF_DB.gf_party = { anchorToFrame = "LateGroupFrame" }
    local calls = 0
    core.GF.RefreshHeaderLayout = function()
        calls = calls + 1
        if calls == 1 then return false, false end
        return true, true
    end
    assert(pub.MSUF_ScheduleLateAnchorReanchor(true))
    room.Settle()
    local late = assert(pub.MSUF_LateAnchorReanchorState)
    local driver = assert(uf.Factory.deferredDriver)
    local function armed() return driver:IsEventRegistered("PLAYER_REGEN_ENABLED") end
    assert(calls == 1 and late.failed and not late.pending and armed() and next(uf.pendingApply), "missing group failure")
    if queued then assert(pub.MSUF_ScheduleLateAnchorReanchor(true) and late.pending) end
    assert(core.Lifecycle.SetSystemWantedOff("unitframes", true))
    assert(not next(uf.pendingApply) and armed() ~= queued, "wrong group replay owner after stop")
    if not queued then
        room.world:EnterCombat()
        room.world:LeaveCombat()
    end
    assert(late.pending and not armed(), "queued group replay retained the combat driver")
    room.Settle()
    assert(calls == 2 and not late.failed and not late.pending and not armed(), "lost or repeated late group replay")
end

Room(false, RETAIL, false, true, nil, { value = 42, max = 100 }).CheckHealth()
Room(true, false, false, false, nil, { value = 420, max = 1000 }).CheckHealth()
if RETAIL then
    Room(false, true, false, true, "recovery").CheckInterruptedSpawn(true)
    CheckLateGroupStop(false)
    CheckLateGroupStop(true)
    Room(false, true, false, true, "recovery").CheckInterruptedSpawn(false)
end
for _, mode in ipairs({ "first", "last", "retry", "seen", "world", "off" }) do
    Room(false, RETAIL, false, true, mode).CheckUnseenLogin()
end
Room(false, RETAIL).CheckStealth()
Room(false, RETAIL).CheckStealth(true)
Room(false, RETAIL).CheckFailedRegen(true, false, true)
for _, variant in ipairs({ false, true }) do
    for _, last in ipairs({ false, true }) do
        Room(last, RETAIL, false, true).CheckFailedRegen(variant, last)
    end
end
for _, order in ipairs({ "first", "last", "partial", "arena2", "target" }) do
    Room(order == "last", RETAIL, false, true, order).CheckLogin()
end
for _, delegate in ipairs(RETAIL and { true, false } or { false }) do
    Room(true, delegate).CheckLockdown()
    Room(true, delegate).CheckDetached(true)
    Room(false, delegate).CheckDetached(false)
    Room(true, delegate).CheckHandoff()
    local cold = Room(false, delegate, true)
    cold.Restyle()
    cold.Recolor("shared")
    cold.Toggle()
    cold.Toggle()
    cold.CheckVariant(false, true)
    if delegate then
        Room(false, true, true).CheckVariant(true, false, true)
        Room(false, true, true).CheckVariant("interrupted")
    end
    for _, last in ipairs({ true, false }) do
        local switched = Room(not last, delegate, last)
        switched.CheckVariant(true, last)
        switched.Engage()
        switched.Seen()
        switched.Expect("after a full profile switch")
    end
    cold.Engage()
    cold.Seen()
    cold.Expect("after switching the name off again")
    local deferred = Room(false, delegate, false, true)
    deferred.Restyle()
    deferred.Recolor("arena")
    deferred.world:EnterCombat()
    deferred.Engage()
    deferred.Seen()
    deferred.Expect("after deferred prep")
    deferred.Repeats()
    deferred.world:LeaveCombat()
    deferred.Settle()
    deferred.Expect("after deferred prep and regen")
    for _, showName in ipairs({ true, false }) do
        local room = Room(showName, delegate)
        room.Restyle()
        room.Recolor("arena")
        room.Engage()
        room.Seen()
        room.Expect("at match start")
        room.world:EnterCombat()
        room.frame:Hide()
        room.frame:Show()
        room.Settle()
        room.Expect("after hiding and showing again in combat")
        room.world:LeaveCombat()
        room.Settle()
        room.Expect("after that combat")

        room = Room(showName, delegate)
        room.world:EnterCombat()
        room.frame:Hide() -- the preparation driver only shows out of combat
        room.Engage()
        room.Seen()
        room.Expect("when the match starts in combat")
        room.Repeats()
        room.world:LeaveCombat()
        room.Settle()
        room.Expect("after the combat the match started in")
    end
end
print("arena_prep_name_smoke: OK (" .. flavor .. ")")
