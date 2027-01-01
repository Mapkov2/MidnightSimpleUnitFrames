local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs
local Schema = M.ControlSchema

-- The group indicator, bar and spell rows (7.0 pages gf_indicators, gf_bars, gf_auras) as editor specs: the frame effects (Target
-- Highlight, Focus Highlight, Group Border), Group Number, the role and level options of Status icons, Corner indicators, the 15
-- status parts, the dispel rows of Bars and the Spell indicators part (the selected spell's record, its placed indicator, its health
-- bar effect and the Spell Icon style). Each tuple is the Schema row the page hands Schema.Build ({ kind, key, default, args } plus
-- its named options); a row whose page binder carries its own accessors (scopeValue, selected indicator, dispel command) is declared
-- by that binder (Schema.GroupScopeSpec, the page's selected-field options, the page's command), a spell row by the options the page
-- binds it with (SpellBinding), and a corner record row with the same read and write. The size rows of Group Number and of the
-- status parts are tool rows: the field lives on the group preview, and the page's own row is a hidden button. The corner rows that
-- edit the selected slot's Custom Spell record are the page's controls, greyed until that slot is a Custom Spell, as the spell rows
-- are greyed (not hidden) while their shape is not the selected one. tools/tests/menu_editor_spec_equiv.lua holds each row to the
-- page's control.
local SELECTION_SET = "Resolves a selected field, applies a scale conversion or updates editor selection."
local RECORD_SET = "Edits a composite record with conversion, subtype defaults or dependent channels."
local DISPEL_PREVIEW_SET = "Changes preview or editor selection state through its existing owner."
local ONLY_MINE_SET = "Resolves the currently selected record or text slot at input time."
local WEAKENED_SOUL_DUPLICATES_REASON = "The debuff filter workaround for Weakened Soul cannot hide duplicate icons."
-- A first edit of a registry spell also stores its stock placement and frame effect.
local function SpellDefaults(field)
    return {
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}." .. field,
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.enabled",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.type",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.anchor",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.x",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.y",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.placed.size",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.type",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.color",
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.priority",
    }
end
local ONLY_MINE_COMPANIONS = SpellDefaults("_msufCustomOnlyOwnExplicit")
local LAYER_COMPANIONS = SpellDefaults("onlyOwn")

local GP, Bars, Icons, CustomOwner, P

-- The value lists only these rows offer (they load before the group models, so the lists are built here, not read from them).
local VT = M.ValueTextList
local GROUP_NUMBER_STYLES = VT("PAREN", "(2)", "BRACKET", "[2]", "NONE", "2")
local TARGET_STYLES = VT("BORDER", "Solid border", "GRADIENT", "Soft gradient")
local DISPEL_TRIGGERS = VT("BORDER", "Same as dispel border", "BY_ME", "Dispellable by me",
    "BY_RAID", "Dispellable by group", "DISPEL_TYPE", "Any dispel type")
local DISPEL_SYMBOL_MODES = VT("TOP", "Highest priority only", "ALL", "One per dispel type")
local DISPEL_SYMBOL_GROWTH = VT("RIGHT", "Right", "LEFT", "Left", "UP", "Up", "DOWN", "Down")
local DISPEL_SYMBOL_ANCHORS = VT("TOPLEFT", "Top Left", "TOP", "Top", "TOPRIGHT", "Top Right",
    "LEFT", "Left", "CENTER", "Center", "RIGHT", "Right",
    "BOTTOMLEFT", "Bottom Left", "BOTTOM", "Bottom", "BOTTOMRIGHT", "Bottom Right")
-- A corner Custom Spell slot's "When: Show when missing" needs the Classic scan backend (Game/Classic/Auras), the same fact the
-- custom container reminders key on. A Retail or WoW Forever AuraContainer slot never tells MSUF that its aura is absent, so there
-- the choice is offered disabled with its reason. A stored "missing" stays as it is; the runtime shows such a slot while the aura is up.
local CORNER_MISSING_AVAILABLE = MSUF.Client.IsClassic == true
local cornerModeSource, cornerModeValues
local function CornerModeValues()
    local values = GP.CIModeValues()
    if CORNER_MISSING_AVAILABLE then return values end
    if cornerModeSource ~= values then
        cornerModeSource, cornerModeValues = values, {}
        for i = 1, #values do
            local copy = {}
            for key, value in pairs(values[i]) do copy[key] = value end
            if copy.value == "missing" then copy.disabled = true end
            cornerModeValues[i] = copy
        end
    end
    return cornerModeValues
end

local function PathOf(def) return def.path or "field." .. def[2] end
local function Control(page, path) return ("menu2.%s.group.%s"):format(page, path:lower()) end
local function Group(scope) return scope:sub(4) end

-- The row is on while its master switch (def.on = { key, default }) is, and for a symbol list row while one icon per type is shown.
local function Gate(def)
    local on = def.on
    if not on then return end
    local key, default, allMode = on[1], on[2], def.allMode
    return function(scope)
        local group = Group(scope)
        return GP.Bool(group, key, default) and (not allMode or GP.Val(group, "dispelSymbolMode", "ALL") == "ALL")
    end
end
local function StatusSpecOf(value)
    for _, spec in ipairs(GP.GF_STATUS_ICON_SPECS) do
        if spec.value == value then return spec end
    end
end
-- A row that needs one status indicator on (the role filter of Role Icon, the Level Text and Threat % options). The indicator's
-- switch key is looked up on the first gate check: Threat % exists on some clients only.
local function StatusGate(value)
    local key
    return function(scope)
        key = key or StatusSpecOf(value).enabled
        return GP.Bool(Group(scope), key, false)
    end
end

local function Meta(ctx, path, classification, step)
    local meta = GP.ControlMeta(ctx, path, classification)
    if step then meta.step, meta.roundStep = step, true end
    return meta
end
-- The Schema row of a group control that carries its own get and write (the unit row form, scope "group").
local function Own(ctx, def, meta, accessors)
    local row = { def[1], def[2], def[3], def[4], meta = meta, scope = "group", domain = def.domain or "visual", tip = def.tip }
    for key, value in pairs(accessors) do row[key] = value end
    return row
end

-- A Schema.GroupCommands row of the Bars page (no step on the meta, the number rounds nowhere): the row declares the read and
-- write of the command the page binds it with (Model/MSUF_Menu2_Model_GroupBars.lua).
local function Command(command)
    return function(ctx, def)
        local bound = command(nil, nil, def)
        return Own(ctx, def, Meta(ctx, PathOf(def)), { customSetReason = bound.customSetReason, get = bound.get, write = bound.write })
    end
end
local function DispelPreview(ctx, def, group)
    return Own(ctx, def, Meta(ctx, PathOf(def)), { customSetReason = DISPEL_PREVIEW_SET, get = Bars.DispelPreviewRunning,
        set = function(value) Bars.SetDispelPreview(value, group) end })
end

-- The corner slot the Custom Spell rows edit, and the selected slot's category field.
local function CornerField()
    local slot = GP.CurrentCISlot()
    return "ciSlot" .. slot, GP.CI_SLOT_DEFAULTS[slot] or "none"
