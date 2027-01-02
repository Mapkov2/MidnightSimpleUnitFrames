-- Headless construction harness for the real Menu2 runtime catalog.
-- It builds every registered page with the same client facts and records any
-- page that failed to build so the search index generator can fail closed.
_G = _G or _ENV
table.unpack = table.unpack or unpack

package.path = ".github/scripts/?.lua;tools/?.lua;tools/MenuTest/?.lua;" .. package.path
require("wow_stubs")

-- The catalog world builds pages without most core collaborators; a required
-- one that no provider here defines answers nil instead of raising.
rawset(_G, "__MSUF_FIXTURE_ABSENT_ANSWERS_NIL", true)
local Auras3Loader = require("auras3_test_loader")
Auras3Loader.Install()
local runtimePorts = assert(loadfile(".github/quality/service_ports.lua"))()
runtimePorts.Install([[MSUF_EnsureCooldownWidthObservers MSUF_UpdateCastbarWidthSourceSync
MSUF_ClearResolvedStatusbarTextureCache
MSUF_ApplyModules MSUF_GF_InvalidateConfCache MSUF_GF_RebuildAll
MSUF_ApplyMsufScale MSUF_TargetSoundDriver_ApplySetting MSUF_NSRTNicknames_ApplySetting
MSUF_EllesmereEditMode_SetEnabled MSUF_Grid2EditMode_SetEnabled MSUF_DetailsEditMode_SetEnabled
MSUF_DominosEditMode_SetEnabled MSUF_DandersEditMode_SetEnabled MSUF_BlizzardEditMode_SetEnabled
MSUF_BlizzardEditMode_ApplyProfileSnapshot MSUF_ClassPower_Apply MSUF_ApplyPowerBarEmbedLayout_All
MSUF_Castbars_OnSettingsChanged MSUF_ApplyAllCastbarsAndSync MSUF_UpdateAllFonts_Immediate
MSUF_RefreshStatusIndicators MSUF_UpdateAllBarTextures MSUF_RefreshAllFrameColors
MSUF_InitProfiles]])
local function Exists(path)
    local file = io.open(path, "rb")
    if file then file:close(); return true end
    return false
end

local function Read(path)
    local file, err = io.open(path, "rb")
    assert(file, err)
    local text = file:read("*a") or ""
    file:close()
    return text
end

local function Dirname(path)
    return tostring(path or ""):gsub("[/\\]+$", ""):match("^(.*)[/\\][^/\\]+$") or "."
end

local function Join(left, right)
    left = tostring(left or ""):gsub("[/\\]+$", "")
    right = tostring(right or ""):gsub("^[/\\]+", "")
    return (left == "" or left == ".") and (left == "." and "./" .. right or right) or left .. "/" .. right
end

local function ResolveRepositoryRoot()
    for _, root in ipairs({ ".", "..", "../.." }) do
        if Exists(Join(root, "MidnightSimpleUnitFrames/MidnightSimpleUnitFrames_Mainline.toc"))
            and Exists(Join(root, "MidnightSimpleUnitFrames_Options/MidnightSimpleUnitFrames_Options_Mainline.toc"))
            and Exists(Join(root, "tools/classic-client-matrix.tsv"))
        then
            return root
        end
    end
    error("repository root not found (core, Options and the client matrix are required)")
end

local ROOT = ResolveRepositoryRoot()
local CORE = Join(ROOT, "MidnightSimpleUnitFrames")
local OPTIONS = Join(ROOT, "MidnightSimpleUnitFrames_Options")
local MSUF = assert(_G.MSUF_NS, "WoW stubs did not create MSUF_NS")
local M = assert(MSUF.MSUF2, "WoW stubs did not create MSUF2")
-- The menu observes scale changes on owned windows and UIParent.
_G.hooksecurefunc = function(owner, method, callback)
    if type(owner) == "string" then owner, method, callback = _G, owner, method end
    local original = assert(owner[method], "cannot hook missing method " .. method)
    owner[method] = function(...)
        local a, b, c, d = original(...)
        callback(...)
        return a, b, c, d
    end
