local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local foreverKnownSpellIDs = {}
local mw = World.Open(root, client, { beforeCore = function(world)
    World.InstallNativeUnitInputs(world)
    world.env.C_EncodingUtil = codec.New()
    world.env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
        { __index = world.env.Enum })
    if client == "Forever" then
        world.env.GetBuildInfo = function() return "1.60.2", "", "", 16002 end
        local fallback = world.env.C_Spell
        world.env.C_Spell = setmetatable({
            GetSpellInfo = function(id)
                if foreverKnownSpellIDs[id] then return { spellID = id, name = "Known " .. id, iconID = 100000 + id } end
            end,
            GetSpellTexture = function(id) return foreverKnownSpellIDs[id] and (100000 + id) or nil end,
        }, { __index = fallback })
    end
end,
    nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
local M, db = mw.M, mw.env.MSUF_DB
assert(M.AuraLists, "Aura lists must be in the Options load graph")
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()

local UP, defaults = M.UnitPage, mw.core.Defaults
local factory = assert(mw.core.MSUF_CreateFactoryDefaultProfile(), "fresh factory profile failed to decode")
local function statusSpec(value)
    for _, spec in ipairs(UP.STATUS_CONTROLS) do if spec.value == value then return spec end end
end
for _, unit in ipairs({ "player", "target", "focus" }) do
    local conf, level = UP.GetConf(unit), assert(statusSpec("level"))
    for _, value in ipairs({ "raidmarker", "eliteicon", "level" }) do
        local spec = assert(statusSpec(value))
        conf[spec.size], conf[spec.x], conf[spec.y], conf[spec.anchor] = 19, 98, -98, "TOPLEFT"
        UP.ClearStatusSettings(unit, spec)
        assert(conf[spec.size] == defaults.Get(unit, spec.size)
            and conf[spec.x] == defaults.Get(unit, spec.x) and conf[spec.y] == defaults.Get(unit, spec.y)
            and conf[spec.anchor] == defaults.Get(unit, spec.anchor),
            unit .. " " .. value .. ": Reset selected did not restore the shipped placement and size")
    end
    assert(factory[unit][level.anchor] == "CENTER" and conf[level.anchor] == factory[unit][level.anchor],
        unit .. ": Reset selected did not restore the fresh-profile CENTER level anchor")
end

assert(M.Open("home"))
do
    local unit, spec = "target", assert(statusSpec("level"))
    local editor = assert(M.EditorPilot.Open(unit))
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 470)
    editor:Layout()
    editor:RefreshSelection()
    local part = assert(editor.partByKey["status:level"])
    local reset
    for _, setting in ipairs(part.settings) do
        local selected = type(setting.status) == "table" and setting.status.value or setting.status
        if setting.control == "menu2.uf_target.unit.status.selected.reset" and selected == "level" then
            assert(editor:Reveal(unit, part.key, setting))
            reset = assert(editor.unitEditorWidgets[setting.key])
            break
        end
    end
    assert(reset and reset:IsVisible(), "the target level Reset selected button is absent")
    db.target.levelIndicatorSize, db.target.levelIndicatorOffsetX, db.target.levelIndicatorOffsetY,
        db.target.levelIndicatorAnchor = 19, 98, -98, "TOPLEFT"
    M.unitStatusSelection.target = "level"
    reset:Click("LeftButton")
    local level = assert(statusSpec("level"))
    assert(db.target[level.size] == defaults.Get("target", level.size)
        and db.target[level.x] == defaults.Get("target", level.x)
        and db.target[level.y] == defaults.Get("target", level.y)
        and db.target[level.anchor] == factory.target[level.anchor],
        "clicking Reset selected did not restore fresh-profile target level placement and size")
end
if client == "Forever" then
    assert(mw.core.Client.Interface == 16002 and mw.core.Client.SupportsPartyFrameDebuffFilter,
        "Forever 1.60.2 did not enable the Blizzard-hidden debuff filter")
end
local function frameEditor(unit, part)
    local group = unit == "party" or unit == "raid" or unit == "mythicraid"
    -- A turned-off group greys its Edit list button (menu_editor_frame_off_smoke), so the group is on.
    if group then db["gf_" .. unit].enabled = true end
    local openEditor = group and M.GroupEditor.Open or M.EditorPilot.Open
    local ui = assert(openEditor(unit, part))
    mw:RunTimers()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    return ui, group
end
if client == "Forever" then
    local ui = frameEditor("party", "Debuffs")
    local part, found = ui.partByKey.Debuffs, false
    for _, setting in ipairs(part.settings) do
        if setting.savedKey == "gf_party.auras.debuff.hideBlizzardHidden" then found = true break end
    end
    assert(found, "Forever 1.60.2 menu omitted Hide debuffs Blizzard hides")
    local group = db.gf_party
    local oldHidden = group.auras.debuff.hideBlizzardHidden
    group.auras.debuff.hideBlizzardHidden = true
    local compiled = mw.core.GF.CompileSpecFromConf("party", group)
    assert(compiled.auras.debuffHideBlizzardHidden == true,
        "Forever 1.60.2 did not pass the saved filter to its group aura container")
    group.auras.debuff.hideBlizzardHidden = oldHidden
