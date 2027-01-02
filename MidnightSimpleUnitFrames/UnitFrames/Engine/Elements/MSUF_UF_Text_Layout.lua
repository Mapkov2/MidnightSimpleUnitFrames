local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_UF_Text_Layout.lua")
local Text = MSUF and MSUF.UFText
if not Text then return end

-- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.

local CreateFrame = Text.CreateFrame
local UF = Text.UF
local tonumber = Text.tonumber
local floor = Text.floor
local max = Text.max
local abs = math.abs
local concat = table.concat
local tostring = tostring
-- RefreshNameCenterClipFit and ApplyTextColor run on the warm name/color path.
local type = type
local EMPTY_EVENTS = Text.EMPTY_EVENTS
local DrawSubLayer = Text.DrawSubLayer
local ClampFrameLayer = Text.ClampFrameLayer
local GetLayerBaseLevel = Text.GetLayerBaseLevel
local Layers = UF and UF.Layers or {}
local FrameElementLevel = Layers.FrameElementLevel
local SetFrameLevelCached = Text.SetFrameLevelCached
local SetShownCached = Text.SetShownCached
local SetTextCached = Text.SetTextCached
local SetFont = Text.SetFont
local ApplyNameTextColor = Text.ApplyNameTextColor
local ResolveHealthTextModes = Text.ResolveHealthTextModes
local CompileTextRuntime = Text.CompileTextRuntime
local SetHealthTextColor = Text.SetHealthTextColor
local UpdateHealthTextColor = Text.UpdateHealthTextColor
local RefreshNameRelativeStatusAnchors = MSUF.UFStatusRuntime and MSUF.UFStatusRuntime.RefreshNameRelativeAnchors
local issecretvalue = issecretvalue
local function LayoutText(fs, point, relPoint, x, y, justify, relativeTo)
  if not fs then
    return
  end
  x, y = tonumber(x) or 0, tonumber(y) or 0
  relativeTo = relativeTo or fs:GetParent()
  if fs._msufPoint ~= point or fs._msufRelPoint ~= relPoint or fs._msufRelativeTo ~= relativeTo or fs._msufX ~= x or fs._msufY ~= y then
    fs:ClearAllPoints()
    fs:SetPoint(point, relativeTo, relPoint, x, y)
    fs._msufPoint, fs._msufRelPoint, fs._msufRelativeTo, fs._msufX, fs._msufY = point, relPoint, relativeTo, x, y
  end
  if fs._msufJustifyH ~= justify then
    fs:SetJustifyH(justify)
    fs._msufJustifyH = justify
  end
end

local VALID_TEXT_POINTS = {
  TOPLEFT = true, TOP = true, TOPRIGHT = true,
  LEFT = true, CENTER = true, RIGHT = true,
  BOTTOMLEFT = true, BOTTOM = true, BOTTOMRIGHT = true,
}

local function DirectTextPoint(value, fallback)
  value = type(value) == "string" and value:upper() or nil
  if value == "NAMELEFT" then
    return "LEFT"
  elseif value == "NAMERIGHT" then
    return "RIGHT"
  end
  if value and VALID_TEXT_POINTS[value] then
    return value
  end
  return fallback or "CENTER"
end

local function DirectJustify(point, fallback)
  point = tostring(point or ""):upper()
  if point:find("LEFT", 1, true) then
    return "LEFT"
  elseif point:find("RIGHT", 1, true) then
    return "RIGHT"
  elseif fallback then
    return fallback
  end
  return "CENTER"
end

local function LayoutDirectText(fs, text, prefix, fallbackPoint, fallbackRelPoint, fallbackX, fallbackY, fallbackJustify, relativeTo)
  local point = DirectTextPoint(text and text[prefix .. "Point"], fallbackPoint)
  local relPoint = DirectTextPoint(text and text[prefix .. "RelativePoint"], fallbackRelPoint or point)
  local x = tonumber(text and text[prefix .. "X"])
  local y = tonumber(text and text[prefix .. "Y"])
  if x == nil then x = fallbackX or 0 end
  if y == nil then y = fallbackY or 0 end
  LayoutText(fs, point, relPoint, x, y, DirectJustify(point, fallbackJustify), relativeTo)
end

local function SetTextRGBA(fs, r, g, b, a)
  if fs._msufTextR ~= r or fs._msufTextG ~= g or fs._msufTextB ~= b or fs._msufTextA ~= a then
    fs:SetTextColor(r, g, b, a)
    fs._msufTextR, fs._msufTextG, fs._msufTextB, fs._msufTextA = r, g, b, a
  end
end

local function ApplyTextColor(fs, color)
  if not (fs and type(color) == "table") then
    return
  end
  local r = tonumber(color.r or color[1])
  local g = tonumber(color.g or color[2])
  local b = tonumber(color.b or color[3])
  local a = color.a
  if a == nil then a = color[4] end
  a = tonumber(a) or 1
  if r == nil or g == nil or b == nil then
    return
  end
  SetTextRGBA(fs, r, g, b, a)
end

local function LayoutTextSpan(fs, relativeTo, leftX, rightX, y, justify, verticalPoint)
  if not (fs and relativeTo) then
    return
  end
  leftX, rightX, y = tonumber(leftX) or 0, tonumber(rightX) or 0, tonumber(y) or 0
  verticalPoint = verticalPoint == "TOP" and "TOP" or "CENTER"
  local leftPoint = verticalPoint == "TOP" and "TOPLEFT" or "LEFT"
  local rightPoint = verticalPoint == "TOP" and "TOPRIGHT" or "RIGHT"
  if fs._msufPoint ~= "SPAN"
    or fs._msufRelativeTo ~= relativeTo
    or fs._msufLeftX ~= leftX
    or fs._msufRightX ~= rightX
    or fs._msufY ~= y
    or fs._msufSpanVerticalPoint ~= verticalPoint then
    fs:ClearAllPoints()
    fs:SetPoint(leftPoint, relativeTo, leftPoint, leftX, y)
    fs:SetPoint(rightPoint, relativeTo, rightPoint, rightX, y)
    fs._msufPoint, fs._msufRelPoint, fs._msufRelativeTo = "SPAN", nil, relativeTo
    fs._msufLeftX, fs._msufRightX, fs._msufX, fs._msufY = leftX, rightX, nil, y
    fs._msufSpanVerticalPoint = verticalPoint
  end
  if fs._msufJustifyH ~= justify then
    fs:SetJustifyH(justify)
    fs._msufJustifyH = justify
  end
end

local function ResolveUnitNameAnchor(anchor, x)
  anchor = tostring(anchor or "TOPLEFT"):upper()
  x = tonumber(x) or 0
  -- 5.77 and the early 6.0 betas stored LEFT/CENTER/RIGHT while rendering
  -- them on the top edge. Keep those aliases as a defensive runtime fallback;
  -- normalized profiles use TOP* for that legacy geometry and FRAME* for the
  -- newly selectable vertical-center row.
  if anchor == "LEFT" then anchor = "TOPLEFT"
  elseif anchor == "CENTER" then anchor = "TOP"
  elseif anchor == "RIGHT" then anchor = "TOPRIGHT" end

  if anchor == "TOPRIGHT" then
    return "TOPRIGHT", "TOPRIGHT", -x, "RIGHT", anchor
  elseif anchor == "TOP" then
    return "TOP", "TOP", x, "CENTER", anchor
  elseif anchor == "FRAMELEFT" then
    return "LEFT", "LEFT", x, "LEFT", anchor
  elseif anchor == "FRAMECENTER" then
    return "CENTER", "CENTER", x, "CENTER", anchor
  elseif anchor == "FRAMERIGHT" then
    return "RIGHT", "RIGHT", -x, "RIGHT", anchor
  end
  return "TOPLEFT", "TOPLEFT", x, "LEFT", "TOPLEFT"
end

local function SetTextLayer(fs, layer)
  if fs and fs.SetDrawLayer then
    local sub = DrawSubLayer(layer, 5)
    if fs._msufDrawLayer ~= sub then
      fs:SetDrawLayer("OVERLAY", sub)
      fs._msufDrawLayer = sub
    end
  end
end

local function LayoutName(fs, spec, text)
  if not fs then
    return
  end
  local x = tonumber(text and text.nameX) or 4
  local y = tonumber(text and text.nameY) or -4
  local point, relPoint, resolvedX, justify = ResolveUnitNameAnchor(text and text.nameAnchor, x)
  LayoutText(fs, point, relPoint, resolvedX, y, justify)
  SetTextLayer(fs, tonumber(text and text.nameLayer) or 5)
end

local function BarTextHealthAnchor(frame)
  return frame and (frame.hpBar or frame.Health or frame.health) or frame
end

local function BarTextPowerAnchor(frame, power)
  if power and power.enabled == true then
    if power.detached == true and power.textOnDetached ~= true then
      return BarTextHealthAnchor(frame)
    end
    return frame and (frame.targetPowerBar or frame.powerBar or frame.Power or frame.power) or BarTextHealthAnchor(frame)
  end
  return BarTextHealthAnchor(frame)
end

local function LayoutBarAnchoredName(frame, spec, text)
  local fs = frame and frame.nameText
  if not fs then
    return
  end
  local health = text and text.nameAnchorToFrame == true and frame or BarTextHealthAnchor(frame)
  local anchor = text and text.nameAnchor or "LEFT"
  local x = tonumber(text and text.nameX) or 0
  local y = tonumber(text and text.nameY) or 0
  local justify = (anchor == "TOP" or anchor == "CENTER") and "CENTER"
    or (anchor == "TOPRIGHT" or anchor == "RIGHT") and "RIGHT"
    or "LEFT"
  local rightX = justify == "LEFT" and -3 or (-3 + x)
  if justify == "LEFT" and text.nameRightInset and text.nameRightInset > 0 then
    rightX = rightX - math.min(text.nameRightInset, max(0, (spec and spec.width or 0) - 18 - x))
  end
  local verticalPoint = (anchor == "TOPLEFT" or anchor == "TOP" or anchor == "TOPRIGHT") and "TOP" or "CENTER"
  LayoutTextSpan(fs, health, 3 + x, rightX, y, justify, verticalPoint)
  SetTextLayer(fs, tonumber(text and text.nameLayer) or 5)
end

local function SetTextSlotShown(fs, show, mode)
  if fs then
    SetShownCached(fs, show == true and mode ~= "NONE")
  end
end

