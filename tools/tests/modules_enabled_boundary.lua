-- Query, enable and disable faults stay in their module's turn, commit nothing and retry.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local errors, ns = {}, { PublicGlobals = {} }
function ns.ExportPublic(name, value) ns.PublicGlobals[name] = value end
function ns.Require(name) return assert(ns[name] or ns.PublicGlobals[name], name) end
local env = setmetatable({ _G = false }, { __index = _G })
env._G = env
env.geterrorhandler = function() return function(message) errors[#errors + 1] = message end end
-- The client's secureexecuterange runs each pair in its own turn and reports a raise. No test goes on after a raise
-- without a catch, so this stand-in is structural: a pair whose module would raise now (Fault) is cut and its fault
-- reported, and the walk goes on.
local Fault
env.secureexecuterange = function(list, fn, ...)
    for i = 1, #list do
        local fault = Fault(list[i])
        if fault then errors[#errors + 1] = fault else fn(i, list[i], ...) end
    end
end
for _, name in ipairs({ "MSUF_Boundary.lua", "MSUF_Modules.lua" }) do
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/" .. name))
    setfenv(chunk, env)("test", ns)
end
local badQuery, badEnable, badDisable = true, true, true
local queryCount, enableCount, following = 0, 0, 0
local a = { order = 1, IsEnabled = function() queryCount = queryCount + 1 if badQuery then error("query-fault") end return true end,
    Enable = function() enableCount = enableCount + 1 if badEnable then error("enable-fault") end end,
    Disable = function() if badDisable then error("disable-fault") end end }
local late = { IsEnabled = function() error("late-query-fault") end }
-- The fault the module's turn would raise now; a cut transition counts as the attempt that raised.
function Fault(m)
    if m == late then return "late-query-fault" end
    if m ~= a then return nil end
    if badQuery then return "query-fault" end
    local desired = a.IsEnabled()
    if desired == (a.__msufEnabled == true) then return nil end
    if desired and badEnable then enableCount = enableCount + 1 return "enable-fault" end
    if not desired and badDisable then return "disable-fault" end
end
ns.MSUF_RegisterModule("a", a)
ns.MSUF_RegisterModule("b", { order = 2, Enable = function() following = following + 1 end })
ns.MSUF_ApplyModules()
assert(following == 1 and not a.__msufEnabled and a.__msufSwitchTo == nil, "query failure blocked following module or latched")
badQuery = false
ns.MSUF_ApplyModules()
assert(enableCount == 1 and not a.__msufEnabled, "enable failure committed state")
badEnable = false
ns.MSUF_ApplyModules()
ns.MSUF_ApplyModules()
assert(a.__msufEnabled and enableCount == 2 and following == 1, "retry/idempotence failed")
a.IsEnabled = function() return false end
ns.MSUF_ApplyModules()
assert(a.__msufEnabled and a.__msufSwitchTo == nil, "disable failure committed state or latched")
badDisable = false
ns.MSUF_ApplyModules()
assert(a.__msufEnabled == false and #errors == 3, "disable retry or error reporting failed")
ns.MSUF_RegisterModule("late", late)
assert(#errors == 4 and following == 1, "late registration escaped")
print("modules_enabled_boundary: PASS")

local nestedQuery, nestedEnable, nestedFollowing = 0, 0, 0
ns.MSUF_Modules, ns.MSUF_ModulesByKey = {}, {}
ns.__MSUF_ModulesApplied, ns.__MSUF_ModulesSorted = false, false
ns.MSUF_RegisterModule("nested-a", { order = 1,
    IsEnabled = function() nestedQuery = nestedQuery + 1 ns.MSUF_ApplyModules() return true end,
    Enable = function() nestedEnable = nestedEnable + 1 ns.MSUF_ApplyModules() end })
ns.MSUF_RegisterModule("nested-b", { order = 2, Enable = function() nestedFollowing = nestedFollowing + 1 end })
ns.MSUF_ApplyModules()
assert(nestedQuery == 1 and nestedEnable == 1 and nestedFollowing == 1, "reentrant query/enable applied twice")
print("modules_enabled_boundary: reentrancy PASS")

-- Late registrations must already be ordered in the immediate apply pass.
ns.MSUF_Modules, ns.MSUF_ModulesByKey = {}, {}
local queries = {}
local function Record(m)
    queries[#queries + 1] = m.key
    return false
end
ns.MSUF_RegisterModule("z", { order = 5, IsEnabled = Record })
ns.MSUF_RegisterModule("b", { order = 1, IsEnabled = Record })
queries = {}
ns.MSUF_RegisterModule("a", { order = 1, IsEnabled = Record })
assert(table.concat(queries, ",") == "a,b,z", "late apply must sort by order, then key")
queries = {}
ns.MSUF_RegisterModule("z", { order = 0, IsEnabled = Record })
assert(table.concat(queries, ",") == "z,a,b", "replacement must move without duplicating its key")
print("modules_enabled_boundary: late ordering PASS")
