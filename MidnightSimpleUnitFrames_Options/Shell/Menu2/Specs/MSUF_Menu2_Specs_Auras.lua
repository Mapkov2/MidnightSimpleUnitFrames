local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- Spec family: Aura containers, aura style rows, dispel and defensive lanes.
-- The unit editor's Buffs, Debuffs, Custom container 1-3, Defensive Buffs and Dots on target parts. Every row
-- here is the Schema row the 7.0 aura workspace builds (Pages/MSUF_Menu2_Auras*.lua, Pages/MSUF_Menu2_Auras_CustomWorkspace*.lua):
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
local Flagged = Specs.Flagged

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
    local decl = { kind = kind, values = r.values, colorLabel = r.colorLabel, enabled = r.enabled, alwaysOn = r.alwaysOn, dependents = r.dependents,
        onOptionSelected = r.onOptionSelected, beforeBind = r.beforeBind,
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
        M.NavPath("opt_misc", "Unitframe tooltips")) }
end
-- The Classic aura backends mark stealable buffs from their own scan, so the native AuraButton note is not true there.
local function StealableTip()
    if Reduced() then return nil end
    return { "Native stealable marker", "Uses Blizzard's 12.1 AuraButton stealable filter. It adds no MSUF aura scan, ticker, or OnUpdate." }
