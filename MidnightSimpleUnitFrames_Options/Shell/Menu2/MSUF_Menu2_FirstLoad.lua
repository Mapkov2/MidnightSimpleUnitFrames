-- Menu2 one-time MSUF 6.0 dashboard scene.
--
-- This module owns presentation and navigation only. Install classification and
-- lifecycle persistence stay in MSUF.FirstLoad6; profile/runtime mutations stay
-- in their existing pages and APIs.
local _, MSUF = ...
MSUF = MSUF or {}

local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/Menu2/MSUF_Menu2_FirstLoad.lua")
local CreateFrame = CreateFrame
local floor = math.floor
local max = math.max
local min = math.min
local format = string.format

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

--- Menu-side view of MSUF.FirstLoad6:IsFirstRunPending(): true while MSUF's own
--- first run is unresolved on this client. The lifecycle hands off to the Suite.
function M.IsFirstRunPending()
    local ok, pending = CallLifecycle(Lifecycle(), "IsFirstRunPending")
    return ok and pending == true
end

local function FirstLoadState(firstLoad)
    local ok, state = CallLifecycle(firstLoad, "GetState")
    return ok and type(state) == "table" and state or {}
end

local function InstallKind(firstLoad, state)
    local ok, kind = CallLifecycle(firstLoad, "GetInstallKind")
    kind = ok and tostring(kind or "") or tostring(state and state.installKind or "")
    return kind == "upgrade" and "upgrade" or "fresh"
end

local function FirstLoadActionAvailability(firstLoad)
    local state = FirstLoadState(firstLoad)
    local status = tostring(state.status or "")
    if status == "completed" or status == "dismissed" then
        return false, Tr("First-load onboarding is already closed. Use Guided Setup on the Dashboard to run the tour again.")
    end
    -- Existing-profile upgrades are owned by the release highlight scene. Do
    -- not let a stale search or chrome action bypass its explicit skip
    -- warning and close onboarding behind the user's back.
    local highlights = MSUF.UpgradeHighlights
    if type(highlights) == "table" and type(highlights.ShouldShow) == "function" then
        local shown = highlights.ShouldShow(highlights)
        if shown == true then
            return false, Tr("Review or skip the release highlights on the Dashboard before using first-load actions.")
        end
    end
    if not ShouldShow(firstLoad) then
        return false, Tr("First-load actions are unavailable right now. Use Guided Setup on the Dashboard instead.")
    end
    return true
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

local PlayerDisplayName = M.PlayerDisplayName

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

local function AddTooltip(widget, title, body)
    if type(M.AddTooltip) == "function" then
        M.AddTooltip(widget, title, body, {
            hook = true,
            titleAsLine = true,
            bodyColor = { 0.85, 0.88, 0.94 },
        })
    end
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

local function CreateBackdropButton(parent, T, width, height, border, onClick)
    local template = BackdropTemplateMixin and "BackdropTemplate" or nil
    local button = PixelLayoutRegion(CreateFrame("Button", nil, parent, template))
    button:SetSize(width, height)
    button:RegisterForClicks("LeftButtonUp")
    local bg = T.colors.coreShadow or T.colors.bg
    local edge = border or T.colors.cardBorder or T.colors.borderSoft
    if type(T.ApplyMaterial) == "function" then
        T.ApplyMaterial(button, { bg = bg, border = edge, glass = "card", gradient = "card" })
    elseif type(T.ApplySurface) == "function" then
        if type(T.ApplyBackdrop) == "function" then T.ApplyBackdrop(button, bg, edge) end
        T.ApplySurface(button, "card")
    elseif type(T.ApplyBackdrop) == "function" then
        T.ApplyBackdrop(button, bg, edge)
    end

    local highlight = PixelLayoutRegion(button:CreateTexture(nil, "HIGHLIGHT", nil, 2))
    highlight:SetPoint("TOPLEFT", button, "TOPLEFT", 2, -2)
    highlight:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -2, 2)
    highlight:SetColorTexture(T.colors.coreBlue[1], T.colors.coreBlue[2], T.colors.coreBlue[3], 0.065)

    button:SetScript("OnEnter", function(self)
        if self.SetBackdropBorderColor then
            local c = T.colors.coreHot or T.colors.accent
            self:SetBackdropBorderColor(c[1], c[2], c[3], 0.96)
        end
    end)
    button:SetScript("OnLeave", function(self)
        if self.SetBackdropBorderColor then self:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4] or 0.82) end
    end)
    button:SetScript("OnClick", function()
        if BlockedByCombat() then return end
        if type(onClick) == "function" then onClick() end
    end)
    return button
