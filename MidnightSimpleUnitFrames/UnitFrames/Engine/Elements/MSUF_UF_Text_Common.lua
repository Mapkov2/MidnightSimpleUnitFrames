local _, MSUF = ...

local C = MSUF.UFBarTextCommon
if not C then return end
local IsArenaOpponentUnit = C.IsArenaOpponentUnit

-- While the client hides the class of one of these units, its class colour comes back marked (SECRET_NATIVE_CLASS_COLOR) and
-- not as the fallback blue. The targets of party and raid members are on the bars of MSUF_GroupFrames_Additional.lua.
local SECRET_CLASS_UNITS = { target = true, targettarget = true, focus = true, focustarget = true, pettarget = true, playertarget = true }
for i = 1, 4 do SECRET_CLASS_UNITS["party" .. i .. "target"] = true end
for i = 1, 40 do SECRET_CLASS_UNITS["raid" .. i .. "target"] = true end
local function SecretClassColorAllowed(unit)
  return SECRET_CLASS_UNITS[unit] or IsArenaOpponentUnit(unit)
end


-- UF text common export shim.
-- Pulls the shared bar/text helper bundle into local symbols for legacy split modules. Keep
-- behavioral changes in MSUF_UF_Elements_BarsCommon.lua so the text runtime stays consistent.
local UF = C.UF
local ReadUnitIsPlayerCached = UF.ReadUnitIsPlayerCached
local ReadUnitClassCached = UF.ReadUnitClassCached
local CreateFrame = C.CreateFrame
local UnitClass = C.UnitClass
local UnitExists = C.UnitExists
local UnitHealth = C.UnitHealth
local UnitHealthMax = C.UnitHealthMax
local UnitGetTotalAbsorbs = C.UnitGetTotalAbsorbs
local UnitPower = C.UnitPower
local UnitPowerMax = C.UnitPowerMax
local UnitPowerType = C.UnitPowerType
local ResolveDisplayedPowerIdentity = C.ResolveDisplayedPowerIdentity
local UnitHealthPercent = C.UnitHealthPercent
local UnitPowerPercent = C.UnitPowerPercent
local AbbreviateNumbers = C.AbbreviateNumbers
local BreakUpLargeNumbers = C.BreakUpLargeNumbers
local AbbreviateLargeNumbers = C.AbbreviateLargeNumbers
local InCombatLockdown = C.InCombatLockdown
local UnitName = C.UnitName
local UnitIsPlayer = C.UnitIsPlayer
local UnitIsDeadOrGhost = C.UnitIsDeadOrGhost
local UnitIsConnected = C.UnitIsConnected
local UnitReaction = C.UnitReaction
local UnitSelectionColor = C.UnitSelectionColor
local PowerBarColor = C.PowerBarColor
local RAID_CLASS_COLORS = C.RAID_CLASS_COLORS
local C_ClassColor_GetClassColor = C_ClassColor and C_ClassColor.GetClassColor
local type = C.type
local tonumber = C.tonumber
local format = C.format
local abs = C.abs
local floor = C.floor
local max = C.max
local GetTime = C.GetTime
local StatusBarInterpolation = C.StatusBarInterpolation
local SMOOTH_INTERP = C.SMOOTH_INTERP
local WHITE = C.WHITE
local SCALE_100 = C.SCALE_100
local ABSORB_HEALTH_MODE_BASE = C.ABSORB_HEALTH_MODE_BASE
local REVERSE_HEALTH_MODE = C.REVERSE_HEALTH_MODE
local EMPTY_EVENTS = C.EMPTY_EVENTS
local POWER_EVENTS = C.POWER_EVENTS
local POWER_EVENTS_FREQUENT = C.POWER_EVENTS_FREQUENT
local TEXT_EVENT_SETS = C.TEXT_EVENT_SETS
local TEXT_EVENT_SETS_ABSORB = C.TEXT_EVENT_SETS_ABSORB
local ClampFrameLayer = C.ClampFrameLayer
local DrawSubLayer = C.DrawSubLayer
local GetLayerBaseLevel = C.GetLayerBaseLevel
local SetStatusTexture = C.SetStatusTexture
local ApplyStatusColor = C.ApplyStatusColor
local SetBarMinMax = C.SetBarMinMax
local SetBarValue = C.SetBarValue
local SnapBarInterpolation = C.SnapBarInterpolation
local SetBarSmoothing = C.SetBarSmoothing
local ApplyTextureColor = C.ApplyTextureColor
local SetShownCached = C.SetShownCached
local SetFrameLevelCached = C.SetFrameLevelCached
local ExternalFrameWidth = C.ExternalFrameWidth
local ClassColorForToken = C.ClassColorForToken
local ClassColor = C.ClassColor
local UnitNPCKind = C.UnitNPCKind
local UnitTapDenied = C.UnitTapDenied
local NPCColor = C.NPCColor
local GradientColor = C.GradientColor
local HealthColor = C.HealthColor
local ApplyBackgrounds = C.ApplyBackgrounds
local PowerColor = C.PowerColor
local Text = MSUF.UFText or {}
MSUF.UFText = Text
local Secrets = MSUF.Secrets or {}

