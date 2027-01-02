-- Auras3 LIFO batch-skip, 12.2 SuspendAuraDisplay, Portrait surface safety,
-- Forever world transition, setup-disabled registration, fresh-button clear
-- skip, eager fallback retry, and combat SetEnabled guard.
-- Exercises real Auras3 runtime modules against Blizzard's CustomAuraContainer
-- LIFO and access-restriction contract (Retail 12.1.7, 12.2.0, WoW Forever).
-- Usage: lua tools/tests/auras3_batch_skip_and_perf_smoke.lua <repoRoot>
local root = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local runtimeDir = root .. "/MidnightSimpleUnitFrames/Auras3/Runtime/"
local BATCH_SIZE = 10

local function Read(path)
    local f = assert(io.open(path, "rb"))
    local text = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return text
end

local function LoadRuntime(name, ns)
    local src = Read(runtimeDir .. "MSUF_Auras3_Runtime_" .. name .. ".lua")
    assert(loadstring(src, "@" .. name))("MidnightSimpleUnitFrames", ns)
end

-- A flow-only group still owns its defensive filter even without a slot array.
-- Exercise the real identity refresh and presence factories with three owners.
local function CheckCuratedPresence(report)
    local ns, changes, paints = {}, 0, 0
    local function Always() return true end
    local function Never() return false end
    local function Update() paints = paints + 1 end
    local function Filter(_, lane) changes = changes + 1; return lane.changed end
    local identity = { UnitAuraIdentityUnitHasOwners = Always, RefreshUnitAuraIdentityState = Never,
        ContainerOwnsUnitAuraIdentityGate = Never }
    local containers = { UpdateAuraGroupEffectiveFilters = Filter, UpdateAuraSlotEffectiveFilters = Filter,
        NativeContainerVisible = Always }
    local runtime = { Identity = identity, Presence = {}, IdentityRefresh = {}, Containers = containers,
        NativeApply = { ReplaceIfStuck = Never } }
    local cfg = { flowLane = {} }
    local flow = { _msufA3GroupSlotsRoot = true, _msufA3NativeLaneConfig = cfg, UpdateAllAuras = Update }
    local plain = { _msufA3NativeLaneConfig = {}, UpdateAllAuras = Update }
    local other = { UpdateAllAuras = Update }
    local a3 = { Runtime = runtime, SpellIndicators = {}, _directIdentityRefreshUnits = { party1 = true },
        _directIdentityAuraContainers = { party1 = { [flow] = true, [plain] = true, [other] = true } } }
    local deps = { Platform = {}, Identity = identity, Containers = containers }
    for _, name in ipairs({ "Presence", "IdentityRefresh" }) do
        LoadRuntime(name, ns)
        deps[name] = ns.Auras3RuntimeFactories[name]("MidnightSimpleUnitFrames", ns, a3, {}, Never, deps)
    end
    local refresh = deps.IdentityRefresh.DirectIdentityRefreshUnitWithUnitAuraGate
    cfg.flowLane._msufA3BigDefensiveFilter, cfg.flowLane.changed = true, true
    assert(refresh("party1") and changes == 1 and paints == 2, "flow-only filter change repainted its owner")
    cfg.slotLanes = { { _msufA3BigDefensiveFilter = true, changed = true }, {} }
    cfg.flowLane.changed = false
    assert(refresh("party1") and changes == 3 and paints == 4, "mixed slots skipped the flow or lost a change")
    cfg.slotLanes = {}
    assert(refresh("party1") and changes == 4 and paints == 7, "unchanged flow did not refresh")
    cfg.slotLanes, cfg.flowLane._msufA3BigDefensiveFilter = nil, nil
    for _ = 1, 24 do refresh("party1") end
    local n, start = report and 2048 or 128, paints
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, n do refresh("party1") end
    local bytes = (collectgarbage("count") - before) * 1024
    collectgarbage("restart")
    assert(paints - start == 3 * n and changes == 4, "identity refresh changed owner updates")
    if report then
        print(("curated presence: %d refreshes, %d owner updates, %.0f Lua bytes, %.3f B/refresh")
            :format(n, paints - start, bytes, bytes / n))
    end
    assert(bytes < n * 4, "flow-only identity refresh allocated per update")
end
if arg[2] == "presence" then return CheckCuratedPresence(true) end
CheckCuratedPresence(false)

