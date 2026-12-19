-- Shared scalar defaults are projected on edit through the same controls as local edits.
-- No extra profile lookup in frame updates, aura filtering, timers or combat.
local _, MSUF = ...
local M = MSUF.MSUF2
local Defaults, fields = {}, {}
M.FrameDefaults = Defaults

local EMPTY = {}
local function Values()
    return M.EnsureDB().general.frameDefaults
end

-- The row shows the All frames value: the saved one, else what most frames use (FrameDefaultsOwn). The samples pass the
-- saved values and keep the field's initial value for an unsaved one.
local function Read(field, values)
    if values == nil then
        values = Values()
        if values and values[field.id] ~= nil then return values[field.id] end
        return M.FrameDefaultsOwn.Value(field)
    end
    if values and values[field.id] ~= nil then return values[field.id] end
    return field.initial
end

-- A slot's value: the saved one, else the factory profile's, the field's fallback, its initial value.
local function Effective(current, factory, fallback, initial)
    if current ~= nil then return current end
    if factory ~= nil then return factory end
    if fallback ~= nil then return fallback end
    return initial
end

-- Map only the native fields that have the same meaning on both kinds of frames.
local auraFields = {
    showCooldown = "showCooldownText", showCooldownText = "showCooldownText", cooldownSize = "cooldownTextSize",
    cooldownAnchor = "cooldownTextAnchor", cooldownDecimalSeconds = "cooldownDecimalSeconds",
    showStacks = "showStackCount", stackSize = "stackTextSize", size = "groupIconSize",
}
local function PathField(path)
    local owner, key = path:match("^([^.]+)%.(.+)$")
    if not key then return end
    if owner == "auras3" or key:find("^auras%.") or key:find("^spellIndicators%.style%.") then
        local lane = key:match("%.layout%a*%.%l*buff(%u%w+)$")
        if lane then key = lane:sub(1,1):lower() .. lane:sub(2)
        elseif key:find("%.placed%.") or key:find("^auras%.") or key:find("^spellIndicators%.style%.") then
            key = auraFields[key:match("([^.]+)$")]
        else return end
    elseif owner == "general" then
        key = path
    elseif key == "showPower" and not owner:match("^gf_") then return end
    return fields[key]
end

local loadStatus
local function Field(setting)
    local path = setting.savedKey
    if not path or setting.groupOwner or path:find("^", 1, true) or setting.frameDefault then return end
    -- Only a frame page's status rows (unit and group sections) reach the status catalog: build it for them alone.
    if loadStatus and (setting.section == "status_icons" or setting.section == "sicons") then loadStatus() end
    local field = PathField(path)
    if field and field.kind == setting.kind then return field end
end

