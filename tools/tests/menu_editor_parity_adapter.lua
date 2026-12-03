-- P1a replay seam. The P2 adapter will select the shipped editor's visible row.
local rowsByWorld = setmetatable({}, { __mode = "k" })

local function NativeControl(mw, case, cache)
    local M = mw.M
    if cache.page ~= case.page or cache.group ~= case.group then
        if case.group then M.SetMenuStateValue("gfScope", case.group) end
        if M.editorSources and M.editorSources[case.page] then
            assert(M.BuildPageEntry(case.page, true), "native declaration source is unavailable")
        else assert(mw:Select(case.page), "native declaration page is unavailable") end
        local entry = assert(M.cache[case.page], "legacy declaration did not build")
        for _ = 1, 3 do
            for _, section in pairs(entry.sections) do
                local collapsible = section._msuf2CollapsibleEntry
                if collapsible then
                    if collapsible._msuf2EnsureContent then collapsible._msuf2EnsureContent() end
                    collapsible.SetOpenImmediate(true)
                end
            end
            mw:RunTimers()
        end
        cache.page, cache.group = case.page, case.group
    end
    local id = case.id:match("^schema:[^:]+:(.+)$") or case.id
    local record = M.RuntimeControlCatalog.Get(id)
    assert(record and record.pageKey == case.page and record.widget, "legacy control is unavailable: " .. id)
    M.RuntimeControlCatalog.ResolveExactTarget(case.page, { controlId = id })
    return record.widget
end

local function Active(mw, row)
    local cache = rowsByWorld[mw]
    return cache and cache.surface == row and cache.active == row._msuf2P1aCase
end

return function(mw, case)
    local M = mw.M
    local cache = rowsByWorld[mw]
    if not cache then
        cache = { surface = mw.env.CreateFrame("Frame", nil, M.frame) }
        rowsByWorld[mw] = cache
    end
    if cache.row then cache.row:Hide() end
    local native = NativeControl(mw, case, cache)
    local context = { key = case.page, refreshers = {} }
    local general = mw.env.MSUF_DB.general
    local font, bars, group = general._fontScopeKey, general.hpPowerTextSelectedKey, M.gfScope
    local function ScopeActive()
        return M.activeKey == case.page and group == M.gfScope and font == general._fontScopeKey
            and bars == general.hpPowerTextSelectedKey
    end
    local widget, row = M.EditorRows.BuildRow(cache.surface, { context = context, widget = native, isActive = ScopeActive })
    for _, refresh in ipairs(context.refreshers) do refresh() end
    assert(widget ~= native and M.RuntimeControlCatalog.Get(native._msuf2ControlSchema.id).widget == native,
        "editor row must leave the legacy binding in place")
    cache.active, cache.row = case.case, row
    cache.surface._msuf2P1aCase = case.case
    return { surfaceKind = "editor", surface = cache.surface, widget = widget, isActiveEditor = Active }
end
