local _, MSUF = ...
local M = MSUF.MSUF2
local W, T, GP, Parts = M.Widgets, M.Theme, M.GlobalPage, M.GlobalFontsParts
local UI, Rows, Core = Parts.List, Parts.Rows, Parts.Core
local Pixel = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_Menu2_Fonts.lua")
local Tr, Label, Button, Position = M.Tr, UI.Label, UI.Button, UI.Position
local floor, min, max = math.floor, math.min, math.max
local function Editor(names)
    return Parts.NameFormatEditor(names.Enabled, names.Side, names.Chars, names.NoEllipsis)
end
local unitNames, groupNames = Editor(Parts.UnitName), Editor(Parts.GroupName)
local plateScratch = {}
local function PlateSpec() return MSUF.UF.Config.ResolveNameplateFont(plateScratch) end
local function Limited(mode) return mode == "CUT" or mode == "ABBREV_CUT" end
local function ReadName(row)
    if row.scope == "nameplates" then
        local spec = PlateSpec()
        row.mode = Limited(spec.nameDisplayFormat) and "CUT" or "FULL"
        row.limit = spec.nameDisplayMax > 0 and spec.nameDisplayMax or spec.nameShortenMax
        row.side, row.dots = "RIGHT", false
    elseif GP.IsGFScope(row.scope) then
        row.mode, row.limit = groupNames.GetMode(), groupNames.GetMax()
        row.side, row.dots = groupNames.GetSide(), not groupNames.GetNoEllipsis()
    else
        row.mode, row.limit, row.dots, row.side = Parts.UnitName.Snapshot()
    end
end
function UI.ReadCore(row)
    local key = row.scope
    row.value = GP.FontKeyGet()
    row.face = row.value
    row.custom = GP.FontScopeHasCustom(key)
    if row.nameStatus then row.nameLock = row.nameStatus() end
    row.master = GP.FontOverrideGetFor(key)
    row.enabled = key == "shared" or key == "nameplates" and row.master
    row.source = key == "shared" and Tr("All frames") or row.master and Tr("Own text style")
        or row.custom and Tr("Individual overrides") or Tr("Global Font")
    row.tint = GP.FontTextColorModeGetFor(key, "name")
    row.hasColors = key ~= "nameplates" or row.master
    ReadName(row)
end
function UI.WriteFamily(row, value)
    if row.value == value or not Rows.family.enabled() then return end
    M.RunWithHistory(Tr("Font"), "menu:font-family", function() Rows.family.set(value) end)
end

