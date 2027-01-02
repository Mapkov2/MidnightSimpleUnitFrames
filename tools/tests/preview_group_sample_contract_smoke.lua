-- preview_group_sample_contract_smoke.lua <repoRoot> <flavor> [budget|portrait|status|inheritance] [baselineDir]
-- A scene repaint must retain what Options requested, without Options repainting its regions.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, mode = arg[2] or "Mainline", arg[3]
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
if flavor == "Forever" and not mode then
    local function CheckRaidSize(enabled)
        local menu = MenuWorld.Open(root, flavor, { page = "home", locale = "enUS", clientScriptBindings = true,
            nativeButtonLifecycle = true, tocMetadata = true, beforeCore = MenuWorld.InstallNativeUnitInputs })
        local M = menu.M
        local function Settle()
            for _ = 1, 50 do
                if #menu.world.widgets.timers == 0 then return end
                menu:RunTimers(500)
            end
            error("raid size search did not settle")
        end
        Settle()
        assert(M.activeKey == "home" and not M.cache.gf_editor)
        M.GroupPage.Conf("raid").enabled = enabled
        local box
        for click = 1, 2 do
            M.Search._CoreAPI.OpenSearchResults("raid debuff size")
            Settle()
            local row = assert(M.cache.search._msuf2SearchView.rows[1])
            assert(row.rec.exactTarget.prepareValue == "raid_debuff_layout" and row.button:IsVisible())
            if click == 1 then assert(not M.cache.gf_editor) end
            MenuWorld.FireScript(row.button, "OnClick", "LeftButton")
            local ui = assert(M.cache.gf_editor.editorUI)
            ui.body:SetSize(1250, 540)
            ui.inspectorPanel:SetSize(380, 470)
            ui.listScroll:SetSize(220, 470)
            ui:Layout()
            Settle()
            local setting = assert(ui.inspectedSetting)
            assert(ui.scope == "raid" and ui.inspectedKey == "Debuffs" and setting.savedKey == "gf_raid.auras.debuff.size")
            local slider = assert(ui.unitEditorWidgets[setting.key])
            assert(slider:IsVisible() and slider:IsEnabled() == enabled and slider:GetValue() == 18)
            box = box or assert(ui.groupBox)
            local bar = assert(box._msuf2SelectionBar)
            assert(ui.groupBox == box and box._selectedHandle == box._handles.debuff and bar.axisX:IsShown() and bar.axisY:IsShown())
            assert(bar.axisSize:IsShown() and tonumber(bar.editSize:GetText()) == slider:GetValue(),
                "raid debuff preview size missing or stale on click " .. click)
            assert(bar.editSize:IsEnabled() == enabled and bar.axisSize.plusButton:IsEnabled() == enabled)
        end
        if enabled then
            local bar = box._msuf2SelectionBar
            MenuWorld.FireScript(bar.axisSize.plusButton, "OnClick", "LeftButton")
            Settle()
            assert(box._msuf2AuraSize.get() == 19 and tonumber(bar.editSize:GetText()) == 19)
        end
    end
    CheckRaidSize(true)
    CheckRaidSize(false)
end
local mw = MenuWorld.Open(root, flavor, { page = "gf_layout", beforeCore = function(world)
    -- Native texture/atlas setters replace each other; the permissive shared stubs retain both.
    if flavor == "Forever" then
        world.env.C_UnitAuras = rawget(world.env, "C_UnitAuras") or {}
        world.env.C_UnitAuras.GetUnitAuras = function() return {} end
    end
    local methods = world.widgets.Methods
    function methods:SetTexture(texture) self.texture, self.atlas = texture, nil end
    function methods:SetAtlas(atlas) self.atlas, self.texture = atlas, atlas and ("atlas:" .. atlas) end
    function methods:SetUnit(unit) self.modelUnit = unit end
    world.env.CLASS_ICON_TCOORDS = {}
    for i, class in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
        "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }) do
        world.env.CLASS_ICON_TCOORDS[class] = { (i - 1) / 13, i / 13, 0, 1 }
    end
    -- Optional causal replay of the two original owners; every other graph file stays current.
    if not arg[4] then return end
    local load = world.LoadFile
    function world:LoadFile(path, addon, namespace)
        local name = path:match("([^/\\]+)$")
        local replay = mode == "inheritance" and name == "MSUF_Menu2_Preview_Scenes.lua"
            or mode ~= "inheritance" and (name == "MSUF_UF_Group_Preview.lua" or name == "MSUF_Menu2_GroupPreview_Render.lua")
        if replay then
            local chunk = assert(loadfile(arg[4] .. "/" .. name))
            setfenv(chunk, self.env)
            local ok, message = pcall(chunk, addon, namespace)
            return ok, message
        end
        return load(self, path, addon, namespace)
    end
end, beforeOptions = function(world)
    world.core.Require("MSUF_EnsureDB", "preview sample test")(true)
    world.env.SetPortraitTexture = function(texture) texture:SetTexture("sample-player-bust") end

end })
local M, env = mw.M, mw.env
local conf = mw.core.GF.GetConf("party")
    conf.enabled, conf.portraitMode, conf.portraitRender = true, "LEFT", "2D"
    for _, key in ipairs({ "levelText", "roleIcon", "raidMarker", "leaderIcon", "assistIcon", "readyCheckIcon",
        "summonIcon", "resurrectIcon", "pvpIcon", "phaseIcon", "statusText", "statusGhostText", "statusAFKText",
        "statusAFKTimerText", "statusDNDText", "showGroupNumber" }) do conf[key] = true end
    mw.core.GF.InvalidateCompiledSpecs("party")
M.gfScope = "party"
if mode == "budget" then
    -- Preserve the measured scene: Current mode and no displayed PvP example.
    -- Preview status examples separately covers All and configured PvP outside
    -- live context. The original VM/call limits below stay unchanged.
    M.gfStatusPreviewMode = "current"
    conf.pvpIcon = false
    mw.core.GF.InvalidateCompiledSpecs("party")