end
local COOLDOWN_FORMAT_TIP = { "Cooldown text format",
    "Remaining time below this value uses one decimal place. Timers show unitless seconds below 1 minute and "
        .. "localized minutes above it. Set 0 for whole seconds only." }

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
    local function Number(suffix, label, id, path, low, high, default, Read, Write, reason, enabled)
        Cell(suffix, function(unit, ctx)
            return { kind = "slider", label = label, id = id, path = Token(path), min = low, max = high, step = 1,
                default = type(default) == "function" and default() or default,
                get = function() return Read(unit) end,
                set = function(v)
                    Write(unit, v)
                    M.AuraControls.ApplyUnit(ctx, unit, reason)
                end,
                enabled = enabled and enabled(unit) }
        end)
    end
    local function Settings() return M.AuraSettings end
    Number("max-icons", "Max", "max", "max-icons", 0, 80, function() return Settings().LaneDefaultMax(lane) end,
        function(unit) return Model().ReadNumber(unit, Settings().LaneMaxKey(lane), Settings().LaneDefaultMax(lane), 0, 80) end,
        function(unit, v) Model().WriteNumber(unit, Settings().LaneMaxKey(lane), v, 0, 80) end, "AURAS3_UNIT_MAX")
    Number("icon-size", "Size", "size", "icon-size", 10, 80, 26,
        function(unit) return Model().ReadNumber(unit, Settings().LaneSizeKey(lane), 26, 1, 128) end,
        function(unit, v) Model().WriteNumber(unit, Settings().LaneSizeKey(lane), v, 1, 128) end, "AURAS3_UNIT_SIZE")
    Number("icon-height", "Icon height (percent)", "heightPercent", "icon-height", 25, 200, 100,
        function(unit) return Model().ReadLaneStyleNumber(unit, lane, "iconHeightPercent", 100, 25, 200) end,
        function(unit, v) Model().WriteLaneStyleNumber(unit, lane, "iconHeightPercent", v, 25, 200) end, "AURAS3_UNIT_HEIGHT")
    Number("per-row", "Per row", "perRow", "per-row", 1, 40, nil,
        function(unit) return Model().ReadLanePerRow(unit, lane) end,
        function(unit, v) Model().WriteLanePerRow(unit, lane, v) end, "AURAS3_UNIT_PER_ROW",
        function(unit)
            return function()
                if not Shown(unit) then return false end
                local model = Model()
                local growth = type(model.ReadLaneGrowthPair) == "function" and model.ReadLaneGrowthPair(unit, lane)
                    or model.ReadLaneGrowth(unit, lane)
                growth = tostring(growth or ""):upper()
                local asBars = Retail() and model.ReadLaneAuraBars(unit, lane)
                return not asBars and growth ~= "UP" and growth ~= "DOWN"
            end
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
        return { kind = "dropdown", label = "Sort By", values = S.AuraSortMethodValues(lane),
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
    buff = { "onlyMine", "onlyImportant", "raid", "raidInCombat", "includeNameplateOnly", "includeDispellable", "dispellableAny",
        "externalDefensive", "bigDefensive", "cancelable", "notCancelable" },
    debuff = { "onlyMine", "onlyImportant", "raid", "raidInCombat", "includeNameplateOnly", "includeDispellable", "dispellableAny",
        "crowdControl", "nonPlayer" },
}

-- Lane > Filters (7.0: BuildCompactUnitAuraFilters, BuildClassicUnitAuraFilters).
local function FilterRows(lane)
    local view = "\031" .. lane .. "_filters"
    local function Path(token) return "unit-workspace.lane." .. Token(lane) .. ".filters." .. token end
    local function Filter(token, build)
        Aura("auras.unit-workspace.lane." .. lane .. ".filters." .. token .. view, function(_, ctx, unit)
            local r = build(ctx, unit, Model())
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
                    if value == true and model.LaneFiltersEnabled(unit, lane) ~= true then model.SetLaneFiltersEnabled(unit, lane, true) end
                    if value == true and lane == "debuff" then model.WriteFilter(unit, lane, "nonPlayer", false) end
                    model.WriteFilter(unit, lane, "onlyMine", value == true)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_" .. lane .. "_onlyMine", true)
                end,
                meta = Meta(ctx, Path("only-mine"), nil, "auras3." .. unit .. "." .. lane .. ".filter.onlyMine"),
                tip = { "Only mine", lane == "debuff" and "Only Debuffs applied by the player." or "Only auras applied by the player." } }
        end,
        ["non-player"] = function(ctx, unit, model)
            return { kind = "toggle", label = "Non-Player Auras",
                get = function() return model.LaneFiltersEnabled(unit, lane) and model.ReadFilter(unit, lane, "nonPlayer", false) == true end,
                set = function(value)
                    if value == true then
                        model.SetLaneFiltersEnabled(unit, lane, true)
                        model.WriteFilter(unit, lane, "onlyMine", false)
                    end
                    model.WriteFilter(unit, lane, "nonPlayer", value == true)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_" .. lane .. "_nonPlayer", true)
                end,
                meta = Meta(ctx, "unit-workspace.lane.debuff.filters.non-player", nil, "auras3." .. unit .. ".debuff.filter.nonPlayer") }
        end,
    }
    -- A native switch (label, saved key, tip, the keys an enabled one clears), written like the page's BuildCompactUnitAuraFilters.
    local function Native(key)
        return function(ctx, unit, model)
            local specs, spec = Parts().UNIT_AURA_FILTER_SPECS[lane], nil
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
                    -- Blizzard joins native filter tokens as an intersection: classification choices act as one selector.
                    if value == true and not modifier then
                        for j = 1, #specs do
                            local other = specs[j][2]
                            if other ~= key and other ~= "onlyMine" and other ~= "includeNameplateOnly" then
                                model.WriteFilter(unit, lane, other, false)
                            end
                        end
                    end
                    if value == true and type(spec[4]) == "table" then
                        for j = 1, #spec[4] do model.WriteFilter(unit, lane, spec[4][j], false) end
                    end
                    -- Older profiles stored the RAID token in a second Exclusive dropdown; fold it into the Raid switch.
                    if key == "raid" or (value == true and not modifier) then model.WriteFilter(unit, lane, "exclusive", "none") end
                    model.WriteFilter(unit, lane, key, value)
                    M.AuraControls.ApplyUnit(ctx, unit, "AURAS3_FILTER_" .. lane .. "_" .. key, true)
                    if not modifier or spec[4] then M.AuraControls.QueueAurasPageRefresh(ctx, "auras-filter-conflict") end
                end,
                meta = Meta(ctx, Path(Token(key)), nil, route), tip = { spec[1], spec[3] },
                enabled = function() return model.LaneFiltersEnabled(unit, lane) end }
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
    { "iconZoom", "Icon Zoom (%)", 100, 200, 100, 100, 200, "AURAS3_ICON_ZOOM" },
    { "stylePadding", "Lane Padding", 0, 16, 0, 0, 16, "AURAS3_LANE_PADDING" },
    { "stackTextSize", "Text Size", 6, 40, 14, 6, 40, "AURAS3_STACK_SIZE" },
    { "stackTextOffsetX", "X", -40, 40, -1, -2000, 2000, "AURAS3_STACK_X" },
    { "stackTextOffsetY", "Y", -40, 40, 1, -2000, 2000, "AURAS3_STACK_Y" },
    { "cooldownTextSize", "Text Size", 6, 40, 14, 6, 40, "AURAS3_COOLDOWN_SIZE" },
    { "cooldownTextOffsetX", "X", -40, 40, 0, -2000, 2000, "AURAS3_COOLDOWN_X" },
    { "cooldownTextOffsetY", "Y", -40, 40, 0, -2000, 2000, "AURAS3_COOLDOWN_Y" },
    { "cooldownDecimalSeconds", "Decimals below sec", 0, 30, 3, 0, 30, "AURAS3_COOLDOWN_FORMAT", tip = COOLDOWN_FORMAT_TIP },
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
-- The apply reason (it names the control id), label, values; read/write, or the page's ReadScope<scope>/WriteScope<scope> pair.
-- lane, classic (not on Retail, where the Aura Bar Layout tool replaces it), on and tip as for the switches.
local STYLE_DROPDOWNS = {
    { "AURAS3_STEALABLE_MARKER_STYLE", "Stealable Marker Style", lane = "buff", values = function() return M.AURA_STEALABLE_STYLE_VALUES end,
        read = StealableRead, write = StealableWrite, on = function(_, S) return S.ReadScopeBool("showStealable", false) end },
    { "AURAS3_DEBUFF_TYPE_BORDER_MODE", "Dispel-type Border", lane = "debuff", values = BorderModeValues, scope = "DebuffBorderMode" },
    { "AURAS3_COOLDOWN_ANCHOR", "Anchor", values = AnchorValues, scope = "CooldownAnchor" },
    { "AURAS3_COOLDOWN_SWIPE_DIRECTION", "Swipe Direction", scope = "SwipeDirection",
        values = function() return Parts().COOLDOWN_SWIPE_DIRECTION_VALUES end,
        tip = { "Cooldown swipe direction", "Reverses only the swipe overlay. Icon size and position stay unchanged." } },
    { "AURAS3_DURATION_BAR_DISPLAY", "Display", classic = true, scope = "DurationBarDisplay", tip = DURATION_BAR_TIPS.display,
        values = function() return Parts().DURATION_BAR_DISPLAY_VALUES end },
    { "AURAS3_DURATION_BAR_POSITION", "Position", on = "bar", scope = "DurationBarPosition", tip = DURATION_BAR_TIPS.position,
        values = function() return Parts().DURATION_BAR_POSITION_VALUES end },
    { "AURAS3_DURATION_BAR_DIRECTION", "Fill Mode", on = "fill", scope = "DurationBarDirection", tip = DURATION_BAR_TIPS.fill,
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
        if type(on) ~= "string" then return on end
        local test = BAR_RULES[on]
        return function(unit, S)
            if not Retail() then return true end
            return test(S.ReadScopeBool("showDurationBar", false), Model().ReadLaneAuraBars(unit, lane))
        end
    end
    return Style, Path, Rule
end

local function StyleRows(lane)
    local Style, Path, Rule = StyleHelpers(lane)
    for _, def in ipairs(STYLE_SWITCHES) do
        local key, label, default, reason = def[1], def[2], def[3], def[4]
        if not def.lane or def.lane == lane then
            Style(Token(key), function(unit, ctx, S, Repaint, P)
                return { kind = "toggle", label = type(label) == "function" and label() or label, enabled = Rule(def.on), tip = def.tip,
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
            return { kind = "slider", label = label, min = low, max = high, step = 1, enabled = Rule(def.on), tip = def.tip,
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
                return { kind = "dropdown", label = label, values = def.values(), enabled = Rule(def.on), tip = def.tip,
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
    { "Layer", "Layer (0-30)", 0, 30, 1, 0, "AURAS3_LANE_FRAME_EFFECT_LAYER" },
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

-- Custom containers: Custom 1-3 and, as container 4, Defensive Buffs (player) and Dots on target (7.0:
-- Pages/MSUF_Menu2_Auras_CustomWorkspace*.lua). One control id serves every container of a unit; the part's view
-- names the container (custom<N>_<tool>). The record is the container's item, read through the aura view's lazy proxy
-- (M.UnitEditorAuraRows.Item); a write names the container in its write contract, as the page's rows do.
local function CP() return M.CustomAuraWorkspaceParts end
local CUSTOMS, PRESET, ALL = { 1, 2, 3 }, { 4 }, { 1, 2, 3, 4 }
local function Reminding(item) return not MSUF.Client.IsClassic and item.placed.reminderEnabled == true end
-- build(ctx, unit, item, C, Apply, index) returns the row; Apply is the container's apply (7.0: C.Apply).
local function Custom(tool, suffix, indices, build)
    for _, index in ipairs(indices) do
        Aura("auras.custom-container." .. suffix .. "\031custom" .. index .. "_" .. tool, function(_, ctx, unit)
            local function Apply(reason, rebuild)
                M.AuraControls.ApplyUnit(ctx, unit, reason or "AURAS3_CUSTOM_CONTAINER", rebuild == true)
                if type(ctx._auraAppearancePreviewRefresh) == "function" then ctx._auraAppearancePreviewRefresh() end
            end
            return build(ctx, unit, M.UnitEditorAuraRows.Item(unit, index), { unit = unit, index = index }, Apply, index)
        end)
    end
end
-- The set of a row that names its container: { write = contract } (Schema.ResolvePath keys the path by container).
local function Contract(C, item, write)
    write.container, write.source = C, function() return item end
    return { write = write }
end
-- A strict boolean write of a container switch: it requests the apply `reason` (and a rebuild when asked).
local function Strict(C, item, Apply, reason, rebuild)
    local write = { strictBoolean = true, after = function() Apply(reason, rebuild) end }
    --[[schema setter: J5.CustomSetup.5, J5.CustomStyle.3, J5.CustomStyle.4, J5.CustomStyle.27, J5.CustomStyle.DurationEnabled]]
    return Contract(C, item, write)
end
local function CMeta(ctx, suffix, ...) return Meta(ctx, "custom-container." .. suffix, ...) end

-- Setup
Custom("setup", "setup.enabled", CUSTOMS, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Enabled", get = function() return item.enabled == true end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_CONTAINER_ENABLE"),
        meta = CMeta(ctx, "setup.enabled") }
end)
Custom("setup", "setup.name", CUSTOMS, function(ctx, _, item, C, Apply, index)
    -- The model stores the factory name in English; it is shown translated, and the shown text coming back keeps the saved name.
    local factory, shown = "Custom " .. index, M.Format("Custom %d", index)
    local write = { convert = function(value) return (value == "" or value == shown) and factory or value end,
        after = function() Apply("AURAS3_CUSTOM_CONTAINER_NAME") end } --[[schema setter: J5.CustomSetup.6]]
    return { kind = "textinput", label = "Container name", commitOnBlur = false,
        get = function()
            local name = item.name or factory
            return name == factory and shown or name
        end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "setup.name") }
end)
Custom("setup", "setup.aura-type", CUSTOMS, function(ctx, _, item, _, Apply)
    return { kind = "dropdown", label = "Aura type", values = CP().CUSTOM_AURA_TYPES, dependents = true,
        get = function() return item.auraType == "DEBUFF" and "DEBUFF" or "BUFF" end,
        set = function(value)
            local nextType = value == "DEBUFF" and "DEBUFF" or "BUFF"
            local prevType = item.auraType == "DEBUFF" and "DEBUFF" or "BUFF"
            -- A duration ceiling configured for one aura type must not survive the switch (it compiles for every lane).
            if nextType ~= prevType and type(item.filters) == "table" then item.filters.maxDuration = nil end
            item.auraType = nextType
            Apply("AURAS3_CUSTOM_CONTAINER_TYPE", true)
            CP().Rebuild(ctx)
        end,
        meta = CMeta(ctx, "setup.aura-type") }
end)
Custom("setup", "reminder.enabled", CUSTOMS, function(ctx, _, item, C, Apply)
    local write = { accept = function() return CP().REMINDERS_AVAILABLE end, convert = function(value) return value == "reminder" end,
        after = function()
            Apply("AURAS3_CUSTOM_REMINDER", true)
            CP().Repaint(ctx)
        end } --[[schema setter: J5.CustomSetup.Display]]
    return { kind = "dropdown", label = "Display", values = CP().CUSTOM_DISPLAY_MODES, enabled = function() return CP().REMINDERS_AVAILABLE end,
        get = function() return item.placed.reminderEnabled == true and "reminder" or "active" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "reminder.enabled") }
end)
-- Buff Reminder: how the fixed slots look and what a click does (they follow the Display dropdown above).
Custom("setup", "reminder.opacity", CUSTOMS, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return math.max(0.1, math.min(1, (tonumber(value) or 45) / 100)) end,
        after = function() Apply("AURAS3_CUSTOM_REMINDER_ALPHA", true) end } --[[schema setter: J5.CustomSetup.4]]
    return { kind = "slider", label = "Placeholder opacity", min = 10, max = 100, step = 5,
        enabled = function() return Reminding(item) end,
        get = function() return math.floor(((tonumber(item.placed.reminderAlpha) or 0.45) * 100) + 0.5) end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "reminder.opacity"),
        tip = { "Placeholder opacity", "How strongly a missing aura's placeholder is drawn. Lower values keep the frame calm; the running aura always " ..
                "covers it completely either way." } }
end)
-- A switch of the placed record; "on" ones read as enabled until turned off.
local function PlacedSwitch(suffix, label, key, defaultOn, reason, tip)
    Custom("setup", suffix, CUSTOMS, function(ctx, _, item, C, Apply)
        local write = { strictBoolean = true, after = function() Apply(reason, true) end } --[[schema setter: J5.CustomSetup.3]]
        return { kind = "toggle", label = label, enabled = function() return Reminding(item) end, tip = tip,
            get = function() return Flagged(item.placed, key, defaultOn) end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, suffix) }
    end)
