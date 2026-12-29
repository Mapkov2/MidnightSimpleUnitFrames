-- <root> [client]: use actual frame scales, not a remembered requested value.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local writes = 0
local h = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(h)
    MenuWorld.ApplyCoreTocMetadata(h.world)
    MenuWorld.InstallNativeUnitInputs(h.world)
    h.env.MAX_BOSS_FRAMES = 5
    local native = h.widgets.Methods.SetScale
    h.widgets.Methods.SetScale = function(self, ...)
        writes = writes + 1
        return native(self, ...)
    end
    local load = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return load(self, addon, ...) end
    end
end })
local env, core = h.env, h.core
assert(core.UF.Factory.SpawnAll(), "unit factory refused to spawn")
h:RunTimers()
local g = env.MSUF_DB.general
g.msufUiScale = 1
g.UIScale = { Enabled = true, Scale = 1 }
env.MSUF_ApplyMsufScale(1)
env.MSUF_SetGlobalUiScale(1, true)
h:RunTimers()
local listener
for _, frame in ipairs(h.widgets.frames) do
    local handler = frame.scripts and frame.scripts.OnEvent
    if handler and frame.events.PLAYER_ENTERING_WORLD
        and debug.getinfo(handler, "S").source:find("MSUF_UIScaleRuntime.lua", 1, true) then
        assert(not listener, "duplicate scale lifecycle listeners")
        listener = frame
    end
end
assert(listener, "saved global scale did not register lifecycle listener")
local function ScaleEvent(event)
    listener.scripts.OnEvent(listener, event or "PLAYER_ENTERING_WORLD")
end
local force, forces = core.UF.Factory.ForceReanchor, 0
core.UF.Factory.ForceReanchor = function(...)
    forces = forces + 1
    return force(...)
end
writes = 0
ScaleEvent()
h:RunTimers()
assert(writes == 0 and forces == 0, "unchanged scale wrote " .. writes .. " times and forced " .. forces .. " reanchors")

-- Native drift, a profile change, and a new frame each require a real repair.
local frame
core.UF.ForEachFrame(function(candidate) if not frame then frame = candidate end end)
assert(frame, "no unit frames built: " .. table.concat(h.eventErrors, "; "))
frame:SetScale(0.75)
writes = 0
ScaleEvent()
h:RunTimers()
assert(frame:GetScale() == 1 and forces == 1 and writes >= 1,
    "native frame scale drift was ignored: " .. tostring(frame:GetScale()) .. "/" .. forces .. "/" .. writes
        .. ": " .. table.concat(h.eventErrors, "; "))
g.msufUiScale = 1.25
ScaleEvent()
h:RunTimers()
assert(frame:GetScale() == 1.25 and forces == 2, "changed saved frame scale was ignored")
env.UIParent:SetScale(0.8)
ScaleEvent("DISPLAY_SIZE_CHANGED")
h:RunTimers()
assert(env.UIParent:GetScale() == 1 and forces == 3, "native global scale drift was ignored")
local each = core.UF.ForEachFrame
local newborn = env.CreateFrame("Frame")
core.UF.ForEachFrame = function(fn)
    each(fn)
    fn(newborn)
end
ScaleEvent()
h:RunTimers()
assert(newborn:GetScale() == 1.25 and forces == 4, "new frame was skipped by a cached scale")
core.UF.ForEachFrame = each

-- Explicit public applies retain their repair semantics even at the same scale.
env.MSUF_ApplyMsufScale(1.25)
h:RunTimers()
assert(forces == 5, "explicit scale repair stopped working")
env.MSUF_ApplyMsufScale(1.25)
core.MSUF2.MenuRuntime._quiesceScale(true)
h:EnterCombat()
h:RunTimers()
assert(forces == 5, "cancelled scale timer wrote during combat")
h:LeaveCombat()
h:RunTimers()
assert(forces >= 6, "cancelled reanchor was not replayed after combat")

