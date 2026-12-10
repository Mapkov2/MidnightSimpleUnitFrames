-- The group editor opens one aura lane part per scope: a repeated walk builds nothing new, the shared aura motion switch is
-- offered where the client supports it, and the preview keeps its client-specific layer handle.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    nativeButtonLifecycle = true, beforeCore = World.InstallNativeUnitInputs })
local M = mw.M
local LANES = { { "buff", "Buffs" }, { "debuff", "Debuffs" }, { "externals", "Externals" } }
local motionSupported = flavor == "Mainline" or flavor == "Forever"
-- The settling walk adds 6 frames on Mainline and Forever and none on the other clients (2026-12-07).
local FRAME_BUDGET, SETTLE_BUDGET = 4000, 12
local function Settle() mw:RunTimers() M.Theme.StopAllMenuAnimations() end
local function Fit(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    ui:RefreshSelection()
    Settle()
end
local function Row(part, control)
    local found
    for _, row in ipairs(part.settings) do
        if row.control == control then
            assert(not found, "duplicate row: " .. control)
            found = row
        end
    end
    return found
end
-- The motion switch of every lane and of the spell icons is one shared setting; it must not exist on clients without it.
local function CheckMotion(ui, scope, partKey, control)
    local motion = Row(ui.partByKey[partKey], control)
    assert((motion ~= nil) == motionSupported, "unexpected aura motion switch: " .. scope .. ":" .. control)
    if not motion then return end
    assert(ui:Reveal(scope, partKey, motion), "aura motion switch did not reveal: " .. control)
    local widget = assert(ui.unitEditorWidgets[motion.key], "aura motion switch has no control: " .. control)
    assert(M.ControlSchema.ResolvePath(widget._msuf2ControlSchema) == "auras3.shared.animateNewIcons"
        and widget._msuf2CommandAction, "animation control lost its shared setting: " .. control)
end
local function OpenLane(scope, lane, partKey)
    local ui = M.GroupEditor.Open(scope, partKey)
    Fit(ui)
    assert(ui.scope == scope and ui.inspectedKey == partKey, "lane part did not open: " .. scope .. ":" .. lane)
    for _, row in ipairs(ui.partByKey[partKey].settings) do
        local owner = row.control and row.control:match("%.lane%.(%w+)%.")
        assert(owner == nil or owner == lane, "lane part carries the row of another lane: " .. row.control)
    end
    CheckMotion(ui, scope, partKey, "menu2.gf_auras.auras.group-style.lane." .. lane .. ".animate-new-icons")
    return ui
end
local function OpenSpells(scope)
    local ui = M.GroupEditor.Open(scope, "Spell indicators")
    Fit(ui)
    assert(ui.scope == scope and ui.inspectedKey == "Spell indicators", "spell indicators did not open: " .. scope)
    CheckMotion(ui, scope, "Spell indicators", "menu2.gf_auras.auras.spell.style.animate-new-icons")
    return ui
end
local start = mw:Frames()
-- A cold route to the aura page opens the one retained group editor.
assert(M.SelectPage("gf_auras"))
Settle()
assert(M.activeKey == "gf_editor", "the aura page did not route into the group editor")
local first = assert(M.cache.gf_editor.editorUI)
assert(M.GroupPage.AuraWorkspaceView():match("^" .. M.GroupPage.CurrentScope() .. ":"),
    "group aura search view must use the active group scope")
local function Walk()
    local combinations = 0
    for _, scope in ipairs(M.GroupSpecs.SCOPE_VALUES) do
        for _, lane in ipairs(LANES) do
            assert(OpenLane(scope.value, lane[1], lane[2]) == first, "lane selection built another editor: " .. scope.value)
            combinations = combinations + 1
        end
        assert(OpenSpells(scope.value) == first, "spell selection built another editor: " .. scope.value)
        combinations = combinations + 1
    end
    return combinations
end
local combinations = Walk()
assert(combinations == #M.GroupSpecs.SCOPE_VALUES * (#LANES + 1), "not every scope and lane was walked")
assert(mw:Frames() - start <= FRAME_BUDGET, "group-area frame budget exceeded: " .. (mw:Frames() - start))
-- A row at the edge of the view is first painted once the rows above it have their real heights: the second walk settles that,
-- with a handful of rows at most.
local walked = mw:Frames()
assert(Walk() == combinations)
local settled = mw:Frames() - walked
assert(settled <= SETTLE_BUDGET, "the settling walk created frames: " .. settled)
local frames, regions = mw:Frames(), 0
for _, frame in ipairs(mw.world.widgets.frames) do regions = regions + #frame.regions end
assert(Walk() == combinations)
assert(mw:Frames() == frames, "a repeated walk created frames")
local after = 0
for _, frame in ipairs(mw.world.widgets.frames) do after = after + #frame.regions end
assert(after == regions, "a repeated walk created regions")
-- The scope selector returns to the lane each scope last showed, without rebuilding the shared preview.
local ui = M.GroupEditor.Open("party", "Debuffs")
Fit(ui)
local previewFrame = ui.preview.frame
assert(ui:SetScope("raid"), "scope selector refused raid")
Fit(ui)
assert(ui.scope == "raid", "scope selector did not select raid")
assert(ui:SetScope("party"), "scope selector refused party")
Fit(ui)
assert(first == M.cache.gf_editor.editorUI and ui == first and ui.scope == "party" and ui.inspectedKey == "Debuffs",
    "scope selector did not select its retained lane")
assert(ui.preview.frame == previewFrame and mw:Frames() == frames, "scope selector rebuilt shared chrome")
local handle = ui.groupBox._handles.status_layerStatusText
assert((handle ~= nil) == (flavor == "Forever"), "unexpected layer status handle availability")
if handle then assert(handle._label:GetText() == "Layer Status Text", "layer status handle lost its creation label") end
print(string.format("menu_group_area_cache_smoke %s: %d selections, %d frames, %d of them in the settling walk", flavor, combinations,
    mw:Frames() - start, settled))
