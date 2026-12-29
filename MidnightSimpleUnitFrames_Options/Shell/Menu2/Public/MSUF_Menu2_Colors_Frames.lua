-- Colors page: Frames sections (bar gradients, background tint, global coloring, unit, bar, castbar, highlight and
-- combat feedback colors) and the painter categories, over the Frames model (Model/MSUF_Menu2_Model_Colors_Frames.lua).
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AdvancedColorsParts
local ApiCall = Parts.ApiCall
local ApiRGB = Parts.ApiRGB
local ApiValue = Parts.ApiValue
-- The frozen J5.Colors.CastbarMode / CastbarEnabled setters (tools/tests/menu_schema_setter_legacy.lua) run at their
-- marked write sites below and name this apply.
local ApplyCastbarColors = Parts.ApplyCastbarColors
local ApplyColors = Parts.ApplyColors
local ApplyGameplayColors = Parts.ApplyGameplayColors
local ApplyUnitframeColorWithReload = Parts.ApplyUnitframeColorWithReload
local BAR_MODE_CARDS = Parts.BAR_MODE_CARDS
local BossHighlightRow = Parts.BossHighlightRow
local Build = Parts.Build
local ButtonAt = Parts.ButtonAt
local COLOR_DATA = Parts.COLOR_DATA
local ClearRGB = Parts.ClearRGB
local ColorAPI = Parts.ColorAPI
local ColorValueAt = Parts.ColorValueAt
local ColorsSection = Parts.ColorsSection
local CurrentBarsScope = Parts.CurrentBarsScope
local DB = Parts.DB
local G = Parts.G
local GP = Parts.GP
local GRADIENT_RESET = Parts.GRADIENT_RESET
local Gameplay = Parts.Gameplay
local GradientColorRow = Parts.GradientColorRow
local HEALTH_FX_COLOR_ROWS = Parts.HEALTH_FX_COLOR_ROWS
local LabelAt = Parts.LabelAt
local LaterColorsSection = Parts.LaterColorsSection
local Meta = Parts.Meta
local MoveWidget = Parts.MoveWidget
local NormalizeScopeKey = Parts.NormalizeScopeKey
local Owned = Parts.Owned
local RegisterControl = Parts.RegisterControl
local ResetAt = Parts.ResetAt
local ResetGradientColors = Parts.ResetGradientColors
local ResetNPCColors = Parts.ResetNPCColors
local ResetUnitframeColors = Parts.ResetUnitframeColors
local RowColorAt = Parts.RowColorAt
local RowMeta = Parts.RowMeta
local Schema = Parts.Schema
local SavedDefault = Parts.SavedDefault
local SchemaRows = Parts.SchemaRows
local ScopeHasOverride = Parts.ScopeHasOverride
local SetControlEnabled = Parts.SetControlEnabled
local SetControlsEnabled = Parts.SetControlsEnabled
local SetGeneralRGB = Parts.SetGeneralRGB
local SetTableRGB = Parts.SetTableRGB
local SliderAt = Parts.SliderAt
local SwitchAt = Parts.SwitchAt
local T = Parts.T
local TableRGB = Parts.TableRGB
local TrText = Parts.TrText
local UnitColorRows = Parts.UnitColorRows
local ValueDropdownAt = Parts.ValueDropdownAt
local ValueSliderAt = Parts.ValueSliderAt
local ValueSwitchAt = Parts.ValueSwitchAt
local ValueTextPairs = Parts.ValueTextPairs
local ValueToggleAt = Parts.ValueToggleAt
local W = Parts.W
local floor = Parts.floor
local max = Parts.max
local min = Parts.min

-- The swatches and the reset under the scope bar's last row; a narrow section stacks the two swatches.
local function BarGradientRows(scopeBottom, sectionW)
    local colorY, compact = min(-104, scopeBottom - 54), sectionW < 560
    return colorY, compact and (colorY - 86) or (colorY - 44), compact
