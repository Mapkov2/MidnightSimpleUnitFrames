-- Boss and arena previews share one lifecycle; their synthetic painters remain distinct.
local _, MSUF = ...
local UF = MSUF.Require("MSUF", "UnitFrames/Engine/MSUF_UF_PreviewFamilies.lua").UF
local Preview = UF.Preview
local previewKind = type(Preview)
assert(previewKind == "table", "MSUF: missing required dependency 'UF.Preview' required by PreviewFamilies")
local validateKind = type(Preview.Validate)
assert(validateKind == "function", "MSUF: missing required dependency 'UF.Preview.Validate' required by PreviewFamilies")
Preview.Validate("UnitFrames/Engine/MSUF_UF_PreviewFamilies.lua")
local state = Preview.State
local ExportPublic = MSUF.ExportPublic
local PublicGlobals = MSUF.PublicGlobals
local UnitExistsPlain, IsSecret = MSUF.Secrets.UnitExistsPlain, MSUF.Secrets.IsSecret
local InCombatLockdown, UnitAffectingCombat = InCombatLockdown, UnitAffectingCombat
local type, tonumber = type, tonumber
local FILE = "UnitFrames/Engine/MSUF_UF_PreviewFamilies.lua"
-- The health element loads before this file; Edit Mode's controller loads before every element.
local RefreshHealthBarColor = MSUF.Require("MSUF_UFCore_RefreshHealthBarColor", FILE)
local GetResolvedPowerColor = MSUF.Require("MSUF_GetResolvedPowerColor", FILE)
local EditModeController = MSUF.Optional("MSUF_EM2")
local REFRESH_ELEMENTS = { "LoadConditions", "Health", "Power", "Prediction", "Text", "NameText", "HealthText", "PowerText", "Portrait", "Borders" }
local ALPHA_ELEMENTS = { "Alpha" }
local PREVIEW_ABSORB = 125000
local PREVIEW_MANA = 240000
local LoadConditions = assert(UF.elements.LoadConditions, "MSUF: missing required dependency 'LoadConditions' required by PreviewFamilies")
-- The samples paint regions of live elements, so they write through the caches those elements read.
local ShownPlain, ApplyText = MSUF.Apply.ShownPlain, MSUF.Apply.Text
local RefreshHealthAlpha = LoadConditions.UpdateHealthVisibility
local refreshKind = type(RefreshHealthAlpha)
assert(refreshKind == "function", "MSUF: missing required dependency 'LoadConditions.UpdateHealthVisibility' required by PreviewFamilies")

local function BossPreviewCombatLocked()
  return (InCombatLockdown and InCombatLockdown())
    or (UnitAffectingCombat and UnitAffectingCombat("player"))
    or PublicGlobals.MSUF_InCombat == true
end

-- Fixed per-slot identities keep the preview deterministic across sessions.
local ARENA_PREVIEW_CLASSES = { "MAGE", "ROGUE", "PRIEST", "WARRIOR", "DRUID" }
local ARENA_PREVIEW_CLASS_FALLBACK_COLORS = {
  MAGE = { 0.25, 0.78, 0.92 },
  ROGUE = { 1, 0.96, 0.41 },
  PRIEST = { 1, 1, 1 },
  WARRIOR = { 0.78, 0.61, 0.43 },
  DRUID = { 1, 0.49, 0.04 },
}
local ARENA_PREVIEW_HP_PERCENT = { 65, 45, 80, 55, 90 }

local function ArenaPreviewClassColor(classToken)
  local getColor = C_ClassColor and C_ClassColor.GetClassColor
  if type(getColor) == "function" and classToken then
    local color = getColor(classToken)
    if color and color.r then
      return color.r, color.g, color.b
    end
  end
  local fallback = ARENA_PREVIEW_CLASS_FALLBACK_COLORS[classToken]
  if fallback then
    return fallback[1], fallback[2], fallback[3]
  end
  return 0.85, 0.10, 0.10
end

