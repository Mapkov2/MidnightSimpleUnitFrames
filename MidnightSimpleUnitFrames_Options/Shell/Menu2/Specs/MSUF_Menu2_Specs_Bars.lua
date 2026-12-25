local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, W = M.EditorSpecs, M.Widgets

-- Rows of the shared Bars settings that a unit's part borrows (the row kit is Model/MSUF_Menu2_Model_Bars*.lua). Each row reads
-- and writes through the bars scope: the editor runs the read, the write and the gate inside the unit's bars scope
-- (M.editorBarsScope). Specs/MSUF_Menu2_Specs_Health.lua builds its borrowed Bars rows with the same kit.
-- tools/tests/menu_editor_spec_equiv.lua holds each row to what its spec declares.
local Bars = {}
Specs.Bars = Bars

-- The hover reasons: a unit or group scope without its own settings locks every row, then the row's own switch.
local scopeReason
function Bars.ScopeReason(GB)
    scopeReason = scopeReason or W.TurnOnReason("Use custom settings for this scope", GB.ScopedControls)
    return scopeReason
end
function Bars.ChainReason(GB, label, isOn) return W.ReasonChain(Bars.ScopeReason(GB), W.TurnOnReason(label, isOn)) end
-- The unit a row builds for (Specs.UnitOf): "shared" on All frames, "gf_<group>" in a group editor.
function Bars.Invoker(unit) return M.UnitEditorRows.ScopedInvoker("editorBarsScope", unit) end

-- One row of the shared Bars settings: build(GB, env) returns { kind, row, options, enabled, reason, dependents, switch }, the
-- row and the options Rows.Declaration reads (read, write, changed, raw, direct). A string `tip` is the standard tooltip: the row
-- label as title, with the options its `tipOpts` names.
function Bars.Row(tail, build)
    Specs.AddRow("menu2.opt.bars.global." .. tail, function(env)
        local GB = M.GlobalBarsParts
        local def = build(GB, env)
        local row = def.row
        if env.summary then
            def.invoke, def.reader = Bars.Invoker(env.unit), GB.Rows.Reader(def.options, row, def.kind)
            return def
        end
        if type(row.tip) == "string" then row.tip = Specs.Tip(row[4][1], row.tip, GB.Rows.tipOpts[row.tipOpts or "label"]) end
        local spec = GB.Rows.Declaration(def.options, row, def.kind)
        local invoke, setting = Bars.Invoker(env.unit), spec.meta.setting
        if setting and setting.resolve then
            -- The layer shortcut asks outside the row's scope: its target resolves in the unit's bars scope, like the row's write.
            local resolve = setting.resolve
            setting.resolve = function() return invoke(resolve) end
        end
        return { kind = def.kind, row = row, spec = function() return spec end, switch = def.switch,
            dependents = def.dependents, enabled = def.enabled, reason = def.reason, value = def.value, beforeBind = def.beforeBind,
                invoke = invoke }
    end)
end

-- A color shortcut (Maximum health loss color, Frame outline color): build(GB) returns the definition the three-dot button
-- is built from. The editor row is that button, and its click opens the painter with the options built from the definition,
-- the targets read and written in the unit's bars scope. The declaration is the color one the button leaves (Schema.Owned),
-- and the part's colors palette lists the row under the painter's own label.
function Bars.Painter(tail, build)
    Specs.AddRow("menu2.opt.bars.global." .. tail, function(env)
        local GB = M.GlobalBarsParts
        local def = build(GB)
        return { kind = "button", painter = GB.BarsColorOptions(def), colorLabel = def.label, invoke = Bars.Invoker(env.unit),
            paletteKey = def.paletteKey,
            spec = function()
                local meta = GB.Meta(def.path)
                return { id = meta.controlId, kind = "color", labelKey = def.title, scope = "bars", applyDomain = "contextColors",
                    meta = meta, setting = M.ControlSchema.FromMeta(meta) }
            end }
    end)
end

