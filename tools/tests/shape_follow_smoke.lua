-- Square class resource pips, castbar icons and portraits follow the shape of
-- the bar they belong to; the shapes a user picked stay.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    MenuWorld.InstallNativeUnitInputs(harness.world)
    local env = harness.env
    local power = env.Enum.PowerType
    env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    env.C_SpecializationInfo.GetSpecialization = function() return 2 end
    env.UnitPowerType = function() return power.Energy, "ENERGY" end
    env.UnitPowerMax = function(_, kind) return kind == power.ComboPoints and 5 or 100 end
    env.GetPhysicalScreenSize = function() return 1920, 1080 end
end })
local core = h.core
local Surface, Kit = core.RoundedSurface, core.RoundedSurfaceKit
local profile = h.UF.Config.GetDB()
local bars = profile.bars
local sampleBars = { showClassPower = true, classPowerHeight = 10, classPowerWidthMode = "custom",
    classPowerWidth = 200, classPowerGap = 2, classPowerTickWidth = 1, classPowerShape = "BAR", classPowerOutline = 1 }
local scene = {
    root = { parent = h.env.UIParent },
    opts = { scale = 1, sample = { class = "ROGUE", spec = 1, maximum = 5, bars = sampleBars } },
}
local surface = assert(core.UF.PreviewSurfaces.ClassPower)
scene.frame = surface.Create(scene)
local cp = scene.CP
local container = cp.container

local function Paint(shape, rounded, slanted, direction)
    sampleBars.classPowerShape, bars.classPowerShape = shape, shape
    bars.roundedClassResources, bars.slantedClassResources = rounded, slanted
    bars.roundedFramesEnabled, bars.slantedBarsEnabled = rounded or nil, slanted or nil
    profile.player.slantedBarDirection = direction
    Kit.UpdateSlantedBarState()
    surface.Paint(scene)
    assert(cp.currentMax == 5, "expected five combo point pips")
end

local function MaskOf(tex, lead)
    local key = lead and "_msufRCPLeadMask" or "_msufRCPMask"
    local masked = container[key == "_msufRCPMask" and "_msufRCPMaskedTextures" or "_msufRCPLeadMaskedTextures"]
    if not (masked and masked[tex]) then return nil end
    return container[key .. "AnchorByOwner"][tex], container[key .. "PathByOwner"][tex]
end

local function TickAlpha() return cp.ticks[1]:GetAlpha() end

-- Rounded: every pip wears the rounded mask on its own rect; ticks give way to the gaps.
Paint("BAR", true, false)
local roundedPath = Kit.CurrentRoundedMedia()
for i = 1, 5 do
    local bar = cp.bars[i]
    for _, tex in ipairs({ bar:GetStatusBarTexture(), bar._bg }) do
        local anchor, path = MaskOf(tex)
        assert(anchor == bar and path == roundedPath, "rounded pip " .. i .. " lacks its own rounded mask")
        assert(not MaskOf(tex, true), "rounded pip " .. i .. " has a slant cut")
    end
end
assert(MaskOf(cp.bgTex) == container, "the track lost the bar contour")
assert(TickAlpha() == 0, "straight ticks stayed over rounded pips")

-- Slanted, lean 1 (RIGHT_DOWN): each right end takes the bar end's slant, the
-- left edges of the inner pips run parallel to it, the bar's left end stays.
Paint("BAR", false, true, "RIGHT_DOWN")
local paths = Kit.SLANTED_MASK_PATHS
for i = 1, 5 do
    local bar = cp.bars[i]
    local fill = bar:GetStatusBarTexture()
    local anchor, path = MaskOf(fill)
    assert(anchor == bar._msufRCPFinishAnchor and path == paths.RIGHT_DOWN, "pip " .. i .. " lacks the end slant")
    assert(anchor:GetWidth() == cp.layoutWidth, "pip " .. i .. " slant is not the bar's angle")
    local leadAnchor, leadPath = MaskOf(fill, true)
    if i == 1 then
        assert(not leadAnchor, "the bar's straight left end got cut")
    else
        assert(leadAnchor == bar._msufRCPLeadAnchor and leadPath == paths.LEFT_UP, "pip " .. i .. " left edge not parallel")
    end
end
assert(TickAlpha() == 0, "straight ticks stayed over slanted pips")

