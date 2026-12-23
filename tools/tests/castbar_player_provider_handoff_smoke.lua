-- The real Player Frame switch, profile application and deferred player castbar ownership.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local Rows = dofile(root .. "/tools/tests/menu_editor_unit_rows.lua")
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
local native, registrations, suppressions
local menu = MenuWorld.Open(root, flavor, {
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true, keepFlush = true, locale = arg[3],
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        local env = world.env
        env.issecretvalue = Secrets.IsSecret
        native = env.CreateFrame("StatusBar", "PlayerCastingBarFrame", env.UIParent)
        env.PlayerCastingBarFrame = native
        native.unit = "player"
        native.SetUnit = function() error("handoff must not call Blizzard SetUnit") end
        native:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")
        native:Hide()
        local register, unregister, unregisterEvent = native.RegisterUnitEvent, native.UnregisterAllEvents, native.UnregisterEvent
        registrations, suppressions = 0, 0
        function native:RegisterUnitEvent(...)
            assert(not env.InCombatLockdown(), "native castbar registered during combat")
            registrations = registrations + 1
            return register(self, ...)
        end
        function native:UnregisterAllEvents()
            assert(not env.InCombatLockdown(), "native castbar unregistered during combat")
            suppressions = suppressions + 1
            return unregister(self)
        end
        function native:UnregisterEvent(event)
            assert(not env.InCombatLockdown(), "native castbar event unregistered during combat")
            return unregisterEvent(self, event)
        end
    end,
    beforeOptions = function(world)
        world:LoadSavedVariables("MidnightSimpleUnitFrames", {
            MSUF_GlobalDB = {
                profiles = { ["Force Off at login"] = {
                    _msufProfileSchema = world.core.ProfilePolicy.CurrentSchema,
                    player = { enabled = false },
                    general = { castbarPlayerBackend = "FORCE_OFF", enablePlayerCastbar = false },
                } },
                char = { ["Tester-Realm"] = { activeProfile = "Force Off at login" } },
            },
        })
        assert(world.env.MSUF_DB.player.enabled == false, "fixture did not bind the saved disabled player frame")
        world:FireEvent("PLAYER_LOGIN")
        assert(world.core.Castbars.Config.Read("player").backend == "HIDE", "saved Force Off lost at login")
        assert(native.events.UNIT_SPELLCAST_START == nil, "startup re-enabled the forced-off Blizzard castbar")
    end,
})
local world, env, core, M = menu.world, menu.env, menu.core, menu.M
local castbars, apply = core.Castbars, core.ApplyService
local function Settle()
    menu:RunTimers()
    apply.Flush()
    menu:RunTimers()
end
local FORCE_OFF_WARNING = "Blizzard castbar is forced off. Without another castbar addon, you may have no player castbar."
local ui
-- The editor pools its row widgets: reveal a Player row right before every use. The provider row stays reachable
-- while the frame is off; it is what hands the castbar to Blizzard.
local function PlayerRow(savedKey)
    local widget, _, shown = Rows.Show(menu, "player", savedKey)
    ui = shown
    ui:RefreshSelection()
    Settle()
    return widget, widget._msuf2CommandAction
end
local function Provider() return PlayerRow("general.castbarPlayerBackend") end
-- The Whole frame part's switch is the Player frame switch.
local function FrameSwitch()
    ui = Rows.Open(menu, "player")
    local presence = ui.partByKey["Whole frame"].presence
    assert(ui:Reveal("player", "Whole frame", presence))
    Settle()
    local button = assert(ui.unitEditorWidgets[presence.key], "the Player frame switch is missing")
    return button, button._msuf2CommandAction
end
local function CastbarPresence() return ui.partByKey.Castbar.presence end
Provider()

local function ExpectBackend(expected)
    assert(castbars.Config.Read("player").backend == expected, flavor .. ": expected player backend " .. expected)
    assert((native.events.UNIT_SPELLCAST_START ~= nil) == (expected == "BLIZZARD"), "native event ownership differs")
    local player = castbars.Frames.Get("player")
    assert((player and player.events.UNIT_SPELLCAST_START ~= nil or false) == (expected == "MSUF"), "MSUF event ownership differs")
    if expected ~= "MSUF" then
        assert(not player or (not player:IsShown() and player:GetScript("OnUpdate") == nil), "MSUF left an active castbar")
    end