local function ResolvePreviewHealthColor(frame, pct, classToken)
  local spec = frame and frame.MSUFSpec
  local health = spec and spec.health or {}
  local mode = health.mode
  local alpha = tonumber(health.alpha or health.a) or 1
  if mode == "dark" or mode == "unified" then
    return health.r or 1, health.g or 1, health.b or 1, alpha
  elseif mode == "gradient" then
    local common = MSUF and MSUF.UFBarTextCommon
    local resolveGradient = common and common.PreviewHealthGradientColor
    local r, g, b = resolveGradient(health, pct, health.gradientPreset, classToken)
    if r ~= nil then return r, g, b, 1 end
  end

  if classToken ~= nil then
    if mode == "class" and classToken then
      local r, g, b = UF.Config.ClassColor(classToken)
      return r, g, b, 1
    end
    local r, g, b = ArenaPreviewClassColor(classToken)
    return r, g, b, 1
  end
  -- A synthetic boss has no live UnitReaction/UnitClassification result. Use
  -- the same deterministic hostile identity that runtime resolves for a live
  -- boss, while honoring the optional NPC-type coloring mode.
  local kind = "enemy"
  if health.npcColorMode == "type"
    and health.npcTypeColorBar ~= false
    and health.npcTypeBoss ~= false then
    kind = "npcBoss"
  end
  local common = MSUF and MSUF.UFBarTextCommon
  local resolveNPC = common and common.NPCColor
  local r, g, b = resolveNPC(kind)
  if r ~= nil then return r, g, b, 1 end
  if kind == "npcBoss" then return 0.74, 0.11, 0, 1 end
  return 0.85, 0.10, 0.10, 1
end
local ResolveBossPreviewHealthColor = ResolvePreviewHealthColor
local ResolveArenaPreviewHealthColor = ResolvePreviewHealthColor
-- Preserve the public signatures: boss ignores extra arguments; arena's absent
-- class uses its historical hostile-player fallback, never the NPC palette.
function UF.ResolveBossPreviewHealthColor(frame, pct)
  return ResolvePreviewHealthColor(frame, pct)
end
function UF.ResolveArenaPreviewHealthColor(frame, pct, classToken)
  return ResolvePreviewHealthColor(frame, pct, classToken or false)
end

-- The opacity the player set for the health fill; an opponent event paints the samples without the Alpha element.
local function HealthSampleAlpha(frame)
  local spec = frame.MSUFSpec
  return UF.elements.Alpha.ConfiguredHPAlpha(spec and spec.alpha)
end

local function SetBarPreview(bar, value, maxValue, r, g, b, a, fillAlpha)
  if not bar then
    return
  end
  if bar.SetMinMaxValues then
    bar:SetMinMaxValues(0, maxValue)
  end
  if bar.SetValue then
    bar:SetValue(value)
  end
  -- The live value writers skip a range or value they believe is still on the bar.
  bar._msufMinMax, bar._msufHealthPercentUnit, bar._msufHealthValueUnit = nil, nil, nil
  bar._msufPowerPercentValue, bar._msufPowerValueUnit = nil, nil
  if bar.SetStatusBarColor then
    bar:SetStatusBarColor(r, g, b, a or 1)
    -- Runtime color writers cache both the configured and resolved colors.
    -- Preview writes are temporary, so invalidate both caches to guarantee the
    -- live unit color is restored when the preview is switched off.
    bar._msufR, bar._msufG, bar._msufB, bar._msufA = nil, nil, nil, nil
    bar._msufStatusR, bar._msufStatusG, bar._msufStatusB, bar._msufStatusA = nil, nil, nil, nil
  end
  if bar.SetAlpha then
    bar:SetAlpha(1)
  end
  local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
  if fill and fill.SetAlpha then
    -- A missing boss can leave the health-only range/alpha lane at zero. The
    -- synthetic preview must explicitly make that fill visible, otherwise its
    -- correct red RGB is present but the frame still appears black.
    fill:SetAlpha(fillAlpha or 1)
    fill._msufAlphaHealth = nil
    fill._msufAlphaStatusTexture = nil
  end
  ShownPlain(bar, true)
end

local previewLevel = {}
-- Name and level follow their options; the status element also colors the level by its difficulty.
local function PaintPreviewIdentity(frame, name, level)
  local spec = frame.MSUFSpec
  if frame.nameText and spec.showName ~= false and not frame._msufArenaPrepLabel then
    ApplyText(frame.nameText, name)
    ShownPlain(frame.nameText, true)
  end
  previewLevel.level = level
  MSUF.UFStatusRuntime.PaintSampleIdentityTexts(frame, spec.status, previewLevel)
