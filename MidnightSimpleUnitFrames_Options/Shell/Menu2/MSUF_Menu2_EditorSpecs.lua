local _, MSUF = ...
local M = MSUF.MSUF2
local Schema = M.ControlSchema

-- Editor-owned control specs. A spec is the declaration of one setting row. A row spec resolves to the Schema row the
-- editor passes to Schema.Build: it creates that control with the widget factory and binds it with Schema.Bind, so the
-- widget, its read, its write contract and its undo step are the editor's own. A presence spec answers a list switch
-- (on, enabled, write) straight from the saved key. Every setting the editors list has a row spec.
local Specs = { rows = {}, presence = {}, palettes = {}, access = {}, rowAccess = {} }
M.EditorSpecs = Specs

local function PageUnit(setting) return setting.page and setting.page:match("^uf_(%a+)$") end
-- A unit page or a group page (gf_layout, gf_bars, ...) belongs to one frame; every other page is shared. The Priority
-- Frames page has no frame switch to wait for.
local function SharedPage(setting) return not setting.page:find("^[ug]f_") or setting.page == "gf_priority" end

function Specs.AddRow(key, resolve) Specs.rows[key] = resolve end
-- A group row reads and writes the group its scope names ("gf_party"): the page code finds it through M.editorGroupScope.
-- "gf_priority" is no group and clears it.
function Specs.GroupInvoker(scope)
    return M.UnitEditorRows.ScopedInvoker("editorGroupScope", scope ~= "gf_priority" and scope:sub(4) or nil)
end
-- The spec's declaration for env.setting. A row of a shared page gates on its own scope only: a unit frame that is off
-- (Focus target by default) never greys it. A row of a unit or group page gates on its frame; a group page row runs in its group.
function Specs.Resolve(resolve, env)
    local decl = resolve(env)
    local setting = env.setting
    if decl.alwaysOn == nil and SharedPage(setting) then decl.alwaysOn = true end
    -- A unit's or a group's own scope waits for its frame whatever page a row comes from: the frame switch (decl.frameSwitch) is the
    -- only row a turned-off frame leaves live (owner 2026-12-06), bar the one that sets what the frame does not own (decl.outsideFrame).
    -- All frames has no frame; a caller that names no scope keeps the spec's word.
    if env.scope and env.scope ~= "all frames" then decl.alwaysOn = decl.frameSwitch or decl.outsideFrame or setting.outsideFrame end
    if not decl.invoke and setting.page:find("^gf_") then decl.invoke = Specs.GroupInvoker(env.unit) end
    if setting.page == "gf_auras" then
        decl.invokeWrite = M.AuraGroupSettings.EditorWrite(env.unit:sub(4), decl.invokeWrite or decl.invoke)
    end
    -- An All frames global a frame can own: frames that own its old value follow the new one (same undo step).
    if env.scope == "all frames" and M.FrameDefaultsOwn.Global(setting.savedKey) then
        decl.invokeWrite = M.FrameDefaultsOwn.GlobalWrite(setting.savedKey, decl.invokeWrite or decl.invoke)
    end
    return decl
end
-- A spec that reads a table a later-loaded module owns registers itself when a lookup first asks for its family: the first two
-- or three segments of the key ("unit.castbar", "menu2.opt.bars"). The block names the families it adds rows to and those it
-- adds or changes presence specs of: Specs.Late(register, { rows = { "menu2.opt.bars" }, presence = { ... } }). Each
-- block runs once, whichever of its families asks first; a family nothing asks for never runs.
local late = { rows = {}, presence = {} }
-- How many families of each kind still wait under a two-segment key prefix: a lookup whose prefix has none (once the page's
-- families ran, nearly all of them) costs one match.
local waiting = { rows = {}, presence = {} }
local function Prefix(family) return family:match("^[^.]+%.[^.]+") end
function Specs.Late(register, families)
    local block = { register = register, families = families }
    for kind, byFamily in pairs(late) do
        for _, family in ipairs(families[kind] or {}) do
            if not byFamily[family] then
                byFamily[family] = {}
                local prefix = Prefix(family)
                waiting[kind][prefix] = (waiting[kind][prefix] or 0) + 1
            end
            table.insert(byFamily[family], block)
        end
    end
end
local function RunBlock(block)
    local register = block.register
    if not register then return end
    block.register = nil
    register()
end
local function RunFamily(kind, family)
    local byFamily = late[kind]
    local blocks = byFamily[family]
    if not blocks then return end
    byFamily[family] = nil
    local prefix = Prefix(family)
    local count = waiting[kind][prefix] - 1
    waiting[kind][prefix] = count > 0 and count or nil
    for _, block in ipairs(blocks) do RunBlock(block) end
