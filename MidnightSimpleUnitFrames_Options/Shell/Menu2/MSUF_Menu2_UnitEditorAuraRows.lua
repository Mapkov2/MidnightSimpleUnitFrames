local _, MSUF = ...
local M = MSUF.MSUF2
local Aura = {}
M.UnitEditorAuraRows = Aura

local appearanceParts = { buff = "Buffs", debuff = "Debuffs", playerDefensives = "Defensive Buffs",
    targetDots = "Dots on target", externals = "External Defensives" }
local function AppearanceLane(kind)
    return (kind == "debuff" or kind == "targetDots") and "debuff" or "buff"
end

-- The old style page reused the same seven control IDs for five distinct sets of saved colors and borders.
function Aura.ArrangeAppearance(parts)
    local byKey, styles, shapes = {}, {}, {}
    for _, part in ipairs(parts) do
        byKey[part.key] = part
        local remaining = {}
        for _, row in ipairs(part.settings) do
            if row.control:find(".auras.style.appearance.icon-style.", 1, true) then
                if row.page == "auras3_styling" then styles[#styles + 1] = row end
            else
                if row.savedKey:find("auras3.shared.appearanceIconShapes.", 1, true) == 1 then shapes[row.prepareValue] = row end
                remaining[#remaining + 1] = row
            end
        end
        part.settings = remaining
    end
    for _, choice in ipairs(M.SHARED_AURA_STYLE_CONTAINER_VALUES) do
        local kind, key = choice.value, appearanceParts[choice.value]
        local part = byKey[key]
        if not part then
            part = { key = key, label = choice.text, settings = {} }
            parts[#parts + 1] = part
        end
        part.appearanceKind = kind
        local lane = AppearanceLane(kind)
        if not shapes[kind] and shapes.buff then
            local shape = {}
            for k, v in pairs(shapes.buff) do shape[k] = v end
            shape.control = shape.control:gsub("%.lane%.buff%.", ".lane." .. kind:lower() .. ".")
            shape.key, shape.prepareValue, shape.aliases = shape.control, kind, nil
            -- A derived binding has no audited factory value for the new physical key.
            shape.scalarReset, shape.factoryValue = nil, nil
            shape.section = "aura_style_appearance_" .. lane .. "_appearance_shape"
            shape.savedKey, shape.label = "auras3.shared.appearanceIconShapes." .. kind, "Icon Shape"
            part.settings[#part.settings+1] = shape
        end
        for _, row in ipairs(styles) do
            local field = assert(row.savedKey:match("%%%.(%w+)%$$"))
            local style = {}
            for k, v in pairs(row) do style[k] = v end
            style.key = row.control .. "\031" .. kind
            style.prepareKind, style.prepareValue, style.aliases = "auraStyleContainer", kind, nil
            style.section = "aura_style_appearance_" .. lane .. "_icon_style"
            style.companionKey, style.savedKey = row.savedKey, "auras3.shared.appearanceIconStyles." .. kind .. "." .. field
            part.settings[#part.settings+1] = style
        end
    end
end

function Aura.AppearanceTarget(page, control, exact)
    local lane = page == "auras3_buffs" and "buff" or page == "auras3_debuffs" and "debuff"
    if not lane and page ~= "auras3_styling" then return end
    local prefix = "menu2." .. page .. ".auras.style."
    if control:sub(1, #prefix) ~= prefix then return end
    local suffix = control:sub(#prefix + 1)
    local shape = suffix:match("^lane%.(%a+)%.auras3%-icon%-shape$")
    local motion = suffix:match("^appearance%.(%a+)%.animate%-new%-icons$")
    local style = suffix:find("appearance.icon-style.", 1, true) == 1
    local hide = suffix == "appearance.blizzard-aura-frames.hide-buffs" or suffix == "appearance.blizzard-aura-frames.hide-debuffs"
    local weapon = suffix == "appearance.native-flow.weapon-enchants"
    if not shape and not motion and not style and not hide and not weapon then return end
    if exact.prepareKind and exact.prepareKind ~= "auraStyleContainer" then return false end
    if hide or weapon then
        local selected = exact.prepareValue or lane
        if lane and selected ~= lane or selected and selected ~= "buff" and selected ~= "debuff"
            or weapon and selected == "debuff" then return false end
        return "menu2.auras3_styling.auras.style." .. suffix, weapon and "buff" or nil
    end
    local selected = exact.prepareValue or lane
    if shape or motion then
        local product
        for kind in pairs(appearanceParts) do if kind:lower() == (shape or motion) then product = kind break end end
        if not product or selected and selected ~= product then return false end
        selected = product
    elseif not selected then
        selected = (exact.settingKey or ""):match("^auras3%.shared%.appearanceIconStyles%.(%a+)%.") or M.AurasParts.CurrentAuraStyleContainer("appearance")
    end
    if not appearanceParts[selected] or lane and lane ~= selected then return false end
    if motion then return "menu2.auras3_styling.auras.style.appearance.buff.animate-new-icons", "buff" end
    return "menu2.auras3_styling.auras.style." .. suffix, selected
end

function Aura.AppearanceActions(ui, part)
    local setting
    for _, s in ipairs(part.settings) do if s.section and s.section:match("_icon_style$") then setting = s break end end
    if not setting then return end
    local function Open(button)
        if ui.scope ~= "all frames" or M.activeKey ~= "uf_editor" or ui.inspectedKey ~= part.key or M.BlockCombatAction() then return end
        local _, _, entry = M.UnitEditorRows.ResolveReset(setting, "all frames")
        local section = entry and entry.sections and entry.sections[setting.section]
        local shortcut = section and section._msuf2ContextColorShortcut
        if shortcut then return M.Widgets.OpenContextColors(button, shortcut._msuf2ContextColorOptions) end
    end
    return { { label = "Icon Border & Shadow Colors", palette = true, header = true, click = Open } }
end

local snapshot, sourceProfile, sourceAuras, sourceGeneration
local function ReadProfile()
    local db = MSUF_DB
    local generation = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3._runtimeConfigGen
    if not snapshot or sourceProfile ~= db or sourceAuras ~= db.auras3 or generation ~= sourceGeneration then
        sourceProfile, sourceAuras, sourceGeneration = db, db.auras3, generation
        snapshot = { auras3 = MSUF.MSUF_DeepCopy(db.auras3), auras2 = MSUF.MSUF_DeepCopy(db.auras2),
            general = MSUF.MSUF_DeepCopy(db.general) }
    end
    return snapshot
end

function Aura.Release()
    snapshot, sourceProfile, sourceAuras, sourceGeneration = nil, nil, nil, nil
end

function Aura.PreviewProfile()
    local profile = ReadProfile()
    if not profile.normalized then
        MSUF.MSUF_Auras3.NormalizeProfileDB(profile)
        profile.normalized = true
    end
    return profile
end

function Aura.PaintPreviewAuras(profile, paint, ...)
    local model = M.AurasParts.Model
    local prior = model.editorReadProfile
    model.editorReadProfile = profile
    MSUF.RunLabeledStep("editor preview auras", paint, function() model.editorReadProfile = prior end, ...)
end

local function StoredItem(unit, index)
    local a = MSUF_DB and MSUF_DB.auras3
    local perUnit = a and a.customContainers and a.customContainers.perUnit
    local record = perUnit and perUnit[unit]
    return record and record.items and record.items[index]
end

local function CustomType(setting)
    local value = setting.prepareValue
    local index, tool = (value or ""):match("^custom([123])_(%a+)$")
    if not index or (tool ~= "filters" and tool ~= "style" and tool ~= "behavior") then return end
    local unit = setting.page:match("^uf_(.+)$")
    local item = StoredItem(unit, tonumber(index))
    return item and item.auraType == "DEBUFF" and "DEBUFF" or "BUFF"
end

function Aura.IsAvailable(setting)
    if setting.prepareKind ~= "unitAuraWorkspace" then return true end
    local auraType = CustomType(setting)
    if setting.auraType then return auraType == setting.auraType end
    local field = auraType and setting.control:match("%.custom%-container%.filters%.([^%.]+)$")
    return not field or M.CustomAuraWorkspaceParts.EditorFilterAvailable(field, auraType)
end

local preparedFilters = setmetatable({}, { __mode = "k" })
function Aura.PrepareFilterHistory(setting)
    if setting.prepareKind ~= "unitAuraWorkspace" then return end
    local lane = setting.prepareValue:match("^(%a+)_filters$")
    local unit = setting.page:match("^uf_(.+)$")
    if (lane ~= "buff" and lane ~= "debuff") or not unit then return end
    return function()
        local perUnit = MSUF_DB.auras3.perUnit
        local owner = perUnit and perUnit[unit]
        local ready = owner and preparedFilters[owner]
        if ready and ready[lane] and ready.filters == owner.filters and ready.blacklist == owner.blacklist then return end
        MSUF.History.MaterializeHistoryDefaults({ "auras3", "perUnit", unit }, function()
            local model = M.AurasParts.Model
            model.LaneFiltersEnabled(unit, lane)
            model.ReadBlacklistHidePermanent(unit, lane)
        end)
        owner = MSUF_DB.auras3.perUnit[unit]
        if not ready or ready.filters ~= owner.filters or ready.blacklist ~= owner.blacklist then
            ready = { filters = owner.filters, blacklist = owner.blacklist }
            preparedFilters[owner] = ready
        end
        ready[lane] = true
    end
end

-- Compact custom widgets keep the container they were built for. Resolve its
-- storage inside the native read/write callback so passive getters can read a
-- sparse profile without materializing a new container in SavedVariables.
function Aura.Item(unit, index)
    local children = {}
    local function Target()
        local view = M.editorAuraView
        if view and view.item then return view.item end
        local item = M.AurasParts.Model.CustomContainer(unit, index, true)
        M.CustomAuraWorkspaceParts.EnsureItemFields(item)
        if view then view.item = item end
        return item
    end
    for _, key in ipairs({ "filters", "placed", "frame" }) do
        children[key] = setmetatable({}, {
            __index = function(_, k) return Target()[key][k] end,
            __newindex = function(_, k, v) Target()[key][k] = v end,
        })
    end
    return setmetatable({}, {
        __index = function(_, k) return children[k] or Target()[k] end,
        __newindex = function(_, k, v) Target()[k] = v end,
    })
end

local function View(setting)
    local value = setting.prepareValue
    if setting.prepareKind == "auraStyleContainer" then
        return { appearance = value, lane = AppearanceLane(value) }
    end
    local unit = setting.page:match("^uf_(.+)$")
    local tab, tool = (value or ""):match("^([%w]+)_([%w]+)$")
    if unit and tab and tool then
        return { unit = unit, tab = tab, tool = tool, lane = (tab == "buff" or tab == "debuff") and tab or nil }
    end
end

function Aura.Invoker(setting)
    local view = View(setting)
    if not view then
        if setting.page ~= "auras3_styling" and setting.page ~= "opt_colors" then return end
        -- Page-wide aura controls share the native builder without a container selector.
        view = {}
    end
    local model = M.AurasParts.Model
    return function(fn, ...)
        local prior, priorProfile = M.editorAuraView, model.editorReadProfile
        local writing = fn == view.setter or fn == view.action
        M.editorAuraView = view
        model.editorReadProfile = not writing and ReadProfile() or nil
        local a, b, c, d
        local function Run(...)
            if writing and view.unit then
                local index = tonumber(view.tab:match("^custom(%d+)$"))
                if index then
                    view.item = model.CustomContainer(view.unit, index, true)
                    M.CustomAuraWorkspaceParts.EnsureItemFields(view.item)
                end
            end
            a, b, c, d = fn(...)
            if not view.setter and type(a) == "table" and a._msuf2CommandAction then
                view.setter = a._msuf2CommandAction.set
                view.action = a._msuf2ControlSchema and a._msuf2ControlSchema.action
            end
        end
        local function Restore()
            view.item = nil
            M.editorAuraView, model.editorReadProfile = prior, priorProfile
            if writing then snapshot = nil end
        end
        if MSUF.RunLabeledStep("editor native aura control", Run, Restore, ...) then return a, b, c, d end
    end
end

local function BuildSources(entry, nativeView)
    if nativeView.editorAuraSources then return nativeView.editorAuraSources end
    local sources = {}
    for _, widget in ipairs(entry.searchWidgets) do
        local id = widget._msuf2RuntimeControlId
        local schema = widget._msuf2ControlSchema
        if id and (M.EditorRows.CanBuild(widget) or schema and schema.action) then sources[id] = widget end
    end
    nativeView.editorAuraSources = sources
    return sources
end

function Aura.Source(setting)
    local view = M.editorAuraView
    if not view or not Aura.IsAvailable(setting) then return end
    local entry = M.BuildPageEntry(setting.page, "editor")
    if not entry then return end
    if entry.RefreshEditorUnitGate then entry.RefreshEditorUnitGate() end
    local widget
    local auraType = CustomType(setting)
    if view.unit then
        if entry.BuildEditorAuraArea and not (entry.pageAreas and entry.pageAreas.auras) then entry.BuildEditorAuraArea() end
        local key = view.tab .. ":" .. view.tool
        local area = entry.pageAreas and entry.pageAreas.auras
        local cached = area and area.views[auraType and key .. ":" .. auraType or key]
        if cached and cached.editorAuraSources then widget = cached.editorAuraSources[setting.control]
        else
            M.WithEditorAuraArea(entry, key, auraType, function(nativeView)
                widget = BuildSources(entry, nativeView)[setting.control]
            end)
        end
    else
        local section = entry.sections and entry.sections[setting.section]
        if section then M.Widgets.EnsureSectionContent(section) end
        if section then widget = BuildSources(entry, section)[setting.control] end
        if not widget then
            local record = M.RuntimeControlCatalog.Get(setting.control)
            widget = record and record.pageKey == setting.page and record.widget
        end
    end
    local schema = widget and widget._msuf2ControlSchema
    local reset = setting.kind == "button" and setting.control:match("%.setup%.reset$") and schema and schema.action
    if not reset and (not M.EditorRows.CanBuild(widget) or not widget._msuf2CommandAction) then return end
    local contracts = widget._msuf2ExactTargetContracts
    local views = contracts and contracts[setting.prepareKind]
    if views and not views[setting.prepareValue] then return end
    view.setter = widget._msuf2CommandAction and widget._msuf2CommandAction.set
    view.action = schema and schema.action
    local db = MSUF_DB
    return widget, entry, function()
        return db == MSUF_DB and not entry._msuf2Invalidated and auraType == CustomType(setting)
    end
end
