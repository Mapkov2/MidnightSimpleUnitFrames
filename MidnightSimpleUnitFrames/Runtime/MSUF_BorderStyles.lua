--- Runtime/MSUF_BorderStyles.lua
--- Shared border-style catalog and the 8-piece edge renderer that draws them.
---
--- A "border style" is either the flat pixel ring MSUF has always drawn
--- (`SOLID`, one stretched WHITE8X8 quad) or an edgeFile: the Blizzard border
--- art format, a 256x32 sheet of eight 32x32 tiles that BackdropTemplate and
--- every LibSharedMedia `border` entry use.
---
--- Consumers here draw edgeFiles with plain textures instead of a
--- BackdropTemplate child frame. That keeps the caller in full control of the
--- draw layer (an aura shadow has to sit behind the icon, its border in front
--- of the button background), costs no extra frame per icon, and cannot
--- propagate frame protection up a parent chain. The UV table below is copied
--- from Blizzard_SharedXML/Backdrop.lua so any edgeFile authored for the
--- backdrop system renders identically here.
---
--- API:
---   MSUF.BorderStyles.List()                 -- ordered {value,text,...} items
---   MSUF.BorderStyles.FrameList(text)        -- grouped true-outline + texture items
---   MSUF.BorderStyles.NormalizeFrame(key)    -- frame key -> typed stored value
---   MSUF.BorderStyles.ResolveFrame(key)      -- key -> mode, render key, path
---   MSUF.BorderStyles.Resolve(key)           -- key -> texture path (nil = SOLID)
---   MSUF.BorderStyles.EdgeSize(key, size)    -- style-tuned edgeSize in px
---   MSUF.BorderStyles.Normalize(key)         -- unknown/missing -> "SOLID"
---   MSUF.BorderStyles.Apply(pieces, target, edge, r, g, b, a)
---   MSUF.BorderStyles.Create(owner, layer, subLayer, texture)

local addonName, MSUF = ...
local FILE = "Runtime/MSUF_BorderStyles.lua"
local Require, Optional = MSUF.Require, MSUF.Optional
local PreparePixelLayoutLeaf = MSUF.Util.PreparePixelLayoutLeaf
local SetRoundLayout = Require("MSUF_SetRoundLayoutToNearestPixel", FILE)
MSUF.BorderStyles = MSUF.BorderStyles or {}
local B = MSUF.BorderStyles

local type, tonumber, tostring = type, tonumber, tostring
local ipairs, pairs = ipairs, pairs
local math_max, math_min, math_floor = math.max, math.min, math.floor
local math_sqrt, math_atan2, math_abs = math.sqrt, math.atan2, math.abs
local table_sort = table.sort
local issecretvalue = issecretvalue

local MEDIA = "Interface\\AddOns\\" .. tostring(addonName or "MidnightSimpleUnitFrames") .. "\\Media\\Borders\\"

B.SOLID = "SOLID"
B.FRAME_BORDER = "border"
B.FRAME_TEXTURE = "texture"
B.FRAME_BORDER_PREFIX = "BORDER:"

-- Built-in styles, in dropdown order.
--
-- `edgeScale`/`minEdge` turn the user's 1..8 thickness slider into an edgeSize:
-- MSUF's own art is a smooth ramp that still reads at 3px, while Blizzard's
-- carved frames need room for the corner pieces or they smear.
--
-- `placement` decides where the band sits relative to the icon:
--   "outer" (default) -- straddles the icon edge, drawn behind the icon, i.e.
--                        a frame around it. This is what edgeFile art expects.
--   "inner"           -- sits wholly inside the icon and is drawn on top of it,
--                        shading the artwork's edges rather than framing it.
local BUILTIN = {
    { value = "SOLID",   text = "Solid" },
    { value = "GLOW",    text = "Soft Glow",  path = MEDIA .. "msuf_aura_border_glow.tga",
      edgeScale = 3, minEdge = 3 },
    { value = "SHADOW",  text = "Shadow",     path = MEDIA .. "msuf_aura_border_inner_shadow.tga",
      edgeScale = 2, minEdge = 2, placement = "inner" },
    { value = "BLIZZARD", text = "Blizzard Tooltip", path = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeScale = 4, minEdge = 8 },
    { value = "DIALOG",  text = "Blizzard Dialog",   path = "Interface\\DialogFrame\\UI-DialogBox-Border",
      edgeScale = 4, minEdge = 10 },
    { value = "ACHIEVEMENT", text = "Blizzard Achievement", path = "Interface\\AchievementFrame\\UI-Achievement-WoodBorder",
      edgeScale = 4, minEdge = 10 },
}
local BUILTIN_BY_KEY = {}
for _, entry in ipairs(BUILTIN) do BUILTIN_BY_KEY[entry.value] = entry end

