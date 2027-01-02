-- Shared aura icon assets, shape normalization and the shape painters both
-- aura backends use; no client rendering policy.
local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Auras3/MSUF_Auras3_IconShape.lua")
local type, select = type, select
local math_floor, math_max, math_min = math.floor, math.max, math.min
local A3 = assert(MSUF.MSUF_Auras3)
local Shape = {}
A3.IconShape = Shape
Shape.MEDIA_ROOT = "Interface\\AddOns\\" .. tostring(addonName or "MidnightSimpleUnitFrames")
Shape.RECTANGLE = "RECTANGLE"
Shape.FOLLOW_PORTRAIT = "FOLLOW_PORTRAIT"
-- Some spell icons include a bevel in the artwork; keep it inside the crop.
function Shape.IconZoomInset(zoom)
    return math.max(0.07, (1 - 100 / zoom) * 0.5)
end
-- Center crop keeps square artwork undistorted in a rectangular aura slot.
function Shape.IconTexCoords(zoom, width, height)
    local inset = Shape.IconZoomInset(zoom or 100)
    width, height = math_max(1, width or 1), math_max(1, height or width or 1)
    if width == height then return inset, 1 - inset, inset, 1 - inset end
    local x, y = (1 - 2 * inset) / 2, (1 - 2 * inset) / 2
    if width > height then y = y * height / width else x = x * width / height end
    return .5 - x, .5 + x, .5 - y, .5 + y
end
-- Geometry is compiled per lane; unchanged refreshes need no UV calculation.
function Shape.ApplyIconZoom(texture, zoom, width, height)
    if texture._msufA3IconZoomKey == zoom and texture._msufA3IconWidth == width
        and texture._msufA3IconHeight == height then return end
    texture._msufA3IconZoomKey = zoom
    texture._msufA3IconWidth, texture._msufA3IconHeight = width, height
    texture:SetTexCoord(Shape.IconTexCoords(zoom, width, height))
end
function Shape.PreviewGeometry(metrics, lane)
    metrics.buttonWidth, metrics.buttonHeight = lane.buttonWidth, lane.buttonHeight
    metrics.stepX, metrics.stepY = lane.stepX, lane.stepY
    return metrics
