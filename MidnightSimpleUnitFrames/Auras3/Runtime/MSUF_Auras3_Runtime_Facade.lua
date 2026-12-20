-- Auras3 runtime: Facade.
-- Stable public Auras3 API and UF element integration. This is the sole runtime entry surface; Blizzard retains UNIT_AURA ownership.
-- The factory runs once at addon load; dependency bindings are local upvalues on live paths.
local _, MSUF = ...
MSUF.Auras3RuntimeFactories = MSUF.Auras3RuntimeFactories or {}
local BULK_GROUP_BUDGET_MS = 6
-- A single-item turn isolates each queued owner, just like group header rebinds.
local GROUP_BUILD_TURN = { true }

local function TakeDeferredRuntime(A3)
    local all = A3._deferredAuraRuntimeAll == true
    local scopes = A3._deferredAuraRuntimeScopes
    local reason = A3._deferredAuraRuntimeReason or "AURAS3_DEFERRED"
    A3._deferredAuraRuntime = nil
    A3._deferredAuraRuntimeAll = nil
    A3._deferredAuraRuntimeScopes = nil
    A3._deferredAuraRuntimeReason = nil
    A3.InvalidateNativeVisualInputs()
    return all, scopes, reason
end

local function RefreshFrameDispelMasks(A3, MSUF, AuraRuntimeCombatBlocked, FrameDispelSignature)
    local changed = false
    local function RefreshFrame(frame)
        local root = frame and frame.Auras
        if not (root and root._msufA3Applied == true) then return end
        if root._msufA3DispelFrameSignature == FrameDispelSignature(frame) then return end
        changed = true
        if AuraRuntimeCombatBlocked() then
            A3._QueueDeferredAuraRuntime(frame.MSUFUnitKey, "AURAS3_ROUNDED_DISPEL_MASKS")
        else
            A3.RenderFrame(frame, "AURAS3_ROUNDED_DISPEL_MASKS")
        end
    end
    for _, frame in pairs(A3._runtimeFrames or {}) do RefreshFrame(frame) end
    local gf = MSUF.GF
    if gf and gf.ForEachFrame then gf.ForEachFrame(RefreshFrame, true) end
    return changed
end

local function InstallVisualInteractions(A3, MSUF, AuraRuntimeCombatBlocked, FrameDispelSignature)
    function A3.BeginNativeColorInteraction()
        if A3._nativeColorInteraction then A3.EndNativeColorInteraction(A3._nativeColorInteraction) end
        A3.InvalidateNativeVisualInputs()
        A3.GetNativeVisualSignature()
        A3._nativeColorInteractionSerial = (A3._nativeColorInteractionSerial or 0) + 1
        A3._nativeColorInteraction = A3._nativeColorInteractionSerial
        return A3._nativeColorInteraction
    end

    function A3.EndNativeColorInteraction(ticket)
        if not ticket or ticket ~= A3._nativeColorInteraction then return false end
        A3._nativeColorInteraction = nil
        A3.InvalidateNativeVisualInputs()
        return A3.RefreshAll()
    end

    function A3.RefreshNativeVisuals()
        A3.InvalidateNativeVisualInputs()
        if A3._nativeColorInteraction then return false end
        local token = A3.GetNativeVisualSignature()
        if A3._nativeVisualRefreshToken == token then return false end
        A3._nativeVisualRefreshToken = token
        return A3.ApplyFontsFromGlobal()
    end

    -- Native dispel regions are immutable. Re-fold their content before deciding
    -- whether a rounded apply actually needs to refresh the aura owners.
    function A3.RefreshRoundedDispelOverlayMasks()
        A3.InvalidateNativeVisualInputs()
        if A3._nativeColorInteraction then return false end
        local kit = MSUF.RoundedSurfaceKit
        local signature = kit and kit.DispelVisualSignature and kit.DispelVisualSignature() or "-"
        if A3._roundedDispelVisualSignature == signature then
            return RefreshFrameDispelMasks(A3, MSUF, AuraRuntimeCombatBlocked, FrameDispelSignature)
        end
        A3._roundedDispelVisualSignature = signature
        if AuraRuntimeCombatBlocked() then
            return A3._QueueDeferredAuraRuntime("shared", "AURAS3_ROUNDED_DISPEL_MASKS", true)
        end
        return A3.RefreshAll()
    end
end

MSUF.Auras3RuntimeFactories.Facade = function(addonName, MSUF, A3, UF, ExportPublic, dependencies)
local Runtime = A3.Runtime
local EffectPreview = Runtime.EffectPreview
local Facade = Runtime.Facade
local IdentityTopology = Runtime.IdentityTopology
local NativeApply = Runtime.NativeApply
local pairs = pairs
local tostring = tostring
local type = type
local ApplyAuraTooltipStyle = dependencies.Platform.ApplyAuraTooltipStyle
local ApplyConfig = dependencies.NativeApply.ApplyConfig
local AurasAreSecret = dependencies.Platform.AurasAreSecret
local CombatBlocked = MSUF.Util and MSUF.Util.InCombat
local importPending, importScopes