-- held: an opponent of the preparation room has no health or power yet.
local function ApplyValueSlotVisibility(frame, spec, text, powerEbonMight, held)
  local showHealth = not held and spec and spec.showHealthText ~= false
  local showPower = not held and spec and spec.showPowerText ~= false and not powerEbonMight
  local healthLeft, healthCenter, healthRight = ResolveHealthTextModes(text)
  SetTextSlotShown(frame.hpTextLeft, showHealth, healthLeft)
  SetTextSlotShown(frame.hpTextCenter, showHealth, healthCenter)
  SetTextSlotShown(frame.hpTextRight, showHealth, healthRight)
  SetTextSlotShown(frame.powerTextLeft, showPower, text.powerLeft)
  SetTextSlotShown(frame.powerTextCenter, showPower, text.powerCenter)
  SetTextSlotShown(frame.powerTextRight, showPower, text.powerRight)
end

-- The preparation display takes and returns the value slots without a new layout.
function Text.SetArenaPrepHeld(frame, held)
  if frame._msufArenaPrepHeld == held then return end
  frame._msufArenaPrepHeld = held
  local spec = frame.MSUFSpec
  ApplyValueSlotVisibility(frame, spec, spec.text or EMPTY_EVENTS, frame._msufPowerEbonMight == true, held)
end

local function EnsureDotsFS(frame, key, template, layer)
  local fs = frame and frame[key]
  if fs then
    return fs
  end
  local parent = frame and frame.MSUFNameTextLayer or frame
  if not parent then
    return nil
  end
  fs = PixelLayoutRegion(parent:CreateFontString(nil, "OVERLAY", template or "GameFontNormal"))

  fs:SetText("..")
  fs:SetJustifyH("CENTER")
  if fs.SetWordWrap then
    fs:SetWordWrap(false)
  end
  if fs.SetNonSpaceWrap then
    fs:SetNonSpaceWrap(false)
  end
  -- Dots that appear after the frame's opacity was applied start with the opacity of the name.
  local alpha = frame._msufAlphaLastFG
  if alpha then
    fs:SetAlpha(alpha)
    fs._msufAlphaText = alpha
  end
  frame[key] = fs
  SetTextLayer(fs, layer)
  return fs
end

local function HideDots(fs)
  if fs then
    fs:Hide()
    fs._msufShown = nil
  end
end

local function EnsureClipFrame(frame, key, layer)
  local clip = frame and frame[key]
  if clip then
    return clip
  end
  local parent = frame and frame.MSUFNameTextLayer or frame
  if not parent then
    return nil
  end
  clip = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
  clip:EnableMouse(false)
  if clip.SetClipsChildren then
    clip:SetClipsChildren(true)
  end
  frame[key] = clip
  if frame.GetFrameLevel and clip.SetFrameLevel then
    local level = (FrameElementLevel and FrameElementLevel(frame, layer, 5, 8)) or (GetLayerBaseLevel(frame) + 10 + ClampFrameLayer(layer, 5))
    SetFrameLevelCached(clip, level)
  end
  return clip
end

local function LayoutDots(dots, fs, side)
  if not (dots and fs) then
    return
  end
  dots:ClearAllPoints()
  if side == "LEFT" then
    dots:SetPoint("RIGHT", fs, "LEFT", -1, 0)
  else
    dots:SetPoint("LEFT", fs, "RIGHT", 1, 0)
  end
  dots:Show()
  dots._msufShown = true
end

-- The separator follows the glyph edge when the name region is wider than
-- its text. The invisible auto-width name twin supplies that edge.
local function AnchorInlineToName(frame, visible)
  local name = frame and frame.nameText
  local sep = frame and frame.totInlineSep
  if frame and frame._msufDirectInlineRight == true then
    local suffix = frame.totInlineText
    local point, relPoint, x, y, relativeTo
    if visible == false then
      point, relPoint, x, y, relativeTo = suffix._msufPoint, suffix._msufRelPoint, suffix._msufX, suffix._msufY, suffix._msufRelativeTo
    else
      point, relPoint, x, y, relativeTo = "RIGHT", "LEFT", 0, 0, sep
    end
    LayoutText(name, point, relPoint, x, y, "RIGHT", relativeTo)
    if frame._msufNameAnchorTextActive == true then
      LayoutText(frame._msufNameAnchorText, point, relPoint, x, y, "RIGHT", relativeTo)
    end
    return
  end
  if visible == false then return end
  if not (frame and frame._msufInlineAnchorDynamic == true and name and sep) then
    return
  end
  local target = frame._msufNameAnchorTextActive == true and frame._msufNameAnchorText or name
  if sep._msufPoint ~= "LEFT" or sep._msufRelPoint ~= "RIGHT" or sep._msufRelativeTo ~= target
    or sep._msufX ~= 0 or sep._msufY ~= 0 then
    sep:ClearAllPoints()
    sep:SetPoint("LEFT", target, "RIGHT", 0, 0)
    sep._msufPoint, sep._msufRelPoint, sep._msufRelativeTo, sep._msufX, sep._msufY = "LEFT", "RIGHT", target, 0, 0
  end
end

local function AnchorInlineToNameClip(frame)
  local clip = frame and frame._msufNameInlineClip
  local name = frame and frame.nameText
  local sep = frame and frame.totInlineSep
  if not (clip and name and sep) then
    return false
  end
  if frame._msufNameCenterClip == true then
    -- Centered mode re-anchors the name FontString per name (fit vs overflow),
    -- so hang the inline text off the stable clip window edge instead.
    if sep._msufPoint ~= "LEFT" or sep._msufRelPoint ~= "RIGHT" or sep._msufRelativeTo ~= clip or sep._msufX ~= 4 or sep._msufY ~= 0 then
      sep:ClearAllPoints()
      sep:SetPoint("LEFT", clip, "RIGHT", 4, 0)
      sep._msufPoint, sep._msufRelPoint, sep._msufRelativeTo, sep._msufX, sep._msufY = "LEFT", "RIGHT", clip, 4, 0
    end
    return true
  end
  local side = frame._msufNameInlineClipSide
  local width = frame._msufNameInlineClipWidth or clip._msufW or 0
  local relPoint = side == "RIGHT" and "LEFT" or "RIGHT"
  local x = side == "RIGHT" and (width + 4) or 4
  if sep._msufPoint ~= "LEFT" or sep._msufRelPoint ~= relPoint or sep._msufRelativeTo ~= name or sep._msufX ~= x or sep._msufY ~= 0 then
    sep:ClearAllPoints()
    sep:SetPoint("LEFT", name, relPoint, x, 0)
    sep._msufPoint, sep._msufRelPoint, sep._msufRelativeTo, sep._msufX, sep._msufY = "LEFT", relPoint, name, x, 0
  end
  return true
end

Text.AnchorInlineToName = AnchorInlineToName

local measureFS
local function ApproxNameWidth(fs, maxChars)
  maxChars = floor((tonumber(maxChars) or 0) + 0.5)
  if maxChars <= 0 then return 0 end
  if not measureFS then
    measureFS = PixelLayoutRegion(UIParent:CreateFontString(nil, "OVERLAY", "GameFontNormal"), true)
    measureFS:Hide()
  end
  if fs and fs.GetFont and measureFS.SetFont then
    local font, size, flags = fs:GetFont()
    if font and size then
      measureFS:SetFont(font, size, flags)
    end
  end
  measureFS:SetText("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ")
  local w = measureFS:GetStringWidth()
  if type(w) == "number" and w > 0 then
    return floor((w / 52) * maxChars + 0.5)
  end
  local size
  if fs and fs.GetFont then
    local _, fontSize = fs:GetFont()
    size = fontSize
  end
  return floor(((tonumber(size) or 12) * 0.62 * maxChars) + 0.5)
end

local function RestoreNameParent(frame)
  local fs = frame and frame.nameText
  local clip = frame and frame._msufNameClipFrame
  if fs and clip and fs.GetParent and fs:GetParent() == clip then
    fs:SetParent(frame._msufNameTextOrigParent or frame.MSUFNameTextLayer or frame)
    fs:ClearAllPoints()
    fs._msufPoint, fs._msufRelPoint, fs._msufRelativeTo, fs._msufX, fs._msufY = nil, nil, nil, nil, nil
    fs._msufShown = nil
  end
end

local function NameRightReservation(frame, spec)
  local status = spec and spec.status
  if not status then
    return 0
  end
  local reserved = 0
  local raidGroup = status.raidGroup
  if raidGroup and raidGroup.enabled == true and raidGroup.anchor == "NAMERIGHT" then
    -- 24 was tuned for "(40)" at the 14pt default. The group number now carries
    -- its own size, so scale the gap with it or a large number overlaps the name.
    local raidGroupSize = tonumber(raidGroup.size) or 14
    reserved = reserved + (raidGroupSize > 14 and floor(((24 * raidGroupSize) / 14) + 0.5) or 24)
  end
  local level = status.level
  if level and level.enabled == true and level.anchor == "NAMERIGHT" then
    reserved = reserved + 26
  end
  return reserved
end

-- Hides the clip host and drops every stamp derived from it; `anchor` is the name text itself.
local function ResetNameClipState(frame, anchor)
  RestoreNameParent(frame)
  if frame._msufNameClipFrame then
    frame._msufNameClipFrame:Hide()
  end
  if frame._msufNameDotsFS then
    frame._msufNameDotsFS:Hide()
  end
  frame._msufNameClipStamp = nil
  frame._msufNameClipAnchorStamp = nil
  frame._msufNameTextClipStamp = nil
  frame._msufNameDotsStamp = nil
  frame._msufNameInlineAnchor = anchor
  frame._msufNameInlineClip = nil
  frame._msufNameInlineClipSide = nil
  frame._msufNameInlineClipWidth = nil
  frame._msufNameCenterClip = nil
end

local function ClearNameClip(frame)
  if not frame then return end
  ResetNameClipState(frame, frame.nameText)
  frame._msufNameCenterClipOverflow = nil
  if frame.nameText then
    frame.nameText._msufShown = nil
  end
  HideDots(frame._msufNameDotsFS)
end

local function ApplyDirectNameLayout(frame, text)
  ClearNameClip(frame)
  if not frame.nameText then return end
  local width = text.directNameWidth or 0
  frame.nameText:SetWidth(width)
  frame.nameText._msufNameClipTextWidth = width
end

