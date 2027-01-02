local _, MSUF = ...

local UF = MSUF.UF
local GF = MSUF.GF or {}
MSUF.GF = GF
local Highlight = MSUF.Highlight

if not (UF and UF.AttachFrame and UF.ApplySpec) then return end

local type = type
local table_remove = table.remove
local next = next
local InCombatLockdown = InCombatLockdown
local issecretvalue = issecretvalue
-- Kernel/MSUF_Util.lua export; the Kernel loads before every group file.
local PixelLayoutRegion = MSUF.Client.IsRetail and MSUF.Require("MSUF_PixelLayoutRegion", "UnitFrames/Engine/Group/MSUF_UF_Group_Adapter.lua")
-- The rounded frames module publishes its group callbacks only while it is
-- enabled; Public mirrors each export, so a read sees the live toggle.
local Public = MSUF.Public

GF.frames = GF.frames or setmetatable({}, { __mode = "k" })
GF.frameList = GF.frameList or {}
GF.unitFrames = GF.unitFrames or {}
-- Priority frames are additional views of an existing group unit. Keep their
-- index separate so the normal party/raid child remains the authoritative
-- O(1) result for FrameForUnit and every existing primary-frame consumer.
-- Buckets use weak frame keys and are removed eagerly when their last tracked
-- duplicate moves or retires. The outer registry itself stays lazy so an
-- account that never enables Priority Frames pays no allocation for it.

local attrUnit = setmetatable({}, { __mode = "k" })
local attrHooked = setmetatable({}, { __mode = "k" })
local childKind = setmetatable({}, { __mode = "k" })
local appliedSerial = setmetatable({}, { __mode = "k" })
local appliedUnit = setmetatable({}, { __mode = "k" })
local appliedKind = setmetatable({}, { __mode = "k" })
local appliedWidth = setmetatable({}, { __mode = "k" })
local appliedHeight = setmetatable({}, { __mode = "k" })
local appliedPowerEnabled = setmetatable({}, { __mode = "k" })
local secureClicksConfigured = setmetatable({}, { __mode = "k" })
local frameRegistryObservers = {}
local unitIndexRebindDepth = 0
local headerLayoutRebindHeader
local headerLayoutRebindDepth = 0

local UNIT_ATTR = "unit"
local NO_UNIT = false
local UNIT_CHANGED_REASON = "MSUF_GF_UNIT_IDENTITY"
local UNIT_STRUCTURE_REASON = "MSUF_GF_UNIT_STRUCTURE"

local BASIC_GROUP_MASK = {
  LoadConditions = true,
  Health = true,
  Power = true,
  Text = true,
  Portrait = true,
  NameText = true,
  HealthText = true,
  PowerText = true,
  InlineToT = true,
  StatusIndicators = true,
  Prediction = true,
  TempMaxHealth = true,
  Alpha = true,
  Borders = true,
  Auras = true,
  GroupStatusRuntime = true,
  GroupRangeFade = true,
  GroupVisuals = true,
  GroupCornerIndicators = true,
}
GF.GROUP_APPLY_MASK = BASIC_GROUP_MASK

local function InCombat()
  return InCombatLockdown and InCombatLockdown()
end

local function IsUnitToken(unit)
  return issecretvalue(unit) ~= true and type(unit) == "string" and unit ~= ""
end

local function ShellFrame(frame)
  return frame and (frame._msufSecureShell or frame) or frame
end

local function VisualFrame(frame)
  return frame and (frame._msufVisualFrame or frame) or frame
end

--- Mark the one secure header whose synchronous Show will be followed by an
--- MSUF child scan. Visibility hooks may keep their cheap bookkeeping, while
--- the scan becomes the single authoritative state/apply barrier.
function GF.BeginHeaderLayoutRebind(header)
  if not header then return false end
  if headerLayoutRebindHeader and headerLayoutRebindHeader ~= header then return false end
  headerLayoutRebindHeader = header
  headerLayoutRebindDepth = headerLayoutRebindDepth + 1
  return true
end

function GF.EndHeaderLayoutRebind(header)
  if not header or headerLayoutRebindHeader ~= header then return false end
  headerLayoutRebindDepth = headerLayoutRebindDepth - 1
  if headerLayoutRebindDepth <= 0 then
    headerLayoutRebindHeader = nil
    headerLayoutRebindDepth = 0
  end
  return true
end

-- The header layout, child rebind and header scan run as one-item turns of MSUF.RunEach, so a raise cannot leave
-- the layout ownership, the rebind depth, the aura topology batch or UF._msufApplyingSpec stuck. A step whose site
-- must know stores turnResult as its last statement; the site reads it right after the turn and puts ONE_TURN back,
-- so ONE_TURN still there means the turn did not finish, also when turns nest.
local ONE_TURN = { true }
local turnResult = ONE_TURN

local function RunHeaderLayoutStep(_, _, step, ...)
  turnResult = step(...)
end

--- Cold protected-header layout only. Restore exact enclosing ownership after
--- the turn, also when Show or a native attribute write raised in it.
function GF.RunHeaderLayoutRebind(header, coalesce, step, ...)
  local previousHeader, previousDepth = headerLayoutRebindHeader, headerLayoutRebindDepth
  local active = coalesce and GF.BeginHeaderLayoutRebind(header) == true
  local unfinished = ONE_TURN
  MSUF.RunEach(unfinished, RunHeaderLayoutStep, step, header, active, previousHeader, previousDepth, ...)
  headerLayoutRebindHeader, headerLayoutRebindDepth = previousHeader, previousDepth
  local result = turnResult
  if result == unfinished then return false end
  turnResult = unfinished
  return true, result
end

function GF.IsHeaderLayoutRebindActive(frame)
  local header = headerLayoutRebindHeader
  if not (header and frame) then return false end
  local shell = ShellFrame(frame)
  return shell and shell.GetParent and shell:GetParent() == header or false
end

local function IsPreviewFrame(shell, visual)
  return (shell and shell._msufGFIsPreviewFrame == true)
    or (visual and visual._msufGFIsPreviewFrame == true)
end