end

local function PreviewPowerPercent()
  return 100
end

-- Health, absorb and power text of a boss or arena sample, through the live slot writers.
local function PaintPreviewTexts(frame, hp, hpMax, power, powerMax, healthPercent)
  local text = MSUF and MSUF.UFText
  local rt = frame._msufTextRuntime
  if not (text and text.UpdateTextSlots and rt) then
    return
  end
  rt.healthMissing = hpMax - hp
  rt.healthAbsorb = PREVIEW_ABSORB
  rt._lastAbsorbTextValue = nil
  text.UpdateTextSlots(rt.healthSlots, rt.healthSlotCount, hp, hpMax, frame.MSUFUnitKey, healthPercent, rt.healthNeedsPercent, rt)
  if (rt.healthAbsorbSlotCount or 0) > 0 then
    text.UpdateTextSlots(rt.healthAbsorbSlots, rt.healthAbsorbSlotCount, nil, nil, frame.MSUFUnitKey, nil, false, rt)
  end

  if rt.powerLabels then text.PaintPowerLabels(frame, 0, "MANA") end
  text.UpdateTextSlots(rt.powerSlots, rt.powerSlotCount, power, powerMax, frame.MSUFUnitKey, PreviewPowerPercent, rt.powerNeedsPercent, rt)
end

local function BossPreviewPercent(unit)
  return unit == "boss1" and 55 or 72
end

local function ApplyBossPreviewText(frame, hp, hpMax, power, powerMax)
  if not frame then
    return
  end
  -- Five narrow Edit Mode frames share the same label and health row.
  local slot = state.unitPage and state.editMode and frame.MSUFUnitKey:match("^boss(%d+)$")
  -- The preview boss is a "??" unit, so it takes the top difficulty band.
  PaintPreviewIdentity(frame, slot and MSUF.Translate("Boss") .. " " .. slot or MSUF.Translate("Boss Preview"), -1)
  PaintPreviewTexts(frame, hp, hpMax, power, powerMax, BossPreviewPercent)
end

local function SeedPreviewIdentity(state)
  if type(state) ~= "table" then return false end
  state.exists, state.existsKnown = true, true
  state.dead, state.connected = false, true
  return true
end

local function ApplyBossPreviewFrameData(frame, index)
  if not frame then
    return
  end
  index = tonumber(index) or 1
  local hpMax = 1000000
  local hp = index == 1 and 550000 or 720000

  frame._msufBossPreviewForced = true
  if UF.RefreshBossTargetPreview then UF.RefreshBossTargetPreview(frame) end
  local state = frame._msufUnitState
  if SeedPreviewIdentity(state) then
    state.npcKind = "npcBoss"
    state.npcKindKnown = true
  end

  local r, g, b, a = ResolveBossPreviewHealthColor(frame, hp / hpMax)
  SetBarPreview(frame.hpBar or frame.Health, hp, hpMax, r, g, b, a, HealthSampleAlpha(frame))
  UF.elements.Health.PaintSampleBackgroundValue(frame, hp / hpMax)
  frame._msufAlphaLastHP = nil
  if UF.ApplyPredictionPreview then UF.ApplyPredictionPreview(frame, BossPreviewPercent(frame.MSUFUnitKey)) end
  ApplyBossPreviewText(frame, hp, hpMax, PREVIEW_MANA, PREVIEW_MANA)
end

local function InvalidateBossPreviewBar(bar, restoreFill)
  if not bar then return end
  bar._msufR, bar._msufG, bar._msufB, bar._msufA = nil, nil, nil, nil
  bar._msufStatusR, bar._msufStatusG, bar._msufStatusB, bar._msufStatusA = nil, nil, nil, nil
  local fill = bar.GetStatusBarTexture and bar:GetStatusBarTexture()
  if fill then
    fill._msufAlphaHealth = nil
    fill._msufAlphaStatusTexture = nil
    if restoreFill and fill.SetAlpha then fill:SetAlpha(1) end
  end
  if restoreFill and bar.SetAlpha then bar:SetAlpha(1) end
end