end
local MASKS = Shape.MEDIA_ROOT .. "\\Media\\Masks\\"
local CIRCLE_HOLE = MASKS .. "portrait_model_hole_circle.tga"
Shape.MEDIA = {
    CIRCLE = {
        mask = MASKS .. "circle_mask.tga",
        hole = CIRCLE_HOLE,
        border = Shape.MEDIA_ROOT .. "\\Media\\Borders\\circle_ring_thin.tga",
    },
    ROUNDED = {
        mask = MASKS .. "rounded_mask.tga",
        hole = MASKS .. "portrait_model_hole_rounded.tga",
        border = Shape.MEDIA_ROOT .. "\\Media\\Borders\\msuf_portrait_ring_rounded.tga",
    },
    DIAMOND = {
        mask = MASKS .. "diamond_mask.tga",
        hole = MASKS .. "portrait_model_hole_diamond.tga",
        border = Shape.MEDIA_ROOT .. "\\Media\\Borders\\diamond_ring_thin.tga",
    },
    HEXAGON = {
        mask = "Interface\\AddOns\\Blizzard_SharedTalentUI\\talents-hexagon-mask.png",
        border = Shape.MEDIA_ROOT .. "\\Media\\ClassPower\\pip_hex_edge.tga",
        borderFill = MASKS .. "pandemic_hexagon.tga",
        hole = MASKS .. "pandemic_hole_hexagon.tga",
    },
    STAR = {
        mask = Shape.MEDIA_ROOT .. "\\Media\\Icons\\Shapes\\raid_star.tga",
        hole = MASKS .. "pandemic_hole_star.tga",
        -- The filled silhouette sits behind the masked icon and therefore
        -- becomes a clean outline at the configured outward pixel offsets.
        border = Shape.MEDIA_ROOT .. "\\Media\\Icons\\Shapes\\raid_star.tga",
        borderOuterOnly = true,
        desaturate = true,
    },
    BLIZZARD = {
        maskAtlas = "UI-HUD-UnitFrame-Player-Portrait-Mask",
        swipe = MASKS .. "circle_mask.tga",
        hole = CIRCLE_HOLE,
        border = Shape.MEDIA_ROOT .. "\\Media\\Borders\\circle_ring_thin.tga",
    },
}
Shape.VALID = {
    RECTANGLE = true, FOLLOW_PORTRAIT = true,
    CIRCLE = true, ROUNDED = true, DIAMOND = true, HEXAGON = true, STAR = true, BLIZZARD = true,
}
-- The icon a shaped frame's icons draw, by family, strength (1-5) and lean. Slanted: two opposite corners cut (lean 1
-- top-left and bottom-right, lean 2 the mirror), as deep as the frames' slant strength (bars.slantedBarStrength);
-- strength 3 is the original cut and ids. Rounded follows bars.roundedCornerStrength; strength 3 keeps ROUNDED and its
-- original assets. tools/generate_slanted_icon_shapes.py and tools/generate_rounded_icon_shapes.py make the media.
Shape.STEP_IDS = { ROUNDED = {}, SLANTED = {} }
Shape.SLANT_LEAN = {} -- slanted id -> its lean
Shape.ROUNDED_ID = {} -- rounded id -> true
for strength = 1, 5 do
    local step = strength == 3 and "" or "_S" .. strength
    local roundedId = "ROUNDED" .. step
    Shape.STEP_IDS.ROUNDED[strength] = { roundedId, roundedId }
    if strength ~= 3 then
        local file = step:lower() .. ".tga"
        Shape.MEDIA[roundedId] = {
            mask = MASKS .. "rounded_mask" .. file,
            hole = MASKS .. "pandemic_hole_rounded" .. file,
            border = Shape.MEDIA_ROOT .. "\\Media\\Borders\\msuf_portrait_ring_rounded" .. file,
        }
        Shape.VALID[roundedId] = true
    end
    Shape.ROUNDED_ID[roundedId] = true
    Shape.STEP_IDS.SLANTED[strength] = { "SLANTED" .. step, "SLANTED_MIRROR" .. step }
    for lean, mirror in ipairs({ "", "_mirror" }) do
        local id, file = Shape.STEP_IDS.SLANTED[strength][lean], mirror .. step:lower() .. ".tga"
        Shape.MEDIA[id] = {
            mask = MASKS .. "slanted_icon_mask" .. file,
            hole = MASKS .. "pandemic_hole_slanted" .. file,
            border = Shape.MEDIA_ROOT .. "\\Media\\Borders\\slanted_icon_ring" .. file,
        }
        Shape.VALID[id], Shape.SLANT_LEAN[id] = true, lean
    end
end
--- The id `shape` draws at `strength`: slanted keeps its lean, rounded takes the rounded step, any other shape stays.
function Shape.AtStrength(shape, strength)
    local lean = Shape.SLANT_LEAN[shape]
    if lean then return Shape.STEP_IDS.SLANTED[strength][lean] end
    if Shape.ROUNDED_ID[shape] then return Shape.STEP_IDS.ROUNDED[strength][1] end
    return shape
end

function Shape.Normalize(value, fallback)
    if Shape.VALID[value] then return value end -- what the profile stores
    value = type(value) == "string" and value:upper() or nil
    if value == "SQUARE" or value == "DEFAULT" or value == "NONE" then value = Shape.RECTANGLE end
    if value == "ROUND" then value = "CIRCLE" end
    if value == "HEX" then value = "HEXAGON" end
    if value == "FOLLOW" or value == "PORTRAIT" or value == "FOLLOWPORTRAIT" then value = Shape.FOLLOW_PORTRAIT end
    if Shape.VALID[value] then return value end
    fallback = type(fallback) == "string" and fallback:upper() or Shape.RECTANGLE
    if fallback == "SQUARE" or fallback == "DEFAULT" or fallback == "NONE" then fallback = Shape.RECTANGLE end
    return Shape.VALID[fallback] and fallback or Shape.RECTANGLE
end

function Shape.Resolve(value, portraitShape)
    local requested = Shape.Normalize(value)
    if requested ~= Shape.FOLLOW_PORTRAIT then return requested, requested end
    portraitShape = type(portraitShape) == "string" and portraitShape:upper() or Shape.RECTANGLE
    if portraitShape == "SQUARE" then portraitShape = Shape.RECTANGLE end
    if not Shape.MEDIA[portraitShape] then portraitShape = Shape.RECTANGLE end
    return portraitShape, requested
