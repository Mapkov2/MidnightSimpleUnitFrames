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

-- The menu check must recognize editor sources without hiding missing registrations.
do
    local env = mw.env
    local function MenuCheck()
        local lines, previous = {}, env.print
        env.print = function(line) lines[#lines + 1] = line end
        env.SlashCmdList.MSUFMENUCHECK("")
        env.print = previous
        return table.concat(lines, "\n")
    end
    M.navButtons.gf_layout:Click()
    mw:RunTimers()
    assert(M.activeKey == "looks_groups", "Group Frames navigation failed")
    local report = MenuCheck()
    assert(not report:find("nav item 'gf_layout'", 1, true), "menu check rejected Group Frames")
    assert(not report:find("nav item 'uf_player'", 1, true), "menu check rejected Unit Frames")
    assert(not report:find("alias 'target'", 1, true), "menu check rejected the target alias")
    assert(not report:find("icon grid entry 'uf_target'", 1, true), "menu check rejected the target icon")
    assert(M.activeKey == "looks_groups", "menu check changed pages")
    env.SlashCmdList.MSUF2OPTIONS("target")
    mw:RunTimers()
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.scope == "target")

    local sources = M.editorSources
    local group, target = assert(sources.gf_layout), assert(sources.uf_target)
    sources.gf_layout, sources.uf_target = nil, nil
    local missing = MenuCheck()
    sources.gf_layout, sources.uf_target = group, target
    assert(missing:find("nav item 'gf_layout'", 1, true))
    assert(missing:find("alias 'target' points to unknown page 'uf_target'", 1, true))
    assert(missing:find("icon grid entry 'uf_target'", 1, true))
    assert(not missing:find("nav item 'home'", 1, true))
end
-- Priority uses the preview column for the hotkey and pins. Party needs the interactive preview hint back.
do
    local ui = Editor("gf_priority")
    ui.mod.adapter.OnShow(ui)
    mw:RunTimers()
    local function Priority()
        assert(ui.scope == "priority" and ui.inspectedKey == "Whole group" and ui.priorityTools.binding:IsVisible())
        -- The shared fixture reports a FontString's own shown flag even while its parent is hidden.
        local chip = ui.homesHintChip
        assert(not chip or not chip:IsShown(), "preview hint over Priority hotkey")
        assert(not ui.homesHint or chip and ui.homesHint:GetParent() == chip, "Priority hint detached from its chip")
    end
    local function Party()
        assert(ui:SetScope("party"))
        mw:RunTimers()
        assert(ui.groupBox:IsVisible() and not ui.priorityTools:IsVisible(), "Party preview missing")
        local chip = assert(ui.homesHintChip, "Party preview hint missing")
        assert(chip:IsShown() and ui.homesHint:GetParent() == chip and ui.homesHint:IsShown(), "Party preview hint hidden")
    end
    Priority()
    Party()
    assert(ui:SetScope("priority"))
    mw:RunTimers()
    ui:RefreshSelection()
    mw:RunTimers()
    Priority()
    Party()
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
-- A global border or shadow still applies when only one aura kind has no skin.
do
    local skins, model = M.IconSkinsPage, M.AurasParts.Model
    local function Guidance(reason)
        assert(reason and reason:find("Glossy Shadow", 1, true) and reason:find("Where it is used", 1, true)
            and reason:find("No skin keeps", 1, true) and not reason:find("Set Icon Skin to No skin", 1, true), reason)
    end
    local function Inspect(unskinned, switches, mode)
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            if mode == "explicit" then assert(skins.ProductSkin(kind) == (kind == unskinned and "CUSTOM" or "SHADOW1"), kind) end
            assert(skins.SkinDraws(kind) == (kind ~= unskinned), kind)
        end
        local ui = Editor(GLOBAL)
        Row(ui, "Auras", "menu2.auras3_styling" .. SKINS)
        local count = 0
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            if s and s.globalAuraStyle and s.control:find(".appearance.icon-style.", 1, true) then
                local widget = assert(ui.unitEditorWidgets[s.key])
                local enabled = unskinned ~= nil and (s.kind == "toggle" or switches)
                assert(widget:IsVisible() and widget:IsEnabled() == enabled, s.label .. " with unskinned " .. tostring(unskinned))
                local reason = widget._msuf2DisabledReason
                if type(reason) == "function" then reason = reason() end
                if not unskinned then Guidance(reason)
                elseif enabled then assert(not reason, s.label)
                else assert(reason and not reason:find("Glossy Shadow", 1, true), s.label) end
                count = count + 1
            end
        end
        assert(count == 7)
    end
    local function Check(unskinned, switches, mode)
        skins.SelectDefault("SHADOW1")
        if mode == "explicit" then
            skins.SelectDefault("CUSTOM")
            for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do skins.SelectProduct(kind, "SHADOW1") end
            assert(skins.DefaultSkin() == "CUSTOM")
        elseif mode == "shape" then
            model.WriteSharedAppearanceIconShape(unskinned, "CIRCLE")
            assert(skins.EffectiveSkin(unskinned) == "SHADOW1")
        elseif unskinned then
            skins.SelectProduct(unskinned, "CUSTOM")
            if unskinned == "buff" then skins.SelectProduct("externals", "DEFAULT") end
        end
        model.WriteAllSharedAppearanceBool("styleBorderEnabled", switches)
        model.WriteAllSharedAppearanceBool("styleShadowEnabled", switches)
        mw:RunTimers()
        Inspect(unskinned, switches, mode)
    end
    Check("debuff", true)
    Check("debuff", false)
    Check("buff", true)
    Check(nil, true)
    Check("debuff", true, "shape")
    Check(nil, true, "explicit")
    skins.SelectDefault("CUSTOM")
    mw:RunTimers()
    Inspect(nil, true, "explicit")
    assert(mw:OpenNativePage("icon_skins") ~= false)
    mw:RunTimers()
    local look = M.cache.icon_skins.skinsUI
    look.Show("look")
    mw:RunTimers()
    local reason = look.custom.fields[2].widget._msuf2DisabledReason
    Guidance(type(reason) == "function" and reason() or reason)
    skins.SelectProduct("debuff", "CUSTOM")
    mw:RunTimers()
    Inspect("debuff", true, "explicit")
    skins.SelectDefault("SHADOW1")
    skins.SelectDefault("CUSTOM")
    model.WriteAllSharedAppearanceBool("styleBorderEnabled", false)
    model.WriteAllSharedAppearanceBool("styleShadowEnabled", false)
    mw:RunTimers()
