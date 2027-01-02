-- Frame setup on first launch and from the Dashboard. Standalone installs apply the selected frame profile directly.
--
-- Install classification and lifecycle persistence stay in MSUF.FirstLoad6.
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
    -- The search offers the controls of the scene the dashboard builds next.
    M.InvalidateSearchProvider()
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

local function CreateFooterButton(parent, T, label, point, x, top, width, onClick, id, primary)
    local button = T.Button(parent, label, width, 28, primary and { role = "primary" } or nil)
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
-- shelved: the choices of a full setup the player left for the presets, until it opens again.
local castChoice, partyChoice, quickStep, fullStep, details, shelved, combatHooked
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
    fullStep, details, shelved = nil, nil, nil
    chosenPreset, previewLayout, unitStyle, groupStyle, suggested = preset, nil, "profile", "profile", false
end

local function FreeProfileName(base)
    local name, index, taken = base, 2, {}
    for _, existing in ipairs(MSUF.Require("MSUF_GetAllProfiles", FILE)()) do taken[existing] = true end
    while taken[name] do name, index = base .. " " .. index, index + 1 end
    return name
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
    if (M.profileImportNewName or "") == "" then M.profileImportNewName = FreeProfileName(Tr("Imported profile")) end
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
    local name = FreeProfileName(preset.name)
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
    MSUF.PlaySetupSound("done")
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
            -- Only named presets start the short flow. Suite reviews changes to an existing profile.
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

function M.ResumeUnitFrameSetupAfterImport()
    if not M.resumeUnitFrameSetupOnImport then return end
    -- Without the Suite no step is left.
    if not MSUF.SuiteLink.CanContinueSetup() then return LeaveUnitFrameSetup() end
    ResetChoices("current")
    M.OpenUnitFrameSetup()
end

local function BrowseSetupProfiles()
    MSUF.Require("MSUF_ShowCopyLink", FILE)("Wago MSUF Profiles", "https://wago.io/search/imports/wow/msuf")
end

-- The scene's own measures: free sides, the preset list, the space between its parts.
local PAD, LIST, GAP, ROW = 20, 196, 12, 26
local STYLE_NAMES = {}
for _, style in ipairs(STYLES) do STYLE_NAMES[style.value] = style.label end

-- The color tiles of the frame editors. "Profile colors" shows the mode the chosen preset brings along.
local function BuildColorChoices(scene, width, top, own, repaint)
    local tiles = M.EditorTiles
    local function Choice(title, y, value, set)
        Text(scene, M.Theme, "GameFontHighlightSmall", title, M.Theme.colors.title, "TOPLEFT", PAD, y, width, "LEFT")
        local row = CreateFrame("Frame", nil, scene)
        row:SetPoint("TOPLEFT", scene, "TOPLEFT", PAD, y - 14)
        row:SetWidth(width)
        local choice = tiles.Choices({ cols = width >= 490 and 5 or 2, height = 56, names = STYLE_NAMES, paint = function(tile, mode)
            -- The colors of the chosen preset, not the active profile's. The setup writes its own gradient.
            local look = own[title] and own[title][mode]
            tiles.PaintMode(tile, look and look.mode or mode, nil, look or mode == "gradient" and GRADIENT or nil)
        end })(row, "segment", title, { values = STYLES }, width)
        choice:SetValue(value)
        choice:SetOnValueChanged(function(picked)
            choice:SetValue(picked)
            set(picked)
            if repaint then repaint() end
        end)
        return y - 14 - row:GetHeight() - GAP, choice
    end
    local y, units, groups = top
    y, units = Choice("Unit frame colors", y, unitStyle, function(value) unitStyle = value end)
    y, groups = Choice("Group frame colors", y, groupStyle, function(value) groupStyle = value end)
    return y, units, groups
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

-- A compiled health bar in the words of the color tiles.
local function Look(health)
    local look = { mode = health.gradientPreset or health.mode }
    for channel, field in pairs({ R = "r", G = "g", B = "b" }) do
        look["darkBar" .. channel], look["unifiedBar" .. channel] = health[field], health[field]
        for _, stop in ipairs({ "Low", "Mid", "High" }) do
            look["healthGradient" .. stop .. channel] = health["gradient" .. stop .. channel]
        end
    end
    return look
end

