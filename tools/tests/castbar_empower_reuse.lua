-- Real reset bodies; cast -> channel -> empower reuse, visual sinks and bounded cost.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local function Read(name)
    local f = assert(io.open(root .. "/MidnightSimpleUnitFrames/Castbars/" .. name, "rb"))
    local s = f:read("*a"):gsub("\r\n", "\n") f:close() return s
end
local utils, empower, manager = {}, {}, {}
local native = 0
local function Hide() native = native + 1 end
function manager.UnregisterCastbar() native = native + 1 end
local function SetText(_, _) native = native + 1 end
local u = Read("MSUF_CastbarUtils.lua")
local body = assert(u:match("local function ClearEmpowerState.-\nend\nUtils.ClearEmpowerState = ClearEmpowerState"))
local scalarBody = u:match("local function ClearEmpowerRuntime.-\nend\nUtils.ClearEmpowerRuntime = ClearEmpowerRuntime") or ""
local env = setmetatable({ Utils = utils, Manager = manager, Config = { fadeEnabled = false },
    Castbars = { Manager = manager }, SetTextIfChanged = SetText }, { __index = _G })
local fn = assert(loadstring(scalarBody .. "\n" .. body, "@empower-reset")) setfenv(fn, env)()
local e = Read("MSUF_CastbarEmpower.lua")
local playerBody = e:match("local function PlayerCastbarClearEmpower.-\nend\n")
if playerBody then
    local chunk = assert(loadstring(playerBody .. "return PlayerCastbarClearEmpower", "@player-reset"))
    setfenv(chunk, env) empower.Clear = chunk()
else
    assert(e:find("Empower.PlayerCastbar_ClearEmpower = Utils.ClearEmpowerState", 1, true), "player reset is not the shared owner")
    empower.Clear = utils.ClearEmpowerState
end
local fields = { "isEmpower", "empowerStartTime", "empowerStageEnds", "empowerTotalBase", "empowerTotalWithGrace",
    "empowerNextStage", "MSUF_empowerLayoutPending", "MSUF_wantsEmpower", "MSUF_empowerRetryCount",
    "MSUF_empowerRetryActive", "_msufEmpowerTotalNum", "_msufEmpowerStartNum", "_msufEmpowerBaseNum",
    "_msufEmpowerStageEndsNum", "_msufEmpowerMinMaxSet", "_msufEmpowerElapsed", "_msufEmpowerTimerDriven" }
local frame = { empowerTicks = { { Hide = Hide, MSUF_glow = { Hide = Hide }, MSUF_flash = { Hide = Hide } } },
    empowerSegments = { { Hide = Hide } }, timeText = {}, latencyBar = { Hide = Hide }, Hide = Hide,
    SetScript = function() native = native + 1 end }
for resetIndex, reset in ipairs({ utils.ClearEmpowerState, empower.Clear }) do
    for _ = 1, 20 do reset(frame, false) end
    local vm = 0
    debug.sethook(function()
        local s = debug.getinfo(2, "S").source
        if s == "@empower-reset" or s == "@player-reset" then vm = vm + 1 end
    end, "", 1)
    native = 0
    for _ = 1, 100 do reset(frame, false) end
    debug.sethook()
    local minimum = math.huge
    for _ = 1, 2 do
        collectgarbage("collect") collectgarbage("stop")
        local kb = collectgarbage("count")
        for _ = 1, 1000 do reset(frame, false) end
        minimum = math.min(minimum, collectgarbage("count") - kb)
        collectgarbage("restart")
    end
    print(string.format("empower %s: %.0f VM/reset, 4 native hides, %.3f KB/1000", resetIndex == 1 and "shared" or "player", vm / 100, minimum))
    assert(vm / 100 <= (resetIndex == 1 and 57 or 62), "reset exceeded original VM budget")
    assert(minimum <= 0.001, "reset allocated")
end
for _, kind in ipairs({ "cast", "channel", "empower" }) do
    for _, key in ipairs(fields) do frame[key] = 7 end
    frame.kind = kind
    empower.Clear(frame, false)
    for _, key in ipairs(fields) do assert(frame[key] == nil, kind .. " reuse retained " .. key) end
    assert(frame.kind == kind, "reset changed unrelated cast state")
end
native = 0
empower.Clear(frame, true)
assert(native == 9, "player hide sinks changed: " .. native)
assert(empower.Clear == utils.ClearEmpowerState, "two reset owners remain")
print("castbar_empower_reuse: PASS")