--- Register a cold-path observer for changes to the authoritative live group
--- frame registry. Consumers can rebuild their own frame list after the
--- callback; preview frames never cross this boundary.
function GF.RegisterFrameRegistryObserver(owner, callback)
  if type(owner) ~= "string" or owner == "" or type(callback) ~= "function" then return false end
  frameRegistryObservers[owner] = callback
  return true
end

function GF.UnregisterFrameRegistryObserver(owner)
  if frameRegistryObservers[owner] == nil then return false end
  frameRegistryObservers[owner] = nil
  return true
end

local function NotifyFrameRegistryObservers(operation, frame, oldUnit, newUnit)
  if not frame or IsPreviewFrame(ShellFrame(frame), VisualFrame(frame)) then return end
  for _, callback in next, frameRegistryObservers do
    callback(operation, frame, oldUnit, newUnit)
  end
end

local function IsPriorityFrame(frame)
  if not frame then return false end
  if frame._msufGFPriorityFrame == true then return true end
  local shell = ShellFrame(frame)
  if shell and shell._msufGFPriorityFrame == true then return true end
  local visual = VisualFrame(shell)
  return visual and visual._msufGFPriorityFrame == true or false
end
GF.IsPriorityFrame = IsPriorityFrame

local function EnsureGroupVisual(shell)
  if not shell then return nil end
  local visual = shell
  visual._msufSecureShell = nil
  visual._msufIsGroupFrame = true
  shell._msufVisualFrame = visual
  shell._msufIsGroupFrameShell = true
  return visual
end

-- Group-frame tooltip handlers, assigned in the do-block lower in this file
-- (they need StoredAttrUnit). The file loads fully before any group child is
-- created, so these upvalues are non-nil by the time EnsureMouseoverHooks runs.
local GroupShowTooltip, GroupHideTooltip

local function EnsureMouseoverHooks(frame)
  if not (frame and frame.HookScript) or frame._msufGFMouseoverHighlightHooked == true then return end
  if Highlight then
    frame:HookScript("OnEnter", Highlight.GroupEnter)
    frame:HookScript("OnLeave", Highlight.GroupLeave)
  end
  frame:HookScript("OnEnter", GroupShowTooltip)
  frame:HookScript("OnLeave", GroupHideTooltip)
  frame._msufGFMouseoverHighlightHooked = true
end

local function RegisterDefaultClicks(frame)
  if InCombat() then return end
  if frame and frame.RegisterForClicks and frame._msufGFClicksRegistered ~= true then
    frame:RegisterForClicks("AnyUp")
    frame._msufGFClicksRegistered = true
  end
end

function GF.RegisterClickCastFrame(frame)
  RegisterDefaultClicks(frame)
  if not frame then return false end
  ClickCastFrames = type(ClickCastFrames) == "table" and ClickCastFrames or {}
  ClickCastFrames[frame] = true
  frame._msufGFClickCastRegistered = true
  return true
end

function GF.UnregisterClickCastFrame(frame)
  if not frame then return false end
  local frames = ClickCastFrames
  if type(frames) == "table" then frames[frame] = nil end
  frame._msufGFClickCastRegistered = nil
  return true
end

local function StoredAttrUnit(frame)
  local value = attrUnit[frame]
  if value == NO_UNIT then return nil end
  if value ~= nil then return value end
  return frame and frame.MSUFUnitKey or nil
end

-- Group-frame tooltip on hover (party/raid). A short hover-delay debounce means
-- sweeping the cursor across many raid frames never builds a tooltip for a
-- frame the mouse only passes over -- only the frame it settles on pays the
-- gt:SetUnit cost. All mode/anchor/dedupe and the NEVER fast-path live in
-- Tooltips.ShowUnit; the unit token comes from the adapter's own cached
-- attribute index (StoredAttrUnit), so there is no secure read per hover.
do
  -- One debounced scheduler key; each hover moves its deadline.
  local Scheduler = MSUF.Scheduler
  local HOVER_KEY = "MSUF_GF_TOOLTIP_HOVER"
  local HOVER_DELAY = 0.12
  local pendingFrame, pendingToken

  local function TooltipAllowed()
    local tooltips = MSUF.Tooltips
    return not tooltips or type(tooltips.Allowed) ~= "function" or tooltips.Allowed()
  end

  local function IsHovered(frame)
    local portrait = frame.MSUFPortraitClickTarget
    return portrait and portrait._msufPortraitHovered or not frame.IsMouseOver or frame:IsMouseOver()
  end

  local function TimerCallback()
    local frame, token = pendingFrame, pendingToken
    if not frame then return end
    pendingFrame, pendingToken = nil, nil
    if frame._msufGFTooltipToken ~= token or not IsHovered(frame) then return end
    local tooltips = MSUF.Tooltips
    if tooltips and not tooltips.hoverInert and tooltips.ShowUnit then
      tooltips.ShowUnit(frame, StoredAttrUnit(frame))
    end
  end

  GroupShowTooltip = function(self)
    -- Combat fast-path: hoverInert is true when a tooltip cannot show right now
    -- (NEVER, or OOC in combat), so an in-combat hover in those modes costs one
    -- field read and returns before TooltipAllowed / scheduling any timer.
    local tooltips = MSUF.Tooltips
    if not tooltips or tooltips.hoverInert then return end
    if not TooltipAllowed() then
      if tooltips.TrackUnitHover then tooltips.TrackUnitHover(self, StoredAttrUnit(self)) end
      return
    end
    local token = (self._msufGFTooltipToken or 0) + 1
    self._msufGFTooltipToken = token
    pendingFrame, pendingToken = self, token
    Scheduler.ScheduleAfter(HOVER_KEY, HOVER_DELAY, TimerCallback)
  end

  GroupHideTooltip = function(self)
    local tooltips = MSUF.Tooltips
    if not tooltips or tooltips.hoverInert then return end
    self._msufGFTooltipToken = (self._msufGFTooltipToken or 0) + 1
    if pendingFrame == self then
      pendingFrame, pendingToken = nil, nil
      Scheduler.CancelScheduled(HOVER_KEY)
    end
    if tooltips.HideUnit then tooltips.HideUnit(self) end
  end

  --- A roster change can hand the hovered button to another player, with or without a new unit token, while the open
  --- tooltip still describes the old one. Close it first: ShowUnit keeps a Game tooltip that shows the same token.
  function GF.RefreshHoveredTooltip()
    local tooltips = MSUF.Tooltips
    local frame = tooltips.PanelOwner()
    if not (frame and frame._msufIsGroupFrame) then return end
    local unit = StoredAttrUnit(frame)
    if unit and not IsHovered(frame) then return end
    tooltips.HideUnit(frame)
    tooltips.ShowUnit(frame, unit)
  end
