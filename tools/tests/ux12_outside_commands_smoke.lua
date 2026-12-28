-- UX12 outside the menu: the slash commands that delete or overwrite data ask first and the ask expires,
-- one combat sentence, /msuf profile says which of its two things it did, the menu-load line names the
-- AddOns list only when the Options addon is off, one prefix for the other chat lines, key binding texts, help,
-- the login greeting and the cooldown consent prompt.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()

local w = C.NewWorld(root, flavor, "Tester-Realm")
C.Login(w, {})
local env, core = w.env, w.core
local commands, exports = core.SlashCommands, core.PublicGlobals
local now = 1000
env.GetTime = function() return now end

local function Has(text, part) return text:find(part, 1, true) ~= nil end

-- Everything one command prints, as one string.
local function Run(line)
    local first = #w.prints + 1
    commands.Dispatch(line)
    return table.concat(w.prints, "\n", first, #w.prints)
end

local function Profiles() return env.MSUF_GlobalDB.profiles end

-- /msuf profile <new name> saves and loads the copy; a taken name saves nothing and says how to load it.
local first = assert(env.MSUF_ActiveProfile)
local saved = Run("profile Second")
assert(Has(saved, ("Copied '%s' to 'Second'."):format(first)), "new name did not say it was saved: " .. saved)
assert(Profiles().Second and env.MSUF_ActiveProfile == "Second", "new name was not saved and loaded")
local taken = Run("profile " .. first)
assert(Has(taken, ("Profile '%s' already exists, so nothing was saved. Type /msuf load %s to load it."):format(first, first)),
    "taken name did not say nothing was saved: " .. taken)
assert(env.MSUF_ActiveProfile == "Second", "taken name switched profile")
Run("load " .. first)

-- Each ask says what is lost and how to confirm; nothing changes before the confirm or after the ask expired.
local asked = Run("delete Second")
assert(Has(asked, "Profile 'Second' will be deleted for good. Type /msuf delete Second within 30 seconds to confirm."),
    "delete did not ask: " .. asked)
now = now + 31
assert(Has(Run("delete Second"), "will be deleted for good"), "expired delete did not ask again")
assert(Profiles().Second, "expired delete removed the profile")
Run("delete Second")
assert(Profiles().Second == nil, "confirmed delete kept the profile")

env.MSUF_DB.player.offsetX = 777
asked = Run("reset")
assert(Has(asked, "Pet target is turned off. Other frames keep their on/off settings."), "reset lost the pet target exception")
assert(Has(asked, "Type /msuf reset confirm within 30 seconds to confirm."), "reset did not ask: " .. asked)
now = now + 31
assert(Has(Run("reset confirm"), "Type /msuf reset confirm"), "expired reset did not ask again")
assert(env.MSUF_DB.player.offsetX == 777, "reset ran before its confirm")
assert(Has(Run("reset confirm"), "Frame positions, sizes, anchors and text displays have been reset."), "confirmed reset was silent")
assert(env.MSUF_DB.player.offsetX ~= 777, "confirmed reset kept the position")

-- A confirm belongs to the profile that was active at the ask: after a profile switch it asks again.
Run("profile Second")
env.MSUF_DB.player.offsetX = 777
Run("load " .. first)
Run("reset")
Run("load Second")
assert(Has(Run("reset confirm"), "Type /msuf reset confirm") and env.MSUF_DB.player.offsetX == 777,
    "a confirm asked for another profile reset this one")
Run("reset confirm")
assert(env.MSUF_DB.player.offsetX ~= 777, "the second confirm did not reset the profile")
Run("load " .. first)
Run("delete Second")
Run("delete Second")

-- The reset puts a frame where a new profile has it at every screen height, also twice in a row and for a frame
-- that hung on another one.
local screenHeight = env.UIParent.GetHeight
for _, height in ipairs({ 1080, 768 }) do
    env.UIParent.GetHeight = function() return height end
    env.MSUF_DB.player.anchorFrameName, env.MSUF_DB.player.screenPositionHeight = "OtherFrame", 1440
    local factory = exports.MSUF_CreateFactoryDefaultProfile()
    for round = 1, 2 do
        Run("reset")
        Run("reset confirm")
        core.UF.Config.Refresh()
        for _, unit in ipairs({ "player", "target", "focus", "pet", "targettarget" }) do
            local want, got = factory[unit], env.MSUF_DB[unit]
            -- A place beside another frame does not follow the screen height.
            local beside = want.anchorToUnitframe == "player" or want.anchorToUnitframe == "target"
            local factor = not beside and want.screenPositionMode == "relativeHeight" and height / want.screenPositionHeight or 1
            assert(math.abs(got.offsetX - want.offsetX * factor) < 0.01 and math.abs(got.offsetY - want.offsetY * factor) < 0.01,
                ("reset %d put %s at %s/%s on a screen of height %d"):format(round, unit, got.offsetX, got.offsetY, height))
            for _, key in ipairs({ "anchorFrameName", "anchorToUnitframe", "point", "relativePoint" }) do
                assert(got[key] == want[key], ("reset %d left %s's %s at %s, not %s"):format(round, unit, key, tostring(got[key]), tostring(want[key])))
            end
        end
    end
end
-- So does "Revert this setting" in the menu's list "Changed from factory defaults", which names no frame nobody moved,
-- however often the screen changed. The party block has not been laid out since and still counts in the first height.
local bench = core.ProfileWorkbench
local function Listed(name)
    for _, change in ipairs(assert(bench.Changes())) do
        if table.concat(change.path, ".") == name then return change end
    end
end
for _, height in ipairs({ 1200, 900, 1067 }) do
    env.UIParent.GetHeight = function() return height end
    core.UF.Config.Refresh()
end
for _, name in ipairs({ "target.offsetX", "target.offsetY", "target.screenPositionHeight", "gf_party.offsetX", "gf_party.offsetY" }) do
    local change = Listed(name)
    assert(not change, ("nobody changed %s, but it is listed with %s now and %s from the factory"):format(name,
        tostring(change and change.effective), tostring(change and change.default)))
end
if flavor == "Forever" then
    local party, getHeight, isSecret = env.MSUF_DB.gf_party, env.UIParent.GetHeight, core.Util.IsSecret
    local saved = party.screenPositionHeight
    party.screenPositionHeight = "unknown"
    assert(bench.Changes() and bench.InspectSetting("gf_party.offsetX"))
    local restricted = setmetatable({}, { __div = function() error("restricted height") end })
    env.UIParent.GetHeight = function() return restricted end
    core.Util.IsSecret = function(value) return value == restricted or (isSecret and isSecret(value)) or false end
    party.screenPositionHeight = nil
    assert(bench.Changes() and bench.InspectSetting("gf_party.offsetX"))
    party.screenPositionHeight, env.UIParent.GetHeight, core.Util.IsSecret = saved, getHeight, isSecret
end
local fresh = env.MSUF_DB.target.offsetX
env.MSUF_DB.target.offsetX = fresh + 133
assert(bench.Revert(assert(Listed("target.offsetX"), "a moved frame is not listed")))
core.UF.Config.Refresh()
assert(math.abs(env.MSUF_DB.target.offsetX - fresh) < 0.01, ("Revert this setting put Target at %g, a new profile has it at %g")
    :format(env.MSUF_DB.target.offsetX, fresh))
env.UIParent.GetHeight = screenHeight

env.MSUF_DB.general.showWelcomeMessage = false
asked = Run("default")
assert(Has(asked, ("This resets every setting in profile '%s', not just positions."):format(first)), "default did not ask: " .. asked)
now = now + 31
Run("default confirm")
assert(env.MSUF_DB.general.showWelcomeMessage == false, "default ran after its ask expired")
Run("default confirm")
assert(env.MSUF_DB.general.showWelcomeMessage ~= false, "confirmed default kept the setting")

asked = Run("recovery purge all")
assert(Has(asked, "This deletes every profile backup for good. Type /msuf recovery purge all confirm within 30 seconds"),
    "recovery purge did not ask: " .. asked)

-- The one combat sentence for every write command and for the menu.
local COMBAT = "|cffffd700MSUF:|r Not available in combat."
env.InCombatLockdown = function() return true end
for _, line in ipairs({ "absorb", "profile Third", "load " .. first, "delete " .. first, "reset", "reset confirm",
    "default", "default confirm", "restorebackup" }) do
    local said = Run(line)
    assert(said == COMBAT, "/msuf " .. line .. " in combat said: " .. said)
end
Run("fullreset")
assert(Run("fullreset confirm") == COMBAT and type(env.MSUF_GlobalDB) == "table", "full reset ran in combat")
local before = #w.prints
exports.MSUF_ShowConfigCombatLockMessage()
assert(w.prints[before + 1] == COMBAT, "menu combat lock said: " .. tostring(w.prints[before + 1]))
env.InCombatLockdown = function() return false end

-- The warning belongs to one saved profile, including imports that keep its table.
do
    local function Warn()
        local target = assert(Profiles().Second)
        assert(Has(Run("delete second"), "Type /msuf delete Second within 30 seconds") and Profiles().Second == target,
            "a stale delete confirmation removed the replacement")
        return target
    end
    local function Confirm()
        Run("delete Second")
        assert(not Profiles().Second and env.MSUF_ActiveProfile == first, "repeat did not delete the same profile")
    end

    assert(exports.MSUF_CopyProfile(first, "Second"))
    env.InCombatLockdown = function() return true end
    assert(Run("delete Second") == COMBAT)
    env.InCombatLockdown = function() return false end
    local old = Warn()
    assert(exports.MSUF_DeleteProfiles({ "Second" }) == 1)
    Run("profile Second")
    env.MSUF_DB.player.width = 317
    local text = assert(exports.MSUF_ExportSelectionToString("all"))
    Run("load " .. first)
    now = now + 9
    assert(Profiles().Second ~= old and Warn().player.width == 317)
    assert(exports.MSUF_ResetProfile("Second"))
    local stored = Warn()
    local active = core.ProfileRuntime.Identity()
    assert(exports.MSUF_ImportExternal(text, "Second"))
    assert(core.ProfileRuntime.IsCurrentIdentity(active) and Warn() == stored and stored.player.width == 317)
    assert(not exports.MSUF_ImportExternal("", "Second"))
    Run("profile Third")
    assert(exports.MSUF_ImportExternal(text, "Third"))
    Run("load " .. first)
    assert(not core.ProfileRuntime.IsCurrentIdentity(active))
    env.InCombatLockdown = function() return true end
    assert(Run("delete Second") == COMBAT and Profiles().Second == stored)
    env.InCombatLockdown = function() return false end
    Confirm()
    assert(exports.MSUF_DeleteProfiles({ "Third" }) == 1)

    Run("profile Second")
    old = Warn()
    Run("default")
    Run("default confirm")
    assert(env.MSUF_DB ~= old and Warn() == env.MSUF_DB)
    active = core.ProfileRuntime.Identity()
    Run("load " .. first)
    Run("load Second")
    assert(not core.ProfileRuntime.IsCurrentIdentity(active) and Warn() == active.db)
    active = core.ProfileRuntime.Identity()
    assert(exports.MSUF_ImportFromString(text))
    assert(not core.ProfileRuntime.IsCurrentIdentity(active) and Warn() == active.db)
    env.MSUF_DB.player.width = 321
    assert(exports.MSUF_ImportExternal(text, "Second"))
    assert(Warn() == active.db and active.db.player.width == 317)
    active = core.ProfileRuntime.Identity()
    local snapshot = assert(bench.Snapshot())
    snapshot.core.player.width = 323
    assert(bench.ApplySnapshot(snapshot, "Restore test profile"))
    assert(core.ProfileRuntime.IsCurrentIdentity(active) and Warn().player.width == 323)
    Confirm()

    -- Quarantine keeps the rejected saved profile separate from its active working copy.
    stored = core.Util.DeepCopy(env.MSUF_DB)
    assert(core.DefaultsSchema.Persist({ profiles = { Second = stored } }) and stored._msufSparseDefaultsV3)
    stored._msufSparseDefaultsV3 = "invalid"
    Profiles().Second = stored
    assert(exports.MSUF_SwitchProfile("Second"))
    active = core.ProfileRuntime.Identity()
    assert(active.db ~= stored and core.DefaultsSchema.IsQuarantinedProfile(stored) and core.DefaultsSchema.IsQuarantinedProfile(active.db))
    assert(Warn() == stored and core.ProfileRuntime.IsCurrentIdentity(active))
    Confirm()
end

-- The other chat lines share the prefix and its tones: the taint report refuses in combat with the combat
-- sentence, a scale change is an info line, the pin key's feedback is a warn line where no error frame shows it.
w:EnterCombat()
assert(Run("taint") == COMBAT, "/msuf taint in combat did not give the combat sentence")
w:LeaveCombat()
before = #w.prints
exports.MSUF_SetGlobalUiScale(0.75)
assert(w.prints[before + 1] == "|cff00b7ebMSUF:|r Global UI scale set to 0.7500", "scale line: " .. tostring(w.prints[before + 1]))
local errorFrame = env.UIErrorsFrame
env.UIErrorsFrame = nil
before = #w.prints
core.GF.ToggleHoveredPriorityFrame()
assert(w.prints[before + 1] == "|cffffd700MSUF:|r Join a party or raid before selecting a Priority Frame.",
    "pin key feedback: " .. tostring(w.prints[before + 1]))
env.UIErrorsFrame = errorFrame

-- /msuf inputdebug lists the frames that take keyboard input. The client's walk over all frames also returns Blizzard's
-- forbidden ones, where every method except IsForbidden raises for an addon.
do
    local function Frame(name, forbidden)
        local function Read(value)
            return function()
                if forbidden then error("Attempt to access forbidden object from code tainted by an AddOn", 2) end
                return value
            end
        end
        return { IsForbidden = function() return forbidden == true end, GetName = Read(name), IsKeyboardEnabled = Read(true),
            IsShown = Read(true), GetPropagateKeyboardInput = Read(false), GetFrameStrata = Read("DIALOG"), GetFrameLevel = Read(10) }
    end
    local blizzard, addon = Frame("FramePositionDelegate", true), Frame("SomeAddonDialog")
    local restricted, marker = Frame("Restricted", true), {}
    local isSecret = core.Util.IsSecret
    core.Util.IsSecret = function(v) return v == marker or isSecret(v) end
    restricted.IsForbidden = function() return marker end
    local inaccessible = Frame("Inaccessible", true)
    inaccessible.IsForbidden = function() return false end
    inaccessible.CanBeAccessedInContext = function() return false end
    local enumerate = env.EnumerateFrames
    env.EnumerateFrames = function(previous)
        if previous == nil then return blizzard end
        if previous == blizzard then return restricted end
        if previous == restricted then return inaccessible end
        return previous == inaccessible and addon or nil
    end
    local ok, said = pcall(Run, "inputdebug")
    core.Util.IsSecret = isSecret
    env.EnumerateFrames = enumerate
    assert(ok and Has(said, "01 SomeAddonDialog shown=true propagate=false strata=DIALOG level=10"),
        "/msuf inputdebug did not list the frame that takes the keys: " .. tostring(said))
end

-- The menu-load line: the AddOns-list advice only when the Options addon really is off.
local function LoadLine()
    before = #w.prints
    exports.MSUF_EnsureOptionsLoaded("ux12 test")
    return table.concat(w.prints, "\n", before + 1, #w.prints)
end
local off = LoadLine()
assert(off == "|cffff4040MSUF:|r The MSUF menu is turned off. Turn on \"Midnight Simple Unit Frames - Options\" in the AddOns"
    .. " list, then type /reload.", "disabled Options said: " .. off)
local loadable = env.C_AddOns.IsAddOnLoadable
env.C_AddOns.IsAddOnLoadable = function() return true end
local broken = LoadLine()
assert(broken == "|cffff4040MSUF:|r The MSUF menu could not be loaded. Type /reload; if it happens again, please report it.",
    "enabled Options said: " .. broken)
env.C_AddOns.IsAddOnLoadable = loadable

-- Key bindings: one category that names MSUF, "Open" for a window, "Toggle" for a switch.
assert(env.BINDING_HEADER_MSUF_HEADER == "Midnight Simple Unit Frames (MSUF)", "binding header")
assert(env.BINDING_NAME_MSUF_TOGGLE_OPTIONS == "Open MSUF", "options binding")
assert(env.BINDING_NAME_MSUF_TOGGLE_EDITMODE == "Toggle Edit Mode", "Edit Mode binding")
assert(env.BINDING_NAME_MSUF_PRIORITY_TOGGLE == "Toggle pin on hovered group member", "pin binding")
local file = assert(io.open(root .. "/MidnightSimpleUnitFrames/Bindings.xml", "rb"))
local xml = file:read("*a")
file:close()
local categories = 0
for category in xml:gmatch('category="([^"]*)"') do
    categories = categories + 1
    assert(category == "BINDING_HEADER_MSUF_HEADER", "binding category is not the header global: " .. category)
end
assert(categories > 0, "Bindings.xml has no category")

-- Help: developer commands only under "Developer" with help all, and the Suite pointer while the Suite is loaded.
local help = Run("help")
assert(Has(help, "Type /msuf help all to also list the developer commands.") and not Has(help, "/msufold"), "help: " .. help)
local all = Run("help all")
assert(Has(all, "Developer|r") and Has(all, "/msufold"), "help all has no Developer group with /msufold")
env.MSUFSuite = {}
assert(Has(Run("help"), "For the MSUF Suite commands, type /msuite help."), "help has no Suite pointer")
env.MSUFSuite = nil

-- The title, greeting and menu hint each get their own line.
local lines = {}
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) lines[#lines + 1] = text end }
exports.MSUF_ShowWelcomeMessage()
assert(#lines == 3 and Has(lines[1], "Midnight") and Has(lines[2], "Check out the website ") and Has(lines[2], "https://msuf.dev")
    and Has(lines[3], "to open the menu."), "incomplete welcome")
env.MSUF_DB.general.showWelcomeMessage = false
assert(not exports.MSUF_ShowWelcomeMessage(false) and #lines == 3, "welcome ignored its toggle")
core.Client.GameVersion = nil
exports.MSUF_ShowWelcomeMessage()
assert(#lines == 6 and not Has(lines[5], "Patch") and Has(lines[5], "Check out the website ")
    and Has(lines[5], "https://msuf.dev"), "missing version changed the website greeting")

core.FirstLoad6:GetState().moveHint = true
exports.MSUF_ShowWelcomeMessage()
exports.MSUF_ShowWelcomeMessage()
assert(#lines == 12 and Has(lines[9], "Move & resize") and Has(lines[12], "to open the menu."), "setup hint not shown once")

-- A cooldown layout addon asks once: the choice and the answer in one prompt, and Attach attaches.
if core.Client.Family == "Mainline" then
    local prompts, isLoaded = {}, env.C_AddOns.IsAddOnLoaded
    exports.MSUF_UI.ShowPrompt = function(name, spec) prompts[#prompts + 1] = { name = name, spec = spec } end
    env.C_AddOns.IsAddOnLoaded = function(addon)
        if addon == "CooldownManagerCentered" then return true, true end
        return isLoaded(addon)
    end
    w:FireEvent("ADDON_LOADED", "CooldownManagerCentered")
    local prompt = prompts[1]
    assert(#prompts == 1 and prompt.name == "MSUF_COOLDOWN_ANCHOR_CONSENT", "cooldown layout addon did not ask once")
    local choices = prompt.spec.choices
    assert(Has(prompt.spec.text, "CDMC arranges your Essential cooldowns.") and prompt.spec.accept == "Attach"
        and #choices == 3, "consent prompt lacks its question, choices or Attach")
    assert(Has(prompt.spec.text, "row of icons for your main abilities") and Has(prompt.spec.text, "move with")
        and Has(prompt.spec.text, "Cancel keeps") and Has(prompt.spec.text, "Edit Mode"),
        "explain the bar, what follows it and how to defer when no icons are visible")
    assert(choices[1].label == "Above" and choices[2].label == "Centered on" and choices[3].label == "Below",
        "consent choices name CDM although the cooldown layout addon is CDMC")
    prompt.spec.onAccept()
    assert(#prompts == 1 and env.MSUF_DB.general.anchorToCooldown == true, "Attach asked again instead of attaching")
    env.C_AddOns.IsAddOnLoaded = isLoaded
end

-- Last, as it removes the saved data: the full reset after its confirm.
asked = Run("fullreset")
assert(Has(asked, "This deletes every MSUF profile and setting on this account."), "full reset did not ask: " .. asked)
assert(type(env.MSUF_GlobalDB) == "table", "full reset ran before its confirm")
assert(Has(Run("fullreset confirm"), "Reset done. Type /reload to finish."), "confirmed full reset was silent")
assert(env.MSUF_GlobalDB == nil, "confirmed full reset kept the saved data")
-- The menu and the Suite ask for the first setup's state before the /reload.
assert(core.FirstLoad6:GetState() and core.FirstLoad6:GetInstallKind(), "no first setup state until the reload")
assert(env.MSUF_GlobalDB == nil, "the deleted profiles came back before the reload")
print("PASS ux12_outside_commands_smoke " .. flavor)