-- Retail secret values can flow through health/color APIs during restricted
-- states. Cache normal numbers, but never persist secret-backed color tuples.
local nativeSecrets = issecretvalue ~= nil
local issecretvalue = issecretvalue
local ClearFontStringApplyCaches = MSUF.Require("MSUF_ClearFontStringApplyCaches", "UnitFrames/Engine/Elements/MSUF_UF_Text_Common.lua")
local MarkFontApplyFailed = MSUF.Require("MSUF_MarkFontApplyFailed", "UnitFrames/Engine/Elements/MSUF_UF_Text_Common.lua")
local SECRET_NATIVE_CLASS_COLOR = 2
local DispatchClassColor = C.DispatchClassColor

local STANDARD_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local EXPRESSWAY_REGULAR = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway Regular.ttf"
local EXPRESSWAY_SEMIBOLD = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Fonts\\Expressway SemiBold.ttf"

local function ResolveRoleFont(font, role, size)
  if type(font) ~= "string" or font == "" then return font end
  local normalized = font:gsub("/", "\\"):lower()
  local regular = EXPRESSWAY_REGULAR:lower()
  if normalized ~= regular and not normalized:match("\\expressway regular%.ttf$") then return font end
  if role == "name" or ((role == "health" or role == "power") and (tonumber(size) or 12) <= 10) then
    return EXPRESSWAY_SEMIBOLD
  end
  return font
end

-- The font clamp and the checked SetFont live in MSUF_UF_Shared.lua so the
-- status indicator element and this text runtime apply fonts through one path.
local ClampFontSize = UF.Shared.ClampFontSize
local ApplyFontChecked = UF.Shared.ApplyFontChecked

local function SetFont(fs, spec, size, role, separateColor)
  if not fs then
    return true
  end
  local fontSize = ClampFontSize(size, 12)
  local font = ResolveRoleFont((spec and spec.font) or STANDARD_FONT, role, fontSize)
  local flags = spec and spec.fontFlags or "OUTLINE"
  local fontEpoch = tonumber(MSUF_FontApplyEpoch) or 0
  local fontReady = fs._msufFontPending ~= true
  if fs._msufFontAttemptEpoch ~= fontEpoch
    or fs._msufFont ~= font
    or fs._msufFontSize ~= fontSize
    or fs._msufFontFlags ~= flags
  then
    -- A new font can clear a color owned by the layout.
    if separateColor then fs._msufTextR = nil end
    if ApplyFontChecked(fs, font, fontSize, flags) then
      fs._msufFont = font
      fs._msufFontSize = fontSize
      fs._msufFontFlags = flags
      fs._msufFontEpoch = fontEpoch
      fs._msufFontAttemptEpoch = fontEpoch
      fs._msufFontPending = nil
      fontReady = true
    else
      if font ~= STANDARD_FONT then ApplyFontChecked(fs, STANDARD_FONT, fontSize, flags) end
      ClearFontStringApplyCaches(fs)
      -- Remember this epoch's bounded fallback attempt so ordinary unit events
      -- do not retry SetFont. The coordinator's next epoch is the retry owner.
      fs._msufFont, fs._msufFontSize, fs._msufFontFlags = font, fontSize, flags
      fs._msufFontEpoch = nil
      fs._msufFontAttemptEpoch = fontEpoch
      fs._msufFontPending = true
      MarkFontApplyFailed(font)
      fontReady = false
    end
  end
  if not separateColor then
    local color = spec and spec.textColor
    if spec and spec.text then
      if role == "health" then color = spec.text.healthTextColor or color
      elseif role == "power" then color = spec.text.powerTextColor or color end
    end
    local r, g, b, a = color and color.r or 1, color and color.g or 1, color and color.b or 1, color and color.a or 1
    if fs._msufTextR ~= r or fs._msufTextG ~= g or fs._msufTextB ~= b or fs._msufTextA ~= a then
      fs:SetTextColor(r, g, b, a)
      fs._msufTextR, fs._msufTextG, fs._msufTextB, fs._msufTextA = r, g, b, a
    end
  end
  if fs.SetShadowOffset then
    local shadowOn = spec and spec.fontShadow == true
    local sx = shadowOn and (tonumber(spec and spec.fontShadowX) or 1) or 0
    local sy = shadowOn and (tonumber(spec and spec.fontShadowY) or -1) or 0
    local sa = shadowOn and (tonumber(spec and spec.fontShadowAlpha) or 1) or 0
    if fs._msufShadowX ~= sx or fs._msufShadowY ~= sy or fs._msufShadowA ~= sa then
      if shadowOn and fs.SetShadowColor then fs:SetShadowColor(0, 0, 0, sa) end
      fs:SetShadowOffset(sx, sy)
      fs._msufShadowX, fs._msufShadowY, fs._msufShadowA = sx, sy, sa
    end
  end
  return fontReady
