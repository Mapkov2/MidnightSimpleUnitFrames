-- search_unit_switch_smoke.lua <root> <client>
-- A unit frame switch found by search shows its state and turns on and off from the result list, through the
-- unit editor's own write (EditorSpecs.RowAccess); a folded result (several frames) offers no switch.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", locale = "enUS", clientScriptBindings = true })
local M = mw.M
local api = M.Search._CoreAPI
local function Drain()
    for _ = 1, 2000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end
api.GetSearchRecords()
Drain()
local field = M.Search.StaticIndex.TargetField
local row
for _, rec in ipairs(api.SearchPages("player castbar icon")) do
    if rec.key == "uf_player" and rec.kind == "toggle" and not rawget(rec, "foldMembers") then row = rec break end
end
assert(row, "no unfolded player switch among the results")
local key = assert(field(row, "settingKey"), "switch row has no saved key")
local parent = mw.env.CreateFrame("Frame", nil, M.frame)
assert(M.Search.PaintSwitch(parent, row, "player castbar icon") > 0, "editor switch offered no on/off: " .. row.label)
local button = parent._msuf2SearchSwitch
local before = button._current
M.searchResults, M.searchResultsQuery = { row }, "player castbar icon"
MenuWorld.FireScript(button, "OnClick")
assert(button._current == not before, "switch did not change " .. key)
MenuWorld.FireScript(button, "OnClick")
assert(button._current == before, "switch did not change back " .. key)
-- A switch flipped from the list is a page write: Undo gives the old value back.
local strip = assert(M.historyControls, "the menu has no undo strip")
MenuWorld.FireScript(button, "OnClick")
assert(button._current == not before and strip.undo:IsEnabled(), "the switch click left no undo step for " .. key)
Drain()
-- The strip's click is M.Undo (the stub world reports Shift down, which would take the Undo all path).
assert(M.Undo(), "Undo refused the switch step")
Drain()
M.Search.PaintSwitch(parent, row, "player castbar icon")
assert(button._current == before, "Undo did not give back " .. key)
for _, rec in ipairs(api.SearchPages("health text")) do
    if rawget(rec, "foldMembers") and rec.kind == "toggle" then
        assert(M.Search.PaintSwitch(parent, rec, "health text") == 0, "folded result offered one frame's switch")
    end
end
local palette = M.nav.searchBox._msuf2SearchPalette
local function ShowResults(query, full)
    if full then
        assert(M.SearchBridge.RunSearchQuery(query))
    else
        local box = M.nav.searchBox
        box:SetText(query)
        MenuWorld.FireScript(box, "OnTextChanged", true)
    end
    Drain()
    assert(M.searchResultsQuery == query and not M.searchResultsPending)
    local view = full and M.cache.search._msuf2SearchView
    return view
end
local function More(view)
    if not view.showMoreButton or not view.showMoreButton:IsShown() then return false end
    MenuWorld.FireScript(view.showMoreButton, "OnClick")
    return true
end
local function VisibleResult(view, suffix, unit)
    for i, item in ipairs(view and view.rows or palette.rows) do
        local hit = view and item.rec or palette.visibleResults[i]
        local title = view and item.button or item
        if hit and title:IsVisible() and field(hit, "controlId") == "menu2.uf_" .. (unit or "player") .. "." .. suffix then
            local switch = title._msuf2SearchSwitch
            local path = view and item.path or title._msuf2PaletteBreadcrumb
            return switch and switch:IsVisible() and switch, title, path:GetText(), hit
        end
    end
end
local function Result(query, suffix, full, unit, expand)
    local view = ShowResults(query, full)
    if view and (expand or suffix:find("custom-container", 1, true)) then
        for _ = 1, #M.searchResults do
            if not More(view) then break end
        end
    end
    local switch, title, path, hit = VisibleResult(view, suffix, unit)
    if title then return switch, title, path, hit end
    error("missing " .. suffix .. " for " .. query)
end
local function Click(b)
    assert(b:IsVisible() and b:IsEnabled())
    MenuWorld.FireScript(b, "OnClick", "LeftButton")
    Drain()
