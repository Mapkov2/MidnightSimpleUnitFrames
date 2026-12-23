-- The quick editor opens beside its selection without moving the user's saved window.
local root, flavor = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
local env, core = world.env, world.core
for _, method in ipairs({ "EnableKeyboard", "SetPropagateKeyboardInput", "SetNumeric", "SetTextInsets",
    "SetMaxLetters", "SetCursorPosition", "HighlightText", "SetAutoFocus", "ClearFocus" }) do
    world.widgets.Methods[method] = function() end
end
world.widgets.Methods.HasFocus = function() return false end
env.UnitExists = function() return true end
env.UnitIsConnected = function() return true end
env.UnitHealth, env.UnitHealthMax = function() return 800 end, function() return 1000 end
env.UnitPower, env.UnitPowerMax = function() return 50 end, function() return 100 end
env.MAX_BOSS_FRAMES, env.TotemFrame = 5, false
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and failure.message)
for _, unit in ipairs(core.UF.unitOrder) do env[core.UF.FrameName(unit)] = false end
core.PublicGlobals.MSUF_InitProfiles()
local db, ui, em = env.MSUF_DB, env.UIParent, core.EditModeController
db.general.anchorToCooldown, db.general.anchorName = false, "UIParent"
db.player.powerBarDetached = false
core.UF.Factory.SpawnAll()
ui.width, ui.height, ui.left, ui.bottom = 2560, 1440, 0, 0
assert(em.State.Enter("player"))
world.widgets:RunTimers()
local function Find(name)
    for _, frame in ipairs(world.widgets.frames) do
        if frame:GetName() == name then return frame end
    end
    error(name .. " not created")
end
local function Area(target, left, bottom, width, height, scale)
    target:SetScale(scale)
    target.left, target.bottom = left / scale, bottom / scale
    target:SetSize(width / scale, height / scale)
    target:Show()
end
-- The widget fixture records anchors but does not calculate screen rectangles
-- or run visibility scripts. Model just those two client operations.
local function Shown(popup, target, mayOverlap)
    assert(popup:IsShown())
    popup.GetEffectiveScale = function(self) return self:GetScale() * ui:GetEffectiveScale() end
    popup:GetScript("OnShow")(popup)
    local immediate = popup:GetPoint(1)
    assert(immediate == "TOPLEFT", "first paint still covers the target")
    world.widgets:RunTimers()
    local point, parent, relative, x, y = popup:GetPoint(1)
    assert(point == "TOPLEFT" and parent == ui and relative == "BOTTOMLEFT", "popup follows its target")
    popup.left, popup.bottom = x, y - popup:GetHeight()
    local l, r, t, b = core.Geometry.PopupRect(popup)
    local tl, tr, tt, tb = core.Geometry.VisibleRect(target)
    assert(l >= -.01 and r <= ui.width + .01 and b >= -.01 and t <= ui.height + .01, "popup escaped the screen")
    assert(mayOverlap or l >= tr or r <= tl or b >= tt or t <= tb, "popup covers the selected frame")
    return x, y
end
local function Close(popup)
    em.Popups.CloseAll()
    assert(not popup:IsShown())
    popup:GetScript("OnHide")(popup)
    world.widgets:RunTimers()
end

-- Original 2560x1440 capture in UIParent's bottom-left space.
local popupName = "MSUF_EM2_UnitPopup"
local wanted = { left = 145 / 1.2, top = (1440 - 413) / 1.2 }
local store = { [popupName] = wanted }
db.general.editModePopupPos, db.general.editModePopupScale = store, 1.2
local scalePosition = { left = 1200, top = 900 }
store[popupName], db.general.editModePopupScale = scalePosition, 1
em.SetPopupScale(0.75)
assert(scalePosition.left == 1600 and scalePosition.top == 1200, "popup scale did not preserve the saved UIParent position")
em.SetPopupScale(1)
assert(scalePosition.left == 1200 and scalePosition.top == 900, "popup scale reset did not restore the saved UIParent position")
store[popupName], db.general.editModePopupScale = wanted, 1.2
local player = assert(core.UF.GetFrame("player"))
assert(em.UnitPopup.Open("player", player))
local popup = Find(popupName)
Area(player, 623, 532, 332, 48, 1)
local x, y = Shown(popup, player)
assert(math.abs(x - wanted.left) < .01 and math.abs(y * 1.2 - (580 + 12 + popup:GetHeight() * 1.2)) < .01,
    "did not use the closest clear side")