-- Realistic Blizzard CustomAuraButton + CustomAuraContainer double modeling:
--  * FrameCreationBatchSize = 10, LIFO AcquireFrame = table.remove(available)
--  * DenyTaintedAccessWhenAurasAreSecret sealing right after initializeFrame
--  * Optional forceDenyPostInit (simulates unexpected post-init sealing)
--  * Exact 12.2.0 SuspendAuraDisplay / IsAuraDisplaySuspended / ResumeAuraDisplay
--  * Event registration churn counting when AddAuraGroup/Slot runs enabled
local function NewEnvironment(opts)
    opts = opts or {}
    local secretAuras = opts.secret == true
    local inCombat = opts.combat == true
    local utilInCombat = opts.utilCombat == true
    local is122 = opts.is122 == true
    local forceDenyPostInit = opts.forceDenyPostInit == true
    local stats = {
        buttonsCreated = 0,
        iconsBound = 0,
        clearsCalled = 0,
        displayUpdates = 0,
        drawSwipeCalls = 0,
        enabledChurnDuringAdd = 0,
    }

    local function NewRegion(kind, parent)
        local r = { _kind = kind, _parent = parent, _shown = true, _alpha = 1, _level = 1 }
        function r:GetParent() return self._parent end
        function r:GetEffectiveScale() return self.scale or 1 end
        function r:SetScale(scale) self.scale = scale end
        function r:GetOnUpdateMode() return 1 end
        function r:SetParent(p) self._parent = p end
        function r:Show() self._shown = true end
        function r:Hide() self._shown = false end
        function r:IsShown() return self._shown end
        function r:IsVisible()
            return self._shown and (not self._parent or self._parent:IsVisible())
        end
        function r:SetAlpha(a) self._alpha = a end
        function r:GetAlpha() return self._alpha end
        function r:SetAlphaFromBoolean(v, t, f) self._alpha = v and t or f end
        function r:SetFrameLevel(l) self._level = l end
        function r:GetFrameLevel() return self._level end
        function r:SetFrameStrata(s) self._strata = s end
        function r:GetFrameStrata() return self._strata or "MEDIUM" end
        function r:ClearAllPoints() self._allPoints, self.points = nil, nil end
        function r:SetAllPoints(target) self._allPoints = target or self._parent end
        function r:SetPoint(point, target, relative, x, y)
            self.points = self.points or {}
            self.points[point] = { target, relative, x, y }
        end
        function r:SetSize(w, h) self.w, self.h = w, h end
        function r:SetWidth(w) self.w = w end
        function r:SetHeight(h) self.h = h end
        function r:EnableMouse() end
        function r:SetScript(name, callback) self[name] = callback end
        function r:RegisterEvent(name) self[name] = true end
        function r:UnregisterEvent(name) self[name] = nil end
        function r:SetTexture() end
        function r:SetTexCoord() end
        function r:SetDrawLayer() end
        function r:SetVertexColor() end
        function r:AddMaskTexture(m) self._mask = m end
        function r:RemoveMaskTexture() self._mask = nil end
        function r:SetFont() end
        function r:SetTextColor() end
        function r:SetShadowOffset() end
        function r:SetJustifyH() end
        function r:SetJustifyV() end
        function r:SetStatusBarTexture() end
        function r:SetStatusBarColor() end
        function r:SetMinMaxValues() end
        function r:SetValue() end
        function r:SetReverseFill() end
        function r:SetDrawSwipe() stats.drawSwipeCalls = stats.drawSwipeCalls + 1 end
        function r:SetSwipeColor() end
        function r:SetHideCountdownNumbers() end
        function r:SetDrawBling() end
        function r:SetDrawEdge() end
        function r:SetReverse() end
        -- Real WoW returns base C++ widget type ("Frame"/"Button"), not intrinsic XML name.
        function r:GetObjectType() return self._kind end
        function r:CreateTexture() return NewRegion("Texture", self) end
        function r:CreateFontString() return NewRegion("FontString", self) end
        return r
    end

    local function CheckButtonAccess(b, op)
        if b._sealed and (secretAuras or forceDenyPostInit) then
            error("blocked tainted access to sealed AuraButton during " .. op, 3)
        end
    end
    local function TouchDisplay(b)
        if not b._suspended then
            stats.displayUpdates = stats.displayUpdates + 1
        end
    end

    -- Shared mixin closures matching Blizzard's CustomAuraButtonInboundMixin.
    local ButtonMixin = {
        IsForbidden = function() return false end,
        CanBeAccessedInContext = function(self)
            return not (self._sealed and (secretAuras or forceDenyPostInit))
        end,
        SetIcon = function(self, tex)
            CheckButtonAccess(self, "SetIcon")
            self._icon = tex
            self._styled = true
            stats.iconsBound = stats.iconsBound + 1
            TouchDisplay(self)
        end,
        ClearIcon = function(self)
            CheckButtonAccess(self, "ClearIcon")
            self._icon = nil
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        SetDurationCooldown = function(self, cd)
            CheckButtonAccess(self, "SetDurationCooldown")
            self._cd = cd
            TouchDisplay(self)
        end,
        ClearDurationCooldown = function(self)
            CheckButtonAccess(self, "ClearDurationCooldown")
            self._cd = nil
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        SetDurationBar = function(self, bar)
            CheckButtonAccess(self, "SetDurationBar")
            self._bar = bar
            TouchDisplay(self)
        end,
        ClearDurationBar = function(self)
            CheckButtonAccess(self, "ClearDurationBar")
            self._bar = nil
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        SetDurationText = function(self, fs)
            CheckButtonAccess(self, "SetDurationText")
            self._durText = fs
            TouchDisplay(self)
        end,
        ClearDurationText = function(self)
            CheckButtonAccess(self, "ClearDurationText")
            self._durText = nil
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        SetApplicationCount = function(self, fs)
            CheckButtonAccess(self, "SetApplicationCount")
            self._count = fs
            TouchDisplay(self)
        end,
        ClearApplicationCount = function(self)
            CheckButtonAccess(self, "ClearApplicationCount")
            self._count = nil
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        AddDispelTypeTexture = function(self)
            CheckButtonAccess(self, "AddDispelTypeTexture")
            TouchDisplay(self)
        end,
        ClearDispelTypeTextures = function(self)
            CheckButtonAccess(self, "ClearDispelTypeTextures")
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        SetDispelTypeText = function(self)
            CheckButtonAccess(self, "SetDispelTypeText")
            TouchDisplay(self)
        end,
        ClearDispelTypeText = function(self)
            CheckButtonAccess(self, "ClearDispelTypeText")
            stats.clearsCalled = stats.clearsCalled + 1
        end,
        SetMouseClickEnabled = function(self, v)
            CheckButtonAccess(self, "SetMouseClickEnabled")
            self._mouseClickEnabled = v == true
        end,
        SetMouseMotionEnabled = function(self, v)
            CheckButtonAccess(self, "SetMouseMotionEnabled")
            self._mouseMotionEnabled = v == true
        end,
        SetCancelAuraButtons = function(self, v)
            CheckButtonAccess(self, "SetCancelAuraButtons")
            self._cancelButtons = v
        end,
        UpdateAuraDisplay = function(self)
            TouchDisplay(self)
        end,
    }
    if is122 then
        ButtonMixin.SuspendAuraDisplay = function(self)
            CheckButtonAccess(self, "SuspendAuraDisplay")
            self._suspended = true
        end
        ButtonMixin.IsAuraDisplaySuspended = function(self)
            return self._suspended == true
        end
        ButtonMixin.ResumeAuraDisplay = function(self)
            CheckButtonAccess(self, "ResumeAuraDisplay")
            if self._suspended then
                self._suspended = false
                stats.displayUpdates = stats.displayUpdates + 1
            end
        end
    end

    local function NewAuraButton(parent)
        stats.buttonsCreated = stats.buttonsCreated + 1
        local b = NewRegion("Button", parent)
        function b:SetSample(sample) self.sample = sample end
        b._sealed = false
        b._suspended = false
        b._mouseClickEnabled = true
        b._styled = false
        for k, fn in pairs(ButtonMixin) do b[k] = fn end
        return b
    end

    local function FinishCreateButton(btn, init)
        if is122 then btn:SuspendAuraDisplay() end
        if init then init(btn) end
        btn._sealed = true
        -- Exact ptr2 Blizzard_AuraContainerFrameProviders.lua:91-95 logic.
        if is122 then
            if btn:IsAuraDisplaySuspended() then
                btn:ResumeAuraDisplay()
            else
                btn:UpdateAuraDisplay()
            end
        end
    end

    local ContainerMixin = {
        SetUnit = function(self, u) self._unit = u end,
        GetUnit = function(self) return self._unit end,
        IsEnabled = function(self) return self._enabled == true end,
        SetEnabled = function(self, v)
            self._enableCalls = self._enableCalls + 1
            self._enabled = v == true
        end,
        SetEditModePreviewEnabled = function(self, v) self._editModePreview = v == true end,
        SetFlowLayoutAnchorPoint = function() end,
        SetFlowLayoutGrowthDirection = function() end,
        SetFlowLayoutMaximumLineSize = function(self, size) self._lineSize = size end,
        SetFlowLayoutAxis = function(self, axis) self._flowAxis = axis end,
        SetFlowLayoutPadding = function() end,
        UpdateAllAuras = function(self) self._updated = (self._updated or 0) + 1 end,
        AddAuraGroup = function(self, key, filter, options)
            if self._enabled then
                stats.enabledChurnDuringAdd = stats.enabledChurnDuringAdd + 1
            end
            local group = {
                key = key, filter = filter,
                max = options.maxFrameCount or math.huge,
                init = options.initializeFrame,
                candidates = options.candidateFilters,
                owned = {}, available = {}, active = {},
            }
            function group:CreateBatch()
                for _ = 1, BATCH_SIZE do
                    local btn = NewAuraButton(self.owner)
                    FinishCreateButton(btn, self.init)
                    self.owned[#self.owned + 1] = btn
                    self.available[#self.available + 1] = btn
                end
            end
            group.owner = self
            function group:Acquire()
                if #self.available == 0 then self:CreateBatch() end
                local btn = table.remove(self.available)
                self.active[btn] = true
                return btn
            end
            function group:Release(btn)
                assert(self.active[btn], "release inactive frame")
                self.active[btn] = nil
                self.available[#self.available + 1] = btn
            end
            group:CreateBatch()
            self._groups[key] = group
        end,
        SetAuraGroupFilterString = function(self, key, f) self._groups[key].filter = f end,
        SetAuraGroupLayout = function(self, key, l) self._groups[key].layout = l end,
        SetAuraGroupMaxFrameCount = function(self, key, m) self._groups[key].max = m end,
        SetAuraGroupCandidateFilters = function(self, key, cf) self._groups[key].candidates = cf end,
        SetAuraGroupSortMethod = function(self, key, m, d) self._groups[key].sort = m; self._groups[key].dir = d end,
        GetAuraGroupFrameCount = function(self, key) return #self._groups[key].owned end,
        GetAuraGroupFrame = function(self, key, idx) return self._groups[key].owned[idx] end,
        AddAuraSlot = function(self, key, filter, options)
            if self._enabled then
                stats.enabledChurnDuringAdd = stats.enabledChurnDuringAdd + 1
            end
            local btn = NewAuraButton(self)
            FinishCreateButton(btn, options and options.initializeFrame)
            self._slots[key] = { filter = filter, button = btn }
        end,
        SetAuraSlotFilterString = function() end,
        SetAuraSlotCandidateFilters = function() end,
        SetAuraSlotSortMethod = function() end,
        AddItemEnchantment = function() end,
    }

    local function NewAuraContainer(parent)
        local c = NewRegion("Frame", parent)
        c._enabled = false
        c._groups = {}
        c._slots = {}
        c._enableCalls = 0
        for k, fn in pairs(ContainerMixin) do c[k] = fn end
        return c
    end

    C_Secrets = { ShouldAurasBeSecret = function() return secretAuras end }
    InCombatLockdown = function() return inCombat end
    issecretvalue = function(v) return type(v) == "table" and v._secret == true end
    C_AddOns = { IsAddOnLoaded = function() return true end }
    CreateFrame = function(kind, _, parent, template)
        if kind == "AuraContainer" or template == "CustomAuraContainerTemplate" then
            return NewAuraContainer(parent)
        end
        return NewRegion(kind, parent)
    end
    STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    AnchorUtil = { FlowDirection = { Left = -1, Right = 1, Up = 1, Down = -1 }, FlowLayoutAxis = { Horizontal = 0, Vertical = 1 } }

    local ns = {
        Auras3RuntimeFactories = {},
        Client = { Interface = is122 and 120200 or 120107, IsRetail = true, IsForever = false },
        Util = {
            InCombat = function() return inCombat or utilInCombat end,
            IsSecret = function(v) return type(v) == "table" and v._secret == true end,
        },
        RoundedSurfaceKit = {
            IsCombatLocked = function() return inCombat or utilInCombat end,
            DispelFrameSignature = function() return "-" end,
            DispelVisualSignature = function() return "-" end,
        },
        Require = function(name)
            if name == "MSUF_PixelLayoutRegion" then
                return function(r) r._msufPixelLayoutEnabled = opts.pixel ~= nil return r end
            end
            if name == "MSUF_GetPhysicalPixelSize" then return function() return opts.pixel or 1 end end
            if name == "MSUF_SetRoundLayoutToNearestPixel" then return function() end end
            if name == "MSUF_RunNextFrame" then return function() end end
            if name == "MSUF_NormalizeFrameStrata" then return function(s) return s or "MEDIUM" end end
            if name == "MSUF_AuraReadParentFrameStrata" then return function() return "MEDIUM" end end
            if name == "MSUF_AuraSyncFrameStrata" then return function() end end
            if name == "MSUF_GetGlobalFontSettings" then
                return function() return "Fonts\\FRIZQT__.TTF", "OUTLINE", 1, 1, 1, 12, false end
            end
            if name == "MSUF_ApplyResolvedFont" then return function() end end
            return function() end
        end,
        Optional = function() return nil end,
    }
    local A3 = {
        Runtime = {
            Platform = {}, Schema = {}, NativeContract = {}, ButtonVisuals = {},
            Containers = {}, NativeApply = {},
            Identity = {
                IsLiveGroupAuraFrame = function(f) return f and f._group == true end,
                SeedGroupAuraAssistGate = function() end,
                SeedUnitAuraIdentityOwner = function() end,
                SetAssistAlpha = function() end,
            },
            Presence = {
                SeedGroupAuraPresenceGate = function() end,
                UnitAuraOwnerPresent = function() return true end,
            },
            IdentityTopology = {
                RegisterDirectIdentityRefreshContainer = function() end,
                UnregisterDirectIdentityRefreshContainer = function() end,
            },
        },
        SpellIndicators = {
            RefreshFrameEffects = function() end,
            SyncGeometry = function() return true end,
            AttachSlots = function() return 0 end,
            UpdateSlots = function() return true end,
            HideRootMissing = function() end,
            ReleaseContainerEffects = function() end,
            RelistContainerEffects = function() end,
            HideAll = function() return false end,
            IsRoot = function() return false end,
            Install = function() end,
        },
        GetNativeVisualSignature = function() return "v1" end,
        GetNativeVisualInputs = function()
            return {
                token = "v1", general = {}, suffixes = {},
                font = { "Fonts\\FRIZQT__.TTF", "OUTLINE", 1, 1, 1, false },
                durationColor = { 1, 1, 1 },
            }
        end,
        ApplyAuraIconShape = function() end,
        BindPandemicRegion = function() end,
        GetDurationBarColor = function() return 1, 1, 1 end,
        _normalAuraLaneOrder = { "buff", "debuff", "external" },
        AddAuraSpellIDAndAliases = function(out, spellID)
            out[spellID] = true
            for _, alias in ipairs(opts.aliases and opts.aliases[spellID] or {}) do out[alias] = true end
        end,
        AddAuraNameGroup = function() end,
        _RecordNativeAuraRuntimeError = function(msg) error("runtime error: " .. tostring(msg)) end,
    }
    local UF = { Layers = {} }
    local function ExportPublic() end

    LoadRuntime("Platform", ns)
    LoadRuntime("NativeContract", ns)
    LoadRuntime("ButtonVisuals", ns)
    LoadRuntime("Containers", ns)
    LoadRuntime("NativeApply", ns)

    local deps = {
        Schema = {
            COLD_APPLY_REASONS = {},
            IDENTITY_AURA_REFRESH_REASONS = {},
            DEFAULT_SHARED = {
                iconSize = 24, spacing = 2, durationBarHeight = 2,
                stackTextSize = 12, cooldownDecimalSeconds = 3,
            },
        },
        Appearance = {
            DS = { SlotCandidateFilters = function() return nil, "-" end },
            Shape = {
                RECTANGLE = "RECTANGLE",
                Normalize = function(s) return s or "RECTANGLE" end,
                ApplyIconShadow = function() end,
                ApplyIconBorder = function() end,
            },
        },
        Sort = {
            AuraSortEnums = function() return 0, 0 end,
            AuraSortSignature = function() return "0:0" end,
        },
        Signatures = {
            LaneLayoutSignature = function(l) return l._msufA3LayoutSignature or ("lay:" .. tostring(l.kind)) end,
            LaneStructuralSignature = function(l) return l._msufA3StructuralSignature or ("str:" .. tostring(l.kind)) end,
            LaneTrackingSignature = function(l)
                return l._msufA3TrackingSignature or ("trk:" .. tostring(l.kind) .. ":" .. tostring(l.max))
            end,
            SensorLayoutSignature = function() return "s_lay" end,
            SensorStructuralSignature = function() return "s_str" end,
            UsesStandaloneAuraSlot = function(l)
                return l and l.max == 1 and l.customPriority ~= true and l.weaponEnchants ~= true
            end,
        },
        ConfigValues = {
            ApplyAuraIconZoom = function() end,
            EffectiveLaneFilters = function(l)
                return l.nativeFilter or "HELPFUL", l.candidateFilters, l.candidateFilterSignature or "-"
            end,
            GetAuraBorderOptions = function() return {} end,
            IsGroupFrame = function(f) return f and f._group == true end,
        },
        CustomConfig = {
            ManagedLaneFrameLevel = function() return 10 end,
            ResolveLaneParentFrame = function(p) return p end,
        },
        GroupConfig = { FrameAuraConfig = function() return opts.cfg end },
        DurationText = {
            ApplyFont = function() end,
            BuildAuraDurationStyle = function() return nil end,
            ConfigureStandaloneAuraDurationText = function() end,
            PlaceCooldownText = function() end,
            PlaceStackText = function() end,
        },
        DispelVisuals = {
            DispelSensorTarget = function(p) return p end,
            PrepareDispelSensorButton = function() end,
        },
        OwnerConfig = {
            EFFECT_ROOT_FIELDS = {}, EFFECT_ROOT_KEYS = {}, GROUP_OWNER_KEYS = { "GroupSlots" },
            NORMAL_LANE_ROOT_KEYS = { "Buffs", "Debuffs", "Externals" }, UNIT_OWNER_KEYS = {},
            GetNativeOwnerPlan = function() return { keys = {}, owners = {} } end,
            GroupSlotsOwnsLane = function() return false end,
        },
        Identity = A3.Runtime.Identity,
        Presence = A3.Runtime.Presence,
        IdentityTopology = A3.Runtime.IdentityTopology,
    }

    deps.Platform = ns.Auras3RuntimeFactories.Platform("MidnightSimpleUnitFrames", ns, A3, UF, ExportPublic, deps)
    deps.NativeContract = ns.Auras3RuntimeFactories.NativeContract("MidnightSimpleUnitFrames", ns, A3, UF, ExportPublic, deps)
    deps.ButtonVisuals = ns.Auras3RuntimeFactories.ButtonVisuals("MidnightSimpleUnitFrames", ns, A3, UF, ExportPublic, deps)
    deps.Containers = ns.Auras3RuntimeFactories.Containers("MidnightSimpleUnitFrames", ns, A3, UF, ExportPublic, deps)
    deps.NativeApply = ns.Auras3RuntimeFactories.NativeApply("MidnightSimpleUnitFrames", ns, A3, UF, ExportPublic, deps)
    deps.Containers.Bind({ RegisterNativeContainer = deps.NativeApply.RegisterNativeContainer })

    if opts.pixel then
        LoadRuntime("Facade", ns)
        A3.Runtime.Facade, A3.Runtime.EffectPreview, deps.UnitConfig = {}, {}, {}
        UF.RegisterElement = function() end
        deps.Facade = ns.Auras3RuntimeFactories.Facade("MidnightSimpleUnitFrames", ns, A3, UF, ExportPublic, deps)
    end
    return {
        deps = deps,
        auras = A3,
        stats = stats,
        NewRegion = NewRegion,
        NewAuraButton = NewAuraButton,
        SetSecret = function(v) secretAuras = v == true end,
        SetCombat = function(v) inCombat = v == true end,
        SetUtilCombat = function(v) utilInCombat = v == true end,
        SetForceDenyPostInit = function(v) forceDenyPostInit = v == true end,
    }
end

local function MakeLane(overrides)
    local lane = {
        enabled = true,
        unit = "raid1",
        kind = "buff",
        rootKey = "Buffs",
        nativeFilter = "HELPFUL",
        max = 4,
        perRow = 4,
        size = 22,
        spacing = 2,
        width = 94,
        height = 22,
        anchor = "BOTTOMRIGHT",
        initialAnchor = "BOTTOMRIGHT",
        x = 0,
        y = 0,
        xSign = -1,
        ySign = 1,
        alpha = 0.85,
        showCooldownSwipe = true,
        showCooldownText = true,
        showStacks = true,
        showDurationBar = false,
        showAuraBorder = false,
        showAuraSymbol = false,
        showTooltip = true,
        _msufA3StructuralSignature = "str:buff",
        _msufA3LayoutSignature = "lay:buff",
        _msufA3TrackingSignature = "trk:buff",
    }
    for k, v in pairs(overrides or {}) do lane[k] = v end
    return lane
end

-- Duration overlays must fit the actual cell, including the edge inset.
do
    local env = NewEnvironment({ is122 = true })
    local fixture = assert(loadfile(root .. "/tools/tests/aura_mock_painter_fixture.lua"))()
    local ns = { PreviewAnimation = {}, Client = { IsRetail = true }, Util = {} }
    local painter = fixture.Install(root, ns)
    ns.MSUF_Auras3.GetDurationBarColor = env.auras.GetDurationBarColor
    env.auras.MockAuraPainter = painter
    local parent = env.NewRegion("Frame")
    local lane = MakeLane({ size = 24, buttonWidth = 24, buttonHeight = 6, max = 2, perRow = 1,
        showDurationBar = true, durationBarHeight = 16, durationBarDisplay = "OVERLAY", durationBarPosition = "TOP" })
    local container = assert(env.deps.NativeApply.ApplyLane(env.NewRegion("Frame", parent), lane, parent))
    local group = container._groups[container._msufA3ManagedGroupKey]
    local button = group:Acquire()
    local mock = env.NewRegion("Texture", button)
    local function Check(bar, height, expected, inset)
        local top = lane.durationBarPosition == "TOP"
        local edge = bar.points[top and "TOPLEFT" or "BOTTOMLEFT"]
        local far = bar.points[top and "BOTTOMRIGHT" or "TOPRIGHT"]
        local extent = far and height - math.abs(far[4]) - inset or bar.h
        assert(edge[1] == button and edge[2] == (top and "TOPLEFT" or "BOTTOMLEFT"))
        assert(edge[3] == 1 and edge[4] == (top and -inset or inset))
        if far then
            assert(far[1] == button and far[2] == (top and "BOTTOMRIGHT" or "TOPRIGHT") and far[3] == -1)
        end
        assert(extent == expected and inset + extent <= height,
            ("duration bar %s extends to %g in a %g-high cell"):format(lane.durationBarPosition, inset + extent, height))
    end
    assert(group.layout.elementHeight == 6 and group.layout.lineSpacing == 2)
    Check(button._bar, 6, 5, 1)
    for _, edge in ipairs({ "TOP", "BOTTOM" }) do
        lane.durationBarPosition = edge
        for _, row in ipairs({ { 6, 5, 1 }, { 1, 1, 0 }, { 1.5, 1, 0.5 }, { 24, 16, 1 } }) do
            lane.buttonHeight = row[1]
            env.deps.ButtonVisuals.PrepareAuraButton(button, lane, 1)
            Check(button._bar, unpack(row))
            painter.GroupDurationBar(mock, button, edge, lane.durationBarHeight, button.w, button.h)
            Check(mock, unpack(row))
            painter.DurationBar(mock, button, lane, nil, nil, { remainingFrac = 0.7 })
            Check(mock, unpack(row))
            assert(lane.durationBarHeight == 16)
        end
    end
    painter.DurationBar(mock, button, lane, 1.5, 1, { remainingFrac = 1 })
    assert(mock.points.BOTTOMLEFT[3] == 0.25 and mock.w == 1 and mock.h == 1)
    lane.showDurationBar = false
    env.deps.ButtonVisuals.PrepareAuraButton(button, lane, 1)
    assert(not button._bar)
end

-- Exercise physical pixel changes on the real flow owner and the workbench refit path.
do
    local opts = { pixel = 0.82, secret = true }
    local env = NewEnvironment(opts)
    local ns = { PreviewAnimation = {}, Client = { IsRetail = true }, Util = {} }
    local painter = assert(loadfile(root .. "/tools/tests/aura_mock_painter_fixture.lua"))().Install(root, ns)
    ns.MSUF_Auras3.GetDurationBarColor = env.auras.GetDurationBarColor
    env.auras.MockAuraPainter = painter
    local native, visuals = env.deps.NativeApply, env.deps.ButtonVisuals
    ns.MSUF_Auras3.Runtime = env.auras.Runtime
    local function Check(button, edge, cell, height)
        local bar = assert(button._bar)
        local near = bar.points[edge .. "LEFT"]
        local far = bar.points[edge == "TOP" and "BOTTOMRIGHT" or "TOPRIGHT"]
        local inset = math.abs(near[4])
        local span = far and button.h - inset - math.abs(far[4]) or bar.h
        assert(near[1] == button and near[4] == (edge == "TOP" and -1 or 1))
        assert(math.abs(span - height) < 1e-6 and inset + span <= cell + 1e-6,
            ("%s duration overlay ends at %g in a %g cell, expected height %g"):format(edge, inset + span, cell, height))
    end
    local flows = {}
    local function AddFlow(kind, edge, request)
        local parent = env.NewRegion("Frame")
        local owner = env.NewRegion("Frame", parent)
        local lane = MakeLane({ size = 24, buttonWidth = 24, buttonHeight = 6, max = 2, perRow = 1,
            cols = 1, rows = 2, stepX = 24, stepY = 6, width = 24, height = 12, spacing = 0,
            showDurationBar = true, durationBarHeight = request, durationBarDisplay = "OVERLAY", durationBarPosition = edge })
        local first, key
        if kind == "plain" or kind == "priority" then
            if kind == "priority" then
                lane.kind, lane.rootKey = "custom1", "CustomAuras1"
                lane.customPriority, lane.customPrioritySpellIDs = true, { 17, 139, 194384, 33206, 47788 }
            end
            key = lane.rootKey
            first = assert(native.ApplyLane(owner, lane, parent))
        else
            key = "GroupSlots"
            parent._group, owner._msufA3NativeRoot = true, true
            local config = { kind = "groupAuraOwner", rootKey = key, unit = "raid1", flowLane = lane,
                _msufA3StructuralSignature = "gs:overlay" }
            if kind == "trailing" then
                config.flowLane = MakeLane({ max = 2 })
                config.trailingFlowLane = lane
                lane.kind, lane.rootKey, lane.nativeFilter = "debuff", "Debuffs", "HARMFUL"
            elseif kind == "adopted" then
                parent.AuraContainer = CreateFrame("AuraContainer", nil, parent)
                parent.AuraContainer._msufPixelLayoutEnabled = true
            end
            first = assert(native.ApplyGroupSlots(owner, config, parent))
            if kind == "adopted" then assert(first == parent.AuraContainer) end
        end
        local groupKey = kind == "priority" and first._msufA3PriorityGroupKeys[1]
            or kind == "trailing" and "msuf_debuff" or first._msufA3ManagedGroupKey
        local group = assert(first._groups[groupKey])
        local button = group:Acquire()
        group:Release(button)
        flows[#flows + 1] = function(pixel)
            assert(owner[key] == first and first:IsEnabled() and not owner._msufA3ParkedLanes, kind)
            local w, h = group.layout.elementWidth, group.layout.elementHeight
            local nearestW, nearestH = math.floor(24 / pixel + 0.5) * pixel, math.floor(6 / pixel + 0.5) * pixel
            local fill = math.min(request, 5)
            local expectedW = nearestW < 23 and nearestW + pixel or nearestW
            local expectedH = nearestH < math.max(5, 1 + fill) and nearestH + pixel or nearestH
            assert(group.layout.lineSpacing == 0 and math.abs(w - expectedW) < 1e-6 and math.abs(h - expectedH) < 1e-6, kind)
            if kind ~= "trailing" then
                local limit = kind == "priority" and 2 * h or w
                assert(math.abs(first._lineSize - limit - pixel * 0.125) < 1e-6, kind .. " wrap capacity")
            end
            local a = group:Acquire()
            assert(a == button and a.w == 24 and a.h == 6 and lane.durationBarHeight == request)
            Check(a, edge, h, fill)
            if kind ~= "priority" then
                local b = group:Acquire()
                Check(b, edge, h, fill)
                group:Release(b)
            end
            group:Release(a)
        end
    end
    opts.pixel = 1
    for _, edge in ipairs({ "TOP", "BOTTOM" }) do
        for _, kind in ipairs({ "plain", "group", "trailing", "priority", "adopted" }) do
            AddFlow(kind, edge, 4.9)
        end
        AddFlow("plain", edge, 16)
        AddFlow("plain", edge, 2)
    end
    local created = env.stats.buttonsCreated
    local function CheckFlows(pixel)
        opts.pixel = pixel
        assert(env.auras.RefreshPixelLayout())
        assert(env.stats.buttonsCreated == created, "pixel refresh allocated permanent aura buttons")
        for i = 1, #flows do flows[i](pixel) end
    end
    local function Regen()
        local driver = assert(env.auras._deferredAuraRuntimeFrame)
        assert(env.auras._pixelLayoutPending and driver.PLAYER_REGEN_ENABLED)
        driver:OnEvent("PLAYER_REGEN_ENABLED")
        assert(not env.auras._pixelLayoutPending and not driver.PLAYER_REGEN_ENABLED)
    end
    CheckFlows(1)
    env.SetUtilCombat(true)
    opts.pixel = 0.82
    local revision = env.auras._pixelLayoutRevision
    assert(not env.auras.RefreshPixelLayout(), "combat event dropped the pixel retry")
    assert(env.auras._pixelLayoutRevision == revision)
    for i = 1, #flows do flows[i](1) end
    env.SetUtilCombat(false)
    Regen()
    for i = 1, #flows do flows[i](0.82) end
    env.SetCombat(true)
    opts.pixel = 1
    assert(not env.auras.RefreshPixelLayout())
    for i = 1, #flows do flows[i](0.82) end
    env.SetCombat(false)
    Regen()
    for i = 1, #flows do flows[i](1) end
    for i = 800, 820 do CheckFlows(i / 1000) end
    CheckFlows(5.75 / 7)
    CheckFlows(5.75 / 8)
    CheckFlows(2.54)
    CheckFlows(1)
    CheckFlows(0.82)
    -- Hidden owners miss the registry sweep. Resolve the current pitch on first show.
    local parent = env.NewRegion("Frame")
    parent:Hide()
    local owner = env.NewRegion("Frame", parent)
    local hidden = MakeLane({ size = 24, buttonWidth = 24, buttonHeight = 6, max = 2,
        perRow = 1, cols = 1, rows = 2, width = 24, height = 12, stepX = 24, stepY = 6,
        spacing = 0, showDurationBar = true, durationBarHeight = 4.9, durationBarPosition = "TOP" })
    owner._msufA3NativeRoot, owner._msufA3Applied = true, true
    owner._msufA3Config = { lanes = { buff = hidden } }
    local pending = assert(native.ApplyLane(owner, hidden, parent))
    local visibleParent = env.NewRegion("Frame")
    visibleParent:Hide()
    local ordinary = env.NewRegion("Frame", visibleParent)
    ordinary._msufA3NativeRoot, ordinary._msufA3Applied, ordinary._msufA3Config = true, true, owner._msufA3Config
    local immediate = assert(native.ApplyLane(ordinary, hidden, visibleParent))
    assert(pending._msufA3NativeRegistrationPending)
    created = env.stats.buttonsCreated
    CheckFlows(1)
    local hiddenGroup = pending._groups[pending._msufA3ManagedGroupKey]
    local oldLayout = hiddenGroup.layout
    visibleParent:Show()
    assert(native.RefreshAppliedNativeRoot(ordinary, false, true))
    assert(immediate._groups[immediate._msufA3ManagedGroupKey].layout.elementHeight == 6)
    env.SetCombat(true)
    parent:Show()
    assert(native.RefreshAppliedNativeRoot(owner, false, true))
    assert(hiddenGroup.layout == oldLayout and math.abs(pending._msufA3LayoutHost.h - 13.12) < 1e-6,
        "first show relaid out a flow during combat")
    env.SetCombat(false)
    Regen()
    assert(owner.Buffs == pending and pending:IsEnabled() and env.stats.buttonsCreated == created)
    assert(hiddenGroup.layout.elementHeight == 6 and pending._msufA3LayoutHost.h == 12, "hidden owner kept stale pitch")

    -- A valid 40-icon lane must end at the same place in flow, host and previews.
    local function Near(a, b) return math.abs(a - b) < 1e-6 end
    local function CheckFootprint(cols, rows, edge, gap, request, dx, dy)
        local frame = env.NewRegion("Frame")
        local rootFrame = env.NewRegion("Frame", frame)
        local anchor = (dy < 0 and "TOP" or "BOTTOM") .. (dx > 0 and "LEFT" or "RIGHT")
        local lane = MakeLane({ size = 24, buttonWidth = 24, buttonHeight = 6, max = 40, perRow = cols,
            cols = cols, rows = rows, stepX = 24 + gap, stepY = 6 + gap, spacing = gap, padding = gap,
            width = cols * (24 + gap) + gap, height = rows * (6 + gap) + gap, anchor = anchor,
            initialAnchor = anchor, xSign = dx, ySign = dy, showDurationBar = true,
            durationBarHeight = request, durationBarDisplay = "OVERLAY", durationBarPosition = edge })
        local current = assert(native.ApplyLane(rootFrame, lane, frame))
        local host = current._msufA3LayoutHost
        local group = current._groups[current._msufA3ManagedGroupKey]
        local sample = env.NewAuraButton(host)
        sample._msufPixelLayoutEnabled = true
        local count = env.stats.buttonsCreated
        for _, pixel in ipairs({ 0.82, 1.4, 2.54, 1, 0.82 }) do
            opts.pixel = pixel
            assert(env.auras.RefreshPixelLayout())
            local l = group.layout
            local w, h = l.elementWidth, l.elementHeight
            local pad = math.floor(gap / pixel + 0.5) * pixel
            local space = gap == 0 and 0 or math.max(pixel, pad)
            local x, y = (cols - 1) * (w + space), (rows - 1) * (h + space)
            assert(Near(l.elementSpacing, space) and Near(l.lineSpacing, space))
            assert(Near(current._lineSize, x + w + pixel * 0.125))
            assert(Near(host.w, x + w + 2 * pad) and Near(host.h, y + h + 2 * pad), "last cell disagrees with host")
            assert(host.points[anchor][1] == frame and current.points[anchor][1] == host)
            visuals.LayoutSample(sample, lane, 40)
            local point = sample.points[anchor]
            assert(Near(point[3], dx * x) and Near(point[4], dy * y), "last sample origin drifted")
            for _, zoom in ipairs({ 1, 1.6 }) do
                local display = pixel / zoom
                local function Snap(value) return math.floor(value / display + 0.5) * display end
                local preview = { MSUFNormalOutlineBounds = { pixelSize = display } }
                local iw, ih, p, g, pw, ph = env.auras.OutlineLaneMetrics(preview, lane, zoom)
                assert(Near(iw, Snap(w)) and Near(ih, Snap(h)) and Near(g, Snap(space)) and Near(p, Snap(pad)))
                assert(Near(pw, (cols - 1) * (iw + g) + iw + 2 * p) and Near(ph, (rows - 1) * (ih + g) + ih + 2 * p))
            end
            assert(rootFrame.Buffs == current and env.stats.buttonsCreated == count and lane.durationBarHeight == request)
        end
    end
    CheckFootprint(2, 20, "TOP", 0, 16, 1, -1)
    CheckFootprint(2, 20, "BOTTOM", 1, 4.9, -1, 1)
    CheckFootprint(20, 2, "TOP", 1, 16, -1, -1)
    CheckFootprint(20, 2, "BOTTOM", 0, 4.9, 1, 1)

    -- Retiring a visible lane clears its registration flags. A scale change while
    -- parked must still reach that same owner when it comes back during combat.
    local function CenterLane(show)
        return MakeLane({ unit = "player", anchor = "CENTER", initialAnchor = "TOPLEFT", xSign = 1, ySign = -1,
            size = 24, buttonWidth = 24, buttonHeight = 6, max = 40, perRow = 2, cols = 2, rows = 20,
            stepX = 24, stepY = 6, width = 48, height = 120, spacing = 0, showDurationBar = show,
            durationBarHeight = 4.9, durationBarDisplay = "OVERLAY", durationBarPosition = "TOP" })
    end
    local function CheckRevival(mode)
        opts.pixel = 1
        local frame = env.NewRegion("Frame")
        frame.MSUFUnitKey = "player"
        local cfg = { unit = "player", enabled = true, lanes = { buff = CenterLane(true) } }
        opts.cfg = cfg
        assert(env.auras.RenderUnitChangedFrame(frame))
        local c = frame.Auras.Buffs
        local group, host = c._groups[c._msufA3ManagedGroupKey], c._msufA3LayoutHost
        local original, count = group.layout, env.stats.buttonsCreated
        opts.cfg = nil
        assert(not env.auras.RenderUnitChangedFrame(frame))
        assert(not c:IsEnabled() and not c._msufA3NativeRegistrationPending)
        if mode ~= "current" then
            opts.pixel = 0.82
            assert(env.auras.RefreshPixelLayout())
        end
        env.SetUtilCombat(mode == "event")
        env.SetCombat(mode == "lockdown" or mode == "current")
        opts.cfg = cfg
        assert(env.auras.RenderUnitChangedFrame(frame))
        assert(frame.Auras.Buffs == c and c:IsEnabled())
        if mode ~= "ooc" then assert(group.layout == original and host.h == 120) end
        env.SetUtilCombat(false)
        env.SetCombat(false)
        if mode == "event" or mode == "lockdown" then
            assert(env.auras._pixelLayoutPending, "parked flow missed regen on " .. mode)
            Regen()
        else
            assert(not env.auras._pixelLayoutPending)
        end
        local height = mode == "current" and 6 or 6.56
        assert(Near(group.layout.elementHeight, height) and Near(host.h, 20 * height))
        assert(c._msufA3FlowPixelRevision == env.auras._pixelLayoutRevision and env.stats.buttonsCreated == count)
        opts.cfg = nil
    end
    for _, mode in ipairs({ "current", "ooc", "event", "lockdown" }) do CheckRevival(mode) end

    -- World repair deliberately distrusts cached geometry even when the requested size is unchanged.
    opts.pixel = 1
    for _, show in ipairs({ false, true }) do
        local frame = env.NewRegion("Frame")
        local c = assert(native.ApplyLane(env.NewRegion("Frame", frame), CenterLane(show), frame))
        local host = c._msufA3LayoutHost
        assert(host.w == 48 and host.h == 120)
        host:SetSize(5, 5)
        assert(env.deps.Containers.SyncManagedAuraContainerGeometry(c, true))
        assert(host.w == 48 and host.h == 120, "forced CENTER repair trusted stale host size")
    end

    -- The workbench keeps fractional icon height before fitting its canvas.
    local work = painter.NewWorkbench(env.NewRegion("Frame"))
    local sample = env.NewAuraButton(work.canvas)
    sample._msufPixelLayoutEnabled = true
    local lane = MakeLane({ size = 25, buttonWidth = 25, buttonHeight = 6.25, spacing = 0, stepX = 25, stepY = 6.25,
        showDurationBar = true, durationBarHeight = 5, durationBarDisplay = "OVERLAY" })
    work.buttons[1], work.count, work.lane = sample, 1, lane
    work.offsetX, work.offsetY = 0, 0
    for _, edge in ipairs({ "TOP", "BOTTOM" }) do
        lane.durationBarPosition = edge
        opts.pixel = 1.4
        visuals.LayoutSample(sample, lane, 1)
        visuals.PaintSample(sample, lane, 1, {})
        Check(sample, edge, 5.6, 4.6)
        local bar = sample._bar
        opts.pixel = 1.25
        work:Fit(1.12)
        Check(sample, edge, 6.25, 5)
        assert(sample.h == 6.25 and sample._bar.points[edge .. "RIGHT"])
        opts.pixel = 1.4
        work:Fit(1)
        Check(sample, edge, 5.6, 4.6)
        assert(sample._bar == bar and lane.buttonHeight == 6.25 and lane.durationBarHeight == 5)
    end
end

-- 1. OOC LIFO skip, mouse passthrough, shrink-then-grow, live resize, batch #2 grow
do
    local env = NewEnvironment({ secret = false, combat = false, is122 = false })
    local parent = env.NewRegion("Frame", nil)
    local rootFrame = env.NewRegion("Frame", parent)
    rootFrame._msufA3NativeRoot = true
    local container = assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 4 }), parent))
    local group = assert(container._groups[container._msufA3ManagedGroupKey])

    assert(env.stats.enabledChurnDuringAdd == 0,
        "ConfigureNativeAuraContainer must stay disabled during AddAuraGroup; churn=" .. env.stats.enabledChurnDuringAdd)
    assert(container:IsEnabled() == true, "RegisterNativeContainer must enable container at the end")
    assert(env.stats.buttonsCreated == 10, "expected 10 batch buttons")
    assert(env.stats.iconsBound == 4, "expected 4/10 LIFO buttons styled, got " .. env.stats.iconsBound)
    assert(env.stats.clearsCalled == 0, "fresh buttons must skip redundant Clear* calls, got " .. env.stats.clearsCalled)
    assert(env.stats.drawSwipeCalls == 4, "SetDrawSwipe must run once per styled button, got " .. env.stats.drawSwipeCalls)

    for i = 1, 6 do
        local btn = group.owned[i]
        assert(btn._styled == false, "reserve button " .. i .. " should stay unstyled")
        assert(btn._mouseClickEnabled == false, "reserve button " .. i .. " must disable mouse clicks")
    end
    for i = 10, 7, -1 do
        local btn = group.owned[i]
        assert(btn._styled == true, "LIFO button " .. i .. " must be styled")
        assert(btn._msufA3LaneIndex == (10 - i + 1), "wrong LIFO logical index on button " .. i)
    end

    local active = {}
    for step = 1, 100 do
        while #active < 4 do
            local b = group:Acquire()
            assert(b._styled == true, "LIFO Acquire popped unstyled button at step " .. step)
            active[#active + 1] = b
        end
        group:Release(table.remove(active, (step % #active) + 1))
    end
    while #active > 0 do group:Release(table.remove(active)) end

    -- Shrink 4 -> 2 (no extra styling), then grow 2 -> 6 (styles F6..F5 only!).
    assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 2 }), parent) == container)
    assert(env.stats.iconsBound == 4, "shrink 4->2 must not style new buttons")
    assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 6 }), parent) == container)
    assert(env.stats.iconsBound == 6, "grow 2->6 must style exactly F6..F5, got " .. env.stats.iconsBound)

    -- Grow 6 -> 8 OOC, then 8 -> 12 OOC, then combat batch #2 grow (11th..12th aura).
    assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 8 }), parent) == container)
    assert(env.stats.iconsBound == 8, "OOC grow 6->8 must style 2 more buttons")
    assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 12 }), parent) == container)
    assert(env.stats.iconsBound == 10, "OOC grow 8->12 must finish initial 10 buttons")
    env.SetSecret(true)
    env.SetCombat(true)
    for i = 1, 12 do
        local b = group:Acquire()
        assert(b._styled == true, "combat batch #2 grow Acquire #" .. i .. " must be eagerly styled")
        if i > 10 then
            assert(b._msufA3LaneIndex > 10, "batch #2 index must stay > 10, got " .. tostring(b._msufA3LaneIndex))
        end
        active[#active + 1] = b
    end
end

-- 2. Player cancelable buff right-click preserved on styled LIFO buttons & after resize; reserve stays click-through
do
    local env = NewEnvironment({ secret = false, combat = false, is122 = false })
    local parent = env.NewRegion("Frame", nil)
    local rootFrame = env.NewRegion("Frame", parent)
    rootFrame._msufA3NativeRoot = true
    local container = assert(env.deps.NativeApply.ApplyLane(
        rootFrame, MakeLane({ unit = "player", kind = "buff", max = 3 }), parent))
    local group = container._groups[container._msufA3ManagedGroupKey]
    for i = 1, 7 do
        assert(group.owned[i]._mouseClickEnabled == false, "player buff reserve " .. i .. " must stay click-through")
    end
    for i = 8, 10 do
        assert(group.owned[i]._mouseClickEnabled == true and group.owned[i]._cancelButtons == "RightButtonUp",
            "styled player buff button " .. i .. " must preserve right-click cancel")
    end
    assert(env.deps.NativeApply.ApplyLane(
        rootFrame, MakeLane({ unit = "player", kind = "buff", max = 6 }), parent) == container)
    for i = 5, 10 do
        assert(group.owned[i]._mouseClickEnabled == true and group.owned[i]._cancelButtons == "RightButtonUp",
            "resized player buff button " .. i .. " must preserve right-click cancel")
    end
end

-- 3. Portrait multi-icon safety: multi-icon flowing portraits stay button-local; single-icon & priority slot 1 keep holder surface
do
    local env = NewEnvironment({ secret = false, combat = false, is122 = false })
    local holder = env.NewRegion("Frame", nil)
    holder._msufMaskActive = true
    holder.mask = { _portraitMask = true }
    local rootFrame = env.NewRegion("Frame", holder)
    rootFrame._msufA3NativeRoot = true

    -- Multi-icon portrait (max=4): NO button gets holder.mask or holder-wide overlay (prevents clip/overlap on churn).
    local cMulti = assert(env.deps.NativeApply.ApplyLane(
        rootFrame, MakeLane({ kind = "defensivePortrait", rootKey = "DefensivePortrait", max = 4, portraitOverlay = true }), holder))
    local gMulti = cMulti._groups[cMulti._msufA3ManagedGroupKey]
    for i = 7, 10 do
        local b = gMulti.owned[i]
        assert(b.Icon._mask == nil, "multi-icon portrait button " .. i .. " must not bind screen-space holder mask")
        assert(b._msufA3TextOverlay._allPoints == b, "multi-icon portrait overlay must stay button-local")
    end

    -- Single-icon portrait (max=1 -> StandaloneAuraSlot): keeps holder.mask and holder-wide overlay.
    local cSingle = assert(env.deps.NativeApply.ApplyLane(
        rootFrame, MakeLane({
            kind = "targetDotPortrait", rootKey = "TargetDotPortrait", max = 1,
            portraitOverlay = true, _msufA3StructuralSignature = "str:port1",
        }), holder))
    local slotBtn = cSingle._slots["msuf_targetDotPortrait"].button
    assert(slotBtn.Icon._mask == holder.mask, "single-icon portrait must preserve portrait mask")
    assert(slotBtn._msufA3TextOverlay._allPoints == holder, "single-icon portrait must preserve holder overlay")
end

-- 4. Priority lane (5 priority spells, maxFrameCount=1 each): 5/50 styled (90% skipped!)
do
    local env = NewEnvironment({ secret = false, combat = false, is122 = false })
    local parent = env.NewRegion("Frame", nil)
    local rootFrame = env.NewRegion("Frame", parent)
    rootFrame._msufA3NativeRoot = true
    local lane = MakeLane({
        kind = "custom1",
        rootKey = "CustomAuras1",
        max = 5,
        customPriority = true,
        customPrioritySpellIDs = { 17, 139, 194384, 33206, 47788 },
        _msufA3StructuralSignature = "str:prio",
    })
    local container = assert(env.deps.NativeApply.ApplyLane(rootFrame, lane, parent))
    assert(env.stats.buttonsCreated == 50, "5 priority groups create 50 buttons")
    assert(env.stats.iconsBound == 5, "priority lane must style only 5/50 buttons, got " .. env.stats.iconsBound)
    for i = 1, 5 do
        local key = container._msufA3PriorityGroupKeys[i]
        local b = container._groups[key]:Acquire()
        assert(b._styled == true and container[i] == b, "priority slot " .. i .. " must acquire its styled LIFO button")
    end
end

-- 4b. More priority spells than places: every spell has an owner, the first active ones show, never more than Max
local PRIORITY_SPELLS = { 101, 102, 103, 104, 105, 106 }
local function PriorityLane(max, perRow, vertical, overrides)
    local cols = vertical and 1 or math.min(perRow, max)
    local rows = vertical and max or math.ceil(max / perRow)
    local lane = MakeLane({
        kind = "custom1", rootKey = "CustomAuras1", customPriority = true, customPrioritySpellIDs = PRIORITY_SPELLS,
        max = max, perRow = perRow, cols = cols, rows = rows, verticalGrowth = vertical,
        width = cols * 24 - 2, height = rows * 24 - 2, _msufA3StructuralSignature = "str:prio",
    })
    for key, value in pairs(overrides or {}) do lane[key] = value end
    return lane
end

-- The placement of Blizzard's AnchorUtil.ApplyFlowLayout, for groups of one icon in layoutIndex order.
local function VisibleIcons(container, active)
    local visible, first = {}, true
    local primary, cross, used, depth = 0, 0, 0, 0
    local function NextLine(gap) primary, cross, used, depth = 0, cross + depth + gap, 0, 0 end
    for _, key in ipairs(container._msufA3PriorityGroupKeys) do
        local group, shown = container._groups[key], nil
        for spellID in pairs(group.candidates.includeSpellIDs) do if active[spellID] then shown = spellID end end
        if shown then
            local layout, vertical = group.layout, container._flowAxis == 1
            local size = vertical and layout.elementHeight or layout.elementWidth
            local deep = vertical and layout.elementWidth or layout.elementHeight
            if not first and layout.groupSpacing > 0 then
                if used > 0 and used + layout.groupSpacing > container._lineSize then
                    NextLine(layout.groupLineSpacing)
                else
                    primary, used = primary + layout.groupSpacing, used + layout.groupSpacing
                end
            end
            if used > 0 and used + size > container._lineSize then NextLine(layout.lineSpacing) end
            local x, y = vertical and cross or primary, vertical and primary or cross
            if x < 5000 and y < 5000 then visible[#visible + 1] = { spell = shown, x = x, y = y } end
            primary, used = primary + size + layout.elementSpacing, used + size + layout.elementSpacing
            depth, first = math.max(depth, deep), false
        end
    end
    return visible
end

for _, case in ipairs({ { 1, 4 }, { 1, 1, true }, { 2, 4 }, { 3, 3 }, { 3, 1, true }, { 4, 1 }, { 4, 2 }, { 3, 2 }, { 5, 3 }, { 6, 4 } }) do
    local max, perRow, vertical = case[1], case[2], case[3]
    local env = NewEnvironment()
    local parent = env.NewRegion("Frame", nil)
    local container = assert(env.deps.NativeApply.ApplyLane(env.NewRegion("Frame", parent), PriorityLane(max, perRow, vertical), parent))
    local name = ("max %d, %d per %s"):format(max, perRow, vertical and "column" or "row")
    for bits = 1, 2 ^ #PRIORITY_SPELLS - 1 do
        local active, ordered = {}, {}
        for i, spellID in ipairs(PRIORITY_SPELLS) do
            if math.floor(bits / 2 ^ (i - 1)) % 2 == 1 then active[spellID], ordered[#ordered + 1] = true, spellID end
        end
        local visible = VisibleIcons(container, active)
        local oneLine = vertical or perRow == 1 or max <= perRow
        local least = oneLine and math.min(max, #ordered) or max < #PRIORITY_SPELLS and 1 or #ordered
        local label = name .. ", active " .. table.concat(ordered, " ")
        assert(#visible >= least and #visible <= max, label .. ": " .. #visible .. " icons in view")
        for i, icon in ipairs(visible) do
            local col = vertical and 0 or (i - 1) % perRow
            local row = vertical and i - 1 or math.floor((i - 1) / perRow)
            assert(icon.spell == ordered[i] and icon.x == col * 24 and icon.y == row * 24, label .. ": wrong place " .. i)
        end
    end
end

do
    -- A column uses icon height even with horizontal growth and non-square icons.
    local env = NewEnvironment({ secret = true })
    local parent = env.NewRegion("Frame", nil)
    local lane = PriorityLane(3, 1, false, { buttonHeight = 12, height = 36, spacing = 0 })
    local container = assert(env.deps.NativeApply.ApplyLane(env.NewRegion("Frame", parent), lane, parent))
    local active = { [101] = true, [103] = true, [104] = true, [106] = true }
    local icons = VisibleIcons(container, active)
    assert(#icons == 3 and icons[3].spell == 104 and icons[3].x == 0 and icons[3].y == 24,
        "a non-square priority column lost a visible icon or exceeded Max")
end

do
    -- An aura listed under two of its IDs still shows once.
    local env = NewEnvironment({ aliases = { [101] = { 104 }, [104] = { 101 } } })
    local parent = env.NewRegion("Frame", nil)
    local container = assert(env.deps.NativeApply.ApplyLane(env.NewRegion("Frame", parent), PriorityLane(3, 3), parent))
    assert(#VisibleIcons(container, { [101] = true }) == 1 and #VisibleIcons(container, { [104] = true }) == 1, "aliased aura shown twice")

    -- One-icon portrait: whichever spell fills it wears the portrait mask, only the first one writes on the holder.
    env = NewEnvironment()
    local holder = env.NewRegion("Frame", nil)
    holder._msufMaskActive, holder.mask = true, {}
    container = assert(env.deps.NativeApply.ApplyLane(env.NewRegion("Frame", holder), PriorityLane(1, 4, false, {
        kind = "targetDotPortrait", rootKey = "TargetDotPortrait", portraitOverlay = true, spacing = 0,
    }), holder))
    assert(#VisibleIcons(container, { [103] = true }) == 1 and #VisibleIcons(container, { [102] = true, [103] = true }) == 1)
    for i = 1, 3 do
        local button = container._groups[container._msufA3PriorityGroupKeys[i]]:Acquire()
        assert(button.Icon._mask == holder.mask, "portrait spell " .. i .. " lost the portrait mask")
        assert(button._msufA3TextOverlay._allPoints == (i == 1 and holder or button), "portrait spell " .. i .. " writes in the wrong place")
    end
end

-- 5. GroupSlots mixed flow + trailingFlow: only flow.max + trailing.max styled, alpha carried, secret resize recreates
do
    local env = NewEnvironment({ secret = false, combat = false, is122 = false })
    local parent = env.NewRegion("Frame", nil)
    parent._group = true
    local rootFrame = env.NewRegion("Frame", parent)
    rootFrame._msufA3NativeRoot = true
    local flowLane = MakeLane({ kind = "buff", rootKey = "Buffs", max = 4, alpha = 0.6 })
    local trailingLane = MakeLane({ kind = "debuff", rootKey = "Debuffs", max = 3, alpha = 0.75, nativeFilter = "HARMFUL" })
    local owner = {
        kind = "groupAuraOwner", rootKey = "GroupSlots", unit = "raid1",
        flowLane = flowLane, trailingFlowLane = trailingLane, _msufA3StructuralSignature = "gs:1",
    }
    local container = assert(env.deps.NativeApply.ApplyGroupSlots(rootFrame, owner, parent))
    assert(env.stats.buttonsCreated == 20 and env.stats.iconsBound == 7,
        "GroupSlots must style 7/20 buttons, got " .. env.stats.iconsBound)
    local b1 = container._groups["msuf_buff"]:Acquire()
    local b2 = container._groups["msuf_debuff"]:Acquire()
    assert(b1._styled and b1:GetAlpha() == 0.6, "flow button must keep lane alpha 0.6")
    assert(b2._styled and b2:GetAlpha() == 0.75, "trailing flow button must keep lane alpha 0.75")

    env.SetSecret(true)
    local ownerBigger = {
        kind = "groupAuraOwner", rootKey = "GroupSlots", unit = "raid1",
        flowLane = MakeLane({ kind = "buff", rootKey = "Buffs", max = 7, alpha = 0.6 }),
        trailingFlowLane = trailingLane, _msufA3StructuralSignature = "gs:1",
    }
    local replacement = assert(env.deps.NativeApply.ApplyGroupSlots(rootFrame, ownerBigger, parent))
    assert(replacement ~= container, "secret max increase on unstyled GroupSlots must recreate cleanly")
    for i = 1, 7 do
        assert(replacement._groups["msuf_buff"]:Acquire()._styled == true)
    end
end

-- 6. Secret-state & PLAYER_REGEN_DISABLED combat race (MSUF.Util.InCombat() while InCombatLockdown()==false)
do
    local env = NewEnvironment({ secret = true, combat = true, is122 = false })
    local parent = env.NewRegion("Frame", nil)
    local rootFrame = env.NewRegion("Frame", parent)
    rootFrame._msufA3NativeRoot = true
    assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 4 }), parent))
    assert(env.stats.iconsBound == 10, "secret creation must style eagerly inside initializeFrame")

    -- PLAYER_REGEN_DISABLED race: InCombatLockdown() is still false, MSUF.Util.InCombat() is true -> must stay eager.
    local envRace = NewEnvironment({ secret = false, combat = false, utilCombat = true, is122 = false })
    local pR = envRace.NewRegion("Frame", nil)
    local rR = envRace.NewRegion("Frame", pR)
    rR._msufA3NativeRoot = true
    assert(envRace.deps.NativeApply.ApplyLane(rR, MakeLane({ max = 4 }), pR))
    assert(envRace.stats.iconsBound == 10, "MSUF.Util.InCombat() regen race must force eager styling")

    -- Unexpected OOC post-init seal: latches deferBatchBlocked and immediately retries eagerly without dropping lane!
    local envDeny = NewEnvironment({ secret = false, combat = false, forceDenyPostInit = true, is122 = false })
    local pD = envDeny.NewRegion("Frame", nil)
    local rD = envDeny.NewRegion("Frame", pD)
    rD._msufA3NativeRoot = true
    local recovered = assert(envDeny.deps.NativeApply.ApplyLane(rD, MakeLane({ max = 4 }), pD),
        "post-init seal refusal must retry eagerly instead of dropping lane")
    assert(recovered._groups[recovered._msufA3ManagedGroupKey]:Acquire()._styled == true)

    -- Same eager retry check on CreateNativeGroupSlots.
    local envDenyGS = NewEnvironment({ secret = false, combat = false, forceDenyPostInit = true, is122 = false })
    local pG = envDenyGS.NewRegion("Frame", nil)
    pG._group = true
    local rG = envDenyGS.NewRegion("Frame", pG)
    rG._msufA3NativeRoot = true
    local gsOwner = {
        kind = "groupAuraOwner", rootKey = "GroupSlots", unit = "raid1",
        flowLane = MakeLane({ kind = "buff", rootKey = "Buffs", max = 4 }),
        _msufA3StructuralSignature = "gs:retry",
    }
    local recoveredGS = assert(envDenyGS.deps.NativeApply.ApplyGroupSlots(rG, gsOwner, pG),
        "GroupSlots post-init seal refusal must retry eagerly instead of dropping frame auras")
    assert(recoveredGS._groups["msuf_buff"]:Acquire()._styled == true)
end

-- 7. Retail 12.2.0 SuspendAuraDisplay/ResumeAuraDisplay: deferred AND eager (no premature resume inside initializeFrame!)
do
    local env = NewEnvironment({ secret = false, combat = false, is122 = true })
    local parent = env.NewRegion("Frame", nil)
    local rootFrame = env.NewRegion("Frame", parent)
    rootFrame._msufA3NativeRoot = true
    local container = assert(env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 3 }), parent))
    -- 10 initial ResumeAuraDisplay from Blizzard CreateBatch + 3 from EndBatch = 13.
    assert(env.stats.displayUpdates == 13,
        "12.2.0 EndBatch expected 13 display updates, got " .. env.stats.displayUpdates)
    env.deps.NativeApply.ApplyLane(rootFrame, MakeLane({ max = 5 }), parent)
    assert(env.stats.displayUpdates == 15,
        "12.2.0 resize expected 15 display updates, got " .. env.stats.displayUpdates)

    -- Eager 12.2.0 path (max=12): inside initializeFrame Blizzard already suspended; must NOT double-update!
    local envEager = NewEnvironment({ secret = false, combat = false, is122 = true })
    local pE = envEager.NewRegion("Frame", nil)
    local rE = envEager.NewRegion("Frame", pE)
    rE._msufA3NativeRoot = true
    local cE = assert(envEager.deps.NativeApply.ApplyLane(rE, MakeLane({ max = 12 }), pE))
    assert(envEager.stats.displayUpdates == 10,
        "12.2.0 eager initializeFrame must keep Blizzard suspension intact (expected 10 updates, got "
            .. envEager.stats.displayUpdates .. ")")
    -- Combat batch #2 grow on 12.2.0: must also yield exactly +10 (NOT +20!).
    local gE = cE._groups[cE._msufA3ManagedGroupKey]
    for _ = 1, 11 do gE:Acquire() end
    assert(envEager.stats.displayUpdates == 20,
        "12.2.0 batch #2 grow must yield 20 total updates, got " .. envEager.stats.displayUpdates)
