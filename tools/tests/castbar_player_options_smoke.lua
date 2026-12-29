local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Forever"
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local checks, rankReads = 0, 0
local function Check(value, message)
    assert(value, flavor .. ": " .. message)
    checks = checks + 1
end
local world = World.New(root, { flavor = flavor, setup = function(env)
    if flavor == "Mainline" then
        env.GetBuildInfo = function() return "12.2.0", "71269", "Dec 3 2026", 120200 end
        env.C_DurationUtil.CreateManualClock = function()
            return { SetTime = function(clock, time) clock.time = time end }
        end
        local createDuration = env.C_DurationUtil.CreateDuration
        env.C_DurationUtil.CreateDuration = function()
            local duration = createDuration()
            function duration:SetClock(clock) self.manualClock = clock end
            return duration
        end
    end
    env.UnitShouldDisplaySpellTargetName = function(unit) return unit ~= "player" end
    env.C_Spell.GetSpellSubtext = function(id)
        assert(not env.issecretvalue(id), "secret spell ID passed to rank API")
        rankReads = rankReads + 1
        return id == 133 and "Rank 4" or "Passive"
    end
end })
local C, env = world.core.Castbars, world.env
-- Bind the active profile before setting options in either fixture world.
world.core.PublicGlobals.MSUF_InitProfiles()
world.core.Require("MSUF_EnsureDB", "castbar player options test")(true)
local g = env.MSUF_DB.general
g.showGCDBar, g.castbarShowPushback = false, false
g.castbarFadeEnabled, g.castbarPlayerShowSpellRank, g.castbarPlayerShowTargetName = true, true, true
g.castbarLatencyR, g.castbarLatencyG, g.castbarLatencyB, g.castbarLatencyA = .2, .4, .6, .7
world.core.Require("MSUF_Castbars_OnSettingsChanged", "castbar player options test")()
world:Advance(.5)
g = env.MSUF_DB.general
for i = #world.errors, 1, -1 do world.errors[i] = nil end
world.secretCasts = false
local player = assert(C.Frames.Get("player"))
local stopWatch = world:Watch({
    root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_PlayerCastbarRuntime.lua",
    root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_CastbarUtils.lua",
    root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_CastbarStyle.lua",
    root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Alpha.lua",
})
local function Cast(guid, name, id, seconds)
    id = id or 133
    world:Fire(player, "UNIT_SPELLCAST_SENT", "player", name, guid, id)
    world:StartCast("player", "Healing spell", seconds or 10, 101, { spellID = id, guid = guid })
    world:Fire(player, "UNIT_SPELLCAST_START", "player", guid, id, 101)
end
Cast("Cast-A", "First recipient")
Check(player.castTargetText and player.castTargetText.text == "First recipient", "actual player spell recipient missing")
local ranked = flavor == "Forever" or flavor == "TBC" or flavor == "Vanilla"
Check(player.castText.text == (ranked and "Healing spell (Rank 4)" or "Healing spell"), "rank capability or text wrong")
Check(rankReads == (ranked and 1 or 0), "rank queried on unsupported client")
Check(player:GetAlpha() < 1, "fade-in did not start")
world:Advance(.06)
Check(player:GetAlpha() > 0 and player:GetAlpha() < 1, "fade-in has no intermediate opacity")
world:Advance(.4)
Check(player:GetAlpha() == 1, "fade-in never settled")
local zone = player.latencyBar.colorTexture
Check(zone and zone[1] == .2 and zone[2] == .4 and zone[3] == .6 and zone[4] == .7, "latency RGBA not painted")
C.Player.UpdateTargetText(player)
Check(player.castTargetText.text == "First recipient", "target lost on cold refresh")
local previousText = player.castText.text
world.casting.player = nil
C.Runtime:Stop(player, "STOPPED")
Check(player.MSUF_castActive == false and player:IsShown(), "soft stop did not release runtime before fade")
Check(player.castText.text == previousText, "fade-out lost cast text")
world:Advance(.06)
Check(player:GetAlpha() > 0 and player:GetAlpha() < 1, "fade-out has no intermediate opacity")
local alpha, velocity = player:GetAlpha(), player._msufFadeDriver.velocity
Cast("Cast-B", "Second recipient")
Check(player:GetAlpha() == alpha and player._msufFadeDriver.velocity == velocity, "re-cast lost spring position or velocity")
Check(player.castTargetText.text == "Second recipient", "previous recipient leaked into next cast")
world:Advance(.5)
Check(player:IsShown() and player:GetAlpha() == 1, "stale fade completion hid new cast")
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Queued recipient", "Queued", 133)
world:StartCast("player", "Different cast", 10, 102, { spellID = 133, castID = "Different" })
world:Fire(player, "UNIT_SPELLCAST_START", "player", "Different", 133, 102)
Check(not player.castTargetText:IsShown(), "mismatching queued SENT recipient leaked")
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Expired recipient", "Expired", 133)
world:Advance(2.1)
world:StartCast("player", "Expired cast", 10, 103, { spellID = 133, castID = "Expired" })
world:Fire(player, "UNIT_SPELLCAST_START", "player", "Expired", 133, 103)
Check(not player.castTargetText:IsShown(), "expired SENT recipient leaked")
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Superseded recipient", "Superseded", 133)
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Latest recipient", world.Secrets.New("string"), 133)
world:StartCast("player", "Latest cast", 10, 107, { spellID = 133, castID = "Latest" })
world:Fire(player, "UNIT_SPELLCAST_START", "player", "Latest", 133, 107)
Check(player.castTargetText.text == "Latest recipient", "a superseded public GUID overrode the newest restricted SENT")
g.castbarPlayerShowSpellRank = false
C.Config.Compile("style")
C.Utils.RefreshCastbarSpellNameText(player)
Check(not player.castText.text:find("Rank", 1, true), "rank toggle did not remove the suffix")
g.castbarPlayerShowSpellRank = true
C.Config.Compile("style")
C.Utils.RefreshCastbarSpellNameText(player)
Check(not ranked or player.castText.text:find("Rank 4", 1, true), "mid-cast rank toggle did not acquire the current rank")
Cast("Passive", "Recipient", 999)
Check(not player.castText.text:find("Passive", 1, true), "non-rank spell subtext displayed")
if ranked then
    C.Utils.CapturePlayerSpellRank(player, 133, nil, "vehicle")
    Check(player._msufPlayerCastRank == nil, "vehicle cast retained a player spell rank")
