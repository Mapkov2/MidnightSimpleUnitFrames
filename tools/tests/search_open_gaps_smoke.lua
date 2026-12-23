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
