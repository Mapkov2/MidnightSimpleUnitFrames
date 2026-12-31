local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "MSUF_UF_Elements_TempMaxHealth.lua")

local C = MSUF.UFBarTextCommon
local UF = C.UF
if not UF then return end

local CreateFrame = C.CreateFrame or CreateFrame
local GetUnitTotalModifiedMaxHealthPercent = GetUnitTotalModifiedMaxHealthPercent
local CreateUnitHealPredictionCalculator = CreateUnitHealPredictionCalculator
local UnitGetDetailedHealPrediction = UnitGetDetailedHealPrediction
local useTaggedMaxHealth = MSUF.Client.TaggedSecrets
local canReadMaxHealth = useTaggedMaxHealth or type(GetUnitTotalModifiedMaxHealthPercent) == "function"
local maxHealthCalculator
local WHITE = C.WHITE or "Interface\\Buttons\\WHITE8X8"

local TempMaxHealth = {}
local EVENTS = { "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" }
local EMPTY_EVENTS = {}
local TEST_VALUE = 0.20

local function Config(frame, spec)
  spec = spec or (frame and frame.MSUFSpec)
  return spec and spec.tempMaxHealth
end

local function SetTexture(bar, texture)
  texture = texture or WHITE
  if bar._msufTempMaxTexture ~= texture then
    bar:SetStatusBarTexture(texture)
    local bg = bar._msufTempMaxBackground
    local fill = bar:GetStatusBarTexture()
    if bg and fill then
      bg:ClearAllPoints()
      bg:SetAllPoints(fill)
    end
    bar._msufTempMaxTexture = texture
  end
end

local function SetColor(bar, cfg)
  local r = cfg and cfg.r or 0.70
  local g = cfg and cfg.g or 0.10
  local b = cfg and cfg.b or 0.10
  local a = cfg and cfg.a or 1
  if bar._msufTempMaxR ~= r or bar._msufTempMaxG ~= g
    or bar._msufTempMaxB ~= b or bar._msufTempMaxA ~= a then
    bar:SetStatusBarColor(r, g, b, a)
    bar._msufTempMaxR, bar._msufTempMaxG = r, g
    bar._msufTempMaxB, bar._msufTempMaxA = b, a
  end

  local bg = bar._msufTempMaxBackground
  local bgAlpha = cfg and cfg.backgroundAlpha or 0.65
  if bg and bg._msufTempMaxAlpha ~= bgAlpha then
    bg:SetColorTexture(0, 0, 0, bgAlpha)
    bg._msufTempMaxAlpha = bgAlpha
  end
end

local function Layout(frame, bar, spec)
  local hpBar = frame and (frame.hpBar or frame.Health)
  if not (bar and hpBar) then return end
  if bar._msufTempMaxAnchor ~= hpBar then
    bar:ClearAllPoints()
    bar:SetAllPoints(hpBar)
    bar._msufTempMaxAnchor = hpBar
  end

  local hpReverse = spec and spec.health and spec.health.reverse == true
  local reverse = not hpReverse
  -- Same fill axis as the health bar (Health.Apply); reverse then picks the
  -- far end within that axis, so a vertical bar loses its top band.
  local orientation = spec and spec.health and spec.health.vertical == true and "VERTICAL" or "HORIZONTAL"
  if bar.SetOrientation and bar._msufTempMaxOrientation ~= orientation then
    bar:SetOrientation(orientation)
    bar._msufTempMaxOrientation = orientation
    bar._msufTempMaxReverse = nil
  end
  if bar.SetReverseFill and bar._msufTempMaxReverse ~= reverse then
    bar:SetReverseFill(reverse)
    bar._msufTempMaxReverse = reverse
  end

  -- Match the health bar level. Prediction bars start at health + 1, keeping
  -- this loss overlay above health and deterministically below predictions.
  if bar.SetFrameLevel and hpBar.GetFrameLevel then
    local level = hpBar:GetFrameLevel()
    if bar._msufTempMaxLevel ~= level then
      bar:SetFrameLevel(level)
      bar._msufTempMaxLevel = level
    end
  end
end

local issecretvalue = issecretvalue
local tonumber = tonumber

local function SetBarValue(bar, value)
  if issecretvalue and issecretvalue(value) == true then
    bar:Show()
    bar:SetValue(value)
    return
  end
  local v = tonumber(value) or 0
  bar:SetValue(v)
  if v <= 0 then bar:Hide() else bar:Show() end
end

function TempMaxHealth.IsEnabled(frame, spec)
  local cfg = Config(frame, spec)
  if not (cfg and cfg.enabled == true) then return false end
  if cfg.test == true then return true end
  if not canReadMaxHealth then return false end
  local a = cfg.a ~= nil and cfg.a or 1
  local bgA = cfg.backgroundAlpha ~= nil and cfg.backgroundAlpha or 0.65
  if (type(a) == "number" and a <= 0) and (type(bgA) == "number" and bgA <= 0) then return false end
  return true
