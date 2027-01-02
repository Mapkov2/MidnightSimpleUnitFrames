-- MSUF's link to the optional MSUF Suite: every call MSUF makes into the
-- Suite goes through MSUF.SuiteLink. A Suite with its documented API
-- (MSUFSuite.API, version 1 or newer) answers through that table; an older
-- Suite is reached by the paths into its namespace MSUF used before, kept
-- here unchanged. Without the Suite every function answers "absent" (nil,
-- false or the documented default) and changes nothing.
--
-- The Suite loads after MSUF (it depends on it), so nothing is resolved
-- while this file loads. Once found, the API table is kept; until then each
-- call looks again (one table read). Every caller is cold: menus, profile
-- switches, font applies, setup and the cooldown anchor retries.
local _, MSUF = ...
local rawget, type = rawget, type

local SUITE_API_VERSION = 1
local Link = {}
MSUF.SuiteLink = Link

local api

local function Suite()
    local suite = rawget(_G, "MSUFSuite")
    if type(suite) == "table" then return suite end
    return nil
end

-- The Suite's API table when it is version 1 or newer, else nil.
local function API()
    if api then return api end
    local suite = Suite()
    local candidate = suite and suite.API
    if type(candidate) == "table" and type(candidate.version) == "number"
        and candidate.version >= SUITE_API_VERSION then
        api = candidate
    end
    return api
end

local function OptionalFunction(value)
    if type(value) == "function" then return value end
    return nil
end

-- The function at suite[owner][name] of an older Suite, else nil.
local function LegacyFunction(owner, name)
    local suite = Suite()
    local holder = suite and suite[owner]
    return OptionalFunction(type(holder) == "table" and holder[name])
end

------------------------------------------------------------------ dashboard
function Link.IsLoaded()
    return Suite() ~= nil
end

-- Suite usually loads after Core has bound the first profile. On later logins it
-- only supplies the fitter for profiles created explicitly in this session.
function Link.RegisterFactoryLayout(fit, first)
    Link.FitNewProfile = fit
    if first and MSUF.FirstLoad6:GetDetection().hadSavedState == false then
        if MSUF.Lifecycle and MSUF.Lifecycle.Phase == "waiting_for_identity" then
            MSUF.Lifecycle.FitFirstProfile = MSUF.DefaultsSchema.FitNewProfile
        else
            MSUF.DefaultsSchema.FitNewProfile(MSUF_DB)
        end
    end
end

function Link.CanStageFactoryReset()
    return API() ~= nil or LegacyFunction("Database", "StageFactoryReset") ~= nil
end

-- -> ok, reason; false when the Suite cannot stage a reset.
function Link.StageFactoryReset()
    local current = API()
    if current then return current.StageFactoryReset() end
    local stage = LegacyFunction("Database", "StageFactoryReset")
    if stage then return stage() end
    return false
end

function Link.GetOverview()
    local current = API()
    local getOverview = OptionalFunction(current and current.GetOverview)
    if not getOverview then
        local suite = Suite()
        getOverview = OptionalFunction(suite and suite.GetOverview)
    end
    if getOverview then return getOverview() end
    return nil
end

function Link.GetChangelog()
    local current = API()
    if current and current.GetChangelog then return current.GetChangelog() end
    local suite = Suite()
    return suite and suite.Changelog or nil
end

------------------------------------------------------------------ setup
function Link.CanOpenInstaller()
    return API() ~= nil or LegacyFunction("Installer", "Open") ~= nil
end

function Link.CanContinueSetup()
    local current = API()
    return current ~= nil and type(current.OpenAfterUnitFrameSetup) == "function"
end

-- A v1 installer may predate staging and assume the frames are already live.
function Link.CanPreviewSetup()
    local current = API()
    return OptionalFunction(current and current.PreviewSetup) ~= nil
end

-- presetKey: the key of the picked SetupFramePresets() entry, nil when none
-- was picked. A Suite without the argument ignores it.
function Link.ContinueSetup(onBack, presetKey)
    local current = API()
    if current and current.OpenAfterUnitFrameSetup then return current.OpenAfterUnitFrameSetup(onBack, presetKey) end
    return false