end

local function RemovePriorityUnitIndex(frame, unit)
  if not (frame and IsUnitToken(unit)) then return end
  local buckets = GF.priorityUnitFrames
  local bucket = buckets and buckets[unit]
  if not (bucket and bucket[frame] == true) then return end
  bucket[frame] = nil
  if next(bucket) == nil then
    buckets[unit] = nil
    if next(buckets) == nil then GF.priorityUnitFrames = nil end
  end
end

local function AddPriorityUnitIndex(frame, unit)
  local buckets = GF.priorityUnitFrames
  if not buckets then
    buckets = {}
    GF.priorityUnitFrames = buckets
  end
  local bucket = buckets[unit]
  if not bucket then
    bucket = setmetatable({}, { __mode = "k" })
    buckets[unit] = bucket
  end
  bucket[frame] = true
end

local function IndexFrameUnit(frame, unit)
  if not frame then return end
  -- Menu and Edit Mode samples show sample tokens ("player"); they never own
  -- the unit index, or the live frame's status, ready-check and aura requests
  -- reach the sample (and its release leaves the live frame unindexed).
  if IsPreviewFrame(ShellFrame(frame), VisualFrame(frame)) then unit = nil end
  local old = frame._msufGFIndexedUnit
  local wasPriority = frame._msufGFIndexedPriority == true
  local isPriority = IsPriorityFrame(frame)
  if IsUnitToken(old)
    and (not IsUnitToken(unit) or old ~= unit or wasPriority ~= isPriority) then
    if wasPriority then
      RemovePriorityUnitIndex(frame, old)
    elseif GF.unitFrames[old] == frame then
      GF.unitFrames[old] = nil
    end
  end
  if IsUnitToken(unit) then
    if isPriority then
      AddPriorityUnitIndex(frame, unit)
      frame._msufGFIndexedPriority = true
    else
      GF.unitFrames[unit] = frame
      frame._msufGFIndexedPriority = nil
    end
    frame._msufGFIndexedUnit = unit
  else
    frame._msufGFIndexedUnit = nil
    frame._msufGFIndexedPriority = nil
  end
end

local function UnindexFrameUnit(frame)
  if not frame then return end
  local indexed = frame._msufGFIndexedUnit
  if IsUnitToken(indexed) then
    if frame._msufGFIndexedPriority == true then
      RemovePriorityUnitIndex(frame, indexed)
    elseif GF.unitFrames[indexed] == frame then
      GF.unitFrames[indexed] = nil
    end
  end
  frame._msufGFIndexedUnit = nil
  frame._msufGFIndexedPriority = nil
end

