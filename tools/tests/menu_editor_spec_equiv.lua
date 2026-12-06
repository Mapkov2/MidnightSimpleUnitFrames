-- A row built from its editor spec must be the control the hidden 7.0 page row gives: same widget, label, range,
-- value, enabled state, command and schema declaration, and the same saved-value change and apply requests on a
-- write. Every row spec and every presence spec with a write is built both ways in one world; the spec build
-- must not touch a hidden page. An optional fourth argument is a Lua pattern: only settings whose control id matches
-- it are compared (a fast rerun of one family); without it the whole scope runs, and that run is the gate.
local root, client, scopeArg, filter = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        -- Native FlipBook geometry is absent from the shared widget emulator; the spell states draw an icon glow in the group preview.
        world.widgets.Methods.SetFlipBookFrameWidth = function(self, width) self.flipBookFrameWidth = width end
        world.widgets.Methods.SetFlipBookFrameHeight = function(self, height) self.flipBookFrameHeight = height end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, env = mw.M, mw.env
-- The widget stub keeps two things the client frees, and each kept page shell holds its whole retired page: IsVisible answers the
-- frame's own flag (the client needs every ancestor shown), so a preview under a hidden retired page activates and registers its
-- CONFIG_APPLIED listener for good; and a fired timer stays in env.tickers with its callback. Both made the heap grow with every
-- hidden page build (about 8 MB per build of opt_bars on 64-bit Lua).
function mw.world.widgets.Methods.IsVisible(self)
    local frame = self
    while frame do
        if not frame.shown then return false end
        frame = frame.parent
    end
    return true