local bulkGroupPacingDepth = 0
local bulkGroupBudgetTick, bulkGroupBudgetStart
local bulkGroupBuiltThisTick = 0
local pendingGroupBuildQueue = {}
local pendingGroupBuildHead, pendingGroupBuildTail = 1, 0
local pendingGroupBuildSet = {}
local pendingGroupBuildReasons = {}
local pendingGroupBuildScheduled = false
local groupBuildCombatFrame
local FlushGroupAuraBuildQueue

local AuraRuntimeCombatBlocked = dependencies.Platform.AuraRuntimeCombatBlocked
local CreateClassPowerAuraSensor = dependencies.NativeApply.CreateClassPowerAuraSensor
local CreateFrame = dependencies.Platform.CreateFrame
local DrainDirectIdentityEventTopologyBatch = dependencies.IdentityTopology.DrainDirectIdentityEventTopologyBatch
local EMPTY_EVENTS = dependencies.Platform.EMPTY_EVENTS
local EnsureRoot = dependencies.NativeContract.EnsureRoot
local FrameAppliedConfigIsCurrent = dependencies.NativeContract.FrameAppliedConfigIsCurrent
local FrameAuraConfig = dependencies.GroupConfig.FrameAuraConfig
local HideState = dependencies.NativeApply.HideState
local IDENTITY_AURA_REFRESH_REASONS = dependencies.Schema.IDENTITY_AURA_REFRESH_REASONS
local InCombat = dependencies.Platform.InCombat
local InvalidateUnitRuntimeConfig = dependencies.UnitConfig.InvalidateUnitRuntimeConfig
local IsGroupFrame = dependencies.ConfigValues.IsGroupFrame
local MANAGED_UNITS = dependencies.Schema.MANAGED_UNITS
local NormalizeRuntimeUnit = dependencies.ConfigValues.NormalizeRuntimeUnit
local ReasonRequiresAuraApply = dependencies.NativeContract.ReasonRequiresAuraApply
local ResolveGroupFrameConfig = dependencies.GroupConfig.ResolveGroupFrameConfig
local RootAppliedConfigIsCurrent = dependencies.NativeContract.RootAppliedConfigIsCurrent
local RootCanReuseContainersForConfig = dependencies.NativeApply.RootCanReuseContainersForConfig
local RunNextFrame = dependencies.Platform.RunNextFrame

local function PacingCombatLocked()
    return InCombat() or (CombatBlocked and CombatBlocked() == true)
end

local function SetGroupBuildCombatFlush(active)
    if active then
        if not groupBuildCombatFrame then
            groupBuildCombatFrame = CreateFrame("Frame")
            groupBuildCombatFrame:SetScript("OnEvent", function(_, event)
                if event == "PLAYER_REGEN_DISABLED" then FlushGroupAuraBuildQueue(true) end
            end)
        end
        groupBuildCombatFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    elseif groupBuildCombatFrame then
        groupBuildCombatFrame:UnregisterEvent("PLAYER_REGEN_DISABLED")
    end
end

local function CancelQueuedGroupBuild(frame)
    if frame and pendingGroupBuildSet[frame] then
        pendingGroupBuildSet[frame] = nil
        pendingGroupBuildReasons[frame] = nil
    end
end

local function ClearPendingGroupBuildQueue()
    for i = pendingGroupBuildHead, pendingGroupBuildTail do
        local frame = pendingGroupBuildQueue[i]
        pendingGroupBuildQueue[i] = nil
        if frame then
            pendingGroupBuildSet[frame] = nil
            pendingGroupBuildReasons[frame] = nil
        end
    end
    pendingGroupBuildHead, pendingGroupBuildTail = 1, 0
    pendingGroupBuildScheduled = false
    SetGroupBuildCombatFlush(false)
end

local function DrainBulkGroupPacing()
    bulkGroupPacingDepth = 0
end

local function StartGroupBuildBudget()
    -- Raid and mythic raid, a coalesced refresh and an existing drain can all
    -- run in one rendered frame. Only a new frame earns another cold-build slice.
    local tick = GetTime and GetTime()
    if tick and bulkGroupBudgetTick == tick then return end
    bulkGroupBudgetTick = tick
    bulkGroupBudgetStart = debugprofilestop and debugprofilestop() or 0
    bulkGroupBuiltThisTick = 0
end

local function GroupBuildBudgetSpent()
    return bulkGroupBuiltThisTick > 0 and debugprofilestop
        and (debugprofilestop() - bulkGroupBudgetStart) >= BULK_GROUP_BUDGET_MS
end