end
PlacedSwitch("reminder.desaturate", "Grey out placeholders", "reminderDesaturate", true, "AURAS3_CUSTOM_REMINDER_DESATURATE",
    { "Grey out placeholders", "Draws the placeholder without colour so a missing aura reads at a glance. Turn this off to keep the spell's own colours " ..
            "and separate the two states by opacity or tint alone." })
Custom("setup", "reminder.color", CUSTOMS, function(ctx, _, item, _, Apply)
    return { kind = "color", label = "Placeholder tint",
        get = function()
            local c = type(item.placed.reminderColor) == "table" and item.placed.reminderColor or nil
            return c and c[1] or 1, c and c[2] or 1, c and c[3] or 1
        end,
        set = function(r, g, b)
            item.placed.reminderColor = { r, g, b }
            Apply("AURAS3_CUSTOM_REMINDER_COLOR", true)
        end,
        meta = CMeta(ctx, "reminder.color") }
end)
PlacedSwitch("reminder.click-cast", "Click the icon to cast the spell", "reminderClickCast", true, "AURAS3_CUSTOM_REMINDER_CLICK_CAST",
    { "Click the icon to cast the spell", "Turns every reminder slot into a cast button: clicking it casts that slot's spell at this frame's unit, " ..
            "whether the aura is missing or already running, so re-applying a poison or flask works. The binding is written once outside combat and " ..
            "never changes afterwards, so this costs no timer, no event and no aura read. Only spells work; food, flasks and other items cannot be " ..
            "triggered this way." })
