-- Colors page: Text sections (Auras, Portrait Colors, Text Colors, Status Text Colors, Class Bar Colors) over the
-- Text model (Model/MSUF_Menu2_Model_Colors_Text.lua).
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AdvancedColorsParts
local ApiCall = Parts.ApiCall
local ApplyAuraColors = Parts.ApplyAuraColors
local ApplyColors = Parts.ApplyColors
local ApplySharedFontTextColors = Parts.ApplySharedFontTextColors
local ApplyUnitframeColorWithReload = Parts.ApplyUnitframeColorWithReload
local Build = Parts.Build
local ButtonAt = Parts.ButtonAt
local COLOR_DATA = Parts.COLOR_DATA
local CP = Parts.CP
local Card = Parts.Card
local ClassColorRGB = Parts.ClassColorRGB
local ClassDefaultRGB = Parts.ClassDefaultRGB
local ColorAPI = Parts.ColorAPI
local ColorsSection = Parts.ColorsSection
local DB = Parts.DB
local FONT = Parts.FONT
local FONT_TEXT_MODE_VALUES = Parts.FONT_TEXT_MODE_VALUES
local G = Parts.G
local LabelAt = Parts.LabelAt
local Meta = Parts.Meta
local Owned = Parts.Owned
local ReadNameColor = Parts.ReadNameColor
local RegisterControl = Parts.RegisterControl
local ResetAt = Parts.ResetAt
local RowColorAt = Parts.RowColorAt
local SchemaRows = Parts.SchemaRows
local SetControlEnabled = Parts.SetControlEnabled
local T = Parts.T
local TableRGB = Parts.TableRGB
local TrText = Parts.TrText
local ValueDropdownAt = Parts.ValueDropdownAt
local ValueSliderAt = Parts.ValueSliderAt
local ValueSwitchAt = Parts.ValueSwitchAt
local W = Parts.W
local floor = Parts.floor
local max = Parts.max
local min = Parts.min

