-- Aura model: the load-time handoff table of the aura editors (Parts), the unit scope accessors and icon-style apply behind the
-- Style rows, the unit lane visibility and the lane bar adapter. No widgets; the aura page kit with UI is Tools_Auras.
local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Model/MSUF_Menu2_Model_Auras.lua"
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- The shared UnitFrame preview refresh is taken at load and kept: unit style
-- previews refresh on every slider tick, so the hot path never resolves it.
local RequestUFPreviewRefresh = MSUF.UFPreview.RequestRefresh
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
local AURA_SORT_DIRECTION_VALUES = M.AuraSettings.AURA_SORT_DIRECTION_VALUES
local DURATION_BAR_DISPLAY_VALUES = M.AuraSettings.DURATION_BAR_DISPLAY_VALUES
local DURATION_BAR_POSITION_VALUES = M.AuraSettings.DURATION_BAR_POSITION_VALUES
local DURATION_BAR_DIRECTION_VALUES = M.AuraSettings.DURATION_BAR_DIRECTION_VALUES
M.AURA_ICON_SHAPE_VALUES = VTP("RECTANGLE=Rectangular (current)|FOLLOW_PORTRAIT=Follow frame portrait|CIRCLE=Circle|ROUNDED=Rounded|DIAMOND=Diamond|"
    .. "HEXAGON=Hexagon|STAR=Star|BLIZZARD=Blizzard portrait|SLANTED=Slanted|SLANTED_MIRROR=Slanted (mirrored)")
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
-- db: a profile to read instead of the one the aura model reads.
local function UnitDispelRequested(unit, db)
    db = db or Model.editorReadProfile or EnsureDB()
    local general = type(db) == "table" and type(db.general) == "table" and db.general or nil
    local conf = type(db) == "table" and type(db[unit]) == "table" and db[unit] or nil
    local overlay = conf and conf.unitDispelOverlayEnabled
    if overlay == nil then overlay = general and general.unitDispelOverlayEnabled end
    local symbol = conf and conf.unitDispelSymbolEnabled
    if symbol == nil then symbol = general and general.unitDispelSymbolEnabled end
    if overlay == true or symbol == true then return true end
    local mode = MSUF.UF.ConfigScopedValue(conf, general, "dispelOutlineMode")
    local legacy = general and (general.dispelBorderEnabled == true or general.hlDispelBorderEnabled == true)
    if general and general.dispelBorderEnabled == nil and general.hlDispelBorderEnabled == nil then legacy = true end
    return ModeEnabled(mode, legacy)
end
local function ShowNoUnitAuraDispelWarning()
    if type(M.ShowStatusFeedback) == "function" then
        M.ShowStatusFeedback(UNIT_AURA_DISPEL_WARNING, "warning", 3.0)
    end
end
-- The frames with an Aura sensor (boss and arena stand for boss1-5 and arena1-5) and their icon lanes.
local SENSOR_UNITS, UNIT_LANES = { "player", "target", "focus", "pet", "boss", "arena" }, { "buff", "debuff" }
local function SensorFlag(unit)
    local flags = MSUF.MSUF_Auras3.LaneKeySchema.UNIT_FLAG
    return flags[unit] or flags[unit .. "1"]
end
-- The unit's Aura sensor switched on for a lane or a Dispel display. The lanes read off while it was off (their own show flags
-- default to on), so they are saved off and stay off. A sensor needs the aura master switch: turned on here, it would show the
-- lanes of every other frame whose own flag is on, hidden by the master until now, so those lanes are saved off first.
local function EnableUnitAuraSensor(unit)
    if Model.UnitEnabled(unit) then return false end
    local auras = Model.EnsureDB()
    if type(auras) == "table" and auras.enabled ~= true then
        for i = 1, #SENSOR_UNITS do
            local other = SENSOR_UNITS[i]
            local flag = SensorFlag(other)
            if other ~= unit and flag and auras[flag] == true then
                for j = 1, #UNIT_LANES do
                    -- Each Boss and Arena member keeps its own lanes: one shown is enough, the write hides them all.
                    local lane = UNIT_LANES[j]
                    if MSUF.MSUF_Auras3.ForEachRuntimeUnit(other, Model.GroupShown, lane) then Model.SetGroupShown(other, lane, false) end
                end
            end
        end
    end
    Model.SetUnitEnabled(unit, true)
    for i = 1, #UNIT_LANES do Model.SetGroupShown(unit, UNIT_LANES[i], false) end
    if M.UnitEditorAuraRows then M.UnitEditorAuraRows.Invalidate() end
    return true
end
-- Whether unit's Aura sensor is on in the saved flags of db (nil: the saved profile; no such flag: nil). Not the aura model's
-- read: on the Copy window's private profile that would copy the saved aura table into it (it copies what it is asked for),
-- normalize and count it, for each counted pair. Not copied there yet, the copy left it as saved.
local function UnitAuraSensorFlag(unit, db)
    local flag = SensorFlag(unit)
    if not flag then return nil end
    local auras = db and rawget(db, "auras3") or EnsureDB().auras3
    return type(auras) == "table" and auras.enabled == true and auras[flag] == true
