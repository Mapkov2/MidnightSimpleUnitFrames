-- menu_preview_detached_anchor_smoke.lua <root> <flavor>
-- A unit preview element mirrors where the live element really is, relative to the live unit frame. An element whose
-- live anchor chain leaves the unit frame (detached power via class power to the Cooldown Manager, a detached castbar)
-- does not follow the frame when the frame moves; a frame-relative one does. The preview never anchors to a live frame,
-- and the scene roots' own deferred repaints (CONFIG_APPLIED, regen) keep the mirrored place.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local world = World.New(root, flavor)
world.env.MAX_BOSS_FRAMES = 5
world:Boot()
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))
world:FireEvent("ADDON_LOADED", "MidnightSimpleUnitFrames")
world:FireEvent("PLAYER_LOGIN") -- its scale pass precedes the first saved free position
world.widgets:RunTimers()
local env, MSUF, methods = world.env, world.core, world.widgets.Methods
for _, key in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness", "SetAutoFocus", "SetMaxLetters",
    "EnableKeyboard", "SetNumeric", "SetTextInsets", "ClearFocus", "SetCursorPosition", "HighlightText",
    "SetPropagateKeyboardInput", "SetPropagateMouseWheel", "SetValueStep", "SetObeyStepOnDrag" }) do
    methods[key] = methods[key] or function() end
end
methods.GetFont = methods.GetFont or function() return "Fonts\\FRIZQT__.TTF", 12, "OUTLINE" end
if not MSUF.Client.HostsCooldownManager then
    print("menu_preview_detached_anchor_smoke: " .. flavor .. " skipped (no Cooldown Manager)")
    return
end
local checks = 0
local function Check(condition, message)
    assert(condition, message)
    checks = checks + 1
end

local UF, Preview = MSUF.UF, MSUF.UFPreview
local parent = env.CreateFrame("Frame", nil, env.UIParent)
parent:SetSize(900, 400)
local panel = env.CreateFrame("Frame", nil, env.UIParent)
panel._msufGetCurrentKey = function() return "player" end
local box = Preview._BuildPreview(parent, panel, 900, 400)
box:Show()
box.canvas:SetSize(400, 200)
local mock = box.mock

-- The live world. The fixture has no layout engine: left/bottom are the screen rects every live reader sees. The class
-- power container sits 14 above the Essential viewer (the live Retail rule) and the power bar hangs 4 below it.
local owner = env.CreateFrame("Button", "MSUF_player", env.UIParent)
owner:SetSize(275, 40)
owner.MSUFUnitKey, owner.unit = "player", "player"
owner.left, owner.bottom = 500, 300
UF.AttachFrame(owner, { scope = "unit" })
UF.frames.player = owner
local viewer = env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
viewer:SetSize(300, 40)
viewer:Show()
viewer.left, viewer.bottom = 600, 500
env.EssentialCooldownViewer = viewer
local container = env.CreateFrame("Frame", "MSUF_ClassPowerContainer", env.UIParent)
container:SetSize(300, 8)
container:Show()
container.left, container.bottom = 600, 554
env.MSUF_ClassPowerContainer = container
local castbar = env.CreateFrame("StatusBar", nil, env.UIParent)
castbar:SetSize(220, 18)
castbar.left, castbar.bottom = 40, 700
MSUF.Castbars.Frames.Register("player", nil, castbar)

local db = UF.Config.GetDB()
local player, bars, general = db.player, db.bars, db.general
player.showPowerBar, player.powerBarDetached = true, true
player.detachedPowerBarHeight, player.detachedPowerBarOffsetX, player.detachedPowerBarOffsetY = 6, 0, -4
bars.showClassPower, bars.classPowerAnchorToCooldown = true, true
general.castbarPlayerDetached = true

local POINT_X = { LEFT = -1, TOPLEFT = -1, BOTTOMLEFT = -1, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local POINT_Y = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = -1, BOTTOMLEFT = -1, BOTTOMRIGHT = -1 }
local function InPreview(region)
    while region do
        if region == mock then return true end
        region = region:GetParent()
    end
    return false