end

function Link.SetupFramePresets(options)
    local current = API()
    if not current then return end
    if type(options) == "table" then
        if options.keysOnly and current.GetSetupFramePresetKeys then
            return current.GetSetupFramePresetKeys()
        end
        if type(options.key) == "string" and current.GetSetupFramePreset then
            local preset = current.GetSetupFramePreset(options.key)
            return preset and { preset } or {}
        end
    end
    if current.GetSetupFramePresets then return current.GetSetupFramePresets() end
end

-- -> whatever the installer answers (true when its window opened), nil
-- without one. presetKey as for ContinueSetup; the legacy entry point takes
-- no preset.
function Link.OpenInstaller(presetKey, preview)
    local current = API()
    if preview then
        local open = OptionalFunction(current and current.PreviewSetup)
        if not open then return false end
        -- Build the same private profile as CreateProfile, including the
        -- current factory overrides, only when this source is selected.
        preview.factory = MSUF.ProfileImportReview.Factory
        return open(presetKey, preview)
    end
    if current then return current.OpenInstaller(presetKey) end
    local open = LegacyFunction("Installer", "Open")
    if open then return open() end
    return nil
end

function Link.MaybeShowInstaller()
    local current = API()
    if current then return current.MaybeShowInstaller() end
    local maybeShow = LegacyFunction("Installer", "MaybeShow")
    if maybeShow then maybeShow() end
    return nil
end

-- Truthy while the Suite's setup is pending or open.
function Link.InstallerBusy()
    local current = API()
    if current then return current.IsInstallerPending() or current.IsInstallerOpen() end
    local suite = Suite()
    local installer = suite and suite.Installer
    if not installer then return nil end
    return (installer.IsFirstRunPending and installer.IsFirstRunPending())
        or (installer.IsOpen and installer.IsOpen())
end

------------------------------------------------------------------ MSUF state
-- -> whether the Suite allows the lifecycle step; true without a Suite.
function Link.NotifyProfileLifecycle(kind, source, target, framesOnly)
    local current = API()
    if current then return current.OnMSUFProfileLifecycle(kind, source, target, framesOnly) end
    local suite = Suite()
    if suite and type(suite.OnMSUFProfileLifecycle) == "function" then
        return suite.OnMSUFProfileLifecycle(kind, source, target, framesOnly)
    end
    return true
end

function Link.NotifyProfileChanged(name, reason)
    local current = API()
    local notify = current and current.OnMSUFProfileChanged
    if not current then
        local suite = Suite()
        notify = suite and OptionalFunction(suite.OnMSUFProfileChanged)
    end
    if not notify then return end
    local ok, refusal = notify(name, reason)
    if ok == false and not refusal and reason == "PROFILE_SWITCH" then
        -- Older v1 callbacks dropped the reason. Only a participating store
        -- still on another profile proves a refusal.
        local suite = Suite()
        local db = suite and suite.Database
        if db and suite.RootDB and db.IsProfileName and db.IsProfileName(name) and db.GetActiveProfileName then
            if suite.suppressProfileSync then return false, nil, db.GetActiveProfileName end
            if db.GetActiveProfileName() ~= name then return false, "Profile provider failed." end
        end
    end
    return ok, refusal
end

function Link.HasNameplateFonts()
    local current = API()
    local hasFonts = OptionalFunction(current and current.HasNameplateFonts)
    return hasFonts ~= nil and hasFonts() == true
end
function Link.ApplyFonts(force)
    local current = API()
    local apply = OptionalFunction(current and current.ApplyFontsFromMSUF)
        or OptionalFunction(rawget(_G, "MSUFSuite_ApplyFontsFromMSUF"))
    if apply then apply(force) end
end

function Link.ApplyNameplateHighlights()
    local current = API()
    local apply = OptionalFunction(current and current.ApplyNameplateHighlightsFromMSUF)
    if apply then apply() end
end

------------------------------------------------------------------ cooldown anchor
function Link.HasCooldownAnchor()
    local current = API()
    if current then return current.HasCooldownAnchor() == true end
    return LegacyFunction("CooldownManager", "GetAnchorFrame") ~= nil
end

