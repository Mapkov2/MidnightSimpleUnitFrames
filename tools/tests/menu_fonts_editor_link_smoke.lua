-- Fonts link (PORT7 proof item 10): the kept Fonts page and the unit editor's text rows are two views of the same settings.
-- Both build their rows from Model/MSUF_Menu2_Model_Fonts.lua and share their control ids, so a write through the page is the
-- value the editor row reads (same saved key, one undo step) and the other way round; the gates (custom settings for the scope,
-- Slug rendering, a name format with a length limit) answer the same on both sides.
--   lua menu_fonts_editor_link_smoke.lua <root> <client>
local root, client = ...
assert(root and client, "usage: menu_fonts_editor_link_smoke.lua <root> <client>")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    page = "home",
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target = true, player = true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
local Specs = assert(M.EditorSpecs)
local ui = assert(M.EditorPilot.Open("target"))
mw:RunTimers()

local PREFIX = "menu2.opt.fonts.global."
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
    -- The harness runs no OnUpdate: build the open bodies the Fonts page defers to later frames.
    local page = M.activeKey == "opt_fonts" and M.cache.opt_fonts
    for _, body in pairs(page and page.sections or {}) do
        if body._msuf2CollapsibleEntry.open then M.Widgets.EnsureSectionContent(body) end
    end
end

-- The page shows the font scope in db.general._fontScopeKey; a reopen refreshes its controls from the saved values.
local function OpenPage(scope)
    db.general._fontScopeKey = scope
    assert(M.SelectPage("opt_fonts") ~= false, client .. ": the Fonts page did not open")
    Settle()
end
local function PageControl(id)
    for _, widget in ipairs(M.cache.opt_fonts.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId == PREFIX .. id then return widget end
    end
    error(client .. ": the Fonts page has no control " .. id)
end
local function PageEnabled(id)
    local widget = PageControl(id)
    return widget:IsEnabled() and widget._msuf2AppliedEnabled ~= false
end
local function PageValue(id) return PageControl(id)._msuf2CommandAction.get() end
local function Near(a, b) return a == b or (type(a) == "number" and type(b) == "number" and math.abs(a - b) < 1e-6) end
-- What the page's widget itself shows after a reopen (a slider's or a segment's current choice), not only what its binding reads.
local function PageShows(id, wanted, label)
    local widget = PageControl(id)
    assert(type(widget.GetValue) == "function", client .. ": the page's " .. label .. " control shows no value")
    assert(Near(widget:GetValue(), wanted), client .. ": the page shows " .. tostring(widget:GetValue()) .. " for " .. label
        .. ", the editor wrote " .. tostring(wanted))
end

-- The editor's row of one text setting in the scope shown, and its access (get, enabled, one-undo-step write).
local function EditorRow(id)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            if row.control == PREFIX .. id and not row.key:find("/", 1, true) then
                return row, assert(Specs.RowAccess(row, Specs.ScopeOf(ui, row)), client .. ": no access to the editor row " .. id)
            end
        end
    end
    error(client .. ": the editor has no row " .. id .. " in scope " .. ui.scope)
end
local function Saved(row)
    local value = db
    for key in assert(row.savedKey, client .. ": the row names no saved key"):gmatch("[^.]+") do value = value and value[key] end
    return value
end

-- A user change of a page control: a click on the segment's option, the list's own value handler or the slider's OnValueChanged.
local function Drive(widget, value)
    if widget._msuf2ControlKind == "segment" then
        for _, button in ipairs(widget.buttons) do
            if button._msuf2Value == value then return World.FireScript(button, "OnClick", "LeftButton") end
        end
        error(client .. ": the segment has no option " .. tostring(value))
    end
    if widget._msuf2OnValueChanged then return widget._msuf2OnValueChanged(value) end
    World.FireScript(widget, "OnValueChanged", value)
end

local function UndoneOnce(label)
    local steps = M.GetHistoryState().undoCount
    assert(steps == 1, client .. ": the " .. label .. " write took " .. steps .. " undo steps")
    assert(M.Undo(), client .. ": nothing to undo after the " .. label .. " write")
    Settle()
end

-- Page to editor: the page's control is changed like a click or drag; the editor row reads it, and `direct` rows (one saved
-- key that holds the value itself) show it under the row's saved key.
local function PageWrites(id, wanted, label, direct)
    local row, access = EditorRow(id)
    local old = access.get()
    assert(not Near(old, wanted) and Near(PageValue(id), old), client .. ": the page and the editor disagree on " .. label)
    M.ClearHistory()
    Drive(PageControl(id), wanted)
    Settle()
    assert(Near(access.get(), wanted), client .. ": the editor row does not read the page's " .. label)
    assert(Near(PageValue(id), wanted), client .. ": the page lost its own " .. label)
    assert(not direct or Near(Saved(row), wanted), client .. ": the page's " .. label .. " is not saved under " .. row.savedKey)
    UndoneOnce(label)
    assert(Near(access.get(), old) and Near(PageValue(id), old), client .. ": one Undo did not restore the " .. label)
