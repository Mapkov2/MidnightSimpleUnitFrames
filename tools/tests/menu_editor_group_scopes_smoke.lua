local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local options = {
    beforeCore = function(fixture)
        World.InstallNativeUnitInputs(fixture)
        local env = fixture.env
        env.GetCurrentKeyBoardFocus = function() end
        env.GetCursorPosition = function() return 360, 240 end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        do
            -- Group copy and Undo rebuild empty native lanes. Only the container receives the native methods.
            local create = env.CreateFrame
            local function Noop() end
            env.CreateFrame = function(kind, ...)
                local frame = create(kind, ...)
                if kind == "AuraContainer" then
                    for _, method in ipairs({
                        "AddAuraGroup", "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
                        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraSlot", "SetAuraSlotFilterString",
                        "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint",
                        "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize",
                    }) do frame[method] = Noop end
                    function frame:SetUnit(unit) self.unit = unit end
                    function frame:GetUnit() return self.unit end
                end
                return frame
            end
            local loaded = env.C_AddOns.IsAddOnLoaded
            env.C_AddOns.IsAddOnLoaded = function(name, ...)
                if name == "Blizzard_AuraContainer" then return true end
                return loaded(name, ...)
            end
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
}
local function ColorsHistory(editFirst)
    local menu = World.Open(root, client, { clientScriptBindings = true, tocMetadata = true, keepFlush = true,
        beforeCore = function(fixture)
            options.beforeCore(fixture)
            fixture.env.MAX_TOTEMS = 4
        end })
    local M = menu.M
    local tabs, mode = "preview.scope.selector", "appearance.bar.mode"
    local function Settle()
        menu:RunTimers(12000)
        assert(#menu.world.widgets.timers == 0, "Colors timer backlog")
        assert(#menu.world.reported == 0, table.concat(menu.world.reported, "\n"))
    end
    local function Select(id, value)
        local row = assert(M.RuntimeControlCatalog.Get("menu2.opt.colors.advanced." .. id), id).widget
        for _, button in ipairs(row.buttons) do
            if button._msuf2Value == value then
                assert(button:IsEnabled() and button:IsVisible(), value)
                World.FireScript(button, "OnClick", "LeftButton")
                Settle()
                assert(row:GetValue() == value, value)
                return
            end
        end
        error("missing " .. value)
    end
    local function Steps(undo, redo)
        local state = M.GetHistoryState()
        assert(state.undoCount == undo and state.redoCount == redo,
            "Colors expected " .. undo .. "/" .. redo .. " steps, got " .. state.undoCount .. "/" .. state.redoCount)
    end
    assert(menu:Select("opt_colors") ~= false)
    Settle()
    assert(not M.CheckpointHistory("Colors", "test:open"), "opening Colors left an unrecorded profile change")
    local positions = {}
    for _, key in ipairs({ "gf_party", "gf_raid" }) do
        local conf = M.EnsureDB()[key]
        assert(conf.positionMode == "GRID_CENTER_V1", key .. " already migrated")
        positions[key] = { conf.offsetX - conf.positionMigrationDX, conf.offsetY - conf.positionMigrationDY }
    end
    Steps(0, 0)
    if editFirst then Select(mode, "dark") end
    local count = editFirst and 1 or 0
    Steps(count, 0)
    Select(tabs, "group")
    Steps(count, 0)
    if not editFirst then
        Select(tabs, "unit")
        Select(mode, "dark")
        Steps(1, 0)
    end
    for _, change in ipairs(M.historyUndo[1].diff) do
        local path = change.path
        if positions[path[2]] then
            assert(path[3] ~= "offsetX" and path[3] ~= "offsetY" and not path[3]:match("^position"),
                "Dark inherited " .. table.concat(path, "."))
        end
    end
    assert(M.Undo())
    Settle()
    assert(M.EnsureDB().general.barMode == "class", "one Undo must take back Dark")
    Select(tabs, "unit")
    Select(tabs, "group")
    Steps(0, 1)
    assert(M.Redo())
    Settle()
    Steps(1, 0)
    assert(M.EnsureDB().general.barMode == "dark")
    for key, expected in pairs(positions) do
        local conf = M.EnsureDB()[key]
        assert(conf.positionMode == "GRID_BOUNDS_V2" and conf.offsetX == expected[1] and conf.offsetY == expected[2]
            and not conf.positionMigrationCount and not conf.positionMigrationDX and not conf.positionMigrationDY, key)
    end
end
ColorsHistory(true)
ColorsHistory(false)
local w = World.Open(root, client, options)
local M, core, db = w.M, w.core, w.env.MSUF_DB
local function Click(widget) World.FireScript(widget, "OnClick", "LeftButton") end
local said
w.env.GameTooltip.SetOwner = function() end
w.env.GameTooltip.AddLine = function(_, text) said = said or text end
-- The fake text widgets keep no colour: remember the last one each label was given.
local widgetMethods = getmetatable(w.env.UIParent).__index
local setTextColor = widgetMethods.SetTextColor
function widgetMethods.SetTextColor(self, r, g, b, a)
    self.msufTextColor = { r, g, b, a }
    return setTextColor(self, r, g, b, a)
end
assert(M.Open("home") ~= false)
w:RunTimers()
local scopes = { "party", "raid" }
if client == "Mainline" then scopes[#scopes + 1] = "mythicraid" end
scopes[#scopes + 1] = "priority"

-- A customized old profile and saved pins from two characters must survive merely browsing the editor.
for i, scope in ipairs(scopes) do
    local conf = db["gf_" .. scope]
    conf.width = 131 + 3 * i
    if scope ~= "priority" then
        conf.borderEnabled = scope ~= "party"
        conf.hpBarAlpha, conf.hpBgAlpha = .67, .42
        conf.oocFadeEnabled, conf.oocFadeAlpha, conf.fadeInOnShow = true, .39, true
        conf.healthFadeEnabled, conf.offlineFadeEnabled, conf.offlineAlpha = true, true, .54
        conf.rangeFadeEnabled = true
        conf.petsEnabled, conf.friendlyBossEnabled = i % 2 == 0, i == 1
        conf.petsWidth, conf.friendlyBossWidth = 72 + 3*i, 92 + 3*i
        conf.hlOverride, conf.enableGradient, conf.enablePowerGradient = true, true, true
        conf.gradientDirUp, conf.gradientDirRight = true, true
        conf.powerGradientDirUp, conf.powerGradientDirRight = true, true
    end
end
-- The native import path repairs the activated per-group Bars records before the options page opens.
core.GF.InvalidateConfCache()
core.GF.EnsureDB()
core.GF.InvalidateCompiledSpecs()
local char = assert(core.Require("MSUF_GetCharKey", "group editor smoke")())
local global = w.env.MSUF_GlobalDB
global.char = global.char or {}
global.char[char] = global.char[char] or {}
local pins = { { name = "Alpha-Realm", guid = "Player-1" }, { name = "Bravo-Realm", guid = "Player-2" } }
global.char[char].priorityFrames = { pins = pins }
global.char.OtherCharacter = { priorityFrames = { pins = { { name = "Separate-Realm" } } } }
local fields = core.ProfileFields
local before = fields.CopySnapshot(db)
assert(M.Open("raid"))
local ui = assert(M.cache.gf_editor.editorUI)
assert(ui.scope == "raid" and ui:SetScope("pets") and M.GroupEditor.CurrentScope() == "raid", "cold Raid lost its companion owner")
assert(not M.GroupEditor.Open("priority", "Pet frames") and ui.scope == "pets" and ui.inspectedKey == "raid")
if client ~= "Mainline" then assert(not M.GroupEditor.Open("mythicraid", "Pet frames")) end
assert(ui:SetScope("party"))
w:RunTimers()
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui:RefreshSelection()
-- A multi-icon row can be built without switching to Full list. In a home: every layout row and timer switch is in a section of
-- the part's home, a reveal opens it with its control (or the preview takes a size), and the count sits right after the maximum.
local function HomeLayout(name)
    local part, adapter = assert(ui.partByKey[name], name), ui.mod.adapter
    local by = {}
    for _, s in ipairs(part.settings) do
        local key = s.savedKey and s.savedKey:match("([^.]+)$")
        if key and not s.editorTwin and adapter.IsAvailable(s, ui.scope) then by[key] = by[key] or s end
    end
    local need = name == "Portrait" and { "portraitWidth", "portraitHeight" }
        or { "max", "perRow", "growth", "anchor", "spacing", "showStacks", "showCooldown" }
    for _, key in ipairs(need) do
        local s = assert(by[key], name .. " has no " .. key .. " row")
        if not (s.geometry and adapter.PreviewField(ui, part, s)) then
            assert(M.UnitEditorHomes.SectionOf(ui.homes, part, s), name .. ": " .. key .. " has no home section")
            assert(ui:Reveal(ui.scope, part.key, s), name .. ": the reveal of " .. key .. " failed")
            w:RunTimers()
            local widget = ui.unitEditorWidgets[s.key]
            assert(widget and widget:IsVisible(), name .. ": " .. key .. " has no visible control in its home")
        end
    end
    if name ~= "Portrait" then
        assert(ui:Reveal(ui.scope, part.key, by.max))
        w:RunTimers()
        local pos = {}
        for i, entry in ipairs(ui.entries) do
            if entry.setting then pos[entry.setting.savedKey:match("([^.]+)$")] = pos[entry.setting.savedKey:match("([^.]+)$")] or i end
        end
        assert(pos.max and pos.perRow == pos.max + 1, "incomplete layout " .. name)
    end
end
for _, name in ipairs(ui.homes and { "Buffs", "Debuffs", "Externals", "Portrait" } or {}) do HomeLayout(name) end
for _, name in ipairs(ui.homes and {} or { "Buffs", "Debuffs", "Externals", "Portrait" }) do
    assert(ui:SelectPart(name, false, nil, "basics"))
    local pos = {}
    for i, entry in ipairs(ui.entries) do
        if entry.setting then pos[entry.setting.savedKey:match("([^.]+)$")] = i end
    end
    if name == "Portrait" then
        assert(pos.portraitWidth and pos.portraitHeight == pos.portraitWidth + 1, "portrait sizes split")
    else
        assert(pos.max and pos.perRow == pos.max + 1 and pos.growth and pos.anchor and pos.spacing, "incomplete layout " .. name)
        assert(pos.showStacks and pos.showCooldown and #ui.entries <= 9, "timer switches or too many rows " .. name)
    end
end
local function Scope(scope)
    assert(ui:SetScope(scope))
    w:RunTimers()
    assert(M.activeKey == "gf_editor" and ui.scope == scope and ui.partByKey["Whole group"])
    assert(ui.groupBox:IsVisible() == (scope ~= "priority"), "native preview scope " .. scope)
    if scope ~= "priority" then
        local function CheckOwner(part, field)
            local owner = assert(ui.partByKey[part], part)
            assert(owner.presence and M.UnitEditorRows.PartField(owner, field), field .. " missing from " .. part)
        end
        local overview = assert(ui.partByKey["Status icons"])
        if ui.homes then
            -- The shortcut is the Status icons home: one tile per indicator, Role Icon's among them (its switch as the tile).
            local home, found = assert(ui.homes.byKey["Status icons"], "no Status icons home"), false
            for _, part in ipairs(home.statusParts) do found = found or part.key == "Role Icon" end
            assert(overview.utility and found, "lost the status section shortcut")
        else
            assert(overview.utility and M.UnitEditorRows.PartField(overview, "roleIcon"), "lost the status section shortcut")
        end
        CheckOwner("Role Icon", "roleIconShowTank")
        CheckOwner("Role Icon", "roleIconShowHealer")
        CheckOwner("Role Icon", "roleIconShowDPS")
        CheckOwner("Level Text", "levelTextDifficultyColor")
        if core.Client.SupportsThreatText then
            CheckOwner("Threat %", "threatTextColorCurve")
            CheckOwner("Threat %", "threatTextBackground")
        end
    end
    -- UX12 D2: the toolbar's Edit Mode Off/On is the one way into Edit Mode; Whole group offers no second one.
    assert(ui:SelectPart("Whole group", false))
    -- A home shows its actions in its strip (homeActionButtons), the parts list in its action row.
    local buttons = ui.homes and ui.homeActionButtons or ui.actionButtons
    assert(buttons or ui.homes, "Whole group shows no actions for " .. scope)
    for _, button in ipairs(buttons or {}) do
        assert(not (button:IsShown() and button.action.label == "Move on screen"), "Whole group still offers Move on screen for " .. scope)
    end
end
for _, scope in ipairs(scopes) do Scope(scope) end
-- A group status text keeps 7.0's text color palette: a curved Level Text and Threat % list the colors they are painted with.
do
    assert(ui:SetScope("party"))
    w:RunTimers()
    local conf, open, opened = db.gf_party, M.Widgets.OpenTextQuickSettings, nil
    M.Widgets.OpenTextQuickSettings = function(_, options) opened = options return true end
    local function References(key, field, value)
        local saved = field and conf[field]
        if field then conf[field] = value core.GF.InvalidateConfCache() end
        local part = assert(ui.partByKey[key], key)
        assert(ui:SelectPart(key, false))
        local actions = ui.mod.adapter.Actions(part, "party", ui)
        assert(actions and actions[1] and actions[1].palette and actions[1].label == "Status text color", key .. " lost its text color palette")
        assert(ui.mod.adapter.Actions(part, "party", ui) == actions, key .. ": a repaint made the palette action again")
        opened = nil
        actions[1].click({})
        local text = assert(opened and opened.textSettings, key .. ": the palette did not open")
        assert(text.group == true and text.scope == "party" and text.kind == "status", key)
        local references = text.colorReferences()
        if field then conf[field] = saved core.GF.InvalidateConfCache() end
        return references
    end
    assert(#M._levelDifficultyColorReferences == 5)
    assert(References("Level Text", "levelTextDifficultyColor", true) == M._levelDifficultyColorReferences)
    assert(References("Level Text", "levelTextDifficultyColor", false) == nil)
    if core.Client.SupportsThreatText == true then
        assert(#M._threatCurveColorReferences == 3)
        assert(References("Threat %", "threatTextColorCurve", true) == M._threatCurveColorReferences)
        assert(References("Threat %", "threatTextColorCurve", false) == nil)
    else
        assert(not ui.partByKey["Threat %"])
    end
    assert(References("Dead Text") == nil)
    M.Widgets.OpenTextQuickSettings = open
end
local function Sample(ui)
    for _, holder in ipairs({ ui.companionHost:GetChildren() }) do
        if holder.buttons and holder:IsVisible() then return assert(holder.buttons[1]) end
    end
    error("missing visible companion sample for " .. ui.scope)
end
local companionTabs = { "pets" }
if core.Client.SupportsUnit("boss1") then companionTabs[#companionTabs+1] = "friendlyBoss"
else assert(not ui:SetScope("friendlyBoss")) end
for _, tab in ipairs(companionTabs) do
    for _, owner in ipairs(scopes) do
        if owner ~= "priority" then
            Scope(owner)
            assert(not ui.partByKey["Pet frames"] and not ui.partByKey["Allied boss frames"])
            assert(ui:SetScope(tab))
            assert(ui:SelectPart(owner))
            local part = assert(ui.partByKey[owner])
            assert(ui.mod.adapter.AppliesTo(part, tab) == part.label)
            local conf = db["gf_" .. owner]
            local enabled = conf.enabled
            conf.enabled = false
            ui:RefreshSelection()
            local label = M.Format("Open %s settings", M.Tr(part.label))
            local link
            for _, button in ipairs(ui.actionButtons) do
                if button:IsVisible() and button.action.label == label then link = button end
            end
            assert(link and link:IsEnabled(), "missing companion settings link for " .. owner)
            Click(link)
            assert(ui.scope == owner and ui.inspectedKey == "Whole group" and not conf.enabled, "wrong companion settings link")
            conf.enabled = enabled
            assert(ui:SetScope(tab) and ui:SelectPart(owner))
            assert(ui.scope == tab and M.GroupEditor.CurrentScope() == owner and ui.inspectedKey == owner)
            assert(ui.companionHost:IsVisible() and not ui.groupBox:IsVisible() and (not ui.priorityTools or not ui.priorityTools:IsVisible()))
            assert(Sample(ui):GetWidth() == db["gf_" .. owner][tab .. "Width"], "preview used another owner's size")
            -- R4-F: the sample scales up to 2.5 in a wide column and sits on the scene background.
            local host = ui.companionHost
            assert(host._msuf2PreviewCanvasGradient, "the " .. tab .. " sample has no scene background")
            local width, height = host:GetSize()
            host:SetSize(2400, 1400)
            World.FireScript(host, "OnSizeChanged", 2400, 1400)
            assert(Sample(ui):GetParent():GetScale() == 2.5, tab .. "/" .. owner .. " sample did not grow to the 2.5 cap")
            host:SetSize(width, height)
            World.FireScript(host, "OnSizeChanged", width, height)
            assert(Sample(ui):GetParent():GetScale() < 1, tab .. "/" .. owner .. " sample left the narrow column")
            assert(ui.basicButton:IsVisible() and ui.allButton:IsVisible())
            local expected = tab == "pets" and 6 or 4
            local basics = 0
            for _, e in ipairs(ui.entries) do
                if e.setting then
                    assert(e.setting.basicRank and e.setting.groupOwner == owner and e.setting ~= part.presence)
                    assert(not ui.unitEditorWidgets[e.setting.key]._msuf2EditorTool, "missing native control")
                    basics = basics + 1
                end
            end
            assert(basics == expected, "unrelated companion Basics")
            local old = tab == "pets" and "Pet frames" or "Allied boss frames"
            assert(M.GroupEditor.Open(owner, old) == ui and ui.scope == tab and ui.inspectedKey == owner)
            assert(M.GroupEditor.ResolveCompanion(owner, "gf_layout", { sectionId = part.presence.section }) == tab)
            Scope("party")
            assert(M.EditorPilot.RevealResult("gf_layout", { sectionId = part.presence.section, editorScope = owner }))
            assert(ui.scope == tab and ui.inspectedKey == owner, "section-only search opened a different owner")
        end
    end
end
assert(fields.Equal(db, before), "browsing groups changed the imported profile")
assert(#pins == 2 and pins[1].name == "Alpha-Realm")
if client ~= "Mainline" then assert(not ui:SetScope("mythicraid"), "unavailable Mythic scope") end

local function Width(scope)
    local part = assert(ui.partByKey["Member frame"])
    if scope == "priority" then
        assert(ui.mod.adapter.PartLabel(part, scope) == "Width & height", "priority frame dimensions need a visible label")
        for _, name in ipairs({ "Width & height", "Member frame" }) do
            ui.search:SetText(name)
            World.FireScript(ui.search, "OnTextChanged", true)
            local found
            -- With homes the hit is the home that holds the part (its row names the home).
            for _, hit in ipairs(ui.matches) do
                if (hit.part == part or hit.home and hit.home.partSet[part]) and not hit.setting then found = true end
            end
            assert(found, "priority frame dimensions missing from search for " .. name)
        end
        ui.search:SetText("")
        World.FireScript(ui.search, "OnTextChanged", true)
    end
    for _, row in ipairs(part.settings) do
        if row.savedKey == "gf_" .. scope .. ".width" then
            assert(ui:Reveal(scope, part.key, row))
            -- While the frame is on, the selection bar's W field holds the width (UX12 C8-15): no slider then.
            if ui.mod.adapter.PreviewField(ui, part, row) then return nil, ui.groupBox._msuf2SelectionBar.editW end
            local slider = assert(ui.unitEditorWidgets[row.key])
            assert(slider:IsVisible() and slider._msuf2CommandAction.kind == "slider")
            return slider
        end
    end
    error("missing width " .. scope)
end
-- List rows: every part is shown in the two pooled rows as the list scrolls, so one walk checks a reused row against its
-- part. Blocked labels are muted. A switchable part that is off keeps a readable label and a muted symbol.
local function WalkList(scope, visit)
    local muted, adapter, offRows = M.Theme.colors.muted, ui.mod.adapter, 0
    -- A turned-off group mutes every entry but the one that holds its switch.
    local gated = db["gf_" .. scope].enabled ~= true
    -- Every group starts closed: open them all so the walk reaches every part's row.
    for _, part in ipairs(ui.parts) do M.EditorShellPanels.List.OpenGroup(ui, part) end
    M.EditorShellPanels.List.Layout(ui.elementPanel)
    for y = 0, 900, 24 do
        ui.listScroll:SetVerticalScroll(y)
        World.FireScript(ui.listScroll, "OnVerticalScroll", y)
        for _, row in ipairs(ui.listRows) do
            local hit, label = row:IsVisible() and row.hit, row._msuf2Label
            if hit and not hit.setting then
                local c = label.msufTextColor
                local on
                if not hit.noSwitch then on = adapter.Presence(hit.part, scope, hit.switch) end
                local off = on == false
                local locked = gated and hit.part ~= ui.partByKey["Whole group"] and not hit.part.outsideFrame
                local disabled = locked or on ~= nil and adapter.CanToggle and not adapter.CanToggle(hit.part, scope, hit.switch)
                local isMuted = c ~= nil and c[1] == muted[1] and c[2] == muted[2] and c[3] == muted[3]
                local name = tostring(hit.text or hit.home and hit.home.key) .. " " .. scope
                assert((c or hit.home) and isMuted == (not not disabled), "list label colour does not follow availability: " .. name)
                local symbolOff = off
                if hit.home and hit.home.count and not hit.home.fold then symbolOff = not row.countOn end
                assert((not not row.off) == (symbolOff or not not locked), "list symbol does not follow the switch: " .. name)
                if off then offRows = offRows + 1 end
                if row.presence and row.presence:IsShown() then visit(hit.part.key, row.presence) end
            end
        end
    end
    ui.listScroll:SetVerticalScroll(0)
    World.FireScript(ui.listScroll, "OnVerticalScroll", 0)
    return offRows
end
-- Owner 2026-12-06: every parts-list group starts closed when a scope opens; a part picked another way opens just its own group.
-- With homes the list lists homes, no groups: a part picked another way shows its home, and a scope switch keeps that home.
local function HomesList()
    local sawHome = 0
    for _, scope in ipairs(scopes) do
        Scope(scope)
        for _, hit in ipairs(ui.listEntries) do
            assert(not hit.heading and hit.home, "the " .. scope .. " list shows a parts-list entry")
            sawHome = sawHome + 1
        end
    end
    assert(sawHome > #scopes * 5, "the group scopes list too few homes")
    Scope("party")
    local target
    for _, part in ipairs(ui.parts) do
        local home = ui.homes.primary[part]
        if not target and home and home.key ~= ui.homeKey and not part.utility and part ~= home.switchPart then target = part end
    end
    assert(target and ui:SelectPart(target.key) ~= false)
    local home = ui.homes.primary[target]
    assert(ui.homeKey == home.key, "a part pick of " .. target.key .. " showed " .. tostring(ui.homeKey))
    -- (Scope() picks Whole group itself: the switch here is the scope tab's alone.)
    assert(ui:SetScope("raid")) w:RunTimers()
    assert(ui:SetScope("party")) w:RunTimers()
    assert(ui.homeKey == home.key and ui.inspectedKey == target.key,
        "a scope switch lost the home of " .. target.key .. ": " .. tostring(ui.homeKey) .. " / " .. tostring(ui.inspectedKey))
end
-- Party and the raids list homes (Pets and Allied bosses keep their parts list).
local groupHomes = ui.mod.adapter.Homes and ui.mod.adapter.Homes("party") ~= nil
if groupHomes then HomesList() else do
    local sawGroup = false
    for _, scope in ipairs(scopes) do
        Scope(scope)
        local headed = {}
        for _, hit in ipairs(ui.listEntries) do
            if hit.heading then
                sawGroup, headed[hit.heading] = true, true
                assert(hit.folded == true, "group " .. hit.heading .. " starts open in " .. scope)
            end
        end
        for _, hit in ipairs(ui.listEntries) do
            if not hit.heading and hit.part.key ~= ui.mod.spec.global then
                assert(not headed[ui.mod.adapter.PartGroup(hit.part, scope)], hit.part.key .. " is listed under a closed group in " .. scope)
            end
        end
    end
    assert(sawGroup, "no group scope lists a group")
    Scope("party")
    local closed = {}
    for _, hit in ipairs(ui.listEntries) do
        if hit.heading then closed[#closed + 1] = hit.heading end
    end
    local target, group
    for _, part in ipairs(ui.parts) do
        for _, name in ipairs(closed) do
            if not target and part.key ~= ui.inspectedKey and ui.mod.adapter.PartGroup(part, "party") == name then target, group = part, name end
        end
    end
    if target then
        assert(ui:SelectPart(target.key) ~= false)
        local open = {}
        for _, hit in ipairs(ui.listEntries) do
            if hit.heading and not hit.folded then open[#open + 1] = hit.heading end
        end
        assert(#open == 1 and open[1] == group, "a part pick opened " .. table.concat(open, ",") .. " instead of its own group")
        -- Entering keeps the group that shows the row of the part the inspector still shows, and no other.
        Scope("raid")
        Scope("party")
        for _, hit in ipairs(ui.listEntries) do
            assert(not hit.heading or hit.folded == (hit.heading ~= group), "after a scope switch group " .. tostring(hit.heading)
                .. (hit.folded and " is closed" or " is open"))
        end
        -- The pinned part is in no group: with it in the inspector, the group opened for the pick closes.
        assert(ui:SelectPart(ui.mod.spec.global) ~= false)
        Scope("raid")
        Scope("party")
        for _, hit in ipairs(ui.listEntries) do
            assert(not hit.heading or hit.folded, "a scope switch kept group " .. tostring(hit.heading) .. " open")
        end
    end
end end
local previous, previousScope
for _, scope in ipairs(scopes) do
    Scope(scope)
    local master = assert(ui.partByKey["Whole group"].presence)
    assert(ui:Reveal(scope, "Whole group", master))
    local enabled = ui.mod.adapter.Presence(ui.partByKey["Whole group"], scope)
    -- Native group layout and its dependent controls use the real group's enabled state.
    if scope ~= "priority" then
        if enabled then assert(ui.mod.adapter.SetPresence(ui.partByKey["Whole group"], scope, false)) end
        local auras = assert(ui.partByKey.Auras)
        local value = ui.mod.adapter.Presence(auras, scope)
        assert(not ui.mod.adapter.SetPresence(auras, scope, not value) and ui.mod.adapter.Presence(auras, scope) == value,
            "disabled scope accepted an aura write " .. scope)
        local frameReason = assert(M.EditorSpecs.FrameReason("gf_" .. scope))
        local greyed = {}
        local offRows = WalkList(scope, function(key, check)
            if check:IsEnabled() then return end
            -- The group's own switch aside, a list switch of a turned-off group is covered: the hover over the cover says why.
            local cover = check:GetParent().frameCover
            assert(cover and cover:IsShown(), "greyed list switch is not covered: " .. key .. " " .. scope)
            said = nil
            World.FireScript(cover, "OnEnter")
            greyed[key] = said
        end)
        assert(offRows > 0, "no off part in the " .. scope .. " list")
        -- The parts list had an Opacity row; a home row with a switch of its own (Buffs, Power bar, ...) carries the reason now.
        local covered = 0
        for key, reason in pairs(greyed) do
            assert(reason == frameReason, "disabled group list switch " .. key .. " lost the frame reason " .. scope)
            covered = covered + 1
        end
        assert(covered > 0 and (groupHomes or greyed.Opacity == frameReason), "disabled group list switch lost the frame reason " .. scope)
        -- A home's own switch is its list row's, the pooled row that shows Whole group now (the list is back at its top).
        local switch = ui.unitEditorWidgets[master.key]
        if groupHomes then
            switch = nil
            for _, row in ipairs(ui.listRows) do
                -- The row of the home whose switch it is: a home with no switch of its own (Borders and highlights) also names Whole group.
                if row:IsVisible() and row.hit and row.hit.part.key == "Whole group" and not row.hit.noSwitch then switch = row.presence end
            end
        end
        assert(switch, "no Whole group switch for " .. scope)
        Click(switch)
        assert(db["gf_" .. scope].enabled == true)
        WalkList(scope, function(key, check)
            local cover = check:GetParent().frameCover
            assert(not (cover and cover:IsShown()), "enabled group kept the frame cover on " .. key .. " " .. scope)
            if key == "Opacity" or groupHomes then assert(check:IsEnabled(), "enabled group left " .. key .. " greyed " .. scope) end
        end)
        local step = assert(M.historyUndo[#M.historyUndo])
        -- The source names the switch; the label the group, that switch and its new value.
        local name = tostring(step.source):match("^group:" .. scope .. ":gf_layout:toggle:(.+)$")
        assert(name, "wrong Undo scope: " .. tostring(step.source))
        assert(step.label == M.EditorSpecs.ScopeLabel(ui.mod, scope) .. ", " .. name .. ": " .. M.Tr("On"), "wrong Undo label: " .. step.label)
    elseif not enabled then assert(ui.mod.adapter.SetPresence(ui.partByKey["Whole group"], scope, true)) end
    if scope ~= "priority" then
        local conf = db["gf_" .. scope]
        local part = assert(ui.partByKey.Opacity)
        local function CheckOpacity(on)
            local spec = core.GF.GetCompiledSpec(scope)
            assert(spec.alpha.hpAlpha == (on and .67 or 1) and spec.group.hpBarAlpha == spec.alpha.hpAlpha, "group foreground " .. scope)
            assert(spec.backgroundAlpha == (on and .42 or 1) and spec.health.background.a == spec.backgroundAlpha, "group background " .. scope)
            assert(spec.alpha.oocFade == on and spec.alpha.fadeIn == on, "group out-of-combat or fade-in " .. scope)
            assert(spec.group.healthFadeEnabled == on and spec.group.offlineFadeEnabled == on and spec.group.offlineAlpha == (on and .54 or 1))
            assert(spec.group.rangeFadeEnabled and conf.offlineFadeEnabled and conf.oocFadeEnabled and conf.healthFadeEnabled)
            assert(conf.hpBarAlpha == .67 and conf.hpBgAlpha == .42 and conf.oocFadeAlpha == .39 and conf.offlineAlpha == .54)
        end
        assert(conf.opacityEnabled == nil and ui.mod.adapter.Presence(part, scope))
        CheckOpacity(true)
        assert(M.EditorPilot.RevealResult("gf_layout", { controlId = part.presence.control, settingKey = part.presence.savedKey }))
        local check = assert(ui.unitEditorWidgets[part.presence.key])
        check:Click("LeftButton")
        w:RunTimers()
        assert(ui.inspectedKey == "Opacity" and conf.opacityEnabled == false)
        assert(M.historyUndo[#M.historyUndo].source:find("group:" .. scope, 1, true))
        CheckOpacity(false)
        for _, entry in ipairs(ui.entries) do
            if entry.setting and entry.setting.savedKey == "gf_" .. scope .. ".hpBarAlpha" then
                local foreground = assert(ui.unitEditorWidgets[entry.setting.key])
                assert(not foreground:IsEnabled(), "disabled group opacity accepted an edit")
                World.FireScript(foreground, "OnValueChanged", .12)
                assert(conf.hpBarAlpha == .67)
            end
        end
        check:Click("LeftButton")
        w:RunTimers()
        assert(conf.opacityEnabled == true)
        CheckOpacity(true)
        local bg = assert(M.UnitEditorRows.PartField(part, "hpBgAlpha"))
        assert(ui:Reveal(scope, "Opacity", bg))
        local alpha = assert(ui.unitEditorWidgets[bg.key])
        alpha.editBox:SetText("83")
        World.FireScript(alpha.editBox, "OnEnterPressed")
        World.FireScript(alpha, "OnValueChanged", alpha:GetValue())
        assert(math.abs(conf.hpBgAlpha - .83) < .00001, "Group alpha rounded 83% to " .. tostring(conf.hpBgAlpha))
        alpha._msuf2StepButtons[2]:Click("LeftButton")
        assert(math.abs(alpha:GetValue() - .84) < .00001, "Group alpha step is not 1%")
        assert(M.Undo() and conf.hpBgAlpha == .42, "Undo lost group alpha")
    end
    if scope == "party" then
        -- A live raid of up to five on the Party layout lifts the column limit. The layout grid shows the setting.
        local GF, party = core.GF, db.gf_party
        local smallRaid, columns, units, showPlayer = GF.IsSmallRaidPartyContext, party.maxColumns, party.unitsPerColumn, party.showPlayer
        party.maxColumns, party.unitsPerColumn, party.showPlayer = 1, 3, true
        GF.IsSmallRaidPartyContext = function() return true end
        assert(ui:SelectPart("Name") and ui:SelectPart("Whole group"))
        assert(ui.groupBox.layoutGrid.count == 3, "the layout grid follows the player's own raid: " .. ui.groupBox.layoutGrid.count)
        GF.IsSmallRaidPartyContext = smallRaid
        party.maxColumns, party.unitsPerColumn, party.showPlayer = columns, units, showPlayer
        assert(ui:SelectPart("Name"))
    end
    if scope == "raid" then
        assert(ui:SelectPart("Whole group"))
        local function Title(field)
            local setting = assert(M.UnitEditorRows.PartField(ui.partByKey["Whole group"], field))
            return assert(ui.unitEditorWidgets[setting.key])._msuf2Title:GetText()
        end
        local original = db.gf_raid.growth
        for _, direction in ipairs({ "RIGHT", "LEFT", "DOWN", "UP" }) do
            db.gf_raid.growth = direction
            ui:RefreshSelection()
            local across = direction == "RIGHT" or direction == "LEFT"
            assert(Title("unitsPerColumn") == (across and "Units per row" or "Units per column"), direction .. " " .. Title("unitsPerColumn"))
            assert(Title("maxColumns") == (across and "Max rows" or "Max columns"), direction .. " " .. Title("maxColumns"))
        end
        local raid = db.gf_raid
        local columns, units, preserve = raid.maxColumns, raid.unitsPerColumn, raid.preserveRaidGroups
        raid.maxColumns, raid.unitsPerColumn, raid.preserveRaidGroups, raid.growth = 8, 5, false, "RIGHT"
        assert(ui:SelectPart("Whole group"))
        local grid = assert(ui.groupBox.layoutGrid, "Whole group needs layout feedback")
        assert(grid:IsShown() and grid.cells[40]:IsShown())
        local _, _, _, x, y = grid.cells[6]:GetPoint()
        assert(x == 0 and y < 0, "sixth member did not wrap to the next row")
        raid.maxColumns, raid.growth = 4, "DOWN"
        assert(ui:SelectPart("Whole group"))
        _, _, _, x, y = grid.cells[6]:GetPoint()
        assert(x > 0 and y == 0 and grid.cells[20]:IsShown() and not grid.cells[21]:IsShown())
        raid.maxColumns, raid.unitsPerColumn, raid.preserveRaidGroups, raid.growth = columns, units, preserve, original
        assert(ui:SelectPart("Name") and not grid:IsShown(), "layout inset covers the active part")
        local border = assert(ui.partByKey["Show power bar border"])
        assert(ui:SelectPart(border.key))
        assert(not ui.basicButton:IsShown() and not ui.allButton:IsShown(), "one-setting inspector still has modes")
        assert(ui:Reveal(scope, border.key, border.presence))
        local control = assert(ui.unitEditorWidgets[border.presence.key])
        assert(control:IsVisible() and control._msuf2CommandAction.kind == "toggle", "Raid border toggle is missing")
        local initial = db.gf_raid.powerBarBorderEnabled == true
        Click(control)
        assert((db.gf_raid.powerBarBorderEnabled == true) ~= initial, "Raid border did not write its own setting")
        Click(control)
        assert((db.gf_raid.powerBarBorderEnabled == true) == initial)
    end
    for _, key in ipairs(scope == "priority" and {} or { "Name", "Health text", "Power text", "Auras", "Buffs", "Debuffs", "Externals",
        "Corner indicators", "Raid Marker", "Target Highlight", "Group Number" }) do
        local part = assert(ui.partByKey[key], key)
        local state = ui.mod.adapter.Presence(part, scope)
        assert(type(state) == "boolean" and ui.mod.adapter.SetPresence(part, scope, not state), key)
        assert(ui.mod.adapter.Presence(part, scope) ~= state and ui.mod.adapter.SetPresence(part, scope, state))
        if key == "Power text" then
            assert(db["gf_" .. scope].showPower == state and db["gf_" .. scope].showPowerText == state, "old/new power text keys diverged")
        end
    end
    if scope ~= "priority" then
        local count = 0
        local conf = db["gf_" .. scope]
        for _, fill in ipairs({ "smooth", "chunked" }) do
            local field = fill == "smooth" and "powerSmoothFill" or "powerChunkedFill"
            local key = "gf_" .. scope .. "." .. field
            local native = "menu2.gf_layout.group.field." .. field:lower()
            assert(M.EditorPilot.RevealResult("gf_layout", { controlId = native, settingKey = key }))
            assert(M.EditorPilot.RevealResult("opt_bars", { controlId = "menu2.opt.bars.global.power." .. fill .. ".fill", settingKey = key }))
            local control = assert(ui.unitEditorWidgets[native])
            assert(control:IsEnabled() and control:IsVisible())
            if control._msuf2CommandAction.get() then Click(control) end
            Click(control)
            assert(conf[field] == true and not conf[fill == "smooth" and "powerChunkedFill" or "powerSmoothFill"])
        end
        assert(M.EditorPilot.RevealResult("opt_bars", { controlId = "menu2.opt.bars.global.gradient.health.strength",
            settingKey = "gf_" .. scope .. ".gradientStrength" }))
        for _, name in ipairs({ "Health", "Power" }) do
            for _, row in ipairs(ui.partByKey[name].settings) do
                if row.page == "opt_bars" and row.control:find("%.global%.gradient%.[^.]+%.direction%.") then
                    assert(ui:Reveal(scope, name, row))
                    local action = assert(ui.unitEditorWidgets[row.key])
                    assert(action:IsVisible() and action:IsEnabled() and not action._msuf2EditorTool, row.control)
                    local field = row.savedKey:match("^gf_[^.]+%.(.+)")
                    local before, shared = conf[field] == true, db.general[field]
                    Click(action)
                    assert(conf[field] == not before and db.general[field] == shared, "gradient wrote wrong owner: " .. row.control)
                    -- Down, left and right are hidden stubs of the pad: the click's repaint folds a revealed stub away again.
                    if row.editorTwin then assert(ui:Reveal(scope, name, row)) action = assert(ui.unitEditorWidgets[row.key]) end
                    Click(action)
                    assert(conf[field] == before, "the second click did not restore " .. row.control)
                    count = count + 1
                end
            end
        end
        assert(count == 8, "missing a scoped health or power gradient arrow")
    end
    assert(ui:SelectPart("Whole group"))
    local sizeLink
    -- A home shows the shortcut in its action strip.
    for _, button in ipairs(ui.homes and ui.homeActionButtons or ui.actionButtons) do
        if button:IsShown() and button.action.label == "Width & height" then sizeLink = button end
    end
    local bar = ui.groupBox and ui.groupBox._msuf2SelectionBar
    local focused, marked
    if bar and bar.editW then
        for _, editor in ipairs({bar.editW, bar.editH}) do
            editor.SetFocus = function(self)
                focused = self
                World.FireScript(self, "OnEditFocusGained")
            end
            editor.HighlightText = function(self) marked = self end
        end
    end
    if groupHomes then
        -- A home has no size link: the size is the preview's, a pick of the member frame there focuses its W field.
        assert(not sizeLink and ui:SelectPart("Member frame", false))
        if scope ~= "priority" then M.PreviewSelectionBar.FocusFrameSize(ui.groupBox) end
    else
        Click(assert(sizeLink, "missing group size shortcut on " .. scope))
    end
    assert(ui.inspectedKey == "Member frame")
    if scope == "priority" then
        local widthRow = assert(M.UnitEditorRows.PartField(ui.partByKey["Member frame"], "width"))
        assert(not focused and ui.unitEditorWidgets[widthRow.key]:IsVisible(), "priority must use its own slider")
    elseif bar and bar.editW and bar.editW:IsVisible() and bar.editW:IsEnabled() then
        assert(focused == bar.editW and marked == focused, scope .. " size shortcut missed width")
        local cfg = db["gf_" .. scope]
        local width, height = cfg.width, cfg.height
        bar.editW:SetText(tostring(width + 2))
        World.FireScript(bar.editW, "OnTabPressed")
        assert(cfg.width == width + 2 and focused == bar.editH and marked == focused, scope .. " Tab missed height")
        bar.editH:SetText("98")
        World.FireScript(bar.editH, "OnEscapePressed")
        assert(cfg.height == height, "escaping height submitted it")
    else
        assert(not focused, "disabled size field stole focus")
    end
    if bar and bar.editW then
        bar.editW.SetFocus, bar.editH.SetFocus, bar.editW.HighlightText, bar.editH.HighlightText = nil, nil, nil, nil
    end
    local slider, field = Width(scope)
    local value = db["gf_" .. scope].width
    if previous then
        World.FireScript(previous, "OnValueChanged", 193)
        assert(db["gf_" .. previousScope].width ~= 193 and db["gf_" .. scope].width == value, "recycled slider wrote")
    end
    if slider then World.FireScript(slider, "OnValueChanged", value + 1)
    else
        World.FireScript(field, "OnEditFocusGained")
        field:SetText(tostring(value + 1))
        World.FireScript(field, "OnEnterPressed")
    end
    assert(db["gf_" .. scope].width == value + 1, "wrong width destination " .. scope)
    previous, previousScope = slider, scope
end

-- The Spell indicators part is the old Spell Icons page in the inspector, beside the preview: one list with no Basics / Full list
-- split, whose folding cards are the page's cards in the page's order, each with every row of its card; no toolbar button
-- ("Edit list") leads away. The click that selects a spell tile opens the card that edits the spell. The Container row and the
-- three lane "Edit" rows only select the part of their lane (Auras, Buffs, Debuffs, Externals: each one is in the parts list), so
-- the list leaves them out; each stays searchable and a search hit still lands on its lane.
local SPELL_CARDS = {}
for _, id in ipairs({ "Choose Spells", "spell.spec", "spell.preview_all", "spell.tile.slot.1",
    -- The page's hint under its spec selector is a note row (spell.note.shared), as its Icon Skin path is in the style card.
    "Edit Spell", "spell.selected.layer", "spell.multi_spec.selector", "spell.multi_spec.tracked", "spell.note.shared",
    "spell.selected.spell_ids", "spell.selected_aura", "spell.selected.enabled", "spell.selected.only_mine", "spell.selected.auto_blacklist",
    -- The selected spell's color follows "Display as", which gates it: the last row of Show on Frame, where the page had it.
    "Show on Frame", "spell.selected.placed.type", "spell.placed.anchor", "spell.placed.size", "spell.placed.barwidth",
    "spell.placed.growth", "spell.placed.iconeffect", "spell.placed.barsmoothfill", "spell.placed.barshowtimer",
    "spell.placed.bartimeranchor", "spell.placed.bartimerx", "spell.placed.bartimery", "spell.selected.color",
    "Highlight Health Bar", "spell.selected.frame.type", "spell.frame.priority", "spell.frame.alpha", "spell.frame.thickness",
    "spell.frame.layer", "spell.frame.color",
    "Spell Icon Style", "spell.icon_zoom", "spell.icon_scale", "spell.style.alpha", "spell.style.showtooltip",
    -- The motion switch exists where the client animates new icons.
    (client == "Mainline" or client == "Forever") and "spell.style.animate-new-icons" or "", "spell.note.icon_skin",
    "Cooldown Text", "spell.style.showcooldowntext", "spell.style.showcooldownswipe", "spell.style.cooldownsize",
    "spell.style.cooldownanchor", "spell.style.cooldownx", "spell.style.cooldowny", "spell.style.cooldownswipereverse",
    "spell.style.cooldowndecimalseconds",
    "Stack Count", "spell.style.showstacks", "spell.style.stacksize", "spell.style.stackanchor", "spell.style.stackx", "spell.style.stacky",
    "Duration Bar", "spell.style.showdurationbar", "spell.style.durationbarheight", "spell.style.durationbardisplay",
    "spell.style.durationbarposition", "spell.style.durationbardirection" }) do
    if id ~= "" then SPELL_CARDS[#SPELL_CARDS + 1] = id end
end
-- The listed row of a spell control, or nil while its card is closed.
local function SpellRow(tail)
    for _, entry in ipairs(ui.entries) do
        if entry.setting and entry.setting.control:sub(-#tail) == tail then return ui.unitEditorWidgets[entry.setting.key] end
    end
end
-- The chooser and the grid can be a viewport apart. Reveal the tested row before inspecting its widget.
local function RevealSpellRow(scope, tail)
    for _, entry in ipairs(ui.entries) do
        local row = entry.setting
        if row and row.control:sub(-#tail) == tail then
            assert(ui:Reveal(scope, "Spell indicators", row), "could not reveal " .. tail .. " on " .. scope)
            return assert(SpellRow(tail), "no widget for " .. tail .. " on " .. scope)
        end
    end
    error("no row for " .. tail .. " on " .. scope)
end
local LANE_PART = { ["container-selector"] = "Auras", ["buff.tool-selector"] = "Buffs", ["debuff.tool-selector"] = "Debuffs",
    ["externals.tool-selector"] = "Externals" }
for _, scope in ipairs(scopes) do
    if scope ~= "priority" then
        Scope(scope)
        local twins = {}
        for _, row in ipairs(assert(ui.partByKey["Spell indicators"], scope).settings) do
            local id = row.control:match("([^.]+)$")
            if id == "container-selector" or id == "tool-selector" then twins[#twins + 1] = row end
        end
        assert(#twins == 4, "the aura-list tool rows changed on " .. scope .. ": " .. #twins)
        if groupHomes then
            -- The homes: the part is the Buffs home's My spells tab. Its sections hold every row of the page's cards, each once and
            -- none of the tool rows, and no action leads away.
            assert(ui:SelectPart("Spell indicators", true) and ui.inspectedKey == "Spell indicators", "no My spells tab on " .. scope)
            w:RunTimers()
            World.OpenSections(ui)
            local seen = {}
            for _, entry in ipairs(ui.entries) do
                for _, twin in ipairs(twins) do assert(entry.setting ~= twin, "a tool row is listed on " .. scope) end
                -- A section's switch sits in its heading.
                local row = entry.setting or entry.switch
                local id = row and row.control:match("%.(spell%..+)$")
                if id then
                    assert(not seen[id], id .. " is listed twice in My spells on " .. scope)
                    seen[id] = true
                end
            end
            for _, id in ipairs(SPELL_CARDS) do
                assert(not id:find("^spell%.") or seen[id], id .. " is not in the My spells tab on " .. scope)
            end
            for _, button in ipairs(ui.homeActionButtons or {}) do
                assert(not (button:IsVisible() and button.action.label:find(M.Tr("Edit list"), 1, true)),
                    "Spell indicators still leaves the preview through Edit list on " .. scope)
            end
        end
        for _, mode in ipairs(groupHomes and {} or { "basics", "all" }) do
            assert(ui:SelectPart("Spell indicators", true, nil, mode))
            assert(not ui.basicButton:IsShown() and not ui.allButton:IsShown(), "Spell indicators still splits its editor on " .. scope)
            local cards = ui.currentRows.openDetails
            for _, entry in ipairs(ui.entries) do
                if entry.heading then
                    assert(entry.disclosure, "the card " .. entry.heading .. " does not fold on " .. scope)
                    cards[entry.heading] = true
                end
            end
            ui:RefreshSelection()
            local listed = {}
            for _, entry in ipairs(ui.entries) do
                for _, twin in ipairs(twins) do assert(entry.setting ~= twin, "a tool row is listed in " .. mode .. " on " .. scope) end
                listed[#listed + 1] = entry.heading or entry.setting.control:match("%.(spell%..+)$")
            end
            assert(table.concat(listed, " | ") == table.concat(SPELL_CARDS, " | "),
                "Spell indicators in " .. mode .. " on " .. scope .. ": " .. table.concat(listed, " | "))
            for _, button in ipairs(ui.actionButtons) do
                assert(not (button:IsShown() and button.action.label:find(M.Tr("Edit list"), 1, true)),
                    "Spell indicators still leaves the preview through Edit list in " .. mode .. " on " .. scope)
            end
        end
        -- Preview all spells is the page's switch as a row: menu state of this group, and no profile write.
        local conf, all = core.GF.GetConf(scope), SpellRow("spell.preview_all")
        local spellsOn, stored = conf.spellIndicators.enabled, fields.CopySnapshot(db)
        conf.spellIndicators.enabled = true
        ui:RefreshSelection()
        assert(all and all:IsEnabled() and not (M.gfPreviewAllSpecSpellIcons or {})[scope], "Preview all spells is not ready on " .. scope)
        Click(all)
        assert(M.gfPreviewAllSpecSpellIcons[scope] == true, "Preview all spells did not turn on for " .. scope)
        Click(all)
        assert(M.gfPreviewAllSpecSpellIcons[scope] == nil, "Preview all spells did not turn off for " .. scope)
        conf.spellIndicators.enabled = spellsOn
        assert(fields.Equal(stored, db), "Preview all spells wrote the profile on " .. scope)
        -- "Click: edit": the click that selects a spell tile opens the closed card that edits the spell. The harness player has no
        -- spells of its own, so a copy of the group's record shows the first spec that has some.
        local registry, own, spec = M.GroupIndicatorsParts.GF().SpellIndicators, conf.spellIndicators, nil
        for key, info in pairs(registry.SpecInfo) do
            if not info.customOnly and #(registry.TrackableAuras[key] or {}) > 0 and (not spec or key < spec) then spec = key end
        end
        conf.spellIndicators = fields.CopySnapshot(own)
        -- The empty list only contains a disabled placeholder. Its link must lead to the selector that can fill it.
        -- Auto-detection on Classic can already return spells. Give the fixture a spec without entries on every client.
        conf.spellIndicators.enabled, conf.spellIndicators.spec = true, assert(spec, "no spec has trackable spells")
        local trackable = registry.TrackableAuras[spec]
        registry.TrackableAuras[spec] = {}
        ui:RefreshSelection()
        local chooser = RevealSpellRow(scope, "spell.selected_aura")
        assert(chooser:GetValue() == "" and not chooser:IsEnabled(), "Choose spell opens an empty list on " .. scope)
        local line = assert(chooser:GetParent().needsLine, "no Spec link on " .. scope)
        assert(line:IsShown() and line.goal and line.goal.key:find(".spell.spec", 1, true), "missing Spec link on " .. scope)
        registry.TrackableAuras[spec] = trackable
        conf.spellIndicators.enabled = false
        ui:RefreshSelection()
        assert(not chooser:IsEnabled(), "Choose spell is live while indicators are off on " .. scope)
        chooser:Click("LeftButton")
        assert(not M.Widgets.IsDropdownOpen(chooser), "disabled Choose spell opened on " .. scope)
        conf.spellIndicators.enabled = true
        ui.currentRows.openDetails["Edit Spell"] = false
        ui:RefreshSelection()
        local tile = RevealSpellRow(scope, "spell.tile.slot.1")._tiles[1]
        -- The homes list the spell's rows in the open Spells section: a pick shows there as the spell the rows edit.
        local function Edits()
            if not groupHomes then return SpellRow("spell.selected.enabled") end
            -- A pick opens the picked spell's rows (the click's Edit Spell reveal); before any pick the chooser already names the first spell.
            return ui.currentRows.openDetails["Edit Spell"] or nil
        end
        assert(not Edits(), "the closed Edit Spell card lists its rows on " .. scope)
        assert(tile and not tile._isAddTile, "no spell tile to select on " .. scope)
        -- A release the grid drops (the end of a drag, a suppressed click) picks no spell, and no click does while the indicators are
        -- off: the card stays closed.
        for _, dropped in ipairs({ "_dragged", "_suppressNextClick" }) do
            tile[dropped] = true
            tile:Click("LeftButton")
            assert(not Edits(), "a dropped release (" .. dropped .. ") opened Edit Spell on " .. scope)
            tile[dropped] = nil
        end
        conf.spellIndicators.enabled = false
        ui:RefreshSelection()
        SpellRow("spell.tile.slot.1")._tiles[1]:Click("LeftButton")
        assert(not Edits(), "a click opened Edit Spell while the indicators are off on " .. scope)
        conf.spellIndicators.enabled = true
        ui:RefreshSelection()
        tile = SpellRow("spell.tile.slot.1")._tiles[1]
        assert(not tile._isAddTile, "the spell tiles left with the switch on " .. scope)
        tile:Click("LeftButton")
        assert(Edits() and SpellRow("spell.selected.enabled"), "selecting a spell tile did not open Edit Spell on " .. scope)
        chooser = assert(SpellRow("spell.selected_aura"))
        assert(chooser:IsEnabled() and chooser:GetValue() ~= "", "Choose spell stayed locked on " .. scope)
        -- The shared hint is the All specs entry's: a list of one spec hides it, a multi-spec list set to All specs shows it (on the
        -- clients whose registry has that entry).
        assert(not SpellRow("spell.note.shared"):IsShown(), "a single-spec list says its entries are shared on " .. scope)
        if M.GroupIndicatorsParts.IsAllSpecsSpellSpec("AllSpecs") then
            local shownSpec = M.GetPersistentMenuStateTable("gfSpellMultiSpecSelection")
            local was = shownSpec[scope]
            conf.spellIndicators.spec, shownSpec[scope] = "multi", "AllSpecs"
            ui:RefreshSelection()
            assert(SpellRow("spell.note.shared"):IsShown(), "the All specs entry of a multi-spec list lacks the shared hint on " .. scope)
            shownSpec[scope] = was
        end
        conf.spellIndicators = own
        ui:RefreshSelection()
        for _, twin in ipairs(twins) do
            -- A global search hit still does what the row did: it opens the lane's part.
            local lane = assert(LANE_PART[twin.control:match("group%-workspace%.(.+)$"):gsub("^lane%.", "")], twin.control)
            assert(M.EditorPilot.RevealResult(twin.page, { controlId = twin.control, settingKey = twin.savedKey }), twin.control)
            assert(ui.inspectedKey == lane, "a search hit on " .. twin.control .. " opened " .. tostring(ui.inspectedKey))
            assert(ui:SelectPart("Spell indicators", false))
        end
        -- The editor's own search finds the row and shows it again while it is the reveal target.
        ui.search:SetText("container")
        World.FireScript(ui.search, "OnTextChanged", true)
        local at
        for index, hit in ipairs(ui.matches) do if hit.setting == twins[1] then at = index end end
        assert(at, "the editor search lost the Container row on " .. scope)
        ui.cursor = at
        World.FireScript(ui.search, "OnEnterPressed")
        local listed
        for _, entry in ipairs(ui.entries) do if entry.setting == twins[1] then listed = true end end
        assert(ui.inspectedKey == "Spell indicators" and listed, "the Container hit did not reveal its row on " .. scope)
        -- The homes list the revealed twin in the first section its rule names, under the tab strip.
        assert(not ui.basicButton:IsShown() and (groupHomes or ui.entries[1].setting == twins[1] and ui.entries[2].heading == "Choose Spells"),
            "the revealed Container row split the editor or left its cards on " .. scope)
        ui.search:SetText("")
        World.FireScript(ui.search, "OnTextChanged", true)
        assert(ui:SelectPart("Whole group", false))
    end
end
-- The gate checks of one repaint share one spell state (each row's check used to build it again): a repaint reads it once, in the
-- full list and in Basics, and the next repaint after a write that changes it (spell indicators off) greys the rows again.
do
    local P = M.GroupIndicatorsParts
    local read, reads = P.SpellIndicators, 0
    Scope("party")
    P.SpellIndicators = function(...) reads = reads + 1 return read(...) end
    read("party").enabled = true
    for _, mode in ipairs({ "all", "basics" }) do
        assert(ui:SelectPart("Spell indicators", true, nil, mode))
        ui:RefreshSelection()
        reads = 0
        ui:RefreshSelection()
        assert(reads == 1, "a Spell indicators repaint read the spell state " .. reads .. " times in " .. mode)
    end
    assert(ui:SelectPart("Spell indicators", true, nil, "all"))
    local cooldown
    for _, row in ipairs(ui.partByKey["Spell indicators"].settings) do
        if row.control:find("spell.style.showcooldowntext", 1, true) then cooldown = row end
    end
    assert(cooldown and ui:Reveal("party", "Spell indicators", cooldown), "the cooldown text row did not reveal")
    assert(ui.unitEditorWidgets[cooldown.key]._msuf2AppliedEnabled == true, "the cooldown text row is not enabled")
    read("party").enabled = false
    ui:RefreshSelection()
    assert(ui.unitEditorWidgets[cooldown.key]._msuf2AppliedEnabled == false, "the cooldown text row stayed enabled with the indicators off")
    read("party").enabled = true
    P.SpellIndicators = read
    ui:RefreshSelection()
    assert(ui:SelectPart("Whole group", false))
end
-- No title of any group part is cut, in any group scope. A dropdown, segment or text input title had no width of its own and kept the
-- width of the text it had before the menu font applied, which cut "Spec" to "Spe" in the client (menu_editor_unit_rows.lua holds the
-- contract). The rows are built by the editor's row factory, so one check covers every part of every scope.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local checked = 0
    for _, scope in ipairs(scopes) do
        Scope(scope)
        for _, part in ipairs(ui.parts) do
            assert(ui:SelectPart(part.key, true, nil, "all") ~= false, scope .. " lost " .. part.key)
            checked = checked + Rows.AssertTitlesFit(w, ui, scope .. " on " .. part.key)
        end
        assert(ui:SelectPart("Whole group", false))
    end
    assert(checked > 0, "the group editor built no titled row")
end
-- A preview spell handle picks its spell without a control write (no repaint of the rows): the gates, and the write guard that
-- follows them, must follow the new spell. Spell A shows a bar with a timer, spell B an icon: the Timer X row is B's to refuse.
do
    local P, conf = M.GroupIndicatorsParts, db.gf_party
    local registry, keys = P.GF().SpellIndicators, {}
    for key, info in pairs(registry.SpecInfo) do
        if not info.customOnly and #(registry.TrackableAuras[key] or {}) > 1 then keys[#keys + 1] = key end
    end
    table.sort(keys)
    local specKey = registry.SpecInfo.HolyPaladin and "HolyPaladin" or assert(keys[1], "no spell spec with two spells")
    local saved, savedEnabled = conf.spellIndicators, conf.enabled
    conf.enabled, conf.spellIndicators = true, { enabled = true, spec = specKey, specs = {} }
    Scope("party")
    P.EnsureSpellDefaults("party", specKey)
    local values = P.SpellAuraValues("party")
    local A, B = values[1].value, values[2].value
    local function Shape(aura, placed)
        P.SetCurrentSpellAura("party", aura)
        local spell = assert(P.CurrentSpellConfig("party", true))
        spell.placed = placed
        P.PlacedDefaults(spell.placed)
        return spell
    end
    Shape(A, { type = "bar", barShowTimer = true })
    local spellB = Shape(B, { type = "icon" })
    P.SetCurrentSpellAura("party", A)
    assert(ui:SelectPart("Spell indicators", true, nil, "all"))
    ui:RefreshSelection()
    local timerX, sizeRow
    for _, row in ipairs(ui.partByKey["Spell indicators"].settings) do
        if row.control:find("bartimerx", 1, true) then timerX = row end
        if row.control:find("spell.placed.size", 1, true) then sizeRow = row end
    end
    assert(timerX and ui:Reveal("party", "Spell indicators", timerX), "the Timer X row did not reveal")
    local widget = ui.unitEditorWidgets[timerX.key]
    assert(widget._msuf2AppliedEnabled == true, "Timer X is not enabled for the spell with a bar timer")
    M.GroupPreviewHandleStorage.SelectSpellAura(M, "party", conf.spellIndicators, specKey, B)
    assert(P.CurrentSpellAura("party") == B)
    widget._msuf2CommandAction.set(37)
    assert(spellB.placed.barTimerX ~= 37, "Timer X was written into the icon spell the handle picked (the gate was the old spell's)")
    -- A search can inspect the same aura name in another spec without changing the configured spec.
    if client == "Mainline" then
        local si, box = conf.spellIndicators, ui.groupBox
        local own, other, aura = "ShadowPriest", "HolyPriest", "PowerInfusion"
        local inspect, preview = M.gfSpellInspectSpec, M.gfPreviewAllSpecSpellIcons
        -- The preview hint rechecks menu state on a pick. Keep the editor's persistent selection tables attached.
        local selection = M.GetPersistentMenuStateTable("gfSpellIndicatorSelection")
        local multi = M.GetPersistentMenuStateTable("gfSpellMultiSpecSelection")
        local savedSelection, savedMulti = fields.CopySnapshot(selection), multi.party
        si.spec = own
        M.gfSpellInspectSpec, M.gfPreviewAllSpecSpellIcons = { party = other }, { party = true }
        Shape(aura, { type = "bar", barShowTimer = true })
        ui:RefreshSelection()
        assert(ui:Reveal("party", "Spell indicators", timerX, true))
        local timer = ui.unitEditorWidgets[timerX.key]
        assert(P.EffectiveSpellSpec("party") == other and timer._msuf2AppliedEnabled == true)
        M.GroupPreviewHandleStorage.SelectSpellAura(M, "party", si, own, aura)
        assert(P.EffectiveSpellSpec("party") == own and P.CurrentSpellAura("party") == aura)
        timer._msuf2CommandAction.set(37)
        assert(P.PlacedConfig("party", false).barTimerX ~= 37, "the search spell's timer gate allowed a write to the same-name icon")

        -- Display as None keeps Holy's glow but suppresses its default icon. Picking Shadow's icon must unlock Size.
        si.specs[other][aura].placed = false
        M.gfSpellInspectSpec.party = other
        P.SetCurrentSpellAura("party", aura, other)
        local function CheckSizePick(spec, picked)
            ui:RefreshSelection()
            assert(sizeRow and ui:Reveal("party", "Spell indicators", sizeRow, true))
            local size = ui.unitEditorWidgets[sizeRow.key]
            assert(size._msuf2AppliedEnabled == false, "Size was enabled for a frame effect")
            local revision = ui.controlRevision
            assert(ui:SelectPart("Health", false))
            local handle
            for index, item in ipairs(core.GF.CompileSpellIndicators(conf, "party").items) do
                if item.specKey == spec and item.auraName == picked and item.placed and item.placed.type == "icon" then
                    handle = box:EnsureSpellIndicatorHandle(item, index)
                    break
                end
            end
            assert(handle and M.PreviewSelectionBar.SelectHandle(box, handle, "click"))
            assert(M.gfSpellIndicatorSelection == selection and M.gfSpellMultiSpecSelection == multi, "preview click rebound the spell selection")
            assert(ui.inspectedKey == "Spell indicators" and P.EffectiveSpellSpec("party") == spec and P.CurrentSpellAura("party") == picked)
            -- Bring the virtualized row into view and deliver its native OnShow without a control refresh.
            assert(ui:Reveal("party", "Spell indicators", sizeRow, true) and ui.controlRevision == revision)
            World.FireScript(size:GetParent(), "OnShow")
            assert(size._msuf2AppliedEnabled == true, "Size stayed locked after picking " .. spec .. "/" .. picked)
        end
        CheckSizePick(own, aura)

        -- Returning to Holy restores Power Infusion, but the scope still remembers Discipline's last choice.
        local prayer = "PrayerOfMending"
        si.spec, si.multiSpecs = "multi", { [other] = true }
        local choose = P.SpellCommands().multiSpec.set
        choose("DisciplinePriest")
        P.SetCurrentSpellAura("party", prayer)
        choose(other)
        assert(P.EffectiveSpellSpec("party") == other and P.CurrentSpellAura("party") == aura)
        assert(M.gfSpellIndicatorSelection.party == prayer, "the scope no longer holds the previous spec's pick")
        CheckSizePick(other, prayer)
        multi.party = savedMulti
        for key in pairs(selection) do selection[key] = nil end
        for key, value in pairs(savedSelection) do selection[key] = value end
        M.gfSpellInspectSpec, M.gfPreviewAllSpecSpellIcons = inspect, preview
        si.spec = specKey
    end
    P.SetCurrentSpellAura("party", A)
    conf.enabled, conf.spellIndicators = savedEnabled, saved
    ui:RefreshSelection()
    assert(ui:SelectPart("Whole group", false))
end
Scope(scopes[#scopes])

local pane = assert(ui.priorityTools)
World.FireVisibilityScripts(pane)
assert(pane:IsVisible() and pane.binding:IsVisible() and pane.pins.rows[1].name:GetText() == "Alpha-Realm")
-- UX12 D2: the Priority panel has no Edit Mode button of its own any more.
for _, child in ipairs({ pane:GetChildren() }) do
    assert(not (child.GetText and child:GetText() == M.Tr("Open Edit Mode")), "the Priority panel still offers Open Edit Mode")
end
-- The panel's hints stay within 80 characters.
local function Longest(frame)
    local longest = 0
    for _, region in ipairs({ frame:GetRegions() }) do
        local text = region.GetText and region:GetText()
        if type(text) == "string" and #text > longest then longest = #text end
    end
    for _, child in ipairs({ frame:GetChildren() }) do longest = math.max(longest, Longest(child)) end
    return longest
end
assert(Longest(pane) <= 80, "a Priority panel hint outgrew 80 characters: " .. Longest(pane))
Click(pane.pins.rows[1].down)
w:RunTimers()
assert(pins[1].name == "Bravo-Realm" and pane.pins.rows[1].name:GetText() == "Bravo-Realm")
assert(global.char.OtherCharacter.priorityFrames.pins[1].name == "Separate-Realm")
Click(pane.binding)
assert(pane.binding:GetText() == M.Tr("Press a key..."))
Scope("party")
assert(not pane:IsVisible())
-- WoW dispatches a child's visibility scripts when its parent is hidden.
World.FireScript(pane.binding, "OnHide")
Scope("priority")
assert(pane.binding:GetText() ~= M.Tr("Press a key..."), "hidden binding capture stayed active")
Scope("party")
local box = ui.groupBox
box:SetSize(420, 540)
World.FireScript(box, "OnSizeChanged", 420, 540)
assert(not box._msuf2LayersButton and not box._layers and not box._hint:IsVisible())
assert(box._zoomInButton:IsVisible() and box._msuf2SelectionBar:IsVisible())
assert(not box._zoomBar:IsVisible() and not box._previewRoleButton:IsVisible() and box._previewAnimationButton:IsVisible(),
    "the compact group editor must keep only Animate from the old preview toolbar")
assert(box._msuf2SelectionBar.openButton == nil and box._msuf2ElementPicker == nil,
    "the group editor kept Open settings or the element picker")
local offsets = box._msuf2SelectionBar
assert(not offsets.editX._msuf2PrepareExactSearchTarget and not offsets.editY._msuf2PrepareExactSearchTarget,
    "editor offsets must follow the selected handle on every tab")
Scope("raid")
assert(ui:SelectPart("Name", true))
local selected = assert(box._selectedHandle, "missing raid name handle")
assert(selected._cfgTextKind == "name")
local partyX = db.gf_party.nameOffsetX
local portraitX = db.gf_party.portraitOffsetX
local targetX = (tonumber(db.gf_raid.nameOffsetX) or 0) + 7
World.FireScript(offsets.editX, "OnEditFocusGained")
offsets.editX:SetText(tostring(targetX))
World.FireScript(offsets.editX, "OnEnterPressed")
assert(db.gf_raid.nameOffsetX == targetX and db.gf_party.nameOffsetX == partyX and db.gf_party.portraitOffsetX == portraitX,
    "editor X field changed a different owner or handle")
Scope("party")
assert(ui:SelectPart("Name", true))
World.FireScript(offsets.editX, "OnEditFocusGained")
offsets.editX:SetText(tostring(targetX + 15))
Scope("raid")
assert(ui:SelectPart("Name", true))
World.FireScript(offsets.editX, "OnEditFocusLost")
assert(db.gf_raid.nameOffsetX == targetX and db.gf_party.nameOffsetX == partyX, "pending Party X wrote into Raid")
assert(tonumber(offsets.editX:GetText()) == targetX, "old edit still displayed on the new tab")
Scope("party")
do
    local conf = db.gf_party
    local show, left, center, right = conf.showHPText, conf.textLeft, conf.textCenter, conf.textRight
    conf.showHPText, conf.textLeft, conf.textCenter, conf.textRight = true, "NONE", "NONE", "CURRENT"
    local function CheckValueRows(percent)
        assert(ui:SelectPart("Health text", false))
        -- The homes keep each position in a section of its own: all of them opened.
        if groupHomes then
            World.OpenSections(ui)
            -- Tall enough that every row is painted (a row out of view writes nothing).
            ui.inspectorPanel:SetSize(380, 2400)
            ui:Layout()
        end
        local count = 0
        for _, entry in ipairs(ui.entries) do
            local row = entry.setting
            if row and row.control:match("%.slot%.size$") then
                local slider = assert(ui.unitEditorWidgets[row.key])
                assert(slider:IsEnabled() == (row.textSlot == "right"), "inactive group font size " .. row.textSlot)
                count = count + 1
            elseif row and row.savedKey == "gf_party.healthTextDecimals" then
                assert(ui.unitEditorWidgets[row.key]:IsEnabled() == percent, "group decimals without percentage")
                count = count + 1
            end
        end
        assert(count == 4, "incomplete group text controls")
    end
    CheckValueRows(false)
    for _, entry in ipairs(ui.entries) do
        local row = entry.setting
        if row and row.textSlot == "right" and row.control:match("%.slot%.mode$") then
            ui.unitEditorWidgets[row.key]._msuf2CommandAction.set("PERCENT")
            break
        end
    end
    w:RunTimers()
    assert(conf.textRight == "PERCENT")
    CheckValueRows(true)
    conf.showHPText, conf.textLeft, conf.textCenter, conf.textRight = show, left, center, right
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
end
-- The homes list a slot's section beside the others: a column tall enough paints every row of it.
if groupHomes then
    ui.inspectorPanel:SetSize(380, 2400)
    ui:Layout()
end
for _, kind in ipairs({ "hp", "power" }) do
    for _, slot in ipairs({ "Left", "Center", "Right" }) do
        local handle = assert(box._textHandles[kind .. slot])
        assert(M.EditorPreview.Open(box, handle, "click"))
        local row = ui.inspectedSetting
        assert(row and row.savedKey == "gf_party." .. kind .. "Text" .. slot .. "FontSize", "wrong group slot " .. kind .. slot)
        local first, partner
        if groupHomes then
            -- The homes open the slot's own section (its heading names the slot): the row and its value dropdown are its rows.
            local heading, rows = nil, {}
            for _, entry in ipairs(ui.entries) do
                if entry.heading then
                    if first then break end
                    heading, rows = entry, {}
                elseif entry.setting then
                    rows[#rows + 1] = entry.setting
                    first = first or entry.setting == row and row or nil
                end
            end
            assert(first and heading and heading.expanded and heading.label == slot, "group slot not in its open section " .. slot)
            for _, s in ipairs(rows) do if s.textSlot == row.textSlot and s.control:match("%.slot%.mode$") then partner = s end end
        else
            for _, entry in ipairs(ui.entries) do if entry.setting then first = entry.setting break end end
            assert(first == row and ui.partTitle:GetText():find(M.Tr(slot), 1, true), "group slot not first or missing from title")
            for i, entry in ipairs(ui.entries) do
                if entry.setting == row then partner = ui.entries[i + 1] and ui.entries[i + 1].setting break end
            end
        end
        assert(partner and partner.textSlot == row.textSlot and partner.control:match("%.slot%.mode$"),
            "the selected preview text lost its matching value dropdown")
        local dropdown = assert(ui.unitEditorWidgets[partner.key])
        assert(dropdown._msuf2Title:GetText() == partner.label and partner.label:find(M.Tr(slot), 1, true),
            "slot title was lost when the dropdown painted its current value")
        assert(partner.label:find(M.Tr("None"), 1, true), "missing choice to clear just this slot")
        local hit = assert(M.EditorShellPanels.List.ShowPart(ui, ui.partByKey[ui.inspectedKey]))
        if groupHomes then
            -- A home row is the text's home with its switch (as in the unit editor); its sections name the positions it turns on.
            assert(hit.presence and hit.presence:IsShown(), "the text home row has no switch")
            local named = {}
            for _, section in ipairs(ui.homes.byKey[ui.homeKey].sections) do named[section.label] = true end
            assert(named[M.Tr("Left")] and named[M.Tr("Center")] and named[M.Tr("Right")], "text master must identify all positions")
        else
            assert(hit.presence and hit.presence.allText and hit.presence.allText:IsShown()
                and hit.presence.allText:GetText() == M.Tr("All"), "text master must identify all positions")
        end
        if groupHomes then
            -- The homes list no Opacity row: the bar's opacity is a section of the Health bar home.
            local alpha
            for _, s in ipairs(ui.partByKey.Opacity.settings) do if s.savedKey == "gf_party.hpBarAlpha" then alpha = s end end
            local section = alpha and M.UnitEditorHomes.SectionOf(ui.homes, ui.partByKey.Opacity, alpha)
            assert(section and section.id == "Health bar//Opacity", "bar opacity is not in the Health bar home's Opacity section")
        else
            local direct = 0
            for _, item in ipairs(ui.listEntries) do
                if item.heading then break end
                if item.part == ui.partByKey.Opacity then direct = direct + 1 end
            end
            assert(direct == 1, "bar opacity needs one direct row outside the folds")
        end
        assert(row.label:find(M.Tr("Font size"), 1, true), "ambiguous size label")
        if slot == "Right" then
            local left = box._textHandles[kind .. "Left"]
            left:Show()
            handle:Show()
            assert(M.PreviewSelectionBar.SelectHandle(box, left))
            assert(ui:Reveal("party", ui.inspectedKey, row) and box._selectedHandle == handle, "search marked the wrong group slot")
        end
    end
end
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
-- Group movement still edits the glyph under the pointer. The rendered rect can differ from raw frame coordinates.
do
    local conf, group = db.gf_party, box._textHandles.hpGroup
    M.GroupPreviewSelection.Helpers.SetTextMoveTogether("party", "hp", true)
    local reverse, mouse = conf.hpTextReverse, w.env.GetCursorPosition
    local show, leftMode, rightMode = conf.showHPText, conf.textLeft, conf.textRight
    conf.showHPText, conf.textLeft, conf.textRight = true, "CURRENT", "PERCENT"
    for _, mirrored in ipairs({ false, true }) do
        conf.hpTextReverse = mirrored
        core.GF.InvalidateCompiledSpecs()
        box:Refresh("SETTINGS")
        local right = box._mock._hpRightFS
        local slot = mirrored and "left" or "right"
        assert(group._slotRegions[mirrored and 1 or 3] == right)
        local oldRect, oldWidth, oldVisible, oldScale = right.GetScaledRect, right.GetStringWidth, right.IsVisible, right.GetEffectiveScale
        right.GetEffectiveScale = function() return 1 end
        right.GetScaledRect = function() return 12500, 24600, 30, 10 end
        right.GetStringWidth = function() return 30 end
        right.IsVisible = function() return true end
        w.env.GetCursorPosition = function() return 12515, 24605 end
        World.FireScript(group, "OnMouseDown", "LeftButton")
        World.FireScript(group, "OnMouseUp", "LeftButton")
        assert(ui.inspectedSetting and ui.inspectedSetting.textSlot == slot and box._selectedHandle == group,
            "grouped click lost glyph or moved a single slot")
        w.env.GetCursorPosition = function() return 9010, 9020 end
        assert(M.EditorPreview.Open(box, group, "click") and not ui.inspectedSetting and ui.inspectedKey == "Health text",
            "empty space chose a text slot")
        right.GetScaledRect, right.GetStringWidth, right.IsVisible, right.GetEffectiveScale = oldRect, oldWidth, oldVisible, oldScale
    end
    assert(ui:SelectPart("Health") and not (box._selectedHandle and box._selectedHandle._cfgTextKind),
        "the health bar selected a health text")
    conf.hpTextReverse, w.env.GetCursorPosition = reverse, mouse
    conf.showHPText, conf.textLeft, conf.textRight = show, leftMode, rightMode
    core.GF.InvalidateCompiledSpecs()
    box:Refresh("SETTINGS")
end
-- The portrait offsets are the bar's X/Y fields: no row while the portrait handle can move, the tool row back while it cannot.
do
    local conf, adapter, part = db.gf_party, ui.mod.adapter, assert(ui.partByKey.Portrait)
    local saved = { conf.enabled, conf.portraitMode, conf.portraitPlacement, conf.portraitOverlayAlign }
    local function Portrait(enabled, mode, placement, align)
        conf.enabled, conf.portraitMode, conf.portraitPlacement, conf.portraitOverlayAlign = enabled, mode, placement, align
        core.GF.InvalidateConfCache()
        core.GF.InvalidateCompiledSpecs("party")
        box:Refresh("SETTINGS")
        ui:RefreshSelection()
    end
    local rows, focused = {}, nil
    for _, s in ipairs(part.settings) do
        if s.savedKey == "gf_party.portraitOffsetX" or s.savedKey == "gf_party.portraitOffsetY" then rows[s.savedKey:sub(-1)] = s end
    end
    assert(rows.X and rows.Y, "the Portrait part lost its offset rows")
    for _, axis in ipairs({ "X", "Y" }) do offsets["edit" .. axis].SetFocus = function(self) focused = self end end
    Portrait(true, "LEFT", "ATTACHED")
    local handle = assert(box._handles.portrait)
    assert(handle:IsShown() and not handle._locked, "fixture: the attached party portrait has no movable handle")
    for axis, row in pairs(rows) do
        focused = nil
        assert(adapter.PreviewField(ui, part, row) == handle, "portrait " .. axis .. " offset did not resolve to its handle")
        assert(M.EditorPilot.RevealResult(row.page, { controlId = row.control, settingKey = row.savedKey }))
        assert(ui.inspectedKey == "Portrait" and box._selectedHandle == handle and focused == offsets["edit" .. axis],
            "a search hit on the portrait " .. axis .. " offset did not select the handle and its bar field")
        local widget = ui.currentRows.widgets[row.key]
        assert(not (widget and ui.currentRows.visible[widget]), "portrait " .. axis .. " offset kept a row beside the bar field")
    end
    -- Locked (a portrait that fills the bar) or not drawn (turned off): the tool row is the editor again.
    for _, state in ipairs({ { "LEFT", "OVERLAY", "FULL" }, { "OFF", "ATTACHED" } }) do
        Portrait(true, unpack(state))
        for axis, row in pairs(rows) do
            assert(not adapter.PreviewField(ui, part, row), "portrait " .. axis .. " offset resolved to a handle that cannot move")
            assert(ui:Reveal("party", "Portrait", row))
            local widget = ui.unitEditorWidgets[row.key]
            assert(widget and widget:IsVisible() and widget._msuf2EditorTool,
                "portrait " .. axis .. " offset lost its editor (" .. state[1] .. "/" .. tostring(state[3]) .. ")")
        end
    end
    for _, axis in ipairs({ "X", "Y" }) do offsets["edit" .. axis].SetFocus = nil end
    Portrait(unpack(saved, 1, 4))
end
-- The member frame size is the bar's W/H (UX12 C8-15): no Width/Height row while the frame is on, the row back with its reason
-- while the frame is off. Row, bar and Edit Mode take one set of bounds: Edit Mode's GroupPopup.ClampWidth/ClampHeight.
do
    local conf, adapter, part = db.gf_party, ui.mod.adapter, assert(ui.partByKey["Member frame"])
    local saved = { conf.enabled, conf.width, conf.height }
    local bounds, rows, focused = { W = { 40, 400 }, H = { 16, 200 } }, {}, nil
    for _, s in ipairs(part.settings) do
        if s.savedKey == "gf_party.width" then rows.W = s elseif s.savedKey == "gf_party.height" then rows.H = s end
    end
    assert(rows.W and rows.H, "the Member frame part lost its size rows")
    local function Frame(enabled)
        conf.enabled = enabled
        core.GF.InvalidateConfCache()
        box:Refresh("SETTINGS")
        ui:RefreshSelection()
    end
    for _, axis in ipairs({ "W", "H" }) do offsets["edit" .. axis].SetFocus = function(self) focused = self end end
    Frame(true)
    for axis, row in pairs(rows) do
        focused = nil
        assert(adapter.PreviewField(ui, part, row), "the member frame " .. axis .. " has no bar field")
        assert(M.EditorPilot.RevealResult(row.page, { controlId = row.control, settingKey = row.savedKey }))
        local edit = offsets["edit" .. axis]
        assert(ui.inspectedKey == "Member frame" and not box._selectedHandle and focused == edit,
            "a search hit on the member frame " .. axis .. " did not land on its bar field")
        local widget = ui.currentRows.widgets[row.key]
        assert(not (widget and ui.currentRows.visible[widget]), "the member frame " .. axis .. " kept a slider beside the bar field")
        for _, case in ipairs({ { "999", bounds[axis][2] }, { "1", bounds[axis][1] } }) do
            World.FireScript(edit, "OnEditFocusGained")
            edit:SetText(case[1])
            World.FireScript(edit, "OnEnterPressed")
            local value = conf[axis == "W" and "width" or "height"]
            assert(value == case[2], ("the bar's %s took %s for %s, Edit Mode takes %d"):format(axis, tostring(value), case[1], case[2]))
        end
    end
    conf.width, conf.height = saved[2], saved[3]
    Frame(false)
    for axis, row in pairs(rows) do
        assert(not adapter.PreviewField(ui, part, row), "the bar took the size of a frame that is off")
        assert(ui:Reveal("party", part.key, row))
        local widget = ui.unitEditorWidgets[row.key]
        assert(widget and widget:IsVisible() and widget._msuf2CommandAction.kind == "slider",
            "the member frame " .. axis .. " row did not come back while the frame is off")
        local low, high = widget:GetMinMaxValues()
        assert(low == bounds[axis][1] and high == bounds[axis][2],
            ("the %s row runs %s..%s, Edit Mode and the bar %d..%d"):format(axis, tostring(low), tostring(high), bounds[axis][1],
                bounds[axis][2]))
    end
    for _, axis in ipairs({ "W", "H" }) do offsets["edit" .. axis].SetFocus = nil end
    Frame(saved[1])
end
-- UX12 C8-12: WoW Classic keeps 3D portraits in every fight, so the instanced-combat switch is no row there (it could never work).
do
    local found = false
    for _, s in ipairs(assert(ui.partByKey.Portrait).settings) do
        found = found or s.control == "menu2.gf_layout.group.portrait.portraitmodelinstancecombat"
    end
    assert(found == (core.Client.IsRetail == true), client .. ": Keep 3D in instanced combat shown=" .. tostring(found))
end
local marker = assert(box._handles.status_roleIcon)
assert(M.EditorPreview.Open(box, marker, "contract") and ui.inspectedKey == marker._statusSpec.text)
if marker:IsVisible() and marker._msufPlaced ~= false then
    assert(ui:SelectPart(marker._statusSpec.text, true) and box._selectedHandle == marker, "wrong marker in native preview")
end
-- Switch a second owner's feature directly from the list while Raid's controls are on screen.
do
    assert(db.gf_raid.petsEnabled and not db.gf_party.petsEnabled)
    assert(ui:SetScope("pets") and ui:SelectPart("raid"))
    -- Raid's group is open (picked); Party's is whatever the pets list started with: the player opens it.
    M.EditorShellPanels.List.OpenGroup(ui, ui.partByKey.party)
    M.EditorShellPanels.List.Layout(ui.elementPanel)
    ui.listScroll:SetVerticalScroll(0)
    World.FireScript(ui.listScroll, "OnVerticalScroll", 0)
    local function PartySwitch()
        -- An editor opened on its homes builds no pinned row (a homes list has none): the pets list then has none either.
        if ui.pinned and ui.pinned:IsVisible() and ui.pinned.hit.part == ui.partByKey.party then return assert(ui.pinned.presence) end
        for _, row in ipairs(ui.listRows) do
            if row:IsVisible() and row.hit.part == ui.partByKey.party and not row.hit.setting then return assert(row.presence) end
        end
        error("Party pet switch missing from the sidebar")
    end
    local function PartyWidth()
        for _, row in ipairs(ui.entries) do
            if row.setting and row.setting.savedKey == "gf_party.petsWidth" then return assert(ui.unitEditorWidgets[row.setting.key]) end
        end
        error("Party pet width missing from Basics")
    end
    local raidWidth, partyWidth = db.gf_raid.petsWidth, db.gf_party.petsWidth
    PartySwitch():Click("LeftButton")
    assert(ui.inspectedKey == "party" and db.gf_party.petsEnabled and db.gf_raid.petsEnabled)
    local slider = PartyWidth()
    assert(slider:IsVisible() and slider:IsEnabled(), "sidebar enable did not immediately unlock Party pet width")
    World.FireScript(slider, "OnValueChanged", partyWidth + 3)
    assert(db.gf_party.petsWidth == partyWidth + 3 and Sample(ui):GetWidth() == partyWidth + 3)
    assert(db.gf_raid.petsWidth == raidWidth, "Party pet settings leaked into Raid")
    PartySwitch():Click("LeftButton")
    assert(not db.gf_party.petsEnabled and db.gf_raid.petsEnabled and not PartyWidth():IsEnabled(),
        "sidebar disable did not immediately lock Party pet width")
end
for _, tab in ipairs(companionTabs) do
    assert(ui:SetScope(tab))
    local lastSlider, lastValue, lastOwner
    for _, owner in ipairs(scopes) do
        if owner ~= "priority" then
            assert(ui:SelectPart(owner))
            local part, conf = ui.partByKey[owner], db["gf_" .. owner]
            assert(ui:Reveal(tab, owner, part.presence))
            local check = assert(ui.unitEditorWidgets[part.presence.key])
            local other = owner == "party" and db.gf_raid or db.gf_party
            local otherEnabled, otherWidth = other[tab .. "Enabled"], other[tab .. "Width"]
            if not conf[tab .. "Enabled"] then Click(check) end
            assert(conf[tab .. "Enabled"] and other[tab .. "Enabled"] == otherEnabled)
            if lastSlider then
                World.FireScript(lastSlider, "OnValueChanged", 192)
                assert(db["gf_" .. lastOwner][tab .. "Width"] == lastValue, "hidden companion owner accepted a write")
            end
            local field = tab .. "Width"
            for _, row in ipairs(part.settings) do
                if row.savedKey == "gf_" .. owner .. "." .. field then
                    assert(M.GroupEditor.ResolveCompanion(owner, row.page, { controlId = row.control, settingKey = row.savedKey }) == tab)
                    assert(M.EditorPilot.RevealResult(row.page, { controlId = row.control, settingKey = row.savedKey }))
                    assert(ui.scope == tab and ui.inspectedKey == owner)
                    local slider = assert(ui.unitEditorWidgets[row.key])
                    local value = conf[field] + 1
                    assert(slider:IsVisible() and slider:IsEnabled(), "unavailable native " .. row.savedKey .. " visible=" .. tostring(slider:IsVisible()))
                    World.FireScript(slider, "OnValueChanged", value)
                    w:RunTimers()
                    assert(conf[field] == value and other[field] == otherWidth, "wrong companion write destination")
                    assert(Sample(ui):GetWidth() == value, "sample did not follow edited companion")
                    lastSlider, lastValue, lastOwner = slider, value, owner
                    break
                end
            end
            assert(lastOwner == owner)
        end
    end
end
-- Group appearance writes use the selected saved scope. A Priority overlay inherits every
-- unset channel from its current layout, even when a group member shares its unit token.
local function AppearanceField(scope, partKey, field)
    assert(ui:SetScope(scope))
    local part = assert(ui.partByKey[partKey])
    for _, row in ipairs(part.settings) do
        if row.savedKey == "gf_" .. scope .. "." .. field then
            assert(M.EditorPilot.RevealResult(row.page, { controlId = row.control, settingKey = row.savedKey }))
            -- A color the part's palette sets has no row (EditorRows.InPalette): the reveal ends on the palette, which writes it.
            if ui.homes and row.color then
                local dots = assert(ui.colorDots[row], row.savedKey)
                assert(ui.scope == scope and ui.inspectedKey == partKey and dots:IsVisible() and dots:IsEnabled(), row.savedKey)
                assert(not (ui.unitEditorWidgets[row.key] and ui.unitEditorWidgets[row.key]:IsVisible()), row.savedKey)
                local _, _, target = dots.dots.own.targets(row)
                assert(target and target.isEnabled() and target.label == row.label, row.savedKey)
                return { get = target.getRGB, set = function(...) target.setRGB(...) ui:RefreshSelection() end }
            end
            local offered = ui.inPalette and ui.inPalette[row]
            if offered then
                assert(ui.scope == scope and ui.inspectedKey == partKey and ui.headerPalette:IsVisible(), row.savedKey)
                -- The picker's commit has the editor read again (W.OpenContextColors), as the row's own write did.
                return { get = offered.get, set = function(...) offered.set(...) ui:RefreshSelection() end }
            end
            local widget = assert(ui.unitEditorWidgets[row.key])
            assert(ui.scope == scope and ui.inspectedKey == partKey and widget:IsVisible() and widget:IsEnabled(), row.savedKey)
            assert(not widget._msuf2EditorTool, row.savedKey)
            return widget._msuf2CommandAction, widget
        end
    end
    error(scope .. " missing appearance field " .. field)
end
do
    local old = fields.CopySnapshot(db)
    for _, scope in ipairs(scopes) do
        assert(ui:SetScope(scope))
        assert(ui:SelectPart("Textures") and ui:SelectPart("Frame Outline"))
    end
    assert(fields.Equal(db, old), "browsing appearance materialized an override")
    local inherit = AppearanceField("priority", "Textures", "barTexture").get()
    local priority = db.gf_priority
    local fake, member = { _msufGFPriorityFrame = true }, {}
    for _, scope in ipairs(scopes) do
        if scope ~= "priority" then
            local spec = core.GF.GetCompiledSpec(scope, fake, "player")
            local ordinary = core.GF.GetCompiledSpec(scope, member, "player")
            assert(spec.texture == ordinary.texture and spec.border.thickness == ordinary.border.thickness)
            local other = scope == "party" and db.gf_raid or db.gf_party
            local sibling = other.powerBarTexture
            local media = AppearanceField(scope, "Textures", "powerBarTexture")
            media.set("Blizzard")
            w:RunTimers()
            assert(db["gf_" .. scope].powerBarTexture == "Blizzard" and other.powerBarTexture == sibling)
            spec = core.GF.GetCompiledSpec(scope, fake, "player")
            assert(spec.power.texture == core.UF.Shared.ResolveStatusbarTextureKey("Blizzard", "wrong"))
            media.set(inherit)
            w:RunTimers()
            assert(db["gf_" .. scope].powerBarTexture == nil)
        end
    end
    AppearanceField("priority", "Textures", "barTexture").set("Blizzard")
    local thickness, picker = AppearanceField("priority", "Frame Outline", "barOutlineThickness")
    thickness.set(3)
    local positive = core.GF.GetCompiledSpec("party", fake, "player")
    assert(not core.GF.GetCompiledSpec("party", member, "player").border.enabled)
    assert(positive.border.enabled and positive.border.thickness == 3)
    local painted = assert(ui.prioritySample:Refresh())
    assert(painted._msufBorderRuntimeNormal, "positive Priority outline did not reach the rendered sample")
    local sample = ui.prioritySample
    sample:SetSize(500, 300)
    sample:Refresh()
    assert(sample._mockScale and sample._mockScale > 1, "Priority sample stayed tiny")
    picker:Click("LeftButton")
    local function Try(value)
        for _, entry in ipairs(w.world.widgets.frames) do
            if entry._msuf2Owner == picker and entry._msuf2Value == value and entry:IsVisible() then
                World.FireScript(entry, "OnEnter")
                w:RunTimers()
                assert(priority.barOutlineThickness == 3 and core.GF.GetCompiledSpec("party", fake, "player").border.thickness == 3)
                return sample:Refresh()._msufGFSpec.border
            end
        end
        error("missing priority choice " .. tostring(value))
    end
    assert(Try(5).thickness == 5, "priority hover missed the private sample")
    assert(not Try(inherit).enabled, "inherit must drop the priority override")
    M.Widgets.CloseDropdown()
    assert(sample:Refresh()._msufGFSpec.border.thickness == 3, "priority draft stuck after close")
    Click(sample.zoomOneButton)
    assert(sample._mockScale == 1)
    Click(sample.zoomInButton)
    assert(sample._mockScale > 1)
    Click(sample.zoomFitButton)
    assert(not sample._manualZoom and sample._mockScale > 1)
    thickness.set(0)
    assert(not core.GF.GetCompiledSpec("party", fake, "player").border.enabled)
    AppearanceField("priority", "Frame Outline", "barOutlineClassColor").set("OFF")
    AppearanceField("priority", "Frame Outline", "barOutlineColor").set(.2,.3,.4)
    for _, scope in ipairs(scopes) do
        if scope ~= "priority" then
            local spec = core.GF.GetCompiledSpec(scope, fake, "player")
            local base = core.GF.GetCompiledSpec(scope, member, "player")
            assert(spec.border.thickness == 0 and not spec.border.classColor and spec.border.r == .2)
            assert(spec.border.a == base.border.a and spec.border.layer == base.border.layer)
            assert(spec.power.texture == base.power.texture and spec.backgroundTexture == base.backgroundTexture)
            assert(spec.texture == core.UF.Shared.ResolveStatusbarTextureKey("Blizzard", "wrong"))
            assert(spec.health.texture == spec.texture and base.texture ~= spec.texture)
        end
    end
    local preview = assert(ui.prioritySample:Refresh())
    assert(preview._msufGFSpec.border.thickness == 0 and preview._msufGFSpec.border.b == .4)
    -- The homes keep the part's actions in the home's action strip.
    local swatch = assert((ui.homes and ui.homeActionButtons or ui.actionButtons)[1])
    if ui.homes then
        for _, b in ipairs(ui.homeActionButtons) do
            if b:IsVisible() and b.action and b.action.label == "Reset to default" then swatch = b break end
        end
    end
    assert(swatch.action.label == "Reset to default")
    swatch:Click("LeftButton")
    assert(priority.barOutlineColor == nil and priority.barOutlineThickness == 0 and priority.barOutlineClassColor == false)
    local alpha = AppearanceField("priority", "Frame Outline", "barOutlineColorA")
    alpha.set(0)
    assert(priority.barOutlineColorA == 0 and ui.prioritySample:Refresh()._msufGFSpec.border.a == 0)
    alpha.set(inherit)
    assert(priority.barOutlineColorA == nil)
    local width = AppearanceField("priority", "Frame Outline", "barOutlineThickness")
    width.set(inherit)
    assert(priority.barOutlineThickness == nil and priority.barTexture == "Blizzard")
    assert(not core.GF.GetCompiledSpec("party", fake, "player").border.enabled)
    assert(core.GF.GetCompiledSpec("raid", fake, "player").border.enabled)
    assert(M.Undo())
    w:RunTimers()
    assert(w.env.MSUF_DB.gf_priority.barOutlineThickness == 0 and M.Redo())
    w:RunTimers()
    db = w.env.MSUF_DB
    assert(db.gf_priority.barOutlineThickness == nil and db.gf_priority.barOutlineClassColor == false)
end
assert(not db.gf_pets and not db.gf_friendlyBoss)
Scope("raid")
local opacity = assert(ui.partByKey.Opacity)
assert(ui:Reveal("raid", "Opacity", opacity.presence) and db.gf_raid.opacityEnabled == true)
assert(ui.unitEditorWidgets[opacity.presence.key]):Click("LeftButton")
assert(db.gf_raid.opacityEnabled == false and M.Undo())
w:RunTimers()
assert(w.env.MSUF_DB.gf_raid.opacityEnabled == true and M.Redo())
w:RunTimers()
db = w.env.MSUF_DB
assert(db.gf_raid.opacityEnabled == false and db.gf_party.opacityEnabled == true)
db.gf_party.opacityEnabled = nil
assert(M.GroupPage.CopyGroupSettings("party", "raid", { health = true }) and db.gf_raid.opacityEnabled == nil)
db.gf_raid.opacityEnabled = false
assert(M.GroupPage.CopyGroupSettings("raid", "party", { health = true }) and db.gf_party.opacityEnabled == false)
do
    Scope("party")
    local src, dst = db.gf_party, db.gf_raid
    local oldEnabled = dst.enabled
    dst.tier40Position, dst.tier40X = true, 314
    src.tier40Position, src.tier40X = false, 70
    src.targetG, src.groupBorderA, src.debuffStripeAlpha, src.ciAggroColorB = .21, .22, .23, .24
    dst.targetG, dst.groupBorderA, dst.debuffStripeAlpha, dst.ciAggroColorB = .41, .42, .43, .44
    src.gfBarMode, src.healthColorMode, src.gfDarkR = "dark", "DARK", 0.07
    src.bgR, src.barBgColorMode, src.barBgColorOverride = 0.32, "custom", true
    dst.gfBarMode, dst.gfDarkR, dst.barBgColorOverride = nil, 0, nil
    dst.enabled, dst.offsetX, dst.anchorToFrame = false, 77, "player"
    assert(M.GroupPage.CopyGroupSettings("party", "raid", { health = true }))
    assert(dst.gfBarMode == "dark" and dst.healthColorMode == "DARK" and dst.gfDarkR == 0.07, "Missing local health colors")
    assert(dst.barBgColorMode == "custom" and dst.barBgColorOverride and dst.bgR == 0.32, "Missing background tint")
    assert(dst.targetG == .41 and dst.groupBorderA == .42 and dst.debuffStripeAlpha == .43 and dst.ciAggroColorB == .44)
    src.barBgColorOverride, src.gfBarMode, src.width = nil, nil, 127
    dst.width = 93
    assert(M.SyncExternalHistoryState())
    ui.mod.adapter.HeaderAction("party", ui).click(ui.headerAction)
    local popup = assert(ui.copyPopup.GetPopup())
    Click(popup.to)
    w:RunTimers()
    assert(not popup.run:IsEnabled(), "Copy is enabled before choosing a destination")
    for _, card in ipairs(popup.cards) do
        if card:IsShown() and card.scope == "raid" then Click(card) end
    end
    w:RunTimers()
    -- Raid is smaller than Party: it gets the colors on its own; the frame's size and these parts are ticked by hand.
    for _, id in ipairs({ "layout", "status", "dstripe", "features" }) do
        local ticked = false
        for _, chip in ipairs(popup.chips) do
            if chip:IsShown() and chip.chip.id == id then
                if not chip.on then Click(chip) end
                ticked = true
            end
        end
        assert(ticked, "the Copy window offers no " .. id .. " part")
    end
    assert(popup.run:IsEnabled(), "Cannot confirm a selected destination")
    assert(popup:IsShown() and dst.width == 93, "Destination should not already copy")
    Click(popup.run)
    w:RunTimers()
    assert(not popup:IsShown() and dst.width == 127, "Review copied group")
    assert(dst.barBgColorOverride == nil and dst.gfBarMode == nil, "Stale overrides must clear on inherit")
    assert(dst.enabled == false and dst.offsetX == 77 and dst.anchorToFrame == "player", "Copy changed position or enabled state")
    assert(dst.tier40Position and dst.tier40X == 314, "Copy changed tier placement")
    assert(dst.targetG == .21 and dst.groupBorderA == .22 and dst.debuffStripeAlpha == .23 and dst.ciAggroColorB == .24)
    assert(M.Undo())
    w:RunTimers()
    db = w.env.MSUF_DB
    assert(db.gf_raid.width == 93 and db.gf_raid.gfBarMode == "dark" and db.gf_raid.bgR == 0.32, "Undo lost prior colors or dimensions")
    db.gf_raid.enabled = oldEnabled
    core.GF.InvalidateConfCache()
end
-- The Raid Manager switch writes every group: one Undo restores all of them and keeps the change made before it.
do
    local function Control(scope, field)
        for _, part in pairs(ui.partByKey) do
            for _, s in ipairs(part.settings or {}) do
                if s.savedKey == "gf_" .. scope .. "." .. field then
                    assert(ui:Reveal(scope, part.key, s), scope .. " cannot show " .. field)
                    w:RunTimers()
                    return assert(ui.unitEditorWidgets[s.key], field)
                end
            end
        end
        error(scope .. " has no " .. field)
    end
    local function Modes()
        local saved, list = w.env.MSUF_DB, {}
        for _, scope in ipairs({ "party", "raid", "mythicraid" }) do
            list[#list + 1] = saved["gf_" .. scope] and tostring(saved["gf_" .. scope].raidManagerMode)
        end
        return table.concat(list, " ")
    end
    assert(M.SyncExternalHistoryState())
    for _, scope in ipairs(client == "Mainline" and { "raid", "mythicraid", "party" } or { "raid", "party" }) do
        assert(ui:SetScope(scope))
        w:RunTimers()
        local before, text = Modes(), w.env.MSUF_DB["gf_" .. scope].hpTextReverse
        Control(scope, "hpTextReverse"):Click("LeftButton")
        w:RunTimers()
        Control(scope, "raidManagerMode")._msuf2OnValueChanged("HIDDEN")
        w:RunTimers()
        assert(w.env.MSUF_DB["gf_" .. scope].hpTextReverse ~= text and Modes():gsub("HIDDEN ?", "") == "", "the switch missed a group")
        assert(M.Undo())
        w:RunTimers()
        assert(Modes() == before, scope .. ": Undo left the groups' Raid Manager at " .. Modes())
        assert(w.env.MSUF_DB["gf_" .. scope].hpTextReverse ~= text, scope .. ": Undo also took the change before it")
        assert(M.Undo())
        w:RunTimers()
        assert(Modes() == before and w.env.MSUF_DB["gf_" .. scope].hpTextReverse == text)
    end
    db = w.env.MSUF_DB
end
assert(M.SelectPage("home"))
assert(not M.editorGroupScope, "group scope leaked after closing")
assert(#w.world.reported == 0, table.concat(w.world.reported, "\n"))
-- Use the real codec in isolated login graphs. Reload with fresh tables so source
-- and destination cannot appear equal through shared references in the fixture.
do
    local corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
    local state = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
    local function Login(saved)
        local fixture = corpus.NewWorld(root, client, "Portable-Realm")
        corpus.Login(fixture, saved or {})
        return fixture
    end
    local sender = Login()
    local cfg = sender.env.MSUF_DB
    cfg.gf_party.powerBarTexture, cfg.gf_raid.powerBarBgTexture = "Blizzard", "Solid"
    cfg.gf_priority.barOutlineThickness, cfg.gf_priority.barOutlineClassColor, cfg.gf_priority.barOutlineColorA = 0, false, 0
    cfg.gf_priority.barOutlineColor, cfg.gf_priority.powerBarTexture = { .2, .4, .6 }, "Blizzard"
    local encoded = assert(sender.core.PublicGlobals.MSUF_ExportSelectionToString("groupframes"))
    local receiver = Login()
    assert(receiver.core.PublicGlobals.MSUF_ImportFromString(encoded))
    receiver:FireEvent("PLAYER_LOGOUT")
    local saved = { MSUF_GlobalDB=receiver.env.MSUF_GlobalDB, MSUF_DB=receiver.env.MSUF_DB }
    local restored = Login(assert(loadstring("return " .. state.Literal(saved)))()).env.MSUF_DB
    assert(restored.gf_party.powerBarTexture == "Blizzard" and restored.gf_raid.powerBarBgTexture == "Solid")
    local data = restored.gf_priority
    assert(data.barOutlineThickness == 0 and data.barOutlineColorA == 0 and data.barOutlineClassColor == false)
    assert(data.powerBarTexture == "Blizzard" and data.barOutlineColor[3] == .6)
    assert(data.barTexture == nil and data.barOutlineTexture == nil and data.barBackgroundTexture == nil)
end
-- The Status icons home: every row stands under its own indicator's tile (a Role icon's DPS / Healer / Tank switches, Group Number
-- of its own), a tile click puts that indicator in focus (reset and preview follow), and a focus from elsewhere selects its tile.
if groupHomes then
    db.gf_party.enabled = true
    core.GF.InvalidateConfCache()
    assert(ui:SetScope("party") and M.UnitEditorHomes.Open(ui, "Status icons"))
    ui.inspectorPanel:SetSize(390, 2400)
    ui:RefreshSelection()
    w:RunTimers()
    local holder
    for _, widget in pairs(ui.currentRows.widgets) do if type(widget) == "table" and widget.partOf then holder = widget end end
    assert(holder, "the Status icons home has no indicator tiles")
    local tileOf, dps = {}, nil
    for _, entry in ipairs(holder.entries) do
        assert(entry.status, entry.setting.label .. " stands under every indicator")
        if entry.body then tileOf[assert(holder.partOf[entry.status], "a tile without its part").key] = entry end
        if (entry.setting.savedKey or ""):find("roleIconShowDPS", 1, true) then dps = entry end
    end
    assert(tileOf["Group Number"] and tileOf.Assist and tileOf["Role Icon"] and dps, "an indicator lost its tile")
    Click(tileOf.Assist.body)
    w:RunTimers()
    assert(ui.inspectedKey == "Assist", "the Assist tile left " .. tostring(ui.inspectedKey) .. " in focus")
    assert(not dps.frame:IsShown(), "the Role icon's DPS switch stands under Assist")
    M.UnitEditorHomes.Focus(ui, ui.partByKey["Role Icon"])
    w:RunTimers()
    assert(holder.partOf[holder.selected].key == "Role Icon" and dps.frame:IsShown(), "a focus from the preview left the Assist tile selected")
    ui.inspectorPanel:SetSize(390, 470)
end
dofile(root .. "/tools/tests/menu_editor_scope_palette_cases.lua")(World, w)
print("Group editor settings, scoped palettes, native preview and character pins passed (" .. client .. ")")
