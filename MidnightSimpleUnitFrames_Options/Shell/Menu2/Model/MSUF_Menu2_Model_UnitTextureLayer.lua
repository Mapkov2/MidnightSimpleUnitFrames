local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local UP = M.UnitPage or {}
local VTP = M.ValueTextPairs
local floor = math.floor
local max = math.max

-- Texture layer kit of the unit editor: the choice lists, the quick setups (Presets) and the layer switch.
-- Three independent texture slots per frame; the rows are in Specs/MSUF_Menu2_Specs_TextureLayer.lua. This file only
-- reorganizes the existing profile keys; runtime interpretation remains owned by UnitFrames/Effects/MSUF_UF_TextureLayer.lua.
local SLOT_PREFIXES = { "texLayer", "texLayer2", "texLayer3" }
local TEXLAYER_ANCHORS = VTP("TOPLEFT=Top Left|TOP=Top|TOPRIGHT=Top Right|LEFT=Left|CENTER=Center|RIGHT=Right|BOTTOMLEFT=Bottom Left|BOTTOM=Bottom|" ..
    "BOTTOMRIGHT=Bottom Right")
local TEXLAYER_ANCHOR_TARGETS = VTP "FRAME=Whole frame|HEALTH=Health bar|HEALTH_FIT=Fit to health bar|POWER=Power bar|PORTRAIT=Portrait"
local TEXLAYER_COLOR_MODES = VTP "CUSTOM=Single color|CLASS=Class color|HEALTH=HP gradient"
local TEXLAYER_ABOVE_THRESHOLD_MODES = VTP "HEALTH=Continue HP gradient|CLASS=Class color|CUSTOM=Single color (monochrome)"
local TEXLAYER_VISIBILITY = VTP "ALWAYS=Any combat state|COMBAT=In combat|OOC=Out of combat|FADE_OOC=Fade out in combat|FADE_COMBAT=Fade in during combat"
local TEXLAYER_TRANSITION = VTP("FADE=Fade only|LEFT=Slide left|RIGHT=Slide right|UP=Slide up|DOWN=Slide down")
local TEXLAYER_HEALTH_CONDITIONS = VTP "ANY=Any health|BELOW=Below threshold"
local TEXLAYER_CROP_MODES = VTP "FULL=Full texture|TOP_HALF=Top half|BOTTOM_HALF=Bottom half"
local TEXLAYER_MOTION = VTP("NONE=Off|FRAME_GLOW=Frame glow|FRAME_SCAN=Frame light sweep|FRAME_BEACON=Frame pulse|" ..
    "SWEEP=HP light sweep|FLOW=HP flow|SHIMMER=HP shimmer|PULSE=HP pulse|EDGE_PULSE=Pulse on the upper edge|WAVE=HP wave|MOLTEN=HP lava|EMBERS=HP embers")
local TEXLAYER_COLOR_TREATMENTS = VTP "ORIGINAL=Original|MONOCHROME=Monochrome"
-- The editor rows (Specs/MSUF_Menu2_Specs_TextureLayer.lua) offer these same choice lists.
M.TextureLayerChoices = { motion = TEXLAYER_MOTION, anchor = TEXLAYER_ANCHORS, anchorTarget = TEXLAYER_ANCHOR_TARGETS, colorMode = TEXLAYER_COLOR_MODES,
    aboveThreshold = TEXLAYER_ABOVE_THRESHOLD_MODES, visibility = TEXLAYER_VISIBILITY, healthCondition = TEXLAYER_HEALTH_CONDITIONS,
    transition = TEXLAYER_TRANSITION, cropMode = TEXLAYER_CROP_MODES, colorTreatment = TEXLAYER_COLOR_TREATMENTS }