end
-- Centre in screen units with the mock's centre at 0,0, from each region's first point; nil and the live frame when
-- the chain leaves the preview.
local function Center(region)
    if region == mock then return 0, 0 end
    local point, relative, relativePoint, x, y = region:GetPoint(1)
    assert(point, "unanchored preview region")
    relative = relative or region:GetParent()
    if not InPreview(relative) then return nil, relative end
    local rx, ry = Center(relative)
    if not rx then return nil, ry end
    local rs, s = relative:GetEffectiveScale(), region:GetEffectiveScale()
    local ax = rx + (POINT_X[relativePoint] or 0) * relative:GetWidth() * rs / 2 + (x or 0) * s
    local ay = ry + (POINT_Y[relativePoint] or 0) * relative:GetHeight() * rs / 2 + (y or 0) * s
    return ax - (POINT_X[point] or 0) * region:GetWidth() * s / 2, ay - (POINT_Y[point] or 0) * region:GetHeight() * s / 2
end
local function LiveCenter(frame)
    return frame.left + frame.width / 2, frame.bottom + frame.height / 2
end
-- Where the preview must draw a live element: its live offset from the live unit frame, at the preview body's scale.
local function Expected(liveX, liveY, body)
    local ox, oy = LiveCenter(owner)
    local s = body:GetEffectiveScale()
    return (liveX - ox) * s, (liveY - oy) * s
end
local function Near(a, b) return math.abs(a - b) <= 1 end
local function Settle()
    MSUF.UF.Config.Refresh()
    Preview.Refresh(box, "MSUF2_DETACHED_ANCHOR_SMOKE")
end
-- The scene roots repaint on CONFIG_APPLIED and regen one frame after the preview's own refresh may already have run.
local function RootRepaints()
    box._unitSceneRoot.host:Refresh("config")
    if box._cpSceneRoot then box._cpSceneRoot.host:Refresh("config") end
    if box._castSceneRoot then box._castSceneRoot.host:Refresh("config") end
end
local function CheckPlace(label, region, liveX, liveY)
    local body = box._unitScene:Frame()
    local x, y = Center(region)
    Check(x ~= nil, x == nil and (label .. ": anchored to the live frame " .. tostring(y:GetName() or y)) or label)
    local bx, by = Center(body)
    local ex, ey = Expected(liveX, liveY, body)
    Check(Near(x - bx, ex) and Near(y - by, ey), string.format("%s: preview offset %.1f/%.1f, live offset %.1f/%.1f",
        label, x - bx, y - by, ex, ey))
end
-- The live detached bar, by the live rule of the scenario: TOP to the anchor's BOTTOM, 0/-4.
local function LiveBarCenter(anchor)
    local ax, _ = LiveCenter(anchor)
    return ax, anchor.bottom - 4 - player.detachedPowerBarHeight / 2
end
local function CheckDetachedPower(label, anchor)
    local bar = box._unitScene:Frame().targetPowerBar
    Check(bar and bar:IsShown(), label .. ": the detached power bar is shown")
    local x, y = LiveBarCenter(anchor)
    CheckPlace(label, bar, x, y)
    RootRepaints()
    CheckPlace(label .. " after the scene roots repaint", bar, x, y)
end

-- 1. Detached power anchored via class power to the Cooldown Manager: the frame moves, the bar stays with the viewer.
player.detachedPowerBarAnchorToClassPower = true
Settle()
CheckDetachedPower("class power chain", container)
owner.left = owner.left - 400
Settle()
CheckDetachedPower("class power chain, frame moved 400 left", container)
box._manualZoom = 0.6
Settle()
CheckDetachedPower("class power chain at zoom 0.6", container)
box._manualZoom = nil

-- 2. First free layout preserves the old placement. Only the live bar can seed it.
player.detachedPowerBarAnchorToClassPower = false
Settle()
Check(player.detachedPowerBarOriginX == nil, "preview wrote the free power position")
UF.Elements.Power.Apply(owner, UF.Config.GetSpec("player"))
local freeX, freeY = LiveBarCenter(owner)
local function CheckFree(label)
    Settle()
    local bar = box._unitScene:Frame().targetPowerBar
    CheckPlace(label, bar, freeX, freeY)
    RootRepaints()
    CheckPlace(label .. " after repaint", bar, freeX, freeY)
end
CheckFree("free power")
owner.left = owner.left + 250
UF.Elements.Power.Apply(owner, UF.Config.GetSpec("player"))
CheckFree("free power, frame moved 250 right")

-- 3. The detached castbar is UIParent-relative: a frame move shifts it against the body by the live distance.
local castX, castY = LiveCenter(castbar)
CheckPlace("detached castbar", mock.cast, castX, castY)
owner.left = owner.left - 300
Settle()
CheckPlace("detached castbar, frame moved 300 left", mock.cast, castX, castY)
RootRepaints()
CheckPlace("detached castbar after the scene roots repaint", mock.cast, castX, castY)