end

--- The shape a product's icons are set to. IconSkins loads after this file.
function Shape.SharedValue(shared, kind)
    local appearanceShapes = type(shared) == "table" and shared.appearanceIconShapes or nil
    local IconSkins = A3.IconSkins
    if IconSkins and IconSkins.frozen then
        local value = IconSkins.CommittedShape(kind, type(appearanceShapes) == "table" and appearanceShapes[kind] or nil)
        if value ~= nil then return value end
    elseif type(appearanceShapes) == "table" and appearanceShapes[kind] ~= nil then
        return appearanceShapes[kind]
    end
    -- Unset Externals follow the Buff shape.
    if kind == "externals" then return Shape.SharedValue(shared, "buff") end
    return kind == "playerDefensives" and "FOLLOW_PORTRAIT" or "RECTANGLE"
end

-- What the aura lanes of a unit frame take from its portrait, as one comparable value: only the values they read,
-- because a slider writes the others on every tick.
local function PortraitKey(use, portrait)
    if not (use and portrait) then return nil end
    local shape = tostring(portrait.shape)
    if use == "SHAPE" then return shape end
    -- A portrait that is off gives its place away unless the container keeps it.
    if portrait.enabled ~= true and use ~= "PLACE_KEPT" then return "OFF " .. shape end
    return table.concat({ tostring(portrait.enabled), tostring(portrait.width), tostring(portrait.height), shape,
        tostring(portrait.levelOffset) }, " ")
end

local function FollowsPortrait(shared, kind)
    return Shape.Normalize(Shape.SharedValue(shared, kind)) == Shape.FOLLOW_PORTRAIT
end

--- Both aura backends pass a compiled unit config through here: it keeps the portrait values it was built from. The preset
--- container (`preset`) can stand in the portrait's place, the icons of every lane can take its shape.
function Shape.StampPortrait(cfg, shared, preset, portrait)
    local lanes = cfg.lanes
    local use
    if preset and (lanes.custom4 or lanes.defensivePortrait or lanes.targetDotPortrait) then
        if preset.portraitIcon == true then
            use = preset.portraitPositionWhenDisabled == true and "PLACE_KEPT" or "PLACE"
        elseif FollowsPortrait(shared, cfg.unit == "player" and "playerDefensives" or "targetDots") then
            use = "SHAPE"
        end
    end
    if lanes.crowdControlPortrait then use = "PLACE" end
    if not use and (FollowsPortrait(shared, "buff") or FollowsPortrait(shared, "debuff")) then use = "SHAPE" end
    cfg.portraitUse, cfg.portraitKey = use, PortraitKey(use, portrait)
    return cfg
end

local function MissesPortrait(unit)
    local frame = A3._runtimeFrames and A3._runtimeFrames[unit]
    if not frame then
        -- Enabling CC can be the first aura work for this frame.
        local owner = MSUF.UF.frames and MSUF.UF.frames[unit]
        local portrait = owner and owner.MSUFSpec and owner.MSUFSpec.portrait
        return portrait and portrait.crowdControl == true and portrait.enabled == true or false
    end
    local cfg = frame and (frame._msufA3State and frame._msufA3State.config or frame.Auras and frame.Auras._msufA3Config)
    local portrait = frame and frame.MSUFSpec and frame.MSUFSpec.portrait
    if not portrait then return false end
    local active = portrait.crowdControl == true and portrait.enabled == true
    if active ~= (cfg ~= nil and cfg.lanes ~= nil and cfg.lanes.crowdControlPortrait ~= nil) then return true end
    return cfg and cfg.portraitUse and cfg.portraitKey ~= PortraitKey(cfg.portraitUse, portrait) or false
end

--- True when a live frame of this unit scope shows auras built from another portrait than its spec has now. The spec is
--- refilled in place by whoever refreshes the frame first, so only the applied config can tell.
function A3.AurasMissPortrait(scope)
    return A3.ForEachRuntimeUnit(scope, MissesPortrait)
end

