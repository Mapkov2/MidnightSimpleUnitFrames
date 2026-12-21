-- Load the real client graph up to the controller, then break internal load contracts.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/client_world.lua")
local controller = root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_Controller.lua"
local cases = {
    { "CORE", "BUILD", "CP_Create" }, { "CORE", "LAYOUT", "CP_Layout" },
    { "CORE", "PRESENTATION", "CP_ApplyFont" }, { "CORE", "ALT_MANA", "AM_UpdateValue" },
    { "CORE", "CONTROLLER_CONFIG", "GetClassPowerType" }, { "CORE", "CONTROLLER_COLORS", "ResolveClassPowerColor" },
    { "CORE", "CONTROLLER_AURAS", "Get" }, { "CORE", "CONTROLLER_SURFACE", "ResolveEbonHost" },
    { "CORE", "CONTROLLER_TICKER", "SyncRuntimeOnUpdates" }, { "CORE", "CONTROLLER_EVENTS", "RefreshEventBindings" },
    { "CORE", "PLAYER_HP", "Refresh" }, { "CORE", "PLAYER_HP_REQUIRE" },
    { "MODE", "SEGMENTED", "Update" }, { "MODE", "FRACTIONAL", "Update" },
    { "MODE", "AURA", "UpdateSingle" }, { "MODE", "CONTINUOUS", "Update" },
    { "MODE", "STAGGER", "RuntimeTick" }, { "MODE", "RUNE", "Update" }, { "MODE", "TIMER", "Update" },
    { "FEATURE", "SPECIALS", "OnWarlockCastStart" }, { "FEATURE", "RUNTIME", "OnPowerUpdate" },
}
for _, flavor in ipairs({ "Mainline", "Vanilla", "TBC", "Mists", "Forever" }) do
    local w = World.New(root, flavor)
    local secret, checks, counting = {}, 0, false
    local isSecret = w.env.issecretvalue
    w.env.issecretvalue = function(value)
        if counting then checks = checks + 1 end
        return rawequal(value, secret) or isSecret(value)
    end
    local paths = World.Graph(root, World.CoreTOC(w.client.tocSuffix or flavor), w.env.GetLocale(), w.client.isForever and "camelot" or nil)
    for _, path in ipairs(paths) do
        if path == controller then break end
        local ok, err = w:LoadFile(path, "MidnightSimpleUnitFrames", w.core)
        assert(ok, path .. ": " .. tostring(err))
    end
    local k = w.core.Require("MSUF_CP_CONST", "builder test")
    local function Load()
        w.core.PublicGlobals.__MSUF_ClassPower_Loaded = nil
        return w:LoadFile(controller, "MidnightSimpleUnitFrames", w.core)
    end
    local ok, err = Load()
    assert(ok, flavor .. " intact controller failed: " .. tostring(err))
    local clientCases = {}
    for _, case in ipairs(cases) do clientCases[#clientCases + 1] = case end
    if not w.core.Client.IsClassic then clientCases[#clientCases + 1] = { "CORE", "EBON_MIGHT", "SetActive" } end
    for _, case in ipairs(clientCases) do
        local registry = k.BuilderRegistry("MSUF_CP_" .. case[1] .. "_BUILDERS")
        local name, field = case[2], case[3]
        local original = assert(registry[name], name)
        local variants = { "missing", "nil return", "wrong return" }
        if field then variants[#variants + 1] = "missing field" end
        for _, variant in ipairs(variants) do
            if variant == "missing" then registry[name] = nil
            elseif variant == "nil return" then registry[name] = function() return nil end
            elseif variant == "wrong return" then registry[name] = function() return 5 end
            else registry[name] = function(env)
                local value = original(env)
                local copy = {}
                for key, entry in pairs(value) do copy[key] = entry end
                copy[field] = nil
                return copy
            end end
            local loaded, message = Load()
            registry[name] = original
            assert(not loaded and tostring(message):find(name, 1, true),
                flavor .. " " .. name .. " " .. variant .. " was not diagnosed by name: " .. tostring(message))
        end
    end
    local mode = k.BuilderRegistry("MSUF_CP_MODE_BUILDERS")
    do
        -- A single resource read feeds every pip. Repainting from a restricted
        -- count must clear the plain cache and always reach the native setter.
        local cp, writes = { bars = {}, maxBars = 5 }, 0
        local function SetValue(bar, value) bar.seen, writes = value, writes + 1 end
        for i = 1, 5 do
            cp.bars[i] = { SetValue = SetValue, SetMinMaxValues = function() end,
                SetStatusBarColor = function() end, SetAlpha = function() end }
        end
        local run = mode.SEGMENTED({
            CP = cp, PT = { ComboPoints = 4 }, PLAYER_CLASS = "ROGUE", CP_CheckAutoHide = function() end,
            NotSecret = function(v) return not w.env.issecretvalue(v) end,
        }).Update
        local function Paint(n, expected)
            checks, writes, counting = 0, 0, true
            run(4, 5, true, n)
            counting = false
            assert(checks == 1, "combo power checks per update: " .. checks)
            assert(writes == expected, "wrong combo value write count: " .. writes)
            for i = 1, 5 do
                local wanted = rawequal(n, secret) and secret or (i <= n and 1 or 0)
                assert(rawequal(cp.bars[i].seen, wanted), "wrong pip " .. i)
            end
        end
        -- Count the two production painters only. Test hooks and client stubs
        -- have different costs on each client. Run with both cold and warm bars.
        local function Budget(n, expected, limit)
            local ticks = 0
            debug.sethook(function()
                local path = debug.getinfo(2, "S").source
                if path:find("MSUF_CP_Modes.lua", 1, true) or path:find("MSUF_CP_Segmented.lua", 1, true) then
                    ticks = ticks + 1
                end
            end, "", 1)
            Paint(n, expected)
            debug.sethook()
            assert(ticks > 0 and ticks <= limit, flavor .. " combo paint: " .. ticks .. " VM instructions, budget " .. limit)
        end
        Budget(2, 5, 598)
        Budget(3, 1, 426)
        Budget(3, 0, 74)
        Paint(secret, 5)
        Paint(secret, 5)
        Budget(3, 5, 536)

        -- A painter can supply its own guard after the native one was bound.
        -- Even if the host now exposes that guard, only it knows this value.
        local custom, saved = {}, w.core.Secrets.NotSecret
        local function Public(value) return not rawequal(value, custom) and saved(value) end
        w.core.Secrets.NotSecret = Public
        local injected = mode.SEGMENTED({
            CP = cp, PT = { ComboPoints = 4 }, PLAYER_CLASS = "ROGUE", CP_CheckAutoHide = function() end,
            NotSecret = Public,
        }).Update
        w.core.Secrets.NotSecret = saved
        injected(4, 5, true, custom)
        for i = 1, 5 do
            assert(rawequal(cp.bars[i].seen, custom), "custom secret guard bypassed on pip " .. i)
        end
    end
    if w.core.Client.SupportsClassResource("IRONFUR") then
        local ironfur, core = mode.IRONFUR, k.BuilderRegistry("MSUF_CP_CORE_BUILDERS")
        local build, cp, builds = core.BUILD, nil, 0
        core.BUILD = function(env) cp = env.CP return build(env) end
        w.env.UnitClass = function() return "Druid", "DRUID", 11 end
        mode.IRONFUR = nil
        local loaded, message = Load()
        assert(not loaded and tostring(message):find("IRONFUR", 1, true), "missing lazy Ironfur builder accepted")
        mode.IRONFUR = function(env) builds = builds + 1 return ironfur(env) end
        assert(Load())
        assert(builds == 0 and cp.ironfur == nil and cp.BuildIronfur, "default-off Ironfur was instantiated")
        for _, variant in ipairs({ "nil return", "missing Update" }) do
            mode.IRONFUR = function(env)
                if variant == "nil return" then return nil end
                local value = ironfur(env)
                value.Update = nil
                return value
            end
            assert(Load())
            local built, failure = pcall(cp.BuildIronfur)
            assert(not built and tostring(failure):find("IRONFUR", 1, true), "bad lazy instance accepted")
        end
        mode.IRONFUR = ironfur
        assert(Load())
        local frames = #w.widgets.frames
        local instance = cp.BuildIronfur()
        assert(type(instance.Update) == "function" and #w.widgets.frames == frames + 2, "first Ironfur build contract failed")
        core.BUILD = build
    end
    -- Lazy Ironfur must stay lazy; its renderer is bound at first enabled refresh.
    local runners = { Segmented = function() end, Fractional = function() end, Rune = function() end,
        AuraSegmented = function() end, AuraSingle = function() end, Continuous = function() end,
        Timer = function() end, Stagger = function() end, NativeAura = function() end, SignedContinuous = function() end }
    runners.Segmented = nil
    local bound, message = pcall(k.BindModeRunners, runners)
    assert(not bound and tostring(message):find("Segmented", 1, true), "missing renderer accepted")
    print("classpower_builder_contracts: PASS " .. flavor)
end