end
-- Reproduce the real locale namespace before any Options module captures it.
local localePath = Join(CORE, "Locales/MSUF_Localization.lua")
assert(loadfile(localePath))("MidnightSimpleUnitFrames", MSUF)
-- The shipped core loads its dependency resolver (MSUF.Require/Optional) before
-- any defaults or engine file that resolves a provider through it.
if not MSUF.Require then
    assert(loadfile(Join(CORE, "Kernel/MSUF_Require.lua")))("MidnightSimpleUnitFrames", MSUF)
end
-- Resource declarations read the same cold default owner as the full client graph.
-- Loading its definitions creates no sensor, event registration or native frame.
-- The resource text owner only takes the core's helpers at load; the menu reads the text options it adds.
MSUF.CPFactoryShared = { Core = { builders = {}, type = type, tonumber = tonumber, math_floor = math.floor,
    GetGlobalFontSettings = function() end, OverrideRGB = function() end } }
assert(loadfile(Join(CORE, "ClassPower/MSUF_CP_Presentation.lua")))("MidnightSimpleUnitFrames", MSUF)
assert(loadfile(Join(CORE, "ClassPower/MSUF_CP_ExtraAuras.lua")))("MidnightSimpleUnitFrames", MSUF)
-- Load the shared specialization provider before pages query it.
assert(loadfile(Join(CORE, "Kernel/MSUF_Util.lua")))("MidnightSimpleUnitFrames", MSUF)
-- Miscellaneous lists the key binding commands and their names, right behind Util as in the TOC.
assert(loadfile(Join(CORE, "Kernel/MSUF_Keybinds.lua")))("MidnightSimpleUnitFrames", MSUF)
-- Load the event bus and lifecycle before castbar providers compile config (matching TOC order).
if not _G.MSUF_EventBus_Register then
    assert(loadfile(Join(CORE, "Kernel/MSUF_EventBus.lua")))("MidnightSimpleUnitFrames", MSUF)
end
assert(loadfile(Join(CORE, "Kernel/MSUF_Lifecycle.lua")))("MidnightSimpleUnitFrames", MSUF)
-- Menu pages resolve castbar providers through the same namespace as the core.
local CastbarFixture = assert(loadfile(Join(ROOT, "tools/tests/castbar_namespace_fixture.lua")))()
CastbarFixture.Attach(ROOT, MSUF, loadfile)
-- The spell-rank control reads a capability owned by the real Utils module.
assert(CastbarFixture.Loader(loadfile)(Join(CORE, "Castbars/MSUF_CastbarUtils.lua")))("MidnightSimpleUnitFrames", MSUF)
-- The synchronization selector reads actual named profile storage. Reuse the
-- pure shipped accessor rather than introducing a generator-only replacement.
local ProfileSlice = require("msuf_source_slice")
local profilesPath = Join(CORE, "State/MSUF_Profiles.lua")
assert(loadstring(ProfileSlice.Function(Read(profilesPath), "function MSUF_GetAllProfiles", profilesPath)))()
-- The Boss page shares its style and geometry owner with live unit frames.
assert(loadfile(Join(CORE, "UnitFrames/Engine/Elements/MSUF_UF_BossTargetIndicator.lua")))(
    "MidnightSimpleUnitFrames", MSUF)
-- The Arena page's PvP Trinket section and its preview read the live trinket
-- resolver, which places the icon on the shared 0-30 layer scale.
assert(loadfile(Join(CORE, "Libs/MSUFUnitFrames/MSUF_UF_Layers.lua")))("MidnightSimpleUnitFrames", MSUF)
-- The trinket module subscribes through the shipped event bus (already loaded above).
assert(loadfile(Join(CORE, "Features/Gameplay/MSUF_Feature_ArenaTrinkets.lua")))("MidnightSimpleUnitFrames", MSUF)
_G.SlashCmdList = _G.SlashCmdList or {}
_G.floor, _G.ceil = _G.floor or math.floor, _G.ceil or math.ceil
_G.min, _G.max, _G.abs = _G.min or math.min, _G.max or math.max, _G.abs or math.abs

