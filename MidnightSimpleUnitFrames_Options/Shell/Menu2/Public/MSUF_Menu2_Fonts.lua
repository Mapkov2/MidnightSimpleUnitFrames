local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this page calls by their global names: required here at
-- load, resolved through MSUF.Require on first use (see Core in Model/MSUF_Menu2_Model_Fonts.lua).
M.RequireGlobals("Shell/Menu2/Public/MSUF_Menu2_Fonts.lua", {
    "MSUF_NormalizeStoredFontKeys",
})
local C_Timer = M.MenuTimer or C_Timer

-- Menu2 global Fonts page.
-- Binds shared/scoped font family, size, outline, shadow, alpha, and baseline controls.
-- The settings, value lists and writers are the model (Model/MSUF_Menu2_Model_Fonts.lua); this file only builds the rows.
local W = M.Widgets
local Schema = M.ControlSchema
local ROW_OPTIONS = Schema.UnitOptions()
local T = M.Theme
local GP = M.GlobalPage
local Parts = M.GlobalFontsParts
local Core = Parts.Core
local VT = M.ValueTextList
local max = math.max
local min = math.min
local SetControlEnabled, SetControlsEnabled = W.SetControlEnabled, W.SetControlsEnabled
local G, NormalizeScopeKey, ScopeHasOverride = GP.G, GP.NormalizeScopeKey, GP.ScopeHasOverride
local ScopeWrite, CurrentFontScope, IsGFScope = GP.ScopeWrite, GP.CurrentFontScope, GP.IsGFScope
local FontScopeGet, FontScopeSet, FontOutlineGetFor = GP.FontScopeGet, GP.FontScopeSet, GP.FontOutlineGetFor
local FontOutlineSetFor, FontTextColorModeGetFor = GP.FontOutlineSetFor, GP.FontTextColorModeGetFor
local FontTextColorModeSetFor, NormalizeFontKey = GP.FontTextColorModeSetFor, GP.NormalizeFontKey
local FontValues, FontKeyGet, FontKeySet, ApplyFonts = GP.FontValues, GP.FontKeyGet, GP.FontKeySet, GP.ApplyFonts
local Meta, CurrentFontScopeCanEdit = Parts.Meta, Parts.CurrentFontScopeCanEdit
local NameplateFontEditable, NormalizeBaselineOffset = Parts.NameplateFontEditable, Parts.NormalizeBaselineOffset
local NormalizeTextAlpha, NormalizeShadowOpacity = Parts.NormalizeTextAlpha, Parts.NormalizeShadowOpacity
local NormalizeShadowDistance, SetFontAndApply = Parts.NormalizeShadowDistance, Parts.SetFontAndApply
local SetShadowAndApply, SetShadowValueWithoutApply = Parts.SetShadowAndApply, Parts.SetShadowValueWithoutApply
local ShadowMetrics, FontRenderingMode = Parts.ShadowMetrics, Parts.FontRenderingMode
local SetFontRenderingMode, NameFormatEditor = Parts.SetFontRenderingMode, Parts.NameFormatEditor
local NameFormatHasLimit, NameFormatLimitReason = Parts.NameFormatHasLimit, Parts.NameFormatLimitReason
local GroupName, CharacterNameParts = Parts.GroupName, Parts.CharacterNameParts
local ApplyNameShortening, ConfiguredFontColorPreview = Parts.ApplyNameShortening, Parts.ConfiguredFontColorPreview
local GFNameUsesLocalScope, GFNameScopeGet = Parts.GFNameUsesLocalScope, Parts.GFNameScopeGet
local GFNameScopeSet, SharedNameShorteningEnabled = Parts.GFNameScopeSet, Parts.SharedNameShorteningEnabled
local SharedNameShorteningMax, NameColorValues = Parts.SharedNameShorteningMax, Parts.NameColorValues
local NPCColorValues, HealthColorValues = Parts.NPCColorValues, Parts.HealthColorValues
local PowerColorValues, SHADOW_OPACITY_APPLY_DELAY = Parts.PowerColorValues, Parts.SHADOW_OPACITY_APPLY_DELAY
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
--- Name Shortening: the group-frame scope edits its own name fields (or
--- follows Shared), every other scope edits the unit name keys of its
--- font scope. Split from BuildFonts, which hands in its row builder.
local function BuildGroupNameShortening(ctx, b, BuildNameShorteningControls, fontScopeReason)
    local names = Schema.Section(b:CollapsibleSection("fonts_name_shortening", "Name Shortening",
        420 + (CharacterNameParts and CharacterNameParts.rowHeight or 0), true), ctx.key)
    names._msuf2CursorY = -40
    local shorten, side, chars, noEllipsis
    local function RefreshGFNameShorteningUI()
        if M.RequestRefresh then M.RequestRefresh(ctx, "fonts-gf-name-shortening") elseif M.Refresh then M.Refresh(ctx) end
    end
    local controls = BuildNameShorteningControls(names, "Shorten group names", GroupName.MIN, -194,
        GroupName.Enabled,
        function(v)
            if not GFNameUsesLocalScope() then return end
            GFNameScopeSet("nameShortenEnabled", v and true or false)
            if v and (tonumber(GFNameScopeGet("nameMaxChars", 0)) or 0) <= 0 then GFNameScopeSet("nameMaxChars", SharedNameShorteningMax()) end
            ApplyFonts("MSUF2_GF_NAME_SHORTEN")
            RefreshGFNameShorteningUI()
        end,
        GroupName.Side,
        GroupName.Chars,
        GroupName.NoEllipsis,
        GroupName.Format)
    shorten, side, chars, noEllipsis = controls.shorten, controls.side, controls.chars, controls.noEllipsis
    local scopeNotice, gfNameShorteningControls = controls.scopeNotice, { side, chars, noEllipsis }
    if fontScopeReason and W.SetControlsDisabledReason then
        local function LimitReason()
            return not NameFormatHasLimit(GroupName.Enabled()) and NameFormatLimitReason() or nil
        end
        W.SetControlDisabledReason(shorten, fontScopeReason)
        W.SetControlsDisabledReason(gfNameShorteningControls, function(control)
            return fontScopeReason(control) or LimitReason()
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
            scopeNotice:SetText("This group scope uses custom font settings. Shared name-shortening changes will not affect it until the override is reset.")
        else
            scopeNotice:SetText("This group scope follows Shared name shortening. Turn on custom " ..
                "settings above only when group names need different truncation.")
        end
    end
    controls.editor.RefreshControls = RefreshGFNameShorteningControls
    M.TrackRefresh(ctx, RefreshGFNameShorteningControls)
end

local function BuildNameplateNameShortening(ctx, b, fontScopeReason)
    local names = Schema.Section(b:CollapsibleSection("fonts_name_shortening", "Name Shortening", 144, true), ctx.key)
    local controls
    local function Enabled()
        local mode = MSUF.UF.Config.ResolveNameplateFont({}).nameDisplayFormat
        return mode == "CUT" or mode == "ABBREV_CUT"
    end
    local function Length()
        local spec = MSUF.UF.Config.ResolveNameplateFont({})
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

local function BuildFontsNameShortening(ctx, b, BuildNameShorteningControls, fontScopeReason, ActiveFontOverrideLabels)
    local nameScope = CurrentFontScope()
    if nameScope == "nameplates" then
        return BuildNameplateNameShortening(ctx, b, fontScopeReason)
    end
    if IsGFScope(nameScope) then
        BuildGroupNameShortening(ctx, b, BuildNameShorteningControls, fontScopeReason)
    else
        local hasNameParts = nameScope == "shared" and CharacterNameParts
        local height = nameScope == "nameplates" and 382 or 426
        local names = Schema.Section(b:CollapsibleSection("fonts_name_shortening", "Name Shortening",
            height + (hasNameParts and CharacterNameParts.rowHeight or 0), true), ctx.key)
        local shorten, side, chars, noEllipsis, scopeNotice, nameShorteningControls
        local function CanEditNameShortening()
            return CurrentFontScopeCanEdit() and not IsGFScope(CurrentFontScope())
        end
        local function NameShorteningEnabled()
            return FontScopeGet("shortenNames", false, "shortenNames") and true or false
        end
        local function RefreshNameShorteningControls()
            local canEdit = CanEditNameShortening()
            local enabled = NameShorteningEnabled()
            SetControlEnabled(shorten, canEdit)
            SetControlsEnabled(nameShorteningControls, canEdit and NameFormatHasLimit(enabled))
            SetControlEnabled(noEllipsis, canEdit and NameFormatHasLimit(enabled))
            if scopeNotice then
                local current = CurrentFontScope()
                if current == "shared" then
                    local active = ActiveFontOverrideLabels()
                    if #active > 0 then
                        T.SetTranslatedText(scopeNotice, "|cffffd200" .. M.Tr("Font overrides active:") .. "|r "
                            .. table.concat(active, ", ")
                            .. M.Tr(". Shared name-shortening changes do not affect those scopes."))
                    else
                        scopeNotice:SetText("Shared name shortening affects all unit names and group frames unless a scope has custom font settings.")
                    end
                elseif ScopeHasOverride(current, "fontOverride") then
                    scopeNotice:SetText("This scope uses custom font settings. Shared name-shortening changes will not affect it until the override is reset.")
                else
                    scopeNotice:SetText("This scope follows Shared name shortening. Turn on custom settings above only when this scope needs different names.")
                end
            end
        end
        local function ApplyNameShorteningChange(reason)
            RefreshNameShorteningControls()
            ApplyNameShortening(reason)
        end
        local controls = BuildNameShorteningControls(names,
            nameScope == "shared" and "Shorten names" or "Shorten unit names",
            4, -194, NameShorteningEnabled,
            function(v)
                FontScopeSet("shortenNames", v and true or false, "MSUF2_SHORTEN_NAMES", "shortenNames")
                ApplyNameShorteningChange("MSUF2_SHORTEN_NAMES")
            end,
            function() return FontScopeGet("shortenNameClipSide", "LEFT") end,
            function() return tonumber(FontScopeGet("shortenNameMaxChars", 6)) or 6 end,
            function() return not FontScopeGet("shortenNameShowDots", true) end)
        shorten, side, chars, noEllipsis, scopeNotice = controls.shorten, controls.side, controls.chars, controls.noEllipsis,
            controls.scopeNotice
        nameShorteningControls = { side, chars, noEllipsis }
        if fontScopeReason and W.SetControlsDisabledReason then
            local function LimitReason()
                return not NameFormatHasLimit(NameShorteningEnabled()) and NameFormatLimitReason() or nil
            end
            W.SetControlsDisabledReason({ shorten, noEllipsis }, fontScopeReason)
            W.SetControlsDisabledReason(nameShorteningControls, function(control)
                return fontScopeReason(control) or LimitReason()
            end)
        end
        controls.editor.RefreshControls = RefreshNameShorteningControls
        M.TrackRefresh(ctx, RefreshNameShorteningControls)
    end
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
            G()._fontScopeKey = NormalizeScopeKey(v)
            if M.SelectPage then M.SelectPage(ctx.key) end
        end,
        hasOverride = function(value)
            return value ~= "shared" and ScopeHasOverride(value, "fontOverride")
        end,
        getOverride = function()
            local key = CurrentFontScope()
            return key ~= "shared" and ScopeHasOverride(key, "fontOverride")
        end,
        setOverride = function(v)
            SetFontOverride(CurrentFontScope(), v)
            RefreshFontsPage("fonts-scope-override")
        end,
        activeLabels = ActiveFontOverrideLabels,
        heightPad = 34,
        reset = function() ResetFontOverrides(ctx, scopeValues) end,
        hint = "Shared baseline plus per-unit and group-frame font overrides.",
        updateHint = function(hint, current, active, shared)
            if shared then
                if #active > 0 then
                    hint:SetText("Shared font settings are the baseline. Active overrides keep their own font and name-shortening settings.")
                else
                    hint:SetText("Shared font settings are the baseline for units and group frames.")
                end
            elseif ScopeHasOverride(current, "fontOverride") then
                hint:SetText("This scope is using custom font settings. Shared changes will not affect it until the override is reset.")
            else
                hint:SetText("This scope follows Shared font settings. Turn on custom settings here only when this scope needs different fonts.")
            end
        end,
    })
    if M.AddTooltip and scopeUI then
        M.AddTooltip(scopeUI.override, "Use custom settings for this scope",
            CurrentFontScope() == "nameplates"
                and "This scope is using custom font settings. Shared changes will not affect it until the override is reset."
                or "Gives this scope its own text style, colors and name shortening, so Shared changes stop reaching it. The font family always stays shared.",
            { hook = true, labelHit = true })
        M.AddTooltip(scopeUI.reset, "Reset",
            "Turns off custom font settings on every unit and group scope at once, so they all follow Shared again.", { hook = true })
    end
