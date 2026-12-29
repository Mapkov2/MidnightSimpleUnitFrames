-- Red-first verification for the 5 non-Perfy Auras3 optimizations:
--  1. DurationTextBinding whole-second interval (0.33s) & zero redundant SetFormatter
--  2. UNIT_FLAGS/UNIT_FACTION isolation on neutral GroupSlots DispelSensor containers
--  3. OOC frame-budgeted bulk group AuraContainer pacing + PLAYER_REGEN_DISABLED flush
--  4. Omitting _msufA3TextOverlay child Frame when no child frame sits above visualOwner
--  5. UnitFrame max==1 slot consolidation into shared unitAuraOwner containers
-- Usage: lua tools/tests/auras3_non_perfy_optimizations_smoke.lua <repoRoot>
local root = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local runtimeDir = root .. "/MidnightSimpleUnitFrames/Auras3/Runtime/"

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

-- ============================================================================
-- 1. DurationTextBinding: 0.33s interval when decimalSec == 0, 0.1s when > 0,
--    and PrepareCooldownText passes only options.binding (no redundant textFormatter).
-- ============================================================================
do
    local lastBinding, lastSetDurationOpts
    C_StringUtil = {
        CreateNumericRuleFormatter = function()
            return { AddBreakpoint = function() end }
        end,
    }
    C_DurationUtil = {
        CreateDurationTextBinding = function()
            local b = {}
            function b:SetFormatter(f) self.formatter = f end
            function b:SetZeroDurationText(t) self.zero = t end
            function b:SetExpiredText(t) self.expired = t end
            function b:SetUpdateInterval(i) self.interval = i end
            function b:SetEnabled(e) self.enabled = e end
            lastBinding = b
            return b
        end,
    }
    Enum = { NumericRuleFormatRounding = { Up = 1, Down = 2 } }
    local ns = {
        Auras3RuntimeFactories = {},
        Util = { IsSecret = function() return false end },
        Require = function(name)
            if name == "MSUF_PixelLayoutRegion" then return function(r) return r end end
            if name == "MSUF_GetPhysicalPixelSize" then return function() return 1 end end
            if name == "MSUF_GetGlobalFontSettings" then
                return function() return "Fonts\\FRIZQT__.TTF", "OUTLINE", 1, 1, 1, 12, false end
            end
            return function() end
        end,
        Optional = function() return nil end,
    }
    local A3 = {
        Runtime = { DurationText = {}, ButtonVisuals = {} },
        SpellIndicators = { RefreshFrameEffects = function() end },
        GetNativeVisualSignature = function() return "v1" end,
        GetNativeVisualRefreshToken = function() return "v1" end,
        GetNativeVisualInputs = function()
            return {
                token = "v1", general = {}, suffixes = {},
                font = { "Fonts\\FRIZQT__.TTF", "OUTLINE", 1, 1, 1, false },
                durationColor = { 1, 1, 1 },
            }
        end,
        GetDurationBarColor = function() return 1, 1, 1 end,
        ApplyAuraIconShape = function() end,
        BindPandemicRegion = function() end,
        MockAuraPainter = {
            ClearAuraBarDecoration = function() end,
            LayoutAuraBarName = function() end,
            BindAuraBarTints = function() end,
        },
    }
    MSUF_DB = { general = {}, auras3 = { shared = {} } }
    LoadRuntime("DurationText", ns)
    LoadRuntime("ButtonVisuals", ns)

    local deps = {
        Platform = {
            Clamp01 = function(v, fb) return tonumber(v) or fb or 1 end,
            ClampNumber = function(v, fb) return tonumber(v) or fb or 0 end,
            CreateFrame = function()
                local f = { _isFrame = true }
                function f:Show() end
                function f:Hide() end
                function f:ClearAllPoints() end
                function f:SetAllPoints() end
                function f:SetFrameLevel() end
                function f:GetFrameLevel() return 1 end
                function f:EnableMouse() end
                function f:CreateFontString()
                    local fs = { _parent = f }
                    function fs:GetParent() return self._parent end
                    function fs:Show() end
                    function fs:Hide() end
                    function fs:ClearAllPoints() end
                    function fs:SetPoint() end
                    function fs:SetDrawLayer() end
                    function fs:SetTextColor() end
                    function fs:SetShadowOffset() end
                    function fs:SetJustifyH() end
                    function fs:SetJustifyV() end
                    return fs
                end
                return f
            end,
            FrameLayers = {},
            Round = function(v) return math.floor((v or 0) + 0.5) end,
            STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF",
            ResolveFrameStrata = function() return "MEDIUM" end,
            SyncFrameStrata = function() end,
            InCombat = function() return false end,
            OutlineIconLane = function() return false end,
            BindLaneHost = function() end,
        },
        Schema = {
            DEFAULT_SHARED = {
                iconSize = 24, spacing = 2, durationBarHeight = 2,
                stackTextSize = 12, cooldownDecimalSeconds = 3,
            },
        },
        Appearance = {
            DS = {},
            Shape = {
                RECTANGLE = "RECTANGLE",
                Normalize = function(s) return s or "RECTANGLE" end,
                ApplyIconShadow = function() end,
                ApplyIconBorder = function() end,
            },
        },
        ConfigValues = { ApplyAuraIconZoom = function() end, GetAuraBorderOptions = function() return {} end },
        CustomConfig = { ManagedLaneFrameLevel = function() return 1 end, ResolveLaneParentFrame = function(p) return p end },
        NativeContract = { ValidateNativeAuraButtonContract = function() return true end },
    }
    deps.DurationText = ns.Auras3RuntimeFactories.DurationText("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)
    deps.ButtonVisuals = ns.Auras3RuntimeFactories.ButtonVisuals("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)

    local s0 = assert(deps.DurationText.BuildAuraDurationStyle({ cooldownDecimalSeconds = 0 }))
    assert(s0.updateInterval == 0.33, "whole-second updateInterval must be 0.33s, got " .. tostring(s0.updateInterval))
    assert(lastBinding.interval == 0.33, "binding:SetUpdateInterval must receive 0.33s")
    local s3 = assert(deps.DurationText.BuildAuraDurationStyle({ cooldownDecimalSeconds = 3 }))
    assert(s3.updateInterval == 0.1, "decimal updateInterval must stay 0.1s, got " .. tostring(s3.updateInterval))

    -- ========================================================================
    -- 4. Omit _msufA3TextOverlay child Frame when no child frame sits above visualOwner
    -- ========================================================================
    local createdOverlayFrames = 0
    deps.Platform.CreateFrame = function(kind, _, parent)
        if kind == "Frame" then createdOverlayFrames = createdOverlayFrames + 1 end
        local f = { _kind = kind, _parent = parent }
        function f:Show() end; function f:Hide() end
        function f:ClearAllPoints() end; function f:SetAllPoints() end
        function f:SetPoint() end; function f:SetHeight() end; function f:SetWidth() end
        function f:SetFrameLevel() end; function f:GetFrameLevel() return 1 end
        function f:EnableMouse() end
        function f:SetStatusBarTexture() end; function f:SetMinMaxValues() end
        function f:SetValue() end; function f:SetStatusBarColor() end; function f:SetReverseFill() end
        function f:SetHideCountdownNumbers() end; function f:SetDrawBling() end; function f:SetDrawEdge() end
        function f:SetDrawSwipe() end; function f:SetSwipeColor() end; function f:SetReverse() end
        function f:CreateFontString()
            local fs = { _parent = f }
            function fs:GetParent() return self._parent end
            function fs:Show() end; function fs:Hide() end
            function fs:ClearAllPoints() end; function fs:SetPoint() end
            function fs:SetDrawLayer() end; function fs:SetTextColor() end; function fs:SetShadowOffset() end
            function fs:SetJustifyH() end; function fs:SetJustifyV() end
            return fs
        end
        return f
    end
    deps.ButtonVisuals = ns.Auras3RuntimeFactories.ButtonVisuals("MidnightSimpleUnitFrames", ns, A3, {}, function() end, deps)

    local function MakeButton()
        local b = {}
        function b:GetParent() return nil end
        function b:ClearAllPoints() end; function b:SetPoint() end; function b:SetSize() end
        function b:SetAlpha() end; function b:GetFrameLevel() return 1 end
        function b:SetMouseClickEnabled() end; function b:SetMouseMotionEnabled() end; function b:SetCancelAuraButtons() end
        function b:SetIcon() end; function b:ClearIcon() end
        function b:SetDurationCooldown() end; function b:ClearDurationCooldown() end
        function b:SetDurationBar() end; function b:ClearDurationBar() end
        function b:SetDurationText(_, opts)
            lastSetDurationOpts = {}
            for k, v in pairs(opts or {}) do lastSetDurationOpts[k] = v end
        end
        function b:ClearDurationText() end
        function b:SetApplicationCount() end; function b:ClearApplicationCount() end
        function b:AddDispelTypeTexture() end; function b:ClearDispelTypeTextures() end
        function b:SetDispelTypeText() end; function b:ClearDispelTypeText() end
        function b:SetSpellName() end; function b:ClearSpellName() end
        function b:CreateTexture()
            local t = {}
            function t:ClearAllPoints() end; function t:SetAllPoints() end
            function t:SetAlpha() end; function t:Show() end; function t:Hide() end
            return t
        end
        function b:CreateFontString()
            local fs = { _parent = b }
            function fs:GetParent() return self._parent end
            function fs:Show() end; function fs:Hide() end
            function fs:ClearAllPoints() end; function fs:SetPoint() end
            function fs:SetDrawLayer() end; function fs:SetTextColor() end; function fs:SetShadowOffset() end
            function fs:SetJustifyH() end; function fs:SetJustifyV() end
            return fs
        end
        return b
    end

    -- Case A: No swipe, no bar, no portrait, no pandemic -> 0 overlay Frame created!
    -- Also verifies SetDurationText receives ONLY options.binding (no redundant textFormatter!).
    local bNoSwipe = MakeButton()
    deps.ButtonVisuals.PrepareAuraButton(bNoSwipe, {
        kind = "buff", unit = "raid1", size = 22, perRow = 4,
        showCooldownSwipe = false, showCooldownText = true, showStacks = true,
        showDurationBar = false, cooldownDecimalSeconds = 0,
    }, 1)
    assert(createdOverlayFrames == 0 and bNoSwipe._msufA3TextOverlay == nil,
        "button without swipe/bar/portrait/pandemic must not allocate _msufA3TextOverlay Frame")
    assert(bNoSwipe.Text:GetParent() == bNoSwipe and bNoSwipe.Count:GetParent() == bNoSwipe,
        "Text and Count must parent directly onto visualOwner when overlay is omitted")
    assert(lastSetDurationOpts.binding ~= nil and lastSetDurationOpts.textFormatter == nil and lastSetDurationOpts.formatter == nil,
        "SetDurationText with binding must omit redundant textFormatter/formatter keys")

    -- Case B: With swipe enabled -> MUST create _msufA3TextOverlay above Cooldown!
    local bSwipe = MakeButton()
    deps.ButtonVisuals.PrepareAuraButton(bSwipe, {
        kind = "buff", unit = "raid1", size = 22, perRow = 4,
        showCooldownSwipe = true, showCooldownText = true, showStacks = true,
        showDurationBar = false, cooldownDecimalSeconds = 3,
    }, 1)
    assert(bSwipe._msufA3TextOverlay ~= nil and bSwipe.Text:GetParent() == bSwipe._msufA3TextOverlay,
        "button with Cooldown swipe must still create _msufA3TextOverlay")

    -- Case C: With pandemic visual enabled (even without swipe) -> MUST create _msufA3TextOverlay!
    local bPandemic = MakeButton()
    deps.ButtonVisuals.PrepareAuraButton(bPandemic, {
        kind = "debuff", unit = "raid1", size = 22, perRow = 4,
        showCooldownSwipe = false, showCooldownText = true, showStacks = false,
        showDurationBar = false, pandemicEnabled = true, pandemicVisualEnabled = true,
    }, 1)
    assert(bPandemic._msufA3TextOverlay ~= nil,
        "button with pandemic visual must still create _msufA3TextOverlay")

    -- Case D: Spell Indicator icon glow (child Frame at level + 4) without swipe -> MUST create _msufA3TextOverlay!
    local bGlow = MakeButton()
    deps.ButtonVisuals.PrepareAuraButton(bGlow, {
        kind = "spellIndicator", unit = "raid1", size = 22, perRow = 1,
        visual = "icon", iconEffect = "glow",
        showCooldownSwipe = false, showCooldownText = true, showStacks = true,
        showDurationBar = false,
    }, 1)
    assert(bGlow._msufA3TextOverlay ~= nil,
        "Spell Indicator icon glow must keep _msufA3TextOverlay above glow frame")

    -- Case E: BAR_ONLY duration bar -> MUST create _msufA3TextOverlay!
    local bBar = MakeButton()
    deps.ButtonVisuals.PrepareAuraButton(bBar, {
        kind = "buff", unit = "raid1", size = 22, perRow = 1,
        showCooldownSwipe = false, showCooldownText = true, showStacks = false,
        showDurationBar = true, durationBarDisplay = "BAR_ONLY",
    }, 1)
    assert(bBar._msufA3TextOverlay ~= nil,
        "BAR_ONLY duration bar must keep _msufA3TextOverlay above StatusBar")

    -- Case F: Explicit auraBarFill direction string ("RIGHT") -> MUST create _msufA3TextOverlay!
    local bBarFill = MakeButton()
    deps.ButtonVisuals.PrepareAuraButton(bBarFill, {
        kind = "buff", unit = "raid1", size = 22, perRow = 1,
        buttonWidth = 120, buttonHeight = 22,
        showCooldownSwipe = false, showCooldownText = true, showStacks = false,
        showDurationBar = false, auraBarFill = "RIGHT",
    }, 1)
    assert(bBarFill._msufA3TextOverlay ~= nil,
        "auraBarFill string ('RIGHT') must keep _msufA3TextOverlay")
end

-- ============================================================================
-- 2 & 5. OwnerConfig: UNIT_FLAGS isolation on neutral GroupSlots + UnitFrame max==1 consolidation
-- ============================================================================
do
    local ns = {
        Auras3RuntimeFactories = {},
        AuraConfig = { CombinedAuraBarLanes = function() return nil, nil end },
    }
    local A3 = {
        Runtime = { OwnerConfig = {} },
        SpellIndicators = {
            RootConfig = function(cfg) return cfg.spellIndicators end,
            PartitionRoot = function(root, mode) return root and root._mode == mode and root or nil end,
        },
    }
    LoadRuntime("OwnerConfig", ns)
    local oc = ns.Auras3RuntimeFactories.OwnerConfig("MidnightSimpleUnitFrames", ns, A3, {}, function() end, {
        Signatures = {
            SensorLayoutSignature = function() return "sl" end,
            SensorStructuralSignature = function() return "ss" end,
        },
    })

    -- Item 2: Raid frame with neutral DispelSensor + exact-ID Buffs (BIG_DEFENSIVE/blacklist) + pure-token Debuffs:
    -- GroupSlots must choose pure-token Debuffs so DispelSensor stays free of Blizzard UNIT_FLAGS reparses!
    local groupCfg = {
        group = true, enabled = true, unit = "raid1", groupAssistGate = false,
        sensors = {
            dispelBorder = { enabled = true, unit = "raid1", max = 1, layer = 5, _msufA3StructuralSignature = "ds", _msufA3LayoutSignature = "dl" },
        },
        lanes = {
            buff = {
                enabled = true, kind = "buff", rootKey = "Buffs", unit = "raid1", max = 4, alpha = 1,
                candidateFilters = { excludeSpellIDs = { [12345] = true } },
                _msufA3StructuralSignature = "sb",
            },
            debuff = {
                enabled = true, kind = "debuff", rootKey = "Debuffs", unit = "raid1", max = 3, alpha = 1,
                _msufA3StructuralSignature = "sd",
            },
        },
    }
    local gs = assert(oc.GetGroupSlotsRootConfig(groupCfg))
    assert(gs.flowLane and gs.flowLane.rootKey == "Debuffs",
        "GroupSlots with pure DispelSensor must pick non-exact-ID Debuffs over exact-ID Buffs, got "
            .. tostring(gs.flowLane and gs.flowLane.rootKey))

    -- Item 2B: Neutral GroupSlots with pure DispelSensor + ONLY exact-ID lanes must leave exact-ID lanes off GroupSlots!
    local groupOnlyExact = {
        group = true, enabled = true, unit = "raid1", groupAssistGate = false,
        sensors = {
            dispelBorder = {
                enabled = true, unit = "raid1", max = 1, layer = 5,
                _msufA3StructuralSignature = "ds", _msufA3LayoutSignature = "dl",
            },
        },
        lanes = {
            buff = {
                enabled = true, kind = "buff", rootKey = "Buffs", unit = "raid1", max = 4, alpha = 1,
                candidateFilters = { includeSpellIDs = { [17] = true } },
                _msufA3StructuralSignature = "sb",
            },
        },
    }
    local gsExact = assert(oc.GetGroupSlotsRootConfig(groupOnlyExact))
    assert(gsExact.flowLane == nil, "pure DispelSensor must not absorb exact-ID flow lane")

    -- Item 5A: Unit frame WITHOUT DispelSensor, with Buffs (max=3) + CustomAuras1 (max=1) + CustomAuras2 (max=1) (all pure-token):
    -- Must consolidate all 3 into ONE UnitAuraNeutral container!
    local unitCfg = {
        group = false, enabled = true, unit = "player", sensors = {},
        lanes = {
            buff = { enabled = true, kind = "buff", rootKey = "Buffs", unit = "player", max = 3, alpha = 1, _msufA3StructuralSignature = "ub" },
            custom1 = { enabled = true, kind = "custom1", rootKey = "CustomAuras1", unit = "player", max = 1, alpha = 1, _msufA3StructuralSignature = "uc1" },
            custom2 = { enabled = true, kind = "custom2", rootKey = "CustomAuras2", unit = "player", max = 1, alpha = 1, _msufA3StructuralSignature = "uc2" },
        },
    }
    local plan = assert(oc.GetNativeOwnerPlan(unitCfg))
    local neutralOwner = assert(plan.owners.UnitAuraNeutral,
        "UnitFrame with compatible max==1 slots + flow lane must merge into UnitAuraNeutral")
    assert(neutralOwner.flowLane and neutralOwner.flowLane.rootKey == "Buffs", "UnitAuraNeutral must own Buffs flowLane")
    assert(neutralOwner.slotLanes and #neutralOwner.slotLanes == 2, "UnitAuraNeutral must own both max==1 custom slots")
    assert(plan.ownedLaneKeys.Buffs and plan.ownedLaneKeys.CustomAuras1 and plan.ownedLaneKeys.CustomAuras2)

    -- Item 5B: Unit frame with ONLY Buffs (max=3) + Debuffs (max=4) (no max==1 slots): must NOT wrap standalone flow lanes!
    local unitNoMerge = {
        group = false, enabled = true, unit = "target", sensors = {},
        lanes = {
            buff = { enabled = true, kind = "buff", rootKey = "Buffs", unit = "target", max = 3, alpha = 1, _msufA3StructuralSignature = "ub" },
            debuff = { enabled = true, kind = "debuff", rootKey = "Debuffs", unit = "target", max = 4, alpha = 1, _msufA3StructuralSignature = "ud" },
        },
    }
    local planNoMerge = assert(oc.GetNativeOwnerPlan(unitNoMerge))
    assert(planNoMerge.owners.UnitAuraNeutral == nil and not next(planNoMerge.ownedLaneKeys),
        "UnitFrame without shareable max==1 slots must keep standalone lane roots")

    -- Item 5C: Must NOT merge an exact-ID max==1 lane into a pure-token flow lane (respects UNIT_FLAGS isolation!).
    local unitIsolated = {
        group = false, enabled = true, unit = "player", sensors = {},
        lanes = {
            buff = { enabled = true, kind = "buff", rootKey = "Buffs", unit = "player", max = 3, alpha = 1, _msufA3StructuralSignature = "ub" },
            custom1 = {
                enabled = true, kind = "custom1", rootKey = "CustomAuras1", unit = "player", max = 1, alpha = 1,
                sourceSpellIDs = { [17] = true },
                candidateFilters = { includeSpellIDs = { [17] = true } },
                _msufA3StructuralSignature = "uc1",
            },
        },
    }
    local planIso = assert(oc.GetNativeOwnerPlan(unitIsolated))
    assert(planIso.owners.UnitAuraNeutral == nil,
        "exact-ID max==1 lane must not drag UNIT_FLAGS onto a pure-token flow lane")

    -- Item 5D: Realistic custom UnitFrame lanes (WITH sourceSpellIDs) merge into UnitAuraAssist;
    -- pandemicFrameEffect stays separate; pure sensor stays separate from exact-ID lanes!
    local unitTwoExact = {
        group = false, enabled = true, unit = "target",
        sensors = {
            purgeBorder = {
                enabled = true, unit = "target", max = 1, layer = 5,
                identityCandidateMode = "assist",
                _msufA3StructuralSignature = "ps", _msufA3LayoutSignature = "pl",
            },
        },
        lanes = {
            custom1 = {
                enabled = true, kind = "custom1", rootKey = "CustomAuras1", unit = "target", max = 1, alpha = 1,
                identityCandidateMode = "assist", sourceSpellIDs = { [17] = true },
                candidateFilters = { includeSpellIDs = { [17] = true } },
                _msufA3StructuralSignature = "uc1",
            },
            custom2 = {
                enabled = true, kind = "custom2", rootKey = "CustomAuras2", unit = "target", max = 1, alpha = 1,
                identityCandidateMode = "assist", sourceSpellIDs = { [139] = true },
                candidateFilters = { includeSpellIDs = { [139] = true } },
                _msufA3StructuralSignature = "uc2",
            },
            custom3 = {
                enabled = true, kind = "custom3", rootKey = "CustomAuras3", unit = "target", max = 1, alpha = 1,
                identityCandidateMode = "assist", sourceSpellIDs = { [194384] = true },
                candidateFilters = { includeSpellIDs = { [194384] = true } },
                pandemicFrameEffect = { type = "healthtint" },
                _msufA3StructuralSignature = "uc3",
            },
        },
    }
    local planExact = assert(oc.GetNativeOwnerPlan(unitTwoExact))
    local assistOwner = assert(planExact.owners.UnitAuraAssist,
        "custom exact-ID lanes with sourceSpellIDs must merge into UnitAuraAssist even alongside a pure sensor")
    assert(#assistOwner.slotLanes == 2 and assistOwner.identityCandidateMode == "assist")
    assert(not planExact.ownedLaneKeys.CustomAuras3, "pandemicFrameEffect lane must stay separate")
    assert(planExact.owners.DispelSensor and planExact.owners.DispelSensor.slotLanes == nil,
        "pure DispelSensor must not absorb exact-ID custom lanes")

    -- Item 5E: PetHoTs on 'pet' must stay on frame.Auras.PetHoTs so UNIT_PET refresh still works!
    local petCfg = {
        group = false, enabled = true, unit = "pet", sensors = {},
        lanes = {
            petHoTs = {
                enabled = true, kind = "petHoTs", rootKey = "PetHoTs", unit = "pet", max = 6, alpha = 1,
                identityCandidateMode = "assist", sourceSpellIDs = { [136] = true },
                candidateFilters = { includeSpellIDs = { [136] = true } },
                _msufA3StructuralSignature = "ph",
            },
            custom1 = {
                enabled = true, kind = "custom1", rootKey = "CustomAuras1", unit = "pet", max = 1, alpha = 1,
                identityCandidateMode = "assist", sourceSpellIDs = { [17] = true },
                candidateFilters = { includeSpellIDs = { [17] = true } },
                _msufA3StructuralSignature = "pc1",
            },
        },
    }
    local planPet = assert(oc.GetNativeOwnerPlan(petCfg))
    assert(planPet.owners.UnitAuraAssist == nil and not planPet.ownedLaneKeys.PetHoTs,
        "petHoTs must stay on its own PetHoTs root key for UNIT_PET refresh")

    -- Verify Edit Mode mouse suppression covers all three consolidated unit owner keys.
    local dragSrc = Read(root .. "/MidnightSimpleUnitFrames/Auras3/MSUF_Auras3_EditMode_Drag.lua")
    for _, key in ipairs({ "UnitAuraNeutral", "UnitAuraAssist", "UnitAuraHostile" }) do
        assert(dragSrc:find('"' .. key .. '"', 1, true), "EditMode RUNTIME_MOUSE_ROOTS must include " .. key)
    end
end

-- ============================================================================
-- 3. Facade: OOC frame-budgeted bulk group AuraContainer pacing + combat flush
-- ============================================================================
do
    local tick, clockMs = 0, 0
    local registrations, topologyDepth = 0, 0
    local failedFrame, failures = nil, 0
    GetTime = function() return tick end
    local nextFrameQueue = {}
    local combatEventFrame
    local appliedOrder = {}
    local topologyBatches = 0
    local loggedIn = true
    local inCombat = false
    local combatBlocked = false
    local deferredCalls = 0

    IsLoggedIn = function() return loggedIn end
    debugprofilestop = function() return clockMs end

    local raidFrames = {}
    for i = 1, 10 do
        raidFrames[i] = {
            MSUFUnitKey = "raid" .. i,
            _msufIsGroupFrame = true,
            _msufGFKind = "raid",
            IsShown = function() return true end,
        }
    end

    local function NextTick(beforeCallbacks)
        tick = tick + 1
        local q = nextFrameQueue
        nextFrameQueue = {}
        if beforeCallbacks then beforeCallbacks() end
        for i = 1, #q do q[i]() end
    end

    local ns = {
        RunEach = function(list, fn, ...)
            for key, value in pairs(list) do
                local ok, err = pcall(fn, key, value, ...)
                if not ok then
                    assert(tostring(err):find("queued test error", 1, true), err)
                    failures = failures + 1
                end
            end
        end,
        Auras3RuntimeFactories = {},
        Optional = function() return nil end,
        Util = { InCombat = function() return inCombat end },
        GF = {
            DIRTY_AURAS = 0x40,
            RefreshPreviewLayout = function() end,
            ForEachFrame = function(fn, includeHidden)
                for i = 1, #raidFrames do
                    fn(raidFrames[i], raidFrames[i].MSUFUnitKey, raidFrames[i]._msufGFKind)
                end
                return true
            end,
        },
    }
    local A3 = {
        Runtime = {
            EffectPreview = {
                HideDispelOverlayPreview = function() end,
                HideGroupAuraFrameEffectPreview = function() end,
            },
            Facade = {},
            IdentityTopology = {},
            NativeApply = {},
        },
        InvalidateNativeVisualInputs = function() end,
        GetNativeVisualSignature = function() return "v1" end,
        GetNativeVisualRefreshToken = function() return "v1" end,
        BumpRuntimeConfig = function() end,
        ForEachRuntimeUnit = function() return false end,
        SetUnitFrameOwner = function() end,
        InvalidateGroupRuntimeConfig = function(scope) return scope == "group" or scope == "raid" end,
        _AuraPreviewGroupKind = function(scope)
            if scope == "group" or scope == "raid" then return nil, true end
            return nil, false
        end,
        _QueueDeferredAuraRuntime = function() deferredCalls = deferredCalls + 1; return true end,
    }
    A3.Runtime.IdentityTopology = {
        BeginDirectIdentityEventTopologyBatch = function()
            topologyBatches = topologyBatches + 1
            topologyDepth = topologyDepth + 1
            return topologyDepth
        end,
        EndDirectIdentityEventTopologyBatch = function(previous)
            topologyDepth = previous or (topologyDepth - 1)
        end,
    }
    A3.Runtime.NativeApply = {
        ApplyConfig = function(frame, cfg)
            clockMs = clockMs + 3 -- 3ms per frame -> 6ms budget fits 2 frames per tick!
            if frame == failedFrame then
                A3.Runtime.IdentityTopology.BeginDirectIdentityEventTopologyBatch()
                error("queued test error")
            end
            appliedOrder[#appliedOrder + 1] = frame.MSUFUnitKey
            frame._built = (frame._built or 0) + 1
            return true
        end,
        HideState = function() end,
        CreateClassPowerAuraSensor = function() end,
        RootCanReuseContainersForConfig = function() return false end,
        RefreshAppliedNativeAuras = function() return false end,
    }
    LoadRuntime("Facade", ns)

    local deps = {
        Platform = {
            ApplyAuraTooltipStyle = function() end,
            AuraRuntimeCombatBlocked = function() return combatBlocked end,
            AurasAreSecret = function() return false end,
            CreateFrame = function()
                local f = { events = {} }
                function f:RegisterEvent(e)
                    if e == "PLAYER_REGEN_DISABLED" then registrations = registrations + 1 end
                    self.events[e] = true
                end
                function f:UnregisterEvent(e) self.events[e] = nil end
                function f:SetScript(ev, fn) if ev == "OnEvent" then self.onEvent = fn end end
                combatEventFrame = f
                return f
            end,
            EMPTY_EVENTS = {},
            InCombat = function() return inCombat end,
            RunNextFrame = function(fn) nextFrameQueue[#nextFrameQueue + 1] = fn end,
        },
        NativeApply = A3.Runtime.NativeApply,
        IdentityTopology = { DrainDirectIdentityEventTopologyBatch = function() end },
        NativeContract = {
            EnsureRoot = function() end,
            FrameAppliedConfigIsCurrent = function() return false end,
            FrameDispelSignature = function() return "-" end,
            ReasonRequiresAuraApply = function() return true end,
            RootAppliedConfigIsCurrent = function() return false end,
        },
        GroupConfig = {
            FrameAuraConfig = function(frame, unit)
                return { enabled = true, group = true, unit = unit or frame.MSUFUnitKey }
            end,
            ResolveGroupFrameConfig = function(frame, unit)
                return { enabled = true, group = true, unit = unit or frame.MSUFUnitKey }
            end,
        },
        Schema = { IDENTITY_AURA_REFRESH_REASONS = {}, MANAGED_UNITS = {} },
        ConfigValues = {
            IsGroupFrame = function(f) return f and f._msufIsGroupFrame == true end,
            NormalizeRuntimeUnit = function(u) return u end,
        },
        UnitConfig = { InvalidateUnitRuntimeConfig = function() end },
        CustomConfig = { ResolveLaneParentFrame = function(p) return p end },
    }
    ns.Auras3RuntimeFactories.Facade(
        "MidnightSimpleUnitFrames", ns, A3, { RegisterElement = function() end }, function() end, deps)

    -- Bulk DoRefreshAll across 10 raid frames (3ms each, 6ms budget -> 2 synchronous, 8 paced!).
    A3.Runtime.Facade.DoRefreshAll()
    assert(#appliedOrder == 2,
        "bulk OOC DoRefreshAll must pace within 6ms budget (expected 2 frames in tick 0, got " .. #appliedOrder .. ")")
    assert(#nextFrameQueue >= 1, "remaining 8 raid frames must schedule a RunNextFrame drain")

    assert(registrations == 1, "one listener registration per queue, got " .. registrations)

    -- The scheduler's OnUpdate can follow an event in the same game frame.
    local eventTick = nextFrameQueue
    nextFrameQueue = {}
    for i = 1, #eventTick do eventTick[i]() end
    assert(#appliedOrder == 2, "same-frame OnUpdate received a second cold-build budget")

    -- Tick 1 drains 2 more frames (total 4).
    NextTick()
    assert(#appliedOrder == 4, "tick 1 must build 2 more raid frames (total 4, got " .. #appliedOrder .. ")")

    -- Direct RenderFrame on queued raid9 builds raid9 immediately and removes it from queue (no duplicate build!).
    A3.RenderFrame(raidFrames[9])
    assert(raidFrames[9]._built == 1 and #appliedOrder == 5, "direct RenderFrame must supersede queued build")

    -- DisableFrame cancels queued raid10 so it is not built on combat flush.
    A3.DisableFrame(raidFrames[10])

    -- Entering combat (PLAYER_REGEN_DISABLED) immediately flushes remaining queued frames!
    assert(combatEventFrame and combatEventFrame.events.PLAYER_REGEN_DISABLED,
        "queued bulk group build must listen for PLAYER_REGEN_DISABLED")
    combatEventFrame.onEvent(combatEventFrame, "PLAYER_REGEN_DISABLED")
    assert(#appliedOrder == 9, "PLAYER_REGEN_DISABLED must flush remaining 4 queued frames (total 9), got " .. #appliedOrder)
    assert(raidFrames[10]._built == nil, "disabled frame must not be built on flush")
    for i = 1, 9 do
        assert(raidFrames[i]._built == 1, "every active raid frame must be built once (raid" .. i .. ")")
    end

    assert(not combatEventFrame.events.PLAYER_REGEN_DISABLED, "finished queue left the listener armed")
    NextTick()
    assert(#appliedOrder == 9, "a pending continuation repainted after the combat flush")

    -- P0 #1A: AuraRuntimeCombatBlocked() during combat flush defers instead of calling ApplyConfig!
    appliedOrder = {}; nextFrameQueue = {}; deferredCalls = 0
    A3.Runtime.Facade.DoRefreshAll()
    assert(#appliedOrder == 2)
    assert(registrations == 2, "the second queue must rearm combat flushing once")
    combatBlocked = true
    combatEventFrame.onEvent(combatEventFrame, "PLAYER_REGEN_DISABLED")
    assert(#appliedOrder == 2 and deferredCalls == 1,
        "AuraRuntimeCombatBlocked flush must route to _QueueDeferredAuraRuntime instead of ApplyConfig")
    combatBlocked = false
    NextTick()

    -- P0 #1B: Live native color interaction during combat flush drops queued frames instead of painting!
    appliedOrder = {}; nextFrameQueue = {}
    A3.Runtime.Facade.DoRefreshAll()
    assert(#appliedOrder == 2)
    A3._nativeColorInteraction = true
    combatEventFrame.onEvent(combatEventFrame, "PLAYER_REGEN_DISABLED")
    assert(#appliedOrder == 2 and combatEventFrame.events.PLAYER_REGEN_DISABLED == nil,
        "_nativeColorInteraction flush must drop queued frames and unregister combat flush")
    A3._nativeColorInteraction = nil
    NextTick()

    -- P0 #1C + P2: Scoped QueueProfileRefresh("player") clears pending paced queue so
    -- mid-import frames never paint, AND promotes "group" into importScopes so flushing
    -- the import still rebuilds the previously queued raid frames!
    appliedOrder = {}; nextFrameQueue = {}
    A3.Runtime.Facade.DoRefreshAll()
    assert(#appliedOrder == 2)
    A3.QueueProfileRefresh("player")
    assert(combatEventFrame.events.PLAYER_REGEN_DISABLED == nil,
        "QueueProfileRefresh must clear queued bulk group builds and unregister combat flush")
    -- Flushing FlushImportedAuras must refresh "group" as well as "player" even without
    -- an unscoped QueueProfileRefresh() call!
    NextTick()
    assert(#appliedOrder > 2,
        "scoped QueueProfileRefresh('player') after queued group work must flush group frames on import completion")
    for i = 1, 5 do NextTick() end
    assert(#appliedOrder == 12, "profile import must refresh all ten frames after the two initial builds")

    -- Both raid scopes are part of one request and share the same 6 ms slice.
    appliedOrder = {}
    for i = 6, 10 do raidFrames[i]._msufGFKind = "mythicraid" end
    A3.RequestUnit("raid")
    assert(#appliedOrder == 2, "raid and mythicraid spent two budgets in one tick")
    for i = 1, 4 do
        NextTick()
        assert(#appliedOrder == 2 * (i + 1), "raid and mythicraid did not drain together")
    end
    NextTick()

    -- The first scope can use its whole budget without leaving any pending work.
    appliedOrder = {}
    ns.GF.RefreshVisuals = function(kind)
        local first = kind == "raid" and 1 or 6
        A3.RenderFrame(raidFrames[first])
        A3.RenderFrame(raidFrames[first + 1])
        return true
    end
    A3.RequestUnit("raid")
    assert(#appliedOrder == 2, "the second scope reset a fully used budget")
    NextTick()
    assert(#appliedOrder == 4, "the second scope did not resume")
    A3.RequestUnit("mythicraid")
    assert(#appliedOrder == 4, "a fresh request reset the drain budget in the same tick")
    NextTick()
    assert(#appliedOrder == 6)
    ns.GF.RefreshVisuals = nil
    NextTick()

    -- A coalesced full refresh and an existing continuation share a tick too.
    -- The mock marks every config stale, even on a repeated refresh.
    appliedOrder = {}
    A3.RefreshAll()
    A3.RefreshAll()
    assert(#appliedOrder == 2)
    NextTick()
    assert(#appliedOrder == 4, "coalesced refresh and queue spent two budgets in one tick")
    for i = 1, 5 do NextTick() end
    assert(#appliedOrder == 12 and not combatEventFrame.events.PLAYER_REGEN_DISABLED,
        "coalescing lost or duplicated work")

    -- Even an uninterrupted burst of structural edits must reach the end of the raid.
    appliedOrder = {}
    local function RefreshGroup() A3.RequestUnit("group") end
    local registeredBefore = registrations
    RefreshGroup()
    for i = 2, 5 do NextTick(RefreshGroup) end
    assert(#appliedOrder == 10 and registrations == registeredBefore + 1, "burst spent extra work")
    for i = 1, 10 do
        assert(appliedOrder[i] == "raid" .. i, "refresh burst starved raid" .. i)
    end
    for i = 1, 5 do NextTick() end
    assert(not combatEventFrame.events.PLAYER_REGEN_DISABLED, "burst did not drain")

    -- A unit can rebind inside the real RefreshVisuals dispatch while the budget is spent.
    appliedOrder = {}
    ns.GF.RefreshVisuals = function(kind, mask)
        assert(mask == ns.GF.DIRTY_AURAS)
        for i = 1, 4 do A3.RenderFrame(raidFrames[i]) end
        A3.RenderUnitChangedFrame(raidFrames[4], "raid8", "raid4")
        return true
    end
    A3.RequestUnit("group")
    ns.GF.RefreshVisuals = nil
    assert(#appliedOrder == 3 and appliedOrder[3] == "raid4", "unit rebind was deferred inside a bulk refresh")
    NextTick()
    assert(#appliedOrder == 4 and appliedOrder[4] == "raid3", "queued work replayed a direct rebind")
    NextTick()

    -- One bad queued owner must not leave the identity batch open or strand the other frames.
    appliedOrder = {}
    A3.RequestUnit("group")
    failedFrame = raidFrames[3]
    NextTick()
    assert(failures == 1 and topologyDepth == 0, "queued failure leaked a topology batch")
    failedFrame = nil
    for i = 1, 5 do NextTick() end
    assert(#appliedOrder == 9 and appliedOrder[9] == "raid10" and not combatEventFrame.events.PLAYER_REGEN_DISABLED,
        "queued failure stranded the remaining builds")

    -- Also verify importPending blocks direct mid-import DoRefreshAll builds.
    appliedOrder = {}; nextFrameQueue = {}
    A3.QueueProfileRefresh("player")
    A3.Runtime.Facade.DoRefreshAll()
    assert(#appliedOrder == 0, "importPending must block mid-import frame builds")
end

print("PASS auras3_non_perfy_optimizations_smoke: all 5 non-Perfy optimizations verified")