end
for _, part in ipairs(Editor(GLOBAL).parts) do
    for _, setting in ipairs(part.settings) do
        assert(setting.control ~= "menu2.auras3_custom.auras.moved-page.open.gf-auras", "All frames still lists the Group Frames button")
    end
end
-- Explicit group shortcuts switch tabs. The generic layout keeps the selected group.
do
    local function CheckGroup(scope, command)
        mw:RunTimers()
        mw:RunTimers()
        local ui = assert(M.activeKey == "gf_editor" and M.cache.gf_editor.editorUI, command)
        assert(ui.scope == scope and M.GroupEditor.CurrentScope() == scope, command .. " expected " .. scope .. ", got " .. tostring(ui.scope))
        assert(ui.groupBox:IsVisible() and M.EditorPreview.Attached(ui.groupBox, scope), command .. " preview")
    end
    assert(M.Open("party"))
    CheckGroup("party", "M.Open(party)")
    for _, key in ipairs({ "MSUF2OPTIONS", "MSUFOPTIONS" }) do
        local slash = assert(mw.env.SlashCmdList[key])
        slash("raid")
        CheckGroup("raid", key .. " raid")
        slash("group")
        CheckGroup("raid", key .. " group")
        slash("party")
        CheckGroup("party", key .. " party")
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
-- Spell tiles accept list drops only inside the grid. The preview is a separate destination.
do
    local gf, env = mw.core.GF, mw.env
    local party, spells = gf.GetConf("party"), gf.SpellIndicators
    local cfg, spec = party.spellIndicators
    for key, list in pairs(spells.TrackableAuras) do
        if spells.SpecInfo[key] and #list >= 2 and (not spec or key < spec) then spec = key end
    end
    party.enabled, cfg.enabled, cfg.spec = true, true, assert(spec)
    local _, grid = Row(Editor("gf_party"), "Spell indicators", "menu2.gf_auras.group.spell.tile.slot.1")
    local first, second = grid._tiles[1]._auraName, assert(grid._tiles[2]._auraName)
    assert(grid._tiles[1]._specKey == spec and not (cfg.sortOrder and cfg.sortOrder[spec]))
    grid.left, grid.bottom = 750, 460
    for _, box in ipairs(M._gfNativePreviews) do
        if box:IsVisible() and box._mock then box._mock.left, box._mock.bottom = 140, 440 end
    end
    local x, y, held
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function(button) return held and button == "LeftButton" end
    local function Drag(cx, cy)
        local tile, scale = grid._tiles[1], grid:GetEffectiveScale()
        local half = tile:GetWidth() / 2
        x, y, held = (grid:GetLeft() + half) * scale, (grid:GetTop() - half) * scale, true
        World.FireScript(tile, "OnMouseDown", "LeftButton")
        x = x + 20
        World.FireScript(tile, "OnUpdate", 0.016)
        assert(tile._dragged and tile.moving, "spell drag did not start")
        tile:ClearAllPoints()
        tile.left, tile.bottom = cx - half, cy - half
        grid.mouseOver = cx >= grid:GetLeft() and cx <= grid:GetRight() and cy >= grid:GetBottom() and cy <= grid:GetTop()
        x, y, held = cx * scale, cy * scale, false
        World.FireScript(tile, "OnMouseUp", "LeftButton")
        mw:RunTimers()
        assert(not tile.moving and not tile:GetScript("OnUpdate"))
    end
    M.SyncExternalHistoryState()
    local before = M.GetHistoryState()
    Drag(grid:GetRight() + 90, grid:GetBottom() - 90)
    local after = M.GetHistoryState()
    assert(not (cfg.sortOrder and cfg.sortOrder[spec]), "outside drop saved a spell order")
    assert(after.undoCount == before.undoCount and after.redoCount == before.redoCount, "outside drop changed history")
    local point, parent, _, dx, dy = grid._tiles[1]:GetPoint()
    assert(grid._tiles[1]._auraName == first and point == "TOPLEFT" and parent == grid and dx == 0 and dy == 0,
        "cancelled spell did not return to its slot")
    local sx, sy = grid._tiles[1]._grid:SlotPosition(2)
    local half = grid._tiles[1]:GetWidth() / 2
    Drag(grid:GetLeft() + sx + half, grid:GetTop() + sy - half)
    assert(cfg.sortOrder[spec][1] == second and cfg.sortOrder[spec][2] == first and grid._tiles[1]._auraName == second)
    assert(M.GetHistoryState().undoCount == before.undoCount + 1, "list drop should add one undo step")
