-- A player channel ends by its stop event or by the manager's duration and
-- hard-stop checks. The time-text countdown is a local estimate: it must not
-- hide a channel the client still reports, whatever it was seeded with.
local root = assert(arg[1], "repository root missing"):gsub("\\", "/"):gsub("/$", "")
local World = assert(loadfile(root .. "/tools/tests/castbar_secret_world.lua"))()
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local function NewWorld(preciseOffset, noNativeText, settings, playerClass)
    local world = World.New(root, { flavor = arg[2], playerClass = playerClass, setup = function(env, w)
        if noNativeText then env.C_DurationUtil.CreateDurationTextBinding = nil end
        if preciseOffset then
            env.GetTimePreciseSec = function() return w.clock + preciseOffset end
        end
    end })
    world.core.Require("MSUF_EnsureDB", "channel countdown test")(true)
    local general = world.env.MSUF_DB.general
    general.showGCDBar = false
    general.showPlayerCastTime = true
    for key, value in pairs(settings or {}) do general[key] = value end
    world.core.Require("MSUF_Castbars_OnSettingsChanged", "channel countdown test")()
    world:Advance(0.5)
    for index = #world.errors, 1, -1 do world.errors[index] = nil end
    -- Readable cast times: only they give the countdown a plain end time.
    world.secretCasts = false
    return world, assert(world.core.Castbars.Frames.Get("player"))
end

local function Fire(world, frame, event, id)
    world:Fire(frame, event, world:Payload(event, "player", id))
end

local function Running(frame, label)
    Check(frame:IsShown() and frame.MSUF_castActive == true and frame.MSUF_isChanneled == true,
        label .. ": the running channel lost its bar")
end

