local _, MSUF = ...

local ExportPublic = MSUF.ExportPublic

local GF = MSUF.GF or {}
MSUF.GF = GF
local UF = MSUF.UF
local Metadata = GF.Metadata or {}
local bars = MSUF.UFBarTextCommon

local CreateFrame = CreateFrame
local C_Timer = C_Timer
local InCombatLockdown = InCombatLockdown
local IsInRaid = IsInRaid
local IS_MAINLINE = MSUF.Client.IsRetail == true
local pairs = pairs
local tonumber = tonumber
local tostring = tostring
local type = type

local eventFrame
local runtimeObservers = {}
local dirtyApplyMaskCache = {}

local function InCombat()
  return GF._raidRosterCombatActive or InCombatLockdown()
end

local function IsOpenWorldRosterLocation()
  local inInstance, instanceType = IsInInstance()
  return inInstance == false and instanceType == "none"
end

local function SyncCombatState(inCombat)
  ExportPublic("MSUF_InCombat", inCombat)
  -- Resurrection color recovery follows combat state in every location.
  bars.SetGroupRezzOutOfCombat(not inCombat)
end

local IsUnitToken = UF and UF.IsUnitToken

local function Conf(kind)
  return GF.GetConf and GF.GetConf(kind) or nil
end

-- Header layout is an out-of-combat cold path. A base spec of another roster size
-- must go before SetupHeader scans its existing SecureGroupHeader children.
local function SetupLiveHeader(key, kind, liveRoster)
  GF.EnsureDB()
  GF.DropOutgrownSpec(kind)
  return GF.SetupHeader(key, kind, liveRoster)
end

local function RefreshRosterStateFrame(frame, _, kind, reason, refreshOverlay)
  if frame._msufGFIsPreviewFrame or (kind ~= "party" and kind ~= "raid" and kind ~= "mythicraid") then return false end
  -- OOC header scans already compile the binding. Frozen combat slots need
  -- current power-role ownership before the lifecycle consumes their spec.
  if refreshOverlay then GF.RefreshFrameRoleOverlay(frame) end
  local refresh = UF and UF.RefreshGroupFrameState
  local did = refresh(frame, reason) == true or false
  -- A roster slot can acquire another player without changing its unit token.
  -- Repaint from the current unit; no readable GUID is required.
  local active = frame._msufActiveElements
  local elements = did and UF.elements
  local health = elements and elements.Health
  if health and active and active.Health == true then health.UpdateIdentityBackground(frame) end
  return did
end

local function RefreshOpenWorldRosterStateFrame(frame, unit, kind, reason, refreshOverlay)
  if frame._msufCoreVisible == false and not frame._msufGFIsPreviewFrame and not GF.IsPriorityFrame(frame) then
    UF.ReconcileGroupFrameShow(frame)
  end
  return RefreshRosterStateFrame(frame, unit, kind, reason, refreshOverlay)
end

local function RefreshVisibleRosterState(reason)
  local refresh = GF._openWorldCombatRoster and RefreshOpenWorldRosterStateFrame or RefreshRosterStateFrame
  local did = GF.ForEachFrame(refresh, false, reason, InCombat())
  GF.RefreshHoveredTooltip()
  return did
end

--- The settled roster repaints as an identity change, not as the raw event:
--- the group status runtime maps GROUP_ROSTER_UPDATE to leader/raid group only,
--- and range fade, power type and the indicators reseed only on this reason. A
--- slot that kept its token for another occupant, or read a disconnect while
--- the roster was in flux, otherwise kept OFFLINE/DEAD/AFK from that read.
local ROSTER_IDENTITY_REASON = "MSUF_GF_UNIT_IDENTITY"

local function RefreshAggroStateFrame(frame, unit, _, event)
  local active = frame._msufActiveElements
  if not (active and unit) then return end
  local border = active.Borders and frame._msufBorderRuntimeCfg
  local corners = active.GroupCornerIndicators and frame._msufGFCornerPreparedCfg
  local borderMode = border and border.aggro == true and frame._msufBorderRuntimeAggroMode or nil
  local cornerMode = corners and corners.needsThreat == true and corners.runtimeAggroMode or nil
  if not (borderMode or cornerMode) then return end

  local borderThreat, cornerThreat = MSUF.UFVisuals.ResolveGroupAggroPair(frame, unit, borderMode, cornerMode)
  if borderMode then UF.elements.Borders.UpdateGroupThreat(frame, event, unit, borderThreat) end
  if cornerMode then UF.elements.GroupCornerIndicators.UpdateGroupThreat(frame, event, unit, cornerThreat) end
end

local function RoleFilteredAggroMode(mode)
  mode = tostring(mode or "ALL"):upper()
  if mode == "TANK_ONLY" then mode = "TANK"
  elseif mode == "HEALER_ONLY" then mode = "HEALER" end
  return mode == "TANK" or mode == "HEALER" or mode == "NON_TANK"
end

local function RefreshRoleStateFrame(frame, _, _, reason)
  if not frame then return false end
  reason = reason or "PLAYER_ROLES_ASSIGNED"
  local did = false

  local update = frame._msufUpdateGroupStatusState
  if type(update) == "function" then
    update(frame, reason, frame.MSUFUnitKey)
    did = true
  end

  -- Role-filtered aggro visuals depend on UnitGroupRolesAssigned in addition
  -- to threat. A role change does not guarantee a follow-up threat event, so
  -- refresh just those enabled visual owners on this existing cold path.
  local active = frame._msufActiveElements
  local spec = frame.MSUFSpec
  local elements = UF and UF.elements
  if active and spec and elements then
    local borderCfg = spec.border
    local borders = active.Borders == true and elements.Borders or nil
    if borders and type(borders.Update) == "function"
      and borderCfg and borderCfg.aggro == true
      and RoleFilteredAggroMode(borderCfg.aggroMode) then
      borders.Update(frame, reason, frame.MSUFUnitKey)
      did = true
    end

    local cornerCfg = spec.cornerIndicators
    local corners = active.GroupCornerIndicators == true and elements.GroupCornerIndicators or nil
    if corners and type(corners.Update) == "function"
      and cornerCfg and cornerCfg.enabled == true and cornerCfg.needsThreat == true
      and RoleFilteredAggroMode(cornerCfg.aggroMode) then
      corners.Update(frame, reason, frame.MSUFUnitKey)
      did = true
    end
  end

  return did
end

-- SecureGroupHeader may rescan an unchanged child without reapplying its spec.
-- Role assignments are an OOC cold-path concern, so explicitly catch those
-- reused live frames up after header setup instead of adding role work to the
-- shared combat/lifecycle hot path.
local function RefreshVisibleRoleState(reason)

  return GF.ForEachFrame(RefreshRoleStateFrame, false, reason or "PLAYER_ROLES_ASSIGNED")
end

local function ConfEnabled(kind)
  local conf = Conf(kind)
  return conf and conf.enabled == true
end

local LiveGroupKind = GF.GetLiveGroupKind

local function ArenaPartyContext()
  return GF.IsArenaPartyContext() == true
end

local function ArenaPartyHeaderActive()
  return ArenaPartyContext() and ConfEnabled("party")
end

-- PVP_MATCH_STATE_CHANGED is Retail-only; Classic arena clients reject the
-- registration. The client model is initialized before the group runtime.
local function MatchStateEventSupported()
  local client = MSUF.Client
  return client.SupportsEvent("PVP_MATCH_STATE_CHANGED") == true
end

-- The sort can still need names while the header temporarily uses native ordering.
local function PartyNameListActive()
  local header = GF.headers.party
  return header and header._msufWatchPartyNames == true
end

local function PriorityNameRefreshActive()
  local kind = GF.GetPriorityBaseKind() or nil
  if not kind then kind = LiveGroupKind() end
  return kind ~= nil and ConfEnabled(kind)
    and GF.PriorityFramesConfigured() == true