-- Two cards side by side still fit the page of the smallest window (636 wide): 310 pushed the right card out of it.
local CARD_MIN = 288
function Build.Aura(ctx, b)
    local auras = ColorsSection(b, "colors_auras", "Auras", 900, false)
    local w = auras._msuf2Width or b.width or 720
    local colW = max(CARD_MIN, floor((w - 58) / 2))
    local rightX = 24 + colW + 18
    local cooldown = Card(auras, "Cooldown Timer Colors", nil, 24, -42, colW, 380)
    local markers = Card(auras, "Timer Thresholds", nil, rightX, -42, colW, 380)
    cooldown._msuf2ResizeColumn = { left = 24, right = 16, gap = 18, count = 2, index = 1, y = -42, min = CARD_MIN }
    markers._msuf2ResizeColumn = { left = 24, right = 16, gap = 18, count = 2, index = 2, y = -42, min = CARD_MIN }

    local preview = T.Panel(cooldown, nil, T.colors.glassPopup or { 0.006, 0.016, 0.032, 0.82 }, T.colors.borderSoft)
    preview:SetPoint("TOPLEFT", cooldown, "TOPLEFT", 16, -60)
    preview:SetSize(colW - 32, 88)
    W.LabelAt(preview, "Preview", 12, -12, 120, "GameFontNormalSmall", T.colors.muted)
    local samples, sampleBoxes = {}, {}
    local timerColorControls = {}
    local function PlaceSamples()
        local areaW = max(168, preview:GetWidth() - 88)
        local boxW = min(64, max(48, floor((areaW - 16) / 3)))
        local gap = max(8, floor((areaW - boxW * 3) / 2))
        for i = 1, 3 do
            sampleBoxes[i]:ClearAllPoints()
            sampleBoxes[i]:SetPoint("LEFT", preview, "LEFT", 88 + (i - 1) * (boxW + gap), -6)
            sampleBoxes[i]:SetSize(boxW, 54)
        end
    end
    for i = 1, 3 do
        local box = T.Panel(preview, nil, T.colors.panel2 or { 0.014, 0.038, 0.072, 0.92 }, T.colors.borderSoft)
        sampleBoxes[i] = box
        local fs = T.Font(box, nil, i == 1 and "60" or (i == 2 and "15" or "5"), T.colors.text)
        fs:SetFont(FONT, T.FontSize("heading"), "OUTLINE")
        fs:SetPoint("CENTER", box, "CENTER", 0, 6)
        local label = T.Font(box, "GameFontDisableSmall", i == 1 and "Safe" or (i == 2 and "Warn" or "Urgent"), T.colors.muted)
        label:SetPoint("BOTTOM", box, "BOTTOM", 0, 5)
        samples[i] = fs
    end
    PlaceSamples()
    ctx:AddResizeCallback(PlaceSamples)
    auras._msuf2TimerColorSamples = samples
    local function RefreshColorSamples()
        local sr, sg, sb = M._ContextGetAuraSafeRGB()
        local wr, wg, wb = TableRGB(G(), "aurasCooldownTextWarningColor", 1, 0.85, 0.20)
        local ur, ug, ub = TableRGB(G(), "aurasCooldownTextUrgentColor", 1, 0.55, 0.10)
        local buckets = G().aurasCooldownTextUseBuckets == true
        local fr, fg, fb = M._ContextConfiguredGlobalFontRGB()
        samples[1]:SetTextColor(buckets and sr or fr, buckets and sg or fg, buckets and sb or fb, 1)
        samples[2]:SetTextColor(buckets and wr or fr, buckets and wg or fg, buckets and wb or fb, 1)
        samples[3]:SetTextColor(buckets and ur or fr, buckets and ug or fg, buckets and ub or fb, 1)
        local reason = W.TurnOnReason("Color by time", function() return G().aurasCooldownTextUseBuckets == true end)
        for i = 1, #timerColorControls do
            W.SetControlDisabledReason(timerColorControls[i], reason)
            SetControlEnabled(timerColorControls[i], buckets)
        end
    end
    -- The switch's write repaints the samples first, so the page keeps its own table of it.
    local byTime = Parts.COLOR_BY_TIME
    ValueSwitchAt(ctx, cooldown, byTime.label, 16, -166, colW - 32, byTime.get,
        { write = { source = G, boolean = true,
            after = function() RefreshColorSamples() ApplyAuraColors() end
        } --[[schema setter: J5.Colors.CooldownBuckets]] },
        Meta(byTime.path))
    for i, row in ipairs(Parts.AURA_TIMER_COLORS) do
        timerColorControls[i] = RowColorAt(ctx, cooldown, row, 16, -210 - (i - 1) * 38, nil, nil, RefreshColorSamples)
    end
    for i, def in ipairs(Parts.AURA_THRESHOLDS) do
        local range = def.range
        ValueSliderAt(ctx, markers, def.label, 16, -72 - (i - 1) * 70, range[1], range[2], range[3], colW - 32, def.get, def.set,
            Meta(def.path))
    end
    W.Text(markers, "Thresholds choose when Warning and Urgent replace the Safe timer color.", 16, -276, colW - 32, T.colors.muted)
    local dispel = Card(auras, "Dispel Type Colors", nil, 24, -448, w - 48, 310)
    W.Text(dispel, "Optional global overrides for harmful Magic, Curse, Disease, Poison and Bleed indicators. Off uses Blizzard's current default. The last "
        .. "edited type is shown first in every aura preview.", 16, -52, w - 80, T.colors.muted)
    CP.BuildDispelColorControls(ctx, dispel)
    local sharedNote = "Timer and Dispel colors are shared by live unit/group auras and every preview. "
        .. "Icon border and shadow colors live in %s, scoped by Aura type."
    W.Text(auras, M.Format(sharedNote, M.NavPath("frame_defaults", "Auras")), 24, -786, w - 48, T.colors.muted)
    ResetAt(auras, Parts.AURA_RESET, 24, -838, 150)
    M.TrackRefresh(ctx, RefreshColorSamples)
end
function Build.Portrait(ctx, b)
    Parts.SwatchSection(ctx, b, "colors_portrait", "Portrait Colors", 180, Parts.PORTRAIT_COLORS, function(portrait, rows)
        for i, row in ipairs(rows) do RowColorAt(ctx, portrait, row, 12, -10 - (i - 1) * 36) end
        ResetAt(portrait, Parts.PORTRAIT_RESET, 12, -118, 170)
    end)