end
local secretName = world.Secrets.New("string")
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", secretName, "Secret-name", 133)
world:StartCast("player", "Secret target cast", 10, 104, { castID = "Secret-name" })
world:Fire(player, "UNIT_SPELLCAST_START", "player", "Secret-name", 133, 104)
Check(world.Secrets.IsSecret(player.castTargetText.text), "secret recipient did not reach native text sink")
world.casting.player = nil
C.Runtime:Stop(player, "STOPPED")
world:Advance(.5)
Check(not player:IsShown() and player.castText.text == "", "fade-out did not hide and clean content")
Cast("Completion", "Recipient", 133, .25)
world:Advance(.3)
Check(not player.MSUF_castActive and player:IsShown(), "natural completion bypassed the fade tail")
world.casting.player = nil
world:Advance(.5)
Check(not player:IsShown(), "natural completion fade did not finish")

local function StartChannel(guid, name, barID, spellID)
    world:StartChannel("player", name, 10, barID, { spellID = spellID or 999 })
    world:Fire(player, "UNIT_SPELLCAST_CHANNEL_START", "player", guid, 133, barID)
end

-- The visible channel can report a different, unranked spell ID from the
-- event that started it. The SENT target and rank belong to that same cast.
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Channel recipient", "Ranked-channel", 133)
StartChannel("Ranked-channel", "Ranked channel", 110)
local rankedChannelText = ranked and "Ranked channel (Rank 4)" or "Ranked channel"
Check(player.MSUF_isChanneled == true, "channel start did not activate the channel")
Check(player.castTargetText:IsShown() and player.castTargetText.text == "Channel recipient", "channel target missing")
Check(player.castText.text == rankedChannelText, "channel ignored the rank from its start event")
local channelRankReads = rankReads
world:Fire(player, "UNIT_SPELLCAST_CHANNEL_UPDATE", "player", "Ranked-channel", 133, 110)
Check(player.castTargetText.text == "Channel recipient", "channel update lost the recipient")
Check(player.castText.text == rankedChannelText, "channel update lost the rank")
Check(rankReads == channelRankReads, "channel update repeated the rank lookup")

local function ChannelWithoutGUID(startGUID, barID)
    world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Identified recipient", "Pending-channel", 133)
    StartChannel(startGUID, "Identified channel", barID, 133)
    Check(player.castTargetText:IsShown() and player.castTargetText.text == "Identified recipient",
        "channel with an empty or missing start GUID lost its matching SENT recipient")
end
ChannelWithoutGUID(nil, 111)
ChannelWithoutGUID("", 112)

world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Failed recipient", "Failed-channel", 133)
world:Fire(player, "UNIT_SPELLCAST_FAILED", "player", "Failed-channel", 133)
world:StartChannel("player", "Channel after failure", 10, 118, { spellID = 133 })
world:Fire(player, "UNIT_SPELLCAST_CHANNEL_START", "player", "", 133, 118)
Check(not player.castTargetText:IsShown(), "channel reused a recipient from a failed request")

world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Unrelated queued recipient", "Queued-channel", 133)
StartChannel("Current-channel", "Unrelated channel", 113, 133)
Check(not player.castTargetText:IsShown(), "a distinct channel GUID reused the queued recipient for the same spell ID")
world.channeling.player = nil
Cast("Cast-to-channel", "Initial cast recipient")
world.casting.player = nil
StartChannel("Cast-to-channel", "Continued channel", 114)
Check(player.castTargetText:IsShown() and player.castTargetText.text == "Initial cast recipient",
    "cast-to-channel transition lost the recipient for the same GUID")

world.channeling.player = nil
Cast("Previous-cast", "Previous recipient", 999)
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "New channel recipient", "Overlapping-channel", 133)
StartChannel("Overlapping-channel", "Overlapping channel", 115)
Check(player.MSUF_isChanneled == false and player.castTargetText.text == "Previous recipient",
    "early CHANNEL_START applied new details to the previous cast")
world.casting.player = nil
world:Fire(player, "UNIT_SPELLCAST_CHANNEL_UPDATE", "player", "Overlapping-channel", 133, 115)
Check(player.MSUF_isChanneled == true and player.castTargetText.text == "New channel recipient",
    "CHANNEL_UPDATE did not restore the queued details when the previous cast cleared")
Check(player.castText.text == (ranked and "Overlapping channel (Rank 4)" or "Overlapping channel"),
    "CHANNEL_UPDATE did not restore the queued rank after overlap")

world.channeling.player = nil
Cast("Cast-stop-to-channel", "Recipient before STOP")
world.casting.player = nil
world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Cast-stop-to-channel", 133, 101)
Check(player.MSUF_castActive == false, "stop-to-channel fixture did not stop the initial cast")
StartChannel("Cast-stop-to-channel", "Channel after STOP", 116)
Check(player.MSUF_isChanneled == true and player.castTargetText.text == "Recipient before STOP",
    "channel start after STOP lost the recipient for the same GUID")

world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Unnumbered recipient", "No-bar-ID", 133)
StartChannel("No-bar-ID", "Unnumbered channel", nil)
local unnumberedChannelText = ranked and "Unnumbered channel (Rank 4)" or "Unnumbered channel"
Check(player.castText.text == unnumberedChannelText, "channel without a bar ID did not acquire the rank")
world:Fire(player, "UNIT_SPELLCAST_CHANNEL_UPDATE", "player", "No-bar-ID", 133)
Check(player.castText.text == unnumberedChannelText and player.castTargetText.text == "Unnumbered recipient",
    "channel update without a bar ID lost the rank or recipient")

if flavor == "Forever" then
    local function Penance(effectID, barID, parentBarID)
        world:Broadcast("UNIT_SPELLCAST_SENT", "player", "Penance recipient", "Penance request", 402174)
        if parentBarID then
            world:Broadcast("UNIT_SPELLCAST_SUCCEEDED", "player", "Penance request", 402174, parentBarID)
        end
        world:StartChannel("player", "Penance", 3, barID, { spellID = effectID })
        world:Broadcast("UNIT_SPELLCAST_CHANNEL_START", "player", nil, effectID, barID)
    end
    Penance(402261, 121)
    Check(player.castTargetText:IsShown() and player.castTargetText.text == "Penance recipient",
        "Penance damage variant lost a matching sent recipient without a channel GUID")
    Penance(402277, 122)
    Check(player.castTargetText:IsShown() and player.castTargetText.text == "Penance recipient",
        "Penance healing variant lost a matching sent recipient without a channel GUID")
    Penance(1240734, 123)
    Check(not player.castTargetText:IsShown(), "Penance reused a recipient from a different spell rank")
    Penance(402277, 129, 130)
    Check(player.castTargetText:IsShown() and player.castTargetText.text == "Penance recipient",
        "Penance lost its recipient when the request was confirmed on a different parent bar")