end

-- A detached bar can put a light number over an equally light fill (e.g. energy).
-- Keep its colour readable across the filled and empty parts without changing the saved font.
local function LightRGB(r, g, b)
  if nativeSecrets and (issecretvalue(r) or issecretvalue(g) or issecretvalue(b)) then return false end
  return r and g and b and 0.2126 * r + 0.7152 * g + 0.0722 * b >= 0.70
end
local function PowerContrast(fs, bright)
  if not (fs and fs.SetShadowOffset and fs.SetShadowColor) then return end
  local on = bright and LightRGB(fs._msufTextR, fs._msufTextG, fs._msufTextB)
  local alpha = on and 0.9 or 0
  if fs._msufShadowA == alpha then return end
  local offset = on and 1 or 0
  if on then fs:SetShadowColor(0, 0, 0, alpha) end
  fs:SetShadowOffset(offset, -offset)
  fs._msufShadowX, fs._msufShadowY, fs._msufShadowA = offset, -offset, alpha
end
function Text.RefreshPowerContrast(frame)
  local spec = frame.MSUFSpec
  local power = spec and spec.power
  if not (power and power.enabled and power.detached and power.textOnDetached) or spec.fontShadow then return end
  local flags = spec.fontFlags or "OUTLINE"
  if flags ~= "" and flags ~= "MONOCHROME" then return end
  local bar = frame.targetPowerBar
  local bright = bar and LightRGB(bar._msufR, bar._msufG, bar._msufB)
  PowerContrast(frame.powerTextLeft, bright)
  PowerContrast(frame.powerTextCenter, bright)
  PowerContrast(frame.powerTextRight, bright)
end

local function SetPowerTextColor(frame, r, g, b, a)
  a = a or 1
  if frame._msufPowerTextR == r
    and frame._msufPowerTextG == g
    and frame._msufPowerTextB == b
    and frame._msufPowerTextA == a then
    return
  end
  local left, center, right = frame.powerTextLeft, frame.powerTextCenter, frame.powerTextRight
  if left then
    left:SetTextColor(r, g, b, a)
    left._msufTextR, left._msufTextG, left._msufTextB, left._msufTextA = r, g, b, a
  end
  if center then
    center:SetTextColor(r, g, b, a)
    center._msufTextR, center._msufTextG, center._msufTextB, center._msufTextA = r, g, b, a
  end
  if right then
    right:SetTextColor(r, g, b, a)
    right._msufTextR, right._msufTextG, right._msufTextB, right._msufTextA = r, g, b, a
  end
  frame._msufPowerTextR, frame._msufPowerTextG, frame._msufPowerTextB, frame._msufPowerTextA = r, g, b, a
  Text.RefreshPowerContrast(frame)
end

local function SetHealthTextSlotColor(fs, r, g, b, a)
  if not fs then
    return
  end
  fs:SetTextColor(r, g, b, a)
  fs._msufTextR, fs._msufTextG, fs._msufTextB, fs._msufTextA = r, g, b, a
end

local function SetHealthTextSlotColorSecret(fs, r, g, b, a)
  if not fs then
    return
  end
  fs:SetTextColor(r, g, b, a)
  -- Do not memoize secret colors. Equality checks on later plain numbers would
  -- otherwise incorrectly skip SetTextColor after the secure value resolves.
  fs._msufTextR, fs._msufTextG, fs._msufTextB, fs._msufTextA = nil, nil, nil, nil
end