end

local function AnyGroupFrameEnabled()
  return GF.AnyMSUFGroupFrameEnabled() == true
end

--- UNIT_NAME_UPDATE has no unit filter (RegisterUnitEvent takes two units), and
--- nameplates raise it all the time. Only these tokens can change a party
--- nameList or a Priority Frames pin; RuntimeOnEvent drops every other unit
--- after one lookup, before any config is read.
local NAME_LIST_UNITS = { player = true }
for i = 1, 4 do NAME_LIST_UNITS["party" .. i] = true end
for i = 1, 40 do NAME_LIST_UNITS["raid" .. i] = true end

local RUNTIME_EVENTS = {
  "PLAYER_LOGIN",
  "PLAYER_ENTERING_WORLD",
  "GROUP_ROSTER_UPDATE",
  "PLAYER_ROLES_ASSIGNED",
  "ROLE_CHANGED_INFORM",
  "PLAYER_DIFFICULTY_CHANGED",
  "ZONE_CHANGED_NEW_AREA",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
}
if IS_MAINLINE then RUNTIME_EVENTS[#RUNTIME_EVENTS + 1] = "PLAYER_LEAVING_WORLD" end

-- Walking onto or off a plot changes C_Housing.IsInsideHouseOrPlot without a
-- zone change; Blizzard_HousingControls follows these two events for it.
-- Registered only while a scope has Hide in Housing on, where the API exists
-- and the client knows the event.
local HOUSING_EVENTS = { "HOUSE_PLOT_ENTERED", "HOUSE_PLOT_EXITED" }
local housingHidden = { party = false, raid = false }
local housingEventsOn, sceneEventsOn = false, false
local runtimeEventState = {}

--- Group Layout "Hide in Housing" (per scope, off by default): while the player
--- is inside a house or on a plot it retires everything that scope's settings
--- draw: the block, its group border, the Priority Frames that take their
--- settings from it, and its extra blocks (MSUF_GroupFrames_Additional.lua).
--- Blizzard's UI reads IsInsideHouseOrPlot on the Mainline-family clients
--- (Blizzard_Game/Mainline/EventImplementation.lua); the Classic API docs list
--- it too, so the read is feature-detected and a client without it hides nothing.
local function HiddenInHousing(kind)
  local conf = Conf(kind)
  if not (conf and conf.hideInHousing == true) then return false end
  local housing = C_Housing
  local inside = housing and housing.IsInsideHouseOrPlot
  return inside ~= nil and inside() == true
end
GF.HiddenInHousing = HiddenInHousing

local function HiddenByEnvironment(kind)
  if HiddenInHousing(kind) then return true end
  local conf = Conf(kind)
  local scene, types = C_ClientScene, Enum and Enum.ClientSceneType
  if not (conf and conf.hideInClientScene ~= false and scene and scene.IsSceneTypeActive and types and types.MinigameSceneType) then
    return false
  end
  -- Same state as Blizzard_ClientSceneVisManager on upstream/live.
  return scene.IsSceneTypeActive(types.MinigameSceneType) == true
end
GF.HiddenByEnvironment = HiddenByEnvironment

local function SceneEventsWanted()
  local scene, types = C_ClientScene, Enum and Enum.ClientSceneType
  if not (scene and scene.IsSceneTypeActive and types and types.MinigameSceneType and AnyGroupFrameEnabled()) then return false end
  local party, raid, mythic = Conf("party"), Conf("raid"), Conf("mythicraid")
  return (party and party.hideInClientScene ~= false) or (raid and raid.hideInClientScene ~= false)
    or (mythic and mythic.hideInClientScene ~= false) or false
end

local function HousingEventsWanted()
  local housing = C_Housing
  if not (housing and housing.IsInsideHouseOrPlot and AnyGroupFrameEnabled()) then return false end
  local party, raid, mythic = Conf("party"), Conf("raid"), Conf("mythicraid")
  return (party and party.hideInHousing == true) or (raid and raid.hideInHousing == true)
    or (mythic and mythic.hideInHousing == true) or false
end

local function SetNameEvents(enabled)
  if runtimeEventState.nameEvents == enabled then return end
  runtimeEventState.nameEvents = enabled
  if enabled then
    eventFrame:RegisterEvent("UNIT_NAME_UPDATE")
  else
    eventFrame:UnregisterEvent("UNIT_NAME_UPDATE")
  end
end

-- Default previews can be the only reason to listen for combat entry.
function GF.SetDefaultPreviewCombatEvent(active)
  if runtimeEventState.enabled ~= false or runtimeEventState.regenOnly then return end
  if active then
    eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
  else
    eventFrame:UnregisterEvent("PLAYER_REGEN_DISABLED")
  end
end

local function SetRuntimeEventsEnabled(enabled, regenOnly)
  if not eventFrame then return end
  enabled, regenOnly = enabled == true, regenOnly == true
  local active = enabled and not regenOnly
  local matchEvents = active and ArenaPartyHeaderActive() and MatchStateEventSupported() or false
  local nameEvents = active and (PriorityNameRefreshActive() or (PartyNameListActive() and not InCombat())) or false
  local client = MSUF.Client
  local sceneEvents = active and client and client.SupportsEvent and SceneEventsWanted() or false
  local housingEvents = active and client and client.SupportsEvent and HousingEventsWanted() or false
  local state = runtimeEventState
  if state.enabled == enabled and state.regenOnly == regenOnly
    and state.matchEvents == matchEvents and sceneEventsOn == sceneEvents and housingEventsOn == housingEvents then
    SetNameEvents(nameEvents)
    return
  end
  -- Disabled frames may have missed a combat transition.
  if active and (not state.enabled or state.regenOnly) then
    SyncCombatState(InCombat() == true)
  elseif not active then
    bars.SetGroupRezzOutOfCombat(false)
  end
  state.enabled, state.regenOnly = enabled, regenOnly
  state.matchEvents = matchEvents
  sceneEventsOn, housingEventsOn = sceneEvents, housingEvents
  if eventFrame.UnregisterAllEvents then
    eventFrame:UnregisterAllEvents()
    state.nameEvents = false
  elseif eventFrame.UnregisterEvent then
    for i = 1, #RUNTIME_EVENTS do eventFrame:UnregisterEvent(RUNTIME_EVENTS[i]) end
  end
  SetNameEvents(nameEvents)
  if regenOnly then
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  if not enabled then
    if GF._previewActive and next(GF._previewActive) and not MSUF.Lifecycle.SystemOff("groupframes") then
      GF.SetDefaultPreviewCombatEvent(true)
    end
    return
  end
  for i = 1, #RUNTIME_EVENTS do
    eventFrame:RegisterEvent(RUNTIME_EVENTS[i])
  end
  -- Match-state transitions are the authoritative extra boundary for Arena
  -- round/team swaps. Never subscribe in PvE or on clients that lack the event.
  if matchEvents then
    eventFrame:RegisterEvent("PVP_MATCH_STATE_CHANGED")
  end
  if sceneEvents then
    if client.SupportsEvent("CLIENT_SCENE_OPENED") then eventFrame:RegisterEvent("CLIENT_SCENE_OPENED") end
    if client.SupportsEvent("CLIENT_SCENE_CLOSED") then eventFrame:RegisterEvent("CLIENT_SCENE_CLOSED") end
  end
  if housingEvents then
    for i = 1, #HOUSING_EVENTS do
      if client.SupportsEvent(HOUSING_EVENTS[i]) then eventFrame:RegisterEvent(HOUSING_EVENTS[i]) end
    end
  end
end

local SUPPORTS_MYTHIC_RAID = MSUF.Client.SupportsGroupKind("mythicraid")
local function SoloRaidLayout()
  local raid = Conf("raid")
  if SUPPORTS_MYTHIC_RAID and not (raid and raid.enabled and raid.showSolo) then
    local mythic = Conf("mythicraid")
    if mythic and mythic.enabled and mythic.showSolo then return "mythicraid", mythic end
  end
  return "raid", raid
end

local function WantsSoloPlayer(conf)
  return conf and conf.enabled == true and conf.showSolo == true and conf.showPlayer ~= false
end

-- Party can show the player's separate target even with the player frame hidden.
function GF.GetSoloAdditionalGroups()
  local party = Conf("party")
  if party.enabled == true and party.showSolo == true and not HiddenByEnvironment("party") then
    return "party", party, true
  end
  local kind, raid = SoloRaidLayout()
  if WantsSoloPlayer(raid) and not HiddenByEnvironment(kind) then return kind, raid, true end
  return "party", party, false
end

local function LiveRaidKind()
  if not SUPPORTS_MYTHIC_RAID then return "raid" end
  local kind = GF.GetLiveRaidKind and GF.GetLiveRaidKind() or nil
  if kind == "mythicraid" then return "mythicraid" end
  if LiveGroupKind() == nil then return (SoloRaidLayout()) end
  return "raid"
end

local function WantParty()
  local conf = Conf("party")
  if not (conf and conf.enabled == true) then return false end
  local kind = LiveGroupKind()
  return GF.IsPartyGroupContext(kind, conf) or (kind == nil and conf.showSolo == true)
end

local function WantRaid()
  local kind = LiveGroupKind()
  if kind == nil then
    local _, conf = SoloRaidLayout()
    return WantsSoloPlayer(conf)
  end
  if kind ~= "raid" and kind ~= "mythicraid" then return false end
  return ConfEnabled(kind)
end

-- The Bars sample shares the same Party/Raid headers as the live layouts.
-- Ask whether runtime needs that header even while a preview is borrowing it.
function GF.WantsLiveGroupHeader(kind)
  if kind == "party" then return WantParty() end
  return WantRaid()
end

-- Edit Mode arranges one kind at a time: the raid header draws Raid or Mythic Raid. A hidden block is not there, nor is
-- the Party block of a raid subgroup that holds nobody but the player with Show player off.
function GF.WantsLiveGroupKind(kind)
  return GF.WantsLiveGroupHeader(kind) and (kind == "party" or kind == LiveRaidKind())
    and not HiddenByEnvironment(kind) and (kind ~= "party" or GF.GetLiveLayoutCount(kind) > 0)
end

local function PreviewSuppressesHeader(key)
  if MSUF_UnitEditModeActive == true then return false end
  local active = GF._previewActive
  if not active then return false end
  if key == "party" then return active.party == true end
  if key == "raid" then return active.raid == true or active.mythicraid == true end
  if key == "priority" then return active.priority == true end
  return false
end

local function LivePriorityKind()
  return GF.GetPriorityBaseKind()
end

local function WantPriorityBase(kind)
  if kind == "party" then
    return LiveGroupKind() == "party" and ConfEnabled("party")
  end
  if kind == "raid" or kind == "mythicraid" then
    return LiveGroupKind() == kind and WantRaid()
  end
  return false
end

local function RetireHeader(key)
  if GF.RetireHeader then return GF.RetireHeader(key) end
  local header = GF.headers and GF.headers[key]
  if header and header.Hide then header:Hide() end
  if GF.headers then GF.headers[key] = nil end
  return true
end

local function HeaderScope(kind)
  if kind == "party" then return "party" end
  if kind == "raid" or kind == "mythicraid" then return "raid" end
  if kind == "priority" or kind == "gf_priority" then return "priority" end
  return nil
end

local function SetupWantedPriority()
  local priorityKind = LivePriorityKind()
  local eligible = WantPriorityBase(priorityKind) and not PreviewSuppressesHeader("priority")
  local hidden = eligible and HiddenByEnvironment(priorityKind)
  if not eligible or hidden or GF.PriorityFramesConfigured() ~= true then
    GF._pendingPriorityRefresh = nil
    local retired = RetireHeader("priority")
    if retired and hidden then GF.NotifyPriorityListeners("runtime-hidden", 0) end
    return retired, true
  end
  local resolve = GF.ResolvePrioritySelection
  local setup = GF.SetupPriorityHeader
  local nameList, count = resolve()
  if not nameList or not count or count < 1 then
    GF._pendingPriorityRefresh = nil
    GF.NotifyPriorityListeners("runtime-empty", 0)
    return RetireHeader("priority"), true
  end
  local header, _, success = setup(priorityKind, nameList, count)
  if header and header.Show then header:Show() end
  success = header ~= nil and success ~= false
  GF._pendingPriorityRefresh = not success or nil
  GF.NotifyPriorityListeners("runtime", count)
  return success, success
end

local function FinishOwnershipHandoff()
  -- Group borders live on persistent, unprotected anchors rather than on the
  -- secure headers retired above. Reconcile both anchors after every scope
  -- transition so the inactive Party/Raid border cannot survive the switch.
  GF.ApplyGroupBorder()

  if GF.ApplyBlizzardGroupFrameOwnership then
    GF.ApplyBlizzardGroupFrameOwnership("lean-runtime")
  end
  return true
end

local function SetupWantedHeaders(kind, enteringCombat)
  local scope = HeaderScope(kind)
  local raidKind = LiveRaidKind()
  -- "Hide in Housing" retires a block the way a preview does. Remember what this
  -- pass decided per block: a plot boundary, or the option changing inside
  -- (RefreshVisuals), runs the visibility pass only when that changes.
  if scope ~= "raid" and scope ~= "priority" then housingHidden.party = HiddenByEnvironment("party") end
  if scope ~= "priority" then housingHidden.raid = HiddenByEnvironment(raidKind) end
  if not AnyGroupFrameEnabled() then
    -- No later roster pass can retire another scope once the driver stops.
    RetireHeader("party")
    RetireHeader("raid")
    RetireHeader("priority")
    return FinishOwnershipHandoff(), true
  end

  local success = true
  local wantParty = WantParty() and not PreviewSuppressesHeader("party") and not housingHidden.party
  local wantRaid = WantRaid() and not PreviewSuppressesHeader("raid") and not housingHidden.raid
  local updateRaid = scope ~= "party" and scope ~= "priority"
  -- Party visibility settings can add or remove the Raid layout in small raids.
  if scope == "party" and (wantRaid == true) ~= (GF.headers.raid ~= nil) then
    updateRaid = true
  end

  if scope ~= "raid" and scope ~= "priority" and wantParty then
    local header, scanHandled, scanned
    header, scanHandled, scanned = SetupLiveHeader("party", "party")
    GF.ShowHeaders("party")
    if not header or scanned == false then
      success = false
    elseif not scanHandled then
      local did
      did, scanned = GF.ScanHeader("party", "party")
      if scanned == false then success = false end
    end
  elseif scope ~= "raid" and scope ~= "priority" then
    RetireHeader("party")
  end

  if updateRaid and wantRaid then
    local header, scanHandled, scanned
    header, scanHandled, scanned = SetupLiveHeader("raid", raidKind)
    GF.ShowHeaders("raid")
    if not header or scanned == false then
      success = false
    elseif not scanHandled then
      local did
      did, scanned = GF.ScanHeader("raid", raidKind)
      if scanned == false then success = false end
    end
  elseif updateRaid then
    RetireHeader("raid")
  end

  -- Priority inherits whichever base group kind is active, so both Party and
  -- Raid scoped layout changes must update the one switching secure header.
  local _, prioritySuccess = SetupWantedPriority()
  if prioritySuccess == false then success = false end
  FinishOwnershipHandoff()
  -- The secure header has finished placing its existing and recycled slots.
  if IS_MAINLINE and not enteringCombat then
    local borders = UF.elements.Borders
    GF.ForEachFrame(borders.RefreshMovedGroup, false, borders.ScreenPixelSize())
    UF.elements.Borders.RefreshAttachedUnits()
  end
  return true, success
end

local function ApplyFrameDirty(frame, kind, mask, reason, applyMask, shapePass)
  if not (frame and kind) then return nil end
  if not IsUnitToken(frame.MSUFUnitKey) then return nil end
  local spec = GF.CompileSpec(kind, frame, frame.MSUFUnitKey)
  if not spec then return false end
  applyMask = applyMask or (GF.ApplyMaskForDirtyMask and GF.ApplyMaskForDirtyMask(mask)) or Metadata.MASK_RUNTIME
  return GF.ApplyStructureSpec(frame, spec, reason or "MSUF_GF_DIRTY", applyMask, shapePass) == true
end

local function ApplyRefreshFrame(frame, _, frameKind, kind, mask, applyMask)
  if kind and kind ~= frameKind then return nil end
  -- Edit Mode's runtime observer refreshes these samples in the preview queue.
  -- Applying the live player first would flash their health on every member.
  if frame._msufGFIsPreviewFrame and MSUF_UnitEditModeActive == true then return nil end
  -- Reused headers skip the adapter's initial shape pass. Rebind after the
  -- visual elements have set their textures, including a switch to square.
  local rounded = (applyMask == true or applyMask.Health or applyMask.Power) and MSUF.Public.RoundedUF_OnGroupFrameApplied
  local applied = ApplyFrameDirty(frame, frameKind, mask, "MSUF_GF_REFRESH_VISUALS", applyMask, rounded)
  if applied and rounded then rounded(frame, frameKind) end
  return applied
end

local MaskHas = MSUF.Require("MSUF_UF_MaskHas", "UnitFrames/Engine/Group/MSUF_UF_Group_Runtime.lua")

local function AddDirty(mask, flag)
  if not flag then return mask end
  mask = tonumber(mask) or 0
  if MaskHas(mask, flag) then return mask end
  return mask + flag
end

local function MergeDirtyMask(current, incoming)
  if not current then return incoming end
  if not incoming then return current end
  if current == true or incoming == true then return true end
  if current == GF.DIRTY_ALL or incoming == GF.DIRTY_ALL then return GF.DIRTY_ALL end
  if current == GF.DIRTY_CONFIG or incoming == GF.DIRTY_CONFIG then return GF.DIRTY_CONFIG end
  if type(current) ~= "number" or type(incoming) ~= "number" then return incoming end
  local out = current
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_VISUAL) and GF.DIRTY_VISUAL or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_FONT) and GF.DIRTY_FONT or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_COLOR) and GF.DIRTY_COLOR or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_BORDER) and GF.DIRTY_BORDER or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_GEOMETRY) and GF.DIRTY_GEOMETRY or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_LAYOUT) and GF.DIRTY_LAYOUT or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_AURAS) and GF.DIRTY_AURAS or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_UNIT_BINDING) and GF.DIRTY_UNIT_BINDING or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_CONFIG) and GF.DIRTY_CONFIG or nil)
  out = AddDirty(out, MaskHas(incoming, GF.DIRTY_AGGRO) and GF.DIRTY_AGGRO or nil)
  return out