end
local function BuildGlobalFont(ctx, b)
    local font = Schema.Section(b:CollapsibleSection("fonts_global_font", "Global Font", 146, true), ctx.key)
    local RefreshFontPreview
    local fontDrop = Schema.Build(ctx, font, {
        { "dropdown", "font.family", nil, { "Font (SharedMedia)", function() return FontValues(false) end, 340 },
        get = function() return FontKeyGet() end,
        customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(v)
            FontKeySet(v)
            Core.MSUF_NormalizeStoredFontKeys()
            ApplyFonts("MSUF2_FONT_KEY")
            RefreshFontPreview()
        end,
        meta = Meta("font.family"), domain = "global",
        beforeBind = function(fontDrop)
            if M.AddTooltip then
                M.AddTooltip(fontDrop, "Font (SharedMedia)",
                    CurrentFontScope() == "nameplates"
                        and "This scope is using custom font settings. Shared changes will not affect it until the override is reset."
                        or "The typeface for all unit and group frame text; every scope shares it. " ..
                            "Fonts other addons register through SharedMedia also appear here.",
                    { hook = true })
            end
            if W.SetControlDisabledReason then
                W.SetControlDisabledReason(fontDrop, function()
                    if CurrentFontScope() == "shared" or NameplateFontEditable() then return nil end
                    if CurrentFontScope() == "nameplates" then
                        return M.Tr("This scope follows Shared font settings. " ..
                            "Turn on custom settings here only when this scope needs different fonts.")
                    end
                    return M.Tr("Set in All frames (the Shared tab). Every frame uses the same font.")
                end)
            end
        end },
    }, ROW_OPTIONS)["font.family"]
    local fontScopeInfo = Schema.Build(ctx, font, {
        { "text", "menu2.opt_fonts.font.fontScopeInfo", nil, { "Set in All frames (the Shared tab). Every frame uses the same font.",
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
    M.TrackRefresh(ctx, RefreshFontPreview)
    return RefreshFontPreview, RefreshShadowPreview
end

local function BuildShadowOpacity(ctx, text, RefreshShadowPreview)
    local shadowOpacity
    local shadowOpacityApplyTimer
    local shadowOpacityApplyPending
    local shadowOpacityApplyScope
    local function CancelShadowOpacityApplyTimer()
        if shadowOpacityApplyTimer and shadowOpacityApplyTimer.Cancel then
            shadowOpacityApplyTimer:Cancel()
        end
        shadowOpacityApplyTimer = nil
    end
    local function FlushShadowOpacityApply()
        if not shadowOpacityApplyPending then return end
        shadowOpacityApplyPending = nil
        CancelShadowOpacityApplyTimer()
        M.RequestGeneralDomains("MSUF2_FONT_SHADOW_OPACITY", {
            history = false,
            preview = true,
            applyAll = false,
            fonts = true,
            fontScope = shadowOpacityApplyScope or CurrentFontScope(),
        })
        shadowOpacityApplyScope = nil
    end
    local function QueueShadowOpacityApply()
        shadowOpacityApplyPending = true
        shadowOpacityApplyScope = CurrentFontScope()
        CancelShadowOpacityApplyTimer()
        -- A drag updates only the single sample FontString. The runtime refresh
        -- is committed once by OnMouseUp, never once per OnValueChanged tick.
        if shadowOpacity._msuf2SliderActive then return end
        if C_Timer and C_Timer.NewTimer then
            shadowOpacityApplyTimer = C_Timer.NewTimer(SHADOW_OPACITY_APPLY_DELAY, FlushShadowOpacityApply)
        else
            FlushShadowOpacityApply()
        end
    end
    shadowOpacity = Schema.Build(ctx, text, {
        { "slider", "text_style.shadow.opacity", 1, { "Shadow opacity", 0.20, 1, 0.05, 300 },
        get = function()
            local alpha = ShadowMetrics()
            return alpha
        end,
        customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(v)
            SetShadowValueWithoutApply("fontShadowOpacity", NormalizeShadowOpacity(v))
            RefreshShadowPreview()
            QueueShadowOpacityApply()
        end,
        meta = Meta("text_style.shadow.opacity", "setting", { step = 0.05 }), domain = "global",
        beforeBind = function(shadowOpacity)
            if M.UsePercentInput then M.UsePercentInput(shadowOpacity) end
        end },
    }, ROW_OPTIONS)["text_style.shadow.opacity"]
    shadowOpacity:HookScript("OnMouseUp", FlushShadowOpacityApply)
    shadowOpacity:HookScript("OnHide", FlushShadowOpacityApply)
    return shadowOpacity
end

local function BuildFontBaseline(ctx, text)
    W.NextRow(text, 8)
    return Schema.Build(ctx, text, {
        { "slider", "text_style.baseline", 0, { "Baseline", -4, 4, 1, 300 },
        get = function() return NormalizeBaselineOffset(FontScopeGet("fontBaselineOffset", 0)) end,
        customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
            set = function(v) SetFontAndApply("fontBaselineOffset", NormalizeBaselineOffset(v), "MSUF2_FONT_BASELINE") end,
        meta = Meta("text_style.baseline", "setting", { step = 1, roundStep = true }), domain = "global",
        beforeBind = function(baseline)
            baseline:SetValueFormatter(function(v)
                v = NormalizeBaselineOffset(v)
                if v > 0 then return "+" .. tostring(v) .. " px" end
                return tostring(v) .. " px"
            end)
        end },
    }, ROW_OPTIONS)["text_style.baseline"]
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

local function FontNameControls(ctx, parent, label, minChars, noticeFallbackY, getEnabled, setEnabled, getSide, getChars,
    getNoEllipsis, formatChars)
    local editor = NameFormatEditor(getEnabled, getSide, getChars, getNoEllipsis)
    local format = Schema.Build(ctx, parent, {
        { "dropdown", "name_shortening.format", nil, { "Name format", VT(
            "FULL", "Full name", "CUT", "Shorten to length",
            "ABBREV", "Abbreviate words", "ABBREV_CUT", "Abbreviate and shorten"), 430 },
            get = editor.GetMode, set = editor.SetMode,
            customSetReason = "Updates the name format and its length, clipping and ellipsis settings together.",
            meta = Meta("name_shortening.format"), domain = "global" },
    }, ROW_OPTIONS)["name_shortening.format"]
    BuildNameFormatPreview(ctx, parent, editor)
    local beforeLegacy = parent._msuf2CursorY
    local legacy = Schema.Build(ctx, parent, {
        { "flowToggle", "name_shortening.enabled", nil, { label },
            get = getEnabled, customSetReason = "Updates per-scope font overrides and their matching legacy alias fields.",
                set = setEnabled, meta = Meta("name_shortening.enabled"), domain = "global" },
    }, ROW_OPTIONS)["name_shortening.enabled"]
    W.SetControlShown(legacy, false)
    parent._msuf2CursorY = beforeLegacy
    local rows = {
        { "segment", "name_shortening.style", nil,
            { "Truncation style", VT("LEFT", "Keep end (last letters)", "RIGHT", "Keep start (first letters)"), 430 },
            get = editor.GetSide, customSetReason = "Updates per-scope font overrides and their matching legacy alias fields.", set = editor.SetSide,
                meta = Meta("name_shortening.style"), domain = "global" },
        { "slider", "name_shortening.max_length", minChars or 4, { "Max name length", minChars or 4, 30, 1, 300 },
            get = editor.GetMax, customSetReason = "Updates per-scope font overrides and their matching legacy alias fields.", set = editor.SetMax,
            meta = Meta("name_shortening.max_length", "setting", { step = 1, roundStep = true }), domain = "global",
            beforeBind = function(widget)
                if formatChars then widget:SetValueFormatter(formatChars) end
            end },
        { "flowToggle", "name_shortening.no_ellipsis", nil, { "No Ellipsis (truncate without ..)" },
            get = editor.GetNoEllipsis, customSetReason = "Updates per-scope font overrides and their matching legacy alias fields.",
                set = editor.SetNoEllipsis, meta = Meta("name_shortening.no_ellipsis"), domain = "global" },
    }
    if CharacterNameParts and CurrentFontScope() == "shared" then
        rows[#rows + 1] = { "segment", "name_shortening.character_name_parts", nil,
            { "Character names (all frames)", CharacterNameParts.values, 430 },
            get = CharacterNameParts.Get, customSetReason = "Updates per-scope font overrides and their matching legacy alias fields.",
                set = function(value)
                    CharacterNameParts.Set(value)
                    editor.Refresh()
                end,
            meta = Meta("name_shortening.character_name_parts"), domain = "global" }
    end
    local built = Schema.Build(ctx, parent, rows, ROW_OPTIONS)
    local controls = { editor = editor, shorten = legacy, side = built["name_shortening.style"],
        chars = built["name_shortening.max_length"], noEllipsis = built["name_shortening.no_ellipsis"],
        nameParts = built["name_shortening.character_name_parts"] }
    if W.SetControlDisabledReason and W.TurnOnReason then
        W.SetControlDisabledReason(format, W.TurnOnReason("Use custom settings for this scope", CurrentFontScopeCanEdit))
    end
    M.TrackRefresh(ctx, function() SetControlEnabled(format, CurrentFontScopeCanEdit()) end)
    if M.AddControlTooltip then
        M.AddControlTooltip(format, "Name format",
            "Choose a method, then use Max name length for limited names. Abbreviated words keep the last word. The preview follows every change.",
            { hook = true })
    end
    if CurrentFontScope() ~= "nameplates" then
        local scopeNoticeY = (parent._msuf2CursorY or noticeFallbackY or -194) - 8
        controls.scopeNotice = Schema.Build(ctx, parent, {
            { "text", "menu2.opt_fonts.name_shortening.scopeNotice", nil, { "", 14, scopeNoticeY, ctx.width - 28, T.colors.muted } },
        })["menu2.opt_fonts.name_shortening.scopeNotice"]
        if controls.scopeNotice.SetWordWrap then controls.scopeNotice:SetWordWrap(true) end
        if controls.scopeNotice.SetHeight then controls.scopeNotice:SetHeight(44) end
    end
    if M.AddControlTooltip then
        M.AddControlTooltip(controls.side, "Truncation style",
            "Chooses which side of a long name is cut. Keep end drops the front, which helps when many names start the same way.", { hook = true })
        M.AddControlTooltip(controls.chars, "Max name length",
            "About how many letters of a name stay visible before it is cut. Names with wide letters may show a little less.", { hook = true })
        M.AddControlTooltip(controls.noEllipsis, "No Ellipsis (truncate without ..)",
            "Shortened names end at the cut without the .. marker. Only names that are actually too long are affected.", { hook = true, labelHit = true })
    end
    return controls
end

local function BuildFontTextColors(ctx, b)
    local function BindFontColorModeDropdown(parent, label, values, kind, path)
        return Schema.Build(ctx, parent, {
            { "dropdown", path, nil, { label, values, 280 },
            get = function() return FontTextColorModeGetFor(CurrentFontScope(), kind) end,
            customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
                set = function(v)
                    FontTextColorModeSetFor(CurrentFontScope(), kind, v)
                    M.RequestRefresh(ctx, "health-text-color-mode")
                end,
            meta = Meta(path), domain = "global" },
        }, ROW_OPTIONS)[path]
    end
    local colors = Schema.Section(b:CollapsibleSection("fonts_name_power_colors", "Text Colors", 320, true), ctx.key)
    local nameColor = BindFontColorModeDropdown(colors, "Player Name Color", NameColorValues, "name", "colors.player_name")
    local npcColor = BindFontColorModeDropdown(colors, "NPC / Boss Name Color", NPCColorValues, "npc", "colors.npc_name")
    local healthColor, powerColor
    if CurrentFontScope() ~= "nameplates" then
        healthColor = BindFontColorModeDropdown(colors, "HP Text Color", HealthColorValues, "hp", "colors.colorHealthTextByHealth")
        powerColor = BindFontColorModeDropdown(colors, "Power Text Color", PowerColorValues, "power", "colors.colorPowerTextByType")
    end
    if W.AttachContextColorReferences then
        local defaultColor = W.AttachContextColorReferences(colors, { "font.default.current" }, {
            title = "Default Font Color",
            note = "Uses this Fonts scope's effective Default font color.",
            historySource = "menu:fonts-global-font-color",
            context = function() return { scope = CurrentFontScope() } end,
        })
        if defaultColor and CurrentFontScope() == "nameplates" then
            M.TrackRefresh(ctx, function() SetControlEnabled(defaultColor, CurrentFontScopeCanEdit()) end)
            if W.SetControlDisabledReason and W.TurnOnReason then
                W.SetControlDisabledReason(defaultColor, W.TurnOnReason("Use custom settings for this scope", CurrentFontScopeCanEdit))
            end
        end
    end
    local gradientColors
    if healthColor then
        gradientColors = Schema.Build(ctx, colors, {
            { "topButton", "gradientColors", nil, { "Health gradient stops", 280, 26 },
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
    end
    return nameColor, npcColor, healthColor, powerColor
end

local function BuildFontStyle(ctx, b, RefreshFontPreview, RefreshShadowPreview, fontScopeReason)
    local RefreshScopedFontControls = M.RefreshProxy()
    local text = Schema.Section(b:CollapsibleSection("fonts_text_style", "Text Style", 430, true), ctx.key)
    local function BindTextSegment(label, values, width, getValue, setValue, path, afterSet)
        return Schema.Build(ctx, text, {
            { "segment", path, nil, { label, values, width },
            get = getValue,
            customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(v)
                setValue(v)
                RefreshFontPreview()
                if afterSet then afterSet() end
            end,
            meta = Meta(path), domain = "global" },
        }, ROW_OPTIONS)[path]
    end
    local outline = Schema.Build(ctx, text, {
        { "segment", "text_style.outline", nil, { "Outline", VT("OUTLINE", "Outline", "THICKOUTLINE", "Thick Outline", "NONE", "None"), 420 },
        get = function() return FontOutlineGetFor(CurrentFontScope()) end,
        customSetReason = "Changes preview or editor selection state through its existing owner.", set = function(v)
            FontOutlineSetFor(CurrentFontScope(), v)
            RefreshFontPreview()
        end,
        meta = Meta("text_style.outline"), domain = "global" },
    }, ROW_OPTIONS)["text_style.outline"]
    local rendering = BindTextSegment("Rendering", VT("SMOOTH", "Smooth", "SHARP", "Sharp / Pixel", "SLUG", "Slug"), 420,
        FontRenderingMode,
        SetFontRenderingMode,
        "text_style.rendering",
        function() RefreshScopedFontControls() end)
    if M.AddTooltip then
        M.AddTooltip(rendering, "Font rendering",
            "Slug uses WoW's crisp vector font renderer. Slug supports None or normal " ..
                "Outline; Thick Outline and text shadow are unavailable while it is active.",
            { hook = true, owner = "ANCHOR_RIGHT" })
    end
    local shadow = BindTextSegment("Text shadow", VT("ON", "On", "OFF", "Off"), 260,
        function() return FontScopeGet("textBackdrop", true) and "ON" or "OFF" end,
        function(v) SetFontAndApply("textBackdrop", v == "ON", "MSUF2_FONT_SHADOW") end,
        "text_style.shadow.enabled",
        function() RefreshScopedFontControls() end)
    local shadowOpacity = BuildShadowOpacity(ctx, text, RefreshShadowPreview)
    local shadowDistance = BindTextSegment("Shadow distance", VT(1, "1 px", 2, "2 px"), 260,
        function()
            local _, distance = ShadowMetrics()
            return distance
        end,
        function(v) SetShadowAndApply("fontShadowDistance", NormalizeShadowDistance(v), "MSUF2_FONT_SHADOW_DISTANCE") end,
        "text_style.shadow.distance")
    local opacity = BindTextSegment("Text opacity", VT(1, "100%", 0.85, "85%", 0.70, "70%"), 320,
        function() return NormalizeTextAlpha(FontScopeGet("fontTextAlpha", 1)) end,
        function(v) SetFontAndApply("fontTextAlpha", NormalizeTextAlpha(v), "MSUF2_FONT_TEXT_ALPHA") end,
        "text_style.opacity")
    local baseline = BuildFontBaseline(ctx, text)
    local nameColor, npcColor, healthColor, powerColor = BuildFontTextColors(ctx, b)
    local scopedFontControls = { outline, rendering, shadow, shadowOpacity, shadowDistance, opacity, baseline, nameColor, npcColor }
    if healthColor then scopedFontControls[#scopedFontControls + 1] = healthColor end
    if powerColor then scopedFontControls[#scopedFontControls + 1] = powerColor end
    if M.AddControlTooltip then
        local tip = { hook = true }
        M.AddControlTooltip(outline, "Outline",
            "Draws a dark edge around each letter for readability. Thick Outline helps on bright or busy bars; Slug rendering allows only None or Outline.",
                tip)
        M.AddControlTooltip(shadow, "Text shadow",
            "Adds a black drop shadow below and to the right of the text so it stands out from the bar. Unavailable while Slug rendering is active.", tip)
        M.AddControlTooltip(baseline, "Baseline",
            "Shifts name, health and power text up (+) or down (-) by up to 4 px on top of their own offsets. Handy when a font sits too high or low.", tip)
        M.AddControlTooltip(nameColor, "Player Name Color",
            "Class Color tints player character names only; NPC names follow NPC / Boss Name Color. Custom Color gives every name one color.", tip)
        M.AddControlTooltip(npcColor, "NPC / Boss Name Color",
            "Colors names of non-player units. NPC / Reaction uses hostile, neutral and " ..
                "friendly colors; Class Color uses the NPC's class and falls back to reaction.", tip)
        if healthColor then M.AddControlTooltip(healthColor, "HP Text Color",
            "Health Gradient colors the health text by current health, using the health bar's gradient colors. Class Color uses the unit's class color.", tip)
        end
    end
    -- Hover reasons: a scope without its own settings locks this page; the
    -- shadow sliders also wait for Text shadow (Slug is explained on hover).
    if fontScopeReason and W.SetControlsDisabledReason then
        W.SetControlsDisabledReason(scopedFontControls, fontScopeReason)
        local shadowReason = W.TurnOnReason("Text shadow", function() return FontScopeGet("textBackdrop", true) == true end)
        W.SetControlsDisabledReason({ shadowOpacity, shadowDistance }, function(control)
            return fontScopeReason(control) or (FontRenderingMode() ~= "SLUG" and shadowReason(control)) or nil
        end)
    end
    RefreshScopedFontControls = RefreshScopedFontControls(function()
        local canEdit = CurrentFontScopeCanEdit()
        SetControlsEnabled(scopedFontControls, canEdit)
        local slug = FontRenderingMode() == "SLUG"
        SetControlEnabled(shadow, canEdit and not slug)
        local shadowEnabled = canEdit and not slug and FontScopeGet("textBackdrop", true) == true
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
    local fontScopeReason = W.TurnOnReason and W.TurnOnReason("Use custom settings for this scope", CurrentFontScopeCanEdit)
    local function BuildNameShorteningControls(...)
        return FontNameControls(ctx, ...)
    end
    local function Names()
        BuildFontsNameShortening(ctx, b, BuildNameShorteningControls, fontScopeReason, ActiveFontOverrideLabels)
    end
    b:GlobalStyleHeader("Global Font", "Shared font, text style, name and power colors.", 72)
    BuildFontsScope(ctx, b, scopeValues, ActiveFontOverrideLabels)
    local refreshFont, refreshShadow = BuildGlobalFont(ctx, b)
    BuildFontStyle(ctx, b, refreshFont, refreshShadow, fontScopeReason)
    Names()
    ctx:SetContentHeight(math.abs(b.y) + 42)
end
M.RegisterPage("opt_fonts", { title = "MSUF Fonts", build = BuildFonts, version = 6, variantKey = CurrentFontScope,
    viewStateKeys = { ["general._fontScopeKey"] = true } })