end
local box = M.GroupPreview.CreateNative(env.UIParent, { width = 760, key = "gf_layout" })
box:Show()
box._stage:SetSize(600, 220)
box:Refresh("SETTINGS")
local frame = assert(box._msufGFRenderState.mock._cell)
local rootScene = assert(box._scene)
local group = assert(rootScene.groups.party)
if mode == "budget" then
    box._animationEnabled, box._animationElapsed = true, 0.5
    box:Refresh("SETTINGS")
    for _ = 1, 4 do assert(box:RefreshAnimation()) end
    local instructions, calls = 0, 0
    debug.sethook(function(event)
        if event == "count" then instructions = instructions + 1
        elseif event == "call" and debug.getinfo(2, "S").what ~= "C" then calls = calls + 1 end
    end, "c", 1)
    for _ = 1, 3 do assert(box:RefreshAnimation()) end
    debug.sethook()
    -- Original owners on the identical scene: 45,152 VM instructions and 2,836 Lua calls per tick.
    assert(instructions <= 45152 * 3, "group animation instruction budget regressed")
    assert(calls <= 2836 * 3, "group animation call budget regressed")
    print(string.format("preview_group_sample_contract budget %s: %.0f VM/tick, %.0f Lua calls/tick", flavor,
        instructions / 3, calls / 3))
    return
end
local fields = { "roleIcon", "leaderIcon", "assistIcon", "raidTargetIcon", "readyCheckIcon", "summonIcon",
    "incomingResIndicatorIcon", "pvpIndicatorIcon", "phaseIcon", "raidGroupNameText", "levelText",
    "_msufScene_statusText", "_msufScene_statusGhostText", "_msufScene_statusAFKText", "_msufScene_statusDNDText",
    "statusAFKTimerText" }
local function Snapshot(region)
    return { shown = region:IsShown(), texture = region.GetTexture and region:GetTexture(), atlas = region.GetAtlas and region:GetAtlas(),
        text = region.GetText and region:GetText(), coords = region.GetTexCoord and { region:GetTexCoord() } }
end
local expected = {}
for _, field in ipairs(fields) do if frame[field] then expected[field] = Snapshot(frame[field]) end end
local portrait = assert(frame.portrait)
local texture, portraitState = portrait:GetTexture(), Snapshot(portrait)
assert(frame.MSUFSpec.portrait and frame.MSUFSpec.portrait.enabled, "private menu spec lost inherited portrait configuration")
assert(texture == "sample-player-bust", "menu scene lost the configured native portrait")
M.PreviewHelpers.RestoreGroupSceneHandles(box, true)
group.sample.class = group.sample.class == "MAGE" and "ROGUE" or "MAGE"
group:RefreshData()
group:Refresh({ immediate = true })
if mode ~= "status" then
    assert(portrait:GetTexture() == texture, "scene repaint discarded the owner's portrait sample")
    local coords = { portrait:GetTexCoord() }
    for i, value in ipairs(portraitState.coords) do assert(coords[i] == value, "portrait coordinates changed on scene repaint") end
end
if mode ~= "portrait" then
    for field, state in pairs(expected) do
        local actual = Snapshot(assert(frame[field]))
        assert(actual.shown == state.shown, field .. " visibility changed on scene repaint")
        assert(actual.texture == state.texture, field .. " texture changed on scene repaint")
        assert(actual.text == state.text, field .. " text changed on scene repaint")
        for i, value in ipairs(state.coords or {}) do assert(actual.coords[i] == value, field .. " coordinates changed on scene repaint") end
    end
