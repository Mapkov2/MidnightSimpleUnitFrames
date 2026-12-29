local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
    local e = world.env
    e.STAGGER_RED_TRANSITION, e.STAGGER_YELLOW_TRANSITION = 0.6, 0.3
    e.SPEC_MAGE_ARCANE, e.SPEC_MONK_BREWMASTER, e.SPEC_MONK_WINDWALKER = 1, 1, 3
    e.SPEC_DEMONHUNTER_VENGEANCE, e.SPEC_DEMONHUNTER_DEVOURER, e.SPEC_WARLOCK_DESTRUCTION = 2, 3, 3
end,
    nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
local M, bars = mw.M, mw.env.MSUF_DB.bars
local prompts = {}
function M.ShowPrompt(key, options) prompts[#prompts + 1] = { key = key, options = options } end
assert(M.Open("classpower"))
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui.listScroll:SetHeight(310)
ui.listScroll:_msuf2RefreshScrollBar() -- native OnScrollRangeChanged after the virtual list lays out

local function reveal(part, setting)
    assert(ui:Reveal("player", part.key, setting), setting.control)
    local widget = assert(ui.unitEditorWidgets[setting.key], "missing " .. setting.savedKey)
    assert(widget:IsVisible() and widget._msuf2CommandAction, "unreachable " .. setting.savedKey)
    assert(not widget._msuf2EditorTool, "unexpected link for " .. setting.savedKey)
    return widget
end
local alt = assert(ui.partByKey["Alt mana bar"])
local mana = reveal(alt, alt.presence)
local old = mana._msuf2CommandAction.get()
mana:Click("LeftButton")
assert(bars.showAltMana == not old, "mana switch failed to update bars.showAltMana")
mana:Click("LeftButton")
assert(bars.showAltMana == old)

local resource = assert(ui.partByKey["Class resource"])
do
    local height
    for _, setting in ipairs(resource.settings) do
        if setting.savedKey == "bars.classPowerHeight" then height = setting end
    end
    local widget = reveal(resource, assert(height))
    local low, high = widget.minimum, widget.maximum
    if widget.GetMinMaxValues then low, high = widget:GetMinMaxValues() end
    local access = M.EditorSpecs.RowAccess(height, "player")
    local original = access.get()
    for _, value in ipairs({ low, high }) do
        access.set(value)
        mw:RunTimers()
        assert(bars.classPowerHeight == value and mw.core.ClassPowerConfig.ResolveHeight(bars) == value, "unsupported slider endpoint")
    end
    access.set(original)
    mw:RunTimers()
    assert(low == 2 and high == 30)
    print("PASS class resource size endpoints")
end
do
    local function Field(part, path)
        local id = M.ControlMeta("classpower", "advanced", path).controlId
        for _, row in ipairs(part.settings) do
            if row.control == id then return reveal(part, row) end
        end
        error("missing " .. id)
    end
    local height = Field(resource, "layout.height")
    local function SizeTitle(value)
        Field(resource, "layout.shape")._msuf2OnValueChanged(value)
        mw:RunTimers()
        assert(Field(resource, "layout.height") == height)
        return height._msuf2Title:GetText()
    end
    local pip, bar = SizeTitle("CIRCLE"), SizeTitle("BAR")
    assert(pip == M.Tr("Pip size") and bar == M.Tr("Height"), "class resource titles: " .. pip .. "/" .. bar)
    local marks = assert(ui.partByKey["Resource marks"])
    local function Mark(key) return Field(marks, "resource_extras.marks." .. key) end
    local extras, source = M.ResourceExtrasPage, M.AdvancedPage.Bars
    local oldMax, oldType = mw.env.UnitPowerMax, mw.env.UnitPowerType
    mw.env.UnitPowerType = function() return 0, "MANA" end
    mw.env.UnitPowerMax = function(_, power) return power == 0 and 250000 or 120 end
    extras.AddMark(source)
    local slider = Mark("value")
    local function Range(expected)
        mw:RunTimers()
        local _, high = slider:GetMinMaxValues()
        assert(high == expected, "resource range ended at " .. high .. " instead of " .. expected)
    end
    Range(100)
    Mark("mode")._msuf2OnValueChanged("ABSOLUTE")
    Range(250000)
    local box = slider.editBox
    World.FireScript(box, "OnEditFocusGained")
    box:SetText("125000")
    World.FireScript(box, "OnEnterPressed")
    World.FireScript(box, "OnEditFocusLost")
    assert(slider:GetValue() == 125000)
    World.FireScript(slider, "OnValueChanged", slider:GetValue())
    assert(extras.MarkRule(source).value == 125000)
    extras.AddMark(source)
    ui:RefreshSelection()
    Range(100)
    extras.RemoveMark(source)
    ui:RefreshSelection()
    Range(250000)
    Mark("mode")._msuf2OnValueChanged("PERCENT")
    Range(100)
    extras.RemoveMark(source)
    mw.env.UnitPowerMax, mw.env.UnitPowerType = oldMax, oldType
    print("PASS resource mark ranges and class resource size titles")
    -- The part leads with the mark its rows edit: every saved mark is reached there, and the pick itself is no setting.
    local picker = Mark("select")
    assert(ui.entries[3].setting.control == M.ControlMeta("classpower", "advanced", "resource_extras.marks.select").controlId,
        "the mark selector does not lead the part")
    assert(not picker:IsEnabled(), "the mark selector is live without a mark")
    local oldMarks, saved = bars.resourceMarks, {}
    for i, value in ipairs({ 30, 55, 80 }) do
        saved[i] = { target = "PLAYER", resource = "ALL", mode = "PERCENT", value = value, width = i, mark = true, color = { 1, 1, 1 } }
    end
    bars.resourceMarks = { saved[1], saved[2], saved[3] }
    extras.SelectMark(1) -- what a new session starts with
    ui:RefreshSelection()
    mw:RunTimers()
    local steps = #M.historyUndo
    assert(picker:IsEnabled() and picker:GetValue() == 1 and Mark("value"):GetValue() == 30, "a new session does not start at mark 1")
    for i = 3, 1, -1 do
        Mark("select")._msuf2OnValueChanged(i)
        mw:RunTimers()
        assert(picker:GetValue() == i and Mark("value"):GetValue() == saved[i].value and Mark("width"):GetValue() == i,
            "the rows do not show mark " .. i)
    end
    assert(#M.historyUndo == steps, "picking a mark made an undo step")
    Mark("select")._msuf2OnValueChanged(2)
    mw:RunTimers()
    slider:SetValue(60)
    World.FireScript(slider, "OnValueChanged", 60)
    assert(saved[1].value == 30 and saved[2].value == 60 and saved[3].value == 80, "the value row wrote another mark")
    local remove = M.ControlMeta("classpower", "advanced", "resource_extras.marks.remove").controlId
    assert(ui:Reveal("player", marks.key, remove))
    ui.unitEditorWidgets[remove]:Click("LeftButton")
    mw:RunTimers()
    assert(#bars.resourceMarks == 2 and bars.resourceMarks[1] == saved[1] and bars.resourceMarks[2] == saved[3],
        "Remove took another mark than the one picked")
    assert(picker:GetValue() == 2 and Mark("value"):GetValue() == 80, "the rows do not follow the selection after Remove")
    bars.resourceMarks = oldMarks
    ui:RefreshSelection()
    print("PASS every resource mark is reached from its part")
end
do
    -- A saved mark on Alternative mana is drawn on the bar the preview shows, and leaves with a single-effect example.
    local oldMax, oldType, oldShown, oldMarks = mw.env.UnitPowerMax, mw.env.UnitPowerType, bars.showAltMana, bars.resourceMarks
    local oldClass = mw.env.UnitClass
    mw.env.UnitClass = function() return "Druid", "DRUID", 11 end
    mw.env.UnitPowerType = function() return 3, "ENERGY" end
    mw.env.UnitPowerMax = function(_, power) return power == 0 and 240000 or 100 end
    bars.showAltMana = true
    bars.resourceMarks = {}
    for i, target in ipairs({ "PLAYER", "ALTMANA" }) do
        bars.resourceMarks[i] = { enabled = true, target = target, resource = "ALL", mode = "PERCENT", value = 50, mark = true,
            threshold = false, direction = "ABOVE", color = { 1, 0, 0 }, width = 2 }
    end
    local entry = M.cache.uf_editor
    local function Position(bar)
        local count, fraction = 0
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame.marks and frame:GetParent() == bar and frame:IsShown() then
                for _, mark in ipairs(frame.marks) do
                    if mark:IsShown() then
                        local _, _, _, x = mark:GetPoint(1)
                        count, fraction = count + 1, math.abs(x) / bar:GetWidth()
                    end
                end
            end
        end
        return count, fraction
    end
    local function Marks(part, effect)
        ui:SelectPart(part)
        M.ResourceExtrasPreview.Select(effect)
        ui.unitBox:RequestRefresh("TEST_ALT_MANA_MARKS")
        mw:RunTimers()
        return Position(assert(entry.barsPainter and entry.barsPainter.AM.bar, "the preview shows no Alternative mana"))
    end
    assert(Marks("Resource marks", "own") == 1, "the preview draws no mark on Alternative mana")
    assert(Marks("Class resource", "cost") == 0, "a single-effect example kept the Alternative mana mark")
    assert(Marks("Class resource", "own") == 1, "Your setup draws no mark on Alternative mana")
    -- Use the plain threshold evaluator in this fixture, whose color objects lack SetRGBA.
    local curves = mw.env.C_CurveUtil
    mw.env.C_CurveUtil = setmetatable({ CreateColorCurve = false }, { __index = curves })
    local player, altMana = bars.resourceMarks[1], bars.resourceMarks[2]
    player.mode = "ABSOLUTE"
    altMana.mode, altMana.value, altMana.threshold = "ABSOLUTE", 120000, true
    for _, part in ipairs({ "Resource marks", "Class resource" }) do
        local count, fraction = Marks(part, "own")
        assert(count == 1 and math.abs(fraction - .5) < .001, part .. ": 120000 mana must match 50 percent")
        local r, g, b = entry.barsPainter.AM.bar:GetStatusBarColor()
        assert(r == 1 and g == 0 and b == 0, part .. ": missing Alternative mana threshold color")
        count, fraction = Position(entry.extrasPainter.owner.targetPowerBar)
        assert(count == 1 and math.abs(fraction - .5) < .001, part .. ": 50 energy moved with the mana mark")
    end
    altMana.enabled = false
    assert(Marks("Resource marks", "own") == 0, "a disabled Alternative mana mark stayed")
    do
        local env, config = mw.env, mw.env.MSUF_DB.player
        local exists, power, powerMax = env.UnitExists, env.UnitPower, env.UnitPowerMax
        local source, energy = config.playerPowerSource, env.UnitPowerType
        local maximum, current = 1000, 600
        env.UnitExists = function(unit) return unit == "player" or exists(unit) end
        env.UnitPowerType = function() return 0, "MANA" end
        env.UnitPowerMax = function(_, id) return id == 0 and maximum or 100 end
        env.UnitPower = function(_, id) return id == 0 and current or 40 end
        player.threshold = true
        local function PlayerMark(mode, value, direction, expected, red)
            player.mode, player.value, player.direction = mode, value, direction
            Marks("Resource marks", "own")
            local bar = entry.extrasPainter.owner.targetPowerBar
            local _, high = bar:GetMinMaxValues()
            local count, fraction = Position(bar)
            assert(bar:IsShown() and high == maximum and bar:GetValue() == current, "Player bar " .. bar:GetValue() .. "/" .. high)
            assert(count == 1 and math.abs(fraction - expected) < .00001,
                mode .. " " .. value .. "/" .. high .. " at " .. tostring(fraction))
            local r, g, b = bar:GetStatusBarColor()
            assert((r == 1 and g == 0 and b == 0) == red, "wrong Player power threshold " .. direction)
        end
        PlayerMark("PERCENT", 50, "ABOVE", .5, true)
        PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
        maximum, current = 2000, 800
        PlayerMark("ABSOLUTE", 50, "ABOVE", .025, true)
        PlayerMark("ABSOLUTE", 50, "BELOW", .025, false)
        PlayerMark("PERCENT", 50, "ABOVE", .5, false)
        local ownership = mw.core.ClassPowerOwnership
        local override = ownership.playerManaOverride
        env.UnitPowerType = energy
        config.playerPowerSource, ownership.playerManaOverride, player.resource = "MANA", true, "MANA"
        PlayerMark("ABSOLUTE", 1000, "BELOW", .5, true)
        do
            -- A cost example leaves a reusable bar behind when only the forced Mana mark is wanted.
            local oldCost, oldPause, oldPulse = bars.manaUpcomingCost, bars.manaRegenPause, bars.manaGainPulse
            bars.showAltMana, bars.manaUpcomingCost, bars.manaRegenPause, bars.manaGainPulse = false, false, false, false
            maximum, current = 1000, 600
            Marks("Class resource", "cost")
            local aux = entry.extrasPainter
            local cost = assert(aux.frames.cost, "missing Mana spend example")
            local mask = assert(cost:GetStatusBarTexture():GetMaskTexture(1), "missing cost mask")
            local writes, hides = 0, 0
            local setValue, hide = cost.SetValue, mask.Hide
            function cost:SetValue(value)
                writes = writes + 1
                setValue(self, value)
            end
            function mask:Hide()
                hides = hides + 1
                hide(self)
            end
            for i = 1, 2 do
                PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
                assert(aux.powerType == 0 and not aux.AM.visible and not cost:IsShown() and not aux.frames.cost)
                assert(writes == 0 and hides == 0, "disabled cost repainted: values=" .. writes .. ", mask hides=" .. hides)
            end
            bars.manaUpcomingCost = true
            PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
            assert(writes > 0 and aux.frames.cost == cost and cost:IsShown() and cost:GetValue() == .18)
            assert(mask:IsShown() and cost:GetStatusBarTexture():GetMaskTexture(1) == mask, "cost mask not rebound")
            bars.manaUpcomingCost = false
            PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
            assert(not cost:IsShown() and not cost._sampleActive and not aux.frames.cost)
            local duration = env.C_DurationUtil
            env.C_DurationUtil = {}
            bars.manaRegenPause, bars.manaGainPulse = true, true
            writes, hides = 0, 0
            PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
            assert(writes == 0 and hides == 0 and not aux.frames.five and not aux.frames.tick, "timers without duration API")
            cost.SetValue, mask.Hide = nil, nil
            env.C_DurationUtil = { CreateDuration = function() return {} end }
            local supported = client == "Vanilla" or client == "TBC" or client == "Forever"
            bars.manaGainPulse = false
            PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
            assert((aux.frames.five ~= nil) == supported and not aux.frames.tick and not aux.frames.cost, "pause only")
            bars.manaRegenPause, bars.manaGainPulse = false, true
            PlayerMark("ABSOLUTE", 500, "ABOVE", .5, true)
            assert((aux.frames.tick ~= nil) == supported and not aux.frames.five and not aux.frames.cost, "pulse only")
            env.C_DurationUtil = duration
            bars.showAltMana, bars.manaUpcomingCost, bars.manaRegenPause, bars.manaGainPulse = true, oldCost, oldPause, oldPulse
        end
        config.playerPowerSource, ownership.playerManaOverride, player.resource = "AUTO", false, "ENERGY"
        maximum, current = 150, 90
        env.UnitPowerMax = function() return maximum end
        env.UnitPower = function() return current end
        PlayerMark("ABSOLUTE", 75, "ABOVE", .5, true)
        PlayerMark("ABSOLUTE", 120, "ABOVE", .8, false)
        PlayerMark("PERCENT", 50, "ABOVE", .5, true)
        config.playerPowerSource, ownership.playerManaOverride, player.resource = "MANA", true, "ALL"
        maximum, current = 100, 60
        env.UnitPowerMax = function() return 0 end
        PlayerMark("ABSOLUTE", 50, "ABOVE", .5, true)
        ownership.playerManaOverride = override
        env.UnitExists, env.UnitPower, env.UnitPowerMax = exists, power, powerMax
        config.playerPowerSource = source
        player.threshold = false
    end
    mw.env.C_CurveUtil = curves
    if client == "Mainline" then
        local player, box = mw.env.MSUF_DB.player, ui.unitBox
        local oldSource, oldEnabled, oldSpec = player.playerPowerSource, bars.showClassPower, M._msuf2ClassPowerPreviewSpecKey
        local function CheckMana(class, id, spec, power, token, key)
            local oldSwitch, oldHealth = bars[key], bars.playerHPBarEnabled
            mw.env.UnitClass = function() return class, class, id end
            mw.env.UnitPowerType = function() return power, token end
            M._msuf2ClassPowerPreviewSpecKey = spec
            local function Check(enabled, special, source, expected)
                bars.showClassPower, bars[key], player.playerPowerSource = enabled, special, source
                box:RequestRefresh("TEST_ALT_MANA_OWNERSHIP")
                mw:RunTimers()
                local bar = box.mock._body._msufSceneAltMana
                assert((bar and bar:IsShown() or false) == expected,
                    spec .. ": wrong alternative mana visibility for " .. source .. ", row=" .. tostring(enabled) .. ", special=" .. tostring(special))
                local container = entry.barsPainter.AM.container
                assert((container and container:IsShown() or false) == expected, spec .. ": stale alternative mana container")
            end
            Check(true, false, "AUTO", true)
            Check(true, true, "AUTO", false)
            bars.showAltMana, bars.playerHPBarEnabled = false, true
            Check(true, false, "AUTO", false)
            bars.showAltMana, bars.playerHPBarEnabled = true, oldHealth
            Check(true, false, "AUTO", true)
            Check(true, true, "AUTO", false)
            Check(false, true, "AUTO", true)
            Check(true, true, "AUTO", false)
            Check(true, false, "AUTO", true)
            Check(true, false, "MANA", false)
            bars[key] = oldSwitch
        end
        CheckMana("PRIEST", 5, "priest_shadow", 13, "INSANITY", "showShadowMana")
        CheckMana("SHAMAN", 7, "shaman_elemental", 11, "MAELSTROM", "showEleMaelstrom")
        player.playerPowerSource, bars.showClassPower, M._msuf2ClassPowerPreviewSpecKey = oldSource, oldEnabled, oldSpec
    end
    mw.env.UnitPowerMax, mw.env.UnitPowerType, bars.showAltMana, bars.resourceMarks = oldMax, oldType, oldShown, oldMarks
    mw.env.UnitClass = oldClass
    ui:SelectPart("Class resource")
    ui.unitBox:RequestRefresh("TEST_ALT_MANA_MARKS")
    mw:RunTimers()
    print("PASS marks on the previewed Alternative mana bar")
end
do
    -- A width measured from a Cooldown Manager viewer is offered where the client has the viewers. Elsewhere a mode from an
    -- imported profile stays listed, read-only, and the detached bar's row, with one choice left, shows only then.
    local manager, db = mw.core.Client.HostsCooldownManager == true, mw.env.MSUF_DB
    assert(manager == (client == "Mainline" or client == "Forever"))
    local measured = { "essential", "cooldown", "utility", "tracked_buffs" }
    for path, saved in pairs({ ["general.castbarPlayerMatchWidth"] = "essential", ["bars.classPowerWidthMode"] = "utility",
        ["bars.detachedPowerBarWidthMode"] = "cooldown" }) do
        local root, field = path:match("^(%w+)%.(%w+)$")
        local row
        for _, part in ipairs(ui.parts) do
            for _, setting in ipairs(part.settings) do if setting.savedKey == path and not setting.editorTwin then row = setting end end
        end
        local decl = M.EditorSpecs.RowAccess(assert(row, path), "player").decl
        local function Choices()
            local values, byValue = decl.values or decl.row[4][2], {}
            for _, item in ipairs(type(values) == "function" and values() or values) do byValue[item.value] = item end
            return byValue
        end
        local old = db[root][field]
        db[root][field] = nil
        local choices = Choices()
        for _, mode in ipairs(measured) do assert(manager or not choices[mode], path .. " offers " .. mode .. " without a Cooldown Manager") end
        assert(not manager or choices[saved] and choices.utility and not choices[saved].disabled, path .. " lost its Cooldown Manager widths")
        local single = field == "detachedPowerBarWidthMode" and not manager
        assert(ui.mod.adapter.IsAvailable(row, "player") == not single, path .. ": wrong row for its number of choices")
        db[root][field] = saved
        choices = Choices()
        assert(choices[saved] and (choices[saved].disabled == true) == not manager, path .. " hides or offers the imported " .. saved)
        assert(ui.mod.adapter.IsAvailable(row, "player"), path .. " leaves no way out of the imported " .. saved)
        db[root][field] = old
    end
    print("PASS width modes of the Cooldown Manager")
end
do
    -- Resource prediction draws on Soul Shards and Astral Power only: a client without them lists no switch, in the editor and in search.
    local row
    for _, setting in ipairs(resource.settings) do if setting.savedKey == "bars.classPowerShowPrediction" then row = setting end end
    local predicts = mw.core.Client.SupportsClassResource("SOUL_SHARDS")
    assert(predicts == (client == "Mainline" or client == "Mists"))
    assert(ui.mod.adapter.IsAvailable(assert(row), "player") == predicts, "resource prediction: wrong switch for this client")
    assert(M.Search.ClientHasControl("classpower", row.section, row.control, row.savedKey) == predicts, "resource prediction: wrong search result")
    print("PASS resource prediction switch")
end
local found = 0
for _, setting in ipairs(resource.settings) do
    if setting.control == "menu2.classpower.advanced.style.resources.combo.color" then
        local widget = reveal(resource, setting)
        local action = widget._msuf2CommandAction
        local mode = found == 0 and "ramp" or "custom"
        action.set(mode)
        assert(bars.classPowerComboPointColorMode == mode)
        assert(bars.classPowerSlotColorModes.COMBO_POINTS == mode)
        assert(action.get() == mode)
        found = found + 1
    end
end
assert(found == 2, "missing a declared combo point color route")

-- The Class Resources page offers its quick setup on a first visit; the editor shows that part without the page and makes
-- the same offer, accepts it with the same writes, and offers it once.
mw:RunTimers()
assert(#prompts == 1 and prompts[1].key == "MSUF2_CLASSPOWER_QUICK_OFFER", "opening the Class resource part made no quick setup offer")
M.ClearHistory()
prompts[1].options.onAccept()
mw:RunTimers()
local general = mw.env.MSUF_DB.general
assert(general.quickSetupClassBarOffered == true, "the offer did not set its once-only flag")
assert(M.historyUndo[#M.historyUndo].label == "Quick Setup: Class Bar", "the accepted offer wrote no undo step")
assert(prompts[2] and prompts[2].key ~= "MSUF2_CLASSPOWER_QUICK_OFFER", "the accepted offer showed no result")
ui:SelectPart("Class resource", true)
mw:RunTimers()
for _, prompt in ipairs(prompts) do
    assert(prompt == prompts[1] or prompt.key ~= "MSUF2_CLASSPOWER_QUICK_OFFER", "the quick setup was offered twice")
end
if client == "Forever" or client == "Vanilla" or client == "TBC" then
    local function manaSetting(editor)
        for _, part in ipairs(editor.parts) do
            for _, row in ipairs(part.settings) do
                if row.savedKey == "bars.manaRegenStyle" then return part, row end
            end
        end
        error("missing mana regeneration setting")
    end
    local _, unsupported = manaSetting(ui)
    assert(not ui.mod.adapter.IsAvailable(unsupported, "player"), "unsupported duration control was exposed")
    local durationWorld = World.Open(root, client, { beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.C_DurationUtil = { CreateDuration = function() return World.Stub end }
    end, nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
    local supported = assert(durationWorld.M.EditorPilot.Open("player"))
    supported.body:SetSize(1250, 540)
    supported.inspectorPanel:SetSize(380, 470)
    supported:Layout()
    local part, row = manaSetting(supported)
    assert(supported.mod.adapter.IsAvailable(row, "player") and supported:Reveal("player", part.key, row))
    local control = assert(supported.unitEditorWidgets[row.key])
    assert(control:IsVisible() and not control._msuf2EditorTool, "supported regeneration option was lost")
end
print("PASS " .. client .. ": Player resource navigation and coupled profile writes")

local targetUI = assert(M.EditorPilot.Open("target", "Class resource"))
local targetPart = assert(targetUI.partByKey["Class resource"])
assert(#targetPart.settings == 5 and targetPart.presence and targetPart.targetOutput)
local wasPlayer = bars.showClassPower
assert(M.UnitEditorRows.SetPresence(targetPart.presence, "target", true))
assert(bars.showTargetClassPower and bars.showClassPower == wasPlayer, "Target switch changed Player")
targetUI:RefreshSelection()
local width = assert(M.EditorSpecs.RowAccess(targetPart.settings[2], "target"))
width.set(139)
assert(bars.targetClassPowerWidth == 139, "independent target width")
local box = targetUI.unitBox
bars.showClassPower = false
box:RequestRefresh("TEST_TARGET_CLASS_POWER")
mw:RunTimers()
local handle = box.handleClassPower
assert(handle:IsShown() and box._cpScene.CP.visible, "Target scene missing when Player is off")
local tab, part = M.EditorPreview.PartForHandle(handle)
assert(tab == "target" and part == "Class resource", "target handle has no destination")
local oldX, oldY = bars.classPowerOffsetX, bars.classPowerOffsetY
assert(handle._fields.writeOffsets(handle, 21, -22))
assert(bars.targetClassPowerOffsetX == 21 and bars.targetClassPowerOffsetY == -22)
assert(bars.classPowerOffsetX == oldX and bars.classPowerOffsetY == oldY, "target drag changed player")
M.ClearHistory()
mw.core.UFPreviewSelection.SelectHandle(handle, true)
local resetBtn = assert(box._msuf2SelectionBar and box._msuf2SelectionBar.resetButton, "missing preview Reset button")
resetBtn:Click()
mw:RunTimers()
assert(bars.targetClassPowerOffsetX == 5 and bars.targetClassPowerOffsetY == -8,
    "target resource Reset wrote " .. tostring(bars.targetClassPowerOffsetX) .. "/" .. tostring(bars.targetClassPowerOffsetY))
assert(bars.classPowerOffsetX == oldX and bars.classPowerOffsetY == oldY, "target reset changed player")
assert(M.GetHistoryState().undoCount == 1 and M.Undo(), "target resource Reset wrote no single undo step")
mw:RunTimers()
assert(bars.targetClassPowerOffsetX == 21 and bars.targetClassPowerOffsetY == -22, "undo of target resource Reset failed")
-- Pet target text handles take unit/text defaults when the factory profile omits explicit keys.
local petTargetUI = assert(M.EditorPilot.Open("pettarget"))
local ptBox = petTargetUI.unitBox
ptBox:RequestRefresh("TEST_PETTARGET_DEFAULTS")
mw:RunTimers()
for _, textHandle in ipairs({ ptBox.handleName, ptBox.handleHP, ptBox.handlePower }) do
    local sx, sy = mw.core.UFPreviewSelection.ReadOffsets(textHandle)
    local dx, dy = ptBox._msuf2SelectionDeps.DefaultOffsets(ptBox, textHandle)
    assert(sx == dx and sy == dy,
        "pettarget " .. tostring(textHandle._key) .. " default " .. tostring(dx) .. "/" .. tostring(dy)
        .. " ~= stored " .. tostring(sx) .. "/" .. tostring(sy))
end
assert(M.EditorPilot.Open("target", "Class resource"))
print("PASS Target editor, resource switch, width, preview and drag")

local palette, route
for _, entry in ipairs(targetUI.entries) do
    if entry.dots and entry.dots:IsEnabled() then palette = entry.dots.dots.sources[1] end
    if entry.custom and entry.custom.route then route = entry.custom.route end
end
assert(route and palette and #palette.targets() >= 2, "shared style and Colors links missing")
for i = 2, 5 do
    local widget = targetUI.unitEditorWidgets[targetPart.settings[i].key]
    assert(widget and widget:IsVisible(), targetPart.settings[i].savedKey .. " has no visible control")
end
local height = targetUI.unitEditorWidgets[targetPart.settings[3].key]._msuf2CommandAction
height.set(11)
mw:RunTimers()
assert(bars.targetClassPowerHeight == 11 and box._cpScene.CP.container:GetHeight() == 11, "height preview")

-- Exercise all enabled samples through both host surfaces, including modes
-- without a numeric UnitPower value (runes, native auras and partial fills).
local owner = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
owner:SetSize(125, 8)
bars.showSweepingStrikes, bars.showGuardianIronfur, bars.showEleMaelstrom = true, true, true
bars.showShadowMana, bars.showStagger = true, true
local count = 0
for key, spec in pairs(M.ClassPowerPreviewSpecs) do
    if spec.enabled ~= false and spec.mode ~= "none" then
        M._msuf2ClassPowerPreviewSpecKey = key
        box:RequestRefresh("TEST_TARGET_CLASS_POWER")
        mw:RunTimers()
        assert(box._cpScene.CP.visible, key .. " missing on Target")
        assert(M.ClassPowerPreview.PaintOutput(owner, 125, 8), key .. " plate")
        local output = owner.resourceScene.CP
        assert(output.visible and output.renderMode == box._cpScene.CP.renderMode, key .. " output mode")
        assert(output.container:GetHeight() == 8 and output.container:GetWidth() == 125, key .. " output size")
        count = count + 1
    end
end
assert(count > 0)
print("PASS " .. count .. " shared Target and nameplate preview samples")
route.click()
mw:RunTimers()
local editor = M.cache.uf_editor.editorUI
assert(editor.scope == "player" and editor.homeKey == "Class resource" and bars.showClassPower == false,
    "shared settings link moved the switch")
do
    local g = M.EnsureDB().general
    M.colorsCPToken = "COMBO_POINTS"
    local rows = M.ColorsPage.ClassPowerRows()
    for _, bad in ipairs({ "colors", "modes" }) do
        bars.classPowerComboPointColorMode = "default"
        bars.classPowerSlotColorModes = bad == "modes" and 42 or { HOLY_POWER = "ramp" }
        g.classPowerColorOverrides = bad == "colors" and true or { HOLY_POWER = { .3, .2, .1 } }
        rows.slots[1].set(.5, .4, .3)
        local r, green, b = rows.slots[1].get()
        assert(r == .5 and green == .4 and b == .3 and rows.slotMode.get() == "custom", "unusable slot after import")
        if bad == "colors" then
            assert(bars.classPowerSlotColorModes.HOLY_POWER == "ramp", "lost unrelated resource mode")
        else
            assert(g.classPowerColorOverrides.HOLY_POWER[1] == .3, "lost unrelated color")
        end
    end
end
print("PASS visible geometry controls, shared colors and Player link")

-- No class resource is Astral Power: its color belongs to the power bar, so only that list offers it.
do
    local offered, power = {}, {}
    for _, item in ipairs(M.ColorsPage.COLOR_CP_TOKENS) do offered[item.value] = true end
    for _, item in ipairs(M.ColorsPage.COLOR_DATA.POWER_TOKENS) do power[item.value] = true end
    assert(not offered.ASTRAL_POWER, "Class Resource Colors offers Astral Power, which colors nothing")
    assert(power.LUNAR_POWER, "Power Bar Colors lost Astral Power")
    for _, token in ipairs({ "AP_PREDICTION", "ECLIPSE_SOLAR", "ECLIPSE_LUNAR", "ECLIPSE_CA" }) do
        assert((offered[token] == true) == mw.core.Client.SupportsClassResource(token), "Class Resource Colors: " .. token)
    end
    -- A menu saved with that choice opens on the default; any other saved choice stays.
    local character = mw.env.MSUF_GlobalDB.char[mw.core.PublicGlobals.MSUF_GetCharKey()]
    local state = M.EnsurePersistentMenuState()
    for saved, expected in pairs({ ASTRAL_POWER = "COMBO_POINTS", MANA = "MANA" }) do
        character.menu2State = { version = 8, colorsCPToken = saved }
        M.EnsurePersistentMenuState()
        assert(M.colorsCPToken == expected, "saved resource choice " .. saved .. " opens " .. tostring(M.colorsCPToken))
    end
    character.menu2State = state
    M.EnsurePersistentMenuState()
end
print("PASS Astral Power has one color")

-- An entry that colors a part of another bar has no background: its swatch and reset are off on the page and in the editor's rows.
do
    local page = M.ColorsPage
    local rows = page.ClassPowerRows()
    local without = { MAELSTROM_ABOVE_5 = true, AP_PREDICTION = true, EBON_MIGHT = true, RESOURCE_TEXT = true,
        ECLIPSE_SOLAR = client ~= "Mists", ECLIPSE_LUNAR = client ~= "Mists", ECLIPSE_CA = client ~= "Mists" }
    local old = M.colorsCPToken
    assert(M.Open("opt_colors") ~= false)
    M.ColorsSetPainterCategory("resources")
    M.Widgets.EnsureSectionContent(assert(M.cache.opt_colors.sections.colors_class_power))
    local function Control(path) return assert(M.RuntimeControlCatalog.Get(page.Meta(path).controlId), path .. " is missing").widget end
    local swatch, reset = Control("class_power.editor.background_color"), Control("class_power.editor.reset_background")
    for _, item in ipairs(page.COLOR_CP_TOKENS) do
        M.colorsCPToken = item.value
        M.Refresh(M.cache.opt_colors.ctx)
        local has = not without[item.value]
        assert(rows.background.enabled() == has and rows.resetBackground.enabled() == has, item.value .. ": wrong background row")
        assert(swatch:IsEnabled() == has and reset:IsEnabled() == has, item.value .. ": wrong background swatch on the Colors page")
        local targets = M.ResolveContextColorReferences("class_power.current", { resourceToken = item.value })
        local second = targets[2] and targets[2]._msuf2ContextColorId == "class_power.background." .. item.value
        assert((second == true) == has, item.value .. ": wrong color choices")
    end
    M.colorsCPToken = old
    M.Refresh(M.cache.opt_colors.ctx)
end
print("PASS background only for resources that paint one")

-- Elemental and Enhancement share a power token, not a color: the part edits the entry of the resource it shows.
if client == "Mainline" then
    local spec = 1
    local shaman = World.Open(root, client, { page = "home", beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.UnitClass = function() return "Shaman", "SHAMAN", 7 end
        world.env.C_SpecializationInfo.GetSpecialization = function() return spec end
        world.env.C_SpellBook.IsSpellKnown = function() return true end
    end })
    local M, db = shaman.M, shaman.env.MSUF_DB
    db.bars.showEleMaelstrom = true
    shaman.core.Require("MSUF_ClassPower_Refresh", "Shaman resource colors")()
    local function Resource(index)
        spec, M.colorsCPToken = index, "COMBO_POINTS"
        assert(M.EditorPilot.Open("player", "Class resource"))
        M.ClassPowerWorkspace.EditorActions(M.cache.uf_editor.editorUI, { key = "Class resource" }, {})
        return M.GetClassPowerPreviewSpec().key, M.colorsCPToken
    end
    local key, token = Resource(1)
    assert(key == "shaman_elemental" and token == "MAELSTROM_POWER", "Elemental edits " .. key .. " / " .. token)
    local rows = M.ColorsPage.ClassPowerRows()
    local function Shows(row, r, g, b, when)
        local cr, cg, cb = row.get()
        assert(cr == r and cg == g and cb == b, when .. (": the swatch shows %s %s %s"):format(cr, cg, cb))
    end
    -- Unset, the bar takes Maelstrom Weapon's color, so the swatch shows that one.
    db.general.classPowerColorOverrides = { MAELSTROM = { .1, .8, .2 } }
    db.general.classPowerBgColorOverrides = { MAELSTROM = { .2, .3, .4 } }
    Shows(rows.color, .1, .8, .2, "unset fill")
    Shows(rows.background, .2, .3, .4, "unset background")
    rows.color.set(.9, .2, .1)
    rows.background.set(.4, .5, .6)
    Shows(rows.color, .9, .2, .1, "own fill")
    Shows(rows.background, .4, .5, .6, "own background")
    assert(db.general.classPowerColorOverrides.MAELSTROM[1] == .1, "Maelstrom Power changed Maelstrom Weapon")
    key, token = Resource(2)
    assert(key == "shaman_enhancement" and token == "MAELSTROM", "Enhancement edits " .. key .. " / " .. token)
    print("PASS Shaman resource colors")
end
