local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema, W = M.EditorSpecs, M.ControlSchema, M.Widgets

-- The All frames color rows (7.0 page opt_colors, plus its fonts and arena rows) as editor specs.
-- Every row is the Colors model's own definition (Model/MSUF_Menu2_Model_Colors*.lua): its label, reader, writer, gate and meta.
-- The page (Public/MSUF_Menu2_Colors*.lua) lays the same row out; each spec declares what the page leaves on that control, and
-- tools/tests/menu_editor_spec_equiv.lua holds every one to the hidden page row. The rows are built after this file loads, so every
-- block registers on the first lookup.
local COLORS = "menu2.opt.colors.advanced."
local SWATCH_REASON = "Writes the RGB/opacity channels and dependent color-mode state together."
local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."
local function Add(path, resolve) Specs.AddRow(COLORS .. M.NormalizeControlPath(path), resolve) end
-- A row's greyed "Turn on/off" line, from the model's turnOn / turnOff gate; nil for a row without one.
local function GateReason(def)
    local on, off = def.turnOn, def.turnOff
    if on then return W.TurnOnReason(on[1], on[2]) end
    return off and W.TurnOffReason(off[1], off[2])
end
-- The Class Power rows the blocks below list, built once: the editor's rows take no refresh context.
local classPowerRows
local function ClassPowerRows()
    classPowerRows = classPowerRows or M.ColorsPage.ClassPowerRows()
    return classPowerRows
end

-- The picker's undo state of a swatch, from the states the page's swatches attach (CP.AttachNativeCastColorState): a cast
-- color's context provider, the selected castbar's text color, or the selected resource's color (slot 0 for the single swatches).
local function SwatchState(id, path)
    -- Restoring just the displayed RGB would pin an inherited timer color on Cancel.
    local timer = path and path:match("^auras%.color%.aurasCooldownText(%a+)Color$")
    if timer then return Specs.ContextState("aura.cooldown." .. timer:lower()) end
    local CP = M.ColorsPage
    local reference, suffix = CP.NATIVE_CAST_COLOR_STATES[id], CP.NATIVE_CAST_DETAIL_STATES[id]
    local slot = CP.NATIVE_CLASS_POWER_COLOR_STATES[id]
    if reference then return Specs.ContextState(reference) end
    if suffix then return function() return CP.CastDetailState(M.AdvancedColorsParts.CastDetailUnit(), suffix) end end
    if slot then
        return function()
            return M.ResolveContextColorReferences("class_power.current", { resourceToken = CP.ClassPowerToken(), slot = slot })[1]
        end
    end
end

-- ---- Swatches -----------------------------------------------------------------------------------------------------

-- One swatch as ColorValueAt leaves it: the row's declaration under its owner scope (a row without a label key carries none)
-- and the row's gate. A row outside the opt_colors ids carries its own meta.
local function Swatch(row)
    local reason, meta = row.reason or GateReason(row), row.meta
    -- The picker's greyed opacity and live-frame dummy, as RowColorAt gives them on the page.
    local picker = (row.opacityLocked or row.runtimePreview) and function(control)
        control._msuf2ColorOpacityLocked, control._msuf2RuntimePreview = row.opacityLocked, row.runtimePreview
    end or nil
    local function Resolve()
        local m = meta and meta() or M.AdvancedColorsParts.RowMeta(row)
        return { kind = "color", enabled = row.enabled, reason = reason, value = row.value, dependents = row.dependents,
            beforeBind = picker,
            state = SwatchState(m.controlId, row.path), row = { "color", m.controlId, nil, { row.label } },
            spec = function()
                return { id = m.controlId, kind = "color", labelKey = not row.unlabeled and row.label or nil,
                    settingPath = m.settingKey, scope = row.scope or "colors", applyDomain = row.domain, meta = m,
                    get = row.get, set = row.set, customSetReason = SWATCH_REASON }
            end }
    end
    if meta then Specs.AddRow(meta().controlId, Resolve) else Add(row.path, Resolve) end
end
local function Swatches(rows)
    for _, row in ipairs(rows) do Swatch(row) end
end