end

-- Editor to page: the editor's own write (one undo step, like a click) is what the page shows once it is opened again.
local function EditorWrites(id, wanted, label, direct, shown)
    local row, access = EditorRow(id)
    local old = access.get()
    assert(not Near(old, wanted), client .. ": " .. label .. " has nothing to change to")
    assert(access.enabled() == true, client .. ": the editor row " .. label .. " is not editable")
    M.ClearHistory()
    access.write(wanted)
    Settle()
    assert(Near(access.get(), wanted), client .. ": the editor write of " .. label .. " did not stick")
    assert(not direct or Near(Saved(row), wanted), client .. ": the editor's " .. label .. " is not saved under " .. row.savedKey)
    OpenPage(db.general._fontScopeKey)
    assert(Near(PageValue(id), wanted), client .. ": the page does not read the editor's " .. label)
    if shown then PageShows(id, wanted, label) end
    UndoneOnce(label)
    OpenPage(db.general._fontScopeKey)
    assert(Near(PageValue(id), old) and Near(access.get(), old), client .. ": one Undo did not restore the " .. label)
    if shown then PageShows(id, old, label) end
end

-- Both sides answer the same gate.
local function SameGate(id, wanted, label)
    local _, access = EditorRow(id)
    assert(access.enabled() == wanted, client .. ": the editor does not answer " .. tostring(wanted) .. " for " .. label)
    assert(PageEnabled(id) == wanted, client .. ": the page does not answer " .. tostring(wanted) .. " for " .. label)
end

-- 1. Frame Defaults: always editable, saved on general.
ui = assert(M.EditorPilot.Open("all frames"))
OpenPage("shared")
SameGate("text.style.baseline", true, "Baseline in All frames")
PageWrites("text.style.baseline", 3, "Baseline in All frames", true)
EditorWrites("text.style.baseline", -2, "Baseline in All frames", true, true)
PageWrites("text.style.opacity", 0.85, "Text opacity in All frames", true)
EditorWrites("text.style.opacity", 0.7, "Text opacity in All frames", true, true)
EditorWrites("text.style.outline", "THICKOUTLINE", "Outline in All frames")

-- 2. A unit without legacy fontOverride: standalone Global Font gates on its switch, while the Unitframes editor
-- allows direct per-field overrides (fontStyle) and both stay in sync.
ui = assert(M.EditorPilot.Open("target"))
db.target.fontOverride, db.target.fontStyle = false, nil
OpenPage("target")
assert(PageEnabled("text.style.baseline") == false, client .. ": Global Font page did not gate Target baseline")
assert(select(2, EditorRow("text.style.baseline")).enabled() == true, client .. ": editor Target baseline should be directly editable")
local switchRow, switch = EditorRow("scope.override.enabled")
assert(switch.get() == false and PageValue("scope.override.enabled") == false,
    client .. ": the custom-settings switch differs between the page and the editor")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
assert(db.target.fontOverride == true and Saved(switchRow) == true, client .. ": the page's switch did not write " .. switchRow.savedKey)
assert(switch.get() == true, client .. ": the editor does not read the page's custom-settings switch")
OpenPage("target")
SameGate("text.style.baseline", true, "Baseline of a Target with custom settings")
PageWrites("text.style.baseline", 2, "Baseline of the Target", true)
EditorWrites("text.style.baseline", -1, "Baseline of the Target", true)