local function EnqueueGroupAuraBuild(frame, reason)
    if not pendingGroupBuildSet[frame] then
        pendingGroupBuildTail = pendingGroupBuildTail + 1
        pendingGroupBuildQueue[pendingGroupBuildTail] = frame
        pendingGroupBuildSet[frame] = true
    end
    pendingGroupBuildReasons[frame] = reason
    if not pendingGroupBuildScheduled then
        SetGroupBuildCombatFlush(true)
        pendingGroupBuildScheduled = true
        RunNextFrame(FlushGroupAuraBuildQueue)
    end
end

local function BuildQueuedGroupFrame(_, _, frame, reason)
    local cfg = FrameAuraConfig(frame, frame.MSUFUnitKey)
    if not (cfg and cfg.enabled == true) then
        HideState(frame)
    elseif not FrameAppliedConfigIsCurrent(frame, reason, cfg) then
        bulkGroupBuiltThisTick = bulkGroupBuiltThisTick + 1
        ApplyConfig(frame, cfg, reason)
    end
end

FlushGroupAuraBuildQueue = function(forceAll)
    pendingGroupBuildScheduled = false
    if pendingGroupBuildHead > pendingGroupBuildTail then
        SetGroupBuildCombatFlush(false)
        return false
    end
    -- Profile imports and active color-picker drags both trigger a final
    -- RefreshAll on completion; drop partial queued work instead of painting
    -- mid-transaction or frozen-color state.
    if importPending or A3._nativeColorInteraction then
        ClearPendingGroupBuildQueue()
        return false
    end
    if AuraRuntimeCombatBlocked() then
        ClearPendingGroupBuildQueue()
        return A3._QueueDeferredAuraRuntime("group", "AURAS3_GROUP_PACED_COMBAT")
    end
    local drainAll = forceAll == true or PacingCombatLocked() or AurasAreSecret()
    if not drainAll then StartGroupBuildBudget() end
    local before = bulkGroupBuiltThisTick
    local depth = IdentityTopology.BeginDirectIdentityEventTopologyBatch()
    while pendingGroupBuildHead <= pendingGroupBuildTail do
        if not drainAll and GroupBuildBudgetSpent() then break end
        local frame = pendingGroupBuildQueue[pendingGroupBuildHead]
        pendingGroupBuildQueue[pendingGroupBuildHead] = nil
        pendingGroupBuildHead = pendingGroupBuildHead + 1
        if frame and pendingGroupBuildSet[frame] then
            local reason = pendingGroupBuildReasons[frame]
            pendingGroupBuildSet[frame] = nil
            pendingGroupBuildReasons[frame] = nil
            MSUF.RunEach(GROUP_BUILD_TURN, BuildQueuedGroupFrame, frame, reason)
        end
    end
    IdentityTopology.EndDirectIdentityEventTopologyBatch(depth and depth - 1)
    if pendingGroupBuildHead <= pendingGroupBuildTail then
        pendingGroupBuildScheduled = true
        RunNextFrame(FlushGroupAuraBuildQueue)
    else
        pendingGroupBuildHead, pendingGroupBuildTail = 1, 0
        SetGroupBuildCombatFlush(false)
    end
    return bulkGroupBuiltThisTick > before
end

local function BeginBulkGroupPacing()
    if bulkGroupPacingDepth == 0 then
        StartGroupBuildBudget()
        -- Safety net: if a script-budget abort skips EndBulkGroupPacing, clear
        -- the depth on the next frame so single-frame calls stay synchronous.
        RunNextFrame(DrainBulkGroupPacing)
    end
    bulkGroupPacingDepth = bulkGroupPacingDepth + 1
end

local function EndBulkGroupPacing()
    if bulkGroupPacingDepth > 0 then
        bulkGroupPacingDepth = bulkGroupPacingDepth - 1
    end
end

local function CanPaceGroupFrame(frame, cfg, reason)
    if bulkGroupPacingDepth <= 0 or not (frame and cfg and cfg.enabled == true and cfg.group == true) then
        return false
    end
    if frame._msufGFIsPreviewFrame == true or reason == "MSUF_UNIT_CHANGED_AURAS"
        or IDENTITY_AURA_REFRESH_REASONS[reason] == true then
        return false
    end
    if PacingCombatLocked() or AurasAreSecret() then return false end
    local loggedIn = IsLoggedIn
    if not (loggedIn and loggedIn() == true and debugprofilestop) then return false end
    if RootCanReuseContainersForConfig(frame.Auras, cfg) then return false end
    return true
end

