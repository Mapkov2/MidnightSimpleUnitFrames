-- menu_7_parity_restored_smoke.lua <repoRoot> <flavor>
-- The 7.0 controls that menu_7_parity_smoke.lua found missing in the 8.0 editor and that 8.0 restored. Each one is listed on its tab,
-- is painted, writes the saved key it wrote in 7.0 or runs its action, and leads where the 7.0 button led:
-- 1. Target of Target text inline (Target tab, Text settings): the switch, the color, the separator and the custom separator, saved
--    on the Target of Target record; they wait for the Target frame and the switch, as on the 7.0 Target page.
-- 2. Enable Focus (Focus Target tab): listed while Focus Target or Focus is off; turns the Focus parent on first, then Focus Target.
-- 3. Open Icon Skins (All frames: Buffs, Debuffs, Defensive Buffs, Dots on target, External Defensives, Auras) opens the Icon Skins
--    page; Group Frames (All frames: Auras) opens the group editor's Auras part.
-- 4. Global Aura Appearance (every part of the unit and group aura workspaces: Buffs, Debuffs, Custom containers 1-3, Defensive Buffs
--    or Dots on target, Externals) opens that container's shared appearance on All frames.
-- 5. Search: the records of the shipped static index for these controls and for the inline text rows, as the index carries them (page,
--    saved key and view of the 7.0 control), open the editor on their scope and on a part that lists the control.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { open = false, keepFlush = true, clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = World.InstallNativeUnitInputs })
local M = mw.M
local GLOBAL = "all frames"
assert(mw:OpenNativePage("home") ~= false)
mw:RunTimers()
local db = mw.env.MSUF_DB

-- The editor open on a tab (a unit's, "all frames" or a group's "gf_<group>"), tall enough that every row of a part is painted at once.
local function Editor(scope)
    assert(M.Open("home") and mw.env.MSUF_DB == db, "the profile table changed under the test")
    mw:RunTimers()
    local group = scope:match("^gf_(.+)$")
    local ui = assert(group and M.GroupEditor.Open(group) or not group and M.EditorPilot.Open(scope), "no editor on " .. scope)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 6000)
    ui:Layout()
    mw:RunTimers()
    return ui
end
-- The painted row of a control in a part: its setting and widget.
local function Row(ui, part, control)
    assert(ui:SelectPart(part, true, nil, "all"), "no part " .. part .. " on " .. ui.scope)
    ui:RefreshSelection()
    World.OpenSections(ui)
    mw:RunTimers()
    for _, entry in ipairs(ui.entries) do
        local setting = entry.setting
        if setting and setting.control == control then
            return setting, assert(ui.unitEditorWidgets[setting.key], control .. " is listed on " .. ui.scope .. " but not painted")
        end
    end
    error(control .. " is not a row of " .. part .. " on " .. ui.scope)
end
local function Click(widget)
    World.FireScript(widget, "OnClick", "LeftButton")
    mw:RunTimers()
end
-- The catalog files the rows of a tab's own 7.0 page under the unit whose key they write, and lists them on the tab of their page too
-- (tools/editor_catalog.py add_page_rows): the tab holds the same rows (control, saved key, kind, section, label, group, part and
-- factory value) as the donor tab, and the editor lists them. The rows of `scope`'s page in a tab's catalog scope, by control.
local function PageRows(tab, scope, foreign)
    local rows = {}
    for _, source in ipairs(M.EditorCatalog.Scope("Unit frames", tab)) do
        for _, group in ipairs(source.groups) do
            for _, row in ipairs(group.rows) do
                if row.page == "uf_" .. scope and row.key:find(foreign) then rows[row.control] = { row = row, group = group.id, part = source.id } end
            end
        end
    end
    return rows
end
-- Returns how many rows there are; a row on one side only fails. `labels` names the label the editor gives a row where it differs.
local function MatchesCatalog(ui, scope, donor, foreign, labels)
    local wanted, own, listed, count = PageRows(donor, scope, foreign), PageRows(scope, scope, foreign), {}, 0
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.savedKey:find(foreign) then listed[setting.control] = setting end
        end
    end
    for control, want in pairs(wanted) do
        local row, held = want.row, assert(own[control], control .. " is filed under " .. donor .. " but not listed on the " .. scope .. " tab's catalog")
        assert(held.row.key == row.key and held.row.kind == row.kind and held.row.section == row.section and held.row.label == row.label
            and held.group == want.group and held.part == want.part and held.row.factoryValue == row.factoryValue,
            control .. " is listed on " .. scope .. " differently from the " .. donor .. " tab")
        local setting = assert(listed[control], control .. " is in the catalog of " .. scope .. " but the editor does not list it")
        assert(setting.savedKey == row.key and setting.kind == row.kind and setting.section == row.section and setting.group == want.group
            and setting.label == (labels and labels[control] or M.UnitEditorRows.SwitchLabel(row)) and setting.scalarReset == row.scalarReset
            and setting.factoryValue == row.factoryValue, control .. " is listed by the editor of " .. scope .. " differently from the catalog")
        count = count + 1
    end
    for control in pairs(listed) do assert(wanted[control], control .. " is listed on " .. scope .. " but the catalog files no such row") end
    return count
