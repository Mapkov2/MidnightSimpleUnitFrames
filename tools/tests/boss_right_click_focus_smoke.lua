-- Native boss/arena right-click actions, profile lifecycle and menu integration.
-- The client sandbox models state-driver writes as secure and rejects addon
-- attribute writes in lockdown. Rendering and real client taint need a live test.
local root, flavor = assert(arg[1]), assert(arg[2])
local scope = arg[3] or "boss"
assert(scope == "boss" or scope == "arena")
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env = world.env
local combat, secure = false, false
local drivers, registrations, removals = {}, 0, 0
env.InCombatLockdown = function() return combat end
local function Resolve(frame, attribute, expression)
    local yes, no = expression:match("^%[combat%] ([^;]+); (.+)$")
    assert(yes and no, "unexpected native combat expression")
    secure = true
    frame:SetAttribute(attribute, combat and yes or no)
    secure = false
end
env.RegisterAttributeDriver = function(frame, attribute, expression)
    assert(not combat, "registered driver in lockdown")
    drivers[frame] = drivers[frame] or {}
    drivers[frame][attribute] = expression
    registrations = registrations + 1
    Resolve(frame, attribute, expression)
end
env.UnregisterAttributeDriver = function(frame, attribute)
    assert(not combat, "removed driver in lockdown")
    if drivers[frame] then drivers[frame][attribute] = nil end
    removals = removals + 1
end
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
local UF = world.core.UF
world.core.EnsureDB(true)
local db = UF.Config.GetDB()
assert(db[scope].rightClickFocusInCombat == nil, "untouched profiles must remain sparse and opt in")
for _, value in ipairs({ true, false }) do
    db[scope].rightClickFocusInCombat = value
    world.core.EnsureDB(true)
    db = UF.Config.GetDB()
    assert(db[scope].rightClickFocusInCombat == value, "normalization changed an explicit focus preference")
end
db[scope].rightClickFocusInCombat = nil
world.core.EnsureDB(true)
db = UF.Config.GetDB()
assert(db[scope].rightClickFocusInCombat == nil, "normalization materialized an absent focus preference")
local originalSet = world.widgets.Methods.SetAttribute
world.widgets.Methods.SetAttribute = function(frame, key, value)
    assert(not combat or secure, "insecure protected write in combat: " .. key)
    return originalSet(frame, key, value)
end
-- The real Factory configures clicks; unrelated health rendering needs live data.
UF.ApplySpec = function() return true end
local function Apply()
    UF.Config.Refresh()
    return UF.Factory.Apply(scope)
end
local function Combat(value)
    combat = value
    for frame, attrs in pairs(drivers) do
        for attribute, expression in pairs(attrs) do Resolve(frame, attribute, expression) end
    end