-- UF.ApplySpec and a group header rebind can both bypass RefreshAll during
-- the importer. Let the queued pass rebuild these owners from the final
-- profile, including when a previously scoped import also changed a group.
local function ApplyFrameConfig(frame, cfg, reason)
    if importPending and cfg and cfg.enabled then
        CancelQueuedGroupBuild(frame)
        return A3.QueueProfileRefresh()
    end
    if CanPaceGroupFrame(frame, cfg, reason) then
        -- A fresh bulk refresh must not keep jumping ahead of waiting frames.
        if pendingGroupBuildScheduled or GroupBuildBudgetSpent() then
            EnqueueGroupAuraBuild(frame, reason)
            return true
        end
        CancelQueuedGroupBuild(frame)
        local ok = ApplyConfig(frame, cfg, reason)
        bulkGroupBuiltThisTick = bulkGroupBuiltThisTick + 1
        return ok
    end
    CancelQueuedGroupBuild(frame)
    return ApplyConfig(frame, cfg, reason)
end
InstallVisualInteractions(A3, MSUF, AuraRuntimeCombatBlocked, dependencies.NativeContract.FrameDispelSignature)

-- Static scenes share backend painters through this public module surface.
A3.PaintSceneEffects = EffectPreview.PaintScene
A3.ResolvePreviewLaneParent = dependencies.CustomConfig.ResolveLaneParentFrame

function A3.SetUnitFrameOwner(unit, frame, owns)
    if not unit then return end
    A3._unitFrameOwners = A3._unitFrameOwners or {}
    if owns and frame then
        A3._unitFrameOwners[unit] = frame
    elseif A3._unitFrameOwners[unit] == frame or frame == nil then
        A3._unitFrameOwners[unit] = nil
    end
end

function A3.EnableFrame(frame)
    if not (frame and frame.MSUFUnitKey and MANAGED_UNITS[frame.MSUFUnitKey]) then return false end
    local cfg = A3.ResolveUnitFrameConfig(frame.MSUFUnitKey, frame.MSUFSpec)
    if not (cfg and cfg.enabled) then
        HideState(frame)
        A3.SetUnitFrameOwner(frame.MSUFUnitKey, frame, false)
        return false
    end
    A3._runtimeFrames = A3._runtimeFrames or {}
    A3._runtimeFrames[frame.MSUFUnitKey] = frame
    A3.SetUnitFrameOwner(frame.MSUFUnitKey, frame, true)
    return ApplyFrameConfig(frame, cfg)
end

function A3.DisableFrame(frame)
    if not frame then return true end
    CancelQueuedGroupBuild(frame)
    HideState(frame)
    EffectPreview.HideDispelOverlayPreview(frame)
    local unit = frame.MSUFUnitKey
    if unit and A3._runtimeFrames and A3._runtimeFrames[unit] == frame then
        A3._runtimeFrames[unit] = nil
    end
    if unit then A3.SetUnitFrameOwner(unit, frame, false) end
    frame._msufA3UnitAuraOwner = nil
    return true
end

function A3.RenderFrame(frame, reason)
    if not frame then return false end
    local cfg
    local cfgReady = false

    if IDENTITY_AURA_REFRESH_REASONS[reason] == true then
        -- Group identity stays synchronous so roster builds settle in one pass,
        -- but never forces filter reconstruction: keep geometry/registration
        -- current and let the container's UNIT_AURA own aura content.
        if not cfgReady then cfg = FrameAuraConfig(frame, frame.MSUFUnitKey) end
        cfgReady = true
        if not (cfg and cfg.enabled == true) then
            CancelQueuedGroupBuild(frame)
            HideState(frame)
            return false
        end
        if RootAppliedConfigIsCurrent(frame.Auras, frame, cfg, nil)
            and NativeApply.RefreshAppliedNativeAuras(frame, false) then
            CancelQueuedGroupBuild(frame)
            return true
        end
        if AuraRuntimeCombatBlocked() then return false end
    end
    if not cfgReady then cfg = FrameAuraConfig(frame, frame.MSUFUnitKey) end
    if FrameAppliedConfigIsCurrent(frame, reason, cfg) then
        CancelQueuedGroupBuild(frame)
        NativeApply.RefreshAppliedNativeAuras(frame, false)
        return true
    end
    return ApplyFrameConfig(frame, cfg, reason)
end

A3.RenderUnitChangedFrame = function(frame, oldUnit, newUnit)
    if not frame then return false end
    local cfg = FrameAuraConfig(frame, frame.MSUFUnitKey)
    if not (cfg and cfg.enabled == true) then
        CancelQueuedGroupBuild(frame)
        HideState(frame)
        return false
    end
    local root = frame.Auras
    -- PTR 7: recreate is combat-legal; only the unloaded-addon case still bails.
    if AuraRuntimeCombatBlocked() and not RootCanReuseContainersForConfig(root, cfg) then
        return false
    end
    return ApplyFrameConfig(frame, cfg, "MSUF_UNIT_CHANGED_AURAS")
end

A3.OnFrameUnitChanged = A3.RenderUnitChangedFrame


function A3.RuntimeOwnsUnit(unit)
    unit = NormalizeRuntimeUnit(unit)
    return unit and A3._runtimeFrames and A3._runtimeFrames[unit] ~= nil or false
