local root, flavor = assert(arg[1]), assert(arg[2])
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local narrow = flavor == "Vanilla" or flavor == "Forever"
local cursor = 400
local w = World.Open(root, flavor, { open = false, beforeCore = function(world)
    world.env.TotemFrame = false
    world.env.GetCursorPosition = function() return cursor, 300 end
end })
local M, core = w.M, w.core
M.formContentMaxWidth = narrow and 580 or 900
local gameplay = M.EnsureDB().gameplay
gameplay.enableCombatTimer = true
gameplay.combatTimerBrackets = true
assert(M.Open("gameplay") ~= false)
w:RunTimers()

local function Control(key)
    local _, widget = M.RuntimeControlCatalog.FindBySettingKey("gameplay." .. key, "gameplay")
    return assert(widget, "missing Combat Timer control: " .. key)
end

local anchor = Control("combatTimerAnchor")
local slider = Control("combatFontSize")
local format = Control("combatTimerBrackets")
local xOffset = Control("combatOffsetX")
local _, _, _, anchorX = anchor:GetPoint()
local _, _, _, sliderX, sliderY = slider:GetPoint()
local formatTitle = format._msuf2Title or format
local _, _, _, formatX, formatY = formatTitle:GetPoint()
local _, _, _, _, fieldY = format:GetPoint()
local _, _, _, _, offsetY = xOffset._msuf2Title:GetPoint()
assert((anchorX == sliderX) == narrow, "expected timer layout was not built")
assert(formatX == sliderX and formatY <= sliderY - slider:GetHeight() - 8,
    "Combat Timer format overlaps the size slider")
assert(offsetY <= fieldY - format:GetHeight() - 12, "Combat Timer format overlaps the offsets")
assert(format._msuf2ControlKind == "dropdown", "Combat Timer format is not a dropdown")

core.MSUF_ApplyGameplayVisuals()
local timerText
for _, frame in ipairs(w.world.widgets.frames) do
    if frame:GetName() == "MSUF_CombatTimerFrame" then
        for _, region in ipairs({ frame:GetRegions() }) do
            if region:GetObjectType() == "FontString" then timerText = region break end
        end
        break
    end
end
assert(timerText, "Combat Timer text not created")
assert(format:GetValue() == "square" and timerText:GetText() == "[0:00]", "legacy enabled checkbox lost square brackets")

gameplay.combatTimerBrackets = false
core.MSUF_ApplyGameplayVisuals()
M.Refresh(M.cache.gameplay.ctx)
assert(format:GetValue() == "none" and timerText:GetText() == "0:00", "legacy disabled checkbox lost plain display")

