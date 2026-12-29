-- <root> [measure] [runtimePath]: real five-client cast events and Utils contracts.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local measure = arg[2] == "measure"
local runtimePath = root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_CastbarRuntime.lua"
local path = arg[3] or runtimePath
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local ClientWorld = dofile(root .. "/tools/tests/client_world.lua")
local providers = { "CB_ApplyTexts", "GetCastbarCountsDown", "GetCastbarReverseFillForFrame" }
local function Load(world)
    local file = assert(io.open(path, "rb"))
    local source = file:read("*a")
    file:close()
    local chunk = assert(loadstring(source, "@" .. runtimePath))
    setfenv(chunk, world.env)
    chunk("MidnightSimpleUnitFrames", world.core)
end
-- Full-event baselines in L2: repeat CAST/CHANNEL 2178/2644 modern,
-- 2110/2171 Classic; distinct 2184/2650 modern, 2157/2173 Classic.
-- Reserve native timer storage before heap sampling. All actual timer calls,
-- their state, and the mock native text-formatting costs remain in the sample.
-- Lua 5.1 strings have the same payload but a 16- or 24-byte header. The
-- static >300 label needs no new timer strings. Distinct Classic casts
-- retain the ten suffixes and ten composed names.
-- The x86 limits below already charge the 16-byte header on every string.
string.rep("b", 129) -- Warm the calibration call before counting its payload.
collectgarbage("stop")
local stringBefore = collectgarbage("count")
local headerProbe = string.rep("q", 257)
local stringHeader = (collectgarbage("count") - stringBefore) * 1024 - #headerProbe - 1
collectgarbage("restart")
assert(stringHeader == 16 or stringHeader == 24, "unexpected Lua string header: " .. stringHeader)
-- Separate repeat and identity-change ceilings. Legacy has one initial
-- fill, modern keeps one duration read and one mandatory timer rebind.
local function Budget(world, label, fire, maxVM, maxKB, maxNatives, strings)
    for _ = 1, 30 do fire() end
    local vm = world:AddonInstructions(fire)
    local before = {}
    for key, value in pairs(world.counts) do before[key] = value end
    local timerCount = world.timerCount
    fire()
    local timersPerEvent = world.timerCount - timerCount
    local natives = 0
    for key, value in pairs(world.counts) do natives = natives + value - (before[key] or 0) end
    local minimum = math.huge
    for _ = 1, 2 do
        collectgarbage("collect")
        for _ = 1, 30 do fire() end
        if timersPerEvent > 0 then world:ReserveTimerEntries(1000 * timersPerEvent) end
        collectgarbage("stop")
        local kb = collectgarbage("count")
        for _ = 1, 1000 do fire() end
        minimum = math.min(minimum, collectgarbage("count") - kb)
        collectgarbage("restart")
    end
    print(string.format("%s: %d VM/event, %.3f KB/1000, %d counted natives", label, vm, minimum, natives))
    local comparableKB = minimum - (strings or 0) * (stringHeader - 16) / 1024
    assert(comparableKB <= maxKB + .001, label .. " allocation budget exceeded")
    assert(natives == maxNatives, label .. " native call budget changed")
    if not measure then assert(vm <= maxVM, label .. " VM budget exceeded") end
    return vm, natives