-- 3. Links between rows: Slug takes the shadow rows away on both sides, a name format with a limit frees the length row.
local _, rendering = EditorRow("text.style.rendering")
assert(rendering.get() == "SMOOTH", client .. ": the Target does not start on Smooth rendering")
EditorWrites("text.style.rendering", "SHARP", "Rendering of the Target")
PageWrites("text.style.rendering", "SHARP", "Rendering of the Target")
rendering.write("SLUG")
Settle()
OpenPage("target")
assert(PageValue("text.style.rendering") == "SLUG", client .. ": the page does not read the editor's Slug rendering")
SameGate("text.style.shadow.enabled", false, "Text shadow under Slug rendering")
SameGate("text.style.shadow.distance", false, "Shadow distance under Slug rendering")
Drive(PageControl("text.style.rendering"), "SMOOTH")
Settle()
assert(rendering.get() == "SMOOTH", client .. ": the editor does not read the page's Smooth rendering")
SameGate("text.style.shadow.enabled", true, "Text shadow under Smooth rendering")
local _, format = EditorRow("name.shortening.format")
format.write("FULL")
Settle()
OpenPage("target")
SameGate("name.shortening.max.length", false, "Max name length under the Full name format")
Drive(PageControl("name.shortening.format"), "CUT")
Settle()
assert(format.get() == "CUT", client .. ": the editor does not read the page's name format")
SameGate("name.shortening.max.length", true, "Max name length under the Shorten to length format")

-- 4. The editor's legacy switch locks the standalone Fonts page's rows again.
local _, off = EditorRow("scope.override.enabled")
off.write(false)
Settle()
OpenPage("target")
assert(PageValue("scope.override.enabled") == false, client .. ": the page does not read the editor's custom-settings switch")
assert(PageEnabled("text.style.baseline") == false, client .. ": Global Font page stayed unlocked after legacy switch off")

-- 5. Reset: the page's Reset turns off the custom settings the editor turned on, and the editor's Reset those the page turned on.
local function EditorButton(id)
    -- A button answers only while its editor is the page on screen, laid out.
    local defaults = assert(M.EditorPilot.Open("all frames"), client .. ": Frame Defaults did not open")
    defaults.body:SetSize(1250, 540)
    defaults.inspectorPanel:SetSize(380, 470)
    defaults:Layout()
    Settle()
    for _, part in ipairs(defaults.parts) do
        for _, row in ipairs(part.settings) do
            if row.control == PREFIX .. id and not row.key:find("/", 1, true) then
                assert(defaults:Reveal(defaults.scope, part.key, row), client .. ": the editor cannot show " .. id)
                Settle()
                return assert(defaults.unitEditorWidgets[row.key], client .. ": the editor built no button " .. id)
            end
        end
    end
    error(client .. ": the editor has no button " .. id .. " in scope " .. defaults.scope)
end
local _, targetSwitch = EditorRow("scope.override.enabled")
M.ClearHistory()
targetSwitch.write(true)
Settle()
assert(db.target.fontOverride == true and targetSwitch.get() == true, client .. ": the editor did not turn the Target's custom settings on")
OpenPage("shared")
M.ClearHistory()
World.FireScript(PageControl("scope.overrides.reset"), "OnClick", "LeftButton")
Settle()
assert(db.target.fontOverride ~= true, client .. ": the page's Reset left the Target's custom settings on")
assert(targetSwitch.get() == false, client .. ": the editor does not read the page's Reset")
UndoneOnce("page Reset")
assert(db.target.fontOverride == true and targetSwitch.get() == true, client .. ": one Undo did not restore the Target's custom settings")
targetSwitch.write(false)
Settle()
OpenPage("target")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
assert(db.target.fontOverride == true and targetSwitch.get() == true, client .. ": the page's switch did not turn the Target's custom settings on")
local resetButton = EditorButton("scope.overrides.reset")
M.ClearHistory()
World.FireScript(resetButton, "OnClick", "LeftButton")
Settle()
assert(db.target.fontOverride ~= true, client .. ": the editor's Reset left the Target's custom settings on")
OpenPage("target")
assert(PageValue("scope.override.enabled") == false, client .. ": the page does not read the editor's Reset")
UndoneOnce("editor Reset")
OpenPage("target")
assert(db.target.fontOverride == true and PageValue("scope.override.enabled") == true and targetSwitch.get() == true,
    client .. ": one Undo did not restore the Target's custom settings")

-- 6. Shadow distance and opacity, and two text colour modes, in a Target with custom settings.
ui = assert(M.EditorPilot.Open("target"))
local function Other(id, a, b)
    local _, access = EditorRow(id)
    return Near(access.get(), a) and b or a