end

local function AddElementNames(out, source)
  if type(source) ~= "table" then return false end
  local did = false
  for name in pairs(source) do
    out[name] = true
    did = true
  end
  return did
end

function GF.ApplyMaskForDirtyMask(mask)
  if mask == nil then return Metadata.MASK_RUNTIME end
  local exact = Metadata.dirtyApplyMasks and Metadata.dirtyApplyMasks[mask]
  if exact then return exact end
  if mask == GF.DIRTY_ALL or mask == GF.DIRTY_CONFIG then return true end
  if type(mask) ~= "number" then return Metadata.MASK_RUNTIME end
  if MaskHas(mask, GF.DIRTY_CONFIG) then return true end

  local cached = dirtyApplyMaskCache[mask]
  if cached then return cached end

  local out = {}
  local did = false
  if MaskHas(mask, GF.DIRTY_VISUAL) then did = AddElementNames(out, Metadata.MASK_VISUAL) or did end
  if MaskHas(mask, GF.DIRTY_FONT) then did = AddElementNames(out, Metadata.MASK_FONT) or did end
  if MaskHas(mask, GF.DIRTY_COLOR) then did = AddElementNames(out, Metadata.MASK_COLOR) or did end
  if MaskHas(mask, GF.DIRTY_BORDER) then did = AddElementNames(out, Metadata.MASK_BORDER) or did end
  if MaskHas(mask, GF.DIRTY_AGGRO) then did = AddElementNames(out, Metadata.MASK_AGGRO) or did end
  if MaskHas(mask, GF.DIRTY_AURAS) then did = AddElementNames(out, Metadata.MASK_AURAS) or did end
  if MaskHas(mask, GF.DIRTY_GEOMETRY) or MaskHas(mask, GF.DIRTY_LAYOUT) or MaskHas(mask, GF.DIRTY_UNIT_BINDING) then
    did = AddElementNames(out, Metadata.MASK_RUNTIME) or did
  end
  if not did then
    dirtyApplyMaskCache[mask] = Metadata.MASK_RUNTIME
    return Metadata.MASK_RUNTIME
  end
  -- UF.ApplySpec only reads element masks. Keep the lazily merged table private
  -- and reuse it as immutable metadata for every frame and later refresh.
  dirtyApplyMaskCache[mask] = out
  return out