end
for _, flavor in ipairs({ "Mainline", "Forever", "Vanilla", "TBC", "Mists" }) do
    local legacy = flavor ~= "Mainline" and flavor ~= "Forever"
    local graph = ClientWorld.Graph(root, ClientWorld.CoreTOC(legacy and flavor or "Mainline"),
        "enUS", flavor == "Forever" and "camelot" or nil)
    local owner, reader
    for i, file in ipairs(graph) do
        if file:find("Castbars/MSUF_CastbarUtils.lua", 1, true) then owner = i end
        if file:find("Castbars/MSUF_CastbarRuntime.lua", 1, true) then reader = i end
    end
    assert(owner and reader and owner < reader, flavor .. " Utils load order changed")
    local world = World.New(root, { budget = true, flavor = flavor, setup = function(env)
        if legacy then
            local cast = env.UnitCastingInfo
            env.UnitCastingInfo = function(unit)
                local a,b,c,d,e,f,g,h,i = cast(unit)
                return a,b,c,d,e,f,g,h,i
            end
            env.UnitCastingDuration, env.UnitChannelDuration = false, false
        end
    end })
    world.core.Require("MSUF_EnsureDB", "castbar providers test")(true)
    local general = world.env.MSUF_DB.general
    general.showGCDBar = false
    general.castbarShowPushback = true
    world.core.Require("MSUF_Castbars_OnSettingsChanged", "castbar providers test")()
    world:Advance(.5)
    for i = #world.errors, 1, -1 do world.errors[i] = nil end
    world.secretCasts = false
    local frame = assert(world.core.Castbars.Frames.Get("player"))
    if legacy then frame.statusBar.SetTimerDuration = false end
    Load(world)
    local id = not legacy and 501 or nil
    local function Fire(event) world:Fire(frame, event, "player", nil, nil, id) end
    general = world.env.MSUF_DB.general
    local config = world.core.Castbars.Config
    local applyCastbars = world.core.Require("MSUF_ApplyAllCastbarsAndSync", "castbar providers test")
    if not measure then
        assert(general.castbarHideLongCasts == true, flavor .. " default did not enable the duration filter")
        general.castbarHideLongCasts = nil
        config.Invalidate()
        local function CheckLimit(start, casts, event)
            local reads = world.counts.UnitDuration
            start(world, "player", "Over five minutes", 300.001, id)
            Fire(event)
            assert(not frame.MSUF_castActive and not frame:IsShown(), flavor .. " showed a cast longer than five minutes")
            assert(world.counts.UnitDuration == reads, flavor .. " requested a native timer for a filtered cast")
            general.castbarHideLongCasts = false
            config.Invalidate()
            applyCastbars(true)
            general = world.env.MSUF_DB.general
            assert(frame.MSUF_castActive and frame:IsShown(), flavor .. " disabling the filter did not restore the cast")
            general.castbarHideLongCasts = true
            config.Invalidate()
            applyCastbars(true)
            general = world.env.MSUF_DB.general
            assert(not frame.MSUF_castActive and not frame:IsShown(), flavor .. " enabling the filter left the cast visible")
            start(world, "player", "Exactly five minutes", 300, id)
            Fire(event)
            assert(frame.MSUF_castActive and frame:IsShown(), flavor .. " hid a cast at the inclusive boundary")
            casts.player = nil
            world.core.Castbars.Runtime:Stop(frame, "HARDHIDE")
        end
        CheckLimit(world.StartCast, world.casting, "UNIT_SPELLCAST_START")
        CheckLimit(world.StartChannel, world.channeling, "UNIT_SPELLCAST_CHANNEL_START")

        local target = assert(world.core.Castbars.Frames.Get("target"))
        local reads = world.counts.UnitDuration
        world:StartCast("target", "Filtered target cast", 300.001, 801)
        world:Fire(target, "UNIT_SPELLCAST_START", "target", nil, nil, 801)
        assert(not target.MSUF_castActive and not target:IsShown(), flavor .. " showed a filtered target cast")
        assert(not target._msufStartRetryPending and world.counts.UnitDuration == reads,
            flavor .. " scheduled work for a filtered target cast")
        world:StartCast("target", "Visible target cast", 60, 802)
        world:Fire(target, "UNIT_SPELLCAST_START", "target", nil, nil, 802)
        assert(target.MSUF_castActive and target:IsShown(), flavor .. " did not recover after a filtered cast")
        world.casting.target = nil
        world.core.Castbars.Runtime:Stop(target, "HARDHIDE")
    end
    -- These 600-second paths exercise the renderer and its frozen budgets.
    general.castbarHideLongCasts = false
    config.Invalidate()
    local cast = world:StartCast("player", "Provider cast", 600, id, { delayMS = 400 })
    Fire("UNIT_SPELLCAST_START")
    assert(frame.MSUF_castActive == true and frame._msufCountsDown == false, flavor .. " cast did not start")
    if not measure then
        local format = world.core.MSUF_Util.FormatCastbarTimeText
        assert(format("CURRENT", 360, nil) == ">300" and format("CURRENT", 60, nil) == "60.0", "long casts need the default remaining-time cap")
        assert(format("CURRENT", 300, 360) == "300.0" and format("CURRENT", 299.9, 360) == "299.9")
        assert(format("CURRENT_MAX", 300.001, 360) == ">300 / 360.0")
        assert(format("MAX_CURRENT", 345, 360) == "360.0 / >300")
        assert(format("ELAPSED", 32, 75) == "43.0")
        assert(format("ELAPSED_MAX", 32, 75) == "43.0 / 75.0")
        assert(format("MAX_ELAPSED", 32, 75) == "75.0 / 43.0")
        local setTime = world.core.MSUF_Util.SetCastTimeText
        setTime(frame, 300.001, 360)
        assert(frame.timeText:GetText() == ">300", "live Lua renderer lost the long-cast cap")
        local writes = world.counts.SetText
        setTime(frame, 359, 360)
        assert(world.counts.SetText == writes, "a static >300 label caused another write")
        setTime(frame, 300, 360)
        assert(frame.timeText:GetText() == "300.0", "live Lua renderer lost the cutoff transition")
        if not legacy then
            local binding = assert(frame._msufDurationTextBinding)
            local rules = binding.properties[1].formatter.breakpoints
            assert(rules[1].format == "%.1f" and rules[2] and rules[2].format == ">300"
                and rules[2].threshold > 300 and rules[2].threshold <= 300.001,
                "native binding did not use the capped remaining-duration formatter")
            local runtime = world.core.Castbars.Runtime
            for _, spec in ipairs({ { "CURRENT_MAX", 1, 2 }, { "MAX_CURRENT", 2, 1 } }) do
                assert(runtime:BindNativeTimeText(frame, frame.MSUF_durationObj, spec[1]))
                local remaining = binding.properties[spec[2]].formatter
                assert(remaining == runtime:GetRemainingTimeFormatter(), "remaining-duration format was not shared")
                assert(#remaining.breakpoints == 2 and remaining.breakpoints[2].format == ">300")
                assert(#binding.properties[spec[3]].formatter.breakpoints == 1, "total duration was capped")
            end
            for _, mode in ipairs({ "ELAPSED", "ELAPSED_MAX", "MAX_ELAPSED" }) do
                assert(runtime:BindNativeTimeText(frame, frame.MSUF_durationObj, mode))
                for _, component in ipairs(binding.properties) do
                    assert(#component.formatter.breakpoints == 1, "elapsed/total duration was capped")
                end
            end
            assert(runtime:BindNativeTimeText(frame, frame.MSUF_durationObj, "CURRENT"))
        end
    end
    local castVM, castNative = Budget(world, flavor .. " CAST repeat", function() Fire("UNIT_SPELLCAST_START") end,
        legacy and 1935 or 2015, 0, legacy and 1 or 2)
    local function DistinctCast()
        if not legacy then id = id + 1; cast.castBarID = id end
        cast.startMS, cast.endMS = cast.startMS + 1, cast.endMS + 1
        Fire("UNIT_SPELLCAST_START")
    end
    local distinctCastVM = Budget(world, flavor .. " CAST distinct", DistinctCast,
        legacy and 1955 or 2025, legacy and .556640625 or 0, legacy and 1 or 3, legacy and 20 or 0)
    world.casting.player = nil
    local channel = world:StartChannel("player", "Provider channel", 600, id)
    Fire("UNIT_SPELLCAST_CHANNEL_START")
    assert(frame._msufCountsDown == true, "normal channel did not drain")
    local channelVM, channelNative = Budget(world, flavor .. " CHANNEL repeat", function() Fire("UNIT_SPELLCAST_CHANNEL_START") end,
        legacy and 1995 or 2375, 0, legacy and 1 or 2)
    local function DistinctChannel()
        if not legacy then id = id + 1; channel.castBarID = id end
        channel.startMS, channel.endMS = channel.startMS + 1, channel.endMS + 1
        Fire("UNIT_SPELLCAST_CHANNEL_START")
    end
    local distinctChannelVM = Budget(world, flavor .. " CHANNEL distinct", DistinctChannel,
        legacy and 2000 or 2385, 0, legacy and 1 or 2)
    assert(castNative == (legacy and 1 or 2) and channelNative == (legacy and 1 or 2), "native budget changed")
    -- Frozen before/after ceilings are filled from the real baseline measurement.
    if not measure then
        local utils, saved = world.core.Castbars.Utils, {}
        for _, key in ipairs(providers) do saved[key], utils[key] = utils[key], nil end
        local mt = getmetatable(utils)
        setmetatable(utils, { __index = function(_, key)
            local source = debug.getinfo(2, "S").source
            if source:find("/Castbars/MSUF_CastbarRuntime.lua", 1, true) then
                assert(not saved[key], "runtime re-read mandatory " .. key)
            end
            return saved[key]
        end })
        -- Direction reads live configuration through the captured provider.
        general = world.env.MSUF_DB.general
        general.castbarUnifiedDirection = true
        world.core.Castbars.Config.Invalidate()
        Fire("UNIT_SPELLCAST_CHANNEL_START")
        assert(frame._msufCountsDown == false, "bound direction provider lost live configuration")
        general.castbarUnifiedDirection = false
        world.core.Castbars.Config.Invalidate()
        Fire("UNIT_SPELLCAST_CHANNEL_START")
        assert(frame._msufCountsDown == true, "bound channel direction changed")
        world.channeling.player = nil
        world:StartCast("player", "Bound provider text", 600, id)
        Fire("UNIT_SPELLCAST_START")
        assert(frame.castText:GetText():find("Bound provider text", 1, true), "bound text provider lost output")
        world.core.Castbars.Runtime:Stop(frame)
        setmetatable(utils, mt)
        for _, key in ipairs(providers) do utils[key] = saved[key] end
        for _, key in ipairs(providers) do
            for _, invalid in ipairs({ false, true, 42, "provider", {} }) do
                utils[key] = invalid
                local ok, message = pcall(Load, world)
                assert(not ok and tostring(message):find(key, 1, true), "invalid mandatory provider accepted: " .. key)
            end
            utils[key] = nil
            local ok, message = pcall(Load, world)
            assert(not ok and tostring(message):find(key, 1, true), "missing mandatory provider accepted: " .. key)
            utils[key] = saved[key]
        end
    end
    if not measure and not legacy then
        local runtime = world.core.Castbars.Runtime
        runtime:Stop(frame)
        world.casting.player = nil
        world:StartChannel("player", "Readable long channel", 302, 709)
        world:Fire(frame, "UNIT_SPELLCAST_CHANNEL_START", "player", nil, nil, 709)
        local update = world.core.Castbars.Manager.UpdateCastbarFrame
        local deadline = assert(frame._msufPlainEndTime)
        world:Advance(0.35)
        assert(frame.timeText:GetText() == ">300", "fast channel countdown lost its cap: " .. tostring(frame.timeText:GetText()))
        local target = assert(world.core.Castbars.Frames.Get("target"))
        world:StartChannel("target", "Long target channel", 302, 810)
        world:Fire(target, "UNIT_SPELLCAST_CHANNEL_START", "target", nil, nil, 810)
        world:Advance(0.35)
        assert(target.timeText:GetText() == ">300", "driver paint masked the long channel cap: " .. tostring(target.timeText:GetText()))
        runtime:Stop(target)
        world.channeling.target = nil
        update(frame, 0, deadline - 300.05)
        assert(frame.timeText:GetText() == ">300", "a long channel lost its cap")
        update(frame, 0, deadline - 300)
        assert(frame.timeText:GetText() == "300.0", "the Lua cache hid the cutoff transition")

        runtime:Stop(frame)
        world.env.MSUF_DB.general.castbarHideLongCasts = true
        config.Invalidate()
        world.secretCasts = true
        local watch = world:Watch(world:CastbarPaths())
        world:StartChannel("player", "Restricted long channel", 301, 710)
        world:Fire(frame, "UNIT_SPELLCAST_CHANNEL_START", world:Payload("UNIT_SPELLCAST_CHANNEL_START", "player", 710))
        world:Advance(0.2)
        -- The client owns the text of a channel Lua cannot read, in the saved format, as it does for a cast.
        local properties = world.env.Enum.DurationTextBindingProperty
        local function CheckProtected(bar, label, text, ...)
            local binding = bar._msufDurationTextBinding
            assert(binding and binding.enabled and binding.duration == bar.MSUF_durationObj and binding.format == text
                and world.env.issecretvalue(bar.timeText:GetText()), label .. ": the client does not write the channel time")
            for index = 1, math.max(select("#", ...), #binding.properties) do
                local component, wanted = binding.properties[index], properties[(select(index, ...))]
                assert(component and wanted and component.property == wanted, label .. ": wrong part " .. index .. " in the channel time")
                assert((component.formatter == runtime:GetRemainingTimeFormatter()) == (wanted == properties.RemainingDuration),
                    label .. ": the long-channel cap is on the wrong part")
            end
            local writes = world.counts.SetText
            world:Advance(1)
            assert(world.counts.SetText == writes, label .. ": Lua still writes the channel time")
        end
        CheckProtected(frame, "player", "{}", "RemainingDuration")
        general = world.env.MSUF_DB.general
        local channelID = 710
        for _, spec in ipairs({
            { "ELAPSED", "{}", "ElapsedDuration" },
            { "CURRENT_MAX", "{} / {}", "RemainingDuration", "TotalDuration" },
            { "MAX_ELAPSED", "{} / {}", "TotalDuration", "ElapsedDuration" },
            { "CURRENT", "{}", "RemainingDuration" },
        }) do
            general.castbarTargetTimeFormat = spec[1]
            config.Invalidate()
            channelID = channelID + 1
            world:StartChannel("target", "Restricted target channel", 60, channelID)
            world:Fire(target, "UNIT_SPELLCAST_CHANNEL_START", world:Payload("UNIT_SPELLCAST_CHANNEL_START", "target", channelID))
            assert(target.MSUF_isChanneled and target.MSUF_castActive, "the restricted target channel did not start")
            CheckProtected(target, "target " .. spec[1], unpack(spec, 2))
        end
        world.channeling.target = nil
        runtime:Stop(target)
        local violations = watch()
        assert(#violations == 0, table.concat(violations, " | "))
    end
    assert(#world.errors == 0, table.concat(world.errors, "\n"))
end
print("PASS castbar_runtime_providers: real Utils, five load graphs, cast/channel budgets and required load contracts")