end
-- The list card the inspector shows for a part: the first row of its Basics (Auras stacks two; place picks one). The row's widget
-- is the "Open full list editor" button; the box, Add, "Show all" and the entry lines (a Remove or On/Off button each) hang under
-- the row.
local function shownCard(ui, part, place)
    local setting = ui.entries[place or 1].setting
    if ui.homes then
        -- The unit editor's homes show a part's list cards in a section of its home, not first: the place-th card of the part.
        local own, n = {}, 0
        for _, s in ipairs(ui.partByKey[part].settings) do own[s] = true end
        setting = nil
        for _, entry in ipairs(ui.entries) do
            if entry.setting and own[entry.setting] and entry.setting.control == "menu2.aura_lists.card" then
                n = n + 1
                if n == (place or 1) then setting = entry.setting break end
            end
        end
    end
    assert(setting and setting.control == "menu2.aura_lists.card", "Basics of " .. ui.scope .. "/" .. part .. " does not start with its list")
    -- The toolbar: the shell's action buttons, or in the unit editor's homes the action strip at the top of the home.
    local toolbar = {}
    for _, button in ipairs(ui.actionButtons or {}) do toolbar[#toolbar + 1] = button end
    for key, strip in pairs(ui.currentRows.widgets) do
        for _, button in ipairs(type(key) == "string" and key:find("^actions:") and strip.box.buttons or {}) do toolbar[#toolbar + 1] = button end
    end
    for _, button in ipairs(toolbar) do
        assert(not (button:IsVisible() and button.action.label:find(M.Tr("Edit list"), 1, true)), "the toolbar still lists Edit list")
    end
    local opener = assert(ui.unitEditorWidgets[setting.key], "the list card of " .. ui.scope .. "/" .. part .. " was not built")
    assert(opener._msuf2Label:GetPoint(1) == "LEFT" and opener._msuf2Label:GetPoint(2) == "RIGHT",
        "full list caption must span the button after the font change")
    local row, found = opener:GetParent(), { lines = {}, ui = ui, setting = setting }
    -- Does the card show this line of text (what it says under its box about the last add).
    function found.says(text)
        for _, region in ipairs({ row:GetRegions() }) do
            if region.GetText and region:IsShown() and region:GetText() == text then return true end
        end
        return false
    end
    for _, frame in ipairs(mw.world.widgets.frames) do
        local parent = frame:GetParent()
        local label = frame._msuf2Label and frame._msuf2Label:GetText()
        if parent == row and frame.SetOnValueCommitted then found.input = frame
        elseif parent == row and label == M.Tr("Add") then found.add = frame
        elseif parent == row and label and frame ~= opener and frame:IsShown() then found.more = frame
        elseif frame.entry and frame.act and frame:IsShown() and parent:GetParent() == row then found.lines[#found.lines + 1] = frame end
    end
    return opener, found
end
local function card(unit, part, place)
    local ui = frameEditor(unit, part)
    if ui.homes then
        -- The unit editor's homes show a list card in its home's section: showing the card opens that section.
        local cards = {}
        for _, s in ipairs(ui.partByKey[part].settings) do
            if s.control == "menu2.aura_lists.card" then cards[#cards + 1] = s end
        end
        local setting = assert(cards[place or 1], unit .. "/" .. part .. " has no list card")
        -- The card can stand below the fold: the reveal opens its section and scrolls to it.
        assert(ui:Reveal(unit, part, setting))
        mw:RunTimers()
        return shownCard(ui, part, place)
    end
    assert(ui:SelectPart(part, true, nil, "basics"))
    return shownCard(ui, part, place)
end
local Model = M.AurasParts.Model
if mw.core.Client.IsForever then
    foreverKnownSpellIDs[1459], foreverKnownSpellIDs[6673] = true, true
    local values, seen = Model.BlacklistSpellValues("RAID_BUFFS"), {}
    for _, item in ipairs(values) do seen[tonumber(item.value)] = true end
    assert(seen[1459] and seen[6673] and not seen[369459] and not seen[462854] and not seen[474754],
        "Forever blacklist choices included spells without client spell data")
    local oldAdd, written = Model.AddBlacklistSpell, {}
    Model.AddBlacklistSpell = function(_, spellID) written[#written + 1] = tonumber(spellID) return true end
    assert(Model.AddBlacklistPresetGroup("player", "RAID_BUFFS", "buff") == 2
        and #written == 2 and written[1] and written[2],
        "Forever Blacklist set did not save only supported spells")
    Model.AddBlacklistSpell = oldAdd
    foreverKnownSpellIDs[1459], foreverKnownSpellIDs[6673] = nil, nil
end
do
    local sparseRoot = db.gf_raid.auras
    local sparseGroup = sparseRoot.debuff
    sparseRoot.debuff = nil
    assert(Model.GroupBlacklistCount("raid", "debuff") == 0
        and #Model.GroupBlacklistEntries("raid", "debuff") == 0 and sparseRoot.debuff == nil,
        "reading a missing sparse group blacklist created its group")
    sparseRoot.debuff = sparseGroup

    local partyGroup = db.gf_party.auras.buff
    local partyCategories, partyBlacklist = partyGroup.blacklistCats, partyGroup.blacklist
    partyGroup.blacklistCats, partyGroup.blacklist = { SATED = true }, { spells = {} }
    assert(Model.ClearGroupBlacklistSpells("party", "buff") == 7 and partyGroup.blacklistCats == nil,
        "clearing a category-only legacy list did not remove its spells")
    partyGroup.blacklistCats, partyGroup.blacklist = partyCategories, partyBlacklist

    local group = db.gf_raid.auras.debuff
    local oldCategories, oldBlacklist = group.blacklistCats, group.blacklist
    group.blacklistCats = { SATED = true, FUTURE_CATEGORY = true }
    group.blacklist = { spells = { [57723] = true, [999999] = true } }
    local entries, listed = Model.GroupBlacklistEntries("raid", "debuff"), {}
    for _, entry in ipairs(entries) do listed[entry.value] = true end
    assert(Model.GroupBlacklistCount("raid", "debuff") == 8 and listed["57723"] and listed["999999"]
        and group.blacklistCats.SATED == true and group.blacklistCats.FUTURE_CATEGORY == true,
        "reading legacy categories did not produce a merged, duplicate-free view without profile writes")
    assert(Model.RemoveGroupBlacklistSpell("raid", "debuff", "57723"), "removing a legacy-listed spell failed")
    entries, listed = Model.GroupBlacklistEntries("raid", "debuff"), {}
    for _, entry in ipairs(entries) do listed[entry.value] = true end
    assert(not listed["57723"] and listed["999999"] and group.blacklistCats.SATED == nil
        and group.blacklistCats.FUTURE_CATEGORY == true,
        "removing one listed spell did not materialize its category safely")
    local clearedCount = Model.ClearGroupBlacklistSpells("raid", "debuff")
    assert(clearedCount == 7 and group.blacklistCats == nil and Model.GroupBlacklistCount("raid", "debuff") == 0,
        "clearing the list left legacy categories active")
    group.blacklistCats, group.blacklist = oldCategories, oldBlacklist
end
do
    local ui = frameEditor("target", "Buffs")
    local part = assert(ui.partByKey.Buffs)
    local enabled = ui.mod.adapter.Presence(part, "target")
    ui.mod.adapter.SetPresence(part, "target", false)
    ui:RefreshSelection()
    local text, link = M.UnitEditorRows.PartSwitchReason(ui, "target", {})
    assert(text and text:find(M.Tr("Buffs"), 1, true) and link == part.presence.label, "the hint must name the visible part and retain the switch link")
    ui.mod.adapter.SetPresence(part, "target", enabled)
    ui:RefreshSelection()
end
local function whitelisted() return Model.CustomContainerSpellCount("target", 2) end
local function blacklisted() return Model.GroupBlacklistCount("party", "buff") end
local function turnOn(group)
    db["gf_" .. group].enabled = true
    mw.core.GF.InvalidateConfCache()
end
local function open(unit, part)
    local ui, group = frameEditor(unit, part)
    card(unit, part):Click("LeftButton")
    mw:RunTimers()
    local page = group and "gf_editor" or "uf_editor"
    assert(M.activeKey == page, "list left its frame editor")
    assert(ui == M.cache[page].editorUI and ui.scope == unit and ui.inspectedKey == part, "Edit list lost its source element")
    ui:Layout()
    ui:Paint()
    assert(ui.elementPanel:IsVisible() and not ui.inspector:IsVisible(), "inspector overlaps the list")
    assert(ui.auraListTool.scroll:IsVisible() and not ui.previewColumn:IsVisible())
    assert(ui.auraListTool.back:IsVisible() and not ui.auraListTool.selector, "the part list picks the list: the tool has no list selector")
    return assert(ui.auraListEntry)
end
local function control(entry, suffix)
    for _, widget in ipairs(entry.searchWidgets) do
        local id = widget._msuf2RuntimeControlId
        if id and id:sub(-#suffix) == suffix and widget:IsVisible() then return widget end
    end
    error("missing visible aura list control " .. suffix)
end

-- Full list keeps the list card and ordering separate. The header opens tools without changing mode.
local function CheckAuraTools(unit, part)
    local ui = frameEditor(unit, part)
    assert(ui:SelectPart(part, true, nil, "all"))
    local colors, sorting, layers, effect = 0, 0, 0
    -- The unit editor's homes have no palette: a color is a row of its home's section, and the sort rows share one section.
    local Homes, homes, sortSection = M.UnitEditorHomes, ui.homes, nil
    for _, s in ipairs(ui.partByKey[part].settings) do
        if s.label == "Order" or s.label == "Sort By" or s.label == "Sort by" then
            assert(s.detailGroup == "Sorting", unit .. "/" .. s.label .. " is in " .. tostring(s.detailGroup))
            sorting = sorting + 1
            if homes then
                local section = assert(Homes.SectionOf(homes, ui.partByKey[part], s), unit .. "/" .. s.label .. " has no section")
                assert(not sortSection or sortSection == section, unit .. ": the sort rows are in two sections")
                sortSection = section
            end
        end
        if s.color and (not ui.mod.adapter.IsAvailable or ui.mod.adapter.IsAvailable(s, unit)) then
            if homes then
                assert(Homes.SectionOf(homes, ui.partByKey[part], s), "missing home section for the color " .. s.control)
            else
                assert(ui.inPalette and ui.inPalette[s], "missing palette target " .. s.control)
            end
            colors = colors + 1
        end
        if s.layer and (not ui.mod.adapter.IsAvailable or ui.mod.adapter.IsAvailable(s, unit)) then
            layers = layers + 1
            if s.control:match("%.full%-frame%.layer$") then effect = s end
        end
        if s.control:find(".blacklist.", 1, true) then assert(s.detailGroup == "Blacklist") end
    end
    local headings = {}
    for _, entry in ipairs(ui.entries) do
        if entry.heading then headings[entry.heading] = entry end
        assert(not (entry.setting and entry.setting.layer), "duplicate layer row")
    end
    assert(not headings.Layer and not headings.Colors, "duplicate aura tools")
    if sorting > 1 and not homes then assert(headings.Sorting and headings.Sorting.disclosure) end
    if homes then assert(not (ui.headerPalette and ui.headerPalette:IsShown()), unit .. " still shows the palette button") end
    if colors > 0 and not homes then
        local picker, owners = M.Widgets.OpenColorContextPicker
        M.Widgets.OpenColorContextPicker = function(_, items) owners = items end
        ui.headerPalette:Click("LeftButton")
        M.Widgets.OpenColorContextPicker = picker
        assert(owners and #owners == colors, unit .. " palette did not open on its own colors")
    end
    if layers > 0 then
        assert(ui.layerButton and ui.layerButton:IsVisible(), unit .. " has no layer shortcut")
        ui.layerButton:Click("LeftButton")
        local popup = assert(M.LayerOverview.popup)
        assert(popup:IsShown() and popup._selected and ui.inspectorMode == "all", "layer shortcut changed mode or missed lane")
        ui.layerButton:Click("LeftButton")
        if effect then
            assert(ui:Reveal(unit, part, effect))
            ui.layerButton:Click("LeftButton")
            assert(popup._selected and popup._selected.settingKey == effect.savedKey, "effect link selected icon layer")
        else
            ui.layerButton:Click("LeftButton")
        end
        ui:SelectPart(part == "Buffs" and "Debuffs" or "Buffs", true)
        assert(not popup:IsShown(), "stale layer editor survived a lane switch")
    end
    local opener = card(unit, part)
    assert(opener:GetHeight() >= 30 and opener._msuf2Label._msuf2FontRole == "section")
    opener:Click("LeftButton")
    assert(ui.auraListEntry)
    local selectPage = M.SelectPage
    M.SelectPage = function() return false end
    ui.auraListTool.back:Click("LeftButton")
    M.SelectPage = selectPage
    assert(not ui.auraListEntry and ui.inspector:IsVisible() and ui.inspectedKey == part, "local Back depended on page reload")
end
CheckAuraTools("target", "Buffs")
CheckAuraTools("party", "Buffs")
CheckAuraTools("target", "Debuffs")
CheckAuraTools("party", "Debuffs")

for _, scope in ipairs({ "target", "party" }) do
    local ui = frameEditor(scope, "Text settings")
    local found
    for _, row in ipairs(ui.partByKey["Text settings"].settings) do
        if row.control == "menu2.opt.fonts.global.font.family" then
            assert(ui:Reveal(scope, "Text settings", row))
            local link = ui.currentRows.widgets[row.key].needsLine
            assert(link and link.goal.scope == "all frames" and link:IsVisible(), "missing inherited font link")
            assert(ui.unitEditorWidgets[row.key]._msuf2FontSample:IsVisible(), "inherited font has no preview")
            local defaults = frameEditor("all frames", link.goal.part)
            assert(defaults:Reveal("all frames", link.goal.part, link.goal.key))
            assert(defaults.unitEditorWidgets[link.goal.key]._msuf2FontSample:IsVisible(), "shared font has no preview")
            found = true
            break
        end
    end
    assert(found)
end

-- The Player row keeps its legacy search ID, but the outline belongs to Text
-- style. It must work even with power attached or power text turned off.
local function CheckPlayerOutline()
    local function Outline(scope)
        local ui = frameEditor(scope, "Text settings")
        local key = scope == "party" and "gf_party.fontOutline" or scope .. ".boldText"
        for _, row in ipairs(ui.partByKey["Text settings"].settings) do
            if row.savedKey == key then
                assert(ui:Reveal(scope, "Text settings", row))
                local widget, holder = ui.unitEditorWidgets[row.key], ui.currentRows.widgets[row.key]
                assert(widget:IsEnabled() and not (holder.needsLine and holder.needsLine:IsVisible()),
                    scope .. " text outline should not require detaching the power bar")
                return widget, holder
            end
        end
        error(scope .. " is missing its text outline")
    end
    local player = db.player
    -- Start with the shared outline and attached power. Modern Raid UI ships with its own outline and detached power.
    local oldOverride, oldDetached, oldText = player.fontOverride, player.powerBarDetached, player.showPowerText
    local oldStyle, oldBold, oldNone = player.fontStyle, player.boldText, player.noOutline
    player.fontOverride, player.fontStyle, player.boldText, player.noOutline = false, nil, nil, nil
    local target, group = M.GlobalPage.FontOutlineGetFor("target"), M.GlobalPage.FontOutlineGetFor("gf_party")
    player.powerBarDetached = false
    M.SyncExternalHistoryState()
    local widget, holder = Outline("player")
    assert(widget._msuf2CommandAction.controlId == "menu2.classpower.advanced.detached.power.text.outline")
    local initial = widget:GetValue()
    assert(initial == "OUTLINE" and player.powerBarDetached == false)
    World.FireScript(widget.buttons[3], "OnClick", "LeftButton")
    mw:RunTimers()
    assert(widget:GetValue() == "NONE" and M.GlobalPage.FontOutlineGetFor("player") == "NONE")
    assert(player.fontStyle and player.fontStyle.boldText and player.fontStyle.noOutline and player.fontOverride == false)
    assert(player.powerBarDetached == false and player.showPowerText == oldText)
    assert(Outline("target"):GetValue() == target and Outline("party"):GetValue() == group)
    player.powerBarDetached, player.showPowerText = true, false
    widget, holder = Outline("player")
    assert(widget:GetValue() == "NONE" and holder.styleDefault:IsVisible())
    World.FireScript(holder.styleDefault, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(widget:GetValue() == initial and not holder.styleDefault:IsShown())
    player.powerBarDetached, player.showPowerText = oldDetached, oldText
    player.fontOverride, player.fontStyle, player.boldText, player.noOutline = oldOverride, oldStyle, oldBold, oldNone
    M.SyncExternalHistoryState()
end
CheckPlayerOutline()

local function stored()
    local record = db.auras3.customContainers.perUnit.target
    return record and H.Literal(record) or "nil"
end
for _, item in ipairs(M.navItems) do assert(item.key ~= "aura_lists", "standalone list in the rail") end
local before = stored()
assert(whitelisted() == 0)
open("target", "Buffs")
-- The normal and the maximized window each keep their own copy of a list, built at that window's width: a copy built for one
-- and shown in the other would be scaled down (cut headings) or stay narrow.
local function listAt(state, width)
    M.frame._msuf2WindowState = state
    local ui = frameEditor("target", "Buffs")
    ui.body:SetSize(width, 540)
    ui:Layout()
    assert(M.AuraLists.Open("target", "Buffs"))
    mw:RunTimers()
    return ui.auraListEntry
end
local normalList = listAt("normal", 1250)
local wideList = listAt("maximized", 1850)
assert(wideList ~= normalList and wideList.wrapper:GetWidth() > normalList.wrapper:GetWidth(),
    "the maximized window shows the list built for the normal one")
assert(listAt("normal", 1250) == normalList, "the normal window did not show its own copy of the list again")
local custom = open("target", "Custom container 2")
assert(stored() == before, "browsing a sparse profile materialized a custom container")
local input = control(custom, ".custom-container.whitelist.input")
input:SetText("21562")
control(custom, ".custom-container.custom2.whitelist.add"):Click("LeftButton")
mw:RunTimers()
local items = db.auras3.customContainers.perUnit.target.items
assert(items[2].spellIDs == "21562", "adding a whitelist spell targeted a different container")
assert(not items[1], "the list write created an unrelated container")
local ui = M.cache.uf_editor.editorUI
ui.auraListTool.back:Click("LeftButton")
assert(ui.inspectedKey == "Custom container 2" and ui.previewColumn:IsVisible() and ui.inspector:IsVisible())
assert(not ui.auraListTool.frame:IsShown())
local _, whitelist = shownCard(ui, "Custom container 2")
assert(#whitelist.lines == 1 and tonumber(whitelist.lines[1].entry.id) == 21562,
    "Back did not refresh the entries of the card: " .. #whitelist.lines)
local after = stored()
-- The card edits the list the full editor edits: Remove takes the entry out, and the box with Add saves the same record.
whitelist.lines[1].act:Click("LeftButton")
mw:RunTimers()
_, whitelist = shownCard(ui, "Custom container 2")
assert(#whitelist.lines == 0 and whitelisted() == 0, "the card's Remove kept the spell")
assert(stored() ~= after, "the card's Remove wrote nothing")
whitelist.input:SetText("21562")
whitelist.add:Click("LeftButton")
mw:RunTimers()
assert(stored() == after, "the card's Add saved another record than the list editor's Add")
_, whitelist = shownCard(ui, "Custom container 2")
assert(#whitelist.lines == 1 and whitelist.input:GetText() == "", "the card did not list the added spell and clear its box")
-- An add that changes nothing keeps the typed text and says why: a second entry, then a text that names no spell.
for _, refused in ipairs({ { "21562", "Already in this list." }, { "no such spell", "No spell found for this ID, link or name." } }) do
    whitelist.input:SetText(refused[1])
    whitelist.add:Click("LeftButton")
    mw:RunTimers()
    _, whitelist = shownCard(ui, "Custom container 2")
    assert(whitelist.input:GetText() == refused[1] and whitelist.says(refused[2]), "a refused add lost its text or its reason: " .. refused[1])
    assert(stored() == after and #whitelist.lines == 1, "a refused add changed the list")
end
-- The full editor's container lists keep the text and give the same reasons in the menu's status line.
do
    local show, said = M.ShowStatusFeedback, nil
    M.ShowStatusFeedback = function(text) said = text end
    local function Tracked()
        local list = {}
        for index, container in pairs(db.auras3.customContainers.perUnit.target.items) do
            if (container.spellIDs or "") ~= "" then list[#list + 1] = index .. ":" .. container.spellIDs end
        end
        return table.concat(list, " ")
    end
    local function Refuse(title, inputID, addID, value, want)
        local entry = open("target", title)
        local box = control(entry, inputID)
        box:SetText(value)
        said = nil
        control(entry, addID):Click("LeftButton")
        mw:RunTimers()
        assert(said == want and box:GetText() == value and Tracked() == "2:21562",
            ("%s, %s: said %s, kept %s"):format(title, value, tostring(said), tostring(box:GetText())))
    end
    local input, add = ".custom-container.whitelist.input", ".custom-container.custom2.whitelist.add"
    Refuse("Custom container 2", input, add, "21562", "Already in this list.")
    Refuse("Custom container 2", input, add, "no such spell", "No spell found for this ID, link or name.")
    input, add = ".custom-container.target-dots.custom-id", ".dots.custom-id.add"
    Refuse("Dots on target", input, add, "no such spell", "No spell found for this ID, link or name.")
    -- The curated DoT list adds its choice once.
    local dots = open("target", "Dots on target")
    local track = control(dots, ".dots.add")
    said = nil
    track:Click("LeftButton")
    mw:RunTimers()
    assert(said == nil, "a tracked DoT was refused: " .. tostring(said))
    track:Click("LeftButton")
    mw:RunTimers()
    assert(said == "Already in this list.", "a second Track DoT said " .. tostring(said))
    M.ShowStatusFeedback = show
    assert(M.Undo())
    mw:RunTimers()
    assert(Tracked() == "2:21562", "Undo kept the tracked DoT")
    db.auras3.customContainers.perUnit.target.items[4] = nil -- the empty Dots on target record the add asked for
    M.SyncExternalHistoryState()
    assert(stored() == after)
    open("target", "Custom container 2")
    M.cache.uf_editor.editorUI.auraListTool.back:Click("LeftButton")
end
-- A unit blacklist checks the entry against the frame's auras, in the words of the full editor, and leaves the verdict for it.
local found = Model.FindLiveBlacklistAura
Model.FindLiveBlacklistAura = function() return { status = "mismatch", suggestID = 99, suggestName = "Other" } end
local _, buffs = card("target", "Buffs")
buffs.input:SetText("21562")
buffs.add:Click("LeftButton")
mw:RunTimers()
Model.FindLiveBlacklistAura = found
_, buffs = card("target", "Buffs")
local hint = "#21562 is not active on this frame, but Other is currently active as #99. The aura's ID can differ from your cast's Spell ID."
assert(#buffs.lines == 1 and buffs.says(hint), "the unit blacklist card lacks the aura ID hint")
assert(M.auraBlacklistVerify.suggestID == 99 and M.auraBlacklistVerify.unit == "target", "the full editor cannot offer the other ID")
buffs.lines[1].act:Click("LeftButton")
mw:RunTimers()
_, buffs = card("target", "Buffs")
assert(#buffs.lines == 0 and not buffs.says(hint), "the hint outlived the next write")
do
    local entry = open("target", "Buffs")
    local box = control(entry, ".lane.buff.blacklist.manual-input")
    local add = control(entry, ".lane.buff.blacklist.add-manual")
    box:SetText("no such spell")
    add:Click("LeftButton")
    mw:RunTimers()
    assert(box:GetText() == "no such spell", "unit blacklist cleared a rejected name")
    Model.FindLiveBlacklistAura = function() return { status = "mismatch", suggestID = 99, suggestName = "Other" } end
    box:SetText("21562")
    add:Click("LeftButton")
    mw:RunTimers()
    Model.FindLiveBlacklistAura = found
    assert(box:GetText() == "" and M.auraBlacklistVerify.suggestID == 99)
    box:SetText("21562")
    Model.FindLiveBlacklistAura = function() return { status = "active", name = "Current" } end
    add:Click("LeftButton")
    mw:RunTimers()
    Model.FindLiveBlacklistAura = found
    assert(box:GetText() == "21562", "duplicate add consumed the typed ID")
    assert(M.auraBlacklistVerify and M.auraBlacklistVerify.status == "active" and not M.auraBlacklistVerify.suggestID,
        "a repeated ID still offers a replacement from an older scan")
    control(entry, ".lane.buff.blacklist.entry.21562.remove"):Click("LeftButton")
    mw:RunTimers()
    assert(not M.auraBlacklistVerify, "a removed buff can still be replaced by its old suggestion")
end
local playerList = open("player", "Custom container 2")
local enchant = control(playerList, ".custom-container.reminder.enchant-main-hand")
assert(M.ControlSchema.ResolvePath(enchant._msuf2ControlSchema) == "auras3.customContainers.perUnit.player.items.2.reminderEnchantMainHand")
enchant._msuf2CommandAction.set(true)
assert(db.auras3.customContainers.perUnit.player.items[2].reminderEnchantMainHand == true)
assert(not items[2].reminderEnchantMainHand)
open("player", "Defensive Buffs")
open("target", "Dots on target")
assert(whitelisted() == 1)
assert(after == stored(), "browsing sibling lists changed the edited container")
assert(M.AuraLists.Supports("party", "Spell indicators"))
assert(not M.AuraLists.Supports("pettarget", "Auras"))
-- Only the frames being off greys the card, and then it takes no write. With its lane off it stays live, as the rows beside it
-- do: they write the same list.
local opener, off = card("party", "Buffs")
-- frameEditor opens a group with its frames on; the Whole group switch turning them off repaints the part.
db.gf_party.enabled = false
mw.core.GF.InvalidateConfCache()
off.ui:RefreshSelection()
mw:RunTimers()
opener, off = shownCard(off.ui, "Buffs")
off.input:SetText("21562")
off.add:GetScript("OnClick")(off.add, "LeftButton")
mw:RunTimers()
assert(blacklisted() == 0, "the card wrote its list while the party frames are off")
assert(opener._msuf2AppliedEnabled == false and off.add._msuf2AppliedEnabled == false, "the card is not greyed while the party frames are off")
turnOn("party")
turnOn("raid")
local buffLane = M.GroupPage.AuraGroup("party", "buff")
buffLane.enabled = false
opener, off = card("party", "Buffs")
off.input:SetText("21562")
off.add:Click("LeftButton")
mw:RunTimers()
assert(blacklisted() == 1 and opener._msuf2AppliedEnabled ~= false, "the card is not live while only its buff lane is off")
select(2, card("party", "Buffs")).lines[1].act:Click("LeftButton")
mw:RunTimers()
assert(blacklisted() == 0, "the card's Remove kept the spell while its buff lane is off")
buffLane.enabled = true
local blacklist = open("party", "Buffs")
do
    local box = control(blacklist, ".lane.buff.blacklist.manual-input")
    box:SetText("no such spell")
    control(blacklist, ".scope.party.lane.buff.blacklist.add"):Click("LeftButton")
    mw:RunTimers()
    assert(box:GetText() == "no such spell" and blacklisted() == 0, "party blacklist cleared a rejected name")
end
control(blacklist, ".lane.buff.blacklist.manual-input"):SetText("21562")
control(blacklist, ".scope.party.lane.buff.blacklist.add"):Click("LeftButton")
mw:RunTimers()
assert(blacklisted() == 1)
local viaEditor = H.Literal(db.gf_party.auras)
local remove = control(blacklist, ".scope.party.lane.buff.blacklist.entry.21562.remove")
local removeRow = remove:GetParent()
assert(remove:IsEnabled() and removeRow:IsShown() and tonumber(removeRow._spellID) == 21562, "missing active row for 21562")
assert(M.cache.gf_editor.editorUI.auraListEntry == blacklist and blacklist.wrapper:IsVisible(), "Add replaced the open party list")
remove:Click("LeftButton")
mw:RunTimers()
assert(blacklisted() == 0)
assert(not removeRow:IsShown() and not removeRow._spellID and blacklist.wrapper:IsVisible(), "Remove did not clear the row in the open list")
-- The group card: its Add saves what the list editor's Add saved, as one undo step; past six entries the rest folds behind "Show all".
local _, group = card("party", "Buffs")
assert(#group.lines == 0 and not group.more, "an empty list shows entries")
M.SyncExternalHistoryState()
group.input:SetText("21562")
group.add:Click("LeftButton")
mw:RunTimers()
assert(H.Literal(db.gf_party.auras) == viaEditor, "the group card's Add saved another record than the list editor's Add")
assert(M.Undo() and blacklisted() == 0, "the card's Add is not one undo step")
assert(#select(2, card("party", "Buffs")).lines == 0, "the card still lists the spell Undo took out")
for id = 21562, 21568 do
    _, group = card("party", "Buffs")
    group.input:SetText(tostring(id))
    group.add:Click("LeftButton")
    mw:RunTimers()
end
_, group = card("party", "Buffs")
assert(blacklisted() == 7 and #group.lines == 6 and group.more, "seven entries need six lines and Show all")
group.more:Click("LeftButton")
mw:RunTimers()
_, group = card("party", "Buffs")
assert(#group.lines == 7, "Show all did not list every entry")
if group.ui.homes then
    -- The homes keep Size in the closed "Rows and place" section beside the card's: its reveal opens it, the card stays as it was.
    -- A column tall enough for both rows keeps the card painted while the reveal scrolls to Size.
    group.ui.inspectorPanel:SetSize(380, 2400)
    group.ui:Layout()
    local sizeRow
    for _, s in ipairs(group.ui.partByKey.Buffs.settings) do
        if s.label == "Size" and group.ui.mod.adapter.IsAvailable(s, "party") then sizeRow = s break end
    end
    assert(group.ui:Reveal("party", "Buffs", assert(sizeRow, "party Buffs has no Size row")))
    mw:RunTimers()
    _, group = shownCard(group.ui, "Buffs")
    assert(#group.lines == 7, "opening the section beside the card folded its entries")
end
-- A write to a row beside the card (a slider tick) repaints the part and reads no list: the card keeps its entries until a card or
-- the full editor wrote, the menu's data changed, or the saved count moved.
local reads, readEntries = 0, Model.GroupBlacklistEntries
Model.GroupBlacklistEntries = function(...)
    reads = reads + 1
    return readEntries(...)
end
local size
for _, entry in ipairs(group.ui.entries) do
    if entry.setting and entry.setting.label == "Size" then size = group.ui.unitEditorWidgets[entry.setting.key] end
end
local value, revision = size:GetValue(), group.ui.controlRevision
for tick = 1, 3 do size._msuf2CommandAction.set(value + tick) end
mw:RunTimers()
assert(group.ui.controlRevision >= revision + 3, "the slider ticks did not repaint the part")
assert(reads == 0, "three slider ticks beside the card read its list " .. reads .. " times")
group.lines[7].act:Click("LeftButton")
mw:RunTimers()
_, group = card("party", "Buffs")
assert(reads > 0 and #group.lines == 6, "the card's own Remove did not read the list again")
reads = 0
assert(M.Undo() and blacklisted() == 7, "the card's Remove is not one undo step")
_, group = card("party", "Buffs")
assert(reads > 0 and #group.lines == 7, "Undo did not bring the entry back to the card")
Model.GroupBlacklistEntries = readEntries
for index = 7, 1, -1 do
    group.lines[index].act:Click("LeftButton")
    mw:RunTimers()
    _, group = card("party", "Buffs")
end
assert(blacklisted() == 0 and #group.lines == 0, "the card's Remove kept a spell")
do
    -- Until 6.5 a profile could hide whole categories. The menu has no switch for them, so their spells must be in the list.
    local GF, party = mw.core.GF, db.gf_party.auras
    local function Hidden(lane)
        GF.InvalidateCompiledSpecs("party")
        return GF.GetCompiledSpec("party").auras[lane .. "BlacklistHash"] or {}
    end
    party.buff.blacklistCats = { DESERTER = true, SATED = false }
    party.debuff.blacklistCats = { SATED = true, NO_SUCH_CATEGORY = true }
    party.debuff.blacklist.spells[57724] = true -- some old lists hold the spell as a number
    GF.InvalidateConfCache()
    GF.EnsureDB()
    local visible = {}
    for _, row in ipairs(Model.GroupBlacklistEntries("party", "debuff")) do visible[row.value] = true end
    local sated = 0
    for spellID in pairs(Hidden("debuff")) do
        assert(visible[tostring(spellID)], "the party debuffs hide " .. spellID .. ", but the list does not show it")
        sated = sated + 1
    end
    assert(Hidden("debuff")[57724], "the old category no longer hides Sated")
    local listed = Model.GroupBlacklistCount("party", "debuff")
    assert(sated == listed, "the party debuffs hide " .. sated .. " auras, but the list has " .. listed)
    Model.ClearGroupBlacklistSpells("party", "debuff")
    assert(next(Hidden("debuff")) == nil, "the emptied party debuff list still hides auras")
    _, group = card("party", "Buffs")
    assert(#group.lines == 2 and Hidden("buff")[26013] and Hidden("buff")[71041], "the card does not list the two spells of the old category")
    for left = 1, 0, -1 do
        group.lines[1].act:Click("LeftButton")
        mw:RunTimers()
        _, group = card("party", "Buffs")
        assert(#group.lines == left, "the card's Remove kept a spell of the old category")
    end
    GF.InvalidateConfCache()
    GF.EnsureDB()
    assert(blacklisted() == 0 and next(Hidden("buff")) == nil, "a removed spell of the old category came back")
end
-- Lists the card cannot add to by typing (presets and the live scan only) keep the button to the full editor and no box.
local debuffs, taken = card("raid", "Debuffs")
assert(not taken.input and not taken.add and debuffs:IsVisible(), "the raid debuff card offers a typed add")
-- The player's predefined defensives are switches on the card: one click turns the spell off, the next one on again.
local _, defensives = card("player", "Defensive Buffs")
local first = defensives.lines[1]
if first and first.entry.on ~= nil then
    local id, was = first.entry.id, first.entry.on
    for _, expected in ipairs({ not was, was }) do
        select(2, card("player", "Defensive Buffs")).lines[1].act:Click("LeftButton")
        mw:RunTimers()
        assert(M.AurasParts.Model.PlayerDefensiveSpellEnabled("player", id) == expected, "the defensive switch did not flip")
        assert(select(2, card("player", "Defensive Buffs")).lines[1].entry.on == expected, "the card shows the old switch state")
    end
end
do
    local A3 = mw.core.MSUF_Auras3
    local function Defensives(id)
        _, defensives = card("player", "Defensive Buffs")
        if id then
            defensives.input:SetText(tostring(id))
            defensives.add:Click("LeftButton")
            mw:RunTimers()
        end
        A3.BumpRuntimeConfig()
        local lane = assert(A3.ResolveUnitFrameConfig("player").lanes.custom4)
        return lane.includeSpellIDs or lane.candidateFilters.includeSpellIDs, Model.CustomContainerSpellCount("player", 4)
    end
    Model.CustomContainer("player", 4, true).enabled = true
    -- A Paladin's spell is no preset of the Warrior that plays here: it gets a row, once.
    local other = tonumber(A3.PlayerDefensiveData.PALADIN[1][1])
    assert(not Defensives()[other])
    local tracked, rows = Defensives(other)
    assert(tracked[other] and rows == 1, "another class's defensive was typed but is not tracked")
    tracked, rows = Defensives(other)
    assert(tracked[other] and rows == 1 and defensives.says("Already in this list."))
    if first and first.entry.on ~= nil then
        Model.SetPlayerDefensiveSpellEnabled("player", first.entry.id, false)
        assert(not Defensives()[first.entry.id])
        tracked, rows = Defensives(first.entry.id)
        assert(tracked[first.entry.id] and rows == 1, "typing an own preset must switch it on without a row")
    end
    Model.RemoveCustomContainerSpell("player", 4, other)
end
do
    -- A spell ID typed beside an item link binds that item to that aura, however the client colors its links.
    local api, use = mw.env.C_Item, nil
    mw.env.C_Item = setmetatable({ GetItemSpell = function() if use then return "Use", use end end }, { __index = api })
    for _, spell in ipairs({ false, 999001 }) do
        use = spell
        for _, link in ipairs({ "item:222750", "|cffa335ee|Hitem:222750::::|h[Feast]|h|r", "|cnIQ4:|Hitem:222750::::|h[Feast]|h|r" }) do
            for typed, id in pairs({ ["461257 " .. link] = 461257, [link] = spell or nil }) do
                Model.ClearCustomContainerSpells("player", 2)
                local _, buffs = card("player", "Custom container 2")
                buffs.input:SetText(typed)
                buffs.add:Click("LeftButton")
                mw:RunTimers()
                local list = Model.CustomContainer("player", 2, true)
                assert(list.spellIDs == tostring(id) and list.reminderItems[id] == 222750, "the item was bound to " .. tostring(list.spellIDs) .. ": " .. typed)
            end
        end
    end
    Model.ClearCustomContainerSpells("player", 2)
    mw.env.C_Item = api
end
-- The group's Auras part lists both blacklists inline, a card each, stacked: the cards of the two lanes' own parts. An entry added
-- on one shows on the other, and a card's button opens the full editor at its list (its first card names it), from Auras and
-- back to it.
-- The group editor's homes list each lane's card once, in its lane's home (Auras' two cards are their twins): the Buffs and
-- Debuffs cards stand for them.
local laneHomes = frameEditor("party", "Auras").homes ~= nil
local listPart = laneHomes and { "Buffs", "Debuffs" } or { "Auras", "Auras" }
-- The Debuffs card first: in the homes the Buffs card's home is the one left open for its Add.
local debuffCard, debuffList = card("party", listPart[2], not laneHomes and 2 or nil)
assert(debuffCard:IsVisible() and not debuffList.input, "the Auras cards differ from the lanes'")
local buffCard, buffList = card("party", listPart[1], not laneHomes and 1 or nil)
assert(buffList.setting.label == "Buff Blacklist" and debuffList.setting.label == "Debuff Blacklist", "Auras must stack its two lists")
assert(buffCard:IsVisible() and buffList.input, "the Auras cards differ from the lanes'")
buffList.input:SetText("21562")
buffList.add:Click("LeftButton")
mw:RunTimers()
assert(blacklisted() == 1, "the Auras card's Add did not reach the party buff blacklist")
assert(#select(2, card("party", "Buffs")).lines == 1, "the Buffs card does not list what the Auras card added")
select(2, card("party", "Buffs")).lines[1].act:Click("LeftButton")
mw:RunTimers()
assert(blacklisted() == 0 and #select(2, card("party", listPart[1], not laneHomes and 1 or nil)).lines == 0,
    "the Auras card still lists what the Buffs card removed")
local auras = M.cache.gf_editor.editorUI
debuffCard = card("party", listPart[2], not laneHomes and 2 or nil)
debuffCard:Click("LeftButton")
mw:RunTimers()
local listTitle = auras.auraListEntry.firstCard.title:GetText()
assert(auras.inspectedKey == listPart[2] and auras.auraListTool.frame:IsShown() and listTitle == M.Tr("Debuff Blacklist"),
    "the Debuff Blacklist card did not open its list: " .. tostring(listTitle))
auras.auraListTool.back:Click("LeftButton")
assert(auras.inspectedKey == listPart[2] and auras.inspector:IsVisible(), "Back left the Auras part")
-- The editor's own search finds a card by the name of its list.
auras.search:SetText("blacklist")
World.FireScript(auras.search, "OnTextChanged", true)
local named = {}
for _, hit in ipairs(auras.matches) do
    if hit.setting and hit.setting.control == "menu2.aura_lists.card" then named[hit.setting.label] = true end
end
assert(named["Buff Blacklist"] and named["Debuff Blacklist"], "searching blacklist does not find the two list cards")
auras.search:SetText("")
World.FireScript(auras.search, "OnTextChanged", true)
open("raid", "Debuffs")
M.gfScope = "raid"
-- The Spell Icons list is the Spell indicators part itself: it opens in the inspector, and its rows write the party profile only.
local spells = frameEditor("party", "Spell indicators")
assert(M.AuraLists.Open("party", "Spell indicators") and spells.inspectedKey == "Spell indicators" and spells.inspector:IsVisible()
    and not (spells.auraListTool and spells.auraListTool.frame:IsShown()), "the Spell Icons list is not the Spell indicators part")
local specRow
for _, setting in ipairs(spells.partByKey["Spell indicators"].settings) do
    if setting.control == "menu2.gf_auras.group.spell.spec" then specRow = setting end
end
local party, raid = mw.core.GF.GetConf("party"), mw.core.GF.GetConf("raid")
local raidSpec = raid.spellIndicators and raid.spellIndicators.spec
assert(M.EditorSpecs.RowAccess(assert(specRow, "missing native spell indicator editor"), "party")).set("multi")
assert(party.spellIndicators.spec == "multi", "group spell dropdown changed the wrong scope")
assert((raid.spellIndicators and raid.spellIndicators.spec) == raidSpec, "party spell edit changed the raid profile")
open("target", "Buffs")
assert(M.gfScope == "raid", "list page leaked its temporary group scope")
assert(M.AuraLists.Open("target", "Auras") and ui.inspectedKey == "Aura lists" and ui.auraListTool.frame:IsShown())
-- From Aura lists the part list picks another list: Custom container 2 opens its own, and Back returns to that part.
assert(M.AuraLists.Open("target", "Custom container 2") and ui.inspectedKey == "Custom container 2" and ui.auraListTool.frame:IsShown())
ui.auraListTool.back:Click("LeftButton")
assert(ui.inspectedKey == "Custom container 2" and not ui.auraListEntry and ui.inspector:IsVisible())
assert(ui:SelectPart("Aura lists"))
assert(ui:SelectPart("Health", false) and not ui.auraListTool.frame:IsShown() and ui.inspector:IsVisible())
assert(not M.AuraLists.Open("targettarget", "Auras"))
assert(not M.AuraLists.Supports("pet", "Dots on target"))

local req = { key = "target", pageKey = "uf_target", component = "castbar", source = "unit-popup", explicit = true }
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = req
assert(not M.OpenEditModeEditor("profiles") and not req.consumed)
local editor = assert(M.OpenEditModeEditor("uf_target"))
assert(req.consumed and editor.scope == "target" and editor.inspectedKey == "Castbar")
assert(not M.OpenEditModeEditor("uf_target"), "consumed Edit Mode request repeated")
req.consumed, req.source = nil, "preview"
assert(not M.OpenEditModeEditor("uf_target") and not req.consumed)
req.source, req.component = "mover-inspect", "casttime"
assert(M.OpenEditModeEditor("uf_target") and editor.inspectedKey == "Castbar time", "mover did not open the cast time")
req.consumed, req.component, req.slot = nil, "auras", "debuff"
assert(M.OpenEditModeEditor("uf_target") and editor.inspectedKey == "Debuffs", "mover opened the wrong aura lane")
mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest = {
    key = "gf_raid", pageKey = "gf_layout", component = "targethighlight", source = "mover-inspect", explicit = true,
}
local raidEditor = assert(M.OpenEditModeEditor("gf_layout"))
assert(raidEditor.scope == "raid" and raidEditor.inspectedKey == "Target Highlight", "mover opened the wrong raid indicator")
assert(M.Open("auras") and M.activeKey == "frame_defaults")
local defaultsEditor = assert(M.cache.frame_defaults.editorUI)
assert(defaultsEditor.scope == "all frames" and defaultsEditor.inspectedKey == "Auras")
for _, page in ipairs({ "auras3_buffs", "auras3_debuffs" }) do
    assert(M.Open(page) and M.activeKey == "frame_defaults" and defaultsEditor.scope == "all frames")
    -- Frame Defaults now has a single Auras part. Both bookmarks must lead to the global shape control
    -- that owns their legacy per-lane IDs, and Back must return to the exact raid indicator.
    local lane = page == "auras3_buffs" and "buff" or "debuff"
    local id = "menu2." .. page .. ".auras.style.lane." .. lane .. ".auras3-icon-shape"
    local part, alias = defaultsEditor.partByKey[defaultsEditor.inspectedKey]
    for _, row in ipairs(part.settings) do
        for _, name in ipairs(row.aliases or {}) do if name == id then alias = row end end
    end
    assert(defaultsEditor.inspectedKey == "Auras" and alias and alias.globalAuraStyle, "lost the shared control for " .. id)
    assert(M.GoBackPage() and M.activeKey == "gf_editor" and raidEditor.scope == "raid" and raidEditor.inspectedKey == "Target Highlight")
    assert(M.GoForwardPage() and M.activeKey == "frame_defaults" and defaultsEditor.inspectedKey == "Auras")
end
assert(M.EditorPilot.Open("target"))
assert(M.Open("auras3_filters") and editor.scope == "target" and editor.inspectedKey == "Buffs")
assert(M.Open("auras3_custom") and editor.scope == "target" and editor.inspectedKey == "Custom container 1")
assert(M.GroupEditor.Open("raid"))
assert(M.Open("auras3_custom") and M.cache.gf_editor.editorUI.inspectedKey == "Spell indicators")
assert(M.Open("gameplay"))
mw:RunTimers()
local gameplay = M.cache.gameplay
local cross = gameplay.sections.gameplay_crosshair
cross._msuf2CollapsibleEntry.SetOpenImmediate(true)
local enable = control(gameplay, ".crosshair.enabled")
local preview
for _, f in ipairs(mw.world.widgets.frames) do
    if f:GetParent() == cross and f.horiz and f.vert then preview = f; break end
end
assert(preview, "missing native crosshair preview")
local _, _, _, px, py = preview:GetPoint()
local _, _, _, ex = enable:GetPoint()
assert(py == -50 and px < ex or py == -412 and math.abs(px - ex) < 20, "crosshair controls overlap the preview")
-- A disabled percent option should lead to the first editable prerequisite.
do
    db.player.powerBarDetached = false
    M.SyncExternalHistoryState()
    local ui = frameEditor("player", "Power")
    local function Power(key)
        for _, row in ipairs(ui.partByKey.Power.settings) do
            if row.savedKey == key and not row.editorTwin then
                assert(ui:Reveal("player", "Power", row))
                return ui.unitEditorWidgets[row.key], ui.currentRows.widgets[row.key].needsLine
            end
        end
        error(key)
    end
    local edge = Power("bars.detachedPowerBarOutline")
    assert(not edge:IsEnabled(), "the detached power bar edge must still wait for Detach from frame")
    db.player.powerBarDetached, db.player.showPowerText = true, false
    ui:RefreshSelection()
    assert(Power("bars.detachedPowerBarOutline"):IsEnabled())
    db.player.showPowerBar, db.player.powerBarBorderEnabled, db.player.powerBarBorderThickness = true, false, 1
    db.bars.detachedPowerBarOutline = 0
    M.ClearHistory()
    -- A pending unit edit must not absorb the next switch's second profile root.
    local smooth = not db.player.powerSmoothFill
    M.SetUnitValue("player", "powerSmoothFill", smooth)
    local steps = M.GetHistoryState().undoCount
    assert(steps == 1)
    ui:RefreshSelection()
    local rows = dofile(root .. "/tools/tests/menu_editor_unit_rows.lua")
    local border = rows.Show(mw, "player", "player.powerBarBorderEnabled")
    assert(border:IsEnabled())
    border:Click("LeftButton")
    mw:RunTimers()
    assert(db.player.powerBarBorderEnabled and db.bars.detachedPowerBarOutline == 1, "outline switch did not sync")
    assert(M.GetHistoryState().undoCount == steps + 1 and M.Undo(), "outline switch needs one undo step")
    mw:RunTimers()
    assert(db.player.powerBarBorderEnabled == false and db.bars.detachedPowerBarOutline == 0, "undo left a detached outline")
    assert(db.player.powerSmoothFill == smooth and M.GetHistoryState().undoCount == steps, "undo also reverted the previous edit")
    assert(M.Redo() and db.player.powerBarBorderEnabled and db.bars.detachedPowerBarOutline == 1)
    assert(M.Undo())
    mw:RunTimers()
    -- The outline slider writes the same three values: one drag is one undo step for all of them.
    local function Outline(width, enabled, thickness, why)
        assert(db.bars.detachedPowerBarOutline == width and db.player.powerBarBorderEnabled == enabled
            and db.player.powerBarBorderThickness == thickness and db.player.powerSmoothFill == smooth, why)
    end
    for step = 1, 2 do
        edge = Power("bars.detachedPowerBarOutline")
        World.FireScript(edge, "OnMouseDown", "LeftButton")
        World.FireScript(edge, "OnValueChanged", 2 * step)
        World.FireScript(edge, "OnMouseUp", "LeftButton")
        mw:RunTimers()
        Outline(2 * step, true, 2 * step, "the outline drag did not sync the border")
        assert(M.GetHistoryState().undoCount == steps + step, "one outline drag is not one undo step")
    end
    assert(M.Undo())
    mw:RunTimers()
    Outline(2, true, 2, "undo of the second outline drag left the border on the other step")
    assert(M.Undo())
    mw:RunTimers()
    Outline(0, false, 1, "undo of the first outline drag left the border on")
    assert(M.Redo())
    mw:RunTimers()
    Outline(2, true, 2, "redo of the outline drag lost the border")
    assert(M.Undo())
    mw:RunTimers()
    -- The outline and the Border rows are one setting: with both on screen, each shows the step made on the other.
    do
        local height = ui.inspectorPanel:GetHeight()
        ui.inspectorPanel:SetHeight(2400)
        edge = Power("bars.detachedPowerBarOutline")
        local switch = rows.Show(mw, "player", "player.powerBarBorderEnabled")
        local thickness = rows.Show(mw, "player", "player.powerBarBorderThickness")
        assert(edge:IsVisible() and switch:IsVisible() and thickness:IsVisible(), "the outline and Border rows are not on screen together")
        local function Step(slider, value, why)
            World.FireScript(slider, "OnMouseDown", "LeftButton")
            World.FireScript(slider, "OnValueChanged", value)
            World.FireScript(slider, "OnMouseUp", "LeftButton")
            mw:RunTimers()
            assert(db.bars.detachedPowerBarOutline == value and edge:GetValue() == value and thickness:GetValue() == value
                and (switch:GetChecked() == true) == (value > 0) and thickness:IsEnabled() == (value > 0), why)
        end
        Step(edge, 2, "the Border rows do not show the outline that was switched on")
        Step(edge, 3, "the Border thickness does not show the next outline step")
        Step(thickness, 5, "the outline does not show the Border thickness")
        switch:Click("LeftButton")
        mw:RunTimers()
        assert(db.bars.detachedPowerBarOutline == 0 and edge:GetValue() == 0, "the Border switch did not turn off the border it shows")
        for _ = 1, 4 do assert(M.Undo()) end
        mw:RunTimers()
        Outline(0, false, 1, "undo of the paired rows left the border on")
        ui.inspectorPanel:SetHeight(height)
        ui:RefreshSelection()
    end
    local _, link = Power("player.powerTextCenterHidePercentSymbol")
    assert(link and link:IsVisible() and link.goal and link.goal.part == "Power" and link.goal.name == "Power text",
        "percent toggle sent the user to a locked slot while power text was off")
    assert(ui:Reveal("player", link.goal.part, link.goal.key))
    local preset = ui.unitEditorWidgets[link.goal.key]
    assert(preset:IsEnabled() and preset:GetValue() == "OFF")
    preset._msuf2CommandAction.set("CURRENT")
    mw:RunTimers()
    _, link = Power("player.powerTextCenterHidePercentSymbol")
    assert(link and link:IsVisible() and link.goal and link.goal.name == "Center slot")
    Power("player.powerTextCenter")._msuf2CommandAction.set("PERCENT")
    mw:RunTimers()
    assert(Power("player.powerTextCenterHidePercentSymbol"):IsEnabled())
end
-- The full editor's edits without a page button (a dropped row, a predefined switch, the answered delete question) are one undo
-- step each: a later Undo leaves them alone, and an edit that changes nothing records none.
do
    local popups = dofile(root .. "/tools/tests/static_popup_stub.lua").Install(mw.env)
    local function Steps() return M.GetHistoryState().undoCount end
    local function Record(unit, index) return H.Literal(Model.CustomContainer(unit, index, true)) end
    local list
    local function InList(frame)
        while frame and frame ~= list.wrapper do frame = frame:GetParent() end
        return frame ~= nil
    end
    local function Shown(what, match)
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame:IsVisible() and match(frame) and InList(frame) then return frame end
        end
        error("missing " .. what, 2)
    end
    local function OneStep(what, read, act)
        M.ClearHistory()
        local old = read()
        act()
        mw:RunTimers()
        local new = read()
        assert(new ~= old, what .. " changed nothing")
        assert(Steps() == 1, what .. " recorded " .. Steps() .. " undo steps, expected 1")
        M.RunWithHistory("Later edit", "test:later", function() db.general.disableScaling = not db.general.disableScaling end)
        assert(M.Undo() and read() == new, "undoing a later edit took " .. what .. " back")
        assert(M.Undo() and read() == old, "Undo did not take " .. what .. " back")
        assert(M.Redo() and read() == new, "Redo did not repeat " .. what)
        mw:RunTimers()
    end
    local function DropFirstOn(slot, rowHeight)
        local row = Shown("draggable first row", function(f) return f._displayIndex == 1 and f._dragEnabled and f:GetScript("OnDragStop") end)
        row:GetParent().GetTop = function() return 1000 end
        row.GetCenter = function() return 0, 1000 - (slot - 1) * rowHeight - row:GetHeight() / 2 end
        World.FireScript(row, "OnDragStart", "LeftButton")
        World.FireScript(row, "OnDragStop", "LeftButton")
    end
    for _, case in ipairs({ { "Custom container 2", 2, 44 }, { "Dots on target", 4, 34 } }) do
        local part, index, rowHeight = case[1], case[2], case[3]
        for _, id in ipairs({ 21562, 1459, 6673 }) do Model.AddCustomContainerSpell("target", index, id, true) end
        Model.CustomContainer("target", index, true).placed.sortReverse = true
        list = open("target", part)
        local function Priority() return Record("target", index) end
        OneStep("a drop on " .. part, Priority, function() DropFirstOn(3, rowHeight) end)
        local placed = Model.CustomContainer("target", index, true).placed
        assert(placed.sortMethod == "CUSTOM_PRIORITY" and placed.sortReverse == false,
            "the drop did not turn Custom Priority on and clear reverse")
        M.ClearHistory()
        local kept = Priority()
        DropFirstOn(1, rowHeight)
        assert(Priority() == kept and Steps() == 0, "a drop on the same place recorded a step")
    end
    Model.AddCustomContainerSpell("player", 4, 21562, true)
    list = open("player", "Defensive Buffs")
    local entry = Model.PlayerDefensiveClassEntries(true)[1]
    if entry then
        local switch = Shown("predefined switch", function(f)
            return f._msuf2ControlKind == "toggle" and f._msuf2Label and f._msuf2Label:GetText() == entry.text
        end)
        local function Enabled() return Model.PlayerDefensiveSpellEnabled("player", entry.spellID) end
        OneStep("the predefined switch", Enabled, function()
            -- The client flips a check button before its OnClick runs.
            switch:SetChecked(not switch:GetChecked())
            switch:Click("LeftButton")
        end)
        assert(switch:GetChecked() == Enabled(), "the predefined switch shows another state than the saved one")
    end
    local QUESTION = "MSUF2_REMOVE_CUSTOM_DEFENSIVE"
    local function Ask()
        Shown("custom defensive row", function(f) return f._spellID == 21562 end):Click("LeftButton")
        return assert(popups.ForKey(QUESTION)[1], "the delete question did not open")
    end
    local function Buffs() return Model.CustomContainerSpellCount("player", 4) end
    M.ClearHistory()
    popups.Click(Ask(), 2)
    assert(Buffs() == 1 and Steps() == 0, "a cancelled delete question changed the list")
    OneStep("deleting a custom defensive", Buffs, function() popups.Click(Ask(), 1) end)
    -- An answer in combat or after its page was left writes nothing.
    assert(M.Undo())
    mw:RunTimers()
    local asked = Ask()
    mw.world.widgets:SetCombat(true)
    asked.data.callback()
    mw.world.widgets:SetCombat(false)
    assert(Buffs() == 1, "the delete question wrote in combat")
    popups.Click(asked, 2)
    asked = Ask()
    assert(M.Open("home"))
    mw:RunTimers()
    assert(not popups.ForKey(QUESTION)[1], "the delete question outlived its page")
    asked.data.callback()
    assert(Buffs() == 1, "a delete question answered after its page was left wrote")
end
print("PASS " .. client .. ": native aura lists, isolated writes and Edit Mode component route")