A3.NormalizeAuraIconShape = Shape.Normalize
A3.ResolveAuraIconShape = Shape.Resolve
A3.AURA_ICON_SHAPE_RECTANGLE = Shape.RECTANGLE
A3.AURA_ICON_SHAPE_FOLLOW_PORTRAIT = Shape.FOLLOW_PORTRAIT

function Shape.ClearMask(region)
    if not region then return end
    local mask = region._msufA3AuraShapeMask
    if mask and region.RemoveMaskTexture then region:RemoveMaskTexture(mask) end
    region._msufA3AuraShapeMask = nil
end

function Shape.ApplyMask(region, mask)
    if not (region and region.AddMaskTexture) then return end
    if region._msufA3AuraShapeMask == mask then return end
    Shape.ClearMask(region)
    if mask then
        region:AddMaskTexture(mask)
        region._msufA3AuraShapeMask = mask
    end
end

--- Vanilla and TBC keep the pre-Dragonflight HUD art, so the Blizzard portrait
--- mask atlas may not exist there. SetAtlas raises on an unknown atlas name;
--- probe once per name and fall back to the shape's own circle media.
local atlasKnown = {}
function Shape.AtlasKnown(name)
    if type(name) ~= "string" or name == "" then return false end
    local known = atlasKnown[name]
    if known == nil then
        local api = C_Texture
        if api and type(api.GetAtlasInfo) == "function" then
            known = api.GetAtlasInfo(name) ~= nil
        else
            -- No probe API (test harness / very old client): keep the
            -- pre-guard behavior and let SetAtlas decide.
            known = true
        end
        atlasKnown[name] = known
    end
    return known
end

--- The shape mask on `owner`, created once and repointed to the shape's media.
function Shape.EnsureMask(owner, shape)
    local media = Shape.MEDIA[shape]
    if not (owner and media and owner.CreateMaskTexture) then return nil end
    local mask = owner._msufA3AuraShapeMask
    if not mask then
        mask = owner:CreateMaskTexture(nil, "BACKGROUND")
        owner._msufA3AuraShapeMask = mask
    end
    if media.maskAtlas and mask.SetAtlas and Shape.AtlasKnown(media.maskAtlas) then
        mask:SetAtlas(media.maskAtlas)
    else
        mask:SetTexture(media.mask or media.swipe)
    end
    mask:ClearAllPoints()
    mask:SetAllPoints(owner)
    mask:Show()
    return mask
end

--- The cooldown swipe in the shape's media, and its regions under `mask`.
function Shape.ApplyCooldownShape(cooldown, shape, mask)
    if not cooldown then return end
    local media = Shape.MEDIA[shape]
    if cooldown.SetSwipeTexture then
        cooldown:SetSwipeTexture(media and (media.swipe or media.mask) or "Interface\\Buttons\\WHITE8X8")
    end
    if not (cooldown.GetNumRegions and cooldown.GetRegions) then return end
    for index = 1, cooldown:GetNumRegions() do
        local region = select(index, cooldown:GetRegions())
        if mask then Shape.ApplyMask(region, mask) else Shape.ClearMask(region) end
    end
end

function A3.AuraShapeBorderPath(shape)
    local media = Shape.MEDIA[Shape.Normalize(shape)]
    return media and media.border or nil
end

--- Points `texture` at the shape's border ring (`useBorder`) or its filled
--- silhouette. Returns false for a shape without media.
function Shape.SetTexture(texture, shape, useBorder)
    local media = Shape.MEDIA[shape]
    if not (texture and media) then return false end
    if useBorder == true then
        texture:SetTexture(media.border)
    elseif media.maskAtlas and texture.SetAtlas and Shape.AtlasKnown(media.maskAtlas) then
        texture:SetAtlas(media.maskAtlas)
    else
        texture:SetTexture(media.swipe or media.mask)
    end
    if texture.SetDesaturated then texture:SetDesaturated(media.desaturate == true) end
    if texture.SetTexCoord then texture:SetTexCoord(0, 1, 0, 1) end
    return true
end

