local root = arg[1] or "."
local loadfile = assert(loadfile(root .. "/tools/tests/castbar_namespace_fixture.lua"))().Loader(loadfile)
-- arena_unit_scope_smoke.lua
-- Contract smoke for the dedicated arena1-3 unit-frame scope.
-- Pins the registration surface a new indexed unit family must keep in step:
--   1. Engine roster: UF.unitOrder / UF.configKeyUnits / ConfigKeyForUnit.
--   2. State seeding: fill("arena") keys incl. the reused boss stacked-layout
--      keys (spacing/bossLayoutMode), the trinket toggle, and root-table entry.
--   3. Profile IO: arena in the unit-key ledgers and the arenacast castbar
--      key marker.
--   4. Castbars: the arenaCastbar* key family and the arena castbar module's
--      lifecycle exports.
-- Run from the repo root with no arguments: lua tools/arena_unit_scope_smoke.lua

local function Check(ok, message)
    if not ok then
        error(message, 2)
    end
end

local function Read(path)
    local handle = assert(io.open(path, "rb"), "missing file: " .. path)
    local source = handle:read("*a")
    handle:close()
    -- Editor saves CRLF; normalize so "\n"-anchored patterns match locally.
    return (source:gsub("\r\n", "\n"))
end

local Slice = assert(loadfile(".github/scripts/msuf_source_slice.lua"),
    "arena_unit_scope_smoke must run with the repository root as the working directory")()

local function Exists(path)
    local handle = io.open(path, "rb")
    if not handle then return false end
    handle:close()
    return true
end

-- 1) Engine roster ----------------------------------------------------------
local core = Read("MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Metadata.lua") .. Read("MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Core.lua")
Check(core:find('"arena1", "arena2", "arena3",', 1, true),
    "UF.unitOrder does not spawn arena1..arena3")
Check(core:find('arena = { "arena1", "arena2", "arena3" },', 1, true),
    "UF.configKeyUnits lacks the arena config-key fan-out")
Check(core:find('if ARENA_UNITS[unit] then return "arena" end', 1, true),
    "ConfigKeyForUnit does not collapse arenaN to the arena scope")
Check(core:find('return "ARENA_OPPONENT_UPDATE"', 1, true),
    "arena frames lost their OnShow identity follow-up event")
Check(core:find('AddEventHandler(frame, "ARENA_OPPONENT_UPDATE", ArenaOpponentIdentityUpdate, false)', 1, true),
    "arena identity lifecycle no longer listens to ARENA_OPPONENT_UPDATE")
Check(core:find("QueueDependentIdentity(frame, event)", 1, true),
    "arena opponent updates lost their burst coalescer")

-- Every client compiles through the Retail-named config compiler, whose Arena
-- scope is a Classic override hunk. Keep it in step with the shared core.
local classicConfig = Read("MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_Config.lua")
for _, marker in ipairs({
    "arena = { width = 180, height = 30",
    'arena = "showArenaPowerBar"',
    'arena = "enableArenaCastbar"',
    'unit:match("^arena(%d+)$")',
    'ExportPublic("MSUF_GetArenaLayoutDelta"',
}) do
    Check(classicConfig:find(marker, 1, true),
        "the unit config compiler lost its Classic Arena contract: " .. marker)
end

-- 2) State seeding -----------------------------------------------------------
local defaults = Read("MidnightSimpleUnitFrames/State/MSUF_Defaults.lua")
    .. Read("MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_Units.lua")
    .. Read("MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_Bars.lua")
    .. Read("MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_Shell.lua")
Check(defaults:find('fill("arena", {', 1, true),
    "State defaults no longer seed the arena scope")
Check(defaults:find('"arena",\n}', 1, true) or defaults:find('"arena",', 1, true),
    "MSUF_DEFAULTS_ROOT_TABLE_KEYS lost the arena root table")
local arenaFill = defaults:match('fill%("arena", %{(.-)%}%)')
Check(type(arenaFill) == "string", "arena fill block is unreadable")
for _, key in ipairs({ "spacing", "bossLayoutMode", "showInterrupt", "portraitMode" }) do
    Check(arenaFill:find(key, 1, true), "arena fill block lost key: " .. key)
