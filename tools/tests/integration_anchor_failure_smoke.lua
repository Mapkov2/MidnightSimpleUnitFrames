-- Execute the real anchor registration, refresh and retry paths with a healthy provider. A provider that raises now
-- ends its turn at its own line; the failure modes need a child process per case (full-release checklist).
local root = assert(arg[1])
local frames, timers, reports, registrations = {}, {}, {}, {}
local env = setmetatable({}, { __index = _G })
env._G, env.UIParent, env.WorldFrame = env, {}, {}
env.issecretvalue = function() return false end
env.MSUF_DB = { general = { anchorToCooldown = false } }
env.MSUF_GlobalDB = {}
env.C_AddOns = { IsAddOnLoaded = function() return false, false end }
env.C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
env.geterrorhandler = function() return function(message) reports[#reports + 1] = message end end
local function Noop() end
local function Frame()
    local frame = { events = {}, hooks = {} }
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    function frame:SetScript(_, callback) self.callback = callback end
    function frame:HookScript(event, callback) self.hooks[event] = callback end
    function frame:GetWidth() return 200 end
    function frame:GetHeight() return 30 end
    function frame:IsShown() return self.shown ~= false end
    function frame:IsProtected() return false end
    function frame:GetName() return "anchor" end
    frame.SetPoint, frame.ClearAllPoints, frame.SetSize, frame.SetAllPoints = Noop, Noop, Noop, Noop
    frame.Show, frame.Hide, frame.SetFrameStrata, frame.SetFrameLevel = Noop, Noop, Noop, Noop
    frames[#frames + 1] = frame
    return frame
end
env.CreateFrame = Frame
local anchor = Frame()
env.EventRegistry = { RegisterCallback = function(_, event)
    registrations[event] = (registrations[event] or 0) + 1
end }
local ns = { Client = { Family = "Mainline", HostsCooldownManager = true },
    Util = { InCombat = function() return false end }, Optional = function() end,
    ExportPublic = function(_, value) return value end, Translate = function(text) return text end }
ns.Require = function(name)
    if name == "MSUF_PixelLayoutRegion" then return function(frame) return frame end end
    if name == "MSUF_UI" then return { HidePrompt = Noop, ShowPrompt = Noop } end
    error("unexpected dependency " .. name)
end
env.ArcUI_Public = { GetGroupAnchor = function() return anchor end }
local function Load(path)
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. path))
    setfenv(chunk, env)("MidnightSimpleUnitFrames", ns)
end
Load("Kernel/MSUF_Boundary.lua")
Load("Kernel/MSUF_SuiteLink.lua")
Load("Integrations/MSUF_Integration_ThirdPartyAnchors.lua")
local watcher = assert(frames[2])
watcher.callback(watcher, "PLAYER_LOGIN")
assert(registrations["SkironCooldownManager.AnchorProxy.SizeChanged"] == 1, "provider registration pass stopped early")
local steps = 0
while #timers > 0 do
    steps = steps + 1
    assert(steps < 100, "unbounded provider retry")
    table.remove(timers, 1)()
end
assert(#reports == 0 and ns.GetArcUICooldownAnchor() == anchor, "healthy provider control failed")
print("PASS integration_anchor_failure_smoke")
