-- Aura model: the load-time handoff table of the aura editors (Parts), the unit scope accessors and icon-style apply behind the
-- Style rows, the unit lane visibility and the lane bar adapter. No widgets; the aura page kit with UI is Tools_Auras.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Auras.lua"
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- The shared UnitFrame preview refresh is required at load and kept: unit style
-- previews refresh on every slider tick, so the hot path never resolves it.
local RequestUFPreviewRefresh = MSUF.Require("MSUF_UFPreview_RequestRefresh", FILE)
local ApplyService = MSUF.Require("MSUF_Menu2_ApplyService", FILE)
local EnsureDB = M.EnsureDB
local VTP = M.ValueTextPairs

local A3 = MSUF.MSUF_Auras3
local Model = A3 and A3.MenuModel

if type(Model) ~= "table" then return end
-- Load-time dependency handoff; runtime callbacks retain their original local bindings.
local Parts = {}
M.AurasParts = Parts
-- The page namespace of the aura editors and the Suite; Tools_Auras adds the schema row wrappers.
local AurasPage = {}
M.AurasPage = AurasPage
-- Ordinary aura controls are schema rows: Schema.Build creates, binds (through
-- the shared unit row policy) and places them. Each row's get/set pair keeps the
-- existing writer, apply reason and refresh; the metadata names the stable ID.
-- Ephemeral selectors and inputs declare menuState, settings the aura domain.
local function PrepareRow(row, scope)
    if type(row.set) == "table" then row.write, row.set = row.set.write, nil end
    row.customSetReason = row.customSetReason or "Resolves the selected aura scope and lane, canonicalizes values and requests the aura runtime."
    local meta = row.meta
    row[2], row[3] = meta.controlId, meta.fallback
    row.scope = scope or "auras"
    row.domain = meta.ephemeral and "menuState" or "auras"
    if row.scope == "groups" then
        row.companionWrites = { "gf_party.auras.renderer", "gf_raid.auras.renderer", "gf_mythicraid.auras.renderer" }
    end
    return row
end
-- The editor specs (Specs/MSUF_Menu2_Specs_AurasStyling.lua) build the same prepared row without a widget.
AurasPage.PrepareRow = PrepareRow
local C_Timer = M.MenuTimer or C_Timer
M.AURA_ICON_STYLE_APPLY_DELAY = 0.18
local floor, max, min = math.floor, math.max, math.min
local tonumber, tostring, type, pairs = tonumber, tostring, type, pairs
-- Appearance > Auras owns only the genuinely global Aura theme selected
-- by Aura product. Every layout/filter/deep-Style value remains frame-local.
M.SHARED_AURA_STYLE_CONTAINER_VALUES = VTP
    "buff=Buffs|debuff=Debuffs|playerDefensives=Player Defensives|targetDots=Dots on Target|externals=External Defensives"
-- The editor renders only the five aura types above. This host offers no optional appearance slot (no
-- RegisterAppearanceType): the Suite then keeps its Player aura layout and skins on its own page.
local CUSTOM_FRAME_EFFECTS = M.AuraSettings.CUSTOM_FRAME_EFFECTS
local DEBUFF_TYPE_BORDER_MODE_VALUES = M.AuraSettings.DEBUFF_TYPE_BORDER_MODE_VALUES
local COOLDOWN_SWIPE_DIRECTION_VALUES = M.AuraSettings.COOLDOWN_SWIPE_DIRECTION_VALUES
M.AURA_STEALABLE_STYLE_VALUES = M.AURA_STEALABLE_STYLE_VALUES
    or VTP "BORDER=Border|BORDER_ICON=Border + Icon|ICON=Icon"
M.AURA_PANDEMIC_STYLE_VALUES = M.AURA_PANDEMIC_STYLE_VALUES
    or VTP "BORDER=Border|TINT=Tint|BORDER_TINT=Border + Tint"
M.AURA_PANDEMIC_BLEND_VALUES = M.AURA_PANDEMIC_BLEND_VALUES or VTP "ADD=Additive|BLEND=Normal"
local AURA_SORT_DIRECTION_VALUES = M.AuraSettings.AURA_SORT_DIRECTION_VALUES
local DURATION_BAR_DISPLAY_VALUES = M.AuraSettings.DURATION_BAR_DISPLAY_VALUES
local DURATION_BAR_POSITION_VALUES = M.AuraSettings.DURATION_BAR_POSITION_VALUES
local DURATION_BAR_DIRECTION_VALUES = M.AuraSettings.DURATION_BAR_DIRECTION_VALUES
M.AURA_ICON_SHAPE_VALUES = VTP("RECTANGLE=Rectangular (current)|FOLLOW_PORTRAIT=Follow frame portrait|CIRCLE=Circle|ROUNDED=Rounded|DIAMOND=Diamond|"
    .. "HEXAGON=Hexagon|STAR=Star|BLIZZARD=Blizzard portrait")