end
Check(defaults:find("profileDB.arena.showTrinket", 1, true),
    "arena trinket toggle default is gone")
Check(defaults:find('_InitCastbarBackend("arena", "arenaCastbarBackend", "enableArenaCastbar")', 1, true),
    "arena castbar backend is no longer initialized")
Check(defaults:find('"arena1", "arena2", "arena3",', 1, true),
    "arena1..3 left the unit-aura runtime unit list")

-- 3) Profile IO ---------------------------------------------------------------
-- The unit-key and text-scope ledgers live in the normalizer split out of Profiles.
local profiles = Read("MidnightSimpleUnitFrames/State/MSUF_Profiles.lua")
    .. Read("MidnightSimpleUnitFrames/State/MSUF_ProfileNormalize.lua")
Check(profiles:find('"focus", "pet", "pettarget", "boss", "arena" }', 1, true),
    "MSUF_PROFILEIO_UNIT_KEYS lost the arena scope")
-- General key ownership lives in the owner registry (State/MSUF_ProfileFields.lua).
Check(Read("MidnightSimpleUnitFrames/State/MSUF_ProfileFields.lua"):find('lower:find("arenacast", 1, true)', 1, true),
    "the general key owner registry no longer recognizes arenaCast keys as castbar keys")
Check(profiles:find('"arena", "arena1", "arena2", "arena3",', 1, true),
    "profile text-scope ledger lost the arena scopes")
Check(profiles:find("alphaExcludePredictionBars = true", 1, true)
        and profiles:find("alphaExcludePredictionBars = false", 1, true),
    "Arena profile alpha ownership lost the prediction-bar exclusion setting")

-- 4) Castbars ------------------------------------------------------------------
local anchors = Read("MidnightSimpleUnitFrames/Castbars/MSUF_CastbarAnchors.lua")
local schema = Read("MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Schema.lua")
local schemaNS = {}
assert(loadfile("MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Schema.lua"))("MidnightSimpleUnitFrames", schemaNS)
for field, expected in pairs({
    w = "arenaCastbarWidth", h = "arenaCastbarHeight", x = "arenaCastbarOffsetX", y = "arenaCastbarOffsetY",
    match = "arenaCastbarMatchWidth", detached = "arenaCastbarDetached", enable = "enableArenaCastbar",
    test = "MSUF_SetArenaCastbarTestMode",
}) do
    Check(schemaNS.Castbars.UNIT_CASTBAR.arena[field] == expected, "Arena castbar schema drift: " .. field)
end
Check(anchors:find("local UNIT_CASTBAR = MSUF.Castbars.UNIT_CASTBAR", 1, true)
        and schema:find('arena = {\n        w = "arenaCastbarWidth"', 1, true),
    "UNIT_CASTBAR lost the arenaCastbar* key family")
Check(anchors:find('"player", "target", "focus", "boss", "arena"', 1, true),
    "CASTBAR_UNITS no longer syncs the arena castbars")
local arenaCastbars = Read("MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars.lua")
for _, marker in ipairs({
    'Publish("MSUF_ApplyArenaCastbarPositionSetting", Pools.ApplyArenaCastbarPositionSetting)',
    'Pools.ArenaCastbars_SyncLifecycle = pool.SyncLifecycle',
    '"ARENA_OPPONENT_UPDATE"',
    '"ARENA_PREP_OPPONENT_SPECIALIZATIONS"',
    '"PVP_MATCH_STATE_CHANGED"',
}) do
    Check(arenaCastbars:find(marker, 1, true),
        "MSUF_ArenaCastbars lost its lifecycle contract: " .. marker)
end
local castbarPools = Read("MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPools.lua")
for _, marker in ipairs({
    "pool.ApplyPositionSetting = ApplyPositionSetting",
    "pool.SyncLifecycle = SyncLifecycle",
}) do
    Check(castbarPools:find(marker, 1, true),
        "the castbar pool module lost its lifecycle exports: " .. marker)