local function LayoutNameClip(clip, spec, text, width)
  if not clip then
    return
  end
  local height = tonumber(spec and spec.nameFontSize) or 16
  height = floor(height + 6 + 0.5)
  if height < 12 then
    height = 12
  end
  if clip._msufW ~= width or clip._msufH ~= height then
    clip:SetSize(width, height)
    clip._msufW, clip._msufH = width, height
  end
  local x = tonumber(text and text.nameX) or 4
  local y = tonumber(text and text.nameY) or -4
  local parent = clip:GetParent()
  local point, relPoint, resolvedX = ResolveUnitNameAnchor(text and text.nameAnchor, x)
  x = resolvedX
  if clip._msufPoint ~= point or clip._msufRelPoint ~= relPoint or clip._msufX ~= x or clip._msufY ~= y then
    clip:ClearAllPoints()
    clip:SetPoint(point, parent, relPoint, x, y)
    clip._msufPoint, clip._msufRelPoint, clip._msufX, clip._msufY = point, relPoint, x, y
  end
  clip:Show()
end

local function AnchorNameToClip(fs, clip, point, justify)
  if fs._msufPoint ~= point or fs._msufRelPoint ~= point or fs._msufRelativeTo ~= clip then
    fs:ClearAllPoints()
    fs:SetPoint(point, clip, point, 0, 0)
    fs._msufPoint, fs._msufRelPoint, fs._msufRelativeTo, fs._msufX, fs._msufY = point, point, clip, 0, 0
  end
  if fs._msufJustifyH ~= justify then
    fs:SetJustifyH(justify)
    fs._msufJustifyH = justify
  end
end

local function NameCenterClipAnchor(frame, side)
  if frame._msufNameCenterClipOverflow == true then
    if side == "LEFT" then
      return "TOPRIGHT", "RIGHT"
    end
    return "TOPLEFT", "LEFT"
  end
  return "TOP", "CENTER"
end

local function ApplyNoEllipsisClip(frame, fs, spec, text, width, side)
  local clip = EnsureClipFrame(frame, "_msufNameClipFrame", text and text.nameLayer)
  if not clip then
    return false
  end
  LayoutNameClip(clip, spec, text, width)
  if fs.GetParent and fs:GetParent() ~= clip then
    frame._msufNameTextOrigParent = frame._msufNameTextOrigParent or fs:GetParent()
    fs:SetParent(clip)
    fs:ClearAllPoints()
    fs._msufPoint, fs._msufRelPoint, fs._msufRelativeTo, fs._msufX, fs._msufY = nil, nil, nil, nil, nil
  end

  local frameWidth = tonumber(spec and spec.width) or (frame.GetWidth and frame:GetWidth()) or 220
  if frameWidth <= 0 then
    frameWidth = 220
  end
  local renderWidth = max(512, frameWidth * 2, width * 4)
  if fs._msufNameClipTextWidth ~= renderWidth then
    fs:SetWidth(renderWidth)
    fs._msufNameClipTextWidth = renderWidth
  end
  local _, _, _, anchorJustify = ResolveUnitNameAnchor(text and text.nameAnchor, 0)
  local point, justify
  if anchorJustify == "CENTER" then
    -- ApplyNoEllipsisClip rationale: docs/uf-responsibility-notes.md.
    frame._msufNameCenterClip = true
    point, justify = NameCenterClipAnchor(frame, side)
  else
    frame._msufNameCenterClip = nil
    frame._msufNameCenterClipOverflow = nil
    point = side == "LEFT" and "TOPRIGHT" or "TOPLEFT"
    justify = side == "LEFT" and "RIGHT" or "LEFT"
  end
  AnchorNameToClip(fs, clip, point, justify)
  frame._msufNameInlineAnchor = clip
  frame._msufNameInlineClip = clip
  frame._msufNameInlineClipSide = side
  frame._msufNameInlineClipWidth = width
  HideDots(frame._msufNameDotsFS)
  fs._msufShown = nil
  return true
end

local function ApplyNameClip(frame, spec, text)
  local fs = frame and frame.nameText
  if not fs then return end

  ResetNameClipState(frame, fs)

  fs:SetWordWrap(false)
  if fs.SetNonSpaceWrap then
    fs:SetNonSpaceWrap(false)
  end

  local frameWidth = tonumber(spec and spec.width) or (frame.GetWidth and frame:GetWidth()) or 220
  if frameWidth <= 0 then frameWidth = 220 end
  local nameWidth = floor(frameWidth * 0.80 + 0.5)
  if nameWidth < 80 then nameWidth = 80 end
  local reservedRight = NameRightReservation(frame, spec)
  if reservedRight > 0 then
    nameWidth = nameWidth - reservedRight
    if nameWidth < 40 then nameWidth = 40 end
  end

  local legacyTruncation = text and text.nameLegacyTruncation == true
  local maxChars = not legacyTruncation and text and text.nameShorten == true and tonumber(text.nameShortenMax) or 0
  local shorten = maxChars and maxChars > 0
  local clipSide = text and text.nameShortenSide == "RIGHT" and "RIGHT" or "LEFT"
  local _, _, _, justify = ResolveUnitNameAnchor(text and text.nameAnchor, 0)
  if not shorten then
    if fs._msufJustifyH ~= justify then
      fs:SetJustifyH(justify)
      fs._msufJustifyH = justify
    end
    if fs._msufNameClipTextWidth ~= 0 then
      fs:SetWidth(0)
      fs._msufNameClipTextWidth = 0
    end
    HideDots(frame._msufNameDotsFS)
    fs._msufShown = nil
    return
  end

  if shorten then
    local approx = ApproxNameWidth(fs, maxChars)
    if approx > 0 then
      -- NameRightReservation already reduces the frame-space cap above. Keep
      -- the configured character cap independent so anchoring Level/Raid Group
      -- to NAMERIGHT cannot silently turn 10 requested characters into fewer.
      local w = floor(approx + 0.5)
      if w < nameWidth then
        nameWidth = w
        if nameWidth < 40 then nameWidth = 40 end
      end
    end
  end

  if shorten and justify == "LEFT" then
    justify = clipSide == "LEFT" and "RIGHT" or "LEFT"
  end

  local maskPx = text and text.nameShortenDots == true and tonumber(text.nameShortenMaskPx) or 0
  maskPx = floor((maskPx or 0) + 0.5)
  if maskPx < 0 then
    maskPx = 0
  elseif maskPx > 80 then
    maskPx = 80
  end
  local clipWidth = nameWidth - maskPx
  if clipWidth < 10 then clipWidth = 10 end

  if shorten and text.nameShortenDots ~= true and ApplyNoEllipsisClip(frame, fs, spec, text, nameWidth, clipSide) then
    return
  end

  if fs._msufJustifyH ~= justify then
    fs:SetJustifyH(justify)
    fs._msufJustifyH = justify
  end
  if fs._msufNameClipTextWidth ~= clipWidth then
    fs:SetWidth(clipWidth)
    fs._msufNameClipTextWidth = clipWidth
  end
  fs._msufShown = nil

  if shorten and text.nameShortenDots == true then
    local dots = EnsureDotsFS(frame, "_msufNameDotsFS", "GameFontNormal", text.nameLayer)
    SetFont(dots, spec, spec and spec.nameFontSize, "name")
    LayoutDots(dots, fs, clipSide)
  else
    HideDots(frame._msufNameDotsFS)
  end
end

-- Warm companion to ApplyNoEllipsisClip's centered branch, called after each
-- name write. Names that are plain strings and measurably overflow the clip
-- window switch to the configured clip side so only one end is cut; secret
-- names keep the measurement-free centered slice.
function Text.RefreshNameCenterClipFit(frame)
  local fs = frame and frame.nameText
  local clip = frame and frame._msufNameInlineClip
  if not (fs and clip) then
    return
  end
  local overflow = false
  local raw = fs.GetText and fs:GetText()
  if issecretvalue(raw) ~= true and raw ~= nil and raw ~= "" and fs.GetStringWidth then
    local window = tonumber(frame._msufNameInlineClipWidth) or 0
    local width = fs:GetStringWidth()
    if window > 0 and type(width) == "number" and width > window + 0.5 then
      overflow = true
    end
  end
  if frame._msufNameCenterClipOverflow ~= overflow then
    frame._msufNameCenterClipOverflow = overflow
    if frame._msufNameCenterClip == true then
      local point, justify = NameCenterClipAnchor(frame, frame._msufNameInlineClipSide)
      AnchorNameToClip(fs, clip, point, justify)
    end
    -- NAMELEFT/NAMERIGHT status text flips between the glyph-edge twin and
    -- the window's cut edge with this verdict.
    if frame._msufNameRelativeStatus == true and RefreshNameRelativeStatusAnchors then
      RefreshNameRelativeStatusAnchors(frame)
    end
  end
end

local function ApplyInlineNameClip(frame, spec, text, alignRight)
  local fs = frame and frame.totInlineText
  local inline = text and text.inlineToT
  if not fs then
    return
  end

  fs:SetWordWrap(false)
  if fs.SetNonSpaceWrap then
    fs:SetNonSpaceWrap(false)
  end

  local maxChars = inline and inline.nameShorten == true and tonumber(inline.nameShortenMax) or 0
  local frameWidth = tonumber(spec and spec.width) or (frame.GetWidth and frame:GetWidth()) or 220
  if frameWidth <= 0 then
    frameWidth = 220
  end
  if not maxChars or maxChars <= 0 then
    local width = floor(frameWidth * 0.42 + 0.5)
    if width < 80 then
      width = 80
    end
    if fs._msufInlineNameWidth ~= width then
      fs:SetWidth(width)
      fs._msufInlineNameWidth = width
    end
    local justify = alignRight and "RIGHT" or "LEFT"
    if fs._msufJustifyH ~= justify then
      fs:SetJustifyH(justify)
      fs._msufJustifyH = justify
    end
    HideDots(frame._msufInlineDotsFS)
    return
  end

  local width = ApproxNameWidth(fs, maxChars)
  if width <= 0 then
    width = 48
  elseif width < 40 then
    width = 40
  end

  local cap = floor(frameWidth * 0.42 + 0.5)
  if cap > 40 and width > cap then
    width = cap
  end

  local clipSide = inline.nameShortenSide == "LEFT" and "LEFT" or "RIGHT"
  local justify = (alignRight or clipSide == "LEFT") and "RIGHT" or "LEFT"
  if fs._msufJustifyH ~= justify then
    fs:SetJustifyH(justify)
    fs._msufJustifyH = justify
  end
  if fs._msufInlineNameWidth ~= width then
    fs:SetWidth(width)
    fs._msufInlineNameWidth = width
  end

  if inline.nameShortenDots == true then
    local dots = EnsureDotsFS(frame, "_msufInlineDotsFS", "GameFontNormal", text.nameLayer)
    SetFont(dots, spec, spec and spec.nameFontSize, "name")
    LayoutDots(dots, fs, clipSide)
    frame._msufInlineActiveDots = dots
  else
    HideDots(frame._msufInlineDotsFS)
  end
