local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local cursorX, cursorY = 0, 0
local w = World.Open(root, flavor, { page = "gameplay", beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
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
-- The client draws a texture's own color times its vertex color.
local Methods = w.world.widgets.Methods
for name, key in pairs({ SetColorTexture = "fill", SetVertexColor = "tint" }) do
    local native = Methods[name]
    Methods[name] = function(self, r, g, b, a)
        rawset(self, key, { r, g, b, a or 1 })
        return native(self, r, g, b, a)
    end
end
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
-- Optional movers can register long after the Gameplay page was built.
do
    local reg = core.EditModeController.Registry
    local key = "external:msufsuite.test:bar"
    local anchor = env.CreateFrame("Frame", nil, env.UIParent)
    anchor.GetRect = function() return 100, 200, 80, 40 end
    anchor.GetEffectiveScale = function() return .5 * env.UIParent:GetEffectiveScale() end
    local reads = 0
    local function Register()
        reg.Register({ key = key, label = "Test bar", group = "MSUF Suite", externalPublicElement = true,
            getAnchorFrame = function() reads = reads + 1 return anchor end,
            getFrame = function() error("anchor created an edit preview") end })
    end
    Register()
    local _, state = M.RuntimeControlCatalog.FindBySettingKey("gameplay.combatStateAnchor", "gameplay")
    assert(state, "Combat Enter/Leave anchor dropdown missing")
    local function Choices(control)
        local seen = {}
        local rows = control.values
        if type(rows) == "function" then rows = rows() end
        for _, row in ipairs(rows) do
            assert(not seen[row.value], "duplicate target " .. row.value)
            seen[row.value] = row
        end
        return seen
    end
    M.Refresh(M.cache.gameplay.ctx)
    local targets = Choices(dropdown)
    assert(targets.player and targets.target and targets.pet and targets.targettarget and targets[key], "missing frame anchors")
    assert(not targets["external:msuf_gameplay:combat_timer"], "self listed as anchor")
    assert(reads == 0, "building choices resolved live frames")
    gameplay.enableCombatStateText = true
    dropdown._msuf2CommandAction.set(key)
    state._msuf2CommandAction.set("external:msuf_gameplay:combat_timer")
    core.MSUF_ApplyGameplayVisuals()
    local notice = reg.Get("external:msuf_gameplay:combat_state").getFrame()
    local parent = select(2, timer:GetPoint())
    local _, origin, corner, px, py = parent:GetPoint()
    assert(origin == env.UIParent and corner == "BOTTOMLEFT" and px == 70 and py == 110, "scaled Suite anchor")
    assert(core.EditModeController.Snap.RidesOn(notice, anchor, 0), "group drag could double move a follower")
    local preview = env.CreateFrame("Frame", nil, env.UIParent)
    assert(core.EditModeController.Snap.RidesOnDrag(timer, { bar = preview, liveBar = anchor }),
        "grouped castbar preview would double-move its follower")
    local count = reads
    for i = 1, 50 do timer._msufGameplayNudgeFn(timer, 1, 0) end
    assert(reads == count and select(2, timer:GetPoint()) == parent, "nudges re-resolved the target")
    reg.Unregister(key)
    assert(not parent._msufFollows and gameplay.combatTimerAnchor == key, "unregister lost target or held a stale frame")
    Register()
    assert(parent._msufFollows == anchor, "returning target did not rebind")
    w.world:EnterCombat()
    count = reads
    reg.Unregister(key)
    Register()
    assert(reads == count and parent._msufFollows == anchor, "combat rebound the probe")
    reg.Unregister(key)
    w.world:LeaveCombat()
    assert(not parent._msufFollows, "regen ignored missing anchor")
    Register()
    assert(parent._msufFollows == anchor, "regen lost the configured key")
    -- Stable links do no target work at the end of combat. Multiple changes
    -- to one target coalesce without waking unrelated followers.
    count = reads
    w.world:EnterCombat()
    w.world:LeaveCombat()
    assert(reads == count, "unchanged combat exit resolved a stable anchor")
    local otherKey, otherReads = key .. "_other", 0
    local second = env.CreateFrame("Frame", nil, env.UIParent)
    second.GetRect = function() return 20, 40, 100, 40 end
    reg.Register({ key = otherKey, label = "Second", getAnchorFrame = function()
        otherReads = otherReads + 1
        return second
    end })
    local host = env.CreateFrame("Frame", nil, env.UIParent)
    local marker = reg.AnchorParent(host, otherKey, "CENTER")
    assert(marker._msufFollows == second, "second anchor missing")
    for _, corner in ipairs({ { "TOPLEFT", 20, 80 }, { "BOTTOMRIGHT", 120, 40 }, { "CENTER", 70, 60 } }) do
        assert(reg.AnchorParent(host, otherKey, corner[1]) == marker)
        local point, _, _, x, y = marker:GetPoint()
        assert(point == corner[1] and x == corner[2] and y == corner[3], "stale point coordinates")
    end
    local before = otherReads
    w.world:EnterCombat()
    for i = 1, 5 do reg.RefreshAnchor(otherKey) end
    assert(otherReads == before, "target refreshed during combat")
    w.world:LeaveCombat()
    assert(otherReads == before + 1 and reads == count, "regen did not isolate pending target")
    local probe
    for _, candidate in ipairs(w.world.widgets.frames) do
        if candidate.link and candidate.link.marker == marker then probe = candidate break end
    end
    local moved = assert(probe and probe:GetScript("OnSizeChanged"), "missing movement probe")
    local initialX = select(4, marker:GetPoint())
    local rect = second.GetRect
    w.world:EnterCombat()
    second.GetRect = function() return 180, 40, 100, 40 end
    moved(probe)
    assert(select(4, marker:GetPoint()) == initialX, "movement changed the marker during combat")
    w.world:LeaveCombat()
    assert(select(4, marker:GetPoint()) ~= initialX and reads == count, "deferred movement lost")
    second.GetRect = function() return nil end
    reg.RefreshAnchor(otherKey)
    assert(select(3, marker:GetPoint()) == "CENTER", "unmeasurable target did not fall back")
    second.GetRect = rect
    w.world:EnterCombat()
    w.world:LeaveCombat()
    assert(select(4, marker:GetPoint()) == initialX, "unmeasurable target never recovered")
    -- A movement notification can restore readable geometry before regen.
    second.GetRect = function() return nil end
    moved(probe)
    assert(select(3, marker:GetPoint()) == "CENTER")
    second.GetRect = rect
    moved(probe)
    assert(select(4, marker:GetPoint()) == initialX)
    before = otherReads
    w.world:EnterCombat()
    w.world:LeaveCombat()
    assert(otherReads == before, "recovered geometry left a stale retry")
    w.world:EnterCombat()
    reg.ReleaseAnchor(host)
    assert(reg.AnchorParent(host, key, "CENTER") == marker, "rebind lost its own marker")
    w.world:LeaveCombat()
    assert(marker._msufFollows == anchor, "pending release won over new attachment")
    count = reads
    reg.RefreshAnchor(otherKey)
    assert(reads == count and otherReads == before, "retarget left a stale subscription")
    reg.RefreshAnchor(key)
    assert(reads == count + 2, "shared target missed a follower")
    w.world:EnterCombat()
    reg.ReleaseAnchor(host)
    w.world:LeaveCombat()
    assert(not marker._msufFollows and reads == count + 2, "releasing one follower touched another")
    reg.Unregister(otherKey)
    -- Reversing a link during combat must not see the previous graph.
    local left, right = env.CreateFrame("Frame", nil, env.UIParent), env.CreateFrame("Frame", nil, env.UIParent)
    left.GetRect, right.GetRect = second.GetRect, second.GetRect
    local leftKey, rightKey = key .. "_left", key .. "_right"
    local function Target(frame) return function() return frame end end
    reg.Register({ key = leftKey, getAnchorFrame = Target(left) })
    reg.Register({ key = rightKey, getAnchorFrame = Target(right) })
    local leftMarker = reg.AnchorParent(left, rightKey, "CENTER")
    left:SetPoint("CENTER", leftMarker, "CENTER")
    for i = 1, 2 do
        assert(leftMarker._msufFollows == right)
        local rejected = reg.AnchorParent(right, leftKey, "CENTER")
        right:ClearAllPoints()
        right:SetPoint("CENTER", rejected, "CENTER")
        assert(not rejected._msufFollows, "reverse cycle accepted")
        w.world:FireEvent("UI_SCALE_CHANGED")
        assert(leftMarker._msufFollows == right and not rejected._msufFollows, "scale change reversed a stable link")
        w.world:EnterCombat()
        reg.ReleaseAnchor(left)
        local rightMarker = reg.AnchorParent(right, leftKey, "CENTER")
        right:ClearAllPoints()
        right:SetPoint("CENTER", rightMarker, "CENTER")
        w.world:LeaveCombat()
        assert(not leftMarker._msufFollows and rightMarker._msufFollows == left, "stale edge blocked reverse link")
        left, right, leftKey, rightKey, leftMarker = right, left, rightKey, leftKey, rightMarker
    end
    reg.ReleaseAnchor(left)
    reg.Unregister(leftKey)
    reg.Unregister(rightKey)
    -- Refreshing an owner can swap a live frame without moving the old one.
    local api, current = env.MSUF_EditModeAPI, anchor
    local function Current() return current end
    assert(api.RegisterElement("ColdTest", { id = "bar", label = "Bar",
        getFrame = Current, getAnchorFrame = Current,
        getPosition = function() return 0, 0 end, setPosition = function() return true end }))
    local owned = reg.AnchorParent(host, "external:coldtest:bar", "CENTER")
    assert(owned._msufFollows == anchor)
    w.world:EnterCombat()
    current = second
    assert(api.RefreshOwner("ColdTest") and owned._msufFollows == anchor, "owner rebound during combat")
    -- An old frame can move after lockdown ends, before our regen handler.
    w.world.widgets:AdvanceTime(1 / 60)
    w.world.widgets.inCombat = false
    assert(not core.Util.InCombat() and probe.link.marker == owned)
    moved(probe)
    w.world:FireEvent("PLAYER_REGEN_ENABLED")
    assert(owned._msufFollows == second, "old frame movement suppressed a pending owner refresh")
    reg.ReleaseAnchor(host)
    assert(api.UnregisterOwner("ColdTest"))
    local probeHost = env.CreateFrame("Frame", nil, env.UIParent)
    local fallback = reg.AnchorParent(probeHost, key, "CENTER")
    reg.ReleaseAnchor(probeHost)
    local other = env.CreateFrame("Frame", nil, env.UIParent)
    assert(reg.AnchorParent(other, key, "CENTER") ~= fallback, "released anchor redirected an unrelated host")
    reg.ReleaseAnchor(other)
    assert(reg.AnchorParent(probeHost, key, "CENTER") == fallback, "new frames allocated on re-enable")
    reg.ReleaseAnchor(probeHost)
    gameplay.combatTimerAnchor = "external:msuf_gameplay:combat_state"
    core.MSUF_ApplyGameplayVisuals()
    assert(not core.EditModeController.Snap.RidesOn(timer, timer, 0), "indirect anchor loop")
    gameplay.combatTimerAnchor, gameplay.combatStateAnchor = "none", "none"
    gameplay.enableCombatStateText = false
    core.MSUF_ApplyGameplayVisuals()
    assert(select(2, timer:GetPoint()) == env.UIParent and not parent._msufFollows, "screen reset kept follower")
    count = reads
    reg.Unregister(key)
    Register()
    assert(reads == count, "disabled target subscription")
    reg.Unregister(key)
end
local link = assert(M.RuntimeControlCatalog.Get(M.ControlMeta("gameplay", "advanced", "timer.open_colors").controlId),
    "The Combat Timer has no Colors link")
link.widget:Click()
w:RunTimers()
assert(M.activeKey == "opt_colors" and M.colorsPainterCategory == "unit"
    and M.cache.opt_colors.sections.colors_gameplay._msuf2CollapsibleEntry.open == true,
    "The Combat Timer colors link did not open Colors > Unitframes > Combat Feedback")

-- The crosshair preview shows the color the player picked.
do
    assert(M.Open("gameplay") ~= false)
    local preview
    for _, frame in ipairs(w.world.widgets.frames) do
        if rawget(frame, "horiz") and rawget(frame, "vert") and rawget(frame.horiz, "tint") then preview = frame end
    end
    assert(preview, "no crosshair preview")
    gameplay.enableCombatCrosshair, gameplay.enableCombatCrosshairMeleeRangeColor = true, false
    for _, color in ipairs({ { 0, 1, 0 }, { 0, 0, 1 }, { 1, 1, 0 } }) do
        gameplay.crosshairInRangeColor = color
        M.Refresh(M.cache.gameplay.ctx)
        for _, bar in ipairs({ preview.horiz, preview.vert }) do
            for i = 1, 3 do
                assert(bar.tint[i] == color[i], "the crosshair preview did not take the picked color")
                assert(bar.fill[i] * bar.tint[i] == color[i], "the crosshair preview does not draw the picked color")
            end
        end
    end
    print("PASS crosshair preview color")
end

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
do
    local reg = core.EditModeController.Registry
    local key = "external:msufsuite.test:totems"
    local bar = env.CreateFrame("Frame", nil, env.UIParent)
    bar.GetRect = function() return 55, 75, 120, 25 end
    reg.Register({ key = key, label = "Test bar", getAnchorFrame = function() return bar end })
    gameplay.playerTotemsAnchor = key
    core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
    local _, marker, point = env.TotemFrame:GetPoint()
    assert(marker._msufFollows == bar and select(2, sample:GetPoint()) == marker and point == gameplay.playerTotemsAnchorTo,
        "totem override and preview did not share the selected anchor")
    gameplay.playerTotemsAnchor = "player"
    core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
    assert(not marker._msufFollows and select(2, sample:GetPoint()) ~= marker, "totem anchor survived player reset")
    reg.Unregister(key)
end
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

-- The sample icon lies where Blizzard's layout puts the first live icon: inside TotemFrame's padding (none on Classic),
-- and as large as the MSUF frame scale makes the live one, also when that scale changes under an open preview.
do
    local live = env.TotemFrame
    local frames, list, savedPlayer = core.UF.frames, core.UF.frameList, core.UF.frames.player
    local player = env.CreateFrame("Frame", nil, env.UIParent)
    frames.player, list[#list + 1] = player, player
    live:SetScale(1)
    gameplay.playerTotemsAnchorFrom, gameplay.playerTotemsAnchorTo = "TOPLEFT", "BOTTOMLEFT"
    gameplay.playerTotemsIconSize, gameplay.playerTotemsOffsetX, gameplay.playerTotemsOffsetY = 24, 80, -30
    if core.MSUF_PlayerTotems_IsPreviewActive() then core.MSUF_PlayerTotems_TogglePreview() end
    gameplay.enablePlayerTotems = false
    core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
    live:SetScale(1)
    gameplay.enablePlayerTotems = true
    -- A scale change follows an open preview only: the live TotemFrame stays as it is, before the feature takes it and after.
    local function ScaleLeavesLive(label, scale)
        live:SetScale(.6)
        local parent, points, managedFlag = live:GetParent(), live:GetNumPoints(), live.ignoreFramePositionManager
        local point, relativeTo, relativePoint, x, y = live:GetPoint(1)
        core.PublicGlobals.MSUF_ApplyMsufScale(scale)
        local newPoint, newRelativeTo, newRelativePoint, newX, newY = live:GetPoint(1)
        assert(live:GetScale() == .6 and live:GetParent() == parent and live.ignoreFramePositionManager == managedFlag
            and live:GetNumPoints() == points and newPoint == point and newRelativeTo == relativeTo
            and newRelativePoint == relativePoint and newX == x and newY == y, label .. ": a scale change touched the live TotemFrame")
        live:SetScale(1)
    end
    local closed = sample:GetScale()
    ScaleLeavesLive("feature on, no preview", 1.5)
    assert(sample:GetScale() == closed and not sample:IsShown(), "a scale change worked on a closed preview")
    core.MSUF_PlayerTotems_TogglePreview()
    ScaleLeavesLive("preview open", 1.2)
    assert(math.abs(sample:GetScale() - 24 / 37 * 1.2) < .01, "the open preview did not follow the scale")
    core.MSUF_PlayerTotems_TogglePreview()
    gameplay.enablePlayerTotems = false
    core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
    live:SetScale(1)
    gameplay.enablePlayerTotems = true
    -- Left and top edge and the size of an icon against the player frame, in UIParent units.
    local function Icon(frame, left, top, parentScale)
        local _, relativeTo, _, x, y = frame:GetPoint(1)
        assert(relativeTo == player)
        local s = frame:GetScale() * parentScale
        return (x + left) * s, (y + top) * s, 37 * s
    end
    local button
    for _, frame in ipairs({ sample:GetChildren() }) do if frame ~= overlay then button = frame end end
    for _, pad in ipairs({ { 15, -2 }, {} }) do
        live.leftPadding, live.topPadding = pad[1], pad[2]
        player:SetScale(1)
        core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
        core.MSUF_PlayerTotems_TogglePreview()
        for _, scale in ipairs({ 1, 1.5, .8 }) do
            core.PublicGlobals.MSUF_ApplyMsufScale(scale)
            assert(player:GetScale() == scale, "the fixture player frame did not take the MSUF frame scale")
            local point, relativeTo, _, x, y = button:GetPoint(1)
            assert(point == "TOPLEFT" and relativeTo == sample and button:GetWidth() == 37 and button:GetHeight() == 37,
                "the sample icon is not placed by TotemFrame's padding")
            assert(sample:GetWidth() == 37 + (pad[1] or 0) and sample:GetHeight() == 37 + (pad[2] or 0),
                "the sample is not as large as TotemFrame with one icon")
            local wantX, wantY, wantSize = Icon(live, pad[1] or 0, -(pad[2] or 0), scale)
            local gotX, gotY, gotSize = Icon(sample, x, y, 1)
            assert(math.abs(wantX - gotX) < .01 and math.abs(wantY - gotY) < .01 and math.abs(wantSize - gotSize) < .01,
                ("frame scale %s: the sample icon is at %.1f/%.1f size %.1f, the live one at %.1f/%.1f size %.1f"):format(
                    scale, gotX, gotY, gotSize, wantX, wantY, wantSize))
        end
        assert(overlay.allPoints == button, "the drag area is not the sample icon")
        core.PublicGlobals.MSUF_ApplyMsufScale(1)
        core.MSUF_PlayerTotems_TogglePreview()
    end
    gameplay.enablePlayerTotems = false
    core.MSUF_Gameplay_PlayerTotems_Apply(gameplay)
    frames.player, list[#list] = savedPlayer, nil
    print("PASS Totem preview at the live icon")
end

-- The menu queues a shared apply. It can land on either side of the combat event.
local scheduler, widgets = core.Scheduler, w.world.widgets
local clearKey = "MSUF_COMBAT_STATE_CLEAR"
local function FlushGameplay()
    assert(scheduler.pending.MSUF_GAMEPLAY_APPLY, "gameplay apply was not queued")
    scheduler.frame:GetScript("OnUpdate")(scheduler.frame, 0)
end

gameplay.enableCombatTimer, gameplay.enableCombatCrosshair = false, true
gameplay.combatStateDuration = 5
for _, locked in ipairs({ false, true }) do
    gameplay.lockCombatState, gameplay.enableCombatStateText = locked, true
    gameplay.combatStateEnterText = locked and "Engaged" or "+Combat"
    gameplay.combatStateLeaveText = locked and "Clear" or "-Combat"
    M.ApplyGameplay()
    w.world:EnterCombat()
    FlushGameplay()

    local frame = assert(core.EditModeController.Registry.Get("external:msuf_gameplay:combat_state").getFrame())
    local text
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:GetName() == "MSUF_CombatStateText" then text = region end
    end
    local function Hidden(why)
        assert(not frame:IsShown() and not frame:IsMouseEnabled() and not text:IsShown() and not scheduler.IsScheduled(clearKey), why)
    end
    local function Notice(expected)
        assert(frame:IsShown() and text:IsShown() and text:GetText() == expected and not frame:IsMouseEnabled(),
            expected .. " notification hidden, replaced or clickable")
    end
    Hidden("delayed enable in combat exposed a handle or invented a notification")

    w.world:LeaveCombat()
    Notice(gameplay.combatStateLeaveText)
    local deadline = widgets:GetTime() + 5
    widgets:AdvanceTime(2)
    gameplay.crosshairThickness = gameplay.crosshairThickness + 1
    gameplay.combatStateOffsetX = gameplay.combatStateOffsetX + 10
    M.ApplyGameplay()
    FlushGameplay()
    Notice(gameplay.combatStateLeaveText)
    assert(select(4, frame:GetPoint()) == gameplay.combatStateOffsetX, "pending notification ignored positioning")
    assert(scheduler.IsScheduled(clearKey) and scheduler.delayedDeadline[clearKey] == deadline, "apply moved the leave deadline")
    widgets:AdvanceTime(3)
    w:RunTimers()
    if locked then
        Hidden("locked handle appeared after leave")
    else
        assert(frame:IsShown() and frame:IsMouseEnabled() and text:IsShown() and text:GetText() == gameplay.combatStateEnterText,
            "unlocked handle missing after leave")
    end

    M.ApplyGameplay()
    w.world:EnterCombat()
    FlushGameplay()
    Notice(gameplay.combatStateEnterText)
    widgets:AdvanceTime(5)
    w:RunTimers()
    Hidden("entry expiry left a handle in combat")
    w.world:LeaveCombat()
    Notice(gameplay.combatStateLeaveText)
    gameplay.enableCombatStateText = false
    M.ApplyGameplay()
    FlushGameplay()
    Hidden("disable kept the leave notification or its timer")
    widgets:AdvanceTime(5)
    w:RunTimers()
    Hidden("disabled handle returned after expiry")
end
print("PASS combat state text across delayed gameplay applies: " .. flavor)
