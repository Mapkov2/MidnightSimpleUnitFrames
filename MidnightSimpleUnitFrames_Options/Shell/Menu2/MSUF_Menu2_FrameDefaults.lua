-- Shared scalar defaults are projected on edit through the same controls as local edits.
-- No extra profile lookup in frame updates, aura filtering, timers or combat.
local _, MSUF = ...
local M = MSUF.MSUF2
local Defaults, fields, sampled = {}, {}, {}
M.FrameDefaults = Defaults

local EMPTY = {}
local function Values()
    return M.EnsureDB().general.frameDefaults
end

-- The All frames value a row and the samples show: the saved one, else what most frames use (FrameDefaultsOwn).
local function Read(field)
    local values = Values()
    if values and values[field.id] ~= nil then return values[field.id] end
    return M.FrameDefaultsOwn.Value(field)
end

-- A slot's value: the saved one, else the factory profile's, the field's fallback, its initial value. FACTORY reads the factory
-- profile at the slot's path, so a page whose slots are all saved never decodes it.
local FACTORY = {}
local function Effective(path, current, factory, fallback, initial)
    if current ~= nil then return current end
    if factory == FACTORY then factory = M.UnitEditorReset.Read(M.UnitSectionsShared.FactoryProfile() or EMPTY, path) end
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
        edit.inspect(edit.scope, path, Effective(path, current, factory, fallback, edit.initial))
        return false
    end
    return not edit.own[path] and current ~= edit.value
end

-- Visibility is only one part of portraitMode. A toggle must leave the
-- chosen side alone, as the native switches do.
local function Portrait(edit, scope, conf)
    local side = conf.portraitMode
    local visible = side == "LEFT" or side == "RIGHT"
    if not Change(edit, scope .. ".portraitMode", visible) then return end
    local mode = M.UnitPage.SwitchPortrait(conf, edit.value)
    if scope == "gf_party" then
        conf.portraitMode = mode
        M.GroupPage.QueueGF("party", "visual")
    else
        M.UnitPage.SetPortraitValue(scope, "portraitMode", mode)
    end
end

local function IndicatorValue(edit, conf, key)
    if not edit.project then return edit.value end
    -- Restore projected slots. A frame that only just joined the shared value has no projection and follows this edit.
    return M.ControlSchema.ProjectedValue(conf, key, not edit.reset, edit.value, not edit.first)
end
-- What a frame shows in a slot that is not saved, read as its page reads it: a text slot takes its frame's text size, a unit frame's
-- name size the shared one, its indicators the older or shared key, then their own default. A write compares the saved value.
local function Shown(edit, field, scope, key, current, spec)
    if not edit.inspect then return current end
    if field.slot then return M.FrameDefaultsOwn.SlotSize(scope, field.slot, key, edit.db) end
    if key == "nameFontSize" and not scope:find("^gf_") then return M.EditorSpecs.UnitTextSize(scope, key, edit.db) end
    if spec and key == spec.show then return M.UnitPage.StatusEnabled(scope, spec, edit.db) end
    local name = spec and field.status
    if not name then return current end
    if name == "Size" then return M.UnitPage.ReadStatusSize(scope, spec, edit.db) end
    local read = name == "Anchor" and M.UnitPage.ReadStatusString or M.UnitPage.ReadStatusNumber
    return read(scope, key, spec["default" .. name], spec["legacy" .. name], edit.db)
