-- Menu2 frame setup scene: the one-time setup of a fresh install with the MSUF Suite installed, and the
-- Dashboard's Frame Presets button on any install. Without the Suite it is a single step ending in "Done".
--
-- This module owns presentation and navigation only. Install classification and
-- lifecycle persistence stay in MSUF.FirstLoad6; profile/runtime mutations stay
-- in their existing pages and APIs.
local _, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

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

local setupRequested, chosenPreset = false, "current"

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

function M.OpenUnitFrameSetup()
    if BlockedByCombat() then return false end
    setupRequested = true
    M.resumeUnitFrameSetupOnImport = nil
    if M.frame and not M.frame:IsShown() then
        return MSUF.OpenOptionsFromLauncher("home", InvalidateHome)
    end
    InvalidateHome()
    return true
end

function M.IsUnitFrameSetupActive()
    return setupRequested
end

function M.ResumeUnitFrameSetupAfterImport()
    if M.resumeUnitFrameSetupOnImport then
        chosenPreset = "current"
        M.OpenUnitFrameSetup()
    end
end

local function SetupChoices()
    local choices = {
        { value = "current", label = Tr("Current profile") .. "  ·  " .. ActiveProfileName(), translate = false },
        { value = "default", label = "MSUF Default", name = "MSUF Default", translate = false },
    }
    for _, preset in ipairs(MSUF.SuiteLink.SetupFramePresets() or {}) do
        if type(preset.compact) == "string" and preset.compact ~= "" then
            choices[#choices + 1] = { value = preset.name, label = preset.name, name = preset.name,
                compact = preset.compact, translate = false }
        end
    end
    return choices
end

local function ApplySetupPreset(preset)
    local name, index, taken = preset.name, 2, {}
    for _, existing in ipairs(MSUF.Require("MSUF_GetAllProfiles", FILE)()) do taken[existing] = true end
    while taken[name] do
        name, index = preset.name .. " " .. index, index + 1
    end
    if preset.compact then return MSUF.Require("MSUF_ImportIntoNewProfile", FILE)(name, preset.compact) end
    local created = MSUF.Require("MSUF_CreateProfile", FILE)(name)
    if not created then return false end
    if MSUF.Require("MSUF_SwitchProfile", FILE)(name) == true then return true end
    MSUF.Require("MSUF_DeleteProfile", FILE)(name)
    return false
end

local function ContinueUnitFrameSetup(choices)
    if BlockedByCombat() then return end
    for _, preset in ipairs(choices) do
        if preset.name and preset.value == chosenPreset and ApplySetupPreset(preset) ~= true then
            M.ShowStatusFeedback(Tr("Import failed."), "danger", 3)
            return
        end
    end
    chosenPreset = "current"
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Complete", "unitframes") end
    if MSUF.SuiteLink.CanContinueSetup() then
        if not MSUF.SuiteLink.ContinueSetup(M.OpenUnitFrameSetup) then
            M.ShowStatusFeedback(Tr("Suite setup unavailable"), "danger", 3)
            return
        end
        setupRequested = false
        InvalidateHomeCache()
        CloseMenu()
        return
    end
    setupRequested = false
    InvalidateHome()
end

local function LeaveUnitFrameSetup()
    setupRequested, chosenPreset = false, "current"
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Dismiss", "full_settings") end
    InvalidateHome()
end

local function PreviewFullLayout()
    if BlockedByCombat() then return end
    if not MSUF.SuiteLink.OpenInstaller() then
        M.ShowStatusFeedback(Tr("Suite setup unavailable"), "danger", 3)
        return
    end
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Complete", "unitframes") end
    setupRequested, chosenPreset = false, "current"
    InvalidateHomeCache()
    CloseMenu()
end

local function BrowseSetupProfiles()
    MSUF.Require("MSUF_ShowCopyLink", FILE)("Wago MSUF Profiles", "https://wago.io/search/imports/wow/msuf")
end

local function BuildUnitFrameSetup(ctx)
    setupRequested = true
    local T, W = M.Theme, M.Widgets
    local width = min(700, max(280, (ctx.width or 760) - 24))
    local scene = T.Panel(ctx.wrapper, nil, T.colors.panel2, T.colors.borderSoft)
    scene:SetPoint("TOP", ctx.wrapper, "TOP", 0, -18)
    scene:SetWidth(width)
    local withSuite = MSUF.SuiteLink.CanContinueSetup()
    Text(scene, T, "GameFontNormalLarge", "Set up your interface", T.colors.text, "TOPLEFT", 20, -18, width - 98, "LEFT")
    if withSuite then
        Text(scene, T, "GameFontHighlightSmall", "1 / 2", T.colors.muted, "TOPRIGHT", -20, -23, 58, "RIGHT")
    end
    local body = Text(scene, T, "GameFontHighlight",
        withSuite and "Keep your current frames or choose a preset, then preview your Suite layout."
            or "Choose a unitframe preset or import a community profile from Wago.",
        T.colors.muted, "TOPLEFT", 20, -54, width - 40, "LEFT")
    local y = -64 - max(18, body:GetStringHeight() or 18)
    scene._msuf2ContentX, scene._msuf2CursorY = 20, y
    local choices = SetupChoices()
    local picker = W.Dropdown(scene, "Preset", choices, min(360, width - 40))
    picker:SetValue(chosenPreset)
    picker:SetOnValueChanged(function(value) chosenPreset = value end)

    y = y - 54
    local hint = Text(scene, T, "GameFontHighlightSmall", "Presets are saved as new profiles.",
        T.colors.muted, "TOPLEFT", 20, y, width - 40, "LEFT")
    y = y - max(22, hint:GetStringHeight() or 22) - 12
    local buttonWidth = min(225, floor((width - 50) / 2))
    CreateFooterButton(scene, T, "Wago Profiles", "TOPLEFT", 20 - width / 2, y, buttonWidth,
        BrowseSetupProfiles, "setup_wago")
    CreateFooterButton(scene, T, "Import a profile", "TOPLEFT", 30 - width / 2 + buttonWidth, y, buttonWidth,
        OpenProfileImport, "setup_import")
    CreateFooterButton(scene, T, "Open full settings", "TOPLEFT", 20 - width / 2, y - 36, buttonWidth,
        LeaveUnitFrameSetup, "setup_leave")
    local actionWidth = min(270, width - 40)
    local top, primary = y - 78
    if withSuite then
        primary = CreateFooterButton(scene, T, "Preview a complete layout", "TOPRIGHT", width / 2 - 20,
            top, actionWidth, PreviewFullLayout, "setup_full_layout")
        primary:SetHeight(32)
        top = top - 40
    end
    local nextButton = CreateFooterButton(scene, T, withSuite and "Continue with these frames" or "Done",
        "TOPRIGHT", width / 2 - 20, top, actionWidth, function() ContinueUnitFrameSetup(choices) end, "setup_continue")
    nextButton:SetHeight(32)
    if T.ApplyNeonEdge then T.ApplyNeonEdge(primary or nextButton, "ambient", { variant = "card" }) end
    local height = -y + (withSuite and 168 or 128)
    scene:SetHeight(height)
    ctx:SetContentHeight(height + 36)
    return true
end

function M.BuildFirstLoadDashboardScene(ctx)
    if setupRequested or ShouldShow(Lifecycle()) then return BuildUnitFrameSetup(ctx) end
    return false
end