-- Another pull can start after regen queued the repair but before its timer runs.
local prior = forces
env.MSUF_ApplyMsufScale(1.25)
h:EnterCombat()
h:RunTimers()
h:LeaveCombat()
h:EnterCombat()
h:RunTimers()
assert(forces == prior, "queued reanchor wrote during the next combat")
h:LeaveCombat()
h:RunTimers()
assert(forces == prior + 1, "second regen lost or duplicated the queued reanchor")

local before = forces
h:Event("PLAYER_ENTERING_WORLD")
h:RunTimers()
assert(forces == before + 1, "world transition must retain exactly one forced native-anchor repair, got " .. (forces - before))
-- A resolution change can move anchors without changing any local scale.
before = forces
ScaleEvent("DISPLAY_SIZE_CHANGED")
h:RunTimers()
assert(forces == before + 1, "unchanged display scale still needs screen-geometry repair")
-- A world-entry scale apply during lockdown is deferred and replayed.
h:EnterCombat()
before, writes = forces, 0
ScaleEvent()
h:RunTimers()
assert(writes == 0 and forces == before, "world-entry scaling wrote in combat")
h:LeaveCombat()
h:RunTimers()
assert(forces == before + 1, "world-entry scale repair was lost or duplicated after combat")

-- Keep an external provider's actual moving/replaced frame linked through the
-- real proxy owner, even when the saved scale needs no repair at world entry.
local provider = env.CreateFrame("Frame", "InstanceTestAnchor", env.UIParent)
env.InstanceTestAnchor = provider
provider:SetSize(100, 80)
provider:SetPoint("CENTER", env.UIParent, "CENTER", 10, 20)
env.MSUF_DB.player.anchorFrameName = "InstanceTestAnchor"
env.MSUF_DB.player.point, env.MSUF_DB.player.relativePoint = "CENTER", "CENTER"
env.MSUF_DB.player.x, env.MSUF_DB.player.y = 0, 0
core.UF.Config.Refresh()
assert(core.UF.Factory.Apply("player"))
h:RunTimers()
local player = assert(core.UF.GetFrame("player"))
local proxy = assert(player._msufUnitExternalAnchorProxy, "external provider has no live proxy")
assert(proxy._msufExternalAnchorSource == provider)
local x, y = player:GetCenter()
provider:SetPoint("CENTER", env.UIParent, "CENTER", 110, 70)
before = forces
h:Event("PLAYER_ENTERING_WORLD")
h:RunTimers()
local movedX, movedY = player:GetCenter()
local ratio = provider:GetEffectiveScale() / player:GetEffectiveScale()
assert(math.abs(movedX - x - 100 * ratio) < 0.001 and math.abs(movedY - y - 50 * ratio) < 0.001,
    "unchanged-scale world entry lost native provider movement")
assert(forces == before + 1, "external provider movement duplicated world-entry repair")
local replacement = env.CreateFrame("Frame", "InstanceTestAnchor", env.UIParent)
env.InstanceTestAnchor = replacement
replacement:SetSize(120, 90)
replacement:SetPoint("CENTER", env.UIParent, "CENTER", 210, 120)
h:Event("PLAYER_ENTERING_WORLD")
h:RunTimers()
assert(proxy._msufExternalAnchorSource == replacement and proxy.allPoints == replacement,
    "world-entry repair retained the old external provider")

-- A temporary provider loss changes the real point without changing the saved layout.
env.InstanceTestAnchor = nil
assert(core.UF.Factory.Apply("player"))
local _, cachedAnchor = player:GetPoint(1)
assert(cachedAnchor == env.UIParent and player._msufLoadedFromScreenCache,
    "missing provider did not use the cached screen position")
env.InstanceTestAnchor = replacement
assert(core.UF.Factory.Apply("player"))
local _, restoredAnchor = player:GetPoint(1)
assert(restoredAnchor == proxy and not player._msufLoadedFromScreenCache,
    "returning provider left the live frame anchored to the cached screen position")