end

function Facade.EnsureDeferredAuraRuntimeDriver()
    if A3._deferredAuraRuntimeFrame then return A3._deferredAuraRuntimeFrame end
    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(self, event)
        if event ~= "PLAYER_REGEN_ENABLED" or InCombat() then return end
        self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        if A3._pixelLayoutPending then A3.RefreshPixelLayout() end
        local owners = A3._pendingOutlineOwners
        if owners then
            A3._pendingOutlineOwners = nil
            for owner, rebuild in pairs(owners) do
                UF.GetNormalOutlineBounds(owner)
                A3.RefreshOutlineLaneAnchors(owner)
                if type(rebuild) == "table" then
                    -- Only combat-born AuraSlots that captured the original raw
                    -- point need a fresh initializeFrame callback on their owner.
                    for container in pairs(rebuild) do container._msufA3StructuralSignature = nil end
                    if owner.Auras and owner.Auras._msufA3Applied then
                        A3.RenderFrame(owner, "AURAS3_OUTLINE_ANCHORS")
                    end
                end
            end
        end
        if type(Facade.FlushDeferredAuraRuntime) == "function" then Facade.FlushDeferredAuraRuntime() end
    end)
    A3._deferredAuraRuntimeFrame = frame
    return frame
end

-- The queue, the scope test and the preview group kind are shared with the
-- Classic backend in Auras3/MSUF_Auras3_Core.lua.
A3._deferredAuraDefaultReason = "AURAS3_DEFERRED"

function Facade.NotifyAuraColdpathPreview(reason, scope)
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(scope or "shared", reason or "AURAS3_PREVIEW") end
    local did = false
    reason = reason or "AURAS3_PREVIEW"
    -- Both preview owners load after Auras3 (Options on demand), so resolve them here.
    local refreshUnitPreview = MSUF.Optional("MSUF_UFPreview_RequestRefresh")
    if refreshUnitPreview then
        refreshUnitPreview(reason)
        did = true
    end
    local gf = Facade.GroupAPI and Facade.GroupAPI() or nil
    local kind, touchesGroup = A3._AuraPreviewGroupKind(scope)
    if touchesGroup and gf and type(gf.RefreshPreviewLayout) == "function" then
        gf.RefreshPreviewLayout(kind)
        did = true
    elseif touchesGroup then
        MSUF.Require("MSUF_GF_RefreshPreviewLayout", "Auras3/Runtime/MSUF_Auras3_Runtime_Facade.lua")()
        did = true
    end
    return did
end

local function RuntimeFrame(runtimeUnit)
    return (A3._runtimeFrames and A3._runtimeFrames[runtimeUnit])
        or (UF.GetFrame and UF.GetFrame(runtimeUnit))
        or (UF.frames and UF.frames[runtimeUnit])
        or _G["MSUF_" .. runtimeUnit]
end

Facade.ApplyRuntimeUnit = function(runtimeUnit)
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(runtimeUnit, "AURAS3_RUNTIME_UNIT") end
    local frame = RuntimeFrame(runtimeUnit)
    if not frame then return false end
    if UF.ApplyElementToFrame then
        UF.ApplyElementToFrame(frame, "Auras", frame.MSUFSpec, nil)
    else
        A3.EnableFrame(frame)
    end
    return true
end

function Facade.GroupAPI()
    return MSUF.GF
end

function Facade.ApplyGroupAuraFrame(frame, unit, kind)
    if not (frame and type(unit) == "string" and unit ~= "") then return false end
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(unit, "AURAS3_GROUP_FRAME") end
    frame._msufIsGroupFrame = true
    if kind then frame._msufGFKind = kind end
    if UF.ApplyElementToFrame then
        UF.ApplyElementToFrame(frame, "Auras", frame.MSUFSpec, nil)
    else
        A3.RenderFrame(frame)
    end
    return true
end

function Facade.RequestGroupKindNow(kind)
    local gf = Facade.GroupAPI()
    if not gf then return false end
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(kind or "group", "AURAS3_GROUP_KIND") end
    BeginBulkGroupPacing()
    if type(gf.RefreshVisuals) == "function" then
        local refreshed = gf.RefreshVisuals(kind, gf.DIRTY_AURAS) == true
        EndBulkGroupPacing()
        return refreshed
    end
    local didWork = false
    if type(gf.ForEachFrame) == "function" then
        didWork = gf.ForEachFrame(function(frame, frameUnit, frameKind)
            if kind == nil or frameKind == kind then
                return Facade.ApplyGroupAuraFrame(frame, frameUnit, frameKind)
            end
            return false
        end, true) == true
    end
    EndBulkGroupPacing()
    return didWork
end

