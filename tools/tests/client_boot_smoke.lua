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

-- Exercise both destinations of every built-in pack. A newly added identity
-- must not erase a Suite translation, and every wording override must survive.
local function CheckLivePack(lang, loader, full)
    local staged, live = {}, {}
    local english = lang == "enUS" or lang == "enGB"
    for key in pairs(full) do live[key] = "Suite sentinel" end
    loader(staged, live)
    for key, value in pairs(full) do
        if key == value then
            local valid = (english and staged[key] == nil) or (not english and staged[key] == key)
            Check(live[key] == "Suite sentinel" and valid,
                lang .. " misplaced verbatim entry: " .. key)
        else
            Check((staged[key] or live[key]) == value, lang .. " lost wording override: " .. key)
        end
    end
end

local localeWarning = "The menu language %s could not be loaded, so MSUF uses %s. Turn on \"Midnight Simple Unit Frames - Locales\" in the AddOns list, then type /reload outside combat."

-- A shifted field in a packed row must fail even when the loader still runs.
local function CheckRuntimeTranslations(supported)
    local folder = root .. "/MidnightSimpleUnitFrames/Locales/"
    local loaders, ns = {}, {}
    function ns.RegisterLocaleLoader(lang, loader) loaders[lang] = loader end
    assert(loadfile(folder .. "MSUF_CoreLocales.lua"))("MidnightSimpleUnitFrames", ns)
    local catalog, keys = {}, {}
    for lang, loader in pairs(loaders) do
        ns.L = {}
        loader()
        catalog[lang] = ns.L
        for key in pairs(ns.L) do keys[key] = true end
    end
    for lang in pairs(supported) do
        local active = catalog[lang]
        Check(active, "no runtime translations for " .. lang)
        if lang ~= "enUS" and lang ~= "enGB" then
            Check(active[localeWarning] and active[localeWarning] ~= localeWarning,
                lang .. " missing compact language pack warning")
        end
        local options, full = {}, {}
        local pack = assert(loadfile(folder .. lang .. ".lua"))
        setfenv(pack, setmetatable({ _G = { MSUF = {} } }, { __index = _G }))
        pack("MidnightSimpleUnitFrames_Options", options)
        options.clientLocaleLoader(full)
        CheckLivePack(lang, options.clientLocaleLoader, full)
        if lang == "enUS" or lang == "enGB" then
            local generated, env = {}, setmetatable({ _G = { MSUF = { LOCALE = lang } } }, { __index = _G })
            for _, name in ipairs({ "MSUF_EnglishMenu", "MSUF_EnglishTemplate" }) do
                local chunk = assert(loadfile(folder .. name .. ".lua"))
                setfenv(chunk, env)("MidnightSimpleUnitFrames_Options", generated)
            end
            CheckLivePack(lang, generated.clientLocaleLoader, full)
            for _, seed in ipairs({ false, true }) do
                local original, actual = {}, {}
                if seed then
                    for k in pairs(full) do original[k], actual[k] = "Suite", "Suite" end
                end
                options.clientLocaleLoader(original)
                generated.clientLocaleLoader(actual)
                for k, v in pairs(original) do Check(actual[k] == v, lang .. " changed fallback: " .. k) end
                for k in pairs(actual) do Check(original[k], lang .. " unexpected fallback: " .. k) end
            end
        end
        for key in pairs(keys) do
            local expected = full[key]
            if (lang == "enUS" or lang == "enGB") and expected == key then expected = nil end
            Check(active[key] == expected, lang .. " runtime translation mismatch for " .. key)
        end
    end
end

-- External loaders still receive just one table, even with a shared locale.
local function CheckExternalLoader()
    local ns = { ExportPublic = function() end }
    local init = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Locales/MSUF_Localization.lua"))
    local env = { GetLocale = function() return "deDE" end }
    env._G = env
    setfenv(init, setmetatable(env, { __index = _G }))
    init("MidnightSimpleUnitFrames", ns)
    ns.FinalizeLocale()
    local shared = ns.RegisterLocale("deDE")
    shared.DND = "Nicht stören"
    Check(ns.RegisterLocaleLoader("deDE", function(...)
        Check(select("#", ...) == 1, "external locale loader received extra arguments")
        local entries = ...
        entries.DND, entries.Search = "DND", "Suchen"
    end), "external locale loader rejected")
    Check(shared.DND == "Nicht stören" and shared.Search == "Suchen", "external locale merge changed")
end