end

function GF.RegisterRuntimeObserver(owner, callback)
  if type(owner) ~= "string" or owner == "" or type(callback) ~= "function" then return false end
  runtimeObservers[owner] = callback
  return true
end

function GF.UnregisterRuntimeObserver(owner)
  if runtimeObservers[owner] == nil then return false end
  runtimeObservers[owner] = nil
  return true
end

local function NotifyRuntimeObservers(operation, kind, mask, result, success)
  for _, callback in pairs(runtimeObservers) do
    callback(operation, kind, mask, result, success)
  end
  return result, success
end

--- Deferred reasons accumulate as a set. Keeping only the newest one dropped
--- whole work units: a "visibility" defer landing after a "roster" defer used to
--- lose the party/role state refresh that only the roster branch performs. The
--- dirty mask was already merged; the reason now is too.
local function AddPendingReason(reason)
  if type(reason) ~= "string" or reason == "" then return end
  local reasons = GF._pendingGroupRuntimeReasons
  if not reasons then
    reasons = {}
    GF._pendingGroupRuntimeReasons = reasons
  end
  reasons[reason] = true
end

--- Kinds a deferred pass can be scoped to. Anything else, nil included, means
--- every kind. The merged scope only widens: an unscoped request, or two
--- different kinds, leave the pending kind at DEFER_ALL_KINDS until the flush.
local DEFER_SCOPED_KINDS = { party = true, raid = true, mythicraid = true, priority = true, gf_priority = true }
local DEFER_ALL_KINDS = false

function GF.DeferGroupRuntime(reason, kind, mask)
  GF._pendingGroupRuntime = true
  GF._pendingGroupRuntimeSerial = (GF._pendingGroupRuntimeSerial or 0) + 1
  reason = reason or GF._pendingGroupRuntimeReason or "refresh"
  AddPendingReason(reason)
  if runtimeEventState.enabled == false and not runtimeEventState.regenOnly
    and reason ~= "refresh" and InCombat() and AnyGroupFrameEnabled() then
    SetRuntimeEventsEnabled(false, true)
  end
  local currentReason = GF._pendingGroupRuntimeReason
  if not currentReason or currentReason == "refresh" then
    GF._pendingGroupRuntimeReason = reason
  elseif reason ~= "refresh" then
    GF._pendingGroupRuntimeReason = reason
  end
  if not DEFER_SCOPED_KINDS[kind] then kind = DEFER_ALL_KINDS end
  local currentKind = GF._pendingGroupRuntimeKind
  if currentKind == nil then
    GF._pendingGroupRuntimeKind = kind
  elseif currentKind ~= kind then
    GF._pendingGroupRuntimeKind = DEFER_ALL_KINDS
  end
  if reason == "refresh" and mask == nil then mask = GF.DIRTY_ALL end
  GF._pendingGroupRuntimeMask = MergeDirtyMask(GF._pendingGroupRuntimeMask, mask)
  return false, false
