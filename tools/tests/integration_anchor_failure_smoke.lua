-- Execute the real anchor registration, refresh and retry paths with a healthy provider. A provider that raises now
-- ends its turn at its own line; the failure modes need a child process per case (full-release checklist).
-- The cooldown prompts follow the real Unit Frames switch.
local root = assert(arg[1])
local SUITE = "MSUF_Suite_CooldownManager"
local function Noop() end
-- One login of the real files: general holds the saved switches, provider names a loaded cooldown addon.
local function Session(general, provider)
    local session = { frames = {}, timers = {}, reports = {}, prompts = {}, open = {}, registrations = {}, callbacks = {} }
    local env = setmetatable({}, { __index = _G })
    env._G, env.UIParent, env.WorldFrame = env, {}, {}
    env.issecretvalue = function() return false end
    env.InCombatLockdown = function() return session.combat == true end
    env.MSUF_DB = { general = general }
    env.MSUF_GlobalDB = {}
    env.MSUFSuite = { Installer = { IsOpen = function() return session.busy end } }
    env.C_AddOns = { IsAddOnLoaded = function(name) return name == provider, name == provider end }
    env.C_Timer = { After = function(_, callback) session.timers[#session.timers + 1] = callback end }
    env.geterrorhandler = function() return function(message) session.reports[#session.reports + 1] = message end end
    local function Frame()
        local frame = { events = {}, hooks = {} }
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:UnregisterAllEvents() self.events = {} end
        function frame:SetScript(_, callback) self.callback = callback end
        function frame:HookScript(event, callback) self.hooks[event] = callback end
        function frame:GetWidth() return 200 end
        function frame:GetHeight() return 30 end
        function frame:IsShown() return self.shown ~= false end
        function frame:IsProtected() return false end
        function frame:GetName() return "anchor" end
        frame.SetPoint, frame.ClearAllPoints, frame.SetSize, frame.SetAllPoints = Noop, Noop, Noop, Noop
        frame.Show, frame.Hide, frame.SetFrameStrata, frame.SetFrameLevel = Noop, Noop, Noop, Noop
        session.frames[#session.frames + 1] = frame
        return frame
    end
    env.CreateFrame = Frame
    session.anchor = Frame()
    if provider == "ArcUI" then env.ArcUI_Public = { GetGroupAnchor = function() return session.anchor end } end
    env.EventRegistry = { RegisterCallback = function(_, event, callback)
        session.registrations[event] = (session.registrations[event] or 0) + 1
        session.callbacks[event] = callback
    end }
    local bind
    local ns = { Client = { Family = "Mainline", HostsCooldownManager = true },
        Util = { InCombat = env.InCombatLockdown }, Optional = function() end,
        ExportPublic = function(_, value) return value end, Translate = function(text) return text end,
        EventBus = { Register = function(_, _, key, callback) if key == "MSUF_LIFECYCLE_BIND" then bind = callback end end,
            Unregister = Noop, UnregisterAll = Noop },
        FirstLoad6 = { SettleSavedVariables = Noop, GetLegacyProfileDB = Noop, AbortFirstBinding = Noop,
            ProtectSettingsAddedBeforeLogin = Noop, UnboundProfileForLogout = Noop,
            ArmProfileCheck = Noop, ArmFirstOpen = Noop },
        ProfileBinding = { Migrate = Noop },
        GetCharacterProfileKey = function() return "Tester-Realm" end,
        ClearRetiredProfilerData = Noop, ClearRetiredAssistantData = Noop, MSUF_ApplyModules = Noop,
        ProfileWorkbench = { CompactStoredPoints = Noop },
        History = { PrepareExternalWrite = Noop, SyncExternalHistoryState = Noop } }
    ns.Require = function(name)
        if name == "MSUF_PixelLayoutRegion" then return function(frame) return frame end end
        if name == "MSUF_InitProfiles" then return Noop end
        if name == "MSUF_UI" then
            return { HidePrompt = function(key) session.open[key] = nil end,
                IsPromptShown = function(key) return session.open[key] ~= nil end,
                ShowPrompt = function(key, spec) session.open[key], session.prompts[#session.prompts + 1] = spec, key end }
        end
        error("unexpected dependency " .. name)
    end
    for _, path in ipairs({ "Kernel/MSUF_Boundary.lua", "Kernel/MSUF_Lifecycle.lua", "Kernel/MSUF_SuiteLink.lua",
        "Integrations/MSUF_Integration_ThirdPartyAnchors.lua" }) do
        setfenv(assert(loadfile(root .. "/MidnightSimpleUnitFrames/" .. path)), env)("MidnightSimpleUnitFrames", ns)
    end
    ns.Castbars = { Config = { Invalidate = Noop } }
    session.ns = ns
    bind(nil, "MidnightSimpleUnitFrames")
    for i = 1, #session.frames do
        local frame = session.frames[i]
        if frame.events.PLAYER_LOGIN then frame.callback(frame, "PLAYER_LOGIN") end
    end
    function session.Drain()
        local steps = 0
        while #session.timers > 0 do
            steps = steps + 1
            assert(steps < 100, "unbounded provider retry")
            table.remove(session.timers, 1)()
        end
    end
    return session
end
local healthy = Session({ anchorToCooldown = false }, "ArcUI")
assert(healthy.registrations["SkironCooldownManager.AnchorProxy.SizeChanged"] == 1, "provider registration pass stopped early")
healthy.Drain()
assert(#healthy.reports == 0 and healthy.ns.GetArcUICooldownAnchor() == healthy.anchor, "healthy provider control failed")

local function Prompt(general, provider, after)
    local session = Session(general, provider)
    if after then after(session) end
    session.Drain()
    return session.prompts[1], session.ns.GetCooldownAnchorConsentDecision(SUITE)
end
local function Finished(session) session.callbacks["MSUFSuite.Installer.Finished"]() end
local function StopUnitFrames(session) assert(session.ns.Lifecycle.SetSystemWantedOff("unitframes", true)) end
for _, groupsOff in ipairs({ false, true }) do
    assert(Prompt({ groupFramesOff = groupsOff }, SUITE) == "MSUF_COOLDOWN_ANCHOR_CONSENT", "running Unit Frames were not asked")
    assert(Prompt({ groupFramesOff = groupsOff, anchorToCooldown = true }) == "MSUF_COOLDOWN_ANCHOR_MISSING",
        "running Unit Frames got no warning")
    local function Quiet(why, anchored, provider, after)
        local shown, answer = Prompt({ unitFramesOff = true, groupFramesOff = groupsOff, anchorToCooldown = anchored }, provider, after)
        assert(shown == nil and answer == nil, why .. " with Unit Frames off: " .. tostring(shown or answer))
    end
    Quiet("login asked about the cooldown layout", false, SUITE)
    Quiet("login warned about a missing cooldown bar", true)
    Quiet("login stored an answer nobody gave", true, SUITE)
    Quiet("the installer asked about the cooldown layout", false, SUITE, Finished)
end
assert(Prompt({ anchorToCooldown = true }, nil, StopUnitFrames) == nil, "the delayed warning ignored the switch")
-- Re-entering setup parks an unanswered question. A signal while still open
-- (Apply, back into a new session) must never restore it over that session.
for _, accept in ipairs({ false, true }) do
    local key, session = "MSUF_COOLDOWN_ANCHOR_CONSENT", Session({}, SUITE)
    session.Drain()
    assert(session.open[key], "no initial choice")
    local opened = assert(session.callbacks["MSUFSuite.Installer.Opened"], "missing installer reopen callback")
    session.busy = true
    opened()
    Finished(session)
    assert(not session.open[key] and session.ns.GetCooldownAnchorConsentDecision(SUITE) == nil, "setup covered or auto-answered")
    session.busy = false
    Finished(session)
    Finished(session)
    assert(session.open[key] and #session.prompts == 2, "one unanswered choice must return")
    if accept then session.open[key].onAccept() else session.open[key].onCancel() end
    opened()
    Finished(session)
    assert(not session.open[key] and #session.prompts == 2, "answered choice came back")
    assert(session.ns.GetCooldownAnchorConsentDecision(SUITE) == (accept and "accepted" or "declined"))
end
-- The delayed missing-bar warning can arrive before or during setup.
for _, before in ipairs({ true, false }) do
    local key = "MSUF_COOLDOWN_ANCHOR_MISSING"
    local general = { anchorToCooldown = true }
    local session = Session(general)
    if before then session.Drain() end
    session.busy = true
    session.callbacks["MSUFSuite.Installer.Opened"]()
    session.Drain()
    Finished(session)
    assert(not session.open[key], "missing-bar warning covered setup")
    session.busy = false
    Finished(session)
    assert(session.open[key], "parked missing-bar warning never returned")
    session.open[key] = nil -- explicitly closed
    session.callbacks["MSUFSuite.Installer.Opened"]()
    Finished(session)
    assert(not session.open[key], "dismissed warning was repeated")
    session = Session(general)
    session.busy = true
    session.Drain()
    general.anchorToCooldown = false
    session.busy = false
    Finished(session)
    assert(not session.open[key], "warning ignored the new profile")
end
do
    local key = "MSUF_COOLDOWN_ANCHOR_CONSENT"
    local session = Session({}, SUITE)
    session.Drain()
    session.ns.SetFrameSetupVisible(true)
    Finished(session)
    assert(not session.open[key], "a handoff from Suite covered Core setup")
    session.ns.SetFrameSetupVisible(false)
    assert(session.open[key], "leaving Core setup lost the parked choice")
end
do
    local key = "MSUF_COOLDOWN_ANCHOR_MISSING"
    local session = Session({ anchorToCooldown = true })
    session.busy = true
    session.Drain()
    session.combat, session.busy = true, false
    Finished(session)
    assert(not session.open[key], "combat opened a deferred missing-bar warning")
    for _, frame in ipairs(session.frames) do
        if frame.events.PLAYER_REGEN_ENABLED then
            frame.callback(frame, "PLAYER_REGEN_ENABLED")
            assert(not session.open[key] and frame.events.PLAYER_REGEN_ENABLED, "combat race lost pending warning")
            session.combat = false
            frame.callback(frame, "PLAYER_REGEN_ENABLED")
        end
    end
    assert(session.open[key], "warning did not return after combat")
end
-- A question already on screen closes with the frames it is about, and nobody answered it.
for key, provider in pairs({ MSUF_COOLDOWN_ANCHOR_CONSENT = SUITE, MSUF_COOLDOWN_ANCHOR_MISSING = "none" }) do
    local session = Session({ anchorToCooldown = provider ~= SUITE }, provider)
    session.Drain()
    assert(session.open[key], key .. " did not open")
    StopUnitFrames(session)
    assert(not session.open[key], key .. " stayed open after Unit Frames went off")
    assert(session.ns.GetCooldownAnchorConsentDecision(SUITE) == nil, "closing the question stored an answer")
end
print("PASS integration_anchor_failure_smoke")