Specs.Late(function()
    local C = M.AdvancedColorsParts
    Swatches(C.BAR_OVERLAY_COLORS)
    Swatch(C.GLOBAL_FONT_COLOR)
    Swatches(C.CAST_COLORS)
    Swatches(C.CAST_GENERAL_COLORS)
    Swatch(C.UNIFIED_COLOR)
    Swatches(C.GRADIENT_STOPS)
    local bar = C.BAR_COLORS
    Swatches({ bar.heal, bar.healthLoss, bar.powerLoss })
    Swatches(bar.fx)
    Swatches({ bar.purge, bar.outline })
    Swatches(C.KICK_COLORS)
    Swatch(C.LAST_TICK_COLOR)
    Swatches(C.AURA_TIMER_COLORS)
    for _, rows in ipairs(C.DISPEL_ROWS) do Swatch(rows.color) end
    Swatches(C.PORTRAIT_COLORS)
    -- The castbar's own override colors and the text colors of the castbar its selector names.
    Swatches({ C.PLAYER_OVERRIDE_COLOR, C.FOCUS_OVERRIDE_COLOR, C.GCD_OVERRIDE_COLOR })
    Swatches(C.CAST_DETAIL_COLORS)
end, { rows = { "menu2.opt.colors" } })

-- The Class Power Colors swatches of the resource the menu has selected, and the additional resource colors and the mark color
-- (Model/MSUF_Menu2_Model_ResourceExtras.lua): the Arcane window ones list on the clients that have the window. Those sit on the
-- bars and resource marks records, under the extras apply.
Specs.Late(function()
    local rows = ClassPowerRows()
    Swatches({ rows.color, rows.background, rows.full })
    Swatches(rows.slots)
    local RE, Bars, apply = M.ResourceExtrasPage, M.AdvancedPage.Bars, M.ColorsPage.ApplyResourceExtrasColors
    Swatches(RE.ColorRows(Bars, apply, "arcane"))
    Swatch(RE.MarkColorRow(Bars, apply))
end, { rows = { "menu2.opt.colors", "menu2.colors.advanced" } })

-- The swatches the page builds from SchemaRows: the page's own declaration of each row.
Specs.Late(function()
    local C = M.AdvancedColorsParts
    local function RowSwatch(path, makeRow)
        Add(path, function()
            local row = makeRow()
            return { kind = "color", row = row, spec = function() return C.SchemaRowSpec(row, "color") end }
        end)
    end
    RowSwatch("highlight.mouseover.color", function() return C.HighlightColorRow() end)
    for _, slot in ipairs(C.TEXTURE_LAYER_SLOTS) do
        for i, part in ipairs(C.TEXTURE_LAYER_PARTS) do
            RowSwatch(C.TextureLayerPath(slot, part), function() return C.TextureLayerColorRows(slot)[i] end)
        end
    end
end, { rows = { "menu2.opt.colors" } })

-- ---- Switches, sliders, segments, dropdowns and the selector -----------------------------------------------------

-- One control as the page leaves it. A BoundRow control ends under the page key and the menuState domain (Row re-declares it);
-- the rest keep the scope and domain their own Schema.Bind names.
local function Control(def)
    local range, reason = def.range, GateReason(def)
    local tip = def.tip and Specs.Tip(def.label, def.tip, def.tipLabel and Specs.TipOpts.label or nil)
    Add(def.path, function(env)
        local meta = M.AdvancedColorsParts.RowMeta(def)
        local beforeBind = def.percent and M.UsePercentInput or nil
        if def.currentLabel then
            beforeBind = function(control)
                M.TrackRefresh(env.ctx, function() M.Theme.SetTranslatedText(control._msuf2Title, M.Tr(def.currentLabel())) end)
            end
        end
        return { kind = def.kind, switch = def.switch, dependents = def.dependents, enabled = def.enabled, values = def.values,
            reason = reason, value = def.value, beforeBind = beforeBind,
            tip = tip, row = { def.kind, meta.controlId, nil, range and { def.label, range[1], range[2], range[3] } or { def.label } },
            spec = function(ctx)
                return { id = meta.controlId, kind = def.kind, labelKey = def.label, settingPath = meta.settingKey,
                    scope = def.scope or ctx.key, applyDomain = def.domain or "menuState", meta = meta,
                    get = def.get, set = def.set, write = def.write, customSetReason = def.set and COMPOSITE or nil,
                    range = range, roundStep = range and true or nil,
                    defaultSource = range and function() return range[1] end or nil }
            end }
    end)
