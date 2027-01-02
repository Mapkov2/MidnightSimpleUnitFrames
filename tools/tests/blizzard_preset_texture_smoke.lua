-- A global texture pick must survive the Suite Blizzard preset's frame apply.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local portrait, secretGUID = {}, {}
local mw = MenuWorld.Open(root, flavor, { page = "home", keepFlush = true,
    beforeCore = function(world)
        world.env.MAX_TOTEMS = 4
        -- Portrait captures the unit APIs at load time. Drive only the target probe below.
        local api = world.env
        local OriginalClass, OriginalExists = api.UnitClass, api.UnitExists
        api.UnitClass = function(unit)
            if portrait.active and unit == "target" then return nil, portrait.class end
            return OriginalClass(unit)
        end
        api.UnitGUID = function(unit) if portrait.active and unit == "target" then return portrait.guid end end
        api.UnitExists = function(unit)
            if portrait.active and unit == "target" then return portrait.exists end
            return OriginalExists(unit)
        end
        api.issecretvalue = function(value) return rawequal(value, secretGUID) end
        api.UnitIsConnected = function() return portrait.connected ~= false end
        api.UnitIsVisible = function() return portrait.visible ~= false end
        api.SetPortraitTexture = function(texture, unit, bust)
            if portrait.active then
                portrait.binds, portrait.unit, portrait.bust = portrait.binds + 1, unit, bust
                portrait.crop = nil -- native renderer can reset the crop
            else
                texture:SetTexture("portrait:" .. unit)
            end
        end
        -- Native formatted-text sinks accept opaque values; string.format in
        -- the generic widget fixture cannot emulate that unrelated text path.
        world.widgets.Methods.SetFormattedText = function(self, format) self.text = format end
    end })