end
-- Sample and layer changes must be consumed by the scene even without an Options refresh.
if mode == nil then
    local sample = assert(group.sample)
    assert(sample.portrait and sample.statusRegions, "missing explicit scene sample contract")
    -- The renderer may move/adopt these visuals, but only the engine may paint them.
    for _, field in ipairs(fields) do
        local region = frame[field]
        if region then
            for _, method in ipairs({ "SetText", "SetTexture", "SetTexCoord", "SetShown" }) do
                local native = region[method]
                if native then region[method] = function(self, ...)
                    local source = debug.getinfo(2, "S").source
                    assert(not source:find("MSUF_Menu2_GroupPreview_Render.lua", 1, true), "Options repainted " .. field)
                    return native(self, ...)
                end end
            end
        end
    end
    for _, field in ipairs({ "portrait", "MSUFPortraitHolder" }) do
        local region = frame[field]
        for _, method in ipairs({ "SetTexture", "SetTexCoord", "SetShown" }) do
            local native = region[method]
            region[method] = function(self, ...)
                local source = debug.getinfo(2, "S").source
                assert(not source:find("MSUF_Menu2_GroupPreview_Render.lua", 1, true), "Options repainted " .. field)
                return native(self, ...)
            end
        end
    end
    box:Refresh("SETTINGS")
    sample.portrait.texture = "replacement-bust"
    group:RefreshData()
    assert(portrait:GetTexture() == "replacement-bust", "changed portrait sample was ignored")
    group:SetLayerFilter({ portrait = false, status = false })
    assert(not frame.MSUFPortraitHolder:IsShown(), "portrait layer ignored")
    for _, field in ipairs(fields) do if frame[field] then assert(not frame[field]:IsShown(), field .. " status layer ignored") end end
    group:SetLayerFilter({})
    assert(frame.MSUFPortraitHolder:IsShown(), "portrait did not restore")
    rootScene:Deactivate()
    assert(not group:IsActive(), "closed scene stayed active")
    rootScene:Activate()
    assert(portrait:GetTexture() == "replacement-bust", "reopen discarded sample")
    -- Cast, class and native portrait transitions reuse the same engine texture.
    sample.portrait.texture, sample.portrait.l, sample.portrait.r = "cast-spell", 0.08, 0.92
    sample.portrait.t, sample.portrait.b = 0.08, 0.92
    rootScene:SetClock(0.8)
    assert(portrait:GetTexture() == "cast-spell", "clock repaint lost cast icon")
    local l, r = portrait:GetTexCoord()
    assert(l == 0.08 and r == 0.92, "cast icon crop was lost")
    sample.portrait.texture = nil
    group:Refresh({ immediate = true })
    assert(portrait:GetTexture() ~= "cast-spell", "class portrait retained cast icon")
    sample.portrait.texture = "native-return"
    sample.portrait.l, sample.portrait.r, sample.portrait.t, sample.portrait.b = 0, 1, 0, 1
    group:RefreshData()
    assert(portrait:GetTexture() == "native-return", "native portrait did not restore")
    conf.portraitRender, conf.portraitCastSpellIcon = "CLASS", true
    mw.core.GF.InvalidateCompiledSpecs("party")
    box._animationEnabled, box._animationElapsed = true, 0.4
    box:Refresh("SETTINGS")
    local cast = assert(group.sample.portrait.texture, "fixture has no cast icon")
    assert(frame.MSUFSpec.portrait.render == "CLASS" and frame._msufPortraitRuntimeCfg.render == "2D",
        "cast example did not use a private portrait view")
    assert(portrait:GetTexture() == cast and conf.portraitRender == "CLASS", "CLASS cast sample changed saved configuration")
    assert(frame._msufPortraitRuntimeCfg.panOffsetX == 0 and frame._msufPortraitRuntimeCfg.panOffsetY == 0,
        "CLASS cast sample changed image geometry")
    box._animationElapsed = 4.7
    assert(box:RefreshAnimation())
    assert(portrait:GetTexture() == group.sample.portrait.texture, "animated CLASS cast icon drifted")
    box._animationEnabled = nil
    box:Refresh("SETTINGS")
    assert(frame._msufPortraitRuntimeCfg.render == "CLASS" and portrait:GetTexture() ~= cast,
        "CLASS art did not restore after animation stopped")
    conf.portraitRender = "3D"
    mw.core.GF.InvalidateCompiledSpecs("party")
    box:Refresh("SETTINGS")
    local model = assert(frame.MSUFPortraitHolder.model3D, "3D preview model was not created")
    assert(model:IsShown() and model.modelUnit == "player", "idle party sample lost its 3D model")
    box._animationEnabled, box._animationElapsed = true, 0.4
    box:Refresh("SETTINGS")
    local castTexture = assert(group.sample.portrait.texture, "3D sample has no cast texture")
    assert(group.sample.portrait.castSpellIcon and portrait:IsShown() and portrait:GetTexture() == castTexture
        and not model:IsShown() and conf.portraitRender == "3D", "3D party sample hid its cast icon")
    box._animationElapsed = 4.7
    assert(box:RefreshAnimation() and portrait:GetTexture() == group.sample.portrait.texture,
        "animated 3D cast sample stopped following its spell")
    box._animationEnabled = nil
    box:Refresh("SETTINGS")
    assert(model:IsShown() and not portrait:IsShown() and frame.MSUFSpec.portrait.render == "3D",
        "the 3D model did not return after the party cast sample")
    -- A hidden player must not leak into the sample through the model
    -- fallback, level text or the live event driver.
    local calls = 0
    mw.core.UFPreview.LiveUnitData = function()
        calls = calls + 1
        return { name = "OwnName", class = "ROGUE", hp = .97 }
    end
    env.UnitLevel = function() return 49 end
    conf.showPlayer = false
    box:Refresh("SETTINGS")
    assert(not model:IsShown() and portrait:IsShown() and conf.portraitRender == "3D", "hidden player's model still visible")
    assert(not box._msuf2LiveShown.name and calls == 0, "recorded a hidden live identity")
    local driver = box._msufGFLiveStateDriver
    driver:GetScript("OnEvent")(driver, "UNIT_HEALTH", "player")
    driver:GetScript("OnEvent")(driver, "UNIT_NAME_UPDATE", "player")
    assert(calls == 0 and not box._msufGFRefreshQueued, "hidden player queued a refresh")
    conf.showPlayer = true
    box:Refresh("SETTINGS")
    assert(model:IsShown() and box._msuf2LiveShown.name == "OwnName", "live sample not restored")
end
if flavor == "Mainline" and mode == nil then
    local spec = "RestorationDruid"
    conf.ciEnabled, conf.ciSlotTL = true, "custom"
    conf.ciCustomTL = { spells = "774", filter = "HELPFUL|PLAYER", mode = "present" }
    conf.spellIndicators = { enabled = true, spec = spec, specs = { [spec] = {
        Rejuvenation = { enabled = true, placed = { type = "icon", anchor = "CENTER", x = 0, y = 0, size = 18 } },
        Regrowth = { enabled = true, placed = { type = "icon", anchor = "CENTER", x = 25, y = 0, size = 18 } },
    } } }
    mw.core.MSUF_Auras3.EnsureDB().enabled = true
    mw.core.GF.InvalidateCompiledSpecs("party")
    M.GroupPage.SetCurrentSpellAura("party", "Rejuvenation", spec)
    M.gfPreviewAllSpecSpellIcons = {}
    box.layerVisibility.si = true
    local function CheckSpells(all)
        M.gfPreviewAllSpecSpellIcons.party = all or nil
        box:Refresh("SETTINGS")
        local corner, selected, other
        for _, slot in ipairs(box._msufGFScene.scene.engineConfig.spellIndicators.slots) do
            if slot.itemKey == "corner:TL" then corner = slot end
        end
        assert(corner, "custom corner missing from the compiled preview")
        for _, handle in ipairs(M.PreviewSelectionBar.PlacedHandles(box)) do
            local item = handle._cfgSpellItem
            assert(handle._msufSpellIndicatorPlaced ~= corner, "custom corner became a selectable spell")
            if item and item.specKey == spec then
                if item.auraName == "Rejuvenation" then selected = handle end
                if item.auraName == "Regrowth" then other = handle end
            end
        end
        assert(selected and (other ~= nil) == all, "wrong regular spells in preview Tab order")
        return selected
    end
    CheckSpells(false)
    local spell = CheckSpells(true)
    assert(box:NudgeHandleExact(spell._key, 1, 0))
    assert(conf.spellIndicators.specs[spec].Rejuvenation.placed.x == 1, "spell nudge was not saved")
    CheckSpells(false)