-- The frame keeps hanging on the place its lost provider had: whatever changes meanwhile, a new frame scale included,
-- puts it where the returned provider puts it.
local function PlayerPlace()
    local x, y = player:GetCenter()
    return x * player:GetEffectiveScale(), y * player:GetEffectiveScale()
end
do
    -- The fixture does not stretch the proxy to its provider.
    function proxy:GetWidth() return replacement:GetWidth() end
    function proxy:GetHeight() return replacement:GetHeight() end
    assert(core.UF.Factory.Apply("player"))
    local conf, savedScale = env.MSUF_DB.player, g.msufUiScale
    local offsetX, offsetY = conf.offsetX, conf.offsetY
    local function Check(label, change)
        env.InstanceTestAnchor = nil
        assert(core.UF.Factory.Apply("player"))
        change()
        core.UF.Config.Refresh()
        assert(core.UF.Factory.Apply("player"))
        h:RunTimers()
        assert(player._msufMissingAnchorName == "InstanceTestAnchor", label .. ": the provider is not missing")
        local lostX, lostY = PlayerPlace()
        env.InstanceTestAnchor = replacement
        assert(core.UF.Factory.Apply("player"))
        local x, y = PlayerPlace()
        assert(math.abs(lostX - x) < 0.001 and math.abs(lostY - y) < 0.001,
            ("%s: at %.1f/%.1f without its provider, at %.1f/%.1f with it"):format(label, lostX, lostY, x, y))
    end
    local function Scale(scale)
        g.msufUiScale = scale
        env.MSUF_ApplyMsufScale(scale)
        h:RunTimers()
        assert(player:GetScale() == scale, "a lost provider put the old frame scale back: " .. player:GetScale())
    end
    Check("nothing changed", function() end)
    Check("offsets", function() conf.offsetX, conf.offsetY = 33.5, -21 end)
    Check("points", function() conf.point, conf.relativePoint = "RIGHT", "TOPLEFT" end)
    Check("frame scale", function() Scale(0.8) end)
    Scale(savedScale)
    -- An entry of an older version: the place of the frame itself, with the scale it had.
    local bucket = core.PublicGlobals.MSUF_GetProfileScopedCache("unitFrameScreenCache")
    Check("older entry", function()
        local edge, ratio = player:GetRight(), player:GetEffectiveScale() / env.UIParent:GetEffectiveScale()
        local _, middle = player:GetCenter()
        local ux, uy = env.UIParent:GetCenter()
        bucket.player = { v = 3, x = edge * ratio - ux, y = middle * ratio - uy, w = player:GetWidth(), h = player:GetHeight(),
            scale = player:GetScale(), point = "RIGHT" }
        assert(core.UF.Factory.Apply("player"))
        conf.offsetX, conf.offsetY = 12, 8
    end)
    -- Saved while the frame still hung by another point: it stays where it stood, and new offsets count from there.
    env.InstanceTestAnchor = nil
    assert(core.UF.Factory.Apply("player"))
    local ratio, ux, uy = player:GetEffectiveScale() / env.UIParent:GetEffectiveScale(), env.UIParent:GetCenter()
    local stoodX, stoodY = PlayerPlace()
    bucket.player = { v = 3, x = player:GetLeft() * ratio - ux, y = player:GetTop() * ratio - uy, w = player:GetWidth(), h = player:GetHeight(),
        scale = player:GetScale(), point = "TOPLEFT" }
    for step = 0, 1 do
        conf.offsetX = 12 + step * 10
        core.UF.Config.Refresh()
        assert(core.UF.Factory.Apply("player"))
        local x, y = PlayerPlace()
        assert(math.abs(x - stoodX - step * 10 * player:GetEffectiveScale()) < 0.001 and math.abs(y - stoodY) < 0.001,
            ("an older entry saved at another point moved the frame from %.1f/%.1f to %.1f/%.1f"):format(stoodX, stoodY, x, y))
    end
    conf.offsetX = 12
    -- The place of one provider is no place for another one.
    env.InstanceTestAnchor = nil
    conf.anchorFrameName = "InstanceOtherAnchor"
    core.UF.Config.Refresh()
    assert(core.UF.Factory.Apply("player"))
    local point, relative, relativePoint, atX, atY = player:GetPoint(1)
    assert(relative == env.UIParent and point == "RIGHT" and relativePoint == "TOPLEFT" and math.abs(atX - 12) < 1 and math.abs(atY - 8) < 1,
        ("an anchor that never was there put the frame at %s %s/%s"):format(relativePoint, atX, atY))
    env.InstanceTestAnchor = replacement
    conf.anchorFrameName, conf.point, conf.relativePoint = "InstanceTestAnchor", "CENTER", "CENTER"
    conf.offsetX, conf.offsetY = offsetX, offsetY
    core.UF.Config.Refresh()
    assert(core.UF.Factory.Apply("player"))