Close(popup)
assert(store[popupName] == wanted, "closing persisted a temporary dodge")
assert(em.UnitPopup.Open("player", player))
Area(player, 1940, 320, 320, 55, 1.25)
x, y = Shown(popup, player)
assert(math.abs(x - wanted.left) < .01 and math.abs(y - wanted.top) < .01, "lost the saved location")
Close(popup)
assert(store[popupName] == wanted, "opening a popup rewrote the profile")

-- With no preference the popup can move to another side when the target
-- touches an edge. A deliberate drag must still set a new preference.
store[popupName] = nil
ui.width, ui.height = 1100, 760
ui:SetScale(.8)
db.general.editModePopupScale = .85
assert(em.UnitPopup.Open("player", player))
Area(player, 0, 410, 380, 90, 1.4)
popup.left, popup.bottom = 25, 390
Shown(popup, player)
Close(popup)
assert(not store[popupName], "automatic placement must not create a preference")
assert(em.UnitPopup.Open("player", player))
Shown(popup, player)
popup.left, popup.bottom = 625, 165
popup:GetScript("OnDragStop")(popup)
Close(popup)
assert(store[popupName].left == 625 and store[popupName].top == 165 + popup:GetHeight(), "drag was not saved")

for _, mode in ipairs({ "party", "raid" }) do
    local name = "MSUF_EM2_GFPopup_" .. mode
    core.PublicGlobals.MSUF_EM2_ShowGFPopup(mode)
    local groupPopup = Find(name)
    local container = Find("MSUF_GF_Container_" .. mode)
    Area(container, 420, 120, 675, 330, 1.12)
    local saved = { left = 620, top = 603 }
    store[name] = saved
    Shown(groupPopup, container)
    Close(groupPopup)
    assert(store[name] == saved, "group popup persisted its fallback")
end
-- A grid can be so large that no free side exists. A corner gives
-- minimum overlap, and must not corrupt the original preference.
local raid = Find("MSUF_GF_Container_raid")
local raidName = "MSUF_EM2_GFPopup_raid"
local saved = { left = 400, top = 560 }
store[raidName] = saved
core.PublicGlobals.MSUF_EM2_ShowGFPopup("raid")
local raidPopup = Find(raidName)
Area(raid, 290, 40, 710, 530, 1)
x, y = Shown(raidPopup, raid, true)
assert(math.abs(x) < .01 and math.abs(y * .85 - ui.height) < .01, "did not minimize unavoidable overlap")
Close(raidPopup)
assert(store[raidName] == saved)

-- The toolbar lies above the popups: one that opens under it loses its clicks there.
local hud, row2 = Find("MSUF_EM2_HUD"), Find("MSUF_EM2_HUD_Row2")
Area(hud, 10, 690, 1080, 60, 1)
Area(row2, 200, 650, 600, 36, 1)
env.MSUF_EM2_HUD, env.MSUF_EM2_HUD_Row2 = hud, row2 -- the fixture does not name frames globally
local before, kept = store[popupName], { left = 20, top = 800 }
store[popupName] = kept
assert(em.UnitPopup.Open("player", player))
Area(player, 300, 100, 200, 50, 1)
Shown(popup, player)
local _, _, popupTop = core.Geometry.PopupRect(popup)
assert(popupTop <= 650, "the popup opened under the toolbar")
Close(popup)
assert(store[popupName] == kept, "keeping clear of the toolbar rewrote the saved place")
store[popupName], env.MSUF_EM2_HUD, env.MSUF_EM2_HUD_Row2 = before, nil, nil

