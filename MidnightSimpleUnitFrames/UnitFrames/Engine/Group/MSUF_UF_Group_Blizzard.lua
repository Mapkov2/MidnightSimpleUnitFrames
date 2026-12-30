--- UnitFrames/Engine/Group/MSUF_UF_Group_Blizzard.lua
--- Ownership adapter for Blizzard party/raid frames.
---
--- When MSUF group frames are enabled, Blizzard's group-frame owners are hidden
--- without touching their secret-aware unit buttons. Returning ownership is a
--- reload-only transition; protected hide/reparent work is deferred out of combat.

local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "GroupFrames")
local ExportPublic = MSUF.ExportPublic

local GF = MSUF.GF or {}
MSUF.GF = GF

local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local issecretvalue = issecretvalue
local UIParent = UIParent
local IsInGroup = IsInGroup
local IsInRaid = IsInRaid
local GetNumGroupMembers = GetNumGroupMembers
local hooksecurefunc = hooksecurefunc
local type = type
local next = next
local tostring = tostring

local hiddenParent
local eventFrame
local applyScheduled
local hookedSetParent = {}
local ownedFrames = {}
local pendingHide = {}
local unregisteredFrames = {}
local lastOwnershipSig
local rosterEventRegistered = false
local fallbackDifficultyRegistered, runtimeOwnsMixedRoster = false, false
local BlizzardRosterEventWanted
local MSUFOwnsLiveGroupFrames
local blizzardEventsActive = false

local function InCombat()
  return InCombatLockdown and InCombatLockdown()
end

local function HiddenParent()
  if hiddenParent then
    return hiddenParent
  end
  hiddenParent = PixelLayoutRegion(CreateFrame("Frame", "MSUF_GF_BlizzardHiddenParent", UIParent))
  hiddenParent:SetAllPoints()
  hiddenParent:Hide()
  return hiddenParent
end

local function IsForbidden(frame)
  return frame and frame.IsForbidden and frame:IsForbidden()
end

local function ResolveFrame(frame)
  if type(frame) == "string" then
    return _G[frame]
  end
  return frame
end

local function IsHiddenFrameParent(parent)
  return parent
    and parent ~= UIParent
    and parent.IsShown
    and not parent:IsShown()
end

--- Classic flavors run Blizzard_CompactRaidFrames' Classic family files, whose
--- manager parents the raid container itself and keeps the single legacy toggle
--- button. Read once here; Mainline never enters the Classic branches below.
local IS_CLASSIC_FAMILY = MSUF.Client.Family == "Classic"
local SUPPORTS_MYTHIC_RAID = MSUF.Client.SupportsGroupKind("mythicraid") == true
local SUPPORTS_ARENA = MSUF.Client.SupportsUnit("arena") == true

--- Classic: the hidden-parent guard exists for foreign addons that already parked a
--- frame. Classic's CompactRaidFrameManager is hidden by default and parents the
--- container itself, so Blizzard's own hidden manager must not count as someone
--- else's owner -- otherwise a solo login keeps the container there and a
--- mid-combat raid join shows it.
if IS_CLASSIC_FAMILY then
  local IsAnyHiddenFrameParent = IsHiddenFrameParent
  IsHiddenFrameParent = function(parent)
    return parent ~= nil and parent ~= CompactRaidFrameManager and IsAnyHiddenFrameParent(parent)
  end
end

local function EnsureEventFrame()
  if eventFrame then
    return eventFrame
  end
  eventFrame = MSUF.Lifecycle.OwnSystemFrame("groupframes", CreateFrame("Frame"))
  return eventFrame
end

local function RegisterRosterEvent()
  if not rosterEventRegistered and not InCombat()
    and (type(BlizzardRosterEventWanted) ~= "function" or BlizzardRosterEventWanted() == true) then
    EnsureEventFrame():RegisterEvent("GROUP_ROSTER_UPDATE")
    rosterEventRegistered = true
  end
end

local function UnregisterRosterEvent()
  if eventFrame and rosterEventRegistered then
    eventFrame:UnregisterEvent("GROUP_ROSTER_UPDATE")
    rosterEventRegistered = false
  end
end

local function RefreshRosterEventRegistration()
  if InCombat() or (type(BlizzardRosterEventWanted) == "function" and BlizzardRosterEventWanted() ~= true) then
    UnregisterRosterEvent()
    return false
  end
  RegisterRosterEvent()
  return rosterEventRegistered == true
end

local function DeferHide(frame)
  pendingHide[frame] = true
  EnsureEventFrame():RegisterEvent("PLAYER_REGEN_ENABLED")
end

--- A small raid on the Party layout hides Blizzard's raid frames only while the
--- raid has five members or fewer. That is roster state, not an ownership change,
--- so it has to reverse mid-session and in combat, and addon code must never show
--- Blizzard's frames itself: CompactUnitFrame_OnShow would run tainted on 12.1.
--- The container goes under this proxy instead of the hidden parent; a secure
--- state driver owns the proxy's visibility (SecureStateDriver.lua resolveDriver,
--- re-applied every 0.2 s and on GROUP_ROSTER_UPDATE). Raid tokens are contiguous
--- and Blizzard shows the container only in a raid (ShouldShowRaidFrames), so
--- "raid6 exists" is exactly "more than five members".
local SMALL_RAID_PROXY_VISIBILITY = "[@raid6,exists] show; hide"
local smallRaidProxy, proxyOnShow, proxyDriverActive
local softParked