end
-- Share the same compact color field beside a mode dropdown. The picker owns writes and history.
function Specs.InlineSwatch(env, control, enabled, get)
    local chip = W.Color(control:GetParent(), "")
    chip._msuf2Title:Hide()
    chip:ClearAllPoints()
    chip:SetPoint("LEFT", control, "RIGHT", 6, 0)
    chip:SetSize(34, control:GetHeight())
    M.MarkRuntimeControlComponent(chip, control)
    M.AddRefresher(env.ctx, function()
        chip:SetShown(enabled())
        control:SetWidth(env.width - (chip:IsShown() and 40 or 0))
        if chip:IsShown() then chip:SetRGB(get()) end
    end)
    return chip
end
local function PaletteSwatch(env, control, key, enabled, get)
    local ui = env.ui
    -- A home lists the palette's colors as rows of their own (no palette button), so the shortcut swatch stays hidden there.
    local chip = Specs.InlineSwatch(env, control, function() return not ui.homes and enabled() end, get)
    local cache = ui.currentRows
    cache.paletteSwatches = cache.paletteSwatches or {}
    cache.paletteSwatches[key] = chip
    chip:SetScript("OnClick", function()
        local palette = ui.headerPalette
        if not (chip:IsVisible() and palette and palette:IsVisible() and palette:IsEnabled()) then return end
        for _, row in ipairs(ui.inPalette or {}) do
            if row.savedKey == key then return palette.action.click(palette, row) end
        end
    end)
    return chip
end
local function CastbarSwatch(env, control)
    local color = M.AdvancedColorsParts.PLAYER_OVERRIDE_COLOR
    PaletteSwatch(env, control, "general.playerCastbarOverrideB", function()
        return color.enabled() and Specs.FrameOn(env.unit, env.ui)
    end, color.get)
end

local function NoDefault() end
-- The castbar override switches and the player's mode: BoundRow controls under the page key, bar the focus switch, which the
-- page owns under the castbar domain. Both switches and mode change which colors the palette offers.
local function Override(def, kind, owned)
    Add(def.path, function(env)
        local C = M.AdvancedColorsParts
        local meta = C.Meta(def.path)
        local toggle = kind == "toggle" or nil
        local shortcut = not toggle and env.ui and env.unit == "player" and env.ui.mod.id == "unitframes"
        return { kind = kind, switch = toggle, dependents = true, values = def.values, enabled = def.enabled,
            beforeBind = shortcut and function(control) CastbarSwatch(env, control) end or nil,
            row = toggle and { "switch", meta.controlId, nil, { def.label } } or { kind, meta.controlId, nil, { def.label, def.values, def.width } },
            spec = function()
                local spec = { id = meta.controlId, kind = kind, labelKey = def.label, settingPath = meta.settingKey,
                    scope = owned and "colors" or env.ctx.key, applyDomain = owned and "castbar" or "menuState", meta = meta,
                    get = def.get, write = { source = C.G, call = def.call }, defaultSource = NoDefault }
                if owned then
                    spec.setting, spec.customSetReason = Schema.FromMeta(meta), "Dispatches the composite widget's existing command owner."
                end
                return spec
            end }
    end)
end

Specs.Late(function()
    local C = M.AdvancedColorsParts
    Control(C.BAR_MODE)
    Control(C.DARK_TONE)
    Control(C.HEALTH_GRADIENT)
    Control(C.GRADIENT_STRENGTH)
    Control(C.POWER_BG_MATCH)
    Control(M.PowerBarColorByClass)
    local rows = ClassPowerRows()
    Control(rows.fullSwitch)
    Control(rows.slotMode)
    Control(C.COLOR_BY_TIME)
    for _, row in ipairs(C.AURA_THRESHOLDS) do Control(row) end
    for _, rowPair in ipairs(C.DISPEL_ROWS) do Control(rowPair.switch) end
    Control(C.HP_TEXT_MODE)
    Control(C.POWER_TEXT_MODE)
    Add("bar_gradient.scope.selector", Specs.ScopeSelectorTool)
    Override(C.PLAYER_OVERRIDE, "toggle")
    Override(C.FOCUS_OVERRIDE, "toggle", true)
    Override(C.GCD_OVERRIDE, "toggle", true)
    Override(C.PLAYER_OVERRIDE_MODE, "dropdown")
end, { rows = { "menu2.opt.colors" } })