end
local function Choose(backend)
    castbars.Backend.Set("player", backend, env.MSUF_DB.general)
    apply.RequestCastbarUnit("player", "CASTBAR_TEST_PROVIDER")
    Settle()
    M.Refresh()
    ExpectBackend(backend)
end
local function SetFrameEnabled(enabled)
    local switch, action = FrameSwitch()
    if action.get() ~= enabled then switch:Click("LeftButton") end
    Settle()
    assert((env.MSUF_DB.player.enabled ~= false) == enabled, "frame switch did not write profile")
end
local function SelectProvider(value, disabled)
    local provider = Provider()
    assert(provider:IsEnabled(), "player cannot reach the provider selector")
    provider:Click()
    for _, row in ipairs(world.widgets.frames) do
        if row:IsShown() and row._msuf2Owner == provider and row._msuf2Value == value then
            assert(not not row._msuf2DropdownDisabled == not not disabled, "provider option has wrong availability: " .. value)
            row:Click()
            M.Widgets.CloseDropdown({ immediate = true })
            Settle()
            return
        end
    end
    error("provider item missing: " .. value)
end
-- The Castbar part names Force Off in the note above its rows; it replaces the 7.0 red accordion header.
local function ForceOffNoteShown()
    local note = ui.actionsNote
    if ui.homes then
        -- A unit frame's home shows the note at the top of its action strip.
        note = nil
        for key, widget in pairs(ui.currentRows and ui.currentRows.widgets or {}) do
            if key:match("^actions:") and widget and widget:IsVisible() then note = widget.note end
        end
    end
    return note and note:IsShown() and note:GetText() == M.Tr(FORCE_OFF_WARNING) and note or nil
end
local function ExpectForceOff()
    ExpectBackend("HIDE")
    local provider, action = Provider()
    assert(action.get() == "FORCE_OFF" and provider:IsEnabled(), "provider lost the selected Force Off value")
    assert(env.MSUF_DB.general.castbarPlayerBackend == "FORCE_OFF", "Force Off was not preserved in the profile")
    assert(env.MSUF_DB.general.enablePlayerCastbar == false, "Force Off left the legacy MSUF castbar enabled")
    local note = assert(ForceOffNoteShown(), "Force Off warning missing in the Castbar part")
    assert(note:GetWidth() <= ui.inspectWidth and note.wordWrap, "Force Off warning overflows the inspector or does not wrap")
end
ExpectForceOff()
SelectProvider("MSUF", true)
ExpectForceOff()
SelectProvider("BLIZZARD")
ExpectBackend("BLIZZARD")
Provider()
assert(not ForceOffNoteShown(), "returning to Blizzard kept the Force Off warning")
castbars.Previews.SetPlayerCastbarTestMode(false, true)
ExpectBackend("BLIZZARD")
SetFrameEnabled(true)
SelectProvider("MSUF")
ExpectBackend("MSUF")

-- A managed Blizzard bar cannot be hidden. Its readback can lose Color in 12.2.
do
    local getAlpha, setAlpha, isShown = native.GetAlpha, native.SetAlpha, native.IsShown
    local privateAlpha, privateShown = Secrets.New("number"), Secrets.New("boolean")
    local function Restricted() return privateAlpha end
    native.isManagedFrame = true
    native:Show()
    function native:SetAlpha(value)
        assert(not Secrets.IsSecret(value), "replayed restricted Blizzard castbar alpha")
        setAlpha(self, value)
    end
    local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_Castbars_Bridge.lua", { strict = true })
    for _, initial in ipairs({ 0.42, 0, 1 }) do
        native:SetAlpha(initial)
        if initial == 1 then native.GetAlpha = Restricted end
        castbars.NativeOwner.Conceal(native)
        assert(getAlpha(native) == 0 and native:IsShown(), "managed bar was not concealed safely")
        if initial == 0.42 then
            native.GetAlpha = Restricted
            castbars.NativeOwner.Conceal(native)
        end
        native.GetAlpha = getAlpha
        Choose("BLIZZARD")
        assert(native:GetAlpha() == initial, "provider handoff lost original opacity")
        native:Hide()
        Choose("MSUF")
        native:Show()
    end
    native.IsShown = function() return privateShown end
    castbars.NativeOwner.Conceal(native)
    native.IsShown = isShown
    native:Hide()
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    native.isManagedFrame, native.SetAlpha = nil, setAlpha
end