end
local function EnsureTextOverlay(frame, field, layer, fallback)
  local overlay = frame[field]
  if not overlay then
    overlay = PixelLayoutRegion(CreateFrame("Frame", nil, frame._msufHealthVisualRoot or frame))
    overlay:SetAllPoints(frame)
    overlay:EnableMouse(false)
    if overlay.SetClipsChildren then
      overlay:SetClipsChildren(false)
    end
    frame[field] = overlay
  end
  if field == "MSUFPowerTextLayer" and frame._msufPowerVisibilityParent
    and overlay:GetParent() ~= frame._msufPowerVisibilityParent then
    overlay:SetParent(frame._msufPowerVisibilityParent)
  end
  if frame.GetFrameLevel and overlay.SetFrameLevel then
    local level = (FrameElementLevel and FrameElementLevel(frame, layer, fallback, 8)) or (GetLayerBaseLevel(frame) + 10 + ClampFrameLayer(layer, fallback))
    if overlay._msufFrameLevel ~= level then
      overlay:SetFrameLevel(level)
      overlay._msufFrameLevel = level
    end
  end
  return overlay
end

local function EnsureFontString(frame, key, template, layer, fallback, layerField)
  local overlay = EnsureTextOverlay(frame, layerField, layer, fallback)
  local fs = frame[key]
  local changed = false
  if fs and fs.GetParent and fs:GetParent() ~= overlay then
    if fs.SetParent then
      fs:SetParent(overlay)
      fs:ClearAllPoints()
      fs._msufPoint, fs._msufRelPoint, fs._msufRelativeTo, fs._msufX, fs._msufY = nil, nil, nil, nil, nil
      changed = true
    else
      fs:Hide()
      fs:SetText("")
      fs._aText, fs._aTextPlain, fs._aFmtP = nil, nil, nil
      fs = nil
      changed = true
    end
  end
  if not fs then
    fs = PixelLayoutRegion(overlay:CreateFontString(nil, "OVERLAY", template or "GameFontNormalSmall"))
    if fs.SetWordWrap then
      fs:SetWordWrap(false)
    end
    frame[key] = fs
    changed = true
  end

  return fs, changed
end

local function ApplyArenaPrepColor(label, spec, text)
  if label._msufPrepR and text.nameClassColor then
    SetTextRGBA(label, label._msufPrepR, label._msufPrepG, label._msufPrepB, spec.textColor.a or 1)
  else
    ApplyTextColor(label, text.nameColor or spec.textColor)
  end
end

-- Prep has no live name and must stay visible even when the name layer is mouseover-only.
local function LayoutArenaPrepText(frame, spec, r, g, b)
  local text = spec.text
  local label = EnsureFontString(frame, "_msufArenaPrepText", "GameFontNormal", text.nameLayer, 5, "_msufArenaPrepLayer")
  label._msufPrepR, label._msufPrepG, label._msufPrepB = r, g, b
  SetFont(label, spec, spec.nameFontSize, "name", true)
  if text.directLayout then
    LayoutDirectText(label, text, "directName", "CENTER", "CENTER", 0, 0, "CENTER")
    SetTextLayer(label, text.nameLayer)
  else
    LayoutName(label, spec, text)
  end
  ApplyArenaPrepColor(label, spec, text)
  return label
end

function Text.EnsureArenaPrepText(frame, r, g, b)
  local label = frame._msufArenaPrepLabel
  if not label or label._msufPrepR ~= r or label._msufPrepG ~= g or label._msufPrepB ~= b then
    label = LayoutArenaPrepText(frame, frame.MSUFSpec, r, g, b)
  end
  SetShownCached(frame.nameText, false)
  local dots = frame._msufNameDotsFS
  if dots and dots._msufShown then SetShownCached(dots, false) end
  SetShownCached(label, true)
  return label
end

local function EnsureNameAnchorProxy(frame, spec)
  if not frame then return false end
  local text = spec and spec.text or EMPTY_EVENTS
  local active, directGlyphEdge, clipTarget, clipPoint
  if spec and spec.showName ~= false then
    local relativeStatus = frame._msufNameRelativeStatus == true
    local inline = spec.key == "target" and text.inlineToT
    local hasInline = inline and type(inline) == "table" and inline.enabled == true
    if relativeStatus or hasInline then
      local shortenMax = text.nameShorten == true and tonumber(text.nameShortenMax) or 0
      local clipped = text.nameLegacyTruncation ~= true and shortenMax and shortenMax > 0

      -- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
      if clipped and text.directLayout ~= true then
        if text.nameShortenDots ~= true then
          clipTarget = frame._msufNameInlineClip
          if clipTarget then
            if frame._msufNameCenterClip == true then
              clipPoint = "TOP"
            elseif frame._msufNameInlineClipSide == "LEFT" then
              clipPoint = "TOPRIGHT"
            else
              clipPoint = "TOPLEFT"
            end
          end
        else
          clipTarget = frame.nameText
          if clipTarget then
            local justify = clipTarget._msufJustifyH
            clipPoint = justify == "RIGHT" and "TOPRIGHT" or justify == "CENTER" and "TOP" or "TOPLEFT"
          end
        end
      end

      local nameAnchor = text.nameAnchor
      local inlineGlyphEdge = hasInline
        and text.nameShorten ~= true and nameAnchor ~= "TOP" and nameAnchor ~= "CENTER"
        and nameAnchor ~= "TOPRIGHT" and nameAnchor ~= "RIGHT"
      directGlyphEdge = hasInline and text.directLayout == true and (text.directNameWidth or 0) > 0
      active = directGlyphEdge or text.directLayout ~= true and (relativeStatus or inlineGlyphEdge)
        and ((text.anchorToBars == true and not clipped) or clipTarget ~= nil)
    end
  end
  local proxy = frame._msufNameAnchorText

  if not active then
    local changed = frame._msufNameAnchorTextActive == true
    frame._msufNameAnchorTextActive = nil
    if proxy then
      if changed and SetTextCached then SetTextCached(proxy, "") end
      SetShownCached(proxy, false)
    end
    return changed
  end

  local created
  proxy, created = EnsureFontString(frame, "_msufNameAnchorText", "GameFontNormal", text.nameLayer, 5, "MSUFNameTextLayer")
  if not proxy then return false end
  local wasActive = frame._msufNameAnchorTextActive == true
  frame._msufNameAnchorTextActive = true

  SetFont(proxy, spec, spec and spec.nameFontSize, "name")
  if proxy._msufNameAnchorNoWrap ~= true then
    if proxy.SetWordWrap then proxy:SetWordWrap(false) end
    if proxy.SetNonSpaceWrap then proxy:SetNonSpaceWrap(false) end
    proxy._msufNameAnchorNoWrap = true
  end
  if proxy._msufNameAnchorWidth ~= 0 then
    proxy:SetWidth(0)
    proxy._msufNameAnchorWidth = 0
  end
  if proxy.SetAlpha and proxy._msufNameAnchorAlpha ~= 0 then
    proxy:SetAlpha(0)
    proxy._msufNameAnchorAlpha = 0
  end

  if directGlyphEdge then
    LayoutDirectText(proxy, text, "directName", "CENTER", "CENTER", 0, 0, "CENTER")
  elseif clipTarget then
    local justify = clipPoint == "TOPRIGHT" and "RIGHT" or clipPoint == "TOP" and "CENTER" or "LEFT"
    LayoutText(proxy, clipPoint, clipPoint, 0, 0, justify, clipTarget)
  else
    local health = text.nameAnchorToFrame == true and frame or BarTextHealthAnchor(frame)
    local anchor = text.nameAnchor or "LEFT"
    local x = tonumber(text.nameX) or 0
    local y = tonumber(text.nameY) or 0
    if anchor == "TOP" then
      LayoutText(proxy, "TOP", "TOP", x, y, "CENTER", health)
    elseif anchor == "TOPRIGHT" then
      LayoutText(proxy, "TOPRIGHT", "TOPRIGHT", -3 + x, y, "RIGHT", health)
    elseif anchor == "TOPLEFT" then
      LayoutText(proxy, "TOPLEFT", "TOPLEFT", 3 + x, y, "LEFT", health)
    elseif anchor == "CENTER" then
      LayoutText(proxy, "CENTER", "CENTER", x, y, "CENTER", health)
    elseif anchor == "RIGHT" then
      LayoutText(proxy, "RIGHT", "RIGHT", -3 + x, y, "RIGHT", health)
    else
      LayoutText(proxy, "LEFT", "LEFT", 3 + x, y, "LEFT", health)
    end
  end
  SetShownCached(proxy, true)

  -- This is a secret-safe pass-through: no comparison, measurement, or Lua
  -- arithmetic is performed on the unit name.
  if not wasActive and frame.nameText and frame.nameText.GetText and SetTextCached then
    SetTextCached(proxy, frame.nameText:GetText())
  end
  return created or not wasActive
end

Text.EnsureNameAnchorProxy = EnsureNameAnchorProxy

function Text.GetEvents()
  return EMPTY_EVENTS
end

function Text.GetUnitlessEvents()
  return EMPTY_EVENTS
end

local function TextModeEnabled(mode)
  return mode ~= nil and mode ~= "NONE"
end