local function BuildClearFrame(forcedKey, handoffReason, boss)
  return function(frame, restoreVisuals)
    if not frame or frame[forcedKey] ~= true then return false end
    frame[forcedKey] = nil
    if frame._msufTextRuntime and frame._msufTextRuntime.powerLabels then
      frame._msufTextPowerTypeKnown, frame._msufTextPowerTypeUnit = nil, nil
      MSUF.UFText.PaintPowerLabels(frame, nil, nil)
    end
    if boss and UF.RefreshBossTargetPreview then UF.RefreshBossTargetPreview(frame) end
    frame._msufUnitState = nil
    frame._msufAlphaLastFrame = nil
    frame._msufAlphaLastHP = nil
    frame._msufAlphaLastFG = nil
    if boss and UF.ClearPredictionPreview then UF.ClearPredictionPreview(frame) end
    -- An opponent that is already there wrote its own absorb over the sample's.
    local rt = frame._msufTextRuntime
    if rt and not IsSecret(rt.healthAbsorb) and rt.healthAbsorb == PREVIEW_ABSORB then
      rt.healthAbsorb, rt._lastAbsorbTextValue = nil, nil
    end

    -- An absent opponent hides its level again, one that is already there paints its own.
    local spec = frame.MSUFSpec
    MSUF.UFStatusRuntime.UpdateIdentityTexts(frame, spec and spec.status)

    local healthBar = frame.hpBar or frame.Health
    InvalidateBossPreviewBar(healthBar, restoreVisuals)
    InvalidateBossPreviewBar(frame.targetPowerBar or frame.powerBar or frame.Power, restoreVisuals)

    if restoreVisuals then
      -- The range driver has its own last-result cache. Invalidate it before the
      -- temporary in-range handoff so its next real boss result is never skipped.
      frame._msufRangeInRange = nil
      frame._msufRangeMulApplied = nil
      local applyRange = UF.ApplyRangeModifier or MSUF.Require("MSUF_UF_ApplyRangeModifier", FILE)
      applyRange(frame, 1, true)
      if UnitExistsPlain(frame.MSUFUnitKey) == true then
        RefreshHealthBarColor(frame, handoffReason)
      end
    end
    return true
  end
end
local ClearBossPreviewFrameForRuntime = BuildClearFrame("_msufBossPreviewForced", "MSUF_BOSS_PREVIEW_HANDOFF", true)
local ClearArenaPreviewFrameForRuntime = BuildClearFrame("_msufArenaPreviewForced", "MSUF_ARENA_PREVIEW_HANDOFF", false)

local function RequestBossRangeRefresh()
  local refresh = (UF.Range and UF.Range.Refresh) or MSUF.Require("MSUF_UF_RangeFade_Refresh", FILE)
  refresh()
end

local function ArenaPreviewPercent(unit)
  local index = tonumber(type(unit) == "string" and unit:match("^arena(%d+)$") or nil) or 1
  return ARENA_PREVIEW_HP_PERCENT[index] or 65
end

local function ArenaPreviewLevel()
    local cap = type(GetMaxLevelForPlayerExpansion) == "function" and tonumber(GetMaxLevelForPlayerExpansion()) or nil
    local playerCap = type(GetMaxPlayerLevel) == "function" and tonumber(GetMaxPlayerLevel()) or nil
    return cap and playerCap and math.min(cap, playerCap) or cap or playerCap or -1
end

local function ApplyArenaPreviewText(frame, hp, hpMax, power, powerMax, classToken)
  if not frame then
    return
  end
  local names = LOCALIZED_CLASS_NAMES_MALE
  -- Opponents are max level on every arena client: 70 on TBC, 90 on Mists
  -- and Midnight. Ask the client instead of carrying one expansion's cap,
  -- the way GameRulesUtil.GetEffectiveMaxLevelForPlayer does (a capped
  -- player level, such as a Classic pre-patch, wins).
  PaintPreviewIdentity(frame, (type(names) == "table" and names[classToken]) or MSUF.Translate("Arena Preview"), ArenaPreviewLevel())
  PaintPreviewTexts(frame, hp, hpMax, power, powerMax, ArenaPreviewPercent)
end