-- Exercise the real player event routes on the same frame, with plain and
-- restricted cast tuples. Timings belong to the existing runtime unchanged.
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
for _, secret in ipairs({ false, true }) do
    local world = World.New(root, { budget = true, playerClass = "EVOKER", flavor = arg[2] })
    local env = world.env
    -- Bind before setting options. Gameplay startup otherwise replaces the temporary DB.
    world.core.PublicGlobals.MSUF_InitProfiles()
    world.core.Require("MSUF_EnsureDB", "empower reuse test")(true)
    env.MSUF_DB.gameplay.enablePlayerTotems = false
    env.MSUF_DB.general.showGCDBar = false
    world.core.Require("MSUF_Castbars_OnSettingsChanged", "empower reuse test")()
    world:Advance(0.5)
    world.secretCasts = secret
    local player = assert(world.core.Castbars.Frames.Get("player"))
    local function Fire(event, id)
        assert(player.events[event], event .. " not registered")
        world:Broadcast(event, world:Payload(event, "player", id))
    end
    local watch = world:Watch(world:CastbarPaths())
    local function CheckLateUpdate(startID, updateID)
        local cast = world:StartCast("player", "Normal cast", 2, startID)
        Fire("UNIT_SPELLCAST_START", startID)
        assert(player:IsShown() and player.MSUF_castActive and player._msufActiveCastBarID == startID, "initial cast missing")
        cast.castBarID = 501
        Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", updateID)
        assert(not player.isEmpower and player._msufActiveCastBarID == 501,
            "late empower UPDATE " .. tostring(updateID) .. " took over normal cast 501")
        Fire("UNIT_SPELLCAST_EMPOWER_STOP", 500)
        assert(player:IsShown() and player.MSUF_castActive and not player.isEmpower and player._msufActiveCastBarID == 501,
            "late empower STOP cleared normal cast 501")
        world.casting.player = nil
        Fire("UNIT_SPELLCAST_STOP", 501)
        world:Advance(0.5)
        assert(not player:IsShown() and not player.MSUF_castActive and not player.isEmpower, "normal STOP left cast 501 on screen")
    end
    CheckLateUpdate(501, 500)
    CheckLateUpdate(501, nil)
    CheckLateUpdate(nil, 500)
    CheckLateUpdate(nil, nil)
    world:StartCast("player", "Living Flame", 2, nil)
    Fire("UNIT_SPELLCAST_START", nil)
    assert(player.MSUF_castActive and not player.isEmpower, "normal cast without ID was not active")
    Fire("UNIT_SPELLCAST_EMPOWER_STOP", nil)
    assert(player:IsShown() and player.MSUF_castActive and not player.isEmpower,
        "late ID-less empower STOP hid a normal cast")
    world.casting.player = nil
    Fire("UNIT_SPELLCAST_STOP", nil)
    world:Advance(0.5)
    world:StartChannel("player", "Channel", 3, 502)
    Fire("UNIT_SPELLCAST_CHANNEL_START", 502)
    assert(player:IsShown() and player.MSUF_isChanneled == true, "channel reuse missing")
    world.channeling.player = nil
    Fire("UNIT_SPELLCAST_CHANNEL_STOP", 502)
    world.core.HostAPI.SetPlayerSpellCastColors("357208:FF0000,357209:0000FF")
    local painted
    local setColor = player.statusBar.SetStatusBarColor
    function player.statusBar:SetStatusBarColor(red, green, blue, alpha)
        painted = { red, green, blue, alpha }
        return setColor(self, red, green, blue, alpha)
    end
    world:StartChannel("player", "Fire Breath", 1.2, 503,
        { empowered = true, spellID = 357208, notInterruptible = false })
    player.isNotInterruptible = true
    player._msufActiveSpellID = 133
    Fire("UNIT_SPELLCAST_EMPOWER_START", 503)
    assert(player:IsShown() and player.isEmpower == true and player._msufCountsDown == false,
        "empower reuse retained channel drain")
    assert(player.isNotInterruptible ~= true,
        "empower retained the previous cast's interruptibility")
    if not secret then
        assert(player._msufActiveSpellID == 357208,
            "empower did not store its spell colour identity")
        assert(painted and painted[1] == 1 and painted[2] == 0 and painted[3] == 0,
            "empower START did not use its spell color")
    end
    world:Advance(0.1)
    Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", 503)
    assert(player.isEmpower and player._msufActiveCastBarID == 503, "empower update lost the active cast")
    world:StartChannel("player", "Next Empower", 1.2, 504,
        { empowered = true, spellID = 357209, notInterruptible = true })
    player.isNotInterruptible = false
    player._msufActiveSpellID = 133
    painted = nil
    Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", 504)
    assert(player.isEmpower and player._msufActiveCastBarID == 504,
        "replacement empower UPDATE did not take ownership")
    if not secret then
        assert(player.isNotInterruptible == true,
            "replacement empower UPDATE retained the previous interruptibility")
        assert(player._msufActiveSpellID == 357209,
            "replacement empower UPDATE retained the previous spell color identity")
        assert(painted and painted[1] == 0 and painted[2] == 0 and painted[3] == 1,
            "replacement empower UPDATE did not use its spell color")
    end
    player.statusBar.SetStatusBarColor = setColor
    world.core.HostAPI.SetPlayerSpellCastColors("")
    world.channeling.player = nil
    Fire("UNIT_SPELLCAST_EMPOWER_STOP", 504)
    world:Advance(0.1)
    for _, key in ipairs(fields) do assert(player[key] == nil, "real empower stop retained " .. key) end
    -- An UPDATE without a live empowered cast is late. No STOP would end a bar that it opens.
    local function CheckUpdateAfterStop(interrupted, id)
        world:StartChannel("player", "Fire Breath", 1.2, id, { empowered = true, spellID = 357208 })
        Fire("UNIT_SPELLCAST_EMPOWER_START", id)
        world:Advance(0.1)
        world.channeling.player = nil
        world:Broadcast("UNIT_SPELLCAST_EMPOWER_STOP", world:Payload("UNIT_SPELLCAST_EMPOWER_STOP", "player", id, interrupted))
        local case = (interrupted and "kicked" or "completed") .. " empower " .. tostring(id)
        assert(player:IsShown() == interrupted, case .. ": the bar did not follow the STOP")
        Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", id)
        assert(player:IsShown() == interrupted and not player.isEmpower, case .. ": a late UPDATE put an empty empower on the bar")
        if interrupted then assert(player.castText:GetText() ~= "", case .. ": a late UPDATE wiped the interrupt text") end
        world:Advance(5)
        assert(not player:IsShown(), case .. ": the bar stays on screen while nothing is cast")
        world:StartCast("player", "Living Flame", 2, 508)
        Fire("UNIT_SPELLCAST_START", 508)
        assert(player:IsShown() and player.MSUF_castActive and not player.isEmpower, case .. ": the next cast is not on the bar")
        world.casting.player = nil
        Fire("UNIT_SPELLCAST_STOP", 508)
        world:Advance(0.5)
        assert(not player:IsShown(), case .. ": the next cast left its bar behind")
    end
    CheckUpdateAfterStop(false, 507)
    CheckUpdateAfterStop(true, 507)
    CheckUpdateAfterStop(false, nil)
    -- The UPDATE can also come just before the STOP. The bar may still fade out with the name of the spell.
    world:StartChannel("player", "Fire Breath", 1.2, 507, { empowered = true, spellID = 357208 })
    Fire("UNIT_SPELLCAST_EMPOWER_START", 507)
    world.channeling.player = nil
    Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", 507)
    assert(player:IsShown() and player.castText:GetText() ~= "", "an UPDATE of the ended empower wiped its name")
    Fire("UNIT_SPELLCAST_EMPOWER_STOP", 507)
    assert(not player:IsShown() and not player.isEmpower, "the ended empower ignored its STOP")
    -- The client may leave out every ID: the live cast alone says that it is no empower.
    world:StartCast("player", "Living Flame", 2, nil)
    Fire("UNIT_SPELLCAST_START", nil)
    Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", nil)
    assert(player.MSUF_castActive and not player.isEmpower, "late empower UPDATE took over a normal cast without an ID")
    world.casting.player = nil
    Fire("UNIT_SPELLCAST_STOP", nil)
    world:Advance(0.5)
    assert(not player:IsShown(), "a normal cast without an ID left its bar behind")
    -- A real empower can replace a normal cast before its START reaches the bar.
    local function CheckRecovery(startID, updateID)
        world:StartCast("player", "Next cast", 2, startID)
        Fire("UNIT_SPELLCAST_START", startID)
        assert(player:IsShown() and player.MSUF_castActive and not player.isEmpower, "post-empower cast missing")
        world.casting.player = nil
        world:StartChannel("player", "Fire Breath", 1.2, 505, { empowered = true, spellID = 357208 })
        Fire("UNIT_SPELLCAST_EMPOWER_UPDATE", updateID)
        assert(player:IsShown() and player.isEmpower and player._msufActiveCastBarID == 505 and player.empowerNextStage == 1,
            "first UPDATE failed to recover the new empower")
        world.channeling.player = nil
        Fire("UNIT_SPELLCAST_EMPOWER_STOP", 505)
        assert(not player.isEmpower, "recovered empower ignored its STOP")
    end
    CheckRecovery(504, 505)
    CheckRecovery(nil, nil)

    world:StartCast("player", "Next cast", 2, 504)
    Fire("UNIT_SPELLCAST_START", 504)
    assert(player:IsShown() and player.MSUF_castActive == true and not player.isEmpower, "post-empower cast missing")
    local function Switch(backend)
        world.core.Castbars.Backend.Set("player", backend, env.MSUF_DB.general)
        world.core.Require("MSUF_Castbars_OnSettingsChanged", "empower reuse test")()
    end
    world.casting.player = nil
    Fire("UNIT_SPELLCAST_STOP", 504)
    world:StartChannel("player", "Fire Breath", 3, 505, { empowered = true, spellID = 357208 })
    Fire("UNIT_SPELLCAST_EMPOWER_START", 505)
    assert(player.isEmpower, "second Empower did not start")
    Switch("HIDE")
    assert(not player:IsShown() and player.isEmpower == nil and not player._msufActiveCastBarID, "disabled bar retained Empower")
    world.channeling.player = nil
    Switch("MSUF")
    world:Advance(0.2)
    world:StartCast("player", "Living Flame", 2, 506)
    Fire("UNIT_SPELLCAST_START", 506)
    assert(player:IsShown() and player.MSUF_castActive and not player.isEmpower, "re-enabled player suppressed a normal cast")
    if not secret then assert(player.castText:GetText():find("Living Flame", 1, true), "old label survived Empower") end
    world.casting.player = nil
    Fire("UNIT_SPELLCAST_INTERRUPTED", 506)
    assert(player._msufPlayerInterruptHidePending, "interrupt feedback fixture")
    Switch("BLIZZARD")
    assert(not player._msufPlayerInterruptHidePending and not player._msufPlayerInterruptHideToken, "old interrupt callback armed")
    world:StartCast("player", "Blizzard-owned cast", 10, 507)
    world:Advance(6)
    assert(not player:IsShown(), "old feedback timer revived the disabled bar")
    local violations = watch()
    assert(#violations == 0, table.concat(violations, " | "))
    assert(#world.errors == 0, table.concat(world.errors, " | "))
end

-- UNIT_SPELLCAST_EMPOWER_UPDATE on a running empower must not re-blink
-- already-reached stages, while still blinking the next stage on boundary crossing.
do
    local world = World.New(root, { budget = true, playerClass = "EVOKER", setup = function(env)
        env.TotemFrame = env.CreateFrame("Frame", nil, env.UIParent)
    end })
    local env = world.env
    world.core.PublicGlobals.MSUF_InitProfiles()
    world.core.Require("MSUF_EnsureDB", "empower update blink test")(true)
    env.MSUF_DB.general.showGCDBar = false
    env.MSUF_DB.general.empowerStageBlink = true
    world.core.Require("MSUF_Castbars_OnSettingsChanged", "empower update blink test")()
    world:Advance(0.5)
    world.secretCasts = false
    local player = assert(world.core.Castbars.Frames.Get("player"))
    local zeroReads = 0
    env.GetUnitEmpowerStageDuration = function(_, idx)
        if idx == 0 then zeroReads = zeroReads + 1 end
        if idx >= 0 and idx <= 2 then return 400 end
        if idx == 3 then return 800 end
        return 0
    end
    world:StartChannel("player", "Fire Breath", 2.0, 520, { empowered = true, spellID = 357208 })
    world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", world:Payload("UNIT_SPELLCAST_EMPOWER_START", "player", 520))
    assert(player.empowerNextStage == 1, "empower did not start at stage 1")
    -- Advance past stages 1 and 2, before stage 3.
    local stageEnds = assert(player.empowerStageEnds, "empowerStageEnds missing")
    assert(#stageEnds >= 3, "expected at least 3 empower stages, got " .. #stageEnds)
    assert(zeroReads == 1, "first empower duration read twice")
    assert(player._msufEmpowerStageEndsNum == stageEnds, "empower copied its own plain timeline")
    local plays = { 0, 0, 0 }
    for idx = 1, 3 do
        local group = assert(player.empowerTicks[idx] and player.empowerTicks[idx].MSUF_flashGroup, "missing flashGroup " .. idx)
        local origPlay = group.Play
        group.Play = function(self, ...)
            plays[idx] = plays[idx] + 1
            return origPlay(self, ...)
        end
    end
    local tAfter2 = stageEnds[2] + (stageEnds[3] - stageEnds[2]) * 0.25
    world:Advance(tAfter2)
    assert(player.empowerNextStage == 3, "expected stage cursor at 3 after stage 2, got " .. tostring(player.empowerNextStage))
    assert(plays[1] == 1 and plays[2] == 1 and plays[3] == 0,
        ("expected initial blinks 1,1,0; got %d,%d,%d"):format(plays[1], plays[2], plays[3]))
    local stepMid = (stageEnds[3] - stageEnds[2]) * 0.25
    world:Advance(stepMid)
    world:Fire(player, "UNIT_SPELLCAST_EMPOWER_UPDATE", world:Payload("UNIT_SPELLCAST_EMPOWER_UPDATE", "player", 520))
    assert(zeroReads == 2 and player.empowerStageEnds ~= stageEnds
        and player._msufEmpowerStageEndsNum == player.empowerStageEnds, "continuation did not rebuild the timeline once")
    assert(player.empowerNextStage == 3,
        "continuation EMPOWER_UPDATE changed empowerNextStage to " .. tostring(player.empowerNextStage))
    assert(plays[1] == 1 and plays[2] == 1 and plays[3] == 0,
        ("continuation EMPOWER_UPDATE re-flashed stages: got %d,%d,%d"):format(plays[1], plays[2], plays[3]))
    -- Advancing past stage 3 blinks stage 3 exactly once.
    world:Advance((stageEnds[3] - (tAfter2 + stepMid)) + 0.1)
    assert(player.empowerNextStage == 4, "stage 3 did not advance after crossing boundary (cursor=" .. tostring(player.empowerNextStage) .. ")")
    assert(plays[1] == 1 and plays[2] == 1 and plays[3] == 1,
        ("expected final blinks 1,1,1; got %d,%d,%d"):format(plays[1], plays[2], plays[3]))
    local function Fire(event, id) world:Fire(player, event, world:Payload(event, "player", id)) end
    local update, stop = "UNIT_SPELLCAST_EMPOWER_UPDATE", "UNIT_SPELLCAST_EMPOWER_STOP"
    -- The next cast may first be observed on UPDATE, without the prior STOP or its own START.
    local nextCast = world:StartChannel("player", "Fire Breath", 2.0, 521, { empowered = true, spellID = 357208 })
    Fire(update, 521)
    assert(player.empowerNextStage == 1 and player._msufActiveCastBarID == 521,
        ("replacement kept cursor %s and ID %s"):format(tostring(player.empowerNextStage), tostring(player._msufActiveCastBarID)))
    world:Advance(player.empowerStageEnds[1] + 0.05)
    assert(plays[1] == 2 and plays[2] == 1 and plays[3] == 1, "replacement missed its first blink")
    Fire(update, 520)
    Fire(stop, 520)
    assert(player.isEmpower and player._msufActiveCastBarID == 521 and player.empowerNextStage == 2 and plays[1] == 2,
        "stale update or stop replaced the live empower")
    nextCast.castBarID = nil
    Fire(update, nil)
    assert(player._msufActiveCastBarID == 521 and player.empowerNextStage == 2 and plays[1] == 2,
        "missing optional IDs reset a continuing empower")
    world.channeling.player = nil
    Fire(stop, 521)
    assert(not player.isEmpower, "matching STOP did not end the replacement")

    -- A recovery UPDATE can also carry a stale event ID. The live sample decides.
    world:StartChannel("player", "Fire Breath", 2.0, 522, { empowered = true, spellID = 357208 })
    Fire(update, 521)
    assert(player.isEmpower and player._msufActiveCastBarID == 522 and player.empowerNextStage == 1,
        "recovery used a stale event ID over the current cast")
    world.channeling.player = nil
    Fire(stop, 522)
    assert(not player.isEmpower, "recovery ignored the matching STOP")

    local unnamed = world:StartChannel("player", "Fire Breath", 2.0, nil, { empowered = true, spellID = 357208 })
    Fire("UNIT_SPELLCAST_EMPOWER_START", nil)
    world:Advance(player.empowerStageEnds[1] + 0.05)
    local firstStagePlays = plays[1]
    unnamed.castBarID = 523
    Fire(update, 523)
    assert(player._msufActiveCastBarID == 523 and player.empowerNextStage == 2 and plays[1] == firstStagePlays,
        "first available ID re-flashed an unconfirmed replacement")
    world.channeling.player = nil
    Fire(stop, 523)
    -- An API without a count probes zero, then starts at one and stops at the first missing stage.
    env.GetUnitEmpowerStageCount = nil
    local reads = {}
    env.GetUnitEmpowerStageDuration = function(_, index)
        reads[#reads + 1] = index
        if index == 1 then return 250 end
        if index == 2 then return 500 end
        return 0
    end
    world:StartChannel("player", "Fire Breath", 2.0, 524, { empowered = true, spellID = 357208 })
    Fire("UNIT_SPELLCAST_EMPOWER_START", 524)
    local ends = player.empowerStageEnds
    assert(table.concat(reads, ",") == "0,1,2,3" and #ends == 2 and ends[1] == 0.25 and ends[2] == 0.75,
        "one-based empower stages without a count")
    world.channeling.player = nil
    Fire(stop, 524)
    assert(#world.errors == 0, table.concat(world.errors, " | "))
end

print("castbar_empower_reuse: real cast/channel/empower routes PASS")

-- An Empower that clips a channel within one frame takes the bar over: the channel's deferred stop never runs, and the
-- GCD bar of a later instant needs a bar without an owner.
local INSTANT = 362969
for index, takeover in ipairs({ "EMPOWER_START", "EMPOWER_UPDATE", "EMPOWER_START" }) do
    local fade = index == 3
    local case = takeover .. (fade and " with fade" or "")
    local world = World.New(root, { playerClass = "EVOKER", setup = function(g)
        g.GetBuildInfo = function() return "12.1.7", "71586", "", 120107 end
        g.GetSpellBaseCooldown = function(id) return 0, id == INSTANT and 1500 or 0 end
    end })
    world.core.PublicGlobals.MSUF_InitProfiles()
    world.core.Require("MSUF_EnsureDB", "empower reuse test")(true)
    world.env.MSUF_DB.gameplay.enablePlayerTotems = false
    local general = world.env.MSUF_DB.general
    general.showGCDBar, general.gcdBarDetached, general.castbarFadeEnabled = true, false, fade
    general.castbarPlayerShowTargetName = true
    world.core.Require("MSUF_Castbars_OnSettingsChanged", "empower reuse test")()
    world:Advance(0.5)
    local player, driver = world.core.Castbars.Frames.Get("player"), assert(world:Named("MSUF_GCDBarDriver"))
    local function Fire(kind, ...) world:Fire(player, "UNIT_SPELLCAST_" .. kind, "player", ...) end
    world:StartChannel("player", "Channel", 3, 601, { spellID = 356995 })
    Fire("CHANNEL_START", "C", 356995, 601)
    world:Advance(0.5)
    world.channeling.player = nil
    Fire("SENT", "Empower target", "E", 357208)
    Fire("CHANNEL_STOP", "C", 356995, nil, 601)
    world:StartChannel("player", "Empower", 2, 602, { empowered = true, spellID = 357208, castID = "E" })
    Fire(takeover, "E", 357208, 602)
    world:Advance(0.5)
    assert(player.isEmpower and player:IsShown(), case .. ": the Empower lost its bar")
    if takeover == "EMPOWER_START" then
        assert(player._msufPlayerTargetCaptured and player._msufPlayerCastTarget == "Empower target", case .. ": lost the Empower's target")
    end
    world.channeling.player = nil
    Fire("EMPOWER_STOP", "E", 357208, true, nil, 602)
    world:Advance(1)
    assert(player.MSUF_castActive ~= true and not player.MSUF_isChanneled and player._msufActiveCastUnit == nil
        and player._msufPlayerState.active ~= true, case .. ": the clipped channel still owns the bar")
    world.cooldowns[61304] = { startTime = world.clock, total = 1.5 }
    world:Fire(driver, "UNIT_SPELLCAST_SUCCEEDED", "player", "I", INSTANT, 603)
    world:Advance(0.5)
    assert(player._msufGCDActive and player:IsShown(), case .. ": no GCD bar after the Empower")
    assert(#world.errors == 0, table.concat(world.errors, " | "))
end
print("castbar_empower_reuse: Empower takeover of a channel PASS")
