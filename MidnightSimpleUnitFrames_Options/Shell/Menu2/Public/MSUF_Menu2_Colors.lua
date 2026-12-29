-- Colors page: the shared color controls (default-aware swatches, the layout of a model color row or reset button),
-- the dispel color controls and the inline health background preview, over the Colors model
-- (Model/MSUF_Menu2_Model_Colors.lua). The Text, Frames, Group and Resources sections and the Host build on them.
local _, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AdvancedColorsParts
local FILE = "Shell/Menu2/Public/MSUF_Menu2_Colors.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local ApiCall = Parts.ApiCall
local ApiValue = Parts.ApiValue
local ApplyUnitframeColorWithReload = Parts.ApplyUnitframeColorWithReload
local CP = Parts.CP
local G = Parts.G
local Meta = Parts.Meta
local SchemaRowSpec = Parts.SchemaRowSpec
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
-- The default is the factory profile's color. Where that saves none, a color that can be inherited names the inherited one
-- (current) and removes the saved one itself (reset); any other shows its reader's fallback. Read once per swatch.
-- A shipped color keeps its place: a profile from before the factory profile that saves none there still shows the reader's
-- fallback, and a color nobody changed is not modified.
local function ShownDefault(default)
    if type(default) ~= "table" then return nil end
    local r, g, b = Parts.FactoryRGB(default)
    if r then return { r, g, b, root = default.root, key = default.key } end
    r, g, b = tonumber(default[1]), tonumber(default[2]), tonumber(default[3])
    if not (r and g and b) then return nil end
    return { r, g, b, current = default.current, reset = default.reset }
end
local COLOR_DEFAULT_EPS = 0.003
local function FindCollapsibleEntryFor(frame)
    local parent = frame
    local rootFrame = M.frame
    for _ = 1, 12 do
        if not parent then return nil end
        local entry = parent._msuf2CollapsibleEntry
        if entry then
            if frame and frame ~= parent then frame._msuf2CollapsibleEntry = entry end
            return entry
        end
        if parent._msuf2PageRoot or parent._msuf2PageWrapper or parent == rootFrame then return nil end
        parent = parent.GetParent and parent:GetParent()
    end
end
local function MatchesRGB(defaults, r, g, b)
    if defaults.root and not Parts.IsColorSaved(defaults) then return true end
    local dr, dg, db = defaults[1], defaults[2], defaults[3]
    if defaults.current then dr, dg, db = defaults.current() end
    return math.abs((tonumber(r) or 1) - dr) < COLOR_DEFAULT_EPS
        and math.abs((tonumber(g) or 1) - dg) < COLOR_DEFAULT_EPS
        and math.abs((tonumber(b) or 1) - db) < COLOR_DEFAULT_EPS
end
local function ColorMatchesDefault(control)
    local defaults = control and control._msuf2DefaultRGB
    return not defaults or not control.GetRGB or MatchesRGB(defaults, control:GetRGB())
end
local function ApplySectionModifiedBadge(entry)
    if not (entry and entry.body) or type(W.SetCollapsibleBadges) ~= "function" then return end
    entry._msuf2ModifiedBadgeDirty = nil
    local count = entry._msuf2ModifiedColorCount or 0
    if entry._msuf2ModifiedBadgeCount == count then return end
    entry._msuf2ModifiedBadgeCount = count
    W.SetCollapsibleBadges(entry.body, count > 0 and {{
        text = tostring(count) .. " " .. TrText("modified"),
        kind = "accent",
        showWhenClosed = true,
    }} or {})
end
function CP.FlushSectionModifiedBadges(builder)
    local list = builder and builder.collapsibles
    if not list then return end
    for i = 1, #list do
        local entry = list[i]
        if entry and entry._msuf2ModifiedBadgeDirty then ApplySectionModifiedBadge(entry) end
    end
end
local function AttachDefaultColorBehavior(ctx, control, defaultRGB)
    if not (control and control.GetRGB and control.SetRGB) then return end
    local default = ShownDefault(defaultRGB)
    if not default then return end
    control._msuf2DefaultRGB = default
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
        local prev = control._msuf2ColorModified
        if prev == modified then return end
        control._msuf2ColorModified = modified
        if edge and edge.SetVertexColor then
            if modified then
                edge:SetVertexColor(0.98, 0.74, 0.26, 1)
            else
                local base = (T.colors and T.colors.borderSoft) or { 0.30, 0.40, 0.50, 1 }
                edge:SetVertexColor(base[1], base[2], base[3], 0.75)
            end
        end
        if entry then
            local delta = (modified and 1 or 0) - (prev == true and 1 or 0)
            entry._msuf2ModifiedColorCount = (entry._msuf2ModifiedColorCount or 0) + delta
            if ctx and ctx._msuf2Building then
                entry._msuf2ModifiedBadgeDirty = true
            else
                ApplySectionModifiedBadge(entry)
            end
        end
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
            if defaults.reset then
                self._msuf2ResetColor(defaults.reset)
                -- The mode or sample beside the swatch follows the reset.
                M.RequestRefresh(ctx, "color-default")
                return
            end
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
-- Native swatches give the picker an undo state: a Cancel that wrote the shown color again would save an inherited one.
-- The state tables belong to the Colors context (Model/MSUF_Menu2_Model_Colors_Context.lua), which loads after this file:
-- they are read when a swatch is built.
local function NativeSelectorValue(controlId, missing)
    return assert(M.RuntimeControlCatalog.Get(controlId), missing).widget._msuf2CommandAction.get()
