-- Detached Power geometry through the real client graph, menu and previews.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor, selected = arg[2] or "Mainline", arg[3]
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MenuWorld.Open(root, flavor, { page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true, beforeCore = function(world)
    MenuWorld.InstallNativeUnitInputs(world)
    world.widgets.Methods.GetLeft = function(frame) return frame.left or 0 end
    world.widgets.Methods.GetBottom = function(frame) return frame.bottom or 0 end
    world.widgets.Methods.GetRect = function(frame) return frame:GetLeft(), frame:GetBottom(), math.max(1,frame:GetWidth()), math.max(1,frame:GetHeight()) end
    world.widgets.Methods.GetCenter = function(frame)
        return (tonumber(frame.left) or 0) + (tonumber(frame.width) or 0) / 2,
            (tonumber(frame.bottom) or 0) + (tonumber(frame.height) or 0) / 2
    end
end })
local env, core, M = mw.env, mw.core, mw.M
-- Native frame/text lifecycle is covered by its own smokes; geometry below applies Power directly.
env.MSUF_UFCore_NotifyConfigChanged = function() end
core.UF.Config.Refresh()
local cases = 0
local function Check(ok, message)
    assert(ok, flavor .. ": " .. message)
    cases = cases + 1
end
local function Configure(width, height, vertical, reverse, anchor)
    local player, bars = env.MSUF_DB.player, env.MSUF_DB.bars
    player.showPower, player.showPowerBar, player.powerBarDetached = true, true, true
    player.detachedPowerBarShape = "BAR"
    player.detachedPowerBarWidth, player.detachedPowerBarHeight = width, height
    player.detachedPowerBarSyncClassPower, player.detachedPowerBarAnchorToClassPower = false, anchor == true
    player.verticalFillBars, player.reverseFillBars = vertical, reverse
    bars.detachedPowerBarWidthMode = nil
    core.UF.Config.Refresh()
    return player, bars
end
local function Control(page, key, id, section, prepare)
    local target = { controlId = id, settingKey = key, sectionId = section,
        prepareKind = prepare and "classPowerWorkspace", prepareValue = prepare }
    local selectedPage, found, exact = M.Search._RoutingAPI.OpenSearchTarget(page, "unrelated", "", nil, nil, target)
    Check(selectedPage and found and exact, "exact route missing for " .. key)
    mw:RunTimers()
    local ui = M.cache.uf_editor.editorUI
    for _, row in ipairs(ui.partByKey.Power.settings) do
        local shown = type(row.editorTwin) == "table" and row.editorTwin or row
        local widget = row.control == id and ui.unitEditorWidgets[shown.key]
        if widget then return widget end
    end
    error("control missing: " .. id)
end
local function Choose(picker, value)
    Check(picker:IsVisible() and picker:IsEnabled(), "Width mode is not reachable")
    picker:Click("LeftButton")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Item and row._msuf2Index and row._msuf2Value == value and row:IsVisible() then
            row:Click("LeftButton")
            mw:RunTimers()
            return
        end
    end
    error("missing width option " .. value)