end

-- MSUF remembers Blizzard's scale only while its own is on, so it never puts back an older one.
local function ApplyGlobalScale(scale)
    g.UIScale = { Enabled = scale ~= nil, Scale = scale or 1 }
    assert(core.PublicGlobals.MSUF_ApplyCurrentProfileGlobalUiScale())
    h:RunTimers()
    return env.UIParent:GetScale()
end
ApplyGlobalScale(nil)
env.UIParent:SetScale(0.95)
assert(ApplyGlobalScale(nil) == 0.95, "a profile without MSUF scaling undid a later Blizzard scale")
assert(ApplyGlobalScale(0.7) == 0.7 and ApplyGlobalScale(0.6) == 0.6 and ApplyGlobalScale(nil) == 0.95,
    "giving the scale back did not restore the one before the takeover")
-- Off and a setup without a global scale give back the client's scale. Only the client knows it: with "Use UI Scale"
-- off a 1080 or 1440 pixel screen runs at the client's own default, not at 768 / height.
do
    local host, off = core.HostAPI, core.PublicGlobals.MSUF_ResetGlobalUiScale
    local getBool, getCVar, getDefault, getScreen = env.GetCVarBool, env.GetCVar, env.GetDefaultScale, env.GetPhysicalScreenSize
    local useUiScale, uiScale, default = false, "1", 1
    env.GetCVarBool = function(key) assert(key == "useUiScale") return useUiScale end
    env.GetCVar = function(key) assert(key == "uiScale") return uiScale end
    env.GetDefaultScale = function() return default end
    env.GetPhysicalScreenSize = function() return 1920, 1080 end
    local function Expect(want, label)
        assert(host.GetBlizzardUiScale() == want, label .. ": setup projects " .. tostring(host.GetBlizzardUiScale()))
        off(true)
        h:RunTimers()
        assert(env.UIParent:GetScale() == want and not g.UIScale.Enabled, label .. ": Off left " .. env.UIParent:GetScale())
    end
    env.UIParent:SetScale(default)
    Expect(1, "MSUF scaling never on")
    assert(host.ApplyUIScaleProfile({ msufScale = 1.25 }))
    h:RunTimers()
    assert(env.UIParent:GetScale() == 1, "a setup without a global scale changed the client's scale")
    assert(host.ApplyUIScaleProfile({ msufScale = 1.25, global = { preset = "custom", scale = 0.8 } }))
    h:RunTimers()
    assert(env.UIParent:GetScale() == 0.8 and host.GetBlizzardUiScale() == 1 and g.UIScale.Enabled,
        "reading the client's scale touched the active overlay")
    Expect(1, "Use UI Scale off")
    -- The client's own limit on uiScale is only visible on UIParent.
    useUiScale, uiScale = true, "0.5"
    env.UIParent:SetScale(0.64)
    ApplyGlobalScale(0.8)
    Expect(0.64, "uiScale below the client's limit")
    -- The option moves to the overlay's own value: the client's write is not visible, its CVar is.
    ApplyGlobalScale(0.8)
    uiScale = "0.8"
    Expect(0.8, "the overlay's scale taken over in the game options")
    useUiScale = false
    env.UIParent:SetScale(default)
    ApplyGlobalScale(0.8)
    -- Another resolution: the client writes its new default over the overlay, and MSUF puts the overlay back.
    default = 0.64
    env.UIParent:SetScale(default)
    ApplyGlobalScale(0.8)
    Expect(0.64, "resolution changed under the overlay")
    env.GetCVarBool, env.GetCVar, env.GetDefaultScale, env.GetPhysicalScreenSize = getBool, getCVar, getDefault, getScreen
