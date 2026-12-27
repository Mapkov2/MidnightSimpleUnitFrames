-- Cold discovery opens the real control without executing its action.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { page = "home", locale = locale })
local M, api = mw.M, mw.M.Search._CoreAPI
assert(mw.core.FinalizeLocale() == locale)
-- Radius two counts a swap plus a missing character consistently across scripts.
-- Alternate lengths to catch stale edges in reused edit-distance rows.
local within = M.Search._RoutingContext.SearchEditDistanceWithin
for _, case in ipairs({
    {"portrait", "portriatx", 2, true}, {"portrait", "portriatx", 1, false},
    {"separator", "seapraor", 2, true}, {"Schriftart", "Scrhiftrt", 2, true},
    {"écriture", "écirturex", 2, true}, {"abcdef", "zyxdef", 2, false},
    {"", "xy", 2, true}, {"longstring", "", 2, false}, {"ab", "ba", 0, false},
}) do
    assert(within(case[1], case[2], case[3]) == case[4], case[1] .. " vs " .. case[2])
    assert(within(case[2], case[1], case[3]) == case[4], case[2] .. " vs " .. case[1])
end
-- A page route reads whole words: a color name hidden inside another word opens and selects nothing.
for _, case in ipairs({
    { "opt_colors", "Mischia" }, { "opt_colors", "color painter" }, { "opt_colors", "average" },
    { "opt_colors", "Text color gf_party.healerManaTextR" }, { "profiles", "important" },
    { "opt_colors", "chi", state = "colorsCPToken", value = "CHI", section = "colors_class_power" },
    -- Astral Power is a power bar color only; its prediction keeps the class resource route.
    { "opt_colors", "astral power", section = "colors_power", power = "LUNAR_POWER", closed = "colors_class_power" },
    { "opt_colors", "astral prediction", state = "colorsCPToken", value = "AP_PREDICTION", section = "colors_class_power" },
    { "opt_colors", "mana color", state = "colorsPowerToken", value = "MANA", section = "colors_power" },
    { "opt_colors", "Reset castbar colors", section = "colors_castbar", closed = "colors_bar_colors" },
    { "opt_colors", "Darker class colors", section = "colors_classes", closed = "colors_background" },
    { "profiles", "Profile importieren", section = "profiles_io" },
    -- Endings, compounds, half-typed words and a word glued to Korean or Chinese letters keep their route.
    { "profiles", "importation", section = "profiles_io" }, { "profiles", "importazione", section = "profiles_io" },
    { "profiles", "importat", section = "profiles_io" }, { "profiles", "exportación", section = "profiles_io" },
    { "profiles", "importação", section = "profiles_io" }, { "profiles", "imported", section = "profiles_io" },
    { "profiles", "Profilimport", section = "profiles_io" }, { "profiles", "Exportoptionen", section = "profiles_io" },
    { "profiles", "wago에서", section = "profiles_io" }, { "profiles", "wago导入", section = "profiles_io" },
    { "profiles", "specializations", section = "profiles_specs" }, { "profiles", "Renamed", section = "profiles_management" },
    { "opt_fonts", "outlines", section = "fonts_text_style" }, { "opt_fonts", "font sizes", section = "fonts_text_style" },
    { "opt_colors", "health gradients", section = "colors_background" }, { "gameplay", "Kampftimer", section = "gameplay_timer" },
    { "opt_colors", "Manaleiste", state = "colorsPowerToken", value = "MANA", section = "colors_power" },
    { "opt_colors", "Cooldown Manager" },
}) do
    local page, text = case[1], case[2]
    local route = M.Search.RouteForTarget(page, text) or {}
    local state, open = route.state or {}, route.accordion or {}
    assert(state[case.state or "colorsCPToken"] == case.value and (case.value or state.colorsPowerToken == case.power), text .. " selects a wrong resource")
    if case.section then assert(open[page .. ":" .. case.section], text .. " does not open " .. case.section)
    else assert(not next(open), text .. " opens " .. tostring(next(open))) end
    assert(not (case.closed and open[page .. ":" .. case.closed]), text .. " also opens " .. tostring(case.closed))
end
assert(M.Search.RouteForTarget("opt_fonts", "Schriftarteinstellungen").general._fontScopeKey == "shared", "a font compound lost its scope")
for _, text in ipairs({ "Menüskalierung", "vergrößern" }) do
    assert(M.Search.RouteForTarget("home", text) == M.Search.RouteForTarget("home", "ui scale"), text .. " lost the scaling route")