local function ApplyScheduledOwnership()
  local reason = applyScheduled
  applyScheduled = nil
  if reason then GF.ApplyBlizzardGroupFrameOwnership(reason) end
end

local function ScheduleApply(reason)
  if applyScheduled then return end
  applyScheduled = reason or true
  C_Timer.After(0, ApplyScheduledOwnership)
end

local function OnRaidProxyShown()
  if blizzardEventsActive then ScheduleApply("raid-proxy-shown") end
end

--- reveal: true shows the proxy, false hides it, nil leaves it to the size of the raid.
local function SetSmallRaidProxyReveal(reveal, onShow)
  if not smallRaidProxy then return end
  if proxyOnShow ~= onShow then
    smallRaidProxy:SetScript("OnShow", onShow)
    proxyOnShow = onShow
  end
  if smallRaidProxy:GetAttribute("msufRevealRaid") == reveal then return end
  smallRaidProxy:SetAttribute("msufRevealRaid", reveal)
  -- Let the next native driver update make the visibility change.
  smallRaidProxy:SetAttribute("state-msuf-smallraid", nil)
end

local function RetireSmallRaidProxy()
  SetSmallRaidProxyReveal(nil)
  if proxyDriverActive then
    UnregisterStateDriver(smallRaidProxy, "msuf-smallraid")
    proxyDriverActive = nil
  end
end

local function CreateSmallRaidProxy()
  smallRaidProxy = PixelLayoutRegion(CreateFrame("Frame", "MSUF_GF_BlizzardSmallRaidParent", UIParent, "SecureHandlerStateTemplate"))
  smallRaidProxy:SetAllPoints()
  -- A frame can take over the strata of its new parent; the container keeps its own.
  smallRaidProxy:SetFrameStrata(CompactRaidFrameContainer:GetFrameStrata())
  smallRaidProxy:SetAttribute("_onstate-msuf-smallraid", [[
    local reveal = self:GetAttribute("msufRevealRaid")
    if (newstate == "show" and reveal ~= false) or (newstate == "hide" and reveal) then
      self:Show()
    elseif newstate == "show" or newstate == "hide" then
      self:Hide()
    end
  ]])
end

local function SmallRaidProxy()
  if not smallRaidProxy then CreateSmallRaidProxy() end
  -- Registration resolves once immediately, before the proxy owns the raid container.
  if not proxyDriverActive and RegisterStateDriver then
    RegisterStateDriver(smallRaidProxy, "msuf-smallraid", SMALL_RAID_PROXY_VISIBILITY)
    proxyDriverActive = true
  end
  return smallRaidProxy
end

--- Hard hiding prefers reparenting to a hidden parent; a soft-hidden frame goes
--- under the small-raid proxy. Protected frames cannot always be reparented in
--- combat, so those requests are queued for regen.
local function ReparentHidden(frame)
  if not (frame and frame.SetParent) or IsForbidden(frame) then
    return
  end
  if InCombat() and frame.IsProtected and frame:IsProtected() then
    DeferHide(frame)
    return
  end
  local info = ownedFrames[frame]
  local parent = info and info.soft and SmallRaidProxy() or HiddenParent()
  local current = frame.GetParent and frame:GetParent()
  if current == parent then
    return
  end
  if current ~= hiddenParent and current ~= smallRaidProxy then
    if IsHiddenFrameParent(current) then
      return
    end
    if info then info.original = current end
  end
  frame:SetParent(parent)
  if smallRaidProxy and current == smallRaidProxy and parent == hiddenParent then RetireSmallRaidProxy() end
end

local function ResetParent(frame, parent)
  local info = ownedFrames[frame]
  if not (info and info.hidden) then
    return
  end
  if parent == hiddenParent or parent == smallRaidProxy or IsHiddenFrameParent(parent) then
    return
  end
  ReparentHidden(frame)
end

local function HookFrame(frame)
  if not frame or IsForbidden(frame) then
    return
  end
  if frame.SetParent and not hookedSetParent[frame] then
    hooksecurefunc(frame, "SetParent", ResetParent)
    hookedSetParent[frame] = true
  end
end

local function UnregisterContainerEvents(frame)
  frame = ResolveFrame(frame)
  if not frame or IsForbidden(frame) or unregisteredFrames[frame] then
    return false
  end
  if InCombat() and frame.IsProtected and frame:IsProtected() then
    return false
  end
  if frame.UnregisterAllEvents then
    frame:UnregisterAllEvents()
    unregisteredFrames[frame] = true
    return true
  end
  return false
end

--- Hard hide: Hide() and park under the hidden parent. Soft hide (the small-raid
--- case): park under the proxy and leave the frame's own shown state to Blizzard;
--- a hard-hidden frame moves over unchanged (no visibility edge), and Blizzard's
--- next container update shows it from secure code.
local function HideFrame(frame, soft, unregister)
  frame = ResolveFrame(frame)
  if not frame or IsForbidden(frame) then
    return nil
  end

  local info = ownedFrames[frame]
  if not info then
    info = {}
    ownedFrames[frame] = info
  end
  info.hidden = true
  info.soft = soft == true or nil
  info.unregister = (not soft and unregister == true) or nil
  if soft then
    softParked = frame
  elseif softParked == frame then
    softParked = nil
  end

  if InCombat() and frame.IsProtected and frame:IsProtected() then
    DeferHide(frame)
    return frame
  end
  if frame.Hide and not soft then
    frame:Hide()
  end
  if info.unregister and not soft then
    UnregisterContainerEvents(frame)
  end
  HookFrame(frame)
  ReparentHidden(frame)
  return frame