end
if flavor == "Forever" and mode == nil then
    local layers, mock = mw.core.UF.Layers, box._mock
    conf.buffCoverageEnabled = true
    local function CheckCoverage(layer)
        box:Refresh("SETTINGS")
        local holder = assert(mock._msufBuffCoverage, "missing buff coverage preview")
        local level = holder:GetFrameLevel()
        assert(holder:IsShown() and level > mock._cell.hpBar:GetFrameLevel(), "buff icons below the health bar")
        assert(level == mock:GetFrameLevel() + layers.ElementLevel(layer, 7, 8), "wrong preview band at layer " .. layer)
        assert(layers.StatusLevel({}, layer) == layers.ElementLevel(layer, 7, 8), "live status band changed")
    end
    assert(layers.StatusLevel({ _msufPreviewLevelBase = 600 }, 6) == 800, "embedded status band ignored")
    assert(layers.StatusLevel(4, 6) == 300, "numeric frame level changed live status order")
    CheckCoverage(6)
    for _, layer in ipairs({ 0, 5, 30, 6 }) do
        conf.buffCoverageLayer = layer
        CheckCoverage(layer)
    end
    box:SetFrameLevel(box:GetFrameLevel() + 15)
    CheckCoverage(6)
    conf.buffCoverageEnabled = false
    box:Refresh("SETTINGS")
    assert(not mock._msufBuffCoverage:IsShown(), "buff coverage survived disable")
end
if mode == nil and (flavor == "Mainline" or flavor == "Forever") then
    -- Exercise the live inspector and keyboard path apart from the sample-only scene above.
    local editor = MenuWorld.Open(root, flavor, { keepFlush = true })
    local gf, menu, input = editor.core.GF, editor.M, editor.env
    input.GetCurrentKeyBoardFocus = function() return nil end
    local function Up() return false end
    input.IsShiftKeyDown, input.IsControlKeyDown, input.IsAltKeyDown = Up, Up, Up
    gf.EnsureDB()
    gf.GetConf("party").enabled = true
    gf.InvalidateCompiledSpecs("party")
    local ui = assert(menu.GroupEditor.Open("party"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    editor:RunTimers()
    assert(ui:SelectPart("Spell indicators", true, nil, "all"))
    editor:RunTimers()
    local preview, part = ui.groupBox, ui.partByKey["Spell indicators"]
    preview._stage:SetSize(600, 220)
    assert(ui.mod.adapter.SetPresence(part, "party", true))
    ui:RefreshSelection()
    editor:RunTimers()
    local function Choose(path, value)
        for _, row in ipairs(part.settings) do
            if row.control == "menu2.gf_auras.group.spell." .. path then
                assert(ui:Reveal("party", "Spell indicators", row))
                editor:RunTimers()
                local widget = assert(ui.unitEditorWidgets[row.key])
                assert(widget:IsVisible() and widget._msuf2Enabled ~= false)
                widget:SetValue(value)
                widget._msuf2OnValueChanged(value)
                ui:RefreshSelection()
                editor:RunTimers()
                return
            end
        end
        error("missing spell setting " .. path)
    end
    local spec = flavor == "Forever" and "ClassicDruid" or "RestorationDruid"
    Choose("spec", spec)
    local key = assert(preview:GetScript("OnKeyDown"))
    local function Saved()
        return gf.GetConf("party").spellIndicators.specs[spec].Rejuvenation
    end
    local function TabToSpell()
        for i = 1, #preview._handleList + 1 do
            key(preview, "TAB")
            editor:RunTimers()
            local handle = preview._selectedHandle
            local item = handle and handle._cfgSpellItem
            if item and item.specKey == spec and item.auraName == "Rejuvenation" then return handle end
        end
    end
    Choose("selected.frame.type", "border")
    Choose("selected.placed.type", "none")
    local scene = preview._msufGFScene.scene
    assert(scene.selectedSpellSpecKey == spec and scene.selectedSpellAuraName == "Rejuvenation"
        and not scene.previewAllSpecSpellIcons)
    local visual = assert(scene.mock._cell._msufGFSpellIndicatorPreviews[1])
    assert(Saved().placed == false and Saved().frame.type == "border")
    assert(not visual:IsShown() and visual._frameEffectOwner:IsShown(), "missing frame-only border")
    local stop = TabToSpell()
    if stop then key(preview, "RIGHT") end
    assert(Saved().placed == false, "Tab then Right recreated the disabled Rejuvenation icon")
    assert(not stop, "frame-only Rejuvenation has a Tab stop")
    Choose("selected.placed.type", "icon")
    assert(TabToSpell(), "visible Rejuvenation is unreachable by Tab")
    local placed = Saved().placed
    local x = placed.x or 0
    key(preview, "RIGHT")
    editor:RunTimers()
    assert(Saved().placed == placed and placed.type == "icon" and placed.x == x + 1,
        "Right did not move the existing Rejuvenation icon")
    Choose("selected.placed.type", "none")
    assert(Saved().placed == false and not TabToSpell(), "previously selected icon remained interactive")
end
-- Exercise the Colors page through the same tab buttons as the user.
if mode == nil then
    local menu = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true,
        nativeButtonLifecycle = true, tocMetadata = true, beforeCore = MenuWorld.InstallNativeUnitInputs })
    local colors, core = menu.M, menu.core
    local function Settle()
        for _ = 1, 50 do
            if #menu.world.widgets.timers == 0 then return end
            menu:RunTimers(500)
        end
        error("Colors preview did not settle")
    end
    local function Upvalue(fn, key)
        for i = 1, 60 do
            local name, value = debug.getupvalue(fn, i)
            if name == key then return value end
            if not name then break end
        end
        error("missing " .. key)
    end
    core.FirstLoad6:Dismiss("existing_installation")
    assert(menu:OpenNativePage("opt_colors") ~= false)
    Settle()
    local previous = colors.colorsPainterCategory
    local painter = Upvalue(colors.ColorsSetPainterCategory, "state")
    local tabs = {}
    for _, button in ipairs(painter.categoryBar.buttons) do tabs[button._msuf2Value] = button end
    local function Visible(frame)
        -- The widget fixture's IsVisible does not check every ancestor.
        if not frame then return false end
        while frame do
            if not frame:IsShown() then return false end
            frame = frame:GetParent()
        end
        return true
    end
    local function CheckTab(key)
        local cast = key == "cast"
        assert(painter.categoryBar:GetValue() == key and tabs[key]._msuf2Active, "wrong Colors tab: " .. key)
        assert(Visible(painter.castBox) == cast and Visible(painter.groupBox) ~= cast, "wrong Colors preview: " .. key)
        local sections = colors.cache.opt_colors.sections
        for _, id in ipairs({ "colors_group_frames", "colors_group_frames_background", "colors_group_frames_state",
            "colors_group_frames_highlights", "colors_group_frames_healer_mana", "colors_castbar", "colors_castbar_text" }) do
            local isCast = id == "colors_castbar" or id == "colors_castbar_text"
            local section = sections[id]
            local shown = section ~= nil and Visible(section._msuf2CollapsibleEntry.header)
            assert(shown == (isCast == cast), key .. " has wrong accordion visibility for " .. id)
        end
    end
    -- Check the first lazy build as well as a return to the cached category.
    for _, key in ipairs({ "group", "cast", "group", "cast" }) do
        tabs[key]:Click("LeftButton")
        CheckTab(key)
        Settle()
        CheckTab(key)
    end
    -- The Resources sample must stay inside its button when the player's bar sits below health.
    colors.ColorsSetPainterCategory("resources")
    Settle()
    local strip = assert(painter.resourcesStrip)
    local row = strip:GetChildren()
    local surface = Upvalue(strip.Update, "powerSurface")
    -- Resolve the actual anchors in button coordinates. The stub stores points, not screen rectangles.
    local function Edge(point, height)
        if point:find("TOP") then return 0 end
        if point:find("BOTTOM") then return height end
        return height / 2
    end
    local function Top(region)
        if region == row then return 0 end
        local point, relative, anchor, _, y = region:GetPoint()
        assert(region:GetScale() == 1)
        return Top(relative) + Edge(anchor, relative:GetHeight()) - y - Edge(point, region:GetHeight())
    end
    local player = menu.env.MSUF_DB.player
    local saved, detached = player.embedPowerBarIntoHealth, player.powerBarDetached
    player.powerBarDetached = false
    for _, embedded in ipairs({ true, false }) do
        player.embedPowerBarIntoHealth = embedded
        core.UF.Config.Refresh()
        colors.ColorPainter.RefreshResourcesStrip()
        local unit = assert(surface.scene.frame)
        local bar, host = assert(unit.targetPowerBar), unit:GetParent()
        local origin, parent, corner, x = host:GetPoint()
        local center, reference, pivot, dx = unit:GetPoint()
        assert(origin == "TOPLEFT" and parent == row and corner == "TOPLEFT")
        assert(center == "CENTER" and reference == host and pivot == "CENTER" and dx == 0)
        assert(unit:GetWidth() == host:GetWidth() and x >= 0 and x + unit:GetWidth() <= row:GetWidth())
        for i, side in ipairs({ "LEFT", "RIGHT" }) do
            local point, anchor, edge, offset = bar:GetPoint(i)
            assert(anchor == unit and point:find(side) and edge:find(side) and offset == 0)
        end
        local top = Top(bar)
        assert(row:IsVisible() and row:GetScript("OnClick") and bar:IsShown()
            and top >= 0 and top + bar:GetHeight() <= row:GetHeight(),
            "Power color sample escapes its button with Embed into health = " .. tostring(embedded))
        assert(player.embedPowerBarIntoHealth == embedded, "Power color sample changed the player setting")
    end
    player.embedPowerBarIntoHealth, player.powerBarDetached = saved, detached
    core.UF.Config.Refresh()
    colors.ColorsSetPainterCategory(previous)
    Settle()