local GRADIENT = { "health.gradient.low", "health.gradient.mid", "health.gradient.high" }
function UI.CoreColors(item)
    local key = item.scope
    local mode, refs = GP.FontTextColorModeGetFor, {}
    local groupColor = GP.IsGFScope(key) and GP.GroupFontRGB(key)
    local name = mode(key, "name")
    local hp, power
    if key ~= "nameplates" then hp, power = mode(key, "hp"), mode(key, "power") end
    local npc = name ~= "CUSTOM" and mode(key, "npc")
    if not groupColor then refs[1] = "font.default.current" end
    if name == "CLASS" or npc == "CLASS" or hp == "CLASS" then refs[#refs + 1] = "unit.class.current" end
    if npc == "NPC" then refs[#refs + 1] = "unit.npc.current" end
    if power == "RESOURCE" then refs[#refs + 1] = "power.current" end
    if hp == "HEALTH" then for _, id in ipairs(GRADIENT) do refs[#refs + 1] = id end end
    local targets = M.ResolveContextColorReferences(refs, { scope = key, unit = key })
    if key ~= "shared" then
        for _, target in ipairs(targets) do
            if target._msuf2ContextColorId ~= "font.default.nameplates" then
                target.label = (target.label or Tr("Color")) .. " (" .. Tr("Shared") .. ")"
            end
        end
    end
    if groupColor then targets[#targets + 1] = W.EditorGroupFontColorTarget(key, item.invoke) end
    if name == "CUSTOM" then targets[#targets + 1] = W.EditorNameColorTarget(key, item.invoke) end
    return targets
end

local function SetFace(fs, row, size, flags)
    local key = row.face
    local path = row.previewPath or row.fontPath or key and key ~= "" and key ~= "__BLIZZARD_CHAT_FONT__" and Core.MSUF_ResolveFontKeyPath(key, size, flags)
    path = path or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    if fs._fontListKey == path and fs._fontListFlags == flags and fs._fontListSize == size then return end
    path = Core.MSUF_ResolveSafeFontPath(path, size, flags, key)
    Core.MSUF_ApplyFontScaleAnimationMode(fs, flags)
    if Core.MSUF_SetFontChecked(fs, path, size, flags) then
        fs._fontListKey, fs._fontListFlags, fs._fontListSize = path, flags, size
    else
        fs._fontListKey = nil
        Core.MSUF_SetFontChecked(fs, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
    end
end

local function PaintCore(fs, row)
    local slug = GP.FontScopeGet("fontSlug", false) == true
    local flags = Core.MSUF_ComposeFontFlags(GP.FontOutlineGetFor(row.scope), not slug and GP.FontScopeGet("fontMonochrome", false), slug)
    local size = max(10, min(22, tonumber(GP.FontScopeGet("fontSize", 14)) or 14))
    SetFace(fs, row, size, flags)
    if not slug and GP.FontScopeGet("textBackdrop", true) then
        local a, x, y = Parts.ShadowMetrics()
        fs:SetShadowColor(0, 0, 0, a)
        fs:SetShadowOffset(x, y)
    else fs:SetShadowOffset(0, 0) end
    local color = Parts.ConfiguredFontColorPreview()
    local r, g, b = color[1], color[2], color[3]
    if row.tint == "CUSTOM" then r, g, b = Parts.CustomNameColorRGB(row.scope) end
    fs:SetTextColor(r, g, b, Parts.NormalizeTextAlpha(GP.FontScopeGet("fontTextAlpha", 1)))
end

local function Example(row)
    if row.scope == "target" or row.scope == "boss" or row.scope == "nameplates" then return "Ancient Stone Guardian" end
    return M.UnitNameSample.Name()
end
function UI.PaintExample(fs, row)
    if row.scope then
        local name = Example(row)
        if row.scope == "nameplates" then
            MSUF.Apply.Text(fs, name)
            fs:SetWidth(min(fs:GetWidth(), Limited(row.mode) and row.limit * 8 or 800))
        else
            M.UnitNameSample.PaintFormat(fs, name, row.mode, Limited(row.mode) and row.limit or 0, row.dots, row.side)
        end
        row.invoke(PaintCore, fs, row)
    else
        if row.sample then row:sample() end
        SetFace(fs, row, row.size and row.size > 0 and min(row.size, 21) or 14, row.flags or "")
        if row.shadow then
            local d = row.distance or 1
            fs:SetShadowColor(0, 0, 0, row.shadowAlpha or 1)
            fs:SetShadowOffset(d, -d)
        else fs:SetShadowOffset(0, 0) end
        fs:SetTextColor(row.r or 1, row.g or 1, row.b or 1, row.alpha or 1)
        MSUF.Apply.Text(fs, row.example or "AaBbCc 12345")
        if row.limit then fs:SetWidth(min(fs:GetWidth(), row.limit * 8)) end
    end
end

local function Section(ui, id, label, parent)
    local ctx = ui.ctx
    local frame = Pixel(CreateFrame("Frame", nil, parent))
    frame._msuf2SectionId, frame._msuf2PageKey, frame._msuf2PageEntry = id, ctx.key, ctx.entry
    local entry = { body = frame, header = frame, sectionId = id, pageKey = ctx.key, open = true }
    frame._msuf2CollapsibleEntry = entry
    if ctx.entry then
        ctx.entry.sections = ctx.entry.sections or {}
        ctx.entry.sections[id] = frame
    end
    local function Reveal(_, target)
        local scope = GP.CurrentFontScope()
        if type(target) == "table" then
            local raw = target.editorScope or (target.prepareKind == "editorScope" and target.prepareValue)
                or (target.settingKey or ""):match("^(gf_%w+)%.")
            if raw then
                if raw == "mythicraid" or raw == "mythic" or raw == "gf_mythicraid" then scope = "gf_mythicraid"
                elseif raw == "all frames" then scope = "shared"
                else scope = GP.NormalizeScopeKey(raw) end
            end
        end
        local row = ui.byId[scope] or ui.global
        UI.Clear(ui)
        UI.Select(ui, row, true)
        local y = (row == ui.global and 0 or row.top + 46) + (frame.offset or 0)
        ui.scroll:SetVerticalScroll(max(0, min(y, ui.child:GetHeight() - ui.height)))
        return frame
    end
    entry.SetOpenImmediate = function(open)
        if open then Reveal() elseif ui.selected then UI.Select(ui, ui.selected) end
    end
    M.SetSectionEnsureVisible(entry, Reveal)
    M.SetSearchTargetPrepare(frame, Reveal)
    W.RegisterSectionToggle(entry, ctx, label)
    frame.reveal = Reveal
    return frame
end

-- Keep the existing binding's metadata, search target, transaction and active scope on every invocation.
-- Bind the popup before the native history callback reads the active profile.
local function GuardScopeDropdown(ui, field)
    local changed = field._msuf2OnValueChanged
    field:HookScript("OnClick", function(self)
        if W.IsDropdownOpen(self) then UI.BeginEdit(self, ui.scope) else UI.EndEdit(self) end
    end)
    field:HookScript("OnHide", UI.EndEdit)
    field:SetOnValueChanged(function(value)
        local valid = UI.CurrentEdit(field, ui.scope)
        UI.EndEdit(field)
        if valid then changed(value) end
    end)
end
local function AddField(ui, parent, def, kind, getter, setter, values)
    local meta = Parts.Meta(def.path, def.metaClass, def.metaExact)
    local field
    if kind == "dropdown" or kind == "segment" then meta.reapplySelection = true end
    local function Read() return ui.scope.invoke(getter or def.get) end
    local function Write(v)
        if def.enabled and not ui.scope.invoke(def.enabled) then return end
        if meta.reapplySelection and v == Read() and (field.localValue or not GP.IsFrameScope(ui.scope.scope)) then return end
        ui.scope.invoke(setter or def.set, v)
        if def == Rows.shadowOpacity and field._msuf2SliderActive then
            ui.scope.invoke(PaintCore, ui.sample, ui.scope)
        elseif not ui.pendingLength then M.RequestRefresh(ui.ctx, "font-list-edit") end
    end
    local title = def.label
    local entries = values or def.values
    if kind == "slider" then
        local range = def.range
        field = W.Slider(parent, title, range[1] or 1, range[2], range[3], 270)
        if def.format then field:SetValueFormatter(def.format) end
        if def == Rows.shadowOpacity then M.UsePercentInput(field) end
        M.BindSlider(ui.ctx, field, Read, Write, meta)
    elseif kind == "toggle" then
        field = W.ToggleAt(parent, title, 0, 0, 240)
        M.BindToggle(ui.ctx, field, Read, Write, meta)
    elseif kind == "segment" then
        field = W.Segment(parent, title, entries, 360)
        M.BindSegment(ui.ctx, field, Read, Write, meta)
    else
        field = W.Dropdown(parent, title, entries, 250)
        M.BindDropdown(ui.ctx, field, Read, Write, meta)
        GuardScopeDropdown(ui, field)
    end
    M.ControlSchema.Owned(field, "opt_fonts", "global")
    GP.RegisterControl(field, meta, title, kind, entries)
    if def.help then M.AddControlTooltip(field, def.helpTitle or title, def.help, { hook = true }) end
    M.SetSearchTargetPrepare(field, function(self, target)
        parent.reveal(self, target)
        if parent == ui.namesPanel then self._msuf2ContextColorSearchAnchor = ui.cards end
    end)
    field.read, field.def = Read, def
    ui.fields[def.path] = field
    return field
end
local function PlaceField(ui, field, x, y, width, enabled)
    local def = field.def
    W.MoveWidget(field, field:GetParent(), x, -y, width)
    W.SetControlShown(field, true)
    if enabled == nil then enabled = not def.enabled or ui.scope.invoke(def.enabled) end
    W.SetControlEnabled(field, enabled)
    field._msuf2Refreshing = true
    if field.SetChecked and field._msuf2ControlKind == "toggle" then field:SetChecked(field.read())
    else field:SetValue(field.read()) end
    field._msuf2Refreshing = nil
end

local styleFields = {
    { Rows.outline, "fontOutline" }, { Rows.rendering, "fontSlug" }, { Rows.opacity, "fontTextAlpha" },
    { Rows.shadow, "textBackdrop" }, { Rows.shadowOpacity, "fontShadowOpacity" },
    { Rows.shadowDistance, "fontShadowDistance" }, { Rows.baseline, "fontBaselineOffset" },
    { Rows.colors[1], "nameColorMode" }, { Rows.colors[2], "nameNpcClassColor" },
    { Rows.colors[3], "colorHealthTextByHealth" }, { Rows.colors[4], "colorPowerTextByType" },
}
local function StyleSources(ui, row)
    local overrides, key = M.UnitEditorOverrides, row.scope
    local editable = row.custom and GP.IsFrameScope(key)
    local choices = {}
    for _, pair in ipairs(styleFields) do
        local def, field = pair[1], pair[2]
        local own = editable and overrides.FrameValue(key, "font", field) ~= nil
        local control = ui.fields[def.path]
        if control.localValue ~= own then
            control.localValue = own
            T.SetTranslatedText(control._msuf2Title, Tr(def.label) .. (own and "  |cffffb252*|r" or ""))
        end
        if own then choices[#choices + 1] = { value = field, text = Tr(def.label) } end
    end
    ui.inherit.values = choices
    ui.inherit:SetShown(#choices > 0)
    ui.inherit:SetText(Tr("Use global") .. "...", true)
end
local function ChangeInheritance(ui, key)
    local row = ui.selected
    if not row or not row.scope or not GP.IsFrameScope(row.scope) or M.BlockCombatAction() then return end
    for _, pair in ipairs(styleFields) do
        if pair[2] == key then
            M.RunWithHistory(Tr(pair[1].label), "menu:font-inherit:" .. key, function()
                row.invoke(M.UnitEditorOverrides.UseAllFrames, row.scope, "font", key)
            end, row.scope)
            UI.Refresh(ui)
            return
        end
    end
end

local function StyleFields(ui)
    -- These lists read the active frame when opened, even after the editor has moved.
    local function ScopedChoices(choices)
        return function() return ui.scope.invoke(choices, ui.scope.scope) end
    end
    local host = ui.core
    local style = Section(ui, "fonts_text_style", "Text Style", host)
    local colors = Section(ui, "fonts_name_power_colors", "Text Colors", host)
    ui.style, ui.colors = style, colors
    ui.own = AddField(ui, style, { path = "scope.override.enabled", label = "Use saved text style" }, "toggle",
        Parts.ScopeOverrideOn, function(v) Parts.SetFontOverride(GP.CurrentFontScope(), v) end)
    ui.status = Label(style, "", 230, -7, 300, T.colors.muted)
    ui.inherit = W.Dropdown(style, "", {}, 158)
    ui.inherit._msuf2Title:Hide()
    ui.inherit:SetOnValueChanged(function(key) ChangeInheritance(ui, key) end)
    GuardScopeDropdown(ui, ui.inherit)
    local function OutlineChoices()
        if Parts.FontRenderingMode() == "SLUG" then return { Rows.outline.values[1], Rows.outline.values[3] } end
        return Rows.outline.values
    end
    local function Outline()
        local choice = Rows.outline.get()
        if choice == "THICKOUTLINE" and Parts.FontRenderingMode() == "SLUG" then return "OUTLINE" end
        return choice
    end
    local function WriteOutline(choice)
        if choice == "THICKOUTLINE" and Parts.FontRenderingMode() == "SLUG" then return end
        Rows.outline.set(choice)
    end
    ui.outline = AddField(ui, style, Rows.outline, "dropdown", Outline, WriteOutline, ScopedChoices(OutlineChoices))
    ui.rendering = AddField(ui, style, Rows.rendering, "dropdown")
    ui.opacity = AddField(ui, style, Rows.opacity, "dropdown")
    ui.baseline = AddField(ui, style, Rows.baseline, "slider")
    ui.shadow = AddField(ui, style, Rows.shadow, "dropdown")
    ui.distance = AddField(ui, style, Rows.shadowDistance, "dropdown")
    local pending = Parts.ShadowOpacityApply()
    ui.shadowAlpha = AddField(ui, style, Rows.shadowOpacity, "slider", nil, function(v)
        Rows.shadowOpacity.set(v)
        pending.Queue()
    end)
    pending.control, ui.flush = ui.shadowAlpha, pending.Flush
    ui.shadowAlpha:HookScript("OnMouseUp", function()
        pending.Flush()
        M.RequestRefresh(ui.ctx, "font-shadow")
    end)
    ui.shadowAlpha:HookScript("OnHide", pending.Flush)
    for _, def in ipairs(Rows.colors) do
        AddField(ui, colors, def, "dropdown", nil, nil, ScopedChoices(def.values))
    end
    -- Old exact links now focus the same health dropdown that owns the gradient.
    local gradient = Button(colors, "Health gradient stops", 1, 1, M.Noop)
    gradient:Hide()
    local meta = Parts.Meta("colors.health_gradient_stops", "ephemeral", { searchIndexed = true })
    meta.anchor = ui.fields[Rows.colors[3].path]
    GP.RegisterControl(gradient, meta, "Health gradient stops", "button")
    M.SetSearchTargetPrepare(gradient, colors.reveal)
    ui.sample = UI.Sample(style, 0, 0, 300)
    ui.sample:SetHeight(32)
end
local function LayoutStyle(ui, row, y)
    local w = ui.width - 30
    local half = floor((w - 16) / 2)
    local third = floor((w - 32) / 3)
    local p = ui.style
    Position(p, ui.core, 14, y, w)
    p.offset = y
    local show = row.scope ~= "shared"
    if show then PlaceField(ui, ui.own, 0, 1, 200, true) else W.SetControlShown(ui.own, false) end
    ui.status:SetShown(show)
    T.SetTranslatedText(ui.status, row.source)
    row.invoke(StyleSources, ui, row)
    Position(ui.inherit, p, w - 158, 0)
    ui.status:SetWidth(max(40, w - (ui.inherit:IsShown() and 400 or 236)))
    local h = show and 36 or 6
    PlaceField(ui, ui.outline, 0, h, third)
    PlaceField(ui, ui.rendering, third + 16, h, third)
    PlaceField(ui, ui.opacity, (third + 16) * 2, h, third)
    h = h + 62
    PlaceField(ui, ui.shadow, 0, h, third)
    PlaceField(ui, ui.shadowAlpha, third + 16, h, third)
    PlaceField(ui, ui.distance, (third + 16) * 2, h, third)
    h = h + 62
    PlaceField(ui, ui.baseline, 0, h, half)
    Position(ui.sample, p, half + 16, h + 15 - row.invoke(Rows.baseline.get), half)
    UI.PaintExample(ui.sample, row)
    h = h + 64
    p:SetHeight(h)
    y = y + h
    local c = ui.colors
    c.offset = y
    Position(c, ui.core, 14, y, w)
    local limit = row.scope == "nameplates" and 2 or 4
    local columns = w >= 960 and limit or 2
    local width = floor((w + 16) / columns) - 16
    for i, def in ipairs(Rows.colors) do
        local field = ui.fields[def.path]
        if i <= limit then
            PlaceField(ui, field, ((i - 1) % columns) * (width + 16), floor((i - 1) / columns) * 60, width)
        else W.SetControlShown(field, false) end
    end
    c:SetHeight(60 * limit / columns)
    return y + c:GetHeight() + 6
end

local function CurrentEditor()
    return GP.IsGFScope(GP.CurrentFontScope()) and groupNames or unitNames
end
local function Mode()
    if GP.CurrentFontScope() == "nameplates" then
        return Limited(PlateSpec().nameDisplayFormat) and "CUT" or "FULL"
    end
    return CurrentEditor().GetMode()
end
local function ChangeMode(mode)
    if GP.CurrentFontScope() == "nameplates" then
        if not Parts.NameplateFontEditable() then return end
        local spec = PlateSpec()
        local value = spec.nameDisplayMax > 0 and spec.nameDisplayMax or spec.nameShortenMax
        GP.ScopeWrite("nameplates", "fontOverride", GP.G(), "nameFormat", mode)
        GP.ScopeWrite("nameplates", "fontOverride", GP.G(), "shortenNameMaxChars", value)
        Parts.ApplyNameShortening("MSUF2_NAME_FORMAT")
    else
        CurrentEditor().SetMode(mode)
    end
end
local function Length()
    if GP.CurrentFontScope() == "nameplates" then
        local spec = PlateSpec()
        return spec.nameDisplayMax > 0 and spec.nameDisplayMax or spec.nameShortenMax
    end
    return CurrentEditor().GetMax()
end
local function SetLength(v)
    if not Limited(Mode()) then return end
    if GP.CurrentFontScope() == "nameplates" then
        if Parts.NameplateFontEditable() then
            GP.ScopeWrite("nameplates", "fontOverride", GP.G(), "shortenNameMaxChars", v)
            Parts.ApplyNameShortening("MSUF2_NAME_FORMAT")
        end
    else CurrentEditor().SetMax(v) end
end

local function FormatCards(ui, p)
    local cards = Pixel(CreateFrame("Frame", nil, p))
    cards.buttons = {}
    local names = { "Full name", "Shorten", "Initials", "Initials + shorten" }
    for i, choice in ipairs(Rows.format.values) do
        local b = Button(cards, "", 150, 56, M.Noop)
        b._msuf2Value = choice.value
        b.title = Label(b, names[i], 9, -8, 130, T.colors.muted)
        b.example = UI.Sample(b, 9, -27, 130)
        b.GetText = function(self) return self.title:GetText() end
        b.example:SetHeight(22)
        cards.buttons[i] = b
        M.AddTooltip(b, choice.text, Rows.format.help, { hook = true })
    end
    function cards:SetValue(mode)
        self.value = mode
        for _, b in ipairs(self.buttons) do b:SetActive(mode == b._msuf2Value) end
    end
    function cards:GetValue() return self.value end
    cards._msuf2Title = Label(cards, Rows.format.label, 0, 0, 100)
    cards._msuf2Title:Hide()
    local meta = Parts.Meta(Rows.format.path)
    meta.reapplySelection = true
    M.BindSegment(ui.ctx, cards, function() return ui.scope.invoke(Mode) end, function(mode)
        if mode == ui.scope.mode then
            local scope = ui.scope.scope
            if not GP.IsFrameScope(scope) then return end
            local entry = GP.DB()[scope]
            if entry and entry.nameFormat == mode and MSUF.UF.FontKeyOwned(entry, "nameFormat") then return end
        end
        ui.scope.invoke(ChangeMode, mode)
        M.RequestRefresh(ui.ctx, "font-format")
    end, meta)
    GP.RegisterControl(cards, meta, Rows.format.label, "segment", Rows.format.values)
    M.ControlSchema.Owned(cards, "opt_fonts", "global")
    M.SetSearchTargetPrepare(cards, p.reveal)
    ui.cards = cards
    ui.fields[Rows.format.path] = cards
end

local function NameSample(ui, row, limit)
    local text = ui.input:GetText()
    if not text or text == "" then text = Example(row) end
    local plate = row.scope == "nameplates"
    for i, button in ipairs(ui.cards.buttons) do
        if not plate or i <= 2 then
            local mode = button._msuf2Value
            local sample = button.example
            if plate then
                MSUF.Apply.Text(sample, text)
                sample:SetWidth(min(button:GetWidth() - 18, i == 2 and limit * 8 or 800))
            else
                M.UnitNameSample.PaintFormat(sample, text, mode, Limited(mode) and limit or 0, row.dots, row.side)
            end
        end
    end
    if plate then
        MSUF.Apply.Text(ui.result, text)
        ui.result:SetWidth(min(ui.width * 0.4, Limited(row.mode) and limit * 8 or 800))
    else
        M.UnitNameSample.PaintFormat(ui.result, text, row.mode, Limited(row.mode) and limit or 0, row.dots, row.side)
    end
    row.invoke(PaintCore, ui.result, row)
end

local function Names(ui)
    local p = Section(ui, "fonts_name_shortening", "Name Shortening", ui.core)
    ui.namesPanel = p
    ui.namesTitle = Label(p, "Name Shortening", 0, -6, 250)
    ui.nameLock = Label(p, "", 0, -32, 400, T.colors.muted)
    ui.nameLock:SetWordWrap(true)
    ui.nameLock:SetHeight(44)
    ui.nameLock:SetJustifyV("TOP")
    ui.restore = Button(p, "Use global", 126, 23, function()
        if M.BlockCombatAction() then return end
        local row = ui.scope
        row.invoke(GP.ResetFontNamesFor, row.scope)
        M.RequestRefresh(ui.ctx, "restore-font-names")
    end)
    FormatCards(ui, p)
    local function Side() return CurrentEditor().GetSide() end
    local function Dots() return not CurrentEditor().GetNoEllipsis() end
    ui.side = AddField(ui, p, Rows.style, "segment", Side, function(v) CurrentEditor().SetSide(v) end,
        M.ValueTextList("RIGHT", "Keep start", "LEFT", "Keep end"))
    ui.noDots = AddField(ui, p, { path = Rows.noEllipsis.path, label = 'Add ".."', help = "Add two dots to show where the name was shortened." },
        "toggle", Dots, function(v) CurrentEditor().SetNoEllipsis(not v) end)
    local function DraftLength()
        if ui.pendingLength and UI.CurrentEdit(ui.length, ui.scope) then return ui.pendingLength end
        ui.pendingLength = nil
        return Length()
    end
    ui.length = AddField(ui, p, Rows.maxLength, "slider", DraftLength, function(v)
        if ui.length._msuf2SliderActive then
            if not ui.pendingLength then UI.BeginEdit(ui.length, ui.scope) end
            ui.pendingLength = v
            NameSample(ui, ui.scope, v)
        else SetLength(v) end
    end)
    local function CommitLength()
        local v = UI.CurrentEdit(ui.length, ui.scope) and ui.pendingLength
        UI.EndEdit(ui.length)
        ui.pendingLength = nil
        if v and not M.BlockCombatAction() and v ~= ui.scope.invoke(Length) then
            ui.scope.invoke(SetLength, v)
            M.RequestRefresh(ui.ctx, "font-length")
        end
    end
    ui.length:HookScript("OnMouseUp", CommitLength)
    ui.length:HookScript("OnHide", function(self) UI.EndEdit(self) ui.pendingLength = nil end)
    -- Old search and command links still point at the format picker.
    local legacy = AddField(ui, p, { path = "name_shortening.enabled", label = "Shorten names" },
        "toggle", function() return Limited(Mode()) end, function(v) ChangeMode(v and "CUT" or "FULL") end)
    W.SetControlShown(legacy, false)
    legacy._msuf2ContextColorSearchAnchor = ui.cards
    local protected = AddField(ui, p, { path = "name_shortening.protected_format", label = "Shorten protected names",
        metaClass = "setting", metaExact = { settingKey = "nameplates.nameFormat" } },
        "toggle", function() return Limited(Mode()) end, function(v)
            if ui.scope == ui.plate then ChangeMode(v and "CUT" or "FULL") end
        end)
    W.SetControlShown(protected, false)
    protected._msuf2ContextColorSearchAnchor = ui.cards
    M.SetSearchTargetPrepare(protected, function() p.reveal(nil, { editorScope = "nameplates" }) end)
    if Rows.characterNameParts then ui.parts = AddField(ui, p, Rows.characterNameParts, "segment") end
    local input = W.TextInput(p, "Example name", 250)
    input:SetMaxLetters(64)
    input._msuf2Title:Hide()
    ui.input = input
    ui.result = UI.Sample(p, 0, 0, 300)
    ui.result:SetHeight(26)
    ui.exampleHint = Label(input, "", 8, -5, 210, T.colors.muted)
    input:HookScript("OnTextChanged", function(self)
        ui.exampleHint:SetShown(self:GetText() == "")
        NameSample(ui, ui.scope, ui.scope.limit)
    end)
    input:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    input:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    ui.note = Label(p, "About how many letters of a name stay visible before it is cut. Names with wide letters may show a little less.",
        0, 0, 360, T.colors.muted)
end

local function LayoutNames(ui, row)
    local p, width = ui.namesPanel, ui.width - 30
    local plate, limit = row.scope == "nameplates", Limited(row.mode)
    local enabled = not plate or row.master and not row.nameLock
    Position(p, ui.core, 14, 8, width)
    local owned = row.custom and not plate and row.invoke(GP.HasFontNamesFor, row.scope)
    ui.restore:SetShown(owned ~= nil and owned ~= false)
    ui.nameLock:SetShown(plate and row.nameLock ~= nil)
    ui.cards:SetShown(not row.nameLock)
    ui.input:SetShown(not row.nameLock)
    ui.result:SetShown(not row.nameLock)
    if row.nameLock then
        ui.nameLock:SetText(row.nameLock)
        ui.nameLock:SetWidth(width)
        for _, widget in ipairs({ ui.length, ui.side, ui.noDots, ui.parts }) do W.SetControlShown(widget, false) end
        ui.note:Hide()
        p:SetHeight(80)
        return 92
    end
    Position(ui.restore, p, width - 126, 0)
    Position(ui.cards, p, 0, 32, width)
    ui.cards:SetHeight(56)
    ui.cards:SetValue(row.mode)
    local n = plate and 2 or 4
    local bw = floor((width + 8) / n) - 8
    for i, b in ipairs(ui.cards.buttons) do
        b:SetShown(i <= n)
        if i <= n then
            Position(b, ui.cards, (i - 1) * (bw + 8), 0, bw)
            b.title:SetWidth(bw - 18)
            b.example:SetWidth(bw - 18)
            if i == 1 then b.title:SetText(Tr(plate and "Full width" or "Full name")) end
            if i == 2 then b.title:SetText(Tr(plate and "Limit width" or "Shorten")) end
            W.SetControlEnabled(b, enabled)
        end
    end
    local y = 96
    W.SetControlShown(ui.length, limit)
    W.SetControlShown(ui.side, limit and not plate)
    W.SetControlShown(ui.noDots, limit and not plate)
    ui.note:SetShown(plate and limit)
    if limit then
        ui.length._msuf2Refreshing = true
        ui.length:SetMinMaxValues(GP.IsGFScope(row.scope) and 1 or 4, plate and 40 or max(30, row.limit))
        ui.length._msuf2Refreshing = nil
        ui.length._msuf2Title:SetText(Tr(plate and "Approx. name length" or "Max name length"))
        local lw = plate and floor(width * 0.44) or max(210, floor(width * 0.42))
        PlaceField(ui, ui.length, 0, y, lw, enabled)
        if plate then
            Position(ui.note, p, lw + 18, y + 15, width - lw - 20)
            ui.note:SetHeight(36)
            ui.note:SetWordWrap(true)
        else
            PlaceField(ui, ui.side, lw + 16, y, width - lw - 132, true)
            PlaceField(ui, ui.noDots, width - 98, y + 24, 76, true)
        end
        y = y + 62
    end
    local ew = floor(width * 0.47)
    Position(ui.input, p, 0, y, ew)
    ui.exampleHint:SetWidth(ew - 24)
    ui.exampleHint:SetText(Example(row))
    Position(ui.result, p, ew + 20, y, width - ew - 24)
    NameSample(ui, row, row.limit)
    y = y + 37
    if ui.parts then
        W.SetControlShown(ui.parts, row == ui.global)
        if row == ui.global then
            PlaceField(ui, ui.parts, 0, y, min(520, width), true)
            y = y + 62
        end
    end
    p:SetHeight(y)
    return y + 12
end

-- Rebind a small pool of native controls when a module text is expanded.
-- The module supplies its regular getters, gates, setters and history behavior.
local function Commit(widget, v)
    local f = widget.field
    if not f or M.BlockCombatAction() or not f.enabled() or f.get() == v then return end
    if widget.editTarget and not UI.CurrentEdit(widget, widget.row) then return end
    f.set(v)
    if not widget.row.mod then M.RequestRefresh(widget.ctx, "font-module") end
end
local function Slot(ui, kind, i)
    local pool, host = ui.slots[kind], ui.other
    local field = pool[i]
    if field then return field end
    if kind == "slider" then
        field = W.Slider(host, "", 0, 100, 1, 260)
        -- Enter and focus loss commit through the numeric edit, independently of dragging.
        local edit = field.editBox
        edit:HookScript("OnEditFocusGained", function(self)
            UI.BeginEdit(self, field.row)
            self.editField = field.field.id
        end)
        edit:HookScript("OnEditFocusLost", UI.EndEdit)
        edit:HookScript("OnHide", UI.EndEdit)
        function edit:_msuf2CurrentEdit()
            return UI.CurrentEdit(self, field.row) and self.editField == field.field.id
        end
        field:HookScript("OnValueChanged", function(self, v)
            if self.painting or self._msuf2Refreshing then return end
            if self._msuf2SliderActive then
                if not self.editTarget then UI.BeginEdit(self, self.row) end
                self.pending = v
            else Commit(self, v) end
        end)
        field:HookScript("OnMouseUp", function(self)
            if self.pending ~= nil then Commit(self, self.pending) end
            UI.EndEdit(self)
        end)
        field:HookScript("OnHide", UI.EndEdit)
    elseif kind == "toggle" then
        field = W.ToggleAt(host, "", 0, 0, 180)
        field:SetScript("OnClick", function(self)
            local f = self.field
            if f then Commit(self, not f.get()) self:SetChecked(f.get()) end
        end)
    else
        field = W.Dropdown(host, "", {}, 220)
        field:HookScript("OnClick", function(self)
            if W.IsDropdownOpen(self) then UI.BeginEdit(self, self.row) else UI.EndEdit(self) end
        end)
        field:HookScript("OnHide", UI.EndEdit)
        field:SetOnValueChanged(function(v)
            Commit(field, v)
            UI.EndEdit(field)
            if field.field then field:SetValue(field.field.get()) end
        end)
    end
    field.ctx = ui.ctx
    pool[i] = field
    return field
end
local function BindSlot(ui, f, n, x, y, w)
    local field = Slot(ui, f.kind, n)
    if field.row ~= ui.selected or field.field and field.field.id ~= f.id
        or field.editTarget and not UI.CurrentEdit(field, ui.selected) then
        field:Hide()
        UI.EndEdit(field)
    end
    field.row, field.field, field.painting = ui.selected, f, true
    local caption = f.kind == "toggle" and field._msuf2Label or field._msuf2Title
    if caption then T.SetTranslatedText(caption, f.label) end
    W.MoveWidget(field, ui.other, x, -y - (f.kind == "toggle" and 18 or 0), w - (f.kind == "toggle" and 32 or 0))
    W.SetControlShown(field, true)
    if f.kind == "toggle" then
        field:SetChecked(f.get())
    elseif f.kind == "slider" then
        field:SetMinMaxValues(f.min, f.max)
        field:SetValueStep(f.step or 1)
        field._msuf2Step = f.step or 1
        field:SetValueFormatter(f.format)
        field:SetValue(field.pending or f.get())
    else
        field.values = f.values
        field:SetValue(f.get())
    end
    W.SetControlEnabled(field, f.enabled())
    field.painting = nil
end
local function LayoutOther(ui, item)
    local w, panel = ui.width - 30, ui.other
    local fields = item.fields and item:fields() or {}
    local counts = { toggle = 0, slider = 0, dropdown = 0 }
    local columns = w >= 960 and 3 or 2
    local width = floor((w + 16) / columns) - 16
    T.SetTranslatedText(ui.otherTitle, item.group .. "  /  " .. item.label)
    Position(ui.otherTitle, panel, 14, 14, w - 175)
    Position(ui.openPage, panel, w - 132, 8)
    ui.openPage:SetShown(item.open ~= nil)
    Position(ui.info, panel, 14, 42, w)
    T.SetTranslatedText(ui.info, item.reason or item.source)
    for i, f in ipairs(fields) do
        counts[f.kind] = counts[f.kind] + 1
        BindSlot(ui, f, counts[f.kind], 14 + (i - 1) % columns * (width + 16), 70 + floor((i - 1) / columns) * 62, width)
    end
    for kind, pool in pairs(ui.slots) do
        for i = counts[kind] + 1, #pool do
            pool[i].field = nil
            W.SetControlShown(pool[i], false)
        end
    end
    return 78 + math.ceil(#fields / columns) * 62
end
function UI.LayoutDetails(ui, row)
    local details = ui.details
    if not row then details:Hide() return 0 end
    local core = row.scope ~= nil
    ui.core:SetShown(core)
    ui.other:SetShown(not core)
    local h
    if core then
        h = LayoutStyle(ui, row, LayoutNames(ui, row))
    else
        h = LayoutOther(ui, row)
    end
    details:SetSize(ui.width, h)
    details:Show()
    return h + 4
end

function UI.BuildDetails(ui)
    local host = ui.details
    ui.fields, ui.slots = {}, { toggle = {}, dropdown = {}, slider = {} }
    local core = Pixel(CreateFrame("Frame", nil, host))
    core:SetAllPoints(host)
    ui.core = core
    local global = Section(ui, "fonts_global_font", "Global Font", core)
    global:SetPoint("TOPLEFT")
    global:SetSize(1, 1)
    StyleFields(ui)
    Names(ui)
    local other = Pixel(CreateFrame("Frame", nil, host))
    other:SetAllPoints(host)
    ui.other = other
    ui.otherTitle = Label(other, "", 0, 0, 300)
    ui.info = Label(other, "", 0, 0, 300, T.colors.muted)
    ui.openPage = Button(other, "Open settings", 142, 25, function()
        if M.BlockCombatAction() then return end
        local row = ui.selected
        if row and row.open then row:open() end
    end)
end

M.RegisterPage("opt_fonts", { title = "Global Font", build = UI.Build, version = 7,
    viewStateKeys = { ["general._fontScopeKey"] = true } })