end
-- Specs are addressed by the control id below the unit page prefix: a unit page's key drops "menu2.uf_<unit>.", a row of any
-- other page (shared or group) keeps its whole control id. Several settings share one control (status switches, aura lanes,
-- texture layers); their spec key adds the preparation value after "\031". A lookup tries that key first and then the bare
-- control id.
local function Find(list, setting, kind)
    local key = setting.control:gsub("^menu2%.uf_%a+%.", "")
    -- A family can acquire another late block even after this exact row was registered.
    local prefix = Prefix(key)
    if waiting[kind][prefix] then
        RunFamily(kind, prefix)
        RunFamily(kind, key:match("^[^.]+%.[^.]+%.[^.]+"))
    end
    local value = setting.prepareValue
    return value and value ~= "" and list[key .. "\031" .. value] or list[key]
end
function Specs.AddPresence(key, spec) Specs.presence[key] = spec end
-- A part's colors palette (the ::: button of a part header), keyed by the part: resolve(env) returns the
-- context-color options the 7.0 page hands to W.AttachContextColor*, so the header opens without building that page.
function Specs.AddPalette(key, resolve) Specs.palettes[key] = resolve end
function Specs.Palette(part) return Specs.palettes[part.key] end

-- A row whose reads and writes run inside a scope the page sets while it builds (an aura view, a bars scope, a
-- text slot) names that scope as decl.invoke(fn, ...); everything the editor asks of the row goes through it.
-- A scope that differs for a write (the aura view marks its writes) names decl.invokeWrite as well.
function Specs.Run(decl, fn, ...)
    if decl.invoke then return decl.invoke(fn, ...) end
    return fn(...)
end
function Specs.RunWrite(decl, fn, ...)
    local invoke = decl.invokeWrite or decl.invoke
    if invoke then return invoke(fn, ...) end
    return fn(...)
end
-- The declaration of a Schema row. group = true is a row the group page binds with Schema.GroupBinding (no own get, write or
-- meta; the group is found when it reads or writes). Every other row, a group row with its own get and write included, binds
-- as a unit row.
local function Declare(ctx, row, kind, group)
    return (group and Schema.GroupSpec or Schema.UnitSpec)(ctx, row, kind)
end
-- The declaration a value row binds: the row's own Schema declaration, or decl.spec(ctx) for a family whose page
-- builds that table itself (the bars rows, the aura rows).
function Specs.Declaration(ctx, decl)
    if decl.spec then return decl.spec(ctx) end
    return Declare(ctx, decl.row, decl.kind, decl.group)
end
-- Is the scope's frame on. A unit's switch is read live, and the read is two lookups.
-- A group's switch only the menu writes, so it is read once per editor refresh (ui.controlRevision) and shared by the rows, which
-- every row of the scope asks now. All frames and the Priority Frames page have no frame switch to wait for.
function Specs.FrameOn(scope, ui)
    if scope == "all frames" or scope == "gf_priority" then return true end
    local group = scope:match("^gf_(.+)$")
    if not group then return M.UnitPage.FrameEnabled(scope) end
    local revision = ui and ui.controlRevision or 0
    if ui and ui.frameGateRevision == revision and ui.frameGateScope == scope then return ui.frameGateOn end
    local on = M.GroupPage.Bool(group, "enabled", false)
    if ui then ui.frameGateRevision, ui.frameGateScope, ui.frameGateOn = revision, scope, on end
    return on
end
function Specs.FrameReason(scope)
    if scope:find("^gf_") then return M.GroupPage.FrameDisabledReason() end
    return M.UnitPage.FrameDisabledReason(scope)
end
-- The frame gate and the row's own rule: may this row be edited now (the frame is on, decl.enabled holds). frameOn: the caller
-- has just read this scope's frame as on (a palette asks once for all its colors, not once per color).
function Specs.Gate(decl, scope, ui, frameOn)
    if not (frameOn or decl.alwaysOn) and not Specs.FrameOn(scope, ui) then return false end
    return not decl.enabled or Specs.Run(decl, decl.enabled, scope)
end

