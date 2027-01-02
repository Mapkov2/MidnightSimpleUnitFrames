--- UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua
--- On-demand combat-state animation for edit-mode and menu preview frames.

local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
local Preview = MSUF.Require("MSUF", "UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua").UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table",
  "MSUF: missing required dependency 'UF.Preview' required by UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
local validateKind = type(Preview.Validate)
assert(validateKind == "function",
  "MSUF: missing required dependency 'UF.Preview.Validate' required by UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
Preview.Validate("UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
local SetAll = Preview.SetAll
local SetBoss = Preview.SetBoss
local SetBossPage = Preview.SetBossPage
local SetUnitPage = Preview.SetUnitPage
local previewState = Preview.State

local ExportPublic = MSUF.ExportPublic
local PublicGlobals = MSUF.PublicGlobals

local PA = MSUF.PreviewAnimation or {}
MSUF.PreviewAnimation = PA

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local UnitAffectingCombat = UnitAffectingCombat
local floor, min, max = math.floor, math.min, math.max
local format = string.format
local type, tonumber, tostring = type, tonumber, tostring
-- Kernel/MSUF_Util.lua formats every cast time and loads ahead of this file.
local GetCastbarTimeFormat = MSUF.Require("MSUF_GetCastbarTimeFormat", "UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
local FormatCastbarTimeText = MSUF.Require("MSUF_FormatCastbarTimeText", "UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
--- Edit Mode, group, castbar and castbar preview owners: a preview animates
--- only after the core has loaded, so each one resolves at use.
local function Dep(name)
  return MSUF.Require(name, "UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")
end

local UPDATE_INTERVAL = 1 / 20
local NO_TARGET_GRACE = 0.35
local PREVIEW_UNITS = { "target", "focus", "targettarget", "focustarget", "pet", "pettarget" }
local BOSS_UNITS = { "boss1", "boss2", "boss3", "boss4", "boss5" }
local ARENA_UNITS = { "arena1", "arena2", "arena3" }
for i = 4, tonumber(MSUF.Client.MaxArenaOpponents) or 3 do
  ARENA_UNITS[#ARENA_UNITS + 1] = "arena" .. i
end
local Translate = MSUF.Translate
local PREVIEW_NAME_LABELS = {
  player = Translate("Player Name Position"),
  target = Translate("Target Name Position"),
  focus = Translate("Focus Name Position"),
  targettarget = Translate("Target of Target Name Position"),
  focustarget = Translate("Focus Target Name Position"),
  pet = Translate("Pet Name Position"),
  pettarget = Translate("Pet Target Name Position"),
}

local CoreFrame = MSUF.UF.GetFrame
-- Castbar previews register in the castbar frame registry (Castbars/MSUF_CastbarPreviews.lua
-- and MSUF_CastbarPoolPreviews.lua) under the same frames their global names alias.
local CastbarFrames = MSUF.Castbars.Frames
local CASTBAR_PREVIEWS = {
  { kind = "playerPreview", unit = "player", label = Translate("Test Cast") },
  { kind = "targetPreview", unit = "target", label = Translate("Test Cast") },
  { kind = "focusPreview", unit = "focus", label = Translate("Test Cast") },
}
-- Shell/EditMode/MSUF_EditMode.xml loads before this file and owns the controller table.
local EditModeController = MSUF.Optional("MSUF_EM2")
-- Castbars/MSUF_CastbarUtils.lua loads after this file; the ticker keeps the first hit.
local castbarApplyTexts

local driver, resumeEditMotion
local noTargetElapsed = 0
local editModeStopListenerRegistered
local RegisterEditModeStopListener
local percentValue = 0
local frameStateScratch = {}
local unitFrameRestoreFrames = setmetatable({}, { __mode = "k" })

PA.refreshOwners = PA.refreshOwners or setmetatable({}, { __mode = "k" })
PA.elapsed = tonumber(PA.elapsed) or 0
PA.enabled = PA.enabled == true

local function PercentValue()
  return percentValue
end

local function InCombat()
  return (InCombatLockdown and InCombatLockdown())
    or (UnitAffectingCombat and UnitAffectingCombat("player"))
    or PublicGlobals.MSUF_InCombat == true
end

local function IsVisible(frame)
  return frame
    and frame.IsShown and frame:IsShown()
    and (not frame.IsVisible or frame:IsVisible())
end

local function Clamp01(v, fallback)
  v = tonumber(v)
  if v == nil then v = fallback or 0 end
  if v < 0 then return 0 end
  if v > 1 then return 1 end
  return v
end

local function Triangle(elapsed, speed, offset)
  local p = ((tonumber(elapsed) or 0) * speed + (offset or 0)) % 1
  if p < 0.5 then
    return p * 2
  end
  return (1 - p) * 2
end

local function Saw(elapsed, speed, offset)
  return (((tonumber(elapsed) or 0) * speed + (offset or 0)) % 1)
end

local AURA_DURATIONS = {
  buff = { 120, 76, 45, 28, 180, 14, 95, 36 },
  debuff = { 32, 18, 11, 7, 44, 24, 15, 9 },
}
local AURA_KIND_OFFSETS = { buff = 0.11, debuff = 0.37 }

local function AuraKind(kind)
  kind = tostring(kind or ""):lower()
  if kind == "buffs" then return "buff" end
  if kind == "debuffs" then return "debuff" end
  return AURA_DURATIONS[kind] and kind or "buff"
end

local function FormatAuraTime(remaining, duration, decimalThreshold)
  remaining = tonumber(remaining) or 0
  duration = tonumber(duration) or 0
  if decimalThreshold == true then
    decimalThreshold = 60
  elseif decimalThreshold == false or decimalThreshold == nil then
    decimalThreshold = 3
  else
    decimalThreshold = max(0, tonumber(decimalThreshold) or 3)
  end
  if duration <= 0 then return "" end
  if remaining >= 3600 then
    return tostring(max(1, floor((remaining + 1800) / 3600))) .. "h"
  elseif remaining >= 60 then
    return tostring(max(1, floor((remaining + 30) / 60))) .. "m"
  elseif decimalThreshold > 0 and remaining < decimalThreshold then
    return format("%.1f", max(0.1, remaining))
  end
  local a3 = MSUF.MSUF_Auras3
  if a3 and a3.RoundUpDurationText then
    return tostring(max(1, a3.RoundUpDurationText() and math.ceil(remaining) or floor(remaining)))
  end
  return tostring(max(1, floor(remaining + 0.5)))
end

function PA.IsEnabled()
  return PA.enabled == true
end

function PA.Elapsed()
  return tonumber(PA.elapsed) or 0
end

function PA.BuildFrameState(frame, index, kind, scratch, elapsed, chunkedHealth, chunkedPower)
  scratch = scratch or frameStateScratch
  local i = tonumber(index) or tonumber(frame and frame._msufGFPreviewIndex) or 1
  elapsed = tonumber(elapsed) or 0
  local offset = (i * 0.073) + ((tostring(kind or frame and frame.MSUFUnitKey or ""):byte(1) or 0) * 0.001)
  local hpWave = Triangle(elapsed, 0.145, offset)
  local powerWave = Triangle(elapsed, 0.21, offset + 0.31)
  local castRate = MSUF.Castbars.Config.fadeEnabled and (0.34 * 2.8 / 3.12) or 0.34
  local castPct = Saw(elapsed, castRate, offset + 0.18)
  local pulse = Triangle(elapsed, 1.15, offset + 0.09)

  scratch.elapsed = elapsed
  scratch.hpPct = Clamp01(0.23 + hpWave * 0.69, 0.70)
  -- Hold each menu damage step long enough for the runtime loss trail to finish.
  if chunkedHealth then
    local step = floor(elapsed * 1.25 + offset * 8) % 8
    scratch.hpPct = 0.9 - min(step, 8 - step) * 0.15
  end
  scratch.powerPct = Clamp01(0.16 + powerWave * 0.78, 0.74)
  if chunkedPower then
    local step = floor(elapsed * 1.25 + (offset + 0.31) * 8) % 8
    scratch.powerPct = 0.9 - min(step, 8 - step) * 0.15
  end
  scratch.healPct = Clamp01(0.04 + Triangle(elapsed, 0.32, offset + 0.44) * 0.12, 0.08)
  scratch.absorbPct = Clamp01(0.05 + Triangle(elapsed, 0.27, offset + 0.67) * 0.11, 0.10)
  scratch.castPct = Clamp01(castPct, 0.50)
  scratch.castDuration = 2.8
  scratch.castRemaining = max(0, scratch.castDuration * (1 - scratch.castPct))
  scratch.pulse = pulse
  scratch.phase = Saw(elapsed, 0.18, offset)
  return scratch
end

function PA.FrameState(frame, index, kind, scratch)
  if PA.enabled ~= true then return nil end
  -- Health change styles and chunked power show each change whole: stepped
  -- values, as the menu previews use, instead of a change every tick.
  local spec = frame and frame.MSUFSpec
  local health, power = spec and spec.health, spec and spec.power
  return PA.BuildFrameState(frame, index, kind, scratch, PA.Elapsed(),
    health and health.stepped == true, power and power.chunked == true)
end

function PA.BuildAuraState(kind, index, scratch, options, elapsed)
  kind = AuraKind(kind)
  scratch = scratch or {}
  options = options or {}

  local i = tonumber(index) or 1
  local durations = AURA_DURATIONS[kind] or AURA_DURATIONS.buff
  local duration = tonumber(options.duration) or durations[((i - 1) % #durations) + 1] or 30
  if duration <= 0 then duration = 30 end
  elapsed = tonumber(elapsed) or 0
  local oneShot = options.oneShot == true
  local offsetFrac = oneShot and 0 or (((i * 0.173) + (AURA_KIND_OFFSETS[kind] or 0)) % 1)
  local auraElapsed = oneShot and min(duration, max(0, elapsed))
    or ((elapsed + duration * offsetFrac) % duration)
  local complete = oneShot and auraElapsed >= duration
  local remaining = complete and 0 or max(0.1, duration - auraElapsed)
  local remainingFrac = Clamp01(remaining / duration, 1)
  local elapsedFrac = Clamp01(auraElapsed / duration, 0)
  local pandemicThreshold = Clamp01(options.pandemicThreshold, 0.30)
  local stacks = ""
  if kind == "buff" then
    if i % 3 == 1 then stacks = tostring(2 + floor(Triangle(elapsed, 0.42, i * 0.07) * 2.99)) end
  elseif kind == "debuff" then
    if i % 2 == 1 then stacks = tostring(1 + floor(Triangle(elapsed, 0.55, i * 0.09) * 3.99)) end
  end

  scratch.kind = kind
  scratch.elapsed = auraElapsed
  scratch.totalElapsed = elapsed
  scratch.duration = duration
  scratch.remaining = remaining
  scratch.remainingFrac = remainingFrac
  scratch.elapsedFrac = elapsedFrac
  scratch.progress = elapsedFrac
  scratch.swipeFrac = remainingFrac
  scratch.complete = complete
  scratch.pandemicActive = not complete and remainingFrac <= pandemicThreshold + 0.000001
  scratch.text = complete and "" or FormatAuraTime(remaining, duration,
    options.decimalThreshold ~= nil and options.decimalThreshold or options.decimalSeconds)
  scratch.stacks = stacks
  return scratch
end

function PA.AuraState(kind, index, scratch, options)
  if PA.enabled ~= true then return nil end
  return PA.BuildAuraState(kind, index, scratch, options, PA.Elapsed())
end

local function NotifyRefreshOwners()
  for owner, fn in pairs(PA.refreshOwners) do
    if type(fn) == "function" then
      fn(owner, PA.enabled == true)
    end
  end
end

function PA.RegisterRefreshOwner(owner, fn)
  if owner and type(fn) == "function" then
    PA.refreshOwners[owner] = fn
    fn(owner, PA.enabled == true)
  end
end

local function GroupPreviewActive()
  local gf = MSUF and MSUF.GF
  local active = gf and gf._previewActive
  return active and (active.party or active.raid or active.mythicraid) and true or false
end

local function EditModePreviewActive()
  if previewState.editMode == true then return true end
  local em2 = EditModeController
  return em2 and em2.State and type(em2.State.IsActive) == "function" and em2.State.IsActive() == true
end

local function BossPreviewActive()
  return previewState.boss == true or previewState.bossPage == true
end

local function ArenaPreviewActive()
  return previewState.arena == true or previewState.arenaPage == true
end

local function EditModeAnimationTargetActive()
  if not EditModePreviewActive() then return false end
  return PA.source == "edit_mode"
    or previewState.unitPage == true
    or previewState.all == true
end

local function HasPageTarget()
  if GroupPreviewActive() then return true end
  if BossPreviewActive() then return true end
  if ArenaPreviewActive() then return true end
  return EditModeAnimationTargetActive()
end

local function PrepareEditModePreviewForAnimation()
  if not EditModePreviewActive() then return end
  if RegisterEditModeStopListener then RegisterEditModeStopListener() end
  SetUnitPage(true)

  Dep("MSUF_SyncAllUnitPreviewsAsync")()

  if Dep("MSUF_GF_EM2_IsPreviewShown")() == true then
    Dep("MSUF_GF_EM2_ShowPreview")()
  end

  Dep("MSUF_EM2_ReforcePreviewFrames")()
end

local function SetBar(bar, value, maxValue, animate)
  if not bar then return false end
  maxValue = tonumber(maxValue) or 1
  if maxValue <= 0 then maxValue = 1 end
  value = max(0, min(maxValue, tonumber(value) or 0))
  if bar.SetMinMaxValues then bar:SetMinMaxValues(0, maxValue) end
  if bar.SetValue then bar:SetValue(value, animate == true and bar._msufSmoothInterp or nil) end
  if bar.Show then bar:Show() end
  return true
end

local function SetRegionShown(region, shown, alpha)
  if not region then return end
  if region.SetAlpha and alpha then region:SetAlpha(alpha) end
  if region.SetShown then
    region:SetShown(shown == true)
  elseif shown and region.Show then
    region:Show()
  elseif region.Hide then
    region:Hide()
  end
end

-- The status element keeps deciding while Motion paints: its last answer counts, not the icon Motion found at its start.
local function RestoreStatusIcon(icon)
  if icon then SetRegionShown(icon, icon._msufShown, icon._msufStatusAlpha) end
end

-- Unit preview samples change values and visibility. The live bars own their opacity.
-- Only a plain range and value are saved: a bar that took a secret answers its
-- getters with secrets that 12.2 refuses in SetMinMaxValues/SetValue while
-- tainted, and the restore leaves such a bar to its next real write.
local function StoreStatusBarState(bar)
  if not bar then return nil end
  local state = { bar = bar }
  local common = MSUF.UFBarTextCommon
  if bar.GetMinMaxValues then state.minValue, state.maxValue = common.PlainBarRange(bar) end
  if bar.GetValue then state.value = common.PlainBarValue(bar) end
  if bar.IsShown then state.shown = bar:IsShown() end
  return state
end

local function RuntimeStatusBarValues(frame, bar, role)
  if not bar then return nil, nil end
  local unit = frame and frame.MSUFUnitKey
  local value, maxValue
  if role == "health" and unit then
    if bar._msufHealthPercentUnit == unit then return bar._msufHealthPercentValue, 100 end
    if bar._msufHealthValueUnit == unit then value = bar._msufHealthValue end
    if bar._msufHealthMaxReady == true and bar._msufHealthMaxUnit == unit then maxValue = bar._msufHealthMax end
  elseif role == "power" and unit then
    if bar._msufPowerPercentValue ~= nil then return bar._msufPowerPercentValue, 100 end
    if bar._msufPowerValueUnit == unit then value = bar._msufPowerValue end
    if bar._msufPowerMaxReady == true and bar._msufPowerMaxUnit == unit then maxValue = bar._msufPowerMax end
  end
  -- Of all these caches only the two maximums can hold a secret. The live writer that follows sets such a range itself.
  if MSUF.Secrets.IsSecret(maxValue) then maxValue = nil end
  if value == nil then
    if bar._msufDirectValuePlain == true then
      value = bar._msufDirectValue
    elseif bar._msufValuePlain == true then
      value = bar._msufValue
    end
  end
  if maxValue == nil then
    if bar._msufDirectMaxValuePlain == true then
      maxValue = bar._msufDirectMaxValue
    elseif bar._msufMaxValuePlain == true then
      maxValue = bar._msufMaxValue
    end
  end
  return value, maxValue
end

local function RestoreStatusBarState(state, frame, role)
  local bar = state and state.bar
  if not bar then return end
  local value, maxValue = RuntimeStatusBarValues(frame, bar, role)
  value = value ~= nil and value or state.value
  maxValue = maxValue ~= nil and maxValue or state.maxValue
  if bar.SetMinMaxValues and state.minValue ~= nil and maxValue ~= nil then
    bar:SetMinMaxValues(state.minValue, maxValue)
  end
  if bar.SetValue and value ~= nil then bar:SetValue(value) end
  local shown = state.shown
  -- The power element keeps deciding while Motion paints; its last answer counts, not the state Motion found at its start.
  if role == "power" and bar._msufShown ~= nil then shown = bar._msufShown end
  if shown ~= nil then SetRegionShown(bar, shown == true) end
end

-- Unit samples leave text opacity to the live fade owner.
-- In 12.2 GetAlpha can return a secret without the Color capability SetAlpha requires.
local function StoreFontStringState(fontString)
  if not (fontString and fontString.SetText) then return nil end
  local state = { region = fontString }
  if fontString.GetText then state.text = fontString:GetText() end
  if fontString.IsShown then state.shown = fontString:IsShown() end
  return state
end

local function RestoreFontStringState(state)
  local fontString = state and state.region
  if not (fontString and fontString.SetText) then return end
  fontString._aText, fontString._aTextPlain, fontString._aFmtP = nil, nil, nil
  fontString:SetText(MSUF.Secrets.ValueOrDefault(state.text, ""))
  -- As with the power bar: a text switched off meanwhile stays hidden.
  local shown = fontString._msufShown
  if shown == nil then shown = state.shown end
  if shown ~= nil then SetRegionShown(fontString, shown == true) end
end

local function StoreTextSlotStates(slots, count)
  if type(slots) ~= "table" then return nil end
  local states
  count = tonumber(count) or #slots
  for i = 1, count do
    local state = StoreFontStringState(slots[i])
    if state then
      states = states or {}
      states[#states + 1] = state
    end
  end
  return states
end

local function RestoreTextSlotStates(states)
  if type(states) ~= "table" then return end
  for i = 1, #states do RestoreFontStringState(states[i]) end
end

local UNIT_TEXT_RUNTIME_FIELDS = {
  "healthMissing",
}

local function StoreTextRuntimeState(frame, restore)
  local rt = frame and frame._msufTextRuntime
  if not rt then return end
  local values = {}
  for i = 1, #UNIT_TEXT_RUNTIME_FIELDS do
    local key = UNIT_TEXT_RUNTIME_FIELDS[i]
    values[key] = rt[key]
  end
  restore.textRuntime = { runtime = rt, values = values }
  restore.healthTextSlots = StoreTextSlotStates(rt.healthSlots, rt.healthSlotCount)
  restore.powerTextSlots = StoreTextSlotStates(rt.powerSlots, rt.powerSlotCount)
end

local function RestoreTextRuntimeState(restore)
  local textRuntime = restore and restore.textRuntime
  local rt = textRuntime and textRuntime.runtime
  if rt then
    local values = textRuntime.values or {}
    for i = 1, #UNIT_TEXT_RUNTIME_FIELDS do
      local key = UNIT_TEXT_RUNTIME_FIELDS[i]
      rt[key] = values[key]
    end
  end
  RestoreTextSlotStates(restore and restore.healthTextSlots)
  RestoreTextSlotStates(restore and restore.powerTextSlots)
end

local function ClearEditModePreviewFlags()
  SetUnitPage(false)
  SetAll(false)
  SetBoss(false)
  SetBossPage(nil)
end

local function RuntimeStopReason(frame)
  return frame and frame._msufGFKind and "MSUF_GF_UNIT_IDENTITY" or "MSUF_UNIT_IDENTITY_FAST"
end

local function RefreshUnitFrameRuntimeAfterPreview(frame)
  if not frame then return end
  -- Samples paint over the native values directly, even with animation off.
  -- Force the value writers to replay on exit without laying out a button.
  local healthBar, powerBar = frame.hpBar, frame.targetPowerBar
  if healthBar then healthBar._msufMinMax, healthBar._msufHealthPercentUnit, healthBar._msufHealthValueUnit = nil, nil, nil end
  if powerBar then powerBar._msufMinMax, powerBar._msufPowerPercentValue, powerBar._msufPowerValueUnit = nil, nil, nil end
  -- The text writers skip a value they wrote before the sample, so a unit at 0% would keep the sample's percent.
  local rt = frame._msufTextRuntime
  if rt then rt._msufGFHotHealthHP, rt._msufGFHotPower = nil, nil end
  local unit = frame.MSUFUnitKey
  local reason = RuntimeStopReason(frame)

  frame._msufPreviewNameText = nil

  local hp, hpMax, calc
  local updateHealth = frame._msufUpdateHealth
  if type(updateHealth) == "function" then
    hp, hpMax, calc = updateHealth(frame, reason, unit)
  end
  local updateHealthText = frame._msufUpdateHealthText
  if type(updateHealthText) == "function" then
    -- A percentage dispatch carries no absolute HP. The text owner reads it.
    if calc == true then hp, hpMax = nil, nil end
    updateHealthText(frame, reason, unit, hp, hpMax)
  end

  local power, powerMax, powerType, powerToken, powerMetaChanged
  local updatePower = frame._msufUpdatePower
  if type(updatePower) == "function" then
    power, powerMax, powerType, powerToken, powerMetaChanged = updatePower(frame, reason, unit)
  end
  local updatePowerText = frame._msufUpdatePowerText
  if type(updatePowerText) == "function" then
    updatePowerText(frame, reason, unit, power, powerMax, powerType, powerToken, powerMetaChanged)
  end

  local updateName = frame._msufUpdateNameText
  if type(updateName) == "function" then
    updateName(frame, reason, unit)
  end

  local updatePrediction = frame._msufUpdatePrediction
  if type(updatePrediction) == "function" then
    updatePrediction(frame, reason, unit, hp, hpMax, calc)
  end
end

-- The status element owns the art, and its caches do not see a write made here: an icon switched off meanwhile is hidden here too.
local function ApplyStatus(frame, state)
  local pulse = 0.55 + (tonumber(state and state.pulse) or 0) * 0.45
  local status = frame and frame.MSUFSpec and frame.MSUFSpec.status
  local combatEnabled = status and status.combat and status.combat.enabled == true
  local resurrectionEnabled = status and status.incomingRes and status.incomingRes.enabled == true
  local readyEnabled = status and status.readyCheck and status.readyCheck.enabled == true
  local combat = frame and frame.combatStateIndicatorIcon
  if combat then
    SetRegionShown(combat, combatEnabled, pulse)
  end

  local incoming = frame and (frame.incomingResIndicatorIcon or frame.resurrectIcon)
  if incoming then
    SetRegionShown(incoming, resurrectionEnabled and (state and state.phase or 0) > 0.70, 0.88)
  end

  local ready = frame and frame.readyCheckIcon
  if ready then
    SetRegionShown(ready, readyEnabled and (state and state.phase or 0) > 0.46 and (state and state.phase or 0) < 0.62, 0.88)
  end
end

local function ApplyPrediction(frame, hpMax, state)
  local spec = frame and frame.MSUFSpec
  local prediction = spec and spec.prediction
  if not (prediction and prediction.enabled == true) then return end
  local predElem = MSUF and MSUF.UF and MSUF.UF.Elements and MSUF.UF.Elements.Prediction
  local syncShown = predElem and predElem.SyncPreviewBarShown
  if prediction.heal == true and frame.incomingHealBar then
    SetBar(frame.incomingHealBar, hpMax * (state.healPct or 0.08), hpMax)
    if syncShown then syncShown(frame.incomingHealBar, true) end
  end
  if prediction.absorb == true and frame.absorbBar then
    SetBar(frame.absorbBar, hpMax * (state.absorbPct or 0.10), hpMax)
    if syncShown then syncShown(frame.absorbBar, true) end
  end
  if prediction.healAbsorb == true and frame.healAbsorbBar then
    SetBar(frame.healAbsorbBar, hpMax * 0.07, hpMax)
    if syncShown then syncShown(frame.healAbsorbBar, true) end
  end
end

local function ApplyText(frame, hp, hpMax, power, powerMax, hpPct, powerPct)
  local text = MSUF and MSUF.UFText
  local rt = frame and frame._msufTextRuntime
  if not (text and rt and text.UpdateTextSlots) then return end

  rt.healthMissing = max(0, (hpMax or 0) - (hp or 0))
  percentValue = floor((hpPct or 0) * 100 + 0.5)
  text.UpdateTextSlots(rt.healthSlots, rt.healthSlotCount, hp, hpMax, frame.MSUFUnitKey, PercentValue, rt.healthNeedsPercent, rt)

  percentValue = floor((powerPct or 0) * 100 + 0.5)
  text.UpdateTextSlots(rt.powerSlots, rt.powerSlotCount, power, powerMax, frame.MSUFUnitKey, PercentValue, rt.powerNeedsPercent, rt)
end

local function ApplyPreviewName(frame, kind)
  local restore = frame._msufPreviewAnimUnitRestore
  if restore and restore.editLabel then
    -- Do not pin a preview override on the name writer of a live frame.
    if frame.nameText and frame._msufTextRuntime and frame._msufTextRuntime.showName then
      frame.nameText:SetText(restore.editLabel)
      frame.nameText:Show()
    end
    return true
  end
  local text = MSUF and MSUF.UFText
  local label = PREVIEW_NAME_LABELS[kind or frame and frame.MSUFUnitKey]
  if not (frame and label and text and type(text.UpdateName) == "function") then
    if frame then frame._msufPreviewNameText = nil end
    return false
  end
  frame._msufPreviewNameText = label
  text.UpdateName(frame, "MSUF_PREVIEW_NAME", frame.MSUFUnitKey)
  return true
end

local function StoreUnitFrameRestore(frame)
  if not frame then return nil end
  local restore = frame._msufPreviewAnimUnitRestore
  if restore then return restore end

  restore = {
    source = PA.source,
    unit = frame.MSUFUnitKey,
    healthBar = StoreStatusBarState(frame.hpBar or frame.Health or frame.health),
    healthBackgroundValue = frame.healthBackgroundBar and frame.healthBackgroundBar._msufHealthMissingValue,
    powerBar = StoreStatusBarState(frame.targetPowerBar or frame.powerBar or frame.Power or frame.power),
    incomingHealBar = StoreStatusBarState(frame.incomingHealBar),
    absorbBar = StoreStatusBarState(frame.absorbBar),
    healAbsorbBar = StoreStatusBarState(frame.healAbsorbBar),
    nameText = StoreFontStringState(frame.nameText),
    nameTextUnit = frame._msufNameTextUnit,
    nameStatusUnit = frame._msufNameStatusUnit,
    nameStatusHidden = frame._msufNameStatusHidden,
    previewNameText = frame._msufPreviewNameText,
  }
  StoreTextRuntimeState(frame, restore)
  frame._msufPreviewAnimUnitRestore = restore
  local power = MSUF.UF.Elements.Power
  if power and power.SyncPreviewResource then power.SyncPreviewResource(frame, true) end
  unitFrameRestoreFrames[frame] = true
  return restore
end

local function RestoreUnitFrame(frame, refreshRuntime)
  local restore = frame and frame._msufPreviewAnimUnitRestore
  if not restore then return false end

  RestoreStatusBarState(restore.healthBar, frame, "health")
  local background = frame.healthBackgroundBar
  local refreshBackground
  if background and frame._msufHealthBackgroundNeedsValue == true then
    local unit = frame.MSUFUnitKey
    local value
    if unit ~= nil and background._msufHealthMissingUnit == unit then
      value = background._msufHealthMissingValue
    elseif restore.unit == unit and background._msufHealthMissingValue ~= nil then
      value = restore.healthBackgroundValue
    end
    if value ~= nil then
      background:SetValue(value)
    else
      refreshBackground = true
    end
    background._msufHealthMissingValue, background._msufHealthMissingUnit = nil, nil
  end
  RestoreStatusBarState(restore.powerBar, frame, "power")
  RestoreStatusBarState(restore.incomingHealBar, frame)
  RestoreStatusBarState(restore.absorbBar, frame)
  RestoreStatusBarState(restore.healAbsorbBar, frame)
  local prediction = MSUF.UF.Elements.Prediction
  if prediction then prediction.InvalidatePreviewBarValues(frame) end
  frame._msufPreviewNameText = restore.previewNameText
  -- A name switched off meanwhile stays cleared: aura name overlays copy it.
  if MSUF.UF.FrameIsElementEnabled(frame, "NameText") then
    frame._msufNameTextUnit = restore.nameTextUnit
    frame._msufNameStatusUnit = restore.nameStatusUnit
    frame._msufNameStatusHidden = restore.nameStatusHidden
    RestoreFontStringState(restore.nameText)
  end
  RestoreTextRuntimeState(restore)
  RestoreStatusIcon(frame.combatStateIndicatorIcon)
  RestoreStatusIcon(frame.incomingResIndicatorIcon or frame.resurrectIcon)
  RestoreStatusIcon(frame.readyCheckIcon)

  frame._msufPreviewNameText = nil
  local power = MSUF.UF.Elements.Power
  if power and power.SyncPreviewResource then power.SyncPreviewResource(frame, false) end
  if refreshRuntime == true then
    RefreshUnitFrameRuntimeAfterPreview(frame)
  elseif refreshBackground and frame._msufUpdateHealth then
    frame._msufUpdateHealth(frame, RuntimeStopReason(frame), frame.MSUFUnitKey)
  end
  frame._msufPreviewAnimState = nil
  frame._msufPreviewAnimUnitRestore = nil
  unitFrameRestoreFrames[frame] = nil
  return true
end

function PA.ReleaseOpponentSample(frame)
  RestoreUnitFrame(frame, false)
  local name = frame.nameText
  if name then name._aText, name._aTextPlain, name._aFmtP = nil, nil, nil end
  if not MSUF.Secrets.UnitExistsPlain(frame.MSUFUnitKey) then
    if name then name:SetText("") end
  end
  RefreshUnitFrameRuntimeAfterPreview(frame)
end

-- The snapshots hold the sample's texts, so the live writers follow: a unit that is already there keeps its own.
local function RestoreUnitAnimationFrames()
  local any = false
  for frame in pairs(unitFrameRestoreFrames) do
    any = RestoreUnitFrame(frame, true) or any
  end
  return any
end

local function CastbarTimeEnabled(unit)
  local db = MSUF_DB
  local g = db and db.general
  if not g then return true end
  if unit == "player" then return g.showPlayerCastTime ~= false end
  if unit == "target" then return g.showTargetCastTime ~= false end
  if unit == "focus" then return g.showFocusCastTime ~= false end
  if unit == "arena" then return g.showArenaCastTime ~= false end
  return g.showBossCastTime ~= false
end

local function FormatCastbarPreviewTime(frame, kind, remaining, total)
  local fmt = GetCastbarTimeFormat(kind)
  frame._msufCastTimeFormat = fmt
  return FormatCastbarTimeText(fmt, remaining, total)
end

local function StoreCastbarRestore(frame)
  if not frame then return nil end
  local restore = frame._msufPreviewAnimCastRestore
  if restore then return restore end
  restore = {}
  frame._msufPreviewAnimCastRestore = restore
  restore.source = PA.source
  restore.testMode = frame.MSUF_testMode
  restore.testActive = frame._msufTestActive
  restore.testStart = frame.MSUF_testStart
  restore.testDur = frame.MSUF_testDur
  if frame.GetScript then restore.onUpdate = frame:GetScript("OnUpdate") end

  local bar = frame.statusBar
  if bar then
    local common = MSUF.UFBarTextCommon
    if bar.GetMinMaxValues then restore.minValue, restore.maxValue = common.PlainBarRange(bar) end
    if bar.GetValue then restore.value = common.PlainBarValue(bar) end
    restore.hideFillTexture = bar.MSUF_hideFillTexture
    local tex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if tex and tex.GetAlpha then restore.fillAlpha = MSUF.Secrets.SafeNumber(tex:GetAlpha()) end
  end
  if frame.castText and frame.castText.GetText then restore.castText = frame.castText:GetText() end
  if frame.timeText then
    if frame.timeText.GetText then restore.timeText = frame.timeText:GetText() end
    if frame.timeText.GetAlpha then restore.timeAlpha = MSUF.Secrets.SafeNumber(frame.timeText:GetAlpha()) end
    if frame.timeText.IsShown then restore.timeShown = frame.timeText:IsShown() end
  end
  if frame.latencyBar then
    if frame.latencyBar.GetWidth then restore.latencyWidth = frame.latencyBar:GetWidth() end
    if frame.latencyBar.IsShown then restore.latencyShown = frame.latencyBar:IsShown() end
  end
  return restore
end

local function OwnCastbarPreviewFrame(frame, restore)
  if not (frame and restore and restore.source == "edit_mode") then return end
  frame.MSUF_testMode = nil
  frame._msufTestActive = nil
  frame.MSUF_testStart = nil
  frame.MSUF_testDur = nil
  if frame.SetScript then frame:SetScript("OnUpdate", nil) end
end

local function RestoreCastbarText(fontString, text)
  if fontString and fontString.SetText then fontString:SetText(MSUF.Secrets.ValueOrDefault(text, "")) end
end

local function RestoreCastbarFrame(frame)
  local restore = frame and frame._msufPreviewAnimCastRestore
  if not restore then return end

  MSUF.Castbars.Style.Fade.Cancel(frame)
  local bar = frame.statusBar
  if bar then
    if bar.SetMinMaxValues and restore.minValue ~= nil and restore.maxValue ~= nil then
      bar:SetMinMaxValues(restore.minValue, restore.maxValue)
    end
    if bar.SetValue and restore.value ~= nil then bar:SetValue(restore.value) end
    bar.MSUF_hideFillTexture = restore.hideFillTexture
    local tex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
    if tex and tex.SetAlpha and restore.fillAlpha ~= nil then tex:SetAlpha(restore.fillAlpha) end
  end
  RestoreCastbarText(frame.castText, restore.castText)
  if frame.timeText then
    RestoreCastbarText(frame.timeText, restore.timeText)
    if frame.timeText.SetAlpha and restore.timeAlpha ~= nil then frame.timeText:SetAlpha(restore.timeAlpha) end
    if restore.timeShown ~= nil then SetRegionShown(frame.timeText, restore.timeShown == true) end
  end
  if frame.latencyBar then
    if frame.latencyBar.SetWidth and restore.latencyWidth ~= nil then frame.latencyBar:SetWidth(restore.latencyWidth) end
    if restore.latencyShown ~= nil then SetRegionShown(frame.latencyBar, restore.latencyShown == true) end
  end
  if restore.source == "edit_mode" then
    frame.MSUF_testMode = nil
    frame._msufTestActive = nil
    frame.MSUF_testStart = nil
    frame.MSUF_testDur = nil
    if frame.SetScript then frame:SetScript("OnUpdate", nil) end
  else
    frame.MSUF_testMode = restore.testMode
    frame._msufTestActive = restore.testActive
    frame.MSUF_testStart = restore.testStart
    frame.MSUF_testDur = restore.testDur
    if frame.SetScript and restore.onUpdate then frame:SetScript("OnUpdate", restore.onUpdate) end
  end
  Dep("MSUF_ResetCastbarGlowFade")(frame)
  frame._msufPreviewAnimCastState = nil
  frame._msufPreviewAnimCastRestore = nil
  frame._msufPreviewAnimCastLabel = nil
  frame._msufPreviewAnimCastLabelRevision = nil
end

local function ApplyCastbarPreviewLabel(frame, label)
  label = label or Translate("Test Cast")
  local revision = PublicGlobals.MSUF_CastbarStyleRevision or 1
  -- The shared formatter is resolved on the first label and kept for the ticker.
  local applyTexts = castbarApplyTexts
  if not applyTexts then
    applyTexts = Dep("MSUF_CB_ApplyTexts")
    castbarApplyTexts = applyTexts
  end
  if frame._msufPreviewAnimCastLabel == label
    and frame._msufPreviewAnimCastLabelRevision == revision then
    return
  end
  frame._msufPreviewAnimCastLabel = label
  frame._msufPreviewAnimCastLabelRevision = revision
  applyTexts(frame, nil, label, nil)
end

local function ApplyCastbarPreviewFrame(frame, index, kind, label)
  if PA.enabled ~= true or InCombat() or not IsVisible(frame) or not frame.statusBar then return false end
  local ownsEditModeTest = PA.source == "edit_mode"
  if not ownsEditModeTest and (frame.MSUF_testMode == true or frame._msufTestActive == true) then return false end

  local state = PA.FrameState(frame, index, kind, frame._msufPreviewAnimCastState or {})
  frame._msufPreviewAnimCastState = state
  local restore = StoreCastbarRestore(frame)
  OwnCastbarPreviewFrame(frame, restore)

  local duration = tonumber(state.castDuration) or 2.8
  if duration <= 0 then duration = 2.8 end
  local remaining = max(0, min(duration, tonumber(state.castRemaining) or (duration * 0.5)))
  local elapsed = duration - remaining
  elapsed = MSUF.Castbars.Style.Fade.Preview(frame, elapsed / duration, duration) * duration
  remaining = duration - elapsed

  local bar = frame.statusBar
  if bar.SetMinMaxValues then bar:SetMinMaxValues(0, duration) end
  if bar.SetValue then bar:SetValue(elapsed) end
  bar.MSUF_hideFillTexture = nil
  local tex = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
  if tex and tex.SetAlpha then tex:SetAlpha(1) end

  ApplyCastbarPreviewLabel(frame, label)
  if frame.timeText then
    local showTime = CastbarTimeEnabled(kind)
    frame.timeText:Show()
    if frame.timeText.SetAlpha then frame.timeText:SetAlpha(showTime and 1 or 0) end
    if frame.timeText.SetText then
      frame.timeText:SetText(showTime and FormatCastbarPreviewTime(frame, kind, remaining, duration) or "")
    end
  end
  -- Icon and spark visibility, creation and geometry are owned by the cold castbar
  -- style pass. Preview animation only advances the fill and must not override
  -- the user's icon and castbarShowSpark settings on every animation tick.
  if frame.latencyBar then
    Dep("MSUF_PlayerCastbar_UpdateLatencyZone")(frame, false, duration)
  end
  Dep("MSUF_ApplyCastbarGlowFade")(frame, remaining, duration)
  return true
end

function PA.ApplyUnitFrame(frame, index, kind)
  if PA.enabled ~= true or InCombat() or not IsVisible(frame) then return false end
  local state = PA.FrameState(frame, index, kind, frame._msufPreviewAnimState or {})
  frame._msufPreviewAnimState = state
  -- Enter the synthetic range with both parts snapped before easing later samples.
  local animateHealth = frame._msufPreviewAnimUnitRestore ~= nil
  local restore = StoreUnitFrameRestore(frame)

  local hpMax = 1000000
  local hp = floor(hpMax * (state.hpPct or 0.7) + 0.5)
  local powerMax = restore.editLabel and MSUF.UF.UnitScene.SAMPLES[kind].powerMax or 240000
  local power = floor(powerMax * (state.powerPct or 0.75) + 0.5)

  SetBar(frame.hpBar or frame.Health or frame.health, hp, hpMax, animateHealth)
  MSUF.UF.Elements.Health.PaintSampleBackgroundValue(frame, hp / hpMax, animateHealth)
  local powerBar = frame.targetPowerBar or frame.powerBar or frame.Power or frame.power
  local powerSpec = frame.MSUFSpec and frame.MSUFSpec.power
  if powerSpec and powerSpec.enabled ~= true then
    SetRegionShown(powerBar, false)
  else
    SetBar(powerBar, power, powerMax, true)
  end
  ApplyPrediction(frame, hpMax, state)
  ApplyPreviewName(frame, kind)
  ApplyText(frame, hp, hpMax, power, powerMax, state.hpPct, state.powerPct)
  ApplyStatus(frame, state)
  return true
end

local function PreviewFrame(unit)
  return CoreFrame(unit) or _G["MSUF_" .. unit]
end

-- A static Edit Mode preview uses the same slot writers, resource gate and
-- handoff as animation. Only a definitely absent unit gets a stand-in.
local function SyncUnitSamples(key)
  if not previewState.all or not EditModePreviewActive() or InCombat() then return end
  local scene = MSUF.UF.UnitScene
  for i = 1, #PREVIEW_UNITS do
    local unit = PREVIEW_UNITS[i]
    local frame = (not key or key == unit) and CoreFrame(unit)
    if frame then
      local restore = frame._msufPreviewAnimUnitRestore
      if not IsVisible(frame) or frame.MSUFSpec.enabled == false or MSUF.Secrets.UnitExistsPlain(unit) then
        if restore and restore.editLabel then RestoreUnitFrame(frame, true) end
      else
        restore = restore or StoreUnitFrameRestore(frame)
        restore.editLabel = Translate(EditModeController.HUDSelection.LABEL_BY_KEY[unit])
        if PA.enabled and PA.source == "edit_mode" then
          PA.ApplyUnitFrame(frame, i, unit)
        else
          local sample = scene.SAMPLES[unit]
          local maxHP, maxPower = scene.HEALTH_MAX, sample.powerMax
          local hp, power = floor(maxHP * sample.hp + 0.5), floor(maxPower * sample.power + 0.5)
          SetBar(frame.hpBar, hp, maxHP)
          MSUF.UF.Elements.Health.PaintSampleBackgroundValue(frame, sample.hp, false)
          if frame.MSUFSpec.power.enabled then SetBar(frame.targetPowerBar, power, maxPower) end
          ApplyPreviewName(frame, unit)
          ApplyText(frame, hp, maxHP, power, maxPower, sample.hp, sample.power)
        end
      end
    end
  end
end

PA.RepaintUnitSamples = SyncUnitSamples

-- Target changes also refresh their dependent frames next turn. Coalesce
-- their notifications and release all subscriptions when the preview ends.
local sampleEvents
local function QueueSamples(_, event, unit)
  if event == "UNIT_TARGET" and (MSUF.Secrets.IsSecret(unit) or unit ~= "target" and unit ~= "focus" and unit ~= "pet") then return end
  local sync = event == "INSTANCE_ENCOUNTER_ENGAGE_UNIT" and MSUF.UF.SyncEditBossSamples
    or event == "ARENA_OPPONENT_UPDATE" and MSUF.UF.SyncEditArenaSamples or SyncUnitSamples
  MSUF.Scheduler.ScheduleOnce(sync, sync)
end
function PA.SyncEditSamples(want)
  if not want then
    if sampleEvents then sampleEvents:UnregisterAllEvents() end
    for frame in pairs(unitFrameRestoreFrames) do
      if frame._msufPreviewAnimUnitRestore.editLabel then RestoreUnitFrame(frame, true) end
    end
    return
  end
  if PA.ResumeEditMotion and previewState.unitPage then PA.ResumeEditMotion() end
  if not sampleEvents then
    RegisterEditModeStopListener()
    sampleEvents = CreateFrame("Frame")
    sampleEvents:SetScript("OnEvent", QueueSamples)
  end
  if not sampleEvents:IsEventRegistered("PLAYER_TARGET_CHANGED") then
    sampleEvents:RegisterEvent("PLAYER_TARGET_CHANGED")
    if MSUF.Client.SupportsUnit("focus") then sampleEvents:RegisterEvent("PLAYER_FOCUS_CHANGED") end
    if MSUF.Client.SupportsUnit("boss1") then sampleEvents:RegisterEvent("INSTANCE_ENCOUNTER_ENGAGE_UNIT") end
    if MSUF.Client.SupportsUnit("arena1") then sampleEvents:RegisterEvent("ARENA_OPPONENT_UPDATE") end
    sampleEvents:RegisterUnitEvent("UNIT_PET", "player")
    sampleEvents:RegisterEvent("UNIT_TARGET")
  end
  SyncUnitSamples()
end

local function RefreshUnitPreviewFrames()
  if not (previewState.all == true and EditModePreviewActive()) then return false end
  local any = false
  for i = 1, #PREVIEW_UNITS do
    local unit = PREVIEW_UNITS[i]
    local frame = CoreFrame(unit)
    local restore = frame and frame._msufPreviewAnimUnitRestore
    if restore and restore.editLabel then any = PA.ApplyUnitFrame(frame, i, unit) or any end
  end
  return any
end

local function RefreshBossPreviewFrames()
  if not BossPreviewActive() then return false end
  local any = false
  for i = 1, #BOSS_UNITS do
    local unit = BOSS_UNITS[i]
    local frame = PreviewFrame(unit)
    if frame and frame._msufBossPreviewForced then any = PA.ApplyUnitFrame(frame, i, "boss") or any end
  end
  return any
end

local function RefreshArenaPreviewFrames()
  if not ArenaPreviewActive() then return false end
  local any = false
  for i = 1, #ARENA_UNITS do
    local unit = ARENA_UNITS[i]
    local frame = PreviewFrame(unit)
    if frame and frame._msufArenaPreviewForced then any = PA.ApplyUnitFrame(frame, i, "arena") or any end
  end
  return any
end

-- The animation ticker reads the registry tables behind CastbarFrames.Get
-- directly (plain kinds live on CastbarFrames, indexed kinds in its pools), so
-- a tick makes no lookup call. Boss preview slot 1 is registered there too
-- (named MSUF_BossCastbarPreview, unsuffixed).
local CastbarPreviewPools = CastbarFrames.indexed

local function BossCastbarPreview(index)
  return CastbarPreviewPools.bossPreview[index]
end

local function BossCastbarPreviewCount()
  local bossMax = tonumber(MAX_BOSS_FRAMES) or #BOSS_UNITS
  if bossMax < 1 then bossMax = #BOSS_UNITS elseif bossMax > 12 then bossMax = 12 end
  return bossMax
end

local function RefreshCastbarPreviewFrames()
  if not (EditModePreviewActive() or BossPreviewActive()) then return false end
  local any = false
  for i = 1, #CASTBAR_PREVIEWS do
    local spec = CASTBAR_PREVIEWS[i]
    any = ApplyCastbarPreviewFrame(CastbarFrames[spec.kind], i + 20, spec.unit, spec.label) or any
  end

  local bossMax = tonumber(MAX_BOSS_FRAMES) or #BOSS_UNITS
  if bossMax < 1 then bossMax = #BOSS_UNITS elseif bossMax > 12 then bossMax = 12 end
  for i = 1, bossMax do
    any = ApplyCastbarPreviewFrame(BossCastbarPreview(i), i + 30, "boss", "Celestial Ruin") or any
  end
  local arenaPreviews = CastbarPreviewPools.arenaPreview
  for i = 1, #ARENA_UNITS do
    any = ApplyCastbarPreviewFrame(arenaPreviews[i], i + 40, "arena", "Greater Pyroblast") or any
  end
  return any
end

local function RestoreCastbarPreviewFrames()
  for i = 1, #CASTBAR_PREVIEWS do
    RestoreCastbarFrame(CastbarFrames.Get(CASTBAR_PREVIEWS[i].kind))
  end
  for i = 1, BossCastbarPreviewCount() do
    RestoreCastbarFrame(BossCastbarPreview(i))
  end
  for i = 1, #ARENA_UNITS do
    RestoreCastbarFrame(CastbarFrames.Get("arenaPreview", i))
  end
end

local function RefreshStaticCastbarPreviews()
  if EditModeAnimationTargetActive() then
    Dep("MSUF_UpdatePlayerCastbarPreview")()
    return
  end
  if BossPreviewActive() then
    Dep("MSUF_UpdateBossCastbarPreview")()
  end
  if ArenaPreviewActive() then
    Dep("MSUF_UpdateArenaCastbarPreview")()
  end
end

local groupPreviewAnimationRefresh
local function RefreshGroupPreviews()
  -- Group/MSUF_UF_Group_Preview.lua loads after this file; keep the first hit for the ticker.
  local fn = groupPreviewAnimationRefresh
  if not fn then
    fn = Dep("MSUF_GF_RefreshPreviewAnimation")
    groupPreviewAnimationRefresh = fn
  end
  return fn() == true
end

local groupRuntimeIndex = 0
local function ApplyGroupRuntimeFrame(frame, _, kind)
  -- ForEachFrame already called IsShown when present, but a parent may still be hidden.
  if frame._msufGFIsPreviewFrame ~= true and frame.IsShown and (not frame.IsVisible or frame:IsVisible()) then
    groupRuntimeIndex = groupRuntimeIndex + 1
    if PA.ApplyUnitFrame(frame, groupRuntimeIndex, kind or "group") then return true end
  end
end

local function RefreshGroupRuntimeFrames()
  if not (PA.source == "edit_mode" and EditModePreviewActive()) then return false end
  if Dep("MSUF_GF_EM2_IsPreviewShown")() ~= true then return false end
  local gf = MSUF and MSUF.GF
  local each = gf and gf.ForEachFrame
  if type(each) ~= "function" then return false end
  -- ForEachFrame is synchronous, so a nested refresh can save the outer position here.
  local previousIndex = groupRuntimeIndex
  groupRuntimeIndex = 0
  local any = each(ApplyGroupRuntimeFrame, false)
  groupRuntimeIndex = previousIndex
  return any
end

local function RefreshStaticGroupRuntimeFrames()
  Dep("MSUF_GF_RefreshVisuals")(nil, MSUF and MSUF.GF and MSUF.GF.DIRTY_VISUAL)
end

local function RefreshEditAuraPreviews()
  if not EditModePreviewActive() then return false end
  -- The preview transition and system stop already clear inactive lanes.
  if previewState.unitPage ~= true and PublicGlobals.MSUF2_BossPageAuraPreviewActive ~= true
    and PublicGlobals.MSUF2_ArenaPageAuraPreviewActive ~= true then return false end
  if MSUF.Lifecycle.SystemOff("unitframes") then return false end
  local a3 = MSUF and MSUF.MSUF_Auras3
  local refresh = a3 and a3.RefreshEditPreview
  if type(refresh) == "function" then
    refresh()
    return true
  end
  return false
end

local function RefreshEditModeTargets()
  if not EditModeAnimationTargetActive() then return false end
  local any = false
  any = RefreshGroupPreviews() or any
  any = RefreshGroupRuntimeFrames() or any
  any = RefreshUnitPreviewFrames() or any
  any = RefreshBossPreviewFrames() or any
  any = RefreshArenaPreviewFrames() or any
  local a3 = MSUF.MSUF_Auras3
  if a3 and a3.AnimateEditPreviews then any = a3.AnimateEditPreviews(PA.elapsed) or any end
  any = RefreshCastbarPreviewFrames() or any
  return any
end

local function RefreshPreviewTargets()
  local any = false
  any = RefreshGroupPreviews() or any
  any = RefreshBossPreviewFrames() or any
  any = RefreshArenaPreviewFrames() or any
  any = RefreshCastbarPreviewFrames() or any
  return any
end

local StopDriver

local function RefreshAfterDriverStop(stoppedSource)
  RefreshStaticCastbarPreviews()
  RefreshGroupPreviews()
  if stoppedSource == "edit_mode" then
    RefreshStaticGroupRuntimeFrames()
  end
  RefreshEditAuraPreviews()
  Dep("MSUF_EM2_ReforcePreviewFrames")()
  if BossPreviewActive() then
    Dep("MSUF_SyncBossUnitframePreviewWithUnitEdit")()
  end
  if ArenaPreviewActive() then
    Dep("MSUF_SyncArenaUnitframePreviewWithUnitEdit")()
  end
end

RegisterEditModeStopListener = function()
  if editModeStopListenerRegistered then return end
  editModeStopListenerRegistered = true
  Dep("MSUF_RegisterAnyEditModeListener")(function(active)
    if active == true then return end
    -- Release missing-unit samples through their live writers before Motion
    -- consumes the snapshots. A target change may still be queued on Cancel All.
    PA.SyncEditSamples(false)
    if PA.enabled == true and PA.source == "edit_mode" then
      StopDriver(true)
    end
  end)
end

local function AnimationOnUpdate(_, elapsed)
  if PA.enabled ~= true then
    StopDriver(true)
    return
  end
  if InCombat() then
    StopDriver(true, true)
    return
  end
  elapsed = tonumber(elapsed) or 0
  PA.elapsed = (tonumber(PA.elapsed) or 0) + elapsed
  PA._accum = (tonumber(PA._accum) or 0) + elapsed
  if PA._accum < UPDATE_INTERVAL then return end
  PA._accum = 0

  local any
  if PA.source == "edit_mode" then
    any = RefreshEditModeTargets()
  elseif HasPageTarget() then
    any = RefreshPreviewTargets()
  end
  if any then
    noTargetElapsed = 0
    return
  end
  noTargetElapsed = noTargetElapsed + UPDATE_INTERVAL
  if noTargetElapsed < NO_TARGET_GRACE then return end

  -- Keep combat and exit cancellation live while Selection Only temporarily hides the samples.
  local dock = EditModeController and EditModeController.HUDDock
  if PA.source == "edit_mode" and dock and dock.resumeUnitPreview and not previewState.unitPage then
    PA.ResumeEditMotion = resumeEditMotion
    driver:SetScript("OnUpdate", nil)
    driver:Hide()
    return
  end
  StopDriver(true)
end

-- Only installed while suspended. Existing sample owners wake the clock without re-preparing previews.
resumeEditMotion = function()
  if not PA.ResumeEditMotion or not EditModePreviewActive() or InCombat() then return end
  PA.ResumeEditMotion = nil
  noTargetElapsed = 0
  driver:SetScript("OnUpdate", AnimationOnUpdate)
  driver:Show()
end

local function EnsureDriver()
  if driver then return driver end
  driver = PixelLayoutRegion(CreateFrame("Frame", "MSUF_PreviewAnimationDriver"))
  driver:Hide()
  driver:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
      StopDriver(true, true)
    end
  end)
  return driver
end

local function StartDriver()
  if PA.enabled ~= true or InCombat() then return false end
  local f = EnsureDriver()
  PA.ResumeEditMotion = nil
  noTargetElapsed = 0
  PA._accum = 0
  f:RegisterEvent("PLAYER_REGEN_DISABLED")
  f:SetScript("OnUpdate", AnimationOnUpdate)
  f:Show()
  NotifyRefreshOwners()
  AnimationOnUpdate(f, UPDATE_INTERVAL)
  return PA.enabled == true
end

StopDriver = function(clearEnabled, forceCombatStop)
  PA.ResumeEditMotion = nil
  local stoppedSource = PA.source
  local stoppedInCombat = forceCombatStop == true or InCombat()
  local combatEditModeStop = stoppedSource == "edit_mode" and stoppedInCombat == true
  if driver then
    driver:SetScript("OnUpdate", nil)
    driver:UnregisterEvent("PLAYER_REGEN_DISABLED")
    driver:Hide()
  end
  PA._accum = 0
  noTargetElapsed = 0
  if clearEnabled ~= false then
    PA.enabled = false
    PA.source = nil
  end
  if combatEditModeStop then
    ClearEditModePreviewFlags()
  end
  RestoreCastbarPreviewFrames()
  RestoreUnitAnimationFrames()
  if clearEnabled ~= false then
    if not stoppedInCombat then
      RefreshAfterDriverStop(stoppedSource)
    end
  end
  NotifyRefreshOwners()
end

function PA.SetEnabled(enabled, source)
  enabled = enabled == true
  if enabled and InCombat() then
    StopDriver(true, true)
    return false, "combat"
  end
  if enabled and PA.enabled == true and source and PA.source ~= source then
    StopDriver(false)
  end
  PA.enabled = enabled
  if enabled then
    PA.source = source
    PA.elapsed = 0
    if source == "edit_mode" then
      PrepareEditModePreviewForAnimation()
    end
    if not StartDriver() then
      PA.enabled = false
      NotifyRefreshOwners()
      return false, "unavailable"
    end
  else
    StopDriver(true)
  end
  return true
end

function PA.Toggle(source)
  if PA.enabled == true and source and PA.source ~= source then
    return PA.SetEnabled(true, source)
  end
  return PA.SetEnabled(PA.enabled ~= true, source)
end

ExportPublic("MSUF_IsPreviewAnimationEnabled", function() return PA.IsEnabled() end)
ExportPublic("MSUF_TogglePreviewAnimation", function(source) return PA.Toggle(source) end)
ExportPublic("MSUF_RegisterPreviewAnimationRefreshOwner", function(owner, fn) return PA.RegisterRefreshOwner(owner, fn) end)
ExportPublic("MSUF_BuildPreviewAnimationFrameState", function(frame, index, kind, scratch, elapsed, chunkedHealth, chunkedPower)
  return PA.BuildFrameState(frame, index, kind, scratch, elapsed, chunkedHealth, chunkedPower)
end)
ExportPublic("MSUF_BuildPreviewAnimationAuraState", function(kind, index, scratch, options, elapsed)
  return PA.BuildAuraState(kind, index, scratch, options, elapsed)
end)
ExportPublic("MSUF_GetPreviewAnimationFrameState", function(frame, index, kind, scratch) return PA.FrameState(frame, index, kind, scratch) end)
ExportPublic("MSUF_GetPreviewAnimationAuraState", function(kind, index, scratch, options) return PA.AuraState(kind, index, scratch, options) end)