end

local CASTBAR_PREVIEWS = "MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPreviews.lua"
local castbarPagePreview = Read(CASTBAR_PREVIEWS)
local compile = loadstring or load

--- The real boss and arena preview objects: the pool modules and their
--- preview descriptors in TOC order, against a minimal load-time client.
local function PoolPreviewNamespace()
    _G.MSUF_EventBus_Register = function() return true end
    _G.MSUF_EventBus_Unregister = function() return true end
    local namespace = {
        ExportPublic = function(name, value)
            _G[name] = value
            return value
        end,
    }
    for _, path in ipairs({
        "MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPools.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPoolPreviews.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_BossCastbars.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_BossCastbars_Preview.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars_Preview.lua",
    }) do
        assert(loadfile(path))("MidnightSimpleUnitFrames", namespace)
    end
    return namespace
end

-- Reason: the preview detail resolver and its pool-preview lookup are
-- functions, each cut at its own `end`.
local detailsChunk, detailsError = compile([[
local MSUF = ...
local Castbars = MSUF.Castbars
local PREVIEW_UNITS = {}
local NO_POOL_PREVIEWS = {}
]] .. Slice.Declarations(castbarPagePreview, {
    "local function PoolPreviews",
    "local function ResolvePreviewTestDetails",
}, CASTBAR_PREVIEWS) .. [[
return ResolvePreviewTestDetails
]], "@arena_castbar_preview_details")
Check(detailsChunk ~= nil, detailsError)
local resolvePreviewTestDetails = detailsChunk(PoolPreviewNamespace())
local showTime, showTargetName, targetLabel = resolvePreviewTestDetails(
    { unit = "arena", _msufIsArenaCastbar = true },
    { showArenaCastTime = false, showArenaCastTargetName = false })
Check(showTime == false and showTargetName == false and targetLabel == "Arena Ally",
    "Arena test preview ignored disabled time/target-name settings")
showTime, showTargetName = resolvePreviewTestDetails(
    { unit = "arena", _msufIsArenaCastbar = true },
    { showArenaCastTime = true, showArenaCastTargetName = true })
Check(showTime == true and showTargetName == true,
    "Arena test preview ignored enabled time/target-name settings")
showTime, showTargetName = resolvePreviewTestDetails(
    { unit = "boss", _msufIsBossCastbar = true },
    { showBossCastTime = false, showBossCastTargetName = true })
Check(showTime == false and showTargetName == true,
    "Boss test preview lost symmetric time/target-name behavior")

local previewEdit = Read("MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPreviewEdit.lua")
for _, marker in ipairs({
    'local UNIT_CONFIG = MSUF.Castbars.UNIT_CASTBAR',
    'or (unit == "arena" and "arenaCastbarTestMode")',
}) do
    Check(previewEdit:find(marker, 1, true),
        "Arena preview edit ownership is incomplete: " .. marker)
end

local castPopup = Read("MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_CastPopup.lua")
for _, marker in ipairs({
    'arena = "MSUF_SetArenaCastbarTestMode"',
    'local fields = MSUF.Castbars.UNIT_CASTBAR[unit]',
    'if fields then return fields.x, fields.y end',
    'return fields and fields.w',
    'return fields and fields.h',
    'return fields and fields.match',
    'return fields and fields.detached',
    -- The popup re-applies through MSUF_ApplyCastbarUnitAndSync, which owns
    -- the per-unit reanchor (MSUF_ReanchorArenaCastBar for arena).
    'MSUF.Require("MSUF_ApplyCastbarUnitAndSync", CALLER)(unit)',
}) do
    Check(castPopup:find(marker, 1, true),
        "Arena Edit Mode cast popup ownership is incomplete: " .. marker)
end

-- Core and Undo both normalize castbar units.
local editModeCore = Read("MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Core.lua")
    .. Read("MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_Undo.lua")