local function ApplyArenaPreviewFrameData(frame, index)
  if not frame then
    return
  end
  index = tonumber(index) or 1
  local classToken = ARENA_PREVIEW_CLASSES[index] or "MAGE"
  local pct = ARENA_PREVIEW_HP_PERCENT[index] or 65
  local hpMax = 1000000
  local hp = math.floor(hpMax * pct / 100)

  frame._msufArenaPreviewForced = true
  local state = frame._msufUnitState
  if SeedPreviewIdentity(state) then
    state.connectedKnown = true
    state.identityIsPlayerRead = true
    state.isPlayer = true
    state.isPlayerKnown = true
    state.identityClassRead = true
    local names = LOCALIZED_CLASS_NAMES_MALE
    state.className = (type(names) == "table" and names[classToken]) or classToken
    state.classToken = classToken
  end

  local r, g, b, a = ResolveArenaPreviewHealthColor(frame, pct / 100, classToken)
  SetBarPreview(frame.hpBar or frame.Health, hp, hpMax, r, g, b, a, HealthSampleAlpha(frame))
  UF.elements.Health.PaintSampleBackgroundValue(frame, hp / hpMax)
  frame._msufAlphaLastHP = nil
  ApplyArenaPreviewText(frame, hp, hpMax, PREVIEW_MANA, PREVIEW_MANA, classToken)
  return classToken
end

-- Capture a family's stable data once. Resolved apply/cleanup state is private
-- lifecycle bookkeeping, never an additional activation request.
local function BuildFrameOperations(kind, forcedKey, paint, clear, trinkets)
  local units = { kind .. "1", kind .. "2", kind .. "3", kind .. "4", kind .. "5" }
  -- The client publishes its fixed supported slot count before elements load.
  local count = kind == "boss" and 5 or (tonumber(MSUF.Client.MaxArenaOpponents) or 3)
  local function PreviewFrameEnabled(frame)
    local spec = frame and frame.MSUFSpec
    return frame and frame._msufDisabledByConfig ~= true and not (spec and spec.enabled == false)
  end
  local function ApplyFrames(active)
    -- A frame stopped with Unit Frames has no unit watch or visibility driver left: a sample shown on it would never hide.
    active = active and not MSUF.Lifecycle.SystemOff("unitframes")
    local cleared = false
    local manaR, manaG, manaB
    local frames = UF.frames
    for i = 1, count do
      local unit = units[i]
      local frame = frames and frames[unit]
      if frame and not PreviewFrameEnabled(frame) then
        if frame.Hide then frame:Hide() end
        -- A frame that a profile variant holds hidden returns without a reload and has to take clicks then.
        if frame._msufDisabledByConfig == true and frame.EnableMouse then frame:EnableMouse(false) end
        if clear(frame, true) then cleared = true end
      elseif frame and active and UnitExistsPlain(unit) ~= true then
        frame:Show()
        if frame._msufAppearance then MSUF.UFVisuals.SetFrameAlpha(frame, 1)
        elseif frame.SetAlpha then frame:SetAlpha(1) end
        if frame.EnableMouse then frame:EnableMouse(true) end
        local classToken = paint(frame, i)
        local power = frame.MSUFSpec.power
        if power.enabled then
          -- A background that follows the health colour takes the sample's, as a live health colour passes its own on.
          if frame._msufPowerBgDynamic == true then MSUF.Bars.RefreshPowerBarBackgroundColor(frame) end
          local r, g, b
          if power.mode == "power" then
            -- All missing opponents share the current Mana palette for this pass.
            if not manaR then manaR, manaG, manaB = GetResolvedPowerColor(0, "MANA") end
            r, g, b = manaR, manaG, manaB
          elseif power.mode == "class" then
            r, g, b = UF.Config.ClassColor(classToken)
          else
            r, g, b = power.r, power.g, power.b
          end
          SetBarPreview(frame.targetPowerBar, PREVIEW_MANA, PREVIEW_MANA, r, g, b, power.alpha)
        end
      elseif clear(frame, true) then
        cleared = true
        if active and state.editMode then MSUF.PreviewAnimation.ReleaseOpponentSample(frame) end
      end
    end
    if cleared then RequestBossRangeRefresh() end
    if trinkets then MSUF.Require("SyncPreview", FILE, MSUF.ArenaTrinkets)() end
  end
  local function ReapplyAlpha(reason, keepSpecs)
    local frames = UF.frames
    for i = 1, count do RefreshHealthAlpha(frames and frames[units[i]]) end
    return UF.RefreshElements(kind, ALPHA_ELEMENTS, reason, keepSpecs)
  end
  local function FramesReady(active)
    local frames = UF.frames
    if type(frames) ~= "table" then return false end
    local sawFrame = false
    for i = 1, count do
      local frame = frames[units[i]]
      if frame then
        sawFrame = true
        if not PreviewFrameEnabled(frame) then
          -- Disabled frames are intentionally hidden and need no sample lifecycle work.
        elseif active then
          if frame[forcedKey] ~= true then return false end
          if frame.IsShown and not frame:IsShown() then return false end
        elseif frame[forcedKey] == true then return false end
      end
    end
    return sawFrame
  end
  -- An unsupported family has no frame work. Keep its forward trinket
  -- collaborator and alpha refresh, without entering empty frame loops.
  if count == 0 then
    ApplyFrames = function() MSUF.Require("SyncPreview", FILE, MSUF.ArenaTrinkets)() end
    ReapplyAlpha = function(reason, keepSpecs) return UF.RefreshElements(kind, ALPHA_ELEMENTS, reason, keepSpecs) end
    FramesReady = function() return false end
  end
  return ApplyFrames, ReapplyAlpha, FramesReady, units, count