end
local function GroupChange(edit, field, scope)
    local key = field.alias or field.id
    local conf = edit.inspect and (edit.db["gf_" .. scope] or {}) or M.GroupPage.Conf(scope)
    local current = Shown(edit, field, "gf_" .. scope, key, conf[key])
    if key == "portraitMode" then return Portrait(edit, "gf_" .. scope, conf) end
    if key == "showPower" then current = MSUF.GF.IsPowerTextEnabled(scope, conf) end
    -- A role icon with every role filtered out draws nothing: it shows Off (SetRoleIcon turns the roles on with it).
    if key == "roleIcon" and current ~= false and conf.roleIconShowTank == false and conf.roleIconShowHealer == false
        and conf.roleIconShowDPS == false then current = false end
    -- An unsaved group slot shows the group frames' own default (GF.EnsureDB fills it in), not the factory profile's.
    if not Change(edit, "gf_" .. scope .. "." .. key, current, MSUF.GF.GetDefault(scope, key), field.groupFallback) then return end
    local value = IndicatorValue(edit, conf, key)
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
            local conf = edit.db[scope]
            if conf and key == "portraitMode" then Portrait(edit, scope, conf)
            elseif conf and Change(edit, scope .. "." .. key, Shown(edit, field, scope, key, conf[key], spec), FACTORY) then
                if spec then
                    local value = IndicatorValue(edit, conf, key)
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
                GroupChange(edit, field, name)
            end
        end
    end
end

local castKeys = { castHeight = "h", castIcon = "icon", castName = "text", castTime = "time" }
local function Castbars(edit, field)
    local general = edit.db.general
    for _, unit in ipairs(Units()) do
        edit.scope = unit
        local keys = M.UnitPage.CASTBAR_FIELDS[unit]
        local key = keys and keys[castKeys[field.id]]
        if key and Change(edit, "general." .. key, general[key], FACTORY) then
            general[key] = edit.value
            M.ApplyService.RequestCastbarUnit(unit, "MSUF2_FRAME_DEFAULTS")
        end
    end
end

local auraKeys = { showCooldownText = "showCooldown", cooldownTextSize = "cooldownSize",
    cooldownTextAnchor = "cooldownAnchor", cooldownDecimalSeconds = "cooldownDecimalSeconds",
    showStackCount = "showStacks", stackTextSize = "stackSize", groupIconSize = "size" }
-- Run on the private factory profile so the warning and the reset use the same lane and container defaults.
function Defaults.BossAuras(profile, preview)
    local model, current = M.AurasParts.Model, profile.auras3
    local values, projected = profile.general.frameDefaults or EMPTY, false
    for id in pairs(auraKeys) do
        if values[id] ~= nil then
            local suffix = id:sub(1,1):upper() .. id:sub(2)
            model.WriteValue("boss", "buff" .. suffix, values[id])
            model.WriteValue("boss", "debuff" .. suffix, values[id])
            projected = true
        end
    end
    local containers, displays = current.customContainers, current.customDisplays
    local saved = preview and containers and containers.perUnit and containers.perUnit.boss
    local legacy = displays and displays.shared and displays.shared.items
    local styles = current.shared and current.shared.specialStyles
    -- Settle old shared inputs against factory data so a later read cannot import them again.
    if legacy and #legacy > 0 then model.CustomContainers("boss", true) end
    for index = 1, model.CustomContainerMax() do
        if projected or (index == 4 and styles and styles.targetDots) or (saved and saved.items and saved.items[index]) then
            local item = model.CustomContainer("boss", index, true)
            for id, key in pairs(auraKeys) do
                if values[id] ~= nil then item.placed[key] = values[id] end
            end
        end
    end
end

-- Raid and Mythic raid share the lanes' text style (the aura rows write both and read Raid's): a release of one takes the other's
-- slot along. The icon size is each one's own.
local RAID_PAIR = { raid = "mythicraid", mythicraid = "raid" }
local function Partner(edit, group, key)
    if key == "size" or not (edit.only or edit.frame) then return end
    for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
        if entry.value == RAID_PAIR[group] then return M.GroupPage.Conf(entry.value) end
    end
