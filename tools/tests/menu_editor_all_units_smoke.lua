local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})

local M, db = mw.M, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
assert(M.activeKey == "uf_editor" and ui.scope == "all frames" and ui.sharedSample)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui.listScroll:SetHeight(310)
function ui.listScroll:GetVerticalScrollRange()
    return math.max(0, ui.listChild:GetHeight() - self:GetHeight())
end

for _, tab in ipairs(ui.selector.values) do
    local scope = tab.value
    if scope ~= "all frames" then
        assert(M.Open("uf_" .. scope))
        mw:RunTimers()
        assert(ui.scope == scope and M.activeKey == "uf_editor")
        assert(M.CastbarGCDBarSupported() or not ui.partByKey["GCD bar"], "empty GCD section")
        assert(ui.unitBox:IsVisible() and ui.unitBox.key == scope, "wrong native preview for " .. scope)
        for _, name in ipairs({ "Anchor", "Visibility", "Opacity", "HP Text", "Power Text", "Texture layer", "Texture 2", "Texture 3" }) do
            assert(ui.partByKey[name], "missing scoped inspector " .. scope .. "/" .. name)
        end
        local part = assert(ui.partByKey["Whole frame"])
        assert(part.presence.savedKey == scope .. ".enabled")
        assert(ui:Reveal(scope, part.key, part.presence))
        local button = assert(ui.unitEditorWidgets[part.presence.key])
        assert(button:GetParent() == ui.pinned and button:IsVisible() and button:IsEnabled())
        local old = button._msuf2CommandAction.get()
        local sibling = scope == "target" and "player" or "target"
        local before = db[sibling].enabled
        button:Click("LeftButton")
        mw:RunTimers()
        assert(db[scope].enabled == not old and db[sibling].enabled == before, "left frame switch wrote another scope")
        button:Click("LeftButton")
        mw:RunTimers()
        assert(db[scope].enabled == old)
        if old == false then
            local texts = assert(ui.partByKey["Name and texts"])
            local name
            for _, row in ipairs(texts.settings) do if row.savedKey == scope .. ".showName" then name = row break end end
            assert(name and ui:Reveal(scope, texts.key, name))
            mw:RunTimers()
            local widget = assert(ui.unitEditorWidgets[name.key])
            local original = db[scope].showName
            assert(not widget:IsEnabled() or widget._msuf2AppliedEnabled == false, "disabled frame allowed editing")
            widget._msuf2CommandAction.set(not original)
            assert(db[scope].showName == original, "disabled frame changed a saved setting")
        end
        World.FireScript(ui.headerAction, "OnClick", "LeftButton")
        assert(ui.copyPopup.GetPopup():IsVisible(), "missing copy popup for " .. scope)
        ui.copyPopup.Hide()
    end
end

-- Scroll the real element list so the normal row-pool and click handlers are exercised.
local function LeftSwitch(part, setting)
    M.EditorShellPanels.List.ShowPart(ui, part)
    for i, hit in ipairs(ui.listEntries) do
        if hit.part == part and (hit.switch == setting or setting == part.presence and not hit.setting) then
            local y = math.max(0, (i - 2) * 24)
            ui.listScroll:SetVerticalScroll(y)
            World.FireScript(ui.listScroll, "OnVerticalScroll", y)
            for _, row in ipairs(ui.listRows) do
                if row:IsVisible() and row.hit == hit and row.presence:IsVisible() then return row.presence end
            end
        end
    end
    error("missing left switch: " .. setting.key)
end