for _, marker in ipairs({
    'if key == "player" or key == "target" or key == "focus" or key == "boss" or key == "arena" then return key end',
    'if key:match("^arena%d+$") then return "arena" end',
    'if unit:match("^arena%d+$") then return "arena" end',
    'if unit == "player" or unit == "target" or unit == "focus" or unit == "boss" or unit == "arena" then return unit end',
}) do
    Check(editModeCore:find(marker, 1, true),
        "Arena Edit Mode castbar normalization is incomplete: " .. marker)
end

local externalProvider = Read("MidnightSimpleUnitFrames/Shell/EditMode/MSUF_EditMode_ExternalProvider.lua")
Check(externalProvider:find('local CASTBAR_FIELDS = MSUF.Castbars.UNIT_CASTBAR', 1, true),
    "external Edit Mode providers do not expose Arena castbar geometry")
Check(externalProvider:find('return general[fields.enable] ~= false', 1, true),
    "external Edit Mode providers do not honor Arena castbar enablement")

-- Boss and arena share one page-preview path over their pool preview objects
-- (tools/tests/castbar_pool_preview_smoke.lua drives it for both kinds).
for _, marker in ipairs({
    'and unit ~= "arena" then unit = nil end',
    'local preview = PoolPreview(unit)',
    'ClearPreviewTest(frame, unit)',
    'preview:ApplyLayout(frame, index)',
    'preview:Position(frame, index)',
    'preview:Update()',
    'general.arenaCastbarTestMode = false',
    'previews[index]:HideAll()',
    'previews[index]:ForEach(HideCastbarPreviewFrame)',
    'local SetArenaCastbarTestMode = PoolKindEntry("arena", SetPoolPreviewTestMode)',
}) do
    Check(castbarPagePreview:find(marker, 1, true),
        "Arena global castbar-page preview lifecycle is incomplete: " .. marker)
end

local menuPagePreview = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_PagePreviews.lua")
for _, marker in ipairs({
    'and unit ~= "arena" then unit = "player" end',
    'local arenaActive = (active or castbarUnit == "arena") and true or false',
    'and lastCastbarPagePreviewUnit == castbarUnit then',
}) do
    Check(menuPagePreview:find(marker, 1, true),
        "Menu2 does not coordinate the Arena castbar-page preview: " .. marker)
end

-- Mainline, TBC, and Mists load the same Unit page. It must expose the Arena
-- page/castbar/aura/preview surface on every client that has arena units.
local unitMenu = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/Model/MSUF_Menu2_Model_Unit.lua")
    .. Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/Model/MSUF_Menu2_Model_UnitCopy.lua")
    .. Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/Tools/MSUF_Menu2_Tools_Unit.lua")
for _, marker in ipairs({
    'uf_arena = { unit = "arena"',
    "arena = {",
    'KSW("player pet target focus boss arena")',
    'WL("arena1 arena2 arena3")',
    'if key:match("^arena") then return "arena" end',
    "local function SetArenaPagePreviewActive(active)",
    "SetArenaPagePreviewActive = SetArenaPagePreviewActive",
}) do
    Check(unitMenu:find(marker, 1, true),
        "Menu2 Arena page contract is incomplete: " .. marker)
end

local unitSections = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/Pages/MSUF_Menu2_UnitSections.lua")
for _, marker in ipairs({
    "UNIT_PAGE_FOR_UNIT[pageInfo.unit] = pageKey",
    "local pageKey = UNIT_PAGE_FOR_UNIT[tabUnit]",
    "M.SelectPage(pageKey)",
    "for key, info in pairs(UNIT_PAGES) do",
    "M.RegisterPage(key, {",
}) do
    Check(unitSections:find(marker, 1, true),
        "Arena tab click can no longer reach its registered Menu2 page: " .. marker)
end

local searchRouting = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_Routing.lua")
Check(searchRouting:find('uf_arena = "arena",', 1, true),
    "Menu2 search routing cannot prepare deep Arena setting routes")

