-- Auras: Style responsibility.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AurasParts
if not Parts then return end
local A3 = Parts.A3
local AURA_SHARED_COLOR_NOTE = Parts.AURA_SHARED_COLOR_NOTE
local AddTooltip = Parts.AddTooltip
local ApplyService = Parts.ApplyService
local AuraControlMeta = Parts.AuraControlMeta
local AurasPage = Parts.AurasPage
local BindSwitch = Parts.BindSwitch
local C_Timer = Parts.C_Timer
local FlushApplyService = Parts.FlushApplyService
local LaneDurationBarChoice = Parts.LaneDurationBarChoice
local Model = Parts.Model
local NormalizeDebuffTypeBorderMode = Parts.NormalizeDebuffTypeBorderMode
local RequestAuraRuntime = Parts.RequestAuraRuntime
local type = Parts.type

local function AddUnitStyleScopeAccessors(S)
    local unit, lane, appearanceKind, appearanceGlobalsOnly = S.unit, S.lane, S.appearanceKind, S.appearanceGlobalsOnly
    local function ReadScopeBool(key, defaultValue)
        if key == "showDurationBar" and S.iconTimerOnly and S.ReadScopeDurationBarDisplay() ~= "OVERLAY" then return false end
        if appearanceGlobalsOnly and type(Model.ReadSharedAppearanceBool) == "function" then
            return Model.ReadSharedAppearanceBool(appearanceKind, key, defaultValue)
        end
        if type(Model.ReadLaneStyleBool) == "function" then return Model.ReadLaneStyleBool(unit, lane, key, defaultValue) end
        if type(Model.ReadBool) == "function" then return Model.ReadBool(unit, key, defaultValue) end
        return Model.ReadSharedBool(key, defaultValue)
    end
    local function WriteScopeBool(key, value)
        if key == "showDurationBar" and value and S.iconTimerOnly then S.WriteScopeDurationBarDisplay("OVERLAY") end
        if appearanceGlobalsOnly and type(Model.WriteSharedAppearanceBool) == "function" then
            Model.WriteSharedAppearanceBool(appearanceKind, key, value)
        elseif type(Model.WriteLaneStyleBool) == "function" then
            Model.WriteLaneStyleBool(unit, lane, key, value)
        elseif type(Model.WriteBool) == "function" then
            Model.WriteBool(unit, key, value)
        else
            Model.WriteSharedBool(key, value)
        end
    end
    function S.ReadScopeDebuffBorderMode()
        if type(Model.ReadDebuffTypeBorderMode) == "function" then return Model.ReadDebuffTypeBorderMode(unit) end
        return ReadScopeBool("useDebuffTypeBorders", false) and "SYMBOL" or "OFF"
    end
    function S.WriteScopeDebuffBorderMode(value)
        value = NormalizeDebuffTypeBorderMode(value, "OFF")
        if type(Model.WriteDebuffTypeBorderMode) == "function" then
            Model.WriteDebuffTypeBorderMode(unit, value)
        else
            WriteScopeBool("useDebuffTypeBorders", value ~= "OFF")
        end
    end
    function S.ReadScopeNumber(key, defaultValue, minValue, maxValue)
        if appearanceGlobalsOnly and type(Model.ReadSharedAppearanceNumber) == "function" then
            return Model.ReadSharedAppearanceNumber(appearanceKind, key, defaultValue, minValue, maxValue)
        end
        if type(Model.ReadLaneStyleNumber) == "function" then return Model.ReadLaneStyleNumber(unit, lane, key, defaultValue, minValue, maxValue) end
        return Model.ReadNumber(unit, key, defaultValue, minValue, maxValue)
    end
    function S.WriteScopeNumber(key, value, minValue, maxValue)
        if appearanceGlobalsOnly and type(Model.WriteSharedAppearanceNumber) == "function" then
            Model.WriteSharedAppearanceNumber(appearanceKind, key, value, minValue, maxValue)
        elseif type(Model.WriteLaneStyleNumber) == "function" then
            Model.WriteLaneStyleNumber(unit, lane, key, value, minValue, maxValue)
        else
            Model.WriteNumber(unit, key, value, minValue, maxValue)
        end
    end
    function S.ReadScopeIconShape()
        if appearanceGlobalsOnly and type(Model.ReadSharedAppearanceIconShape) == "function" then
            return Model.ReadSharedAppearanceIconShape(appearanceKind)
        end
        local appearanceKind = lane == "debuff" and "debuff" or "buff"
        local value = type(Model.ReadSharedAppearanceIconShape) == "function"
            and Model.ReadSharedAppearanceIconShape(appearanceKind) or "RECTANGLE"
        return type(A3.NormalizeAuraIconShape) == "function" and A3.NormalizeAuraIconShape(value) or value
    end
    function S.WriteScopeIconShape(value)
        if appearanceGlobalsOnly and type(Model.WriteSharedAppearanceIconShape) == "function" then
            Model.WriteSharedAppearanceIconShape(appearanceKind, value or "RECTANGLE")
            return
        end
        -- Icon Shape belongs exclusively to the global Appearance product.
    end
    function S.ReadScopeCooldownAnchor()
        if type(Model.ReadLaneCooldownAnchor) == "function" then return Model.ReadLaneCooldownAnchor(unit, lane) end
        if type(Model.ReadCooldownAnchor) == "function" then return Model.ReadCooldownAnchor(unit) end
        return "CENTER"
    end
    function S.WriteScopeCooldownAnchor(value)
        if type(Model.WriteLaneCooldownAnchor) == "function" then
            Model.WriteLaneCooldownAnchor(unit, lane, value)
        elseif type(Model.WriteCooldownAnchor) == "function" then
            Model.WriteCooldownAnchor(unit, value)
        end
    end
    function S.ReadScopeSwipeDirection()
        return ReadScopeBool("cooldownSwipeReverse", false) and "REVERSE" or "NORMAL"
    end
    function S.WriteScopeSwipeDirection(value)
        WriteScopeBool("cooldownSwipeReverse", value == "REVERSE")
    end
    S.ReadScopeDurationBarDisplay, S.WriteScopeDurationBarDisplay =
        LaneDurationBarChoice(unit, lane, "DurationBarDisplay", "durationBarDisplay", "BAR_ONLY", "OVERLAY")
    S.ReadScopeDurationBarPosition, S.WriteScopeDurationBarPosition =
        LaneDurationBarChoice(unit, lane, "DurationBarPosition", "durationBarPosition", "BOTTOM", "TOP")
    S.ReadScopeDurationBarDirection, S.WriteScopeDurationBarDirection =
        LaneDurationBarChoice(unit, lane, "DurationBarDirection", "durationBarDirection", "REMAINING", "ELAPSED")
    S.ReadScopeBool, S.WriteScopeBool = ReadScopeBool, WriteScopeBool