local function SetHealthTextSlotsColor(rt, setter, r, g, b, a)
  -- Captions share the physical font strings but never enter the numeric writer arrays.
  if not rt or rt.healthHasLabel then return false end
  local slots, count = rt.healthSlots, rt.healthValueSlotCount or 0
  for i = 1, count do setter(slots[i].fs, r, g, b, a) end
  local absorbs = rt.healthAbsorbSlotCount or 0
  for i = 1, absorbs do setter(rt.healthAbsorbSlots[i].fs, r, g, b, a) end
  return count + absorbs > 0
end

local function SetHealthTextColor(frame, rt, r, g, b, a)
  local secretAlpha = issecretvalue(a) == true
  if not secretAlpha and a == nil then a = 1 end
  -- issecretvalue is authoritative for each component: a false result means the
  -- value is a plain Lua number and may be compared/memoized safely. Any secret
  -- component routes through the secret setter, which also clears the memo so a
  -- later plain tuple can never be skipped against a stale secret write.
  if issecretvalue(r) == true or issecretvalue(g) == true
    or issecretvalue(b) == true or secretAlpha then
    if not SetHealthTextSlotsColor(rt, SetHealthTextSlotColorSecret, r, g, b, a) then
      SetHealthTextSlotColorSecret(frame.hpTextLeft, r, g, b, a)
      SetHealthTextSlotColorSecret(frame.hpTextCenter, r, g, b, a)
      SetHealthTextSlotColorSecret(frame.hpTextRight, r, g, b, a)
    end
    frame._msufHealthTextR, frame._msufHealthTextG, frame._msufHealthTextB, frame._msufHealthTextA = nil, nil, nil, nil
    return
  end
  if frame._msufHealthTextR == r
    and frame._msufHealthTextG == g
    and frame._msufHealthTextB == b
    and frame._msufHealthTextA == a then
    return
  end
  if not SetHealthTextSlotsColor(rt, SetHealthTextSlotColor, r, g, b, a) then
    SetHealthTextSlotColor(frame.hpTextLeft, r, g, b, a)
    SetHealthTextSlotColor(frame.hpTextCenter, r, g, b, a)
    SetHealthTextSlotColor(frame.hpTextRight, r, g, b, a)
  end
  frame._msufHealthTextR, frame._msufHealthTextG, frame._msufHealthTextB, frame._msufHealthTextA = r, g, b, a
end

local function BaseTextColor(frame)
  local spec = frame and frame.MSUFSpec
  local color = spec and spec.textColor
  return color and color.r or 1, color and color.g or 1, color and color.b or 1, color and color.a or 1
end

local function HealthGradientFromValues(frame, hp, hpMax)
  if nativeSecrets and (issecretvalue(hp) == true or issecretvalue(hpMax) == true) then
    -- Secret health values cannot be normalized safely. Fall back to the runtime
    -- color provider or the configured base text color.
    return nil
  end
  hp = tonumber(hp)
  hpMax = tonumber(hpMax)
  if not hp or not hpMax or hpMax <= 0 then
    return nil
  end
  local pct = hp / hpMax
  if pct < 0 then
    pct = 0
  elseif pct > 1 then
    pct = 1
  end
  local spec = frame and frame.MSUFSpec
  local health = spec and spec.health or nil
  local lr, lg, lb = health and health.gradientLowR or 1, health and health.gradientLowG or 0, health and health.gradientLowB or 0
  local mr, mg, mb = health and health.gradientMidR or 1, health and health.gradientMidG or 1, health and health.gradientMidB or 0
  local hr, hg, hb = health and health.gradientHighR or 0, health and health.gradientHighG or 1, health and health.gradientHighB or 0
  if pct <= 0.5 then
    local t = pct * 2
    return lr + (mr - lr) * t, lg + (mg - lg) * t, lb + (mb - lb) * t, 1
  end
  local t = (pct - 0.5) * 2
  return mr + (hr - mr) * t, mg + (hg - mg) * t, mb + (hb - mb) * t, 1
end

--- Scene health text uses the sample values or its profile palette, without a unit query.
local function SetSampleHealthTextColor(frame, rt, hp, hpMax, profile, class)
  local r, g, b
  if profile and class and rt.healthColorByClass then
    r, g, b = UF.Config.ResolveClassColor(profile, class)
  else
    r, g, b = HealthGradientFromValues(frame, hp, hpMax)
  end
  if not r then return false end
  local a = rt.healthTextAlpha
  if a == nil then
    local _
    _, _, _, a = BaseTextColor(frame)
  end
  SetHealthTextColor(frame, rt, r, g, b, a)
  return true