PlacedSwitch("reminder.only-castable", "Only show what I can apply myself", "reminderOnlyCastable", false, "AURAS3_CUSTOM_REMINDER_SELF_ONLY",
    { "Only show what I can apply myself", "Hides every whitelisted spell this character cannot cast, without leaving a gap. One whitelist can then " ..
            "serve all your characters: the Mage keeps Arcane Intellect, the Rogue keeps the poisons. Nothing reports which class owns a Spell ID, so " ..
            "a flask buff looks exactly like a foreign class ability here - protect those with a bound item, or with Always show on the row in the " ..
            "Whitelist. MSUF re-checks this only when your spellbook or talents actually change, never during combat." })

-- Defensive Buffs and Dots on target share one Setup layout (7.0: PORTRAIT_SETUP, BuildPortraitContainerSetup).
for _, def in ipairs({ { "defensives", "player-defensives", "auto-blacklist" }, { "dots", "target-dots", "auto-blacklist-debuffs" } }) do
    local kind, prefix = def[1], def[2]
    for _, role in ipairs({ "enabled", "portrait-icon", "portrait-max-icons", "portrait-cooldown-text", "portrait-position-when-disabled", def[3] }) do
        Custom("setup", prefix .. "." .. role, PRESET, function(ctx, _, item, C, Apply)
            local path, row = "custom-container." .. prefix .. "." .. role, nil
            for _, candidate in ipairs(CP().PORTRAIT_SETUP[kind]) do if candidate[6] == path then row = candidate end end
            local key, reason, defaultOn = row[2], row[5], row[9] == true
            local r = { label = row[1], meta = Meta(ctx, path), tip = { row[7], row[8] } }
            if key == "portraitMaxIcons" then
                r.kind, r.min, r.max, r.step = "slider", 1, 8, 1
                r.get = function() return tonumber(item.portraitMaxIcons) or 1 end
                local write = { convert = function(value) return math.max(1, math.min(8, math.floor((tonumber(value) or 1) + 0.5))) end,
                    after = function() Apply(reason, true) end } --[[schema setter: J5.CustomSetup.1]]
                r.set = Contract(C, item, write)
            else
                r.kind = "toggle"
                r.get = function() return Flagged(item, key, defaultOn) end
                local write = { strictBoolean = true, after = function() Apply(reason, true) end } --[[schema setter: J5.CustomSetup.2]]
                r.set = Contract(C, item, write)
            end
            return r
        end)
    end
end

-- The Setup Reset button (7.0: CustomWorkspace.ResetButton): the container's factory record back, as one undo step. The page's
-- frame gate greys controls only, and this plain button stays enabled while the unit frame is off.
local RESET_REASONS = { player = "AURAS3_PLAYER_DEFENSIVES_RESET", default = "AURAS3_TARGET_DOTS_RESET" }
for _, index in ipairs(ALL) do
    Custom("setup", "custom" .. index .. ".setup.reset", { index }, function(ctx, unit, _, _, Apply)
        local reason = index < 4 and "AURAS3_CUSTOM_CONTAINER_RESET" or RESET_REASONS[unit] or RESET_REASONS.default
        return { kind = "button", label = "Reset", history = true, alwaysOn = true,
            meta = Meta(ctx, "custom-container.custom" .. index .. ".setup.reset", "action",
                { actionKey = "reset_aura_custom_container", actionFixedArgs = { scope = unit, index = index } }),
            action = function()
                Model().ResetCustomContainer(unit, index)
                Apply(reason, true)
                CP().Rebuild(ctx)
            end }
    end)
end

-- Filters
Custom("filters", "filters.hide-permanent", ALL, function(ctx, _, item, C, Apply, index)
    return { kind = "toggle", label = "Hide permanent", get = function() return item.filters.hidePermanent == true end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_HIDE_PERMANENT", true),
        meta = CMeta(ctx, "filters.hide-permanent"),
        tip = { "Hide permanent auras", index == 4 and "Always excludes auras without a duration."
            or "Always excludes auras without a duration. It remains active when token filters are disabled." } }
end)
Custom("filters", "filters.max-duration", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return M.AuraSettings.Round(math.min(180, math.max(0, tonumber(value) or 0))) end,
        after = function() Apply("AURAS3_CUSTOM_MAX_DURATION", true) end } --[[schema setter: J5.CustomStyle.1]]
    return { kind = "slider", label = "Maximum duration", min = 0, max = 180, step = 1, beforeBind = MaxDurationFormat, tip = MAX_DURATION_TIP,
        get = function() return math.min(180, math.max(0, tonumber(item.filters.maxDuration) or 0)) end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "filters.max-duration", nil, {}) }
end)
Custom("filters", "filters.enabled", CUSTOMS, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Enable filters", get = function() return item.filters.enabled ~= false end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_FILTER_ENABLE", true),
        meta = CMeta(ctx, "filters.enabled") }