-- Colors > Castbar text colors: the target-name color applies to every castbar
-- unit except the player's own, so it stays enabled for Arena castbars. (This
-- pin lived in the retired Assistant scope smoke until 2026-10-01.)
local advancedColors = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/Pages/MSUF_Menu2_AdvancedColors.lua")
Check(advancedColors:find('SetControlEnabled(detailTargetColor, DetailUnit() ~= "player")', 1, true),
    "Advanced Colors disables the castbar target-name color for Arena castbars again")

local AURAS_RUNTIME = "MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_CustomConfig.lua"
local aurasRuntime = Read(AURAS_RUNTIME)
    .. Read("MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_UnitConfig.lua")
-- Reason: the three custom-scope normalizers the chunk returns.
local auraScopeChunk, auraScopeError = compile(
    Slice.Declarations(aurasRuntime, {
        "local function UnitCustomDisplayScope",
        "local function UnitCustomContainerScope",
        "local function UnitSupportsTargetDots",
    }, AURAS_RUNTIME) .. [[
return UnitCustomDisplayScope, UnitCustomContainerScope, UnitSupportsTargetDots
]], "@arena_auras3_target_dots")
Check(auraScopeChunk ~= nil, auraScopeError)
local _, customContainerScope, supportsTargetDots = auraScopeChunk()
for index = 1, 3 do
    local unit = "arena" .. index
    Check(customContainerScope(unit) == "arena" and supportsTargetDots(unit) == true,
        unit .. " does not inherit the Arena Target-DoT container")
end
Check(supportsTargetDots("player") == false,
    "Arena Target-DoT support leaked into Player Defensives")
Check(aurasRuntime:find("local scope = UnitCustomContainerScope(unit)", 1, true),
    "Arena runtime does not read its canonical custom-container scope")
Check(aurasRuntime:find("if not UnitSupportsTargetDots(unit) then return nil end", 1, true),
    "Arena Target-DoT portrait does not use the shared unit gate")
Check(aurasRuntime:find("elseif UnitSupportsTargetDots(unit) then", 1, true),
    "Arena normal Debuffs do not use the Target-DoT auto-blacklist gate")

-- 5) Arena match feature module -------------------------------------------------
local match = Read("MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_ArenaMatch.lua")
for _, marker in ipairs({
    "GetArenaOpponentSpec",
    "SetPrepNameClassColor",
    '"unseen"',
}) do
    Check(match:find(marker, 1, true),
        "arena match feature lost its contract: " .. marker)
end
-- Prep display must never touch protected visibility in combat.
Check(match:find("if InCombat(event) then return end", 1, true),
    "arena prep display lost its combat guard")
local loadConditions = Read("MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_LoadConditions.lua")
Check(loadConditions:find("local function ArenaPrepForcesUnit", 1, true)
        and loadConditions:find("_G.MSUF_ArenaPrepVisibilityCount", 1, true),
    "arena prep is not slot-bounded in the secure visibility owner")
-- The source pin follows the shared family lifecycle; secure visibility assertions stay above.
local previewFamilies = Read("MidnightSimpleUnitFrames/UnitFrames/Engine/MSUF_UF_PreviewFamilies.lua")
local structuralPreviewElements = previewFamilies:match("local REFRESH_ELEMENTS = (%b{})")
Check(structuralPreviewElements and not structuralPreviewElements:find('"Alpha"', 1, true),
    "arena preview structural refresh still owns alpha")
Check(previewFamilies:find("local function ReapplyAlpha", 1, true)
        and previewFamilies:find("if active then reapplyAlpha(refreshReason) end", 1, true)
        and previewFamilies:find("reapplyAlpha(refreshReason)\n    MSUF.MSUF_Auras3.RequestScope", 1, true),
    "arena preview no longer reapplies configured alpha after full and light seeds")
Check(match:find('uf.RefreshVisibilityDrivers("arena")', 1, true),
    "arena prep no longer swaps away from RegisterUnitWatch visibility")
Check(match:find("previousCount == opponentCount", 1, true),
    "arena prep does not refresh secure drivers when the opponent count changes")
local prepVisibilityPos = match:find("SyncPrepVisibility(prepCount)", 1, true)
local prepFramePos = match:find("changed = ApplyPrepFrame(frame, index)", 1, true)
Check(prepVisibilityPos and prepFramePos and prepVisibilityPos < prepFramePos,
    "arena prep data is applied before its unitless frames become securely visible")