end

local function IsKnownVisible(frame)
  local visible = frame:IsVisible()
  return not issecretvalue(visible) and visible
end

--- Only the native driver may reveal the proxy before returning the container.
local function ReleaseSoftHiddenFrame(frame)
  frame = ResolveFrame(frame)
  local info = frame and ownedFrames[frame]
  if not (info and info.soft) then
    return false
  end
  if InCombat() then return false end
  if not (smallRaidProxy and IsKnownVisible(smallRaidProxy)) then
    SetSmallRaidProxyReveal(true, OnRaidProxyShown)
    return false
  end
  local parent = info.original or UIParent
  local current = frame:GetParent()
  if issecretvalue(current) then return false end
  local restoreParent = current == smallRaidProxy
  if restoreParent and not IsKnownVisible(parent) then
    SetSmallRaidProxyReveal(true, OnRaidProxyShown)
    return false
  end
  info.hidden, info.soft = false, nil
  softParked = nil
  if restoreParent then frame:SetParent(parent) end
  RetireSmallRaidProxy()
  return true
end

--- Raid and Mythic Raid share this container. With one of them on MSUF and the other on Blizzard's frames, a hard hide
--- for the first would also take it from the second. So it lives under the proxy instead, and the driver shows or hides
--- it for the kind that is live. It only moves there while its own shown state is off: no parent can put it on screen
--- then, so the move runs no Blizzard OnShow or OnHide from addon code.
--- First result: the container is under the proxy. Second: not yet, but outside a raid there is nothing to hide;
--- Blizzard switches it off with its saved options or on PLAYER_ENTERING_WORLD, and a later pass parks it. Neither: it is
--- on screen in a raid, or MSUF hid it hard before, and the hard hide with its reload stays.
local function ShareRaidContainer(hidden, bySize, inRaid)
  local container = ResolveFrame(CompactRaidFrameContainer)
  if not container or IsForbidden(container) then return false end
  if softParked ~= container then
    local info = ownedFrames[container]
    if info and info.hidden then return false end
    local shown = container:IsShown()
    if issecretvalue(shown) or shown then return false, not inRaid end
    HideFrame(container, true)
  end
  local reveal
  if hidden then reveal = false elseif not bySize then reveal = true end
  SetSmallRaidProxyReveal(reveal)
  return true
end

local function HidePartyFrames(quietContainers)
  -- CompactPartyFrame and the classic PartyMemberFrame pool are descendants of
  -- PartyFrame on 12.1. Hide and quiet only the container owners; touching
  -- individual unit buttons would taint their secret-aware health/event execution.
  local quiet = quietContainers == true
  HideFrame(PartyFrame, false, quiet)
  if quiet then
    UnregisterContainerEvents("CompactPartyFrame")
  end
end

--- CompactRaidFrameManager is deliberately absent here. The tab is a tool panel
--- (ready check, raid markers, role filters, difficulty), not a unit frame, and it is
--- owned end-to-end by raidManagerMode below. Hard-hiding it here used to win over that
--- setting -- reparenting it makes later alpha writes ineffective -- so the dropdown did
--- nothing whenever MSUF owned any group frames. Its AUTO mode reproduces the old "gone
--- while MSUF owns the frames" behavior.
local function HideRaidFrames(quietContainer)
  -- All generated CompactRaidGroup/CompactRaidFrame unit buttons are children
  -- of CompactRaidFrameContainer. Hide only the owner and leave Blizzard's
  -- unit-button scripts, events, colors and secret values completely untouched.
  -- Unregistering the container's own roster events is gated to full hard-hide
  -- ownership (party + raid + mythicraid + arena) because TryUpdate also drives
  -- CompactPartyFrame:RefreshMembers and CompactArenaFrame:RefreshMembers.
  -- (Blizzard_CompactRaidFrameReservationManager.lua is a file of reservation
  -- helpers, CompactRaidFrameReservation_NewManager; it creates no frame.)
  HideFrame(CompactRaidFrameContainer, false, quietContainer == true)
end

--- Blizzard Raid Manager visibility.
---
--- The Raid Manager tab is its own top-level frame (Blizzard_CompactRaidFrames/
--- Mainline/Blizzard_CompactRaidFrameManager.xml, upstream/ptr): CompactRaidFrameContainer
--- is parented to UIParent, not to the manager, so the tab can be steered without
--- touching the raid frames. The ownership pass above already hides the manager while
--- MSUF owns the raid frames; this layer covers the scopes where it does not, which is
--- party and every Blizzard-provider scope.
---
--- Both non-default modes work through SetAlpha/EnableMouse instead of Hide(). Neither
--- is protected, so the visible part never has to wait for regen, and Blizzard writes
--- the manager's own alpha nowhere (only a child button's, in
--- CompactRaidFrameManager_UpdateOptionsFlowContainer) -- a value set once survives the
--- SetShown() in CompactRaidFrameManager_UpdateShown without a single re-apply. Hide()
--- would be undone by that same SetShown on every GROUP_ROSTER_UPDATE.
local RAID_MANAGER_KINDS = { "party", "raid", "mythicraid" }
local raidManagerMode = "AUTO"
local raidManagerHooked = false
local raidManagerMouseDefault
local raidManagerPendingMouse
local raidManagerExpandedBy