end
env.UIParent:SetScale(1.1)
assert(ApplyGlobalScale(nil) == 1.1, "switching the MSUF scale off kept an old Blizzard scale")

-- A free Player power bar keeps its place on the screen together with Player when the UI scale changes.
do
    local screen, conf = env.UIParent, env.MSUF_DB.player
    local setScale = screen.SetScale
    -- UIParent covers the screen, which is 768 units high at scale 1.
    function screen:SetScale(scale)
        setScale(self, scale)
        self:SetSize(768 / scale * 16 / 9, 768 / scale)
    end
    screen:SetScale(1)
    conf.anchorFrameName, conf.anchorToUnitframe = nil, "GLOBAL"
    conf.offsetX, conf.offsetY, conf.x, conf.y = -300, -200, nil, nil
    conf.screenPositionMode, conf.screenPositionHeight = "relativeHeight", 768
    conf.powerBarDetached, conf.detachedPowerBarAnchorToClassPower = true, false
    conf.detachedPowerBarOffsetX, conf.detachedPowerBarOffsetY = 60, -40
    core.UF.Config.Refresh()
    assert(core.UF.Factory.Apply("player"))
    h:RunTimers()
    local bar = player.targetPowerBar
    -- The centers of Player and the bar and the top of the bar, as shares of the screen height.
    local function Places()
        local x, y = player:GetCenter()
        local a, b = player:GetEffectiveScale() / 768, bar:GetEffectiveScale() / 768
        return { x * a, y * a, bar:GetCenter() * b, bar:GetTop() * b }
    end
    local want, layouts = Places(), 0
    local function Check(label)
        for i, value in ipairs(Places()) do
            assert(math.abs(value - want[i]) < 0.003, ("%s: %s left its place on the screen (%.4f, not %.4f)"):format(label,
                i < 3 and "Player" or "the free power bar", value, want[i]))
        end
    end
    screen:SetScale(0.7)
    h:Event("UI_SCALE_CHANGED")
    h:RunTimers()
    Check("the game's UI scale")
    env.MSUF_SetGlobalUiScale(0.9, true)
    h:RunTimers()
    Check("MSUF's Global UI scale")
    local setPoint = bar.SetPoint
    bar.SetPoint = function(...) layouts = layouts + 1 return setPoint(...) end
    h:Event("UI_SCALE_CHANGED")
    h:RunTimers()
    assert(layouts == 0, "an unchanged scale laid the free power bar out again")
    bar.SetPoint = nil
end

assert(#h.eventErrors == 0, table.concat(h.eventErrors, "\n"))
assert(#h.violations == 0, table.concat(h.violations, "\n"))

-- A login with a saved profile; screenCache holds the places of an earlier session.
local function SavedLogin(profile, screenCache)
    return Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(fixture)
        MenuWorld.InstallNativeUnitInputs(fixture.world)
        fixture.env.MAX_BOSS_FRAMES = 5
        local boot = fixture.world.Boot
        function fixture.world:Boot()
            boot(self)
            local character = self.core.GetCharacterProfileKey()
            profile._msufProfileSchema = self.core.ProfilePolicy.CurrentSchema
            self:LoadSavedVariables("MidnightSimpleUnitFrames", { MSUF_GlobalDB = { profiles = { Late = profile },
                char = { [character] = { activeProfile = "Late" } }, unitFrameScreenCache = { [character] = { Late = screenCache } } } })
            return self
        end
    end })