end
-- Icon Border & Shadow writes for the selected aura type. Switches and the
-- border style apply the shared runtime at once; slider drags repaint only the
-- preview and apply once on release, or after the trailing delay that wheel,
-- +/- and typed input share. iconStyleGates.Apply is read at each write, so the
-- skin wrapper installed later keeps gating the detail controls.
local function CreateIconStyleApply(StyleState, iconStyleGates)
    local appearanceKind, RefreshStylePreview = StyleState.appearanceKind, StyleState.RefreshStylePreview
    local iconStyleApplyTimer
    local iconStyleApplyPending
    local iconStyleApplyReason
    local iconStyleReleaseScheduled
    local function CancelIconStyleApplyTimer()
        if iconStyleApplyTimer and type(iconStyleApplyTimer.Cancel) == "function" then
            iconStyleApplyTimer:Cancel()
        end
        iconStyleApplyTimer = nil
    end
    local function ApplyIconStyleRuntime(reason)
        iconStyleApplyPending = nil
        iconStyleApplyReason = nil
        iconStyleReleaseScheduled = nil
        CancelIconStyleApplyTimer()
        local ok = RequestAuraRuntime("shared", reason or "AURAS3_ICON_STYLE")
        -- The shared aura batch flushes on a delayed timer, but the workbench
        -- (and its Live container) re-reads the compiled runtime config. Flush
        -- now and repaint afterwards, or the preview keeps the previous style
        -- until some unrelated interaction repaints it. Combat defers the
        -- flush; the preview refresh below is combat-gated as well. Inline:
        -- this runs on every Icon Border/Shadow colour drag tick.
        ApplyService.Flush()
        RefreshStylePreview()
        return ok
    end
    local function IconStyleWrite(key, value, reason, previewOnly)
        if type(Model.WriteSharedAppearanceValue) == "function" then
            Model.WriteSharedAppearanceValue(appearanceKind, key, value)
        end
        if previewOnly ~= true then ApplyIconStyleRuntime(reason) end
        if key == "styleBorderEnabled" or key == "styleShadowEnabled" then iconStyleGates.Apply() end
        RefreshStylePreview()
    end
    local function FlushIconStyleApply()
        if not iconStyleApplyPending then return end
        iconStyleApplyPending = nil
        iconStyleReleaseScheduled = nil
        CancelIconStyleApplyTimer()
        local reason = iconStyleApplyReason
        iconStyleApplyReason = nil
        ApplyIconStyleRuntime(reason)
    end
    local function ScheduleIconStyleReleaseApply()
        if not iconStyleApplyPending then return end
        CancelIconStyleApplyTimer()
        if C_Timer and type(C_Timer.NewTimer) == "function" then
            -- The native Slider may emit its final OnValueChanged after
            -- OnMouseUp. Flush on the next event tick so that final value joins
            -- this single runtime apply instead of scheduling a second one.
            iconStyleReleaseScheduled = true
            iconStyleApplyTimer = C_Timer.NewTimer(0, function()
                iconStyleApplyTimer = nil
                iconStyleReleaseScheduled = nil
                FlushIconStyleApply()
            end)
        else
            FlushIconStyleApply()
        end
    end
    local function QueueIconStyleApply(slider, reason)
        iconStyleApplyPending = true
        iconStyleApplyReason = reason or iconStyleApplyReason
        -- Pointer drags write SavedVariables and repaint only this menu preview.
        -- MouseUp flushes once on the next event tick. Wheel, +/- and text input
        -- have no drag state, so they share one cancellable trailing apply.
        if slider and slider._msuf2SliderActive then
            iconStyleReleaseScheduled = nil
            CancelIconStyleApplyTimer()
            return
        end
        if iconStyleReleaseScheduled then return end
        CancelIconStyleApplyTimer()
        if C_Timer and type(C_Timer.NewTimer) == "function" then
            iconStyleApplyTimer = C_Timer.NewTimer(M.AURA_ICON_STYLE_APPLY_DELAY, FlushIconStyleApply)
        else
            FlushIconStyleApply()
        end
    end
    return ApplyIconStyleRuntime, IconStyleWrite, FlushIconStyleApply, ScheduleIconStyleReleaseApply, QueueIconStyleApply
