local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})

local M, db = mw.M, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
-- Unit Frames opens on its All frames tab (the looks) the first time; Player is the next tab.
assert(M.activeKey == "looks_units", "Unit Frames did not open on All frames")
World.FireScript(M.cache.looks_units.looksUI.selector.buttons[2], "OnClick", "LeftButton")
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
-- R3 U3: the editor opens on Player > Health; All frames (with its sample) is one tab away.
assert(M.activeKey == "uf_editor" and ui.scope == "player" and ui.inspectedKey == "Health", "first open is not Player > Health")
-- Owner 2026-12-06: every parts-list group starts closed when the editor opens and on a scope switch, but the one the player
-- opened last in the scope by hand; a group the player opens stays open while they stay on the scope, and a part picked
-- another way opens just its own group (menu_editor_fold_memory_smoke.lua covers the resize, the rebuild and the reload).
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui.listScroll:SetHeight(310)
ui:Layout()
local function Groups()
    local groups = {}
    for _, hit in ipairs(ui.listEntries) do
        if hit.heading then groups[#groups + 1] = hit end
    end
    return groups
end
local function AssertAllClosed(label)
    local headed, groups = {}, Groups()
    assert(#groups > 0, label .. ": no group in the list")
    for _, group in ipairs(groups) do
        assert(group.folded == true, label .. ": group " .. group.heading .. " starts open")
        headed[group.heading] = true
    end
    for _, hit in ipairs(ui.listEntries) do
        if not hit.heading then
            assert(not headed[ui.mod.adapter.PartGroup(hit.part, ui.scope)], label .. ": " .. hit.part.key .. " is listed under a closed group")
        end
    end
end
local function OpenGroups()
    local open = {}
    for _, group in ipairs(Groups()) do
        if not group.folded then open[#open + 1] = group.heading end
    end
    return table.concat(open, ",")
end
local function ClickGroup(name)
    for _, header in ipairs(ui.listHeaders) do
        if header:IsShown() and header.heading == name then
            World.FireScript(header, "OnClick")
            M.Theme.StopAllMenuAnimations()
            return true
        end
    end
    error("no heading " .. name .. " in the " .. ui.scope .. " list")
end
-- The unit editor lists flat home rows (MSUF_Menu2_UnitEditorHomes.lua): no group folds there, so the group checks run on the
-- Frame Defaults list below, which keeps them; the unit list is checked for its rows and its search.
local unitHomes = ui.homes ~= nil
if unitHomes then
    assert(#Groups() == 0 and #ui.listEntries == #ui.homes, "the unit list is not one row per home")
    ui.search:SetText("health")
    World.FireScript(ui.search, "OnTextChanged")
    assert(#ui.matches > 0 and ui.matches[1].part.key ~= nil, "the unit search found nothing")
    ui.search:SetText("")
    World.FireScript(ui.search, "OnTextChanged")
    assert(#Groups() == 0 and #ui.listEntries == #ui.homes, "clearing the search did not bring the home rows back")
end
local defaultsUI = assert(M.EditorPilot.Open("all frames"))
defaultsUI.body:SetSize(1250, 540)
defaultsUI.inspectorPanel:SetSize(380, 470)
defaultsUI.listScroll:SetHeight(310)
defaultsUI:Layout()
mw:RunTimers()
local function SwitchScope(scope)
    local prev = ui
    if scope == "all frames" then
        ui = assert(M.EditorPilot.Open("all frames"))
    else
        ui = assert(M.EditorPilot.Open(scope))
    end
    if prev and prev ~= ui then
        World.FireScript(prev.body, "OnHide")
        World.FireScript(ui.body, "OnShow")
    end
    if ui.body:GetWidth() < 200 then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui.listScroll:SetHeight(310)
        ui:Layout()
    end
    mw:RunTimers()
    return ui
end
SwitchScope("all frames")
assert(ui.scope == "all frames" and ui.sharedSample)
-- All frames lists its ten steps as flat rows too (AF-B1), so no group folds anywhere: its search finds its parts, clearing it
-- brings the step rows back, and the step picked last stays picked across a switch to Player and back.
do
    assert(ui.homes and #Groups() == 0 and #ui.listEntries == #ui.homes, "the All frames list is not one row per step")
    local picked = assert(ui.homes.byKey.Texts, "All frames has no Texts step")
    assert(M.UnitEditorHomes.Open(ui, picked.key))
    mw:RunTimers()
    ui.search:SetText("health")
    World.FireScript(ui.search, "OnTextChanged")
    assert(#ui.matches > 0 and ui.matches[1].part.key ~= nil, "the All frames search found nothing")
    ui.search:SetText("")
    World.FireScript(ui.search, "OnTextChanged")
    assert(#Groups() == 0 and #ui.listEntries == #ui.homes, "clearing the search did not bring the step rows back")
    SwitchScope("player")
    assert(ui.scope == "player" and #Groups() == 0, "All frames' steps leaked into Player")
    SwitchScope("all frames")
    assert(ui.homeKey == picked.key, "a switch back shows the step " .. tostring(ui.homeKey))
end
-- Both lists have a local search, and neither the All / On filters (both list homes).
for _, scope in ipairs({ "player", "all frames" }) do
    SwitchScope(scope)
    assert(ui.partsTitle:IsShown() and ui.search:IsShown(), scope .. ": missing title or local search")
    assert(ui.allFilter:IsShown() == (not ui.homes) and ui.onFilter:IsShown() == (not ui.homes), scope .. ": wrong filters")
    local expected = ui.homes and M.TranslateText("Find in %s"):format(ui.partsTitle:GetText()) or M.TranslateText("Search this page")
    assert(ui.searchHint:GetText() == expected, scope .. ": wrong search hint")
    local _, _, _, _, fieldY = ui.search:GetPointByName("TOPLEFT")
    assert(ui.listTop >= -fieldY + ui.search:GetHeight() + 8, scope .. ": the list overlaps the search field")
    local function Search(text)
        ui.search:SetText(text)
        World.FireScript(ui.search, "OnTextChanged", true)
    end
    local all = #ui.listEntries
    Search("castbar")
    assert(#ui.matches > 0, scope .. ": the search found nothing for a castbar")
    Search("zzzz-no-such-part")
    assert(#ui.matches == 0 and ui.empty:IsShown(), scope .. ": a search without a hit still listed parts")
    Search("")
    assert(#ui.listEntries == all and not ui.empty:IsShown(), scope .. ": clearing the search did not bring the parts back")
end
assert(ui.scope == "all frames")-- Owner 2026-12-06: "Status indicator test mode" and "Status options" drew over the "Parts" header. The list's two text
-- measurers sat at the panel corner under nothing but alpha 0. Nothing the editor shows may be a stray: every shown text
-- has a point, lives in the inspector, the list or the preview, and the list panel's own texts are its known labels.
local function ShownUnder(region, ancestor)
    local inside, frame = false, region
    while frame do
        if frame.shown == false then return false end
        if frame == ancestor then inside = true end
        frame = frame.parent
    end
    return inside
end
local function AssertNoStrayText(label)
    local known = { [ui.partsTitle] = true, [ui.empty] = true, [ui.searchKeys] = true }
    local width = ui.elementPanel:GetWidth()
    for _, frame in ipairs(mw.world.widgets.frames) do
        for _, region in ipairs(frame.regions or {}) do
            local text = region.objectType == "FontString" and region.text
            if text and text ~= "" and ShownUnder(region, ui.body) then
                local where = label .. ": " .. tostring(text)
                assert(#region.points > 0 or region.allPoints, where .. " has no point")
                if frame == ui.elementPanel and not known[region] then
                    local point = region.points[1]
                    assert(point and point.x <= -width, where .. " sits on the parts panel's corner (alpha " .. tostring(region.alpha) .. ")")
                elseif frame ~= ui.elementPanel and (region.alpha or 1) > 0 then
                    assert(ShownUnder(region, ui.inspector) or ShownUnder(region, ui.elementPanel) or ShownUnder(region, ui.previewColumn),
                        where .. " is shown outside the inspector, the list and the preview")
                end
            end
        end
    end
end
for _, scope in ipairs({ "player", "all frames" }) do
    SwitchScope(scope)
    for _, part in ipairs(ui.parts) do
        if not part.sidebarParent then
            assert(ui:SelectPart(part.key) ~= false)
            if part.key == "Status icons" or part.key == "Health" then AssertNoStrayText(scope .. " on " .. part.key) end
        end
    end
    assert(ui:SelectPart("Status icons") ~= false)
    assert(ui:SelectPart(ui.mod.spec.global) ~= false)
    AssertNoStrayText(scope .. " after Status icons")
end
-- No title of any unit part is cut (menu_editor_unit_rows.lua holds the contract; menu_editor_group_scopes_smoke.lua checks the groups).
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local checked = 0
    for _, scope in ipairs({ "player", "all frames" }) do
        SwitchScope(scope)
        for _, part in ipairs(ui.parts) do
            if not part.sidebarParent then
                assert(ui:SelectPart(part.key, true, nil, "all") ~= false)
                checked = checked + Rows.AssertTitlesFit(mw, ui, scope .. " on " .. part.key)
            end
        end
    end
    assert(checked > 0, "the unit editor built no titled row")
end
assert(ui.scope == "all frames")
-- R6: a part picked again lists the entries it listed before. A refresh, a scope change, the page showing again, another tab and
-- a revealed setting end them, and a unit part whose rows follow the preview (geometry) never keeps them.
do
    -- All frames' Whole frame lists nothing since its anchor moved to the frames (AF-B1): Auras, the lead of the Aura icons step
    -- (a step that shows no Health row, so Health is picked in its own step again), is the other pick.
    local global = "Auras"
    local function Pick(key, mode, setting)
        assert(ui:SelectPart(key, false, setting, mode) ~= false)
        return ui.entries
    end
    local function Shape(entries)
        local out = {}
        for i, entry in ipairs(entries) do
            -- All frames' steps also list rows the editor makes itself (a section's tile group, the step foot).
            local item = entry.setting or entry.custom
            out[i] = tostring(entry.heading or item.key or item.savedKey)
        end
        return table.concat(out, "|")
    end
    ui:RefreshSelection() -- the first pick below is a build, whatever the loop above kept
    local health = Pick("Health")
    local basics, total, shape = ui.basicButton:IsShown(), ui.allButton._msuf2Label:GetText(), Shape(health)
    -- Auras and Castbar lead other steps: the marks of the build come back with the entries.
    for _, other in ipairs({ global, "Castbar" }) do
        Pick(other)
        assert(Pick("Health") == health, "a part picked again built its entries anew")
        assert(Shape(ui.entries) == shape and ui.basicButton:IsShown() == basics and ui.allButton._msuf2Label:GetText() == total,
            "the entries or the tab buttons of a part picked again changed after " .. other)
    end
    -- All frames' steps have no Basics and Full list tabs (AF-B1): the asked tab changes nothing.
    assert(Pick("Health", "all") == health and Pick("Health", "basics") == health, "a tab that is gone changed the entries")
    -- What re-reads the saved state ends the entries kept. All frames' steps are homes (AF-B1): a refresh with no write since the
    -- build keeps them (UnitEditorHomes' ViewEntries); after a write (ApplyService's serial, as a native write moves it) it ends them.
    local Apply = mw.core.ApplyService
    local function Wrote() Apply.writeSerial = Apply.writeSerial + 1 end
    local before = Pick("Health")
    ui:RefreshSelection()
    assert(ui.entries == before, "a refresh with no write built the entries anew")
    Wrote()
    ui:RefreshSelection()
    assert(ui.entries ~= before and Shape(ui.entries) == Shape(before), "a refresh after a write kept the entries")
    -- A page switch and the page showing again keep them while nothing was written (the warm reopen costs nothing); a page switch
    -- after a write ends them, and so does a menu data change (below).
    before = ui.entries
    SwitchScope("player")
    SwitchScope("all frames")
    assert(ui.inspectedKey == "Health" and ui.entries == before, "a page switch with no write built the entries anew")
    SwitchScope("player")
    Wrote()
    SwitchScope("all frames")
    assert(ui.inspectedKey == "Health" and ui.entries ~= before, "a page switch after a write kept the entries")
    before = ui.entries
    World.FireScript(ui.body, "OnHide")
    World.FireScript(ui.body, "OnShow")
    Pick(global)
    assert(Pick("Health") == before, "the page showing again with no write built the entries anew")
    -- A menu data change no refresh reached (the Suite loading after the menu) ends them as well.
    before = Pick("Health")
    Pick(global)
    assert(Pick("Health") == before, "a part picked again built its entries anew")
    M.MarkMenuDataDirty()
    Pick(global)
    assert(Pick("Health") ~= before, "a menu data change kept the entries")
    -- A refresh drops a row the page no longer lists; until then the part keeps the list it had.
    local function Lists(entries, setting)
        for _, entry in ipairs(entries) do
            if entry.setting == setting then return true end
        end
        return false
    end
    local gone
    for _, entry in ipairs(ui.entries) do
        if entry.setting then gone = entry.setting break end
    end
    assert(gone, "the part lists no setting")
    local adapter = ui.mod.adapter
    local available = adapter.IsAvailable
    adapter.IsAvailable = function(setting, scope) return setting ~= gone and available(setting, scope) end
    Pick(global)
    assert(Lists(Pick("Health"), gone), "the part did not keep its list until a refresh")
    Wrote()
    ui:RefreshSelection()
    assert(not Lists(ui.entries, gone), "a refresh listed a row that is no longer available")
    adapter.IsAvailable = available
    Wrote()
    ui:RefreshSelection()
    assert(Shape(ui.entries) == shape, "the entries did not come back with the row")
    -- A build under an inspected setting is never the plain one, even when nothing announced the setting.
    local row
    local bare = Pick("Health", "all")
    for _, entry in ipairs(bare) do
        if entry.setting then row = entry.setting break end
    end
    assert(row, "the part lists no setting under All")
    Pick(global)
    ui.inspectedSetting = row
    assert(Pick("Health", "all", row) ~= bare, "an inspected setting got the plain entries")
    assert(Pick(global) and ui.inspectedSetting == nil)
    -- Unit scopes list a geometry row by what its preview shows, which no refresh announces.
    SwitchScope("player")
    local geometry, plain
    for _, part in ipairs(ui.parts) do
        if not part.sidebarParent and part.settings and #part.settings > 0 then
            local follows = false
            -- A home lists its parts' rows together: it follows the preview when one of its parts does.
            local home = ui.homes and ui.homes.primary[part]
            for _, owner in ipairs(home and home.parts or { part }) do
                for _, setting in ipairs(owner.settings or {}) do follows = follows or setting.geometry end
            end
            if follows then geometry = geometry or part else plain = plain or part end
        end
    end
    assert(geometry and plain, "no unit part with and without a geometry row")
    local first = Pick(geometry.key)
    Pick(plain.key)
    if ui.homes then
        -- A home keeps its entries while the preview places the same geometry rows, and lists them anew once it places others.
        assert(Pick(geometry.key) == first, "a home whose preview places the same rows built its entries anew")
        local unitAdapter = ui.mod.adapter
        local field = unitAdapter.PreviewField
        unitAdapter.PreviewField = function(...) return not field(...) end
        Pick(plain.key)
        assert(Pick(geometry.key) ~= first, "a home kept its entries after the preview placed other rows")
        unitAdapter.PreviewField = field
        Pick(plain.key)
        Pick(geometry.key)
    else
        assert(Pick(geometry.key) ~= first, "a part whose rows follow the preview kept its entries")
    end
    local kept = Pick(plain.key)
    Pick(geometry.key)
    assert(Pick(plain.key) == kept, "a unit part with no geometry row built its entries anew")
    SwitchScope("all frames")
    -- A part pick never resolves the saved menu state.
    local ensure, ensured = M.EnsurePersistentMenuState, 0
    M.EnsurePersistentMenuState = function(...)
        ensured = ensured + 1
        return ensure(...)
    end
    Pick("Health")
    Pick(global)
    assert(ensured == 0, "a part pick resolved the saved menu state")
    M.EnsurePersistentMenuState = ensure
    -- A part pick sends the inspector to the top, and one that is there already moves nothing.
    local scroll, moved, set = ui.inspectorPanel, 0, ui.inspectorPanel.SetVerticalScroll
    scroll.SetVerticalScroll = function(self, value)
        moved = moved + 1
        return set(self, value)
    end
    ui.inspectorChild:SetHeight(2000)
    scroll:_msuf2RefreshScrollBar()
    set(scroll, 150)
    assert(scroll:GetVerticalScroll() == 150)
    Pick("Health")
    assert(scroll:GetVerticalScroll() == 0 and moved == 1, "a part pick did not send the inspector to the top")
    Pick(global)
    assert(moved == 1, "a part pick at the top still scrolled the inspector")
    scroll._msuf2SmoothScrollTarget = 90
    M.Theme.ScrollToTop(scroll)
    assert(moved == 2 and scroll._msuf2SmoothScrollTarget == nil, "a smooth scroll under way was not stopped at the top")
    scroll.SetVerticalScroll = set
    -- A row, and the outline of the shared dummy, that come back to the spot they hold are not anchored again.
    local cleared = 0
    local function Count(frame)
        local clear = frame.ClearAllPoints
        frame.ClearAllPoints = function(self, ...)
            cleared = cleared + 1
            return clear(self, ...)
        end
    end
    Pick("Health")
    local rows = 0
    for frame in pairs(ui.currentRows.visible) do
        rows = rows + 1
        Count(frame)
    end
    assert(rows > 0, "the part shows no row")
    ui:RefreshSelection()
    assert(cleared == 0, "a row that kept its spot was anchored again")
    local sample = ui.sharedSample
    sample:ShowPart("Health")
    Count(sample.outline)
    sample:ShowPart("Health")
    assert(cleared == 0, "the outline was anchored again on the frame it outlines")
end
-- Frame Defaults has its own one-entry selector. Exercise the real unit tabs below.
SwitchScope("target")
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui.listScroll:SetHeight(310)
function ui.listScroll:GetVerticalScrollRange()
    return math.max(0, ui.listChild:GetHeight() - self:GetHeight())
end

for _, tab in ipairs(ui.selector.values) do
    local scope = tab.value
    if scope ~= "all frames" and not tab.page then
        assert(M.Open("uf_" .. scope))
        mw:RunTimers()
        assert(ui.scope == scope and M.activeKey == "uf_editor")
        assert(M.CastbarGCDBarSupported() or not ui.partByKey["GCD bar"], "empty GCD section")
        assert(ui.unitBox:IsVisible() and ui.unitBox.key == scope, "wrong native preview for " .. scope)
        for _, name in ipairs({ "Anchor", "Visibility", "Opacity", "HP Text", "Power Text", "Texture layer", "Texture 2", "Texture 3" }) do
            assert(ui.partByKey[name], "missing scoped inspector " .. scope .. "/" .. name)
        end
        if scope == "target" then
            local function Listed(setting)
                for _, entry in ipairs(ui.entries) do if entry.setting == setting then return true end end
            end
            local conf = db.target
            local show, left, center, right = conf.showHP, conf.textLeft, conf.textCenter, conf.textRight
            conf.showHP, conf.textLeft, conf.textCenter, conf.textRight = true, "NONE", "NONE", "CURRENT"
            for _, mode in ipairs({ "CURRENT", "CURPERCENT" }) do
                if mode ~= "CURRENT" then
                    for _, entry in ipairs(ui.entries) do
                        local row = entry.setting
                        if row and row.textSlot == "right" and row.control:match("%.slot%.mode$") then
                            ui.unitEditorWidgets[row.key]._msuf2CommandAction.set(mode)
                            break
                        end
                    end
                    mw:RunTimers()
                    assert(conf.textRight == mode)
                end
                assert(ui:SelectPart("HP Text", false))
                -- A home lists the slots in sections of their own, closed until opened.
                if ui.homes then
                    ui.inspectorPanel:SetSize(380, 3000)
                    ui:Layout()
                    World.OpenSections(ui)
                    mw:RunTimers()
                end
                local count = 0
                for _, entry in ipairs(ui.entries) do
                    local row = entry.setting
                    if row and row.control:match("%.slot%.size$") then
                        local slider = assert(ui.unitEditorWidgets[row.key])
                        assert(slider:IsEnabled() == (row.textSlot == "right"), "inactive unit font size " .. row.textSlot)
                        count = count + 1
                    elseif row and row.savedKey == "target.healthTextDecimals" then
                        assert(ui.unitEditorWidgets[row.key]:IsEnabled() == (mode == "CURPERCENT"), "unit decimals without percentage")
                        count = count + 1
                    end
                end
                assert(count == 4, "incomplete unit text controls")
            end
            conf.showHP, conf.textLeft, conf.textCenter, conf.textRight = show, left, center, right
            for _, kind in ipairs({ "hp", "power" }) do
                for _, slot in ipairs({ "Left", "Center", "Right" }) do
                    local handle = assert(mw.core.UFPreviewSelection.FindHandle(ui.unitBox, kind .. slot))
                    assert(M.EditorPreview.Open(ui.unitBox, handle, "click"))
                    local row = ui.inspectedSetting
                    assert(row and row.savedKey == scope .. "." .. kind .. "Text" .. slot .. "FontSize",
                        "wrong unit slot " .. kind .. slot)
                    local first
                    -- R3 U5: the override switch of a governed part leads it; the clicked slot's slider is the first real setting.
                    if ui.homes then
                        -- A home reveals the clicked slot in its own section (Left, Center, Right), its value choice above its size.
                        local section = M.UnitEditorHomes.SectionOf(ui.homes, ui.partByKey[ui.inspectedKey], row)
                        assert(Listed(row) and section and section.label == slot, "wrong first unit slider")
                    else
                        for _, entry in ipairs(ui.entries) do
                            if entry.setting and not entry.setting.ownLookCopy then first = entry.setting break end
                        end
                        assert(first == row and ui.partTitle:GetText():find(M.Tr(slot), 1, true), "wrong first unit slider")
                    end
                    local partner
                    for i, entry in ipairs(ui.entries) do
                        local at = ui.entries[i + (ui.homes and -1 or 1)]
                        if entry.setting == row then partner = at and at.setting break end
                    end
                    assert(partner and partner.textSlot == row.textSlot and partner.control:match("%.slot%.mode$"),
                        "the selected preview text lost its matching value dropdown")
                    local dropdown = assert(ui.unitEditorWidgets[partner.key])
                    assert(dropdown._msuf2Title:GetText() == partner.label and partner.label:find(M.Tr(slot), 1, true),
                        "slot title was lost when the dropdown painted its current value")
                    assert(partner.label:find(M.Tr("None"), 1, true), "missing choice to clear just this slot")
                    -- The parts list names its text master "All" and lists bar opacity outside the folds; a home row is the text's
                    -- home (its sub-line names the positions) and the list has no folds.
                    if not ui.homes then
                        local hit = assert(M.EditorShellPanels.List.ShowPart(ui, ui.partByKey[ui.inspectedKey]))
                        assert(hit.presence and hit.presence.allText and hit.presence.allText:IsShown()
                            and hit.presence.allText:GetText() == M.Tr("All"), "text master must identify all positions")
                        local direct = 0
                        for _, item in ipairs(ui.listEntries) do
                            if item.heading then break end
                            if item.part == ui.partByKey.Opacity then direct = direct + 1 end
                        end
                        assert(direct == 1, "bar opacity needs one direct row outside the folds")
                    end
                    if slot == "Right" then
                        local left = mw.core.UFPreviewSelection.FindHandle(ui.unitBox, kind .. "Left")
                        left:Show()
                        handle:Show()
                        assert(M.PreviewSelectionBar.SelectHandle(ui.unitBox, left))
                        assert(ui:Reveal(scope, ui.inspectedKey, row) and ui.unitBox._selectedHandle == handle,
                            "search marked the wrong unit slot")
                    end
                end
            end
            -- A context link opens the existing field in this scope. It must not be another control.
            for _, jump in ipairs({
                { "Text settings", "Name font size", "nameFontSize" },
                { "Health", "Health bar opacity", "hpBarAlpha" },
                { "Power", "Power bar opacity", "powerBarAlpha" },
            }) do
                assert(ui:SelectPart(jump[1]))
                if ui.homes then
                    -- A home lists the field in its own section, so no link leads there: a reveal of this scope's row does.
                    local field
                    for _, part in ipairs(ui.parts) do
                        for _, row in ipairs(part.settings) do
                            if not field and row.savedKey == scope .. "." .. jump[3] and ui:Reveal(scope, part.key, row) then field = row end
                        end
                    end
                    assert(field, jump[2])
                else
                    local link
                    for _, button in ipairs(ui.actionButtons) do
                        if button:IsShown() and button.action.label == jump[2] then link = button end
                    end
                    World.FireScript(assert(link, jump[2]), "OnClick", "LeftButton")
                end
                assert(ui.inspectedSetting and ui.inspectedSetting.savedKey == scope .. "." .. jump[3],
                    jump[1] .. " missed the field in its current scope")
            end
            local name = assert(mw.core.UFPreviewSelection.FindHandle(ui.unitBox, "name"))
            assert(ui:SelectPart("Name and texts", true, nil, "all"))
            assert(M.EditorPreview.Open(ui.unitBox, name, "click"))
            assert((ui.homes or ui.inspectorMode == "basics") and ui.inspectedSetting and ui.inspectedSetting.savedKey == scope .. ".nameFontSize",
                "the name in the preview did not open its size")
            -- A part with no preview handle clears the old selection and names the new part.
            local left = assert(mw.core.UFPreviewSelection.FindHandle(ui.unitBox, "hpLeft"))
            local bar = ui.unitBox._msuf2SelectionBar
            for _, key in ipairs({ "Whole frame", "Anchor", "Opacity", "Visibility", "Health" }) do
                left:Show() -- a part switch can zoom the preview back to Fit, and that re-render hides a handle shown by hand
                assert(M.PreviewSelectionBar.SelectHandle(ui.unitBox, left) and ui.unitBox._selectedHandle == left)
                assert(ui:SelectPart(key) ~= false)
                assert(ui.unitBox._selectedHandle == nil, "the preview kept HP left text on " .. key)
                -- A home names itself for a part with no mark on the preview, and the bar sizes the frame while no element is selected.
                local home = ui.homes and ui.homes.byKey[ui.homeKey]
                local shown = bar.label:GetText()
                assert(bar.sizeLook and shown == "Size (only " .. M.CopyPlan.Label(scope) .. ")"
                    or not bar.sizeLook and (shown == M.Tr(key) or home and shown == M.Tr(home.label)),
                    "wrong selection bar name on " .. key)
                assert(bar.axisW:IsShown() and bar.axisH:IsShown() and bar.axisW.title:GetText() == "Width"
                    and bar.axisH.title:GetText() == "Height" and bar.frameSize == M.UnitFrameSize,
                    "wrong W/H fields on " .. key)
            end
            -- Combat refuses the selection change; SelectPart's nil there is not an answer about the route.
            left:Show()
            assert(M.PreviewSelectionBar.SelectHandle(ui.unitBox, left))
            M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED")
            ui:SelectPart("Anchor")
            M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
            assert(ui.unitBox._selectedHandle == left, "a part change in combat cleared the selection")
        end
        if scope == "targettarget" or scope == "focustarget" or scope == "pettarget" then
            -- These frames have no aura parts: a click on an aura handle neither posts a request nor re-opens the scope.
            local request, inspected, found = mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest, ui.inspectedKey, 0
            for _, key in ipairs({ "auraBuffs", "auraDebuffs", "auraCustom1" }) do
                local handle = mw.core.UFPreviewSelection.FindHandle(ui.unitBox, key)
                if handle then
                    found = found + 1
                    assert(mw.core.UFPreviewViewHandles.OpenPreviewHandleSettings(handle, "click") == false,
                        scope .. ": an aura handle click opened settings")
                    assert(mw.core.PublicGlobals.MSUF_EM2_MenuFocusRequest == request and ui.inspectedKey == inspected
                        and M.activeKey == "uf_editor" and not (M.unitAuraTabSelection and M.unitAuraTabSelection[scope]),
                        scope .. ": an aura handle click posted a request or moved the editor")
                end
            end
            assert(found > 0, scope .. ": no aura handle to click")
        end
        local part = assert(ui.partByKey["Whole frame"])
        assert(part.presence.savedKey == scope .. ".enabled")
        assert(ui:Reveal(scope, part.key, part.presence))
        local button = assert(ui.unitEditorWidgets[part.presence.key])
        -- The frame's switch sits on the pinned row of the parts list, or on the Whole frame row of the home list.
        local holder = ui.homes and ui.visibleByKey and ui.visibleByKey["Whole frame"] or not ui.homes and ui.pinned
        assert(holder and button:GetParent() == holder and button:IsVisible() and button:IsEnabled())
        local old = button._msuf2CommandAction.get()
        local sibling = scope == "target" and "player" or "target"
        local before = db[sibling].enabled
        button:Click("LeftButton")
        mw:RunTimers()
        assert(db[scope].enabled == not old and db[sibling].enabled == before, "left frame switch wrote another scope")
        button:Click("LeftButton")
        mw:RunTimers()
        assert(db[scope].enabled == old)
        if old == false then
            local texts = assert(ui.partByKey["Name and texts"])
            local name
            for _, row in ipairs(texts.settings) do if row.savedKey == scope .. ".showName" then name = row break end end
            assert(name and ui:Reveal(scope, texts.key, name))
            mw:RunTimers()
            local widget = assert(ui.unitEditorWidgets[name.key])
            local original = db[scope].showName
            assert(not widget:IsEnabled() or widget._msuf2AppliedEnabled == false, "disabled frame allowed editing")
            widget._msuf2CommandAction.set(not original)
            assert(db[scope].showName == original, "disabled frame changed a saved setting")
        end
        World.FireScript(ui.headerAction, "OnClick", "LeftButton")
        assert(ui.copyPopup.GetPopup():IsVisible(), "missing copy popup for " .. scope)
        ui.copyPopup.Hide()
    end
end

-- Scroll the real element list so the normal row-pool and click handlers are exercised.
local function LeftSwitch(part, setting)
    M.EditorShellPanels.List.ShowPart(ui, part)
    for i, hit in ipairs(ui.listEntries) do
        if hit.part == part and (hit.switch == setting or setting == part.presence and not hit.setting) then
            local y = math.max(0, (i - 2) * 24)
            ui.listScroll:SetVerticalScroll(y)
            World.FireScript(ui.listScroll, "OnVerticalScroll", y)
            for _, row in ipairs(ui.listRows) do
                if row:IsVisible() and row.hit == hit and row.presence:IsVisible() then return row.presence end
            end
        end
    end
    if ui.homes then
        -- A part that is not its home's list switch switches inside its home (a tile, a section heading or a row).
        assert(ui:Reveal(ui.scope, part.key, setting), "unrevealed switch " .. setting.key)
        mw:RunTimers()
        local button = ui.unitEditorWidgets and ui.unitEditorWidgets[setting.key]
        if button and button:IsVisible() then return button end
    end
    error("missing left switch: " .. setting.key)
end

-- Both directions name the frame, the affected indicator and its new state, including when switching it off.
do
    SwitchScope("player")
    local level = assert(ui.partByKey["status:level"])
    local feedback, previous = nil, M.ShowHistoryFeedback
    M.ShowHistoryFeedback = function(label) feedback = label end
    local before = ui.mod.adapter.Presence(level, "player")
    for _, shown in ipairs({ not before, before }) do
        feedback = nil
        LeftSwitch(level, level.presence):Click("LeftButton")
        mw:RunTimers()
        assert(ui.mod.adapter.Presence(level, "player") == shown)
        local named = M.Tr("Player") .. ", " .. level.presence.label .. ": "
            .. M.Tr(shown and "Off" or "On") .. " -> " .. M.Tr(shown and "On" or "Off")
        assert(feedback == named, "wrong level toggle feedback: " .. tostring(feedback))
    end
    M.ShowHistoryFeedback = previous
end
local remembered = M.SupportsFrameScope("focus") and "focus" or "target"
SwitchScope(remembered)
assert(M.Open("home") and M.Open("unitframes"))
assert(ui.scope == remembered and M.activeKey == "uf_editor", "frame selection lost when opening the editor again")
SwitchScope("target")
mw:RunTimers()
local layers = { ui.partByKey["Texture layer"], ui.partByKey["Texture 2"], ui.partByKey["Texture 3"] }
local fields = {}
for _, part in ipairs(layers) do
    local setting = assert(part.presence)
    local field = assert(setting.savedKey:match("^target%.(.+)$"))
    fields[#fields + 1] = field
    local before = mw.core.ProfileFields.CopySnapshot(db.target)
    local button = LeftSwitch(part, setting)
    assert(button:IsEnabled())
    local shown = button:GetChecked() == true
    button:Click("LeftButton")
    mw:RunTimers()
    assert(db.target[field] == not shown, "wrong texture slot: " .. field)
    for _, sibling in ipairs(layers) do
        local key = sibling.presence.savedKey:match("^target%.(.+)$")
        assert(key == field or db.target[key] == before[key], "changed sibling slot " .. key)
    end
    assert(M.Undo())
    mw:RunTimers()
    assert(mw.env.MSUF_DB.target[field] == before[field], "undo did not restore " .. field)
    assert(M.Redo())
    mw:RunTimers()
    db = mw.env.MSUF_DB
    assert(db.target[field] == not shown, "redo did not restore " .. field)
end
assert(#fields == 3)
for _, lane in ipairs({ "Buffs", "Debuffs" }) do
    local part = assert(ui.partByKey[lane])
    local setting = assert(part.presence, "missing lane visibility for " .. lane)
    local button = LeftSwitch(part, setting)
    local before = ui.mod.adapter.Presence(part, "target")
    button:Click("LeftButton")
    mw:RunTimers()
    assert(ui.mod.adapter.Presence(part, "target") == not before, "native lane toggle: " .. lane)
end
local statuses = assert(ui.partByKey["status:raidmarker"] or ui.partByKey["status:leader"])
local status = assert(statuses.presence)
local switch = LeftSwitch(statuses, status)
local old = switch:GetChecked() == true
switch:Click("LeftButton")
mw:RunTimers()
assert(ui.mod.adapter.Presence(statuses, "target", status) == not old, "wrong status switch")

assert(M.EditorPilot.RevealResult("uf_target", { controlId = "menu2.uf_target.unit.basics.enabled", settingKey = "target.enabled" }))
assert(M.activeKey == "uf_editor" and ui.scope == "target" and ui.inspectedKey == "Whole frame")
assert(mw.core.PublicGlobals.MSUF_OpenPage("uf_player") and M.activeKey == "uf_editor" and ui.scope == "player")
assert(mw.core.PublicGlobals.MSUF_SwitchMirrorPage("uf_target") and M.activeKey == "uf_editor" and ui.scope == "target")

-- R3 U10: a group of one part is a plain list row (no heading, no counts); the ON filter keeps it while its switch is on.
local function Listed(part)
    for _, hit in ipairs(ui.listEntries) do if hit.part == part and not hit.heading then return hit end end
end
for _, key in ipairs(unitHomes and { "Power", "Portrait" } or {}) do
    -- The homes have no On filter: the part's switch turns it off and on again where the list shows it.
    local part = assert(ui.partByKey[key])
    local before = ui.mod.adapter.Presence(part, ui.scope)
    for _, want in ipairs({ not before, before }) do
        LeftSwitch(part, assert(part.presence)):Click("LeftButton")
        mw:RunTimers()
        assert(ui.mod.adapter.Presence(part, ui.scope) == want, key .. " switch did not apply")
    end
end
for _, key in ipairs(unitHomes and {} or { "Power", "Portrait" }) do
    local part = assert(ui.partByKey[key])
    local setting = assert(part.presence)
    local button = LeftSwitch(part, setting)
    if not button:GetChecked() then button:Click("LeftButton"); mw:RunTimers() end
    assert(ui:SelectPart(part.key))
    World.FireScript(ui.onFilter, "OnClick", "LeftButton")
    assert(Listed(part), "ON lost " .. key)
    button = LeftSwitch(part, setting)
    assert(button:IsVisible() and button:GetChecked(), key .. " could not be switched off")
    button:Click("LeftButton")
    mw:RunTimers()
    assert(ui.onOnly and not Listed(part) and ui.inspectedKey == "Whole frame", key .. " left an empty row or old inspector")
    World.FireScript(ui.allFilter, "OnClick", "LeftButton")
    assert(Listed(part), "All lost " .. key)
    button = LeftSwitch(part, setting)
    assert(button:IsVisible() and not button:GetChecked())
    button:Click("LeftButton")
    mw:RunTimers()
end

if not unitHomes then
    World.FireScript(ui.onFilter, "OnClick", "LeftButton")
    assert(ui:SelectPart("Health", false, nil, "basics"))
    assert(ui.onOnly and ui.inspectedKey == "Health" and ui.inspector:IsVisible(), "off gloss hid the active Health part")
    World.FireScript(ui.allFilter, "OnClick", "LeftButton")

    -- R5 U18: the parts list filter reads "On" (the saved key is onOnly, which the word does not touch).
    assert(ui.onFilter._msuf2Label:GetText() == M.Tr("On") and ui.allFilter._msuf2Label:GetText() == M.Tr("All"))
end
-- R5 U7: the editor's search lists the hits under their part's heading; a part's literal label matches come before its
-- synonym-only ones, which stop at three; Up, Down and Enter walk the hits and never stop on a heading.
do
    local LITERAL = 4500
    local function Search(text)
        ui.search:SetText(text)
        World.FireScript(ui.search, "OnTextChanged", true)
    end
    local function HomeOf(hit)
        if hit.home then return hit.home.key end
        local section = hit.setting and M.UnitEditorHomes.SectionOf(ui.homes, hit.part, hit.setting)
        return section and section.home.key
    end
    local function Walk(query)
        Search(query)
        local current, synonyms, seen, literals, headings = nil, {}, {}, {}, 0
        for index, entry in ipairs(ui.listEntries) do
            if entry.heading then
                headings = headings + 1
                local lead = ui.listEntries[index + 1]
                if unitHomes then
                    -- The homes list the hits under their home's heading (the home's own row first when it matched).
                    assert(entry.homeKey and ui.homes.byKey[entry.homeKey] and lead and not lead.heading and HomeOf(lead) == entry.homeKey,
                        query .. ": a heading does not lead its home's hits")
                    current = entry.homeKey
                else
                    assert(entry.partKey and ui.partByKey[entry.partKey] and lead and not lead.heading and lead.part.key == entry.partKey,
                        query .. ": a heading does not lead its part's hits")
                    current = entry.partKey
                end
            else
                assert(entry.row == index, query .. ": a hit does not know its list row")
                if entry.setting then
                    assert((unitHomes and HomeOf(entry) or entry.part.key) == current, query .. ": a hit sits outside its heading")
                    -- Literal hits and their order are per part in both lists; the synonym cap is per heading.
                    local part = entry.part.key
                    if entry.score >= LITERAL then
                        assert(not seen[part], query .. ": a literal hit follows a synonym-only hit in " .. part)
                        literals[part] = (literals[part] or 0) + 1
                    else
                        seen[part], synonyms[current] = true, (synonyms[current] or 0) + 1
                        assert(synonyms[current] <= 3, query .. ": more than three synonym-only hits in " .. current)
                    end
                end
            end
        end
        for index, hit in ipairs(ui.matches) do
            assert(not hit.heading and ui.listEntries[hit.row] == hit and (index == 1 or ui.matches[index - 1].row < hit.row))
        end
        return headings, synonyms, literals
    end
    local headings, _, literals = Walk("font size")
    assert(headings > 3 and literals["HP Text"] == 3 and literals["Power Text"] == 3, "font size is not grouped under its parts")
    assert(ui.searchKeys:GetText() == M.Tr("Up/Down, Enter, Esc"), "key hint: " .. tostring(ui.searchKeys:GetText()))
    local _, synonyms = Walk("font")
    local capped
    for _, count in pairs(synonyms) do capped = capped or count == 3 end
    assert(capped, "no part reached the three synonym-only hits")

    Search("font size")
    local hits, crossed = ui.matches, 0
    assert(ui.cursor == 1 and #hits > 4)
    local function Current(i)
        assert(ui.cursor == i and ui.matches[i] == hits[i], "the arrow keys left the hit list")
        local lit = 0
        for _, row in ipairs(ui.listRows) do
            if row:IsShown() and row.active then
                lit = lit + 1
                assert(row.hit == hits[i], "the highlight sits on another row")
            end
        end
        assert(lit == 1, "the highlight is not on exactly one row")
    end
    for i = 2, #hits do
        World.FireScript(ui.search, "OnArrowPressed", "DOWN")
        Current(i)
        if hits[i].row - hits[i - 1].row > 1 then crossed = crossed + 1 end
    end
    World.FireScript(ui.search, "OnArrowPressed", "DOWN")
    assert(crossed > 3 and ui.cursor == #hits, "Down stopped short of the last hit or never crossed a heading: " .. crossed)
    for i = #hits - 1, 1, -1 do
        World.FireScript(ui.search, "OnArrowPressed", "UP")
        Current(i)
    end
    -- Enter opens the hit's part on its row.
    local wanted
    for index, hit in ipairs(hits) do if hit.part.key == "Power Text" and hit.setting and not wanted then wanted = index end end
    for _ = 2, assert(wanted) do World.FireScript(ui.search, "OnArrowPressed", "DOWN") end
    World.FireScript(ui.search, "OnEnterPressed")
    assert(ui.inspectedKey == "Power Text" and ui.inspectedSetting == hits[wanted].setting, "Enter opened another part or row")
    -- A search heading opens its part and shows no fold arrow; the list's own group headings keep theirs.
    Search("font size")
    local header, textHome
    for _, hit in ipairs(ui.matches) do if hit.part.key == "HP Text" then textHome = textHome or HomeOf(hit) end end
    for _, candidate in ipairs(ui.listHeaders) do
        if candidate:IsShown() and (unitHomes and candidate.homeKey == textHome or not unitHomes and candidate.partKey == "HP Text") then
            header = candidate
        end
    end
    assert(header and not (header.arrow and header.arrow:IsShown()), "the search heading is missing or folds")
    World.FireScript(header, "OnClick", "LeftButton")
    if unitHomes then
        assert(ui.homeKey == textHome, "a search heading did not open its home")
    else
        assert(ui.inspectedKey == "HP Text", "a search heading did not open its part")
    end
    Search("")
    for _, candidate in ipairs(ui.listHeaders) do
        -- The homes list has no group headings once the search is cleared.
        if candidate:IsShown() then
            assert(not unitHomes and not candidate.partKey and candidate.arrow:IsShown(), "a group heading lost its fold arrow")
        end
    end
    assert(ui:SelectPart("Whole frame", false))
end

local function CheckAccordion(unit)
    assert(ui:SetScope(unit))
    local parts = ui.partByKey
    for _, name in ipairs({ "HP Text", "Power Text", "Texture layer", "Texture 2", "Texture 3" }) do
        assert(parts[name] and parts[name].presence, unit .. "/" .. name)
    end
    local dispel = unit == "player" or unit == "target" or unit == "focus" or unit == "boss" or unit == "arena"
    assert((parts.Dispel and parts.Dispel.presence ~= nil or false) == dispel)
    assert((parts["Dispel Symbol"] and parts["Dispel Symbol"].presence ~= nil or false) == dispel)
    for _, s in ipairs(parts["Whole frame"].settings) do
        assert(s.section ~= "transparency" and s.section ~= "load_conditions" and s.section ~= "anchoring")
    end
    local owners = {}
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings) do
            if s.section == "transparency" then assert(part.key == "Opacity") end
            if s.prepareKind == "unitTextureLayer" then assert(part.textureSlot == tonumber(s.prepareValue:sub(1,1))) end
            if s.control:match("%.status%.selected%.enabled$") then assert(part.status == s.status and part.presence == s) end
            assert(not owners[s], "duplicate editor row")
            owners[s] = part
        end
    end
    -- The homes have no Basics: a home shows every row with its sections open.
    local function OpenHome(name)
        assert(ui:SelectPart(name, not unitHomes, nil, not unitHomes and "basics" or nil))
        if unitHomes then
            ui.inspectorPanel:SetSize(380, 3000)
            ui:Layout()
            World.OpenSections(ui)
            mw:RunTimers()
        end
    end
    OpenHome("Portrait")
    local placement
    for _, e in ipairs(ui.entries) do
        placement = placement or e.setting and e.setting.savedKey == unit .. ".portraitPlacement"
        assert(unitHomes or not e.setting or not e.setting.layer)
    end
    assert(placement, "portrait placement missing from Basics: " .. unit)
    local portraitRows = {}
    for i, entry in ipairs(ui.entries) do
        if entry.setting then portraitRows[entry.setting.savedKey] = i end
    end
    local width = portraitRows[unit .. ".portraitWidth"]
    assert(width and portraitRows[unit .. ".portraitHeight"] == width + 1,
        unit .. " portrait should expose Width and Height together under Size mode")
    if unitHomes then
        assert(not (ui.allButton and ui.allButton:IsShown()), "a home still offers Full list")
    else
        assert(ui:SelectPart("Portrait", true, nil, "all"))
        local collapsed
        for _, e in ipairs(ui.entries) do if e.disclosure and not e.expanded then collapsed = true end end
        assert(collapsed and ui.allButton:IsShown() and ui.allButton._msuf2Label:GetText() == M.Tr("Full list"),
            "R3 U6: the tab reads Full list")
    end
    local function Basics(name)
        OpenHome(name)
        local fields, n, own = {}, 0, {}
        for _, s in ipairs(ui.partByKey[name].settings) do own[s] = true end
        local function Count(row)
            -- R3 U5: the override switch leading a governed part is not one of the promoted Basics fields.
            -- A home holds more parts than this one: count only this part's rows.
            if row and not row.ownLookCopy and (not unitHomes or own[row]) then
                n = n + 1
                fields[row.savedKey:match("([^.]+)$")] = true
                fields[row.control:match("([^.]+)$")] = true
                if ui.allButton:IsShown() then assert(row.basicRank and not row.layer, name .. " promoted an advanced control") end
            end
        end
        for _, entry in ipairs(ui.entries) do
            -- A home section's own switch sits on its heading.
            Count(entry.setting or unitHomes and entry.heading and entry.switch or nil)
            -- A styled section's rows are its tile group's.
            local holder = unitHomes and entry.custom and ui.currentRows.widgets[entry.custom.key]
            for _, tile in ipairs(holder and holder.entries or {}) do Count(tile.setting) end
        end
        local limit = (name == "Buffs" or name == "HP Text") and 8 or name == "Power Text" and 7 or 6
        assert(unitHomes or n <= limit, unit .. "/" .. name .. " Basics has " .. n .. " fields")
        return fields
    end
    -- An advanced field stays out of Basics; a home shows it too (in its section), so this holds only for the parts list.
    local function Advanced(fields, key) return unitHomes or not fields[key] end
    local fonts = Basics("Text settings")
    assert(fonts.fontMonochrome and fonts.textBackdrop and fonts.fontTextAlpha and Advanced(fonts, "fontShadowDistance"))
    for _, key in ipairs({ "HP Text", "Power Text" }) do
        local text = Basics(key)
        assert(ui.previewFootHint:IsShown() and ui.previewFootHint:GetText() == M.Tr("Center is a slot. Drag text in the preview."),
            "explain how to move text slots")
        assert(text.mode and text.size and Advanced(text, "separator") and Advanced(text, "hide_percent"))
        if key == "HP Text" then
            assert(text.healthTextDecimals and text.hpFullValueShort, unit .. ": health format missing in Basics")
        else
            assert(text.powerFullValueShort, unit .. ": power format missing in Basics")
        end
    end
    if parts.Buffs and parts.Buffs.presence then
        local auras = Basics("Buffs")
        for _, key in ipairs({ "onlyMine", "icon-size", "max-icons", "buffShowCooldownText", "buffShowStackCount" }) do
            assert(auras[key], unit .. ": Buffs lost " .. key)
        end
        assert(Advanced(auras, "layer"))
    end
    if parts.Castbar and parts.Castbar.presence then
        local cast = Basics("Castbar")
        assert(cast.height and cast.width_mode and Advanced(cast, "frame_layer") and Advanced(cast, "show_interrupt_source"))
    end
    if parts["Castbar icon"] then
        local icon = Basics("Castbar icon")
        assert(icon.msuf2_castbar_icon_size and icon.msuf2_castbar_icon_position and Advanced(icon, "msuf2_castbar_icon_zoom"))
    end
    assert(ui:SelectPart("Whole frame", false))
    if unitHomes then
        -- A home lists its parts' rows itself, so it has no links to related parts; the frame size sits under the preview
        -- (checked above). No action strip offers Move on screen.
        for key, widget in pairs(ui.currentRows and ui.currentRows.widgets or {}) do
            for _, b in ipairs(key:match("^actions:") and widget.box and widget.box.buttons or {}) do
                assert(not (b:IsShown() and b.action and b.action.label == "Move on screen"), unit .. ": a home offers Move on screen")
            end
        end
        for _, item in ipairs(ui.listEntries) do assert(not item.part or item.part.key ~= "Aura lists") end
        return
    end
    local actions = {}
    for _, button in ipairs(ui.actionButtons) do
        if button:IsShown() then actions[button.action.label] = button end
    end
    -- UX12 D2: the toolbar's Edit Mode Off/On is the one way into Edit Mode.
    assert(not actions["Move on screen"], unit .. ": Whole frame still offers Move on screen")
    World.FireScript(assert(actions["Health bar"]), "OnClick", "LeftButton")
    assert(ui.inspectedKey == "Health")
    for _, from in ipairs({ "Health", "Anchor" }) do
        assert(ui:SelectPart(from))
        local link
        for _, b in ipairs(ui.actionButtons) do
            if b:IsShown() and b.action.label == "Width & height" then link = b end
        end
        local edit = ui.unitBox._msuf2SelectionBar.editW
        local focused, highlighted
        edit.SetFocus = function() focused = true end
        edit.HighlightText = function() highlighted = true end
        World.FireScript(assert(link, "no size shortcut from " .. from), "OnClick", "LeftButton")
        assert(ui.inspectedKey == "Whole frame")
        if M.UnitPage.FrameEnabled(unit) then
            assert(edit:IsEnabled())
            assert(focused and highlighted, unit .. ": missing width focus from " .. from)
        else
            assert(not focused, unit .. ": disabled field took focus")
        end
        edit.SetFocus, edit.HighlightText = nil, nil
    end
    for _, item in ipairs(ui.listEntries) do assert(not item.part or item.part.key ~= "Aura lists") end
    if ui.partByKey["Stack spacing"] then
        for _, from in ipairs({ "Whole frame", "Anchor" }) do
            assert(ui:SelectPart(from, false))
            local link
            for _, button in ipairs(ui.actionButtons) do
                if button:IsShown() and button.action.label == "Stack spacing" then link = button end
            end
            World.FireScript(assert(link, unit .. ": missing spacing link from " .. from), "OnClick", "LeftButton")
            assert(ui.inspectedKey == "Stack spacing")
        end
    end
end
for _, tab in ipairs(ui.selector.values) do if tab.value ~= "all frames" and not tab.page then CheckAccordion(tab.value) end end
-- R4-F U14: Status icons lists one test switch (the advanced twin stays hidden for search), and a status handle opens its own part.
local function CheckStatusRouting(unit)
    assert(ui:SetScope(unit))
    local box = assert(ui.unitBox, unit .. ": no unit preview")
    local icons = ui.partByKey["Status icons"]
    if icons then
        local shown, twins = 0, 0
        for _, s in ipairs(icons.settings) do
            if s.savedKey == unit .. ".stateIconsTestMode" then
                if s.editorTwin then twins = twins + 1 else shown = shown + 1 end
            end
        end
        assert(shown == 1 and twins >= 1, unit .. ": Status icons shows " .. shown .. " test rows, " .. twins .. " hidden twins")
    end
    local clicked = 0
    for key, handle in pairs(box.statusHandles) do
        local id = mw.core.UFPreview.Model.NormalizeStatusPreviewId(key)
        local wanted = id == "elite" and "eliteicon" or id
        local spec = M.UnitPage.FindStatusSpec(unit, wanted) -- falls back to the first status when this unit has none
        if spec and spec.value == wanted and ui.partByKey["status:" .. wanted] then
            ui:SelectPart("Whole frame", false)
            assert(M.EditorPreview.Open(box, handle, "click"), unit .. "/" .. key .. ": the handle opened nothing")
            assert(ui.inspectedKey == "status:" .. spec.value, unit .. "/" .. key .. " opened " .. tostring(ui.inspectedKey))
            clicked = clicked + 1
            if key == "elite" then assert(ui.inspectedKey == "status:eliteicon", unit .. ": Elite handle skipped its part") end
        end
    end
    return clicked
end
local eliteUnits = 0
for _, tab in ipairs(ui.selector.values) do
    if tab.value ~= "all frames" and not tab.page then
        local count = CheckStatusRouting(tab.value)
        if tab.value == "target" or tab.value == "focus" or tab.value == "boss" then
            assert(count > 0 and ui.partByKey["status:eliteicon"], tab.value .. ": no routed status handles")
            eliteUnits = eliteUnits + 1
        end
    end
end
-- Vanilla has no focus frame and Vanilla and TBC have no boss frames: the units this client has must all be checked.
local eliteWanted = (client == "Vanilla" and 1) or (client == "TBC" and 2) or 3
assert(eliteUnits == eliteWanted, "Elite routing checked " .. eliteUnits .. " of target, focus and boss")
assert(not M.navButtons.auras3_styling, "duplicate Auras rail item")
-- Frame Defaults is no rail item of its own: it is behind Unit Frames > All frames > Customize every detail.
assert(not M.navButtons.frame_defaults and M.pages.looks_units, "Frame Defaults is not behind the All frames tab")
SwitchScope("all frames")
-- All frames' steps have no Basics and Full list tabs (AF-B1): its Bar color step lists each row once.
assert(M.UnitEditorHomes.Open(ui, "Bar color"))
mw:RunTimers()
World.OpenSections(ui)
local seen, listed = {}, 0
for _, entry in ipairs(ui.entries) do
    if entry.setting then
        listed = listed + 1
        assert(not seen[entry.setting.key], "the Bar color step repeats a row")
        seen[entry.setting.key] = true
    end
end
assert(listed > 0, "the Bar color step lists no row")
-- The castbar's two textures sit side by side in the Texture step, each writing its own field; no castbar color is a row there
-- (the dots of its sections set them), and the Castbar step's sections fold.
local function CheckCastbarTextures()
    local fill, background
    for _, row in ipairs(ui.partByKey.Castbar.settings) do
        if row.savedKey == "general.castbarTexture" then fill = row end
        if row.savedKey == "general.castbarBackgroundTexture" then background = row end
    end
    assert(fill and background and ui:Reveal("all frames", "Castbar", fill) and ui.homeKey == "Texture",
        "both castbar textures must be in the Texture step")
    World.OpenSections(ui)
    local previous
    for _, entry in ipairs(ui.entries) do
        local row = entry.setting
        if row == background then assert(previous == fill, "castbar textures are split") end
        assert(not (row and row.color), "a castbar color is listed beside its dots")
        previous = row
    end
    for _, setting in ipairs({fill, background}) do
        ui.revealSetting = setting.key
        M.EditorShellPanels.Inspector.PaintRows(ui)
        local button = assert(ui.unitEditorWidgets[setting.key])
        assert(button._msuf2Title:GetText() == M.Tr(setting == fill and "Foreground texture" or "Castbar background texture"))
        local field = setting == fill and "castbarTexture" or "castbarBackgroundTexture"
        local other = setting == fill and "castbarBackgroundTexture" or "castbarTexture"
        local prior = db.general[other]
        local choice = button._msuf2CommandAction.get() == "Blizzard" and "Solid" or "Blizzard"
        button._msuf2OnValueChanged(choice)
        assert(db.general[field] == choice and db.general[other] == prior, "wrong castbar texture changed")
    end
    assert(M.UnitEditorHomes.Open(ui, "Castbar"))
    mw:RunTimers()
    local folds = false
    for _, entry in ipairs(ui.entries) do
        assert(not (entry.setting and entry.setting.color), "a castbar color is listed beside its dots")
        folds = folds or entry.disclosure
    end
    assert(folds, "the Castbar step does not fold")
end
CheckCastbarTextures()
local appearanceModel = M.AurasParts.Model
local appearanceId = "menu2.auras3_styling.auras.style.appearance.icon-style.styleborderenabled"
do
    local part = assert(ui.partByKey.Auras)
    for _, removed in ipairs({ "Buffs", "Debuffs", "Defensive Buffs", "Dots on target", "External Defensives" }) do
        assert(not ui.partByKey[removed], "Frame Defaults must consolidate " .. removed .. " into Auras")
    end
    M.EditorShellPanels.List.ShowPart(ui, part)
    local button
    for _, row in ipairs(ui.listRows) do
        if row:IsVisible() and row.hit.part == part and not row.hit.setting then button = row break end
    end
    World.FireScript(assert(button, "Auras"), "OnClick", "LeftButton")
    assert(ui.inspectedKey == "Auras")
    local count, shape, skin = 0, nil, nil
    for _, setting in ipairs(part.settings) do
        if setting.control:find(".appearance.icon-style.", 1, true) then
            assert(setting.prepareValue == "buff" and setting.globalAuraStyle == true)
            count = count + 1
        elseif setting.control:match("auras3%-icon%-shape$") then shape = setting
        elseif setting.control:match("%.icon%-skin%.default$") then skin = setting end
    end
    assert(count == 7 and shape and skin and ui:Reveal("all frames", "Auras", shape))
    assert(ui.unitEditorWidgets[shape.key] and not ui.unitEditorWidgets[shape.key]._msuf2EditorTool)
    -- The Aura icons step sets the icon border and shadow colors on the dots of a section heading (UnitEditorHomes' SectionDots).
    local palette
    for _, button in ipairs(ui.homeDotButtons or {}) do
        for _, source in ipairs(button.dots.sources) do
            if source.label == "Icon border and shadow colors" then palette = palette or button end
        end
    end
    -- The inspector paints only the rows in view: a tall one paints every heading of the step.
    ui.inspectorPanel:SetHeight(20000)
    ui.inspectorPanel:SetVerticalScroll(0)
    M.EditorShellPanels.Inspector.PaintRows(ui)
    assert(palette and palette:IsVisible() and palette._msuf2ThreeDotTextures[3]:IsShown()
        and not (palette._msuf2Label and palette._msuf2Label:IsShown()), "no dots set the icon border and shadow colors")
    ui.inspectorPanel:SetHeight(470)
    ui:Paint()
    assert(M.EditorPilot.RevealResult("auras3_styling", {controlId=appearanceId, prepareKind="auraStyleContainer", prepareValue="buff"}))
    local previous = appearanceModel.ReadSharedAppearanceBool("buff", "styleBorderEnabled", false)
    local toggle = ui.unitEditorWidgets[ui.inspectedSetting.key]
    World.FireScript(toggle, "OnClick", "LeftButton")
    local styles = db.auras3.shared.appearanceIconStyles
    for _, choice in ipairs(M.SHARED_AURA_STYLE_CONTAINER_VALUES) do
        local kind = choice.value
        assert(styles[kind] and styles[kind].styleBorderEnabled == not previous, "global Icon Border must sync " .. kind)
    end
    World.FireScript(toggle, "OnClick", "LeftButton")
end
assert(not M.EditorPilot.RevealResult("auras3_styling", {controlId=appearanceId, prepareKind="auraStyleContainer", prepareValue="unknown"}))
assert(not M.EditorPilot.RevealResult("auras3_buffs", {controlId=appearanceId:gsub("auras3_styling", "auras3_buffs"),
    prepareKind="auraStyleContainer", prepareValue="debuff"}))
for _, kind in ipairs({ "buff", "debuff" }) do
    local page = "auras3_" .. kind .. "s"
    assert(M.EditorPilot.RevealResult(page, {controlId="menu2." .. page .. ".auras.style.lane." .. kind .. ".auras3-icon-shape"}))
    assert(ui.inspectedSetting.prepareValue == "buff" and ui.inspectedSetting.globalAuraStyle)
    for _, frame in ipairs({ "buffs", "debuffs" }) do
        assert(M.EditorPilot.RevealResult(page, {controlId="menu2." .. page .. ".auras.style.appearance.blizzard-aura-frames.hide-" .. frame}))
    end
    if kind == "buff" then
        assert(M.EditorPilot.RevealResult(page, {controlId="menu2." .. page .. ".auras.style.appearance.native-flow.weapon-enchants"}))
    end
end
local motion = "menu2.auras3_styling.auras.style.appearance."
assert(not M.EditorPilot.RevealResult("auras3_styling", {controlId=motion .. "debuff.animate-new-icons",
    prepareKind="auraStyleContainer", prepareValue="buff"}))
if client == "Mainline" then
    assert(M.EditorPilot.RevealResult("auras3_styling", {controlId=motion .. "externals.animate-new-icons"}))
    assert(ui.inspectedSetting.savedKey == "auras3.shared.animateNewIcons")
end
SwitchScope("player")
local cfg = mw.env.MSUF_DB.player
cfg.hpBarAlpha, cfg.hpBgAlpha, cfg.powerBarAlpha, cfg.powerBarBgAlpha = .85, .44, .65, .35
cfg.oocFadeEnabled, cfg.oocFadeAlpha = true, .45
local opacity = assert(ui.partByKey.Opacity)
assert(ui.mod.adapter.Presence(opacity, "player") and cfg.opacityEnabled == nil, "existing profile did not inherit opacity")
local function CompareAlpha(on)
    local spec = assert(mw.core.UF.Config.CompileSpec("player", {}))
    assert(spec.alpha.hpAlpha == (on and .85 or 1) and spec.power.alpha == (on and .65 or 1))
    assert(spec.health.background.a == (on and .44 or 1) and spec.power.background.a == (on and .35 or 1))
    assert(spec.alpha.oocFade == on)
end
CompareAlpha(true)
local check = LeftSwitch(opacity, opacity.presence)
check:Click("LeftButton")
assert(ui.inspectedKey == "Opacity" and cfg.opacityEnabled == false)
CompareAlpha(false)
do
    local palette = M.EditorSpecs.Palette(ui.partByKey["Whole frame"])({ unit = "player", ui = ui }).resource
    local targets = palette.getTargets()
    assert(#targets == 2, "missing power color or background")
    for _, target in ipairs(targets) do
        assert(target.hasOpacity == false, "Whole frame exposed disabled power opacity")
        local saved = target.captureState()
        target.setRGB(.22, .45, .68, .23)
        assert(cfg.powerBarAlpha == .65 and cfg.powerBarBgAlpha == .35, "disabled slider wrote saved power opacity")
        target.setRGB(.22, .45, .68)
        local r, g, b = target.getRGB()
        assert(r == .22 and g == .45 and b == .68, "disabled opacity blocked RGB")
        target.restoreState(saved)
    end
end
assert(cfg.hpBarAlpha == .85 and cfg.hpBgAlpha == .44 and cfg.powerBarAlpha == .65 and cfg.oocFadeAlpha == .45)
if unitHomes then
    -- The homes have no Turn on button and no links to related parts: the part's switch turns it on again as one undo step.
    local steps = M.GetHistoryState().undoCount
    LeftSwitch(opacity, opacity.presence):Click("LeftButton")
    assert(ui.mod.adapter.Presence(opacity, "player") == true, "the switch did not restore opacity")
    CompareAlpha(true)
    assert(M.GetHistoryState().undoCount == steps + 1, "the switch is not one undo step")
    assert(M.Undo() and cfg.opacityEnabled == false, "undo did not turn the switch off again")
else
    assert(ui.headingActions["Health bar"] == ui.actionButtons[1] and ui.headingActions["Power bar"] == ui.actionButtons[2])
    -- Off: the part says so once, and its "Turn on" brings the switch back as one undo step.
    local turnOn = assert(ui.turnOnButton, "the off part has no Turn on button")
    assert(ui.actionsNote:IsShown() and ui.actionsNote:GetText() == "Bar opacity is off." and ui.actionsHeight > 0, "the off note is missing")
    assert(turnOn._msuf2Label:GetText() == "Turn on" and turnOn:IsShown() and turnOn:IsEnabled())
    for _, button in ipairs(ui.actionButtons) do assert(button ~= turnOn, "Turn on took a shared action slot") end
    local steps = M.GetHistoryState().undoCount
    turnOn:Click("LeftButton")
    assert(cfg.opacityEnabled == true and M.GetHistoryState().undoCount == steps + 1, "Turn on is not one undo step")
    assert(not ui.actionsNote:IsShown() and not turnOn:IsShown() and ui.actionsHeight == 0, "the off note stayed after Turn on")
    assert(M.Undo() and cfg.opacityEnabled == false and ui.actionsNote:IsShown(), "undo of Turn on did not bring the note back")
end
LeftSwitch(opacity, opacity.presence):Click("LeftButton")
CompareAlpha(true)
assert(ui.actionsHeight == 0, "opacity colors added a separate button row")
do
    for _, key in ipairs({ "hpBgAlpha", "powerBarBgAlpha" }) do
        local row
        for _, entry in ipairs(opacity.settings) do
            if entry.savedKey == "player." .. key then row = entry end
        end
        assert(row and ui:Reveal("player", "Opacity", row), key)
        local slider = ui.unitEditorWidgets[row.key]
        local field = slider.editBox
        local was = cfg[key]
        field:SetText("83")
        World.FireScript(field, "OnEnterPressed")
        World.FireScript(slider, "OnValueChanged", slider:GetValue())
        assert(math.abs(cfg[key] - .83) < .00001, key .. " rounded 83% to " .. tostring(cfg[key]))
        slider._msuf2StepButtons[2]:Click("LeftButton")
        assert(math.abs(slider:GetValue() - .84) < .00001, key .. " has no single percentage steps")
        assert(M.Undo() and cfg[key] == was, key .. " opacity undo")
    end
end
local function CheckOpacityLinks(scope)
    local opened, given, picker = nil, nil, M.Widgets.OpenContextColors
    M.Widgets.OpenContextColors = function(_, opts, targets) opened, given = opts, targets end
    for _, spec in ipairs({ { "health", "Health bar" }, { "resource", "Power bar" } }) do
        local id = "menu2.uf_" .. scope .. ".section.transparency.colors." .. spec[1]
        assert(M.EditorPilot.RevealResult("uf_" .. scope, { controlId = id }))
        local link
        if unitHomes then
            -- A home has the bar's colors behind the dots of a heading (Widgets_ContextColors' rule), with the colors of the
            -- section they sit on in one picker.
            link = assert(M.EditorPilot.ActionButton(ui, id), "no opacity color dots in the home: " .. id)
            assert(link:IsVisible() and M.UnitEditorHomes.DotsHas(link, id) and link._msuf2ThreeDotTextures[3]:IsShown())
            local source
            for _, s in ipairs(link.dots.sources) do if s.control == id then source = s end end
            assert(source and ui.homeKey == spec[2] and ui.actionsHeight == 0, "opacity color outside its bar heading: " .. id)
            for _, button in ipairs(ui.homeActionButtons or {}) do
                assert(not (button:IsVisible() and (button.action.control == id or M.Widgets.IsColorAction(button.action))),
                    "opacity colors added a separate button row: " .. id)
            end
            if link.dots.sources[2] then
                opened, given = nil, nil
                link:Click("LeftButton")
                assert(opened and opened.historySource == "editor:colors:" .. scope .. ":" .. link.dots.part.key, "wrong combined history: " .. id)
                local labels = {}
                for _, target in ipairs(given or {}) do labels[target.label] = true end
                for _, target in ipairs(source.targets()) do assert(labels[target.label], id .. " lost " .. tostring(target.label)) end
                -- Combined dots supply their own title and history. Exercise the contributing link's options as well.
                opened = nil
                M.UnitEditorHomes.Focus(ui, ui.partByKey.Opacity)
                source.click(link)
            else
                opened = nil
                link:Click("LeftButton")
            end
        else
            link = assert(ui.headingActions[spec[2]])
            assert(link:IsVisible() and link._msuf2ThreeDotTextures[3]:IsShown() and not link._msuf2Label:IsShown())
            assert(link.action.control == id and link:GetPoint(1) == "TOPRIGHT" and ui.actionsHeight == 0)
            opened = nil
            link:Click("LeftButton")
        end
        assert(opened and opened.historySource == "menu:unit-alpha-" .. spec[1] .. "-colors" and opened.context().unit == scope, id)
        assert(#opened.getTargets() > 0, id)
    end
    M.Widgets.OpenContextColors = picker
end
CheckOpacityLinks("pet")
CheckOpacityLinks("player")
local function CheckWholePalette(scope)
    SwitchScope(scope)
    assert(ui:SelectPart("Whole frame"))
    local sizeHint = ui.previewFootHint:IsShown() and ui.previewFootHint:GetText() == M.Tr("Width (W) and height (H) below the preview.")
    assert(not sizeHint, "redundant frame dimensions hint " .. scope)
    if ui.homes and M.UnitPage.FrameEnabled(scope) then
        assert(ui.unitBox._msuf2SelectionBar.frameSize == M.UnitFrameSize, "missing size controls " .. scope)
    end
    local palette
    if ui.homes then
        -- A home shows the frame's palette as the dots of a heading of its Whole frame home.
        for _, button in ipairs(ui.homeDotButtons or {}) do
            if button:IsVisible() and button.dots.part.key == "Whole frame" then palette = button end
        end
        assert(palette, "missing whole frame palette " .. scope)
    else
        palette = assert(ui.headerPalette, "missing whole frame palette " .. scope)
        assert(palette:IsVisible() and palette:GetParent() == ui.inspector and palette._msuf2ThreeDotTextures[3]:IsShown())
    end
    local targets, open = nil, M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, colors) targets = colors end
    palette:Click("LeftButton")
    M.Widgets.OpenColorContextPicker = open
    assert(targets and #targets >= 2 and ui.scope == scope and ui.inspectedKey == "Whole frame", "whole palette did not open for " .. scope)
end
-- All frames' Whole frame lists no row since its anchor moved to the frames (AF-B1): every color its palette offered (class color,
-- bar background tint, power color, power background, default font color) is behind the dots of a step and writes the same color.
local function CheckSharedPalette()
    SwitchScope("all frames")
    local old = M.ResolveContextColorReferences({ "health.current", "health.background.current", "power.current",
        "bar.power_background", "font.global" }, { healthMode = "GLOBAL", scope = "shared" })
    assert(#old == 5, "the old All frames palette offers " .. #old .. " colors")
    local general, kept = M.EnsureDB().general, {}
    for key, value in pairs(general) do kept[key] = value end
    local found = {}
    local function Near(a, b) return math.abs(a - b) < 0.002 end
    -- Read while the dots' step is open: a row's color writes only while its part is the one in focus.
    local function Check(targets)
        for _, target in ipairs(old) do
            for _, other in ipairs(targets or {}) do
                if other._msuf2ContextColorId == target._msuf2ContextColorId then found[target] = true end
            end
            -- A row of the same saved color (Power background, the default font color) is found by what it writes.
            for _, other in ipairs(targets or {}) do
                if not found[target] and other.setRGB then
                    local r, g, b = other.getRGB()
                    other.setRGB(0.123, 0.456, 0.789)
                    local tr, tg, tb = target.getRGB()
                    found[target] = Near(tr, 0.123) and Near(tg, 0.456) and Near(tb, 0.789) or nil
                    other.setRGB(r, g, b)
                end
            end
        end
    end
    local open, palette = M.Widgets.OpenContextColors, M.Widgets.OpenEditorPalette
    M.Widgets.OpenContextColors = function(_, _, targets) Check(targets) end
    M.Widgets.OpenEditorPalette = function(_, _, sources)
        for _, source in ipairs(sources) do Check(source.getTargets and source.getTargets()) end
    end
    -- The inspector paints only the rows in view: a tall one paints every heading of a step.
    ui.inspectorPanel:SetHeight(20000)
    for _, home in ipairs(ui.homes) do
        M.UnitEditorHomes.Open(ui, home.key)
        mw:RunTimers()
        ui.inspectorPanel:SetVerticalScroll(0)
        M.EditorShellPanels.Inspector.PaintRows(ui)
        for _, button in ipairs(ui.homeDotButtons or {}) do
            if button:IsVisible() and button:IsEnabled() then button:Click("LeftButton") end
        end
    end
    ui.inspectorPanel:SetHeight(470)
    M.Widgets.OpenContextColors, M.Widgets.OpenEditorPalette = open, palette
    for key in pairs(general) do general[key] = nil end
    for key, value in pairs(kept) do general[key] = value end
    ui:Paint()
    for _, target in ipairs(old) do assert(found[target], "no step's dots offer " .. target.label) end
end
CheckSharedPalette()
CheckWholePalette("pet")
CheckWholePalette("player")
assert(M.EditorPilot.RevealResult("uf_player", {controlId="menu2.uf_player.auras.unit-workspace.lane.buff.blacklist.add-manual",
    prepareKind="unitAuraWorkspace", prepareValue="buff_blacklist"}))
assert(ui.inspectedKey == "Buffs" and ui.auraListEntry and ui.auraListTool.scroll:IsVisible())
local palette = M.CreateNavSearchPalette(M.frame, M.nav.searchBox)
local function Result(page, exact)
    return palette:OpenResult({ key = page, label = "exact setting", exactTarget = exact }, "exact setting")
end
M.gfScope = "party"
local bars = { controlId = "menu2.opt.bars.global.gloss.health.enabled", settingKey = "gf_raid.healthGlossEnabled",
    prepareKind = "barsScope", prepareValue = "gf_raid" }
assert(Result("opt_bars", bars))
local groupUI = M.cache.gf_editor.editorUI
assert(M.activeKey == "gf_editor" and groupUI.scope == "raid" and groupUI.inspectedSetting.savedKey == bars.settingKey)
assert(Result("gf_layout", { controlId = "menu2.gf_layout.group.field.width", prepareKind = "groupScope", prepareValue = "raid" }))
assert(groupUI.scope == "raid" and groupUI.inspectedSetting.savedKey == "gf_raid.width")
local invalidGroup = { controlId = "menu2.gf_layout.group.field.petswidth", settingKey = "gf_raid.petsWidth",
    prepareKind = "groupScope", prepareValue = "bogus" }
assert(not Result("gf_layout", invalidGroup) and groupUI.scope == "raid")
bars.prepareValue = "gf_party"
assert(not Result("opt_bars", bars), "conflicting exact search result opened a setting")
assert(M.activeKey == "gf_editor" and groupUI.scope == "raid" and groupUI.inspectedSetting.savedKey == "gf_raid.width")
-- Both preview search links must reach their own setting, even with no visible gear.
for page, target in pairs({
    uf_player = { "classpower", "Class resource" }, uf_arena = { "arenatrinket", "Status icons" },
}) do
    if M.UnitPage.UNIT_PAGES[page] then
        local id = "menu2." .. page .. ".unit.preview.handle." .. target[1] .. ".open_settings"
        assert(Result(page, { controlId = id }), id)
        local opened = M.cache.uf_editor.editorUI
        assert(opened.scope == page:sub(4) and opened.inspectedKey == target[2], id .. " selected " .. tostring(opened.inspectedKey))
        if page == "uf_arena" then
            assert(opened.inspectedSetting and opened.inspectedSetting.savedKey == "arena.showTrinket", id)
        end
    end
end
-- R4-F: a cold editor opened onto a part selects that part's preview handle at once; the first render must not trail the select.
M.InvalidatePage()
assert(M.Open("uf_player"))
local coldUI = assert(M.cache.uf_editor.editorUI)
for _, pair in ipairs({ { "HP Text", "hpRight" }, { "Class resource", "classPower" }, { "Portrait", "portrait" }, { "Castbar", "castbar" } }) do
    local part, handle = pair[1], pair[2]
    assert(coldUI:SelectPart(part, true))
    local selected = coldUI.unitBox._selectedHandle
    assert(selected and selected._key == handle, "cold open of " .. part .. " selected " .. tostring(selected and selected._key))
end
-- A home says which frames it reaches, and All frames leads to the same section of one frame without changing a value.
do
    -- The fixture resolves no opposing anchors: a page built new gets its size here.
    local function Fit(page)
        page.body:SetSize(1250, 540)
        page.inspectorPanel:SetSize(380, 470)
        page:Layout()
        mw:RunTimers()
        return page
    end
    Fit(coldUI)
    assert(coldUI:SetScope("target") and coldUI:SelectPart("Portrait", true))
    mw:RunTimers()
    assert(coldUI.scopeLine:GetText() == "Applies to: Target", "one frame's section reads " .. tostring(coldUI.scopeLine:GetText()))
    assert(not coldUI.oneFrame, "one frame offers the way to one frame")
    local open, entries, pick = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, list, _, onSelect) entries, pick = list, onSelect return true end
    local before, steps = M.DeepCopy(mw.env.MSUF_DB), #M.historyUndo
    local wanted = { ["Bar color"] = "Health bar", Texture = "Health bar", Font = { target = "Whole frame", party = "Whole group" },
        ["Border and shape"] = "Borders and highlights", Texts = "Health text", Portrait = "Portrait", ["Aura icons"] = "Buffs",
        Castbar = "Castbar", ["Status icons"] = "Status icons", ["Absorbs and effects"] = "Health bar" }
    for step, home in pairs(wanted) do
        for _, scope in ipairs({ "target", "party" }) do
            local all = Fit(assert(M.EditorPilot.Open("all frames")))
            assert(M.UnitEditorHomes.Open(all, step))
            mw:RunTimers()
            assert(all.scopeLine:GetText() == "Applies to: " .. (step == "Castbar" and "Unit Frames" or "Unit Frames and Group Frames"),
                step .. " reads " .. tostring(all.scopeLine:GetText()))
            World.FireScript(all.oneFrame, "OnClick", "LeftButton")
            local offered = {}
            for _, entry in ipairs(entries) do offered[entry.value] = true end
            assert(offered.target and (offered.party == true) == (step ~= "Castbar") and not offered["all frames"], "wrong frames for " .. step)
            if offered[scope] then
                pick(scope)
                mw:RunTimers()
                local one = Fit(M.cache[scope == "party" and "gf_editor" or "uf_editor"].editorUI)
                assert(M.activeKey == one.ctx.key and one.scope == scope and one.homeKey == (type(home) == "table" and home[scope] or home),
                    step .. " opened " .. tostring(one.scope) .. " " .. tostring(one.homeKey))
                assert(one.scopeLine:GetText() == "Applies to: " .. M.CopyPlan.Label(scope))
            end
        end
    end
    M.Widgets.OpenDropdown = open
    assert(#M.historyUndo == steps and mw.core.ProfileFields.Equal(before, mw.env.MSUF_DB), "the way to one frame changed the profile")
end
print("PASS native frame tabs, left switches, scope isolation, copy, texture undo and exact search: " .. client)