-- MenuTest's permissive regions synthesize a no-op method for every
-- unknown member.  Product UI code correctly uses underscore-prefixed members
-- as optional cached data, where an absent member must be nil rather than a
-- function.  Tighten that one behavior for real Menu2 construction.
do
    local patched = setmetatable({}, { __mode = "k" })
    local regionMinMaxValues = setmetatable({}, { __mode = "k" })
    local absentDataMember = {
        Instructions = true, Left = true, Middle = true, Mid = true, Right = true,
        Text = true, Low = true, High = true,
        TopLeftCorner = true, TopRightCorner = true, BottomLeftCorner = true, BottomRightCorner = true,
        TopEdge = true, BottomEdge = true, LeftEdge = true, RightEdge = true, Center = true,
    }
    local type, byte = type, string.byte
    local function One() return 1 end
    local function Zero() return 0 end
    local function Hundred() return 100 end
    local getters = {
        GetFrameLevel = One, GetScale = One, GetEffectiveScale = One,
        GetAlpha = One, GetValue = One, GetVerticalScroll = One,
        GetStringHeight = One, GetStringWidth = One, GetUnboundedStringWidth = One,
        GetLeft = Zero, GetBottom = Zero, GetRight = Hundred, GetTop = Hundred,
        GetCenter = function() return 50, 50 end,
        GetText = function() return "" end,
        GetChecked = function() return false end,
        SetMinMaxValues = function(self, minValue, maxValue)
            regionMinMaxValues[self] = { minValue, maxValue }
        end,
        GetMinMaxValues = function(self)
            local values = regionMinMaxValues[self]
            if values then return values[1], values[2] end
            return 0, 100
        end,
    }
    local patchedIndexes = {}
    local function RegionIndex(oldIndex, patchRegion)
        return function(object, key)
            if type(key) == "string" then
                local first = byte(key)
                if first and (first == 95 or first >= 97 and first <= 122) then return nil end
            end
            if absentDataMember[key] then return nil end
            local method = getters[key]
            if method then return method end
            local value = oldIndex(object, key)
            if key == "CreateTexture" or key == "CreateFontString" then
                return function(self, ...) return patchRegion(value(self, ...)) end
            end
            return value
        end
    end
    local function PatchRegion(region)
        local mt = region and getmetatable(region)
        if not mt or patched[mt] or type(mt.__index) ~= "function" then return region end
        patched[mt] = true
        local oldIndex = mt.__index
        local index = patchedIndexes[oldIndex] or RegionIndex(oldIndex, PatchRegion)
        patchedIndexes[oldIndex], mt.__index = index, index
        return region
    end
    PatchRegion(_G.UIParent)
    local CreateFrameStub = _G.CreateFrame
    _G.CreateFrame = function(...) return PatchRegion(CreateFrameStub(...)) end
end