end)
for _, key in ipairs({ "onlyMine", "onlyImportant", "raid", "raidInCombat", "includeNameplateOnly", "includeDispellable", "dispellableAny",
    "cancelable", "notCancelable", "externalDefensive", "bigDefensive", "crowdControl" }) do
    Custom("filters", "filters." .. Token(key), CUSTOMS, function(ctx, _, item, _, Apply)
        local spec
        for _, list in ipairs({ CP().FILTER_SPECS.helpful, CP().FILTER_SPECS.harmful }) do
            for _, candidate in ipairs(list) do if candidate[2] == key then spec = spec or candidate end end
        end
        return { kind = "toggle", label = spec[1], enabled = function() return item.filters.enabled ~= false end,
            get = function()
                if key == "raid" and item.filters.exclusive == "raid" then return true end
                return item.filters[key] == true
            end,
            set = function(value)
                if key == "raid" then item.filters.exclusive = nil end
                item.filters[key] = value == true
                if value == true and spec[3] then for j = 1, #spec[3] do item.filters[spec[3][j]] = false end end
                Apply("AURAS3_CUSTOM_FILTER")
                if spec[3] then CP().QueueAurasPageRefresh(ctx, "custom-filter-conflict") end
            end,
            meta = CMeta(ctx, "filters." .. Token(key)) }
    end)
end

-- Layout
Custom("layout", "layout.anchor", ALL, function(ctx, _, item, C, Apply)
    local write = { fallback = "TOPRIGHT", after = function() Apply("AURAS3_CUSTOM_ANCHOR") end } --[[schema setter: J5.CustomStyle.5]]
    return { kind = "dropdown", label = "Anchor", values = Model().AuraAnchorValues(), get = function() return item.placed.anchor or "TOPRIGHT" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "layout.anchor") }
end)
Custom("layout", "layout.growth", ALL, function(ctx, _, item, C, Apply)
    local write = { fallback = "LEFTDOWN", after = function() Apply("AURAS3_CUSTOM_GROWTH", true) end } --[[schema setter: J5.CustomStyle.6]]
    return { kind = "dropdown", label = "Growth", values = Model().LaneGrowthValues(), get = function() return item.placed.growth or "LEFTDOWN" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "layout.growth") }
end)
-- label, saved key, range, default.
for _, spec in ipairs({ { "Max", "max", 0, 40, 8 }, { "Size", "size", 8, 128, 24 }, { "Per row", "perRow", 1, 20, 4 },
    { "Gap", "spacing", 0, 24, 2 }, { "Layer (0-30)", "layer", 0, 30, 9 }, { "Icon height (percent)", "iconHeightPercent", 25, 200, 100 } }) do
    local key, default = spec[2], spec[5]
    Custom("layout", "layout." .. Token(key), ALL, function(ctx, unit, item, C, Apply)
        local route
        if key == "layer" then
            route = { searchSettingKeys = {} }
            for customIndex = 1, 4 do route.searchSettingKeys[customIndex] = "auras3." .. unit .. ".custom" .. customIndex .. ".layer" end
        end
        local write = { convert = function(value)
                if key == "layer" then return math.floor(tonumber(value) or default) end
                return tonumber(value) or default
            end, after = function() Apply("AURAS3_CUSTOM_" .. key:upper()) end } --[[schema setter: J5.CustomStyle.LayoutFields]]
        return { kind = "slider", label = spec[1], min = spec[3], max = spec[4], step = 1,
            enabled = key == "perRow" and function()
                local growth = tostring(item.placed.growth or "LEFTDOWN"):upper()
                return growth ~= "UP" and growth ~= "DOWN"
            end or nil,
            get = function() return tonumber(key == "layer" and item.layer or item.placed[key]) or default end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "layout." .. Token(key), nil, route) }
    end)
end

