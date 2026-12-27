-- A double-click on a mover opens its editor part like a right-click does, never starts a second
-- drag, and stays silent in combat. The second press of the pair arrives as in the client:
-- OnMouseDown, OnMouseUp, then OnDoubleClick in place of the second OnClick.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_entry_view_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true })
local M, core, env = mw.M, mw.core, mw.env
local em = assert(core.PublicGlobals.MSUF_EM2)
local function Settle() mw:RunTimers() M.Theme.StopAllMenuAnimations() end

local function Rect(left, right, bottom, top)
    return {
        GetLeft = function() return left end, GetRight = function() return right end,
        GetBottom = function() return bottom end, GetTop = function() return top end,
        GetEffectiveScale = function() return 1 end, IsVisible = function() return true end,
    }
end
local cast = Rect(10, 210, 10, 30)
cast.timeText, cast.castText = Rect(160, 200, 15, 25), Rect(20, 100, 15, 25)
local config = assert(em.Registry.Get("castbar_player"))
config.getFrame, config.isEnabled = function() return cast end, function() return true end
env.GetCursorPosition = function() return 180 * env.UIParent:GetEffectiveScale(), 20 * env.UIParent:GetEffectiveScale() end
local unit = Rect(10, 210, 10, 30)
unit.hpBar = Rect(10, 210, 10, 30)
local unitConfig = assert(em.Registry.Get("player"))
unitConfig.getFrame, unitConfig.isEnabled = function() return unit end, function() return true end
em.State.IsActive = function() return true end
em.Movers.Show()
local mover = assert(em.Movers.Get("castbar_player"))
local edge = mover._brd
assert(edge and edge._msufBorderLines and #edge._msufBorderLines == 4, "a mover needs only four flat border lines")
assert(edge._msufBorderLines[1]:GetHeight() == 1 and edge._msufBorderLines[3]:GetWidth() == 1, "mover border must be one unit thick")
assert(edge._msufBorderLines[1]:GetParent() == edge and edge:GetFrameLevel() == mover:GetFrameLevel() - 1, "mover border layer")

local clock, skew = env.GetTime, 0
env.GetTime = function() return clock() + skew end
local begins, opened = 0, 0
local beginDrag, openElement = em.Ticker.BeginDrag, em.Focus.OpenElement
em.Ticker.BeginDrag = function(...) begins = begins + 1 return beginDrag(...) end
em.Focus.OpenElement = function(...) opened = opened + 1 return openElement(...) end
local function Fire(script, button)
    local handler = mover:GetScript(script)
    if handler then return handler(mover, button) end
end
local function DoubleClick()
    Fire("OnMouseDown", "LeftButton") Fire("OnMouseUp", "LeftButton") Fire("OnClick", "LeftButton")
    skew = skew + 0.1
    Fire("OnMouseDown", "LeftButton") Fire("OnMouseUp", "LeftButton") Fire("OnDoubleClick", "LeftButton")
end

-- Edit Mode entered with the options window open: no toolbar was ever built, the movers beside the window work.
assert(em.HUD.Show() and em.HUDDock.menuPaused and not env.MSUF_EM2_HUD, "fixture: the open window did not park the first toolbar")
-- A single click selects and opens the quick popup only; it never opens the editor.
Fire("OnMouseDown", "LeftButton") Fire("OnMouseUp", "LeftButton") Fire("OnClick", "LeftButton")
assert(opened == 0 and begins == 1, "a single click opened the editor or began two drags")
assert(edge:GetFrameLevel() == 511, "a click beside the open options window did not mark the frame")
em.HUDSelection.UpdateGroupList(env.UIParent, { player = true, target = true, focus = true, pet = true }, 4)
assert(not em.HUDDock.groupList:IsShown(), "the group list covers the open options window")
em.HUDSelection.UpdateGroupList(env.UIParent, nil, 0)

begins, skew = 0, skew + 5
DoubleClick()
Settle()
assert(opened == 1, "a double-click did not run the right-click route once: " .. opened)
assert(M.cache.uf_editor.editorUI.inspectedKey == "Castbar time", "double-clicking the displayed timer did not open its component")
assert(core.PublicGlobals.MSUF_EM2_MenuFocusRequest.consumed, "the Options route did not consume the exact component")
assert(begins == 1, "the second press of a double-click began another drag: " .. begins)
assert(not em.Ticker.IsDragging() and not mover._dragging, "a double-click left a drag running")

-- The toolbar says so: with a frame selected and no popup open its hint line names the arrow nudge with its
-- Shift/Ctrl/Alt steps and both routes to the settings.
local function HintShown(text)
    for _, region in ipairs({ env.MSUF_EM2_HUD_Row2:GetRegions() }) do
        if region.GetText and region:IsShown() and region:GetText() == text then return region end
    end
end
local hintText = "Drag or use arrows (Shift 5 px, Ctrl 10 px, Alt grid). Click, then open settings in the popup."
assert(M.frame:IsShown(), "the editor menu closed before toolbar parking was checked")
assert(not em.HUD.IsShown(), "the toolbar showed over the open settings menu")
assert(em.HUD.Show() and not em.HUD.IsShown(), "HUD.Show reopened the toolbar above the open menu")
M.HideSlashMenuAndMinibar(M.frame)
Settle()
assert(not M.frame:IsShown(), "the settings menu did not close before toolbar inspection")
assert(em.HUD.Show())
skew = skew + 10
em.HUD.RefreshControls(true)
assert(HintShown(hintText), "the toolbar hint lost the arrow nudge, its Shift/Ctrl/Alt steps or the popup link")
assert(#hintText <= 100, "the toolbar hint outgrew two short lines")

-- Opening the menu parks both rows, even if a bridge repeats HUD.Show while editing.
em.HUD.SetMenuVisible(true)
assert(not em.HUD.IsShown() and not env.MSUF_EM2_HUD_Row2:IsShown(), "the toolbar covers the open menu")
assert(em.HUD.Show() and not em.HUD.IsShown(), "the bridge reopened the toolbar above the menu")
em.HUD.SetMenuVisible(false)
assert(em.HUD.IsShown() and env.MSUF_EM2_HUD_Row2:IsShown(), "closing the menu lost the toolbar")
em.HUD.SetMenuVisible(true)
em.HUD.Hide()
em.HUD.SetMenuVisible(false)
assert(not em.HUD.IsShown(), "closing a menu revived an ended edit session")
assert(em.HUD.Show())

-- The advanced dock is the base dock plus its extra button: no second width literal to keep in step.
local advancedBase = em.HUDKit.DOCK_HORIZONTAL_W
local hudSource = assert(io.open(root .. "/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_HUD.lua", "rb")):read("*a")
assert(not hudSource:find("1436", 1, true) and hudSource:find("DOCK_HORIZONTAL_W + 52", 1, true),
    "the advanced dock width is a literal again instead of the base width plus its button")
assert(em.HUDDock.horizontalWidth == advancedBase, "the base dock changed width")
env.MSUF_DB.general.hideAdvancedMenu = false
em.HUD.RefreshControls(true)
assert(em.HUDDock.horizontalWidth == advancedBase + 52, "the advanced dock is not the base width plus its button")
env.MSUF_DB.general.hideAdvancedMenu = true
em.HUD.RefreshControls(true)
assert(em.HUDDock.horizontalWidth == advancedBase, "the base dock did not come back")
local popups = em.Popups
local isAnyOpen = popups.IsAnyOpen
popups.IsAnyOpen = function() return true end
em.HUD.RefreshControls(true)
popups.IsAnyOpen = isAnyOpen
assert(not HintShown(hintText), "the hint stayed on screen over an open popup")

-- The vertical inspector needs room for hints even when all actions are present.
local dockState = em.HUDDock.EnsureDockState()
local shortHint = em.HUDKit.HelpText("EM_HINT_SELECTED")
assert(#shortHint <= 64, "the vertical dock hint outgrew its short form")
for _, side in ipairs({ "LEFT", "RIGHT" }) do
    dockState.dock = side
    assert(em.HUD.Show())
    skew = skew + 10
    em.HUD.RefreshControls(true)
    local hint = HintShown(shortHint)
    assert(em.HUDDock.inspectorCompact and hint and not HintShown(hintText), side .. " dock lost its short hint")
    assert(hint:GetWidth() >= 280 and hint:GetWidth() <= env.MSUF_EM2_HUD_Row2:GetWidth(), "hint has no room")
    em.Focus.SetSelection("player", nil, nil, { menu = false })
    em.HUD.SetStatus("Requires a UI reload.", "info", 4)
    assert(em.HUDDock.inspectorSize:IsShown() and HintShown("Requires a UI reload."), side .. " dock lost status beside Size")
    em.Focus.SetSelection("castbar_player", nil, nil, { menu = false })
end
dockState.dock = "TOP"
assert(em.HUD.Show())
skew = skew + 10
em.HUD.RefreshControls(true)
assert(not em.HUDDock.inspectorCompact and HintShown(hintText), "the horizontal dock lost its full hint")

-- A click followed at once by a real drag still drags: the press is skipped, OnDragStart starts it.
skew, begins, opened = skew + 5, 0, 0
Fire("OnMouseDown", "LeftButton") Fire("OnMouseUp", "LeftButton") Fire("OnClick", "LeftButton")
skew = skew + 0.1
Fire("OnMouseDown", "LeftButton") Fire("OnDragStart", "LeftButton") Fire("OnDragStop", "LeftButton") Fire("OnMouseUp", "LeftButton")
assert(begins == 2 and opened == 0, "a quick click then drag lost its drag: " .. begins)

-- The right-click keeps its own route, also as the second click of a pair.
opened = 0
Fire("OnClick", "RightButton")
assert(opened == 1, "right-click lost its route")
Fire("OnDoubleClick", "RightButton")
assert(opened == 2, "a right double-click swallowed its click")

-- The live health text holds a secret on WoW 12 and WoW Forever (UnitHealth: SecretReturns) and has no width of its
-- own, so the client answers secrets for all its edges (GetLeft and the others: SecretWhenAnchoringSecret). Nobody can
-- tell whether the cursor is on it: both clicks open the bar it lies on, and no secret edge is compared or tested.
if flavor == "Mainline" or flavor == "Forever" then
    local Secrets = assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
    local castMover, isSecret = mover, env.issecretvalue
    env.issecretvalue = function(value) return Secrets.IsSecret(value) or isSecret(value) end
    unit.hpTextRight = Rect(Secrets.New("number"), Secrets.New("number"), Secrets.New("number"), Secrets.New("number"))
    mover = assert(em.Movers.Get("player"))
    Fire("OnMouseDown", "LeftButton") Fire("OnMouseUp", "LeftButton")
    local editMode = root .. "/MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_"
    for _, click in ipairs({ { "OnClick", "RightButton", "right-click" }, { "OnDoubleClick", "LeftButton", "double-click" } }) do
        local handler = assert(mover:GetScript(click[1]))
        opened = 0
        M.cache.uf_editor.editorUI.inspectedKey = nil
        local stop = Secrets.Watch({ editMode .. "Geometry.lua", editMode .. "Movers.lua" }, { strict = true })
        local ok, message = pcall(handler, mover, click[2])
        local misused = stop()
        assert(ok, "a " .. click[3] .. " on a frame with live health text raised: " .. tostring(message))
        assert(#misused == 0, "a " .. click[3] .. " tested a secret edge of the live health text: " .. tostring(misused[1]))
        Settle()
        local part = M.cache.uf_editor.editorUI.inspectedKey
        assert(opened == 1 and part == "Health", "a " .. click[3] .. " on the live health text opened " .. opened .. " editor(s): " .. tostring(part))
    end
    mover, env.issecretvalue = castMover, isSecret
end

-- Combat: the same silent refusal as the right-click; nothing opens.
mw.world.widgets:SetCombat(true)
opened = 0
Fire("OnClick", "RightButton")
local rightClickOpened = opened
DoubleClick()
assert(rightClickOpened == 0 and opened == 0, "combat let the editor open")
mw.world.widgets:SetCombat(false)
print(string.format("editmode_mover_double_click_smoke %s: double-click opens the part, 1 drag, combat refused", flavor))