--- "DEFAULT" is the pre-release spelling of AUTO and is mapped rather than dropped, so a
--- profile written by an in-between build keeps working instead of silently resetting.
local function NormalizeRaidManagerMode(value)
  if value == "MOUSEOVER" then return "MOUSEOVER" end
  if value == "HIDDEN" then return "HIDDEN" end
  if value == "SHOW" then return "SHOW" end
  return "AUTO"
end

--- One shared piece of Blizzard chrome, so the three group scopes hold one synchronized
--- value. Reading the first scope that carries the key keeps a partially migrated or
--- imported profile on the user's choice instead of silently falling back to DEFAULT.
local function ResolveRaidManagerMode()
  local getConf = GF.GetConf
  if type(getConf) ~= "function" then return "AUTO" end
  for i = 1, #RAID_MANAGER_KINDS do
    local conf = getConf(RAID_MANAGER_KINDS[i])
    local value = conf and conf.raidManagerMode
    if value ~= nil then return NormalizeRaidManagerMode(value) end
  end
  return "AUTO"
end

local function MouseIsOverRaidManager(manager)
  local getFoci = GetMouseFoci
  if type(getFoci) ~= "function" then return false end
  local foci = getFoci()
  if type(foci) ~= "table" then return false end
  for i = 1, #foci do
    local region = foci[i]
    while type(region) == "table" and type(region.GetParent) == "function" and MSUF.Secrets.CanAccessFrame(region) do
      if region == manager then return true end
      region = region:GetParent()
    end
  end
  return false
end

local function RaidManagerOnEnter(self)
  if raidManagerMode == "MOUSEOVER" then
    self:SetAlpha(1)
  end
end

--- Mirrors Blizzard's own collapse model: an expanded panel is one the user is working
--- in, so it stays lit until they collapse it again. GetMouseFoci keeps it lit while the
--- pointer sits on a child region (dropdown, marker button) that fires the parent OnLeave.
local function RaidManagerOnLeave(self)
  if raidManagerMode ~= "MOUSEOVER" then return end
  if self.collapsed == false then return end
  if MouseIsOverRaidManager(self) then return end
  self:SetAlpha(0)
end

--- The tab's toggle buttons are child Buttons with their own mouse state, so the
--- manager's EnableMouse(false) leaves them clickable: at alpha 0 an invisible
--- button at the screen edge would open an invisible panel. Mainline 12.1 and WoW
--- Forever split the toggle into toggleButtonForward (shown while collapsed) and
--- toggleButtonBack (while expanded); the Classic branches keep one legacy
--- toggleButton (Blizzard_CompactRaidFrameManager.xml, upstream/live, upstream/forever,
--- and the Classic family files on classic_era/classic). Mainline never touches the
--- legacy key.
local SPLIT_TOGGLES = {
  { key = "toggleButtonForward", global = "CompactRaidFrameManagerToggleButtonForward" },
  { key = "toggleButtonBack", global = "CompactRaidFrameManagerToggleButtonBack" },
}
local RAID_MANAGER_TOGGLES = IS_CLASSIC_FAMILY and {
  { key = "toggleButton", global = "CompactRaidFrameManagerToggleButton" },
  SPLIT_TOGGLES[1], SPLIT_TOGGLES[2],
} or SPLIT_TOGGLES
--- Side table: each button's own mouse default, read once before the first write.
local raidManagerToggleMouseDefault = {}
--- The mode ApplyRaidManagerMode last resolved AUTO into.
local raidManagerEffectiveMode = "SHOW"

local function RaidManagerToggle(manager, index)
  local toggle = RAID_MANAGER_TOGGLES[index]
  local button = manager[toggle.key] or _G[toggle.global]
  if button and not IsForbidden(button) then return button end
  return nil
end

local function MouseScriptable(frame)
  return type(frame.EnableMouse) == "function" and type(frame.IsMouseEnabled) == "function"
end

local function MouseEnabled(frame)
  return frame:IsMouseEnabled() and true or false
end

--- HIDDEN drops mouse input from the manager and every toggle, so the invisible
--- tab stops eating clicks at the left screen edge. An expanded invisible panel
--- keeps its toggles so the user can still collapse it; the toggle hook hands them
--- back to click-through afterwards. EnableMouse is protected once the frame is,
--- so a combat request parks the wanted state for regen.
local function ApplyRaidManagerMouse(manager, enabled)
  if not (manager and MouseScriptable(manager)) then
    return
  end
  if raidManagerMouseDefault == nil then
    raidManagerMouseDefault = MouseEnabled(manager)
  end
  local wanted = enabled and raidManagerMouseDefault or false
  local keepToggles = enabled or manager.collapsed == false
  local changed = MouseEnabled(manager) ~= wanted
  local protected = manager.IsProtected and manager:IsProtected()
  for i = 1, #RAID_MANAGER_TOGGLES do
    local button = RaidManagerToggle(manager, i)
    if button and MouseScriptable(button) then
      local default = raidManagerToggleMouseDefault[button]
      if default == nil then
        default = MouseEnabled(button)
        raidManagerToggleMouseDefault[button] = default
      end
      changed = changed or MouseEnabled(button) ~= (default and keepToggles)
      protected = protected or (button.IsProtected and button:IsProtected())
    end
  end
  if not changed then
    raidManagerPendingMouse = nil
    return
  end
  if InCombat() and protected then
    raidManagerPendingMouse = enabled and true or false
    EnsureEventFrame():RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  if MouseEnabled(manager) ~= wanted then
    manager:EnableMouse(wanted)
  end
  for i = 1, #RAID_MANAGER_TOGGLES do
    local button = RaidManagerToggle(manager, i)
    local default = button and raidManagerToggleMouseDefault[button]
    if default ~= nil and MouseEnabled(button) ~= (default and keepToggles) then
      button:EnableMouse(default and keepToggles)
    end
  end
  raidManagerPendingMouse = nil