end
-- state() names the provider when the picker opens: a selector or scope decides which fields the swatch edits.
function CP.AttachColorState(ctx, color, state)
    color._msuf2CaptureColorState = function()
        local provider = assert(state(), "native color state missing")
        return { provider.restoreState, provider.captureState() }
    end
    color._msuf2RestoreColorState = function(self, captured)
        captured[1](captured[2])
        local r, g, b = self._msuf2CommandAction.get()
        self._msuf2ColorHasOpacity = self._msuf2GetColorOpacity() ~= nil
        self:SetRGB(r or 1, g or 1, b or 1)
        -- The mode, switch or sample beside the swatch follows the restored fields.
        M.RequestRefresh(ctx, "color-cancel")
    end
end
local function AttachNativeColorState(ctx, color)
    local id = color._msuf2ControlSchema.id
    local reference, suffix = CP.NATIVE_COLOR_STATES[id], CP.NATIVE_CAST_DETAIL_STATES[id]
    local slot = CP.NATIVE_CLASS_POWER_COLOR_STATES[id]
    if not reference and not suffix and slot == nil then return end
    CP.AttachColorState(ctx, color, function()
        if reference then return M.ResolveContextColorReferences(reference)[1] end
        if suffix then
            return CP.CastDetailState(NativeSelectorValue(CP.NATIVE_CAST_DETAIL_SELECTOR, "native cast detail selector missing"), suffix)
        end
        local token = NativeSelectorValue(CP.NATIVE_CLASS_POWER_SELECTOR, "native class power selector missing")
        assert(type(token) == "string" and token ~= "", "native class power token missing")
        return M.ResolveContextColorReferences("class_power.current", { resourceToken = token, slot = slot })[1]
    end)
end
--- Places a color row's label and swatch; a resize callback moves a row that follows its section's width.
function Parts.PlaceColorRow(color, section, x, y, labelWidth)
    color._msuf2Title:ClearAllPoints()
    color._msuf2Title:SetPoint("TOPLEFT", section, "TOPLEFT", x, y)
    color._msuf2Title:SetWidth(labelWidth)
    color:SetHitRectInsets(-labelWidth - 12, 0, 0, 0)
    color:ClearAllPoints()
    color:SetPoint("TOPLEFT", section, "TOPLEFT", x + labelWidth + 12, y + 2)
end
local function ColorLabelWidth(section, x) return min(230, max(86, (section._msuf2Width or 720) - x - 76)) end
-- Shared completion keeps default resets, swatch geometry and badges with the
-- existing color owner, after either the legacy or schema typed binding.
function CP.FinishColorRow(ctx, color, section, x, y, labelWidthOverride, swatchWidth, defaultRGB)
    AttachNativeColorState(ctx, color)
    AttachDefaultColorBehavior(ctx, color, defaultRGB)
    if color._msuf2Title then
        local sx, sy = x or 0, y or 0
        labelWidthOverride = tonumber(labelWidthOverride)
        color:SetSize(tonumber(swatchWidth) or 44, 18)
        Parts.PlaceColorRow(color, section, sx, sy, labelWidthOverride or ColorLabelWidth(section, sx))
        if not labelWidthOverride then
            ctx:AddResizeCallback(function()
                -- A scope bar's own reflow may have moved the row.
                local _, _, _, _, titleY = color._msuf2Title:GetPoint()
                Parts.PlaceColorRow(color, section, sx, titleY, ColorLabelWidth(section, sx))
            end)
        end
        return color
    end
    return MoveWidget(color, section, x, y)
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
    return CP.FinishColorRow(ctx, color, section, x, y, labelWidthOverride, swatchWidth, defaultRGB)
end
local function ButtonAt(parent, label, x, y, width, onClick, semanticPath)
    local btn = T.Button(parent, label, width or 150, T.controlHeights.button)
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
-- A color row definition (Model/MSUF_Menu2_Model_Colors.lua) at x, y: the page adds only its layout. A row with an owner
-- scope of its own, no label key or the whole-profile undo binds that declaration; the rest are owned under the row's domain.
-- after: the page's own repaint once the row wrote.
local function RowColorAt(ctx, section, row, x, y, labelWidth, swatchWidth, after)
    local set = row.set
    if after then
        set = function(r, g, b, a)
            row.set(r, g, b, a)
            after()
        end
    end
    local declared = row.scope or row.unlabeled or row.wholeProfile
    local color = ColorValueAt(ctx, section, row.label, x, y, row.get, set, labelWidth, swatchWidth, Parts.RowMeta(row),
        row.default, declared and { scope = row.scope or "colors", applyDomain = row.domain,
            labelKey = not row.unlabeled and row.label or nil } or nil)
    color._msuf2ColorOpacityLocked, color._msuf2RuntimePreview = row.opacityLocked, row.runtimePreview
    return declared and color or Owned(color, row.domain)
