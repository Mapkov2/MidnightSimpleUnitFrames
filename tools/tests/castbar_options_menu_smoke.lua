local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Forever"
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local mw = MW.Open(root, flavor, { page = "uf_player", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world) MW.InstallNativeUnitInputs(world) end })
local core, M, env = mw.core, mw.M, mw.env
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
local function Find(key)
    for _, frame in ipairs(mw.world.widgets.frames) do
        local action = frame._msuf2CommandAction
        if action and action.settingKey == key then return frame end
    end
end
-- The target-name switch is the Cast target text part's presence, toggled in CheckEditorDetails below; the rank row is
-- only offered on clients that have spell ranks.
local rankUI = assert(M.EditorPilot.Open("player", "Castbar text"))
rankUI.body:SetSize(1250, 540)
rankUI:Layout()
local rankRow
for _, row in ipairs(rankUI.partByKey["Castbar text"].settings) do
    if row.savedKey == "general.castbarPlayerShowSpellRank" then rankRow = row end
end
local ranked = flavor == "Forever" or flavor == "TBC" or flavor == "Vanilla"
assert((rankRow ~= nil) == ranked, "spell-rank control has wrong client visibility")
if ranked then
    assert(rankUI:Reveal("player", "Castbar text", rankRow))
    MW.FireScript(assert(rankUI.unitEditorWidgets[rankRow.key]), "OnClick", "LeftButton")
    Settle()
    assert(env.MSUF_DB.general.castbarPlayerShowSpellRank == true, "Player rank toggle did not save the real setting")
