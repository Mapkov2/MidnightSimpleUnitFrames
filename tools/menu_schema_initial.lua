-- Real core/Options initial declaration projection, shared with release checks.
return function(root, flavor, directory)
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local capture = assert(loadfile(root .. "/tools/menu_schema_capture.lua"))()
if directory then capture.Stream(directory, flavor .. "-initial") end
capture.InitialObservation()
local watched = false
local mw = MenuWorld.Open(root, flavor, { clientScriptBindings = true,
    beforeOptions = function(world)
        local load = world.LoadFile
        function world:LoadFile(path, ...)
            local ok, message = load(self, path, ...)
            if ok and not watched and self.core.MSUF2 and self.core.MSUF2.ControlSchema then
                __MSUF_WatchSchema(self.core.MSUF2)
                watched = true
            end
            return ok, message
        end
    end })
local M = mw.M
-- Controls the editor serves from a spec take their projection from the spec (tools/menu_spec_records.lua).
local specRecords = assert(loadfile(root .. "/tools/menu_spec_records.lua"))()(M, function()
    return mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
end)
local pages = {}
for _, registry in ipairs({ M.pages, M.editorSources }) do
    for key in pairs(registry) do pages[#pages + 1] = key end
end
table.sort(pages)
-- The sections the shipped search index names for a page, decoded once.
local indexedSections
local function IndexedSections(key)
    if not indexedSections then
        local StaticIndex = M.Search.StaticIndex
        while not StaticIndex.Advance() do end
        indexedSections = {}
        for _, row in ipairs(StaticIndex.GetRecords()) do
            local page, section = StaticIndex.TargetField(row, "pageKey"), StaticIndex.TargetField(row, "sectionId")
            if page and section then
                local list = indexedSections[page] or {}
                indexedSections[page] = list
                if not list[section] then
                    list[section] = true
                    list[#list + 1] = section
                end
            end
        end
        for _, list in pairs(indexedSections) do table.sort(list) end
    end
    return indexedSections[key] or {}
end
local failures = {}
for _, key in ipairs(pages) do
    local ok, err = pcall(function()
        if M.editorSources[key] then
            if not M.scrollChild then assert(mw:Select("home")) end
            assert(M.BuildPageEntry(key, true), "source refused")
        else assert(mw:Select(key), "selection refused") end
        local entry = assert(M.cache[key], "selected page built no entry")
        -- A page that builds some sections on demand (a Swing Timers hand not selected) resolves every section the
        -- search index names for it, as an exact search does; the passes below build their content.
        local resolve = entry._msuf2ResolveMissingSection
        if resolve then
            for _, sectionId in ipairs(IndexedSections(key)) do
                if not (entry.sections and entry.sections[sectionId]) then resolve(sectionId) end
            end
        end
        -- Expanding one section may create more nested lazy sections; an open body
        -- deferred to a later frame (deferOpen) builds as an exact search builds it.
        for _ = 1, 3 do
            for _, section in pairs(entry.sections or {}) do
                local disclosure = section._msuf2CollapsibleEntry
                if disclosure then disclosure.SetOpenImmediate(true) end
                M.Widgets.EnsureSectionContent(section)
            end
            mw:RunTimers()
        end
        assert(not entry._msuf2BuildIncomplete, "page did not finish")
    end)
    if not ok then failures[#failures + 1] = key .. ": " .. tostring(err) end
end
assert(#pages > 20, "page registry unexpectedly small")
specRecords.Build()
capture.Start(M, M.RuntimeControlCatalog)
local projected = capture.Count()
return { world = mw, menu = M, pages = pages, failures = failures, count = projected, capture = capture, specRecords = specRecords }
end