-- A spec serves an editor scope with the rows that scope lists: its unit's own page (a group's own pages), the rows of a
-- shared page (bars, fonts, castbar, colors, auras) its parts borrow, and the rows a sibling unit's page lists there
-- (Focus lists the Focus Target switch in its Whole frame part; All frames lists the Cooldown Manager anchor and the Midnight
-- style switch of whichever of arena, boss or pet the client builds; Target of Target lists the target page's inline text rows).
local LISTS_SIBLING = { focus = { focustarget = true }, targettarget = { target = true },
    ["all frames"] = { arena = true, boss = true, pet = true } }
local NO_SIBLINGS = {}
local function Own(setting, scope)
    local unit = PageUnit(setting)
    return unit == nil or unit == scope or (LISTS_SIBLING[scope] or NO_SIBLINGS)[unit] == true
end
-- The unit a row's spec builds for: its own page's, which a sibling's listed row keeps; All frames edits the shared record.
function Specs.UnitOf(setting, scope) return PageUnit(setting) or scope == "all frames" and "shared" or scope end
-- The scope an editor resolves a setting's spec for: the unit editor's own, "gf_<group>" in the group editor.
function Specs.ScopeOf(ui, setting)
    local adapter = ui.mod.adapter
    return adapter.SpecScope and adapter.SpecScope(ui, setting) or ui.scope
end
function Specs.Row(setting, scope)
    if Own(setting, scope) then return Find(Specs.rows, setting, "rows") end
end
function Specs.PresenceFor(setting, scope)
    if Own(setting, scope) then return Find(Specs.presence, setting, "presence") end
end
-- A row that can never apply on a scope is no row there (N12), and the border test switch under it goes with it: the boss target
-- border is one setting for all boss frames (Frame Defaults; Boss sets it as its Highlight style), the group threat roles drive
-- group frames only, and only Target and Focus show the purge border. The aggro border is not drawn on Target of Target, Focus Target
-- and Arena, the dispel border has no aura sensor on Target of Target, Focus Target and Pet Target, and a frame with neither has no
-- highlight border to size or to rank. WoW Classic keeps 3D portraits in every fight, so the
-- instanced-combat switch exists on Retail clients only. Pet Target has no Blizzard frame to keep, so it has no Force Blizzard frame row.
local UNIT_SCOPES = M.KeySetFromWords "player target targettarget focus focustarget pet pettarget boss arena"
-- The units of MSUF_UF_Elements_Borders' IsAggroBorderUnit (menu_editor_border_test_smoke.lua holds the two together).
local AGGRO_UNITS = M.KeySetFromWords "player target focus pet pettarget boss"
local function ShowsAggro(scope) return not UNIT_SCOPES[scope] or AGGRO_UNITS[scope] == true end
local function ShowsDispel(scope, dispel) return dispel end
local function ShowsHighlight(scope, dispel) return dispel or ShowsAggro(scope) end
local ONLY_ON = {
    ["menu2.uf_pettarget.unit.basics.force_blizzard_frame"] = function() return false end,
    ["menu2.gf_layout.group.portrait.portraitmodelinstancecombat"] = function() return MSUF.Client.IsRetail == true end,
    ["menu2.opt.bars.global.highlight.boss.target.mode"] = function(scope) return scope == "all frames" end,
    ["menu2.opt.bars.global.highlight.aggro.roles"] = function(scope) return not UNIT_SCOPES[scope] end,
    ["menu2.opt.bars.global.highlight.border.mode.aggro.outline.mode"] = ShowsAggro,
    ["menu2.opt.bars.global.highlight.border.mode.dispel.outline.mode"] = ShowsDispel,
    ["menu2.opt.bars.global.highlight.dispel.trigger"] = ShowsDispel,
    ["menu2.opt.bars.global.highlight.dispel.show.on"] = ShowsDispel,
    ["menu2.opt.bars.global.highlight.border.thickness"] = ShowsHighlight,
    ["menu2.opt.bars.global.highlight.priority.enabled"] = ShowsHighlight,
    ["menu2.opt.bars.global.highlight.priority.order.order"] = ShowsHighlight,
    ["menu2.opt.bars.global.highlight.border.mode.purge.outline.mode"] = function(scope)
        return scope == "all frames" or scope == "target" or scope == "focus"
    end,
}
-- The controls a scope never lists, as a set: the parts list tests each catalog row with one lookup. The shared rows that moved
-- from All frames to a frame page (EditorRoutes.MovedFromAllFrames) are no row of All frames.
function Specs.HiddenOn(scope)
    local hidden = {}
    local dispel = not UNIT_SCOPES[scope] or M.GlobalBarsParts.UnitFrameAuraScopeUnits(scope) ~= nil
    for control, only in pairs(ONLY_ON) do
        if not only(scope, dispel) then hidden[control] = true end
    end
    if scope == "all frames" then
        for control in pairs(M.EditorRoutes.MovedFromAllFrames) do hidden[control] = true end
    end
    return hidden
end
-- N7: a row whose one home is a Frame Defaults switch greys elsewhere and links there; the row line reads "Set in Frame Defaults ›"
-- (UnitEditorRows.NeedsText, marker "home"). label is that switch as Frame Defaults lists it.
function Specs.SetInFrameDefaults(label)
    return function() return M.Format("Set in %s ›", M.Tr("All frames")), label, "home" end
end
-- The enabled rule of such a row: it never changes here.
function Specs.Never() return false end

-- The frame an editor scope names, translated, as the inspector title shows it; nil for a scope without a label.
function Specs.ScopeLabel(mod, scope)
    local labels = mod and mod.spec.scopeLabels
    local label = labels and labels[scope]
    return label and M.Tr(label) or nil
end
-- A spec scope is a unit editor scope or "gf_<group>".
local function ScopePlace(scope)
    local group = scope:match("^gf_(.+)$")
    return Specs.ScopeLabel(M.EditorShell.Module(group and "groupframes" or "unitframes"), group or scope)
end
-- write() is a click on the page switch: one undo step sourced like the page control's and labelled as its change
-- (a switch reads On or Off, a number as it is; another value only names the setting, never a saved key).
local function WriteStep(entry, scope)
    -- A preview can name its exact element while keeping the row's command, source and history scope.
    return function(value, step)
        local label, command = M.Tr(entry.declaration.labelKey), entry.command
        local function Shown(v)
            return type(v) == "boolean" and M.Tr(v and "On" or "Off") or type(v) == "number" and v or nil
        end
        if not step then step = M.HistoryStepLabel(function() return ScopePlace(scope) end, label, Shown(value), nil, Shown(entry.get())) end
        local historyScope
        if command.historyScope ~= false then
            if command.historyScope == "@group" then
                historyScope = type(scope) == "string" and scope:sub(1, 3) == "gf_" and scope
                    or ("gf_" .. tostring(M.GroupPage and M.GroupPage.CurrentScope and M.GroupPage.CurrentScope() or M.gfScope or "party"))
            else
                historyScope = command.historyScope or command.settingKey
            end
            if type(historyScope) ~= "string" or historyScope == "" then historyScope = nil end
        end
        return M.CaptureHistory(step, command.sourceFn(label), function() return entry.set(value) end, historyScope)
    end
end

-- The declaration, read and write of a presence switch without its widget: the same Schema row the page
-- binds, resolved once per setting and scope. A setting with no presence spec answers from its row spec (RowAccess); nil when
-- neither carries a saved value.
function Specs.Access(setting, scope)
    local spec = Specs.PresenceFor(setting, scope)
    if not spec then return Specs.RowAccess(setting, scope) end
    if not spec.row then return spec.fromRow and Specs.RowAccess(setting, scope) or nil end
    local byScope = Specs.access[setting]
    if not byScope then byScope = {} Specs.access[setting] = byScope end
    local entry = byScope[scope]
    if not entry then
        local ctx = { key = setting.page, refreshers = {} }
        local row, kind = spec.row(ctx, Specs.UnitOf(setting, scope))
        local declaration = Declare(ctx, row, kind, spec.group)
        local get, set = Schema.Access(declaration)
        entry = { ctx = ctx, kind = kind, declaration = declaration, get = get, set = set }
        entry.command = M.NewCommandAction(ctx, { _msuf2ControlKind = kind }, kind, get, set, declaration.meta)
        entry.write = WriteStep(entry, scope)
        byScope[scope] = entry
    end
    return entry
end

-- A list switch carries the command and declaration its page control carries (history, parity, search).
function Specs.BindPresence(setting, scope, check, Active)
    local access = Specs.Access(setting, scope)
    if not access then return end
    local action = {}
    for key, value in pairs(access.command) do action[key] = value end
    function action.get() if Active() then return access.get() end end
    function action.set(value)
        if not Active() then return end
        local numeric = setting.barField == "aggroOutlineMode"
        local applied = M.UnitEditorRows.SetPresence(setting, scope, value == true or numeric and value == 1 or false)
        if applied and numeric then check:GetParent().ui:RefreshSelection() end
        return applied
    end
    check._msuf2CommandAction = action
    local copy = {}
    for key, value in pairs(access.declaration) do copy[key] = value end
    check._msuf2ControlSchema = copy
    Schema.SetSetting(check, copy.setting)
    return check
end

local function FinishAccess(entry, scope, declaration)
    entry.declaration = declaration
    entry.command = M.NewCommandAction(entry.ctx, { _msuf2ControlKind = entry.kind }, entry.kind, entry.get, entry.set, declaration.meta)
    entry.write = WriteStep(entry, scope)
end
-- Some painters already name the key their gear needs. Only a command, reset or schema consumer needs the full list of scopes.
local painterAccess = { __index = function(entry, key)
    if key ~= "declaration" and key ~= "command" and key ~= "write" then return end
    setmetatable(entry, nil)
    FinishAccess(entry, entry.scope, Specs.Declaration(entry.ctx, entry.decl))
    return entry[key]
end }

-- The read, write and command of a row spec without its widget. Resolved once per setting and scope. A painter
-- answers as the color its one target reads and writes. Button and tool rows without saved values return nil.
-- Short-lived catalogs keep their own bindings for the lifetime of their rows.
function Specs.RowAccess(setting, scope, cache)
    cache = cache or Specs.rowAccess
    local byScope = cache[setting]
    local entry = byScope and byScope[scope]
    if entry == nil then
        local resolve = Specs.Row(setting, scope)
        if not resolve then return end
        if not byScope then byScope = {} cache[setting] = byScope end
        entry = false
        local ctx = { key = setting.page, refreshers = {} }
        local unit = Specs.UnitOf(setting, scope)
        local decl = Specs.Resolve(resolve, { ctx = ctx, unit = unit, width = 280, setting = setting, scope = scope })
        local kind, get, set = decl.kind
        -- A palette can use a painter directly. Its full write contract is only needed by a row or reset.
        local direct = decl.painter and decl.paletteKey
        local declaration = not direct and (decl.painter or (decl.row or decl.spec) and kind ~= "button" and kind ~= "tool" and kind ~= "custom")
            and Specs.Declaration(ctx, decl)
        if decl.painter then
            local target = decl.painter.getTargets()[1]
            kind, get, set = "color", target.getRGB, target.setRGB
        elseif declaration then
            get, set = Schema.Access(declaration)
        end
        if direct or declaration then
            entry = { ctx = ctx, kind = kind, decl = decl, unit = unit }
            function entry.get(...) return Specs.Run(decl, get, ...) end
            function entry.set(...) return Specs.RunWrite(decl, set, ...) end
            function entry.enabled() return Specs.Gate(decl, unit) end
            if direct then
                entry.scope = scope
                setmetatable(entry, painterAccess)
            else FinishAccess(entry, scope, declaration) end
        end
        byScope[scope] = entry
    end
    return entry or nil
end

-- A row's help tooltip as M.AddTooltip takes it: { title, body, options }. The options default to the editor hook; a title
-- alone is the tip of a switch that only names itself. The options two families share live here.
local HOOK = { hook = true }
Specs.TipOpts = { aura = { hook = true, titleAsLine = true, labelHit = true, labelHitWhenDisabled = true },
    right = { hook = true, owner = "ANCHOR_RIGHT" },
    label = { hook = true, labelHit = true } }
function Specs.Tip(title, body, opts) return { title, body, opts or HOOK } end

-- The undo state of a color row: decl.state() names the provider ({ captureState, restoreState }) when the picker asks. The
-- capture is the provider's restore with what it captured, the shape the 7.0 swatch hands the picker.
function Specs.CaptureColor(decl)
    local state = Specs.Run(decl, decl.state)
    return { state.restoreState, state.captureState() }
end
function Specs.RestoreColor(decl, captured) Specs.RunWrite(decl, captured[1], captured[2]) end

-- A switch saved on a record: an "on" one reads as enabled until it is turned off.
function Specs.Flagged(record, key, defaultOn)
    if defaultOn then return record[key] ~= false end
    return record[key] == true
end

-- A tool row opens its tool from its spec; false when the setting has no tool spec.
function Specs.OpenTool(ui, setting)
    local scope = Specs.ScopeOf(ui, setting)
    local resolve = Specs.Row(setting, scope)
    if not resolve then return false end
    local env = { ctx = { key = setting.page, refreshers = {} }, unit = Specs.UnitOf(setting, scope), width = 280, setting = setting, ui = ui,
        scope = scope }
    local decl = Specs.Resolve(resolve, env)
    if decl.kind ~= "tool" then return false end
    return true, decl.open(ui, setting)
end
-- The open of a tool row whose field lives on the editor's preview (the size of a status indicator or of the group number):
-- the click selects that field there, as the editor's reveal route does. False while the preview is not shown.
function Specs.OpenPreviewField(ui, setting)
    return ui.mod.adapter.FocusSetting(ui, ui.partByKey[ui.inspectedKey], setting) == true
end
