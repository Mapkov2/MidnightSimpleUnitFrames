-- Execute the real cold apply/scheduler bodies with a deterministic native timer queue.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local path = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_Factory.lua"
local file = assert(io.open(path, "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local start = assert(source:find("local function FlushLateAnchorReanchor(_, _, forcePosition)", 1, true))
local finish = assert(source:find('\nExportPublic("MSUF_ScheduleLateAnchorReanchor",', start, true))
local timers, exports, calls, errors = {}, {}, 0, {}
-- A failed replay marks frames dirty and arms the deferred driver; a clean one arms nothing.
local armed = 0
local ns = { UF = { MarkDirty = function() end }, Lifecycle = { SystemOff = function() return false end } }
function ns.ExportPublic(name, value) exports[name] = value end
function ns.Optional(name) return exports[name] end
local combat, requestInside, group = false, false, false
local schedule
local function Apply()
    calls = calls + 1
    if requestInside then schedule(true) end
end
-- The slice shares the file's turn count, defined above it.
local env = setmetatable({
    MSUF = ns, UF = ns.UF, ExportPublic = ns.ExportPublic, ONE_TURN = { true }, turnDepth = 0,
    Factory = { Apply = Apply, ForceReanchor = Apply, EnsureDeferredDriver = function() armed = armed + 1 end }, MSUF_DB = {},
    InCombat = function() return combat end,
    DeferLateAnchorReanchorForCombat = function() return false end,
    HasGroupLateAnchorConfig = function() return group end,
    Dep = function() return function() end end,
    C_Timer = { After = function(delay, callback) timers[#timers + 1] = { delay, callback } end },
    geterrorhandler = function() return function(why) errors[#errors + 1] = why end end,
}, { __index = _G })
env._G = env
local boundary = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Boundary.lua"))
setfenv(boundary, env)
boundary("MSUF", ns)
local chunk = assert(loadstring("local ScheduleLateAnchorReanchor\n" .. source:sub(start, finish - 1)
    .. "\nreturn ScheduleLateAnchorReanchor", "@" .. path))
setfenv(chunk, env)
schedule = chunk()
-- A raise in the replay fails the test.
local function Tick()
    local timer = assert(table.remove(timers, 1), "missing scheduled late-anchor job")
    timer[2]()
    return true
end
-- The injected-raise cases (a raising apply, its reentrant retry series, raising group and class power stages)
-- need the client's secureexecuterange; they are on the full-release list (child-process M3/M4 or a Kit.Turns cut).

assert(schedule() and #timers == 1)
assert(not schedule(true) and #timers == 1, "pending requests did not coalesce")
local state = assert(exports.MSUF_LateAnchorReanchorState)
assert(Tick() and state.flushing ~= true and not state.pending)
assert(schedule() and #timers == 1, "request after a finished apply scheduled zero jobs")
assert(Tick() and state.flushing ~= true and not state.pending)

-- Reentrant missing-anchor requests retain their bounded, force-upgrading retry series.
calls = 0
requestInside = true
assert(schedule())
local delays = { 0, 0.05, 0.15, 0.35, 0.75, 1.5 }
for index = 1, #delays do
    assert(#timers == 1 and timers[1][1] == delays[index], "retry delay/queue bound changed")
    assert(Tick())
end
assert(calls == #delays and #timers == 0 and not state.pending and not state.flushing,
    "reentrant apply escaped its bounded retry series")
requestInside = false
assert(schedule() and Tick(), "fresh request after exhausted retry series failed")

-- The later cold-apply stages run in the same replay.
group = true
local layouts = 0
ns.GF = { RefreshHeaderLayout = function() layouts = layouts + 1; return nil, true end }
assert(schedule() and Tick() and not state.flushing and not state.failed and layouts == 1, "group stage failed")
group = false
assert(schedule() and Tick(), "request after the group stage failed")
assert(armed == 0 and #errors == 0, "a clean replay armed a retry or reported: " .. tostring(errors[1]))
assert(env.turnDepth == 0, "a finished replay left the turn count raised")
combat = true
assert(not schedule() and #timers == 0, "combat request applied immediately")
print("PASS uf_late_anchor_writer_recovery")
