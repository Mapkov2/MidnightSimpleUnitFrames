-- Aura page kit with UI: the schema row wrappers of AurasPage, the nested aura scroll frames and the custom debuff blacklist
-- info button. The model they read is Model_Auras.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_Auras.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local Parts = M.AurasParts
local W, T = M.Widgets, M.Theme
if not Parts or type(W) ~= "table" or type(T) ~= "table" then return end
local AurasPage = Parts.AurasPage
local PrepareRow = AurasPage.PrepareRow
local Schema, ROW_OPTIONS = M.ControlSchema, M.ControlSchema.UnitOptions()
local CreateFrame = CreateFrame
local floor, max, min = math.floor, math.max, math.min
local tonumber, tostring, type = tonumber, tostring, type
local AccessibleNumber = M.AuraSettings.AccessibleNumber
local AURA_SCOPE_LABELS = M.AuraSettings.AURA_SCOPE_LABELS
local AddTooltip, ActionButton = M.AuraControls.AddTooltip, M.AuraControls.ActionButton
-- Composite chrome (navigation, actions, selectors, native row grids) keeps its
-- registered owner; this declares it after that owner's sole binding. A widget
-- the search registry skipped (no widget, a noise or short label) has no record
-- and stays as the native registration left it.
function AurasPage.Own(widget)
    local record = widget and widget._msuf2RuntimeControlRecord
    if not record then return widget end
    if record.kind == "segment" then
        Schema.ScopeOwner(widget, "auras", "menuState")
        M.ControlSchema.SetSetting(widget, nil)
        widget._msuf2ControlSchema.ephemeralReason = "Selects the aura workspace; no profile setting is written."
        return widget
    end
    Schema.Owned(widget, "auras", record.classification == "ephemeral" and "menuState" or "auras")
    if record.kind == "dropdown" then widget._msuf2ControlSchema.values = widget.values end
    return widget
end
function AurasPage.Bound(native) return function(...) return AurasPage.Own(native(...)) end end
function AurasPage.Row(ctx, parent, row, scope)
    PrepareRow(row, scope)
    local widget = Schema.Build(ctx, parent, { row }, ROW_OPTIONS)[row[2]]
    if row[1] == "dropdown" then widget._msuf2ControlSchema.values = widget.values end
    return widget
end
-- Positional row constructors with the former native binder signatures, so a
-- call site reads as before while the schema owns construction and binding.
function AurasPage.Switch(ctx, parent, label, x, y, width, get, set, meta)
    return AurasPage.Row(ctx, parent, { "switch", nil, nil, { label, x, y, width or 180 }, get = get, set = set, meta = meta })
end
function AurasPage.Slider(ctx, parent, label, x, y, minVal, maxVal, step, width, get, set, meta)
    return AurasPage.Row(ctx, parent, { "slider", nil, nil, { label, minVal, maxVal, step, width }, { x, y, width },
        get = get, set = set, meta = meta })
end
function AurasPage.Dropdown(ctx, parent, label, x, y, values, width, get, set, meta)
    return AurasPage.Row(ctx, parent, { "dropdown", nil, nil, { label, values, width }, { x, y, width },
        get = get, set = set, meta = meta })
end
function AurasPage.TextInput(ctx, parent, label, x, y, width, get, set, commitOnBlur, meta)
    return AurasPage.Row(ctx, parent, { "textinput", nil, nil, { label, width }, { x, y, width },
        get = get, set = set, meta = meta, commitOnBlur = commitOnBlur, textAdapter = true })
end
local CUSTOM_DEBUFF_BLACKLIST_INFO_SEEN_KEY = "auraEnemyDebuffBlacklistInfoSeen"
local CUSTOM_DEBUFF_BLACKLIST_INFO_TITLE = "UnitFrame Debuff blacklist"
local CUSTOM_DEBUFF_BLACKLIST_INFO_BODY = "You can blacklist any debuff applied by the player on the %s UnitFrame using its exact Spell ID. The debuff on the "
    .. "unit can carry a different Spell ID than the spell you cast - use the ID from the debuff itself."

local function CustomDebuffBlacklistInfoSeen()
    local general = type(M.GetGeneralDB) == "function" and M.GetGeneralDB() or nil
    return type(general) == "table" and general[CUSTOM_DEBUFF_BLACKLIST_INFO_SEEN_KEY] == true
end

local function StopCustomDebuffBlacklistInfoPulse(button)
    local pulse = button and button._msuf2CustomDebuffBlacklistInfoPulse
    if pulse and pulse.Stop then pulse:Stop() end
    if button and button.SetAlpha then button:SetAlpha(1) end
end