end

local function CreateIconWell(parent, T, navKey, size, x, y)
    size = size or 34
    local well = T.Panel(parent, nil, T.colors.pillBaseSolid or T.colors.panel2, T.colors.pillEdge or T.colors.borderSoft)
    well:SetSize(size, size)
    well:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if type(T.ApplySurface) == "function" then T.ApplySurface(well, "card") end
    local icon = PixelLayoutRegion(well:CreateTexture(nil, "ARTWORK", nil, 2))
    icon:SetSize(floor(size * 0.48), floor(size * 0.48))
    icon:SetPoint("CENTER", well, "CENTER", 0, 0)
    M.Widgets.PaintNavigationTexture(icon, T, navKey)
    local c = T.navIconColors and T.navIconColors[navKey] or T.colors.coreHot or T.colors.accent
    icon:SetVertexColor(c[1], c[2], c[3], 0.98)
    return well
end

local function CreateWelcomeMark(parent, T, size, top)
    local mark = T.Panel(parent, nil, T.colors.coreRaised or T.colors.panel2, T.colors.coreHot or T.colors.accent)
    mark:SetSize(size, size)
    mark:SetPoint("TOP", parent, "TOP", 0, top)
    if type(T.ApplySurface) == "function" then T.ApplySurface(mark, "card") end
    if type(T.ApplyNeonEdge) == "function" then T.ApplyNeonEdge(mark, "ambient", { variant = "card" }) end
    local logo = PixelLayoutRegion(mark:CreateTexture(nil, "ARTWORK", nil, 3))
    logo:SetSize(floor(size * 0.68), floor(size * 0.68))
    logo:SetPoint("CENTER", mark, "CENTER", 0, 0)
    logo:SetTexture(T.media and T.media.logo or "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\MSUF_MinimapIcon.tga")
    logo:SetTexCoord(0.075, 0.925, 0.075, 0.925)
    logo:SetVertexColor(0.78, 0.90, 1.00, 1)
    return mark
end

local function CreateVersionRow(parent, T, text, contentWidth, top)
    local rowWidth = min(contentWidth, text:find("UPGRADED", 1, true) and 240 or 210)
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    row:SetSize(rowWidth, 20)
    row:SetPoint("TOP", parent, "TOP", 0, top)
    local label = T.Font(row, "GameFontDisableSmall", text, T.colors.coreHot or T.colors.accent)
    label:SetAllPoints(row)
    label:SetJustifyH("CENTER")
    return row
end

local function CreateProtectionPanel(parent, T, contentWidth, top, compact, installKind, profileName)
    local itemHeight = compact and 42 or 58
    local panelHeight = compact and (itemHeight * 3) or itemHeight
    local panel = T.Panel(parent, nil, T.colors.coreShadow or T.colors.bg, T.colors.borderSoft)
    panel:SetSize(contentWidth, panelHeight)
    panel:SetPoint("TOP", parent, "TOP", 0, top)
    if type(T.ApplySurface) == "function" then T.ApplySurface(panel, "card") end
    local specs = {
        { "STATUS", installKind == "upgrade" and "Profile unchanged" or "Frames ready", true, true },
        { "PROFILE", profileName, false, false },
        { "APPLIED SO FAR", "No changes", false, true },
    }
    local itemWidth = compact and contentWidth or floor(contentWidth / 3)
    for i = 1, #specs do
        local spec = specs[i]
        local item = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
        item:SetSize(itemWidth, itemHeight)
        if compact then
            item:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -((i - 1) * itemHeight))
        else
            local x = (i - 1) * itemWidth
            item:SetPoint("TOPLEFT", panel, "TOPLEFT", x, 0)
        end
        local label = T.Font(item, "GameFontDisableSmall", spec[1], T.colors.muted)
        label:SetPoint("TOPLEFT", item, "TOPLEFT", 16, -8)
        -- spec[4] == false marks a value shown as is (a profile name).
        local value = T.Font(item, "GameFontNormalSmall", "", spec[3] and T.colors.ok or T.colors.text)
        T.SetTranslatedText(value, spec[4] == false and spec[2] or Tr(spec[2]))
        value:SetPoint("TOPLEFT", item, "TOPLEFT", 16, -28)
        value:SetPoint("RIGHT", item, "RIGHT", -12, 0)
        value:SetJustifyH("LEFT")
        if i > 1 then
            local divider = PixelLayoutRegion(panel:CreateTexture(nil, "ARTWORK", nil, 2))
            divider:SetColorTexture(T.colors.borderSoft[1], T.colors.borderSoft[2], T.colors.borderSoft[3], 0.76)
            if compact then
                divider:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -((i - 1) * itemHeight))
                divider:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -((i - 1) * itemHeight))
                divider:SetHeight(1)
            else
                divider:SetPoint("TOPLEFT", panel, "TOPLEFT", (i - 1) * itemWidth, -8)
                divider:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", (i - 1) * itemWidth, 8)
                divider:SetWidth(1)
            end
        end
    end
    return panel, panelHeight