end
SameGate("text.style.shadow.distance", true, "Shadow distance of a Target with custom settings")
SameGate("text.style.shadow.opacity", true, "Shadow opacity of a Target with custom settings")
local distance = Other("text.style.shadow.distance", 1, 2)
PageWrites("text.style.shadow.distance", distance, "Shadow distance of the Target")
EditorWrites("text.style.shadow.distance", distance, "Shadow distance of the Target", false, true)
local opacity = Other("text.style.shadow.opacity", 0.55, 0.45)
PageWrites("text.style.shadow.opacity", opacity, "Shadow opacity of the Target")
EditorWrites("text.style.shadow.opacity", opacity, "Shadow opacity of the Target", false, true)
PageWrites("colors.player.name", "CLASS", "Player name color of the Target")
EditorWrites("colors.player.name", "CLASS", "Player name color of the Target")
PageWrites("colors.color.health.text.by.health", "HEALTH", "Health text color of the Target")
EditorWrites("colors.color.health.text.by.health", "HEALTH", "Health text color of the Target")
local npcColor = Other("colors.npc.name", "NPC", "CLASS")
PageWrites("colors.npc.name", npcColor, "NPC / boss name color of the Target")
EditorWrites("colors.npc.name", npcColor, "NPC / boss name color of the Target")
-- A custom player-name color applies to every name, so NPC name color is inert on both surfaces.
select(2, EditorRow("colors.player.name")).write("CUSTOM")
Settle()
assert(select(2, EditorRow("colors.npc.name")).enabled() == false,
    client .. ": the editor left NPC / boss name color enabled under Custom Player Name Color")
OpenPage("target")
assert(PageEnabled("colors.npc.name") == false,
    client .. ": the Fonts page left NPC / boss name color enabled under Custom Player Name Color (" .. tostring(PageValue("colors.player.name")) .. ")")
select(2, EditorRow("colors.player.name")).write("CLASS")
Settle()
assert(select(2, EditorRow("colors.npc.name")).enabled() == true,
    client .. ": NPC / boss name color did not re-enable after leaving Custom Player Name Color")
PageWrites("text.style.shadow.enabled", "OFF", "Text shadow of the Target")
EditorWrites("text.style.shadow.enabled", "OFF", "Text shadow of the Target", false, true)

-- 7. A unit scope (Target) shortens names under its own unit name keys: the page writes what the unit editor reads, and back.
local _, targetFormat = EditorRow("name.shortening.format")
targetFormat.write("CUT")
Settle()
OpenPage("target")
SameGate("name.shortening.style", true, "Truncation style of the Target under the Shorten to length format")
local side = Other("name.shortening.style", "RIGHT", "LEFT")
PageWrites("name.shortening.style", side, "Truncation style of the Target")
EditorWrites("name.shortening.style", side, "Truncation style of the Target", false, true)
EditorWrites("name.shortening.max.length", Other("name.shortening.max.length", 9, 14), "Max name length of the Target", false, true)
EditorWrites("name.shortening.no.ellipsis", Other("name.shortening.no.ellipsis", true, false), "No Ellipsis of the Target")