-- ---- Reset buttons -----------------------------------------------------------------------------------------------

-- A reset button as ButtonAt leaves it: the action behind the click, then the page refresh. It records one undo step.
local function Reset(def)
    local reason = GateReason(def)
    Add(def.path, function()
        local meta = M.AdvancedColorsParts.Meta(def.path, "action")
        return { kind = "button", history = true, enabled = def.enabled, value = def.value, reason = reason,
            spec = function()
                return { id = meta.controlId, kind = "button", labelKey = def.label, scope = "colors", applyDomain = def.domain,
                    meta = meta, actionKey = meta.actionKey, setting = Schema.FromMeta(meta), settingPath = meta.settingKey }
            end,
            action = function()
                def.action()
                M.RequestRefresh(nil, "advanced-colors-button")
            end }
    end)
end
Specs.Late(function()
    local C = M.AdvancedColorsParts
    Reset(C.AURA_RESET)
    Reset(C.BAR_RESET)
    Reset(C.CAST_RESET)
    Reset(C.FONT_PALETTE)
    Reset(C.PORTRAIT_RESET)
    Reset(C.GRADIENT_STOPS_RESET)
    local rows = ClassPowerRows()
    Reset(rows.resetColor)
    Reset(rows.resetBackground)
    Reset(rows.resetSlots)
    Reset(rows.resetFull)
    -- Follow shared color returns the text colors of the castbar the page's selector names to the shared one: a selector-dependent
    -- button that only search navigates to, and no undo step of its own.
    local follow = C.CAST_DETAIL_RESET
    Add(follow.path, function()
        local meta = C.Meta(follow.path, "ephemeral")
        meta.searchIndexed = true
        return { kind = "button", row = { "button", meta.controlId, nil, { follow.label } },
            spec = function()
                return { id = meta.controlId, kind = "button", labelKey = follow.label, scope = "colors", applyDomain = follow.domain,
                    meta = meta, actionKey = meta.actionKey, setting = Schema.FromMeta(meta), settingPath = meta.settingKey,
                    ephemeralReason = "Menu selection, disclosure or preview state; no addon profile setting is written." }
            end,
            action = function()
                follow.action()
                M.RequestRefresh(nil, "advanced-colors-button")
            end }
    end)
end, { rows = { "menu2.opt.colors" } })

-- ---- Group frame colors (Party, Raid and Mythic Raid) ------------------------------------------------------------

local function BackgroundSwatch(env, control)
    local ui, scope = env.ui, env.unit
    control.backgroundSwatch = PaletteSwatch(env, control, scope .. ".bgR", function()
        local conf = MSUF_DB[scope]
        local mode = conf.barBgColorMode or M.ColorsBackgroundMode.GetColor()
        return mode == "custom" and Specs.FrameOn(scope, ui)
    end, function() return M.ColorsPage.GroupBackgroundRGB(scope) end)
end