end
if not mode and (flavor == "Mainline" or flavor == "Forever") then
    local GF = mw.core.GF
    local spec = flavor == "Forever" and "ClassicDruid" or "RestorationDruid"
    local placed = { type = "bar", size = 24, barWidth = 8, anchor = "TOPLEFT", x = 0, y = 0 }
    local entry = { enabled = true, onlyOwn = true, placed = placed }
    conf.spellIndicators = { enabled = true, spec = spec, specs = { [spec] = { Rejuvenation = entry } } }
    GF.InvalidateCompiledSpecs("party")
    local ctx = { width = 760, key = "gf_layout" }
    local editor = M.GroupPreview.CreateNative(env.UIParent, ctx, { smartEditor = true })
    M.GroupPreview.RegisterNative(editor, ctx)
    editor:Show()
    editor._stage:SetSize(600, 220)
    editor._manualZoom = 1
    local cx, cy
    env.GetCursorPosition = function() return cx, cy end
    local function Drop(scale, width, anchor, drawnWidth)
        conf.spellIndicators.iconScale, placed.barWidth = scale, width
        GF.InvalidateCompiledSpecs("party")
        GF.SpellIndicators.InvalidateRuntimeCaches()
        editor:Refresh("SETTINGS")
        local mock = editor._mock
        assert(editor._mockScale == 1 and mock:GetWidth() == mock._cell:GetWidth())
        local right = anchor == "TOPRIGHT"
        local x, y = right and mock:GetWidth() - 10 or 10, mock:GetHeight() - 6
        cx, cy = (mock:GetLeft() + x) * mock:GetEffectiveScale(), (mock:GetBottom() + y) * mock:GetEffectiveScale()
        assert(M.GroupPreview.DropSpellIndicatorAtCursor(spec, "Rejuvenation"))
        mw:RunTimers()
        editor:Refresh("SETTINGS")
        local visual = assert(mock._cell._msufGFSpellIndicatorPreviews[1])
        local _, handle = visual:GetPoint(1)
        assert(visual:IsShown() and handle._msufEngineVisual == visual and handle._cfgSpellItem.auraName == "Rejuvenation")
        local point = handle._msufEngineGeometry.points[1]
        assert(point[1] == anchor and point[2] == mock._cell and point[3] == anchor and placed.anchor == anchor)
        assert(point[4] == placed.x and point[5] == placed.y and placed.barWidth == width and visual:GetWidth() == drawnWidth)
        local centerX = point[4] + (right and mock:GetWidth() - drawnWidth / 2 or drawnWidth / 2)
        assert(centerX == x and point[5] + mock:GetHeight() - visual:GetHeight() / 2 == y,
            "dropped spell bar missed cursor at " .. anchor .. " width " .. width .. " scale " .. scale)
    end
    Drop(200, 54, "TOPLEFT", 108)
    Drop(200, 24, "TOPLEFT", 48)
    Drop(200, 8, "TOPLEFT", 48)
    Drop(100, 8, "TOPLEFT", 24)
    Drop(200, 8, "TOPRIGHT", 48)
