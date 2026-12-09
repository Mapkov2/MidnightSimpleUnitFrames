-- Real cold apply bodies and Kernel boundary. Optional args 2/3 select review fixtures for Core/Kernel.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local function Read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end
local path = root .. "/MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Core.lua"
local source = Read(arg[2] or path)
local first = assert(source:find("function UF.ApplyElementToFrame(", 1, true))
local last = assert(source:find("\n--- IsEnabled for a scene frame:", first, true))
-- Use the shipped dependency catalogue for both direct map reads and helper calls.
local metadata = { Client = { MaxArenaOpponents = 3 }, PublicGlobals = {} }
metadata.Require = function(name) assert(name == "MSUF"); return metadata end
assert(loadfile(root .. "/MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Metadata.lua"))("test", metadata)
-- The injected-raise stages (a failing element step, its retry and a throwing reporter) need the client's
-- secureexecuterange; they are on the full-release list (child-process M3/M4 or a Kit.Turns cut).
for _, held in ipairs({ "nil", "false", "true" }) do
    local old = held == "true" and true or held == "false" and false or nil
    local rebuilds, syncs, afters = 0, 0, 0
    local visits = {}
    local UF = { elements = {}, _msufApplyingSpec = old }
    local frame = { MSUFUnitKey = "targettarget", _msufElementApplyBatch = old,
        _msufEventRouteUnit = "targettarget", _msufElementEventRoutes = {}, _msufPixelLayoutTemplateVisited = true }
    for _, name in ipairs({ "First", "Second", "Third" }) do
        UF.elements[name] = {
            Create = function() end,
            Apply = function() visits[name] = (visits[name] or 0) + 1 end,
            Enable = function() end,
            Update = function() end,
        }
    end
    UF.ElementEnabled = function() return true end
    UF.dependentUnitParents = metadata.UF.dependentUnitParents
    UF.IsDependentUnit = metadata.UF.IsDependentUnit
    UF.SetFrameSpec = function(f, spec) f.MSUFSpec = spec end
    UF.AttachFrame = function() end
    UF.FrameRuntimeUpdate = function() end
    UF.SyncRuntimeDriver = function() syncs = syncs + 1 end
    local ns = { UF = UF, ExportPublic = function() end }
    -- The slice shares the file's turn count, defined above it.
    local env = setmetatable({
        UF = UF, MSUF = ns, elementOrder = { "First", "Second", "Third" }, scopedElementOrders = {}, Metadata = {},
        ONE_TURN = { true }, turnDepth = 0,
        PixelLayoutRegion = function() end,
        dependentUnitParents = { targettarget = "target" },
        ApplyElementAllowed = function() return true end,
        FrameDisableElement = function() end,
        SelectElementUpdate = function(element) return element.Update end,
        GetUpdateKey = function(name) return "Update" .. name end,
        RefreshFrameRoutingAfterElementApply = function(f)
            rebuilds = rebuilds + 1
            f._msufEventRouteUnit, f._msufElementEventRoutes = f.MSUFUnitKey, {}
            return true
        end,
        Compiler = { AfterApply = function() afters = afters + 1 end },
        geterrorhandler = function() return function(message) error("unexpected report: " .. tostring(message)) end end,
    }, { __index = _G })
    env._G = env
    local boundary = assert(loadfile(arg[3] or root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))
    setfenv(boundary, env)
    boundary("test", ns)
    local chunk = assert(loadstring(source:sub(first, last - 1), "@" .. path))
    setfenv(chunk, env)
    chunk()
    assert(UF.ApplyElementsToFrame(frame, { "First", "Second", "Third" }, {}, "TEST"), held .. ": clean apply failed")
    assert(visits.First == 1 and visits.Second == 1 and visits.Third == 1, held .. ": apply was incomplete")
    assert(frame._msufElementApplyBatch == old and UF._msufApplyingSpec == old, held .. ": apply flags leaked")
    assert(env.turnDepth == 0, held .. ": a finished turn left the turn count raised")
    -- Nested batches skip routing/final sync; the outer apply rebuilds and syncs exactly once.
    if old ~= true then
        assert(rebuilds == 1 and syncs == 1, held .. ": a successful apply must rebuild/sync exactly once")
    else
        assert(rebuilds == 0 and syncs == 0, "a nested apply rebuilt routes or synced the driver")
    end
    assert(afters == 1 and not frame._msufElementApplyFailed, held .. ": apply did not finish cleanly")
end
print("PASS uf_apply_transaction: clean apply with nil/false/nested flags; one rebuild/sync/after")