end

--- The tab fades only with its mouse: while a fight keeps that on, the tab stays on screen instead of taking clicks unseen.
local function ApplyHiddenRaidManager(manager, gamepadLit, shortcutLit)
  ApplyRaidManagerMouse(manager, shortcutLit)
  manager:SetAlpha((gamepadLit or shortcutLit or raidManagerPendingMouse == false) and 1 or 0)
end

--- A collapse click fades a MOUSEOVER panel and hands a HIDDEN panel's toggles
--- back to click-through.
local function RaidManagerOnToggleClick()
  local manager = CompactRaidFrameManager
  if not manager then return end
  if raidManagerMode == "MOUSEOVER" and manager.collapsed and manager.SetAlpha then
    manager:SetAlpha(0)
  end
  if raidManagerEffectiveMode == "HIDDEN" and manager.collapsed then
    ApplyRaidManagerMouse(manager, false)
  end
end

local function EnsureRaidManagerHooks(manager)
  if raidManagerHooked or type(manager.HookScript) ~= "function" then return end
  raidManagerHooked = true
  manager:HookScript("OnEnter", RaidManagerOnEnter)
  manager:HookScript("OnLeave", RaidManagerOnLeave)
  for i = 1, #RAID_MANAGER_TOGGLES do
    local button = RaidManagerToggle(manager, i)
    if button and type(button.HookScript) == "function" then
      button:HookScript("OnClick", RaidManagerOnToggleClick)
    end
  end
end

--- Blizzard's expansion shows displayFrame. Listen there for the Suite's Raid
--- Manager shortcut and Blizzard's gamepad binding, which holds its own function
--- reference. An open panel is visible in every mode, because its buttons (Leave Party
--- among them) take clicks at alpha 0 as well. Closing the display gives visibility
--- and mouse handling back to the mode.
local function RaidManagerGamepadUIActive()
  local inputUtil = InputUtil
  return type(inputUtil) == "table" and type(inputUtil.IsGamepadUIEnabled) == "function"
    and inputUtil.IsGamepadUIEnabled() == true
end

local function RaidManagerDisplayOnShow()
  local manager = CompactRaidFrameManager
  if not manager or raidManagerEffectiveMode == "SHOW" or manager.collapsed ~= false then return end
  if RaidManagerGamepadUIActive() then
    raidManagerExpandedBy = "gamepad"
  else
    raidManagerExpandedBy = "shortcut"
    ApplyRaidManagerMouse(manager, true)
  end
  manager:SetAlpha(1)
end

local function RaidManagerDisplayOnHide()
  local manager = CompactRaidFrameManager
  if not (manager and raidManagerExpandedBy) then return end
  raidManagerExpandedBy = nil
  if raidManagerEffectiveMode == "HIDDEN" then return ApplyHiddenRaidManager(manager, false, false) end
  if raidManagerEffectiveMode == "SHOW" or MouseIsOverRaidManager(manager) then return end
  manager:SetAlpha(0)
end

local raidManagerDisplayHooked = false
local function EnsureRaidManagerDisplayHooks(manager)
  if raidManagerDisplayHooked then return end
  local display = manager.displayFrame
  if not (display and type(display.HookScript) == "function") or IsForbidden(display) then return end
  raidManagerDisplayHooked = true
  display:HookScript("OnShow", RaidManagerDisplayOnShow)
  display:HookScript("OnHide", RaidManagerDisplayOnHide)
end

--- Classic: Blizzard_CompactRaidFrames/Classic parents the raid container to the
--- manager (CompactRaidFrameManager_OnLoad: self.container:SetParent(self)), so a
--- mode that fades the tab would fade the raid frames with it -- invisible but still
--- clickable. The container ignores its parent's alpha while a mode lowers it, and
--- gets Blizzard's default back otherwise. Not protected, so it lands in combat too.
local raidContainerIgnoresManagerAlpha = false
local function KeepRaidContainerOpaque(lowered)
  local container = CompactRaidFrameContainer
  if not (container and type(container.SetIgnoreParentAlpha) == "function") or IsForbidden(container) then
    return
  end
  if lowered == raidContainerIgnoresManagerAlpha then return end
  container:SetIgnoreParentAlpha(lowered)
  raidContainerIgnoresManagerAlpha = lowered
end