end
local function Player() return mw.env.MSUF_DB.player end
local function Layers(a, b, c)
    local p = Player()
    assert(p.texLayerEnabled == a and p.texLayer2Enabled == b and p.texLayer3Enabled == c, "wrong texture layer")
end
local texture = "unit.texture_layer.enabled"
local second = "player.texLayer2Enabled"
local switch, title, path, hit = Result(second, texture)
assert(not switch._current)
Click(switch)
Layers(false, true, false)
assert(path:find("Texture 2", 1, true), path)
Click(switch)
Layers(false, false, false)
local function NoSwitch(t)
    local rec = { key = "uf_player", kind = "toggle", exactTarget = t }
    assert(M.Search.PaintSwitch(parent, rec, second) == 0, "ambiguous or conflicting switch")
end
local id = field(hit, "controlId")
NoSwitch({ controlId = id })
NoSwitch({ controlId = id, settingKey = second, prepareKind = "unitTextureLayer", prepareValue = "3_setup" })
NoSwitch({ controlId = id, settingKey = second, editorScope = "target" })
Click(title)
assert(M.cache[M.activeKey].editorUI.inspectedSetting.savedKey == second)
local first = "player.texLayerEnabled"
local mirror = "unit.texture_layer.mirrorh"
Click(Result("player.texLayer3Enabled", texture, true))
Layers(false, false, true)
assert(not Result(first, texture, true)._current)
assert(not Result("player.texLayerMirrorH", mirror, true), "inactive first layer borrowed the third gate")
Click(Result("player.texLayer3Enabled", texture, true))
do
    -- A related result can fold several frames. Its title still opens the leading
    -- player's layer, but a switch must never write through an ambiguous row.
    local query = "player gradient texture layer"
    local toggle, link, _, row = Result(query, texture, true)
    local targetBefore = mw.env.MSUF_DB.target.texLayerEnabled
    assert(row.key == "uf_player" and field(row, "settingKey") == first and field(row, "prepareValue") == "1_setup")
    if row.foldMembers then
        assert(not toggle and M.Search.PaintSwitch(parent, row, query) == 0)
    else
        assert(toggle and not toggle._current)
        Click(toggle)
        Layers(true, false, false)
        Click(toggle)
    end
    assert(mw.env.MSUF_DB.target.texLayerEnabled == targetBefore)
    Layers(false, false, false)
    Click(link)
    assert(M.activeKey == "uf_editor" and M.cache.uf_editor.editorUI.inspectedSetting.savedKey == first)
    Layers(false, false, false)
    local exactSwitch, _, _, exact = Result("player texture 1", texture, true)
    assert(exact.exactQueryHit and not exact.foldMembers and exact.key == "uf_player")
    assert(field(exact, "settingKey") == first and field(exact, "prepareValue") == "1_setup")
    assert(exactSwitch and not exactSwitch._current)
    Click(exactSwitch)
    Layers(true, false, false)
    assert(mw.env.MSUF_DB.target.texLayerEnabled == targetBefore)
    assert(M.Undo())
    Drain()
    Layers(false, false, false)
    assert(mw.env.MSUF_DB.target.texLayerEnabled == targetBefore)
    assert(M.Redo())
    Drain()
    assert(mw.env.MSUF_DB.target.texLayerEnabled == targetBefore)
end
Layers(true, false, false)
Click(Result("player.texLayerMirrorH", mirror, true))
assert(Player().texLayerMirrorH and not Player().texLayer3MirrorH)
assert(M.Undo())
Drain()
assert(not Player().texLayerMirrorH)
assert(M.Redo())
Drain()
assert(Player().texLayerMirrorH and not Player().texLayer3MirrorH)

local custom = "player custom container 1"
local function Container(i) return M.AurasParts.Model.CustomContainer("player", i, true) end
local function CheckCustom(suffix, group, key, full)
    local function Value(i)
        local item = Container(i)
        return (group and item[group] or item)[key]
    end
    local old2, old3, old4 = Value(2), Value(3), Value(4)
    local toggle, caption = Result(custom, "auras.custom-container." .. suffix, full)
    local old = toggle._current
    Click(toggle)
    assert(Value(1) == not old and Value(2) == old2 and Value(3) == old3 and Value(4) == old4, suffix)
    Click(toggle)
    assert(toggle._current == old and Value(1) == old, suffix)
    Click(caption)
    local owner = M.cache[M.activeKey].editorUI.inspectedSetting
    assert(owner.savedKey == "auras3.customContainers.perUnit.player.items.1." .. (group and group .. "." or "") .. key)
