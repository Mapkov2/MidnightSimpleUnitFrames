--- Fake roster identity, bars, texts and status painting. Each paint receives its owning scene.
local addonName, MSUF = ...
local GF = MSUF.GF
local Style = assert(GF.PreviewStyle, "Group preview requires PreviewStyle")
local InCombat = Style.InCombat
local PreviewAnimationActive = Style.PreviewAnimationActive
local PreviewLayerOn = Style.PreviewLayerOn
local SetShown = Style.SetShown
local Layout = assert(GF.PreviewLayout, "Group preview requires PreviewLayout")
local NormalizeKind = Layout.NormalizeKind
local Animation = assert(MSUF.PreviewAnimation, "Group preview requires PreviewAnimation")
local GetPreviewAnimationFrameState = Animation.FrameState
local AuraPainter = MSUF.Require("MSUF_Auras3", "GroupFrames/Preview").MockAuraPainter
local PREVIEW_REFLOW_EXPIRY = AuraPainter.PREVIEW_REFLOW_EXPIRY
local DefaultPowerColor = MSUF.Require("MSUF_GetDefaultPowerColor", "GroupFrames/Preview")
local UnitName = UnitName
local issecretvalue = issecretvalue
local RAID_CLASS_COLORS = RAID_CLASS_COLORS
local floor = math.floor
local max = math.max
local min = math.min
local type = type
local tonumber = tonumber
local tostring = tostring

-- Resolve forward/cold exports at use time, preserving the existing dependency boundary.
local function Dep(name)
  return MSUF.Require(name, "UnitFrames/Engine/Group/MSUF_UF_Group_Preview.lua")
end

local PREVIEW_CLASSES = {
  "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST",
  "DEATHKNIGHT", "SHAMAN", "MAGE", "WARLOCK", "MONK", "DRUID",
  "DEMONHUNTER", "EVOKER",
}
--- Index 1 draws the player or a substitute, so entry 1 only surfaces on a
--- wrap deep inside a raid preview. The lore names keep the party preview as
--- it was; the crew below fills the extra raid rows.
local PREVIEW_NAMES = {
  "Mapko", "Jaina", "Thrall", "Tyrande", "Anduin",
  "Aur0r4", "Dun", "Sif", "Jayee", "Kev", "Slickrock", "Uplift", "Zaazu", "Sha", "B3NZII",
}
local PREVIEW_ROLES = { "TANK", "HEALER", "DAMAGER", "DAMAGER", "HEALER" }

--- The sample member a grid slot of a scene shows. The slot is a position (layout, pool); the member decides role,
--- class, name and the painted data, all read from frame._msufGFPreviewIndex. The two are the same today: a
--- sorted preview order changes only this function.
local function PreviewMember(scene, slot)
  return slot
