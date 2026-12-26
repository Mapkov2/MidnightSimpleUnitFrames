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
                    compact = preset.compact, key = preset.key, translate = false, standalone = standalone,
                    samples = preset.samples,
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
    scene._msuf2ContentX, scene._msuf2CursorY = 20, top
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

local function Prepare(item, units, groups)
    local db = Draft(item)
    if db and db.general then PaintChoices(db, units or unitStyle, groups or groupStyle) end
    return db
end

local function TryPreset(choices, picker, suite, repaint, initial)
    M.OpenSetupPreview(choices, initial or chosenPreset, suite, Prepare, function(item)
        if chosenPreset ~= item.value then
            chosenPreset, previewLayout, suggested = item.value, nil, false
            if picker then picker:SetValue(chosenPreset) end
        end
        repaint()
    end, repaint)
end

-- Keep this cached page inside the narrowest desktop content area.
local SCENE_MAX_WIDTH = 612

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

-- Use the Suite installer's two columns, step header and preset rows.
-- The surrounding Menu2 page owns visibility, keyboard focus and the import return.
local Setup = M.SetupPreview
local Pixel = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local function Label(parent, font, x, y, w, h)
    local label = Text(parent, M.Theme, font, "", M.Theme.colors.text, "TOPLEFT", x, y, w, "LEFT")
    label:SetHeight(h)
    return label
end

local function Pane(parent, x, y, w, h)
    local panel = M.Theme.Panel(parent, nil, M.Theme.colors.panel, M.Theme.colors.borderSoft)
    panel:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    panel:SetSize(w, h)
    return panel
end

local function SetupButton(parent, x, y, width, caption, click)
    local button = M.Theme.Button(parent, caption, width, 19, { noSearch = true, history = false })
    button:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y)
    button._msuf2SkipHistoryCheckpoint = true
    button.caption = button._msuf2Label
    button:SetScript("OnClick", function() if not BlockedByCombat() then click() end end)
    return button
end

local function PresetCard(parent, x, y, click)
    local row = SetupButton(parent, x, y, 508, "", click)
    row.title = row.caption
    row.mark = Label(row, "GameFontNormalSmall", 388, -1, 105, 17)
    return row
end

