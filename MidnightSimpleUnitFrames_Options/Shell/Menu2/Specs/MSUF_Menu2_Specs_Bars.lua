local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, W = M.EditorSpecs, M.Widgets

-- Rows of the shared Bars page that a unit's part borrows (Pages/MSUF_Menu2_GlobalBars*.lua). The page reads and writes
-- them through its bars scope; the editor row does the same by running the read, the write and the gate inside the unit's
-- bars scope (M.editorBarsScope), with no Bars page built. Specs/MSUF_Menu2_Specs_Health.lua builds its borrowed Bars rows
-- with the same kit. tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control.
local Bars = {}
Specs.Bars = Bars

-- The page's hover reasons: a unit or group scope without its own settings locks every row, then the row's own switch.
local scopeReason
function Bars.ScopeReason(GB)
    scopeReason = scopeReason or W.TurnOnReason("Use custom settings for this scope", GB.ScopedControls)
    return scopeReason
end
function Bars.ChainReason(GB, label, isOn) return W.ReasonChain(Bars.ScopeReason(GB), W.TurnOnReason(label, isOn)) end
-- The unit a row builds for (Specs.UnitOf): "shared" on All frames, "gf_<group>" in a group editor.
function Bars.Invoker(unit) return M.UnitEditorRows.ScopedInvoker("editorBarsScope", unit) end

-- One row of the shared Bars page: build(GB, env) returns { kind, row, options, enabled, reason, dependents, switch }, the
-- row and options as the page passes them to Rows.Options. A string `tip` is the page's standard tooltip: the row label as
-- title, with the options its `tipOpts` names.
function Bars.Row(tail, build)
    Specs.AddRow("menu2.opt.bars.global." .. tail, function(env)
        local GB = M.GlobalBarsParts
        local def = build(GB, env)
        local row = def.row
        if type(row.tip) == "string" then row.tip = Specs.Tip(row[4][1], row.tip, GB.Rows.tipOpts[row.tipOpts or "label"]) end
        local spec = GB.Rows.Declaration(def.options, row, def.kind)
        return { kind = def.kind, row = row, spec = function() return spec end, switch = def.switch,
            dependents = def.dependents, enabled = def.enabled, reason = def.reason, invoke = Bars.Invoker(env.unit) }
    end)
end

-- A color shortcut of the page (Maximum Health Loss Color, Frame Outline Color): build(GB) returns the definition the page
-- builds its three-dot button from. The editor row is that button, and its click opens the painter with the options the
-- page builds from the definition, the targets read and written in the unit's bars scope. The declaration is the color one
-- the page's button leaves (Schema.Owned), and the part's colors palette lists the row under the painter's own label.
function Bars.Painter(tail, build)
    Specs.AddRow("menu2.opt.bars.global." .. tail, function(env)
        local GB = M.GlobalBarsParts
        local def = build(GB)
        local meta = GB.Meta(def.path)
        return { kind = "button", painter = GB.BarsColorOptions(def), colorLabel = def.label, invoke = Bars.Invoker(env.unit),
            spec = function()
                return { id = meta.controlId, kind = "color", labelKey = def.title, scope = "bars", applyDomain = "contextColors",
                    meta = meta, setting = M.ControlSchema.FromMeta(meta) }
            end }
    end)
end

