local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 global Fonts page.
-- Binds shared/scoped font family, size, outline, shadow, alpha, and baseline controls.
-- Each setting is one definition of the model (Rows in Model/MSUF_Menu2_Model_Fonts.lua), which the unit editor's text
-- rows read too; this file only lays the rows out and refreshes its samples after a write.
local W = M.Widgets
local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
local T = M.Theme
local GP = M.GlobalPage
local Parts = M.GlobalFontsParts
local Core = Parts.Core
local Rows, FontRow = Parts.Rows, Parts.FontRow
local max = math.max
local min = math.min
local SetControlEnabled, SetControlsEnabled = W.SetControlEnabled, W.SetControlsEnabled
local G, NormalizeScopeKey, ScopeHasOverride = GP.G, GP.NormalizeScopeKey, GP.ScopeHasOverride
local ScopeWrite, CurrentFontScope, IsGFScope = GP.ScopeWrite, GP.CurrentFontScope, GP.IsGFScope
local FontScopeGet, FontScopeSet, FontOutlineGetFor = GP.FontScopeGet, GP.FontScopeSet, GP.FontOutlineGetFor
local FontTextColorModeGetFor, NormalizeFontKey = GP.FontTextColorModeGetFor, GP.NormalizeFontKey
local FontKeyGet, ApplyFonts = GP.FontKeyGet, GP.ApplyFonts
local Meta, CurrentFontScopeCanEdit = Parts.Meta, Parts.CurrentFontScopeCanEdit
local NameplateFontEditable, NormalizeTextAlpha = Parts.NameplateFontEditable, Parts.NormalizeTextAlpha
local ShadowMetrics, FontRenderingMode = Parts.ShadowMetrics, Parts.FontRenderingMode
local ShadowEditable, ShadowWaitReason, ShadowOpacityApply = Parts.ShadowEditable, Parts.ShadowWaitReason, Parts.ShadowOpacityApply
local ScopeOverrideOn, NameFormatEditor = Parts.ScopeOverrideOn, Parts.NameFormatEditor
local NameFormatHasLimit, NameLimitReason = Parts.NameFormatHasLimit, Parts.NameLimitReason
local UnitName, GroupName, CharacterNameParts = Parts.UnitName, Parts.GroupName, Parts.CharacterNameParts
local ApplyNameShortening, ConfiguredFontColorPreview = Parts.ApplyNameShortening, Parts.ConfiguredFontColorPreview
local GFNameUsesLocalScope, GFNameScopeGet = Parts.GFNameUsesLocalScope, Parts.GFNameScopeGet
local GFNameScopeSet, SharedNameShorteningEnabled = Parts.GFNameScopeSet, Parts.SharedNameShorteningEnabled
local SharedNameShorteningMax = Parts.SharedNameShorteningMax
local FontScopeValues, ResetFontOverrides = Parts.FontScopeValues, Parts.ResetFontOverrides
local SetFontOverride = Parts.SetFontOverride
local function PreviewFontKey()
    local key = FontKeyGet()
    if key == nil or key == "" then key = NormalizeFontKey(FontKeyGet() or "FRIZQT") end
    return key
end
local function PreviewFontFlags()
    local monochrome = FontScopeGet("fontMonochrome", false) == true
    local slug = FontScopeGet("fontSlug", false) == true
    if slug then monochrome = false end
    return Core.MSUF_ComposeFontFlags(FontOutlineGetFor(CurrentFontScope()), monochrome, slug)
end
local function ApplyPreviewFont(fs)
    if not (fs and fs.SetFont) then return end
    local key = PreviewFontKey()
    local size = max(10, min(22, tonumber(FontScopeGet("fontSize", 14)) or 14))
    local flags = PreviewFontFlags()
    local path = Core.MSUF_ResolveFontKeyPath(key, size, flags)
    if (not path or path == "") and key and key ~= "" then path = Core.MSUF_FetchFontPathFromLSM(key) end
    path = path or (STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF")
    path = Core.MSUF_ResolveFontPath(path, size, flags, key)
    path = Core.MSUF_ResolveSafeFontPath(path, size, flags, key)
    Core.MSUF_ApplyFontScaleAnimationMode(fs, flags)
    if not Core.MSUF_SetFontChecked(fs, path, size, flags) then
        Core.MSUF_SetFontChecked(fs, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags)
    end
    local c = ConfiguredFontColorPreview()
    c[4] = NormalizeTextAlpha(FontScopeGet("fontTextAlpha", 1))
    if fs.SetTextColor then fs:SetTextColor(c[1], c[2], c[3], c[4] or 1) end
    if fs.SetShadowOffset then
        local shadowOn = FontScopeGet("textBackdrop", true) == true
            and not tostring(flags):upper():find("SLUG", 1, true)
        if shadowOn then
            local a, x, y = ShadowMetrics()
            if fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, a) end
            fs:SetShadowOffset(x, y)
        else
            fs:SetShadowOffset(0, 0)
        end
    end