local M, env, UF = mw.M, mw.env, mw.core.UF
env.TotemFrame = false
env.UnitExists = function() return true end
env.UnitIsVisible = function() return true end
env.UnitIsConnected = function() return true end
env.UnitClass = function() return "Mage", "MAGE" end
env.SetPortraitTexture = function(texture, unit) texture:SetTexture("portrait:" .. unit) end
local db, frames = M.EnsureDB(), {}
local ResolveTexture = mw.core.Require("MSUF_ResolveStatusbarTextureKey", "blizzard_preset_texture_smoke")
local RefreshTextures = mw.core.Require("MSUF_UpdateAllBarTextures_Immediate", "blizzard_preset_texture_smoke")
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, "blizzard_preset_texture: " .. message)
end
local function Settle()
    for _ = 1, 12 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(500)
    end
    Check(#mw.world.widgets.timers == 0, "menu apply did not settle")
end
db.general.barTexture, db.general.hpPowerTextSelectedKey = "Blizzard", "shared"
UF.Config.Refresh()
for _, unit in ipairs({ "player", "target" }) do
    local spec = UF.Config.GetSpec(unit)
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame:SetSize(spec.width, spec.height)
    frame:SetFrameLevel(20)
    frame.MSUFUnitKey, frame.unit = unit, unit
    frame._msufVisibilityManaged = true
    UF.ApplySpec(frame, spec)
    UF.frames[unit], UF.frameList[#UF.frameList + 1] = frame, frame
    frames[unit] = frame
    local bar, SetTexture = frame.hpBar, frame.hpBar.SetStatusBarTexture
    bar.observedTexture, bar.textureWrites = bar._msufTexture, 0
    bar.SetStatusBarTexture = function(self, texture, ...)
        self.observedTexture, self.textureWrites = texture, self.textureWrites + 1
        return SetTexture(self, texture, ...)
    end
end
local media = assert(mw.core.LSM)
local lucent = assert(media:Fetch("statusbar", "MSUF Lucent", true))
local charcoal = assert(media:Fetch("statusbar", "MSUF Charcoal", true))
local names = { "Pack Plain", "Pack/Striped", "Pack\\Striped", charcoal }
for _, name in ipairs(names) do
    assert(media:Register("statusbar", name, lucent))
end
local ui = assert(M.EditorPilot.Open("all frames", "Health"))
ui.body:SetSize(1250, 540)
ui:Layout()
local row
for _, setting in ipairs(ui.partByKey.Health.settings) do
    if setting.savedKey == "general.barTexture" then row = setting end
end
assert(ui:Reveal("all frames", "Health", assert(row, "global texture row missing")))
local dropdown = ui.unitEditorWidgets[row.key]
Settle()
Check(dropdown and dropdown._msuf2OnValueChanged, "global texture dropdown missing")
local function Pick(key)
    dropdown._msuf2OnValueChanged(key)
    Settle()
    Check(db.general.barTexture == key and dropdown:GetValue() == key, "texture selection did not persist")
end
local function ExpectFill(key)
    local texture = ResolveTexture(key)
    for unit, frame in pairs(frames) do
        Check(frame.MSUFSpec.health.texture == texture, unit .. " spec has the wrong texture")
        Check(frame.hpBar.observedTexture == texture, unit .. " actual HP fill retained the preset texture")
        Check(frame.hpBar._msufTexture == texture, unit .. " element texture cache disagrees")
        Check(frame.hpBar.MSUF_cachedStatusbarTexture == texture, unit .. " global texture cache disagrees")
    end
end
-- Relevant decoded fields from Suite's Blizzard Frames preset. Keep this small
-- fixture independent of a Suite installation; the real core compiles/paints it.
local BLIZZARD_FILL = "Interface\\AddOns\\MSUF_Suite\\Media\\BlizzardFrames\\HealthFill.tga"
local function ApplyBlizzardPreset()
    db.general.barTexture, db.general.barBackgroundTexture = BLIZZARD_FILL, "Solid"
    db.bars.powerBarTexture = "RaidPower"
    for unit in pairs(frames) do
        local conf = db[unit]
        conf.barTexture, conf.barBackgroundTexture, conf.hlOverride = BLIZZARD_FILL, "Flat", false
        conf.powerBarTexture = "RaidPower"
    end
    UF.Config.Refresh()
    for unit in pairs(frames) do
        Check(UF.Apply(unit, UF.Metadata.coordinatedApplyMask), unit .. " preset frame apply failed: "
            .. table.concat(mw.world.reported or {}, "; "))
        Check(frames[unit].hpBar.observedTexture == BLIZZARD_FILL, unit .. " preset did not paint")
    end
    M.Refresh()
    Settle()
end
-- The first menu apply warms its cache; the preset then paints through the
-- normal Health element. Returning to the previous global choice must repaint.
for _, key in ipairs({ "MSUF Lucent", "Flat" }) do
    Pick(key)
    ExpectFill(key)
    ApplyBlizzardPreset()
    Pick(key)
    ExpectFill(key)
    local playerWrites, targetWrites = frames.player.hpBar.textureWrites, frames.target.hpBar.textureWrites
    RefreshTextures()
    Check(frames.player.hpBar.textureWrites == playerWrites and frames.target.hpBar.textureWrites == targetWrites,
        "unchanged global refresh rewrote the HP textures")
    ExpectFill(key)
end
-- Compare the dropdown's own artwork to the real Health element, including a key that is also a valid path.
local function ApplyTargetTexture(key, expected)
    db.target.healthBarTexture = key
    UF.Config.Refresh()
    Check(UF.Apply("target", UF.Metadata.coordinatedApplyMask), "target texture apply failed")
    Check(frames.target.hpBar.observedTexture == expected, "wrong target fill for " .. tostring(key))
end
for _, name in ipairs(names) do
    Pick(name)
    local preview = dropdown._msuf2TexturePreview:GetTexture()
    Check(preview == lucent, "wrong preview for " .. name)
    Check(frames.player.hpBar.observedTexture == preview, "wrong global fill for " .. name)
    Pick("Flat")
    ApplyTargetTexture(name, preview)
    ApplyTargetTexture(nil, ResolveTexture("Flat"))
end
Check(ResolveTexture("Missing pack") == ResolveTexture("Blizzard"), "missing name lost global fallback")
ApplyTargetTexture("Missing pack", ResolveTexture("Flat"))
ApplyTargetTexture(nil, ResolveTexture("Flat"))
-- A SharedMedia override affects registered names, but cannot redirect a literal preset path.
local runtime = mw.core.Media
assert(media:SetGlobal("statusbar", "MSUF Charcoal"))
runtime.ClearResolvedStatusbarTextureCache()
Check(ResolveTexture("Pack/Striped") == charcoal and runtime.ResolveTextureCandidate("Pack/Striped") == charcoal, "lost media override")
Check(ResolveTexture(BLIZZARD_FILL) == BLIZZARD_FILL and runtime.ResolveTextureCandidate(BLIZZARD_FILL) == BLIZZARD_FILL, "redirected raw path")
assert(media:SetGlobal("statusbar", nil))
runtime.ClearResolvedStatusbarTextureCache()
Check(ResolveTexture("Pack/Striped") == lucent, "stale override")
-- Core must render the Suite unit-frame art even when Suite is absent.
local coreAsset = "MidnightSimpleUnitFrames/Media/TextureLayers/UnitFrame.tga"
local asset = assert(io.open(root .. "/" .. coreAsset, "rb"))
asset:close()
local corePath = "Interface\\AddOns\\" .. coreAsset:gsub("/", "\\")
local suitePath = "MSUF_Suite\\Media\\BlizzardFrames\\UnitFrame.tga"
local player = db.player
player.texLayerEnabled, player.texLayerCustomTexturePath = true, "Interface\\AddOns\\" .. suitePath
player.texLayerSourceMode = "CUSTOM"
player.texLayer2Enabled, player.texLayer2CustomTexturePath, player.texLayer2SourceMode = true, suitePath, nil
player.texLayer3Enabled, player.texLayer3CustomTexturePath = true, corePath
player.texLayer3SourceMode = "CUSTOM"

local TextureLayer = mw.core.TextureLayer
local frame = frames.player
local sample = env.CreateFrame("Frame", nil, env.UIParent)
sample:SetSize(frame:GetSize())
TextureLayer.ApplyToUnitFrame(frame)
TextureLayer.PaintSample(sample, "player", 100, 100, "MAGE")
for slot = 1, 3 do
    Check(frame._msufTexLayers[slot].tex:GetTexture() == corePath, "unit layer " .. slot .. " did not paint the Core file")
    Check(sample._msufTexLayers[slot].tex:GetTexture() == corePath, "preview layer " .. slot .. " did not paint the Core file")
end
Check(player.texLayerCustomTexturePath == "Interface\\AddOns\\" .. suitePath, "rendering changed the full saved path")
Check(player.texLayer2CustomTexturePath == suitePath, "rendering changed the short saved path")

player.texLayerSourceMode = "SHAREDMEDIA"
player.texLayerTexture = "MSUF Lucent"
player.texLayer3CustomTexturePath = BLIZZARD_FILL
local function ExpectLayerTextures(first, third)
    TextureLayer.ApplyToUnitFrame(frame)
    TextureLayer.PaintSample(sample, "player", 100, 100, "MAGE")
    for _, painted in ipairs({ frame, sample }) do
        Check(painted._msufTexLayers[1].tex:GetTexture() == first, "first texture source was not applied")
        Check(painted._msufTexLayers[3].tex:GetTexture() == third, "third texture source was not applied")
    end
end
ExpectLayerTextures(ResolveTexture("MSUF Lucent"), BLIZZARD_FILL)
player.texLayerSourceMode = "CUSTOM"
player.texLayerCustomTexturePath = "interface/addons/msuf_suite/media/blizzardframes/unitframe"
player.texLayer3CustomTexturePath = coreAsset
ExpectLayerTextures(corePath, corePath)

-- Both castbar caches can contain the literal path before a pack registers it as a name.
local castbars = mw.core.Castbars.Core
local late = assert(media:Fetch("statusbar", "MSUF Minimalist", true))
assert(late ~= lucent and not media:IsValid("statusbar", late))
db.general.castbarTexture, db.general.castbarBackgroundTexture = late, late
Check(ResolveTexture(late) == late and castbars.GetCastbarTexture() == late and castbars.GetCastbarBackgroundTexture() == late,
    "unregistered castbar path was redirected")
local cb = mw.core.Castbars
cb.Config.Invalidate()
local playerBar = assert(cb.Manager.PlayerCastbar_ApplyBackendState())
local fill, bg = playerBar.statusBar, playerBar.backgroundBar
local setFill, setBg = fill.SetStatusBarTexture, bg.SetTexture
local fills, backgrounds, revision = 0, 0, cb.Config.textureRevision
fill.SetStatusBarTexture = function(self, texture, ...)
    fills = fills + 1
    return setFill(self, texture, ...)
end
bg.SetTexture = function(self, texture, ...)
    backgrounds = backgrounds + 1
    return setBg(self, texture, ...)
end
RefreshTextures(nil, nil, true)
Check(fills == 0 and backgrounds == 0 and cb.Config.textureRevision == revision, "skipCastbars repainted the player bar")
assert(media:Register("statusbar", late, lucent))
-- Stock Lua 5.1 xpcall drops CallbackHandler's arguments. Deliver them to the registered listener and run its queued flush.
local onRegistered = assert(media.callbacks.events.LibSharedMedia_Registered[mw.core.LSMCallbackOwner])
onRegistered("LibSharedMedia_Registered", "statusbar", late)
assert(mw.core.Scheduler.pending.LSM_MEDIA_REFRESH)()
Check(fills == 1 and backgrounds == 1, "late registration must write player castbar fill and background once each")
Check(cb.Config.textureRevision == revision + 1 and playerBar.MSUF_castbarStyleRev == revision + 1,
    "late registration must advance the castbar texture revision once")
Check(playerBar.MSUF_cachedCastbarTexture == lucent and playerBar.MSUF_cachedCastbarBackgroundTexture == lucent,
    "late registration left stale textures on the player castbar")
Check(ResolveTexture(late) == lucent, "late registration retained the global path")
Check(castbars.GetCastbarTexture() == lucent, "late registration retained the castbar foreground")
Check(castbars.GetCastbarBackgroundTexture() == lucent, "late registration retained the castbar background")

-- Inherited and local custom names need identical banner contrast.
local target, unit = frames.target, db.target
unit.showName, unit.texLayerEnabled, unit.texLayerNameBanner = true, true, true
unit.texLayerAnchorTarget = "HEALTH_FIT"
unit.fontStyle = { nameColorMode = false, nameClassColor = false }
local function Custom(scope, value)
    scope.nameColorMode = "CUSTOM"
    scope.nameColorR, scope.nameColorG, scope.nameColorB = value, value, value
end
local function ExpectBanner(painted, white, label)
    local banner = painted._msufNameBanner
    Check(banner and banner:IsShown(), label .. " banner missing")
    local r, g, b, a = banner.strip:GetVertexColor()
    if white then
        Check(r == 1 and g == 1 and b == 1 and a == 1, label .. " expected white banner")
    else
        Check(r == .054 and g == .081 and b == .127 and a == .87, label .. " expected graphite banner")
    end
end
local function PaintBanner(label, value, white)
    target.MSUFSpec = UF.Config.CompileSpec("target", {}, false, db)
    if value then
        mw.core.UFText.ApplyNameTextColor(target, "target")
        local r, g, b = target.nameText:GetTextColor()
        Check(r == value and g == value and b == value, label .. " wrong name colour")
    end
    Check(TextureLayer.RefreshPublic("target"), label .. " refresh failed")
    ExpectBanner(target, white, label)
    sample.MSUFSpec = target.MSUFSpec
    TextureLayer.PaintSample(sample, "target", 80, 100, "MAGE", nil, true)
    ExpectBanner(sample, white, label .. " sample")
    sample.MSUFSpec = nil
    TextureLayer.PaintSample(sample, "target", 80, 100, "MAGE", nil, true)
    ExpectBanner(sample, white, label .. " without spec")
end
Custom(db.general, .05)
PaintBanner("inherited dark", .05, true)
local previewSpec = target.MSUFSpec
Custom(db.general, .95)
PaintBanner("inherited bright", .95, false)
-- A preview may still use a different profile from the active DB.
sample.MSUFSpec = previewSpec
TextureLayer.PaintSample(sample, "target", 80, 100, "MAGE", unit, true)
ExpectBanner(sample, true, "preview profile")
unit.fontStyle.nameColorMode = true
Custom(unit, .05)
PaintBanner("local dark", .05, true)
Custom(db.general, .05)
Custom(unit, .95)
PaintBanner("local bright", .95, false)
unit.nameColorMode = "DEFAULT"
PaintBanner("local default", nil, false)
unit.fontStyle.nameColorMode, unit.fontStyle.nameClassColor, unit.nameClassColor = false, true, true
PaintBanner("local class", nil, false)

-- A layer on a switched-off power bar or portrait covers the frame at once, as after a reload, and returns with it.
local ANCHORS = { "POWER", "PORTRAIT", "HEALTH" }
for slot, layer in ipairs({ "texLayer", "texLayer2", "texLayer3" }) do
    player[layer .. "AnchorTarget"], player[layer .. "Visibility"] = ANCHORS[slot], "ALWAYS"
    player[layer .. "SizeMode"], player[layer .. "Width"], player[layer .. "Height"] = "MANUAL", 0, 0
end
local function ExpectAnchors(label, power, portrait)
    player.showPowerBar, player.portraitMode = power, portrait and "LEFT" or "OFF"
    UF.Config.Refresh()
    Check(UF.Apply("player"), label .. ": apply failed")
    TextureLayer.RefreshPublic("player")
    Check(frame.powerBar and frame.MSUFPortraitHolder, label .. ": the fixture never built both regions")
    for slot, region in ipairs({ power and frame.powerBar or frame, portrait and frame.MSUFPortraitHolder or frame, frame.hpBar }) do
        local holder = frame._msufTexLayers[slot]
        local _, anchor = holder:GetPoint(1)
        Check(anchor == region, label .. ": the " .. ANCHORS[slot] .. " layer hangs on the wrong region")
        Check(region ~= frame or holder:GetWidth() == frame:GetWidth() and holder:GetHeight() == frame:GetHeight(),
            label .. ": the " .. ANCHORS[slot] .. " layer does not cover the frame")
    end
end
ExpectAnchors("both on", true, true)
ExpectAnchors("power bar off", false, true)
ExpectAnchors("portrait off", true, false)
ExpectAnchors("both off", false, false)
ExpectAnchors("both on again", true, true)
-- A power bar hidden for a unit without a resource is still switched on: its layer stays.
frame.powerBar:Hide()
TextureLayer.RefreshPublic("player")
Check(select(2, frame._msufTexLayers[1]:GetPoint(1)) == frame.powerBar, "a missing resource moved the POWER layer")

-- A target without a class falls back to the native portrait. It must track
-- changes to the binding even when appearance settings are edited in place.
do
    unit.portraitMode = "LEFT"
    UF.Config.Refresh()
    Check(UF.Apply("target") and target.portrait and target.MSUFPortraitHolder, "target portrait missing")
    local p = { enabled = true, render = "CLASS", shape = "SQUARE", texL = .08, texR = .92, texT = .08, texB = .92 }
    target._msufPortraitRuntimeCfg, target._msufCoreVisible = p, true
    portrait.active, portrait.exists, portrait.guid, portrait.binds = true, true, "Creature-1", 0
    local Update = UF.elements.Portrait.Update
    local function Refresh(label, delta, event)
        local before = portrait.binds
        Update(target, event or "MSUF_UNIT_IDENTITY_VISUAL", "target")
        Check(portrait.binds == before + delta, label .. " unexpected native portrait bind count")
        if delta > 0 then
            Check(portrait.unit == "target" and (portrait.bust == true) == (p.shape == "BLIZZARD")
                and portrait.crop == p.texL, label .. " native unit, bust or crop lost")
        end
    end
    local SetCoord = target.portrait.SetTexCoord
    function target.portrait:SetTexCoord(l, ...)
        portrait.crop = l
        return SetCoord(self, l, ...)
    end
    Refresh("initial", 1, "MSUF_UF_ONSHOW")
    Refresh("same target", 0)
    portrait.guid = "Creature-2"
    Refresh("changed target", 1)
    target.MSUFUnitKey = "focus"
    Refresh("frame rebound", 1)
    target.MSUFUnitKey = "target"
    Refresh("frame restored", 1)
    p.shape = "BLIZZARD"
    Refresh("native bust", 1)
    p.texL = .0800000000000001 -- same tostring as .08 in Lua 5.1, different native crop
    Refresh("precise crop edit", 1)
    portrait.connected = false
    Refresh("disconnected", 1)
    portrait.exists = false
    Refresh("absent", 1)
    portrait.exists, portrait.connected, portrait.visible = true, true, false
    Refresh("out of sight", 1)
    portrait.visible = true
    Refresh("back in sight", 1)
    portrait.guid = secretGUID
    Refresh("restricted target", 1)
    Refresh("same pending generation", 0)
    Refresh("restricted target swap", 1, "PLAYER_TARGET_CHANGED")
    target._msufCoreVisible = false
    Refresh("hidden restricted swap", 0, "PLAYER_TARGET_CHANGED")
    target._msufCoreVisible = true
    Refresh("reveal restricted swap", 1, "MSUF_PORTRAIT_ONSHOW")
    Refresh("new appearance", 1, "UNIT_PORTRAIT_UPDATE")
    target._msufCoreVisible = false
    Refresh("hidden", 0, "UNIT_MODEL_CHANGED")
    target._msufCoreVisible = true
    Refresh("visible again", 1, "MSUF_PORTRAIT_ONSHOW")
    -- This world has no Blizzard CLASS_ICON_TCOORDS. Select a bundled icon
    -- and witness its actual texture before testing the switch back.
    p.classStyle, portrait.class = "RONDO_COLOR", "MAGE"
    Refresh("class available", 0)
    local icon = mw.core.PortraitMedia.ResolveClassPortrait(portrait.class, p.classStyle)
    Check(icon and target.portrait:GetTexture() == icon.texture, "class image never replaced native binding")
    portrait.class = nil
    Refresh("class fallback", 1)
    p.render = "2D"
    Refresh("native render", 1)
    Refresh("same render", 0)
    Refresh("direct rebind", 1, "PLAYER_TARGET_CHANGED")
    Refresh("seed after rebind", 1)
    Refresh("warm after rebind", 0)
end

print("blizzard_preset_texture_smoke: " .. checks .. " checks passed (" .. flavor .. ")")