end
local supported = world.core.Client.SupportsUnit(scope .. "1")
local count = scope == "arena" and world.core.Client.MaxArenaOpponents or 5
if supported then
    -- Precreate the native buttons: unknown global frame names deliberately
    -- resolve to permissive sentinels in client_world's load-only harness.
    local units = { "target" }
    for i = 1, count do units[#units + 1] = scope .. i end
    local other = scope == "boss" and "arena" or "boss"
    if world.core.Client.SupportsUnit(other .. "1") then
        local otherCount = other == "arena" and world.core.Client.MaxArenaOpponents or 5
        for i = 1, otherCount do units[#units + 1] = other .. i end
    end
    units[#units + 1], units[#units + 2] = "player", "pet"
    for _, unit in ipairs(units) do
        local frame = env.CreateFrame("Button", nil, env.UIParent)
        -- A spawned unit frame carries its activate method (Factory_Spawn SpawnFrame); the factory calls it on apply.
        frame.MSUFUnitKey, frame._msufActivate = unit, function() end
        UF.frames[unit] = frame
    end
    Apply()
    for i = 1, count do
        local f = assert(UF.frames[scope .. i], "missing boss button")
        assert(f:GetAttribute("*type2") == "togglemenu", "opt-out lost context menu")
        assert(f:GetAttribute("*type1") == "target", "left click changed")
    end
    -- With toggleForVehicle, Blizzard's secure click trades Player and Pet in a vehicle; the frames keep showing their unit.
    UF.Factory.Apply("player")
    UF.Factory.Apply("pet")
    for _, unit in ipairs({ "player", "pet" }) do
        local f = UF.frames[unit]
        assert(f:GetAttribute("unit") == unit and f:GetAttribute("*type1") == "target" and not f:GetAttribute("toggleForVehicle"),
            unit .. ": a click in a vehicle hits another unit than the frame shows")
    end
    assert(registrations == 0, "opt-out registered drivers")
    db[scope].rightClickFocusInCombat = true
    Apply()
    assert(registrations == count, "each boss needs exactly one driver: " .. registrations
        .. " current=" .. tostring(env.MSUF_DB[scope].rightClickFocusInCombat)
        .. " original=" .. tostring(db[scope].rightClickFocusInCombat))
    Apply()
    assert(registrations == count, "reapply registered duplicate drivers")
    UF.Factory.Apply("target")
    assert(not drivers[UF.frames.target], "non-boss frame got a focus driver")
    if UF.frames[other .. "1"] then
        UF.Factory.Apply(other)
        assert(not drivers[UF.frames[other .. "1"]], "boss and arena settings are coupled")
    end
    for round = 1, 2 do
        Combat(true)
        for i = 1, count do
            local f = UF.frames[scope .. i]
            assert(f:GetAttribute("*type2") == "focus", "combat click opens menu")
            assert(f:GetAttribute("unit") == scope .. i, "focus uses wrong boss")
            assert(f:GetAttribute("*type1") == "target", "combat changed left click")
        end
        Combat(false)
        assert(UF.frames[scope .. "1"]:GetAttribute("*type2") == "togglemenu", "combat exit lost menu")
    end
    -- A profile/setting change in combat is deferred by the existing Factory.
    Combat(true)
    db[scope].rightClickFocusInCombat = false
    Apply()
    assert(removals == 0 and UF.frames[scope .. "1"]:GetAttribute("*type2") == "focus", "combat apply mutated clicks")
    Combat(false)
    Apply()
    assert(removals == count, "disabling did not remove every boss driver")
    Combat(true)
    assert(UF.frames[scope .. "1"]:GetAttribute("*type2") == "togglemenu", "disabled driver still runs")
    Combat(false)
    -- Exact modifier click-cast actions keep priority; reapply must preserve them.
    UF.frames[scope .. "1"]:SetAttribute("shift-type2", "spell")
    db[scope].rightClickFocusInCombat = true
    Apply()
    assert(UF.frames[scope .. "1"]:GetAttribute("shift-type2") == "spell", "modifier binding overwritten")
    -- Replacing the profile table must use its setting on the next apply.
    local replacement = {}
    for key, value in pairs(db) do replacement[key] = value end
    replacement[scope] = {}
    for key, value in pairs(db[scope]) do replacement[scope][key] = value end
    replacement[scope].rightClickFocusInCombat = false
    env.MSUF_DB = replacement
    Apply()
    assert(removals == count * 2, "profile replacement did not disable focus")
end

-- The focus option is a Whole frame row of the Boss and Arena editors, not of any other unit.
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = MenuWorld.Open(root, flavor, { clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(menuWorld)
        MenuWorld.InstallNativeUnitInputs(menuWorld)
        local menuEnv = menuWorld.env
        menuEnv.C_EncodingUtil = codec.New()
        menuEnv.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
            { __index = menuEnv.Enum })
    end })
local M = mw.M
assert(not Rows.Find(Rows.Open(mw, "target"), "target.rightClickFocusInCombat"), "focus toggle leaked onto target")
if supported then
    M.EnsureDB()[scope].enabled = true
    local toggle = Rows.Show(mw, scope, scope .. ".rightClickFocusInCombat")
    local set = toggle._msuf2CommandAction.set
    local function CheckOptOut(expected)
        assert(M.EnsureDB()[scope].rightClickFocusInCombat == expected, "unexpected starting opt-out")
        set(true)
        assert(M.EnsureDB()[scope].rightClickFocusInCombat == true, "editor row did not enable focus")
        set(false)
        assert(M.EnsureDB()[scope].rightClickFocusInCombat == expected, "editor changed the original opt-out")
        assert(toggle._msuf2CommandAction.get() == false, "editor row did not disable focus")

        local ui, Reset = Rows.Open(mw, scope), M.UnitEditorReset
        local part = assert(ui.partByKey["Whole frame"], "no Whole frame part")
        Rows.Show(mw, scope, scope .. ".rightClickFocusInCombat")
        local quiet = Reset.Count(ui, part)
        set(true)
        assert(Reset.Count(ui, part) == quiet + 1, "the part reset does not count the focus option")
        local prompt, shown = M.ShowPrompt, nil
        M.ShowPrompt = function(_, spec) shown = spec end
        assert(Reset.Prompt(ui, part), "the part reset lists no change")
        M.ShowPrompt = prompt
        assert(shown.text:find("Right-click focus in combat", 1, true), "the part reset does not name the focus option")
        M.SyncExternalHistoryState()
        assert(shown.onAccept() == true, "the part reset refused")
        assert(M.EnsureDB()[scope].rightClickFocusInCombat == expected, "part reset lost the factory opt-out")
        assert(toggle._msuf2CommandAction.get() == false, "the part reset left the focus option on")
        assert(Reset.Count(ui, part) == quiet, "the part reset still counts the focus option")
        assert(M.Undo(), "the part reset left no undo step")
        mw:RunTimers()
        assert(M.EnsureDB()[scope].rightClickFocusInCombat == true, "one Undo did not bring the focus option back")
        assert(toggle._msuf2CommandAction.get() == true, "Undo still shows the focus option off")
        assert(M.Redo(), "the part reset could not Redo")
        mw:RunTimers()
        assert(M.EnsureDB()[scope].rightClickFocusInCombat == expected, "Redo changed the opt-out")
        assert(toggle._msuf2CommandAction.get() == false, "Redo still shows the focus option on")
    end
    -- Modern Raid UI stores false. The earlier factory left the same switch absent.
    local factory = M.UnitSectionsShared.FactoryProfile()[scope]
    assert(factory.rightClickFocusInCombat == false)
    CheckOptOut(false)
    -- An older profile can lack the switch even though the installed factory now supplies false.
    M.EnsureDB()[scope].rightClickFocusInCombat = nil
    M.SyncExternalHistoryState()
    CheckOptOut(nil)
    M.EnsureDB()[scope].rightClickFocusInCombat = nil
    factory.rightClickFocusInCombat = nil
    M.SyncExternalHistoryState()
    CheckOptOut(nil)
end
print(scope .. " right-click focus: PASS (" .. flavor .. ")")