end
local function GroupAuras(edit, group, id)
    if edit.only and not edit.only:find("gf_" .. group .. ".", 1, true) then return end
    if edit.frame and edit.frame ~= group then return end
    edit.scope = group
    local conf = edit.inspect and (edit.db["gf_" .. group] or {}) or M.GroupPage.Conf(group)
    local auras = conf.auras or {}
    if not edit.inspect then conf.auras = auras end
    local key, changed = auraKeys[id], false
    local partner = Partner(edit, group, key)
    for _, lane in ipairs({ "buff", "debuff", "externals" }) do
        local record = auras[lane] or {}
        if not edit.inspect then auras[lane] = record end
        local path = "gf_" .. group .. ".auras." .. lane .. "." .. key
        if Change(edit, path, record[key], FACTORY) then
            record[key], changed = edit.value, true
            if partner then
                partner.auras = partner.auras or {}
                partner.auras[lane] = partner.auras[lane] or {}
                partner.auras[lane][key] = edit.value
            end
        end
    end
    if partner and changed then M.GroupPage.QueueGF(RAID_PAIR[group], "auras") end
    local indicators = conf.spellIndicators or {}
    local style = indicators.style or {}
    if not edit.inspect then conf.spellIndicators, indicators.style = indicators, style end
    if key == "showCooldown" then key = "showCooldownText" end
    if key ~= "size" and Change(edit, "gf_" .. group .. ".spellIndicators.style." .. key, style[key], FACTORY) then
        style[key], changed = edit.value, true
    end
    if changed then M.GroupPage.QueueGF(group, "auras") end
end

local laneDefaults
local function Auras(edit, field)
    local model, id = M.AurasParts.Model, field.id
    local suffix, key = id:sub(1,1):upper() .. id:sub(2), auraKeys[id]
    -- The editor displays boss1 / arena1, but a normal edit writes the entire family.
    -- Rejoin equal siblings for that lane, keeping individually customized units.
    local lane = edit.only and edit.only:match("^auras3%.perUnit%.%a+1%.(.+)$")
    local original
    if lane then original = M.UnitEditorReset.Read(edit.db, edit.only) end
    -- An unsaved lane slot shows the lane's own default on its page and on the frame, not the factory profile's value.
    laneDefaults = laneDefaults or MSUF.MSUF_Auras3.LaneKeySchema.SeedDefaults()
    local function Accept(unit, record, area, prop)
        local current = record[area] and record[area][prop]
        local sibling = lane and current == original and lane == area .. "." .. prop
        return Change(edit, "auras3.perUnit." .. unit .. "." .. area .. "." .. prop, current, laneDefaults[prop], nil, sibling)
    end
    if edit.only and edit.only:match("^gf_") then
        return GroupAuras(edit, edit.only:match("^gf_([^.]+)"), id)
    end
    local owner = edit.only and edit.only:match("%.perUnit%.(%a+)")
    for _, unit in ipairs(Units()) do
        if (not owner or owner == unit) and (not edit.frame or edit.frame == unit)
            and model.UnitSupported(unit) and not unit:match(".target$") then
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
                    if not edit.inspect then item = model.CustomContainer(unit, index, edit.only == path) end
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

local function Over(record, key, value)
    return setmetatable({}, { __index = function(_, name)
        if name == key then return value end
        return record[name]
    end })
end
-- An edited indicator can be unsaved again when every frame that follows All frames would show the new value without it. What they
-- inherit may have changed since the first edit, so it is read now, from the profile as the release would leave it.
local function CanRelease(edit, field)
    local value, joined, unset = edit.value, false, false
    local released = setmetatable({ general = Over(edit.db.general, "frameDefaults") }, { __index = function(db, owner)
        local record, key = edit.db[owner], owner:find("^gf_") and field.alias or field.id
        if not record or edit.own[owner .. "." .. key] then return record end
        local old, projected = M.ControlSchema.OriginalValue(record, key)
        joined, unset = joined or not projected, unset or projected and old == nil
        if not projected then old = value end
        db[owner] = Over(record, key, old)
        return db[owner]
    end })
    local shown = M.FrameDefaultsOwn.Inspect(field, released)
    if shown.value ~= value then return false end
    for path in pairs(shown.own) do
        if not edit.own[path] then return false end
    end
    -- A frame that joined All frames has no value to go back to. It would stay behind when the unsaved ones move with the setting
    -- they inherit, and a reset could not reach it.
    return not (joined and unset) or value == M.FrameDefaultsOwn.FactoryValue(field)
