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
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
local function EnsureLaidOut(editor)
    if editor.body:GetWidth() < 200 then
        editor.body:SetSize(1250, 540)
        editor.inspectorPanel:SetSize(380, 470)
        editor:Layout()
    end
    return editor
end
local function ShowSetting(ui, scope, id, key)
    if ui.scope ~= scope or M.activeKey ~= ui.ctx.key then
        ui = EnsureLaidOut(assert(M.EditorPilot.Open(scope)))
        mw:RunTimers()
    end
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            if row.control == id and (not key or row.savedKey == key) then
                assert(ui:Reveal(scope, part.key, row))
                mw:RunTimers()
                -- A color the part's palette sets has no row (EditorRows.InPalette): it is edited on the palette's button, where the reveal ends.
                local widget = ui.inPalette and ui.inPalette[row] and ui.headerPalette
                    or row.previewSize and ui.unitBox._msuf2SelectionBar.editSize or ui.unitEditorWidgets and ui.unitEditorWidgets[row.key]
                local dots = ui.colorDots and ui.colorDots[row]
                if dots then
                    assert(dots:IsVisible() and dots._msuf2ThreeDotTextures[3]:IsShown(), "hidden dots for " .. id)
                    assert(dots:IsEnabled() or dots.reason and dots.reason ~= "", "unexplained disabled dots for " .. id)
                    widget = dots
                end
                assert(widget and widget:IsVisible(), "inspector did not display " .. id)
                assert(not widget._msuf2EditorTool, "expected a native editor binding for " .. id)
                return widget, ui, row
            end
        end
    end
    error("pilot catalog dropped " .. id)
end

local function Click(widget) World.FireScript(widget, "OnClick", "LeftButton") end
    local function CheckAuraAppearanceGates(ui)
        for _, page in ipairs({ "auras3_buffs", "auras3_debuffs", "auras3_styling" }) do
            local prefix = "menu2." .. page .. ".auras.style.appearance.icon-style."
            local function Show(suffix)
                assert(M.EditorPilot.RevealResult(page, { controlId = prefix .. suffix }))
                local owner = EnsureLaidOut(M.cache.frame_defaults.editorUI)
                local control = assert(owner.unitEditorWidgets[owner.inspectedSetting.key])
                World.FireVisibilityScripts(control:GetParent())
                return control
            end
        for _, group in ipairs({
            { "styleborderenabled", "styleborderthickness", "border-style", "stylebordercolor-alpha" },
            { "styleshadowenabled", "styleshadowsize", "styleshadowcolor-alpha" },
        }) do
            local toggle = Show(group[1])
            if toggle._msuf2CommandAction.get() then Click(toggle) end
            for i = 2, #group do assert(not Show(group[i]):IsEnabled(), prefix .. group[i]) end
            local slider = Show(group[2])
            local value = slider._msuf2CommandAction.get()
            local nextValue = value == 2 and 3 or 2
            World.FireScript(slider, "OnValueChanged", nextValue)
            assert(slider._msuf2CommandAction.get() == value, "disabled aura detail wrote its setting")
            Click(Show(group[1]))
            for i = 2, #group do assert(Show(group[i]):IsEnabled(), prefix .. group[i]) end
            slider = Show(group[2])
            World.FireScript(slider, "OnValueChanged", nextValue)
            assert(slider._msuf2CommandAction.get() == nextValue, "enabled aura detail lost its native writer")
            Click(Show(group[1]))
            World.FireScript(slider, "OnValueChanged", value)
            slider = Show(group[2])
            assert(not slider:IsEnabled() and slider._msuf2CommandAction.get() == nextValue, "stale aura detail wrote")
        end
    end
