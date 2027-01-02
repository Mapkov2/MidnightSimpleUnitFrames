local _, MSUF = ...
local M = MSUF.MSUF2
local Aura = {}
M.UnitEditorAuraRows = Aura

local appearanceParts = { buff = "Buffs", debuff = "Debuffs", playerDefensives = "Defensive Buffs",
    targetDots = "Dots on target", externals = "External Defensives" }
local function AppearanceLane(kind)
    return (kind == "debuff" or kind == "targetDots") and "debuff" or "buff"
end

-- The buttons that ended the 7.0 aura pages led to another screen of the menu. Each is a link row of the part that stands for
-- that page: { control, 7.0 page, label, the page key its click opens }. The row writes nothing (its click is Aura.OpenLink, run by
-- Specs/MSUF_Menu2_Specs_Tools.lua); its saved key is the menu's own.
local SKINS, UNIT_LINK = "auras.style.appearance.icon-skin.open", "auras.unit-workspace.open-aura-style"
local BLIZZARD_LINK = "auras.unit-workspace.open-blizzard-auras"
local GROUP_LINK = "menu2.gf_auras.auras.group-workspace.open-aura-style"
local STYLING_SKINS = { "menu2.auras3_styling." .. SKINS, "auras3_styling", "Open Icon Skins", "icon_skins" }
local ROUND_UP = "menu2.auras3_styling.auras.style.appearance.round-up-duration-text"
local function AddRounding(part, index, decimals)
    local row = { control = ROUND_UP, key = ROUND_UP, page = "auras3_styling", kind = "toggle",
        savedKey = "auras3.shared.roundUpDurationText", label = "Round Up Duration Text (Global)",
        group = "look", detailGroup = "Cooldown", section = "aura_countdown_rounding" }
    if decimals then
        row.key = ROUND_UP .. "\031" .. part.key
        row.detailGroup = decimals.detailGroup or "Cooldown"
        row.basics = decimals.basics
        if decimals.basicRank then row.basicRank = decimals.basicRank - 0.5 end
    else
        row.scalarReset = true
    end
    table.insert(part.settings, index, row)
end

