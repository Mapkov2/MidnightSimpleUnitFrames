-- module_switch_runtime_smoke.lua <repoRoot> <flavor>
--
-- The Unit Frames and Group Frames off switches (general.unitFramesOff,
-- general.groupFramesOff; Kernel/MSUF_Lifecycle.lua). The flavor's real core
-- load graph logs in inside the fake client of tools/tests/client_world.lua
-- with a saved current-schema profile, then lives through a loading screen,
-- a combat edge, roster and target changes, a switch to a profile with both
-- systems on and every queued timer. Each
-- event registration, shown OnUpdate script and live ticker is attributed to
-- the file whose code asked for it.
--
-- An off system must be dead after that reload: no frame of it, and no
-- registration from its files (files shared by both systems count only when
-- both are off). With both on, the unit frames and the party header still
-- build as before. Every profile has the group extras on: pet frames and healer
-- mana (the player is a healer), and the buff coverage icons on WoW Forever.
-- Every profile also shows each class power bar without the Player frame.
-- Group Frames also share the anchor freeze, late anchors and pixel relayout.

local root = assert(arg and arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()

local function Check(condition, message)
    if not condition then error(flavor .. ": " .. message, 2) end
end

-- Path patterns below MidnightSimpleUnitFrames/. The kick-ready engine also
-- serves the Suite's nameplates, so it keeps running with the castbars off.
local KEPT = { "^Castbars/MSUF_InterruptReady" }
local UNIT_ONLY = {
    "^Castbars/", "^ClassPower/", "^Game/Shared/ClassPower/", "^Game/Forever/ClassPower%.lua$",
    "^UnitFrames/Engine/MSUF_UF_Factory", "^UnitFrames/Range/MSUF_UF_RangeFade",
    "^Features/Gameplay/MSUF_Feature_Arena",
}
local GROUP_ONLY = { "^UnitFrames/Engine/Group/", "^GroupFrames/", "^UnitFrames/Range/MSUF_UF_Group_RangeFade", "^Game/Forever/GroupFrames/" }
local SHARED = {
    "^Libs/MSUFUnitFrames/", "^UnitFrames/", "^Auras3/", "^Game/Shared/UnitFrames/", "^Game/Forever/UnitFrames/",
    "^Runtime/MSUF_UnitTooltips%.lua$", "^Integrations/MSUF_Integration_ThirdPartyAnchors%.lua$",
}
local FACTORY = "UnitFrames/Engine/MSUF_UF_Factory.lua"

local function Matches(path, list)
    for i = 1, #list do if path:find(list[i]) then return true end end
    return false
end

-- "unitframes", "groupframes", "frames" (both) or nil for every other file.
local function SystemOf(path)
    if Matches(path, KEPT) then return nil end
    if Matches(path, GROUP_ONLY) then return "groupframes" end
    if Matches(path, UNIT_ONLY) then return "unitframes" end
    if Matches(path, SHARED) then return "frames" end
    return nil
end

local CORE = "MidnightSimpleUnitFrames/"
local function Caller()
    for level = 3, 40 do
        local info = debug.getinfo(level, "Sl")
        if not info then break end
        local source = (info.source or ""):gsub("\\", "/")
        local at = source:find(CORE, 1, true)
        if at and not source:find("Kernel/MSUF_EventBus.lua", 1, true) then
            return source:sub(at + #CORE), info.currentline
        end
    end
    return "?", 0
end

-- Opt-in castbar extras with a driver of their own. Every profile asks for them, so each switch path below meets them.
local function WithExtras(general)
    general.showGCDBar, general.gcdBarDetached, general.gcdBarIdle = true, true, true
    general.castbarTimers = { breath = { enabled = true } }
    return general
end
-- What the extras still run: "" once they are dead.
local function LiveExtras(world)
    local out = {}
    for _, frame in ipairs(world.widgets.frames) do
        local name = frame:GetName()
        if name == "MSUF_GCDBarDriver" and frame.events.UNIT_SPELLCAST_SUCCEEDED then out[#out + 1] = "GCD event" end
        if name == "MSUF_DetachedGCDBar" and frame:IsShown() then out[#out + 1] = "GCD bar" end
        if frame.events.MIRROR_TIMER_START then out[#out + 1] = "timer events" end
    end
    local breath = world.core.TimerBars.States.breath.frame
    if breath and breath:IsShown() then out[#out + 1] = "breath bar" end
    if world.env.MirrorTimerContainer.mirrorTimers[1]:GetAlpha() ~= 1 then out[#out + 1] = "hidden Blizzard breath bar" end
    return table.concat(out, ", ")
end

-- The Rogue's combo points with a mark, the Alternative Mana bar with a value rule and the second health bar.
local function ResourceBars()
    return { classPowerIndependentVisibility = true, showAltMana = true, altManaIndependentVisibility = true, altManaHideWhenEmpty = true,
        playerHPBarEnabled = true, playerHPBarIndependentVisibility = true,
        resourceMarks = { { target = "CLASS", resource = "ALL", mode = "PERCENT", value = 50, width = 2, color = { 1, 1, 1 }, mark = true } } }
end

-- Three pets in columns of two need both pet headers.
local function Party(partyAnchor)
    return { enabled = true, anchorToFrame = partyAnchor, showSolo = true, petsEnabled = true, petsColumns = 2, petsMaxCount = 3,
        healerManaEnabled = true,
        buffCoverageEnabled = true, buffCoverageCombat = true }
end

-- partyAnchor: the global name of a frame the party is attached to. TestProvider exists at login.
-- moonkin: the player is a Balance Druid in Moonkin Form instead of a Rogue.
-- totems: Blizzard's TotemFrame, with a totem out, on its PlayerFrame.
local function NewWorld(partyAnchor, moonkin, totems)
    local world = World.New(root, flavor)
    local env = world.env
    env.UnitGroupRolesAssigned = function() return "HEALER" end
    env.UnitIsConnected, env.UnitIsVisible = function() return true end, function() return true end
    env.GetNumSubgroupMembers = function() return 0 end
    -- The buff coverage's reads under an aura restriction, of buffs that are never secret.
    world.restrictedReads = 0
    env.C_UnitAuras = setmetatable({ GetUnitAuras = function() return {} end, GetUnitAuraBySpellID = function()
        if Caller():find("GroupFrames_BuffCoverage", 1, true) then world.restrictedReads = world.restrictedReads + 1 end
    end }, { __index = env.C_UnitAuras })
    env.C_Secrets = setmetatable({ GetSpellAuraSecrecy = function() return 0 end }, { __index = env.C_Secrets })
    env.Enum = setmetatable({ SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 },
        AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 },
        AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 } }, { __index = env.Enum })
    env.MAX_TOTEMS, env.MAX_BOSS_FRAMES = 4, 5
    env.TotemFrame = false
    if totems then
        env.PlayerFrame = env.CreateFrame("Frame", "PlayerFrame", env.UIParent)
        env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.PlayerFrame)
        env.TotemFrame:SetPoint("TOPRIGHT", env.PlayerFrame, "BOTTOMRIGHT", 0, 20)
        env.TotemFrame.Update = function() end
    end
    env.UnitName = function() return "Tester", nil end
    env.GetRealmName = function() return "Realm" end
    env.UnitHealth, env.UnitHealthMax = function() return 100 end, function() return 100 end
    env.UnitPower, env.UnitPowerMax = function() return 0 end, function() return 5 end
    -- Combo points are a class resource on every client.
    env.UnitClass, env.UnitPowerType = function() return "Rogue", "ROGUE", 4 end, function() return 3, "ENERGY" end
    env.Enum.PowerType = setmetatable({ Mana = 0, Energy = 3, ComboPoints = 4, LunarPower = 8 }, { __index = env.Enum.PowerType })
    if moonkin then
        env.UnitClass = function() return "Druid", "DRUID", 11 end
        -- WoW Forever has no Astral Power: its Moonkin keeps Mana.
        env.UnitPowerType = function() if flavor == "Mainline" then return 8, "LUNAR_POWER" end return 0, "MANA" end
        env.C_SpecializationInfo = setmetatable({ GetSpecialization = function() return 1 end }, { __index = env.C_SpecializationInfo })
    end
    env.UnitHasVehicleUI = function() return false end
    if flavor == "Mainline" then
        env.C_Spell = setmetatable({ GetSpellCooldownDuration = function() end }, { __index = env.C_Spell })
    end
    -- The player is under water: Blizzard's breath bar runs in its first mirror timer.
    env.GetMirrorTimerInfo = function(index)
        if index == 1 then return "BREATH", 65000, 180000, -1, false, "Breath" end
        return "UNKNOWN", 0, 0, 0, false, ""
    end
    env.GetMirrorTimerProgress = function() return 65000 end
    local native = env.CreateFrame("Frame", nil, env.UIParent)
    native.timer = "BREATH"
    env.MirrorTimerContainer = { mirrorTimers = { native } }
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetRoundLayoutToNearestPixel", "SetScaleAnimationMode", "SetTextureSliceMargins",
        "SetTextureSliceMode", "SetToFinalAlpha", "SetVertexColorFromBoolean", "GetTargetInfo" }) do
        if methods[name] == nil then methods[name] = function() end end
    end
    if methods.IsForbidden == nil then methods.IsForbidden = function() return false end end
    if methods.GetAllowRadialWheel == nil then methods.GetAllowRadialWheel = function() return false end end
    methods.GetEffectiveScale = function() return 1 end
    if partyAnchor then
        methods.GetCenter = function() return 400, 300 end
        env.TestProvider, env.LateProvider = env.CreateFrame("Frame", "TestProvider", env.UIParent), false
        env.TestProvider:SetSize(100, 20)
        env.TestProvider:SetPoint("CENTER", env.UIParent, "CENTER", 0, 0)
    end

    return world
end

-- plain: the login alone, without the profile switch at its end. prepare(env) runs before any addon file loads.
local function Login(general, partyAnchor, plain, moonkin, totems, prepare)
    local world = NewWorld(partyAnchor, moonkin, totems)
    if prepare then prepare(world.env) end
    local env, methods = world.env, world.widgets.Methods
    -- Who asked: [frame][event or "OnUpdate"] = "file:line".
    local owner = setmetatable({}, { __mode = "k" })
    local function Note(frame, what)
        local file, line = Caller()
        owner[frame] = owner[frame] or {}
        owner[frame][what] = file .. ":" .. line
    end
    local register, registerUnit, setScript = methods.RegisterEvent, methods.RegisterUnitEvent, methods.SetScript
    methods.RegisterEvent = function(self, event, ...) Note(self, event) return register(self, event, ...) end
    methods.RegisterUnitEvent = function(self, event, ...) Note(self, event) return registerUnit(self, event, ...) end
    methods.SetScript = function(self, script, handler, ...)
        if script == "OnUpdate" and handler then Note(self, "OnUpdate") end
        return setScript(self, script, handler, ...)
    end
    -- SecureGroupPetHeader_OnLoad
    local createFrame = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template, ...)
        local frame = createFrame(kind, name, parent, template, ...)
        if template == "SecureGroupPetHeaderTemplate" then
            for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "UNIT_NAME_UPDATE", "UNIT_PET" }) do frame:RegisterEvent(event) end
        end
        return frame
    end
    local tickers = {}
    local newTicker = env.C_Timer.NewTicker
    env.C_Timer.NewTicker = function(delay, callback, iterations)
        local ticker = newTicker(delay, callback, iterations)
        local file, line = Caller()
        tickers[#tickers + 1] = { ticker = ticker, at = file .. ":" .. line }
        return ticker
    end

    local paths = World.Graph(root, World.CoreTOC(world.client.tocSuffix or flavor), env.GetLocale(),
        world.client.isForever and "camelot" or nil)
    world:LoadGraph("MidnightSimpleUnitFrames", paths, world.core)
    local failure = world:FirstFailure()
    Check(failure == nil, "load failed in " .. tostring(failure and failure.file) .. ": " .. tostring(failure and failure.message))
    local core = world.core
    world:LoadSavedVariables("MidnightSimpleUnitFrames", {
        MSUF_GlobalDB = {
            profiles = { Switches = {
                _msufProfileSchema = core.ProfilePolicy.CurrentSchema,
                general = WithExtras(general),
                bars = ResourceBars(),
                gf_party = Party(partyAnchor),
            },
            -- Both switches on: a switch to it must not start an off system before the reload.
            Plain = {
                _msufProfileSchema = core.ProfilePolicy.CurrentSchema,
                general = WithExtras({}),
                bars = ResourceBars(),
                gf_party = Party(partyAnchor),
            },
            Off = {
                _msufProfileSchema = core.ProfilePolicy.CurrentSchema,
                general = WithExtras({ unitFramesOff = true, groupFramesOff = true }),
                bars = ResourceBars(),
                gf_party = Party(),
            } },
            char = { ["Tester-Realm"] = { activeProfile = "Switches" } },
        },
    })
    -- A raise in any handler or timer ends the run: the client would report it too.
    local function Settle()
        local timers, n = world.widgets.timers, 0
        while #timers > 0 and n < 3000 do
            local entry = table.remove(timers, 1)
            n = n + 1
            if not entry.cancelled and type(entry.callback) == "function" then entry.callback() end
        end
    end
    -- Every module switch reload prompt the core shows: { key, text, reload }.
    local prompts, showPrompt = {}, core.UI.ShowPrompt
    core.UI.ShowPrompt = function(key, spec, style)
        if key == "MSUF2_MODULE_SWITCH_RELOAD" then prompts[#prompts + 1] = { key = key, text = spec.text, reload = spec.reload } end
        return showPrompt(key, spec, style)
    end
    world:FireEvent("PLAYER_LOGIN")
    world:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    Settle()
    world:EnterCombat()
    world:FireEvent("PLAYER_TARGET_CHANGED")
    world:FireEvent("GROUP_ROSTER_UPDATE")
    world:LeaveCombat()
    Settle()
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Settle()
    if not plain then
        Check(world.env.MSUF_SwitchProfile("Plain") == true, "the profile switch failed")
        Settle()
    end

    -- [system] = { "file:line event" }, as it is right now.
    local function Live()
        local live = { unitframes = {}, groupframes = {}, frames = {} }
        local function Add(at, what, shared)
            local path = at:gsub(":%d+$", "")
            local system = shared and path == FACTORY and "frames" or SystemOf(path)
            if system then live[system][#live[system] + 1] = at .. " " .. what end
        end
        local frames = world.widgets.frames
        for i = 1, #frames do
            local frame = frames[i]
            local asked = owner[frame] or {}
            local events = rawget(frame, "events") or {}
            local shared = events.PLAYER_REGEN_DISABLED or events.DISPLAY_SIZE_CHANGED
            for event in pairs(events) do Add(asked[event] or "?", event, shared) end
            local scripts = rawget(frame, "scripts")
            if scripts and scripts.OnUpdate and frame:IsShown() then Add(asked.OnUpdate or "?", "OnUpdate") end
        end
        for _, entry in ipairs(tickers) do
            local ticker = entry.ticker
            if not (ticker and (ticker.cancelled or (ticker.IsCancelled and ticker:IsCancelled()))) then Add(entry.at, "ticker") end
        end
        return live
    end
    if flavor == "Forever" and not core.Lifecycle.SystemOff("groupframes") then
        -- The fake header creates no children. Coverage watches units only after a live frame binds them.
        for _, line in ipairs(Live().groupframes) do
            Check(not line:find("GroupFrames_BuffCoverage.lua:%d+ UNIT_AURA"), "buff coverage watched an empty header")
        end
        local header = assert(core.GF.headers.party)
        local child = env.CreateFrame("Button", nil, header, header:GetAttribute("template"))
        header:SetAttribute("child1", child)
        child:SetAttribute("unit", "player")
        core.GF.ScanHeader("party", "party")
        Settle()
        Check(core.GF.FrameForUnit("player"), "the solo party member did not bind")
    end
    return world, core, Live(), Settle, prompts, Live
end

local function Leftovers(live, systems)
    local counts, out = {}, {}
    for _, system in ipairs(systems) do
        for _, line in ipairs(live[system]) do counts[line] = (counts[line] or 0) + 1 end
    end
    for line, n in pairs(counts) do out[#out + 1] = n > 1 and (line .. " x" .. n) or line end
    table.sort(out)
    return out
end

-- What class power still runs and shows: "" once it is dead.
local function LiveClassPower(world, live)
    local out = {}
    for _, line in ipairs(Leftovers(live, { "unitframes" })) do
        if line:find("ClassPower", 1, true) then out[#out + 1] = line end
    end
    for _, frame in ipairs(world.widgets.frames) do
        local name = frame:GetName()
        if frame:IsShown() and (name == "MSUF_ClassPowerContainer" or name == "MSUF_AltManaContainer" or name == "MSUF_ClassPowerPlayerHealthBar") then
            out[#out + 1] = name
        end
    end
    return table.concat(out, ", ")
end

local function CountFrames(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

-- Settle runs the timers only; class power and the Edit Mode samples come through the next-frame queue, one step a frame.
local function RunFrames(core, Settle, count)
    local scheduler = core.Scheduler.frame
    for _ = 1, count do
        Settle()
        local flush = scheduler:GetScript("OnUpdate")
        if flush then flush(scheduler, 0) end
    end
end

local function ShownUnits(core)
    local shown = {}
    for unit, frame in pairs(core.UF.frames) do
        if frame:IsShown() then shown[#shown + 1] = unit end
    end
    table.sort(shown)
    return table.concat(shown, ", ")
end

-- The group extras still running: their shown blocks and what their two files registered.
local function Extras(core, live)
    local out = {}
    for _, key in ipairs({ "PetsBlock", "Pets", "HealerMana" }) do
        local block = core.PublicGlobals["MSUF_GroupAdditional_" .. key]
        if block and block:IsShown() then out[#out + 1] = key end
    end
    for _, line in ipairs(Leftovers(live, { "groupframes" })) do
        if line:find("GroupFrames_Additional", 1, true) or line:find("GroupFrames_BuffCoverage", 1, true) then out[#out + 1] = line end
    end
    return table.concat(out, ", ")
end

-- What still reaches an off system's extras: a queued style change, the roster, a font change, the Edit Mode samples.
local function PokeExtras(world, core, Settle)
    world:FireEvent("GROUP_ROSTER_UPDATE")
    world:EnterCombat()
    world:LeaveCombat()
    core.GF.RefreshFonts()
    core.GF.RefreshAdditionalGroups()
    core.GF.ShowAdditionalGroupPreview("party", 5)
    Settle()
end

-- A PvP match restricts auras and one of them changes: WoW Forever reads what it still can half a second later.
local function QueueRestrictedRead(world)
    world:FireEvent("ADDON_RESTRICTION_STATE_CHANGED", 3, 1)
    world:FireEvent("UNIT_AURA", "player", { isFullUpdate = true })
    world.restrictedReads = 0
end

-- Edit Mode movers by system: the group blocks are gf_*, the unit frame elements are these.
local UNIT_MOVERS = { "^external:msuf%.gcd:", "^player$", "^target$", "^focus$", "^targettarget$", "^focustarget$", "^pet$", "^pettarget$",
    "^boss$", "^arena$", "^arena_trinket$", "^castbar_", "^classpower$", "^power_", "^aura" }
local function MoverSystem(key)
    if key:find("^gf_") then return "groupframes" end
    if Matches(key, UNIT_MOVERS) then return "unitframes" end
end

-- Exercise the live mirror timer through its registered events and the common tick painter.
local function CheckTimerPaint(world, core)
    local bars, g = core.TimerBars, world.env.MSUF_DB.general
    local state, driver = bars.States.breath
    for _, widget in ipairs(world.widgets.frames) do
        if widget.events.MIRROR_TIMER_START then driver = widget break end
    end
    local event = assert(driver:GetScript("OnEvent"))
    local frame = state.frame
    local bar, time = frame.statusBar, frame.timeText
    local color, alpha, shown = bar.SetStatusBarColor, frame.SetAlpha, frame.SetShown
    local setText, formatted = time.SetText, time.SetFormattedText
    local colors, alphas, shows, texts = 0, 0, 0, 0
    function bar:SetStatusBarColor(...) colors = colors + 1 return color(self, ...) end
    function frame:SetAlpha(...) alphas = alphas + 1 return alpha(self, ...) end
    function frame:SetShown(...) shows = shows + 1 return shown(self, ...) end
    function time:SetText(...) texts = texts + 1 return setText(self, ...) end
    function time:SetFormattedText(...) texts = texts + 1 return formatted(self, ...) end
    local originalTime = g.showPlayerCastTime
    g.showPlayerCastTime = false
    bars.Apply()
    Check(time:GetAlpha() == 0, "time fixture is visible")
    colors, alphas, shows, texts = 0, 0, 0, 0
    for i = 1, 10 do
        state.value = 65000 - i * 1000
        event(driver, "MIRROR_TIMER_PAUSE", "BREATH", false)
    end
    Check(colors == 0 and alphas == 0 and shows == 0, "timer repainted unchanged colour, opacity or visibility")
    Check(texts == 0, "hidden timer time was written")
    state.lowWarning, state.warningPercent = true, 50
    bars.Paint(state, .1, false)
    bars.Paint(state, .2, false)
    Check(colors == 1 and alphas == 2, "warning colour repeated or pulse stopped")
    state.paused = true
    bars.Paint(state, .3, false)
    Check(frame:GetAlpha() == 1, "pause retained pulse")
    state.paused, state.rising = false, true
    bars.Paint(state, .4, false)
    Check(colors == 2 and frame:GetAlpha() == 1, "recovery did not restore timer appearance")
    event(driver, "MIRROR_TIMER_STOP", "BREATH")
    Check(not frame:IsShown(), "timer did not stop")
    g.showPlayerCastTime = true
    bars.Apply()
    Check(frame:IsShown() and time:GetAlpha() == 1 and texts > 0, "re-enabled timer lost visible time")
    local oldR, oldG, oldB = state.r, state.g, state.b
    local before = colors
    Check(bars.SetColor("breath", .31, .54, .82) and colors > before, "style change retained a cached timer colour")
    Check(bars.SetColor("breath", oldR, oldG, oldB), "timer colour restore failed")
    Check(bars.SetPreview(true), "timer preview refused")
    event(driver, "MIRROR_TIMER_STOP", "BREATH")
    Check(frame:IsShown() and bars.IsPreview(), "stopped preview disappeared")
    event(driver, "PLAYER_REGEN_DISABLED")
    Check(not bars.IsPreview() and not frame:IsShown(), "combat kept an inactive preview visible")
    bar.SetStatusBarColor, frame.SetAlpha, frame.SetShown = color, alpha, shown
    time.SetText, time.SetFormattedText = setText, formatted
    g.showPlayerCastTime = originalTime
    bars.Apply()
end

-- Both on: the switches change nothing. Its frame count (it differs per flavor) is the bar below.
local bothOnFrames
do
    local world, core, live, Settle = Login({})
    local extras = flavor == "Mainline" and "GCD event, timer events, GCD bar, " or flavor == "Forever" and "timer events, "
        or "GCD event, timer events, "
    Check(LiveExtras(world) == extras .. "breath bar, hidden Blizzard breath bar", "with both systems on the castbar extras run " .. LiveExtras(world))
    CheckTimerPaint(world, core)
    Check(core.Lifecycle.SystemOff("unitframes") == false and core.Lifecycle.SystemOff("groupframes") == false,
        "systems reported off without a switch")
    Check(core.HostAPI.UnitFramesOff() == false, "the host API reports Unit Frames off with both systems on")
    bothOnFrames = CountFrames(core.UF.frames)
    Check(core.UF.spawned == true and bothOnFrames > 0,
        "unit frames did not spawn with both systems on (" .. tostring(core.UF.spawned) .. ", " .. bothOnFrames .. " frames)")
    Check(core.GF.headers.party ~= nil, "the party header was not built with both systems on")
    local extras = Extras(core, live)
    for _, part in ipairs({ "PetsBlock", "HealerMana", "UNIT_POWER_UPDATE", "UNIT_PET x2", flavor == "Forever" and "UNIT_AURA" or "Pets" }) do
        Check(extras:find(part, 1, true), "the group extras do not run with both systems on (harness broken), no " .. part .. " in: " .. extras)
    end
    QueueRestrictedRead(world)
    Settle()
    Check((world.restrictedReads > 0) == (flavor == "Forever"), "the buff coverage read " .. world.restrictedReads .. " time(s) under a restriction")
    Check(#live.unitframes > 0 and #live.frames > 0, "the attribution saw no unit frame registration (harness broken)")
    local EM2 = core.PublicGlobals.MSUF_EM2
    Check(EM2.State.Enter("player") == true, "Edit Mode did not open with both systems on")
    RunFrames(core, Settle, 12)
    local movers = EM2.Movers.All()
    Check(movers.player and movers.player:IsShown() and movers.gf_party and movers.gf_party:IsShown(),
        "Edit Mode shows no player or party mover with both systems on (harness broken)")
    for _, unit in ipairs({ "boss1", "arena1" }) do
        local frame = core.UF.frames[unit]
        Check(not frame or frame:IsShown(), "Edit Mode shows no " .. unit .. " sample with both systems on (harness broken)")
    end
    EM2.State.Exit()
end

-- Turned off while running: refused in combat, else written and ended at once (back after a reload only).
do
    local world, core, _, Settle, prompts, Live = Login({})
    local Lifecycle, UF, GF, env = core.Lifecycle, core.UF, core.GF, world.env
    Check(UF.frames.player and UF.frames.player:IsShown() and GF.headers.party and GF.headers.party:IsShown(),
        "the player frame and the party header were not shown before the stop")
    world:EnterCombat()
    Check(Lifecycle.SetSystemWantedOff("unitframes", true) == false and not Lifecycle.SystemWantedOff("unitframes"),
        "the switch wrote in combat")
    world:LeaveCombat()
    -- The event-derived combat edge precedes InCombatLockdown(): SetSystemWantedOff must still refuse.
    Check(core.PublicGlobals.MSUF_IsConfigCombatLocked("PLAYER_REGEN_DISABLED") == true and not env.InCombatLockdown(),
        "combat edge did not arm ahead of InCombatLockdown")
    Check(Lifecycle.SetSystemWantedOff("unitframes", true) == false and not Lifecycle.SystemWantedOff("unitframes")
        and not Lifecycle.SystemOff("unitframes"), "the switch wrote on the combat edge before lockdown")
    core.PublicGlobals.MSUF_IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
    -- Turning Unit Frames off for the session must keep the saved boss and arena castbar preferences.
    local savedBoss, savedBossOn = env.MSUF_DB.general.bossCastbarBackend, env.MSUF_DB.general.enableBossCastbar
    local savedArena, savedArenaOn = env.MSUF_DB.general.arenaCastbarBackend, env.MSUF_DB.general.enableArenaCastbar
    -- Group Frames still run here. The first zoning is queued before the stop and flushes after it.
    local function StoppedFramesListen(when)
        Settle()
        local listening = {}
        for unit, frame in pairs(UF.frames) do
            local n = CountFrames(frame.events)
            if n > 0 then listening[#listening + 1] = unit .. " " .. n end
        end
        table.sort(listening)
        Check(#listening == 0, when .. " registered events on stopped unit frame(s): " .. table.concat(listening, ", "))
    end
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    local registry = core.EditModeController.Registry
    local host = env.CreateFrame("Frame", nil, env.UIParent)
    local follower = registry.AnchorParent(host, "castbar_player", "CENTER")
    Check(follower._msufFollows and follower._msufFollows == core.Castbars.Frames.player, "missing player castbar before stop")
    Check(Lifecycle.SetSystemWantedOff("unitframes", true) == true, "turning Unit Frames off was refused")
    Check(not follower._msufFollows, "Unit Frames stop left a hidden castbar attached")
    registry.ReleaseAnchor(host)
    StoppedFramesListen("a zoning queued before the stop")
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    StoppedFramesListen("zoning")
    UF.RefreshVisuals("player")
    StoppedFramesListen("a menu refresh")
    Check(GF.headers.party:IsShown(), "stopping Unit Frames hid the running party header")
    GF.RefreshFonts()
    Check(GF.ShowAdditionalGroupPreview("party", 5) == true, "the extras' Edit Mode samples did not show before the stop")
    QueueRestrictedRead(world)
    Check(env.MSUF_DB.general.bossCastbarBackend == savedBoss and env.MSUF_DB.general.enableBossCastbar == savedBossOn,
        "stopping Unit Frames overwrote the saved boss castbar preference")
    Check(env.MSUF_DB.general.arenaCastbarBackend == savedArena and env.MSUF_DB.general.enableArenaCastbar == savedArenaOn,
        "stopping Unit Frames overwrote the saved arena castbar preference")
    for _, kind in ipairs({ "boss", "arena" }) do
        local bars = core.Castbars.Pools.live[kind]
        for i = 1, bars and #bars or 0 do
            Check(next(bars[i].events) == nil, "stopped " .. kind .. " castbar kept events registered")
        end
    end
    Check(Lifecycle.SetSystemWantedOff("groupframes", true) == true, "turning Group Frames off was refused")
    Check(Extras(core, Live()) == "", "group extras still run after the stop: " .. Extras(core, Live()))
    Check(GF.GetAdditionalEditPreviewFrame("party", "pets") == nil, "the extras' Edit Mode samples are still shown after the stop")
    for _, owner in ipairs({ "additional-groups", "buff-coverage" }) do
        Check(not GF.UnregisterRuntimeObserver(owner) and not GF.UnregisterFrameRegistryObserver(owner), owner .. " still observes the stopped group frames")
    end
    PokeExtras(world, core, Settle)
    Check(world.restrictedReads == 0, "the buff coverage read " .. world.restrictedReads .. " aura(s) after the stop")
    Check(Extras(core, Live()) == "", "group extras came back after the stop: " .. Extras(core, Live()))
    Check(GF.GetAdditionalEditPreviewFrame("party", "pets") == nil, "the extras' Edit Mode samples came back after the stop")
    Check(env.MSUF_DB.general.unitFramesOff == true and env.MSUF_DB.general.groupFramesOff == true, "the switches were not written")
    Check(Lifecycle.SystemOff("unitframes") and Lifecycle.SystemOff("groupframes"), "a stopped system still reads as running")
    Check(core.HostAPI.UnitFramesOff() == true, "the host API reports stopped Unit Frames as running")
    Check(LiveExtras(world) == "", "the stop left " .. LiveExtras(world))
    -- A profile apply, and turning back on before the reload, must not bring them back.
    Check(Lifecycle.SetSystemWantedOff("unitframes", false) == true and env.MSUF_DB.general.unitFramesOff == nil,
        "turning Unit Frames back on was not written")
    Check(env.MSUF_SwitchProfile("Switches") == true, "the profile switch after the stop failed")
    -- The new profile has Group Frames on while they stay stopped: one reload prompt, for them only.
    Check(#prompts == 1 and prompts[1].text:find("Group Frames start after a reload", 1, true)
        and not prompts[1].text:find("Unit Frames", 1, true), "the profile switch after the stop did not offer the reload")
    Check(ShownUnits(core) == "", "unit frame(s) still shown after the stop: " .. ShownUnits(core))
    local castbar = env.MSUF_PlayerCastBar
    Check(not (castbar and castbar:IsShown()), "the MSUF player castbar is still shown after the stop")
    Check(LiveExtras(world) == "", "the profile switch after the stop revived " .. LiveExtras(world))
    local party = GF.headers.party
    Check(not (party and party:IsShown()), "the party header is still shown after the stop")
    local castbars = core.Castbars.Config
    Check(castbars.Read("player").backend == "BLIZZARD" and castbars.Read("target").backend == "HIDE",
        "the castbars did not hand over after the stop")
    local classPower = core.MSUF_ModulesByKey.ClassPower
    Check(classPower and classPower.__msufEnabled ~= true, "the class power module still runs after the stop")
    local EM2 = core.PublicGlobals.MSUF_EM2
    Check(EM2.State.Enter("player") ~= nil, "Edit Mode did not open after the stop")
    RunFrames(core, Settle, 12)
    local movers = {}
    for key, mover in pairs(EM2.Movers.All()) do
        if mover:IsShown() and MoverSystem(key) then movers[#movers + 1] = key end
    end
    table.sort(movers)
    Check(#movers == 0, "Edit Mode shows mover(s) after the stop: " .. table.concat(movers, ", "))
    Check(ShownUnits(core) == "", "Edit Mode showed the stopped unit frame(s) " .. ShownUnits(core))
    EM2.State.Exit()
    RunFrames(core, Settle, 12)
    Check(ShownUnits(core) == "", "closing Edit Mode left the stopped unit frame(s) on the screen: " .. ShownUnits(core))
    if core.Client.SupportsUnit("arena1") ~= false and UF.frames.arena1 then
        local arena1 = UF.frames.arena1
        local matchState = 1
        local arenaLive = false
        local savedPvP, savedNumSpecs, savedExists = env.C_PvP, env.GetNumArenaOpponentSpecs, env.UnitExists
        local savedExistsPlain = core.Secrets and core.Secrets.UnitExistsPlain
        local savedSpec, savedSpecInfo, savedEnum = env.GetArenaOpponentSpec, env.GetSpecializationInfoByID, env.Enum
        env.Enum = { PvPMatchState = { Waiting = 1, StartUp = 2, Engaged = 3 } }
        env.C_PvP = {
            IsMatchConsideredArena = function() return true end,
            GetActiveMatchState = function() return matchState end,
            IsMatchActive = function() return matchState == 3 end,
            IsMatchComplete = function() return false end,
            RequestCrowdControlSpell = function() end,
        }
        env.GetNumArenaOpponentSpecs = function() return 2 end
        env.GetArenaOpponentSpec = function() return 62, 2 end
        env.GetSpecializationInfoByID = function() return 62, "Arcane", "", 135932, "DAMAGER", "MAGE", "Mage" end
        local function TestExists(u)
            if u == "arena1" then return arenaLive end
            return savedExists and savedExists(u) or false
        end
        env.UnitExists = TestExists
        if core.Secrets then core.Secrets.UnitExistsPlain = TestExists end
        world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
        world:FireEvent("ARENA_PREP_OPPONENT_SPECIALIZATIONS")
        world:FireEvent("PVP_MATCH_STATE_CHANGED")
        if core.PublicGlobals.MSUF_ArenaMatch_SyncPrepDisplay then
            core.PublicGlobals.MSUF_ArenaMatch_SyncPrepDisplay()
        end
        Check(not arena1:IsShown() and arena1._msufArenaPrepForced ~= true,
            "arena prep showed the stopped arena1 frame")
        matchState, arenaLive = 3, true
        world:FireEvent("PVP_MATCH_STATE_CHANGED")
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "seen")
        local trinket1 = core.ArenaTrinkets and core.ArenaTrinkets.Holder(1)
        Check(not (trinket1 and trinket1:IsShown()), "arena trinket holder showed after Unit Frames stop")
        arenaLive = false
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        local stealth1 = core.PublicGlobals.MSUF_ArenaStealthOverlay1
        Check(not (stealth1 and stealth1:IsShown()), "arena stealth overlay showed after Unit Frames stop")
        Settle()
        Check(not arena1:IsShown(), "arena1 became shown after timers following Unit Frames stop")
        env.C_PvP, env.GetNumArenaOpponentSpecs, env.UnitExists, env.Enum = savedPvP, savedNumSpecs, savedExists, savedEnum
        if core.Secrets then core.Secrets.UnitExistsPlain = savedExistsPlain end
        env.GetArenaOpponentSpec, env.GetSpecializationInfoByID = savedSpec, savedSpecInfo
    end
end

-- Class power starts itself at login, before the module registry knows it as running; a profile switch tells the registry.
-- However Unit Frames go off, it ends at once and nothing the player does later brings it back before the reload.
for _, how in ipairs({ "right after the login", "after a profile switch", "by a profile" }) do
    local plain = how ~= "after a profile switch"
    local world, core, _, Settle, _, Live = Login({}, nil, plain)
    local env, exports = world.env, core.PublicGlobals
    local function NextFrames() RunFrames(core, Settle, 3) end
    local function CheckDead(when)
        local left = LiveClassPower(world, Live())
        Check(left == "", "Unit Frames turned off " .. how .. ": class resources still run " .. when .. ": " .. left)
    end
    NextFrames()
    local running = LiveClassPower(world, Live())
    for _, part in ipairs({ "MSUF_ClassPowerContainer", "MSUF_AltManaContainer", "MSUF_ClassPowerPlayerHealthBar",
        "Controller_Events", "ResourceExtras", "Visibility" }) do
        Check(running:find(part, 1, true), "class power does not run before the stop (harness broken), no " .. part .. " in: " .. running)
    end
    if how == "by a profile" then
        Check(env.MSUF_SwitchProfile("Off") == true, "the switch to the off profile failed")
    else
        Check(core.Lifecycle.SetSystemWantedOff("unitframes", true) == true, "turning Unit Frames off was refused")
    end
    CheckDead("after the stop")
    NextFrames()
    CheckDead("a frame after the stop")
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    NextFrames()
    CheckDead("after a loading screen")
    exports.MSUF_ClassPower_Apply({ full = true, cdm = true })
    NextFrames()
    CheckDead("after a class resource setting")
    exports.MSUF_UpdateAllFonts()
    NextFrames()
    CheckDead("after a font change")
    Check(env.MSUF_SwitchProfile(plain and "Plain" or "Switches") == true, "the profile switch after the stop failed")
    NextFrames()
    CheckDead("after another profile")
end

-- The Balance Druid's Eclipse and Astral Power prediction code listens on an event frame of its own.
if flavor == "Mainline" or flavor == "Forever" then
    for _, how in ipairs({ "since the login", "while playing" }) do
        local atLogin = how == "since the login"
        local world, core, _, Settle, _, Live = Login({ unitFramesOff = atLogin or nil }, nil, true, true)
        if not atLogin then
            local running = LiveClassPower(world, Live())
            Check(running:find("BalanceDruid.lua:%d+ " .. (flavor == "Mainline" and "UNIT_AURA" or "UPDATE_SHAPESHIFT_FORM")),
                "the Balance Druid code does not run before the stop (harness broken): " .. running)
            Check(core.Lifecycle.SetSystemWantedOff("unitframes", true) == true, "turning Unit Frames off was refused")
        end
        local function CheckDead(when)
            local left = LiveClassPower(world, Live())
            Check(left == "", "Unit Frames off " .. how .. ": the Balance Druid still runs class power " .. when .. ": " .. left)
        end
        CheckDead("in Moonkin Form")
        world:FireEvent("UPDATE_SHAPESHIFT_FORM")
        world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
        core.PublicGlobals.MSUF_ClassPower_Apply({ colors = true })
        Settle()
        CheckDead("after a loading screen and a color change")
    end
end

-- Blizzard's SecureStateDriver.lua answers a registration at once: the frame shows when its unit exists, else it hides.
-- A frame that is off gets no such owner back, and MSUF does not show one Blizzard just hid.
do
    local watched, drivers = {}, {}
    local world, core = Login({}, nil, true, nil, nil, function(env)
        env.UnitExists = function(unit) return unit == "player" end
        local function Resolve(frame) frame:SetShown(env.UnitExists(frame:GetAttribute("unit"))) end
        env.RegisterUnitWatch = function(frame) watched[frame] = true Resolve(frame) end
        env.UnregisterUnitWatch = function(frame) watched[frame] = nil end
        env.UnitWatchRegistered = function(frame) return watched[frame] == true end
        env.RegisterStateDriver = function(frame, state, rules)
            if state == "visibility" then drivers[frame] = rules Resolve(frame) end
        end
        env.UnregisterStateDriver = function(frame, state) if state == "visibility" then drivers[frame] = nil end end
    end)
    local UF, db = core.UF, world.env.MSUF_DB
    local player, target = UF.frames.player, UF.frames.target
    Check(player:IsShown() and watched[player] and not target:IsShown() and watched[target],
        "the unit watch did not decide the login's frames")
    -- A profile variant takes Target off and brings it back while there is no target.
    core.ProfileVariants.SwitchesUnitFrame = function(key) return key == "target" end
    for _, on in ipairs({ false, true }) do
        db.target.enabled = on
        UF.Config.Refresh()
        UF.Apply("target")
        Check((watched[target] == true) == on and not target:IsShown(), "Target without a unit is shown, variant " .. tostring(on))
    end
    db.player.loadCondHideMounted = true
    UF.Config.Refresh()
    UF.Apply("player")
    Check(drivers[player] and not watched[player] and player:IsShown(), "the visibility condition did not install its driver")
    Check(core.Lifecycle.SetSystemWantedOff("unitframes", true) == true, "turning Unit Frames off was refused")
    for _, frame in ipairs({ player, target }) do
        Check(not frame:IsShown() and not drivers[frame] and not watched[frame],
            frame.MSUFUnitKey .. " is still shown by its visibility condition after Unit Frames went off")
    end
end

-- Live stop while arena stealth and trinket overlays are visible must hide them immediately.
if flavor == "Mainline" then
    local world, core, _, Settle = Login({})
    local Lifecycle, UF, env = core.Lifecycle, core.UF, world.env
    if UF.frames.arena1 then
        local arenaLive = true
        env.Enum = { PvPMatchState = { Waiting = 1, StartUp = 2, Engaged = 3 } }
        env.C_PvP = {
            IsMatchConsideredArena = function() return true end,
            GetActiveMatchState = function() return 3 end,
            IsMatchActive = function() return true end,
            IsMatchComplete = function() return false end,
            RequestCrowdControlSpell = function() end,
        }
        local function TestExists(u) return u == "arena1" and arenaLive or false end
        env.UnitExists = TestExists
        if core.Secrets then core.Secrets.UnitExistsPlain = TestExists end
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "seen")
        local trinket1 = core.ArenaTrinkets and core.ArenaTrinkets.Holder(1)
        Check(trinket1 and trinket1:IsShown(),
            "arena trinket holder did not show before live stop")
        arenaLive = false
        world:FireEvent("ARENA_OPPONENT_UPDATE", "arena1", "unseen")
        local stealth1 = core.PublicGlobals.MSUF_ArenaStealthOverlay1
        Check(stealth1 and stealth1:IsShown(),
            "arena stealth overlay did not show before live stop")
        Check(Lifecycle.SetSystemWantedOff("unitframes", true) == true, "live unitframes stop refused")
        Check(not trinket1:IsShown(), "live stop left arena trinket holder visible")
        Check(not stealth1:IsShown(), "live stop left arena stealth overlay visible")
        Check(not env.MSUF_DB.arena or env.MSUF_DB.arena.enabled ~= false, "live stop altered saved arena.enabled")
        Settle()
    end
end

-- A profile apply that changes a switch acts like the menu switch. In combat it waits for the apply at combat end.
do
    local world, core, _, Settle, prompts, Live = Login({})
    local Lifecycle, UF, env = core.Lifecycle, core.UF, world.env
    Check(#prompts == 0, "a profile switch that changed no switch prompted")
    -- An activation may apply a variant before the Suite rejects a native setting.
    -- Neither apply may permanently stop a running system or offer a reload.
    local previous = env.MSUF_ActiveProfile
    env.MSUFSuite = { OnMSUFProfileChanged = function(name)
        Check(name == "Off", "unexpected second attempt during rollback")
        core.ProfileRuntime.Apply("SUITE_PROFILE_VARIANT_ACTIVATE", false)
        return false, "refused"
    end }
    Check(env.MSUF_SwitchProfile("Off") == false and env.MSUF_ActiveProfile == previous,
        "the refused profile remained selected")
    env.MSUFSuite = nil
    Settle()
    Check(not Lifecycle.SystemOff("unitframes") and not Lifecycle.SystemOff("groupframes")
        and UF.frames.player:IsShown() and core.GF.headers.party:IsShown() and #prompts == 0,
        "a refused profile stopped a running system or prompted for reload")
    world:EnterCombat()
    Check(env.MSUF_SwitchProfile("Off") == true, "the switch to the off profile failed in combat")
    Check(not Lifecycle.SystemOff("unitframes") and not Lifecycle.SystemOff("groupframes") and #prompts == 0,
        "the profile apply stopped a system or prompted in combat")
    world:LeaveCombat()
    Settle()
    Check(Lifecycle.SystemOff("unitframes") and Lifecycle.SystemOff("groupframes"), "the apply at combat end did not stop the systems")
    Check(LiveExtras(world) == "", "the off profile left " .. LiveExtras(world))
    local prompt = prompts[1]
    Check(#prompts == 1 and prompt.key == "MSUF2_MODULE_SWITCH_RELOAD" and prompt.reload == true
        and prompt.text:find("Unit Frames are off", 1, true) and prompt.text:find("Group Frames are off", 1, true),
        "the off profile did not offer the reload once for both systems")
    for unit, frame in pairs(UF.frames) do
        Check(not frame:IsShown(), "the off profile left the " .. unit .. " frame shown")
    end
    local party = core.GF.headers.party
    Check(not (party and party:IsShown()), "the off profile left the party header shown")
    Check(Extras(core, Live()) == "", "the off profile left group extras running: " .. Extras(core, Live()))
    Check(env.MSUF_SwitchProfile("Plain") == true, "the switch back to the on profile failed")
    Check(Lifecycle.SystemOff("unitframes") and #prompts == 2 and prompts[2].text:find("Unit Frames start after a reload", 1, true)
        and prompts[2].text:find("Group Frames start after a reload", 1, true), "the on profile did not offer the reload")
    Check(env.MSUF_SwitchProfile("Switches") == true and #prompts == 2, "a profile switch that changed no switch prompted")
end

-- Group Frames alone: an attached party is held in combat, finds a late anchor and follows a new pixel grid, without unit work.
do
    local world, core, _, Settle = Login({ unitFramesOff = true }, "TestProvider")
    local GF, env, exports = core.GF, world.env, core.PublicGlobals
    local function PartyOn(name)
        local _, relative = GF.anchors.party:GetPoint(1)
        return relative == env[name]
    end
    local unitCalls = {}
    for _, name in ipairs({ "MSUF_ClassPower_Apply", "MSUF_ClassPower_RefreshLayout",
        "MSUF_ApplyBossCastbarPositionSetting", "MSUF_ApplyArenaCastbarPositionSetting" }) do
        local call = exports[name]
        exports[name] = function(...) unitCalls[#unitCalls + 1] = name return call(...) end
    end
    Check(PartyOn("TestProvider"), "group frames alone: the party is not attached to its provider")
    world:FireEvent("PLAYER_REGEN_DISABLED")
    Check(PartyOn("UIParent"), "group frames alone: combat left the party attached to a provider that can move")
    world:FireEvent("PLAYER_REGEN_ENABLED")
    Settle()
    Check(PartyOn("TestProvider"), "group frames alone: the party did not return to its provider after combat")
    local layouts, layout = 0, GF.RefreshHeaderLayout
    GF.RefreshHeaderLayout = function(...) layouts = layouts + 1 return layout(...) end
    for _, event in ipairs({ "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }) do
        layouts = 0
        world:FireEvent(event)
        Settle()
        Check(layouts == 1, "group frames alone: " .. event .. " laid the groups out " .. layouts .. " times, not once")
    end
    -- A request in combat must not keep the combat end driver armed for unit frames that never come.
    world:EnterCombat()
    exports.MSUF_ScheduleLateAnchorReanchor(true)
    world:LeaveCombat()
    Settle()
    local driver = core.UF.Factory.deferredDriver
    Check(driver and not driver:IsEventRegistered("PLAYER_REGEN_ENABLED"), "group frames alone: the combat end driver stays armed")
    -- The class power width would follow this viewer; nothing of the groups does.
    local viewer = env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
    viewer:SetSize(200, 40)
    env.EssentialCooldownViewer, env.MSUF_DB.bars.classPowerWidthMode = viewer, "cooldown"
    world:FireEvent("PLAYER_ENTERING_WORLD", false, false)
    Settle()
    Check(viewer:GetScript("OnSizeChanged") == nil, "group frames alone: the class power width watches a cooldown viewer")
    Check(#unitCalls == 0, "group frames alone: unit frame work ran: " .. table.concat(unitCalls, ", "))
    Check(CountFrames(core.UF.frames) == 0 and env.MSUF_PlayerCastBar == nil, "group frames alone: a unit frame or castbar was built")
end
do
    local world, core, _, Settle = Login({ unitFramesOff = true }, "LateProvider")
    local env = world.env
    local anchor = core.GF.anchors.party
    local _, relative = anchor:GetPoint(1)
    Check(relative == env.UIParent and anchor._msufMissingAnchorName == "LateProvider" and #world.widgets.timers == 0,
        "group frames alone: a missing anchor did not end on the screen with its retries done")
    env.LateProvider = env.CreateFrame("Frame", "LateProvider", env.UIParent)
    env.LateProvider:SetSize(100, 20)
    env.LateProvider:SetPoint("CENTER", env.UIParent, "CENTER", 0, 0)
    world:FireEvent("ADDON_LOADED", "SomeLateAddon")
    Settle()
    _, relative = anchor:GetPoint(1)
    Check(relative == env.LateProvider, "group frames alone: the party did not attach once the addon of its anchor loaded")
end

-- MSUF hangs Blizzard's TotemFrame on its own Player frame. Without Unit Frames it stays with Blizzard's. Turned off while playing,
-- both Player frames are hidden until the reload, and the totems keep their place and size on the screen.
for _, how in ipairs({ "since the login", "while playing" }) do
    local atLogin = how == "since the login"
    local world, core, _, Settle = Login({ unitFramesOff = atLogin or nil }, nil, true, nil, true)
    local env, totems, player = world.env, world.env.TotemFrame, core.UF.frames.player
    local function Rebuild()
        totems:Update()
        RunFrames(core, Settle, 3)
    end
    local function Place(relative, point, to, x, y, when)
        local p, r, rp, px, py = totems:GetPoint(1)
        Check(totems:GetNumPoints() == 1 and p == point and r == relative and rp == to and px == x and py == y,
            ("Unit Frames off %s: totems stand at %s of %s, %s, %s %s"):format(how, tostring(p),
                tostring(r and r:GetName()), tostring(px), tostring(py), when))
    end
    Rebuild()
    if atLogin then
        Place(env.PlayerFrame, "TOPRIGHT", "BOTTOMRIGHT", 0, 20, "after a totem")
        Check(totems:GetParent() == env.PlayerFrame and totems:GetScale() == 1 and totems.ignoreFramePositionManager == nil,
            "Unit Frames off since the login: MSUF took Blizzard's TotemFrame")
    else
        player:SetScale(1.5)
        Check(totems:GetParent() == player, "totems do not hang on the Player frame before the stop (harness broken)")
        Place(player, "TOPLEFT", "BOTTOMLEFT", 0, -6, "before the stop")
        local size = totems:GetScale() * player:GetScale()
        Check(core.Lifecycle.SetSystemWantedOff("unitframes", true) == true, "turning Unit Frames off was refused")
        for _, when in ipairs({ "after the stop", "after the next totem" }) do
            Check(not player:IsShown() and totems:GetParent() == env.UIParent, "totems are hidden with the Player frame " .. when)
            Place(player, "TOPLEFT", "BOTTOMLEFT", 0, -6, when)
            Check(math.abs(totems:GetScale() - size) < .001, "totems changed their size " .. when)
            Rebuild()
        end
    end
end

local cases = {    { name = "unit frames off", general = { unitFramesOff = true }, dead = { "unitframes" }, unit = false, group = true },
    { name = "group frames off", general = { groupFramesOff = true }, dead = { "groupframes" }, unit = true, group = false },
    { name = "both off", general = { unitFramesOff = true, groupFramesOff = true },
        dead = { "unitframes", "groupframes", "frames" }, unit = false, group = false },
}
for _, case in ipairs(cases) do
    local world, core, live, Settle, prompts, Live = Login(case.general)
    local UF, GF = core.UF, core.GF
    -- Login ends on a switch to a profile with both on: the off systems wait for the reload it offers.
    Check(#prompts == 1 and prompts[1].reload == true, case.name .. ": the switch to the on profile did not offer the reload")
    Check(prompts[1].text:find("Unit Frames start", 1, true) == (not case.unit and 1 or nil)
        and prompts[1].text:find("Group Frames start", 1, true) ~= nil == not case.group,
        case.name .. ": the reload prompt names the wrong systems: " .. prompts[1].text)
    if case.unit then
        Check(UF.spawned == true and CountFrames(UF.frames) == bothOnFrames, case.name .. ": unit frames did not spawn")
    else
        Check(CountFrames(UF.frames) == 0 and not UF.spawned, case.name .. ": " .. CountFrames(UF.frames) .. " unit frame(s) built")
        Check(world.env.MSUF_player == nil and world.env.MSUF_PlayerCastBar == nil, case.name .. ": a named unit frame or castbar exists")
    end
    if case.group then
        Check(GF.headers.party ~= nil, case.name .. ": the party header was not built")
    else
        Check(CountFrames(GF.headers) == 0, case.name .. ": " .. CountFrames(GF.headers) .. " group header(s) built")
        PokeExtras(world, core, Settle)
        Check(Extras(core, Live()) == "", case.name .. ": group extras run: " .. Extras(core, Live()))
    end
    local left = Leftovers(live, case.dead)
    Check(#left == 0, case.name .. ": " .. #left .. " live registration(s) of an off system:\n    " .. table.concat(left, "\n    "))

    -- Edit Mode: an off system shows no mover and builds no frame for one.
    local EM2 = core.PublicGlobals.MSUF_EM2
    Check(EM2.State.Enter("player") ~= nil, case.name .. ": Edit Mode did not open")
    Settle()
    local dead, shown = {}, {}
    for _, system in ipairs(case.dead) do dead[system] = true end
    for key, mover in pairs(EM2.Movers.All()) do
        if mover:IsShown() and dead[MoverSystem(key) or ""] then shown[#shown + 1] = key end
    end
    table.sort(shown)
    Check(#shown == 0, case.name .. ": Edit Mode shows mover(s) of an off system: " .. table.concat(shown, ", "))
    if not case.unit then
        Check(CountFrames(UF.frames) == 0 and world.env.MSUF_ClassPowerContainer == nil,
            case.name .. ": Edit Mode built a unit frame or the class power anchor")
    end
    if not case.group then
        local built = {}
        for _, kind in ipairs({ "party", "raid", "mythicraid", "priority" }) do
            local container = world.env["MSUF_GF_Container_" .. kind]
            if container and container:IsShown() then built[#built + 1] = kind end
        end
        Check(#built == 0, case.name .. ": Edit Mode shows group preview(s): " .. table.concat(built, ", "))
    end
    EM2.State.Exit()
    Settle()
end

print(string.format("module_switch_runtime_smoke: ok (%s, both on, stop while running, profile apply, unit off, group off, both off)", flavor))