local remembered = M.SupportsFrameScope("focus") and "focus" or "target"
assert(ui:SetScope(remembered))
assert(M.Open("home") and M.Open("unitframes"))
assert(ui.scope == remembered and M.activeKey == "uf_editor", "frame selection lost when opening the editor again")
assert(M.EditorPilot.Open("target"))
mw:RunTimers()
local layers = { ui.partByKey["Texture layer"], ui.partByKey["Texture 2"], ui.partByKey["Texture 3"] }
local fields = {}
for _, part in ipairs(layers) do
    local setting = assert(part.presence)
    local field = assert(setting.savedKey:match("^target%.(.+)$"))
    fields[#fields + 1] = field
    local before = mw.core.ProfileFields.CopySnapshot(db.target)
    local button = LeftSwitch(part, setting)
    assert(button:IsEnabled())
    local shown = button:GetChecked() == true
    button:Click("LeftButton")
    mw:RunTimers()
    assert(db.target[field] == not shown, "wrong texture slot: " .. field)
    for _, sibling in ipairs(layers) do
        local key = sibling.presence.savedKey:match("^target%.(.+)$")
        assert(key == field or db.target[key] == before[key], "changed sibling slot " .. key)
    end
    assert(M.Undo())
    mw:RunTimers()
    assert(mw.env.MSUF_DB.target[field] == before[field], "undo did not restore " .. field)
    assert(M.Redo())
    mw:RunTimers()
    db = mw.env.MSUF_DB
    assert(db.target[field] == not shown, "redo did not restore " .. field)
end
assert(#fields == 3)
for _, lane in ipairs({ "Buffs", "Debuffs" }) do
    local part = assert(ui.partByKey[lane])
    local setting = assert(part.presence, "missing lane visibility for " .. lane)
    local button = LeftSwitch(part, setting)
    local before = ui.mod.adapter.Presence(part, "target")
    button:Click("LeftButton")
    mw:RunTimers()
    assert(ui.mod.adapter.Presence(part, "target") == not before, "native lane toggle: " .. lane)
end
local statuses = assert(ui.partByKey["status:raidmarker"] or ui.partByKey["status:leader"])
local status = assert(statuses.presence)
local switch = LeftSwitch(statuses, status)
local old = switch:GetChecked() == true
switch:Click("LeftButton")
mw:RunTimers()
assert(ui.mod.adapter.Presence(statuses, "target", status) == not old, "wrong status switch")

assert(M.EditorPilot.RevealResult("uf_target", { controlId = "menu2.uf_target.unit.basics.enabled", settingKey = "target.enabled" }))
assert(M.activeKey == "uf_editor" and ui.scope == "target" and ui.inspectedKey == "Whole frame")
assert(mw.core.PublicGlobals.MSUF_OpenPage("uf_player") and M.activeKey == "uf_editor" and ui.scope == "player")
assert(mw.core.PublicGlobals.MSUF_SwitchMirrorPage("uf_target") and M.activeKey == "uf_editor" and ui.scope == "target")

local function VisibleSection(heading)
    for _, hit in ipairs(ui.listEntries) do if hit.heading == heading then return hit end end
end
for _, check in ipairs({ { "Power", "Resource Bar", 2 }, { "Portrait", "Portrait", 1 } }) do
    local part = assert(ui.partByKey[check[1]])
    local setting = assert(part.presence)
    local button = LeftSwitch(part, setting)
    if not button:GetChecked() then button:Click("LeftButton"); mw:RunTimers() end
    assert(ui:SelectPart(part.key))
    World.FireScript(ui.onFilter, "OnClick", "LeftButton")
    local heading = assert(VisibleSection(check[2]), "ON lost " .. check[2])
    assert(heading.known == check[3] and heading.enabled == 1, check[2] .. " presence count")
    button = LeftSwitch(part, setting)
    assert(button:IsVisible() and button:GetChecked(), check[2] .. " could not be switched off")
    button:Click("LeftButton")
    mw:RunTimers()
    assert(ui.onOnly and not VisibleSection(check[2]) and ui.inspectedKey == "Whole frame", check[2] .. " left an empty section or old inspector")
    World.FireScript(ui.allFilter, "OnClick", "LeftButton")
    heading = assert(VisibleSection(check[2]), "All lost " .. check[2])
    assert(heading.known == check[3] and heading.enabled == 0)
    button = LeftSwitch(part, setting)
    assert(button:IsVisible() and not button:GetChecked())
    button:Click("LeftButton")
    mw:RunTimers()
end

World.FireScript(ui.onFilter, "OnClick", "LeftButton")
assert(ui:SelectPart("Health", false, nil, "basics"))
assert(ui.onOnly and ui.inspectedKey == "Health" and ui.inspector:IsVisible(), "off gloss hid the active Health part")
World.FireScript(ui.allFilter, "OnClick", "LeftButton")

local function CheckAccordion(unit)
    assert(ui:SetScope(unit))
    local parts = ui.partByKey
    for _, name in ipairs({ "HP Text", "Power Text", "Texture layer", "Texture 2", "Texture 3" }) do
        assert(parts[name] and parts[name].presence, unit .. "/" .. name)
    end
    local dispel = unit == "player" or unit == "target" or unit == "focus" or unit == "boss" or unit == "arena"
    assert((parts.Dispel and parts.Dispel.presence ~= nil or false) == dispel)
    assert((parts["Dispel Symbol"] and parts["Dispel Symbol"].presence ~= nil or false) == dispel)
    for _, s in ipairs(parts["Whole frame"].settings) do
        assert(s.section ~= "transparency" and s.section ~= "load_conditions" and s.section ~= "anchoring")
    end
    local owners = {}
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings) do
            if s.section == "transparency" then assert(part.key == "Opacity") end
            if s.prepareKind == "unitTextureLayer" then assert(part.textureSlot == tonumber(s.prepareValue:sub(1,1))) end
            if s.control:match("%.status%.selected%.enabled$") then assert(part.status == s.status and part.presence == s) end
            assert(not owners[s], "duplicate editor row")
            owners[s] = part
        end
    end
    assert(ui:SelectPart("Portrait", true, nil, "basics"))
    local placement
    for _, e in ipairs(ui.entries) do
        placement = placement or e.setting and e.setting.savedKey == unit .. ".portraitPlacement"
        assert(not e.setting or not e.setting.layer)
    end
    assert(placement, "portrait placement missing from Basics: " .. unit)
    assert(ui:SelectPart("Portrait", true, nil, "all"))
    local collapsed
    for _, e in ipairs(ui.entries) do if e.disclosure and not e.expanded then collapsed = true end end
    assert(collapsed and ui.allButton:IsShown() and ui.allButton._msuf2Label:GetText() == M.Tr("Advanced settings"))
    local function Basics(name)
        assert(ui:SelectPart(name, false, nil, "basics"))
        local fields, n = {}, 0
        for _, entry in ipairs(ui.entries) do
            local row = entry.setting
            if row then
                n = n + 1
                fields[row.savedKey:match("([^.]+)$")] = true
                fields[row.control:match("([^.]+)$")] = true
                if ui.allButton:IsShown() then assert(row.basicRank and not row.layer, name .. " promoted an advanced control") end
            end
        end
        assert(n <= 6, unit .. "/" .. name .. " Basics has " .. n .. " fields")
        return fields
    end
    local fonts = Basics("Text settings")
    assert(fonts.fontKey and not fonts.fontShadowDistance and not fonts.fontBaselineOffset)
    for _, key in ipairs({ "HP Text", "Power Text" }) do
        local text = Basics(key)
        assert(text.mode and text.size and not text.separator and not text.hide_percent)
    end
    if parts.Buffs and parts.Buffs.presence then
        local auras = Basics("Buffs")
        assert(auras["icon-size"] and auras["max-icons"] and auras["per-row"] and not auras.layer)
    end
    if parts.Castbar and parts.Castbar.presence then
        local cast = Basics("Castbar")
        assert(cast.height and cast.width_mode and not cast.frame_layer and not cast.show_interrupt_source)
    end
    if parts["Castbar icon"] then
        local icon = Basics("Castbar icon")
        assert(icon.msuf2_castbar_icon_size and icon.msuf2_castbar_icon_position and not icon.msuf2_castbar_icon_zoom)
    end
    assert(ui:SelectPart("Whole frame", false))
    local actions = {}
    for _, button in ipairs(ui.actionButtons) do
        if button:IsShown() then actions[button.action.label] = button end
    end
    assert(actions["Move on screen"])
    World.FireScript(assert(actions["Health bar"]), "OnClick", "LeftButton")
    assert(ui.inspectedKey == "Health")
    for _, item in ipairs(ui.listEntries) do assert(not item.part or item.part.key ~= "Aura lists") end
end
for _, tab in ipairs(ui.selector.values) do if tab.value ~= "all frames" then CheckAccordion(tab.value) end end
assert(not M.navButtons.auras3_styling, "duplicate Auras rail item")
assert(ui:SetScope("all frames"))
assert(ui:SelectPart("Health", true, nil, "basics"))
assert(ui.allButton._msuf2Label:GetText() == M.Tr("Advanced settings"))
local basicHealth = {}
for _, entry in ipairs(ui.entries) do if entry.setting then basicHealth[entry.setting.key] = true end end
assert(ui:SelectPart("Health", true, nil, "all"))
for _, entry in ipairs(ui.entries) do if entry.setting then assert(not basicHealth[entry.setting.key]) end end
local appearanceModel = M.AurasParts.Model
local appearanceId = "menu2.auras3_styling.auras.style.appearance.icon-style.styleborderenabled"
for _, name in ipairs({ "Buffs", "Debuffs", "Defensive Buffs", "Dots on target", "External Defensives" }) do
    local part = assert(ui.partByKey[name])
    M.EditorShellPanels.List.ShowPart(ui, part)
    local button
    for _, row in ipairs(ui.listRows) do
        if row:IsVisible() and row.hit.part == part and not row.hit.setting then button = row break end
    end
    World.FireScript(assert(button, name), "OnClick", "LeftButton")
    assert(ui.inspectedKey == name)
    local count, shape = 0, nil
    for _, setting in ipairs(part.settings) do
        if setting.control:find(".appearance.icon-style.", 1, true) then
            assert(setting.prepareValue == part.appearanceKind)
            count = count + 1
        elseif setting.control:match("auras3%-icon%-shape$") then shape = setting end
    end
    assert(count == 7 and shape and ui:Reveal("all frames", name, shape))
    assert(ui.unitEditorWidgets[shape.key] and not ui.unitEditorWidgets[shape.key]._msuf2EditorTool)
    local palette = ui.actionButtons[1]
    assert(palette.action.label == "Icon Border & Shadow Colors" and palette._msuf2ThreeDotTextures[3]:IsShown()
        and not palette._msuf2Label:IsShown())
    assert(M.EditorPilot.RevealResult("auras3_styling", {controlId=appearanceId, prepareKind="auraStyleContainer", prepareValue=part.appearanceKind}))
    local previous = appearanceModel.ReadSharedAppearanceBool(part.appearanceKind, "styleBorderEnabled", false)
    local stored = mw.core.ProfileFields.CopySnapshot(db.auras3.shared.appearanceIconStyles or {})
    local toggle = ui.unitEditorWidgets[ui.inspectedSetting.key]
    World.FireScript(toggle, "OnClick", "LeftButton")
    local styles = db.auras3.shared.appearanceIconStyles
    assert(styles[part.appearanceKind].styleBorderEnabled == not previous)
    for _, choice in ipairs(M.SHARED_AURA_STYLE_CONTAINER_VALUES) do
        local kind = choice.value
        if kind ~= part.appearanceKind then
            local old, current = stored[kind] or {}, styles[kind] or {}
            assert(old.styleBorderEnabled == current.styleBorderEnabled, name .. " edited " .. kind)
        end
    end
    World.FireScript(toggle, "OnClick", "LeftButton")
end
assert(not M.EditorPilot.RevealResult("auras3_styling", {controlId=appearanceId, prepareKind="auraStyleContainer", prepareValue="unknown"}))
assert(not M.EditorPilot.RevealResult("auras3_buffs", {controlId=appearanceId:gsub("auras3_styling", "auras3_buffs"),
    prepareKind="auraStyleContainer", prepareValue="debuff"}))
for _, kind in ipairs({ "buff", "debuff" }) do
    local page = "auras3_" .. kind .. "s"
    assert(M.EditorPilot.RevealResult(page, {controlId="menu2." .. page .. ".auras.style.lane." .. kind .. ".auras3-icon-shape"}))
    assert(ui.inspectedSetting.prepareValue == kind)
    for _, frame in ipairs({ "buffs", "debuffs" }) do
        assert(M.EditorPilot.RevealResult(page, {controlId="menu2." .. page .. ".auras.style.appearance.blizzard-aura-frames.hide-" .. frame}))
    end
    if kind == "buff" then
        assert(M.EditorPilot.RevealResult(page, {controlId="menu2." .. page .. ".auras.style.appearance.native-flow.weapon-enchants"}))
    end
end
local motion = "menu2.auras3_styling.auras.style.appearance."
assert(not M.EditorPilot.RevealResult("auras3_styling", {controlId=motion .. "debuff.animate-new-icons", prepareKind="auraStyleContainer", prepareValue="buff"}))
if client == "Mainline" then
    assert(M.EditorPilot.RevealResult("auras3_styling", {controlId=motion .. "externals.animate-new-icons"}))
    assert(ui.inspectedSetting.savedKey == "auras3.shared.animateNewIcons")
end
assert(M.EditorPilot.Open("player"))
local cfg = mw.env.MSUF_DB.player
cfg.hpBarAlpha, cfg.hpBgAlpha, cfg.powerBarAlpha, cfg.powerBarBgAlpha = .85, .44, .65, .35
cfg.oocFadeEnabled, cfg.oocFadeAlpha = true, .45
local opacity = assert(ui.partByKey.Opacity)
assert(ui.mod.adapter.Presence(opacity, "player") and cfg.opacityEnabled == nil, "existing profile did not inherit opacity")
local function CompareAlpha(on)
    local spec = assert(mw.core.UF.Config.CompileSpec("player", {}))
    assert(spec.alpha.hpAlpha == (on and .85 or 1) and spec.power.alpha == (on and .65 or 1))
    assert(spec.health.background.a == (on and .44 or 1) and spec.power.background.a == (on and .35 or 1))
    assert(spec.alpha.oocFade == on)
end
CompareAlpha(true)
local check = LeftSwitch(opacity, opacity.presence)
check:Click("LeftButton")
assert(ui.inspectedKey == "Opacity" and cfg.opacityEnabled == false)
CompareAlpha(false)
assert(ui.headingActions["Health Bar"] == ui.actionButtons[1] and ui.headingActions["Resource Bar"] == ui.actionButtons[2])
assert(ui.actionsHeight == 0, "opacity colors added a separate button row")
assert(cfg.hpBarAlpha == .85 and cfg.hpBgAlpha == .44 and cfg.powerBarAlpha == .65 and cfg.oocFadeAlpha == .45)
LeftSwitch(opacity, opacity.presence):Click("LeftButton")
CompareAlpha(true)
local function CheckOpacityLinks(scope)
    local opened, picker = nil, M.Widgets.OpenContextColors
    M.Widgets.OpenContextColors = function(_, opts) opened = opts end
    for _, spec in ipairs({ { "health", "Health Bar" }, { "resource", "Resource Bar" } }) do
        local id = "menu2.uf_" .. scope .. ".section.transparency.colors." .. spec[1]
        assert(M.EditorPilot.RevealResult("uf_" .. scope, { controlId = id }))
        local link = assert(ui.headingActions[spec[2]])
        assert(link:IsVisible() and link._msuf2ThreeDotTextures[3]:IsShown() and not link._msuf2Label:IsShown())
        assert(link.action.control == id and link:GetPoint(1) == "TOPRIGHT" and ui.actionsHeight == 0)
        opened = nil
        link:Click("LeftButton")
        assert(opened and opened.historySource == "menu:unit-alpha-" .. spec[1] .. "-colors" and opened.context().unit == scope)
        assert(#opened.getTargets() > 0)
    end
    M.Widgets.OpenContextColors = picker
end
CheckOpacityLinks("pet")
CheckOpacityLinks("player")
local function CheckWholePalette(scope)
    assert(ui:SetScope(scope) and ui:SelectPart("Whole frame"))
    local palette = assert(ui.headerPalette, "missing whole frame palette " .. scope)
    assert(palette:IsVisible() and palette:GetParent() == ui.inspector and palette._msuf2ThreeDotTextures[3]:IsShown())
    local targets, open = nil, M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, colors) targets = colors end
    palette:Click("LeftButton")
    M.Widgets.OpenColorContextPicker = open
    assert(targets and #targets >= 2 and ui.scope == scope and ui.inspectedKey == "Whole frame", "whole palette did not open for " .. scope)
end
CheckWholePalette("all frames")
CheckWholePalette("pet")
CheckWholePalette("player")
assert(M.EditorPilot.RevealResult("uf_player", {controlId="menu2.uf_player.auras.unit-workspace.lane.buff.blacklist.add-manual",
    prepareKind="unitAuraWorkspace", prepareValue="buff_blacklist"}))
assert(ui.auraListEntry and ui.auraListScroll:IsVisible())
local palette = M.CreateNavSearchPalette(M.frame, M.nav.searchBox)
local function Result(page, exact)
    return palette:OpenResult({ key = page, label = "exact setting", exactTarget = exact }, "exact setting")
end
M.gfScope = "party"
local bars = { controlId = "menu2.opt.bars.global.gloss.health.enabled", settingKey = "gf_raid.healthGlossEnabled",
    prepareKind = "barsScope", prepareValue = "gf_raid" }
assert(Result("opt_bars", bars))
local groupUI = M.cache.gf_editor.editorUI
assert(M.activeKey == "gf_editor" and groupUI.scope == "raid" and groupUI.inspectedSetting.savedKey == bars.settingKey)
assert(Result("gf_layout", { controlId = "menu2.gf_layout.group.field.width", prepareKind = "groupScope", prepareValue = "raid" }))
assert(groupUI.scope == "raid" and groupUI.inspectedSetting.savedKey == "gf_raid.width")
local invalidGroup = { controlId = "menu2.gf_layout.group.field.petswidth", settingKey = "gf_raid.petsWidth",
    prepareKind = "groupScope", prepareValue = "bogus" }
assert(not Result("gf_layout", invalidGroup) and groupUI.scope == "raid")
bars.prepareValue = "gf_party"
assert(not Result("opt_bars", bars), "conflicting exact search result opened a setting")
assert(M.activeKey == "gf_editor" and groupUI.scope == "raid" and groupUI.inspectedSetting.savedKey == "gf_raid.width")
print("PASS native frame tabs, left switches, scope isolation, copy, texture undo and exact search: " .. client)