end
-- The Global Font sample repaints after a text style write once its body exists.
local function RepaintSample(sample, key)
    local repaint = sample[key]
    if repaint then repaint() end
end
--- Name Shortening: the group-frame scope edits its own name fields (or
--- follows Shared), every other scope edits the unit name keys of its
--- font scope. Split from BuildFonts, which hands in its row builder.
local function BuildGroupNameShortening(ctx, names, BuildNameShorteningControls, fontScopeReason)
    names._msuf2CursorY = -40
    local shorten, side, chars, noEllipsis
    local function RefreshGFNameShorteningUI()
        if M.RequestRefresh then M.RequestRefresh(ctx, "fonts-gf-name-shortening") elseif M.Refresh then M.Refresh(ctx) end
    end
    local controls = BuildNameShorteningControls(names, "Shorten group names", -194, GroupName,
        function(v)
            if not GFNameUsesLocalScope() then return end
            GFNameScopeSet("nameShortenEnabled", v and true or false)
            if v and (tonumber(GFNameScopeGet("nameMaxChars", 0)) or 0) <= 0 then GFNameScopeSet("nameMaxChars", SharedNameShorteningMax()) end
            ApplyFonts("MSUF2_GF_NAME_SHORTEN")
            RefreshGFNameShorteningUI()
        end)
    shorten, side, chars, noEllipsis = controls.shorten, controls.side, controls.chars, controls.noEllipsis
    local scopeNotice, gfNameShorteningControls = controls.scopeNotice, { side, chars, noEllipsis }
    if fontScopeReason and W.SetControlsDisabledReason then
        W.SetControlDisabledReason(shorten, fontScopeReason)
        W.SetControlsDisabledReason(gfNameShorteningControls, function(control)
            return fontScopeReason(control) or NameLimitReason(GroupName)
        end)
    end
    local function RefreshGFNameShorteningControls()
        local canEdit = CurrentFontScopeCanEdit()
        local enabled
        if GFNameUsesLocalScope() then
            enabled = GFNameScopeGet("nameShortenEnabled", (tonumber(GFNameScopeGet("nameMaxChars", 0)) or 0) > 0) == true
        else
            enabled = SharedNameShorteningEnabled()
        end
        SetControlEnabled(shorten, canEdit)
        SetControlsEnabled(gfNameShorteningControls, canEdit and NameFormatHasLimit(enabled))
        if GFNameUsesLocalScope() then
            scopeNotice:SetText("This group has its own text style. Name shortening from All frames does not reach it.")
        else
            scopeNotice:SetText("Same as All frames. Turn on Own text style above only when group names need different truncation.")
        end
    end
    controls.editor.RefreshControls = RefreshGFNameShorteningControls
    M.TrackRefresh(ctx, RefreshGFNameShorteningControls)
end