end
-- One RGB target of the Icon Border & Shadow ::: picker; alpha stays on its slider.
local function IconStyleColorTarget(label, historyLabel, colorKey, defaultColor, reason, ReadColor, Write)
    return {
        label = label,
        historyLabel = historyLabel,
        getRGB = function()
            local c = ReadColor(colorKey, defaultColor)
            return c[1] or 0, c[2] or 0, c[3] or 0
        end,
        setRGB = function(r, g, blue)
            local c = ReadColor(colorKey, defaultColor)
            Write(colorKey, { r, g, blue, c[4] or defaultColor[4] }, reason)
        end,
        defaultR = 0, defaultG = 0, defaultB = 0,
    }
end
function AurasPage.BlizzardVisibilityControlId(setting)
    local path = setting == "auras3.shared.hideBlizzardBuffFrame" and "hide-buffs"
        or setting == "auras3.shared.hideBlizzardDebuffFrame" and "hide-debuffs"
    if not path then return nil end
    return AuraControlMeta({ key = "auras3_styling" }, "style.appearance.blizzard-aura-frames." .. path).controlId
end

function AurasPage.BindAuraAnimation(ctx, section, x, y, width, path, refresh, override)
    if MSUF.Client.Family ~= "Mainline" then return end
    local sharedKey = "auras3.shared.animateNewIcons"
    local setting = override and override.setting or (not override and sharedKey)
    local contract = setting and { settingKey = setting, setting = setting } or nil
    local control = BindSwitch(ctx, section, "Animate new icons", x, y, width,
        function()
            if override then return override.read() end
            return Model.ReadSharedBool("animateNewIcons", false)
        end,
        function(value)
            if override then
                override.write(value == true)
            else
                Model.WriteSharedBool("animateNewIcons", value == true)
                RequestAuraRuntime("shared", "AURAS3_NEW_ICON_ANIMATION")
                FlushApplyService()
                refresh()
            end
        end,
        AuraControlMeta(ctx, path, nil, contract))
    if not override then AddTooltip(control, "Animate new icons", "Global Aura Appearance") end
    return control
