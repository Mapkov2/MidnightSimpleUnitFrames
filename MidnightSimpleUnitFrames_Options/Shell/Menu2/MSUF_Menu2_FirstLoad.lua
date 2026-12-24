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
local castChoice, partyChoice, quickStep, fullStep, details
local DETAILS = {
    { "Unit frames", { "Player", "player" }, { "Target", "target" }, { "Target of Target", "targettarget" },
        { "Pet", "pet" }, { "Focus", "focus" }, { "Boss Frames", "boss" } },
    { "Resources", { "Power Bar", "player", "showPowerBar" }, { "Class Power", "bars", "showClassPower" },
        { "Player Castbar", "player", "cast" }, { "Target Castbar", "target", "cast" },
        { "Focus Castbar", "focus", "cast" }, { "Boss Castbar", "boss", "cast" } },
    { "Group frames", { "Party Frames", "gf_party" }, { "Raid Frames", "gf_raid" },
        { "Mythic Raid", "gf_mythicraid" }, { "Show player", "gf_party", "showPlayer" } },
}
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
    castChoice, partyChoice, quickStep = nil, nil, nil
    fullStep, details = nil, nil
    chosenPreset, previewLayout, unitStyle, groupStyle, suggested = preset, nil, "profile", "profile", false
end

function M.OpenSetupImport()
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

-- "active" is the import route, from which "Back to setup" returns to the same first setup.
local function FirstSetup(state)
    return state and state.installKind == "fresh" and (state.status == "pending" or state.status == "active")
end

local function SetupChoices()
    local choices = {
        { value = "current", label = Tr("Current profile") .. "  -  " .. ActiveProfileName(), translate = false },
        { value = "default", label = "MSUF Default", name = "MSUF Default", translate = false },
    }
    local presets = MSUF.SuiteLink.SetupFramePresets()
    local fresh = FirstSetup(Lifecycle():GetState())
    local function AddPresets(list, standalone)
        local recommended
        for _, preset in ipairs(list) do
            if type(preset.compact) == "string" and preset.compact ~= "" then
                if preset.recommended or not recommended then recommended = preset.name end
                choices[#choices + 1] = { value = preset.name, label = preset.name, name = preset.name,
                    compact = preset.compact, key = preset.key, translate = false,
                    factory = standalone and fresh and preset.key == "preMidnight" }
            end
        end
        return recommended
    end
    local recommended = presets and AddPresets(presets)
    -- Missing preset data in an installed Suite cannot drive its full preview.
    local withSuite = MSUF.SuiteLink.CanContinueSetup() and (not presets or recommended ~= nil)
    if not recommended then recommended = AddPresets(M.StandaloneFramePresets(), true) end
    if not chosenPreset or suggested then
        suggested = fresh and ActiveProfileName() == "Default" and recommended ~= nil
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
    -- The recommended first-run layout includes factory colors and client defaults missing from the raw export.
    if preset.compact and not preset.factory then return MSUF.Require("MSUF_ImportIntoNewProfile", FILE)(name, preset.compact) end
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

local function PaintChoices(db, unitStyle, groupStyle)
    local general = db.general
    if castChoice ~= nil then
        general.castbarPlayerBackend = castChoice and "MSUF" or "FORCE_OFF"
        general.enablePlayerCastbar = castChoice
    end
    if partyChoice ~= nil and db.gf_party then db.gf_party.enabled = partyChoice end
    if details then
        for field, value in pairs(details.fields) do
            local key, option = field[2], field[3]
            if option == "cast" then
                local cast = M.UnitPage.CASTBAR_FIELDS[key]
                general[cast.enable] = value
                general[cast.backend] = value and "MSUF" or "HIDE"
            elseif db[key] then
                db[key][option or "enabled"] = value
            end
        end
    end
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
end

local function ChangedChoices()
    return castChoice ~= nil or partyChoice ~= nil or unitStyle ~= "profile" or groupStyle ~= "profile"
        or (details and next(details.fields) ~= nil)
end