end
if mw.core.Client.IsClassic and mode == nil then
    local function item(id, name, anchor)
        return { specKey = "ClassicDruid", auraName = name, includeSpellIDs = { [id] = true },
            enabled = true, icon = id, placed = { type = "icon", size = 22, anchor = anchor } }
    end
    local a, b = item(774, "Rejuvenation", "TOPLEFT"), item(8936, "Regrowth", "TOPRIGHT")
    frame.MSUFSpec.spellIndicators = { enabled = true, items = { a, b } }
    frame.MSUFSpec.cornerIndicators = { enabled = true, customSlots = { item(1126, "Mark", "BOTTOMLEFT") } }
    mw.core.MSUF_Auras3.BumpRuntimeConfig()
    local inputs = { S = { GF_AURA_MOCK_ICON_IDS = { buff = { 774 } } }, selectedSpellSpecKey = a.specKey }
    local scene = {}
    local function selectSpell(selected, all, first, second)
        inputs.selectedSpellAuraName, inputs.previewAllSpecSpellIcons = selected.auraName, all
        local lanes = M.PreviewHelpers.PrepareGroupSceneSamples(frame, scene, inputs).lanes
        mw.core.GF.PreviewSpellIndicators(frame, "party", nil, "player", scene, group.sample)
        local pool = frame._msufGFSpellIndicatorPreviews
        assert(pool[1]:IsShown() and pool[1]._texture:GetTexture() == (first and a.icon or b.icon)
            and pool[2]:IsShown() == all and (not all or pool[2]._texture:GetTexture() == b.icon),
            "Classic indicator artwork did not follow selection or Preview all spells")
        assert(lanes.spellIndicator1.enabled == first and lanes.spellIndicator2.enabled == second,
            "Classic indicator preview did not follow selection or Preview all spells")
        assert(lanes.cornerIndicator1.enabled, "spell selection hid the independent corner indicator")
        assert(a.enabled and b.enabled, "preview wrote the saved selection")
    end
    selectSpell(a, true, true, true)
    selectSpell(a, false, true, false)
    selectSpell(b, false, false, true)
    selectSpell(b, true, true, true)
    -- Classic spell lanes identify their source by index even without a spec key.
    b.specKey = nil
    mw.core.MSUF_Auras3.BumpRuntimeConfig()
    selectSpell(a, false, true, false)
    selectSpell(a, true, true, true)