end

local function ChannelWithSuccess(beforeStart, barID, confirmedBarID)
    local requestGUID = "Channel request " .. barID
    local channelGUID = "Channel effect " .. barID
    world:Broadcast("UNIT_SPELLCAST_SENT", "player", "Confirmed recipient " .. barID, requestGUID, 133)
    world:StartChannel("player", "Channel using a different spell ID", 10, barID, { spellID = 999 })
    if beforeStart then
        world:Broadcast("UNIT_SPELLCAST_SUCCEEDED", "player", requestGUID, 133, confirmedBarID)
    end
    world:Broadcast("UNIT_SPELLCAST_CHANNEL_START", "player", channelGUID, 999, barID)
    if not beforeStart then
        Check(not player.castTargetText:IsShown(), "an unmatched channel inherited an unconfirmed recipient")
        world:Broadcast("UNIT_SPELLCAST_SUCCEEDED", "player", requestGUID, 133, confirmedBarID)
    end
end

ChannelWithSuccess(true, 124, 124)
Check(player.castTargetText:IsShown() and player.castTargetText.text == "Confirmed recipient 124",
    "channel lost the recipient confirmed before start by its cast-bar ID")
ChannelWithSuccess(false, 125, 125)
Check(player.castTargetText:IsShown() and player.castTargetText.text == "Confirmed recipient 125",
    "channel lost the recipient confirmed after start by its cast-bar ID")
ChannelWithSuccess(true, 126, 127)
Check(not player.castTargetText:IsShown(), "channel reused another bar's confirmed recipient")
ChannelWithSuccess(false, 128, 127)
Check(not player.castTargetText:IsShown(), "late confirmation changed a different active channel")

local applySettings = world.core.Require("MSUF_Castbars_OnSettingsChanged", "castbar recipient registration test")
local sentPlayer, sentVehicle
local registerUnitEvent = player.RegisterUnitEvent
function player:RegisterUnitEvent(event, first, second, ...)
    if event == "UNIT_SPELLCAST_SENT" then sentPlayer, sentVehicle = first, second end
    return registerUnitEvent(self, event, first, second, ...)
end
g.castbarPlayerShowTargetName = false
local previousInterrupt = env.MSUF_DB.player.showInterrupt
env.MSUF_DB.player.showInterrupt = true
applySettings()
Check(player.events.UNIT_SPELLCAST_SUCCEEDED, "interrupt reconciliation needs success without target text")
env.MSUF_DB.player.showInterrupt = false
applySettings()
Check(player.events.UNIT_SPELLCAST_SENT and sentPlayer == "player" and sentVehicle == nil
    and not player.events.UNIT_SPELLCAST_SUCCEEDED, "target text listeners remained active beyond the player pickup listener")
do
    local savedPlayer = env.MSUF_DB.player
    env.MSUF_DB.player = nil
    C.Config.Compile()
    C.Player.SyncSuccessEvent(player, true)
    Check(player.events.UNIT_SPELLCAST_SUCCEEDED, "sparse profile lost the default interrupt listener")
    env.MSUF_DB.player = savedPlayer
    C.Config.Compile()
    C.Player.SyncSuccessEvent(player, true)
end
env.MSUF_DB.player.showInterrupt = previousInterrupt
g.castbarPlayerShowTargetName = true
applySettings()
Check(player.events.UNIT_SPELLCAST_SENT and sentPlayer == "player" and sentVehicle == "vehicle"
    and player.events.UNIT_SPELLCAST_SUCCEEDED, "enabling target text did not restore its event subscriptions")

world.channeling.player = nil
C.Runtime:Stop(player, "STOPPED")
world:Advance(.5)

if flavor == "Mainline" or flavor == "Forever" then
Cast("Before-empower", "Old empower recipient")
world:Advance(.5)
world.casting.player = nil
C.Runtime:Stop(player, "STOPPED")
world:Advance(.06)
world:Fire(player, "UNIT_SPELLCAST_SENT", "player", "Empower recipient", "Empower", 357208)
world:StartChannel("player", "Fire Breath", 1.2, 105, { empowered = true, spellID = 357208, castID = "Empower" })
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "Empower", 357208, 105)
Check(player.isEmpower == true, "re-cast cleanup erased new empower state")
Check(player.castTargetText:IsShown() and player.castTargetText.text == "Empower recipient", "empower recipient missing or stale")
world:Advance(.1)
Check(player.isEmpower == true and player:IsShown(), "empower state did not survive its first update")
world.channeling.player = nil
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "Empower", 357208, true, nil, 105)
Check(player:IsShown() and player._msufRetainedCast == true, "empower stop bypassed fade-out")
world:Advance(.06)
Check(player:GetAlpha() > 0 and player:GetAlpha() < 1, "empower fade-out has no intermediate opacity")
world:Advance(.5)
Check(not player:IsShown() and not player.castTargetText:IsShown(), "empower fade did not clean up")
Cast("Before-empower-recovery", "Old recovery recipient")
world:Advance(.5)
world.casting.player = nil
C.Runtime:Stop(player, "STOPPED")
world:Advance(.06)
world:StartChannel("player", "Recovered empower", 1.2, 106, { empowered = true, spellID = 357208 })
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_UPDATE", "player", "Recovered", 357208, 106)
Check(player.isEmpower == true, "empower recovery cleanup erased new empower state")
local visible = player.IsVisible
player.IsVisible = function() return false end
world.channeling.player = nil
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "Recovered", 357208, true, nil, 106)
player.IsVisible = visible
Check(not player.isEmpower, "hidden empower stop retained empower state")
Cast("After-hidden-empower", "New recipient")
Check(player.MSUF_castActive == true and not player.isEmpower, "normal cast blocked after hidden empower completion")
world.casting.player = nil
C.Runtime:Stop(player, "STOPPED")
world:Advance(.5)
Cast("Interrupted-before-empower", "Old recipient")
world.casting.player = nil
world:Fire(player, "UNIT_SPELLCAST_INTERRUPTED", "player", player._msufActiveCastGUID, 133, nil, 101)
Check(player.interruptFeedbackEndTime ~= nil, "interrupt-to-empower fixture did not interrupt")
world:StartChannel("player", "Empower after interrupt", 1.2, 108, { empowered = true, spellID = 357208 })
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "After-interrupt", 357208, 108)
Check(not player.interrupted and player.isEmpower == true, "new empower retained old interrupt state")
world.channeling.player = nil
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "After-interrupt", 357208, true, nil, 108)
world:Advance(.5)
Check(not player:IsShown(), "completed empower after interrupt remained visible")
-- Switched off during an empower, the bar never sees its STOP.
local function StartsAgain(label)
    Check(player.isEmpower == nil and not player:IsShown(), label .. " retained the empower state")
    Cast("After-off-cast", "Recipient")
    Check(player.MSUF_castActive == true and player:IsShown(), label .. " blocked the next normal cast")
    world.casting.player = nil
    C.Runtime:Stop(player, "STOPPED")
    world:Advance(.5)
    StartChannel("After-off-channel", "Channel after off", 117)
    Check(player.MSUF_isChanneled == true and player:IsShown(), label .. " blocked the next channel")
    world.channeling.player = nil
    C.Runtime:Stop(player, "STOPPED")
    world:Advance(.5)