local function CreateCustomDebuffBlacklistInfoButton(parent, input, unit)
    local button = ActionButton(parent, "I", 28)
    button:SetSize(28, 26)
    button._msuf2SkipHistoryCheckpoint = true
    button._msuf2AllowCombatClick = true
    if M.MarkRuntimeControlComponent and input then M.MarkRuntimeControlComponent(button, input) end
    if T.CenterButtonLabel then T.CenterButtonLabel(button) end
    if button._msuf2Label and T.ApplyMenuFont then
        T.ApplyMenuFont(button._msuf2Label, 3, "heading")
    end
    local labelAnchor = input and input._msuf2Title
    if labelAnchor then
        local textWidth = labelAnchor.GetStringWidth and tonumber(labelAnchor:GetStringWidth()) or nil
        local titleWidth = labelAnchor.GetWidth and tonumber(labelAnchor:GetWidth()) or nil
        if textWidth and textWidth > 0 then
            local visibleTextWidth = titleWidth and min(textWidth, max(0, titleWidth - 36)) or textWidth
            button:SetPoint("LEFT", labelAnchor, "CENTER", floor((visibleTextWidth * 0.5) + 8), 0)
        else
            button:SetPoint("LEFT", labelAnchor, "RIGHT", 8, 0)
        end
    end
    local unitLabel = M.Tr(AURA_SCOPE_LABELS[unit] or tostring(unit or "Unit"))
    AddTooltip(button, CUSTOM_DEBUFF_BLACKLIST_INFO_TITLE,
        M.Format(CUSTOM_DEBUFF_BLACKLIST_INFO_BODY, unitLabel))
    button:SetScript("OnClick", function(self)
        local general = type(M.GetGeneralDB) == "function" and M.GetGeneralDB() or nil
        if type(general) == "table" then general[CUSTOM_DEBUFF_BLACKLIST_INFO_SEEN_KEY] = true end
        StopCustomDebuffBlacklistInfoPulse(self)
        return true
    end)

    if not CustomDebuffBlacklistInfoSeen()
        and button.CreateAnimationGroup
        and not (T.ReducedMotionEnabled and T.ReducedMotionEnabled())
    then
        local pulse = button:CreateAnimationGroup()
        if T.TrackMenuAnimationGroup then T.TrackMenuAnimationGroup(pulse) end
        if pulse.SetLooping then pulse:SetLooping("REPEAT") end
        local fadeOut = pulse:CreateAnimation("Alpha")
        fadeOut:SetFromAlpha(1)
        fadeOut:SetToAlpha(0.45)
        fadeOut:SetDuration(0.8)
        fadeOut:SetOrder(1)
        if fadeOut.SetSmoothing then fadeOut:SetSmoothing("IN_OUT") end
        local fadeIn = pulse:CreateAnimation("Alpha")
        fadeIn:SetFromAlpha(0.45)
        fadeIn:SetToAlpha(1)
        fadeIn:SetDuration(0.8)
        fadeIn:SetOrder(2)
        if fadeIn.SetSmoothing then fadeIn:SetSmoothing("IN_OUT") end
        if pulse.SetScript then pulse:SetScript("OnStop", function() button:SetAlpha(1) end) end
        button._msuf2CustomDebuffBlacklistInfoPulse = pulse
        pulse:Play()
    end
    return button
end

local function HandleNestedScrollWheel(scrollFrame, delta, step)
    delta = tonumber(delta) or 0
    if delta == 0 or not scrollFrame then return end
    local range = AccessibleNumber(scrollFrame.GetVerticalScrollRange and scrollFrame:GetVerticalScrollRange() or 0, 0)
    local current = AccessibleNumber(scrollFrame.GetVerticalScroll and scrollFrame:GetVerticalScroll() or 0, 0)
    local leavingTop = delta > 0 and current <= 0.01
    local leavingBottom = delta < 0 and current >= range - 0.01
    if range <= 0 or leavingTop or leavingBottom then
        local main = M.scrollFrame
        local handler = main and main.GetScript and main:GetScript("OnMouseWheel")
        if type(handler) == "function" and main ~= scrollFrame then
            if scrollFrame.SetPropagateMouseWheel then scrollFrame:SetPropagateMouseWheel(false) end
            handler(main, delta)
        elseif scrollFrame.SetPropagateMouseWheel then
            scrollFrame:SetPropagateMouseWheel(true)
        end
        return
    end
    if scrollFrame.SetPropagateMouseWheel then scrollFrame:SetPropagateMouseWheel(false) end
    local value = current - (delta * (tonumber(step) or 42))
    if value < 0 then value = 0 elseif value > range then value = range end
    if scrollFrame.SetVerticalScroll then scrollFrame:SetVerticalScroll(value) end
end

function M._StyleNestedAuraScrollFrame(scrollFrame, anchor, step)
    if not scrollFrame then return end
    if scrollFrame.SetPropagateMouseWheel then scrollFrame:SetPropagateMouseWheel(false) end
    if type(T.StyleScrollFrame) == "function" then T.StyleScrollFrame(scrollFrame, anchor) end
    local function OnMouseWheel(_, delta)
        HandleNestedScrollWheel(scrollFrame, delta, step)
    end
    if scrollFrame.EnableMouseWheel then scrollFrame:EnableMouseWheel(true) end
    scrollFrame:SetScript("OnMouseWheel", OnMouseWheel)
    local child = scrollFrame.GetScrollChild and scrollFrame:GetScrollChild()
    if child and child.EnableMouseWheel then
        child:EnableMouseWheel(true)
        child:SetScript("OnMouseWheel", OnMouseWheel)
    end
    local bar = scrollFrame._msuf2ScrollBar
    if bar and bar.EnableMouseWheel then
        bar:EnableMouseWheel(true)
        bar:SetScript("OnMouseWheel", OnMouseWheel)
    end
end

local BindDropdown, BindTextInput = AurasPage.Dropdown, AurasPage.TextInput

-- Explicit load-time exports for the following responsibility modules.
Parts.ActionButton = ActionButton
Parts.AddTooltip = AddTooltip
Parts.BindDropdown = BindDropdown
Parts.BindTextInput = BindTextInput
Parts.CreateCustomDebuffBlacklistInfoButton = CreateCustomDebuffBlacklistInfoButton
Parts.CreateFrame = CreateFrame
Parts.PixelLayoutRegion = PixelLayoutRegion
Parts.RegisterAuraControl = AurasPage.Bound(M.AuraControls.RegisterAuraControl)
Parts.RegisterAuraTextAction = AurasPage.Bound(M.AuraControls.RegisterAuraTextAction)
Parts.T = T
Parts.W = W