local choices = {
    { "none", "1:23", "0:00" },
    { "square", "[1:23]", "[0:00]" },
    { "round", "(1:23)", "(0:00)" },
    { "curly", "{1:23}", "{0:00}" },
    { "angle", "<1:23>", "<0:00>" },
}
assert(#format.values == #choices, "dropdown lost a timer format")
for index, choice in ipairs(choices) do
    local item = format.values[index]
    local value, example, placeholder = unpack(choice)
    assert(item.value == value and item.text == example, "format example differs at " .. index)
    format._msuf2CommandAction.set(value)
    core.MSUF_ApplyGameplayVisuals()
    assert(gameplay.combatTimerBrackets == value and timerText:GetText() == placeholder, "format did not apply: " .. value)
end

gameplay.combatTimerPadMinutes = true
gameplay.combatTimerKeepLast = true
w.world:EnterCombat()
core.MSUF_Gameplay_TickCombatTimer("PLAYER_REGEN_DISABLED")
w.world.widgets:AdvanceTime(83)
core.MSUF_Gameplay_TickCombatTimer()
assert(timerText:GetText() == "<01:23>", "combat timer lost its format or minute padding")
w.world:LeaveCombat()
core.MSUF_Gameplay_TickCombatTimer("PLAYER_REGEN_ENABLED")
format._msuf2CommandAction.set("round")
core.MSUF_ApplyGameplayVisuals()
assert(timerText:GetText() == "(01:23)", "changing the format discarded the retained elapsed time")
format._msuf2CommandAction.set("none")
core.MSUF_ApplyGameplayVisuals()
assert(timerText:GetText() == "01:23", "return to plain format failed")

-- Non-numeric playerTotemsIconSize must be coerced/clamped instead of aborting EnsureGameplayDefaults.
for _, sample in ipairs({ { "24", 24 }, { "100", 64 }, { false, 24 }, { {}, 24 } }) do
    gameplay.enablePlayerTotems = false
    gameplay.playerTotemsIconSize = sample[1]
    gameplay.playerTotemsAnchorFrom = nil
    local normalized = core.MSUF_EnsureGameplayDefaults()
    assert(normalized.playerTotemsIconSize == sample[2],
        "expected playerTotemsIconSize=" .. tostring(sample[2]) .. ", got " .. tostring(normalized.playerTotemsIconSize))
    assert(normalized.playerTotemsAnchorFrom == "TOPLEFT", "defaults after playerTotemsIconSize were skipped")
end

-- Every place on the screen can be stored, and the menu shows it: one range for drag, arrow keys and sliders.
-- Past it a drag clamps on commit, and perpendicular arrow nudges never clamp an untouched axis.
local _, limit = xOffset:GetMinMaxValues()
for _, id in ipairs({ "gameplay_state", "gameplay_class_specific" }) do
    M.cache.gameplay.sections[id]._msuf2CollapsibleEntry.SetOpenImmediate(true)
    assert(M.Widgets.EnsureSectionContent(M.cache.gameplay.sections[id]), id .. " did not build")
end
for _, key in ipairs({ "combatOffsetY", "combatStateOffsetX", "combatStateOffsetY", "playerTotemsOffsetX", "playerTotemsOffsetY" }) do
    local low, high = Control(key):GetMinMaxValues()
    assert(low == -limit and high == limit, key .. " has a range of its own: " .. low .. " to " .. high)
end
gameplay.enableCombatStateText, gameplay.lockCombatState = true, false
core.MSUF_ApplyGameplayVisuals()
local timerFrame, stateFrame
for _, frame in ipairs(w.world.widgets.frames) do
    if frame:GetName() == "MSUF_CombatTimerFrame" then timerFrame = frame end
    if frame:GetName() == "MSUF_CombatStateFrame" then stateFrame = frame end
end
assert(timerFrame and stateFrame, "Combat Timer or Combat Enter/Leave frame not found")
gameplay.lockCombatTimer = false
gameplay.combatTimerClickThrough = false
gameplay.combatTimerAnchor = "none"
gameplay.combatOffsetX, gameplay.combatOffsetY = 0, 0
core.MSUF_ApplyGameplayVisuals()
local savedUIParentCenter = w.world.env.UIParent.GetCenter
w.world.env.UIParent.GetCenter = function() return 1280, 720 end
local dropX = 2280
timerFrame.GetCenter = function() return dropX, 720 end
timerFrame.GetEffectiveScale = function() return 1 end
stateFrame.GetCenter, stateFrame.GetEffectiveScale = timerFrame.GetCenter, timerFrame.GetEffectiveScale
timerFrame:Show()
local function Drop(x)
    dropX = x
    core.EditModeKinds.gameplay:beginDrag(timerFrame, "Combat timer position", "gameplay:combatTimer:position")
    timerFrame:GetScript("OnDragStop")(timerFrame)
    core.EditModeKinds.gameplay:beginDrag(stateFrame, "Combat enter/leave position", "gameplay:combatState:position")
    stateFrame:GetScript("OnDragStop")(stateFrame)
    return gameplay.combatOffsetX, gameplay.combatStateOffsetX
end
local draggedX, stateX = Drop(2280)
assert(draggedX == 1000 and stateX == 1000,
    ("near the edge of a 2560 wide screen the timer went to %s and the combat text to %s"):format(draggedX, stateX))
draggedX, stateX = Drop(1280 + 2 * limit)
assert(draggedX == limit and stateX == limit, ("drag past limit stored X=%s and %s"):format(draggedX, stateX))
stateFrame._msufGameplayNudgeFn(stateFrame, 1, 0)
assert(gameplay.combatStateOffsetX == limit, "arrow key stored a combat text X outside its slider: " .. gameplay.combatStateOffsetX)
timerFrame._msufGameplayNudgeFn(timerFrame, 0, 1)
assert(gameplay.combatOffsetX == draggedX and gameplay.combatOffsetY == 1,
    "vertical nudge shifted X from " .. tostring(draggedX) .. " to " .. tostring(gameplay.combatOffsetX))
-- Legacy saved offset beyond the range must stay untouched during a perpendicular nudge.
local beyond = limit + 200
gameplay.combatOffsetX, gameplay.combatOffsetY = beyond, 0
timerFrame._msufGameplayNudgeFn(timerFrame, 0, 1)
assert(gameplay.combatOffsetX == beyond and gameplay.combatOffsetY == 1,
    "vertical nudge clamped legacy X from " .. beyond .. " to " .. tostring(gameplay.combatOffsetX))
gameplay.combatOffsetY = -beyond
timerFrame._msufGameplayNudgeFn(timerFrame, -1, 0)
assert(gameplay.combatOffsetX == limit and gameplay.combatOffsetY == -beyond, "horizontal nudge changed legacy Y")

-- A chat anchor can have no coordinates yet. Finishing the drag must then preserve both saved axes.
local chat = w.env.CreateFrame("Frame", nil, w.env.UIParent)
w.env.ChatFrame1 = chat
gameplay.combatTimerAnchor = "chat"
gameplay.combatOffsetX, gameplay.combatOffsetY = 1000, -925
chat.GetRight, chat.GetTop = function() end, function() end
core.MSUF_ApplyGameplayVisuals()
core.EditModeKinds.gameplay:beginDrag(timerFrame, "Combat timer position", "gameplay:combatTimer:position")
timerFrame:GetScript("OnDragStop")(timerFrame)
assert(gameplay.combatOffsetX == 1000 and gameplay.combatOffsetY == -925,
    ("unavailable chat anchor changed saved offsets to %s, %s"):format(gameplay.combatOffsetX, gameplay.combatOffsetY))
local _, restoredAnchor, point, x, y = timerFrame:GetPoint()
assert(restoredAnchor == chat and point == "TOPRIGHT" and x == 1000 and y == -925, "failed drag did not reanchor the timer")
dropX = 2 * limit
chat.GetRight, chat.GetTop = function() return 100 end, function() return 2 * limit end
core.EditModeKinds.gameplay:beginDrag(timerFrame, "Combat timer position", "gameplay:combatTimer:position")
timerFrame:GetScript("OnDragStop")(timerFrame)
assert(gameplay.combatOffsetX == limit and gameplay.combatOffsetY == -limit, "valid chat drag did not clamp both axes")
w.world.env.UIParent.GetCenter = savedUIParentCenter

-- The TotemFrame preview keeps to the same range with the mouse and the arrow keys.
w.env.TotemFrame = w.env.CreateFrame("Frame", nil, w.env.UIParent)
gameplay.enablePlayerTotems, gameplay.playerTotemsAnchor = true, "none"
gameplay.playerTotemsOffsetX, gameplay.playerTotemsOffsetY = limit - 5, -6
core.MSUF_ApplyGameplayVisuals()
core.MSUF_PlayerTotems_TogglePreview()
local handle
for _, frame in ipairs(w.world.widgets.frames) do
    if frame._msufGameplayNudgeFn and frame ~= timerFrame and frame ~= stateFrame then handle = frame end
end
assert(handle, "TotemFrame preview handle not found"):GetScript("OnMouseDown")(handle, "LeftButton")
cursor = 700
local driver = core.EditModeDragDriver.GetFrame()
driver:GetScript("OnUpdate")(driver, .02)
assert(gameplay.playerTotemsOffsetX == limit and gameplay.playerTotemsOffsetY == -6,
    "TotemFrame drag stored X outside its slider: " .. gameplay.playerTotemsOffsetX)
handle:GetScript("OnMouseUp")(handle, "LeftButton")
handle._msufGameplayNudgeFn(handle, 1, 1)
assert(gameplay.playerTotemsOffsetX == limit and gameplay.playerTotemsOffsetY == -5,
    ("TotemFrame arrow keys stored %s, %s"):format(gameplay.playerTotemsOffsetX, gameplay.playerTotemsOffsetY))

print("PASS Combat Timer format, compatibility and " .. (narrow and "stacked" or "wide") .. " layout: " .. flavor)