end
world:StartChannel("player", "Empower while switching off", 1.2, 109, { empowered = true, spellID = 357208 })
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "Off", 357208, 109)
Check(player.isEmpower == true and player:IsShown(), "off/on fixture has no running empower")
g.enablePlayerCastbar = false
applySettings()
world.channeling.player = nil
world:Broadcast("UNIT_SPELLCAST_EMPOWER_STOP", "player", "Off", 357208, true, nil, 109)
g.enablePlayerCastbar = true
applySettings()
world:Advance(.5)
StartsAgain("switching the castbar off and on")
world:StartChannel("player", "Empower while disabled", 1.2, 119, { empowered = true, spellID = 357208 })
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "Disabled", 357208, 119)
local enabledForUnit = C.Bridge.IsCastbarEnabledForUnit
C.Bridge.IsCastbarEnabledForUnit = function() return false end
world.channeling.player = nil
world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "Disabled", 357208, true, nil, 119)
C.Bridge.IsCastbarEnabledForUnit = enabledForUnit
StartsAgain("an event on the disabled castbar")
end
Cast("Hard-hide", "Recipient")
player:Hide()
Check(not player._msufFadeDriver.active and player._msufFadeDriver.scripts.OnUpdate == nil, "hard hide left motion running")
Cast("Reduced", "Recipient")
g.reduceMotion = true
C.Config.Compile("style")
Check(player._msufFadeDriver.active, "reducing menu motion cancelled the active castbar fade")
g.reducedMotion = true
C.Config.Compile("style")
world:Advance(.1)
Check(player:GetAlpha() == 1 and not player._msufFadeDriver.active, "saved castbar motion override did not settle")
g.reduceMotion, g.reducedMotion = false, false
C.Config.Compile("style")
local target = C.Frames.Get("target") or C.Driver.CreateCastBar("MSUF_TargetCastBar", "target")
local unitFrame = env.CreateFrame("Frame")
unitFrame.MSUFUnitKey = "target"
world.core.UF.frames.target = unitFrame
if target then
    target:Hide()
    unitFrame._msufAlphaRangeActive, unitFrame._msufAlphaRangeHealthLayer = true, false
    unitFrame._msufRangeMul = .35
    C.Style.Fade.Show(target)
    world:Advance(.5)
    Check(math.abs(target:GetAlpha() - .35) < .001, "fade overrode out-of-range alpha")
    unitFrame._msufRangeBooleanActive = true
    unitFrame._msufRangeBooleanValue = world.Secrets.New("boolean")
    unitFrame._msufRangeBooleanOutAlpha = .35
    C.Style.Fade.Hide(target)
    world:Advance(.06)
    Check(world.Secrets.IsSecret(target.alphaBoolean), "secret range decision did not stay in a native sink")
    Check(target.alphaIfTrue > 0 and target.alphaIfTrue < 1
        and math.abs(target.alphaIfFalse - .35 * target.alphaIfTrue) < .001,
        "fade multiplier was not composed into both native range outcomes")
    unitFrame._msufRangeBooleanActive = false
    target._msufFocusKickSuppressed = true
    target:SetAlpha(0)
    C.Style.Fade.Hide(target)
    world:Advance(.06)
    C.Style.Fade.Show(target)
    world:Advance(.4)
    Check(target:GetAlpha() == 0, "fade overrode focus suppression")
    target._msufFocusKickSuppressed = nil
    target:Hide()
end
Check(target ~= nil, "range composition was not exercised")
env.MSUF_UnitEditModeActive = true
g.castbarPlayerShowSpellRank = false
C.Config.Compile("style")
do
    local timer, sound, kit, clock = env.C_Timer.NewTimer, env.PlaySound, env.SOUNDKIT, env.GetTime
    local now, fired, pending = 0, 0
    env.GetTime = function() return now end
    env.SOUNDKIT = { IG_MAINMENU_OPTION_CHECKBOX_ON = 1 }
    env.PlaySound = function(id) assert(id == 1); fired = fired + 1 end
    env.C_Timer.NewTimer = function(delay, fn)
        assert(not pending and delay > 0)
        pending = { when = now + delay, fn = fn, Cancel = function() pending = nil end }
        return pending
    end
    local f = { _msufActiveSpellID = 15407, MSUF_isChanneled = true, IsVisible = function() return true end }
    C.ChannelTicks.StartSound(f, 0, 3000)
    Check(not pending, "tick sound default")
    g.castbarChannelTickSound = true
    C.Config.Compile()
    C.ChannelTicks.StartSound(f, 0, 3000)
    while pending and fired < 10 do
        local tick = pending
        pending, now = nil, tick.when
        tick.fn()
    end
    Check(fired > 0 and fired <= 6 and math.abs(now - 3) < .001, "channel audio cadence")
    C.ChannelTicks.StartSound(f, 3000, 6000)
    C.ChannelTicks.StopSound(f)
    Check(not pending, "channel sound survived interruption")
    f._msufActiveSpellID = 999999
    C.ChannelTicks.StartSound(f, 3000, 6000)
    Check(not pending, "fallback markers made sounds")
    if flavor == "Forever" or flavor == "Mainline" then
        local first = flavor == "Forever"
        f._msufActiveSpellID = first and 402261 or 198013
        f._msufPlainTotal = 3
        fired, now = 0, 3
        C.ChannelTicks.StartSound(f, 3000, 6000, 31)
        C.ChannelTicks.StartSound(f, 3000, 6000, 31)
        Check(fired == (first and 1 or 0), "initial bolt missing or replayed on update")
        Check(pending and math.abs(pending.when - (first and 4.5 or 3.2)) < .001, "sound inherited the visual cap")
        if first then
            now = 3.25
            C.ChannelTicks.StartSound(f, 3100, 6000, 31)
            Check(fired == 1 and math.abs(pending.when - 4.55) < .001, "time correction replayed the initial bolt")
            local tick = pending
            pending, now = nil, tick.when
            tick.fn()
            C.ChannelTicks.StartSound(f, 3200, 6000, 31)
            Check(fired == 2 and math.abs(pending.when - 6) < .001, "time correction replayed a completed pulse")
        end
        while pending and fired < 20 do
            local tick = pending
            pending, now = nil, tick.when
            tick.fn()
        end
        Check(fired == (first and 3 or 15) and not pending, "audible channel pulse count")
        now, fired = 7, 0
        C.ChannelTicks.StartSound(f, 7000, 9750, 32)
        if first then
            Check(fired == 1, "new channel missed its initial bolt")
        else
            while pending and fired < 20 do
                local tick = pending
                pending, now = nil, tick.when
                tick.fn()
            end
            Check(fired == 13 and math.abs(now - 9.6) < .001, "partial period changed sound timing")
        end
        C.ChannelTicks.StopSound(f)
    end
    g.castbarChannelTickSound = false
    C.Config.Compile()
    env.C_Timer.NewTimer, env.PlaySound, env.SOUNDKIT, env.GetTime = timer, sound, kit, clock
