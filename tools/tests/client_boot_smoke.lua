-- client_boot_smoke.lua <repoRoot> <flavor>
--
-- Boots one flavor's whole shipped load graph offline: every Lua file of its
-- core TOC and then of its Options TOC, in TOC order, into one namespace each,
-- inside the fake client of tools/tests/client_world.lua.
--
-- The bar is ZERO chunk failures. The graph ends in Kernel/MSUF_RuntimeContracts.lua,
-- the addon's own "did every provider load" check, so a clean run means every
-- file of that flavor ran to its last statement and the load contract held.
--
-- Second contract: the set of globals the harness does not model, read at load,
-- is diffed against tools/client-boot-globals.tsv. A file that starts reading a
-- global nobody reviewed fails here instead of silently taking a nil path in
-- the client. Every entry must describe the current source and client scope.
--
-- Flavors: one per tools/classic-client-matrix.tsv row, plus "Forever", which
-- runs the Mainline TOC with Blizzard_Game's camelot marker present.
--
-- Plain Lua 5.1 with the repo root as arg 1 -- not through the aura test
-- driver, which replaces loadfile and io.open.

local root = assert(arg and arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg and arg[2], "flavor required (a matrix Suffix or Forever)")
assert(rawget(_G, "MSUF_Auras3TestLoader") == nil,
    "client_boot_smoke loads the real TOC graph; run it with plain Lua 5.1, not auras3_test_driver.lua")

local World = assert(loadfile(root .. "/tools/tests/client_world.lua"),
    "client_boot_smoke: tools/tests/client_world.lua is missing")()

local function Check(condition, message)
    if not condition then error(message, 2) end
end

local known = {}
for _, name in ipairs((World.Flavors(root))) do known[name] = true end
Check(known[flavor] == true, "unknown flavor " .. flavor
    .. "; the matrix plus Forever covers: " .. table.concat((World.Flavors(root)), ", "))

local world = World.New(root, flavor)
-- The display patch can differ from the interface version, even on a shared TOC.
local patch = ({ Mainline = "12.2.0", Forever = "1.60.2", Vanilla = "1.15.9", TBC = "2.5.6", Mists = "5.5.4" })[flavor]
world.env.GetBuildInfo = function() return patch, "00000", "2026-01-01", world.client.interface end
world:Boot()

-- The client leaves out an addon as out of date when its TOC does not list the client's interface number.
do
    local major, minor, fix = patch:match("^(%d+)%.(%d+)%.(%d+)$")
    for _, addon in ipairs({ "MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Options", "MidnightSimpleUnitFrames_Locales" }) do
        local toc = addon .. "/" .. addon .. "_" .. world.client.tocSuffix .. ".toc"
        local file = assert(io.open(root .. "/" .. toc, "rb"))
        local listed = file:read("*a"):match("## Interface:([^\r\n]*)") .. ","
        file:close()
        for _, number in ipairs({ world.client.interface, major * 10000 + minor * 100 + fix }) do
            Check(listed:find(" " .. number .. ",", 1, true), toc .. " does not list interface " .. number)
        end
    end
end

-- Load -------------------------------------------------------------------
local failure = world:FirstFailure()
if failure ~= nil then
    local extra = ""
    if #world.failures > 1 then extra = " (" .. (#world.failures - 1) .. " further failure(s))" end
    error(flavor .. " load failed in " .. failure.file .. extra .. "\n        " .. failure.message, 0)
