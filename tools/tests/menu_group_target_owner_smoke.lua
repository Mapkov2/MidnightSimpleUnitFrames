-- Group target highlighting belongs to the selected Group Frames scope.
-- Optional arg3 replays the pre-relocation page sources for a negative control.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        MW.InstallNativeUnitInputs(world)
    end }, arg[3])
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
local function TargetControls(page)
    local rows = {}
    for _, widget in ipairs(M.cache[page].searchWidgets or {}) do
        local spec = widget._msuf2ControlSchema
        local setting = spec and spec.setting
        local paths = type(setting) == "string" and { setting } or type(setting) == "table" and setting.keys or {}
        for _, path in ipairs(paths) do
            if path:match("^gf_[^.]+%.targetIndicator$") then rows[#rows + 1] = widget; break end
        end
    end
    return rows
end
local function Select(scope)
    M.SetMenuStateValue("gfScope", scope)
    Check(mw:Select("gf_indicators") ~= false, "Group Frames indicators page did not open")
    Settle()
    Check(M.GroupPage.CurrentScope() == scope, "requested supported group scope was lost")
    local rows = TargetControls("gf_indicators")
    Check(#rows == 1, "Group Frames must expose exactly one selected-scope target switch")
    Check(M.ControlSchema.ResolvePath(rows[1]._msuf2ControlSchema) == "gf_" .. scope .. ".targetIndicator",
        "group target switch resolved to another scope")
    return rows[1]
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
    Check(#TargetControls("opt_misc") == 0, "QoL still contains group target switches")
    toggle = Select(scope)
    Check(toggle:GetChecked() == false, "reopening lost the explicit false setting")
    toggle:Click()
    Settle()
    Check(core.GF.GetConf(scope).targetIndicator == true and toggle:GetChecked() == true,
        "click did not restore the selected scope to true")
    core.GF.GetConf(scope).enabled = false
    M.InvalidatePage("gf_indicators")
    toggle = Select(scope)
    Check(toggle:IsEnabled() ~= false, "disabled group frames prevent configuring target highlighting")
    toggle:Click()
    Check(core.GF.GetConf(scope).targetIndicator == false, "disabled frame scope switch did not write")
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
Check(M.ResetPageToDefaults("gf_indicators") == true, "Group Frames reset failed")
Settle()
for _, scope in ipairs(allScopes) do
    Check(core.GF.GetConf(scope).targetIndicator ~= false, "Group Frames reset no longer restores every group scope")
end
-- Search uses the normal page keyword catalog and routes into the real page.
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
    Check(wanted ~= nil, "group target query did not find Group Frames: " .. query)
    Check(api.OpenSearchTarget(wanted.key, query, wanted.label, nil, wanted.route, wanted.exactTarget) ~= false,
        "group target search result did not navigate")
    Settle()
    Check(M.activeKey == "gf_indicators", "group target search routed outside Group Frames")
    Check(#TargetControls("gf_indicators") == 1, "search navigation duplicated the selected target switch")
end
Check(M.ALIASES.target == "uf_target", "group target search replaced the existing Target frame shortcut")
local function HasOutlineWarning(toggle, layer)
    local card = toggle:GetParent()
    while card and not card._msuf2ControlCard do card = card:GetParent() end
    Check(card ~= nil, "missing Target Highlight card")
    local message = M.Format("The frame outline can cover the target highlight. Set the target highlight layer to %d or higher.", layer)
    for _, region in ipairs({ card:GetRegions() }) do
        if region:GetObjectType() == "FontString" and region:IsShown() and region:GetText() == message then return true end
    end
    return false
end

local function Reopen(scope)
    core.GF.InvalidateCompiledSpecs(scope)
    M.InvalidatePage("gf_indicators")
    return Select(scope)
end

local party, raid = core.GF.GetConf("party"), core.GF.GetConf("raid")
local db = M.EnsureDB()
db.bars.barOutlineThickness, db.general.barOutlineColorA = 2, 1
party.enabled, party.borderEnabled, party.targetIndicator, party.hlOverride = true, true, true, true
party.barOutlineThickness, party.barOutlineColorA = 2, 1
raid.enabled, raid.borderEnabled, raid.targetIndicator, raid.hlOverride = true, true, true, false
local toggle = Reopen("party")
Check(not HasOutlineWarning(toggle, 0), "the default target highlight should sit above an equal-layer normal outline")
party.barOutlineLayer = 3
toggle = Reopen("party")
Check(HasOutlineWarning(toggle, 3), "an outline on a higher layer can cover the target highlight")
party.targetIndicatorSize = 2.4
toggle = Reopen("party")
Check(HasOutlineWarning(toggle, 3), "the warning must use the runtime thickness of imported profiles")
party.targetIndicatorSize = nil
toggle:Click()
Settle()
Check(not HasOutlineWarning(toggle, 3), "turning off Target Highlight should clear the warning")
toggle:Click()
Settle()
Check(HasOutlineWarning(toggle, 3), "turning on Target Highlight should restore the warning")

local function TargetSlider(scope, key)
    for _, widget in ipairs(M.cache.gf_indicators.searchWidgets) do
        local spec = widget._msuf2ControlSchema
        if spec and spec.kind == "slider" and spec.setting and M.ControlSchema.ResolvePath(spec) == "gf_" .. scope .. "." .. key then
            return widget
        end
    end
    error("missing target slider " .. key)
end
local FireScript = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().FireScript
local sizeSlider = TargetSlider("party", "targetIndicatorSize")
local layerSlider = TargetSlider("party", "targetIndicatorLayer")
Check(sizeSlider:GetValue() == 2 and layerSlider:GetValue() == 0, "old profiles need the default size and layer")
Check(layerSlider._msuf2LayerShortcutButton, "target layer does not link to the Layer Overview")
FireScript(sizeSlider, "OnValueChanged", 5)
FireScript(layerSlider, "OnValueChanged", 3)
Settle()
Check(party.targetIndicatorSize == 5 and party.targetIndicatorLayer == 3, "target sliders did not write the party settings")
Check(not raid.targetIndicatorSize and not raid.targetIndicatorLayer, "party target sliders changed another scope")
Check(not HasOutlineWarning(toggle, 3), "moving the target highlight in front must immediately clear the warning")
Check(M.GroupPage.CopyGroupSettings("party", "raid", { highlight = true }), "could not copy the target highlight settings")
Check(raid.targetIndicatorSize == 5 and raid.targetIndicatorLayer == 3, "copied highlight lost the party values")
party.targetIndicatorSize, party.targetIndicatorLayer = nil, nil
Check(M.GroupPage.CopyGroupSettings("party", "raid", { highlight = true }), "could not copy defaults from a sparse group profile")
Check(not raid.targetIndicatorSize and not raid.targetIndicatorLayer, "copying defaults did not clear the destination values")
raid.hlOverride, raid.borderEnabled, raid.targetIndicator = false, true, true
db.bars.barOutlineLayer = 4
Check(HasOutlineWarning(Reopen("raid"), 4), "raid warning should use the inherited layer")
raid.borderEnabled = false
Check(not HasOutlineWarning(Reopen("raid"), 4), "disabled outline should not warn")
raid.borderEnabled, db.general.barOutlineColorA = true, 0
Check(not HasOutlineWarning(Reopen("raid"), 4), "transparent outline should not warn")
-- The Party member targets have their own gap. Exercise the real lazy section,
-- sample positions and the secure layout with the XML regions supplied by the fixture.
local env, GF = mw.env, core.GF
local create = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template, ...)
    local frame = create(kind, name, parent, template, ...)
    if template == "MSUF_GroupAdditionalUnitTemplate" then
        local health = create("StatusBar", nil, frame)
        frame.Health = health
        health.Name = health:CreateFontString()
        health.Background = health:CreateTexture()
        GF.AdditionalUnitOnLoad(frame)
    end
    return frame
end
party.enabled, party.showSolo, party.targetsEnabled = true, true, true
party.targetsWidth, party.targetsHeight, party.targetsColumns = 100, 24, 1
party.targetsIncludePlayer, party.targetsSpacing = false, nil
local oldSpacing, raidSpacing = party.spacing, raid.targetsSpacing
M.SetMenuStateValue("gfScope", "raid")
api.GetSearchRecords()
Settle()
local first
for _, query in ipairs({ "target spacing", "target name spacing", "zielabstand" }) do
    first = api.SearchPages(query)[1]
    Check(first and first.exactTarget and first.exactTarget.settingKey == "gf_party.targetsSpacing", "wrong spacing result for " .. query)
end
local selected, anchored, exact = api.OpenSearchTarget(first.key, "zielabstand", first.label, nil, first.route, first.exactTarget)
Check(selected and anchored and exact and M.GroupPage.CurrentScope() == "party", "spacing result did not open Party from Raid")
Settle()
local spacing
for _, widget in ipairs(M.cache.gf_layout.searchWidgets) do
    local spec = widget._msuf2ControlSchema
    if spec and spec.kind == "slider" and spec.key == "targetsSpacing" then spacing = widget end
end
Check(spacing and spacing:GetValue() == 2, "missing default member target spacing")
Check(spacing._msuf2ExactTargetContracts.groupScope.party == "gf_party.targetsSpacing"
    and not spacing._msuf2ExactTargetContracts.groupScope.raid, "member target spacing leaked to Raid")
local host = create("Frame", nil, env.UIParent)
local function VerifyGrid(gap, width, height, index, x, y)
    local sample, spec = GF.RenderAdditionalPreview(host, "party", "targets")
    Check(spec.spacing == gap and spec.totalWidth == width and spec.totalHeight == height, "wrong target grid bounds")
    GF.RefreshAdditionalGroups()
    local live = assert(core.PublicGlobals.MSUF_GroupAdditional_Targets)
    Check(live:GetWidth() == width and live:GetHeight() == height, "live target holder differs from preview")
    local function CheckButton(button)
        local _, _, _, left, top = button:GetPoint(1)
        Check(left == x and top == y, "wrong member target offset")
    end
    CheckButton(sample.buttons[index])
    CheckButton(select(index, live:GetChildren()))
end
VerifyGrid(2, 100, 102, 4, 0, -78)
FireScript(spacing, "OnValueChanged", 12)
Settle()
Check(party.targetsSpacing == 12 and party.spacing == oldSpacing and raid.targetsSpacing == raidSpacing, "wrong spacing setting")
Check(core.PublicGlobals.MSUF_GroupAdditional_Targets:GetHeight() == 132, "slider did not reflow the live grid")
VerifyGrid(12, 100, 132, 4, 0, -108)
party.targetsColumns, party.targetsIncludePlayer = 2, true
VerifyGrid(12, 212, 96, 4, 112, -36)
VerifyGrid(12, 212, 96, 5, 0, -72)
local live = assert(core.PublicGlobals.MSUF_GroupAdditional_Targets)
mw.world:EnterCombat()
party.targetsSpacing = 0
GF.RefreshAdditionalGroups()
Check(live:GetHeight() == 96, "secure targets moved in combat")
mw.world:LeaveCombat()
Check(live:GetHeight() == 72, "pending target gap was not applied on regen")
VerifyGrid(0, 200, 72, 4, 100, -24)
party.targetsSpacing = 99
VerifyGrid(40, 240, 152, 5, 0, -128)
Check(GF.GetAdditionalPreviewSpec("party", "pets").spacing == 2, "member spacing changed pet layout")
Check(not GF.GetAdditionalPreviewSpec("raid", "targets").enabled, "member targets must stay Party-only")
env.CreateFrame = create
print("menu_group_target_owner_smoke: " .. flavor .. " passed (" .. checks .. " checks)")