end

function GF.UpdateGroupVisibility()
  if InCombat() then return GF.DeferGroupRuntime("visibility") end
  local did, success = SetupWantedHeaders()
  if success == false then GF.DeferGroupRuntime("visibility") end
  SetRuntimeEventsEnabled(AnyGroupFrameEnabled())
  GF.SyncSpellIndicatorSeedEvents()
  return did, success
end
-- Group Frames turned off while running: no kind reads as enabled now, so this pass retires every header.
MSUF.Lifecycle.OnSystemStop("groupframes", function() GF.UpdateGroupVisibility() end)

--- True when Hide in Housing would now retire or restore a block that the last
--- header pass left as it was (a plot boundary, or the option changing inside).
local function HousingVisibilityStale()
  return HiddenByEnvironment("party") ~= housingHidden.party
    or HiddenByEnvironment(LiveRaidKind()) ~= housingHidden.raid
end

function GF.RefreshHeaderLayout(kind)
  local inCombat = GF._raidRosterCombatActive or InCombatLockdown()
  if not inCombat then
    GF.InvalidateLayoutRoster()
    GF.EnsureDB()
  end
  local enabled = AnyGroupFrameEnabled()
  if inCombat then
    SetRuntimeEventsEnabled(enabled, not enabled)
    return GF.DeferGroupRuntime("layout", kind)
  end
  local result, success = SetupWantedHeaders(kind)
  if success == false then GF.DeferGroupRuntime("layout", kind) end
  SetRuntimeEventsEnabled(enabled)
  GF.RefreshSpellIndicatorSeedEvents()
  return result, success
end

local startupVisualsPending = false

local function RefreshStartupVisuals()
  if not startupVisualsPending then return false end
  local did, success = GF.RefreshVisuals(nil, GF.DIRTY_VISUAL)
  if success ~= false then startupVisualsPending = false end
  return did, success
end

-- SecureGroupHeader can change its measured footprint after MSUF's roster or
-- entering-world handler returns (including from our layout nonce). Re-read the
-- live kind/count and apply saved visuals once on the next frame so secure
-- children have settled before anchor sizing, screen clamping, and opacity.
--- What the one pending settle pass also refreshes; a merge keeps the widest.
--- ROSTER (group state and roles) includes ROLES (role state only).
local SETTLE = { LAYOUT = 0, ROLES = 1, ROSTER = 2 }
local headerLayoutSettlePending = false
local headerLayoutSettleState = SETTLE.LAYOUT
local pendingCombatBindings
local difficultyLayoutPending = false
local difficultyLayoutGroupKind, difficultyLayoutRaidKind

local function FlushCombatRosterBindings(bindings)
  local did = false
  for child, kind in pairs(bindings) do
    -- The native header may have recycled the slot before the timer ran.
    -- ApplyButton reads its current secure unit and ignores an unbound child.
    if child:IsShown() then
      if GF.ApplyButton(child, kind, ROSTER_IDENTITY_REASON) == true then
        if child._msufCoreVisible == false and not UF.ReconcileGroupFrameShow(child) then
          UF.RefreshGroupFrameState(child, ROSTER_IDENTITY_REASON)
        end
        did = true
      end
    end
  end
  return did
end

local function FlushHeaderLayoutSettle()
  local state = headerLayoutSettleState
  headerLayoutSettlePending = false
  difficultyLayoutPending = false

  if not AnyGroupFrameEnabled() then
    pendingCombatBindings = nil
    return false
  end
  if GF._openWorldCombatRoster and not IsOpenWorldRosterLocation() then
    GF.SetOpenWorldCombatRoster(false)
    pendingCombatBindings = nil
  end
  local did
  if GF._raidRosterCombatActive or InCombatLockdown() then
    -- Protected layout waits for regen, but raidN occupants can still change. Keep
    -- the coalesced identity repaint aligned with the secure click unit.
    did = GF.DeferGroupRuntime(state ~= SETTLE.LAYOUT and "roster" or "layout")
  else
    pendingCombatBindings = nil
    did = GF.RefreshHeaderLayout()
    did = RefreshStartupVisuals() or did
    -- Edit Mode shows samples where no real group frames are: joining or leaving a group swaps them.
    if GF._groupEditActive then NotifyRuntimeObservers("headerLayout") end
  end
  if state == SETTLE.ROSTER then did = RefreshVisibleRosterState(ROSTER_IDENTITY_REASON) or did end
  if pendingCombatBindings then
    local bindings = pendingCombatBindings
    pendingCombatBindings = nil
    if GF._openWorldCombatRoster then did = FlushCombatRosterBindings(bindings) or did end
  end
  if state == SETTLE.ROSTER then UF.elements.GroupRangeFade.PruneOffline() end
  if state ~= SETTLE.LAYOUT then did = RefreshVisibleRoleState("PLAYER_ROLES_ASSIGNED") or did end
  if headerLayoutSettleState == state then headerLayoutSettleState = SETTLE.LAYOUT end
  return did
end

local function ScheduleHeaderLayoutSettle(state)
  if state and state > headerLayoutSettleState then headerLayoutSettleState = state end
  if headerLayoutSettlePending then return false end
  headerLayoutSettlePending = true
  if C_Timer and type(C_Timer.After) == "function" then
    C_Timer.After(0, FlushHeaderLayoutSettle)
  else
    FlushHeaderLayoutSettle()
  end
  return true
end

-- New combat children get their secure unit immediately. Build their visual
-- structure once the native header has finished positioning and showing them.
function GF.QueueCombatRosterBinding(child, kind)
  if not pendingCombatBindings then pendingCombatBindings = {} end
  pendingCombatBindings[child] = kind
  ScheduleHeaderLayoutSettle(SETTLE.ROSTER)
end

-- UNIT_NAME_UPDATE can arrive in a burst while a group roster is initializing.
-- Collapse that burst into one cold-path secure nameList rebuild instead of
-- repeatedly scanning 40 members and cycling the conditional event set.
local priorityNameSettlePending = false

local function FlushPriorityNameSettle()
  priorityNameSettlePending = false
  return GF.RefreshPriorityFrames("unit-name-settle")
end

local function SchedulePriorityNameSettle()
  if priorityNameSettlePending then return false end
  priorityNameSettlePending = true
  if C_Timer and type(C_Timer.After) == "function" then
    C_Timer.After(0, FlushPriorityNameSettle)
  else
    FlushPriorityNameSettle()
  end
  return true
end

function GF.RefreshUnitBindings(kind)
  if InCombat() then return GF.DeferGroupRuntime("roster", kind, GF.DIRTY_UNIT_BINDING) end
  local did, success = false, true
  if (not kind or kind == "party") and GF.headers.party then
    local worked, applied = GF.ScanHeader("party", "party")
    did, success = worked or did, success and applied ~= false
  end
  local raidKind = LiveRaidKind()
  if (not kind or kind == "raid" or kind == "mythicraid" or kind == raidKind) and GF.headers.raid then
    local worked, applied = GF.ScanHeader("raid", raidKind)
    did, success = worked or did, success and applied ~= false
  end
  local priorityHeader = GF.headers.priority
  local priorityKind = LivePriorityKind() or (priorityHeader and priorityHeader._msufGFKind) or raidKind
  local priorityRaidLike = priorityKind == "raid" or priorityKind == "mythicraid"
  local priorityMatches = not kind or kind == "priority" or kind == "gf_priority" or kind == priorityKind
    or (priorityRaidLike and (kind == "raid" or kind == "mythicraid"))
  if priorityMatches and priorityHeader then
    local worked, applied = GF.ScanHeader("priority", priorityKind)
    did, success = worked or did, success and applied ~= false
  end
  if not success then GF.DeferGroupRuntime("roster", kind, GF.DIRTY_UNIT_BINDING) end
  return did, success
