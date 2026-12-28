-- The group editor keeps what 7.0's group pages offered: the page reset that resets every group, the search hit that
-- lands on the "+" tile of the Spell Icons workspace, and the warning colour of the Target Highlight outline note.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    nativeButtonLifecycle = true, beforeCore = World.InstallNativeUnitInputs })
local M, core, env = mw.M, mw.core, mw.env
local checks = 0
local function Check(value, reason)
    checks = checks + 1
    assert(value, reason .. "\n" .. table.concat(mw.world.reported, "\n"))
end
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
-- The fake text widgets keep no colour: remember the last one each label was given.
local widgetMethods = getmetatable(env.UIParent).__index
local setTextColor = widgetMethods.SetTextColor
function widgetMethods.SetTextColor(self, r, g, b, a)
    self.msufTextColor = { r, g, b, a }
    return setTextColor(self, r, g, b, a)
end
local function Fit(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    ui:RefreshSelection()
    Settle()
end
local scopes = { "party", "raid" }
if M.SupportsFrameScope("mythicraid") then scopes[#scopes + 1] = "mythicraid" end
core.GF.EnsureDB()
-- The canonical menu-reset fixture: the clean booted profile is the factory profile.
local fields = core.ProfileFields
local factory = assert(fields.CopySnapshot(M.EnsureDB()))
core.MSUF_CreateFactoryDefaultProfile = function() return assert(fields.CopySnapshot(factory)) end

-- 1. Reset page: one button, one confirmation, one undo step, every group back to defaults, the character's pins kept.
local db = M.EnsureDB()
local char = assert(core.Require("MSUF_GetCharKey", "group editor parity smoke")())
local global = env.MSUF_GlobalDB
global.char = global.char or {}
global.char[char] = global.char[char] or {}
local pins = { { name = "Alpha-Realm", guid = "Player-1" }, { name = "Bravo-Realm", guid = "Player-2" } }
global.char[char].priorityFrames = { pins = pins }
global.char.OtherCharacter = { priorityFrames = { pins = { { name = "Separate-Realm" } } } }
-- Layout, position, bars, scope override, auras and indicators of every group, and the Priority frames' size. A reset replaces nested
-- tables, so each edit reads its table again.
local edits = {}
local function Edit(scope, sub, key, value)
    local function Conf()
        local conf = scope == "priority" and core.GF.GetPriorityConf() or core.GF.GetConf(scope)
        return sub and conf[sub] or conf
    end
    local base = sub and factory["gf_" .. scope][sub] or factory["gf_" .. scope]
    Check(type(Conf()) == "table" and base[key] ~= value, "the edit of " .. scope .. "." .. key .. " is missing or the default")
    Conf()[key] = value
    edits[#edits + 1] = { conf = Conf, key = key, value = value, base = base, name = scope .. "." .. (sub and sub .. "." or "") .. key }
end
for i, scope in ipairs(scopes) do
    local conf = core.GF.GetConf(scope)
    Edit(scope, nil, "width", 231 + i)
    Edit(scope, nil, "offsetX", 301 + i)
    Edit(scope, nil, "hpBarAlpha", .31)
    Edit(scope, nil, "hlOverride", not conf.hlOverride)
    Edit(scope, nil, "targetIndicator", false)
    Edit(scope, nil, "rangeFadeEnabled", not conf.rangeFadeEnabled)
    Edit(scope, "auras", "enabled", false)
end
Edit("priority", nil, "width", 277)
local function AllEdited()
    for _, edit in ipairs(edits) do
        if edit.conf()[edit.key] ~= edit.value then return false, edit.name end
    end
    return true
end
local function CheckAll(all, reason)
    local ok, name = all()
    Check(ok, reason .. ": " .. tostring(name))
end
local function AllDefault()
    for _, edit in ipairs(edits) do
        if edit.conf()[edit.key] ~= edit.base[edit.key] then return false, edit.name end
    end
    return true
end
M.SyncExternalHistoryState()
local ui = M.GroupEditor.Open("party")
Check(ui and M.activeKey == "gf_editor", "Group Frames editor did not open")
Fit(ui)
-- The picture keeps only the scope reset in the header. Whole group now owns the page reset on homes.
local toolbar = M.frame.status.resetPageButton
local function HomeReset()
    Check(M.PageHasReset("gf_editor") and ui.homes and not toolbar:IsShown(), "expected the reset in Whole group only")
    local found
    for _, b in ipairs(ui.homeActionButtons or {}) do
        if b:IsVisible() and b._msuf2Label:GetText() == "Reset all groups" then
            Check(not found and b:IsEnabled() and b.part.key == "Whole group", "duplicate, disabled or misplaced group reset")
            found = b
        end
    end
    Check(found, ui.scope .. " offers no Reset all groups")
    return found
end
local button = HomeReset()
-- The tooltip still says what the page reset covers.
local shown, tooltip = {}, env.GameTooltip
function tooltip:SetOwner() end
function tooltip:SetText(text) shown[#shown + 1] = text end
function tooltip:AddLine(text) shown[#shown + 1] = text end
function tooltip:Show() end
World.FireScript(button, "OnEnter")
Check(shown[2] == "Resets every group (Party, Raid, Mythic Raid, Priority) after you confirm and keeps your Priority pins.",
    "the Reset page tooltip does not say what the group reset covers: " .. table.concat(shown, " | "))
-- The header resets one group, so this action names all of them. Other pages keep "Reset page".
Check(button._msuf2Label:GetText() == "Reset all groups" and shown[1] == "Reset all groups",
    "the group editor's reset does not say Reset all groups: " .. tostring(button._msuf2Label:GetText()))
-- The reset belongs to the whole of Group Frames: another scope's tab and a part of the priority frames keep the button.
Check(ui:SetScope("priority") and HomeReset(), "the Priority frames lost the Reset page")
do
    local binding = ui.priorityTools.binding
    env.GetConvertedKeyOrButton = function(key) return key end
    env.IsKeyPressIgnoredForBinding = function() return false end
    env.CreateKeyChordStringUsingMetaKeyState = function(key) return key end
    for _, key in ipairs({ "ESCAPE", "F8" }) do
        World.FireScript(binding, "OnClick", "LeftButton")
        Check(binding:GetScript("OnKeyDown"), "the binding capture did not start")
        World.FireScript(binding, "OnKeyDown", key)
        Check(binding.propagateKeyboardInput == false, "captured key propagated: " .. key)
        Check(not binding:GetScript("OnKeyDown"), "idle binding capture swallowed a key")
    end
end
Check(ui:SetScope("raid"), "the Raid scope did not open")
button = HomeReset()
Check(not ui.resetPart or not ui.resetPart:IsShown(), "a part that holds no changed value offers a per-part reset")
local prompt
M.ShowPrompt = function(name, notice) prompt = { name = name, notice = notice } return true end
World.FireScript(button, "OnClick", "LeftButton")
Check(prompt and prompt.name == "MSUF2_PAGE_RESET_CONFIRM" and prompt.notice.onAccept, "Reset page asked for no confirmation")
local text = prompt.notice.text
Check(text == M.BuildPageResetWarning("gf_editor"), "the confirmation is not the page reset warning")
Check(text:find("Reset Group Frames to defaults?", 1, true), "the confirmation names another page")
Check(text:find("Party, Raid, Mythic Raid, and Priority Frame layout, bars, auras, indicators, scope overrides and positions; "
    .. "character-specific Priority pins are retained", 1, true), "the confirmation lost the 7.0 summary")
CheckAll(AllEdited, "showing the confirmation wrote settings")
-- Combat refuses the confirmation and the reset itself.
mw.world.widgets:SetCombat(true)
prompt = nil
Check(M.ShowPageResetConfirm("gf_editor") == false and prompt == nil, "combat showed the confirmation")
Check(M.ResetPageToDefaults("gf_editor") == false, "combat allowed the reset")
CheckAll(AllEdited, "combat allowed the reset")
mw.world.widgets:SetCombat(false)
Check(prompt == nil, "combat left a confirmation behind")
World.FireScript(button, "OnClick", "LeftButton")
Check(prompt and prompt.notice.onAccept, "Reset page did not ask again after combat")
prompt.notice.onAccept()
Settle()
CheckAll(AllDefault, "the reset left a group setting changed")
Check(#pins == 2 and pins[1].name == "Alpha-Realm" and pins[2].guid == "Player-2" and global.char[char].priorityFrames.pins == pins,
    "the reset touched the character's Priority pins")
Check(global.char.OtherCharacter.priorityFrames.pins[1].name == "Separate-Realm", "the reset touched another character's pins")
Check(M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI.body:IsVisible() and HomeReset(), "the reset left the group editor")
Check(M.Undo(), "the reset has no undo step")
Settle()
CheckAll(AllEdited, "one Undo did not bring back every group")
Check(M.Redo(), "the reset could not be redone")
Settle()
CheckAll(AllDefault, "Redo did not repeat the reset")
Check(#pins == 2 and pins[1].name == "Alpha-Realm", "Undo and Redo touched the pins")
Check(not M.PageHasReset("uf_editor"), "the unit editor page offers a whole-frame reset")

-- 2. Search: the old "Add custom group spell indicator" hit opens the Spell Icons workspace and flashes the "+" tile.
local api = M.Search._CoreAPI
local flashed
local flash = M.Theme.PlayNeonFlash
M.Theme.PlayNeonFlash = function(widget, kind)
    flashed = widget
    return flash(widget, kind)
end
local function Find(query, controlId)
    api.RunSearchInputQuery(query, false)
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    for _, record in ipairs(api.SearchPages(query)) do
        if record.exactTarget and record.exactTarget.controlId == controlId then return record end
    end
end
local ADD = "menu2.gf_auras.group.spell.custom.add"
local record = Find("Add custom group spell indicator", ADD)
Check(record, "search lost the Add custom group spell indicator hit")
for _, scope in ipairs(scopes) do
    core.GF.GetConf(scope).enabled = true
    ui = M.GroupEditor.Open(scope, "Whole group")
    Fit(ui)
    M.AuraLists.Hide(ui)
    flashed = nil
    local selected, anchored, exact = api.OpenSearchTarget(record.key, "Add custom group spell indicator", record.label, nil, record.route,
        record.exactTarget)
    Settle()
    ui = M.cache.gf_editor.editorUI
    Check(selected and anchored and exact, "the add hit did not open for " .. scope)
    Check(M.activeKey == "gf_editor" and ui.scope == scope and ui.inspectedKey == "Spell indicators",
        "the add hit opened another scope or part: " .. scope)
    Check(ui.inspector:IsVisible() and not (ui.auraListTool and ui.auraListTool.frame:IsVisible()),
        "the add hit did not land in the Spell indicators part for " .. scope)
    Check(flashed and flashed._isAddTile and flashed:IsVisible() and flashed.addText:IsShown(), "the + tile was not flashed for " .. scope)
end
M.Theme.PlayNeonFlash = flash
Check(mw:Select("frame_defaults") ~= false and M.frame.status.resetPageButton._msuf2Label:GetText() == "Reset page",
    "Frame Defaults kept the group editor's Reset all groups")
-- From another page, with no editor open: the hit opens the editor on the selected group.
Check(mw:Select("opt_misc") ~= false, "QoL page did not open")
Settle()
Check(api.OpenSearchTarget(record.key, "Add custom group spell indicator", record.label, nil, record.route, record.exactTarget),
    "the add hit failed from another page")
Settle()
Check(M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI.inspectedKey == "Spell indicators",
    "the add hit from another page did not open the Spell indicators part")

-- 3. Target Highlight's outline note is a warning; the unit editor's castbar note and the group's own plain note are not.
local T = M.Theme
local warning = T.colors.warning
local function Painted(note, color)
    local c = note.msufTextColor
    return c and c[1] == color[1] and c[2] == color[2] and c[3] == color[3]
end
local party = core.GF.GetConf("party")
party.enabled, party.targetIndicator, party.borderEnabled, party.hlOverride = true, true, true, true
party.barOutlineThickness, party.barOutlineColorA, party.barOutlineLayer = 2, 1, 3
core.GF.InvalidateCompiledSpecs("party")
ui = M.GroupEditor.Open("party", "Target Highlight")
Fit(ui)
local note = ui.actionsNote
Check(note and note:IsShown() and note:GetText():find("The frame outline can cover the target highlight", 1, true),
    "the Target Highlight note did not show")
Check(Painted(note, warning), "the Target Highlight outline note is not drawn in the warning colour")
-- The note label is pooled: a plain note on the next part must not keep the warning colour.
ui:SetScope("pets")
Check(toolbar:IsVisible() and toolbar:IsEnabled() and toolbar._msuf2Label:GetText() == "Reset all groups", "Pets lost the toolbar reset")
core.GF.GetConf("party").enabled = false
ui:SelectPart("party")
Fit(ui)
-- Pets keep the parts list and its pooled note; the group homes show their notes in the home's action strip.
local plain = ui.actionsNote
Check(plain and plain:IsShown() and plain:GetText() == M.Tr("Enable the group to use these frames."),
    "the disabled group did not show its plain note")
Check(not Painted(plain, warning), "the plain group note kept the warning colour")
party.enabled = true
ui:SetScope("party")
Check(not toolbar:IsShown(), "the Pets toolbar reset stayed on Party")
ui:SelectPart("Target Highlight")
Fit(ui)
Check(Painted(ui.actionsNote, warning), "the warning colour did not come back with the outline note")
db.general.castbarTargetBackend = "HIDE"
local unitUI = M.EditorPilot.Open("target", "Castbar")
Fit(unitUI)
-- A home shows its parts' notes at the top of its action strip; the parts list keeps them under the title.
local strip
for key, widget in pairs(unitUI.homes and unitUI.currentRows.widgets or {}) do
    if type(key) == "string" and key:find("^actions:") and widget:IsShown() then strip = widget end
end
local castbarNote = strip and strip.note or not unitUI.homes and unitUI.actionsNote
Check(castbarNote and castbarNote:IsShown() and castbarNote:GetText():find("castbar is off", 1, true), "the castbar note did not show")
Check(not Painted(castbarNote, warning), "the castbar note is drawn in the warning colour")
Check(castbarNote ~= note, "the unit and group editors share a note label")

-- 4. A status text part keeps its hook's action table across paints. Its "is off" note goes with the switch coming back on.
party.enabled = true
ui = M.GroupEditor.Open("party", "Whole group")
Fit(ui)
local textPart
for _, candidate in pairs(ui.partByKey) do
    local status = candidate.presence and candidate.presence.status
    if status and M.GroupPreviewModel.StatusSpecIsText(status) then textPart = candidate break end
end
Check(textPart, "no status text part to check its off note")
ui:SelectPart(textPart.key)
Fit(ui)
Check(ui.mod.adapter.SetPresence(textPart, "party", false), "the status text switch did not turn off")
ui:RefreshSelection()
Check(ui.actionsNote and ui.actionsNote:IsShown() and ui.actionsNote:GetText():find("is off.", 1, true), "the off status text did not say so")
Check(ui.mod.adapter.SetPresence(textPart, "party", true), "the status text switch did not turn on")
ui:RefreshSelection()
Check(not (ui.actionsNote and ui.actionsNote:IsShown()), "the status text kept its off note after it was switched on")
-- 5. A search with no match typed in Pets does not follow into Party's local search.
ui = M.GroupEditor.Open("pets")
Fit(ui)
ui.search:SetText("zzzz no such part")
World.FireScript(ui.search, "OnTextChanged")
Settle()
Check(#ui.listEntries == 0, "the Pets search for nothing still lists parts")
Check(ui:SetScope("party") or ui.scope == "party", "no Party scope")
Fit(ui)
Check(ui.search:IsShown() and (ui.query or "") == "" and ui.search:GetText() == "" and #ui.listEntries > 0,
    "Party search missing or filtered by the Pets query")
print("menu_group_editor_parity_smoke: " .. flavor .. " passed (" .. checks .. " checks)")