end
local function OpenFontsTextColors()
    if W.CloseDropdown then W.CloseDropdown() end
    local request = {
        pageKey = "opt_fonts",
        sectionId = "fonts_name_power_colors",
        explicit = true,
        consumed = false,
        source = "colors-global-font-to-fonts",
        changedAt = GetTime and GetTime() or 0,
    }
    MSUF.ExportPublic("MSUF_EM2_MenuFocusRequest", request)
    if type(M.SelectPage) ~= "function" or M.SelectPage("opt_fonts") == false then
        if MSUF.PublicGlobals.MSUF_EM2_MenuFocusRequest == request then MSUF.ExportPublic("MSUF_EM2_MenuFocusRequest", nil) end
        return false
    end
    return true
end
local function FillFont(ctx, font, custom)
    local fontW = font._msuf2Width or ctx.width or 720
    -- Keep the actual color owner for picker, palette brush, reset and undo.
    local defaultColor = RowColorAt(ctx, font, Parts.GLOBAL_FONT_COLOR, 12, -10)
    local fill = defaultColor._msuf2Swatch
    fill.L:Hide()
    fill.M:Hide()
    fill.R:Hide()
    W.StyleColorActionButton(defaultColor)
    ResetAt(font, Parts.FONT_PALETTE, 360, -10, 170)
    local refreshNameCustomColor
    local refreshNpcNameColor
    local nameModeDropdown = ValueDropdownAt(ctx, font, "Player Name Color", 12, -52, FONT_TEXT_MODE_VALUES.name, 300,
        function() return M.GlobalPage.FontTextColorModeGetFor("shared", "name") end,
        function(v)
            local g = G()
            if v ~= "CLASS" and v ~= "CUSTOM" then v = "DEFAULT" end
            -- nameColorMode is the new source of truth; nameClassColor stays in
            -- sync so the engine fallback and older profiles keep working.
            g.nameColorMode = v
            g.nameClassColor = v == "CLASS"
            ApplySharedFontTextColors("MSUF2_NAME_CLASS_COLOR")
            if refreshNameCustomColor then refreshNameCustomColor() end
            if refreshNpcNameColor then refreshNpcNameColor() end
        end,
        Meta("font.text_mode.player_name", "ephemeral"))
    local npcModeDropdown = ValueDropdownAt(ctx, font, "NPC / Boss Name Color", 360, -52, FONT_TEXT_MODE_VALUES.npc, 300,
        function() return M.GlobalPage.FontTextColorModeGetFor("shared", "npc") end,
        function(v)
            local g = G()
            g.nameNpcClassColor = v == "CUSTOM" and v or v == "CLASS"
            g.npcNameRed = v == "NPC"
            ApplySharedFontTextColors("MSUF2_NPC_NAME_COLOR")
        end,
        Meta("font.text_mode.npc_name", "ephemeral"))
    refreshNpcNameColor = function()
        local customPlayerNames = G().nameColorMode == "CUSTOM"
        W.SetControlDisabledReason(npcModeDropdown,
            customPlayerNames and TrText("Custom color gives every name one color.") or nil)
        SetControlEnabled(npcModeDropdown, not customPlayerNames)
    end
    refreshNpcNameColor()
    M.TrackRefresh(ctx, refreshNpcNameColor)
    local hp, power = Parts.HP_TEXT_MODE, Parts.POWER_TEXT_MODE
    local hpModeDropdown = ValueDropdownAt(ctx, font, hp.label, 12, -112, hp.values, 300, hp.get, { write = hp.write },
        Meta(hp.path, hp.classification))
    local powerModeDropdown = ValueDropdownAt(ctx, font, power.label, 360, -112, power.values, 300, power.get,
        { write = power.write }, Meta(power.path, power.classification))
    Parts.SharedTextPicker("name")(nameModeDropdown)
    Parts.SharedTextPicker("npc")(npcModeDropdown)
    hp.afterBind(hpModeDropdown)
    power.afterBind(powerModeDropdown)
    font.textModes = { player = nameModeDropdown, npc = npcModeDropdown, health = hpModeDropdown,
        power = powerModeDropdown, default = defaultColor }
    if M.AddTooltip then
        -- "Player" means player CHARACTERS (the unit type), not the player
        -- frame: class colors only exist for players, NPC names are governed
        -- by the dropdown next to it. Spell that out.
        for _, row in ipairs({
            { nameModeDropdown, "Player Name Color",
                "Name color for player characters on ALL frames - target, focus, party and raid included. "
                    .. "NPC names use the setting next to this one. Custom color gives every name one color." },
            { npcModeDropdown, "NPC / Boss Name Color", "Name color for NPCs and bosses on all frames that follow the shared text settings." },
            { hpModeDropdown, hp.label, hp.tip },
            { powerModeDropdown, power.label, power.tip },
        }) do M.AddTooltip(row[1], TrText(row[2]), TrText(row[3]), { hook = true }) end
    end
    custom.set = function(r, g2, b2)
        local g = G()
        g.nameColorR, g.nameColorG, g.nameColorB = r, g2, b2
        -- Choosing a color is the intent to use it, so the mode follows.
        if g.nameColorMode ~= "CUSTOM" then
            g.nameColorMode = "CUSTOM"
            g.nameClassColor = false
            if nameModeDropdown and nameModeDropdown.SetValue then nameModeDropdown:SetValue("CUSTOM") end
        end
        ApplySharedFontTextColors("MSUF2_NAME_CUSTOM_COLOR")
    end
    local nameCustomColor = SchemaRows(ctx, font, { custom }).nameCustom
    -- Picking a tint activates Custom mode even when the direct swatch is gated.
    nameCustomColor._msuf2ContextColorAllowDisabled = true
    refreshNameCustomColor = function()
        SetControlEnabled(nameCustomColor, G().nameColorMode == "CUSTOM")
    end
    refreshNameCustomColor()
    M.TrackRefresh(ctx, refreshNameCustomColor)
    local sharedNote = W.Text(font, "Shared defaults for all frames. Per-frame and group overrides live in Global Font > Text Colors.",
        12, -212, fontW - 28, T.colors.muted)
    sharedNote:SetJustifyH("LEFT")
    local openFonts = T.Button(font, "Global Font > Text Colors", 190, T.controlHeights.button)
    openFonts:SetPoint("TOPLEFT", font, "TOPLEFT", 12, -248)
    T.FitButtonWidth(openFonts, 190, fontW - 28)
    if T.CenterButtonLabel then T.CenterButtonLabel(openFonts) end
    if M.AddTooltip then
        M.AddTooltip(openFonts, "Global Font > Text Colors", "Open Global Font at its Text Colors section.", { hook = true })
    end
    openFonts:SetScript("OnClick", OpenFontsTextColors)
    RegisterControl(openFonts, Meta("font.open_text_colors", "navigation", { navigationKey = "opt_fonts" }), "Global Font > Text Colors", "button")
    Owned(openFonts, "fontColors")