-- A selection on an attached bar must remain visible after moving its
-- anchor to Essential Cooldowns. A deliberate camera position still wins.
box.canvas:SetSize(730, 870)
container.left = 1050
env.IsControlKeyDown = function() return false end
env.IsShiftKeyDown, env.IsAltKeyDown = env.IsControlKeyDown, env.IsControlKeyDown
-- A standalone preview has no editor shell. Record the navigation request.
local requested
MSUF.MSUF2.SelectPage = function(page) requested = page return true end
local function CheckBarSelection(id, click, pan)
    bars.classPowerAnchorToCooldown = false
    player.detachedPowerBarAnchorToClassPower = true
    Settle()
    box._msuf2KeepFit = nil
    local handle = assert(box[id], id)
    -- ClientWorld has no active specialization and does not paint the
    -- resource container. Use the slot that the layout did position.
    if id == "handleClassPower" and not handle:IsShown() then
        Check(mock.classPower:IsShown(), "class resource slot missing")
        handle:SetSize(mock.classPower:GetWidth(), mock.classPower:GetHeight())
        handle:Show()
    end
    local prior = handle.GetCenter
    function handle:GetCenter()
        local x, y = box.canvas:GetCenter()
        local _, _, _, bx, by = mock:GetPoint(1)
        local ratio = box.canvas:GetEffectiveScale() / self:GetEffectiveScale()
        return (x + bx) * ratio, (y + by) * ratio
    end
    MSUF.MSUF2.EditorPreview.Focus(box, handle)
    handle.GetCenter = prior
    Check(box._msuf2PartZoom and box._manualZoom, id .. ": no close-up before changing anchors")
    local zoom = box._manualZoom
    Settle()
    Check(box._manualZoom == zoom, id .. ": unchanged bar lost its close-up")
    if click then
        if id == "handleClassPower" then handle:Show() end
        env.GetCursorPosition = function() return 410, 295 end
        requested = nil
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
        Check(requested == "classpower", id .. ": click did not open settings")
        Check(box._selectedHandle == handle, id .. ": click did not select the bar")
        Check(box._manualZoom == zoom, id .. ": click itself moved the camera")
    end
    if pan then
        local x = box._zoomPanX + 5
        Check(MSUF.UFPreviewZoomPan.SetPan(box, x, box._zoomPanY), "manual pan refused")
        bars.classPowerAnchorToCooldown = true
        Settle()
        Check(box._manualZoom == zoom and box._zoomPanX == x, id .. ": anchor change undid a manual pan")
        MSUF.MSUF2.EditorPreview.Fit(box, true)
        return
    end
    bars.classPowerAnchorToCooldown = true
    Settle()
    Check(not box._manualZoom and not box._msuf2PartZoom, id .. ": anchor change cropped the selected bar")
    CheckDetachedPower("refit " .. id, container)
    box._manualZoom = zoom
    Settle()
    Check(box._manualZoom == zoom, id .. ": manual zoom was lost")
    box._manualZoom = nil
end
for _, id in ipairs({ "handleClassPower", "handleDetachedPower" }) do
    CheckBarSelection(id, false)
    CheckBarSelection(id, true)
    CheckBarSelection(id, true, true)
end