local function ApplyRequestedGroupUnitFrame(frame, unit, gf)
    if type(gf.MarkDirty) == "function" then
        return gf.MarkDirty(frame, gf.DIRTY_AURAS) == true
    end
    return Facade.ApplyGroupAuraFrame(frame, unit, frame._msufGFKind) == true
end

function Facade.RequestGroupUnitNow(unit)
    local gf = Facade.GroupAPI()
    if not (gf and type(unit) == "string" and unit ~= "") then return false end
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(unit, "AURAS3_GROUP_UNIT") end
    if type(gf.ForEachFrameForUnit) == "function" then
        return gf.ForEachFrameForUnit(unit, ApplyRequestedGroupUnitFrame, gf)
    end
    local frame = type(gf.FrameForUnit) == "function" and gf.FrameForUnit(unit) or nil
    if frame and type(gf.MarkDirty) == "function" then
        return gf.MarkDirty(frame, gf.DIRTY_AURAS) == true
    end
    return frame and Facade.ApplyGroupAuraFrame(frame, unit, frame._msufGFKind) or false
end

Facade.RequestUnitNow = function(unit)
    unit = tostring(unit or "")
    if unit == "" or unit == "*" then
        local didWork = A3.ForEachRuntimeUnit("shared", Facade.ApplyRuntimeUnit)
        didWork = Facade.RequestGroupKindNow(nil) or didWork
        return didWork
    end
    if unit == "boss" or unit == "arena" then
        return A3.ForEachRuntimeUnit(unit, Facade.ApplyRuntimeUnit)
    end
    if unit == "group" or unit == "groups" then return Facade.RequestGroupKindNow(nil) end
    if unit == "party" or unit == "gf_party" then return Facade.RequestGroupKindNow("party") end
    if unit == "raid" or unit == "gf_raid" then
        local didWork = Facade.RequestGroupKindNow("raid")
        return Facade.RequestGroupKindNow("mythicraid") or didWork
    end
    if unit == "mythicraid" or unit == "gf_mythicraid" then return Facade.RequestGroupKindNow("mythicraid") end
    if unit:match("^party%d+$") or unit:match("^raid%d+$") then return Facade.RequestGroupUnitNow(unit) end
    unit = NormalizeRuntimeUnit(unit)
    return unit and Facade.ApplyRuntimeUnit(unit) or false
end

function A3.RequestUnit(unit)
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(unit, "AURAS3_REQUEST_UNIT") end
    return Facade.RequestUnitNow(unit)
end

Facade.DoRefreshAll = function()
    ApplyAuraTooltipStyle()
    A3.BumpRuntimeConfig()
    A3._runtimeConfigCache = nil
    -- One full refresh can rebuild every Unit and Group Aura owner. Keep the
    -- shared identity-event topology batched across that complete cold pass;
    -- the inner UF/GF batches then remain cheap nested scopes and the shard
    -- registrations are reconciled exactly once at the outer boundary.
    IdentityTopology.BeginDirectIdentityEventTopologyBatch()
    BeginBulkGroupPacing()
    Facade.RequestUnitNow("*")
    EndBulkGroupPacing()
    IdentityTopology.EndDirectIdentityEventTopologyBatch()
    A3._nativeVisualRefreshToken = A3._nativeVisualSignature
    return true
end

Facade.FlushCoalescedRefreshAll = function()
    -- A hard Lua-budget abort skips the normal batch epilogue. These scopes
    -- are synchronous by contract, so any depth surviving to the next frame is
    -- stale and must be drained before a merged retry rebuilds the topology.
    DrainDirectIdentityEventTopologyBatch()
    DrainBulkGroupPacing()
    local pending = A3._refreshAllPending == true or A3._refreshAllIncomplete == true
    A3._refreshAllPending = nil
    A3._refreshAllIncomplete = nil
    A3._refreshAllCoalescing = nil
    if pending then
        return A3.RefreshAll()
    end
    return true
end

local function RefreshAuraScopes(all, scopes, reason)
    local previewScope = all and "shared" or nil
    if all or not scopes then
        A3.RefreshAll()
    else
        for scope in pairs(scopes) do
            if previewScope == nil then previewScope = scope end
            local _, touchesGroup = A3._AuraPreviewGroupKind(scope)
            if touchesGroup then previewScope = scope end
            A3.RefreshUnit(scope)
        end
    end
    Facade.NotifyAuraColdpathPreview(reason, previewScope)
    return true
end

function Facade.FlushDeferredAuraRuntime()
    if InCombat() or A3._deferredAuraRuntime ~= true then return false end
    return RefreshAuraScopes(TakeDeferredRuntime(A3))
end

