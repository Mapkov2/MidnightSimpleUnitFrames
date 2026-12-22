local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local cursorX, cursorY = 0, 0
local w = World.Open(root, flavor, { page = "gameplay", beforeCore = function(world)
    world.env.TotemFrame = false
    world.env.GetCursorPosition = function() return cursorX, cursorY end
end })
local M, env, core = w.M, w.env, w.core
local gameplay = M.EnsureDB().gameplay
gameplay.enableCombatTimer = true
local chat = env.CreateFrame("Frame", nil, env.UIParent)
chat:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 5, 5)
chat:SetSize(294, 157)
env.ChatFrame1 = chat
core.MSUF_ApplyGameplayVisuals()
for _, section in pairs(M.cache.gameplay.sections) do
    if section._msuf2CollapsibleEntry then section._msuf2CollapsibleEntry.SetOpenImmediate(true) end
end
w:RunTimers()
M.Refresh(M.cache.gameplay.ctx)
-- UX12 C8-16: the totem From/To choices name their point for the player, never the raw anchor word.
for _, key in ipairs({ "gameplay.playerTotemsAnchorFrom", "gameplay.playerTotemsAnchorTo" }) do
    local _, list = M.RuntimeControlCatalog.FindBySettingKey(key, "gameplay")
    assert(list and #list.values == 9 and list.values[1].text == "Top left" and list.values[9].text == "Bottom right",
        key .. " shows raw anchor words")
end
local _, dropdown = M.RuntimeControlCatalog.FindBySettingKey("gameplay.combatTimerAnchor", "gameplay")
assert(dropdown, "Combat timer anchor dropdown missing")
dropdown._msuf2CommandAction.set("chat")
gameplay.combatOffsetX, gameplay.combatOffsetY = 3, 119
core.MSUF_ApplyGameplayVisuals()
local timer
for _, frame in ipairs(w.world.widgets.frames) do
    if frame:GetName() == "MSUF_CombatTimerFrame" then timer = frame break end
end
assert(timer, "Combat timer frame was not created")
local selfPoint, relative, relativePoint, x, y = timer:GetPoint()
assert(gameplay.combatTimerAnchor == "chat" and selfPoint == "CENTER"
    and relative == chat and relativePoint == "TOPRIGHT" and x == 3 and y == 119,
    "Combat timer did not anchor to the chat's top-right edge")
local mockAnchor = { GetCenter = function() return 100, 200 end,
    GetRight = function() return 150 end, GetTop = function() return 240 end }
local dragged = { GetCenter = function() return 155, 250 end }
local stored = {}
core.EditModeKinds.gameplay:applyDrag(dragged, stored, "x", "y", mockAnchor, false, nil, "TOPRIGHT")
assert(stored.x == 5 and stored.y == 10, "Combat timer drag did not store offsets from the chat corner")
dropdown._msuf2CommandAction.set("none")
core.MSUF_ApplyGameplayVisuals()
local _, resetAnchor, resetPoint = timer:GetPoint()
assert(resetAnchor == env.UIParent and resetPoint == "CENTER", "Combat timer kept the chat anchor after changing it")
local link = assert(M.RuntimeControlCatalog.Get(M.ControlMeta("gameplay", "advanced", "timer.open_colors").controlId),
    "The Combat Timer has no Colors link")
link.widget:Click()
w:RunTimers()
assert(M.activeKey == "opt_colors" and M.colorsPainterCategory == "unit"
    and M.cache.opt_colors.sections.colors_gameplay._msuf2CollapsibleEntry.open == true,
    "The Combat Timer colors link did not open Colors > Unitframes > Combat Feedback")