local nameplateFontScratch = {}
local function BuildNameplateNameShortening(ctx, names, fontScopeReason)
    local controls
    local function Enabled()
        local mode = MSUF.UF.Config.ResolveNameplateFont(nameplateFontScratch).nameDisplayFormat
        return mode == "CUT" or mode == "ABBREV_CUT"
    end
    local function Length()
        local spec = MSUF.UF.Config.ResolveNameplateFont(nameplateFontScratch)
        return spec.nameDisplayMax > 0 and spec.nameDisplayMax or spec.nameShortenMax
    end
    local function Refresh()
        local editable = CurrentFontScopeCanEdit()
        SetControlEnabled(controls["name_shortening.protected_format"], editable)
        SetControlEnabled(controls["name_shortening.max_length"], editable and Enabled())
    end
    local function Commit(enabled, length)
        if not CurrentFontScopeCanEdit() then return end
        local general = G()
        ScopeWrite("nameplates", "fontOverride", general, "nameFormat", enabled and "CUT" or "FULL")
        ScopeWrite("nameplates", "fontOverride", general, "shortenNameMaxChars", length)
        ApplyNameShortening("MSUF2_NAME_FORMAT")
        Refresh()
    end
    controls = Schema.Build(ctx, names, {
        { "flowToggle", "name_shortening.protected_format", nil, { "Shorten protected names" },
            get = Enabled, set = function(value) Commit(value, Length()) end,
            customSetReason = "Updates the prefix format and saves its effective length.",
            meta = Meta("name_shortening.protected_format", "setting", {
                settingKey = "nameplates.nameFormat",
                setting = { keys = { "nameplates.nameFormat", "nameplates.shortenNameMaxChars", "nameplates.fontOverride" } },
            }), domain = "global" },
        { "slider", "name_shortening.max_length", 6, { "Approx. name length", 4, 40, 1, 300 },
            get = Length, set = function(value) if Enabled() then Commit(true, value) end end,
            customSetReason = "Updates the prefix length for the nameplate scope.",
            meta = Meta("name_shortening.max_length", "setting", { step = 1, roundStep = true }), domain = "global" },
    }, ROW_OPTIONS)
    local shorten, length = controls["name_shortening.protected_format"], controls["name_shortening.max_length"]
    M.TrackRefresh(ctx, Refresh)
    if fontScopeReason and W.SetControlsDisabledReason then
        W.SetControlsDisabledReason({ shorten }, fontScopeReason)
        local enableReason = W.TurnOnReason("Shorten protected names", Enabled)
        W.SetControlsDisabledReason({ length }, function(control)
            return fontScopeReason(control) or enableReason(control)
        end)
    end
    if M.AddControlTooltip then
        M.AddControlTooltip(length, "Approx. name length",
            "About how many letters of a name stay visible before it is cut. Names with wide letters may show a little less.", { hook = true })
    end
end

local function BuildUnitNameShortening(ctx, names, BuildNameShorteningControls, fontScopeReason, ActiveFontOverrideLabels)
    local shorten, side, chars, noEllipsis, scopeNotice, nameShorteningControls
    local function CanEditNameShortening()
        return CurrentFontScopeCanEdit() and not IsGFScope(CurrentFontScope())
    end
    local function RefreshNameShorteningControls()
        local canEdit = CanEditNameShortening()
        local enabled = UnitName.Enabled()
        SetControlEnabled(shorten, canEdit)
        SetControlsEnabled(nameShorteningControls, canEdit and NameFormatHasLimit(enabled))
        SetControlEnabled(noEllipsis, canEdit and NameFormatHasLimit(enabled))
        if scopeNotice then
            local current = CurrentFontScope()
            if current == "shared" then
                local active = ActiveFontOverrideLabels()
                if #active > 0 then
                    T.SetTranslatedText(scopeNotice, "|cffffd200" .. M.Tr("Own text style:") .. "|r "
                        .. table.concat(active, ", ")
                        .. M.Tr(". Name shortening here does not reach them."))
                else
                    scopeNotice:SetText("Name shortening here reaches every unit and group frame without its own text style.")
                end
            elseif ScopeHasOverride(current, "fontOverride") then
                scopeNotice:SetText("Has its own text style. Name shortening from All frames does not reach it.")
            else
                scopeNotice:SetText("Same as All frames. Turn on Own text style above only when it needs different names.")
            end
        end
    end
    local function ApplyNameShorteningChange(reason)
        RefreshNameShorteningControls()
        ApplyNameShortening(reason)
    end
    local controls = BuildNameShorteningControls(names,
        CurrentFontScope() == "shared" and "Shorten names" or "Shorten unit names",
        -194, UnitName,
        function(v)
            FontScopeSet("shortenNames", v and true or false, "MSUF2_SHORTEN_NAMES", "shortenNames")
            ApplyNameShorteningChange("MSUF2_SHORTEN_NAMES")
        end)
    shorten, side, chars, noEllipsis, scopeNotice = controls.shorten, controls.side, controls.chars, controls.noEllipsis,
        controls.scopeNotice
    nameShorteningControls = { side, chars, noEllipsis }
    if fontScopeReason and W.SetControlsDisabledReason then
        W.SetControlsDisabledReason({ shorten, noEllipsis }, fontScopeReason)
        W.SetControlsDisabledReason(nameShorteningControls, function(control)
            return fontScopeReason(control) or NameLimitReason(UnitName)
        end)
    end
    controls.editor.RefreshControls = RefreshNameShorteningControls
    M.TrackRefresh(ctx, RefreshNameShorteningControls)
end