-- Style > Appearance (the Style tool builds the appearance and the effect sections)
local function Anchors() return Model().AuraAnchorValues() end
local function Number(suffix, label, low, high, key, fallback, enabled, reason, tip)
    Custom("style", "appearance." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { numberDefault = fallback, after = function() Apply(reason or "AURAS3_CUSTOM_APPEARANCE_" .. key:upper()) end }
        --[[schema setter: J5.CustomStyle.7, J5.CustomStyle.12, J5.CustomStyle.15]]
        return { kind = "slider", label = label, min = low, max = high, step = 1, tip = tip,
            enabled = enabled and function() return enabled(item) end or nil,
            get = function() return tonumber(item.placed[key]) or fallback end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance." .. suffix) }
    end)
end
local function Choice(suffix, label, Values, key, fallback, reason, refresh, enabled)
    Custom("style", "appearance." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { fallback = fallback, after = function() Apply(reason, refresh) end }
        --[[schema setter: J5.CustomStyle.8, J5.CustomStyle.16, J5.CustomStyle.18, J5.CustomStyle.21, J5.CustomStyle.DurationChoice]]
        return { kind = "dropdown", label = label, values = Values(), enabled = enabled and function() return enabled(item) end or nil,
            get = function() return item.placed[key] or fallback end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance." .. suffix) }
    end)
end
local function Flag(suffix, label, key, default, reason, refresh, tip)
    Custom("style", "appearance." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { strictBoolean = true, after = function() Apply(reason, refresh) end }
        --[[schema setter: J5.CustomStyle.13, J5.CustomStyle.17, J5.CustomStyle.19, J5.CustomStyle.20, J5.CustomStyle.PandemicEnabled]]
        return { kind = "toggle", label = label, tip = tip,
            get = function() return Flagged(item.placed, key, default) end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance." .. suffix) }
    end)
end
Number("icon-zoom", "Icon Zoom (%)", 100, 200, "iconZoom", 100)
Flag("tooltip", "Tooltip", "showTooltip", true, "AURAS3_CUSTOM_TOOLTIP", nil, AuraTooltipTip)
Custom("style", "appearance.opacity", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return (tonumber(value) or 100) / 100 end, after = function() Apply("AURAS3_CUSTOM_ALPHA") end }
    --[[schema setter: J5.CustomStyle.14]]
    return { kind = "slider", label = "Opacity", min = 10, max = 100, step = 5,
        get = function() return math.floor(((tonumber(item.placed.alpha) or 1) * 100) + 0.5) end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "appearance.opacity") }
end)
Number("style-padding", "Lane Padding", 0, 16, "stylePadding", 0, nil, "AURAS3_CUSTOM_STYLE_PADDING")
Choice("dispel-type-border", "Dispel-type Border", function() return CP().DEBUFF_TYPE_BORDER_MODE_VALUES end, "debuffTypeBorderMode", "OFF",
    "AURAS3_CUSTOM_DEBUFF_TYPE_BORDER")
-- Animate new icons is a Mainline switch whose record falls back to the shared setting (7.0: AurasPage.BindAuraAnimation).
Custom("style", "appearance.animate-new-icons", ALL, function(ctx, unit, item, _, Apply, index)
    local setting = "auras3.customContainers.perUnit." .. unit .. ".items." .. index .. ".placed.animateNewIcons"
    return { kind = "toggle", label = "Animate new icons",
        get = function()
            local placed = item.placed
            if placed.animateNewIcons ~= nil then return placed.animateNewIcons == true end
            return (unit == "player" and index == 4 and placed.animateAppearance == true) or Model().ReadSharedBool("animateNewIcons", false)
        end,
        set = function(value)
            item.placed.animateNewIcons = value == true
            Apply("AURAS3_CUSTOM_AURA_ANIMATION", true)
        end,
        meta = CMeta(ctx, "appearance.animate-new-icons", nil, { settingKey = setting, setting = setting }) }
end)
-- Stack count
Flag("stack-count", "Stack count", "showStacks", true, "AURAS3_CUSTOM_STACKS", true)
local function StacksOn(item) return item.placed.showStacks ~= false end
Number("stacksize", "Stack size", 6, 40, "stackSize", 14, StacksOn)
Choice("stack-anchor", "Stack anchor", Anchors, "stackAnchor", "BOTTOMRIGHT", "AURAS3_CUSTOM_STACK_ANCHOR", nil, StacksOn)
Number("stackx", "Stack X", -40, 40, "stackX", 0, StacksOn)
Number("stacky", "Stack Y", -40, 40, "stackY", 0, StacksOn)
-- Cooldown text
local function CooldownOn(item) return item.placed.showCooldown ~= false end
Flag("cooldown-text", "Cooldown text", "showCooldown", true, "AURAS3_CUSTOM_COOLDOWN", true)
Flag("cooldown-swipe", "Cooldown swipe", "showCooldownSwipe", true, "AURAS3_CUSTOM_SWIPE", true)
Number("cooldownsize", "Cooldown size", 6, 40, "cooldownSize", 14, CooldownOn)
Choice("cooldown-anchor", "Cooldown anchor", Anchors, "cooldownAnchor", "CENTER", "AURAS3_CUSTOM_COOLDOWN_ANCHOR", nil, CooldownOn)
Number("cooldowndecimalseconds", "Decimals below sec", 0, 30, "cooldownDecimalSeconds", 3, CooldownOn, nil, COOLDOWN_FORMAT_TIP)
Number("cooldownx", "Cooldown X", -40, 40, "cooldownX", 0, CooldownOn)
Number("cooldowny", "Cooldown Y", -40, 40, "cooldownY", 0, CooldownOn)
Custom("style", "appearance.swipe-direction", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return value == "REVERSE" end, after = function() Apply("AURAS3_CUSTOM_SWIPE_DIRECTION") end }
    --[[schema setter: J5.CustomStyle.22]]
    return { kind = "dropdown", label = "Swipe", values = CP().COOLDOWN_SWIPE_DIRECTION_VALUES,
        enabled = function() return item.placed.showCooldownSwipe ~= false end,
        get = function() return item.placed.cooldownSwipeReverse == true and "REVERSE" or "NORMAL" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "appearance.swipe-direction") }
end)
-- Duration bar: the fixed reminder slots draw none.
local function BarOn(item) return item.placed.showDurationBar == true and not Reminding(item) end
Custom("style", "appearance.duration-bar", ALL, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Duration bar", enabled = function() return not Reminding(item) end,
        get = function() return item.placed.showDurationBar == true end,
        set = Strict(C, item, Apply, "AURAS3_CUSTOM_DURATION_BAR"),
        meta = CMeta(ctx, "appearance.duration-bar") }
end)
Number("durationbarheight", "Bar height", 1, 16, "durationBarHeight", 2, BarOn)
Choice("duration-display", "Bar display", function() return CP().DURATION_BAR_DISPLAY_VALUES end, "durationBarDisplay", "BAR_ONLY",
    "AURAS3_CUSTOM_DURATION_DISPLAY", nil, BarOn)
Choice("duration-position", "Bar position", function() return CP().DURATION_BAR_POSITION_VALUES end, "durationBarPosition", "BOTTOM",
    "AURAS3_CUSTOM_DURATION_POSITION", nil, BarOn)
Choice("duration-direction", "Bar fill", function() return CP().DURATION_BAR_DIRECTION_VALUES end, "durationBarDirection", "REMAINING",
    "AURAS3_CUSTOM_DURATION_DIRECTION", nil, BarOn)
-- Pandemic Warning & Style (Dots on target; the backend must publish a Pandemic applier).
local function PandemicOn(item) return item.placed.pandemicEnabled == true end
Flag("pandemic.enabled", "Show Pandemic State", "pandemicEnabled", false, "AURAS3_TARGET_DOT_PANDEMIC", true,
    { "12.1 Pandemic state", "Disabled by default. On 12.1.0 Blizzard's native implementation enables a per-frame OnUpdate for each visible aura button " ..
            "as soon as that aura has a calculated pandemic window; this can begin before the warning becomes visible. 12.1.5 and WoW Forever use a " ..
            "native timer instead." })
Choice("pandemic.style", "Style", function() return M.AURA_PANDEMIC_STYLE_VALUES end, "pandemicStyle", "BORDER",
    "AURAS3_TARGET_DOT_PANDEMIC_STYLE", true, PandemicOn)
Custom("style", "appearance.pandemic.blend", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return value == "BLEND" and "BLEND" or "ADD" end,
        after = function() Apply("AURAS3_TARGET_DOT_PANDEMIC_BLEND", true) end } --[[schema setter: J5.CustomStyle.9]]
    return { kind = "dropdown", label = "Blend", values = M.AURA_PANDEMIC_BLEND_VALUES, enabled = function() return PandemicOn(item) end,
        get = function() return item.placed.pandemicBlend or "ADD" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "appearance.pandemic.blend") }