end
-- Both global pickers show Buffs even when a saved Debuff border differs.
do
    local model = mw.core.MSUF_Auras3.MenuModel
    local function Mixed()
        model.WriteAllSharedAppearanceBool("styleBorderEnabled", true)
        model.WriteAllSharedAppearanceBorderStyle("SOLID")
        model.WriteSharedAppearanceBorderStyle("debuff", "SHADOW")
        mw:RunTimers()
        assert(model.ReadSharedAppearanceBorderStyle("debuff") == "SHADOW")
    end
    local function Unskinned()
        Mixed()
        local skins = M.IconSkinsPage
        -- Selecting No skin alone preserves explicit per-product overrides.
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            if skins.ProductSkin(kind) ~= "DEFAULT" then skins.SelectProduct(kind, "DEFAULT") end
        end
        skins.SelectDefault("CUSTOM")
        mw:RunTimers()
        for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
            assert(not skins.SkinDraws(kind) and model.ReadSharedAppearanceBool(kind, "styleBorderEnabled", false), kind)
        end
    end
    local function Pick(widget, value, page)
        assert(widget:IsVisible(), page .. " border hidden before " .. value)
        assert(widget:IsEnabled(), page .. " border disabled before " .. value)
        World.FireScript(widget, "OnClick", "LeftButton")
        assert(M.Widgets.IsDropdownOpen(widget), page)
        for _, item in ipairs(mw.world.widgets.frames) do
            if item._msuf2Owner == widget and item._msuf2Value == value and item:IsVisible() and item:GetScript("OnClick") then
                assert(item:IsEnabled() and not item._msuf2DropdownDisabled, page)
                Click(item)
                assert(not M.Widgets.IsDropdownOpen(widget), page)
                for _, kind in ipairs(model.ALL_APPEARANCE_KINDS) do
                    assert(model.ReadSharedAppearanceBorderStyle(kind) == value, page .. " failed to apply " .. value .. " to " .. kind)
                end
                return
            end
        end
        error(page .. " has no border style " .. value)
    end
    local function Check(widget, page)
        assert(widget:GetValue() == "SOLID" and model.ReadSharedAppearanceBorderStyle("debuff") == "SHADOW", page)
        Pick(widget, "SOLID", page)
        Pick(widget, "SHADOW", page)
        Pick(widget, "SOLID", page)
    end
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    Unskinned()
    local border, setting = Rows.Show(mw, GLOBAL, "auras3.shared.appearanceIconStyles.buff.styleBorderStyle")
    assert(setting.globalAuraStyle)
    Check(border, "Frame Defaults")
    Unskinned()
    assert(mw:OpenNativePage("icon_skins") ~= false)
    mw:RunTimers()
    local ui = M.cache.icon_skins.skinsUI
    ui.Show("look")
    mw:RunTimers()
    local customBorder
    for _, field in ipairs(ui.custom.fields) do
        local widget = field.widget
        local id = widget._msuf2ControlId or (widget._msuf2CommandAction or {}).controlId
        if id == "menu2.icon_skins.icon_skins.custom-look.border-style" then customBorder = widget end
    end
    Check(assert(customBorder), "Icon Skins")
    -- Re-select the displayed global style while only Debuffs draw a custom border.
    M.IconSkinsPage.SelectDefault("SHADOW1")
    M.IconSkinsPage.SelectProduct("debuff", "CUSTOM")
    Mixed()
    local mixedBorder = Rows.Show(mw, GLOBAL, "auras3.shared.appearanceIconStyles.buff.styleBorderStyle")
    assert(mixedBorder:GetValue() == "SOLID" and M.IconSkinsPage.SkinDraws("buff") and not M.IconSkinsPage.SkinDraws("debuff"))
    local service, requests = M.ApplyService, 0
    local request = service.RequestAuras
    service.RequestAuras = function(scope, reason, ...)
        if scope == "shared" and reason == "AURAS3_ICON_STYLE_BORDER" then requests = requests + 1 end
        return request(scope, reason, ...)
    end
    Pick(mixedBorder, "SOLID", "Frame Defaults mixed skins")
    assert(requests == 1, "the overridden Debuff style needs one apply")
    Pick(mixedBorder, "SOLID", "Frame Defaults unchanged")
    service.RequestAuras = request
    assert(requests == 1, "an unchanged global border was applied twice")
end
-- Party member targets retain their block settings while attached to a member.
do
    local conf = mw.core.GF.GetConf("party")
    conf.enabled, conf.targetsEnabled, conf.targetsAttach, conf.targetsAttachPoint = true, true, false, "RIGHT"
    conf.targetsX, conf.targetsY, conf.targetsWidth, conf.targetsHeight = 13, 73, 145, 53
    local ui = Editor("gf_party")
    assert(ui:SelectPart("Member targets", true))
    ui:RefreshSelection()
    local function Check(attached, width, height)
        World.OpenSections(ui)
        mw:RunTimers()
        local rows = {}
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            local key = s and s.savedKey:match("^gf_party%.targets(.+)$")
            if key then rows[key] = ui.unitEditorWidgets[s.key] end
        end
        local function Gate(key, enabled)
            local widget = assert(rows[key], key)
            assert(widget:IsVisible() and widget:IsEnabled() == enabled, "member target layout gate: " .. key)
            if not enabled then
                local _, label, off = M.Widgets.DisabledReasonText(widget)
                assert(label == "Attach to member frames" and (off == true) == attached, "member target reason: " .. key)
            end
        end
        Gate("AttachPoint", attached)
        Gate("Width", width)
        Gate("Height", height)
        Gate("X", not attached)
        Gate("Y", not attached)
        Gate("Columns", not attached)
        Gate("Spacing", true)
        Gate("Attach", true)
        return rows
    end
    local rows = Check(false, true, true)
    Click(rows.Attach)
    rows = Check(true, true, false)
    for _, side in ipairs({ "TOP", "LEFT", "BOTTOM" }) do
        rows.AttachPoint._msuf2OnValueChanged(side)
        mw:RunTimers()
        assert(conf.targetsAttachPoint == side)
        rows = Check(true, side == "LEFT", side ~= "LEFT")
    end
    Click(rows.Attach)
    Check(false, true, true)
    assert(conf.targetsAttach == false and conf.targetsAttachPoint == "BOTTOM")
    assert(conf.targetsX == 13 and conf.targetsY == 73 and conf.targetsWidth == 145 and conf.targetsHeight == 53)
end
-- Short numbers uses the numeric slots on the whole part, regardless of which slot is selected.
do
    local ui = Editor("player")
    local conf = M.UnitPage.GetConf("player")
    for _, kind in ipairs({ "hp", "power" }) do
        local hp = kind == "hp"
        local part = hp and "HP Text" or "Power Text"
        local show = hp and "showHP" or "showPowerText"
        local short = kind .. "FullValueShort"
        local slots = M.UnitPage.VALUE_TEXT_SLOTS[kind]
        local left, center, right = slots.left.key, slots.center.key, slots.right.key
        local custom = right .. "Custom"
        local saved = {}
        local keys = { show, short, left, center, right, custom }
        for _, key in ipairs(keys) do saved[key] = rawget(conf, key) end
        conf[show], conf[short], conf[center], conf[custom] = true, false, "NONE", "Test 123456"
        local function Check(mode, other, enabled)
            conf[right], conf[left] = mode, other
            local _, toggle = Row(ui, part, "menu2.uf_player.unit.text." .. kind .. ".full_value_short")
            assert(toggle:IsEnabled() == enabled, part .. " Short numbers gate for " .. mode .. " / " .. other)
            if not enabled then Click(assert(toggle._msuf2LabelHit)) end
            assert(conf[short] == false, part .. " lost the saved Short numbers override")
        end
        local label = hp and "HEALTHLABEL" or "POWERLABEL"
        Check(label, "NONE", false)
        if not hp then Check("SHORTLABEL", "NONE", false) end
        Check("CUSTOMTEXT", "NONE", false)
        Check("PERCENT", "NONE", false)
        Check("NONE", "NONE", false)
        Check("CURRENT", "NONE", true)
        Check(label, "CURRENT", true)
        Check(label, "PERCENT", false)
        if hp then Check("PERCENTABSORB", "NONE", true) end
        for _, key in ipairs(keys) do conf[key] = saved[key] end
        ui:RefreshSelection()
    end
