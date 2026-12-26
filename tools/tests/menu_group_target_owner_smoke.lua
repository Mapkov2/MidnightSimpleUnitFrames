-- Group target highlighting belongs to the selected Group Frames scope: the Target Highlight part of the group editor.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    nativeButtonLifecycle = true, beforeCore = World.InstallNativeUnitInputs })
local M, core = mw.M, mw.core
local scopes, allScopes = { "party", "raid" }, { "party", "raid", "mythicraid" }
if M.SupportsFrameScope("mythicraid") then scopes[#scopes + 1] = "mythicraid" end
if core.Client.IsForever then assert(#scopes == 2, "Forever must not offer Mythic Raid") end
local checks = 0
local function Check(value, reason)
    checks = checks + 1
    assert(value, reason .. "\n" .. table.concat(mw.world.reported, "\n"))
end
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
local function IsTargetSwitch(path) return type(path) == "string" and path:match("^gf_[^.]+%.targetIndicator$") ~= nil end
-- The QoL page is still a page: none of its controls may save a group target switch.
local function PageTargetControls(page)
    local rows = {}
    for _, widget in ipairs(M.cache[page].searchWidgets or {}) do
        local spec = widget._msuf2ControlSchema
        local setting = spec and spec.setting
        local paths = type(setting) == "string" and { setting } or type(setting) == "table" and setting.keys or {}
        for _, path in ipairs(paths) do
            if IsTargetSwitch(path) then rows[#rows + 1] = widget; break end
        end
    end
    return rows
end
local function Fit(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    ui:RefreshSelection()
    Settle()
end
-- Opens the selected group's Target Highlight part and returns its switch.
local function Select(scope)
    local ui = M.GroupEditor.Open(scope, "Target Highlight")
    Check(ui and M.activeKey == "gf_editor", "Group Frames editor did not open")
    Fit(ui)
    Check(ui.scope == scope and M.GroupEditor.CurrentScope() == scope, "requested supported group scope was lost")
    local rows = {}
    for _, part in ipairs(ui.mod.adapter.Parts(scope)) do
        for _, row in ipairs(part.settings) do
            if IsTargetSwitch(row.savedKey) then rows[#rows + 1] = row end
        end
    end
    Check(#rows == 1, "Group Frames must expose exactly one selected-scope target switch")
    local part = ui.partByKey["Target Highlight"]
    Check(part and part.presence == rows[1], "the target switch is not the Target Highlight master")
    Check(ui:Reveal(scope, part.key, part.presence), "Target Highlight did not reveal its switch")
    local toggle = ui.unitEditorWidgets[part.presence.key]
    Check(toggle and toggle:IsVisible(), "Target Highlight switch is not on screen")
    Check(M.ControlSchema.ResolvePath(toggle._msuf2ControlSchema) == "gf_" .. scope .. ".targetIndicator",
        "group target switch resolved to another scope")
    return toggle, ui, part
end
-- Match the canonical menu-reset fixture: retain the clean booted factory profile.
core.GF.EnsureDB()
local factory = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
core.MSUF_CreateFactoryDefaultProfile = function() return assert(core.ProfileFields.CopySnapshot(factory)) end
for _, scope in ipairs(allScopes) do
    local conf = core.GF.GetConf(scope)
    conf.targetIndicator, conf.targetR = nil, 0.193
end
for _, scope in ipairs(scopes) do
    core.GF.GetConf(scope).enabled = true
    local toggle = Select(scope)
    Check(toggle:GetChecked() == true, "unset group target setting must default to on")
    for _, other in ipairs(allScopes) do core.GF.GetConf(other).targetIndicator = true end
    toggle:Click()
    Settle()
    Check(core.GF.GetConf(scope).targetIndicator == false, "click did not persist explicit false")
    for _, other in ipairs(allScopes) do
        if other ~= scope then Check(core.GF.GetConf(other).targetIndicator == true, "click changed another scope") end
        Check(core.GF.GetConf(other).targetR == 0.193, "target switch changed the shared color settings")
    end
    Check(mw:Select("opt_misc") ~= false, "QoL page did not open")
    Settle()
    Check(#PageTargetControls("opt_misc") == 0, "QoL still contains group target switches")
    toggle = Select(scope)
    Check(toggle:GetChecked() == false, "reopening lost the explicit false setting")
    toggle:Click()
    Settle()
    Check(core.GF.GetConf(scope).targetIndicator == true and toggle:GetChecked() == true,
        "click did not restore the selected scope to true")
    core.GF.GetConf(scope).enabled = false
    toggle = Select(scope)
    -- A turned-off group greys every switch but its own (menu_editor_frame_off_smoke): its target switch waits for the group's.
    Check(toggle:IsEnabled() == false, "a turned-off group left its target switch live")
    toggle:Click()
    Check(core.GF.GetConf(scope).targetIndicator == true, "a turned-off group wrote its target switch")
end
-- Exercise the real page-reset commands, not the reset helper implementation.
for _, scope in ipairs(allScopes) do core.GF.GetConf(scope).targetIndicator = false end
M.EnsureDB().general.highlightEnabled = false
Check(M.ResetPageToDefaults("opt_misc") == true, "QoL reset failed")
Settle()
Check(M.EnsureDB().general.highlightEnabled ~= false, "QoL reset stopped resetting its own mouseover control")
for _, scope in ipairs(allScopes) do
    Check(core.GF.GetConf(scope).targetIndicator == false, "QoL reset changed a group target setting")
    Check(core.GF.GetConf(scope).targetR == 0.193, "QoL reset changed group target color")
end
Check(M.ResetPageToDefaults("gf_editor") == true, "Group Frames reset failed")
Settle()
for _, scope in ipairs(allScopes) do
    Check(core.GF.GetConf(scope).targetIndicator ~= false, "Group Frames reset no longer restores every group scope")
end
-- Search uses the normal page keyword catalog and routes into the group editor.
local api = M.Search._CoreAPI
for _, query in ipairs({ "group targets", "gruppenziel", "target highlight" }) do
    api.RunSearchInputQuery(query, false)
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    local wanted
    for _, record in ipairs(api.SearchPages(query)) do
        if record.key == "gf_indicators" then wanted = record; break end
    end
    Check(wanted and wanted.exactTarget and wanted.exactTarget.controlId == "menu2.gf_indicators.group.field.targetindicator",
        "group target query did not find Target Highlight: " .. query)
    local opened, _, exact = api.OpenSearchTarget(wanted.key, query, wanted.label, nil, wanted.route, wanted.exactTarget)
    Check(opened and exact, "group target search result did not navigate")
    Settle()
    Check(M.activeKey == "gf_editor", "group target search routed outside Group Frames")
    local ui = M.cache.gf_editor.editorUI
    Check(ui.inspectedKey == "Target Highlight" and ui.inspectedSetting
        and ui.inspectedSetting.savedKey == "gf_" .. ui.scope .. ".targetIndicator", "wrong target switch for " .. query)
    local count = 0
    for _, part in ipairs(ui.mod.adapter.Parts(ui.scope)) do
        for _, row in ipairs(part.settings) do
            if IsTargetSwitch(row.savedKey) then count = count + 1 end
        end
    end
    Check(count == 1, "search navigation duplicated the selected target switch")
end
Check(M.ALIASES.target == "uf_target", "group target search replaced the existing Target frame shortcut")

local party, raid = core.GF.GetConf("party"), core.GF.GetConf("raid")
party.enabled, party.targetIndicator, raid.enabled, raid.targetIndicator = true, true, true, true
local db = M.EnsureDB()
-- The Target Highlight part carries the 7.0 card's warning as its inspector note: the frame outline can cover the highlight.
local function HasOutlineWarning(ui, layer)
    local note = ui.actionsNote
    return note ~= nil and note:IsShown() and note:GetText() ==
        M.Format("The frame outline can cover the target highlight. Set the target highlight layer to %d or higher.", layer)
end
local function Reopen(scope)
    core.GF.InvalidateCompiledSpecs(scope)
    return Select(scope)
end
db.bars.barOutlineThickness, db.general.barOutlineColorA = 2, 1
party.borderEnabled, party.hlOverride, party.barOutlineThickness, party.barOutlineColorA = true, true, 2, 1
raid.borderEnabled, raid.hlOverride = true, false
local toggle, ui = Reopen("party")
for _, scope in ipairs({ "priority", "pets" }) do
    for _, part in ipairs(ui.mod.adapter.Parts(scope)) do
        Check(part.key ~= "Target Highlight", scope .. " must not list a Target Highlight part")
    end
end
Check(not HasOutlineWarning(ui, 0), "the default target highlight should sit above an equal-layer normal outline")
party.barOutlineLayer = 3
toggle, ui = Reopen("party")
Check(HasOutlineWarning(ui, 3), "an outline on a higher layer can cover the target highlight")
party.targetIndicatorSize = 2.4
toggle, ui = Reopen("party")
Check(HasOutlineWarning(ui, 3), "the warning must use the runtime thickness of imported profiles")
party.targetIndicatorSize = nil
toggle:Click()
Settle()
Check(not HasOutlineWarning(ui, 3), "turning off Target Highlight should clear the warning")
toggle:Click()
Settle()
Check(HasOutlineWarning(ui, 3), "turning on Target Highlight should restore the warning")
-- The note follows the scope (raid inherits the global outline) and the part (no other part carries it).
ui:SetScope("raid")
ui:SelectPart("Target Highlight")
Check(not HasOutlineWarning(ui, 3), "the scope switch kept the party warning")
ui:SetScope("party")
ui:SelectPart("Target Highlight")
Check(HasOutlineWarning(ui, 3), "switching back to the party scope lost the warning")
-- With homes, the Whole group list row opens its home; its part alone is also listed in Target Highlight's home.
if ui.homes then M.UnitEditorHomes.Open(ui, "Whole group") else ui:SelectPart("Whole group") end
Check(not HasOutlineWarning(ui, 3), "another part shows the Target Highlight warning")
ui:SelectPart("Target Highlight")
Check(HasOutlineWarning(ui, 3), "selecting Target Highlight again lost the warning")
-- The warning's button writes the layer it names, in one undo step, and the warning goes.
-- A home lists the actions of all its parts in its strip (homeActionButtons): the warning's button is the one that names the layer.
local fix = ui.actionButtons and ui.actionButtons[1]
for _, button in ipairs(ui.homes and ui.homeActionButtons or {}) do
    if button:IsShown() and button._msuf2Label:GetText() == "Set layer to 3" then fix = button end
end
Check(fix and fix:IsShown() and fix._msuf2Label:GetText() == "Set layer to 3", "the warning has no Set layer button")
party.targetIndicatorLayer = nil
World.FireScript(fix, "OnClick", "LeftButton")
Settle()
Check(party.targetIndicatorLayer == 3 and not HasOutlineWarning(M.cache.gf_editor.editorUI, 3), "Set layer did not move the highlight in front")
Check(M.Undo(), "Set layer left nothing to undo")
Settle()
Check(not party.targetIndicatorLayer and HasOutlineWarning(M.cache.gf_editor.editorUI, 3), "Set layer is not one undo step")
local function TargetWidget(scope, key, kind)
    local _, ui, part = Select(scope)
    for _, row in ipairs(part.settings) do
        if row.kind == kind and row.savedKey == "gf_" .. scope .. "." .. key then
            Check(ui:Reveal(scope, part.key, row), "target " .. kind .. " did not reveal " .. key)
            return ui.unitEditorWidgets[row.key]
        end
    end
    error("missing target " .. kind .. " " .. key)
end
local function TargetSlider(scope, key) return TargetWidget(scope, key, "slider") end
local FireScript = World.FireScript
local sizeSlider = TargetSlider("party", "targetIndicatorSize")
Check(sizeSlider:GetValue() == 2, "old profiles need the default size")
Check(HasOutlineWarning(ui, 3), "the default thickness is not above the outline")
-- The note answers the written value at once, before the queued runtime apply compiles it.
local function Note() return HasOutlineWarning(M.cache.gf_editor.editorUI, 3) end
FireScript(sizeSlider, "OnValueChanged", 5)
Check(not Note(), "a thicker highlight kept the warning")
FireScript(sizeSlider, "OnValueChanged", 2)
Check(Note(), "a thinner highlight did not bring the warning back")
FireScript(sizeSlider, "OnValueChanged", 5)
local layerSlider = TargetSlider("party", "targetIndicatorLayer")
Check(layerSlider:GetValue() == 0, "old profiles need the default layer")
Check(layerSlider._msuf2LayerShortcutButton, "target layer does not link to the Layer Overview")
FireScript(layerSlider, "OnValueChanged", 3)
Settle()
Check(not HasOutlineWarning(M.cache.gf_editor.editorUI, 3), "moving the target highlight in front must immediately clear the warning")
Check(party.targetIndicatorSize == 5 and party.targetIndicatorLayer == 3, "target sliders did not write the party settings")
Check(not raid.targetIndicatorSize and not raid.targetIndicatorLayer, "party target sliders changed another scope")
Check(M.GroupPage.CopyGroupSettings("party", "raid", { highlight = true }), "could not copy the target highlight settings")
Check(raid.targetIndicatorSize == 5 and raid.targetIndicatorLayer == 3, "copied highlight lost the party values")
-- The style is the group's own: solid border until chosen, copied with the highlight. The gradient lies inside a square
-- frame, clear of a plain outline; border art reaches inside, and other shapes draw it outside like the outline.
party.targetIndicatorLayer = nil
party.targetIndicatorSize = nil
Reopen("party")
local style = TargetWidget("party", "targetIndicatorStyle", "dropdown")
Check(style:GetValue() == "BORDER" and Note(), "old profiles need the solid border")
style._msuf2OnValueChanged("GRADIENT")
Check(not Note(), "choosing the soft gradient kept the solid border's warning")
style._msuf2OnValueChanged("BORDER")
Check(Note(), "going back to the solid border lost its warning")
style._msuf2OnValueChanged("GRADIENT")
Settle()
Check(party.targetIndicatorStyle == "GRADIENT" and raid.targetIndicatorStyle == nil, "the style did not write the party setting alone")
party.targetIndicatorSize = nil
Check(not HasOutlineWarning(select(2, Reopen("party")), 3), "a soft gradient lies clear of the outline")
local function GradientWarning(shape, thickness, texture, inside)
    party.frameBarShape, party.barOutlineThickness, party.barOutlineTexture, party.barOutlineInside = shape, thickness, texture, inside
    return HasOutlineWarning(select(2, Reopen("party")), 3)
end
Check(not GradientWarning("ROUNDED", 2), "a thin outline leaves the outer half of a rounded gradient visible")
Check(GradientWarning("ROUNDED", 4), "an outline as wide as the rounded gradient covers it")
Check(GradientWarning(nil, 2, "BORDER:BLIZZARD"), "border art covers a square gradient")
Check(GradientWarning(nil, 2, "BORDER:BLIZZARD", true), "border art kept on the frame covers a square gradient")
Check(not GradientWarning(nil, 0, "BORDER:BLIZZARD"), "border art of an outline without thickness is not drawn")
Check(GradientWarning("ROUNDED", 2, "BORDER:BLIZZARD"), "border art covers a rounded gradient")
Check(not GradientWarning("ROUNDED", 2, "BORDER:BLIZZARD", true), "border art kept on the frame lies clear of a rounded gradient")
Check(not GradientWarning(nil, 2), "the warning outlived the border art")
toggle = select(1, Select("party"))
toggle:Click()
Settle()
Check(not TargetWidget("party", "targetIndicatorStyle", "dropdown"):IsEnabled(), "the style stays usable while the highlight is off")
Select("party"):Click()
Settle()
Check(TargetWidget("party", "targetIndicatorStyle", "dropdown"):IsEnabled(), "the style did not come back with the highlight")
Check(M.GroupPage.CopyGroupSettings("party", "raid", { highlight = true }) and raid.targetIndicatorStyle == "GRADIENT",
    "copied highlight lost the style")
party.targetIndicatorStyle = nil
party.targetIndicatorSize, party.targetIndicatorLayer = nil, nil
Check(M.GroupPage.CopyGroupSettings("party", "raid", { highlight = true }), "could not copy defaults from a sparse group profile")
Check(not raid.targetIndicatorSize and not raid.targetIndicatorLayer and not raid.targetIndicatorStyle, "copying defaults did not clear the destination values")
raid.borderEnabled, raid.targetIndicator = true, true
db.bars.barOutlineLayer = 4
-- Highlight-only copy preserves Raid's master flag and marks Party's individual outline overrides instead.
Check(raid.hlOverride == false and raid.barStyle and raid.barStyle.barOutlineLayer == true and raid.barStyle.barOutlineColorA == true
    and HasOutlineWarning(select(2, Reopen("raid")), 3), "copied outline should keep Party's layer and alpha")
M.GlobalPage.SetBarKeyOwner(raid, "barOutlineLayer", nil)
M.GlobalPage.SetBarKeyOwner(raid, "barOutlineColorA", nil)
Check(HasOutlineWarning(select(2, Reopen("raid")), 4), "raid warning should use the inherited layer")
raid.borderEnabled = false
Check(not HasOutlineWarning(select(2, Reopen("raid")), 4), "disabled outline should not warn")
raid.borderEnabled, db.general.barOutlineColorA = true, 0
Check(not HasOutlineWarning(select(2, Reopen("raid")), 4), "transparent outline should not warn")
Check(db == M.EnsureDB(), "the profile changed under the test")
print("menu_group_target_owner_smoke: " .. flavor .. " passed (" .. checks .. " checks)")