end
function Build.Font(ctx, b)
    local custom = { "color", "nameCustom", Parts.SavedDefault("general", "nameColor", 1, 1, 1), { "Custom name color" },
        path = "font.name_custom.color", domain = "fontColors", position = { 12, -166 }, get = ReadNameColor,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
        companionWrites = { "general.nameColorMode", "general.nameClassColor" } }
    Parts.SwatchSection(ctx, b, "colors_font", "Text Colors", 296, { Parts.GLOBAL_FONT_COLOR, custom },
        function(body) FillFont(ctx, body, custom) end)
end
-- Canonical surface for the per-indicator status text colors. Unit > Status
-- reaches the same three keys through its ::: text shortcut only; it no longer
-- carries a swatch of its own. Frame and indicator are picked one at a time so
-- the eight indicators across seven frames stay a single swatch. An indicator
-- with no stored color shows the font color it currently inherits.
local function FillStatusText(ctx, statusText, specs)
    local statusTextW = statusText._msuf2Width or ctx.width or 720
    local function StatusTextUnit()
        local value = tostring(M._colorsStatusTextUnit or "player")
        return M._statusTextColor.unitKeys[value] and value or "player"
    end
    local function StatusTextPrefix()
        local value = tostring(M._colorsStatusTextIndicator or "levelIndicator")
        return M._statusTextColor.prefixKeys[value] and value or "levelIndicator"
    end
    local function StatusTextConf()
        local db = DB()
        local key = StatusTextUnit()
        local conf = db[key]
        if type(conf) ~= "table" then
            conf = {}
            db[key] = conf
        end
        return conf
    end
    local function ApplyStatusTextColors()
        M.RequestGeneralDomains("MSUF2_STATUS_TEXT_COLOR", { preview = true, applyAll = false, colors = true, colorScope = StatusTextUnit() })
    end
    LabelAt(statusText, "Color for a single text indicator on one frame. Unset indicators follow that frame's font color.",
        12, -8, statusTextW - 28, "GameFontHighlightSmall", T.colors.muted)
    -- The picked frame / indicator live on M; each pick refreshes the swatch below.
    local function StatusPicker(label, y, values, get, field, reason, path)
        local dropdown = ValueDropdownAt(ctx, statusText, label, 12, y, values, min(260, statusTextW - 32), get,
            function(value)
                M[field] = value
                if M.RequestRefresh then M.RequestRefresh(ctx, reason) elseif M.Refresh then M.Refresh(ctx) end
            end,
            Meta(path, "ephemeral"))
        RegisterControl(dropdown, Meta(path, "ephemeral"), label, "dropdown", values)
    end
    StatusPicker("Frame", -44, M._statusTextColor.units, StatusTextUnit, "_colorsStatusTextUnit",
        "status-text-color-unit", "status_text.color.unit")
    StatusPicker("Indicator", -100, M._statusTextColor.indicators, StatusTextPrefix, "_colorsStatusTextIndicator",
        "status-text-color-indicator", "status_text.color.indicator")
    local value = SchemaRows(ctx, statusText, { { "color", "statusText", nil, { "Text color" },
        path = "status_text.color.value", domain = "fontColors", position = { 12, -156 },
        get = function()
            local conf, prefix = StatusTextConf(), StatusTextPrefix()
            local r = tonumber(conf[prefix .. "ColorR"])
            local g = tonumber(conf[prefix .. "ColorG"])
            local bcol = tonumber(conf[prefix .. "ColorB"])
            if r and g and bcol then return r, g, bcol end
            return M._ContextConfiguredGlobalFontRGB()
        end,
        customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.", set = function(r, g, bcol)
            local conf, prefix = StatusTextConf(), StatusTextPrefix()
            conf[prefix .. "ColorR"], conf[prefix .. "ColorG"], conf[prefix .. "ColorB"] = r, g, bcol
            ApplyStatusTextColors()
        end,
    } }).statusText
    CP.AttachColorState(ctx, value, function()
        return M.ResolveContextColorReferences("status.text.current", { unit = StatusTextUnit(), colorPrefix = StatusTextPrefix() })[1]
    end)
    Owned(ButtonAt(statusText, "Follow font color", 12, -196, 190, function()
        local conf, prefix = StatusTextConf(), StatusTextPrefix()
        conf[prefix .. "ColorR"], conf[prefix .. "ColorG"], conf[prefix .. "ColorB"] = nil, nil, nil
        if prefix == "levelIndicator" then conf.levelIndicatorDifficultyColor = false end
        if prefix == "threatIndicator" then conf.threatIndicatorColorCurve = false end
        ApplyStatusTextColors()
    end, "status_text.color.reset"), "fontColors")
    -- Level difficulty palette. Global on purpose: the bands mean the same on
    -- every unit and group frame, and each frame only decides whether to use
    -- them (Status icons > Level Text > Color by level difficulty). Rows come
    -- from M._levelDifficultyColor, which is parked on M instead of a file local.
    -- No reset button: right-click on a swatch already restores its default.
    LabelAt(statusText, "Level Difficulty Colors", 12, -240, statusTextW - 28, "GameFontNormal", T.colors.accent)
    LabelAt(statusText, "Shared by every unit and group frame that colors its level by difficulty.",
        12, -260, statusTextW - 28, "GameFontHighlightSmall", T.colors.muted)
    -- Threat % colors. Global like the level bands: every Threat % text that
    -- colors itself by threat (Status icons > Threat % > Color by threat) blends
    -- between these three. Only the clients offering the threat text build them.
    if M._threatCurveColor then
        LabelAt(statusText, "Threat % Colors", 12, -410, statusTextW - 28, "GameFontNormal", T.colors.accent)
        LabelAt(statusText, "Blended from low to high threat on every frame that colors its threat text by threat.",
            12, -430, statusTextW - 28, "GameFontHighlightSmall", T.colors.muted)
    end
    SchemaRows(ctx, statusText, specs)
