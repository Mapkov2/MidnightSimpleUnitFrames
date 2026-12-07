-- Colors page: the shared color controls (default-aware swatches, the typed color rows and their spec builders),
-- the dispel color controls and the inline health background preview, over the Colors model
-- (Model/MSUF_Menu2_Model_Colors.lua). The Text, Frames, Group and Resources sections and the Host build on them.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AdvancedColorsParts
local FILE = "Shell/Menu2/Public/MSUF_Menu2_Colors.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local ApiCall = Parts.ApiCall
local ApiRGB = Parts.ApiRGB
local ApiSetRGB = Parts.ApiSetRGB
local ApiValue = Parts.ApiValue
local ApplyColors = Parts.ApplyColors
local ApplyUnitframeColorWithReload = Parts.ApplyUnitframeColorWithReload
local CP = Parts.CP
local G = Parts.G
local GeneralRGB = Parts.GeneralRGB
local Meta = Parts.Meta
local SchemaRowSpec = Parts.SchemaRowSpec
local SetGeneralRGB = Parts.SetGeneralRGB
local SetTableRGB = Parts.SetTableRGB
local TableRGB = Parts.TableRGB
local max = Parts.max
local min = Parts.min
local W = M.Widgets
local T = M.Theme
local Schema = M.ControlSchema
local AP = M.AdvancedPage or {}
local C_Timer = M.MenuTimer or C_Timer
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local MoveWidget, LabelAt, SwitchAt = AP.MoveWidget, AP.LabelAt, AP.SwitchAt
local ValueToggleAt, ValueSwitchAt, SliderAt, ValueSliderAt, ValueDropdownAt =
    AP.ValueToggleAt, AP.ValueSwitchAt, AP.SliderAt, AP.ValueSliderAt, AP.ValueDropdownAt
local SetControlEnabled, RegisterControl = AP.SetControlEnabled, AP.RegisterControl
local function TrText(text)
    local translate = M.TranslateText or M.Tr
    if type(translate) == "function" then return translate(text) end
    return text
end
local SetControlsEnabled = W.SetControlsEnabled
local ColorValueAt
function M.RefreshHealthBackgroundInlinePreview(preview)
    if not preview or not preview.surface then return false end
    local _, class = UnitClass("player")
    local frame = preview.surface:Refresh({ hp = preview.healthFraction or .62, class = class })
    if not frame then return false end
    preview.bar, preview.backgroundBar, preview.background = frame.hpBar, frame.healthBackgroundBar, frame.hpBarBG
    local fill, color = M.ColorsBackgroundMode.GetFill(), M.ColorsBackgroundMode.GetColor()
    preview.resolvedFillMode, preview.resolvedColorMode = fill, color
    local fillLabel = fill == "missing" and "Missing health only" or "Full bar"
    local colorLabel = color == "match_health" and "Match health bar" or color == "class" and "Class color"
        or color == "health_gradient" and "Health gradient" or "Custom tint"
    T.SetTranslatedText(preview.mode, M.Tr(fillLabel) .. "  |  " .. M.Tr(colorLabel))
    return true
end
-- Default-aware color controls: an amber dot marks values that differ from the
-- shipped default, right-click restores the default through the normal bound
-- apply path, and section headers show a live "N modified" badge.
local COLOR_DEFAULT_EPS = 0.003
local function FindCollapsibleEntryFor(frame)
    local parent = frame
    for _ = 1, 12 do
        if not parent then return nil end
        local entry = parent._msuf2CollapsibleEntry
        if entry then return entry end
        parent = parent.GetParent and parent:GetParent()
    end
end
local function ColorMatchesDefault(control)
    local defaults = control and control._msuf2DefaultRGB
    if not defaults or not control.GetRGB then return true end
    local r, g, b = control:GetRGB()
    return math.abs((tonumber(r) or 1) - defaults[1]) < COLOR_DEFAULT_EPS
        and math.abs((tonumber(g) or 1) - defaults[2]) < COLOR_DEFAULT_EPS
        and math.abs((tonumber(b) or 1) - defaults[3]) < COLOR_DEFAULT_EPS