-- 4. Shift multi-select of Class Resource + Detached Power Bar:
-- When Detached Power is anchored to Class Resource, dragging or nudging both
-- must move only Class Resource so Detached Power does not double-move and race away.
-- When unanchored, both must move by the exact same delta.
do
    owner._msufActivate = owner._msufActivate or function() end
    box._msuf2GroupHint = true
    box._manualZoom = 1
    bars.classPowerAnchorToCooldown = false
    local function SyncContainer()
        local cpW = container:GetWidth()
        local cpH = container:GetHeight()
        local ox = tonumber(bars.classPowerOffsetX) or 0
        local oy = tonumber(bars.classPowerOffsetY) or 0
        container.left = owner.left + ox
        container.bottom = owner.bottom + owner:GetHeight() - 2 - cpH + oy
    end
    local origApply = env.MSUF_ClassPower_Apply
    env.MSUF_ClassPower_Apply = function(...)
        SyncContainer()
        if origApply then return origApply(...) end
    end
    local origRefresh = env.MSUF_ClassPower_RefreshLayout
    env.MSUF_ClassPower_RefreshLayout = function(...)
        SyncContainer()
        if origRefresh then return origRefresh(...) end
    end
    local function PrepHandles()
        SyncContainer()
        Settle()
        if not box.handleClassPower:IsShown() then
            box.handleClassPower:SetSize(mock.classPower:GetWidth(), mock.classPower:GetHeight())
            box.handleClassPower:Show()
        end
        box.handleClassPower._msufPlaced = true
        box.handleDetachedPower._msufPlaced = true
    end
    local function SelectGroup(first, second)
        MSUF.UFPreviewSelection.SelectHandle(first, true)
        env.IsShiftKeyDown = function() return true end
        local ok = MSUF.MSUF2.PreviewHelpers.TogglePreviewGroup(box, second, function(h)
            MSUF.UFPreviewSelection.SelectHandle(h, true)
        end)
        env.IsShiftKeyDown = function() return false end
        Check(ok, "group: failed to Shift-select " .. tostring(first._key) .. " + " .. tostring(second._key))
        local members = MSUF.MSUF2.PreviewHelpers.PreviewGroup(box)
        Check(members and members[first] and members[second], "group: both handles must be in Shift group")
    end
    local function DragHandle(lead, dx, dy)
        local scale = box._mockEffectiveScale or box._mockScale or 1
        local uiScale = box.canvas:GetEffectiveScale()
        local prevAlt = env.IsAltKeyDown
        env.IsAltKeyDown = function() return true end
        env.GetCursorPosition = function() return 400, 300 end
        lead:GetScript("OnMouseDown")(lead, "LeftButton")
        env.GetCursorPosition = function() return 400 + dx * uiScale * scale, 300 + dy * uiScale * scale end
        env.IsMouseButtonDown = function() return true end
        MSUF.UFPreviewInput.DragUpdate(box.dragFrame, 0.016, false)
        env.IsMouseButtonDown = function() return false end
        lead:GetScript("OnMouseUp")(lead, "LeftButton")
        env.IsAltKeyDown = prevAlt
        SyncContainer()
        Settle()
    end

    -- Case A: anchored to Class Resource, test both lead orders + arrow nudge.
    for _, order in ipairs({
        { "classPower lead", box.handleClassPower, box.handleDetachedPower, box.handleClassPower },
        { "detachedPower lead", box.handleClassPower, box.handleDetachedPower, box.handleDetachedPower },
    }) do
        local label, a, b, lead = order[1], order[2], order[3], order[4]
        player.detachedPowerBarAnchorToClassPower = true
        bars.classPowerOffsetX, bars.classPowerOffsetY = 10, 20
        player.detachedPowerBarOffsetX, player.detachedPowerBarOffsetY = 0, -4
        PrepHandles()
        local beforeCX, beforeCY = Center(box._unitScene:Frame().targetPowerBar)
        local beforeCPX, beforeCPY = Center(mock.classPower)
        SelectGroup(a, b)
        DragHandle(lead, 40, -15)
        Check(bars.classPowerOffsetX == 50 and bars.classPowerOffsetY == 5,
            label .. ": classPower offset expected 50,5 got " .. tostring(bars.classPowerOffsetX) .. "," .. tostring(bars.classPowerOffsetY))
        Check(player.detachedPowerBarOffsetX == 0 and player.detachedPowerBarOffsetY == -4,
            label .. ": anchored detachedPower must ride on classPower without changing its own offset, got "
                .. tostring(player.detachedPowerBarOffsetX) .. "," .. tostring(player.detachedPowerBarOffsetY))
        local afterCX, afterCY = Center(box._unitScene:Frame().targetPowerBar)
        local afterCPX, afterCPY = Center(mock.classPower)
        Check(Near((afterCX - beforeCX) - (afterCPX - beforeCPX), 0)
            and Near((afterCY - beforeCY) - (afterCPY - beforeCPY), 0),
            label .. ": detachedPower drifted relative to classPower")
        -- Arrow nudge with same group active must also not double-move detachedPower.
        PrepHandles()
        SelectGroup(a, b)
        box._msufLastNudgeSig = nil
        MSUF.UFPreviewSelection.NudgeSelected(box, 1, 0)
        Check(bars.classPowerOffsetX == 51 and player.detachedPowerBarOffsetX == 0,
            label .. ": nudge double-moved anchored detachedPower: cp=" .. tostring(bars.classPowerOffsetX)
                .. " dp=" .. tostring(player.detachedPowerBarOffsetX))
    end

    -- Case B: NOT anchored to Class Resource -> both must move by exact same delta.
    player.detachedPowerBarAnchorToClassPower = false
    bars.classPowerOffsetX, bars.classPowerOffsetY = 10, 20
    player.detachedPowerBarOffsetX, player.detachedPowerBarOffsetY = 5, -6
    PrepHandles()
    SelectGroup(box.handleClassPower, box.handleDetachedPower)
    DragHandle(box.handleDetachedPower, 30, -10)
    Check(bars.classPowerOffsetX == 40 and bars.classPowerOffsetY == 10,
        "unanchored: classPower offset expected 40,10 got " .. tostring(bars.classPowerOffsetX) .. "," .. tostring(bars.classPowerOffsetY))
    Check(player.detachedPowerBarOffsetX == 35 and player.detachedPowerBarOffsetY == -16,
        "unanchored: detachedPower offset expected 35,-16 got " .. tostring(player.detachedPowerBarOffsetX) .. "," .. tostring(player.detachedPowerBarOffsetY))

    -- Case C: Name + name-anchored status text (raceText, classText) must not move the status text twice.
    MSUF.MSUF2.PreviewHelpers.ClearPreviewGroup(box)
    for _, spec in ipairs({
        { key = "raceText", show = "showRaceIndicator", anchor = "raceIndicatorAnchor", ox = "raceIndicatorOffsetX", oy = "raceIndicatorOffsetY" },
        { key = "classText", show = "showClassTextIndicator", anchor = "classTextIndicatorAnchor", ox = "classTextIndicatorOffsetX", oy = "classTextIndicatorOffsetY" },
    }) do
        player[spec.show] = true
        for _, anchor in ipairs({ "NAMERIGHT", "NAMELEFT", "TOPLEFT" }) do
            local rides = anchor == "NAMERIGHT" or anchor == "NAMELEFT"
            player[spec.anchor] = anchor
            player.nameOffsetX, player.nameOffsetY = 6, -4
            player[spec.ox], player[spec.oy] = 0, 0
            box:RequestRefresh("TEST_STATUS_GROUP")
            Settle()
            local hName = assert(box.handleName, "missing handleName")
            local hStat = assert(box.statusHandles and box.statusHandles[spec.key], "missing status handle " .. spec.key)
            for _, lead in ipairs({ hName, hStat }) do
                MSUF.MSUF2.PreviewHelpers.ClearPreviewGroup(box)
                hName:SetSize(80, 16) hName:Show() hName:EnableMouse(true)
                hStat:SetSize(40, 14) hStat:Show() hStat:EnableMouse(true)
                if hName.SetEnabled then hName:SetEnabled(true) end
                if hStat.SetEnabled then hStat:SetEnabled(true) end
                hName._locked, hStat._locked = false, false
                hName._msufPlaced, hStat._msufPlaced = true, true
                player.nameOffsetX, player.nameOffsetY = 6, -4
                player[spec.ox], player[spec.oy] = 0, 0
                SelectGroup(hName, hStat)
                box._msufLastNudgeSig = nil
                MSUF.UFPreviewSelection.NudgeSelected(box, 1, 0)
                local wantStatX = rides and 0 or 1
                Check(player.nameOffsetX == 7 and player[spec.ox] == wantStatX,
                    spec.key .. "/" .. anchor .. " (" .. lead._key .. " lead) nudge: name=" .. tostring(player.nameOffsetX)
                        .. " stat=" .. tostring(player[spec.ox]) .. " want=" .. tostring(wantStatX))
                DragHandle(lead, 20, -10)
                local wantDragX = rides and 0 or 21
                Check(player.nameOffsetX == 27 and player[spec.ox] == wantDragX,
                    spec.key .. "/" .. anchor .. " (" .. lead._key .. " lead) drag: name=" .. tostring(player.nameOffsetX)
                        .. " stat=" .. tostring(player[spec.ox]) .. " want=" .. tostring(wantDragX))
            end
        end
        player[spec.show] = false
    end
    MSUF.MSUF2.PreviewHelpers.ClearPreviewGroup(box)
    env.MSUF_ClassPower_Apply = origApply
    env.MSUF_ClassPower_RefreshLayout = origRefresh
end

print("menu_preview_detached_anchor_smoke: " .. flavor .. " " .. checks .. " checks passed")