end

function GF.RefreshPriorityFrames(reason)
  if InCombat() then
    GF._pendingPriorityRefresh = reason or true
    GF._pendingGroupRuntime = true
    GF._pendingGroupRuntimeSerial = (GF._pendingGroupRuntimeSerial or 0) + 1
    AddPendingReason("priority")
    if not GF._pendingGroupRuntimeReason or GF._pendingGroupRuntimeReason == "refresh" then
      GF._pendingGroupRuntimeReason = "priority"
    end
    return false, false
  end
  local result, success = SetupWantedPriority()
  if success == false then GF.DeferGroupRuntime("priority") end
  SetRuntimeEventsEnabled(AnyGroupFrameEnabled())
  return NotifyRuntimeObservers("refreshPriority", LivePriorityKind(), GF.DIRTY_UNIT_BINDING, result, success)
end

function GF.RebuildAll()
  GF.InvalidateLayoutRoster()
  if InCombat() then return GF.DeferGroupRuntime("rebuild") end
  if GF.InvalidateCompiledSpecs then GF.InvalidateCompiledSpecs() end
  local result, success = GF.RefreshHeaderLayout()
  return NotifyRuntimeObservers("rebuildAll", nil, nil, result, success)
end

function GF.Rebuild(kind)
  if kind == nil then return GF.RebuildAll() end
  if InCombat() then return GF.DeferGroupRuntime("rebuild", kind) end
  if GF.InvalidateCompiledSpecs then GF.InvalidateCompiledSpecs(kind) end
  local layout, layoutSuccess = GF.RefreshHeaderLayout(kind)
  local visual, visualSuccess = GF.RefreshVisuals(kind, GF.DIRTY_ALL)
  return visual or layout, layoutSuccess ~= false and visualSuccess ~= false
end

-- The group block border lives on the anchor, not on a unit frame, so no
-- element apply can reach it. SetupHeader owns the cold path; without this hook
-- the setting would only take effect on the next layout rebuild or /reload.
local function RefreshGroupBorderForMask(kind, mask)

  if mask ~= nil and mask ~= true
    and not (mask == GF.DIRTY_ALL or mask == GF.DIRTY_CONFIG
      or MaskHas(mask, GF.DIRTY_BORDER) or MaskHas(mask, GF.DIRTY_VISUAL)
      or MaskHas(mask, GF.DIRTY_COLOR) or MaskHas(mask, GF.DIRTY_GEOMETRY)
      or MaskHas(mask, GF.DIRTY_LAYOUT)) then
    return
  end
  GF.ApplyGroupBorder(kind)
end

local function RefreshVisualsNow(kind, mask)
  local refreshedDomains = GF.RefreshCompiledSpecDomains
    and GF.RefreshCompiledSpecDomains(kind, mask) == true
  if refreshedDomains then
    GF.ForgetUnrefreshedFrames(kind)
  elseif GF.InvalidateCompiledSpecs then
    GF.InvalidateCompiledSpecs(kind)
  end
  RefreshGroupBorderForMask(kind, mask)
  if not GF.ForEachFrame then return false end
  local applyMask = GF.ApplyMaskForDirtyMask(mask)
  return GF.ForEachFrame(ApplyRefreshFrame, true, kind, mask, applyMask)
end

local function RefreshAllNow()
  local layoutResult, layoutSuccess = GF.RefreshHeaderLayout()
  local visualResult, visualSuccess = RefreshVisualsNow(nil, GF.DIRTY_ALL)
  return visualResult or layoutResult, layoutSuccess ~= false and visualSuccess ~= false
end

function GF.RefreshVisuals(kind, mask)
  if GF.InvalidateTextFormatCache then GF.InvalidateTextFormatCache() end
  if InCombat() then return GF.DeferGroupRuntime("refresh", kind, mask) end
  local result, success = RefreshVisualsNow(kind, mask)
  -- The Hide in Housing toggle applies as a visual change: the header pass
  -- retires or restores the block and (un)registers the plot events.
  if HousingVisibilityStale() or HousingEventsWanted() ~= housingEventsOn or SceneEventsWanted() ~= sceneEventsOn then
    local layout, layoutSuccess = GF.RefreshHeaderLayout()
    result, success = layout or result, success ~= false and layoutSuccess ~= false
  end
  -- The Spell Indicators switch applies as a visual change too.
  GF.SyncSpellIndicatorSeedEvents()
  if success == false then GF.DeferGroupRuntime("refresh", kind, mask) end
  return NotifyRuntimeObservers("refreshVisuals", kind, mask, result, success)
end

function GF.RefreshAll()
  if InCombat() then return GF.DeferGroupRuntime("refreshAll") end
  local layout, layoutSuccess = GF.RefreshHeaderLayout()
  local visual, visualSuccess = GF.RefreshVisuals(nil, GF.DIRTY_ALL)
  return visual or layout, layoutSuccess ~= false and visualSuccess ~= false
end

GF.Refresh = GF.RefreshAll
GF.RefreshGeometry = function(kind) return GF.RefreshHeaderLayout(kind) end
GF.RefreshOverlays = function(kind) return GF.RefreshVisuals(kind, GF.DIRTY_AURAS) end
GF.RefreshColors = function(kind) return GF.RefreshVisuals(kind, GF.DIRTY_COLOR) end
GF.RefreshBorder = function(kind) return GF.RefreshVisuals(kind, GF.DIRTY_BORDER) end
GF.RefreshOutlineGeometry = GF.RefreshBorder
GF.RefreshFonts = function(kind) return GF.RefreshVisuals(kind, GF.DIRTY_FONT) end

function GF.MarkDirty(frame, mask)
  if InCombat() then
    return GF.DeferGroupRuntime("refresh", frame and frame._msufGFKind or nil, mask)
  end
  if frame and frame._msufGFKind then
    if GF.RefreshCompiledSpecDomains then
      GF.RefreshCompiledSpecDomains(frame._msufGFKind, mask)
    end
    return ApplyFrameDirty(frame, frame._msufGFKind, mask, "MSUF_GF_MARK_DIRTY")
  end
  return GF.RefreshVisuals(nil, mask)
end

function GF.MarkAllDirty(mask)
  if mask == GF.DIRTY_GEOMETRY or mask == GF.DIRTY_LAYOUT or mask == GF.DIRTY_CONFIG then
    return GF.RefreshHeaderLayout()
  end
  return GF.RefreshVisuals(nil, mask)
end

local function RefreshGroupNameFrame(frame)
  return UF and UF.RunLeanIdentity and UF.RunLeanIdentity(frame, "MSUF_GF_NAME_UPDATE") == true or false
end

function GF.RefreshGroupNames(unit)
  if unit then return GF.ForEachFrameForUnit(unit, RefreshGroupNameFrame) end
  return GF.ForEachFrame(RefreshGroupNameFrame, true)
end

--- Reasons that map to a work unit in FlushDeferred. Anything else falls back to
--- the RefreshAll catch-all, exactly as the previous single-reason dispatch did.
local DEFERRED_REASON_UNITS = {
  refresh = true,
  roster = true,
  visibility = true,
  layout = true,
  rebuild = true,
  refreshAll = true,
  priority = true,
}