end
local function RefreshSectionModifiedBadge(entry)
    if not (entry and entry.body) or type(W.SetCollapsibleBadges) ~= "function" then return end
    local list = entry._msuf2DefaultColorControls
    if not list or #list == 0 then return end
    local count = 0
    for i = 1, #list do
        if not ColorMatchesDefault(list[i]) then count = count + 1 end
    end
    if entry._msuf2ModifiedBadgeCount == count then return end
    entry._msuf2ModifiedBadgeCount = count
    W.SetCollapsibleBadges(entry.body, count > 0 and {{
        text = tostring(count) .. " " .. TrText("modified"),
        kind = "accent",
        showWhenClosed = true,
    }} or {})
end
local function AttachDefaultColorBehavior(ctx, control, defaultRGB)
    if not (control and control.GetRGB and control.SetRGB and type(defaultRGB) == "table") then return end
    local dr = tonumber(defaultRGB[1])
    local dg = tonumber(defaultRGB[2])
    local db = tonumber(defaultRGB[3])
    if not (dr and dg and db) then return end
    control._msuf2DefaultRGB = { dr, dg, db }
    local entry = FindCollapsibleEntryFor(control)
    if entry then
        entry._msuf2DefaultColorControls = entry._msuf2DefaultColorControls or {}
        entry._msuf2DefaultColorControls[#entry._msuf2DefaultColorControls + 1] = control
    end
    -- Modified marker: tint the swatch's existing rounded edge amber instead
    -- of drawing an extra corner marker. This reuses the exact pill texture
    -- path every swatch already renders, so it cannot add stray artifacts.
    local edge = control._msuf2Edge
    local function RefreshDot()
        local modified = not ColorMatchesDefault(control)
        if edge and edge.SetVertexColor then
            if modified then
                edge:SetVertexColor(0.98, 0.74, 0.26, 1)
            else
                local base = (T.colors and T.colors.borderSoft) or { 0.30, 0.40, 0.50, 1 }
                edge:SetVertexColor(base[1], base[2], base[3], 0.75)
            end
        end
        if entry then RefreshSectionModifiedBadge(entry) end
    end
    control._msuf2RefreshDefaultDot = RefreshDot
    local baseSetRGB = control.SetRGB
    control.SetRGB = function(self, r, g, b)
        baseSetRGB(self, r, g, b)
        RefreshDot()
    end
    if control.RegisterForClicks then control:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    local baseClick = control.GetScript and control:GetScript("OnClick")
    control:SetScript("OnClick", function(self, mouseButton, ...)
        if mouseButton == "RightButton" then
            if self.IsEnabled and not self:IsEnabled() then return end
            local defaults = self._msuf2DefaultRGB
            self:SetRGB(defaults[1], defaults[2], defaults[3])
            if type(self._msuf2OnColorChanged) == "function" then
                self._msuf2OnColorChanged(defaults[1], defaults[2], defaults[3])
            end
            return
        end
        if type(baseClick) == "function" then baseClick(self, mouseButton, ...) end
    end)
    if M.AddTooltip and control._msuf2ColorLabel then
        M.AddTooltip(control, control._msuf2ColorLabel,
            "Right-click resets this color to its default.", { hook = true })
    end
    RefreshDot()
end
-- Shared completion keeps default resets, swatch geometry and badges with the
-- existing color owner, after either the legacy or schema typed binding.
function CP.FinishColorRow(ctx, color, section, x, y, labelWidthOverride, swatchWidth, defaultRGB)
    AttachDefaultColorBehavior(ctx, color, defaultRGB)
    if color._msuf2Title then
        local sx, sy = x or 0, y or 0
        local sectionW = section._msuf2Width or 720
        local labelWidth = tonumber(labelWidthOverride) or min(230, max(86, sectionW - sx - 76))
        local buttonWidth = tonumber(swatchWidth) or 44
        color._msuf2Title:ClearAllPoints()
        color._msuf2Title:SetPoint("TOPLEFT", section, "TOPLEFT", sx, sy)
        color._msuf2Title:SetWidth(labelWidth)
        color:SetSize(buttonWidth, 18)
        color:ClearAllPoints()
        color:SetPoint("TOPLEFT", section, "TOPLEFT", sx + labelWidth + 12, sy + 2)
        return color
    end
    return MoveWidget(color, section, x, y)
end
-- Native cast and class power swatches give the picker an undo state. The state tables belong to the Colors context
-- (Model/MSUF_Menu2_Model_Colors_Context.lua), which loads after this file: they are read when a swatch is built.
local function NativeSelectorValue(controlId, missing)
    return assert(M.RuntimeControlCatalog.Get(controlId), missing).widget._msuf2CommandAction.get()
end
local function CaptureNativeCastDetailState(suffix)
    local unit = NativeSelectorValue(CP.NATIVE_CAST_DETAIL_SELECTOR, "native cast detail selector missing")
    local provider = CP.CastDetailState(unit, suffix)
    return { provider.restoreState, provider.captureState() }
end
local function CaptureNativeClassPowerState(slot)
    local token = NativeSelectorValue(CP.NATIVE_CLASS_POWER_SELECTOR, "native class power selector missing")
    assert(type(token) == "string" and token ~= "", "native class power token missing")
    local provider = assert(M.ResolveContextColorReferences("class_power.current",
        { resourceToken = token, slot = slot })[1], "native class power state missing")
    return { provider.restoreState, provider.captureState() }
end
function CP.AttachNativeCastColorState(color, metadata)
    local id = metadata and metadata.controlId
    local reference, suffix = CP.NATIVE_CAST_COLOR_STATES[id], CP.NATIVE_CAST_DETAIL_STATES[id]
    local slot = CP.NATIVE_CLASS_POWER_COLOR_STATES[id]
    if not reference and not suffix and slot == nil then return color end
    local state = reference and assert(M.ResolveContextColorReferences(reference)[1], "native cast color state missing")
    color._msuf2CaptureColorState = function()
        if state then return { state.restoreState, state.captureState() } end
        if suffix then return CaptureNativeCastDetailState(suffix) end
        return CaptureNativeClassPowerState(slot)
    end
    color._msuf2RestoreColorState = function(self, captured)
        captured[1](captured[2])
        local r, g, b = self._msuf2CommandAction.get()
        self._msuf2ColorHasOpacity = self._msuf2GetColorOpacity() ~= nil
        self:SetRGB(r or 1, g or 1, b or 1)
    end
    return color
end
function ColorValueAt(ctx, section, label, x, y, getRGB, setRGB, labelWidthOverride, swatchWidth, metadata,
    defaultRGB, declaration)
    local color = W.Color(section, label)
    -- Callers that re-declare the swatch through Owned() afterwards pass no declaration.
    declaration = declaration or { scope = "colors", applyDomain = "unitColors", labelKey = label }
    declaration.kind, declaration.id, declaration.meta = "color", metadata.controlId, metadata
    declaration.settingPath = metadata.settingKey
    declaration.customSetReason = declaration.customSetReason or "Writes the RGB/opacity channels and dependent color-mode state together."
    declaration.get, declaration.set = getRGB, setRGB
    Schema.Bind(ctx, color, declaration)
    CP.AttachNativeCastColorState(color, metadata)
    return CP.FinishColorRow(ctx, color, section, x, y, labelWidthOverride, swatchWidth, defaultRGB)
end
function CP.BuildDispelColorControls(ctx, dispel)
    for i = 1, #M.DISPEL_COLOR_SPECS do
        local spec = M.DISPEL_COLOR_SPECS[i]
        local dispelType, y = spec.key, -104 - ((i - 1) * 38)
        local color, custom
        local metadata = Meta("auras.dispel." .. spec.path .. ".enabled")
        custom = Schema.Render(ctx, dispel, {
            kind = "toggle", view = "switch", labelKey = dispelType .. " custom",
            id = metadata.controlId, scope = "general", applyDomain = "auras", meta = metadata,
            get = function() return M._HasDispelTypeColorOverride(dispelType) end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.", set = function(value)
                M._SetDispelTypeColorEnabled(dispelType, value)
                if color then color:SetRGB(M._GetDispelTypeRGB(dispelType, true)) end
            end,
        }, { x = 16, y = y, width = 250 })
        color = ColorValueAt(ctx, dispel, dispelType .. " color", 330, y,
            function() return M._GetDispelTypeRGB(dispelType, true) end,
            function(r, g, blue)
                M._SetDispelTypeRGB(dispelType, r, g, blue)
                if custom then custom:SetChecked(true) end
            end,
            120, 44, Meta("auras.dispel." .. spec.path .. ".color"), nil,
            { scope = "general", applyDomain = "auras" })
    end
end

local function ApiColorAt(ctx, section, label, x, y, getName, setName, dr, dg, db, apply, labelWidth, swatchWidth, metadata)
    return ColorValueAt(ctx, section, label, x, y,
        function() return ApiRGB(getName, dr, dg, db) end,
        function(r, g, c, a)
            if not ApiSetRGB(setName, r, g, c, a) then
                if type(apply) == "function" then apply() else ApplyColors() end
            end
        end,
        labelWidth, swatchWidth, metadata or Meta("api." .. tostring(setName or getName)), { dr, dg, db })
end
local function GeneralColorAt(ctx, section, label, x, y, prefix, dr, dg, db, apply, labelWidth, swatchWidth, metadata)
    return ColorValueAt(ctx, section, label, x, y,
        function() return GeneralRGB(prefix, dr, dg, db) end,
        function(r, g, c, a)
            SetGeneralRGB(prefix, r, g, c, a)
            if type(apply) == "function" then apply() else ApplyColors() end
        end,
        labelWidth, swatchWidth, metadata or Meta("general." .. tostring(prefix)), { dr, dg, db })
end
local function ApiOrGeneralColorAt(ctx, section, label, x, y, getName, setName, prefix, dr, dg, db, apply, alpha, metadata)
    return ColorValueAt(ctx, section, label, x, y,
        function() return ApiRGB(getName, dr, dg, db) end,
        function(r, g, c, a)
            local nextAlpha = type(a) == "number" and a or alpha
            local ok = nextAlpha ~= nil and ApiCall(setName, r, g, c, nextAlpha) or ApiCall(setName, r, g, c)
            if not ok then
                SetGeneralRGB(prefix, r, g, c, nextAlpha)
                if type(apply) == "function" then apply() else ApplyColors() end
            end
        end,
        nil, nil, metadata or Meta("general." .. tostring(prefix)), { dr, dg, db })
end
local function TableColorAt(ctx, section, label, x, y, getTable, key, dr, dg, db, apply, labelWidth, swatchWidth, metadata)
    return ColorValueAt(ctx, section, label, x, y,
        function() return TableRGB(getTable(), key, dr, dg, db) end,
        function(r, g, c)
            SetTableRGB(getTable(), key, r, g, c)
            if type(apply) == "function" then apply() end
        end,
        labelWidth, swatchWidth, metadata or Meta("table." .. tostring(key)), { dr, dg, db })
end
local function BuildApiColorSpecs(ctx, section, specs, apply)
    return M.BuildControlSpecs(specs, {
        ["*"] = function(s, i) return ApiColorAt(ctx, section, s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9] or apply, s[10],
            s[11]), s[12] or s[5] or i end,
    })