local function TrackFrame(frame, unit)
  if not frame then return end
  local wasTracked = GF.frames[frame] == true
  local oldUnit = frame._msufGFIndexedUnit
  if frame._msufGFInFrameList ~= true then
    frame._msufGFInFrameList = true
    GF.frameList[#GF.frameList + 1] = frame
  end
  GF.frames[frame] = true
  IndexFrameUnit(frame, unit or frame.MSUFUnitKey)
  local newUnit = frame._msufGFIndexedUnit
  if not wasTracked or oldUnit ~= newUnit then
    NotifyFrameRegistryObservers("track", frame, oldUnit, newUnit)
  end
end

function GF.PortraitMouseEnter(frame)
  if Highlight then Highlight.GroupEnter(frame) end
  GroupShowTooltip(frame)
end

function GF.PortraitMouseLeave(frame)
  if Highlight then Highlight.GroupLeave(frame) end
  GroupHideTooltip(frame)
end
GF.TrackFrame = TrackFrame

function GF.FrameForUnit(unit)
  if not IsUnitToken(unit) then return nil end
  local frame = GF.unitFrames and GF.unitFrames[unit]
  if frame and frame.MSUFUnitKey == unit then return frame end
  return nil
end

--- Visit the authoritative group frame followed by exact tracked priority
--- duplicates for a plain unit token. The common no-duplicate path allocates
--- nothing and performs no frame-list scan. Return true when any callback
--- reports successful handling, matching GF.ForEachFrame semantics.
function GF.ForEachFrameForUnit(unit, fn, ...)
  if not IsUnitToken(unit) or type(fn) ~= "function" then return false end
  local any = false
  local primary = GF.FrameForUnit(unit)
  if primary and GF.frames[primary] == true then
    if fn(primary, unit, ...) == true then any = true end
  end

  local bucket = GF.priorityUnitFrames and GF.priorityUnitFrames[unit]
  if not bucket then return any end
  for frame in next, bucket do
    if frame ~= primary
      and GF.frames[frame] == true
      and frame._msufGFIndexedPriority == true
      and frame._msufGFIndexedUnit == unit
      and frame.MSUFUnitKey == unit
      and IsPriorityFrame(frame) then
      if fn(frame, unit, ...) == true then any = true end
    end
  end
  return any
end

--- Resolve a PARTY_MEMBER_ENABLE/DISABLE target only when the secure child,
--- adapter index and visual binding all agree on the exact same plain token.
--- Core falls back to a full group barrier for every non-exact result.
local function IsExactLifecycleFrame(frame, unit)
  if not frame
    or GF.frames[frame] ~= true
    or frame.MSUFUnitKey ~= unit
    or frame._msufGFIndexedUnit ~= unit
    or frame._msufGFIsPreviewFrame == true then
    return false
  end
  local shell = ShellFrame(frame)
  if shell and shell._msufGFIsPreviewFrame == true then return false end
  if shell and shell.GetAttribute then
    local secureUnit = shell:GetAttribute(UNIT_ATTR)
    if not IsUnitToken(secureUnit) or secureUnit ~= unit then return false end
  end
  return true
end

function GF.ResolveLifecycleFrame(unit)
  if unitIndexRebindDepth > 0 or not IsUnitToken(unit) then
    return nil, false
  end
  local primary = GF.unitFrames and GF.unitFrames[unit]
  if primary then
    if not IsExactLifecycleFrame(primary, unit) then
      -- A stale authoritative index is a rebind hazard even when a priority
      -- copy already looks current. Force Core's full correctness barrier.
      return nil, false
    end
    local priorityBucket = GF.priorityUnitFrames and GF.priorityUnitFrames[unit]
    if priorityBucket then
      local foundPriority
      for frame in next, priorityBucket do
        if GF.frames[frame] == true and frame._msufGFIndexedPriority == true then
          if not IsExactLifecycleFrame(frame, unit) or not IsPriorityFrame(frame) then
            return nil, false
          end
          foundPriority = true
        end
      end
      if not foundPriority then return nil, false end
    end
    return primary, true
  end

  -- A priority header may legitimately expose a member that the active main
  -- header filters out. Accept that exact duplicate-only target, but require
  -- every live duplicate in its bucket to agree with the secure unit binding.
  local bucket = GF.priorityUnitFrames and GF.priorityUnitFrames[unit]
  if not bucket then return nil, false end
  local exact
  for frame in next, bucket do
    if GF.frames[frame] == true and frame._msufGFIndexedPriority == true then
      if not IsExactLifecycleFrame(frame, unit) or not IsPriorityFrame(frame) then
        return nil, false
      end
      exact = exact or frame
    end
  end
  return exact, exact ~= nil
end

local function MarkApplied(frame, kind, unit, spec)
  local power = spec and spec.power
  appliedSerial[frame] = spec and spec._msufGFCompileSerial or 0
  appliedUnit[frame] = unit
  appliedKind[frame] = kind
  appliedWidth[frame] = spec and spec.width or 0
  appliedHeight[frame] = spec and spec.height or 0
  appliedPowerEnabled[frame] = power and power.enabled == true
end

local function SameApplied(frame, kind, unit, spec)
  local power = spec and spec.power
  return frame
    and frame.MSUFSpec
    and frame._msufElementApplyFailed ~= true
    and appliedSerial[frame] == (spec and spec._msufGFCompileSerial or 0)
    and appliedUnit[frame] == unit
    and appliedKind[frame] == kind
    and appliedWidth[frame] == (spec and spec.width or 0)
    and appliedHeight[frame] == (spec and spec.height or 0)
    -- Per-role enablement is frame-owned and mutates without bumping the
    -- shared kind serial. Height itself is config-owned by that serial.
    and appliedPowerEnabled[frame] == (power and power.enabled == true)
end

--- Settings refreshed in place keep the compile serial. The frames such a refresh leaves out (free buttons and the
--- samples of Edit Mode) drop their applied serial, so their next bind or preview paint applies them.
function GF.ForgetUnrefreshedFrames(kind)
  local editMode = MSUF_UnitEditModeActive == true
  for i = 1, #GF.frameList do
    local frame = GF.frameList[i]
    if (GF.frames[frame] ~= true or (editMode and frame._msufGFIsPreviewFrame)) and (not kind or frame._msufGFKind == kind) then
      appliedSerial[frame] = nil
    end
  end
end

local function NotifyGroupRangeUnitIdentity(frame)
  local update = frame and frame._msufUpdateGroupRangeFade
  if type(update) == "function" then
    update(frame, UNIT_CHANGED_REASON, frame.MSUFUnitKey)
  end
end

local function RefreshGroupUnitState(frame, reason)
  local refresh = UF and UF.RefreshGroupFrameState
  if type(refresh) == "function" then
    return refresh(frame, reason or UNIT_CHANGED_REASON)
  end
  if UF and UF.RunLeanIdentity then UF.RunLeanIdentity(frame, reason or UNIT_CHANGED_REASON) end
  NotifyGroupRangeUnitIdentity(frame)
  return false
end

local function FlushDeferredHeaderOnShow(frame, structureApplied)
  if not frame then return false end
  local deferred = frame._msufGFHeaderOnShowDeferred == true
  frame._msufGFHeaderOnShowDeferred = nil
  if deferred and structureApplied ~= true then
    RefreshGroupUnitState(frame, "MSUF_GF_ONSHOW")
  end
  local flushRange = UF and UF.FlushDeferredGroupRangeSettle
  if type(flushRange) == "function" then flushRange(frame) end
  return deferred
end

local function DiscardDeferredHeaderOnShow(frame)
  if not frame then return end
  frame._msufGFHeaderOnShowDeferred = nil
  local discardRange = UF and UF.DiscardDeferredGroupRangeSettle
  if type(discardRange) == "function" then discardRange(frame) end
end

function GF.RebindGroupHotRuntime(frame)
  if UF and UF.OptimizeFrameHotpaths then UF.OptimizeFrameHotpaths(frame) end
  return nil
end

--- shapePass: the group shape callback, when the caller runs it after this apply. New prediction bars wait for it then.
function GF.ApplyStructureSpec(frame, spec, reason, mask, shapePass)
  if shapePass then frame._msufShapePassFollows = true end
  local applied = UF.ApplySpec(frame, spec, reason or UNIT_STRUCTURE_REASON, mask or BASIC_GROUP_MASK)
  if shapePass then
    local waiting = frame._msufShapePassFollows
    frame._msufShapePassFollows = nil
    if applied ~= true and waiting == "prediction" then UF.Surface.OnVisualChanged(frame, waiting) end
  end
  if applied ~= true then return false end
  GF.RebindGroupHotRuntime(frame, spec)
  frame._msufGFRoleOverlayEnabled = spec.power.enabled
  -- A whole visual pass applied this compile: the next header scan has nothing left to build.
  if appliedSerial[frame] and (mask == GF.Metadata.MASK_VISUAL or mask == true) then
    appliedSerial[frame], appliedPowerEnabled[frame] = spec._msufGFCompileSerial, spec.power.enabled == true
  end
  return true
end

local function ConfigureSecureClicks(frame)
  if not (frame and frame.SetAttribute) or InCombat() then return false end
  if secureClicksConfigured[frame] == true then return true end
  frame:SetAttribute("type1", nil)
  frame:SetAttribute("*type1", "target")
  if UF then
    UF.AttachSecureUnitMenu(frame)
  else
    frame:SetAttribute("type2", nil)
    frame:SetAttribute("*type2", "togglemenu")
    frame:SetAttribute("*clickbutton2", nil)
  end
  secureClicksConfigured[frame] = true
  return true
end

local function SetButtonBasics(shell, visual, unit, spec)
  local preview = IsPreviewFrame(shell, visual)
  shell._msufIsGroupFrameShell = true
  shell.MSUFUnitKey = unit
  shell.unitKey = unit
  visual._msufIsGroupFrame = true
  visual.MSUFUnitKey = unit
  visual.unitKey = unit
  if preview then
    -- Preview buttons are visual-only. Keep them out of ClickCastFrames and do
    -- not configure secure/default click handling that can never be used while
    -- mouse input is disabled.
    GF.UnregisterClickCastFrame(shell)
  else
    ConfigureSecureClicks(shell)
    if spec and spec.groupLayout and spec.groupLayout.clickCastEnabled == false then
      GF.UnregisterClickCastFrame(shell)
      RegisterDefaultClicks(shell)
    else
      GF.RegisterClickCastFrame(shell)
    end
  end
  if shell.SetSize and not InCombat() then
    local w = spec and spec.width
    local h = spec and spec.height
    local sizeChanged = w and h and (shell._msufGFWidth ~= w or shell._msufGFHeight ~= h)
    if sizeChanged then
      shell:SetSize(w, h)
      shell._msufGFWidth = w
      shell._msufGFHeight = h
      if visual ~= shell and visual.SetSize then
        visual:SetSize(w, h)
      end
    end
  end
  if not preview then
    RegisterDefaultClicks(shell)
  end
end

function GF.UntrackFrame(frame)
  if not frame then return end
  local shell = ShellFrame(frame)
  local visual = VisualFrame(shell)
  local wasTracked = GF.frames[visual] == true
  local oldUnit = visual and visual._msufGFIndexedUnit
  GF.UnregisterClickCastFrame(shell)
  if UF and UF.DetachFrame then UF.DetachFrame(visual) end
  if UF and UF.DisablePingCompatibility then UF.DisablePingCompatibility(shell) end
  GF.frames[visual] = nil
  UnindexFrameUnit(visual)
  attrUnit[shell] = nil
  childKind[shell] = nil
  appliedSerial[visual] = nil
  -- DetachFrame hides numeric regions. Recheck their layout on the next bind.
  visual._msufTextLayoutRevision = false
  appliedUnit[visual] = nil
  appliedKind[visual] = nil
  appliedWidth[visual] = nil
  appliedHeight[visual] = nil
  secureClicksConfigured[shell] = nil
  visual._msufGFInFrameList = nil
  for i = #GF.frameList, 1, -1 do
    if GF.frameList[i] == visual then table_remove(GF.frameList, i) end
  end
  if wasTracked or oldUnit ~= nil then
    NotifyFrameRegistryObservers("untrack", visual, oldUnit, nil)
  end
end

local function SuspendUnitBinding(frame)
  if not frame then return end
  local shell = ShellFrame(frame)
  local visual = VisualFrame(shell)
  local wasTracked = GF.frames[visual] == true
  local oldUnit = visual and visual._msufGFIndexedUnit
  -- Secure headers recycle children. Once a child has no unit, its old
  -- RegisterUnitEvent subscriptions must not keep crossing into Lua for the
  -- previous party/raid token; the normal rebind path rebuilds them exactly.
  if visual and visual.UnregisterAllEvents then visual:UnregisterAllEvents() end
  GF.frames[visual] = nil
  UnindexFrameUnit(visual)
  appliedUnit[visual] = nil
  visual._msufEventRouteUnit = nil
  attrUnit[shell] = NO_UNIT
  if visual then
    visual.MSUFUnitKey = nil
    visual.unitKey = nil
    local state = visual._msufUnitState
    if state then
      state.rezzClassUnit, state.rezzClassUntil, state.rezzHealthPending = nil, nil, nil
      state.rezzClassRosterRevision, state.rezzBindingChanged = nil, nil
      state.rezzMemberGUID, state.rezzMemberName, state.rezzMemberRealm = nil, nil, nil
    end
    DiscardDeferredHeaderOnShow(visual)
    NotifyGroupRangeUnitIdentity(visual)
  end
  if wasTracked or oldUnit ~= nil then
    NotifyFrameRegistryObservers("suspend", visual, oldUnit, nil)
  end
end

local function ApplyUnitFrame(frame, kind, unit, reason, applyMask, forceApply)
  if not (frame and kind and IsUnitToken(unit) and GF.CompileSpec) then return false end
  local shell = ShellFrame(frame)
  local visual = EnsureGroupVisual(shell)
  if not visual then return false end
  EnsureMouseoverHooks(shell)
  childKind[shell] = kind
  shell._msufGFKind = kind
  visual._msufGFKind = kind
  visual.configKey = "gf_" .. kind

  local spec = GF.CompileSpec(kind, visual, unit)
  if not spec then
    FlushDeferredHeaderOnShow(visual, false)
    return false
  end
  UF.SetFrameSpec(visual, spec, unit)
  SetButtonBasics(shell, visual, unit, spec)

  if forceApply ~= true and SameApplied(visual, kind, unit, spec) then
    attrUnit[shell] = unit
    TrackFrame(visual, unit)
    if not FlushDeferredHeaderOnShow(visual, false)
      and (reason == "UNIT_CHANGED" or reason == UNIT_CHANGED_REASON) then
      RefreshGroupUnitState(visual, UNIT_CHANGED_REASON)
    end
    return true
  end

  UF.AttachFrame(visual, { scope = "group" })
  local rounded = Public.RoundedUF_OnGroupFrameApplied
  local applied = GF.ApplyStructureSpec(visual, spec,
    reason == "UNIT_CHANGED" and UNIT_CHANGED_REASON or (reason or UNIT_STRUCTURE_REASON), applyMask or BASIC_GROUP_MASK, rounded)
  if applied ~= true then return false end
  MarkApplied(visual, kind, unit, spec)
  attrUnit[shell] = unit
  TrackFrame(visual, unit)
  FlushDeferredHeaderOnShow(visual, true)
  -- Rounded masks otherwise arrive only through bulk ApplyAll passes; a visual
  -- built after the startup pass (login roster races, later joins) must adopt
  -- them itself. The callback is nil while the module is disabled and defers
  -- to the regen edge in combat.
  if rounded then rounded(visual, kind) end
  return true
end

function GF.ApplyButton(frame, kind, reason)
  if not frame then return false end
  local unit = frame.GetAttribute and frame:GetAttribute("unit") or frame.MSUFUnitKey
  if not IsUnitToken(unit) then
    SuspendUnitBinding(frame)
    return false
  end
  return ApplyUnitFrame(frame, kind or frame._msufGFKind or "party", unit, reason)
end

--- Preview-only targeted apply. Live group refreshes already use the same dirty
--- mask resolver through Group_Runtime; this entry point lets cached menu/edit
--- preview frames keep that precision without changing the normal button path.
--- Unknown masks deliberately fall back to the full group mask.
function GF.ApplyPreviewButtonDirty(frame, kind, reason, dirtyMask)
  if not frame then return false end
  local unit = frame.GetAttribute and frame:GetAttribute("unit") or frame.MSUFUnitKey
  if not IsUnitToken(unit) then
    SuspendUnitBinding(frame)
    return false
  end
  local resolveMask = GF.ApplyMaskForDirtyMask
  local applyMask = type(resolveMask) == "function" and resolveMask(dirtyMask) or BASIC_GROUP_MASK
  return ApplyUnitFrame(frame, kind or frame._msufGFKind or "party", unit, reason, applyMask, true)
end

--- The alpha settings of a scene frame that ignores the out-of-combat fade: its spec gets an alpha table of its own
--- that inherits every other setting from the compiled one. The compiled spec itself is shared and stays untouched.
local function SceneAlphaLane(frame, spec, ignoreOocFade)
  local compiled = frame._msufGFSpecBase and frame._msufGFSpecBase.alpha
  local own = rawget(spec, "alpha")
  if ignoreOocFade ~= true or not (compiled and compiled.oocFade == true) then
    if own ~= nil then spec.alpha = nil end
    return
  end
  if own == nil then
    own = setmetatable({}, { __index = compiled })
    spec.alpha = own
  else
    getmetatable(own).__index = compiled
  end
  own.oocFade = false
end

-- Shape swatches fit one frame, including its power bar, inside the card.
local function EmbeddedBarPreviewSpec(frame, spec)
  local preview = frame._msufGFBarPreviewSpec
  if not preview then
    local power = setmetatable({ detached = false, embed = true }, {})
    preview = setmetatable({ power = power }, {})
    frame._msufGFBarPreviewSpec = preview
  end
  getmetatable(preview).__index = spec
  getmetatable(preview.power).__index = spec.power
  preview.power.height = math.max(1, math.min(spec.power.height, spec.height - 1))
  return preview
end

--- A preview scene frame is a paint target that holds no unit: it compiles for its sample role, applies the
--- element layout and never subscribes to, registers with or queries the live roster (see GF.NewPreviewScene).
--- ignoreOocFade: the owner's window is always open out of combat, so the scene shows no out-of-combat fade.
function GF.ApplySceneButton(frame, kind, dirtyMask, ignoreOocFade)
  if not (frame and kind and GF.CompileSpec) then return false end
  local spec = GF.CompileSpec(kind, frame, GF.PreviewSampleRole(frame), frame._msufPreviewScene)
  if not spec then return false end
  SceneAlphaLane(frame, spec, ignoreOocFade)
  local owner = frame._msufPreviewScene
  if owner and owner.barOnly then spec = EmbeddedBarPreviewSpec(frame, spec) end
  frame._msufIsGroupFrame = true
  frame._msufGFKind = kind
  UF.SetFrameSpec(frame, spec)
  if UF.ApplySceneSpec(frame, spec, dirtyMask ~= nil and GF.ApplyMaskForDirtyMask(dirtyMask) or BASIC_GROUP_MASK) ~= true then
    return false
  end
  GF.RebindGroupHotRuntime(frame, spec)
  -- The Rounded owner applies the active shape or releases a reused frame's leftover shape.
  local decorator = UF.Decorators and UF.Decorators.RoundedFrames
  local rounded = decorator and decorator.ApplyGroupScene
  if rounded then rounded(frame, kind) end
  return true
end

local ROLE_OVERLAY_ELEMENTS = { "Health", "Power", "Text", "PowerText", "GroupVisuals" }

function GF.RefreshFrameRoleOverlay(frame, withoutRoleIcon)
  local spec = frame and frame.MSUFSpec
  if not spec or (withoutRoleIcon and spec.status.role.enabled) then return end
  -- The compiler mutates the reusable overlay. Compare with the last committed
  -- power state so an unchanged retry cannot skip a failed apply.
  local enabled = frame._msufGFRoleOverlayEnabled
  spec = GF.CompileSpec(frame._msufGFKind, frame, frame.MSUFUnitKey)
  if enabled == spec.power.enabled then return end
  local applied = UF.ApplyElementsToFrame(frame, ROLE_OVERLAY_ELEMENTS, spec, UNIT_CHANGED_REASON)
  if applied == true then frame._msufGFRoleOverlayEnabled = spec.power.enabled end
  if InCombat() then GF.MarkDirty(frame, GF.DIRTY_GEOMETRY + GF.DIRTY_LAYOUT) end
  return applied
end

local function RunChildUnitRebind(_, _, self, visual, rawUnit, oldUnit, kind)
  if rawUnit == NO_UNIT then
    SuspendUnitBinding(self)
    return
  end

  if oldUnit == rawUnit and visual and visual.MSUFSpec and appliedUnit[visual] == rawUnit then
    -- SecureGroupHeader rewrites unchanged partyN attributes on roster updates.
    -- Treat that write as the event-driven catch-up barrier instead of dropping
    -- it; raid frames catch up in the shared roster settle after native headers.
    -- Headers rewrite attributes in per-frame sweeps (several writes per child
    -- per roster/scenario tick), and each catch-up is a FULL compiled lifecycle
    -- pass. One catch-up per rendered frame per visual keeps the barrier
    -- semantics at a fraction of the cost; GetTime is frame-constant.
    if (kind or visual._msufGFKind) == "party" or IsPriorityFrame(visual) then
      local now = GetTime and GetTime()
      if now == nil or visual._msufGFCatchupFrameStamp ~= now then
        visual._msufGFCatchupFrameStamp = now
        RefreshGroupUnitState(visual, UNIT_CHANGED_REASON)
      end
    end
    return
  end

  if not (visual and visual.MSUFSpec) then
    ApplyUnitFrame(self, kind or "party", rawUnit, "UNIT_CHANGED")
    return
  end

  local currentKind = kind or visual._msufGFKind or "party"
  local currentBase = GF.CompileSpec(currentKind)
  if currentBase and appliedSerial[visual] ~= currentBase._msufGFCompileSerial then
    ApplyUnitFrame(self, currentKind, rawUnit, "UNIT_CHANGED")
    return
  end

  if visual.MSUFUnitKey == rawUnit and oldUnit == rawUnit then
    visual.MSUFSpec.unit = rawUnit
    visual.MSUFUnitKey = rawUnit
    visual.unitKey = rawUnit
    self.MSUFUnitKey = rawUnit
    self.unitKey = rawUnit
    attrUnit[self] = rawUnit
    appliedUnit[visual] = rawUnit
    if kind then appliedKind[visual] = kind end
    TrackFrame(visual, rawUnit)
    RefreshGroupUnitState(visual, UNIT_CHANGED_REASON)
    GF.RefreshFrameRoleOverlay(visual, true)
    return
  end

  visual.MSUFSpec.unit = rawUnit
  if UF.OnUnitChanged then
    if UF.OnUnitChanged(visual, oldUnit, rawUnit) == false then return end
  else
    visual.MSUFUnitKey = rawUnit
    visual.unitKey = rawUnit
  end
  self.MSUFUnitKey = rawUnit
  self.unitKey = rawUnit
  visual.MSUFUnitKey = rawUnit
  GF.RefreshFrameRoleOverlay(visual, true)
  attrUnit[self] = rawUnit
  appliedUnit[visual] = rawUnit
  if kind then appliedKind[visual] = kind end
  TrackFrame(visual, rawUnit)
end

local function RunOpenWorldChildUnitRebind(_, _, self, visual, rawUnit, oldUnit, kind)
  -- Retired children still carry a spec, but DetachFrame removed their live
  -- elements and routing. A first apply that failed also has no applied serial.
  if rawUnit ~= NO_UNIT and appliedSerial[visual] == nil and not IsPriorityFrame(visual) then
    GF.QueueCombatRosterBinding(self, kind or "party")
    return
  end
  return RunChildUnitRebind(nil, nil, self, visual, rawUnit, oldUnit, kind)
end

-- A loading screen can discard a pending first paint while the secure button
-- keeps its unit. Resume from the current header, including recycled children.
function GF.QueueUnappliedHeaderChildren(header)
  if not header:IsShown() then return end
  local index = 1
  local child = header:GetAttribute("child1")
  while child do
    if child:IsShown() then
      local unit = child:GetAttribute(UNIT_ATTR)
      if IsUnitToken(unit) and (appliedSerial[child] == nil or appliedUnit[child] ~= unit) then
        GF.QueueCombatRosterBinding(child, header._msufGFKind)
      end
    end
    index = index + 1
    child = header:GetAttribute("child" .. index)
  end
end

local rebindChild = RunChildUnitRebind
local suspendConsumptionAuraScan = MSUF.UFStatusRuntime and MSUF.UFStatusRuntime.SuspendConsumptionAuraScan

function GF.SetOpenWorldCombatRoster(enabled)
  GF._openWorldCombatRoster = enabled or nil
  rebindChild = enabled and RunOpenWorldChildUnitRebind or RunChildUnitRebind
  if suspendConsumptionAuraScan then suspendConsumptionAuraScan(enabled) end
end

local function OnChildAttributeChanged(self, name, value)
  if name ~= UNIT_ATTR then return end
  local visual = EnsureGroupVisual(self)
  local rawUnit = value
  if type(value) ~= "string" or value == "" then rawUnit = NO_UNIT end
  local oldUnit = StoredAttrUnit(self)
  local kind = childKind[self] or self._msufGFKind
  -- An unchanged non-priority raid child has no catch-up work or callbacks.
  -- Keep this frequent header rewrite outside the rebind turn.
  if oldUnit == rawUnit and visual and visual.MSUFSpec and appliedUnit[visual] == rawUnit
    and (kind or visual._msufGFKind) ~= "party" and not IsPriorityFrame(visual) then return end
  local previousDepth = unitIndexRebindDepth
  unitIndexRebindDepth = previousDepth + 1
  -- A cold rebind can fail after changing the visual but before indexing it.
  -- Keep the exact route locked only for this scope, including nested children:
  -- the rebind is its own turn, so the depth comes back also after a raise.
  MSUF.RunEach(ONE_TURN, rebindChild, self, visual, rawUnit, oldUnit, kind)
  unitIndexRebindDepth = previousDepth
end

local function InstallChildAttrHook(child, kind)
  if not (child and child.HookScript) then return end
  if kind then childKind[child] = kind end
  if attrHooked[child] then return end
  attrHooked[child] = true
  child:HookScript("OnAttributeChanged", OnChildAttributeChanged)
end

--- A header that draws another kind now takes its buttons along before it shows. The native update measures the first
--- button right after it wrote the units, and the unit hook sizes a button for the kind that button carries.
function GF.SetHeaderKind(header, kind)
  if header._msufGFKind == kind then return end
  header._msufGFKind = kind
  local index = 1
  local child = header:GetAttribute("child1")
  while child do
    childKind[child], child._msufGFKind = kind, kind
    index = index + 1
    child = header:GetAttribute("child" .. index)
  end
end

--- Called from the header's secure snippet (Headers.lua OnHeaderChildInit) for
--- every child SecureGroupHeader births, before the header writes its unit, in
--- and out of combat. HookScript is not protected, so the unit hook goes on at
--- birth: the unit write then builds the visual layer through
--- OnChildAttributeChanged -> ApplyUnitFrame, whose protected writes are all
--- combat-gated. Leaving out-of-combat births to the next-frame roster settle
--- lost them when PLAYER_REGEN_DISABLED landed in between: the settle then ran in
--- lockdown, deferred, and the child stayed an unstyled, clickable slot for the
--- whole fight. The settle scan still runs and finds these children applied.
--- The child template carries registerForClicks="AnyUp", and the snippet sets the
--- secure click attributes; the regen rescan re-asserts both.
function GF.AdoptHeaderChild(child, header)
  if not child then return false end
  local kind = header and header._msufGFKind
  if header and header._msufGFPriorityHeader == true then child._msufGFPriorityFrame = true end
  if kind then child._msufGFKind = kind end
  InstallChildAttrHook(child, kind)
  -- An attached target bar hangs on this button, and the pass that builds the bars may have run before this birth.
  if header == GF.headers.party and GF.RequestAttachedTargetsRefresh then GF.RequestAttachedTargetsRefresh() end
  return true
end

local function ScanOneChild(child, kind)
  if not (child and child.GetAttribute) then return false end
  InstallChildAttrHook(child, kind)
  -- 12.1.5 native pixel rounding of the child's own rect. A restricted handle
  -- has no SetRoundLayoutToNearestPixel, so the header snippet cannot set it;
  -- the first structure apply does (UF.ApplySpec), but one built in lockdown is
  -- refused and the regen rescan finds it applied. This scan is the "next normal
  -- configuration pass" the Kernel pixel-layout policy retries on; a done child
  -- returns after two field reads, and the Classic clients return at once.
  if PixelLayoutRegion and child._msufPixelLayoutTemplateVisited ~= "ready" then PixelLayoutRegion(child) end
  local unit = child:GetAttribute("unit")
  if not IsUnitToken(unit) then
    SuspendUnitBinding(child)
    return false
  end
  return ApplyUnitFrame(child, kind or child._msufGFKind or "party", unit, "MSUF_GF_SCAN"), true
end

--- One GetChildren() expansion per header: re-running it per child was
--- O(n^2) over a 40-button raid header on every roster settle.
local function ScanChildList(kind, ...)
  local found, failed = false, false
  for i = 1, select("#", ...) do
    local applied, bound = ScanOneChild((select(i, ...)), kind)
    found = applied or found
    if bound and applied ~= true then failed = true end
  end
  return found, failed
end

local function RunHeaderScan(_, _, batch, key, kind)
  if batch.auras then
    batch.auras.BeginTopologyBatch()
    batch.auraStarted = true
  end
  UF.BeginEventRegistrationBatch()
  local first = GF.headers[key]
  if not first then
    turnResult = false
    return
  end
  local found, failed = false, false
  if key == "raid" and first._msufRaidGroupIndex then
    for i = 1, first._msufRaidGroupCount do
      local header = GF.raidGroupHeaders[i]
      -- Retired blocks can retain old secure unit tokens until they are shown again.
      if header and header._msufPreservedGroupAllowed == true then
        local applied, partial = ScanChildList(kind, header:GetChildren())
        found, failed = applied or found, partial or failed
      end
    end
  else
    found, failed = ScanChildList(kind, first:GetChildren())
  end
  batch.failed = failed
  turnResult = found and not failed
end

local function EndHeaderScan(_, _, batch)
  if batch.auraStarted then
    -- EndTopologyBatch releases its depth before syncing native registrations.
    batch.auraStarted = false
    batch.auras.EndTopologyBatch()
  end
  UF.EndEventRegistrationBatch(batch.wasApplying)
  turnResult = true
end

local function FinishHeaderScan(batch)
  -- Closing aura topology can raise too: its own turn, so the outer
  -- registration flag comes back after it either way.
  MSUF.RunEach(ONE_TURN, EndHeaderScan, batch)
  UF._msufApplyingSpec = batch.wasApplying
  batch.finished = turnResult ~= ONE_TURN
  turnResult = ONE_TURN
end

function GF.ScanHeader(key, kind)
  local priorityHeader
  if key == "priority" then
    priorityHeader = GF.headers.priority
    if priorityHeader then priorityHeader._msufGFScanFailed = true end
  end
  local auras = MSUF.MSUF_Auras3
  local batchAuraTopology = auras
    and type(auras.BeginTopologyBatch) == "function"
    and type(auras.EndTopologyBatch) == "function"
  local batch = { wasApplying = UF._msufApplyingSpec, auras = batchAuraTopology and auras, failed = false }
  MSUF.RunEach(ONE_TURN, RunHeaderScan, batch, key, kind)
  local found = turnResult
  turnResult = ONE_TURN
  FinishHeaderScan(batch)
  local ok = found ~= ONE_TURN and batch.finished
  local success = ok and not batch.failed
  if priorityHeader then priorityHeader._msufGFScanFailed = not success end
  return ok and found, success
end

function GF.ForEachFrame(fn, includeHidden, a, b, c)
  if type(fn) ~= "function" then return false end
  local any, success = false, true
  for i = 1, #GF.frameList do
    local frame = GF.frameList[i]
    if frame and GF.frames[frame] == true and (includeHidden == true or not frame.IsShown or frame:IsShown()) then
      local result = fn(frame, frame.MSUFUnitKey, frame._msufGFKind, a, b, c)
      if result == true then any = true elseif result == false then success = false end
    end
  end
  return any, success
end