end

-- A reload in combat: the login builds the frames, then the lockdown holds the scale pass back until the fight is over.
do
    local late = SavedLogin({ general = { msufUiScale = 0.7 }, player = { anchorFrameName = "GoneProvider", offsetX = 40, offsetY = 10 } },
        { player = { v = 4, anchor = "GoneProvider", x = -200, y = -100, w = 0, h = 0, point = "CENTER" } })
    late:EnterCombat()
    late:RunTimers()
    local frame, target, ui = late.UF.frames.player, late.UF.frames.target, late.env.UIParent
    local function Check(label)
        local x, y = frame:GetCenter()
        local ux, uy = ui:GetCenter()
        assert(frame:GetScale() == 0.7 and target:GetScale() == 0.7, label .. ": unit frames at scale " .. frame:GetScale() .. "/" .. target:GetScale())
        assert(late.core.Castbars.Frames.Get("player"):GetScale() == 0.7, label .. ": the player castbar has another scale than its frame")
        local trinket = late.core.ArenaTrinkets.Holder(1)
        assert(not trinket or trinket:GetScale() == 0.7, label .. ": the arena trinket has another scale than its frame")
        assert(math.abs(x * 0.7 - ux + 200 - 40 * 0.7) < 0.001 and math.abs(y * 0.7 - uy + 100 - 10 * 0.7) < 0.001,
            ("%s: Player at %.1f/%.1f from the screen center"):format(label, x * 0.7 - ux, y * 0.7 - uy))
    end
    Check("reload in combat")
    late:LeaveCombat()
    late:RunTimers()
    Check("after the fight")
    assert(#late.eventErrors == 0, table.concat(late.eventErrors, "\n"))
end

-- A castbar is built when it is first switched on. After the login's scale pass it still gets the frame scale.
do
    local late = SavedLogin({ general = { msufUiScale = 0.7, enableTargetCastbar = false, enableBossCastbar = false } })
    late:RunTimers()
    local castbars, general = late.core.Castbars.Frames, late.env.MSUF_DB.general
    assert(general.msufUiScale == 0.7 and castbars.Get("player"):GetScale() == 0.7, "fixture did not scale the castbars at login")
    for _, unit in ipairs(late.core.Client.SupportsUnit("boss1") and { "target", "boss" } or { "target" }) do
        assert(not castbars.Get(unit), "fixture built the " .. unit .. " castbar at login")
        late.core.Require("MSUF_SetCastbarBackend", "late castbar scale test")(unit, "MSUF", general)
        late.core.Require("MSUF_Castbars_OnSettingsChanged", "late castbar scale test")("menu2_backend")
        late:RunTimers()
        assert(castbars.Get(unit):GetScale() == 0.7, unit .. " castbar switched on after login has scale " .. castbars.Get(unit):GetScale())
    end
    -- The arena trinket stands on UIParent and wears the scale of its arena frame, at login and after a change.
    local trinket, arena = late.core.ArenaTrinkets.Holder(1), late.UF.frames.arena1
    if late.core.Client.SupportsUnit("arena1") then
        assert(trinket:GetScale() == 0.7 and arena:GetScale() == 0.7, "arena trinket scale at login " .. trinket:GetScale())
        late.env.MSUF_ApplyMsufScale(1.5)
        assert(trinket:GetScale() == 1.5 and arena:GetScale() == 1.5, "arena trinket scale after a change " .. trinket:GetScale())
    end
    assert(#late.eventErrors == 0, table.concat(late.eventErrors, "\n"))
end
print("PASS instance_scale_reanchor_smoke " .. flavor .. ": unchanged, drift, new frame, explicit apply, combat replay and world repair")