end
-- A reset definition (Model) as a button at x, y, owned under its domain. after: the page's own repaint once it ran.
local function ResetAt(section, def, x, y, width, after)
    local action = def.action
    if after then
        action = function()
            def.action()
            after()
        end
    end
    return Owned(ButtonAt(section, def.label, x, y, width, action, def.path), def.domain)
end
-- The dispel type rows (Parts.DISPEL_ROWS): the switch repaints its swatch, a color write shows the switch on.
function CP.BuildDispelColorControls(ctx, dispel)
    for i, rows in ipairs(Parts.DISPEL_ROWS) do
        local switch, y = rows.switch, -104 - ((i - 1) * 38)
        local metadata, color, custom = Meta(switch.path)
        custom = Schema.Render(ctx, dispel, {
            kind = "toggle", view = "switch", labelKey = switch.label,
            id = metadata.controlId, scope = switch.scope, applyDomain = switch.domain, meta = metadata, get = switch.get,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.", set = function(value)
                switch.set(value)
                if color then color:SetRGB(rows.color.get()) end
            end,
        }, { x = 16, y = y, width = 250 })
        color = RowColorAt(ctx, dispel, rows.color, 330, y, 120, 44, function() if custom then custom:SetChecked(true) end end)
    end
end
local function ColorsSection(b, id, title, height, open)
    return Schema.Section(b:CollapsibleSection(id, title, height, open), "colors")
end
-- A section whose body builds after the click frame: open, in a visible frame of its own; closed, in a later build
-- stage of its category (Colors_Host), so its header still counts the modified colors.
local LATER_SECTION = { shell = function(body) Schema.Section(body, "colors") end, deferOpen = true }
local function LaterColorsSection(b, id, title, height, open, fill)
    return b:LazyCollapsibleSection(id, title, height, open, fill, LATER_SECTION)
end
-- Until first expansion only the header needs the model. Once built, the
-- swatches own the count, including picker changes between page refreshes.
function Parts.SwatchSection(ctx, builder, id, title, height, rows, fill)
    local function BuildBody(body, entry)
        entry._msuf2ModifiedColorCount = 0
        fill(body, rows)
        rows = nil
        ApplySectionModifiedBadge(entry)
    end
    local body = LaterColorsSection(builder, id, title, height, false, BuildBody)
    if rows then
        local entry, shown = body._msuf2CollapsibleEntry, {}
        M.TrackRefresh(ctx, function()
            if not rows then return end
            local count = 0
            for i = 1, #rows do
                local row = rows[i]
                shown[i] = shown[i] or ShownDefault(row.default or row[3]) or false
                if shown[i] and not MatchesRGB(shown[i], Parts.ReadSchemaColor(row)) then count = count + 1 end
            end
            entry._msuf2ModifiedColorCount = count
            ApplySectionModifiedBadge(entry)
        end)
    end
    return body
end
local Build = {}
-- Only the reaction/type sections use this row policy. Existing API fallbacks,
-- central input/history binding and canonical swatch completion keep their owners.
local UnitColorRows = { bind = function(ctx, control, row, kind)
    local key, defaults = row[2], row[3]
    local function Get()
        if kind == "color" then return Parts.ReadSchemaColor(row) end
        if row.get then return row.get() end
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
Parts.Build = Build
Parts.ButtonAt = ButtonAt
Parts.C_Timer = C_Timer
Parts.Card = Card
Parts.ColorValueAt = ColorValueAt
Parts.ColorsSection = ColorsSection
Parts.FONT = FONT
Parts.LabelAt = LabelAt
Parts.LaterColorsSection = LaterColorsSection
Parts.MoveWidget = MoveWidget
Parts.Owned = Owned
Parts.PixelLayoutRegion = PixelLayoutRegion
Parts.RegisterControl = RegisterControl
Parts.ResetAt = ResetAt
Parts.RowColorAt = RowColorAt
Parts.Schema = Schema
Parts.SchemaRows = SchemaRows
Parts.SetControlEnabled = SetControlEnabled
Parts.SetControlsEnabled = SetControlsEnabled
Parts.SliderAt = SliderAt
Parts.SwitchAt = SwitchAt
Parts.T = T
Parts.TrText = TrText
Parts.UnitColorRows = UnitColorRows
Parts.ValueDropdownAt = ValueDropdownAt
Parts.ValueSliderAt = ValueSliderAt
Parts.ValueSwitchAt = ValueSwitchAt
Parts.ValueToggleAt = ValueToggleAt
Parts.W = W