local trinkets = Read("MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_ArenaTrinkets.lua")
for _, marker in ipairs({
    "SetCooldownFromDurationObject",
    "RequestCrowdControlSpell",
    "GetArenaCrowdControlInfo",
    "ARENA_CROWD_CONTROL_SPELL_UPDATE",
    "ARENA_COOLDOWNS_UPDATE",
    "MISTS_TRINKET_DURATION = 120",
}) do
    Check(trinkets:find(marker, 1, true),
        "arena trinket feature lost its contract: " .. marker)
end
Check(not trinkets:find('SetScript("OnUpdate"', 1, true),
    "arena trinket feature introduced an OnUpdate polling path")

local tocRoot = "MidnightSimpleUnitFrames/MidnightSimpleUnitFrames"
local mainlineTocPath = tocRoot .. "_Mainline.toc"
local multiClientLayout = Exists(mainlineTocPath)
if not multiClientLayout then mainlineTocPath = tocRoot .. ".toc" end

local mainlineToc = Read(mainlineTocPath)
for _, module in ipairs({
    "Features\\Gameplay\\MSUF_Feature_ArenaMatch.lua",
    "Features\\Gameplay\\MSUF_Feature_ArenaTrinkets.lua",
    "Castbars\\MSUF_ArenaCastbars.lua",
    "Castbars\\MSUF_ArenaCastbars_Preview.lua",
}) do
    Check(mainlineToc:find(module, 1, true),
        "dedicated arena runtime is missing from the Mainline TOC: " .. module)
end

local classicTocs = multiClientLayout and { "Mists", "TBC", "Vanilla" } or {}
for _, toc in ipairs(classicTocs) do
    local tocSource = Read(tocRoot .. "_" .. toc .. ".toc")
    local previousFeature
    for _, module in ipairs({
        "Features\\Gameplay\\MSUF_Feature_TotemPreview.lua",
        "Features\\Gameplay\\MSUF_Feature_ArenaMatch.lua",
        "Features\\Gameplay\\MSUF_Feature_ArenaTrinkets.lua",
    }) do
        local position = tocSource:find(module, 1, true)
        Check(position, "arena feature load order is missing from the " .. toc .. " TOC: " .. module)
        Check(not previousFeature or previousFeature < position,
            "arena feature load order is invalid in the " .. toc .. " TOC: " .. module)
        previousFeature = position
    end

    local previousCastbar
    for _, module in ipairs({
        "Castbars\\MSUF_CastbarPools.lua",
        "Castbars\\MSUF_CastbarPoolPreviews.lua",
        "Castbars\\MSUF_BossCastbars.lua",
        "Castbars\\MSUF_BossCastbars_Preview.lua",
        "Castbars\\MSUF_ArenaCastbars.lua",
        "Castbars\\MSUF_ArenaCastbars_Preview.lua",
        "Castbars\\MSUF_Castbars.lua",
    }) do
        local position = tocSource:find(module, 1, true)
        Check(position, "arena castbar load order is missing from the " .. toc .. " TOC: " .. module)
        Check(not previousCastbar or previousCastbar < position,
            "arena castbar load order is invalid in the " .. toc .. " TOC: " .. module)
        previousCastbar = position
    end
end