--- The single owner of the tab's visibility. Every mode resolves to a plain
--- alpha + mouse pair, so switching between them is always fully reversible.
---   AUTO      gone while MSUF owns the live group frames, untouched otherwise
---   SHOW      always visible, even with MSUF group frames on
---   MOUSEOVER invisible until hovered
---   HIDDEN    invisible and click-through
local function ApplyRaidManagerMode()
  local manager = CompactRaidFrameManager
  if not manager or IsForbidden(manager) or type(manager.SetAlpha) ~= "function" then
    return
  end
  raidManagerMode = ResolveRaidManagerMode()

  local mode = raidManagerMode
  if mode == "AUTO" then
    mode = (type(MSUFOwnsLiveGroupFrames) == "function" and MSUFOwnsLiveGroupFrames())
      and "HIDDEN" or "SHOW"
  end
  raidManagerEffectiveMode = mode
  -- The toggle hook hands a collapsed HIDDEN panel's toggles back to click-through.
  if mode == "HIDDEN" then EnsureRaidManagerHooks(manager) end
  if IS_CLASSIC_FAMILY then KeepRaidContainerOpaque(mode ~= "SHOW") end
  if mode ~= "SHOW" then EnsureRaidManagerDisplayHooks(manager) end
  -- An open panel stays lit until it closes (RaidManagerDisplayOnHide).
  if raidManagerDisplayHooked and mode ~= "SHOW" and manager.collapsed == false then
    raidManagerExpandedBy = RaidManagerGamepadUIActive() and "gamepad" or raidManagerExpandedBy or "shortcut"
  end
  local gamepadLit = raidManagerExpandedBy == "gamepad" and mode ~= "SHOW"
  local shortcutLit = raidManagerExpandedBy == "shortcut"

  if mode == "HIDDEN" then return ApplyHiddenRaidManager(manager, gamepadLit, shortcutLit) end
  ApplyRaidManagerMouse(manager, true)
  if mode == "MOUSEOVER" then
    EnsureRaidManagerHooks(manager)
    manager:SetAlpha((gamepadLit or manager.collapsed == false or MouseIsOverRaidManager(manager)) and 1 or 0)
    return
  end
  manager:SetAlpha(1)
end

--- Menu entry point. In combat a tab that cannot drop its mouse hides once the fight is over.
function GF.ApplyBlizzardRaidManagerMode()
  ApplyRaidManagerMode()
  return raidManagerMode
end

--- The Suite's Raid Manager shortcut asks this first: "Always hidden" keeps the panel closed.
function GF.IsRaidManagerHidden() return raidManagerMode == "HIDDEN" end

local BASE_EVENTS = {
  "ADDON_LOADED",
  "PLAYER_LOGIN",
  "PLAYER_ENTERING_WORLD",
  "PLAYER_REGEN_DISABLED",
  "PLAYER_REGEN_ENABLED",
}

local function SetBlizzardEventsEnabled()
  local frame = EnsureEventFrame()
  frame:UnregisterAllEvents()
  rosterEventRegistered, fallbackDifficultyRegistered = false, false
  blizzardEventsActive = true
  for i = 1, #BASE_EVENTS do frame:RegisterEvent(BASE_EVENTS[i]) end
  RefreshRosterEventRegistration()
end

local function NormalizeBlizzardFallbackMode(mode)
  if mode == "SHOW" or mode == "BLIZZARD" or mode == true then
    return "SHOW"
  end
  if mode == "NONE" or mode == "HIDE" or mode == false then
    return "NONE"
  end
  return "AUTO"
end

function GF.AnyMSUFGroupFrameEnabled()
  if MSUF.Lifecycle.SystemOff("groupframes") then return false end
  local party = GF.GetConf and GF.GetConf("party") or nil
  local raid = GF.GetConf and GF.GetConf("raid") or nil
  if (party and party.enabled == true) or (raid and raid.enabled == true) then return true end
  local mythic = SUPPORTS_MYTHIC_RAID and GF.GetConf and GF.GetConf("mythicraid") or nil
  return mythic and mythic.enabled == true or false
end

local function LiveRaidKind()
  return GF.GetLiveRaidKind and GF.GetLiveRaidKind() or "raid"
end

local function LiveGroupKind()
  return GF.GetLiveGroupKind()
end

local function PartyScopeActive()
  local party = GF.GetConf and GF.GetConf("party") or nil
  if not (party and party.enabled == true) then return false end
  local kind = LiveGroupKind()
  if kind == "party" then return true end
  return kind == nil and party.showSolo == true and party.showPlayer ~= false
end

local function RaidScopeActive()
  local kind = LiveGroupKind()
  if kind ~= "raid" and kind ~= "mythicraid" then return false end
  local raid = GF.GetConf and GF.GetConf(kind) or nil
  return raid and raid.enabled == true
end

function MSUFOwnsLiveGroupFrames()
  return PartyScopeActive() or RaidScopeActive()
end

local function ApplyDisabledPartyFallback(mode, quietContainers)
  mode = NormalizeBlizzardFallbackMode(mode)
  if mode == "NONE" then
    HidePartyFrames(quietContainers)
  end
  -- AUTO/SHOW deliberately leave Blizzard untouched. Returning a frame that
  -- MSUF hid earlier in this session requires /reload; the provider control
  -- already presents that requirement. Calling Blizzard's Show/update paths
  -- here would run secret-aware CompactUnitFrame code under addon taint.
end

local function ShouldHideBlizzardArena()
  local uf = MSUF.UF
  if uf and uf.ShouldHideBlizzardUnitFrame then
    return uf.ShouldHideBlizzardUnitFrame("arena") == true
  end
  local conf = MSUF_DB and MSUF_DB.arena or nil
  return not (conf and conf.useBlizzardFrame == true)