--- A shaped icon's border: up to eight stacked shape rings on `button`, inside
--- the icon on ARTWORK(7) for an inner style, else outside on BORDER(-1).
--- Shape.ApplyIconBorder draws it for a shaped icon.
function Shape.ApplyBorderRings(button, style, shape)
    local rings = button._msufA3ShapedStyleBorders
    if not (style and style.borderEnabled) then
        for i = 1, rings and #rings or 0 do rings[i]:Hide() end
        return
    end
    rings = rings or {}
    button._msufA3ShapedStyleBorders = rings
    local media = Shape.MEDIA[shape]
    local inner = style.borderPlacement == "inner" and not (media and media.borderOuterOnly)
    local count = math_max(1, math_min(8, math_floor((style.borderThickness or 1) + 0.5)))
    for i = 1, count do
        local ring = rings[i]
        if not ring then
            ring = PixelLayoutRegion(button:CreateTexture(nil, inner and "ARTWORK" or "BORDER", nil, inner and 7 or -1))
            rings[i] = ring
        elseif ring.SetDrawLayer then
            ring:SetDrawLayer(inner and "ARTWORK" or "BORDER", inner and 7 or -1)
        end
        if not Shape.SetTexture(ring, shape, true) then
            ring:Hide()
            return
        end
        local inset = inner and (i - 1) or -i
        ring:ClearAllPoints()
        ring:SetPoint("TOPLEFT", button, "TOPLEFT", inset, -inset)
        ring:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -inset, inset)
        ring:SetVertexColor(style.borderR, style.borderG, style.borderB, style.borderA)
        ring:Show()
    end
    for i = count + 1, #rings do rings[i]:Hide() end
end

--- Recolours the rings Shape.ApplyBorderRings drew on `button`, for a border
--- whose colour changes while it shows (the Focus Kick ready colour). No rings:
--- nothing to do.
function Shape.TintBorderRings(button, r, g, b, a)
    local rings = button._msufA3ShapedStyleBorders
    for i = 1, rings and #rings or 0 do rings[i]:SetVertexColor(r, g, b, a) end
end

--- Stamps `shape` on an aura icon: the shape mask on `owner` over every texture
--- in `...`, the cooldown swipe in the shape's media, and
--- owner._msufA3IconShape. Returns the normalized shape. Cold path only.
---
--- The two backends differ only on a RECTANGLE icon that was never shaped,
--- which `leaveUnshapedRectangle` selects:
--- * Mainline passes true (A3.ApplyAuraIconShape in
---   Auras3/Runtime/MSUF_Auras3_Runtime_Appearance.lua): a native AuraButton
---   keeps the swipe and regions Blizzard created, and no mask is made.
--- * Classic passes false (Game/Classic/Auras/MSUF_Auras3_Visuals.lua): its own
---   buttons always take the flat WHITE8X8 swipe, which replaces the colour
---   swipe of Classic's CooldownFrameTemplate (0, 0, 0, 0.8 in
---   Blizzard_FrameXMLUtil/Classic/Cooldown.xml), so skipping it would change
---   how dark an unshaped Classic swipe draws.
function Shape.ApplyIconShape(owner, shape, cooldown, leaveUnshapedRectangle, ...)
    if not owner then return Shape.RECTANGLE end
    shape = Shape.Normalize(shape)
    if leaveUnshapedRectangle and shape == Shape.RECTANGLE then
        local previousShape = owner._msufA3IconShape
        if previousShape == nil or previousShape == Shape.RECTANGLE then
            owner._msufA3IconShape = Shape.RECTANGLE
            return Shape.RECTANGLE
        end
    end
    local mask = shape ~= Shape.RECTANGLE and Shape.EnsureMask(owner, shape) or nil
    if not mask and owner._msufA3AuraShapeMask then owner._msufA3AuraShapeMask:Hide() end
    for index = 1, select("#", ...) do
        local texture = select(index, ...)
        if mask then Shape.ApplyMask(texture, mask) else Shape.ClearMask(texture) end
    end
    Shape.ApplyCooldownShape(cooldown, shape, mask)
    owner._msufA3IconShape = shape
    return shape
end

-- Shared icon style: the border and the shadow are edge bands straddling the
-- icon rect, drawn as eight plain textures by MSUF.BorderStyles. No
-- BackdropTemplate child frame, so the aura button keeps its draw layers and
-- cannot pick up frame protection from a child. Live Mainline buttons draw it
-- in initializeFrame (Runtime_ButtonVisuals PrepareStage.ApplyIconStyle),
-- Classic buttons in their layout pass, and both backends' previews through
-- A3.ApplyIconStylePreview.
local ICON_SHADOW_TEXTURE = Shape.MEDIA_ROOT .. "\\Media\\Borders\\msuf_aura_border_shadow.tga"

