local _, MSUF = ...
local M = MSUF.MSUF2
local Editor = {}
M.GroupEditor = Editor
local PAGE = "gf_editor"
local Sections, Overrides = M.GroupEditorSections, M.UnitEditorOverrides
local scopes, tabs, byScope = {}, {}, {}
-- Scope tabs are sentence case ("Mythic raid"); the shared scope values keep their spelling for the other pages.
for _, entry in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    local tab = M.UnitEditorSections.ScopeTab(entry.value, entry.text)
    scopes[#scopes + 1], tabs[#tabs + 1] = entry.value, tab
    byScope[entry.value] = tab.text
end
scopes[#scopes + 1] = "priority"
tabs[#tabs + 1] = { value = "priority", text = "Priority frames" }
byScope.priority = "Priority frames"
for _, id in ipairs({ "pets", "friendlyBoss" }) do
    if id == "pets" or MSUF.Client.SupportsUnit("boss1") then
        scopes[#scopes + 1], byScope[id] = id, Sections.Titles[id]
        tabs[#tabs + 1] = { value = id, text = id == "pets" and "Pets" or "Friendly boss" }
    end
end

local masters = {
    ["Whole group"] = "enabled", Name = "showName", Power = "powerBarEnabled", Portrait = "portraitMode",
    ["Corner indicators"] = "ciEnabled", ["Range fade"] = "rangeFadeEnabled", ["Spell indicators"] = "spellIndicators.enabled",
    Auras = "auras.enabled", ["Name bar"] = "nameBarEnabled", Opacity = "opacityEnabled",
}
local lanes = { buff = "Buffs", debuff = "Debuffs", externals = "Externals" }
local subparts = {
    { "friendlyBoss", "Allied boss frames", "friendlyBossEnabled" }, { "pets", "Pet frames", "petsEnabled" },
    { "targets", "Member targets", "targetsEnabled" }, { "healerMana", "Healer mana bars", "healerManaEnabled" },
    { "dispelOverlay", "Dispel Overlay", "dispelOverlayEnabled" }, { "dispelSymbol", "Dispel Symbol", "dispelSymbolEnabled" },
    { "debuffStripe", "Debuff Stripe", "debuffStripeEnabled" }, { "groupBorder", "Group Border", "groupBorderEnabled" },
    { "hlFocus", "Focus Highlight", "hlFocusEnabled" }, { "bossTargetHighlight", "Boss target border", "bossTargetHighlightEnabled" },
    { "powerBarBorder", "Show power bar border", "powerBarBorderEnabled" },
    { "targetIndicator", "Target Highlight", "targetIndicator" }, { "groupNumber", "Group Number", "showGroupNumber" },
    { "hpText", "Health text", "showHPText" }, { "powerText", "Power text", "showPower" },
    { "buffCoverage", "Buff coverage", "buffCoverageEnabled" },
}
-- A row belongs to a sub-part when its field is the sub-part's switch or starts with its name: either way the two share their
-- first letter, so Parts tries only the sub-parts of the field's letter, in the order above.
local subsByLetter = {}
for _, sub in ipairs(subparts) do
    masters[sub[2]] = sub[3]
    for letter in pairs({ [sub[1]:sub(1, 1)] = true, [sub[3]:sub(1, 1)] = true }) do
        subsByLetter[letter] = subsByLetter[letter] or {}
        table.insert(subsByLetter[letter], sub)
    end
end
local absorbParts = { positive = "Absorb (positive)", negative = "Absorb (negative)", heal = "Heal Prediction" }
local markerControls = {
    { "enabled", "selected.enabled", "toggle", "Shown" }, { "size", "selected.size", "slider", "Size" },
    { "anchor", "selected.anchor", "dropdown", "Anchor" }, { "layer", "selected.layer.extended", "slider", "Layer" },
    { "iconStyle", "selected.iconstyle", "dropdown", "Indicator style" },
    { "customIcon", "selected.customicon", "dropdown", "Custom icon" }, { "anchor", "selected.reset", "button", "Reset selected" },
}
local function IsMarkerControl(control)
    local suffix = control:match("^menu2%.gf_indicators%.group%.status%.(.+)$")
    if not suffix then return false end
    for _, row in ipairs(markerControls) do if row[2] == suffix then return true end end
    return suffix == "advanced.reset"
end
-- The catalog names a class priority row for every class; the page lists the classes this client has, and so does the editor.
local clientClasses
local function IsAbsentClass(control)
    if not clientClasses then clientClasses = select(2, M.GroupLayoutParts.ClassPriorityDefinitions()) end
    return clientClasses[control:match("[^.]+$"):upper()] == nil
end
local cachedParts = {}
-- The rows the preview moves or sizes (width, height, offsets): a part reset leaves them alone. A table beside the rows, as one more field
-- would double the size of every row.
local geometry = {}
-- The rows the preview edits, by control: the key of the handle that moves them, or "frame" for the member frame size, which the
-- selection bar's W/H fields hold (GroupFrameSize). They leave the list while that field can take them (PreviewField).
local previewOffsets = {
    ["menu2.gf_layout.group.preview.selection.portrait_offset_x"] = "portrait",
    ["menu2.gf_layout.group.preview.selection.portrait_offset_y"] = "portrait",
    ["menu2.gf_layout.group.field.width"] = "frame", ["menu2.gf_layout.group.field.height"] = "frame",
}
-- An override switch is a row of one part: the bars switch of Health, the fonts switch of Name.
local function SwitchRow(part, control)
    for _, setting in ipairs(part and part.settings or {}) do
        if setting.control == control then return setting end
    end
end
-- The catalog has one client mask for all of Mainline, so it cannot hold a row only 12.2 has while 12.1.7 is supported:
-- the switch for Blizzard's own party-frame debuff mark is added here, right below Hide permanent.
local DEBUFF_FILTERS = "menu2.gf_auras.auras.group-workspace.lane.debuff.filters."
local BLIZZARD_HIDDEN = DEBUFF_FILTERS .. "hide-blizzard-hidden"
local function AddBlizzardHiddenRow(part, prefix, add)
    local anchor = MSUF.Client.SupportsPartyFrameDebuffFilter and SwitchRow(part, DEBUFF_FILTERS .. "hide-permanent")
    if not anchor or SwitchRow(part, BLIZZARD_HIDDEN) then return end
    local setting = add(part, { control = BLIZZARD_HIDDEN, key = prefix .. "auras.debuff.hideBlizzardHidden",
        page = anchor.page, section = anchor.section, prepareKind = anchor.prepareKind, prepareValue = anchor.prepareValue,
        kind = "toggle", label = "Hide debuffs Blizzard hides", group = anchor.group })
    local settings = part.settings
    table.remove(settings) -- add() appended it last; move it below its anchor
    for index, row in ipairs(settings) do
        if row == anchor then table.insert(settings, index + 1, setting) return end
    end
end
local function AddGroupStatusMarkerParts(scope, prefix, Part, Add)
    if scope == "priority" then return end
    local controlPrefix = "menu2.gf_indicators.group.status."
    -- Older searches and bookmarks open the entire status section. Give
    -- them the same switches as the sidebar, without a second list entry.
    local overview = Part("Status icons", "Status icons")
    overview.utility = true
    for _, spec in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
        local part = Part(spec.text, "Status icons")
        if spec.enabled then
            local row = Add(overview, { key = prefix .. spec.enabled, control = controlPrefix .. "selected.enabled",
                page = "gf_indicators", section = "sicons", kind = "toggle", label = spec.text,
                group = "shown", basics = true })
            -- The icon's own switch row holds the same saved value: in the editor's homes this one is its twin.
            row.status, row.plainLabel, row.editorTwin = spec, true, true
        end
        for _, item in ipairs(markerControls) do
            local field, suffix, kind, label = unpack(item)
            if spec[field] and (field ~= "iconStyle" or M.GroupPage.StatusIconStyleAvailable(spec, scope)) then
                Add(part, { key = prefix .. spec[field], control = controlPrefix .. suffix, page = "gf_indicators",
                    section = "sicons", prepareKind = "groupStatus", prepareValue = scope .. "_" .. spec.value,
                    kind = kind, label = label, basics = field == "enabled", group = field,
                    aliases = field == "enabled" and { controlPrefix .. "indicator." .. scope .. "." .. spec.value:lower() }
                        or kind == "button" and { controlPrefix .. "advanced.reset" } or nil }, spec)
            end
        end
    end
end

-- The global Colors page has one control for all three groups. Its concrete
-- rows are catalogued under Party. In the editor the same spec writes only
-- the active group. Reuse its presentation and give each tab its own keys.
local colorTemplates
local function GroupSources(scope)
    local sources = M.EditorCatalog.Scope("Party/Raid", scope)
    if scope ~= "party" and scope ~= "raid" and scope ~= "mythicraid" then return sources end
    if not colorTemplates then
        colorTemplates = {}
        local party = scope == "party" and sources or M.EditorCatalog.Scope("Party/Raid", "party")
        for _, part in ipairs(party) do
            for _, group in ipairs(part.groups) do
                for _, row in ipairs(group.rows) do
                    if row.page == "opt_colors" and row.prepareValue == "group" and row.key:sub(1, 9) == "gf_party." then
                        colorTemplates[#colorTemplates + 1] = { part.id, group.id, M.DeepCopy(row) }
                    end
                end
            end
        end
    end
    if scope ~= "party" then
        local prefix = "gf_" .. scope .. "."
        for _, entry in ipairs(colorTemplates) do
            local row = M.DeepCopy(entry[3])
            row.key = prefix .. row.key:sub(10)
            sources[#sources + 1] = { id = entry[1], groups = { { id = entry[2], rows = { row } } } }
        end
    end
    return sources
end

-- The Auras part's Buffs and Debuffs list cards repeat the cards of those parts, which the homes show.
local function MarkCardTwins(auras)
    for _, s in ipairs(auras and auras.settings or {}) do
        if s.control == "menu2.aura_lists.card" then s.editorTwin = true end
    end
end
local function StatusFields(scope, prefix)
    local statusFields = {}
    if scope ~= "priority" then
        for _, status in ipairs(M.GroupSpecs.GF_STATUS_ICON_SPECS) do
            for _, field in ipairs({ "enabled", "iconStyle", "size", "anchor", "x", "y", "layer", "customIcon" }) do
                if status[field] then statusFields[prefix .. status[field]] = status end
            end
        end
    end
    return statusFields
end
-- Keep the reset target when a section carries a color catalogued on another part.
local colorFocus = { ["Whole group"] = { ["Target Highlight"] = true }, ["Member frame"] = { ["Whole group"] = true } }
-- The shipped catalog contains the original choices. Project new tokens from the same model as the spec and runtime.
local function AddFilterChoices(part, lane, add)
    local prefix = "menu2.gf_auras.auras.group-workspace.lane." .. lane .. ".filters.native."
    local anchor = SwitchRow(part, prefix .. "all")
    if not anchor then return end
    for _, item in ipairs(M.AuraGroupSettings.GroupFilterValues(lane)) do
        local id = prefix .. M.AuraCatalogToken(item.value)
        if not SwitchRow(part, id) then
            add(part, { control = id, key = anchor.savedKey, page = anchor.page, section = anchor.section,
                prepareKind = anchor.prepareKind, prepareValue = anchor.prepareValue, kind = "toggle", label = item.text, group = anchor.group })
        end
    end
end
local function AddGroupEditorRows(scope, prefix, lookup, Part, Add)
    AddGroupStatusMarkerParts(scope, prefix, Part, Add)
    if scope ~= "priority" then
        Add(Part("Name"), { control = "menu2.gf_layout.group.field.deadskull",
            key = prefix .. "deadSkull", page = "gf_layout", section = "group_text",
            prepareKind = "groupScope", prepareValue = scope, label = "Show skull instead of Dead",
            kind = "toggle", basics = true, group = "shown" })
    end
    Add(Part("Pet frames"), { control = "menu2.gf_layout.group.field.petshealprediction",
        key = prefix .. "petsHealPrediction", page = "gf_layout", section = "group_pets",
        prepareKind = "groupScope", prepareValue = scope, label = "Show incoming pet heals",
        kind = "toggle", basics = true, group = "shown" })
    local target = lookup["Target Highlight"]
    if target then
        Add(target, { control = "menu2.gf_indicators.group.field.targetindicatorstyle", key = prefix .. "targetIndicatorStyle",
            page = "gf_indicators", section = target.presence.section, prepareKind = "groupScope", prepareValue = scope,
            label = "Style", kind = "dropdown", group = target.presence.group })
    end
    local function AddBar(name, row) Add(Part(name), row) end
    M.GroupFrameAppearance.Add(scope, AddBar)
    M.EditorSpecs.AddGroupBarSettings(scope, AddBar)
    AddFilterChoices(lookup.Buffs, "buff", Add)
    AddFilterChoices(lookup.Debuffs, "debuff", Add)
    AddBlizzardHiddenRow(lookup.Debuffs, prefix, Add)
    if lookup.Anchor then M.EditorSpecs.AddAnchorFields(lookup.Anchor, "gf_" .. scope) end
    local opacity = lookup.Opacity
    if opacity then
        Add(opacity, { control = "menu2.gf_layout.group.field.opacityenabled", key = prefix .. "opacityEnabled",
            page = "gf_layout", section = "transparency", label = "Opacity", kind = "toggle", group = "shown" })
        opacity.presence.factoryValue = true
        for _, row in ipairs(opacity.settings) do row.opacityControl = row ~= opacity.presence end
    end
end

local function Parts(scope)
    if cachedParts[scope] then return cachedParts[scope] end
    if Sections.Titles[scope] then
        local parts = Sections.Companions(scope, Parts)
        cachedParts[scope] = parts
        return parts
    end
    local parts, lookup, seen = {}, {}, {}
    local function Part(key, section)
        local part = lookup[key]
        if not part then
            part = { key = key, label = key, category = section, settings = {}, colorFocus = colorFocus[key] }
            if scope == "priority" and key == "Member frame" then
                part.label, part.searchAlias = "Width & height", key
            end
            lookup[key], parts[#parts + 1] = part, part
        end
        return part
    end
    local prefix = "gf_" .. scope .. "."
    local prefixSub = #prefix + 1
    local groupNumberSizeKey, deadTintKey = prefix .. "groupNumberSize", prefix .. "deadBgR"
    local statusFields = StatusFields(scope, prefix)
    local SwitchLabel, AddTextSlots = M.UnitEditorRows.SwitchLabel, M.UnitEditorRows.AddTextSlots
    local BorderTestSetting = M.EditorSpecs.BorderTestSetting
    local Destination = Sections.Destination
    local growth, growthKey = nil, prefix .. "growth"
    local function Add(part, row, status)
        -- The catalog and old search hits name each direction. All four open the same group-scoped segment.
        if row.key == growthKey and row.page == "gf_layout" then
            if growth then
                growth.aliases[#growth.aliases + 1] = row.control
                return
            end
            growth, row.aliases = row, { row.control }
            row.control, row.kind, row.label = "menu2.gf_layout.group.field.growth", "segment", "Growth"
        end
        local control, savedKey, prepVal = row.control, row.key, row.prepareValue
        local id = control .. "\031" .. savedKey .. "\031" .. (prepVal or "")
        if seen[id] then return end
        seen[id] = true
        -- The catalog decodes fresh rows on every call, so convert row into its setting in place.
        local label = SwitchLabel(row)
        if savedKey == deadTintKey then
            row.deadTint, label = true, "Dead / Offline Background"
        end
        local origGeo = row.geometry
        row.plainLabel = label ~= row.label or nil
        row.key, row.savedKey, row.label = id, savedKey, label
        row.status, row.color = status, row.kind == "color"
        row.previewSize = status and status.size and savedKey == prefix .. status.size or savedKey == groupNumberSizeKey
        row.layer = origGeo == "layer" or row.group == "layer"
        row.scope, row.auraType, row.ownerFlag, row.scalarReset, row.factoryValue = nil, nil, nil, nil, nil
        if origGeo then
            geometry[row] = true
            local handleKey = previewOffsets[control]
            if handleKey then
                row.geometry, row.previewHandle = origGeo, handleKey
            else
                row.geometry = nil
            end
        end
        part.settings[#part.settings + 1] = row
        AddTextSlots(part, row)
        if row.kind == "toggle" and (savedKey == prefix .. (masters[part.key] or "") or status and savedKey == prefix .. status.enabled
            or part.lane and savedKey == prefix .. "auras." .. part.lane .. ".enabled") then part.presence = row end
        return row
    end
    local hidden = M.EditorSpecs.HiddenOn(scope)
    local scopePrefix = scope .. "_"
    for _, source in ipairs(GroupSources(scope)) do
        local sourceId = source.id
        local isAuras = sourceId == "Auras"
        local isStatus = sourceId == "Status icons"
        for _, group in ipairs(source.groups) do
            local groupId = group.id
            for _, row in ipairs(group.rows) do
                local control = row.control
                local lane
                if isAuras then
                    lane = row.key:match("^gf_[^.]+%.auras%.([^.]+)%.")
                    if not lanes[lane] and control:find(".lane.", 1, true) then
                        lane = control:match("%.lane%.([a-z]+)%.")
                    end
                end
                if control:find(".group-workspace.lane.", 1, true) then
                    local toggleLane = control:match("%.group%-workspace%.lane%.([a-z]+)%.enabled$")
                    if lanes[toggleLane] then lane, row.key = toggleLane, prefix .. "auras." .. toggleLane .. ".enabled" end
                end
                local prepKind = row.prepareKind
                if prepKind == "groupAuraWorkspace" or prepKind == "groupStatus" then
                    row.prepareValue = row.prepareValue:gsub("^[^_]+_", scopePrefix)
                end
                local status = isStatus and statusFields[row.key]
                local key = status and status.text or lanes[lane] or sourceId
                local field = row.key:sub(prefixSub)
                local subs = subsByLetter[field:sub(1, 1)]
                if subs then
                    for i = 1, #subs do
                        local sub = subs[i]
                        if field == sub[3] or field:sub(1, #sub[1]) == sub[1] then key = sub[2] break end
                    end
                end
                local absorb = prepKind == "barsAbsorbTab" and absorbParts[row.prepareValue]
                if absorb then key = absorb end
                key = Destination(scope, key, field, row)
                local part = Part(key, key ~= sourceId and sourceId or nil)
                if absorb then part.absorb = true end

                if lanes[lane] then part.lane = lane end
                row.group = groupId
                if not IsMarkerControl(control) and not (field == "classOrder" and IsAbsentClass(control))
                    and not hidden[control] then
                    local setting = Add(part, row, status)
                    local test = setting and BorderTestSetting(control, scope)
                    if test then part.settings[#part.settings + 1] = test end
                    if setting and absorb and control:sub(-8) == ".enabled" then
                        -- The positive absorb switch is found by search under either of its two saved keys.
                        if row.prepareValue == "positive" then
                            setting.companionKey, setting.savedKey = setting.savedKey, prefix .. "enableAbsorbBar"
                        end
                        part.presence = setting
                    end
                end
            end
        end
    end
    AddGroupEditorRows(scope, prefix, lookup, Part, Add)
    for index = #parts, 1, -1 do
        local part = parts[index]
        if Sections.TakeCompanion(part, scope) then table.remove(parts, index) end
        Sections.Prepare(part, scope)
    end
    if Overrides then Overrides.Decorate(parts, "gf_" .. scope) end
    M.AuraLists.AddPart(parts, scope)
    if parts[#parts] and parts[#parts].key == "Aura lists" then parts[#parts].utility = true end
    MarkCardTwins(lookup.Auras)
    cachedParts[scope] = parts
    return parts
end

function Editor.PriorityTarget(ui, control)
    local tools = ui and ui.priorityTools
    if not tools or not tools:IsVisible() then return end
    if control:match("%.binding%.capture$") then return tools.binding end
    local pins = tools.pins
    if control:match("%.pins%.clear_all$") then return pins.clearPins:IsVisible() and pins.clearPins or pins.emptyPins end
    local index, action = control:match("%.pins%.row%.(%d+)%.([%w_]+)$")
    local row = pins.rows[tonumber(index)]
    if row and row[action] then return row[action]:IsVisible() and row[action] or pins.status end
end

-- The scope a row's spec resolves in ("gf_<group>"); a companion tab's row belongs to its owner group.
local function SpecScope(ui, setting) return "gf_" .. (setting.groupOwner or ui.scope) end

local function IsGroupOwner(scope)
    return byScope[scope] and scope ~= "priority" and not Sections.Titles[scope]
end

-- Keep the member editable. A small, mouse-free layout in the corner shows
-- how the same member repeats when growth, spacing or the raid cap changes.
local function UpdateLayoutGrid(ui)
    local box, kind = ui.groupBox, ui.scope
    if not box then return end
    local grid = box.layoutGrid
    if ui.inspectedKey ~= "Whole group" or not IsGroupOwner(kind) or not M.EditorPreview.Shown(box) then
        if grid then grid:Hide() end
        return
    end
    local stage, gf = box._stage, MSUF.GF
    if not grid then
        grid = CreateFrame("Frame", nil, stage)
        grid:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 12, 12)
        grid.cells, box.layoutGrid = {}, grid
        local pad = grid:CreateTexture(nil, "BACKGROUND")
        pad:SetPoint("TOPLEFT", grid, "TOPLEFT", -4, 4)
        pad:SetPoint("BOTTOMRIGHT", grid, "BOTTOMRIGHT", 4, -4)
        pad:SetColorTexture(0.03, 0.04, 0.06, 0.78)
        local caption = M.Theme.Font(grid, "GameFontDisableSmall", M.Tr("Layout"), M.Theme.colors.text, "caption")
        caption:SetPoint("BOTTOMLEFT", grid, "TOPLEFT", 0, 5)
        grid.caption = caption
    end
    local layout = gf.PreviewLayout
    local conf = gf.GetConf(kind)
    local requested = kind == "party" and conf.showPlayer == false and 4 or layout.DefaultPreviewCount(kind)
    local count = layout.VisiblePreviewCount(kind, requested, nil, true)
    local _, _, width, height, w, h, gap, growth, perLine, _, _, _, primary, _, _, blockW, blockH =
        gf.GetGridMetrics(kind, count, math.ceil(count / 5), nil, nil, nil, true)
    local scale = math.min(math.min(160, math.max(1, stage:GetWidth() * .30)) / width,
        math.min(100, math.max(1, stage:GetHeight() * .22)) / height)
    if grid._msufGFKind == kind and grid.fit == scale and grid.count == count and grid.gridW == width and grid.gridH == height
        and grid.w == w and grid.h == h and grid.gap == gap and grid.growth == growth and grid.perLine == perLine
        and grid.primary == primary and grid.groupGrowth == conf.groupGrowth then
        grid:Show()
        return
    end
    grid._msufGFKind, grid.fit, grid.count = kind, scale, count
    grid.gridW, grid.gridH, grid.w, grid.h, grid.gap = width, height, w, h, gap
    grid.growth, grid.perLine, grid.primary, grid.groupGrowth = growth, perLine, primary, conf.groupGrowth
    grid:SetSize(width * scale, height * scale)
    for i = 1, count do
        local cell = grid.cells[i]
        if not cell then
            cell = grid:CreateTexture(nil, "ARTWORK")
            grid.cells[i] = cell
        end
        local color = i == 1 and M.Theme.colors.accent or M.Theme.colors.text
        cell:SetColorTexture(color[1], color[2], color[3], i == 1 and 1 or i == 2 and .85 or .45)
        layout.SetPreviewFrameSize(cell, w * scale, h * scale)
        layout.PositionPreviewFrame(cell, grid, i, kind, w * scale, h * scale, gap * scale, growth, perLine,
            primary, blockW and blockW * scale, blockH and blockH * scale)
        cell:Show()
    end
    for i = count + 1, #grid.cells do grid.cells[i]:Hide() end
    grid:Show()
end

-- What every group row does after a write: the selection repaints, a companion keeps its owner, the priority sample redraws.
local function AfterWrite(ui, setting)
    ui:RefreshSelection()
    if ui.inspectedKey == "Whole group" then UpdateLayoutGrid(ui) end
    if setting.groupOwner then ui.mod.adapter.Select(ui, ui.partByKey[setting.groupOwner]) end
    if ui.prioritySample and ui.prioritySample:IsVisible() then ui.prioritySample:Refresh() end
end

-- Every row is built from its spec, in the group its scope names (a companion tab's row belongs to its owner group).
local function BuildRow(parent, setting, ui, width)
    return M.UnitEditorRows.BuildRow(parent, setting, ui, width, SpecScope(ui, setting))
end

local adapter = { Parts = Parts, BuildRow = BuildRow, SpecScope = SpecScope, AfterWrite = AfterWrite }
-- The ordinary background always belongs to the palette. Offer the separate
-- dead/offline tint there only when that member state is enabled.
function adapter.IsAvailable(row, scope)
    return not row.deadTint or M.GroupPage.Bool(row.groupOwner or scope, "deadBgEnabled", false)
end
-- The part reset. The catalog flags no group row for it and bakes no factory value, so a part brings its own rows (plain value rows of its
-- own group that the preview does not move or size) and its spec scope, and the count reads the factory profile, as the unit editor's
-- prompt does. A session that cannot decode it (no codec) offers no part reset: the shell stops asking.
local Reset = M.UnitEditorReset
local PLAIN = { toggle = true, slider = true, dropdown = true, segment = true, textinput = true }
local function ResetRows(ui, part)
    local scope = "gf_" .. (part.owner or ui.scope)
    local rows, seen, prefix = {}, {}, scope .. "."
    for _, s in ipairs(part.settings) do
        local key = s.savedKey
        if PLAIN[s.kind] and not (geometry[s] or s.anchorOffset or s.layer or s.previewSize or s == part.presence) and not seen[key]
            and key:sub(1, #prefix) == prefix then
            rows[#rows + 1], seen[key] = s, true
        end
    end
    part.resetScope, part.resetCandidates, part.resetAccess = scope, rows, {}
end
-- The factory profile is decoded once a session, a long step: the first paint of the button leaves it to the next frame, which
-- paints the button of the editor shown then (a rebuilt page shows another one). A cold preview takes that frame: its build asks
-- for the read again, one frame later (BuildPreview). A step the menu dropped (window hidden, combat) is asked for again by the
-- page select that shows the editor again, as that select repaints the editor.
local factoryRead, factoryTask
local function ShownEditor()
    local entry = M.activeKey == PAGE and M.cache[PAGE]
    local ui = entry and entry.editorUI
    return ui and ui.body:IsVisible() and ui
end
local function PreviewQueued(ui) return ui.previewTask ~= nil and ui.previewTask.active end
local function ReadFactory()
    local ui = ShownEditor()
    if not ui or PreviewQueued(ui) then return end
    factoryRead = true
    M.EditorShellPanels.Inspector.PaintReset(ui)
end
local function ResetPending()
    if factoryRead then return false end
    if not (factoryTask and factoryTask.active) then factoryTask = M.MenuTimer.After(0, ReadFactory) end
    return factoryTask ~= nil
end
local function PrepareReset(ui, part)
    local factory = M.UnitSectionsShared.FactoryProfile()
    if not factory then
        ui.mod.adapter.ResetPart = nil
        return nil
    end
    if not part.resetCandidates then ResetRows(ui, part) end
    return factory
end
adapter.ResetPart = {
    Pending = ResetPending,
    Count = function(ui, part)
        local factory = PrepareReset(ui, part)
        return factory and Reset.Count(ui, part, nil, factory) or 0
    end,
    List = function(ui, part)
        local factory = PrepareReset(ui, part)
        return factory and Reset.List(ui, part, factory) or {}
    end,
    Prompt = function(ui, part)
        if not part.resetCandidates then ResetRows(ui, part) end
        return Reset.Prompt(ui, part)
    end,
}
function adapter.ResetCanEdit(scope, s)
    local canWrite = M.UnitEditorRows.CanWrite(s, scope)
    if canWrite and not canWrite() then return false end
    -- A row whose setter converts what it is given (the opacity rows take percent and store a fraction) cannot take the stored value back.
    local access = M.EditorSpecs.RowAccess(s, scope)
    local write = access and access.decl.row and access.decl.row.write
    return not (write and write.convert)
end
-- Party, Raid, Mythic raid and Priority frames list homes (MSUF_Menu2_GroupEditorHomesData.lua); Pets and Allied bosses keep their
-- owner rows.
function adapter.Homes(scope)
    if scope == "priority" or IsGroupOwner(scope) then return M.UnitEditorHomes.For(scope, adapter, M.GroupEditorHomesData) end
end
function adapter.ScopeTabs() return tabs end
function adapter.HeaderTabs() return M.LooksPage.Tabs("groups", tabs) end
function adapter.AppliesTo(part) return part.companion and part.label or nil end
local lastOwner = "party"
function adapter.DefaultPart(scope) return Sections.Titles[scope] and lastOwner or "Whole group" end
function adapter.GroupOrder(scope) return Sections.Titles[scope] and {} or Sections.Order end
function adapter.PartGroup(part) return part.category or part.key end
adapter.PartRank = Sections.PartRank
function adapter.PartLabel(part) return part.companion and part.label or M.UnitEditorSections.PartName(part) end
-- A list switch is served from its spec in the group it edits: a companion tab's scope is the tab, its group the owner. A list paint asks
-- this per row, so the part keeps its access until the spec registries are replaced.
local function SwitchAccess(part, scope)
    local Specs = M.EditorSpecs
    local kept = part.switchAccess
    if not kept or kept.rows ~= Specs.rows or kept.presence ~= Specs.presence then
        kept = { rows = Specs.rows, presence = Specs.presence,
            access = part.presence and Specs.Access(part.presence, "gf_" .. (part.owner or scope)) or false }
        part.switchAccess = kept
    end
    return kept.access
end
-- switch: a section switch of the homes (another toggle of the part than its own switch), read and written like a list switch.
function adapter.Presence(part, scope, switch)
    if switch and switch ~= part.presence then
        -- Read as SetPresence compares: a raw true the row reads as off (a BAR_ONLY duration bar under Icons) would take no click.
        local access = M.EditorSpecs.Access(switch, "gf_" .. scope)
        if access then return access.get() end
        return M.UnitEditorRows.ReadPresence(switch, "gf_" .. scope)
    end
    local access = SwitchAccess(part, scope)
    if access then return access.get() end
end
-- Asks what SetPresence asks, so a switch that would refuse the click is greyed.
function adapter.CanToggle(part, scope, switch)
    if switch and switch ~= part.presence then return M.UnitEditorRows.PresenceEnabled(switch, "gf_" .. scope) end
    if part.companion then return M.GroupPage.Bool(part.owner, "enabled", false) end
    return not SwitchAccess(part, scope) or M.UnitEditorRows.PresenceEnabled(part.presence, "gf_" .. scope)
end
function adapter.SetPresence(part, scope, value, switch)
    local s = switch or part.presence
    if not s or M.activeKey ~= PAGE or M.IsConfigCombatLocked() then return false end
    local ui = M.cache[PAGE].editorUI
    if ui.scope ~= scope or ui.partByKey[part.key] ~= part then return false end
    if switch or not part.companion then return M.UnitEditorRows.SetPresence(s, "gf_" .. scope, value) end
    -- The owner's switch, written from the companion tab: SetPresence would refuse it (the editor's scope is the tab).
    local access = SwitchAccess(part, scope)
    if not access or not M.GroupPage.Bool(part.owner, "enabled", false) then return false end
    return M.EditorSpecs.GroupInvoker("gf_" .. part.owner)(function()
        if (access.get() and true or false) ~= value then access.write(value) end
        return (access.get() and true or false) == value
    end)
end
function adapter.BindPresence(ui, part, check)
    local setting, scope = part.presence, ui.scope
    local access = SwitchAccess(part, scope)
    if not access then return end
    local function Active()
        local hit = check:GetParent().hit
        return M.activeKey == PAGE and ui.scope == scope and check:IsVisible() and hit and hit.part == part and not hit.setting
    end
    if part.companion then
        -- A companion tab's switch is its owner's: it carries the owner's command and declaration, and reads and writes through this adapter.
        local action, schema = {}, {}
        for k, v in pairs(access.command) do action[k] = v end
        for k, v in pairs(access.declaration) do schema[k] = v end
        function action.get() if Active() then return adapter.Presence(part, scope) end end
        function action.set(v) if Active() then return adapter.SetPresence(part, scope, v == true) end end
        check._msuf2CommandAction, check._msuf2ControlSchema = action, schema
        M.ControlSchema.SetSetting(check, schema.setting)
    else
        M.EditorSpecs.BindPresence(setting, "gf_" .. scope, check, Active)
    end
    ui.unitEditorWidgets = ui.unitEditorWidgets or {}
    ui.unitEditorWidgets[setting.key], ui.unitEditorWidgets[setting.control] = check, check
    for _, alias in ipairs(setting.aliases or {}) do ui.unitEditorWidgets[alias] = check end
    return check
end
local sharedHealth = {
    dark = "menu2.opt.colors.advanced.appearance.dark.mode.tone",
    unified = "menu2.opt.colors.advanced.general.unified.bar",
    gradient = "menu2.opt.colors.advanced.general.health.gradient.low",
}
local function SharedHealthModeForGroup(scope)
    local db = MSUF_DB
    local conf = db and db["gf_" .. scope]
    local mode = conf and conf.gfBarMode
    mode = type(mode) == "string" and mode:lower() or nil
    if not mode or mode == "" or mode == "global" then
        mode = MSUF.UF.Config.GetSettingsCache().barMode
        mode = type(mode) == "string" and mode:lower() or mode
    end
    return mode
end
-- Painted again with every control write, so the action is made once per scope.
local syncLookActions, resetGroupActions, textColorActions = {}, {}, {}
local function ResetSingleGroupScope(scope)
    if M.BlockCombatAction() then return end
    local label = byScope[scope] or scope
    local key = "gf_" .. scope
    M.ConfirmEditorReset("MSUF2_GROUP_SCOPE_RESET_CONFIRM", {
        text = M.Format((scope == "raid" or scope == "mythicraid")
            and "Reset %s to defaults?\n\nRaid and Mythic Raid share aura settings. Both will use the default auras."
            or "Reset %s to defaults?\n\nThe other groups stay unchanged.", M.Tr(label)),
        onAccept = function()
            local defaults = MSUF.MSUF_CreateFactoryDefaultProfile and MSUF.MSUF_CreateFactoryDefaultProfile()
            if type(defaults) ~= "table" then return end
            local db = M.EnsureDB()
            local providers = M.GroupPage.FrameProviders()
            M.RunWithHistory(M.Format("Reset %s", M.Tr(label)), "group:reset-scope:" .. scope, function()
                local src = defaults[key]
                -- One choice shared by Party, Raid and Mythic Raid: only the reset of all groups takes it.
                local raidManagerMode = type(db[key]) == "table" and db[key].raidManagerMode
                db[key] = {}
                if type(src) == "table" then
                    for k, v in pairs(src) do db[key][k] = M.DeepCopy(v) end
                end
                if raidManagerMode then db[key].raidManagerMode = raidManagerMode end
                local gf = MSUF and MSUF.GF
                if gf and gf.InvalidateConfCache then gf.InvalidateConfCache() end
                -- Raid and Mythic Raid share one aura set: the partner takes the reset part and keeps its own layout.
                local partner = (scope == "raid" and "mythicraid") or (scope == "mythicraid" and "raid") or nil
                if partner then M.GroupPage.MirrorSharedGroupAuras(scope, partner, { auras = true, aurastyle = true }) end
                local si = gf and gf.SpellIndicators
                if si and si.InvalidateRuntimeCaches then si.InvalidateRuntimeCaches() end
                local a3 = MSUF and MSUF.MSUF_Auras3
                if a3 and a3.BumpRuntimeConfig then a3.BumpRuntimeConfig() end
                M.GroupPage.QueueGF(scope, "geometry")
                M.GroupPage.QueueGF(scope, "visual")
                M.GroupPage.QueueGF(scope, "font")
                M.GroupPage.RefreshGFPreview()
            end)
            M.GroupPage.PromptFrameProviderReload(providers)
            local current = M.cache[PAGE] and M.cache[PAGE].editorUI
            if current then
                M.GroupPage.RefreshContext(current.ctx)
                current:RefreshSelection()
            end
            if M.ShowStatusFeedback then M.ShowStatusFeedback(M.Format("%s reset", M.Tr(label)), "ok", 1.5, true) end
        end,
    })
end

local GroupFrameSize = { label = "Member frame", Scope = function() return Editor.CurrentScope() end }
local function GroupSizeTarget()
    local scope = Editor.CurrentScope()
    if not (scope and IsGroupOwner(scope)) then return end
    local gf = M.GroupPage.GF()
    local conf = gf and gf.GetConf and gf.GetConf(scope)
    if not conf then return end
    if conf.layoutTiersEnabled ~= true then return scope, conf, "width", "height" end
    -- The member preview uses the live layout count, including hidden-group filtering.
    return scope, conf, gf.ResolveGroupSizeKeys(scope, conf)
end
local function SizeIdentity(scope, conf, w, h)
    if not conf or w == "width" and h == "height" then return scope end
    return scope .. ":" .. w .. ":" .. h
end
function GroupFrameSize.Identity(box)
    return SizeIdentity(GroupSizeTarget())
end
function GroupFrameSize.Read(box)
    local _, conf, w, h = GroupSizeTarget()
    if not conf then return nil end
    return tonumber(conf[w]) or 120, tonumber(conf[h]) or 46, conf.enabled ~= false
end
function GroupFrameSize.Limits(axis)
    local _, _, w, h = GroupSizeTarget()
    if axis == "w" and w ~= "width" then return 20, 500 end
    if axis == "h" and h ~= "height" then return 10, 200 end
    return M.GroupPage.FrameSizeLimits(axis)
end
local function ApplyGroupFrameSize(axis, value, label)
    local scope, conf, w, h = GroupSizeTarget()
    if not conf then return end
    local width, height
    if axis == "w" then width = value
    elseif axis == "h" then height = value
    else
        local gf = M.GroupPage.GF()
        width, height = gf.GetProfileDefault(scope, w), gf.GetProfileDefault(scope, h)
    end
    -- A reset to zero restores inheritance. History shows the resulting size.
    local changes = { width = width == 0 and conf.width or width, height = height == 0 and conf.height or height }
    local step = M.FrameSizeHistory(scope, label, changes, conf[w], conf[h])
    M.CaptureHistory(step, "gf_" .. SizeIdentity(scope, conf, w, h) .. ":frame_size:" .. label, function()
        if width then conf[w] = width end
        if height then conf[h] = height end
        M.GroupPage.QueueGF(scope, "geometry")
        M.GroupPage.RefreshGFPreview()
    end)
end
function GroupFrameSize.Write(box, axis, value)
    ApplyGroupFrameSize(axis, value, M.Tr(axis == "w" and "Width" or "Height"))
end
function GroupFrameSize.Reset(box)
    ApplyGroupFrameSize(nil, nil, M.Tr("Reset size"))
end
Editor.ResetAllTip = { "Reset all groups", "Resets every group (Party, Raid, Mythic Raid, Priority) after you confirm and keeps your Priority pins." }
local resetAll = {
    label = Editor.ResetAllTip[1], tip = Editor.ResetAllTip, outsideFrame = true,
    click = function()
        if M.activeKey == PAGE and not M.BlockCombatAction() then M.ShowPageResetConfirm(PAGE) end
    end,
}
function adapter.Actions(part, scope, ui)
    if part.key == "Whole group" then
        local actions = {}
        if IsGroupOwner(scope) and #(M.GroupSpecs.SCOPE_VALUES or {}) > 1 then
            local sync = syncLookActions[scope]
            if not sync then
                sync = {
                    label = "Sync look to all groups",
                    tip = {
                        "Sync look to all groups",
                        "Copy visual, text, aura, indicator and highlight settings to all other group frames "
                            .. "while keeping each group's size, grid and position.",
                    },
                    click = function()
                        if M.BlockCombatAction() then return end
                        local current = M.cache[PAGE] and M.cache[PAGE].editorUI
                        M.RunWithHistory(M.Tr("Sync look to all groups"), "group:sync-look:" .. scope, function()
                            M.GroupPage.SyncLookToAllGroups(scope)
                        end)
                        if current then
                            M.GroupPage.RefreshContext(current.ctx)
                            current:RefreshSelection()
                        end
                        if M.ShowStatusFeedback then M.ShowStatusFeedback(M.Tr("Synced look to all groups"), "ok", 1.5, true) end
                    end,
                }
                syncLookActions[scope] = sync
            end
            actions[#actions + 1] = sync
        end
        if ui.homes and M.PageHasReset and M.PageHasReset(PAGE) then
            actions[#actions + 1] = resetAll
        end
        return actions
    end
    if part.key == "Name" and ui.homes then
        for _, setting in ipairs(part.settings) do
            if setting.control == "menu2.opt.fonts.global.colors.player.name" then
                return { M.EditorSpecs.NamePalette(ui, setting) }
            end
        end
    end
    if part.key == "Health" and IsGroupOwner(scope) then
        return { { label = "Shared health colors", palette = true, heading = "Health bar", route = function() return true end,
            routeLabel = function()
                return SharedHealthModeForGroup(scope) == "dark"
                    and "Dark tone in All frames" or "Shared health colors in All frames"
            end,
            click = function()
                if M.activeKey ~= PAGE or ui.scope ~= scope or ui.inspectedKey ~= part.key or M.BlockCombatAction() then return end
                local control = sharedHealth[SharedHealthModeForGroup(scope)]
                    or "menu2.opt.colors.advanced.appearance.bar.mode"
                return M.UnitEditorOverrides.RevealShared(ui, control)
            end } }
    end
    if scope == "priority" and part.key == "Frame Outline" and MSUF.GF.GetPriorityConf().barOutlineColor ~= nil then
        return { { label = "Reset to default", click = function()
            M.GroupFrameAppearance.SetPriorityOption(ui.ctx, "barOutlineColor", nil, "Frame outline color")
            ui:RefreshSelection()
            if ui.prioritySample and ui.prioritySample:IsVisible() then ui.prioritySample:Refresh() end
        end } }
    end
    local status = part.presence and part.presence.status
    if status and M.GroupPreviewModel.StatusSpecIsText(status) then
        local key = scope .. "\031" .. part.key
        local action = textColorActions[key]
        if not action then
            action = { { label = "Status text color", palette = true, header = true, click = function(button)
                -- Kept across page rebuilds, so it reads the editor of the moment.
                local current = M.cache[PAGE] and M.cache[PAGE].editorUI
                if M.activeKey ~= PAGE or not current or current.scope ~= scope or current.inspectedKey ~= part.key
                    or M.BlockCombatAction() then return end
                return M.Widgets.OpenTextQuickSettings(button, M.GroupIndicatorsParts.EditorStatusTextOptions(scope, status))
            end } }
            textColorActions[key] = action
        end
        return action
    end
    if part.companion and not adapter.CanToggle(part, scope) then
        return { note = "Enable the group to use these frames.",
            { label = M.Format("Open %s settings", M.Tr(part.label)), click = function() Editor.Open(part.owner, "Whole group") end } }
    end
    -- Painted again with every control write, scope change and page refresh, as the unit editor's castbar note is; 7.0 drew it as a warning.
    if part.key ~= "Target Highlight" then return end
    local note, layer = M.GroupIndicatorsParts.OutlineWarning(scope)
    if not note then return end
    return { note = note, tone = "warning", { label = M.Format("Set layer to %d", layer), click = function()
        if M.BlockCombatAction() then return end
        for _, row in ipairs(part.settings) do
            if row.savedKey:find("targetIndicatorLayer", 1, true) then M.EditorSpecs.Access(row, "gf_" .. scope).write(layer) end
        end
        ui:RefreshSelection()
    end } }
end
function adapter.HeaderAction(scope, ui)
    if Sections.Titles[scope] then return end
    ui.copyAction = ui.copyAction or { label = "Copy…", click = function(button)
        ui.copyPopup = M.CopyWindow.api
        M.CopyWindow.Toggle(button, ui, ui.scope)
    end }
    return ui.copyAction
end
function adapter.HeaderSecondaryAction(scope)
    if not (IsGroupOwner(scope) or scope == "priority") then return nil end
    local reset = resetGroupActions[scope]
    if not reset then
        reset = {
            label = "Reset " .. byScope[scope],
            role = "reset",
            minWidth = 96,
            tip = { "Reset this group", (scope == "raid" or scope == "mythicraid")
                and "Also resets shared auras for Raid and Mythic Raid."
                or "Resets only this group scope to defaults. Other group tabs stay unchanged." },
            click = function() ResetSingleGroupScope(scope) end,
        }
        resetGroupActions[scope] = reset
    end
    return reset
end
local function FitPriority(ui)
    local width = ui.groupHost:GetWidth()
    if not ui.priorityTools or not width or width <= 0 or ui.scope ~= "priority" then return end
    local scale = math.min(1, width / ui.priorityWidth)
    ui.priorityTools:SetScale(scale)
    M.EditorShell.PreviewHeight(ui, math.ceil(ui.priorityHeight * scale))
end
-- Wrap the selection bar to the available preview column.
local function FitGroupTools(box)
    local width = math.floor((box:GetWidth() or 0) + 0.5)
    if width < 100 or width == box._editorChromeWidth then return end
    box._editorChromeWidth = width
    local bar = box._msuf2SelectionBar
    bar.editorNarrow = width < 650
    bar:LayoutFields()
    if bar.quick then bar.quick.label:SetWidth(bar.editorNarrow and math.max(36, math.min(132, width - 315)) or 132) end
end
local function HideCompanion(ui)
    if ui.companionHost then
        M.GroupPage.GF().HideAdditionalPreview(ui.companionHost)
        ui.companionHost:Hide()
    end
end
local companionPreview = { position = false, sampleCount = 8, showDisabled = true }
local COMPANION_MAX_SCALE = 2.5 -- the All frames sample's cap
local function ShowCompanion(ui, scope, owner)
    -- Restoring a layout selects the owner before the wrapper's normal preview activation.
    if not ui.groupHost or not ui.ctx.wrapper:IsShown() then return end
    if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
    if ui.priorityTools then ui.priorityTools:Hide() M.EditorShell.PreviewHeight(ui, 0) end
    if not ui.companionHost then
        local host = CreateFrame("Frame", nil, ui.groupHost, "BackdropTemplate")
        host:SetAllPoints(ui.groupHost)
        host:SetClipsChildren(true)
        M.PreviewHelpers.ApplyPreviewChrome(host, "canvas", M.Theme)
        host:HookScript("OnSizeChanged", function()
            if host:IsVisible() and Sections.Titles[ui.scope] then ShowCompanion(ui, ui.scope, Editor.CurrentScope()) end
        end)
        ui.companionHost = host
    end
    local host, gf = ui.companionHost, M.GroupPage.GF()
    host:Show()
    if host.prefix ~= scope then gf.HideAdditionalPreview(host) end
    host.prefix = scope
    local sample, spec = gf.RenderAdditionalPreview(host, owner, scope, owner == "party" and 5 or 10, companionPreview)
    if sample then
        local fit = math.min((host:GetWidth()-20) / spec.totalWidth, (host:GetHeight()-20) / spec.totalHeight)
        sample:SetScale(math.max(.1, math.min(COMPANION_MAX_SCALE, fit)))
        sample:ClearAllPoints()
        sample:SetPoint("CENTER", host, "CENTER")
    end
end
local function CreateBox(ui)
    ui.groupBox = M.GroupPreview.CreateNative(ui.groupHost, ui.ctx, { smartEditor = true })
    ui.groupBox:SetAllPoints(ui.groupHost)
    ui.groupBox:SetClipsChildren(true)
    M.PreviewSelectionBar.ShowFrameOnly(ui.groupBox, ui.groupBox._stage, ui)
    M.PreviewSelectionBar.SetFrameSize(ui.groupBox, GroupFrameSize)
    -- A search can select the aura part before this deferred preview exists.
    if ui.inspectedKey then M.PreviewSelectionBar.BindAuraSize(ui.groupBox, ui, ui.partByKey[ui.inspectedKey]) end
    ui.groupBox:HookScript("OnSizeChanged", FitGroupTools)
    ui.groupBox._stage:HookScript("OnSizeChanged", function() UpdateLayoutGrid(ui) end)
    local box = ui.groupBox
    M.GroupPreview.RegisterNative(ui.groupBox, ui.ctx)
    if ui._msuf2BindPreviewBox then
        ui._msuf2BindPreviewBox(box, box._stage, box._mock, box._msuf2SelectionBar)
    end
    ui.groupBox._msufGFPreviewHostShown = function()
        return not Sections.Titles[ui.scope] and ui.scope ~= "priority" and M.EditorPreview.Shown(ui.groupHost)
    end
end
local ShowPreview
-- A cold entry comes in three frames: the page shell, then this build of the preview and its handles (inside the page's fade),
-- then the factory read (a read that stood aside for this step, or would share its frame, moves to the next one). A pick that
-- needs the handles sooner builds them at once. A page left, or a tab without the box, drops the step: the next show asks again.
local function BuildPreview(ui)
    if ui.previewTask then ui.previewTask:Cancel() end
    if not factoryRead and factoryTask then
        factoryTask:Cancel()
        factoryTask = M.MenuTimer.After(0, ReadFactory)
    end
    if ShownEditor() ~= ui or not IsGroupOwner(ui.scope) then return end
    CreateBox(ui)
    ShowPreview(ui)
    if ui.inspectedKey then adapter.SyncSample(ui, ui.partByKey[ui.inspectedKey]) end
end
function ShowPreview(ui)
    if not ui.groupHost then return end
    -- The host can stay visible during layout restore. ShowCompanion checks the same wrapper itself.
    local companion = Sections.Titles[ui.scope]
    if not companion and not ui.ctx.wrapper:IsShown() then return end
    if ui.scope == "priority" and (ui.inspectedKey == "Textures" or ui.inspectedKey == "Frame Outline") then
        HideCompanion(ui)
        if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
        if ui.priorityTools then ui.priorityTools:Hide() end
        M.EditorShell.PreviewHeight(ui, 0)
        return M.GroupFrameAppearance.ShowSample(ui)
    end
    if ui.prioritySample then ui.prioritySample:Hide() end
    if companion then return ShowCompanion(ui, ui.scope, Editor.CurrentScope()) end
    HideCompanion(ui)
    if ui.scope == "priority" then
        if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
        if not ui.priorityTools then
            ui.priorityTools, ui.priorityWidth, ui.priorityHeight = M.GroupPage.BuildEditorPriorityTools(ui.ctx, ui.groupHost)
            ui.groupHost:HookScript("OnSizeChanged", function() FitPriority(ui) end)
        end
        ui.priorityTools:Show()
        FitPriority(ui)
        return
    end
    if ui.priorityTools then ui.priorityTools:Hide() M.EditorShell.PreviewHeight(ui, 0) end
    if not ui.groupBox then
        if not PreviewQueued(ui) then ui.previewTask = M.MenuTimer.After(0, function() BuildPreview(ui) end) end
        return
    end
    M.EditorPreview.Attach(ui.groupBox, ui.scope, function(tab, part, handle, source)
        if ui.scope ~= tab then return false end
        if handle._statusSpec then part = handle._statusSpec.text
        elseif handle._key == "external" then part = lanes.externals
        else part = lanes[handle._key] or part end
        return M.EditorPreview.InspectPart(ui, part, handle, source)
    end)
    ui.groupBox:Show()
    UpdateLayoutGrid(ui)
    FitGroupTools(ui.groupBox)
    ui.groupBox:RequestRefresh("GROUP_EDITOR_SCOPE")
end
function adapter.OnShow(ui)
    -- A cached layout can become active without a build or a scope change.
    if IsGroupOwner(ui.scope) then lastOwner = ui.scope end
    if not M.AuraLists.Select(ui, ui.partByKey[ui.inspectedKey]) then ShowPreview(ui) end
end
function adapter.OnScope(scope, ui)
    if IsGroupOwner(scope) then lastOwner = scope end
    if ui and ui.groupBox then ui.groupBox._msuf2SelectionBar.inspectedStatus = nil end
    M.AuraLists.Hide(ui)
    if ui.copyPopup then ui.copyPopup.Hide() end
    if ui.groupHost and M.EditorPreview.Shown(ui.groupHost) then ShowPreview(ui) end
end
function adapter.OnHide(ui)
    if ui.previewTask then ui.previewTask:Cancel() end
    if ui.prioritySample then ui.prioritySample:Hide() end
    HideCompanion(ui)
    M.AuraLists.Hide(ui)
    if ui.copyPopup then ui.copyPopup.Hide() end
    if ui.groupBox then M.EditorPreview.Detach(ui.groupBox) ui.groupBox:Hide() end
    if ui.priorityTools then ui.priorityTools:Hide() end
end
function adapter.PreviewField(ui, _, setting)
    local box = ui.groupBox
    if not (box and box:IsVisible()) then return end
    if setting.previewSize then
        return box._handles["status_" .. (setting.status and setting.status.value or "showGroupNumber")]
    end
    -- Keep a base row available when its preview axis edits a raid-size override.
    if setting.previewHandle == "frame" then
        local _, conf, w, h = GroupSizeTarget()
        return conf and conf.enabled ~= false and (setting.geometry == w or setting.geometry == h) and box or nil
    end
    -- An offset handle that is hidden or locked (a portrait filling the bar) moves nothing: its row stays.
    local handle = setting.previewHandle and box._handles[setting.previewHandle]
    if handle and M.GroupPreviewSelection.GroupSelection.IsPlaced(handle) then return handle end
end
local axisFields = { x = "editX", y = "editY", width = "editW", height = "editH" }
function adapter.FocusSetting(ui, part, setting)
    if PreviewQueued(ui) then BuildPreview(ui) end
    local handle, box = adapter.PreviewField(ui, part, setting), ui.groupBox
    if not handle then return end
    if setting.previewSize then return M.PreviewSelectionBar.InspectStatus(box, handle, true) end
    if M.IsConfigCombatLocked() then return end
    -- The frame size fields answer while the frame itself is the selection.
    if handle == box then M.PreviewSelectionBar.Deselect(box)
    elseif not M.PreviewSelectionBar.SelectHandle(box, handle) then return end
    local input = box._msuf2SelectionBar[axisFields[setting.geometry]]
    if input:IsVisible() and input:IsEnabled() then input:SetFocus() end
    return true
end
local MEMBERS = {
    { "Newtank", "WARRIOR", "TANK", 0.72, 0.78, 0.61, 0.43 },
    { "Newhealer", "PALADIN", "HEALER", 0.86, 0.96, 0.55, 0.73 },
    { "Newmage", "MAGE", "DAMAGER", 0.64, 0.25, 0.78, 0.92 },
    { "Newhunter", "HUNTER", "DAMAGER", 0.94, 0.67, 0.83, 0.45 },
    { "Newrogue", "ROGUE", "DAMAGER", 0.45, 1, 0.96, 0.41 },
}
local function SelectMember(button)
    local box, member = button.box, button.member
    if not box:IsVisible() or M.IsConfigCombatLocked() then return end
    local scope = box._msuf2MemberScope
    box._msuf2Member, box._msuf2MemberByScope[scope] = member, member
    M.GroupPreviewModel.SetPreviewRole(scope, member[3])
    for _, row in ipairs(box._msuf2Members) do row:SetAlpha(row == button and 1 or 0.48) end
    box:RequestRefresh("GROUP_PREVIEW_ROLE")
end
local function MemberPicker(box, scope, shown)
    if shown and not box._msuf2Members then
        local stage = box._stage
        box._msuf2Members, box._msuf2MemberByScope = {}, {}
        for i, member in ipairs(MEMBERS) do
            local row = CreateFrame("Button", nil, stage)
            row:SetSize(94, 18)
            row:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 18, 18 + (#MEMBERS - i) * 22)
            row:SetFrameLevel(stage:GetFrameLevel() + 100)
            local fill = row:CreateTexture(nil, "ARTWORK")
            fill:SetAllPoints(row)
            fill:SetColorTexture(member[5], member[6], member[7], 1)
            row:SetScript("OnClick", SelectMember)
            row.box, row.member = box, member
            box._msuf2Members[i] = row
            M.AddTooltip(row, member[1], M.GroupPreviewModel.GF_PREVIEW_ROLE_LABELS[member[3]])
        end
    end
    if not box._msuf2Members then return end
    local chosen = box._msuf2MemberByScope[scope]
    local role = M.GroupPreviewModel.PreviewRole(scope)
    if not chosen or chosen[3] ~= role then
        chosen = MEMBERS[role == "TANK" and 1 or role == "DAMAGER" and 3 or 2]
        box._msuf2MemberByScope[scope] = chosen
    end
    box._msuf2Member = chosen
    for _, row in ipairs(box._msuf2Members) do
        row:SetShown(shown)
        row:SetAlpha(row.member == chosen and 1 or 0.48)
    end
end

function adapter.SyncSample(ui, part)
    local box = ui.groupBox
    if not box or not IsGroupOwner(ui.scope) then return end
    local auraHome = part.lane == "buff" or part.lane == "debuff"
    if box._msuf2AuraHome ~= auraHome or box._msuf2MemberScope ~= ui.scope then
        box._msuf2AuraHome, box._msuf2MemberScope = auraHome, ui.scope
        MemberPicker(box, ui.scope, auraHome)
        box:RequestRefresh("MSUF2_EDITOR_SAMPLE_LAYER")
    end
    M.EditorPreview.SyncSampleLayers(box, part.key)
end

-- The preview handle of a part with a lane or status of its own (Buffs, Debuffs, status icons, Group Number).
local function LaneKey(part)
    local status = part.presence and part.presence.status
    return status and "status_" .. status.value or part.key == "Group Number" and "status_showGroupNumber"
        or part.lane == "externals" and "external" or part.lane
end
function adapter.Hover(ui, part, entering)
    local box = ui.groupBox
    local handle = entering and box and M.EditorPreview.Shown(box) and box._handles[LaneKey(part) or ""]
    if handle and handle:IsShown() and handle._msufPlaced ~= false then return M.EditorPreview.HoverHandle(box, handle) end
    if part.key then M.EditorPreview.HoverPart(ui.scope, part.key, entering) end
end

function adapter.Select(ui, part)
    if ui.scope == "priority" then return ShowPreview(ui) end
    if part.companion then return ShowCompanion(ui, part.companion, part.owner) end
    if M.AuraLists.Select(ui, part) then return end
    if PreviewQueued(ui) then BuildPreview(ui) end
    local box = ui.groupBox
    if not box then return end
    UpdateLayoutGrid(ui)
    -- What the pick replaces goes in combat as well (nothing follows then): the mark of the part before, the sample layer of the part
    -- before, and the selection the list tool left held (SuspendSelection), unless it is that element's own part (Back from the tool).
    M.EditorPreview.ClearMark(box)
    adapter.SyncSample(ui, part)
    local key = LaneKey(part)
    if box._msufGFSuspendedSelectionKey ~= key then box._msufGFSuspendedSelectionKey = nil end
    if not M.EditorPreview.Shown(box) or M.IsConfigCombatLocked() then return end
    box._msuf2SelectionBar.inspectedStatus = nil
    local handle = key and box._handles[key]
    if handle and handle._statusSpec and M.PreviewSelectionBar.InspectStatus(box, handle) then return end
    if handle and handle:IsShown() and handle._msufPlaced ~= false then
        M.PreviewSelectionBar.SelectHandle(box, handle)
        -- Selected here: nothing is left held for a repaint to bring back after a deselect.
        box._msufGFSuspendedSelectionKey = nil
    elseif not M.EditorPreview.SelectPart(ui.scope, part.key, ui.inspectedSetting) and box._selectedHandle and box._selectedHandle._cfgTextKind then
        M.PreviewSelectionBar.SelectHandle(box, nil)
    end
end

M.EditorShell.Register("groupframes", { scopes = scopes, scopeLabels = byScope, global = "Whole group" }, adapter)
local nextScope = "party"
function Editor.CurrentScope()
    local ui = M.cache[PAGE] and M.cache[PAGE].editorUI
    local scope = ui and ui.scope or nextScope
    if Sections.Titles[scope] then
        local part = ui and ui.partByKey and ui.partByKey[ui.inspectedKey]
        return part and part.companion == scope and part.owner or lastOwner
    end
    return scope ~= "priority" and scope or nil
end
local function Build(ctx)
    if ctx.hiddenBuild then return end
    local ui = M.EditorShell.Attach(ctx, { module = "groupframes", scope = nextScope, title = "Group Frames",
        preview = function(editor, parent)
            editor.groupHost = CreateFrame("Frame", nil, parent)
            return { frame = editor.groupHost }
        end })
    ctx.entry.editorUI = ui
    M.TrackRefresh(ctx, function()
        if M.activeKey == PAGE and M.EditorPreview.Shown(ui.groupHost) then
            if Sections.Titles[ui.scope] then ShowCompanion(ui, ui.scope, Editor.CurrentScope())
            elseif ui.scope == "priority" then
                if not ui.priorityTools or not ui.priorityTools:IsVisible() then adapter.OnShow(ui) end
            elseif ui.groupBox and M.EditorPreview.Shown(ui.groupBox) and M.EditorPreview.Attached(ui.groupBox, ui.scope) then
                UpdateLayoutGrid(ui)
                ui.groupBox:RequestRefresh("GROUP_EDITOR_SETTINGS")
            else adapter.OnShow(ui) end
        end
    end)
end
M.RegisterPage(PAGE, { title = "Group Frames", build = Build, refreshInPlace = true })
function Editor.ResolveCompanion(owner, page, exact)
    return Sections.Resolve(owner, page, exact, Parts)
end
-- "Party Raid Marker" names the marker on Party, including when both nouns translate
-- to the same words used for the Raid scope. The menu owns the client-filtered list.
function Editor.StatusQueryTarget(query, normalize)
    for _, scope in ipairs(M.GroupPage.SCOPE_VALUES) do
        if MSUF.Client.SupportsGroupKind(scope.value) then
            local prefix = normalize(M.Tr(scope.text)) .. " "
            if query:sub(1, #prefix) ~= prefix then prefix = normalize(scope.text) .. " " end
            if query:sub(1, #prefix) == prefix then
                local name = query:sub(#prefix + 1)
                for _, item in ipairs(M.GroupPage.GF_STATUS_ICON_SPECS) do
                    if name == normalize(item.text) or name == normalize(M.Tr(item.text))
                        or (item.value == "layerStatusText" and name == "layer status") then
                        return { pageKey = "gf_indicators", controlSuffix = ".status.indicator." .. scope.value .. "." .. item.value:lower() }
                    end
                end
            end
        end
    end
end

local function Open(scope, part)
    local companion = Sections.CompanionKeys[part]
    if companion then
        local owner = scope or Editor.CurrentScope() or lastOwner
        if not byScope[companion] or not IsGroupOwner(owner) then return false end
        scope, part = companion, owner
    end
    if M.BlockCombatAction() then return false end
    local resume = not scope and not part
    if resume and M.LooksPage.Wants("groups") then return M.LooksPage.Select("groups") end
    local current = M.cache[PAGE] and M.cache[PAGE].editorUI
    if not scope and current then scope = part and Editor.CurrentScope() or current.scope end
    nextScope = byScope[scope] and scope or byScope[M.gfScope] and M.gfScope or "party"
    if not M.SelectPage(PAGE, nil, resume) then return false end
    local ui = M.cache[PAGE].editorUI
    if ui.scope ~= nextScope then ui:SetScope(nextScope) end
    if part then ui:SelectPart(part, true) end
    return ui
end

function Editor.Open(scope, part)
    return M.NavigateMenu(Open, scope, part)
end
function Editor.Restore(scope, owner)
    if Sections.Titles[scope] and IsGroupOwner(owner) then lastOwner = owner end
    return Editor.Open(scope)
end