local function EnsureConfiguredTextSinks(frame, spec)
  local text = spec and spec.text or {}
  local changed, ready = false, true
  local sink, sinkChanged

  if spec and spec.showName ~= false then
    sink, sinkChanged = EnsureFontString(frame, "nameText", "GameFontNormal", text.nameLayer, 5, "MSUFNameTextLayer")
    frame.nameText = sink
    changed = sinkChanged or changed
    ready = sink ~= nil and ready
  end

  local healthLeft, healthCenter, healthRight = ResolveHealthTextModes(text)
  if spec and spec.showHealthText ~= false then
    if TextModeEnabled(healthLeft) then
      sink, sinkChanged = EnsureFontString(frame, "hpTextLeft", "GameFontNormalSmall", text.healthLayer, 5, "MSUFHealthTextLayer")
      frame.hpTextLeft = sink
      changed = sinkChanged or changed
      ready = sink ~= nil and ready
    end
    if TextModeEnabled(healthCenter) then
      sink, sinkChanged = EnsureFontString(frame, "hpTextCenter", "GameFontNormalSmall", text.healthLayer, 5, "MSUFHealthTextLayer")
      frame.hpTextCenter = sink
      changed = sinkChanged or changed
      ready = sink ~= nil and ready
    end
    if TextModeEnabled(healthRight) then
      sink, sinkChanged = EnsureFontString(frame, "hpTextRight", "GameFontNormalSmall", text.healthLayer, 5, "MSUFHealthTextLayer")
      frame.hpTextRight = sink
      changed = sinkChanged or changed
      ready = sink ~= nil and ready
    end
  end
  frame.hpText = frame.hpTextRight

  if spec and spec.showPowerText ~= false then
    if TextModeEnabled(text.powerLeft) then
      sink, sinkChanged = EnsureFontString(frame, "powerTextLeft", "GameFontNormalSmall", text.powerLayer, 2, "MSUFPowerTextLayer")
      frame.powerTextLeft = sink
      changed = sinkChanged or changed
      ready = sink ~= nil and ready
    end
    if TextModeEnabled(text.powerCenter) then
      sink, sinkChanged = EnsureFontString(frame, "powerTextCenter", "GameFontNormalSmall", text.powerLayer, 2, "MSUFPowerTextLayer")
      frame.powerTextCenter = sink
      changed = sinkChanged or changed
      ready = sink ~= nil and ready
    end
    if TextModeEnabled(text.powerRight) then
      sink, sinkChanged = EnsureFontString(frame, "powerTextRight", "GameFontNormalSmall", text.powerLayer, 2, "MSUFPowerTextLayer")
      frame.powerTextRight = sink
      changed = sinkChanged or changed
      ready = sink ~= nil and ready
    end
  end
  frame.powerText = frame.powerTextRight
  return changed, ready
end

function Text.Create(frame, spec)
  return EnsureConfiguredTextSinks(frame, spec)
end

local SIG_SPEC_KEYS = {
  "key", "scope", "width", "height", "font", "fontFlags", "nameFontSize", "healthFontSize", "powerFontSize",
  "fontShadow", "fontShadowAlpha", "fontShadowX", "fontShadowY", "_msufTextLayoutRevision",
}
local SIG_POWER_KEYS = {
  "enabled", "detached", "textOnDetached", "shape", "orbSize", "detachedLevel", "detachedHeight",
  "detachedWidth", "detachedWidthExplicit", "detachedX", "detachedY", "detachedAnchorMode", "detachedSyncClass",
  "detachedAnchorClass", "detachedClassWidth", "detachedWidthFrameName", "detachedClassWidthFrameName",
}
local SIG_TEXT_KEYS = {
  "anchorToBars", "nameAnchorToFrame", "nameLegacyTruncation", "nameAnchor", "nameX", "nameY", "nameLayer", "nameRightInset",
  "nameShorten", "nameShortenSide", "nameShortenDots", "nameShortenMax", "nameShortenWidth", "nameLeftWidth",
  "nameShortenMaskPx", "nameFormat",
  "directLayout", "directNamePoint", "directNameRelativePoint", "directNameX", "directNameY", "directNameWidth",
  "nameClassColor", "nameNpcColor", "nameNpcClassColor", "npcColorMode", "npcTypeColorText", "npcTypeTarget", "npcTypeFocus", "npcTypeBoss", "npcTypeToT",
  "healthLayer", "healthLeft", "healthCenter", "healthRight", "healthLeftFontSize", "healthCenterFontSize",
  "healthRightFontSize", "healthLeftHidePercentSymbol", "healthCenterHidePercentSymbol",
  "healthRightHidePercentSymbol", "healthReverse", "healthDelimiter", "healthPercentDecimals",
  "healthShortNumbers", "healthAbsorbIcon", "healthLeftAbsorbIcon", "healthCenterAbsorbIcon",
  "healthRightAbsorbIcon", "healthColorByHealth", "healthColorByClass", "healthLeftX", "healthLeftY",
  "healthCenterX", "healthCenterY", "healthRightX", "healthRightY",
  "directHealthLeftPoint", "directHealthLeftRelativePoint", "directHealthLeftX", "directHealthLeftY",
  "directHealthCenterPoint", "directHealthCenterRelativePoint", "directHealthCenterX", "directHealthCenterY",
  "directHealthRightPoint", "directHealthRightRelativePoint", "directHealthRightX", "directHealthRightY",
  "powerLayer", "powerLeft", "powerCenter", "powerRight", "powerLeftFontSize", "powerCenterFontSize",
  "powerRightFontSize", "powerLeftHidePercentSymbol", "powerCenterHidePercentSymbol",
  "powerRightHidePercentSymbol", "powerDelimiter", "powerColorByType", "powerLeftX", "powerLeftY",
  "powerCenterX", "powerCenterY", "powerRightX", "powerRightY",
  "directPowerLeftPoint", "directPowerLeftRelativePoint", "directPowerLeftX", "directPowerLeftY",
  "directPowerCenterPoint", "directPowerCenterRelativePoint", "directPowerCenterX", "directPowerCenterY",
  "directPowerRightPoint", "directPowerRightRelativePoint", "directPowerRightX", "directPowerRightY",
  "healthLeftCustom", "healthCenterCustom", "healthRightCustom", "powerLeftCustom", "powerCenterCustom", "powerRightCustom",
  "shortNumbers", "hidePercentSymbol", "hideNameOnDeadOffline",
}
local SIG_INLINE_KEYS = {
  "enabled", "separator", "unit", "colorMode", "targetNameClassColor", "targetNameNpcColor",
  "targetNameNpcClassColor", "totNameClassColor", "totNameNpcColor", "totNameNpcClassColor",
  "targetNameColorR", "targetNameColorG", "targetNameColorB", "totNameColorR", "totNameColorG", "totNameColorB",
  "nameShorten", "nameFormat",
  "nameShortenSide", "nameShortenDots", "nameShortenMax", "nameShortenWidth",
}
local SIG_PARTS = {}

local function SigAddKeys(parts, n, src, keys)
  src = src or EMPTY_EVENTS
  for i = 1, #keys do
    n = n + 1
    parts[n] = tostring(src[keys[i]])
  end
  return n
end

local function TextApplySignature(spec, text)
  local parts, n = SIG_PARTS, 0
  local power = spec and spec.power or EMPTY_EVENTS
  local inline = text and text.inlineToT or EMPTY_EVENTS
  n = SigAddKeys(parts, n, spec, SIG_SPEC_KEYS)
  n = n + 1
  parts[n] = tostring(spec and spec.showName ~= false)
  n = n + 1
  parts[n] = tostring(spec and spec.showHealthText ~= false)
  n = n + 1
  parts[n] = tostring(spec and spec.showPowerText ~= false)
  n = n + 1
  parts[n] = tostring(NameRightReservation(nil, spec))
  n = SigAddKeys(parts, n, power, SIG_POWER_KEYS)
  n = SigAddKeys(parts, n, text, SIG_TEXT_KEYS)
  n = SigAddKeys(parts, n, inline, SIG_INLINE_KEYS)
  for i = n + 1, #parts do
    parts[i] = nil
  end
  return concat(parts, "\031", 1, n)
end

--- Reverse order renders the configured Right slot on the physical left
--- FontString and vice versa. ResolveHealthTextModes already mirrors the slot
--- contents (mode / hide-% / absorb icon); these mirror the per-slot font
--- sizes, offsets, direct anchors, and direct colors so every slot setting
--- follows its content to the mirrored side. Apply/cold path only.
local function HealthSlotLayoutKeys(text)
  local leftSize, rightSize = text.healthLeftFontSize, text.healthRightFontSize
  local leftX, leftY = text.healthLeftX, text.healthLeftY
  local rightX, rightY = text.healthRightX, text.healthRightY
  local leftDirect, rightDirect = "directHealthLeft", "directHealthRight"
  if text.healthReverse == true then
    leftSize, rightSize = rightSize, leftSize
    leftX, rightX = rightX, leftX
    leftY, rightY = rightY, leftY
    leftDirect, rightDirect = rightDirect, leftDirect
  end
  return leftSize, rightSize, leftX, leftY, rightX, rightY, leftDirect, rightDirect
end

local function HealthSlotDirectColors(text)
  local leftColor, rightColor = text.directHealthLeftColor, text.directHealthRightColor
  if text.healthReverse == true then
    leftColor, rightColor = rightColor, leftColor
  end
  return leftColor, rightColor
end

local function ApplyDirectTextColors(frame, text, base)
  if text.healthColorByHealth ~= true and text.healthColorByClass ~= true then
    local hpLeftDirectColor, hpRightDirectColor = HealthSlotDirectColors(text)
    local health = text.healthTextColor
    ApplyTextColor(frame.hpTextLeft, health or hpLeftDirectColor or base)
    ApplyTextColor(frame.hpTextCenter, health or text.directHealthCenterColor or base)
    ApplyTextColor(frame.hpTextRight, health or hpRightDirectColor or base)
  end
  if text.powerColorByType ~= true then
    local power = text.powerTextColor
    ApplyTextColor(frame.powerTextLeft, power or text.directPowerLeftColor or base)
    ApplyTextColor(frame.powerTextCenter, power or text.directPowerCenterColor or base)
    ApplyTextColor(frame.powerTextRight, power or text.directPowerRightColor or base)
  end
end