-- The Group Frames link (gf_auras) is gone: it wrote nothing, and Group Frames are in the frame list (AF-B1, PLAN-B.md:76).
local SHARED_LINKS = { Auras = { STYLING_SKINS } }
-- A link stays in the Full list: the Basics of a unit's Buffs part hold the six rows the all-units test allows.
local function AddLink(part, control, page, label, opens, target)
    local row = { key = control .. "\031" .. part.key, control = control, savedKey = "menu.auraLinks",
        page = page, kind = "button", label = label, group = "look", detailGroup = "Look", opens = opens,
        openPart = target and target[1], openLane = target and target[2] }
    part.settings[#part.settings + 1] = row
    return row
end
-- Blizzard's minimap frames are independent of the MSUF aura lane switch. The Suite supplies
-- the optional layout action, while Player > Buffs / Debuffs always owns visibility.
local STYLE, HIDE = "auras.style.appearance.native-flow.weapon-enchants", "auras.style.appearance.blizzard-aura-frames.hide-"
local function BlizzardFrame(what, saved, label)
    local control = "menu2.auras3_styling." .. HIDE .. what
    return { key = control, control = control, page = "auras3_styling", kind = "toggle", savedKey = saved, label = label,
        group = "shown", detailGroup = "Blizzard frames", section = "aura_style_appearance_debuff_blizzard_aura_frames", outsidePart = true,
        scalarReset = true, factoryValue = false,
        aliases = { "menu2.auras3_buffs." .. HIDE .. what, "menu2.auras3_debuffs." .. HIDE .. what } }
end
function Aura.AddBlizzardFrames(parts)
    local open = MSUF.SuiteLink.PlayerAuraSettingsOpener()
    for _, part in ipairs(parts) do
        local rows = part.settings
        if part.key == "Buffs" then
            local control = "menu2.auras3_styling." .. STYLE
            rows[#rows + 1] = { key = control .. "\031auraStyleContainer\031buff", control = control, page = "auras3_styling",
                kind = "toggle", savedKey = "auras3.shared.showWeaponEnchants", label = "Weapon Enchants on Player", plainLabel = true,
                group = "shown", detailGroup = "Blizzard frames", section = "aura_style_appearance_buff_native_flow", scalarReset = true,
                prepareKind = "auraStyleContainer", prepareValue = "buff", aliases = { "menu2.auras3_buffs." .. STYLE } }
            rows[#rows + 1] = BlizzardFrame("buffs", "auras3.shared.hideBlizzardBuffFrame", "Hide Blizzard Buff Frame")
        elseif part.key == "Debuffs" then
            rows[#rows + 1] = BlizzardFrame("debuffs", "auras3.shared.hideBlizzardDebuffFrame", "Hide Blizzard Debuff Frame")
        end
        if open and (part.key == "Buffs" or part.key == "Debuffs") then
            local link = AddLink(part, "menu2.uf_player." .. BLIZZARD_LINK, "uf_player", "Customize Blizzard Auras")
            link.openSettings, link.outsidePart = open, true
        end
    end
end
-- Where the Global Aura Appearance button of each aura workspace part leads: the single global Auras part on Frame Defaults.
local WORKSPACE_APPEARANCE = {
    Buffs = { "Auras", "buff" }, Debuffs = { "Auras", "debuff" }, Externals = { "Auras", "buff" },
    ["Defensive Buffs"] = { "Auras" }, ["Dots on target"] = { "Auras" },
    ["Custom container 1"] = { "Auras" }, ["Custom container 2"] = { "Auras" }, ["Custom container 3"] = { "Auras" },
}
-- The spec keys of the link rows (a unit page's key drops "menu2.uf_<unit>.").
function Aura.LinkKeys()
    local keys, seen = { UNIT_LINK, GROUP_LINK, BLIZZARD_LINK }, {}
    for _, links in pairs(SHARED_LINKS) do
        for _, link in ipairs(links) do
            if not seen[link[1]] then
                seen[link[1]] = true
                keys[#keys + 1] = link[1]
            end
        end
    end
    return keys
end
-- The Global Aura Appearance button of a unit's or group's aura workspace, on every part that led from it in 7.0.
function Aura.AddAppearanceLinks(parts, page)
    local control = page:find("^gf_") and GROUP_LINK or "menu2." .. page .. "." .. UNIT_LINK
    for _, part in ipairs(parts) do
        local target = WORKSPACE_APPEARANCE[part.key]
        if target then AddLink(part, control, page, "Global Aura Appearance", "auras3_styling", target) end
        if target or part.key == "Spell indicators" then
            for index, row in ipairs(part.settings) do
                if row.control:match("%.cooldowndecimalseconds$") then
                    row.label = "Show decimals below (seconds)"
                    if MSUF.Client.IsRetail then AddRounding(part, index, row) end
                    break
                end
            end
        end
    end
end
-- The Suite resolves its own destination. Core links open a page or the matching All frames lane.
function Aura.OpenLink(setting)
    if setting.openSettings then return setting.openSettings() end
    local part = setting.openPart
    if not part then return M.SelectPage(setting.opens) ~= false end
    if setting.openLane then M.SetMenuStateValue("auraStyleGFLane", setting.openLane) end
    return M.EditorPilot.Open("all frames", part) ~= false
end

-- Consolidate global Aura Icon Style into the single Auras part on Frame Defaults (synced with Style > Icon Skins).
-- Legacy per-type appearance subparts are merged here so all aura types share one clean global look.
local LEGACY_APPEARANCE_PARTS = {
    Buffs = true, Debuffs = true, ["Defensive Buffs"] = true, ["Dots on target"] = true, ["External Defensives"] = true,
}
function Aura.ArrangeAppearance(parts)
    local byKey, styles, shapes, extraRows = {}, {}, {}, {}
    for _, part in ipairs(parts) do
        byKey[part.key] = part
        local remaining = {}
        local isLegacy = LEGACY_APPEARANCE_PARTS[part.key] == true
        for _, row in ipairs(part.settings) do
            if row.control:find(".auras.style.appearance.icon-style.", 1, true) then
                if row.page == "auras3_styling" then styles[#styles + 1] = row end
            elseif row.savedKey:find("auras3.shared.appearanceIconShapes.", 1, true) == 1 then
                shapes[row.prepareValue] = row
            elseif isLegacy then
                extraRows[#extraRows + 1] = row
            else
                remaining[#remaining + 1] = row
            end
        end
        part.settings = remaining
    end
    local aurasPart = byKey.Auras
    if not aurasPart then
        aurasPart = { key = "Auras", label = "Auras", settings = {} }
        parts[#parts + 1] = aurasPart
        byKey.Auras = aurasPart
    end
    aurasPart.appearanceKind = "all"
    -- 1. Global Icon Skin quick picker synced with Style > Icon Skins.
    local skinControl = "menu2.auras3_styling.auras.style.appearance.icon-skin.default"
    aurasPart.settings[#aurasPart.settings + 1] = {
        key = skinControl, control = skinControl, page = "auras3_styling",
        savedKey = "auras3.shared.iconSkinDefault.styleSkin", kind = "dropdown",
        label = "Icon Skin", group = "look", detailGroup = "Icon style",
        section = "aura_style_appearance_buff_icon_style", globalAuraStyle = true,
    }
    -- 2. Single global Icon Shape (writes across all aura types; legacy per-type shape controls alias to it).
    if shapes.buff then
        local shape = {}
        for k, v in pairs(shapes.buff) do shape[k] = v end
        local aliases = {
            "menu2.auras3_buffs.auras.style.lane.buff.auras3-icon-shape",
            "menu2.auras3_debuffs.auras.style.lane.debuff.auras3-icon-shape",
        }
        for _, choice in ipairs(M.SHARED_AURA_STYLE_CONTAINER_VALUES) do
            if choice.value ~= "buff" then
                aliases[#aliases + 1] = shape.control:gsub("%.lane%.buff%.", ".lane." .. choice.value:lower() .. ".")
            end
        end
        shape.key = shape.control .. "\031buff"
        shape.prepareKind, shape.prepareValue = "auraStyleContainer", "buff"
        shape.aliases = aliases
        shape.companionKey = "^auras3%.shared%.appearanceIconShapes%.[%w]+$"
        shape.label, shape.globalAuraStyle = "Icon Shape", true
        shape.section = "aura_style_appearance_buff_appearance_shape"
        shape.detailGroup = "Icon style"
        aurasPart.settings[#aurasPart.settings + 1] = shape
    end
    -- 3. Global Icon Border & Shadow controls (write across all aura types in 1 undo step).
    for _, row in ipairs(styles) do
        local field = assert(row.savedKey:match("%%%.(%w+)%$$"))
        local style = {}
        for k, v in pairs(row) do style[k] = v end
        style.key = row.control .. "\031buff"
        style.prepareKind, style.prepareValue, style.aliases = "auraStyleContainer", "buff", nil
        style.section = "aura_style_appearance_buff_icon_style"
        style.detailGroup, style.globalAuraStyle = "Icon style", true
        style.companionKey, style.savedKey = row.savedKey, "auras3.shared.appearanceIconStyles.buff." .. field
        aurasPart.settings[#aurasPart.settings + 1] = style
    end
    if MSUF.Client.IsRetail then AddRounding(aurasPart, #aurasPart.settings + 1) end
    M.EditorSpecs.AddAuraFontRows(aurasPart)
    -- 4. Any other row of a legacy part stays under the single Auras part (Blizzard's frames are Player's: AddBlizzardFrames).
    for _, row in ipairs(extraRows) do
        row.detailGroup = "Blizzard frames"
        aurasPart.settings[#aurasPart.settings + 1] = row
    end
    -- Remove the five duplicated per-type appearance parts from Frame Defaults.
    for i = #parts, 1, -1 do
        if LEGACY_APPEARANCE_PARTS[parts[i].key] then table.remove(parts, i) end
    end
    for key, links in pairs(SHARED_LINKS) do
        for _, link in ipairs(byKey[key] and links or {}) do
            AddLink(byKey[key], unpack(link))
            if link[3] == "Open Icon Skins" then
                local added = byKey[key].settings[#byKey[key].settings]
                added.aliases = {
                    "menu2.auras3_buffs." .. SKINS,
                    "menu2.auras3_debuffs." .. SKINS,
                }
                added.detailGroup = "Icon style"
            end
        end
    end
end

function Aura.AppearanceTarget(page, control, exact)
    if page == "auras3_styling" then
        local legacy = control:match("^menu2%.(auras3_%a+)%.auras%.style%.")
        if legacy == "auras3_buffs" or legacy == "auras3_debuffs" then page = legacy end
    end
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
    local skinOpen = suffix == "appearance.icon-skin.open"
    if skinOpen then return "menu2.auras3_styling.auras.style.appearance.icon-skin.open", nil end
    if suffix:find("appearance.countdown-text.", 1, true) == 1 or suffix:find("appearance.stack-text.", 1, true) == 1 then
        return "menu2.auras3_styling.auras.style." .. suffix, nil
    end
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
    if shape then return "menu2.auras3_styling.auras.style.lane.buff.auras3-icon-shape", "buff" end
    return "menu2.auras3_styling.auras.style." .. suffix, "buff"
end

function Aura.AppearanceActions(ui, part)
    local setting
    for _, s in ipairs(part.settings) do if s.section and s.section:match("_icon_style$") then setting = s break end end
    if not setting then return end
    local palette = M.EditorRows.PartPalette(ui, part)
    local function Open(button)
        if ui.scope ~= "all frames" or M.activeKey ~= ui.ctx.key or ui.inspectedKey ~= part.key or M.BlockCombatAction() then return end
        local options = M.AurasParts.IconStyleColorOptions(part.appearanceKind, function()
            if ui.sharedSample then ui.sharedSample:RequestRefresh() end
        end)
        local targets = options.getTargets()
        if palette then
            local extra, _, initial = palette.targets()
            for _, target in ipairs(extra) do targets[#targets + 1] = target end
            options.initialTarget = initial
        end
        options.maxTargets = #targets
        return M.Widgets.OpenContextColors(button, options, targets)
    end
    return { { label = "Icon border and shadow colors", palette = true, header = true, colors = palette and palette.colors, click = Open } }
end

local snapshot, stale, sourceProfile, sourceAuras, sourceGeneration
local ROOTS = { "auras3", "auras2", "general" }
-- Makes `target` equal a deep copy of `source` in the tables it already has: a drag rewrites the read copy on every tick, and a
-- fresh copy each time left about 100 KB of garbage per tick.
local function Mirror(source, target)
    for key in pairs(target) do
        if source[key] == nil then target[key] = nil end
    end
    for key, value in pairs(source) do
        if type(value) == "table" then
            local held = target[key]
            if type(held) ~= "table" then
                held = {}
                target[key] = held
            end
            Mirror(value, held)
        else
            target[key] = value
        end
    end
    return target
end
Aura.Mirror = Mirror
-- The All frames sample reads the shared lanes only. A setting row or a legacy migration needs the full copy.
local SAMPLE_ROOTS = { "auras3" }
local sampleOnly
local function ReadProfile(sharedSample)
    local db = MSUF_DB
    local generation = MSUF.MSUF_Auras3 and MSUF.MSUF_Auras3._runtimeConfigGen
    if not snapshot or stale or sourceProfile ~= db or sourceAuras ~= db.auras3 or generation ~= sourceGeneration
        or sampleOnly and not sharedSample then
        stale = true
        snapshot = snapshot or {}
        local lean = sharedSample and not snapshot.general and not snapshot.auras2 and not db.auras2
        for _, root in ipairs(lean and SAMPLE_ROOTS or ROOTS) do
            local source, held = db[root], snapshot[root]
            snapshot[root] = type(source) == "table" and Mirror(source, type(held) == "table" and held or {}) or source
        end
        -- The copy is as a new one again: the model normalizes it and seeds its defaults anew, though its tables are the old ones.
        snapshot.normalized, snapshot.previewIconStyles = nil, nil
        M.AurasParts.Model.InvalidateDefaultSeedCache()
        -- Marked current last: a rewrite that raised half way is done again by the next read.
        sampleOnly = lean
        sourceProfile, sourceAuras, sourceGeneration, stale = db, db.auras3, generation, false
    end
    return snapshot
end

function Aura.Release()
    sampleOnly = nil
    snapshot, stale, sourceProfile, sourceAuras, sourceGeneration = nil, nil, nil, nil, nil
end

-- The saved aura settings changed: the next read rewrites the copy it holds.
function Aura.Invalidate() stale = true end

-- The editor row guard's next frame (UnitEditorRows): a row call that raised left the aura view or the read profile set.
-- A write may have raised half way, so the next read rewrites the copy.
function Aura.Heal()
    local model = M.AurasParts.Model
    if M.editorAuraView == nil and model.editorReadProfile == nil then return end
    M.editorAuraView, model.editorReadProfile = nil, nil
    Aura.Invalidate()
end

-- The read copy the aura rows answer from, or nil while none is current (the part reset reads a row with one key cleared).
-- A table put into it must be a copy: the next read after a write writes into the tables the copy holds.
function Aura.Snapshot() return not stale and snapshot or nil end

function Aura.PreviewProfile(sharedSample)
    local profile = ReadProfile(sharedSample)
    if not profile.normalized then
        MSUF.MSUF_Auras3.NormalizeProfileDB(profile)
        profile.normalized = true
    end
    return profile
end

function Aura.PaintPreviewAuras(profile, paint, ...)
    local model, guard = M.AurasParts.Model, M.UnitEditorRows.Guard
    local prior = model.editorReadProfile
    model.editorReadProfile = profile
    if not guard.on then guard.Watch() end
    paint(...)
    model.editorReadProfile = prior
end

local function StoredItem(unit, index)
    local a = MSUF_DB and MSUF_DB.auras3
    local perUnit = a and a.customContainers and a.customContainers.perUnit
    local record = perUnit and perUnit[unit]
    return record and record.items and record.items[index]
end

Aura.StoredItem = StoredItem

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
    -- Defensive Buffs (player container 4) has no duration ceiling: the model clears it on every read
    -- (EnforcePlayerDefensiveContainer), so the slider could never keep a value.
    if setting.page == "uf_player" and setting.prepareValue == "custom4_filters" and setting.control:find("%.max%-duration$") then
        return false
    end
    local auraType = CustomType(setting)
    if setting.auraType then return auraType == setting.auraType end
    local field = auraType and setting.control:match("%.custom%-container%.filters%.([^%.]+)$")
    return not field or M.CustomAuraWorkspaceParts.EditorFilterAvailable(field, auraType)
end

local preparedFilters = setmetatable({}, { __mode = "k" })
-- The aura model keeps the boss and arena rules in the record of the first frame.
local STORED_UNIT = { boss = "boss1", arena = "arena1" }
function Aura.PrepareFilterHistory(setting)
    if setting.prepareKind ~= "unitAuraWorkspace" then return end
    local lane = setting.prepareValue:match("^(%a+)_filters$")
    local unit = setting.page:match("^uf_(.+)$")
    if (lane ~= "buff" and lane ~= "debuff") or not unit then return end
    local stored = STORED_UNIT[unit] or unit
    return function()
        local perUnit = MSUF_DB.auras3.perUnit
        local owner = perUnit and perUnit[stored]
        local ready = owner and preparedFilters[owner]
        if ready and ready[lane] and ready.filters == owner.filters and ready.blacklist == owner.blacklist then return end
        MSUF.History.MaterializeHistoryDefaults({ "auras3", "perUnit", stored }, function()
            local model = M.AurasParts.Model
            model.LaneFiltersEnabled(unit, lane)
            model.ReadBlacklistHidePermanent(unit, lane)
        end)
        perUnit = MSUF_DB.auras3.perUnit
        owner = perUnit and perUnit[stored]
        -- A client whose model keeps no record for this unit (pet on Classic) has no defaults to settle.
        if not owner then return end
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

-- mode "read" or "write" fixes what every call does (an editor spec knows which it is); without a mode a call
-- is a write when it runs the setter or action found on the native control. (The second argument is the editor
-- scope that ResolveReset passes; the view does not use it.)
function Aura.Invoker(setting, _, mode)
    local view = View(setting)
    if not view then
        if setting.page ~= "auras3_styling" and setting.page ~= "opt_colors" then return end
        -- Page-wide aura controls share the native builder without a container selector.
        view = {}
    end
    local model, guard = M.AurasParts.Model, M.UnitEditorRows.Guard
    return function(fn, ...)
        local prior, priorProfile = M.editorAuraView, model.editorReadProfile
        local writing = fn == view.setter or fn == view.action
        if mode then writing = mode == "write" end
        if not guard.on then guard.Watch() end
        -- Also dropped on entry: the item of a call that raised is never read.
        view.item = nil
        M.editorAuraView = view
        model.editorReadProfile = nil
        if not writing then model.editorReadProfile = ReadProfile() end
        if writing and view.unit then
            local index = tonumber(view.tab:match("^custom(%d+)$"))
            if index then
                view.item = model.CustomContainer(view.unit, index, true)
                M.CustomAuraWorkspaceParts.EnsureItemFields(view.item)
            end
        end
        local a, b, c, d = fn(...)
        if not view.setter and type(a) == "table" and a._msuf2CommandAction then
            view.setter = a._msuf2CommandAction.set
            view.action = a._msuf2ControlSchema and a._msuf2ControlSchema.action
        end
        view.item = nil
        M.editorAuraView, model.editorReadProfile = prior, priorProfile
        if writing then Aura.Invalidate() end
        return a, b, c, d
    end
end