-- Classic exposes the arena lifecycle events but not
-- PVP_MATCH_STATE_CHANGED. Pin both sides of the runtime event-validity gate:
-- invalid clients must never register or unregister it, while Retail keeps it.
local function ExerciseArenaCastbarEventGate(valid)
    local registeredEvents, unregisteredEvents = {}, {}
    _G.C_EventUtils = {
        IsEventValid = function(event)
            Check(event == "PVP_MATCH_STATE_CHANGED", "arena castbars validated the wrong event")
            return valid
        end,
    }
    _G.MSUF_DB = { general = { enableArenaCastbar = true } }
    _G.EnsureDB = function() end
    _G.MSUF_ShouldUseMSUFCastbar = function() return true end
    _G.MSUF_EventBus_Register = function(event)
        registeredEvents[event] = true
        return true
    end
    _G.MSUF_EventBus_Unregister = function(event)
        unregisteredEvents[event] = true
        return true
    end

    local gateNamespace = {
        ExportPublic = function(name, value)
            _G[name] = value
            return value
        end,
    }
    -- The arena descriptor is built by the shared pool module, which loads first.
    assert(loadfile("MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPools.lua"))(
        "MidnightSimpleUnitFrames", gateNamespace)
    assert(loadfile("MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars.lua"))(
        "MidnightSimpleUnitFrames", gateNamespace)

    for _, event in ipairs({
        "PLAYER_LOGIN",
        "PLAYER_ENTERING_WORLD",
        "ARENA_OPPONENT_UPDATE",
        "ARENA_PREP_OPPONENT_SPECIALIZATIONS",
    }) do
        Check(registeredEvents[event] == true and unregisteredEvents[event] == true,
            "arena castbar lifecycle lost its valid event: " .. event)
    end
    Check((registeredEvents.PVP_MATCH_STATE_CHANGED == true) == valid,
        "arena castbars registered PVP_MATCH_STATE_CHANGED against IsEventValid")
    Check((unregisteredEvents.PVP_MATCH_STATE_CHANGED == true) == valid,
        "arena castbars unregistered PVP_MATCH_STATE_CHANGED against IsEventValid")
end

ExerciseArenaCastbarEventGate(false)
ExerciseArenaCastbarEventGate(true)

-- 6) Arena slot count ------------------------------------------------------------
-- Game/Shared/Initialize.lua publishes MSUF_MAX_ARENA_FRAMES (3 on Mainline, 5 on
-- TBC/Mists, 0 on Classic Era). Every arena module clamps it to 0..5, falling
-- back to three slots when the client initializer did not run.
local ARENA_SLOT_READ = "math.max(0, math.min(5, math.floor(tonumber(_G.MSUF_MAX_ARENA_FRAMES) or 3)))"
for _, path in ipairs({
    "MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_ArenaMatch.lua",
    "MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_ArenaTrinkets.lua",
    "MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars.lua",
}) do
    local source = Read(path)
    Check(source:find(ARENA_SLOT_READ, 1, true),
        "arena module does not clamp MSUF_MAX_ARENA_FRAMES: " .. path)
    Check(not source:find("MAX_ARENA = 3\n", 1, true) and not source:find("MAX_ARENA_FRAMES = 3\n", 1, true),
        "arena module still hardcodes three arena slots: " .. path)
end
-- The arena previews take their slot count from the arena pool descriptor.
Check(Read("MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars_Preview.lua")
        :find("Pools.DefinePreview(Pools.kinds.arena,", 1, true),
    "arena castbar previews do not follow the arena pool slot count")
Check(not match:find('LiveUnitExists("arena3")', 1, true),
    "arena match live-unit check does not loop over the arena slots")
Check(not trinkets:find("WOW_PROJECT_ID", 1, true),
    "arena trinkets reintroduced the WOW_PROJECT_ID fallback")

local function ArenaNamespace()
    return {
        ExportPublic = function(name, value)
            _G[name] = value
            return value
        end,
    }
end