-- Lean 2 on the left side (LEFT_DOWN): the cut moves to the left end and mirrors inside.
Paint("BAR", false, true, "LEFT_DOWN")
local _, firstLead = MaskOf(cp.bars[1]:GetStatusBarTexture(), true)
local _, lastEnd = MaskOf(cp.bars[5]:GetStatusBarTexture())
local _, innerEnd = MaskOf(cp.bars[2]:GetStatusBarTexture())
assert(firstLead == paths.LEFT_DOWN and lastEnd == nil and innerEnd == paths.RIGHT_UP, "LEFT_DOWN pips cut wrongly")

-- The user's own pip shape stays: no masks, the ticks come back.
Paint("CIRCLE", false, true, "RIGHT_DOWN")
assert(not MaskOf(cp.bars[2]:GetStatusBarTexture()) and not MaskOf(cp.bars[2]:GetStatusBarTexture(), true),
    "a picked pip shape was masked")
Paint("BAR", false, false)
assert(TickAlpha() == 1 and not MaskOf(cp.bars[3]._bg), "square pips kept a shape")

-- Slanted bars replace the rounded style and leave its Class resources tick saved: the pips stay square until the
-- rounded style is back.
Paint("BAR", true, false)
local function Shaped()
    Kit.UpdateSlantedBarState()
    surface.Paint(scene)
    return Surface.ClassResourceShape(), MaskOf(cp.bars[3]._bg)
end
local shape, anchor = Shaped()
assert(shape == "ROUNDED" and anchor == cp.bars[3], "rounded pips lost their mask")
core.FrameShapes.WriteSlanted(profile, true)
shape, anchor = Shaped()
assert(Kit.IsEnabled() and shape == nil and not anchor, "slanted frames rounded the square class resource")
core.FrameShapes.WriteRounded(bars, "roundedFramesEnabled", true)
shape, anchor = Shaped()
assert(shape == "ROUNDED" and anchor == cp.bars[3], "the saved Class resources tick was lost")
for _, key in ipairs(core.FrameShapes.ALL_KEYS) do profile[key].frameBarShape = nil end
Paint("BAR", false, false)

-- The Alternative Mana bar wears the Player power bar's shape: the frame's own, or the shared one while "Power bars" is on.
do
    local plate = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    plate:SetSize(200, 6)
    local bar = h.env.CreateFrame("StatusBar", nil, plate)
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local altMana = { container = plate, bar = bar, bgTex = plate:CreateTexture(nil, "BACKGROUND"),
        _border = h.env.CreateFrame("Frame", nil, plate) }
    local player, seen = { configKey = "player" }, {}
    local function Follows()
        Kit.UpdateSlantedBarState()
        local want = Kit.IsEnabled() and Kit.RoundedPowerBarsEnabled(player) and Kit.ResolveFrameStyle(player) or "SQUARE"
        local shaped = Surface.ApplyAltMana(altMana)
        local path = shaped and plate._msufRAMMaskPathByOwner[altMana.bgTex]
        local drawn = shaped and (path == paths.RIGHT_DOWN and "SLANTED" or path == Kit.CurrentRoundedMedia() and "ROUNDED") or "SQUARE"
        assert(drawn == want, ("alternative mana is %s beside a %s power bar: frame %s, rounded %s, power bars %s/%s"):format(drawn, want,
            tostring(profile.player.frameBarShape), tostring(bars.roundedFramesEnabled), tostring(bars.roundedPowerBars), tostring(bars.slantedPowerBars)))
        seen[drawn] = true
    end
    local SWITCHES = { "roundedFramesEnabled", "roundedUnitFrames", "roundedPowerBars", "slantedBarsEnabled", "slantedUnitFrames", "slantedPowerBars" }
    local saved = {}
    for _, key in ipairs(SWITCHES) do saved[key] = bars[key] end
    for _, own in ipairs({ false, "ROUNDED", "SLANTED", "SQUARE" }) do
        profile.player.frameBarShape = own or nil
        for state = 0, 2 ^ #SWITCHES - 1 do
            for index, key in ipairs(SWITCHES) do bars[key] = math.floor(state / 2 ^ (index - 1)) % 2 == 1 end
            Follows()
        end
    end
    assert(seen.ROUNDED and seen.SLANTED and seen.SQUARE, "a shape was not covered")
    for _, key in ipairs(SWITCHES) do bars[key] = saved[key] end
    profile.player.frameBarShape = nil
    Kit.UpdateSlantedBarState()
end