--- Runs the union of everything deferred during combat. Reasons are orthogonal
--- work units, not alternatives: only rebuild/refreshAll subsume the rest. Each
--- unit below is an idempotent cold-path pass, so overlapping reasons are safe.
local function ReplayDeferred(reasons, kind, mask)

  --- No reason recorded (only the bare pending flag, e.g. the Headers fallback
  --- path): keep the established catch-all.
  if not reasons or next(reasons) == nil then return GF.RefreshAll() end

  --- A reason without its own work unit ("setup" from the header rebind path)
  --- used to land on the single-dispatch catch-all. RefreshAll is the strongest
  --- pass and subsumes every unit below, so it still stands in for them.
  for reason in pairs(reasons) do
    if not DEFERRED_REASON_UNITS[reason] then return GF.RefreshAll() end
  end

  if reasons.rebuild then
    if kind then return GF.Rebuild(kind) end
    local result, success = RefreshAllNow()
    return NotifyRuntimeObservers("rebuildAll", nil, GF.DIRTY_ALL, result, success)
  end
  if reasons.refreshAll then return GF.RefreshAll() end

  local did, success = false, true
  --- Header setup. roster/layout scope it to `kind`; visibility always covers
  --- every wanted kind, and carries no layout-roster or seed pass,
  --- so both passes run when both were deferred.
  if reasons.roster or reasons.layout then
    local worked, applied = GF.RefreshHeaderLayout(kind)
    did, success = worked or did, success and applied ~= false
  end
  if reasons.visibility then
    local worked, applied = GF.UpdateGroupVisibility()
    did, success = worked or did, success and applied ~= false
  end
  if reasons.roster then
    did = RefreshVisibleRosterState(ROSTER_IDENTITY_REASON) or did
    UF.elements.GroupRangeFade.PruneOffline()
    did = RefreshVisibleRoleState("PLAYER_ROLES_ASSIGNED") or did
  end
  if reasons.priority and not (reasons.roster or reasons.layout or reasons.visibility) then
    local worked, applied = GF.RefreshPriorityFrames("deferred-priority")
    did, success = worked or did, success and applied ~= false
  end
  --- Header passes already include priority. A priority-only request runs the
  --- same owner above, once, and retains its flag until the scan succeeds.
  --- "refresh" always repaints visuals; layout/priority only when a mask came
  --- with them, matching the previous per-reason behaviour.
  if reasons.refresh then
    local worked, applied = GF.RefreshVisuals(kind, mask)
    did, success = worked or did, success and applied ~= false
  elseif mask and (reasons.layout or reasons.priority) then
    local worked, applied = GF.RefreshVisuals(kind, mask)
    did, success = worked or did, success and applied ~= false
  end
  return did, success
end

local function FlushDeferred()
  local serial = GF._pendingGroupRuntimeSerial
  local kind = GF._pendingGroupRuntimeKind
  if kind == DEFER_ALL_KINDS then kind = nil end
  local did, success = ReplayDeferred(GF._pendingGroupRuntimeReasons, kind, GF._pendingGroupRuntimeMask)
  if success ~= false and GF._pendingGroupRuntimeSerial == serial then
    GF._pendingGroupRuntime = nil
    GF._pendingGroupRuntimeReason = nil
    GF._pendingGroupRuntimeReasons = nil
    GF._pendingGroupRuntimeKind = nil
    GF._pendingGroupRuntimeMask = nil
  end
  return did, success
end

local function UsesNameList(header)
  return header:GetAttribute("nameList") ~= nil
end

local function PrepareOpenWorldCombatRoster(key, kind)
  local header = GF.headers[key]
  if header then
    if not GF.ForEachHeader(key, UsesNameList) then return end
  elseif key ~= "party" or GF.headers.raid or LiveGroupKind() ~= nil then
    return
  end
  local conf = Conf(kind)
  if not (conf and conf.enabled == true) or PreviewSuppressesHeader(key) or HiddenByEnvironment(kind) then return end
  if header then
    -- Keep filters that a native raid header cannot reproduce, and keep the
    -- existing preserved block assignments when they are roster-dependent.
    if IsInRaid() and header:GetAttribute("showRaid")
      and (conf.showPlayer == false or type(conf.groupFilter) == "string") then return end
    if header._msufRaidGroupIndex and (conf.sortRolesAcrossRaid == true or conf.collapseEmptyGroups == true
      or tonumber(conf.maxColumns) ~= 8 or conf.hideMythicGroupsFiveToEight == true) then return end
  end
  -- Seed an empty Party header for the first invite, or switch a fixed
  -- name list to Blizzard's live sort for this fight. Restore the saved
  -- layout on regen even if no roster event followed.
  header = SetupLiveHeader(key, kind, true)
  if header then GF.ShowHeaders(key) end
  GF.DeferGroupRuntime("layout", kind)
  return true
end

-- Sample the actual location at the combat edge. A zone event can arrive
-- after an invitation or pull on either side of an instance boundary.
local function StartGroupRosterCombat()
  if not IsOpenWorldRosterLocation() then return GF.SetInstanceRosterFrozen(true) end
  if not PrepareOpenWorldCombatRoster("party", "party") and PartyNameListActive() then
    -- A retained header can still be waiting for a name when the outdoor pull starts.
    GF.DeferGroupRuntime("layout", "party")
  end
  if GF.headers.raid then PrepareOpenWorldCombatRoster("raid", GF.headers.raid._msufGFKind) end
  GF.SetOpenWorldCombatRoster(true)
  -- MSUF defers protected geometry. Blizzard can still bind new outdoor slots.
  GF._raidRosterCombatActive = true
end