local function PresetBrowser(scene, choices, suite)
    local panel = Setup.PreviewPanel(scene, Pane, Label, Pixel, CreateFrame)
    scene.layoutPreview = panel
    panel.title:SetText(Tr("Preview"))
    local canvas = panel.canvas
    local buttons, byKey = {}, {}
    local picker, quick
    local unavailable = Text(canvas, M.Theme, "GameFontHighlight", "Import failed.", M.Theme.colors.muted,
        "CENTER", 0, 0, 296, "CENTER")
    unavailable:Hide()
    local name = Label(panel, "GameFontNormal", 14, -229, 312, 22)
    local hint = Label(panel, "GameFontHighlightSmall", 14, -254, 312, 38)
    hint:SetText(Tr("Preview only. Nothing is saved."))
    local function Repaint(value, units, groups)
        if not canvas:IsVisible() or not MSUF.Lifecycle.Bound or MSUF.Util.InCombat() then return end
        if M.setupPreviewKey then return end
        local key = value or chosenPreset
        local item = byKey[key]
        local db = item and Prepare(item, units, groups)
        local modules = suite and item and item.key and M.SetupModulePreview(item.key, UIParent:GetWidth(), UIParent:GetHeight()) or nil
        if modules and item.samples then item.samples.FromPreset(modules, item) end
        unavailable:SetShown(not M.RenderSetupPreview(canvas, db, modules, Repaint, item and item.standalone))
        name:SetText(item and item.label or "")
        for id, button in pairs(buttons) do
            button:SetActive(id == key)
            button.mark:SetText(id == chosenPreset and Tr("Selected") or "")
        end
        if quick then quick:SetEnabled(byKey[chosenPreset].key ~= nil) end
    end
    local function Choose(value)
        chosenPreset, previewLayout, suggested = value, nil, false
        picker:SetValue(value)
        Repaint()
    end
    CreateFooterButton(panel, M.Theme, "Try on", "TOPLEFT", -156, -296,
        312, function() TryPreset(choices, picker, suite, Repaint) end, "setup_try")
    scene.layoutCards = {}
    for _, item in ipairs(choices) do
        local id = item.value
        byKey[id] = item
        if item.key then
            local row = Setup.PresetRow(scene, #scene.layoutCards + 1, PresetCard, SetupButton, item.label,
                function() Choose(id) end, function() TryPreset(choices, picker, suite, Repaint, id) end)
            row:HookScript("OnEnter", function() Repaint(id) end)
            row:HookScript("OnLeave", function() Repaint() end)
            buttons[id] = row
            scene.layoutCards[#scene.layoutCards + 1] = row
        end
    end
    if not byKey[chosenPreset] then chosenPreset, previewLayout, suggested = "current", nil, false end
    scene._msuf2ContentX, scene._msuf2CursorY = 36, -92
    picker = M.Widgets.Dropdown(scene, "Preset", choices, 508)
    picker:SetValue(chosenPreset)
    picker:SetOnValueChanged(Choose)
    M.Widgets.BindDropdownPreview(picker, Repaint)
    canvas:SetScript("OnShow", function() Repaint() end)
    local function Ready(button)
        quick = button
        if quick then quick:SetEnabled(byKey[chosenPreset].key ~= nil) end
        Repaint()
    end
    return picker, Repaint, Ready
end

local function SetupShown()
    MSUF.SetFrameSetupVisible(true)
    MSUF.PlaySetupSound()
end

local function SetupHidden()
    MSUF.SetFrameSetupVisible(false)
end

local function BuildUnitFrameSetup(ctx)
    local automatic = not setupRequested or quickStep ~= nil
    setupRequested = true
    local T = M.Theme
    local available = max(280, (ctx.width or 760) - 24)
    local scene = T.Panel(ctx.wrapper, nil, T.colors.panel2, T.colors.borderSoft)
    scene:SetPoint("TOP", ctx.wrapper, "TOP", 0, -12)
    scene:HookScript("OnShow", SetupShown)
    scene:HookScript("OnHide", SetupHidden)
    if scene:IsVisible() then SetupShown() end
    local choices, withSuite = SetupChoices()
    if fullStep then
        local width = min(SCENE_MAX_WIDTH, available)
        scene:SetWidth(width)
        return FrameDetails(ctx, scene, width, choices, withSuite)
    end
    local withPreview = withSuite and MSUF.SuiteLink.CanPreviewSetup()
    local first = Lifecycle():GetState()
    local guided = automatic and not withSuite and MSUF.Client.IsRetail and FirstSetup(first)
        and first.installReason ~= "debug_forced_fresh"
    if guided then quickStep = quickStep or 1 end
    local stacked = available < 660
    local width = stacked and 580 or 940
    scene:SetHeight(500)
    -- The columns have fixed places: a resize of the page scales the scene instead of narrowing it.
    local function Fit()
        local scale = min(1, max(280, (ctx.width or 760) - 24) / width)
        scene:SetWidth(width)
        scene:SetScale(scale)
        ctx:SetContentHeight((stacked and 940 or 500) * scale + 24)
    end
    Fit()
    ctx:AddResizeCallback(Fit)
    Setup.Header(scene, Label, guided and 2 or 1)
    scene.title:SetText(Tr("Choose a preset"))
    if guided then scene.step:SetText(quickStep .. " / 2") end
    for i, segment in ipairs(scene.progress) do
        segment:SetColorTexture(unpack(i <= (quickStep or 1) and T.colors.accent or T.colors.borderSoft))
    end
    local picker, repaint, ready = PresetBrowser(scene, choices, withSuite)
    if stacked then
        scene.layoutPreview:ClearAllPoints()
        scene.layoutPreview:SetPoint("TOP", scene, "BOTTOM", 0, -10)
    end
    local notice = MSUF.FirstLoad6.FrameNotice()
    if notice and guided and quickStep == 1 then
        scene.body:ClearAllPoints()
        scene.body:SetPoint("TOPLEFT", scene, "TOPLEFT", 36, -350)
        scene.body:SetSize(508, 42)
        scene.body:SetText(notice)
    end
    local shownProfile = ActiveProfileName()
    M.TrackRefresh(ctx, function()
        local active = ActiveProfileName()
        if active == shownProfile then return end
        shownProfile = active
        choices[1].label = Tr("Current profile") .. "  -  " .. active
        picker:SetValues(choices)
        repaint()
    end)
    local function Action(label, id, callback, column)
        local x = column == 2 and 294 or 36
        return CreateFooterButton(scene, T, label, "TOPLEFT", x - width / 2, column and -457 or -412,
            column and 250 or 508, callback, id)
    end
    local function Step(step)
        quickStep = step
        InvalidateHome()
    end
    if not guided or quickStep == 2 then
        local controls = CreateFrame("Frame", nil, scene)
        local compact = available < 490 and not guided and not withPreview
        local controlWidth = compact and 460 or 548
        controls:SetSize(controlWidth, 108)
        controls:SetPoint("TOP", scene, "TOPLEFT", 290, -344)
        local y = BuildColorChoices(controls, controlWidth, 0, repaint)
        if guided then SetupFeatures(controls, 548, y, repaint) end
    end
    local quick
    if guided then
        if quickStep == 1 then
            Action("Quick setup", "setup_next", function() Step(2) end, 1)
            Action("Full setup", "setup_full", StartDetails, 2)
        else
            Action("Back", "setup_back", function() Step(1) end, 1)
            Action("Apply and reload", "setup_continue", function() FinishUnitFrameSetup(choices) end, 2)
        end
    elseif withPreview then
        quick = Action("Quick setup", "setup_quick", function() PreviewFullLayout(choices, true) end, 1)
        Action("Full setup", "setup_full_layout", function() PreviewFullLayout(choices) end, 2)
        Action("Customize frames", "setup_details", StartDetails)
    else
        Action("Full setup", "setup_full", StartDetails, 1)
        Action(withSuite and "Continue with these frames" or "Apply and reload", "setup_continue",
            function() ContinueUnitFrameSetup(choices, withSuite) end, 2)
    end
    if not guided or quickStep == 1 then
        local parent = stacked and scene.layoutPreview or scene
        local x, y = stacked and -156 or 108, stacked and -401 or -457
        CreateFooterButton(parent, T, "Wago Profiles", "TOPLEFT", x, y, 152, BrowseSetupProfiles, "setup_wago")
        CreateFooterButton(parent, T, "Import a profile", "TOPLEFT", x + 160, y, 152, M.OpenSetupImport, "setup_import")
        CreateFooterButton(scene.layoutPreview, T, guided and "Skip" or "Open full settings", "TOPLEFT",
            -156, -344, 312, LeaveUnitFrameSetup, "setup_leave")
    end
    ready(quick)
    return true
end

function M.BuildFirstLoadDashboardScene(ctx)
    if setupRequested or ShouldShow(Lifecycle()) then return BuildUnitFrameSetup(ctx) end
    return false
end