local function RefreshAppliedTextColors(frame, spec, text)
  local rt = frame._msufTextRuntime
  local base = spec and spec.textColor
  if rt then
    local power = text and text.powerTextColor or base
    rt.textColorR = power and power.r or 1
    rt.textColorG = power and power.g or 1
    rt.textColorB = power and power.b or 1
    rt.textColorA = base and base.a or 1
    rt.healthTextAlpha = rt.textColorA
    rt._textGradientPct = nil
    if rt.inlineToT then
      local inline = text and text.inlineToT
      rt.inlineToT.targetNameNpcTint = inline and inline.targetNameNpcTint
      rt.inlineToT.totNameNpcTint = inline and inline.totNameNpcTint
    end
  end
  if text and text.directLayout == true then
    -- A cleared slot inherits the base color even when the layout is reused.
    ApplyDirectTextColors(frame, text, base)
    Text.RefreshPowerContrast(frame)
  elseif text and text.powerColorByType ~= true and rt
    and ((rt.powerSlotCount or 0) > 0 or rt.powerLabels or rt.powerHasCustom) then
    Text.SetPowerTextColor(frame, rt.textColorR, rt.textColorG, rt.textColorB, rt.textColorA)
  end
  frame._msufPowerTextColorInitialized = nil
  if text and text.healthColorByHealth ~= true and text.healthColorByClass ~= true
    and text.directLayout ~= true and rt then
    -- The health-color updater is intentionally a no-op in the default color
    -- mode. Refresh that cold path here so font opacity changes cannot leave HP
    -- text on its previous alpha while name/power text already use the new one.
    local health = text.healthTextColor or base
    SetHealthTextColor(frame, rt, health and health.r or 1, health and health.g or 1, health and health.b or 1, rt.textColorA)
  elseif UpdateHealthTextColor then
    UpdateHealthTextColor(frame, rt, frame.MSUFUnitKey)
  end
  if frame.nameText then
    ApplyNameTextColor(frame, frame.MSUFUnitKey)
  end
  if frame._msufArenaPrepLabel then ApplyArenaPrepColor(frame._msufArenaPrepLabel, spec, text) end
  frame._msufTextColorRevision = spec and spec._msufTextColorRevision
end

local FONT_EPOCH_TEXT_FIELDS = {
  "nameText", "_msufNameAnchorText", "raidGroupNameText", "totInlineSep", "totInlineText", "_msufInlineRightGlyph",
  "hpTextLeft", "hpTextCenter", "hpTextRight",
  "powerTextLeft", "powerTextCenter", "powerTextRight",
  "levelText", "bossNumberText", "classificationIndicatorText", "statusIndicatorText", "statusIndicatorOverlayText", "statusAFKTimerText",
  "_msufInlineDotsFS",
}

local function InvalidateCachedText(region)
  if not region then return end
  region._aText = nil
  region._aTextPlain = nil
  region._aFmtP = nil
  region._msufLastSetT = nil
end

local function InvalidateTextForFontEpoch(frame)
  for i = 1, #FONT_EPOCH_TEXT_FIELDS do
    InvalidateCachedText(frame[FONT_EPOCH_TEXT_FIELDS[i]])
  end
  frame._msufTextApplySignature = nil
  frame._msufTextLayoutRevision = nil
  frame._msufLastNameRaw, frame._msufLastNameText, frame._msufLastNameShortenStamp = nil, nil, nil
  frame._msufInlineRaw, frame._msufInlineText, frame._msufInlineStamp = nil, nil, nil
end

-- Preserve the original phase order and secret gates; full rationale is in docs/uf-responsibility-notes.md.
local function FinishTextFade(group)
  local overlay = group:GetParent()
  local target = overlay._msufHoverTo
  overlay:SetAlpha(target)
  overlay._msufHoverAlpha = target
  overlay._msufHoverFading = nil
  if target == 0 then overlay:Hide() end
end

local function StopTextFade(group)
  group:GetParent()._msufHoverFading = nil
end

local function ConfigureTextFade(overlay, fadeIn, fadeOut)
  fadeIn, fadeOut = fadeIn or 0, fadeOut or 0
  if overlay._msufHoverFadeIn == fadeIn and overlay._msufHoverFadeOut == fadeOut then return end
  overlay._msufHoverFadeIn, overlay._msufHoverFadeOut = fadeIn, fadeOut
  if (overlay._msufHoverFadeIn > 0 or overlay._msufHoverFadeOut > 0) and not overlay._msufHoverAnimation then
    local group = overlay:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    local anim = group:CreateAnimation("Alpha")
    anim:SetSmoothing("NONE")
    group:SetScript("OnFinished", FinishTextFade)
    group:SetScript("OnStop", StopTextFade)
    overlay._msufHoverAnimation, overlay._msufHoverAnim = group, anim
  end
end

local function SetTextHoverAlpha(overlay, target, instant)
  if target == 1 then
    if overlay.Show and not (overlay.IsShown and overlay:IsShown()) then overlay:Show() end
    if overlay._msufHoverPending then Text.ResumeHoverText(overlay) end
  end
  local group = overlay._msufHoverAnimation
  local current = overlay._msufHoverAlpha or 1
  if overlay._msufHoverFading then
    if not instant and overlay._msufHoverTo == target then return end
    -- Only our own public animation timeline is inspected, never inherited
    -- alpha (which can be secret-backed by range/load conditions).
    if not instant then
      current = overlay._msufHoverFrom + (overlay._msufHoverTo - overlay._msufHoverFrom) * overlay._msufHoverAnim:GetProgress()
    end
    group:Stop()
  elseif current == target then
    if target == 0 and overlay.Hide and (not overlay.IsShown or overlay:IsShown()) then overlay:Hide() end
    return
  end
  local duration = not instant and (target == 1 and overlay._msufHoverFadeIn or overlay._msufHoverFadeOut) or 0
  if group and duration and duration > 0 and current ~= target then
    if overlay.Show and not (overlay.IsShown and overlay:IsShown()) then overlay:Show() end
    overlay._msufHoverFrom, overlay._msufHoverTo = current, target
    local anim = overlay._msufHoverAnim
    if overlay._msufHoverAlpha ~= current then
      overlay:SetAlpha(current)
      overlay._msufHoverAlpha = current
    end
    anim:SetFromAlpha(current)
    anim:SetToAlpha(target)
    anim:SetDuration(duration * abs(target - current))
    overlay._msufHoverFading = true
    group:Play()
  else
    overlay:SetAlpha(target)
    overlay._msufHoverAlpha = target
    if target == 0 then
      if overlay.Hide then overlay:Hide() end
    elseif overlay.Show and not (overlay.IsShown and overlay:IsShown()) then
      overlay:Show()
    end
  end
end

local function TextMouseEnter(frame)
  if frame._msufHoverName then SetTextHoverAlpha(frame._msufHoverName, 1) end
  if frame._msufHoverHealth then SetTextHoverAlpha(frame._msufHoverHealth, 1) end
  if frame._msufHoverPower and frame._msufClassPowerOocHidden ~= true then
    SetTextHoverAlpha(frame._msufHoverPower, 1)
  end
end

local function TextMouseLeave(frame)
  if frame._msufHoverName then SetTextHoverAlpha(frame._msufHoverName, 0) end
  if frame._msufHoverHealth then SetTextHoverAlpha(frame._msufHoverHealth, 0) end
  if frame._msufHoverPower then SetTextHoverAlpha(frame._msufHoverPower, 0) end
end

local function TextMouseHide(frame)
  if frame._msufHoverName then SetTextHoverAlpha(frame._msufHoverName, 0, true) end
  if frame._msufHoverHealth then SetTextHoverAlpha(frame._msufHoverHealth, 0, true) end
  if frame._msufHoverPower then SetTextHoverAlpha(frame._msufHoverPower, 0, true) end
end

local function TextMouseShow(frame)
  if not (frame._msufHoverName or frame._msufHoverHealth or frame._msufHoverPower) then return end
  local alpha = frame:IsMouseOver() and 1 or 0
  if frame._msufHoverName then SetTextHoverAlpha(frame._msufHoverName, alpha, true) end
  if frame._msufHoverHealth then SetTextHoverAlpha(frame._msufHoverHealth, alpha, true) end
  if frame._msufHoverPower and frame._msufClassPowerOocHidden ~= true then
    SetTextHoverAlpha(frame._msufHoverPower, alpha, true)
  end
end

local function ApplyTextMouseover(frame, text)
  local name = text.nameMouseover == true and frame.MSUFNameTextLayer or nil
  local health = text.healthMouseover == true and frame.MSUFHealthTextLayer or nil
  local power = text.powerMouseover == true and frame.MSUFPowerTextLayer or nil
  local oldName, oldHealth, oldPower = frame._msufHoverName, frame._msufHoverHealth, frame._msufHoverPower
  if not (name or health or power or oldName or oldHealth or oldPower) then return end
  -- Menu2 uses its own always-visible text preview. Detached group previews
  -- must likewise never acquire live mouse behavior from a reused spec.
  if frame._msufGFPreviewDetached == true then name, health, power = nil, nil, nil end
  if name or health or power then
    if not frame._msufTextMouseoverHooked then
      frame:HookScript("OnEnter", TextMouseEnter)
      frame:HookScript("OnLeave", TextMouseLeave)
      frame:HookScript("OnHide", TextMouseHide)
      frame:HookScript("OnShow", TextMouseShow)
      frame._msufTextMouseoverHooked = true
    end
  end
  if name then ConfigureTextFade(name, text.nameMouseoverFadeIn, text.nameMouseoverFadeOut) end
  if health then ConfigureTextFade(health, text.healthMouseoverFadeIn, text.healthMouseoverFadeOut) end
  if power then ConfigureTextFade(power, text.powerMouseoverFadeIn, text.powerMouseoverFadeOut) end
  -- Existing overlays keep their current transition, including across layout,
  -- color and duration changes. Only newly enabled/replaced overlays need a
  -- mouse query; removing an overlay restores it without touching its peers.
  if oldName == name and oldHealth == health and oldPower == power then return end
  if oldName and oldName ~= name then SetTextHoverAlpha(oldName, 1, true) end
  if oldHealth and oldHealth ~= health then SetTextHoverAlpha(oldHealth, 1, true) end
  if oldPower and oldPower ~= power then SetTextHoverAlpha(oldPower, 1, true) end
  frame._msufHoverName, frame._msufHoverHealth, frame._msufHoverPower = name, health, power
  if (name and name ~= oldName) or (health and health ~= oldHealth) or (power and power ~= oldPower) then
    local alpha = frame:IsMouseOver() and 1 or 0
    if name and name ~= oldName then SetTextHoverAlpha(name, alpha, true) end
    if health and health ~= oldHealth then SetTextHoverAlpha(health, alpha, true) end
    if power and power ~= oldPower then SetTextHoverAlpha(power, alpha, true) end
  end
end

