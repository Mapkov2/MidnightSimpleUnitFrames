-- Real Core and Options graphs. The client isolates event subscribers and reports a raised error before continuing.
local root, flavor, only = assert(arg[1]), assert(arg[2]), arg[3]
local World = dofile(root .. "/tools/tests/client_world.lua")
local Menu = dofile(root .. "/tools/tests/menu_core_world.lua")
local Emulator = dofile(root .. "/tools/tests/encoding_util_emulator.lua")
local addon, options = "MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Options"

local function Boot()
    local w = World.New(root, flavor)
    local env = w.env
    Menu.ApplyCoreTocMetadata(w)
    Menu.InstallNativeUnitInputs(w)
    env.MAX_BOSS_FRAMES = 5
    env.C_EncodingUtil = Emulator.New()
    env.Enum = setmetatable({ CompressionMethod = Emulator.CompressionMethod, CompressionLevel = Emulator.CompressionLevel },
        { __index = env.Enum })
    env.UnitName = function() return "Tester" end
    env.GetRealmName = function() return "Realm" end
    env.secureexecuterange = function(list, fn, ...)
        for key, value in next, list do
            local ok, err = pcall(fn, key, value, ...)
            if not ok then env.geterrorhandler()(err) end
        end
    end
    local game = w.client.isForever and "camelot" or w.client.gameType
    w:LoadGraph(addon, World.Graph(root, World.CoreTOC(w.client.tocSuffix), "enUS", game), w.core)
    local failure = w:FirstFailure()
    assert(not failure, failure and failure.message)
    return w, env, w.core, game
end