end

-- 8. WorldTransition on WoW Forever (IsForever=true, Interface=16001) reuses via UpdateAllAuras instead of recreating!
do
    local ns = { Auras3RuntimeFactories = {}, Client = { Interface = 16001, IsRetail = true, IsForever = true } }
    local a3 = {
        Runtime = { WorldTransition = {}, Containers = {}, Identity = {}, IdentityRefresh = {}, Presence = {},
            NativeApply = { ReplaceIfStuck = function() end } },
        SpellIndicators = {},
    }
    local refreshed, recreated = 0, 0
    a3.Runtime.Containers = {
        ManagedAuraContainerSupportsGeometryRepair = function() return true end,
        NativeContainerVisible = function() return true end,
        SyncManagedAuraContainerGeometry = function() return true end,
    }
    a3.Runtime.Identity = { UpdateGroupAuraAssistState = function() end }
    LoadRuntime("WorldTransition", ns)
    local wt = ns.Auras3RuntimeFactories.WorldTransition("MidnightSimpleUnitFrames", ns, a3, {}, function() end, {
        Identity = { IsLiveGroupAuraFrame = function() return true end, ContainerOwnsHelpfulAuras = function() return true end },
        Presence = { SyncCuratedBigDefensiveContainer = function() return false end },
    })
    wt.Bind({
        ApplyLane = function() recreated = recreated + 1; return {} end,
        RecreateGroupSlots = function() recreated = recreated + 1; return {} end,
    })
    local owner = {
        _msufA3GroupSlotsRoot = true, _msufA3NativeLaneConfig = {},
        _msufA3ParentFrame = {}, _msufA3Root = {},
        UpdateAllAuras = function() refreshed = refreshed + 1 end,
    }
    assert(wt.RefreshUnit("raid1", { [owner] = true }, true, false, true))
    assert(refreshed == 1 and recreated == 0,
        "WoW Forever must rebind helpful containers via UpdateAllAuras")