local function SetSetupColors()
    if not ChangedChoices() then return end
    PaintChoices(M.EnsureDB(), unitStyle, groupStyle)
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
            elseif ChangedChoices() then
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
    local quick = quickStep ~= nil or fullStep ~= nil
    ResetChoices("current")
    local firstLoad = Lifecycle()
    if firstLoad and (quick or not firstLoad:IsTerminal()) then
        CallLifecycle(firstLoad, "Complete", "unitframes", quick)
    end
end

-- Continue commits the chosen frames before handing them to the Suite.
local function FinishUnitFrameSetup(choices, openSuite)
    if BlockedByCombat() then return end
    local ok, presetKey = ApplySetupChoices(choices)
    if not ok then return end
    CompleteSetup()
    if openSuite and not openSuite(presetKey) then
        -- The requested frame save succeeded. Discard its controls before reporting the failed handoff.
        InvalidateHome()
        M.ShowStatusFeedback(Tr("Suite Setup unavailable"), "danger", 3)
        return
    end
    M.Widgets.PlayMenuSound(LEVEL_UP_SOUND)
    setupRequested = false
    InvalidateHomeCache()
    CloseMenu()
    if not openSuite then ReloadUI() end
end

local LeaveUnitFrameSetup
local function PreviewFullLayout(choices, quick)
    if BlockedByCombat() then return end
    for _, preset in ipairs(choices) do
        if preset.value == chosenPreset then
            local staged = { unit = unitStyle, group = groupStyle, onBack = M.OpenUnitFrameSetup,
                layout = previewLayout, onInstall = CompleteSetup }
            -- Quick skips Suite's review page. An existing profile must always get that review.
            if quick and preset.key then
                staged.quick, staged.frameNotice = true, MSUF.FirstLoad6.FrameNotice()
                staged.onBack = function()
                    if not MSUF.Util.InCombat() then M.OpenUnitFrameSetup() end
                end
                staged.onLater = function()
                    MSUF.OpenOptionsFromLauncher("home", LeaveUnitFrameSetup)
                end
                staged.onImport = function()
                    MSUF.OpenOptionsFromLauncher("home", M.OpenSetupImport)
                end
                staged.onInstall = function()
                    ResetChoices("current")
                    CallLifecycle(Lifecycle(), "Complete", "unitframes", true)
                end
            end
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
    if not fullStep and suggested and withSuite and MSUF.SuiteLink.CanPreviewSetup() then
        return PreviewFullLayout(choices)
    end
    FinishUnitFrameSetup(choices, withSuite and function(presetKey)
        return MSUF.SuiteLink.ContinueSetup(M.OpenUnitFrameSetup, presetKey)
    end or nil)
end

LeaveUnitFrameSetup = function()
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

local function BuildColorChoices(scene, width, top, repaint)
    local sideBySide = width >= 490
    local controlWidth = sideBySide and (width - 52) / 2 or width - 40
    scene._msuf2CursorY = top
    local units = M.Widgets.Dropdown(scene, "Unit frame colors", STYLES, controlWidth)
    units:SetValue(unitStyle)
    units:SetOnValueChanged(function(value)
        unitStyle = value
        if repaint then repaint() end
    end)
    scene._msuf2ContentX = sideBySide and (32 + controlWidth) or 20
    scene._msuf2CursorY = sideBySide and top or top - 48
    local groups = M.Widgets.Dropdown(scene, "Group frame colors", STYLES, controlWidth)
    groups:SetValue(groupStyle)
    groups:SetOnValueChanged(function(value)
        groupStyle = value
        if repaint then repaint() end
    end)
    if repaint then
        M.Widgets.BindDropdownPreview(units, function(value) repaint(nil, value) end)
        M.Widgets.BindDropdownPreview(groups, function(value) repaint(nil, nil, value) end)
    end
    return top - (sideBySide and 50 or 98)
end

local function Draft(item)
    if item.value == "current" then return MSUF.ProfileFields.CopySnapshot(M.EnsureDB()) end
    local review = MSUF.ProfileImportReview
    if item.factory or item.value == "default" then
        local factory = review.Factory()
        return factory and review.PrepareSnapshot(factory)
    end
    return review.Prepare(item.compact, MSUF.ProfileVariants.BaseSnapshot(M.EnsureDB(), true))
end