end

local function HealthTextColor(frame, unit, hp, hpMax, rt)
  local a = rt and rt.healthTextAlpha
  if frame and frame._msufHealthColorByHealth == true then
    local at = frame._msufGradStashAt
    if at and ((GetTime and GetTime() or 0) - at) < 0.2 then
      if a == nil then
        local _
        _, _, _, a = BaseTextColor(frame)
      end
      return frame._msufGradStashR, frame._msufGradStashG, frame._msufGradStashB, a
    end
  end
  local r, g, b, raw = GradientColor(unit, nil, frame)
  if raw == true then
    if a == nil then
      local _
      _, _, _, a = BaseTextColor(frame)
    end
    return r, g, b, a
  end
  if nativeSecrets ~= true then
    local gr, gg, gb = HealthGradientFromValues(frame, hp, hpMax)
    if gr then
      r, g, b = gr, gg, gb
    else
      r = nil
    end
  else
    r = nil
  end
  if r then
    if a == nil then
      local _
      _, _, _, a = BaseTextColor(frame)
    end
    return r, g, b, a
  end
  return BaseTextColor(frame)
end

local function UpdateHealthTextColor(frame, rt, unit, hp, hpMax)
  if not (rt and frame) then
    return
  end
  if rt.healthColorByClass == true then
    local colorUnit = unit or frame.MSUFUnitKey
    local r, g, b, secretClass
    if SecretClassColorAllowed(colorUnit) then
      r, g, b, secretClass = DispatchClassColor(frame, colorUnit, true)
    else
      r, g, b = ClassColor(colorUnit)
    end
    local a = rt.healthTextAlpha
    if a == nil then
      local _
      _, _, _, a = BaseTextColor(frame)
    end
    if secretClass == SECRET_NATIVE_CLASS_COLOR then
      local classColor = C_ClassColor_GetClassColor and C_ClassColor_GetClassColor(r)
      if classColor then
        local sr, sg, sb = classColor:GetRGB()
        SetHealthTextColor(frame, rt, sr, sg, sb, a)
        rt._textGradientPct = nil
        return
      end
      r, g, b = 0.12, 0.62, 0.95 -- per-event path: literal stays inline (LOADK); mirrors UF.Shared.FallbackClassColor()
    end
    SetHealthTextColor(frame, rt, r, g, b, a)
    rt._textGradientPct = nil
    return
  end
  if rt.healthColorByHealth ~= true then return end
  -- Bucket non-secret health percentages to avoid text-color churn on every
  -- health tick while preserving exact updates for secret/runtime-only values.
  -- With native secrets present, plain values are detected via issecretvalue so
  -- fully-readable units keep the bucket fast path; secret values always take
  -- the exact update below.
  if (issecretvalue(hp) ~= true and issecretvalue(hpMax) ~= true)
    and type(hp) == "number" and type(hpMax) == "number" and hpMax > 0 then
    local bucket = floor((hp / hpMax) * 100 + 0.5)
    if rt._textGradientPct == bucket then
      return
    end
    SetHealthTextColor(frame, rt, HealthTextColor(frame, unit or frame.MSUFUnitKey, hp, hpMax, rt))
    rt._textGradientPct = bucket
    return
  end
  rt._textGradientPct = nil
  SetHealthTextColor(frame, rt, HealthTextColor(frame, unit or frame.MSUFUnitKey, hp, hpMax, rt))
end

local function SetNameTextColor(frame, r, g, b, a)
  a = a or 1
  if frame._msufNameTextR == r
    and frame._msufNameTextG == g
    and frame._msufNameTextB == b
    and frame._msufNameTextA == a then
    return
  end
  if frame.nameText then
    frame.nameText:SetTextColor(r, g, b, a)
  end
  if frame._msufNameDotsFS then
    frame._msufNameDotsFS:SetTextColor(r, g, b, a)
  end
  frame._msufNameTextR, frame._msufNameTextG, frame._msufNameTextB, frame._msufNameTextA = r, g, b, a
end

local function PlainUnitIsPlayer(frame, unit)
  -- A secret unit token is never compared: the check comes before anything
  -- that looks at the token, the arena test below included.
  if issecretvalue(unit) == true or unit == nil then
    return nil
  end
  -- Arena tokens are player-only even while their identity APIs return secret
  -- values. This is the same native-pass-through contract used by the shared
  -- GroupFrames color path; no opponent identity is inspected in Lua.
  if IsArenaOpponentUnit(unit) then
    return true
  end
  -- ReadUnitIsPlayerCached already checks the bound dispatch state first.
  local isPlayer, known = ReadUnitIsPlayerCached(frame, unit)
  if known == true then return isPlayer == true end
  return nil