end)
Custom("style", "appearance.pandemic.color", ALL, function(ctx, _, item, _, Apply)
    return { kind = "color", label = "Color",
        get = function()
            local color = item.placed.pandemicColor or { 1, 0.24, 0.08 }
            return color[1] or 1, color[2] or 0.24, color[3] or 0.08
        end,
        set = function(r, g, b)
            item.placed.pandemicColor = { r, g, b }
            Apply("AURAS3_TARGET_DOT_PANDEMIC_COLOR", true)
        end,
        meta = CMeta(ctx, "appearance.pandemic.color") }
end)
Number("pandemicthickness", "Thickness", 1, 12, "pandemicThickness", 2, PandemicOn)
Number("pandemicpadding", "Padding", -8, 16, "pandemicPadding", 1, PandemicOn)
for _, def in ipairs({ { "border-opacity", "Border Opacity", "pandemicBorderAlpha", 1, 100, "AURAS3_TARGET_DOT_PANDEMIC_BORDER_ALPHA" },
    { "tint-opacity", "Tint Opacity", "pandemicTintAlpha", 0.22, 22, "AURAS3_TARGET_DOT_PANDEMIC_TINT_ALPHA" } }) do
    local suffix, label, key, default, percent, reason = def[1], def[2], def[3], def[4], def[5], def[6]
    Custom("style", "appearance.pandemic." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { convert = function(value) return (tonumber(value) or percent) / 100 end, after = function() Apply(reason, true) end }
        --[[schema setter: J5.CustomStyle.10, J5.CustomStyle.11]]
        return { kind = "slider", label = label, min = 5, max = 100, step = 5, enabled = function() return PandemicOn(item) end,
            get = function() return math.floor(((tonumber(item.placed[key]) or default) * 100) + 0.5) end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "appearance.pandemic." .. suffix) }
    end)
end

-- Style > Full-Frame Effect
Custom("style", "effect.type", ALL, function(ctx, _, item, C, Apply)
    local write = { fallback = "none", after = function() Apply("AURAS3_CUSTOM_EFFECT") end } --[[schema setter: J5.CustomStyle.23]]
    return { kind = "dropdown", label = "Effect", values = CP().CUSTOM_FRAME_EFFECTS, get = function() return item.frame.type or "none" end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "effect.type") }
end)
Custom("style", "effect.color", ALL, function(ctx, _, item, _, Apply)
    return { kind = "color", label = "Full-frame effect color", colorLabel = "Full-frame effect color",
        get = function()
            local c = item.frame.color
            return c[1] or 0.69, c[2] or 0.50, c[3] or 0.88
        end,
        set = function(r, g, b)
            local a = item.frame.color[4] or 0.8
            item.frame.color = { r, g, b, a }
            Apply("AURAS3_CUSTOM_EFFECT_COLOR")
        end,
        meta = CMeta(ctx, "effect.color") }
end)
Custom("style", "effect.opacity", ALL, function(ctx, _, item, _, Apply)
    return { kind = "slider", label = "Opacity", min = 5, max = 100, step = 5,
        get = function() return math.floor(((item.frame.color[4] or 0.8) * 100) + 0.5) end,
        set = function(value)
            item.frame.color[4] = (tonumber(value) or 80) / 100
            item.frame.tintAlpha = item.frame.color[4]
            Apply("AURAS3_CUSTOM_EFFECT_ALPHA")
        end,
        meta = CMeta(ctx, "effect.opacity") }
end)
Custom("style", "effect.layer", ALL, function(ctx, _, item, C, Apply)
    local write = { convert = function(value) return math.floor(tonumber(value) or 0) end,
        after = function() Apply("AURAS3_CUSTOM_EFFECT_LAYER") end } --[[schema setter: J5.CustomStyle.24]]
    return { kind = "slider", label = "Layer (0-30)", min = 0, max = 30, step = 1, get = function() return tonumber(item.frame.layer) or 0 end,
        set = Contract(C, item, write),
        meta = CMeta(ctx, "effect.layer") }
end)
-- suffix, label, range, default, apply reason.
local EFFECT_NUMBERS = {
    { "thickness", "Thickness", 1, 16, 2, "AURAS3_CUSTOM_EFFECT_THICKNESS" },
    { "priority", "Priority", 1, 10, 5, "AURAS3_CUSTOM_EFFECT_PRIORITY" },
}
for _, def in ipairs(EFFECT_NUMBERS) do
    local suffix, label, low, high, default, reason = def[1], def[2], def[3], def[4], def[5], def[6]
    Custom("style", "effect." .. suffix, ALL, function(ctx, _, item, C, Apply)
        local write = { numberDefault = default, after = function() Apply(reason) end } --[[schema setter: J5.CustomStyle.25, J5.CustomStyle.26]]
        return { kind = "slider", label = label, min = low, max = high, step = 1, get = function() return tonumber(item.frame[suffix]) or default end,
            set = Contract(C, item, write),
            meta = CMeta(ctx, "effect." .. suffix) }
    end)
end
Custom("style", "effect.only-during-pandemic-window", ALL, function(ctx, _, item, C, Apply)
    return { kind = "toggle", label = "Only during Pandemic window", get = function() return item.frame.onlyInPandemicWindow == true end,
        set = Strict(C, item, Apply, "AURAS3_TARGET_DOT_EFFECT_PANDEMIC_ONLY", true),
        meta = CMeta(ctx, "effect.only-during-pandemic-window"),
        tip = { "Pandemic-only Full-Frame effect", "Shows this effect only while a tracked DoT is in its native Pandemic window. Multiple DoTs in " ..
                "Pandemic can intensify the same effect. On 12.1.0 Blizzard runs an OnUpdate on each visible aura button while its Pandemic timing is " ..
                "available; 12.1.5 and WoW Forever use a native timer instead." } }
end)