local function TryPreset(choices, picker, suite, repaint)
    local function Prepare(item)
        local db = Draft(item)
        if db and db.general then PaintChoices(db, unitStyle, groupStyle) end
        return db
    end
    M.OpenSetupPreview(choices, chosenPreset, suite, Prepare, function(item)
        if chosenPreset ~= item.value then
            chosenPreset, previewLayout, suggested = item.value, nil, false
            if picker then picker:SetValue(chosenPreset) end
            if repaint then repaint() end
        end
    end)
end

-- The page width of the smallest window (900 wide) less the scene's side margins: the scene is laid out once, so
-- one built in a wider window must still fit after the window is made smaller.
local SCENE_MAX_WIDTH = 612

-- Read-only sample frames use the same staged profile and frame painters as Looks.
local function SetupSample(scene, width, choices, top)
    local column = floor((width - 56) / 3)
    local keys = {}
    for _, choice in ipairs(choices) do keys[choice.value] = choice end
    local cachedKey, cachedDraft
    scene:HookScript("OnHide", function() cachedKey, cachedDraft = nil, nil end)
    local pictures = {}
    for index, scope in ipairs({ "player", "target", "party" }) do
        local picture = M.FramePicture.Create(scene, column, 104)
        picture:SetPoint("TOPLEFT", scene, "TOPLEFT", 20 + (index - 1) * (column + 8), top)
        picture:SetClipsChildren(true)
        pictures[scope] = picture
    end
    local function Repaint(value, units, groups)
        -- The scene reads live class colors. Before binding, that read can
        -- initialize profiles while FramePicture is using a sample database.
        if not MSUF.Lifecycle.Bound then return end
        local key = value or chosenPreset
        if key ~= cachedKey then
            cachedKey = key
            cachedDraft = key ~= "current" and keys[key] and Draft(keys[key]) or nil
        end
        local source = key == "current" and M.EnsureDB() or cachedDraft
        local db = source and MSUF.ProfileFields.CopySnapshot(source)
        if db and db.general then PaintChoices(db, units or unitStyle, groups or groupStyle) end
        for scope, picture in pairs(pictures) do
            picture:SetShown(db ~= nil)
            if db then
                picture:Paint(scope, db)
                local conf = db[scope == "party" and "gf_party" or scope]
                picture:SetMuted(conf and conf.enabled == false)
            end
        end
    end
    return Repaint, pictures
end

local function SetupFeatures(panel, width, y, repaint)
    local items = { { value = "preset", label = "Profile" }, { value = "on", label = "On" }, { value = "off", label = "Off" } }
    local paired = width >= 490
    local size = paired and (width - 52) / 2 or width - 40
    local function Choice(title, value, set)
        local control = M.Widgets.Dropdown(panel, title, items, size)
        control:SetValue(value == nil and "preset" or value and "on" or "off")
        control:SetOnValueChanged(function(mode)
            if mode == "preset" then set(nil) else set(mode == "on") end
            repaint()
        end)
    end
    panel._msuf2ContentX, panel._msuf2CursorY = 20, y
    Choice("Player Castbar", castChoice, function(value) castChoice = value end)
    panel._msuf2ContentX, panel._msuf2CursorY = paired and size + 32 or 20, paired and y or y - 48
    Choice("Party", partyChoice, function(value) partyChoice = value end)
    return y - (paired and 50 or 98)
end

local function PresetShortcuts(panel, choices, width, picker, repaint)
    local size = floor((width - 56) / 3)
    for index = 1, 3 do
        local item = choices[index + 2]
        if item then
            local pick = M.Theme.Button(panel, item.name, size, 30)
            pick:SetPoint("TOPLEFT", panel, "TOPLEFT", 20 + (index - 1) * (size + 8), -58)
            pick._msuf2SkipHistoryCheckpoint = true
            pick:SetScript("OnEnter", function() repaint(item.value) end)
            pick:SetScript("OnLeave", function() repaint() end)
            pick:SetScript("OnClick", function()
                if BlockedByCombat() then return end
                picker:SetValue(item.value)
                chosenPreset, suggested = item.value, false
                repaint()
            end)
        end
    end
end

local function StartDetails()
    details, fullStep = { fields = {}, initial = { castChoice, partyChoice, unitStyle, groupStyle } }, 1
    InvalidateHome()