end
Check(world.core.OptionsLODReady == true, flavor .. ": Options readiness failed: " .. tostring(world.core.OptionsLODLoadError))
Check(#world.corePaths > 200 and #world.optionsPaths > 100,
    flavor .. " load graph is unexpectedly small: " .. #world.corePaths .. " core, "
        .. #world.optionsPaths .. " Options")

-- The fake client has to place the real client, or the run proved nothing.
local client = world.core.Client
Check(type(client) == "table", flavor .. ": Game/Shared/Initialize.lua built no MSUF.Client")
local expectedFamily = world.client.isClassic and "Classic" or "Mainline"
Check(client.Family == expectedFamily,
    flavor .. ": client family is " .. tostring(client.Family) .. ", expected " .. expectedFamily)
Check(client.IsForever == world.client.isForever,
    flavor .. ": IsForever is " .. tostring(client.IsForever))
Check(client.Flavor == (world.client.isForever and "Mainline" or flavor),
    flavor .. ": client flavor is " .. tostring(client.Flavor))
-- RuntimeContracts is the last core file; reaching it means the graph finished.
Check(world.loaded[#world.corePaths]:find("MSUF_RuntimeContracts%.lua$") ~= nil,
    flavor .. ": the core TOC no longer ends in Kernel/MSUF_RuntimeContracts.lua")

-- Exercise the exported greeting against the loaded client and its localized templates.
do
    local output = {}
    world.env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) output[#output + 1] = line end }
    world.core.PublicGlobals.MSUF_ShowWelcomeMessage()
    local greeting = table.concat(output, "\n")
    Check(greeting:find("Welcome to Patch " .. patch, 1, true), flavor .. ": wrong game patch in " .. greeting)
    Check(greeting:find("Thank you for using MSUF.", 1, true), flavor .. ": missing thanks")
    Check(greeting:find("/msuf", 1, true), flavor .. ": missing slash command")
    Check(not greeting:find("·", 1, true) and not greeting:find("•", 1, true), flavor .. ": unreadable separator")
end

-- Unknown globals --------------------------------------------------------
local baseline = World.GlobalsBaseline(root)
local live, unexpected = {}, {}
for _, name in ipairs(world:UnknownGlobals()) do
    live[name] = true
    local entry = baseline[name]
    if entry == nil then
        unexpected[#unexpected + 1] = name .. " (first read by " .. tostring(world.unknown[name]) .. ")"
    elseif not entry.all and not entry.flavors[flavor] then
        unexpected[#unexpected + 1] = name .. " (first read by " .. tostring(world.unknown[name])
            .. "; the baseline does not list " .. flavor .. " for it)"
    end
end
Check(#unexpected == 0, flavor .. " reads " .. #unexpected
    .. " global(s) at load that tools/client-boot-globals.tsv does not list."
    .. "\n  Either stop reading them or add a reviewed row:\n    " .. table.concat(unexpected, "\n    "))

local stale = {}
for name, entry in pairs(baseline) do
    if (entry.all or entry.flavors[flavor]) and not live[name] then stale[#stale + 1] = name end
end
table.sort(stale)
Check(#stale == 0, flavor .. ": tools/client-boot-globals.tsv lists " .. #stale
    .. " global(s) nothing reads at load any more; drop the row or narrow its Flavors:\n    "
    .. table.concat(stale, "\n    "))

if flavor == "Mainline" then
    assert(loadfile(root .. "/tools/tests/runtime_media_fixture.lua"))().CheckRegistrations(root)
end

world.core.FinalizeLocale()
-- Locale keys may retain legacy punctuation. Only the displayed values must be safe.
for key, value in pairs(world.core.L) do
    if type(value) == "string" then
        Check(not value:find("·", 1, true) and not value:find("•", 1, true), "unreadable separator in " .. key)
    end
end

-- A function a core file took before the menu was loaded is a forwarder for the
-- rest of the session. Most of these names never reach _G.
do
    local core, finalize = world.core, world.optionsPaths[#world.optionsPaths]
    Check(finalize:find("MSUF_OptionsLOD_Finalize%.lua$") ~= nil, flavor .. ": Finalize is not the last Options file")
    world.env.C_AddOns.IsAddOnLoaded = function() return true, true end
    for name, forwarder in pairs(core.OptionsLODGlobalStubs) do
        local real, first, second = core.PublicGlobals[name], nil, nil
        core.ExportPublic(name, function(a, b) first, second = a, b return name end)
        Check(forwarder("page", 2) == name and first == "page" and second == 2,
            flavor .. ": " .. name .. " held from before the menu load does not reach the menu")
        for label, unfinished in pairs({ forwarder = forwarder, missing = false }) do
            core.ExportPublic(name, unfinished or nil)
            Check(world:LoadFile(finalize, "MidnightSimpleUnitFrames_Options", world.options) and core.OptionsLODReady == nil,
                flavor .. ": the menu counts as ready with a " .. label .. " " .. name)
        end
        core.ExportPublic(name, real)
        Check(world:LoadFile(finalize, "MidnightSimpleUnitFrames_Options", world.options) and core.OptionsLODReady == true,
            flavor .. ": the menu is not ready with every entry point in place")
    end
end

print(string.format("client_boot_smoke: ok (%s, %d core + %d Options Lua files, 0 chunk failures, %d reviewed unknown globals)",
    flavor, #world.corePaths, #world.optionsPaths, #world:UnknownGlobals()))