--- The aura icon shapes for icons with no portrait to follow (castbar icons, the PvP trinket).
function M.IconShapeValues()
    local values = {}
    for _, item in ipairs(M.AURA_ICON_SHAPE_VALUES) do
        if item.value ~= "FOLLOW_PORTRAIT" then values[#values + 1] = item end
    end
    return values
end
local AURA_SHARED_COLOR_NOTE = M.AuraSettings.AURA_SHARED_COLOR_NOTE
local AuraSortMethodValues = M.AuraSettings.AuraSortMethodValues
local NormalizeAuraSortMethodForLane = M.AuraSettings.NormalizeAuraSortMethodForLane

-- The client model owns the answer, so a Mainline-family client (WoW Forever
-- included) keeps every Retail filter whatever project ID it reports and the
-- raw project is never asked here.
M.CLASSIC_AURA_FILTERS_REDUCED = MSUF.Client.IsClassic == true
local Tr = M.AuraSettings.Tr
local AuraCatalogToken = M.AuraControls.AuraCatalogToken

local function LaneFrameEffectSearchRouteMetadata(unit, lane, field)
    if field == "type" then
        return "auras3." .. tostring(unit or "shared") .. "."
            .. (lane == "buff" and "buff" or "debuff") .. ".frameEffectType"
    end
    return {}
end
local AuraControlMeta = M.AuraControls.AuraControlMeta
local NormalizeDebuffTypeBorderMode = M.AuraSettings.NormalizeDebuffTypeBorderMode
local RequestAuraRuntime = M.AuraControls.RequestAuraRuntime
local QueueAurasPageRefresh = M.AuraControls.QueueAurasPageRefresh
local ApplyUnit = M.AuraControls.ApplyUnit
local IsGroupScope = M.AuraSettings.IsGroupScope
local CurrentLane = M.AuraSettings.CurrentLane
local function CurrentAuraStyleContainer(scope)
    if scope == "appearance" and M.editorAuraView and M.editorAuraView.appearance then return M.editorAuraView.appearance end
    local container = scope == "appearance"
        and (M.auraAppearanceContainer or CurrentLane("auraStyleGFLane", "debuff"))
        or (M.auraStyleContainer or CurrentLane("auraStyleGFLane", "debuff"))
    if scope == "appearance" then
        if container ~= "buff" and container ~= "debuff"
            and container ~= "playerDefensives" and container ~= "targetDots" and container ~= "externals"
        then
            container = CurrentLane("auraStyleGFLane", "debuff")
        end
        return container
    end
    local custom = tostring(container):match("^custom[1234]$") ~= nil
    if container ~= "buff" and container ~= "debuff" and not custom then container = "debuff" end
    if IsGroupScope(scope) and custom then
        container = CurrentLane("auraStyleGFLane", "debuff")
    end
    return container
end
local function UnitLaneShown(unit, kind)
    return Model.UnitEnabled(unit) and Model.GroupShown(unit, kind)
end
local UNIT_AURA_DISPEL_WARNING = "Dispel Border, Overlay, and Symbol need this UnitFrame's Aura sensor. Enable Buffs or Debuffs, or turn on a Dispel feature "
    .. "to enable the sensor automatically. Set both icon caps to 0 if you want no aura icons."
local function UnitAuraSensorEnabled(unit)
    return Model.UnitEnabled(unit) == true
end
local ModeEnabled = MSUF.Require("MSUF_UF_OutlineModeEnabled", FILE)
local function UnitDispelRequested(unit)
    local db = EnsureDB()
    local general = type(db) == "table" and type(db.general) == "table" and db.general or nil
    local conf = type(db) == "table" and type(db[unit]) == "table" and db[unit] or nil
    local overlay = conf and conf.unitDispelOverlayEnabled
    if overlay == nil then overlay = general and general.unitDispelOverlayEnabled end
    local symbol = conf and conf.unitDispelSymbolEnabled
    if symbol == nil then symbol = general and general.unitDispelSymbolEnabled end
    if overlay == true or symbol == true then return true end
    local mode
    if conf and conf.hlOverride == true then mode = conf.dispelOutlineMode end
    if mode == nil then mode = general and general.dispelOutlineMode end
    local legacy = general and (general.dispelBorderEnabled == true or general.hlDispelBorderEnabled == true)
    if general and general.dispelBorderEnabled == nil and general.hlDispelBorderEnabled == nil then legacy = true end
    return ModeEnabled(mode, legacy)
end
local function ShowNoUnitAuraDispelWarning()
    if type(M.ShowStatusFeedback) == "function" then
        M.ShowStatusFeedback(UNIT_AURA_DISPEL_WARNING, "warning", 3.0)
    end
end
local function SetUnitLaneShown(ctx, unit, kind, shown, reason)
    if shown then
        Model.SetUnitEnabled(unit, true)
        Model.SetGroupShown(unit, kind, true)
    else
        Model.SetGroupShown(unit, kind, false)
        -- Hiding the last native lane must not disable the shared Aura sensor.
        -- A 0 icon cap is the supported sensor-only state used by Dispel.
    end
    ApplyUnit(ctx, unit, reason or "AURAS3_VISIBILITY", true)
    if UnitDispelRequested(unit) and not UnitAuraSensorEnabled(unit) then ShowNoUnitAuraDispelWarning() end
end
local GFAnchorValues = M.AuraSettings.GFAnchorValues
-- A lane duration-bar choice (Display, Position, Fill Mode): the backend's lane
-- accessor when it has one, otherwise the unit-wide value. Only `alternate` or
-- `fallback` is ever read back or stored.
local function LaneDurationBarChoice(unit, lane, name, key, fallback, alternate)
    local readName, writeName = "ReadLane" .. name, "WriteLane" .. name
    local function Read()
        if type(Model[readName]) == "function" then return Model[readName](unit, lane) end
        local value = Model.ReadValue and Model.ReadValue(unit, key, fallback) or fallback
        return value == alternate and alternate or fallback
    end
    local function Write(value)
        value = value == alternate and alternate or fallback
        if type(Model[writeName]) == "function" then
            Model[writeName](unit, lane, value)
        elseif type(Model.WriteValue) == "function" then
            Model.WriteValue(unit, key, value)
        end
    end
    return Read, Write
end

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

-- What the unit editor's aura bar rows (Specs/MSUF_Menu2_Specs_AuraBars.lua) need of a lane: its read, its writer
-- and its storage contract.
local function UnitBarAdapter(ctx, unit, kind)
    local controls = M.AuraControls
    local lane = MSUF.MSUF_Auras3.LaneKeySchema.LANE_SPECS[kind]
    local fields = { showAuraBars = lane.showAuraBarsKey, auraBarFill = lane.auraBarFillKey, auraBarStyle = lane.auraBarStyleKey }
    local function Refresh()
        ApplyUnit(ctx, unit, "AURAS3_BAR_PRESENTATION", true)
    end
    return {
        scope = "auras", path = "unit-workspace.lane." .. AuraCatalogToken(kind),
        shown = function() return UnitLaneShown(unit, kind) end,
        followsBuff = kind == "debuff" and function()
            local cfg = MSUF.MSUF_Auras3.ResolveUnitFrameConfig(unit)
            return MSUF.AuraConfig.CombinedAuraBarLanes(cfg and cfg.lanes) ~= nil
        end,
        get = function(key)
            if key == "showAuraBars" then return Model.ReadLaneAuraBars(unit, kind) end
            if key == "auraBarFill" then return Model.ReadLaneAuraBarFill(unit, kind) end
            return Model.ReadLaneAuraBarStyle(unit, kind)
        end,
        write = function(key, setting)
            local path = setting.keys[1]
            return {
                call = Model.WriteValue, context = unit, boolean = key == "showAuraBars",
                convert = key == "auraBarFill" and MSUF.AuraConfig.NormalizeAuraBarFill or nil,
                resolve = function() return path end, after = Refresh,
            }
        end,
        contract = function(key, field)
            local route = { setting = controls.UnitLayoutSetting(unit, { fields[key] }) }
            if key == "auraBarStyle" then
                route.searchSettingKeys = { "auras3." .. unit .. "." .. kind .. ".auraBarStyle." .. field }
            end
            return route
        end,
    }
end
Parts.UnitBarAdapter = UnitBarAdapter

-- Native classification filters per lane: label, filter key, tooltip and the
-- keys an enabled filter clears. Read-only; the unit editor's filter rows (Specs/MSUF_Menu2_Specs_Auras.lua) iterate them.
local UNIT_AURA_FILTER_SPECS = {
    buff = {
        { "Only mine", "onlyMine", "Only auras applied by the player." },
        { "Important", "onlyImportant", "Only auras Blizzard flags as important." },
        { "Applicable by me", "raid", "Helpful auras your character can apply (Blizzard RAID token)." },
        { "Raid combat", "raidInCombat", "Blizzard's in-combat raid Buff filter." },
        { "Also include nameplate-only", "includeNameplateOnly",
            "Broadens the selected filter to also admit Buffs Blizzard marks nameplate-only; it is not a standalone only-filter." },
        { "Dispellable / stealable by group", "includeDispellable", "Helpful enemy auras someone in your group can dispel, purge, or steal." },
        { "Any dispel / steal type", "dispellableAny", "Helpful enemy auras with any dispel type, even when your group cannot remove them." },
        { "External defensive", "externalDefensive", "External defensive Buffs." },
        { "Big defensive", "bigDefensive", "MSUF's curated major-defensive Spell-ID list on friendly frames; Blizzard's safe native classification is used "
            .. "where exact identity filtering is restricted." },
        { "Cancelable", "cancelable", "Only cancelable Buffs.", { "notCancelable" } },
        { "Not cancelable", "notCancelable", "Only non-cancelable Buffs.", { "cancelable" } },
    },
    debuff = {
        { "Only mine", "onlyMine", "Only Debuffs applied by the player.", { "nonPlayer" } },
        { "Important", "onlyImportant", "Only Debuffs Blizzard flags as important." },
        { "Dispellable by me", "raid", "Harmful auras your character can dispel (Blizzard RAID token)." },
        { "Raid combat", "raidInCombat", "Blizzard's in-combat raid Debuff filter." },
        { "Also include nameplate-only", "includeNameplateOnly",
            "Broadens the selected filter to also admit Debuffs Blizzard marks nameplate-only; it is not a standalone only-filter." },
        { "Dispellable by group", "includeDispellable", "Debuffs someone in your group can dispel." },
        { "Any dispel type", "dispellableAny", "Debuffs with a dispel type, even when your group cannot remove them." },
        { "Crowd control", "crowdControl", "Crowd-control Debuffs." },
        { "Non-player auras", "nonPlayer", "Only Debuffs not caused by any player or player pet.", { "onlyMine" } },
    },
}

Parts.UNIT_AURA_FILTER_SPECS = UNIT_AURA_FILTER_SPECS

-- Explicit load-time exports for the following responsibility modules.
Parts.AURA_SORT_DIRECTION_VALUES = AURA_SORT_DIRECTION_VALUES
Parts.ApplyService = ApplyService
Parts.ApplyUnit = ApplyUnit
Parts.AuraCatalogToken = AuraCatalogToken
Parts.AuraControlMeta = AuraControlMeta
Parts.AuraSortMethodValues = AuraSortMethodValues
Parts.AurasPage = AurasPage
Parts.COOLDOWN_SWIPE_DIRECTION_VALUES = COOLDOWN_SWIPE_DIRECTION_VALUES
Parts.CUSTOM_FRAME_EFFECTS = CUSTOM_FRAME_EFFECTS
Parts.CurrentAuraStyleContainer = CurrentAuraStyleContainer
Parts.DEBUFF_TYPE_BORDER_MODE_VALUES = DEBUFF_TYPE_BORDER_MODE_VALUES
Parts.DURATION_BAR_DIRECTION_VALUES = DURATION_BAR_DIRECTION_VALUES
Parts.DURATION_BAR_DISPLAY_VALUES = DURATION_BAR_DISPLAY_VALUES
Parts.DURATION_BAR_POSITION_VALUES = DURATION_BAR_POSITION_VALUES
Parts.GFAnchorValues = GFAnchorValues
Parts.LaneFrameEffectSearchRouteMetadata = LaneFrameEffectSearchRouteMetadata
Parts.Model = Model
Parts.NormalizeAuraSortMethodForLane = NormalizeAuraSortMethodForLane
Parts.QueueAurasPageRefresh = QueueAurasPageRefresh
Parts.RequestAuraRuntime = RequestAuraRuntime
Parts.RequestUFPreviewRefresh = RequestUFPreviewRefresh
Parts.SetUnitLaneShown = SetUnitLaneShown
Parts.Tr = Tr
Parts.UnitLaneShown = UnitLaneShown
Parts.floor = floor
Parts.max = max
Parts.min = min
Parts.pairs = pairs
Parts.tonumber = tonumber
Parts.tostring = tostring
Parts.type = type
