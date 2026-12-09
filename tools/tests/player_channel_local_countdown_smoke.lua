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

local function NewWorld(preciseOffset)
    local world = World.New(root, { setup = function(env, w)
        if preciseOffset then
            env.GetTimePreciseSec = function() return w.clock + preciseOffset end
        end
    end })
    world.core.Require("MSUF_EnsureDB", "channel countdown test")(true)
    local general = world.env.MSUF_DB.general
    general.showGCDBar = false
    general.showPlayerCastTime = true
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

-- The precise clock runs ahead of GetTime() by more than the channel lasts, so
-- the countdown is seeded at zero. The bar stays until the stop event.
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

print("player_channel_local_countdown_smoke: " .. checks .. " checks passed")