-- Behavior > Ordering (the sort lane follows the container's aura type; Dots on target are always harmful)
for _, index in ipairs(ALL) do
    local ordering = "custom-container.custom" .. index .. ".ordering"
    local function Visible(unit)
        if index < 4 then return ordering end
        return unit == "player" and "custom-container.defensive-buffs.ordering" or "custom-container.dots-on-target.ordering"
    end
    for _, sortLane in ipairs(LANES) do
        Custom("behavior", "custom" .. index .. ".ordering." .. sortLane .. "-sort-method", { index }, function(ctx, unit, item, _, Apply)
            local P = CP()
            local priority = not (unit == "player" and index == 4)
            return { kind = "dropdown", label = "Sort By", values = P.AuraSortMethodValues(sortLane, priority),
                enabled = function() return not Reminding(item) end,
                get = function() return P.NormalizeAuraSortMethodForLane(sortLane, item.placed.sortMethod, priority) end,
                set = function(value)
                    if priority and value == "CUSTOM_PRIORITY" and Model().EnableCustomContainerSpellPriority then
                        Model().EnableCustomContainerSpellPriority(unit, index)
                    else
                        item.placed.sortMethod = value or "DEFAULT"
                    end
                    Apply("AURAS3_CUSTOM_SORT_METHOD", priority)
                end,
                meta = M.AuraControls.AuraControlMetaAtVisiblePath(ctx, ordering .. "." .. sortLane .. "-sort-method",
                    Visible(unit) .. "." .. sortLane .. "-sort-method"),
                tip = { "Aura sorting", priority
                    and "Custom Priority packs active tracked auras into the configured order. Inactive entries leave no gap; drag the spell rows in " ..
                            "Setup to change their priority."
                    or "Only relevant sorting methods are shown for buffs and debuffs." } }
        end)
    end
    Custom("behavior", "custom" .. index .. ".ordering.sort-direction", { index }, function(ctx, unit, item, C, Apply)
        local P = CP()
        local priority = not (unit == "player" and index == 4)
        local write = { convert = function(value) return value == "REVERSE" end, after = function() Apply("AURAS3_CUSTOM_SORT_DIRECTION") end }
        --[[schema setter: J5.CustomStyle.28]]
        return { kind = "dropdown", label = "Order", values = P.AURA_SORT_DIRECTION_VALUES,
            enabled = function()
                local sortLane = (unit ~= "player" and index == 4 or item.auraType == "DEBUFF") and "debuff" or "buff"
                return not Reminding(item) and (not priority
                    or P.NormalizeAuraSortMethodForLane(sortLane, item.placed.sortMethod, priority) ~= "CUSTOM_PRIORITY")
            end,
            get = function() return item.placed.sortReverse == true and "REVERSE" or "NORMAL" end,
            set = Contract(C, item, write),
            meta = M.AuraControls.AuraControlMetaAtVisiblePath(ctx, ordering .. ".sort-direction", Visible(unit) .. ".sort-direction"),
            tip = { "Aura sort order", "Reversed flips the complete priority order." } }
    end)
end

-- Whitelist > Weapon enchants (the player's reminder slots; 7.0: BuildCustomWhitelistEnchants)
local function Tracked(item) return (item.reminderEnchantMainHand == true and 1 or 0) + (item.reminderEnchantOffHand == true and 1 or 0) end
for _, def in ipairs({ { "enchant-main-hand", "Track the Main Hand enchant", "reminderEnchantMainHand",
        "Adds a reminder slot for the temporary enchant on your main hand - a weapon oil, a stone or a weapon-applied poison. Unlike an aura this state " ..
                "is plainly readable, so the icon lights up while the enchant runs and dims when it is gone, in every kind of content." },
    { "enchant-off-hand", "Track the Off Hand enchant", "reminderEnchantOffHand",
        "Same slot for your off hand. Both hands share the consumable set below, which is what you normally want." } }) do
    local suffix, label, key, body = def[1], def[2], def[3], def[4]
    Custom("whitelist", "reminder." .. suffix, CUSTOMS, function(ctx, _, item, C, Apply)
        return { kind = "toggle", label = label, enabled = function() return Reminding(item) end, tip = { label, body },
            get = function() return item[key] == true end,
            set = Contract(C, item, { strictBoolean = true, after = function()
                Apply("AURAS3_CUSTOM_REMINDER_ENCHANT", true)
                CP().Repaint(ctx)
            end }),
            meta = CMeta(ctx, "reminder." .. suffix) }
    end)
end
Custom("whitelist", "reminder.enchant-duration", CUSTOMS, function(ctx, _, item, C, Apply)
    return { kind = "slider", label = "Enchant duration (minutes)", min = 5, max = 240, step = 5,
        enabled = function() return Reminding(item) and Tracked(item) > 0 end,
        tip = { "Weapon enchant duration", "Sets the swipe's full duration because Blizzard exposes only the remaining time. Oils normally use 60 " ..
                "minutes. Change this for stones or poisons with a different duration." },
        get = function() return tonumber(item.reminderEnchantDurationMinutes) or 60 end,
        set = Contract(C, item, { numberDefault = 60, after = function() Apply("AURAS3_CUSTOM_REMINDER_ENCHANT_DURATION", true) end }),
        meta = CMeta(ctx, "reminder.enchant-duration") }
end)

-- The Dots and Defensives list tools: their add buttons open the aura list tool on the container's list (the whitelist
-- button of Custom 1-3 does the same, Specs/MSUF_Menu2_Specs_Tools.lua).
local LIST_TOOLS = { { "dots", "custom4.dots.add" }, { "dots", "custom4.dots.custom-id.add" },
    { "defensives", "custom4.defensives.custom-id.add" } }
for _, def in ipairs(LIST_TOOLS) do
    Specs.AddRow(("auras.custom-container.%s\031custom4_%s"):format(def[2], def[1]), function()
        return { kind = "tool", open = function(ui, setting) return M.AuraLists.OpenSetting(ui, setting) or false end }
    end)
end

-- The pet's HoT switches sit in the Buffs part (7.0: Pages/MSUF_Menu2_UnitSections.lua, BuildPetHoTs).
for _, def in ipairs({ { "hots", "petHoTsEnabled", "Show HoTs" }, { "hots_only_mine", "petHoTsOnlyMine", "Only mine" } }) do
    local path, key, label = "pet_frames." .. def[1], def[2], def[3]
    Specs.AddRow("unit." .. path, function(env)
        return { kind = "toggle", row = { "toggle", key, false, { label }, meta = M.UnitPage.SettingMeta(env.ctx, path, env.unit, key),
            scope = env.unit, reason = "AURAS3_PET_HOTS", unit = env.unit, domain = "auras" } }
    end)
end