local function RuntimeOnEvent(self, event, unit)
  if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
    GF.healthClassRosterRevision = (GF.healthClassRosterRevision or 0) + 1
  elseif event == "PLAYER_REGEN_DISABLED" then
    if not AnyGroupFrameEnabled() then
      GF.HidePreviewsForCombat()
      SetRuntimeEventsEnabled(false, InCombat())
      return
    end
    SyncCombatState(true)
    -- A preview retires its scope's live header (PreviewSuppressesHeader), and
    -- combat hides every preview. Hand the block back to the live header now:
    -- REGEN_DISABLED fires before InCombatLockdown() is true, and once lockdown
    -- begins the header could not come back before regen. The fight closes Edit Mode
    -- after this, so the header takes its place outside Edit Mode already now.
    local editing = GF._groupEditActive
    GF._groupEditActive = nil
    if GF.HidePreviewsForCombat() == true or editing then
      SetupWantedHeaders(nil, true)
    end
    StartGroupRosterCombat()
    -- Frozen headers already have a one-shot name observer. Priority pins keep their own interest.
    if runtimeEventState.nameEvents and not PriorityNameRefreshActive() then SetNameEvents(false) end
    return
  end
  if event == "UNIT_NAME_UPDATE" and not (IsUnitToken(unit) and NAME_LIST_UNITS[unit]) then return end
  -- SavedVariables/config caches are only reliable at the startup event
  -- boundary. Handle it before the disabled fast-exit so a cold cache cannot
  -- unregister the very events that perform the first live header setup.
  if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
    -- A surviving outdoor pull already prepared its secure headers; an
    -- instance-origin pull keeps its native subscriptions frozen until regen.
    local resume = event == "PLAYER_ENTERING_WORLD" and GF._raidRosterCombatActive
      and not GF._instanceRosterFrozen and IsOpenWorldRosterLocation() or nil
    if GF._openWorldCombatRoster ~= resume then GF.SetOpenWorldCombatRoster(resume) end
    pendingCombatBindings = nil
    if resume then
      GF.ForEachHeader("party", GF.QueueUnappliedHeaderChildren)
      GF.ForEachHeader("raid", GF.QueueUnappliedHeaderChildren)
    end
    SyncCombatState(InCombat() == true)
    GF.RefreshHeaderLayout()
    if event == "PLAYER_ENTERING_WORLD" then
      startupVisualsPending = true
      RefreshVisibleRosterState(event)
      RefreshVisibleRoleState("PLAYER_ROLES_ASSIGNED")
      ScheduleHeaderLayoutSettle()
    end
    return
  end
  if not AnyGroupFrameEnabled() and event ~= "PLAYER_REGEN_ENABLED" then
    SetRuntimeEventsEnabled(false, InCombat())
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then
    -- InCombat() includes the roster freeze that only this handler can release.
    if InCombatLockdown() then return end
    -- The short out-of-combat rez window must expire before its sampler resumes.
    GF.healthClassRosterRevision = (GF.healthClassRosterRevision or 0) + 1
    SyncCombatState(false)
    if GF._openWorldCombatRoster then GF.SetOpenWorldCombatRoster(false) end
    if pendingCombatBindings then
      pendingCombatBindings = nil
      GF.DeferGroupRuntime("roster")
    end
    local refreshEvents = GF._pendingGroupRuntime or runtimeEventState.regenOnly
    GF.SetInstanceRosterFrozen(false)
    if GF._pendingGroupRuntime then FlushDeferred() end
    RefreshStartupVisuals()
    -- Priority selection is orthogonal to the broader pending reason. Catch up
    -- once unless the broad flush already rebuilt the active Priority header.
    if GF._pendingPriorityRefresh and not GF._pendingGroupRuntime then GF.RefreshPriorityFrames("deferred-priority") end
    GF.ForEachFrame(RefreshAggroStateFrame, false, event)
    if refreshEvents then
      SetRuntimeEventsEnabled(AnyGroupFrameEnabled())
    elseif PartyNameListActive() then
      SetNameEvents(true)
    end
    if bars.groupRezzOutOfCombat then bars.ResumeGroupRezzColors() end
    return
  elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "ROLE_CHANGED_INFORM" then
    local inCombat = InCombat()
    if not inCombat or GF._openWorldCombatRoster then
      GF.InvalidateLayoutRoster()
      if event == "GROUP_ROSTER_UPDATE" then GF.ApplyGroupBorder(inCombat and "party" or nil) end
    end
    if inCombat then
      GF.DeferGroupRuntime("roster")
      if event == "GROUP_ROSTER_UPDATE" then ScheduleHeaderLayoutSettle(SETTLE.ROSTER) end
    else
      -- Let Blizzard's SecureGroupHeader finish the current roster dispatch;
      -- repeated roster churn and a role poll's burst of PLAYER_ROLES_ASSIGNED /
      -- ROLE_CHANGED_INFORM (one per member) collapse into this one pass.
      ScheduleHeaderLayoutSettle(event == "GROUP_ROSTER_UPDATE" and SETTLE.ROSTER or SETTLE.ROLES)
    end
    return
  elseif event == "PVP_MATCH_STATE_CHANGED" then
    if not ArenaPartyHeaderActive() then return end
    if InCombat() then
      GF.DeferGroupRuntime("roster", "party")
    else
      -- One coalesced cold-path pass per match-state edge; no polling.
      ScheduleHeaderLayoutSettle(SETTLE.ROSTER)
    end
    return
  elseif event == "UNIT_NAME_UPDATE" then
    local inCombat = InCombat()
    if not inCombat and PartyNameListActive() and (unit == "player" or unit:match("^party[1-4]$")) then
      ScheduleHeaderLayoutSettle()
    end
    if PriorityNameRefreshActive() and GF.IsPriorityGroupUnit(unit) == true then
      if inCombat then GF.RefreshPriorityFrames("unit-name") else SchedulePriorityNameSettle() end
    end
    return
  elseif event == "PLAYER_DIFFICULTY_CHANGED" then
    -- Keep a real shared-header kind switch immediate. Repeated difficulty
    -- notifications for the same kinds share that pass until the native settle.
    local groupKind, raidKind = LiveGroupKind(), LiveRaidKind()
    if GF.RequestAdditionalGroupsKind then GF.RequestAdditionalGroupsKind(groupKind) end
    if not difficultyLayoutPending or groupKind ~= difficultyLayoutGroupKind or raidKind ~= difficultyLayoutRaidKind then
      difficultyLayoutPending = false
      local _, success = GF.RefreshHeaderLayout()
      if success ~= false then
        difficultyLayoutPending = true
        difficultyLayoutGroupKind, difficultyLayoutRaidKind = groupKind, raidKind
      end
    end
    ScheduleHeaderLayoutSettle()
  elseif event == "ZONE_CHANGED_NEW_AREA" then
    -- HeaderScope() is nil for this event, so an inline pass would be an exact
    -- duplicate of the settle's own RefreshHeaderLayout(). Rebuilding every raid
    -- button twice inside the post-loading-screen frame is what tripped the
    -- script watchdog; the queued pass alone repaints one frame later.
    ScheduleHeaderLayoutSettle()
  elseif event == "PLAYER_LEAVING_WORLD" then
    if bars.groupRezzOutOfCombat then bars.SetGroupRezzOutOfCombat(false) end
    if GF._openWorldCombatRoster then GF.SetOpenWorldCombatRoster(false) end
    pendingCombatBindings = nil
  elseif event == "HOUSE_PLOT_ENTERED" or event == "HOUSE_PLOT_EXITED"
    or event == "CLIENT_SCENE_OPENED" or event == "CLIENT_SCENE_CLOSED" then
    -- Only a scope with Hide in Housing on changes; the visibility pass waits
    -- for the end of combat by itself, and so do the protected extra blocks.
    if HousingVisibilityStale() then
      GF.UpdateGroupVisibility()
      if GF.RequestAdditionalGroupsRefresh then GF.RequestAdditionalGroupsRefresh() end
      if GF._groupEditActive then NotifyRuntimeObservers("headerLayout") end
    end
  end
end

eventFrame = MSUF.Lifecycle.OwnSystemFrame("groupframes", CreateFrame("Frame"))
eventFrame:SetScript("OnEvent", RuntimeOnEvent)
-- SecureGroupHeaderTemplate starts hidden. Keep only the two one-shot startup
-- events until SavedVariables are ready; RefreshHeaderLayout then installs the
-- normal enabled event set or unregisters everything for a disabled runtime.
eventFrame:RegisterEvent("PLAYER_LOGIN")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")

local GF_PUBLIC_ALIASES = {
  { "MSUF_GF_RebuildAll", "RebuildAll" },
  { "MSUF_GF_RefreshAll", "RefreshAll" },
  { "MSUF_GF_Refresh", "RefreshAll" },
  { "MSUF_GF_RefreshVisuals", "RefreshVisuals" },
  { "MSUF_GF_RefreshHeaderLayout", "RefreshHeaderLayout" },
  { "MSUF_GF_RefreshUnitBindings", "RefreshUnitBindings" },
  { "MSUF_GF_RefreshPriorityFrames", "RefreshPriorityFrames" },
  { "MSUF_GF_RefreshGeometry", "RefreshGeometry" },
  { "MSUF_GF_UpdateGroupVisibility", "UpdateGroupVisibility" },
  { "MSUF_GF_RefreshOverlays", "RefreshOverlays" },
  { "MSUF_GF_RefreshBorder", "RefreshBorder" },
  { "MSUF_GF_RefreshOutlineGeometry", "RefreshOutlineGeometry" },
  { "MSUF_GF_RefreshColors", "RefreshColors" },
  { "MSUF_GF_RefreshFonts", "RefreshFonts" },
}

MSUF.GroupFrames = GF
for i = 1, #GF_PUBLIC_ALIASES do
  local alias, method = GF_PUBLIC_ALIASES[i][1], GF_PUBLIC_ALIASES[i][2]
  ExportPublic(alias, function(...)
    return GF[method](...)
  end)
end
ExportPublic("MSUF_GF_ForceAuraTextColorRefresh", function()
  return GF.RefreshVisuals(nil, GF.DIRTY_AURAS)
end)
