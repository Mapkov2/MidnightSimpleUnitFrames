-- Every row spec and every presence spec with a write is built and written in one world, in every state that opens one of its
-- gates, and held to what the spec itself says: one control identity, a gate its widget shows, no write while greyed, the saved key it
-- owes, one undo step, and no hidden page touched. The page twin this once compared with is gone from the menu; the spec-to-page
-- equivalence was proven once on the last tree that still had it (snapshots/pre-d1, 35 cells). An optional fourth argument is a Lua
-- pattern: only settings whose control id matches it are checked (a fast rerun of one family); without it the whole scope runs, and
-- that run is the gate.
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
        -- The Classic clients have the pet experience API; without it the pet XP runtime (Game/Classic/UnitFrames/MSUF_UF_PetXP.lua) returns
        -- before it exports the refresh that the Pet XP status row requires, and the pet's Visibility part reset records no undo step.
        if world.client.isClassic then env.GetPetExperience = function() return 0, 100 end end
        -- Native FlipBook geometry is absent from the shared widget emulator; the spell states draw an icon glow in the group preview.
        world.widgets.Methods.SetFlipBookFrameWidth = function(self, width) self.flipBookFrameWidth = width end
        world.widgets.Methods.SetFlipBookFrameHeight = function(self, height) self.flipBookFrameHeight = height end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, env = mw.M, mw.env