end

local function BuildLifecycle(kind, prefix, castbar, paint, clear, forcedKey)
  local trinkets = kind == "arena"
  local applyFrames, reapplyAlpha, framesReady, units, count = BuildFrameOperations(kind, forcedKey, paint, clear, trinkets)
  local appliedActive, cleanupPending
  local baseReason = "MSUF_" .. prefix .. "_PREVIEW"
  local syncReason, offReason = baseReason .. "_SYNC", baseReason .. "_OFF"
  local lightReasons = { [baseReason] = true, [syncReason] = true, [offReason] = true,
    ["MSUF2_" .. prefix .. "_PAGE_CORE"] = true, ["MSUF2_" .. prefix .. "_PAGE_FALLBACK"] = true }
  local previewOnlyReasons = { [baseReason] = true, [syncReason] = true, [offReason] = true,
    ["MSUF2_" .. prefix .. "_PAGE"] = true, ["MSUF2_" .. prefix .. "_PAGE_OFF"] = true,
    ["MSUF2_" .. prefix .. "_PAGE_CORE"] = true, ["MSUF2_" .. prefix .. "_PAGE_FALLBACK"] = true }
  local pageKey = kind .. "Page"
  local clearPage, enablePage = Preview.Bind(pageKey, nil), Preview.Bind(pageKey, true)
  local function ClearCombat(endEditMode)
    if state[pageKey] ~= nil then clearPage() end
    local cleared = false
    local frames = UF.frames
    for i = 1, count do
      local frame = frames and frames[units[i]]
      if clear(frame, true) then
        cleared = true
        if endEditMode == true then MSUF.PreviewAnimation.ReleaseOpponentSample(frame) end
      end
    end
    if cleared then
      cleanupPending = true
      RequestBossRangeRefresh()
      if trinkets then MSUF.Require("SyncPreview", FILE, MSUF.ArenaTrinkets)() end
    end
    return cleared
  end
  if count == 0 then
    ClearCombat = function()
      if state[pageKey] ~= nil then clearPage() end
      return false
    end
  end
  local function ApplyUnlocked(active, reason, opts)
    local UF = UF
    local refreshReason = reason or baseReason
    local specsClean = not (UF.Config and UF.Config.dirty == true)
    local keepSpecs = previewOnlyReasons[refreshReason] == true and specsClean
    if cleanupPending ~= true and appliedActive == active and specsClean
      and lightReasons[refreshReason] == true and framesReady(active) then
      applyFrames(active)
      if active and reapplyAlpha(refreshReason, true) == false then
        cleanupPending = true
        return false
      end
      return true
    end
    -- Seed missing opponents before structural refresh, then repaint after it.
    -- LoadConditions and the visual elements coalesce into one element pass
    -- so preview toggles avoid recompiling and re-routing each frame twice.
    applyFrames(active)
    local applied = UF.RefreshElements(kind, REFRESH_ELEMENTS, refreshReason, keepSpecs)
    UF.UpdateRuntime(kind, refreshReason)
    if active then applyFrames(true) end
    if reapplyAlpha(refreshReason, keepSpecs) == false then applied = false end
    -- An opponent of the preparation room gets its own display back in place of the sample.
    if not active and count > 0 and kind == "arena" then MSUF.Require("MSUF_ArenaMatch_SyncPrepDisplay", FILE)(nil, true) end
    if not (active and type(opts) == "table" and opts.deferAuras == true) then
      MSUF.MSUF_Auras3.RequestScope(kind, baseReason)
    end
    MSUF.Require(castbar, FILE)()
    local em2 = EditModeController
    local movers = em2 and em2.Movers
    if movers and (not movers.IsShown or movers.IsShown()) then
      local mover = movers.Get and movers.Get(kind)
      local castKey = "castbar_" .. kind
      local castMover = movers.Get and movers.Get(castKey)
      local wantShown = active == true
      if mover and (mover:IsShown() == true) == wantShown
        and castMover and (castMover:IsShown() == true) == wantShown
        and movers.SyncKey then
        movers.SyncKey(kind)
        movers.SyncKey(castKey)
      elseif movers.SyncAll then
        movers.SyncAll()
      end
    end
    if applied == false then
      cleanupPending = true
      return false
    end
    appliedActive = active
    cleanupPending = nil
    return true
  end
  local function Apply(active, reason)
    active = active == true
    if BossPreviewCombatLocked() then
      ClearCombat()
      return false
    end
    return ApplyUnlocked(active, reason)
  end
  local function EditModeWants()
    return state.editMode == true and (state[kind] == true or state.all == true)
  end
  local function ApplyPage(active, reason)
    if BossPreviewCombatLocked() then
      ClearCombat()
      return false
    end
    active = active == true
    if active then
      enablePage()
      local motion = MSUF.PreviewAnimation
      if motion and motion.ResumeEditMotion then motion.ResumeEditMotion() end
    else
      clearPage()
      -- A page that closes ends only its own request.
      if EditModeWants() then active, reason = true, syncReason end
    end
    return ApplyUnlocked(active, reason or baseReason)
  end
  local function Sync(opts)
    if BossPreviewCombatLocked() then
      ClearCombat()
      return false
    end
    local active = state[pageKey] == true or EditModeWants()
    return ApplyUnlocked(active, active and syncReason or offReason, opts)
  end
  local function SyncEditSamples()
    if state.editMode and (state.all or state[kind]) and not BossPreviewCombatLocked() then applyFrames(true) end
  end
  return Apply, ClearCombat, ApplyPage, Sync, SyncEditSamples