end

-- 1. Target of Target text inline, on the Target tab.
do
    local INLINE = { show_target_of_target = "showToTInTargetName", color = "totInlineColorMode", separator = "totInlineSeparator",
        custom_separator = "totInlineCustomSeparator" }
    local VALUE = { showToTInTargetName = true, totInlineColorMode = "TARGET_NAME", totInlineSeparator = "__CUSTOM__",
        totInlineCustomSeparator = "#" }
    db.target, db.targettarget = db.target or {}, db.targettarget or {}
    db.target.enabled, db.targettarget.enabled, db.targettarget.showToTInTargetName = true, true, false
    db.targettarget.totInlineSeparator = "|"
    local ui = Editor("target")
    assert(MatchesCatalog(ui, "target", "targettarget", "^targettarget%.") == 4, "the Target tab does not list the four inline text rows")
    local rows = {}
    for name, field in pairs(INLINE) do
        local setting, widget = Row(ui, "Text settings", "menu2.uf_target.unit.inline_text." .. name)
        local action = assert(widget._msuf2CommandAction, name .. " has no command")
        assert(action.settingKey == "targettarget." .. field, name .. " writes " .. tostring(action.settingKey))
        rows[name] = { setting = setting, action = action }
    end
    local function Live(name)
        local row = rows[name]
        Row(ui, "Text settings", row.setting.control)
        return ui.unitEditorWidgets[row.setting.key]._msuf2AppliedEnabled ~= false
    end
    -- The color and the separator wait for the switch, the custom text also for the Custom separator choice.
    assert(Live("show_target_of_target") and not Live("color") and not Live("separator") and not Live("custom_separator"),
        "the inline rows are not gated by the switch")
    rows.show_target_of_target.action.set(true)
    assert(db.targettarget.showToTInTargetName == VALUE.showToTInTargetName, "the switch did not save showToTInTargetName")
    assert(Live("color") and Live("separator") and not Live("custom_separator"), "the switch does not free the color and separator")
    rows.color.action.set(VALUE.totInlineColorMode)
    assert(db.targettarget.totInlineColorMode == VALUE.totInlineColorMode, "the color did not save totInlineColorMode")
    rows.separator.action.set(VALUE.totInlineSeparator)
    assert(db.targettarget.totInlineSeparator == VALUE.totInlineSeparator, "the separator did not save totInlineSeparator")
    assert(Live("custom_separator"), "the Custom separator choice does not free the custom text")
    rows.custom_separator.action.set(VALUE.totInlineCustomSeparator)
    assert(db.targettarget.totInlineCustomSeparator == VALUE.totInlineCustomSeparator, "the custom text did not save totInlineCustomSeparator")
    -- The rows set what the Target frame shows: with the Target frame off every one is greyed, with Target of Target off none is.
    db.targettarget.enabled = false
    assert(Live("show_target_of_target") and Live("color") and Live("custom_separator"), "Target of Target off greys an inline row")
    db.target.enabled = false
    for name in pairs(INLINE) do
        assert(not Live(name), name .. " stays live with the Target frame off")
    end
end

