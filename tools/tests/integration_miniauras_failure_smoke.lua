-- Without the MiniAuras API the discovery watcher stops at login. A registration or refresh that raises now ends its
-- turn at its own line; the retry after it needs a child process per case (full-release checklist).
local root = assert(arg[1])
local frames = {}
local env = setmetatable({}, { __index = _G })
env._G = env
local ns = { ExportPublic = function() end }
ns.Require = function() return function(unit) return unit == "party1" end end
ns.GF = { ForEachFrame = function(callback) callback({}, "party1") end,
    RegisterFrameRegistryObserver = function() return true end }
env.CreateFrame = function()
    local frame = { events = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, callback) self.callback = callback end
    frames[#frames + 1] = frame
    return frame
end
local function Load(path)
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. path))
    setfenv(chunk, env)("MidnightSimpleUnitFrames", ns)
end
Load("Kernel/MSUF_Boundary.lua")
Load("Integrations/MSUF_Integration_MiniAuras.lua")
local watcher = assert(frames[1], "absent API has no discovery watcher")
watcher.callback(watcher, "PLAYER_LOGIN")
assert(watcher.callback == nil and not watcher.events.ADDON_LOADED and not watcher.events.PLAYER_LOGIN,
    "absent API discovery did not stop at login")
print("PASS integration_miniauras_failure_smoke")