local function Binding(case)
    local w, env, core = Boot()
    local lifecycle = core.Lifecycle
    local selected = { _msufProfileSchema = core.ProfilePolicy.CurrentSchema,
        general = { unitFramesOff = true, groupFramesOff = true }, player = { width = 319 } }
    local other = { _msufProfileSchema = core.ProfilePolicy.CurrentSchema, player = { width = 287 } }
    local account = { profiles = { Default = other, Selected = selected },
        char = { ["Tester-Realm"] = { activeProfile = "Selected" } } }
    local legacy = { _msufProfileSchema = core.ProfilePolicy.CurrentSchema, player = { width = 237 } }
    local attempts = 0
    local visible = case ~= "late" and case ~= "missing"
    env.UnitName = function() if visible then return "Tester" end end
    if case == "surname" then
        env.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
        local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
        local hidden = secrets.New("string")
        env.issecretvalue = secrets.IsSecret
        env.UnitName = function() return "Tester", hidden end
        local stop = secrets.Watch(root .. "/" .. addon .. "/Locales/MSUF_Localization.lua", { strict = true })
        assert(core.GetCharacterProfileKey(true) == nil)
        assert(core.GetLegacyCharacterProfileKey(account.char, "Tester Main-Realm", hidden, "Realm") == nil)
        assert(core.GetLegacyCharacterProfileKey(account.char, "Tester Main-Realm", "Tester", hidden) == nil)
        local violations = stop()
        assert(#violations == 0, table.concat(violations, "\n"))
        env.UnitName = function() if visible then return "Tester", "Main" end end
        -- During the first legacy lookup the API can no longer be read.
        local adopt = core.ProfileBinding.AdoptLegacyCharacter
        core.ProfileBinding.AdoptLegacyCharacter = function(...)
            attempts = attempts + 1
            visible = attempts > 1
            local copied = adopt(...)
            visible = true
            return copied
        end
    end
    if case == "interrupted" or case == "refused" or case == "changed" then
        local init = core.PublicGlobals.MSUF_InitProfiles
        core.PublicGlobals.MSUF_InitProfiles = function(...)
            attempts = attempts + 1
            if case == "changed" then
                visible = false
                local ok, reason = init(...)
                visible = true
                return ok, reason
            end
            if case == "refused" then return false, "test binding refused" end
            init(...)
            error("test binding interrupted")
        end
    end
    w:LoadSavedVariables(addon, { MSUF_GlobalDB = account, MSUF_DB = legacy })
    core.SuiteLink.RegisterFactoryLayout(function() error("a saved profile received first-install layout") end, true)
    if not visible then
        assert(not lifecycle.Bound, "an absent character was marked bound")
        w.widgets:RunTimers(300)
        assert(not env.MSUF_ActiveProfile, "a timer bound a profile before identity was available")
        visible = case == "late"
    end
    env.IsLoggedIn = function() return true end
    w:FireEvent("PLAYER_LOGIN")
    w:FireEvent("PLAYER_ENTERING_WORLD", false, true)
    w.widgets:RunTimers(300)
    assert(not next(core.UF.frames), case .. " started disabled unit frames")
    assert(lifecycle.SystemOff("unitframes") and lifecycle.SystemOff("groupframes"), case .. " enabled a frame system")
    if case == "normal" or case == "late" or case == "changed" or case == "surname" then
        assert(lifecycle.Bound and lifecycle.Phase == "running")
        assert(env.MSUF_ActiveProfile == "Selected" and env.MSUF_DB == account.profiles.Selected)
        assert(env.MSUF_DB.player.width == 319 and account.profiles.Default.player.width == 287, "profile ownership crossed")
        if case == "surname" then
            assert(attempts == 1 and account.char["Tester Main-Realm"].activeProfile == "Selected")
        end
        assert(#w.reported == 0, w.reported[1])
    else
        assert(not lifecycle.Bound and lifecycle.Phase ~= "running", case .. " reached running")
        assert(attempts == (case == "missing" and 0 or 1), "failed profile initialization was repeated")
        assert(not env.MSUF_ActiveProfile and env.MSUF_DB ~= selected and env.MSUF_DB ~= legacy, "failed bind published a profile")
        local reason = case == "missing" and "character identity unavailable" or "test binding " .. case
        assert(#w.reported == 1 and w.reported[1]:find(reason, 1, true), table.concat(w.reported, "\n"))
        w:FireEvent("PLAYER_LOGOUT")
        assert(env.MSUF_DB == legacy and legacy.player.width == 237 and not legacy.gameplay, "failed login changed standalone settings")
    end
end

local function Fresh(case, saved)
    local w, env, core = Boot()
    local visible = case == "ordinary"
    local fits, opens = 0, 0
    env.UnitName = function() if visible then return "Tester" end end
    core.OpenOptionsFromLauncher = function() opens = opens + 1 end
    w:LoadSavedVariables(addon, saved or {})
    if case == "absent" then w:FireEvent("UPDATE_BINDINGS") end
    core.SuiteLink.RegisterFactoryLayout(function(profile)
        fits = fits + 1
        assert(profile == env.MSUF_DB, "fitting an unbound profile")
        return { player = { width = 307 } }
    end, true)
    visible = case ~= "absent"
    env.IsLoggedIn = function() return true end
    w:FireEvent("PLAYER_LOGIN")
    w:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    w:FireEvent("FIRST_FRAME_RENDERED")
    w.widgets:RunTimers(300)
    local state = core.FirstLoad6:GetState()
    if not visible then
        assert(not state.firstOpenAt and opens == 0 and fits == 0, "failed login consumed first setup")
        assert(#w.reported == 1 and w.reported[1]:find("character identity unavailable", 1, true))
        w:FireEvent("PLAYER_LOGOUT")
        Fresh("ordinary", { MSUF_GlobalDB = env.MSUF_GlobalDB, MSUF_DB = env.MSUF_DB })
    else
        assert(fits == 1 and env.MSUF_DB.player.width == 307, "fresh frame layout missing")
        assert(state.firstOpenAt and opens == 1, "first setup was not opened exactly once")
        -- Native AuraContainer is absent in client_world. Only fresh starts create frames here.
        for _, message in ipairs(w.reported) do
            assert(message == "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING", message)
        end
    end
end

local function UnboundRoot(case)
    local w, env, core = Boot()
    local existing = case == "existing-root" and {} or nil
    local reset = case == "full-reset" or case == "reset-read"
    local legacy = (reset or case == "legacy-only") and { _msufProfileSchema = core.ProfilePolicy.CurrentSchema,
        general = { unitFramesOff = true } } or nil
    env.UnitName = function() end
    w:LoadSavedVariables(addon, { MSUF_GlobalDB = existing, MSUF_DB = legacy })
    if case == "waiting-setting" then
        existing = env.MSUF_GlobalDB
        existing.global.customFlag = false
    elseif case == "legacy-only" then
        existing = env.MSUF_GlobalDB
    elseif case == "waiting-profile" then
        existing = env.MSUF_GlobalDB
        assert(core.PublicGlobals.MSUF_CreateProfile("Rescue"))
        existing.global.customFlag = false
    end
    w:FireEvent("PLAYER_LOGIN")
    assert(core.Lifecycle.Phase == "failed")
    if case == "replaced-root" then
        existing = { global = { changed = false } }
        env.MSUF_GlobalDB = existing
    elseif case == "created-profile" then
        env.UnitName = function() return "Tester" end
        assert(core.PublicGlobals.MSUF_CreateProfile("Rescue"))
        existing = env.MSUF_GlobalDB
        assert(existing.profiles.Rescue)
    elseif reset then
        assert(core.FirstLoad6.GetLegacyProfileDB() == legacy)
        core.PublicGlobals.MSUF_DoFullReset({ skipReload = true })
        assert(env.MSUF_GlobalDB == nil and env.MSUF_DB == nil)
        if case == "reset-read" then
            env.MSUF_GetDefaultProfileForNewCharacters()
            existing = assert(env.MSUF_GlobalDB)
        end
    end
    w:FireEvent("PLAYER_LOGOUT")
    assert(env.MSUF_GlobalDB == existing, "failed login removed an existing or replaced global table")
    if case == "created-profile" then assert(env.MSUF_GlobalDB.profiles.Rescue) end
    if case == "waiting-profile" then assert(existing.profiles.Rescue and existing.global.customFlag == false) end
    if case == "waiting-setting" then assert(existing.global.customFlag == false) end
    if reset then assert(env.MSUF_DB == nil, "logout undid a full reset") end
    if case == "legacy-only" then assert(env.MSUF_DB == legacy and legacy.general.unitFramesOff) end
end

local function Demand(case)
    local w, env, core, game = Boot()
    local calls, ready = 0, false
    local api = env.C_AddOns
    local loaded, load = api.IsAddOnLoaded, api.LoadAddOn
    api.IsAddOnLoaded = function(name)
        if name == options then return ready, ready end
        return loaded(name)
    end
    api.LoadAddOn = function(name)
        if name ~= options then return load(name) end
        calls = calls + 1
        if calls == 1 then
            if case == "throw" then error("test options interruption") end
            if case == "disabled" then return false, "DISABLED" end
            assert(not core.HostAPI.GetSetupPreview(), "recursive preview reached a partial load")
        end
        w:LoadGraph(options, World.Graph(root, World.OptionsTOC(w.client.tocSuffix), "enUS", game), w.options)
        local failure = w:FirstFailure()
        assert(not failure, failure and failure.message)
        ready = true
        w:FireEvent("ADDON_LOADED", options)
        return true
    end
    local preview = core.HostAPI.GetSetupPreview
    local ok, result = pcall(preview)
    assert(not core.OptionsLoading.inProgress, "a failed preview left the Options loader busy")
    assert(ok, result)
    if case ~= "nested" then
        assert(not result and calls == 1 and not core.OptionsLODReady)
        result = preview()
    end
    assert(type(result) == "table" and core.OptionsLODReady and preview() == result)
    assert(calls == (case == "nested" and 1 or 2), "unexpected number of loads")
    if case == "throw" then
        assert(#w.reported == 1 and w.reported[1]:find("test options interruption", 1, true), "original exception lost")
    else
        assert(#w.reported == 0, w.reported[1])
    end
end

local function VersionCheck(saved)
    local w, env, core = Boot()
    local selected = { _msufProfileSchema = core.ProfilePolicy.CurrentSchema,
        general = { unitFramesOff = true, groupFramesOff = true, versionCheckEnabled = saved } }
    local account = { profiles = { Default = selected },
        char = { ["Tester-Realm"] = { activeProfile = "Default" } } }
    w:LoadSavedVariables(addon, { MSUF_GlobalDB = account })
    env.IsLoggedIn = function() return true end
    w:FireEvent("PLAYER_LOGIN")
    w:FireEvent("PLAYER_ENTERING_WORLD", true, false)
    w.widgets:RunTimers(300)
    assert(env.MSUF_DB == selected and core.Lifecycle.Phase == "running")

    local function Check(expected, stage)
        local event = core.MSUF_EventBus.handlers.CHAT_MSG_ADDON
        local listening = event and event.index.MSUF_VersionCheck_CMA
        assert((not not listening) == expected, stage .. ": version listener")
        assert(core.VersionCheck.IsActive() == expected, stage .. ": version activity")
        assert(#w.reported == 0, w.reported[1])
    end
    local function Toggle(value, stage)
        env.MSUF_DB.general.versionCheckEnabled = value
        core.MSUF_ApplyModules()
        Check(value, stage)
    end
    Check(saved ~= false, "login")
    Toggle(false, "first OFF")
    Toggle(true, "back ON")
    Toggle(false, "second OFF")
end

-- A native aura button seals its dispel regions when the frame is built at login: they need the shape of the variant
-- that is active then, not the one of the base profile.
local function VariantShape()
    local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
    local chunks = {}
    local function Login(bars, target, context, patch)
        local sealed = {}
        local h = Harness.New(root, flavor, { compiledChunks = chunks, beforeBoot = function(h)
            local w, env, M = h.world, h.env, h.widgets.Methods
            Menu.ApplyCoreTocMetadata(w)
            Menu.InstallNativeUnitInputs(w)
            env.MAX_BOSS_FRAMES, env.TotemFrame = 5, false
            env.INVSLOT_MAINHAND, env.INVSLOT_OFFHAND = 16, 17
            env.UnitClass = function() return "Druid", "DRUID", 11 end
            env.UnitCanAssist = function() return true end
            env.IsInInstance = function() return false, "none" end
            env.C_AddOns.IsAddOnLoaded = function() return true end
            h:SetRoster({ "player", "party1" })
            local function Noop() end
            for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
                "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "SetAuraSlotFilterString",
                "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint",
                "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize", "SetCancelAuraButtons", "UpdateAllAuras",
                "SetIcon", "ClearIcon", "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar",
                "SetDurationText", "ClearDurationText", "SetApplicationCount", "ClearApplicationCount", "SetDispelTypeText",
                "ClearDispelTypeText", "ClearDispelTypeTextures" }) do
                M[name] = Noop
            end
            function M:SetEnabled(enabled) self.nativeEnabled = enabled end
            function M:IsEnabled() return self.nativeEnabled ~= false end
            function M:SetUnit(unit) self.nativeUnit = unit end
            function M:GetUnit() return self.nativeUnit end
            function M:GetOnUpdateMode() return 1 end
            -- Blizzard_CustomAuraContainer: AddAuraSlot builds the button at once and its regions are final afterwards.
            function M:AddAuraSlot(_, _, slot) slot.initializeFrame(env.CreateFrame("Button", nil, self)) end
            function M:AddDispelTypeTexture(region)
                local sensor, owner = region:GetParent()._msufA3DispelSensor, self
                while owner and not owner.MSUFUnitKey do owner = owner:GetParent() end
                if owner and (sensor == "border" or sensor == "overlay") then
                    sealed[(owner._msufIsGroupFrame and "group " or owner.MSUFUnitKey .. " ") .. sensor] =
                        #region.masks > 0 and "masked" or tostring(region.texture):find("rounded", 1, true) and "rounded" or "square"
                end
            end
            local boot, loadGraph = w.Boot, w.LoadGraph
            function w:LoadGraph(name, ...) if name ~= options then return loadGraph(self, name, ...) end end
            function w:Boot()
                local result = boot(self)
                target.unitDispelOverlayEnabled = true
                local profile = { _msufProfileSchema = self.core.ProfilePolicy.CurrentSchema, bars = bars, target = target,
                    general = { unitDispelOwnershipVersion = 1 }, gf_party = { enabled = true },
                    profileVariants = patch and { version = 1, entries = {
                        { name = "Shape", enabled = true, conditions = { context = context }, patch = patch } } } or nil }
                rawset(env, "MSUF_GlobalDB", { profiles = { Default = profile },
                    char = { [self.core.GetCharacterProfileKey(true)] = { activeProfile = "Default" } } })
                return result
            end
        end })
        local early = h.core.Public.RoundedUF_PrepareDispelOverlay ~= nil
        h:RunTimers()
        h:Event("PLAYER_ENTERING_WORLD", false, true)
        h:Event("GROUP_ROSTER_UPDATE")
        h:RunTimers()
        h:RunDeferred()
        return sealed, early, h
    end
    local function Check(want, hooked, label, ...)
        local sealed, early, h = Login(...)
        for key, shape in pairs(want) do
            assert(sealed[key] == shape, ("%s, %s: the %s is %s, not %s"):format(flavor, label, key, tostring(sealed[key]), shape))
        end
        assert(early == hooked and (h.core.__msufRoundedUF_Hooked == true) == hooked,
            flavor .. ", " .. label .. ": the shape callbacks do not match the active settings")
    end
    local function Round(value) return { { path = { "bars", "roundedFramesEnabled" }, value = value } } end
    local round = { ["group border"] = "rounded", ["target border"] = "rounded", ["target overlay"] = "masked" }
    local square = { ["group border"] = "square", ["target border"] = "square", ["target overlay"] = "square" }
    local split = { ["target border"] = "square", ["target overlay"] = "masked" }
    Check(round, true, "rounded in the profile", { roundedFramesEnabled = true }, {})
    Check(split, true, "split health in the profile", {}, { healthTenths = "split" })
    Check(round, true, "rounded by the variant", {}, {}, "world", Round(true))
    Check(split, true, "split health by the variant", {}, {}, "world", { { path = { "target", "healthTenths" }, value = "split" } })
    Check(square, false, "a variant for raids only", {}, {}, "raid", Round(true))
    Check(square, false, "square by the variant", { roundedFramesEnabled = true }, {}, "world", Round(false))
end

local count = 0
if (flavor == "Mainline" or flavor == "Forever") and (not only or only == "shape") then
    VariantShape()
    count = count + 1
end
if not only or only == "version" then
    VersionCheck()
    VersionCheck(false)
    count = count + 1
end
for _, case in ipairs({ "normal", "late", "changed", "missing", "refused", "interrupted", "throw", "disabled", "nested" }) do
    if not only or only == case then
        if case == "throw" or case == "disabled" or case == "nested" then Demand(case) else Binding(case) end
        count = count + 1
    end
end
if flavor == "Forever" and (not only or only == "surname") then
    Binding("surname")
    count = count + 1
end
for _, case in ipairs({ "ordinary", "delayed", "absent" }) do
    if not only or only == case then
        Fresh(case)
        count = count + 1
    end
end
for _, case in ipairs({ "existing-root", "replaced-root", "created-profile", "waiting-profile", "waiting-setting",
        "legacy-only", "full-reset", "reset-read" }) do
    if not only or only == case then
        UnboundRoot(case)
        count = count + 1
    end
end
assert(count > 0)
print("PASS startup_failure_recovery " .. flavor .. " " .. count .. " cases")