end
local function BuildTableColorSpecs(ctx, section, getTable, specs, apply)
    return M.BuildControlSpecs(specs, {
        ["*"] = function(s, i) return TableColorAt(ctx, section, s[1], s[2], s[3], getTable, s[4], s[5], s[6], s[7], s[8] or apply,
            s[9]), s[10] or s[4] or i end,
    })
end
local function BuildApiOrGeneralColorSpecs(ctx, section, specs, apply)
    return M.BuildControlSpecs(specs, {
        ["*"] = function(s, i) return ApiOrGeneralColorAt(ctx, section, s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10] or apply,
            s[11]), s[12] or s[6] or i end,
    })
end
local function ButtonAt(parent, label, x, y, width, onClick, semanticPath)
    local btn = T.Button(parent, label, width or 150, 22)
    btn:SetPoint("TOPLEFT", parent, "TOPLEFT", x or 0, y or 0)
    if type(onClick) == "function" then
        btn:SetScript("OnClick", function(self, ...)
            onClick(self, ...)
            if M.RequestRefresh then M.RequestRefresh(nil, "advanced-colors-button") elseif M.Refresh then M.Refresh() end
        end)
    end
    -- Search only navigates to these selector-dependent reset buttons.
    local classification = (semanticPath == "castbar.text_color.reset" or semanticPath == "status_text.color.reset")
        and "ephemeral" or "action"
    local meta = Meta(semanticPath, classification)
    meta.searchIndexed = classification == "ephemeral"
    RegisterControl(btn, meta, label, "button")
    return btn