-- The importer and the rounded-frame module can both rebuild native aura
-- groups inside one protected profile transaction. Paint the final active
-- profile once after dispatch, including when that transaction rolled back.
local IMPORT_REASON = "MSUF_PROFILE_IMPORT_AURAS"
local function FlushImportedAuras()
    local scopes = importScopes
    importPending, importScopes = nil, nil
    if InCombat() or AuraRuntimeCombatBlocked() then
        if not scopes then return A3._QueueDeferredAuraRuntime("shared", IMPORT_REASON) end
        for scope in pairs(scopes) do A3._QueueDeferredAuraRuntime(scope, IMPORT_REASON) end
        return false
    end
    return RefreshAuraScopes(not scopes, scopes, IMPORT_REASON)
end

-- Use the same keys for immediate and queued refreshes. A full request
-- supersedes all per-unit work, regardless of the order it arrived in.
local function NormalizeRefreshScope(scope)
    scope = tostring(scope or "shared"):lower()
    if scope == "" or scope == "shared" or scope == "global" or scope == "all" or scope == "*" then return nil end
    return scope
end

function A3.QueueProfileRefresh(scope)
    local hadPendingGroup = next(pendingGroupBuildSet) ~= nil
    ClearPendingGroupBuildQueue()
    scope = NormalizeRefreshScope(scope)
    if not importPending then
        importPending = true
        if scope then importScopes = {} end
        RunNextFrame(FlushImportedAuras)
    end
    if not scope then
        importScopes = nil
    elseif importScopes then
        importScopes[scope] = true
        if hadPendingGroup then importScopes.group = true end
    end
    return true
end

function A3.RefreshPixelLayout()
    if InCombat() or AuraRuntimeCombatBlocked() then
        A3._pixelLayoutPending = true
        Facade.EnsureDeferredAuraRuntimeDriver():RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    A3._pixelLayoutPending = nil
    A3._pixelLayoutRevision = (A3._pixelLayoutRevision or 0) + 1
    Runtime.Containers.RefreshFlowPixels()
    return true
end

function A3.RefreshAll()
    A3.InvalidateNativeVisualInputs()
    if importPending then return A3.QueueProfileRefresh() end
    if A3._nativeColorInteraction then return true end
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime("shared", "AURAS3_REFRESH_ALL") end
    if A3._refreshAllCoalescing == true then
        A3._refreshAllPending = true
        return true
    end
    A3._refreshAllCoalescing = true
    -- Arm the unlock before entering the expensive synchronous pass. If WoW
    -- aborts that pass with "script ran too long", the next-frame callback can
    -- still clear the latch (and service a merged retry) instead of leaving all
    -- later Aura refreshes permanently stuck as pending.
    RunNextFrame(Facade.FlushCoalescedRefreshAll)
    A3._refreshAllIncomplete = true
    Facade.DoRefreshAll()
    A3._refreshAllIncomplete = nil
    return true
end

-- A3.RequestApply is the core's (Auras3/MSUF_Auras3_Core.lua): it routes a
-- scope to this file's RequestScope and anything else to its RefreshAll.

function A3.RequestScope(scope, reason)
    A3.InvalidateNativeVisualInputs()
    if A3._nativeColorInteraction then return true end
    scope = NormalizeRefreshScope(scope)
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(scope, reason or "AURAS3_SCOPE_APPLY") end
    if not scope then return A3.RefreshAll() end
    local result = A3.RefreshUnit(scope)
    Facade.NotifyAuraColdpathPreview(reason or "AURAS3_SCOPE_APPLY", scope)
    return result
end

function A3.RefreshUnit(unit)
    if AuraRuntimeCombatBlocked() then return A3._QueueDeferredAuraRuntime(unit, "AURAS3_REFRESH_UNIT") end
    if unit == "boss" or unit == "arena" then
        A3.ForEachRuntimeUnit(unit, InvalidateUnitRuntimeConfig)
        return A3.RequestUnit(unit)
    end
    local runtimeUnit = InvalidateUnitRuntimeConfig(unit)
    if runtimeUnit then return A3.RequestUnit(runtimeUnit) end
    if A3.InvalidateGroupRuntimeConfig(unit) then return A3.RequestUnit(unit) end
    A3.BumpRuntimeConfig()
    A3._runtimeConfigCache = nil
    return A3.RequestUnit(unit)
end