end
local general = M.EnsureDB().general
general.classPowerPreviewGuidesEnabled, general.classPowerPreviewAnimate = false, false
local function Ready()
    api.GetSearchRecords()
    for _ = 1, 1000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not settle")
end
local function Find(key, suffix)
    Ready()
    for _, row in ipairs(api.GetSearchRecords()) do
        local target = row.exactTarget or {}
        if key and target.settingKey == key or suffix and (target.controlId or ""):sub(-#suffix) == suffix then return row end
    end
end
local function Ranked(row)
    Ready()
    local wanted = row.exactTarget.controlId
    for i, result in ipairs(api.SearchPages(row.label)) do
        if i > 6 then break end
        if result.exactTarget and result.exactTarget.controlId == wanted then return true end
    end
    return false
end
Ready()
local instanceLabel = M.Tr("Keep 3D in instanced combat")
local instanceCombat = api.SearchPages(instanceLabel)
local hasInstanceCombat = false
for _, result in ipairs(instanceCombat) do
    if result.exactTarget and result.exactTarget.settingKey == "gf_party.portraitModelInstanceCombat" then
        hasInstanceCombat = true break
    end
end
assert(hasInstanceCombat == (flavor == "Mainline"), "portrait instance combat search availability did not follow client")
local firstLoad = mw.core.FirstLoad6
assert(firstLoad and firstLoad.Reset and firstLoad.Complete, "first-load lifecycle absent")
local function SetupRecords()
    local records = {}
    for _, record in ipairs(api.GetSearchRecords()) do
        local target = record.exactTarget
        local controlId = target and target.controlId or ""
        if record.key == "home" and controlId:find("^menu2%.home%.first_load_6%.") == 1 then
            records[#records + 1] = record
        end
    end
    return records
end
local function AssertSetupRecordsPresent(records)
    for _, record in ipairs(records) do
        local found = false
        for _, result in ipairs(api.SearchPages(record.label)) do
            local target = result.exactTarget
            if result.key == "home" and target and target.controlId == record.exactTarget.controlId then found = true break end
        end
        assert(found, "first setup did not offer " .. record.exactTarget.controlId)
    end
end
local function AssertNoSetupRecords(records, message)
    for _, record in ipairs(records) do
        for _, result in ipairs(api.SearchPages(record.label)) do
            local target = result.exactTarget
            assert(not (result.key == "home" and target and target.controlId == record.exactTarget.controlId),
                message .. ": " .. record.exactTarget.controlId)
        end
    end
end
firstLoad:Reset()
Ready()
local importRows = api.SearchPages(M.Tr("Import a profile"))
assert(importRows[1] and importRows[1].exactTarget
    and importRows[1].exactTarget.controlId == "menu2.home.first_load_6.setup_import",
    "first setup did not lead profile-import search")
local setupRecords = SetupRecords()
AssertSetupRecordsPresent(setupRecords)
firstLoad:Complete("unitframes", true)
Ready()
AssertNoSetupRecords(setupRecords, "completed first setup still offered a setup button")
firstLoad:Reset()
Ready()
importRows = api.SearchPages(M.Tr("Import a profile"))
assert(importRows[1] and importRows[1].exactTarget
    and importRows[1].exactTarget.controlId == "menu2.home.first_load_6.setup_import",
    "reset first setup did not restore its profile-import search")
setupRecords = SetupRecords()
AssertSetupRecordsPresent(setupRecords)
firstLoad:CompleteProfileImport("import")
Ready()
AssertNoSetupRecords(setupRecords, "direct profile import left a setup button in search")
firstLoad:Reset()
Ready()
setupRecords = SetupRecords()
AssertSetupRecordsPresent(setupRecords)
firstLoad:Dismiss("full_settings")
Ready()
AssertNoSetupRecords(setupRecords, "dismissed first setup still offered a setup button")
if flavor == "Mainline" then
    local query = locale == "deDE" and "klsasenressouce" or "seapraor"
    local setting = locale == "deDE" and "bars.showClassPower" or "bars.classPowerTickWidth"
    Ready()
    local first = api.SearchPages(query)[1]
    assert(first and first.exactTarget and first.exactTarget.settingKey == setting, "whole-label typo: " .. query)
end
if flavor == "Mainline" and locale == "enUS" then
    Ready()
    for query, key in pairs({ ["player health bar texture"] = "player.healthBarTexture",
        ["target health gradient strength"] = "target.gradientStrength", ["target.gradientStrength"] = "target.gradientStrength",
        ["party member targets bar texture"] = "gf_party.targetsBarTexture",
        ["elite icon"] = "general.frameDefaults.showEliteIcon" }) do
        local first = api.SearchPages(query)[1]
        assert(first and first.exactTarget and first.exactTarget.settingKey == key, "wrong cold editor destination: " .. query)
    end
    for _, row in ipairs(api.SearchPages("raid member targets bar texture")) do
        assert(not row.exactTarget or row.exactTarget.settingKey ~= "gf_party.targetsBarTexture", "Raid query opened Party")
    end
end
-- These queries describe the spacing of party members' targets, not the Target
-- unit frame. They must switch a previously selected Raid scope back to Party.
Ready()
local gapQuery = locale == "deDE" and "Zielabstand" or "Target Spacing"
local gapRow = assert(api.SearchPages(gapQuery)[1], gapQuery)
assert(gapRow.exactTarget and gapRow.exactTarget.settingKey == "gf_party.targetsSpacing", "wrong spacing result: " .. gapQuery)
local named = assert(api.SearchPages("Target Name Spacing")[1])
assert(named.exactTarget and named.exactTarget.settingKey == "gf_party.targetsSpacing", "wrong target name spacing result")
local member = assert(api.SearchPages(locale == "deDE" and "Ziele der Mitglieder" or "Party target frames")[1])
assert(member.exactTarget and member.exactTarget.settingKey == "gf_party.targetsEnabled", "missing Party targets switch")
local keys = { "general.classPowerPreviewGuidesEnabled", "general.classPowerPreviewAnimate" }
for _, key in ipairs(keys) do local row=assert(Find(key), "cold setting missing: "..key); assert(Ranked(row), "cold query rank: "..key) end
for _, suffix in ipairs({ "castbar.text.color.reset", "status.text.color.reset", "spell.custom.add" }) do
    local row=assert(Find(nil, suffix), "cold action missing: "..suffix)
    assert(Ranked(row), "cold action query rank: "..suffix)
end
assert(not M.cache.uf_editor, "cold discovery built the editor")
-- A cold, unsized editor answers "layout", so the exact routes below need a laid-out body: the unit editor's, and the group
-- editor's the Spell Icons add hit opens.
local function LaidOut(editor)
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 470)
    editor:Layout()
    return editor
end
local group = LaidOut(assert(M.GroupEditor.Open("party")))
local ui = LaidOut(assert(M.EditorPilot.Open("player")))
-- Colors stays a public page with catalog controls; every other target is an editor row or action.
local function Visible(controlId)
    -- The Spell Icons add button is the "+" tile of the spell grid in the group editor's Spell indicators part.
    if controlId == "menu2.gf_auras.group.spell.custom.add" then
        local grid
        for _, setting in ipairs(group.partByKey["Spell indicators"].settings) do
            if setting.control == "menu2.gf_auras.group.spell.tile.slot.1" then grid = group.unitEditorWidgets[setting.key] end
        end
        for _, tile in ipairs(grid and grid._tiles or {}) do
            if tile._isAddTile then return M.activeKey == "gf_editor" and group.inspectedKey == "Spell indicators" and tile:IsVisible() end
        end
        return false
    end
    local record = M.RuntimeControlCatalog.Get(controlId)
    if record then return record.widget and record.widget:IsVisible() end
    local setting = ui.inspectedSetting
    local widget = setting and setting.control == controlId and ui.unitEditorWidgets[setting.key]
    if widget then return widget:IsVisible() end
    for _, button in ipairs(ui.actionButtons or {}) do
        if button.action and button.action.control == controlId then return button:IsVisible() end
    end
end
for _, key in ipairs(keys) do
    local row = assert(Find(key))
    local selected = api.OpenSearchTarget(row.key, row.label, row.label, nil, row.route, row.exactTarget)
    Ready()
    assert(selected, "page did not open: " .. key)
    assert(Visible(row.exactTarget.controlId), "real preview control stayed hidden: " .. key)
    -- The found switch drives the frame preview beside it: the Guides size label of the castbar, the Animate button and its driver.
    local box, switch = ui.unitBox, ui.unitEditorWidgets[ui.inspectedSetting.key]
    for _, on in ipairs({ true, false }) do
        switch:GetScript("OnClick")(switch)
        Ready()
        assert((switch:GetChecked() and true or false) == on, "the found switch did not turn: " .. key)
        local shown = box.mock.cast.sizeTag:IsShown()
        if key == keys[2] then
            shown = box:GetScript("OnUpdate") ~= nil
            assert(box.animateCombatButton._msuf2CommandAction.get() == shown, "the Animate button disagrees with the preview")
        end
        assert(shown == on, "the preview did not follow the found switch: " .. key)
    end
end
for _, suffix in ipairs({ "castbar.text.color.reset", "status.text.color.reset", "spell.custom.add" }) do
    local row = assert(Find(nil, suffix))
    local selected, anchored, exact = api.OpenSearchTarget(row.key, row.label, row.label, nil, row.route, row.exactTarget)
    Ready()
    assert(selected and anchored and exact, "action route failed: " .. suffix)
    assert(Visible(row.exactTarget.controlId), "action target hidden: " .. suffix)
end
local function ResultFor(query, settingKey)
    for _, row in ipairs(api.SearchPages(query)) do
        if row.exactTarget and row.exactTarget.settingKey == settingKey then return row end
    end
    error("missing " .. settingKey .. " for " .. query)
end
local function OpenResult(row, query, editorKey)
    local opened = api.OpenSearchTarget(row.key, query, row.label, nil, row.route, row.exactTarget)
    Ready()
    assert(opened, "search did not open " .. tostring(row.exactTarget.settingKey))
    local editor = assert(M.cache[editorKey] and M.cache[editorKey].editorUI, "editor absent: " .. editorKey)
    return LaidOut(editor)
end
local db = M.EnsureDB()
if M.SupportsFrameScope("focustarget") then
db.focus.enabled, db.focustarget.enabled = true, true
local enableFocus = ResultFor("Enable Focus", "focus.enabled")
local focusEditor = OpenResult(enableFocus, "Enable Focus", "uf_editor")
assert(focusEditor.scope == "focustarget" and focusEditor.inspectedSetting.savedKey == "focustarget.enabled"
    and focusEditor.inspectedSetting.control == "menu2.uf_focustarget.unit.basics.enabled",
    "an already-enabled Focus result did not lead to the Focus Target Enable prerequisite")
local focusEnabled = focusEditor.unitEditorWidgets[focusEditor.inspectedSetting.key]
assert(focusEnabled and focusEnabled:IsVisible(), "the Focus Target prerequisite was not visible")
World.FireScript(focusEnabled, "OnClick")
Ready()
assert(not M.UnitPage.ReadBool("focustarget", "enabled", true), "the Focus Target prerequisite click did not turn the frame off")
enableFocus = ResultFor("Enable Focus", "focus.enabled")
focusEditor = OpenResult(enableFocus, "Enable Focus", "uf_editor")
assert(focusEditor.inspectedSetting.savedKey == "focus.enabled"
    and focusEditor.inspectedSetting.control == "menu2.uf_focustarget.unit.basics.enable_now",
    "the Enable Focus action did not return after Focus Target was turned off")
local focusAction = focusEditor.unitEditorWidgets[focusEditor.inspectedSetting.key]
assert(focusAction and focusAction:IsVisible(), "Enable Focus action was not visible after turning Focus Target off")
World.FireScript(focusAction, "OnClick")
Ready()
assert(M.UnitPage.ReadBool("focus", "enabled", false) and M.UnitPage.ReadBool("focustarget", "enabled", false),
    "the Enable Focus action did not turn both frames back on")
end

if locale == "enUS" then
    local searchBox = assert(M.nav and M.nav.searchBox, "the header search box was not built")
    local function EnterSized(query, editorKey, scope, settingKey, controlId)
        assert(M.SelectPage("home"), "could not return home before sized search Enter")
        searchBox:SetText(query)
        World.FireScript(searchBox, "OnTextChanged", true)
        World.FireScript(searchBox, "OnEnterPressed")
        Ready()
        assert(M.activeKey == editorKey, query .. " stayed on Search instead of opening its editor")
        local editor = assert(M.cache[editorKey] and M.cache[editorKey].editorUI, query .. " did not build its editor")
        assert(editor.scope == scope and editor.inspectedSetting, query .. " did not select its expected editor scope")
        assert(not settingKey or editor.inspectedSetting.savedKey == settingKey, query .. " did not inspect " .. tostring(settingKey))
        assert(not controlId or editor.inspectedSetting.control == controlId, query .. " did not inspect " .. tostring(controlId))
        if controlId and controlId:find(".auras.", 1, true) then
            assert(editor.layerButton and editor.layerButton:IsVisible(), query .. " did not hit the actual Layer header control")
        else
            local widget = editor.unitEditorWidgets[editor.inspectedSetting.key]
            assert(widget and widget:IsVisible(), query .. " did not reveal its sized editor control")
        end
        searchBox:SetText("")
        World.FireScript(searchBox, "OnTextChanged", true)
        Ready()
    end
    EnterSized("player buff layer", "uf_editor", "player", "auras3.perUnit.player.layout.buffLayer",
        "menu2.uf_player.auras.unit-workspace.lane.buff.layout.layer")
    EnterSized("target debuff layer", "uf_editor", "target", "auras3.perUnit.target.layout.debuffLayer",
        "menu2.uf_target.auras.unit-workspace.lane.debuff.layout.layer")
    EnterSized("externals layer", "gf_editor", "party", nil,
        "menu2.gf_auras.auras.group-workspace.lane.externals.layout.layer")
    db.pettarget.enabled = false
    EnterSized("pet target offset x", "uf_editor", "pettarget", "pettarget.offsetX", "menu2.uf_pettarget.unit.anchoring.offsetx")
end

if M.UnitPage.CooldownAnchorSupported() then
db.general.anchorToCooldown = true
local anchor = ResultFor("player anchor", "player.point")
local anchorEditor = OpenResult(anchor, "player anchor", "uf_editor")
assert(anchorEditor.scope == "player" and anchorEditor.inspectedSetting.savedKey == "player.anchorToUnitframe"
    and anchorEditor.inspectedSetting.control == "menu2.uf_player.unit.anchoring.anchor_to",
    "an Anchor result while following cooldowns did not lead to Attach to")
local follow = ResultFor("Follow Blizzard Essential Cooldowns", "general.anchorToCooldown")
anchorEditor = OpenResult(follow, "Follow Blizzard Essential Cooldowns", "uf_editor")
local followWidget = anchorEditor.unitEditorWidgets[anchorEditor.inspectedSetting.key]
assert(followWidget and followWidget:IsVisible(), "the cooldown-follow switch was not visible")
World.FireScript(followWidget, "OnClick", "LeftButton")
Ready()
assert(not M.UnitPage.ReadGeneralBool("anchorToCooldown", false), "the cooldown-follow switch did not turn off")
anchor = ResultFor("player anchor", "player.point")
anchorEditor = OpenResult(anchor, "player anchor", "uf_editor")
assert(anchorEditor.inspectedSetting.savedKey == "player.point"
    and anchorEditor.inspectedSetting.control == "menu2.uf_player.unit.anchoring.anchor_point",
    "the normal Anchor row did not return after cooldown following was turned off")
-- The rule of the row decides, not the switch alone: a unit that keeps its own points leads to them, a unit attached to
-- the cooldowns by name leads to Attach to.
db.general.anchorToCooldown = true
anchorEditor = OpenResult(ResultFor("pet anchor", "pet.point"), "pet anchor", "uf_editor")
assert(anchorEditor.scope == "pet" and anchorEditor.inspectedSetting.savedKey == "pet.point",
    "the pet's Anchor Point result led to " .. tostring(anchorEditor.inspectedSetting.savedKey))
db.general.anchorToCooldown = false
local attached = db.player.anchorToUnitframe
db.player.anchorToUnitframe = "EssentialCooldownViewer"
anchorEditor = OpenResult(ResultFor("player anchor", "player.point"), "player anchor", "uf_editor")
assert(anchorEditor.scope == "player" and anchorEditor.inspectedSetting.savedKey == "player.anchorToUnitframe",
    "the Anchor Point result of a player frame attached to the cooldowns did not lead to Attach to")
db.player.anchorToUnitframe = attached
end
local accordions = M.GetPersistentMenuStateTable("accordionState")
accordions["profiles:profiles_management"] = false
local cleanup
local cleanupRows = api.SearchPages("Delete several profiles")
for _, row in ipairs(cleanupRows) do
    if row.exactTarget and row.exactTarget.controlId == "advancedprofiles.cleanup.14" then cleanup = row break end
end
cleanup = assert(cleanup, "missing profile cleanup search result")
assert(cleanup.exactTarget.controlId == "advancedprofiles.cleanup.14", "wrong profile cleanup search result")
local profileOpened, profileMatched, profileExact = api.OpenSearchTarget(cleanup.key, "Delete several profiles", cleanup.label, nil, cleanup.route, cleanup.exactTarget)
Ready()
local management = M.cache.profiles and M.cache.profiles.sections and M.cache.profiles.sections.profiles_management
assert(profileOpened and profileMatched and profileExact and M.activeKey == "profiles" and management and management._msuf2CollapsibleEntry
    and management._msuf2CollapsibleEntry.open == true,
    "profile cleanup search did not expand Profile Management to expose its button")
local cleanupControl = assert(M.RuntimeControlCatalog.Get("advancedprofiles.cleanup.14"), "profile cleanup control was not registered")
local cleanupWidget = cleanupControl.widget
assert(cleanupWidget and cleanupWidget:IsVisible(), "profile cleanup search did not reveal its exact button")
local cleanupSchema = cleanupWidget._msuf2ControlSchema
assert(cleanupSchema and cleanupSchema.id == "advancedprofiles.cleanup.14" and cleanupSchema.ephemeralReason,
    "profile cleanup action has no matching schema declaration")
local highlightOwner, cleanupHighlight = cleanupWidget
while highlightOwner do
    cleanupHighlight = highlightOwner._msuf2SearchHighlight
    if cleanupHighlight then break end
    highlightOwner = highlightOwner.GetParent and highlightOwner:GetParent() or nil
end
assert(cleanupHighlight and cleanupHighlight:IsShown(), "profile cleanup search did not highlight its exact button")
if flavor == "Mainline" and locale == "enUS" then
    for _, target in ipairs({ { "player add custom buff", "player", "Aura lists" },
        { "anchor to cooldown manager", "player", "Anchor" } }) do
        Ready()
        local result = assert(api.SearchPages(target[1])[1], target[1])
        local opened, anchored, exact = api.OpenSearchTarget(result.key, target[1], result.label, nil, result.route, result.exactTarget)
        Ready()
        local editor = M.cache[target[2] == "all frames" and "frame_defaults" or "uf_editor"].editorUI
        assert(opened and anchored and exact and editor.scope == target[2], "wrong editor for " .. target[1])
        assert(target[3] == "Aura lists" and editor.auraListEntry or editor.inspectedKey == target[3], "wrong part for " .. target[1])
    end
end
if locale == "enUS" then
    local examples = {
        { "player dispell border", "player", "player.dispelOutlineMode", "Dispel" },
        { "party custom priority", "party", "gf_party.highlightPrioEnabled", "Borders and highlights" },
        { "raid dispel border", "raid", "gf_raid.dispelOutlineMode", "Dispel" },
        { "target health gradient strength", "target", "target.gradientStrength" },
        { "target.gradientStrength", "target", "target.gradientStrength" },
    }
    if flavor == "Forever" then
        examples[#examples + 1] = { "Highlight priority order", "all frames", "general.hlPrioOrder" }
        examples[#examples + 1] = { "player eating drinking text anchor", "player", "player.statusConsumptionTextAnchor" }
        examples[#examples + 1] = { "player eating drinking text layer", "player", "player.statusConsumptionTextLayer" }
    elseif flavor == "TBC" or flavor == "Mists" then
        examples[#examples + 1] = { "arena spell text color", "arena", "general.arenaCastSpellNameColorB" }
        if flavor == "Mists" then examples[#examples + 1] = { "boss portrait background color", "boss", "boss.portraitBgColorB" } end
    end
    for _, sample in ipairs(examples) do
        Ready()
        local result = assert(api.SearchPages(sample[1])[1], sample[1])
        assert(result.exactTarget and result.exactTarget.settingKey == sample[3], "first hit: " .. sample[1])
        local opened, anchored, exact = api.OpenSearchTarget(result.key, sample[1], result.label, nil, result.route, result.exactTarget)
        Ready()
        local page = sample[3]:match("^gf_") and M.cache.gf_editor or sample[2] == "all frames" and M.cache.frame_defaults or M.cache.uf_editor
        local editor = page.editorUI
        if sample[4] then assert(editor.homeKey == sample[4], "wrong home for " .. sample[1] .. ": " .. tostring(editor.homeKey)) end
        assert(opened and anchored and exact and editor.scope == sample[2]
            and editor.inspectedSetting.savedKey == sample[3], "wrong editor control: " .. sample[1])
    end
end
group:SetScope("raid")
local opened, anchored, exact = api.OpenSearchTarget(gapRow.key, gapQuery, gapRow.label, nil, gapRow.route, gapRow.exactTarget)
Ready()
assert(opened and anchored and exact and group.scope == "party" and group.inspectedKey == "Member targets",
    "spacing did not open Party member targets")
local gap = assert(group.inspectedSetting)
assert(gap.savedKey == "gf_party.targetsSpacing" and group.unitEditorWidgets[gap.key]:IsVisible(), "target gap stayed hidden")
assert(general.classPowerPreviewGuidesEnabled == false and general.classPowerPreviewAnimate == false, "navigation changed preview preferences")
-- Switching between power and class resource color search hits reuses the cached Colors page wrapper
-- without invalidating or rebuilding it, and clamps unsupported class resource tokens per client.
if locale == "enUS" then
    local function OpenUnitHit(query, part, lane, partial)
        M.SelectPage("home")
        Ready()
        local hit = assert(api.SearchPages(query)[1], query)
        local opened, _, matched = api.OpenSearchTarget(hit.key, query, hit.label, nil, hit.route, hit.exactTarget)
        Ready()
        assert(opened and M.activeKey == "uf_editor" and ui.scope == "player" and ui.inspectedKey == part,
            query .. " opened " .. tostring(M.activeKey) .. "/" .. tostring(ui.inspectedKey))
        assert(matched == not partial, query .. " incorrect exact match")
        if lane then assert(ui.auraListLane == lane and ui.auraListTool.frame:IsVisible(), query .. " missing tool") end
        return hit
    end
    local backend = general.castbarPlayerBackend
    OpenUnitHit("use msuf castbar", "Castbar", nil, true)
    assert(general.castbarPlayerBackend == backend, "restore action ran")
    local item = M.AurasParts.Model.CustomContainer("player", 1, true)
    local prior = item.reminderEnchantItem
    local shared = LaidOut(assert(M.EditorPilot.Open("all frames")))
    local function ClickResult(query, needle)
        M.SelectPage("home")
        Ready()
        api.OpenSearchResults(query)
        Ready()
        for _, row in ipairs(M.cache.search._msuf2SearchView.rows) do
            local exact = row.rec and row.rec.exactTarget
            if row.button:IsShown() and row.button:IsEnabled() and not row.noOpen and exact
                and (exact.controlId or ""):find(needle, 1, true) then
                row.button:Click("LeftButton")
                Ready()
                return
            end
        end
        error("missing offered control for " .. query)
    end
    ClickResult("debuff sort method", ".custom1.ordering.debuff-sort-method")
    assert(M.activeKey == "uf_editor" and ui.inspectedKey == "Custom container 1"
        and ui.inspectedSetting.savedKey:match("%.auraType$") and item.auraType ~= "DEBUFF", "sort did not show the aura type")
    for _, scope in ipairs({ "party", "raid" }) do
        assert(group:SetScope(scope) or group.scope == scope)
        M.gfScope = scope
        ClickResult(scope == "party" and "group blacklist preset" or "raid preset", ".group-workspace.lane.buff.blacklist.preset-selection")
        assert(M.activeKey == "gf_editor" and group.scope == scope and group.auraListLane == "buff"
            and group.auraListTool.frame:IsVisible(), "missing " .. scope .. " blacklist picker")
    end
    for _, lane in ipairs({ "playerdefensives", "externals" }) do
        ClickResult(lane:gsub("^player", "") .. " icon shape", ".lane." .. lane .. ".auras3-icon-shape")
        assert(M.activeKey == "frame_defaults" and shared.inspectedKey == "Auras"
            and shared.inspectedSetting.savedKey == "auras3.shared.appearanceIconShapes.buff", "missing shared shape for " .. lane)
    end
    assert(not M.EditorPilot.RevealResult("auras3_styling", {
        controlId = "menu2.auras3_styling.auras.style.lane.externals.auras3-icon-shape",
        prepareKind = "auraStyleContainer", prepareValue = "debuff" }), "accepted a conflicting external lane")
    OpenUnitHit("crowd control", "Custom container 1", nil, true)
    assert(item.auraType ~= "DEBUFF", "filter route changed aura type")
    assert(M.EditorPilot.RevealResult("uf_player", {
        controlId = "menu2.uf_player.auras.unit-workspace.lane.buff.blacklist.preset-selection" }))
    assert(ui.auraListLane == "buff", "cold preset hit opened the wrong list")
    OpenUnitHit("blacklist preset", "Buffs", "buff")
    OpenUnitHit("bind item", "Custom container 1", "custom1")
    assert(item.reminderEnchantItem == prior, "bind action ran")
    local weapon = OpenUnitHit("weapon enchants on player", "Buffs")
    assert(not M.EditorPilot.RevealResult(weapon.key, { controlId = weapon.exactTarget.controlId,
        prepareKind = "auraStyleContainer", prepareValue = "debuff" }), "accepted weapon enchants for debuffs")
    assert(not M.EditorPilot.RevealResult("uf_player", { editorScope = "target",
        controlId = "menu2.uf_player.auras.unit-workspace.lane.buff.blacklist.preset-selection" }), "accepted wrong scope")
    item.auraType = "DEBUFF"
    ClickResult("debuff sort method", ".custom1.ordering.debuff-sort-method")
    assert(ui.inspectedSetting.savedKey:match("%.placed%.sortMethod$") and item.auraType == "DEBUFF", "active sort did not open")
    OpenUnitHit("crowd control", "Custom container 1")
    assert(item.auraType == "DEBUFF", "filter route reverted aura type")
    local function OpenColorHit(query)
        Ready()
        local hit = assert(api.SearchPages(query)[1], "no hit for " .. query)
        assert(hit.key == "opt_colors", query .. " hit " .. tostring(hit.key))
        local ok = api.OpenSearchTarget(hit.key, query, hit.label, nil, hit.route, hit.exactTarget)
        Ready()
        assert(ok and M.activeKey == "opt_colors", query .. " did not open opt_colors")
    end
    OpenColorHit("mana color")
    local wrapper = assert(M.cache.opt_colors and M.cache.opt_colors.wrapper, "opt_colors has no wrapper")
    local invalidations, origInvalidate = 0, M.InvalidatePage
    M.InvalidatePage = function(key, ...)
        if key == "opt_colors" then invalidations = invalidations + 1 end
        return origInvalidate(key, ...)
    end
    for _, step in ipairs({ { "rage color", "RAGE" }, { "energy color", "ENERGY" }, { "mana color", "MANA" }, { "mana color", "MANA" } }) do
        OpenColorHit(step[1])
        assert(M.cache.opt_colors.wrapper == wrapper and invalidations == 0,
            step[1] .. " rebuilt opt_colors (invalidations=" .. invalidations .. ")")
        assert(M.colorsPowerToken == step[2], step[1] .. " left colorsPowerToken=" .. tostring(M.colorsPowerToken))
    end
    OpenColorHit("soul shards color")
    local wantCP = mw.core.Client.SupportsClassResource and mw.core.Client.SupportsClassResource("SOUL_SHARDS")
        and "SOUL_SHARDS" or "COMBO_POINTS"
    assert(M.cache.opt_colors.wrapper == wrapper and invalidations == 0,
        "soul shards color rebuilt opt_colors (invalidations=" .. invalidations .. ")")
    assert(M.colorsCPToken == wantCP, "soul shards color set colorsCPToken=" .. tostring(M.colorsCPToken) .. ", expected " .. wantCP)
    M.InvalidatePage = origInvalidate
    -- The old previews' gear and reset buttons have nothing behind them in the editors: a listed one must still lead somewhere.
    M.SelectPage("home")
    Ready()
    local offered, silent = {}, {}
    for _, row in ipairs(api.GetSearchRecords()) do
        local target = row.exactTarget
        if row.kind == "button" and target and M.editorSources[row.key] and (target.controlId or ""):find(".preview.", 1, true) then
            offered[#offered + 1] = row
        end
    end
    for _, row in ipairs(offered) do
        local opened = api.OpenSearchTarget(row.key, row.label, row.label, nil, row.route, row.exactTarget)
        Ready()
        if not opened then silent[#silent + 1] = row.label .. " (" .. row.key .. ")" end
    end
    assert(#offered > 0 and #silent == 0, #silent .. " of " .. #offered .. " listed results open nothing: "
        .. table.concat(silent, ", ", 1, math.min(#silent, 5)))
end
print("search_open_gaps_smoke " .. flavor .. " " .. locale .. ": cold controls and navigation passed")
