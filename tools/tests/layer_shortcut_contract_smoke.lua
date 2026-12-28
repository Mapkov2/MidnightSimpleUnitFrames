-- MSUF's one layer shortcut (W.LayerShortcut / M.CreateLayerShortcut):
--   * every 0-30 layer slider of every public page and of every unit and group
--     editor scope carries it: the two-squares layer symbol (textures), never
--     the dot symbol;
--   * a click opens the addon-wide layer overview at the shortcut with the
--     slider's own element selected and listed first; the same click again
--     closes it;
--   * the host API takes a row descriptor (a Suite preview part): the row and
--     its related rows join the overview, the descriptor's row is selected, and
--     an edit reaches the descriptor's setter; a provider's row id selects that
--     row without a second copy of it.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeCore = MenuWorld.InstallNativeUnitInputs, clientScriptBindings = true,
    nativeButtonLifecycle = true, tocMetadata = true })
local M, env = mw.M, mw.env
M.EagerSections = true
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
local function Click(widget)
    assert(widget and widget:GetScript("OnClick"), "clickable control missing")(widget, "LeftButton")
    Settle()
end
local function Visible(popup)
    local ids = {}
    for _, row in ipairs(popup._rows or {}) do
        if row:IsShown() and row._rowType == "data" then ids[#ids + 1] = row._data.id end
    end
    return table.concat(ids, ",")
end
local function Symbol(button)
    local squares = button._msuf2LayerSquares
    return squares and #squares == 2 and button._msuf2ThreeDotTextures == nil
        and button._msuf2Label._msuf2AlwaysHidden == true and not button._msuf2Label:IsShown()
end
local function Popup() return M.LayerOverview.popup end
local function FirstDataRow(popup)
    for _, row in ipairs(popup._rows or {}) do
        if row:IsShown() and row._rowType == "data" then return row end
    end
end
-- The spell sliders edit the current spell's record. Their declared paths also
-- contain placeholders and the section fallback, which apply to different records.
local function ExpectedRow(slider)
    local schema = slider._msuf2ControlSchema
    local id = schema and schema.id
    if id == "menu2.gf_auras.group.spell.frame.layer" or id == "menu2.gf_auras.group.spell.selected.layer" then
        local scope = M.GroupPage.CurrentScope()
        local _, spec, spell = M.GroupPage.CurrentSpellConfig(scope, false)
        local field = id:find(".frame.", 1, true) and "frame.layer" or "layer"
        if spec and spell then
            return ("group.%s.spellIndicators.%s.%s.%s"):format(scope, spec, spell, field)
        end
        if field == "layer" then return ("group.%s.spellIndicators.layer"):format(scope) end
    end
    local ok, path = pcall(M.ControlSchema.ResolvePath, slider._msuf2ControlSchema)
    if not ok then return nil end
    for _, row in ipairs(M.CollectLayerOverviewRows()) do
        if row.settingKey == path then return row.id end
        for _, alias in ipairs(row.paths or {}) do if alias == path then return row.id end end
    end
end

------------------------------------------------------------------ every slider
local pages = {}
for key in pairs(M.pages) do pages[#pages + 1] = key end
table.sort(pages)
local sliders, selectedCount = 0, 0
local groupScopes = { party = true, raid = true, mythicraid = true, priority = true }
-- The overview rows that claim a setting path of the shortcut without a dynamic record.
local function ClaimedRows(shortcut)
    local focus, claimed = shortcut._msuf2LayerFocus.resolve(), {}
    for _, row in ipairs(M.CollectLayerOverviewRows()) do
        for _, key in ipairs(focus and focus.settingKeys or {}) do
            local hit = row.settingKey == key
            for _, alias in ipairs(row.paths or {}) do hit = hit or alias == key end
            if hit then claimed[row.id] = true end
        end
    end
    return claimed
end
-- The selection findings are collected, so one run names every slider whose shortcut misses its row.
local gaps = {}
-- A click opens the overview at the slider's own row, the same click closes it. `want` names the row the editor scope
-- itself selects, for a slider whose schema resolves its path with the very resolver the shortcut uses.
local function CheckOverview(frame, shortcut, name, want)
    Click(shortcut)
    local popup = Popup()
    Check(popup and popup:IsShown() and popup._anchor == shortcut, name .. ": the overview did not open")
    local selected, expected, claimed = popup._selected, ExpectedRow(frame), ClaimedRows(shortcut)
    local id = selected and selected.id
    if want and id ~= want then
        gaps[#gaps + 1] = ("%s: selected %s instead of the scope's %s"):format(name, tostring(id), want)
    elseif expected and id ~= expected then
        gaps[#gaps + 1] = ("%s: selected %s instead of %s"):format(name, tostring(id), expected)
    elseif not expected and (id and not claimed[id] or not id and next(claimed)) then
        local ids = {}
        for claimedId in pairs(claimed) do ids[#ids + 1] = claimedId end
        table.sort(ids)
        gaps[#gaps + 1] = ("%s: selected %s, its path is claimed by %s"):format(name, tostring(id), table.concat(ids, ", "))
    end
    if not selected then
        Check(Visible(popup) == "", name .. ": unidentified layer fell through to other settings")
    end
    if name:find("Buff coverage", 1, true) then
        Check(id and id:find(".buffCoverageLayer", 1, true), name .. ": no coverage layer")
    end
    if selected then
        selectedCount = selectedCount + 1
        local first = FirstDataRow(popup)
        Check(first and first._data == selected and first._selected, name .. ": the selected row does not lead")
        Check(Visible(popup) == id, name .. ": shortcut showed unrelated layers")
    end
    Click(shortcut)
    Check(not popup:IsShown(), name .. ": a second click did not close the overview")
end
-- The layer symbol on a slider's shortcut, then the overview contract.
local function CheckSlider(frame, shortcut, name, want)
    sliders = sliders + 1
    Check(Symbol(shortcut) and shortcut._msuf2LayerOverviewButton, name .. ": the shortcut lost the layer symbol")
    CheckOverview(frame, shortcut, name, want)
end
-- The public pages still holding layer sliders.
for _, key in ipairs(pages) do
    assert(M.SelectPage(key) ~= false, "page did not open: " .. key)
    Settle()
    for _, frame in ipairs(mw.world.widgets.frames) do
        local shortcut = frame._msuf2LayerShortcutButton
        if shortcut and frame:IsVisible() then
            CheckSlider(frame, shortcut, key .. " " .. tostring(frame._msuf2Title and frame._msuf2Title:GetText()))
        end
    end
end
-- The editor holds the unit and group sliders: reveal every layer row of every part of every scope this client offers.
local db, GF = M.EnsureDB(), mw.core.GF
GF.EnsureDB()
local offered = {}
for _, editor in ipairs({ "player", "party" }) do
    for _, tab in ipairs(Rows.Open(mw, editor).selector.values) do offered[tab.value] = true end
end
local scopes = {}
for _, scope in ipairs({ "all frames", "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss",
    "arena", "party", "raid", "mythicraid", "priority" }) do
    if offered[scope] then scopes[#scopes + 1] = scope end
end
for _, scope in ipairs(scopes) do
    if groupScopes[scope] then GF.GetConf(scope).enabled = true elseif db[scope] then db[scope].enabled = true end
    local ui = Rows.Open(mw, scope)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            -- The shortcut belongs to a slider whose label names a layer; a draw-order slider is not one.
            if row.layer and tostring(row.label):lower():find("layer", 1, true) then
                local name = scope .. " " .. part.key .. " " .. tostring(row.label)
                Check(ui:Reveal(scope, part.key, row), name .. ": the row did not reveal")
                Settle()
                local widget = ui.unitEditorWidgets[row.key]
                if part.auraLane or part.lane then
                    local shortcut = ui.layerButton
                    Check(shortcut and shortcut:IsVisible() and #shortcut._msuf2LayerSquares == 2, name .. ": no header shortcut")
                    Check(not (widget and widget:IsVisible()), name .. ": duplicate layer control")
                    Click(shortcut)
                    local popup = Popup()
                    local selected = popup and popup._selected
                    local match = selected and selected.settingKey == row.savedKey
                    for _, key in ipairs(selected and selected.paths or {}) do match = match or key == row.savedKey end
                    Check(popup and popup:IsShown() and popup._anchor == shortcut and match, name .. ": missed " .. row.savedKey)
                    Check(FirstDataRow(popup)._data == selected and selected.edit, name .. ": editable layer must lead")
                    Check(Visible(popup) == selected.id, name .. ": shortcut included other lane settings")
                    Click(shortcut)
                    Check(not popup:IsShown(), name .. ": header did not close the overview")
                else
                    local shortcut = widget and widget:IsVisible() and widget._msuf2LayerShortcutButton
                    Check(shortcut, name .. ": the layer slider has no shortcut")
                    -- The frame outline layer is the editor scope's own bars row: All frames is the shared one.
                    local schema = widget._msuf2ControlSchema
                    local outline = schema and schema.id == "menu2.opt.bars.global.outline.layer"
                    local barsScope = scope == "all frames" and "shared" or groupScopes[scope] and "gf_" .. scope or scope
                    CheckSlider(widget, shortcut, name, outline and ("bars.%s.barOutlineLayer"):format(barsScope) or nil)
                end
            end
        end
    end
end
Check(sliders >= 10, ("only %d layer sliders"):format(sliders))

------------------------------------------------------------------ host API
local parent = env.CreateFrame("Frame", nil, env.UIParent)
local writes = {}
local function Part(id, label, value)
    return { id = id, area = "Suite Test", scope = "Preview", label = label, value = value, default = 0,
        settingKey = "suite.test." .. id, edit = { kind = "external", set = function(edit, layer)
            writes[#writes + 1] = { id, layer }
            return edit ~= nil
        end } }
end
local plate = Part("test.plate", "Plate", 4)
plate.related = { Part("test.text", "Text", 7), Part("test.icon", "Icon", 2) }
local button = M.CreateLayerShortcut(parent, plate)
Check(Symbol(button), "the host API shortcut lost the layer symbol")
Click(button)
local popup = Popup()
Check(popup:IsShown() and popup._selected and popup._selected.id == "test.plate" and popup._selected.layer == 4,
    "the descriptor's row is not selected")
Check(Visible(popup) == "test.plate", "a preview shortcut must open on the selected part alone")
Check(not popup._back:IsShown() and popup._more:IsShown(), "unexpected initial navigation")
Click(popup._more)
Check(Visible(popup) == "test.plate,test.text,test.icon", "the preview's related parts are not one step away")
Check(popup._more:GetText():find("All layers", 1, true), "redundant scope for an area with one group")
Check(M.LayerOverview.SetLayerValue(popup._selected, 9) and writes[1][1] == "test.plate" and writes[1][2] == 9,
    "an edit did not reach the descriptor's setter")
Click(button)
local providerRow = assert(M.CollectLayerOverviewRows()[1], "no provider rows")
local byId = M.CreateLayerShortcut(parent, providerRow.id)
Click(byId)
local copies = 0
for _, row in ipairs(popup._rows) do
    if row:IsShown() and row._rowType == "data" and row._data.id == providerRow.id then copies = copies + 1 end
end
Check(popup._selected and popup._selected.id == providerRow.id and copies == 1, "a provider row id did not select its one row")
MenuWorld.FireVisibilityScripts(byId)
byId:Hide()
Check(not popup:IsShown(), "a hidden shortcut left a stale layer editor open")

-- A detached power bar lifts its text without changing the saved rank.
do
    local party = env.MSUF_DB.gf_party
    local detached, power, level = party.powerBarDetached, party.powerTextLayer, party.detachedPowerBarFrameLevelOffset
    party.powerBarDetached, party.powerTextLayer, party.detachedPowerBarFrameLevelOffset = true, 2, 6
    local name = party.nameTextLayer
    party.nameTextLayer = 5
    local powerIndex, nameIndex
    for i, data in ipairs(M.CollectLayerOverviewRows()) do
        if data.id == "group.party.powerTextLayer" then powerIndex = i end
        if data.id == "group.party.nameTextLayer" then nameIndex = i end
    end
    party.nameTextLayer = name
    Check(powerIndex < nameIndex, "power text was sorted by its dormant rank")
    local button = M.CreateLayerShortcut(parent, "group.party.powerTextLayer")
    Click(button)
    local row = FirstDataRow(popup)
    local minimum = ">= 6  "
    Check(row._valueEdit:GetText() == "2" and row._label:GetText():find(minimum, 1, true) == 1,
        "detached power text hides the effective layer")
    local edit = row._valueEdit
    Check(edit._msuf2TTEnabled(edit) and edit._msuf2TTBody(edit) == M.Format("Bar minimum: %d", 6),
        "the minimum has no explanation on hover")
    Click(row._plus)
    Check(party.powerTextLayer == 3 and row._label:GetText():find(minimum, 1, true), "stepping lost the chosen layer")
    Click(button)
    party.powerBarDetached = false
    Click(button)
    row = FirstDataRow(popup)
    Check(row._valueEdit:GetText() == "3" and not row._label:GetText():find(minimum, 1, true),
        "reattached power bar still clamps its text")
    Check(not edit._msuf2TTEnabled(edit), "a reused row kept the minimum tooltip")
    Click(button)
    party.powerBarDetached, party.powerTextLayer, party.detachedPowerBarFrameLevelOffset = detached, power, level
end

-- Step buttons share the same write path as the keyboard. In particular a
-- repeated click must keep editing the same part after its rank changes.
do
    local health = M.CreateLayerShortcut(parent, "unit.player.hpTextLayer")
    Click(health)
    local row = FirstDataRow(popup)
    local start = popup._selected.layer
    Check(row._minus and row._plus and row._minus:IsShown() and row._plus:IsShown(), "missing layer step buttons")
    Click(row._plus)
    Check(popup._selected.layer == start + 1 and row._valueEdit:GetText() == tostring(start + 1), "health text plus")
    Click(row._minus)
    Check(popup._selected.layer == start and Visible(popup) == "unit.player.hpTextLayer", "health text minus changed scope")
    Click(health)

    local current = Part("steps.chosen", "Selected", 0)
    local other = Part("steps.second", "Second", 7)
    local neighbor = Part("steps.third", "Third", 6)
    local fixed = Part("steps.fixed", "Read only", 2)
    fixed.edit = nil
    local updates = 0
    local function Bind(part)
        part.edit.set = function(_, value)
            updates = updates + 1
            part.value, part.automatic = value, false
            return true
        end
    end
    Bind(current)
    Bind(other)
    Bind(neighbor)
    current.related = { other, neighbor, fixed }
    local icon = M.CreateLayerShortcut(parent, current)
    Click(icon)
    Check(not row._minus:IsEnabled() and row._plus:IsEnabled(), "zero did not disable minus")
    local edit = row._valueEdit
    edit:SetText("12")
    edit:GetScript("OnTextChanged")(edit, true)
    Check(row._minus:IsEnabled(), "pending input did not unlock minus")
    edit:GetScript("OnEscapePressed")(edit)
    Check(not row._minus:IsEnabled() and edit:GetText() == "0" and updates == 0, "escape left pending step limits")
    Click(row._plus)
    Check(updates == 1 and current.value == 1 and row._minus:IsEnabled(), "plus at zero")
    row._valueEdit:SetText("29")
    Click(row._plus)
    Check(current.value == 30 and updates == 2 and not row._plus:IsEnabled(), "pending input failed or committed twice")
    Click(row._minus)
    Check(current.value == 29 and updates == 3 and row._plus:IsEnabled(), "minus at thirty")
    current.value, current.automatic = 5, true
    M.RefreshLayerOverviewContext()
    Check(row._valueEdit:GetText() == "Auto", "automatic rank was lost")
    Click(row._minus)
    Check(not current.automatic and current.value == 4 and updates == 4, "step did not use the effective Auto rank")
    Click(popup._more)
    local third = popup._rows[3]
    Check(not popup._rows[4]._plus:IsShown() and not popup._rows[4]._minus:IsShown(), "read-only entry offers steps")
    Click(third._plus)
    Click(third._plus)
    Click(third._plus)
    Check(neighbor.value == 9 and other.value == 7 and updates == 7 and third._data.id == neighbor.id,
        "moving across another rank changed the step target")
    -- The client ends the edit on mouse down and clicks on mouse up: a typed number, then a step button.
    local function TypeAndClick(target, text, button)
        local field, id = target._valueEdit, target._data.id
        field:GetScript("OnEditFocusGained")(field)
        field:SetText(text)
        field:GetScript("OnTextChanged")(field, true)
        field:GetScript("OnEditFocusLost")(field)
        Check(target._data.id == id and target:IsShown(), "the typed number moved another row under the mouse")
        Click(button)
    end
    TypeAndClick(third, "1", third._plus)
    Check(neighbor.value == 2 and other.value == 7 and third._data.id == neighbor.id, "a typed number and plus of its row")
    TypeAndClick(third, "9", popup._rows[2]._minus)
    Check(neighbor.value == 9 and other.value == 6 and current.value == 4, "a typed number and minus of the next row")
    other.value = 7
    popup._search:SetText("steps. 9")
    popup._search:GetScript("OnTextChanged")(popup._search)
    Check(Visible(popup) == neighbor.id, "numeric layer search")
    TypeAndClick(row, "4", row._plus)
    Check(neighbor.value == 5 and Visible(popup) == "", "a typed number that leaves the search")
    neighbor.value = 9
    popup._search:SetText("steps.third 9")
    popup._search:GetScript("OnTextChanged")(popup._search)
    Check(Visible(popup) == neighbor.id, "numeric layer search")
    Click(row._plus)
    Check(neighbor.value == 10 and Visible(popup) == "" and popup._visibleCount == 0, "step left stale numeric search hits")
    Click(popup._back)
    popup._search:GetScript("OnTextChanged")(popup._search)
    Click(popup._back)
    Check(Visible(popup) == current.id and row._valueEdit:GetText() == "4", "back lost the edited number")
    current.edit.module, current.edit.key, current.default, current.value = "nameplates", "auraEnemyDebuffLayer", 1, 1
    M.RefreshLayerOverviewContext()
    Check(not row._minus:IsEnabled() and row._plus:IsEnabled(), "native nameplate aura cannot go below its base")
    current.edit.key, current.default, current.value = "enemyCastForeground", 0, 10
    M.RefreshLayerOverviewContext()
    Check(not row._plus:IsEnabled(), "castbar is already in front")
    Click(row._minus)
    Check(current.value == 0 and not row._minus:IsEnabled(), "send castbar back")
    Click(row._plus)
    Check(current.value == 10, "bring castbar forward")
    current.edit.module, current.edit.key, current.value = "minimap", "stylePlacement", 1
    M.RefreshLayerOverviewContext()
    Check(not row._plus:IsEnabled() and row._minus:IsEnabled(), "artwork has only two states")
    Click(icon)
end

-- The spell slider also declares its fallback path. A selected record takes precedence.
do
    local config, old = M.GroupPage.CurrentSpellConfig, db.gf_party.spellIndicators
    local entry = { layer = 4, frame = { type = "glow", layer = 3 } }
    local settings = { enabled = true, layer = 9, specs = { test = { aura = entry } } }
    db.gf_party.spellIndicators = settings
    M.GroupPage.CurrentSpellConfig = function(scope, create)
        if scope ~= "party" then return config(scope, create) end
        Check(not create, "opening a layer should not create a spell record")
        return entry, "test", "aura"
    end
    local prefix = "gf_party.spellIndicators.specs.{spec}.{spell}."
    local icon = M.CreateLayerShortcut(parent, { settingKeys = { prefix .. "layer", "gf_party.spellIndicators.layer" } })
    Click(icon)
    Check(Visible(popup) == "group.party.spellIndicators.test.aura.layer", "spell icon edited the group default")
    Check(M.LayerOverview.SetLayerValue(popup._selected, 11) and entry.layer == 11 and entry.frame.layer == 3 and settings.layer == 9,
        "spell icon wrote to the wrong field")
    Click(icon)
    local effect = M.CreateLayerShortcut(parent, { settingKeys = { prefix .. "frame.layer" } })
    Click(effect)
    Check(Visible(popup) == "group.party.spellIndicators.test.aura.frame.layer", "missing selected spell effect")
    Check(M.LayerOverview.SetLayerValue(popup._selected, 5) and entry.layer == 11 and entry.frame.layer == 5 and settings.layer == 9,
        "spell effect wrote to the wrong field")
    Click(effect)
    M.GroupPage.CurrentSpellConfig = function() return nil, "test", "unconfigured" end
    Click(icon)
    Check(Visible(popup) == "" and not popup._selected and settings.layer == 9 and not settings.specs.test.unconfigured,
        "an unconfigured spell opened the default layer or created a record")
    Click(icon)
    M.GroupPage.CurrentSpellConfig = function() end
    Click(effect)
    Check(Visible(popup) == "" and popup._count:GetText() == "Choose spell", "empty spell exposed other settings")
    Click(effect)
    Click(icon)
    Check(Visible(popup) == "group.party.spellIndicators.layer", "no spell selected should use the default icon layer")
    Click(icon)
    M.GroupPage.CurrentSpellConfig, db.gf_party.spellIndicators = config, old
end

-- A built-in spell can be visible without a saved record. Opening either
-- shortcut must stay read-only and the first edit must retain all defaults.
do
    local page, current, old = M.GroupPage, M.GroupPage.CurrentSpellConfig, db.gf_party.spellIndicators
    local settings = { enabled = true, layer = 9, specs = {} }
    db.gf_party.spellIndicators = settings
    local spec, aura, base
    for key, entries in pairs(GF.SpellIndicators.SpecDefaults) do
        for name, item in pairs(entries) do
            if item.enabled ~= false and item.frame and item.frame.type and item.frame.type ~= "none" then
                spec, aura, base = key, name, item
                break
            end
        end
        if base then break end
    end
    Check(base ~= nil, "missing a built-in frame effect fixture")
    local originalLayer = base.frame.layer
    page.CurrentSpellConfig = function(scope, create)
        if scope ~= "party" then return current(scope, create) end
        return page.SpellConfigFor(scope, spec, aura, create), spec, aura
    end
    for _, field in ipairs({ "layer", "frame.layer" }) do
        local key = "gf_party.spellIndicators.specs.{spec}.{spell}." .. field
        local shortcut = M.CreateLayerShortcut(parent, { settingKeys = { key } })
        Click(shortcut)
        local id = "group.party.spellIndicators." .. spec .. "." .. aura .. "." .. field
        Check(Visible(popup) == id and popup._selected.id == id, "missing inherited spell row " .. id)
        Check(not next(settings.specs), "looking up a layer created the spell")
        if field == "frame.layer" then
            local nextLayer = originalLayer == 6 and 7 or 6
            M.ClearHistory()
            Check(M.LayerOverview.SetLayerValue(popup._selected, nextLayer), "edit inherited effect")
            local saved = settings.specs[spec][aura]
            Check(saved.frame.layer == nextLayer and saved.frame.type == base.frame.type and saved.frame ~= base.frame,
                "first layer edit discarded the inherited frame effect")
            Check(base.frame.layer == originalLayer and settings.layer == 9, "first edit changed the registry or shared layer")
        end
        Click(shortcut)
    end
    page.CurrentSpellConfig, db.gf_party.spellIndicators = current, old
end

local areaPages = { suite_minimap = "Suite Minimap", suite_nameplates = "Suite Nameplates", suite_hud = "Suite HUD" }
M.RegisterLayerOverviewProvider("suite-page-contract", function(sink)
    for page, area in pairs(areaPages) do
        local row = Part(page, area, 2)
        row.area = area
        sink:Layer(row)
    end
end)
local oldPage = M.activeKey
for page, area in pairs(areaPages) do
    popup:Hide()
    M.activeKey = page
    M.ShowLayerOverview(parent)
    local first = FirstDataRow(popup)
    Check(popup._context.label == area and first and first._data.id == page,
        page .. ": overview opened outside its provider area")
end
popup:Hide()
-- The Suite supplies a translated scope and one provider id per part. Other areas can share the same scope.
do
    local function PlatePart(id, scope, label, value, area)
        local entry = Part(id, label, value)
        entry.area, entry.scope = area or "Suite Nameplates", scope
        return entry
    end
    local selected = PlatePart("plate.debuff", "Enemy", "Debuffs", 1)
    local extra = PlatePart("plate.other", "Enemy", "Custom", 10)
    local friend = PlatePart("plate.friend", "Friendly", "Friendly text", 20)
    local unrelated = PlatePart("test.enemy", "Enemy", "Unrelated", 25, "Suite HUD")
    extra.enabled = false
    M.RegisterLayerOverviewProvider("plates-contract", function(sink)
        sink:Layer(selected)
        sink:Layer(extra)
        sink:Layer(friend)
        sink:Layer(unrelated)
    end)
    M.activeKey = "suite_nameplates"
    local icon = M.CreateLayerShortcut(parent, { resolve = function()
        local preview = PlatePart(selected.id, "Enemy", "Duplicate", 17)
        preview.related = { extra, friend }
        return preview
    end })
    Click(icon)
    local compact = popup:GetHeight()
    popup.StartSizing = popup.StartSizing or function() end
    popup._resizeGrip:GetScript("OnMouseDown")(popup._resizeGrip, "LeftButton")
    popup:SetWidth(500)
    popup._resizeGrip:GetScript("OnMouseUp")(popup._resizeGrip, "LeftButton")
    Check(Visible(popup) == selected.id and popup._selected.layer == 1, "preview overrode the provider or leaked neighbours")
    Check(popup._more:GetText() == "More Enemy Nameplates (+1)", "wrong first expansion: " .. popup._more:GetText())
    Click(popup._more)
    local enemy = "plate.debuff,plate.other"
    Check(Visible(popup) == enemy and popup._back:IsShown(), "scope leaked or the off row disappeared")
    Check(popup._more:GetText() == "More Nameplates (+2)", "wrong second expansion")
    M.RefreshLayerOverviewContext()
    Check(Visible(popup) == enemy, "same selection collapsed on refresh")
    local edit = FirstDataRow(popup)._valueEdit
    edit:SetText("8")
    edit:GetScript("OnEnterPressed")(edit)
    Check(writes[#writes][1] == selected.id and writes[#writes][2] == 8 and Visible(popup) == enemy, "edit reset scope")
    local function Search(query)
        popup._search:SetText(query)
        popup._search:GetScript("OnTextChanged")(popup._search)
    end
    Search("test.enemy")
    Check(Visible(popup) == unrelated.id and not popup._more:IsShown() and popup._back:IsShown(), "search was scoped")
    Click(FirstDataRow(popup)._plus)
    Check(writes[#writes][1] == unrelated.id and writes[#writes][2] == 26 and popup._searching, "search step used a stale target")
    -- Russian: small letters find a name with a capital, here and in the spell lists.
    local capital, small = "\208\166\208\181\208\187\209\140", "\209\134\208\181\208\187\209\140"
    local label = unrelated.label
    unrelated.label = capital
    M.RefreshLayerOverviewContext()
    for _, query in ipairs({ small, capital }) do
        Search(query)
        Check(Visible(popup) == unrelated.id, "a Cyrillic capital hid the layer from " .. query)
    end
    unrelated.label = label
    M.RefreshLayerOverviewContext()
    local query, spells = M.AuraControls.FilterSpellEntries({ { text = capital, spellID = 17 }, { text = "Shield", spellID = 18 } }, small)
    Check(query == small and #spells == 1 and spells[1].spellID == 17, "a Cyrillic capital hid the spell from its list")
    Search("test-enemy")
    Check(Visible(popup) == "", "a hyphen matched a dot in a layer ID")
    local _, matches = M.AuraControls.FilterSpellEntries({ { text = "A+B" }, { text = "A B" } }, "+")
    Check(#matches == 1 and matches[1].text == "A+B", "a literal plus matched every spell")
    Search("not-a-real-layer")
    Check(Visible(popup) == "", "empty search leaked old rows")
    Click(popup._back)
    Check(popup._search:GetText() == "", "Back did not clear the search")
    -- The widget stub does not fire OnTextChanged when SetText changes the buffer.
    popup._search:GetScript("OnTextChanged")(popup._search)
    Check(Visible(popup) == enemy and popup._more:IsShown(), "clearing search lost expansion")
    Click(popup._more)
    local area = enemy .. ",plate.friend,suite_nameplates"
    Check(Visible(popup) == area and popup._more:GetText():find("All layers", 1, true), "area lost order or skipped to all")
    Click(popup._more)
    local everything = Visible(popup)
    local _, separators = everything:gsub(",", "")
    Check(separators + 1 == #M.CollectLayerOverviewRows() and everything:sub(1, #area) == area, "incomplete overview")
    Check(not popup._more:IsShown() and popup._back:IsShown() and popup:GetHeight() >= 250, "bad final navigation or height")
    Click(popup._back)
    Check(Visible(popup) == area, "back skipped area")
    Click(popup._back)
    Check(Visible(popup) == enemy, "back skipped enemy")
    Click(popup._back)
    Check(Visible(popup) == selected.id and popup:GetHeight() == compact and not popup._back:IsShown(), "back lost focus")
    Click(popup._more)
    Click(M.CreateLayerShortcut(parent, friend.id))
    Check(Visible(popup) == friend.id and popup._more:GetText() == "More Nameplates (+3)", "new shortcut inherited scope")
    popup:Hide()
end
-- An external name can spell a locale key exactly. Only the provider knows its origin.
do
    local entry = Part("suite.nameplates.auraEnemyCustom1Layer", "Custom 1", 7)
    entry.area, entry.scope, entry.edit.module, entry.default = "Suite Nameplates", "Enemy", "nameplates", 5
    local L = mw.core.L
    local oldCustom, oldTarget, oldOff = rawget(L, "Custom 1"), rawget(L, "Target"), rawget(L, "%s (off)")
    L["Custom 1"], L["Target"], L["%s (off)"] = "Benutzerdefiniert 1", "Ziel", "%s (aus)"
    M.RegisterLayerOverviewProvider("literal-name", function(sink) sink:Layer(entry) end)
    Click(M.CreateLayerShortcut(parent, entry.id))
    local overview = Popup()
    local function ExpectLabel(expected)
        local row = FirstDataRow(overview)
        Check(Visible(overview) == entry.id, "external layer selection changed")
        Check(row._label:GetText() == expected, "expected " .. expected .. ", got " .. tostring(row._label:GetText()))
    end
    local function SearchName(token, expected)
        overview._search:SetText(token and entry.id .. " " .. token or "")
        overview._search:GetScript("OnTextChanged")(overview._search)
        Check(Visible(overview) == expected, "unexpected external name search for " .. tostring(token))
    end
    ExpectLabel("Benutzerdefiniert 1")
    entry.rawLabel = true
    M.RefreshLayerOverviewContext()
    ExpectLabel("Custom 1")
    entry.label = "Target"
    M.RefreshLayerOverviewContext()
    ExpectLabel("Target")
    SearchName("Target", entry.id)
    SearchName("Ziel", "")
    SearchName(nil, entry.id)
    entry.enabled = false
    M.RefreshLayerOverviewContext()
    ExpectLabel("Target (aus)")
    entry.rawLabel = nil
    M.RefreshLayerOverviewContext()
    ExpectLabel("Ziel (aus)")
    SearchName("Ziel", entry.id)
    SearchName("Target", entry.id)
    SearchName(nil, entry.id)
    overview:Hide()
    M.LayerOverview.providers["literal-name"] = nil
    L["Custom 1"], L["Target"], L["%s (off)"] = oldCustom, oldTarget, oldOff
end
M.activeKey = oldPage

-- A profile switch closes the open window and drops a number typed but not confirmed in it: the next profile keeps its own layer.
-- The client reports the focus a box loses, by an edit or by hiding; the fixture does not.
do
    local api, active, hide = mw.core.PublicGlobals, env.MSUF_ActiveProfile, popup.Hide
    local player = env.MSUF_DB.player
    local saved = player.hpTextLayer
    player.hpTextLayer = 6
    Check(api.MSUF_CopyProfile(active, "Second") ~= false, "no second profile")
    local second = env.MSUF_GlobalDB.profiles.Second
    second.player.hpTextLayer = 4
    local shortcut = M.CreateLayerShortcut(parent, "unit.player.hpTextLayer")
    Click(shortcut)
    local box, focused = FirstDataRow(popup)._valueEdit, true
    Check(box:GetText() == "6", "the window shows " .. box:GetText() .. " for the first profile's 6")
    local function LoseFocus() if focused then focused = false box:GetScript("OnEditFocusLost")(box) end end
    LoseFocus()
    popup.Hide = function(self) hide(self) LoseFocus() end
    focused = true
    box:GetScript("OnEditFocusGained")(box)
    box:SetText("9")
    api.MSUF_SwitchProfile("Second")
    Settle()
    LoseFocus()
    Settle()
    Check(env.MSUF_DB == second, "the profile did not switch")
    Check(second.player.hpTextLayer == 4, "a layer typed in the first profile was saved in the second: " .. second.player.hpTextLayer)
    Check(not popup:IsShown(), "the window stays open with the first profile's layers")
    Click(shortcut)
    Check(FirstDataRow(popup)._valueEdit:GetText() == "4", "the window opened again does not show the second profile's 4")
    popup:Hide()
    popup.Hide = hide
    api.MSUF_SwitchProfile(active)
    player.hpTextLayer = saved
    Settle()
end

------------------------------------------------------------------ Edit Mode and sources
-- The unit popup's detached power bar layer button: the same symbol, its own row selected.
local EM = assert(env.MSUF_EM2, "Edit Mode is not loaded")
Check(EM.UnitPopup.Open("player", env.UIParent), "the unit popup did not open")
Settle()
local unitPopup
for _, frame in ipairs(mw.world.widgets.frames) do if frame.frameName == "MSUF_EM2_UnitPopup" then unitPopup = frame end end
local dpb = assert(unitPopup and unitPopup.dpbLayerInfoButton, "the unit popup has no layer button")
Check(dpb._msuf2LayerSquares and #dpb._msuf2LayerSquares == 2, "the Edit Mode layer button lost the layer symbol")
Click(dpb)
Check(popup:IsShown() and popup._anchor == dpb and popup._selected
    and popup._selected.id == "unit.player.detachedPowerBarFrameLevelOffset", "Edit Mode did not select the detached power bar")
EM.UnitPopup.Close()
-- Every source that makes a layer shortcut draws it with the one symbol helper.
local makers = 0
for _, relative in ipairs(mw.world.loaded) do
    local file = io.open(root .. "/" .. relative, "rb")
    local source = file and file:read("*a") or ""
    if file then file:close() end
    if source:find("_msuf2LayerOverviewButton = true", 1, true) then
        makers = makers + 1
        Check(source:find("AddLayerSymbol(", 1, true) or source:find("AddLayerSquaresTextures(", 1, true),
            relative .. " makes a layer shortcut without the layer symbol")
    end
end
Check(makers >= 2, "the layer shortcut makers were not found")
Check(#gaps == 0, ("%d layer shortcuts miss their row:\n%s"):format(#gaps, table.concat(gaps, "\n")))
mw.M.HideSlashMenuAndMinibar(mw.win)
print(("PASS layer shortcut %s: %d sliders, %d selected rows, host API; %d checks"):format(flavor, sliders, selectedCount, checks))
