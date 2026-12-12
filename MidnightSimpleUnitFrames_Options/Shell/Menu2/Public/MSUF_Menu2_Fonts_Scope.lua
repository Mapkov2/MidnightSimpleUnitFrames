local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- The scope strip of the Fonts page: scope selector, custom-settings toggle, Reset and the override summary.
-- Published on GlobalPage so the page can ask for it when it builds.
local W = M.Widgets
local Schema = M.ControlSchema
local T = M.Theme
local GP = M.GlobalPage
local RegisterControl = GP.RegisterControl
local GLOBAL_SCOPE_VALUES = GP.SCOPE_VALUES
local function BuildScopeOverrideSection(ctx, builder, opts)
    if not (W and T and ctx and builder and type(opts) == "table") then return nil end
    local values = opts.values or GLOBAL_SCOPE_VALUES
    local scopeOpts = {
        values = values,
        width = ctx.width,
        getValue = opts.getValue,
        setValue = opts.setValue,
        hasOverride = opts.hasOverride,
    }
    local metrics = W.MeasureScopeOverrideBar and W.MeasureScopeOverrideBar(values, scopeOpts)
    local overrideY = math.min(-56, ((metrics and metrics.bottomY) or -40) - T.spacing.lg)
    local hintY = overrideY - T.controlHeights.switch - T.spacing.sm
    local scope = builder:Section("", math.max(opts.minHeight or 128, math.abs(hintY) + (opts.heightPad or 42)))
    if scope.title then scope.title:Hide() end
    local rowOptions = Schema.UnitOptions()
    rowOptions.register = function(_, widget, row)
        RegisterControl(widget, row.meta, row.label, row.kind, row.values)
        if row.kind == "button" then Schema.Owned(widget, ctx.key, "global") end
    end
    local scopeId = "menu2." .. ctx.key .. ".scope."
    local Meta = opts.meta
    local controls = Schema.Build(ctx, scope, {
        { "scopebar", scopeId .. "selector", nil, { scopeOpts }, register = true,
            writeTargets = opts.selectorWriteTargets,
            meta = opts.selectorMeta or Meta("scope.selector", "ephemeral"), label = opts.selectorLabel or "Editing:", kind = "segment", values = values },
        { "toggle", scopeId .. "override", false,
            { opts.toggleLabel or "Own text style", T.spacing.lg, overrideY, opts.toggleWidth or 260 },
            get = opts.getOverride, set = opts.setOverride or M.Noop,
            customSetReason = "Updates scope ownership flags and seeds or clears dependent override fields.",
            meta = opts.overrideMeta or Meta("scope.override.enabled"),
            domain = "global" },
        { "text", scopeId .. "overrideInfo", nil, { "", T.spacing.lg, overrideY, ctx.width - 130, T.colors.text } },
        { "button", scopeId .. "reset", nil, { opts.resetLabel or "Reset", opts.resetWidth or 76, 22 },
            anchor = { "TOPRIGHT", scope, "TOPRIGHT", -16, overrideY + 8 }, center = true, action = type(opts.reset) == "function" and opts.reset or nil,
            register = true, meta = opts.resetMeta or Meta("scope.overrides.reset", "action"), label = opts.resetLabel or "Reset",
            kind = "button" },
        { "text", scopeId .. "hint", nil, { opts.hint or "", T.spacing.lg, hintY, ctx.width - 2 * T.spacing.lg, T.colors.muted } },
    }, rowOptions)
    local segment, override, overrideInfo = controls[scopeId .. "selector"], controls[scopeId .. "override"],
        controls[scopeId .. "overrideInfo"]
    local reset, hint = controls[scopeId .. "reset"], controls[scopeId .. "hint"]
    M.TrackRefresh(ctx, function()
        local current = scopeOpts.getValue and scopeOpts.getValue() or "shared"
        local active = opts.activeLabels()
        local shared = current == "shared"
        local separate = opts.isSeparate and opts.isSeparate(current)
        W.SetControlShown(override, not shared and not separate)
        overrideInfo:SetShown(shared)
        reset:SetShown(shared and #active > 0)
        hint:SetShown(not separate)
        T.SetTranslatedText(overrideInfo, "|cffffffff" .. M.Tr("Own text style:") .. "|r " .. (#active > 0 and table.concat(active, ", ") or M.Tr("None")))
        if not separate and type(opts.updateHint) == "function" then opts.updateHint(hint, current, active, shared) end
        if segment and segment.Refresh then segment:Refresh() end
        hint:SetWidth(ctx.width - 2 * T.spacing.lg)
    end)
    if W.AttachStickyPageHeader then
        W.AttachStickyPageHeader(scope, {
            pageKey = ctx and ctx.key,
            wrapper = ctx and ctx.wrapper,
            gap = 4,
            builder = builder,
            ctx = ctx,
        })
    end
    return {
        section = scope,
        segment = segment,
        override = override,
        overrideInfo = overrideInfo,
        reset = reset,
        hint = hint,
        metrics = metrics,
        overrideY = overrideY,
        hintY = hintY,
    }
end
GP.BuildScopeOverrideSection = BuildScopeOverrideSection