end
-- Only effects that draw an edge use thickness. A direct change of effect keeps the saved width.
if client == "Mainline" then
    local gp, party = M.GroupPage, M.GroupPage.Conf("party")
    local enabled, indicators = party.enabled, party.spellIndicators
    party.enabled = true
    party.spellIndicators = { enabled = true, spec = "DisciplinePriest", specs = { DisciplinePriest = {
        PowerWordShield = { enabled = true, frame = { type = "border", thickness = 2 } }
    } } }
    mw.core.GF.InvalidateCompiledSpecs("party")
    gp.SetCurrentSpellAura("party", "PowerWordShield", "DisciplinePriest")
    local ui = Editor("gf_party")
    local function SpellRow(path)
        local _, widget = Row(ui, "Spell indicators", "menu2.gf_auras.group.spell." .. path)
        return widget
    end
    local width = SpellRow("frame.thickness")
    assert(width._msuf2AppliedEnabled ~= false and gp.FrameEffectConfig("party", false).type == "border")
    width._msuf2CommandAction.set(8)
    mw:RunTimers()
    assert(gp.FrameEffectConfig("party", false).thickness == 8, "border thickness write")
    for _, effect in ipairs({ "healthtint", "namecolor", "border", "glow", "pulse", "none" }) do
        SpellRow("selected.frame.type")._msuf2CommandAction.set(effect)
        mw:RunTimers()
        width = SpellRow("frame.thickness")
        local frame = gp.FrameEffectConfig("party", false)
        assert((frame and frame.type or "none") == effect, "wrong selected effect " .. effect)
        if effect == "none" then assert(frame == false) else assert(frame.thickness == 8, "lost thickness on " .. effect) end
        local edge = effect == "border" or effect == "glow" or effect == "pulse"
        assert((width._msuf2AppliedEnabled ~= false) == edge, "wrong thickness gate for " .. effect)
        if not edge then
            local text, label, kind, choices = M.Widgets.DisabledReasonText(width)
            assert(text and label == "Effect" and kind == "value" and choices == "Border / Glow / Pulse",
                "wrong thickness reason for " .. effect)
        end
        assert((SpellRow("frame.priority")._msuf2AppliedEnabled ~= false) == (effect ~= "none"), "priority gate changed")
    end
    party.enabled, party.spellIndicators = enabled, indicators
    mw.core.GF.InvalidateCompiledSpecs("party")
