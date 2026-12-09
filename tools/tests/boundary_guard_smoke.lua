-- boundary_guard_smoke.lua <repo root> [child case]
--
-- The quarantine call and the per-item turn of Kernel/MSUF_Boundary.lua. In
-- process: CallQuarantined's pessimistic failed flag, and RunEach as the
-- client's secureexecuterange or, in a harness without it, one call per pair.
-- In a child process (the kit's Child) a raising callback exits non-zero with
-- the raise's own file:line and traceback, nothing reported through
-- ReportError; the kit's exit probe then shows its state still quarantined.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local script = assert(arg[0], "script path required")
local case = arg[2]
local Kit = dofile(root .. "/tools/tests/armed_test_kit.lua")

local function Load(executeRange)
    local env = setmetatable({ secureexecuterange = executeRange }, { __index = _G })
    env._G = env
    -- A report prints its "MSUF <label>: " prefix, which the kit's Child refuses.
    function env.geterrorhandler()
        return function(message) print("REPORTED " .. tostring(message)) end
    end
    local ns = {}
    function ns.ExportPublic(name, value)
        env[name] = value
        return value
    end
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))
    setfenv(chunk, env)
    chunk("MidnightSimpleUnitFrames", ns)
    return ns
end

-- The child case: the callback raises; the exit probe prints what the raise left.
if case then
    assert(case == "quarantine", "unknown child case")
    local childState = {}
    Kit.ExitProbe(function()
        print("EXIT-TICK failed=" .. tostring(childState.failed))
    end)
    Load().CallQuarantined(childState, function() error("injected callback failure") end) -- raise: quarantine
    return
end

-- CallQuarantined: failed is true while the callback runs and false once it returned.
local ns = Load()
local state = {}
local quarantinedOk, value, detail = ns.CallQuarantined(state, function(input)
    assert(state.failed == true, "the state is quarantined while the callback runs")
    return input, "detail"
end, "value")
assert(quarantinedOk == true and value == "value" and detail == "detail" and state.failed == false, "a callback that returns")
state.failed = true
local called = false
assert(ns.CallQuarantined(state, function() called = true end) == false and not called, "a quarantined callback is skipped")

-- RunEach is the client's secureexecuterange; a harness without it gets fn(key, value, ...) for every pair.
local function ExecuteRange() end
assert(Load(ExecuteRange).RunEach == ExecuteRange, "RunEach is not the client's secureexecuterange")
-- client_world answers an unknown global with a callable table that does nothing: not the client's executor.
local standIn = setmetatable({}, { __call = ExecuteRange })
assert(type(Load(standIn).RunEach) == "function", "RunEach took a stand-in that is not a function")
local seen, visits = {}, 0
ns.RunEach({ "a", "b", key = "c" }, function(key, item, suffix)
    seen[key], visits = item .. suffix, visits + 1
end, "!")
assert(visits == 3 and seen[1] == "a!" and seen[2] == "b!" and seen.key == "c!", "RunEach without secureexecuterange")

-- The child process: the raise escapes at its own place and leaves the state quarantined.
local raise = "boundary_guard_smoke.lua:" .. Kit.LineOf(script, "-- raise: " .. "quarantine") .. ": injected callback failure"
local output = Kit.Child(script, { root, "quarantine" }, raise)
assert(output:find("EXIT-TICK failed=true\n", 1, true), "the raise did not leave the state quarantined:\n" .. output)

print("boundary_guard_smoke: quarantine, RunEach and 1 child escape passed")