end
local Card = W.ThemedControlCard
-- Declares a bound control as owned by the Colors page under one apply domain.
local function Owned(control, domain) return Schema.Owned(control, "colors", domain) end
local function ColorsSection(b, id, title, height, open)
    return Schema.Section(b:CollapsibleSection(id, title, height, open), "colors")
end
local Build = {}
-- Only the reaction/type sections use this row policy. Existing API fallbacks,
-- central input/history binding and canonical swatch completion keep their owners.
local UnitColorRows = { bind = function(ctx, control, row, kind)
    local key, defaults = row[2], row[3]
    local function Get()
        if row.get then return row.get() end
        if kind == "color" then
            if row.arg then return ApiRGB(row.apiGet, defaults[1], defaults[2], defaults[3], row.arg) end
            return ApiRGB(row.apiGet, defaults[1], defaults[2], defaults[3])
        end
        return ApiValue(row.apiGet, function() return G()[key] ~= false end, row.arg)
    end
    local function Set(value, green, blue, alpha)
        if row.set then return row.set(value, green, blue, alpha) end
        local ok
        if kind == "color" then
            if row.arg then ok = ApiCall(row.apiSet, row.arg, value, green, blue)
            else ok = ApiCall(row.apiSet, value, green, blue, alpha) end
        elseif row.arg then ok = ApiCall(row.apiSet, row.arg, value)
        else ok = ApiCall(row.apiSet, value) end
        if not ok then
            if kind == "toggle" then G()[key] = value and true or false end
            ApplyUnitframeColorWithReload()
        end
    end
    local meta = Meta(row.path)
    Schema.Bind(ctx, control, { id = meta.controlId, kind = kind, key = key, labelKey = row[4][1],
        scope = "colors", applyDomain = "unitColors", meta = meta, settingPath = meta.settingKey,
        get = Get, set = not row.write and Set or nil, write = row.write,
        writeTargets = row.writeTargets, companionWrites = row.companionWrites,
        customSetReason = row.customSetReason or "Uses the color API or coordinates dependent color fields and runtime refresh." })
    if kind == "color" then
        local p = row.position
        CP.FinishColorRow(ctx, control, control:GetParent(), p[1], p[2], nil, nil, defaults)
    end
end }
-- Replacing rows for the remaining shared color styles; exceptional callbacks stay local.
local function SchemaRows(ctx, parent, rows)
    return Schema.Build(ctx, parent, rows, { bind = function(context, control, row, kind)
        Schema.Bind(context, control, SchemaRowSpec(row, kind))
        if kind == "color" then
            local p = row.position
            CP.FinishColorRow(context, control, parent, p[1], p[2], p[3], p[4], row[3])
        end
    end })