local owners
local function Units()
    if not owners then
        owners = {}
        for _, entry in ipairs(M.EditorShell.Module("unitframes").adapter.ScopeTabs()) do
            owners[#owners+1] = entry.value
        end
    end
    return owners
end
-- One rule for the page and for a write: inspection reports the value each slot shows, a write leaves the own slots
-- (FrameDefaultsOwn.Prepare: a shown value apart from the All frames value, saved or not) and sets the others.
local function Change(edit, path, current, factory, fallback, sibling)
    if edit.only and edit.only ~= path and not sibling then return false end
    if edit.frame and edit.frame ~= edit.scope then return false end
    if edit.force then return current ~= edit.value end
    if edit.inspect then
        edit.inspect(edit.scope, path, Effective(current, factory, fallback, edit.initial))
        return false
    end
    return not edit.own[path] and current ~= edit.value
end

-- Visibility is only one part of portraitMode. A toggle must leave the
-- chosen side alone, using the same side memory as the native switches.
local function Portrait(edit, scope, conf, base)
    local party = scope == "gf_party"
    local side = conf.portraitMode
    local visible = side == "LEFT" or side == "RIGHT"
    if not Change(edit, scope .. ".portraitMode", visible, base == "LEFT" or base == "RIGHT") then return end
    if party then
        if visible then M._msuf2LastGroupPortraitSide = side end
        conf.portraitMode = edit.value and (M._msuf2LastGroupPortraitSide or "LEFT") or "OFF"
        M.GroupPage.QueueGF("party", "visual")
    else
        local sides = M._msuf2LastPortraitSide or {}
        M._msuf2LastPortraitSide = sides
        if visible then sides[scope] = side end
        M.UnitPage.SetPortraitValue(scope, "portraitMode", edit.value and (sides[scope] or "LEFT") or "OFF")
    end
end

local function IndicatorValue(edit, conf, key, factory)
    if not edit.project then return edit.value end
    local value = edit.value
    if edit.reset then value = factory end
    return M.ControlSchema.ProjectedValue(conf, key, not edit.reset, value, not edit.first)
end
local function GroupChange(edit, scope, key, fallback)
    local conf = edit.inspect and (edit.db["gf_" .. scope] or {}) or M.GroupPage.Conf(scope)
    local factory = edit.factory["gf_" .. scope]
    local current, base = conf[key], factory and factory[key]
    if key == "portraitMode" then return Portrait(edit, "gf_" .. scope, conf, base) end
    if key == "showPower" then
        current = MSUF.GF.IsPowerTextEnabled(scope, conf)
        if factory then base = MSUF.GF.IsPowerTextEnabled(scope, factory) end
    end
    if not Change(edit, "gf_" .. scope .. "." .. key, current, base, fallback) then return end
    local value = IndicatorValue(edit, conf, key, base)
    if key == "showPower" then MSUF.GF.SetPowerTextEnabled(scope, value)
    elseif key == "roleIcon" then M.GroupPage.SetRoleIcon(conf, value)
    else conf[key] = value end
    M.GroupPage.QueueGF(scope, "visual")
end

local function FrameChange(edit, field)
    local key = field.id
    for _, scope in ipairs(Units()) do
        edit.scope = scope
        local spec = field.indicator and M.UnitPage.FindStatusSpec(scope, field.indicator)
        if not field.indicator or spec and spec.value == field.indicator then
            local conf, factory = edit.db[scope], edit.factory[scope]
            local old = conf and conf[key]
            if conf and key == "portraitMode" then Portrait(edit, scope, conf, factory and factory[key])
            elseif conf and Change(edit, scope .. "." .. key, old, factory and factory[key], field.fallback) then
                if spec then
                    local value = IndicatorValue(edit, conf, key, factory and factory[key])
                    M.SetUnitValue(scope, key, value, "MSUF2_STATUS_INDICATOR", { preview = true, text = true })
                    M.UnitPage.RefreshStatusRuntime(scope, spec, true)
                elseif field.part == "Portrait" then
                    M.UnitPage.SetPortraitValue(scope, key, edit.value)
                else M.UnitPage.SetText(scope, key, edit.value) end
            end
        end
    end
end

local function Frames(edit, field)
    if not field.groupOnly then FrameChange(edit, field) end
    if not field.unitOnly then
        for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
            local name = entry.value
            if field.part ~= "Portrait" or name == "party" then
                edit.scope = name
                GroupChange(edit, name, field.alias or field.id, field.groupFallback)
            end
        end
    end
end

local castKeys = { castHeight = "h", castIcon = "icon", castName = "text", castTime = "time" }
local function Castbars(edit, field)
    local general, factory = edit.db.general, edit.factory.general
    for _, unit in ipairs(Units()) do
        edit.scope = unit
        local keys = M.UnitPage.CASTBAR_FIELDS[unit]
        local key = keys and keys[castKeys[field.id]]
        if key and Change(edit, "general." .. key, general[key], factory and factory[key]) then
            general[key] = edit.value
            M.ApplyService.RequestCastbarUnit(unit, "MSUF2_FRAME_DEFAULTS")
        end
    end
end

local auraKeys = { showCooldownText = "showCooldown", cooldownTextSize = "cooldownSize",
    cooldownTextAnchor = "cooldownAnchor", cooldownDecimalSeconds = "cooldownDecimalSeconds",
    showStackCount = "showStacks", stackTextSize = "stackSize", groupIconSize = "size" }
local function GroupAuras(edit, group, id)
    if edit.only and not edit.only:find("gf_" .. group .. ".", 1, true) then return end
    edit.scope = group
    local conf = edit.inspect and (edit.db["gf_" .. group] or {}) or M.GroupPage.Conf(group)
    local factory = edit.factory["gf_" .. group]
    local auras = conf.auras or {}
    if not edit.inspect then conf.auras = auras end
    local key, changed = auraKeys[id], false
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        local record = auras[lane] or {}
        if not edit.inspect then auras[lane] = record end
        local base = factory and factory.auras and factory.auras[lane]
        local path = "gf_" .. group .. ".auras." .. lane .. "." .. key
        if Change(edit, path, record[key], base and base[key]) then record[key], changed = edit.value, true end
    end
    local indicators = conf.spellIndicators or {}
    local style = indicators.style or {}
    if not edit.inspect then conf.spellIndicators, indicators.style = indicators, style end
    local base = factory and factory.spellIndicators and factory.spellIndicators.style
    if key == "showCooldown" then key = "showCooldownText" end
    if key ~= "size" and Change(edit, "gf_" .. group .. ".spellIndicators.style." .. key, style[key], base and base[key]) then
        style[key], changed = edit.value, true
    end
    if changed then M.GroupPage.QueueGF(group, "auras") end
end

local function Auras(edit, field)
    local model, id = M.AurasParts.Model, field.id
    local suffix, key = id:sub(1,1):upper() .. id:sub(2), auraKeys[id]
    -- The editor displays boss1 / arena1, but a normal edit writes the entire family.
    -- Rejoin equal siblings for that lane, keeping individually customized units.
    local lane = edit.only and edit.only:match("^auras3%.perUnit%.%a+1%.(.+)$")
    local original
    if lane then original = M.UnitEditorReset.Read(edit.db, edit.only) end
    local function Accept(unit, record, area, prop)
        local perUnit = edit.factory.auras3 and edit.factory.auras3.perUnit
        local base = perUnit and perUnit[unit] and perUnit[unit][area]
        local current = record[area] and record[area][prop]
        local sibling = lane and current == original and lane == area .. "." .. prop
        return Change(edit, "auras3.perUnit." .. unit .. "." .. area .. "." .. prop, current, base and base[prop], nil, sibling)
    end
    if edit.only and edit.only:match("^gf_") then
        return GroupAuras(edit, edit.only:match("^gf_([^.]+)"), id)
    end
    local owner = edit.only and edit.only:match("%.perUnit%.(%a+)")
    for _, unit in ipairs(Units()) do
        if (not owner or owner == unit) and model.UnitSupported(unit) and not unit:match(".target$") then
            edit.scope = unit
            local items
            if edit.inspect then
                local schema, data = MSUF.MSUF_Auras3.LaneKeySchema, edit.db.auras3 or {}
                local custom = data.customContainers and data.customContainers.perUnit
                items = custom and custom[unit] and custom[unit].items or {}
                for _, runtime in ipairs(schema.UNIT_FAMILIES[unit] or { unit }) do
                    local record = data.perUnit and data.perUnit[runtime]
                    if not record then record = {} end
                    for _, prop in ipairs({ "buff" .. suffix, "debuff" .. suffix }) do
                        Accept(runtime, record, schema.SHARED_LAYOUT_KEYS[prop] and "layoutShared" or "layout", prop)
                    end
                end
            else
                model.WriteValue(unit, "buff" .. suffix, edit.value, Accept)
                model.WriteValue(unit, "debuff" .. suffix, edit.value, Accept)
            end
            for index = 1, unit == "pet" and 3 or 4 do
                local path = "auras3.customContainers.perUnit." .. unit .. ".items." .. index .. ".placed." .. key
                if not edit.only or edit.only == path then
                    local item = items and items[index]
                    if not edit.inspect then item = model.CustomContainer(unit, index, true) end
                    if item and item.placed and Change(edit, path, item.placed[key]) then item.placed[key] = edit.value end
                end
            end
        end
    end
    if not edit.only then
        for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do GroupAuras(edit, entry.value, id) end
    end
    if edit.inspect then return end
    M.UnitEditorAuraRows.Invalidate()
    M.ApplyService.RequestAuras(owner or "shared", "MSUF2_FRAME_DEFAULTS")
end

-- Only a confirmed part reset can abort between writers. Keep the affected
-- profile roots for that turn, including mirrored fields and numbered units.
function Defaults.Backup(db, field)
    local roots = { general = db.general }
    if auraKeys[field.id] then roots.auras3 = db.auras3 or false
    elseif not castKeys[field.id] then
        for _, name in ipairs(Units()) do roots[name] = db[name] or false end
    end
    if not castKeys[field.id] then
        for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
            local key = "gf_" .. entry.value
            roots[key] = db[key] or false
        end
    end
    local saved = M.DeepCopy(roots)
    return function()
        for key, value in pairs(saved) do
            if value then db[key] = M.UnitEditorAuraRows.Mirror(value, db[key] or {})
            else db[key] = nil end
        end
        M.UnitEditorAuraRows.Invalidate()
    end
end

-- The value an unsaved indicator field showed when its projection began (what most frames used), by saved table.
local baselines = setmetatable({}, { __mode = "k" })

-- force writes every slot (only: one saved path; frame: one frame, as FrameDefaultsOwn.Release does); inspect(scope, path,
-- value) reads each slot and writes nothing.
local function Project(field, value, force, only, inspect, frame)
    local db = M.EnsureDB()
    local general = db.general
    local edit = { value = value, inspect = inspect, db = db, force = force, only = only, frame = frame, initial = field.initial,
        first = not general.frameDefaults or general.frameDefaults[field.id] == nil }
    if not force and not inspect then edit.own = M.FrameDefaultsOwn.Prepare(field) end
    -- Only a previously absent shared key can release its recipients back to their own defaults: set back to its initial
    -- value or to the value it showed then (what most frames used).
    local defaults = general.frameDefaults or {}
    edit.project = field.indicator and (field.kind == "slider" or field.kind == "toggle") and not force and not only and not inspect
    local shown = edit.project and edit.first and M.FrameDefaultsOwn.Value(field)
    edit.project = edit.project and not (edit.first and (value == field.initial or value == shown))
    if edit.project then
        local list = baselines[defaults] or {}
        baselines[defaults] = list
        if edit.first then list[field.id] = shown end
        edit.reset = (value == field.initial or value == list[field.id]) and M.ControlSchema.OriginalValue(defaults, field.id) == nil
        M.ControlSchema.ProjectedValue(defaults, field.id, not edit.reset, value, not edit.first)
    elseif not inspect then
        M.ControlSchema.ForgetProjection(defaults, field.id)
    end
    edit.factory = (inspect or edit.reset) and M.UnitSectionsShared.FactoryProfile() or EMPTY
    if auraKeys[field.id] then Auras(edit, field)
    elseif castKeys[field.id] then Castbars(edit, field)
    else Frames(edit, field) end
    if inspect then return end
    M.FrameDefaultsOwn.Wrote(field)
    if edit.reset then
        if general.frameDefaults then
            general.frameDefaults[field.id] = nil
            if not next(general.frameDefaults) then general.frameDefaults = nil end
        end
        return
    end
    general.frameDefaults = defaults
    defaults[field.id] = value
end
Defaults.Project = Project
function Defaults.Slots(field, visit) Project(field, nil, false, nil, visit) end

local function Resolve(env)
    local setting = env.setting
    local field, key = setting, setting.savedKey
    local meta = M.ControlMeta("frame_defaults", "shared", field.id, "setting", { historyScope = false })
    local row = { field.kind, field.id, field.initial, field.args, meta = meta, setting = key,
        get = function() return Read(field) end, set = function(value) Project(field, value) end,
        customSetReason = "Propagates one default through the supported editors' native setters." }
    return { kind = field.kind, row = row, alwaysOn = true, switch = field.kind == "toggle",
        beforeBind = field.beforeBind, dependents = field.dependents }
end

-- A frame page declares the fields only to read them (EnsureFields): their All frames rows register on the first lookup of one.
local pendingRows
local function AddRow(control)
    if pendingRows == false then return M.EditorSpecs.AddRow(control, Resolve) end
    if not pendingRows then
        pendingRows = {}
        M.EditorSpecs.Late(function()
            for _, key in ipairs(pendingRows) do M.EditorSpecs.AddRow(key, Resolve) end
            pendingRows = false
        end, { rows = { "menu2.frame.defaults" } })
    end
    pendingRows[#pendingRows + 1] = control
end

local function Add(part, id, label, initial, group, rank, options, maximum, alias)
    -- A frame page may have declared the fields before the catalog (EnsureFields): its parts then take the same tables.
    local field = fields[id]
    if not (field and field.id == id) then
        local kind = maximum and "slider" or options and "dropdown" or "toggle"
        field = { id = id, kind = kind, initial = initial, args = { label, options, maximum, 1 } }
        field.alias, field.part, fields[id] = alias, part.key, field
        if alias then fields[alias] = field end
        local control = "menu2.frame.defaults.shared." .. id:gsub("([%l%d])([%u])", "%1.%2"):lower()
        AddRow(control)
        field.savedKey, field.control, field.key = "general.frameDefaults." .. id, control, control
        field.page, field.section, field.label = "frame_defaults", "frame_defaults", label
        field.group, field.detailGroup, field.basicRank = "look", group, rank
        field.frameDefault, field.scalarReset = true, true
    end
    part.settings[#part.settings+1] = field
    part.hasDefaults = true
    return field
end

-- Spread centered indicators across the two compact Party / Raid examples.
local groupIcons = {
    roleIcon = { 1, "role", "TANK" }, readyCheckIcon = { 2, "readyCheck", "ready" },
    assistIcon = { 2, "assist" }, summonIcon = { 1, "summon", 1 }, phaseIcon = { 2, "phase" },
}
local function Icons(icons, text)
    local byId = {}
    for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do byId[spec.value] = spec end
    local seen = {}
    local function Indicator(id, unit, group)
        local spec = unit or group
        if groupIcons[id] then groupIcons[id].spec = group end
        local show = unit and unit.show or group.enabled
        if seen[show] then return end
        seen[show] = true
        local isText = id:match("Text") or id == "statusAFKTimer" or unit and (unit.textIndicator or unit.statusTextState)
        local part = isText and text or icons
        local label = spec.text
        local basic = show == "showLevelIndicator" or show == "showClassTextIndicator"
            or show == "statusDeadTextEnabled" or show == "statusAFKTextEnabled"
            or id == "raidmarker" or id == "leader" or id == "roleIcon" or id == "readyCheckIcon"
        local initial = spec.defaultShow
        if initial == nil then initial = id ~= "roleIcon" end
        local function Property(key, other, title, initialValue, minimum, maximum, rank)
            local caption = title and M.Tr(label) .. " - " .. M.Tr(title) or label
            local field = Add(part, key, caption, initialValue, label, rank, minimum, maximum, other)
            field.indicator, field.groupOnly, field.unitOnly = id, not unit, not group
            return field
        end
        Property(show, group and group.enabled, nil, initial, nil, nil, basic and #part.settings + 1 or nil)
        local size = Property(spec.size, group and group.size, "Size", spec.defaultSize, 6, 48)
        local layer = Property(spec.layer, group and group.layer, "Layer", spec.defaultLayer, 0, 30)
        size.groupFallback, layer.groupFallback = group and group.defaultSize, group and group.defaultLayer
        local anchor = Property(spec.anchor, group and group.anchor, "Anchor", group and group.defaultAnchor or spec.defaultAnchor,
            group and M.GroupSpecs.STATUS_ICON_ANCHORS or spec.anchors)
        anchor.groupFallback = group and group.defaultAnchor
        Property(spec.x, group and group.x, "X", spec.defaultX or 0, -100, 100)
        Property(spec.y, group and group.y, "Y", spec.defaultY or 0, -100, 100)
        if group then byId[group.value] = nil end
    end
    local pairsById = { raidmarker = "raidMarker", leader = "leaderIcon", statusPvp = "pvpIcon",
        statusIncomingRes = "resurrectIcon", level = "levelText" }
    for _, name in ipairs(Units()) do
        for _, choice in ipairs(M.UnitPage.StatusValues(name)) do
            local id = choice.value
            Indicator(id, M.UnitPage.FindStatusSpec(name, id), byId[pairsById[id] or id])
        end
    end
    for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
        if byId[spec.value] then Indicator(spec.value, nil, spec) end
    end
end

local function Text(part, power)
    local label = part.label
    if power then Add(part, "showPowerText", "Show power text", true, label, 1, nil, nil, "showPower")
    else
        Add(part, "showHP", "Show health text", true, label, 1, nil, nil, "showHPText")
        Add(part, "healthTextDecimals", "Decimal percent", false, "Format").dependents = true
    end
    local modes = power and M.UnitPage.POWER_MODES or M.UnitPage.HP_MODES
    for _, side in ipairs({ "Left", "Center", "Right" }) do
        local mode = Add(part, (power and "powerText" or "text") .. side, side, side == "Right" and "CURPERCENT" or "NONE", side, nil, modes)
        local key = (power and "powerText" or "hpText") .. side
        mode.beforeBind = function(control)
            control._msuf2TextFormat = M.EditorSpecs.TextFormat("all frames", power, key .. "HidePercentSymbol")
        end
        Add(part, key .. "FontSize", M.Tr(side) .. " - " .. M.Tr("Font size"), 12, side, nil, 6, 48)
        Add(part, key .. "HidePercentSymbol", M.Tr(side) .. " - " .. M.Tr("Hide percent symbol"), false, side).dependents = true
    end
end

-- The status catalog is the largest part of this page. Build it once, on
-- first inspection, search, or when a saved default needs the mapping.
local function DeferStatus(icons, text)
    local i, t = icons.settings, text.settings
    icons.hasDefaults, text.hasDefaults = true, true
    icons.settings, text.settings = nil, nil
    loadStatus = function()
        setmetatable(icons, nil)
        setmetatable(text, nil)
        icons.settings, text.settings = i, t
        loadStatus = nil
        Icons(icons, text)
    end
    local mt = { __index = function(part, key)
        if key == "settings" then loadStatus() return part.settings end
    end }
    setmetatable(icons, mt)
    setmetatable(text, mt)
end

function Defaults.Attach(parts)
    local map = {}
    for _, part in ipairs(parts) do map[part.key] = part end
    local function Part(key, label)
        if map[key] then return map[key] end
        local part = { key = key, label = label or key, settings = {}, sharedSection = true, alwaysOn = true }
        parts[#parts+1], map[key] = part, part
        return part
    end
    local name = Part("Name")
    local fonts = map["Name and texts"].settings
    for i = #fonts, 1, -1 do
        local row = fonts[i]
        if row.savedKey:find("^general%.name") or row.savedKey == "general.shortenNames" or row.savedKey == "shortenNames" then
            table.insert(name.settings, 1, table.remove(fonts, i))
        end
    end
    M.UnitEditorSections.LinkNameFormat(name)
    Add(name, "showName", "Show name", true, "Name", 1)
    Add(name, "nameFontSize", "Font size", 14, "Name", nil, 6, 48)
    Text(Part("HP Text", "Health text"), false)
    Text(Part("Power Text", "Power text"), true)
    DeferStatus(Part("Status icons"), Part("Status text"))
    local cd = Part("Cooldown text")
    local auras = Part("Auras")
    for index, row in ipairs(auras.settings) do
        if row.savedKey == "auras3.shared.roundUpDurationText" then
            cd.settings[1] = table.remove(auras.settings, index)
            break
        end
    end
    Add(cd, "showCooldownText", "Show remaining time", true, "Cooldown", 1)
    Add(cd, "cooldownTextSize", "Cooldown text size", 14, "Cooldown", nil, 6, 24)
    Add(cd, "cooldownDecimalSeconds", "Show decimals below (seconds)", 3, "Cooldown", nil, 0, 30)
    Add(cd, "cooldownTextAnchor", "Cooldown anchor", "CENTER", "Cooldown", nil, M.GroupSpecs.STATUS_ICON_ANCHORS)
    Add(auras, "groupIconSize", "Icon size", 24, "Layout", nil, 10, 48)
    Add(auras, "showStackCount", "Stack count", true, "Stack count", 3)
    Add(auras, "stackTextSize", "Stack text size", 14, "Stack count", nil, 6, 24)
    local portrait = Part("Portrait")
    Add(portrait, "portraitMode", "Show portrait", false, "Portrait", 1)
    Add(portrait, "portraitRender", "Portrait type", "2D", "Portrait", nil, M.ValueTextPairs("2D=2D|3D=3D|CLASS=Class"))
    Add(portrait, "portraitSizeOverride", "Size", 0, "Portrait", nil, 0, 128)
    Add(portrait, "portraitShape", "Shape", "SQUARE", "Portrait", nil, M.ValueTextPairs("SQUARE=Square|CIRCLE=Circle|ROUNDED=Rounded|DIAMOND=Diamond"))
    local cast = Part("Castbar")
    Add(cast, "castHeight", "Height", 18, "Castbar", nil, 6, 80)
    Add(cast, "castIcon", "Show icon", true, "Castbar", 1)
    Add(cast, "castName", "Spell name", true, "Castbar", 2)
    Add(cast, "castTime", "Cast time", true, "Castbar", 3)
    for _, keys in pairs(M.UnitPage.CASTBAR_FIELDS) do
        for id, slot in pairs(castKeys) do fields["general." .. keys[slot]] = fields[id] end
    end
end

-- A frame page reads the fields its rows map to, not the All frames catalog: declared on two empty parts, the catalog's
-- parts take the same tables later (Add). The status fields follow on the first status row (Field).
local function EnsureFields()
    if not fields.showName then Defaults.Attach({ { key = "Name and texts", settings = {} }, { key = "Auras", settings = {} } }) end
end

-- The frames of an All frames row with the slots they follow and own, from the same inspection as a write.
local function Recipients(field)
    local follows, overrides = {}, {}
    local counts = M.FrameDefaultsOwn.Counts(field)
    local function Collect(entries)
        for _, entry in ipairs(entries) do
            local seen = counts[entry.value]
            if seen then
                local name = M.Tr(entry.text)
                -- Different aura lanes and numbered units can follow different defaults.
                local function Include(list, n)
                    if n > 0 then
                        list[#list + 1] = n == seen.total and name or M.Format("%s (%s)", name, n .. "/" .. seen.total)
                    end
                end
                Include(follows, seen.total - seen.own)
                Include(overrides, seen.own)
            end
        end
    end
    Collect(M.EditorShell.Module("unitframes").adapter.ScopeTabs())
    Collect(M.GroupSpecs.SCOPE_VALUES)
    return follows, overrides
end

local function Exceptions(field)
    local _, overrides = Recipients(field)
    if #overrides > 0 then return M.Tr("Overrides") .. " - " .. table.concat(overrides, ", ") end
end

-- Resolve recipients on demand, only for the hovered Apply to all choice.
local function ScopeTooltip(item)
    local follows, overrides = Recipients(fields[item.value])
    local text = M.Format("Applies to: %s", #follows > 0 and table.concat(follows, ", ") or M.Tr("None"))
    if #overrides > 0 then
        text = text .. "\n" .. M.Tr("Overrides") .. " - " .. table.concat(overrides, ", ")
    end
    return text
end

-- A fresh profile can already have visible portraits before its first shared edit.
-- Report only a difference in visibility. Changing sides alone is not a mismatch.
local function PortraitNote(db, setting)
    local shown, names = Read(setting), {}
    local function Inspect(key, label)
        local side = db[key] and db[key].portraitMode
        local visible = side == "LEFT" or side == "RIGHT"
        if db[key] and visible ~= shown then names[#names + 1] = M.Tr(label) end
    end
    for _, entry in ipairs(M.EditorShell.Module("unitframes").adapter.ScopeTabs()) do Inspect(entry.value, entry.text) end
    Inspect("gf_party", "Party")
    if #names == 0 then return end
    local last = table.remove(names)
    local list = #names > 0 and M.Format("%s and %s", table.concat(names, ", "), last) or last
    return M.Format(shown and "Still off for %s" or "Still on for %s", "|cff67dfcf" .. list .. "|r")
end

-- A row of a frame page against the All frames value, saved or what most frames use: the same own rule as the All frames page.
-- A row that follows an unsaved value keeps no note, as before.
function Defaults.Origin(setting)
    local db = MSUF_DB
    if not (db and db.general) then return end
    if setting.frameDefault and setting.id == "portraitMode" then return PortraitNote(db, setting) end
    local values = db.general.frameDefaults
    if setting.frameDefault then
        if values and values[setting.id] ~= nil then return Exceptions(setting) end
        return
    end
    EnsureFields()
    local field = Field(setting)
    if not field then return end
    local own = M.FrameDefaultsOwn.Owns(field, setting.savedKey)
    if not own and not (values and values[field.id] ~= nil) then return end
    local label = M.Tr("All frames") .. " ›"
    if own then label = M.Tr("Custom") .. " - " .. label end
    if not field.destination then field.destination = { scope = "all frames", part = field.part, key = field.key } end
    return label, field.destination
end

-- One explicit exception at a time. Scope the confirmation to the visible part and
-- captured profile so changing pages or switching profile cannot redirect the edit.
function Defaults.Apply(ui, button)
    local part, db = ui.partByKey[ui.inspectedKey], M.EnsureDB()
    local choices = {}
    for _, row in ipairs(part.settings) do
        if row.frameDefault then
            choices[#choices+1] = { value = row.id, text = M.Tr(row.label), tooltipTitle = row.label, tooltip = ScopeTooltip }
        end
    end
    if #choices == 0 then return end
    button._msuf2DropdownPreferredWidth = 300
    M.Widgets.OpenDropdown(button, choices, nil, function(id)
        local field = fields[id]
        local function Active()
            return M.activeKey == "frame_defaults" and M.EnsureDB() == db and ui.inspectedKey == part.key
                and ui.body:IsVisible() and not M.BlockCombatAction()
        end
        if not field or not Active() then return end
        local value = Read(field)
        local display = type(value) == "boolean" and M.Tr(value and "On" or "Off") or tostring(value)
        for _, choice in ipairs(field.kind == "dropdown" and field.args[2] or {}) do
            if choice.value == value then display = M.Tr(choice.text) end
        end
        local label = M.Tr(field.label) .. " - " .. display
        local exceptions = Exceptions(field)
        M.ShowPrompt("MSUF2_FRAME_DEFAULT_FIELD", {
            text = label .. (exceptions and "\n" .. exceptions or "") .. "\n" .. M.Tr("Replace custom values for this setting on all supported frames?"),
            onAccept = function()
                if not Active() or value ~= Read(field) then return false end
                M.RunWithHistory(label, "framedefaults:" .. id, function() Project(field, value, true) end)
                ui:RefreshSelection()
                if ui.sharedSample then ui.sharedSample:RequestRefresh() end
                return true
            end,
        })
    end)
end

-- The rows of a part a pushed field reaches, found once per part: the fields are complete once EnsureFields ran.
local reached = setmetatable({}, { __mode = "k" })
local function Custom(part)
    local rows = reached[part]
    if not rows then
        rows = {}
        for _, setting in ipairs(part.settings) do
            local field = Field(setting)
            if field then rows[#rows + 1] = { setting, field } end
        end
        reached[part] = rows
    end
    local items
    for _, row in ipairs(rows) do
        local setting, field = row[1], row[2]
        local key = setting.savedKey
        if M.FrameDefaultsOwn.Owns(field, key) then
            items = items or {}
            items[#items+1] = { value = #items+1, text = M.Tr(setting.label), field = field, key = key }
        end
    end
    return items
end

function Defaults.LocalAction(ui, part, actions)
    if not (MSUF_DB and MSUF_DB.general) then return actions end
    EnsureFields()
    local items = Custom(part)
    if not items then return actions end
    local out = {}
    for k,v in pairs(actions or {}) do out[k] = v end
    out[#out+1] = { label = "Use All frames", click = function(button)
        local scope, db = ui.scope, M.EnsureDB()
        M.Widgets.OpenDropdown(button, items, nil, function(index)
            local choice = items[index]
            if not choice or scope ~= ui.scope or ui.inspectedKey ~= part.key or db ~= M.EnsureDB()
                or not ui.body:IsVisible() or M.BlockCombatAction() then return end
            M.RunWithHistory(M.Tr("Use All frames"), "framedefaults:inherit:" .. choice.field.id, function()
                Project(choice.field, Read(choice.field), true, choice.key)
            end)
            ui:RefreshSelection()
        end)
    end }
    return out
end

-- Apply saved defaults to the sample only. No local overrides are copied into it.
function Defaults.RestoreSample(conf, base)
    for id in pairs(conf) do
        if fields[id] then conf[id] = base[id] end
    end
end
function Defaults.Sample(conf, db)
    local values = db.general and db.general.frameDefaults
    if not values then return end
    for id, value in pairs(values) do
        if loadStatus and not fields[id] then loadStatus() end
        local field = fields[id]
        if field and not field.groupOnly and not auraKeys[id] and not castKeys[id] then
            if id == "portraitMode" then value = value and "LEFT" or "OFF" end
            conf[id] = value
        end
    end
end

local iconLayout = {}
function Defaults.SampleGroupIcons(frame, index, active)
    if active and loadStatus then loadStatus() end
    local values = active and Values() or false
    for id, sample in pairs(groupIcons) do
        if sample[1] == index then
            local spec = sample.spec
            if active and spec and Read(fields[spec.enabled], values) then
                local cfg = iconLayout
                cfg.size, cfg.layer = Read(fields[spec.size], values), Read(fields[spec.layer], values)
                cfg.anchor = Read(fields[spec.anchor], values)
                cfg.x, cfg.y = Read(fields[spec.x], values), Read(fields[spec.y], values)
                local icon = MSUF.UFStatusRuntime.LayoutSampleIcon(frame, id, cfg)
                local texture, l, r, t, b = MSUF.GF.GetStatusIconTexture("BLIZZARD", sample[2], sample[3])
                icon:SetTexture(texture)
                icon:SetTexCoord(l, r, t, b)
                icon:Show()
            elseif frame[id] then
                frame[id]:Hide()
            end
        end
    end
end

function Defaults.AuraSample(cfg)
    local values = Values()
    if not values then return end
    for id, key in pairs(auraKeys) do
        if values[id] ~= nil then cfg[key == "showCooldown" and "showTimers" or key] = values[id] end
    end
end

function Defaults.Reset(db)
    -- The flags older versions kept for frames set apart (true only, no values): the own rule no longer reads them.
    db.general.frameDefaultOverrides = nil
    local values = db.general.frameDefaults
    if not values then return end
    if not fields.showName then M.EditorShell.Module("framedefaults").adapter.Parts("all frames") end
    if loadStatus then loadStatus() end
    for id in pairs(values) do
        local field = fields[id]
        if field then Project(field, field.initial) end
    end
    -- Keep each baseline so a group with a different factory value still follows the next edit.
    return function(key)
        local field = fields["general." .. key]
        return field and values[field.id] ~= nil
    end
end
