-- frame_outline_class_color_smoke.lua <root> <flavor>
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local colors = { MAGE = { r = .1, g = .6, b = 1 }, WARRIOR = { r = .8, g = .5, b = .2 } }
local classes = { target = "MAGE", raid1 = "MAGE", raid2 = "WARRIOR" }
local classReads, threat = 0, 0
local targetIsPlayer = true
local selectedPartyTarget
-- Priority Frames section: what target and focus show. "hidden" is a unit the client will not name.
local watched, truth, secretCompare, tank = {}, setmetatable({}, { __mode = "k" }), false, nil

local stealableBuff -- the unit that carries a buff the player can purge
local physicalHeight, logicalHeight = 1440, 768
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    local env = h.env
    env.issecretvalue, env.type = issecretvalue, type
    env.GetPhysicalScreenSize = function() return 2560, physicalHeight end
    env.GetScreenHeight = function() return logicalHeight / env.UIParent:GetEffectiveScale() end
    local rosterExists = env.UnitExists
    env.UnitExists = function(unit) return unit == "target" or unit == stealableBuff or rosterExists(unit) end
    local rosterGUID = env.UnitGUID
    env.UnitGUID = function(unit)
        if watched[unit] == "hidden" or watched[unit] and secretCompare then return Secrets.New("string") end
        unit = watched[unit] or unit
        if unit == "target" and selectedPartyTarget then return rosterGUID(selectedPartyTarget) end
        if unit == "raid1" then return "Player-raid1-" .. classes.raid1 end
        return rosterGUID(unit)
    end
    local rosterConnected = env.UnitIsConnected
    env.UnitIsUnit = function(unit, other)
        local same = unit == (watched[other] or other)
        if not (secretCompare and watched[other]) then return same end
        local secret = Secrets.New("boolean")
        truth[secret] = same
        return secret
    end
    env.UnitGroupRolesAssigned = function(unit) return unit == tank and "TANK" or "DAMAGER" end
    env.UnitIsConnected = function(unit)
        if watched[unit] then return true end
        return rosterConnected(unit == "target" and selectedPartyTarget or unit)
    end
    env.UnitIsPlayer = function(unit)
        if unit == "target" then return targetIsPlayer end
        return true
    end
    env.UnitClass = function(unit)
        classReads = classReads + 1
        return "Class", classes[unit], 1
    end
    env.UnitThreatSituation = function() return threat end
    env.RAID_CLASS_COLORS = colors
    env.C_UnitAuras.GetAuraDataByIndex = function(unit, index, filter)
        if unit == stealableBuff and index == 1 and filter == "HELPFUL" then
            return { auraInstanceID = 7, isHelpful = true, isStealable = true }
        end
    end
end })

local db, UF, GF = h.env.MSUF_DB, h.UF, h.GF
local target = h.env.CreateFrame("Button", nil, h.env.UIParent)
target.MSUFUnitKey = "target"
UF.frames.target = target
db.bars.barOutlineThickness = 2
db.bars.barOutlineClassColor = true
db.general.barOutlineColorR, db.general.barOutlineColorG, db.general.barOutlineColorB = .2, .3, .4
db.classColors = { MAGE = { r = .15, g = .65, b = .95 } }
db.target.hlOverride, db.target.aggroOutlineMode = true, 1
assert(UF.ApplySpec(target, UF.Config.RefreshUnit("target"), nil, { Health = true, Borders = true }))
local anchors = h.env.MSUF.Castbars.Anchors
local savedOutlineChanged = anchors.OnUnitframeOutlineChanged
local outlineChanges = 0
anchors.OnUnitframeOutlineChanged = function(frame)
    if frame == target then outlineChanges = outlineChanges + 1 end
end
db.bars.barOutlineThickness = 8
UF.elements.Borders.Apply(target, UF.Config.RefreshUnit("target"))
assert(outlineChanges > 0, flavor .. " border changes did not notify castbar width anchors")
anchors.OnUnitframeOutlineChanged = savedOutlineChanged
db.bars.barOutlineThickness = 2
UF.elements.Borders.Apply(target, UF.Config.RefreshUnit("target"))

local function Check(frame, r, g, b, source)
    local actual = assert(UF.GetActiveBorderVisual(frame), "missing outline")
    assert(actual.source == source and actual.r == r and actual.g == g and actual.b == b,
        ("%s %s outline was %s %.2f %.2f %.2f"):format(frame.MSUFUnitKey, source, actual.source, actual.r, actual.g, actual.b))
end
local function Event(frame, event)
    frame:GetScript("OnEvent")(frame, event, frame.MSUFUnitKey)
end