end
local function CheckBarLook(ui)
    local prefix = "menu2.opt.colors.advanced."
    local modeId, enabledId = prefix .. "appearance.bar.mode", prefix .. "appearance.gradient.enabled"
    local g, target = db.general, db.target
    local previousShade = g.enableGradient
    local previous = { g.barMode, g.darkMode, g.useClassColors, g.enableHealthGradient, target.healthColorMode }
    g.barMode, g.darkMode, g.useClassColors, g.enableHealthGradient = "dark", true, false, false
    target.healthColorMode = "UNIFIED"
    -- The Bar color step holds the mode, the two shading switches and the HP% mode with its stops (Basics/Customize are gone).
    local function Part(key, id)
        local widget, shown = ShowSetting(ui, "all frames", id)
        assert(widget and widget:IsVisible() and shown.homeKey == "Bar color", key .. " lost " .. id .. " from the Bar color step")
        return widget
    end
    local mode = Part("Health", modeId)
    local shade = Part("Bar gradients", "menu2.opt.bars.global.gradient.enable.gradient")
    local powerShade = Part("Bar gradients", "menu2.opt.bars.global.gradient.enable.power.gradient")
    assert(shade:IsEnabled() and powerShade:IsEnabled() and ui.inspectorMode == "all")
    local function HealthGradient()
        local toggle = ShowSetting(ui, "all frames", enabledId)
        assert(ui.inspectorMode == "all" and toggle:IsEnabled())
        assert(ui.inspectedSetting.label == "Health color gradient (HP%)", "two indistinguishable health gradients")
        return toggle
    end
    local toggle = HealthGradient()
    assert(not toggle._msuf2CommandAction.get() and g.barMode == "dark" and target.healthColorMode == "UNIFIED",
        "browsing Bar look changed a frame override")
    local function Choose(value)
        mode = Part("Health", modeId)
        for _, button in ipairs(mode.buttons) do
            if button._msuf2Value == value then Click(button) return end
        end
        error("missing Bar mode choice " .. value)
    end
    Choose("gradient")
    toggle = HealthGradient()
    assert(g.barMode == "gradient" and toggle:IsEnabled(), "choosing Gradient did not unlock the switch immediately")
    mode = Part("Health", modeId)
    -- The Bar color step draws the modes as picture tiles (AF-B3): the tile picked is marked and keeps its name.
    assert(mode._msuf2TileFace and mode.buttons[4]._msuf2Value == "gradient" and mode.buttons[4]._msuf2Active
        and mode.buttons[4]._msuf2Label:GetText() == M.Tr("By health") and not mode._msuf2SelectionMotions,
        "the inspector selection obscures its caption")
    -- The tiles stay tiles in a narrow row (the segments' dropdown is checked on Target below) and write through the same control.
    local fits = 840
    mode:SetWidth(60)
    World.FireScript(mode, "OnSizeChanged", 60, 26)
    assert(not mode._msuf2DropdownFace and mode.buttons[1]:IsShown(), "the mode tiles turned into a dropdown")
    Choose("unified")
    assert(g.barMode == "unified" and mode:GetValue() == "unified" and mode.buttons[2]._msuf2Active, "the tile did not write the mode")
    Choose("gradient")
    mode:SetWidth(fits)
    World.FireScript(mode, "OnSizeChanged", fits, 26)
    assert(g.barMode == "gradient" and mode.buttons[1]:IsShown() and mode.buttons[4]._msuf2Active, "a wide row lost the mode tiles")
    assert(target.healthColorMode == nil and not g.darkMode and not g.useClassColors) -- a global pick clears each frame's own mode
    toggle = HealthGradient()
    Click(toggle)
    assert(g.enableHealthGradient and target.healthColorMode == nil)
    local function Control(suffix)
        local widget, owner, row = ShowSetting(ui, "all frames", prefix .. suffix)
        -- Other owners can keep shared dots enabled. Check this color's actual membership as well as its gate.
        if owner.colorDots and owner.colorDots[row] == widget then
            local offered = M.EditorRows.InPalette(owner, widget.dots.colors or {})[row]
            local access = assert(M.EditorSpecs.RowAccess(row, owner.scope))
            assert((offered ~= nil) == access.enabled(), "palette disagrees with " .. suffix)
            assert(not offered or widget:IsEnabled(), "disabled palette for " .. suffix)
            return widget, offered ~= nil
        end
        if widget == owner.headerPalette then return widget, widget:IsEnabled() end
        local holder = widget:GetParent()
        if not holder._menuCoreWorldVisibility then
            World.FireVisibilityScripts(holder)
            World.FireScript(holder, "OnShow")
        end
        return widget
    end
    local function ColorEnabled(suffix)
        local widget, offered = Control(suffix)
        if offered ~= nil then return offered end
        return widget:IsEnabled()
    end
    for _, stop in ipairs({ "low", "mid", "high" }) do assert(ColorEnabled("general.health.gradient." .. stop)) end
    -- The HP color stops and the shading strength have independent switches.
    local function Shade(on)
        local button = Part("Bar gradients", "menu2.opt.bars.global.gradient.enable.gradient")
        if (g.enableGradient == true) ~= on then Click(button) end
        assert((g.enableGradient == true) == on, "the bar shading switch did not change")
        assert(Control("appearance.gradient.strength"):IsEnabled() == on,
            "the shading strength did not follow its bar switch")
    end
    Shade(false)
    assert(ColorEnabled("general.health.gradient.low"), "shading disabled the HP color stops")
    Shade(true)
    toggle = Control("appearance.gradient.enabled")
    Click(toggle)
    assert(Control("appearance.gradient.strength"):IsEnabled(), "disabling HP colors disabled bar shading")
    assert(not ColorEnabled("general.health.gradient.low"))
    mode = Control("appearance.bar.mode")
    Choose("unified")
    assert(g.barMode == "unified", "Unified click left bar mode " .. tostring(g.barMode))
    assert(ColorEnabled("general.unified.bar"), "Unified bar color did not enable")
    assert(not Control("appearance.dark.mode.tone"):IsEnabled(), "Dark tone stayed enabled in Unified mode")
    mode = Control("appearance.bar.mode")
    Choose("dark")
    assert(Control("appearance.dark.mode.tone"):IsEnabled() and not ColorEnabled("general.unified.bar"))
    toggle = HealthGradient()
    assert(not toggle._msuf2CommandAction.get() and target.healthColorMode == nil)
    Click(toggle)
    assert(g.barMode == "gradient" and g.enableHealthGradient and Control("appearance.gradient.strength"):IsEnabled(),
        "the HP switch did not activate Gradient from Dark mode")
    local power = "menu2.opt.bars.global.power."
    local shared = {}
    for _, part in ipairs(ui.parts) do for _, row in ipairs(part.settings) do shared[row.control] = true end end
    assert(shared[power .. "realtime.text"] and not shared[power .. "smooth.fill"] and not shared[power .. "chunked.fill"])
    local previousSmooth, previousChunked = db.player.powerSmoothFill, db.player.powerChunkedFill
    EnsureLaidOut(assert(M.EditorPilot.Open("player")))
    for _, fill in ipairs({ "smooth", "chunked" }) do
        local field = fill == "smooth" and "powerSmoothFill" or "powerChunkedFill"
        assert(M.EditorPilot.RevealResult("opt_bars", { controlId = power .. fill .. ".fill", settingKey = "player." .. field }))
        local control = ShowSetting(ui, "player", "menu2.uf_player.unit.power." .. field:lower())
        assert(control:IsEnabled(), "Player lost its editable power-fill switch")
        if control._msuf2CommandAction.get() then Click(control) end
        Click(control)
    end
    assert(db.player.powerChunkedFill and db.player.powerSmoothFill == false)
    db.player.powerSmoothFill, db.player.powerChunkedFill = previousSmooth, previousChunked
    g.enableGradient = previousShade
    g.barMode, g.darkMode, g.useClassColors, g.enableHealthGradient, target.healthColorMode = unpack(previous, 1, 5)
    local side = ShowSetting(ui, "target", "menu2.uf_target.unit.portrait.position")
    assert(side._msuf2TileFace and #side.buttons == 2, "portrait side needs both pictures")
    local original = target.portraitMode
    local function PickSide(value)
        for _, button in ipairs(side.buttons) do
            if button._msuf2Value == value then
                assert(button:IsVisible() and button:IsEnabled())
                Click(button)
                assert(target.portraitMode == value and side:GetValue() == value and button._msuf2Active)
                return
            end
        end
        error("missing portrait side " .. tostring(value))
    end
    PickSide(original == "LEFT" and "RIGHT" or "LEFT")
    PickSide(original)
    -- Size mode remains a text segment. Exercise EditorRows' narrow dropdown and wide buttons.
    local size = ShowSetting(ui, "target", "menu2.uf_target.unit.portrait.portraitsizemode")
    local before, wide = size:GetValue(), size:GetWidth()
    local other = before == "UNIFORM" and "SEPARATE" or "UNIFORM"
    size:SetWidth(60)
    World.FireScript(size, "OnSizeChanged", 60, 26)
    local face = assert(size._msuf2DropdownFace, "a segment too narrow for its choices has no dropdown")
    assert(face:IsShown() and face:IsEnabled() and not size.buttons[1]:IsShown() and face:GetValue() == before)
    face._msuf2OnValueChanged(other)
    assert(target.portraitSizeMode == other and face:GetValue() == other and size:GetValue() == other,
        "the dropdown did not write through the segment")
    face._msuf2OnValueChanged(before)
    size:SetWidth(wide)
    World.FireScript(size, "OnSizeChanged", wide, 26)
    assert(target.portraitSizeMode == before and not face:IsShown() and size.buttons[1]:IsShown(), "a segment that fits kept the dropdown")
    assert(M.EditorPilot.RevealResult("opt_bars", { controlId = "menu2.opt.bars.global.gradient.health.strength",
        settingKey = "general.gradientStrength" }))
    assert(M.activeKey == "frame_defaults" and ui.scope == "all frames")
end

-- The search index names a castbar switch by its provider memory key. The result opens the switch of its own unit.
local function CheckCastbarSwitchResults()
    local backends = { player = "castbarPlayerBackend", target = "castbarTargetBackend", focus = "castbarFocusBackend",
        boss = "bossCastbarBackend", arena = "arenaCastbarBackend" }
    for unit, backend in pairs(backends) do
        if M.SupportsFrameScope(unit) then
            local ui = EnsureLaidOut(assert(M.EditorPilot.Open(unit)))
            local control = "menu2.uf_" .. unit .. ".unit.castbar.enabled"
            local opened = M.EditorPilot.RevealResult("uf_" .. unit, { controlId = control, settingKey = "general." .. backend .. "BeforeHide" })
            local row = ui.inspectedSetting
            assert(opened and ui.scope == unit and row and row.control == control, "the " .. unit .. " castbar result opened nothing")
            assert(not M.EditorPilot.RevealResult("uf_" .. unit, { controlId = control, settingKey = "general.castbarPetBackendBeforeHide" }),
                "a foreign castbar key opened the " .. unit .. " switch")
        end
    end
end

local function CheckPilot()
    local gradient = "menu2.opt.bars.global.gradient.enable.gradient"
    local name = "menu2.uf_target.unit.text.name.show"
    db.general.hpPowerTextSelectedKey, db.general._fontScopeKey = "pet", "focus"
    db.general.enableGradient = false
    db.target.showName = true
    local ui = assert(M.EditorPilot.Open("all frames"))
    mw:RunTimers()
    -- The offline frame harness does not compute anchor-driven dimensions.
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    ui:RefreshSelection()
    CheckBarLook(ui)
    CheckCastbarSwitchResults()
    local blizzardFrames = "menu2.auras3_styling.auras.style.appearance.blizzard-aura-frames.hide-"
    -- The Blizzard aura frame switches live on Player's Buffs and Debuffs (All frames steps, AF-B1).
    for _, lane in ipairs({ "buff", "debuff" }) do
        local switch = ShowSetting(ui, "player", blizzardFrames .. lane .. "s")
        local field = lane == "buff" and "hideBlizzardBuffFrame" or "hideBlizzardDebuffFrame"
        local before = not not db.auras3.shared[field]
        assert(switch._msuf2CommandAction.get() == before, "global aura row lost its source during deferred layout")
        Click(switch)
        mw:RunTimers()
        assert(db.auras3.shared[field] == not before)
        Click(switch)
        mw:RunTimers()
        assert(db.auras3.shared[field] == before)
    end
    local snapshot = core.ProfileFields.CopySnapshot(db)
    local auras = assert(ui.partByKey.Auras)
    local prefix = "menu2.opt.colors.advanced."
    local color = ShowSetting(ui, "all frames", prefix .. "auras.color.auras.cooldown.text.safe.color")
    assert(color:IsVisible() and M.activeKey == "frame_defaults" and not M.cache.opt_colors,
        "inspecting a shared aura color opened the native color painter")
    assert(core.ProfileFields.Equal(snapshot, db), "browsing shared aura settings changed the profile")
    local previousAppearance = M.auraAppearanceContainer
    local shape = ShowSetting(ui, "all frames", "menu2.auras3_styling.auras.style.lane.buff.auras3-icon-shape")
    for _, kind in ipairs({ "buff", "debuff" }) do
        local page = "auras3_" .. kind .. "s"
        local id = "menu2." .. page .. ".auras.style.lane." .. kind .. ".auras3-icon-shape"
        assert(M.EditorPilot.RevealResult(page, { controlId = id }))
        mw:RunTimers()
        assert(ui.inspectedSetting.globalAuraStyle and ui.unitEditorWidgets[ui.inspectedSetting.key] == shape and shape:IsVisible())
    end
    assert(M.auraAppearanceContainer == previousAppearance, "inspecting shape changed native aura selection")
    shape._msuf2CommandAction.set("CIRCLE")
    local shapes = db.auras3.shared.appearanceIconShapes
    assert(shapes.debuff == "CIRCLE" and shapes.buff == "CIRCLE", "the shared shape did not reach both lanes")
    local adapter = ui.mod.adapter
    local offset = { savedKey = "target.nameOffsetX", geometry = "x" }
    assert(not adapter.PreviewField(ui, auras, offset))
    local shared = ShowSetting(ui, "all frames", gradient)
    assert(db.general.hpPowerTextSelectedKey == "pet" and db.general._fontScopeKey == "focus")
    Click(shared)
    assert(db.general.enableGradient == true, "shared editor did not write the shared setter")
    assert(db.general.hpPowerTextSelectedKey == "pet")
    db.general.gradientDirDown, db.general.gradientDirRight = false, true
    local arrow = ShowSetting(ui, "all frames", "schema:opt_bars:menu2.opt.bars.global.gradient.health.direction.down")
    Click(arrow)
    assert(db.general.gradientDirDown and not db.target.gradientDirDown and db.general.hpPowerTextSelectedKey == "pet")
    local hideTrade = ShowSetting(ui, "all frames", "menu2.opt.castbar.global.filters.castbar.hide.trade.skills")
    local from = not not db.general.castbarHideTradeSkills
    Click(hideTrade)
    assert(db.general.castbarHideTradeSkills ~= from)
    assert(ui.castPreview and ui.castPreview.editorHost:IsVisible() and ui.castPreview.scene)
    -- The timers are Player's (Player > Castbar): their rows write there, and the Player preview draws the timer they edit.
    assert(not ui.partByKey["timer:breath"], "All frames still lists the breath timer")
    local ownTimer, player = ShowSetting(ui, "player", "menu2.opt.castbar.global.timers.breath.own.size")
    local before = core.TimerBars.Get("breath", "ownSize")
    Click(ownTimer)
    mw:RunTimers()
    assert(core.TimerBars.Get("breath", "ownSize") ~= before)
    local box = player.unitBox
    assert(player.inspectedKey == "timer:breath" and box._msuf2TimerSample.id == "breath" and box._msuf2TimerHolder:IsShown())
    local outline = ShowSetting(ui, "all frames", "menu2.opt.bars.global.outline.color")
    assert(not ui.castPreview.editorHost:IsVisible() and ui.sharedHost:IsVisible())
    local nativePicker, pickerTarget = M.Widgets.OpenContextColors, nil
    M.Widgets.OpenContextColors = function(_, _, targets) pickerTarget = targets[1] end
    Click(outline)
    M.Widgets.OpenContextColors = nativePicker
    assert(pickerTarget and pickerTarget.captureState and pickerTarget.restoreState)
    pickerTarget.setRGB(.2, .4, .6, .7)
    assert(db.general.barOutlineColorG == .4 and db.general.hpPowerTextSelectedKey == "pet")
    local priority = ShowSetting(ui, "all frames", "menu2.opt.bars.global.highlight.priority.enabled")
    if not priority._msuf2CommandAction.get() then Click(priority) end
    local first = ShowSetting(ui, "all frames", "menu2.opt.bars.global.highlight.priority.order.order")
    local dragList = first:GetParent()
    local oldFirst, oldSecond = dragList.rows[1].key, dragList.rows[2].key
    dragList.GetTop = function() return 100 end
    first.GetCenter = function() return 0, 63 end
    local priorOrder = core.ProfileFields.CopySnapshot(db.general.hlPrioOrder)
    World.FireScript(first, "OnDragStop")
    assert(core.ProfileFields.Equal(priorOrder, db.general.hlPrioOrder), "a drag stop without a start wrote the priority order")
    World.FireScript(first, "OnDragStart")
    World.FireScript(first, "OnDragStop")
    assert(db.general.hlPrioOrder[1] == oldSecond and db.general.hlPrioOrder[2] == oldFirst)
    -- The palette's picker belongs to its part (the color has no row of its own): it writes until the part is left.
    assert(ui:SelectPart("Health", true))
    pickerTarget.setRGB(.3, .5, .7, .8)
    assert(db.general.barOutlineColorG == .4, "a closed shared color picker wrote another edit")
    db.target.fontOverride, db.target.hlOverride, db.target.hlPrioEnabled = true, true, true
    local resetBars = ShowSetting(ui, "all frames", "menu2.opt.bars.global.scope.overrides.reset")
    Click(resetBars)
    assert(db.target.hlOverride ~= true and db.target.fontOverride and db.target.hlPrioEnabled)
    local resetFonts = ShowSetting(ui, "all frames", "menu2.opt.fonts.global.scope.overrides.reset")
    ui:RefreshSelection()
    assert(resetFonts:GetParent():IsVisible(), "the revealed font reset vanished on refresh")
    Click(resetFonts)
    assert(db.target.fontOverride ~= true and db.general._fontScopeKey == "focus")
    assert(ui:SelectPart("Name and texts", true, nil, "all"))
    assert(not resetFonts:GetParent():IsVisible(), "a finished search left an extra reset button")
    db.target.fontOverride = true
    Click(resetFonts)
    assert(db.target.fontOverride, "a hidden reset button wrote to the profile")
    db.target.fontOverride = false
    local target, unitUI = ShowSetting(ui, "target", name)
    ui = unitUI
    assert(ui.unitBox and ui.unitBox:IsVisible() and core.UFPreview.active == ui.unitBox)
    db.general.fontTextAlpha, db.target.fontTextAlpha, db.target.fontStyle = .9, .8, nil
    local opacityId = "menu2.opt.fonts.global.text.style.opacity"
    local opacity = ShowSetting(ui, "target", opacityId)
    assert(opacity:IsEnabled(), "per-field text opacity should be directly editable without master switch")
    for _, button in ipairs(opacity.buttons) do if button._msuf2Value == .70 then Click(button) end end
    assert(db.target.fontTextAlpha == .70 and db.target.fontStyle and db.target.fontStyle.fontTextAlpha == true
        and db.general.fontTextAlpha == .9 and db.general._fontScopeKey == "focus")
    db.target.fontStyle = nil
    target = ShowSetting(ui, "target", name)
    local adapter = ui.mod.adapter
    local power = assert(ui.partByKey.Power)
    local initialPower = adapter.Presence(power, "target")
    assert(type(initialPower) == "boolean")
    assert(adapter.SetPresence(power, "target", not initialPower))
    assert(adapter.Presence(power, "target") ~= initialPower)
    assert(adapter.SetPresence(power, "target", initialPower))
    local handle = assert(ui.unitBox.handleName)
    assert(adapter.PreviewField(ui, nil, offset) == handle, "native name offset did not resolve")
    assert(adapter.FocusSetting(ui, nil, offset), "native name offset did not select")
    Click(target)
    assert(db.target.showName == false, "target editor did not write the native target name setting")
    Click(shared)
    assert(db.general.enableGradient == true, "hidden shared inspector wrote a setting")
    M.unitStatusSelection = { target = "level" }
    db.target.showRaidMarker, db.target.showLeaderIcon = false, false
    local marker = ShowSetting(ui, "target", "menu2.uf_target.unit.status.selected.enabled", "target.showRaidMarker")
    Click(marker)
    assert(db.target.showRaidMarker and not db.target.showLeaderIcon and M.unitStatusSelection.target == "level")
    local levelSize = db.target.levelIndicatorSize
    local size = ShowSetting(ui, "target", "menu2.uf_target.unit.status.selected.size", "target.raidMarkerSize")
    World.FireScript(size, "OnEditFocusGained")
    size:SetText("31")
    World.FireScript(size, "OnEnterPressed")
    assert(db.target.raidMarkerSize == 31 and db.target.levelIndicatorSize == levelSize)
    local disabled = ShowSetting(ui, "target", "menu2.uf_target.unit.status.selected.size", "target.leaderIconSize")
    local leaderSize = db.target.leaderIconSize
    assert(not disabled:IsEnabled())
    World.FireScript(disabled, "OnEditFocusGained")
    disabled:SetText("27")
    World.FireScript(disabled, "OnEnterPressed")
    assert(db.target.leaderIconSize == leaderSize and M.unitStatusSelection.target == "level")
    assert(mw:Select("home") and not M.cache.uf_editor.wrapper:IsShown())
    -- This fixture dispatches explicit Hide only, not the inherited child OnHide event.
    World.FireVisibilityScripts(ui.unitBox)
    World.FireScript(ui.body, "OnHide")
    mw:RunTimers()
    Click(target)
    assert(db.target.showName == false and core.UFPreview.active ~= ui.unitBox)
    assert(M.EditorPilot.Open("target") == ui)
    mw:RunTimers()
    assert(ui.unitBox:IsVisible() and core.UFPreview.active == ui.unitBox)
    assert(db.general.hpPowerTextSelectedKey == "pet" and db.general._fontScopeKey == "focus")
    local function Reopen()
        assert(mw:Select("home"))
        assert(M.EditorPilot.Open("target") == ui)
        mw:RunTimers()
        return #mw.world.widgets.frames
    end
    local warm = Reopen()
    assert(Reopen() == warm, "cached pilot return allocated frames")
    -- Both former caption checks are spec rows now; menu_editor_spec_equiv.lua holds their caption to the page row.
    CheckAuraAppearanceGates(ui)
    if not M.CLASSIC_AURA_FILTERS_REDUCED then
        local lane = db.auras3.perUnit.target
        lane.blacklist, lane.overrideBlacklist = nil, nil
        lane.filters = core.ProfileFields.CopySnapshot(lane.filters)
        lane.filters.debuffs.nonPlayer, lane.filters.buffs.onlyMine = nil, false
        M.ClearHistory()
        local filter = ShowSetting(ui, "target", "menu2.uf_target.auras.unit-workspace.lane.buff.filters.enabled")
        local enabled = filter._msuf2CommandAction.get()
        assert(not lane.blacklist and lane.overrideBlacklist == nil and lane.filters.debuffs.nonPlayer == nil)
        -- Another writer has a pending change in the same profile subtree.
        lane.filters.buffs.onlyMine = true
        Click(filter)
        mw:RunTimers()
        assert(db.auras3.perUnit.target.filters.buffs.enabled == not enabled)
        assert(M.Undo())
        lane = db.auras3.perUnit.target
        assert(not lane.filters.buffs.onlyMine and lane.filters.buffs.enabled == enabled)
        -- The rows' reads of the blacklist write nothing: on Classic overrideBlacklist would swap the frame's list in.
        assert(not lane.blacklist and lane.overrideBlacklist == nil and lane.filters.debuffs.nonPlayer == nil,
            "undo or a row read materialized a target filter or blacklist")
        assert(M.Redo() and db.auras3.perUnit.target.filters.buffs.onlyMine)
    end
end
CheckPilot()
print("unit editor native bindings, scope isolation and owner restoration passed: " .. client)