-- Seed the current shipped SavedVariables schema before loading the companion.
-- The catalog must index today's real defaults, not the smaller historical
-- manifest-only shape provided by MenuTest stubs.
do
    -- State/MSUF_StateHelpers.lua loads right before Defaults in the shipped TOC.
    local helpersPath = Join(CORE, "State/MSUF_StateHelpers.lua")
    local helpersChunk, helpersErr = loadfile(helpersPath)
    assert(helpersChunk, helpersPath .. ": " .. tostring(helpersErr))
    local helpersOK, helpersResult = pcall(helpersChunk, "MidnightSimpleUnitFrames", MSUF)
    assert(helpersOK, helpersPath .. ": " .. tostring(helpersResult))
    local defaultsPath = Join(CORE, "State/MSUF_Defaults.lua")
    local mediaFixture = assert(loadfile(Join(ROOT, "tools/tests/runtime_media_fixture.lua")))()
    mediaFixture.LoadFonts(ROOT, MSUF)
    local chunk, err = loadfile(defaultsPath)
    assert(chunk, defaultsPath .. ": " .. tostring(err))
    local ok, result = pcall(chunk, "MidnightSimpleUnitFrames", MSUF)
    assert(ok, defaultsPath .. ": " .. tostring(result))
    assert(type(_G.MSUF_EnsureDB) == "function", "current product MSUF_EnsureDB API did not load")
    local schema = assert(MSUF.DefaultsSchema)
    local seeded, seedResult = pcall(_G.MSUF_EnsureDB, true)
    assert(seeded and type(seedResult) == "table", "current product defaults failed to seed: " .. tostring(seedResult))

    -- The Colors page compares group backgrounds with the shared bar tint.
    assert(loadfile(Join(CORE, "Runtime/MSUF_BarBackgroundRuntime.lua")))("MidnightSimpleUnitFrames", MSUF)

    -- Group text binds UFText at load; retain the same real provider contract as the client.
    dofile(Join(ROOT, "tools/tests/group_text_fixture.lua"))(MSUF, ROOT, true)
    local groupDefaultsPath = Join(CORE, "GroupFrames/MSUF_GroupFrames_DB.lua")
    local groupChunk, groupErr = loadfile(groupDefaultsPath)
    assert(groupChunk, groupDefaultsPath .. ": " .. tostring(groupErr))
    local groupOK, groupResult = pcall(groupChunk, "MidnightSimpleUnitFrames", MSUF)
    assert(groupOK, groupDefaultsPath .. ": " .. tostring(groupResult))
    -- The rest of the group DB, split by cohesion; it loads before the migrations.
    for _, part in ipairs({ "Geometry", "Text", "Textures" }) do
        local partPath = Join(CORE, "GroupFrames/MSUF_GroupFrames_DB_" .. part .. ".lua")
        local partChunk, partErr = loadfile(partPath)
        assert(partChunk, partPath .. ": " .. tostring(partErr))
        local partOK, partResult = pcall(partChunk, "MidnightSimpleUnitFrames", MSUF)
        assert(partOK, partPath .. ": " .. tostring(partResult))
    end
    -- The group migrations resolve MSUF_GF_AuraFilter (Auras3 GroupFilters, which the
    -- client loads first) on use. The menu model fills this table in later; until then
    -- the repair seeds empty blacklists, as it did while the table was absent.
    _G.MSUF_GF_AuraFilter = _G.MSUF_GF_AuraFilter or {}
    local groupMigrationsPath = Join(CORE, "GroupFrames/MSUF_GroupFrames_DB_Migrations.lua")
    local groupMigrationsChunk, groupMigrationsErr = loadfile(groupMigrationsPath)
    assert(groupMigrationsChunk, groupMigrationsPath .. ": " .. tostring(groupMigrationsErr))
    local groupMigrationsOK, groupMigrationsResult = pcall(groupMigrationsChunk, "MidnightSimpleUnitFrames", MSUF)
    assert(groupMigrationsOK, groupMigrationsPath .. ": " .. tostring(groupMigrationsResult))
    assert(MSUF.GF and type(MSUF.GF.EnsureDB) == "function", "current GroupFrames EnsureDB API did not load")
    local groupSeeded, groupSeedResult = pcall(MSUF.GF.EnsureDB)
    assert(groupSeeded, "current GroupFrames defaults failed to seed: " .. tostring(groupSeedResult))
    assert(type(_G.MSUF_DB.gf_party) == "table" and type(_G.MSUF_DB.gf_raid) == "table"
        and type(_G.MSUF_DB.gf_mythicraid) == "table", "current GroupFrames defaults did not create all scopes")

    -- Unit and Group pages embed the real Auras3 workspace.  Its cold-path
    -- model is loaded before Menu2 in the shipped addon, so reproduce that
    -- dependency here instead of silently auditing pages with the Aura section
    -- absent.
    -- Its Group Aura filter code reads State's stored-token check from
    -- MSUF.ProfileNormalize, which the shipped core loads long before it.
    assert(loadfile(Join(ROOT, "tools/tests/profile_normalize_loader.lua")))().Install(ROOT, MSUF)
    -- Profiles publishes this real normalizer before Auras3's core loads.
    local translateProfile = MSUF.ProfileNormalize.TranslateProfileToCurrent
    assert(type(translateProfile) == "function", "current profile translator did not load")
    MSUF.ExportPublic("MSUF_ProfileIO_TranslateProfileToCurrent", translateProfile)
    MSUF.MSUF_ProfileIO_TranslateProfileToCurrent = translateProfile
    -- Preview consumers now share the shipped core mock painter. Load its
    -- actual namespace and shape owners before the menu, as every TOC does.
    for _, name in ipairs({"Core", "IconShape"}) do
        local path = Join(CORE, "Auras3/MSUF_Auras3_" .. name .. ".lua")
        assert(loadfile(path))("MidnightSimpleUnitFrames", MSUF)
    end
    local auraModelPath = Join(CORE, "Auras3/MSUF_Auras3_Menu_Model.lua")
    local auraChunk, auraErr = Auras3Loader.LoadFile(auraModelPath)
    assert(auraChunk, auraModelPath .. ": " .. tostring(auraErr))
    local auraOK, auraResult = pcall(auraChunk, "MidnightSimpleUnitFrames", MSUF)
    assert(auraOK, auraModelPath .. ": " .. tostring(auraResult))
    assert(MSUF.MSUF_Auras3 and type(MSUF.MSUF_Auras3.MenuModel) == "table",
        "current Auras3 MenuModel dependency did not load")

    assert(MSUF.DefaultsSchema == schema and type(schema.RestorePersistence) == "function",
        "loading the aura model replaced the profile storage schema used by the Colors page")

    -- Menu2 reaches the shared protected-call boundary through the main addon,
    -- which loads it right after Bootstrap; reproduce that dependency too.
    local boundaryPath = Join(CORE, "Kernel/MSUF_Boundary.lua")
    local boundaryChunk, boundaryErr = loadfile(boundaryPath)
    assert(boundaryChunk, boundaryPath .. ": " .. tostring(boundaryErr))
    local boundaryOK, boundaryResult = pcall(boundaryChunk, "MidnightSimpleUnitFrames", MSUF)
    assert(boundaryOK, boundaryPath .. ": " .. tostring(boundaryResult))
    assert(type(MSUF.ReportError) == "function", "current validation reporter did not load")

    -- Menu2 prompts (M.ShowPrompt) run on the core prompt layer, which the
    -- main addon loads with its shared UI primitives long before Menu2, over
    -- Blizzard's StaticPopup system (modelled by tools/tests/static_popup_stub.lua).
    assert(loadfile(Join(ROOT, "tools/tests/static_popup_stub.lua")))().Install(_G)
    -- The TOC loads the real Style owner before Widgets binds its skin helpers.
    assert(loadfile(Join(CORE, "Shell/UI/MSUF_Style.lua")))("MidnightSimpleUnitFrames", MSUF)
    assert(loadfile(Join(CORE, "Shell/UI/MSUF_MapkoSkin.lua")))("MidnightSimpleUnitFrames", MSUF)
    local widgetsPath = Join(CORE, "Shell/UI/MSUF_Widgets.lua")
    local widgetsChunk, widgetsErr = loadfile(widgetsPath)
    assert(widgetsChunk, widgetsPath .. ": " .. tostring(widgetsErr))
    widgetsChunk("MidnightSimpleUnitFrames", MSUF)
    assert(MSUF.UI and type(MSUF.UI.ShowPrompt) == "function", "the core prompt layer did not load")