-- 8. A group scope (Party) keeps its own name fields: the page writes what the group editor reads, and back.
assert(M.Open("party") ~= false, client .. ": the Party editor did not open")
Settle()
ui = assert(M.cache.gf_editor and M.cache.gf_editor.editorUI, client .. ": the group editor was not built")
assert(ui:SetScope("party") and ui.scope == "party", client .. ": the group editor refused Party")
Settle()
-- The group editor greys every row of a group whose frames are off; the test's profile starts with Party on.
db.gf_party.enabled, db.gf_party.fontOverride, db.gf_party.fontStyle = true, false, nil
OpenPage("gf_party")
assert(PageEnabled("name.shortening.format") == false, client .. ": Global Font page did not gate Party name format")
assert(select(2, EditorRow("name.shortening.format")).enabled() == true, client .. ": Party name format should be directly editable in editor")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
OpenPage("gf_party")
assert(PageValue("scope.override.enabled") == true, client .. ": the page's switch did not turn Party's custom settings on")
SameGate("name.shortening.format", true, "Name format of Party with custom settings")
local format = Other("name.shortening.format", "CUT", "FULL")
PageWrites("name.shortening.format", format, "Name format of Party")
EditorWrites("name.shortening.format", format, "Name format of Party")
local _, groupFormat = EditorRow("name.shortening.format")
groupFormat.write("CUT")
Settle()
OpenPage("gf_party")
PageWrites("name.shortening.max.length", Other("name.shortening.max.length", 11, 8), "Max name length of Party")
EditorWrites("name.shortening.max.length", Other("name.shortening.max.length", 9, 14), "Max name length of Party", false, true)
PageWrites("name.shortening.style", Other("name.shortening.style", "RIGHT", "LEFT"), "Truncation style of Party")
EditorWrites("name.shortening.style", Other("name.shortening.style", "RIGHT", "LEFT"), "Truncation style of Party", false, true)
groupFormat.write("CUT")
select(2, EditorRow("name.shortening.max.length")).write(12)
Settle()
-- Choosing the group's own ABBREV_CUT format stores its 12-letter limit.
-- Turning the broad style back off must leave that explicit format available.
db.shortenNames = true
db.general.shortenNameMaxChars, db.general.shortenNameClipSide, db.general.shortenNameShowDots = 12, "LEFT", true
db.gf_party.enabled, db.gf_party.fontOverride, db.gf_party.fontStyle = true, false, nil
db.gf_party.nameFormat, db.gf_party.nameShortenEnabled, db.gf_party.nameMaxChars = nil, nil, 0
OpenPage("gf_party")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
groupFormat.write("ABBREV_CUT")
Settle()
local partyMaxBeforeOff = select(1, mw.core.GF.ResolveNameTruncation("party"))
assert(partyMaxBeforeOff == 12, client .. ": Party format choice did not set its saved 12-character limit")
OpenPage("gf_party")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
local partyMaxAfterOff = select(1, mw.core.GF.ResolveNameTruncation("party"))
assert(partyMaxAfterOff == 12 and db.gf_party.fontOverride ~= true and db.gf_party.nameFormat == "ABBREV_CUT",
    client .. ": disabling Party's own text style replaced its saved 12-character name format: " .. tostring(partyMaxAfterOff)
    .. " / " .. tostring(db.gf_party.nameFormat) .. " / " .. tostring(db.gf_party.fontStyle and db.gf_party.fontStyle.nameMaxChars))

-- A mixed normal/Mythic Raid override state must survive a Fonts page field
-- edit; the opacity value applies to both records without promoting either
-- record's whole text style.
db.general.shortenNameMaxChars, db.general.shortenNameClipSide, db.general.shortenNameShowDots = 12, "LEFT", true
db.shortenNames = true
db.gf_raid.fontOverride, db.gf_raid.fontStyle = true, nil
db.gf_mythicraid.fontOverride, db.gf_mythicraid.fontStyle = false, nil
db.gf_mythicraid.nameFormat, db.gf_mythicraid.nameShortenEnabled, db.gf_mythicraid.nameMaxChars = nil, nil, nil
db.gf_raid.fontTextAlpha, db.gf_mythicraid.fontTextAlpha = nil, nil
OpenPage("gf_raid")
PageControl("text.style.opacity")._msuf2CommandAction.set(0.7)
Settle()
assert(db.gf_raid.fontTextAlpha == 0.7 and db.gf_mythicraid.fontTextAlpha == 0.7
    and db.gf_raid.fontOverride == true and db.gf_mythicraid.fontOverride == false,
    client .. ": Raid opacity edit promoted both records to whole text style")
local mythicMax = select(1, mw.core.GF.ResolveNameTruncation("mythicraid"))
assert(mythicMax == 12, client .. ": Mythic Raid stopped inheriting the shared 12-character name limit")