end
CheckCustom("setup.enabled", nil, "enabled", true)
CheckCustom("filters.onlymine", "filters", "onlyMine", true)
CheckCustom("appearance.tooltip", "placed", "showTooltip", true)
local cancelable = "auras.custom-container.filters.cancelable"
local offered = assert(Result(custom, cancelable, true))
local filters = Container(1).filters
local original = filters.cancelable
Container(1).auraType = "DEBUFF"
Click(offered)
assert(not offered:IsShown() and filters.cancelable == original, "a stale filter bypassed the editor prerequisite")
Container(1).auraType = "BUFF"
if not mw.core.Client.IsClassic then CheckCustom("appearance.animate-new-icons", "placed", "animateNewIcons", false) end

local tooltip = "auras.custom-container.appearance.tooltip"
local function PartValues()
    local p = Player()
    return { p.texLayerEnabled, p.texLayer2Enabled, p.texLayer3Enabled,
        Container(1).enabled, Container(2).enabled, Container(3).enabled, Container(4).enabled }
end
local function CheckPart(query, suffix, unit, expected, view, part, full, switchIndex, expand)
    local button, caption, breadcrumb, rec = Result(query, suffix, full, unit, expand)
    local exact = rec.exactTarget
    assert(exact.settingKey == expected and exact.prepareValue == view, query .. " -> " .. tostring(exact.settingKey))
    assert(breadcrumb:find(M.Tr(part), 1, true) and rec.hint:find(M.Tr(part), 1, true), query .. " -> " .. breadcrumb)
    if switchIndex then
        local values = PartValues()
        assert(button and button._current == values[switchIndex], "wrong initial switch for " .. query)
        for _ = 1, 2 do
            Click(button)
            values[switchIndex] = not values[switchIndex]
            local actual = PartValues()
            for i = 1, 7 do assert(actual[i] == values[i], "wrong write for " .. query .. " at " .. i) end
        end
    end
    Click(caption)
    local ui = M.cache.uf_editor.editorUI
    assert(M.activeKey == "uf_editor" and ui.scope == unit and ui.inspectedSetting.savedKey == expected, query)
end
for _, unit in ipairs({ "target", "player" }) do
    for slot = 1, 4 do
        local key = "auras3.customContainers.perUnit." .. unit .. ".items." .. slot .. ".placed.showTooltip"
        local part = slot ~= 4 and "Custom container " .. slot or (unit == "player" and "Defensive Buffs" or "Dots on target")
        for _, full in ipairs({ false, true }) do
            CheckPart(key, tooltip, unit, key, "custom" .. slot .. "_style", part, full)
        end
    end
end
for _, query in ipairs({ "3.customContainers", "auras3.customContainers.unknown", "auras3.customContainers.perUnit.target.items.9.placed.showTooltip" }) do
    for _, rec in ipairs(api.SearchPages(query)) do
        assert(not rec.exactQueryHit, "unknown key forced an exact target: " .. query)
    end
end

for slot = 1, 3 do
    local prefix = "player.texLayer" .. (slot == 1 and "" or slot)
    local label = "Texture " .. slot
    for _, full in ipairs({ false, true }) do
        CheckPart("player " .. label .. " Height (0 = auto)", "unit.texture_layer.height", "player",
            prefix .. "Height", slot .. "_setup", label, full)
        CheckPart("Height (0 = auto) player " .. label, "unit.texture_layer.height", "player",
            prefix .. "Height", slot .. "_setup", label, full)
        CheckPart("player " .. label .. " Layer (0-30)", "unit.texture_layer.level", "player",
            prefix .. "Level", slot .. "_advanced", label, full)
    end
