-- Generates the compact, pre-normalized Menu2 search index that ships with the core
-- addon (Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex_Data.lua).
--
-- Why this exists: search records were only ever created by RegisterSearchWidget while
-- a page was being built, so a setting on a page the player never opened could not be
-- found at all. Baking the inventory gives complete coverage without constructing a
-- single frame and without normalizing any text at runtime.
--
-- The inventory is collected from real menu builders and finite Aura workspace
-- states. Generation fails if a page cannot build; no historical schema stands
-- in for a missing runtime control. Rows are sorted by their encoded identity.
-- The harness installs client facts before loading the menu so capability gates
-- match each client rather than leaking Mainline controls into Classic.
--
-- Flavors: --flavor reads the Menu2 XML manifests from that flavor's Options TOC
-- instead of assuming the Mainline list, so the Classic index is generated from the
-- files the Classic clients actually load. Every Classic flavor shares one index file,
-- so a Classic run is the union over the Classic flavors in the client matrix.
--
--   lua .github/scripts/search_static_index_project.lua            -> writes the Mainline file
--   lua .github/scripts/search_static_index_project.lua --stdout   -> prints it instead
--   lua .github/scripts/search_static_index_project.lua --check    -> verifies it without writing
--   lua .github/scripts/search_static_index_project.lua --flavor Vanilla   -> Classic file
-- The harness can only build one client per process, so each client runs in a child of
-- this script with --rows-only; that flag is internal and prints rows, not a file.
-- The coverage driver runs those children concurrently and passes their completed
-- row files back with --merge-rows. Rendering still uses the client matrix order.
_G = _G or _ENV
loadstring = loadstring or load
unpack = unpack or table.unpack

local MAINLINE_OUTPUT_PATH = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex_Data.lua"
local CLASSIC_OUTPUT_PATH = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex_Data_Classic.lua"
local CLIENT_MATRIX_PATH = "tools/classic-client-matrix.tsv"
local CLIENT_INIT_PATH = "MidnightSimpleUnitFrames/Game/Shared/Initialize.lua"
collectgarbage("setpause", 100)
collectgarbage("setstepmul", 400)
local HARNESS_PATH = "tools/search_catalog_harness.lua"
-- The harness returns its real menu and completed catalog at this boundary.
local HARNESS_CUT = "\nreturn { menu = M, catalog = Catalog, pageBuildFailures = pageBuildFailures }"
-- The harness honors a caller-supplied Menu2 manifest list, which is how a flavor
-- other than Mainline is built. Pinned here so a harness that loses the hook fails
-- loudly instead of quietly producing a Mainline index under a Classic flavor name.
local HARNESS_MANIFEST_HOOK = 'local MENU_XML = rawget(_G, "__MSUF_MENU2_XML_MANIFEST") or {'
-- The harness records every page that failed to build so generation fails closed.
local HARNESS_FAILURES_LOCAL = "local pageBuildFailures = {}"
-- Child runs print their rows and this terminator, so a child that died halfway can
-- never be mistaken for a complete, shorter index.
local ROWS_ONLY_FLAG = "--rows-only"
local ROWS_TERMINATOR = "-- end of flavor rows"
local CHILD_EXIT_PREFIX = "-- child process exit: "
-- Collected rows carry where they came from in a leading field that never reaches the
-- shipped file; it only decides which client's answer survives a shared identity. A
-- higher rank wins: the default build knows a control's collapsible section, a workspace
-- view proves the control exists without one.
local ORIGIN_RUNTIME = "runtime"
local ORIGIN_STATE = "state"
local ORIGIN_RANK = { [ORIGIN_RUNTIME] = 3, [ORIGIN_STATE] = 2 }

-- Only these classifications are things a player can change or run. "ephemeral" and
-- "navigation" controls are menu plumbing and normally stay out of the index. A
-- reviewed exact-target contract is the narrow exception: release highlights need
-- its stable control ID to open a selector-owned subcategory without making that
-- selector into an executable command.
local INDEXED_CLASSIFICATIONS = { setting = true, action = true }
local SOURCE_SHA256 = tostring(os.getenv("MSUF_SEARCH_SOURCE_SHA256") or "")
if not SOURCE_SHA256:match("^[A-F0-9][A-F0-9]+$") or #SOURCE_SHA256 ~= 64 then
    error("MSUF_SEARCH_SOURCE_SHA256 must be a 64-character uppercase SHA256")
end

-- Path segments that carry no search meaning and only make hints noisy.
local HINT_NOISE = {
    ["unit-workspace"] = true, ["group-workspace"] = true, ["workspace"] = true,
    ["lane"] = true, ["root"] = true, ["page"] = true, ["section"] = true,
}

local function Fail(message)
    io.stderr:write("search_static_index_project: " .. tostring(message) .. "\n")
    os.exit(1)
end

local function Read(path)
    local handle, err = io.open(path, "rb")
    if not handle then Fail(path .. ": " .. tostring(err)) end
    local text = handle:read("*a") or ""
    handle:close()
    return text
end