end

-- 9. Combat Identity.SetUnitAuraIdentityOwnerReady skips redundant SetEnabled when IsEnabled already matches!
do
    local ns = { Auras3RuntimeFactories = {}, Require = function() return function() return false end end }
    local a3 = { Runtime = { Identity = {}, Presence = { UnitAuraOwnerPresent = function() return true end } }, SpellIndicators = {} }
    LoadRuntime("Identity", ns)
    local identity = ns.Auras3RuntimeFactories.Identity("MidnightSimpleUnitFrames", ns, a3, {}, function() end, {
        Platform = { RunNextFrame = function() end, issecretvalue = function() return false end },
        OwnerConfig = { GetGroupSlotsRootConfig = function() return nil end },
        ConfigValues = { IsGroupFrame = function() return false end, UnitCanAssistForAuraIdentity = function() return true end },
    })
    local enabledState, enableCalls = true, 0
    local owner = {
        _msufA3NativeRegistered = true,
        _msufA3NativeLaneConfig = { kind = "buff", identityCandidateMode = "assist", alpha = 1 },
        IsEnabled = function() return enabledState end,
        SetEnabled = function(_, v) enabledState = v; enableCalls = enableCalls + 1 end,
        SetAlphaFromBoolean = function() end,
    }
    identity.SetUnitAuraIdentityOwnerReady(owner, true, false)
    identity.SetUnitAuraIdentityOwnerReady(owner, true, true)
    assert(enableCalls == 0, "redundant SetEnabled(true) on already-enabled owner must be skipped")
    identity.SetUnitAuraIdentityOwnerReady(owner, false, false)
    assert(enableCalls == 1 and enabledState == false, "polarity change must disable owner once")
    identity.SetUnitAuraIdentityOwnerReady(owner, false, true)
    assert(enableCalls == 1, "already-disabled owner must not call SetEnabled(false) again")