-- The arrows of a gradient pad (kind health or power): a click toggles one fade direction of the scope and, as the page's pad
-- button does, records a whole-profile undo step named by the glyph. The up arrow names the pad for search (it is the pad's own
-- control id); the others keep their glyph and the editor lists them by their schema id. rules(GB) returns the pad's gate and reason.
local ARROW_TIP = "Adds or removes a fade direction; the shade darkens toward this arrow. Directions can be combined, and one always stays on."
function Bars.GradientArrows(kind, applyReason, rules)
    for _, arrow in ipairs({ { "UP", "^" }, { "LEFT", "<" }, { "RIGHT", ">" }, { "DOWN", "v" } }) do
        local value, glyph = arrow[1], arrow[2]
        local control = "menu2.opt.bars.global.gradient." .. kind .. ".direction." .. value:lower()
        Specs.AddRow(value == "UP" and control or "schema:opt_bars:" .. control, function(env)
            local GB = M.GlobalBarsParts
            local meta = GB.Meta("gradient." .. kind .. ".direction." .. value, "action")
            local declaration = { id = meta.controlId, meta = meta, kind = "button", labelKey = value == "UP" and "Gradient direction" or glyph,
                scope = "bars", applyDomain = "bars", setting = GB.GradientDirectionSetting() }
            local enabled, reason = rules(GB)
            return { kind = "button", history = true, historyLabel = glyph, enabled = enabled, reason = reason,
                invoke = Bars.Invoker(env.unit), tip = Specs.Tip(nil, ARROW_TIP), spec = function() return declaration end,
                action = function()
                    GB.ToggleGradientDirectionForScope(kind, value)
                    GB.ApplyGradientRuntime(applyReason, kind)
                end }
        end)
    end
end

-- The gloss rows (Pages/MSUF_Menu2_GlobalBars_Textures.lua, BuildBarGlossControls): a strength is stored 0-1 and shown 0-100.
local glossOptions
local function GlossOptions(GB)
    glossOptions = glossOptions or {
        read = function(key, fallback, row)
            local value = GB.BarScopeGet(key, row.percent and 0.5 or fallback)
            return row.percent and GB.floor(GB.max(0, GB.min(1, tonumber(value) or 0.5)) * 100 + 0.5) or value
        end,
        write = function(key, value, row)
            if row.percent then value = GB.max(0, GB.min(100, value)) / 100 end
            GB.BarScopeSet(key, value, row.reason, true)
        end,
        changed = function(row) GB.RequestApply("RequestBarGradients", row.reason, GB.CurrentBarsScope()) end,
    }
    return glossOptions
end
-- path, kind, saved field, default, label, apply reason, tip, then for a strength its range and the field that switches it on.
local GLOSS_TIP = "Adds a white reflection over the filled bar, including dark bars."
local STRENGTH_TIP = "Sets the reflection strength from 0 to 100."
local ROWS = {
    { "gloss.health.enabled", "toggle", "healthGlossEnabled", false, "Health gloss", "MSUF2_HEALTH_GLOSS", GLOSS_TIP },
    { "gloss.health.strength", "slider", "healthGlossStrength", 50, "Health gloss strength", "MSUF2_HEALTH_GLOSS_STRENGTH",
        STRENGTH_TIP, range = { 0, 100, 5 }, needs = "healthGlossEnabled", needsLabel = "Health gloss" },
    { "gloss.power.enabled", "toggle", "powerGlossEnabled", false, "Power gloss", "MSUF2_POWER_GLOSS", GLOSS_TIP },
    { "gloss.power.strength", "slider", "powerGlossStrength", 50, "Power gloss strength", "MSUF2_POWER_GLOSS_STRENGTH",
        STRENGTH_TIP, range = { 0, 100, 5 }, needs = "powerGlossEnabled", needsLabel = "Power gloss" },
}

for _, def in ipairs(ROWS) do
    local path, kind, key, default, label, applyReason, tip = unpack(def)
    Bars.Row(path, function(GB)
        local slider = kind == "slider"
        local needs = def.needs
        local reason = Bars.ScopeReason(GB)
        if needs then
            reason = Bars.ChainReason(GB, def.needsLabel, function() return GB.BarScopeGet(needs, false) == true end)
        end
        return { kind = kind, options = GlossOptions(GB), reason = reason,
            row = { kind, key, default, slider and { label, def.range[1], def.range[2], def.range[3] } or { label },
                path = path, reason = applyReason, tip = tip, percent = slider or nil },
            enabled = function()
                if not GB.GradientControlsActive() then return false end
                return not needs or GB.BarScopeGet(needs, false) == true
            end }
    end)
end
