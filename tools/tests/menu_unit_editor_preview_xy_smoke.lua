-- Usage: lua5.1 menu_unit_editor_preview_xy_smoke.lua <root> <client>
-- A position the unit preview draws is edited on its handle (owner order 2026-12-11, "X Y ist immer wenn möglich in der
-- interaktiven preview"): while the handle is on show the key has no slider row, and a reveal selects the handle and puts the
-- cursor in the selection bar's field of its axis. While the handle is not on show, the row is back: no key is left without an editor.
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
        -- The default API provider is opaque. Model Retail's native GCD capability (menu_editor_shared_sample_smoke does the same).
        if client == "Mainline" then
            env.C_Spell = setmetatable({ GetSpellCooldownDuration = function() end }, { __index = env.C_Spell })
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
assert(M.Open("home")) mw:RunTimers()
assert(M.Open("uf_player")) mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540) ui.inspectorPanel:SetSize(380, 470) ui:Layout() mw:RunTimers()
local box = assert(ui.unitBox, "the Player editor built no preview")
local bar = box._msuf2SelectionBar
local focused
-- The fake edit boxes take no focus: the one asked for is recorded (the unit bar's fields, Frame Defaults' castbar X/Y strip).
local function Focus(self) focused = self end
for _, edit in ipairs({ bar.editX, bar.editY }) do edit.SetFocus = Focus end
local createBar = M.PreviewSelectionBar.Create
function M.PreviewSelectionBar.Create(...)
    local made = createBar(...)
    made.editX.SetFocus, made.editY.SetFocus = Focus, Focus
    return made
end
local checked = 0

-- The catalog part that holds the row: a part's inspector also lists rows other parts hold (UnitEditorSections' destinations).
local function Row(key)
    for _, part in pairs(ui.partByKey) do
        for _, row in ipairs(part.settings) do
            if row.savedKey == key then return row end
        end
    end
end
-- Whether the element's handle is on show: a unit preview handle is placed and shown; a castbar grip answers its placement.
local function Drawn(handle)
    if handle.placement then return handle.placement.spec.enabled() end
    return handle:IsShown() and handle._msufPlaced ~= false
end
-- One key in one state; shown: its handle is on show after the render. A handle made on the element's first draw is a function.
local function Check(part, key, handle, shown)
    assert(ui:SelectPart(part)) box:RequestRefresh("SMOKE_PREVIEW_XY") mw:RunTimers()
    if type(handle) == "function" then handle = handle() end
    local label = client .. " " .. ui.scope .. " " .. key .. (shown and " (handle shown)" or " (handle hidden)")
    assert(handle and Drawn(handle) == shown, label .. ": the preview did not draw the handle as set up")
    local row = assert(Row(key), label .. ": no part lists the key")
    assert(row.geometry == "x" or row.geometry == "y", label .. ": the row carries no axis")
    assert((ui.mod.adapter.PreviewField(ui, ui.partByKey[part], row) == handle) == shown, label .. ": the preview field does not follow the handle")
    M.PreviewSelectionBar.SelectHandle(box, nil)
    focused = nil
    assert(ui:Reveal(ui.scope, part, row), label .. ": the reveal did not land") mw:RunTimers()
    -- The fake frames' IsVisible reads only their own flag, so the listed entries tell whether the row stands.
    local listed = false
    for _, entry in ipairs(ui.entries or {}) do listed = listed or entry.setting == row end
    if shown then
        assert(not listed, label .. ": a slider row stands beside its handle")
        if handle.placement then
            assert(handle.placement.selected == handle, label .. ": the reveal did not pick the grip")
            local strip = handle.preview.editorHost._msuf2SelectionBar
            assert(strip and strip:IsShown() and focused == (row.geometry == "x" and strip.editX or strip.editY),
                label .. ": the reveal did not focus the castbar X/Y strip's field")
        else
            assert(box._selectedHandle == handle, label .. ": the reveal did not select the handle")
            assert(focused == (row.geometry == "x" and bar.editX or bar.editY), label .. ": the reveal did not focus the bar's field")
        end
    else
        assert(listed, label .. ": the row did not come back")
    end
    checked = checked + 1
