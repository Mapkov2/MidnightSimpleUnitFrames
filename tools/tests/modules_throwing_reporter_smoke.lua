-- Real module transitions: a raising one stops only its own turn, commits nothing and retries, and the following
-- module still gets its state in the same pass. The client reports the raise; MSUF has no reporter in this path.
local root = assert(arg[1])
local ns = { PublicGlobals = {} }
function ns.ExportPublic(name, value) ns.PublicGlobals[name] = value end
local cuts, attempts, fail, desired, following = 0, 0, true, true, 0
local module
local env = setmetatable({}, { __index = _G })
env._G = env
-- The client's secureexecuterange runs each pair in its own turn and reports a raise. Structural stand-in (no
-- catch): while fail is set the throwing module's pair is cut where its transition would raise, counted as that
-- attempt, and the walk goes on.
env.secureexecuterange = function(list, fn, ...)
    for key, value in next, list do
        if fail and value == module then
            attempts, cuts = attempts + 1, cuts + 1
        else
            fn(key, value, ...)
        end
    end
end
for _, name in ipairs({ "MSUF_Boundary.lua", "MSUF_Modules.lua" }) do
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/" .. name))
    setfenv(chunk, env)("test", ns)
end
local function Transition()
    attempts = attempts + 1
end
module = { order = 1, IsEnabled = function() return desired end, Enable = Transition, Disable = Transition }
local nextModule = { order = 2, IsEnabled = function() return desired end,
    Enable = function() following = following + 1 end, Disable = function() following = following + 1 end }
ns.MSUF_RegisterModule("throwing", module)
ns.MSUF_RegisterModule("following", nextModule)
local function Failure(expectedAttempts, expectedFollowing)
    ns.MSUF_ApplyModules()
    assert(module.__msufSwitchTo == nil, "a raising transition latched the module lock")
    assert(attempts == expectedAttempts and following == expectedFollowing, "retry/following module was blocked")
    assert(nextModule.__msufEnabled == desired, "following module missed its state in the same pass")
end
Failure(1, 1)
assert(not module.__msufEnabled, "failed enable committed state")
Failure(2, 1) -- The desired state is unchanged: the failed enable must retry.
fail = false
ns.MSUF_ApplyModules()
assert(module.__msufEnabled and attempts == 3, "same module could not retry enable")
fail, desired = true, false
Failure(4, 2)
assert(module.__msufEnabled, "failed disable committed state")
Failure(5, 2) -- An unchanged disable also retries without blocking the next module.
fail = false
ns.MSUF_ApplyModules()
ns.MSUF_ApplyModules()
assert(module.__msufEnabled == false and attempts == 6 and following == 2 and cuts == 4, "retry/idempotence failed")
print("PASS module isolation: raising transition in its own turn, same-pass following state, unchanged enable/disable retries")
