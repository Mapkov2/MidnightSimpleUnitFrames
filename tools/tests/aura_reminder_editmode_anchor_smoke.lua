-- A fixed reminder's first preview icon stays at its configured anchor even
-- when the reminder grows from a different corner.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor)
h:RunDeferred()
local core, A3 = h.core, h.core.MSUF_Auras3
local auras = A3.EnsureDB()
auras.enabled, auras.showPlayer = true, true
local item = A3.MenuModel.CustomContainer("player", 1, true)
item.enabled = true
item.spellIDs = "17, 18, 19, 20, 21"
item.placed.reminderEnabled = true
item.placed.anchor, item.placed.growth = "BOTTOMRIGHT", "RIGHTUP"
item.placed.x, item.placed.y = 11, -9
item.placed.size, item.placed.spacing = 26, 2
item.placed.max, item.placed.perRow = 8, 4
item.placed.stylePadding = 8
local frame = h.env.CreateFrame("Frame", "MSUF_player", h.env.UIParent)
frame:SetSize(200, 100)
frame.MSUFUnitKey, frame.MSUFSpec = "player", { width = 200, height = 100 }
h.env.MSUF_player = frame
core.ExportPublic("MSUF_UnitEditModeActive", true)
core.ExportPublic("MSUF_UnitPreviewActive", true)
h.env.MSUF_UnitEditModeActive, h.env.MSUF_UnitPreviewActive = true, true
A3.InvalidateUnitRuntimeConfig("player")
A3.EditMode.RefreshUnit("player")
local byUnit = assert(A3.EditMode.groups and A3.EditMode.groups.player, "missing Player reminder preview")
local group = assert(byUnit.custom1, "missing Player Custom 1 preview")
local function GrowthCorner(growth)
    local corners = { RIGHTDOWN = "TOPLEFT", RIGHTUP = "BOTTOMLEFT", LEFTDOWN = "TOPRIGHT", LEFTUP = "BOTTOMRIGHT",
        UP = "BOTTOMLEFT", DOWN = "TOPLEFT", RIGHT = "TOPLEFT", LEFT = "TOPRIGHT" }
    return assert(corners[growth], "unknown test growth " .. growth)
end
local function CheckCase(anchor, growth, perRow)
    item.placed.anchor, item.placed.growth, item.placed.perRow = anchor, growth, perRow
    A3.InvalidateUnitRuntimeConfig("player")
    A3.EditMode.RefreshUnit("player")
    local savedLane = assert(group._msufA3ReminderPreviewLane, "reminder geometry was not retained for later drag refreshes")
    assert(savedLane.anchor == anchor and savedLane.initialAnchor == GrowthCorner(growth)
        and savedLane.size == 26 and savedLane.iconH == 26,
        "a later aura lane refresh overwrote the reminder's saved geometry")
    local icon = assert(group._icons and group._icons[1], "missing first reminder preview icon")
    local point, relative, relativePoint = icon:GetPoint(1)
    local growthCorner = GrowthCorner(growth)
    assert(point == growthCorner and relative == (group.Body or group) and relativePoint == growthCorner,
        ("first reminder icon used %s/%s instead of growth corner %s"):format(tostring(point), tostring(relativePoint), growthCorner))
    local groupPoint, groupRelative, _, groupX, groupY = group:GetPoint(1)
    assert(groupPoint == "BOTTOMLEFT" and groupRelative == frame, "reminder outline no longer tracks the unit frame")
    local frameBaseX, frameBaseY = A3.AnchorOffset(anchor, frame:GetWidth(), frame:GetHeight())
    local cfgIconX, cfgIconY = A3.AnchorOffset(anchor, icon:GetWidth(), icon:GetHeight())
    local bodyX, bodyY = A3.AnchorOffset(growthCorner, group.Body:GetWidth(), group.Body:GetHeight())
    local iconX, iconY = A3.AnchorOffset(growthCorner, icon:GetWidth(), icon:GetHeight())
    local _, _, _, slotX, slotY = icon:GetPoint(1)
    assert(math.abs(groupX + bodyX + slotX - iconX - (frameBaseX + item.placed.x - cfgIconX)) < 1e-5
        and math.abs(groupY + bodyY + slotY - iconY - (frameBaseY + item.placed.y - cfgIconY)) < 1e-5,
        "reminder slot 1 moved from its configured unit-frame anchor")
    for i = 1, 5 do
        local cell = assert(group._icons[i], "missing fixed reminder cell " .. i)
        local _, cellParent, _, cellX, cellY = cell:GetPoint(1)
        local anchorX, anchorY = A3.AnchorOffset(growthCorner, cell:GetWidth(), cell:GetHeight())
        local left, bottom = bodyX + cellX - anchorX, bodyY + cellY - anchorY
        assert(cellParent == (group.Body or group)
            and left >= -1e-5 and bottom >= -1e-5
            and left + cell:GetWidth() <= group.Body:GetWidth() + 1e-5
            and bottom + cell:GetHeight() <= group.Body:GetHeight() + 1e-5,
            "a fixed reminder cell escaped the outline/drag surface")
    end
    local expectedWidth = (growth == "UP" or growth == "DOWN") and 26 or 82
    local expectedHeight = (growth == "UP" or growth == "DOWN") and 138 or 54
    assert(group.Body:GetWidth() == expectedWidth and group.Body:GetHeight() == expectedHeight,
        ("reminder hitbox was %sx%s, expected %sx%s"):format(group.Body:GetWidth(), group.Body:GetHeight(), expectedWidth, expectedHeight))
    assert(group:GetWidth() == expectedWidth and group:GetHeight() == expectedHeight + 18,
        "reminder outline/drag surface does not cover its fixed-slot grid")
    assert(group:IsShown(), "fixed reminder preview was hidden")
end
for _, anchor in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }) do
    for _, growth in ipairs({ "RIGHTDOWN", "RIGHTUP", "LEFTDOWN", "LEFTUP", "UP", "DOWN" }) do
        CheckCase(anchor, growth, 3)
    end
end
CheckCase("BOTTOMRIGHT", "RIGHTUP", 3)
local _, _, _, bottomRightX = group:GetPoint(1)
CheckCase("CENTER", "UP", 3)
local _, _, _, centerUpX = group:GetPoint(1)
CheckCase("BOTTOMLEFT", "RIGHTDOWN", 3)
local _, _, _, bottomLeftX = group:GetPoint(1)
assert(math.abs(bottomRightX - 185) < 1e-5 and math.abs(centerUpX - 98) < 1e-5 and math.abs(bottomLeftX - 11) < 1e-5,
    "fixed reminder preview missed the concrete 200x100 anchor geometry")
print("aura_reminder_editmode_anchor_smoke " .. flavor .. ": PASS")