-- LibSharedMedia borders arrive under an "LSM:" prefix so a media name can
-- never collide with a built-in key. Skipped entries either duplicate a
-- built-in or are backgrounds that render as noise at icon scale. LSM names
-- are shown exactly as their author registered them.
local LSM_SKIP = {
    ["None"] = true,
    ["Blizzard Tooltip"] = true,
    ["Blizzard Dialog"] = true,
    ["Blizzard Achievement Wood"] = true,
}

local DEFAULT_EDGE_SCALE, DEFAULT_MIN_EDGE = 4, 8

local GetLSM = Require("MSUF_GetSharedMedia", FILE)
-- Loads before this file; read once.
local IsKnownFileAsset = Require("MSUF_IsKnownFileAsset", FILE)

local function AssetAllowed(path)
    if type(path) ~= "string" or path == "" then return nil end
    if IsKnownFileAsset(path) == false then return nil end
    return path
end

--- Ordered dropdown items: built-ins first, then LibSharedMedia borders A-Z.
--- Rebuilt on every call because LSM media can be registered by other addons
--- after login; the menu only calls this while a dropdown is opening.
function B.List()
    local items = {}
    for _, entry in ipairs(BUILTIN) do
        items[#items + 1] = { value = entry.value, text = entry.text, texturePath = "edge" }
    end
    local lsm = GetLSM()
    local hash = lsm and type(lsm.HashTable) == "function" and lsm:HashTable("border") or nil
    if type(hash) == "table" then
        local names = {}
        for name in pairs(hash) do
            if type(name) == "string" and name ~= "" and not LSM_SKIP[name] then
                names[#names + 1] = name
            end
        end
        table_sort(names, function(a, b) return a:lower() < b:lower() end)
        for _, name in ipairs(names) do
            items[#items + 1] = { value = "LSM:" .. name, text = name, translate = false }
        end
    end
    return items
end


local function StatusbarItems()
    local items = Require("MSUF_StatusBarTextureItems", FILE)()
    return type(items) == "table" and items or nil
end

--- Frame outlines keep their historic empty-string value for the solid-color
--- ring. True edgeFiles get a prefix; existing statusbar values stay unchanged.
function B.FrameList(solidText)
    local items = {
        { text = "True Outline", header = true, disabled = true, translate = false, texturePath = "frame" },
        { value = "", text = solidText or "None (solid color)" },
    }
    local styles = B.List()
    for i = 1, #styles do
        local item = styles[i]
        if item.value ~= B.SOLID then
            items[#items + 1] = {
                value = B.FRAME_BORDER_PREFIX .. item.value,
                text = item.text,
                translate = item.translate,
            }
        end
    end
    items[#items + 1] = { text = "Texture", header = true, disabled = true, translate = false }
    local textures = StatusbarItems()
    for i = 1, #(textures or {}) do
        local item = textures[i]
        if type(item) == "table" and item.value ~= "" then items[#items + 1] = item end
    end
    return items
end

--- Keep statusbar keys backward-compatible; only true outlines are typed.
function B.NormalizeFrame(key)
    if type(key) ~= "string" or key == "" or key == B.SOLID or key == "None" then return "" end
    key = key:match("^TEXTURE:(.+)$") or key -- short-lived development format
    local borderKey = key:match("^" .. B.FRAME_BORDER_PREFIX .. "(.+)$")
    if not borderKey then return key end
    borderKey = B.Normalize(borderKey)
    return borderKey == B.SOLID and "" or B.FRAME_BORDER_PREFIX .. borderKey
end

--- Resolve the selected renderer contract. Texture keys deliberately remain
--- the same values used everywhere else in MSUF's statusbar library.
function B.ResolveFrame(key)
    local normalized = B.NormalizeFrame(key)
    if normalized == "" then return nil, "", nil end
    local borderKey = normalized:match("^" .. B.FRAME_BORDER_PREFIX .. "(.+)$")
    if borderKey then
        local texture = B.Resolve(borderKey)
        return texture and B.FRAME_BORDER or nil, borderKey, texture
    end
    local resolve = Optional("MSUF_ResolveStatusbarTextureKey")
    local texture = type(resolve) == "function" and AssetAllowed(resolve(normalized)) or nil
    return texture and B.FRAME_TEXTURE or nil, normalized, texture
end

--- Style key -> texture path. Returns nil for SOLID and for anything that no
--- longer resolves (a media addon the user uninstalled), which callers treat
--- as "fall back to the flat ring" rather than drawing nothing.
function B.Resolve(key)
    if type(key) ~= "string" or key == "" or key == B.SOLID then return nil end
    local entry = BUILTIN_BY_KEY[key]
    if entry then return AssetAllowed(entry.path) end
    if key:find("Interface\\", 1, true) == 1 then return AssetAllowed(key) end
    local name = key:match("^LSM:(.+)$")
    if name then
        local lsm = GetLSM()
        if lsm and type(lsm.Fetch) == "function" then
            return AssetAllowed(lsm:Fetch("border", name, true))
        end
    end
    return nil
end

--- Style key is usable only if it is SOLID or currently resolves to a file.
function B.Normalize(key)
    if type(key) ~= "string" or key == "" then return B.SOLID end
    if key == B.SOLID then return B.SOLID end
    if B.Resolve(key) then return key end
    return B.SOLID
end

--- "inner" for styles that shade the icon itself, "outer" for frames around it.
--- Callers use this to pick the draw layer and whether to inset the band.
function B.Placement(key)
    local entry = BUILTIN_BY_KEY[key]
    return entry and entry.placement == "inner" and "inner" or "outer"
end

--- Turn the shared 1..8 thickness into the edgeSize this style wants.
function B.EdgeSize(key, thickness)
    thickness = math_max(1, math_min(64, math_floor((tonumber(thickness) or 1) + 0.5)))
    local entry = BUILTIN_BY_KEY[key]
    local scale = entry and entry.edgeScale or DEFAULT_EDGE_SCALE
    local minEdge = entry and entry.minEdge or DEFAULT_MIN_EDGE
    return math_max(minEdge, thickness * scale)
end

-- Inset art on short frames keeps adjacent corner cells from crossing.
function B.FitFrameEdge(edge, width, height)
    if width > 0 then edge = math_min(edge, math_max(1, width * 0.5)) end
    if height > 0 then edge = math_min(edge, math_max(1, height * 0.5)) end
    return edge
end

-------------------------------------------------------------------------------
--  8-piece edge renderer
-------------------------------------------------------------------------------

-- Blizzard_SharedXML/Backdrop.lua, textureUVs. coordStart is the 1/16 inset
-- that keeps bilinear filtering from bleeding neighbouring tiles together.
local COORD_START = 0.0625
local COORD_END = 1 - COORD_START

-- Piece order matches Create()'s return table: 1 TL, 2 TR, 3 BL, 4 BR,
-- 5 top, 6 bottom, 7 left, 8 right.
local CORNER_UV = {
    [1] = { 0.5078125, 0.6171875 },
    [2] = { 0.6328125, 0.7421875 },
    [3] = { 0.7578125, 0.8671875 },
    [4] = { 0.8828125, 0.9921875 },
}
local EDGE_U = {
    [5] = { 0.2578125, 0.3671875 },  -- top
    [6] = { 0.3828125, 0.4921875 },  -- bottom
    [7] = { 0.0078125, 0.1171875 },  -- left
    [8] = { 0.1328125, 0.2421875 },  -- right
}

--- Edge UVs deliberately run past 1 so patterned edgeFile art repeats instead
--- of clamping its last texel across the strip.  Blizzard's PTR
--- BackdropTemplate passes tiling for both axes when it assigns edge art; keep
--- that contract on the four strips only.  Corners never leave their 0..1 tile
--- and stay clamped.
local function SetPieceTexture(piece, texture, repeatEdge)
    if not piece then return end
    if repeatEdge then
        piece:SetTexture(texture, "REPEAT", "REPEAT")
    else
        piece:SetTexture(texture)
    end
end

--- Anchors region (its points already cleared) over target: all of it for
--- FULL, or a thickness-wide strip along the TOP, BOTTOM, LEFT or RIGHT edge.
--- The dispel overlays of both aura backends and the menu previews use it.
function B.LayoutEdgeStrip(region, target, style, thickness)
    if style == "TOP" then
        region:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
        region:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
        region:SetHeight(thickness)
    elseif style == "BOTTOM" then
        region:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
        region:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
        region:SetHeight(thickness)
    elseif style == "LEFT" then
        region:SetPoint("TOPLEFT", target, "TOPLEFT", 0, 0)
        region:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", 0, 0)
        region:SetWidth(thickness)
    elseif style == "RIGHT" then
        region:SetPoint("TOPRIGHT", target, "TOPRIGHT", 0, 0)
        region:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 0, 0)
        region:SetWidth(thickness)
    else
        region:SetAllPoints(target)
    end
end

-- A one-unit solid edge needs neither corner artwork nor a backdrop resize handler.
-- Only the horizontal lines cover the corners, including for translucent colors.
function B.PaintLineBorder(owner, r, g, b, a)
    local lines = owner._msufBorderLines
    if not lines then
        lines = {}
        for i = 1, 4 do
            local line = PreparePixelLayoutLeaf(owner:CreateTexture(nil, "BORDER"))
            if i <= 2 then
                local side = i == 1 and "TOP" or "BOTTOM"
                line:SetPoint(side .. "LEFT", owner, side .. "LEFT", 0, 0)
                line:SetPoint(side .. "RIGHT", owner, side .. "RIGHT", 0, 0)
                line:SetHeight(1)
            else
                local side = i == 3 and "LEFT" or "RIGHT"
                line:SetPoint("TOP" .. side, owner, "TOP" .. side, 0, -1)
                line:SetPoint("BOTTOM" .. side, owner, "BOTTOM" .. side, 0, 1)
                line:SetWidth(1)
            end
            lines[i] = line
        end
        owner._msufBorderLines = lines
    elseif lines.r == r and lines.g == g and lines.b == b and lines.a == a then
        return
    end
    lines.r, lines.g, lines.b, lines.a = r, g, b, a
    for i = 1, 4 do lines[i]:SetColorTexture(r, g, b, a) end
end

--- Create the eight textures for one owner. `layer`/`subLayer` place the whole
--- border at the requested owner layer; `texture` is the resolved edgeFile.
function B.Create(owner, layer, subLayer, texture, framePixelGeometry)
    if not (owner and owner.CreateTexture) then return nil end
    local pieces = {}
    for i = 1, 8 do
        local tex = PreparePixelLayoutLeaf(owner:CreateTexture(nil, layer or "OVERLAY", nil, subLayer or 0), framePixelGeometry)
        if framePixelGeometry then SetRoundLayout(tex, false) end
        if texture then SetPieceTexture(tex, texture, i > 4) end
        pieces[i] = tex
    end
    for i = 1, 4 do
        local u = CORNER_UV[i]
        pieces[i]:SetTexCoord(u[1], COORD_START, u[1], COORD_END, u[2], COORD_START, u[2], COORD_END)
    end
    return pieces
end

--- Point the existing pieces at a different edgeFile.
function B.SetTexture(pieces, texture)
    if not pieces then return end
    for i = 1, 8 do
        SetPieceTexture(pieces[i], texture, i > 4)
    end
end

-- Protected highlight channels go straight to the native color sink.
local function NativeChannel(value)
    if issecretvalue and issecretvalue(value) then return value end
    return value or 1
end

--- The top and bottom strips span between their corner pieces.
local function AnchorTopBottomStrips(pieces, edge)
    pieces[5]:SetPoint("TOPLEFT", pieces[1], "TOPRIGHT")
    pieces[5]:SetPoint("TOPRIGHT", pieces[2], "TOPLEFT")
    pieces[5]:SetHeight(edge)
    pieces[6]:SetPoint("BOTTOMLEFT", pieces[3], "BOTTOMRIGHT")
    pieces[6]:SetPoint("BOTTOMRIGHT", pieces[4], "BOTTOMLEFT")
    pieces[6]:SetHeight(edge)
end

function B.AnchorFramePieces(pieces, target, edge, out, snappedEdge)
    -- Adjacent pieces share coordinates from the same owner so native
    -- rounding gives them the same seam at each corner.
    local bands = target._msufBorderBands
    if bands then edge, out = bands[edge] or edge, bands[out] or out end
    edge = snappedEdge or edge
    local inner = edge - out
    pieces[1]:SetPoint("TOPLEFT", target, "TOPLEFT", -out, out)
    pieces[1]:SetPoint("BOTTOMRIGHT", target, "TOPLEFT", inner, -inner)
    pieces[2]:SetPoint("TOPLEFT", target, "TOPRIGHT", -inner, out)
    pieces[2]:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", out, -inner)
    pieces[3]:SetPoint("TOPLEFT", target, "BOTTOMLEFT", -out, inner)
    pieces[3]:SetPoint("BOTTOMRIGHT", target, "BOTTOMLEFT", inner, -out)
    pieces[4]:SetPoint("TOPLEFT", target, "BOTTOMRIGHT", -inner, inner)
    pieces[4]:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", out, -out)
    pieces[5]:SetPoint("TOPLEFT", target, "TOPLEFT", inner, out)
    pieces[5]:SetPoint("BOTTOMRIGHT", target, "TOPRIGHT", -inner, -inner)
    pieces[6]:SetPoint("TOPLEFT", target, "BOTTOMLEFT", inner, inner)
    pieces[6]:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", -inner, -out)
    pieces[7]:SetPoint("TOPLEFT", target, "TOPLEFT", -out, -inner)
    pieces[7]:SetPoint("BOTTOMRIGHT", target, "BOTTOMLEFT", inner, inner)
    pieces[8]:SetPoint("TOPLEFT", target, "TOPRIGHT", -inner, -inner)
    pieces[8]:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", out, inner)
end

--- Lay the border out around `target`, `edge` pixels wide, centred on the
--- target rect edge -- the placement every edgeFile is authored for.
---
--- `width`/`height` are the target's pixel size, needed for the repeat coords.
--- `inset` pushes the band inward: 0 (default) straddles the edge, `edge / 2`
--- puts the band wholly inside the target with its outer boundary exactly on
--- the target edge, which is what an "inner" style wants.
function B.Apply(pieces, target, edge, width, height, r, g, b, a, inset, nativeFrameOutline, snappedEdge)
    if not (pieces and target) then return end
    width, height = tonumber(width) or 0, tonumber(height) or 0
    -- A band wider than the target is allowed: the corners then overlap and the
    -- strips between them collapse to zero width, but the corners already cover
    -- the whole run, so a shadow larger than a small icon still renders whole.
    edge = math_max(1, edge)
    local out = (edge * 0.5) - (tonumber(inset) or 0)

    for i = 1, 8 do pieces[i]:ClearAllPoints() end

    if nativeFrameOutline then
        B.AnchorFramePieces(pieces, target, edge, out, snappedEdge)
    else
        -- Corners hang `out` pixels past each target corner.
        pieces[1]:SetPoint("TOPLEFT", target, "TOPLEFT", -out, out)
        pieces[2]:SetPoint("TOPRIGHT", target, "TOPRIGHT", out, out)
        pieces[3]:SetPoint("BOTTOMLEFT", target, "BOTTOMLEFT", -out, -out)
        pieces[4]:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", out, -out)
        for i = 1, 4 do pieces[i]:SetSize(edge, edge) end

        AnchorTopBottomStrips(pieces, edge)
        pieces[7]:SetPoint("TOPLEFT", pieces[1], "BOTTOMLEFT")
        pieces[7]:SetPoint("BOTTOMLEFT", pieces[3], "TOPLEFT")
        pieces[7]:SetWidth(edge)
        pieces[8]:SetPoint("TOPRIGHT", pieces[2], "BOTTOMRIGHT")
        pieces[8]:SetPoint("BOTTOMRIGHT", pieces[4], "TOPRIGHT")
        pieces[8]:SetWidth(edge)
    end

    -- Repeat coords tile the edge art along its run, following
    -- BackdropTemplateMixin:SetupTextureCoordinates. The effective-scale factor
    -- Blizzard applies is deliberately dropped so a pattern tiles the same on
    -- every UI scale. Straight ramps (MSUF's own art) are uniform along that
    -- axis anyway, so the repeat is only visible on patterned Blizzard/LSM
    -- borders, where it is wanted.
    local repeatX = math_max(0, ((width + out * 2) / edge) - 2 - COORD_START)
    local repeatY = math_max(0, ((height + out * 2) / edge) - 2 - COORD_START)

    local u = EDGE_U[5]
    pieces[5]:SetTexCoord(u[1], repeatX, u[2], repeatX, u[1], COORD_START, u[2], COORD_START)
    u = EDGE_U[6]
    pieces[6]:SetTexCoord(u[1], repeatX, u[2], repeatX, u[1], COORD_START, u[2], COORD_START)
    u = EDGE_U[7]
    pieces[7]:SetTexCoord(u[1], COORD_START, u[1], repeatY, u[2], COORD_START, u[2], repeatY)
    u = EDGE_U[8]
    pieces[8]:SetTexCoord(u[1], COORD_START, u[1], repeatY, u[2], COORD_START, u[2], repeatY)

    -- When the band is at least as wide as the target (small icon, thick
    -- shadow), the corner pieces meet or overlap and the strips between them
    -- collapse to a non-positive run. Crossed anchors draw nothing, so hide
    -- those four regions outright instead of keeping degenerate quads alive.
    -- Unknown target size (width/height 0) keeps the strips: the anchors are
    -- target-relative and stay correct either way.
    r, g, b, a = NativeChannel(r), NativeChannel(g), NativeChannel(b), NativeChannel(a)
    local runX = width <= 0 or (width + out * 2) > (edge * 2)
    local runY = height <= 0 or (height + out * 2) > (edge * 2)
    for i = 1, 8 do
        pieces[i]:SetVertexColor(r, g, b, a)
    end
    for i = 1, 4 do pieces[i]:Show() end
    if runX then
        pieces[5]:Show()
        pieces[6]:Show()
    else
        pieces[5]:Hide()
        pieces[6]:Hide()
    end
    if runY then
        pieces[7]:Show()
        pieces[8]:Show()
    else
        pieces[7]:Hide()
        pieces[8]:Hide()
    end
    pieces._msufShown = true
end

--- Blizzard's own border art (game files, not addon media) gets its look from
--- carved corner and pattern pieces. Rounded and slanted frames keep those as
--- eight pieces; every other style there is drawn as rings along the shape.
--- Answers are kept per path, so a highlight swap in combat does no string work.
local blizzardArt = {}
function B.IsBlizzardArt(texture)
    if type(texture) ~= "string" then return false end
    local known = blizzardArt[texture]
    if known ~= nil then return known end
    local path = texture:lower():gsub("/", "\\")
    known = path:find("^interface\\") ~= nil and path:find("^interface\\addons\\") == nil
        and path ~= "interface\\buttons\\white8x8"
    blizzardArt[texture] = known
    return known
end

local function SetRepeatEdgeCoords(piece, index, run, edge)
    local u = EDGE_U[index]
    local repeats = math_max(0, (run / edge) - COORD_START)
    if index <= 6 then
        piece:SetTexCoord(u[1], repeats, u[2], repeats, u[1], COORD_START, u[2], COORD_START)
    else
        piece:SetTexCoord(u[1], COORD_START, u[1], repeats, u[2], COORD_START, u[2], repeats)
    end
end

--- Apply for a frame whose left and right sides may slant. Each inset moves
--- that corner inward along its horizontal edge (lt/lb: left top/bottom,
--- rt/rb: right top/bottom, in pixels); the corner pieces centre on the moved
--- corners and the side strips rotate to join them. With every inset zero
--- this is Apply. Slanted points are offsets from the target's TOPLEFT, so a
--- resize needs a new call; the caller re-lays the pieces out of combat.
function B.ApplySlanted(pieces, target, edge, width, height, lt, lb, rt, rb, r, g, b, a, inset)
    if not (pieces and target) then return end
    if pieces._msufSlanted then
        for i = 1, 8 do pieces[i]:SetRotation(0) end
        pieces._msufSlanted = nil
    end
    if lt == 0 and lb == 0 and rt == 0 and rb == 0 then
        return B.Apply(pieces, target, edge, width, height, r, g, b, a, inset)
    end
    width, height = tonumber(width) or 0, tonumber(height) or 0
    edge = math_max(1, edge)
    pieces._msufSlanted = true
    for i = 1, 8 do pieces[i]:ClearAllPoints() end

    -- Inset the corners along the horizontal and slanted edges. The slant
    -- clearance accounts for the full width of each axis-aligned corner tile.
    local cornerX = { lt, width - rt, lb, width - rb }
    inset = inset or 0
    if inset > 0 and height > 0 then
        local leftSlope, rightSlope = (lb - lt) / height, (rt - rb) / height
        local leftClearance = inset * (1 + math_abs(leftSlope))
        local rightClearance = inset * (1 + math_abs(rightSlope))
        cornerX[1], cornerX[3] = lt + leftClearance + inset * leftSlope, lb + leftClearance - inset * leftSlope
        cornerX[2] = width - rt - rightClearance + inset * rightSlope
        cornerX[4] = width - rb - rightClearance - inset * rightSlope
    end
    for i = 1, 4 do
        pieces[i]:SetSize(edge, edge)
        pieces[i]:SetPoint("CENTER", target, "TOPLEFT", cornerX[i], i <= 2 and -inset or inset - height)
    end

    -- Top and bottom stay horizontal between their corners.
    AnchorTopBottomStrips(pieces, edge)
    local topRun = cornerX[2] - cornerX[1] - edge
    local bottomRun = cornerX[4] - cornerX[3] - edge
    SetRepeatEdgeCoords(pieces[5], 5, topRun, edge)
    SetRepeatEdgeCoords(pieces[6], 6, bottomRun, edge)

    -- Sides run corner centre to corner centre, less half a corner at each
    -- end; a positive rotation is counter-clockwise, which moves the strip's
    -- bottom end to the right.
    local runs = { [5] = topRun, [6] = bottomRun }
    local sideHeight = math_max(0, height - 2 * inset)
    for i = 7, 8 do
        local top, bottom = cornerX[i == 7 and 1 or 2], cornerX[i == 7 and 3 or 4]
        local dx = bottom - top
        local run = math_sqrt(sideHeight * sideHeight + dx * dx) - edge
        runs[i] = run
        pieces[i]:SetSize(edge, math_max(0, run))
        pieces[i]:SetPoint("CENTER", target, "TOPLEFT", (top + bottom) * 0.5, -height * 0.5)
        pieces[i]:SetRotation(math_atan2(dx, sideHeight))
        SetRepeatEdgeCoords(pieces[i], i, run, edge)
    end

    r, g, b, a = NativeChannel(r), NativeChannel(g), NativeChannel(b), NativeChannel(a)
    for i = 1, 8 do
        pieces[i]:SetVertexColor(r, g, b, a)
        if i <= 4 or runs[i] > 0 then pieces[i]:Show() else pieces[i]:Hide() end
    end
    pieces._msufShown = true
end

function B.Hide(pieces)
    if not pieces or pieces._msufShown == false then return end
    for i = 1, 8 do
        if pieces[i] then pieces[i]:Hide() end
    end
    pieces._msufShown = false
end

MSUF.ExportPublic("MSUF_BorderStyles", B)
