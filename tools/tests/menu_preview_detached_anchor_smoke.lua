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

-- 2. A frame-relative detached bar still follows the frame.
player.detachedPowerBarAnchorToClassPower = false
Settle()
CheckDetachedPower("frame-relative", owner)
owner.left = owner.left + 250
Settle()
CheckDetachedPower("frame-relative, frame moved 250 right", owner)

-- 3. The detached castbar is UIParent-relative: a frame move shifts it against the body by the live distance.
local castX, castY = LiveCenter(castbar)
CheckPlace("detached castbar", mock.cast, castX, castY)
owner.left = owner.left - 300
Settle()
CheckPlace("detached castbar, frame moved 300 left", mock.cast, castX, castY)
RootRepaints()
CheckPlace("detached castbar after the scene roots repaint", mock.cast, castX, castY)

print("menu_preview_detached_anchor_smoke: " .. flavor .. " " .. checks .. " checks passed")