-- Icons and portraits: a square one follows the bar, a picked one stays.
local Shape = core.MSUF_Auras3.IconShape
for _, id in ipairs({ "SLANTED", "SLANTED_MIRROR" }) do
    if not Shape.MEDIA[id] then
        Shape.VALID[id], Shape.MEDIA[id] = true, { mask = "slant-mask-" .. id, test = true }
    end
end
local lean1, lean2 = Shape.MEDIA.SLANTED.mask, Shape.MEDIA.SLANTED_MIRROR.mask
profile.player.slantedBarDirection = "RIGHT_UP"
assert(Surface.FollowIconShape("RECTANGLE", "SLANTED", "player") == "SLANTED_MIRROR", "lean 2 icon")
profile.player.slantedBarDirection = "RIGHT_DOWN"
assert(Surface.FollowIconShape("RECTANGLE", "SLANTED", "player") == "SLANTED", "lean 1 icon")
assert(Surface.FollowIconShape("RECTANGLE", "ROUNDED", "player") == "ROUNDED", "rounded icon")
assert(Surface.FollowIconShape("CIRCLE", "SLANTED", "player") == "CIRCLE", "a picked icon shape changed")
assert(Surface.FollowIconShape("RECTANGLE", nil, "player") == "RECTANGLE", "square bar changed the icon")

bars.slantedBarsEnabled, bars.slantedUnitFrames = true, true
Kit.UpdateSlantedBarState()
local portraitFrame = { MSUFSpec = { portrait = { shape = "SQUARE" } }, _msufRUFDirectionConfig = { frameBarShape = "SLANTED",
    slantedBarDirection = "RIGHT_UP" } }
assert(Kit.PortraitMaskPath(portraitFrame) == lean2, "square portrait on a slanted frame is not cut")
portraitFrame._msufRUFDirectionConfig.slantedBarDirection = "LEFT_UP"
assert(Kit.PortraitMaskPath(portraitFrame) == lean1, "portrait lean ignores the frame direction")
portraitFrame.MSUFSpec.portrait.shape = "CIRCLE"
assert(Kit.PortraitMaskPath(portraitFrame) == Kit.MASK_PATH_1X, "a picked portrait shape changed")
portraitFrame.MSUFSpec.portrait.shape = "SQUARE"
portraitFrame._msufRUFDirectionConfig.frameBarShape = "ROUNDED"
assert(Kit.PortraitMaskPath(portraitFrame) == Kit.MASK_PATH_1X, "rounded frames lost their portrait mask")

-- Castbar icons follow only bars the castbar renderer shapes.
local Rounded = core.Castbars.Rounded
bars.slantedCastbars = true
core.RoundedCastbarsApplyAll(true)
local castbar = { unit = "player", _msufRoundedCastbarActive = true }
assert(Rounded.RoundedCastbar_IconShape(castbar, "RECTANGLE") == "SLANTED", "castbar icon ignored the slant")
assert(Rounded.RoundedCastbar_IconShape(castbar, "DIAMOND") == "DIAMOND", "a picked castbar icon shape changed")
castbar._msufRoundedCastbarActive = nil
assert(Rounded.RoundedCastbar_IconShape(castbar, "RECTANGLE") == "RECTANGLE", "an unshaped castbar shaped its icon")
bars.slantedCastbars = false
core.RoundedCastbarsApplyAll(true)
assert(Rounded.RoundedCastbar_IconShape(nil, "RECTANGLE", "focus") == "RECTANGLE", "square castbars shaped Focus Kick")

-- The Player health bar takes the class resources' shape. A repeat layout costs
-- nothing; a changed layout in combat draws square and the pass after combat
-- redraws the latest layout once.
bars.playerHPBarEnabled, bars.slantedClassResources = true, true
Kit.UpdateSlantedBarState()
core.Require("MSUF_ClassPower_Refresh", "shape_follow_smoke")()
local PlayerHP = core.UF.PlayerHP
local php = PlayerHP.State
local owner = h.env.CreateFrame("Frame", nil, h.env.UIParent)
owner:SetSize(200, 40)
assert(PlayerHP.Refresh(owner) and php.frame._msufRPHPMaskedTextures, "the Player health bar did not take the slant")
local host, applies = php._msufRPHPHost, 0
local setLevel = host.SetFrameLevel
host.SetFrameLevel = function(self, ...)
    applies = applies + 1
    return setLevel(self, ...)