end

-- Menu page request writers use the actual early core owners, even in this partial catalog world.
assert(loadfile(Join(CORE, "Libs/MSUFUnitFrames/MSUF_UF_Secrets.lua")))("MidnightSimpleUnitFrames", MSUF)
assert(loadfile(Join(CORE, "UnitFrames/Engine/MSUF_UF_Preview.lua")))("MidnightSimpleUnitFrames", MSUF)
-- The mock painter and Options bind the same animation namespace as the game.
assert(loadfile(Join(CORE, "UnitFrames/Engine/MSUF_UF_PreviewAnimation.lua")))("MidnightSimpleUnitFrames", MSUF)
assert(loadfile(Join(CORE, "Auras3/MSUF_Auras3_MockAuraPainter.lua")))("MidnightSimpleUnitFrames", MSUF)
-- Status pages paint their samples through MSUF.UFStatusRuntime, which needs the
-- whole unit-frame engine. Search rows come from controls and never read sample
-- pixels, so this partial catalog world paints nothing. Menu tests on the full
-- client graph cover the real sample painters.
if not MSUF.UFStatusRuntime then
    MSUF.UFStatusRuntime = {
        ResolveUnitIconSampleConfig = function() end,
        PaintIconSample = function() return false end,
    }
end

-- The Options TOC loads this namespace/capability bridge before its XML files.
-- History and apply execution now precede the companion in the core graph.
for _, file in ipairs({ "MSUF_ApplyService.lua", "MSUF_HistoryProviders.lua", "MSUF_History.lua" }) do
    assert(loadfile(Join(CORE, "State/" .. file)))("MidnightSimpleUnitFrames", MSUF)