-- What every quick setup resets: the drawing, the placement and the visibility
-- rules. The recipes below only state what makes each of them different.
local TEXLAYER_DRAW_RESET = {
    Motion = "NONE",
    FollowFrameAlpha = true,
    Strata = "AUTO",
    Level = 1,
    GradientEnabled = false,
    MirrorH = false,
    MirrorV = false,
    EdgeSoftness = 0,
    RoundedClip = false,
}
local TEXLAYER_PLACEMENT_RESET = {
    IncludePower = false,
    Anchor = "CENTER",
    OffsetX = 0,
    OffsetY = 0,
    SizeMode = "MANUAL",
    ResponsiveSize = false,
    EdgeAttach = "FREE",
    Width = 0,
    Height = 0,
    GradientDirRight = true,
    GradientDirLeft = false,
    GradientDirUp = false,
    GradientDirDown = false,
}
local TEXLAYER_RULES_RESET = {
    Visibility = "ALWAYS",
    Transition = "FADE",
    TransitionSpeed = 1,
    CombatRail = false, CombatPortrait = false, CombatLevel = false,
    ReturnFlash = false, ShieldPulse = false, Impact = false,
    TargetOnly = false,
    HealthCondition = "ANY",
    HealthLowAlphaEnabled = false,
}
-- One new table holding the pairs of every given table; later tables win.
local function TextureLook(...)
    local look = {}
    for i = 1, select("#", ...) do
        for key, value in pairs((select(i, ...))) do look[key] = value end
    end
    return look
end
local TEXT_BACKGROUND_PRESET = TextureLook(TEXLAYER_DRAW_RESET, TEXLAYER_PLACEMENT_RESET, TEXLAYER_RULES_RESET, {
    Enabled = true,
    SourceMode = "SHAREDMEDIA",
    Texture = "",
    CustomTexturePath = "",
    AnchorTarget = "HEALTH",
    ColorMode = "CUSTOM",
    ColorTreatment = "MONOCHROME",
    Alpha = 0.65,
    BlendMode = "BLEND",
    CropMode = "FULL",
})
local HIGHLIGHT_TEXTURE_PRESET = TextureLook(TEXLAYER_DRAW_RESET, TEXLAYER_PLACEMENT_RESET, {
    Texture = "",
    CustomTexturePath = "Interface\\PETBATTLES\\PetBattle-SelectedPetGlow",
    AnchorTarget = "FRAME",
    BlendMode = "ADD",
    CropMode = "BOTTOM_HALF",
})

-- What a slot saved before source and sizing modes existed reads as.
local TEXLAYER_LEGACY_VALUES = { Motion = "NONE", IncludePower = false, SizeMode = "MANUAL", ResponsiveSize = false, EdgeAttach = "FREE" }

-- Writes each suffix = value pair into the slot's keys and reports whether anything changed.
local function WriteSlotValues(conf, prefix, values)
    local changed = false
    for suffix, value in pairs(values) do
        local key = prefix .. suffix
        if conf[key] ~= value then
            conf[key] = value
            changed = true
        end
    end
    return changed
end

-- The highlight glow is a custom file path. The SharedMedia source ignores
-- custom paths and draws the bar texture instead, so a slot only counts as a
-- highlight while its source is not SharedMedia.
local function HighlightTextureConfigured(conf, prefix)
    if type(conf) ~= "table" or type(prefix) ~= "string" then return false end
    if conf[prefix .. "SourceMode"] == "SHAREDMEDIA" then return false end
    for suffix, value in pairs(HIGHLIGHT_TEXTURE_PRESET) do
        local current = conf[prefix .. suffix]
        if current == nil then current = TEXLAYER_LEGACY_VALUES[suffix] end
        if current ~= value then return false end
    end
    return true
end