end
PlayerHP.Refresh(owner)
assert(applies == 0, "a repeat layout with the same inputs drew the shape again")
h:EnterCombat()
bars.playerHPBarOutline = 2
PlayerHP.Apply(owner)
assert(not php.frame._msufRPHPMaskedTextures and core.__msufRoundedPending,
    "a changed layout in combat did not draw square and queue a redraw")
bars.playerHPBarOutline = 3
PlayerHP.Apply(owner)
h:LeaveCombat()
h:RunTimers()
assert(php.frame._msufRPHPMaskedTextures and applies == 1 and php._msufRPHPStamp.outline == 3,
    "the pass after combat did not redraw the latest layout once")
bars.slantedBarStrength = 5
Kit.UpdateSlantedBarState()
assert(Surface.SlantStrength() == 5, "slant strength 5")
local slantMask5 = Surface.ResolveSlantedMedia("player")
assert(slantMask5:find("_s5%.png$"), "slant strength 5 bar mask: " .. tostring(slantMask5))
assert(Surface.FollowIconShape("RECTANGLE", "SLANTED", "player") == "SLANTED_S5", "slant strength 5 icon")
bars.slantedBarStrength = nil
Kit.UpdateSlantedBarState()
assert(Surface.SlantStrength() == 3, "slant strength reset to 3")
local slantMask3 = Surface.ResolveSlantedMedia("player")
assert(slantMask3:find("slanted_bar_mask%.png$"), "slant strength 3 bar mask: " .. tostring(slantMask3))
assert(Surface.FollowIconShape("RECTANGLE", "SLANTED", "player") == "SLANTED", "slant strength 3 icon")
bars.roundedCornerStrength = 5
Surface.ResolveMedia()
assert(Surface.FollowIconShape("RECTANGLE", "ROUNDED", "player") == "ROUNDED_S5", "rounded strength 5 icon")
bars.roundedCornerStrength = nil
Surface.ResolveMedia()
assert(Surface.FollowIconShape("RECTANGLE", "ROUNDED", "player") == "ROUNDED", "rounded strength 3 icon")
assert(Shape.AtStrength("ROUNDED_S1", 3) == "ROUNDED" and Shape.AtStrength("SLANTED_S5", 3) == "SLANTED", "AtStrength fold")

-- A font pass must recopy the health mirror even when health stays restricted.
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local health = Secrets.New("number")
local function Number(value)
    if Secrets.IsSecret(value) then return Secrets.New("string") end
    return tostring(value)
end
local world = Harness.New(root, flavor, { beforeBoot = function(harness)
    MenuWorld.InstallNativeUnitInputs(harness.world)
    local env = harness.env
    env.MAX_BOSS_FRAMES = 5
    env.C_SpecializationInfo.GetSpecialization = function() return 2 end
    env.UnitHasVehicleUI = function() return false end
    env.UnitHealth = function() return health end
    env.UnitHealthMax = function() return 100 end
    env.AbbreviateNumbers, env.AbbreviateLargeNumbers, env.BreakUpLargeNumbers = Number, Number, Number
    env.issecretvalue = Secrets.IsSecret
    harness.world.widgets.Methods.SetFormattedText = function(self) self:SetText(Secrets.New("string")) end
end })
local db = world.UF.Config.GetDB()
local g = db.general
g.fontColor, g.useCustomFontColor = "custom", true
g.fontColorCustomR, g.fontColorCustomG, g.fontColorCustomB = 1, .2, .1
db.bars.playerHPBarEnabled, db.bars.playerHPBarTextEnabled, db.bars.playerHPBarUsePlayerText = true, true, true
assert(world.UF.Factory.SpawnAll())
world:Event("PLAYER_ENTERING_WORLD")
world:RunDeferred()
local mirror = world.core.UF.PlayerHP.State
assert(mirror.visible, "missing player health mirror")
local function CheckColor(message)
    local r, green, b = world.UF.frames.player.hpTextRight:GetTextColor()
    assert(green == .2 and b == .1, "wrong player color")
    local rr, gg, bb = mirror.right:GetTextColor()
    assert(r == rr and green == gg and b == bb, message)
end
CheckColor("player health mirror did not copy the text color")
world.core.MSUF_UpdateAllFonts()
world:RunDeferred()
CheckColor("player health mirror lost color after a font change")
assert(#world.eventErrors == 0, world.eventErrors[1])

print("PASS shape_follow_smoke", flavor)