local function Trim(text)
    return (tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

local function ArgumentValue(name)
    local pattern = "^" .. name:gsub("%p", "%%%0") .. "=(.*)$"
    local list = arg or {}
    for index = 1, #list do
        if list[index] == name then return list[index + 1] end
        local inline = tostring(list[index]):match(pattern)
        if inline then return inline end
    end
    return nil
end

-- tools/classic-client-matrix.tsv is the single list of supported clients. Its
-- Suffix, Interfaces, ClientToken, ProjectGlobal and IsClassic columns carry every
-- client fact this generator needs; nothing here hard-codes a flavor.
local function LoadClientMatrix()
    local header, rows, order = nil, {}, {}
    for line in Read(CLIENT_MATRIX_PATH):gmatch("[^\r\n]+") do
        local fields = {}
        for field in (line .. "\t"):gmatch("([^\t]*)\t") do fields[#fields + 1] = Trim(field) end
        if not header then
            header = fields
        elseif Trim(fields[1] or "") ~= "" then
            local row = {}
            for index = 1, #header do row[header[index]] = fields[index] or "" end
            rows[row.Suffix] = row
            order[#order + 1] = row.Suffix
        end
    end
    if not header or #order == 0 then Fail(CLIENT_MATRIX_PATH .. ": no client rows") end
    for _, required in ipairs({ "Suffix", "Interfaces", "ClientToken", "ProjectGlobal", "IsClassic" }) do
        local present = false
        for _, name in ipairs(header) do if name == required then present = true end end
        if not present then Fail(CLIENT_MATRIX_PATH .. ": missing column " .. required) end
    end
    return rows, order
end

local ROWS_ONLY = false
for _, value in ipairs(arg or {}) do
    if value == ROWS_ONLY_FLAG then ROWS_ONLY = true end
end

local MATRIX_ROWS, MATRIX_ORDER = LoadClientMatrix()

-- WoW Forever is not a matrix row: it shares the Mainline TOCs and is placed by
-- Blizzard's own Camelot marker, never by a project ID or a TOC suffix. The Mainline
-- row already records its interface, the first entry below the six-digit Midnight
-- range, so the build target is derived from the matrix instead of being invented.
-- Its capability answers differ from Midnight's (tap denied, pet happiness,
-- surnames, no arena, no empowered casts), and it reads the same index file, so a
-- Mainline index that leaves it out loses rows for a shipping client.
local FOREVER_TARGET = "Forever"
local function TargetRow(target)
    if target == FOREVER_TARGET then
        for _, suffix in ipairs(MATRIX_ORDER) do
            local row = MATRIX_ROWS[suffix]
            if row.IsClassic ~= "true" then
                for value in tostring(row.Interfaces):gmatch("%d+") do
                    if tonumber(value) < 100000 then return row, tonumber(value), true end
                end
                Fail(CLIENT_MATRIX_PATH .. ": the " .. suffix
                    .. " row records no WoW Forever interface number")
            end
        end
        Fail(CLIENT_MATRIX_PATH .. ": no Mainline-family row to place WoW Forever on")
    end
    local row = MATRIX_ROWS[target]
    if not row then return nil end
    return row, tonumber(tostring(row.Interfaces):match("%d+")), false
end

local FLAVOR = ArgumentValue("--flavor") or MATRIX_ORDER[1]
local FLAVOR_ROW = TargetRow(FLAVOR)
if not FLAVOR_ROW then
    Fail("unknown flavor '" .. tostring(FLAVOR) .. "'; " .. CLIENT_MATRIX_PATH
        .. " lists " .. table.concat(MATRIX_ORDER, ", ") .. " and " .. FOREVER_TARGET
        .. " shares the Mainline row")
end
local IS_CLASSIC_FLAVOR = FLAVOR_ROW.IsClassic == "true"
local OUTPUT_PATH = IS_CLASSIC_FLAVOR and CLASSIC_OUTPUT_PATH or MAINLINE_OUTPUT_PATH
-- Every client that loads one index file contributes to it: the three Classic flavors
-- share the Classic file, Midnight and WoW Forever share the Mainline file. Dropping a
-- row a sibling client builds would make that control unfindable there.
local BUILD_FLAVORS = {}
for _, suffix in ipairs(MATRIX_ORDER) do
    if (MATRIX_ROWS[suffix].IsClassic == "true") == IS_CLASSIC_FLAVOR then
        BUILD_FLAVORS[#BUILD_FLAVORS + 1] = suffix
    end
end
if not IS_CLASSIC_FLAVOR then BUILD_FLAVORS[#BUILD_FLAVORS + 1] = FOREVER_TARGET end

local ADDON_TOC_PATTERN = {
    MidnightSimpleUnitFrames = "MidnightSimpleUnitFrames/MidnightSimpleUnitFrames_%s.toc",
    MidnightSimpleUnitFrames_Options =
        "MidnightSimpleUnitFrames_Options/MidnightSimpleUnitFrames_Options_%s.toc",
}

-- A TOC may repeat a field with different load conditions (the Mainline "## Version"
-- pair). A desktop harness has no game type to select with, so the first line wins and
-- the condition suffix is left in place: Initialize.lua cuts it the same way in game.
local function TOCMetadata(path)
    local fields = {}
    for line in Read(path):gmatch("[^\r\n]+") do
        local field, value = line:match("^##%s*([^:]+):%s*(.-)%s*$")
        if field and fields[field] == nil then fields[field] = value end
    end
    return fields
end

-- The Menu2 load list is a property of the flavor's Options TOC, not of this script.
-- Mainline and the Classic flavors list different manifests (Classic swaps in the
-- _Classic pages and the Classic index file), and the TOC is the only place that
-- records which.
local function Menu2Manifests(suffix)
    local tocPath = ADDON_TOC_PATTERN.MidnightSimpleUnitFrames_Options:format(suffix)
    local manifests = {}
    for line in Read(tocPath):gmatch("[^\r\n]+") do
        local entry = Trim(line)
        if entry ~= "" and entry:sub(1, 1) ~= "#" then
            entry = entry:gsub("\\", "/")
            if entry:lower():match("^shell/menu2/.+%.xml$") then manifests[#manifests + 1] = entry end
        end
    end
    if #manifests == 0 then Fail(tocPath .. ": lists no Shell/Menu2 XML manifest") end
    return manifests
end

local PANDEMIC_APPLIER_PATH = "MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_Appearance.lua"
local MANA_EXTRAS_PATH = "MidnightSimpleUnitFrames/ClassPower/MSUF_CP_ManaExtras.lua"

local function NormalizePath(path)
    local parts = {}
    for part in tostring(path):gsub("\\", "/"):gmatch("[^/]+") do
        if part == ".." then
            parts[#parts] = nil
        elseif part ~= "." then
            parts[#parts + 1] = part
        end
    end
    return table.concat(parts, "/")
end

--- Every Lua path one flavor's core addon loads, from its TOC and through every XML
--- manifest it includes. Runtime capabilities that a menu section probes for exist on a
--- client exactly when the file publishing them is in this set.
local function CoreLoadGraph(suffix)
    local loaded = {}
    local function Walk(path)
        if path:lower():match("%.xml$") then
            local directory = path:match("^(.*)/[^/]+$") or ""
            for element, file in Read(path):gmatch('<(%a+)%s+file="([^"]+)"') do
                if element == "Script" or element == "Include" then Walk(NormalizePath(directory .. "/" .. file)) end
            end
        elseif path:lower():match("%.lua$") then
            loaded[path] = true
        end
    end
    local tocPath = ADDON_TOC_PATTERN.MidnightSimpleUnitFrames:format(suffix)
    for line in Read(tocPath):gmatch("[^\r\n]+") do
        local entry = Trim(line)
        if entry ~= "" and entry:sub(1, 1) ~= "#" then Walk(NormalizePath("MidnightSimpleUnitFrames/" .. entry)) end
    end
    if not loaded[CLIENT_INIT_PATH] then Fail(tocPath .. ": the load graph does not reach " .. CLIENT_INIT_PATH) end
    return loaded
end

-- Interface numbers are MMmmpp: 120100 -> 12.1.0, 11509 -> 1.15.9.
local function InterfaceVersionString(interface)
    return string.format("%d.%d.%d", math.floor(interface / 10000),
        math.floor(interface / 100) % 100, interface % 100)
end

--- Publishes one flavor's client identity and the capability probes the gated Menu2
--- controls make, then runs the product's own client initializer over them. Called
--- before any Menu2 file loads.
local function InstallClientFacts(target)
    local row, interface, isForever = TargetRow(target)
    if not row then Fail("client matrix has no row for " .. tostring(target)) end
    if not interface then Fail(target .. ": the client matrix records no interface number") end
    local suffix = row.Suffix
    -- The harness requires the same stubs; loading them here first only moves that
    -- step earlier, so the client model exists before any Menu2 file is read.
    package.path = ".github/scripts/?.lua;tools/?.lua;tools/MenuTest/?.lua;" .. package.path
    require("wow_stubs")
    -- Native Classic SharedXML loads its twelve-entry class-color table;
    -- live/Forever also provide Evoker. Class-priority rows inspect this table.
    if row.IsClassic == "true" then _G.RAID_CLASS_COLORS.EVOKER = nil end
    -- Project globals are only ever compared for equality, so distinct identities are
    -- enough and no Blizzard project number is invented here.
    for index, name in ipairs(MATRIX_ORDER) do
        local projectGlobal = MATRIX_ROWS[name].ProjectGlobal
        if projectGlobal ~= "" then _G[projectGlobal] = index end
    end
    if row.ProjectGlobal == "" then Fail(suffix .. ": the client matrix records no ProjectGlobal") end
    _G.WOW_PROJECT_ID = _G[row.ProjectGlobal]

    local versionString = InterfaceVersionString(interface)
    _G.GetBuildInfo = function()
        return versionString, tostring(interface), "Jan 1 2026", interface
    end

    -- WoW Forever is placed only by Blizzard's Camelot marker on GameEvent, exactly as
    -- Game/Shared/Initialize.lua documents; nothing else about it is guessed here.
    if isForever then
        _G.GameEvent = _G.GameEvent or {}
        _G.GameEvent.RegisterCamelotEvents = _G.GameEvent.RegisterCamelotEvents or function() end
    elseif type(_G.GameEvent) == "table" then
        _G.GameEvent.RegisterCamelotEvents = nil
    end

    local metadata = {}
    for addonName, pattern in pairs(ADDON_TOC_PATTERN) do metadata[addonName] = TOCMetadata(pattern:format(suffix)) end
    _G.GetAddOnMetadata = function(addonName, field)
        local fields = metadata[addonName]
        return fields and fields[field] or nil
    end
    _G.C_AddOns = _G.C_AddOns or {}
    _G.C_AddOns.GetAddOnMetadata = function(addonName, field) return _G.GetAddOnMetadata(addonName, field) end
    -- Blizzard_CooldownViewer ships in live (standard) and forever (camelot).
    -- Supply both halves of the real HostsCooldownManager probe so the cold
    -- index includes the Class Resource anchor that those clients can build.
    _G.C_AddOns.DoesAddOnExist = function(addonName)
        return metadata[addonName] ~= nil or addonName == "Blizzard_CooldownViewer" and suffix == "Mainline"
    end
    _G.C_CooldownViewer = suffix == "Mainline" and {} or nil
    -- The X-MSUF-Client tag is the authoritative Classic placement route and has to
    -- agree with the project global above, or Initialize.lua would report a mismatch.
    local tag = Trim(metadata.MidnightSimpleUnitFrames["X-MSUF-Client"] or "")
    if tag:lower() ~= row.ClientToken:lower() then
        Fail(suffix .. ": core TOC X-MSUF-Client '" .. tag .. "' does not match the matrix ClientToken '"
            .. row.ClientToken .. "'")
    end

    -- Capability probes the Menu2 pages make while building. The GCD Bar section is
    -- offered only when the client can drive the bar C-side, which
    -- MSUF_Menu2_Tools_CastbarActions.lua probes as C_Spell.GetSpellCooldownDuration plus
    -- StatusBar:SetTimerDuration; the permissive region stub already answers the
    -- widget half. Every index carries the GCD rows: search drops them on a client
    -- whose own probe fails (M.CastbarGCDBarSupported in the static row filter), so
    -- no client family is assumed to have or to lack the Duration API.
    local spellAPI = _G.C_Spell or {}
    _G.C_Spell = spellAPI
    spellAPI.GetSpellCooldownDuration = spellAPI.GetSpellCooldownDuration or function() return 0 end

    local namespace = _G.MSUF_NS
    if type(namespace) ~= "table" then Fail("WoW stubs did not create MSUF_NS") end
    -- Font previews use the same text setter on every client.
    _G.issecretvalue = _G.issecretvalue or function() return false end
    assert(loadfile("MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Apply.lua"))("MidnightSimpleUnitFrames", namespace)
    -- Menu2 Support resolves the core's combat lock on MSUF.Public (Kernel/MSUF_Util.lua
    -- publishes it before Options loads); the generator never enters combat.
    local public = type(namespace.Public) == "table" and namespace.Public or {}
    namespace.Public = public
    public.IsConfigCombatLocked = public.IsConfigCombatLocked or function() return false end
    public.ShowConfigCombatLockMessage = public.ShowConfigCombatLockMessage or function() end
    -- The Custom workspace offers Pandemic Warning & Style only where the Aura backend
    -- publishes its Pandemic applier. That applier ships in the 12.1 native aura runtime,
    -- which only some flavors load, so this flavor's own core load graph decides it.
    local auraBackend = type(namespace.MSUF_Auras3) == "table" and namespace.MSUF_Auras3 or {}
    namespace.MSUF_Auras3 = auraBackend
    auraBackend.ApplyPandemicVisual = CoreLoadGraph(suffix)[PANDEMIC_APPLIER_PATH] and function() end or nil

    namespace.Client = nil
    local chunk, err = loadfile(CLIENT_INIT_PATH)
    if not chunk then Fail(CLIENT_INIT_PATH .. ": " .. tostring(err)) end
    local ok, result = pcall(chunk, "MidnightSimpleUnitFrames", namespace)
    if not ok then Fail(CLIENT_INIT_PATH .. ": " .. tostring(result)) end
    local client = namespace.Client
    if type(client) ~= "table" then Fail(CLIENT_INIT_PATH .. ": published no MSUF.Client") end
    -- MSUF's Suite link (Kernel/MSUF_SuiteLink.lua, early in every core TOC): the
    -- home page and the profile and color pages ask it about the Suite, absent here.
    assert(loadfile("MidnightSimpleUnitFrames/Kernel/MSUF_SuiteLink.lua"))("MidnightSimpleUnitFrames", namespace)
    if client.Flavor ~= suffix or client.IsForever ~= isForever then
        Fail(target .. ": the client model placed this build as " .. tostring(client.Flavor)
            .. (client.IsForever and " (WoW Forever)" or ""))
    end
    -- The regeneration pause and return pulse (MSUF_Menu2_Model_ResourceExtras.lua) follow
    -- MSUF.CPBuilders.ManaRegenTimersSupported, which this flavor's class power file
    -- defines (definitions only at load) and which needs C_DurationUtil.CreateDuration.
    -- Every client has that API (Blizzard_APIDocumentationGenerated/
    -- DurationUtilDocumentation.lua on each mirror branch); the predicate decides
    -- which clients have the game rule.
    _G.C_DurationUtil = _G.C_DurationUtil or {}
    _G.C_DurationUtil.CreateDuration = _G.C_DurationUtil.CreateDuration or function() return {} end
    if CoreLoadGraph(suffix)[MANA_EXTRAS_PATH] then
        -- The class power file requires its Kernel providers at load (MSUF.Require):
        -- the real Require, and a stand-in for the pixel-layout helper, which only
        -- paints and is never called while the file defines its builders.
        if type(namespace.Require) ~= "function" then
            assert(loadfile("MidnightSimpleUnitFrames/Kernel/MSUF_Require.lua"))("MidnightSimpleUnitFrames", namespace)
        end
        _G.MSUF_PixelLayoutRegion = _G.MSUF_PixelLayoutRegion or function(region) return region end
        assert(loadfile(MANA_EXTRAS_PATH))("MidnightSimpleUnitFrames", namespace)
    end
    if isForever then
        namespace.MSUF_RegisterModule = namespace.MSUF_RegisterModule or function() end
        _G.GetCVarBool = _G.GetCVarBool or function() return false end
        _G.MSUF_ResolveFontShadowMetrics = _G.MSUF_ResolveFontShadowMetrics or function() return 1, 1, -1 end
        -- The catalog builds settings only and never runs an Edit Mode session.
        _G.MSUF_RegisterAnyEditModeListener = _G.MSUF_RegisterAnyEditModeListener or function() end
        assert(loadfile("MidnightSimpleUnitFrames/Game/Forever/SwingTimer.lua"))("MidnightSimpleUnitFrames", namespace)
        -- The catalog fixture supplies methods for unknown frame fields. Native
        -- optional surfaces are absent until the runtime creates them.
        local createPreview = namespace.SwingTimer.CreateMenuPreview
        namespace.SwingTimer.CreateMenuPreview = function(parent, hand)
            local frame = createPreview(parent, hand)
            frame.PreviewBar, frame.Lane, frame.Cue = false, false, false
            return frame
        end
    end
    _G.C_Timer.NewTimer = _G.C_Timer.NewTimer or _G.C_Timer.After
    return client
end

local function Titleize(segment)
    if segment == "anchoring" then return "Anchor" end
    segment = tostring(segment or ""):gsub("[-_]", " ")
    return (segment:gsub("(%a)([%w]*)", function(first, rest) return first:upper() .. rest end))
end

-- "auras/unit-workspace/lane/buff/filters/hide-permanent" -> "Buff > Filters"
-- The dashboard has cards instead of collapsible sections: their visible titles, by the path of their controls.
local DASHBOARD_CARDS = {
    ["home/dashboard/scaling/global/ui/"] = "Scaling > Global UI Scale",
    ["home/dashboard/scaling/menu/"] = "Scaling > MSUF Menu Scale",
    ["home/dashboard/scaling/msuf/frames/"] = "Scaling > MSUF Frame Scale",
    ["home/dashboard/display/recovery/"] = "Display and recovery",
    ["home/dashboard/support/"] = "Support",
}
local function HintFromControlPath(controlPath, pageKey)
    for prefix, title in pairs(DASHBOARD_CARDS) do
        if controlPath:sub(1, #prefix) == prefix then return title end
    end
    local segments = {}
    for segment in tostring(controlPath or ""):gmatch("[^/]+") do
        segments[#segments + 1] = segment
    end
    -- The last segment is the control itself, and the page is shown separately.
    table.remove(segments)
    local kept = {}
    for i = 1, #segments do
        local segment = segments[i]
        if not HINT_NOISE[segment] and segment ~= pageKey then kept[#kept + 1] = segment end
    end
    while #kept > 2 do table.remove(kept, 1) end
    for i = 1, #kept do kept[i] = Titleize(kept[i]) end
    return table.concat(kept, " > ")
end

--- Exact runtime control IDs are the preferred identity: they are the catalog's
--- stable semantic route and survive localization or repeated display labels.
--- Older/unreviewed records retain deterministic fallbacks, ordered from the
--- strongest route metadata to display geometry. The separators are never emitted
--- by catalog IDs/paths and remain inside one TSV field.
local function SearchIdentityComponent(value)
    local text = tostring(value or "")
    text = text:gsub("%%", "%%25")
    text = text:gsub("\031", "%%1F")
    text = text:gsub("%.", "%%2E")
    return text
end

local function CatalogSearchIdentity(kind, pageKey, ...)
    local parts = { kind, SearchIdentityComponent(pageKey) }
    for i = 1, select("#", ...) do
        parts[#parts + 1] = SearchIdentityComponent(select(i, ...))
    end
    return table.concat(parts, "\031")
end

local function SearchRouteIdentity(record, pageKey, labelNorm, kind, hint)
    local controlId = tostring(record.controlId or "")
    if controlId ~= "" then
        return CatalogSearchIdentity("id", pageKey, controlId)
    end
    local controlPath = tostring(record.controlPath or "")
    if controlPath ~= "" then
        return CatalogSearchIdentity("path", pageKey, controlPath)
    end
    local settingKey = tostring(record.settingKey or "")
    if settingKey ~= "" then
        return CatalogSearchIdentity("setting", pageKey, settingKey)
    end
    local actionKey = tostring(record.actionKey or "")
    if actionKey ~= "" then
        return CatalogSearchIdentity("action", pageKey, actionKey, labelNorm, hint)
    end
    return CatalogSearchIdentity("display", pageKey, kind, labelNorm, hint)
end

local function RuntimeExactContract(M, Catalog, record)
    if not (Catalog and type(Catalog.Get) == "function" and type(record) == "table") then return "", "", "" end
    local raw = Catalog.Get(tostring(record.controlId or ""))
    local widget = raw and raw.widget
    if not widget then return "", "", "" end

    local sectionId, sectionTitle = "", nil
    local node = widget
    while node do
        local entry = node._msuf2CollapsibleEntry
        local stateKey = entry and tostring(entry.stateKey or "") or ""
        local pageKey, id = stateKey:match("^([^:]+):(.+)$")
        if pageKey == tostring(record.pageKey or "") and id and id ~= "" then
            sectionId, sectionTitle = id, node._msuf2SearchTitle
            break
        end
        node = node.GetParent and node:GetParent() or nil
    end

    local kinds = {}
    for kind, enabled in pairs(widget._msuf2ExactTargetKinds or {}) do
        if enabled == true and type(kind) == "string" and kind ~= "" then kinds[#kinds + 1] = kind end
    end
    table.sort(kinds)

    local contracts = {}
    for kind, values in pairs(widget._msuf2ExactTargetContracts or {}) do
        if type(kind) == "string" and kind ~= "" and type(values) == "table" then
            for value, settingKey in pairs(values) do
                value, settingKey = tostring(value or ""), settingKey == true and "*" or tostring(settingKey or "")
                if value ~= "" and settingKey ~= ""
                    and M.SupportsSearchTarget(record.pageKey, settingKey ~= "*" and settingKey or record.settingKey, kind, value) then
                    if widget._msuf2ExactTargetKinds == nil
                        or widget._msuf2ExactTargetKinds[kind] ~= true
                        or type(widget._msuf2PrepareExactSearchTarget) ~= "function"
                        or type(Catalog.ResolveExactTarget) ~= "function"
                    then
                        Fail("exact target contract has no matching runtime preparation hook: "
                            .. tostring(record.controlId) .. " " .. kind .. "=" .. value)
                    end
                    local _, resolvedWidget, resolveSource = Catalog.ResolveExactTarget(
                        tostring(record.pageKey or ""), {
                        controlId = tostring(record.controlId or ""),
                        pageKey = tostring(record.pageKey or ""),
                        prepareKind = kind,
                        prepareValue = value,
                        settingKey = settingKey ~= "*" and settingKey or "",
                    })
                    if resolvedWidget ~= widget or resolveSource ~= "control_id" then
                        Fail("exact target contract did not activate its declared subcategory: "
                            .. tostring(record.controlId) .. " " .. kind .. "=" .. value
                            .. " (" .. tostring(resolveSource) .. ")")
                    end
                    contracts[#contracts + 1] = kind .. "=" .. value .. "=" .. settingKey
                end
            end
        end
    end
    table.sort(contracts)
    return sectionId, table.concat(kinds, ","), table.concat(contracts, "|"), sectionTitle
end

-- The finite Aura workspace views: the same matrix of selectable views is collected
-- over (four unit frames x every container tool, three group scopes x every lane tool,
-- the global Appearance products and their two compatibility landings). A Custom
-- container is also visited as a Debuff container where its Filters and Ordering tools
-- branch on the aura type.
-- Every unit page with an Aura workspace (UnitSections lists player pet target focus boss
-- arena); a client without the page (Classic Era has no focus or arena) skips it.
local WORKSPACE_UNIT_PAGES = {
    { unit = "player", page = "uf_player" },
    { unit = "pet", page = "uf_pet" },
    { unit = "target", page = "uf_target" },
    { unit = "focus", page = "uf_focus" },
    { unit = "boss", page = "uf_boss" },
    { unit = "arena", page = "uf_arena" },
}
local WORKSPACE_LANE_TOOLS = { "layout", "behavior", "filters", "blacklist", "style" }
local WORKSPACE_CUSTOM_TOOLS = { "setup", "layout", "behavior", "filters", "whitelist", "style" }
local WORKSPACE_AURA_TYPE_TOOLS = { "filters", "behavior" }
local WORKSPACE_INDEX4_TOOLS = {
    player = { "setup", "layout", "behavior", "filters", "defensives", "style" },
    other = { "setup", "layout", "behavior", "filters", "dots", "style" },
}
local WORKSPACE_EXTERNALS_TOOLS = { "layout", "behavior", "style" }
local WORKSPACE_GROUP_SCOPES = { "party", "raid", "mythicraid" }
local WORKSPACE_APPEARANCE_PRODUCTS = { "buff", "debuff", "playerDefensives", "targetDots" }
local WORKSPACE_COMPAT_PAGES = { "auras3_buffs", "auras3_debuffs" }

local function EnsureTable(owner, key)
    local value = owner[key]
    if type(value) ~= "table" then value = {}; owner[key] = value end
    return value
end

--- Rebuilds one page in whatever view the menu state now selects. Menu2 slices hidden
--- lazy sections through construction timers; they run eagerly for the rebuild, or the
--- page would come back without every lazily built section.
local function RebuildPage(M, pageKey)
    local timer, menuTimer = _G.C_Timer, M.MenuTimer
    local after = timer and timer.After
    local menuAfter, menuNewTimer = menuTimer and menuTimer.After, menuTimer and menuTimer.NewTimer
    local function RunNow(_, callback) if type(callback) == "function" then callback() end end
    if timer then timer.After = RunNow end
    if menuTimer then
        menuTimer.After = RunNow
        menuTimer.NewTimer = function(_, callback)
            RunNow(nil, callback)
            return { Cancel = function() end }
        end
    end
    M.InvalidatePage(pageKey)
    -- In game the page being built is the active one. Descriptions that register
    -- under the active page would otherwise stay under "home", outlive every
    -- rebuild with their frames and exhaust memory over the many views.
    local activeKey = M.activeKey
    M.activeKey = pageKey
    local ok, result = pcall(M.BuildPageEntry, pageKey, true)
    M.activeKey = activeKey
    if timer then timer.After = after end
    if menuTimer then menuTimer.After, menuTimer.NewTimer = menuAfter, menuNewTimer end
    if not ok or result == nil then
        Fail("the " .. pageKey .. " workspace view did not build: " .. tostring(result))
    end
end

--- Selects every finite workspace view this client has, rebuilds the owning page and
--- calls capture() after each build. A page the client does not register (Classic Era
--- has no focus frame) has no views to visit.
local function VisitWorkspaceStates(M, capture)
    local namespace = _G.MSUF_NS
    local model = type(namespace) == "table" and type(namespace.MSUF_Auras3) == "table"
        and namespace.MSUF_Auras3.MenuModel or nil
    if type(model) ~= "table" or type(model.CustomContainer) ~= "function" then
        Fail("the Auras3 MenuModel did not load, so the workspace views cannot be built")
    end
    if type(M.InvalidatePage) ~= "function" or type(M.BuildPageEntry) ~= "function" then
        Fail("the Menu2 page lifecycle API did not load")
    end
    local pages, visited = setmetatable({}, { __index = function(_, k) return M.PageDescriptor(k) end }), 0
    local laneTools = WORKSPACE_LANE_TOOLS
    if namespace.Client.IsRetail == true then
        laneTools = { unpack(WORKSPACE_LANE_TOOLS) }
        laneTools[#laneTools + 1] = "bars"
    end
    local function Visit(pageKey)
        RebuildPage(M, pageKey)
        capture()
        visited = visited + 1
    end
    local function UnitView(unit, page, container, tool)
        EnsureTable(M, "unitAuraTabSelection")[unit] = container
        EnsureTable(EnsureTable(M, "unitAuraToolSelection"), unit)[container] = tool
        Visit(page)
    end
    local function SetCustomAuraType(unit, index, auraType)
        local item = model.CustomContainer(unit, index, true)
        if type(item) ~= "table" then Fail("no Custom " .. index .. " Aura container for " .. unit) end
        item.auraType = auraType
    end
    for _, row in ipairs(WORKSPACE_UNIT_PAGES) do
        if pages[row.page] then
            for _, lane in ipairs({ "buff", "debuff" }) do
                for _, tool in ipairs(laneTools) do UnitView(row.unit, row.page, lane, tool) end
            end
            for index = 1, 3 do
                local container = "custom" .. index
                SetCustomAuraType(row.unit, index, "BUFF")
                for _, tool in ipairs(WORKSPACE_CUSTOM_TOOLS) do UnitView(row.unit, row.page, container, tool) end
                SetCustomAuraType(row.unit, index, "DEBUFF")
                for _, tool in ipairs(WORKSPACE_AURA_TYPE_TOOLS) do UnitView(row.unit, row.page, container, tool) end
                SetCustomAuraType(row.unit, index, "BUFF")
            end
            for _, tool in ipairs(WORKSPACE_INDEX4_TOOLS[row.unit] or WORKSPACE_INDEX4_TOOLS.other) do
                UnitView(row.unit, row.page, "custom4", tool)
            end
            UnitView(row.unit, row.page, "buff", "layout")
        end
    end
    for _, scope in ipairs(WORKSPACE_GROUP_SCOPES) do
        if M.SupportsFrameScope(scope) then
        M.gfScope = scope
        if pages.gf_layout then Visit("gf_layout") end
        if pages.gf_auras then
            local function GroupView(lane, tool)
                EnsureTable(M, "gfAuraLaneSelection")[scope] = lane
                EnsureTable(EnsureTable(M, "gfAuraToolSelection"), scope)[lane] = tool
                Visit("gf_auras")
            end
            for _, lane in ipairs({ "buff", "debuff" }) do
                for _, tool in ipairs(laneTools) do GroupView(lane, tool) end
            end
            for _, tool in ipairs(WORKSPACE_EXTERNALS_TOOLS) do GroupView("externals", tool) end
        end
    end
    end
    for _, product in ipairs(WORKSPACE_APPEARANCE_PRODUCTS) do
        -- The Mainline Aura page keeps the selected product in auraAppearanceContainer,
        -- the Classic one (MSUF_Menu2_Auras_Classic.lua) in auraSharedStyleContainer.
        M.auraAppearanceContainer, M.auraSharedStyleContainer = product, product
        if product == "buff" or product == "debuff" then M.auraStyleGFLane = product end
        if pages.auras3_styling then Visit("auras3_styling") end
        for _, page in ipairs(WORKSPACE_COMPAT_PAGES) do
            if pages[page] and (product == "buff" or product == "debuff") then Visit(page) end
        end
    end
    -- The Dashboard's Display & recovery and Scaling cards build their controls only
    -- while open, and both start closed. Search routes their rows open by control path.
    if pages.home then
        local recoveryOpen, scalingOpen = M.dashboardRecoveryOpen, M.dashboardScalingOpen
        M.dashboardRecoveryOpen, M.dashboardScalingOpen = true, true
        Visit("home")
        M.dashboardRecoveryOpen, M.dashboardScalingOpen = recoveryOpen, scalingOpen
    end
    -- The Suite exposes the scoped nameplate typography controls on these clients.
    -- Only the capability is supplied here; the real page builds their records.
    if pages.opt_fonts and (namespace.Client.IsRetail or namespace.Client.IsForever) then
        local link, general = namespace.SuiteLink, _G.MSUF_DB.general
        local probe, selected = link.HasNameplateFonts, general._fontScopeKey
        link.HasNameplateFonts = function() return true end
        general._fontScopeKey = "nameplates"
        Visit("opt_fonts")
        general._fontScopeKey, link.HasNameplateFonts = selected, probe
    end
    return visited
end

-- One compact normalized column. Deduplicate whole text, preserving phrase order.
-- Search registration owns the values/aliases; the catalog owns navigation.
local function SearchMetadata(M, Catalog, record)
    local raw = Catalog.Get(tostring(record.controlId or ""))
    local widget = raw and raw.widget
    local meta = record.searchMeta or widget and (widget._msuf2SearchMeta or (widget._msuf2ControlSchema and widget._msuf2ControlSchema.meta)) or {}
    local parts, seen, localized, localeSeen = {}, {}, {}, {}
    local function Add(text, limit, literal)
        -- Dynamic tooltips are callbacks. Stringifying one embeds its address in the index.
        if text == nil or type(text) == "function" then return end
        if not literal and type(text) == "string" and not localeSeen[text] then
            localeSeen[text] = true
            localized[#localized + 1] = (limit and ("!" .. limit .. "!") or "") .. text:gsub("[%%|\031\t\r\n]", function(char)
                return string.format("%%%02X", char:byte())
            end)
        end
        local variants = {}
        if literal then variants[1] = text else M.Search.Text.AddSearchText(variants, text) end
        for i = 1, #variants do
            local normalized = M.Search.Text.NormalizeSearchText(variants[i])
            if limit then normalized = M.Search.Text.Utf8BytePrefix(normalized, limit) end
            if normalized ~= "" and not seen[normalized] then
                seen[normalized] = true
                parts[#parts + 1] = normalized
            end
        end
    end
    local function Value(item)
        if type(item) == "table" then
            -- Locale choices have stable searchable IDs; provider bootstrapping
            -- must not replace the existing index vocabulary with display names.
            if record.settingKey == "general.menuLocale" and item.value ~= "auto" then
                Add(item.value)
            else
                Add(item.text or item.label or item.name or item.title or item.value or item.key)
            end
            Add(item.tooltip)
            Add(item.desc or item.description)
        else
            Add(item)
        end
    end
    -- Internal context has no locale key. Keep only vocabulary absent from the
    -- baked label/identity; repeating those words per control bloats the blob.
    local contextBase = " " .. M.Search.Text.NormalizeSearchText(table.concat({
        record.label or "", record.controlPath or "", record.settingKey or "",
    }, " ")) .. " "
    local function Context(value)
        local words = {}
        local text = M.Search.Text.NormalizeSearchText(M.Search.Text.ControlContext(value))
        for word in text:gmatch("%S+") do
            if not contextBase:find(" " .. word .. " ", 1, true) then
                words[#words + 1] = word
                contextBase = contextBase .. word .. " "
            end
        end
        Add(table.concat(words, " "), nil, true)
    end
    Context(record.exactSectionId or record.sectionId)
    Context(record.settingKey)
    local values = meta.values or (widget and widget.values)
    if type(values) == "function" then values = values() end
    if type(values) == "table" then
        for i = 1, #values do Value(values[i]) end
        local keys = {}
        for key in pairs(values) do
            if type(key) ~= "number" or key < 1 or key > #values then keys[#keys + 1] = key end
        end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for i = 1, #keys do
            Add(keys[i])
            Value(values[keys[i]])
        end
    end
    if type(meta.keywords) == "table" then
        for i = 1, #meta.keywords do Add(meta.keywords[i]) end
    elseif type(meta.keywords) == "string" then
        Add(meta.keywords)
    end
    if record.editorAliases then
        local aliases = {}
        for alias in pairs(record.editorAliases) do aliases[#aliases + 1] = alias end
        table.sort(aliases)
        for _, alias in ipairs(aliases) do Add(alias) end
    end
    Add(meta.help or meta.description or record.help)
    if widget then
        Add(widget._msuf2SearchTooltipTitle, 96)
        Add(widget._msuf2SearchTooltipBody, 320)
    end
    return table.concat(parts, " ") .. "\031" .. table.concat(localized, "\031")
end

--- Called from inside the crosswalk harness, where every page has been built with the
--- real product builders and the real search text utilities are loaded. Returns this
--- flavor's encoded rows; the caller merges and writes them.
local function JoinedTerms(first, second, separator)
    if not first or first == "" or first == second then return second or "" end
    if not second or second == "" then return first end
    local seen, terms = {}, {}
    for _, list in ipairs({ first, second }) do
        for term in list:gmatch("[^" .. separator .. "]+") do
            if not seen[term] then terms[#terms + 1], seen[term] = term, true end
        end
    end
    table.sort(terms)
    return table.concat(terms, separator)
end

local nativeEditorRecords
local function MergedMetadata(old, new)
    if not old or old == "" then return new end
    local oldParts, oldLocalized = old:match("^([^\031]*)\031?(.*)$")
    local newParts, newLocalized = new:match("^([^\031]*)\031?(.*)$")
    -- Keep the old text whole: phrases such as "bottom right" are matched across words.
    local seen, words = {}, { oldParts }
    for word in oldParts:gmatch("%S+") do seen[word] = true end
    for word in newParts:gmatch("%S+") do
        if not seen[word] then seen[word], words[#words + 1] = true, word end
    end
    local localized = JoinedTerms(oldLocalized, newLocalized, "\031")
    return table.concat(words, " ") .. "\031" .. localized
end

local function Collect(M, Catalog, buildFailures)
    local Normalize = M.Search and M.Search.Text and M.Search.Text.NormalizeSearchText
    if type(Normalize) ~= "function" then Fail("NormalizeSearchText did not load") end

    -- Where a record came from decides which client wins a shared row below: only the
    -- runtime catalog knows the collapsible section a control actually sits in, so a
    -- client that builds the page beats one that exposes only a workspace view.
    local sources, origin, built, metadata = {}, {}, {}, {}
    local function BuiltKey(record)
        return tostring(record.pageKey or "") .. "\031" .. tostring(record.controlId or "")
    end
    for _, record in ipairs(Catalog.GetRecords()) do
        record.exactSectionId, record.exactTargetKinds, record.exactTargetContracts, record.sectionTitle =
            RuntimeExactContract(M, Catalog, record)
        sources[#sources + 1] = record
        metadata[record] = SearchMetadata(M, Catalog, record)
        origin[record] = ORIGIN_RUNTIME
        built[BuiltKey(record)] = record
    end
    -- A workspace view's controls carry no exact section: one identity serves every
    -- Custom container, so the collapsible that holds it differs per view, and search
    -- routes these rows through the menu selection metadata.
    local views = VisitWorkspaceStates(M, function()
        for _, record in ipairs(Catalog.GetRecords()) do
            local key = BuiltKey(record)
            if not built[key] then
                record.exactSectionId, record.exactTargetKinds, record.exactTargetContracts = RuntimeExactContract(M, Catalog, record)
                built[key] = record
                sources[#sources + 1] = record
                metadata[record] = SearchMetadata(M, Catalog, record)
                origin[record] = ORIGIN_STATE
            end
        end
    end)
    for _, failure in ipairs(buildFailures or {}) do
        Fail(string.format("page %s did not build: %s", tostring(failure.key), tostring(failure.error)))
    end
    io.stderr:write(string.format("search static index: %d workspace views built from current menu controls\n", views))

    for _, record in ipairs(nativeEditorRecords or {}) do
        -- A class absent on this client has no native drag row. Use the same
        -- class names as the page builder for the editor-only entries too.
        local token = record.controlId:match("^menu2%.gf_layout%.group%.sorting%.class_priority%.row%.(%a+)$")
        if token then record.label = assert(LOCALIZED_CLASS_NAMES_MALE[token:upper()], token) end
        local current = built[BuiltKey(record)]
        if current then
            if record.settingKey == "general.anchorToCooldown" and record.fromEditor then current.nativeAnchor = true end
            -- The editor row is what the player reads; the built page's older caption stays a search word.
            local relabel = record.fromEditor and type(record.label) == "string" and record.label ~= ""
                and record.label ~= current.label
            if record.help or record.editorAliases or relabel then
                current.editorAliases = record.editorAliases or current.editorAliases
                if relabel then
                    current.editorAliases = current.editorAliases or {}
                    current.editorAliases[current.label] = true
                    current.label = record.label
                end
                current.help = record.help or current.help
                -- Add the new words to what was read while the page's widget was built (its choices, its
                -- tooltip); the widget may be gone by now, so a fresh read alone would lose them.
                metadata[current] = MergedMetadata(metadata[current], SearchMetadata(M, Catalog, current))
            end
            if record.settingKey and current.settingKey and current.settingKey ~= ""
                and current.settingKey ~= record.settingKey and record.owners[record.settingKey] and not record.preparedKeys[record.settingKey] then
                record.exactTargetKinds = JoinedTerms(record.exactTargetKinds, "editorScope", ",")
                record.exactTargetContracts = JoinedTerms(record.exactTargetContracts,
                    "editorScope=" .. record.owners[record.settingKey] .. "=" .. record.settingKey, "|")
            end
            if record.exactTargetContracts ~= "" then
                current.exactTargetContracts = JoinedTerms(current.exactTargetContracts, record.exactTargetContracts, "|")
                current.exactTargetKinds = JoinedTerms(current.exactTargetKinds, record.exactTargetKinds, ",")
            end
            if not current.settingKey or current.settingKey == "" then current.settingKey = record.settingKey end
            -- A control the editor offers is a setting there, even where its old page called it page chrome.
            if record.fromEditor then current.editorHint, current.searchIndexed = record.editorHint, true end
        else
            record.nativeAnchor = record.settingKey == "general.anchorToCooldown" and record.fromEditor
            sources[#sources + 1] = record
            metadata[record] = SearchMetadata(M, Catalog, record)
            origin[record] = ORIGIN_RUNTIME
        end
    end
    -- IDs, breadcrumbs and saved keys often repeat the entire page or label. Keep complete
    -- phrases once, so large translated descriptions fit the same cold-index heap budget.
    local function BaseText(...)
        local text = " "
        for i = 1, select("#", ...) do
            local phrase = Normalize((select(i, ...)))
            if phrase ~= "" and not text:find(" " .. phrase .. " ", 1, true) then text = text .. phrase .. " " end
        end
        return text:sub(2, -2)
    end
    local rows, seen = {}, {}
    for _, record in ipairs(sources) do
        local hasExactTarget = tostring(record.exactTargetKinds or "") ~= ""
            and tostring(record.exactTargetContracts or "") ~= ""
        if INDEXED_CLASSIFICATIONS[tostring(record.classification or "")] or record.searchIndexed == true or hasExactTarget then
            local pageKey = tostring(record.pageKey or "")
            local label = tostring(record.label or "")
            if pageKey ~= "" and pageKey ~= "search" and label ~= ""
                and (record.settingKey == "general.kickReadyShowNameplates"
                    or record.settingKey == "general.anchorToCooldown" and record.nativeAnchor
                    or M.SupportsSearchTarget(pageKey, record.settingKey, record.searchPrepareKind, record.searchPrepareValue)) then
                local controlPath = tostring(record.controlPath or "")
                local settingKey = tostring(record.settingKey or "")
                local actionKey = tostring(record.actionKey or "")
                local kind = tostring(record.kind or "control")
                -- The place is what the player reads above the control; words of an internal path are only a fallback.
                local hint = record.editorHint or record.sectionTitle or HintFromControlPath(controlPath, pageKey)
                if pageKey == "gf_layout" and record.exactSectionId == "scaling" then
                    local tab = tostring(record.exactTargetContracts or ""):match("groupSizingTab=([^=|]+)=")
                    local tabLabel = ({ general = "General", tier10 = "1-10 players", tier20 = "11-20 players",
                        tier25 = "21-25 players", tier40 = "26+ players" })[tab]
                    hint = tabLabel and ("Size & Scaling > " .. tabLabel) or "Size & Scaling"
                end
                local labelNorm = Normalize(label)
                if labelNorm ~= "" then
                    local identity = SearchRouteIdentity(record, pageKey, labelNorm, kind, hint)
                    if not seen[identity] then
                        seen[identity] = true
                        rows[#rows + 1] = {
                            origin[record], pageKey, label, kind, settingKey, actionKey, hint,
                            labelNorm, identity,
                            tostring(record.exactSectionId or ""), tostring(record.exactTargetKinds or ""),
                            tostring(record.exactTargetContracts or ""),
                            BaseText(controlPath, hint, label, pageKey, kind, settingKey, actionKey) .. "|" .. metadata[record],
                        }
                    end
                end
            end
        end
    end

    local lines = {}
    for index = 1, #rows do
        local row = rows[index]
        for field = 1, #row do
            if row[field]:find("[\t\n\r]") then
                Fail("field " .. field .. " of '" .. row[3] .. "' contains a separator character")
            end
        end
        lines[index] = table.concat(row, "\t")
    end
    return lines
end

--- One sorted, de-duplicated file out of one or more client runs. Each collected line
--- carries its origin in field 1 and its search identity in field 9. Clients that share
--- an index file can answer the same identity differently: a client that builds a
--- control only in a workspace view knows no collapsible section for it, a client that
--- builds a different view, and WoW Forever's pet frame
--- adds a pet-happiness exact target Midnight has no subcategory for. The higher origin
--- rank therefore wins, two rows of one rank are resolved in matrix order, and every
--- unresolved disagreement is named on stderr instead of being silent. Sorting the
--- encoded lines is the field order of the first eleven columns: the separator is lower
--- than every character a field may contain.
-- Shared selector widgets expose different choices on each client. Preserve the
-- union of their proven runtime contracts when all other row fields agree.
local function MergeMetadata(first, second)
    local a, rawA = first:match("^(.-)\031(.*)$")
    local b, rawB = second:match("^(.-)\031(.*)$")
    a, b = a or first, b or second
    if b ~= "" and not a:find(b, 1, true) then a = a == "" and b or (a .. " " .. b) end
    local keys, seen = {}, {}
    for _, raw in ipairs({ rawA or "", rawB or "" }) do
        for key in raw:gmatch("[^\031]+") do
            if not seen[key] then seen[key] = true; keys[#keys + 1] = key end
        end
    end
    return a .. "\031" .. table.concat(keys, "\031")
end

local function MergeSelectorContracts(first, second, keepDisplay)
    local a, b = {}, {}
    for field in (first .. "\t"):gmatch("(.-)\t") do a[#a + 1] = field end
    for field in (second .. "\t"):gmatch("(.-)\t") do b[#b + 1] = field end
    if #a ~= 12 or #b ~= 12 then return nil end
    for i = 1, 12 do
        if not keepDisplay and i ~= 10 and i ~= 11 and i ~= 12 and a[i] ~= b[i] then return nil end
    end
    local baseA, extraA = a[12]:match("^(.-)|(.*)$")
    local baseB, extraB = b[12]:match("^(.-)|(.*)$")
    if not keepDisplay and baseA ~= baseB then return nil end
    a[12] = baseA .. "|" .. MergeMetadata(extraA, extraB)
    for _, column in ipairs({ 10, 11 }) do
        local separator = column == 10 and "," or "|"
        local values, seen = {}, {}
        for _, source in ipairs({ a[column], b[column] }) do
            for value in source:gmatch("[^" .. separator .. "]+") do
                if not seen[value] then seen[value] = true; values[#values + 1] = value end
            end
        end
        table.sort(values)
        a[column] = table.concat(values, separator)
    end
    return table.concat(a, "\t")
end

local function Render(lines, membership)
    local byIdentity, order, conflicts = {}, {}, 0
    for _, line in ipairs(lines) do
        local origin, rest = line:match("^([^\t]*)\t(.*)$")
        if not ORIGIN_RANK[origin] then
            Fail("row carries no origin: " .. line:sub(1, 120))
        end
        local identity = select(8, rest:match("^(.-)\t(.-)\t(.-)\t(.-)\t(.-)\t(.-)\t(.-)\t(.-)\t"))
        if not identity then Fail("row is not a 12-field record: " .. line:sub(1, 120)) end
        local previous = byIdentity[identity]
        if previous == nil then
            byIdentity[identity] = { origin = origin, line = rest, metadata = rest:match("|([^|]*)$") or "" }
            order[#order + 1] = identity
        elseif previous.line ~= rest then
            local extra = rest:match("|([^|]*)$") or ""
            previous.metadata = MergeMetadata(previous.metadata, extra)
            if ORIGIN_RANK[origin] > ORIGIN_RANK[previous.origin] then
                previous.origin, previous.line = origin, MergeSelectorContracts(rest, previous.line, true)
            elseif previous.origin == origin then
                local merged = MergeSelectorContracts(previous.line, rest)
                if merged then
                    previous.line = merged
                else
                    previous.line = MergeSelectorContracts(previous.line, rest, true)
                    conflicts = conflicts + 1
                    local page, label = rest:match("^([^\t]*)\t([^\t]*)\t")
                    io.stderr:write(string.format(
                        "search static index: clients disagree about %s / %s; keeping the first client's row\n",
                        tostring(page), tostring(label)))
                end
            else
                previous.line = MergeSelectorContracts(previous.line, rest, true)
            end
        end
    end
    if conflicts > 0 then
        io.stderr:write(string.format("search static index: %d identity conflicts resolved in matrix order\n",
            conflicts))
    end
    local unique = {}
    for _, identity in ipairs(order) do
        local row = byIdentity[identity]
        unique[#unique + 1] = row.line:match("^(.*)|[^|]*$") .. "|" .. row.metadata
    end
    table.sort(unique)
    -- Repeated context is stored once; decoded rows keep their original fields.
    local contextRows, contextIds, masks = {}, {}, {}
    local contextColumns = { 1, 2, 3, 6, 7, 9, 10, 11 }
    local function ContextId(value)
        local id = contextIds[value]
        if not id then id = #contextRows + 1; contextRows[id], contextIds[value] = value, id end
        return id
    end
    for i, row in ipairs(unique) do
        local fields = {}
        for field in (row .. "\t"):gmatch("(.-)\t") do fields[#fields + 1] = field end
        for _, column in ipairs(contextColumns) do
            local value = fields[column]
            if value ~= "" then
                fields[column] = "@" .. ContextId(value)
            end
        end
        local identity, at, edge = fields[8], 1, 0
        masks[i] = string.char(96 + assert(membership[identity], "missing client membership"))
        for _ = 1, 4 do
            local _, last = identity:find("%2E", at, true)
            if not last then break end
            edge, at = last, last + 1
        end
        if edge == 0 then edge = #identity end
        fields[8] = "@" .. ContextId(identity:sub(1, edge)) .. ":" .. identity:sub(edge + 1)
        local base, metadata = assert(fields[12]:match("^(.-)|(.*)$"))
        local words = {}
        for word in base:gmatch("%S+") do words[#words + 1] = ContextId(word) end
        fields[12] = "@" .. table.concat(words, ",") .. "|" .. metadata
        unique[i] = table.concat(fields, "\t")
    end
    local localeKeys, localeIds = {}, {}
    for i, row in ipairs(unique) do
        -- Identities themselves use the separator: metadata follows the final
        -- pipe (raw key pipes are percent-escaped).
        local base, raw = row:match("^(.*|[^|\031]*)\031(.*)$")
        if raw then
            local ids = {}
            for key in raw:gmatch("[^\031]+") do
                local id = localeIds[key]
                if not id then id = #localeKeys + 1; localeKeys[id], localeIds[key] = key, id end
                ids[#ids + 1] = id
            end
            unique[i] = base .. "\031" .. table.concat(ids, ",")
        end
    end
    local metadataRows, metadataIds = {}, {}
    for i, row in ipairs(unique) do
        local base, metadata = row:match("^(.*)|(.*)$")
        local id = metadataIds[metadata]
        if not id then id = #metadataRows + 1; metadataRows[id], metadataIds[metadata] = metadata, id end
        unique[i] = base .. "|@" .. id
    end
    local metadataBlob = table.concat(metadataRows, "\n")
    local localeBlob = table.concat(localeKeys, "\n")
    local contextBlob = table.concat(contextRows, "\n")
    local blob = table.concat(unique, "\n")
    if blob:find("]==]", 1, true) or localeBlob:find("]==]", 1, true) or metadataBlob:find("]==]", 1, true)
        or contextBlob:find("]==]", 1, true) then Fail("blob would terminate its own long string") end

    return #unique, table.concat({
        "-- Generated by .github/scripts/search_static_index_project.lua. Do not edit by hand.\n",
        "--\n",
        "-- Complete Menu2 control inventory for search. One string constant, so login\n",
        "-- pays only the parse of a literal; it is split into records the first time a\n",
        "-- player searches; dense columns and row/page IDs are released on menu close.\n",
        "-- Columns: pageKey, label, kind, settingKey, actionKey, hint, labelNorm, searchIdentity, exactSectionId, exactTargetKinds, exactTargetContracts, haystack (base + pipe + metadataNorm)\n",
        "local _, MSUF = ...\n",
        "MSUF = MSUF or _G.MSUF_NS or {}\n",
        "local M = MSUF.MSUF2 or {}\n",
        "MSUF.MSUF2 = M\n",
        "local Search = M.Search or {}\n",
        "M.Search = Search\n",
        "Search.StaticIndexSourceSha256 = \"" .. SOURCE_SHA256 .. "\"\n",
        "Search.StaticIndexRecordCount = " .. tostring(#unique) .. "\n",
        "Search.StaticIndexClientMasks = \"" .. table.concat(masks) .. "\"\n",
        "Search.StaticIndexContextBlob = [==[" .. contextBlob .. "]==]\n",
        "Search.StaticIndexLocaleKeys = [==[" .. localeBlob .. "]==]\n",
        "Search.StaticIndexMetadataBlob = [==[" .. metadataBlob .. "]==]\n",
        "Search.StaticIndexBlob = [==[\n",
        blob,
        "\n]==]\n",
    })
end

--- Builds one flavor in this process. The crosswalk harness registers pages and
--- catalog records into process-wide state, so it can only run once; a file that
--- covers several flavors is assembled from one child process per flavor below.
local function BuildFlavor(target)
    -- WoW Forever reads the Mainline TOCs, so every manifest follows the matrix row,
    -- not the build target name.
    local suffix = (TargetRow(target)).Suffix
    nativeEditorRecords = assert(loadfile("tools/menu_native_search_records.lua"))()(target)
    local collected
    _G.__MSUF_EmitSearchStaticIndex = function(M, Catalog, buildFailures)
        collected = Collect(M, Catalog, buildFailures)
    end
    local client = InstallClientFacts(target)
    _G.__MSUF_MENU2_XML_MANIFEST = Menu2Manifests(suffix)

    local harness = "local NativeLoadfile = loadfile\n" .. Read(HARNESS_PATH)
    local profileHook = 'local M = assert(MSUF.MSUF2, "WoW stubs did not create MSUF2")'
    local profileAt = harness:find(profileHook, 1, true)
    if not profileAt then Fail("profile data bootstrap hook moved") end
    local profileBootstrap = [[
MSUF.LOCALE = "enUS"
local charKeySource = require("msuf_source_slice").Function(
    Read("MidnightSimpleUnitFrames/State/MSUF_Profiles.lua"),
    "function MSUF.PublicGlobals.MSUF_GetCharKey", "State/MSUF_Profiles.lua")
assert(loadstring("local MSUF = _G.MSUF_NS\n" .. charKeySource))()
_G.MSUF_GetCharKey = MSUF.PublicGlobals.MSUF_GetCharKey
]]
    for _, name in ipairs({"ProfileFields", "ProfileVariants", "ProfileVariantEditor", "ProfileSync"}) do
        local path = "MidnightSimpleUnitFrames/State/MSUF_" .. name .. ".lua"
        profileBootstrap = profileBootstrap .. 'assert(loadfile("' .. path .. '"))("MidnightSimpleUnitFrames", MSUF)\n'
    end
    profileBootstrap = profileBootstrap
        .. 'assert(loadfile("MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_PortraitDetails.lua"))("MidnightSimpleUnitFrames", MSUF)\n'
    harness = harness:sub(1, profileAt + #profileHook - 1) .. profileBootstrap .. harness:sub(profileAt + #profileHook)
    -- The appearance hook is a direct TOC Lua entry before the XML manifests.
    -- Load it into the same namespace before tokens, just as Options does in game.
    local hookAt = harness:find(HARNESS_MANIFEST_HOOK, 1, true)
    if hookAt then
        harness = harness:sub(1, hookAt - 1)
            .. [=[
assert(loadfile("MidnightSimpleUnitFrames/Locales/MSUF_Localization.lua"))("MidnightSimpleUnitFrames", MSUF)
-- The shared partial loader still recognizes the old facade as the numeric
-- helper owner. Bind the moved provider before loading its actual shard.
local scrollSource = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Theme_Scroll.lua")
local accessibleSource = require("msuf_source_slice").Function(scrollSource, "local function AccessibleNumber", "Theme_Scroll")
M.AccessibleNumber = assert(loadstring(accessibleSource .. "\nreturn AccessibleNumber"))()
local scenesSource = Read("MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Preview_Scenes.lua")
local animationSource = require("msuf_source_slice").Function(scenesSource, "function H.CreateAnimationStarter", "Preview_Scenes")
M.PreviewHelpers = M.PreviewHelpers or {}
assert(loadstring("local H = ...\n" .. animationSource))(M.PreviewHelpers)
-- Its preview dependencies are already loaded by the complete Options graph.
-- The partial fixture instead unconditionally rebinds an obsolete facade owner.
local FixtureLoadfile = loadfile
loadfile = function(path, ...)
    if path:gsub("\\", "/"):find("/Preview/", 1, true)
        and Read(path):find("PreviewHelpers.ExactPreviewDelta", 1, true) then
        return NativeLoadfile(path, ...)
    end
    return FixtureLoadfile(path, ...)
end
-- The catalog harness loads only a subset of core. Install the actual runtime
-- painter used by Gameplay's page rather than a second geometry implementation.
assert(loadfile("MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_GameplayHelpers.lua"))("MidnightSimpleUnitFrames", MSUF)
local painterSource = require("msuf_source_slice").Function(
    Read("MidnightSimpleUnitFrames/Features/Gameplay/MSUF_Feature_GameplayRuntime.lua"),
    "function GameplayHelpers.PaintCrosshairGeometry", "GameplayRuntime")
assert(loadstring("local GameplayHelpers = _G.MSUF_NS.Gameplay\nlocal Clamp = GameplayHelpers.Clamp\n" .. painterSource))()
]=]
            .. 'assert(loadfile("MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Theme_Forever.lua"))("MidnightSimpleUnitFrames", MSUF)\n'
            .. harness:sub(hookAt)
    end
    local cut = harness:find(HARNESS_CUT, 1, true)
    if not cut then Fail(HARNESS_PATH .. ": bootstrap boundary marker moved") end
    if not harness:find(HARNESS_MANIFEST_HOOK, 1, true) then
        Fail(HARNESS_PATH .. ": the Menu2 manifest hook moved; the flavor list is no longer honored")
    end
    local failuresAt = harness:find(HARNESS_FAILURES_LOCAL, 1, true)
    if not failuresAt or failuresAt > cut then
        Fail(HARNESS_PATH .. ": the page build failure list moved; unbuilt pages could no longer be told apart")
    end
    local chunk, err = loadstring(
        harness:sub(1, cut) .. "\n__MSUF_EmitSearchStaticIndex(M, Catalog, pageBuildFailures)\n", "@" .. HARNESS_PATH)
    if not chunk then Fail(HARNESS_PATH .. ": " .. tostring(err)) end
    local ok, result = pcall(chunk)
    if not ok then Fail("harness failed for " .. target .. ": " .. tostring(result)) end
    if type(collected) ~= "table" then Fail("harness produced no rows for " .. target) end
    io.stderr:write(string.format("search static index: %s (%s, interface %s) built %d rows\n",
        target, client.Family, tostring(client.Interface), #collected))
    return collected
end

--- Runs this script again for one flavor and reads its rows back. The child prints a
--- terminator, so a child that died mid-run can never be mistaken for a short index.
local function BuildFlavorInChild(suffix)
    local interpreter, script = arg[-1], arg[0]
    if type(interpreter) ~= "string" or type(script) ~= "string" then
        Fail("cannot re-invoke this script: the interpreter or script path is unknown")
    end
    local command = string.format('"%s" "%s" --flavor %s %s', interpreter, script, suffix, ROWS_ONLY_FLAG)
    if package.config:sub(1, 1) == "\\" then
        -- Numeric status tests ignore an inherited ERRORLEVEL variable. The
        -- outer quote pair protects literal paths through the one CMD parse.
        local failure = 'echo ' .. CHILD_EXIT_PREFIX .. '1'
        local success = 'echo ' .. CHILD_EXIT_PREFIX .. '0'
        local status = ' & if errorlevel 1 (' .. failure .. ') else if errorlevel 0 (' .. success .. ') else (' .. failure .. ')'
        command = '"' .. command .. status .. '"'
    else
        command = command .. '; printf "\\n' .. CHILD_EXIT_PREFIX .. '%s\\n" "$?"'
    end
    local pipe, err = io.popen(command, "r")
    if not pipe then Fail("could not start the " .. suffix .. " child run: " .. tostring(err)) end
    local lines, terminated, childExit = {}, false, nil
    for line in pipe:lines() do
        line = line:gsub("\r$", "")
        if line:sub(1, #CHILD_EXIT_PREFIX) == CHILD_EXIT_PREFIX then
            childExit = tonumber(line:sub(#CHILD_EXIT_PREFIX + 1))
        elseif line == ROWS_TERMINATOR then
            terminated = true
        elseif line ~= "" then
            lines[#lines + 1] = line
        end
    end
    local closed, closeError = pipe:close()
    if not closed then
        Fail("the " .. suffix .. " child run failed: " .. tostring(closeError))
    end
    if not terminated then
        Fail("the " .. suffix .. " child run did not finish; rerun it directly to see its error")
    end
    if childExit ~= 0 then Fail("the " .. suffix .. " child exited " .. tostring(childExit)) end
    return lines
end

local function ReadFlavorRows(directory, flavor)
    local path = directory .. "/" .. flavor .. ".rows"
    local text = Read(path):gsub("\r\n", "\n")
    local trailer = "\n" .. ROWS_TERMINATOR .. "\n"
    if text:sub(-#trailer) ~= trailer then Fail(path .. ": missing flavor row terminator") end
    local lines = {}
    for line in text:sub(1, -#trailer):gmatch("[^\n]+") do
        lines[#lines + 1] = line
    end
    if #lines == 0 then Fail(path .. ": no flavor rows") end
    return lines
end

local rows = {}
if ROWS_ONLY then
    io.write(table.concat(BuildFlavor(FLAVOR), "\n"), "\n", ROWS_TERMINATOR, "\n")
    return
end
local rowsDirectory = ArgumentValue("--merge-rows")
local membership = {}
local clientBits = { Mainline = 1, Forever = 2, Vanilla = 4, TBC = 8, Mists = 16 }
for _, target in ipairs(BUILD_FLAVORS) do
    local flavorRows = rowsDirectory and ReadFlavorRows(rowsDirectory, target) or BuildFlavorInChild(target)
    local seen = {}
    for _, line in ipairs(flavorRows) do
        rows[#rows + 1] = line
        local identity = assert(line:match(("^[^\t]*\t" .. ("[^\t]*\t"):rep(7)) .. "([^\t]+)"))
        if not seen[identity] then
            membership[identity], seen[identity] = (membership[identity] or 0) + clientBits[target], true
        end
    end
    -- Only encoded rows survive a client; release the child pipe/merge temporaries.
    collectgarbage("collect")
end

local count, text = Render(rows, membership)
local toStdout, checkOnly = false, false
for i = 1, #(arg or {}) do
    if arg[i] == "--stdout" then toStdout = true end
    if arg[i] == "--check" then checkOnly = true end
end
if checkOnly and toStdout then Fail("--check and --stdout are mutually exclusive") end
if checkOnly then
    local current = Read(OUTPUT_PATH):gsub("\r\n", "\n")
    if current ~= text then Fail(OUTPUT_PATH .. ": stale generated rows; regenerate this client family") end
elseif toStdout then
    io.write(text)
else
    local handle, err = io.open(OUTPUT_PATH, "wb")
    if not handle then Fail(OUTPUT_PATH .. ": " .. tostring(err)) end
    handle:write((text:gsub("\n", "\r\n")))
    handle:close()
end
io.stderr:write(string.format("search static index: %d records from %s, %.0f KB -> %s\n",
    count, table.concat(BUILD_FLAVORS, "+"), #text / 1024, checkOnly and "check passed" or (toStdout and "stdout" or OUTPUT_PATH)))
