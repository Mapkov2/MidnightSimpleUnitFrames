-- Frame setup on first launch and from the Dashboard. Standalone installs apply the selected frame profile directly.
--
-- Install classification and lifecycle persistence stay in MSUF.FirstLoad6.
local _, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local LEVEL_UP_SOUND = 888
local floor = math.floor
local max = math.max
local min = math.min

local Tr = M.Tr
local FILE = "Shell/Menu2/MSUF_Menu2_FirstLoad.lua"

local function Lifecycle()
    local firstLoad = MSUF.FirstLoad6
    return type(firstLoad) == "table" and firstLoad or nil
end

local function CallLifecycle(firstLoad, method, ...)
    local fn = firstLoad and firstLoad[method]
    if type(fn) ~= "function" then return false end
    local result = fn(firstLoad, ...)
    return result ~= false, result
end

local function ShouldShow(firstLoad)
    local ok, shown = CallLifecycle(firstLoad, "ShouldShowDashboard")
    return ok and shown == true
end

local function InvalidateHomeCache()
    M.InvalidatePage("home")
end

local function InvalidateHome()
    InvalidateHomeCache()
    M.SelectPage("home")
end

local function CloseMenu()
    M.HideSlashMenuAndMinibar(M.frame)
    return true
end

local function BlockedByCombat()
    return M.BlockCombatAction() == true
end

local function ActiveProfileName()
    local name = tostring(MSUF_ActiveProfile or "Default")
    return name ~= "" and name or "Default"
end

local function RegisterControl(widget, suffix, label, classification, help)
    if not (widget and type(M.RegisterSearchWidget) == "function") then return widget end
    suffix = tostring(suffix or "action")
    local identity = "home.first_load_6." .. suffix
    M.RegisterSearchWidget(widget, {
        controlId = "menu2." .. identity,
        identityKey = identity,
        controlPath = identity:gsub("%.", "/"),
        pageKey = "home",
        classification = classification or "action",
        actionKey = (classification or "action") == "action" and ("first_load." .. suffix) or nil,
        label = Tr(label),
        kind = "button",
        help = Tr(help),
        historyMode = "none",
    })
    return widget
end

local SetTextLayout = M.Widgets.SetTextLayout

--- Font string anchored at (x, y) from `point` of its parent; `width` wraps it, `justify` aligns it.
local function Text(parent, T, template, text, color, point, x, y, width, justify)
    local fs = T.Font(parent, template, text, color)
    fs:SetPoint(point, parent, point, x, y)
    if width then
        SetTextLayout(fs, width, justify)
    elseif justify then
        fs:SetJustifyH(justify)
    end
    return fs
end

local function CreateFooterButton(parent, T, label, point, x, top, width, onClick, id)
    local button = T.Button(parent, label, width, 24)
    button._msuf2SkipHistoryCheckpoint = true
    button:SetPoint(point, parent, "TOP", x, top)
    if type(T.CenterButtonLabel) == "function" then T.CenterButtonLabel(button) end
    button:SetScript("OnClick", function()
        if BlockedByCombat() then return end
        if type(onClick) == "function" then onClick() end
    end)
    RegisterControl(button, id, label, "action")
    return button
end