-- Docked to a side the toolbar is one column of buttons as tall as the screen allows. At UI scale 1 (768 units) and
-- 1.15 (668) every button still has its own place on the screen; Done and Discard are not covered by a tool.
do
    local AT = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = 0, BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }
    -- Lower edge, upper edge and scale in UIParent units, from the anchors, sizes and scales the toolbar really set.
    local function Span(frame)
        if frame == ui then return 0, ui.height, 1 end
        local point, relative, relativePoint, _, y = frame:GetPoint(1)
        local low, high = Span(relative or frame:GetParent())
        local _, _, scale = Span(frame:GetParent())
        scale = scale * frame:GetScale()
        local height = frame:GetHeight() * scale
        local bottom = low + (high - low) * (AT[relativePoint] or .5) + y * scale - height * (AT[point] or .5)
        return bottom, bottom + height, scale
    end
    local function Buttons(frame, found)
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() and child ~= row2 then -- the selection row lies beside the column
                if child:GetScript("OnClick") or child:GetScript("OnMouseUp") then
                    local bottom, top = Span(child)
                    found[#found + 1] = { bottom = bottom, top = top, text = child._label and child._label:GetText() or "?" }
                end
                Buttons(child, found)
            end
        end
        return found
    end
    local function CheckColumn(label)
        local column = Buttons(hud, {})
        assert(#column >= 14, label .. ": only " .. #column .. " toolbar buttons found")
        table.sort(column, function(a, b) return a.top > b.top end)
        for i, button in ipairs(column) do
            local below = column[i + 1]
            assert(button.top <= ui.height and button.bottom >= 0, ("%s: the button %s is off the screen (%.0f to %.0f)")
                :format(label, button.text, button.bottom, button.top))
            assert(not below or below.top <= button.bottom + .01, below and ("%s: the button %s lies %.0f px over %s")
                :format(label, below.text, below.top - button.bottom, button.text))
        end
    end
    local width, height = ui.width, ui.height
    local docks = em.HUDDock.EnsurePositionPopup()._dockButtons
    for _, side in ipairs({ "LEFT", "RIGHT" }) do
        for _, size in ipairs({ 1080, 768, 668 }) do
            ui.width, ui.height = size * 16 / 9, size
            docks.TOP:GetScript("OnClick")(docks.TOP, "LeftButton")
            docks[side]:GetScript("OnClick")(docks[side], "LeftButton")
            world.widgets:RunTimers()
            CheckColumn(("%d units high, toolbar %s"):format(size, side))
        end
    end
    ui.height = 1080
    world:FireEvent("UI_SCALE_CHANGED")
    world.widgets:RunTimers()
    local _, _, scale = Span(em.HUDDock.positionBtn)
    assert(scale == 1, "the side toolbar stays small although the screen has room for it")
    ui.height = 668
    world:FireEvent("UI_SCALE_CHANGED")
    world.widgets:RunTimers()
    CheckColumn("UI scale raised while the toolbar is docked at the side")
    ui.width, ui.height = 1920, 1080
    docks.TOP:GetScript("OnClick")(docks.TOP, "LeftButton")
    world.widgets:RunTimers()
    assert(em.HUDDock.historyContainer:GetScale() == 1, "Undo and Redo stay small after the toolbar went back to the top")
    ui.width, ui.height = width, height
    docks.TOP:GetScript("OnClick")(docks.TOP, "LeftButton")
    world.widgets:RunTimers()
end

-- This fixture enters without PLAYER_LOGIN. Supply the registry's
-- non-mutating lookup for the anonymous Priority frame editor.
local strip = env.CreateFrame("Frame", nil, ui)
Area(strip, 0, 0, 420, 120, 1)
em.Registry.Register({ key = "gf_priority", peekFrame = function() return strip end })
db.gf_priority = db.gf_priority or {}
db.gf_priority.anchorMode = "PARTY"
assert(em.PositionPopup.Open("gf_priority"))
local priority
for _, frame in ipairs(world.widgets.frames) do
    if frame._msufPositionKey == "gf_priority" then priority = frame break end
end
assert(priority and priority:GetHeight() == 284) -- 244 plus the "Only show this" row
priority.left, priority.bottom = 20, 45
Shown(priority, strip)
Close(priority)

-- Castbar, aura and resource popups leave their element visible too.
local small = env.CreateFrame("Frame", nil, ui)
for name, open in pairs({
    MSUF_EM2_CastPopup = function() return em.CastPopup.Open("player", small) end,
    MSUF_EM2_AuraPopup = function() return em.AuraPopup.Open("player", small) end,
    MSUF_EM2_ResourcePopup = function()
        em.Registry.Get("power_player").getFrame = function() return small end
        return em.ResourcePopup.Open("power_player")
    end,
}) do
    local place = { left = 300, top = 560 }
    store[name] = place
    Area(small, 420, 300, 200, 20, 1)
    assert(open(), name .. " did not open")
    local editor = Find(name)
    Shown(editor, small)
    Close(editor)
    assert(store[name] == place, name .. " persisted its fallback")
end

-- No owner rect on the first frame: use the existing one-shot callback.
assert(em.UnitPopup.Open("player", player))
player.left, player.bottom = nil, nil
popup:GetScript("OnShow")(popup)
Area(player, 640, 275, 300, 75, 1)
world.widgets:RunTimers()
local _, _, _, px, py = popup:GetPoint()
assert(px ~= store[popupName].left or py ~= store[popupName].top, "missed late layout")
Close(popup)

-- The toolbar stays where its handle was let go. It docks at an edge only when it was moved there, also on a screen
-- that is barely larger than the bar: both ends of the bar are then close to the edges all the time.
do
    local dock, FRACTION = em.HUDDock, { TOP = { .5, 1 }, BOTTOM = { .5, 0 }, LEFT = { 0, .5 }, RIGHT = { 1, .5 }, CENTER = { .5, .5 } }
    local function Place(axis, size, screen)
        local point, _, _, x, y = hud:GetPoint(1)
        return FRACTION[point][axis] * (screen - size) + (axis == 1 and x or y)
    end
    hud:SetScale(1)
    hud.GetLeft = function(self) return Place(1, self.width, ui.width) end
    hud.GetBottom = function(self) return Place(2, self.height, ui.height) end
    hud.GetRight = function(self) return self:GetLeft() + self.width end
    hud.GetTop = function(self) return self:GetBottom() + self.height end
    hud.GetCenter = function(self) return self:GetLeft() + self.width / 2, self:GetBottom() + self.height / 2 end
    local pointerX, pointerY, pressed
    env.GetCursorPosition = function() return pointerX * ui:GetScale(), pointerY * ui:GetScale() end
    env.IsMouseButtonDown = function() return pressed end
    dock.EnsurePositionPopup()
    -- toX and toY: how far the pointer goes, or the screen edge it goes to.
    local function Drop(width, height, from, toX, toY)
        ui.width, ui.height = width, height
        local button = dock.positionPopup._dockButtons[from]
        button:GetScript("OnClick")(button, "LeftButton")
        world.widgets:RunTimers()
        local left, top = hud:GetLeft(), hud:GetTop()
        if from == "TOP" then pointerX, pointerY = left + 22, top - 34 else pointerX, pointerY = left + 41, top - 16 end
        pressed = true
        dock.grip:GetScript("OnDragStart")(dock.grip, "LeftButton")
        pointerX = toX == "LEFT" and 0 or toX == "RIGHT" and width - 1 or pointerX + toX
        pointerY = toY == "TOP" and height - 1 or toY == "BOTTOM" and 0 or pointerY + toY
        Find("MSUF_EM2_TickerFrame"):GetScript("OnUpdate")(nil, .016)
        pressed = false
        local heldX, heldY = hud:GetCenter()
        dock.grip:GetScript("OnDragStop")(dock.grip, "LeftButton")
        world.widgets:RunTimers()
        local x, y = hud:GetCenter()
        return dock.EnsureDockState().dock, math.abs(x - heldX) < .01 and math.abs(y - heldY) < .01
    end
    -- 1365x768 is a 16:9 screen at UI scale 1. A hand does not move the mouse in a perfectly straight line.
    for _, case in ipairs({
        { 1365, 768, "TOP", 0, -350, "FREE" }, { 1365, 768, "TOP", 40, -350, "FREE" }, { 1365, 768, "TOP", -12, -350, "FREE" },
        { 1365, 768, "TOP", 0, -670, "BOTTOM" }, { 1365, 768, "TOP", 3, 2, "TOP" },
        { 1365, 768, "TOP", "LEFT", -350, "LEFT" }, { 1365, 768, "TOP", "RIGHT", -350, "RIGHT" },
        { 1365, 768, "LEFT", 600, -10, "FREE" }, { 1365, 768, "LEFT", 600, "TOP", "TOP" }, { 1365, 768, "LEFT", 600, "BOTTOM", "BOTTOM" },
        { 1920, 1080, "TOP", 0, -350, "FREE" }, { 1920, 1080, "TOP", 0, -980, "BOTTOM" },
        { 1920, 1080, "TOP", -250, -350, "LEFT" }, { 1920, 1080, "TOP", 250, -350, "RIGHT" },
    }) do
        local width, height, from, toX, toY, expected = unpack(case)
        local docked, stayed = Drop(width, height, from, toX, toY)
        local where = ("UI %dx%d, toolbar taken from %s and moved by %s, %s"):format(width, height, from, toX, toY)
        assert(docked == expected, ("%s: it ended at %s instead of %s"):format(where, docked, expected))
        -- A side bar turns level when it is let go inside the screen, so its place has to change.
        assert(docked ~= "FREE" or from == "LEFT" or stayed, where .. ": it left the place it was dropped at")
    end
end
print("editmode_popup_placement_smoke " .. flavor .. ": pass")