local function CheckOutlineAnchors(frame, thickness)
    local edges = assert(frame.MSUFBorderEdges)
    local function CheckPoint(edge, index, point, owner, corner, x, y)
        local actualPoint, actualOwner, actualCorner, dx, dy = edges[edge]:GetPoint(index)
        assert(actualPoint == point and actualOwner == owner and actualCorner == corner
            and math.abs(dx - x) < .00001 and math.abs(dy - y) < .00001,
            ("%s outline %s anchor %d"):format(tostring(frame.MSUFUnitKey), edge, index))
    end
    if h.core.Client.IsRetail then
        local step = 768 / 1440 / frame:GetEffectiveScale()
        thickness = math.max(1, math.floor(thickness / step + .5)) * step
        frame = assert(frame.MSUFBorderOverlay)
        CheckPoint("top", 1, "TOPLEFT", frame, "TOPLEFT", -thickness, thickness)
        CheckPoint("top", 2, "BOTTOMRIGHT", frame, "TOPRIGHT", thickness, 0)
        CheckPoint("bottom", 1, "TOPLEFT", frame, "BOTTOMLEFT", -thickness, 0)
        CheckPoint("bottom", 2, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", thickness, -thickness)
        CheckPoint("left", 1, "TOPLEFT", frame, "TOPLEFT", -thickness, 0)
        CheckPoint("left", 2, "BOTTOMRIGHT", frame, "BOTTOMLEFT", 0, 0)
        CheckPoint("right", 1, "TOPLEFT", frame, "TOPRIGHT", 0, 0)
        CheckPoint("right", 2, "BOTTOMRIGHT", frame, "BOTTOMRIGHT", thickness, 0)
    else
        CheckPoint("left", 1, "TOPLEFT", edges.top, "BOTTOMLEFT", 0, 0)
        CheckPoint("right", 1, "TOPRIGHT", edges.top, "BOTTOMRIGHT", 0, 0)
    end
end

local function CheckTexturedOutline(frame)
    local pieces = assert(frame.MSUFBorderTexturePieces)
    local w, h = frame:GetSize()
    local function Point(piece, index)
        local point, owner, corner, x, y = piece:GetPoint(index)
        assert(owner == frame.MSUFBorderOverlay and point == (index == 1 and "TOPLEFT" or "BOTTOMRIGHT"),
            "textured outline point must resolve directly from the frame")
        if corner:find("RIGHT", 1, true) then x = x + w end
        if corner:find("TOP", 1, true) then y = y + h end
        return x, y
    end
    local function Coord(index, axis, high)
        local x, y = Point(pieces[index], (axis == "x") == high and 2 or 1)
        return axis == "x" and x or y
    end
    for _, seam in ipairs({
        {1, 5, "x"}, {5, 2, "x"}, {3, 6, "x"}, {6, 4, "x"},
        {7, 1, "y"}, {3, 7, "y"}, {8, 2, "y"}, {4, 8, "y"},
    }) do
        local first, second, axis = seam[1], seam[2], seam[3]
        local perpendicular = axis == "x" and "y" or "x"
        assert(Coord(first, axis, true) == Coord(second, axis, false)
            and Coord(first, perpendicular, true) == Coord(second, perpendicular, true)
            and Coord(first, perpendicular, false) == Coord(second, perpendicular, false),
            ("%s textured outline seam %d/%d"):format(frame.MSUFUnitKey, seam[1], seam[2]))
    end
end

Check(target, .15, .65, .95, "normal")
CheckOutlineAnchors(target, 2)
if h.core.Client.IsRetail then
    local owner = target.MSUFBorderOverlay
    local oldScale = target.GetEffectiveScale
    target.GetEffectiveScale = function() return 1.64 * 768 / 1440 end
    local pixel = 768 / 1440 / target:GetEffectiveScale()
    local rawLeft, rawRight = 1595.49990177, 1777.49982834
    local rawBottom, rawTop = 49.51, 79.49
    local geometryReads = 0
    target.GetRect = function()
        geometryReads = geometryReads + 1
        return rawLeft * pixel, rawBottom * pixel, (rawRight - rawLeft) * pixel, (rawTop - rawBottom) * pixel
    end
    local function Near(a, b) return math.abs(a - b) < .00001 end
    assert(type(UF.GetNormalOutlineBounds) == "function", "missing stable normal outline anchor for attachments")
    local bounds = assert(UF.GetNormalOutlineBounds(target))
    local function CheckScreenRect()
        local p, relative, rp, x, y = owner:GetPoint(1)
        assert(p == "BOTTOMLEFT" and relative == target and rp == p, "screen-aligned outline origin missing")
        local q, far, rq, dx, dy = owner:GetPoint(2)
        assert(q == "TOPRIGHT" and far == target and rq == q, "outline must follow the owner's far corner")
        local left, bottom = rawLeft + x / pixel, rawBottom + y / pixel
        local right, top = rawRight + dx / pixel, rawTop + dy / pixel
        for _, v in ipairs({ left, bottom, right, top }) do
            assert(Near(v, math.floor(v + .5)), "outline boundary between physical pixels")
        end
        assert(Near(left, math.floor(rawLeft + .5)) and Near(right, math.floor(rawRight + .5)))
        local _, hpLeft = target.hpBar:GetPoint(1)
        local _, hpRight = target.hpBar:GetPoint(2)
        assert(hpLeft == owner and hpRight == owner, "HP fill does not share the outline's physical rectangle")
        assert(target.healthBackgroundBar.allPoints == (target._msufHealthBackgroundNeedsValue and target.hpBar or owner),
            "health background does not share the painted HP rectangle")
        local _, _, _, leftOut = target.MSUFBorderEdges.left:GetPoint(1)
        local _, _, _, rightOut = target.MSUFBorderEdges.right:GetPoint(2)
        local n = math.max(1, math.floor(target.MSUFSpec.border.thickness / pixel + .5))
        assert(bounds == UF.GetNormalOutlineBounds(target) and Near(bounds.pixelSize, pixel))
        assert(Near(bounds.leftOffset, x + leftOut) and Near(bounds.rightOffset, dx + rightOut)
            and Near(bounds.topOffset, dy + rightOut) and Near(bounds.bottomOffset, y + leftOut),
            "attachment bounds differ from the rendered outline")
        local bp, base, _, lx, by = bounds:GetPoint(1)
        local fp, edge, _, rx, ty = bounds:GetPoint(2)
        assert(bp == "BOTTOMLEFT" and fp == "TOPRIGHT" and base == target and edge == target
            and Near(lx, bounds.leftOffset) and Near(by, bounds.bottomOffset)
            and Near(rx, bounds.rightOffset) and Near(ty, bounds.topOffset))
        assert(Near(-leftOut / pixel, n) and Near(rightOut / pixel, n), "unequal physical band")
    end
    local borders = UF.elements.Borders
    db.bars.barOutlineThickness = 1
    UF.RefreshBorders("target")
    CheckScreenRect()
    -- The secure click surface, native icon and missing-aura placeholder share a
    -- bounded ordinal anchor. Re-importing different spell keys reuses it.
    local spells = h.core.MSUF_Auras3.SpellIndicators
    local slot = {kind="spellIndicator", visual="icon", anchor="TOPLEFT", x=-1, y=4,
        width=20, height=16, size=20, max=1, slotKey="alignmentOne",
        layer=5, iconShape="RECTANGLE", castSpellID=123, showWhenMissing=true}
    local function SetupIndicator(key, visual)
        slot.slotKey, slot.visual = key, visual
        local container = h.env.CreateFrame("Frame", nil, target)
        local slotRoot = {slots={slot}, spellIndicatorRoot=true, enabled=true,
            rootKey="SpellIndicators", unit="target", _msufA3StructuralSignature=key .. visual}
        assert(spells.SyncGeometry(container, slotRoot, target))
        local icon = h.env.CreateFrame("Frame", nil, target)
        spells.AnchorSlotRegion(icon, target, slot, container)
        local _, ref = icon:GetPoint(1)
        local missing = target._msufA3SpellIndicatorMissingFrames[key]
        local cast = target._msufA3ReminderCastButtons[key]
        assert(missing and cast, "missing reminder fixture")
        assert(select(2, missing:GetPoint(1)) == ref and select(2, cast:GetPoint(1)) == ref,
            "reminder icon and secure click region diverged")
        return ref
    end
    local proxy = SetupIndicator("alignmentOne", "icon")
    assert(proxy ~= target and SetupIndicator("alignmentTwo", "icon") == proxy, "proxy pool grew on spell key change")
    assert(SetupIndicator("alignmentTwo", "square") == target, "manual colored square adopted old icon anchor")
    rawLeft, rawRight = rawLeft + .35, rawRight + 1.12
    borders.RefreshPixelGeometry(target)
    CheckScreenRect()
    local getRootHeight = h.env.UIParent.GetHeight
    physicalHeight, logicalHeight = 720, 720
    h.env.UIParent.GetHeight = h.env.GetScreenHeight
    pixel = 1 / target:GetEffectiveScale()
    borders.RefreshPixelGeometry(target)
    CheckScreenRect()
    h.env.UIParent.GetHeight = function() return 685 end
    pixel = 768 / physicalHeight / target:GetEffectiveScale()
    borders.RefreshPixelGeometry(target)
    CheckScreenRect()
    h.env.UIParent.GetHeight = getRootHeight
    physicalHeight, logicalHeight = 1440, 768
    pixel = 768 / 1440 / target:GetEffectiveScale()
    borders.RefreshPixelGeometry(target)
    local reads = geometryReads
    h:EnterCombat()
    for i = 1, 64 do
        threat = i % 2 == 0 and 0 or 2
        Event(target, "UNIT_HEALTH")
        Event(target, "UNIT_THREAT_SITUATION_UPDATE")
    end
    assert(geometryReads == reads, "combat update measured the outline")
    h:LeaveCombat()
    local source = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_Borders.lua"
    local rectStop = Secrets.Watch(source, { strict = true })
    target.GetRect = function() return Secrets.New("number"), 1, 100, 40 end
    borders.RefreshPixelGeometry(target)
    assert(bounds.pixelSize == nil and bounds.allPoints == target, "stale attachment bounds on restricted geometry")
    assert(owner.allPoints == target and owner:GetNumPoints() == 0, "secret geometry reused a stale correction")
    target.GetEffectiveScale = function() return Secrets.New("number") end
    borders.RefreshPixelGeometry(target)
    assert(#rectStop() == 0, "restricted geometry entered outline arithmetic")
    target.GetRect, target.GetEffectiveScale = nil, oldScale
    db.bars.barOutlineThickness = 2
    UF.elements.Borders.Apply(target, UF.Config.RefreshUnit("target"))
    UF.RefreshBorders("target")
end
classes.target = "WARRIOR"
Event(target, "PLAYER_TARGET_CHANGED")
Check(target, .8, .5, .2, "normal")

-- Enter and leave a highlight, even as new identity data arrives behind it.
threat = 2
Event(target, "UNIT_THREAT_SITUATION_UPDATE")
assert(UF.GetActiveBorderVisual(target).source == "aggro", "class outline hid aggro")
CheckOutlineAnchors(target, target._msufBorderVisualThickness)
classes.target = "MAGE"
Event(target, "UNIT_NAME_UPDATE")
assert(UF.GetActiveBorderVisual(target).source == "aggro", "name update hid aggro")
threat = 0
classReads = 0
for _ = 1, 64 do
    Event(target, "UNIT_HEALTH")
    Event(target, "UNIT_THREAT_SITUATION_UPDATE")
end
assert(classReads == 0, "outline caused a class lookup on the health or threat route")
Check(target, .15, .65, .95, "normal")
CheckOutlineAnchors(target, 2)

targetIsPlayer = false
Event(target, "PLAYER_TARGET_CHANGED")
Check(target, .2, .3, .4, "normal")
targetIsPlayer = true
classes.target = nil
Event(target, "PLAYER_TARGET_CHANGED")
Check(target, .2, .3, .4, "normal")
classes.target = "MAGE"
Event(target, "UNIT_NAME_UPDATE")
Check(target, .15, .65, .95, "normal")

local sourceRoot = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/"
local stop = Secrets.Watch({
    sourceRoot .. "MSUF_UF_Elements_Borders.lua",
    sourceRoot .. "MSUF_UF_Elements_BarsCommon.lua",
}, { strict = true })
classes.target = Secrets.New("string")
Event(target, "UNIT_NAME_UPDATE")
Check(target, .2, .3, .4, "normal")
assert(#stop() == 0, "restricted class escaped the class resolver")

db.target.barOutlineClassColor = false
UF.RefreshBorders("target")
assert(target.MSUFSpec.border.classColor == false, "explicit off did not override shared class outlines")
Check(target, .2, .3, .4, "normal")

-- Classic colors the outline while the target carries a stealable buff; dispel and aggro come first.
if h.core.Client.IsClassic then
    local savedMode = db.general.purgeOutlineMode
    db.general.purgeOutlineMode = 1
    UF.RefreshBorders("target")
    local update, cfg = h.core.MSUF_Auras3._ClassicBackend.FrameVisuals.UpdatePurgeVisual, { purgeEnabled = true }
    local function Expect(wanted, label)
        local painted = target._msufBorderVisualSource
        assert(painted == wanted and UF.GetActiveBorderVisual(target).source == wanted,
            label .. ": the outline shows " .. tostring(painted))
    end
    stealableBuff = "target"
    assert(update(target, cfg, "target") == true and target._msufA3PurgeActive == true, "the stealable buff was not seen")
    Expect("purge", "stealable buff on the target")
    threat = 2
    Event(target, "UNIT_THREAT_SITUATION_UPDATE")
    Expect("aggro", "aggro over a stealable buff")
    threat = 0
    Event(target, "UNIT_THREAT_SITUATION_UPDATE")
    Expect("purge", "aggro gone, stealable buff left")
    stealableBuff = nil
    update(target, cfg, "target")
    Expect("normal", "stealable buff gone")
    -- The switch is set for all frames, but only Target and Focus have the border: a buff on anybody else leaves the outline alone.
    local wrong = {}
    for _, unit in ipairs(UF.unitOrder) do
        local frame = unit == "target" and target or h.env.CreateFrame("Button", nil, h.env.UIParent)
        frame.MSUFUnitKey = unit
        assert(UF.ApplySpec(frame, UF.Config.RefreshUnit(unit), nil, { Health = true, Auras = true, Borders = true }))
        stealableBuff = unit
        Event(frame, "UNIT_AURA")
        local lit = UF.GetActiveBorderVisual(frame).source == "purge"
        if lit ~= (unit == "target" or unit == "focus") then wrong[#wrong + 1] = unit .. (lit and " lights" or " stays dark") end
        stealableBuff = nil
        Event(frame, "UNIT_AURA")
        assert(UF.GetActiveBorderVisual(frame).source ~= "purge", unit .. ": the Purge border outlived the buff")
    end
    assert(#wrong == 0, "the Purge border belongs to Target and Focus, but with a stealable buff " .. table.concat(wrong, ", "))
    db.general.purgeOutlineMode = savedMode
    UF.RefreshBorders("target")
end

-- HP, its full background and inline Power paint on one owner rectangle.
local function CheckBarOwner(frame, owner, label)
    local _, first, _, x = frame.hpBar:GetPoint(1)
    local _, second, _, dx = frame.hpBar:GetPoint(2)
    assert(first == owner and second == owner and x == 0 and dx == 0, label .. " HP fill left its outline owner")
    local background = frame.healthBackgroundBar
    local expected = frame._msufHealthBackgroundNeedsValue and frame.hpBar or owner
    assert((background.allPoints or select(2, background:GetPoint(1))) == expected,
        label .. " health background left the painted HP rectangle")
    local power = frame.MSUFSpec.power
    if frame.targetPowerBar and power and not power.detached then
        assert(select(2, frame.targetPowerBar:GetPoint(1)) == owner, label .. " inline power left its outline owner")
    end
end

local function CheckSecureChildGeometry(member)
    if not h.core.Client.IsRetail then return end
    local borders = UF.elements.Borders
    local oldRect, oldScale = member.GetRect, member.GetEffectiveScale
    assert(member._msufIsGroupFrameShell and not member._msufGFPreviewScene)
    local point, parent, relative, shellX, shellY = member:GetPoint(1)
    local scale = 1.37
    member.GetEffectiveScale = function() return scale end
    local phase, reads = .49, 0
    member.GetRect = function()
        reads = reads + 1
        return (1600 + phase) / scale, (200 + phase) / scale, 104, 27
    end
    local overlay = assert(member.MSUFBorderOverlay)
    local bounds = assert(h.UF.GetNormalOutlineBounds(member))
    for _, value in ipairs({ .49, .5, .51 }) do
        phase = value
        borders.RefreshPixelGeometry(member)
        assert(overlay._msufBorderLeft == 0 and overlay._msufBorderRight == 0
            and overlay._msufBorderBottom == 0 and overlay._msufBorderTop == 0,
            "secure header border retained an obsolete screen-space offset")
        local outset = assert(overlay._msufNormalOutset)
        assert(bounds.leftOffset == -outset and bounds.rightOffset == outset
            and bounds.bottomOffset == -outset and bounds.topOffset == outset,
            "docked group aura bounds did not follow the secure child")
        -- Zero offsets already align the outline; reflow keeps one native parent.
        CheckBarOwner(member, member, "secure " .. tostring(member.MSUFUnitKey))
    end
    h.widgets:SetCombat(true)
    local before = reads
    phase = .75
    borders.RefreshPixelGeometry(member)
    assert(reads == before, "combat read screen coordinates")
    h.widgets:SetCombat(false)
    local p, host, r, x, y = member:GetPoint(1)
    assert(p == point and host == parent and r == relative and x == shellX and y == shellY)
    member.GetRect, member.GetEffectiveScale = oldRect, oldScale
    borders.RefreshPixelGeometry(member)
end

-- Secure group children consume the same compiled color on roster changes.
local raid = GF.GetConf("raid")
raid.enabled, raid.preserveRaidGroups = true, false
raid.hlOverride, raid.barOutlineThickness = true, 2
GF.InvalidateCompiledSpecs("raid")
GF.RefreshHeaderLayout()
h:SetRaid(2)
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local member = assert(GF.FrameForUnit("raid1"), "raid member missing")
Check(member, .15, .65, .95, "normal")
classes.raid1 = "WARRIOR"
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
Check(member, .8, .5, .2, "normal")
CheckOutlineAnchors(member, 2)
CheckSecureChildGeometry(member)

-- Priority Frames show a member a second time. Every change of the target or focus reaches
-- both frames, also while the client hides who that is or answers a comparison with a secret.
do
    h.widgets.Methods.SetAlphaFromBoolean = function(self, value, yes, no) self:SetAlpha(truth[value] and yes or no) end
    local priority, hadTarget, hadFocus = GF.GetPriorityConf(), raid.targetIndicator, raid.focusIndicator
    raid.targetIndicator, raid.focusIndicator, tank = true, true, "raid1"
    priority.enabled, priority.autoTanks = true, true
    GF.InvalidateCompiledSpecs("raid")
    GF.RefreshHeaderLayout()
    assert(GF.RefreshPriorityFrames("highlight test") == true)
    h:RunTimers()
    local copy = assert(GF.headers.priority:GetAttribute("child1"))
    copy = copy._msufVisualFrame or copy
    local main = GF.FrameForUnit("raid1")
    local frames = { [main] = "raid1", [copy] = "raid1", [GF.FrameForUnit("raid2")] = "raid2" }
    assert(copy ~= main and copy.MSUFUnitKey == "raid1", "no second frame of the tank")
    local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Visuals.lua", { strict = true })
    local function CheckHighlight(unit, event, gradient)
        local edges = unit == "target" and "MSUFGFTargetEdges" or "MSUFGFFocusEdges"
        local function Step(shows, hiddenCompare, clicked)
            watched[unit], secretCompare = shows, hiddenCompare == true
            if clicked then clicked:GetScript("OnMouseDown")(clicked, "LeftButton") end
            h:Event(event)
            for frame, member in pairs(frames) do
                -- The soft gradient stays painted: its host shows and hides it.
                local edge = gradient and frame._msufGFTargetHighlightHost or frame[edges].top
                assert((edge:IsShown() and edge:GetAlpha() == 1) == (member == shows),
                    ("%s %s%s: wrong highlight on %s"):format(unit, tostring(shows), hiddenCompare and " (secret)" or "",
                        frame == copy and "the priority frame" or member))
            end
        end
        for _, shows in ipairs({ "raid1", "raid2", "raid1", "hidden", "raid1", "hidden", "raid2" }) do Step(shows) end
        -- The same member while its identity is hidden, a unit nobody shows, then a readable one.
        Step("raid1")
        Step("raid1", true)
        Step("hidden", true)
        Step("raid1", true)
        Step("raid2")
        -- Only a click names a new hidden target.
        if unit == "target" then Step("raid1", true, copy) end
        watched[unit], secretCompare = nil, false
        h:Event(event)
    end
    CheckHighlight("focus", "PLAYER_FOCUS_CHANGED")
    CheckHighlight("target", "PLAYER_TARGET_CHANGED")
    for _, style in ipairs({ "GRADIENT", "BORDER" }) do
        raid.targetIndicatorStyle = style
        GF.InvalidateCompiledSpecs("raid")
        GF.RefreshVisuals("raid", GF.DIRTY_VISUAL)
        assert(GF.RefreshPriorityFrames("highlight style test") == true)
        h:RunTimers()
        CheckHighlight("target", "PLAYER_TARGET_CHANGED", style == "GRADIENT")
    end
    raid.targetIndicatorStyle = nil
    local misused = stop()
    assert(#misused == 0, misused[1])
    raid.targetIndicator, raid.focusIndicator, priority.enabled, tank = hadTarget, hadFocus, false, nil
    GF.InvalidateCompiledSpecs("raid")
    GF.RefreshHeaderLayout()
end

local party = GF.GetConf("party")
party.enabled, party.hlOverride, party.barOutlineThickness = true, true, 2
party.targetIndicator, party.hlAggroEnabled, party.hlDispelEnabled = true, 1, true
GF.InvalidateCompiledSpecs("party")
h:SetRoster({ "player", "party1" })
GF.RefreshHeaderLayout()
h:Event("GROUP_ROSTER_UPDATE")
h:RunTimers()
local partyMember = assert(GF.FrameForUnit("party1"), "party member missing")
CheckOutlineAnchors(partyMember, 2)
CheckSecureChildGeometry(partyMember)
selectedPartyTarget = "party1"
h:Event("PLAYER_TARGET_CHANGED")
local highlight = assert(partyMember.MSUFGFTargetEdges.top)
local highlightHost = highlight:GetParent()
assert(highlight:IsShown(), "selected party member did not show a target highlight")
assert(highlightHost:GetFrameLevel() > partyMember.MSUFBorderOverlay:GetFrameLevel(),
    "default target highlight must clear a two-pixel normal outline")
assert(highlight:GetHeight() == 2, "unnamed old-profile target highlight must default to two pixels")
do
    local visuals = UF.elements.GroupVisuals
    local cfg = partyMember.MSUFSpec.group
    local secret = Secrets.New("boolean")
    local alphaWrites = 0
    for _, edge in pairs(partyMember.MSUFGFTargetEdges) do
        local setAlpha = edge.SetAlpha
        edge.SetAlpha = function(self, alpha)
            alphaWrites = alphaWrites + 1
            setAlpha(self, alpha)
        end
        edge.SetAlphaFromBoolean = function(self, value, _, alphaIfFalse)
            assert(issecretvalue(value), "expected secret target state")
            setAlpha(self, alphaIfFalse)
        end
    end
    visuals.Apply(partyMember)
    assert(alphaWrites == 0 and highlight:IsShown(), "unchanged target layout rewrote rectangle alpha")
    cfg.runtimeOnTarget(partyMember, cfg, secret)
    assert(highlight:GetAlpha() == 0, "secret did not reach rectangle edges")
    visuals.Disable(partyMember)
    visuals.Apply(partyMember)
    assert(alphaWrites == 4 and highlight:IsShown() and highlight:GetAlpha() == 1, "reused frame kept secret rectangle alpha")

    cfg.runtimeOnTarget(partyMember, cfg, secret)
    local public = h.core.Public
    local prepared, changed = public.RoundedUF_OnGroupIndicatorPrepared, public.RoundedUF_OnGroupIndicatorChanged
    public.RoundedUF_OnGroupIndicatorPrepared = function() return true end
    public.RoundedUF_OnGroupIndicatorChanged = public.RoundedUF_OnGroupIndicatorPrepared
    visuals.Apply(partyMember)
    assert(alphaWrites == 4 and not highlight:IsShown(), "rounded painter touched hidden rectangle alpha")
    public.RoundedUF_OnGroupIndicatorPrepared, public.RoundedUF_OnGroupIndicatorChanged = prepared, changed
    visuals.SceneApply(partyMember)
    assert(alphaWrites == 4 and not highlight:IsShown(), "an unselected scene applied the target highlight")
    visuals.Apply(partyMember)
    assert(alphaWrites == 8 and highlight:IsShown() and highlight:GetAlpha() == 1, "returning target retained stale rectangle alpha")
    visuals.Apply(partyMember)
    assert(alphaWrites == 8 and highlight:IsShown(), "clean rectangle paid for secret reset again")
end
local renderThreat = UF.elements.Borders.UpdateGroupThreat
renderThreat(partyMember, "UNIT_THREAT_SITUATION_UPDATE", "party1", true)
assert(partyMember._msufBorderVisualSource == "aggro" and partyMember.MSUFBorderOverlay:GetFrameLevel() > highlightHost:GetFrameLevel(),
    "aggro must draw above the target highlight at the same layer")
partyMember._msufA3DispelActive = true
renderThreat(partyMember, "UNIT_THREAT_SITUATION_UPDATE", "party1", true)
assert(partyMember._msufBorderVisualSource == "dispel" and partyMember.MSUFBorderOverlay:GetFrameLevel() > highlightHost:GetFrameLevel(),
    "dispel must draw above the target highlight at the same layer")
partyMember._msufA3DispelActive = nil
renderThreat(partyMember, "UNIT_THREAT_SITUATION_UPDATE", "party1", false)
assert(partyMember.MSUFBorderOverlay:GetFrameLevel() < highlightHost:GetFrameLevel(), "normal outline did not return below target")
party.targetIndicatorSize, party.targetIndicatorLayer = 5, 4
GF.InvalidateCompiledSpecs("party")
GF.RefreshVisuals("party", GF.DIRTY_VISUAL)
h:RunTimers()
assert(highlight:IsShown() and highlight:GetHeight() == 5, "saved target thickness did not update the selected member")
assert(highlightHost:GetFrameLevel() == UF.Layers.FrameElementLevel(partyMember, 4, 0, UF.Layers.GROUP_TARGET_HIGHLIGHT_DETAIL),
    "saved target layer did not update the selected member")
renderThreat(partyMember, "UNIT_THREAT_SITUATION_UPDATE", "party1", true)
assert(partyMember.MSUFBorderOverlay:GetFrameLevel() < highlightHost:GetFrameLevel(),
    "an explicitly higher target layer must win over the lower aggro layer")
renderThreat(partyMember, "UNIT_THREAT_SITUATION_UPDATE", "party1", false)
-- The soft gradient replaces the solid edges on the selected member and goes back without a trace.
do
    local function SetStyle(style, size, shape)
        party.targetIndicatorStyle, party.targetIndicatorSize, party.frameBarShape = style, size, shape
        GF.InvalidateCompiledSpecs("party")
        GF.RefreshVisuals("party", GF.DIRTY_VISUAL)
        h.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
        h:RunTimers()
    end
    SetStyle("GRADIENT")
    local glow = assert(highlightHost._msufGradient, "soft gradient was not painted")
    assert(highlightHost:IsShown() and glow.up:IsShown() and not highlight:IsShown(), "soft gradient did not replace the solid border")
    assert(glow.up:GetHeight() == 4 and glow.left:GetWidth() == 4, "the default soft gradient must be twice the border thickness")
    local paints, setGradient = 0, glow.up.SetGradient
    glow.up.SetGradient = function(...) paints = paints + 1; return setGradient(...) end
    partyMember.MSUFSpec.group.targetIndicatorGradient = true
    UF.elements.GroupVisuals.Apply(partyMember)
    assert(paints == 0 and highlightHost:IsShown(), "an unchanged soft gradient was painted again")
    glow.up.SetGradient = setGradient
    -- A secret "not the target" hides the host through its alpha; both a readable target and a new layout undo that.
    local groupVisuals, cfg, secret = UF.elements.GroupVisuals, partyMember.MSUFSpec.group, Secrets.New("boolean")
    highlightHost.SetAlphaFromBoolean = function(self, _, _, alphaIfFalse) self:SetAlpha(alphaIfFalse) end
    cfg.runtimeOnTarget(partyMember, cfg, secret)
    assert(highlightHost:GetAlpha() == 0, "the secret did not reach the soft gradient")
    cfg.runtimeOnTarget(partyMember, cfg, true)
    assert(highlightHost:IsShown() and highlightHost:GetAlpha() == 1, "a readable target kept the secret alpha")
    cfg.runtimeOnTarget(partyMember, cfg, secret)
    cfg.targetIndicatorGradient = nil
    groupVisuals.Apply(partyMember)
    assert(highlight:IsShown() and highlightHost:GetAlpha() == 1, "the solid border kept the gradient's secret alpha")
    highlightHost.SetAlphaFromBoolean = nil
    SetStyle("GRADIENT", 8)
    assert(glow.up:GetHeight() == 16, "the soft gradient ignored the thickness")
    SetStyle("GRADIENT", 2, "ROUNDED")
    local rings = assert(partyMember._msufRGFTargetEdgeStack, "a rounded frame has no soft gradient")
    assert(rings._msufCount == 4 and rings[4]:IsShown() and highlightHost:IsShown(), "rounded soft gradient has the wrong rings")
    assert(not glow.up:IsShown() and not highlight:IsShown(), "a rounded frame kept the square highlight")
    local function Alpha(i) return (select(4, rings[i]:GetVertexColor())) end
    assert(Alpha(1) == 1 and Alpha(2) == .75 and Alpha(4) == .25, "rounded soft gradient does not fade outward")
    selectedPartyTarget = "none"
    h:Event("PLAYER_TARGET_CHANGED")
    assert(not highlightHost:IsShown(), "clearing the target left the soft gradient visible")
    selectedPartyTarget = "party1"
    h:Event("PLAYER_TARGET_CHANGED")
    assert(highlightHost:IsShown(), "selecting the member again did not show the soft gradient")
    SetStyle("BORDER", 2, "ROUNDED")
    assert(rings._msufCount == 2 and rings[1]:IsShown() and Alpha(2) == 1, "the rounded solid border kept the fade")
    SetStyle("GRADIENT", 2)
    assert(not rings[1]:IsShown() and glow.up:IsShown() and highlightHost:IsShown(), "a square frame kept the rounded soft gradient")
    SetStyle("unknown", 5)
    assert(highlight:IsShown() and highlight:GetHeight() == 5 and not glow.up:IsShown(), "an unknown style is not the solid border")
    party.targetIndicatorStyle = nil
end
selectedPartyTarget = "none"
h:Event("PLAYER_TARGET_CHANGED")
selectedPartyTarget = nil
assert(not highlight:IsShown(), "clearing the target left the highlight visible")
if h.core.Client.IsRetail then
    local host = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    local scene = GF.NewPreviewScene(host)
    scene:Activate()
    for _, kind in ipairs({ "party", "raid" }) do
        local cell = scene:Group(kind)
        cell:Show(2, { immediate = true })
        local sample = assert(cell:Frames()[1])
        local other = assert(cell:Frames()[2])
        assert(not other._msufGFTargetHighlightHost and not other.MSUFGFTargetEdges,
            "non-target sample allocated a target highlight")
        local sampleHighlight = assert(sample.MSUFGFTargetEdges.top)
        local sampleLayer = kind == "party" and 4 or 0
        local sampleSize = kind == "party" and 5 or 2
        assert(sampleHighlight:IsShown() and sampleHighlight:GetHeight() == sampleSize, "preview target highlight thickness mismatch")
        assert(sampleHighlight:GetParent():GetFrameLevel() == UF.Layers.FrameElementLevel(sample, sampleLayer, 0,
            UF.Layers.GROUP_TARGET_HIGHLIGHT_DETAIL), "preview target highlight layer mismatch")
        local first = 1595.49990177
        local scale = 1.64 * 768 / 1440
        local zoom = 1
        sample.GetEffectiveScale = function() return scale * zoom end
        sample.GetRect = function()
            local step = 768 / 1440 / (scale * zoom)
            return first * step, 40 * step, 111, 16
        end
        for _, nextZoom in ipairs({ 1, 4, .85 }) do
            zoom = nextZoom
            cell:Configure({ scale = zoom })
            cell:Show(1, { immediate = true })
            local overlay = sample.MSUFBorderOverlay
            local _, relative, _, dx = overlay:GetPoint(1)
            local step = 768 / 1440 / (scale * zoom)
            assert(relative == sample and math.abs(first + dx / step - math.floor(first + .5)) < .00001,
                kind .. " cached preview kept stale placement")
            local width = GF.GetConf(kind).barOutlineThickness
            local pixels = math.max(1, math.floor(math.floor(width * 1.64 + .5) * zoom + .5))
            assert(math.abs(overlay._msufBorderBands[width] / step - pixels) < .00001, kind .. " zoom changed the live band")
            -- The bars must share the snapped inner edge, not the fractional cell rect.
            CheckBarOwner(sample, overlay, kind .. " preview")
            first = first + .35
        end
        local bar, moves = sample.hpBar, 0
        local setPoint = rawget(bar, "SetPoint")
        local place = bar.SetPoint
        bar.SetPoint = function(...) moves = moves + 1; return place(...) end
        cell:Show(1, { immediate = true })
        bar.SetPoint = setPoint
        assert(moves == 0, kind .. " unchanged preview rebuild re-anchored HP")
        CheckBarOwner(sample, sample.MSUFBorderOverlay, kind .. " preview")
    end
    scene:Deactivate()

    -- The master switch retires the last slanted surface without a reload. The
    -- bulk pass never sees a pooled isolated preview, so its reuse must release
    -- the old masks and square-edge suppression and re-seat HP/Power.
    local applyRounded = h.core.PublicGlobals.MSUF_ApplyRoundedUnitframes
    local shapeRoot = GF.NewPreviewScene(host)
    shapeRoot:Activate()
    local shapeCell = shapeRoot:Group("party")
    local function ShowShape(slanted)
        db.bars.slantedBarsEnabled = slanted
        GF.InvalidateCompiledSpecs("party")
        applyRounded()
        shapeCell:Show(1, { immediate = true })
        return assert(shapeCell:Frames()[1], "shape preview missing")
    end
    local shaped = ShowShape(true)
    assert(not shaped._msufRGF_MaskedTextures and not shaped._msufRUFModernBorderSuppressed, "square preview took a shape")
    local squareEdgeShown = shaped.MSUFBorderEdges.top:IsShown()
    party.frameBarShape = "SLANTED"
    assert(ShowShape(true) == shaped, "shape preview was not reused")
    assert(shaped._msufRGF_MaskedTextures and shaped._msufRUFModernBorderSuppressed == true,
        "slanted preview did not adopt the shape")
    local slantedHighlight = assert(shaped._msufRGFTargetEdge, "slanted preview lost target highlight")
    assert(slantedHighlight:IsShown() and shaped._msufRGFTargetEdgeStack._msufCount == 5, "slanted highlight thickness mismatch")
    assert(slantedHighlight:GetParent() == shaped._msufGFTargetHighlightHost, "slanted highlight bypassed the configured layer")
    shapeCell:Hide()
    assert(shaped._msufGFPreviewPooled == true, "hidden shape preview was not pooled")
    assert(ShowShape(false) == shaped, "pooled shape preview was not reacquired")
    assert(h.core.Optional("MSUF_RoundedUF_OnGroupFrameApplied") == nil, "rounded group hook did not retire")
    assert(shaped._msufRGF_MaskedTextures == nil, "reused preview kept slanted masks")
    assert(shaped._msufRUFModernBorderSuppressed == nil and shaped.MSUFBorderEdges.top:IsShown() == squareEdgeShown,
        "reused preview kept its square outline suppressed")
    CheckBarOwner(shaped, shaped.MSUFBorderOverlay, "released shape preview")
    shapeRoot:Deactivate()
    party.frameBarShape, db.bars.slantedBarsEnabled = nil, nil
    GF.InvalidateCompiledSpecs("party")
    applyRounded()

    local boss =h.env.CreateFrame("Button", nil, h.env.UIParent)
    boss.MSUFUnitKey = "boss1"
    boss:SetSize(111, 16)
    boss.left, boss.bottom = 75.2, 20.3
    UF.AttachFrame(boss, { scope = "single" })
    local bossSpec = UF.Config.GetSpec("boss1")
    assert(UF.ApplySpec(boss, bossSpec, nil, { Health = true, Power = true, Borders = true }))
    assert(boss._msufBossPhysicalGeometryApplied, "boss physical bar layout did not run")
    local pixel = 768 / 1440 / boss:GetEffectiveScale()
    local scale = boss:GetEffectiveScale()
    boss.hpBar.GetEffectiveScale = function() return scale end
    boss.hpBar.GetRect = function() return 75.6, 25.1, 110.5, 10.9 end
    local embedded = boss.targetPowerBar and bossSpec.power.enabled and not bossSpec.power.detached
        and bossSpec.power.embed ~= false and not boss._msufPowerResourceMissing
    if embedded then
        boss.targetPowerBar.GetEffectiveScale = function() return scale end
        boss.targetPowerBar.GetRect = function() return 75.6, 20.8, 110.5, 4.3 end
    end
    UF.elements.Borders.RefreshPixelGeometry(boss)
    local _, a, _, x, y = boss.MSUFBorderOverlay:GetPoint(1)
    local _, z, _, dx, dy = boss.MSUFBorderOverlay:GetPoint(2)
    local function Match(v, expected)
        return math.abs(v / pixel - math.floor(expected / pixel + .5)) < .00001
    end
    assert(a == boss and z == boss and Match(75.2 + x, 75.6) and Match(186.2 + dx, 186.1)
        and Match(20.3 + y, embedded and 20.8 or 25.1) and Match(36.3 + dy, 36), "boss outline missed the resolved bars")
    local bounds = assert(UF.GetNormalOutlineBounds(boss))
    local band = boss.MSUFBorderOverlay._msufNormalOutset
    assert(Match(75.2 + bounds.leftOffset + band, 75.6)
        and Match(186.2 + bounds.rightOffset - band, 186.1)
        and Match(20.3 + bounds.bottomOffset + band, embedded and 20.8 or 25.1),
        "boss attachments ignored the painted bars")
    CheckOutlineAnchors(boss, boss._msufBorderThickness)

    db.target.barOutlineTexture = "BORDER:BLIZZARD"
    UF.RefreshBorders("target")
    assert(target.MSUFSpec.border.textureMode == h.core.BorderStyles.FRAME_BORDER, "target True Outline did not apply")
    CheckTexturedOutline(target)

    party.barOutlineTexture = "BORDER:BLIZZARD"
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshVisuals("party", GF.DIRTY_BORDER)
    assert(partyMember.MSUFSpec.border.textureMode == h.core.BorderStyles.FRAME_BORDER, "party True Outline did not apply")
    CheckTexturedOutline(partyMember)
end

-- The frame wears one outline: a shaped style takes the place of the four plain edges, which are back
-- as soon as the plain outline is picked again. The aggro border is drawn with the same edges.
for _, style in ipairs({ "", "BORDER:GLOW", "" }) do
    db.target.barOutlineTexture, party.barOutlineTexture = style, style
    UF.RefreshBorders("target")
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshVisuals("party", GF.DIRTY_BORDER)
    for _, aggro in ipairs({ false, true, false }) do
        threat = aggro and 3 or 0
        Event(target, "UNIT_THREAT_SITUATION_UPDATE")
        renderThreat(partyMember, "UNIT_THREAT_SITUATION_UPDATE", "party1", aggro)
        for _, frame in ipairs({ target, partyMember }) do
            local edges, pieces = 0, 0
            for _, edge in pairs(frame.MSUFBorderEdges) do if edge:IsShown() then edges = edges + 1 end end
            for i = 1, 8 do if frame.MSUFBorderTexturePieces[i]:IsShown() then pieces = pieces + 1 end end
            assert(edges == (style == "" and 4 or 0) and pieces == (style == "" and 0 or 8),
                ("%s with the %s outline%s shows %d of 4 plain edges and %d of 8 shaped pieces"):format(frame.MSUFUnitKey,
                    style == "" and "plain" or "shaped", aggro and " and aggro" or "", edges, pieces))
        end
    end
end

-- A mode-only edit must reposition the same strip set without changing its
-- thickness or color. Shared and explicit false must remain distinct.
local function CheckInsideCorner(frame, inside)
    local piece = assert(frame.MSUFBorderTexturePieces[1])
    local _, anchor, _, x, y = piece:GetPoint(1)
    assert(anchor == (h.core.Client.IsRetail and frame.MSUFBorderOverlay or frame))
    assert(inside and x == 0 and y == 0 or not inside and x < 0 and y > 0,
        "outline corner did not follow inside placement")
    return piece
end

target:SetSize(180, 40)
db.target.barOutlineTexture = "BORDER:DIALOG"
db.target.barOutlineInside = nil
db.bars.barOutlineInside = nil
UF.RefreshBorders("target")
local corner = CheckInsideCorner(target, false)
db.bars.barOutlineInside = true
UF.RefreshBorders("target")
assert(target.MSUFSpec.border.textureInside == true, "target ignored the shared outline placement")
assert(CheckInsideCorner(target, true) == corner, "placement edit allocated a different corner")
if h.core.Client.IsRetail then
    local overlay = target.MSUFBorderOverlay
    assert(overlay._msufNormalOutset == 0 and overlay._msufRuntimeNormalOutset == 0,
        "inside outline exported an outside footprint")
    physicalHeight = 2160
    UF.elements.Borders.RefreshPixelGeometry(target)
    CheckInsideCorner(target, true)
end
target:SetHeight(13)
UF.RefreshBorders("target")
local fitted = assert(target._msufBorderAppliedEdge)
assert(fitted == 6.5, "short frame did not fit the outline corners")
CheckInsideCorner(target, true)
if h.core.Client.IsRetail then
    local _, _, _, innerX = corner:GetPoint(2)
    local step = target.MSUFBorderOverlay._msufBorderPixel
    assert(math.abs(innerX / step - math.floor(innerX / step + .5)) < .00001,
        "fitted outline corners lost native pixel alignment")
end
target:SetHeight(40)

party.barOutlineTexture, party.barOutlineInside = "BORDER:DIALOG", nil
GF.InvalidateCompiledSpecs("party")
GF.RefreshVisuals("party", GF.DIRTY_BORDER)
assert(partyMember.MSUFSpec.border.textureInside == true, "party ignored the shared outline placement")
CheckInsideCorner(partyMember, true)
local insideScene = GF.NewPreviewScene(h.env.CreateFrame("Frame", nil, h.env.UIParent))
insideScene:Activate()
local insideCell = insideScene:Group("party")
insideCell:Show(1, { immediate = true })
local insidePreview = assert(insideCell:Frames()[1], "party outline preview missing")
CheckInsideCorner(insidePreview, true)

local applyShapes = h.core.PublicGlobals.MSUF_ApplyRoundedUnitframes
local function CheckShapedOutline(shape, enabled, point)
    party.frameBarShape, db.bars[enabled] = shape, true
    GF.InvalidateCompiledSpecs("party")
    applyShapes()
    insideCell:Show(1, { immediate = true })
    local preview = assert(insideCell:Frames()[1])
    local pool = assert(preview._msufRoundedBorderStyledRings, "shaped outline was not prepared")
    local pieces = assert(pool._msufArtShown, "shaped outline art was not painted")
    local actual, _, _, x, y = pieces[1]:GetPoint(1)
    assert(actual == point and x >= 0 and y <= 0 and pieces._msufArtInside == true,
        "shaped outline did not move inside")
    db.bars[enabled] = nil
end
CheckShapedOutline("ROUNDED", "roundedFramesEnabled", "TOPLEFT")
CheckShapedOutline("SLANTED", "slantedBarsEnabled", "CENTER")
insideScene:Deactivate()

db.target.barOutlineInside = false
UF.RefreshBorders("target")
assert(not target.MSUFSpec.border.textureInside, "explicit false did not override shared inside placement")
CheckInsideCorner(target, false)

db.target.barOutlineInside, db.target.barOutlineTexture = true, ""
UF.RefreshBorders("target")
assert(not target.MSUFSpec.border.textureInside, "solid outlines accepted edge-file placement")

if flavor == "Mainline" then
    db.bars.roundedFramesEnabled, db.target.frameBarShape = true, "ROUNDED"
    applyShapes()
    UF.RefreshBorders("target")
    assert(target._msufRUFModernBorderSuppressed and not target.MSUFBorderEdges.top:IsShown())
    local refreshSquare = h.core.PublicGlobals.MSUF_RefreshSquareFrameBorderVisual
    local paints = 0
    h:EnterCombat()
    debug.sethook(function()
        if debug.getinfo(2, "f").func == refreshSquare then paints = paints + 1 end
    end, "c")
    for i = 1, 16 do
        threat = i % 2 == 0 and 0 or 2
        Event(target, "UNIT_THREAT_SITUATION_UPDATE")
        assert(UF.GetActiveBorderVisual(target).source == (threat == 0 and "normal" or "aggro"))
        assert(not target.MSUFBorderEdges.top:IsShown(), "square edge leaked into rounded highlight")
    end
    debug.sethook()
    h:LeaveCombat()
    print(("rounded threat changes=16 square ownership repaints=%d"):format(paints))
    if arg[3] ~= "measure" then assert(paints == 0, "steady rounded ownership repainted the square edges") end
    db.target.frameBarShape = "SQUARE"
    applyShapes()
    UF.RefreshBorders("target")
    assert(not target._msufRUFModernBorderSuppressed and target.MSUFBorderEdges.top:IsShown(),
        "returning to square style did not restore the current outline")
end

do
    local setPurgePreview = h.core.Require("MSUF_SetPurgeBorderTestMode", "purge border preview contract")
    setPurgePreview(true, "shared")
    local expected = { target = true, focus = true, targettarget = false, pettarget = false }
    for unit, shouldShow in pairs(expected) do
        if h.core.Client.SupportsUnit(unit) then
            local frame = h.env.CreateFrame("Button", nil, h.env.UIParent)
            frame.MSUFUnitKey = unit
            assert(UF.ApplySpec(frame, UF.Config.RefreshUnit(unit), nil, { Borders = true }),
                unit .. ": purge preview spec failed")
            local visual = UF.GetActiveBorderVisual(frame)
            assert((visual and visual.source == "purge") == shouldShow,
                unit .. ": purge preview did not match the live supported units")
        end
    end
    setPurgePreview(false, "shared")
end

-- A hidden outline leaves the highlight on its minimum thickness; the shaped rings draw it like the square edges do.
do
    local bars, general, raid = db.bars, db.general, GF.GetConf("raid")
    bars.barOutlineThickness, bars.barOutlineTexture = 0, nil
    for _, conf in ipairs({ bars, general, db.target, raid }) do conf.highlightBorderThickness, conf.hlAggroSize = nil, nil end
    db.target.barOutlineThickness, db.target.barOutlineTexture, db.target.barOutlineInside = nil, nil, nil
    raid.barOutlineThickness, raid.barOutlineTexture, raid.aggroOutlineMode, raid.hlOverride = nil, nil, 1, true
    h:SetRaid(2)
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    local member = assert(GF.FrameForUnit("raid1"), "missing raid frame")
    local function Ring(frame) return frame._msufRoundedBorderEdge and frame._msufRoundedBorderEdge:IsShown() == true end
    local function Square(frame) return frame.MSUFBorderEdges.top:IsShown() == true end
    for shape, switch in pairs({ ROUNDED = "roundedFramesEnabled", SLANTED = "slantedBarsEnabled" }) do
        bars[switch], db.target.frameBarShape, raid.frameBarShape, threat = true, shape, shape, 0
        applyShapes()
        UF.RefreshBorders("target")
        GF.InvalidateCompiledSpecs("raid")
        GF.RefreshVisuals("raid", GF.DIRTY_ALL)
        h:RunTimers()
        for _, frame in ipairs({ target, member }) do
            local name = shape .. " " .. frame.MSUFUnitKey
            assert(frame.MSUFSpec.border.thickness == 0 and not Ring(frame) and not Square(frame), name .. " drew a hidden outline")
            for _, fight in ipairs({ false, true }) do
                if fight then h:EnterCombat() end
                threat = 3
                UF.elements.Borders.SelectEventUpdate(frame, frame.MSUFSpec, "UNIT_THREAT_SITUATION_UPDATE", UF.elements.Borders.Update)(
                    frame, "UNIT_THREAT_SITUATION_UPDATE", frame.MSUFUnitKey, true)
                assert(frame._msufBorderVisualSource == "aggro" and Ring(frame) and not Square(frame),
                    name .. " lost the aggro highlight" .. (fight and " in combat" or ""))
                threat = 0
                UF.elements.Borders.Update(frame, "UNIT_THREAT_SITUATION_UPDATE", frame.MSUFUnitKey)
                assert(not Ring(frame) and not Square(frame), name .. " kept the aggro highlight")
                if frame.MSUFSpec.border.dispel == true then
                    frame._msufA3DispelActive = true
                    frame._msufA3DispelR, frame._msufA3DispelG, frame._msufA3DispelB =
                        Secrets.New("number"), Secrets.New("number"), Secrets.New("number")
                    UF.elements.Borders.Update(frame, "MSUF_A3_DISPEL_SENSOR", frame.MSUFUnitKey)
                    assert(Ring(frame), name .. " lost the dispel highlight with a restricted color")
                    frame._msufA3DispelActive = nil
                    frame._msufA3DispelR, frame._msufA3DispelG, frame._msufA3DispelB = nil, nil, nil
                    UF.elements.Borders.Update(frame, "MSUF_A3_DISPEL_SENSOR", frame.MSUFUnitKey)
                end
                if fight then h:LeaveCombat() end
            end
        end
        -- A frame first built in combat has no prepared ring: its square edges carry the highlight until combat ends.
        h:EnterCombat()
        threat = 3
        local late = h.env.CreateFrame("Button", nil, h.env.UIParent)
        late.MSUFUnitKey = "target"
        assert(UF.ApplySpec(late, target.MSUFSpec, nil, { Borders = true }))
        assert(Ring(late) or Square(late), shape .. " frame built in combat shows no highlight")
        h:LeaveCombat()
        threat = 0
        bars[switch], db.target.frameBarShape, raid.frameBarShape = nil, nil, nil
    end
end

print("frame_outline_class_color_smoke: ok " .. flavor)