end
-- The owner makers below take the row's group (def.own(ctx, def, group)): a row is built for one group, so its reads and writes name it.
-- A slot's own assignment: choosing a category selects that slot for the editor rows.
local function CornerSlot(ctx, def, group)
    local key, default, slot = def[2], def[3], def.slot
    return Own(ctx, def, Meta(ctx, PathOf(def), def.classification), { setting = Schema.GroupKeys(key), customSetReason = SELECTION_SET,
        get = function() return GP.Val(group, key, default) end,
        set = function(value)
            M.SetMenuStateValue("gfCornerSlotSelection", slot)
            GP.Set(group, key, value or "none", "visual")
        end })
end
local function CornerCategory(ctx, def, group)
    return Own(ctx, def, Meta(ctx, PathOf(def), def.classification), { setting = Schema.Record({ "gf_{scope}.ciSlot{selected}" }),
        customSetReason = SELECTION_SET,
        get = function() return GP.Val(group, CornerField()) end,
        set = function(value) GP.Set(group, (CornerField()), value or "none", "visual") end })
end
-- Schema.GroupRecordOptions: the selected slot's Custom Spell record (created on the first write).
local function CornerRecord(ctx, def, group)
    local key, default, channels = def[2], def[3], def.channels
    local function Record(create) return GP.CICustomConfig(group, GP.CurrentCISlot(), create) end
    return Own(ctx, def, Meta(ctx, PathOf(def)), { setting = CustomOwner.setting(def), customSetReason = RECORD_SET,
        companionWrites = CustomOwner.companionWrites, commitOnBlur = def.commitOnBlur,
        get = function()
            local record = Record(false)
            if channels then
                return (record and record[channels[1]]) or default[1], (record and record[channels[2]]) or default[2],
                    (record and record[channels[3]]) or default[3]
            end
            return (record and record[key]) or default
        end,
        set = function(value, green, blue)
            if def.accept and not def.accept(value) then return end
            local record = Record(true)
            if record and channels then record[channels[1]], record[channels[2]], record[channels[3]] = value, green, blue
            elseif record then record[key] = value or default end
            GP.QueueGF(group, "visual")
        end })
end
-- What the picker's cancel puts back: the slot's whole record, as the page's swatch captures it. The row's group names it.
local function CornerColorState(group)
    return {
        captureState = function()
            local key = "ciCustom" .. GP.CurrentCISlot()
            local conf = GP.Conf(group)
            local record = rawget(conf, key)
            local state = { scope = group, conf = conf, key = key, record = record }
            if type(record) == "table" then state.r, state.g, state.b = rawget(record, "r"), rawget(record, "g"), rawget(record, "b") end
            return state
        end,
        restoreState = function(state)
            if GP.Conf(state.scope) ~= state.conf then return end
            local record = state.record
            if type(record) == "table" then record.r, record.g, record.b = state.r, state.g, state.b end
            state.conf[state.key] = record
            GP.QueueGF(state.scope, "visual")
        end,
    }
end

-- A size row the preview edits: the row is a tool that selects its field there (a fresh table, Specs.Resolve fills it in).
local function PreviewTool() return { kind = "tool", open = Specs.OpenPreviewField } end

-- The selected spell's state, as the page's section refresh (SpellSection.Refresh, RefreshStyleState) gates its controls from it.
-- The page hides the controls of a shape that is not selected; the editor lists them greyed by the same state.
local function SpellState(kind)
    local si = P.SpellIndicators(kind)
    local style = type(si.style) == "table" and si.style or {}
    local state = { on = not P.SPELL_INDICATORS_121_PTR_DISABLED and si.enabled == true, multi = si.spec == "multi" }
    local cfg, specKey, auraName = P.CurrentSpellConfig(kind, false)
    state.has = state.on and specKey ~= nil and auraName ~= ""
    local placed, frame = P.PlacedConfig(kind, false), P.FrameEffectConfig(kind, false)
    local iconShape, barShape, timerShape = P.ResolvePlacedSpellIndicatorControlVisibility(placed)
    state.placedOn = state.has and placed and placed.type and placed.type ~= "none"
    state.iconOn, state.barOn = state.placedOn and iconShape, state.placedOn and barShape
    state.timerOn = state.barOn and timerShape
    local effect = frame and frame.type or "none"
    state.frameOn = state.has and effect ~= "none"
    if state.frameOn and type(effect) == "string" then
        effect = effect:lower()
        state.edgeOn = effect == "border" or effect == "glow" or effect == "pulse"
    end
    state.custom = state.has and P.IsCustomBuffEntry(auraName, cfg)
    state.weakened = state.has and P.UsesWeakenedSoulFilter(specKey, auraName, cfg)
    state.blacklistOn = state.has and not (P.CurrentSpellIsExternalDefensive(kind) and P.ExternalAutoBlacklistActive(kind))
        and not state.weakened
    local multiSpec = state.multi and P.CurrentSpellMultiSpec(kind)
    -- shared: a multi-spec list shows its All specs entry, so what it lists applies to every spec (the page's hint says so).
    state.multiOn, state.shared = state.on and state.multi, state.multi and P.IsAllSpecsSpellSpec(multiSpec)
    state.trackedOn = state.multiOn and not state.shared and multiSpec ~= ""
    state.cooldownTextOn, state.swipeOn = state.on and style.showCooldownText ~= false, state.on and style.showCooldownSwipe ~= false
    state.stacksOn, state.durationOn = state.on and style.showStacks ~= false, state.on and style.showDurationBar == true
    return state, specKey
end
-- A gate rule reads one field of the state. SpellInvoke answers it from the state it keeps per (ui, controlRevision, scope, selected
-- spell), so the gate checks of one repaint share one state; a rule run outside SpellInvoke (no editor asks) reads a fresh one.
-- A preview pick can change the aura, multi-spec entry or search spec without a control write. All three are part of the key.
local WHEN = {}
local function When(field)
    local gate = function(scope) return SpellState(Group(scope))[field] and true or false end
    WHEN[gate] = field
    return gate
end
local SPELL_PART = "Spell indicators"
local shown = {}
local function SelectionMoved(kind)
    local aura, multi, inspect = M.gfSpellIndicatorSelection, M.gfSpellMultiSpecSelection, M.gfSpellInspectSpec
    return shown.aura ~= (aura and aura[shown.auraKey]) or shown.multi ~= (multi and multi[kind])
        or shown.inspect ~= (inspect and inspect[kind])
end
local function SpellInvoke(env)
    local group, ui = Specs.GroupInvoker(env.unit), env.ui
    return function(fn, ...)
        local revision = ui and ui.controlRevision
        local field = ui and WHEN[fn]
        if not field then return group(fn, ...) end
        local scope = ...
        if shown.ui ~= ui or shown.revision ~= revision or shown.scope ~= scope or SelectionMoved(shown.kind) then
            local kind = Group(scope)
            local state, specKey = group(SpellState, kind)
            -- Returning to a spec can restore its own aura while the scope still names the previous spec's pick.
            specKey = specKey or P.EffectiveSpellSpec(kind)
            local auraKey = specKey and GP.SpellSelectionKey(kind, specKey) or kind
            shown.state, shown.auraKey = state, auraKey
            -- Building the state can settle defaults or clear the search spec. Record the resulting selection.
            local aura, multi, inspect = M.gfSpellIndicatorSelection, M.gfSpellMultiSpecSelection, M.gfSpellInspectSpec
            shown.ui, shown.revision, shown.scope, shown.kind = ui, revision, scope, kind
            shown.aura, shown.multi, shown.inspect = aura and aura[auraKey], multi and multi[kind], inspect and inspect[kind]
        end
        return shown.state[field] and true or false
    end
end
-- A greyed row's reason line is read right after its gate: it takes the state that gate read while it is still current.
local function CurrentState(kind)
    local ui = shown.ui
    if ui and ui.controlRevision == shown.revision and shown.kind == kind and not SelectionMoved(kind) then return shown.state end
    return SpellState(kind)
end
-- A spell row: the binder options the page binds it with declare it (def.options). The control the editor builds is the widget
-- the row's lifecycle attaches to (the icon scale's drag hooks); a declaration read without a control attaches nothing.
local function SpellBinding(env, def, decl)
    local widget
    decl.group, decl.invoke = nil, SpellInvoke(env)
    decl.beforeBind = function(control)
        widget = control
        if def.beforeBind then def.beforeBind(control, env, decl) end
    end
    decl.spec = function(ctx)
        local row = {}
        for key, value in pairs(def) do row[key] = value end
        local spec, afterBind = def.options.spec(ctx, row, decl.kind, widget)
        if widget and afterBind then afterBind() end
        return spec
    end