end

-- force writes every slot (only: one saved path; frame: one frame, as FrameDefaultsOwn.Release does); inspect(scope, path,
-- value) reads each slot of source (the live profile without one) and writes nothing.
local function Project(field, value, force, only, inspect, frame, source)
    local db = source or M.EnsureDB()
    local general = db.general
    local edit = { value = value, inspect = inspect, db = db, force = force, only = only, frame = frame, initial = field.initial,
        first = not general.frameDefaults or general.frameDefaults[field.id] == nil }
    if not force and not inspect then edit.own = M.FrameDefaultsOwn.Prepare(field) end
    -- Custom Text takes the All frames word along: a slot it reaches never shows a word it kept from an earlier choice.
    local word = value == "CUSTOMTEXT" and field.word and Read(field.word)
    -- An unsaved indicator follows the value shown by most frames. Only returning to that value releases the edit.
    local defaults = general.frameDefaults or {}
    edit.project = field.indicator and (field.kind == "slider" or field.kind == "toggle") and not force and not only and not inspect
    edit.project = edit.project and not (edit.first and value == M.FrameDefaultsOwn.Value(field))
    if edit.project then
        edit.reset = not edit.first and M.ControlSchema.OriginalValue(defaults, field.id) == nil and CanRelease(edit, field)
        M.ControlSchema.ProjectedValue(defaults, field.id, not edit.reset, value, not edit.first)
    elseif not inspect then
        M.ControlSchema.ForgetProjection(defaults, field.id)
    end
    if auraKeys[field.id] then Auras(edit, field)
    elseif castKeys[field.id] then Castbars(edit, field)
    else
        Frames(edit, field)
        if word then
            edit.value, edit.only = word, only and only .. "Custom"
            Frames(edit, field.word)
        end
    end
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
    if word then defaults[field.word.id] = word end
end
Defaults.Project = Project
function Defaults.Slots(field, visit, source) Project(field, nil, false, nil, visit, nil, source) end