end

-- 10. Non-icon SpellIndicators (square, number, hiddenVisual) skip Icon texture creation and SetIcon binding!
do
    local env = NewEnvironment({ secret = false, combat = false })
    C_StringUtil = { CreateNumericRuleFormatter = function() return { SetBreakpoints = function() end } end }
    for _, case in ipairs({
        { name = "square", lane = { kind = "spellIndicator", visual = "square", size = 14, buttonWidth = 14, buttonHeight = 14, alpha = 1, showTooltip = false } },
        { name = "number", lane = { kind = "spellIndicator", visual = "number", size = 18, buttonWidth = 18, buttonHeight = 18, alpha = 1, showTooltip = false, showStacks = true, stackSize = 14, color = { 1, 1, 1, 1 } } },
        { name = "hiddenVisual", lane = { kind = "spellIndicator", visual = "icon", hiddenVisual = true, size = 18, buttonWidth = 18, buttonHeight = 18, alpha = 1, showTooltip = false } },
    }) do
        local beforeIcons = env.stats.iconsBound
        local btn = env.NewAuraButton(nil)
        env.deps.ButtonVisuals.PrepareAuraButton(btn, case.lane, 1)
        assert(btn.Icon == nil, case.name .. " indicator must not allocate button.Icon")
        assert(env.stats.iconsBound == beforeIcons, case.name .. " indicator must not call SetIcon")
    end
    local iconBtn = env.NewAuraButton(nil)
    local beforeIcons = env.stats.iconsBound
    env.deps.ButtonVisuals.PrepareAuraButton(iconBtn, {
        kind = "spellIndicator", visual = "icon", size = 18, buttonWidth = 18, buttonHeight = 18, alpha = 1, showTooltip = false,
    }, 1)
    assert(iconBtn.Icon ~= nil and env.stats.iconsBound == beforeIcons + 1,
        "icon indicator must still allocate and bind button.Icon")
end

print("PASS auras3_batch_skip_and_perf_smoke: all 10 suites passed (12.1.7, 12.2.0, Forever)")