function A3.ApplyFontsFromGlobal(scope, reason)
    A3.InvalidateNativeVisualInputs()
    if reason == IMPORT_REASON or importPending then return A3.QueueProfileRefresh(scope) end
    if A3._nativeColorInteraction then return true end
    if AuraRuntimeCombatBlocked() then
        return A3._QueueDeferredAuraRuntime(scope or "shared", reason or "AURAS3_FONT_VISUALS")
    end
    if scope ~= nil then
        return A3.RequestScope(scope, reason or "AURAS3_FONT_VISUALS")
    end
    -- FontRuntime has already refreshed the UnitFrame and GroupFrame text
    -- elements before reaching this global follower. A second RefreshAll here
    -- routes every group frame through GF.RefreshVisuals -> UF.ApplySpec even
    -- though only the aura fonts changed. Refresh the existing aura owners.
    local visualReason = reason or "AURAS3_FONT_VISUALS"
    local didWork = false
    local function RefreshRuntimeUnit(runtimeUnit)
        local frame = RuntimeFrame(runtimeUnit)
        if frame then didWork = A3.RenderFrame(frame, visualReason) == true or didWork end
    end

    A3.ForEachRuntimeUnit("shared", RefreshRuntimeUnit)

    local gf = Facade.GroupAPI()
    if gf and type(gf.ForEachFrame) == "function" then
        didWork = gf.ForEachFrame(function(frame)
            return A3.RenderFrame(frame, visualReason) == true
        end, true) == true or didWork
    end
    Facade.NotifyAuraColdpathPreview(visualReason, "shared")
    if type(A3.RefreshEditPreview) == "function" then
        didWork = A3.RefreshEditPreview() == true or didWork
    end
    A3._nativeVisualRefreshToken = A3._nativeVisualSignature
    return didWork
end

--- Narrow ClassPower bridge for secret player auras. AuraContainer retains
--- ownership of UNIT_AURA parsing and binds protected values directly to its
--- regions; callers only configure the frame once.
A3.CreateClassPowerAuraSensor = CreateClassPowerAuraSensor

-- AuraContainer owns UNIT_AURA and per-aura churn. Do not add an MSUF UNIT_AURA
-- scanner here; target/focus identity refresh is handled by the coalesced
-- container refresh path above.
local AurasElement = {
    events = EMPTY_EVENTS,
    unitlessEvents = EMPTY_EVENTS,
}

local PET_HOT_EVENTS = { "UNIT_PET" }

function AurasElement.GetEvents(frame)
    if frame and frame.MSUFUnitKey == "pet" and A3.GetOwnPetHoTSettings() then return PET_HOT_EVENTS end
    return EMPTY_EVENTS
end

function AurasElement.SelectEventUpdate()
    return nil
end

function AurasElement.IsEnabled(frame)
    if IsGroupFrame(frame) and frame._msufGFIsPreviewFrame == true then
        return false
    end
    local cfg = FrameAuraConfig(frame, frame and frame.MSUFUnitKey)
    return cfg and cfg.enabled == true or false
end

function AurasElement.Create(frame)
    EnsureRoot(frame)
end

function AurasElement.Apply(frame)
    return frame ~= nil
end

function AurasElement.Enable(frame)
    if IsGroupFrame(frame) then
        -- Edit Mode uses pooled addon-owned stand-ins compiled from the same
        -- lane geometry. Never attach a native player AuraContainer to a
        -- synthetic row: it would show the player's current auras instead of
        -- deterministic dummy data and allocate AuraButtons in batches.
        if MSUF.AuraConfig.RefuseSyntheticGroupAura(frame, HideState) then return false end
        frame._msufA3GroupRuntime = true
        local cfg = ResolveGroupFrameConfig(frame, frame and frame.MSUFUnitKey)
        if not (cfg and cfg.enabled) then
            HideState(frame)
            return false
        end
        return ApplyFrameConfig(frame, cfg)
    end
    return A3.EnableFrame(frame)
end

function AurasElement.Disable(frame)
    return A3.DisableFrame(frame)
end

function AurasElement.Update(frame, event)
    if event == "UNIT_PET" and frame.MSUFUnitKey == "pet" then
        local lane = frame.Auras and frame.Auras.PetHoTs
        if lane then lane:UpdateAllAuras() end
        return lane ~= nil
    end
    if event ~= nil and not ReasonRequiresAuraApply(event) then
        local root = frame and frame.Auras
        if root and root._msufA3NativeRoot == true and root._msufA3Applied == true then
            NativeApply.RefreshAppliedNativeAuras(frame, false)
            return true
        end
        return false
    end
    return A3.RenderFrame(frame, event)
end

function A3.ConfigureGroupPetHoTs(frame, unit, onlyMine, size, limit, identityChanged)
    if not unit then
        if frame._msufPetHoTConfig then HideState(frame) end
        frame._msufPetHoTConfig = nil
        return
    end
    local cfg = A3.ResolveGroupPetHoTConfig(frame, unit, onlyMine, size, limit, dependencies.CustomConfig.CompilePetHoTs)
    local root = frame.Auras
    if not (root and root._msufA3Config == cfg and root._msufA3Applied) then
        if AuraRuntimeCombatBlocked() or not ApplyConfig(frame, cfg) then return end
    end
    if identityChanged then NativeApply.RefreshAppliedNativeAuras(frame, true) end
end

UF.RegisterElement("Auras", AurasElement)


A3.NotifyPreview = Facade.NotifyAuraColdpathPreview
A3.EnsureDeferredRuntimeDriver = Facade.EnsureDeferredAuraRuntimeDriver

return Facade
end