local setupRequested, chosenPreset, previewLayout, suggested = false, nil, nil, false
local unitStyle, groupStyle = "profile", "profile"
-- The same choices and words as Suite Setup's health bar colors. Unified uses the profile's unified color.
local STYLES = {
    { value = "profile", label = "Profile colors" },
    { value = "dark", label = "Dark mode" },
    { value = "class", label = "Class colors" },
    { value = "gradient", label = "Health gradient" },
    { value = "unified", label = "Unified" },
}
local GROUP_KEYS = { "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }
local GRADIENT = {
    healthGradientLowR = 1, healthGradientLowG = 0, healthGradientLowB = 0,
    healthGradientMidR = 1, healthGradientMidG = 1, healthGradientMidB = 0,
    healthGradientHighR = 0, healthGradientHighG = 1, healthGradientHighB = 0,
}

local function ResetChoices(preset)
    chosenPreset, previewLayout, unitStyle, groupStyle, suggested = preset, nil, "profile", "profile", false
end

local function OpenProfileImport()
    -- The setup is a one-time route chooser, not the import workflow itself.
    -- A successful import later completes the lifecycle, and a cancelled import
    -- returns to the setup (ResumeUnitFrameSetupAfterImport).
    CallLifecycle(Lifecycle(), "Start", "import")
    InvalidateHomeCache()
    if type(M.SetMenuStateValue) == "function" then
        M.SetMenuStateValue("profileImportCreateNew", true)
    else
        M.profileImportCreateNew = true
    end
    local accordion = M.GetPersistentMenuStateTable("accordionState")
    accordion["profiles:profiles_io"] = true

    local route = {
        state = { profileImportCreateNew = true },
        accordion = { ["profiles:profiles_io"] = true },
    }
    M.resumeUnitFrameSetupOnImport = true
    local bridge = M.SearchBridge
    local called, opened
    if bridge and type(bridge.OpenSearchTarget) == "function" then
        called, opened = bridge.OpenSearchTarget("profiles", "Profile string", "Profile string", nil, route)
    end
    if not called or opened == false then
        M.SelectPage("profiles")
    end
    if M.activeKey ~= "profiles" then M.resumeUnitFrameSetupOnImport = nil end
    return true
end

function M.OpenUnitFrameSetup(presetName, layout)
    if BlockedByCombat() then return false end
    if type(presetName) == "string" then chosenPreset, previewLayout, suggested = presetName, layout, false end
    setupRequested = true
    M.resumeUnitFrameSetupOnImport = nil
    if M.frame and not M.frame:IsShown() then
        return MSUF.OpenOptionsFromLauncher("home", InvalidateHome) ~= false
    end
    InvalidateHome()
    return true
end

function M.IsUnitFrameSetupActive()
    return setupRequested
end

function M.ResumeUnitFrameSetupAfterImport()
    if M.resumeUnitFrameSetupOnImport then
        ResetChoices("current")
        M.OpenUnitFrameSetup()
    end
end

local function SetupChoices()
    local choices = {
        { value = "current", label = Tr("Current profile") .. "  -  " .. ActiveProfileName(), translate = false },
        { value = "default", label = "MSUF Default", name = "MSUF Default", translate = false },
    }
    local presets = MSUF.SuiteLink.SetupFramePresets()
    local function AddPresets(list)
        local recommended
        for _, preset in ipairs(list) do
            if type(preset.compact) == "string" and preset.compact ~= "" then
                if preset.recommended or not recommended then recommended = preset.name end
                choices[#choices + 1] = { value = preset.name, label = preset.name, name = preset.name,
                    compact = preset.compact, key = preset.key, translate = false }
            end
        end
        return recommended
    end
    local recommended = presets and AddPresets(presets)
    -- Missing preset data in an installed Suite cannot drive its full preview.
    local withSuite = MSUF.SuiteLink.CanContinueSetup() and (not presets or recommended ~= nil)
    if not recommended then recommended = AddPresets(M.StandaloneFramePresets()) end
    if not chosenPreset or suggested then
        local firstLoad = Lifecycle()
        local state = firstLoad and firstLoad:GetState()
        suggested = state and state.installKind == "fresh" and state.status == "pending"
            and ActiveProfileName() == "Default" and recommended ~= nil
        chosenPreset = suggested and recommended or "current"
    end
    return choices, withSuite
end

local function ApplySetupPreset(preset, copyCurrent)
    local name, index, taken = preset.name, 2, {}
    for _, existing in ipairs(MSUF.Require("MSUF_GetAllProfiles", FILE)()) do taken[existing] = true end
    while taken[name] do
        name, index = preset.name .. " " .. index, index + 1
    end
    if preset.compact then return MSUF.Require("MSUF_ImportIntoNewProfile", FILE)(name, preset.compact) end
    local created
    if copyCurrent then
        created = MSUF.Require("MSUF_CopyProfile", FILE)(ActiveProfileName(), name)
    else
        created = MSUF.Require("MSUF_CreateProfile", FILE)(name)
    end
    if not created then return false end
    if MSUF.Require("MSUF_SwitchProfile", FILE)(name) == true then return true end
    MSUF.Require("MSUF_DeleteProfile", FILE)(name)
    return false
end

local function SetSetupColors()
    if unitStyle == "profile" and groupStyle == "profile" then return end
    local general, db = M.GetGeneralDB()
    for _, key in ipairs(GROUP_KEYS) do
        local group = db[key]
        if group then
            if groupStyle ~= "profile" then
                -- The group editor's own spellings: "dark" and "unified" lower case, the others upper case.
                group.gfBarMode = (groupStyle == "dark" or groupStyle == "unified") and groupStyle or groupStyle:upper()
                if groupStyle == "gradient" then
                    for channel, value in pairs(GRADIENT) do group[channel] = value end
                end
            elseif unitStyle == "gradient" then
                local mode = type(group.gfBarMode) == "string" and group.gfBarMode:lower() or "global"
                local global = type(general.barMode) == "string" and general.barMode:lower()
                if mode == "global" and global == "gradient" and general.enableHealthGradient == false then
                    group.gfBarMode = "CLASS"
                elseif mode == "gradient" or (mode == "global" and global == "gradient") then
                    for channel, value in pairs(GRADIENT) do group[channel] = group[channel] or general[channel] or value end
                end
            end
        end
    end
    if unitStyle ~= "profile" then
        local mode = unitStyle:upper()
        for unit in pairs(M.UNIT_KEYS) do
            if db[unit] then db[unit].healthColorMode = mode end
        end
        for index = 1, 5 do
            local boss, arena = db["boss" .. index], db["arena" .. index]
            if boss then boss.healthColorMode = mode end
            if arena then arena.healthColorMode = mode end
        end
        if unitStyle == "gradient" then
            general.enableHealthGradient = true
            for channel, value in pairs(GRADIENT) do general[channel] = value end
        end
    end
    M.RequestGeneralDomains("MSUF2_SETUP_HEALTH_COLOR", { colors = true, preview = true, applyAll = false })
    M.ApplyService.RequestGroup("group", "visual", "MSUF2_SETUP_HEALTH_COLOR")
    M.FlushApplyServiceNow()
end

-- Applies the picked preset and colors. -> false after a failed import, else
-- true and the Suite key of the picked preset (nil for the profile choices).
local function ApplySetupChoices(choices)
    for _, preset in ipairs(choices) do
        if preset.value == chosenPreset then
            local ok = true
            if preset.name then
                ok = ApplySetupPreset(preset)
            elseif unitStyle ~= "profile" or groupStyle ~= "profile" then
                ok = ApplySetupPreset({ name = "MSUF Frame Setup" }, true)
            end
            if not ok then
                M.ShowStatusFeedback(Tr("Import failed."), "danger", 3)
                return false
            end
            SetSetupColors()
            return true, preset.key
        end
    end
    M.ShowStatusFeedback(Tr("Import failed."), "danger", 3)
    return false
end

local function CompleteSetup()
    ResetChoices("current")
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Complete", "unitframes") end
end

-- Continue commits the chosen frames before handing them to the Suite.
local function FinishUnitFrameSetup(choices, openSuite)
    if BlockedByCombat() then return end
    local ok, presetKey = ApplySetupChoices(choices)
    if not ok then return end
    CompleteSetup()
    if openSuite and not openSuite(presetKey) then
        M.ShowStatusFeedback(Tr("Suite Setup unavailable"), "danger", 3)
        return
    end
    M.Widgets.PlayMenuSound(LEVEL_UP_SOUND)
    setupRequested = false
    InvalidateHomeCache()
    CloseMenu()
    if not openSuite then ReloadUI() end
end

local function PreviewFullLayout(choices)
    if BlockedByCombat() then return end
    for _, preset in ipairs(choices) do
        if preset.value == chosenPreset then
            local staged = { unit = unitStyle, group = groupStyle, onBack = M.OpenUnitFrameSetup,
                layout = previewLayout, onInstall = CompleteSetup }
            if not MSUF.SuiteLink.OpenInstaller(preset.key or preset.value, staged) then
                M.ShowStatusFeedback(Tr("Suite Setup unavailable"), "danger", 3)
                return
            end
            setupRequested = false
            InvalidateHomeCache()
            CloseMenu()
            return
        end
    end
end

local function ContinueUnitFrameSetup(choices, withSuite)
    -- Only an explicit frame choice should lock the frames on the Suite page.
    if suggested and withSuite and MSUF.SuiteLink.CanPreviewSetup() then
        return PreviewFullLayout(choices)
    end
    FinishUnitFrameSetup(choices, withSuite and function(presetKey)
        return MSUF.SuiteLink.ContinueSetup(M.OpenUnitFrameSetup, presetKey)
    end or nil)
end

local function LeaveUnitFrameSetup()
    setupRequested = false
    ResetChoices(nil)
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Dismiss", "full_settings") end
    InvalidateHome()
    -- The Suite's own setup is not shown again this session (FirstLoad6.ShowSuiteInstaller).
    local overview = MSUF.SuiteLink.CanContinueSetup() and M.GetSuiteOverview()
    if overview and overview.needsSetup ~= false then
        M.ShowStatusFeedback(Tr("Suite Setup is waiting on the Dashboard."), "info", 4)
    end
end

local function BrowseSetupProfiles()
    MSUF.Require("MSUF_ShowCopyLink", FILE)("Wago MSUF Profiles", "https://wago.io/search/imports/wow/msuf")
end

local function BuildColorChoices(scene, width, top)
    local sideBySide = width >= 490
    local controlWidth = sideBySide and (width - 52) / 2 or width - 40
    scene._msuf2CursorY = top
    local units = M.Widgets.Dropdown(scene, "Unit frame colors", STYLES, controlWidth)
    units:SetValue(unitStyle)
    units:SetOnValueChanged(function(value) unitStyle = value end)
    scene._msuf2ContentX = sideBySide and (32 + controlWidth) or 20
    scene._msuf2CursorY = sideBySide and top or top - 48
    local groups = M.Widgets.Dropdown(scene, "Group frame colors", STYLES, controlWidth)
    groups:SetValue(groupStyle)
    groups:SetOnValueChanged(function(value) groupStyle = value end)
    return top - (sideBySide and 50 or 98)
end

-- The page width of the smallest window (900 wide) less the scene's side margins: the scene is laid out once, so
-- one built in a wider window must still fit after the window is made smaller.
local SCENE_MAX_WIDTH = 612

local function BuildUnitFrameSetup(ctx)
    setupRequested = true
    local T, W = M.Theme, M.Widgets
    local width = min(SCENE_MAX_WIDTH, max(280, (ctx.width or 760) - 24))
    local scene = T.Panel(ctx.wrapper, nil, T.colors.panel2, T.colors.borderSoft)
    scene:SetPoint("TOP", ctx.wrapper, "TOP", 0, -18)
    scene:SetWidth(width)
    local choices, withSuite = SetupChoices()
    -- No step counter: the Suite Setup window that follows counts its own steps.
    Text(scene, T, "GameFontNormalLarge", "Set up your frames", T.colors.text, "TOPLEFT", 20, -18, width - 98, "LEFT")
    local body = Text(scene, T, "GameFontHighlight",
        "Choose a preset, then set health bar colors for unit frames and group frames.",
        T.colors.muted, "TOPLEFT", 20, -54, width - 40, "LEFT")
    local y = -64 - max(18, body:GetStringHeight() or 18)
    scene._msuf2ContentX, scene._msuf2CursorY = 20, y
    local picker = W.Dropdown(scene, "Preset", choices, min(360, width - 40))
    picker:SetValue(chosenPreset)
    picker:SetOnValueChanged(function(value) chosenPreset, previewLayout, suggested = value, nil, false end)
    -- Profiles can change while the setup card is cached.
    local shownProfile = ActiveProfileName()
    M.TrackRefresh(ctx, function()
        local active = ActiveProfileName()
        if active == shownProfile then return end
        shownProfile = active
        choices[1].label = Tr("Current profile") .. "  -  " .. active
        picker:SetValues(choices)
    end)

    y = BuildColorChoices(scene, width, y - 50)
    local hint = Text(scene, T, "GameFontHighlightSmall", "Presets and new colors are saved in a new profile.",
        T.colors.muted, "TOPLEFT", 20, y, width - 40, "LEFT")
    y = y - max(22, hint:GetStringHeight() or 22) - 12
    local buttonWidth = min(225, floor((width - 50) / 2))
    local settings = CreateFooterButton(scene, T, "Open full settings", "TOPLEFT", 20 - width / 2, y,
        buttonWidth * 2 + 10, LeaveUnitFrameSetup, "setup_leave")
    settings:SetHeight(T.controlHeights.buttonHero)
    settings._msuf2HeightRole = "buttonHero"
    CreateFooterButton(scene, T, "Wago Profiles", "TOPLEFT", 20 - width / 2, y - 40, buttonWidth,
        BrowseSetupProfiles, "setup_wago")
    CreateFooterButton(scene, T, "Import a profile", "TOPLEFT", 30 - width / 2 + buttonWidth, y - 40, buttonWidth,
        OpenProfileImport, "setup_import")
    local actionWidth = min(270, width - 40)
    local top, primary = y - 78
    local withPreview = withSuite and MSUF.SuiteLink.CanPreviewSetup()
    if withPreview then
        primary = CreateFooterButton(scene, T, "Preview a complete layout", "TOPRIGHT", width / 2 - 20,
            top, actionWidth, function() PreviewFullLayout(choices) end, "setup_full_layout")
        primary:SetHeight(T.controlHeights.buttonHero)
        primary._msuf2HeightRole = "buttonHero"
        top = top - 40
    end
    local nextButton = CreateFooterButton(scene, T, withSuite and "Continue with these frames" or "Apply and reload",
        "TOPRIGHT", width / 2 - 20, top, actionWidth, function() ContinueUnitFrameSetup(choices, withSuite) end, "setup_continue")
    nextButton:SetHeight(T.controlHeights.buttonHero)
    nextButton._msuf2HeightRole = "buttonHero"
    if T.ApplyNeonEdge then T.ApplyNeonEdge(primary or nextButton, "ambient", { variant = "card" }) end
    local height = -y + (withPreview and 168 or 128)
    scene:SetHeight(height)
    ctx:SetContentHeight(height + 36)
    return true
end

function M.BuildFirstLoadDashboardScene(ctx)
    if setupRequested or ShouldShow(Lifecycle()) then return BuildUnitFrameSetup(ctx) end
    return false
end