end
local hideTicks = C.ChannelTicks.PlayerChannelHasteMarkers_Hide
local tickHides = 0
C.ChannelTicks.PlayerChannelHasteMarkers_Hide = function(...)
    tickHides = tickHides + 1
    return hideTicks(...)
end
local testPreview = C.Frames.playerPreview or player
testPreview._msufPlayerChannelTickRuntimeActive = true
C.Previews.SetPlayerCastbarTestMode(true, true)
Check(testPreview.MSUF_testMode == true, "player test preview did not start")
testPreview.latencyText = testPreview.statusBar:CreateFontString(nil, "OVERLAY")
testPreview.latencyText:Show()
Check(tickHides == 1, "player test cast did not clear kicked-channel tick markers")
C.ChannelTicks.PlayerChannelHasteMarkers_Hide = hideTicks
g.castbarPlayerShowSpellRank = true
C.Config.Compile("style")
C.Utils.RefreshCastbarSpellNameText(testPreview)
Check(not ranked or testPreview.castText.text:find("Rank 4", 1, true), "running player test preview did not acquire rank")
C.Previews.SetPlayerCastbarTestMode(false, true)
Check(testPreview == player and testPreview.MSUF_testMode == nil, "a test on the live player castbar did not stop")
Check(not testPreview.latencyText:IsShown(), "stopped test cast retained latency text")
env.MSUF_UnitEditModeActive = false
-- Leaving Edit Mode during a real cast: the disable call must not paint the preview onto the live bar.
g.castbarPlayerPreviewEnabled = false
Cast("Cast-Exit", "Exit recipient")
world:Advance(.06)
local liveText, liveMin, liveMax = player.castText.text, player.statusBar:GetMinMaxValues()
Check(player.MSUF_testMode == nil and liveText:find("Healing spell", 1, true), "exit fixture has no live cast")
C.Previews.SetPlayerCastbarTestMode(false, true)
local exitMin, exitMax = player.statusBar:GetMinMaxValues()
Check(player.castText.text == liveText and exitMin == liveMin and exitMax == liveMax,
    "leaving Edit Mode painted the preview onto a live cast: " .. tostring(player.castText.text))
world.casting.player = nil
world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Cast-Exit", 133, 101)
world:Advance(.5)
if world.core.Client.IsRetail then
    -- A queued instant lands inside the last cast's fade-out: its GCD bar takes the shown bar over.
    g.showGCDBar = true
    applySettings()
    local gcdDriver = assert(world:Named("MSUF_GCDBarDriver"))
    for _, restricted in ipairs({ false, true }) do
        world.secretCooldowns = restricted
        Cast("Before-instant", "Recipient")
        world:Advance(.5)
        world.casting.player = nil
        world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Before-instant", 133, 101)
        world:Advance(.025)
        Check(C.Style.Fade.IsFadingOut(player), "fade-to-GCD fixture is not fading")
        world.cooldowns[61304] = { startTime = world.clock, total = 1.5 }
        world:Fire(gcdDriver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1449)
        local label = player.castText.text
        world:Advance(1)
        Check(player._msufGCDActive == true and player:IsShown() and player:GetAlpha() == 1,
            "the last cast's fade-out hid a running GCD bar")
        Check(label:find("1449", 1, true) and player.castText.text == label, "the last cast's fade-out cleared the GCD text")
        world:Advance(1)
        Check(not player:IsShown(), "the GCD bar outlived its GCD")
    end
    g.showGCDBar = false
    applySettings()