end
-- The Bars model shares the shape writes of the host API (loads after History in the core graph).
assert(loadfile(Join(CORE, "UnitFrames/Effects/MSUF_UF_RoundedSurface.lua")))("MidnightSimpleUnitFrames", MSUF)
assert(loadfile(Join(CORE, "Runtime/MSUF_FrameShapes.lua")))("MidnightSimpleUnitFrames", MSUF)
for _, file in ipairs({ "MSUF_ProfileRuntime.lua", "MSUF_ProfileFields.lua", "MSUF_ProfileExternal.lua", "MSUF_ProfileVariants.lua",
    "MSUF_ProfileVariantEditor.lua", "MSUF_ProfileWorkbench.lua", "MSUF_ProfileWorkbenchTools.lua" }) do
    assert(loadfile(Join(CORE, "State/" .. file)))("MidnightSimpleUnitFrames", MSUF)
end
for _, file in ipairs({ "MSUF_EditMode_Core.lua", "MSUF_EditMode_Registry.lua", "MSUF_EditMode_State.lua" }) do
    assert(loadfile(Join(CORE, "Shell/EditMode/" .. file)))("MidnightSimpleUnitFrames", MSUF)
end
-- Profile comparisons seed the factory profile's gameplay settings before Options builds its pages.
assert(loadfile(Join(CORE, "Features/Gameplay/MSUF_Feature_GameplayConfig.lua")))("MidnightSimpleUnitFrames", MSUF)
assert(loadfile(Join(OPTIONS, "MSUF_OptionsLOD_Bootstrap.lua")))("MidnightSimpleUnitFrames_Options", MSUF)

-- Timer settings use the shipped read-only defaults even in this partial world.
-- No timers are active here; real native events are exercised by the runtime smoke.
_G.GetMirrorTimerInfo = function() return "UNKNOWN" end
_G.GetMirrorTimerProgress = function() return 0 end
_G.Enum.StartTimerType = { PvPBeginTimer = "PvPBeginTimer", PlayerCountdown = "PlayerCountdown" }
if not MSUF.MSUF_RegisterModule then
    assert(loadfile(Join(CORE, "Kernel/MSUF_Modules.lua")))("MidnightSimpleUnitFrames", MSUF)
end
assert(loadfile(Join(CORE, "Castbars/MSUF_TimerBars.lua")))("MidnightSimpleUnitFrames", MSUF)
assert(loadfile(Join(CORE, "Castbars/MSUF_TimerBarVisuals.lua")))("MidnightSimpleUnitFrames", MSUF)