--- Soft drop shadow behind the icon. `shadowSize` is the visible extent in
--- pixels, so the band is twice that: its inner half hides behind the icon and
--- the whole falloff lands outside. A shaped icon gets one silhouette texture
--- instead. The shadow starts outside the border ring when both are on, so a
--- thick ring never eats the halo.
function Shape.ApplyIconShadow(button, style, size, shape)
    local BorderStyles = MSUF.BorderStyles
    local pieces = button._msufA3StyleShadow
    local shapedShadow = button._msufA3ShapedStyleShadow
    if shape and shape ~= Shape.RECTANGLE then
        if pieces and BorderStyles then BorderStyles.Hide(pieces) end
        if not (style and style.shadowEnabled) then
            if shapedShadow then shapedShadow:Hide() end
            return
        end
        if not shapedShadow then
            shapedShadow = PixelLayoutRegion(button:CreateTexture(nil, "BACKGROUND", nil, -7))
            button._msufA3ShapedStyleShadow = shapedShadow
        end
        if not Shape.SetTexture(shapedShadow, shape, false) then
            shapedShadow:Hide()
            return
        end
        local extent = (style.shadowSize or 0) + (style.borderEnabled and style.borderThickness or 0)
        shapedShadow:ClearAllPoints()
        shapedShadow:SetPoint("TOPLEFT", button, "TOPLEFT", -extent, extent)
        shapedShadow:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", extent, -extent)
        shapedShadow:SetVertexColor(style.shadowR, style.shadowG, style.shadowB, style.shadowA)
        shapedShadow:Show()
        return
    end
    if shapedShadow then shapedShadow:Hide() end
    if not (style and style.shadowEnabled and BorderStyles) then
        if pieces and BorderStyles then BorderStyles.Hide(pieces) end
        return
    end
    if not pieces then
        pieces = BorderStyles.Create(button, "BACKGROUND", -7, ICON_SHADOW_TEXTURE)
        button._msufA3StyleShadow = pieces
    end
    local extent = style.shadowSize + (style.borderEnabled and style.borderThickness or 0)
    BorderStyles.Apply(pieces, button, extent * 2, size, size,
        style.shadowR, style.shadowG, style.shadowB, style.shadowA)
end

--- Largest inner band we allow, as a share of the icon. An "inner" style shades
--- the artwork itself, so an unclamped thickness would black the icon out.
--- 0.3 matches the reach of the classic Masque shadow skins, whose dark band
--- covers a little under a third of the icon.
local ICON_INNER_BAND_MAX = 0.3

--- Border ring. SOLID keeps the original single stretched quad (one texture,
--- pixel-crisp at any thickness); every other style is an edgeFile band; a
--- shaped icon draws Shape.ApplyBorderRings.
---
--- Outer styles frame the icon: the band straddles its edge and draws behind
--- it at BORDER(-1). Inner styles (Shadow) shade the icon instead: the band
--- sits wholly inside and draws on top at ARTWORK(7), above the icon but still
--- below the OVERLAY dispel border.
function Shape.ApplyIconBorder(button, style, size, shape)
    local BorderStyles = MSUF.BorderStyles
    local flat = button._msufA3StyleBorder
    local pieces = button._msufA3StyleBorderPieces
    if shape and shape ~= Shape.RECTANGLE then
        if flat then flat:Hide() end
        if pieces and BorderStyles then BorderStyles.Hide(pieces) end
        return Shape.ApplyBorderRings(button, style, shape)
    end
    local rings = button._msufA3ShapedStyleBorders
    for i = 1, rings and #rings or 0 do rings[i]:Hide() end
    if not (style and style.borderEnabled) then
        if flat then flat:Hide() end
        if pieces and BorderStyles then BorderStyles.Hide(pieces) end
        return
    end
    local texture = style.borderTexture
    if texture and BorderStyles then
        if flat then flat:Hide() end
        local inner = style.borderPlacement == "inner"
        local edge = style.borderEdge or 8
        local inset = 0
        if inner then
            edge = math_max(1, math_min(edge, math_floor(size * ICON_INNER_BAND_MAX)))
            inset = edge * 0.5
        end
        if not pieces then
            pieces = BorderStyles.Create(button, inner and "ARTWORK" or "BORDER", inner and 7 or -1, texture)
            button._msufA3StyleBorderPieces = pieces
            button._msufA3StyleBorderInner = inner
        else
            if button._msufA3StyleBorderInner ~= inner then
                for i = 1, 8 do pieces[i]:SetDrawLayer(inner and "ARTWORK" or "BORDER", inner and 7 or -1) end
                button._msufA3StyleBorderInner = inner
            end
            BorderStyles.SetTexture(pieces, texture)
        end
        BorderStyles.Apply(pieces, button, edge, size, size,
            style.borderR, style.borderG, style.borderB, style.borderA, inset)
        return
    end
    if pieces and BorderStyles then BorderStyles.Hide(pieces) end
    if not flat then
        flat = PixelLayoutRegion(button:CreateTexture(nil, "BORDER", nil, -1))
        flat:SetTexture("Interface\\Buttons\\WHITE8X8")
        button._msufA3StyleBorder = flat
    end
    local extent = style.borderThickness
    flat:ClearAllPoints()
    flat:SetPoint("TOPLEFT", button, "TOPLEFT", -extent, extent)
    flat:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", extent, -extent)
    flat:SetVertexColor(style.borderR, style.borderG, style.borderB, style.borderA)
    flat:Show()