-- 2. Enable Focus on the Focus Target tab (Classic Era has no Focus): listed while Focus Target or Focus is off, not while both are on.
if client ~= "Vanilla" then
    local ENABLE = "menu2.uf_focustarget.unit.basics.enable_now"
    db.focus, db.focustarget = db.focus or {}, db.focustarget or {}
    db.focus.enabled, db.focustarget.enabled = false, false
    local ui = Editor("focustarget")
    assert(MatchesCatalog(ui, "focustarget", "focus", "^focus%.", { [ENABLE] = "Enable Focus" }) == 1,
        "the Focus Target tab does not list the Enable button")
    local setting, button = Row(ui, ui.mod.spec.global, ENABLE)
    assert(button:IsShown() and setting.label == "Enable Focus" and button._msuf2Label:GetText() == "Enable Focus",
        "the Enable Focus button of Focus Target is not shown")
    Click(button)
    assert(db.focus.enabled == true and db.focustarget.enabled == true, "Enable did not turn Focus and Focus Target on")
    assert(mw.M.Undo(), "Enable Focus did not create an undo step")
    assert(db.focus.enabled == false and db.focustarget.enabled == false,
        "one Undo did not restore both Focus and Focus Target")
    mw:RunTimers()
    assert(mw.core.UF.Config.GetSpec("focus").enabled == false, "Undo of Enable Focus did not reach the Focus frame")
    local function Listed(focus, focusTarget)
        db.focus.enabled, db.focustarget.enabled = focus, focusTarget
        local tab = Editor("focustarget")
        assert(tab:SelectPart(tab.mod.spec.global, true, nil, "all"))
        tab:RefreshSelection()
        World.OpenSections(tab)
        mw:RunTimers()
        for _, entry in ipairs(tab.entries) do
            if entry.setting and entry.setting.control == ENABLE then return true end
        end
        return false
    end
    assert(not Listed(true, true), "the Enable Focus button is listed while Focus and Focus Target are on")
    assert(Listed(true, false) and Listed(false, true) and Listed(false, false), "the Enable Focus button is not listed while one is off")
end

-- 3. The Icon Skins button of the shared aura pages, on All frames: Icon Skins on every appearance part. The Group Frames button is
-- gone (PLAN-B.md:76: it wrote nothing, Group Frames are in the frame list); its page key still opens the group editor's Auras.
local function Leads(scope, part, control, label, goes)
    local ui = Editor(scope)
    local setting, button = Row(ui, part, control)
    assert(setting.label == label and setting.kind == "button", control .. " on " .. scope .. " is not the " .. label .. " button")
    Click(button)
    assert(goes(), ("%s on %s / %s leads to %s"):format(label, scope, part, tostring(M.activeKey)))
end
-- The part names of a tab.
local function PartNames(scope)
    local names = {}
    for _, part in ipairs(Editor(scope).parts) do names[part.key] = part end
    return names