function Link.GetCooldownAnchorFrame(viewerName)
    local current = API()
    if current then return current.GetCooldownAnchorFrame(viewerName) end
    local getAnchorFrame = LegacyFunction("CooldownManager", "GetAnchorFrame")
    if getAnchorFrame then return getAnchorFrame(viewerName) end
    return nil
end

------------------------------------------------------------------ options
function Link.HasColorsCategory()
    local current = API()
    if current then return current.HasColorsCategory() == true end
    return LegacyFunction("Options", "BuildColorsCategory") ~= nil
end

function Link.BuildColorsCategory(ctx, builder)
    local current = API()
    if current then return current.BuildColorsCategory(ctx, builder) end
    local build = LegacyFunction("Options", "BuildColorsCategory")
    if build then return build(ctx, builder) end
    return nil
end

------------------------------------------------------------------ profiles
-- { Available, Export, ExportModule, Import, ImportModule, ImportModuleIntoNew }
-- of the Suite, else nil.
function Link.Profiles()
    local current = API()
    if current then return current.Profiles end
    local suite = Suite()
    local profiles = suite and suite.SuiteProfiles
    if type(profiles) == "table" then return profiles end
    return nil
end

-- { { id, title }, ... } in Suite order; empty without a Suite.
function Link.ProfileModules()
    local current = API()
    if current then return current.GetProfileModules() end
    local modules, suite = {}, Suite()
    local catalog = suite and suite.SuiteCatalog
    for _, id in ipairs(suite and suite.SuiteOrder or {}) do
        local spec = catalog and catalog[id]
        if spec then modules[#modules + 1] = { id = id, title = spec.title } end
    end
    return modules
end

-- The title of one Suite module, nil when the Suite does not know it.
function Link.ModuleTitle(id)
    local modules = Link.ProfileModules()
    for index = 1, #modules do
        if modules[index].id == id then return modules[index].title end
    end
    return nil
end

-- Whether the Suite's nameplates draw MSUF's interrupt-ready indicator
-- (MSUF.KickReady consumers): Suites whose API has HasNameplateKickReady.
-- Older Suites with nameplates cannot, so MSUF hides that switch for them.
function Link.HasNameplateKickReady()
    local current = API()
    local has = current and current.HasNameplateKickReady
    if has then return has() == true end
    return false
end

-- Misc links to the Suite's Tooltips page when the Suite can open it.
local function UnitFrameTooltipSettingsOpener()
    local current = API()
    local open = OptionalFunction(current and current.OpenUnitFrameTooltipSettings)
    if not open then return nil end
    local has = OptionalFunction(current.HasUnitFrameTooltipSettings)
    if has and has() == true then return open end
    return nil
end

function Link.HasUnitFrameTooltipSettings()
    return UnitFrameTooltipSettingsOpener() ~= nil
end

function Link.OpenUnitFrameTooltipSettings()
    local open = UnitFrameTooltipSettingsOpener()
    if open then return open() end
    return false
end

function Link.PlayerAuraSettingsOpener()
    local current = API()
    local get = OptionalFunction(current and current.GetPlayerAuraSettingsOpener)
    if get then return OptionalFunction(get()) end
end

function Link.BindWindowGrip(button)
    local current = API()
    if current and current.BindWindowGrip then current.BindWindowGrip(button) end
end

function Link.LossOfControlPreview()
    local current = API()
    local get = OptionalFunction(current and current.GetLossOfControlPreview)
    if get then return get() end
end

function Link.SkinAddOnEnabled()
    local current = API()
    if current then return current.IsSkinAddOnEnabled() == true end
    local suite = Suite()
    local client = suite and suite.Client
    return (client and client.AddOnEnabled and client.AddOnEnabled("MSUF_Suite_Skin") == true) or false
end

------------------------------------------------------------------ diagnostics
-- The Suite's stutter probe source (MSUFSuite.API.GetStutterProbes, added
-- 2026-11-28 without a version change), else nil. Only the running stutter
-- monitor asks for it; an older Suite has none.
function Link.StutterProbes()
    local current = API()
    local get = OptionalFunction(current and current.GetStutterProbes)
    if get then return get() end
    return nil
end