-- An explicitly supplied namespace, even nil, must never borrow a later
-- global. A removed legacy alias must not reappear via its registry entry.
local function CheckDependencySources()
    local globals, legacy, owned = {}, {}, {}
    local ns = { Compat = { LegacyGlobals = legacy }, PublicGlobals = owned, ExportPublic = function() end }
    local provider = assert(loadfile(root .. "/MidnightSimpleUnitFrames/Kernel/MSUF_Require.lua"))
    setfenv(provider, setmetatable({ _G = globals }, { __index = _G }))
    provider("MidnightSimpleUnitFrames", ns)
    owned.Test, globals.Test = {}, {}
    local explicit = { Test = function() end }
    Check(ns.Require("Test") == globals.Test, "global precedence")
    Check(ns.Require("Test", nil, explicit) == explicit.Test, "explicit namespace precedence")
    Check(ns.Optional("Test", nil, nil) == nil and ns.Optional("Test", nil, false) == nil, "invalid namespace fell back")
    Check(not pcall(ns.Require, "Test", "boot", {}), "missing namespace entry fell back")
    globals.Test = false
    Check(ns.Optional("Test") == nil, "invalid global exposed the registry")
    globals.Test = nil
    Check(ns.Require("Test") == owned.Test, "missing registry fallback")
    legacy.Test = true
    Check(ns.Optional("Test") == nil, "cleared global alias resurrected")
end