local function ApplyHighlightTextureConfig(conf, prefix, enabled)
    if type(conf) ~= "table" or type(prefix) ~= "string" then return false end
    local changed = false
    if enabled then
        local alpha = tonumber(conf[prefix .. "Alpha"])
        local colorMode = conf[prefix .. "ColorMode"]
        local initializeAppearance = (conf[prefix .. "Texture"] == nil or conf[prefix .. "Texture"] == "")
            and (conf[prefix .. "CustomTexturePath"] == nil or conf[prefix .. "CustomTexturePath"] == "")
            and (alpha == nil or alpha == 1)
            and (colorMode == nil or colorMode == "CUSTOM")
            and (tonumber(conf[prefix .. "ColorR"]) == nil or tonumber(conf[prefix .. "ColorR"]) == 1)
            and (tonumber(conf[prefix .. "ColorG"]) == nil or tonumber(conf[prefix .. "ColorG"]) == 1)
            and (tonumber(conf[prefix .. "ColorB"]) == nil or tonumber(conf[prefix .. "ColorB"]) == 1)
        changed = WriteSlotValues(conf, prefix, HIGHLIGHT_TEXTURE_PRESET)
        -- The glow replaces the slot's texture, whatever source it used, so
        -- only the highlight is drawn.
        if WriteSlotValues(conf, prefix, { SourceMode = "CUSTOM" }) then changed = true end
        if initializeAppearance
            and WriteSlotValues(conf, prefix, { Alpha = 0.05, ColorMode = "CUSTOM", ColorR = 1, ColorG = 0.82, ColorB = 0 }) then
            changed = true
        end
    elseif HighlightTextureConfigured(conf, prefix) then
        -- Remove only the highlight recipe. Master enable, opacity,
        -- visibility and color remain independent.
        changed = WriteSlotValues(conf, prefix, { SourceMode = "SHAREDMEDIA", CustomTexturePath = "", CropMode = "FULL", BlendMode = "BLEND" })
    end
    return changed
end