-- How a draft's frames look with their own colors and with the modes that take their color from the profile.
local function OwnLooks(db)
    local player, party, units, groups = db.player or {}, db.gf_party or {}, {}, {}
    db.player = player
    local unit, group = player.healthColorMode, party.gfBarMode
    for _, mode in ipairs({ "dark", "unified", "profile" }) do
        player.healthColorMode, party.gfBarMode = mode, mode
        if mode == "profile" then player.healthColorMode, party.gfBarMode = unit, group end
        units[mode] = Look(MSUF.UF.Config.CompileSpec("player", {}, true, db).health)
        groups[mode] = Look(MSUF.GF.CompileSpecFromConf("party", party, nil, db.general).health)
    end
    return units, groups
end

local function Prepare(item, own)
    local db = Draft(item)
    if not (db and db.general) then return db end
    if own then own["Unit frame colors"], own["Group frame colors"] = OwnLooks(db) end
    PaintChoices(db, unitStyle, groupStyle)
    return db
end

local function TryPreset(choices, picker, suite, repaint)
    M.OpenSetupPreview(choices, chosenPreset, suite, function(item) return Prepare(item) end, function(item)
        if chosenPreset ~= item.value then
            chosenPreset, previewLayout, suggested = item.value, nil, false
            if picker then picker:SetValue(chosenPreset) end
        end
        repaint()
    end, repaint)
end

-- Keep this cached page inside the narrowest desktop content area.
local SCENE_MAX_WIDTH = 612
local Pixel = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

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
    fullStep, details = 1, { fields = shelved and shelved.fields or {}, cast = castChoice, party = partyChoice }
    if shelved then
        -- They count until the player picks something else in the quick setup.
        if castChoice == shelved.quickCast then castChoice = shelved.cast end
        if partyChoice == shelved.quickParty then partyChoice = shelved.party end
    end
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

-- The rows are placed for the width the setup opened with: a narrower window scales the scene instead of cutting it off.
local function FitScene(ctx, scene, width, height, margin)
    scene:SetHeight(height)
    local function Fit()
        local scale = min(1, max(280, (ctx.width or 760) - 24) / width)
        scene:SetWidth(width)
        scene:SetScale(scale)
        ctx:SetContentHeight(height * scale + margin)
    end
    Fit()
    ctx:AddResizeCallback(Fit)
end