-- Disabling Blizzard TotemFrame clears an active preview through the queued gameplay apply and
-- must drop the Preview button back to its normal role without a manual page refresh.
assert(M.Open("gameplay") ~= false)
env.TotemFrame = env.CreateFrame("Frame", nil, env.UIParent)
local _, enableTotem = M.RuntimeControlCatalog.FindBySettingKey("gameplay.enablePlayerTotems", "gameplay")
local previewRec = M.RuntimeControlCatalog.Get(M.ControlMeta("gameplay", "advanced", "totem_frame.preview").controlId)
local previewBtn = assert(previewRec and previewRec.widget, "TotemFrame Preview button missing")
assert(enableTotem, "Blizzard TotemFrame switch missing")
local seenRole
local origApplyRole = M.Theme.ApplyButtonRole
M.Theme.ApplyButtonRole = function(btn, role, ...)
    if btn == previewBtn then seenRole = role end
    return origApplyRole(btn, role, ...)
end
if not gameplay.enablePlayerTotems then enableTotem:Click() end
w:RunTimers()
previewBtn:Click()
assert(core.MSUF_PlayerTotems_IsPreviewActive() == true and seenRole == "success",
    "TotemFrame Preview button did not enter the active role")
enableTotem:Click()
local scheduler = core.Scheduler
for _ = 1, 20 do
    local onUpdate = scheduler.frame:GetScript("OnUpdate")
    if onUpdate then onUpdate(scheduler.frame, 0.02) end
    w:RunTimers()
end
assert(not scheduler.pending.MSUF_GAMEPLAY_APPLY, "gameplay apply stayed pending")
assert(core.MSUF_PlayerTotems_IsPreviewActive() == false and seenRole == "normal",
    "TotemFrame Preview button kept role " .. tostring(seenRole) .. " after disabling the helper")
M.Theme.ApplyButtonRole = origApplyRole
print("PASS combat timer chat anchor, menu and drag: " .. flavor)

-- Preview remains independently available with the live TotemFrame override off.
env.TotemFrame = env.CreateFrame("Frame", nil, env.UIParent)
gameplay.enablePlayerTotems = false
core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
core.MSUF_PlayerTotems_TogglePreview()
local sample
for _, frame in ipairs(w.world.widgets.frames) do
    if frame:GetName() == "MSUF_PlayerTotemsPreviewFrame" then sample = frame break end
end
local overlay = assert(sample._msufDragOverlay)
assert(sample:IsShown() and overlay:IsShown())
core.MSUF_PlayerTotems_TogglePreview()
assert(not core.MSUF_PlayerTotems_IsPreviewActive() and not sample:IsShown() and not overlay:IsShown(), "totem preview stuck on")
print("PASS independent TotemFrame preview")

gameplay.playerTotemsIconSize = 24
gameplay.playerTotemsOffsetX, gameplay.playerTotemsOffsetY = 0, 0
core.MSUF_PlayerTotems_TogglePreview()
local drag, attach = nil, core.EditModeKinds.Attach
core.EditModeKinds.Attach = function(_, owner, callback)
    assert(owner == overlay)
    drag = callback
end
function sample:GetEffectiveScale() return self:GetScale() * env.UIParent:GetEffectiveScale() end
overlay:GetScript("OnMouseDown")(overlay, "LeftButton")
cursorX, cursorY = 100, -72
drag(overlay)
overlay:GetScript("OnMouseUp")(overlay, "LeftButton")
core.EditModeKinds.Attach = attach
local _, _, _, x, y = sample:GetPoint()
local scale = sample:GetEffectiveScale()
assert(math.abs(x * scale - cursorX) <= scale / 2 and math.abs(y * scale - cursorY) <= scale / 2, "wrong Totem drag distance")
assert(gameplay.playerTotemsOffsetX == x and gameplay.playerTotemsOffsetY == y)
print("PASS Totem preview drag")

gameplay.enablePlayerTotems = true
env.TotemFrame:SetScale(0.9)
for _, size in ipairs({ 8, 9, 10, 11, 12, 13, 64 }) do
    gameplay.playerTotemsIconSize = size
    core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
    assert(math.abs(sample:GetScale() * 37 - size) < 0.001, "Totem preview size " .. size)
    assert(math.abs(env.TotemFrame:GetScale() * 37 - size * 0.9) < 0.001, "live Totem size " .. size)
end
gameplay.enablePlayerTotems = false
core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
assert(env.TotemFrame:GetScale() == 0.9)
print("PASS Totem icon size range")
