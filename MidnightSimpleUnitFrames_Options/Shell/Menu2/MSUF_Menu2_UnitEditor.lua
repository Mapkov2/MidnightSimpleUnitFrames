local _, MSUF = ...
local M = MSUF.MSUF2
local Editor = {}
M.UnitEditor = Editor
local SCOPES = M.EditorCatalog.Scopes("Unit frames")
local UNIT_SCOPES = {}
for _, scope in ipairs(SCOPES) do
    if scope ~= "all frames" and M.SupportsFrameScope(scope) then UNIT_SCOPES[#UNIT_SCOPES + 1] = scope end
end
local DEFAULTS_SCOPES = { "all frames" }
local labels = { ["all frames"] = "All frames", player = "Player", target = "Target", targettarget = "Target of target",
    focus = "Focus", focustarget = "Focus target", pet = "Pet", pettarget = "Pet target", boss = "Boss", arena = "Arena" }
local SPEC = { scopes = UNIT_SCOPES, scopeLabels = labels, global = "Whole frame" }
local DEFAULTS_SPEC = { scopes = DEFAULTS_SCOPES, scopeLabels = labels, global = "Whole frame" }
local cachedParts = {}
local markerControls = {
    ["selected.enabled"] = { "show", "Shown", "shown" }, ["selected.size"] = { "size", "Size", "size" },
    ["selected.anchor"] = { "anchor", "Anchor", "size" }, ["selected.symbol"] = { "symbol", "Symbol", "look" },
    ["selected.customicon"] = { "customIcon", "Custom icon", "look" },
    -- The fourth entry is the row's shown name where it differs from the word Search matches.
    ["placement.msuf2_status_layer"] = { "layer", "Layer", "layer", "Layer (1-30)" },
    ["placement.msuf2_pet_xp_width"] = { "width", "Bar width", "size" },
    ["selected.reset"] = { "anchor", "Reset selected", "look" },
}
-- Legacy links point at the same marker fields as the corresponding editor rows.
local markerAliases = { ["advanced.reset"] = "selected.reset", ["placement.msuf2_status_adv_layer"] = "placement.msuf2_status_layer" }
function Editor.StatusField(control)
    local suffix = control:match("%.unit%.status%.(.+)$")
    local descriptor = markerControls[markerAliases[suffix] or suffix]
    return descriptor and descriptor[1]
end

-- An indicator's properties share controls across several icons. Resolve the
-- exact spec used by the inspector, including client-only indicators and translations.
function Editor.StatusQueryTarget(query, normalize)
    local icon = normalize(M.Tr("Icon"))
    local candidates = {}
    local function Qualifier(suffix, field, title)
        for _, name in ipairs({ normalize(title), normalize(M.Tr(title)) }) do
            local tail = " " .. name
            if query:sub(-#tail) == tail then
                candidates[#candidates + 1] = { query:sub(1, -#tail - 1), suffix, field, title }
                return
            end
        end
    end
    Qualifier("selected.text_settings", "color", "Color")
    for suffix, descriptor in pairs(markerControls) do Qualifier(suffix, descriptor[1], descriptor[2]) end
    if #candidates == 0 and (query:find("icon", 1, true) or icon ~= "" and query:find(icon, 1, true)) then
        candidates[1] = { query, "presence", "show", "Icon" }
    end
    for _, candidate in ipairs(candidates) do
        local subject, suffix, field, title = unpack(candidate)
        for _, scope in ipairs(SCOPES) do
            if scope ~= "all frames" and M.SupportsFrameScope(scope) then
                local prefix = normalize(M.Tr(labels[scope])) .. " "
                if subject:sub(1, #prefix) ~= prefix then prefix = scope .. " " end
                local named = subject:sub(1, #prefix) == prefix
                if named or suffix == "presence" and scope == "player" then
                    local requested = named and subject:sub(#prefix + 1) or subject
                    for _, item in ipairs(M.UnitPage.StatusValues(scope)) do
                        local name, localName = normalize(item.text), normalize(M.Tr(item.text))
                        if requested == name or requested == localName or requested == name .. " icon"
                            or requested == localName .. " " .. icon or requested == localName .. icon
                            or requested == icon .. " " .. localName or requested == icon .. " de " .. localName then
                            local spec = M.UnitPage.FindStatusSpec(scope, item.value)
                            if field == "color" and (spec.textIndicator or spec.inlineName or spec.statusTextState) or spec[field] then
                                local presence, label = suffix == "presence", M.Tr(item.text)
                                local control = presence and (named and "status.selected.enabled" or M.UnitPage.StatusIndicatorPath(spec.value))
                                    or "status." .. suffix
                                return { pageKey = "uf_" .. scope, controlSuffix = ".unit." .. control,
                                    indicator = item.value, indicatorLabel = field == "show" and label or nil,
                                    statusKey = field ~= "color" and scope .. "." .. spec[field] or nil,
                                    displayLabel = presence and label or label .. " - " .. M.Tr(title) }
                            end
                        end
                    end
                end
            end
        end
    end
end

local function MarkerSetting(scope, row, suffix, spec)
    local descriptor = markerControls[suffix]
    local field = descriptor[1]
    local label = M.Tr(spec.text)
    if field ~= "show" then label = label .. " - " .. M.Tr(descriptor[4] or descriptor[2]) end
    local setting = { key = row.control .. "\031" .. spec.value, control = row.control,
        page = row.page, section = row.section, group = descriptor[3], status = spec.value,
        savedKey = scope .. "." .. spec[field], prepareKind = "unitStatus", prepareValue = spec.value,
        kind = row.kind, label = label, marker = spec.text, localizedLabel = true, previewSize = field == "size",
        layer = field == "layer", basics = field == "show" }
    if suffix == "selected.reset" then
        setting.aliases = { "menu2." .. row.page .. ".unit.status.advanced.reset" }
    elseif field == "layer" then
        setting.aliases = { "menu2." .. row.page .. ".unit.status.placement.msuf2_status_adv_layer" }
    elseif field == "show" then
        setting.aliases = { "menu2." .. row.page .. ".unit." .. M.UnitPage.StatusIndicatorPath(spec.value) }
    end
    return setting
end

function Editor.StatusSwitch(scope, row, value)
    local spec = M.UnitPage.FindStatusSpec(scope, value)
    if spec and spec.value == value and spec.show then return MarkerSetting(scope, row, "selected.enabled", spec) end
end

local function AddMarkerRows(part, scope, row, seen)
    local suffix = row.control:match("%.unit%.status%.(.+)$")
    if suffix == "selected.iconstyle" or markerAliases[suffix] then return true end
    -- Each legacy indicator link is an alias of its real sidebar switch.
    if row.prepareKind == "unitStatusIndicator" and suffix and suffix:match("^indicator%.") then return true end
    local descriptor = markerControls[suffix]
    if not descriptor then return false end
    if seen[suffix] then return true end
    seen[suffix] = true
    local field = descriptor[1]
    for _, item in ipairs(M.UnitPage.StatusValues(scope)) do
        local spec = M.UnitPage.FindStatusSpec(scope, item.value)
        if spec[field] then
            local setting = MarkerSetting(scope, row, suffix, spec)
            part.settings[#part.settings + 1] = setting
            if field == "show" then
                part.switches = part.switches or {}
                part.switches[#part.switches + 1] = setting
            end
        end
    end
    return true
end
local presenceControls = {
    ["unit.basics.enabled"] = "Whole frame", ["unit.power.show"] = "Power",
    ["unit.portrait.enabled"] = "Portrait", ["unit.castbar.enabled"] = "Castbar",
    ["unit.castbar.feature.msuf2_castbar_icon"] = "Castbar icon", ["unit.castbar.feature.msuf2_castbar_text"] = "Castbar text",
    ["unit.castbar.show_target_name"] = "Cast target text", ["unit.castbar.feature.msuf2_castbar_time"] = "Castbar time",
    ["auras.unit-workspace.lane.buff.layout.visible"] = "Buffs", ["auras.unit-workspace.lane.debuff.layout.visible"] = "Debuffs",
    ["auras.custom-container.setup.enabled"] = true, ["auras.custom-container.target-dots.enabled"] = true,
    ["auras.custom-container.player-defensives.enabled"] = true,
    ["menu2.classpower.advanced.layout.enabled"] = "Class resource",
    ["menu2.classpower.advanced.player.hp.enabled"] = "Extra health bar",
    ["menu2.classpower.advanced.detached.power.enabled"] = "Player power bar",
    ["menu2.classpower.advanced.alternative.mana.enabled"] = "Alt mana bar",
}
-- These independent display switches belong to multi-element parts. Keep the inspector and the left list on one setting.
local switchControls = {
    ["menu2.opt.bars.global.rounded.rounded.frames.enabled"] = true, ["menu2.opt.bars.global.slanted.enabled"] = true,
    ["unit.text.name.show"] = true, ["unit.text.hp.show"] = true, ["unit.text.power.show"] = true,
    ["unit.dispel.overlay.enabled"] = true, ["unit.dispel.symbol.enabled"] = true,
    ["unit.texture_layer.enabled"] = true, ["unit.trinket.show"] = true,
    ["menu2.opt.bars.global.absorb.positive.enabled"] = true, ["menu2.opt.bars.global.absorb.negative.enabled"] = true,
    ["menu2.opt.bars.global.absorb.heal.prediction.enabled"] = true, ["menu2.opt.bars.global.gloss.health.enabled"] = true,
    ["menu2.opt.bars.global.gloss.power.enabled"] = true, ["menu2.opt.castbar.global.textures.castbar.show.spark"] = true,
    ["menu2.opt.castbar.global.textures.castbar.show.glow"] = true, ["menu2.opt.castbar.global.textures.castbar.show.latency"] = true,
}
presenceControls["menu2.opt.castbar.global.gcd.show.gcdbar"] = "GCD bar"
-- Positions the unit preview draws whose catalog rows carry no geometry flag: control -> the box field of the handle and the axis.
-- PreviewField asks that handle directly; a handle with its own writer (writeOffsets) is not in its offset map.
local PREVIEW_AXES = {
    ["menu2.opt.castbar.global.gcd.gcd.bar.x"] = { "handleGcdBar", "x" }, ["menu2.opt.castbar.global.gcd.gcd.bar.y"] = { "handleGcdBar", "y" },
    ["unit.preview.selection.dispel_symbol_offset_x"] = { "handleDispelSymbol", "x" },
    ["unit.preview.selection.dispel_symbol_offset_y"] = { "handleDispelSymbol", "y" },
    ["unit.portrait.portraitdragonx"] = { "handlePortraitDragon", "x" }, ["unit.portrait.portraitdragony"] = { "handlePortraitDragon", "y" },
}
local function StatusSetting(scope, row)
    if row.section ~= "status_icons" then return end
    local suffix = row.control:match("%.unit%.(status%..+)$")
    if not suffix then return end
    local value = row.prepareKind == "unitStatus" and row.prepareValue
        or suffix == "status.raid_group.style" and "raidgroupname"
        or suffix == "status.level.difficulty_color" and "level"
    if not value and (suffix:find("status_test", 1, true) or suffix:find("status_adv_test", 1, true)
        or suffix == "status.midnight_style") then
        local unit = row.page:match("^uf_(%a+)$")
        for _, item in ipairs(M.UnitPage.StatusValues(unit)) do
            local spec = M.UnitPage.FindStatusSpec(unit, item.value)
            if spec and (suffix == "status.midnight_style" and spec.symbol or spec.statusRuntime) then value = spec.value break end
        end
    end
    return value
end
-- Player already has the Class Resources selector. Other bars keep the
-- selector next to their own width slider and use the same unit scope.
local function AddWidthMode(part, width)
    local id = width.control .. "mode"
    part.settings[#part.settings + 1] = {
        control = id, key = id, page = width.page, savedKey = width.savedKey .. "Mode",
        kind = "dropdown", label = "Width mode", group = "size", section = width.section,
    }
end
local function AddHighlights(part, anchor)
    local control = anchor.control:gsub("onlyimportant$", "highlights")
    local saved = anchor.savedKey:gsub("onlyImportant$", "highlights")
    part.settings[#part.settings + 1] = {
        control = control, key = control .. "\031" .. anchor.prepareKind .. "\031" .. anchor.prepareValue,
        savedKey = saved, page = anchor.page, section = anchor.section, group = anchor.group, kind = "toggle",
        label = "MSUF Highlights", prepareKind = anchor.prepareKind, prepareValue = anchor.prepareValue,
    }
end
-- The catalog's parts of a scope (sources) as its editor parts, appended to parts.
local function AddSources(parts, scope, sources)
    local seenMarkers, SwitchLabel, hidden = {}, M.UnitEditorRows.SwitchLabel, M.EditorSpecs.HiddenOn(scope)
    for _, source in ipairs(sources) do
        local part = { key = source.id, label = source.id, settings = {} }
        if source.id ~= "GCD bar" or M.CastbarGCDBarSupported() then parts[#parts + 1] = part end
        for _, group in ipairs(source.groups) do
            for _, row in ipairs(group.rows) do
                if not (row.section == "status_icons" and AddMarkerRows(part, scope, row, seenMarkers) or hidden[row.control]) then
                    -- The catalog decodes fresh rows on every call, so a row becomes its setting in place: a thousand tables less
                    -- per scope. It keeps every catalog field but scope (the catalog's native scope, no field of a setting).
                    local setting, control, prepare, label = row, row.control, row.prepareKind, SwitchLabel(row)
                    setting.plainLabel = label ~= row.label or nil
                    setting.label, setting.localizedLabel, setting.savedKey, setting.scope = label, false, row.key, nil
                    setting.key = prepare and control .. "\031" .. prepare .. "\031" .. row.prepareValue or control
                    setting.status, setting.group, setting.color = StatusSetting(scope, row), group.id, row.kind == "color"
                    setting.layer = group.id == "layer" or row.geometry == "layer"
                    if row.page == "auras3_styling" and not prepare then
                        local appearance = setting.savedKey:match("^auras3%.shared%.appearanceIconShapes%.([%w]+)$")
                        if appearance then setting.prepareKind, setting.prepareValue = "auraStyleContainer", appearance end
                    end
                    local suffix = control:match("^menu2%.uf_[a-z]+%.(.+)$") or control
                    local axis = scope ~= "all frames" and PREVIEW_AXES[suffix]
                    if axis then setting.geometry, setting.handleField = axis[2], axis[1] end
                    if suffix == "unit.castbar.use_msuf" then setting.castbarRestore = true end
                    if suffix == "unit.anchoring.anchor_point" then setting.anchorPoint = true end
                    -- Focus Target's own page held this button (the catalog files it under Focus, whose key it writes).
                    if suffix == "unit.basics.enable_now" and row.page == "uf_focustarget" then
                        setting.enableFocus, setting.label = true, "Enable Focus"
                    end
                    local shown = presenceControls[suffix]
                    if row.kind == "toggle" and (shown == true or shown == part.key) then part.presence = setting end
                    if row.kind == "toggle" and switchControls[suffix] then
                        part.switches = part.switches or {}
                        if suffix == "unit.texture_layer.enabled" then setting.switchLabel = group.id end
                        part.switches[#part.switches + 1] = setting
                    end
                    if scope ~= "player" and suffix == "unit.power.detachedpowerbarwidth" then AddWidthMode(part, setting) end
                    part.settings[#part.settings + 1] = setting
                    if suffix == "auras.unit-workspace.lane.buff.filters.onlyimportant" then AddHighlights(part, setting) end
                    if suffix == "unit.anchoring.anchor_to" and scope ~= "all frames" then
                        M.EditorSpecs.AddAnchorFields(part, scope)
                        M.EditorSpecs.AddCooldownAnchor(part, scope)
                    end
                    if suffix == "unit.castbar.width_mode" and scope == "player" then
                        local id = "menu2.uf_player.unit.castbar.detached"
                        part.settings[#part.settings + 1] = { key = id, control = id, page = row.page, section = row.section,
                            kind = "toggle", group = "size", label = "Detach castbar from unit frame", savedKey = "general.castbarPlayerDetached" }
                    end
                    if suffix == "unit.texture_layer.enabled" or suffix == "unit.texture_layer.anchortarget"
                        or suffix == "unit.texture_layer.combat_state" then
                        M.EditorSpecs.AddTextureRows(part, setting, scope, suffix)
                    end
                    if suffix == "unit.basics.health_color_mode" and scope ~= "all frames" then
                        M.EditorSpecs.AddBarSettings(part, scope, setting.section)
                        local own = "menu2.uf_" .. scope .. ".unit.basics.health_color"
                        part.settings[#part.settings + 1] = { key = own, control = own, page = "uf_" .. scope,
                            savedKey = scope .. ".healthBarColor", group = "look", section = setting.section,
                            kind = "color", color = true, label = "Health bar color", barField = "healthBarColor" }
                    end
                    if setting.savedKey == "general.castbarAccentLastTick" then
                        local id = M.EditorSpecs.CastbarFontControl("castbarChannelTickSound")
                        part.settings[#part.settings + 1] = { key = id, control = id, page = row.page, section = row.section,
                            kind = "toggle", group = group.id, label = "Play a sound on channel ticks",
                            savedKey = "general.castbarChannelTickSound", basics = true, scalarReset = true }
                    end
                    M.UnitEditorRows.AddTextSlots(part, setting)
                    local test = M.EditorSpecs.BorderTestSetting(control, scope)
                    if test then part.settings[#part.settings + 1] = test end
                end
            end
        end
        if scope ~= "all frames" then M.EditorSpecs.AddCastbarTextRows(part, scope) end
        if scope == "player" then M.EditorSpecs.AddClassPowerTextRows(part) end
        -- The two live-preview switches of the Dispel cards have no saved key, so the catalog lists none (and none on a client without the core hook).
        if source.id == "Dispel" and scope ~= "all frames" then
            for _, setting in ipairs(M.EditorSpecs.DispelPreviewSettings(scope)) do part.settings[#part.settings + 1] = setting end
        end
    end
end
-- Player's timer bars: their keys are shared ones (All frames catalog) and only their rows are read, when a timer is first asked for
-- (UnitEditorSections AddTimers).
local function TimerRows()
    local rows = {}
    AddSources(rows, "player", M.EditorCatalog.Scope("Unit frames", "all frames", nil, "Timer bars"))
    M.EditorSpecs.AddTimerTextRows(rows[1])
    M.UnitEditorOverrides.Decorate(rows, "player")
    return rows[1].settings
end
local function Parts(scope)
    if cachedParts[scope] then return cachedParts[scope] end
    local parts = {}
    AddSources(parts, scope, M.EditorCatalog.Scope("Unit frames", scope))
    if scope == "target" then M.EditorSpecs.AddTargetResource(parts) end
    if scope == "all frames" then
        M.UnitEditorAuraRows.ArrangeAppearance(parts)
        M.UnitEditorSections.PrepareShared(parts)
        M.FrameDefaults.Attach(parts)
        M.FrameDefaultsSteps.Attach(parts)
    else
        parts = M.UnitEditorSections.Arrange(parts, scope)
        M.FrameDefaultsSteps.AttachUnit(parts)
    end
    if M.UnitEditorOverrides then M.UnitEditorOverrides.Decorate(parts, scope) end
    M.AuraLists.AddPart(parts, scope)
    if scope == "player" then M.UnitEditorAuraRows.AddBlizzardFrames(parts) end
    M.UnitEditorSections.PlaceLater(parts)
    if scope == "player" then M.UnitEditorSections.AddTimers(parts, TimerRows) end
    cachedParts[scope] = parts
    return parts
end

local SyncAuraSamples
-- A scene choice belongs to the canvas. No profile writes, history entries or live unit mutations.
local function SamplePicker(box, ui)
    local anchor = box.animateCombatButton
    if not anchor then return end
    local scenes = {
        { value = "normal", text = "Normal" }, { value = "name", text = "Long name" },
        { value = "boss", text = "Boss HP" }, { value = "low", text = "Low HP" },
        { value = "shield", text = "Absorb" }, { value = "heal", text = "Heal absorb" },
        { value = "auras", text = "Full auras" }, { value = "cast", text = "Long cast" },
    }
    local theme = M.Theme
    local button = theme.Button(box.canvas, "Sample", 108, anchor:GetHeight(), { history = false, noSearch = true })
    box.samplePicker = button
    button:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
    button:SetFrameLevel(anchor:GetFrameLevel())
    button._msuf2DropdownPreferredWidth = 210
    local items
    local function Pick(value)
        if M.IsConfigCombatLocked() or not button:IsVisible() then return end
        for _, item in ipairs(items) do
            if item.value == value then
                if value ~= "normal" and box._animationEnabled then box.StopSampleAnimation() end
                box.previewExample = value ~= "normal" and value or nil
                theme.SetTranslatedText(button._msuf2Label, M.Tr(box.previewExample and item.text or "Sample"))
                button:SetActive(box.previewExample ~= nil)
                box:RequestRefresh("MSUF2_UNIT_EDITOR")
                return
            end
        end
    end
    button:SetScript("OnClick", function()
        if M.IsConfigCombatLocked() then return end
        local scope = ui.scope
        items = {}
        for _, item in ipairs(scenes) do
            if (item.value ~= "cast" or M.UnitPage.CASTBAR_FIELDS[scope])
                and (item.value ~= "auras" or M.UnitPage.AURA_COPY_UNITS[scope]) then items[#items + 1] = item end
        end
        M.Widgets.OpenDropdown(button, items, box.previewExample or "normal", function(value)
            if ui.scope == scope then Pick(value) end
        end)
    end)
    button:HookScript("OnHide", function()
        if M.Widgets.IsDropdownOpen(button) then M.Widgets.CloseDropdown() end
    end)
    function box.ClearExample()
        if M.Widgets.IsDropdownOpen(button) then M.Widgets.CloseDropdown() end
        if not box.previewExample then return end
        box.previewExample = nil
        theme.SetTranslatedText(button._msuf2Label, M.Tr("Sample"))
        button:SetActive(false)
    end
end

local function BuildUnit(parent, ui)
    local panel = { _msufLastApplyKey = ui.scope, _msufAPI = {} }
    function panel._msufGetCurrentKey() return ui.scope end
    function panel._msufIsFramesTab() return true end
    function panel._msufAPI.ApplySettingsForKey(key)
        M.RequestUnitDomains(key, "MSUF2_UNIT_PREVIEW_APPLY", { preview = true, text = true, history = false })
    end
    local box = MSUF.MSUF_Menu2_CreateUnitPreviewBox(parent, panel, math.max(parent:GetWidth(), 220), 330, { smartEditor = true })
    box._msuf2PinnedPreviewPageKey = "uf_editor"
    box:SetAllPoints(parent)
    box:SetClipsChildren(true)
    M.PreviewSelectionBar.ShowFrameOnly(box, box.canvas, ui)
    SamplePicker(box, ui)
    -- The frame's own size and place stand on the bar from the first paint, whenever no element is selected.
    M.PreviewSelectionBar.SetFrameSize(box, M.UnitFrameSize)
    panel.unitPreviewBox = box
    if ui._msuf2BindPreviewBox then ui._msuf2BindPreviewBox(box, box.canvas, box._msuf2SelectionBar) end
    function ui.previewSelected(tab, part, handle, source)
        if ui.scope ~= tab then return false end
        local selected = M.EditorPreview.InspectPart(ui, part, handle, source)
        -- A click in the preview picks the part without adapter.Select (SelectPart(..., false)): the samples follow it here too.
        if selected then SyncAuraSamples(ui, ui.partByKey[ui.inspectedKey]) end
        return selected
    end
    return box
end

-- An aura part is the one place the preview draws each lane's samples up to its max: the icons cost every render.
local function AuraSamples(ui, key)
    if key == nil then return end
    local memo = ui.auraSampleMemo
    if not memo or memo.scope ~= ui.scope then
        memo = { scope = ui.scope }
        ui.auraSampleMemo = memo
    end
    local samples = memo[key]
    if samples == nil then
        samples = M.AuraLists.Supports(ui.scope, key)
        memo[key] = samples
    end
    return samples or nil
end

-- What the preview draws of the part: its samples, and the lane it edits with that lane's Glow effect. True when that changed.
local function SetAuraPart(ui, box, key)
    local samples = AuraSamples(ui, key)
    local lane = samples and M.AuraLists.Lane(key)
    local changed = box._msuf2AuraSamples ~= samples or box._msuf2AuraLane ~= lane
    box._msuf2AuraSamples, box._msuf2AuraLane = samples, lane
    return changed
end

-- The preview draws the samples of the part that is inspected (its auras, a Player timer bar), whichever way it was picked: a
-- list row, a jump or a preview click.
function SyncAuraSamples(ui, part)
    local box = ui.unitBox
    if not (box and part and ui.scope ~= "all frames") then return end
    M.TimerBarPreview.Show(box, part.timer)
    if SetAuraPart(ui, box, part.key) then box:RequestRefresh("MSUF2_UNIT_EDITOR") end
end

-- The build a cold show left to the next frame (adapter.OnShow): whatever shows the preview first, and the page hiding, drop it.
local function DropQueuedPreview(ui)
    ui.previewTask:Cancel()
    ui.previewTask = nil
end

-- quiet: the part select that follows draws no zoom (a new scope). An opened editor selects nothing, so the first pick zooms.
local function ShowPreview(ui, quiet)
    if ui.previewTask then DropQueuedPreview(ui) end
    local container = ui.previewHost
    if not container then return end
    if ui.scope == "all frames" then
        if M.UnitSectionsShared and M.UnitSectionsShared.StopHealthChangeDemo then M.UnitSectionsShared.StopHealthChangeDemo() end
        M.EditorPreview.Attach(nil)
        if ui.unitBox then ui.unitBox:Hide() end
        if not ui.sharedSample then
            ui.sharedSample = M.SharedFrameSample.Attach(container, ui)
            if ui._msuf2BindPreviewBox then ui._msuf2BindPreviewBox(ui.sharedSample, ui.sharedSample.host) end
        end
        ui.sharedSample:ShowPart(ui.inspectedKey)
        return
    end
    if ui.sharedSample then ui.sharedSample:Hide() end
    ui.unitBox = ui.unitBox or BuildUnit(container, ui)
    local box = ui.unitBox
    if box._msufPanel._msufLastApplyKey ~= ui.scope then
        box._msufPanel._msufLastApplyKey = ui.scope
        box._msuf2EditorOffsets = nil
    end
    M.EditorPreview.Release(box)
    -- The part select that comes with a new scope draws no zoom: the view starts at Fit (adapter.Select ends the flag).
    box._msuf2NoZoom = quiet
    SetAuraPart(ui, box, ui.inspectedKey)
    -- A new scope renders below, before its part is picked: the dispel samples of the part left are closed first.
    if quiet then M.EditorPreview.SyncSampleLayers(box, nil) end
    M.EditorPreview.Attach(box, ui.scope, ui.previewSelected)
    box:Show()
    -- A box that never rendered renders now: the part select that follows needs its handles (BuildUnit's zoom refresh used to do this).
    box:RequestRefresh((box.key ~= ui.scope or not box._mockScale) and "MSUF2_UNIT_EDITOR_SCOPE" or "MSUF2_UNIT_EDITOR")
end

-- A pick or a search jump before that frame needs the handles now: the queued build runs at once. The inspector then lists anew
-- the rows the preview places (EditorShellPanels' FollowsPreview), which it listed without a preview.
local function BuildQueuedPreview(ui)
    ShowPreview(ui)
    ui.refreshEditorControls = true
end

local function Preview(ui, parent)
    local host = CreateFrame("Frame", nil, parent)
    ui.previewHost = host
    -- The page is constructed while its wrapper is hidden. Native previews
    -- acquire their scene and subscriptions only when the editor becomes visible.
    return { frame = host }
end

local adapter = { Parts = Parts, BuildRow = M.UnitEditorRows.BuildRow, BindPresence = M.UnitEditorRows.BindPresence }
adapter.ResetPart = M.UnitEditorReset
adapter.ResetCanEdit = M.UnitEditorOverrides.CanEdit
local scopeTabs
function adapter.ScopeTabs()
    if scopeTabs then return scopeTabs end
    scopeTabs = {}
    for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
        local page = "uf_" .. unit
        if M.editorSources[page] and M.SupportsFrameScope(unit) then
            scopeTabs[#scopeTabs + 1] = M.UnitEditorSections.ScopeTab(unit, labels[unit])
        end
    end
    return scopeTabs
end
-- A new player wants their own frame first: Player > Health, not the shared layer or an empty overview.
function adapter.DefaultPart() return "Health" end
function adapter.PartLabel(part, scope) return M.UnitEditorSections.PartName(part, scope == "all frames") end
local groups = { ["Whole frame"] = "Whole frame", Health = "Bars", ["Frame shape"] = "Bars", Power = "Bars", ["Texture layer"] = "Bars",
    ["Borders and highlights"] = "Bars", ["Absorb and heal prediction"] = "Bars", ["Name and texts"] = "Texts",
    Portrait = "Portrait and icons", ["Status icons"] = "Status", ["Interrupt and latency"] = "Castbars",
    ["Channel ticks"] = "Castbars", ["GCD bar"] = "Castbars",
    ["Castbar icon"] = "Castbar", ["Castbar text"] = "Castbar", ["Cast target text"] = "Castbar", ["Castbar time"] = "Castbar" }
for _, key in ipairs({ "Class resource", "Player power bar", "Extra health bar", "Alt mana bar", "Resource marks" }) do groups[key] = "Class resources" end
function adapter.GroupOrder() return M.UnitEditorSections.Order end
local ranks = { Health = 1, Power = 2, ["Absorb and heal prediction"] = 3, Castbar = 1, ["Interrupt and latency"] = 2, ["Channel ticks"] = 3,
    ["GCD bar"] = 5, Auras = 1, Buffs = 2, Debuffs = 3,
    ["Castbar icon"] = 2, ["Castbar text"] = 3, ["Cast target text"] = 4, ["Castbar time"] = 5 }
function adapter.AppliesTo(part, scope)
    if scope ~= "all frames" then return labels[scope] end
    if part.key == "GCD bar" then return "Player" end
    if part.key == "Castbar" or part.sidebarParent == "Castbar" then return "Unit Frames" end
    return "Unit Frames and Group Frames"
end
function adapter.PartRank(part)
    return part.rank or ranks[part.key] or 99
end
function adapter.PartGroup(part)
    if part.key == "Castbar" then return "Castbar" end
    return part.category or groups[part.key] or "Auras"
end
function adapter.HeaderAction(scope, ui)
    if scope == "all frames" then return end
    ui.copyAction = ui.copyAction or { label = "Copy…", click = function(button) M.EditorPilot.ShowCopy(button, ui) end }
    return ui.copyAction
end
local clientExtras, supportedExtras
-- Every rule below reads fixed fields of the setting, so a setting no rule names stays available: the walk runs once.
local alwaysAvailable = setmetatable({}, { __mode = "k" })
function adapter.IsAvailable(setting, scope)
    if alwaysAvailable[setting] then return true end
    local savedKey = setting.savedKey
    if savedKey == "general.kickReadyTimeMarker" or savedKey == "general.kickReadyTimeSegment" then
        return M.SupportsSearchTarget(setting.page, savedKey)
    end
    if setting.anchorPoint then return M.EditorSpecs.AnchorPointsEditable(scope) end
    if setting.cooldownLayout then return setting.cooldownLayout() end
    if setting.cooldownRow then return M.EditorSpecs.HasCooldownRowAnchor(scope) end
    if setting.castbarRestore then
        local _, restore = M.UnitPage.EditorCastbarNotice(scope)
        return restore == true
    end
    -- Focus Target follows Focus: the button turns both on, so it shows while either is off.
    if setting.enableFocus then
        local UP = M.UnitPage
        return not (UP.ReadBool("focus", "enabled", true) and UP.ReadBool("focustarget", "enabled", true))
    end
    if setting.page == "classpower" then
        -- The rule search drops these rows by (Search_Catalog).
        if not MSUF.Client.SupportsClassResourceSetting(savedKey) then return false end
        if setting.prepareValue == "extras" then
            if not clientExtras then clientExtras, supportedExtras = M.ResourceExtrasPage.ClientOnlySettings() end
            if clientExtras[savedKey] then return supportedExtras[savedKey] == true end
        end
    end
    if setting.section == "castbar_gcd" then return M.CastbarGCDBarSupported() end
    -- A client without a Cooldown Manager never shows the switch.
    if savedKey == "general.anchorToCooldown" then return M.UnitPage.CooldownAnchorSupported() end
    -- Nor the width mode of detached power bars, which has one choice left there: an imported mode shows the row to leave it.
    if not MSUF.Client.HostsCooldownManager and savedKey and savedKey:match("%.detachedPowerBarWidthMode$") then
        return not M.EditorSpecs.PowerBar.IsManualWidth(savedKey == "bars.detachedPowerBarWidthMode"
            and M.UnitPage.GetBars() or M.UnitPage.GetConf(scope))
    end
    if setting.control == "menu2.opt.castbar.global.interrupt.ready.kick.ready.show.nameplates" then
        return M.CastbarSuiteNameplatesSupported()
    end
    -- A slot color of a slot the resource lacks is no row: the Class resource palette lists the slots it has.
    local slot = setting.control:match("%.class%.power%.resource%.slots%.slot%.(%d+)$")
    if slot then
        local colors = M.ColorsPage
        return colors.ClassPowerSlotCount(colors.ClassPowerToken()) >= tonumber(slot)
    end
    local kind = setting.prepareKind
    if kind == "unitAuraWorkspace" or kind == "auraStyleContainer" then
        if M.UnitEditorAuraRows then return M.UnitEditorAuraRows.IsAvailable(setting, scope) end
        return true
    end
    alwaysAvailable[setting] = true
    return true
end
function adapter.Presence(part, scope, switch)
    local setting = switch or part.presence
    if setting and adapter.IsAvailable(setting, scope) then return M.UnitEditorRows.ReadPresence(setting, scope) end
end
function adapter.CanToggle(part, scope, switch)
    local setting = switch or part.presence
    return setting and adapter.IsAvailable(setting, scope) and M.UnitEditorRows.PresenceEnabled(setting, scope)
end
function adapter.SetPresence(part, scope, enabled, switch)
    local setting = switch or part.presence
    if setting then return M.UnitEditorRows.SetPresence(setting, scope, enabled) end
end
-- All frames has no unit box: PreviewField never answers for a geometry row there.
function adapter.PreviewBound(ui) return ui.scope ~= "all frames" end
function adapter.PreviewField(ui, _, setting)
    -- Frame Defaults has no unit box: its geometry rows are placed on the castbar preview (the interrupt-ready box).
    if ui.castPreview and (setting.previewPlacement or setting.geometry and ui.scope == "all frames") then
        return M.TimerBarPreview.EditorHandle(ui.castPreview, setting.savedKey)
    end
    local box = ui.scope ~= "all frames" and ui.unitBox
    if not box or not box:IsVisible() then return end
    if setting.previewSize and setting.status then
        return box.statusHandles[MSUF.UFPreview.Model.NormalizeStatusPreviewId(setting.status)]
    end
    if setting.geometry ~= "x" and setting.geometry ~= "y" then return end
    -- A handle a render makes later (the resource bars) joins the map then.
    if not box._msuf2EditorOffsets or box._msuf2EditorOffsetCount ~= #box.handles then
        local offsets = {}
        for _, handle in ipairs(box.handles) do
            local fields = handle._fields
            if fields and fields.x and fields.y and not fields.writeOffsets then
                local prefix = fields.global and "general." or (ui.scope .. ".")
                offsets[prefix .. fields.x], offsets[prefix .. fields.y] = handle, handle
            elseif fields and fields.barsX then -- class resource + text (View CLASS_POWER_HANDLES), resource bars (Presentation RESOURCE_HANDLES)
                offsets["bars." .. fields.barsX], offsets["bars." .. fields.barsY] = handle, handle
            end
        end
        box._msuf2EditorOffsets, box._msuf2EditorOffsetCount = offsets, #box.handles
    end
    local handle = setting.handleField and box[setting.handleField] or box._msuf2EditorOffsets[setting.savedKey]
    if handle and handle._msufPlaced ~= false and handle:IsShown() then return handle end
end
function adapter.FocusSetting(ui, part, setting)
    local handle = adapter.PreviewField(ui, part, setting)
    if setting.previewPlacement or handle and ui.scope == "all frames" then
        if not handle then return false end
        M.TimerBarPreview.FocusPlacement(handle, setting.savedKey)
        if M.Theme.PlayNeonFlash then M.Theme.PlayNeonFlash(handle, "info") end
        return true
    end
    if handle and setting.previewSize then return M.PreviewSelectionBar.InspectStatus(ui.unitBox, handle, true) end
    if handle and not M.IsConfigCombatLocked() and M.PreviewSelectionBar.SelectHandle(ui.unitBox, handle) then
        local bar = ui.unitBox._msuf2SelectionBar
        local input = setting.geometry == "x" and bar.editX or bar.editY
        if input:IsVisible() and input:IsEnabled() then input:SetFocus() end
        return true
    end
end
function adapter.OnScope(_, ui)
    if ui and ui.unitBox and ui.unitBox.ClearExample then ui.unitBox.ClearExample() end
    if M.UnitSectionsShared and M.UnitSectionsShared.StopHealthChangeDemo then M.UnitSectionsShared.StopHealthChangeDemo() end
    if ui and ui.scope ~= "all frames" then M.GlobalPage.CloseEditorCastbarPreview(ui) end
    if ui and ui.unitBox then ui.unitBox._msuf2SelectionBar.inspectedStatus = nil end
    M.AuraLists.Hide(ui)
    if ui and ui.copyPopup then ui.copyPopup.Hide() end
    if ui and ui.previewHost and M.EditorPreview.Shown(ui.previewHost) then
        ShowPreview(ui, true)
        if M.activeKey == ui.ctx.key then M.RequestBossPagePreviewForKey(M.activeKey) end
    end
end
-- A preview never built comes one frame after the page shell, inside the page's content fade. MenuTimer drops that step in combat
-- and when the menu closes, and OnHide drops it, so the next show queues it again.
function adapter.OnShow(ui)
    if M.AuraLists.Select(ui, ui.partByKey[ui.inspectedKey]) then return end
    if not ui.unitBox and ui.scope ~= "all frames" then
        ui.previewTask = M.MenuTimer.After(0, function()
            if M.activeKey ~= ui.ctx.key or not ui.ctx.wrapper:IsVisible() then return end
            BuildQueuedPreview(ui)
            ui:Paint()
        end)
    end
    -- MenuTimer schedules nothing in combat lock: there the preview is built at once, as before.
    if not ui.previewTask then ShowPreview(ui) end
end
function adapter.OnHide(ui)
    if M.UnitSectionsShared and M.UnitSectionsShared.StopHealthChangeDemo then M.UnitSectionsShared.StopHealthChangeDemo() end
    if ui.previewTask then DropQueuedPreview(ui) end
    M.GlobalPage.CloseEditorCastbarPreview(ui)
    M.AuraLists.Hide(ui)
    if ui.copyPopup then ui.copyPopup.Hide() end
    if M.UnitEditorAuraRows then M.UnitEditorAuraRows.Release() end
    if ui.sharedSample then ui.sharedSample:Hide() end
    if ui.unitBox then
        M.EditorPreview.Detach(ui.unitBox)
        ui.unitBox:Hide()
    end
end
local function PickPart(ui, part)
    M.EditorPilot.PartOpened(part)
    if M.AuraLists.Select(ui, part) then return end
    if ui.scope == "all frames" and ui.previewHost and M.EditorPreview.Shown(ui.previewHost) then
        ShowPreview(ui)
        return
    end
    if ui.scope ~= "all frames" and ui.unitBox and M.EditorPreview.Shown(ui.unitBox) then
        local box, setting = ui.unitBox, ui.inspectedSetting
        SyncAuraSamples(ui, part)
        M.EditorPreview.SyncSampleLayers(box, part.key)
        local bar = box._msuf2SelectionBar
        local onFrame = not bar.inspectedStatus and not box._selectedHandle
        bar.inspectedStatus = nil
        local status = part.status or setting and setting.status
        local handle = status and box.statusHandles[MSUF.UFPreview.Model.NormalizeStatusPreviewId(status)]
        if handle and M.PreviewSelectionBar.InspectStatus(box, handle) then
            M.EditorPreview.Focus(box, handle)
            return
        end
        -- The renders the pick asks for are queued before the zoom, so the zoom runs them first (EditorPreview.Focus).
        M.ResourceExtrasPreview.PartChanged(ui, part)
        -- SelectPart answers nil in combat as well, so a part without a route clears the selection only out of combat.
        local selected = M.EditorPreview.SelectPart(ui.scope, part.key, setting, ui.homes ~= nil)
        -- Opacity and Visibility have no place on the picture: they keep the view.
        if not selected and not M.EditorPreview.FocusBar(box, part.key) and part.key ~= "Opacity" and part.key ~= "Visibility" then
            M.EditorPreview.Fit(box)
        end
        -- A home whose part has no mark on the preview names the home, never an empty selection.
        if not selected and ui.homes then M.PreviewSelectionBar.NamePart(box, ui.homeKey) end
        local cleared = not selected and box._selectedHandle
            and not M.IsConfigCombatLocked() and M.PreviewSelectionBar.SelectHandle(box, nil)
        -- Clearing the selection already refreshed the bar.
        if not cleared then
            if onFrame and not selected and not box._selectedHandle and bar.lastPick == ui.controlRevision
                and bar.lastScope == ui.scope and not M.IsConfigCombatLocked() then
                -- Only the name and region changed. The frame dimensions still belong to the same selection.
                M.EditorPreview.RefreshMark(box)
            else
                M.PreviewSelectionBar.Refresh(box)
            end
        end
        bar.lastPick, bar.lastScope = ui.controlRevision, ui.scope
    end
end
function adapter.Select(ui, part)
    if ui.previewTask then BuildQueuedPreview(ui) end
    PickPart(ui, part)
    -- The select that came with a new scope ends here, whichever way PickPart left (an aura list, All frames, a status icon).
    if ui.unitBox then ui.unitBox._msuf2NoZoom = nil end
end
function adapter.Hover(ui, part, entering)
    if part.key then M.EditorPreview.HoverPart(ui.scope, part.key, entering) end
end
local inspectorTools = {
    Opacity = { "health", "resource" },
    Castbar = { "general", "surface" }, ["Castbar icon"] = { "icon" }, ["Castbar text"] = { "spell" },
    ["Cast target text"] = { "target" }, ["Castbar time"] = { "time" },
}
local function WholeFramePalette(ui, scope, part)
    return { label = "Colors", palette = true, header = true, click = function(button)
        if M.activeKey ~= ui.ctx.key or ui.scope ~= scope or ui.inspectedKey ~= "Whole frame" or M.BlockCombatAction() then return end
        local sources = { { getTargets = function() return M.Widgets.UnitFrameTextColorTargets(scope) end } }
        local options = M.EditorSpecs.Palette(part)({ unit = scope, ui = ui })
        sources[2], sources[3] = options.frame, options.resource
        return M.Widgets.OpenEditorPalette(button, "Colors", sources, M.Tr(labels[scope]), "menu:unit-frame-colors")
    end }
end
-- The shared colors of All frames' former Whole frame palette, by the Bar color step's part they join (Health's Color section, Power's
-- Power bar section): the class color and bar background tint, the power color.
local SHARED_BAR_COLORS = { Health = { "health.current", "health.background.current" }, Power = { "power.current" } }
local SHARED_CONTEXT = { healthMode = "GLOBAL", scope = "shared" }
local function SharedBarColors(ui, part, refs)
    local function Targets() return M.ResolveContextColorReferences(refs, SHARED_CONTEXT) end
    return { label = "Colors", palette = true, header = true, targets = Targets, click = function(button)
        if M.activeKey ~= ui.ctx.key or ui.scope ~= "all frames" or M.BlockCombatAction() then return end
        local targets = Targets()
        if targets[1] then
            return M.Widgets.OpenContextColors(button, { title = "Bar color", historySource = "editor:colors:all frames:" .. part.key }, targets)
        end
    end }
end
local function ScopedActions(ui, part, scope, home)
    if part.key == "Health" and scope ~= "all frames" then
        return { { label = "Shared health colors", palette = true, header = true, click = function()
            if M.activeKey ~= ui.ctx.key or ui.scope ~= scope or ui.inspectedKey ~= part.key or M.BlockCombatAction() then return end
            local opts = M.EditorSpecs.Palette(part)({ unit = scope, ui = ui, shared = true }).frame
            local targets = opts.getTargets()
            local dark = opts.context().healthMode == "dark"
            local owner
            if dark then
                M.UnitEditorOverrides.RevealShared(ui, "menu2.opt.colors.advanced.appearance.dark.mode.tone")
                owner = M.cache.frame_defaults and M.cache.frame_defaults.editorUI
            else
                owner = M.EditorPilot.Open("all frames", "Health")
            end
            if owner and owner.scope == "all frames" and #targets > 0 then M.Widgets.OpenContextColors(owner.inspectorPanel, opts, targets) end
        -- The shared colors write All frames (general.*): a frame's dots never open them, its home links to them (route).
        end, route = function() return true end, routeLabel = function()
            local dark = M.EditorSpecs.Palette(part)({ unit = scope, ui = ui, shared = true }).frame.context().healthMode == "dark"
            return dark and "Dark tone in All frames" or "Shared health colors in All frames"
        end } }
    end
    -- Opacity has a palette for each bar, neither belongs in a different home that borrows a fade setting.
    if part.key == "Opacity" and home and home ~= "Health bar" and home ~= "Power bar" then return end
    local tools = inspectorTools[part.key]
    if not tools or scope == "all frames" then return end
    -- The part's palette spec names its color options (a unit without a castbar has none).
    local options, actions = M.EditorSpecs.Palette(part)({ unit = scope, ui = ui }), {}
    if not options then return end
    if part.key == "Castbar" then
        -- An override color is in this palette once its switch is on; its row then leaves the list (EditorRows.InPalette).
        local own = {}
        for _, row in ipairs(part.settings) do
            if row.color and row.control:find(".override.custom.color", 1, true) and adapter.IsAvailable(row, scope) then own[#own + 1] = row end
        end
        actions[1] = { label = "Castbar colors", palette = true, header = true, colors = own, click = function(button)
            if M.activeKey ~= ui.ctx.key or ui.scope ~= scope or ui.inspectedKey ~= part.key or M.BlockCombatAction() then return end
            local sources = {}
            for _, key in ipairs(tools) do
                if options[key] then sources[#sources + 1] = options[key] end
            end
            return M.Widgets.OpenEditorPalette(button, "Castbar colors", sources, M.Tr(labels[scope]), "menu:unit-castbar-colors")
        end }
        actions.note = M.UnitPage.EditorCastbarNotice(scope)
        actions[2] = { label = M.Tr("Castbar texture") .. " ›", localizedLabel = true, click = M.EditorPreview.OpenCastbarTexture }
        return actions
    end
    for _, key in ipairs(tools) do
        local opts = options[key]
        if opts and (not opts.isRelevant or opts.isRelevant()) then
            local heading = part.key == "Opacity" and (key == "health" and "Health bar" or "Power bar") or nil
            local control = heading and ("menu2.uf_" .. scope .. ".section.transparency.colors." .. key)
            actions[#actions + 1] = { label = opts.title, control = control, palette = true, header = not heading, heading = heading, click = function(button)
                if M.activeKey ~= ui.ctx.key or ui.scope ~= scope or ui.inspectedKey ~= part.key
                    or M.BlockCombatAction() or opts.isRelevant and not opts.isRelevant() then return end
                if opts.textSettings then return M.Widgets.OpenTextQuickSettings(button, opts) end
                return M.Widgets.OpenContextColors(button, opts)
            end }
            -- A home's dots can open these colors in one picker with the colors of the section they sit on.
            if not opts.textSettings and opts.getTargets then actions[#actions].targets = opts.getTargets end
            if opts.textSettings then
                actions[#actions + 1] = { label = "Set in All frames ›", click = function()
                    return M.EditorPilot.RevealResult("opt_fonts", { controlId = "menu2.opt.fonts.global.font.family",
                        settingKey = "general.fontKey", prepareKind = "fontScope", prepareValue = "shared" })
                end }
            end
        end
    end
    return actions
end

function adapter.Actions(part, scope, ui, home)
    if ui.screenPreviewPart and ui.screenPreviewPart ~= ui.inspectedKey then M.GlobalPage.CloseEditorCastbarPreview(ui) end
    local actions = ScopedActions(ui, part, scope, home)
    local indicator = part.status and M.UnitPage.FindStatusSpec(scope, part.status)
    if indicator and (indicator.textIndicator or indicator.inlineName or indicator.statusTextState) then
        local control = "menu2.uf_" .. scope .. ".unit.status.selected.text_settings"
        actions = { { label = "Status text color", palette = true, header = true, control = control, click = function(button)
            if M.activeKey ~= ui.ctx.key or ui.scope ~= scope or ui.inspectedKey ~= part.key or M.BlockCombatAction() then return end
            return M.Widgets.OpenTextQuickSettings(button, M.UnitPage.EditorStatusTextOptions(scope, indicator))
        end } }
    end
    if scope == "all frames" and (part.key == "Castbar" or part.key == "Interrupt and latency") or part.timer
        or scope == "focus" and part.key == "Focus kick" then
        actions = M.GlobalPage.EditorCastbarActions(ui, part.key, part.timer)
    end
    -- All frames' Whole frame lists no row (its anchor is on the frames): the shared colors its palette offered sit on the Bar color
    -- step's dots, next to the rows of their bar. Its power background and default font color are rows there and in Font.
    local shared = scope == "all frames" and home == "Bar color" and SHARED_BAR_COLORS[part.key]
    if shared then actions = { SharedBarColors(ui, part, shared) } end
    if scope ~= "all frames" and part.key == "Whole frame" then
        actions = { WholeFramePalette(ui, scope, part) }
        for _, key in ipairs({ "Health", "Text settings", "Visibility" }) do
            actions[#actions+1] = M.EditorShellPanels.RelatedAction(ui, key)
        end
    end
    if part.appearanceKind then actions = M.UnitEditorAuraRows.AppearanceActions(ui, part) end
    if MSUF.Client.IsRetail and (scope == "all frames" or not ui.homes) and (part.key == "Buffs" or part.key == "Debuffs" or part.key == "Bar animation") then
        local replay = scope == "all frames"
        actions = actions or {}
        actions[#actions + 1] = {
            label = replay and "Preview new icons" or "Animate new icons ›",
            tip = { "Animate new icons", "New icons fade in. This setting applies to Unit Frames and Group Frames." },
            click = function()
                if M.BlockCombatAction() or ui.scope ~= scope or ui.inspectedKey ~= part.key then return end
                if replay then return ui.sharedSample:PreviewNewIcons() end
                return M.EditorPilot.RevealResult("auras3_styling", {
                    controlId = "menu2.auras3_styling.auras.style.appearance.buff.animate-new-icons",
                    settingKey = "auras3.shared.animateNewIcons", prepareKind = "auraStyleContainer", prepareValue = "buff" })
            end,
        }
    end
    if part.textureSlot then actions = M.UnitPage.EditorTextureActions(ui, scope, part.textureSlot) end
    actions = M.ClassPowerWorkspace.EditorActions(ui, part, actions)
    if M.UnitEditorOverrides then return M.UnitEditorOverrides.Actions(part, scope, ui, actions) end
    return actions
end

local function HasAnyFrameOverrides()
    local db = M.EnsureDB()
    if type(db) ~= "table" then return false end
    local function CheckEntry(entry, isUnit)
        if type(entry) ~= "table" then return false end
        if entry.hlOverride == true or entry.fontOverride == true
            or entry.barTextureOverride == true or entry.barBgTextureOverride == true
            or entry.slantedBarDirection ~= nil or M.GlobalBarsParts.OwnsBarColors(entry, isUnit)
            or M.GlobalBarsParts.OwnsPowerTextures(entry, isUnit) then
            return true
        end
        if isUnit and type(entry.healthBarTexture) == "string" and entry.healthBarTexture ~= "" then return true end
        if isUnit and entry.healthBarBackgroundTexture then return true end
        if isUnit and type(entry.healthBarColorR) == "number" then return true end
        if type(entry.barStyle) == "table" and next(entry.barStyle) ~= nil then return true end
        if type(entry.fontStyle) == "table" and next(entry.fontStyle) ~= nil then return true end
        return false
    end
    for _, unit in ipairs(UNIT_SCOPES) do
        if CheckEntry(db[unit], true) then return true end
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        if CheckEntry(db[key], false) then return true end
    end
    return false
end

local function ResetAllFrameOverrides(ui)
    if M.BlockCombatAction() or not HasAnyFrameOverrides() then return end
    M.ConfirmEditorReset("MSUF2_RESET_ALL_FRAME_OVERRIDES", {
        text = M.Tr("Reset the own bar and text values of all unit frames and group frames to All frames?"),
        onAccept = function()
            M.RunWithHistory(M.Tr("Reset bars and fonts"), "framedefaults:reset-all-overrides", function()
                M.GlobalBarsParts.ResetScopeOverrides(ui.ctx)
                M.GlobalFontsParts.ResetFontOverrides(ui.ctx, M.GlobalPage.SCOPE_VALUES)
                M.GroupPage.QueueGF(nil, "visual")
                M.GroupPage.QueueGF(nil, "font")
                M.GroupPage.RefreshGFPreview()
            end)
            ui:RefreshSelection()
            if ui.sharedSample then ui.sharedSample:RequestRefresh() end
            if M.ShowStatusFeedback then M.ShowStatusFeedback(M.Tr("Reset bars and fonts"), "ok", 1.5, true) end
            return true
        end,
    })
end

function adapter.HeaderSecondaryAction(scope)
    if scope == "all frames" then return nil end
    return {
        label = "Reset this frame",
        role = "reset",
        minWidth = 100,
        click = function() M.ShowPageResetConfirm("uf_" .. scope) end,
    }
end

local defaultsTabs = { { value = "all frames", text = labels["all frames"] } }
local defaultsAdapter = {}
for key, value in pairs(adapter) do defaultsAdapter[key] = value end
-- Frames keep their own values through All frames edits; a section's chips bring them back (FrameDefaultsSteps).
defaultsAdapter.HeaderSecondaryAction = nil
-- All frames lists its ten steps (FrameDefaultsStepsData) as homes.
function defaultsAdapter.Homes(scope) return M.UnitEditorHomes.For(scope, defaultsAdapter, M.FrameDefaultsStepsData) end
defaultsAdapter.NoPinGlobal = true
-- Leaving the page with a step open (another page, the menu closed) checks that step too; a resize or a minimized window does
-- not leave it (EditorShellHost sets mod.left before this runs).
function defaultsAdapter.OnHide(ui)
    local home = ui.mod.left and ui.homes and ui.homes.byKey[ui.homeKey or ""]
    if home and home.step then M.FrameDefaultsSteps.Leave(ui, home) end
    M.FrameDefaultsSteps.Stop(ui)
    adapter.OnHide(ui)
end
function defaultsAdapter.ScopeTabs() return defaultsTabs end
function defaultsAdapter.HeaderSubtitle()
    return M.Tr("All supported frames")
end
function defaultsAdapter.HeaderAction(_, ui)
    return {
        label = "Reset bars and fonts",
        role = "reset",
        enabled = HasAnyFrameOverrides,
        tip = { "Reset bars and fonts", "Resets the own bar and text values of all unit frames and group frames to All frames." },
        click = function() ResetAllFrameOverrides(ui) end,
    }
end

-- The head shows the looks tab first (LooksPage); ScopeTabs stays the frame list, and Frame Defaults keeps its own head.
function adapter.HeaderTabs() return M.LooksPage.Tabs("units", adapter.ScopeTabs()) end
M.EditorShell.Register("unitframes", SPEC, adapter)
M.EditorShell.Register("framedefaults", DEFAULTS_SPEC, defaultsAdapter)

local function BindRefresh(ctx, ui)
    -- A preview the show queued is left to its own frame, which renders the saved state then. A task MenuTimer dropped is no
    -- longer live: it never holds the build back.
    M.TrackRefresh(ctx, function()
        if M.activeKey ~= ctx.key or not ctx.wrapper:IsVisible() then return end
        if ui.scope == "all frames" then
            if ui.sharedSample then ui.sharedSample:Refresh(true) else ShowPreview(ui) end
        elseif not (ui.previewTask and ui.previewTask.active) and (not ui.unitBox or MSUF.UFPreview.active ~= ui.unitBox
            or not M.EditorPreview.Attached(ui.unitBox, ui.scope)) then
            ShowPreview(ui)
        end
    end)
end

function Editor.Attach(ctx, scope, part)
    local ui = M.EditorShell.Attach(ctx, { module = "unitframes", scope = scope or UNIT_SCOPES[1], part = part, preview = Preview, title = "Unit Frames" })
    BindRefresh(ctx, ui)
    return ui
end

function Editor.AttachDefaults(ctx, part)
    local ui = M.EditorShell.Attach(ctx, { module = "framedefaults", scope = "all frames", part = part, preview = Preview, title = "All frames" })
    BindRefresh(ctx, ui)
    return ui
end