-- The page's own rows and declaration (CP.GroupColorRows, CP.GroupRowSpec); a write fans out over the group the scope names.
Specs.Late(function()
    local CP = M.ColorsPage
    local KINDS = { color = "color", dropdown = "dropdown", slider = "slider", switch = "toggle", flowToggle = "toggle" }
    local GATES = { health = CP.GroupHealthColorEditable, deadBg = CP.GroupDeadBgOn, deadBgA = CP.GroupDeadBgOn,
        deadBgOffline = CP.GroupDeadBgOn }
    -- The dead / offline rows name their switch; the health color waits for a bar mode, a value, not a switch.
    local DEAD_BG = W.TurnOnReason("Dead / Offline Background", CP.GroupDeadBgOn)
    local function HealthReason(_, linkOnly)
        if CP.GroupHealthColorEditable() then return end
        local label = "Bar Color Mode"
        local text = M.Tr(label)
        if not linkOnly then
            local choices = M.Tr("Dark Mode") .. " / " .. M.Tr("Unified Color") .. " / " .. M.Tr("Custom Color")
            text = M.Format("Needs %s: %s", text, choices)
        end
        return text, label, "value"
    end
    local REASONS = { health = HealthReason, deadBg = DEAD_BG, deadBgA = DEAD_BG, deadBgOffline = DEAD_BG }
    -- The modes and the dead / offline switch gate the rows below them; the editor repaints them after the write. The background
    -- color writes its mode as well (Custom tint), which the mode row above it shows: it repaints when that mode changes (follows).
    local DEPENDENTS = { gfBarMode = true, deadBgEnabled = true, barBgColorMode = true, bg = true }
    for _, list in pairs(CP.GroupColorRows(nil, 720)) do
        for _, row in ipairs(list) do
            local kind, key = KINDS[row[1]], row[2]
            local id = row.meta and row.meta.controlId or COLORS .. M.NormalizeControlPath(row.path or "group_frame.color." .. key)
            Specs.AddRow(id, function(env)
                local spec, get = CP.GroupRowSpec(row, kind)
                local decl = { kind = kind, row = row, values = kind == "dropdown" and row[4][2] or nil, enabled = GATES[key],
                    state = key == "bg" and CP.GroupBackgroundState or key == "health" and CP.GroupHealthState
                        or row.inheritGradient and function() return CP.GroupGradientState(key) end or nil,
                    reason = REASONS[key], dependents = DEPENDENTS[key], invoke = M.UnitEditorRows.ScopedInvoker("editorGroupColorScope", env.unit),
                    spec = function() return spec end }
                if key == "bg" then decl.follows = function() return Specs.Run(decl, CP.GroupBackgroundMode) end end
                if key == "barBgColorMode" and env.ui and env.ui.mod.id == "groupframes" then
                    function decl.beforeBind(control) BackgroundSwatch(env, control) end
                elseif row.inheritGradient then
                    -- A stop the swatch takes (a pick, a drag, Cancel) repaints the By health tile's sample (EditorTiles).
                    function decl.beforeBind(control)
                        if control._msuf2GradientMirror then return end
                        control._msuf2GradientMirror = true
                        local mirrors = control._msuf2ColorMirrors or {}
                        control._msuf2ColorMirrors = mirrors
                        mirrors[#mirrors + 1] = function()
                            local repaint = env.ui and env.ui._msuf2RepaintGradientTile
                            if repaint then repaint() end
                        end
                    end
                elseif kind == "slider" then
                    -- The page names the slider by its live percent: its row carries an empty caption and the label apart.
                    function decl.beforeBind(control)
                        M.BindSliderLiveLabel(env.ctx, control, function() return Specs.Run(decl, get) end,
                            function(value) return M.AlphaLabel(row.label, value) end, true)
                    end
                end
                return decl
            end)
        end
    end
end, { rows = { "menu2.opt.colors" } })

-- ---- Fonts page: the scope selector and its reset ---------------------------------------------------------------

Specs.Late(function()
    local P = M.GlobalFontsParts
    Specs.AddRow("menu2.opt.fonts.global.scope.overrides.reset", function(env)
        local meta = P.Meta("scope.overrides.reset", "action")
        -- Inside the unit's font scope the click reads it without settling the page's selector in the profile.
        return { kind = "button", history = true, invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", env.unit),
            tip = Specs.Tip("Reset", "Turns off Own text style on every unit and group scope, so they all use All frames again."),
            spec = function(ctx)
                return { id = meta.controlId, kind = "button", labelKey = "Reset", scope = ctx.key, applyDomain = "global",
                    meta = meta, actionKey = meta.actionKey, setting = Schema.FromMeta(meta), settingPath = meta.settingKey }
            end,
            action = function() P.ResetFontOverrides(env.ctx, P.FontScopeValues()) end }
    end)
    Specs.AddRow("menu2.opt.fonts.global.scope.selector", Specs.ScopeSelectorTool)
end, { rows = { "menu2.opt.fonts" } })