--- Name Shortening's body height and builder for the font scope the page is built for.
local function NameShorteningSection(ctx, BuildNameShorteningControls, fontScopeReason, ActiveFontOverrideLabels)
    local nameScope = CurrentFontScope()
    local partsHeight = CharacterNameParts and CharacterNameParts.rowHeight or 0
    if nameScope == "nameplates" then
        return 144, function(names) BuildNameplateNameShortening(ctx, names, fontScopeReason) end
    end
    if IsGFScope(nameScope) then
        return 420 + partsHeight, function(names)
            BuildGroupNameShortening(ctx, names, BuildNameShorteningControls, fontScopeReason)
        end
    end
    return 426 + (nameScope == "shared" and partsHeight or 0), function(names)
        BuildUnitNameShortening(ctx, names, BuildNameShorteningControls, fontScopeReason, ActiveFontOverrideLabels)
    end
end
-- Structurally distinct Fonts page layouts: all 7 unit scopes share one page
-- and rebind in place via M.Refresh; party and raid share the group layout.
local function FontLayoutVariant()
    local scope = CurrentFontScope()
    if scope == "shared" or scope == "nameplates" then return scope end
    if IsGFScope(scope) then return "group" end
    return "unit"
end
local function BuildFontsScope(ctx, b, scopeValues, ActiveFontOverrideLabels)
    local function RefreshFontsPage(reason)
        M.RequestRefresh(ctx, reason)
    end
    local scopeUI = GP.BuildScopeOverrideSection(ctx, b, {
        values = scopeValues,
        meta = Meta,
        getValue = function() return CurrentFontScope() end,
        selectorWriteTargets = "general._fontScopeKey",
        setValue = function(v)
            local beforeVariant = FontLayoutVariant()
            G()._fontScopeKey = NormalizeScopeKey(v)
            if FontLayoutVariant() ~= beforeVariant then
                if M.SelectPage then M.SelectPage(ctx.key) end
            else
                RefreshFontsPage("fonts-scope-switch")
            end
        end,
        hasOverride = function(value)
            return value ~= "shared" and ScopeHasOverride(value, "fontOverride")
        end,
        getOverride = ScopeOverrideOn,
        setOverride = function(v)
            SetFontOverride(CurrentFontScope(), v)
            RefreshFontsPage("fonts-scope-override")
        end,
        activeLabels = ActiveFontOverrideLabels,
        heightPad = 34,
        reset = function() ResetFontOverrides(ctx, scopeValues) end,
        hint = "All frames plus each unit's and group's own text style.",
        updateHint = function(hint, current, active, shared)
            if shared then
                if #active > 0 then
                    hint:SetText("All frames set the baseline. Frames and groups with their own text style keep their own settings.")
                else
                    hint:SetText("All frames set the baseline for units and group frames.")
                end
            elseif ScopeHasOverride(current, "fontOverride") then
                hint:SetText("Has its own text style. Changes in All frames do not reach it.")
            else
                hint:SetText("Same as All frames. Turn on Own text style only when it needs different fonts.")
            end
        end,
    })
    if M.AddTooltip and scopeUI then
        M.AddTooltip(scopeUI.override, "Own text style",
            CurrentFontScope() == "nameplates"
                and "Has its own text style. Changes in All frames do not reach it."
                or "Gives this frame or group its own text style, colors and name shortening. The font family always comes from All frames.",
            { hook = true, labelHit = true })
        M.AddTooltip(scopeUI.reset, "Reset font styles",
            "Resets custom text styles so all frames, groups and supported nameplates use the settings from All frames.", { hook = true })
    end