end
local SKINS = ".auras.style.appearance.icon-skin.open"
local skinParts = {}
for key, part in pairs(PartNames(GLOBAL)) do
    if part.appearanceKind or key == "Auras" then skinParts[#skinParts + 1] = key end
end
assert(#skinParts == 1 and skinParts[1] == "Auras", "All frames consolidates appearance into Auras, got " .. #skinParts)
Leads(GLOBAL, "Auras", "menu2.auras3_styling" .. SKINS, "Open Icon Skins", function() return M.activeKey == "icon_skins" end)
for _, part in ipairs(Editor(GLOBAL).parts) do
    for _, setting in ipairs(part.settings) do
        assert(setting.control ~= "menu2.auras3_custom.auras.moved-page.open.gf-auras", "All frames still lists the Group Frames button")
    end
end
assert(M.EditorPilot.Navigate("gf_auras"))
mw:RunTimers()
assert(M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI.inspectedKey == "Auras", "gf_auras no longer opens the group Auras")

-- 4. Global Aura Appearance, on every part of a tab with an aura workspace: opens the single global Auras part on Frame Defaults.
local WORKSPACE = { Buffs = { "Auras", "buff" }, Debuffs = { "Auras", "debuff" }, Externals = { "Auras", "buff" },
    ["Defensive Buffs"] = { "Auras" }, ["Dots on target"] = { "Auras" } }
local CUSTOM = { { "Custom container 1", "buff" }, { "Custom container 2", "debuff" }, { "Custom container 3", "buff" } }
local function Opened(part)
    return function()
        local ui = M.cache.frame_defaults and M.cache.frame_defaults.editorUI
        return M.activeKey == "frame_defaults" and ui.scope == GLOBAL and ui.inspectedKey == part
    end
end
local covered = {}
local function Appearance(scope, control)
    local names = PartNames(scope)
    for key, target in pairs(WORKSPACE) do
        if names[key] then
            covered[key] = true
            if target[2] then M.SetMenuStateValue("auraStyleGFLane", target[2] == "buff" and "debuff" or "buff") end
            Leads(scope, key, control, "Global Aura Appearance", Opened(target[1]))
            assert(not target[2] or M.auraStyleGFLane == target[2], key .. " on " .. scope .. " did not make its lane current")
        end
    end
    for _, custom in ipairs(CUSTOM) do
        if names[custom[1]] then
            covered[custom[1]] = true
            M.SetMenuStateValue("auraStyleGFLane", custom[2])
            Leads(scope, custom[1], control, "Global Aura Appearance", Opened("Auras"))
        end
    end
end
local seen = 0
for _, unit in ipairs({ "player", "target", "focus", "pet", "boss", "arena" }) do
    if M.editorSources["uf_" .. unit] and M.SupportsFrameScope(unit) and M.AuraLists.Supports(unit, "Buffs") then
        Appearance(unit, "menu2.uf_" .. unit .. ".auras.unit-workspace.open-aura-style")
        seen = seen + 1
    end
end
for _, group in ipairs({ "party", "raid", "mythicraid" }) do
    local ui = M.GroupEditor.Open(group)
    if ui and ui.scope == group then
        Appearance("gf_" .. group, "menu2.gf_auras.auras.group-workspace.open-aura-style")
        seen = seen + 1
    end
end
assert(seen >= 4, "too few tabs with an aura workspace: " .. seen)
for _, key in ipairs({ "Buffs", "Debuffs", "Externals", "Defensive Buffs", "Dots on target", "Custom container 1", "Custom container 2",
    "Custom container 3" }) do
    assert(covered[key], "no tab with a " .. key .. " part was tested")
end

-- 5. The search records of the shipped static index. The index holds none for Open Icon Skins and Group Frames today: a rebuilt index
-- that has them is searched here too.
local SEARCHED = { link = "%.open%-aura%-style$", skins = "icon%-skin%.open$", groups = "moved%-page%.open%.gf%-auras$",
    inline = "^menu2%.uf_target%.unit%.inline_text%.", enable = "^menu2%.uf_focustarget%.unit%.basics%.enable_now$" }
local function IndexTargets()
    local index, guard, targets = M.Search.StaticIndex, 0, {}
    while not index.Advance(1e12) do
        guard = guard + 1
        assert(guard < 100000, "the static index did not finish")
    end
    for _, record in ipairs(index.GetRecords()) do
        local target = record.exactTarget
        for family, pattern in pairs(SEARCHED) do
            if target and (target.controlId or ""):find(pattern) then
                targets[family] = targets[family] or {}
                targets[family][#targets[family] + 1] = target
            end
        end
    end
    return targets
end
-- A cold editor has no width until its first layout, which paints the row the search selected: that answer counts as found. A laid out
-- editor opens a link row's tool, which leads where the button leads (All frames).
local function Finds(target, family)
    assert(M.Open("home"))
    mw:RunTimers()
    local ok, why = M.EditorPilot.RevealResult(target.pageKey, target)
    mw:RunTimers()
    local ui = (M.activeKey == "uf_editor" or M.activeKey == "gf_editor" or M.activeKey == "frame_defaults") and M.cache[M.activeKey].editorUI
    local what = ("the search record of %s (page %s, key %s)"):format(target.controlId, target.pageKey, tostring(target.settingKey))
    assert(ok == true or why == "layout", what .. " finds nothing: " .. tostring(why))
    if family == "skins" and M.activeKey == "icon_skins" then return end
    if family == "groups" and M.activeKey == "gf_editor" and ui and ui.inspectedKey == "Auras" then return end
    local scope = target.pageKey:match("^uf_(%a+)$") or (target.prepareValue or ""):match("^(%a+)_")
    assert(ui and (ui.scope == scope or family == "link" and ui.scope == GLOBAL), what .. " opened the editor on " .. tostring(ui and ui.scope))
    local lists = false
    for _, row in ipairs(ui.partByKey[ui.inspectedKey] and ui.partByKey[ui.inspectedKey].settings or {}) do
        lists = lists or row.control == target.controlId
    end
    assert(lists or family == "link" and ui.scope == GLOBAL, what .. " opened a part that does not list the control: " .. tostring(ui.inspectedKey))
end
db.focus, db.focustarget = db.focus or {}, db.focustarget or {}
db.focus.enabled, db.focustarget.enabled = false, false
db.target.enabled, db.targettarget.enabled = true, true
local found = {}
for family, targets in pairs(IndexTargets()) do
    for _, target in ipairs(targets) do
        if M.SupportsSearchTarget(target.pageKey, target.settingKey, target.prepareKind, target.prepareValue) then
            found[family] = (found[family] or 0) + 1
            Finds(target, family)
        end
    end
end
assert(found.link and found.inline, "the static index holds no searchable record of the aura workspace link or the inline text rows")
assert(client == "Vanilla" or found.enable, "the static index holds no searchable record of the Enable Focus button")
print("PASS restored 7.0 rows (Target inline text, Focus Target Enable, Icon Skins, Group Frames, Global Aura Appearance, search): " .. client)
