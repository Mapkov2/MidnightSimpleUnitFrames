-- Offline only. Observe the actual editors, including their conditional rows and the widgets
-- they build on demand. A shared control keeps all of its scope/selector contracts.
return function(flavor)
    local rows, byId, declarations, observed, migrations, catalog = {}, {}, {}, {}, {}, {}
    local menu
    local function Start(current)
        menu = current
        for _, editor in ipairs({ "Unit frames", "Party/Raid" }) do
            for _, scope in ipairs(menu.EditorCatalog.Scopes(editor)) do
                local entries = catalog[scope] or {}
                catalog[scope] = entries
                for _, part in ipairs(menu.EditorCatalog.Scope(editor, scope)) do
                    for _, group in ipairs(part.groups) do
                        for _, row in ipairs(group.rows) do entries[row.control] = row end
                    end
                end
            end
        end
    end
    local function Add(page, id, label, kind, key, section, part, prepare, value, meta, scope)
        if not (page and id and type(label) == "string" and label ~= "") then return end
        if key and key ~= "general.kickReadyShowNameplates" and not menu.SupportsSearchTarget(page, key, prepare, value) then return end
        local identity = page .. "\031" .. id
        local row = byId[identity]
        if not row then
            local hint = part or section or ""
            -- Group status switches all read "Shown". Display the part name in search results.
            if page == "gf_indicators" and label == "Shown" and part and id:find(".status.indicator.", 1, true) then
                label = part
            end
            row = { pageKey = page, controlId = id, label = label, kind = kind or "control", settingKey = key,
                exactSectionId = section, editorHint = hint, searchIndexed = true, searchMeta = meta,
                controlPath = id:gsub("^menu2%.", ""):gsub("%.", "/"), contracts = {}, kinds = {}, keys = {}, owners = {}, preparedKeys = {} }
            byId[identity], rows[#rows + 1] = row, row
        end
        if key then
            row.keys[key] = true
            if scope then row.owners[key] = key:match("^gf_([a-z]+)%.") or row.owners[key] or scope end
        end
        local owner = key and key:match("^gf_([a-z]+)%.")
        -- The shared Bars link describes the default, not the overrides listed by each editor.
        -- Both observed rows and migrated controls can carry that inherited preparation.
        if key and prepare == "barsScope" and value == "shared" then
            local frame = owner or key:match("^([a-z]+)%.")
            if catalog[frame] then prepare, value = "editorScope", frame end
        elseif owner and (prepare == "groupAuraWorkspace" or prepare == "groupStatus") and value then
            value = value:gsub("^[a-z]+_", owner .. "_", 1)
        elseif owner and prepare == "groupScope" then value = owner end
        if prepare and value and value ~= "" then
            if key then row.preparedKeys[key] = true end
            row.kinds[prepare] = true
            row.contracts[prepare .. "=" .. value .. "=" .. (key or "*")] = true
        end
        declarations[id] = true
        return row
    end
    local function Record(ui, part, s)
        if not s.page or not s.control then return end
        local key = type(s.savedKey) == "string" and s.savedKey ~= "" and s.savedKey:sub(1, 1) ~= "^" and s.savedKey or nil
        local prepare, value = s.prepareKind, s.prepareValue
        if not prepare and key and key:match("^gf_") and s.page:match("^gf_") then
            prepare, value = "groupScope", key:match("^gf_([a-z]+)%.")
        end
        -- A companion card is titled after its group; the place names what the tab edits.
        local label = part.companion and menu.GroupEditorSections.Titles[part.companion] or part.label or part.key
        local kind = s.kind == "tool" and "button" or s.kind
        local row = Add(s.page, s.control, s.label, kind, key, s.section, label, prepare, value, nil, ui.scope)
        local page = "uf_" .. ui.scope
        local link = menu.EditorRoutes.PreviewLinks[page]
        if row and link and link.target == s.control and link.page == s.page then
            Add(page, link.id, menu.Format("Open %s settings", menu.Tr(link.label)), "button", nil, nil, label)
        end
        if row and not row.fromEditor then
            row.fromEditor = true
            local specs = menu.EditorSpecs
            local specScope = specs.ScopeOf(ui, s)
            local build = specs.Row(s, specScope)
            if build and not s.ephemeral then
                local decl = specs.Resolve(build, { ctx = { key = s.page, refreshers = {} }, setting = s,
                    unit = specs.UnitOf(s, specScope), scope = specScope, width = 300 })
                local desc = decl and decl.row
                -- The historical arrow pad supplied search terms as its caption.
                -- Display the segment's actual title and keep those terms searchable.
                -- A lane's cooldown and stack texts share short captions; their declarations name the text.
                local lane = s.control:match("%.auras%.style%.lane%.%a+%.(.+)$") or ""
                if desc and (desc[2] == "portraitBlizzardDirection" or lane:find("^cooldowntext") or lane:find("^stacktext")
                    or lane:find("%-anchor$")) then
                    row.editorAliases = row.editorAliases or {}
                    row.editorAliases[row.label] = true
                    row.label = desc[4][1]
                end
                -- These two outline lists are built only when the user expands the dropdown.
                -- Capture the built-in choices from the real declaration without opening it at login.
                if s.control == "menu2.opt.bars.global.outline.texture"
                    or s.control == "menu2.gf_priority.group.appearance.baroutlinetexture" then
                    local choices = desc[4][2]
                    if type(choices) == "function" then choices = choices() end
                    row.searchMeta = { values = choices }
                end
                local tip = desc and desc.tip
                if type(tip) == "table" and type(tip[2]) == "string" then row.editorHelp = tip[2] end
            end
        end
        for _, alias in ipairs(s.aliases or {}) do Add(s.page, alias, s.label, kind, key, s.section, label, prepare, value, nil, ui.scope) end
    end
    local function Widget(scope, part, widget, record, spec, page)
        -- Widget declarations supply option captions and help even where an old accordion has gone.
        local id = spec.id
        local stored = observed[id]
        if not stored then
            local meta = widget._msuf2SearchMeta or spec.meta or {}
            stored = { values = type(meta.values) == "table" and meta.values or type(widget.values) == "table" and widget.values,
                keywords = meta.keywords, help = widget._msuf2SearchTooltipBody or meta.help,
                label = record and record.label or spec.labelKey, kind = spec.kind, settingKey = record and record.settingKey }
            observed[id] = stored
        end
    end
    local function Migration(old, outcome, detail)
        -- The old page's stable route is also used by the aura tools that declare their widgets
        -- only while open. Read the actual kind, label and choices from the observed widget.
        local evidence = observed[old.control]
        local replacement = outcome == "replaced" and detail:match("^part .- / .- / (menu2%..+)$")
        local destination = replacement and byId[old.page .. "\031" .. replacement]
        if destination then
            destination.editorAliases = destination.editorAliases or {}
            destination.editorAliases[old.label] = true
        end
        if outcome == "layout" and old.page == "uf_" .. old.scope then
            local tail = old.control:match("%.unit%.status%.(.+)$")
            if tail == "selector" or tail == "selected.text_settings" then
                for _, item in ipairs(menu.UnitPage.StatusValues(old.scope)) do
                    local spec = menu.UnitPage.FindStatusSpec(old.scope, item.value)
                    if tail == "selector" or spec and (spec.textIndicator or spec.inlineName or spec.statusTextState) then
                        Add(old.page, old.control, old.label, old.kind, nil, "status", "Status indicators",
                            tail == "selector" and "menuTab" or "unitStatus", tail == "selector" and "basic" or item.value)
                        break
                    end
                end
            end
        end
        if outcome == "replaced" and detail == "header " .. old.scope and old.control:match("%.group%.copy%.open$") then
            Add(old.page, old.control, old.label, "button", nil, nil, "Copy " .. old.scope .. " frame settings", "groupScope", old.scope)
        elseif outcome == "replaced" and detail == "part " .. old.scope .. " / Status icons" then
            local group = old.page == "gf_indicators"
            Add(old.page, old.control, old.label, "section", nil, group and "sicons" or "status_icons",
                "Status icons", group and "groupScope" or nil, group and old.scope or nil)
        elseif outcome == "replaced" and old.control == "menu2.gf_auras.group.spell.custom.add" then
            Add(old.page, old.control, old.label, "button", nil, "si", "Spell indicators")
        end
        if outcome == "control" then
            local lane = old.page == "uf_" .. old.scope and old.control:match("%.lane%.([a-z]+)%.blacklist%.add%-")
            if lane == "buff" or lane == "debuff" then
                local row = Add(old.page, old.control, old.label, old.kind, nil, "auras", "Aura lists", "unitAuraWorkspace", lane .. "_blacklist", evidence)
                if row then row.actionKey = old.action end
            end
            local source = catalog[old.scope] and catalog[old.scope][old.control]
            if source or not byId[old.page .. "\031" .. old.control] then
                local key = source and source.key or evidence and evidence.settingKey or (#old.keys == 1 and old.keys[1])
                if type(key) ~= "string" or key == "" or key:sub(1, 1) == "^" then key = nil end
                local label = source and source.label or evidence and evidence.label or detail
                Add(old.page, old.control, type(label) == "string" and label ~= "" and label or old.label,
                    source and source.kind or old.kind, key, source and source.section, nil,
                    source and source.prepareKind, source and source.prepareValue, evidence)
            end
        end
        local id = old.page .. "\t" .. old.control
        if outcome == "control" or not migrations[id] then migrations[id] = outcome end
    end
    local walk = assert(loadfile("tools/tests/menu_7_parity_smoke.lua"))
    walk({ root = ".", flavor = flavor, start = Start, row = Record, widget = Widget, migration = Migration })
    local function Sorted(set, separator)
        local items = {}
        for item in pairs(set) do items[#items + 1] = item end
        table.sort(items)
        return table.concat(items, separator)
    end
    for _, row in ipairs(rows) do
        local key = next(row.keys)
        row.settingKey = key and not next(row.keys, key) and key or nil
        if not row.settingKey then
            for setting, scope in pairs(row.owners) do
                if not row.preparedKeys[setting] then
                    row.kinds.editorScope = true
                    row.contracts["editorScope=" .. scope .. "=" .. setting] = true
                end
            end
        end
        row.exactTargetKinds, row.exactTargetContracts = Sorted(row.kinds, ","), Sorted(row.contracts, "|")
        row.searchMeta = row.searchMeta or observed[row.controlId]
        row.help = row.editorHelp
    end
    local directory = os.getenv("MSUF_SCHEMA_CAPTURE_DIR")
    if directory then
        local ids = assert(io.open(directory .. "/" .. flavor .. "-editor.ids", "wb"))
        ids:write(Sorted(declarations, "\n"), "\n")
        ids:close()
        local migration = assert(io.open(directory .. "/" .. flavor .. "-migration.tsv", "wb"))
        local evidence = {}
        for key, outcome in pairs(migrations) do evidence[key .. "\t" .. outcome] = true end
        migration:write(Sorted(evidence, "\n"), "\n")
        migration:close()
    end
    return rows
end
