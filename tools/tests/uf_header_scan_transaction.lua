-- <root> [client]: actual ScanHeader -> ApplyButton -> ApplySpec -> element Apply.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    h.env.AbbreviateNumbers = tostring
    h.env.AbbreviateLargeNumbers = tostring
    h.env.BreakUpLargeNumbers = tostring
    if arg[3] then
        local loadFile = h.world.LoadFile
        function h.world:LoadFile(path, addon, namespace)
            local file = io.open(arg[3] .. "/" .. path:match("[^/]+$"), "rb")
            if not file then return loadFile(self, path, addon, namespace) end
            local source = file:read("*a")
            file:close()
            local chunk = assert(loadstring(source, "@" .. path))
            setfenv(chunk, self.env)
            -- A fixture file that raises fails the test.
            chunk(addon, namespace)
            return true
        end
    end
    local load = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
    end
end })
local GF, UF = h.GF, h.UF
GF.GetConf("raid").enabled = true
GF.InvalidateCompiledSpecs("raid")
GF.RefreshHeaderLayout()
h:SetRaid(5)
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local frame = assert(GF.FrameForUnit("raid4"))
local shell = frame._msufSecureShell or frame
local health = assert(UF.elements.Health)
local apply, attempts = assert(health.Apply), 0
health.Apply = function(owner, ...)
    if owner == frame then attempts = attempts + 1 end
    return apply(owner, ...)
end
local reports, lastReport = 0, nil
h.env.geterrorhandler = function() return function(message)
    reports, lastReport = reports + 1, message
end end
local function Flags(held)
    assert(UF._msufApplyingSpec == held and frame._msufElementApplyBatch == nil, "apply flags leaked")
end
-- The injected-raise cases (failed scans, targeted failures, teardown faults, a throwing reporter, the failing scene
-- apply) need the client's secureexecuterange; they are on the full-release list (child-process M3/M4 or a
-- Kit.Turns cut). This file keeps the clean paths.
for _, held in ipairs({ "nil", "false", "true" }) do
    local old
    if held == "false" then old = false elseif held == "true" then old = true end
    UF._msufApplyingSpec = old
    -- Only the first scan changes the spec serial; the second is unchanged.
    GF.InvalidateCompiledSpecs("raid")
    local before = attempts
    assert(GF.ScanHeader("raid", "raid"), "changed header scan failed")
    Flags(old)
    assert(attempts == before + 1 and frame._msufElementApplyFailed == nil, "changed header scan skipped ApplyButton")
    before = attempts
    GF.ScanHeader("raid", "raid")
    assert(attempts == before, "successful unchanged frame lost SameApplied")
    assert(GF.ApplyButton(shell, "raid") == true and not frame._msufElementApplyFailed, "direct apply failed")
    Flags(old)
    UF._msufApplyingSpec = nil
end
local function Upvalue(fn, wanted)
    for i = 1, 60 do
        local name, value = debug.getupvalue(fn, i)
        if name == wanted then return value end
        if name == nil then break end
    end
    error("missing upvalue " .. wanted)
end
local applyBatch = Upvalue(UF.Factory.Apply, "ApplyBatch")
local applyOne = Upvalue(applyBatch, "ApplyOne")
local config = Upvalue(UF.Factory.Apply, "ResolveConfig")(false)
local target = h.env.CreateFrame("Button", "L2Target", h.env.UIParent)
target.MSUFUnitKey = "target"
target._msufVisibilityManaged = true
UF.AttachFrame(target, { scope = "single" })
UF.frames.target = target
local variantOff = target._msufVariantOff
target._msufVariantOff = true
local batch = { unit = "target", units = { "target" }, config = config, applyMask = true, applied = true }
assert(applyOne("target", batch) == true and not target._msufElementApplyFailed, "single-frame apply failed")
assert(target._msufVariantOff == nil and batch.applied, "single-frame apply did not finish reactivation")
target._msufVariantOff = variantOff
-- A scan nested inside an element Apply keeps the outer batch.
local nested = false
health.Apply = function(owner, ...)
    if owner == frame and not nested then
        nested = true
        assert(GF.ScanHeader("raid", "raid"))
        assert(UF._msufApplyingSpec == true, "inner scan cleared outer batch")
    end
    return apply(owner, ...)
end
GF.InvalidateCompiledSpecs("raid")
assert(GF.ScanHeader("raid", "raid") and nested, "nested scan did not run")
Flags(nil)
health.Apply = apply
-- The scene wrapper shares the same success contract as live ApplyButton.
local sceneRoot = GF.NewPreviewScene(h.env.UIParent)
sceneRoot:Activate()
local scene = sceneRoot:Group("raid", 1)
scene:Show(1, { immediate = true })
local sample = assert(scene.t.frames.raid[1])
assert(GF.ApplySceneButton(sample, "raid") == true, "scene apply failed")
assert(reports == 0, "unexpected report: " .. tostring(lastReport))
assert(#h.violations == 0, "protected writes")
print("PASS uf_header_scan_transaction " .. flavor .. ": real button/Core/factory clean apply, unchanged scan, nesting")