local function ExerciseArenaCastbarPool(slots, expected)
    _G.MSUF_MAX_ARENA_FRAMES = slots
    _G.MSUF_ArenaCastbars = nil
    for index = 1, 6 do _G["MSUF_ArenaCastbar" .. index] = nil end
    local created = 0
    _G.C_EventUtils = { IsEventValid = function() return true end }
    _G.MSUF_DB = { general = { enableArenaCastbar = true } }
    _G.EnsureDB = function() end
    _G.MSUF_ShouldUseMSUFCastbar = function() return true end
    _G.MSUF_EventBus_Register = function() return true end
    _G.MSUF_EventBus_Unregister = function() return true end
    _G.UnitExists = function() return false end
    _G.MSUF_CreateCastBar = function(name, unit)
        local frame = { createdUnit = unit, width = 240, height = 18 }
        function frame:SetFrameStrata() end
        function frame:SetFrameLevel() end
        function frame:HookScript() end
        function frame:RegisterUnitEvent() end
        function frame:UnregisterAllEvents() end
        function frame:Hide() self.shown = false end
        function frame:IsShown() return self.shown == true end
        function frame:GetPoint() return self.point end
        function frame:ClearAllPoints() self.point = nil end
        function frame:SetPoint(point) self.point = point end
        function frame:GetWidth() return self.width end
        function frame:SetWidth(width) self.width = width end
        function frame:GetHeight() return self.height end
        function frame:SetHeight(height) self.height = height end
        created = created + 1
        _G[name] = frame
        return frame
    end
    local namespace = ArenaNamespace()
    -- MSUF_CastbarDriver.lua (not loaded here) publishes the cast events the pool registers.
    namespace.Castbars = { UnitCastEvents = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP" } }
    assert(loadfile("MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPools.lua"))(
        "MidnightSimpleUnitFrames", namespace)
    assert(loadfile("MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars.lua"))(
        "MidnightSimpleUnitFrames", namespace)
    _G.MSUF.Castbars.Pools.ApplyArenaCastbarPositionSetting(true, true)
    local pool = _G.MSUF.Castbars.Pools.ArenaCastbars
    local label = tostring(slots)
    Check(type(pool) == "table" and #pool == expected and created == expected,
        "arena castbar pool for MSUF_MAX_ARENA_FRAMES=" .. label .. " did not build " .. expected .. " bars")
    for index = 1, expected do
        local frame = pool[index]
        Check(frame == _G["MSUF_ArenaCastbar" .. index] and frame.unit == "arena" .. index
                and frame.createdUnit == "arena" .. index,
            "arena castbar pool slot " .. index .. " is not bound to its arena unit")
    end
    Check(_G["MSUF_ArenaCastbar" .. (expected + 1)] == nil,
        "arena castbar pool for MSUF_MAX_ARENA_FRAMES=" .. label .. " created an extra bar")
end

ExerciseArenaCastbarPool(5, 5)
Check(_G.MSUF_ArenaCastbar5 and _G.MSUF_ArenaCastbar5.unit == "arena5",
    "5-slot arena castbar pool did not bind arena5")
ExerciseArenaCastbarPool(nil, 3)
ExerciseArenaCastbarPool(3, 3)
ExerciseArenaCastbarPool(9, 5)
ExerciseArenaCastbarPool(0, 0)

local function ExerciseArenaPreviewHide(slots, expected)
    _G.MSUF_MAX_ARENA_FRAMES = slots
    local hidden = {}
    for index = 1, 6 do
        _G["MSUF_ArenaCastbarPreview" .. index] = { Hide = function() hidden[index] = true end }
    end
    local namespace = ArenaNamespace()
    for _, path in ipairs({
        "MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPools.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_CastbarPoolPreviews.lua",
        "MidnightSimpleUnitFrames/Castbars/MSUF_ArenaCastbars_Preview.lua",
    }) do
        assert(loadfile(path))("MidnightSimpleUnitFrames", namespace)
    end
    for index = 1, 6 do
        namespace.Castbars.Frames.Register("arenaPreview", index, _G["MSUF_ArenaCastbarPreview" .. index])
    end
    namespace.Castbars.Pools.previews.arena:HideAll()
    for index = 1, 6 do
        Check((hidden[index] == true) == (index <= expected),
            "arena castbar previews for MSUF_MAX_ARENA_FRAMES=" .. tostring(slots)
                .. " hid the wrong slot: " .. index)
        _G["MSUF_ArenaCastbarPreview" .. index] = nil
    end
end

ExerciseArenaPreviewHide(5, 5)
ExerciseArenaPreviewHide(nil, 3)
ExerciseArenaPreviewHide(9, 5)
_G.MSUF_MAX_ARENA_FRAMES = nil

print("arena_unit_scope_smoke: ok")