end

function AurasPage.BuildAnimationStyle(ctx, b, id, path, refresh, override)
    if MSUF.Client.Family ~= "Mainline" then return end
    local section = AurasPage.Section(b, id, "Motion", 84, false)
    local width = section._msuf2Width or b.width or 720
    return AurasPage.BindAuraAnimation(ctx, section, 24, -44, width - 48, path, refresh, override)
end

-- The editor's Icon Border & Shadow rows (Specs/MSUF_Menu2_Specs_AurasStyling.lua) write and apply through the same helpers.
Parts.CreateIconStyleApply = CreateIconStyleApply
-- The editor's Icon Border & Shadow Colors palette of one aura type (the three-dot shortcut the page's section carried): the same two shared
-- colors, written and applied through the same helpers; the editor's shared sample repaints itself, so the page's preview and gates are idle.
local function Idle() end
local ICON_STYLE_BORDER_DEFAULT = { 0, 0, 0, 1 }
local ICON_STYLE_SHADOW_DEFAULT = { 0, 0, 0, 0.8 }
function Parts.IconStyleColorOptions(kind)
    local _, IconStyleWrite = CreateIconStyleApply({ appearanceKind = kind, RefreshStylePreview = Idle }, { Apply = Idle })
    local function ReadColor(colorKey, defaultColor)
        local c = type(Model.ReadSharedAppearanceValue) == "function"
            and Model.ReadSharedAppearanceValue(kind, colorKey, defaultColor) or defaultColor
        if type(c) ~= "table" then c = defaultColor end
        return c
    end
    return {
        title = "Icon Border & Shadow Colors",
        note = AURA_SHARED_COLOR_NOTE,
        scopeTag = "Shared",
        historySource = "menu:auras-icon-style-color",
        getTargets = function()
            return {
                IconStyleColorTarget("Icon Border Color", "Aura icon border color", "styleBorderColor",
                    ICON_STYLE_BORDER_DEFAULT, "AURAS3_ICON_STYLE_BORDER_COLOR", ReadColor, IconStyleWrite),
                IconStyleColorTarget("Icon Shadow Color", "Aura icon shadow color", "styleShadowColor",
                    ICON_STYLE_SHADOW_DEFAULT, "AURAS3_ICON_STYLE_SHADOW_COLOR", ReadColor, IconStyleWrite),
            }
        end,
    }
end
-- The unit editor's aura style rows (Specs/MSUF_Menu2_Specs_Auras.lua) read and write through the same scope accessors.
function Parts.UnitStyleScope(unit, lane)
    local scope = { unit = unit, lane = lane, iconTimerOnly = MSUF.Client.IsRetail }
    AddUnitStyleScopeAccessors(scope)
    return scope
end