end

local applyBoss, clearBoss, pageBoss, syncBoss, editBoss = BuildLifecycle("boss", "BOSS",
  "MSUF_UpdateBossCastbarPreview", ApplyBossPreviewFrameData, ClearBossPreviewFrameForRuntime, "_msufBossPreviewForced")
UF.ApplyBossPreviewState, UF.ClearBossPreviewFramesForCombat = applyBoss, clearBoss
ExportPublic("MSUF_ClearBossUnitframePreviewForCombat", clearBoss)
ExportPublic("MSUF_ApplyBossUnitframePreviewState", pageBoss)
ExportPublic("MSUF_SyncBossUnitframePreviewWithUnitEdit", syncBoss)

local applyArena, clearArena, pageArena, syncArena, editArena = BuildLifecycle("arena", "ARENA",
  "MSUF_UpdateArenaCastbarPreview", ApplyArenaPreviewFrameData, ClearArenaPreviewFrameForRuntime, "_msufArenaPreviewForced")
UF.ApplyArenaPreviewState, UF.ClearArenaPreviewFramesForCombat = applyArena, clearArena
ExportPublic("MSUF_ClearArenaUnitframePreviewForCombat", clearArena)
ExportPublic("MSUF_ApplyArenaUnitframePreviewState", pageArena)
ExportPublic("MSUF_SyncArenaUnitframePreviewWithUnitEdit", syncArena)

UF.SyncEditBossSamples, UF.SyncEditArenaSamples = editBoss, editArena
function UF.ClearEditModeOpponents()
  clearBoss(true)
  clearArena(true)
end