end
for _, slot in ipairs({ 2, 3 }) do
    local item = "auras3.customContainers.perUnit.player.items." .. slot
    for _, full in ipairs({ false, true }) do
        CheckPart("player texture " .. slot, texture, "player", "player.texLayer" .. slot .. "Enabled",
            slot .. "_setup", "Texture " .. slot, full, slot)
        CheckPart("player custom container " .. slot, "auras.custom-container.setup.enabled", "player", item .. ".enabled",
            "custom" .. slot .. "_setup", "Custom container " .. slot, full, 3 + slot)
        local layerQuery = "player custom container " .. slot .. " Layer (0-30)"
        CheckPart(layerQuery, "auras.custom-container.effect.layer", "player", item .. ".frame.layer",
            "custom" .. slot .. "_style", "Custom container " .. slot, full)
        CheckPart(layerQuery, "auras.custom-container.layout.layer", "player", item .. ".layer",
            "custom" .. slot .. "_layout", "Custom container " .. slot, full)
        CheckPart("player custom container " .. slot .. " tooltip", tooltip, "player", item .. ".placed.showTooltip",
            "custom" .. slot .. "_style", "Custom container " .. slot, full)
    end
end
for _, query in ipairs({ "player texture 2 3", "player texture 2 custom container 3", "player texture 9", "player target texture 2" }) do
    for _, rec in ipairs(api.SearchPages(query)) do
        assert(field(rec, "controlId") ~= id, "ambiguous query chose one layer: " .. query)
    end
end

for _, query in ipairs({ "player texture 2 height 3", "player texture 1 texture 2 height", "player texture 3 layer 0 31" }) do
    for _, rec in ipairs(api.SearchPages(query)) do
        assert(field(rec, "prepareKind") ~= "unitTextureLayer", "unexpected layer: " .. query)
    end
end

