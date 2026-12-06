local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { beforeCore = World.InstallNativeUnitInputs,
    nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
local M, db = mw.M, mw.env.MSUF_DB
assert(M.AuraLists, "Aura lists must be in the Options load graph")
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()

assert(M.Open("home"))
local function open(unit, part)
    local group = unit == "party" or unit == "raid" or unit == "mythicraid"
    local openEditor = group and M.GroupEditor.Open or M.EditorPilot.Open
    local ui = assert(openEditor(unit, part))
    mw:RunTimers()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    local edit
    for _, button in ipairs(ui.actionButtons) do
        if button:IsVisible() and button.action.label:find(M.Tr("Edit list"), 1, true) then edit = button break end
    end
    assert(edit, "missing Edit list on " .. unit .. "/" .. part):Click("LeftButton")
    mw:RunTimers()
    local page = group and "gf_editor" or "uf_editor"
    assert(M.activeKey == page, "list left its frame editor")
    assert(ui == M.cache[page].editorUI and ui.scope == unit and ui.inspectedKey == part, "Edit list lost its source element")
    ui:Layout()
    ui:Paint()
    assert(ui.elementPanel:IsVisible() and not ui.inspector:IsVisible(), "inspector overlaps the list")
    assert(ui.auraListTool.scroll:IsVisible() and not ui.previewColumn:IsVisible())
    assert(ui.auraListTool.back:IsVisible() and not ui.auraListTool.selector:IsVisible())
    return assert(ui.auraListEntry)
end
local function control(entry, suffix)
    for _, widget in ipairs(entry.searchWidgets) do
        local id = widget._msuf2RuntimeControlId
        if id and id:sub(-#suffix) == suffix and widget:IsVisible() then return widget end
    end
    error("missing visible aura list control " .. suffix)
end

local function stored()
    local record = db.auras3.customContainers.perUnit.target
    return record and H.Literal(record) or "nil"
end
for _, item in ipairs(M.navItems) do assert(item.key ~= "aura_lists", "standalone list in the rail") end
local before = stored()
assert(M.AuraLists.Action("target", "Custom container 2").label:match("%(0%)$"))
open("target", "Buffs")
local custom = open("target", "Custom container 2")
assert(stored() == before, "browsing a sparse profile materialized a custom container")
local input = control(custom, ".custom-container.whitelist.input")
input:SetText("21562")
control(custom, ".custom-container.custom2.whitelist.add"):Click("LeftButton")
mw:RunTimers()
local items = db.auras3.customContainers.perUnit.target.items
assert(items[2].spellIDs == "21562", "adding a whitelist spell targeted a different container")
assert(not items[1], "the list write created an unrelated container")
local ui = M.cache.uf_editor.editorUI
ui.auraListTool.back:Click("LeftButton")
assert(ui.inspectedKey == "Custom container 2" and ui.previewColumn:IsVisible() and ui.inspector:IsVisible())
assert(not ui.auraListTool.frame:IsShown())
local edited
for _, button in ipairs(ui.actionButtons) do
    if button:IsVisible() and button.action.label:match("%(1%)$") then edited = button end
end
assert(edited, "Back did not refresh the number of entries")
local after = stored()
local playerList = open("player", "Custom container 2")
playerList.sections.aura_reminder_enchants_2._msuf2CollapsibleEntry.SetOpenImmediate(true)
local enchant = control(playerList, ".custom-container.reminder.enchant-main-hand")
assert(M.ControlSchema.ResolvePath(enchant._msuf2ControlSchema) == "auras3.customContainers.perUnit.player.items.2.reminderEnchantMainHand")
enchant._msuf2CommandAction.set(true)
assert(db.auras3.customContainers.perUnit.player.items[2].reminderEnchantMainHand == true)
assert(not items[2].reminderEnchantMainHand)
open("player", "Defensive Buffs")
open("target", "Dots on target")
assert(M.AuraLists.Action("target", "Custom container 2").label:match("%(1%)$"))
assert(after == stored(), "browsing sibling lists changed the edited container")
assert(M.AuraLists.Supports("party", "Spell indicators"))
assert(not M.AuraLists.Supports("pettarget", "Auras"))
local blacklist = open("party", "Buffs")
control(blacklist, ".lane.buff.blacklist.manual-input"):SetText("21562")
control(blacklist, ".scope.party.lane.buff.blacklist.add"):Click("LeftButton")
mw:RunTimers()
assert(M.AuraLists.Action("party", "Buffs").label:match("%(1%)$"))
control(blacklist, ".entry.21562.remove"):Click("LeftButton")
mw:RunTimers()
assert(M.AuraLists.Action("party", "Buffs").label:match("%(0%)$"))
open("raid", "Debuffs")
M.gfScope = "raid"
local spells = open("party", "Spell indicators")
assert(spells.sections.si, "missing native spell indicator editor")
local party, raid = mw.core.GF.GetConf("party"), mw.core.GF.GetConf("raid")
local raidSpec = raid.spellIndicators and raid.spellIndicators.spec
control(spells, ".spell.spec")._msuf2CommandAction.set("multi")
assert(party.spellIndicators.spec == "multi", "group spell dropdown changed the wrong scope")
assert((raid.spellIndicators and raid.spellIndicators.spec) == raidSpec, "party spell edit changed the raid profile")
open("target", "Buffs")
assert(M.gfScope == "raid", "list page leaked its temporary group scope")
assert(M.AuraLists.Open("target", "Auras") and ui.inspectedKey == "Aura lists" and ui.auraListTool.selector:IsVisible())
ui.auraListTool.selector:GetScript("OnClick")(ui.auraListTool.selector)
assert(M.Widgets.IsDropdownOpen())
M.Widgets.CloseDropdown()
ui.auraListTool.selector._msuf2OnValueChanged("custom2")
assert(ui.inspectedKey == "Aura lists" and ui.auraListTool.selector:IsVisible())
ui.auraListTool.back:Click("LeftButton")
assert(ui.inspectedKey == "Custom container 2" and not ui.auraListEntry and ui.inspector:IsVisible())
assert(ui:SelectPart("Aura lists"))
assert(ui:SelectPart("Health", false) and not ui.auraListTool.frame:IsShown() and ui.inspector:IsVisible())
assert(not M.AuraLists.Open("targettarget", "Auras"))
assert(not M.AuraLists.Supports("pet", "Dots on target"))

local req = { key = "target", pageKey = "uf_target", component = "castbar", source = "unit-popup", explicit = true }
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = req
assert(not M.OpenEditModeEditor("profiles") and not req.consumed)
local editor = assert(M.OpenEditModeEditor("uf_target"))
assert(req.consumed and editor.scope == "target" and editor.inspectedKey == "Castbar")
assert(not M.OpenEditModeEditor("uf_target"), "consumed Edit Mode request repeated")
req.consumed, req.source = nil, "preview"
assert(not M.OpenEditModeEditor("uf_target") and not req.consumed)
req.source, req.component = "mover-inspect", "casttime"
assert(M.OpenEditModeEditor("uf_target") and editor.inspectedKey == "Castbar time", "mover did not open the cast time")
req.consumed, req.component, req.slot = nil, "auras", "debuff"
assert(M.OpenEditModeEditor("uf_target") and editor.inspectedKey == "Debuffs", "mover opened the wrong aura lane")
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = {
    key = "gf_raid", pageKey = "gf_layout", component = "targethighlight", source = "mover-inspect", explicit = true,
}
local raidEditor = assert(M.OpenEditModeEditor("gf_layout"))
assert(raidEditor.scope == "raid" and raidEditor.inspectedKey == "Target Highlight", "mover opened the wrong raid indicator")
assert(M.Open("auras") and M.activeKey == "uf_editor" and editor.scope == "all frames" and editor.inspectedKey == "Auras")
for _, page in ipairs({ "auras3_buffs", "auras3_debuffs" }) do
    assert(M.Open(page) and M.activeKey == "uf_editor" and editor.scope == "all frames")
    local lane = page == "auras3_buffs" and "Buffs" or "Debuffs"
    assert(editor.inspectedKey == lane, "old appearance link lost its lane")
end
assert(M.EditorPilot.Open("target"))
assert(M.Open("auras3_filters") and editor.scope == "target" and editor.inspectedKey == "Buffs")
assert(M.Open("auras3_custom") and editor.scope == "target" and editor.inspectedKey == "Custom container 1")
assert(M.GroupEditor.Open("raid"))
assert(M.Open("auras3_custom") and M.cache.gf_editor.editorUI.inspectedKey == "Spell indicators")
assert(M.Open("gameplay"))
mw:RunTimers()
local gameplay = M.cache.gameplay
local cross = gameplay.sections.gameplay_crosshair
cross._msuf2CollapsibleEntry.SetOpenImmediate(true)
local enable = control(gameplay, ".crosshair.enabled")
local preview
for _, f in ipairs(mw.world.widgets.frames) do
    if f:GetParent() == cross and f.horiz and f.vert then preview = f; break end
end
assert(preview, "missing native crosshair preview")
local _, _, _, px, py = preview:GetPoint()
local _, _, _, ex = enable:GetPoint()
assert(py == -50 and px < ex or py == -412 and math.abs(px - ex) < 20, "crosshair controls overlap the preview")
print("PASS " .. client .. ": native aura lists, isolated writes and Edit Mode component route")
