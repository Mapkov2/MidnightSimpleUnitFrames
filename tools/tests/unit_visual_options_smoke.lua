-- Saved settings, live config and resource preview on each client.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    MenuWorld.InstallNativeUnitInputs(harness.world)
    harness.env.MAX_BOSS_FRAMES = 5
    harness.env.UnitClass = function() return "Rogue", "ROGUE", 4 end
end })
local core, env = h.core, h.env
local ensure = core.Require("MSUF_EnsureDB", "unit visual options smoke")
ensure(true)
local db = env.MSUF_DB
assert(db.bars.classPowerTextAlign == nil, "default alignment must not add a saved value")
db.bars.classPowerTextAlign = "LEFT"
db.general.castbarShowGlow = false
db.general.castbarPlayerGlowMode, db.general.bossCastGlowMode = "ON", "ON"
db.general.castbarTargetGlowMode, db.general.arenaCastGlowMode = "OFF", "OFF"
db.target.eliteIconAnchor = "NAMERIGHT"
db.target.showEliteIcon = true
ensure(true)
assert(db.bars.classPowerTextAlign == "LEFT", "resource alignment lost on DB refresh")
local config = core.Castbars.Config
config.Compile()
assert(config.Read("player").showGlow and config.Read("boss2").showGlow)
assert(not config.Read("focus").showGlow and not config.Read("target").showGlow)
db.general.castbarShowGlow = true
config.Compile()
assert(config.Read("focus").showGlow and not config.Read("target").showGlow and not config.Read("arena3").showGlow)
-- A managed cast uses its current work mask. A settings change invalidates it immediately.
local cast = { unit = "player", statusBar = env.CreateFrame("StatusBar", nil, env.UIParent) }
cast.statusBar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
core.Castbars.Runtime:RefreshWorkConfig(cast, true)
local fade = core.Castbars.Utils.ApplyCastbarGlowFade
local read = config.Read
config.Read = function() error("configured glow tick reread settings") end
fade(cast, .4, 1)
config.Read = read
assert(cast.statusBar._msufGlowApplied, "configured glow missing")
db.general.castbarPlayerGlowMode = "OFF"
config.Invalidate()
fade(cast, .4, 1)
assert(not cast.statusBar._msufGlowApplied, "stale glow after settings changed")

-- The count and six rune timers keep their existing anchors without allocating a helper per refresh.
local writes = 0
local function RecordPoint(self, point)
    writes = writes + 1
    self.point = point
end
local function TextRegion() return { SetPoint = RecordPoint, ClearAllPoints = function() end } end
local cp = { text = TextRegion(), textFrame = {}, maxBars = 6, bars = {} }
for i = 1, 6 do cp.bars[i] = { _runeText = TextRegion() } end
local apply = core.CPFactoryShared.Core.builders.PRESENTATION({ CP = cp, _cpDB = db }).CP_ApplyTextOffset
apply()
assert(cp.text.point == "LEFT" and cp.bars[6]._runeText.point == "LEFT" and writes == 7)
local function BytesPerRefresh()
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for i = 1, 1024 do apply() end
    local bytes = collectgarbage("count") - before -- KiB for 1024 calls equals bytes per call.
    collectgarbage("restart")
    return bytes
end
assert(math.min(BytesPerRefresh(), BytesPerRefresh()) <= 8, "recurring resource text allocation")
assert(writes == 7, "unchanged resource text anchors rewritten")
db.bars.classPowerTextAlign = "RIGHT"
apply()
assert(cp.bars[6]._runeText.point == "RIGHT" and writes == 14, "rune anchors stale")

local uf = core.UF
local frame = env.CreateFrame("Button", nil, env.UIParent)
frame.MSUFUnitKey, frame._msufActivate = "target", function() end
frame.nameText = frame:CreateFontString()
for _, side in ipairs({ "RIGHT", "LEFT" }) do
    db.target.eliteIconAnchor = "NAME" .. side
    uf.Config.RefreshUnit("target")
    uf.ApplySpec(frame, uf.Config.GetSpec("target"), nil, { StatusIndicators = true, EliteIndicator = true })
    local point, target, relative = frame.eliteIcon:GetPoint()
    assert(target == frame.nameText and relative == side and point ~= side, "elite icon missed name " .. side)
end
local aura = core.MSUF_Auras3
local auras = aura.EnsureDB()
local cfg = auras.perUnit.target
local function CheckOpacity(buff, debuff)
    aura.BumpRuntimeConfig()
    local lanes = aura.ResolveUnitFrameConfig("target").lanes
    assert(lanes.buff.alpha == buff and lanes.debuff.alpha == debuff, "lane opacity differs: "
        .. tostring(lanes.buff.alpha) .. "/" .. tostring(lanes.debuff.alpha))
end
-- Per-unit opacity cannot inherit stale values from other layout owners.
auras.shared.buffIconOpacityPercent = 15
cfg.layoutShared.debuffIconOpacityPercent = 32
CheckOpacity(1, 1)
auras.shared.buffIconOpacityPercent = nil
cfg.layoutShared.debuffIconOpacityPercent = nil
cfg.layout.buffIconOpacityPercent, cfg.layout.debuffIconOpacityPercent = 35, 0
CheckOpacity(.35, 0)
cfg.layout.buffIconOpacityPercent, cfg.layout.debuffIconOpacityPercent = nil, 80
CheckOpacity(1, .8)
db.bars.classPowerTextAlign = nil
local bars = { showClassPower = true, classPowerShowText = true, classPowerTextOffsetX = 7, classPowerTextOffsetY = -4 }
local scene = { root = { parent = env.UIParent }, opts = { sample = { class = "ROGUE", spec = 1, maximum = 5, bars = bars } } }
local surface = uf.PreviewSurfaces.ClassPower
scene.frame = surface.Create(scene)
surface.Paint(scene)
assert(scene.CP.text:GetPoint() == "CENTER", "absent alignment must preserve the centered layout")
for _, value in ipairs({ "CENTER", "LEFT", "RIGHT", "INVALID" }) do
    bars.classPowerTextAlign = value
    surface.Paint(scene)
    local point, anchor, relative, x, y = scene.CP.text:GetPoint()
    local expected = value == "INVALID" and "CENTER" or value
    assert(point == expected and anchor == scene.CP.textFrame and relative == point and x == 7 and y == -4, "resource text " .. value)
end
print("PASS unit_visual_options_smoke " .. flavor)