end
-- The editor preview shows the colours the live frames show. UnitClass takes no nil unit, as in the client.
if mode == nil then
    local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local powerType, powerToken = 0, "MANA"
    local menu = MenuWorld.Open(root, flavor, { page = "gf_layout", beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        local e = world.env
        local mana, rage, energy = { r = 0, g = 0, b = 1 }, { r = 1, g = 0, b = 0 }, { r = 1, g = 1, b = 0 }
        e.PowerBarColor = { MANA = mana, [0] = mana, RAGE = rage, [1] = rage, ENERGY = energy, [3] = energy }
        e.UnitPowerType = function() return powerType, powerToken end
        e.issecretvalue = Secrets.IsSecret
        e.UnitExists = function(unit) return unit == "player" end
        e.UnitClass = function(unit)
            assert(type(unit) == "string", "UnitClass was asked without a unit")
            if unit == "player" then return "Rogue", "ROGUE", 4 end
        end
        local curves = e.C_CurveUtil
        local function Ignore() end
        e.C_CurveUtil = setmetatable({ CreateColorCurve = function()
            return { SetType = Ignore, ClearPoints = Ignore, AddPoint = Ignore,
                EvaluateUnpacked = function(_, x) return 1 - x, x, 0, 1 end }
        end }, { __index = curves })
        if flavor == "Forever" then
            e.C_UnitAuras = rawget(e, "C_UnitAuras") or {}
            e.C_UnitAuras.GetUnitAuras = function() return {} end
        end
        -- The opponent frames below need their real names and, later, an opponent that is there.
        MenuWorld.ApplyCoreTocMetadata(world)
        local exists = e.UnitExists
        e.UnitExists = function(unit) return unit == world.arrived or exists(unit) end
    end, beforeOptions = function(world) world.core.Require("MSUF_EnsureDB", "preview colour test")(true) end })
    local menu2, core, general = menu.M, menu.core, menu.env.MSUF_DB.general
    local gf, config = core.GF, core.UF.Config
    local function Same(r, g, b, x, y, z)
        return math.abs(r - x) < 1e-6 and math.abs(g - y) < 1e-6 and math.abs(b - z) < 1e-6
    end
    for _, kind in ipairs({ "party", "raid", core.Client.SupportsGroupKind("mythicraid") and "mythicraid" or nil }) do
        local group = gf.GetConf(kind)
        group.enabled, group.powerBarEnabled, group.hpBgAlpha = true, true, 0.4
        group.powerShowTank, group.powerShowHealer, group.powerShowDamager = true, true, true
        menu2.gfScope = kind
        local preview = menu2.GroupPreview.CreateNative(menu.env.UIParent, { width = 760, key = "gf_layout" })
        preview:Show()
        preview._stage:SetSize(600, 220)
        local function Draw()
            config.Refresh()
            gf.InvalidateCompiledSpecs(kind)
            preview:Refresh("SETTINGS")
            return preview._mock._cell
        end
        for _, fill in ipairs({ "full", "missing" }) do
            general.barBgFillMode, group.barBgFillMode = fill, fill
            local cell = Draw()
            local _, _, _, alpha = cell.hpBarBG:GetVertexColor()
            local behind = preview._mock.backdropColor
            assert(cell.MSUFSpec.health.backgroundFillMode == fill and math.abs(alpha - 0.4) < 1e-6)
            assert(not behind or behind[4] == 0, kind .. " preview paints a second background behind its " .. fill .. " cell")
        end
        general.powerBarColorR, general.powerBarColorG, general.powerBarColorB = .7, .2, .3
        local function CheckPower(powerMode, r, g, b)
            general.powerColorMode = powerMode
            local bar = Draw().targetPowerBar
            local function Check(step)
                local x, y, z, a = bar:GetStatusBarColor()
                assert(bar:IsShown() and Same(x, y, z, r, g, b), ("%s %s power colour %s: %s %s %s"):format(kind, powerMode, step, x, y, z))
                assert(a == (preview._mock._cell.MSUFSpec.power.alpha or 1), kind .. " " .. powerMode .. " power alpha " .. step)
            end
            Check("at rest")
            preview._animationEnabled, preview._animationElapsed = true, 0.5
            preview:Refresh("SETTINGS")
            Check("when animation starts")
            preview._animationElapsed = 1.7
            assert(preview:RefreshAnimation())
            Check("after a tick")
            preview._animationEnabled = nil
            preview:Refresh("SETTINGS")
            Check("after animation")
        end
        local r, g, b = config.ClassColor("ROGUE")
        CheckPower("static", .7, .2, .3)
        CheckPower("class", r, g, b)
        group.showPlayer = false
        CheckPower("class", config.ClassColor("MAGE"))
        group.showPlayer = true
        CheckPower("class", r, g, b)
        CheckPower("static", .7, .2, .3)
        -- The power text takes the resource's colour when it is set to, in the editor and on the Edit Mode samples.
        gf.SetPowerTextEnabled(kind, true)
        core.ExportPublic("MSUF2_GFPagePreviewActive", true)
        group.fontOverride, group.colorPowerTextByType, group.powerTextColorByType = nil, nil, nil
        local function CheckText(label, x, y, z, ex, ey, ez)
            local cell = Draw()
            assert(gf.ShowPreview(kind, 5, { immediate = true }), kind .. ": no Edit Mode samples")
            menu:RunTimers(500)
            local member = assert(gf._previewFrames[kind][2])
            local function Check(frame, owner, a, b2, c)
                local seen
                for _, field in ipairs({ "powerTextLeft", "powerTextCenter", "powerTextRight" }) do
                    local region = frame[field]
                    if region and region:IsShown() and (region:GetText() or "") ~= "" then
                        seen = true
                        local tr, tg, tb = region:GetTextColor()
                        assert(Same(tr, tg, tb, a, b2, c), ("%s %s %s: power text is %s %s %s"):format(kind, owner, label, tr, tg, tb))
                    end
                end
                assert(seen, kind .. " " .. owner .. " " .. label .. ": no power text")
            end
            Check(cell, "editor", x, y, z)
            Check(member, "Edit Mode", ex or x, ey or y, ez or z)
            -- Unchanged colours are not written again.
            local writes, regions = 0, {}
            for _, frame in ipairs({ cell, member }) do
                for _, field in ipairs({ "powerTextLeft", "powerTextCenter", "powerTextRight" }) do
                    local region = frame[field]
                    if region then
                        regions[#regions + 1] = region
                        local native = region.SetTextColor
                        region.SetTextColor = function(...) writes = writes + 1; return native(...) end
                    end
                end
            end
            for _ = 1, 2 do
                preview._scene.groups[kind]:RefreshData()
                core.PreviewAnimation.enabled = true
                assert(gf.RefreshPreviewAnimation())
            end
            core.PreviewAnimation.enabled = false
            for _, region in ipairs(regions) do region.SetTextColor = nil end
            assert(writes == 0, kind .. " " .. label .. ": " .. writes .. " repeated power text colour writes")
            Check(cell, "editor tick", x, y, z)
            Check(member, "Edit Mode tick", ex or x, ey or y, ez or z)
        end
        local setText = menu2.GlobalPage.FontTextColorModeSetFor
        general.powerColorMode, general.powerColorOverrides = "type", nil
        assert(general.colorPowerTextByType == true, "resource text colour is no longer the default")
        CheckText("default", 0, 0, 1)
        setText("shared", "power", "DEFAULT")
        CheckText("plain", 1, 1, 1)
        setText("shared", "power", "RESOURCE")
        CheckText("resource", 0, 0, 1)
        general.powerColorOverrides = { MANA = { .2, .4, .6 } }
        CheckText("own Mana colour", .2, .4, .6)
        general.powerColorOverrides = nil
        general.powerColorMode = "static"
        CheckText("static", .7, .2, .3)
        general.powerColorMode = "class"
        local pr, pg, pb = config.ClassColor(gf.PreviewSamples.PREVIEW_CLASSES[2])
        CheckText("class", r, g, b, pr, pg, pb)
        general.powerColorMode = "type"
        CheckText("resource again", 0, 0, 1)
        for _, role in ipairs({ "TANK", "DAMAGER", "HEALER" }) do
            menu2.gfPreviewRoles = { [kind] = role }
            CheckText("role " .. role, 0, 0, 1)
        end
        menu2.gfPreviewRoles = nil
        -- The editor shows the player, so it takes the player's own resource; the member shown instead has Mana.
        powerType, powerToken = 1, "RAGE"
        CheckText("Rage player", 1, 0, 0)
        group.showPlayer = false
        CheckText("member beside a Rage player", 0, 0, 1, 1, 0, 0)
        group.showPlayer = true
        -- A protected resource never reaches the sample: text and bar share the readable stand-in.
        powerType, powerToken = Secrets.New("number"), Secrets.New("string")
        preview:Refresh("SETTINGS")
        local cell = preview._mock._cell
        local sample = preview._scene.groups[kind].sample
        assert(type(sample.powerType) == "number" and type(sample.powerToken) == "string", kind .. ": a protected resource reached the sample")
        local tr, tg, tb = (cell.powerTextCenter or cell.powerTextRight or cell.powerTextLeft):GetTextColor()
        assert(Same(tr, tg, tb, cell.targetPowerBar:GetStatusBarColor()), kind .. ": protected resource, text and bar differ")
        powerType, powerToken = 0, "MANA"
        gf.SetPowerTextEnabled(kind, false)
        gf.HidePreview(kind)
        core.ExportPublic("MSUF2_GFPagePreviewActive", nil)
        preview:Hide()
    end
    local parent, panel, unit = menu.env.CreateFrame("Frame", nil, menu.env.UIParent), menu.env.CreateFrame("Frame", nil, menu.env.UIParent), nil
    parent:SetSize(900, 400)
    panel._msufGetCurrentKey = function() return unit end
    local builder = core.UFPreview
    local box2 = builder._BuildPreview(parent, panel, 900, 400)
    box2:Show()
    box2.canvas:SetSize(400, 200)
    for _, key in ipairs({ "player", "target" }) do
        unit = key
        for _, match in ipairs({ true, false }) do
            for _, barMode in ipairs({ "gradient", "classred", "healthclassic", "class", "unified" }) do
                general.barMode, general.powerBarBgMatchBarColor = barMode, match
                config.Refresh()
                builder.Refresh(box2, "SETTINGS")
                local body, scene = box2.mock._body, box2._unitScene
                local first
                for _, hp in ipairs({ 0.9, 0.4, 0.4, 0.7 }) do
                    local sample = scene:Sample()
                    sample.hp, sample.hpCur = hp, nil
                    scene:RefreshData()
                    local hr, hg, hb = body.hpBar:GetStatusBarColor()
                    local pr, pg, pb = body.powerBarBG:GetVertexColor()
                    local label = ("%s %s match=%s at %s"):format(key, barMode, tostring(match), hp)
                    first = first or { pr, pg, pb }
                    if match then assert(Same(pr, pg, pb, hr, hg, hb), label .. ": the resource background left the health colour")
                    else assert(Same(pr, pg, pb, first[1], first[2], first[3]), label .. ": an independent resource background moved") end
                end
                if match and barMode == "class" then
                    -- A profile tried on in the editor brings its own class colours.
                    local sample = scene:Sample()
                    sample.player, sample.class = true, "ROGUE"
                    scene.choiceProfile = setmetatable({ classColors = { ROGUE = { .11, .22, .33 } } }, { __index = menu.env.MSUF_DB })
                    scene:RefreshData()
                    scene.choiceProfile = nil
                    local hr, hg, hb = body.hpBar:GetStatusBarColor()
                    local pr, pg, pb = body.powerBarBG:GetVertexColor()
                    assert(Same(hr, hg, hb, .11, .22, .33), key .. ": the tried-on class colour is missing")
                    assert(Same(pr, pg, pb, hr, hg, hb), key .. ": the resource background left the tried-on class colour")
                end
            end
        end
    end
    -- Boss and arena samples: a resource background that follows the health colour takes the sample's own.
    local opponents = {}
    for kind, name in pairs({ boss = "Boss", arena = "Arena" }) do
        if core.Client.SupportsUnit(kind .. "1") then
            opponents[kind] = assert(core.PublicGlobals["MSUF_Apply" .. name .. "UnitframePreviewState"])
            menu.env.MSUF_DB[kind].enabled = true
        end
    end
    if next(opponents) then
        config.Refresh()
        assert(core.UF.Factory.SpawnAll(), "the opponent frames did not spawn")
        menu:RunTimers(500)
    end
    for kind, show in pairs(opponents) do
        local independent
        for _, match in ipairs({ true, false }) do
            for _, barMode in ipairs({ "gradient", "classred", "healthclassic", "class", "unified" }) do
                general.barMode, general.powerBarBgMatchBarColor = barMode, match
                config.Refresh()
                core.UF.Apply()
                menu:RunTimers(500)
                show(true)
                menu:RunTimers(500)
                local function Check(unit, moment)
                    local frame = core.UF.frames[unit]
                    local hr, hg, hb = frame.hpBar:GetStatusBarColor()
                    local pr, pg, pb = frame.powerBarBG:GetVertexColor()
                    local label = ("%s %s match=%s %s"):format(unit, barMode, tostring(match), moment)
                    assert(frame:IsShown() and frame.powerBarBG:IsShown(), label .. ": no resource background")
                    independent = independent or not match and { pr, pg, pb }
                    if match then assert(Same(pr, pg, pb, hr, hg, hb), ("%s: the resource background is %s %s %s, the health %s %s %s"):format(label, pr, pg, pb, hr, hg, hb))
                    else assert(Same(pr, pg, pb, unpack(independent)), label .. ": an independent resource background moved") end
                end
                Check(kind .. "1", "sample")
                Check(kind .. "2", "sample")
                -- The same sample again writes no second colour.
                local region, writes = core.UF.frames[kind .. "1"].powerBarBG, 0
                local native = region.SetVertexColor
                region.SetVertexColor = function(...) writes = writes + 1; return native(...) end
                show(true)
                region.SetVertexColor = nil
                assert(writes == 0, ("%s %s: %d repeated resource background writes"):format(kind, barMode, writes))
                local arrived = kind .. "2"
                menu.world.arrived = arrived
                show(true)
                menu:RunTimers(500)
                assert(not core.UF.frames[arrived]._msufBossPreviewForced and not core.UF.frames[arrived]._msufArenaPreviewForced)
                Check(arrived, "opponent")
                Check(kind .. "1", "sample beside an opponent")
                menu.world.arrived = nil
                show(false)
                menu:RunTimers(500)
            end
        end
    end
end
print("preview_group_sample_contract_smoke: PASS " .. flavor .. " " .. (mode or "all"))
