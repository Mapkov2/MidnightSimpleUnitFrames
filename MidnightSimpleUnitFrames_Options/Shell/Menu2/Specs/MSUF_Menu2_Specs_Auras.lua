local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- Spec family: the Buffs and Debuffs lanes (layout, ordering, filters, style, full-frame effect) and the pet's HoT switches.
-- The custom containers (Custom 1-3, Defensive Buffs, Dots on target) are Specs/MSUF_Menu2_Specs_AurasCustom.lua. Every row
-- here is the Schema row the 7.0 aura workspace builds (Pages/MSUF_Menu2_Auras*.lua):
-- the same control id, saved key, read, write, apply reason and gate. Aura rows read and write inside the aura
-- view the editor part names (M.UnitEditorAuraRows.Invoker): reads share one profile snapshot, a write runs the
-- model's writer and releases it. tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control.
local PAGE_NOTE = "Resolves the selected aura scope and lane, canonicalizes values and requests the aura runtime."
local CELL_NOTE = "Executes the existing composite command, conversion or selection-dependent policy."

-- The aura pages show their help tooltip with the aura options (Tools/MSUF_Menu2_Tools_AuraControls.lua, AddTooltip). A row declares
-- its tip as { title, body }, or a function returning one when the text needs a value that is not ready at load.
local function Tip(tip)
    if type(tip) == "function" then tip = tip() end
    return tip and Specs.Tip(tip[1], tip[2], Specs.TipOpts.aura)
end

local function Parts() return M.AurasParts end
local function Model() return MSUF.MSUF_Auras3.MenuModel end
local function Token(value) return M.AuraCatalogToken(value) end
local function Meta(ctx, ...) return M.AuraControls.AuraControlMeta(ctx, ...) end