local function FrameDetails(ctx, scene, width, choices, withSuite)
    local T, page = M.Theme, DETAILS[fullStep]
    local inner, left = width - 40, 20 - width / 2
    local half = floor((inner - 10) / 2)
    Text(scene, T, "GameFontNormalLarge", page[1], T.colors.text, "TOPLEFT", 20, -18, inner - 64, "LEFT")
    Text(scene, T, "GameFontHighlight", fullStep .. " / " .. #DETAILS, T.colors.muted, "TOPRIGHT", -20, -20, 64, "RIGHT")
    local name = Text(scene, T, "GameFontHighlight", "", T.colors.muted, "TOPLEFT", 20, -52, inner, "LEFT")
    local own, units, groups = {}, nil, nil
    local function ShowPreset()
        for _, item in ipairs(choices) do
            if item.value == chosenPreset then
                name:SetText(item.label)
                -- "Profile colors" looks like this preset.
                if fullStep == #DETAILS then Prepare(item, own) end
            end
        end
        if units then
            units:SetValue(unitStyle)
            groups:SetValue(groupStyle)
        end
    end
    ShowPreset()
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
        y, units, groups = BuildColorChoices(scene, inner, y, own)
    end
    local note = withSuite and fullStep == #DETAILS and "Save frames first, then choose Suite modules."
        or "Preview only. Nothing is saved."
    local hint = Text(scene, T, "GameFontHighlightSmall", note, T.colors.muted, "TOPLEFT", 20, y, inner, "LEFT")
    y = y - max(26, hint:GetStringHeight() or 0) - 8
    CreateFooterButton(scene, T, "Try on", "TOPLEFT", left, y, inner,
        function() TryPreset(choices, nil, withSuite, ShowPreset) end, "setup_try")
    y = y - 40
    CreateFooterButton(scene, T, "Back", "TOPLEFT", left, y, half, function()
        if fullStep == 1 then
            -- The presets show the colors, but not these choices: they wait for the next look at them.
            shelved = { fields = details.fields, cast = castChoice, party = partyChoice,
                quickCast = details.cast, quickParty = details.party }
            castChoice, partyChoice, fullStep, details = details.cast, details.party, nil, nil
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
    FitScene(ctx, scene, width, 52 - y, 36)
    return true
end

-- Every choice as a row of its own; a click shows it in the preview. Hovering paints the row only.
-- These keys are shared by the standalone frames and the optional Suite catalog.
-- Keep the catalog order intact for the fitting room and the profile hand-off.
local STARTS = {
    { "preMidnight", "Just get started" }, { "blizzard", "Familiar WoW layout" },
    { "cinematic", "More room to explore" }, { "wayfarer", "Classic RPG style" },
}

local function SuggestPresets(list, byKey, width)
    for _, spec in ipairs(STARTS) do if not byKey[spec[1]] then return end end
    -- Older Suite catalogs may contain only a subset. Keep room for the two-line captions.
    list:SetHeight(max(list:GetHeight(), 4 * 76 - 2))
    local height = floor((list:GetHeight() + 2) / #STARTS)
    list.suggestions = {}
    for index, spec in ipairs(STARTS) do
        local item = byKey[spec[1]]
        local button = M.Theme.Button(list, spec[2], width, height - 6, { noSearch = true, history = false })
        button.presetKey, button.value = item.key, item.value
        button:SetPoint("TOPLEFT", list, "TOPLEFT", 0, (1 - index) * height)
        local label, recommended = button._msuf2Label, item.key == "preMidnight"
        local lift = recommended and 20 or 9
        label:ClearAllPoints()
        label:SetPoint("LEFT", button, "LEFT", 12, lift)
        label:SetPoint("RIGHT", button, "RIGHT", -12, lift)
        local name = Text(button, M.Theme, "GameFontHighlightSmall", "", M.Theme.colors.muted, "LEFT", 12, lift - 19, width - 24, "LEFT")
        M.Theme.SetTranslatedText(name, item.name)
        if recommended then
            button.recommendation = Text(button, M.Theme, "GameFontHighlightSmall", "Recommended",
                M.Theme.colors.text, "LEFT", 12, -18, width - 24, "LEFT")
        end
        button:SetScript("OnClick", function() list._msuf2OnValueChanged(item.value) end)
        list.suggestions[index] = button
    end
    local toggle = M.Theme.Button(list, "", width, 30, { noSearch = true, history = false })
    toggle:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -list:GetHeight() - 4)
    list:SetHeight(list:GetHeight() + 34)
    list.toggle = toggle
    function list:ShowAll(all)
        self.all = all
        for _, row in ipairs(self.rows) do row:SetShown(all) end
        for _, button in ipairs(self.suggestions) do button:SetShown(not all) end
        toggle._msuf2Label:SetText(all and "Back to suggestions" or "All presets")
    end
    toggle:SetScript("OnClick", function() list:ShowAll(not list.all) end)
end

local function PresetList(scene, choices, y, width)
    local list = CreateFrame("Frame", nil, scene)
    list:SetPoint("TOPLEFT", scene, "TOPLEFT", PAD, y)
    list:SetSize(width, #choices * ROW - 2)
    list._msuf2Title = Text(list, M.Theme, "GameFontHighlightSmall", "Preset", M.Theme.colors.text, "TOPLEFT", 0, 0)
    list._msuf2Title:Hide()
    local byKey = {}
    list.values, list.rows = choices, {}
    for index, item in ipairs(choices) do
        if item.key then byKey[item.key] = item end
        local row = M.Theme.Button(list, "", width, ROW - 2, { noSearch = true, history = false })
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, (1 - index) * ROW)
        row._msuf2Label:SetWordWrap(false)
        -- Preset and profile names are display values, never menu search entries.
        M.Theme.SetTranslatedText(row._msuf2Label, item.label)
        row:SetScript("OnClick", function() list._msuf2OnValueChanged(item.value) end)
        list.rows[index] = row
    end
    SuggestPresets(list, byKey, width)
    function list:GetValue() return self.value end
    function list:SetValue(value)
        self.value = value
        for index, item in ipairs(choices) do self.rows[index]:SetActive(item.value == value) end
        if self.suggestions then
            local found = false
            for _, button in ipairs(self.suggestions) do
                button:SetActive(button.value == value)
                if button.value == value then found = true end
            end
            if self.all == nil or not found then self:ShowAll(not found) end
        end
    end
    return list
end

-- The live preview at the page's own size, the chosen preset's name and the full-screen look below it.
local function PresetPreview(scene, x, y, width, choices, suite)
    local canvas = Pixel(CreateFrame("Frame", nil, scene))
    canvas:SetPoint("TOPLEFT", scene, "TOPLEFT", x, y)
    canvas:SetSize(width, floor(width * 9 / 16))
    canvas:SetClipsChildren(true)
    canvas.setupWindow, scene.canvas = scene, canvas
    local T, below = M.Theme, y - canvas:GetHeight() - 8
    local unavailable = Text(canvas, T, "GameFontHighlight", "Import failed.", T.colors.muted, "CENTER", 0, 0, width - 24, "CENTER")
    unavailable:Hide()
    local name = Text(scene, T, "GameFontNormal", "", T.colors.title, "TOPLEFT", x, below, width - 142, "LEFT")
    Text(scene, T, "GameFontHighlightSmall", "Preview only. Nothing is saved.", T.colors.muted, "TOPLEFT", x, below - 16, width - 142, "LEFT")
    local byKey, own = {}, {}
    for _, item in ipairs(choices) do byKey[item.value] = item end
    if not byKey[chosenPreset] then chosenPreset, previewLayout, suggested = "current", nil, false end
    local function Repaint()
        if not canvas:IsVisible() or not MSUF.Lifecycle.Bound or MSUF.Util.InCombat() or M.setupPreviewKey then return end
        local item = byKey[chosenPreset]
        local db = Prepare(item, scene.units and own)
        local modules = suite and item.key and M.SetupModulePreview(item.key, UIParent:GetWidth(), UIParent:GetHeight()) or nil
        if modules and item.samples then item.samples.FromPreset(modules, item) end
        unavailable:SetShown(not M.RenderSetupPreview(canvas, db, modules, Repaint, item.standalone))
        name:SetText(item.label)
        if scene.units then
            scene.units:SetValue(unitStyle)
            scene.groups:SetValue(groupStyle)
        end
        if scene.quick then scene.quick:SetEnabled(item.key ~= nil) end
    end
    CreateFooterButton(scene, T, "Try on", "TOPRIGHT", x + width - scene:GetWidth() / 2, below, 130,
        function() TryPreset(choices, scene.picker, suite, Repaint) end, "setup_try")
    canvas:SetScript("OnShow", Repaint)
    return Repaint, own, below - 32
end

-- One row of equal buttons, or as many rows as their captions need.
local function SetupButtons(scene, y, inner, specs)
    local columns = min(#specs, max(1, floor((inner + 8) / 140)))
    local width = (inner - 8 * (columns - 1)) / columns
    for index, spec in ipairs(specs) do
        local column, line = (index - 1) % columns, floor((index - 1) / columns)
        local button = CreateFooterButton(scene, M.Theme, spec[1], "TOPLEFT",
            PAD + column * (width + 8) - scene:GetWidth() / 2, y - line * 36, width, spec[3], spec[2], spec.primary)
        if spec.quick then scene.quick = button end
    end
    return y - math.ceil(#specs / columns) * 36
end

local function SetupShown()
    MSUF.SetFrameSetupVisible(true)
    MSUF.PlaySetupSound()
end

local function SetupHidden()
    MSUF.SetFrameSetupVisible(false)
end

-- A fight closes the menu but is no answer: the unfinished first setup, or its import, opens again after it.
-- One the player opened, also after a reload, is a page like any other and stays closed.
local function ReturnAfterCombat()
    local import = M.resumeUnitFrameSetupOnImport and M.OpenSetupImport or nil
    if not (import or M.activeKey == "home") or not MSUF.Util.InCombat() or not Lifecycle():IsFirstRunPending() then return end
    MSUF.EventBus:Register("PLAYER_REGEN_ENABLED", "MSUF_FIRST_SETUP_RETURN", function()
        if not M.frame:IsShown() then MSUF.OpenOptionsFromLauncher("home", import) end
    end, nil, true)
end

local function BuildUnitFrameSetup(ctx)
    local automatic = not setupRequested or quickStep ~= nil
    if not combatHooked then
        combatHooked = true
        M.frame:HookScript("OnHide", ReturnAfterCombat)
    end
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
    local guided = automatic and not withSuite and FirstSetup(first)
        and first.installReason ~= "debug_forced_fresh"
    if guided then quickStep = quickStep or 1 end
    -- Text keeps its size at every menu width: a narrow page stacks the list over the preview.
    local width = min(940, available)
    local inner, wide, colorStep = width - 2 * PAD, width >= 560, guided and quickStep == 2
    scene:SetWidth(width)
    local title = colorStep and "Colors" or "Which layout suits you?"
    Text(scene, T, "GameFontNormalLarge", title, T.colors.title, "TOPLEFT", PAD, -18, inner - (guided and 64 or 0), "LEFT")
    if guided then Text(scene, T, "GameFontHighlight", quickStep .. " / 2", T.colors.muted, "TOPRIGHT", -PAD, -20, 64, "RIGHT") end
    -- With the color tiles below it, the preview leaves them room on the first screen.
    local colors = not guided or colorStep
    local column, y = wide and max(LIST, inner - GAP - (colors and 520 or 588)) or inner, -52
    local repaint
    local function Repaint() repaint() end
    if colorStep then
        y = SetupFeatures(scene, column + 2 * PAD, y, Repaint)
    else
        scene.picker = PresetList(scene, choices, y, column)
        y = y - scene.picker:GetHeight() - GAP
    end
    local own, below
    repaint, own, below = PresetPreview(scene, wide and PAD + column + GAP or PAD, wide and -52 or y,
        wide and inner - column - GAP or inner, choices, withSuite)
    if scene.picker then
        scene.picker:SetValue(chosenPreset)
        scene.picker._msuf2OnValueChanged = function(value)
            chosenPreset, previewLayout, suggested = value, nil, false
            scene.picker:SetValue(value)
            repaint()
        end
    end
    y = min(y, below - GAP)
    if colors then y, scene.units, scene.groups = BuildColorChoices(scene, inner, y, own, Repaint) end
    local notice = guided and not colorStep and MSUF.FirstLoad6.FrameNotice()
    if notice then
        local text = Text(scene, T, "GameFontHighlight", notice, T.colors.text, "TOPLEFT", PAD, y, inner, "LEFT")
        y = y - (text:GetStringHeight() or 0) - GAP
    end
    local shownProfile = ActiveProfileName()
    M.TrackRefresh(ctx, function()
        local active = ActiveProfileName()
        if active == shownProfile then return end
        shownProfile = active
        choices[1].label = Tr("Current profile") .. "  -  " .. active
        if scene.picker then T.SetTranslatedText(scene.picker.rows[1]._msuf2Label, choices[1].label) end
        repaint()
    end)
    local function Step(step)
        quickStep = step
        InvalidateHome()
    end
    if colorStep then
        y = SetupButtons(scene, y, inner, { { "Back", "setup_back", function() Step(1) end },
            { "Apply and reload", "setup_continue", function() FinishUnitFrameSetup(choices) end, primary = true } })
    elseif guided then
        y = SetupButtons(scene, y, inner, { { "Full setup", "setup_full", StartDetails },
            { "Quick setup", "setup_next", function() Step(2) end, primary = true } })
    elseif withPreview then
        y = SetupButtons(scene, y, inner, { { "Customize frames", "setup_details", StartDetails },
            { "Full setup", "setup_full_layout", function() PreviewFullLayout(choices) end },
            { "Quick setup", "setup_quick", function() PreviewFullLayout(choices, true) end, primary = true, quick = true } })
    else
        y = SetupButtons(scene, y, inner, { { "Full setup", "setup_full", StartDetails },
            { withSuite and "Continue with these frames" or "Apply and reload", "setup_continue",
                function() ContinueUnitFrameSetup(choices, withSuite) end, primary = true } })
    end
    if not colorStep then
        y = SetupButtons(scene, y, inner, { { "Import a profile", "setup_import", M.OpenSetupImport },
            { "Wago Profiles", "setup_wago", BrowseSetupProfiles },
            { guided and "Skip" or "Open full settings", "setup_leave", LeaveUnitFrameSetup } })
    end
    FitScene(ctx, scene, width, GAP - y, 24)
    repaint()
    return true
end

-- The setup stands in for every dashboard card while it is shown.
function M.DashboardShowsSetup()
    return setupRequested or ShouldShow(Lifecycle())
end
function M.BuildFirstLoadDashboardScene(ctx)
    if M.DashboardShowsSetup() then return BuildUnitFrameSetup(ctx) end
    return false
end