end

-- Explicit load-time exports for the following responsibility modules.
Parts.ApiColorAt = ApiColorAt
Parts.Build = Build
Parts.BuildApiColorSpecs = BuildApiColorSpecs
Parts.BuildApiOrGeneralColorSpecs = BuildApiOrGeneralColorSpecs
Parts.BuildTableColorSpecs = BuildTableColorSpecs
Parts.ButtonAt = ButtonAt
Parts.C_Timer = C_Timer
Parts.Card = Card
Parts.ColorValueAt = ColorValueAt
Parts.ColorsSection = ColorsSection
Parts.FONT = FONT
Parts.GeneralColorAt = GeneralColorAt
Parts.LabelAt = LabelAt
Parts.MoveWidget = MoveWidget
Parts.Owned = Owned
Parts.PixelLayoutRegion = PixelLayoutRegion
Parts.RegisterControl = RegisterControl
Parts.Schema = Schema
Parts.SchemaRows = SchemaRows
Parts.SetControlEnabled = SetControlEnabled
Parts.SetControlsEnabled = SetControlsEnabled
Parts.SliderAt = SliderAt
Parts.SwitchAt = SwitchAt
Parts.T = T
Parts.TableColorAt = TableColorAt
Parts.TrText = TrText
Parts.UnitColorRows = UnitColorRows
Parts.ValueDropdownAt = ValueDropdownAt
Parts.ValueSliderAt = ValueSliderAt
Parts.ValueSwitchAt = ValueSwitchAt
Parts.ValueToggleAt = ValueToggleAt
Parts.W = W