-- The cross pad of a fade direction: one panel with four arrows (larger than the 7.0 page's, which read small), an
-- arrow lit while its direction is on, the whole pad dimmed while its gate is shut and each arrow greyed with the gate's reason. A
-- pad keeps four rows, one per arrow, with the catalog ids, saved keys and clicks of the four buttons it replaces. The UP row draws
-- the pad and its widget is the pad's up arrow (its id is the pad's own, named "Gradient direction" for search); every other row is
-- an invisible 1 px button that holds its arrow's declaration and click, so a search hit, a reveal or a script click on any arrow
-- still finds its control, and the pad is the row beside it.
-- spec(env) resolves the pad the four rows share: { title, enabled, reason, invoke, silent, history, lit(), declaration(value, glyph),
-- click(value) } where lit() is { UP = bool, ... }, click(value) the toggle of one direction and history = true makes a click one undo
-- step named by the arrow's glyph (a pad without it records none of its own).
local PAD_W, PAD_H, ARROW_W, ARROW_H, ARROW_STEP = 116, 92, 28, 24, 30
-- A lit arrow fills light (gold under the Forever skin), where the theme's light glyph is lost.
local LIT_GLYPH = { 0.04, 0.06, 0.10, 1 }
local ARROWS = { { "UP", "^", 0, -1 }, { "LEFT", "<", -1, 0 }, { "RIGHT", ">", 1, 0 }, { "DOWN", "v", 0, 1 } }
local ARROW_TIP = "Adds or removes a fade direction; the shade darkens toward this arrow. Directions can be combined, and one always stays on."

-- An arrow button: a pad with history follows each click by the whole-profile undo step the page's pad button records, named by
-- the glyph. The glyph is no searchable name (the UP row names the pad), so the button is not registered for search.
local function ArrowButton(parent, glyph, width, height, click, history)
    local button = M.Theme.Button(parent, glyph, width, height, { history = history, noSearch = true })
    button._msuf2HistoryLabel = glyph
    button:SetScript("OnClick", click)
    return button
end

-- The click the editor allows: its row must be on this scope, enabled, and out of combat; All frames redraws its shared sample.
-- after() runs once the toggle is written.
local function GuardedClick(env, decl, click, Active, Enabled, after)
    return function()
        if not Active() or M.IsConfigCombatLocked() or not Enabled() then return end
        local ui = env.ui
        if ui and ui.scope == "all frames" and ui.sharedSample then ui.sharedSample:RequestRefresh() end
        Specs.RunWrite(decl, click)
        if after then after() end
    end
end

