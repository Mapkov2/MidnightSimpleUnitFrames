-- Unit frame status art follows its settings through the real config refresh and unit apply.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local role, pvp, class
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { beforeBoot = function(world)
    world.env.UnitExists = function(unit) return unit == "player" or unit == "target" and class ~= nil end
    world.env.UnitIsPlayer = function(unit) return unit ~= "target" end
    world.env.UnitIsPVP = function(unit) return unit == "player" and pvp ~= nil end
    world.env.UnitIsPVPFreeForAll = function() return pvp == "FFA" end
    world.env.UnitFactionGroup = function() return pvp == "FFA" and "Horde" or pvp or "Alliance" end
    world.env.C_PvP = { IsWarModeActive = function() return pvp ~= nil end, IsWarModeDesired = function() return pvp ~= nil end }
    world.env.UnitClassification = function() return class end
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
local PVP = "UI-HUD-UnitFrame-Player-PVP-%sIcon"
local STAR = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star"
local hasPVP, hasStar = flavor ~= "Vanilla", flavor == "Mainline" or flavor == "Forever"
h.env.C_Texture = { GetAtlasInfo = function(name)
    if name == STAR then return hasStar and {} or nil end
    return hasPVP and name:find("UI-HUD-UnitFrame-Player-PVP-", 1, true) and {} or nil
end }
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

-- An icon whose atlas the client lacks comes from the client's own art.
frame = Apply({ showPvpIndicator = true })
for _, kind in ipairs({ "Horde", "Alliance", "FFA" }) do
    pvp = kind
    UF.RefreshPVPIndicatorContext(nil, true)
    local icon, atlas = frame.pvpIndicatorIcon, hasPVP and PVP:format(kind) or nil
    assert(icon:IsShown() and icon:GetAtlas() == atlas
        and (atlas or icon:GetTexture() == "Interface\\TargetingFrame\\UI-PVP-" .. kind),
        flavor .. ": the PvP icon for " .. kind .. " drew " .. tostring(icon:GetAtlas()) .. " / " .. tostring(icon:GetTexture()))
    assert(h.core.GF.GetStatusIconTexture("BLIZZARD", "pvp", kind) == "Interface\\TargetingFrame\\UI-PVP-" .. kind,
        flavor .. ": group frames show another picture for " .. kind)
end
assert(UF.Apply("target"), flavor .. ": the target frame did not apply")
for state, atlas in pairs({ elite = "nameplates-icon-elite-gold", rareelite = "nameplates-icon-elite-silver",
    rare = hasStar and STAR or "nameplates-icon-elite-silver" }) do
    class = state
    local target = UF.frames.target
    h.core.UFStatusRuntime.UpdateElite(target, target.MSUFSpec.status)
    assert(target.eliteIcon:IsShown() and target.eliteIcon:GetAtlas() == atlas,
        flavor .. ": the " .. state .. " icon drew " .. tostring(target.eliteIcon:GetAtlas()))
end

print("unit status restyle passed (" .. flavor .. ")")