end

local function DetailAvailable(field)
    local key = field[2]
    if key == "gf_mythicraid" then return MSUF.Client.SupportsGroupKind("mythicraid") end
    if key == "bars" or key == "gf_party" or key == "gf_raid" then return true end
    return MSUF.Client.SupportsUnit(key)
end

local function DetailControl(scene, field, x, y, width)
    local items = { { value = "preset", label = "Profile" }, { value = "on", label = "On" }, { value = "off", label = "Off" } }
    scene._msuf2ContentX, scene._msuf2CursorY = x, y
    local control = M.Widgets.Dropdown(scene, field[1], items, width)
    local value = details.fields[field]
    if field[1] == "Player Castbar" then value = castChoice end
    if field[1] == "Party Frames" then value = partyChoice end
    control:SetValue(value == nil and "preset" or value and "on" or "off")
    control:SetOnValueChanged(function(mode)
        local choice
        if mode ~= "preset" then choice = mode == "on" end
        if field[1] == "Player Castbar" then castChoice = choice
        elseif field[1] == "Party Frames" then partyChoice = choice
        else details.fields[field] = choice end
    end)
end

local function FrameDetails(ctx, scene, width, choices, withSuite)
    local T, page = M.Theme, DETAILS[fullStep]
    local inner, left = width - 40, 20 - width / 2
    local half = floor((inner - 10) / 2)
    Text(scene, T, "GameFontNormalLarge", page[1], T.colors.text, "TOPLEFT", 20, -18, inner - 64, "LEFT")
    Text(scene, T, "GameFontHighlight", fullStep .. " / " .. #DETAILS, T.colors.muted, "TOPRIGHT", -20, -20, 64, "RIGHT")
    local name = Text(scene, T, "GameFontHighlight", "", T.colors.muted, "TOPLEFT", 20, -52, inner, "LEFT")
    local function RefreshName()
        for _, item in ipairs(choices) do
            if item.value == chosenPreset then name:SetText(item.label) end
        end
    end
    RefreshName()
    local y = -82
    local paired, column = width >= 490, 0
    for i = 2, #page do
        if DetailAvailable(page[i]) then
            DetailControl(scene, page[i], 20 + column * (half + 10), y, paired and half or inner)
            if paired and column == 0 then column = 1 else column, y = 0, y - 52 end
        end
    end
    if column == 1 then y = y - 52 end
    if fullStep == #DETAILS then
        y = BuildColorChoices(scene, width, y)
    end
    local note = withSuite and fullStep == #DETAILS and "Save frames first, then choose Suite modules."
        or "Preview only. Nothing is saved."
    local hint = Text(scene, T, "GameFontHighlightSmall", note, T.colors.muted, "TOPLEFT", 20, y, inner, "LEFT")
    y = y - max(26, hint:GetStringHeight() or 0) - 8
    CreateFooterButton(scene, T, "Try on", "TOPLEFT", left, y, inner,
        function() TryPreset(choices, nil, withSuite, RefreshName) end, "setup_try")
    y = y - 40
    CreateFooterButton(scene, T, "Back", "TOPLEFT", left, y, half, function()
        if fullStep == 1 then
            castChoice, partyChoice, unitStyle, groupStyle = unpack(details.initial, 1, 4)
            fullStep, details = nil, nil
        else
            fullStep = fullStep - 1
        end
        InvalidateHome()
    end, "setup_back")
    local label = fullStep < #DETAILS and "Next" or withSuite and "Save frames and continue" or "Apply and reload"
    CreateFooterButton(scene, T, label, "TOPLEFT", 5, y, half, function()
        if fullStep == #DETAILS then return ContinueUnitFrameSetup(choices, withSuite) end
        fullStep = fullStep + 1
        InvalidateHome()
    end, "setup_step")
    scene:SetHeight(52 - y)
    ctx:SetContentHeight(88 - y)
    return true
end

local function StandaloneSetup(ctx, scene, width, choices, top)
    local T, W = M.Theme, M.Widgets
    local inner = width - 40
    local half = floor((inner - 10) / 2)
    local left = 20 - width / 2
    local repaint, pictures = SetupSample(scene, width, choices, top)
    local step = Text(scene, T, "GameFontHighlight", "1 / 2", T.colors.muted, "TOPRIGHT", -20, -20, 66, "RIGHT")
    local first, second = CreateFrame("Frame", nil, scene), CreateFrame("Frame", nil, scene)
    for _, panel in ipairs({ first, second }) do
        panel:SetPoint("TOPLEFT", scene, "TOPLEFT", 0, top - 112)
        panel:SetSize(width, 220)
        panel._msuf2ContentX, panel._msuf2CursorY = 20, -4
    end
    local picker = W.Dropdown(first, "Preset", choices, inner)
    picker:SetValue(chosenPreset)
    picker:SetOnValueChanged(function(value)
        chosenPreset, suggested = value, false
        repaint()
    end)
    W.BindDropdownPreview(picker, repaint)
    if width >= 490 then PresetShortcuts(first, choices, width, picker, repaint) end
    local bottom = SetupFeatures(second, width, BuildColorChoices(second, width, -4, repaint), repaint) - 6
    local summary = Text(second, T, "GameFontHighlight", "", T.colors.text, "TOPLEFT", 20, bottom, inner, "LEFT")
    bottom = bottom - 26
    local function UpdateSummary()
        for _, item in ipairs(choices) do
            if item.value == chosenPreset then summary:SetText(item.label) break end
        end
        repaint()
    end
    local function ShowStep(nextPage)
        quickStep = nextPage and 2 or 1
        first:SetShown(not nextPage)
        second:SetShown(nextPage)
        step:SetText(nextPage and "2 / 2" or "1 / 2")
        UpdateSummary()
    end
    CreateFooterButton(first, T, "Try on", "TOPLEFT", left, -98, half,
        function() TryPreset(choices, picker, false, repaint) end, "setup_try")
    CreateFooterButton(first, T, "Full setup", "TOPLEFT", 5, -98, half, StartDetails, "setup_full")
    CreateFooterButton(first, T, "Wago Profiles", "TOPLEFT", left, -134, half, BrowseSetupProfiles, "setup_wago")
    CreateFooterButton(first, T, "Import a profile", "TOPLEFT", 5, -134, half, M.OpenSetupImport, "setup_import")
    CreateFooterButton(first, T, "Skip", "TOPLEFT", left, -173, half, LeaveUnitFrameSetup, "setup_skip")
    local nextStep = CreateFooterButton(first, T, "Quick setup", "TOPLEFT", 5, -173, half, function() ShowStep(true) end, "setup_next")
    local hint = Text(second, T, "GameFontHighlightSmall", "Presets and new colors are saved in a new profile.",
        T.colors.muted, "TOPLEFT", 20, bottom, inner, "LEFT")
    bottom = bottom - max(28, hint:GetStringHeight() or 0) - 12
    CreateFooterButton(second, T, "Try on", "TOPLEFT", left, bottom, inner,
        function() TryPreset(choices, picker, false, UpdateSummary) end, "setup_try_options")
    bottom = bottom - 36
    CreateFooterButton(second, T, "Back", "TOPLEFT", left, bottom, half, function() ShowStep(false) end, "setup_back")
    local apply = CreateFooterButton(second, T, "Apply and reload", "TOPLEFT", 5, bottom, half,
        function() FinishUnitFrameSetup(choices) end, "setup_continue")
    if T.ApplyNeonEdge then
        T.ApplyNeonEdge(nextStep, "ambient", { variant = "card" })
        T.ApplyNeonEdge(apply, "ambient", { variant = "card" })
    end
    local height = 112 - top + max(173, -bottom) + 52
    scene:SetHeight(height)
    ctx:SetContentHeight(height + 36)
    second:SetHeight(52 - bottom)
    ShowStep(quickStep == 2)
    M.TrackRefresh(ctx, function()
        if scene:IsVisible() and pictures.player.db == nil then repaint() end
    end)
    return true
end

local function BuildUnitFrameSetup(ctx)
    local automatic = not setupRequested or quickStep ~= nil
    setupRequested = true
    local T, W = M.Theme, M.Widgets
    local width = min(SCENE_MAX_WIDTH, max(280, (ctx.width or 760) - 24))
    local scene = T.Panel(ctx.wrapper, nil, T.colors.panel2, T.colors.borderSoft)
    scene:SetPoint("TOP", ctx.wrapper, "TOP", 0, -18)
    scene:SetWidth(width)
    if scene:IsVisible() then
        MSUF.PlaySetupSound()
    else
        scene:HookScript("OnShow", MSUF.PlaySetupSound)
    end
    local choices, withSuite = SetupChoices()
    if fullStep then return FrameDetails(ctx, scene, width, choices, withSuite) end
    -- No step counter: the Suite Setup window that follows counts its own steps.
    Text(scene, T, "GameFontNormalLarge", "Set up your frames", T.colors.text, "TOPLEFT", 20, -18, width - 98, "LEFT")
    local body = Text(scene, T, "GameFontHighlight",
        "Choose a preset, then set health bar colors for unit frames and group frames.",
        T.colors.muted, "TOPLEFT", 20, -54, width - 40, "LEFT")
    local notice = MSUF.FirstLoad6.FrameNotice()
    if notice then body:SetText(notice) end
    local y = -64 - max(18, body:GetStringHeight() or 18)
    local state = Lifecycle():GetState()
    if automatic and not withSuite and MSUF.Client.IsRetail and FirstSetup(state)
        and state.installReason ~= "debug_forced_fresh" then
        return StandaloneSetup(ctx, scene, width, choices, y)
    end
    scene._msuf2ContentX, scene._msuf2CursorY = 20, y
    local picker = W.Dropdown(scene, "Preset", choices, width - 40)
    picker:SetValue(chosenPreset)
    local quick
    local function UpdateRoute()
        if quick then quick:SetEnabled(chosenPreset ~= "current" and chosenPreset ~= "default") end
    end
    picker:SetOnValueChanged(function(value)
        chosenPreset, previewLayout, suggested = value, nil, false
        UpdateRoute()
    end)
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
    local withPreview = withSuite and MSUF.SuiteLink.CanPreviewSetup()
    local note = withPreview and "Quick setup uses a preset. Full setup includes modules and UI scale."
        or "Presets and new colors are saved in a new profile."
    local hint = Text(scene, T, "GameFontHighlightSmall", note, T.colors.muted, "TOPLEFT", 20, y, width - 40, "LEFT")
    y = y - max(22, hint:GetStringHeight() or 22) - 12
    local innerWidth, left = width - 40, 20 - width / 2
    local halfWidth = floor((innerWidth - 10) / 2)
    local function Action(label, id, callback, column)
        local button = CreateFooterButton(scene, T, label, "TOPLEFT", column == 2 and 5 or left, y,
            column and halfWidth or innerWidth, callback, id)
        if column ~= 1 then y = y - 38 end
        return button
    end
    local try = Action("Try on", "setup_try", function() TryPreset(choices, picker, withSuite, UpdateRoute) end)
    if T.ApplyNeonEdge then T.ApplyNeonEdge(try, "ambient", { variant = "card" }) end
    if withPreview then
        quick = Action("Quick setup", "setup_quick", function() PreviewFullLayout(choices, true) end, 1)
        Action("Full setup", "setup_full_layout", function() PreviewFullLayout(choices) end, 2)
        UpdateRoute()
        Action("Customize frames", "setup_details", StartDetails)
    else
        Action("Full setup", "setup_full", StartDetails, 1)
        Action(withSuite and "Continue with these frames" or "Apply and reload", "setup_continue",
            function() ContinueUnitFrameSetup(choices, withSuite) end, 2)
    end
    Action("Wago Profiles", "setup_wago", BrowseSetupProfiles, 1)
    Action("Import a profile", "setup_import", M.OpenSetupImport, 2)
    Action("Open full settings", "setup_leave", LeaveUnitFrameSetup)
    local height = 16 - y
    scene:SetHeight(height)
    ctx:SetContentHeight(height + 36)
    return true
end

function M.BuildFirstLoadDashboardScene(ctx)
    if setupRequested or ShouldShow(Lifecycle()) then return BuildUnitFrameSetup(ctx) end
    return false
end