end
-- The attached GCD bar shares the player's bar with the casts before it.
g.showGCDBar, g.castbarFadeEnabled = true, false
applySettings()
world.secretCooldowns = false
local gcdDriver = assert(world:Named("MSUF_GCDBarDriver"))
local function Instant()
    world.cooldowns[61304] = { startTime = world.clock, total = 1.5 }
    world:Fire(gcdDriver, "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 1449)
end
local function GCDBarShown()
    return player:IsShown() and player._msufGCDActive == true and player.castText.text:find("1449", 1, true) ~= nil
end
local updateGCDColor = C.Player.PlayerCastbar_UpdateColorForInterruptible
local gcdInterruptibility, gcdColorCalls
gcdColorCalls = 0
C.Player.PlayerCastbar_UpdateColorForInterruptible = function(frame)
    gcdColorCalls = gcdColorCalls + 1
    gcdInterruptibility = frame.isNotInterruptible
    return updateGCDColor(frame)
end
world:StartCast("player", "Blocked cast", 2, 101,
    { spellID = 133, guid = "Cast-NotInterruptible", notInterruptible = true })
world:Fire(player, "UNIT_SPELLCAST_START", "player", "Cast-NotInterruptible", 133, 101)
Check(player.isNotInterruptible == true, "non-interruptible cast precondition was not established")
world.casting.player = nil
world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Cast-NotInterruptible", 133, 101)
world:Advance(.5)
Check(player.isNotInterruptible == nil, "stopped cast retained its GCD interrupt color")
gcdInterruptibility, gcdColorCalls = nil, 0
Instant()
Check(gcdColorCalls > 0 and gcdInterruptibility ~= true,
    "instant GCD kept the prior cast's not-interruptible color")
C.Player.PlayerCastbar_UpdateColorForInterruptible = updateGCDColor
world:Advance(1.5)
do
    -- No other end of a cast may color the GCD bar after it: a fade-out, an interrupt by movement, an empowered cast.
    local override, plain = g.playerCastbarOverrideEnabled, nil
    local function CheckGCDColor(case)
        world:Advance(1.5)
        Instant()
        local bar = player.statusBar
        local color = bar._msufLastColorR .. "/" .. bar._msufLastColorG .. "/" .. bar._msufLastColorB
        plain = plain or color
        Check(player._msufGCDActive == true and color == plain, "the GCD bar after " .. case .. " has the color " .. color)
        world:Advance(1.5)
    end
    g.playerCastbarOverrideEnabled = false
    C.Player.SetSpellColors("357208:0000FF")
    for _, fade in ipairs({ false, true }) do
        g.castbarFadeEnabled = fade
        applySettings()
        CheckGCDColor("no cast")
        for _, event in ipairs({ "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED" }) do
            world:StartCast("player", "Blocked cast", 2, 101, { spellID = 133, guid = "Blocked", notInterruptible = true })
            world:Fire(player, "UNIT_SPELLCAST_START", "player", "Blocked", 133, 101)
            world.casting.player = nil
            local bar = event == "UNIT_SPELLCAST_STOP" and 101 or nil
            world:Fire(player, event, "player", "Blocked", 133, bar, 101)
            CheckGCDColor("a blocked cast that ended with " .. event)
        end
        if flavor == "Mainline" or flavor == "Forever" then
            world:StartChannel("player", "Blocked empower", 1.2, 120, { empowered = true, spellID = 357208, notInterruptible = true })
            world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "Empower", 357208, 120)
            world.channeling.player = nil
            world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "Empower", 357208, true, nil, 120)
            CheckGCDColor("an empowered cast")
        end
    end
    C.Player.SetSpellColors("")
    g.playerCastbarOverrideEnabled, g.castbarFadeEnabled = override, false
    applySettings()
end
local function Kick(stopFirst)
    Cast("Kicked", "Kicked recipient")
    world:Advance(.5)
    world.casting.player = nil
    if stopFirst then world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Kicked", 133, 101) end
    world:Fire(player, "UNIT_SPELLCAST_INTERRUPTED", "player", "Kicked", 133, "Creature-0-1", 101)
    if not stopFirst then world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Kicked", 133, 101) end
end
local hold = C.Utils.GetInterruptFeedbackDuration()
for _, stopFirst in ipairs({ false, true }) do
    Kick(stopFirst)
    local feedback = player.castText.text
    Check(player:IsShown() and player.interruptFeedbackEndTime == world.clock + hold, "kick fixture shows no interrupt feedback")
    world:Advance(hold / 2)
    Instant()
    Check(player:IsShown() and player.castText.text == feedback, "an instant replaced the interrupt feedback")
    world:Advance(hold / 2 + .05)
    Check(not player:IsShown(), "the interrupt feedback outlived its time")
    Instant()
    world:Advance(1)
    Check(GCDBarShown(), "an instant after the interrupt feedback has no GCD bar")
    world:Advance(1)
end
-- A gathering cast can start inside the GCD of an instant; that GCD ends during the cast's interrupt feedback.
Instant()
world:Advance(.9)
Kick()
local feedback = player.castText.text
world:Advance(hold / 2)
Check(player:IsShown() and player.castText.text == feedback, "the end of an earlier GCD took the interrupt feedback away")
world:Advance(hold)
-- The feedback is over by the clock, but its hide runs later in the same frame.
Kick()
world:Advance(hold / 2)
world.clock = player.interruptFeedbackEndTime
Instant()
world:Advance(1)
Check(GCDBarShown(), "the end of the interrupt feedback hid a running GCD bar")
world:Advance(1)
Check(not player:IsShown(), "the GCD bar after an interrupt outlived its GCD")
if flavor == "Mainline" or flavor == "Forever" then
    -- An empowered cast replaces long feedback, whose hide is still due when a later GCD bar runs.
    g.castbarInterruptFeedbackDuration = 2
    applySettings()
    Kick()
    world:StartChannel("player", "Empower after a kick", 1.2, 120, { empowered = true, spellID = 357208 })
    world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "After-kick", 357208, 120)
    world:Advance(.5)
    world.channeling.player = nil
    world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "After-kick", 357208, true, nil, 120)
    world:Advance(.7)
    Instant()
    world:Advance(1)
    Check(GCDBarShown(), "feedback that an empowered cast had replaced hid a running GCD bar")
    world:Advance(1)
    g.castbarInterruptFeedbackDuration = hold
