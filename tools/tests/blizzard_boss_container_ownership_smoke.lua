-- The shipped ownership bridge against the real per-client core graph.
-- Native widget probes add parent-aware visibility and reject protected writes
-- in combat; they do not model WoW's secure execution or prove taint freedom.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env, widgets = world.env, world.widgets
env.MAX_BOSS_FRAMES = 5

local probes = {}
local hook = env.hooksecurefunc
env.hooksecurefunc = function(target, method, callback)
    local probe = probes[target]
    if probe and method == "SetParent" then probe.hooks = probe.hooks + 1 end
    return hook(target, method, callback)
end
-- The natives of the target sounds; MSUF_Feature_TargetSound.lua binds them when it loads.
local hasTarget, sounds = false, {}
do
    local exists = env.UnitExists
    env.SOUNDKIT = setmetatable({ INTERFACE_SOUND_LOST_TARGET_UNIT = "lost", IG_CREATURE_AGGRO_SELECT = "hostile" },
        { __index = env.SOUNDKIT })
    env.PlaySound = function(kit) sounds[#sounds + 1] = kit end
    env.UnitExists = function(unit)
        if unit == "target" then return hasTarget end
        return exists(unit)
    end
    env.UnitIsEnemy = function() return true end
    env.IsTargetLoose = function() return false end
    env.C_PlayerInteractionManager = { IsReplacingUnit = function() return false end }
end
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local core = world.core
core.Require("MSUF_EnsureDB", "boss container ownership smoke")()
local db = env.MSUF_DB
for _, unit in ipairs({ "player", "pet", "target", "targettarget", "focus", "focustarget", "boss", "arena" }) do
    db[unit] = db[unit] or {}
    db[unit].useBlizzardFrame = true
end

-- Unlike client_world's permissive unknown-API stub, an unavailable native
-- container must really read nil on older clients.
local optional = { BossFrameContainer = true, CompactArenaFrame = true, ArenaEnemyFramesContainer = true }
local lookup = getmetatable(env).__index
getmetatable(env).__index = function(t, key)
    if optional[key] then return nil end
    return lookup(t, key)
end

local function NativeFrame(name, parent)
    local frame = env.CreateFrame("Frame", name, parent or env.UIParent)
    if name then env[name] = frame end
    local probe = { hooks = 0, hides = 0, parents = 0, unregisters = 0 }
    probes[frame] = probe
    frame.IsProtected = function() return true end
    function frame:IsVisible()
        local owner = self:GetParent()
        return self:IsShown() and (not owner or owner:IsVisible())
    end
    local hide, setParent, unregister = frame.Hide, frame.SetParent, frame.UnregisterAllEvents
    function frame:Hide()
        assert(not env.InCombatLockdown(), "protected native Hide during combat: " .. tostring(name))
        probe.hides = probe.hides + 1
        return hide(self)
    end
    function frame:SetParent(owner)
        local native = probe.nativeParentWrite
        probe.nativeParentWrite = nil
        assert(native or not env.InCombatLockdown(), "protected native SetParent during combat: " .. tostring(name))
        probe.parents = probe.parents + 1
        return setParent(self, owner)
    end
    function frame:UnregisterAllEvents()
        probe.unregisters = probe.unregisters + 1
        return unregister(self)
    end
    frame:RegisterEvent("PLAYER_ENTERING_WORLD")
    return frame
end

local legacy = NativeFrame("BossTargetFrameContainer")
local legacyMembers = {}
for i = 1, env.MAX_BOSS_FRAMES do legacyMembers[i] = NativeFrame("Boss" .. i .. "TargetFrame", legacy) end
local compact, arena, member
if flavor == "Mainline" then
    compact = NativeFrame("BossFrameContainer")
    compact:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
    member = NativeFrame(nil, compact)
    member:SetAttribute("unit", "boss1")
    member:RegisterUnitEvent("UNIT_HEALTH", "boss1")
    local activeMembers = { [member] = true }
    compact.unitFramePool = { EnumerateActive = function() return next, activeMembers end }
    arena = NativeFrame("CompactArenaFrame")
    arena:RegisterEvent("ARENA_OPPONENT_UPDATE")
end
local roots = { legacy }
if compact then roots[#roots + 1], roots[#roots + 2] = compact, arena end
local apply = core.UF.DisableBlizzardFrames
local after, timers, tickers = widgets.afterCount, widgets.newTimerCount, widgets.newTickerCount
local onUpdate = {}
for _, frame in ipairs(widgets.frames) do onUpdate[frame] = frame:GetScript("OnUpdate") end

-- Native ownership is selected before the first apply. Hand-back after MSUF
-- suppression is intentionally /reload-only, as in the existing arena bridge.
apply()
for _, frame in ipairs(roots) do
    local p = probes[frame]
    assert(frame:IsVisible() and frame:GetParent() == env.UIParent, "native owner lost its container")
    assert(p.hides == 0 and p.parents == 0 and p.unregisters == 0 and p.hooks == 0,
        "native owner was mutated or hooked")
end

db.boss.useBlizzardFrame = false
apply()
assert(not legacy:IsVisible() and legacy:GetParent() ~= env.UIParent, "legacy boss container remained visible")
for _, frame in ipairs(legacyMembers) do assert(not frame:IsVisible(), "legacy boss member remained visible") end
if compact then
    assert(not compact:IsVisible() and compact:GetParent() ~= env.UIParent, "12.2 compact boss container remained visible")
    assert(not compact:IsEventRegistered("PLAYER_ENTERING_WORLD")
        and not compact:IsEventRegistered("INSTANCE_ENCOUNTER_ENGAGE_UNIT"),
        "hidden compact boss root retained its encounter-building events")
    assert(member:IsShown() and not member:IsVisible() and member:GetParent() == compact,
        "compact boss member was modified instead of hiding its container")
    assert(member:GetAttribute("unit") == "boss1" and member:IsEventRegistered("UNIT_HEALTH")
        and probes[member].unregisters == 0 and probes[member].hooks == 0,
        "compact boss member's native bindings were changed")
    assert(arena:IsVisible() and probes[arena].hooks == 0, "boss ownership changed native arena ownership")
end
db.arena.useBlizzardFrame = false
apply()
if arena then
    assert(not arena:IsVisible() and arena:IsEventRegistered("ARENA_OPPONENT_UPDATE")
        and probes[arena].unregisters == 0, "compact arena suppression lost its passive event contract")
end

-- Repeated profile applies may do bounded root work, but must not accumulate
-- hooks, helper frames, timers or OnUpdate callbacks.
local frameCount = #widgets.frames
local parentWrites = {}
for _, frame in ipairs(roots) do parentWrites[frame] = probes[frame].parents end
for _ = 1, 25 do apply() end
assert(#widgets.frames == frameCount, "repeated ownership apply allocated helper frames")
assert(widgets.afterCount == after and widgets.newTimerCount == timers and widgets.newTickerCount == tickers,
    "ownership suppression added recurring or deferred timer work")
for _, frame in ipairs(widgets.frames) do
    assert(frame:GetScript("OnUpdate") == onUpdate[frame], "ownership suppression installed an OnUpdate")
end
for _, frame in ipairs(roots) do
    assert(probes[frame].hooks == 1, "repeated apply accumulated SetParent hooks")
    assert(probes[frame].parents - parentWrites[frame] <= 50, "repeated apply caused parent-hook churn")
    frame:SetShown(true)
    assert(not frame:IsVisible(), "native SetShown escaped the hidden parent")
    local writes = probes[frame].parents
    frame:SetParent(env.UIParent)
    assert(not frame:IsVisible() and probes[frame].parents - writes <= 2,
        "native parent reset escaped suppression or recursed")
end

-- A second addon may already have hidden the root; the hook must accept its
-- hidden parent instead of bouncing between two competing SetParent hooks.
local otherHidden = env.CreateFrame("Frame", nil, env.UIParent)
otherHidden:Hide()
for _, frame in ipairs(roots) do
    local writes = probes[frame].parents
    frame:SetParent(otherHidden)
    assert(frame:GetParent() == otherHidden and probes[frame].parents == writes + 1,
        "ownership hook fought another addon's hidden parent")
end

-- A native reparent in combat is allowed by the client. Only that original
-- write is exempted in the fixture; an immediate addon write in its post-hook
-- still fails. Regen must replay the pending parent change exactly once.
widgets:SetCombat(true)
for _, frame in ipairs(roots) do
    probes[frame].nativeParentWrite = true
    frame:SetParent(env.UIParent)
    assert(frame:GetParent() == env.UIParent, "protected reparent was not deferred")
end
-- A stale combat-end notification must leave the watcher and its work intact.
world:FireEvent("PLAYER_REGEN_ENABLED")
widgets:SetCombat(false)
world:FireEvent("PLAYER_REGEN_ENABLED")
for _, frame in ipairs(roots) do assert(not frame:IsVisible(), "regen did not suppress the restored native root") end
for _, frame in ipairs(roots) do parentWrites[frame] = probes[frame].parents end
world:FireEvent("PLAYER_REGEN_ENABLED")
for _, frame in ipairs(roots) do
    assert(probes[frame].parents == parentWrites[frame], "ownership watcher kept running after the queue drained")
end

-- Edit Mode owns the wait until it closes. If combat started in the meantime,
-- the exit callback must rearm the idle regen watcher before it lets go.
do
    local registry, manager = env.EventRegistry, env.EditModeManagerFrame
    local exit, owner
    env.EditModeManagerFrame = { IsShown = function() return true end }
    env.EventRegistry = {
        RegisterCallback = function(_, event, callback, key)
            assert(event == "EditMode.Exit" and not exit)
            exit, owner = callback, key
        end,
        UnregisterCallback = function(_, event, key)
            assert(event == "EditMode.Exit" and key == owner)
            exit = nil
        end,
    }
    local frame = compact or legacy
    local hidden = frame:GetParent()
    frame:SetParent(env.UIParent)
    local writes = probes[frame].parents
    assert(exit and frame:GetParent() == env.UIParent, "Edit Mode did not defer the parent change")
    env.EditModeManagerFrame = manager
    widgets:SetCombat(true)
    exit(owner)
    env.EventRegistry = registry
    assert(not exit, "Edit Mode retained its exit callback")
    world:FireEvent("PLAYER_REGEN_ENABLED")
    widgets:LeaveCombat()
    assert(frame:GetParent() == hidden and probes[frame].parents == writes + 1, "Edit Mode lost the deferred parent")
end

-- Initial suppression can also arrive from a combat-deferred profile apply.
-- Newly encountered protected roots retain their state until regen.
local fresh = NativeFrame(flavor == "Mainline" and "BossFrameContainer" or "BossTargetFrameContainer")
widgets:SetCombat(true)
apply()
assert(fresh:IsVisible() and probes[fresh].hides == 0 and probes[fresh].parents == 0,
    "initial protected hide/reparent ran during combat")
world:FireEvent("PLAYER_REGEN_ENABLED")
widgets:SetCombat(false)
world:FireEvent("PLAYER_REGEN_ENABLED")
assert(not fresh:IsVisible() and probes[fresh].hooks == 1, "initial combat suppression was lost at regen")
assert(probes[fresh].hides == 1 and probes[fresh].parents == 1, "protected suppression must replay exactly once")

-- Mainline's battleground flag carriers use the arena unit tokens but live
-- under a separate right-side root. Blizzard shows that root again on updates.
do
    local carriers = NativeFrame("ArenaEnemyFramesContainer")
    local matches = NativeFrame("ArenaEnemyMatchFramesContainer", carriers)
    local carrier = NativeFrame("ArenaEnemyMatchFrame1", matches)
    carrier:SetAttribute("unit", "arena1")
    carrier:RegisterEvent("ARENA_OPPONENT_UPDATE")
    local p = probes[carriers]
    db.arena.useBlizzardFrame = true
    apply()
    assert(carrier:IsVisible() and p.parents == 0 and p.hooks == 0, "native flag carrier opt-in ignored")

    db.arena.useBlizzardFrame = false
    widgets:SetCombat(true)
    apply()
    world:FireEvent("PLAYER_REGEN_ENABLED")
    assert(carrier:IsVisible() and p.parents == 0, "protected flag carrier changed during combat")
    widgets:LeaveCombat()
    for _, hasFlag in ipairs({ true, false, true }) do
        carrier:SetShown(hasFlag)
        matches:Show()
        carriers:Show()
        assert(carrier:IsVisible() == (hasFlag and flavor ~= "Mainline"),
            "duplicate Blizzard battleground carrier or changed non-Mainline ownership")
    end
    apply()
    assert(p.parents == (flavor == "Mainline" and 1 or 0) and p.hooks == 0 and p.unregisters == 0,
        "carrier suppression churned, hooked or unregistered the native root")
    assert(carrier:GetParent() == matches and carrier:GetAttribute("unit") == "arena1"
        and carrier:IsEventRegistered("ARENA_OPPONENT_UPDATE"), "native carrier button was changed")
end

-- A default pet starts under PlayerFrame and joins its managed container on
-- show. A custom layout detaches it to UIParent, even before a summon.
local function CheckPet(label, config)
    local keepPlayer, keepPet = config.player == true, config.pet == true
    local managed, summoned = not config.detached, not config.laterSummon
    local expectPlayer = keepPlayer or config.needsPlayer == true
    local player = NativeFrame("PlayerFrame")
    local bars = NativeFrame("RuneFrame", player)
    local container = NativeFrame(nil, player)
    local pet = NativeFrame("PetFrame", player)
    local ready = not config.lateLayout
    function pet:IsInitialized() return ready end
    function pet:IsInDefaultPosition() return ready and managed end
    pet:SetShown(summoned)
    local function Layout()
        if not managed then pet:SetParent(env.UIParent)
        elseif pet:IsShown() then pet:SetParent(container) end
    end
    if ready then Layout() end
    db.player.useBlizzardFrame, db.pet.useBlizzardFrame = keepPlayer, keepPet
    apply()
    if config.lateLayout then
        assert(probes[player].hooks == 0 and probes[bars].unregisters == 0, label .. ": premature suppression")
        ready = true
        Layout()
        world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
        world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    end
    if keepPet then
        assert(pet:IsVisible() == summoned, label .. ": initial visibility")
        pet:Show()
        assert(pet:IsVisible(), label .. ": summon under XML parent")
        Layout()
    end
    assert(pet:IsVisible() == keepPet and player:IsVisible() == expectPlayer, label .. ": ownership")
    assert(probes[pet].unregisters == (keepPet and 0 or 1), label .. ": pet events")
    assert(probes[player].hooks == (expectPlayer and 0 or 1), label .. ": player hook")
    assert(probes[bars].unregisters == ((expectPlayer or core.Client.IsClassic) and 0 or 1), label .. ": resource events")
    assert(db.player.useBlizzardFrame == keepPlayer and db.pet.useBlizzardFrame == keepPet)
    print("PASS " .. label .. " player=" .. tostring(player:IsVisible()) .. " pet=" .. tostring(pet:IsVisible()))
end
CheckPet("both suppressed", {})
CheckPet("player only", { player = true })
CheckPet("both native", { player = true, pet = true })
CheckPet("detached", { pet = true, detached = true })
CheckPet("managed", { pet = true, needsPlayer = true })
CheckPet("later summon", { pet = true, laterSummon = true, needsPlayer = true })
CheckPet("late managed layout", { pet = true, laterSummon = true, lateLayout = true, needsPlayer = true })
CheckPet("late detached layout", { pet = true, detached = true, lateLayout = true })
-- Blizzard's TargetFrame plays the target sounds itself while it is in use, also when only its Target of Target child
-- is left to Blizzard. MSUF plays them for the frame it parked, which comes back with a reload only.
do
    local target = NativeFrame("TargetFrame")
    target:RegisterEvent("PLAYER_TARGET_CHANGED")
    env.TargetFrameToT = NativeFrame("TargetFrameToT", target)
    env.ComboFrame = NativeFrame("ComboFrame", target)
    db.general.playTargetSelectLostSounds = true
    core.PublicGlobals.MSUF_TargetSoundDriver_ApplySetting()
    for _, case in ipairs({
        { "both native", true, true, "" }, { "target native", true, false, "" }, { "target of target native", false, true, "" },
        { "both replaced", false, false, "hostile lost" }, { "handed back before a reload", true, true, "hostile lost" },
    }) do
        db.target.useBlizzardFrame, db.targettarget.useBlizzardFrame = case[2], case[3]
        apply()
        sounds = {}
        for _, exists in ipairs({ true, false }) do
            hasTarget = exists
            world:FireEvent("PLAYER_TARGET_CHANGED")
        end
        local played = table.concat(sounds, " ")
        assert(played == case[4], ("target sounds, %s: expected %q, played %q"):format(case[1], case[4], played))
        assert(target:IsEventRegistered("PLAYER_TARGET_CHANGED") == (case[4] == ""), case[1] .. ": wrong owner of the target events")
    end
end
if flavor == "Mainline" then
    optional.CastingBarFrame, optional.GamepadPlayerCastingBarFrame = true, true
    local cast = core.Castbars
    local function CheckCastbar(label, config)
        local backend, locked = config.backend or "BLIZZARD", not config.unlocked
        local keep = config.keep == true
        local player = NativeFrame("PlayerFrame")
        local pet = NativeFrame("PetFrame", player)
        local bar = NativeFrame("PlayerCastingBarFrame")
        bar:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
        local function Layout(lock)
            bar.attachedToPlayerFrame = lock
            bar:SetParent(lock and player or env.UIParent)
        end
        function bar:IsInitialized() return self.attachedToPlayerFrame ~= nil end
        if not config.late then Layout(locked) end
        db.player.useBlizzardFrame, db.pet.useBlizzardFrame = false, false
        db.player.enabled, db.general.castbarPlayerBackend = not config.disabled, backend
        cast.Config.Invalidate()
        apply()
        assert(not pet:IsVisible() and probes[pet].unregisters == 1, label .. ": independent pet suppression")
        if config.late then
            assert(probes[player].hooks == 0, label .. ": parked before layout")
            world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
            assert(probes[player].hooks == 0, label .. ": parked before initialization")
            Layout(locked)
            world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
        end
        assert(player:IsVisible() == keep and probes[player].hooks == (keep and 0 or 1), label .. ": player ownership")
        assert(probes[pet].unregisters == 1 and probes[bar].parents == 1, label .. ": unrelated writes")
        if keep or not locked then
            assert(bar:IsVisible() and bar:IsEventRegistered("UNIT_SPELLCAST_START"), label .. ": hidden castbar")
            assert(probes[player].unregisters == (keep and 0 or 1), label .. ": player events")
        end
        assert(db.general.castbarPlayerBackend == backend and not db.player.useBlizzardFrame)
        print("PASS " .. label)
        return player, bar, Layout
    end
    CheckCastbar("locked native castbar", { keep = true })
    CheckCastbar("unlocked native castbar", { unlocked = true })
    CheckCastbar("disabled player fallback", { backend = "MSUF", disabled = true, keep = true })
    CheckCastbar("force off overrides fallback", { backend = "FORCE_OFF", disabled = true })
    CheckCastbar("MSUF replacement", { backend = "MSUF" })
    CheckCastbar("late unlocked layout", { unlocked = true, late = true })
    local player, bar, layout = CheckCastbar("late locked layout", { late = true, keep = true })
    layout(false)
    widgets:SetCombat(true)
    world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    world:FireEvent("PLAYER_REGEN_ENABLED")
    assert(probes[player].unregisters == 0, "parked during lockdown")
    widgets:SetCombat(false)
    layout(true)
    world:FireEvent("PLAYER_REGEN_ENABLED")
    assert(bar:IsVisible() and probes[player].hooks == 0, "stale unlock parked the required host")
    layout(false)
    world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    assert(not player:IsVisible() and bar:IsVisible(), "unlocked layout retained player")
    layout(true)
    local before = #world.prints
    world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    world:FireEvent("EDIT_MODE_LAYOUTS_UPDATED")
    assert(#world.prints == before + 1 and world.prints[#world.prints]:find("/reload", 1, true), "missing or repeated reload notice")
    assert(not player:IsVisible() and bar:GetParent() == player, "parked host restored without reload")
    print("PASS layout changes, combat and reload boundary")
    player, bar = CheckCastbar("locked before provider change", { keep = true })
    bar.unit = "player"
    cast.Bridge.ApplyPlayerFrameChange()
    db.general.castbarPlayerBackend = "MSUF"
    cast.Config.Invalidate()
    assert(cast.Bridge.ApplyPlayerFrameChange() and not player:IsVisible(), "provider change kept the host")
    before = #world.prints
    db.player.enabled = false
    assert(cast.Bridge.ApplyPlayerFrameChange() and not cast.Bridge.IsCastbarEnabledForUnit("player"))
    assert(#world.prints == before + 1 and world.prints[#world.prints]:find("/reload", 1, true), "silent frame-off handback")
    assert(not player:IsVisible() and db.general.castbarPlayerBackend == "MSUF", "handback rewrote ownership")
    print("PASS provider change and frame-off handback")
end
local scope = compact and "native/legacy/compact, arena" or "native/legacy, absent compact containers"
print("PASS Blizzard boss container ownership " .. flavor .. ": " .. scope .. ", combat, reparent and bounded apply")