end

local function IsScopeHardHidden(conf)
  return conf ~= nil and (conf.enabled == true or NormalizeBlizzardFallbackMode(conf.blizzardFallbackMode) == "NONE")
end

local function ApplyDisabledRaidFallback(mode, quietContainer)
  mode = NormalizeBlizzardFallbackMode(mode)
  if mode == "NONE" then
    HideRaidFrames(quietContainer)
  end
  -- AUTO/SHOW are Blizzard-owned until reload; see the Party path above.
end

BlizzardRosterEventWanted = function()
  -- The runtime's roster pass already finishes with the mixed container handoff.
  if runtimeOwnsMixedRoster then return false end
  -- A mixed fallback without MSUF headers can park the shared raid container only once the raid is left.
  if MSUFOwnsLiveGroupFrames() or softParked ~= nil or fallbackDifficultyRegistered then
    return true
  end
  local party = GF.GetConf and GF.GetConf("party") or {}
  local raid = GF.GetConf and GF.GetConf(LiveRaidKind()) or {}
  return NormalizeBlizzardFallbackMode(party.blizzardFallbackMode) == "NONE"
    or NormalizeBlizzardFallbackMode(raid.blizzardFallbackMode) == "NONE"
end

function GF.RestoreBlizzardGroupFrames()
  -- Restoring/rebuilding Blizzard CompactUnitFrames from addon execution is
  -- not secret-safe on 12.1. Provider changes are applied by the clean native
  -- load path after /reload instead.
  return false
end

--- Main ownership reconciliation. It compares MSUF group-frame state and the
--- configured Blizzard fallback mode, then hides only frames owned by MSUF.
function GF.ApplyBlizzardGroupFrameOwnership(reason)
  -- Group Frames off this session: Blizzard's party and raid frames stay untouched.
  if MSUF.Lifecycle.SystemOff("groupframes") then return false end
  if not blizzardEventsActive then SetBlizzardEventsEnabled() end
  if InCombat() then
    GF._pendingBlizzardGroupOwnership = reason or true
    EnsureEventFrame():RegisterEvent("PLAYER_REGEN_ENABLED")
    return false
  end
  if GF.EnsureDB then
    GF.EnsureDB()
  end
  local force = type(reason) == "string" and reason:sub(1, 12) == "addon-loaded"
  local groupCount = GetNumGroupMembers and GetNumGroupMembers() or 0
  local inRaid = IsInRaid and IsInRaid() and true or false

  local partyConf = GF.GetConf and GF.GetConf("party") or {}
  local raidKind = LiveRaidKind()
  local raidConf = GF.GetConf and GF.GetConf(raidKind) or {}
  local msufOwnsGroupFrames = MSUFOwnsLiveGroupFrames()
  local partyUsesMSUF = partyConf.enabled == true
  local raidUsesMSUF = raidConf.enabled == true
  -- A small raid on the Party layout is shown by the MSUF party frames, so
  -- Blizzard's raid frames must not show the same raid a second time -- but only
  -- while it is small. Parked on the first small raid; the proxy's driver then
  -- follows the roster for the rest of the session, combat included.
  local smallRaidWanted = GF.UsesSmallRaidPartyLayout(partyConf)
  local smallRaidPark = smallRaidWanted
    and (softParked ~= nil or (GF.IsSmallRaidPartyContext ~= nil and GF.IsSmallRaidPartyContext() == true))
  local partyActive = PartyScopeActive()
  local raidActive = RaidScopeActive()
  local partyMode = NormalizeBlizzardFallbackMode(partyConf.blizzardFallbackMode)
  local raidMode = NormalizeBlizzardFallbackMode(raidConf.blizzardFallbackMode)
  local partyHardHidden = partyUsesMSUF or partyMode == "NONE"
  local profileResolved = not MSUF.Lifecycle or MSUF.Lifecycle.Phase == "running"
  local quietPartyContainers = not IS_CLASSIC_FAMILY and profileResolved and partyHardHidden
  local raidHidden = raidUsesMSUF or raidMode == "NONE"
  local mixedRaid = false
  if SUPPORTS_MYTHIC_RAID then
    local other = GF.GetConf and GF.GetConf(raidKind == "raid" and "mythicraid" or "raid")
    mixedRaid = raidHidden ~= IsScopeHardHidden(other)
    -- Without an enabled header the group runtime stops listening for difficulty changes.
    local fallbackOnly = mixedRaid and not (partyUsesMSUF or raidUsesMSUF or (other and other.enabled == true))
    runtimeOwnsMixedRoster = mixedRaid and not fallbackOnly
    if fallbackOnly ~= fallbackDifficultyRegistered then
      lastOwnershipSig = nil
      if fallbackOnly then eventFrame:RegisterEvent("PLAYER_DIFFICULTY_CHANGED")
      else eventFrame:UnregisterEvent("PLAYER_DIFFICULTY_CHANGED") end
      fallbackDifficultyRegistered = fallbackOnly
    end
  end
  local quietRaidContainer = quietPartyContainers and raidHidden and not mixedRaid
    and (not SUPPORTS_ARENA or ShouldHideBlizzardArena())
  local compactParty = quietPartyContainers and ResolveFrame("CompactPartyFrame") or nil
  local compactPartyNeedsQuiet = compactParty ~= nil
    and not IsForbidden(compactParty)
    and compactParty.UnregisterAllEvents ~= nil
    and not unregisteredFrames[compactParty]
  -- The driver or original parent can become visible without a roster change.
  if softParked and not mixedRaid and not smallRaidPark and not raidHidden then
    ReleaseSoftHiddenFrame(softParked)
  end
  local sig = "on|" .. tostring(groupCount)
    .. "|" .. tostring(inRaid)
    .. "|" .. tostring(raidKind)
    .. "|" .. tostring(msufOwnsGroupFrames)
    .. "|" .. tostring(partyUsesMSUF)
    .. "|" .. tostring(raidUsesMSUF)
    .. "|" .. tostring(smallRaidPark)
    .. "|" .. tostring(softParked ~= nil)
    .. "|" .. tostring(partyActive)
    .. "|" .. tostring(raidActive)
    .. "|" .. tostring(partyMode)
    .. "|" .. tostring(raidMode)
    .. "|" .. tostring(quietPartyContainers)
    .. "|" .. tostring(quietRaidContainer)
    .. (mixedRaid and "|mixed" or "")
    .. "|" .. tostring(ResolveRaidManagerMode())

  if not force and lastOwnershipSig == sig and not next(pendingHide) and not compactPartyNeedsQuiet then
    return true
  end
  if partyUsesMSUF then
    HidePartyFrames(quietPartyContainers)
  else
    ApplyDisabledPartyFallback(partyMode, quietPartyContainers)
  end

  local shared, parkLater
  if mixedRaid then shared, parkLater = ShareRaidContainer(raidHidden, smallRaidWanted, inRaid) end
  if shared or parkLater then
    -- The driver owns the container's visibility, or will once it is parked.
  elseif raidUsesMSUF then
    HideRaidFrames(quietRaidContainer)
  elseif raidMode == "NONE" then
    ApplyDisabledRaidFallback(raidMode, quietRaidContainer)
  elseif smallRaidPark then
    SetSmallRaidProxyReveal(nil)
    HideFrame(CompactRaidFrameContainer, true)
  end

  --- The manager tab is independent from the secret-aware unit-frame owners.
  ApplyRaidManagerMode()

  RefreshRosterEventRegistration()
  lastOwnershipSig = not parkLater and sig or nil
  return true