end
do
    -- The GCD bar and an empowered cast show nothing of the cast before them.
    local applyWidth = world.core.Require("MSUF_ApplyCastbarUnitAndSync", "castbar player options test")
    local function ChangeWidth()
        g.castbarPlayerBarWidth = g.castbarPlayerBarWidth + 30
        applyWidth("player")
        -- The client reports the new size, the test frames do not.
        player.scripts.OnSizeChanged(player, player:GetWidth(), player:GetHeight())
    end
    local function ShownTicks()
        local shown = 0
        for _, marker in ipairs(player._msufPlayerChannelHasteMarkers or {}) do
            if marker:IsShown() then shown = shown + 1 end
        end
        return shown
    end
    local function CheckCast(recipient, isChannel)
        Check(player.castTargetText:IsShown() and player.castTargetText.text == recipient, recipient .. " is not on the castbar")
        Check(player.latencyText:IsShown() and player.latencyBar:IsShown() == g.castbarShowLatency, recipient .. ": wrong latency")
        Check((ShownTicks() > 0) == isChannel, recipient .. ": wrong tick lines")
    end
    local function CheckOwnContent(bar)
        Check(not player.latencyText:IsShown(), bar .. " shows the latency text of the cast before it")
        Check(not player.castTargetText:IsShown(), bar .. " shows the target of the cast before it")
        Check(ShownTicks() == 0, bar .. " shows the tick lines of the channel before it")
        Check(not player.latencyBar:IsShown(), bar .. " shows the latency zone of the cast before it")
        ChangeWidth()
        Check(not player.latencyBar:IsShown(), bar .. " shows the latency zone of the cast before it after a width change")
    end
    local function FinishedCast()
        Cast("Finished", "Finished recipient")
        CheckCast("Finished recipient", false)
        world:Advance(.5)
        world.casting.player = nil
        world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Finished", 133, 101)
    end
    -- The client can still report an interrupt by movement after the cast has succeeded.
    local function LateInterrupt()
        Cast("Late", "Late recipient")
        world:Advance(.5)
        world.casting.player = nil
        world:Fire(player, "UNIT_SPELLCAST_SUCCEEDED", "player", "Late", 133, 101)
        world:Fire(player, "UNIT_SPELLCAST_INTERRUPTED", "player", "Late", 133, nil, 101)
        world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Late", 133, 101)
    end
    local function RunningChannel(recipient)
        world:Fire(player, "UNIT_SPELLCAST_SENT", "player", recipient, "Channel-before", 133)
        StartChannel("Channel-before", "Channel before", 130)
        CheckCast(recipient, true)
        world:Advance(.5)
    end
    local function KickedChannel(earlierInterrupt)
        RunningChannel("Kicked channel recipient")
        if earlierInterrupt then earlierInterrupt() end
        world.channeling.player = nil
        world:Fire(player, "UNIT_SPELLCAST_CHANNEL_STOP", "player", "Channel-before", 133, "Creature-0-1", 130)
    end
    local width = g.castbarPlayerBarWidth
    g.castbarShowLatencyText, g.castbarShowChannelTicks = true, true
    g.castbarFadeEnabled, g.castbarShowLatency = false, true
    applySettings()
    KickedChannel()
    Check(player.MSUF_isChanneled == nil, "a kicked channel left channel state on the player bar")
    Instant()
    Check(ShownTicks() == 0, "the GCD bar shows tick lines from the kicked channel")
    ChangeWidth()
    Check(ShownTicks() == 0, "a castbar option change restored tick lines from the kicked channel on the GCD bar")
    world:Advance(1.5)
    for _, option in ipairs({ "zone and text", "fade", "text only" }) do
        g.castbarFadeEnabled, g.castbarShowLatency = option == "fade", option ~= "text only"
        applySettings()
        for _, case in ipairs({ { "a finished cast", FinishedCast }, { "a finished cast with a late interrupt", LateInterrupt },
            { "a kicked cast", Kick, true }, { "a kicked channel", KickedChannel, true } }) do
            case[2]()
            if case[3] then
                Check(player:IsShown() and player.interruptFeedbackEndTime ~= nil, "no feedback for " .. case[1])
                for _, state in ipairs({ "", " after a width change" }) do
                    Check(not player.latencyBar:IsShown(), "the feedback for " .. case[1] .. " shows its latency zone" .. state)
                    Check(not player.latencyText:IsShown(), "the feedback for " .. case[1] .. " shows its latency text" .. state)
                    ChangeWidth()
                end
            end
            world:Advance(hold + .5)
            Check(not player:IsShown(), case[1] .. " is still on the castbar")
            Instant()
            Check(GCDBarShown(), "an instant after " .. case[1] .. " has no GCD bar")
            CheckOwnContent("the GCD bar after " .. case[1])
            world:Advance(2)
        end
        if flavor == "Mainline" or flavor == "Forever" then
            for _, case in ipairs({ { "a finished cast", FinishedCast }, { "a running channel", RunningChannel, "Clipped channel recipient" } }) do
                case[2](case[3])
                world:StartChannel("player", "Empower after a cast", 1.2, 131, { empowered = true, spellID = 357208 })
                world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "Empower-after", 357208, 131)
                Check(player.isEmpower == true and player:IsShown(), "no empowered cast after " .. case[1])
                CheckOwnContent("an empowered cast after " .. case[1])
                world.channeling.player = nil
                world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "Empower-after", 357208, true, nil, 131)
                world:Advance(.5)
            end
        end
    end
    g.castbarShowLatency = true
    -- Without interrupt feedback a kick frees the bar at once, for the GCD bar too.
    env.MSUF_DB.player.showInterrupt = false
    applySettings()
    local function ChannelInterrupted()
        world:Fire(player, "UNIT_SPELLCAST_INTERRUPTED", "player", "Channel-before", 133, "Creature-0-1", 130)
    end
    for _, case in ipairs({ { "a kicked channel", KickedChannel }, { "a kicked cast", Kick },
        { "a kicked channel with an earlier INTERRUPTED", function() KickedChannel(ChannelInterrupted) end },
        { "a kicked channel with a later INTERRUPTED", function() KickedChannel() ChannelInterrupted() end } }) do
        case[2]()
        Check(not player:IsShown(), case[1] .. " is still on the castbar with the interrupt feedback off")
        for _ = 1, 2 do
            world:Advance(2)
            Instant()
            Check(GCDBarShown(), "with the interrupt feedback off an instant after " .. case[1] .. " has no GCD bar")
            CheckOwnContent("with the interrupt feedback off the GCD bar after " .. case[1])
        end
        world:Advance(2)
    end
    env.MSUF_DB.player.showInterrupt = previousInterrupt
    applySettings()
    Cast("Next", "Next recipient")
    CheckCast("Next recipient", false)
    local zoneWidth = player.latencyBar:GetWidth()
    ChangeWidth()
    Check(player.latencyBar:IsShown() and player.latencyBar:GetWidth() > zoneWidth, "the latency zone of a running cast ignores the new width")
    world.casting.player = nil
    world:Fire(player, "UNIT_SPELLCAST_STOP", "player", "Next", 133, 101)
    world:Advance(.5)
    g.castbarShowLatencyText, g.castbarShowChannelTicks, g.castbarPlayerBarWidth = false, false, width
