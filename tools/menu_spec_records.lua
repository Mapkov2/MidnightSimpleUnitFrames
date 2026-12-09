-- Generator view of the editor specs (MSUF 8.0 R2 foundation design, section 7).
-- The unit editor builds a row from M.EditorSpecs, not from the 7.0 accordion page that first drew it. For each
-- control a spec serves, the catalog record, the static search row and the schema projection come from the spec:
-- the page's registration of that control is diverted, and the spec's own Schema row is built headless into a
-- holder that carries the control's section. A control without a spec keeps the page build. Which controls a spec
-- owns comes from the committed EditorCatalog rows the editor itself walks, never from the page, so the set
-- survives the deletion of the page body. Used by search_catalog_harness.lua and menu_schema_initial.lua; both
-- call Install before the pages build and Build after them.
local COMPARED = { "id", "kind", "labelKey", "applyDomain", "scope", "settingPath" }
local WIDTH = 300

-- newHolder() returns a fresh frame. The result lists the owned control ids (order), what Build compared with
-- the page twin (drift) and how many records came without a page (pageless).
return function(M, newHolder)
    local Specs, Schema = M.EditorSpecs, M.ControlSchema
    local state = { owned = {}, order = {}, drift = {}, pageless = 0, Build = function() end }
    local editors = M.EditorCatalog
    if not (Specs and editors) then return state end

    -- A control is owned only when every editor row that shows it (a unit's, All frames', a group's) is served by one spec that
    -- carries a Schema row.
    local seen, list = {}, {}
    local function Consider(scope, row)
        local setting = { page = row.page, control = row.control,
            prepareKind = row.prepareKind, prepareValue = row.prepareValue }
        local unit = Specs.UnitOf(setting, scope)
        local resolve = Specs.Row(setting, scope)
        local function Declare(ctx) return Specs.Resolve(resolve, { ctx = ctx, unit = unit, width = WIDTH, setting = setting }) end
        -- Only a Schema row of its own projects headless (a group page row inside its group, the invoker Specs.Resolve gives
        -- it). A row that binds decl.spec, a button, tool or custom row keeps the page's projection for now; so does a row
        -- that runs in a font, bars or aura scope (decl.invoke on a unit or shared page: its setting key depends on the scope,
        -- so the static record would lose it) and a row that stands for another control (the Fonts switch that is the name
        -- format row).
        -- shortcut: those families stay page-projected; owning them changes the generated search and schema rows, so the
        -- owner decides when to regenerate.
        if resolve then
            local decl = Declare({ key = row.page, refreshers = {} })
            local meta = decl.row and decl.row.meta
            local scoped = decl.invoke and not row.page:find("^gf_")
            -- pageProjection marks rows the generators still read from the page until the page bodies are deleted (milestone 5 removes it).
            if not (decl.row and not decl.spec and not decl.pageProjection and not scoped and (decl.group or meta and meta.controlId == row.control)) then
                resolve = nil
            end
        end
        local presence = not resolve and Specs.PresenceFor(setting, scope)
        local source = resolve or (presence and presence.row and presence) or nil
        local entry = seen[row.control]
        if not entry then
            entry = { unit = unit, page = row.page, section = row.section, rows = 0, specs = 0 }
            seen[row.control] = entry
            list[#list + 1] = row.control
        end
        entry.rows = entry.rows + 1
        if source then
            entry.specs = entry.specs + 1
            if entry.source and entry.source ~= source then entry.mixed = true end
            entry.source = entry.source or source
            -- The row and the declaration that carries its scope (decl.invoke) and its kind of binding (decl.group).
            entry.make = entry.make or function(ctx)
                if resolve then local decl = Declare(ctx) return decl.row, decl end
                return (presence.row(ctx, unit)), presence
            end
        end
    end
    local function Walk(editor, tab, scope)
        local opacity
        for _, part in ipairs(editors.Scope(editor, tab)) do
            for _, group in ipairs(part.groups) do
                for _, row in ipairs(group.rows) do
                    Consider(scope, row)
                    if row.section == "transparency" then opacity = row.page end
                end
            end
        end
        return opacity
    end
    for _, unit in ipairs(editors.Scopes("Unit frames")) do
        local opacity = Walk("Unit frames", unit, unit)
        -- The one switch the editor makes up itself: UnitEditorSections gives every Opacity part (a unit with
        -- a transparency row) its list switch.
        if opacity and unit ~= "all frames" then
            Consider(unit, { page = opacity, section = "transparency",
                control = "menu2." .. opacity .. ".unit.transparency.enabled" })
        end
    end
    for _, group in ipairs(editors.Scopes("Party/Raid")) do Walk("Party/Raid", group, "gf_" .. group) end
    table.sort(list)
    for _, id in ipairs(list) do
        local entry = seen[id]
        if entry.specs == entry.rows and not entry.mixed then
            state.owned[id] = entry
            state.order[#state.order + 1] = id
        end
    end

    local pageWidgets, building = {}, false
    local register = M.RegisterRuntimeControl
    local function Divert(widget, meta, source)
        local id = meta and meta.controlId
        if not building and id and state.owned[id] then
            -- The capture must not project this page widget as an unregistered declaration either.
            widget._msuf2SpecTwin = true
            -- Schema.Owned reads the owner a registration leaves on the widget (a page row that binds itself, like the spell Layer slider).
            widget._msuf2RuntimeControlRecord = { controlId = id, kind = meta.kind or widget._msuf2ControlKind,
                label = meta.label or meta.title or meta.text, settingKey = meta.settingKey, classification = meta.classification }
            pageWidgets[id] = widget
            return nil, "spec-owned"
        end
        return register(widget, meta, source)
    end
    M.RegisterRuntimeControl, M.RuntimeControlCatalog.Register = Divert, Divert

    function state.Build()
        building = true
        for _, id in ipairs(state.order) do
            local entry = state.owned[id]
            local ctx = { key = entry.page, refreshers = {} }
            local holder = newHolder()
            if entry.section then holder._msuf2CollapsibleEntry = { stateKey = entry.page .. ":" .. entry.section } end
            local row, decl = entry.make(ctx)
            local page = pageWidgets[id]
            -- A tooltip the page set on this control and the spec's row lacks stays in the search words until the
            -- spec carries its own `tip`; deleting the page first would lose it (see drift).
            if page and not row.tip and page._msuf2SearchTooltipTitle then
                row.tip = { page._msuf2SearchTooltipTitle, page._msuf2SearchTooltipBody }
                state.drift[#state.drift + 1] = id .. ": tip only on the page row"
            end
            local options = decl.group and Schema.GroupOptions() or Schema.UnitOptions()
            local widget = Specs.Run(decl, function() return Schema.Build(ctx, holder, { row }, options, {})[row[2]] end)
            local was, now = page and page._msuf2ControlSchema, widget._msuf2ControlSchema
            assert(now and now.id == id, "spec row id differs from its editor row: " .. id)
            if not page then
                state.pageless = state.pageless + 1
            elseif was and now then
                for _, field in ipairs(COMPARED) do
                    if was[field] ~= now[field] then
                        state.drift[#state.drift + 1] = id .. ": " .. field .. " page=" .. tostring(was[field])
                            .. " spec=" .. tostring(now[field])
                    end
                end
            else
                state.drift[#state.drift + 1] = id .. ": no schema declaration on the " .. (was and "spec" or "page") .. " row"
            end
        end
        building = false
    end
    return state
end