end
-- A write that can turn a Dispel display on (a copy, a reset to All frames, an All frames value): a unit that now shows one
-- gets its sensor. Turning a display off never touches the sensor: on with both lanes off it shows nothing (as 7.0 did).
-- db: a private profile (the Copy window's trial) to settle instead of the saved one, read as the copy read it.
local function EnsureUnitAuraSensor(unit, db)
    local prior = Model.editorReadProfile
    if db then
        Model.editorReadProfile = db
        -- A raise half way leaves the read profile set; the row guard clears it on the next frame (as UnitCopy CopyAurasInto).
        if not M.UnitEditorRows.Guard.on then M.UnitEditorRows.Guard.Watch() end
    end
    local changed = UnitDispelRequested(unit) and not UnitAuraSensorFlag(unit, db) and EnableUnitAuraSensor(unit) or false
    Model.editorReadProfile = prior
    return changed
end

-- The saved sensor keys of auras (nil: the saved profile's) by path: the master switch ("enabled"), each frame's flag
-- ("showTarget"), and per runtime unit whether its tables exist ("perUnit.target", "perUnit.target.layoutShared"), their
-- override marks and the lanes' show keys ("perUnit.target.layoutShared.showBuffs").
local LAYOUT_OVERRIDES, LANE_SHOW = { layout = "overrideLayout", layoutShared = "overrideSharedLayout" }, { "showBuffs", "showDebuffs" }
local function SensorPaths(auras)
    local out = {}
    auras = auras or EnsureDB().auras3
    if type(auras) ~= "table" then return out end
    out.enabled = auras.enabled
    for runtimeUnit, flag in pairs(MSUF.MSUF_Auras3.LaneKeySchema.UNIT_FLAG) do
        local pu, path = type(auras.perUnit) == "table" and auras.perUnit[runtimeUnit] or nil, "perUnit." .. runtimeUnit
        pu = type(pu) == "table" and pu or nil
        out[flag], out[path] = auras[flag], pu and true or nil
        for field, override in pairs(LAYOUT_OVERRIDES) do
            local layout = pu and type(pu[field]) == "table" and pu[field] or nil
            out[path .. "." .. field], out[path .. "." .. override] = layout and true or nil, pu and pu[override]
            for i = 1, #LANE_SHOW do out[path .. "." .. field .. "." .. LANE_SHOW[i]] = layout and layout[LANE_SHOW[i]] end
        end
    end
    return out
end
local function SetUnitLaneShown(ctx, unit, kind, shown, reason)
    -- Hiding the last lane leaves the shared sensor on for Dispel.
    local enabled = shown and EnableUnitAuraSensor(unit)
    Model.SetGroupShown(unit, kind, shown, not enabled)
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
        if key == "showDurationBar" and S.iconTimerOnly then
            -- A family can have different display choices on its members. Only the timer needs the overlay.
            Model.WriteLaneDurationBarDisplay(unit, lane, "OVERLAY", function(_, pu, area, display)
                if value and not pu[area] then pu[area] = {} end
                if pu[area] then M.ControlSchema.Companion(pu[area], display, value, "OVERLAY") end
                return false
            end)
        end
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
        local writeAll = StyleState.writeAll and Model.WriteAllSharedAppearanceValue
        if writeAll then
            writeAll(key, value)
        elseif type(Model.WriteSharedAppearanceValue) == "function" then
            Model.WriteSharedAppearanceValue(appearanceKind, key, value)
        end
        if key == "styleBorderEnabled" or key == "styleShadowEnabled" then iconStyleGates.Apply() end
        -- The runtime apply repaints the preview itself.
        if previewOnly == true then RefreshStylePreview() else ApplyIconStyleRuntime(reason) end
    end
    -- A channel left out (nil) stays each written type's own.
    local function IconStyleWriteColor(key, default, r, g, b, a, reason, previewOnly)
        if StyleState.writeAll then Model.WriteAllSharedAppearanceColor(key, default, r, g, b, a)
        else Model.WriteSharedAppearanceColor(appearanceKind, key, default, r, g, b, a) end
        if previewOnly == true then RefreshStylePreview() else ApplyIconStyleRuntime(reason) end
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
    return ApplyIconStyleRuntime, IconStyleWrite, IconStyleWriteColor, FlushIconStyleApply, ScheduleIconStyleReleaseApply,
        QueueIconStyleApply
end
-- Each written type's own stored color or its absence: Cancel must not hand the read type's color to the others.
local function IconStyleColorState(kinds, colorKey, reason, Apply)
    local function Styles()
        local _, shared = Model.EnsureDB()
        return shared.appearanceIconStyles or {}
    end
    return function()
        local styles, saved = Styles(), {}
        for _, kind in ipairs(kinds) do
            local style = styles[kind]
            saved[kind] = { missing = not style, color = style and style[colorKey] }
        end
        return saved
    end, function(saved)
        local styles = Styles()
        for kind, old in pairs(saved) do
            local style = styles[kind]
            if style then
                A3.IconSkins.BeforeWrite(kind, style)
                style[colorKey] = old.color
                if old.missing and not next(style) then styles[kind] = nil end
            end
        end
        Apply(reason)
    end
end
-- One RGB target of the Icon Border & Shadow ::: picker; alpha stays on its slider.
local function IconStyleColorTarget(label, historyLabel, colorKey, defaultColor, reason, ReadColor, WriteColor, kinds, Apply)
    local captureState, restoreState = IconStyleColorState(kinds, colorKey, reason, Apply)
    return {
        label = label,
        historyLabel = historyLabel,
        getRGB = function()
            local c = ReadColor(colorKey, defaultColor)
            return c[1] or 0, c[2] or 0, c[3] or 0
        end,
        setRGB = function(r, g, blue) WriteColor(colorKey, defaultColor, r, g, blue, nil, reason) end,
        captureState = captureState, restoreState = restoreState,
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
-- colors, written and applied through the same helpers. refreshPreview repaints the caller's own preview while a color is dragged.
local function Idle() end
local ICON_STYLE_BORDER_DEFAULT = { 0, 0, 0, 1 }
local ICON_STYLE_SHADOW_DEFAULT = { 0, 0, 0, 0.8 }
function Parts.IconStyleColorOptions(kind, refreshPreview)
    local writeAll = kind == "all" or kind == nil
    local readKind = writeAll and "buff" or kind
    local kinds = writeAll and Model.ALL_APPEARANCE_KINDS or { readKind }
    local Apply, _, IconStyleWriteColor = CreateIconStyleApply(
        { appearanceKind = readKind, writeAll = writeAll, RefreshStylePreview = refreshPreview or Idle }, { Apply = Idle })
    local function ReadColor(colorKey, defaultColor)
        local c = type(Model.ReadSharedAppearanceValue) == "function"
            and Model.ReadSharedAppearanceValue(readKind, colorKey, defaultColor) or defaultColor
        if type(c) ~= "table" then c = defaultColor end
        return c
    end
    return {
        title = "Icon border and shadow colors",
        note = AURA_SHARED_COLOR_NOTE,
        scopeTag = "All frames",
        historySource = "menu:auras-icon-style-color",
        getTargets = function()
            return {
                IconStyleColorTarget("Icon Border Color", "Aura icon border color", "styleBorderColor",
                    ICON_STYLE_BORDER_DEFAULT, "AURAS3_ICON_STYLE_BORDER_COLOR", ReadColor, IconStyleWriteColor, kinds, Apply),
                IconStyleColorTarget("Icon Shadow Color", "Aura icon shadow color", "styleShadowColor",
                    ICON_STYLE_SHADOW_DEFAULT, "AURAS3_ICON_STYLE_SHADOW_COLOR", ReadColor, IconStyleWriteColor, kinds, Apply),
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
        -- CopyAuraBarStyle replaces the style. Keep each physical unit's
        -- original (possibly inherited) value, including boss and arena slots.
        colorState = function()
            local units = MSUF.MSUF_Auras3.LaneKeySchema.UNIT_FAMILIES[unit] or { unit }
            local key = lane.auraBarStyleKey
            return {
                captureState = function()
                    local perUnit = MSUF_DB.auras3 and MSUF_DB.auras3.perUnit
                    local saved = { missing = not perUnit }
                    for i, id in ipairs(units) do
                        local row = perUnit and perUnit[id]
                        local layout = row and row.layoutShared
                        saved[i] = { missing = not row, override = row and row.overrideSharedLayout,
                            noLayout = not layout, style = layout and layout[key] }
                    end
                    return saved
                end,
                restoreState = function(saved)
                    local perUnit = MSUF_DB.auras3 and MSUF_DB.auras3.perUnit
                    if not perUnit then return end
                    for i, id in ipairs(units) do
                        local row, old = perUnit[id], saved[i]
                        if row then
                            row.overrideSharedLayout = old.override
                            if row.layoutShared then
                                row.layoutShared[key] = old.style
                                if old.noLayout and not next(row.layoutShared) then row.layoutShared = nil end
                            end
                            if old.missing and not next(row) then perUnit[id] = nil end
                        end
                    end
                    if saved.missing and not next(perUnit) then MSUF_DB.auras3.perUnit = nil end
                    Refresh()
                end,
            }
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
Parts.EnableUnitAuraSensor = EnableUnitAuraSensor
Parts.EnsureUnitAuraSensor = EnsureUnitAuraSensor
Parts.UnitDispelRequested = UnitDispelRequested
Parts.UnitAuraSensorFlag = UnitAuraSensorFlag
Parts.SensorPaths = SensorPaths
Parts.Tr = Tr
Parts.UnitLaneShown = UnitLaneShown
Parts.floor = floor
Parts.max = max
Parts.min = min
Parts.pairs = pairs
Parts.tonumber = tonumber
Parts.tostring = tostring
Parts.type = type
