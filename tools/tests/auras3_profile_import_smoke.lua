local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local source = root .. "/MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_Facade.lua"

local function Check(client)
    local inCombat, active, paint, callbacks = false, "original", {}, {}
    local function Noop() end
    local function Queue(fn) callbacks[#callbacks + 1] = fn end
    local function Tick()
        local batch = callbacks
        callbacks = {}
        for i = 1, #batch do batch[i]() end
    end
    local function Record(unit)
        assert(not inCombat, "painted imported auras in combat")
        paint[#paint + 1] = active .. "/" .. unit
    end
    local ns = { Client = client, Optional = Noop }
    local a = {
        Runtime = { Facade = {}, EffectPreview = {}, NativeApply = {}, IdentityTopology = {
            BeginDirectIdentityEventTopologyBatch = Noop, EndDirectIdentityEventTopologyBatch = Noop,
        } },
        ForEachRuntimeUnit = function(_, callback) return callback("player") end,
        InvalidateNativeVisualInputs = Noop, BumpRuntimeConfig = Noop,
        _AuraPreviewGroupKind = function() return nil, false end,
    }
    local uf
    uf = { RegisterElement = Noop, frames = { player = {}, target = {} },
        ApplyElementToFrame = function(frame) Record(frame == uf.frames.player and "player" or "target") end }
    assert(loadfile(source))("MidnightSimpleUnitFrames", ns)
    local facade = ns.Auras3RuntimeFactories.Facade("MidnightSimpleUnitFrames", ns, a, uf, Noop, {
        Platform = { RunNextFrame = Queue, ApplyAuraTooltipStyle = Noop,
            AuraRuntimeCombatBlocked = function() return false end, InCombat = function() return inCombat end },
        IdentityTopology = { DrainDirectIdentityEventTopologyBatch = Noop },
        ConfigValues = { NormalizeRuntimeUnit = function(unit) return unit end },
        UnitConfig = { InvalidateUnitRuntimeConfig = function(unit) return unit end },
        NativeApply = {}, NativeContract = {}, GroupConfig = {}, Schema = {}, CustomConfig = {},
    })
    a.RenderFrame = function() Record("font pass"); return true end
    ns.GF = { RefreshVisuals = function() Record("group"); return true end }
    local reason = "MSUF_PROFILE_IMPORT_AURAS"
    a.ApplyFontsFromGlobal(nil, reason)
    a.RefreshAll() -- rounded frames apply during the same import
    a.ApplyFontsFromGlobal(nil, reason)
    assert(#paint == 0, "native AuraContainer touched inside profile dispatch")
    assert(#callbacks == 1, "duplicate scheduled work")
    active = "final"
    Tick()
    assert(table.concat(paint, ",") == "final/player,final/group", "missing or repeated full refresh")
    Tick()
    paint = {}
    a.ApplyFontsFromGlobal("target", reason)
    a.ApplyFontsFromGlobal("target", reason)
    assert(#paint == 0 and #callbacks == 1)
    Tick()
    assert(table.concat(paint) == "final/target", "partial import touched unrelated frames")
    paint = {}
    a.ApplyFontsFromGlobal(nil, reason)
    active, inCombat = "restored", true
    local deferred
    a._QueueDeferredAuraRuntime = function(scope, why)
        assert(scope == "shared" and why == reason)
        deferred, a._deferredAuraRuntime, a._deferredAuraRuntimeAll = true, true, true
    end
    Tick()
    assert(deferred and #paint == 0, "combat start lost the pending import")
    inCombat = false
    assert(facade.FlushDeferredAuraRuntime())
    assert(table.concat(paint, ",") == "restored/player,restored/group")
    Tick()
    paint = {}
    a.ApplyFontsFromGlobal(nil, "AURAS3_FONT_VISUALS")
    assert(paint[1] == "restored/font pass" and #callbacks == 0, "normal font change must stay immediate")
end
Check({ IsRetail = true })
Check({ IsForever = true })
print("auras3_profile_import_smoke: Retail and Forever passed")