end

local function CreateRouteCard(parent, T, data, x, top, width, height, compact)
    local border = data.recommended and (T.colors.accent or T.colors.coreBlue) or (T.colors.cardBorder or T.colors.borderSoft)
    local card = CreateBackdropButton(parent, T, width, height, border, data.onClick)
    card:SetPoint("TOPLEFT", parent, "TOPLEFT", x, top)
    if data.recommended and type(T.ApplyNeonEdge) == "function" then
        T.ApplyNeonEdge(card, "ambient", { variant = "card" })
    end
    if data.recommended then
        -- Straddles the top border so the recommendation reads at a glance,
        -- like a pricing-card ribbon.
        local pill = T.Panel(card, nil, T.colors.coreRaised or T.colors.panel2, T.colors.accent or T.colors.coreBlue)
        local pillText = T.Font(pill, "GameFontDisableSmall", "RECOMMENDED", T.colors.accent or T.colors.coreBlue)
        pillText:SetPoint("CENTER", pill, "CENTER", 0, 0)
        pill:SetSize(floor((pillText:GetStringWidth() or 84) + 20), 20)
        pill:SetPoint("CENTER", card, "TOP", 0, 0)
        pill:SetFrameLevel(card:GetFrameLevel() + 5)
    end

    if compact then
        CreateIconWell(card, T, data.icon, 30, 14, -34)
        Text(card, T, "GameFontDisableSmall", data.meta, T.colors.coreHot or T.colors.accent, "TOPLEFT", 56, -12, nil, "LEFT")
            :SetPoint("RIGHT", card, "RIGHT", -16, 0)
        Text(card, T, "GameFontNormal", data.title, T.colors.text, "TOPLEFT", 56, -36, nil, "LEFT")
            :SetPoint("RIGHT", card, "RIGHT", -16, 0)
        Text(card, T, "GameFontHighlightSmall", data.body, T.colors.muted, "TOPLEFT", 56, -56, width - 68, "LEFT")
    else
        local timing = Text(card, T, "GameFontDisableSmall", data.timing, T.colors.muted, "TOPRIGHT", -16, -16, nil, "RIGHT")
        Text(card, T, "GameFontDisableSmall", data.meta, T.colors.coreHot or T.colors.accent, "TOPLEFT", 16, -16, nil, "LEFT")
            :SetPoint("RIGHT", timing, "LEFT", -8, 0)
        CreateIconWell(card, T, data.icon, 34, 16, -42)
        Text(card, T, "GameFontNormal", data.title, T.colors.text, "TOPLEFT", 16, -88, width - 32, "LEFT")
        Text(card, T, "GameFontHighlightSmall", data.body, T.colors.muted, "TOPLEFT", 16, -112, width - 32, "LEFT")
    end

    RegisterControl(card, data.id, data.title, "action", data.body)
    local tooltipBody = Tr(data.body)
    if data.hint then tooltipBody = tooltipBody .. "\n\n" .. Tr(data.hint) end
    AddTooltip(card, Tr(data.title), tooltipBody)
    if type(T.PlayMotion) == "function" then
        T.PlayMotion(card, "controlFocusIn", { fromAlpha = 0.20, toAlpha = 1, duration = 0.22 })
    end
    return card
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

function M.PromptSkipGuidedSetup(onAccept)
    return M.ShowPrompt("MSUF2_GUIDED_SETUP_SKIP_CONFIRM", {
        text = Tr("Skip Guided Setup? You can start it again from the Dashboard at any time."),
        accept = Tr("Skip Guided Setup"),
        showAlert = true,
        onAccept = onAccept,
    })