-- A row of the aura workspace. `build(env)` returns the page row: kind (toggle, slider, dropdown, textinput,
-- color), label, get, set (a function or { write = contract }), meta (AuraControlMeta), values or min/max/step,
-- enabled (the page's gate), reason (customSetReason), tip and the optional hooks of Specs.AddRow.
-- `cell` marks a row W.SettingsRows builds (7.0 binds it through BuildCardControl, then owns it as an aura row).
local function Declaration(env, r)
    local setting, kind = env.setting, r.kind
    -- W.SettingsRows resolves a values function when it builds the cell.
    if r.cell and type(r.values) == "function" then r.values = r.values() end
    local Invoker = M.UnitEditorAuraRows.Invoker
    local decl = { kind = kind, values = r.values, colorLabel = r.colorLabel, enabled = r.enabled, reason = r.disabledReason, value = r.value,
        alwaysOn = r.alwaysOn, dependents = r.dependents, onOptionSelected = r.onOptionSelected, beforeBind = r.beforeBind,
        invoke = Invoker(setting, nil, "read"), invokeWrite = Invoker(setting, nil, "write") }
    local prepare = r.filterHistory and Invoker(setting, nil, "read") and M.UnitEditorAuraRows.PrepareFilterHistory(setting)
    if prepare then
        -- A filter write first materializes the sparse filter tables, so its undo step restores them.
        local canWrite = M.UnitEditorRows.CanWrite(setting, env.unit)
        function env.ctx.prepareNativeHistory()
            if (not canWrite or canWrite()) and Specs.Gate(decl, env.unit) and not M.IsConfigCombatLocked() then prepare() end
        end
    end
    if kind == "button" then
        decl.action, decl.history = r.action, r.history
        decl.row = { "button", r.meta.controlId, nil, { r.label } }
        function decl.spec()
            return { id = r.meta.controlId, kind = "button", labelKey = r.label, scope = "auras", applyDomain = "auras", meta = r.meta,
                actionKey = r.meta.actionKey, setting = r.meta.setting }
        end
        return decl
    end
    local args = { r.label }
    if kind == "slider" then args = { r.label, r.min, r.max, r.step or 1 }
    elseif kind == "dropdown" then args = { r.label, r.values } end
    if r.cell then
        local row = { kind = kind, label = r.label, id = r.id, values = r.values, min = r.min, max = r.max, step = r.step,
            default = r.default, get = r.get, set = r.set, customSetReason = r.reason or CELL_NOTE, tip = Tip(r.tip) }
        for key, value in pairs(r.meta) do if row[key] == nil then row[key] = value end end
        local metadata = row
        if kind == "slider" then
            metadata = {}
            for key, value in pairs(row) do metadata[key] = value end
            metadata.step, metadata.roundStep = row.step or 1, true
        end
        decl.row = { kind, row.id, row.default, args, tip = row.tip }
        function decl.spec()
            local spec = { id = row.controlId, kind = kind, labelKey = r.label, scope = "auras", applyDomain = "auras",
                meta = row, nativeMetadata = { metadata }, setting = row.setting, settingPath = row.settingKey,
                get = row.get, set = row.set, customSetReason = row.customSetReason }
            if kind == "slider" then
                spec.range = { r.min, r.max, r.step or 1 }
                spec.defaultSource = function() return row.default end
            end
            return spec
        end
        return decl
    end
    -- The page row AurasPage.Row prepares: its control id and fallback come from the meta.
    local row = { kind, nil, nil, args, get = r.get, set = r.set, meta = r.meta, tip = Tip(r.tip), commitOnBlur = r.commitOnBlur,
        textAdapter = kind == "textinput" or nil, customSetReason = r.reason }
    if type(row.set) == "table" then row.write, row.set = row.set.write, nil end
    row.customSetReason = row.customSetReason or PAGE_NOTE
    row[2], row[3] = r.meta.controlId, r.meta.fallback
    row.scope, row.domain = "auras", r.meta.ephemeral and "menuState" or "auras"
    decl.row = row
    return decl
end
local function Aura(key, build)
    Specs.AddRow(key, function(env)
        -- Search finds the row by the view the editor part selects (the page sets this while it builds a view).
        M.AuraControls.ConfigureSearchView(env.ctx, env.setting.prepareKind, env.setting.prepareValue)
        return Declaration(env, build(env, env.ctx, env.unit))
    end)
end

-- The aura units' lanes: Buffs ("buff") and Debuffs ("debuff"); both carry the same rows.
local LANES = { "buff", "debuff" }
local function Reduced() return M.CLASSIC_AURA_FILTERS_REDUCED == true end
local function Retail() return MSUF.Client.IsRetail == true end
local function AnchorValues()
    local model = Model()
    return type(model.AuraAnchorValues) == "function" and model.AuraAnchorValues() or Parts().GFAnchorValues()
end

-- The embedded unit preview repaints through the page's own hook when it set one, else through the aura parts.
local function RepaintPreview(ctx, reason)
    local refresh = ctx and ctx._msuf2RefreshUnitPreview
    if type(refresh) == "function" then refresh(reason) else Parts().RequestUFPreviewRefresh(reason) end
end

-- 7.0: AuraControls.AddAuraTooltipHelp.
local function AuraTooltipTip()
    return { "Aura tooltip", M.Format("Controls this aura lane independently. Always / Out of Combat / Modifier / Never under %s affect only "
        .. "unit and group frames. Auras only reuse the selected Blizzard/MSUF look and cursor placement.",
        M.NavPath("opt_misc", "Unit frame tooltips")) }
end
-- The Classic aura backends mark stealable buffs from their own scan, so the native AuraButton note is not true there.
local function StealableTip()
    if Reduced() then return nil end
    return { "Native stealable marker", "Uses Blizzard's 12.1 AuraButton stealable filter. It adds no MSUF aura scan, ticker, or OnUpdate." }
end
local COOLDOWN_FORMAT_TIP = { "Cooldown text format",
    "Remaining time below this value uses one decimal place. Timers show unitless seconds below 1 minute and "
        .. "localized minutes above it. Set 0 for whole seconds only." }

-- A single column cannot wrap, and bars have their own layout. Name the
-- active restriction so the editor can link back to the exact control.
local function PerRowGate(readLayout, shown, laneReason)
    local bars = M.Widgets.TurnOffReason("As Bars")
    local columns = M.Widgets.SetValueReason("Growth", "Multiple columns")
    local function BlockedBy()
        local growth, asBars = readLayout()
        if asBars then return bars end
        growth = tostring(growth or ""):upper()
        if growth == "UP" or growth == "DOWN" then return columns end
    end
    local function Enabled() return (not shown or shown()) and not BlockedBy() end
    local function Reason()
        if shown and not shown() then
            if laneReason then return laneReason() end
            return
        end
        local why = BlockedBy()
        if why then return why() end
    end
    return Enabled, Reason
end

-- Lane > Layout (7.0: BuildCompactUnitAuraLayout).
local function LayoutRows(lane)
    local base = "auras.unit-workspace.lane." .. lane .. ".layout."
    local view = "\031" .. lane .. "_layout"
    local function Path(suffix) return "unit-workspace.lane." .. Token(lane) .. ".layout." .. suffix end
    Aura(base .. "visible" .. view, function(_, ctx, unit)
        local P = Parts()
        return { kind = "toggle", label = "Visible",
            get = function() return P.UnitLaneShown(unit, lane) end,
            set = function(v) P.SetUnitLaneShown(ctx, unit, lane, v, "AURAS3_UNIT_PAGE_" .. (lane == "buff" and "BUFFS" or "DEBUFFS")) end,
            meta = Meta(ctx, Path("visible"), nil, "auras3." .. unit .. "." .. lane .. ".visible") }
    end)
    local function Shown(unit) return Parts().UnitLaneShown(unit, lane) end
    local function Cell(suffix, Build)
        Aura(base .. suffix .. view, function(_, ctx, unit)
            local r = Build(unit, ctx)
            r.cell, r.meta = true, Meta(ctx, Path(r.path))
            r.enabled = r.enabled or function() return Shown(unit) end
            return r
        end)
    end
    local defaultAnchor = lane == "buff" and "BOTTOMRIGHT" or "TOPLEFT"
    Cell("anchor", function(unit, ctx)
        local model = Model()
        return { kind = "dropdown", label = "Anchor", id = "anchor", path = "anchor", values = AnchorValues,
            get = function() return type(model.ReadLaneAnchor) == "function" and model.ReadLaneAnchor(unit, lane) or defaultAnchor end,
            set = function(v)
                if type(model.WriteLaneAnchor) == "function" then
                    model.WriteLaneAnchor(unit, lane, v)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_UNIT_ANCHOR")
                end
            end }
    end)
    Cell("growth", function(unit, ctx)
        local model = Model()
        return { kind = "dropdown", label = "Growth", id = "growth", path = "growth",
            values = function() return type(model.LaneGrowthValues) == "function" and model.LaneGrowthValues() or model.GrowthValues() end,
            get = function()
                return type(model.ReadLaneGrowthPair) == "function" and model.ReadLaneGrowthPair(unit, lane) or model.ReadLaneGrowth(unit, lane)
            end,
            set = function(v)
                if type(model.WriteLaneGrowthPair) == "function" then model.WriteLaneGrowthPair(unit, lane, v)
                else model.WriteLaneGrowth(unit, lane, v) end
                M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_UNIT_GROWTH", true)
            end }
    end)
    -- label, id, saved path token, range, default, read, write, apply reason.
    local function Number(suffix, label, id, path, low, high, default, Read, Write, reason, gate)
        Cell(suffix, function(unit, ctx)
            local enabled, disabledReason
            if gate then enabled, disabledReason = gate(unit) end
            -- Eight 25.25-wide icons plus seven one-pixel gaps fit a 209-wide frame exactly.
            return { kind = "slider", label = label, id = id, path = Token(path), min = low, max = high,
                step = suffix == "icon-size" and .25 or 1,
                default = type(default) == "function" and default() or default,
                get = function() return Read(unit) end,
                set = function(v)
                    Write(unit, v)
                    M.AuraControls.ApplyUnit(ctx, unit, reason)
                end,
                enabled = enabled, disabledReason = disabledReason }
        end)
    end
    local function Settings() return M.AuraSettings end
    -- A 0 icon cap is valid (e.g., dispel-only); Max must stay writable while the sensor and lane switch are on.
    local function MaxGate(unit)
        local model = Model()
        local spec = MSUF.MSUF_Auras3.LaneKeySchema.LANE_SPECS[lane]
        return function()
            return model.UnitEnabled(unit) == true and spec ~= nil and model.ReadBool(unit, spec.showKey, true) == true
        end
    end
    Number("max-icons", "Max", "max", "max-icons", 0, 80, function() return Settings().LaneDefaultMax(lane) end,
        function(unit) return Model().ReadNumber(unit, Settings().LaneMaxKey(lane), Settings().LaneDefaultMax(lane), 0, 80) end,
        function(unit, v) Model().WriteNumber(unit, Settings().LaneMaxKey(lane), v, 0, 80) end, "AURAS3_UNIT_MAX", MaxGate)
    Number("icon-size", "Size", "size", "icon-size", 10, 80, 26,
        function(unit) return Model().ReadNumber(unit, Settings().LaneSizeKey(lane), 26, 1, 128) end,
        function(unit, v) Model().WriteNumber(unit, Settings().LaneSizeKey(lane), v, 1, 128) end, "AURAS3_UNIT_SIZE")
    Number("icon-height", "Icon height (percent)", "heightPercent", "icon-height", 25, 200, 100,
        function(unit) return Model().ReadLaneStyleNumber(unit, lane, "iconHeightPercent", 100, 25, 200) end,
        function(unit, v) Model().WriteLaneStyleNumber(unit, lane, "iconHeightPercent", v, 25, 200) end, "AURAS3_UNIT_HEIGHT")
    Number("icon-opacity", "Icon opacity (percent)", "opacityPercent", "icon-opacity", 0, 100, 100,
        function(unit) return Model().ReadLaneStyleNumber(unit, lane, "iconOpacityPercent", 100, 0, 100) end,
        function(unit, v) Model().WriteLaneStyleNumber(unit, lane, "iconOpacityPercent", v, 0, 100) end, "AURAS3_UNIT_OPACITY")
    Number("per-row", "Per row", "perRow", "per-row", 1, 40, nil,
        function(unit) return Model().ReadLanePerRow(unit, lane) end,
        function(unit, v) Model().WriteLanePerRow(unit, lane, v) end, "AURAS3_UNIT_PER_ROW",
        function(unit)
            return PerRowGate(function()
                local model = Model()
                local growth = type(model.ReadLaneGrowthPair) == "function" and model.ReadLaneGrowthPair(unit, lane)
                    or model.ReadLaneGrowth(unit, lane)
                return growth, Retail() and model.ReadLaneAuraBars(unit, lane)
            end, function() return Shown(unit) end)
        end)
    Number("spacing", "Gap", "gap", "spacing", 0, 12, 2,
        function(unit) return Model().ReadLaneSpacing(unit, lane) end,
        function(unit, v) Model().WriteLaneSpacing(unit, lane, v) end, "AURAS3_UNIT_SPACING")
    Number("layer", "Layer (0-30)", "layer", "layer", 0, 30, lane == "buff" and 5 or 6,
        function(unit)
            local model = Model()
            return type(model.ReadLaneLayer) == "function" and model.ReadLaneLayer(unit, lane) or (lane == "buff" and 5 or 6)
        end,
        function(unit, v) if type(Model().WriteLaneLayer) == "function" then Model().WriteLaneLayer(unit, lane, v) end end,
        "AURAS3_UNIT_LAYER")
end

-- Lane > Ordering (7.0: BuildUnitOrdering).
local function OrderingRows(lane)
    local view = "\031" .. lane .. "_behavior"
    local function Apply(ctx, unit, reason)
        M.AuraControls.ApplyUnit(ctx, unit, reason)
        Parts().ApplyService.Flush()
        RepaintPreview(ctx, reason)
    end
    local function OrderMeta(ctx, unit, reason, token, field)
        return M.AuraControls.AuraControlMetaAtVisiblePath(ctx, "style.lane." .. Token(lane) .. "." .. Token(reason),
            "unit-workspace.lane." .. Token(lane) .. ".ordering." .. token, nil,
            { searchSettingKeys = { "auras3." .. unit .. "." .. lane .. "." .. field } })
    end
    Aura("auras.style.lane." .. lane .. ".auras3-sort-method" .. view, function(_, ctx, unit)
        local model, S = Model(), M.AuraSettings
        return { kind = "dropdown", label = "Sort by", values = S.AuraSortMethodValues(lane),
            get = function()
                local read = type(model.ReadLaneStyleString) == "function" and model.ReadLaneStyleString(unit, lane, "sortMethod", "DEFAULT")
                return S.NormalizeAuraSortMethodForLane(lane, read or "DEFAULT")
            end,
            set = function(value)
                value = S.NormalizeAuraSortMethodForLane(lane, value)
                if type(model.WriteLaneStyleString) == "function" then model.WriteLaneStyleString(unit, lane, "sortMethod", value) end
                Apply(ctx, unit, "AURAS3_SORT_METHOD")
            end,
            meta = OrderMeta(ctx, unit, "AURAS3_SORT_METHOD", "sort-method", "sortMethod"),
            tip = { "Aura sorting", "Only relevant sorting methods are shown for buffs and debuffs." } }
    end)
    Aura("auras.style.lane." .. lane .. ".auras3-sort-direction" .. view, function(_, ctx, unit)
        local model = Model()
        return { kind = "dropdown", label = "Order", values = M.AuraSettings.AURA_SORT_DIRECTION_VALUES,
            get = function()
                local reverse = false
                if type(model.ReadLaneStyleBool) == "function" then reverse = model.ReadLaneStyleBool(unit, lane, "sortReverse", false)
                elseif type(model.ReadBool) == "function" then reverse = model.ReadBool(unit, "sortReverse", false) end
                return reverse == true and "REVERSE" or "NORMAL"
            end,
            set = function(value)
                if type(model.WriteLaneStyleBool) == "function" then model.WriteLaneStyleBool(unit, lane, "sortReverse", value == "REVERSE")
                elseif type(model.WriteBool) == "function" then model.WriteBool(unit, "sortReverse", value == "REVERSE") end
                Apply(ctx, unit, "AURAS3_SORT_DIRECTION")
            end,
            meta = OrderMeta(ctx, unit, "AURAS3_SORT_DIRECTION", "sort-direction", "sortReverse"),
            tip = { "Aura sort order", "Reversed flips the complete priority order." } }
    end)
end

-- The Maximum duration slider reads "Off" at 0 and "Ns" above it (7.0: AuraControls.ConfigureMaxDurationSlider).
local function MaxDurationFormat(control)
    local Round = M.AuraSettings.Round
    control:SetValueFormatter(function(value)
        value = Round(value)
        return value <= 0 and "Off" or (tostring(value) .. "s")
    end)
    control:SetValueParser(function(value)
        value = tostring(value or ""):lower()
        if value == "off" then return 0 end
        return tonumber(value:match("%d+"))
    end)
end
local MAX_DURATION_TIP = { "Maximum duration",
    "Off shows auras of any duration. Otherwise, auras whose total duration exceeds this number of seconds are hidden." }

-- The native classification switches of a lane, in the order the page lists them.
local NATIVE_FILTERS = {
    buff = { "highlights", "onlyMine", "onlyImportant", "raid", "raidInCombat", "includeNameplateOnly", "includeDispellable", "dispellableAny",
        "externalDefensive", "bigDefensive", "cancelable", "notCancelable" },
    debuff = { "onlyMine", "onlyImportant", "raid", "raidInCombat", "includeNameplateOnly", "includeDispellable", "dispellableAny",
        "crowdControl", "nonPlayer" },
}
-- Native classification filters per lane: label, filter key, tooltip and the keys an enabled filter clears. Read-only; the lane's
-- filter rows iterate them.
local UNIT_AURA_FILTER_SPECS = {
    buff = {
        { "MSUF Highlights", "highlights", "Selected major cooldowns. Blizzard may hide enemy buffs. Duration filters are ignored.", { "onlyMine" } },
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

-- Lane > Filters (7.0: BuildCompactUnitAuraFilters, BuildClassicUnitAuraFilters).
local function FilterRows(lane)
    local view = "\031" .. lane .. "_filters"
    local function Path(token) return "unit-workspace.lane." .. Token(lane) .. ".filters." .. token end
    local function Filter(token, build)
        Aura("auras.unit-workspace.lane." .. lane .. ".filters." .. token .. view, function(_, ctx, unit)
            local r = build(ctx, unit, Model())
            if lane == "buff" and not Reduced() and (token == "onlymine" or token == "hide-permanent" or token == "max-duration") then
                local enabled, reason = r.enabled, r.disabledReason
                local function Highlights()
                    local model = Model()
                    return model.LaneFiltersEnabled(unit, lane) and model.ReadFilter(unit, lane, "highlights", false)
                end
                function r.enabled() return not Highlights() and (not enabled or enabled()) end
                function r.disabledReason()
                    if Highlights() then return M.Tr("MSUF Highlights ignores this option.") end
                    if reason then return reason() end
                end
            end
            r.filterHistory = true
            return r
        end)
    end
    Filter("enabled", function(ctx, unit, model)
        return { kind = "toggle", label = "Enable filters",
            get = function() return model.LaneFiltersEnabled(unit, lane) end,
            set = function(value)
                model.SetLaneFiltersEnabled(unit, lane, value)
                M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_ENABLE", true)
            end,
            meta = Meta(ctx, Path("enabled"), nil, "auras3." .. unit .. "." .. lane .. ".filtersEnabled"),
            tip = { "Enable filters", "Turns aura classification filters on or off for this exact lane. "
                .. "Big Defensive uses MSUF's curated list on friendly frames." } }
    end)
    Filter("hide-permanent", function(ctx, unit, model)
        return { kind = "toggle", label = "Hide permanent",
            get = function() return type(model.ReadBlacklistHidePermanent) == "function" and model.ReadBlacklistHidePermanent(unit, lane) == true end,
            set = function(value)
                if type(model.WriteBlacklistHidePermanent) == "function" and model.WriteBlacklistHidePermanent(unit, lane, value) then
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_HIDE_PERMANENT", true)
                end
            end,
            meta = Meta(ctx, Path("hide-permanent"), nil, "auras3." .. unit .. "." .. lane .. ".blacklist.hidePermanent"),
            tip = { "Hide permanent auras", Reduced() and "Always excludes auras without a duration."
                or "Always excludes auras without a duration, even when Blizzard token filters are disabled." } }
    end)
    Filter("max-duration", function(ctx, unit, model)
        return { kind = "slider", label = "Maximum duration", min = 0, max = 180, step = 1, beforeBind = MaxDurationFormat,
            get = function() return type(model.ReadBlacklistMaxDuration) == "function" and model.ReadBlacklistMaxDuration(unit, lane) or 0 end,
            set = function(value)
                if type(model.WriteBlacklistMaxDuration) == "function" and model.WriteBlacklistMaxDuration(unit, lane, value) then
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_" .. tostring(lane):upper() .. "_MAX_DURATION", true)
                end
            end,
            meta = Meta(ctx, Path("max-duration"), nil, {}), tip = MAX_DURATION_TIP }
    end)
    -- Classic keeps the supported ownership filters instead of the native switches (7.0: BuildClassicUnitAuraFilters).
    local classic = {
        ["only-mine"] = function(ctx, unit, model)
            return { kind = "toggle", label = "Only mine",
                get = function() return model.LaneFiltersEnabled(unit, lane) and model.ReadFilter(unit, lane, "onlyMine", false) == true end,
                set = function(value)
                    local shown, off = model.LaneFiltersEnabled(unit, lane) == true, {}
                    if value == true and lane == "debuff" and shown and model.ReadFilter(unit, lane, "nonPlayer", false) == true then
                        off[1] = "Non-Player Auras"
                    end
                    if value == true and not shown then model.SetLaneFiltersEnabled(unit, lane, true) end
                    if value == true and lane == "debuff" then model.WriteFilter(unit, lane, "nonPlayer", false) end
                    model.WriteFilter(unit, lane, "onlyMine", value == true)
                    M.AuraControls.FiltersTurnedOff(off)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_" .. lane .. "_onlyMine", true)
                end,
                meta = Meta(ctx, Path("only-mine"), nil, "auras3." .. unit .. "." .. lane .. ".filter.onlyMine"),
                tip = { "Only mine", lane == "debuff" and "Only Debuffs applied by the player." or "Only auras applied by the player." } }
        end,
        ["non-player"] = function(ctx, unit, model)
            return { kind = "toggle", label = "Non-Player Auras",
                get = function() return model.LaneFiltersEnabled(unit, lane) and model.ReadFilter(unit, lane, "nonPlayer", false) == true end,
                set = function(value)
                    local off = {}
                    if value == true then
                        if model.LaneFiltersEnabled(unit, lane) and model.ReadFilter(unit, lane, "onlyMine", false) == true then off[1] = "Only mine" end
                        model.SetLaneFiltersEnabled(unit, lane, true)
                        model.WriteFilter(unit, lane, "onlyMine", false)
                    end
                    model.WriteFilter(unit, lane, "nonPlayer", value == true)
                    M.AuraControls.FiltersTurnedOff(off)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_" .. lane .. "_nonPlayer", true)
                end,
                meta = Meta(ctx, "unit-workspace.lane.debuff.filters.non-player", nil, "auras3." .. unit .. ".debuff.filter.nonPlayer") }
        end,
    }
    -- A native switch (label, saved key, tip, the keys an enabled one clears), written like the page's BuildCompactUnitAuraFilters.
    local function Native(key)
        return function(ctx, unit, model)
            local specs, spec = UNIT_AURA_FILTER_SPECS[lane], nil
            for _, candidate in ipairs(specs) do if candidate[2] == key then spec = candidate end end
            local route = "auras3." .. unit .. "." .. lane .. ".filter." .. key
            if lane == "debuff" and key == "raid" then
                route = { searchSettingKeys = { "auras3." .. unit .. ".debuff.filter.raid", "auras3." .. unit .. ".debuff.filter.exclusive" } }
            end
            return { kind = "toggle", label = spec[1],
                get = function()
                    if key == "raid" and model.ReadFilter(unit, lane, "exclusive", "none") == "raid" then return true end
                    return model.ReadFilter(unit, lane, key, false) == true
                end,
                set = function(value)
                    local modifier = key == "onlyMine" or key == "includeNameplateOnly"
                    local off = {}
                    local function Clear(other)
                        if model.ReadFilter(unit, lane, other, false) == true
                            or other == "raid" and model.ReadFilter(unit, lane, "exclusive", "none") == "raid" then
                            for j = 1, #specs do if specs[j][2] == other then off[#off + 1] = specs[j][1] end end
                        end
                        model.WriteFilter(unit, lane, other, false)
                    end
                    -- Blizzard joins native filter tokens as an intersection: classification choices act as one selector.
                    if value == true and not modifier then
                        for j = 1, #specs do
                            local other = specs[j][2]
                            if other ~= key and other ~= "onlyMine" and other ~= "includeNameplateOnly" then Clear(other) end
                        end
                    end
                    if value == true and type(spec[4]) == "table" then
                        for j = 1, #spec[4] do Clear(spec[4][j]) end
                    end
                    M.AuraControls.FiltersTurnedOff(off)
                    -- Older profiles stored the RAID token in a second Exclusive dropdown; fold it into the Raid switch.
                    if key == "raid" or (value == true and not modifier) then model.WriteFilter(unit, lane, "exclusive", "none") end
                    model.WriteFilter(unit, lane, key, value)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_" .. lane .. "_" .. key, true)
                    if not modifier or spec[4] then M.AuraControls.QueueAurasPageRefresh(ctx, "auras-filter-conflict") end
                end,
                meta = Meta(ctx, Path(Token(key)), nil, route), tip = { spec[1], spec[3] },
                enabled = function() return model.LaneFiltersEnabled(unit, lane) end,
                disabledReason = M.Widgets.TurnOnReason("Enable filters", function() return model.LaneFiltersEnabled(unit, lane) end) }
        end
    end
    for _, key in ipairs(NATIVE_FILTERS[lane]) do Filter(Token(key), Native(key)) end
    for token, build in pairs(classic) do Filter(token, build) end
end

-- Lane > Style (7.0: Pages/MSUF_Menu2_Auras_Style.lua, BuildUnitStyle*). Reads and writes go through the page's scope
-- accessors (Parts.UnitStyleScope); every write applies the unit and repaints the embedded unit preview.
local STYLE_REPAINT = "AURAS3_UNIT_STYLE_DUMMY"
-- The duration bar rows follow the lane's bar state on the Retail clients (7.0: refreshDurationBarSummary): what enables a
-- row, given whether the bar is on and whether the lane shows as aura bars.
local BAR_RULES = {
    timer = function(_, asBars) return not asBars end,
    bar = function(on, asBars) return on and not asBars end,
    fill = function(on, asBars) return on or asBars end,
}
local DURATION_BAR_TIPS = {
    display = { "Duration bar display", "Bar Only hides the aura icon. Icon + Bar keeps the icon and draws the duration bar on it." },
    position = { "Duration bar position", "Places the duration bar at the top or bottom edge of the aura slot." },
    fill = { "Duration bar fill mode", "Remaining shrinks as the aura expires. Elapsed grows until the aura expires." },
}
local function DurationBarLabel() return Retail() and "Show Timer on Icon" or "Show Duration Bar" end

-- key, label (or a function), default, apply reason. lane: the one lane with the row. refresh: rebuilds the page after a
-- write. on: a BAR_RULES name. tip: the page's help tooltip.
local STYLE_SWITCHES = {
    { "showTooltip", "Show Tooltip", true, "AURAS3_TOOLTIP", tip = AuraTooltipTip },
    { "showCooldownText", "Show Cooldown Text", true, "AURAS3_SHOW_COOLDOWN_TEXT" },
    { "showCooldownSwipe", "Show Cooldown Swipe", true, "AURAS3_SHOW_COOLDOWN_SWIPE" },
    { "showStealable", "Mark Stealable Buffs", false, "AURAS3_STEALABLE_MARKER", lane = "buff", refresh = true, tip = StealableTip },
    { "showStackCount", "Show Stack Count", true, "AURAS3_SHOW_STACKS" },
    { "showDurationBar", DurationBarLabel, false, "AURAS3_DURATION_BAR", on = "timer" },
}
-- key, label, range, default, the saved range (read and write), apply reason.
local STYLE_SLIDERS = {
    { "iconZoom", "Icon zoom (%)", 100, 200, 100, 100, 200, "AURAS3_ICON_ZOOM" },
    { "stylePadding", "Space around icons", 0, 16, 0, 0, 16, "AURAS3_LANE_PADDING" },
    { "stackTextSize", "Stack text size", 6, 40, 14, 6, 40, "AURAS3_STACK_SIZE" },
    { "stackTextOffsetX", "Stack X", -40, 40, -1, -2000, 2000, "AURAS3_STACK_X" },
    { "stackTextOffsetY", "Stack Y", -40, 40, 1, -2000, 2000, "AURAS3_STACK_Y" },
    { "cooldownTextSize", "Cooldown text size", 6, 40, 14, 6, 40, "AURAS3_COOLDOWN_SIZE" },
    { "cooldownTextOffsetX", "Cooldown X", -40, 40, 0, -2000, 2000, "AURAS3_COOLDOWN_X" },
    { "cooldownTextOffsetY", "Cooldown Y", -40, 40, 0, -2000, 2000, "AURAS3_COOLDOWN_Y" },
    { "cooldownDecimalSeconds", "Show decimals below (seconds)", 0, 30, 3, 0, 30, "AURAS3_COOLDOWN_FORMAT", tip = COOLDOWN_FORMAT_TIP },
    { "durationBarHeight", "Height", 1, 16, 2, 1, 16, "AURAS3_DURATION_BAR_HEIGHT", on = "bar" },
}
local function StealableRead(unit, _, lane)
    local model = Model()
    return type(model.ReadLaneStyleString) == "function" and model.ReadLaneStyleString(unit, lane, "stealableStyle", "BORDER_ICON") or "BORDER_ICON"
end
local function StealableWrite(unit, _, lane, value)
    local model = Model()
    if type(model.WriteLaneStyleString) == "function" then model.WriteLaneStyleString(unit, lane, "stealableStyle", value or "BORDER_ICON") end
end
local function BorderModeValues()
    local model = Model()
    return type(model.DebuffTypeBorderModeValues) == "function" and model.DebuffTypeBorderModeValues() or Parts().DEBUFF_TYPE_BORDER_MODE_VALUES
end
local STEALABLE_STYLE_VALUES = M.ValueTextPairs "BORDER=Border|BORDER_ICON=Border + Icon|ICON=Icon"
-- The apply reason (it names the control id), label, values; read/write, or the page's ReadScope<scope>/WriteScope<scope> pair.
-- lane, classic (not on Retail, where the Aura Bar Layout tool replaces it), on and tip as for the switches.
local STYLE_DROPDOWNS = {
    { "AURAS3_STEALABLE_MARKER_STYLE", "Stealable marker style", lane = "buff", values = function() return STEALABLE_STYLE_VALUES end,
        read = StealableRead, write = StealableWrite, on = "stealable" },
    { "AURAS3_DEBUFF_TYPE_BORDER_MODE", "Dispel-type Border", lane = "debuff", values = BorderModeValues, scope = "DebuffBorderMode" },
    { "AURAS3_COOLDOWN_ANCHOR", "Cooldown anchor", values = AnchorValues, scope = "CooldownAnchor" },
    { "AURAS3_COOLDOWN_SWIPE_DIRECTION", "Swipe direction", scope = "SwipeDirection",
        values = function() return Parts().COOLDOWN_SWIPE_DIRECTION_VALUES end,
        tip = { "Cooldown swipe direction", "Reverses only the swipe overlay. Icon size and position stay unchanged." } },
    { "AURAS3_DURATION_BAR_DISPLAY", "Display", classic = true, scope = "DurationBarDisplay", tip = DURATION_BAR_TIPS.display,
        values = function() return Parts().DURATION_BAR_DISPLAY_VALUES end },
    { "AURAS3_DURATION_BAR_POSITION", "Position", on = "bar", scope = "DurationBarPosition", tip = DURATION_BAR_TIPS.position,
        values = function() return Parts().DURATION_BAR_POSITION_VALUES end },
    { "AURAS3_DURATION_BAR_DIRECTION", "Fill mode", on = "fill", scope = "DurationBarDirection", tip = DURATION_BAR_TIPS.fill,
        values = function() return Parts().DURATION_BAR_DIRECTION_VALUES end },
}

-- The registration of one lane's Style rows: Style(token, build) with build(unit, ctx, S, Repaint, P) returning the row,
-- whose enabled rule takes (unit, S).
local function StyleHelpers(lane)
    local view = "\031" .. lane .. "_style"
    local function Path(token) return "style.lane." .. Token(lane) .. "." .. token end
    local function Style(token, build)
        Aura("auras.style.lane." .. lane .. "." .. token .. view, function(_, ctx, unit)
            local P = Parts()
            local S = P.UnitStyleScope(unit, lane)
            local r = build(unit, ctx, S, function() RepaintPreview(ctx, STYLE_REPAINT) end, P)
            local rule = r.enabled
            if rule then r.enabled = function() return rule(unit, S) end end
            return r
        end)
    end
    -- A row's enable rule: a BAR_RULES name (Retail only; the others always enable it) or a function of (unit, S).
    local function Rule(on)
        if on == "stealable" then return function(_, S) return S.ReadScopeBool("showStealable", false) end end
        if type(on) ~= "string" then return on end
        local test = BAR_RULES[on]
        return function(unit, S)
            if not Retail() then return true end
            return test(S.ReadScopeBool("showDurationBar", false), Model().ReadLaneAuraBars(unit, lane))
        end
    end
    local function RuleReason(on, unit, S)
        local W = M.Widgets
        if on == "stealable" then
            return W.TurnOnReason("Mark Stealable Buffs", function() return S.ReadScopeBool("showStealable", false) end)
        elseif on == "timer" then
            return W.TurnOffReason("Show as Bars", function() return not Retail() or not Model().ReadLaneAuraBars(unit, lane) end)
        elseif on == "bar" then
            return W.ReasonChain(
                W.TurnOffReason("Show as Bars", function() return not Retail() or not Model().ReadLaneAuraBars(unit, lane) end),
                W.TurnOnReason(DurationBarLabel(), function() return not Retail() or S.ReadScopeBool("showDurationBar", false) end))
        elseif on == "fill" then
            return W.TurnOnReason(DurationBarLabel(), function()
                return not Retail() or S.ReadScopeBool("showDurationBar", false) or Model().ReadLaneAuraBars(unit, lane)
            end)
        end
    end
    return Style, Path, Rule, RuleReason
end

local function StyleRows(lane)
    local Style, Path, Rule, RuleReason = StyleHelpers(lane)
    for _, def in ipairs(STYLE_SWITCHES) do
        local key, label, default, reason = def[1], def[2], def[3], def[4]
        if not def.lane or def.lane == lane then
            Style(Token(key), function(unit, ctx, S, Repaint, P)
                return { kind = "toggle", label = type(label) == "function" and label() or label, enabled = Rule(def.on),
                    disabledReason = RuleReason(def.on, unit, S), tip = def.tip,
                    get = function() return S.ReadScopeBool(key, default) end,
                    set = function(value)
                        S.WriteScopeBool(key, value)
                        M.AuraControls.ApplyUnit(ctx, unit, reason, def.refresh == true)
                        P.ApplyService.Flush()
                        Repaint()
                    end,
                    meta = Meta(ctx, Path(Token(key))) }
            end)
        end
    end
    for _, def in ipairs(STYLE_SLIDERS) do
        local key, label, low, high, default, readLow, readHigh, reason = def[1], def[2], def[3], def[4], def[5], def[6], def[7], def[8]
        Style(Token(key), function(unit, ctx, S, Repaint)
            return { kind = "slider", label = label, min = low, max = high, step = 1, enabled = Rule(def.on),
                disabledReason = RuleReason(def.on, unit, S), tip = def.tip,
                get = function() return S.ReadScopeNumber(key, default, readLow, readHigh) end,
                set = function(value)
                    S.WriteScopeNumber(key, value, readLow, readHigh)
                    M.AuraControls.ApplyUnit(ctx, unit, reason)
                    Repaint()
                end,
                meta = Meta(ctx, Path(Token(key))) }
        end)
    end
    for _, def in ipairs(STYLE_DROPDOWNS) do
        local reason, label = def[1], def[2]
        if (not def.lane or def.lane == lane) and not (def.classic and Retail()) then
            local readName, writeName = "ReadScope" .. (def.scope or ""), "WriteScope" .. (def.scope or "")
            Style(Token(reason), function(unit, ctx, S, Repaint, P)
                return { kind = "dropdown", label = label, values = def.values(), enabled = Rule(def.on),
                    disabledReason = RuleReason(def.on, unit, S), tip = def.tip,
                    get = function()
                        if def.read then return def.read(unit, S, lane) end
                        return S[readName]()
                    end,
                    set = function(value)
                        if def.write then def.write(unit, S, lane, value) else S[writeName](value) end
                        M.AuraControls.ApplyUnit(ctx, unit, reason)
                        P.ApplyService.Flush()
                        Repaint()
                    end,
                    meta = Meta(ctx, Path(Token(reason))) }
            end)
        end
    end
    Style("stack-anchor", function(unit, ctx, _, Repaint)
        local model = Model()
        return { kind = "dropdown", label = "Anchor", values = model.StackAnchorValues(),
            get = function()
                if type(model.ReadLaneStackAnchor) == "function" then return model.ReadLaneStackAnchor(unit, lane) end
                return model.ReadStackAnchor(unit)
            end,
            set = function(value)
                if type(model.WriteLaneStackAnchor) == "function" then model.WriteLaneStackAnchor(unit, lane, value)
                else model.WriteStackAnchor(unit, value) end
                M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_STACK_ANCHOR")
                Repaint()
            end,
            meta = Meta(ctx, Path("stack-anchor")) }
    end)
end

-- Style > Full-frame effect (the Classic backends draw none).
local EFFECT_COLOR = { 0.69, 0.50, 0.88, 0.80 }
-- saved field and control id suffix, label, range, step, fallback, apply reason.
local EFFECT_SLIDERS = {
    { "Alpha", "Opacity", 5, 100, 5, 0.80, "AURAS3_LANE_FRAME_EFFECT_ALPHA" },
    { "Layer", "Effect layer (0-30)", 0, 30, 1, 0, "AURAS3_LANE_FRAME_EFFECT_LAYER" },
    { "Thickness", "Thickness", 1, 16, 1, 2, "AURAS3_LANE_FRAME_EFFECT_THICKNESS" },
    { "Priority", "Priority", 1, 10, 1, 5, "AURAS3_LANE_FRAME_EFFECT_PRIORITY" },
}
local function FrameEffectRows(lane)
    local Style, Path = StyleHelpers(lane)
    local function Effect(token, suffix, build)
        Style("full-frame." .. token, function(unit, ctx, _, Repaint)
            local function Read(name, fallback) return Model().ReadValue(unit, lane .. "FrameEffect" .. name, fallback) end
            local function Write(name, value, reason)
                Model().WriteValue(unit, lane .. "FrameEffect" .. name, value)
                M.AuraControls.ApplyUnit(ctx, unit, reason)
                Repaint()
            end
            local r = build(Read, Write)
            r.meta = Meta(ctx, Path("full-frame." .. token), nil, Parts().LaneFrameEffectSearchRouteMetadata(unit, lane, suffix))
            return r
        end)
    end
    Effect("type", "type", function(Read, Write)
        return { kind = "dropdown", label = "Effect", values = Parts().CUSTOM_FRAME_EFFECTS,
            get = function() return tostring(Read("Type", "none")) end,
            set = function(value) Write("Type", value or "none", "AURAS3_LANE_FRAME_EFFECT") end }
    end)
    Effect("color", "color", function(Read, Write)
        return { kind = "color", label = "Color",
            get = function()
                local c = Read("Color", EFFECT_COLOR)
                return c[1] or 0.69, c[2] or 0.50, c[3] or 0.88
            end,
            set = function(r, g, b)
                local c = Read("Color", EFFECT_COLOR)
                Write("Color", { r, g, b, c[4] or 0.80 }, "AURAS3_LANE_FRAME_EFFECT_COLOR")
            end }
    end)
    for _, def in ipairs(EFFECT_SLIDERS) do
        local suffix, label, low, high, step, fallback, reason = def[1], def[2], def[3], def[4], def[5], def[6], def[7]
        Effect(Token(suffix), suffix, function(Read, Write)
            return { kind = "slider", label = label, min = low, max = high, step = step,
                get = function()
                    if suffix == "Alpha" then
                        local c = Read("Color", EFFECT_COLOR)
                        return math.floor(((tonumber(c[4]) or fallback) * 100) + 0.5)
                    end
                    return tonumber(Read(suffix, fallback)) or fallback
                end,
                set = function(value)
                    if suffix == "Alpha" then
                        local c = Read("Color", EFFECT_COLOR)
                        Write("Color", { c[1] or 0.69, c[2] or 0.50, c[3] or 0.88, (tonumber(value) or 80) / 100 }, reason)
                    else
                        Write(suffix, tonumber(value) or fallback, reason)
                    end
                end }
        end)
    end
end

for _, lane in ipairs(LANES) do
    LayoutRows(lane)
    OrderingRows(lane)
    FilterRows(lane)
    StyleRows(lane)
    FrameEffectRows(lane)
end
-- What the custom container rows (Specs/MSUF_Menu2_Specs_AurasCustom.lua) share with the lanes: the declaration and the lane
-- kit their rows use.
Specs.AuraRows = { PerRowGate = PerRowGate, Aura = Aura, LANES = LANES, AuraTooltipTip = AuraTooltipTip, COOLDOWN_FORMAT_TIP = COOLDOWN_FORMAT_TIP,
    MaxDurationFormat = MaxDurationFormat, MAX_DURATION_TIP = MAX_DURATION_TIP }

-- The pet's HoT switches sit in the Buffs part (7.0: Pages/MSUF_Menu2_UnitSections.lua, BuildPetHoTs).
for _, def in ipairs({ { "hots", "petHoTsEnabled", "Show HoTs" }, { "hots_only_mine", "petHoTsOnlyMine", "Only mine" } }) do
    local path, key, label = "pet_frames." .. def[1], def[2], def[3]
    Specs.AddRow("unit." .. path, function(env)
        return { kind = "toggle", row = { "toggle", key, false, { label }, meta = M.UnitPage.SettingMeta(env.ctx, path, env.unit, key),
            scope = env.unit, reason = "AURAS3_PET_HOTS", unit = env.unit, domain = "auras" } }
    end)
end