-- The old Shorten names switch and the name-format selector share one writer.
-- Searching either must leave exactly one visible selector in that scope.
local function CheckNameFormat(ui, scope, key)
    assert(ui:SetScope(scope) and ui:SelectPart(key, true, nil, "all"))
    ui.body:SetSize(710, 520)
    ui.inspectorPanel:SetSize(310, 430)
    ui:Layout()
    mw:RunTimers()
    -- A home lists a closed section's rows once it opens.
    if ui.homes then
        World.OpenSections(ui)
        mw:RunTimers()
    end
    local rows = {}
    local prefix = "menu2.opt.fonts.global.name.shortening."
    for _, row in ipairs(ui.partByKey[key].settings) do
        if row.control:sub(1, #prefix) == prefix then rows[row.control:sub(#prefix + 1)] = row end
    end
    local format, legacy = assert(rows.format), assert(rows.enabled)
    local function Single()
        local count = 0
        for _, entry in ipairs(ui.entries) do
            if entry.setting == format or entry.setting == legacy then count = count + 1 end
        end
        assert(count == 1, scope .. " listed " .. count .. " name format selectors")
    end
    Single()
    assert(ui:Reveal(scope, key, legacy))
    mw:RunTimers()
    Single()
    assert(ui.inspectedSetting == format, "the old search result opened a second name selector")
    local function Get(row)
        assert(ui:Reveal(scope, key, row))
        mw:RunTimers()
        local widget = assert(ui.unitEditorWidgets[row.key])
        assert(widget:IsVisible() and widget:GetParent():IsVisible())
        return widget
    end
    local function Choose(wanted)
        local selector = Get(format)
        if selector:GetValue() == wanted then return end
        World.FireScript(selector, "OnClick", "LeftButton")
        local found
        for _, option in ipairs(mw.world.widgets.frames) do
            if option._msuf2Owner == selector and option._msuf2Value == wanted and option:IsShown() then
                found = option
                break
            end
        end
        World.FireScript(assert(found, "missing name option " .. wanted), "OnClick", "LeftButton")
        mw:RunTimers()
        assert(Get(format):GetValue() == wanted)
    end
    local prior = Get(format):GetValue()
    for _, mode in ipairs({ "FULL", "ABBREV" }) do
        Choose(mode)
        for _, suffix in ipairs({ "max.length", "no.ellipsis", "style" }) do
            local field = Get(rows[suffix])
            assert(not field:IsEnabled())
            local holder = field:GetParent()
            local line = assert(holder.needsLine or holder:GetParent().needsLine, scope .. " missing link on " .. suffix)
            assert(line:IsVisible() and line.goal and line.goal.key == format.key, scope .. " lost name-format link")
            World.FireScript(line, "OnClick", "LeftButton")
            mw:RunTimers()
            assert(ui.inspectedSetting == format and ui.scope == scope)
        end
        Choose(mode == "FULL" and "CUT" or "ABBREV_CUT")
        for _, suffix in ipairs({ "max.length", "no.ellipsis", "style" }) do
            assert(Get(rows[suffix]):IsEnabled(), scope .. " could not edit " .. suffix)
        end
    end
    Choose(prior)
end
CheckNameFormat(assert(M.GroupEditor.Open("party")), "party", "Name")
CheckNameFormat(assert(M.EditorPilot.Open("target")), "target", "Name and texts")
CheckNameFormat(assert(M.EditorPilot.Open("all frames")), "all frames", "Name")

-- Enabling a local text style without local name colors continues to inherit
-- the shared custom name color, and the Fonts page can still edit that choice.
db.general.nameColorMode, db.general.nameColorR, db.general.nameColorG, db.general.nameColorB = "CUSTOM", 0.18, 0.37, 0.59
db.target.fontOverride, db.target.fontStyle = false, nil
db.target.nameColorMode, db.target.nameClassColor, db.target.npcNameRed, db.target.nameNpcClassColor = nil, nil, nil, nil
OpenPage("target")
local colorSection = assert(M.cache.opt_fonts.sections.fonts_name_power_colors)
if colorSection._msuf2EnsureContent then colorSection._msuf2EnsureContent() end
colorSection._msuf2CollapsibleEntry.SetOpenImmediate(true)
Settle()
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
mw.core.UF.Config.Refresh()
local targetText = mw.core.UF.Config.GetSpec("target").text
assert(db.target.fontOverride == true and targetText.nameCustomColor
    and targetText.nameCustomColor.r == 0.18 and targetText.nameCustomColor.g == 0.37 and targetText.nameCustomColor.b == 0.59,
    client .. ": enabling Target own text style shadowed shared custom name color")
assert(PageValue("colors.player.name") == "CUSTOM", client .. ": Fonts page lost the inherited custom name color mode")
PageControl("colors.player.name")._msuf2CommandAction.set("CLASS")
Settle()
assert(db.target.nameColorMode == "CLASS" and db.target.fontStyle.nameColorMode == true,
    client .. ": Fonts page could not repair the Target's name color mode")
db.gf_party.enabled, db.gf_party.fontOverride, db.gf_party.fontStyle = true, false, nil
db.gf_party.nameColorMode, db.gf_party.nameClassColor = "DEFAULT", false
OpenPage("gf_party")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
mw.core.GF.InvalidateCompiledSpecs("party")
local partyR, partyG, partyB = mw.core.GF.ResolveNameColor("party")
assert(db.gf_party.fontOverride == true and partyR == 0.18 and partyG == 0.37 and partyB == 0.59,
    client .. ": enabling Party own text style shadowed shared custom name color")
db.gf_raid.fontOverride, db.gf_raid.fontStyle = false, nil
db.gf_raid.nameColorMode, db.gf_raid.nameClassColor = "DEFAULT", false
db.gf_mythicraid.fontOverride, db.gf_mythicraid.fontStyle = false, { nameColorMode = true }
db.gf_mythicraid.nameColorMode, db.gf_mythicraid.nameColorR, db.gf_mythicraid.nameColorG, db.gf_mythicraid.nameColorB = "CUSTOM", 0.8, 0.6, 0.4
OpenPage("gf_raid")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
local raidR, raidG, raidB = mw.core.GF.ResolveNameColor("raid")
local mythicR, mythicG, mythicB = mw.core.GF.ResolveNameColor("mythicraid")
assert(raidR == 0.18 and raidG == 0.37 and raidB == 0.59,
    client .. ": materialized Raid DEFAULT shadowed shared custom name color")
assert(mythicR == 0.8 and mythicG == 0.6 and mythicB == 0.4,
    client .. ": enabling Raid own style overwrote Mythic Raid's explicit name color")

-- Turning the broad style on seeds only absent color-owner companions. A
-- deliberate false marker must survive, and an owner changed through the
-- actual editor while the broad style is on must remain local when it is off.
db.gf_party.enabled, db.gf_party.fontOverride = true, false
db.gf_party.fontStyle = { nameClassColor = false }
db.gf_party.nameColorMode, db.gf_party.nameClassColor = "DEFAULT", false
OpenPage("gf_party")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
assert(db.gf_party.fontOverride == true and db.gf_party.fontStyle.nameClassColor == false,
    client .. ": enabling group style changed an existing false color-owner marker")
select(2, EditorRow("colors.player.name")).write("CLASS")
Settle()
assert(db.gf_party.nameColorMode == "CLASS" and db.gf_party.fontStyle.nameColorMode == true,
    client .. ": the group editor did not record its explicit local color edit")
OpenPage("gf_party")
World.FireScript(PageControl("scope.override.enabled"), "OnClick", "LeftButton")
Settle()
assert(db.gf_party.fontOverride ~= true and db.gf_party.fontStyle.nameClassColor == false
    and db.gf_party.nameColorMode == "CLASS" and db.gf_party.fontStyle.nameColorMode == true,
    client .. ": disabling group style erased a pre-existing false or later user-owned color choice")

-- Version 6 stored group shortening under the whole text-style switch. The
-- row's All frames button must release those old keys so it inherits the
-- shared 12-letter limit, including after a later shared edit.
db._msufProfileSchema = 600
local UnitRows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local function NameLength(row) return row.control == "menu2.opt.fonts.global.name.shortening.max.length" end
db.shortenNames, db.general.nameFormat, db.general.shortenNameMaxChars = true, "CUT", 12
db.general.shortenNameClipSide, db.general.shortenNameShowDots = "LEFT", true
db.gf_party.fontOverride, db.gf_party.fontStyle = true, nil
db.gf_party.nameFormat, db.gf_party.nameShortenEnabled, db.gf_party.nameMaxChars = nil, true, 9
db.gf_party.nameClipSide, db.gf_party.nameNoEllipsis = "RIGHT", false
M.SyncExternalHistoryState()
local lengthWidget, lengthRow, lengthEditor = UnitRows.Show(mw, "party", NameLength)
assert(lengthWidget._msuf2CommandAction.get() == 9, client .. ": the saved version 6 Party name length was not shown")
local lengthHolder = assert(lengthEditor.currentRows.widgets[lengthRow.key])
World.FireScript(assert(lengthHolder.styleDefault), "OnClick", "LeftButton")
mw:RunTimers()
local partySharedMax = select(1, mw.core.GF.ResolveNameTruncation("party"))
assert(partySharedMax == 12 and not mw.core.UF.FontKeyOwned(db.gf_party, "nameMaxChars"),
    client .. ": Party did not return to the shared 12-letter length: " .. tostring(partySharedMax)
    .. " general=" .. tostring(db.general.shortenNameMaxChars)
    .. " enabled=" .. tostring(db.shortenNames) .. " format=" .. tostring(db.gf_party.nameFormat)
    .. " ownsFormat=" .. tostring(db.gf_party.fontStyle and db.gf_party.fontStyle.nameFormat)
    .. " runtime=" .. tostring(mw.core.GF.GetConf("party").nameMaxChars)
    .. " / " .. tostring(db.gf_party.fontOverride) .. " / " .. tostring(db.gf_party.fontStyle and db.gf_party.fontStyle.nameShortenEnabled)
    .. " / " .. tostring(db.gf_party.fontStyle and db.gf_party.fontStyle.nameMaxChars))
db.general.shortenNameMaxChars = 14
M.SyncExternalHistoryState()
assert(select(1, mw.core.GF.ResolveNameTruncation("party")) == 14,
    client .. ": Party did not follow the later shared length change")
db.target.fontOverride, db.target.fontStyle = true, nil
db.target.shortenNames, db.target.shortenNameMaxChars = true, 9
local targetLength, targetRow, targetEditor = UnitRows.Show(mw, "target", NameLength)
assert(targetLength._msuf2CommandAction.get() == 9, client .. ": Target did not show its saved version 6 name length")
local targetLengthHolder = assert(targetEditor.currentRows.widgets[targetRow.key])
World.FireScript(assert(targetLengthHolder.styleDefault), "OnClick", "LeftButton")
mw:RunTimers()
mw.core.UF.Config.Refresh()
assert(mw.core.UF.Config.GetSpec("target").text.nameShortenMax == 14
    and not mw.core.UF.FontKeyOwned(db.target, "shortenNameMaxChars"),
    client .. ": Target did not return to the shared length after releasing its version 6 setting")

-- Browsing the font list keeps a way back: the font the list started with stands beside the row, one click returns to it.
local function CheckFontReturn()
    ui = assert(M.EditorPilot.Open("all frames"))
    Settle()
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    local row = EditorRow("font.family")
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting == row then assert(ui:Reveal("all frames", part.key, row)) end
        end
    end
    Settle()
    local list = assert(ui.unitEditorWidgets[row.key], "All frames shows no font list")
    local holder, start, others = list:GetParent(), list:GetValue(), {}
    local startText
    for _, item in ipairs(M.GlobalPage.FontValues(false)) do
        if item.value == start then startText = item.text elseif #others < 2 then others[#others + 1] = item.value end
    end
    assert(#others == 2 and startText, "the world has too few fonts")
    assert(not (holder.backLink and holder.backLink:IsShown()), "an untouched font offers a way back")
    M.CheckpointHistory("fixture", "test:font_fixture")
    local steps = #M.historyUndo
    for _, value in ipairs(others) do list._msuf2OnValueChanged(value) Settle() end
    local link = assert(holder.backLink, "a changed font has no way back")
    assert(link:IsShown() and link._msuf2Label:GetText() == startText, "the way back does not name the first font")
    link:GetScript("OnClick")(link, "LeftButton")
    Settle()
    assert(list:GetValue() == start and mw.env.MSUF_DB.general.fontKey == start and not link:IsShown() and #M.historyUndo == steps + 3,
        "the way back is not one step to the first font")
    assert(M.Undo())
    Settle()
    assert(mw.env.MSUF_DB.general.fontKey == others[2], "undo did not take the way back")
end
CheckFontReturn()

-- "Same as All frames" once gave the group's name format back; a format picked on the page is the group's own again.
db.gf_party.fontOverride, db.gf_party.fontStyle, db.gf_party.nameFormat = true, { nameFormat = false }, nil
OpenPage("gf_party")
Drive(PageControl("name.shortening.format"), "ABBREV")
Settle()
mw.core.GF.InvalidateCompiledSpecs("party")
local partyFormat = mw.core.GF.CompileSpec("party").text.nameFormat
assert(PageValue("name.shortening.format") == "ABBREV" and partyFormat == "ABBREV",
    client .. ": Party's name format picked on the page is not used: " .. tostring(partyFormat))

-- The target frame draws the Target of Target's name inline: a new name color of that unit reaches it at once.
mw.core.UF.Factory.SpawnAll()
db.targettarget.showToTInTargetName, db.targettarget.fontOverride, db.targettarget.nameColorMode = true, true, "DEFAULT"
mw.core.UF.Config.Refresh()
OpenPage("targettarget")
Drive(PageControl("colors.player.name"), "CLASS")
Settle()
assert(mw.core.UF.Config.GetSpec("target").text.inlineToT.totNameClassColor == true,
    client .. ": the Target of Target's new name color did not reach its name in the target frame")

print("menu_fonts_editor_link_smoke " .. client .. ": the Fonts page and the editor read each other's Baseline, Text opacity,"
    .. " Outline, Rendering, Text shadow, Shadow distance and opacity, text colour modes, a unit's and a group scope's name"
    .. " shortening and name format under one saved key and one undo step; Reset on either side clears what the other turned on;"
    .. " the custom-settings switch,"
    .. " Slug and name-format gates answer the same on both sides")