end

--- Stamps the shared icon style onto a button or a preview dummy with the same
--- painters live buttons use, so Edit Mode lanes and menu mocks stay
--- pixel-identical to the runtime on both backends. Cold path only; passing nil
--- (opted-out scope, bar-only lane) hides any pieces a previous stamp created.
local function ApplyPlain(button, style, size, shape)
    if not button then return end
    shape = Shape.Normalize(shape)
    Shape.ApplyIconShadow(button, style, size, shape)
    Shape.ApplyIconBorder(button, style, size, shape)
end

--- The same with skins: a style carrying a skin
--- (Auras3/MSUF_Auras3_IconSkins.lua) draws the skin instead of the user's
--- border and shadow; shaped icons always keep those. `height` and `width`
--- (optional) are the icon's real sides: a skin sizes its layers from the
--- width, keeps bands inside a flat icon and scales ring quads per axis with
--- the mask. A caller that sized the button first (the Classic layout) passes
--- none, and the button's own size is used. The user's border and shadow keep
--- `size`. A repaint of an unchanged skin writes nothing at all. Returns true
--- while a skin draws the look (previews lift their swipe and text over it).
local function ApplySkinned(button, style, size, shape, height, width)
    if not button then return false end
    shape = Shape.Normalize(shape)
    local skins, owned, unchanged = A3.IconSkins, false, false
    -- A style without a skin on a button that never drew one leaves at once.
    if skins and (style and style.skin or skins.states[button]) then
        owned, unchanged = skins.Paint(button, style, size, shape, height, width)
    end
    if owned and unchanged then return true end
    if owned then style = nil end
    Shape.ApplyIconShadow(button, style, size, shape)
    Shape.ApplyIconBorder(button, style, size, shape)
    return owned
end

-- Live buttons look the painter up on A3 at call time. Until a runtime compile
-- produces the first style that carries a skin (Shape.MarkSkinsLive), no live
-- icon can show or hide one, so profiles without skins keep the plain painter
-- and pay nothing for them; owners with their own fast path register a switch
-- (Shape.OnSkinsLive). The switch lasts for the session: a skin removed later
-- must still be hidden on every button it was drawn on, including Retail
-- containers that are parked and revived without a repaint, so a session that
-- used a skin keeps the skin-aware painters until the next reload. Previews
-- always paint with the skin-aware painter.
A3.ApplyIconStylePreview = ApplyPlain
A3.ApplyIconStyleSkinned = ApplySkinned
local liveSwitches = {}
function Shape.OnSkinsLive(switch)
    liveSwitches[#liveSwitches + 1] = switch
    if A3.ApplyIconStylePreview == ApplySkinned then switch() end
end
function Shape.MarkSkinsLive()
    A3.ApplyIconStylePreview = ApplySkinned
    for i = 1, #liveSwitches do liveSwitches[i]() end
end