-- The Power element gates its bar separately; this text overlay also carries
-- mouseover fade, so restore that configured fade target when combat reveals it.
function Text.SyncPlayerPowerOocHidden(frame, hidden)
  local overlay = frame and frame.MSUFPowerTextLayer
  if not overlay then return end
  if hidden then
    if overlay._msufClassPowerOocTextHidden ~= true
      or overlay._msufHoverAlpha ~= 0
      or overlay._msufHoverFading then
      overlay._msufClassPowerOocTextHidden = true
      SetTextHoverAlpha(overlay, 0, true)
    end
  elseif overlay._msufClassPowerOocTextHidden == true then
    overlay._msufClassPowerOocTextHidden = nil
    local hover = frame._msufHoverPower == overlay
    SetTextHoverAlpha(overlay, hover and (frame:IsMouseOver() and 1 or 0) or 1, true)
  end
end




local function LayoutRightInline(frame, spec, text)
  local glyph, created = EnsureFontString(frame, "_msufInlineRightGlyph", "GameFontNormal", text.nameLayer, 5, "MSUFNameTextLayer")
  if created then
    glyph:SetWidth(0)
    glyph:SetAlpha(0)
  end
  SetFont(glyph, spec, spec.nameFontSize, "name")
  LayoutDirectText(frame.totInlineText, text, "directName", "RIGHT", "RIGHT", 0, 0, "RIGHT")
  LayoutDirectText(glyph, text, "directName", "RIGHT", "RIGHT", 0, 0, "RIGHT")
  LayoutText(frame.totInlineSep, "RIGHT", "LEFT", -4, 0, "RIGHT", glyph)
  SetShownCached(glyph, true)
end

local function PositionConfiguredText(frame, spec, text, inlineEnabled,
  hpLeftX, hpLeftY, hpRightX, hpRightY, hpLeftDirect, hpRightDirect)
  local power = spec and spec.power or {}
  local hasPowerText = frame.powerTextLeft or frame.powerTextCenter or frame.powerTextRight
  local detachedPowerText = hasPowerText and power.enabled == true and power.detached == true and power.textOnDetached == true and frame.targetPowerBar
  local barAnchoredText = text.anchorToBars == true
  local directText = text.directLayout == true
  if detachedPowerText then
    local detachedTextLayer = ClampFrameLayer(tonumber(text.powerLayer) or 2, 2)
    local overlay = EnsureTextOverlay(frame, "MSUFPowerTextLayer", detachedTextLayer, 2)
    local baseLevel = frame.GetFrameLevel and (frame:GetFrameLevel() or 0) or GetLayerBaseLevel(frame)
    SetFrameLevelCached(overlay, (FrameElementLevel and FrameElementLevel(frame, detachedTextLayer, 2, 8)) or (baseLevel + 10 + detachedTextLayer))
  end

  RestoreNameParent(frame)
  if directText then
    LayoutDirectText(frame.nameText, text, "directName", "CENTER", "CENTER", 0, 0, "CENTER")
  elseif barAnchoredText then
    LayoutBarAnchoredName(frame, spec, text)
  else
    LayoutName(frame.nameText, spec, text)
  end
  if directText then
    ApplyDirectNameLayout(frame, text)
  else
    ApplyNameClip(frame, spec, text)
    -- The clip window and its side/center verdict only exist after
    -- ApplyNameClip; re-run the proxy so name-relative status text anchors to
    -- the glyph edge inside the freshly laid-out window.
    if frame._msufNameRelativeStatus == true then
      EnsureNameAnchorProxy(frame, spec)
    end
  end
  -- Re-anchoring a FontString can invalidate its rendered glyph geometry even
  -- when the text itself is unchanged. Force the next cold runtime name update
  -- to restamp both the visible name and its secret-safe anchor proxy.
  InvalidateCachedText(frame.nameText)
  if frame._msufNameAnchorTextActive == true then
    InvalidateCachedText(frame._msufNameAnchorText)
  end
  local rightInline = inlineEnabled and directText and frame.nameText and frame.nameText._msufJustifyH == "RIGHT"
  frame._msufDirectInlineRight = rightInline and true or nil
  if not rightInline then SetShownCached(frame._msufInlineRightGlyph, false) end
  if inlineEnabled then
    if rightInline then
      frame._msufInlineAnchorDynamic = nil
      LayoutRightInline(frame, spec, text)
    else
      frame._msufInlineAnchorDynamic = directText or (frame.nameText and frame.nameText._msufJustifyH == "LEFT" and text.nameShorten ~= true) or nil
      if frame._msufInlineAnchorDynamic then
        AnchorInlineToName(frame)
      elseif not AnchorInlineToNameClip(frame) then
        LayoutText(frame.totInlineSep, "LEFT", "RIGHT", 4, 0, "LEFT", frame._msufNameInlineAnchor or frame.nameText)
      end
      LayoutText(frame.totInlineText, "LEFT", "RIGHT", 4, 0, "LEFT", frame.totInlineSep)
    end
    ApplyInlineNameClip(frame, spec, text, rightInline)
    SetTextLayer(frame.totInlineSep, text.nameLayer)
    SetTextLayer(frame.totInlineText, text.nameLayer)
    frame.totInlineSep:SetTextColor(0.72, 0.76, 0.84, 1)
  else
    frame._msufInlineAnchorDynamic = nil
    HideDots(frame._msufInlineDotsFS)
  end
  if directText and detachedPowerText then
    LayoutDirectText(frame.hpTextLeft, text, hpLeftDirect, "LEFT", "LEFT", 4, 0, "LEFT")
    LayoutDirectText(frame.hpTextCenter, text, "directHealthCenter", "CENTER", "CENTER", 0, 0, "CENTER")
    LayoutDirectText(frame.hpTextRight, text, hpRightDirect, "RIGHT", "RIGHT", -4, 0, "RIGHT")
    LayoutText(frame.powerTextLeft, "LEFT", "LEFT", 4 + (text.powerLeftX or 0), text.powerLeftY or 0, "LEFT", frame.targetPowerBar)
    LayoutText(frame.powerTextCenter, "CENTER", "CENTER", text.powerCenterX or 0, text.powerCenterY or 0, "CENTER", frame.targetPowerBar)
    LayoutText(frame.powerTextRight, "RIGHT", "RIGHT", -4 + (text.powerRightX or 0), text.powerRightY or 0, "RIGHT", frame.targetPowerBar)
  elseif directText then
    LayoutDirectText(frame.hpTextLeft, text, hpLeftDirect, "LEFT", "LEFT", 4, 0, "LEFT")
    LayoutDirectText(frame.hpTextCenter, text, "directHealthCenter", "CENTER", "CENTER", 0, 0, "CENTER")
    LayoutDirectText(frame.hpTextRight, text, hpRightDirect, "RIGHT", "RIGHT", -4, 0, "RIGHT")
    LayoutDirectText(frame.powerTextLeft, text, "directPowerLeft", "LEFT", "LEFT", 4, 0, "LEFT")
    LayoutDirectText(frame.powerTextCenter, text, "directPowerCenter", "CENTER", "CENTER", 0, 0, "CENTER")
    LayoutDirectText(frame.powerTextRight, text, "directPowerRight", "RIGHT", "RIGHT", -4, 0, "RIGHT")
  elseif barAnchoredText then
    local health = BarTextHealthAnchor(frame)
    local powerAnchor = BarTextPowerAnchor(frame, power)
    LayoutText(frame.hpTextLeft, "LEFT", "LEFT", 3 + (hpLeftX or 0), hpLeftY or 0, "LEFT", health)
    LayoutTextSpan(frame.hpTextCenter, health, 3 + (text.healthCenterX or 0), -3 + (text.healthCenterX or 0), text.healthCenterY or 0, "CENTER")
    LayoutText(frame.hpTextRight, "RIGHT", "RIGHT", -3 + (hpRightX or 0), hpRightY or 0, "RIGHT", health)
    LayoutText(frame.powerTextLeft, "LEFT", "LEFT", 2 + (text.powerLeftX or 0), text.powerLeftY or 0, "LEFT", powerAnchor)
    LayoutText(frame.powerTextCenter, "CENTER", "CENTER", text.powerCenterX or 0, text.powerCenterY or 0, "CENTER", powerAnchor)
    LayoutText(frame.powerTextRight, "RIGHT", "RIGHT", -2 + (text.powerRightX or 0), text.powerRightY or 0, "RIGHT", powerAnchor)
  elseif detachedPowerText then
    LayoutText(frame.hpTextLeft, "TOPLEFT", "TOPLEFT", 4 + (hpLeftX or 0), hpLeftY or 0, "LEFT")
    LayoutText(frame.hpTextCenter, "TOP", "TOP", text.healthCenterX or 0, text.healthCenterY or 0, "CENTER")
    LayoutText(frame.hpTextRight, "TOPRIGHT", "TOPRIGHT", -4 + (hpRightX or 0), hpRightY or 0, "RIGHT")
    LayoutText(frame.powerTextLeft, "LEFT", "LEFT", 4 + (text.powerLeftX or 0), text.powerLeftY or 0, "LEFT", frame.targetPowerBar)
    LayoutText(frame.powerTextCenter, "CENTER", "CENTER", text.powerCenterX or 0, text.powerCenterY or 0, "CENTER", frame.targetPowerBar)
    LayoutText(frame.powerTextRight, "RIGHT", "RIGHT", -4 + (text.powerRightX or 0), text.powerRightY or 0, "RIGHT", frame.targetPowerBar)
  else
    -- Reclaim padding only for the stock two-row stack on short frames.
    -- Keep manual placement, a lone value and detached bars independent.
    local powerRightY = text.powerRightY or 0
    if spec.height and hpRightX == -9 and text.powerRightX == -13 and hpRightY == -7 and powerRightY == 4
      and text.healthY == hpRightY and text.powerY == powerRightY
      and spec.showHealthText ~= false and spec.showPowerText ~= false and frame.hpTextRight and frame.powerTextRight
      and text.powerRight ~= "NONE" and select(3, ResolveHealthTextModes(text)) ~= "NONE" then
      local size = (frame.hpTextRight._msufFontSize or 0) + (frame.powerTextRight._msufFontSize or 0)
      local padding = powerRightY - hpRightY
      local room = spec.height - size - 3
      if room < padding then
        room = math.max(0, room)
        powerRightY = math.floor(room * powerRightY / padding + 0.5)
        hpRightY = powerRightY - room
      end
    end
    LayoutText(frame.hpTextLeft, "TOPLEFT", "TOPLEFT", 4 + (hpLeftX or 0), hpLeftY or 0, "LEFT")
    LayoutText(frame.hpTextCenter, "TOP", "TOP", text.healthCenterX or 0, text.healthCenterY or 0, "CENTER")
    LayoutText(frame.hpTextRight, "TOPRIGHT", "TOPRIGHT", -4 + (hpRightX or 0), hpRightY or 0, "RIGHT")
    LayoutText(frame.powerTextLeft, "BOTTOMLEFT", "BOTTOMLEFT", 4 + (text.powerLeftX or 0), text.powerLeftY or 0, "LEFT")
    LayoutText(frame.powerTextCenter, "BOTTOM", "BOTTOM", text.powerCenterX or 0, text.powerCenterY or 0, "CENTER")
    LayoutText(frame.powerTextRight, "BOTTOMRIGHT", "BOTTOMRIGHT", -4 + (text.powerRightX or 0), powerRightY, "RIGHT")
  end
  SetTextLayer(frame.hpTextLeft, text.healthLayer)
  SetTextLayer(frame.hpTextCenter, text.healthLayer)
  SetTextLayer(frame.hpTextRight, text.healthLayer)
  SetTextLayer(frame.powerTextLeft, text.powerLayer)
  SetTextLayer(frame.powerTextCenter, text.powerLayer)
  SetTextLayer(frame.powerTextRight, text.powerLayer)
  if directText then
    ApplyDirectTextColors(frame, text, spec.textColor)
  end
  Text.RefreshPowerContrast(frame)