end
g.showGCDBar, g.castbarFadeEnabled = false, true
applySettings()
if flavor == "Mainline" or flavor == "Forever" then
    g.castbarShowChannelTicks, g.castbarChannelTickSound = false, true
    C.Config.Compile()
    StartChannel("Audio-only", "Mind Flay", 132, 15407)
    Check(player._msufTickTimer and not player._msufPlayerChannelTickRuntimeActive, "audio-only channel did not start")
    world:StartChannel("player", "Fire Breath", 1.2, 133, { empowered = true, spellID = 357208 })
    world:Fire(player, "UNIT_SPELLCAST_EMPOWER_START", "player", "Empower-audio", 357208, 133)
    Check(player.isEmpower and not player._msufTickTimer, "empower inherited an audio-only timer")
    world.channeling.player = nil
    world:Fire(player, "UNIT_SPELLCAST_EMPOWER_STOP", "player", "Empower-audio", 357208, true, nil, 133)
    g.castbarChannelTickSound = false
    C.Config.Compile()
    world:Advance(.5)
end
local violations = stopWatch()
Check(#violations == 0, table.concat(violations, "\n"))
Check(#world.errors == 0, table.concat(world.errors, "\n"))
-- Exercise the readable fallback on clients without a native duration object.
local fallback = World.New(root, { flavor = flavor, setup = function(api)
    api.UnitCastingDuration, api.UnitChannelDuration = nil, nil
end })
fallback.core.PublicGlobals.MSUF_InitProfiles()
fallback.core.Require("MSUF_EnsureDB", "castbar fallback options test")(true)
fallback.env.MSUF_DB.general.castbarFadeEnabled = true
fallback.core.Require("MSUF_Castbars_OnSettingsChanged", "castbar fallback options test")()
fallback:Advance(.5)
fallback.secretCasts = false
local bar = assert(fallback.core.Castbars.Frames.Get("target"))
fallback:StartCast("target", "Old fallback cast", 4, 601)
fallback:Fire(bar, "UNIT_SPELLCAST_START", fallback:Payload("UNIT_SPELLCAST_START", "target", 601))
fallback:Advance(.5)
fallback.casting.target = nil
fallback.core.Castbars.Runtime:Stop(bar, "STOPPED")
fallback:Advance(.06)
local retained = bar.castText.text
bar:Cast()
Check(bar.castText.text == retained, "empty cast refresh erased the retained fade content")
fallback:StartCast("target", "New fallback cast", 4, 602)
fallback:Fire(bar, "UNIT_SPELLCAST_START", fallback:Payload("UNIT_SPELLCAST_START", "target", 602))
Check(bar:IsShown() and bar.castText.text == "New fallback cast", "fade cleanup erased the new fallback spell name")
if flavor == "Mainline" then
    world:Advance(.5)
    world.secretCasts = false
    local secret = newproxy(false)
    local isSecret = env.issecretvalue
    env.issecretvalue = function(value) return value == secret or isSecret(value) end
    local function Freeze(frame, guid, channel)
        local unit = frame.unit
        local event = channel and "UNIT_SPELLCAST_CHANNEL_START" or "UNIT_SPELLCAST_START"
        if channel then world:StartChannel(unit, guid, 4, 701)
        else world:StartCast(unit, guid, 4, 701) end
        world:Fire(frame, event, world:Payload(event, unit, 701))
        world:Advance(.06)
        local status, when = frame.statusBar, env.GetTime()
        local active, direction = assert(status._msufTimerDuration), status._msufTimerDirection
        local get, set, timer = status.GetValue, status.SetValue, status.SetTimerDuration
        active.secret = true
        function status:GetValue() return secret end
        function status:SetValue(value, ...)
            Check(not env.issecretvalue(value), "PTR fade wrote an untagged secret value")
            return set(self, value, ...)
        end
        local frozen
        function status:SetTimerDuration(duration, interpolation, actualDirection)
            Check(actualDirection == direction, "PTR fade changed the bar direction")
            frozen = duration
            return timer(self, duration, interpolation, actualDirection)
        end
        world.casting[unit], world.channeling[unit] = nil, nil
        C.Runtime:Stop(frame, "STOPPED")
        status.GetValue, status.SetValue, status.SetTimerDuration = get, set, timer
        Check(frame._msufRetainedCast and frame:IsShown(), "PTR protected cast did not start a fade")
        Check(frozen and frozen ~= active and frozen.secret and frozen.manualClock.time == when
            and frozen.startTime == active.startTime and frozen.total == active.total, "PTR did not freeze the native protected duration")
        return frozen
    end
    local a = Freeze(player, "Protected fade", false)
    local time = a.manualClock.time
    local b = Freeze(assert(C.Frames.Get("target")), "Protected channel fade", true)
    Check(a.manualClock ~= b.manualClock and a.manualClock.time == time, "two PTR fades shared a clock")
    world:Advance(.6)
    Check(not player:IsShown() and not C.Frames.Get("target"):IsShown(), "PTR protected fades failed to finish")
end
do
    -- An on-screen preview fills the way its live castbar does, idle or in a test cast, and follows the settings.
    env.MSUF_UnitEditModeActive = true
    g = env.MSUF_DB.general
    g.castbarPlayerPreviewEnabled = true
    local apply = world.core.Require("MSUF_ApplyAllCastbarsAndSync", "castbar player options test")
    local setTest = { player = C.Previews.SetPlayerCastbarTestMode, target = C.Previews.SetTargetCastbarTestMode }
    if flavor ~= "Vanilla" then setTest.focus = C.Previews.SetFocusCastbarTestMode end
    local function CheckDirection(state)
        for unit in pairs(setTest) do
            local bar = assert(C.Frames.Get(unit .. "Preview"), unit .. " has no preview").statusBar
            local reverse = (g.castbarFillDirection == "RTL") ~= (unit == "target" and g.castbarOpositeDirectionTarget == true)
            Check((bar:GetReverseFill() == true) == reverse, ("%s preview, %s, %s: wrong fill direction"):format(unit, state, g.castbarFillDirection))
        end
    end
    g.castbarFillDirection, g.castbarOpositeDirectionTarget = "RTL", false
    C.Config.Invalidate()
    C.Previews.UpdatePlayerCastbarPreview()
    CheckDirection("new")
    for _, running in ipairs({ false, true }) do
        for _, set in pairs(setTest) do set(running, true) end
        for _, case in ipairs({ { "LTR", false }, { "RTL", true }, { "LTR", true }, { "RTL", false } }) do
            g.castbarFillDirection, g.castbarOpositeDirectionTarget = case[1], case[2]
            C.Config.Invalidate()
            apply()
            CheckDirection(running and "test cast" or "idle")
        end
    end
    for _, set in pairs(setTest) do set(false, true) end
    env.MSUF_UnitEditModeActive = false
end
print("castbar_player_options_smoke " .. flavor .. ": " .. checks .. " checks passed")