end
local function BuildGlobalFont(ctx, font, sample)
    local RefreshFontPreview
    local family = Rows.family
    local familyRow = FontRow(family, Meta)
    if familyRow[4] then familyRow[4][4] = { searchable = true } end
    familyRow.set = function(v)
        family.set(v)
        RefreshFontPreview()
    end
    -- The page's own hover: Nameplates explains its custom settings, the other scopes point at the Shared tab.
    familyRow.beforeBind = function(fontDrop)
        if M.AddTooltip then
            M.AddTooltip(fontDrop, family.label,
                CurrentFontScope() == "nameplates"
                    and "Has its own text style. Changes in All frames do not reach it."
                    or family.help,
                { hook = true })
        end
        if W.SetControlDisabledReason then
            W.SetControlDisabledReason(fontDrop, function()
                if family.enabled() then return nil end
                if CurrentFontScope() == "nameplates" then
                    return M.Tr("Same as All frames. Turn on Own text style only when it needs different fonts.")
                end
                return M.Tr("Set in All frames. Every frame uses the same font.")
            end)
        end
    end
    local fontDrop = Schema.Build(ctx, font, { familyRow }, ROW_OPTIONS)[family.path]
    local fontScopeInfo = Schema.Build(ctx, font, {
        { "text", "menu2.opt_fonts.font.fontScopeInfo", nil, { "Set in All frames. Every frame uses the same font.",
            374, -42, ctx.width - 402, T.colors.muted } },
    })["menu2.opt_fonts.font.fontScopeInfo"]
    if fontScopeInfo.SetShown then fontScopeInfo:SetShown(CurrentFontScope() ~= "shared" and CurrentFontScope() ~= "nameplates") end
    local preview = Schema.Custom(W.Text(font, "AaBbCc 12345 - Midnight Simple Unit Frames", 14, -82, ctx.width - 56,
        T.colors.text), { id = "menu2.opt_fonts.font.preview", kind = "preview", scope = ctx.key, applyDomain = "preview" })
    if preview.SetHeight then preview:SetHeight(28) end
    if preview.SetJustifyV then preview:SetJustifyV("MIDDLE") end
    RefreshFontPreview = function()
        local sharedScope = CurrentFontScope() == "shared"
        SetControlEnabled(fontDrop, sharedScope or NameplateFontEditable())
        if preview and preview.SetWidth then preview:SetWidth(ctx.width - 56) end
        if fontScopeInfo and fontScopeInfo.SetShown then fontScopeInfo:SetShown(CurrentFontScope() ~= "shared" and CurrentFontScope() ~= "nameplates") end
        if fontScopeInfo and fontScopeInfo.SetWidth then fontScopeInfo:SetWidth(ctx.width - 402) end
        ApplyPreviewFont(preview)
    end
    local function RefreshShadowPreview()
        if not (preview and preview.SetShadowOffset) then return end
        if FontScopeGet("textBackdrop", true) == true and FontRenderingMode() ~= "SLUG" then
            local alpha, x, y = ShadowMetrics()
            if preview.SetShadowColor then preview:SetShadowColor(0, 0, 0, alpha) end
            preview:SetShadowOffset(x, y)
        else
            preview:SetShadowOffset(0, 0)
        end
    end
    sample.font, sample.shadow = RefreshFontPreview, RefreshShadowPreview
    M.TrackRefresh(ctx, RefreshFontPreview)
end

-- The write stores the value and repaints the sample; the runtime refresh waits for ShadowOpacityApply.
local function BuildShadowOpacity(ctx, text, sample)
    local def, apply = Rows.shadowOpacity, ShadowOpacityApply()
    local row = FontRow(def, Meta)
    row.set = function(v)
        def.set(v)
        RepaintSample(sample, "shadow")
        apply.Queue()
    end
    row.beforeBind = function(shadowOpacity)
        if M.UsePercentInput then M.UsePercentInput(shadowOpacity) end
    end
    local shadowOpacity = Schema.Build(ctx, text, { row }, ROW_OPTIONS)[def.path]
    apply.control = shadowOpacity
    shadowOpacity:HookScript("OnMouseUp", apply.Flush)
    shadowOpacity:HookScript("OnHide", apply.Flush)
    return shadowOpacity
end

local function BuildFontBaseline(ctx, text)
    W.NextRow(text, 8)
    local row = FontRow(Rows.baseline, Meta)
    row.beforeBind = function(baseline) baseline:SetValueFormatter(Rows.baseline.format) end
    return Schema.Build(ctx, text, { row }, ROW_OPTIONS)[Rows.baseline.path]
end
local function BuildNameFormatPreview(ctx, parent, editor)
    local y = parent._msuf2CursorY or -100
    local original = Schema.Custom(W.Text(parent, "Example name", 14, y, ctx.width - 56, T.colors.muted),
        { id = "menu2.opt_fonts.name_shortening.source", kind = "preview", scope = ctx.key, applyDomain = "preview" })
    Schema.Build(ctx, parent, {
        { "text", "menu2.opt_fonts.name_shortening.resultLabel", nil, { "Shown as", 14, y - 26, 112, T.colors.muted } },
    })
    local value = Schema.Custom(W.Text(parent, "Name preview", 136, y - 26, ctx.width - 178, T.colors.text),
        { id = "menu2.opt_fonts.name_shortening.preview", kind = "preview", scope = ctx.key, applyDomain = "preview" })
    original:SetHeight(20)
    value:SetHeight(28)
    original:SetWordWrap(false)
    value:SetWordWrap(false)
    parent._msuf2CursorY = y - 76
    parent._msufNameFormatPreview = { original = original, value = value }
    editor.Refresh = function()
        local name = M.UnitNameSample.Name()
        original:SetText(string.format(M.Tr("Example name: %s"), name))
        ApplyPreviewFont(value)
        local mode = editor.GetMode()
        local cap = (mode == "CUT" or mode == "ABBREV_CUT") and editor.GetMax() or 0
        M.UnitNameSample.PaintFormat(value, name, mode, cap, not editor.GetNoEllipsis(), editor.GetSide())
    end
    M.TrackRefresh(ctx, editor.Refresh)
    editor.Refresh()