local function Resolve(env)
    local setting = env.setting
    local field, key = setting, setting.savedKey
    local meta = M.ControlMeta("frame_defaults", "shared", field.id, "setting", { historyScope = false })
    local row = { field.kind, field.id, field.initial, field.args, meta = meta, setting = key,
        get = function() return Read(field) end, set = function(value)
            Project(field, value)
            if field.indicator then
                local page = M.cache[M.activeKey]
                local sample = page and page.editorUI and page.editorUI.sharedSample
                if sample then
                    sample.statusFocus = not field.groupOnly and field.indicator or nil
                    sample:RequestRefresh()
                end
            end
        end,
        customSetReason = "Propagates one default through the supported editors' native setters." }
    return { kind = field.kind, row = row, alwaysOn = true, switch = field.kind == "toggle",
        readLabel = field.readLabel, writeLabel = field.writeLabel,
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
    -- Defaults.Sample draws every field but those of auras and castbars, whose samples paint themselves.
    local field, drawn = fields[id], not auraKeys[id] and not castKeys[id]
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
        if drawn then sampled[#sampled + 1] = field end
    end
    part.settings[#part.settings+1] = field
    part.hasDefaults = true
    part.sampled = part.sampled or drawn
    return field
end

-- Icons the engine never paints on a sample's own frame: Elite on the dummy (0), a Player frame, and the group icons, spread
-- across the two compact Party / Raid examples because they stand centered. { sample, icon type, variant, region }
local sampleIcons = {
    eliteicon = { 0, "elite", "ELITE", "eliteIcon" },
    roleIcon = { 1, "role", "TANK" }, readyCheckIcon = { 2, "readyCheck", "ready" },
    assistIcon = { 2, "assist" }, summonIcon = { 1, "summon", 1 }, phaseIcon = { 2, "phase" },
}
-- An unsaved slot of field shows the value of source (Shown): a write of source changes what field shows, too
-- (FrameDefaultsOwn.Wrote), and its row in the same section is read again.
local function Inherits(field, source)
    if not source then return end
    source.heirs = source.heirs or {}
    source.heirs[#source.heirs + 1] = field
    source.dependents = source.dependents or source.part == field.part
end
local function Icons(icons, text)
    local byId = {}
    for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do byId[spec.value] = spec end
    local seen = {}
    local function Indicator(id, unit, group)
        local spec = unit or group
        local show = unit and unit.show or group.enabled
        local sample = sampleIcons[id]
        if sample then sample.spec, sample.show = spec, show end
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
            field.status = title
            if unit and title then
                local nameSize = title == "Size" and (isText or unit.inlineName) and fields.nameFontSize
                Inherits(field, nameSize)
                Inherits(field, fields[unit["legacy" .. title]])
            end
            return field
        end
        Property(show, group and group.enabled, nil, initial, nil, nil, basic and #part.settings + 1 or nil)
        local size = Property(spec.size, group and group.size, "Size", spec.defaultSize, 6, 48)
        local layer = Property(spec.layer, group and group.layer, "Layer", spec.defaultLayer, 1, 30)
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

-- The word a slot shows as Custom Text: no row of its own (its mode's row edits it), but a field like any other, so the samples and
-- a reset take it along. A frame owns or follows both as one value (FrameDefaultsOwn).
local function Word(mode)
    if mode.word then return end
    local id = mode.id .. "Custom"
    local word = { id = id, part = mode.part, initial = "", kind = "textinput", frameDefault = true, wordOf = mode }
    fields[id], mode.word, sampled[#sampled + 1] = word, word, word
    mode.readLabel = function() return Read(word) end
    -- The box shows only while the row shows Custom Text: a typed word saves the choice too, as a pick saves the word, so a reset takes
    -- both back.
    mode.writeLabel = function(value)
        Project(word, value)
        Values()[mode.id] = "CUSTOMTEXT"
    end
end

local function Text(part, power)
    local label = part.label
    if power then Add(part, "showPowerText", "Show power text", true, label, 1, nil, nil, "showPower")
    else
        Add(part, "showHP", "Show health text", true, label, 1, nil, nil, "showHPText")
        Add(part, "healthTextDecimals", "Decimal percent", false, "Format").dependents = true
    end
    local modes = { unpack(power and M.UnitPage.POWER_MODES or M.UnitPage.HP_MODES) }
    modes[#modes + 1] = { value = "CUSTOMTEXT", text = "Custom Text" }
    for _, side in ipairs({ "Left", "Center", "Right" }) do
        local mode = Add(part, (power and "powerText" or "text") .. side, side, side == "Right" and "CURPERCENT" or "NONE", side, nil, modes)
        local key = (power and "powerText" or "hpText") .. side
        Word(mode)
        mode.beforeBind = function(control)
            control._msuf2TextFormat = M.EditorSpecs.TextFormat("all frames", power, key .. "HidePercentSymbol")
        end
        Add(part, key .. "FontSize", M.Tr(side) .. " - " .. M.Tr("Font size"), 12, side, nil, 6, 48).slot = power and "power" or "hp"
        Add(part, key .. "HidePercentSymbol", M.Tr(side) .. " - " .. M.Tr("Hide percent symbol"), false, side).dependents = true
    end
end

-- The status catalog is the largest part of this page. Build it once, on
-- first inspection, search, or when a saved default needs the mapping.
local function DeferStatus(icons, text)
    local i, t = icons.settings, text.settings
    icons.hasDefaults, text.hasDefaults = true, true
    icons.sampled, text.sampled = true, true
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
-- A frame page declares them on its first row, whatever it maps to (FrameDefaultsOwn.Of): at its open, not on a later part.
Defaults.Declare = EnsureFields

-- The pushed field a frame page's row edits (fixed once the fields exist), nil for any other row. known: a status row does not
-- build the status catalog; it answers nil, true (not decided) until something else did.
function Defaults.FieldOf(setting, known)
    EnsureFields()
    if known and loadStatus and (setting.section == "status_icons" or setting.section == "sicons") then return nil, true end
    return Field(setting)
end

-- Fills the conf of a sample's scene: its base under what is saved for All frames, never a frame's own value. An unsaved field counts while the
-- open step (home) lists its row, at the value that row shows, so the sample agrees with the rows beside it; elsewhere the base
-- keeps the dummy calm. The group icons stand in the center of the compact Party / Raid tiles, so they show in their step only; of
-- the other unsaved fields a tile takes the texts the rows turn off, its layout stays compact. room: how many values not learned yet
-- (FrameDefaultsOwn) it may read now; any other stays as drawn last. Returns whether conf changed and whether a value was left out.
function Defaults.Sample(scene, sample, room)
    local conf, base, compact, home, parts = scene.conf, scene.base, scene.compact, sample.home, sample.ui.partByKey
    local values, changed, waits, Own = Values() or EMPTY, false, false, M.FrameDefaultsOwn
    if loadStatus and home and home.partSet[parts["Status icons"]] then loadStatus() end
    for id in pairs(values) do
        if loadStatus and not fields[id] then loadStatus() end
    end
    for _, field in ipairs(sampled) do
        if compact or not field.groupOnly then
            local id = field.id
            local listed, value = home and home.partSet[parts[field.part]], values[id]
            local known = true
            if field.groupOnly and not listed then value = nil
            elseif value == nil and listed and (field.groupOnly or not compact or base[id] == true) then
                known, value = Own.Learned(field)
                if not known and room > 0 then known, value, room = true, Read(field), room - 1 end
            end
            if not known then waits = true
            else
                if value == nil then value = base[id]
                elseif id == "portraitMode" then value = value and "LEFT" or "OFF" end
                if conf[id] ~= value then conf[id], changed = value, true end
            end
        end
    end
    return changed, waits
end

local iconLayout = {}
function Defaults.SampleIcons(frame, conf, index)
    for id, sample in pairs(sampleIcons) do
        if sample[1] == index then
            local spec, region = sample.spec, sample[4] or id
            if spec and conf[sample.show] then
                local cfg = iconLayout
                cfg.size, cfg.layer = conf[spec.size] or spec.defaultSize, conf[spec.layer] or spec.defaultLayer
                cfg.anchor = conf[spec.anchor] or spec.defaultAnchor
                cfg.x, cfg.y = conf[spec.x] or spec.defaultX or 0, conf[spec.y] or spec.defaultY or 0
                local icon = MSUF.UFStatusRuntime.LayoutSampleIcon(frame, region, cfg)
                local texture, l, r, t, b = MSUF.GF.GetStatusIconTexture("BLIZZARD", sample[2], sample[3])
                icon:SetTexture(texture)
                icon:SetTexCoord(l, r, t, b)
                icon:Show()
            elseif frame[region] then
                frame[region]:Hide()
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
    -- In the order of their declaration, a source before the rows that inherit it: those are released once it is back.
    for _, field in ipairs(sampled) do
        if values[field.id] ~= nil then Project(field, M.FrameDefaultsOwn.FactoryValue(field)) end
    end
    for id in pairs(values) do
        if auraKeys[id] or castKeys[id] then Project(fields[id], M.FrameDefaultsOwn.FactoryValue(fields[id])) end
    end
    -- Keep each baseline so a group with a different factory value still follows the next edit.
    return function(key)
        local field = fields["general." .. key]
        return field and values[field.id] ~= nil
    end
end