for _, preferred in ipairs({ "MSUF", "BLIZZARD", "HIDE" }) do
    Choose(preferred)
    local before, priorSuppressions = registrations, suppressions
    SetFrameEnabled(false)
    ExpectBackend("BLIZZARD")
    local provider, providerAction = Provider()
    assert(providerAction.get() == "BLIZZARD" and provider:IsEnabled(), "provider must display the Blizzard fallback and allow Force Off")
    assert(env.MSUF_DB.general.castbarPlayerBackend == preferred, "forced backend overwrote preference")
    assert(env.MSUF_DB.general.enablePlayerCastbar == (preferred == "MSUF"), "forced backend overwrote legacy preference")
    providerAction.set("MSUF")
    assert(env.MSUF_DB.general.castbarPlayerBackend == preferred, "disabled Player frame accepted the MSUF provider")
    SetFrameEnabled(true)
    ExpectBackend(preferred)
    if preferred == "BLIZZARD" then
        assert(registrations == before and suppressions == priorSuppressions, "Blizzard ownership changed without a provider transition")
    else
        assert(registrations == before + 13, "Blizzard release did not restore the canonical unit events exactly once")
    end
end

Choose("MSUF")
SelectProvider("FORCE_OFF")
ExpectForceOff()
assert(not M.UnitEditorRows.PresenceEnabled(CastbarPresence(), "player"), "ordinary Enable Castbar switch can bypass Force Off")
assert(not M.UnitEditorRows.SetPresence(CastbarPresence(), "player", true), "Enable Castbar bypassed Force Off")
Settle()
ExpectForceOff()
-- Another part open: the Castbar part is not what keeps Force Off.
assert(ui:SelectPart("Whole frame", true))
Settle()
ExpectForceOff()
SetFrameEnabled(false)
ExpectForceOff()
SelectProvider("BLIZZARD")
ExpectBackend("BLIZZARD")
SelectProvider("FORCE_OFF")
ExpectForceOff()
SetFrameEnabled(true)
ExpectForceOff()
SelectProvider("MSUF")
ExpectBackend("MSUF")

-- Force Off must leave an already externally suppressed Blizzard castbar muted
-- when the user switches back to the Blizzard provider.
Choose("BLIZZARD")
native:UnregisterAllEvents()
local beforeRelease = registrations
SelectProvider("FORCE_OFF")
ExpectForceOff()
SelectProvider("BLIZZARD")
assert(native.events.UNIT_SPELLCAST_START == nil and registrations == beforeRelease,
    "leaving Force Off undid another addon's native castbar suppression")
native:RegisterUnitEvent("UNIT_SPELLCAST_START", "player")

Choose("HIDE")
SetFrameEnabled(false)
M.ClearHistory()
SelectProvider("FORCE_OFF")
ExpectForceOff()
assert(M.Undo(), "provider change to Force Off cannot be undone")
Settle()
ExpectBackend("BLIZZARD")
assert(env.MSUF_DB.general.castbarPlayerBackend == "HIDE", "Force Off Undo lost the ordinary hidden preference")
assert(M.Redo(), "provider change to Force Off cannot be redone")
Settle()
ExpectForceOff()
SetFrameEnabled(true)
SelectProvider("MSUF")
ExpectBackend("MSUF")
M.ClearHistory()
local frameSwitch, frameAction = FrameSwitch()
assert(M.BeginHistoryTransaction("player frame", "menu", nil))
assert(frameAction.get(), "the Player frame is not on before the history transaction")
frameSwitch:Click("LeftButton")
M.CommitHistoryTransaction()
Settle()
ExpectBackend("BLIZZARD")
assert(M.Undo(), "frame disable could not be undone")
Settle()
ExpectBackend("MSUF")
assert(M.Redo(), "frame disable could not be redone")
Settle()
ExpectBackend("BLIZZARD")
SetFrameEnabled(true)