end

local function OpenProfileImport(firstLoad, fromUnitFrameSetup)
    -- This scene is a one-time route chooser, not the import workflow itself.
    -- Choosing this route retires the welcome scene; a successful import later
    -- completes the lifecycle, and a cancelled import simply lands on the
    -- normal Dashboard with its own Guided Setup entry point.
    CallLifecycle(firstLoad, "Start", "import")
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
    M.resumeUnitFrameSetupOnImport = fromUnitFrameSetup or nil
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

function M.ExecuteFirstLoadDashboardAction(action)
    action = tostring(action or "")
    local firstLoad = Lifecycle()
    if not firstLoad then return false, Tr("The first-load lifecycle is not available.") end
    local available, unavailableMessage = FirstLoadActionAvailability(firstLoad)
    if not available then return false, unavailableMessage end
    if action == "personalize" then
        if type(M.StartGuidedTour) == "function" then
            local started = M.StartGuidedTour({ source = "first_load", mode = "quick" })
            if started then return true, Tr("Quick Setup started.") end
        end
        CallLifecycle(firstLoad, "Complete", "personalize_fallback")
        InvalidateHomeCache()
        M.SelectPage("uf_player")
        return true, Tr("Opened Player settings.")
    elseif action == "import_profile" then
        OpenProfileImport(firstLoad)
        return true, Tr("Opened safe new-profile import.")
    elseif action == "use_defaults" then
        local installKind = InstallKind(firstLoad, FirstLoadState(firstLoad))
        CallLifecycle(firstLoad, "Complete", installKind == "upgrade" and "current_profile" or "defaults")
        -- Replace the one-time scene immediately with the normal Dashboard.
        -- Rebuilding `home` after the terminal state is persisted guarantees
        -- the cached welcome wrapper cannot survive the defaults choice.
        InvalidateHome()
        return true, installKind == "upgrade"
            and Tr("Continued with the current profile.")
            or Tr("Kept the current/default setup.")
    elseif action == "whats_new" then
        CallLifecycle(firstLoad, "DeferForSession", "changelog")
        if type(M.SetMenuStateValue) == "function" then
            M.SetMenuStateValue("dashboardChangelogOpen", true)
        else
            M.dashboardChangelogOpen = true
        end
        InvalidateHome()
        return true, Tr("Opened the MSUF 6.0 changelog.")
    elseif action == "not_now" then
        CallLifecycle(firstLoad, "DeferForSession", "not_now")
        InvalidateHomeCache()
        CloseMenu()
        return true, Tr("Closed the first-time setup. Start Guided Setup from the Dashboard anytime.")
    elseif action == "skip_guided_setup" then
        if BlockedByCombat() then return false end
        M.PromptSkipGuidedSetup(function()
            if BlockedByCombat() or not FirstLoadActionAvailability(firstLoad) then return end
            CallLifecycle(firstLoad, "Dismiss", "skip_guided_setup")
            InvalidateHome()
        end)
        return true
    elseif action == "full_settings" then
        CallLifecycle(firstLoad, "Dismiss", "full_settings")
        InvalidateHome()
        return true, Tr("Opened the full MSUF settings.")
    end
    return false, Tr("Unknown first-load action.")
end

local function ActionRunner(action)
    return function() M.ExecuteFirstLoadDashboardAction(action) end
end

local FIRST_LOAD_VIRTUAL_ACTIONS = {
    { suffix = "personalize", label = "Personalize with guided setup" },
    { suffix = "import_profile", label = "Import a profile" },
    { suffix = "use_defaults", label = "Use the current defaults" },
    { suffix = "whats_new", label = "What is new in 6.0" },
    { suffix = "not_now", label = "Not now" },
    { suffix = "full_settings", label = "Open full settings" },
    { suffix = "skip_guided_setup", label = "Skip Guided Setup" },
}

local function FirstLoadVirtualSetter(suffix)
    return function()
        local ok, message = M.ExecuteFirstLoadDashboardAction(suffix)
        if ok ~= true then error(message or Tr("First-load action failed."), 2) end
        return true, message
    end
end