end

function Text.SetPowerResourceHidden(frame, hidden)
  local overlay = frame.MSUFPowerTextLayer
  if not overlay or overlay._msufPowerResourceHidden == hidden then return end
  overlay._msufPowerResourceHidden = hidden
  overlay:SetShown(not hidden)
end

function Text.Apply(frame, spec)
  local text = spec and spec.text or {}
  local powerEbonMight = frame._msufPowerEbonMight == true
  local fontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
  if frame._msufTextFontAttemptEpoch ~= fontEpoch then
    InvalidateTextForFontEpoch(frame)
  end
  local sinksChanged, sinksReady = EnsureConfiguredTextSinks(frame, spec)
  if frame._msufPowerResourceMissing == true then Text.SetPowerResourceHidden(frame, true) end
  sinksChanged = EnsureNameAnchorProxy(frame, spec) or sinksChanged
  -- Run before layout cache returns: toggling hover does not require relayout.
  ApplyTextMouseover(frame, text)
  if frame._msufClassPowerOocHidden == true then
    Text.SyncPlayerPowerOocHidden(frame, true)
  end
  local layoutRevision = spec and spec._msufTextLayoutRevision
  if frame._msufGFPreviewDetached ~= true
    and not sinksChanged
    and sinksReady
    and frame._msufTextFontAttemptEpoch == fontEpoch
    and frame._msufTextPowerEbonMight == powerEbonMight
    and layoutRevision ~= nil
    and frame._msufTextLayoutRevision == layoutRevision
    -- The revision counts for the whole group, but each member's role decides about its power bar and text.
    and frame._msufTextPowerEnabled == spec.power.enabled
  then
    RefreshAppliedTextColors(frame, spec, text)
    return
  end
  -- A released group button retains its layout, but its elements hid the
  -- regions. Clear the previous shield before any slot can become visible.
  local released = frame._msufTextLayoutRevision == false
  if released and frame._msufTextRuntime then
    local rt = frame._msufTextRuntime
    for i = 1, rt.healthAbsorbSlotCount or 0 do
      SetTextCached(rt.healthAbsorbSlots[i].fs, "")
    end
    rt._lastAbsorbTextValue = nil
  end
  local signature = TextApplySignature(spec, text)
  if frame._msufGFPreviewDetached ~= true
    and not sinksChanged
    and sinksReady
    and frame._msufTextFontAttemptEpoch == fontEpoch
    and frame._msufTextPowerEbonMight == powerEbonMight
    and frame._msufTextApplySignature == signature
  then
    if released then
      ApplyValueSlotVisibility(frame, spec, text, powerEbonMight, frame._msufArenaPrepHeld)
      frame._msufTextLayoutRevision = layoutRevision
    end
    RefreshAppliedTextColors(frame, spec, text)
    return
  end
  local showName = spec and spec.showName ~= false
  local inlineEnabled = showName and spec.key == "target" and text.inlineToT and text.inlineToT.enabled == true
  if inlineEnabled then
    frame.totInlineSep = EnsureFontString(frame, "totInlineSep", "GameFontNormal", text.nameLayer, 5, "MSUFNameTextLayer")
    frame.totInlineText = EnsureFontString(frame, "totInlineText", "GameFontNormal", text.nameLayer, 5, "MSUFNameTextLayer")
  elseif frame.totInlineSep or frame.totInlineText then
    SetShownCached(frame.totInlineSep, false)
    SetShownCached(frame.totInlineText, false)
    HideDots(frame._msufInlineDotsFS)
    frame._msufInlineRaw, frame._msufInlineText, frame._msufInlineStamp = nil, nil, nil
  end
  local prep = frame._msufArenaPrepLabel
  if prep then LayoutArenaPrepText(frame, spec, prep._msufPrepR, prep._msufPrepG, prep._msufPrepB) end
  local fontsReady = SetFont(frame.nameText, spec, spec and spec.nameFontSize, "name") ~= false
  if inlineEnabled then
    if SetFont(frame.totInlineSep, spec, spec and spec.nameFontSize, "name") == false then fontsReady = false end
    if SetFont(frame.totInlineText, spec, spec and spec.nameFontSize, "name") == false then fontsReady = false end
  end
  local hpLeftSize, hpRightSize, hpLeftX, hpLeftY, hpRightX, hpRightY, hpLeftDirect, hpRightDirect = HealthSlotLayoutKeys(text)
  local hpSize, powerSize = spec and spec.healthFontSize, spec and spec.powerFontSize
  local directHP, directPower
  if text.directLayout == true then
    directHP = text.healthColorByHealth ~= true and text.healthColorByClass ~= true
    directPower = text.powerColorByType ~= true
  end
  local left, center, right = frame.hpTextLeft, frame.hpTextCenter, frame.hpTextRight
  if left and SetFont(left, spec, hpLeftSize or hpSize, "health", directHP) == false then fontsReady = false end
  if center and SetFont(center, spec, text.healthCenterFontSize or hpSize, "health", directHP) == false then fontsReady = false end
  if right and SetFont(right, spec, hpRightSize or hpSize, "health", directHP) == false then fontsReady = false end
  left, center, right = frame.powerTextLeft, frame.powerTextCenter, frame.powerTextRight
  if left and SetFont(left, spec, text.powerLeftFontSize or powerSize, "power", directPower) == false then fontsReady = false end
  if center and SetFont(center, spec, text.powerCenterFontSize or powerSize, "power", directPower) == false then fontsReady = false end
  if right and SetFont(right, spec, text.powerRightFontSize or powerSize, "power", directPower) == false then fontsReady = false end
  if fontsReady then
    frame._msufTextFontPending = nil
  else
    frame._msufTextFontPending = true
  end
  frame._msufNameTextR, frame._msufNameTextG, frame._msufNameTextB, frame._msufNameTextA = nil, nil, nil, nil
  frame._msufInlineTextR, frame._msufInlineTextG, frame._msufInlineTextB, frame._msufInlineTextA = nil, nil, nil, nil
  frame._msufLastNameRaw, frame._msufLastNameText, frame._msufLastNameShortenStamp = nil, nil, nil
  frame._msufPowerTextColorInitialized = nil
  frame._msufPowerTextColorType = nil
  frame._msufPowerTextColorToken = nil
  frame._msufPowerTextR, frame._msufPowerTextG, frame._msufPowerTextB, frame._msufPowerTextA = nil, nil, nil, nil
  frame._msufHealthTextR, frame._msufHealthTextG, frame._msufHealthTextB, frame._msufHealthTextA = nil, nil, nil, nil
  frame._msufInlineActiveDots = nil
  PositionConfiguredText(frame, spec, text, inlineEnabled,
    hpLeftX, hpLeftY, hpRightX, hpRightY, hpLeftDirect, hpRightDirect)

  if frame.nameText then
    frame.nameText._msufShown = nil
  end
  SetShownCached(frame.nameText, showName and not prep)
  if prep and frame._msufNameDotsFS and frame._msufNameDotsFS._msufShown then
    SetShownCached(frame._msufNameDotsFS, false)
  elseif not showName then
    HideDots(frame._msufNameDotsFS)
  end
  SetShownCached(frame.totInlineSep, inlineEnabled and showName)
  SetShownCached(frame.totInlineText, inlineEnabled and showName)
  if not (inlineEnabled and showName) then
    HideDots(frame._msufInlineDotsFS)
  end
  ApplyValueSlotVisibility(frame, spec, text, powerEbonMight)
  frame._msufPowerTextColorInitialized = nil
  frame._msufPowerTextColorType = nil
  frame._msufPowerTextColorToken = nil
  frame._msufHealthTextR, frame._msufHealthTextG, frame._msufHealthTextB, frame._msufHealthTextA = nil, nil, nil, nil
  local rt = CompileTextRuntime(frame, spec, text)
  -- Only shown slots compile, and the live opponent needs them, so the preparation hides them afterwards.
  if frame._msufArenaPrepHeld then ApplyValueSlotVisibility(frame, spec, text, powerEbonMight, true) end
  if UpdateHealthTextColor then
    UpdateHealthTextColor(frame, rt, frame.MSUFUnitKey)
  end
  if frame.nameText then
    ApplyNameTextColor(frame, frame.MSUFUnitKey)
  end
  if frame._msufNameRelativeStatus == true and RefreshNameRelativeStatusAnchors then
    RefreshNameRelativeStatusAnchors(frame)
  end
  frame._msufTextApplySignature = signature
  frame._msufTextLayoutRevision = layoutRevision
  frame._msufTextPowerEbonMight = powerEbonMight
  frame._msufTextPowerEnabled = spec and spec.power and spec.power.enabled
  frame._msufTextColorRevision = spec and spec._msufTextColorRevision
  frame._msufTextFontAttemptEpoch = fontEpoch
  frame._msufTextFontEpoch = fontsReady and fontEpoch or nil
  if frame.MSUFUnitKey == "player" and frame._msufHealthTextMirror then
    frame._msufHealthTextMirror(frame)
  end
end