end

-- The name rows of a scope. `names` (UnitName or GroupName of the model) reads its name fields and sets the shortest
-- length; `setEnabled` is the scope's hidden Shorten switch.
local function FontNameControls(ctx, parent, label, noticeFallbackY, names, setEnabled)
    local editor = NameFormatEditor(names.Enabled, names.Side, names.Chars, names.NoEllipsis)
    local format = Schema.Build(ctx, parent, { FontRow(Rows.format, Meta, editor) }, ROW_OPTIONS)[Rows.format.path]
    BuildNameFormatPreview(ctx, parent, editor)
    local beforeLegacy = parent._msuf2CursorY
    local legacy = Schema.Build(ctx, parent, {
        { "flowToggle", "name_shortening.enabled", nil, { label },
            get = names.Enabled, customSetReason = "Updates per-scope font overrides and their matching legacy alias fields.",
                -- A search result of the hidden switch points at the format row that replaced it.
                set = setEnabled, meta = Meta("name_shortening.enabled", nil, { anchor = format }), domain = "global" },
    }, ROW_OPTIONS)["name_shortening.enabled"]
    W.SetControlShown(legacy, false)
    parent._msuf2CursorY = beforeLegacy
    local maxLength = FontRow(Rows.maxLength, Meta, editor, names.MIN)
    maxLength.beforeBind = function(widget)
        if names.Format then widget:SetValueFormatter(names.Format) end
    end
    local rows = { FontRow(Rows.style, Meta, editor), maxLength, FontRow(Rows.noEllipsis, Meta, editor) }
    if Rows.characterNameParts and CurrentFontScope() == "shared" then
        local parts = FontRow(Rows.characterNameParts, Meta)
        parts.set = function(value)
            Rows.characterNameParts.set(value)
            editor.Refresh()
        end
        rows[#rows + 1] = parts
    end
    local built = Schema.Build(ctx, parent, rows, ROW_OPTIONS)
    local controls = { editor = editor, shorten = legacy, side = built["name_shortening.style"],
        chars = built["name_shortening.max_length"], noEllipsis = built["name_shortening.no_ellipsis"],
        nameParts = built["name_shortening.character_name_parts"] }
    if W.SetControlDisabledReason and W.TurnOnReason then
        W.SetControlDisabledReason(format, W.TurnOnReason("Own text style", CurrentFontScopeCanEdit))
    end
    M.TrackRefresh(ctx, function() SetControlEnabled(format, CurrentFontScopeCanEdit()) end)
    if M.AddControlTooltip then M.AddControlTooltip(format, Rows.format.label, Rows.format.help, { hook = true }) end
    if CurrentFontScope() ~= "nameplates" then
        local scopeNoticeY = (parent._msuf2CursorY or noticeFallbackY or -194) - 8
        controls.scopeNotice = Schema.Build(ctx, parent, {
            { "text", "menu2.opt_fonts.name_shortening.scopeNotice", nil, { "", 14, scopeNoticeY, ctx.width - 28, T.colors.muted } },
        })["menu2.opt_fonts.name_shortening.scopeNotice"]
        if controls.scopeNotice.SetWordWrap then controls.scopeNotice:SetWordWrap(true) end
        if controls.scopeNotice.SetHeight then controls.scopeNotice:SetHeight(44) end
    end
    if M.AddControlTooltip then
        M.AddControlTooltip(controls.side, Rows.style.label, Rows.style.help, { hook = true })
        M.AddControlTooltip(controls.chars, Rows.maxLength.label, Rows.maxLength.help, { hook = true })
        M.AddControlTooltip(controls.noEllipsis, Rows.noEllipsis.label, Rows.noEllipsis.help, { hook = true, labelHit = true })
    end
    return controls
end

local function BuildFontTextColors(ctx, colors, fontScopeReason)
    -- The page repaints after a colour mode write (the health gradient button follows the HP mode).
    local function BindFontColorModeDropdown(parent, def)
        local row = FontRow(def, Meta)
        row.set = function(v)
            def.set(v)
            M.RequestRefresh(ctx, "health-text-color-mode")
        end
        return Schema.Build(ctx, parent, { row }, ROW_OPTIONS)[def.path]
    end
    local nameColor = BindFontColorModeDropdown(colors, Rows.colors[1])
    local npcColor = BindFontColorModeDropdown(colors, Rows.colors[2])
    local healthColor, powerColor
    if CurrentFontScope() ~= "nameplates" then
        healthColor = BindFontColorModeDropdown(colors, Rows.colors[3])
        powerColor = BindFontColorModeDropdown(colors, Rows.colors[4])
    end
    if W.AttachContextColorReferences then
        local defaultColor = W.AttachContextColorReferences(colors, { "font.default.current" }, {
            title = "Default font color",
            note = "Uses this Fonts scope's effective Default font color.",
            historySource = "menu:fonts-global-font-color",
            context = function() return { scope = CurrentFontScope() } end,
        })
        if defaultColor and CurrentFontScope() == "nameplates" then
            M.TrackRefresh(ctx, function() SetControlEnabled(defaultColor, CurrentFontScopeCanEdit()) end)
            if W.SetControlDisabledReason and W.TurnOnReason then
                W.SetControlDisabledReason(defaultColor, W.TurnOnReason("Own text style", CurrentFontScopeCanEdit))
            end
        end
    end
    local gradientColors
    if healthColor then
        gradientColors = Schema.Build(ctx, colors, {
            { "topButton", "gradientColors", nil, { "Health gradient stops", 280, T.controlHeights.button },
                anchor = { "BOTTOMLEFT", colors, "BOTTOMLEFT", 14, 16 },
                meta = Meta("colors.health_gradient_stops", "ephemeral", { searchIndexed = true }), domain = "contextColors",
                action = function()
                    if M.BlockCombatAction() then return end
                    local targets = M.ResolveContextColorReferences({
                        "health.gradient.low", "health.gradient.mid", "health.gradient.high",
                    }, { scope = CurrentFontScope() })
                    targets[1].label, targets[2].label, targets[3].label = "Low", "Mid", "High"
                    W.OpenContextColors(colors, { title = "Health gradient stops",
                        historySource = "menu:fonts-health-gradient-stops" }, targets)
                end },
        }).gradientColors
        GP.RegisterControl(gradientColors, Meta("colors.health_gradient_stops", "ephemeral", { searchIndexed = true }), "Health gradient stops", "button")
        M.TrackRefresh(ctx, function()
            SetControlEnabled(gradientColors, FontTextColorModeGetFor(CurrentFontScope(), "hp") == "HEALTH")
        end)
        if W.SetControlDisabledReason and W.SetValueReason then
            W.SetControlDisabledReason(gradientColors, W.SetValueReason("Health text color", "Health Gradient",
                function() return FontTextColorModeGetFor(CurrentFontScope(), "hp") == "HEALTH" end))
        end
    end
    local colorControls = { nameColor, npcColor }
    if healthColor then colorControls[#colorControls + 1] = healthColor end
    if powerColor then colorControls[#colorControls + 1] = powerColor end
    if M.AddControlTooltip then
        local tip, colorRows = { hook = true }, Rows.colors
        M.AddControlTooltip(nameColor, colorRows[1].label, colorRows[1].help, tip)
        M.AddControlTooltip(npcColor, colorRows[2].label, colorRows[2].help, tip)
        if healthColor then M.AddControlTooltip(healthColor, colorRows[3].label, colorRows[3].help, tip) end
    end
    if fontScopeReason and W.SetControlsDisabledReason then W.SetControlsDisabledReason(colorControls, fontScopeReason) end
    M.TrackRefresh(ctx, function()
        local scopeCanEdit = CurrentFontScopeCanEdit()
        SetControlsEnabled(colorControls, scopeCanEdit)
        SetControlEnabled(npcColor, scopeCanEdit and FontTextColorModeGetFor(CurrentFontScope(), "name") ~= "CUSTOM")
    end)
end

local function BuildFontStyle(ctx, text, sample, fontScopeReason)
    local RefreshScopedFontControls = M.RefreshProxy()
    -- A text style row: the model's write, then the sample, then the row's own follow-up.
    local function BindTextSegment(def, afterSet)
        local row = FontRow(def, Meta)
        row.set = function(v)
            def.set(v)
            RepaintSample(sample, "font")
            if afterSet then afterSet() end
        end
        return Schema.Build(ctx, text, { row }, ROW_OPTIONS)[def.path]
    end
    local outline = BindTextSegment(Rows.outline)
    local rendering = BindTextSegment(Rows.rendering, function() RefreshScopedFontControls() end)
    if M.AddTooltip then
        M.AddTooltip(rendering, Rows.rendering.helpTitle, Rows.rendering.help, { hook = true, owner = "ANCHOR_RIGHT" })
    end
    local shadow = BindTextSegment(Rows.shadow, function() RefreshScopedFontControls() end)
    local shadowOpacity = BuildShadowOpacity(ctx, text, sample)
    local shadowDistance = BindTextSegment(Rows.shadowDistance)
    local opacity = BindTextSegment(Rows.opacity)
    local baseline = BuildFontBaseline(ctx, text)
    local scopedFontControls = { outline, rendering, shadow, shadowOpacity, shadowDistance, opacity, baseline }
    if M.AddControlTooltip then
        local tip = { hook = true }
        M.AddControlTooltip(outline, Rows.outline.label, Rows.outline.help, tip)
        M.AddControlTooltip(shadow, Rows.shadow.label, Rows.shadow.help, tip)
        M.AddControlTooltip(baseline, Rows.baseline.label, Rows.baseline.help, tip)
    end
    -- Hover reasons: a scope without its own settings locks this page; the
    -- shadow sliders also wait for Text shadow (Slug is explained on hover).
    if fontScopeReason and W.SetControlsDisabledReason then
        W.SetControlsDisabledReason(scopedFontControls, fontScopeReason)
        W.SetControlsDisabledReason({ shadowOpacity, shadowDistance }, function(control)
            return fontScopeReason(control) or ShadowWaitReason(control)
        end)
    end
    RefreshScopedFontControls = RefreshScopedFontControls(function()
        SetControlsEnabled(scopedFontControls, CurrentFontScopeCanEdit())
        SetControlEnabled(shadow, Rows.shadow.enabled())
        local shadowEnabled = ShadowEditable()
        SetControlEnabled(shadowOpacity, shadowEnabled)
        SetControlEnabled(shadowDistance, shadowEnabled)
    end)
    M.TrackRefresh(ctx, RefreshScopedFontControls)
end

local function BuildFonts(ctx)
    local b = W.PageBuilder(ctx)
    local scopeValues = FontScopeValues()
    local function ActiveFontOverrideLabels(filter)
        local active = {}
        for i = 1, #scopeValues do
            local item = scopeValues[i]
            if item.value ~= "shared"
                and ScopeHasOverride(item.value, "fontOverride")
                and (not filter or filter(item.value))
            then
                active[#active + 1] = M.Tr(item.text or "")
            end
        end
        return active
    end
    local fontScopeReason = W.TurnOnReason and W.TurnOnReason("Own text style", CurrentFontScopeCanEdit)
    local function BuildNameShorteningControls(...)
        return FontNameControls(ctx, ...)
    end
    BuildFontsScope(ctx, b, scopeValues, ActiveFontOverrideLabels)
    -- The click frame builds every header and the Global Font body only: each later open body builds in a visible
    -- frame of its own after the page (under the Suite Skin's content fade when it runs), a closed body on its first
    -- open. Text style writes repaint the Global Font sample through `sample` once that body exists.
    local sample = {}
    local function Shell(body) Schema.Section(body, ctx.key) end
    local first, later = { shell = Shell }, { shell = Shell, deferOpen = true }
    local function Section(id, title, height, fill, opts)
        b:LazyCollapsibleSection(id, title, height, true, fill, opts or later)
    end
    Section("fonts_global_font", "Global Font", 146, function(font) BuildGlobalFont(ctx, font, sample) end, first)
    Section("fonts_text_style", "Text Style", 430, function(text) BuildFontStyle(ctx, text, sample, fontScopeReason) end)
    Section("fonts_name_power_colors", "Text Colors", 320, function(colors) BuildFontTextColors(ctx, colors, fontScopeReason) end)
    local namesHeight, BuildNames = NameShorteningSection(ctx, BuildNameShorteningControls, fontScopeReason, ActiveFontOverrideLabels)
    Section("fonts_name_shortening", "Name Shortening", namesHeight, BuildNames)
    ctx:SetContentHeight(math.abs(b.y) + 42)
end
M.RegisterPage("opt_fonts", { title = "Global Font", build = BuildFonts, version = 6, variantKey = FontLayoutVariant,
    viewStateKeys = { ["general._fontScopeKey"] = true } })