end
local DB, Specs, Rows = env.MSUF_DB, M.EditorSpecs, M.UnitEditorRows
assert(Specs and M.EditorSpecRows, "missing editor spec modules")
local REQUIRED_SHAPES = { "toggle", "slider", "segment", "dropdown", "textinput", "button", "color", "composite" }
local SCOPES = {}
for scope in (scopeArg or "target"):gmatch("[^,]+") do SCOPES[#SCOPES + 1] = scope end
local SCOPE = SCOPES[1]
-- All frames lists the GCD bar part only where the client has the C-side GCD duration; the test world lacks it. Stubbed after boot
-- (in beforeCore it breaks MSUF_PortraitMedia.lua), on Mainline, whose client has it.
if client == "Mainline" and SCOPE == "all frames" then rawset(env.C_Spell, "GetSpellCooldownDuration", function() end) end
-- The filter is one Lua pattern, or several joined by "|" (a setting matches when any of them does).
local function Matches(control)
    for pattern in filter:gmatch("[^|]+") do
        if control:find(pattern) then return true end
    end
end
local function Wanted(settings)
    if not filter then return settings end
    local out = {}
    for _, setting in ipairs(settings) do
        if Matches(setting.control) then out[#out + 1] = setting end
    end
    return out
end
-- A group scope (party, raid, mythicraid, the pets and friendlyBoss tabs, priority) opens the group editor, every other scope the
-- unit editor. All frames edits the shared records; a group scope edits "gf_<group>".
local GROUPS = { party = true, raid = true, mythicraid = true, priority = true, pets = true, friendlyBoss = true }
local ui = assert(GROUPS[SCOPE] and M.GroupEditor.Open(SCOPE) or not GROUPS[SCOPE] and M.EditorPilot.Open(SCOPE))
mw:RunTimers()
-- A client without a group scope (Forever has no Mythic Raid tab) opens the editor on its first one: nothing to compare.
assert(not GROUPS[SCOPE] or ui.scope == SCOPE, "this client offers no " .. SCOPE .. " scope")
-- The saved record a scope's states change (a companion tab edits the group of the owner part it has selected).
local function Owner(scope)
    if scope == "pets" or scope == "friendlyBoss" then return M.GroupEditor.CurrentScope() end
    return scope
end
local function Conf(scope)
    scope = Owner(scope)
    return DB[GROUPS[scope] and "gf_" .. scope or scope] or DB.general
end
local function StateUnit(scope)
    scope = Owner(scope)
    return GROUPS[scope] and "gf_" .. scope or scope
end
-- The scope a setting's spec resolves in (Specs.ScopeOf): "gf_<group>" in the group editor.
local function SpecScope(setting) return Specs.ScopeOf(ui, setting) end
-- A group is frame-gated by its own switch and borrows the shared Bars and Fonts rows: the unit-only states (castbar, aura,
-- status, power, portrait) do not apply to it.
local GROUP_STATES = { default = true, ["frame off"] = true, ["frame on"] = true, ["pets on"] = true, ["friendly boss on"] = true,
    ["opacity off"] = true, ["ooc on"] = true,
    ["ooc off"] = true, ["bars on"] = true, ["bars absorbs off"] = true, ["bars frame off"] = true, ["bars custom"] = true,
    ["font override on"] = true, ["font slug"] = true, ["font shadow off"] = true, ["name format cut"] = true,
    ["colors group custom, dead background"] = true }
local function Fits(state, scope)
    if state.name == "frame on" then return GROUPS[scope] end
    return not GROUPS[scope] or GROUP_STATES[state.name]
end
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui.listScroll:SetSize(220, 470)
ui:Layout()

local function Canon(value, seen)
    local kind = type(value)
    if kind == "function" then return "fn" end
    if kind ~= "table" then return tostring(value) end
    seen = seen or {}
    if seen[value] then return "cycle" end
    seen[value] = true
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = {}
    for _, key in ipairs(keys) do parts[#parts + 1] = tostring(key) .. "=" .. Canon(value[key], seen) end
    seen[value] = nil
    return "{" .. table.concat(parts, ",") .. "}"
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = Copy(item) end
    return copy
end
local function Restore(dst, src)
    for key in pairs(dst) do if src[key] == nil then dst[key] = nil end end
    for key, item in pairs(src) do
        if type(item) == "table" and type(dst[key]) == "table" then Restore(dst[key], item)
        else dst[key] = Copy(item) end
    end
end
local function Diff(a, b, path, out)
    if type(a) == "table" and type(b) == "table" then
        for key in pairs(a) do Diff(a[key], b[key], path .. "." .. tostring(key), out) end
        for key in pairs(b) do if a[key] == nil then Diff(nil, b[key], path .. "." .. tostring(key), out) end end
    elseif a ~= b and not path:find("_msufA3LocalStyleFromShared_v1", 1, true) and not path:find("general._fontScopeKey", 1, true) then
        -- That marker is the aura page build's own migration stamp (it runs on the first refresh of a built
        -- aura page); the spec row builds no page, so it is not part of the write the user makes. The Fonts page write settles
        -- its scope selector (a view state, not a setting) the same way.
        out[#out + 1] = path .. ":" .. Canon(a) .. ">" .. Canon(b)
    end
    table.sort(out)
    return out
end

local applyLog
local function Hook(owner, name)
    local original = owner[name]
    if type(original) ~= "function" then return end
    owner[name] = function(...)
        if applyLog then applyLog[#applyLog + 1] = name .. Canon({ ... }) end
        return original(...)
    end
end
for _, name in ipairs({ "SetUnitValue", "SetGeneralValue", "RequestUnitDomains" }) do Hook(M, name) end
for name, fn in pairs(M.ApplyService or {}) do if type(fn) == "function" then Hook(M.ApplyService, name) end end

local pageBuilds, built = 0, {}
local BuildPageEntry = M.BuildPageEntry
function M.BuildPageEntry(page, ...)
    pageBuilds, built[page] = pageBuilds + 1, true
    return BuildPageEntry(page, ...)
end

-- Named exception 1, the page's own control. The group editor shows a tool row where the page's own control is not usable for the clone:
--   letThrough  the cloned widget would not write the catalog key (ControlSchema.MatchesWrite: a field of the selected corner slot's
--               record)
--   unprepared  the catalog entry names a selector that prepares the page (prepareKind "menuTab": the Portrait and Power text tabs of
--               the 7.0 Group page), which GroupEditor.Source refuses to clone (its guard before `widget:IsShown()`); the page side is
--               built with that selector cleared
--   select      the page shows the control only while its indicator is the selected one (the Level Text color switch, the Threat %
--               switches on the clients that have them)
-- The row spec is the real control the page shows, so the page side of these rows is that control: built with the let-through, or with
-- the indicator selected. The plain build is asserted to be the demoted tool row, so the exception ends the day the editor stops
-- demoting the row.
local OWN_CONTROL = {
    ["menu2.gf_indicators.group.corner.editor.category"] = { letThrough = true },
    ["menu2.gf_indicators.group.corner.editor.spell_ids"] = { letThrough = true },
    ["menu2.gf_indicators.group.corner.editor.mode"] = { letThrough = true },
    ["menu2.gf_indicators.group.corner.editor.filter"] = { letThrough = true },
    ["menu2.gf_indicators.group.field.leveltextdifficultycolor"] = { select = "levelText" },
    ["menu2.gf_indicators.group.field.threattextcolorcurve"] = { select = "threatText" },
    ["menu2.gf_indicators.group.field.threattextbackground"] = { select = "threatText" },
    ["menu2.gf_layout.group.color.namebar"] = { letThrough = true },
    ["menu2.gf_layout.group.text.power.full_value_short"] = { unprepared = true },
}
-- The Portrait rows are all one case (a menuTab-prepared field of the Portrait tab); the switch is a list switch the editor does build.
local OWN_PATTERN = { { "^menu2%.gf_layout%.group%.portrait%.", { unprepared = true }, "%.portrait%.enabled$" } }
local function OwnOf(control)
    if OWN_CONTROL[control] then return OWN_CONTROL[control] end
    for _, entry in ipairs(OWN_PATTERN) do
        if control:find(entry[1]) and not (entry[3] and control:find(entry[3])) then return entry[2] end
    end
end
local pageOwn, taken = false, { own = 0, previewField = 0, groupButton = 0, groupNeeds = 0,
    hidden = 0, segment = 0, spellPainter = 0, selector = 0, noNativeFrame = 0, previewSwitch = 0, hiddenShape = 0, pageTool = 0,
    tileDefault = 0 }
local MatchesWrite = M.ControlSchema.MatchesWrite
function M.ControlSchema.MatchesWrite(...) return pageOwn or MatchesWrite(...) end
local function AsPageOwn(setting, build)
    local own = OwnOf(setting.control)
    if not own then return build() end
    local selected, prepareKind = M.gfStatusIconSelection, setting.prepareKind
    if own.select then M.SetMenuStateValue("gfStatusIconSelection", own.select) end
    if own.unprepared then setting.prepareKind = nil end
    pageOwn = own.letThrough == true
    local first, second = build()
    pageOwn = false
    setting.prepareKind = prepareKind
    if selected ~= nil then M.SetMenuStateValue("gfStatusIconSelection", selected) end
    return first, second
end

-- The hover reason of a greyed row as the user meets it. A spec row carries its own; the page row's editor clone carries none, so
-- the page side reads the hidden page control the clone was made from (the page built it for the clone just before).
local function PageReason(setting, scope)
    local adapter = ui.mod.adapter
    local old, invoke
    old, invoke = AsPageOwn(setting, function()
        if GROUPS[scope] then return adapter.PaletteSource(setting, scope) end
        return Rows.ResolveReset(setting, scope)
    end)
    if not old then return end
    if invoke then return invoke(M.Widgets.DisabledReasonText, old) end
    return M.Widgets.DisabledReasonText(old)
end

local function Describe(widget, holder, reason)
    local out = { type = widget:GetObjectType(), kind = widget._msuf2ControlKind, height = holder:GetHeight() }
    -- The greyed row's "Needs:" line: a spec row must carry the page's disabled reason (decl.reason).
    out.needs = holder.needsLine and holder.needsLine:IsShown() and holder.needsLine.needs or nil
    -- The hover reason of a greyed row, the frame's included (a turned-off frame answers its own reason alone).
    out.reason = reason
    local title = widget._msuf2Title or widget._msuf2Label
    out.title = title and title:GetText()
    if widget._msuf2CommandAction and widget._msuf2CommandAction.kind == "slider" then
        out.min, out.max = widget:GetMinMaxValues()
        out.step, out.value = widget._msuf2Step or widget.GetValueStep and widget:GetValueStep(), widget:GetValue()
    end
    if widget._msuf2CommandAction and widget._msuf2CommandAction.kind == "toggle" then out.checked = widget:GetChecked() end
    out.formatter, out.parser = type(widget._msuf2ValueFormatter), type(widget._msuf2ValueParser)
    local kind = widget._msuf2CommandAction and widget._msuf2CommandAction.kind
    if kind == "dropdown" then
        out.value, out.searchable, out.preview = widget:GetValue(), widget._msuf2DropdownSearchable, type(widget.values)
        local values = type(widget.values) == "function" and widget.values() or widget.values
        out.choices = {}
        for _, item in ipairs(values or {}) do out.choices[#out.choices + 1] = type(item) == "table" and (item.value or item[1]) or item end
        out.shown = widget._msuf2Label and widget._msuf2Label:GetText()
    elseif kind == "textinput" then
        out.text, out.commitOnBlur = widget:GetText(), widget._msuf2CommitOnBlur
    elseif kind == "color" then
        out.rgb = { widget:GetRGB() }
    elseif not kind then
        out.tool, out.label = widget._msuf2EditorTool, widget._msuf2Label and widget._msuf2Label:GetText() or widget.GetText and widget:GetText()
    end
    if widget._msuf2CommandAction and widget._msuf2CommandAction.kind == "segment" then
        out.values, out.buttons = widget.values, widget.buttons and #widget.buttons
        out.compact, out.wrap, out.value = widget._msuf2CompactTabs, widget._msuf2WrapTabs, widget:GetValue()
    end
    out.applied, out.enabled = widget._msuf2AppliedEnabled, widget:IsEnabled()
    local command = widget._msuf2CommandAction
    out.command = command and { kind = command.kind, controlId = command.controlId, settingKey = command.settingKey,
        historyScope = command.historyScope, classification = command.classification,
        prepare = command.bindingOptions and { command.bindingOptions.searchPrepareKind, command.bindingOptions.searchPrepareValue },
        get = type(command.get), set = type(command.set) }
    local schema = widget._msuf2ControlSchema
    out.schema = schema and { id = schema.id, setting = schema.setting, kind = schema.kind, applyDomain = schema.applyDomain,
        scope = schema.scope, labelKey = schema.labelKey, writes = schema.writes }
    return out
end

local function Build(setting, spec)
    -- The aura rows read a snapshot of the profile; this test edits the saved tables in place between builds.
    M.UnitEditorAuraRows.Release()
    -- The aura model seeds its default filters once per saved table; seed them at the start of every build, so a row's
    -- write does not meet the seeding the other build's first read did.
    local model = mw.core.MSUF_Auras3.MenuModel
    model.InvalidateDefaultSeedCache()
    if not GROUPS[ui.scope] then model.LaneFiltersEnabled(ui.scope, "buff") end
    local rows = Specs.rows
    -- A build is a fresh paint: the group frame switch is read again, as a refresh of the editor does.
    ui.controlRevision = (ui.controlRevision or 0) + 1
    -- A page row keeps the gate state of its last write; a fresh page reads the saved state like a first build.
    if not spec then Specs.rows = {} M.InvalidatePage(setting.page) end
    local parent = env.CreateFrame("Frame", nil, ui.inspectorChild)
    local widget, holder = ui.mod.adapter.BuildRow(parent, setting, ui, ui.inspectWidth)
    if not spec and OwnOf(setting.control) then
        assert(widget._msuf2EditorTool, "the group editor no longer demotes " .. setting.control .. " to a tool row")
        M.InvalidatePage(setting.page)
        widget, holder = AsPageOwn(setting, function()
            return ui.mod.adapter.BuildRow(env.CreateFrame("Frame", nil, ui.inspectorChild), setting, ui, ui.inspectWidth)
        end)
        assert(not widget._msuf2EditorTool, "the page's own control was not built for " .. setting.control)
        taken.own = taken.own + 1
    end
    Specs.rows = rows
    return widget, holder
end

-- The undo steps the last write recorded, canonical, and as a list.
local function History()
    local out = {}
    for _, item in ipairs(M.historyUndo or {}) do
        local copy = Copy(item)
        copy.seq, copy.refs, copy.bytes = nil, nil, nil
        -- The aura page build's migration stamp is no part of the write the user makes (see Diff).
        if copy.diff then
            local kept = {}
            for _, item in ipairs(copy.diff) do
                if not Canon(item.path):find("_msufA3LocalStyleFromShared_v1", 1, true) then kept[#kept + 1] = item end
            end
            copy.diff = kept
        end
        -- A button's click checkpoint is sourced by the address of that button, which differs between two builds.
        if type(copy.source) == "string" then copy.source = copy.source:gsub("^button:.*", "button:#") end
        if copy.diff then table.sort(copy.diff, function(x, y) return Canon(x.path) < Canon(y.path) end) end
        out[#out + 1] = copy
    end
    return Canon(out), out
end
-- The list switches whose hidden page records their undo step otherwise than the control's own row does. Each is a real difference
-- the strict compare found, kept as one named case; every other switch must match exactly, step for step.
--   renamed  the page records one step under a code name (the apply reason, the saved key); the row spec records it under the
--            control's label and source, as a click on the control records it
--   added    the page records no step (its setter runs outside a click); the row spec records the one step the click owes
--   status   renamed, and the page writes the status twice where the row spec writes once
local STEP_CASES = {
    renamed = { "absorb%.negative%.enabled$", "absorb%.heal%.prediction%.enabled$", "absorb%.positive%.enabled$" },
    added = { "gloss%.health%.enabled$", "gloss%.power%.enabled$", "^menu2%.uf_player%.auras%.custom%-container%.",
        "rounded%.rounded%.frames%.enabled$", "slanted%.enabled$" },
    status = { "%.status%.selected%.enabled$" },
}
local function StepCase(control)
    for case, patterns in pairs(STEP_CASES) do
        for _, pattern in ipairs(patterns) do if control:find(pattern) then return case end end
    end
end
-- The page switch's observation as its row spec's switch would record the step: only the step's label and source (and the
-- doubled status write) change, and only after the row spec's own step is shown to be the control's label and source, once.
local function AsOwnStep(case, access, specOut, pageOut, pageSteps, specSteps)
    local label = M.Tr(access.declaration.labelKey)
    assert(#specSteps == 1 and specSteps[1].label == label and specSteps[1].source == access.command.sourceFn(label),
        "a list switch's row spec must record one undo step under the control's own label and source: " .. Canon(specSteps))
    if case == "added" then
        assert(#pageSteps == 0, "the page switch was expected to record no undo step: " .. Canon(pageSteps))
        pageOut.history = Canon(specSteps)
    else
        assert(#pageSteps == 1, "the page switch was expected to record one undo step: " .. Canon(pageSteps))
        pageSteps[1].label, pageSteps[1].source = label, specSteps[1].source
        pageOut.history = Canon(pageSteps)
    end
    if case == "status" then
        -- Both sides' effects as a set, in first-seen order: the page repeats the write, the row spec does it once.
        for _, out in ipairs({ specOut, pageOut }) do
            local seen, once = {}, {}
            for _, entry in ipairs(out.log) do
                local key = Canon(entry)
                if not seen[key] then seen[key] = true once[#once + 1] = entry end
            end
            out.log = once
        end
    end
end
local toolResult
local OpenTool = M.EditorPilot.OpenTool
function M.EditorPilot.OpenTool(...)
    toolResult = OpenTool(...)
    return toolResult
end
local function Pick(widget)
    local values = type(widget.values) == "function" and widget.values() or widget.values
    for _, item in ipairs(values or {}) do
        local value = type(item) == "table" and (item.value ~= nil and item.value or item[1]) or item
        if value ~= widget:GetValue() then return value end
    end
end
-- The spell pickers write menu state (the selected spell and multi-spec entry, persisted outside the profile): a write is compared by it
-- as well, and it is put back, as the profile is.
local VIEW_STATE = { "gfSpellIndicatorSelection", "gfSpellMultiSpecSelection" }
-- how: "click" presses the control (a page tile or button, not what its kind says), "drag" drops a page drag row on slot dragSlot.
-- Returns the write as one string and as its parts.
local function Write(widget, setting, viaSpec, how, dragSlot)
    M.ClearHistory()
    applyLog, toolResult = {}, nil
    local before = Copy(DB)
    local view = {}
    for _, key in ipairs(VIEW_STATE) do view[key] = Copy(M[key]) end
    local kind = widget._msuf2CommandAction and widget._msuf2CommandAction.kind or "button"
    if not widget._msuf2CommandAction and widget:GetObjectType() == "EditBox" then kind = "composite" end
    if how == "click" then
        widget:Click("LeftButton")
    elseif how == "tile" or widget._tiles then
        -- A spell tile (the page's own, or the first tile of the row spec's grid): the right click toggles the spell, the left click selects it.
        local tile = widget._tiles and widget._tiles[1] or widget
        tile:Click("RightButton")
        tile:Click("LeftButton")
    elseif how == "drag" then
        -- The stub frames have no screen position: the drop gives the dragged row's center on the slot (26 px apart) and the list's top.
        widget:GetParent().GetTop, widget.GetCenter = function() return 0 end, function() return 0, -((dragSlot - 1) * 26 + 11) end
        widget:GetScript("OnDragStart")(widget)
        widget:GetScript("OnDragStop")(widget)
    elseif widget._msuf2DragRow then
        -- The highlight order list, switched on for the scope: drop its first row on the second slot. The stub frames have
        -- no screen position, so the drop gives the dragged row's center and the list's top.
        local conf = Conf(ui.scope)
        conf.hlOverride, conf.hlPrioEnabled, DB.general.hlPrioEnabled = true, true, true
        widget:GetParent().GetTop, widget.GetCenter = function() return 0 end, function() return 0, -37 end
        widget:GetScript("OnDragStart")(widget)
        widget:GetScript("OnDragStop")(widget)
    elseif kind == "composite" then
        -- The custom anchor box: type a frame name and press Enter, as a user does.
        widget:SetText("MSUF_TestAnchorFrame")
        widget:GetScript("OnEnterPressed")(widget)
    elseif kind == "slider" then
        local low, high = widget:GetMinMaxValues()
        local next = widget:GetValue() > (low + high) / 2 and low + (high - low) * 0.25 or low + (high - low) * 0.75
        World.FireScript(widget, "OnMouseDown", "LeftButton")
        widget:SetValue(next)
        World.FireScript(widget, "OnValueChanged", next)
        World.FireScript(widget, "OnMouseUp", "LeftButton")
    elseif kind == "segment" then
        for _, button in ipairs(widget.buttons) do
            if button._msuf2Value ~= widget:GetValue() and button:IsEnabled() then
                button:GetScript("OnClick")(button, "LeftButton")
                break
            end
        end
    elseif kind == "dropdown" then
        local value = Pick(widget)
        if value ~= nil and widget:IsEnabled() then widget._msuf2OnValueChanged(value) end
    elseif kind == "textinput" then
        widget._msuf2OnCommit(widget:GetText() == "Interface/Test/x" and "Interface/Test/y" or "Interface/Test/x")
    elseif kind == "color" then
        local r, g, b, a = widget:GetRGB()
        widget._msuf2OnColorChanged(r > 0.5 and 0.1 or 0.9, 0.4, 0.6, a)
    elseif kind == "button" then
        -- A click dispatches the script and its hooks, the click checkpoint of a history button among them.
        widget:Click("LeftButton")
    else
        widget:GetScript("OnClick")(widget)
    end
    mw:RunTimers()
    -- The user leaves the part after the write. The runtime flag of the group Runtime Preview is no saved key, so only the hide hook
    -- of the editor's own switch turns it off here; the page's clone (the page's own lifecycle never ran on it) has none, so the
    -- harness stops that side. The inspector also hides the row while it scrolls out of view: the preview runs on through that, and
    -- stops when the user leaves the part or the group or the inspector closes.
    if widget._msuf2CommandAction and setting.control:find("field.dispeloverlaypreview", 1, true) then
        local PublicGlobals = mw.core.PublicGlobals
        if viaSpec then
            local group = ui.scope:sub(4)
            local function Running() return PublicGlobals.MSUF_DispelOverlayPreviewMode == true end
            local leaves = {
                part = function() local key = ui.inspectedKey ui.inspectedKey = "-" return function() ui.inspectedKey = key end end,
                group = function() local scope = ui.scope ui.scope = "gf_other" return function() ui.scope = scope end end,
                inspector = function() ui.inspector:Hide() return function() ui.inspector:Show() end end,
            }
            World.FireVisibilityScripts(widget)
            PublicGlobals.MSUF_SetDispelOverlayPreview(true, group)
            widget:Hide()
            assert(Running(), "the Runtime Preview stopped when its row scrolled out of the inspector: " .. setting.control)
            for _, name in ipairs({ "part", "group", "inspector" }) do
                widget:Show()
                PublicGlobals.MSUF_SetDispelOverlayPreview(true, group)
                local restore = leaves[name]()
                widget:Hide()
                restore()
                assert(not Running(), "the Runtime Preview kept running after the user left the " .. name .. ": " .. setting.control)
            end
        else
            PublicGlobals.MSUF_SetDispelOverlayPreview(false)
        end
    end
    local diff = Diff(before, DB, "DB", {})
    local log = applyLog
    applyLog = nil
    local history = History()
    Restore(DB, before)
    local viewDiff = {}
    for _, key in ipairs(VIEW_STATE) do
        local now = M[key]
        if Canon(now) ~= Canon(view[key]) then viewDiff[#viewDiff + 1] = key .. ":" .. Canon(view[key]) .. ">" .. Canon(now) end
        if type(now) == "table" and type(view[key]) == "table" then Restore(now, view[key]) end
    end
    M.UnitEditorAuraRows.Release()
    local tool = ui.controlTool and ui.controlTool.body and "tool" or "-"
    if widget._msuf2EditorTool then
        M.EditorPilot.CloseTool(ui)
        if M.AuraLists.Hide then M.AuraLists.Hide(ui) end
        if ui.inspector and not ui.inspector:IsShown() then ui.inspector:Show() ui.previewColumn:Show() end
    end
    return Canon(diff) .. "|" .. Canon(log) .. "|" .. history .. "|" .. tostring(toolResult) .. "|" .. tool .. (#viewDiff > 0 and "|" .. Canon(viewDiff) or ""),
        { diff = Canon(diff), log = Canon(log), history = history }
end

-- Power family (Power, Class resource, Alt mana bar, Resource marks, Extra health bar). The hidden Class Resources page
-- gates its controls only in its own refresh, which an editor build never runs: its first paint has every control on.
-- The hook below runs that refresh after every build of the page, so a spec gate is held to the page's gate as the user
-- sees it after the first write. The states set what those gates read; each match names only the rows that read the
-- gate, as every state is one more rebuild of the large hidden page.
do
    -- A resource mark's color curve (MSUF_CP_ResourceMarks.lua) sets its points through :SetRGBA, which the world's CreateColor lacks.
    local create = env.CreateColor
    if create then
        env.CreateColor = function(...)
            local color = create(...)
            if type(color) == "table" and not color.SetRGBA then
                function color:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
            end
            return color
        end
    end
    local build = M.BuildPageEntry
    function M.BuildPageEntry(page, ...)
        local entry = build(page, ...)
        if page == "classpower" and M.RefreshClassPowerDetachedState then M.RefreshClassPowerDetachedState() end
        -- The Colors page hides the slot swatches a resource has none of in its own refresh (RefreshSlotControls), as the class resource
        -- gates above: a spec's slot gate is held to the page as the user sees it after the first refresh.
        if page == "opt_colors" and entry then M.RunEntryRefreshers(entry, { force = true }) end
        return entry
    end
end
local STATES = {
    { name = "power off", match = "unit%.power%.", set = function(conf) conf.showPowerBar = false end },
    { name = "power detached", match = "unit%.power%.", set = function(conf) conf.powerBarDetached = true end },
    { name = "power detached orb", match = "unit%.power%.", set = function(conf) conf.powerBarDetached, conf.detachedPowerBarShape = true, "ORB" end },
    { name = "power class managed", match = "unit%.power%.", set = function(conf)
        conf.powerBarDetached, conf.detachedPowerBarAnchorToClassPower = true, true
    end },
    { name = "power gradient on", match = "gradient%..*power", set = function(conf)
        conf.hlOverride, conf.enablePowerGradient = true, true
        -- The gradient key in its migrated shape (see "bars on"): a hidden page build would write it, a spec row builds no page.
        conf.gradientOverride, conf.gradientOverrideVersion, conf.gradientOverrideKeys = true, 2, { enablePowerGradient = true }
    end },
    { name = "class resource off", match = "classpower%.advanced%.[lbsv]", set = function(_, db) db.bars.showClassPower = false end },
    { name = "class resource circle", match = "classpower%.advanced%.[lbsv]", set = function(_, db)
        db.bars.classPowerShape, db.bars.classPowerWidthMode = "CIRCLE", "custom"
        db.bars.classPowerHideOOC, db.bars.showGuardianIronfur = true, true
    end },
    -- The Class Power Colors rows edit the resource the menu selected (M.colorsCPToken, a view state the cell loop clears again).
    { name = "class resource arcane charges", match = "class%.power%.", set = function() M.colorsCPToken = "ARCANE_CHARGES" end },
    { name = "class resource maelstrom", match = "class%.power%.", set = function() M.colorsCPToken = "MAELSTROM" end },
    { name = "class resource no slots", match = "class%.power%.", set = function() M.colorsCPToken = "MANA" end },
    { name = "player power detached", match = "classpower%.advanced%.detached%.", set = function(_, db) db.player.powerBarDetached = true end },
    { name = "player power orb text off", match = "classpower%.advanced%.detached%.", set = function(_, db)
        db.player.powerBarDetached, db.player.detachedPowerBarShape, db.player.showPowerText = true, "ORB", false
    end },
    { name = "extra health bar on", match = "classpower%.advanced%.player%.hp%.", set = function(_, db) db.bars.playerHPBarEnabled = true end },
    { name = "extra health orb own text", match = "classpower%.advanced%.player%.hp%.", set = function(_, db)
        db.bars.playerHPBarEnabled, db.bars.playerHPBarShape, db.bars.playerHPBarUsePlayerText = true, "ORB", false
        db.bars.playerHPBarWidthMode = "custom"
    end },
    { name = "extra health custom width text off", match = "classpower%.advanced%.player%.hp%.", set = function(_, db)
        db.bars.playerHPBarEnabled, db.bars.playerHPBarWidthMode, db.bars.playerHPBarTextEnabled = true, "custom", false
    end },
    { name = "alt mana on", match = "classpower%.advanced%.alternative%.mana%.", set = function(_, db) db.bars.showAltMana = true end },
    { name = "alt mana custom width text", match = "classpower%.advanced%.alternative%.mana%.", set = function(_, db)
        db.bars.showAltMana, db.bars.altManaWidthMode = true, "custom"
        db.bars.altManaTextEnabled, db.bars.altManaTextMode = true, "CURPERCENT"
    end },
    { name = "resource mark percent", match = "classpower%.advanced%.resource%.extras%.marks%.", set = function(_, db)
        db.bars.resourceMarks = { { target = "PLAYER", resource = "ALL", mode = "PERCENT", value = 50, width = 2, color = { 1, 1, 1 }, mark = true } }
    end },
    { name = "resource mark spell", match = "classpower%.advanced%.resource%.extras%.marks%.", set = function(_, db)
        db.bars.resourceMarks = { { target = "CLASS", resource = "ALL", mode = "SPELL", value = 20, width = 3, color = { 1, 0, 0 }, mark = false,
            direction = "BELOW", spellID = 12345 } }
    end },
    { name = "status runtime warm", match = "status%.selected%.enabled", set = function(_, _, unit)
        local UP = M.UnitPage
        -- A Classic world that does not load a status runtime (the pet XP bar) has nothing to warm for that status.
        for _, entry in ipairs(UP.StatusValues(unit)) do pcall(UP.RefreshStatusRuntime, unit, UP.FindStatusSpec(unit, entry.value)) end
        mw:RunTimers()
    end },
    { name = "font override on", match = "opt%.fonts%.", set = function(conf, db)
        -- The colors rows refresh the Fonts page, which settles its scope selector (a view state, not a setting).
        conf.fontOverride, db.general._fontScopeKey = true, "shared"
    end },
    { name = "font slug", match = "text%.style%.[rs][eh]", set = function(conf) conf.fontOverride, conf.fontSlug = true, true end },
    { name = "font shadow off", match = "text%.style%.shadow", set = function(conf) conf.fontOverride, conf.textBackdrop = true, false end },
    { name = "name format cut", match = "name%.shortening%.", set = function(conf)
        conf.fontOverride, conf.nameFormat, conf.shortenNames = true, "CUT", true
    end },
    { name = "portrait attached", match = "unit%.portrait%.", set = function(conf)
        conf.portraitMode, conf.portraitBorderStyle, conf.portraitBorderArt = "LEFT", "SOLID", "RELIEF"
    end },
    { name = "portrait attached flat", match = "unit%.portrait%.", set = function(conf)
        conf.portraitMode, conf.portraitBorderStyle = "LEFT", "SOLID"
    end },
    { name = "portrait overlay class", match = "unit%.portrait%.", set = function(conf)
        conf.portraitMode, conf.portraitPlacement, conf.portraitOverlayAlign = "LEFT", "OVERLAY", "FULL"
        conf.portraitRender, conf.portraitBgEnabled, conf.portraitShape, conf.portraitBlizzardElite = "CLASS", true, "BLIZZARD", true
    end },
    { name = "portrait detached model", match = "unit%.portrait%.", set = function(conf)
        conf.portraitMode, conf.portraitPlacement, conf.portraitSizeMode, conf.portraitRender = "RIGHT", "DETACHED", "SEPARATE", "3D"
    end },
    { name = "trinket off", match = "unit%.trinket%.", set = function(conf) conf.showTrinket = false end },
    { name = "default" },
    { name = "frame off", set = function(conf) conf.enabled = false end },
    { name = "frame on", set = function(conf) conf.enabled = true end },
    { name = "pets on", match = "group%.field%.pets", set = function(conf) conf.enabled, conf.petsEnabled = true, true end },
    { name = "friendly boss on", match = "group%.field%.friendlyboss",
        set = function(conf) conf.enabled, conf.friendlyBossEnabled = true, true end },
    { name = "opacity off", match = "transparency%.", set = function(conf) conf.opacityEnabled = false end },
    { name = "ooc on", match = "transparency%.", set = function(conf) conf.oocFadeEnabled = true end },
    { name = "ooc off", match = "transparency%.", set = function(conf) conf.oocFadeEnabled = false end },
    -- Inline Text (the Target page's rows, saved on Target of Target): the colour and separator wait for the switch, the custom text
    -- for the Custom separator choice.
    { name = "inline text on", match = "unit%.inline_text%.", set = function(_, db) db.targettarget.showToTInTargetName = true end },
    { name = "inline text custom", match = "unit%.inline_text%.", set = function(_, db)
        db.targettarget.showToTInTargetName, db.targettarget.totInlineSeparator = true, "__CUSTOM__"
    end },
    { name = "dispel on", match = "%.dispel%.", set = function(conf) conf.unitDispelOverlayEnabled, conf.unitDispelSymbolEnabled = true, true end },
    { name = "dispel top", match = "%.dispel%.", set = function(conf)
        conf.unitDispelOverlayEnabled, conf.unitDispelSymbolEnabled, conf.unitDispelSymbolMode = true, true, "TOP"
    end },
    { name = "texture layers on", match = "texture_layer", set = function(conf)
        for _, prefix in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
            conf[prefix .. "Enabled"], conf[prefix .. "GradientEnabled"] = true, true
        end
    end },
    { name = "texture gradient edges", match = "texture_layer", set = function(conf)
        for _, prefix in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
            conf[prefix .. "Enabled"], conf[prefix .. "GradientEnabled"] = true, true
            conf[prefix .. "GradientDirRight"], conf[prefix .. "GradientDirUp"] = true, false
            conf[prefix .. "GradientDirLeft"], conf[prefix .. "GradientDirDown"] = false, false
        end
    end },
    { name = "aura bars custom", match = "unit%-workspace%.lane", set = function(_, db, unit)
        db.auras3 = db.auras3 or {}
        db.auras3.perUnit = db.auras3.perUnit or {}
        db.auras3.perUnit[unit] = db.auras3.perUnit[unit] or {}
        local shared = db.auras3.perUnit[unit].layoutShared or {}
        db.auras3.perUnit[unit].layoutShared = shared
        for _, lane in ipairs({ "buff", "debuff" }) do
            shared[lane .. "ShowAuraBars"] = true
            shared[lane .. "AuraBarStyle"] = { fillColorMode = "CUSTOM", fillColor = { 0.2, 0.3, 0.4 }, outline = "SOLID",
                outlineColorMode = "CUSTOM", outlineColor = { 0.6, 0.5, 0.4 } }
        end
    end },
    -- Icon Border & Shadow (Specs/MSUF_Menu2_Specs_AurasStyling.lua): the detail rows wait for their switch and for an icon skin.
    -- Every aura type has both switches on; the Debuff icons are drawn by a skin, which greys the details again.
    { name = "aura icon border and shadow", match = "appearance%.icon%-style%.", set = function(_, db)
        local styles = db.auras3.shared.appearanceIconStyles
        for _, choice in ipairs(M.SHARED_AURA_STYLE_CONTAINER_VALUES) do
            styles[choice.value] = styles[choice.value] or {}
            styles[choice.value].styleBorderEnabled, styles[choice.value].styleShadowEnabled = true, true
        end
        styles.debuff.styleSkin = "SHADOW1"
    end },
    -- Health, Absorb and heal prediction, Borders and highlights (Specs/MSUF_Menu2_Specs_Health.lua): rows that wait for the
    -- scope's own settings or for the switch above them. "bars on" turns every such switch on (slanted bars are a Bars table
    -- switch), the others turn one family off, and the frame-off rows keep the shared Bars rows reachable (gloss and
    -- gradient rows are the Bars family's and follow their own frame gate).
    -- A border write is the first bar apply to compile the unit aura configs again after a runtime config bump (the slanted bars
    -- write); that compile upgrades the Aura special containers in the saved profile and the page write alone would carry it.
    { name = "bars warm", match = "highlight%.", set = function(conf, _, unit)
        M.RequestGeneralDomains("MSUF2_TEST_WARM", { applyAll = false, barsScope = unit, dispelPurgeBorder = true, notify = false })
        mw:RunTimers()
        conf.hlOverride = true
    end },
    { name = "bars on", match = "opt%.bars", set = function(conf, db)
        conf.hlOverride, conf.enableGradient, conf.tempMaxHealthEnabled, conf.healPredEnabled = true, true, true, true
        conf.hlPrioEnabled = true
        -- The gradient key in its migrated shape: the first read of a bare key migrates it, a write the measured row never made.
        conf.gradientOverride, conf.gradientOverrideVersion, conf.gradientOverrideKeys = true, 2, { enableGradient = true }
        db.bars = db.bars or {}
        db.bars.slantedBarsEnabled = true
    end },
    -- The rounded rows wait for their master switch (Specs/MSUF_Menu2_Specs_BarsGlobal.lua).
    { name = "rounded on", match = "bars%.global%.rounded%.", set = function(_, db)
        db.bars = db.bars or {}
        db.bars.roundedFramesEnabled = true
    end },
    { name = "bars absorbs off", match = "absorb%.", set = function(conf)
        conf.hlOverride, conf.enableAbsorbBar, conf.healAbsorbEnabled, conf.healPredEnabled = true, false, false, false
    end },
    { name = "bars borders off", match = "highlight%.", set = function(conf)
        conf.hlOverride, conf.dispelOutlineMode, conf.aggroOutlineMode, conf.hlPrioEnabled = true, 0, 0, false
    end },
    { name = "bars frame off", match = "opt%.bars%.global%.[^g]", set = function(conf)
        conf.hlOverride, conf.enabled, conf.tempMaxHealthEnabled, conf.hlPrioEnabled = true, false, true, true
    end },
    { name = "power border on", match = "unit%.power%.powerbarborder", set = function(conf) conf.powerBarBorderEnabled = true end },
    { name = "power off", match = "unit%.power%.powerbarborder", set = function(conf)
        conf.powerBarBorderEnabled, conf.showPowerBar = true, false
    end },
    { name = "bars custom", match = "opt%.bars", set = function(conf) conf.hlOverride, conf.healthGlossEnabled = true, true end },
    -- The castbar states. A list switch of a castbar part is gated by the provider (a page built under another provider
    -- would answer stale), so each state rebuilds the unit page; the presence rows run every state on every scope, so a
    -- unit without a castbar is skipped.
    { name = "castbar hidden", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if fields then db.general[fields.backend] = "HIDE" M.InvalidatePage("uf_" .. unit) end
    end },
    { name = "castbar blizzard", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if fields then db.general[fields.backend] = "BLIZZARD" M.InvalidatePage("uf_" .. unit) end
    end },
    { name = "castbar force off", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if fields then db.general[fields.backend] = "FORCE_OFF" M.InvalidatePage("uf_" .. unit) end
    end },
    { name = "castbar parts off", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if not fields then return end
        db.general[fields.icon], db.general[fields.text], db.general[fields.time], db.general[fields.targetName] = false, false, false, false
        M.InvalidatePage("uf_" .. unit)
    end },
    { name = "castbar target text, manual spell width", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if not fields then return end
        db.general[fields.targetName], db.general[fields.match] = true, "unitframe"
        db.general[M.UnitPage.CastbarSpecKit.prefix[unit] .. "SpellNameTruncate"] = "CLIP"
        M.InvalidatePage("uf_" .. unit)
    end },
    { name = "portrait on", match = "portrait_cast_icon", set = function(conf, _, unit)
        conf.portraitMode = "LEFT"
        M.InvalidatePage("uf_" .. unit)
    end },
    { name = "castbar color overrides on", match = "castbar%.%a+%.override", set = function(_, db)
        db.general.playerCastbarOverrideEnabled, db.general.playerCastbarOverrideMode, db.general.focusCastbarOverrideEnabled = true, "CUSTOM", true
    end },
    -- The All frames Colors rows (Specs/MSUF_Menu2_Specs_ColorsGlobal.lua) gate on the bar mode, the gradient switch, a frame's own
    -- dark mode and the power background match; a dispel type with an override shows it and its switch on.
    { name = "colors unified", match = "opt%.colors%.", set = function(_, db) db.general.barMode = "unified" end },
    { name = "colors unified, frame dark", match = "opt%.colors%.", set = function(_, db)
        db.general.barMode, db.player.healthColorMode = "unified", "dark"
    end },
    { name = "colors gradient", match = "opt%.colors%.", set = function(_, db)
        db.general.barMode, db.general.enableHealthGradient = "gradient", true
    end },
    { name = "colors gradient off", match = "opt%.colors%.", set = function(_, db)
        db.general.barMode, db.general.enableHealthGradient = "gradient", false
    end },
    { name = "colors power background match", match = "opt%.colors%.", set = function(_, db) db.general.powerBarBgMatchBarColor = true end },
    { name = "colors dispel override", match = "opt%.colors%.advanced%.auras%.dispel", set = function(_, db)
        db.general.dispelTypeColorOverrides = { Magic = { 0.2, 0.4, 0.9 }, Bleed = { 0.9, 0.2, 0.2 } }
    end },
    -- A group's own health color mode opens its color row; the dead / offline switch opens the tint rows.
    { name = "colors group custom, dead background", match = "colors%.advanced%.group%.frame", set = function(conf)
        conf.gfBarMode, conf.deadBgEnabled = "CUSTOM", true
    end },
    -- The All frames castbar rows (Specs/MSUF_Menu2_Specs_CastbarGlobal.lua): the default state holds every gate closed, so each state
    -- opens one family's gate (a switch or a place the page's gate group reads) on the shared general record.
    { name = "castbar ticks on", match = "castbar%.accent%.last%.tick", set = function(_, db) db.general.castbarShowChannelTicks = true end },
    { name = "castbar name shortening on", match = "name%.shortening%.castbar", set = function(_, db) db.general.castbarSpellNameShortening = 1 end },
    { name = "castbar empower blink off", match = "empower%.stage%.blink%.time", set = function(_, db) db.general.empowerStageBlink = false end },
    { name = "castbar focus kick on", match = "focus%.kick%.", set = function(_, db)
        -- A saved offset gives the Reset Position button a value to put back.
        db.general.enableFocusKickIcon, db.general.focusKickIconOffsetX, db.general.focusKickIconOffsetY = true, 55, 66
    end },
    { name = "castbar kick ready on", match = "interrupt%.ready%.", set = function(_, db) db.general.kickReadyShowTarget = true end },
    { name = "castbar kick ready fill", match = "interrupt%.ready%.", set = function(_, db)
        db.general.kickReadyShowTarget, db.general.kickReadyStyle = true, "fill"
    end },
    { name = "castbar kick ready own size", match = "interrupt%.ready%.", set = function(_, db)
        db.general.kickReadyShowTarget, db.general.kickReadyAutoSize = true, false
    end },
    { name = "castbar timers own place", match = "castbar%.global%.timers%.", set = function(_, db)
        local timers = {}
        for _, id in ipairs({ "breath", "fatigue", "feign", "battle", "countdown" }) do
            timers[id] = { ownSize = true, lowWarning = true, labelPosition = "LEFT", timePosition = "LEFT" }
        end
        db.general.castbarTimers = timers
    end },
    -- The GCD bar part (its client call is stubbed below): the switch, then the separate bar's placement.
    { name = "castbar gcd on", match = "castbar%.global%.gcd%.", set = function(_, db) db.general.showGCDBar = true end },
    { name = "castbar gcd detached", match = "castbar%.global%.gcd%.", set = function(_, db)
        db.general.showGCDBar, db.general.gcdBarDetached = true, true
    end },
}
-- Priority Frames placed freely: the attachment sliders grey out (Specs/MSUF_Menu2_Specs_GroupPriority.lua). The hidden page
-- greys them in its own refresh, which an editor build never runs, so the page is refreshed after every build as a write would.
do
    local build = M.BuildPageEntry
    function M.BuildPageEntry(page, ...)
        local entry = build(page, ...)
        if page == "gf_priority" and entry then M.RunEntryRefreshers(entry, { force = true }) end
        return entry
    end
end
STATES[#STATES + 1] = { name = "priority free", match = "placement%.attach", set = function(conf) conf.anchorMode = "FREE" end }
GROUP_STATES["priority free"] = true
-- Group layout gates (Specs/MSUF_Menu2_Specs_GroupLayout.lua, ...GroupLayoutAdditional.lua): each state turns on the switch whose rows
-- wait for it, with the frame on, for the rows named by its patterns.
local function GroupState(name, change, ...)
    GROUP_STATES[name] = true
    for _, match in ipairs({ ... }) do
        STATES[#STATES + 1] = { name = name, match = match, set = function(conf, db, unit) conf.enabled = true change(conf, db, unit) end }
    end
end
-- The hidden page greys its power rows when its refreshers run; a state changes the saved record behind its back.
local function RefreshGroupPage(unit)
    local previous = M.editorGroupScope
    M.editorGroupScope = unit:sub(4)
    M.RunEntryRefreshers(M.BuildPageEntry("gf_layout", "editor"), { force = true })
    M.editorGroupScope = previous
end
local function PowerState(name, change, ...)
    GroupState(name, function(conf, db, unit) change(conf) RefreshGroupPage(unit) end, ...)
end
GroupState("group offline hidden", function(conf) conf.hideOfflineEnabled = true end, "group%.field%.hideoffline", "group%.field%.offline")
GroupState("group offline fade", function(conf) conf.offlineFadeEnabled = true end, "group%.field%.offlinealpha")
GroupState("group ooc fade", function(conf) conf.oocFadeEnabled = true end, "group%.field%.oocfadealpha")
GroupState("group range fade", function(conf) conf.rangeFadeEnabled = true end, "group%.field%.rangefade")
GroupState("group sort role", function(conf) conf.sortMode = "ROLE" end, "group%.field%.playerfirst", "group%.field%.sortroles",
    "group%.field%.sortalpha", "role_priority%.row%.")
GroupState("group sort group role", function(conf) conf.sortMode = "GROUP_ROLE" end, "group%.field%.playerfirst", "group%.field%.sortroles",
    "role_priority%.row%.")
-- The priority lists move a row to a slot: a saved order puts the rows on other slots than the defaults.
GroupState("group role order", function(conf) conf.sortMode, conf.roleOrder = "ROLE", "DAMAGER,TANK,HEALER" end, "role_priority%.row%.")
GroupState("group class priority on", function(conf) conf.sortClassPriority = true end, "class_priority%.row%.")
GroupState("group class order", function(conf) conf.sortClassPriority, conf.classOrder = true, "MAGE,PRIEST,WARRIOR" end, "class_priority%.row%.")
GroupState("group preserve groups", function(conf) conf.preserveRaidGroups = true end, "group%.field%.collapseempty")
GroupState("group scale manual", function(conf) conf.frameScaleMode = "manual" end, "group%.field%.framescalemanual")
GroupState("group scale auto", function(conf) conf.frameScaleMode = "auto" end, "group%.field%.scale[ao]")
GroupState("group raid sizes", function(conf) conf.layoutTiersEnabled = true end, "group%.field%.tier")
GroupState("group raid size positions", function(conf)
    conf.layoutTiersEnabled, conf.tier10Position, conf.tier20Position, conf.tier25Position, conf.tier40Position = true, true, true, true, true
end, "group%.field%.tier%d%d[xy]")
GroupState("group targets on", function(conf) conf.targetsEnabled = true end, "group%.field%.targets")
GroupState("group healer mana on", function(conf) conf.healerManaEnabled = true end, "group%.field%.healermana")
GroupState("group buff coverage on", function(conf) conf.buffCoverageEnabled = true end, "group%.field%.buffcoverage")
GroupState("group blessing priorities on", function(conf)
    conf.buffCoverageEnabled, conf.buffCoverageBlessingPriorities = true, true
end, "group%.field%.buffcoverageblessing")
-- The rows that wait for the power bar; its border switch is a list switch the page answers from a build the state did not refresh.
local POWER_ROWS = { "group%.field%.powerheight", "group%.field%.powersmooth", "group%.field%.powerchunked", "group%.field%.powershow",
    "group%.field%.powerbarborderthickness", "group%.field%.powerbardetached", "group%.field%.embedpower", "group%.field%.detachedpower" }
PowerState("group power off", function(conf) conf.powerBarEnabled = false end, unpack(POWER_ROWS))
PowerState("group power detached", function(conf) conf.powerBarDetached = true end, unpack(POWER_ROWS))
PowerState("group power border", function(conf) conf.powerBarBorderEnabled = true end, "group%.field%.powerbarborder")
GroupState("group power fill", function(conf) conf.powerSmoothFill, conf.powerChunkedFill = true, false end, "group%.field%.power%a+fill")
GroupState("group name off", function(conf) conf.showName = false end, "group%.field%.name", "group%.field%.hidename")
GroupState("group hp text off", function(conf) conf.showHPText = false end, "group%.field%.textdelimiter", "group%.field%.hptext",
    "group%.field%.healthtext", "group%.field%.hpfull", "group%.field%.textlayer", "group%.text%.hp")
GroupState("group hp numbers", function(conf) conf.textLeft = "CURRENT" end, "group%.field%.hpfullvalueshort", "group%.text%.hp%.slot")
GroupState("group hp absorb", function(conf)
    conf.textLeft, conf.textCenter, conf.textRight = "PERCENTABSORB", "CURRENTABSORB", "FULLVALUEABSORB"
    conf.hpAbsorbIcon = true
end, "group%.text%.hp%.slot")
GroupState("group hp slot own", function(conf)
    conf.hpTextLeftHidePercentSymbol, conf.hpTextCenterHidePercentSymbol, conf.hpTextRightHidePercentSymbol = true, true, false
    conf.hpTextLeftFontSize, conf.hpTextCenterFontSize = 14, 16
end, "group%.text%.hp%.slot")
GroupState("group anchor custom", function(conf) conf.anchorToFrame = "MyCustomFrame" end, "group%.anchor%.custom", "group%.field%.anchortoframe")
GroupState("group anchor standard", function(conf) conf.anchorToFrame = "player" end, "group%.anchor%.custom")
-- The Party portrait, the power text and the name strip (the same two spec files): each state wakes the rows that wait for the switch or
-- choice it sets, and the page is refreshed after it as it is after a power state.
local PORTRAIT_ROWS, POWER_TEXT_ROWS = "group%.portrait%.", { "group%.text%.power%.", "group%.field%.powertext" }
PowerState("group portrait on", function(conf) conf.portraitMode = "LEFT" end, PORTRAIT_ROWS)
PowerState("group portrait right", function(conf) conf.portraitMode = "RIGHT" end, "portrait%.position")
PowerState("group portrait detached", function(conf) conf.portraitMode, conf.portraitPlacement = "LEFT", "DETACHED" end,
    "portrait%.portraitplacement", "portrait%.portraitdetached", "portrait%.position")
PowerState("group portrait overlay", function(conf) conf.portraitMode, conf.portraitPlacement = "LEFT", "OVERLAY" end,
    "portrait%.portraitoverlay", "portrait%.position")
PowerState("group portrait overlay full", function(conf)
    conf.portraitMode, conf.portraitPlacement, conf.portraitOverlayAlign = "LEFT", "OVERLAY", "FULL"
end, "portrait%.portraitsize", "portrait%.portraitwidth", "portrait%.portraitheight", "portrait%.portraitoverlay")
PowerState("group portrait size separate", function(conf) conf.portraitMode, conf.portraitSizeMode = "LEFT", "SEPARATE" end,
    "portrait%.portraitsize", "portrait%.portraitwidth", "portrait%.portraitheight")
PowerState("group portrait size uniform", function(conf) conf.portraitMode, conf.portraitSizeMode = "LEFT", "UNIFORM" end,
    "portrait%.portraitsize", "portrait%.portraitwidth", "portrait%.portraitheight")
PowerState("group portrait 3D", function(conf) conf.portraitMode, conf.portraitRender = "LEFT", "3D" end,
    "portrait%.portraitrender", "portrait%.portraitmodel", "portrait%.portraitzoom")
PowerState("group portrait class", function(conf) conf.portraitMode, conf.portraitRender = "LEFT", "CLASS" end,
    "portrait%.portraitclassstyle", "portrait%.portraitzoom", "portrait%.portraitpan", "portrait%.portraitmodel")
PowerState("group portrait border", function(conf) conf.portraitMode, conf.portraitBorderStyle = "LEFT", "SOLID" end,
    "portrait%.portraitborder", "portrait%.portraitedgesoftness", "portrait%.portraitfillborder")
PowerState("group portrait border relief", function(conf)
    conf.portraitMode, conf.portraitBorderStyle, conf.portraitBorderArt = "LEFT", "SOLID", "RELIEF"
end, "portrait%.portraitborder", "portrait%.portraitfillborder")
PowerState("group portrait shape blizzard", function(conf)
    conf.portraitMode, conf.portraitShape, conf.portraitBorderStyle = "LEFT", "BLIZZARD", "SOLID"
end, "portrait%.portraitshape", "portrait%.portraitedgesoftness", "portrait%.portraitfillborder")
PowerState("group portrait background", function(conf) conf.portraitMode, conf.portraitBgEnabled = "LEFT", true end, "portrait%.portraitbg")
PowerState("group portrait background class", function(conf)
    conf.portraitMode, conf.portraitBgEnabled, conf.portraitBgColorMode = "LEFT", true, "CLASS"
end, "portrait%.portraitbg")
PowerState("group power text on", function(conf) conf.showPowerText, conf.showPower = true, true end, unpack(POWER_TEXT_ROWS))
PowerState("group power text off", function(conf) conf.showPowerText, conf.showPower = false, false end, unpack(POWER_TEXT_ROWS))
PowerState("group power numbers", function(conf) conf.showPowerText, conf.powerTextCenter = true, "CURRENT" end, unpack(POWER_TEXT_ROWS))
PowerState("group power slot own", function(conf)
    conf.showPowerText, conf.powerTextLeft, conf.powerTextCenter = true, "PERCENT", "CURRENT"
    conf.powerTextLeftHidePercentSymbol, conf.powerTextCenterHidePercentSymbol = true, false
    conf.powerTextLeftFontSize, conf.powerTextCenterFontSize = 14, 16
end, "group%.text%.power%.slot")
GroupState("group name bar on", function(conf) conf.nameBarEnabled = true end, "group%.field%.namebar", "group%.color%.namebar")
-- Aura lane states: each lane of the unit changed to the saved state the gates of its rows read.
local function AuraState(name, match, change)
    STATES[#STATES + 1] = { name = name, match = match, set = function(_, _, unit)
        local model = mw.core.MSUF_Auras3.MenuModel
        for _, lane in ipairs({ "buff", "debuff" }) do change(model, unit, lane) end
    end }
end
AuraState("aura filters off", "%.filters%.", function(model, unit, lane) model.SetLaneFiltersEnabled(unit, lane, false) end)
AuraState("aura style on", "auras%.style%.lane", function(model, unit, lane)
    model.WriteLaneStyleBool(unit, lane, "showDurationBar", true)
    model.WriteLaneStyleBool(unit, lane, "showStealable", true)
    if model.WriteLaneDurationBarDisplay then model.WriteLaneDurationBarDisplay(unit, lane, "OVERLAY") end
end)
AuraState("aura style as bars", "auras%.style%.lane", function(model, unit, lane)
    model.WriteLaneStyleBool(unit, lane, "showDurationBar", true)
    if model.WriteLaneDurationBarDisplay then model.WriteLaneDurationBarDisplay(unit, lane, "OVERLAY") end
    model.WriteValue(unit, lane == "buff" and "buffShowAuraBars" or "debuffShowAuraBars", true)
end)
-- Custom container 2 is a Debuff container for the whole run: the part list offers each container the rows of its own aura type
-- (UnitEditorAuraRows.IsAvailable), so the helpful-only rows are compared on containers 1 and 3 and the harmful-only rows on 2.
for _, scope in ipairs(SCOPES) do
    local item = not GROUPS[scope] and scope ~= "all frames" and mw.core.MSUF_Auras3.MenuModel.CustomContainer(scope, 2, true)
    if item then
        M.CustomAuraWorkspaceParts.EnsureItemFields(item)
        item.auraType = "DEBUFF"
    end
end
-- Custom container states: a change of the container record for the rows whose gate reads it, on every container the unit has
-- (1-3, and 4 = Defensive Buffs or Dots on target).
local function Container(name, match, change)
    STATES[#STATES + 1] = { name = name, match = match, set = function(_, _, unit)
        local model = mw.core.MSUF_Auras3.MenuModel
        for index = 1, 4 do
            local item = model.CustomContainer(unit, index, true)
            if item then
                M.CustomAuraWorkspaceParts.EnsureItemFields(item)
                change(item, index)
            end
        end
    end }
end
Container("custom reminder", "custom%-container%.reminder%.", function(item) item.placed.reminderEnabled, item.reminderEnchantMainHand = true, true end)
Container("custom reminder bar", "appearance%.duration", function(item) item.placed.reminderEnabled, item.placed.showDurationBar = true, true end)
Container("custom bar on", "appearance%.duration", function(item) item.placed.showDurationBar = true end)
Container("custom reminder order", "%.ordering%.", function(item) item.placed.reminderEnabled = true end)
Container("custom priority", "%.ordering%.sort%-direction", function(item) item.placed.sortMethod = "CUSTOM_PRIORITY" end)
Container("custom grows up", "layout%.perrow", function(item) item.placed.growth = "UP" end)
Container("custom pandemic", "appearance%.pandemic", function(item) item.placed.pandemicEnabled = true end)
Container("custom parts off", "appearance%.[sc]", function(item)
    item.placed.showStacks, item.placed.showCooldown, item.placed.showCooldownSwipe = false, false, false
end)
-- Container 4 pins its filters (the model's PinPresetFilters), so only Custom 1-3 take this state.
Container("custom filters off", "custom%-container%.filters%.", function(item, index)
    if index < 4 then item.filters.enabled, item.filters.exclusive = false, "raid" end
end)

-- Group indicators and bars (Specs_GroupIndicators.lua). Those pages gate their sub-controls only in their own refresh, which a
-- hidden editor build never runs: the hook runs it after every build, so a spec gate is held to the page's gate as the user sees
-- it after the first write. Each state turns on the master switches the rows read, with the frame on.
local raised = 0 -- builds of the Runtime Preview switch left to meet the preview raised (the state below)
do
    local build = M.BuildPageEntry
    function M.BuildPageEntry(page, ...)
        local entry = build(page, ...)
        -- gf_auras too: a lane's Layout and Bars rows gate in the refresh of the lane view the build selects (Specs_GroupAuras, Specs_AuraBars).
        if (page == "gf_indicators" or page == "gf_bars" or page == "gf_auras") and entry then M.RunEntryRefreshers(entry) end
        return entry
    end
    local function GroupState(name, match, change)
        GROUP_STATES[name] = true
        STATES[#STATES + 1] = { name = name, match = match, set = function(conf)
            conf.enabled = true
            change(conf)
        end }
    end
    GroupState("indicators on", "gf_indicators%.group%.field%.", function(conf) conf.groupBorderEnabled = true end)
    GroupState("indicators off", "gf_indicators%.group%.field%.", function(conf) conf.targetIndicator, conf.hlFocusEnabled = false, false end)
    GroupState("bars indicators on", "gf_bars%.group%.field%.", function(conf)
        conf.dispelOverlayEnabled, conf.dispelSymbolEnabled, conf.debuffStripeEnabled = true, true, true
    end)
    GroupState("dispel symbol top", "gf_bars%.group%.field%.dispelsymbol", function(conf)
        conf.dispelSymbolEnabled, conf.dispelSymbolMode = true, "TOP"
    end)
    -- The Runtime Preview running while the Dispel Overlay master is off: the page's section refresh and the editor row's gate both
    -- drop it, so the switch reads off on both sides. The runtime flag is no saved key and the page's build drops it first, so each
    -- of the state's two builds (page, editor) meets it raised again.
    local buildRow = ui.mod.adapter.BuildRow
    function ui.mod.adapter.BuildRow(parent, setting, ...)
        if raised > 0 and setting.control:find("field.dispeloverlaypreview", 1, true) then
            raised = raised - 1
            mw.core.PublicGlobals.MSUF_SetDispelOverlayPreview(true, ui.scope:sub(4))
        end
        return buildRow(parent, setting, ...)
    end
    GroupState("dispel preview master off", "gf_bars%.group%.field%.dispeloverlaypreview", function(conf)
        conf.dispelOverlayEnabled, raised = false, 2
    end)
    -- The status rows: every indicator on (the selected one's rows are on), every indicator off with the frame on, and the level, role
    -- and threat options that read one indicator's switch.
    for _, match in ipairs({ "gf_indicators%.group%.status%.selected%.", "gf_indicators%.group%.field%.roleiconshow",
        "gf_indicators%.group%.field%.leveltext", "gf_indicators%.group%.field%.threattext" }) do
        for _, on in ipairs({ true, false }) do
            GroupState(on and "status on" or "status off", match, function(conf)
                for _, status in ipairs(M.GroupPage.GF_STATUS_ICON_SPECS) do conf[status.enabled] = on end
            end)
        end
    end
    -- The reset of the selected indicator: every indicator moved off its defaults, so the click has something to put back.
    GroupState("status moved", "gf_indicators%.group%.status%.selected%.reset", function(conf)
        for _, status in ipairs(M.GroupPage.GF_STATUS_ICON_SPECS) do
            conf[status.enabled] = true
            for _, field in ipairs({ "size", "layer", "x", "y" }) do
                if status[field] then conf[status[field]] = 29 end
            end
            if status.anchor then conf[status.anchor] = "CENTER" end
            if status.iconStyle then conf[status.iconStyle] = "CLASSIC" end
            if status.customIcon then conf[status.customIcon] = "Interface/Test/x" end
        end
        conf.levelTextDifficultyColor, conf.threatTextColorCurve, conf.threatTextBackground = false, false, true
    end)
    -- The corner rows: on with no Custom Spell slot, with the Top Left slot a Custom Spell, and with the Bottom Right slot selected as a
    -- Custom Spell that already holds a record.
    for _, match in ipairs({ "gf_indicators%.group%.corner%.", "gf_indicators%.group%.field%.ci" }) do
        GroupState("corner on", match, function(conf)
            conf.ciEnabled, conf.ciSlotTL = true, "none"
            M.SetMenuStateValue("gfCornerSlotSelection", "TL")
        end)
        GroupState("corner custom", match, function(conf)
            conf.ciEnabled, conf.ciSlotTL = true, "custom"
            M.SetMenuStateValue("gfCornerSlotSelection", "TL")
        end)
        GroupState("corner custom record", match, function(conf)
            conf.ciEnabled, conf.ciSlotBR = true, "custom"
            conf.ciCustomBR = { spells = "1459, 774", mode = "missing", filter = "HARMFUL", r = 0.2, g = 0.4, b = 0.8 }
            M.SetMenuStateValue("gfCornerSlotSelection", "BR")
        end)
    end
end

-- Named exception 5, the spell rows (the Spell indicators part of Specs_GroupIndicators.lua).
--   letThrough  as exception 1: the group editor demotes the record rows of the selected spell to tool rows (their saved key is a pattern
--               the cloned widget does not write), so the page side is the page's own control
--   only        the page shows the control in some shapes of the selected spell only (the icon effect of an icon, the bar rows of a bar, the
--               timer rows of a bar with its timer, the multi-spec rows of the multi-spec entry). The row is compared in the states that
--               show it; in every other state the page must hide it and the editor must list it greyed (CheckHidden)
--   segment     the workspace selectors choose what the Auras parts edit: the page and the row spec both leave the part of that lane
--               selected (that part builds its own rows), so the part each leaves selected is asserted (AsWorkspacePart)
--   painter     the group editor shows a plain tool row for the page's color shortcut, so the page side is the page's own shortcut,
--               clicked inside the group (CheckPainter)
--   selector    the multi-spec selector declares no saved key on the page (it is menu state), so the editor never clones it; the page's
--               own dropdown is the page side, read and written as the row spec's is, in the states that show it (CheckSelectors)
-- The test world's player has no tracked spell, so each state picks a spec (Holy Paladin where the client has it, else the first with trackable
-- spells): its first spell is the selected one.
local SPELL = { id = "menu2.gf_auras.group.spell.", match = "gf_auras%.group%.spell%.",
    segment = {
        ["menu2.gf_auras.auras.group-workspace.container-selector"] = "Auras",
        ["menu2.gf_auras.auras.group-workspace.lane.buff.tool-selector"] = "Buffs",
        ["menu2.gf_auras.auras.group-workspace.lane.debuff.tool-selector"] = "Debuffs",
        ["menu2.gf_auras.auras.group-workspace.lane.externals.tool-selector"] = "Externals",
    },
    painter = { ["menu2.gf_auras.group.spell.selected.color"] = true, ["menu2.gf_auras.group.spell.frame.color"] = true },
    selector = { ["menu2.gf_auras.group.spell.multi_spec.selector"] = true } }
do
    local function Own(only, ...)
        local states
        if only then
            states = {}
            for _, name in ipairs(only) do states[name] = true end
        end
        for _, tail in ipairs({ ... }) do OWN_CONTROL[SPELL.id .. tail] = { letThrough = true, only = states } end
    end
    Own(nil, "selected.auto_blacklist", "selected.only_mine", "selected.enabled", "selected.spell_ids", "selected_aura",
        "selected.placed.type", "selected.frame.type", "selected.layer", "placed.growth", "placed.anchor", "placed.barwidth",
        "placed.size", "frame.priority", "frame.thickness", "frame.alpha", "frame.layer")
    Own({ "spell icon" }, "placed.iconeffect")
    Own({ "spell bar", "spell bar timer" }, "placed.barsmoothfill", "placed.barshowtimer")
    Own({ "spell bar timer" }, "placed.bartimeranchor", "placed.bartimerx", "placed.bartimery")
    Own({ "spell multi", "spell multi shared" }, "multi_spec.selector")
    Own({ "spell multi" }, "multi_spec.tracked")
    local function SpellSpec()
        local registry = M.GroupIndicatorsParts.GF().SpellIndicators
        if registry.SpecInfo.HolyPaladin then return "HolyPaladin" end
        local keys = {}
        for key, info in pairs(registry.SpecInfo) do
            if not info.customOnly and #(registry.TrackableAuras[key] or {}) > 0 then keys[#keys + 1] = key end
        end
        table.sort(keys)
        return assert(keys[1], "no spell spec has trackable spells")
    end
    -- A state selects the spell, draws it as a square with no health bar effect, and then changes what the rows gate on: the shape of the
    -- placed indicator, the health bar effect, the multi-spec entry, the custom or external-defensive kind of the spell, the style switches.
    local function SpellState(name, change, pickedSpec, aura)
        GROUP_STATES[name] = true
        STATES[#STATES + 1] = { name = name, match = SPELL.match, set = function(conf, _, unit)
            conf.enabled = true
            local Parts, group = M.GroupIndicatorsParts, unit:sub(4)
            local si = Parts.SpellIndicators(group)
            local specKey = pickedSpec or SpellSpec()
            si.enabled, si.spec = true, specKey
            Parts.EnsureSpellDefaults(group, specKey)
            if aura then Parts.SetCurrentSpellAura(group, aura) end
            local spell = assert(Parts.CurrentSpellConfig(group, true), "no spell was selected for the spell states")
            spell.placed = { type = "square" }
            Parts.PlacedDefaults(spell.placed)
            spell.frame = { type = "none", color = { 1, 0.5, 0.25, 0.8 } }
            Parts.FrameDefaults(spell.frame)
            change(spell, si, group, specKey)
            -- The page materializes the shown spell's defaults whenever it refreshes; the state hands both sides that profile.
            Parts.EnsureSpellDefaults(group, Parts.EffectiveSpellSpec(group))
        end }
    end
    SpellState("spell on", function() end)
    SpellState("spell icon", function(spell) spell.placed.type = "icon" end)
    SpellState("spell bar", function(spell) spell.placed.type = "bar" end)
    SpellState("spell bar timer", function(spell) spell.placed.type, spell.placed.barShowTimer = "bar", true end)
    SpellState("spell placed none", function(spell) spell.placed = false end)
    SpellState("spell frame", function(spell) spell.frame.type = "border" end)
    SpellState("spell custom", function(spell) spell.custom = true end)
    SpellState("spell external", function(spell) spell.externalDefensive = true end)
    -- The multi-spec entry is menu state (a page build rebinds it from the saved table), so it is set through that table.
    SpellState("spell multi", function(_, si, group, specKey)
        si.spec, si.multiSpecs = "multi", { [specKey] = true }
        M.GetPersistentMenuStateTable("gfSpellMultiSpecSelection")[group] = specKey
    end)
    -- The shared (all specs) entry exists on the clients whose registry has the universal spec.
    if M.GroupIndicatorsParts.IsAllSpecsSpellSpec("AllSpecs") then
        SpellState("spell multi shared", function(_, si, group)
            si.spec, si.multiSpecs = "multi", { AllSpecs = true }
            M.GetPersistentMenuStateTable("gfSpellMultiSpecSelection")[group] = "AllSpecs"
        end)
    end
    SpellState("spell style off", function(_, si)
        si.style = { showCooldownText = false, showCooldownSwipe = false, showStacks = false, showDurationBar = false }
    end)
    SpellState("spell duration bar", function(_, si) si.style = { showDurationBar = true } end)
    SpellState("spell off", function(_, si) si.enabled = false end)
    -- Forever hands the friendly Weakened Soul slot to the native property filters: the duplicate-suppression switch greys, with its reason.
    if M.GroupIndicatorsParts.GF().SpellIndicators.SpecInfo.ClassicPriest and M.GroupIndicatorsParts.UsesWeakenedSoulFilter then
        SpellState("spell weakened", function() end, "ClassicPriest", "WeakenedSoul")
    end
end
-- Named exception 2, the preview fields. The size of a status indicator and of the Group Number is a field of the group preview: the page's
-- row is a hidden button, and the editor's tool row for it opened that hidden page. The row spec's tool selects the field on the preview
-- (Specs.OpenPreviewField) and builds no page. The click must report true and leave the preview editing exactly this setting's handle.
local function SizeHandle()
    local box = ui.groupBox or ui.unitBox
    return box._selectedHandle or box._msuf2SelectionBar.inspectedStatus
end
local function ClearSizeHandle()
    local box = ui.groupBox or ui.unitBox
    M.PreviewSelectionBar.SelectHandle(box, nil)
    box._msuf2SelectionBar.inspectedStatus = nil
end
local function CheckPreviewField(setting, specWrite)
    local handle = ui.mod.adapter.PreviewField(ui, nil, setting)
    assert(handle and SizeHandle() == handle, "the size tool did not select the preview field: " .. setting.control)
    assert(specWrite:find("|true|-", 1, true) and pageBuilds == 0, "the size tool built a page or reported failure: " .. setting.control .. " " .. specWrite)
    taken.previewField = taken.previewField + 1
end
-- The same exception for a unit's status size (a unit has only this one preview-size field). The legacy clone of the page's hidden
-- preview button cannot be built at all (the slider factory asks a Button for GetValueStep; the shipped editor never builds it, it
-- lists the field in the preview), so there is no page row to compare. The row spec must be the tool row, and its click must select
-- the field on the unit preview with no page built.
local function CheckUnitSize(setting)
    if GROUPS[ui.scope] or not setting.previewSize then return end
    local serving = Specs.rows
    local built, failure = pcall(Build, setting, false)
    Specs.rows = serving
    assert(not built and tostring(failure):find("GetValueStep", 1, true), "the page's size button was expected to fail the slider clone: " .. setting.control)
    local widget = Build(setting, true)
    assert(widget._msuf2EditorTool, "the unit size row is not a tool row: " .. setting.control)
    ClearSizeHandle()
    pageBuilds = 0
    CheckPreviewField(setting, Write(widget, setting, true))
end
-- Named exception 3, a group editor button. The group editor's legacy button row (UnitEditorRows.ActionRow) mirrors nothing of its page
-- button but its click guard: it never greys and never says why, and its click does nothing while the page button is disabled. The row
-- spec's button (EditorSpecRows.ButtonRow) keeps the gate it reports (applied) and greys with the frame's reason. So the spec button
-- must be enabled exactly while the page's own button is, say so in applied, and give the frame's reason when it is not; the page side
-- is then read as that. Every other field (the row height included) and the click compare as they are.
local GROUP_BUTTON = "menu2.gf_indicators.group.status.selected.reset"
local function AsPageButton(setting, pageOut, specOut)
    if not GROUPS[SCOPE] or setting.control ~= GROUP_BUTTON then return end
    local old, invoke = ui.mod.adapter.PaletteSource(setting, SCOPE)
    local on = invoke(old.IsEnabled, old) == true
    assert(pageOut.enabled == true and pageOut.applied == nil, "the legacy group button was expected to mirror no gate")
    assert(specOut.enabled == on and specOut.applied == on, "the spec button differs from the page button's gate: " .. Canon(specOut))
    assert(specOut.reason == (not on and M.GroupPage.FrameDisabledReason() or nil), "a greyed spec button must give the frame's reason")
    pageOut.enabled, pageOut.applied, pageOut.reason = specOut.enabled, specOut.applied, specOut.reason
    taken.groupButton = taken.groupButton + 1
end
-- Named exception 5, the class resource preview's two switches. The page's control is a button of the preview's chrome: no label, no
-- command identity, the menuAction domain, and its clone keeps all of that. The row spec is a labelled row with its own identity (id,
-- classification, saved key) under the classpower domain, so it must name them, and the page side is then read as that. The read, the
-- value, the write (same saved key, same log) and the undo step compare as they are.
local PREVIEW_SWITCH = { ["menu2.classpower.class-power-preview.layer.guides"] = "Guides preview layer",
    ["menu2.classpower.class-power-preview.animation.toggle"] = "Animate Preview" }
-- Named exception 5b, a row the page side could only list as a tool button. The animation switch has no control of its own on the page
-- (the editor's row opened the preview, EditorPilot.OpenTool) and the editor's clone of the class power background color finds no
-- control (its saved key is a pattern, UnitEditorRows.Source), so both were buttons that wrote nothing. The group editor lists the growth
-- tiles, the custom anchor's Pick and Clear and the class and role priority rows of a group the same way (a tile, a button and a drag row
-- have no clone). The row spec is the real row (a switch, a swatch, a button, a position list), so the page's button must be that tool
-- button, named like the row, and the page side is then read as the row. Its write is the spec's: where the page's own control exists
-- (a tile and a button take a click, a drag row a drop on a slot) the saved key and the log must equal that control's, and the step it
-- records is the spec's own; otherwise the button wrote nothing and the row wrote the saved key named here (nil: none was owed).
local PAGE_TOOL = { ["menu2.classpower.class-power-preview.animation.toggle"] = { "general.classPowerPreviewAnimate" },
    ["menu2.opt.colors.advanced.class.power.editor.background.color"] = { "classPowerBgColorOverrides" },
    ["menu2.opt.colors.advanced.class.power.full.resource.color"] = { "classPowerColorOverrides" },
    ["menu2.opt.colors.advanced.class.power.resource.slots.mode"] = { "classPowerSlotColorModes" } }
local PAGE_TOOL_ROWS = { { "%.field%.growth%.option%.", "growth", "click" }, { "%.anchor%.custom%.clear$", "anchorToFrame", "click" },
    { "%.anchor%.custom%.pick$", nil, "click" }, { "%.class_priority%.row%.", "classOrder", "drag" },
    { "%.role_priority%.row%.", "roleOrder", "drag" }, { "%.spell%.tile%.slot%.1$", nil, "tile", "Frame" },
    { "%.scope%.use_msuf_now$", "blizzardFallbackMode", "click" } }
local function PageToolRule(control)
    if PAGE_TOOL[control] then return PAGE_TOOL[control] end
    for _, rule in ipairs(PAGE_TOOL_ROWS) do
        if control:find(rule[1]) then return rule end
    end
end
local function AsPageTool(setting, pageOut, specOut)
    if not PageToolRule(setting.control) or not pageOut.tool then return false end
    -- The spell tile grid (rule[4]) is a frame that holds the page's tiles, so it names no tool button: the page's row is the tool button
    -- of the first tile, which the grid lists in the tile's place.
    local grid = PageToolRule(setting.control)[4]
    assert(pageOut.type == "Button" and (grid and specOut.type == grid or pageOut.title == specOut.title)
        and specOut.schema.id == setting.control,
        "the page's row was expected to be a tool button named like its row spec: " .. Canon(pageOut) .. " vs " .. Canon(specOut))
    for key in pairs(pageOut) do pageOut[key] = nil end
    for key, value in pairs(specOut) do pageOut[key] = value end
    taken.pageTool = taken.pageTool + 1
    return true
end
-- The page's own control of such a row: a click on a tile or button, a drop of the row's first other slot (the first slot the list
-- would pick) on a drag row. The page builds no control for a class this client does not have.
local PageControl
local function PageToolWrite(setting)
    local rule = PageToolRule(setting.control)
    local widget = rule and rule[3] and PageControl(setting, true)
    if not widget then return end
    if rule[3] == "click" or rule[3] == "tile" then return select(2, Write(widget, setting, false, rule[3])) end
    -- The drag rows are laid out by the page's refresh (the saved order, the list on or off).
    local previous = M.editorGroupScope
    M.editorGroupScope = ui.scope
    M.RunEntryRefreshers(M.cache[setting.page], { force = true })
    M.editorGroupScope = previous
    local slot = widget._msuf2DragRow.slotIndex
    return select(2, Write(widget, setting, false, "drag", slot == 1 and 2 or 1))
end
-- The page's tile, when the click removed the selected custom buff: the page's refresh reads the selected spell with create (the Edit Spell
-- binder, SpellControls getTable), so it stores the stock onlyOwn = true again, which the saved flag reads as its default (OnlyMineGet:
-- ~= false) and the grid leaves unset. The page's write is read as the grid's, and only after the step is shown to be the removal.
local function TileDiff(diff, history)
    local same, count = diff:gsub("onlyOwn:false>true", "onlyOwn:false>nil")
    assert(count == 0 or history:find("Remove Custom Buff", 1, true), "a tile click set the stock onlyOwn without removing a custom buff: " .. diff)
    taken.tileDefault = taken.tileDefault + count
    return same
end
local function AsPageToolWrite(setting, pageWrite, specWrite, pageTool, specOut, counter, specParts)
    if not pageTool then return pageWrite end
    local rule = PageToolRule(setting.control)
    local greyed = specOut.enabled == false
    if greyed then
        -- A greyed row writes nothing. The page's tiles and drag rows are no gated control kind (Gates.ApplySections skips them), so
        -- they stay live while the frame is off; the row spec greys with the frame like every group row, and the page's write is not held to it.
        assert(specWrite:find("^{}|{}|{}|"), "a greyed row spec must write nothing: " .. specWrite)
    elseif counter then
        assert(rule[3] ~= "drag" or counter.diff ~= "{}", "dropping a row on another slot wrote nothing on the page: " .. setting.control)
        local pageDiff = rule[3] == "tile" and TileDiff(counter.diff, specParts.history) or counter.diff
        assert(pageDiff == specParts.diff and counter.log == specParts.log,
            "the page's control and the row spec wrote differently: " .. counter.diff .. "|" .. counter.log .. " vs " .. specWrite)
        -- A spell tile is the page's own handler on both sides: its undo steps are the same too.
        assert(rule[3] ~= "tile" or counter.history == specParts.history,
            "the page's tile and the grid's tile recorded different undo steps: " .. counter.history .. " vs " .. specParts.history)
    else
        assert(pageWrite:find("^{}|") and (not rule[1] or specWrite:find(rule[1], 1, true)),
            "the page's tool button was expected to write nothing and the row its saved key (" .. setting.control .. "): " .. pageWrite .. " vs " .. specWrite)
    end
    return specWrite
end
local function AsPreviewSwitch(setting, pageOut, specOut, pageTool)
    local label = PREVIEW_SWITCH[setting.control]
    if not label then return end
    assert(specOut.title == label and specOut.schema.labelKey == label and specOut.schema.applyDomain == "classpower"
        and specOut.command.controlId == setting.control and specOut.command.classification == "setting",
        "the preview switch's row spec must name its label and identity: " .. Canon(specOut))
    taken.previewSwitch = taken.previewSwitch + 1
    if pageTool then return end
    assert(pageOut.title == "" and pageOut.schema.applyDomain == "menuAction" and pageOut.command.controlId == nil,
        "the page's preview switch was expected to mirror no label or identity: " .. Canon(pageOut))
    pageOut.title, pageOut.schema.labelKey, pageOut.schema.applyDomain = specOut.title, specOut.schema.labelKey, specOut.schema.applyDomain
    pageOut.command.controlId, pageOut.command.classification = specOut.command.controlId, specOut.command.classification
    pageOut.command.settingKey = specOut.command.settingKey
end
-- Its write: the page records one undo step under the page's name ("classpower"), the row spec under the switch's label, as a click on
-- the labelled row does. The page's step is read under that label; the saved key and the log compare as they are.
local function AsPreviewWrite(setting, pageWrite, pageTool)
    local label = PREVIEW_SWITCH[setting.control]
    if not label or pageTool then return pageWrite end
    local old, new = "label=classpower,source=classpower:toggle:classpower", "label=" .. label .. ",source=classpower:toggle:" .. label
    local first, last = pageWrite:find(old, 1, true)
    assert(first, "the page's preview switch was expected to record its step as classpower: " .. pageWrite)
    return pageWrite:sub(1, first - 1) .. new .. pageWrite:sub(last + 1)
end
-- Named exception 6, the Class Power Colors rows the selected resource has no slot for. The page hides them in its refresh
-- (RefreshSlotControls: slot swatches past the resource's slot count, and with no slots the slot mode, the full pair and both resets),
-- but its editor clone keeps a hidden color swatch listed and enabled (UnitEditorRows.Source); the row spec lists the row greyed. So the
-- page's control must be hidden, the spec row greyed with no write, and the page side is then read as that.
local CP_SLOT_ROW = "^menu2%.opt%.colors%.advanced%.class%.power%.resource%.slots%.slot%.(%d+)$"
local CP_CHROME = { "resource%.slots%.mode$", "resource%.slots%.reset$", "full%.resource%.[a-z]+$" }
local function HiddenByShape(setting)
    local CP = M.ColorsPage
    if not setting.control:find("^menu2%.opt%.colors%.advanced%.class%.power%.") then return false end
    local count, hidden = CP.ClassPowerSlotCount(CP.ClassPowerToken()), false
    local slot = tonumber(setting.control:match(CP_SLOT_ROW))
    if slot then hidden = slot > count
    else
        for _, pattern in ipairs(CP_CHROME) do if setting.control:find(pattern) then hidden = count == 0 end end
    end
    if not hidden then return false end
    local record = assert(M.RuntimeControlCatalog.Get(setting.control), "the page built no control for " .. setting.control)
    assert(not record.widget:IsShown(), "the page shows " .. setting.control .. " though the resource has no such slot")
    taken.hiddenShape = taken.hiddenShape + 1
    return true
end
local function AsHiddenByShape(hidden, pageOut, specOut)
    if not hidden then return end
    assert(pageOut.enabled == true and pageOut.applied == true and specOut.enabled == false and specOut.applied == false,
        "a hidden class power row was expected enabled on the page clone and greyed on the row spec: " .. Canon(specOut))
    pageOut.enabled, pageOut.applied = false, false
end
local function AsHiddenWrite(hidden, pageWrite, specWrite)
    if not hidden then return pageWrite end
    assert(specWrite:find("^{}|{}|{}|"), "a greyed class power row must write nothing: " .. specWrite)
    return specWrite
end
-- Named exception 4, the group editor's "Needs:" line. A group editor clone of a page control carries no such line (GroupEditor.BuildRow
-- never wires UnitEditorRows.WireRefresh), a spec row with a reason does, as every unit editor row. So a greyed group spec row must show
-- the line the page's own reason gives (Turn on "X" -> Needs: X, Turn off "X" -> Needs: X off), be 16 px taller, and differ in nothing
-- else; the page side is then read as that.
local function AsPageNeeds(pageOut, specOut)
    if not GROUPS[SCOPE] or pageOut.needs ~= nil or specOut.needs == nil then return end
    local reason = pageOut.reason
    local on = reason and reason:match('^Turn on "(.+)" to change this%.$')
    local off = reason and not on and reason:match('^Turn off "(.+)" to change this%.$')
    local expected = on and M.Format("Needs: %s", on) or off and M.Format("Needs: %s off", off)
    assert(expected and specOut.needs == expected and specOut.height == pageOut.height + 16,
        "a greyed group spec row must show the page's reason as its Needs line: " .. Canon(specOut))
    pageOut.needs, pageOut.height = specOut.needs, specOut.height
    taken.groupNeeds = taken.groupNeeds + 1
end
-- Named exception 5, the inline colour list. The page's refresh sets the dropdown's list from ToTInlineColorOptions() (the NPC choice
-- greys with the NPC colour rules), so a page widget holds that list as a table; the row spec hands the same function to the dropdown,
-- which asks it whenever it opens. Both must offer the same choices (Describe compares them); only the list's holder differs.
local function AsPageValues(setting, pageOut, specOut)
    if not setting.control:find("%.inline_text%.color$") then return end
    assert(pageOut.preview == "table" and specOut.preview == "function", "the inline colour list changed its holder: " .. Canon(specOut.preview))
    pageOut.preview = specOut.preview
end
-- Named exception 6, Pet Target's Force Blizzard frame. Blizzard has no native Pet Target frame, so the search index gives the row no
-- section and the legacy clone cannot find the page's switch: it falls back to a tool row that opens the hidden page. The row spec is the
-- page's own switch, greyed (its gate is the unit, not the frame switch), and a click on it writes nothing, as the page's accept refuses.
local function NoNativeFrame(setting)
    return ui.scope == "pettarget" and setting.control:find("%.basics%.force_blizzard_frame$") ~= nil
end
local function CheckNoNativeFrame(setting)
    if not NoNativeFrame(setting) then return end
    local serving = Specs.rows
    local legacy = Build(setting, false)
    Specs.rows = serving
    assert(legacy._msuf2EditorTool and setting.section == nil, "the legacy Pet Target switch was expected to be a tool row: " .. setting.control)
    local widget = Build(setting, true)
    assert(widget:GetObjectType() == "CheckButton" and not widget:IsEnabled() and widget._msuf2AppliedEnabled == false,
        "the Pet Target spec switch must be the page's switch, greyed: " .. setting.control)
    local write = Write(widget, setting, true)
    assert(write:find("^{}|{}|"), "a click on the greyed Pet Target switch wrote: " .. write)
    taken.noNativeFrame = taken.noNativeFrame + 1
end
-- A fade slider's live label repaints from the editor's refresh, which runs outside its row's group scope (the page scope may be another
-- group's). Two groups hold two values and the repaint runs with the other group scoped: the label must still show the row's own.
local FADE_LABEL = { rangefadealpha = { "rangeFadeAlpha", "Out of range" }, offlinealpha = { "offlineAlpha", "Offline" } }
local fadeLabels = 0
local function CheckFadeLabelScope(setting)
    local fade = GROUPS[SCOPE] and FADE_LABEL[setting.control:match("%.field%.(%a+)$") or ""]
    if not fade then return end
    local other = SCOPE == "party" and "raid" or "party"
    assert(DB["gf_" .. other], "the fade label check needs the " .. other .. " group record")
    local before = Copy(DB)
    Conf(SCOPE)[fade[1]], DB["gf_" .. other][fade[1]] = 0.3, 0.8
    local widget, holder = Build(setting, true)
    Conf(SCOPE)[fade[1]] = 0.35
    local previous = M.editorGroupScope
    M.editorGroupScope = other
    holder.RefreshEditorRow()
    M.editorGroupScope = previous
    local label = widget._msuf2Title and widget._msuf2Title:GetText()
    assert(label == M.AlphaLabel(fade[2], 0.35), ("the fade label of %s read outside its group (%s): %s"):format(setting.control, SCOPE, tostring(label)))
    fadeLabels = fadeLabels + 1
    Restore(DB, before)
end

-- Whether a cell is compared as a plain row: not a page painter or selector (CheckPainter and CheckSelectors hold them) and, for a row the
-- page shows in some shapes only, a spell state that shows it. The default and frame states leave the spell to the world's defaults (none
-- on Mainline, a default icon spell on Vanilla and TBC), so whether the page shows these rows there varies; the spell states pin each shape.
local function Compared(setting, state)
    if SPELL.painter[setting.control] or SPELL.selector[setting.control] or setting.previewSize and not GROUPS[ui.scope]
        or NoNativeFrame(setting) then return false end
    local own = OWN_CONTROL[setting.control]
    return not (own and own.only) or state.match == SPELL.match and own.only[state.name] == true
end
-- The part a workspace selector's click left selected; the Spell indicators part (where the cell began) is selected again.
local function WorkspacePart(setting)
    if not SPELL.segment[setting.control] then return end
    local key = ui.inspectedKey
    ui:SelectPart("Spell indicators", false)
    return key
end
local function AsWorkspacePart(setting, pageKey, specKey)
    local part = SPELL.segment[setting.control]
    if not part then return end
    assert(pageKey == part and specKey == part, ("the workspace selector %s left %s (page) and %s (spec) selected, not %s")
        :format(setting.control, tostring(pageKey), tostring(specKey), part))
    taken.segment = taken.segment + 1
end
-- The page's own control of a row, built and gated as the group editor builds a page row (the editor takes it only when it can write for
-- it: a button row, a selector with no saved key and a control the page hides give a plain tool row).
PageControl = function(setting, optional)
    local previous = M.editorGroupScope
    M.editorGroupScope = ui.scope
    M.InvalidatePage(setting.page)
    local entry = assert(M.BuildPageEntry(setting.page, "editor"))
    local prepare = entry.editorSections and entry.editorSections[setting.section]
    if prepare then prepare() end
    local section = entry.sections and entry.sections[setting.section]
    if section then M.Widgets.EnsureSectionContent(section) end
    local gate = entry._msuf2FrameGate
    if not gate or gate.enabled ~= M.GroupPage.Bool(M.GroupPage.CurrentScope(), "enabled", false) then M.GroupPage.ApplyScopeEnabledGate(entry.context) end
    if section and section.RefreshEditorFeature then section.RefreshEditorFeature() end
    M.editorGroupScope = previous
    local record = M.RuntimeControlCatalog.Get(setting.control)
    if optional then return record and record.widget end
    return assert(record and record.widget, "the page built no control for " .. setting.control)
end
-- In every state that hides a control on the page, the page must hide it and the editor must list the row greyed.
local function CheckHidden(scope)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(Wanted(part.settings)) do
            local own = OWN_CONTROL[setting.control]
            if own and own.only and Specs.Row(setting, SpecScope(setting)) then
                for _, state in ipairs(STATES) do
                    if Fits(state, scope) and state.match == SPELL.match and not own.only[state.name] then
                        local before = Copy(DB)
                        if state.set then state.set(Conf(scope), DB, StateUnit(scope)) end
                        assert(not PageControl(setting):IsShown(), ("the page shows %s in %s, a state its row spec does not list"):format(setting.control, state.name))
                        assert(not Build(setting, true):IsEnabled(), ("the page hides %s in %s, but its row spec is enabled"):format(setting.control, state.name))
                        taken.hidden = taken.hidden + 1
                        Restore(DB, before)
                    end
                end
            end
        end
    end
end
-- The multi-spec selector (see SPELL.selector): the page's own dropdown against the row spec's, in the states that show it. Each is read
-- (kind, command, title, value, choices, enabled) and written the way every row is.
local function CheckSelectors(scope)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(Wanted(part.settings)) do
            if SPELL.selector[setting.control] and Specs.Row(setting, SpecScope(setting)) then
                for _, state in ipairs(STATES) do
                    if Fits(state, scope) and state.match and setting.control:find(state.match) and OWN_CONTROL[setting.control].only[state.name] then
                        local before = Copy(DB)
                        state.set(Conf(scope), DB, StateUnit(scope))
                        local function Observe(viaSpec)
                            local previous = M.editorGroupScope
                            M.editorGroupScope = ui.scope
                            pageBuilds = 0
                            local widget = viaSpec and Build(setting, true) or PageControl(setting)
                            assert(not viaSpec or pageBuilds == 0, "a spec selector row built a hidden page: " .. setting.control)
                            local values = type(widget.values) == "function" and widget.values() or widget.values
                            local choices = {}
                            for _, item in ipairs(values or {}) do choices[#choices + 1] = type(item) == "table" and (item.value or item[1]) or item end
                            local title, command = widget._msuf2Title or widget._msuf2Label, widget._msuf2CommandAction
                            local out = Canon({ kind = command.kind, id = command.controlId, class = command.classification, title = title and title:GetText(),
                                value = widget:GetValue(), choices = choices, enabled = widget:IsEnabled() })
                            out = out .. "|" .. Write(widget, setting, viaSpec)
                            M.editorGroupScope = previous
                            return out
                        end
                        local viaSpec = Observe(true)
                        local viaPage = Observe(false)
                        assert(viaSpec == viaPage, ("spec selector differs from the page's (%s, %s)\n  page: %s\n  spec: %s")
                            :format(setting.control, state.name, viaPage, viaSpec))
                        taken.selector = taken.selector + 1
                        Restore(DB, before)
                    end
                end
            end
        end
    end
end
-- The first write installs the history layer around the unit setter; later writes see the settled call chain.
do
    local before = Copy(DB)
    M.UnitPage.SetBool("player", "opacityEnabled", false, "MSUF2_UNIT_OPACITY", { alpha = true })
    mw:RunTimers()
    Restore(DB, before)
end
-- The first group write runs the lazy repair of the group records (RefreshAdditionalGroups), which seeds their Bars defaults
-- (absorbTextMode, enableAbsorbBar) once. Whichever build wrote first met that seeding, so a comparison saw it on one side only:
-- run it before the first comparison and keep its result, as a profile that has seen a write already has it.
for _, group in ipairs({ "party", "raid", "mythicraid" }) do
    if DB["gf_" .. group] then
        M.GroupPage.Set(group, "fadeInOnShow", true, "visual")
        M.GroupPage.Set(group, "fadeInOnShow", false, "visual")
        -- A page-side aura write refreshes the hidden aura page, whose Spell indicators part seeds this record; a spec row has no such part.
        local spec = M.GroupPage.EffectiveSpellSpec(group)
        if spec then M.GroupPage.GF().SpellIndicators.EnsureSpecConfig(M.GroupPage.SpellIndicators(group), spec) end
    end
end
mw:RunTimers()
local rows, presences, checks, resets, resetsLive = 0, 0, 0, 0, 0
local stepCases = { renamed = 0, added = 0, status = 0 }
local frameMark, gcLimit = nil, 0
local shapes = {}
local function RunScope(SCOPE)
local home = ui.inspectedKey
for _, part in ipairs(ui.parts) do
    -- A companion part is one owner group's; its rows write and enable only while that part is the selected one. So is the Spell
    -- indicators part, which saves a spell's defaults when it repaints: the parts after it are run from the part the editor opened on.
    if part.companion or part.key == "Spell indicators" then ui:SelectPart(part.key, false)
    elseif ui.inspectedKey == "Spell indicators" then ui:SelectPart(home, false) end
    for _, setting in ipairs(Wanted(part.settings)) do
        if Specs.Row(setting, SpecScope(setting)) and (not ui.mod.adapter.IsAvailable or ui.mod.adapter.IsAvailable(setting, SCOPE)) then
            rows = rows + 1
            CheckUnitSize(setting)
            CheckNoNativeFrame(setting)
            -- Drop the throwaway rows of the previous comparison, or the 32-bit test heap runs out once every family is in.
            local frames = mw.world.widgets.frames
            frameMark = frameMark or #frames
            -- A fired timer is released in the client; the stub keeps its callback in env.tickers (see IsVisible above).
            local tickers = mw.world.widgets.tickers
            for i = #tickers, 1, -1 do tickers[i] = nil end
            if #frames > frameMark then
                local dropped = {}
                for i = #frames, frameMark + 1, -1 do dropped[frames[i]] = true frames[i] = nil end
                -- A stub parent lists every child it ever had; a kept parent holds the throwaway ones at the tail.
                for _, frame in ipairs(frames) do
                    local children = frame.children
                    while children and dropped[children[#children] or false] do children[#children] = nil end
                end
                -- The editor caches its own rows by key; this test builds each row anew, so the page font lists hold them all.
                for _, entry in pairs(M.cache) do
                    local list = type(entry) == "table" and entry.fontStrings
                    if list then
                        local kept = {}
                        for _, fs in ipairs(list) do if not dropped[fs.parent] then kept[#kept + 1] = fs end end
                        entry.fontStrings = kept
                    end
                end
                -- A full collection of this large live heap costs more than the rows it frees: collect once it has grown 256 MB.
                if collectgarbage("count") > gcLimit then collectgarbage() gcLimit = collectgarbage("count") + 256 * 1024 end
            end
            for _, state in ipairs(STATES) do
              if Fits(state, SCOPE) and (not state.match or setting.control:find(state.match)) and Compared(setting, state) then
                local before = Copy(DB)
                -- The presence checks apply every state, the raising one included, without building the preview switch.
                raised = 0
                if state.set then state.set(Conf(SCOPE), DB, StateUnit(SCOPE)) end
                local legacyWidget, legacyHolder = Build(setting, false)
                local pageHidden = HiddenByShape(setting)
                -- A composite the editor never greys (the custom anchor box) shows no hover reason on either side.
                local legacyOut = Describe(legacyWidget, legacyHolder, legacyWidget._msuf2AppliedEnabled == false and PageReason(setting, SCOPE) or nil)
                local counter = PageToolWrite(setting)
                local legacyWrite = Write(legacyWidget, setting)
                local pageKey = WorkspacePart(setting)
                pageBuilds = 0
                local widget, holder = Build(setting, true)
                assert(pageBuilds == 0, "a spec row touched a hidden page: " .. setting.control)
                local specOut = Describe(widget, holder, M.Widgets.DisabledReasonText(widget))
                AsPageButton(setting, legacyOut, specOut)
                local pageTool = AsPageTool(setting, legacyOut, specOut)
                AsPageNeeds(legacyOut, specOut)
                AsPageValues(setting, legacyOut, specOut)
                AsPreviewSwitch(setting, legacyOut, specOut, pageTool)
                AsHiddenByShape(pageHidden and not pageTool, legacyOut, specOut)
                local legacy, described = Canon(legacyOut), Canon(specOut)
                assert(described == legacy, ("spec row differs from its page row (%s, %s)\n  page: %s\n  spec: %s")
                    :format(setting.control, state.name, legacy, described))
                pageBuilds, built = 0, {}
                if setting.previewSize and widget._msuf2EditorTool then ClearSizeHandle() end
                local specWrite, specParts = Write(widget, setting, true)
                if setting.previewSize and widget._msuf2EditorTool then CheckPreviewField(setting, specWrite) end
                if widget._msuf2EditorTool and setting.control:find(".preview.selection.", 1, true) then
                    -- The aura list tool selects a part of the editor, which builds that part's other (not yet spec) rows;
                    -- the preview selection tools open from the spec alone and must build no page.
                    assert(pageBuilds == 0, "a spec tool row built a hidden page when opened: " .. setting.control)
                end
                AsWorkspacePart(setting, pageKey, WorkspacePart(setting))
                legacyWrite = AsPageToolWrite(setting, legacyWrite, specWrite, pageTool, specOut, counter, specParts)
                legacyWrite = AsHiddenWrite(pageHidden, AsPreviewWrite(setting, legacyWrite, pageTool), specWrite)
                assert(specWrite == legacyWrite,("spec write differs from the page write (%s, %s)\n  page: %s\n  spec: %s")
                    :format(setting.control, state.name, legacyWrite, specWrite))
                checks = checks + 1
                local shape = (widget._msuf2CommandAction and widget._msuf2CommandAction.kind) or (widget._msuf2EditorTool and "tool")
                    or (widget:GetObjectType() == "EditBox" and "composite") or "button"
                local seen = shapes[shape] or { rows = {}, writes = 0 }
                shapes[shape] = seen
                seen.rows[setting.control] = true
                if specWrite:find("^{1=DB") or specWrite:find("true|", 1, true) then seen.writes = seen.writes + 1 end
                Restore(DB, before)
                M.colorsCPToken = nil
              end
            end
            CheckFadeLabelScope(setting)
        end
        -- A part reset collects only the settings the editor lists (UnitEditorReset, Changes).
        local access = Specs.Row(setting, SpecScope(setting)) and (not ui.mod.adapter.IsAvailable or ui.mod.adapter.IsAvailable(setting, SCOPE))
            and Specs.RowAccess(setting, SpecScope(setting))
        -- A group has no part reset (the group editor adapter has no ResetPart); its parts keep no reset binding to compare.
        if access and not GROUPS[SCOPE] and access.declaration.writes and #access.declaration.writes.keys == 1 then
            -- Part reset: the binding a reset takes for this setting, from the spec and from the hidden page.
            local value, default = access.get(), nil
            if access.kind == "toggle" then default = not value
            elseif access.kind == "slider" then
                local range = access.declaration.range
                default = value == range[1] and range[2] or range[1]
            elseif access.kind == "dropdown" then
                local values = access.decl.values or access.decl.row[4][2]
                for _, item in ipairs(type(values) == "function" and values() or values or {}) do
                    local candidate = type(item) == "table" and (item.value ~= nil and item.value or item[1]) or item
                    if candidate ~= value then default = candidate break end
                end
            end
            if default ~= nil then
                local function Reset(viaSpec)
                    local rows = Specs.rows
                    if not viaSpec then Specs.rows = {} M.InvalidatePage(setting.page) end
                    M.UnitEditorAuraRows.Release()
                    local change = { setting = { savedKey = access.declaration.writes.keys[1], kind = access.kind,
                        page = setting.page, control = setting.control, key = setting.key, prepareKind = setting.prepareKind,
                        prepareValue = setting.prepareValue, section = setting.section, label = setting.label,
                        ownerFlag = setting.ownerFlag, status = setting.status, textSlot = setting.textSlot }, value = value, default = default }
                    local binding, invoke = M.UnitEditorReset.Binding(change, SCOPE)
                    Specs.rows = rows
                    if not binding then return "refused" end
                    M.ClearHistory()
                    applyLog = {}
                    local before = Copy(DB)
                    if invoke then invoke(binding.set, default) else binding.set(default) end
                    mw:RunTimers()
                    local out = Canon(Diff(before, DB, "DB", {})) .. "|" .. Canon(applyLog) .. "|" .. History()
                    applyLog = nil
                    Restore(DB, before)
                    M.UnitEditorAuraRows.Release()
                    return out
                end
                local viaSpec = Reset(true)
                local viaPage = Reset(false)
                if viaPage == "refused" and setting.control:find("animation.toggle", 1, true) then
                    -- The page's animation tool button has no reset binding; the switch resets its flag (the catalog row carries a factory value).
                    assert(viaSpec:find("general.classPowerPreviewAnimate", 1, true), "the animation switch's reset wrote no flag: " .. viaSpec)
                    viaPage = viaSpec
                end
                assert(viaSpec == viaPage, ("spec reset differs from the page reset (%s)\n  page: %s\n  spec: %s")
                    :format(setting.control, viaPage, viaSpec))
                resets = resets + 1
                if viaSpec ~= "refused" then resetsLive = resetsLive + 1 end
            end
        end
        -- A list switch is answered by its presence spec or, when it has none, by its row spec (Specs.Access falls back to
        -- Specs.RowAccess); the page side blanks both registries, so it reads, enables and writes through the hidden page.
        -- A companion tab's switch is not served from a spec yet.
        local specScope = SpecScope(setting)
        local spec = Specs.PresenceFor(setting, specScope)
        -- The part's own switch and the child switches of a multi-element part (gloss, absorb, text show, ...) are list switches.
        local isSwitch = part.presence == setting
        for _, switch in ipairs(part.switches or {}) do isSwitch = isSwitch or switch == setting end
        local viaRow = (not spec or spec.fromRow) and isSwitch and not part.companion and Specs.RowAccess(setting, specScope)
        if (spec and (spec.row or spec.read)) or viaRow then
            presences = presences + 1
            local adapter = ui.mod.adapter
            for _, state in ipairs(STATES) do
              if Fits(state, SCOPE) then
                local before = Copy(DB)
                if state.set then state.set(Conf(SCOPE), DB, StateUnit(SCOPE)) end
                local presence, serving = Specs.presence, Specs.rows
                local function Observe(blank)
                    applyLog, pageBuilds = {}, 0
                    -- The group editor answers its list switches through its adapter, the unit editor through the rows module.
                    local Read = GROUPS[SCOPE] and function() return adapter.Presence(part, SCOPE) end
                        or function() return Rows.ReadPresence(setting, specScope) end
                    local out = { read = Read(), enabled = GROUPS[SCOPE] and adapter.CanToggle(part, SCOPE) and true or false }
                    if not GROUPS[SCOPE] then out.enabled = Rows.PresenceEnabled(setting, specScope) end
                    local snapshot = Copy(DB)
                    M.ClearHistory()
                    out.set = GROUPS[SCOPE] and adapter.SetPresence(part, SCOPE, not out.read)
                        or not GROUPS[SCOPE] and Rows.SetPresence(setting, specScope, not out.read)
                    -- A group switch without a spec is greyed by no one: the hidden page answers by taking or refusing the click.
                    if GROUPS[SCOPE] and blank then out.enabled = out.set == true end
                    assert(blank or not viaRow or pageBuilds == 0, "a list switch served by its row spec built a hidden page: " .. setting.control)
                    mw:RunTimers()
                    out.after = Read()
                    local steps
                    out.diff, out.log, out.history, steps = Diff(snapshot, DB, "DB", {}), applyLog, History()
                    applyLog = nil
                    Restore(DB, snapshot)
                    -- The aura rows read a cached copy of the profile that only a write drops; the restore above is no write.
                    M.UnitEditorAuraRows.Release()
                    return Canon(out), out, steps
                end
                local viaSpec, specOut, specSteps = Observe(false)
                Specs.presence, Specs.rows = {}, {}
                local viaPage, pageOut, pageSteps = Observe(true)
                Specs.presence, Specs.rows = presence, serving
                local case = viaRow and viaSpec ~= viaPage and StepCase(setting.control)
                if case then
                    AsOwnStep(case, viaRow, specOut, pageOut, pageSteps, specSteps)
                    viaSpec, viaPage = Canon(specOut), Canon(pageOut)
                    stepCases[case] = stepCases[case] + 1
                end
                assert(viaSpec == viaPage, ("spec presence differs from the page switch (%s, %s)\n  page: %s\n  spec: %s")
                    :format(setting.control, state.name, viaPage, viaSpec))
                checks = checks + 1
                Restore(DB, before)
              end
            end
        end
    end
end
end
-- A part's colors palette: the options the spec names must be the options the hidden page registers on its card
-- (title, note, targets, relevance, context, text settings), under each health color scheme, with a matched resource background,
-- a pet that paints with the player's class color, the castbar overrides and the status colors on.
local palettes, paletteTargets = 0, 0
local PALETTE_STATES = {
    { name = "default" },
    { name = "class", set = function(conf) conf.healthColorMode = "class" end },
    { name = "gradient", set = function(conf) conf.healthColorMode = "gradient" end },
    { name = "unified", set = function(conf) conf.healthColorMode = "unified" end },
    { name = "dark", set = function(conf) conf.healthColorMode = "dark" end },
    { name = "matched resource", set = function(conf, db) conf.healthColorMode = "global" db.general.powerBarBgMatchBarColor = true end },
    { name = "pet player class", set = function(conf, db) conf.healthColorMode = "class" db.general.petFrameUsePlayerClassColor = true end },
    { name = "health change styles", set = function(conf) conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle = "ember", "glow", "flare" end },
    { name = "castbar overrides", set = function(_, db)
        db.general.playerCastbarOverrideEnabled, db.general.playerCastbarOverrideMode = true, "CUSTOM"
        db.general.focusCastbarOverrideEnabled = true
    end },
    { name = "castbar icon border", set = function(_, db)
        for _, prefix in pairs(M.UnitPage.CastbarSpecKit.prefix) do db.general[prefix .. "IconBorderStyle"] = "CASTBAR" end
    end },
    { name = "status colors own", set = function(conf) conf.levelIndicatorDifficultyColor, conf.threatIndicatorColorCurve = false, false end },
}
local PALETTE_PARTS = { Opacity = true, ["Whole frame"] = true, Health = true, Castbar = true, ["Castbar icon"] = true,
    ["Castbar text"] = true, ["Cast target text"] = true, ["Castbar time"] = true }
-- One option set as the editor opens it: the text settings resolve their reference and context functions.
local function ObserveOptions(opts)
    local targets = {}
    for i, target in ipairs(opts.getTargets and opts.getTargets() or {}) do targets[i] = Canon(target) paletteTargets = paletteTargets + 1 end
    local text = opts.textSettings and Copy(opts.textSettings)
    for _, field in ipairs({ "colorReferences", "colorContext" }) do
        if text and type(text[field]) == "function" then text[field] = text[field]() end
    end
    return Canon({ title = opts.title, note = opts.note, historyLabel = opts.historyLabel, historySource = opts.historySource,
        maxTargets = opts.maxTargets, relevant = opts.isRelevant and opts.isRelevant(), context = opts.context and opts.context() or {},
        targets = targets, textSettings = text })
end
local function ObserveSets(sets)
    local out = {}
    for key, opts in pairs(sets) do out[key] = ObserveOptions(opts) end
    return out
end
-- The option sets each part's hidden page section registers, keyed as the palette spec keys them.
local function PagePaletteSets(page, part)
    local function Section(id)
        local prepare = page.editorSections and page.editorSections[id]
        if prepare then prepare() end
        local section = page.sections[id]
        if section then M.Widgets.EnsureSectionContent(section) end
        return section
    end
    local function Options(shortcut) return shortcut and shortcut._msuf2ContextColorOptions end
    local sets = {}
    if part.key == "Opacity" or part.key == "Whole frame" then
        for key, shortcut in pairs(Section("transparency")._msuf2EditorAlphaShortcuts) do
            if part.key == "Opacity" or key == "resource" then sets[key] = Options(shortcut) end
        end
    end
    if part.key == "Whole frame" or part.key == "Health" then sets.frame = Options(Section("frame_basics")._msuf2ContextColorShortcut) end
    if part.key:find("^Cast") then
        local section = Section("castbar")
        if not section then return nil end
        for key, shortcut in pairs(section._msuf2EditorCastbarShortcuts) do sets[key] = Options(shortcut) end
    end
    return sets
end
local function CheckPalette(scope)
    -- The part palette registry is the unit editor's (the page it is compared with is a unit page).
    if GROUPS[scope] or scope == "all frames" then return end
    local wanted = {}
    for _, part in ipairs(ui.parts) do
        if (PALETTE_PARTS[part.key] or part.status) and #Wanted(part.settings) > 0 then wanted[#wanted + 1] = part end
    end
    if #wanted == 0 then return end
    for _, state in ipairs(PALETTE_STATES) do
        local before = Copy(DB)
        if state.set then state.set(DB[scope], DB, scope) end
        M.InvalidatePage("uf_" .. scope)
        local page = assert(M.BuildPageEntry("uf_" .. scope, "editor"))
        for _, part in ipairs(wanted) do
            local indicator = part.status and M.UnitPage.FindStatusSpec(scope, part.status)
            local palette = Specs.Palette(part)
            local viaPage, viaSpec
            if palette then
                local pageSets = PagePaletteSets(page, part)
                pageBuilds = 0
                local specSets = palette({ unit = scope, ui = ui })
                assert(pageBuilds == 0, "a palette spec touched a hidden page")
                assert((pageSets == nil) == (specSets == nil), ("palette spec and page disagree on a castbar (%s, %s)"):format(scope, part.key))
                if pageSets then
                    viaPage, viaSpec = ObserveSets(pageSets), {}
                    for key in pairs(pageSets) do viaSpec[key] = ObserveOptions(assert(specSets[key], "palette lacks " .. part.key .. "." .. key)) end
                end
            elseif indicator and (indicator.textIndicator or indicator.inlineName or indicator.statusTextState) then
                local prepare = page.editorSections and page.editorSections.status_icons
                if prepare then prepare() end
                local section = page.sections.status_icons
                M.Widgets.EnsureSectionContent(section)
                viaPage = { status = ObserveOptions(section.EditorStatusTextOptions(indicator)) }
                pageBuilds = 0
                viaSpec = { status = ObserveOptions(M.UnitPage.EditorStatusTextOptions(scope, indicator)) }
                assert(pageBuilds == 0, "the status text options touched a hidden page")
            end
            for key, observed in pairs(viaPage or {}) do
                assert(viaSpec[key] == observed, ("palette spec differs from its page options (%s, %s.%s, %s)\n  page: %s\n  spec: %s")
                    :format(scope, part.key, key, state.name, observed, viaSpec[key]))
                palettes = palettes + 1
            end
        end
        Restore(DB, before)
    end
    -- The header actions come from the spec alone: no page is built to list them or to open their pickers.
    local active, inspected, openText = M.activeKey, ui.inspectedKey, M.Widgets.OpenTextQuickSettings
    M.activeKey, M.Widgets.OpenTextQuickSettings = "uf_editor", function() end
    for _, part in ipairs(wanted) do
        pageBuilds = 0
        ui.inspectedKey = part.key
        local actions = ui.mod.adapter.Actions(part, scope, ui)
        for _, action in ipairs(actions or {}) do
            if action.palette then action.click({}) end
        end
        assert(pageBuilds == 0, "a palette header action built a hidden page: " .. part.key)
        assert(part.key ~= "Opacity" or #actions == 2, "the Opacity header actions lost an action")
    end
    M.activeKey, ui.inspectedKey, M.Widgets.OpenTextQuickSettings = active, inspected, openText
end
-- The Colors button of a part with spec color rows: the targets it opens (label, color, opacity, gate) and what a
-- pick writes (saved values, apply requests, undo step) from the spec and from the hidden pages.
local partPalettes, painters = 0, 0
-- The color shortcut rows (a three-dot button that opens the painter) among them: the targets a click opens (label, history
-- name, color, capture) and what a pick writes and a cancel restores (saved values, apply requests, undo step), from the spec row
-- and the hidden page's row under every state that matches. The spec build and its click touch no hidden page. The picker window
-- is not drawn in this world, so a click on a shortcut (here and in RunScope) only has to reach it.
M.Widgets.OpenContextColors = function() end
local function CheckPainter(scope)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(Wanted(part.settings)) do
            local resolve = (setting.color or SPELL.painter[setting.control]) and Specs.Row(setting, SpecScope(setting))
            local env = { ctx = { key = setting.page, refreshers = {} }, unit = Specs.UnitOf(setting, SpecScope(setting)), width = 280, setting = setting }
            for _, state in ipairs(resolve and Specs.Resolve(resolve, env).painter and STATES or {}) do
                if Fits(state, scope) and (not state.match or setting.control:find(state.match)) then
                    local before = Copy(DB)
                    if state.set then state.set(Conf(scope), DB, StateUnit(scope)) end
                    local function Observe(viaSpec)
                        -- A spell color's page side is the page's own shortcut (SPELL.painter), clicked, read and written inside the group.
                        local page = not viaSpec and SPELL.painter[setting.control]
                        local previous = M.editorGroupScope
                        if page then M.editorGroupScope = ui.scope end
                        local widget = page and PageControl(setting) or Build(setting, viaSpec)
                        local open, captured = M.Widgets.OpenContextColors, nil
                        M.Widgets.OpenContextColors = function(_, opts, targets) captured = { opts = opts, targets = targets } end
                        pageBuilds = 0
                        widget:Click("LeftButton")
                        M.Widgets.OpenContextColors = open
                        assert(not viaSpec or pageBuilds == 0, "a spec painter row built a hidden page: " .. setting.control)
                        local opts = captured and captured.opts or {}
                        -- The page's shortcut hands the picker its options alone (it resolves the targets from them) and hides itself while
                        -- the color is not relevant; the editor lists the row greyed.
                        local list = captured and (captured.targets or opts.getTargets()) or {}
                        local relevant = not page or widget._msuf2ContextColorOptions.isRelevant() ~= false
                        local out = { enabled = widget:IsEnabled() and relevant, title = opts.title, note = opts.note, source = opts.historySource,
                            max = opts.maxTargets, targets = {} }
                        for i, target in ipairs(list) do
                            local snapshot = Copy(DB)
                            local saved = target.captureState and target.captureState()
                            local entry = { label = target.label, history = target.historyLabel, rgb = { target.getRGB() }, capture = Canon(saved) }
                            M.ClearHistory()
                            applyLog = {}
                            target.setRGB(0.11, 0.22, 0.33)
                            mw:RunTimers()
                            entry.write = Canon(Diff(snapshot, DB, "DB", {})) .. "|" .. Canon(applyLog) .. "|" .. History()
                            if target.restoreState then
                                target.restoreState(saved)
                                mw:RunTimers()
                            end
                            entry.cancel = Canon(Diff(snapshot, DB, "DB", {}))
                            applyLog = nil
                            Restore(DB, snapshot)
                            out.targets[i] = entry
                        end
                        M.editorGroupScope = previous
                        return Canon(out), #out.targets
                    end
                    local viaSpec, count = Observe(true)
                    local viaPage = Observe(false)
                    assert(viaSpec == viaPage, ("spec painter differs from the page painter (%s, %s)\n  page: %s\n  spec: %s")
                        :format(setting.control, state.name, viaPage, viaSpec))
                    assert(count == 1 or viaSpec:find("enabled=false", 1, true), "the painter row opened no target: " .. setting.control)
                    painters = painters + 1
                    if SPELL.painter[setting.control] then taken.spellPainter = taken.spellPainter + 1 end
                    Restore(DB, before)
                end
            end
        end
    end
    if painters > 0 then print(("painter checks %s %s: %d"):format(client, scope, painters)) end
end
-- Named exception 4, the corner color's undo state. The page's swatch hands the picker the slot's raw record state; the row spec's
-- provider (Specs.CaptureColor) hands it that same state with the restore function that owns it. The state itself must be equal.
local function CapturedState(target, viaSpec)
    local capture = { target.captureState() }
    if not (viaSpec and target.label == "Custom spell color") then return Canon(capture) end
    local held = capture[1]
    assert(#capture == 1 and type(held) == "table" and type(held[1]) == "function", "the spec capture was expected to carry its restore function")
    return Canon({ held[2] })
end
-- Named exception 6b, the Class resource part's colors palette, which lists the same rows as exceptions 5b and 6 settle: the page lists a
-- slot swatch its refresh hid (its clone stays enabled) and no Full or Background color (their clones are tool buttons), the row spec the
-- reverse (a greyed slot is no target, Full and Background are). The page must list every slot, the spec none past the resource's
-- slots and both the two colors; the other targets (their capture, write, log and undo step) compare as they are.
local function AsClassPowerPalette(out, viaSpec)
    local CP = M.ColorsPage
    local count, kept = CP.ClassPowerSlotCount(CP.ClassPowerToken()), {}
    for _, target in ipairs(out.targets) do
        local slot = tonumber(target.label)
        local only = target.label == "Full" or target.label == "Background"
        assert(viaSpec or not only, "the page's palette was expected to list no Full or Background color")
        assert(not (viaSpec and slot and slot > count), "the spec palette listed a slot the resource does not have")
        if not (viaSpec and only or not viaSpec and slot and slot > count) then kept[#kept + 1] = target end
    end
    out.targets, out.count = kept, #kept
end
local function CheckPartPalette(scope)
    CheckPainter(scope)
    -- The states that turn on the lanes and overrides whose colors a palette lists.
    local states = {}
    for _, candidate in ipairs(STATES) do
        if candidate.name == "aura bars custom" or candidate.name == "castbar color overrides on" or candidate.name == "bars on"
            or candidate.name == "corner custom" then
            states[#states + 1] = candidate
        end
    end
    for _, part in ipairs(ui.parts) do
        local colors = {}
        for _, setting in ipairs(Wanted(part.settings)) do
            if setting.color and Specs.Row(setting, SpecScope(setting)) then colors[#colors + 1] = setting end
        end
        if #colors > 0 then
            local function Observe(viaSpec)
                local rows = Specs.rows
                if not viaSpec then
                    Specs.rows = {}
                    for _, setting in ipairs(colors) do M.InvalidatePage(setting.page) end
                end
                M.UnitEditorAuraRows.Release()
                local open, captured = M.Widgets.OpenContextColors, nil
                M.Widgets.OpenContextColors = function(_, opts, targets) captured = { opts = opts, targets = targets } end
                local inspected = ui.inspectedKey
                ui.inspectedKey = part.key
                pageBuilds = 0
                local action = assert(M.EditorRows.PartPalette(ui, part, colors), "no colors action for " .. part.key)
                action.click({})
                M.Widgets.OpenContextColors = open
                if viaSpec and captured then local names = {} for name in pairs(built) do names[#names + 1] = name end assert(pageBuilds == 0, "a spec color palette built a hidden page: " .. part.key .. " " .. table.concat(names, ",")) end
                local out = { title = captured and captured.opts.title, count = captured and #captured.targets or 0, targets = {} }
                for i, target in ipairs(captured and captured.targets or {}) do
                    local read = { target.getRGB() }
                    local entry = { label = target.label, rgb = read, opacity = not not target.hasOpacity, enabled = target.isEnabled(),
                        capture = target.captureState and CapturedState(target, viaSpec) or false }
                    M.ClearHistory()
                    applyLog = {}
                    local before = Copy(DB)
                    target.setRGB(0.11, 0.22, 0.33, target.hasOpacity and 0.44 or nil)
                    mw:RunTimers()
                    entry.write = Canon(Diff(before, DB, "DB", {})) .. "|" .. Canon(applyLog) .. "|" .. History()
                    applyLog = nil
                    Restore(DB, before)
                    M.UnitEditorAuraRows.Release()
                    out.targets[i] = entry
                end
                ui.inspectedKey = inspected
                Specs.rows = rows
                if part.key == "Class resource" and captured then AsClassPowerPalette(out, viaSpec) end
                return Canon(out), out.count
            end
            local before = Copy(DB)
            for _, state in ipairs(states) do
                if Fits(state, scope) then state.set(Conf(scope), DB, StateUnit(scope)) end
            end
            local viaSpec, count = Observe(true)
            local viaPage = Observe(false)
            assert(viaSpec == viaPage, ("spec colors palette differs from the page palette (%s, %s)\n  page: %s\n  spec: %s")
                :format(scope, part.key, viaPage, viaSpec))
            -- A lane the unit does not show has no enabled color: the header then reveals the part instead of opening a picker.
            assert(count > 0 or scope ~= "target", "the colors palette of " .. part.key .. " had no target")
            if count > 0 then partPalettes = partPalettes + 1 end
            Restore(DB, before)
        end
    end
end
for index, scope in ipairs(SCOPES) do
    if index > 1 then ui:SetScope(scope) mw:RunTimers() end
    RunScope(scope)
    CheckHidden(scope)
    CheckSelectors(scope)
    CheckPalette(scope)
    CheckPartPalette(scope)
end
local names = {}
for shape, seen in pairs(shapes) do
    local count = 0
    for _ in pairs(seen.rows) do count = count + 1 end
    names[#names + 1] = ("%s=%d rows/%d writes"):format(shape, count, seen.writes)
end
table.sort(names)
print("shapes: " .. table.concat(names, ", "))
-- Not every scope has every shape (the Visibility segment is Target's); Target must show them all.
-- Aura bars (the color rows) exist on the Retail clients only.
local RETAIL = client == "Mainline" or client == "Forever"
for _, shape in ipairs(SCOPES[1] == "target" and not filter and REQUIRED_SHAPES or {}) do
  if RETAIL or shape ~= "color" then
    assert(shapes[shape] and shapes[shape].writes > 0, "no spec row of shape " .. shape .. " wrote a value")
  end
end
if filter then
    assert(rows + presences > 0, "the filter matched no spec row: " .. filter)
else
    -- All frames and a group serve the rows their specs reach (the shared Bars/Fonts/Colors specs, the group rows a builder ports).
    -- The floors sit just under what each cell exercises today (row specs, presence specs), so a scope that stops reaching its specs fails.
    local FLOORS = { ["all frames"] = { 70, 1 }, party = { 75, 3 }, raid = { 75, 3 }, mythicraid = { 75, 3 },
        pets = { 1, 0 }, friendlyBoss = { 1, 0 }, priority = { 1, 0 } }
    local floors = FLOORS[SCOPES[1]]
    assert(rows >= (floors or { 25 })[1] and presences >= (floors or { 0, 1 })[2], "no spec rows were exercised")
    assert(floors or palettes >= 6 and paletteTargets >= 12, "no palette targets were compared")
end
print(("PASS editor spec equivalence %s%s: %d row specs, %d presence specs, %d state checks (undo step cases: %d renamed, " ..
    "%d added, %d status), %d reset bindings (%d taken), %d palette checks, %d part palettes, exceptions taken: " ..
    "%d own controls, %d preview fields, %d group buttons, %d group needs lines, %d hidden spell states, %d workspace selectors, " ..
    "%d spell painters, %d spell selectors, %d Pet Target native-frame switches, %d preview switches, %d hidden class power rows, " ..
    "%d page tool buttons (%d spell tile defaults); %d fade labels read in their group")
    :format(client, filter and " (filter " .. filter .. ")" or "", rows, presences, checks, stepCases.renamed, stepCases.added,
        stepCases.status, resets, resetsLive, palettes, partPalettes, taken.own, taken.previewField, taken.groupButton, taken.groupNeeds,
        taken.hidden, taken.segment, taken.spellPainter, taken.selector, taken.noNativeFrame, taken.previewSwitch, taken.hiddenShape,
        taken.pageTool, taken.tileDefault, fadeLabels))