end
function GF.PreviewSampleRole(frame)
  local scene = frame and (frame._msufGFPreviewScene or frame._msufPreviewScene)
  return scene and scene.role or PREVIEW_ROLES[(((frame and frame._msufGFPreviewIndex) or 1) - 1) % #PREVIEW_ROLES + 1]
end

--- A raid subgroup is always five roster slots, and the preserved-group layout
--- blocks the preview by exactly that (SetPreservedPreviewPoint derives its
--- block from floor((index - 1) / 5)). Deriving the label from the same term is
--- what keeps the printed number on the block the geometry actually drew; the
--- roster position inside the group is not the group. Clamp at the eight groups
--- a raid can hold so an oversized preview count cannot print a fake "(9)".
local function PreviewSubgroup(index)
  local subgroup = floor((index - 1) / 5) + 1
  return subgroup > 8 and 8 or subgroup
end

--- Format a fake subgroup label exactly like the live raid-group indicator, so
--- the preview does not drift from the runtime formatter.
local function RaidGroupPreviewText(style, subgroup)
  local runtime = MSUF.UFStatusRuntime
  local format = runtime and runtime.RaidGroupText
  if type(format) == "function" then return format(style, subgroup) end
  if style == "BRACKET" then return "[" .. subgroup .. "]" end
  if style == "NONE" then return tostring(subgroup) end
  return "(" .. subgroup .. ")"
end

local function SetBar(bar, value, maxValue, animate, r, g, b, a, isolated)
  if not bar then return end
  if bar.SetMinMaxValues then bar:SetMinMaxValues(0, maxValue or 100) end
  if isolated then
    a = bar._msufA or a
    if not animate then bar._msufDirectValuePlain = nil end
    MSUF.UFBarTextCommon.SetBarValuePlain(bar, value or 0, animate == true)
  elseif bar.SetValue then bar:SetValue(value or 0, animate == true and bar._msufSmoothInterp or nil) end
  if r and bar.SetStatusBarColor then bar:SetStatusBarColor(r, g or 1, b or 1, a or bar._msufFillAlpha or 1) end
  if bar.Show then bar:Show() end
end

local function ClassColor(class)
  local r, g, b = Dep("MSUF_UFCore_GetClassBarColorFast")(class)
  if r then return r, g, b end
  local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
  if c then return c.r, c.g, c.b end
  return 0.25, 0.75, 0.30
end

local function PreviewPowerColor(scene, power, class)
  if power.mode == "class" then
    if scene.choiceProfile then return MSUF.UF.Config.ResolveClassColor(scene.choiceProfile, class) end
    return ClassColor(class)
  end
  if power.r then return power.r, power.g, power.b end
  -- A synthetic Mana bar must not consult the active profile while trying on another one.
  local mana = power.manaColor
  if mana then return mana.r, mana.g, mana.b end
  return DefaultPowerColor("MANA")
end

-- Power text in the resource's colour, as on a live frame. A scene samples Mana unless its owner names the resource.
local function PreviewPowerTextColor(frame, scene, class, sample)
  local power = frame.MSUFSpec.power
  if scene then
    local token = power.mode ~= "class" and not power.r and sample and sample.powerToken
    local color = token and power.colors[token]
    if color then return color.r, color.g, color.b end
    if token then
      local r, g, b = DefaultPowerColor(token)
      if r then return r, g, b end
    end
    return PreviewPowerColor(scene, power, class)
  end
  if power.mode == "class" then return ClassColor(class) end
  -- The Edit Mode bar already resolved the player's resource on its last apply.
  local bar = frame.targetPowerBar
  if power.enabled and bar and bar._msufR then return bar._msufR, bar._msufG, bar._msufB end
  return MSUF.UFText.PowerColor(frame, frame.MSUFUnitKey)
end

local function PreviewNameColor(kind, class)
  if GF.ResolveNameColor then
    return GF.ResolveNameColor(kind, class)
  end
  return ClassColor(class)
end

local function PreviewHealthColor(frame, class, hpPct)
  local health = frame and frame.MSUFSpec and frame.MSUFSpec.health
  local mode = health and health.mode
  if mode == "gradient" then
    local common = MSUF and MSUF.UFBarTextCommon
    if common and type(common.PreviewHealthGradientColor) == "function" then
      local r, g, b = common.PreviewHealthGradientColor(health, hpPct, health.gradientPreset, class)
      if r ~= nil then return r, g, b end
    end
    local p = max(0, min(1, tonumber(hpPct) or 0.72))
    local lr, lg, lb = health.gradientLowR or 1, health.gradientLowG or 0, health.gradientLowB or 0
    local mr, mg, mb = health.gradientMidR or 1, health.gradientMidG or 1, health.gradientMidB or 0
    local hr, hg, hb = health.gradientHighR or 0, health.gradientHighG or 1, health.gradientHighB or 0
    if p <= 0.5 then
      local t = p * 2
      return lr + (mr - lr) * t, lg + (mg - lg) * t, lb + (mb - lb) * t
    end
    local t = (p - 0.5) * 2
    return mr + (hr - mr) * t, mg + (hg - mg) * t, mb + (hb - mb) * t
  elseif mode == "custom" or mode == "unified" or mode == "dark" then
    return health.r or 0.1, health.g or 0.6, health.b or 0.9
  end
  local scene = frame and (frame._msufGFPreviewScene or frame._msufPreviewScene)
  if scene and scene.choiceProfile then return MSUF.UF.Config.ResolveClassColor(scene.choiceProfile, class) end
  return ClassColor(class)
end

-- Samples use whole percentages. These immutable readers retain the value
-- in their own closure, so nested paints share no mutable callback state and
-- ordinary repaints allocate no health/power reader. Unusual samples outside
-- that range retain the original value and behavior.
local function FixedPercent(pct)
  return function() return pct end
end
local percentReaders = {}
for pct = 0, 100 do percentReaders[pct] = FixedPercent(pct) end
local function PercentFactory(pct)
  pct = floor((pct or 0) + 0.5)
  return percentReaders[pct] or FixedPercent(pct)
end

--- Name, health and power text are one layer chip. Blanking the strings rather
--- than hiding them keeps the runtime's own show/hide state untouched, so the
--- chip going back on restores exactly the slots the settings ask for.
local PREVIEW_TEXT_REGIONS = {
  "nameText", "hpTextLeft", "hpTextCenter", "hpTextRight",
  "powerTextLeft", "powerTextCenter", "powerTextRight",
}

local function ClearPreviewTexts(frame)
  local rt = frame._msufTextRuntime
  if rt and (rt.previewCaptions or rt.powerLabels) then rt.sampleLabelsHidden = true end
  -- Use the runtime writer so its cached glyph value agrees with the region.
  -- Clearing only the native text would make an unchanged sample skip repaint.
  for i = 1, #PREVIEW_TEXT_REGIONS do MSUF.UFText.SetTextCached(frame[PREVIEW_TEXT_REGIONS[i]], "") end
  -- The older shortening dots are a region of their own; the next name brings them back.
  local dots = frame._msufNameDotsFS
  if dots and dots._msufShown then MSUF.UFText.SetShownCached(dots, false) end
end

local function ApplyPreviewText(frame, hp, hpMax, power, powerMax, class, absorb, isolated)
  local text = MSUF and MSUF.UFText
  local rt = frame and frame._msufTextRuntime
  if not (text and rt and text.UpdateTextSlots) then return end

  if rt.sampleLabelsHidden or rt.powerLabels then
    local sample = isolated and isolated.sample
    text.PaintSampleLabels(frame, rt, sample and sample.powerType or 0, sample and sample.powerToken)
  end
  rt.healthMissing = max(0, (hpMax or 0) - (hp or 0))
  -- A scene sample carries the absorb amount its absorb text and combined health text show (the live frame asks
  -- the unit for it); nil clears the previous one.
  if isolated then
    rt.healthAbsorb = absorb
  end
  text.UpdateTextSlots(rt.healthSlots, rt.healthSlotCount, hp, hpMax, frame.MSUFUnitKey or "player",
    PercentFactory((hp / max(hpMax, 1)) * 100), rt.healthNeedsPercent, rt)
  if isolated and absorb ~= nil and (rt.healthAbsorbSlotCount or 0) > 0 then
    text.UpdateTextSlots(rt.healthAbsorbSlots, rt.healthAbsorbSlotCount, nil, nil, frame.MSUFUnitKey or "player", nil, false, rt)
  end
  if rt.healthColorByClass and isolated and isolated.choiceProfile then
    text.SetSampleHealthTextColor(frame, rt, hp, hpMax, isolated.choiceProfile, class)
  elseif rt.healthColorByClass == true and text.SetHealthTextColor then
    local r, g, b = ClassColor(class)
    text.SetHealthTextColor(frame, rt, r, g, b, rt.healthTextAlpha or rt.textColorA or 1)
  elseif rt.healthColorByHealth == true and text.UpdateHealthTextColor then
    if isolated and text.SetSampleHealthTextColor then
      text.SetSampleHealthTextColor(frame, rt, hp, hpMax)
    else
      text.UpdateHealthTextColor(frame, rt, frame.MSUFUnitKey, hp, hpMax)
    end
  end

  text.UpdateTextSlots(rt.powerSlots, rt.powerSlotCount, power, powerMax, frame.MSUFUnitKey or "player", PercentFactory((power / max(powerMax, 1)) * 100),
      rt.powerNeedsPercent, rt)
  if rt.powerColorByType == true and ((rt.powerSlotCount or 0) > 0 or rt.powerLabels or rt.powerHasCustom) then
    local r, g, b = PreviewPowerTextColor(frame, isolated, class, isolated and isolated.sample)
    text.SetPowerTextColor(frame, r, g, b, rt.textColorA or 1)
  end
end

local function ApplyRoleIcon(frame, role)
  local status, runtime = frame.MSUFSpec and frame.MSUFSpec.status, MSUF.UFStatusRuntime
  SetShown(frame.roleIcon, status and runtime.RoleVisible(status.role, role)
    and runtime.PaintIconSample(frame.roleIcon, status.role, status, "role", role))
end

--- Every region this seeds belongs to the Status layer, so one gate at the top
--- is the whole chip: hiding them all is exactly what ClearPreviewData does,
--- except that ClearPreviewData keeps the combat-state icon (keepCombatIcon),
--- the one status chip only the layer gate hides. Kept inline: preview
--- repaints run per animation tick.
local function HidePreviewStatus(frame, keepCombatIcon)
  SetShown(frame.roleIcon, false)
  SetShown(frame.leaderIcon, false)
  SetShown(frame.assistIcon, false)
  SetShown(frame.raidIcon, false)
  SetShown(frame.readyCheckIcon, false)
  SetShown(frame.resurrectIcon or frame.incomingResIndicatorIcon, false)
  SetShown(frame.pvpIcon or frame.pvpIndicatorIcon, false)
  SetShown(frame.phaseIcon, false)
  MSUF.UFStatusRuntime.PaintLayerStatus(frame, frame.MSUFSpec and frame.MSUFSpec.status, false)
  SetShown(frame.raidGroupNameText, false)
  SetShown(frame.levelText, false)
  if not keepCombatIcon then SetShown(frame.combatStateIndicatorIcon, false) end
  SetShown(frame.statusIndicatorText, false)
  SetShown(frame.statusAFKTimerText, false)
end

local function StatusOn(status, key)
  local cfg = status and status[key]
  return cfg ~= nil and cfg.enabled == true
end

local function PaintConfiguredStatusIcon(region, status, key, kind, variant, sampleShown)
  local runtime = MSUF.UFStatusRuntime
  if region and sampleShown and StatusOn(status, key) and runtime and runtime.PaintIconSample then
    runtime.PaintIconSample(region, status[key], status, kind, variant)
    region:Show()
  else
    SetShown(region, false)
  end
end

local function ApplyPreviewStatus(frame, index, role, scene, sample)
  local regions = sample and sample.statusRegions
  if regions then
    local status, runtime = frame.MSUFSpec.status, MSUF.UFStatusRuntime
    MSUF.UF.elements.StatusIndicators.SceneApply(frame, frame.MSUFSpec)
    runtime.PaintSampleIdentityTexts(frame, status, sample)
    runtime.PaintSampleIndicators(frame, status, sample)
    runtime.PaintSceneStatus(frame, status, sample.statusSelection, sample)
    local statusLayerOn = PreviewLayerOn("status", scene)
    local fgAlpha = frame._msufAlphaLastFG or 1
    for i = 1, #regions do
      local row = regions[i]
      local region = frame[row.field]
      if region then
        if row.field == "layerStatusText" then
          runtime.PaintLayerStatus(frame, status, row.shown == true and statusLayerOn, false)
        else
          if row.text ~= nil then
            region:SetText(row.text)
          elseif row.texture then
            region:SetTexture(row.texture)
            region:SetTexCoord(row.l or 0, row.r or 1, row.t or 0, row.b or 1)
          end
          local wantShown = row.shown == true and statusLayerOn
          if region:IsShown() ~= wantShown then region:SetShown(wantShown) end
        end
        region:SetAlpha((region._msufStatusAlpha or 1) * fgAlpha)
      end
    end
    return
  end
  if not PreviewLayerOn("status", scene) then
    HidePreviewStatus(frame)
    return
  end
  ApplyRoleIcon(frame, role)
  -- A switched-off icon keeps its texture on the pooled frame, so the setting decides, not the texture.
  local status = frame.MSUFSpec and frame.MSUFSpec.status
  PaintConfiguredStatusIcon(frame.leaderIcon, status, "leader", "leader", nil, index == 1)
  PaintConfiguredStatusIcon(frame.assistIcon, status, "assist", "assist", nil, index == 2)
  PaintConfiguredStatusIcon(frame.raidIcon, status, "raidMarker", "raidMarker", 1, index == 1)
  PaintConfiguredStatusIcon(frame.readyCheckIcon, status, "readyCheck", "readyCheck", "ready", index == 1 or index == 3)
  PaintConfiguredStatusIcon(frame.resurrectIcon or frame.incomingResIndicatorIcon,
    status, "incomingRes", "incomingRes", "resurrect", index == 3)
  PaintConfiguredStatusIcon(frame.pvpIcon or frame.pvpIndicatorIcon, status, "pvp", "pvp", "Alliance", index == 2)
  PaintConfiguredStatusIcon(frame.phaseIcon, status, "phase", "phase", "phase", index == 4)
  if frame.layerStatusText then
    MSUF.UFStatusRuntime.PaintLayerStatus(frame, frame.MSUFSpec.status, index == 4, false)
  end
  --- The compiled status always carries a raidGroup table, so gate on its
  --- enabled flag: testing the table alone kept a stale number on screen after
  --- the setting was switched off.
  local raidGroupCfg = frame.MSUFSpec and frame.MSUFSpec.status and frame.MSUFSpec.status.raidGroup
  if frame.raidGroupNameText and raidGroupCfg and raidGroupCfg.enabled == true then
    frame.raidGroupNameText:SetText(RaidGroupPreviewText(raidGroupCfg.style, PreviewSubgroup(index)))
    frame.raidGroupNameText:Show()
  else
    SetShown(frame.raidGroupNameText, false)
  end
  --- Preview members are friendly, so a graded level text sits in the standard
  --- band - the same color a real party member gets.
  local levelCfg = frame.MSUFSpec and frame.MSUFSpec.status and frame.MSUFSpec.status.level
  if frame.levelText and levelCfg and levelCfg.enabled == true then
    local playerLevel = (not scene or (scene.default and not scene.hidePlayer)) and UnitLevel and tonumber(UnitLevel("player")) or nil
    frame.levelText:SetText(tostring(playerLevel and playerLevel > 0 and playerLevel or 80))
    local statusRuntime = MSUF.UFStatusRuntime
    if levelCfg.difficultyColor == true and statusRuntime and statusRuntime.ApplyLevelDifficultyColor then
      statusRuntime.ApplyLevelDifficultyColor(frame.levelText, frame, nil, nil, levelCfg, 3)
    end
    frame.levelText:Show()
    if statusRuntime and statusRuntime.SetForeverLevelBadgeShown then
      statusRuntime.SetForeverLevelBadgeShown(frame, levelCfg.foreverBadge == true)
    end
  else
    SetShown(frame.levelText, false)
    local statusRuntime = MSUF.UFStatusRuntime
    if statusRuntime and statusRuntime.SetForeverLevelBadgeShown then
      statusRuntime.SetForeverLevelBadgeShown(frame, false)
    end
  end
  SetShown(frame.combatStateIndicatorIcon, false)
  SetShown(frame.statusIndicatorText, false)
  SetShown(frame.statusAFKTimerText, false)
end

--- Sample heal prediction, absorb and heal-absorb bars of a scene frame (fractions of the health bar). The
--- prediction element paints them from the compiled prediction settings, like a live frame, without a unit.
local function ApplyScenePrediction(frame, sample, hpPct, animState)
  local prediction = MSUF.UF.ApplyPredictionPreview
  if not prediction then return end
  local heal, absorb = sample and sample.healPct, sample and sample.absorbPct
  if animState then
    heal = max(0.01, min(0.24, tonumber(animState.healPct) or heal or 0.12))
    absorb = max(0.01, min(0.24, tonumber(animState.absorbPct) or absorb or 0.08))
  end
  prediction(frame, hpPct * 100, heal and heal * 100, absorb and absorb * 100, sample and sample.healAbsorbPct and sample.healAbsorbPct * 100)
end

-- Both health bars follow the same synthetic sample and interpolation.
local function PaintPreviewHealth(frame, hp, hpMax, animState, class, hpPct, isolatedScene)
  local bar = frame.hpBar or frame.Health or frame.health
  local health = MSUF.UF.elements.Health
  if isolatedScene then
    local animate = animState ~= nil and bar._msufDirectValuePlain == true
    bar:SetMinMaxValues(0, hpMax)
    if not animState then bar._msufDirectValuePlain = nil end
    MSUF.UFBarTextCommon.SetBarValuePlain(bar, hp, animate)
    MSUF.UFBarTextCommon.SetFillColor(bar, PreviewHealthColor(frame, class, hpPct))
    bar:Show()
    health.PaintSampleBackgroundValue(frame, hp / hpMax, animate)
    health.PaintSampleBackground(frame, hp / hpMax)
  else
    SetBar(bar, hp, hpMax, true, PreviewHealthColor(frame, class, hpPct))
    health.PaintSampleBackgroundValue(frame, hp / hpMax, true)
  end
end

local function SetPreviewClass(frame, class, sample)
  local classPinned = sample and sample.class and frame._msufPortraitSampleClass ~= class
  if classPinned then frame._msufPortraitSampleClass = class end
  if frame._msufGFPreviewClass ~= class then
    frame._msufGFPreviewClass = class
    if frame._msufBorderRuntimeClassColor then MSUF.UF.elements.Borders.RefreshClassColor(frame) end
  end
  return classPinned
end

local function PaintSampleAuras(frame, kind, index, scene, sample, animation)
  if not GF.PreviewFrameAuras then return end
  GF.PreviewFrameAuras(frame, kind, index, nil, nil, scene, sample)
  -- Until the first expiry, the initial aura paint already has the correct layout.
  local elapsed = animation and animation.elapsed
  if elapsed and elapsed >= PREVIEW_REFLOW_EXPIRY and GF.AnimateUnitFrameAuras then
    GF.AnimateUnitFrameAuras(frame, elapsed)
  end
end

local function PaintScenePortrait(frame, isolatedScene, sample, classPinned)
  local portrait = MSUF.UF.elements and MSUF.UF.elements.Portrait
  local art = sample and sample.portrait
  if (classPinned or art or frame._msufSamplePortraitArt) and portrait and portrait.SceneApply then
    frame._msufSamplePortraitArt = art and art.texture
    local spec = frame.MSUFSpec
    if art then
      isolatedScene.portraitSpecMeta.__index, isolatedScene.portraitConfigMeta.__index = spec, spec.portrait
      spec = isolatedScene.portraitSampleSpec
      local p = spec.portrait
      local configuredRender = frame.MSUFSpec.portrait and frame.MSUFSpec.portrait.render
      if sample.player == false and not art.texture then
        -- A 3D sample without a unit would bind the hidden player.
        p.render = "CLASS"
      elseif configuredRender == "3D" and not (art.castSpellIcon and art.texture) then
        p.render = "3D"
      else
        p.render = art.texture and "2D" or nil
      end
      p.texL, p.texR, p.texT, p.texB = art.l, art.r, art.t, art.b
      local classArt = p.render == "CLASS"
      p.panOffsetX, p.panOffsetY = classArt and 0 or nil, classArt and 0 or nil
    end
    portrait.SceneApply(frame, spec)
  end
  if art and frame.MSUFPortraitHolder then
    frame.MSUFPortraitHolder:SetShown(art.shown == true and PreviewLayerOn("portrait", isolatedScene))
  end
end

local function ApplyPreviewData(frame, slot, kind, scene, building)
  if InCombat() or not frame or not frame.MSUFSpec then return false end
  kind = NormalizeKind(kind) or "party"
  local isolatedScene = scene and not scene.default and scene
  local owner = isolatedScene and isolatedScene.root
  local elapsed = owner and owner.animating and owner.elapsed
  -- The member this frame shows was chosen when the frame was prepared for its slot (PreviewMember).
  local index = frame._msufGFPreviewIndex or slot
  -- A scene can pin one sample (name, class, fractions) for all its rows; see Scene:SetSample.
  local sample = isolatedScene and isolatedScene.sample
  local class = sample and sample.class or PREVIEW_CLASSES[((index - 1) % #PREVIEW_CLASSES) + 1]
  local role = PREVIEW_ROLES[((index - 1) % #PREVIEW_ROLES) + 1]
  -- An isolated scene never asks the client who the player is: every index draws its sample name.
  local playerName
  if index == 1 and not isolatedScene then
    playerName = scene and scene.hidePlayer and "Valeera" or (UnitName and UnitName("player"))
  end
  -- Preview identities are synthetic; an unreadable player name uses the same
  -- sample as an unavailable name, before shortening or caching it.
  if issecretvalue(playerName) then playerName = nil end
  local name = sample and sample.name or (index == 1 and playerName) or PREVIEW_NAMES[((index - 1) % #PREVIEW_NAMES) + 1]
  frame._msufGFPreviewActive = true
  frame._msufGFPreviewIndex = index
  frame._msufGFPreviewRole = role
  frame._msufGFIsPreviewFrame = true
  frame._msufIsGroupFrame = true
  frame._msufGFKind = kind
  -- A composite owner can finish its sample against this frame's applied
  -- spec before a first paint. No such setup runs on animation ticks.
  if isolatedScene and isolatedScene.prepareSample then isolatedScene.prepareSample(frame, isolatedScene) end
  local classPinned = SetPreviewClass(frame, class, sample)
  -- The player toggle can reuse an already applied spec. Only the changed
  -- portrait needs repainting when the rest of the button is still current.
  if scene and scene.default and frame._msufPeerPortraitClass ~= frame._msufPortraitSampleClass
    and frame.MSUFSpec.portrait and frame.MSUFSpec.portrait.enabled then
    MSUF.UF.elements.Portrait.Apply(frame, frame.MSUFSpec)
  end

  local textLayerOn = PreviewLayerOn("text", scene)
  local showPreviewName = frame.nameText and frame.nameText:IsShown() and textLayerOn
  -- Keep the fake identity authoritative when a settings refresh applies the
  -- player-backed dummy outside Edit Mode.
  frame._msufPreviewNameText = (showPreviewName or isolatedScene) and (name or "Preview") or nil
  if showPreviewName then
    -- The engine paints the sample name: UTF-8 aware legacy shortening, or the
    -- full name inside the layout's clip window, exactly like a live frame.
    local profile = isolatedScene and isolatedScene.choiceProfile
    if isolatedScene then
      MSUF.UFText.PaintSampleName(frame, name or "Preview", profile, class)
    else
      MSUF.UFText.UpdateName(frame, "MSUF_PREVIEW_NAME", frame.MSUFUnitKey)
    end
    if not profile then
      local r, g, b = PreviewNameColor(kind, class)
      local a = GF.ResolveFontTextAlpha and GF.ResolveFontTextAlpha(kind) or 1
      MSUF.UFText.SetNameTextColor(frame, r, g, b, a)
      frame.nameText:Show()
    end
  end

  local hpPct = sample and sample.hpPct or min(0.95, 0.34 + (((index * 13) % 55) * 0.01))
  local animState
  if isolatedScene then
    -- The scene's own clock, not the shared preview animation: scenes animate only while their owner hands one over.
    if elapsed then
      local health = frame.MSUFSpec.health
      animState = Animation.BuildFrameState(frame, index, kind, frame._msufGFPreviewAnimState or {},
        elapsed, health.stepped == true, frame.MSUFSpec.power.chunked == true)
    end
  elseif PreviewAnimationActive() then
    animState = GetPreviewAnimationFrameState(frame, index, kind, frame._msufGFPreviewAnimState or {})
  end
  if animState then
    frame._msufGFPreviewAnimState = animState
    hpPct = min(0.98, max(0.02, tonumber(animState.hpPct) or hpPct))
  end
  local hpMax = sample and sample.hpMax or 100
  local hp = floor(hpPct * hpMax + 0.5)
  PaintPreviewHealth(frame, hp, hpMax, animState, class, hpPct, isolatedScene)

  local powerMax = sample and sample.powerMax or 100
  local power = sample and sample.powerPct and floor(sample.powerPct * powerMax + 0.5) or min(powerMax, 35 + ((index * 11) % 55))
  if animState then
    power = min(powerMax, max(0, floor((tonumber(animState.powerPct) or (power / powerMax)) * powerMax + 0.5)))
  end
  local powerBar = frame.targetPowerBar or frame.powerBar or frame.Power or frame.power
  -- The layer only hides the drawn bar; the health geometry keeps following the
  -- settings, so switching the chip never fakes a layout change on the dummies.
  local powerSpec = frame.MSUFSpec and frame.MSUFSpec.power
  if powerBar and powerSpec and powerSpec.enabled == true then
    if building then
      if isolatedScene then powerBar._msufGFPowerSampleClass = nil
      elseif powerSpec.mode == "class" then
        local r, g, b = ClassColor(class)
        powerBar:SetStatusBarColor(r, g, b, powerSpec.alpha or 1)
      end
    end
    if PreviewLayerOn("power", scene) then
      local color = sample and sample.powerColor
      if color then
        powerBar._msufGFPowerSampleClass = nil
        SetBar(powerBar, power, powerMax, animState ~= nil, color[1], color[2], color[3], 1, isolatedScene)
      elseif isolatedScene then
        local r, g, b
        if powerBar._msufGFPowerSampleClass ~= class then
          r, g, b = PreviewPowerColor(isolatedScene, powerSpec, class)
          powerBar._msufGFPowerSampleClass = class
        end
        SetBar(powerBar, power, powerMax, animState ~= nil, r, g, b, 1, isolatedScene)
      else
        SetBar(powerBar, power, powerMax, true)
      end
    elseif powerBar.Hide then
      powerBar:Hide()
    end
  end

  if textLayerOn then
    ApplyPreviewText(frame, hp, hpMax, power, powerMax, class, sample and sample.absorb, isolatedScene)
  else
    ClearPreviewTexts(frame)
  end
  -- A scene frame skips the spec apply's live updates, so the elements whose update paints a preview sample (and
  -- reads no unit for a preview frame) run here.
  if isolatedScene then
    if sample then
      ApplyScenePrediction(frame, sample, hpPct, animState)
      local tempMax = MSUF.UF.elements and MSUF.UF.elements.TempMaxHealth
      if tempMax and tempMax.ApplySample then tempMax.ApplySample(frame, sample.tempMaxPct) end
    end
    if isolatedScene.bodyOnly then
      -- The owner draws the portrait, icons, auras and indicators (its handles) over this body.
      SetShown(frame.MSUFPortraitHolder, false)
      frame:Show()
      return true
    end
    PaintScenePortrait(frame, isolatedScene, sample, classPinned)
    local threat = MSUF.UF.elements and MSUF.UF.elements.ThreatIndicator
    if threat and threat.Update then threat.Update(frame, "MSUF_PREVIEW") end
  end
  ApplyPreviewStatus(frame, index, role, scene, sample)
  if animState and not (sample and sample.statusRegions) and frame.combatStateIndicatorIcon and PreviewLayerOn("status", scene) then
    if frame.combatStateIndicatorIcon.SetAlpha then frame.combatStateIndicatorIcon:SetAlpha(0.55 + ((animState.pulse or 0) * 0.45)) end
    frame.combatStateIndicatorIcon:Show()
  end
  if GF.PreviewSpellIndicators then GF.PreviewSpellIndicators(frame, kind, nil, nil, scene, sample) end
  PaintSampleAuras(frame, kind, index, scene, sample, animState)
  frame:Show()
  return true
end
local function ClearPreviewData(frame)
  if not frame then return end
  frame._msufGFPreviewActive = nil
  frame._msufGFPreviewIndex = nil
  frame._msufPreviewNameText = nil
  ClearPreviewTexts(frame)
  HidePreviewStatus(frame, true)
  if GF.HideSpellIndicators then GF.HideSpellIndicators(frame) end
  if GF.HideFrameAuras then GF.HideFrameAuras(frame) end
end

GF.PreviewSamples = {
  PREVIEW_CLASSES = PREVIEW_CLASSES,
  PREVIEW_NAMES = PREVIEW_NAMES,
  PreviewMember = PreviewMember,
  ApplyPreviewData = ApplyPreviewData,
  ClearPreviewData = ClearPreviewData,
}