end
local function PowerGradientX(sectionW) return max(360, floor(sectionW * 0.50)) end
function Build.BarGradients(ctx, b)
    local values = GP.SCOPE_VALUES or {}
    -- The section's body is as wide as the page, up to the form's width (the page builder's rule).
    local plannedW = min(ctx.width or 720, M.formContentMaxWidth or 980)
    local function HasOverride(value) return value ~= "shared" and ScopeHasOverride(value, "hlOverride") end
    local _, plannedResetY = BarGradientRows(W.MeasureScopeOverrideBar(values, { width = plannedW, hasOverride = HasOverride }).bottomY, plannedW)
    return LaterColorsSection(b, "colors_bar_gradients", "Bar gradient colors", 54 - plannedResetY, true, function(section)
        -- A closed section can open at another width than the page was built for.
        local sectionW = section._msuf2Width
        local scopeSpec = { id = Meta("bar_gradient.scope.selector", "ephemeral").controlId,
            kind = "segment", scope = "colors", applyDomain = "selection", scopeOwner = true,
            setting = "general.hpPowerTextSelectedKey", get = CurrentBarsScope, values = values,
            write = { source = G, convert = NormalizeScopeKey,
                after = function()
                    if M.RequestRefresh then M.RequestRefresh(ctx, "bar-gradient-color-scope")
                    elseif M.Refresh then M.Refresh(ctx) end
                end
            } --[[schema setter: J5.Colors.Scope]] }
        scopeSpec.set = Schema.Setter(scopeSpec)
        local scopeBar = W.ScopeOverrideBar(ctx, section, {
            values = values, width = sectionW, getValue = CurrentBarsScope,
            setValue = scopeSpec.set,
            hasOverride = HasOverride,
        })
        RegisterControl(scopeBar, Meta("bar_gradient.scope.selector", "ephemeral"), "Editing:", "segment", values)
        Schema.ScopeOwner(scopeBar, "colors", nil, "general.hpPowerTextSelectedKey")
        Schema.Custom(scopeBar, scopeSpec)
        local colorY, resetY, compact = BarGradientRows(scopeBar._msuf2BottomY, sectionW)
        local hint = W.Text(section, "Health and Power use separate gradient colors. Choosing a color creates a custom Bars override for the selected scope.",
            14, colorY + 28, sectionW - 28, T.colors.muted)
        hint:SetJustifyH("LEFT")
        local powerRow = GradientColorRow("power", { compact and 14 or PowerGradientX(sectionW),
            compact and (colorY - 38) or colorY, compact and 180 or 190, 52 })
        local power = SchemaRows(ctx, section, { GradientColorRow("health", { 14, colorY, compact and 180 or 190, 52 }), powerRow })[powerRow[2]]
        if not compact then
            ctx:AddResizeCallback(function()
                -- The scope bar's own reflow already moved the row down or up.
                local _, _, _, _, y = power._msuf2Title:GetPoint()
                Parts.PlaceColorRow(power, section, PowerGradientX(section._msuf2Width), y, 190)
            end)
        end
        Owned(ButtonAt(section, GRADIENT_RESET.label, 14, resetY, 180, ResetGradientColors, GRADIENT_RESET.path), "barGradients")
        section._msuf2CursorY = resetY
        b:FinishSection(section, 54)
    end)
end

function Build.Background(ctx, b)
    local background = ColorsSection(b, "colors_background", "Bar Background Tint", 384, false)
    LabelAt(background, "Fill and color mode affect only the health background; foreground health coloring stays independent.", 12, -8, 660,
        "GameFontHighlightSmall", T.colors.muted)
    LabelAt(background, "Texture comes from Bars; preview uses Player background opacity multiplied by tint opacity.", 12, -24, 660, "GameFontHighlightSmall",
        T.colors.muted)
    local refreshBackgroundPreview
    -- A mode setter of ColorsBackgroundMode (looked up when it runs) that repaints the preview afterwards.
    local function ThenRefresh(name)
        return function(value)
            M.ColorsBackgroundMode[name](value)
            if refreshBackgroundPreview then refreshBackgroundPreview() end
        end
    end
    ValueDropdownAt(ctx, background, "Background Fill", 12, -46,
        ValueTextPairs "full=Full bar|missing=Missing health only", 300,
        M.ColorsBackgroundMode.GetFill, ThenRefresh("SetFill"), Meta("background.fill_mode"))
    ValueDropdownAt(ctx, background, "Background Color", 340, -46,
        ValueTextPairs "custom=Custom tint|match_health=Match health bar|class=Class color|health_gradient=Health gradient", 320,
        M.ColorsBackgroundMode.GetColor, ThenRefresh("SetColor"), Meta("background.color_mode"))
    local function PreviewWidth() return max(300, min(648, (background._msuf2Width or ctx.width or 720) - 24)) end
    local previewPanel = T.Panel(background, nil, T.colors.panel2 or { 0.014, 0.038, 0.072, 0.92 }, T.colors.borderSoft)
    previewPanel:SetPoint("TOPLEFT", background, "TOPLEFT", 12, -104)
    previewPanel:SetSize(PreviewWidth(), 66)
    local previewLabel = T.Font(previewPanel, "GameFontNormalSmall", "Preview", T.colors.muted)
    previewLabel:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", 12, -8)
    local previewMode = T.Font(previewPanel, "GameFontHighlightSmall", "", T.colors.muted)
    previewMode:SetPoint("TOPRIGHT", previewPanel, "TOPRIGHT", -12, -8)
    previewMode:SetJustifyH("RIGHT")
    local previewTrack = T.Panel(previewPanel, nil, { 0.006, 0.012, 0.024, 1 }, T.colors.borderSoft)
    previewTrack:SetPoint("TOPLEFT", previewPanel, "TOPLEFT", 12, -28)
    previewTrack:SetPoint("TOPRIGHT", previewPanel, "TOPRIGHT", -12, -28)
    previewTrack:SetHeight(22)
    local previewState = { mode = previewMode, healthFraction = .62 }
    previewState.surface = M.PreviewHelpers.NewRuntimeUnitSurface(previewTrack, "player", { hp = .62 })

    local opacityWarning = LabelAt(background,
        "Background opacity is set to 0%.\nColor changes are invisible. Raise the opacity in the tint color picker.",
        12, -222, PreviewWidth(), "GameFontHighlightSmall", T.colors.warning)
    opacityWarning:SetHeight(42)
    ctx:AddResizeCallback(function()
        previewPanel:SetWidth(PreviewWidth())
        opacityWarning:SetWidth(PreviewWidth())
    end)
    local backgroundEntry = background._msuf2CollapsibleEntry
    local warningVisible, warningSummary
    refreshBackgroundPreview = function()
        local _, _, _, alpha = ApiRGB("GetClassBarBgColor", 0, 0, 0)
        local transparent = alpha == 0
        if warningVisible ~= transparent then
            warningVisible = transparent
            opacityWarning:SetShown(transparent)
            if transparent then
                backgroundEntry._msuf2UXSummary = warningSummary
                W.SetCollapsibleSummary(background, TrText("Background opacity is set to 0%."))
                warningSummary = backgroundEntry._msuf2UXSummary
                warningSummary:SetTextColor(T.colors.warning[1], T.colors.warning[2], T.colors.warning[3])
            elseif warningSummary then
                warningSummary:Hide()
                backgroundEntry._msuf2UXSummary = nil
                backgroundEntry._msuf2RefreshLayout()
            end
        end
        if previewPanel.IsVisible and not previewPanel:IsVisible() then return false end
        return M.RefreshHealthBackgroundInlinePreview(previewState)
    end
    local function ApplyBackgroundColorPreview()
        ApplyColors()
        refreshBackgroundPreview()
    end
    Owned(ColorValueAt(ctx, background, "Bar background tint", 12, -188,
        function() return ApiRGB("GetClassBarBgColor", 0, 0, 0) end,
        function(r, g, c, a)
            local nextAlpha = type(a) == "number" and a or nil
            local ok = nextAlpha ~= nil and ApiCall("SetClassBarBgColor", r, g, c, nextAlpha)
                or ApiCall("SetClassBarBgColor", r, g, c)
            if not ok then
                SetGeneralRGB("classBarBg", r, g, c, nextAlpha)
                ApplyColors()
            end
            refreshBackgroundPreview()
        end,
        nil, nil, Meta("general.classBarBg"), SavedDefault("general", "classBarBg", 0, 0, 0)), "unitColors")
    ValueToggleAt(ctx, background, "Custom color in Dark Mode", 12, -280,
        function() return G().darkBgCustomColor == true end,
        { write = { source = G, boolean = true, after = ApplyBackgroundColorPreview
        } --[[schema setter: J5.Colors.DarkBackground]] },
        Meta("background.dark_mode_custom_color"))
    Owned(ButtonAt(background, "Reset to black", 12, -326, 140, function()
        if not ApiCall("ResetClassBarBgColor") then
            ClearRGB(G(), "classBarBg")
            ApplyUnitframeColorWithReload()
        end
        refreshBackgroundPreview()
    end, "background.reset_to_black"), "unitColors")
    if M.TrackCollapsibleRefresh then M.TrackCollapsibleRefresh(ctx, background, refreshBackgroundPreview)
    elseif M.TrackRefresh then M.TrackRefresh(ctx, refreshBackgroundPreview) end
    if ctx.entry then ctx.entry._msuf2HealthBackgroundInlinePreviewRefresh = refreshBackgroundPreview end
end

function Build.Appearance(ctx, b)
    local appearance = ColorsSection(b, "colors_appearance", "Unit frame coloring", 290, true)
    local refreshBarModeControls
    -- The leading mode row retains the canonical Search/input owner.
    local appearanceW = appearance._msuf2Width or ctx.width or 720
    local modeRowW = min(appearanceW, 740) - 24
    local mode, dark, strength, switch = Parts.BAR_MODE, Parts.DARK_TONE, Parts.GRADIENT_STRENGTH, Parts.HEALTH_GRADIENT
    -- The row's own write (the one the editor runs), then this page's controls at once.
    local function SetBarMode(value)
        mode.set(value)
        if refreshBarModeControls then refreshBarModeControls() end
    end
    local modeRow = W.Segment(appearance, mode.label, mode.values, modeRowW)
    MoveWidget(modeRow, appearance, 12, -10, modeRowW)
    local modeMeta = RowMeta(mode)
    Schema.Bind(ctx, modeRow, { id = modeMeta.controlId, kind = mode.kind, labelKey = mode.label, scope = mode.scope,
        applyDomain = mode.domain, settingPath = modeMeta.settingKey, meta = modeMeta, get = mode.get,
            customSetReason = "Writes color channels and coordinates dependent color modes and runtime state.", set = SetBarMode })
    for i = 1, #BAR_MODE_CARDS do
        local btn = modeRow.buttons[i]
        if btn and M.AddTooltip then M.AddTooltip(btn, TrText(BAR_MODE_CARDS[i].title), TrText(BAR_MODE_CARDS[i].desc), { hook = true }) end
    end
    local modeDescLabel = LabelAt(appearance, "", 12, -64, appearanceW - 24, "GameFontHighlightSmall", T.colors.muted)
    local unifiedColor = RowColorAt(ctx, appearance, Parts.UNIFIED_COLOR, 12, -94)
    local darkColor = ValueSliderAt(ctx, appearance, dark.label, 12, -136, dark.range[1], dark.range[2], dark.range[3], 300,
        dark.get, dark.set, Meta(dark.path))
    local gradientStrength = SliderAt(ctx, appearance, strength.label, 360, -94, strength.range[1], strength.range[2],
        strength.range[3], 250, strength.source, strength.key, strength.default, strength.apply, Meta(strength.path))
    M.UsePercentInput(gradientStrength)
    local healthGradient = ValueSwitchAt(ctx, appearance, switch.label, 360, -142, 250, switch.get, function(value)
        switch.set(value)
        if refreshBarModeControls then refreshBarModeControls() end
    end, RowMeta(switch))
    if M.AddTooltip and switch.tip then
        M.AddTooltip(healthGradient, switch.label, switch.tip, { hook = true, labelHit = true })
    end
    modeRow._msuf2RefreshEditorDependents = true
    healthGradient._msuf2RefreshEditorDependents = true
    local gradientStopsLabel = LabelAt(appearance, "Health gradient stops", 12, -190, 220, "GameFontNormalSmall", T.colors.muted)
    local stops = Parts.GRADIENT_STOPS
    local gradientLow = RowColorAt(ctx, appearance, stops[1], 12, -220, 58, 34)
    local gradientMid = RowColorAt(ctx, appearance, stops[2], 170, -220, 58, 34)
    local gradientHigh = RowColorAt(ctx, appearance, stops[3], 328, -220, 58, 34)
    local gradientReset = ResetAt(appearance, Parts.GRADIENT_STOPS_RESET, 486, -220, 150)
    Owned(modeRow, mode.domain)
    -- A pick keeps the mode a frame holds of its own (FrameDefaultsOwn): the note says how many do and leads to their chips in
    -- All frames.
    local ownModes = CreateFrame("Button", nil, modeRow)
    ownModes:SetPoint("TOPRIGHT", modeRow, "TOPRIGHT", 0, 0)
    ownModes:SetHeight(T.controlHeights.link)
    ownModes.caption = T.Font(ownModes, "GameFontHighlightSmall", "", T.colors.warning, "control")
    ownModes.caption:SetPoint("RIGHT", ownModes, "RIGHT", 0, 0)
    ownModes:SetScript("OnClick", function()
        if M.BlockCombatAction() then return end
        M.EditorPilot.RevealResult("opt_colors", { controlId = modeMeta.controlId, settingKey = modeMeta.settingKey, editorScope = "all frames" })
    end)
    local gradientStopControls = { gradientStopsLabel, gradientLow, gradientMid, gradientHigh, gradientReset }
    if M.AddTooltip then
        M.AddTooltip(gradientStrength, strength.label, strength.tip, { hook = true, labelHit = true })
    end
    refreshBarModeControls = function()
        -- Shade strength follows its own switch; the stop colors follow the bar's gradient mode.
        local current = mode.get()
        SetControlEnabled(unifiedColor, Parts.UNIFIED_COLOR.enabled())
        SetControlEnabled(darkColor, dark.enabled())
        SetControlEnabled(healthGradient, switch.enabled())
        if healthGradient and healthGradient.SetChecked then healthGradient:SetChecked(switch.get() == true) end
        W.SetControlDisabledReason(gradientStrength,
            W.TurnOnReason("Health gradient", function() return G().enableGradient == true end))
        SetControlEnabled(gradientStrength, strength.enabled())
        SetControlsEnabled(gradientStopControls, stops[1].enabled())
        if modeRow and modeRow.SetValue then modeRow:SetValue(current) end
        local own = #M.FrameDefaultsOwn.Frames(Parts.BAR_MODE_SETTING)
        ownModes:SetShown(own > 0)
        if own > 0 then
            ownModes.caption:SetText(own == 1 and M.Tr("1 frame keeps its own mode ›") or M.Format("%d frames keep their own mode ›", own))
            ownModes:SetWidth(ownModes.caption:GetStringWidth() + 2)
        end
        for i = 1, #BAR_MODE_CARDS do
            if BAR_MODE_CARDS[i].mode == current and modeDescLabel and modeDescLabel.SetText then
                modeDescLabel:SetText(BAR_MODE_CARDS[i].desc)
            end
        end
    end
    M.TrackRefresh(ctx, refreshBarModeControls)
    refreshBarModeControls()
end

-- The right column's longest label ("Friendly NPC class colors on HP bars ...") ends 778 from the section's left. A narrower
-- section puts that column (the pet color and the switches) under the left one, and the reset under both.
local UNIT_TWO_COLUMNS = 800
function Build.Unit(ctx, b)
    local stacked = min(b.width or ctx.width or 720, M.formContentMaxWidth or 980) < UNIT_TWO_COLUMNS
    local tap = MSUF.Client.SupportsTapDenied == true
    local rightX, down = stacked and 12 or 360, stacked and (#COLOR_DATA.NPC_ROWS + (tap and 1 or 0)) * 36 or 0
    local resetY = stacked and -(62 + down + (tap and 3 or 2) * 28) or -190
    -- One UnitColorRows row built on its own; the result is the widget.
    local function UnitRow(parent, row) return Schema.Build(ctx, parent, { row }, UnitColorRows)[row[2]] end
    local function NPCRows(values, columns, xStep, y, yStep)
        local rows = {}
        for i, value in ipairs(values) do
            rows[i] = { "color", value.key, SavedDefault("npcColors", value.key, value.dr, value.dg, value.db), { value.label },
                position = { 12 + ((i - 1) % columns) * xStep, y - floor((i - 1) / columns) * yStep },
                apiGet = "GetNPCColor", apiSet = "SetNPCColor", arg = value.key, path = "npc.color." .. tostring(value.key) }
        end
        return rows
    end
    local reactions = NPCRows(COLOR_DATA.NPC_ROWS, 1, 0, -10, 36)
    -- Any saved pet color replaces the reaction color of the pet's health bar, so the default is none.
    local petDefault = SavedDefault("general", "petFrameColor", 0, 0.8, 0)
    petDefault.reset = function()
        ClearRGB(G(), "petFrameColor")
        ApplyUnitframeColorWithReload()
    end
    local pet = { "color", "pet", petDefault, { "Pet Frame Color" }, position = { rightX, -10 - down },
        apiGet = "GetPetFrameColor", apiSet = "SetPetFrameColor", path = "api.SetPetFrameColor" }
    reactions[#reactions + 1] = pet
    local tapped
    -- Tagged colors read their own stored kind: the general getter falls back to enemy red.
    if tap then
        tapped = { "color", "tapped", SavedDefault("npcColors", "tapped", 0.5, 0.5, 0.5), { "Tagged by others" },
            position = { 12, -154 }, path = "npc.color.tapped",
            get = function()
                local colors = DB().npcColors
                local stored = type(colors) == "table" and colors.tapped or nil
                if type(stored) == "table" then return stored.r or 0.5, stored.g or 0.5, stored.b or 0.5 end
                return 0.5, 0.5, 0.5
            end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.", set = function(r, g, c)
                if not ApiCall("SetNPCColor", "tapped", r, g, c) then
                    local db = DB()
                    db.npcColors = db.npcColors or {}
                    db.npcColors.tapped = { r = r, g = g, b = c }
                    ApplyUnitframeColorWithReload()
                end
            end }
        reactions[#reactions + 1] = tapped
    end
    Parts.SwatchSection(ctx, b, "colors_unit", "Unit frame colors", 40 - resetY, reactions, function(unit, rows)
        local controls = Schema.Build(ctx, unit, rows, UnitColorRows)
        local petColor = controls.pet
        local function RefreshPetColorControl() SetControlEnabled(petColor, G().petFrameUsePlayerClassColor ~= true) end
        local petPlayerClass = UnitRow(unit, { "flowToggle", "petPlayerClass", false, { "Use player's class color for Pet Frame" }, { rightX, -54 - down },
            path = "unit.pet.use_player_class_color", get = function() return G().petFrameUsePlayerClassColor == true end,
            write = { source = G, boolean = true, after = function()
                    M.RequestUnitDomains("pet", "MSUF2_PET_PLAYER_CLASS_COLOR", { preview = true })
                    RefreshPetColorControl()
                end } --[[schema setter: AdvancedColors.7]] })
        M.TrackRefresh(ctx, RefreshPetColorControl)
        RefreshPetColorControl()
        if M.AddTooltip then M.AddTooltip(petPlayerClass, "Use player's class color for Pet Frame",
            "Colors the Pet health bar with your class color while its Health Color Scheme is Class / Reaction.", { hook = true }) end
        UnitRow(unit, { "flowToggle", "npcClassColorBar", false,
            { "Friendly NPC class colors on HP bars (Class Color mode only)" }, { rightX, -82 - down }, path = "npc.class_color_bar",
            get = function() return ApiValue("GetNPCClassColorBar", function() return G().npcClassColorBar == true end) end,
            apiSet = "SetNPCClassColorBar" })
        if tapped then
            local tappedColor = controls.tapped
            UnitRow(unit, { "flowToggle", "tappedGray", true, { "Gray out mobs tagged by others" }, { rightX, -110 - down }, path = "npc.tap_denied_gray",
                get = function() return G().tapDeniedGray ~= false end,
                write = { source = G, boolean = true, after = function(value)
                        ApplyUnitframeColorWithReload()
                        SetControlEnabled(tappedColor, value)
                    end } --[[schema setter: AdvancedColors.9]], tip = { "Gray out mobs tagged by others",
                    "A mob another player hit first gives you no loot or experience. Its health bar and name turn gray, like on the default target frame.",
                    { hook = true } } })
            M.TrackRefresh(ctx, function() SetControlEnabled(tappedColor, G().tapDeniedGray ~= false) end)
            SetControlEnabled(tappedColor, G().tapDeniedGray ~= false)
        end
        Owned(ButtonAt(unit, "Reset unit frame colors", 12, resetY, 190, ResetUnitframeColors, "unitframe.reset"), "unitColors")
    end)
    local types = NPCRows(COLOR_DATA.NPC_TYPE_ROWS, 2, 330, -174, 38)
    Parts.SwatchSection(ctx, b, "colors_npc_type", "NPC Type Colors", 330, types, function(npcType, rows)
        local npcControls, npcMaster = {}, nil
        local function RefreshNPCTypeControls(enabled)
            if enabled == nil then enabled = npcMaster and npcMaster:GetChecked() and true or false end
            SetControlsEnabled(npcControls, enabled)
        end
        local function NPCTypeToggle(label, x, y, apiGet, apiSet, key, apiArg)
            npcControls[#npcControls + 1] = UnitRow(npcType, { "flowToggle", key, true, { label }, { x, y },
                apiGet = apiGet, apiSet = apiSet, arg = apiArg, path = "npc_type.option." .. tostring(key) })
        end
        NPCTypeToggle("Color HP bar (Class Color mode only)", 32, -38, "GetNPCTypeColorBar", "SetNPCTypeColorBar", "npcTypeColorBar")
        NPCTypeToggle("Color name text", 32, -62, "GetNPCTypeColorText", "SetNPCTypeColorText", "npcTypeColorText")
        npcMaster = UnitRow(npcType, { "switch", "master", false, { "NPC Type Colors", 12, -10, 260 }, path = "npc_type.enabled",
            get = function() return ApiValue("GetNPCColorMode", function() return G().npcColorMode end) == "type" end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            write = { source = G, convert = function(v) return v and "type" or "reaction" end,
                call = function(record, key, mode)
                    if not ApiCall("SetNPCColorMode", mode) then
                        record[key] = mode
                        ApplyUnitframeColorWithReload()
                    end
                end,
                after = function(mode) RefreshNPCTypeControls(mode == "type") end
            } --[[schema setter: H4.AdvancedColors.10]] })
        LabelAt(npcType, "Apply to:", 12, -94, 120, "GameFontNormalSmall", T.colors.muted)
        local units = ColorAPI().NPC_TYPE_UNITS
        if not (type(units) == "table" and #units > 0) then
            units = M.KeyLabelRows [[npcTypeTarget=Target
npcTypeFocus=Focus
npcTypeBoss=Boss
npcTypeToT=Target of Target]]
        end
        for i, info in ipairs(units) do
            NPCTypeToggle(info.label or info.key, 32 + ((i - 1) % 2) * 180, -114 - floor((i - 1) / 2) * 24,
                "GetNPCTypePerUnit", "SetNPCTypePerUnit", info.key, info.key)
        end
        local typeColors = Schema.Build(ctx, npcType, rows, UnitColorRows)
        for _, row in ipairs(COLOR_DATA.NPC_TYPE_ROWS) do npcControls[#npcControls + 1] = typeColors[row.key] end
        Owned(ButtonAt(npcType, "Reset NPC Type Colors", 12, -292, 190,
            function() ResetNPCColors("ResetNPCTypeColors") end, "npc_type.reset"), "unitColors")
        M.TrackRefresh(ctx, RefreshNPCTypeControls)
    end)
end

-- Colors that write one shared setting used by unit AND group frames get a
-- small inline tag so the duplication reads as intentional, not as two
-- separate settings.
local function MarkSharedColor(control)
    if not control then return end
    local tag = T.Font(control, "GameFontDisableSmall", "Shared with group frames", T.colors.muted)
    tag:SetPoint("LEFT", control, "RIGHT", 8, 0)
    control._msuf2SharedColorTag = tag
end
-- A column holds its label (230), its swatch and the "Shared with group frames" tag, to x 450: two of them and spacing.md
-- between need this width. A narrower section puts the right column under the left one (BAR_STACK down) and the effect
-- colors in one column.
local BAR_TWO_COLUMNS, BAR_STACK = 924, 214
local function FillBarColors(ctx, barColors, stacked)
    local barLeftX = 30
    local barRightX = stacked and barLeftX or max(430, floor((barColors._msuf2Width or ctx.width or 720) * 0.50))
    local down = stacked and BAR_STACK or 0
    LabelAt(barColors, "Bar overlays", barLeftX, -8, 180, "GameFontNormalSmall", T.colors.text)
    LabelAt(barColors, "Borders & matching", barRightX, -8 - down, 220, "GameFontNormalSmall", T.colors.text)
    local overlays, colors, match = {}, Parts.BAR_COLORS, Parts.POWER_BG_MATCH
    for i, at in ipairs({ { barLeftX, -38 }, { barLeftX, -74 }, { barLeftX, -110 }, { barRightX, -38 - down } }) do
        overlays[i] = RowColorAt(ctx, barColors, Parts.BAR_OVERLAY_COLORS[i], at[1], at[2])
    end
    local powerBg = overlays[3]
    MarkSharedColor(overlays[1])
    MarkSharedColor(overlays[2])
    MarkSharedColor(RowColorAt(ctx, barColors, colors.heal, barLeftX, -146))
    RowColorAt(ctx, barColors, colors.healthLoss, barLeftX, -182)
    RowColorAt(ctx, barColors, colors.purge, barRightX, -74 - down)
    RowColorAt(ctx, barColors, colors.outline, barRightX, -110 - down)
    local powerBgMatch = ValueToggleAt(ctx, barColors, match.label, barRightX, -148 - down, match.get,
        { write = { source = G, call = match.write.call,
            after = function(value) SetControlEnabled(powerBg, not (value and true or false)) end
        } --[[schema setter: J5.Colors.PowerBackground]] },
        Meta(match.path))
    RowColorAt(ctx, barColors, colors.powerLoss, barRightX, -182 - down)
    -- The colors the health loss, heal and fill edge styles paint with.
    local fxTop, fxRows = -252 - down, #HEALTH_FX_COLOR_ROWS / 2
    LabelAt(barColors, "Health change effects", barLeftX, fxTop + 30, 220, "GameFontNormalSmall", T.colors.text)
    for i, row in ipairs(HEALTH_FX_COLOR_ROWS) do
        RowColorAt(ctx, barColors, colors.fx[i], row[4] == 1 and barLeftX or barRightX,
            fxTop - ((stacked and i or row[5]) - 1) * 36)
    end
    ResetAt(barColors, Parts.BAR_RESET, barLeftX, fxTop - ((stacked and 2 or 1) * fxRows - 1) * 36 - 54, 160)
    M.BindGateGroup(ctx, nil, {
        { controls = powerBg, on = function() return not (powerBgMatch:GetChecked() and true or false) end },
    })
end
function Build.BarColors(ctx, b)
    -- The section's body is as wide as the page, up to the form's width (the page builder's rule).
    local stacked = math.min(b.width or ctx.width or 720, M.formContentMaxWidth or 980) < BAR_TWO_COLUMNS
    local colors = Parts.BAR_COLORS
    local rows = { colors.heal, colors.healthLoss, colors.purge, colors.outline, colors.powerLoss }
    for _, row in ipairs(Parts.BAR_OVERLAY_COLORS) do rows[#rows + 1] = row end
    for _, row in ipairs(colors.fx) do rows[#rows + 1] = row end
    return Parts.SwatchSection(ctx, b, "colors_bar_colors", "Bar and prediction colors",
        stacked and 460 + BAR_STACK + #HEALTH_FX_COLOR_ROWS / 2 * 36 or 460, rows,
        function(barColors) FillBarColors(ctx, barColors, stacked) end)
end

local function BuildCastOverride(ctx, castbar, switch, row, y)
    local color = RowColorAt(ctx, castbar, row, 300, y, 230)
    local function Refresh() SetControlEnabled(color, row.enabled()) end
    local toggle = Owned(ValueSwitchAt(ctx, castbar, switch.label, 12, y, 260, switch.get,
        { write = { source = G, call = switch.call, after = Refresh } }, Meta(switch.path)), "castbar")
    if switch.enabled then SetControlEnabled(toggle, switch.enabled()) end
    M.TrackRefresh(ctx, Refresh)
end

-- The cast color rows (Parts.CAST_COLORS) by setter name, where the page places them.
local CAST_AT = { { "SetInterruptibleCastColor", 12, -10 }, { "SetNonInterruptibleCastColor", 12, -46 },
    { "SetInterruptFeedbackCastColor", 12, -82 }, { "SetCastbarTextColor", 360, -10 }, { "SetCastbarTargetNameColor", 360, -118 } }
local CAST_GENERAL_AT = { { 12, -118 }, { 360, -46 }, { 360, -82 } }
-- The custom color stands right of the override's dropdown, or under it where the section is too narrow.
local OVERRIDE_MODE_X, OVERRIDE_MODE_W = 300, 190
local function OverrideColorPlace(castW)
    local x = min(max(OVERRIDE_MODE_X + OVERRIDE_MODE_W + 36, floor(castW * 0.56)), castW - 236)
    if x < OVERRIDE_MODE_X + OVERRIDE_MODE_W + 24 then
        return OVERRIDE_MODE_X, -246, max(120, min(230, castW - OVERRIDE_MODE_X - 76))
    end
    return x, -190, max(120, min(168, castW - x - 76))
end
function Build.Castbar(ctx, b)
    local castbar = ColorsSection(b, "colors_castbar", "Castbar Colors", 618, false)
    local castW = castbar._msuf2Width or ctx.width or 720
    local castColors = Parts.CAST_COLORS
    for _, at in ipairs(CAST_AT) do RowColorAt(ctx, castbar, castColors[at[1]], at[2], at[3]) end
    for i, at in ipairs(CAST_GENERAL_AT) do RowColorAt(ctx, castbar, Parts.CAST_GENERAL_COLORS[i], at[1], at[2]) end
    BuildCastOverride(ctx, castbar, Parts.FOCUS_OVERRIDE, Parts.FOCUS_OVERRIDE_COLOR, -440)
    BuildCastOverride(ctx, castbar, Parts.GCD_OVERRIDE, Parts.GCD_OVERRIDE_COLOR, -478)
    LabelAt(castbar, "Player castbar override", 12, -170, 260, "GameFontNormal", T.colors.text)
    local overrideColorX, overrideColorY, overrideColorLabelW = OverrideColorPlace(castW)
    local enable, mode = Parts.PLAYER_OVERRIDE, Parts.PLAYER_OVERRIDE_MODE
    local overrideColor = RowColorAt(ctx, castbar, Parts.PLAYER_OVERRIDE_COLOR, overrideColorX, overrideColorY, overrideColorLabelW)
    ctx:AddResizeCallback(function()
        Parts.PlaceColorRow(overrideColor, castbar, OverrideColorPlace(castbar._msuf2Width))
    end)
    local overrideEnable
    local overrideMode = ValueDropdownAt(ctx, castbar, mode.label, OVERRIDE_MODE_X, -190, mode.values, OVERRIDE_MODE_W, mode.get,
        { write = { source = G, call = mode.call,
            after = function(value)
                SetControlEnabled(overrideColor, (overrideEnable and overrideEnable:GetChecked() and true or false) and value == "CUSTOM")
            end
        } --[[schema setter: J5.Colors.CastbarMode]] },
        Meta(mode.path))
    local function RefreshCastbarOverrideControls(enabled)
        if enabled == nil then enabled = overrideEnable and overrideEnable:GetChecked() and true or false end
        SetControlEnabled(overrideMode, enabled)
        SetControlEnabled(overrideColor, enabled and ((overrideMode.GetValue and overrideMode:GetValue()) == "CUSTOM"))
    end
    overrideEnable = ValueSwitchAt(ctx, castbar, enable.label, 12, -190, 260, enable.get,
        { write = { source = G, call = enable.call,
            after = function(value) RefreshCastbarOverrideControls(value and true or false) end
        } --[[schema setter: J5.Colors.CastbarEnabled]] },
        Meta(enable.path))
    LabelAt(castbar, "Interrupt Ready Indicator", 12, -280, 260, "GameFontNormal", T.colors.text)
    RowColorAt(ctx, castbar, Parts.KICK_COLORS[1], 12, -310)
    RowColorAt(ctx, castbar, Parts.KICK_COLORS[2], 12, -346)
    RowColorAt(ctx, castbar, castColors.SetInterruptUnavailableCastColor, 12, -382)
    LabelAt(castbar, "Channel ticks", 360, -280, 260, "GameFontNormal", T.colors.text)
    RowColorAt(ctx, castbar, Parts.LAST_TICK_COLOR, 360, -310)
    ResetAt(castbar, Parts.CAST_RESET, 12, -544, 170)
    M.TrackRefresh(ctx, RefreshCastbarOverrideControls)

    local detail = ColorsSection(b, "colors_castbar_text", "Castbar text colors", 280, false)
    local detailW = detail._msuf2Width or ctx.width or 720
    local DetailUnit = Parts.CastDetailUnit
    LabelAt(detail, "Each castbar text can override the shared castbar text color. Target text exists on Target, Focus, Boss, and Arena.",
        12, -8, detailW - 28, "GameFontHighlightSmall", T.colors.muted)
    local detailMeta = Meta("castbar.text_color.unit", "ephemeral")
    local detailUnitDropdown = Schema.Render(ctx, detail, {
        id = detailMeta.controlId, kind = "dropdown", labelKey = "Editing", scope = "colors", applyDomain = "menuState", meta = detailMeta,
        values = M.FilterSupportedUnitValues(
            ValueTextPairs "player=Player|target=Target|focus=Focus|boss=Boss|arena=Arena"),
        get = DetailUnit, customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set = function(value)
            M._colorsCastbarDetailUnit = value
            if M.RequestRefresh then M.RequestRefresh(ctx, "castbar-text-color-unit") elseif M.Refresh then M.Refresh(ctx) end
        end }, { x = 12, y = -44, width = min(260, detailW - 32) })
    RegisterControl(detailUnitDropdown, Meta("castbar.text_color.unit", "ephemeral"), "Editing:", "dropdown")
    local detailColors = Parts.CAST_DETAIL_COLORS
    RowColorAt(ctx, detail, detailColors[1], 12, -100)
    RowColorAt(ctx, detail, detailColors[2], 12, -136)
    local detailTargetColor = RowColorAt(ctx, detail, detailColors[3], 12, -172)
    ResetAt(detail, Parts.CAST_DETAIL_RESET, 12, -218, 190)
    M.TrackRefresh(ctx, function()
        SetControlEnabled(detailTargetColor, detailColors[3].enabled())
    end)
end

function Build.Highlight(ctx, b)
    local function Fill(body, rows) SchemaRows(ctx, body, rows) end
    Parts.SwatchSection(ctx, b, "colors_highlight", "Highlight Colors", 154,
        { Parts.HighlightColorRow({ 12, -10 }), BossHighlightRow({ 12, -66 }) }, Fill)
    local layers = {}
    for i, slot in ipairs(Parts.TEXTURE_LAYER_SLOTS) do
        local pair = Parts.TextureLayerColorRows(slot, -10 - (i - 1) * 108)
        for _, row in ipairs(pair) do layers[#layers + 1] = row end
    end
    Parts.SwatchSection(ctx, b, "colors_texture_layer", "Texture Layer Colors", 340, layers, Fill)
end
local function FillGameplay(ctx, gameplay, rows)
    local colors = SchemaRows(ctx, gameplay, rows)
    SchemaRows(ctx, gameplay, {
        { "flowToggle", "combatStateColorSync", false, { "Sync" }, { 360, -82 },
            path = "gameplay.combat_state_color_sync", source = Gameplay, apply = function()
                local gp = Gameplay()
                if gp.combatStateColorSync then
                    local r, g, c = TableRGB(gp, "combatStateEnterColor", 1, 1, 1)
                    SetTableRGB(gp, "combatStateLeaveColor", r, g, c)
                end
                ApplyGameplayColors()
                SetControlEnabled(colors.combatStateLeaveColor, not (gp.combatStateColorSync == true))
            end },
    })
    Owned(ButtonAt(gameplay, "Reset gameplay colors", 12, -254, 170, function()
        local gp = Gameplay()
        gp.combatTimerColor, gp.combatStateEnterColor = { 1, 1, 1 }, { 1, 1, 1 }
        gp.combatStateLeaveColor = gp.combatStateColorSync and { 1, 1, 1 } or { 0.7, 0.7, 0.7 }
        gp.crosshairInRangeColor, gp.crosshairOutRangeColor = { 0, 1, 0 }, { 1, 0, 0 }
        ApplyGameplayColors()
    end, "gameplay.reset"), "unitColors")
    M.BindGateGroup(ctx, nil, {
        { controls = colors.combatStateLeaveColor, on = function() return not (Gameplay().combatStateColorSync == true) end },
    })
end
function Build.Gameplay(ctx, b)
    local rows = {
        { "color", "combatTimerColor", SavedDefault("gameplay", "combatTimerColor", 1, 1, 1), { "Combat timer text color" },
            position = { 12, -10 }, path = "table.combatTimerColor", source = Gameplay, apply = ApplyGameplayColors },
        { "color", "combatStateEnterColor", SavedDefault("gameplay", "combatStateEnterColor", 1, 1, 1), { "Combat Enter text color" },
            position = { 12, -46 }, path = "gameplay.combat_enter_color", source = Gameplay,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            companionWrites = { "gameplay.combatStateLeaveColor" },
            set = function(r, g, c)
                local gp = Gameplay()
                SetTableRGB(gp, "combatStateEnterColor", r, g, c)
                if gp.combatStateColorSync then SetTableRGB(gp, "combatStateLeaveColor", r, g, c) end
                ApplyGameplayColors()
            end },
        { "color", "combatStateLeaveColor", SavedDefault("gameplay", "combatStateLeaveColor", 0.7, 0.7, 0.7), { "Combat Leave text color" },
            position = { 12, -82 }, path = "table.combatStateLeaveColor", source = Gameplay, apply = ApplyGameplayColors },
        { "color", "crosshairInRangeColor", SavedDefault("gameplay", "crosshairInRangeColor", 0, 1, 0), { "Crosshair in-range color" },
            position = { 12, -142 }, path = "table.crosshairInRangeColor", source = Gameplay, apply = ApplyGameplayColors },
        { "color", "crosshairOutRangeColor", SavedDefault("gameplay", "crosshairOutRangeColor", 1, 0, 0), { "Crosshair out-of-range color" },
            position = { 12, -178 }, path = "table.crosshairOutRangeColor", source = Gameplay, apply = ApplyGameplayColors },
    }
    Parts.SwatchSection(ctx, b, "colors_gameplay", "Combat Feedback", 310, rows, function(body, specs)
        FillGameplay(ctx, body, specs)
    end)
end

-- The painter paints through the real bound controls of the sections below
-- (each section's color-context owner list), so every color has exactly one
-- source of truth. This shared spec drives the painter tabs, the description
-- line under them AND the headline above the filtered section list, so users
-- see that one tab controls both.
local COLOR_PAINTER_CATEGORIES = {
    { key = "unit", title = "Unit Frames", shortTitle = "Unit Frames",
        subtitle = "Bars, text, portraits, NPC colors and combat feedback for unit frames.",
        pickerNote = "HP, name and power text share Font Coloring and remain editable here." },
    { key = "group", title = "Group Frames", shortTitle = "Group Frames",
        subtitle = "Shared by Party, Raid and Mythic Raid.",
        pickerNote = "Shared by Party, Raid and Mythic Raid." },
    { key = "cast", title = "Castbars", shortTitle = "Castbar",
        subtitle = "Interrupt states, text, border and kick feedback.",
        pickerNote = "Cast states, feedback, text, border and background." },
    { key = "auras", title = "Auras and icons", shortTitle = "Auras",
        subtitle = "Cooldown timer urgency, global Dispel types, icon borders and shadows.",
        pickerNote = "Safe, Warning, Urgent, Magic, Curse, Disease, Poison, Bleed, icon border and icon shadow." },
    { key = "resources", title = "Power and class resources", shortTitle = "Resources",
        subtitle = "Power bar colors and class resource colors (combo points, holy power, …).",
        pickerNote = "Power and Class Resource colors." },
}

-- Explicit load-time exports for the following responsibility modules.
Parts.COLOR_PAINTER_CATEGORIES = COLOR_PAINTER_CATEGORIES