local function RegisterFirstLoadVirtualControls()
    for i = 1, #FIRST_LOAD_VIRTUAL_ACTIONS do
        local spec = FIRST_LOAD_VIRTUAL_ACTIONS[i]
        local suffix = spec.suffix
        local identity = "home.first_load_6." .. suffix
        M.RegisterVirtualRuntimeControl({
            controlId = "menu2." .. identity,
            identityKey = identity,
            controlPath = identity:gsub("%.", "/"),
            pageKey = "home",
            classification = "action",
            actionKey = "first_load." .. suffix,
            label = Tr(spec.label),
            kind = "button",
            historyMode = "none",
            command = {
                kind = "button",
                actionKey = "first_load." .. suffix,
                historyMode = "none",
                blockCombat = BlockedByCombat,
                set = FirstLoadVirtualSetter(suffix),
            },
        }, "first-load-virtual")
    end
    return true
end

RegisterFirstLoadVirtualControls()

local function CreateFooterButtons(scene, T, contentWidth, footerTop, compact)
    local footerButtons = {
        { "What is new in 6.0", 132, ActionRunner("whats_new"), "whats_new" },
        { "Not now", 74, ActionRunner("not_now"), "not_now" },
        { "Open full settings", 126, ActionRunner("full_settings"), "full_settings" },
        { "Skip Guided Setup", 168, ActionRunner("skip_guided_setup"), "skip_guided_setup" },
    }
    local footerHeight
    if compact then
        local buttonWidth = min(220, contentWidth)
        for i = 1, #footerButtons do
            local item = footerButtons[i]
            local y = footerTop - (i - 1) * 32
            CreateFooterButton(scene, T, item[1], "TOP", 0, y, buttonWidth, item[3], item[4])
        end
        footerHeight = (#footerButtons - 1) * 32 + 24
    else
        local total = (#footerButtons - 1) * 8
        for i = 1, #footerButtons do total = total + footerButtons[i][2] end
        local x = -floor(total / 2)
        for i = 1, #footerButtons do
            local item = footerButtons[i]
            CreateFooterButton(scene, T, item[1], "TOPLEFT", x, footerTop, item[2], item[3], item[4])
            x = x + item[2] + 8
        end
        footerHeight = 24
    end
    return footerHeight
end

local setupRequested, chosenPreset, suggested = false, nil, false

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
        chosenPreset, suggested = "current", false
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

local function CompleteSetup()
    chosenPreset, suggested = "current", false
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Complete", "unitframes") end
end

local function ContinueUnitFrameSetup(choices, withSuite)
    if BlockedByCombat() then return end
    local choice
    for _, preset in ipairs(choices) do
        if preset.value == chosenPreset then
            choice = preset
            break
        end
    end
    if not choice then
        M.ShowStatusFeedback(Tr("Import failed."), "danger", 3)
        return
    end
    local link = MSUF.SuiteLink
    -- A recommendation is provisional. The installer can still change the whole layout.
    if suggested and withSuite and choice.key and link.CanPreviewSetup() then
        if not link.OpenInstaller(choice.key, { onBack = M.OpenUnitFrameSetup, onInstall = CompleteSetup }) then
            M.ShowStatusFeedback(Tr("Suite setup unavailable"), "danger", 3)
            return
        end
    else
        if choice.name and ApplySetupPreset(choice) ~= true then
            M.ShowStatusFeedback(Tr("Import failed."), "danger", 3)
            return
        end
        CompleteSetup()
        if withSuite and not link.ContinueSetup(M.OpenUnitFrameSetup, choice.key) then
            M.ShowStatusFeedback(Tr("Suite setup unavailable"), "danger", 3)
            return
        end
    end
    setupRequested = false
    if withSuite then
        InvalidateHomeCache()
        CloseMenu()
    else
        InvalidateHome()
    end
end

local function LeaveUnitFrameSetup()
    setupRequested, chosenPreset, suggested = false, nil, false
    local firstLoad = Lifecycle()
    if firstLoad and not firstLoad:IsTerminal() then CallLifecycle(firstLoad, "Dismiss", "full_settings") end
    InvalidateHome()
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
    local choices, withSuite = SetupChoices()
    Text(scene, T, "GameFontNormalLarge", "Unitframes", T.colors.text, "TOPLEFT", 20, -18, width - 98, "LEFT")
    if withSuite then
        Text(scene, T, "GameFontHighlightSmall", "1 / 2", T.colors.muted, "TOPRIGHT", -20, -23, 58, "RIGHT")
    end
    local body = Text(scene, T, "GameFontHighlight", "Choose a unitframe preset or import a community profile from Wago.",
        T.colors.muted, "TOPLEFT", 20, -54, width - 40, "LEFT")
    local y = -64 - max(18, body:GetStringHeight() or 18)
    scene._msuf2ContentX, scene._msuf2CursorY = 20, y
    local picker = W.Dropdown(scene, "Preset", choices, min(360, width - 40))
    picker:SetValue(chosenPreset)
    picker:SetOnValueChanged(function(value) chosenPreset, suggested = value, false end)

    y = y - 54
    local hint = Text(scene, T, "GameFontHighlightSmall", "Presets are saved as new profiles.",
        T.colors.muted, "TOPLEFT", 20, y, width - 40, "LEFT")
    y = y - max(22, hint:GetStringHeight() or 22) - 12
    local buttonWidth = min(225, floor((width - 50) / 2))
    CreateFooterButton(scene, T, "Wago Profiles", "TOPLEFT", 20 - width / 2, y, buttonWidth,
        BrowseSetupProfiles, "setup_wago")
    CreateFooterButton(scene, T, "Import a profile", "TOPLEFT", 30 - width / 2 + buttonWidth, y, buttonWidth,
        function() OpenProfileImport(Lifecycle(), true) end, "setup_import")
    CreateFooterButton(scene, T, "Guided Setup", "TOPLEFT", 20 - width / 2, y - 36, buttonWidth,
        M.StartSetupWalkthrough, "setup_walkthrough")
    CreateFooterButton(scene, T, "Open full settings", "TOPLEFT", 30 - width / 2 + buttonWidth, y - 36, buttonWidth,
        LeaveUnitFrameSetup, "setup_leave")
    local nextButton = CreateFooterButton(scene, T, withSuite and "Continue to Suite" or "Done",
        "TOPRIGHT", width / 2 - 20, y - 86, min(270, width - 40),
        function() ContinueUnitFrameSetup(choices, withSuite) end, "setup_continue")
    nextButton:SetHeight(32)
    if T.ApplyNeonEdge then T.ApplyNeonEdge(nextButton, "ambient", { variant = "card" }) end
    local height = -y + 136
    scene:SetHeight(height)
    ctx:SetContentHeight(height + 36)
    return true
end

function M.BuildFirstLoadDashboardScene(ctx)
    RegisterFirstLoadVirtualControls()
    local firstLoad = Lifecycle()
    local pending = firstLoad and ShouldShow(firstLoad)
    if setupRequested or (pending and InstallKind(firstLoad, FirstLoadState(firstLoad)) == "fresh") then
        return BuildUnitFrameSetup(ctx)
    end
    if not pending then return false end
    local T, W = M.Theme, M.Widgets
    if not (ctx and ctx.wrapper and T and W and type(T.Panel) == "function" and type(T.Font) == "function" and type(T.Button) == "function") then
        return false
    end

    local state = FirstLoadState(firstLoad)
    local installKind = InstallKind(firstLoad, state)
    local profileName = ActiveProfileName()
    local width = max(320, tonumber(ctx.width) or 760)
    local sceneX, sceneTop = 12, -12
    local sceneWidth = max(288, width - sceneX)
    local contentWidth = min(720, max(280, sceneWidth - 40))
    local compact = contentWidth < 660
    local scene = M.Widgets.OnboardingScene(ctx.wrapper, T, sceneX, sceneTop, sceneWidth, compact and 290 or 340)

    local markSize = compact and 60 or 72
    local markTop = compact and -24 or -34
    local welcomeMark = CreateWelcomeMark(scene, T, markSize, markTop)
    if type(T.PlayMotion) == "function" then
        T.PlayMotion(welcomeMark, "controlFocusIn", { fromAlpha = 0.18, toAlpha = 1, duration = 0.24 })
    end

    local versionTop = compact and -96 or -126
    local kicker = installKind == "upgrade" and "UPGRADED TO MSUF 6.0" or "FIRST START \194\183 MSUF 6.0"
    CreateVersionRow(scene, T, kicker, contentWidth, versionTop)

    local titleTop = compact and -130 or -160
    local titleText = installKind == "upgrade"
        and format(Tr("Welcome back, %s"), PlayerDisplayName())
        or format(Tr("Welcome, %s"), PlayerDisplayName())
    local title = Text(scene, T, "GameFontNormalHuge", titleText, T.colors.title or T.colors.text, "TOP", 0, titleTop, contentWidth, "CENTER")
    if type(T.PlayMotion) == "function" then
        T.PlayMotion(title, "controlFocusIn", { fromAlpha = 0.24, toAlpha = 1, duration = 0.22 })
    end

    local copyTop = compact and -174 or -208
    local copyText = installKind == "upgrade"
        and "Your current frames stay active. Follow the complete guided setup, import a profile safely, or keep playing with your existing setup."
        or "Your frames are ready now. Follow the complete guided setup, import a profile, or start playing with the defaults."
    local copy = type(W.LabelAt) == "function"
        and W.LabelAt(scene, copyText, 0, copyTop, min(700, contentWidth), "GameFontHighlight", T.colors.muted)
        or T.Font(scene, "GameFontHighlight", copyText, T.colors.muted)
    copy:ClearAllPoints()
    copy:SetPoint("TOP", scene, "TOP", 0, copyTop)
    SetTextLayout(copy, min(700, contentWidth), "CENTER")

    local protectionTop = compact and -240 or -278
    local _, protectionHeight = CreateProtectionPanel(scene, T, contentWidth, protectionTop, compact, installKind, profileName)
    local routeTop = protectionTop - protectionHeight - (compact and 18 or 24)
    local cardGap = 12
    local cardHeight = compact and 104 or 154
    local cardWidth = compact and contentWidth or floor((contentWidth - (cardGap * 2)) / 3)

    -- Fresh installs benefit most from the tour; upgraders usually just want
    -- to keep what they have, so the recommendation follows the install kind.
    local recommendGuided = installKind ~= "upgrade"
    local routes = {
        {
            id = "personalize", meta = "QUICK SETUP", timing = "~5 min", icon = "opt_bars",
            recommended = recommendGuided,
            title = "Start Quick Setup",
            body = "Set the essentials first: placement, frame basics, text, auras, and shared style.",
            hint = "You can choose the Complete Tour on the next screen. A restore point is saved first.",
            onClick = ActionRunner("personalize"),
        },
        {
            id = "import_profile", meta = "EXISTING SETUP", timing = "~2 min", icon = "profiles",
            title = "Import a profile",
            body = "Review an import in a new profile before switching to it.",
            hint = "Your current profile stays untouched until you switch.",
            onClick = ActionRunner("import_profile"),
        },
        {
            id = "use_defaults",
            meta = installKind == "upgrade" and "CURRENT PROFILE" or "ZERO SETUP",
            timing = "Instant", icon = "gameplay",
            recommended = not recommendGuided,
            title = installKind == "upgrade" and "Continue with current profile" or "Play with defaults",
            body = installKind == "upgrade"
                and "Close onboarding and keep your current profile exactly as it is."
                or "Close onboarding without applying or resetting anything.",
            hint = "You can change everything later in the full settings.",
            onClick = ActionRunner("use_defaults"),
        },
    }
    for i = 1, #routes do
        local x = compact and floor((sceneWidth - cardWidth) / 2)
            or floor((sceneWidth - contentWidth) / 2) + ((i - 1) * (cardWidth + cardGap))
        local top = compact and (routeTop - ((i - 1) * (cardHeight + cardGap))) or routeTop
        CreateRouteCard(scene, T, routes[i], x, top, cardWidth, cardHeight, compact)
    end

    local routeGridHeight = compact and ((cardHeight * 3) + (cardGap * 2)) or cardHeight
    local footerTop = routeTop - routeGridHeight - 18
    local footerHeight = CreateFooterButtons(scene, T, contentWidth, footerTop, compact)

    local footnoteTop = footerTop - footerHeight - 14
    local footnoteText = installKind == "upgrade"
        and format(Tr("Profile: %s - Current setup stays active. Guided Setup saves a restore point."), profileName)
        or format(Tr("Profile: %s - No changes yet. Guided Setup saves a restore point."), profileName)
    Text(scene, T, "GameFontDisableSmall", footnoteText, T.colors.dim, "TOP", 0, footnoteTop, contentWidth, "CENTER")

    -- Closing the window without a choice keeps the scene armed; say so instead
    -- of surprising the player when it comes back after the next open.
    local hintTop = footnoteTop - 18
    Text(scene, T, "GameFontDisableSmall", "Pick any option to continue - this page will not show again.", T.colors.dim,
        "TOP", 0, hintTop, contentWidth, "CENTER")

    local sceneHeight = math.abs(hintTop) + 36
    scene:SetHeight(sceneHeight)
    ctx:SetContentHeight(sceneHeight + math.abs(sceneTop) + 24)
    return true
end