end
-- Growth on a single placed spell controls bar fill, with either suffix of the old four-way choice.
if client == "Mainline" then
    local GF, P = mw.core.GF, M.GroupIndicatorsParts
    local party, spec, name = GF.GetConf("party"), "RestorationDruid", "Rejuvenation"
    local spell = { enabled = true, placed = { type = "icon", anchor = "TOPLEFT", x = 7, y = -5, size = 18, growth = "LEFTUP" } }
    party.enabled = true
    party.spellIndicators = { enabled = true, spec = spec, specs = { [spec] = { [name] = spell } } }
    GF.InvalidateCompiledSpecs("party")
    P.SetCurrentSpellAura("party", name, spec)
    local ui = Editor("gf_party")
    local function SpellRow(path)
        local _, widget = Row(ui, "Spell indicators", "menu2.gf_auras.group.spell." .. path)
        return widget
    end
    for _, shape in ipairs({ "icon", "square", "number", "bar" }) do
        SpellRow("selected.placed.type")._msuf2CommandAction.set(shape)
        mw:RunTimers()
        local bar = shape == "bar"
        assert((SpellRow("placed.growth")._msuf2AppliedEnabled ~= false) == bar, "wrong Growth gate for " .. shape)
        assert((SpellRow("placed.barwidth")._msuf2AppliedEnabled ~= false) == bar)
        assert(SpellRow("placed.size")._msuf2AppliedEnabled ~= false)
        assert(P.PlacedConfig("party", false).growth == "LEFTUP", "shape change rewrote legacy growth")
    end
    local function Fill(saved, reverse)
        local row = SpellRow("placed.growth")
        assert(#row.values == 2 and row:GetValue() == (reverse and "LEFTDOWN" or "RIGHTDOWN"), "wrong bar fill choices")
        assert(P.PlacedConfig("party", false).growth == saved, "wrong saved bar direction")
        local compiled = GF.CompileSpellIndicators(GF.GetConf("party"), "party", 5)
        local root = mw.core.MSUF_Auras3.SpellIndicators.CompileSlots("party1", compiled, compiled.style)
        for _, slot in ipairs(root.slots) do
            if slot.specKey == spec and slot.auraName == name then
                assert(slot.visual == "bar" and slot.durationBarReverseFill == reverse, "wrong compiled bar fill")
                return row
            end
        end
        error("missing Rejuvenation bar")
    end
    Fill("LEFTUP", true)._msuf2OnValueChanged("RIGHTDOWN")
    mw:RunTimers()
    Fill("RIGHTUP", false)
    assert(M.Undo(), "bar fill change missing from history")
    mw:RunTimers()
    Fill("LEFTUP", true)
    P.PlacedConfig("party", true).growth = "RIGHTDOWN"
    Fill("RIGHTDOWN", false)._msuf2OnValueChanged("LEFTDOWN")
    mw:RunTimers()
    Fill("LEFTDOWN", true)
end
-- A sidebar summary must never toggle all the tabs. Only each tab's own switch changes its display.
do
    local ui = Editor("player")
    -- This test opens the page with open=false, without the window's OnShow history callbacks.
    M.AttachRuntimeUI(true)
    -- A folded section mirrors its first switch. Its real row keeps search, reset and the full label.
    do
        assert(M.UnitEditorHomes.Open(ui, "Power bar"))
        mw:RunTimers()
        local function Shortcut(name)
            local id = "Power bar//" .. name
            local frame = assert(ui.currentRows.disclosures[id], id)
            assert(frame.presence and frame.presence:IsVisible() and not frame.open, "missing folded switch " .. name)
            assert(not frame.value or not frame.value:IsShown(), "two values on " .. name)
            return frame.presence
        end
        for _, name in ipairs({ "Gradient and gloss", "Border", "Detached: shape and place" }) do
            local button = Shortcut(name)
            local setting = button:GetParent().entry.first
            local access = M.EditorSpecs.RowAccess(setting, "player")
            local before = access.get()
            assert(button:GetChecked() == before and button:IsEnabled(), name)
            local steps = #M.historyUndo
            Click(button)
            assert(ui.homeKey == "Power bar" and access.get() ~= before and Shortcut(name):GetChecked() ~= before, name)
            assert(#M.historyUndo == steps + 1, name .. " did not add exactly one undo step")
            Click(Shortcut(name))
            assert(access.get() == before, name)
        end
        local detached = Shortcut("Detached: shape and place")
        if not detached:GetChecked() then
            assert(not Shortcut("Detached: text"):IsEnabled())
            Click(detached)
            assert(Shortcut("Detached: text"):IsEnabled())
            Click(Shortcut("Detached: shape and place"))
        end
    end
    local function Summary(key, expected)
        local home = ui.homes.byKey[key]
        assert(home.auraTabs and not home.switchPart, key .. " still reports just one switch")
        local row = assert(M.EditorShellPanels.List.ShowPart(ui, home.focusPart), key .. " sidebar row missing")
        if not home.tabs[2] then
            assert(row.presence and row.presence:IsShown() and row.presence:GetChecked() == (expected == M.Tr("On")), key)
            assert(not row.countText or not row.countText:IsShown(), "count overlaps the switch")
            return row
        end
        assert(row.hit.home == home and row.hit.noSwitch and not (row.presence and row.presence:IsShown()))
        local text = row.countText:GetText()
        assert(text == expected, key .. " expected " .. expected .. ", got " .. tostring(text))
        return row
    end
    local function Switch(part, category, enabled)
        assert(ui:Reveal(ui.scope, part.key, part.presence), "cannot reveal " .. part.key)
        mw:RunTimers()
        local home = ui.homes.byKey[category]
        assert(ui.homeKey == category and M.UnitEditorHomes.Tab(ui, home).parts[1] == part, part.key .. " misrouted")
        local first = home.tabs[2] and 2 or 1
        assert(ui.entries[first].switch == part.presence, "missing top switch for " .. part.key)
        if home.tabs[2] then
            local strip = assert(ui.currentRows.widgets["tabs:" .. home.key])
            assert(#strip.buttons == #home.tabs, "stale " .. category .. " tabs")
            for i, button in ipairs(strip.buttons) do
                local owner = home.tabs[i].parts[1]
                local on = ui.mod.adapter.Presence(owner, ui.scope)
                assert(button.tab == home.tabs[i] and button.auraOn == on and button.auraHole:IsShown() == not on,
                    "wrong status on " .. owner.key)
            end
        end
        local check = assert(ui.unitEditorWidgets[part.presence.key], "no switch for " .. part.key)
        assert(check:IsVisible() and check:GetChecked() == enabled, part.key .. " displays the wrong state")
        return check
    end
    local parts, adapter = ui.partByKey, ui.mod.adapter
    local buffs, defensives = parts.Buffs, parts["Defensive Buffs"]
    for _, tab in ipairs(ui.homes.byKey.Buffs.tabs) do
        assert(adapter.SetPresence(tab.parts[1], "player", false))
    end
    ui:RefreshSelection()
    Summary("Buffs", M.Tr("Off"))
    -- A click on a covered row must bring its own switch back into a short viewport.
    do
        local scroll = ui.inspectorPanel
        local height = scroll:GetHeight()
        scroll:SetHeight(220)
        assert(ui:SelectPart("Buffs", true))
        World.OpenSections(ui)
        mw:RunTimers()
        scroll:SetVerticalScroll(ui.inspectorChild:GetHeight() - scroll:GetHeight())
        M.EditorShellPanels.Inspector.PaintRows(ui)
        assert(scroll:GetVerticalScroll() > scroll:GetHeight(), "test did not scroll the switch away")
        local flash, previous = nil, M.Theme.PlayNeonFlash
        M.Theme.PlayNeonFlash = function(target) flash = target end
        for frame in pairs(ui.currentRows.visible) do
            local cover = frame._msuf2OffCover
            if cover and cover:IsVisible() and cover.targetPart == buffs then cover:Click() break end
        end
        M.Theme.PlayNeonFlash = previous
        assert(flash and flash == ui.unitEditorWidgets[buffs.presence.key] and flash:IsVisible(), "wrong switch highlighted")
        local top = flash:GetParent()._msuf2AtY - scroll:GetVerticalScroll()
        assert(top >= 0 and top + flash:GetHeight() <= scroll:GetHeight(), "disabled row did not bring the switch back")
        scroll:SetHeight(height)
    end
    Switch(defensives, "Buffs", false):Click()
    mw:RunTimers()
    Summary("Buffs", "1/5"):Click()
    mw:RunTimers()
    assert(not adapter.Presence(buffs, "player") and adapter.Presence(defensives, "player"), "overview changed the lanes")
    Switch(buffs, "Buffs", false):Click()
    mw:RunTimers()
    Summary("Buffs", "2/5")
    local function FrameState(enabled)
        assert(adapter.SetPresence(ui.frameWhole, "player", enabled))
        ui:RefreshSelection()
        local row = Summary("Buffs", "2/5")
        local c = enabled and M.Theme.colors.accent or M.Theme.colors.muted
        local r, g, b = row.countText:GetTextColor()
        assert(ui.frameOff == not enabled and r == c[1] and g == c[2] and b == c[3], "aura count ignored the frame switch")
    end
    FrameState(false)
    FrameState(true)
    Switch(defensives, "Buffs", true):Click()
    mw:RunTimers()
    Switch(buffs, "Buffs", true)
    Summary("Buffs", "1/5")
    local custom = parts["Custom container 1"]
    Switch(custom, "Buffs", false):Click()
    mw:RunTimers()
    local kind
    for _, s in ipairs(custom.settings) do if s.control:match("%.setup%.aura%-type$") then kind = s end end
    local access = M.EditorSpecs.Access(assert(kind), "player")
    assert(adapter.SetPresence(parts.Debuffs, "player", false))
    access.write("DEBUFF")
    mw:RunTimers()
    ui:RefreshSelection()
    assert(ui.homeKey == "Debuffs" and ui.inspectedKey == custom.key, "type change lost the custom tab")
    Summary("Buffs", "1/4")
    Summary("Debuffs", "1/2")
    Switch(custom, "Debuffs", true)
    assert(M.Undo(), "no undo for custom type")
    mw:RunTimers()
    assert(ui.homes.primary[custom].key == "Buffs", "undo left a custom list under Debuffs")
    assert(ui.homeKey == "Buffs" and ui.inspectedKey == custom.key)
    Summary("Buffs", "2/5")
    Summary("Debuffs", M.Tr("Off"))
    assert(M.Redo(), "no redo for custom type")
    mw:RunTimers()
    assert(ui.homes.primary[custom].key == "Debuffs", "redo left a custom list under Buffs")
    assert(ui.homeKey == "Debuffs" and ui.inspectedKey == custom.key)
    Summary("Debuffs", "1/2")
    Switch(parts.Debuffs, "Debuffs", false):Click()
    mw:RunTimers()
    Summary("Debuffs", M.Tr("On"))
    access.write("BUFF")
    mw:RunTimers()
    ui:RefreshSelection()
    Switch(custom, "Buffs", true)
    Click(Summary("Debuffs", M.Tr("On")).presence)
    assert(not adapter.Presence(parts.Debuffs, "player") and adapter.Presence(custom, "player"))
    Click(Summary("Debuffs", M.Tr("Off")).presence)
    Switch(custom, "Buffs", true)
    -- A parked editor misses profile writes. Another reader may update the shared list before the editor returns.
    World.FireVisibilityScripts(ui.body)
    local item = assert(M.UnitEditorAuraRows.StoredItem("player", 1))
    for _, newKind in ipairs({ "DEBUFF", "BUFF" }) do
        ui.body:Hide()
        item.auraType = newKind
        if newKind == "BUFF" then ui.mod.adapter.Homes("player") end
        ui.body:Show()
        local expected = newKind == "BUFF" and "Buffs" or "Debuffs"
        assert(ui.homeKey == expected and ui.inspectedKey == custom.key, "reopen left the tab under " .. ui.homeKey)
        assert(ui.homes.primary[custom] == ui.homes.byKey[expected] and ui.entries[2].switch == custom.presence)
    end
    ui = Editor("target")
    assert(ui.auraMask == ui.homes.auraMask, "scope retained a different frame's custom types")
    Switch(ui.partByKey["Dots on target"], "Debuffs", ui.mod.adapter.Presence(ui.partByKey["Dots on target"], "target"))
    ui = Editor("gf_party")
    do
        local model = M.AurasParts.Model
        assert(model.AddGroupBlacklistSpell("party", "debuff", 123456))
        assert(ui:SelectPart("Debuffs", true))
        ui:RefreshSelection()
        for _, entry in ipairs(ui.entries) do
            if entry.homeSection and entry.homeSection.name == "Never show" then
                local frame = assert(ui.currentRows.disclosures[entry.heading])
                local count = model.GroupBlacklistCount("party", "debuff")
                assert(frame.value:IsShown() and frame.value:GetText() == M.Format(count == 1 and "%d spell" or "%d spells", count))
                assert(not (frame.presence and frame.presence:IsShown()))
            end
        end
        assert(model.RemoveGroupBlacklistSpell("party", "debuff", 123456))
    end
    for _, name in ipairs({ "Buffs", "Debuffs" }) do
        local home = ui.homes.byKey[name]
        assert(home.auraTabs and not home.switchPart, "group " .. name .. " has a misleading switch")
        for _, tab in ipairs(home.tabs) do
            local part = tab.parts[1]
            Switch(part, name, ui.mod.adapter.Presence(part, ui.scope))
        end
    end
    -- Short numbers needs a numeric value. A disabled command must preserve the saved choice.
    local conf = mw.core.GF.GetConf("party")
    conf.enabled, conf.showHPText = true, true
    mw.core.GF.SetPowerTextEnabled("party", true)
    local function Short(part, id, key, prefix, modes, number)
        local function Check(mode, enabled)
            local _, toggle = Row(ui, part, "menu2.gf_layout.group." .. id)
            assert(toggle._msuf2AppliedEnabled == enabled, part .. " Short numbers gate for " .. mode)
            toggle._msuf2CommandAction.set(true)
            assert(conf[key] == enabled, part .. " Short numbers write for " .. mode)
        end
        conf[prefix .. "Left"], conf[prefix .. "Right"], conf[key] = "NONE", "NONE", false
        for _, mode in ipairs(modes) do
            conf[prefix .. "Center"] = mode
            Check(mode, false)
        end
        conf[prefix .. "Right"] = number
        Check(number, true)
    end
    Short("Health text", "field.hpfullvalueshort", "hpFullValueShort", "text",
        { "NONE", "PERCENT", "HEALTHLABEL", "CUSTOMTEXT" }, "PERCENTABSORB")
    Short("Power text", "text.power.full_value_short", "powerFullValueShort", "powerText",
        { "NONE", "PERCENT", "POWERLABEL", "SHORTLABEL", "CUSTOMTEXT" }, "CURRENT")
end
-- Party > My spells: the list defines membership, while the key owns the saved icon.
do
    local parts = M.GroupIndicatorsParts
    local runtime, cfg = parts.SpellIndicatorRuntime(), parts.SpellIndicators("party")
    local spec = runtime.SpecInfo.RestorationDruid and "RestorationDruid" or "ClassicDruid"
    local entries = {}
    cfg.enabled, cfg.spec, cfg.specs[spec] = true, spec, entries
    local duplicate = M.Tr("Buff already exists; selected existing icon.")
    local collision = M.Tr("No IDs added. Edit Aura Spell IDs on the selected icon.")
    local function Feedback(expected)
        local status = M.frame.status
        assert(status._msuf2FeedbackShown and status.feedbackText:GetText() == expected, "expected feedback: " .. expected)
    end
    local function Add(ids, selected)
        runtime.RefreshFromDB()
        assert(parts.AddCustomBuffResolved(nil, "party", spec, ids))
        assert(M.gfSpellIndicatorSelection.party == selected, "adding " .. table.concat(ids, ",") .. " should select " .. selected)
    end
    Add({ 1459, 21562 }, "1459")
    local first = assert(entries["1459"])
    first.spells = "21562"
    Add({ 6673, 21562 }, "1459")
    Feedback(duplicate)
    assert(not entries["6673"], "retained ID duplicated")
    Add({ 1459, 6673 }, "1459")
    Feedback(collision)
    assert(entries["1459"] == first and first.spells == "21562", "occupied icon was overwritten")
    Add({ 6673, 1459 }, "6673")
    local second = assert(entries["6673"])
    assert(second.spells == "6673,1459" and entries["1459"] == first)
    Add({ 1459 }, "6673") -- direct membership wins over the occupied key
    Feedback(duplicate)
    second.spells, first.spells = "", ""
    Add({ 1459 }, "1459")
    Feedback(collision)
    local resolved = parts.GF().CompileSpellIndicators(parts.Conf("party"), "party", 2)
    assert(entries["1459"] == first and first.spells == "" and not (resolved.watched and resolved.watched[1459]),
        "key collision restored a removed ID")
    first.custom, first.spells = nil, nil
    Add({ 99999, 1459 }, "1459")
    assert(not entries["99999"], "missing list lost the legacy match")
    first.spells = ""
    Add({ 99999, 1459 }, "99999")
    assert(entries["99999"].spells == "99999,1459", "cleared icon blocked a new buff")
    Add({ 774 }, "Rejuvenation")
    if runtime.AuraSpellIDAliases[403876] then
        second.spells = "403876"
        Add({ 498 }, "6673")
        assert(not entries["498"], "alias created a duplicate")
        first.spells = "498"
        Add({ 498 }, "1459") -- an explicit ID wins over another icon's alias
    end

    -- The Add tile offers a same-name aura only if the entered key can be saved.
    first.spells, second.spells = "", ""
    Add({ 403876 }, "403876")
    local occupied = assert(entries["403876"])
    occupied.spells = "21562"
    local spells, auras = mw.env.C_Spell, mw.env.C_UnitAuras
    local show, input, question, suggested = M.ShowPrompt
    mw.env.C_Spell = setmetatable({ GetSpellInfo = function(id)
        if id == 403876 or id == 498 then return { name = "Divine Protection", iconID = 135954 } end
        if spells and spells.GetSpellInfo then return spells.GetSpellInfo(id) end
    end }, { __index = spells })
    mw.env.C_UnitAuras = setmetatable({ GetAuraDataBySpellName = function(unit, name, filter)
        if unit == "player" and name == "Divine Protection" and filter == "HELPFUL" then return { spellId = suggested } end
    end }, { __index = auras })
    function M.ShowPrompt(key, prompt)
        -- Use the menu-owned input because the harness has no Blizzard dialog.
        if key == "MSUF2_GF_SPELL_CUSTOM_BUFF_ID" then prompt.owned = true end
        local frame = show(key, prompt)
        if key == "MSUF2_GF_SPELL_CUSTOM_BUFF_ID" then input = frame._msufPromptInput end
        if key == "MSUF2_GF_SPELL_CUSTOM_BUFF_AURA_ID" then question = frame end
        return frame
    end
    local function Enter(id, activeID)
        runtime.RefreshFromDB()
        input, question, suggested = nil, nil, activeID
        parts.SpellTileGrid.OnMouseUp({}, { _isAddTile = true, _specKey = spec }, "LeftButton")
        assert(input):SetText(tostring(id))
        World.FireScript(input, "OnEnterPressed")
    end
    parts.SetCurrentSpellAura("party", "Rejuvenation", spec)
    Enter(403876, 498)
    Feedback(collision)
    assert(not question and M.gfSpellIndicatorSelection.party == "403876", "offered a pair for an occupied destination")
    assert(entries["403876"] == occupied and occupied.spells == "21562" and not entries["498"])
    second.spells = "123456"
    Enter(403876, 123456)
    Feedback(duplicate)
    assert(not question and M.gfSpellIndicatorSelection.party == "6673", "occupied key hid a genuine suggested match")
    Enter(403876, nil)
    Feedback(collision)
    assert(not question and M.gfSpellIndicatorSelection.party == "403876" and occupied.spells == "21562")
    Enter(498, 403876)
    assert(question and question:IsShown(), "a suggested ID reserved its old key")
    World.FireScript(question._msufPromptButtons[1], "OnClick", "LeftButton")
    assert(entries["498"].spells == "498,403876" and entries["403876"] == occupied and occupied.spells == "21562")
    M.ShowPrompt, mw.env.C_Spell, mw.env.C_UnitAuras = show, spells, auras
end
-- Inspector disclosures use the clicked section, even when its part is already selected.
do
    local motion, shift = db.general.reduceMotion, mw.env.IsShiftKeyDown
    mw.env.IsShiftKeyDown = function() return false end
    local function Section(ui, home, name, snap)
        db.general.reduceMotion = snap
        assert(M.UnitEditorHomes.Open(ui, home))
        mw:RunTimers()
        local scroll, id = ui.inspectorPanel, home .. "//" .. name
        local function Top()
            for i, entry in ipairs(ui.entries) do
                if entry.heading == id then return ui.entryTops[i + 1] end
            end
            error("missing " .. id)
        end
        local function Header() return assert(ui.currentRows.disclosures[id], id) end
        local function Position()
            scroll:SetVerticalScroll(math.max(0, Top() - 96))
            World.FireScript(scroll, "OnVerticalScroll", scroll:GetVerticalScroll())
        end
        local function Toggle()
            Click(Header())
            ui.sectionFold.driver:Stop()
            mw:RunTimers()
        end
        scroll:SetHeight(320)
        ui:RefreshSelection()
        Position()
        if Header().entry.expanded then Toggle() end
        Position()
        World.FireScript(scroll, "OnEnter")
        Toggle()
        local target = math.min(Top(), math.max(0, ui.inspectorChild:GetHeight() - scroll:GetHeight()))
        assert(math.abs(scroll:GetVerticalScroll() - target) < 1, id .. " missed its own heading")
        assert(not ui._msuf2HidePreviewHighlight, id .. " left the preview highlight hidden")
        local highlight = assert(Header().openHighlight, id)
        assert(highlight.middle:IsShown() and highlight.middle._msuf2GradientOrientation == "HORIZONTAL", id)
        if home == "Health text" then
            local handle = mw.core.UFPreviewSelection.FindHandle(ui.unitBox, "hp" .. name)
            local visible = handle and handle:IsShown() and handle._msufPlaced ~= false
            assert(ui.unitBox._selectedHandle == (visible and handle or nil), id .. " selected a different text slot")
        end
        local part = ui.inspectedKey
        Toggle()
        assert(not highlight.middle:IsShown() and ui.inspectedKey == part, id .. " changed focus on close")
        if not snap and name == "Gradient and gloss" then
            -- A newer pick in the same home uses the same row cache and must win over the moving fold.
            local targetRow
            for _, item in ipairs(ui.entries) do
                if item.setting and item.setting.control:match("%.health_tenths$") then targetRow = item.setting end
            end
            assert(targetRow, "missing health segments row")
            Position()
            World.FireScript(Header(), "OnClick", "LeftButton")
            assert(ui:Reveal(ui.scope, "Health", targetRow))
            local selected = scroll:GetVerticalScroll()
            ui.sectionFold.driver:Stop()
            assert(scroll:GetVerticalScroll() == selected and not ui.revealSetting, "old fold replaced newer pick")
            Toggle()
        end
        scroll:SetHeight(6000)
        ui:RefreshSelection()
    end
    local ui = Editor("player")
    Section(ui, "Health bar", "Gradient and gloss", false)
    Section(ui, "Health bar", "Opacity", true)
    assert(ui.inspectedKey == "Opacity" and ui.unitBox._msuf2MarkedPart == "Health", "health opacity preview")
    Section(ui, "Power bar", "Opacity", true)
    assert(ui.inspectedKey == "Opacity" and ui.unitBox._msuf2MarkedPart == "Power", "power opacity preview")
    Section(ui, "Health text", "Left", false)
    assert(ui.inspectedSetting and ui.inspectedSetting.textSlot == "left", "left text slot")
    Section(ui, "Health text", "Right", true)
    assert(ui.inspectedSetting and ui.inspectedSetting.textSlot == "right", "right text slot")
    Section(Editor("gf_party"), "Health bar", "Gradient and gloss", true)
    db.general.reduceMotion, mw.env.IsShiftKeyDown = motion, shift
end
-- A wheel notch belongs to the editor column while it can move and to the outer page at a settled edge.
do
    local motion, shift, ctrl = db.general.reduceMotion, mw.env.IsShiftKeyDown, mw.env.IsControlKeyDown
    db.general.reduceMotion = true
    mw.env.IsShiftKeyDown = function() return false end
    mw.env.IsControlKeyDown = mw.env.IsShiftKeyDown
    local ui = Editor("player")
    -- Older catalogs keep the text style controls in Whole frame.
    local style = ui.homes.byKey["Text style"] and "Text style" or "Whole frame"
    assert(M.UnitEditorHomes.Open(ui, style))
    mw:RunTimers()
    local page, inner = M.scrollFrame, ui.inspectorPanel
    local function Position(scroll, child, offset)
        child:SetHeight(scroll:GetHeight() + 320)
        scroll:_msuf2RefreshScrollBar()
        scroll:SetVerticalScroll(offset)
    end
    Position(page, M.scrollChild, 128)
    assert(inner._msuf2MaxScroll == 0, "Text style should fit")
    World.FireScript(inner, "OnMouseWheel", 1)
    assert(page:GetVerticalScroll() == 64 and inner:GetVerticalScroll() == 0, "empty area under Shadow blocked page up")
    World.FireScript(ui.inspectorChild, "OnMouseWheel", -1)
    assert(page:GetVerticalScroll() == 128 and ui.homeKey == style, "empty area did not scroll the page back")
    ui.inspectorChild:SetHeight(inner:GetHeight() + 0.5)
    inner:_msuf2RefreshScrollBar()
    World.FireScript(inner, "OnMouseWheel", -1)
    assert(page:GetVerticalScroll() == 192 and inner:GetVerticalScroll() == 0, "rounding swallowed a wheel notch")
    assert(M.UnitEditorHomes.Open(ui, "Name"))
    mw:RunTimers()
    Position(page, M.scrollChild, 128)
    for _, scroll in ipairs({ inner, ui.listScroll }) do
        Position(scroll, scroll:GetScrollChild(), 0)
        World.FireScript(scroll, "OnMouseWheel", -1)
        assert(scroll:GetVerticalScroll() > 0 and page:GetVerticalScroll() == 128, "one notch moved the wrong column")
        scroll:SetVerticalScroll(320)
        World.FireScript(scroll, "OnMouseWheel", -1)
        assert(scroll:GetVerticalScroll() == 320 and page:GetVerticalScroll() == 192, "bottom edge swallowed wheel")
        World.FireScript(scroll, "OnMouseWheel", 1)
        assert(scroll:GetVerticalScroll() < 320 and page:GetVerticalScroll() == 192, "reverse wheel skipped local scroll")
        scroll:SetVerticalScroll(0)
        World.FireScript(scroll, "OnMouseWheel", 1)
        assert(page:GetVerticalScroll() == 128 and ui.homeKey == "Name", "top edge changed selection or blocked page")
    end
    db.general.reduceMotion, mw.env.IsShiftKeyDown, mw.env.IsControlKeyDown = motion, shift, ctrl
end
print("PASS restored 7.0 rows (Target inline text, Focus Target Enable, Icon Skins, Group Frames, Global Aura Appearance, search, player buff switches): " .. client)