-- UnitCastingInfo uses GetTime for its timestamps. A precise clock with a
-- different origin must neither end a running cast nor delay its completion.
for _, offset in ipairs({ 3.5, -3.5 }) do
    local world, frame = NewWorld(offset, true)
    world:StartCast("player", "Test cast", 3, 503)
    Fire(world, frame, "UNIT_SPELLCAST_START", 503)
    world:Advance(0.5)
    Check(frame:IsShown() and frame.MSUF_castActive, "running cast disappeared with clock offset " .. offset)
    local remaining = tonumber(frame.timeText.text)
    Check(remaining and remaining > 2.3 and remaining < 2.7,
        "cast countdown with clock offset " .. offset .. ": " .. tostring(remaining))
    world.casting.player = nil
    world:Advance(3)
    Check(not frame:IsShown(), "finished cast kept its bar with clock offset " .. offset)
    Check(#world.errors == 0, "offset cast: " .. table.concat(world.errors, " | "))
end

-- The precise clock runs ahead of GetTime() by more than the channel lasts, so
-- the bar must still follow the channel until its stop event.
for _, offset in ipairs({ 3.5, 60 }) do
    local label = "precise clock +" .. offset .. "s"
    local world, frame = NewWorld(offset)
    world:StartChannel("player", "Test channel", 3, 500)
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 500)
    Running(frame, label .. " at start")
    world:Advance(0.2)
    Running(frame, label .. " after 0.2s")
    world:Advance(2.6)
    Running(frame, label .. " after 2.8s")
    world.channeling.player = nil
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_STOP", 500)
    world:Advance(0.5)
    Check(not frame:IsShown(), label .. ": the stop event left the bar")
    Check(#world.errors == 0, label .. ": " .. table.concat(world.errors, " | "))
end

-- A countdown that runs out early hands the frame to the manager's duration
-- path, which keeps the time text and still ends a channel without its event.
do
    local world, frame = NewWorld()
    world:StartChannel("player", "Test channel", 3, 501)
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 501)
    frame._msufRemaining = 0.01
    world:Advance(0.5)
    Running(frame, "drained countdown")
    local shownTime = tonumber(frame.timeText.text)
    Check(shownTime and shownTime > 2 and shownTime < 3, "drained countdown: time text shows "
        .. tostring(frame.timeText.text))
    world:Advance(2.3)
    Running(frame, "drained countdown after 2.8s")
    world.channeling.player = nil
    world:Advance(1.5)
    Check(not frame:IsShown(), "a channel without its stop event kept the bar")
    Check(#world.errors == 0, "drained countdown: " .. table.concat(world.errors, " | "))
end

-- A channel that ran its full time ends promptly even when no stop event
-- arrives and the client still reports it: the duration object reads zero.
do
    local world, frame = NewWorld()
    world:StartChannel("player", "Test channel", 3, 502)
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 502)
    world:Advance(2.9)
    Running(frame, "full channel after 2.9s")
    world:Advance(0.5)
    Check(not frame:IsShown(), "a finished channel without its stop event kept the bar past 3.4s")
    Check(#world.errors == 0, "full channel: " .. table.concat(world.errors, " | "))
end

do
    local world, frame = NewWorld(nil, true, { castbarPlayerTimeFormat = "ELAPSED_MAX" })
    world:StartChannel("player", "Elapsed channel", 6, 507)
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 507)
    world:Advance(0.35)
    Check(frame.timeText:GetText() == "0.3 / 6.0", "channel lost elapsed/total format: " .. tostring(frame.timeText:GetText()))
    world.channeling.player = nil
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_STOP", 507)
    world:Advance(0.5)
    world:StartChannel("player", "Replacement", 4, 508)
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 508)
    world:Advance(0.35)
    Check(frame.timeText:GetText() == "0.3 / 4.0", "previous channel total survived reuse")
    Check(#world.errors == 0, table.concat(world.errors, " | "))
end

do
    local reference
    for _, textOn in ipairs({ false, true }) do
        local world, frame = NewWorld(nil, true, { showPlayerCastTime = textOn, castbarShowGlow = true })
        world:StartChannel("player", "Glowing channel", 6, 509)
        Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 509)
        world:Advance(3.05)
        local alpha = assert(frame.statusBar._msufGlowOverlay):GetAlpha()
        Check(alpha > 0.2 and alpha < 0.3, "missing halfway channel glow: " .. tostring(alpha))
        if textOn then Check(math.abs(alpha - reference) < 0.05, "time text changed channel glow") end
        reference = alpha
        Check(#world.errors == 0, table.concat(world.errors, " | "))
    end
end

do
    local world, frame = NewWorld(nil, true)
    local active = world.core.Castbars.Manager.CastbarManager.active
    world:StartChannel("player", "Parent hide", 6, 510)
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_START", 510)
    world:Advance(0.35)
    local first = frame.timeText:GetText()
    local hide = assert(frame:GetScript("OnHide"))
    hide(frame) -- UIParent hides a child without changing its local shown flag.
    Check(frame:IsShown() and active[frame], "parent hide unregistered an active castbar")
    world:Advance(2)
    Check(frame.timeText:GetText() ~= first, "countdown froze across parent hide")
    hide(frame)
    world.channeling.player = nil
    Fire(world, frame, "UNIT_SPELLCAST_CHANNEL_STOP", 510)
    world:Advance(0.5)
    Check(not active[frame] and not frame:IsShown(), "channel stop during parent hide left the manager running")
    world:StartCast("player", "Direct hide", 3, 511)
    Fire(world, frame, "UNIT_SPELLCAST_START", 511)
    Check(active[frame], "explicit hide fixture")
    frame:Hide()
    Check(not active[frame], "explicit hide retained the manager")
    Check(#world.errors == 0, table.concat(world.errors, " | "))
end

local function HiddenInterrupt(kind)
    local world, frame = NewWorld(nil, true, nil, kind == "empower" and "EVOKER" or "MAGE")
    local cb = world.core.Castbars
    world.env.MSUF_DB.player.showInterrupt = false
    cb.Config.Invalidate()
    if kind == "cast" then
        world:StartCast("player", "Fireball", 4, 512)
        Fire(world, frame, "UNIT_SPELLCAST_START", 512)
    else
        local empower = kind == "empower"
        world:StartChannel("player", "Channel", 4, 512, { empowered = empower })
        Fire(world, frame, empower and "UNIT_SPELLCAST_EMPOWER_START" or "UNIT_SPELLCAST_CHANNEL_START", 512)
    end
    world:Advance(0.35)
    local active = cb.Manager.CastbarManager.active
    assert(frame:GetScript("OnHide"))(frame)
    Check(frame:IsShown() and active[frame], kind .. " lost its driver on parent hide")
    -- A locally hidden child gets no second OnHide while UIParent is invisible.
    function frame:Hide() self.shown = false end
    world.casting.player, world.channeling.player = nil, nil
    local event = "UNIT_SPELLCAST_INTERRUPTED"
    world:Fire(frame, event, world:Payload(event, "player", 512, true))
    Check(not active[frame] and not frame:IsShown(), kind .. " interrupt under hidden parent retained the manager")
    Check(#world.errors == 0, table.concat(world.errors, " | "))
end
HiddenInterrupt("cast")
HiddenInterrupt("channel")
if not arg[2] or arg[2] == "Mainline" then HiddenInterrupt("empower") end

print("player_channel_local_countdown_smoke: " .. checks .. " checks passed")