end
function Build.StatusText(ctx, b)
    local specs = {}
    local function Palette(rows, y, apply)
        for i, row in ipairs(rows) do
            specs[#specs + 1] = { "color", row[1], Parts.SavedDefault("general", row[1], row[3], row[4], row[5]), { row[2] },
                path = row[6], domain = "fontColors", position = { 12 + ((i - 1) % 2) * 330, y - floor((i - 1) / 2) * 36 },
                apply = apply,
            }
        end
    end
    Palette(M._levelDifficultyColor, -290, ApplyColors)
    if M._threatCurveColor then
        Palette(M._threatCurveColor, -460, function() M._ApplyThreatCurveColors() end)
    end
    Parts.SwatchSection(ctx, b, "colors_status_text", "Status Text Colors", M._threatCurveColor and 550 or 410, specs,
        function(body, rows) FillStatusText(ctx, body, rows) end)
end
local function ClassColumns(width)
    local column = max(142, floor((width - 24) / 4))
    return column, max(76, min(112, column - 62))
end
local function FillClasses(ctx, classColors, rows, classResetY)
    LabelAt(classColors, "Choose an override bar color per class.", 12, -8, 540, "GameFontHighlightSmall", T.colors.muted)
    local classColW, classLabelW = ClassColumns(classColors._msuf2Width or ctx.width or 720)
    for i, row in ipairs(rows) do
        row.position = { 12 + ((i - 1) % 4) * classColW, -34 - floor((i - 1) / 4) * 36, classLabelW, 44 }
    end
    local swatches = SchemaRows(ctx, classColors, rows)
    ctx:AddResizeCallback(function()
        local column, labelW = ClassColumns(classColors._msuf2Width)
        for i, row in ipairs(rows) do
            Parts.PlaceColorRow(swatches[row[2]], classColors, 12 + ((i - 1) % 4) * column, row.position[2], labelW)
        end
    end)
    Owned(ButtonAt(classColors, "Reset all class colors", 12, classResetY, 190, function()
        if ApiCall("ResetAllClassColors") then M.RefreshActiveHealthBackgroundInlinePreview()
        else
            DB().classColors = nil
            ApplyUnitframeColorWithReload()
        end
    end, "class_bar.reset_all"), "unitColors")
    Owned(ButtonAt(classColors, "Darker class colors", 214, classResetY, 220, function()
        MSUF.ApplyMutedClassColors(DB(), true)
        ApplyUnitframeColorWithReload()
    end, "class_bar.muted"), "unitColors")
end
function Build.Classes(ctx, b)
    local tokens = ColorAPI().CLASS_TOKENS
    if not (type(tokens) == "table" and #tokens > 0) then tokens = COLOR_DATA.CLASS_TOKENS end
    local classRows = max(1, floor((#tokens + 3) / 4))
    local classResetY = -36 - (classRows * 36)
    local classHeight = max(190, math.abs(classResetY) + 48)
    local rows = {}
    for i, token in ipairs(tokens) do
        local r, g, bcol = ClassDefaultRGB(token)
        rows[i] = { "color", token, Parts.SavedDefault("classColors", token, r, g, bcol), { COLOR_DATA.CLASS_LABELS[token] or token },
            path = "class_bar.token." .. tostring(token), get = function() return ClassColorRGB(token) end,
            customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(red, green, blue)
                if ApiCall("SetClassColor", token, red, green, blue) then M.RefreshActiveHealthBackgroundInlinePreview()
                else ApplyUnitframeColorWithReload() end
            end }
    end
    Parts.SwatchSection(ctx, b, "colors_classes", "Class Bar Colors", classHeight, rows, function(body, specs)
        FillClasses(ctx, body, specs, classResetY)
    end)
end