end
local function RunControls()
    Configure(275, 6, false, false, true)
    -- A cold, unsized editor answers "layout": the exact route needs a laid-out body to reveal the row.
    local ui = assert(M.EditorPilot.Open("player", "Power"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    mw:RunTimers()
    local visibleShapeRows = 0
    for _, row in ipairs(ui.partByKey.Power.settings) do
        if row.savedKey == "player.detachedPowerBarShape" and not row.editorTwin then
            visibleShapeRows = visibleShapeRows + 1
        end
    end
    Check(visibleShapeRows == 1, "expected 1 visible detached power shape row, got " .. visibleShapeRows)
    for _, page in ipairs({ "uf_player", "classpower" }) do
        local prefix = page == "uf_player" and "menu2.uf_player.unit.power." or "menu2.classpower.advanced.detached.power.layout."
        local section = page == "uf_player" and "power_bar" or "classpower_detached_power"
        local prepare = page == "classpower" and "power" or nil
        for _, field in ipairs({ { "Width", 10, 800 }, { "Height", 2, 800 } }) do
            local suffix = page == "uf_player" and ("detachedpowerbar" .. field[1]:lower()) or field[1]:lower()
            local key = "player.detachedPowerBar" .. field[1]
            local widget = Control(page, key, prefix .. suffix, section, prepare)
            Check(widget:IsEnabled() == true, page .. " " .. field[1] .. " disabled while anchored in Manual mode")
            local low, high = widget:GetMinMaxValues()
            Check(low == field[2] and high == field[3], page .. " " .. field[1] .. " limits " .. low .. ".." .. high)
            local value = field[1] == "Width" and 10 or 200
            widget.editBox:SetText(tostring(value))
            widget.editBox:GetScript("OnEnterPressed")(widget.editBox)
            -- The native Slider emits this event when SetValue accepts the edit.
            MenuWorld.FireScript(widget, "OnValueChanged", widget:GetValue())
            Check(env.MSUF_DB.player["detachedPowerBar" .. field[1]] == value, page .. " typed " .. field[1] .. " lost")
        end
    end
    Check(env.MSUF_DB.player.detachedPowerBarSyncClassPower == false, "manual width kept Class Resource sync")
    -- Non-Manual Width mode disables Detached bar width with a clickable Width mode: Manual reason; Manual unlocks it.
    local widthWidget = Control("uf_player", "player.detachedPowerBarWidth", "menu2.uf_player.unit.power.detachedpowerbarwidth", "power_bar")
    local width, mode
    for _, setting in ipairs(ui.partByKey.Power.settings) do
        if not setting.editorTwin and setting.savedKey == "player.detachedPowerBarWidth" then width = setting end
        if setting.savedKey == "bars.detachedPowerBarWidthMode" then mode = setting end
    end
    -- Without a Cooldown Manager the mode only comes with an imported profile, and its row is listed until Manual is picked.
    if core.Client.HostsCooldownManager then Choose(assert(ui.unitEditorWidgets[mode.key]), "cooldown")
    else
        env.MSUF_DB.bars.detachedPowerBarWidthMode = "cooldown"
        ui:RefreshSelection()
        mw:RunTimers()
    end
    local picker = assert(ui.unitEditorWidgets[mode.key], "no way out of the saved width mode")
    Check(widthWidget:IsEnabled() == false, "Manual width stayed enabled in Main Cooldowns mode")
    local reasonText = M.Widgets.DisabledReasonText(widthWidget)
    Check(type(reasonText) == "string" and reasonText:find("Manual", 1, true) ~= nil, "missing Width mode: Manual reason")
    Check(not widthWidget.editBox:IsEnabled(), "disabled width still accepts typed values")
    local link = ui.currentRows.widgets[width.key].needsLine
    Check(link and link:IsVisible() and link.goal and link.goal.key == mode.key, "width link is missing or targets a different mode")
    M.ClearHistory()
    MenuWorld.FireScript(link, "OnClick", "LeftButton")
    mw:RunTimers()
    Check(ui.inspectedSetting == mode and M.GetHistoryState().undoCount == 0, "reason link edited a value or missed Width mode")
    Choose(picker, "manual")
    Check(widthWidget:IsEnabled() and widthWidget.editBox:IsEnabled(), "Manual width stayed disabled after switching back to Manual")
    Check(not link:IsVisible() and M.GetHistoryState().undoCount == 1, "manual selection left a stale link or extra history")
    Check(M.Undo(), "cannot undo the width source")
    mw:RunTimers()
    Check(not widthWidget:IsEnabled() and link:IsVisible(), "Undo did not relock manual width")
    Check(M.Redo(), "cannot redo the width source")
    mw:RunTimers()
    Check(widthWidget:IsEnabled() and not link:IsVisible(), "Redo did not unlock manual width")
    -- A refresh triggered by an external change must give the same result.
    env.MSUF_DB.bars.detachedPowerBarWidthMode = "utility"
    ui:RefreshSelection()
    Check(not widthWidget:IsEnabled() and link:IsVisible(), "external width source did not disable typed width")
    env.MSUF_DB.bars.detachedPowerBarWidthMode = nil
    ui:RefreshSelection()
    Check(widthWidget:IsEnabled() and not link:IsVisible(), "external return to Manual left width disabled")
end
local function RunRuntime()
    local profile = M.DeepCopy(env.MSUF_DB)
    local look = M.DeepCopy(profile)
    profile.player.detachedPowerBarOriginX, profile.player.detachedPowerBarOriginY = 25, -72
    look.player.detachedPowerBarOriginX, look.player.detachedPowerBarOriginY = 170, 210
    M.Looks.Merge(profile, look, false)
    Check(profile.player.detachedPowerBarOriginX == 25 and profile.player.detachedPowerBarOriginY == -72,
        "applying a look moved free Player power")
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame:SetSize(40, 200)
    frame.MSUFUnitKey, frame.unit = "player", "player"
    core.UF.AttachFrame(frame, { scope = "unit" })
    for _, size in ipairs({ { 275, 6 }, { 20, 80 }, { 10, 200 }, { 10, 800 }, { 800, 2 } }) do
        for _, vertical in ipairs({ false, true }) do
            for _, reverse in ipairs({ false, true }) do
                Configure(size[1], size[2], vertical, reverse)
                local spec = core.UF.Config.GetSpec("player")
                spec.enabled, spec.power.enabled = true, true
                core.UF.Elements.Power.Apply(frame, spec)
                local bar = frame.targetPowerBar
                Check(bar:GetWidth() == size[1] and bar:GetHeight() == size[2], "runtime geometry changed")
                Check(bar._msufPowerOrientation == (vertical and "VERTICAL" or "HORIZONTAL"), "runtime axis changed")
                Check(bar._msufReverseFill == reverse, "runtime reverse fill changed")
            end
        end
    end
end
local function UnitPreview(anchored)
    local parent = env.CreateFrame("Frame", nil, env.UIParent); parent:SetSize(900, 400)
    local panel = env.CreateFrame("Frame", nil, env.UIParent)
    panel._msufGetCurrentKey = function() return "player" end
    local box = core.UFPreview._BuildPreview(parent, panel, 900, 400)
    box:Show(); box.canvas:SetSize(600, 260)
    for _, size in ipairs({ { 275, 6 }, { 20, 80 }, { 10, 200 }, { 10, 800 }, { 800, 2 } }) do
        for _, vertical in ipairs({ false, true }) do
            for _, reverse in ipairs({ false, true }) do
                Configure(size[1], size[2], vertical, reverse, anchored)
                core.UFPreview.Refresh(box, "SETTINGS")
                local bar = box.mock._body.targetPowerBar
                local scale = bar:GetWidth() / size[1]
                Check(math.abs(bar:GetHeight() / size[2] - scale) < .001, "unit preview aspect ratio clipped")
                Check(math.abs(box._runtimeDetachedPowerW - size[1]) < .001, "unit preview width clipped")
                Check(bar._msufPowerOrientation == (vertical and "VERTICAL" or "HORIZONTAL"), "unit preview axis changed")
                Check(bar._msufReverseFill == reverse, "unit preview reverse ignored")
                Check(box._msufPreviewScene.detachedH == size[2], "unit preview fit clipped the detached height")
            end
        end
    end
    return box
end
local function RunUnitPreview() UnitPreview(false) end
-- The Class Resource anchor is a frame-preview state of the same detached bar; the page's own preview is gone.
local function RunClassPreview()
    local box = UnitPreview(true)
    for _, shape in ipairs({ "ROUND", "CRYSTAL", "ORB" }) do
        local player = Configure(40, 60, true, true, true)
        player.detachedPowerBarShape, player.detachedPowerOrbSize = shape, 54
        core.UF.Config.Refresh(); core.UFPreview.Refresh(box, "SETTINGS")
        local bar = box.mock._body.targetPowerBar
        Check(shape ~= "ORB" or math.abs(bar:GetWidth() - bar:GetHeight()) < .001, "orb dimensions changed")
        Check(bar._msufPowerOrientation == (shape == "ORB" and "VERTICAL" or "HORIZONTAL"), "shape axis changed")
    end
end
local function RunWidthSources()
    local player, bars = Configure(10, 200, true, false)
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame:SetSize(40, 200); frame.MSUFUnitKey, frame.unit = "player", "player"
    core.UF.AttachFrame(frame, { scope = "unit" })
    core.UF.Elements.Power.Apply(frame, core.UF.Config.GetSpec("player"))
    local previousClass, previousResolver = rawget(env, "MSUF_ClassPowerContainer"), rawget(env, "EssentialCooldownViewer")
    local anchor = env.CreateFrame("Frame", nil, env.UIParent)
    anchor:SetSize(92, 12); anchor._msufAnchorOnly = true; anchor:Show()
    local cooldown = env.CreateFrame("Frame", nil, env.UIParent); cooldown:SetSize(135, 20); cooldown:Show()
    env.MSUF_ClassPowerContainer = anchor
    env.EssentialCooldownViewer = cooldown
    local function Width(expected, label)
        core.UF.Config.Refresh()
        local power = core.UF.Config.GetSpec("player").power
        Check(core.UF.Elements.Power.ResolveDetachedWidth(frame, power) == expected, label .. " runtime width")
        Check(M.ClassPowerPreview.ResolveDetachedPowerWidth({ widthMode = bars.detachedPowerBarWidthMode,
            syncClass = player.detachedPowerBarSyncClassPower ~= false, classWidth = 92,
            explicitWidth = player.detachedPowerBarWidth, manualWidth = player.detachedPowerBarWidth,
            frameWidth = core.UF.Config.GetSpec("player").width }) == expected, label .. " fallback preview width")
    end
    Width(10, "manual")
    player.detachedPowerBarSyncClassPower = true; Width(92, "Class Resource sync")
    bars.detachedPowerBarWidthMode = "cooldown"; Width(135, "Cooldown source wins")
    cooldown:Hide(); Width(92, "hidden Cooldown falls back to Class Resource")
    -- MSUF Suite Cooldown Manager anchors are recognized on demand even when Blizzard's viewers are hidden
    -- and no prior AnchorChanged notification has fired yet; live resizes propagate to the detached bar.
    local suiteAnchors = {}
    local prevSuite = rawget(env, "MSUFSuite")
    local suiteEss = env.CreateFrame("Frame", nil, env.UIParent); suiteEss:SetSize(187, 36); suiteEss:Show()
    local suiteUti = env.CreateFrame("Frame", nil, env.UIParent); suiteUti:SetSize(152, 32); suiteUti:Show()
    local suiteBuf = env.CreateFrame("Frame", nil, env.UIParent); suiteBuf:SetSize(128, 32); suiteBuf:Show()
    local suiteReads = 0
    env.MSUFSuite = {
        API = {
            version = 1,
            HasCooldownAnchor = function() return true end,
            GetCooldownAnchorFrame = function(name) suiteReads = suiteReads + 1 return suiteAnchors[name] end,
        },
    }
    -- Observer retries after an initially missing Suite anchor appears.
    player.detachedPowerBarSyncClassPower = false
    bars.detachedPowerBarWidthMode = "cooldown"
    core.UF.Config.Refresh()
    local missingEssential = env.EssentialCooldownViewer
    env.EssentialCooldownViewer = nil
    Check(env.MSUF_EnsureCooldownWidthObservers(true) == false, "observer scan before Suite anchor exists")
    env.EssentialCooldownViewer = missingEssential
    suiteAnchors.EssentialCooldownViewer = suiteEss
    suiteAnchors.UtilityCooldownViewer = suiteUti
    suiteAnchors.BuffIconCooldownViewer = suiteBuf
    local classic = flavor ~= "Mainline" and flavor ~= "Forever"
    local previousUtility, previousBuff = env.UtilityCooldownViewer, env.BuffIconCooldownViewer
    if classic then
        -- Suite is unavailable on Classic even if another addon supplies a same-named table.
        for name in pairs(suiteAnchors) do Check(not env.MSUF_GetSuiteCooldownAnchor(name), "unexpected Suite provider: " .. name) end
        Check(env.MSUF_GetActiveCooldownAnchorProvider() ~= "MSUF_Suite_CooldownManager", "Classic activated Suite CDM")
        Width(10, "absent cooldown anchor uses manual width")
        -- Exercise the same observer and geometry with ordinary named frame fixtures.
        env.EssentialCooldownViewer, env.UtilityCooldownViewer, env.BuffIconCooldownViewer = suiteEss, suiteUti, suiteBuf
    else
        Check(env.MSUF_GetSuiteCooldownAnchor("EssentialCooldownViewer") == suiteEss, "Suite Essential anchor recognized on demand")
        Check(env.MSUF_GetActiveCooldownAnchorProvider() == "MSUF_Suite_CooldownManager", "active provider recognizes Suite CDM")
    end
    Width(187, "Essential Cooldowns width")
    bars.detachedPowerBarWidthMode = "utility"; Width(152, "Utility Cooldowns width")
    bars.detachedPowerBarWidthMode = "tracked_buffs"; Width(128, "Tracked Buffs width")
    -- Live resize of Suite Utility bar refreshes detached power bar width without needing a source identity change.
    local prevPlayer = core.UF.frames.player
    core.UF.frames.player = frame
    bars.detachedPowerBarWidthMode = "utility"
    core.UF.Config.Refresh()
    local spec = core.UF.Config.GetSpec("player")
    frame.MSUFSpec = spec
    core.UF.Elements.Power.Apply(frame, spec)
    Check(frame.targetPowerBar:GetWidth() == 152, "live bar applied Utility width")
    -- A texture layer with Width 0 on this bar is as wide as the bar, whatever moves the bar's width source.
    player.texLayerEnabled, player.texLayerVisibility, player.texLayerSourceMode = true, "ALWAYS", "SHAREDMEDIA"
    player.texLayerAnchorTarget, player.texLayerWidth, player.texLayerHeight, player.texLayerEdgeAttach = "POWER", 0, 0, "RIGHT"
    core.TextureLayer.ApplyToUnitFrame(frame)
    local function LayerFollows(width, label)
        local layer = frame._msufTexLayers[1]
        local _, target, _, x = layer:GetPoint(1)
        Check(frame.targetPowerBar:GetWidth() == width and target == frame.targetPowerBar and layer:GetWidth() == width
            and x == width / 2, ("%s: the bar is %s wide, its texture layer %s at %s"):format(label,
            tostring(frame.targetPowerBar:GetWidth()), tostring(layer:GetWidth()), tostring(x)))
    end
    LayerFollows(152, "Utility width")
    Check(env.MSUF_EnsureCooldownWidthObservers() == true, "observer scan retried once the anchor became usable")
    suiteUti:SetSize(174, 32)
    MenuWorld.FireScript(suiteUti, "OnSizeChanged", 174, 32)
    mw:RunTimers()
    Check(frame.targetPowerBar:GetWidth() == 174, "Utility resize updated detached power bar width")
    LayerFollows(174, "Utility resize")
    suiteUti:SetSize(181, 32)
    core.UF.Elements.Power.Apply(frame, spec)
    LayerFollows(181, "power layout refresh")
    -- A free bar keeps the source's screen width, so another MSUF scale gives it another width when Player is placed again.
    Check(spec.power.detachedScreen == true, "the bar is not placed on the screen")
    suiteUti:SetSize(240, 32)
    for _, step in ipairs({ { 0.8, 300 }, { 1.25, 192 }, { 1, 240 } }) do
        frame:SetScale(step[1])
        core.UF.Elements.Power.SettleFreeLayout(frame)
        LayerFollows(step[2], "MSUF scale " .. step[1])
    end
    bars.detachedPowerBarWidthMode, player.detachedPowerBarSyncClassPower = nil, true
    core.UF.Config.Refresh()
    frame.MSUFSpec = core.UF.Config.GetSpec("player")
    core.UF.Elements.Power.Apply(frame, frame.MSUFSpec)
    anchor:SetSize(110, 12)
    core.UF.Elements.Power.RefreshDetachedSyncedWidth(frame)
    LayerFollows(110, "Class Resource resize")
    player.texLayerEnabled = false
    if classic then
        Check(suiteReads == 0, "Classic queried the Suite API")
        env.EssentialCooldownViewer, env.UtilityCooldownViewer, env.BuffIconCooldownViewer = cooldown, previousUtility, previousBuff
    end
    core.UF.frames.player = prevPlayer
    for k in pairs(suiteAnchors) do suiteAnchors[k] = nil end
    env.MSUFSuite = prevSuite
    bars.detachedPowerBarWidthMode, player.detachedPowerBarSyncClassPower = nil, false
    Width(10, "manual restored")
    player.detachedPowerBarWidth = nil
    core.UF.Config.Refresh()
    Check(player.detachedPowerBarWidth == nil, "compiling an old profile materialized an optional width")
    env.MSUF_ClassPowerContainer, env.EssentialCooldownViewer = previousClass, previousResolver
end
local function RunPopups()
    Configure(10, 200, true, false)
    local UF, EM = core.UF, env.MSUF_EM2
    local previousApply, previousOwner = UF.Apply, UF.frames.player
    local owner = env.CreateFrame("Button", nil, env.UIParent)
    owner:SetSize(40, 200); owner.MSUFUnitKey, owner.unit = "player", "player"
    UF.AttachFrame(owner, { scope = "unit" }); UF.frames.player = owner
    UF.Apply = function() return true end
    Check(EM.State.Enter("player"), "popup Edit Mode entry")
    mw:RunTimers()
    for _, key in ipairs({ "player", "power_player" }) do
        Configure(10, 200, true, false)
        UF.Elements.Power.Apply(owner, UF.Config.GetSpec("player")); owner.targetPowerBar:Show()
        Check(EM.Popups.Open(key), key .. " popup did not open")
        local popup
        local name = key == "player" and "MSUF_EM2_UnitPopup" or "MSUF_EM2_ResourcePopup"
        for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == name then popup = frame end end
        Check(popup ~= nil, key .. " popup fixture missing")
        local width = key == "player" and popup.dpbWBox or popup.wBox
        local height = key == "player" and popup.dpbHBox or popup.hBox
        Check(tonumber(width:GetText()) == 10 and tonumber(height:GetText()) == 200, key .. " popup sync clipped dimensions")
        for _, size in ipairs({ { 10, 800 }, { 800, 2 }, { 0, 1000, 10, 800 }, { 275, 6 } }) do
            width:SetText(tostring(size[1])); height:SetText(tostring(size[2]))
            height:GetScript("OnEnterPressed")(height)
            local player = env.MSUF_DB.player
            Check(player.detachedPowerBarWidth == (size[3] or size[1])
                and player.detachedPowerBarHeight == (size[4] or size[2]), key .. " popup typed dimensions clipped")
            UF.Config.Refresh(); UF.Elements.Power.Apply(owner, UF.Config.GetSpec("player"))
        end
        popup:Hide()
    end
    -- Narrow auto-fit class resources (< 30 px) keep their width mode on X-only edits.
    do
        local prevContainer, bars = env.MSUF_ClassPowerContainer, env.MSUF_DB.bars
        local container = env.CreateFrame("Frame", nil, env.UIParent)
        container:SetSize(21, 3); container:Show()
        env.MSUF_ClassPowerContainer = container
        bars.classPowerWidthMode, bars.classPowerWidth, bars.classPowerOffsetX = "auto_pips", 220, 0
        Check(EM.Popups.Open("classpower"), "classpower popup did not open")
        local popup
        for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == "MSUF_EM2_ResourcePopup" then popup = frame end end
        Check(popup ~= nil and tonumber(popup.wBox:GetText()) == 21, "classpower popup did not display narrow width")
        popup.xBox:SetText("1")
        popup.xBox:GetScript("OnEnterPressed")(popup.xBox)
        Check(bars.classPowerOffsetX == 1 and bars.classPowerWidthMode == "auto_pips" and bars.classPowerWidth == 220,
            "classpower X edit converted narrow auto-fit to " .. tostring(bars.classPowerWidthMode) .. "/" .. tostring(bars.classPowerWidth))
        popup.wBox:SetText("42")
        popup.wBox:GetScript("OnEnterPressed")(popup.wBox)
        Check(bars.classPowerWidthMode == "custom" and bars.classPowerWidth == 42,
            "classpower explicit width edit did not switch to custom 42")
        popup:Hide()
        env.MSUF_ClassPowerContainer = prevContainer
    end
    -- Detached Player Orb edits orb size (20-160) in both popups without touching bar dimensions or sync.
    do
        local player, bars = env.MSUF_DB.player, env.MSUF_DB.bars
        player.detachedPowerBarShape = "ORB"
        player.detachedPowerOrbSize = 54
        player.detachedPowerBarWidth, player.detachedPowerBarHeight = 180, 8
        player.detachedPowerBarSyncClassPower, bars.detachedPowerBarWidthMode = true, nil
        core.UF.Config.Refresh()
        owner.MSUFSpec = UF.Config.GetSpec("player")
        UF.Elements.Power.Apply(owner, owner.MSUFSpec); owner.targetPowerBar:Show()
        for _, case in ipairs({ { "player", "MSUF_EM2_UnitPopup", "dpbOrbRow", "dpbWHRow", "dpbSyncBtn", "dpbOrbBox", 64 },
            { "power_player", "MSUF_EM2_ResourcePopup", "orbRow", "whRow", "syncBtn", "orbBox", 72 } }) do
            Check(EM.Popups.Open(case[1]), case[1] .. " orb popup did not open")
            local popup
            for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == case[2] then popup = frame end end
            Check(popup and popup[case[3]] and popup[case[3]]:IsShown(), case[1] .. " orb size row missing")
            Check(not popup[case[4]]:IsShown() and not popup[case[5]]:IsShown(), case[1] .. " bar size/sync stayed visible for orb")
            local box = popup[case[6]]
            box:SetText(tostring(case[7]))
            box:GetScript("OnEnterPressed")(box)
            core.UF.Config.Refresh()
            owner.MSUFSpec = UF.Config.GetSpec("player")
            UF.Elements.Power.Apply(owner, owner.MSUFSpec)
            Check(player.detachedPowerOrbSize == case[7]
                and owner.targetPowerBar:GetWidth() == case[7] and owner.targetPowerBar:GetHeight() == case[7],
                case[1] .. " orb size did not apply live: " .. tostring(player.detachedPowerOrbSize))
            Check(player.detachedPowerBarWidth == 180 and player.detachedPowerBarHeight == 8
                and player.detachedPowerBarSyncClassPower == true,
                case[1] .. " orb resize modified bar dimensions or width sync")
            popup:Hide()
        end
        -- Reopening after returning to Bar restores normal width/height controls.
        player.detachedPowerBarShape = "BAR"
        core.UF.Config.Refresh()
        owner.MSUFSpec = UF.Config.GetSpec("player")
        UF.Elements.Power.Apply(owner, owner.MSUFSpec)
        Check(EM.Popups.Open("power_player"), "bar popup did not reopen after orb")
        local resPopup
        for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == "MSUF_EM2_ResourcePopup" then resPopup = frame end end
        Check(resPopup.whRow:IsShown() and not resPopup.orbRow:IsShown() and resPopup.syncBtn:IsShown(),
            "reused resource popup did not restore bar controls after orb")
        resPopup:Hide()
    end
    EM.State.Exit("test")
    UF.Apply, UF.frames.player = previousApply, previousOwner
end
-- A width edit in Target must not silently switch the source for every other unit.
local function RunSharedWidth()
    local player, bars = Configure(275, 6, false, false)
    player.enabled, player.showPowerBar, player.powerBarDetached = false, false, false
    local target = env.MSUF_DB.target
    target.enabled, target.showPowerBar, target.powerBarDetached = true, true, true
    target.detachedPowerBarWidth, bars.detachedPowerBarWidthMode = 195, "utility"
    core.UF.Config.Refresh()
    local ui = assert(M.EditorPilot.Open("target", "Power"))
    ui.body:SetSize(940, 500)
    ui:Layout()
    local key = "menu2.uf_target.unit.power.detachedpowerbarwidth"
    assert(ui:Reveal("target", "Power", key))
    mw:RunTimers()
    local slider, link = ui.unitEditorWidgets[key], ui.currentRows.widgets[key].needsLine
    Check(not slider:IsEnabled() and not slider.editBox:IsEnabled(), "Target can overwrite shared source")
    Check(link and link:IsVisible() and link.goal, "Target is trapped behind a disabled Player")
    M.ClearHistory()
    MenuWorld.FireScript(link, "OnClick", "LeftButton")
    mw:RunTimers()
    Check(ui.scope == "target" and ui.inspectedSetting.savedKey == "bars.detachedPowerBarWidthMode"
        and M.GetHistoryState().undoCount == 0, "source link left Target or changed the source")
    local picker = ui.unitEditorWidgets[ui.inspectedSetting.key]
    local title = picker._msuf2Title or picker._msuf2Label
    Check(title:GetText():find(M.Tr("Global"), 1, true), "shared selector looks unit-specific")
    Choose(picker, "manual")
    Check(slider:IsEnabled() and not link:IsVisible(), "Target width still locked in Manual")
    slider.editBox:SetText("320")
    slider.editBox:GetScript("OnEnterPressed")(slider.editBox)
    MenuWorld.FireScript(slider, "OnValueChanged", slider:GetValue())
    mw:RunTimers()
    local function State(width, source)
        local db = env.MSUF_DB
        Check(db.player.detachedPowerBarWidth == 275 and db.target.detachedPowerBarWidth == width
            and db.bars.detachedPowerBarWidthMode == source, "width and source did not change independently")
    end
    State(320, nil)
    assert(M.Undo())
    mw:RunTimers()
    State(195, nil)
    assert(M.Undo())
    mw:RunTimers()
    State(195, "utility")
    Check(not slider:IsEnabled() and ui.scope == "target", "undo left the wrong unit or gate")
    -- Both Edit Mode popups honor the same global width source contract as Menu2.
    local UF, EM = core.UF, env.MSUF_EM2
    local prevApply, prevTarget, prevViewer = UF.Apply, UF.frames.target, env.UtilityCooldownViewer
    local viewer = env.CreateFrame("Frame", nil, env.UIParent)
    viewer:SetSize(152, 20); viewer:Show()
    env.UtilityCooldownViewer = viewer
    local owner = env.CreateFrame("Button", nil, env.UIParent)
    owner:SetSize(220, 40); owner.MSUFUnitKey, owner.unit = "target", "target"
    UF.AttachFrame(owner, { scope = "unit" }); UF.frames.target = owner
    UF.Apply = function() return true end
    core.UF.Config.Refresh()
    owner.MSUFSpec = UF.Config.GetSpec("target")
    UF.Elements.Power.Apply(owner, owner.MSUFSpec); owner.targetPowerBar:Show()
    Check(EM.State.Enter("target"), "shared width Edit Mode entry")
    mw:RunTimers()
    for _, popKey in ipairs({ "target", "power_target" }) do
        Check(EM.Popups.Open(popKey), popKey .. " popup did not open under utility source")
        local popup, name = nil, popKey == "target" and "MSUF_EM2_UnitPopup" or "MSUF_EM2_ResourcePopup"
        for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == name then popup = frame end end
        Check(popup ~= nil, popKey .. " popup frame missing")
        local widthBox = popKey == "target" and popup.dpbWBox or popup.wBox
        local xBox = popKey == "target" and popup.dpbXBox or popup.xBox
        Check(not widthBox:IsEnabled(), popKey .. " width box stayed enabled under global utility source")
        widthBox:SetText("153")
        widthBox:GetScript("OnEnterPressed")(widthBox)
        xBox:SetText("2")
        xBox:GetScript("OnEnterPressed")(xBox)
        State(195, "utility")
        popup:Hide()
    end
    -- Switching explicitly back to Manual unlocks Target's local Edit Mode width again.
    bars.detachedPowerBarWidthMode = nil
    core.UF.Config.Refresh()
    Check(EM.Popups.Open("power_target"), "power_target popup did not reopen in manual mode")
    local resPopup
    for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == "MSUF_EM2_ResourcePopup" then resPopup = frame end end
    Check(resPopup.wBox:IsEnabled(), "power_target width box stayed disabled in manual mode")
    resPopup.wBox:SetText("210")
    resPopup.wBox:GetScript("OnEnterPressed")(resPopup.wBox)
    State(210, nil)
    resPopup:Hide()
    EM.State.Exit("test")
    UF.Apply, UF.frames.target, env.UtilityCooldownViewer = prevApply, prevTarget, prevViewer
end
local tests = { controls = RunControls, runtime = RunRuntime, unit = RunUnitPreview,
    linked = RunClassPreview, sources = RunWidthSources, popups = RunPopups, shared = RunSharedWidth }
for _, name in ipairs({ "controls", "runtime", "unit", "linked", "sources", "popups", "shared" }) do
    if not selected or selected == name then tests[name]() end
end
print("detached_power_geometry_smoke: " .. flavor .. " PASS (" .. cases .. " assertions)")