-- Bundled MSUF textures in the gallery and Presets list. The catalog lives
-- in this load-on-demand page: the runtime only ever sees the chosen file path,
-- so the catalog costs nothing while the options are closed. Frame art leaves
-- an 82% x 30% window for the unit frame (ResolveLayerSize in the runtime fits
-- it around the frame); medallions are square and sit on the left frame edge.
-- Each group lists its textures as VALUE=Name pairs; the file is
-- msuf_texlayer_<value in lower case>.png.
local TEXLAYER_PACK_ROOT = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\"
local TEXLAYER_PACK_GROUPS = {
    { role = "FRAME", text = "Frames", tooltip = "A complete frame that fits around the unit frame.", textures = [[
        MIDNIGHT_RAIL=Midnight Rail|MIDNIGHT_VECTOR=Midnight Vector|VOIDGLASS_HORIZON=Voidglass Horizon|TITANWEAVE=Titanweave|
        RUNEBLADE=Runeblade|EMBERFORGE=Emberforge|FROSTWARD=Frostward|WILDWOOD_NIGHT=Wildwood Night|DAWNSTEEL=Dawnsteel|
        BLOODSTONE_EDGE=Bloodstone Edge|ASTRAL_CIRCUIT=Astral Circuit|GRIMTHORN=Grimthorn|NIGHTFORGED=Nightforged|
        OBSIDIAN_VANGUARD=Obsidian Vanguard|ASTRAL_RUNE=Astral Rune|DRAGONBONE=Dragonbone|VERDANT_THORN=Verdant Thorn|
        MINIMAL_ECLIPSE=Minimal Eclipse]] },
    { role = "BASE", text = "Minimal frames", tooltip = "A thin frame outline that fits around the unit frame.", textures = [[
        MIN_BASE_HAIRLINE=Hairline|MIN_BASE_DOUBLE_RAIL=Double Rail|MIN_BASE_OPEN_BRACKET=Open Bracket|
        MIN_BASE_CENTER_NOTCH=Center Notch|MIN_BASE_STEPPED_TECH=Stepped Tech|MIN_BASE_ARCANE_CAPSULE=Arcane Capsule|
        MIN_BASE_SPLIT_HORIZON=Split Horizon|MIN_BASE_ASYM_VECTOR=Asym Vector|MIN_BASE_SHARD_CORNERS=Shard Corners|
        MIN_BASE_ECLIPSE_ARC=Eclipse Arc|MOD_SAFE_CORE=Safe Core]] },
    { role = "ACCENT", text = "Accents", tooltip = "A light accent. Put a frame in another texture slot to combine them.", textures = [[
        MIN_OVERLAY_MICRO_DOTS=Micro Dots|MIN_OVERLAY_RUNE_TICKS=Rune Ticks|MIN_OVERLAY_CORNER_GLINT=Corner Glint|
        MIN_OVERLAY_CENTER_SIGIL=Center Sigil|MIN_OVERLAY_ENERGY_SWEEP=Energy Sweep|MOD_CREST_TICKS=Crest Ticks|
        MOD_LOWER_RAIL=Lower Data Rail]] },
    { role = "CLASS", text = "Class accents", tooltip = "A light accent. Put a frame in another texture slot to combine them.", textures = [[
        CLASS_WARRIOR=Warrior|CLASS_PALADIN=Paladin|CLASS_HUNTER=Hunter|CLASS_ROGUE=Rogue|CLASS_PRIEST=Priest|
        CLASS_DEATHKNIGHT=Death Knight|CLASS_SHAMAN=Shaman|CLASS_MAGE=Mage|CLASS_WARLOCK=Warlock|CLASS_MONK=Monk|
        CLASS_DRUID=Druid|CLASS_DEMONHUNTER=Demon Hunter|CLASS_EVOKER=Evoker]] },
    { role = "ORNAMENT", text = "Medallions", tooltip = "A round medallion on the left frame edge.", textures = [[
        MOD_PORTRAIT_RING=Portrait Ring]] },
}
local TEXLAYER_PACK_BY_VALUE = {}
local TEXLAYER_PACK_BY_PATH = {}
local TEXLAYER_PACK_ITEMS = {}
for groupIndex = 1, #TEXLAYER_PACK_GROUPS do
    local group = TEXLAYER_PACK_GROUPS[groupIndex]
    TEXLAYER_PACK_ITEMS[#TEXLAYER_PACK_ITEMS + 1] = { value = "HEADER_" .. group.role, text = group.text, header = true }
    for value, text in group.textures:gmatch("([%u%d_]+)=([^|\r\n]+)") do
        local texture = { value = value, text = text, role = group.role, path = TEXLAYER_PACK_ROOT .. "msuf_texlayer_" .. value:lower() .. ".png" }
        TEXLAYER_PACK_BY_VALUE[value] = texture
        TEXLAYER_PACK_BY_PATH[texture.path] = texture
        TEXLAYER_PACK_ITEMS[#TEXLAYER_PACK_ITEMS + 1] = {
            value = value,
            text = text,
            previewKind = "statusbar",
            texturePreview = texture.path,
            tooltip = group.tooltip,
        }
    end
end

-- A fresh MSUF texture is a plain static layer: no class/HP color, no combat,
-- target or health rule, so it registers no runtime event at all.
local TEXLAYER_PACK_STATIC_LOOK = TextureLook(TEXLAYER_DRAW_RESET, TEXLAYER_RULES_RESET, {
    Alpha = 1,
    ColorMode = "CUSTOM",
    ColorTreatment = "ORIGINAL",
    ColorR = 1,
    ColorG = 1,
    ColorB = 1,
    BlendMode = "BLEND",
    CropMode = "FULL",
})

-- One complete layer. The other slots may already hold a fill effect or an ornament.
local VECTOR_SCAN_PRESET = TextureLook(TEXLAYER_PACK_STATIC_LOOK, TEXLAYER_PLACEMENT_RESET, {
    Enabled = true,
    SourceMode = "PACK",
    Texture = "",
    Atlas = "",
    CustomTexturePath = TEXLAYER_PACK_BY_VALUE.MIDNIGHT_VECTOR.path,
    SizeMode = "FRAME",
    ResponsiveSize = true,
    AnchorTarget = "HEALTH_FIT",
    IncludePower = true,
    Motion = "FRAME_SCAN",
    MotionSpeed = 1,
    MotionStrength = 0.8,
    MotionReverse = false,
    MotionClip = true,
})

local LOW_HEALTH_PRESET = TextureLook(TEXLAYER_DRAW_RESET, TEXLAYER_PLACEMENT_RESET, TEXLAYER_RULES_RESET, {
    Enabled = true,
    SourceMode = "PACK",
    Texture = "",
    CustomTexturePath = TEXLAYER_PACK_BY_VALUE.MIN_BASE_HAIRLINE.path,
    AnchorTarget = "FRAME",
    SizeMode = "FRAME",
    ResponsiveSize = true,
    ColorMode = "CUSTOM",
    ColorTreatment = "MONOCHROME",
    ColorR = 1,
    ColorG = 0.25,
    ColorB = 0.15,
    Alpha = 0.65,
    BlendMode = "BLEND",
    CropMode = "FULL",
    HealthCondition = "BELOW",
    HealthThreshold = 0.35,
})

-- Writes one bundled texture into a slot and reports whether anything changed.
-- The texture fits itself around the frame (FRAME) or stays a square on the
-- left frame edge (medallion); Width/Height hold the fitted size for when the
-- user sizes it by hand. Swapping between MSUF textures keeps the slot's look
-- and rules, and keeps its placement while the kind (frame art vs. medallion)
-- stays the same. frameW/frameH are the unit's configured size.
local function ApplyTexturePackConfig(conf, prefix, value, frameW, frameH)
    local texture = TEXLAYER_PACK_BY_VALUE[value]
    if type(conf) ~= "table" or type(prefix) ~= "string" or not texture then return false end
    local previous = conf[prefix .. "SourceMode"] ~= "SHAREDMEDIA" and conf[prefix .. "Enabled"] == true
        and TEXLAYER_PACK_BY_PATH[tostring(conf[prefix .. "CustomTexturePath"] or "")] or nil
    local ornament = texture.role == "ORNAMENT"
    local keepPlacement = (not ornament and conf[prefix .. "AnchorTarget"] == "HEALTH_FIT")
        or (previous and ((previous.role == "ORNAMENT") == ornament))
    local changed = WriteSlotValues(conf, prefix, { Enabled = true, SourceMode = "PACK", Texture = "", CustomTexturePath = texture.path })
    if not keepPlacement then
        frameW = max(40, tonumber(frameW) or 180)
        frameH = max(10, tonumber(frameH) or 30)
        local height = floor(math.min(220, max(48, (frameH + 10) / 0.30)) + 0.5)
        if WriteSlotValues(conf, prefix, {
            AnchorTarget = "FRAME",
            Anchor = "CENTER",
            OffsetX = 0,
            OffsetY = 0,
            SizeMode = ornament and "HEIGHT" or "FRAME",
            ResponsiveSize = true,
            EdgeAttach = ornament and "LEFT" or "FREE",
            Width = ornament and height or floor(math.min(600, max(72, (frameW + 20) / 0.82)) + 0.5),
            Height = height,
        }) then changed = true end
    end
    if not previous and WriteSlotValues(conf, prefix, TEXLAYER_PACK_STATIC_LOOK) then changed = true end
    return changed
end
M.TextureLayerPackItems = TEXLAYER_PACK_ITEMS

-- Resolved on the first layer write: every slider step refreshes the layers through it.
local RefreshUnitTextureLayers
local function RefreshTextureLayer(unit)
    RefreshUnitTextureLayers = RefreshUnitTextureLayers
        or MSUF.Require("MSUF_RefreshUnitTextureLayers", "Shell/Menu2/Model/MSUF_Menu2_Model_UnitTextureLayer.lua")
    RefreshUnitTextureLayers(unit)
end

-- The list shows all three masters simultaneously. Use the same slot keys, unit writer and refresh as the native cards.
function UP.SetTextureLayerShown(unit, slot, enabled, ctx)
    if M.BlockCombatAction() or not SLOT_PREFIXES[slot] or not UP.FrameEnabled(unit) then return false end
    local field = SLOT_PREFIXES[slot] .. "Enabled"
    if UP.ReadBool(unit, field, false) ~= enabled then
        UP.SetBool(unit, field, enabled, "MSUF2_TEXLAYER", { preview = true })
        RefreshTextureLayer(unit)
        M.RequestRefresh(ctx, "MSUF2_TEXLAYER_ENABLE")
    end
    return UP.ReadBool(unit, field, false) == enabled
end

-- The quick setups of one texture slot, run by the editor's Presets list (UP.OpenEditorTexturePresets). `ctx` only receives the
-- refresh request.
local function TexturePresets(ctx, unit, slot)
    local prefix = SLOT_PREFIXES[slot]
    local function Finish(changed, reason)
        if not changed then return false end
        if M.RequestUnitDomains then
            M.RequestUnitDomains(unit, reason, { preview = true, history = false })
        end
        RefreshTextureLayer(unit)
        if M.RequestRefresh then M.RequestRefresh(ctx, reason) end
        return true
    end
    local presets = {}
    function presets.Apply(values, reason)
        if M.BlockCombatAction and M.BlockCombatAction() then return false end
        return Finish(WriteSlotValues(UP.GetConf(unit), prefix, values), reason)
    end
    function presets.ApplyVectorScan()
        return presets.Apply(VECTOR_SCAN_PRESET, "MSUF2_TEXLAYER_MSUF_TEXTURE")
    end
    function presets.SetHighlight(enabled)
        if M.BlockCombatAction and M.BlockCombatAction() then return false end
        local conf = UP.GetConf(unit)
        local changed = ApplyHighlightTextureConfig(conf, prefix, enabled)
        if enabled and WriteSlotValues(conf, prefix, { Enabled = true }) then changed = true end
        return Finish(changed, "MSUF2_TEXLAYER_HIGHLIGHT_TEXTURE")
    end
    function presets.CurrentPackValue()
        local conf = UP.GetConf(unit)
        if conf[prefix .. "SourceMode"] == "SHAREDMEDIA" then return nil end
        local texture = TEXLAYER_PACK_BY_PATH[tostring(conf[prefix .. "CustomTexturePath"] or "")]
        return texture and texture.value or nil
    end
    function presets.ApplyPackTexture(value)
        if M.BlockCombatAction and M.BlockCombatAction() then return false end
        local texture = TEXLAYER_PACK_BY_VALUE[value]
        if not texture then return false end
        local conf = UP.GetConf(unit)
        local function Write()
            return ApplyTexturePackConfig(conf, prefix, value, conf.width, conf.height)
        end
        local changed
        if type(M.RunWithHistory) == "function" then
            changed = M.RunWithHistory(M.TranslatedHistoryLabel(M.Format("Texture: %s", M.Tr(texture.text))),
                "unit:" .. unit .. ":texture-layer-texture:" .. slot, Write, unit)
        else
            changed = Write()
        end
        return Finish(changed == true, "MSUF2_TEXLAYER_MSUF_TEXTURE")
    end
    -- The list the editor offers: a preset applies at once, the texture pack opens its own list.
    presets.list = {
        { label = "Text background", run = function() presets.Apply(TEXT_BACKGROUND_PRESET, "MSUF2_TEXLAYER_TEXT_BACKGROUND_PRESET") end },
        { label = "Highlight", run = function() presets.SetHighlight(true) end },
        { label = "MSUF textures", pack = true },
    }
    if unit == "player" then
        presets.list[#presets.list + 1] = { label = "Low HP", run = function() presets.Apply(LOW_HEALTH_PRESET, "MSUF2_TEXLAYER_LOW_HEALTH_PRESET") end }
    end
    if slot == 1 then
        presets.list[#presets.list + 1] = { label = "Compact combat frame", run = function()
            return presets.Apply(TextureLook(VECTOR_SCAN_PRESET, {
                Visibility = "FADE_OOC", Transition = unit == "target" and "RIGHT" or "LEFT",
                TransitionSpeed = 1.2, CombatRail = true, CombatLevel = true, ReturnFlash = true,
                CombatPortrait = not UP.GetConf(unit).portraitClickable,
            }), "MSUF2_TEXLAYER_COMPACT_PRESET")
        end }
    end
    return presets
end
UP.TexturePresets = TexturePresets