end

local function TextWantsNPCTypeColor(text)
  return text and text.npcColorMode == "type" and text.npcTypeColorText ~= false
end

local function NameTextColorFor(frame, unit, classNames, npcNames, keyOverride, npcClassNames, npcTint)
  local spec = frame and frame.MSUFSpec
  local fallback = spec and spec.textColor
  local fr, fg, fb, fa = fallback and fallback.r or 1, fallback and fallback.g or 1, fallback and fallback.b or 1, fallback and fallback.a or 1
  if not classNames and not npcNames and not npcClassNames and not npcTint then
    return fr, fg, fb, fa
  end
  local isPlayer = PlainUnitIsPlayer(frame, unit)
  if isPlayer == nil then
    -- A preview scene frame holds no unit and asks the client nothing: its sample class stands for a player.
    if classNames and issecretvalue(unit) ~= true and unit == nil then
      local r, g, b = ClassColorForToken(frame and frame._msufPortraitSampleClass)
      if r ~= nil then return r, g, b, fa end
    end
    return fr, fg, fb, fa
  end
  if isPlayer then
    if classNames then
      local r, g, b, secretClass = DispatchClassColor(
        frame, unit, SecretClassColorAllowed(unit))
      return r, g, b, fa, secretClass
    end
  else
    if npcTint then return npcTint.r, npcTint.g, npcTint.b, fa end
    if npcClassNames then
      local _, class = ReadUnitClassCached(frame, unit)
      if issecretvalue(class) ~= true and class then
        local r, g, b
        if ClassColorForToken then
          r, g, b = ClassColorForToken(class)
        end
        if r == nil then
          r, g, b = DispatchClassColor(frame, unit)
        end
        return r, g, b, fa
      end
    end
    if npcNames or npcClassNames then
      local r, g, b = NPCColor(UnitNPCKind(frame, unit, spec, true, keyOverride))
      return r, g, b, fa
    end
  end
  return fr, fg, fb, fa
end

local function NameTextColor(frame, unit)
  local spec = frame and frame.MSUFSpec
  local text = spec and spec.text or {}
  -- A mob tagged by someone else reads gray in every name color mode, the same
  -- way the bar does; it outranks class, NPC and custom name colors.
  if text.tapDeniedGray == true and UnitTapDenied and UnitTapDenied(frame, unit) then
    local r, g, b = NPCColor("tapped")
    local fallback = spec and spec.textColor
    return r, g, b, fallback and fallback.a or 1
  end
  local override = text.nameColor
  local npcTypeColor = TextWantsNPCTypeColor(text)
  if type(override) == "table" and not npcTypeColor then
    local tint = text.nameNpcTint
    if tint and PlainUnitIsPlayer(frame, unit) == false then return tint.r, tint.g, tint.b, override.a or 1 end
    return override.r or 1, override.g or 1, override.b or 1, override.a or 1
  end
  return NameTextColorFor(frame, unit, text.nameClassColor == true, text.nameNpcColor == true or npcTypeColor,
    nil, text.nameNpcClassColor == true, text.nameNpcTint)
end

local function SetInlineTextColor(frame, r, g, b, a)
  a = a or 1
  if frame._msufInlineTextR == r
    and frame._msufInlineTextG == g
    and frame._msufInlineTextB == b
    and frame._msufInlineTextA == a then
    return
  end
  if frame.totInlineText then
    frame.totInlineText:SetTextColor(r, g, b, a)
  end
  if frame._msufInlineDotsFS then
    frame._msufInlineDotsFS:SetTextColor(r, g, b, a)
  end
  frame._msufInlineTextR, frame._msufInlineTextG, frame._msufInlineTextB, frame._msufInlineTextA = r, g, b, a
end

