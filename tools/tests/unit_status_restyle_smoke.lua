-- Unit frame status art follows its settings through the real config refresh and unit apply.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local role
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { beforeBoot = function(world)
    world.env.UnitIsPlayer = function() return true end
    world.env.UnitIsGroupLeader = function() return role == "leader" end
    world.env.UnitIsGroupAssistant = function() return role == "assist" end
end })
local UF, conf = h.UF, h.env.MSUF_DB.player

local function Apply(changes)
    for key, value in pairs(changes) do conf[key] = value end
    UF.Config.Refresh()
    assert(UF.Apply("player"), flavor .. ": the player frame did not apply")
    h:RunTimers()
    return UF.frames.player
end

-- The round badge sits centered behind the level number wherever the number goes, on the number's own layer.
local function CheckBadge(frame, place)
    local number = frame.levelText
    assert(number:IsShown() and frame.levelBackdrop:IsShown(), flavor .. ": no badge " .. place)
    for _, field in ipairs({ "levelBackdrop", "levelBackdropRing" }) do
        local region = frame[field]
        if region then
            local point, relative, relativePoint, x, y = region:GetPoint(1)
            assert(region:GetNumPoints() == 1 and point == "CENTER" and relative == number and relativePoint == "CENTER"
                and x == 0 and y == 0, flavor .. ": " .. field .. " is off the level number " .. place)
            assert(region:GetParent() == number:GetParent(), flavor .. ": " .. field .. " is not on the number's layer " .. place)
        end
    end
end
-- Without the native atlas every client but Forever draws the disc and a ring of its own.
h.env.C_Texture = { GetAtlasInfo = function() end }
local frame = Apply({ showName = true, showLevelIndicator = true, levelIndicatorForeverBadge = true,
    levelIndicatorAnchor = "NAMERIGHT" })
CheckBadge(frame, "beside the name")
local _, before = frame.levelText:GetPoint(1)
frame._msufNameInlineClip, frame._msufNameCenterClipOverflow = h.env.CreateFrame("Frame"), true
h.core.UFStatusRuntime.RefreshNameRelativeAnchors(frame)
local _, after = frame.levelText:GetPoint(1)
assert(after ~= before, flavor .. ": the number did not move to the long name's edge")
CheckBadge(frame, "beside a long name")
frame._msufNameInlineClip, frame._msufNameCenterClipOverflow = nil, nil
frame = Apply({ showName = false, showLevelIndicator = true, levelIndicatorAnchor = "NAMERIGHT" })
local point, relative, relativePoint = frame.levelText:GetPoint(1)
assert(point == "RIGHT" and relative == frame and relativePoint == "RIGHT",
    flavor .. ": level stayed attached to the hidden name instead of the frame edge")
CheckBadge(Apply({ levelIndicatorAnchor = "TOPLEFT", levelIndicatorOffsetX = 9, levelIndicatorLayer = 3 }), "in a corner on another layer")
CheckBadge(Apply({ levelIndicatorLayer = 15 }), "on a higher layer")
assert((frame.levelBackdropRing ~= nil) == (flavor ~= "Forever"), flavor .. ": wrong badge art")
frame = Apply({ nameFontSize = 18, levelIndicatorSize = 14, showLevelIndicator = true })
local _, currentSize = frame.levelText:GetFont()
assert(currentSize == 14, flavor .. ": level text followed the 18-point name instead of its own 14-point setting")
frame = Apply({ nameFontSize = 20, levelIndicatorSize = 14 })
local _, changedSize = frame.levelText:GetFont()
assert(changedSize == 14, flavor .. ": a later name-size change overwrote level text size")

-- A shown leader or assistant icon takes the other art as soon as only the Midnight switch changes.
for _, shown in ipairs({ "leader", "assist" }) do
    role = shown
    for _, midnight in ipairs({ false, true, false }) do
        local icon = Apply({ showLeaderIcon = true, leaderIconStyle = "DIAMONDS", assistIconStyle = "DIAMONDS",
            statusIconsUseMidnightStyle = midnight })[shown .. "Icon"]
        local texture = tostring(icon:GetTexture())
        assert(icon:IsShown() and texture:find("Diamonds", 1, true) and (texture:find("_midnight", 1, true) ~= nil) == midnight,
            flavor .. ": Midnight style " .. tostring(midnight) .. " left the " .. shown .. " icon at " .. texture)
    end
end

print("unit status restyle passed (" .. flavor .. ")")