end
local function Both(part, key, handle, show, hide)
    show() Check(part, key, handle, true)
    hide() Check(part, key, handle, false)
end

-- 1. The separate GCD bar: its handle while the bar is detached; attached, the rows stay (search lands on the detach switch).
local g = db.general
if ui.partByKey["GCD bar"] then
    g.showGCDBar = true
    for _, key in ipairs({ "general.gcdBarX", "general.gcdBarY" }) do
        Both("GCD bar", key, box.handleGcdBar, function() g.gcdBarDetached = true end, function() g.gcdBarDetached = false end)
    end
end

-- 2. The dispel symbol of every unit that lists its offsets: its handle while the symbol is on (the Dispel Symbol part shows its
-- sample).
local function ClientScopes(scopes)
    local supported = {}
    for _, scope in ipairs(scopes) do
        if M.SupportsFrameScope(scope) then
            supported[#supported + 1] = scope
        else
            local prior = ui.scope
            assert(not ui:SetScope(scope) and ui.scope == prior, client .. ": entered unavailable preview " .. scope)
        end
    end
    return supported
end
local symbolScopes = {}
for _, scope in ipairs(ClientScopes({ "player", "target", "focus", "boss", "arena" })) do
    assert(ui:SetScope(scope)) mw:RunTimers()
    local conf = db[scope]
    if Row(scope .. ".unitDispelSymbolX") then
        symbolScopes[#symbolScopes + 1] = scope
        -- The switch's write: the saved value, then the unit's runtime and preview apply. The symbol is an aura sensor: it is
        -- drawn only while the unit shows auras (player and focus do not by default).
        local function Symbol(on)
            return function()
                conf.unitDispelSymbolEnabled = on
                db.auras3["show" .. scope:sub(1, 1):upper() .. scope:sub(2)] = true
                M.RequestUnitDomains(scope, "SMOKE_DISPEL_SYMBOL", { applyUnit = true, preview = true }) mw:RunTimers()
            end
        end
        for _, axis in ipairs({ "X", "Y" }) do
            Both("Dispel Symbol", scope .. ".unitDispelSymbol" .. axis, box.handleDispelSymbol, Symbol(true), Symbol(false))
        end
    end
end
assert(#symbolScopes > 0, client .. ": no unit lists the dispel symbol offsets")

-- 6. The portrait's dragon: its handle while the portrait shows the always-on dragon artwork.
local dragonScopes = {}
for _, scope in ipairs(ClientScopes({ "player", "target", "focus", "boss" })) do
    assert(ui:SetScope(scope)) mw:RunTimers()
    local conf = db[scope]
    if Row(scope .. ".portraitDragonX") then
        dragonScopes[#dragonScopes + 1] = scope
        local function Dragon(on)
            return function()
                conf.portraitMode, conf.portraitDragonArtwork = "LEFT", on
                M.RequestUnitDomains(scope, "SMOKE_PORTRAIT_DRAGON", { applyUnit = true, preview = true }) mw:RunTimers()
            end
        end
        for _, axis in ipairs({ "X", "Y" }) do
            Both("Portrait", scope .. ".portraitDragon" .. axis, box.handlePortraitDragon, Dragon(true), Dragon(false))
        end
        -- The bar's writer keeps the shift in the setting's own range (-200..200).
        box._msuf2SelectionDeps.WriteOffsets(box, box.handlePortraitDragon, -999, 999, "SMOKE_PORTRAIT_DRAGON")
        assert(conf.portraitDragonX == -200 and conf.portraitDragonY == 200, client .. " " .. scope .. ": the dragon shift left its range")
        conf.portraitDragonX, conf.portraitDragonY = nil, nil
    end
end
assert(#dragonScopes > 0, client .. ": no unit lists the dragon shift")

-- The boss target marker: its handle keeps the offsets in the range of the rows.
if box.handleBossTarget then
    assert(ui:SetScope("boss")) mw:RunTimers()
    local conf = db.boss
    local beforeX, beforeY = conf.bossTargetIndicatorOffsetX, conf.bossTargetIndicatorOffsetY
    box._msuf2SelectionDeps.WriteOffsets(box, box.handleBossTarget, -9999, 9999, "SMOKE_BOSS_MARKER")
    assert(conf.bossTargetIndicatorOffsetX == -500 and conf.bossTargetIndicatorOffsetY == 500, client .. ": the boss target marker left its range: "
        .. tostring(conf.bossTargetIndicatorOffsetX) .. " " .. tostring(conf.bossTargetIndicatorOffsetY))
    conf.bossTargetIndicatorOffsetX, conf.bossTargetIndicatorOffsetY = beforeX, beforeY
end

-- 4. The resource bars beside the Player frame and their texts: a handle while the bar (its text) is drawn, made on that first
-- draw; while it is off, the rows are back. The selection bar's writer keeps each offset in its row's range.
assert(ui:SetScope("player")) mw:RunTimers()
local bars, env = db.bars, mw.env
assert(box.handleExtraHealth == nil and box.handleAltMana == nil, client .. ": a resource bar handle was made before its bar was drawn")
local function Bars(values)
    return function()
        for key, value in pairs(values) do bars[key] = value end
        M.RequestUnitDomains("player", "SMOKE_RESOURCE_BARS", { applyUnit = true, preview = true }) mw:RunTimers()
    end
end
local function Handle(field) return function() return box[field] end end
local function Clamped(field, prefix, x, y)
    box._msuf2SelectionDeps.WriteOffsets(box, box[field], -9999, 9999, "SMOKE_RESOURCE_BARS")
    assert(bars[prefix .. "X"] == -x and bars[prefix .. "Y"] == y, client .. ": " .. prefix .. " left its row's range: "
        .. tostring(bars[prefix .. "X"]) .. " " .. tostring(bars[prefix .. "Y"]))
    bars[prefix .. "X"], bars[prefix .. "Y"] = nil, nil
end
for _, axis in ipairs({ "X", "Y" }) do
    Both("Extra health bar", "bars.playerHPBarOffset" .. axis, Handle("handleExtraHealth"),
        Bars({ playerHPBarEnabled = true }), Bars({ playerHPBarEnabled = false }))
    Both("Extra health bar", "bars.playerHPBarTextOffset" .. axis, Handle("handleExtraHealthText"),
        Bars({ playerHPBarEnabled = true, playerHPBarTextEnabled = true }), Bars({ playerHPBarTextEnabled = false }))
end
Bars({ playerHPBarEnabled = true, playerHPBarTextEnabled = true })()
Clamped("handleExtraHealth", "playerHPBarOffset", 1000, 1000)
Clamped("handleExtraHealthText", "playerHPBarTextOffset", 300, 300)
Bars({ playerHPBarEnabled = false, playerHPBarTextEnabled = nil })()
-- A Shift group of Extra health and Class resource moves both by the same step: the bar hangs on the drawn power bar, and only
-- without one on the resource, which then carries it along.
do
    local Selection, Helpers, shift = mw.core.UFPreviewSelection, M.PreviewHelpers, false
    local isShift, showPower = env.IsShiftKeyDown, db.player.showPowerBar
    env.IsShiftKeyDown = function() return shift end
    local function Nudge(anchor, power, own)
        local label = client .. ": group nudge, Extra health " .. anchor .. (power and "" or ", power hidden")
        db.player.showPowerBar = power
        Bars({ playerHPBarEnabled = true, playerHPBarAnchor = anchor, playerHPBarOffsetX = 0, classPowerOffsetX = 0 })()
        assert(box.handleExtraHealth:IsShown() and box.handleClassPower:IsShown(), label .. ": a handle is not drawn")
        Selection.SelectHandle(box.handleClassPower, true)
        shift = true
        assert(Helpers.TogglePreviewGroup(box, box.handleExtraHealth, function(handle) Selection.SelectHandle(handle, true) end), label .. ": no group")
        shift = false
        local steps = M.GetHistoryState().undoCount
        box._msufLastNudgeSig = nil
        assert(Selection.NudgeSelected(box, 1, 0)) mw:RunTimers()
        assert(bars.classPowerOffsetX == 1 and bars.playerHPBarOffsetX == own,
            label .. ": resource " .. tostring(bars.classPowerOffsetX) .. ", Extra health " .. tostring(bars.playerHPBarOffsetX))
        assert(M.GetHistoryState().undoCount == steps + 1 and M.Undo(), label .. ": no single undo step") mw:RunTimers()
        assert(bars.classPowerOffsetX == 0 and bars.playerHPBarOffsetX == 0, label .. ": the undo left a bar moved")
        Helpers.ClearPreviewGroup(box)
        M.PreviewSelectionBar.SelectHandle(box, nil)
    end
    Nudge("POWER_TOP", true, 1) Nudge("POWER_BOTTOM", true, 1)
    Nudge("POWER_TOP", false, 0) Nudge("CLASS_TOP", true, 0)
    env.IsShiftKeyDown, db.player.showPowerBar = isShift, showPower
    Bars({ playerHPBarEnabled = false, playerHPBarAnchor = "CLASS_TOP" })()
    bars.playerHPBarAnchor, bars.playerHPBarOffsetX, bars.classPowerOffsetX = nil, nil, nil
end
-- The alternative mana bar shows the mana of a class whose own power is another: a Feral druid.
local unitClass, unitPowerType = env.UnitClass, env.UnitPowerType
env.UnitClass = function() return "Druid", "DRUID", 11 end
env.UnitPowerType = function() return 3, "ENERGY" end
for _, axis in ipairs({ "X", "Y" }) do
    Both("Alt mana bar", "bars.altManaOffset" .. axis, Handle("handleAltMana"), Bars({ showAltMana = true }), Bars({ showAltMana = false }))
    Both("Alt mana bar", "bars.altManaTextOffset" .. axis, Handle("handleAltManaText"),
        Bars({ showAltMana = true, altManaTextEnabled = true }), Bars({ altManaTextEnabled = false }))
end
Bars({ showAltMana = true, altManaTextEnabled = true })()
Clamped("handleAltMana", "altManaOffset", 1000, 50)
Clamped("handleAltManaText", "altManaTextOffset", 300, 300)
Bars({ showAltMana = false, altManaTextEnabled = nil })()
-- Fit must include both live bars even when Extra health hangs from the class resource.
do
    box.canvas:SetSize(520, 300)
    local body = box.mock._body
    local function CheckFit(direction)
        local _, _, _, x, y = box.mock:GetPoint(1)
        local scale = body:GetScale()
        local hp, mana = assert(body._msufSceneExtraHealth), assert(body._msufSceneAltMana)
        local _, _, _, hx, hy = hp:GetPoint(1)
        local _, _, _, mx = mana:GetPoint(1)
        assert(math.abs(x + hx * scale) + hp:GetWidth() * scale / 2 <= 260, client .. ": Fit clipped Extra health horizontally")
        assert(math.abs(x + mx * scale) + mana:GetWidth() * scale / 2 <= 260, client .. ": Fit clipped Alt mana")
        assert(math.abs(y + (body:GetHeight() / 2 + hy) * scale) + hp:GetHeight() * scale <= 150, client .. ": Fit clipped Extra health vertically")
        assert(y * direction < 0 and math.abs(y) + body:GetHeight() * scale / 2 <= 150, client .. ": Fit lost the Player frame")
        return scale
    end
    Bars({ playerHPBarEnabled = true, playerHPBarOffsetX = -1000, playerHPBarOffsetY = 1000,
        showAltMana = true, altManaOffsetX = 1000, altManaOffsetY = 50, altManaWidthMode = "custom", altManaWidth = 240 })()
    box.zoomFitButton:Click("LeftButton")
    mw:RunTimers()
    CheckFit(1)
    Bars({ playerHPBarOffsetX = 1000, playerHPBarOffsetY = -1000, altManaOffsetX = -1000 })()
    local fit = CheckFit(-1)
    local motion = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return true end
    for _, layout in ipairs({ "maximized", "restored" }) do
        M.frame.maximizeButton:Click() mw:RunTimers()
        local active = M.cache.uf_editor.editorUI.unitBox
        for _, key in ipairs({ "_msufSceneExtraHealth", "_msufSceneAltMana" }) do
            local parent = assert(active.mock._body[key], layout .. ": missing " .. key)
            while parent and parent ~= active do parent = parent:GetParent() end
            assert(parent == active, layout .. ": " .. key .. " belongs to another preview")
        end
    end
    M.Theme.ReducedMotionEnabled = motion
    Bars({ playerHPBarEnabled = false, showAltMana = false })()
    assert(body:GetScale() > fit, client .. ": hidden resource bars still shrink Fit")
    bars.playerHPBarOffsetX, bars.playerHPBarOffsetY, bars.altManaOffsetX, bars.altManaOffsetY = nil, nil, nil, nil
    bars.altManaWidthMode, bars.altManaWidth = nil, nil
end
env.UnitClass, env.UnitPowerType = unitClass, unitPowerType
-- The Ignore Pain example bar of the Class resource part (Retail only): its handle while the example draws it.
local extras = M.ResourceExtrasPreview
if client == "Mainline" then
    local function Effect(effect) return function() assert(extras.Select(effect)) box:RequestRefresh("SMOKE_RESOURCE_EXTRA") mw:RunTimers() end end
    for _, axis in ipairs({ "X", "Y" }) do
        Both("Class resource", "bars.resourceExtraOffset" .. axis, Handle("handleResourceExtra"), Effect("pain"), Effect("own"))
    end
    Effect("pain")()
    Clamped("handleResourceExtra", "resourceExtraOffset", 1000, 1000)
    Effect("own")()
end

-- 5. Frame Defaults' interrupt-ready box: its castbar grip while the "box" style draws it; the other styles keep the rows.
ui = assert(M.EditorPilot.Open("all frames", "Interrupt and latency"), client .. ": Frame Defaults did not open") mw:RunTimers()
ui.body:SetSize(1250, 540) ui.inspectorPanel:SetSize(380, 470) ui:Layout() mw:RunTimers()
local cast = assert(ui.castPreview, client .. ": Frame Defaults built no castbar preview")
assert(not cast.editorHost._msuf2SelectionBar, client .. ": the castbar X/Y strip was made before a grip was picked")
-- The rows' write: the saved value, then the castbar preview compiles the castbar config again and repaints.
local GP = M.GlobalPage
local function SetKick(key, value)
    GP.SetG(key, value, "SMOKE_KICK_READY", { castbar = true, preview = true }) GP.RefreshCastPreview() mw:RunTimers()
end
-- The box is drawn only on a castbar whose unit shows the indicator (no unit does by default; the player's never does).
SetKick("kickReadyShowTarget", true)
assert(M.SetCastbarPreviewUnit("target")) mw:RunTimers()
local function Kick(style)
    return function() SetKick("kickReadyStyle", style) end
end
local function KickGrip() return cast.kickPlacement and cast.kickPlacement.bar end
for _, key in ipairs({ "general.kickReadyOffsetX", "general.kickReadyOffsetY" }) do
    Both("Interrupt and latency", key, KickGrip, Kick("box"), Kick("border"))
end
-- The castbar preview's unit decides whether the box is drawn: a unit switch lists the rows anew, with no part picked again.
local function Listed(key)
    for _, entry in ipairs(ui.entries or {}) do if entry.setting == Row(key) then return true end end
    return false
end
Kick("box")()
assert(ui:SelectPart("Interrupt and latency")) mw:RunTimers()
assert(not Listed("general.kickReadyOffsetX"), client .. ": the interrupt-ready X row stands beside its grip")
assert(M.SetCastbarPreviewUnit("player")) mw:RunTimers()
assert(Listed("general.kickReadyOffsetX"), client .. ": the player's castbar draws no box, the interrupt-ready X row did not come back")
assert(M.SetCastbarPreviewUnit("target")) mw:RunTimers()
assert(not Listed("general.kickReadyOffsetX"), client .. ": the target's castbar draws the box again, the X row stayed")
-- Drag and arrow nudge stay inside the rows' range (-50..50) and write through the rows' own setter.
local grip = KickGrip()
-- The world's color picker is an opaque stub; a closed one lets the arrow keys through (menu_editor_shared_sample_smoke does the same).
env.ColorPickerFrame = { IsShown = function() return false end }
World.FireScript(grip, "OnMouseDown", "LeftButton")
g.kickReadyOffsetX = 49
cast.castRow:GetScript("OnKeyDown")(cast.castRow, "RIGHT") mw:RunTimers()
cast.castRow:GetScript("OnKeyDown")(cast.castRow, "RIGHT") mw:RunTimers()
assert(g.kickReadyOffsetX == 50, client .. ": the arrow nudge left the interrupt-ready range: " .. tostring(g.kickReadyOffsetX))
World.FireScript(grip, "OnDragStart")
env.GetCursorPosition = function() return 360, 240 - 5000 end
grip:GetScript("OnUpdate")(grip)
World.FireScript(grip, "OnDragStop") mw:RunTimers()
env.GetCursorPosition = function() return 360, 240 end
assert(g.kickReadyOffsetY == -50, client .. ": the drag left the interrupt-ready range: " .. tostring(g.kickReadyOffsetY))
-- The grips' exact X/Y strip (the unit editor's selection bar): a typed value lands in the grip's range as one undo step, and
-- with no grip picked the strip is hidden. The interrupt-ready box, then the GCD bar (Retail) and a timer bar with its time text.
local strip = assert(cast.editorHost._msuf2SelectionBar, client .. ": no castbar X/Y strip after a grip was picked")
local function Typed(grip, axis, value, read, expected)
    World.FireScript(grip, "OnMouseDown", "LeftButton") mw:RunTimers()
    assert(strip:IsShown(), client .. ": the X/Y strip is hidden with a grip picked")
    local edit, before, steps = axis == "x" and strip.editX or strip.editY, read(), M.GetHistoryState().undoCount
    World.FireScript(edit, "OnEditFocusGained")
    edit:SetText(tostring(value))
    World.FireScript(edit, "OnEnterPressed") mw:RunTimers()
    assert(read() == expected, ("%s: %s typed as %s landed as %s, expected %s"):format(client, axis, value, tostring(read()), expected))
    assert(M.GetHistoryState().undoCount == steps + 1 and M.Undo(), client .. ": the typed " .. axis .. " left no single undo step")
    mw:RunTimers()
    assert(read() == before, client .. ": the undo did not restore " .. axis .. ": " .. tostring(read()))
end
Typed(grip, "x", -999, function() return g.kickReadyOffsetX end, -50)
Typed(grip, "y", 999, function() return g.kickReadyOffsetY end, 50)
local typed = 2
assert(M.SetCastbarPreviewUnit("player")) mw:RunTimers()
assert(not strip:IsShown(), client .. ": the X/Y strip stayed with the interrupt-ready box gone")
if client == "Mainline" then
    g.showGCDBar, g.gcdBarDetached = true, true
    assert(ui:SelectPart("GCD bar")) mw:RunTimers()
    cast.timerCanvas:SetSize(520, 360) cast:Refresh()
    local gcd = assert(M.TimerBarPreview.EditorHandle(cast, "general.gcdBarX"), client .. ": the detached GCD bar has no grip")
    Typed(gcd, "y", -99999, function() return g.gcdBarY end, -1500)
    typed = typed + 1
    g.showGCDBar, g.gcdBarDetached = nil, nil
end
local timers = mw.core.TimerBars
do
    -- The timers are Player's (Player > Castbar): the Player preview's X/Y fields type their places, clamped as the game keeps them.
    local player = assert(M.EditorPilot.Open("player", "timer:breath")) mw:RunTimers()
    local box = player.unitBox
    local unitStrip = assert(box._msuf2SelectionBar, client .. ": the Player preview has no X/Y strip")
    local function TypedOnPlayer(grip, axis, value, read, expected)
        assert(grip and grip:IsShown() and M.PreviewSelectionBar.SelectHandle(box, grip)) mw:RunTimers()
        local edit, before, steps = axis == "x" and unitStrip.editX or unitStrip.editY, read(), M.GetHistoryState().undoCount
        assert(edit:IsShown() and edit:IsEnabled(), client .. ": the " .. axis .. " field is off with a timer handle picked")
        World.FireScript(edit, "OnEditFocusGained")
        edit:SetText(tostring(value))
        World.FireScript(edit, "OnEnterPressed") mw:RunTimers()
        assert(read() == expected, ("%s: %s typed as %s landed as %s, expected %s"):format(client, axis, value, tostring(read()), expected))
        assert(M.GetHistoryState().undoCount == steps + 1 and M.Undo(), client .. ": the typed " .. axis .. " left no single undo step")
        mw:RunTimers()
        assert(read() == before, client .. ": the undo did not restore " .. axis .. ": " .. tostring(read()))
    end
    local timerBar = box.handleTimer_breath_bar
    TypedOnPlayer(timerBar, "x", 99999, function() return timers.Get("breath", "x") end, 2000)
    TypedOnPlayer(box.handleTimer_breath_time, "y", 999, function() return timers.Get("breath", "timeY") end, 300)
    typed = typed + 2
    -- The strip works with the saved place, not with where the preview happens to draw the part.
    box.mock.GetCenter = function() return 0, 0 end
    local function Placed(grip, key, value)
        grip.GetCenter = function() return 37, 91 end
        TypedOnPlayer(grip, key:match("[xX]$") and "x" or "y", value, function() return timers.Get("breath", key) end, value)
        grip.GetCenter = nil
        typed = typed + 1
    end
    Placed(timerBar, "y", 210) Placed(timerBar, "x", 12)
    Placed(box.handleTimer_breath_label, "labelX", 10)
    if client == "Mainline" then
        g.showGCDBar, g.gcdBarDetached = true, true
        assert(player:SelectPart("GCD bar")) box:RequestRefresh("SMOKE_GCD") mw:RunTimers()
        box.handleGcdBar.GetCenter = function() return 37, 91 end
        TypedOnPlayer(box.handleGcdBar, "y", -150, function() return tonumber(g.gcdBarY) or -180 end, -150)
        typed = typed + 1
        box.handleGcdBar.GetCenter, g.showGCDBar, g.gcdBarDetached = nil, nil, nil
    end
    box.mock.GetCenter = nil
    assert(player:SelectPart("Castbar")) mw:RunTimers()
    assert(not timerBar:IsShown() and box._selectedHandle ~= timerBar, client .. ": the timer handle stayed after its part was left")
end
for _, key in ipairs({ "kickReadyStyle", "kickReadyOffsetX", "kickReadyOffsetY", "kickReadyShowTarget" }) do SetKick(key, nil) end

-- Native frames outlive an invalidated page. Their scripts must not keep either sample painter alive.
do
    bars.playerHPBarEnabled = true
    bars.resourceMarks = { { enabled = true, target = "PLAYER", mode = "PERCENT", value = 45, mark = true } }
    local player = assert(M.EditorPilot.Open("player", "Resource marks"))
    player.unitBox:RequestRefresh("SETTINGS") mw:RunTimers()
    local entry = M.cache.uf_editor
    local painters = setmetatable({ assert(entry.barsPainter), assert(entry.extrasPainter) }, { __mode = "v" })
    collectgarbage("collect")
    assert(painters[1] and painters[2], "the active preview lost a painter")
    M.InvalidatePage("uf_editor")
    collectgarbage("collect")
    assert(not next(painters), "a discarded preview retained a painter")
end
assert(checked > 0, client .. ": no moved key was checked")
print(("PASS unit editor preview X/Y %s: %d key states, %d typed castbar strip values (dispel symbol: %s; dragon: %s)"):format(client,
    checked, typed, table.concat(symbolScopes, " "), table.concat(dragonScopes, " ")))