end

local function FlushPending()
  local frames = {}
  for frame in pairs(pendingHide) do frames[#frames + 1] = frame end
  for i = 1, #frames do
    local frame = frames[i]
    local info = frame and ownedFrames[frame]
    if info and info.hidden then
      if frame.Hide and not info.soft and not IsForbidden(frame) then
        frame:Hide()
      end
      if info.unregister and not info.soft then
        UnregisterContainerEvents(frame)
      end
      HookFrame(frame)
      ReparentHidden(frame)
    end
    pendingHide[frame] = nil
  end
  if raidManagerPendingMouse ~= nil then ApplyRaidManagerMode() end
end

local function StopBlizzardOwnership()
  blizzardEventsActive, rosterEventRegistered = false, false
  fallbackDifficultyRegistered, runtimeOwnsMixedRoster = false, false
  applyScheduled, GF._pendingBlizzardGroupOwnership = nil, nil
  eventFrame:UnregisterAllEvents()
  if InCombat() then
    eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  local frame = softParked
  if frame and not ReleaseSoftHiddenFrame(frame) then
    -- Leave visibility to the native driver until Blizzard reparents or the UI reloads.
    SetSmallRaidProxyReveal(true)
    local info = ownedFrames[frame]
    info.hidden, info.soft, softParked = false, nil, nil
  end
  if next(pendingHide) or raidManagerPendingMouse ~= nil then FlushPending() end
end

local function OnEvent(self, event, arg1)
  if event == "PLAYER_REGEN_ENABLED" then
    -- Keep both hard hides and small-raid parent changes queued for the next regen.
    if InCombat() then return end
    if not blizzardEventsActive then return StopBlizzardOwnership() end
    RefreshRosterEventRegistration()
    FlushPending()
    if GF._pendingBlizzardGroupOwnership then
      local reason = GF._pendingBlizzardGroupOwnership
      GF._pendingBlizzardGroupOwnership = nil
      ScheduleApply(reason)
    else
      ScheduleApply("regen-enabled")
    end
  elseif event == "PLAYER_REGEN_DISABLED" then
    UnregisterRosterEvent()
  elseif event == "ADDON_LOADED" then
    if arg1 == "Blizzard_CompactRaidFrames" or arg1 == "Blizzard_UnitFrame" or arg1 == addonName then
      ScheduleApply("addon-loaded:" .. tostring(arg1))
    end
  else
    if event == "GROUP_ROSTER_UPDATE" and InCombat() then
      return
    end
    ScheduleApply(event)
  end
end

eventFrame = EnsureEventFrame()
eventFrame:SetScript("OnEvent", OnEvent)
SetBlizzardEventsEnabled()
MSUF.Lifecycle.OnSystemStop("groupframes", StopBlizzardOwnership)

ExportPublic("MSUF_GF_DisableBlizzard", function()
  return GF.ApplyBlizzardGroupFrameOwnership("legacy-global")
end)

ExportPublic("MSUF_NormalizeRaidManagerMode", NormalizeRaidManagerMode)