-- Load the real Menu2 product modules in their shipped XML order.  No catalog
-- records are invented by this audit.  A caller that audits a non-Mainline client
-- publishes that flavor's manifest list (read from its Options TOC) first; with no
-- list this stays the Mainline order it always was.
local MENU_XML = rawget(_G, "__MSUF_MENU2_XML_MANIFEST") or {
    "Shell/Menu2/MSUF_Menu2.xml",
    "Shell/Menu2/Search/MSUF_Menu2_Search.xml",
    "Shell/Menu2/MSUF_Menu2_AfterSearch.xml",
    "Shell/Menu2/Preview/MSUF_Menu2_UnitPreview.xml",
    "Shell/Menu2/MSUF_Menu2_AfterUnitPreview.xml",
    "Shell/Menu2/Preview/MSUF_Menu2_GroupPreview.xml",
    "Shell/Menu2/MSUF_Menu2_AfterGroupPreview.xml",
}

-- Menu pages list their core collaborators with M.RequireGlobals, which raises
-- at load for a name the catalog world does not define. The catalog only reads
-- labels and registrations, and before those pages required their collaborators
-- they found them absent here, so each missing one answers nil: the generated
-- rows stay those of the absent-collaborator world the index was built from.
do
    local menuPaths = {}
    for _, relativeXml in ipairs(MENU_XML) do
        local xmlPath = Join(OPTIONS, relativeXml)
        local xmlDir = Dirname(xmlPath)
        for relativeLua in Read(xmlPath):gmatch('<Script%s+file="([^"]+)"') do
            local path = Join(xmlDir, relativeLua:gsub("\\", "/"))
            menuPaths[#menuPaths + 1] = path:sub(#ROOT + 2)
        end
    end
    for _, path in ipairs(menuPaths) do
        local source = Read(Join(ROOT, path))
        -- The first argument is the file name, as a literal or a FILE local.
        for list in source:gmatch("M%.RequireGlobals%(%s*[^,%)]+,%s*(%b{})") do
            for name in list:gmatch("\"(MSUF_[%w_]+)\"") do
                local kind = type(rawget(_G, name))
                if kind ~= "function" and kind ~= "table" then
                    rawset(_G, name, function() return nil end)
                end
            end
        end
    end
end

-- The Castbars page first checks the client capability, then asks the runtime
-- GCD bar whether it is supported; the catalog world has no GCD bar, so the
-- client capability stands, as it did before the page required the probe.
if type(rawget(_G, "MSUF_GCDBar_IsSupported")) ~= "function" then
    rawset(_G, "MSUF_GCDBar_IsSupported", function() return true end)
end

-- Pages also bind core collaborators with MSUF.Require. The catalog world
-- answers a collaborator it does not define the same way as above, but only
-- at the moment of the call, so a provider the world defines later still wins.
do
    local Require, Optional = MSUF.Require, MSUF.Optional
    local function Absent() return nil end
    MSUF.Require = function(name, context, ...)
        if select("#", ...) > 0 then return Require(name, context, ...) end
        return Optional(name) or Absent
    end
end

-- A page may offer a prompt when it first builds (the Class Resources quick
-- setup). Menu prompts use Blizzard's generic dialogs (M.ShowPrompt); the
-- catalog world shows no dialog, so the missing ones answer nothing.
for _, name in ipairs({ "StaticPopup_ShowCustomGenericConfirmation",
    "StaticPopup_ShowCustomGenericInputBox", "StaticPopup_FindVisible", "StaticPopup_Hide" }) do
    if type(rawget(_G, name)) ~= "function" then rawset(_G, name, function() return nil end) end
end

local loadedMenuFiles = 0
for _, relativeXml in ipairs(MENU_XML) do
    local xmlPath = Join(OPTIONS, relativeXml)
    local xmlDir = Dirname(xmlPath)
    for relativeLua in Read(xmlPath):gmatch('<Script%s+file="([^"]+)"') do
        local path = Join(xmlDir, relativeLua:gsub("\\", "/"))
        local chunk, err = loadfile(path)
        assert(chunk, path .. ": " .. tostring(err))
        local ok, result = pcall(chunk, "MidnightSimpleUnitFrames", MSUF)
        assert(ok, path .. ": " .. tostring(result))
        loadedMenuFiles = loadedMenuFiles + 1
    end
end

local Catalog = assert(M.RuntimeControlCatalog, "real RuntimeControlCatalog did not load")
assert(type(Catalog.GetRecords) == "function", "RuntimeControlCatalog.GetRecords is missing")

-- Build every registered page through the product's real cold-path entry
-- point.  A tiny scroll host avoids constructing decorative window chrome;
-- page widgets, bindings, commands, and catalog registrations remain the real
-- product implementations.
assert(type(M.BuildPageEntry) == "function",
    "real Menu2 page builder API did not load")
M.cache = {}
M.scrollChild = _G.CreateFrame("Frame", "MSUFCatalogAuditScrollChild", _G.UIParent)
M.scrollFrame = nil

-- A control the editor serves from a spec takes its record from the spec, not from the page that also draws it
-- (tools/menu_spec_records.lua). Installed before the pages build, built after the shell.
local specRecords = assert(loadfile(Join(ROOT, "tools/menu_spec_records.lua")))()(M, function()
    return _G.CreateFrame("Frame", nil, _G.UIParent)
end)

local pageBuildFailures = {}
local pageKeys = {}
for _, registry in ipairs({ M.pages, M.editorSources }) do
    for key, spec in pairs(registry) do
        if type(spec.build) == "function" or spec.copyLink then pageKeys[#pageKeys + 1] = key end
    end
end
table.sort(pageKeys)
-- The product deliberately slices hidden lazy-section builds through timers.
-- This desktop audit needs the completed catalog before it can crosswalk any
-- setting, so run only its construction timers synchronously and restore the
-- shared stub immediately afterwards.
local originalTimerAfter = _G.C_Timer and _G.C_Timer.After
local menuTimer = M.MenuTimer
local originalMenuTimerAfter = menuTimer and menuTimer.After
local originalMenuTimerNewTimer = menuTimer and menuTimer.NewTimer
if _G.C_Timer then
    _G.C_Timer.After = function(_, callback)
        if type(callback) == "function" then callback() end
    end
end
if menuTimer then
    menuTimer.After = function(_, callback)
        if type(callback) == "function" then callback() end
    end
    menuTimer.NewTimer = function(_, callback)
        if type(callback) == "function" then callback() end
        return { Cancel = function() end }
    end
end
for i = 1, #pageKeys do
    local key = pageKeys[i]
    local ok, err = pcall(M.BuildPageEntry, key, true)
    if not ok then pageBuildFailures[#pageBuildFailures + 1] = { key = key, error = tostring(err) } end
end
if _G.C_Timer then _G.C_Timer.After = originalTimerAfter end
if menuTimer then
    menuTimer.After = originalMenuTimerAfter
    menuTimer.NewTimer = originalMenuTimerNewTimer
end

-- Build the real menu shell too. Page builders alone cannot instantiate the
-- window controls covered by REQUIRED_SHELL_CONTRACT, and accepting a catalog
-- without them would let a cold conditional control disappear from parity.
local shellOK, shellError = pcall(M.Open, "home")
if shellOK and M.frame and type(M.MinimizeSlashMenuWindow) == "function" then
    shellOK, shellError = pcall(M.MinimizeSlashMenuWindow, M.frame)
end
if shellOK and M.frame and type(M.RestoreSlashMenuWindow) == "function" then
    shellOK, shellError = pcall(M.RestoreSlashMenuWindow, M.frame)
end
if not shellOK then
    pageBuildFailures[#pageBuildFailures + 1] = { key = "menu_chrome", error = tostring(shellError) }
end

-- Last, so nothing later here can clear or re-register its records. Its frames still advance the stub's global
-- frame counter, which only moves the unstable "~xxxxxxxx" collision suffixes made after this point.
specRecords.Build()
return { menu = M, catalog = Catalog, pageBuildFailures = pageBuildFailures }