local function InlineTextColor(frame, unit, inline)
  local spec = frame and frame.MSUFSpec
  local fallback = spec and spec.textColor
  local fr, fg, fb, fa = fallback and fallback.r or 1, fallback and fallback.g or 1, fallback and fallback.b or 1, fallback and fallback.a or 1
  local mode = inline and inline.colorMode or "AUTO"
  if mode == "DEFAULT" then
    return fr, fg, fb, fa
  elseif mode == "TARGET_NAME" then
    local r, g, b = inline.targetNameColorR, inline.targetNameColorG, inline.targetNameColorB
    if r ~= nil then
      local tint = inline.targetNameNpcTint
      if tint and PlainUnitIsPlayer(frame, frame.MSUFUnitKey) == false then return tint.r, tint.g, tint.b, fa end
      return r, g or 1, b or 1, fa
    end
    return NameTextColorFor(frame, frame.MSUFUnitKey, inline.targetNameClassColor == true,
      inline.targetNameNpcColor == true, nil, inline.targetNameNpcClassColor == true, inline.targetNameNpcTint)
  elseif mode == "TOT_NAME" then
    local r, g, b = inline.totNameColorR, inline.totNameColorG, inline.totNameColorB
    if r ~= nil then return r, g or 1, b or 1, fa end
    return NameTextColorFor(frame, unit, inline.totNameClassColor == true, inline.totNameNpcColor == true,
      "targettarget", inline.totNameNpcClassColor == true, inline.totNameNpcTint)
  end

  local isPlayer = PlainUnitIsPlayer(frame, unit)
  if isPlayer == nil then
    return fr, fg, fb, fa
  end
  if mode == "NPC" then
    if not isPlayer then
      local r, g, b = NPCColor(UnitNPCKind(frame, unit, spec, true, "targettarget"))
      return r, g, b, fa
    end
    return fr, fg, fb, fa
  end
  if isPlayer then
    if inline and inline.targetNameClassColor == true then
      local r, g, b, secretClass = DispatchClassColor(
        frame, unit, SecretClassColorAllowed(unit))
      return r, g, b, fa, secretClass
    end
    local r, g, b = inline and inline.targetNameColorR, inline and inline.targetNameColorG, inline and inline.targetNameColorB
    if r ~= nil then return r, g or 1, b or 1, fa end
  else
    if inline and inline.targetNameNpcTint then
      local tint = inline.targetNameNpcTint
      return tint.r, tint.g, tint.b, fa
    end
    if inline and inline.targetNameNpcClassColor == true then
      local _, class = ReadUnitClassCached(frame, unit)
      if issecretvalue(class) ~= true and class then
        local r, g, b = DispatchClassColor(frame, unit)
        return r, g, b, fa
      end
    end
    if inline and (inline.targetNameNpcColor == true or inline.targetNameNpcClassColor == true) then
      local r, g, b = NPCColor(UnitNPCKind(frame, unit, spec, true, "targettarget"))
      return r, g, b, fa
    end
  end
  return fr, fg, fb, fa
end

local function ApplySecretClassTextColor(primary, secondary, class, alpha)
  local classColor = C_ClassColor_GetClassColor and C_ClassColor_GetClassColor(class)
  if not classColor then return false end
  -- Keep the secret RGB tuple only on this stack frame so both text regions
  -- share one native lookup. Do not inspect it or persist it in Lua caches.
  local r, g, b = classColor:GetRGB()
  if primary then primary:SetTextColor(r, g, b, alpha) end
  if secondary then secondary:SetTextColor(r, g, b, alpha) end
  return true
end

local function ApplyNameTextColor(frame, unit)
  local r, g, b, a, secretClass = NameTextColor(frame, unit)
  if secretClass == SECRET_NATIVE_CLASS_COLOR then
    if ApplySecretClassTextColor(frame and frame.nameText, frame and frame._msufNameDotsFS, r, a) then
      frame._msufNameTextR, frame._msufNameTextG, frame._msufNameTextB, frame._msufNameTextA = nil, nil, nil, nil
      return
    end
    r, g, b = 0.12, 0.62, 0.95 -- per-event path: literal stays inline (LOADK); mirrors UF.Shared.FallbackClassColor()
  end
  SetNameTextColor(frame, r, g, b, a)
end

local function ApplyInlineTextColor(frame, unit, inline)
  local r, g, b, a, secretClass = InlineTextColor(frame, unit, inline)
  if secretClass == SECRET_NATIVE_CLASS_COLOR then
    if ApplySecretClassTextColor(frame and frame.totInlineText, frame and frame._msufInlineDotsFS, r, a) then
      frame._msufInlineTextR, frame._msufInlineTextG, frame._msufInlineTextB, frame._msufInlineTextA = nil, nil, nil, nil
      return
    end
    r, g, b = 0.12, 0.62, 0.95 -- per-event path: literal stays inline (LOADK); mirrors UF.Shared.FallbackClassColor()
  end
  SetInlineTextColor(frame, r, g, b, a)