-- The widget stub keeps two things the client frees: IsVisible answers the frame's own flag (the client needs every ancestor shown), so
-- a preview under a hidden parent activates and registers its CONFIG_APPLIED listener for good; and a fired timer stays in
-- env.tickers with its callback. Both grow the heap with every row this test builds and drops.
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
-- All frames and Player list the GCD bar part only where the client has the C-side GCD duration; the test world lacks it. Stubbed after boot
-- (in beforeCore it breaks MSUF_PortraitMedia.lua), on Mainline, whose client has it, for every scope of the run: the page latches its
-- answer for the process.
if client == "Mainline" then rawset(env.C_Spell, "GetSpellCooldownDuration", function() end) end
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
-- A unit whose frame ships off (the world's default profile decides) greys every row until its frame is on.
local SHIPS_OFF = {}
for _, scope in ipairs(SCOPES) do SHIPS_OFF[scope] = not GROUPS[scope] and not Specs.FrameOn(scope) end
local ui, editorIsGroup
-- A group scope is held by the group editor, every other scope by the unit editor: a scope of the other kind needs the other editor.
local function OpenEditor(scope)
    local group = GROUPS[scope] == true
    -- The group editor counts its part resets against the factory profile as it opens, and the test world has no profile codec: the profile
    -- it starts with stands in as the factory profile (the first read keeps it).
    if group then mw.core.MSUF_CreateFactoryDefaultProfile = function() return M.DeepCopy(env.MSUF_DB) end end
    if ui and group == editorIsGroup then
        ui:SetScope(scope)
        mw:RunTimers()
    else
        ui = assert(group and M.GroupEditor.Open(scope) or not group and M.EditorPilot.Open(scope))
        editorIsGroup = group
        mw:RunTimers()
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui.listScroll:SetSize(220, 470)
        ui:Layout()
    end
    -- A client without a group scope (Forever has no Mythic Raid tab) opens the editor on its first one: nothing to compare.
    assert(not group or ui.scope == scope, "this client offers no " .. scope .. " scope")
end
OpenEditor(SCOPE)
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
    if state.name == "group gradients on" then return GROUPS[scope] == true end
    if state.name == "frame on" then return GROUPS[scope] or SHIPS_OFF[scope] end
    return not GROUPS[scope] or GROUP_STATES[state.name]
end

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
        -- Most saved scalars are identical. Avoid constructing a path for every unchanged field on every click.
        for key, value in pairs(a) do
            if value ~= b[key] then Diff(value, b[key], path .. "." .. tostring(key), out) end
        end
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

-- What each spec-side check took, for the PASS line.
local taken = { previewField = 0, groupButton = 0, groupNeeds = 0, hidden = 0, segment = 0, spellPainter = 0, selector = 0,
    previewSwitch = 0, hiddenShape = 0, owed = 0, ephemeral = 0, greyed = 0 }

-- A dynamic provider can supply headings and disabled entries. Never send the entry table itself to a setter.
local function Choice(item)
    if type(item) ~= "table" then return item end
    if item.header or item.categoryHeader then return end
    local disabled, enabled = item.disabled, item.enabled
    if type(disabled) == "function" then disabled = disabled(item) ~= false end
    if disabled == nil then
        if type(enabled) == "function" then enabled = enabled(item) or false end
        disabled = enabled == false
    end
    if disabled then return end
    if item.value ~= nil then return item.value end
    if item.key ~= nil then return item.key end
    if item[2] ~= nil then return item[2] end
    return item[1]
end
local function Choices(values)
    if type(values) == "function" then values = values() end
    assert(type(values) == "table", "dropdown provider is inactive or returned no list")
    return values
end
local function Describe(widget, holder, reason)
    local out = { type = widget:GetObjectType(), kind = widget._msuf2ControlKind, height = holder:GetHeight() }
    -- The greyed row's "Needs:" line: a spec row must carry the page's disabled reason (decl.reason).
    out.needs = holder.needsLine and holder.needsLine:IsShown() and holder.needsLine.needs or nil
    out.needsKey = out.needs and holder.needsLine.goal and holder.needsLine.goal.key
    -- The All frames note an enabled row showed on that line ("All frames ›", "Custom - All frames ›") is gone: an own row shows
    -- the orange mark and its All frames button instead (UnitEditorOverrides.StyleActions).
    local goal = out.needs and holder.needsLine.goal
    assert(not (goal and goal.scope == "all frames" and (out.needs:find("^All frames ›") or out.needs:find("^Custom %- All frames"))),
        "an All frames note came back: " .. tostring(out.needs))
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
        out.choices = {}
        for _, item in ipairs(Choices(widget.values)) do out.choices[#out.choices + 1] = Choice(item) end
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

local function Build(setting)
    -- The aura rows read a snapshot of the profile; this test edits the saved tables in place between builds.
    M.UnitEditorAuraRows.Release()
    -- The aura model seeds its default filters once per saved table; seed them at the start of every build, so a row's
    -- write does not meet the seeding the other build's first read did.
    local model = mw.core.MSUF_Auras3.MenuModel
    model.InvalidateDefaultSeedCache()
    if not GROUPS[ui.scope] then model.LaneFiltersEnabled(ui.scope, "buff") end
    -- A build is a fresh paint: the group frame switch is read again, as a refresh of the editor does.
    ui.controlRevision = (ui.controlRevision or 0) + 1
    return ui.mod.adapter.BuildRow(env.CreateFrame("Frame", nil, ui.inspectorChild), setting, ui, ui.inspectWidth)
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
-- The list switches whose spec records the undo step as a click on the control does, under the control's own source and a label
-- that names the frame, the control and its new value ("Target, Gloss: On"):
--   renamed  a step the hidden page once recorded under a code name (the apply reason, the saved key)
--   added    a switch whose setter ran outside a click, so the spec's click owes the one step
--   status   renamed, and the one apply request of the click (the hidden page also wrote the status twice)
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
local function CheckOwnStep(access, steps, on, status)
    local label = M.Tr(access.declaration.labelKey)
    local place = M.Tr(M.EditorShell.Module(GROUPS[SCOPE] and "groupframes" or "unitframes").spec.scopeLabels[SCOPE])
    local named = place .. ", " .. label .. ": " .. M.Tr(on and "On" or "Off")
    assert(#steps == 1 and steps[1].label == named and steps[1].source == access.command.sourceFn(label),
        "a list switch's row spec must record one undo step under the control's own label and source: " .. Canon(steps))
    if not status then return end
    -- A request logs under one name at both layers (the menu's and the apply service's), so one request is one distinct entry.
    -- A group scope asks through its group page's request (scope, visual), a unit scope for its unit domains.
    local seen, requests = {}, {}
    for _, entry in ipairs(status.log) do
        if entry:find(GROUPS[SCOPE] and "^RequestGroup" or "^RequestUnitDomains") and not seen[entry] then
            seen[entry] = true
            requests[#requests + 1] = entry
        end
    end
    assert(#requests == 1, "the status switch must ask for its apply domains once per click: " .. Canon(status.log))
    if GROUPS[SCOPE] then
        assert(requests[1]:find("{1=" .. SCOPE .. ",2=visual,", 1, true), "the group status switch asked for another scope: " .. requests[1])
        return
    end
    local fonts = "fonts=" .. tostring(status.setting.status == "level") .. ",preview=true,text=true}"
    assert(requests[1]:find(fonts, 1, true), "the status switch's request lost a domain (" .. fonts .. "): " .. requests[1])
end
local toolResult
local OpenTool = M.EditorPilot.OpenTool
function M.EditorPilot.OpenTool(...)
    toolResult = OpenTool(...)
    return toolResult
end
local function OtherChoice(values, current)
    for _, item in ipairs(Choices(values)) do
        local value = Choice(item)
        if value ~= nil and value ~= current then return value end
    end
end
-- The spell pickers write menu state (the selected spell and multi-spec entry, persisted outside the profile): a write is compared by it
-- as well, and it is put back, as the profile is.
local VIEW_STATE = { "gfSpellIndicatorSelection", "gfSpellMultiSpecSelection" }
-- how: "click" presses the control (a page tile or button, not what its kind says), "drag" drops a page drag row on slot dragSlot.
-- Returns the write as one string and as its parts.
local function Write(widget, setting)
    M.ClearHistory()
    applyLog, toolResult = {}, nil
    local before = Copy(DB)
    local view = {}
    for _, key in ipairs(VIEW_STATE) do view[key] = Copy(M[key]) end
    local kind = widget._msuf2CommandAction and widget._msuf2CommandAction.kind or "button"
    if not widget._msuf2CommandAction and widget:GetObjectType() == "EditBox" then kind = "composite" end
    if widget._tiles then
        -- The first tile of the row spec's spell grid: the right click toggles the spell, the left click selects it.
        local tile = widget._tiles[1]
        tile:Click("RightButton")
        tile:Click("LeftButton")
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
        local value = OtherChoice(widget.values, widget:GetValue())
        if value ~= nil and widget:IsEnabled() then widget._msuf2OnValueChanged(value) end
    elseif kind == "textinput" then
        widget._msuf2OnCommit(widget:GetText() == "Interface/Test/x" and "Interface/Test/y" or "Interface/Test/x")
    elseif kind == "color" then
        local r, g, b, a = widget:GetRGB()
        widget._msuf2OnColorChanged(r > 0.5 and 0.1 or 0.9, 0.4, 0.6, a)
    elseif kind == "button" then
        -- A click dispatches the script and its hooks, the click checkpoint of a history button among them.
        local pick = setting.control:match("%.custom%.pick$")
        local picker
        if pick then
            picker = mw.core.Require("MSUF_EnsureAnchorPicker", "editor spec checks")()
            World.FireVisibilityScripts(picker)
        end
        local enabled = widget:IsEnabled()
        widget:Click("LeftButton")
        if picker then
            assert(picker:IsShown() == enabled, "unexpected picker state: " .. setting.control)
            if enabled then
                assert(not M.frame:IsShown() and M.minimizedBar._anchorPicker == picker, "Pick did not minimize the menu")
                World.FireScript(picker, "OnKeyDown", "ESCAPE")
                assert(not picker:IsShown() and not picker._onPick and not M.minimizedBar._anchorPicker, "Pick did not cancel")
                assert(M.frame:IsShown() and not M.minimizedBar:IsShown() and ui.scope == SCOPE, "Pick lost the editor")
            end
        end
    else
        widget:GetScript("OnClick")(widget)
    end
    mw:RunTimers()
    -- The user leaves the part after the write. The runtime flag of the group Runtime Preview is no saved key, so only the hide hook
    -- of the editor's own switch turns it off here. The inspector also hides the row while it scrolls out of view: the preview runs
    -- on through that, and stops when the user leaves the part or the group or the inspector closes.
    if widget._msuf2CommandAction and setting.control:find("field.dispeloverlaypreview", 1, true) then
        local PublicGlobals = mw.core.PublicGlobals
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
    if widget._msuf2EditorTool then
        if M.AuraLists.Hide then M.AuraLists.Hide(ui) end
        if ui.inspector and not ui.inspector:IsShown() then ui.inspector:Show() ui.previewColumn:Show() end
    end
    return Canon(diff) .. "|" .. Canon(log) .. "|" .. history .. "|" .. tostring(toolResult) .. (#viewDiff > 0 and "|" .. Canon(viewDiff) or "")
end

-- The states below set what a row's gate reads (Power, Class resource, Alt mana bar, Resource marks, Extra health bar and the families
-- after them); each match names only the rows that read the gate, as every state is one more build of the row.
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
        for _, entry in ipairs(UP.StatusValues(unit)) do UP.RefreshStatusRuntime(unit, UP.FindStatusSpec(unit, entry.value)) end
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
    -- The group may be disabled by default. Exercise both percentage inputs with their frame and gradients on together.
    { name = "group gradients on", match = "opt%.bars%.global%.gradient%.%a+%.strength$", set = function(conf)
        conf.enabled, conf.hlOverride, conf.enableGradient, conf.enablePowerGradient = true, true, true, true
        conf.gradientOverride, conf.gradientOverrideVersion = true, 2
        conf.gradientOverrideKeys = { enableGradient = true, enablePowerGradient = true }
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
    -- The castbar states. A list switch of a castbar part is gated by the provider; the presence rows run every state on every scope,
    -- so a unit without a castbar is skipped.
    { name = "castbar hidden", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if fields then db.general[fields.backend] = "HIDE" end
    end },
    { name = "castbar blizzard", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if fields then db.general[fields.backend] = "BLIZZARD" end
    end },
    { name = "castbar force off", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if fields then db.general[fields.backend] = "FORCE_OFF" end
    end },
    { name = "castbar parts off", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if not fields then return end
        db.general[fields.icon], db.general[fields.text], db.general[fields.time], db.general[fields.targetName] = false, false, false, false
    end },
    { name = "castbar target text, manual spell width", match = "unit%.castbar%.", set = function(_, db, unit)
        local fields = M.UnitPage.CASTBAR_FIELDS[unit]
        if not fields then return end
        db.general[fields.targetName], db.general[fields.match] = true, "unitframe"
        db.general[M.UnitPage.CastbarSpecKit.prefix[unit] .. "SpellNameTruncate"] = "CLIP"
    end },
    { name = "portrait on", match = "portrait_cast_icon", set = function(conf, _, unit)
        conf.portraitMode = "LEFT"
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
        db.general.kickReadyShowTarget, db.general.kickReadyStyle, db.general.kickReadyAutoSize = true, "box", false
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
-- Priority Frames placed freely: the attachment sliders grey out (Specs/MSUF_Menu2_Specs_GroupPriority.lua).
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
-- The rows that wait for the power bar.
local POWER_ROWS = { "group%.field%.powerheight", "group%.field%.powersmooth", "group%.field%.powerchunked", "group%.field%.powershow",
    "group%.field%.powerbarborderthickness", "group%.field%.powerbardetached", "group%.field%.embedpower", "group%.field%.detachedpower" }
GroupState("group power off", function(conf) conf.powerBarEnabled = false end, unpack(POWER_ROWS))
GroupState("group power detached", function(conf) conf.powerBarDetached = true end, unpack(POWER_ROWS))
GroupState("group power border", function(conf) conf.powerBarBorderEnabled = true end, "group%.field%.powerbarborder")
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
-- The Party portrait, the power text and the name strip (the same two spec files): each state wakes the rows that wait for the switch
-- or choice it sets.
local PORTRAIT_ROWS, POWER_TEXT_ROWS = "group%.portrait%.", { "group%.text%.power%.", "group%.field%.powertext" }
GroupState("group portrait on", function(conf) conf.portraitMode = "LEFT" end, PORTRAIT_ROWS)
GroupState("group portrait right", function(conf) conf.portraitMode = "RIGHT" end, "portrait%.position")
GroupState("group portrait detached", function(conf) conf.portraitMode, conf.portraitPlacement = "LEFT", "DETACHED" end,
    "portrait%.portraitplacement", "portrait%.portraitdetached", "portrait%.position")
GroupState("group portrait overlay", function(conf) conf.portraitMode, conf.portraitPlacement = "LEFT", "OVERLAY" end,
    "portrait%.portraitoverlay", "portrait%.position")
GroupState("group portrait overlay full", function(conf)
    conf.portraitMode, conf.portraitPlacement, conf.portraitOverlayAlign = "LEFT", "OVERLAY", "FULL"
end, "portrait%.portraitsize", "portrait%.portraitwidth", "portrait%.portraitheight", "portrait%.portraitoverlay")
GroupState("group portrait size separate", function(conf) conf.portraitMode, conf.portraitSizeMode = "LEFT", "SEPARATE" end,
    "portrait%.portraitsize", "portrait%.portraitwidth", "portrait%.portraitheight")
GroupState("group portrait size uniform", function(conf) conf.portraitMode, conf.portraitSizeMode = "LEFT", "UNIFORM" end,
    "portrait%.portraitsize", "portrait%.portraitwidth", "portrait%.portraitheight")
GroupState("group portrait 3D", function(conf) conf.portraitMode, conf.portraitRender = "LEFT", "3D" end,
    "portrait%.portraitrender", "portrait%.portraitmodel", "portrait%.portraitzoom")
GroupState("group portrait class", function(conf) conf.portraitMode, conf.portraitRender = "LEFT", "CLASS" end,
    "portrait%.portraitclassstyle", "portrait%.portraitzoom", "portrait%.portraitpan", "portrait%.portraitmodel")
GroupState("group portrait border", function(conf) conf.portraitMode, conf.portraitBorderStyle = "LEFT", "SOLID" end,
    "portrait%.portraitborder", "portrait%.portraitedgesoftness", "portrait%.portraitfillborder")
GroupState("group portrait border relief", function(conf)
    conf.portraitMode, conf.portraitBorderStyle, conf.portraitBorderArt = "LEFT", "SOLID", "RELIEF"
end, "portrait%.portraitborder", "portrait%.portraitfillborder")
GroupState("group portrait shape blizzard", function(conf)
    conf.portraitMode, conf.portraitShape, conf.portraitBorderStyle = "LEFT", "BLIZZARD", "SOLID"
end, "portrait%.portraitshape", "portrait%.portraitedgesoftness", "portrait%.portraitfillborder")
GroupState("group portrait background", function(conf) conf.portraitMode, conf.portraitBgEnabled = "LEFT", true end, "portrait%.portraitbg")
GroupState("group portrait background class", function(conf)
    conf.portraitMode, conf.portraitBgEnabled, conf.portraitBgColorMode = "LEFT", true, "CLASS"
end, "portrait%.portraitbg")
GroupState("group power text on", function(conf) conf.showPowerText, conf.showPower = true, true end, unpack(POWER_TEXT_ROWS))
GroupState("group power text off", function(conf) conf.showPowerText, conf.showPower = false, false end, unpack(POWER_TEXT_ROWS))
GroupState("group power numbers", function(conf) conf.showPowerText, conf.powerTextCenter = true, "CURRENT" end, unpack(POWER_TEXT_ROWS))
GroupState("group power slot own", function(conf)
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

-- Group indicators and bars (Specs_GroupIndicators.lua). Each state turns on the master switches the rows read, with the frame on.
local raised = 0 -- builds of the Runtime Preview switch left to meet the preview raised (the state below)
do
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
    -- The Runtime Preview running while the Dispel Overlay master is off: the editor row's gate drops it, so the switch reads off. The
    -- runtime flag is no saved key and the row's build drops it first, so the state's build meets it raised again.
    local buildRow = ui.mod.adapter.BuildRow
    function ui.mod.adapter.BuildRow(parent, setting, ...)
        if raised > 0 and setting.control:find("field.dispeloverlaypreview", 1, true) then
            raised = raised - 1
            mw.core.PublicGlobals.MSUF_SetDispelOverlayPreview(true, ui.scope:sub(4))
        end
        return buildRow(parent, setting, ...)
    end
    GroupState("dispel preview master off", "gf_bars%.group%.field%.dispeloverlaypreview", function(conf)
        conf.dispelOverlayEnabled, raised = false, 1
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

-- The spell rows (the Spell indicators part of Specs_GroupIndicators.lua).
--   only        the row shows in some shapes of the selected spell only (the icon effect of an icon, the bar rows of a bar, the timer
--               rows of a bar with its timer, the multi-spec rows of the multi-spec entry). It is checked in the states that show it;
--               in every other state the editor must list it greyed (CheckHidden)
--   segment     the workspace selectors choose what the Auras parts edit: the row spec leaves the part of that lane selected, and
--               the part it leaves selected is asserted (CheckWorkspacePart)
--   painter     the spell's color shortcut rows, held by CheckPainter
--   selector    the multi-spec selector declares no saved key (it is menu state), so it is read and written in the states that show it
--               (CheckSelectors)
-- The test world's player has no tracked spell, so each state picks a spec (Holy Paladin where the client has it, else the first with trackable
-- spells): its first spell is the selected one.
local ONLY = {} -- control id -> the spell states that show it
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
    local function Only(states, ...)
        local shown = {}
        for _, name in ipairs(states) do shown[name] = true end
        for _, tail in ipairs({ ... }) do ONLY[SPELL.id .. tail] = shown end
    end
    Only({ "spell icon" }, "placed.iconeffect")
    Only({ "spell bar", "spell bar timer" }, "placed.barsmoothfill", "placed.barshowtimer")
    Only({ "spell bar timer" }, "placed.bartimeranchor", "placed.bartimerx", "placed.bartimery")
    Only({ "spell multi", "spell multi shared" }, "multi_spec.selector")
    Only({ "spell multi" }, "multi_spec.tracked")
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
-- The preview fields. The size of a status indicator and of the Group Number is a field of the group preview: the row spec's tool selects
-- the field on the preview (Specs.OpenPreviewField) and builds no page. The click must report true and leave the preview editing exactly
-- this setting's handle.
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
    assert(specWrite:find("|true", 1, true) and pageBuilds == 0, "the size tool built a page or reported failure: " .. setting.control .. " " .. specWrite)
    taken.previewField = taken.previewField + 1
end
-- The same for a unit's status size (a unit has only this one preview-size field): the row spec must be the tool row, and its click must
-- select the field on the unit preview with no page built.
local function CheckUnitSize(setting)
    if GROUPS[ui.scope] or not setting.previewSize then return end
    local widget = Build(setting)
    assert(widget._msuf2EditorTool, "the unit size row is not a tool row: " .. setting.control)
    ClearSizeHandle()
    pageBuilds = 0
    local unit = SpecScope(setting)
    if Specs.FrameOn(unit) then return CheckPreviewField(setting, Write(widget, setting)) end
    -- A turned-off frame greys the tool and its click selects no field; the field is then held with the frame on, as a unit that ships on has it.
    assert(not widget:IsEnabled(), "a turned-off frame left the size tool enabled: " .. setting.control)
    assert(Write(widget, setting):find("^{}|{}|{}|") and not SizeHandle(), "the greyed size tool selected a field: " .. setting.control)
    local conf = Conf(ui.scope)
    local wasOn = conf.enabled
    conf.enabled = true
    assert(Specs.FrameOn(unit), "the frame did not turn on for the size tool: " .. setting.control)
    widget = Build(setting)
    ClearSizeHandle()
    pageBuilds = 0
    CheckPreviewField(setting, Write(widget, setting))
    conf.enabled = wasOn
end
-- A group editor button: the row spec's button (EditorSpecRows.ButtonRow) reports the gate it keeps (applied) and greys with the frame's
-- reason, so it is enabled exactly while its frame is on, says so in applied, and gives the frame's reason when it is not.
local GROUP_BUTTON = "menu2.gf_indicators.group.status.selected.reset"
local function CheckGroupButton(setting, out)
    if not GROUPS[SCOPE] or setting.control ~= GROUP_BUTTON then return end
    assert(out.enabled == out.applied, "the spec button reports a gate its widget does not show: " .. Canon(out))
    assert(out.reason == (not out.enabled and M.GroupPage.FrameDisabledReason() or nil), "a greyed spec button must give the frame's reason")
    taken.groupButton = taken.groupButton + 1
end
-- The class resource preview's two switches: labelled rows with their own identity (id, classification, saved key) under the classpower
-- domain. Their read, value, write (the saved key) and undo step are held like any row's.
local PREVIEW_SWITCH = { ["menu2.classpower.class-power-preview.layer.guides"] = "Guides preview layer",
    ["menu2.classpower.class-power-preview.animation.toggle"] = "Animate Preview" }
local function CheckPreviewSwitch(setting, out)
    local label = PREVIEW_SWITCH[setting.control]
    if not label then return end
    assert(out.title == label and out.schema.labelKey == label and out.schema.applyDomain == "classpower"
        and out.command.controlId == setting.control and out.command.classification == "setting",
        "the preview switch's row spec must name its label and identity: " .. Canon(out))
    taken.previewSwitch = taken.previewSwitch + 1
end
-- A row whose click, pick or drop writes one named saved key: an enabled row's write must carry it. The growth segment, the custom anchor's
-- Clear, the class and role priority rows and the Use MSUF switch of a group are tiles, buttons and drag rows; the class power rows are
-- swatches and a mode whose saved key is a pattern.
local OWED = { ["menu2.classpower.class-power-preview.animation.toggle"] = "general.classPowerPreviewAnimate",
    ["menu2.opt.colors.advanced.class.power.editor.background.color"] = "classPowerBgColorOverrides",
    ["menu2.opt.colors.advanced.class.power.full.resource.color"] = "classPowerColorOverrides",
    ["menu2.opt.colors.advanced.class.power.resource.slots.mode"] = "classPowerSlotColorModes" }
local OWED_ROWS = { { "%.field%.growth$", ".growth", group = true }, { "%.anchor%.custom%.clear$", "anchorToFrame" },
    { "%.class_priority%.row%.", "classOrder" }, { "%.role_priority%.row%.", "roleOrder" },
    { "%.scope%.use_msuf_now$", ".enabled", group = true } }
local function Owed(control)
    if OWED[control] then return OWED[control] end
    for _, rule in ipairs(OWED_ROWS) do
        -- Use MSUF turns the shown group on (GroupPage.SetFrameProvider); the Blizzard fallback is saved when a group is handed back.
        if control:find(rule[1]) then return rule.group and "gf_" .. ui.scope .. rule[2] or rule[2] end
    end
end
-- The Class Power Colors rows the selected resource has no slot for (a slot past the resource's slot count, and with no slots the slot
-- mode, the full pair and both resets): the row spec lists them greyed.
local CP_SLOT_ROW = "^menu2%.opt%.colors%.advanced%.class%.power%.resource%.slots%.slot%.(%d+)$"
local CP_CHROME = { "resource%.slots%.mode$", "resource%.slots%.reset$", "full%.resource%.[a-z]+$" }
local function HiddenByShape(setting)
    local CP = M.ColorsPage
    if not setting.control:find("^menu2%.opt%.colors%.advanced%.class%.power%.") then return false end
    local count = CP.ClassPowerSlotCount(CP.ClassPowerToken())
    local slot = tonumber(setting.control:match(CP_SLOT_ROW))
    if slot then return slot > count end
    for _, pattern in ipairs(CP_CHROME) do
        if setting.control:find(pattern) then return count == 0 end
    end
    return false
end
-- The group editor's needs line (Rows.NeedsText, shared with the unit editor): a greyed group spec row that shows one names the switch or
-- selector its own reason gives, "Needs <switch>[ off][ (<where>)]" or "Needs <control>: <choice>", and a target it can reveal ends in " ›".
-- menu_editor_reason_link_smoke checks the names and where a link leads.
local function CheckNeeds(out, setting)
    local id = setting.control
    if not GROUPS[SCOPE] or out.needs == nil then return end
    local reason = out.reason
    local on = reason and reason:match('^Turn on "(.+)" to change this%.$')
    local off = reason and not on and reason:match('^Turn off "(.+)" to change this%.$')
    local val = reason and not on and not off and reason:match('^Needs (.+): (.+)$')
    local home = reason and not on and not off and not val and reason:match('^Set in (.+)')
    local name = out.needs:match("^Needs (.-)$")
    local nameLimit = reason == "Select a name format with a length limit to change this setting."
        and out.needsKey and out.needsKey:find("menu2.opt.fonts.global.name.shortening.format", 1, true) == 1
        and name and (name == "Name format ›" or name:match("^Name format %(.+%) ›$"))
    local missingSpell = reason == "No spells for current spec" and name == "Spec ›"
        and out.needsKey and out.needsKey:find("menu2.gf_auras.group.spell.spec", 1, true) == 1
    -- A row specific to a different frame has no local switch to reveal.
    local scopeOnly = out.enabled == false and out.needs == reason and out.needsKey == nil
        and ((SCOPE == "party" and reason == "Raid frames only")
            or (SCOPE ~= "party" and reason == "Party frames only")
            or (SCOPE ~= "mythicraid" and reason == "Mythic Raid frames only"))
    -- These explanations do not describe an on/off switch. Verify the affected control and the precise destination.
    local plain = out.needs == reason and out.needsKey == nil and out.enabled == false
    local provider = plain and id == "menu2.gf_layout.group.scope.use_msuf_now"
        and reason == "This group already uses MSUF frames." and M.GroupPage.FrameProvider(SCOPE) == "MSUF"
    local highlights = false
    if plain and reason == "MSUF Highlights ignores this option." then
        local prefix = "menu2.gf_auras.auras.group-workspace.lane.buff.filters."
        local settings = M.AuraGroupSettings
        local lane = settings.GFReadGroup(SCOPE, "buff")
        highlights = (id == prefix .. "hide-permanent" or id == prefix .. "max-duration")
            and settings.CanonicalGroupFilterValue(lane.filterToken or "ALL", "buff") == "MSUF_GROUP_HIGHLIGHTS_V1"
    end
    local slot = id:match("^menu2%.gf_layout%.group%.text%.(%a+)%.slot%.size$")
    local side = setting.textSlot
    local suffix = side == "left" and "/Left" or side == "right" and "/Right" or ""
    local empty = slot and side and reason == "This position is empty. Choose what to display to enable font size."
        and out.needs == "Choose text first ›" and out.needsKey
        and out.needsKey:find(id:gsub("%.size$", ".mode") .. "\31gf_" .. SCOPE .. ".", 1, true) == 1
        and out.needsKey:sub(-#slot - #suffix - 1) == "\31" .. slot .. suffix
    local border = reason == "Needs Border" and id:find("menu2.gf_layout.group.portrait.portrait", 1, true) == 1
        and name == "Border (Portrait) ›"
        and out.needsKey == "menu2.gf_layout.group.portrait.portraitborderstyle\31gf_" .. SCOPE .. ".portraitBorderStyle\31border"
    local ok = provider or highlights or empty or border or scopeOnly or nameLimit or missingSpell or home and out.needs:match("^Set in ")
        or val and name ~= nil
        or (on or off) and name and (not off) == (name:find(" off", 1, true) == nil)
    assert(ok, "a greyed group spec row must show its reason as its needs line: " .. Canon(out))
    taken.groupNeeds = taken.groupNeeds + 1
end
-- The inline colour list: the dropdown hands the list as a function it asks whenever it opens (the NPC choice greys with the NPC colour
-- rules).
local function CheckInlineList(setting, out)
    if not setting.control:find("%.inline_text%.color$") then return end
    assert(out.preview == "function", "the inline colour list changed its holder: " .. Canon(out.preview))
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
    local widget, holder = Build(setting)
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

-- A row of a unit that ships off is greyed in every state until the frame is on, so each state that sets a row's gate turns it on too.
for _, state in ipairs(STATES) do
    local set = state.set
    if set and state.name ~= "frame off" then
        state.set = function(conf, db, unit)
            set(conf, db, unit)
            if SHIPS_OFF[unit] then conf.enabled = true end
        end
    end
end
-- Whether a cell is checked as a plain row: not a spell painter or selector (CheckPainter and CheckSelectors hold them), not a link that
-- opens another screen (it writes nothing and moves the editor; menu_7_parity_restored_smoke clicks each) and, for a row
-- shown in some shapes of the spell only, a spell state that shows it. The default and frame states leave the spell to the world's
-- defaults (none on Mainline, a default icon spell on Vanilla and TBC), so whether these rows show there varies; the spell states pin
-- each shape.
local function Compared(setting, state)
    if SPELL.painter[setting.control] or SPELL.selector[setting.control] or setting.previewSize and not GROUPS[ui.scope]
        or setting.opens then return false end
    local only = ONLY[setting.control]
    return not only or state.match == SPELL.match and only[state.name] == true
end
-- The part a workspace selector's click left selected; the Spell indicators part (where the cell began) is selected again.
local function WorkspacePart(setting)
    if not SPELL.segment[setting.control] then return end
    local key = ui.inspectedKey
    ui:SelectPart("Spell indicators", false)
    return key
end
-- A turned-off group greys its selectors like every other row: the click selects nothing, so the part the cell began in stays selected.
local function CheckWorkspacePart(setting, key)
    local part = SPELL.segment[setting.control]
    if not part then return end
    local want = Specs.FrameOn(SpecScope(setting)) and part or "Spell indicators"
    assert(key == want, ("the workspace selector %s left %s selected, not %s"):format(setting.control, tostring(key), want))
    taken.segment = taken.segment + 1
end
-- In every spell state that does not show a row, the editor must list the row greyed.
local function CheckHidden(scope)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(Wanted(part.settings)) do
            local only = ONLY[setting.control]
            if only and Specs.Row(setting, SpecScope(setting)) then
                for _, state in ipairs(STATES) do
                    if Fits(state, scope) and state.match == SPELL.match and not only[state.name] then
                        local before = Copy(DB)
                        if state.set then state.set(Conf(scope), DB, StateUnit(scope)) end
                        assert(not Build(setting):IsEnabled(), ("the row spec of %s is enabled in %s, a state that does not show it")
                            :format(setting.control, state.name))
                        taken.hidden = taken.hidden + 1
                        Restore(DB, before)
                    end
                end
            end
        end
    end
end
-- The multi-spec selector (see SPELL.selector), in the states that show it: a dropdown of the part's own identity with choices, enabled,
-- that writes the menu state it names (it declares no saved key).
local function CheckSelectors(scope)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(Wanted(part.settings)) do
            if SPELL.selector[setting.control] and Specs.Row(setting, SpecScope(setting)) then
                for _, state in ipairs(STATES) do
                    if Fits(state, scope) and state.match and setting.control:find(state.match) and ONLY[setting.control][state.name] then
                        local before = Copy(DB)
                        state.set(Conf(scope), DB, StateUnit(scope))
                        local previous = M.editorGroupScope
                        M.editorGroupScope = ui.scope
                        pageBuilds = 0
                        local widget, holder = Build(setting)
                        assert(pageBuilds == 0, "a spec selector row built a hidden page: " .. setting.control)
                        local out = Describe(widget, holder, nil)
                        assert(out.command and out.command.kind == "dropdown" and out.command.controlId == setting.control and #out.choices > 0
                            and widget:IsEnabled(), "the selector row is not an enabled dropdown of its own identity: " .. Canon(out))
                        local write = Write(widget, setting)
                        assert(write:find("gfSpellMultiSpecSelection", 1, true), "the selector wrote no menu state: " .. write)
                        M.editorGroupScope = previous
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
local rows, presences, checks = 0, 0, 0
local stepCases = { renamed = 0, added = 0, status = 0 }
local frameMark, gcLimit = nil, 0
local shapes = {}
-- What a row spec says about itself must agree with what its widget shows and where it points.
local function CheckDescribed(setting, out, hiddenByShape, state)
    local id = setting.control
    if client == "Forever" and state == "spell weakened" and id == "menu2.gf_auras.group.spell.selected.auto_blacklist" then
        local reason = "The debuff filter workaround for Weakened Soul cannot hide duplicate icons."
        assert(out.applied == false and out.enabled == false and out.checked == false
            and out.reason == reason and out.needs == nil and out.needsKey == nil,
            "Weakened Soul must explain its limitation on hover only: " .. Canon(out))
    end
    assert(out.applied == nil or out.applied == out.enabled, "the row's gate and its widget disagree: " .. id .. " " .. Canon(out))
    assert(out.needs == nil or out.enabled == false, "a row with a Needs line is not greyed: " .. id)
    CheckGroupButton(setting, out)
    CheckNeeds(out, setting)
    CheckInlineList(setting, out)
    CheckPreviewSwitch(setting, out)
    if hiddenByShape then
        assert(out.enabled == false and out.applied == false, "a class power row without a slot must be greyed: " .. Canon(out))
        taken.hiddenShape = taken.hiddenShape + 1
    end
end
-- What a write of a row spec may do: a greyed row (or a class power row without a slot) writes nothing, an enabled row carries the saved
-- key it owes (or saves nothing: a click on the option the row already holds, a Clear of what is clear), and a row declared as menu
-- state (an ephemeral switch such as the dispel preview) writes no saved key. Some state of the scope must make each owed key written.
local owedRows, owedWrote = {}, {}
local function CheckWritten(setting, out, write, hiddenByShape)
    if out.enabled == false or hiddenByShape then
        assert(write:find("^{}|{}|{}|"), "a greyed row spec must write nothing: " .. setting.control .. " " .. write)
        taken.greyed = taken.greyed + 1
    else
        local key = Owed(setting.control)
        if key then
            owedRows[key] = true
            local wrote = write:find(key, 1, true) ~= nil
            assert(wrote or write:find("^{}|"),
                "the row's write lacks the saved key it owes (" .. key .. "): " .. setting.control .. " " .. write)
            owedWrote[key] = owedWrote[key] or wrote
            taken.owed = taken.owed + (wrote and 1 or 0)
        end
    end
    if out.schema and out.schema.writes and out.schema.writes.menuState then
        assert(write:find("^{}|"), "a menu state row wrote a saved key: " .. setting.control .. " " .. write)
        taken.ephemeral = taken.ephemeral + 1
    end
end
-- A 0-1 value shown in % (M.UsePercentInput): typing 40 in the value box saves 0.4 and the box reads 40%. Each of these rows the run
-- lists must meet that in some state (target lists all but the Colors and group ones).
local PERCENT_ROWS = { "gradient%.health%.strength$", "gradient%.power%.strength$", "appearance%.gradient%.strength$",
    "shadow%.opacity$", "unitdispeloverlayalpha$", "unitdispelsymbolalpha$", "field%.dispeloverlayalpha$", "field%.dispelsymbolalpha$" }
local percentListed, percentSeen = {}, {}
local function CheckPercent(setting, widget, out)
    local tail
    for _, pattern in ipairs(PERCENT_ROWS) do tail = tail or setting.control:find(pattern) and pattern end
    if tail then percentListed[tail] = true end
    if not tail or out.enabled == false then return end
    assert(widget._msuf2ValueParser == M.ParsePercentValue and widget._msuf2ValueFormatter == M.PercentValue,
        "the row does not show its value in %: " .. setting.control)
    if not percentSeen[tail] then
        local parse, format = widget._msuf2ValueParser, widget._msuf2ValueFormatter
        for _, text in ipairs({ "0", "1", "2", "100" }) do
            assert(parse(text) == tonumber(text) / 100 and parse(text .. "%") == parse(text)
                and format(parse(text)) == text .. "%", "percentage changed units at " .. text)
        end
        assert(parse("0,5") == 0.005 and parse("0.5%") == 0.005, "fractional percentages changed units")
    end
    -- Click into the box, type, press Enter. The stub reports neither the slider's change nor the focus loss the client sends then.
    local edit = widget.editBox
    World.FireScript(edit, "OnEditFocusGained")
    edit:SetText("40")
    World.FireScript(edit, "OnEnterPressed")
    World.FireScript(widget, "OnValueChanged", widget:GetValue())
    World.FireScript(edit, "OnEditFocusLost")
    mw:RunTimers()
    local saved = tonumber(Specs.RowAccess(setting, SpecScope(setting)).get())
    assert(saved and math.abs(saved - 0.4) < 1e-6 and edit:GetText() == "40%",
        ("typing 40 in the percent row %s saved %s and shows %s"):format(setting.control, tostring(saved), tostring(edit:GetText())))
    percentSeen[tail] = true
end
-- Every layer slider (W.Slider gave it the layer overview button) has a tip: its own or the shared one.
local LAYER_TIP, sharedLayerTips = "Higher numbers draw on top.", 0
local function CheckLayerTip(setting, widget)
    if not widget._msuf2LayerShortcutButton then return end
    assert(widget._msuf2SearchTooltipBody, "a layer slider has no tip: " .. setting.control)
    if widget._msuf2SearchTooltipBody == LAYER_TIP then sharedLayerTips = sharedLayerTips + 1 end
end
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
                pageBuilds = 0
                local widget, holder = Build(setting)
                assert(pageBuilds == 0, "a spec row touched a hidden page: " .. setting.control)
                local out = Describe(widget, holder, M.Widgets.DisabledReasonText(widget))
                local hiddenByShape = HiddenByShape(setting)
                CheckDescribed(setting, out, hiddenByShape, state.name)
                pageBuilds, built = 0, {}
                if setting.previewSize and widget._msuf2EditorTool then ClearSizeHandle() end
                local write = Write(widget, setting)
                -- A turned-off frame greys the size tool like every other row: its click selects no field.
                if setting.previewSize and widget._msuf2EditorTool and Specs.FrameOn(SpecScope(setting)) then CheckPreviewField(setting, write) end
                if widget._msuf2EditorTool and setting.control:find(".preview.selection.", 1, true) then
                    -- The aura list tool selects a part of the editor, which builds that part's other (not yet spec) rows;
                    -- the preview selection tools open from the spec alone and must build no page.
                    assert(pageBuilds == 0, "a spec tool row built a hidden page when opened: " .. setting.control)
                end
                CheckWorkspacePart(setting, WorkspacePart(setting))
                CheckWritten(setting, out, write, hiddenByShape)
                CheckPercent(setting, widget, out)
                CheckLayerTip(setting, widget)
                checks = checks + 1
                local shape = (widget._msuf2CommandAction and widget._msuf2CommandAction.kind) or (widget._msuf2EditorTool and "tool")
                    or (widget:GetObjectType() == "EditBox" and "composite") or "button"
                local seen = shapes[shape] or { rows = {}, writes = 0 }
                shapes[shape] = seen
                seen.rows[setting.control] = true
                if write:find("^{1=DB") or write:find("|true", 1, true) then seen.writes = seen.writes + 1 end
                Restore(DB, before)
                M.colorsCPToken = nil
              end
            end
            CheckFadeLabelScope(setting)
        end
        -- A list switch is answered by its presence spec or, when it has none, by its row spec (Specs.Access falls back to
        -- Specs.RowAccess). A companion tab's switch is not served from a spec yet.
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
                applyLog, pageBuilds = {}, 0
                -- The group editor answers its list switches through its adapter, the unit editor through the rows module.
                local function Read()
                    if GROUPS[SCOPE] then return adapter.Presence(part, SCOPE) end
                    return Rows.ReadPresence(setting, specScope)
                end
                local out = { read = Read(), enabled = GROUPS[SCOPE] and adapter.CanToggle(part, SCOPE) and true or false }
                if not GROUPS[SCOPE] then out.enabled = Rows.PresenceEnabled(setting, specScope) end
                local snapshot = Copy(DB)
                M.ClearHistory()
                if GROUPS[SCOPE] then out.set = adapter.SetPresence(part, SCOPE, not out.read)
                else out.set = Rows.SetPresence(setting, specScope, not out.read) end
                assert(not viaRow or pageBuilds == 0, "a list switch served by its row spec built a hidden page: " .. setting.control)
                mw:RunTimers()
                out.after = Read()
                local steps
                out.diff, out.log, out.history, steps = Diff(snapshot, DB, "DB", {}), applyLog, History()
                applyLog = nil
                Restore(DB, snapshot)
                -- The aura rows read a cached copy of the profile that only a write drops; the restore above is no write.
                M.UnitEditorAuraRows.Release()
                -- A switch that reports itself not editable writes nothing and reads the same after the click.
                assert(out.enabled or #out.diff == 0 and out.after == out.read,
                    ("a list switch that is not editable wrote (%s, %s): %s"):format(setting.control, state.name, Canon(out)))
                local case = viaRow and StepCase(setting.control)
                if case and out.enabled then
                    CheckOwnStep(viaRow, steps, not out.read, case == "status" and { log = out.log, setting = setting })
                    stepCases[case] = stepCases[case] + 1
                end
                checks = checks + 1
                Restore(DB, before)
              end
            end
        end
    end
end
end
-- Part reset (UnitEditorReset): the settings of a part that differ from the factory profile are put back by one confirmed Reset, each by
-- the write its row spec owns, in one undo step. Each setting is moved off its factory value first (the other switch position, the other
-- end of its range, the first other choice). A key the factory leaves absent is moved off what its row reads while the key is absent,
-- and the reset puts the key back to absent (as 7.0's section reset did).
local resets, resetsLive, resetsCleared = 0, 0, 0
local function Other(access, value)
    if access.kind == "toggle" then return not value end
    if access.kind == "slider" then
        local range = access.declaration.range
        return value == range[1] and range[2] or range[1]
    end
    if access.kind ~= "dropdown" then return end
    local values = access.decl.values or access.decl.row and access.decl.row[4][2]
    return OtherChoice(values, value)
end
local function PathValue(root, path, set, value)
    local keys = {}
    for key in path:gmatch("[^.]+") do keys[#keys + 1] = tonumber(key) or key end
    for i = 1, #keys - 1 do
        root = root[keys[i]]
        if type(root) ~= "table" then return end
    end
    if set then root[keys[#keys]] = value end
    return root[keys[#keys]]
end
local function CheckPartReset(scope)
    -- The test world has no profile codec: the profile it started with stands in as the factory profile (the first read keeps it).
    local base = Copy(DB)
    mw.core.MSUF_CreateFactoryDefaultProfile = function() return Copy(base) end
    -- A paint may have read (and kept) the factory profile earlier, from the profile as it was then: this part's baseline is the one read now.
    M.UnitSectionsShared.FactoryProfile = function() return base end
    local Reset, factory = ui.mod.adapter.ResetPart, M.UnitSectionsShared.FactoryProfile()
    assert(Reset, "the " .. scope .. " editor offers no part reset")
    local inspected, active, prompt = ui.inspectedKey, M.activeKey, M.ShowPrompt
    M.activeKey = ui.ctx.key
    -- A group's rows are greyed while its frame or the part's own switch is off, and then a part reset leaves them alone.
    local frame = GROUPS[scope] and Conf(scope)
    local frameWas = frame and frame.enabled
    if frame then frame.enabled = true end
    for _, part in ipairs(ui.parts) do
        ui:SelectPart(part.key, false)
        local master = frame and part.presence and part.presence.kind == "toggle" and part.presence.savedKey
        local masterWas = master and PathValue(DB, master)
        if master then PathValue(DB, master, true, true) end
        Reset.Count(ui, part)
        local moved, before = {}, Copy(DB)
        for _, setting in ipairs(part.resetCandidates or {}) do
            local access = Specs.RowAccess(setting, SpecScope(setting))
            local default = PathValue(factory, setting.savedKey)
            local clear = default == nil
            if default == "" then default, clear = nil, false end
            local at = PathValue(DB, setting.savedKey)
            local from = default
            if clear and at == nil and access then from = access.get() end
            local other = access and from ~= nil and Other(access, from)
            if other ~= nil and type(other) == type(from) and at == default then
                PathValue(DB, setting.savedKey, true, other)
                M.UnitEditorAuraRows.Release()
                if PathValue(DB, setting.savedKey) == other then
                    moved[#moved + 1] = { key = setting.savedKey, default = default, other = other, clear = clear }
                end
            end
        end
        local counted = Reset.Count(ui, part)
        if #moved > 0 and counted > 0 then
            local opts
            M.ShowPrompt = function(_, spec) opts = spec end
            local shown = Reset.Prompt(ui, part)
            M.ShowPrompt = prompt
            -- A part whose every moved setting is gated off at this moment lists nothing to reset.
            if shown then
                M.ClearHistory()
                -- A part reset touches the open group alone: no other group's record, no shared or unit record changes.
                local outside = {}
                for root, record in pairs(DB) do
                    if root ~= part.resetScope then outside[root] = Canon(record) end
                end
                assert(opts.onAccept() == true, "the part reset refused: " .. part.key)
                mw:RunTimers()
                local _, steps = History()
                assert(#steps == 1 and steps[1].label:find("^Reset "), "a part reset must be one undo step: " .. Canon(steps))
                local back = 0
                for _, change in ipairs(moved) do
                    local now = PathValue(DB, change.key)
                    assert(now == change.default or now == change.other, ("the part reset of %s left %s at %s"):format(part.key, change.key, tostring(now)))
                    if now == change.default then
                        back = back + 1
                        if change.clear then resetsCleared = resetsCleared + 1 end
                    end
                end
                assert(back > 0, "the part reset put nothing back: " .. part.key)
                -- The count is what the prompt resets: a group row is counted only when its own reset is allowed.
                assert(not GROUPS[scope] or back == counted, ("%s counted %d and reset %d"):format(part.key, counted, back))
                if GROUPS[scope] then
                    for root, record in pairs(DB) do
                        assert(root == part.resetScope or outside[root] == Canon(record), "the part reset of " .. part.key .. " changed " .. tostring(root))
                    end
                end
                resets, resetsLive = resets + 1, resetsLive + back
            end
        end
        Restore(DB, before)
        if master then PathValue(DB, master, true, masterWas) end
        M.ClearHistory()
        M.UnitEditorAuraRows.Release()
    end
    if frame then frame.enabled = frameWas end
    M.activeKey = active
    ui:SelectPart(inspected, false)
end
-- A part's colors palette: the options the spec names (title, note, targets, relevance, context, text settings), under each health
-- color scheme, with a matched resource background, a pet that paints with the player's class color, the castbar overrides and the
-- status colors on, resolve with no hidden page built and name a title and their targets.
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
local function CheckPalette(scope)
    -- The part palette registry is the unit editor's.
    if GROUPS[scope] or scope == "all frames" then return end
    local wanted = {}
    for _, part in ipairs(ui.parts) do
        if (PALETTE_PARTS[part.key] or part.status) and #Wanted(part.settings) > 0 then wanted[#wanted + 1] = part end
    end
    if #wanted == 0 then return end
    for _, state in ipairs(PALETTE_STATES) do
        local before = Copy(DB)
        if state.set then state.set(DB[scope], DB, scope) end
        for _, part in ipairs(wanted) do
            local indicator = part.status and M.UnitPage.FindStatusSpec(scope, part.status)
            local palette = Specs.Palette(part)
            local sets
            pageBuilds = 0
            if palette then
                sets = palette({ unit = scope, ui = ui })
            elseif indicator and (indicator.textIndicator or indicator.inlineName or indicator.statusTextState) then
                sets = { status = M.UnitPage.EditorStatusTextOptions(scope, indicator) }
            end
            assert(pageBuilds == 0, "a palette touched a hidden page: " .. part.key)
            for key, opts in pairs(sets or {}) do
                ObserveOptions(opts)
                assert(type(opts.title) == "string" and opts.title ~= "", ("palette %s.%s (%s) has no title"):format(part.key, key, state.name))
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
        if part.key == "Health" then
            -- Shared health colors opens Frame Defaults. Changing activeKey alone leaves the unit editor hidden.
            assert(M.activeKey == "frame_defaults", "the shared health palette lost its owner")
            assert(M.EditorPilot.Open(scope, inspected) == ui, "the health palette lost the unit editor")
            mw:RunTimers()
            assert(M.activeKey == active and ui.inspectorChild:IsVisible(), "the unit inspector did not return")
        end
    end
    M.activeKey, ui.inspectedKey, M.Widgets.OpenTextQuickSettings = active, inspected, openText
end
-- One color target as a picker uses it: a pick writes the saved color (and the picker's cancel puts the state it captured back).
local function CheckTarget(target, what)
    local snapshot = Copy(DB)
    local saved = target.captureState and target.captureState()
    M.ClearHistory()
    applyLog = {}
    target.setRGB(0.11, 0.22, 0.33, target.hasOpacity and 0.44 or nil)
    mw:RunTimers()
    local wrote = Canon(Diff(snapshot, DB, "DB", {}))
    if target.restoreState then
        target.restoreState(saved)
        mw:RunTimers()
    end
    local cancelled = Canon(Diff(snapshot, DB, "DB", {}))
    applyLog = nil
    Restore(DB, snapshot)
    M.UnitEditorAuraRows.Release()
    assert(wrote ~= "{}", "a color pick wrote nothing: " .. what)
    assert(not target.restoreState or cancelled == "{}", "a cancelled color pick left its write (" .. cancelled .. "): " .. what)
end
-- The Colors button of a part with spec color rows: the targets it opens (label, color, opacity, gate) and what a pick writes.
local partPalettes, painters = 0, 0
-- The color shortcut rows (a three-dot button that opens the painter) among them: the targets a click opens, and what a pick writes and
-- a cancel restores, under every state that matches. The spec build and its click touch no hidden page. The picker window is not drawn
-- in this world, so a click on a shortcut (here and in RunScope) only has to reach it.
M.Widgets.OpenContextColors = function() end
local function CheckPainter(scope)
    local first = painters
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(Wanted(part.settings)) do
            local resolve = (setting.color or SPELL.painter[setting.control]) and Specs.Row(setting, SpecScope(setting))
            local rowEnv = { ctx = { key = setting.page, refreshers = {} }, unit = Specs.UnitOf(setting, SpecScope(setting)), width = 280, setting = setting }
            for _, state in ipairs(resolve and Specs.Resolve(resolve, rowEnv).painter and STATES or {}) do
                if Fits(state, scope) and (not state.match or setting.control:find(state.match)) then
                    local before = Copy(DB)
                    if state.set then state.set(Conf(scope), DB, StateUnit(scope)) end
                    local widget = Build(setting)
                    local open, captured = M.Widgets.OpenContextColors, nil
                    M.Widgets.OpenContextColors = function(_, opts, targets) captured = { opts = opts, targets = targets } end
                    pageBuilds = 0
                    widget:Click("LeftButton")
                    M.Widgets.OpenContextColors = open
                    assert(pageBuilds == 0, "a spec painter row built a hidden page: " .. setting.control)
                    local list = captured and (captured.targets or captured.opts.getTargets()) or {}
                    assert(#list == 1 or not widget:IsEnabled(), "the painter row opened no target: " .. setting.control)
                    if widget:IsEnabled() then
                        for _, target in ipairs(list) do CheckTarget(target, setting.control .. " " .. state.name) end
                    end
                    painters = painters + 1
                    if SPELL.painter[setting.control] then taken.spellPainter = taken.spellPainter + 1 end
                    Restore(DB, before)
                end
            end
        end
    end
    if painters > first then print(("painter checks %s %s: %d"):format(client, scope, painters - first)) end
end
-- The Class resource part's colors palette lists a slot swatch for each of the resource's slots and none past them, and the two colors
-- (Full and Background) the resource has besides.
local function CheckClassPowerPalette(targets)
    local CP = M.ColorsPage
    local count, labels = CP.ClassPowerSlotCount(CP.ClassPowerToken()), {}
    for _, target in ipairs(targets) do
        local slot = tonumber(target.label)
        assert(not (slot and slot > count), "the spec palette listed a slot the resource does not have")
        labels[target.label] = true
    end
    assert(labels.Full and labels.Background, "the Class resource palette lacks its Full or Background color")
end
local function CheckPartPalette(scope)
    CheckPainter(scope)
    -- The states that turn on the lanes and overrides whose colors a palette lists.
    local states = {}
    for _, candidate in ipairs(STATES) do
        if candidate.name == "aura bars custom" or candidate.name == "castbar color overrides on" or candidate.name == "bars on"
            or candidate.name == "corner custom" or candidate.name == "colors gradient" then
            states[#states + 1] = candidate
        end
    end
    for _, part in ipairs(ui.parts) do
        local colors = {}
        for _, setting in ipairs(Wanted(part.settings)) do
            if setting.color and Specs.Row(setting, SpecScope(setting)) then colors[#colors + 1] = setting end
        end
        if #colors > 0 then
            local before = Copy(DB)
            for _, state in ipairs(states) do
                if Fits(state, scope) then state.set(Conf(scope), DB, StateUnit(scope)) end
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
            if captured then
                local names = {}
                for name in pairs(built) do names[#names + 1] = name end
                assert(pageBuilds == 0, "a spec color palette built a hidden page: " .. part.key .. " " .. table.concat(names, ","))
            end
            ui.inspectedKey = inspected
            local targets = captured and captured.targets or {}
            for _, target in ipairs(targets) do
                if target.isEnabled() then CheckTarget(target, scope .. " " .. part.key .. " " .. tostring(target.label)) end
            end
            if part.key == "Class resource" and captured then CheckClassPowerPalette(targets) end
            -- A lane the unit does not show has no enabled color: the header then reveals the part instead of opening a picker.
            assert(#targets > 0 or scope ~= "target", "the colors palette of " .. part.key .. " had no target")
            if #targets > 0 then partPalettes = partPalettes + 1 end
            Restore(DB, before)
        end
    end
end
-- The numbers a scope's checks add up to, in the order of the PASS line.
local function Totals()
    return { rows, presences, checks, stepCases.renamed, stepCases.added, stepCases.status, resets, resetsLive, resetsCleared, palettes,
        partPalettes, taken.greyed, taken.owed, taken.ephemeral, taken.previewField, taken.groupButton, taken.groupNeeds, taken.hidden,
        taken.segment, taken.spellPainter, taken.selector, taken.previewSwitch, taken.hiddenShape, fadeLabels }
end
local function Counts(values)
    return ("%d row specs, %d presence specs, %d state checks (undo step cases: %d renamed, " ..
        "%d added, %d status), %d part resets (%d settings put back, %d of them cleared to an absent key), %d palettes, %d part palettes, taken: " ..
        "%d greyed rows without a write, %d owed saved keys, %d menu state rows, %d preview fields, %d group buttons, %d group needs lines, " ..
        "%d hidden spell states, %d workspace selectors, %d spell painters, %d spell selectors, " ..
        "%d preview switches, %d hidden class power rows; %d fade labels read in their group"):format(unpack(values))
end
local filterNote = filter and " (filter " .. filter .. ")" or ""
-- Not every scope has every shape (the Visibility segment is Target's); Target must show them all.
-- Aura bars (the color rows) exist on the Retail clients only.
local RETAIL = client == "Mainline" or client == "Forever"
-- All frames and a group serve the rows their specs reach (the shared Bars/Fonts/Colors specs, the group rows a builder ports).
-- The floors sit just under what each cell exercises today (row specs, presence specs), so a scope that stops reaching its specs fails.
local FLOORS = { ["all frames"] = { 70, 1 }, party = { 75, 3 }, raid = { 75, 3 }, mythicraid = { 75, 3 },
    pets = { 1, 0 }, friendlyBoss = { 1, 0 }, priority = { 1, 0 } }
local allShapes = {}
for index, scope in ipairs(SCOPES) do
    -- What the scope before left open (its editor kind, the scope the loop and the checks read) is set for this one; its counts start at zero.
    SCOPE = scope
    if index > 1 then OpenEditor(scope) end
    shapes = {}
    local startTotals, startPalettes, startTargets = Totals(), palettes, paletteTargets
    RunScope(scope)
    CheckHidden(scope)
    CheckSelectors(scope)
    CheckPartReset(scope)
    CheckPalette(scope)
    CheckPartPalette(scope)
    for _, shape in ipairs(scope == "target" and not filter and REQUIRED_SHAPES or {}) do
      if RETAIL or shape ~= "color" then
        assert(shapes[shape] and shapes[shape].writes > 0, "no spec row of shape " .. shape .. " wrote a value")
      end
    end
    local took = Totals()
    for i = 1, #took do took[i] = took[i] - startTotals[i] end
    if not filter then
        local floors = FLOORS[scope]
        assert(took[1] >= (floors or { 25 })[1] and took[2] >= (floors or { 0, 1 })[2], "no spec rows were exercised: " .. scope)
        assert(floors or palettes - startPalettes >= 6 and paletteTargets - startTargets >= 12, "no palette targets were compared: " .. scope)
    end
    if #SCOPES > 1 then print(("scope %s editor spec checks %s%s: %s"):format(scope, client, filterNote, Counts(took))) end
    for shape, seen in pairs(shapes) do
        local merged = allShapes[shape] or { rows = {}, writes = 0 }
        allShapes[shape] = merged
        for control in pairs(seen.rows) do merged.rows[control] = true end
        merged.writes = merged.writes + seen.writes
    end
end
for key in pairs(owedRows) do assert(owedWrote[key], "no row owing the saved key " .. key .. " wrote it under any state") end
local typed = {}
for tail in pairs(percentListed) do
    assert(percentSeen[tail], "the percent row " .. tail .. " was never typed into")
    typed[#typed + 1] = tail
end
table.sort(typed)
print("percent rows typed: " .. table.concat(typed, " "))
-- Target lists layer rows without a tip of their own (the castbar icon's), so a run over it must meet the shared tip.
local ranTarget = false
for _, scope in ipairs(SCOPES) do ranTarget = ranTarget or scope == "target" end
assert(filter or not ranTarget or sharedLayerTips > 0, "no layer slider showed the shared layer tip")
local names = {}
for shape, seen in pairs(allShapes) do
    local count = 0
    for _ in pairs(seen.rows) do count = count + 1 end
    names[#names + 1] = ("%s=%d rows/%d writes"):format(shape, count, seen.writes)
end
table.sort(names)
print("shapes: " .. table.concat(names, ", "))
if filter then assert(rows + presences > 0, "the filter matched no spec row: " .. filter) end
print(("PASS editor spec checks %s%s: %s"):format(client, filterNote, Counts(Totals())))
