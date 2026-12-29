-- menu_editor_homes_smoke.lua <root> <client> [red-rule | red-setting | red-group-rule | red-group-setting]
-- The unit editor and the Group Frames editor (Party, Raid, Mythic raid, Priority frames) list homes (several small parts merged into
-- one row each). No setting may get lost: on every unit frame and group of the client every available setting (twins apart) is
-- shown in exactly one home, tab and section, and that place is the checked arrangement (tools/fixtures/menu-editor-homes/
-- expected.tsv and expected-groups.tsv, made from homes.tsv). Then the editors themselves: every home opens, every section opens and
-- builds its rows, a preview pick and a search hit land in the right home, tab and section, the section and list switches write what
-- their rows write, the tile seam paints a styled section as one entry, the group buff filter tiles write the filter, and all six
-- column orders and the stacked layout keep the open home, tab, sections and scroll.
-- red-rule / red-group-rule drop one rule and red-setting / red-group-setting add a setting no rule names: each must fail (the check
-- is shown red that way).
local root, client, red = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
assert(M.Open("home"))
mw:RunTimers()
local Homes, Data, GroupData = assert(M.UnitEditorHomes), assert(M.UnitEditorHomesData), assert(M.GroupEditorHomesData)
local mod, gmod = M.EditorShell.Module("unitframes"), M.EditorShell.Module("groupframes")
local adapter, gadapter = mod.adapter, gmod.adapter
assert(adapter.Homes == Homes.For, "the unit editor has no homes")
-- All frames lists its ten steps (menu_all_frames_steps_smoke checks them against their own list).
local steps = M.EditorShell.Module("framedefaults").adapter.Homes
steps = steps and steps("all frames")
assert(gadapter.Homes and steps and #steps == 10 and steps[1].step == 1, "Group Frames list homes, All frames its ten steps")
assert(gadapter.Homes("pets") == nil and gadapter.Homes("friendlyBoss") == nil, "Pets and Allied bosses keep their owner rows")

if red == "red-rule" or red == "red-group-rule" then
    local rules = (red == "red-rule" and Data or GroupData).rules[red == "red-rule" and "Health" or "Buffs"]
    local path = next(rules)
    rules[path] = rules[path]:gsub("%S+$", "")
end

------------------------------------------------------------------ the arrangement
local function Expected(name)
    local expected, pairs_ = {}, {}
    local fixture = assert(io.open(root .. "/tools/fixtures/menu-editor-homes/" .. name, "rb"))
    for line in fixture:lines() do
        line = line:gsub("\r$", "")
        if line:sub(1, 6) == "pairs\t" then
            for pair in line:sub(7):gmatch("%S+") do pairs_[#pairs_ + 1] = pair end
        elseif line ~= "" and line:sub(1, 1) ~= "#" then
            local part, suffix, field, home, tab, section, ids = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t(.*)$")
            assert(part, "bad fixture line " .. line)
            for id in ids:gmatch("%d+") do
                local pair = pairs_[tonumber(id)]
                expected[pair] = expected[pair] or {}
                expected[pair][part .. "\t" .. suffix .. "\t" .. field] = home .. "/" .. tab .. "/" .. section
            end
        end
    end
    fixture:close()
    return expected
end
local function Identity(part, s, scope)
    local suffix = (s.control or ""):gsub("^menu2%.", "", 1):gsub("^uf_" .. scope .. "%.", "", 1)
    return part.key .. "\t" .. suffix .. "\t" .. ((s.savedKey or ""):match("([^.]+)$") or "")
end
local function Where(section)
    return section.home.key .. "/" .. (section.tab and section.tab.label or "") .. "/" .. section.name
end

local scopes, checked, homesSeen = {}, 0, 0
for _, scope in ipairs(mod.registry.Scopes()) do
    if scope ~= "all frames" and M.SupportsFrameScope(scope) then scopes[#scopes + 1] = scope end
end
local gscopes = {}
for _, scope in ipairs({ "party", "raid", "mythicraid", "priority" }) do
    if gadapter.Homes(scope) then gscopes[#gscopes + 1] = scope end
end
-- Every setting of a scope in exactly one home and section, the place the fixture names.
local function CheckArrangement(owner, expected, scope, probe)
    local want = assert(expected[client .. ":" .. scope], "no expectation for " .. client .. ":" .. scope)
    local list = assert(owner.Homes(scope))
    if probe and scope == probe.scope then
        local part = list.partByKey[probe.part]
        part.settings[#part.settings + 1] = { key = "menu2.new_unknown", control = "menu2.new_unknown", savedKey = probe.saved,
            kind = "toggle", label = "New unknown", page = probe.page }
    end
    local seen, shown = {}, {}
    for _, home in ipairs(list) do
        homesSeen = homesSeen + 1
        for _, item in ipairs(Homes.Settings({ homes = list, scope = scope }, home)) do
            shown[item.setting] = (shown[item.setting] or 0) + 1
            assert(item.section.home == home, scope .. ": " .. tostring(item.setting.savedKey) .. " is listed by a home it is not in")
        end
    end
    for _, part in ipairs(owner.Parts(scope)) do
        for _, s in ipairs(part.settings) do
            if not s.editorTwin and owner.IsAvailable(s, scope) then
                local id = Identity(part, s, scope)
                local section = Homes.SectionOf(list, part, s)
                assert(section, client .. " " .. scope .. ": no rule for " .. id:gsub("\t", " | ") .. " (" .. tostring(s.label) .. ")")
                assert(shown[s] == 1, client .. " " .. scope .. ": " .. id:gsub("\t", " | ") .. " is shown " .. tostring(shown[s]) .. " times")
                local place = want[id]
                assert(place, client .. " " .. scope .. ": " .. id:gsub("\t", " | ") .. " is not in the checked arrangement")
                assert(Where(section) == place, client .. " " .. scope .. ": " .. id:gsub("\t", " | ") .. " is in " .. Where(section)
                    .. ", the arrangement says " .. place)
                assert(not seen[id], client .. " " .. scope .. ": two settings are " .. id)
                seen[id], checked = true, checked + 1
            end
        end
    end
    for id, place in pairs(want) do
        assert(seen[id], client .. " " .. scope .. ": " .. id:gsub("\t", " | ") .. " (" .. place .. ") is not offered any more")
    end
end
local expected = Expected("expected.tsv")
for _, scope in ipairs(scopes) do
    CheckArrangement(adapter, expected, scope, red == "red-setting"
        and { scope = "player", part = "Health", saved = "player.newUnknown", page = "uf_player" })
end
assert(not red or red:find("^red%-group"), "the " .. tostring(red) .. " probe passed")
local unitChecked = checked
local gexpected = Expected("expected-groups.tsv")
for pair in pairs(gexpected) do
    local scope = pair:match("^" .. client .. ":(.+)$")
    assert(not scope or gadapter.Homes(scope), client .. " " .. tostring(scope) .. ": the group has an expectation but no homes")
end
for _, scope in ipairs(gscopes) do
    CheckArrangement(gadapter, gexpected, scope, red == "red-group-setting"
        and { scope = "party", part = "Health", saved = "gf_party.newUnknown", page = "gf_layout" })
end
assert(not red, "the " .. tostring(red) .. " probe passed")

------------------------------------------------------------------ the editor
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local function Open(scope)
    local ui = Rows.Open(mw, scope)
    -- Tall enough that one paint builds every listed row and every home row.
    ui.inspectorPanel:SetSize(380, 60000)
    ui.listScroll:SetHeight(2000)
    ui:Paint()
    return ui
end
local function Refresh(ui)
    ui.refreshEditorControls = true
    ui:Paint()
    mw:RunTimers()
end
local function HeadingFrame(ui, entry)
    local cache = ui.currentRows
    return (entry.section and cache.disclosures or cache.headers)[entry.heading]
end
local sections, rowsBuilt, switches, tabsOpened, ownSwitches, loneTabs = 0, 0, 0, 0, 0, 0
local function OpenEverySection(ui, home, where)
    local open = Homes.OpenState(ui, home)
    for _, entry in ipairs(ui.entries) do
        if entry.disclosure then open[entry.heading] = true end
    end
    Refresh(ui)
    World.OpenSections(ui) -- Also expand the nested prediction and aura controls.
    for _, entry in ipairs(ui.entries) do
        if entry.section then
            sections = sections + 1
            assert(entry.expanded, where .. ": " .. entry.heading .. " did not open")
            local frame = HeadingFrame(ui, entry)
            assert(frame and frame:IsShown(), where .. ": " .. entry.heading .. " has no heading")
        elseif entry.setting then
            assert(ui.currentRows.widgets[entry.setting.key] ~= nil, where .. ": the row " .. entry.setting.key .. " was not built")
            -- A part's own switch row never waits for that switch.
            assert(not (entry.offPart and entry.offPart.presence == entry.setting), where .. ": the switch " .. entry.setting.key
                .. " is locked by its own part")
            if entry.setting == (ui.homeRowPart[entry.setting] or {}).presence and M.UnitEditorRows.PartOff(ui, ui.homeRowPart[entry.setting]) then
                ownSwitches = ownSwitches + 1
            end
            rowsBuilt = rowsBuilt + 1
        end
    end
end
-- A section switch and the row it stands for write the same saved value.
local function CheckSwitches(ui, where)
    for _, entry in ipairs(ui.entries) do
        local frame = entry.switch and HeadingFrame(ui, entry)
        local check = frame and frame.presence
        if check and check:IsShown() and check:IsEnabled() then
            local read, spec = M.UnitEditorRows.ReadPresence, M.EditorSpecs.ScopeOf(ui, entry.switch)
            local before = read(entry.switch, spec)
            World.FireScript(check, "OnClick", "LeftButton")
            mw:RunTimers()
            assert(read(entry.switch, spec) == not before, where .. ": the switch of " .. entry.heading .. " did not write")
            assert(M.UnitEditorRows.SetPresence(entry.switch, spec, before) and read(entry.switch, spec) == before,
                where .. ": the row write of " .. entry.heading .. " did not go back")
            mw:RunTimers()
            switches = switches + 1
            return
        end
    end
end
-- A folded home's row shows once its "More parts" row was clicked open.
local function ListRow(ui, home)
    for pass = 1, 2 do
        for _, row in ipairs(ui.listRows) do
            if row:IsShown() and row.hit and row.hit.home == home and not row.hit.setting then return row end
        end
        for _, row in ipairs(ui.listRows) do
            if pass == 1 and row:IsShown() and row.hit and row.hit.home and row.hit.home.fold and not ui.morePartsOpen then
                World.FireScript(row, "OnClick", "LeftButton")
                M.Theme.StopAllMenuAnimations()
                mw:RunTimers()
                break
            end
        end
    end
end
local FOLDED = { ["Extra textures"] = true, ["More settings"] = true }

-- Switching a part twice must leave the settings under the mouse, including while its off note is visible.
local function CheckPortrait(ui, scope)
    local home = ui.homes.byKey.Portrait
    local part = home.switchPart
    assert(Homes.Open(ui, home.key))
    mw:RunTimers()
    local function Top()
        for i, entry in ipairs(ui.entries) do
            if entry.heading == "Portrait//Picture" then return ui.entryTops[i + 1] end
        end
    end
    -- The frame keeps a portrait type of its own against a saved All frames type, so its row keeps the orange mark and the list
    -- row its dot (the own rule, FrameDefaultsOwn) whatever the switch makes of the portrait: only the off note could move Picture
    -- then.
    local db = mw.env.MSUF_DB
    local general, conf = db.general, db[scope] or db["gf_" .. scope]
    local render
    for _, p in ipairs(M.EditorShell.Module("framedefaults").adapter.Parts("all frames")) do
        for _, s in ipairs(p.settings) do if s.frameDefault and s.id == "portraitRender" then render = s end end
    end
    general.frameDefaults = general.frameDefaults or {}
    local kept, keptDefault, value = conf.portraitRender, general.frameDefaults.portraitRender, M.FrameDefaultsOwn.Value(assert(render))
    general.frameDefaults.portraitRender, conf.portraitRender = value, value == "3D" and "2D" or "3D"
    -- Refreshed as after a write: the rows read their values (and own state) again on a new control revision.
    M.ApplyService.NoteWrite()
    ui:RefreshSelection()
    mw:RunTimers()
    local function Offers()
        local dot = ListRow(ui, home).ownDot
        if not (dot and dot:IsShown()) then return false end
        for _, s in ipairs(part.settings) do
            if (s.savedKey or ""):find("%.portraitRender$") then
                local widget = ui.unitEditorWidgets[s.key]
                if widget and widget._msuf2TileFace then
                    local row = widget:GetParent()
                    local tiles = row:GetParent()
                    return row.styleOwn and tiles.ownDot and tiles.ownDot:IsShown()
                end
                local row = ui.currentRows.widgets[s.key]
                return row and row.styleOwn == true and row.styleCustomMark:IsShown() or false
            end
        end
        return false
    end
    local top, was = assert(Top()), ui.mod.adapter.Presence(part, scope)
    assert(Offers(), scope .. ": a portrait type of its own shows no orange mark or list dot")
    for n = 1, 2 do
        World.FireScript(ListRow(ui, home).presence, "OnClick", "LeftButton")
        mw:RunTimers()
        local on = ui.mod.adapter.Presence(part, scope)
        assert((on ~= was) == (n == 1), scope .. ": portrait switch did not toggle")
        assert(Offers(), scope .. ": the orange mark went away after click " .. n)
        assert(Top() == top, scope .. ": the off note shifted Picture after click " .. n)
        assert((ui.actionsNote and ui.actionsNote:IsShown() or false) == not on, scope .. ": wrong portrait note")
    end
    general.frameDefaults.portraitRender, conf.portraitRender = keptDefault, kept
    M.ApplyService.NoteWrite()
end

local function CheckCastbar(ui, scope)
    local fill, glow, links = nil, nil, {}
    for _, entry in ipairs(ui.entries) do
        if entry.switch and entry.switch.savedKey == "general.castbarOpositeDirectionTarget" then fill = entry end
        if entry.first and entry.first.control:find("msuf2_castbar_glow_mode", 1, true) then glow = entry end
    end
    assert(glow and glow.disclosure and not glow.expanded and glow.label == "Castbar glow", scope .. ": glow needs a closed fold")
    if scope == "target" then
        assert(fill and fill ~= glow and not fill.disclosure, "target: fill direction needs its own switch")
        local check = assert(HeadingFrame(ui, fill).presence)
        assert(check:IsShown() and check:IsEnabled(), "target: fill direction is not live")
        local before, undo = check:GetChecked(), M.GetHistoryState().undoCount
        check:Click("LeftButton")
        mw:RunTimers()
        assert(check:GetChecked() ~= before and M.GetHistoryState().undoCount == undo + 1, "target: expected one fill direction change")
        assert(M.Undo())
        mw:RunTimers()
        assert(check:GetChecked() == before, "target: undo did not restore the fill direction")
    end
    for _, button in ipairs(ui.homeActionButtons or {}) do
        if button:IsVisible() and button.action.label:find("›", 1, true) then
            assert(button.rule and button.title and button:GetWidth() == ui.inspectWidth, scope .. ": cramped " .. button.action.label)
            assert(not links[button.atY], scope .. ": two castbar links share a row")
            links[button.atY] = true
            links[button.part.key] = true
        end
    end
    assert(links.Castbar and links["Castbar text"] and links["Castbar time"], scope .. ": missing castbar links")
    if ui.partByKey["Cast target text"] then assert(links["Cast target text"], scope .. ": missing cast target link") end
end

-- The captions belong to the list only. A scope without one of the parts skips that row and any empty caption.
local function CheckPartList(ui, scope)
    local index, titles = 0, 0
    local function Section(label, ...)
        local first = true
        for i = 1, select("#", ...) do
            local key = select(i, ...)
            if ui.homes.byKey[key] then
                index = index + 1
                local entry = ui.listEntries[index]
                assert(entry.home.key == key and not entry.heading, scope .. ": wrong list position for " .. key)
                assert(entry.caption == (first and label or nil), scope .. ": wrong caption above " .. key)
                if first then
                    titles = titles + 1
                    local title = ui.listCaptions[titles]
                    assert(title:IsShown() and title:GetText() == M.TranslateText(label), scope .. ": missing " .. label)
                    assert(ui.listY[index + 1] - ui.listY[index] >= ui.listAt[index]:GetHeight() + title:GetStringHeight(),
                        scope .. ": caption overlaps " .. key)
                    first = false
                end
            end
        end
    end
    Section("Group layout", "Whole group", "Sorting", "Member targets")
    Section("Frame", "Whole frame", "Borders and highlights", "Portrait")
    Section("Bars", "Health bar", "Power bar", "Class resource", "Castbar")
    Section("Text", "Name", "Health text", "Power text")
    Section("Auras and indicators", "Buffs", "Debuffs", "My dots", "Dispel", "Status icons")
    assert(index == #ui.listEntries or ui.listEntries[index + 1].home.fold, scope .. ": unexpected ungrouped row")
    for i = titles + 1, #ui.listCaptions do assert(not ui.listCaptions[i]:IsShown(), scope .. ": stale caption") end
end
local function OpenEveryHome(ui, scope, owner)
    assert(ui.homes and ui.homes == owner.adapter.Homes(scope), scope .. ": the editor does not list homes")
    assert(ui.partsTitle:GetText() == M.TranslateText(owner.spec.scopeLabels[scope]), scope .. ": the list is not titled with the frame")
    assert(not ui.allFilter:IsShown() and not ui.onFilter:IsShown(), scope .. ": the All and On filters still show")
    local folded = 0
    for _, home in ipairs(ui.homes) do if FOLDED[home.key] then folded = folded + 1 end end
    local rows = #ui.homes - folded + (folded > 0 and 1 or 0)
    assert(#ui.listEntries == rows, scope .. ": the list shows " .. #ui.listEntries .. " rows for " .. #ui.homes .. " homes")
    CheckPartList(ui, scope)
    local last = ui.listEntries[#ui.listEntries].home
    assert(folded == 0 or last.fold and last.label == "More parts" and #last.members == folded, scope .. ": no closed More parts fold at the end")
    assert(ui.search:IsShown() and ui.searchHint:GetText() == M.TranslateText("Find in %s"):format(ui.partsTitle:GetText()),
        scope .. ": missing frame search or wrong hint")
    local _, _, _, _, fieldY = ui.search:GetPointByName("TOPLEFT")
    -- The mock keeps previous anchors. The last TOPLEFT is the current one.
    local listY
    for i = 1, ui.listScroll:GetNumPoints() do
        local point, _, _, _, y = ui.listScroll:GetPoint(i)
        if point == "TOPLEFT" then listY = y end
    end
    assert(fieldY <= -54 and listY <= fieldY - ui.search:GetHeight() - 8, scope .. ": the field overlaps the title or the list")
    if scope == "party" or scope == "player" or scope == "target" then
        local focused, saved = false, ui.search.SetFocus
        ui.search.SetFocus = function() focused = true end
        mw.env.IsControlKeyDown = function() return true end
        World.FireScript(ui.elementPanel, "OnKeyDown", "F")
        mw.env.IsControlKeyDown = function() return false end
        ui.search.SetFocus = saved
        assert(focused, scope .. ": Ctrl+F did not focus the local search")
        if scope == "party" then
            local ready = M.Search.StaticIndex.IsDecoded()
            for _, example in ipairs({
                { "Where can I change party frame spacing?", "spacing" },
                { "How do I show debuffs on party members?", "auras.debuff.enabled" },
                { "Can I hide party frames when solo?", "showSolo" },
                { "Wo stelle ich die Lebensbalken der Gruppe breiter?", "width" },
                { "Wie ändere ich die Namen auf den Gruppenrahmen?", "showName" },
                { "aggro", "aggroOutlineMode" }, { "HP %", "textCenter" }, { "incoming heals", "healPredEnabled" },
            }) do
                ui.search:SetText(example[1])
                World.FireScript(ui.search, "OnTextChanged", true)
                local hit = ui.matches[1]
                assert(hit and hit.setting and hit.setting.savedKey == "gf_party." .. example[2], "wrong Party result for " .. example[1])
            end
            assert(ready == M.Search.StaticIndex.IsDecoded(), "Party search started the global index")
        end
        ui.search:SetText("health")
        World.FireScript(ui.search, "OnTextChanged", true)
        assert(#ui.matches > 0 and not ui.searchHint:IsShown(), scope .. ": no local health matches")
        for _, title in ipairs(ui.listCaptions) do assert(not title:IsShown(), scope .. ": caption in search results") end
        World.FireScript(ui.search, "OnEscapePressed")
        World.FireScript(ui.search, "OnTextChanged", false)
        assert(ui.searchHint:IsShown() and ui.query == "" and #ui.listEntries == rows, scope .. ": Escape missed the homes")
        CheckPartList(ui, scope)
    end
    for _, home in ipairs(ui.homes) do
        local where = client .. " " .. scope .. " " .. home.key
        assert(ListRow(ui, home), where .. ": no list row")
        -- OpenEverySection on the previous frame left the shared fold state open.
        if home.key == "Castbar" then Homes.OpenState(ui, home)["Castbar//Castbar glow"] = nil end
        assert(Homes.Open(ui, home.key) and ui.homeKey == home.key, where .. ": the home did not open")
        mw:RunTimers()
        if home.key == "Castbar" and (scope == "target" or scope == "focus" or scope == "boss") then CheckCastbar(ui, scope) end
        assert(ui.partTitle:GetText() == M.TranslateText(home.label), where .. ": the settings column is not titled with the home")
        assert(not ui.basicButton:IsShown() and not ui.allButton:IsShown(), where .. ": Basics and Full list still show")
        for _, tab in ipairs(home.tabs or { false }) do
            if tab and not home.tabs[2] then
                -- A lone tab (Group Debuffs, or a client without the other tabs) is no choice: the home shows no tab strip.
                assert(not ui.currentRows.widgets["tabs:" .. home.key], where .. ": the lone tab " .. tab.label .. " shows a tab strip")
                assert(Homes.Tab(ui, home) == tab and ui.inspectedKey == tab.parts[1].key, where .. ": the lone tab " .. tab.label .. " is not open")
                loneTabs = loneTabs + 1
            elseif tab then
                local strip = ui.currentRows.widgets["tabs:" .. home.key]
                local button
                for _, b in ipairs(strip and strip.buttons or {}) do if b.tab == tab then button = b end end
                assert(button, where .. ": no tab " .. tab.label)
                World.FireScript(button, "OnClick", "LeftButton")
                mw:RunTimers()
                assert(Homes.Tab(ui, home) == tab and ui.inspectedKey == tab.parts[1].key, where .. ": the tab " .. tab.label .. " did not open")
                tabsOpened = tabsOpened + 1
            end
            OpenEverySection(ui, home, where .. (tab and " > " .. tab.label or ""))
            CheckSwitches(ui, where)
        end
    end
end
-- Dispel is a home of its own, right below Debuffs (owner 2026-12-16: the Dispel settings hid on a tab of Debuffs). Its parts, sections and
-- settings are the old Dispel tab's, the list row counts what is on (the highlight, the icon and the others have a switch each and no key
-- for all of them), and a preview pick, the list row and a search hit open it.
local DISPEL_PARTS = { "Dispel", "Dispel Symbol", "Dispel Overlay", "Debuff Stripe" }
local DISPEL_SECTIONS = { unitframes = { "Dispel highlight", "Dispel border", "Dispel icon" },
    groupframes = { "Dispel border", "Dispel color on the bar", "Dispel icon", "Debuff stripe" } }
local dispelHomes, dispelPicks, dispelHits = 0, 0, 0
-- Both directions reveal the real control in the same scope, even after folding its section.
local function CheckDispelLinks(ui, scope)
    local borders = assert(ui.homes.byKey["Borders and highlights"], scope .. ": missing Borders and highlights")
    local dispel = ui.homes.byKey.Dispel
    local prio, border = assert(borders.byName.Priority), assert(dispel.byName["Dispel border"])
    assert(dispel.sections[1] == border, scope .. ": Dispel border is buried below the overlay")
    assert(prio.label == "Border thickness and priority", scope .. ": priority gives no clue about thickness")
    local function Follow(key, destination, section, control)
        Homes.OpenState(ui, destination)[section.id] = nil
        local button = assert(ui.currentRows.widgets["jump:" .. key], scope .. ": no link to " .. key)
        assert(button:IsVisible() and button._msuf2Label:GetText():find(M.TranslateText(section.label), 1, true))
        World.FireScript(button, "OnClick", "LeftButton")
        mw:RunTimers()
        local s = assert(ui.inspectedSetting, scope .. ": link missed " .. key)
        assert(ui.scope == scope and ui.homeKey == destination.key and s.control == "menu2.opt.bars.global.highlight." .. control,
            scope .. ": " .. key .. " opened " .. tostring(ui.homeKey) .. " " .. tostring(s.control))
        local frame = ui.currentRows.widgets[s.key] or ui.currentRows.disclosures[section.id].presence
        assert(frame and frame:IsVisible() and Homes.SectionOf(ui.homes, ui.partByKey[ui.inspectedKey], s) == section)
        return assert(ui.unitEditorWidgets[s.key])
    end
    local panel = ui.inspectorPanel
    local oldHeight, oldRange = panel:GetHeight(), panel.GetVerticalScrollRange
    function panel:GetVerticalScrollRange() return math.max(0, ui.inspectorChild:GetHeight() - self:GetHeight()) end
    panel:SetHeight(280)
    assert(Homes.Open(ui, "Borders and highlights"))
    mw:RunTimers()
    assert(Homes.Open(ui, "Dispel"))
    mw:RunTimers()
    assert(panel:GetVerticalScroll() == 0, scope .. ": opening Dispel scrolled past the border")
    assert(ui.partTitle:GetText() == "Dispel", scope .. ": Dispel label reads " .. ui.partTitle:GetText())
    if scope == "party" or scope == "player" then
        for _, query in ipairs({ "dispell", "Cleanse border", "Dispel border" }) do
            ui.search:SetText(query)
            World.FireScript(ui.search, "OnTextChanged", true)
            mw:RunTimers()
            local hit = assert(ui.matches[1], scope .. ": no result for " .. query)
            local target = hit.setting and Homes.SectionOf(ui.homes, hit.part, hit.setting)
            assert((hit.home or target and target.home or ui.homes.primary[hit.part]) == dispel, scope .. ": wrong first result for " .. query)
        end
        ui.search:SetText("")
        World.FireScript(ui.search, "OnTextChanged", true)
        mw:RunTimers()
    end
    local priority = Follow("priority", borders, prio, "priority.enabled")
    if ui.mod.id == "unitframes" then
        local header = assert(ui.currentRows.disclosures[prio.id])
        assert(header.presence == priority and priority:IsVisible(), scope .. ": no custom priority switch in the heading")
    end
    assert(panel:GetVerticalScroll() == 0, scope .. ": priority scrolled past the return link")
    panel:SetHeight(oldHeight)
    panel.GetVerticalScrollRange = oldRange
    Refresh(ui)
    local switch = assert(priority._msuf2CommandAction, scope .. ": no priority widget")
    local before = switch.get()
    local toggle = scope == "player" or scope == "party"
    if toggle then World.FireScript(priority, "OnClick", "LeftButton") mw:RunTimers() end
    Follow("dispel", dispel, border, "border.mode.dispel.outline.mode")
    priority = Follow("priority", borders, prio, "priority.enabled")
    if toggle then
        assert(priority._msuf2CommandAction.get() == not before, scope .. ": re-open lost the priority switch")
        World.FireScript(priority, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(priority._msuf2CommandAction.get() == before, scope .. ": priority didn't switch back")
    end
    Follow("dispel", dispel, border, "border.mode.dispel.outline.mode")
end
local function CheckDispelHome(ui, scope, owner)
    local list, api, where = ui.homes, owner.adapter, client .. " " .. scope .. ": "
    local home, debuffs = list.byKey.Dispel, list.byKey.Debuffs
    for _, tab in ipairs(debuffs and debuffs.tabs or {}) do assert(tab.label ~= "Dispel", where .. "Debuffs still has a Dispel tab") end
    local offered = {}
    for _, key in ipairs(DISPEL_PARTS) do
        local part = ui.partByKey[key]
        if part then
            assert(not (debuffs and debuffs.partSet[part]), where .. "Debuffs still holds the part " .. key)
            for _, s in ipairs(part.settings) do
                local section = not s.editorTwin and api.IsAvailable(s, scope) and Homes.SectionOf(list, part, s)
                if section then
                    assert(home and section.home == home and not section.tab, where .. key .. " " .. tostring(s.savedKey) .. " is not a setting of the Dispel home")
                    offered[section.name] = (offered[section.name] or 0) + 1
                end
            end
        end
    end
    if not home then
        assert(next(offered) == nil, where .. "settings of the Dispel parts and no Dispel home")
        -- The next frame opens on the home left here: not on Extra textures, whose fold would stand open there.
        Homes.Open(ui, list[1].key)
        mw:RunTimers()
        return
    end
    -- Every Dispel section is there, in one place: no tab, no switch of its own (the row counts), directly below Debuffs.
    assert(not home.tabs and not home.switchPart and home.count and #home.parts > 0, where .. "the Dispel home is not a plain counted home")
    for _, name in ipairs(DISPEL_SECTIONS[owner.id]) do assert(home.byName[name], where .. "the Dispel home has no section " .. name) end
    assert(#home.sections == #DISPEL_SECTIONS[owner.id], where .. "the Dispel home has " .. #home.sections .. " sections")
    local above = list.byKey["My dots"] or debuffs
    for index, other in ipairs(list) do
        if other == above then assert(list[index + 1] == home, where .. "the Dispel home is not directly below " .. above.key) end
    end
    local row = assert(ListRow(ui, home), where .. "no Dispel list row")
    for index, entry in ipairs(ui.listEntries) do
        if entry.home == above then assert(ui.listEntries[index + 1].home == home, where .. "the Dispel row is not directly below " .. above.key) end
    end
    -- The row counts the switches that are on, as the Status icons and Extra textures rows do.
    local unit = (scope == "boss" or scope == "arena") and scope .. "1" or scope
    local hasBorder = owner == gmod or mw.core.MSUF_Auras3.LaneKeySchema.UNIT_FLAG[unit] ~= nil
    local function Expected()
        local key = owner == gmod and "gf_" .. scope or scope
        local db = mw.env.MSUF_DB
        local mode = mw.core.UF.ConfigScopedValue(db[key], db.general, "dispelOutlineMode", 1)
        local on = hasBorder and tonumber(mode) == 1 and 1 or 0
        for _, part in ipairs(home.parts) do
            if part.presence and api.Presence(part, scope) then on = on + 1 end
        end
        return on > 0 and M.Format("%d on", on) or M.TranslateText("none")
    end
    assert(row.countText and row.countText:IsShown() and row.countText:GetText() == Expected(), where .. "the Dispel row reads '"
        .. tostring(row.countText and row.countText:GetText()) .. "', not '" .. Expected() .. "'")
    -- A preview pick and a route of each Dispel part land on the Dispel home from another home and open the part's first section.
    for _, key in ipairs(DISPEL_PARTS) do
        local part = ui.partByKey[key]
        if part and list.primary[part] then
            assert(list.primary[part] == home and not list.switchOf[part], where .. key .. " is not the Dispel home's part")
            Homes.Open(ui, list[1].key)
            mw:RunTimers()
            assert(ui:SelectPart(key), where .. key .. " could not be picked")
            mw:RunTimers()
            assert(ui.homeKey == "Dispel" and ui.inspectedKey == key, where .. "a pick of " .. key .. " opened " .. tostring(ui.homeKey))
            local first = home.firstSection[part]
            if first and not first.open then assert(Homes.OpenState(ui, home)[first.id], where .. "a pick of " .. key .. " did not open " .. first.id) end
            dispelPicks = dispelPicks + 1
        end
    end
    -- A search hit on a setting of each part opens the Dispel home, its section and the row.
    for _, key in ipairs(DISPEL_PARTS) do
        local part, pick = ui.partByKey[key], nil
        for _, s in ipairs(part and part.settings or {}) do
            if not pick and s.kind == "dropdown" and not s.editorTwin and api.IsAvailable(s, scope) and Homes.SectionOf(list, part, s) then pick = s end
        end
        if pick then
            Homes.Open(ui, list[1].key)
            mw:RunTimers()
            ui.search:SetText(pick.label)
            World.FireScript(ui.search, "OnTextChanged", true)
            mw:RunTimers()
            local found
            for i, hit in ipairs(ui.matches) do if hit.setting == pick then found = i end end
            assert(found, where .. "a search for " .. pick.label .. " has no hit for " .. tostring(pick.savedKey))
            ui.cursor = found
            World.FireScript(ui.search, "OnEnterPressed")
            mw:RunTimers()
            local section = Homes.SectionOf(list, part, pick)
            assert(ui.homeKey == "Dispel" and section.home == home, where .. "the hit " .. tostring(pick.savedKey) .. " opened " .. tostring(ui.homeKey))
            assert(section.open or Homes.OpenState(ui, home)[section.id], where .. "the hit " .. tostring(pick.savedKey) .. " did not open " .. section.id)
            local widget = ui.unitEditorWidgets[pick.key]
            assert(widget and widget:IsVisible(), where .. "the hit " .. tostring(pick.savedKey) .. " shows no row")
            dispelHits = dispelHits + 1
        end
    end
    ui.search:SetText("")
    World.FireScript(ui.search, "OnTextChanged", true)
    mw:RunTimers()
    if hasBorder then
        CheckDispelLinks(ui, scope)
    else
        assert(Homes.Open(ui, "Borders and highlights"))
        mw:RunTimers()
        assert(not ui.currentRows.widgets["jump:dispel"], where .. "link to an unavailable Dispel border")
        assert(Homes.Open(ui, "Dispel"))
        mw:RunTimers()
    end
    dispelHomes = dispelHomes + 1
end
local function CheckMyDotsHome(ui, scope, owner)
    local list, api, where = ui.homes, owner.adapter, client .. " " .. scope .. ": "
    local home, debuffs, part = list.byKey["My dots"], list.byKey.Debuffs, ui.partByKey["Dots on target"]
    for _, tab in ipairs(debuffs and debuffs.tabs or {}) do
        assert(tab.label ~= "My dots", where .. "Debuffs still has a My dots tab")
    end
    if part then
        assert(not (debuffs and debuffs.partSet[part]), where .. "Debuffs still holds Dots on target")
    end
    if not part then
        assert(not home, where .. "My dots home exists without a Dots on target part")
        return
    end
    assert(home and not home.tabs and home.switchPart == part, where .. "My dots is not a standalone switched home")
    for index, other in ipairs(list) do
        if other == debuffs then assert(list[index + 1] == home, where .. "My dots is not directly below Debuffs") end
    end
    for index, entry in ipairs(ui.listEntries) do
        if entry.home == debuffs then assert(ui.listEntries[index + 1].home == home, where .. "My dots row is not directly below Debuffs") end
    end
    local debuffRow = assert(ListRow(ui, debuffs), where .. "no Debuffs list row")
    local dotsRow = assert(ListRow(ui, home), where .. "no My dots list row")
    assert(dotsRow.presence and dotsRow.presence:IsShown(), where .. "My dots list row has no switch")
    local debuffPart = debuffs.switchPart
    local wasDebuffs, wasDots = api.Presence(debuffPart, scope), api.Presence(part, scope)
    assert(api.SetPresence(debuffPart, scope, false), where .. "could not turn Debuffs off")
    assert(api.SetPresence(part, scope, true), where .. "could not turn My dots on")
    Refresh(ui)
    assert(not debuffRow.presence:GetChecked() and dotsRow.presence:GetChecked(),
        where .. "My dots list switch did not stay on while Debuffs is off")
    -- Clicking the My dots list switch toggles Dots on target independently of Debuffs.
    World.FireScript(dotsRow.presence, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(api.Presence(part, scope) == false and not dotsRow.presence:GetChecked(),
        where .. "My dots list switch did not turn Dots on target off")
    assert(api.SetPresence(part, scope, wasDots) and api.SetPresence(debuffPart, scope, wasDebuffs))
    Refresh(ui)
    -- Picking Dots on target opens the My dots home and hides its redundant Set up Enabled row.
    Homes.Open(ui, list[1].key)
    mw:RunTimers()
    assert(ui:SelectPart(part.key) and ui.homeKey == "My dots" and ui.inspectedKey == part.key,
        where .. "picking Dots on target did not open My dots")
    mw:RunTimers()
    for _, entry in ipairs(ui.entries) do
        assert(entry.setting ~= part.presence, where .. "My dots still shows a duplicate Enabled row in Set up")
    end
end
for _, scope in ipairs(scopes) do
    local ui = Open(scope)
    if scope == "target" then CheckPortrait(ui, scope) end
    OpenEveryHome(ui, scope, mod)
    CheckDispelHome(ui, scope, mod)
    CheckMyDotsHome(ui, scope, mod)
    -- A list switch writes what the part's own switch writes, and back.
    local castbar = ui.homes.byKey.Castbar
    local row = castbar and ListRow(ui, castbar)
    if row and row.presence and row.presence:IsEnabled() then
        local part = castbar.switchPart
        local before = adapter.Presence(part, scope)
        World.FireScript(row.presence, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(adapter.Presence(part, scope) == not before, scope .. ": the Castbar list switch did not write")
        assert(adapter.SetPresence(part, scope, before) and adapter.Presence(part, scope) == before)
        mw:RunTimers()
    end
end

-- A frame switch with the same home open shows the new frame's rows, not the ones built for the frame before.
do
    -- Each frame remembers its own home: both remember Health bar here.
    local ui = Open("target")
    Homes.Open(ui, "Health bar")
    assert(ui:SetScope("player"))
    Homes.Open(ui, "Health bar")
    mw:RunTimers()
    assert(ui:SetScope("target") and ui.homeKey == "Health bar", "the frame switch did not bring back the Health bar home")
    mw:RunTimers()
    local own = {}
    for _, part in ipairs(ui.parts) do for _, s in ipairs(part.settings) do own[s] = true end end
    for _, entry in ipairs(ui.entries) do
        assert(not entry.setting or own[entry.setting], "target: the Health bar home shows the player row " .. tostring(entry.setting and entry.setting.key))
    end
end

-- A preview pick (the shell's SelectPart from outside the open home) lands in the part's home, its tab and its first section.
local ui = Open("player")
local list = ui.homes
local picks = 0
for _, part in ipairs(ui.parts) do
    local home = list.switchOf[part] or list.primary[part]
    if home and home.key ~= "More settings" then
        local other = home.key == "Whole frame" and "Name" or "Whole frame"
        Homes.Open(ui, other)
        assert(ui:SelectPart(part.key), "player: " .. part.key .. " could not be picked")
        mw:RunTimers()
        assert(ui.homeKey == home.key, "player: a pick of " .. part.key .. " opened " .. tostring(ui.homeKey) .. ", not " .. home.key)
        local tab = home.tabOf[part.key]
        if tab then assert(Homes.Tab(ui, home) == tab, "player: a pick of " .. part.key .. " did not open the tab " .. tab.label) end
        local first = home.firstSection[part]
        if first and not first.open and part ~= home.switchPart then
            assert(Homes.OpenState(ui, home)[first.id], "player: a pick of " .. part.key .. " did not open " .. first.id)
        end
        picks = picks + 1
    end
end
-- At the default window (a body of 1418) a frame row holds its longest one-word name in the menu's own font at 17 (deDE
-- "Gesundheitsbalken", 145.4 wide) and the orange dot behind it (8 apart, 8 wide) before the switch: no name breaks inside a word.
do
    local width, height = ui.body:GetSize()
    ui.body:SetSize(1418, 540)
    ui:Layout()
    ui:Paint()
    for _, key in ipairs({ "Health bar", "Power bar" }) do
        local row = ListRow(ui, list.byKey[key])
        local room, left = row._msuf2Label:GetWidth(), row.nameX
        assert(room >= 146 + 8 + 8, key .. ": the parts list leaves the name " .. room .. " units, Gesundheitsbalken breaks")
        assert(left + room <= ui.listWidth - 36, key .. ": the name's room reaches under the switch")
    end
    ui.body:SetSize(width, height)
    ui:Layout()
end
-- Every home shows the frame's width and height on the preview's size row while no element is selected.
for _, key in ipairs({ "Health bar", "Whole frame", "Name" }) do
    Homes.Open(ui, key)
    mw:RunTimers()
    local element = ui.unitBox._selectedHandle ~= nil
    assert(ui.unitBox._msuf2SelectionBar.axisW:IsShown() == not element, "player: the " .. key .. " home "
        .. (element and "shows" or "does not show") .. " Width and Height")
end
-- Aura lists has no home row: its tool still opens (the route and the list cards select the part) and keeps the open home.
if ui.partByKey["Aura lists"] then
    Homes.Open(ui, "Buffs")
    assert(ui:SelectPart("Aura lists", true))
    mw:RunTimers()
    assert(ui.auraListEntry and ui.homeKey == "Buffs", "player: Aura lists did not open its tool")
    M.AuraLists.Hide(ui)
    mw:RunTimers()
end
-- A frame-only change shows the orange bar and one All frames link: a click follows Frame Defaults again, a right-click shows
-- Set as Frame Default and Copy to below it.
do
    local db = mw.env.MSUF_DB
    local part, setting = ui.partByKey.Health, nil
    for _, s in ipairs(part.settings) do if s.savedKey == "player.healthBarTexture" then setting = s end end
    assert(setting and ui:SelectPart(part.key, true, setting), "player: the health texture row cannot be shown")
    mw:RunTimers()
    db.general.barTexture = "Blizzard"
    ui.unitEditorWidgets[setting.key]._msuf2CommandAction.set("Flat")
    mw:RunTimers()
    -- The Texture section is a tile group (style texture): the row is the group's.
    local row = ui.currentRows.widgets[setting.key]
    for _, holder in pairs(row and {} or ui.currentRows.widgets) do
        for _, entry in ipairs(type(holder) == "table" and holder.entries or {}) do if entry.setting == setting then row = entry.frame end end
    end
    assert(row, "player: the health texture row was not built")
    local link = row.styleDefault
    assert(db.player.healthBarTexture == "Flat" and link and link:IsVisible() and row.styleCustomMark:IsShown(),
        "player: a frame-only texture shows no All frames link")
    assert(link._msuf2Label:GetText() == "Use All frames" and not row.styleCopy:IsShown() and not row.styleApplyAll:IsShown(),
        "player: the frame-only change must show only Use All frames")
    World.FireScript(link, "OnClick", "RightButton")
    mw:RunTimers()
    assert(row.styleCopy:IsVisible() and row.styleApplyAll:IsVisible(), "player: the right-click shows no Set as Frame Default and Copy to")
    local _, _, _, _, linkY = link:GetPoint()
    local _, _, _, _, copyY = row.styleCopy:GetPoint()
    assert(linkY - copyY >= link:GetHeight(), "player: Copy to does not stand below the All frames link")
    World.FireScript(link, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(db.player.healthBarTexture ~= "Flat" and not link:IsShown(), "player: the All frames link did not follow Frame Defaults again")
end
-- A search hit opens its home, tab and section and shows its row.
local hits = 0
for _, probe in ipairs({ { "Health", "player.healthBarTexture" }, { "Buffs", "auras3.perUnit.player.layoutShared.buffShowStackCount" },
    { "Castbar time", "general.castbarPlayerTimeFormat" }, { "Opacity", "player.powerBarAlpha" } }) do
    local part = ui.partByKey[probe[1]]
    local setting
    for _, s in ipairs(part and part.settings or {}) do if s.savedKey == probe[2] then setting = s end end
    if setting then
        ui.search:SetText(setting.label)
        World.FireScript(ui.search, "OnTextChanged", true)
        mw:RunTimers()
        local found
        for i, hit in ipairs(ui.matches) do if hit.setting == setting then found = i end end
        assert(found, "player: a search for " .. setting.label .. " has no hit for " .. probe[2])
        ui.cursor = found
        World.FireScript(ui.search, "OnEnterPressed")
        mw:RunTimers()
        local section = Homes.SectionOf(list, part, setting)
        assert(ui.homeKey == section.home.key, "player: the hit " .. probe[2] .. " opened " .. tostring(ui.homeKey))
        if section.tab then assert(Homes.Tab(ui, section.home) == section.tab, "player: the hit " .. probe[2] .. " did not open its tab") end
        assert(section.open or Homes.OpenState(ui, section.home)[section.id], "player: the hit " .. probe[2] .. " did not open " .. section.id)
        local widget = ui.unitEditorWidgets[setting.key]
        assert(widget and widget:IsVisible(), "player: the hit " .. probe[2] .. " shows no row")
        hits = hits + 1
    end
end
ui.search:SetText("")
World.FireScript(ui.search, "OnTextChanged", true)
mw:RunTimers()

------------------------------------------------------------------ what the player does with the column
-- The test world has no animation clock: a fold rests at once, as with reduced motion (the fold's own motion has its test).
local motion = M.Theme.ReducedMotionEnabled
M.Theme.ReducedMotionEnabled = function() return true end
local function Settle()
    local driver = ui.sectionFold and ui.sectionFold.driver
    local step = driver and driver:GetScript("OnUpdate")
    if step then step(driver, 0) end
    assert(not (driver and driver:GetScript("OnUpdate")), "player: a section fold did not come to rest")
    mw:RunTimers()
end
local function EntryOf(id)
    for _, entry in ipairs(ui.entries) do if entry.section and entry.heading == id then return entry end end
end
local function Click(frame)
    World.FireScript(frame, "OnClick", "LeftButton")
    Settle()
end
local function TabButton(home, tab)
    for _, b in ipairs(ui.currentRows.widgets["tabs:" .. home.key].buttons) do if b.tab == tab then return b end end
end
-- Whole frame's three links precede every section, including when a link opens a second section.
do
    Homes.Open(ui, "Whole frame")
    mw:RunTimers()
    local state = Homes.OpenState(ui, list.byKey["Whole frame"])
    for id in pairs(state) do state[id] = nil end
    Refresh(ui)
    local function Links()
        local strip = ui.entries[1].custom
        assert(strip and strip.actions, "player: Whole frame links moved behind a section")
        local buttons = ui.homeActionButtons
        for i, label in ipairs({ "Health bar", "Text style", "Visibility" }) do
            local button = buttons[i]
            assert(button and button:IsShown() and button._msuf2Label:GetText() == label, "player: misplaced link " .. label)
        end
        return buttons
    end
    local position, font = "Whole frame//Position", "Whole frame//Font"
    Links()
    Click(HeadingFrame(ui, EntryOf(position)))
    assert(EntryOf(position).expanded)
    Click(Links()[2])
    assert(EntryOf(font).expanded and EntryOf(position).expanded, "player: Text style should open Font alongside Position")
    Links()
    Click(HeadingFrame(ui, EntryOf(position)))
    assert(not EntryOf(position).expanded and EntryOf(font).expanded)
    Links()
end
-- A click on a closed section opens it, a second click closes it.
do
    Homes.Open(ui, "Health bar")
    mw:RunTimers()
    -- Every section was opened above: they start closed here.
    local state = Homes.OpenState(ui, list.byKey["Health bar"])
    for id in pairs(state) do state[id] = nil end
    Refresh(ui)
    local clicked = 0
    for _, entry in ipairs(ui.entries) do
        if entry.disclosure and not entry.expanded and entry.homeSection.home.key == "Health bar" then
            local id = entry.heading
            Click(HeadingFrame(ui, entry))
            assert(EntryOf(id).expanded, "player: a click on " .. id .. " did not open it")
            Click(HeadingFrame(ui, EntryOf(id)))
            assert(not EntryOf(id).expanded, "player: a second click on " .. id .. " did not close it")
            clicked = clicked + 1
        end
    end
    assert(clicked > 0, "player: the Health bar home has no closed section to click")
end
-- A home without a switch of its own opens on its first section's part: Health bar on Health, so its reset is the health bar's.
Homes.Open(ui, "Name")
Homes.Open(ui, "Health bar")
mw:RunTimers()
assert(ui.inspectedKey == "Health", "player: the Health bar home opened on " .. tostring(ui.inspectedKey))
-- A home row of a search shows the home's own switch, not the one of the part the words matched.
for _, query in ipairs({ "castbar icon", "alt mana", "defensive", "opacity" }) do
    ui.search:SetText(query)
    World.FireScript(ui.search, "OnTextChanged", true)
    mw:RunTimers()
    for _, hit in ipairs(ui.matches) do
        if hit.home and not hit.setting then
            assert(hit.part == (hit.home.switchPart or hit.part) and hit.noSwitch == not hit.home.switchPart,
                "player: the search row " .. hit.home.key .. " for '" .. query .. "' switches " .. hit.part.key)
        end
    end
end
ui.search:SetText("")
World.FireScript(ui.search, "OnTextChanged", true)
mw:RunTimers()
-- A home remembers its tab: back from another home, Buffs opens on the tab it was left on.
do
    local buffs = list.byKey.Buffs
    local second = buffs and buffs.tabs and buffs.tabs[2]
    if second then
        Homes.Open(ui, "Buffs")
        mw:RunTimers()
        Click(TabButton(buffs, buffs.tabs[1]))
        local first = ui.inspectedKey
        Click(TabButton(buffs, second))
        assert(M.GoBackPage() and M.activeKey == "uf_editor" and ui.homeKey == "Buffs"
            and Homes.Tab(ui, buffs) == buffs.tabs[1] and ui.inspectedKey == first, "Back skipped the previous Buffs tab")
        assert(M.GoForwardPage() and Homes.Tab(ui, buffs) == second, "Forward lost the second Buffs tab")
        Homes.Open(ui, "Name")
        mw:RunTimers()
        Homes.Open(ui, "Buffs")
        mw:RunTimers()
        assert(Homes.Tab(ui, buffs) == second and ui.inspectedKey == second.parts[1].key,
            "player: Buffs did not come back on its " .. second.label .. " tab")
        -- Ordinary Buffs off: the column stays open, its tabs work, the parts that are on keep their rows; Buffs' own rows wait.
        local own, other = buffs.switchPart, second.parts[1]
        local was, otherWas = adapter.Presence(own, "player"), adapter.Presence(other, "player")
        adapter.SetPresence(own, "player", false)
        adapter.SetPresence(other, "player", true)
        Refresh(ui)
        assert(not (ui.offPartCover and ui.offPartCover:IsShown()), "player: Buffs off covers the whole column")
        Click(TabButton(buffs, buffs.tabs[1]))
        Click(TabButton(buffs, second))
        assert(Homes.Tab(ui, buffs) == second, "player: with Buffs off the " .. second.label .. " tab cannot be picked")
        local locked, free = 0, 0
        for _, entry in ipairs(ui.entries) do
            local part = entry.setting and ui.homeRowPart[entry.setting]
            if part == own then
                assert(entry.offPart == own, "player: the Buffs row " .. entry.setting.key .. " does not wait for Buffs")
                locked = locked + 1
            elseif part == other then
                assert(not entry.offPart, "player: the " .. other.key .. " row " .. entry.setting.key .. " is locked")
                free = free + 1
            end
        end
        assert(free > 0, "player: the " .. second.label .. " tab shows no row of its own")
        adapter.SetPresence(own, "player", was)
        adapter.SetPresence(other, "player", otherWas)
        Refresh(ui)
    end
end
-- Enabled belongs to the selected custom container, while the list switch belongs to the Buffs lane.
do
    local buffs = list.byKey.Buffs
    local previous = Homes.Tab(ui, buffs)
    local function CheckContainer(part, on, step)
        local where = part.key .. " " .. step .. " enabled=" .. tostring(on) .. ": "
        local check = ui.unitEditorWidgets[part.presence.key]
        assert(check:IsVisible() and check:GetChecked() == on and adapter.Presence(part, "player") == on, where .. "wrong Enabled state")
        local note = ui.actionsNote and ui.actionsNote:IsShown() and ui.actionsNote:GetText() or ""
        assert((note:find(part.key .. " is off.", 1, true) ~= nil) == not on, where .. "stale note " .. note)
        local found = 0
        for _, entry in ipairs(ui.entries) do
            local s = entry.setting
            if s and (s.label == "Aura type" or s.label == "Display") and ui.homeRowPart[s] == part then
                local holder = ui.currentRows.widgets[s.key]
                local cover = holder._msuf2OffCover
                assert(holder:IsVisible(), where .. s.label .. " hidden")
                assert(entry.offPart == (not on and part or nil), where .. s.label .. " wrong lock owner")
                assert((cover and cover:IsShown() or false) == not on, where .. s.label .. " wrong click cover")
                assert(holder:GetAlpha() == (on and 1 or 0.45), where .. s.label .. " alpha=" .. tostring(holder:GetAlpha()))
                found = found + 1
            end
        end
        assert(found == 2, where .. "missing setup rows")
    end
    for slot = 1, 3 do
        local tab = assert(buffs.tabOf["Custom container " .. slot])
        local part = tab.parts[1]
        Click(TabButton(buffs, tab))
        local sibling = buffs.tabOf["Custom container " .. (slot % 3 + 1)].parts[1]
        local before, other = adapter.Presence(part, "player"), adapter.Presence(sibling, "player")
        CheckContainer(part, before, "reused tab")
        for _, on in ipairs({ not before, before }) do
            ui.unitEditorWidgets[part.presence.key]:Click("LeftButton")
            Settle()
            CheckContainer(part, on, "click")
            assert(adapter.Presence(sibling, "player") == other, part.key .. ": changed " .. sibling.key)
            Click(TabButton(buffs, buffs.tabOf[sibling.key]))
            Click(TabButton(buffs, tab))
            CheckContainer(part, on, "return")
        end
    end
    Click(TabButton(buffs, previous))
end
-- A preview pick of another part of the open home opens that part's section.
do
    local status = list.byKey["Status icons"]
    local a, b = status and status.statusParts[1], status and status.statusParts[2]
    local first = b and status.firstSection[b]
    if first and not first.open then
        Homes.Open(ui, "Status icons")
        ui:SelectPart(a.key, false)
        mw:RunTimers()
        Homes.OpenState(ui, status)[first.id] = nil
        Refresh(ui)
        assert(ui:SelectPart(b.key, false))
        mw:RunTimers()
        if status.style and M.EditorTiles then
            -- With the tile builder the status icons are one tile group, always shown: the pick lands on b's tiles and selects b's tile.
            local shown, holder
            for _, entry in ipairs(ui.entries) do
                local custom = entry.custom
                if custom and custom.key:find("^tiles:Status icons/icons:") then
                    for _, s in ipairs(b.settings) do shown = shown or custom.keys[s.key] end
                    holder = ui.currentRows.widgets[custom.key]
                end
            end
            assert(shown, "player: a preview pick of " .. b.key .. " shows none of its tiles")
            -- A status that shares its switch with another (Assist with Leader: showLeaderIcon) is that one's tile (EditorTiles' alias).
            local want = b.key:match("^status:(.+)$")
            want = holder and holder.alias and holder.alias[want] or want
            assert(holder and holder.selected == want,
                "player: a preview pick of " .. b.key .. " leaves the tile " .. tostring(holder and holder.selected) .. " selected")
            local checked = 0
            for _, entry in ipairs(holder.entries) do
                if entry.body then
                    assert(entry.widget:IsMouseEnabled(), "player: status tile checkbox lost mouse input")
                    assert(not entry.widget._msuf2UseProxyMouse and not entry.widget._msuf2LabelHit,
                        "player: status tile checkbox still delegates mouse to hidden proxy")
                    assert(entry.widget:GetFrameLevel() > entry.body:GetFrameLevel(),
                        "player: status tile checkbox is not above its tile button")
                    if entry.widget:GetChecked() then checked = checked + 1 end
                end
            end
            local row = assert(ListRow(ui, status))
            assert(row.countText:GetText() == "›", "player: Status icons needs a navigation arrow")
            local count = assert(row.statusCount)
            assert(count == M.Format("%d on", checked), "player: Status icons shows " .. count .. " for " .. checked .. " checked tiles")
        else
            local entry = EntryOf(first.id)
            assert(entry and entry.expanded, "player: a preview pick of " .. b.key .. " left " .. first.id .. " closed")
        end
    end
end
-- A section a search opened closes on a click.
do
    local part = ui.partByKey.Buffs
    local setting
    for _, item in ipairs(Homes.Settings(ui, list.byKey.Buffs)) do
        if not setting and item.part == part and not item.section.open and not item.twin and adapter.IsAvailable(item.setting, "player")
            and item.setting.kind ~= "toggle" then
            setting = item.setting
        end
    end
    if setting then
        local id = Homes.SectionOf(list, part, setting).id
        assert(ui:Reveal("player", part.key, setting))
        Settle()
        assert(EntryOf(id).expanded, "player: the reveal of " .. setting.key .. " did not open " .. id)
        Click(HeadingFrame(ui, EntryOf(id)))
        assert(not EntryOf(id).expanded, "player: " .. id .. ", opened by a search, does not close")
    end
end
-- Only the class resource switch enables synchronization. A renamed helper is not a shortened switch.
do
    local db = M.EnsureDB()
    local player, bars = db.player, db.bars
    local enabled, show, hide = player.enabled, bars.showClassPower, bars.classPowerHideOOC
    player.enabled, bars.showClassPower, bars.classPowerHideOOC = true, true, false
    local part, sync = Rows.Find(ui, "bars.classPowerSyncPlayerPowerOOC")
    local _, main = Rows.Find(ui, "bars.classPowerHideOOC")
    assert(ui:Reveal("player", part.key, sync))
    Settle()
    local link = assert(ui.currentRows.widgets[sync.key].needsLine, "player: missing synchronization hint")
    assert(link:IsVisible() and link.goal and link.goal.key == main.key, "player: synchronization needs the main switch")
    Click(link)
    assert(ui.inspectedSetting == main, "player: synchronization hint did not reveal the main switch")
    for _, verb in ipairs({ "Show ", "Enable " }) do
        for _, name in ipairs({ "Hide out of combat (helpers)", "hide out of combat (helpers)" }) do
            assert(not M.localeKeys[verb .. name], "player: invented translation key " .. verb .. name)
        end
    end
    player.enabled, bars.showClassPower, bars.classPowerHideOOC = enabled, show, hide
end
-- Scoped searches must still find both rows after the helper labels are disambiguated.
do
    local id = "Class resource/Resource/Hide when"
    local function Search(query, suffix, pick)
        ui.search:SetText(query)
        World.FireScript(ui.search, "OnTextChanged", true)
        Settle()
        local main, helper
        for i, hit in ipairs(ui.matches) do
            local key = hit.setting and hit.setting.savedKey
            if key == "bars.classPower" .. suffix then main = i end
            if key == "bars.resourceExtra" .. suffix then helper = i end
        end
        assert(main and helper, "player: missing class resource or helper hit for " .. query)
        ui.cursor = pick and helper or main
        local target = ui.matches[ui.cursor].setting
        World.FireScript(ui.search, "OnEnterPressed")
        Settle()
        assert(ui.inspectedSetting == target and EntryOf(id).expanded, "player: wrong search destination for " .. query)
        local widget = assert(ui.unitEditorWidgets[target.key])
        assert(widget:IsVisible() and (widget._msuf2Label or widget._msuf2Title):GetText() == M.Tr(target.label))
        Click(HeadingFrame(ui, EntryOf(id)))
        return target.label
    end
    local main = Search("class resource independent", "IndependentVisibility", false)
    local helper = Search("class resource independent of player frame visibility", "IndependentVisibility", true)
    assert(main ~= helper, "player: ambiguous player frame visibility switches")
    main = Search("hide out of combat", "HideOOC", false)
    helper = Search("class resource hide out of combat", "HideOOC", true)
    assert(main ~= helper, "player: ambiguous combat visibility switches")
    ui.search:SetText("")
    World.FireScript(ui.search, "OnTextChanged", true)
    Settle()
end
-- Every action of a home's strip has its own label.
for _, home in ipairs(list) do
    Homes.Open(ui, home.key)
    mw:RunTimers()
    local seen = {}
    for _, button in ipairs(ui.homeActionButtons or {}) do
        if button:IsShown() then
            local text = button._msuf2Label:GetText() or ""
            assert(not seen[text], "player: the " .. home.key .. " home shows two actions labeled '" .. text .. "'")
            seen[text] = true
        end
    end
end
-- A search for a part of a tabbed home opens that part's tab, not the tab the home remembers.
for _, case in ipairs({ { "defensive buffs", "Buffs", 3, "Defensive Buffs" }, { "alt mana", "Class resource", 1, "Alt mana bar" } }) do
    local home, want = list.byKey[case[2]], ui.partByKey[case[4]]
    local visit = home and home.tabs and home.tabs[case[3]]
    if visit and want and home.tabOf[want.key] and home.tabOf[want.key] ~= visit then
        Homes.Open(ui, home.key)
        mw:RunTimers()
        Click(TabButton(home, visit))
        ui.search:SetText(case[1])
        World.FireScript(ui.search, "OnTextChanged", true)
        mw:RunTimers()
        World.FireScript(ui.search, "OnEnterPressed")
        mw:RunTimers()
        assert(ui.inspectedKey == want.key and Homes.Tab(ui, home) == home.tabOf[want.key],
            "player: the search '" .. case[1] .. "' after the " .. visit.label .. " tab opened " .. tostring(ui.inspectedKey))
    end
end
ui.search:SetText("")
World.FireScript(ui.search, "OnTextChanged", true)
mw:RunTimers()
-- A preview pick of a text opens its section again after the player closed it (a section of the picked part: the click on its
-- heading keeps the pick).
do
    local pick, id
    for _, item in ipairs(Homes.Settings(ui, list.byKey["Health text"])) do
        if not pick and item.setting.textSlot and not item.section.open and not item.twin and adapter.IsAvailable(item.setting, "player") then
            Homes.Open(ui, "Name")
            mw:RunTimers()
            assert(ui:SelectPart(item.part.key, false, item.setting, "basics"))
            Settle()
            local entry = EntryOf(item.section.id)
            assert(entry and entry.expanded, "player: a preview pick of " .. item.setting.key .. " left " .. item.section.id .. " closed")
            if entry.focusPart == item.part then pick, id = item, item.section.id end
        end
    end
    assert(pick, "player: the Health text home has no text of its own part to pick")
    do
        Click(HeadingFrame(ui, EntryOf(id)))
        assert(not EntryOf(id).expanded, "player: " .. id .. " does not close")
        assert(ui:SelectPart(pick.part.key, false, pick.setting, "basics"))
        Settle()
        assert(EntryOf(id).expanded == (Homes.OpenState(ui, pick.section.home)[id] == true),
            "player: the second pick of " .. pick.setting.key .. " saved " .. id .. " open but shows it closed")
        assert(EntryOf(id).expanded, "player: the second pick of " .. pick.setting.key .. " left " .. id .. " closed")
    end
end
-- A click on a row that waits for its part's switch flashes that part's own switch.
do
    local flash, flashed = M.Theme.PlayNeonFlash, nil
    M.Theme.PlayNeonFlash = function(frame) flashed = frame end
    local checked = 0
    for _, home in ipairs(list) do
        for _, part in ipairs(home.parts) do
            local presence = part.presence
            if presence and adapter.Presence(part, "player") == true and adapter.CanToggle(part, "player") then
                Homes.Open(ui, home.key)
                mw:RunTimers()
                if home.tabOf[part.key] and Homes.Tab(ui, home) ~= home.tabOf[part.key] then Click(TabButton(home, home.tabOf[part.key])) end
                adapter.SetPresence(part, "player", false)
                Refresh(ui)
                for _, entry in ipairs(ui.entries) do
                    -- A row, or a tile group of the part (its cover is the same).
                    local frame = entry.offPart == part and ui.currentRows.widgets[(entry.setting or entry.custom).key]
                    local cover = frame and frame._msuf2OffCover
                    if cover and cover:IsShown() and not flashed then
                        World.FireScript(cover, "OnClick", "LeftButton")
                        local holder = flashed and flashed:GetParent()
                        local own = flashed and (ui.unitEditorWidgets[presence.key] == flashed and flashed:IsVisible()
                            or holder and holder.hit and holder.hit.part == part and not holder.hit.switch)
                        assert(own, "player: a locked " .. part.key .. " row flashes " .. (flashed and tostring(holder and holder.hit
                            and (holder.hit.switch and holder.hit.switch.key or holder.hit.part and holder.hit.part.key)) or "no switch"))
                        checked = checked + 1
                    end
                end
                flashed = nil
                adapter.SetPresence(part, "player", true)
                Refresh(ui)
            end
        end
    end
    M.Theme.PlayNeonFlash = flash
    assert(checked > 0, "player: no locked row was clicked")
end
-- A part switched off in its section heading leaves its closed section closed (with the tile builder its switch is on its tile).
do
    local status = list.byKey["Status icons"]
    local assist = status and ui.partByKey["status:assist"]
    local section = assist and status.firstSection[assist]
    if section and not section.open and adapter.CanToggle(assist, "player") and not (status.style and M.EditorTiles) then
        Homes.Open(ui, status.key)
        mw:RunTimers()
        Homes.OpenState(ui, status)[section.id] = nil
        Refresh(ui)
        local was = adapter.Presence(assist, "player")
        Click(HeadingFrame(ui, EntryOf(section.id)).presence)
        assert(adapter.Presence(assist, "player") ~= was, "player: the Assistant heading switch did not switch")
        assert(not EntryOf(section.id).expanded and not Homes.OpenState(ui, status)[section.id],
            "player: switching Assistant opened its closed section")
        Click(HeadingFrame(ui, EntryOf(section.id)).presence)
    end
end
-- A switch that lives in a section heading is revealed in a short column: the column scrolls to it.
do
    ui.inspectorPanel:SetSize(380, 300)
    local range = ui.inspectorPanel.GetVerticalScrollRange
    function ui.inspectorPanel:GetVerticalScrollRange() return math.max(0, ui.inspectorChild:GetHeight() - self:GetHeight()) end
    Homes.Open(ui, "Castbar")
    mw:RunTimers()
    local last
    for _, entry in ipairs(ui.entries) do if entry.switch then last = entry end end
    if last then
        Homes.Open(ui, "Name")
        mw:RunTimers()
        assert(ui:Reveal("player", last.focusPart.key, last.switch))
        Settle()
        local frame = HeadingFrame(ui, EntryOf(last.heading))
        local at, offset = frame and frame._msuf2AtY, ui.inspectorPanel:GetVerticalScroll()
        assert(at and frame:IsShown() and at >= offset and at <= offset + 300,
            "player: the heading switch " .. last.switch.key .. " was revealed at " .. tostring(at) .. ", the column shows " .. offset)
        assert(ui.unitEditorWidgets[last.switch.key] == frame.presence, "player: the revealed heading switch is not the editor's widget")
    end
    ui.inspectorPanel.GetVerticalScrollRange = range
    ui.inspectorPanel:SetSize(380, 60000)
    ui:Paint()
end
M.Theme.ReducedMotionEnabled = motion

-- The tile seam: a styled section is one entry the tile builder paints; its controls are the editor's widgets.
local calls = {}
-- The real tile builder (merged) painted these rows already: the fake gets rows built anew, and the real one comes back after.
local realTiles = M.EditorTiles
ui.rowCaches[ui.scope], ui.shownView = nil, nil
M.EditorTiles = { BuildGroup = function(parent, owner, settings, width, style)
    local holder = mw.env.CreateFrame("Frame", nil, parent)
    holder:SetSize(width, 90)
    holder.widgets = {}
    for _, s in ipairs(settings) do holder.widgets[s.key] = mw.env.CreateFrame("Button", nil, holder) end
    function holder:RefreshEditorRow() self.refreshed = (self.refreshed or 0) + 1 end
    calls[#calls + 1] = { owner = owner, settings = settings, style = style, holder = holder }
    return holder
end }
Homes.Open(ui, "Health bar")
Refresh(ui)
local color = assert(calls[1], "the Color section was not painted through the tile builder")
assert(color.style == "color" and color.owner == ui and #color.settings > 0)
for _, s in ipairs(color.settings) do
    assert(ui.unitEditorWidgets[s.key] == color.holder.widgets[s.key], "a tile control is not the editor's widget of " .. s.key)
end
assert(color.holder:IsShown() and (color.holder.refreshed or 0) > 0, "the tile group is not painted like a row")
M.EditorTiles = realTiles
ui.rowCaches[ui.scope], ui.shownView = nil, nil
Refresh(ui)

-- The column orders: every order and the stacked layout keep the open home, tab, sections and scroll; the size row stays in the
-- preview column.
local layouts = 0
local function ColumnOrders(ui, box, where)
    local view = M.GetPersistentMenuStateTable("editorView")
    local saved = view.order
    Homes.Open(ui, "Buffs")
    mw:RunTimers()
    local buffs = ui.homes.byKey.Buffs
    local tab = buffs.tabs[2] or buffs.tabs[1]
    for _, b in ipairs(ui.currentRows.widgets["tabs:Buffs"].buttons) do
        if b.tab == tab then World.FireScript(b, "OnClick", "LeftButton") end
    end
    mw:RunTimers()
    local openBefore = {}
    for id, on in pairs(Homes.OpenState(ui, buffs)) do openBefore[id] = on end
    ui.inspectorPanel:SetSize(380, 300)
    -- The test world has no scroll range of its own: the real one is what the settings column holds beyond its height.
    function ui.inspectorPanel:GetVerticalScrollRange() return math.max(0, ui.inspectorChild:GetHeight() - self:GetHeight()) end
    ui:Paint()
    ui.inspectorPanel:_msuf2RefreshScrollBar()
    ui.inspectorPanel:SetVerticalScroll(40)
    assert(ui.inspectorPanel:GetVerticalScroll() == 40, where .. ": the open Buffs home cannot scroll")
    for _, order in ipairs({ "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }) do
        view.order = order
        ui:Layout()
        mw:RunTimers()
        assert(ui.columns.order == order, where .. ": the order " .. order .. " was not laid out")
        assert(ui.homeKey == "Buffs" and Homes.Tab(ui, buffs) == tab, where .. ": the order " .. order .. " lost the open home or tab")
        for id, on in pairs(openBefore) do
            assert(Homes.OpenState(ui, buffs)[id] == on, where .. ": the order " .. order .. " changed " .. id)
        end
        assert(ui.inspectorPanel:GetVerticalScroll() == 40, where .. ": the order " .. order .. " lost the scroll")
        layouts = layouts + 1
    end
    local bar = assert(box and box._msuf2SelectionBar, where .. ": the preview has no size and position row")
    local parent, inColumn = bar, false
    while parent and not inColumn do inColumn, parent = parent == ui.previewColumn, parent:GetParent() end
    assert(inColumn, where .. ": the size and position row is not in the preview column")
    local width, height = ui.body:GetWidth(), ui.body:GetHeight()
    ui.body:SetSize(600, 900)
    ui:Layout()
    mw:RunTimers()
    assert(ui.columns.stacked and ui.homeKey == "Buffs" and Homes.Tab(ui, buffs) == tab, where .. ": the stacked layout lost the open home or tab")
    ui.body:SetSize(width, height)
    view.order = saved
    ui:Layout()
    mw:RunTimers()
end
ColumnOrders(ui, ui.unitBox, "player")
do
    local view = M.GetPersistentMenuStateTable("editorView")
    local saved = view.order
    view.order, view.explicitOrder = "right", nil
    ui:Layout()
    assert(ui:SetScope("target") and Homes.Open(ui, "Health bar"))
    assert(ui:SetScope("player") and Homes.Open(ui, "Status icons"))
    mw:RunTimers()
    assert(ui.columns.order == "right" and ui.columns.previewX > ui.columns.inspectorX, "Status icons ignored the saved order")
    assert(ui:SetScope("target"))
    mw:RunTimers()
    assert(ui.homeKey == "Health bar" and ui.columns.order == "right", "a remembered home lost the column order")
    assert(ui:SetScope("player"))
    view.order = saved
    ui:Layout()
end

------------------------------------------------------------------ Group Frames
local db = mw.env.MSUF_DB
local groupSections, groupSwitches = sections, switches
-- The groups on, so their section switches can be clicked (a turned-off group locks all but its own).
for _, scope in ipairs(gscopes) do db["gf_" .. scope].enabled = true end
mw.core.GF.InvalidateConfCache()
for _, scope in ipairs(gscopes) do
    local editor = Open(scope)
    if scope == "party" then CheckPortrait(editor, scope) end
    OpenEveryHome(editor, scope, gmod)
    CheckDispelHome(editor, scope, gmod)
end
groupSections, groupSwitches = sections - groupSections, switches - groupSwitches
assert(groupSwitches >= #gscopes, "only " .. groupSwitches .. " group section switches could be clicked")
-- Every list switch that can be clicked writes what the group's own switch writes, and back.
ui = Open("party")
local listSwitches = 0
-- The group itself first: its switch is the one a turned-off group leaves open.
do
    local whole = ui.homes.byKey["Whole group"]
    local row = assert(ListRow(ui, whole), "party: no Whole group row")
    for _, want in ipairs({ false, true }) do
        World.FireScript(row.presence, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(gadapter.Presence(whole.switchPart, "party") == want, "party: the Whole group list switch did not write " .. tostring(want))
    end
end
for _, home in ipairs(ui.homes) do
    local row = ListRow(ui, home)
    local part = home.switchPart
    if part and row and row.presence and row.presence:IsShown() and row.presence:IsEnabled() and home.key ~= "Whole group" then
        local before = gadapter.Presence(part, "party")
        World.FireScript(row.presence, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(gadapter.Presence(part, "party") == not before, "party: the " .. home.key .. " list switch did not write")
        assert(gadapter.SetPresence(part, "party", before) and gadapter.Presence(part, "party") == before)
        mw:RunTimers()
        listSwitches = listSwitches + 1
    end
end
assert(listSwitches >= 4, "party: only " .. listSwitches .. " list switches could be clicked")
-- A preview pick lands in the part's home and tab.
for _, part in ipairs(ui.parts) do
    local home = ui.homes.switchOf[part] or ui.homes.primary[part]
    if home and home.key ~= "More settings" then
        Homes.Open(ui, home.key == "Sorting" and "Name" or "Sorting")
        assert(ui:SelectPart(part.key), "party: " .. part.key .. " could not be picked")
        mw:RunTimers()
        assert(ui.homeKey == home.key, "party: a pick of " .. part.key .. " opened " .. tostring(ui.homeKey) .. ", not " .. home.key)
        local tab = home.tabOf[part.key]
        if tab then assert(Homes.Tab(ui, home) == tab, "party: a pick of " .. part.key .. " did not open the tab " .. tab.label) end
        picks = picks + 1
    end
end
-- The buff filter: picture tiles, MSUF Highlights first; a tile writes its filter, "Only cast by me" its by-me value.
do
    Homes.Open(ui, "Buffs")
    mw:RunTimers()
    local buffs = ui.homes.byKey.Buffs
    for _, b in ipairs(ui.currentRows.widgets["tabs:Buffs"].buttons) do
        if b.tab == buffs.tabs[1] then World.FireScript(b, "OnClick", "LeftButton") end
    end
    Refresh(ui)
    local holder
    for _, entry in ipairs(ui.entries) do
        local key = entry.custom and entry.custom.key
        if key and key:find("^tiles:Buffs/Buffs/Show only:") then holder = ui.currentRows.widgets[key] end
    end
    assert(holder and holder.style == "groupfilter" and holder:IsShown(), "party: the buff filter is not drawn as tiles")
    local function Widget(token)
        for key, widget in pairs(holder.widgets) do
            if key:find("%.filters%.native%." .. token .. "\031") then return widget end
        end
    end
    -- Every tile turns its own filter on (Classic: the ownership filters).
    local tiles = 0
    for _, entry in ipairs(holder.entries) do
        if entry.tile and entry.access and entry.widget:IsEnabled() then
            World.FireScript(entry.widget, "OnClick", "LeftButton")
            mw:RunTimers()
            assert(entry.access.get() == true, "party: the filter tile " .. tostring(entry.setting.label) .. " did not turn its filter on")
            tiles = tiles + 1
        end
    end
    if Widget("all") then
        assert(tiles > 0, "party: no buff filter tile could be clicked")
    else
        local own
        for _, entry in ipairs(holder.entries) do
            if entry.value == "Player" then own = entry end
        end
        assert(own and own.widget._msuf2TileName and not own.tile, "Classic needs one cast-by-me switch")
        local before = own.access.get()
        own.widget:Click("LeftButton")
        mw:RunTimers()
        assert(own.access.get() ~= before, "Classic ownership switch did not change the group filter")
    end
    -- The native filter (Mainline, Forever): a tile writes its token, "Only cast by me" the kind's by-me token.
    local conf = db.gf_party.auras.buff
    if Widget("all") then
        for _, step in ipairs({ { "raidincombat", "RaidInCombat" }, { "all", "ALL" }, { "player", "Player" },
            { "msuf%-group%-highlights%-v1", "MSUF_GROUP_HIGHLIGHTS_V1" } }) do
            local widget = assert(Widget(step[1]), "party: no filter control " .. step[1])
            World.FireScript(widget, "OnClick", "LeftButton")
            mw:RunTimers()
            assert(conf.filterToken == step[2], "party: the filter " .. step[1] .. " wrote " .. tostring(conf.filterToken))
        end
        -- A search on "Big Defensive by Me" while MSUF Highlights is picked lands on that kind's switch greyed ("Not with MSUF
        -- Highlights"): it reads "Only cast by me", so its click must not replace Highlights with another kind.
        for _, setting in ipairs(ui.partByKey.Buffs.settings) do
            if (setting.control or ""):find("%.filters%.native%.bigdefensiveplayer$") then
                assert(ui:Reveal("party", "Buffs", setting))
                mw:RunTimers()
                World.FireScript(assert(Widget("bigdefensiveplayer")), "OnClick", "LeftButton")
                mw:RunTimers()
                assert(conf.filterToken == "MSUF_GROUP_HIGHLIGHTS_V1",
                    "party: Only cast by me replaced MSUF Highlights with " .. tostring(conf.filterToken))
            end
        end
    end
    -- A section switch shows what its click compares: a saved duration bar in BAR_ONLY under Icons is off on Retail (the timer on the
    -- icon needs OVERLAY), so it reads off and its click turns it on.
    local was = { conf.showDurationBar, conf.durationBarDisplay, conf.showAuraBars }
    conf.showDurationBar, conf.durationBarDisplay, conf.showAuraBars = true, "BAR_ONLY", false
    for _, setting in ipairs(ui.partByKey.Buffs.settings) do
        if (setting.control or ""):find("%.lane%.buff%.showdurationbar$") then
            local part, access = ui.partByKey.Buffs, M.EditorSpecs.Access(setting, "gf_party")
            local shown = gadapter.Presence(part, "party", setting)
            assert(shown == access.get(), "party: the Duration bar switch shows " .. tostring(shown) .. ", its click compares " .. tostring(access.get()))
            assert(gadapter.SetPresence(part, "party", not shown, setting) and gadapter.Presence(part, "party", setting) == not shown,
                "party: the Duration bar switch is stuck at " .. tostring(shown))
            mw:RunTimers()
        end
    end
    conf.showDurationBar, conf.durationBarDisplay, conf.showAuraBars = was[1], was[2], was[3]
end
-- Mythic raid shares Raid's duration bar and keeps its own Show as Bars: the rows open and close with its own switch.
if mw.core.Client.SupportsGroupKind("mythicraid") then
    for _, lane in ipairs({ "buff", "debuff" }) do
        local rows = {}
        for _, part in ipairs(gadapter.Parts("mythicraid")) do
            for _, setting in ipairs(part.settings or {}) do
                local name = (setting.control or ""):match("%.group%-style%.lane%." .. lane .. "%.(.+)$")
                if name then rows[name] = M.EditorSpecs.RowAccess(setting, "gf_mythicraid").decl end
            end
        end
        local own, raid = db.gf_mythicraid.auras[lane], db.gf_raid.auras[lane]
        local was = { own.showAuraBars, raid.showAuraBars, raid.showDurationBar, raid.durationBarDisplay }
        for _, bars in ipairs({ true, false }) do
            own.showAuraBars, raid.showAuraBars, raid.showDurationBar, raid.durationBarDisplay = bars, not bars, true, "OVERLAY"
            for _, name in ipairs({ "showdurationbar", "durationbarheight", "durationbarposition" }) do
                assert(rows[name].enabled() == not bars and (rows[name].reason() ~= nil) == bars, ("mythicraid %s: %s ignores its own Show as Bars %s")
                    :format(lane, name, bars and "on" or "off"))
            end
            raid.showDurationBar = false
            assert(rows.durationbardirection.enabled() == bars and (rows.durationbardirection.reason() == nil) == bars,
                "mythicraid " .. lane .. ": the fill mode ignores its own Show as Bars " .. (bars and "on" or "off"))
        end
        own.showAuraBars, raid.showAuraBars, raid.showDurationBar, raid.durationBarDisplay = was[1], was[2], was[3], was[4]
    end
end
ColumnOrders(ui, ui.groupBox, "party")
-- A group without homes (Pets, Friendly boss), opened after Party: the list's own head, search hint and filters, no home sub-lines.
local plainGroups = 0
for _, scope in ipairs(gmod.registry.Scopes()) do
    if not gadapter.Homes(scope) and M.GroupEditor.Open(scope) == ui and ui.scope == scope then
        mw:RunTimers()
        ui:Paint()
        assert(ui.partsTitle:GetText() == M.TranslateText("Parts"), scope .. ": the list is still titled " .. tostring(ui.partsTitle:GetText()))
        assert(ui.searchHint:GetText() == M.TranslateText("Search this page"), scope .. ": the search says " .. tostring(ui.searchHint:GetText()))
        assert(ui.allFilter:IsShown() and ui.onFilter:IsShown(), scope .. ": the All and On filters stay hidden")
        for _, title in ipairs(ui.listCaptions) do assert(not title:IsShown(), scope .. ": group caption in owner list") end
        for _, row in ipairs(ui.listRows) do
            assert(not (row:IsShown() and row.subLine and row.subLine:IsShown()), scope .. ": a row keeps a home's grey line")
            assert(not (row:IsShown() and row.countText and row.countText:IsShown()), scope .. ": a row keeps a home's count")
        end
        plainGroups = plainGroups + 1
    end
end
assert(plainGroups > 0, "no group without homes could be opened after Party")
-- An On filter from a parts list must not affect Party or its first search.
World.FireScript(ui.onFilter, "OnClick", "LeftButton")
ui.search:SetText("text")
World.FireScript(ui.search, "OnTextChanged", true)
assert(ui.onOnly and ui:SetScope("party"))
assert(not ui.onOnly and ui.query == "" and #ui.matches == 0 and ui.listEntries[1].home,
    "Party inherited the previous group's search or hidden On filter")

-- Status icons with one indicator in focus: the action strip offers that indicator's actions only (a text's Status text color),
-- not every text's.
do
    local editor = Open("player")
    assert(Homes.Open(editor, "Status icons"))
    mw:RunTimers()
    local tried = 0
    for _, key in ipairs({ "status:leader", "status:level" }) do
        if editor.partByKey[key] and editor:SelectPart(key, false) then
            mw:RunTimers()
            Refresh(editor)
            tried = tried + 1
            for _, b in ipairs(editor.homeActionButtons or {}) do
                local other = b:IsShown() and b.part and b.part.key:find("^status:") and b.part.key ~= key
                assert(not other, "player: Status icons with " .. key .. " in focus offers " .. tostring(b.part and b.part.key) .. "'s "
                    .. tostring(b.action and b.action.label))
            end
        end
    end
    assert(tried > 0, "player: no status indicator to focus")
end
-- The status tiles keep their places while a tile's check turns its indicator off and on: the "is off." note of the indicator in
-- focus comes and goes under them, never above them (a second click on the same spot hits the same check).
do
    local editor = Open("target")
    assert(Homes.Open(editor, "Status icons"))
    mw:RunTimers()
    local function Grid()
        for i, entry in ipairs(editor.entries) do
            local key = entry.custom and entry.custom.key
            if key and key:find("^tiles:") then return editor.currentRows.widgets[key], editor.entryTops[i + 1] end
        end
    end
    local holder, top = Grid()
    assert(holder and holder.selected, "target: Status icons shows no tile group")
    local tile
    for _, entry in ipairs(holder.entries) do if entry.tile and entry.status == holder.selected then tile = entry end end
    local was = tile.widget:GetChecked()
    for n = 1, 2 do
        tile.widget:Click()
        mw:RunTimers()
        local now, at = Grid()
        assert(now == holder and at == top, "target: the status tiles moved from " .. top .. " to " .. tostring(at) .. " after click " .. n)
    end
    assert(tile.widget:GetChecked() == was, "target: the second click did not turn the indicator back")
end

-- Arcane Surge (Mage) puts its enable toggle in the accordion heading instead of repeating a checkbox row inside.
if client == "Mainline" then
    local editor = Open("player")
    local classPart = assert(editor.partByKey["Class resource"])
    local wasPartOn = adapter.Presence(classPart, "player")
    if not wasPartOn then adapter.SetPresence(classPart, "player", true) mw:RunTimers() end
    assert(Homes.Open(editor, "Class resource"))
    mw:RunTimers()
    local arcaneId = "Class resource/Resource/Arcane Surge (Mage)"
    Homes.OpenState(editor, editor.homes.byKey["Class resource"])[arcaneId] = true
    Refresh(editor)
    local arcaneEntry
    for _, entry in ipairs(editor.entries) do
        if entry.heading == arcaneId then arcaneEntry = entry end
        assert(not (entry.setting and entry.setting.savedKey == "bars.showArcaneWindow"),
            "player: Arcane Surge window timer is still shown as a row inside its accordion")
    end
    assert(arcaneEntry and arcaneEntry.switch and arcaneEntry.switch.savedKey == "bars.showArcaneWindow",
        "player: Arcane Surge (Mage) heading has no showArcaneWindow switch")
    local frame = assert(HeadingFrame(editor, arcaneEntry))
    local check = assert(frame.presence)
    assert(check:IsShown() and check:IsEnabled(), "player: Arcane Surge (Mage) heading switch is not shown and enabled")
    assert(not (frame.value and frame.value:IsShown()), "player: Arcane Surge (Mage) heading still shows summary text")
    local scope = M.EditorSpecs.ScopeOf(editor, arcaneEntry.switch)
    local before = M.UnitEditorRows.ReadPresence(arcaneEntry.switch, scope)
    World.FireScript(check, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(M.UnitEditorRows.ReadPresence(arcaneEntry.switch, scope) == not before,
        "player: Arcane Surge (Mage) heading switch did not toggle showArcaneWindow")
    World.FireScript(check, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(M.UnitEditorRows.ReadPresence(arcaneEntry.switch, scope) == before,
        "player: Arcane Surge (Mage) heading switch did not toggle back")
    if not wasPartOn then adapter.SetPresence(classPart, "player", wasPartOn) mw:RunTimers() end
end

-- Ignore Pain (Warrior) puts its enable toggle in the accordion heading, matching Arcane Surge (Mage).
if client == "Mainline" then
    local editor = Open("player")
    local classPart = assert(editor.partByKey["Class resource"])
    local wasPartOn = adapter.Presence(classPart, "player")
    if not wasPartOn then adapter.SetPresence(classPart, "player", true) mw:RunTimers() end
    assert(Homes.Open(editor, "Class resource"))
    mw:RunTimers()
    local painId = "Class resource/Resource/Ignore Pain (Warrior)"
    Homes.OpenState(editor, editor.homes.byKey["Class resource"])[painId] = true
    Refresh(editor)
    local painEntry
    for _, entry in ipairs(editor.entries) do
        if entry.heading == painId then painEntry = entry end
        assert(not (entry.setting and entry.setting.savedKey == "bars.showIgnorePain"),
            "player: Ignore Pain duration is still shown as a row inside its accordion")
    end
    assert(painEntry and painEntry.switch and painEntry.switch.savedKey == "bars.showIgnorePain",
        "player: Ignore Pain (Warrior) heading has no showIgnorePain switch")
    local frame = assert(HeadingFrame(editor, painEntry))
    local check = assert(frame.presence)
    assert(check:IsShown() and check:IsEnabled(), "player: Ignore Pain (Warrior) heading switch is not shown and enabled")
    local scope = M.EditorSpecs.ScopeOf(editor, painEntry.switch)
    local before = M.UnitEditorRows.ReadPresence(painEntry.switch, scope)
    World.FireScript(check, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(M.UnitEditorRows.ReadPresence(painEntry.switch, scope) == not before,
        "player: Ignore Pain (Warrior) heading switch did not toggle showIgnorePain")
    World.FireScript(check, "OnClick", "LeftButton")
    mw:RunTimers()
    assert(M.UnitEditorRows.ReadPresence(painEntry.switch, scope) == before,
        "player: Ignore Pain (Warrior) heading switch did not toggle back")
    if not wasPartOn then adapter.SetPresence(classPart, "player", wasPartOn) mw:RunTimers() end
end

-- Alt mana and Extra health put their master switch on an open top heading (never on Hide when) and their text toggle on Text.
do
    local editor = Open("player")
    local home = assert(editor.homes.byKey["Class resource"])
    assert(Homes.Open(editor, "Class resource"))
    mw:RunTimers()
    for _, spec in ipairs({
        { tab = "Alt mana", partKey = "Alt mana bar", head = "Class resource/Alt mana/Alt mana bar",
            saved = "bars.showAltMana", textHead = "Class resource/Alt mana/Text", textSaved = "bars.altManaTextEnabled",
            hideHead = "Class resource/Alt mana/Hide when" },
        { tab = "Extra health", partKey = "Extra health bar", head = "Class resource/Extra health/Extra health bar",
            saved = "bars.playerHPBarEnabled", textHead = "Class resource/Extra health/Text", textSaved = "bars.playerHPBarTextEnabled",
            hideHead = "Class resource/Extra health/Hide when" },
    }) do
        local part = assert(editor.partByKey[spec.partKey])
        local wasOn = adapter.Presence(part, "player")
        if wasOn then adapter.SetPresence(part, "player", false) mw:RunTimers() end
        local targetTab = assert(home.tabOf[spec.partKey])
        local tabButton
        for _, b in ipairs(editor.currentRows.widgets["tabs:" .. home.key].buttons) do
            if b.tab == targetTab then tabButton = b break end
        end
        assert(tabButton, "player: missing tab button for " .. spec.tab)
        World.FireScript(tabButton, "OnClick", "LeftButton")
        mw:RunTimers()
        local openState = Homes.OpenState(editor, home)
        openState[spec.textHead] = true
        openState[spec.hideHead] = true
        Refresh(editor)
        local firstSection, headEntry, textEntry, hideEntry
        for _, entry in ipairs(editor.entries) do
            if entry.section and not firstSection then firstSection = entry end
            if entry.heading == spec.head then headEntry = entry end
            if entry.heading == spec.textHead then textEntry = entry end
            if entry.heading == spec.hideHead then hideEntry = entry end
            assert(not (entry.setting and entry.setting.savedKey == spec.saved),
                "player: " .. spec.saved .. " is still shown as a row instead of its top heading switch")
            assert(not (entry.setting and entry.setting.savedKey == spec.textSaved),
                "player: " .. spec.textSaved .. " is still shown as a row instead of the Text heading switch")
        end
        assert(firstSection == headEntry, "player: " .. spec.tab .. " top switch heading is not the first section")
        assert(headEntry and not headEntry.disclosure and headEntry.switch and headEntry.switch.savedKey == spec.saved,
            "player: " .. spec.tab .. " top heading has no " .. spec.saved .. " switch")
        assert(textEntry and textEntry.switch and textEntry.switch.savedKey == spec.textSaved,
            "player: " .. spec.tab .. " Text heading has no " .. spec.textSaved .. " switch")
        assert(hideEntry and not hideEntry.switch,
            "player: " .. spec.tab .. " Hide when heading must not carry a switch")
        local frame = assert(HeadingFrame(editor, headEntry))
        local check = assert(frame.presence)
        assert(check:IsShown() and check:IsEnabled(), "player: " .. spec.tab .. " top switch must be shown and enabled while off")
        local scope = M.EditorSpecs.ScopeOf(editor, headEntry.switch)
        assert(M.UnitEditorRows.ReadPresence(headEntry.switch, scope) == false)
        World.FireScript(check, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(M.UnitEditorRows.ReadPresence(headEntry.switch, scope) == true,
            "player: " .. spec.tab .. " top switch did not turn the bar on")
        World.FireScript(check, "OnClick", "LeftButton")
        mw:RunTimers()
        assert(M.UnitEditorRows.ReadPresence(headEntry.switch, scope) == false,
            "player: " .. spec.tab .. " top switch did not turn the bar back off")
        if wasOn then adapter.SetPresence(part, "player", wasOn) mw:RunTimers() end
    end
end

-- Exact settings are local to the frame. Only a new sibling can borrow a compatible row.
do
    local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local mw = World.Open(root, client, {
        beforeCore = function(world)
            World.InstallNativeUnitInputs(world)
            local env = world.env
            env.GetCurrentKeyBoardFocus = function() return nil end
            env.IsControlKeyDown = function() return false end
            env.IsShiftKeyDown = function() return false end
            env.GetCursorPosition = function() return 360, 240 end
        end,
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    })
    local M = mw.M
    assert(M.Open("home"))
    mw:RunTimers()
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local ui = Rows.Open(mw, "target")
    local function Pick(kind)
        local part, row = Rows.Find(ui, function(item)
            return item.textSlot == "right" and item.control:find(".text." .. kind .. ".slot.", 1, true)
        end)
        assert(row and ui:SelectPart(part.key, false, row, "basics"))
        return row
    end
    local power = Pick("power")
    assert(ui:SetScope("player"))
    local hp = Pick("hp")
    assert(ui:SetScope("target") and ui.inspectedSetting == power, "Target lost its Power Text")
    assert(ui:SetScope("player") and ui.inspectedSetting == hp, "Player lost its HP Text")
    -- Vanilla has no Focus frame. Use another unvisited sibling with the same HP text slot.
    local sibling = M.SupportsFrameScope("focus") and "focus" or "targettarget"
    assert(ui:SetScope(sibling) and ui.inspectedSetting.savedKey == sibling .. ".hpTextRightFontSize", "wrong first visit")
    assert(ui:SetScope("player"))
    local access = M.EditorSpecs.RowAccess(hp, "player")
    local before = access.get()
    access.set(26)
    mw:RunTimers()
    ui:RefreshSelection()
    assert(ui.ownedFilter == nil, "the frame editor must keep its normal navigation")
    Rows.Show(mw, "player", function(item) return item.savedKey == hp.savedKey end)
    local slotRow = assert(ui.currentRows.widgets[hp.key])
    assert(slotRow.styleCopy and slotRow.styleCopy:IsShown(), "no single-size action on the right HP slot")
    local db = M.EnsureDB()
    local old, neighbor, shared = db.target.hpTextRightFontSize, db.target.hpTextLeftFontSize, db.general.frameDefaults
    local prev = shared and shared.hpTextRightFontSize
    local party, partyOn = db.gf_party.hpTextRightFontSize, db.gf_party.enabled
    db.gf_party.enabled = true
    M.SyncExternalHistoryState()
    World.FireScript(slotRow.styleCopy, "OnClick", "LeftButton")
    local picker = assert(ui.styleCopy.popup.GetPopup())
    for i, item in ipairs(ui.styleCopy.categories) do
        if item.key == "target" or item.key == "gf_party" then
            local check = picker._checks[i]
            check:SetChecked(true)
            World.FireScript(check, "OnClick", "LeftButton")
            assert(check.compare:GetText():find("-> 26", 1, true), "missing HP target prediction")
        end
    end
    assert(db.target.hpTextRightFontSize == old, "opening Copy to wrote the destination")
    World.FireScript(picker.run, "OnClick", "LeftButton")
    assert(db.target.hpTextRightFontSize == 26 and db.target.hpTextLeftFontSize == neighbor)
    assert((db.general.frameDefaults and db.general.frameDefaults.hpTextRightFontSize) == prev)
    assert(db.gf_party.hpTextRightFontSize == 26, "Party missed the HP slot")
    assert(M.Undo() and M.EnsureDB().target.hpTextRightFontSize == old and M.EnsureDB().gf_party.hpTextRightFontSize == party)
    M.EnsureDB().gf_party.enabled = partyOn
    M.SyncExternalHistoryState()
    mw:RunTimers()
    local create, prompt, message = mw.core.MSUF_CreateFactoryDefaultProfile, M.ShowPrompt
    mw.core.MSUF_CreateFactoryDefaultProfile = function() return { player = {} } end
    M.ShowPrompt = function(_, spec) message = spec end
    assert(M.ShowPageResetConfirm("uf_player") and message.text:find("26 > " .. before, 1, true))
    assert(access.get() == 26, "asking for reset changed the inherited size")
    M.CancelEditorReset()
    assert(message.onAccept() == false and access.get() == 26)
    mw.core.MSUF_CreateFactoryDefaultProfile, M.ShowPrompt = create, prompt
    access.set(before)
    mw:RunTimers()
    local box, open, scene, items = ui.unitBox, M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, list, _, pick) items, scene = list, pick end
    World.FireScript(box.samplePicker, "OnClick", "LeftButton")
    local steps = #M.historyUndo
    for _, id in ipairs({ "name", "low", "boss", "heal", "shield", "auras", "cast", "normal" }) do
        scene(id)
        mw:RunTimers()
        local sample = box._unitSample
        if id == "name" then assert(sample.name == M.Tr("High Commander of the Dawnwatch"))
        elseif id == "low" then assert(sample.hp < .1)
        elseif id == "boss" then assert(sample.hpMax > 1000000000)
        elseif id == "heal" then assert(sample.healAbsorb > 0)
        elseif id == "shield" then assert(sample.absorb > .4)
        elseif id == "auras" then assert(box._unitScene.auraSampleCount == 40)
        elseif id == "cast" then assert(box._castSample.name == M.Tr("Cataclysmic Arcane Detonation"))
        else assert(not box.previewExample) end
    end
    assert(#M.historyUndo == steps, "sample created undo steps")
    assert(ui:SetScope("targettarget"))
    World.FireScript(box.samplePicker, "OnClick", "LeftButton")
    for _, item in ipairs(items) do assert(item.value ~= "cast" and item.value ~= "auras") end
    M.Widgets.OpenDropdown = open
    local group = Rows.Open(mw, "party")
    local part, row = Rows.Find(group, "gf_party.hpBarAlpha")
    assert(group:Reveal("party", part.key, row))
    assert(group:SetScope("raid") and group.inspectedSetting.savedKey == "gf_raid.hpBarAlpha")
    assert(group:SetScope("party") and group.inspectedSetting == row)
end

assert(loneTabs > 0, "no home with a lone tab was opened (Group Debuffs)")
print(("PASS editor homes %s: %d unit settings in %d frames, %d group settings in %d groups, %d homes, %d tabs, %d sections"
    .. " (%d of groups), %d rows, %d switches (%d of groups, %d own switches of off parts free), %d list switches, %d picks,"
    .. " %d search hits, the player's clicks, tile seam, buff filter, %d column orders and the stacked layout, %d Dispel homes"
    .. " (%d picks, %d search hits), %d homes with a lone tab and no tab strip")
    :format(client, unitChecked, #scopes, checked - unitChecked, #gscopes, homesSeen, tabsOpened, sections, groupSections, rowsBuilt,
    switches, groupSwitches, ownSwitches, listSwitches, picks, hits, layouts, dispelHomes, dispelPicks, dispelHits, loneTabs))