-- Direct requests exercise the combat queue. Opening or editing the menu is
-- separately locked in combat, but imports and deferred requests can arrive.
world:EnterCombat()
local before = registrations
for _, enabled in ipairs({ false, true, false }) do
    env.MSUF_DB.player.enabled = enabled
    assert(apply.RequestUnitDomains("player", "CASTBAR_TEST_FRAME"))
    assert(apply.Flush(), "setting was not queued during combat")
    ExpectBackend("MSUF")
    assert(registrations == before, "native bar released before combat ended")
end
world:LeaveCombat()
Settle()
ExpectBackend("BLIZZARD")
assert(registrations == before + 13, "combat queue applied more than its final switch")
SetFrameEnabled(true)
ExpectBackend("MSUF")

-- The original backend remains live if changes in the queue cancel out.
world:EnterCombat()
before = registrations
env.MSUF_DB.player.enabled = false
apply.RequestUnitDomains("player", "CASTBAR_TEST_FRAME")
env.MSUF_DB.player.enabled = true
apply.RequestUnitDomains("player", "CASTBAR_TEST_FRAME")
world:LeaveCombat()
Settle()
ExpectBackend("MSUF")
assert(registrations == before, "net-zero change released the native castbar")

Choose("BLIZZARD")
world:EnterCombat()
for _, backend in ipairs({ "FORCE_OFF", "BLIZZARD", "FORCE_OFF" }) do
    castbars.Backend.Set("player", backend, env.MSUF_DB.general)
    assert(apply.RequestCastbarUnit("player", "CASTBAR_TEST_FORCE_OFF"))
    assert(apply.Flush(), "Force Off was not queued during combat")
    assert(native.events.UNIT_SPELLCAST_START, "Force Off changed native event ownership before combat ended")
end
world:LeaveCombat()
Settle()
ExpectBackend("HIDE")
Choose("MSUF")

-- A deferred native apply must retire its combat-end listener after one drain.
local nativeApply, nativeApplies = castbars.NativeOwner.Apply, 0
function castbars.NativeOwner:Apply()
    nativeApplies = nativeApplies + 1
    return nativeApply(self)
end
world:EnterCombat()
castbars.NativeOwner:Apply()
world:LeaveCombat()
assert(nativeApplies == 2, "native ownership did not drain once")
world:EnterCombat()
world:LeaveCombat()
assert(nativeApplies == 2, "native ownership stayed subscribed to combat end")
castbars.NativeOwner.Apply = nativeApply

-- Bind an older profile whose player frame was already disabled.
local profiles = core.PublicGlobals
local original = env.MSUF_ActiveProfile
assert(original and env.MSUF_GlobalDB.profiles[original] == env.MSUF_DB, "no active login profile")
local saved = env.CopyTable(env.MSUF_DB)
env.MSUF_GlobalDB.profiles["Disabled player"] = saved
saved.player.enabled = false
saved.general.castbarPlayerBackend = nil
saved.general.enablePlayerCastbar = true
assert(profiles.MSUF_SwitchProfile("Disabled player"))
Settle()
ExpectBackend("BLIZZARD")
assert(env.MSUF_DB.general.castbarPlayerBackend == "MSUF", "legacy preference was not retained")
SetFrameEnabled(true)
ExpectBackend("MSUF")
SetFrameEnabled(false)
assert(profiles.MSUF_SwitchProfile(original))
Settle()
ExpectBackend("MSUF")
saved.general.castbarPlayerBackend = "FORCE_OFF"
saved.general.enablePlayerCastbar = false
saved.player.enabled = false
assert(profiles.MSUF_SwitchProfile("Disabled player"))
Settle()
ExpectForceOff()
assert(profiles.MSUF_SwitchProfile(original))
Settle()
ExpectBackend("MSUF")
print("PASS player castbar provider handoff: " .. flavor)
