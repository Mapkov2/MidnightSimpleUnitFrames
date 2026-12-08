-- boundary_guard_smoke.lua <repo root> [child case]
--
-- The armed finishers, the quarantine call and the per-item turn of
-- Kernel/MSUF_Boundary.lua. In process: tokens, LIFO order, dead nested slots
-- run at the outer Disarm, Settle order, a guarded step inside a finisher, the
-- lazy driver frame (one Show per frame, Hide after Settle, none in a harness
-- without frames), nil and nine finisher arguments, no allocation on the warm
-- path, no argument kept by a disarmed slot, CallQuarantined's pessimistic
-- failed flag, RunEach and the spy of tools/tests/armed_test_kit.lua.
-- In a child process (the kit's Child), where each case raises for real and the
-- child must exit non-zero with the raise's own file:line and traceback, nothing
-- reported through ReportError; the kit's exit probe then plays the next frame:
--   step        a raise inside nested RunArmed calls settles inner, then outer;
--   finisher    a raising finisher is not run again, the next frame runs the rest;
--   args        more than nine finisher arguments raise before anything is armed,
--               so the next frame runs only the finisher armed before;
--   quarantine  a raising callback leaves its state quarantined.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local script = assert(arg[0], "script path required")
local case = arg[2]
local Kit = dofile(root .. "/tools/tests/armed_test_kit.lua")

local function Load(createFrame, executeRange)
    local env = setmetatable({ CreateFrame = createFrame, secureexecuterange = executeRange }, { __index = _G })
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

-- The driver: one parentless frame, created on first use, that records Show and keeps its OnUpdate.
local function FrameFactory(log)
    return function(kind, parent)
        assert(kind == "Frame" and parent == nil and log.frame == nil, "the driver is one parentless frame")
        local frame = { scripts = {} }
        function frame:Show()
            log.shows = log.shows + 1
            self.shown = true
        end
        function frame:Hide()
            self.shown = false
        end
        function frame:SetScript(name, handler)
            self.scripts[name] = handler
        end
        log.frame = frame
        return frame
    end
end
local function NextFrame(log)
    log.frame.scripts.OnUpdate(log.frame, 0.016)
end

-- Finishers that record their calls; Trace renders them as name(ok,args...).
local function Recorder()
    local calls = {}
    local function Finisher(name)
        return function(ok, ...)
            calls[#calls + 1] = { name = name, ok = ok, n = select("#", ...), ... }
        end
    end
    return calls, Finisher
end
local function Trace(calls)
    local parts = {}
    for index, call in ipairs(calls) do
        local fields = { tostring(call.ok) }
        for i = 1, call.n do fields[#fields + 1] = tostring(call[i]) end
        parts[index] = call.name .. "(" .. table.concat(fields, ",") .. ")"
    end
    return table.concat(parts, ",")
end

---------------------------------------------------------------------------
-- Child cases: each raises; the exit probe settles what the raise left armed
---------------------------------------------------------------------------
local CHILD = {}
function CHILD.step(ns, Finisher)
    ns.RunArmed(function()
        ns.RunArmed(function()
            error("injected guard failure") -- raise: step
        end, Finisher("inner"), "i")
    end, Finisher("outer"), "o")
end
function CHILD.finisher(ns, Finisher)
    ns.Arm(Finisher("first"))
    ns.Arm(function() error("injected finisher failure") end) -- raise: finisher
    ns.Arm(Finisher("third"))
    ns.SettleArmed()
end
function CHILD.args(ns, Finisher)
    ns.Arm(Finisher("outer"), "o")
    ns.Arm(Finisher("overflow"), 1, 2, 3, 4, 5, 6, 7, 8, 9, 10) -- raise: args
end
function CHILD.quarantine(ns, _, state)
    ns.CallQuarantined(state, function() error("injected callback failure") end) -- raise: quarantine
end

if case then
    local ns = Load(nil)
    local calls, Finisher = Recorder()
    local state = {}
    Kit.ExitProbe(function()
        ns.SettleArmed()
        print("EXIT-TICK " .. Trace(calls) .. " failed=" .. tostring(state.failed))
    end)
    assert(CHILD[case], "unknown child case")(ns, Finisher, state)
    return
end

---------------------------------------------------------------------------
-- In process
---------------------------------------------------------------------------
local function NewWorld()
    local log = { shows = 0 }
    local ns = Load(FrameFactory(log))
    local calls, Finisher = Recorder()
    return ns, log, calls, Finisher
end

-- A step that returns: finish(true, ...) at once, then nothing on the next frame.
local ns, log, calls, Finisher = NewWorld()
assert(log.frame == nil, "loading the Boundary creates no frame")
local ok, result = ns.RunArmed(function(a, b) return a + b end, Finisher("sum"), 2, 3)
assert(ok == true and result == 5, "RunArmed returns true and the step's result")
assert(Trace(calls) == "sum(true,2,3)", "the finisher runs once after the step: " .. Trace(calls))
assert(log.frame.shown and log.shows == 1, "the first arm shows the driver")
ns.RunArmed(function() end, Finisher("again"))
assert(log.shows == 1, "the driver is shown once per frame")
NextFrame(log)
assert(not log.frame.shown and Trace(calls) == "sum(true,2,3),again(true)", "the next frame settles nothing and hides")
ns.RunArmed(function(a, b) assert(a == nil and b == "b") end, Finisher("nils"), nil, "b")
assert(log.shows == 2 and calls[3].n == 2 and calls[3][1] == nil and calls[3][2] == "b", "nil arguments keep their place")
NextFrame(log)

-- Tokens are LIFO and a disarmed slot is reused; Disarm runs no finisher of its own slot.
ns, log, calls, Finisher = NewWorld()
local first = ns.Arm(Finisher("a"), "x")
local second = ns.Arm(Finisher("b"))
assert(second == first + 1, "tokens count up")
ns.Disarm(second)
ns.Disarm(first)
assert(ns.Arm(Finisher("c")) == first, "a disarmed slot is reused")
ns.Disarm(first)
NextFrame(log)
assert(#calls == 0, "disarmed slots never run: " .. Trace(calls))

-- Inner slots a raise left armed (the client isolated it) run, inner first, when the outer slot disarms.
local outer = ns.Arm(Finisher("outer"), "o")
ns.Arm(Finisher("middle"), "m")
ns.Arm(Finisher("inner"), "i")
ns.Disarm(outer)
assert(Trace(calls) == "inner(false,i),middle(false,m)", "dead nested slots at the outer Disarm: " .. Trace(calls))
NextFrame(log)
assert(#calls == 2, "the outer slot was disarmed")

-- The next frame settles every slot still armed, the latest first; a finisher may run a guarded step.
ns, log, calls, Finisher = NewWorld()
ns.Arm(Finisher("1"), "one")
ns.Arm(function(okFlag)
    calls[#calls + 1] = { name = "2", ok = okFlag, n = 0 }
    ns.RunArmed(function() end, Finisher("2.nested"), "n")
end)
ns.Arm(Finisher("3"))
NextFrame(log)
assert(Trace(calls) == "3(false),2(false),2.nested(true,n),1(false,one)", "settle order: " .. Trace(calls))
assert(not log.frame.shown, "Settle hides the driver")
NextFrame(log)
assert(#calls == 4, "settled slots never run twice")

-- Nine arguments with holes, then the same slot reused with one.
ns.Arm(Finisher("nine"), nil, 2, nil, 4, 5, 6, 7, 8, nil)
NextFrame(log)
ns.Arm(Finisher("reuse"), "a")
NextFrame(log)
local reused = Trace({ calls[5], calls[6] })
assert(reused == "nine(false,nil,2,nil,4,5,6,7,8,nil),reuse(false,a)", "finisher arguments: " .. reused)

-- The warm path allocates nothing: after one warm-up call, 1000 guarded steps
-- with no and with nine finisher arguments, and 1000 Arm/Disarm pairs.
ns, log = NewWorld()
local function Idle() end
local function ArmDisarm()
    ns.Disarm(ns.Arm(Idle))
end
local function Allocated(run, ...)
    run(...)
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 1000 do run(...) end
    local grown = (collectgarbage("count") - before) * 1024
    collectgarbage("restart")
    return grown
end
for label, bytes in pairs({
    ["RunArmed with no finisher arguments"] = Allocated(ns.RunArmed, Idle, Idle),
    ["RunArmed with nine finisher arguments"] = Allocated(ns.RunArmed, Idle, Idle, 1, 2, 3, 4, 5, 6, 7, 8, 9),
    ["Arm and Disarm"] = Allocated(ArmDisarm),
}) do
    assert(bytes == 0, string.format("%s allocated %d bytes over 1000 calls", label, bytes))
end
assert(log.shows == 1, "the warm path shows the driver once")
NextFrame(log)

-- A disarmed slot holds no reference to its finisher arguments.
local held = setmetatable({}, { __mode = "k" })
local function ArmAndDisarm()
    local argument = {}
    held[argument] = true
    ns.Disarm(ns.Arm(Idle, argument))
    ns.RunArmed(Idle, Idle, argument)
end
ArmAndDisarm()
collectgarbage("collect")
assert(next(held) == nil, "a disarmed slot still holds its finisher arguments")
NextFrame(log)

-- The kit's spy: every armed call in order with its finisher and arguments, a step's record live while it runs.
ns, log, calls, Finisher = NewWorld()
local armed = Kit.Spy(ns)
local sum = Finisher("sum")
ns.RunArmed(function()
    local live = armed[#armed]
    assert(live.via == "RunArmed" and live.finish == sum and live.n == 3 and live[2] == nil and live[3] == 3
        and not live.returned, "the spy's record of the running step")
end, sum, 1, nil, 3)
local token = ns.Arm(Finisher("armed"), "x")
ns.RunUnitFrameApply(function() end, Finisher("apply"))
assert(#armed == 3 and armed[1].returned and armed[2].via == "Arm" and armed[2].token == token
    and armed[3].via == "RunUnitFrameApply" and armed[3].returned, "the spy's records")
ns.Disarm(token)
armed[2].finish(false, unpack(armed[2], 1, armed[2].n))
assert(Trace(calls) == "sum(true,1,nil,3),apply(true),armed(false,x)", "the spy's finishers: " .. Trace(calls))
NextFrame(log)

-- A harness without frames, or a frame stub without Show, Hide or SetScript, has no driver: Settle runs on request.
local function Stub() end
for _, createFrame in ipairs({ false, function() return {} end, function() return { Show = Stub, SetScript = Stub } end }) do
    local created = 0
    ns = Load(createFrame and function()
        created = created + 1
        return createFrame()
    end or nil)
    calls, Finisher = Recorder()
    ns.Arm(Finisher("a"))
    ns.Arm(Finisher("b"))
    ns.SettleArmed()
    assert(Trace(calls) == "b(false),a(false)", "Settle without a driver: " .. Trace(calls))
    assert(created == (createFrame and 1 or 0), "a frame stub that cannot drive is asked once, not per Arm")
end

-- CallQuarantined: failed is true while the callback runs and false once it returned.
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
assert(Load(nil, ExecuteRange).RunEach == ExecuteRange, "RunEach is not the client's secureexecuterange")
-- client_world answers an unknown global with a callable table that does nothing: not the client's executor.
local standIn = setmetatable({}, { __call = ExecuteRange })
assert(type(Load(nil, standIn).RunEach) == "function", "RunEach took a stand-in that is not a function")
local seen, visits = {}, 0
ns.RunEach({ "a", "b", key = "c" }, function(key, value, suffix)
    seen[key], visits = value .. suffix, visits + 1
end, "!")
assert(visits == 3 and seen[1] == "a!" and seen[2] == "b!" and seen.key == "c!", "RunEach without secureexecuterange")

---------------------------------------------------------------------------
-- Child processes
---------------------------------------------------------------------------
local function ExpectEscape(name, message, settled, failed)
    local raise = "boundary_guard_smoke.lua:" .. Kit.LineOf(script, "-- raise: " .. name) .. ": " .. message
    local output = Kit.Child(script, { root, name }, raise)
    assert(output:find("EXIT-TICK " .. settled .. " failed=" .. failed .. "\n", 1, true),
        name .. ": the next frame did not settle " .. settled .. ":\n" .. output)
    return output
end
local escaped = ExpectEscape("step", "injected guard failure", "inner(false,i),outer(false,o)", "nil")
assert(escaped:find("MSUF_Boundary.lua:%d+: in function"), "the traceback lost the guarded call chain:\n" .. escaped)
ExpectEscape("finisher", "injected finisher failure", "third(false),first(false)", "nil")
ExpectEscape("args", "MSUF.Arm: more than 9 finisher arguments", "outer(false,o)", "nil")
ExpectEscape("quarantine", "injected callback failure", "", "true")

print("boundary_guard_smoke: guard, warm path, driver, spy, quarantine, RunEach and 4 child escapes passed")