local function DrawPad(row, width, pad, clicks)
    local T = M.Theme
    local frame = T.Panel(row, nil, T.colors.panel2 or { 0.014, 0.038, 0.072, 0.55 }, T.colors.borderSoft)
    frame:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
    frame:SetSize(PAD_W, PAD_H)
    frame.arms, frame.buttons = {}, {}
    for _, arrow in ipairs(ARROWS) do
        local value, glyph = arrow[1], arrow[2]
        local button = ArrowButton(frame, glyph, ARROW_W, ARROW_H, clicks[value], pad.history)
        button:SetPoint("CENTER", frame, "CENTER", arrow[3] * ARROW_STEP, -arrow[4] * ARROW_STEP)
        T.CenterButtonLabel(button)
        M.AddTooltip(button, unpack(Specs.Tip(nil, ARROW_TIP)))
        frame.arms[value] = button
        frame.buttons[#frame.buttons + 1] = button
    end
    local label = T.Font(row, "GameFontHighlightSmall", pad.title, T.colors.text, "control")
    label:SetPoint("LEFT", frame, "RIGHT", 10, 0)
    label:SetJustifyH("LEFT")
    label:SetWidth(math.max(40, width - PAD_W - 14))
    frame.arms.UP._msuf2Title = label
    row:SetHeight(PAD_H + 4)
    return frame
end

-- The pad follows its scope as the 7.0 page does: arrows lit by the saved directions and each one enabled with the gate, the pad
-- dimmed to the 7.0 look while the gate is shut. The up arrow is the row's widget, so its state greys the title and draws "Needs:".
local function SyncPad(frame, decl, pad, Active, Enabled)
    local lit = Active() and Specs.Run(decl, pad.lit) or {}
    local on = Enabled()
    for value, button in pairs(frame.arms) do
        -- An arrow repaints its whole surface on SetActive; one whose direction did not change keeps its paint.
        local want = lit[value] == true
        if (button._msuf2Active or false) ~= want then
            button._msuf2LabelColor = want and LIT_GLYPH or nil
            button:SetActive(want)
        end
        W.SetControlEnabled(button, on)
    end
    frame:SetAlpha(on and 1 or 0.45)
end

-- Every arrow says why it is grey on hover (the 7.0 page's W.SetControlsDisabledReason on its four buttons).
local function WireArrowReasons(frame, decl)
    if not decl.reason then return end
    local function Reason(control) return Specs.Run(decl, decl.reason, control) end
    for _, button in pairs(frame.arms) do W.SetControlDisabledReason(button, Reason) end
end

local function LeadBuild(env, decl, pad)
    return function(ctx, row, width, Active, Enabled)
        local frame
        local function Sync() SyncPad(frame, decl, pad, Active, Enabled) end
        local function AfterClick()
            Sync()
            if row.NotifyStyleEdit then row.NotifyStyleEdit() end
        end
        local clicks = {}
        for _, arrow in ipairs(ARROWS) do
            clicks[arrow[1]] = GuardedClick(env, decl, pad.click(arrow[1]), Active, Enabled, AfterClick)
        end
        frame = DrawPad(row, width, pad, clicks)
        WireArrowReasons(frame, decl)
        local lead = frame.arms.UP
        local declaration = pad.declaration("UP", "^")
        declaration.owner, declaration.action = lead, clicks.UP
        M.ControlSchema.Custom(lead, declaration)
        M.TrackRefresh(ctx, Sync)
        return lead
    end
end

local function StubBuild(env, decl, pad, value, glyph)
    return function(_, row, _, Active, Enabled)
        -- The pad is another row: the whole selection repaints, as a switch with dependents does, to light the new direction.
        local function Repaint() if env.ui then env.ui:RefreshSelection() end end
        local click = GuardedClick(env, decl, pad.click(value), Active, Enabled, Repaint)
        row:SetHeight(1)
        local button = ArrowButton(row, glyph, 1, 1, click, pad.history)
        button:SetPoint("TOPLEFT")
        button:SetAlpha(0)
        button:EnableMouse(false)
        local declaration = pad.declaration(value, glyph)
        declaration.owner, declaration.action = button, click
        return M.ControlSchema.Custom(button, declaration)
    end
end

function Bars.PadRows(keyOf, spec)
    for _, arrow in ipairs(ARROWS) do
        local value, glyph = arrow[1], arrow[2]
        Specs.AddRow(keyOf(value), function(env)
            local pad = spec(env)
            local decl = { kind = "custom", enabled = pad.enabled, invoke = pad.invoke }
            if value == "UP" then
                decl.reason, decl.build = pad.reason, LeadBuild(env, decl, pad)
            else
                decl.build = StubBuild(env, decl, pad, value, glyph)
            end
            return decl
        end)
    end
end

-- The arrows of the health or power gradient pad: a click toggles one fade direction of the scope, keeping one on. rules(GB)
-- returns the pad's gate and reason.
function Bars.GradientArrows(kind, applyReason, rules)
    local function Control(value) return "menu2.opt.bars.global.gradient." .. kind .. ".direction." .. value:lower() end
    Bars.PadRows(function(value) return value == "UP" and Control(value) or "schema:opt_bars:" .. Control(value) end, function(env)
        local GB = M.GlobalBarsParts
        local enabled, reason = rules(GB)
        return { title = "Gradient direction", enabled = enabled, reason = reason, invoke = Bars.Invoker(env.unit), history = true,
            lit = function() return GB.CurrentGradientDirectionsForScope(kind) end,
            declaration = function(value, glyph)
                local meta = GB.Meta("gradient." .. kind .. ".direction." .. value, "action")
                return { id = meta.controlId, meta = meta, kind = "button", labelKey = value == "UP" and "Gradient direction" or glyph,
                    scope = "bars", applyDomain = "bars", setting = GB.GradientDirectionSetting() }
            end,
            click = function(value)
                return function()
                    GB.ToggleGradientDirectionForScope(kind, value)
                    GB.ApplyGradientRuntime(applyReason, kind)
                end
            end }
    end)
end

-- The gloss rows: a strength is stored 0-1 and shown 0-100.
local glossOptions
local function GlossOptions(GB)
    glossOptions = glossOptions or {
        read = function(key, fallback, row)
            local value = GB.BarScopeGet(key, row.percent and 0.5 or fallback)
            return row.percent and GB.floor(GB.max(0, GB.min(1, tonumber(value) or 0.5)) * 100 + 0.5) or value
        end,
        write = function(key, value, row, default)
            if row.percent then value, default = GB.max(0, GB.min(100, value)) / 100, default / 100 end
            GB.BarScopeSet(key, value, row.reason, true, default)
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
        return { kind = kind, switch = kind == "toggle" or nil, dependents = not needs or nil,
            options = GlossOptions(GB), reason = reason,
            row = { kind, key, default, slider and { label, def.range[1], def.range[2], def.range[3] } or { label },
                path = path, reason = applyReason, tip = tip, percent = slider or nil },
            enabled = function()
                if not GB.GradientControlsActive() then return false end
                return not needs or GB.BarScopeGet(needs, false) == true
            end }
    end)
end