end

-- A tuple's declaration. def.scope is a row the page's scopeValue binder declares (a percent slider keeps a fraction: scale,
-- fallback); def.options is a spell row a binder of the page declares; def.own names the maker of a row with its own accessors;
-- every other row is a plain Schema row that Schema.GroupSpec finds the group for. def.tool is a row whose field the preview edits.
local function Decl(env, def)
    if def.tool then return PreviewTool() end
    local decl = { kind = def[1], switch = def.switch, alwaysOn = def.alwaysOn, enabled = def.enabled,
        state = def.state and function() return def.state(Group(env.unit)) end,
        colorLabel = def.colorLabel, reason = def.reason, value = def.allMode and { "Show", "One per dispel type" } or def.value,
        contextKey = def.contextKey, group = true }
    local before = def.beforeBind
    if before then decl.beforeBind = function(control) before(control, env, decl) end end
    if def.own then
        decl.group, decl.row = nil, def.own(env.ctx, def, Group(env.unit))
        -- A spell row with its own accessors (Preview all spells, the selected spell's Layer) takes the repaint's spell state too.
        if WHEN[def.enabled] then decl.invoke = SpellInvoke(env) end
        return decl
    end
    -- The Schema row of the tuple: what Schema.GroupSpec and the page binders read, without the spec's own options (switch, enabled, on).
    local row = { def[1], def[2], def[3], def[4], path = def.path, domain = def.domain, classification = def.classification,
        scale = def.scale, fallback = def.fallback, tip = def.tip }
    decl.row = row
    if def.scope then
        decl.group, decl.spec = nil, function(ctx) return Schema.GroupScopeSpec(ctx, row, decl.kind) end
    elseif def.options then
        SpellBinding(env, def, decl)
    end
    return decl
end
local function AddRows(page, defs)
    for _, def in ipairs(defs) do
        def.enabled = def.enabled or Gate(def)
        Specs.AddRow(Control(page, PathOf(def)), function(env) return Decl(env, def) end)
    end
end

local function IndicatorRows()
    local roleOn, levelOn, threatOn = StatusGate("roleIcon"), StatusGate("levelText"), StatusGate("threatText")
    local number = { "showGroupNumber", false }
    local rows = {
        { "toggle", "targetIndicator", true, { "Target Highlight" }, switch = true, alwaysOn = true },
        { "dropdown", "targetIndicatorStyle", "BORDER", { "Style", TARGET_STYLES }, on = { "targetIndicator", true } },
        { "slider", "targetIndicatorSize", 2, { "Border thickness", 1, 8, 1 }, scope = true, on = { "targetIndicator", true } },
        { "slider", "targetIndicatorLayer", 0, { "Layer (1-30)", 0, 30, 1 }, scope = true, on = { "targetIndicator", true } },
        { "toggle", "showGroupNumber", false, { "Group Number" }, switch = true, alwaysOn = true },
        { "dropdown", "groupNumberStyle", "PAREN", { "Style", GROUP_NUMBER_STYLES }, on = number },
        { "slider", "groupNumberSize", 10, { "Size", 6, 24, 1 }, tool = true },
        { "dropdown", "groupNumberAnchor", "BOTTOMRIGHT", { "Anchor", GP.STATUS_ICON_ANCHORS }, domain = "geometry", on = number },
        { "slider", "groupNumberLayer", 7, { "Layer (1-30)", 1, 30, 1 }, on = number },
        { "toggle", "hlFocusEnabled", true, { "Focus Highlight" }, switch = true, alwaysOn = true },
        { "slider", "hlFocusSize", 2, { "Border thickness", 1, 6, 1 }, on = { "hlFocusEnabled", true } },
        { "toggle", "groupBorderEnabled", false, { "Group Border" }, switch = true, alwaysOn = true },
        { "slider", "groupBorderSize", 1, { "Border thickness", 1, 12, 1 }, on = { "groupBorderEnabled", false } },
        { "slider", "groupBorderPadding", 2, { "Space around", 0, 40, 1 }, on = { "groupBorderEnabled", false } },
        { "toggle", "roleIconShowTank", true, { "Tank" }, enabled = roleOn },
        { "toggle", "roleIconShowHealer", true, { "Healer" }, enabled = roleOn },
        { "toggle", "roleIconShowDPS", true, { "DPS" }, enabled = roleOn },
        { "toggle", "levelTextDifficultyColor", true, { "Color by level difficulty" }, enabled = levelOn,
            tip = Specs.Tip("Color by level difficulty",
                "Red far above your level, white at your level, gray when trivial. Turn off to use the status text color instead.") },
    }
    if MSUF.Client.SupportsThreatText == true then
        rows[#rows + 1] = { "toggle", "threatTextColorCurve", true, { "Color by threat" }, enabled = threatOn,
            tip = Specs.Tip("Color by threat",
                "Green at low threat, yellow at half, pink at 100% when you have aggro. Turn off to use the status text color instead.") }
        rows[#rows + 1] = { "toggle", "threatTextBackground", false, { "Background" }, enabled = threatOn,
            tip = Specs.Tip("Background", "A dark plate behind the number keeps it readable on any bar color, red enemy bars included.") }
    end
    AddRows("gf_indicators", rows)
end

local function CornerRows()
    local on = { "ciEnabled", false }
    local function CustomGroupOn(group)
        if not GP.Bool(group, "ciEnabled", false) then return false end
        local field, fallback = CornerField()
        return GP.Val(group, field, fallback) == "custom"
    end
    local function CustomOn(scope) return CustomGroupOn(Group(scope)) end
    local function SlotName(slot)
        for _, item in ipairs(GP.CI_SLOT_VALUES) do if item.value == slot then return M.Tr(item.text or slot) end end
        return slot
    end
    -- The Custom spell rows edit the slot chosen last in the slot list: a greyed one names that slot and the choice it needs (C8-05).
    local function CustomReason()
        local group = GP.CurrentScope()
        if not GP.Bool(group, "ciEnabled", false) or CustomGroupOn(group) then return nil end
        local custom = "custom"
        for _, item in ipairs(GP.CICategoryValues()) do if item.value == "custom" then custom = item.text or custom end end
        return M.Widgets.SetValueReason(M.Format("%s indicator", SlotName(GP.CurrentCISlot())), custom)()
    end
    -- The slot row above the Custom spell rows edits that same slot: its label names it.
    local function RetitleSlot(control, env)
        M.TrackRefresh(env.ctx, function()
            local title = control._msuf2Title or control._msuf2Label
            if title then M.Theme.SetTranslatedText(title, M.Format("%s indicator (last picked)", SlotName(GP.CurrentCISlot()))) end
        end)
    end
    local rows = {
        { "toggle", "ciEnabled", false, { "Corner Indicators" }, switch = true, alwaysOn = true },
        { "slider", "ciSize", 8, { "Icon size", 4, 24, 1 }, on = on },
        { "slider", "ciAlpha", 1, { "Opacity (%)", 10, 100, 5 }, path = "corner.alpha", scope = true, scale = 100, fallback = 100, on = on },
        { "slider", "ciLayer", 7, { "Layer (1-30)", 1, 30, 1 }, on = on },
        { "dropdown", "category", "none", { "Last picked slot indicator", GP.CICategoryValues }, path = "corner.editor.category",
            own = CornerCategory, on = on, beforeBind = RetitleSlot, tip = Specs.Tip("Last picked slot indicator",
                "Edits the corner slot whose dropdown below you changed last; this label names it. The custom spell rows edit the same slot.") },
        { "textinput", "spells", "", { "Spell IDs (comma-separated)" }, path = "corner.editor.spell_ids", own = CornerRecord,
            commitOnBlur = true, enabled = CustomOn, reason = CustomReason },
        { "dropdown", "mode", "present", { "When", CornerModeValues }, path = "corner.editor.mode", own = CornerRecord,
            accept = function(value) return value ~= "missing" or CORNER_MISSING_AVAILABLE end, enabled = CustomOn, reason = CustomReason },
        { "dropdown", "filter", "HELPFUL|PLAYER", { "Filter", GP.CIFilterValues }, path = "corner.editor.filter", own = CornerRecord,
            enabled = CustomOn, reason = CustomReason },
        { "color", "color", { 0.40, 1.00, 0.40 }, { "Custom spell color" }, path = "corner.editor.color", own = CornerRecord,
            channels = { "r", "g", "b" }, enabled = CustomOn, reason = CustomReason, state = CornerColorState, colorLabel = "Custom spell color",
            contextKey = GP.CurrentCISlot },
    }
    for _, slot in ipairs(GP.CI_SLOT_VALUES) do
        local key = slot.value
        rows[#rows + 1] = { "dropdown", "ciSlot" .. key, GP.CI_SLOT_DEFAULTS[key] or "none",
            { M.Format("%s indicator", M.Tr(slot.text or key)), GP.CICategoryValues }, path = "corner.assignment." .. key,
            own = CornerSlot, slot = key, on = on }
    end
    AddRows("gf_indicators", rows)
end

local function BarRows()
    local overlay, symbol = { "dispelOverlayEnabled", false }, { "dispelSymbolEnabled", false }
    local scopeNumber, dispelTrigger = Command(Bars.ScopeNumberCommand), Command(Bars.DispelTriggerCommand)
    local function PreviewOn(scope) return GP.Bool(Group(scope), overlay[1], overlay[2]) end
    -- The page drops the stand-in tint with the Dispel highlight master (its section refresh) and when the page closes: the editor
    -- does the same (Specs.DispelPreviewLifecycle, shared with the unit Dispel parts).
    local function PreviewLifecycle(control, env) Specs.DispelPreviewLifecycle(control, env, PreviewOn, Bars.StopDispelPreview) end
    AddRows("gf_bars", {
        { "toggle", "debuffStripeEnabled", false, { "Debuff Stripe" }, switch = true, tip = Specs.Tip("Debuff Stripe") },
        { "dropdown", "debuffStripeEdge", "BOTTOM", { "Stripe edge", GP.DEBUFF_STRIPE_EDGES }, on = { "debuffStripeEnabled", false } },
        { "slider", "debuffStripeHeight", 3, { "Stripe height", 1, 8, 1 }, on = { "debuffStripeEnabled", false } },
        { "toggle", "dispelOverlayEnabled", false, { "Dispel highlight" }, switch = true, tip = Specs.Tip("Dispel highlight") },
        { "dropdown", "dispelOverlayTrigger", "BORDER", { "Detects", DISPEL_TRIGGERS }, own = dispelTrigger, on = overlay },
        { "dropdown", "dispelOverlayStyle", "FULL", { "Style", GP.DISPEL_OVERLAY_STYLES }, on = overlay },
        { "toggle", "dispelOverlayOnHealth", true, { "Show on current health only" }, on = overlay },
        { "slider", "dispelOverlayAlpha", 0.35, { "Opacity (%)", 0.05, 1, 0.05 }, own = scopeNumber, on = overlay,
            beforeBind = M.UsePercentInput },
        { "slider", "dispelOverlayLayer", 0, { "Layer (1-30)", 0, 30, 1 }, own = scopeNumber, on = overlay },
        { "toggle", "dispelPreview", nil, { "Preview dispel highlight" }, path = "field.dispelOverlayPreview", domain = "preview",
            own = DispelPreview, enabled = PreviewOn, beforeBind = PreviewLifecycle,
            tip = Specs.Tip("Preview dispel highlight", "Paints a stand-in tint on the Party/Raid frames so the highlight can be judged " ..
                "without a real dispellable debuff. Turns itself off when this page closes.") },
        { "toggle", "dispelSymbolEnabled", false, { "Dispel icon" }, switch = true, tip = Specs.Tip("Dispel icon") },
        { "dropdown", "dispelSymbolStyle", "BLIZZARD", { "Icon set", Bars.DispelSymbolStyles }, on = symbol },
        { "dropdown", "dispelSymbolMode", "ALL", { "Show", DISPEL_SYMBOL_MODES }, on = symbol },
        { "dropdown", "dispelSymbolTrigger", "BORDER", { "Detects", DISPEL_TRIGGERS }, own = dispelTrigger, on = symbol },
        { "dropdown", "dispelSymbolAnchor", "TOPRIGHT", { "Anchor", DISPEL_SYMBOL_ANCHORS }, on = symbol },
        { "slider", "dispelSymbolSize", 12, { "Size", 4, 48, 1 }, own = scopeNumber, on = symbol },
        { "dropdown", "dispelSymbolGrowth", "RIGHT", { "Grow", DISPEL_SYMBOL_GROWTH }, on = symbol, allMode = true },
        { "slider", "dispelSymbolSpacing", 2, { "Spacing", 0, 32, 1 }, own = scopeNumber, on = symbol, allMode = true },
        { "slider", "dispelSymbolAlpha", 1, { "Opacity (%)", 0.05, 1, 0.05 }, own = scopeNumber, on = symbol,
            beforeBind = M.UsePercentInput },
        { "slider", "dispelSymbolLayer", 8, { "Layer (1-30)", 1, 30, 1 }, own = scopeNumber, on = symbol },
    })
end

-- The status indicator rows: one control id serves every indicator, the editor row names the indicator (setting.status). The
-- selected-field binder of the page (Schema.GroupSelectedOptions) reads and writes the selected indicator's own saved field.
local function StatusInvoke(env)
    local group = Specs.GroupInvoker(env.unit)
    local inStatus = M.UnitEditorRows.ScopedInvoker("editorGroupStatus", env.setting.status)
    return function(fn, ...) return group(inStatus, fn, ...) end
end
local function StatusOn(scope) return GP.Bool(Group(scope), GP.CurrentGFStatusSpec().enabled, false) end
local function StatusRows()
    local defs = {
        { "toggle", "enabled", false, { "Enabled" }, switch = true, alwaysOn = true },
        { "dropdown", "anchor", function(spec) return spec.defaultAnchor end, { "Anchor", GP.STATUS_ICON_ANCHORS }, domain = "geometry",
            enabled = StatusOn },
        { "slider", "layer", function(spec) return spec.defaultLayer end, { "Layer (1-30)", 1, 30, 1 }, clamp = true, suffix = "extended",
            enabled = StatusOn },
        { "dropdown", "iconStyle", "DEFAULT", { "Indicator style", Icons.IconPackValues }, get = Icons.CurrentIconStyle, enabled = StatusOn,
            after = GP.RefreshGFPreview, title = Icons.StyleLabel },
        { "dropdown", "customIcon", "", { "Custom icon", Icons.IconAssetValues }, enabled = StatusOn, after = GP.RefreshGFPreview },
    }
    for _, def in ipairs(defs) do
        local id = Control("gf_indicators", "status.selected." .. def[2] .. (def.suffix and "." .. def.suffix or ""))
        Specs.AddRow(id, function(env)
            local row = def
            -- The page retitles the style dropdown for the selected indicator (Role icon style); the declaration keeps the label.
            if def.title then row = { def[1], def[2], def[3], { def.title(env.setting.status), def[4][2] } } end
            local decl = { kind = def[1], row = row, switch = def.switch, alwaysOn = def.alwaysOn, enabled = def.enabled, invoke = StatusInvoke(env) }
            -- The selected indicator's own saved field, as the page's selected-field options (Icons.RowOptions) declare it. The
            -- declaration reads the selected indicator: it is built inside the row's own, as every read and write is.
            decl.spec = function(ctx)
                local field = { def[1], def[2], def[3], def[4], domain = def.domain, clamp = def.clamp, identitySuffix = def.suffix,
                    get = def.get, afterSet = def.after }
                return Specs.Run(decl, Icons.RowOptions.spec, ctx, field, def[1])
            end
            return decl
        end)
    end
    Specs.AddRow(Control("gf_indicators", "status.selected.size"), PreviewTool)
    Specs.AddRow(Control("gf_indicators", "status.selected.reset"), function(env)
        local scope = Group(env.unit)
        return { kind = "button", invoke = StatusInvoke(env), row = { "button", "status.selected.reset", nil, { "Reset selected" } },
            spec = function(ctx)
                local meta = GP.ControlMeta(ctx, "status.selected.reset", "action")
                return { id = meta.controlId, kind = "button", labelKey = "Reset selected", scope = scope, applyDomain = "groupStatus",
                    actionKey = "reset_selected_group_status_icon", meta = meta }
            end,
            action = Icons.ResetSelected }
    end)
end

-- The Layer slider of the selected spell binds its own record table (the spell's, or the section's while no spell is selected).
local function SelectedLayer(ctx, def, group)
    return Own(ctx, def, Meta(ctx, PathOf(def), nil, 1), { customSetReason = RECORD_SET,
        setting = Schema.Record({ "gf_{scope}.spellIndicators.specs.{spec}.{spell}.layer", "gf_{scope}.spellIndicators.layer" }),
        companionWrites = LAYER_COMPANIONS,
        get = function() return tonumber(P.SelectedSpellConfigTable(false).layer) or tonumber(GP.Conf(group).spellIndicators.layer) or def[3] end,
        set = function(value)
            local record, layer = P.SelectedSpellConfigTable(true), math.floor((tonumber(value) or def[3]) + 0.5)
            if record.layer == layer then return end
            record.layer = layer
            GP.QueueGF(group, "visual")
        end })
end

-- Preview all spells is menu state of the shown group (the page's button): it writes no profile setting.
local function PreviewAll(ctx, def)
    return Own(ctx, def, Meta(ctx, PathOf(def), "ephemeral"), { customSetReason = SELECTION_SET, get = P.PreviewAllSpells,
        set = P.SetPreviewAllSpells })
end

local TIP_LINE = { hook = true, titleAsLine = true }
-- The Size slider of the placed indicator reads Height while that indicator is a bar, as the page's section refresh retitles it.
local function RetitleSize(control, env, decl)
    M.TrackRefresh(env.ctx, function()
        local title, bar = control._msuf2Title or control._msuf2Label
        if not title then return end
        Specs.Run(decl, function() bar = select(2, P.ResolvePlacedSpellIndicatorControlVisibility(P.PlacedConfig(Group(env.unit), false))) end)
        M.Theme.SetTranslatedText(title, M.Tr(bar and "Height" or "Size"))
    end)
end
local function SpellRows()
    local anchors, VT, records = P.STATUS_ICON_ANCHORS, P.VT, Schema.GroupRecordOptions
    local commands = Schema.GroupCommands(P.SpellCommands(), P.ControlMeta, P.StepMeta)
    local style, placed = records(P.SpellStyleOwner()), records(P.SpellRecordOwner("placed"))
    local frame, selected = records(P.SpellRecordOwner("frame")), records(P.SpellRecordOwner("selected"))
    local on, has, placedOn, barOn, frameOn = When("on"), When("has"), When("placedOn"), When("barOn"), When("frameOn")
    local cooldownText, swipe, stacks, duration = When("cooldownTextOn"), When("swipeOn"), When("stacksOn"), When("durationOn")
    local W = M.Widgets
    local function State() return CurrentState(GP.CurrentScope()) end
    local function MissingSpell()
        local state = State()
        if state.on and not state.has then return M.Tr("No spells for current spec"), "Spec", "value" end
    end
    local multiReason = W.SetValueReason("Spec", "Multi-Spec", function() return not State().on or State().multi end)
    local trackedReason = W.ReasonChain(multiReason,
        W.SetValueReason("Multi-Spec Entry", "Specific spec", function() return not State().multiOn or State().trackedOn end))
    local customReason = W.SetValueReason("Choose spell", "Custom spell", function() return not State().has or State().custom end)
    local placedReason = W.SetValueReason("Display as", "Not None", function() return not State().has or State().placedOn end)
    local barReason = W.SetValueReason("Display as", "Bar", function() return not State().has or State().barOn end)
    local iconReason = W.SetValueReason("Display as", "Icon", function() return not State().has or State().iconOn end)
    local timerReason = W.ReasonChain(barReason,
        W.TurnOnReason("Show Timer Text", function() return not State().barOn or State().timerOn end))
    local frameReason = W.SetValueReason("Effect", "Not None", function() return not State().has or State().frameOn end)
    local edgeReason = W.SetValueReason("Effect", "Border / Glow / Pulse", function() return not State().has or State().edgeOn end)
    local cooldownReason = W.TurnOnReason("Show Cooldown Text", function() return not State().on or State().cooldownTextOn end)
    local swipeReason = W.TurnOnReason("Show Cooldown Swipe", function() return not State().on or State().swipeOn end)
    local stacksReason = W.TurnOnReason("Show Stack Count", function() return not State().on or State().stacksOn end)
    local durationReason = W.TurnOnReason("Show Duration Bar", function() return not State().on or State().durationOn end)
    local rows = {}
    local function Add(options, prefix, row)
        if options == selected or options == placed or options == frame then
            row.reason = row.reason and W.ReasonChain(MissingSpell, row.reason) or MissingSpell
        end
        row.options, row.path = options, row.path or prefix .. row[2]
        rows[#rows + 1] = row
    end
    -- The Show spell indicators, Spec and multi-spec rows (the page's commands).
    Add(commands, "", { "toggle", "enabled", nil, { "Show spell indicators" }, path = "spell.enabled", switch = true, alwaysOn = true,
        setting = Schema.GroupKeys("spellIndicators.enabled"), enabled = function() return not P.SPELL_INDICATORS_121_PTR_DISABLED end })
    Add(commands, "", { "dropdown", "spec", nil, { "Spec", P.SpellSpecValues }, path = "spell.spec", enabled = on,
        setting = Schema.GroupKeys("spellIndicators.spec") })
    rows[#rows + 1] = { "toggle", "previewAll", false, { "Preview all spells" }, path = "spell.preview_all", own = PreviewAll, enabled = on,
        tip = Specs.Tip("Preview all spells", "On previews every enabled spell of every tracked spec, including spells that only draw "
            .. "a frame effect. Off previews only the selected spell.") }
    Add(commands, "", { "dropdown", "multiSpec", nil, { "Multi-Spec Entry", function() return P.SpellTrackedSpecValues() end },
        path = "spell.multi_spec.selector", classification = "ephemeral", setting = Schema.Record({ "gf_{scope}.spellIndicators" }),
        enabled = When("multiOn"), reason = multiReason })
    Add(commands, "", { "toggle", "tracked", nil, { "Track selected multi spec" }, path = "spell.multi_spec.tracked",
        setting = Schema.Record({ "gf_{scope}.spellIndicators.multiSpecs.{selected}" }), enabled = When("trackedOn"), reason = trackedReason })
    -- Edit Spell: the selected spell's own record. These tuples are built before any group exists, so their reads and writes name the
    -- scope ambiently: every one of them runs inside SpellInvoke, which pins the row's own group (Specs.GroupInvoker).
    Add(selected, "spell.selected.", { "dropdown", "aura", nil, { "Choose spell", function() return P.SpellAuraValues(P.CurrentScope()) end },
        path = "spell.selected_aura", enabled = has, classification = "ephemeral", writeTargets = Schema.Record({ "gf_{scope}.spellIndicators.specs.{spec}" }),
        customSetReason = SELECTION_SET, get = function() return P.CurrentSpellAura(P.CurrentScope()) end,
        set = function(value)
            P.SetCurrentSpellAura(P.CurrentScope(), value)
            GP.RefreshGFPreview()
        end })
    Add(selected, "spell.selected.", { "toggle", "enabled", true, { "Show this spell" }, switch = true, enabled = has })
    Add(selected, "spell.selected.", { "textinput", "spells", "", { "Aura Spell IDs" }, path = "spell.selected.spell_ids",
        commitOnBlur = true, requireRecord = true, accept = P.AcceptSpellIDs, convert = P.SpellIDsText,
        enabled = When("custom"), reason = customReason })
    Add(selected, "spell.selected.", { "toggle", "onlyOwn", true, { "Only show my casts" }, path = "spell.selected.only_mine",
        get = P.OnlyMineGet, customSetReason = ONLY_MINE_SET, companionWrites = ONLY_MINE_COMPANIONS, set = P.OnlyMineSet, enabled = has })
    Add(selected, "spell.selected.", { "toggle", "autoBlacklist", false, { "Hide duplicate Buff icon" }, path = "spell.selected.auto_blacklist",
        uncheckedNil = true, get = P.AutoBlacklistGet, accept = P.AutoBlacklistAccept, enabled = When("blacklistOn"),
        -- A native filter has no setting to link to. Explain it once on hover.
        reason = function(_, linkOnly)
            if not linkOnly and CurrentState(GP.CurrentScope()).weakened then return M.Tr(WEAKENED_SOUL_DUPLICATES_REASON) end
        end,
        tip = Specs.Tip("Hide duplicate Buff icon", "Hides this aura from the regular Buff icons while this spell indicator is enabled. "
            .. "External-defensive Spell Icons follow the active External Defensives container's Auto-blacklist from Buffs setting.",
            { hook = true, titleAsLine = true, labelHit = true, enabled = function(widget) return M.Widgets.DisabledReasonText(widget) == nil end }) })
    Add(selected, "spell.selected.", { "dropdown", "placed", "none", { "Display as", P.PLACED_INDICATOR_TYPES }, subtype = true,
        path = "spell.selected.placed.type", defaults = P.PlacedDefaults, enabled = has })
    Add(selected, "spell.selected.", { "dropdown", "frame", "none", { "Effect", P.FRAME_EFFECT_TYPES }, subtype = true,
        path = "spell.selected.frame.type", defaults = P.FrameDefaults, enabled = has })
    rows[#rows + 1] = { "slider", "layer", 9, { "Layer (1-30)", 1, 30, 1 }, path = "spell.selected.layer", own = SelectedLayer, enabled = on }
    -- Show on Frame: the shape of the placed indicator; the Size slider reads Height for a bar.
    Add(placed, "spell.placed.", { "dropdown", "anchor", "TOPLEFT", { "Anchor", anchors }, enabled = placedOn, reason = placedReason })
    Add(placed, "spell.placed.", { "slider", "size", 18, { "Size", 1, 48, 1 }, enabled = placedOn, reason = placedReason, beforeBind = RetitleSize })
    -- Without a saved bar width the frame draws an older profile's width, else 54.
    Add(placed, "spell.placed.", { "slider", "barWidth", 54, { "Bar width", 8, 120, 1 }, enabled = barOn, reason = barReason,
        get = function()
            local record = P.PlacedConfig(P.CurrentScope(), false)
            return record and (tonumber(record.barWidth) or tonumber(record.width)) or 54
        end })
    -- Each spell has one slot. Only bar fill uses growth, so keep the saved vertical suffix when changing direction.
    local function BarGrowth()
        local record = P.PlacedConfig(P.CurrentScope(), false)
        return tostring(record and record.growth or "RIGHTDOWN"):upper()
    end
    Add(placed, "spell.placed.", { "dropdown", "growth", "RIGHTDOWN",
        { "Growth", VT("RIGHTDOWN", "Left to Right", "LEFTDOWN", "Right to Left") }, enabled = barOn, reason = barReason,
        get = function()
            local growth = BarGrowth()
            return (growth == "LEFTUP" or growth == "LEFTDOWN") and "LEFTDOWN" or "RIGHTDOWN"
        end,
        convert = function(value)
            if value == "LEFTUP" or value == "RIGHTUP" then return value end
            local growth = BarGrowth()
            if growth == "LEFTUP" or growth == "RIGHTUP" then return value == "LEFTDOWN" and "LEFTUP" or "RIGHTUP" end
            return value or "RIGHTDOWN"
        end })
    Add(placed, "spell.placed.", { "dropdown", "iconEffect", "none", { "Icon effect", P.ICON_EFFECT_TYPES }, enabled = When("iconOn"),
        reason = iconReason })
    Add(placed, "spell.placed.", { "toggle", "barSmoothFill", false, { "Smooth fill" }, enabled = barOn, reason = barReason,
        tip = Specs.Tip("Smooth fill", "Uses Blizzard's native StatusBar interpolation when an active aura duration is refreshed. "
            .. "The countdown itself remains C-side.", TIP_LINE) })
    Add(placed, "spell.placed.", { "toggle", "barShowTimer", false, { "Show Timer Text" }, enabled = barOn, reason = barReason })
    Add(placed, "spell.placed.", { "dropdown", "barTimerAnchor", "CENTER", { "Timer anchor", anchors }, enabled = When("timerOn"),
        reason = timerReason })
    Add(placed, "spell.placed.", { "slider", "barTimerX", 0, { "Timer X", -100, 100, 1 }, enabled = When("timerOn"), reason = timerReason })
    Add(placed, "spell.placed.", { "slider", "barTimerY", 0, { "Timer Y", -100, 100, 1 }, enabled = When("timerOn"), reason = timerReason })
    -- Highlight Health Bar.
    Add(frame, "spell.frame.", { "slider", "priority", 5, { "Priority", 1, 10, 1 }, enabled = frameOn, reason = frameReason,
        tip = Specs.Tip("Priority", "On the same effect layer and frame strata, 1 has the highest priority and 10 the lowest.", TIP_LINE) })
    Add(frame, "spell.frame.", { "slider", "alpha", 25, { "Tint opacity (%)", 5, 100, 5 }, get = P.FrameAlphaGet, convert = P.FrameAlphaConvert,
        afterWrite = P.FrameAlphaAfterWrite, enabled = frameOn, reason = frameReason })
    Add(frame, "spell.frame.", { "slider", "thickness", 2, { "Border / Glow Thickness", 1, 8, 1 }, enabled = When("edgeOn"), reason = edgeReason })
    Add(frame, "spell.frame.", { "slider", "layer", 0, { "Effect layer (1-30)", 0, 30, 1 }, enabled = frameOn, reason = frameReason })
    -- Spell Icon Style: the style table of the group.
    Add(style, "spell.style.", { "slider", "iconZoom", 100, { "Icon zoom (%)", 100, 200, 1 }, path = "spell.icon_zoom", enabled = on,
        setting = Schema.GroupKeys("spellIndicators.iconZoom"), source = P.SpellIndicators })
    Add(style, "spell.style.", { "slider", "iconScale", 100, { "Icon scale (%)", 20, 300, 1 }, path = "spell.icon_scale", enabled = on,
        setting = Schema.GroupKeys("spellIndicators.iconScale"), lifecycle = P.IconScaleLifecycle })
    Add(style, "spell.style.", { "slider", "alpha", 100, { "Opacity", 10, 100, 5 }, get = P.StyleAlphaGet, convert = P.StyleAlphaConvert, enabled = on })
    Add(style, "spell.style.", { "toggle", "showTooltip", true, { "Show Tooltip" }, enabled = on,
        tip = Specs.Tip("Spell Icon tooltip", "Controls native Aura tooltips for Spell Icons only.") })
    Add(style, "spell.style.", { "toggle", "showCooldownText", true, { "Show Cooldown Text" }, enabled = on })
    Add(style, "spell.style.", { "toggle", "showCooldownSwipe", true, { "Show Cooldown Swipe" }, enabled = on })
    Add(style, "spell.style.", { "slider", "cooldownSize", 8, { "Cooldown text size", 6, 24, 1 }, enabled = cooldownText, reason = cooldownReason })
    Add(style, "spell.style.", { "dropdown", "cooldownAnchor", "CENTER", { "Cooldown anchor", anchors }, enabled = cooldownText,
        reason = cooldownReason })
    Add(style, "spell.style.", { "slider", "cooldownX", 0, { "Cooldown X", -40, 40, 1 }, enabled = cooldownText, reason = cooldownReason })
    Add(style, "spell.style.", { "slider", "cooldownY", 0, { "Cooldown Y", -40, 40, 1 }, enabled = cooldownText, reason = cooldownReason })
    Add(style, "spell.style.", { "dropdown", "cooldownSwipeReverse", "NORMAL", { "Swipe direction", VT("NORMAL", "Normal", "REVERSE", "Reverse") },
        get = P.SwipeDirectionGet, convert = P.SwipeDirectionConvert, enabled = swipe, reason = swipeReason })
    Add(style, "spell.style.", { "slider", "cooldownDecimalSeconds", 3, { "Show decimals below (seconds)", 0, 30, 1 }, enabled = cooldownText,
        reason = cooldownReason, tip = Specs.Tip("Cooldown text format", "Below this value, remaining whole seconds may show one decimal place. "
            .. "Set 0 for whole seconds only.") })
    Add(style, "spell.style.", { "toggle", "showStacks", true, { "Show Stack Count" }, enabled = on })
    Add(style, "spell.style.", { "slider", "stackSize", 10, { "Stack text size", 6, 24, 1 }, enabled = stacks, reason = stacksReason })
    Add(style, "spell.style.", { "dropdown", "stackAnchor", "BOTTOMRIGHT", { "Stack anchor", anchors }, enabled = stacks, reason = stacksReason })
    Add(style, "spell.style.", { "slider", "stackX", 0, { "Stack X", -40, 40, 1 }, enabled = stacks, reason = stacksReason })
    Add(style, "spell.style.", { "slider", "stackY", 0, { "Stack Y", -40, 40, 1 }, enabled = stacks, reason = stacksReason })
    Add(style, "spell.style.", { "toggle", "showDurationBar", false, { "Show Duration Bar" }, enabled = on })
    Add(style, "spell.style.", { "slider", "durationBarHeight", 2, { "Height", 1, 16, 1 }, enabled = duration, reason = durationReason })
    Add(style, "spell.style.", { "dropdown", "durationBarDisplay", "BAR_ONLY", { "Display", VT("BAR_ONLY", "Bar Only", "OVERLAY", "Icon + Bar") },
        enabled = duration, reason = durationReason })
    Add(style, "spell.style.", { "dropdown", "durationBarPosition", "BOTTOM", { "Position", VT("BOTTOM", "Bottom", "TOP", "Top") },
        enabled = duration, reason = durationReason })
    Add(style, "spell.style.", { "dropdown", "durationBarDirection", "REMAINING", { "Fill mode", VT("REMAINING", "Remaining", "ELAPSED", "Elapsed") },
        enabled = duration, reason = durationReason })
    AddRows("gf_auras", rows)
    -- The two color painters (SpellExtras) wait for the same spell and shape as the placed and frame rows.
    return W.ReasonChain(MissingSpell, placedReason), W.ReasonChain(MissingSpell, frameReason)
end

-- The selected spell's color and the health bar highlight color: the page's context-color shortcuts, a painter button each. The
-- targets read inside the row's group, as every read and write of the row does.
local function Painter(path, label, options, record, enabled, reason)
    Specs.AddRow(Control("gf_auras", path), function(env)
        local decl = { kind = "button", colorLabel = label, enabled = enabled, reason = reason, invoke = SpellInvoke(env) }
        local painter = {}
        for key, value in pairs(options()) do painter[key] = value end
        local targets = painter.getTargets
        painter.getTargets = function() return Specs.Run(decl, targets) end
        decl.painter = painter
        decl.spec = function(ctx)
            local meta = GP.ControlMeta(ctx, path, "action")
            return { id = meta.controlId, kind = "color", labelKey = label, scope = "group", applyDomain = "contextColors", meta = meta,
                setting = Schema.Record({ record }) }
        end
        return decl
    end)
end

-- The rows of the aura workspace the Spell indicators part lists: the container and tool selectors. They choose what the Auras
-- parts edit, so the row opens the part of that lane.
local SEGMENTS = {
    ["group-workspace.container-selector"] = "Auras", ["group-workspace.lane.buff.tool-selector"] = "Buffs",
    ["group-workspace.lane.debuff.tool-selector"] = "Debuffs", ["group-workspace.lane.externals.tool-selector"] = "Externals",
}
-- The spell tiles of the Spell indicators part: the page's own grid (SpellTileGrid) in a row, with its tiles, the drag to reorder or to
-- place on the preview, and the add tile. The grid's own label and hint sit above it, so the row keeps TILE_TOP for them. The grid reads
-- and writes inside the row's group; a click or a drop repaints the part as every group row does (AfterWrite), and the row grows with
-- the tile rows. Only the Spell indicators part paints it: the grid saves the shown spec's defaults when it repaints.
local TILE_TOP, GRID_ACTIONS = 54, { "OnEnter", "OnLeave", "OnDragStart", "OnDragStop", "OnMouseUp", "Refresh" }
-- A drag or a click needs the row enabled (and no combat lock); a drop or a click repaints the part once it is done.
local GUARDED, REPAINTS = { OnDragStart = true, OnMouseUp = true }, { OnDragStop = true, OnMouseUp = true }
-- The left click the grid takes as a pick: not the add tile, and not the release the grid drops (a drag's end, a suppressed click).
local function Selects(tile, button)
    return button == "LeftButton" and not (tile._isAddTile or tile._dragged or tile._suppressNextClick)
end
local function TileGrid()
    local indicatorsOn = When("on")
    Specs.AddRow(Control("gf_auras", "spell.tile.slot.1"), function(env)
        local ui, setting = env.ui, env.setting
        local decl = { kind = "custom", alwaysOn = true, invoke = SpellInvoke(env) }
        decl.build = function(ctx, row, width, _, Enabled)
            local function Settle() ui.mod.adapter.AfterWrite(ui, setting) end
            local Grid = P.SpellTileGrid
            local grid = Grid.New(ctx, row, 0, -TILE_TOP, width, Settle)
            for _, name in ipairs(GRID_ACTIONS) do
                local method, guarded, repaints = Grid[name], GUARDED[name], REPAINTS[name]
                grid[name] = function(self, ...)
                    if guarded and not (Enabled() and not M.IsConfigCombatLocked()) then return end
                    -- "Click: edit": the click that selects a spell opens the card that edits it. The grid picks nothing while the
                    -- indicators are off.
                    if name == "OnMouseUp" and Selects(...) and Specs.Run(decl, indicatorsOn, env.unit) then
                        local open = ui.currentRows.openDetails
                        if not open["Edit Spell"] then
                            open["Edit Spell"] = true
                            -- A tall spell grid can push the entire editor below the viewport.
                            for _, field in ipairs(ui.partByKey[SPELL_PART].settings) do
                                if field.control == "menu2.gf_auras.group.spell.selected.layer" then ui.revealSetting = field.key break end
                            end
                        end
                    end
                    local rows = Specs.Run(decl, method, self, ...)
                    if repaints then Settle() end
                    return rows
                end
            end
            M.TrackRefresh(ctx, function()
                if ui.inspectedKey ~= SPELL_PART then return end
                grid:Refresh()
                row:SetHeight(TILE_TOP + grid.frame:GetHeight() + 4)
            end)
            return Schema.Custom(grid.frame, { id = setting.control, kind = "button", labelKey = setting.label, scope = "group",
                applyDomain = "visual", meta = GP.ControlMeta(ctx, "spell.tile.slot.1", "action"),
                setting = Schema.Record({ "gf_{scope}.spellIndicators" }) })
        end
        return decl
    end)
end
-- A hint line of the Spell Icons page as a row of its card: wrapped text that saves nothing. While shown says no, the row closes.
local function Note(tail, Text, shown)
    Specs.AddRow(Control("gf_auras", "spell.note." .. tail), function(env)
        local decl = { kind = "custom", alwaysOn = true, invoke = SpellInvoke(env) }
        decl.build = function(ctx, row, width)
            local line = CreateFrame("Frame", nil, row)
            line:SetAllPoints(row)
            local text = M.Widgets.Text(line, Text(), 0, -2, width)
            text:SetWordWrap(true)
            M.TrackRefresh(ctx, function()
                local on = not shown or Specs.Run(decl, shown, env.unit)
                line:SetShown(on)
                row:SetHeight(on and text:GetStringHeight() + 6 or 1)
            end)
            return Schema.Custom(line, { id = env.setting.control, kind = "text", labelKey = env.setting.label, scope = "group",
                applyDomain = "menuState", ephemeralReason = "A hint line of the Spell Icons page; it saves nothing." })
        end
        return decl
    end)
end

local function SpellExtras(placedReason, frameReason)
    TileGrid()
    Note("shared", function() return "Shared entries apply to every spec." end, When("shared"))
    Note("icon_skin", function() return M.Format("%s - %s", M.NavPath("auras3_buffs"), M.Tr("Icon Skin")) end)
    Painter("spell.selected.color", "Selected Spell Color", P.SpellColorOptions, "gf_{scope}.spellIndicators.specs.{spec}.{spell}.color",
        When("placedOn"), placedReason)
    Painter("spell.frame.color", "Health bar highlight color", P.FrameColorOptions,
        "gf_{scope}.spellIndicators.specs.{spec}.{spell}.frame.color", When("frameOn"), frameReason)
    for tail, part in pairs(SEGMENTS) do
        Specs.AddRow("menu2.gf_auras.auras." .. tail, function()
            return { kind = "tool", open = function(ui) return ui:SelectPart(part, true) end }
        end)
    end
    -- Animate new icons is the shared Mainline switch of the Global Aura Appearance, shown here beside the style of the Spell Icons:
    -- greyed, with the link to its home in Frame Defaults (UX12 C8-04).
    if MSUF.Client.Family == "Mainline" then
        local home = Specs.SetInFrameDefaults("Animate new icons")
        Specs.AddRow("menu2.gf_auras.auras.spell.style.animate-new-icons", function(env)
            local model, setting = MSUF.MSUF_Auras3.MenuModel, "auras3.shared.animateNewIcons"
            return { kind = "toggle", enabled = Specs.Never, reason = home, row = M.AurasPage.PrepareRow({ "toggle", nil, nil, { "Animate new icons" },
                tip = Specs.Tip("Animate new icons", "New icons fade in. This setting applies to Unit Frames and Group Frames.", Specs.TipOpts.aura),
                get = function() return model.ReadSharedBool("animateNewIcons", false) end,
                set = function(value)
                    model.WriteSharedBool("animateNewIcons", value == true)
                    M.AuraControls.RequestAuraRuntime("shared", "AURAS3_NEW_ICON_ANIMATION")
                    M.AurasParts.ApplyService.Flush()
                    P.RefreshSpellPreviewOnly(Group(env.unit))
                end,
                meta = M.AuraControls.AuraControlMeta(env.ctx, "spell.style.animate-new-icons", nil, { settingKey = setting, setting = setting }) }) }
        end)
    end
end

Specs.Late(function()
    GP, Bars, Icons, P = M.GroupPage, M.GroupBarsParts, M.GroupIndicatorsParts.StatusIcons, M.GroupIndicatorsParts
    CustomOwner = { recordPath = "ciCustom{selected}.", scope = GP.CurrentScope, companionWrites = { "gf_{scope}.ciCustom{selected}" } }
    Schema.GroupRecordOptions(CustomOwner)
    IndicatorRows()
    CornerRows()
    BarRows()
    StatusRows()
    SpellExtras(SpellRows())
end, { rows = { "menu2.gf_auras.auras", "menu2.gf_auras.group", "menu2.gf_bars.group", "menu2.gf_indicators.group" } })