end
local g = env.MSUF_DB.general
g.castbarPlayerShowSpellRank, g.castbarPlayerShowTargetName, g.castbarFadeEnabled = true, true, true
core.Castbars.Config.Compile("style")
mw:Select("opt_castbar")
Settle()
-- A closed timer section must not build the controls for every timer on a normal visit. The timers are Player's (Player >
-- Castbar): an exact result that names Player still opens its section and reveals the bound widget before any timer was visited.
local ui = assert(M.EditorPilot.Open("all frames", "Castbar"))
ui.body:SetSize(1250, 540)
ui:Layout()
do
    Settle()
    local gp, after = M.GlobalPage, M.MenuTimer.After
    local tasks, delivered = {}, 0
    assert(gp.ActiveCastbarPreview(), "missing active castbar preview")
    local function Burst(count)
        tasks = {}
        M.MenuTimer.After = function(delay, callback)
            local task = after(delay, function() delivered = delivered + 1 return callback() end)
            tasks[#tasks + 1] = task
            return task
        end
        for i = 1, 2 do
            gp.RequestCastPreviewRefresh()
            gp.ApplyFocusKickOptions()
            gp.FocusKickTextChanged()
        end
        M.MenuTimer.After = after
        assert(#tasks == count, "castbar work remained blocked after cancellation: " .. #tasks)
    end
    Burst(3)
    M.MenuRuntime:CancelPendingTasks("menu-hide")
    Settle()
    assert(delivered == 0, "delivered canceled castbar work")
    Burst(3)
    tasks[2]:Cancel()
    Burst(1)
    Settle()
    assert(delivered == 3, "missing a preview, focus options or font update")
    Burst(3)
    Settle()
    assert(delivered == 6, "castbar work did not rearm")
end
local function Setting(part, key)
    for _, setting in ipairs(ui.partByKey[part].settings) do
        if setting.savedKey == key then
            assert(ui:Reveal("all frames", part, setting))
            return assert(ui.unitEditorWidgets[setting.key])
        end
    end
end
local longCasts = assert(Setting("Castbar", "general.castbarHideLongCasts"), "long-cast filter missing from global castbars")
assert(g.castbarHideLongCasts == true, "global long-cast filter default was not enabled")
MW.FireScript(longCasts, "OnClick", "LeftButton")
Settle()
assert(g.castbarHideLongCasts == false, "global long-cast filter could not be disabled")
MW.FireScript(longCasts, "OnClick", "LeftButton")
Settle()
assert(g.castbarHideLongCasts == true, "global long-cast filter could not be re-enabled")

local timerKey = "general.castbarTimers.fatigue.width"
local originalWidth = core.TimerBars.Get("fatigue", "width")
assert(not Find(timerKey), "closed timer section built its hidden tab controls")
local player = assert(M.EditorPilot.Open("player", "timer:breath"))
player.body:SetSize(1250, 540)
player:Layout()
Settle()
assert(not Find(timerKey), "selecting a timer eagerly built another timer's controls")
local exact = { controlId = "menu2.opt.castbar.global.timers.fatigue.width", settingKey = timerKey, sectionId = "timer_bars",
    prepareKind = "menuTab", prepareValue = "fatigue", editorScope = "player" }
local selected, anchored, matched = M.Search._CoreAPI.OpenSearchTarget("opt_castbar", "Width", "Width", nil, nil, exact)
assert(selected and anchored and matched, "cold timer search did not reach its control")
local selectedTimer = assert(player.inspectedSetting)
assert(selectedTimer.savedKey == timerKey and player.inspectedKey == "timer:fatigue")
local width = assert(player.unitEditorWidgets[selectedTimer.key])
assert(width:IsVisible() and not width._msuf2EditorTool, "timer search failed to expose a writable width")
assert(not core.TimerBars.IsPreview() and core.TimerBars.Get("fatigue", "width") == originalWidth,
    "search changed the timer preference or enabled the in-world preview")
local function PlayerSetting(part, key)
    for _, setting in ipairs(player.partByKey[part].settings) do
        if setting.savedKey == key then
            assert(player:Reveal("player", part, setting))
            return assert(player.unitEditorWidgets[setting.key])
        end
    end
end
local shown = {}
for _, id in ipairs(core.TimerBars.Order) do
    assert(not ui.partByKey["timer:" .. id], "All frames still lists timer " .. id)
    local widget = player.partByKey["timer:" .. id] and PlayerSetting("timer:" .. id, "general.castbarTimers." .. id .. ".width")
    assert((widget ~= nil) == (core.TimerBars.IsAvailable(id) == true), "wrong client availability for " .. id)
    if widget then
        assert(widget:IsVisible() and player.inspectedSetting.prepareValue == id, "selected another timer")
        shown[id] = widget
    end
end
core.TimerBars.SetPreview(false)
assert(player:SelectPart("Castbar"))
for id, widget in pairs(shown) do
    assert(widget == PlayerSetting("timer:" .. id, "general.castbarTimers." .. id .. ".width") and widget:IsVisible(),
        "reopening rebuilt timer " .. id)
end
local preview = mw:OpenCastbarPreview()
M.SetCastbarPreviewUnit("player")
M.SetCastbarPreviewType("normal")
preview:Refresh()
local frame = assert(preview.frame)
do
    core.Castbars.Manager.InitSafePlayerCastbar()
    local live = assert(core.Castbars.Frames.Get("player"))
    local applyLayout = core.Castbars.Visuals.ApplyCastbarDetailLayout
    local keys = { "castbarPlayerShowIcon", "castbarPlayerIconSize", "castbarPlayerIconPosition",
        "castbarPlayerIconSpacing", "castbarPlayerIconOffsetX", "castbarPlayerIconOffsetY", "castbarOutlineThickness" }
    local saved = {}
    for i, key in ipairs(keys) do saved[i] = g[key] end
    g.castbarPlayerShowIcon, g.castbarPlayerIconSize = true, 24
    g.castbarPlayerIconOffsetY, g.castbarOutlineThickness = 3, 6
    local outlineInset = core.Castbars.Style.GetCastbarOutlineInset
    local function CheckGap(bar, left, expected, label)
        local host = assert(bar._msufDetailIconHost)
        local side = left and "LEFT" or "RIGHT"
        local point, relative, anchor, iconX, iconY = host:GetPoint(1)
        assert(point == side and relative == bar and anchor == side
            and iconX == g.castbarPlayerIconOffsetX and iconY == g.castbarPlayerIconOffsetY,
            label .. " moved the 7.0.4 icon anchor")
        local _, _, _, barX = bar.statusBar:GetPoint(left and 1 or 2)
        local _, _, _, farX = bar.statusBar:GetPoint(left and 2 or 1)
        local expectedFarX = left and -outlineInset(bar, g) or outlineInset(bar, g)
        assert(math.abs(farX - expectedFarX) < .01, label .. " moved the opposite bar edge")
        local width = host:GetWidth()
        local gap = left and (barX - iconX - width) or (iconX - width - barX)
        assert(math.abs(gap - expected) < .01, label .. " icon spacing: expected " .. expected .. ", got " .. gap)
    end
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        g.castbarPlayerIconPosition = side
        local outward = side == "LEFT" and -1 or 1
        for _, case in ipairs({ { 0, 1 }, { 0, 0 }, { 0, -1 }, { 4, 1 }, { 4, 0 } }) do
            g.castbarPlayerIconSpacing, g.castbarPlayerIconOffsetX = case[1], case[2] * outward
            core.Castbars.Config.Compile("style")
            applyLayout(live, "player", g)
            preview:Refresh()
            CheckGap(live, side == "LEFT", case[1], "runtime " .. side)
            CheckGap(frame, side == "LEFT", case[1], "preview " .. side)
        end
    end
    local bars = env.MSUF_DB.bars
    local savedRounded, savedRoundedCastbars, savedSlantedCastbars =
        bars.roundedFramesEnabled, bars.roundedCastbars, bars.slantedCastbars
    bars.roundedFramesEnabled, bars.roundedCastbars, bars.slantedCastbars = true, true, false
    core.RoundedCastbarsApplyAll(true)
    preview:Refresh()
    assert(live._msufRoundedCastbarActive and frame._msufRoundedCastbarActive, "rounded castbar was not applied")
    CheckGap(live, false, 4 + outlineInset(live, g), "rounded runtime")
    CheckGap(frame, false, 4 + outlineInset(frame, g), "rounded preview")
    bars.roundedFramesEnabled, bars.roundedCastbars, bars.slantedCastbars =
        savedRounded, savedRoundedCastbars, savedSlantedCastbars
    core.RoundedCastbarsApplyAll(false)
    preview:Refresh()
    CheckGap(live, false, 4, "square runtime after switching back")
    CheckGap(frame, false, 4, "square preview after switching back")

    for i, key in ipairs(keys) do g[key] = saved[i] end
    core.Castbars.Config.Compile("style")
    applyLayout(live, "player", g)
    preview:Refresh()
end
assert(frame.castTargetText and frame.castTargetText:IsShown(), "global player preview lacks target text")
assert(frame.castText:GetText():find("Rank 4", 1, true) ~= nil or not ranked, "global player preview lacks spell rank")
assert(frame._msufFadeDriver, "global preview lacks shared fade")
local fade = core.Castbars.Style.Fade
local function Step(seconds)
    local driver = frame._msufFadeDriver
    local update = driver and driver:GetScript("OnUpdate")
    if update then update(driver, seconds) end
end
preview.progress = .99
preview:Animate()
Step(.08)
assert(frame:GetAlpha() < 1, "preview fade-out missing")
assert(frame.statusBar:GetValue() == frame._msufPlainTotal, "preview fade consumed the end of the cast")
preview.progress = 0
preview:Animate()
Step(.1)
assert(frame:GetAlpha() > 0, "preview did not fade back in")
mw:Select("uf_player")
Settle()
local unitPreview
for _, region in ipairs(mw.world.widgets.frames) do
    local scene = region._msufPreviewScene
    if region ~= frame and scene and scene.key == "player" and region.castText then
        local sample = scene.opts.sample
        if sample and sample.rank == "Rank 4" and sample.targetName then unitPreview = region end
    end
end
assert(unitPreview and unitPreview._msufFadeDriver, "Player Unit Frame preview lacks rank, target or shared fade")
mw:Select("opt_colors")
Settle()
M.ColorsSetPainterCategory("cast")
Settle()
M.Widgets.EnsureSectionContent(assert(M.cache.opt_colors.sections.colors_castbar))
Settle()
local gcdToggle = assert(M.RuntimeControlCatalog.Get("menu2.opt.colors.advanced.castbar.gcd.override.enabled")).widget
assert(gcdToggle:IsEnabled() == M.CastbarGCDBarSupported(), "GCD color switch does not match client support")
local context = assert(M.ResolveContextColorReferences("cast.latency")[1], "latency ::: reference missing")
assert(context.hasOpacity and context.getOpacity, "latency ::: has no opacity")
local saved = context.captureState()
context.setRGB(.13, .27, .49, .65)
Settle()
local r, green, b, a = core._colorsAPI.GetCastbarLatencyColor()
assert(r == .13 and green == .27 and b == .49 and a == .65, "latency context did not write RGBA")
mw:Select("opt_castbar")
Settle()
M.SetCastbarPreviewUnit("player")
preview = mw:OpenCastbarPreview()
preview:Refresh()
local zone = assert(preview.frame.latencyBar.colorTexture)
assert(zone[1] == .13 and zone[2] == .27 and zone[3] == .49 and zone[4] == .65, "global preview ignored latency RGBA")
mw:Select("uf_player")
Settle()
zone = assert(unitPreview.latencyBar.colorTexture)
assert(zone[1] == .13 and zone[2] == .27 and zone[3] == .49 and zone[4] == .65, "unit preview ignored latency RGBA")
context.restoreState(saved)
Settle()
r, green, b, a = core._colorsAPI.GetCastbarLatencyColor()
assert(r == 1 and green == 0 and b == 0 and a == .25, "latency Cancel failed to restore absent fields")
for _, key in ipairs({ "castbarLatencyR", "castbarLatencyG", "castbarLatencyB", "castbarLatencyA" }) do
    assert(core.ProfileFields.GeneralOwner(key) == "castbarColors", "latency RGBA has wrong profile/export owner: " .. key)
end
mw:Select("opt_colors")
Settle()
assert(Find("general.castbarLatencyColor"), "Colors page latency swatch missing")
mw:Select("opt_misc")
Settle()
for _, section in pairs(M.cache.opt_misc.sections) do M.Widgets.EnsureSectionContent(section) end
Settle()
local reduce = assert(Find("general.reduceMotion"), "reduced motion control missing")
MW.FireScript(reduce, "OnClick", "LeftButton")
Settle()
assert(g.reduceMotion == true and core.Castbars.Config.fadeEnabled, "reducing menu motion changed the live castbar fade")
MW.FireScript(reduce, "OnClick", "LeftButton")
Settle()
assert(g.reduceMotion == false and core.Castbars.Config.fadeEnabled, "restoring menu motion changed the live castbar fade")
local function CheckEditorDetails()
    ui = assert(M.EditorPilot.Open("player", "Castbar"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    local function Action(label, id)
        -- A unit frame's home shows its parts' actions in one strip; the focused part's button is the one meant.
        local first
        if ui.homes then
            -- The strip is the home's first entry: scroll to it, as the player does.
            ui.inspectorPanel:SetVerticalScroll(0)
            M.EditorShellPanels.Inspector.PaintRows(ui)
        end
        for _, button in ipairs(ui.homes and ui.homeActionButtons or ui.actionButtons or {}) do
            local action = button:IsVisible() and button.action
            if action and (label and action.label == label or id and action.control == id) then
                if not ui.homes or button.part.key == ui.inspectedKey then return button end
                first = first or button
            end
        end
        if first then return first end
        -- A color action is the dots on its section's heading (Widgets_ContextColors' rule): the source names the label.
        for _, button in ipairs(ui.homes and ui.homeDotButtons or {}) do
            for _, source in ipairs(button.dots.sources) do
                if (label and source.label == label or id and source.control == id) then
                    M.UnitEditorHomes.ShowDots(ui, button)
                    if button:IsVisible() then return button end
                end
            end
        end
        error("Castbar action missing: " .. tostring(label or id))
    end
    -- An action's button or the dots that carry it.
    local function Press(button)
        if button.action then return button.action.click(button) end
        return button:GetScript("OnClick")(button) ~= nil
    end
    local expected = {
        { "Castbar icon", "ShowIcon", "castbarIcon" }, { "Castbar text", "ShowSpellName", "castbarText", "cast.spell_text.current" },
        { "Cast target text", "ShowTargetName", "castbarTarget", "cast.target_text.current" },
        { "Castbar time", "showPlayerCastTime", "castbarTime", "cast.time_text.current" },
    }
    for _, spec in ipairs(expected) do
        local part = assert(ui.partByKey[spec[1]], spec[1])
        local field = spec[2] == "showPlayerCastTime" and spec[2] or "castbarPlayer" .. spec[2]
        assert(part.presence and part.presence.savedKey == "general." .. field and part.presence.label == spec[1])
        local original = ui.mod.adapter.Presence(part, "player")
        assert(ui.mod.adapter.SetPresence(part, "player", not original) and g[field] == not original)
        assert(ui.mod.adapter.SetPresence(part, "player", original) and g[field] == original)
        local handle = assert(core.UFPreviewSelection.FindHandle(ui.unitBox, spec[3]))
        assert(M.EditorPreview.Open(ui.unitBox, handle, "settings") and ui.inspectedKey == spec[1], "wrong castbar gear target")
        if spec[4] then
            local opened, show = nil, M.Widgets.OpenTextQuickSettings
            M.Widgets.OpenTextQuickSettings = function(_, opts) opened = opts.textSettings end
            local title = { ["Castbar text"] = "Cast spell text color", ["Cast target text"] = "Cast target text color",
                ["Castbar time"] = "Cast time text color" }
            MW.FireScript(Action(title[spec[1]]), "OnClick", "LeftButton")
            M.Widgets.OpenTextQuickSettings = show
            assert(opened and opened.unit == "player" and #opened.colorReferences == 1 and opened.colorReferences[1] == spec[4], spec[4])
            MW.FireScript(Action("Set in All frames ›"), "OnClick", "LeftButton")
            -- The link opens the Frame Defaults editor, a page of its own, at the shared font.
            local defaults = M.cache.frame_defaults.editorUI
            assert(M.activeKey == "frame_defaults" and defaults.scope == "all frames" and defaults.inspectedSetting.savedKey == "general.fontKey")
            assert(M.EditorPilot.Open("player", "Castbar") == ui and M.activeKey == "uf_editor")
            -- The world does not pass a page's hide and show on to the editor body as the game does: the body's show runs here.
            MW.FireScript(ui.body, "OnShow")
        end
    end
    local iconPart, borderStyle = ui.partByKey["Castbar icon"]
    for _, row in ipairs(iconPart.settings) do
        if row.savedKey == "general.castbarPlayerIconBorderStyle" then borderStyle = row break end
    end
    assert(borderStyle and ui:Reveal("player", iconPart.key, borderStyle))
    local style = assert(ui.unitEditorWidgets[borderStyle.key])
    local originalStyle = style._msuf2CommandAction.get()
    style._msuf2OnValueChanged("CASTBAR")
    local border = Action("Castbar icon border color")
    local iconColors, dialog = nil, M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, items) iconColors = items end
    assert(Press(border) and #iconColors == 1, "Castbar border style failed to open the icon color")
    M.Widgets.OpenColorContextPicker = dialog
    -- A home's strip sits at its top: the style row is scrolled into view again before it is changed.
    if ui.homes then assert(ui:Reveal("player", iconPart.key, borderStyle) and style:IsVisible()) end
    style._msuf2OnValueChanged("DARK")
    if ui.homes then
        ui.inspectorPanel:SetVerticalScroll(0)
        M.EditorShellPanels.Inspector.PaintRows(ui)
    end
    for _, button in ipairs(ui.homes and ui.homeActionButtons or ui.actionButtons) do
        assert(not (button:IsVisible() and button.action.label == "Castbar icon border color"), "stale icon color action")
    end
    for _, button in ipairs(ui.homes and ui.homeDotButtons or {}) do
        for _, source in ipairs(button.dots.sources) do
            assert(not (button:IsVisible() and source.label == "Castbar icon border color"), "stale icon color dots")
        end
    end
    if ui.homes then assert(ui:Reveal("player", iconPart.key, borderStyle)) end
    style._msuf2OnValueChanged(originalStyle)
    local function Native(id)
        for _, row in ipairs(ui.partByKey.Castbar.settings) do
            if row.control == "menu2.uf_player.unit.castbar." .. id then return row end
        end
    end
    -- Zero inherits size. Spacing zero is a literal distance.
    for _, suffix in ipairs({ "IconSize", "SpellNameFontSize", "TimeFontSize", "IconSpacing" }) do
        local key = "general.castbarPlayer" .. suffix
        local control
        for _, name in ipairs({ "Castbar icon", "Castbar text", "Castbar time" }) do
            for _, row in ipairs(ui.partByKey[name].settings) do
                if row.savedKey == key then
                    assert(ui:Reveal("player", name, row))
                    control = assert(ui.unitEditorWidgets[row.key])
                end
            end
        end
        assert(control, key)
        local zero = suffix == "IconSpacing" and "0" or M.Tr("Auto") .. " (0)"
        assert(control._msuf2FormatValue(0) == zero and control._msuf2FormatValue(18) == "18", key .. " ambiguous zero")
        if suffix ~= "IconSpacing" then
            assert(control.editBox:GetWidth() >= M.Theme.MeasureTabWidth(zero, 0), key .. " cuts off Auto")
        end
    end
    local function WidthGate(part, modeId, widthId, locked, manual)
        ui:SelectPart(part, true, nil, "basics")
        local prefix = "menu2.uf_player.unit.castbar."
        -- A home builds a section's rows when it is shown: each row is scrolled into view before it is used.
        local function Widget(id)
            if ui.homes then
                local found
                for _, row in ipairs(ui.partByKey[part].settings) do if row.control == prefix .. id then found = row end end
                assert(found and ui:Reveal("player", part, found), id)
            end
            return assert(ui.unitEditorWidgets[prefix .. id])
        end
        local mode = Widget(modeId)
        local initial = mode._msuf2CommandAction.get()
        mode._msuf2OnValueChanged(locked)
        assert(not Widget(widthId):IsEnabled(), "manual width stayed enabled for " .. modeId)
        Widget(modeId)._msuf2OnValueChanged(manual)
        assert(Widget(widthId):IsEnabled(), "manual width stayed locked for " .. modeId)
        Widget(modeId)._msuf2OnValueChanged(initial)
    end
    WidthGate("Castbar text", "spell_text_width_mode", "spell_text_manual_width", "AUTO", "CLIP")
    WidthGate("Castbar", "width_mode", "manual_width", "unitframe", "manual")
    -- The player castbar can use screen offsets independently of its frame.
    -- The Edit Mode switch also detaches from the Utility viewer on reattach.
    local function Detached()
        local row = assert(Native("detached"), "missing Player castbar Detach control")
        local button = assert(ui.unitEditorWidgets[row.key])
        assert(button:IsVisible() and button:IsEnabled(), "Detach is missing from Castbar Basics")
        return button
    end
    local x, y = g.castbarPlayerOffsetX, g.castbarPlayerOffsetY
    M.ClearHistory()
    MW.FireScript(Detached(), "OnClick", "LeftButton")
    Settle()
    assert(g.castbarPlayerDetached and Detached()._msuf2CommandAction.get())
    assert(M.Undo())
    Settle()
    assert(not g.castbarPlayerDetached and g.castbarPlayerOffsetX == x and g.castbarPlayerOffsetY == y)
    assert(M.Redo())
    Settle()
    assert(g.castbarPlayerDetached)
    MW.FireScript(Detached(), "OnClick", "LeftButton")
    Settle()
    assert(not g.castbarPlayerDetached)
    if core.Client.Family == "Mainline" then
        local utility = assert(Native("utility_anchor"))
        assert(ui:Reveal("player", "Castbar", utility))
        MW.FireScript(ui.unitEditorWidgets[utility.key], "OnClick", "LeftButton")
        Settle()
        -- Utility is in the full list and can scroll Detach out of view.
        assert(ui:Reveal("player", "Castbar", Native("detached")))
        assert(g.castbarPlayerAnchorToUtility and Detached()._msuf2CommandAction.get())
        assert(g.castbarPlayerOffsetX == 0 and g.castbarPlayerOffsetY == 0)
        g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 0, 0
        M.ControlSchema.ForgetProjection(g, "castbarPlayerAnchorToUtility")
        M.ControlSchema.ForgetProjection(g, "castbarPlayerOffsetX")
        M.ControlSchema.ForgetProjection(g, "castbarPlayerOffsetY")
        local savedGet = core.Castbars.Frames.Get
        core.Castbars.Frames.Get = function(kind, index)
            if kind == "player" then return nil end
            return savedGet(kind, index)
        end
        MW.FireScript(ui.unitEditorWidgets[utility.key], "OnClick", "LeftButton")
        Settle()
        core.Castbars.Frames.Get = savedGet
        local defaultX, defaultY = core.Castbars.Core.GetCastbarDefaultOffsets("player")
        assert(not g.castbarPlayerAnchorToUtility and not g.castbarPlayerDetached)
        assert(g.castbarPlayerOffsetX == defaultX and g.castbarPlayerOffsetY == defaultY,
            "reload-time utility disable did not restore attached castbar default position")
        assert(M.Undo())
        Settle()
        assert(g.castbarPlayerAnchorToUtility and not g.castbarPlayerDetached,
            "one undo did not restore the utility anchor")
        MW.FireScript(ui.unitEditorWidgets[utility.key], "OnClick", "LeftButton")
        Settle()
        assert(not g.castbarPlayerAnchorToUtility)
        g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = 31, -22
        MW.FireScript(ui.unitEditorWidgets[utility.key], "OnClick", "LeftButton")
        Settle()
        assert(g.castbarPlayerAnchorToUtility and g.castbarPlayerOffsetX == 0 and g.castbarPlayerOffsetY == 0)
        MW.FireScript(ui.unitEditorWidgets[utility.key], "OnClick", "LeftButton")
        Settle()
        assert(not g.castbarPlayerAnchorToUtility and g.castbarPlayerOffsetX == 31
            and g.castbarPlayerOffsetY == -22,
            "in-session utility off/on/off did not restore the prior custom offsets")
        MW.FireScript(ui.unitEditorWidgets[utility.key], "OnClick", "LeftButton")
        Settle()
        assert(g.castbarPlayerAnchorToUtility and g.castbarPlayerOffsetX == 0 and g.castbarPlayerOffsetY == 0)
        MW.FireScript(Detached(), "OnClick", "LeftButton")
        Settle()
        assert(not g.castbarPlayerDetached and not g.castbarPlayerAnchorToUtility)
        assert(M.Undo())
        Settle()
        assert(g.castbarPlayerAnchorToUtility and Detached()._msuf2CommandAction.get())
        assert(M.Undo())
        Settle()
        assert(not g.castbarPlayerAnchorToUtility)
    end
    do
        local function Override(field)
            for _, row in ipairs(ui.partByKey.Castbar.settings) do
                if row.savedKey == "general.playerCastbarOverride" .. field then return row end
            end
        end
        local switch, mode, color = assert(Override("Enabled")), assert(Override("Mode")), assert(Override("B"))
        assert(ui:Reveal("player", "Castbar", switch))
        if not g.playerCastbarOverrideEnabled then MW.FireScript(ui.unitEditorWidgets[switch.key], "OnClick", "LeftButton") end
        Settle()
        assert(ui:Reveal("player", "Castbar", mode))
        local dropdown = assert(ui.unitEditorWidgets[mode.key])
        dropdown._msuf2OnValueChanged("CLASS")
        Settle()
        assert(not (ui.inPalette and ui.inPalette[color]))
        if ui.homes then
            -- A home has the custom color behind the dots of its section (Widgets_ContextColors' rule), editable while the mode is Custom.
            local function ColorRow()
                assert(ui:Reveal("player", "Castbar", color))
                return assert(ui.colorDots and ui.colorDots[color], "no dots for the custom castbar color")
            end
            assert(not M.EditorSpecs.RowAccess(color, "player").enabled(), "custom color editable outside Custom")
            assert(ui:Reveal("player", "Castbar", mode))
            ui.unitEditorWidgets[mode.key]._msuf2OnValueChanged("CUSTOM")
            Settle()
            local dots = ColorRow()
            assert(g.playerCastbarOverrideMode == "CUSTOM" and dots:IsVisible() and dots:IsEnabled() and M.EditorSpecs.RowAccess(color, "player").enabled(),
                "mode changed but Custom color still waits for Custom color")
            local old, opened, selected = M.Widgets.OpenColorContextPicker
            M.Widgets.OpenColorContextPicker = function(_, items, _, owner) opened, selected = items, owner end
            dots:Click("LeftButton")
            M.Widgets.OpenColorContextPicker = old
            assert(opened and #opened > 0 and selected and selected._msuf2ColorLabel == "Player cast override (all frames)",
                "custom castbar color click missed the picker")
            assert(ui:Reveal("player", "Castbar", mode))
            ui.unitEditorWidgets[mode.key]._msuf2OnValueChanged("CLASS")
            Settle()
            assert(not M.EditorSpecs.RowAccess(color, "player").enabled() and not ColorRow().dots.offered[color], "Class mode still offers the Custom color")
        else
            dropdown._msuf2OnValueChanged("CUSTOM")
            Settle()
            assert(g.playerCastbarOverrideMode == "CUSTOM" and ui.inPalette and ui.inPalette[color],
                "mode changed but Custom color still waits for Custom color")
            local chip = assert(ui.currentRows.paletteSwatches and ui.currentRows.paletteSwatches[color.savedKey],
                "no color shortcut beside the mode")
            assert(chip:IsVisible())
            local old, opened = M.Widgets.OpenColorContextPicker
            M.Widgets.OpenColorContextPicker = function(_, items) opened = items end
            MW.FireScript(chip, "OnClick", "LeftButton")
            M.Widgets.OpenColorContextPicker = old
            assert(opened and #opened > 0, "custom castbar color click missed the picker")
            dropdown._msuf2OnValueChanged("CLASS")
            Settle()
            assert(not chip:IsShown() and not ui.inPalette[color])
        end
        local positions = {}
        for i, entry in ipairs(ui.entries) do
            if entry.setting then positions[entry.setting] = i end
        end
        -- In a home the color's dots sit on the heading of the section that lists the switch and the mode.
        local at
        for i, entry in ipairs(ui.entries) do
            if ui.homes and entry.heading and i < positions[switch] then at = entry.dots == ui.colorDots[color] and i or nil end
        end
        assert(positions[switch] + 1 == positions[mode] and (ui.homes and at or positions[mode] + 1 == positions[color]),
            "castbar color separated from its switch or mode")
    end
    local provider, restore = assert(Native("provider")), assert(Native("use_msuf"))
    assert(ui:Reveal("player", "Castbar", provider))
    local control = assert(ui.unitEditorWidgets[provider.key])
    control._msuf2OnValueChanged("BLIZZARD")
    Settle()
    assert(core.Castbars.Backend.Resolve("player", g) == "BLIZZARD" and ui.mod.adapter.IsAvailable(restore, "player"))
    assert(not M.EditorSpecs.RowAccess(Native("detached"), "player").enabled(), "Detach enabled on Blizzard castbar")
    assert(ui:Reveal("player", "Castbar", restore))
    MW.FireScript(ui.unitEditorWidgets[restore.key], "OnClick", "LeftButton")
    Settle()
    assert(core.Castbars.Backend.Resolve("player", g) == "MSUF" and not ui.mod.adapter.IsAvailable(restore, "player"))
    ui:SelectPart("Castbar")
    MW.FireScript(Action(M.Tr("Castbar texture") .. " ›"), "OnClick", "LeftButton")
    -- The Frame Defaults editor is a page of its own: the shared Castbar part opens there.
    ui = assert(M.cache.frame_defaults.editorUI)
    assert(M.activeKey == "frame_defaults" and ui.scope == "all frames" and ui.inspectedKey == "Castbar")
    assert(ui.inspectedSetting and ui.inspectedSetting.savedKey == "general.castbarTexture", "link missed foreground texture")
    local function CheckGate(key, child)
        local part = ui.partByKey.Castbar
        local parent = assert(M.UnitEditorRows.PartField(part, key))
        local dependent = assert(M.UnitEditorRows.PartField(part, child))
        assert(ui:Reveal("all frames", "Castbar", parent))
        Settle()
        local widget = assert(ui.unitEditorWidgets[parent.key])
        local initial = widget._msuf2CommandAction.get()
        for _, enabled in ipairs({ initial, not initial }) do
            assert(widget._msuf2CommandAction.get() == enabled, "inactive switch " .. key)
            local gated = assert(ui.unitEditorWidgets[dependent.key])
            if not gated:GetParent():IsVisible() then
                assert(ui:Reveal("all frames", "Castbar", dependent))
                Settle()
            end
            assert(gated:GetParent():IsVisible(), "unreachable " .. child)
            assert(gated:IsEnabled() == enabled, "wrong dependency: " .. child .. " " .. tostring(enabled))
            assert(enabled or M.Widgets.DisabledReasonText(gated), "missing reason for " .. child)
            if not widget:GetParent():IsVisible() then
                assert(ui:Reveal("all frames", "Castbar", parent))
                Settle()
            end
            MW.FireScript(widget, "OnClick", "LeftButton")
            Settle()
        end
        assert(widget._msuf2CommandAction.get() == initial, "did not restore " .. key)
    end
    CheckGate("castbarShowSpark", "castbarSparkOverflow")
    CheckGate("castbarArtworkEnabled", "castbarArtworkNamePanel")
    -- Size, anchor and offsets only move the interrupt-ready box: the other two styles grey them out, name the box style and
    -- keep the saved values.
    do
        local keys = { "kickReadyShowTarget", "kickReadyStyle", "kickReadyAutoSize", "kickReadySize", "kickReadyAnchor",
            "kickReadyOffsetX", "kickReadyOffsetY" }
        local kept = {}
        for i, key in ipairs(keys) do kept[i] = g[key] end
        g.kickReadyShowTarget, g.kickReadyAutoSize, g.kickReadySize = true, false, 28
        g.kickReadyAnchor, g.kickReadyOffsetX, g.kickReadyOffsetY = "TOP", 42, -33
        local part = ui.partByKey["Interrupt and latency"]
        for _, style in ipairs({ "border", "box", "fill" }) do
            g.kickReadyStyle = style
            for i = 3, #keys do
                local access = M.EditorSpecs.RowAccess(assert(M.UnitEditorRows.PartField(part, keys[i]), keys[i]), "all frames")
                assert(access.enabled() == (style == "box"), keys[i] .. " has the wrong gate in style " .. style)
                local text, switch, kind = access.decl.reason()
                assert(style == "box" and switch == nil or switch == "Indicator style" and kind == "value",
                    keys[i] .. " does not name the style it needs in style " .. style)
                assert(style == "box" or text:find(M.Tr("Color box next to cast"), 1, true),
                    keys[i] .. " names a style that ignores it: " .. tostring(text))
            end
            assert(g.kickReadyAutoSize == false and g.kickReadySize == 28 and g.kickReadyAnchor == "TOP" and g.kickReadyOffsetX == 42
                and g.kickReadyOffsetY == -33, "a style that ignores the box changed its saved values")
        end
        g.kickReadyStyle, g.kickReadyAutoSize = "box", true
        local size = M.EditorSpecs.RowAccess(M.UnitEditorRows.PartField(part, "kickReadySize"), "all frames")
        assert(not size.enabled() and select(2, size.decl.reason()) == "Auto-size to castbar height", "Auto-size no longer greys the box size")
        for i, key in ipairs(keys) do g[key] = kept[i] end
    end
    -- Exercise the real quick picker and count the owners it passes to the color dialog.
    local owners, picker = nil, M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, items) owners = items end
    MW.FireScript(Action("Castbar colors"), "OnClick", "LeftButton")
    M.Widgets.OpenColorContextPicker = picker
    assert(owners and #owners == 6, "shared Castbar palette lost the five surface swatches or the cast text color")
    local opened, originalPicker = nil, M.Widgets.OpenContextColors
    M.Widgets.OpenContextColors = function(_, opts) opened = opts end
    MW.FireScript(Action("Castbar colors"), "OnClick", "LeftButton")
    assert(opened and #opened.getTargets() > 0, "missing shared surface colors")
    -- The castbar examples keep the sidebar's on-only filter. No All frames example has a switch now that the timers are Player's.
    assert(ui:SelectPart("Castbar", true))
    local castbarRows = 0
    for _, hit in ipairs(ui.listEntries) do
        assert(not (hit.part and hit.part.sidebarParent), "a cast example appeared as a separate sidebar entry")
        assert(not (hit.part and hit.part.key:find("^timer:")), "All frames still lists " .. tostring(hit.part and hit.part.key))
        if hit.part and hit.part.key == "Castbar" and not hit.setting then castbarRows = castbarRows + 1 end
    end
    assert(castbarRows == 1 and ui.partTitle:GetText():find("Castbar", 1, true))
    ui.onOnly, ui.matchesDirty = true, true
    ui:RefreshSelection()
    assert(ui.castPreview:SelectExample("Interrupt and latency") and ui.onOnly and ui.inspectedKey == "Interrupt and latency",
        "selecting an example changed the sidebar filter")
    ui.onOnly, ui.matchesDirty = false, true
    assert(ui.castPreview:SelectExample("Castbar"))
    -- Player > Castbar: each timer's bar color is the dots on its section's heading, and a change repaints the Player sample.
    local defaults = ui
    ui = assert(M.EditorPilot.Open("player", "Castbar"))
    MW.FireScript(ui.body, "OnShow")
    Settle()
    local box = ui.unitBox
    for _, id in ipairs(core.TimerBars.Order) do
        if core.TimerBars.IsAvailable(id) then
            opened = nil
            local colorId = "menu2.opt.castbar.global.timers." .. id .. ".colors"
            local timer = ui.partByKey["timer:" .. id]
            assert(ui:Reveal("player", timer.key, timer.presence))
            Settle()
            local button = Action(nil, colorId)
            assert(not opened, "revealing a palette opened the picker")
            assert(ui.inspectedKey == "timer:" .. id and button._msuf2ThreeDotTextures[3]:IsShown()
                and not (button._msuf2Label and button._msuf2Label:IsShown()))
            MW.FireScript(button, "OnClick", "LeftButton")
            assert(opened and opened.historySource == "menu:timer-color:" .. id)
            local target = opened.getTargets()[1]
            local r, green, b = target.getRGB()
            target.setRGB(.42, .61, .83)
            assert(core.TimerBars.Get(id, "r") == .42 and core.TimerBars.Get(id, "b") == .83)
            -- The repaint is the Player preview's next frame, so a picker drag costs one render per frame.
            Settle()
            local sample = box._msuf2TimerSample
            assert(sample.id == id and sample.r == .42 and sample.b == .83, "changing a timer palette did not repaint its sample")
            target.setRGB(r, green, b)
        end
    end
    M.Widgets.OpenContextColors = originalPicker
    local function TimerField(field)
        for _, entry in ipairs(ui.entries) do
            if entry.setting and entry.setting.savedKey == "general.castbarTimers.breath." .. field then return true end
        end
    end
    -- A closed timer section lists none of its rows: its heading carries the Enable switch.
    local breath = ui.partByKey["timer:breath"]
    local heading = assert(ui.currentRows.disclosures[M.UnitEditorHomes.SectionOf(ui.homes, breath, breath.presence).id])
    if heading.entry.expanded then
        env.IsShiftKeyDown = function() return false end
        MW.FireScript(heading, "OnClick", "LeftButton")
        Settle()
    end
    for _, field in ipairs({ "enabled", "ownSize", "timeFont" }) do
        assert(not TimerField(field), "the closed Breath section lists its " .. field .. " row")
    end
    assert(heading.presence and heading.presence:IsShown(), "the closed Breath section shows no switch")
    -- Own size gates width and height: listed in its section, usable only while it is on.
    local oldSize, size = core.TimerBars.Get("breath", "ownSize"), nil
    local function Gated(field)
        for _, row in ipairs(breath.settings) do
            if row.savedKey == "general.castbarTimers.breath." .. field then return ui.unitEditorWidgets[row.key] end
        end
    end
    for _, row in ipairs(breath.settings) do
        if row.savedKey == "general.castbarTimers.breath.ownSize" then
            assert(ui:Reveal("player", breath.key, row))
            Settle()
            size = assert(ui.unitEditorWidgets[row.key])
            assert(size:GetParent():IsVisible() and TimerField("ownSize") and TimerField("width") and TimerField("height"),
                "own size, width and height missing from the Own size section")
        end
    end
    for _ = 1, 2 do
        MW.FireScript(size, "OnClick", "LeftButton")
        Settle()
        local enabled = core.TimerBars.Get("breath", "ownSize")
        for _, field in ipairs({ "width", "height" }) do
            local gated = assert(Gated(field))
            assert(gated:IsEnabled() == enabled and (enabled or M.Widgets.DisabledReasonText(gated)),
                "own size did not gate the " .. field .. " row")
        end
    end
    assert(core.TimerBars.Get("breath", "ownSize") == oldSize)
    -- Every placed row is moved on the Player preview: its handle is selected and no slider is left in the inspector.
    for _, id in ipairs(core.TimerBars.Order) do
        if core.TimerBars.IsAvailable(id) then
            local part = ui.partByKey["timer:" .. id]
            assert(part.presence.savedKey == "general.castbarTimers." .. id .. ".enabled")
            for _, row in ipairs(part.settings) do
                if row.handleField then
                    assert(ui:Reveal("player", part.key, row))
                    Settle()
                    local grip = ui.mod.adapter.PreviewField(ui, part, row)
                    assert(grip and grip:IsVisible() and box._selectedHandle == grip, "the Player preview lost the handle of " .. row.control)
                    local widget = ui.unitEditorWidgets[row.key]
                    assert(not widget or not widget:GetParent():IsShown(), "timer placement leaked an inspector slider")
                end
            end
        end
    end
    ui = defaults
    assert(not core.TimerBars.IsPreview(), "opening a timer started live on-screen previews")
    if M.SupportsFrameScope("focus") then
        assert(M.EditorPilot.RevealResult("opt_castbar", { controlId = "menu2.opt.castbar.global.focus.kick.preview" }))
        -- The Focus interrupt tracker's preview is a button of its settings, on Focus > Castbar (AF-B1).
        ui = M.cache.uf_editor.editorUI
        assert(M.activeKey == "uf_editor" and ui.scope == "focus" and ui.inspectedKey == "Focus kick", "the focus-kick preview is not on Focus")
        local wasEnabled = g.enableFocusKickIcon
        g.enableFocusKickIcon = false
        local isPreview = core.Require("MSUF_FocusKick_IsPreviewEnabled", "editor castbars test")
        local rows, reset = {}, nil
        for _, row in ipairs(ui.partByKey["Focus kick"].settings) do
            if row.control:find("reset.position", 1, true) then reset = row else rows[row.savedKey or ""] = row end
        end
        local function Write(key, value)
            M.EditorSpecs.RowAccess(assert(rows["general." .. key]), "focus").write(value)
            Settle()
        end
        local function ClickPreview()
            MW.FireScript(Action("Show on-screen preview"), "OnClick", "LeftButton")
            Settle()
        end
        local function CheckPreview(step)
            Settle()
            local shown
            for _, frame in ipairs(mw.world.widgets.frames) do
                if frame.GetName and frame:GetName() == "MSUF_FocusKickPreviewFrame" then shown = frame end
            end
            assert(isPreview() and shown and shown:IsShown(), step .. " closed the Focus interrupt icon's preview")
            local _, _, _, x = shown:GetPoint(1)
            assert(shown:GetWidth() == g.focusKickIconWidth and x == g.focusKickIconOffsetX,
                step .. ": the preview does not show the saved size and place")
            return shown
        end
        -- The preview belongs to the tracker: Undo of switching it on closes both.
        Write("enableFocusKickIcon", true)
        ClickPreview()
        CheckPreview("Show on-screen preview")
        assert(M.Undo() and g.enableFocusKickIcon == false)
        Settle()
        assert(not isPreview(), "the preview stayed open without its tracker")
        assert(M.Redo() and g.enableFocusKickIcon == true)
        Settle()
        ClickPreview()
        -- It shows the icon while its settings change, so it stays open and follows them until another part is chosen.
        local width = g.focusKickIconWidth
        Write("focusKickIconWidth", width + 24)
        CheckPreview("The Width slider")
        assert(M.Undo() and g.focusKickIconWidth == width)
        CheckPreview("Undo of Width")
        assert(M.Redo() and g.focusKickIconWidth == width + 24)
        CheckPreview("Redo of Width")
        Write("focusKickIconAnchor", "target")
        assert(g.focusKickIconAnchor == "target")
        CheckPreview("Focus kick anchor")
        Write("focusKickIconOffsetX", 120)
        CheckPreview("The X slider")
        assert(ui:Reveal("focus", "Focus kick", reset))
        MW.FireScript(ui.unitEditorWidgets[reset.key], "OnClick", "LeftButton")
        CheckPreview("Reset Position")
        assert(g.focusKickIconOffsetX == 300 and g.focusKickIconAnchor == "none")
        -- A profile switch applies another size without a menu control.
        g.focusKickIconWidth = width
        core.PublicGlobals.MSUF_Castbars_OnSettingsChanged("editor castbars test")
        CheckPreview("A profile with another size")
        -- Another anchor with the same offsets is another place: the open preview moves at once, the icon with its next cast.
        local icon = core.Castbars.Frames.Get("focusKick")
        for _, anchor in ipairs({ "player", "target", "none" }) do
            g.focusKickIconAnchor = anchor
            core.PublicGlobals.MSUF_Castbars_OnSettingsChanged("editor castbars test")
            local preview = CheckPreview("A profile with the anchor " .. anchor)
            core.Castbars.FocusKick.FocusKick_ApplyCastState({ active = true, icon = 136243 })
            local wanted = env.UIParent
            if anchor ~= "none" then
                wanted = core.EditModeController.Registry.AnchorParent(icon, anchor, "CENTER")
                assert(wanted._msufFollows == core.UF.frames[anchor], "the fixture has no " .. anchor .. " frame to stand on")
            end
            for name, frame in pairs({ icon = icon, preview = preview }) do
                local _, parent = frame:GetPoint(1)
                assert(parent == wanted, "a profile with the anchor " .. anchor .. " left the " .. name .. " on the last one")
            end
            core.Castbars.FocusKick.FocusKick_ApplyCastState(nil)
        end
        -- A far drop stays reachable in the menu: both sliders show it instead of their old end.
        local dragged = CheckPreview("The preview before a far drop")
        local centerX, centerY = env.UIParent:GetCenter()
        local getCenter = dragged.GetCenter
        dragged.GetCenter = function() return centerX + 700, centerY - 640 end
        MW.FireScript(dragged, "OnDragStart")
        MW.FireScript(dragged, "OnDragStop")
        dragged.GetCenter = getCenter
        Settle()
        for key, value in pairs({ focusKickIconOffsetX = 700, focusKickIconOffsetY = -640 }) do
            local setting = assert(rows["general." .. key])
            assert(ui:Reveal("focus", "Focus kick", setting))
            ui:RefreshSelection()
            Settle()
            local slider = assert(ui.unitEditorWidgets[setting.key], key .. " has no slider")
            assert(g[key] == value and slider:GetValue() == value, ("%s: saved %s, slider %s, dropped at %d"):format(
                key, tostring(g[key]), tostring(slider:GetValue()), value))
        end
        assert(ui:SelectPart("Castbar text", true))
        Settle()
        assert(ui.inspectedKey == "Castbar text" and not isPreview(), "the preview stayed open on another part")
        -- A search result for one of its settings opens the part: the button works on the first click there.
        local widthRow = rows["general.focusKickIconWidth"]
        assert(M.EditorPilot.RevealResult("opt_castbar", { controlId = widthRow.control, settingKey = widthRow.savedKey }))
        Settle()
        ClickPreview()
        CheckPreview("The first click after a search result")
        assert(mw:Select("home") and not M.cache.uf_editor.wrapper:IsShown())
        MW.FireScript(ui.body, "OnHide") -- The fixture dispatches inherited visibility events explicitly.
        assert(not isPreview(), "focus-kick preview remained after leaving the menu")
        Write("enableFocusKickIcon", wasEnabled)
    end
end
CheckEditorDetails()
dofile(root .. "/tools/tests/castbar_timer_placement_cases.lua")(MW, mw)
do
    local parts, api = M.AdvancedColorsParts, core._colorsAPI
    M._colorsCastbarDetailUnit = "target"
    api.SetCastbarTextColor(.8, .3, .2)
    api.ResetCastbarTargetNameColor()
    parts.ResetCastDetailRGB()
    local targetR, targetG, targetB = parts.CAST_DETAIL_COLORS[3].get()
    assert(targetR == 1 and targetG == 1 and targetB == 1,
        "unset target-name swatch followed the shared castbar text color")
    api.SetCastbarTargetNameColor(.1, .6, .7)
    parts.SetCastDetailRGB("TargetName", .4, .5, .2)
    local function Check(index, r, g, b)
        local rr, gg, bb = parts.CAST_DETAIL_COLORS[index].get()
        assert(rr == r and gg == g and bb == b, "wrong inherited cast text color for row " .. index)
    end
    Check(3, .4, .5, .2)
    parts.ResetCastDetailRGB()
    Check(3, .1, .6, .7)
    Check(1, .8, .3, .2)
    Check(2, .8, .3, .2)
end
print("castbar_options_menu_smoke " .. flavor .. ": controls, shared preview, context RGBA, Cancel and export owner passed")
