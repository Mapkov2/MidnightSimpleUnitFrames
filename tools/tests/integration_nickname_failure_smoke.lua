-- Nickname lookups: the combat identity rule and the warm budget. A provider that raises now ends that lookup's turn
-- at its own line; its quarantine and retry need a child process per case (full-release checklist).
local root = assert(arg[1])
local resolver, combat = nil, false
local env = setmetatable({}, { __index = _G })
env._G = env
env.issecretvalue = function() return false end
env.UnitName = function(unit) return unit end
env.UnitFullName = function(unit) return unit, "Realm" end
env.InCombatLockdown = function() return combat end
local ns = { ExportPublic = function() end, UFText = { SetDisplayNameResolver = function(fn) resolver = fn end } }
local function Load(path)
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. path))
    setfenv(chunk, env)("MidnightSimpleUnitFrames", ns)
end
Load("Kernel/MSUF_Boundary.lua")
Load("Integrations/MSUF_Integration_NicknameProviders.lua")
local api = ns.API.Nicknames
if arg[2] ~= "budget" then
assert(api.RegisterProvider("fallback", function() return "Nick" end, 1))
combat = true
assert(resolver("unknown") == "unknown", "provider invoked for unknown combat identity")
combat = false
end
assert(api.RegisterProvider("budget", function() return "Budget" end, 200))
assert(resolver("party1") == "Budget")
-- Warm lookup and combat paths allocate nothing; these bypass all foreign calls.
local function Measure(unit)
    collectgarbage("collect")
    collectgarbage("stop")
    local instructions = 0
    local function Count() instructions = instructions + 1 end
    local before = collectgarbage("count")
    debug.sethook(Count, "", 1)
    for _ = 1, 100 do resolver(unit) end
    debug.sethook()
    local delta = collectgarbage("count") - before
    collectgarbage("restart")
    return instructions, delta
end
local count, kb = Measure("party1")
local _, kbAgain = Measure("party1")
kb = math.min(kb, kbAgain)
combat = true
local combatCount, combatKB = Measure("party1")
local _, combatKBAgain = Measure("party1")
combatKB = math.min(combatKB, combatKBAgain)
assert(kb == 0 and combatKB == 0, "cached name lookup allocated")
assert(count <= 11508 and combatCount <= 5008, "cached name lookup instruction budget grew")
print(string.format("PASS integration_nickname_failure_smoke warm=%d/100 combat=%d/100 KB=%.3f/%.3f", count, combatCount, kb, combatKB))