end

--- A preview scene frame (UF.ApplySceneSpec) shows its sample whether or not the client has the API the live bar reads:
--- the setting is on, so the preview shows what it would look like.
function TempMaxHealth.SceneIsEnabled(frame, spec)
  local cfg = Config(frame, spec)
  return cfg ~= nil and cfg.enabled == true
end

function TempMaxHealth.Create(frame, spec)
  if not (frame and CreateFrame) or frame.tempMaxHealthBar then return end
  local hpBar = frame.hpBar or frame.Health
  if not hpBar then return end

  local bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, frame._msufHealthVisualRoot or frame))
  bar:SetMinMaxValues(0, 1)
  bar:SetValue(0)
  bar:SetStatusBarTexture(WHITE)
  if bar.EnableMouse then bar:EnableMouse(false) end

  local bg = PixelLayoutRegion(bar:CreateTexture(nil, "BACKGROUND"))
  bg:SetColorTexture(0, 0, 0, 0.65)
  bg:SetAllPoints(bar:GetStatusBarTexture())
  bar._msufTempMaxBackground = bg

  frame.tempMaxHealthBar = bar
  frame.reducedMaxHealthBar = bar
  frame.tempMaxHealthBackground = bg
  Layout(frame, bar, spec)
  bar:Hide()
end

function TempMaxHealth.Apply(frame, spec)
  local bar = frame and frame.tempMaxHealthBar
  if not bar then
    TempMaxHealth.Create(frame, spec)
    bar = frame and frame.tempMaxHealthBar
  end
  if not bar then return end

  local cfg = Config(frame, spec)
  local created = bar._msufTempMaxTexture == nil
  if spec and spec.scope == "group" and frame._msufGFRangeTempMaxBar ~= bar then
    UF.elements.GroupRangeFade.AttachTempMaxHealth(frame, bar, created)
  end
  Layout(frame, bar, spec)
  SetTexture(bar, cfg and cfg.texture)
  SetColor(bar, cfg)
  if cfg and cfg.test == true then bar:Show() end
  -- A finished frame's shape and its fitted texture were laid out without these regions. Only the login's own batch lays
  -- them out after it.
  if created and (UF.spawned or not UF.Surface.batch) then UF.Surface.OnVisualChanged(frame, "tempMaxHealth") end
end

function TempMaxHealth.GetEvents(frame, spec)
  local cfg = Config(frame, spec)
  return cfg and cfg.test == true and EMPTY_EVENTS or EVENTS
end

function TempMaxHealth.Update(frame, event, unit, eventPercent)
  local bar = frame and frame.tempMaxHealthBar
  if not bar then return end
  local cfg = Config(frame)
  if cfg and cfg.test == true then
    bar:Show()
    bar:SetValue(TEST_VALUE)
    return
  end

  if useTaggedMaxHealth then
    -- The event payload has no Quantity tag. Read the corresponding tagged value from the calculator.
    if not UF.IsUnitToken(unit) then unit = frame.MSUFUnitKey end
    if canReadMaxHealth and UF.IsUnitToken(unit) then
      maxHealthCalculator = maxHealthCalculator or CreateUnitHealPredictionCalculator()
      UnitGetDetailedHealPrediction(unit, nil, maxHealthCalculator)
      SetBarValue(bar, maxHealthCalculator:GetTotalModifiedMaxHealthPercent())
    else
      SetBarValue(bar, 0)
    end
    return
  end

  -- Older status bars accept the event's protected value directly.
  if event == "UNIT_MAX_HEALTH_MODIFIERS_CHANGED" then
    SetBarValue(bar, eventPercent)
    return
  end

  -- Cold seed path only: initial apply, OnShow, and unit identity changes.
  if GetUnitTotalModifiedMaxHealthPercent and unit then
    SetBarValue(bar, GetUnitTotalModifiedMaxHealthPercent(unit))
  else
    SetBarValue(bar, 0)
  end
end

--- A preview scene frame (UF.ApplySceneSpec) paints a sample reduced-max-health fraction; the live update asks the
--- client for the unit's own.
function TempMaxHealth.ApplySample(frame, fraction)
  local bar = frame and frame.tempMaxHealthBar
  if not bar then return end
  if type(fraction) == "number" and fraction > 0 then
    SetBarValue(bar, fraction)
  else
    SetBarValue(bar, 0)
  end
end

function TempMaxHealth.Disable(frame)
  local bar = frame and frame.tempMaxHealthBar
  if not bar then return end
  frame._msufGFRangeTempMaxBar = nil
  bar:SetValue(0)
  bar:Hide()
end

TempMaxHealth.UpdateOnApply = true

TempMaxHealth.Routes = { events = true, identity = true }
UF.RegisterElement("TempMaxHealth", TempMaxHealth)