end
Text.C = C
Text.UF = UF
Text.Secrets = Secrets
Text.IsSecret = Secrets.IsSecret
Text.IsNil = Secrets.IsNil
Text.ValueOrDefault = Secrets.ValueOrDefault
Text.CreateFrame = CreateFrame
Text.UnitClass = UnitClass
Text.UnitExists = UnitExists
Text.UnitHealth = UnitHealth
Text.UnitHealthMax = UnitHealthMax
Text.UnitGetTotalAbsorbs = UnitGetTotalAbsorbs
Text.UnitPower = UnitPower
Text.UnitPowerMax = UnitPowerMax
Text.UnitPowerType = UnitPowerType
Text.ResolveDisplayedPowerIdentity = ResolveDisplayedPowerIdentity
Text.UnitHealthPercent = UnitHealthPercent
Text.UnitPowerPercent = UnitPowerPercent
Text.AbbreviateNumbers = AbbreviateNumbers
Text.BreakUpLargeNumbers = BreakUpLargeNumbers
Text.AbbreviateLargeNumbers = AbbreviateLargeNumbers
Text.InCombatLockdown = InCombatLockdown
Text.UnitName = UnitName
Text.UnitIsPlayer = UnitIsPlayer
Text.UnitIsDeadOrGhost = UnitIsDeadOrGhost
Text.UnitIsConnected = UnitIsConnected
Text.UnitReaction = UnitReaction
Text.UnitSelectionColor = UnitSelectionColor
Text.PowerBarColor = PowerBarColor
Text.RAID_CLASS_COLORS = RAID_CLASS_COLORS
Text.type = type
Text.tonumber = tonumber
Text.format = format
Text.abs = abs
Text.floor = floor
Text.max = max
Text.GetTime = GetTime
Text.StatusBarInterpolation = StatusBarInterpolation
Text.SMOOTH_INTERP = SMOOTH_INTERP
Text.WHITE = WHITE
Text.SCALE_100 = SCALE_100
Text.ABSORB_HEALTH_MODE_BASE = ABSORB_HEALTH_MODE_BASE
Text.REVERSE_HEALTH_MODE = REVERSE_HEALTH_MODE
Text.EMPTY_EVENTS = EMPTY_EVENTS
Text.POWER_EVENTS = POWER_EVENTS
Text.POWER_EVENTS_FREQUENT = POWER_EVENTS_FREQUENT
Text.TEXT_EVENT_SETS = TEXT_EVENT_SETS
Text.TEXT_EVENT_SETS_ABSORB = TEXT_EVENT_SETS_ABSORB
Text.ClampFrameLayer = ClampFrameLayer
Text.DrawSubLayer = DrawSubLayer
Text.GetLayerBaseLevel = GetLayerBaseLevel
Text.SetStatusTexture = SetStatusTexture
Text.ApplyStatusColor = ApplyStatusColor
Text.SetBarMinMax = SetBarMinMax
Text.SetBarValue = SetBarValue
Text.SnapBarInterpolation = SnapBarInterpolation
Text.SetBarSmoothing = SetBarSmoothing
Text.ApplyTextureColor = ApplyTextureColor
Text.SetShownCached = SetShownCached
Text.SetFrameLevelCached = SetFrameLevelCached
Text.ExternalFrameWidth = ExternalFrameWidth
Text.ClassColor = ClassColor
Text.UnitNPCKind = UnitNPCKind
Text.NPCColor = NPCColor
Text.GradientColor = GradientColor
Text.HealthColor = HealthColor
Text.ApplyBackgrounds = ApplyBackgrounds
Text.PowerColor = PowerColor
Text.SetFont = SetFont
Text.ResolveRoleFont = ResolveRoleFont
Text.SetPowerTextColor = SetPowerTextColor
Text.SetHealthTextColor = SetHealthTextColor
Text.HealthTextColor = HealthTextColor
Text.UpdateHealthTextColor = UpdateHealthTextColor
Text.SetSampleHealthTextColor = SetSampleHealthTextColor
Text.SetNameTextColor = SetNameTextColor
Text.NameTextColorFor = NameTextColorFor
Text.NameTextColor = NameTextColor
Text.ApplyNameTextColor = ApplyNameTextColor
Text.NPCTypeTextColorEnabled = TextWantsNPCTypeColor
Text.SetInlineTextColor = SetInlineTextColor
Text.InlineTextColor = InlineTextColor
Text.ApplyInlineTextColor = ApplyInlineTextColor