-- Exercise a saved override before Options can supply menu translations.
do
    local w = World.New(root, flavor, { locale = "enUS" })
    local addon, companion = "MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Locales"
    local gameType = w.client.isForever and "camelot" or w.client.gameType
    local paths = World.Graph(root, World.CoreTOC(w.client.tocSuffix), "enUS", gameType)
    for _, path in ipairs(paths) do
        Check(not path:match("/Locales/%a%a%u%u%.lua$"), "full pack in Core: " .. path)
    end
    w:LoadGraph(addon, paths, w.core)
    local ns, env = w.core, w.env
    local L = ns.L
    env.MSUF_DB = { general = { menuLocale = "deDE" } }
    Check(ns.FinalizeLocale() == "deDE" and not w.localePaths, "saved locale loaded the companion at login")
    Check(L["Open MSUF"] ~= "Open MSUF" and L["EM_TOUR_DONE"] == "Fertig", "missing runtime translations")
    Check(env.BINDING_NAME_MSUF_TOGGLE_OPTIONS == L["Open MSUF"] and ns.Translate(ns.COMBAT_REFUSAL) ~= ns.COMBAT_REFUSAL,
        "binding or combat refusal not translated")
    Check(L["MSUF_AURA_TIMER_MINUTE_SUFFIX"] ~= "MSUF_AURA_TIMER_MINUTE_SUFFIX"
        and L["Continue"] ~= "Continue", "missing duration or shared Suite text")
    Check(rawget(L, "Search all settings") == nil and not ns.MenuSearchLocale, "menu data at login")
    local register, registrations = ns.RegisterLocaleLoader, 0
    ns.RegisterLocaleLoader = function(locale, loader, ...)
        Check(locale == "deDE", "inactive pack reached registration: " .. locale)
        registrations = registrations + 1
        return register(locale, loader, ...)
    end
    local load, calls = env.C_AddOns.LoadAddOn, 0
    env.C_AddOns.LoadAddOn = function(name)
        calls = calls + 1
        Check(name == companion and not ns.EnsureFullLocaleLoaded(), "recursive locale load")
        if calls == 1 then return false, "DISABLED" end
        return load(name)
    end
    w.widgets:SetCombat(true)
    Check(not ns.EnsureFullLocaleLoaded() and calls == 0, "loaded translations in combat")
    w.widgets:SetCombat(false)
    Check(not ns.EnsureFullLocaleLoaded() and ns.LocaleAddonLoadError == "DISABLED", "lost disabled reason")
    Check(L["EM_TOUR_DONE"] == "Fertig" and not ns.MenuSearchLocale, "failed load changed locale data")
    local shared = ns.RegisterLocale("deDE")
    shared.SuiteOnly, shared.DND = "Suite", "Nicht stören"
    w:LoadGraph(addon .. "_Options", World.Graph(root, World.OptionsTOC(w.client.tocSuffix), "enUS", gameType), w.options)
    Check(not w:FirstFailure(), w:FirstFailure() and w:FirstFailure().message)
    Check(ns.OptionsLODReady and w.localePaths and #w.localePaths == 12 and registrations == 1, "wrong companion load")
    Check(ns.FinalizeLocale() == "deDE" and ns.EnsureFullLocaleLoaded() and calls == 2, "locale loaded twice")
    Check(L == ns.L and L == ns.PublicGlobals.MSUF_L and L == ns.RegisterLocale("deDE")
        and L == ns.LocaleRegistry.deDE and L.SuiteOnly == "Suite", "locale table replaced or cleared")
    Check(L.DND == "Nicht stören", "identity entry erased a Suite translation")
    Check(L["Search all settings"] == "Global suchen" and not ns.LocaleAddonLoadError, "missing German menu")
    local search = ns.MSUF2.SearchData
    Check(search.SearchLanguage("deDE") == ns.MenuSearchLocale and ns.MenuSearchLocale.examples[4][1] == "Taschen"
        and not search.SearchLanguage("frFR"), "search did not follow the saved menu locale")
end

if flavor == "Forever" then
    local w = World.New(root, flavor, { locale = "ruRU" })
    w:LoadGraph("MidnightSimpleUnitFrames", World.Graph(root, World.CoreTOC(w.client.tocSuffix), "ruRU", "camelot"), w.core)
    Check(not w:FirstFailure() and w.core.FinalizeLocale() == "ruRU", "Russian keyboard setup")
    local edit = w.env.CreateFrame("EditBox", nil, w.env.UIParent)
    -- Observe one Insert at a time on the shared widget.
    edit.SetFocus, edit.Insert = edit.Show, edit.SetText
    function edit:GetCursorPosition() return #(self:GetText() or "") end
    local pad = w.core.PadNavigation
    pad.OpenKeyboard(edit)
    local function press(value)
        for _, key in ipairs(w.widgets.frames) do
            if key.padLayout and key:IsShown() and (key.padAction == value
                or (key.padValue and key.label:GetText() == value)) then
                edit:SetText("")
                key:GetScript("OnClick")(key)
                if key.padValue then
                    Check(edit:GetText() == value and not pad.Keyboard.shift, "wrong keyboard input " .. value)
                end
                return
            end
        end
        error("missing visible keyboard key " .. value)
    end
    for letter in ("абвгдеёжзийклмнопрстуфхцчшщъыьэюя"):gmatch("..") do press(letter) end
    for letter in ("АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ"):gmatch("..") do
        press("shift")
        press(letter)
    end
    press("layout:latin")
    press(".")
    press(",")
    press("layout:text")
    press("ь")
end

-- A saved English override needs only the live wording and search data.
-- Check both load orders and every value against the authoritative full pack.
for _, lang in ipairs({ "enUS", "enGB" }) do
    local w = World.New(root, flavor, { locale = "deDE" })
    local addon, suffix = "MidnightSimpleUnitFrames", w.client.tocSuffix
    local gameType = w.client.isForever and "camelot" or w.client.gameType
    w:LoadGraph(addon, World.Graph(root, World.CoreTOC(suffix), "deDE", gameType), w.core)
    local ns, calls = w.core, 0
    w.env.MSUF_DB = { general = { menuLocale = lang } }
    w.env.C_AddOns.LoadAddOn = function() calls = calls + 1 return false, "DISABLED" end
    if lang == "enUS" then
        ns.FinalizeLocale()
        local shared = ns.RegisterLocale(lang)
        shared.SuiteOnly, shared.Edit = "Suite", "Suite Edit"
    end
    w:LoadGraph(addon .. "_Options", World.Graph(root, World.OptionsTOC(suffix), "deDE", gameType), w.options)
    Check(not w:FirstFailure(), w:FirstFailure() and w:FirstFailure().message)
    ns.FinalizeLocale()
    Check(calls == 0 and ns.LocaleAddonLoaded and ns.LOCALE == lang, lang .. " requested the full companion")
    Check(not w.options.englishLocaleLoader and not w.options.clientLocaleLoader, "retained a menu loader")
    if lang == "enUS" then
        Check(ns.L.SuiteOnly == "Suite" and ns.L.Edit == "Suite Edit", "overwrote a Suite translation")
    else
        Check(ns.MenuSearchLocale and ns.MenuSearchLocale.locale == lang, "missing UK search examples")
    end
    local pack = assert(loadfile(root .. "/" .. addon .. "/Locales/" .. lang .. ".lua"))
    setfenv(pack, setmetatable({ _G = { MSUF = {} } }, { __index = _G }))
    local private, expected = {}, {}
    pack(addon .. "_Options", private)
    private.clientLocaleLoader(expected, {})
    for k, v in pairs(expected) do Check(ns.L[k] == v, lang .. " missing override: " .. k) end
end

-- The client language ships with Options even when the companion is disabled.
for _, case in ipairs({ { "deDE", "deDE" }, { "deDE", "frFR" }, { "enUS", "deDE", true } }) do
    local client, saved, shared = unpack(case)
    local w = World.New(root, flavor, { locale = client })
    local gameType = w.client.isForever and "camelot" or w.client.gameType
    local suffix, addon = w.client.tocSuffix, "MidnightSimpleUnitFrames"
    w:LoadGraph(addon, World.Graph(root, World.CoreTOC(suffix), client, gameType), w.core)
    w.env.MSUF_DB = { general = { menuLocale = saved } }
    local ns, calls, warned = w.core, 0, 0
    ns.FinalizeLocale()
    local L = ns.L
    if shared then ns.RegisterLocale(saved).SuiteOnly = "Suite" end
    local expected = ns.ChatLine("warn", localeWarning, ns.LOCALE_NAMES[saved], ns.LOCALE_NAMES[client])
    local translated = ns.Translate(localeWarning) ~= localeWarning
    w.env.C_AddOns.LoadAddOn = function() calls = calls + 1 return false, "DISABLED" end
    w:LoadGraph(addon .. "_Options", World.Graph(root, World.OptionsTOC(suffix), client, gameType), w.options)
    Check(not w:FirstFailure(), w:FirstFailure() and w:FirstFailure().message)
    Check(ns.OptionsLODReady and ns.LocaleAddonLoaded and ns.LOCALE == client
        and L == ns.L and L == ns.LocaleRegistry[client] and L["Search all settings"] ==
            (client == "deDE" and "Global suchen" or "Search all settings"), "client language missing with disabled companion")
    for _, line in ipairs(w.prints) do
        if line:find("Midnight Simple Unit Frames - Locales", 1, true) then
            warned = warned + 1
            Check(translated and line == expected, saved .. " missing translated language pack warning")
        end
    end
    Check(calls == (saved == client and 0 or 1) and warned == calls,
        "wrong companion request or fallback warning")
    Check(L.Edit == (client == "deDE" and "Bearbeiten" or "Edit") and L.Slot == (client == "deDE" and "Steckplatz" or "Slot"),
        "compact override leaked into the fallback menu")
    Check(w.env.BINDING_NAME_MSUF_TOGGLE_OPTIONS == (client == "deDE" and "MSUF öffnen" or "Open MSUF"),
        "fallback left the binding label in the old language")
    Check(not shared or L.SuiteOnly == "Suite", "fallback removed Suite-owned translations")
    local search = ns.MSUF2.SearchData
    local pack = search.SearchLanguage(client)
    Check((client == "deDE" and pack and pack.locale == client) or (client == "enUS" and not ns.MenuSearchLocale),
        "disabled companion left search in the saved language")
end

local world = World.New(root, flavor)
-- Exercise the shared build fixture. Forever also tests a newer display patch on the older shared TOC.
local patch = ({ Mainline = "12.2.0", Forever = "1.60.2", Vanilla = "1.15.9", TBC = "2.5.6", Mists = "5.5.4" })[flavor]
if flavor == "Forever" then
    world.env.GetBuildInfo = function() return patch, "00000", "2026-01-01", world.client.interface end
else
    Check(world.env.GetBuildInfo() == patch, flavor .. ": wrong simulated patch")
end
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
    local line = output[2]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    Check(#output == 3 and line == "Welcome to Patch " .. patch .. " - Check out the website https://msuf.dev",
        flavor .. ": wrong website greeting in " .. greeting)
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
    CheckDependencySources()
    CheckRuntimeTranslations(world.core.SUPPORTED_LOCALES)
    CheckExternalLoader()
    assert(loadfile(root .. "/tools/tests/runtime_media_fixture.lua"))().CheckRegistrations(root)
end

world.core.FinalizeLocale()
Check(world.core.LocaleAddonLoaded and not world.localePaths, "early Options load did not resolve the finalized language")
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

if flavor == "Mists" then
    local env, handlers = world.env, world.core.EventBus.handlers
    local arena = { enabled = true, showTrinket = false }
    env.MSUF_DB = { arena = arena }
    local instance = "none"
    env.IsInInstance = function() return instance ~= "none", instance end
    local refresh = world.core.Require("MSUF_ArenaTrinkets_RefreshLayout", "client_boot_smoke")
    local function enter(where)
        instance = where
        local event = handlers.PLAYER_ENTERING_WORLD
        event.list[event.index.MSUF_ARENA_TRINKET_WORLD].fn("PLAYER_ENTERING_WORLD")
    end
    local function listening()
        local event = handlers.COMBAT_LOG_EVENT_UNFILTERED
        return event and event.index.MSUF_ARENA_TRINKET_MISTS_LOG
    end
    refresh("arena")
    enter("arena")
    Check(not listening(), "Mists trinket log subscribed on entry with showTrinket off")
    arena.showTrinket = nil
    refresh("arena")
    Check(listening(), "Mists default trinket did not subscribe in arena")
    arena.enabled = false
    refresh("arena")
    Check(not listening(), "Mists trinket log stayed subscribed with arena frames off")
    arena.enabled = true
    refresh("arena")
    Check(listening(), "Mists trinket log did not resume with arena frames")
    arena.showTrinket = false
    refresh("arena")
    Check(not listening(), "Mists trinket log stayed subscribed after disabling trinkets")
    arena.showTrinket = true
    refresh("arena")
    Check(listening(), "Mists trinket log did not resume with trinkets")
    enter("none")
    Check(not listening(), "Mists trinket log stayed subscribed outside the arena")
end

-- Forever reuses the prompt and anchor arrays on every navigation poll.
if client.IsForever then
    local env, prompts = world.env, world.core.PadNavigation.Prompts
    env.InputIconTextureSetUtility = {}
    env.UIParent:SetSize(1920, 1080)
    env.UIParent.left, env.UIParent.bottom = 0, 0
    local window = env.CreateFrame("Frame", nil, env.UIParent)
    window:SetSize(900, 400)
    window.left, window.bottom = 300, 200
    local list, anchors = { "PAD1/PAD2", "Select", "PAD4", "Move" }, { window }
    local frameIndex = #world.widgets.frames + 1
    prompts.Show(list, anchors, false)
    local bar = assert(world.widgets.frames[frameIndex])
    Check(bar:IsShown() and bar:GetPoint() == "TOP", "missing prompt bar below window")
    local writes = {}
    local function Observe(region)
        for _, name in ipairs({ "SetText", "SetPoint", "ClearAllPoints", "SetColorTexture", "SetSize",
            "SetAtlas", "SetTexCoord", "Show", "Hide" }) do
            local method, original = name, region[name]
            region[name] = function(self, ...)
                writes[method] = self
                return original(self, ...)
            end
        end
    end
    Observe(bar)
    for _, region in ipairs({ bar:GetRegions() }) do Observe(region) end
    local function Idle()
        writes = {}
        for poll = 1, 4 do prompts.Show(list, anchors, false) end
        Check(not next(writes), "idle Forever prompts rewrote " .. tostring(next(writes)))
    end
    Idle()
    local fallbackWidth = bar:GetWidth()
    env.InputIconTextureSetUtility = { GetActiveInputIconButtonTextures = function(key) return { "test-" .. key } end }
    env.C_Texture = { GetAtlasInfo = function() return { width = 76, height = 75 } end }
    prompts.Show(list, anchors, false)
    local lastIcon, fullWidth = writes.SetAtlas, bar:GetWidth()
    Check(lastIcon and lastIcon:IsShown() and fullWidth > fallbackWidth, "controller icons did not replace text")
    Idle()
    local largeX = select(4, lastIcon:GetPoint())
    env.C_Texture.GetAtlasInfo = function() return { width = 24, height = 24 } end
    prompts.Show(list, anchors, false)
    Check(select(4, lastIcon:GetPoint()) == largeX + 5, "missed same-atlas layout change")
    Idle()
    window.bottom = 1
    prompts.Show(list, anchors, true)
    Check(bar:GetPoint() == "BOTTOM" and writes.SetColorTexture, "missed prompt placement or move mode")
    list[1], list[2], list[3], list[4] = "PAD1", "Close", nil, nil
    prompts.Show(list, anchors, false)
    Check(writes.SetText and not lastIcon:IsShown() and bar:GetWidth() < fullWidth, "stale shortened prompts")
    local label, width = writes.SetText, bar:GetWidth()
    label.stringWidth = label:GetStringWidth() + 8
    prompts.Show(list, anchors, false)
    Check(bar:GetWidth() == width + 8, "unchanged label ignored a font metric change")
    Idle()
    list[1], list[3], list[4] = "PAD1/PAD2", "PAD4", "Move"
    prompts.Show(list, anchors, false)
    Check(lastIcon:IsShown(), "reused prompt remained hidden")
    prompts.Hide()
    Check(not bar:IsShown(), "prompt bar remained visible")
    prompts.Show(list, anchors, false)
    Check(bar:IsShown() and bar:GetPoint() == "BOTTOM", "prompt bar did not reopen")
    Idle()
    prompts.Hide()
end

print(string.format("client_boot_smoke: ok (%s, %d core + %d Options Lua files, 0 chunk failures, %d reviewed unknown globals)",
    flavor, #world.corePaths, #world.optionsPaths, #world:UnknownGlobals()))