local function NoPart(query, full, kind, prefix)
    ShowResults(query, full)
    local function Check(rec)
        local value = field(rec, "prepareValue") or ""
        assert(field(rec, "prepareKind") ~= kind or value:sub(1, #prefix) ~= prefix, query .. " -> " .. value)
    end
    for _, rec in ipairs(M.searchResults) do
        Check(rec)
        for _, member in ipairs(rec.foldMembers or {}) do Check(member) end
    end
end
for i = 1, 4 do
    local item = Container(i)
    item.enabled, item.placed.showTooltip = true, true
end
for _, full in ipairs({ false, true }) do
    for _, query in ipairs({ "player defensive buffs custom container 2 tooltip", "player custom 2 defensive buffs tooltip",
        "target dots on target custom container 2 tooltip", "player custom container 2 custom container 3 tooltip" }) do
        NoPart(query, full, "unitAuraWorkspace", "custom")
    end
    for _, case in ipairs({ { "defensive buffs", 4 }, { "custom container 2", 2 }, { "custom container 4 defensive buffs", 4 } }) do
        local query, slot = "player " .. case[1] .. " tooltip", case[2]
        local toggle = assert(Result(query, tooltip, full))
        Click(toggle)
        for i = 1, 4 do assert(Container(i).placed.showTooltip == (i ~= slot), query .. " wrote " .. i) end
        Click(toggle)
        for i = 1, 4 do assert(Container(i).placed.showTooltip, query) end
    end
    CheckPart("target dots on target custom container 4 tooltip", tooltip, "target",
        "auras3.customContainers.perUnit.target.items.4.placed.showTooltip", "custom4_style", "Dots on target", full)
    CheckPart("player defensive buffs custom 4 tooltip", tooltip, "player",
        "auras3.customContainers.perUnit.player.items.4.placed.showTooltip", "custom4_style", "Defensive Buffs", full)
end

local function CheckScopedSwitch(query, full, unit, suffix, key, view, read)
    local toggle, title, _, row = Result(query, suffix, full, unit)
    assert(row == M.searchResults[1] and row.exactQueryHit and not row.foldMembers, query)
    assert(row.exactTarget.settingKey == key and row.exactTarget.prepareValue == view, query)
    local old = read()
    assert(toggle and toggle._current == old, query)
    Click(toggle)
    assert(read() == not old, query)
    Click(toggle)
    assert(read() == old, query)
    Click(title)
    local ui = M.cache.uf_editor.editorUI
    assert(M.activeKey == "uf_editor" and ui.scope == unit and ui.inspectedSetting.savedKey == key, query)
end
if M.SupportsUnitPage("uf_focus") then
    local model = M.AurasParts.Model
    local focus = model.CustomContainer("focus", 4, true)
    local target = model.CustomContainer("target", 4, true)
    focus.enabled, focus.placed.showTooltip, target.placed.showTooltip = true, true, true
    local function FocusTooltip()
        assert(target.placed.showTooltip and Container(4).placed.showTooltip, "changed another frame")
        return focus.placed.showTooltip
    end
    for _, full in ipairs({ false, true }) do
        CheckScopedSwitch("dots on target focus custom 4 tooltip", full, "focus", tooltip,
            "auras3.customContainers.perUnit.focus.items.4.placed.showTooltip", "custom4_style", FocusTooltip)
        NoPart("dots on target focus custom 2 tooltip", full, "unitAuraWorkspace", "custom")
        NoPart("dots on target player custom 4 tooltip", full, "unitAuraWorkspace", "custom")
        NoPart("dots on target focus target custom 4 tooltip", full, "unitAuraWorkspace", "custom")
        NoPart("dots on target focus boss custom 4 tooltip", full, "unitAuraWorkspace", "custom")
    end
end
Click(Result(second, texture, true))
local function TargetOnly()
    local p = Player()
    assert(not p.texLayerTargetOnly and not p.texLayer3TargetOnly, "changed another layer")
    return p.texLayer2TargetOnly == true
end
for _, full in ipairs({ false, true }) do
    for _, query in ipairs({ "player texture 2 current target only", "current target only player texture 2" }) do
        CheckScopedSwitch(query, full, "player", "unit.texture_layer.current_target_only", "player.texLayer2TargetOnly", "2_rules", TargetOnly)
    end
    NoPart("current target only player boss texture 2", full, "unitTextureLayer", "")
    NoPart("current target only player texture 2 texture 3", full, "unitTextureLayer", "")
    NoPart("player target texture 2", full, "unitTextureLayer", "")
    NoPart("player texture 2 target current target only", full, "unitTextureLayer", "")
    NoPart("player texture 2 custom 2 current target only", full, "unitTextureLayer", "")
end
Click(Result(second, texture, true))

for _, full in ipairs({ false, true }) do
    for _, slot in ipairs({ 2, 3 }) do
        local query, label = "player texture " .. slot .. " size", "Texture " .. slot
        local prefix = "player.texLayer" .. slot
        CheckPart(query, "unit.texture_layer.width", "player", prefix .. "Width", slot .. "_setup", label, full)
        CheckPart(query, "unit.texture_layer.height", "player", prefix .. "Height", slot .. "_setup", label, full)
        if full then CheckPart(query, texture, "player", prefix .. "Enabled", slot .. "_setup", label, true, slot, true) end
    end
    NoPart("player texture 2 3 size", full, "unitTextureLayer", "")
    local query = "player texture layer 2 size"
    CheckPart(query, "unit.texture_layer.width", "player", "player.texLayer2Width", "2_setup", "Texture 2", full)
    if full then
        CheckPart(query, "unit.texture_layer.height", "player", "player.texLayer2Height", "2_setup", "Texture 2", true)
        local toggle, _, _, folded = Result(query, texture, true, "player", true)
        assert(folded.foldMembers and not toggle, "folded texture row offered a switch")
    end
end

local pending = Result(second, texture, true)
local widgets = mw.world.widgets
assert(M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED") and not mw.env.InCombatLockdown())
MenuWorld.FireScript(pending, "OnClick", "LeftButton")
Layers(true, false, false)
widgets:SetCombat(true)
Click(pending)
Layers(true, false, false)
assert(M.Search.PaintSwitch(parent, hit, second) == 0)
widgets:SetCombat(false)
assert(not M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED"))
Click(pending)
Layers(true, true, false)

-- Search decodes new catalog rows on every open. Only stable editor rows belong to the session.
local function CheckLifetime()
    local portrait = "menu2.uf_player.unit.castbar.portrait_cast_icon"
    local castbar = "menu2.uf_player.unit.castbar.enabled"
    local specs, seen = M.EditorSpecs, setmetatable({}, { __mode = "k" })
    local stable = assert(M.cache.uf_editor.editorUI.inspectedSetting)
    local editor = assert(specs.RowAccess(stable, "player"))
    local function Close()
        M.HideSlashMenuAndMinibar(M.frame)
        Drain()
        assert(not M.frame:IsShown() and (not M.searchResults or #M.searchResults == 0))
        collectgarbage("collect")
        collectgarbage("collect")
        assert(specs.RowAccess(stable, "player") == editor, "lost a normal editor binding")
    end
    Close()
    local access = specs.RowAccess
    mw.world.widgets:SetCombat(true)
    assert(M.Search.PaintSwitch(parent, hit, second) == 0 and not parent._msuf2SearchSwitch:IsShown())
    mw.world.widgets:SetCombat(false)
    local function Visit(full)
        assert(M.Open("home") ~= false)
        Drain()
        local first, enabled
        function specs.RowAccess(setting, scope, ...)
            local entry = access(setting, scope, ...)
            if scope == "player" and (setting.control == portrait or setting.control == castbar) and entry then
                seen[setting], seen[entry] = true, true
                if setting.control == portrait then
                    assert(not first or first == entry, "repaint replaced portrait binding")
                    first = entry
                else
                    assert(not enabled or enabled == entry, "repaint replaced castbar binding")
                    enabled = entry
                end
            end
            return entry
        end
        local query = "player castbar icon"
        local suffix = "unit.castbar.portrait_cast_icon"
        local toggle, caption, path, hit = Result(query, suffix, full)
        local saved = "player.portraitCastSpellIcon"
        assert(hit.key == "uf_player" and field(hit, "settingKey") == saved)
        if hit.foldMembers then
            -- A shared title has no single-frame binding. Exercise two real switches
            -- together on the full page and the exact portrait switch in the palette.
            assert(not toggle and M.Search.PaintSwitch(parent, hit, query) == 0)
            query = full and "player castbar" or saved
            toggle, caption, path, hit = Result(query, suffix, full, "player", full)
            assert(hit.key == "uf_player" and field(hit, "settingKey") == saved)
        end
        assert(toggle and not hit.foldMembers, "missing player portrait switch")
        assert(first, "missing portrait binding")
        local castbarToggle
        if full then
            -- The second binding may be on a later page. Reveal it in the same search session.
            local view = M.cache.search._msuf2SearchView
            for _ = 1, #M.searchResults do
                if enabled or not More(view) then break end
                Drain()
            end
            castbarToggle = assert(VisibleResult(view, "unit.castbar.enabled"))
            assert(enabled, "missing castbar binding")
        end
        for _ = 1, 3 do
            if full then M.Search._Render.ShowSearchPage() else palette:Refresh(query, false) end
            Drain()
            assert(toggle:IsVisible() and toggle._current == first.get())
            if full then
                assert(castbarToggle:IsVisible() and field(castbarToggle._result, "controlId") == castbar)
                assert(castbarToggle._current == (enabled.get() == true))
            end
        end
        specs.RowAccess = access
    end
    for _, full in ipairs({ false, true, false }) do
        Visit(full)
        Close()
        assert(not next(seen), "closed search retained a transient editor binding")
    end
    assert(M.Open("home") ~= false)
    Drain()
end
CheckLifetime()

-- A frame qualifier must retain the named marker on its shared dropdowns.
local function CheckMarkerOptions()
    local errors = {}
    local function CheckChoice(unit, query, value, suffix, key, other, choice)
        if not M.SupportsUnitPage("uf_" .. unit) then return end
        local _, caption, _, row = Result(query, "unit.status.selected." .. suffix, false, unit)
        Click(caption)
        local ui = assert(M.cache.uf_editor.editorUI)
        -- The offline frame has no layout dimensions until the first editor opens.
        if not ui.columns then
            ui.body:SetSize(1250, 540)
            ui.inspectorPanel:SetSize(380, 470)
            ui:Layout()
            Drain()
        end
        local setting = assert(ui.inspectedSetting)
        local expected = unit .. "." .. key
        if ui.scope ~= unit or ui.inspectedKey ~= "status:" .. value or setting.savedKey ~= expected
            or field(row, "prepareValue") ~= value or field(row, "settingKey") ~= expected then
            errors[#errors + 1] = query .. " " .. suffix .. " opened " .. tostring(setting.savedKey) .. ", expected " .. expected
            return
        end
        local function Read(fieldName) return mw.env.MSUF_DB[unit][fieldName] end
        local saved, untouched = Read(key), Read(other)
        local widget = assert(ui.unitEditorWidgets[setting.key])
        assert(widget:IsVisible() and widget:IsEnabled() and saved ~= choice, expected)
        local button
        if suffix == "anchor" then
            for _, item in ipairs(widget.buttons) do
                if item._msuf2Value == choice then button = item break end
            end
        else
            Click(widget)
            for _, item in ipairs(mw.world.widgets.frames) do
                if item._msuf2Owner == widget and item._msuf2Value == choice and item:IsVisible() then
                    button = item
                    break
                end
            end
        end
        Click(assert(button, "missing choice for " .. expected .. ": " .. choice))
        assert(Read(key) == choice and Read(other) == untouched, "wrong write for " .. expected)
        assert(M.Undo())
        Drain()
        assert(Read(key) == saved and Read(other) == untouched, "wrong undo for " .. expected)
        assert(M.Redo())
        Drain()
        assert(Read(key) == choice and Read(other) == untouched, "wrong redo for " .. expected)
        assert(M.Undo())
        Drain()
        assert(Read(key) == saved and Read(other) == untouched, "did not restore " .. expected)
    end
    local icons = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Icons\\Classic\\"
    CheckChoice("player", "player leader", "leader", "anchor", "leaderIconAnchor", "classTextIndicatorAnchor", "BOTTOMRIGHT")
    CheckChoice("player", "player leader", "leader", "customicon", "leaderIconCustomIcon", "assistIconCustomIcon", icons .. "leader")
    CheckChoice("boss", "boss raid icon", "raidmarker", "anchor", "raidMarkerAnchor", "bossNumberIndicatorAnchor", "BOTTOMRIGHT")
    CheckChoice("boss", "boss raid icon", "raidmarker", "customicon", "raidMarkerCustomIcon", "eliteIconCustomIcon", icons .. "raid_skull")
    assert(#errors == 0, table.concat(errors, "\n"))
end
CheckMarkerOptions()

-- The title and the child switch must use the same editor row, independent of the legacy selection.
local function CheckStatus(unit, query, value, previous, full)
    if not M.SupportsUnitPage("uf_" .. unit) then return end
    local spec = M.UnitPage.FindStatusSpec(unit, value)
    local key = unit .. "." .. spec.show
    local function Conf() return mw.env.MSUF_DB[unit] end
    local saved = Conf()[spec.show]
    local expected = M.UnitPage.StatusEnabled(unit, spec)
    local other = M.UnitPage.FindStatusSpec(unit, previous).show
    local untouched = Conf()[other]
    M.unitStatusSelection = M.unitStatusSelection or {}
    M.unitStatusSelection[unit] = previous
    local toggle, caption, crumb, result = Result(query, "unit.status.selected.enabled", full, unit)
    if mw.core.Client.IsClassic and rawget(result, "foldMembers") then
        assert(not toggle and (query == "player leader" or query == "player leader icon"), "unexpected folded switch for " .. query)
        return
    end
    assert(toggle and toggle._current == expected, "wrong or missing switch for " .. query)
    assert(field(result, "settingKey") == key and field(result, "prepareValue") == value and crumb:find(spec.text, 1, true), query)
    Click(toggle)
    assert(Conf()[spec.show] == not expected and Conf()[other] == untouched and M.unitStatusSelection[unit] == previous, "wrong write for " .. query)
    assert(M.Undo())
    Drain()
    assert(Conf()[spec.show] == saved and Conf()[other] == untouched, "wrong undo for " .. query)
    assert(M.Redo())
    Drain()
    assert(Conf()[spec.show] == not expected and Conf()[other] == untouched, "wrong redo for " .. query)
    assert(M.Undo())
    Drain()
    Click(caption)
    local ui = M.cache.uf_editor.editorUI
    assert(ui.scope == unit and ui.inspectedKey == "status:" .. value and ui.inspectedSetting.savedKey == key, query)
end
CheckStatus("player", "player ghost text shown", "statusGhostText")
CheckStatus("player", "player leader", "leader", "statusGhostText", true)
CheckStatus("player", "player leader icon", "leader", "raidmarker")
CheckStatus("player", "player leader icon shown", "leader", "statusGhostText", true)
CheckStatus("player", "player assist icon", "assist", "statusGhostText", true)
CheckStatus("target", "target ghost text shown", "statusGhostText", "leader", true)
CheckStatus("focus", "focus ghost text shown", "statusGhostText", "level")
CheckStatus("pet", "pet ghost text shown", "statusGhostText", "raidmarker", true)
CheckStatus("boss", "boss level text shown", "level", "statusGhostText")
CheckStatus("boss", "boss boss number shown", "bossNumber", "raidmarker", true)
CheckStatus("boss", "boss raid icon", "raidmarker", "statusGhostText", true)
local statusId = "menu2.uf_player.unit.status.selected.enabled"
NoSwitch({ controlId = statusId })
NoSwitch({ controlId = statusId, settingKey = "player.showLeaderIcon", prepareKind = "unitStatus", prepareValue = "raidmarker" })
NoSwitch({ controlId = statusId, settingKey = "player.showLeaderIcon", prepareKind = "unitStatus", prepareValue = "missing" })

do
    local q = "player ghost text shown"
    local status, caption, _, result = Result(q, "unit.status.selected.enabled")
    local saved = Player().statusGhostTextEnabled
    Player().enabled = false
    Click(status)
    assert(not status:IsShown() and Player().statusGhostTextEnabled == saved)
    Player().enabled = true
    assert(M.Search.PaintSwitch(caption, result, q) > 0)
    mw:Fire("PLAYER_REGEN_DISABLED")
    assert(not M.frame:IsShown() and not status._result and not M.UnitEditorRows.Guard.on)
    MenuWorld.FireScript(status, "OnClick", "LeftButton")
    widgets:SetCombat(true)
    assert(M.Search.PaintSwitch(parent, result, q) == 0 and not M.Search.StaticIndex.IsDecoded())
    assert(Player().statusGhostTextEnabled == saved)
    widgets:SetCombat(false)
    mw:Fire("PLAYER_REGEN_ENABLED")
    assert(not M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED"))
    assert(M.Open("home") ~= false)
    Drain()
    Click(Result(q, "unit.status.selected.enabled", true))
    assert(Player().statusGhostTextEnabled == false)
    assert(M.Undo())
    Drain()
    assert(Player().statusGhostTextEnabled == saved)
end

-- A folded provider row (Suite: the same switch on several bars) only opens: no switch, no write.
local writes = 0
local function Switch(_, value) if value ~= nil then writes = writes + 1 end return true end
M.RegisterSearchProvider("fold-switch-test", function()
    return { { pageKey = "opt_bars", kind = "toggle", label = "Zorbquix glow", foldKey = "zorbquix", foldName = "Bar 1",
        searchSwitch = Switch }, { pageKey = "opt_bars", kind = "toggle", label = "Zorbquix glow", foldKey = "zorbquix",
        foldName = "Bar 2", hint = "Bar 2", searchSwitch = Switch } }
end)
api.GetSearchRecords()
Drain()
local folded = api.SearchPages("zorbquix glow")[1]
assert(folded and rawget(folded, "foldMembers"), "two provider rows with one fold key did not fold")
assert(M.Search.PaintSwitch(parent, folded, "zorbquix glow") == 0 and writes == 0, "a folded provider row offered a switch")
M.RegisterSearchProvider("fold-switch-test", nil)
print("search_unit_switch_smoke " .. flavor .. ": " .. row.label .. " (" .. key .. ") switched from the result list")
