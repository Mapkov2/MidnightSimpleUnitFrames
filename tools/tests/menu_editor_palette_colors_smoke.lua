-- menu_editor_palette_colors_smoke.lua <repoRoot> <client>
--
-- A color the part's ••• palette sets is not listed a second time as a row (owner 2026-12-06): every part of every scope of the
-- unit and the group editor, Basics and the full list. What the row gave stays: the palette really sets the color and names its
-- undo step as the row did, a reveal ends on the palette's button, the
-- outline gear stays in the part, a color no palette sets keeps its row, and an open picker stops writing a color once its frame
-- is switched off.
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
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
M.Theme.ReducedMotionEnabled = function() return true end
assert(M.Open("home"))
mw:RunTimers()

local Rows, picked, flashed, step = M.EditorRows, nil, nil, nil
local InPalette = assert(Rows.InPalette, "the editor does not say which colors a palette sets")
M.Widgets.OpenColorContextPicker = function(_, owners) picked = owners end
M.Theme.PlayNeonFlash = function(widget) flashed = widget end
local Begin = M.BeginHistoryTransaction

-- The color rows the inspector lists, each with the focus of its outline gear (false without one).
local function Listed(ui)
    local out = {}
    for _, entry in ipairs(ui.entries) do
        local s = entry.setting
        if s and s.color then
            local widget = ui.unitEditorWidgets[s.key]
            local gear = widget and widget._msuf2OutlineGear
            out[s] = gear and (gear._msuf2OutlineFocus() or "outline") or false
        end
    end
    return out
end
-- The gear of that outline: beside the palette's button, or on another row of the part.
local function HasGear(ui, focus)
    local gear = ui.headerPalette and ui.headerPalette._msuf2OutlineGear
    if gear and gear:IsShown() and gear._msuf2OutlineFocus() == focus then return true end
    for _, entry in ipairs(ui.entries) do
        local widget = entry.setting and ui.unitEditorWidgets[entry.setting.key]
        gear = widget and widget._msuf2OutlineGear
        if gear and gear._msuf2OutlineFocus() == focus then return true end
    end
end
local function Near(a, b) return math.abs(a - b) < 0.002 end

local totals = { hidden = 0, kept = 0, bare = 0, gears = 0, bespoke = 0, routes = 0, shared = 0 }
-- The colors of a palette wait for one frame (two where it also holds a sibling frame's): its switch is read once for them
-- all, not once per color. The palette is asked at every refresh of the part.
local function FrameReads(ui, colors, where)
    local Specs, reads = M.EditorSpecs, 0
    local FrameOn = Specs.FrameOn
    Specs.FrameOn = function(...) reads = reads + 1 return FrameOn(...) end
    local set = InPalette(ui, colors)
    Specs.FrameOn = FrameOn
    assert(reads <= 2, where .. ": the palette read the frame's switch " .. reads .. " times for " .. #colors .. " colors")
    if #set > 2 and reads == 1 then totals.shared = totals.shared + 1 end
end
-- The undo step a palette color makes reads as its row's did: "<frame>, <color>" (Bindings_History STEP_LABEL).
local function StepName(ui, s)
    local label, place = s.localizedLabel and s.label or M.Tr(s.label), M.EditorSpecs.ScopeLabel(ui.mod, ui.scope)
    return place and place ~= "" and place ~= label and place .. ", " .. label or label
end
-- A frame's home lists no color as a row (owner 2026-12-16, Widgets_ContextColors' rule): each color the part offers sits
-- behind the dots of its section's heading. A reveal ends on them and opens no picker; their picker sets the color while it is
-- usable and names its undo step as the row did; one that waits greys the dots when nothing else is usable there.
local function CheckHomeColors(ui, part, where)
    local adapter = ui.mod.adapter
    -- The fixture writes saved values directly: read the rows again, as the parts list branch below does.
    ui.refreshEditorControls = true
    assert(ui:SelectPart(part.key, true, nil, "all"))
    mw:RunTimers()
    for _, s in ipairs(part.settings) do
        if s.color and not s.editorTwin and adapter.IsAvailable(s, ui.scope) then
            flashed, picked = nil, nil
            assert(ui:Reveal(ui.scope, part.key, s), where .. ": no reveal for the color " .. tostring(s.label))
            local dots = ui.colorDots and ui.colorDots[s]
            assert(dots and dots:IsVisible() and flashed == dots and not picked, where .. ": the reveal of " .. tostring(s.label) .. " missed its dots")
            local widget = ui.unitEditorWidgets[s.key]
            assert(not (widget and widget:IsVisible()), where .. ": the color " .. tostring(s.label) .. " has a visible row")
            if dots._msuf2OutlineGear and dots._msuf2OutlineGear:IsShown() then totals.gears = totals.gears + 1 end
            local d = dots.dots
            local offered = d.colors and Rows.InPalette(ui, d.colors) or {}
            if ui.mod.id == "groupframes" and not dots:IsEnabled() then
                assert(not offered[1] or d.part.presence and M.UnitEditorRows.PartOff(ui, d.part), where .. ": editable colors are locked")
                assert(dots.reason and dots.reason ~= "", where .. ": no reason for disabled dots")
                totals.kept = totals.kept + 1
            elseif offered[s] and d.own and d.sources[1] == d.own then
                World.FireScript(dots, "OnClick", "LeftButton")
                local label = offered[s].decl.colorLabel or s.label
                local shared = s.savedKey:match("^general%.") or s.savedKey:find("^general%.", 1, true)
                    or s.control:match("%.class%.power%.full%.resource%.color$") or s.control:match("%.castbar%.text%.color%.")
                    or s.control:match("%.portrait%.%a+%.color$")
        if s.control:match("%.bar%.gradient%.%a+%.color$") then shared = not M.EnsureDB()[ui.scope].hlOverride end
                if shared and ui.mod.id == "unitframes" then label = label .. " (all frames)" end
                local owner
                for _, o in ipairs(picked or {}) do if o._msuf2ColorLabel == label then owner = o end end
                assert(owner, where .. ": the dots do not set " .. tostring(s.label))
                M.BeginHistoryTransaction = function(name) step = name return false end
                owner:_msuf2BeginColorInteraction()
                M.BeginHistoryTransaction = Begin
                assert(tostring(step) == StepName(ui, s), where .. ": the undo step of " .. tostring(s.label) .. " reads " .. tostring(step))
                totals.hidden = totals.hidden + 1
            elseif offered[s] then
                totals.bespoke = totals.bespoke + 1
            else
                if d.sources[1] == d.own and not d.sources[2] and not next(offered) then
                    assert(not dots:IsEnabled() and dots.reason, where .. ": the dots of " .. tostring(s.label) .. " are live with no color to set")
                end
                totals.kept = totals.kept + 1
            end
        end
    end
end
-- All frames hides even waiting colors. Its steps are homes: each color sits behind its section's dots, a reveal ends on them,
-- waiting ones grey the dots with a reason, and the dots' picker sets a usable color and names its undo step as the row did.
local function CheckDefaults(ui)
    local waiting, live = 0, 0
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings or {}) do
            if M.Widgets.IsDetailColor(s) and not s.editorTwin and ui.mod.adapter.IsAvailable(s, ui.scope) then
                local where = "All frames > " .. part.key .. " > " .. s.label
                flashed, picked = nil, nil
                assert(ui:Reveal(ui.scope, part.key, s), where .. ": no reveal")
                local button = ui.colorDots and ui.colorDots[s]
                assert(button and button:IsVisible() and flashed == button and not picked, where .. ": missed dots")
                for _, entry in ipairs(ui.entries) do assert(entry.setting ~= s, where .. ": color row still listed") end
                local offered = button.dots.colors and Rows.InPalette(ui, button.dots.colors) or {}
                if not button:IsEnabled() then
                    assert(not offered[1] and button.reason and button.reason ~= "", where .. ": unexplained or incorrect lock")
                    waiting = waiting + 1
                elseif offered[s] then
                    World.FireScript(button, "OnClick", "LeftButton")
                    assert(picked and #picked >= #offered, where .. ": missing picker colors")
                    local d = button.dots
                    -- A bespoke source (the castbar palette) names its own entries, as the part view's bespoke palettes did.
                    if d.own and d.sources[1] == d.own or part.appearanceKind or s.label == "Unavailable fill color" then
                        local owner
                        for _, item in ipairs(picked) do
                            if item._msuf2ColorLabel == (offered[s].decl.colorLabel or s.label) then owner = item end
                        end
                        assert(owner, where .. ": missing picker entry")
                        M.BeginHistoryTransaction = function(name) step = name return false end
                        owner:_msuf2BeginColorInteraction()
                        M.BeginHistoryTransaction = Begin
                        assert(tostring(step) == StepName(ui, s), where .. ": wrong undo label " .. tostring(step))
                    end
                    live = live + 1
                end
            end
        end
    end
    assert(waiting > 0 and live > 0, "missing waiting or editable All frames colors")
end
local function CheckPart(ui, part, where)
    if ui.homes then return CheckHomeColors(ui, part, where) end
    -- Without the rule: every color row the part lists.
    Rows.InPalette = function() return {} end
    ui.refreshEditorControls = true
    assert(ui:SelectPart(part.key, true, nil, "all"))
    mw:RunTimers()
    World.OpenSections(ui)
    local before = Listed(ui)
    Rows.InPalette = InPalette
    ui:RefreshSelection()
    World.OpenSections(ui)
    local after, offered = Listed(ui), ui.inPalette or {}
    local named, taken = {}, {}
    for _, button in ipairs(ui.actionButtons) do
        local colors = button:IsShown() and button.action.colors
        for _, s in ipairs(colors or {}) do named[s] = true end
        if colors then FrameReads(ui, colors, where) end
    end
    for _, s in ipairs(offered) do taken[s.savedKey] = true end
    for s, focus in pairs(before) do
        assert(after[s] ~= nil or offered[s], where .. ": lost the color " .. tostring(s.label))
        assert(not (after[s] ~= nil and offered[s]), where .. ": the palette sets " .. tostring(s.label) .. " and its row is listed too")
        if offered[s] then
            totals.hidden = totals.hidden + 1
            if focus then
                totals.gears = totals.gears + 1
                assert(HasGear(ui, focus), where .. ": the outline gear left the part with " .. tostring(s.label))
            end
        elseif named[s] then
            -- The palette names it and cannot set it now: it waits for a switch (greyed), its saved key has another row there, or
            -- it has no color spec to set it through.
            totals.kept = totals.kept + 1
            assert(ui.unitEditorWidgets[s.key]._msuf2AppliedEnabled == false or taken[s.savedKey]
                or not M.EditorSpecs.RowAccess(s, M.EditorSpecs.ScopeOf(ui, s)),
                where .. ": " .. tostring(s.label) .. " is editable, yet neither in the palette nor greyed")
        else
            totals.bare = totals.bare + 1
        end
    end
    if #offered == 0 then return end
    assert(ui:SelectPart(part.key, true, nil, "basics"))
    for _, entry in ipairs(ui.entries) do
        assert(not offered[entry.setting], where .. ": Basics lists a color of the palette")
    end
    -- A reveal of a color without a row ends on the palette's button and opens no picker; it has no row in any section, so
    -- none of the closed sections opens for it.
    local button = assert(ui.headerPalette, where .. ": no palette button")
    local open = ui.currentRows.openDetails
    for name in pairs(open) do open[name] = false end
    flashed, picked = nil, nil
    assert(ui:Reveal(ui.scope, part.key, offered[1]) and flashed == button and not picked, where .. ": the reveal missed the palette")
    assert(ui.inspectedKey == part.key and Listed(ui)[offered[1]] == nil, where .. ": the reveal listed the color's row")
    for name, shown in pairs(ui.currentRows.openDetails) do
        assert(not shown, where .. ": the reveal of a color without a row opened the section " .. name)
    end
    -- A search route that reached the color's row (the colors page itself is not routed into the editor) ends there as well.
    local first = offered[1]
    local exact = { controlId = first.control, editorScope = ui.scope }
    Rows.InPalette = function() return {} end
    ui.refreshEditorControls = true
    local routed = M.EditorPilot.RevealResult(first.page, exact)
    Rows.InPalette = InPalette
    ui:RefreshSelection()
    if routed then
        flashed, picked = nil, nil
        assert(M.EditorPilot.RevealResult(first.page, exact) and flashed == ui.headerPalette and not picked,
            where .. ": the search route to " .. tostring(first.label) .. " missed the palette")
        totals.routes = totals.routes + 1
    end
    ui.refreshEditorControls = true
    assert(ui:SelectPart(part.key, true, nil, "all"))
    -- The palette sets every color whose row left the list, and names the undo step as the row did.
    offered = ui.inPalette
    World.FireScript(button, "OnClick", "LeftButton")
    assert(picked and #picked >= #offered, where .. ": the palette offers fewer colors than left the list")
    local owners, own = picked, button.action.label == "Colors"
    if not own then totals.bespoke = totals.bespoke + 1 end
    for index, s in ipairs(offered) do
        if not own then
            -- The adapter's own palette reads its colors from the page: what the row's spec writes must show there.
            local access = offered[s]
            local r, g, b, a = access.get()
            local mark = 0.2 + index / 200
            access.set(0.137, mark, 0.613, a)
            local found
            for _, owner in ipairs(owners) do
                local r2, g2, b2 = owner:GetRGB()
                found = found or Near(r2, 0.137) and Near(g2, mark) and Near(b2, 0.613)
            end
            assert(found, where .. ": the palette does not set " .. tostring(s.label))
            access.set(r, g, b, a)
        else
            M.BeginHistoryTransaction = function(label) step = label return false end
            owners[index]:_msuf2BeginColorInteraction()
            M.BeginHistoryTransaction = Begin
            assert(tostring(step) == StepName(ui, s), where .. ": the undo step of " .. tostring(s.label) .. " reads " .. tostring(step))
        end
    end
    mw:RunTimers()
end
local function Sized(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 20000)
    ui:Layout()
    return ui
end
local function CheckEditor(ui, editor)
    Sized(ui)
    for _, scope in ipairs(ui.mod.spec.scopes) do
        if ui:SetScope(scope) or ui.scope == scope then
            for _, part in ipairs(ui.parts) do
                local colors = false
                for _, s in ipairs(part.settings or {}) do colors = colors or s.color end
                if colors then CheckPart(ui, part, editor .. " " .. scope .. " > " .. part.key) end
            end
        end
    end
end
local function Color(part, label)
    for _, s in ipairs(part.settings) do
        if s.color and s.label == label then return s end
    end
end

World.FireScript(assert(M.navButtons.uf_player), "OnClick", "LeftButton")
mw:RunTimers()
-- Unit Frames opens on its All frames tab (the looks) the first time; Player is the next tab.
assert(M.activeKey == "looks_units", "Unit Frames did not open on All frames")
World.FireScript(M.cache.looks_units.looksUI.selector.buttons[2], "OnClick", "LeftButton")
mw:RunTimers()
local unit = assert(M.cache.uf_editor.editorUI)
CheckEditor(unit, "unit")
-- A castbar override color joins the unit's castbar palette with its switch: its greyed row leaves the list then.
local general = M.EnsureDB().general
general.playerCastbarOverrideEnabled, general.playerCastbarOverrideMode, general.focusCastbarOverrideEnabled = true, "CUSTOM", true
for _, scope in ipairs({ "player", "focus" }) do
    if unit:SetScope(scope) and unit.partByKey.Castbar then
        local hidden = totals.hidden
        CheckPart(unit, unit.partByKey.Castbar, "unit " .. scope .. " > Castbar, override on")
        if unit.homes then
            -- A home has the override color behind the dots of the Castbar's Color section once its switch and Custom are on.
            local row
            for _, s in ipairs(unit.partByKey.Castbar.settings) do
                if s.color and s.control:find(".override.custom.color", 1, true) and unit.mod.adapter.IsAvailable(s, scope) then row = s end
            end
            assert(row and unit:Reveal(scope, "Castbar", row) and unit.colorDots[row] and unit.colorDots[row]:IsVisible()
                and M.EditorSpecs.RowAccess(row, scope).enabled(), scope .. ": the castbar override color is not behind the dots")
        else
            assert(totals.hidden == hidden + 1, scope .. ": the castbar override color kept its row beside the palette")
        end
    end
end

-- An open picker outlives the switch of its frame: a write that refreshes no menu ("/msuf reset") switches the frame off, and the
-- picker's color then reports itself disabled and writes nothing: isEnabled asks the switch again, not a read of an earlier run.
do
    local opens, targets, picker = M.Widgets.OpenContextColors, nil, nil
    assert(unit:SetScope("target") or unit.scope == "target")
    for _, part in ipairs(unit.parts) do
        -- A home shows no palette button: the part's palette (the one the parts list and the group editor show) is asked directly,
        -- so the picker it opens is the same.
        local palette = unit.homes and not part.utility and unit:SelectPart(part.key, true, nil, "all") and Rows.PartPalette(unit, part)
        local offered = palette and InPalette(unit, palette.colors)
        if not unit.homes and not part.utility and unit:SelectPart(part.key, true, nil, "all") and unit.headerPalette
            and unit.headerPalette:IsShown() then
            offered = unit.inPalette
        end
        if offered then
            local want
            for _, row in ipairs(offered) do
                local access = offered[row]
                if not want and M.EditorSpecs.UnitOf(row, M.EditorSpecs.ScopeOf(unit, row)) == "target" and not access.decl.alwaysOn then
                    want = access.decl.colorLabel or row.label
                end
            end
            if want then
                M.Widgets.OpenContextColors = function(_, _, given) targets = given end
                if palette then palette.click(unit.inspectorPanel) else World.FireScript(unit.headerPalette, "OnClick", "LeftButton") end
                M.Widgets.OpenContextColors = opens
                for _, target in ipairs(targets or {}) do
                    if target.label == want then picker = target end
                end
                if picker then break end
            end
        end
    end
    assert(picker, "no palette of the target frame with a color that waits for its switch")
    local saved = mw.env.MSUF_DB
    saved.target = saved.target or {}
    local was = saved.target.enabled
    assert(M.UnitPage.FrameEnabled("target") and picker.isEnabled(), "the picker's color is not editable while the target frame is on")
    saved.target.enabled = false
    assert(not M.UnitPage.FrameEnabled("target"), "the fixture did not switch the target frame off")
    assert(not picker.isEnabled(), "an open picker still reports its color editable after its frame was switched off")
    local r, g, b, a = picker.getRGB()
    picker.setRGB(r < 0.5 and 0.9 or 0.1, g < 0.5 and 0.9 or 0.1, b, a)
    local r2, g2 = picker.getRGB()
    assert(Near(r2, r) and Near(g2, g), "an open picker wrote its color onto a frame that is off")
    saved.target.enabled = was
    assert(picker.isEnabled(), "the picker's color stayed disabled after its frame was switched on again")
    unit:SetScope("player")
end

-- No frame or group catalog has a row for the absorb colors (owner 2026-12-18): the Absorbs, Heal absorbs and Heal prediction
-- headings of the Health bar carry the dots. The color is the one of All frames; the absorb picker's opacity is the frame's own.
local ABSORB_SECTIONS = { Absorbs = { "Absorb", "absorbBarOpacity" }, ["Heal absorbs"] = { "Heal absorb", "healAbsorbBarOpacity" },
    ["Heal prediction"] = { "Heal prediction" } }
local function AbsorbDots(ui, scope)
    if not ui.homes then return end
    assert(ui.scope == scope or ui:SetScope(scope))
    local key = ui.mod.id == "groupframes" and "gf_" .. scope or scope
    for name, want in pairs(ABSORB_SECTIONS) do
        local part, row
        for _, p in ipairs(ui.parts) do
            for _, s in ipairs(p.settings or {}) do
                local section = not row and ui.mod.adapter.IsAvailable(s, scope) and M.UnitEditorHomes.SectionOf(ui.homes, p, s)
                if section and section.name == name and section.home.key == "Health bar" then part, row = p, s end
            end
        end
        local where = scope .. " > Health bar > " .. name
        assert(row and ui:Reveal(scope, part.key, row), where .. ": no row to reveal")
        mw:RunTimers()
        local dots = assert(ui.headingActions["Health bar//" .. name], where .. ": no color dots")
        assert(dots:IsVisible() and dots:IsEnabled(), where .. ": the dots are hidden or greyed")
        local opens, given = M.Widgets.OpenContextColors, nil
        M.Widgets.OpenContextColors = function(_, _, targets) given = targets end
        World.FireScript(dots, "OnClick", "LeftButton")
        M.Widgets.OpenContextColors = opens
        local target = assert(given and given[1], where .. ": the dots open no color")
        assert(target.label == want[1] .. " (all frames)" and not given[2], where .. ": the dots open " .. tostring(target.label))
        target.setRGB(0.25, 0.5, 0.75)
        local r, g, b = target.getRGB()
        assert(Near(r, 0.25) and Near(g, 0.5) and Near(b, 0.75), where .. ": the picker did not set the color")
        if want[2] then
            local shared, UF, conf = general[want[2]], mw.core.UF, mw.env.MSUF_DB[key]
            local function Drawn() return UF.ConfigScopedValue(conf, general, want[2]) end
            -- Cancel gives the opacity back to All frames, or back to the frame's own value from before the picker opened.
            general[want[2]] = 0.5
            for _, own in ipairs({ false, 0.8 }) do
                if own then target.setRGB(r, g, b, own) end
                local before = target.captureState()
                target.setRGB(r, g, b, 0.3)
                assert(Near(Drawn(), 0.3), where .. ": the picker's opacity is not drawn")
                target.restoreState(before)
                assert((UF.BarKeyOwned(conf, want[2]) == true) == (own ~= false) and Near(Drawn(), own or 0.5),
                    where .. ": Cancel left the frame at opacity " .. tostring(Drawn()) .. ", cut off from All frames")
            end
            general[want[2]] = shared
            target.setRGB(r, g, b, 0.4)
            assert(Near(target.getOpacity(), 0.4) and general[want[2]] == shared and mw.env.MSUF_DB[key][want[2]] ~= nil,
                where .. ": the picker's opacity did not stay on the frame")
        end
    end
end
AbsorbDots(unit, "player")

CheckDefaults(Sized(assert(M.EditorPilot.Open("all frames"))))
-- Channel ticks has no color row either (owner 2026-12-19): on All frames its heading's dots open the last tick color.
do
    local ui, part, row, section = Sized(assert(M.EditorPilot.Open("all frames")))
    for _, p in ipairs(ui.parts) do
        for _, s in ipairs(p.settings or {}) do
            local at = not row and M.UnitEditorHomes.SectionOf(ui.homes, p, s)
            if at and at.name == "Channel ticks" then part, row, section = p, s, at end
        end
    end
    local where = "All frames > Channel ticks"
    assert(row and ui:Reveal(ui.scope, part.key, row), where .. ": no row to reveal")
    mw:RunTimers()
    local dots = assert(ui.headingActions[section.home.key .. "//Channel ticks"], where .. ": no color dots")
    assert(dots:IsVisible() and dots:IsEnabled(), where .. ": the dots are hidden or greyed")
    local opens, given = M.Widgets.OpenContextColors, nil
    M.Widgets.OpenContextColors = function(_, _, targets) given = targets end
    World.FireScript(dots, "OnClick", "LeftButton")
    M.Widgets.OpenContextColors = opens
    local target = assert(given and given[1], where .. ": the dots open no color")
    assert(target.label == "Last channel tick" and not given[2], where .. ": the dots open " .. tostring(target.label))
    target.setRGB(0.25, 0.5, 0.75)
    local saved = general.castbarLastTickColor
    assert(type(saved) == "table" and Near(saved[1], 0.25) and Near(saved[3], 0.75), where .. ": the picker did not save the color")
end
local group = Sized(assert(M.GroupEditor.Open("party")))
-- An off group keeps disabled section dots and explains why.
assert(group:SetScope("party") and group:SelectPart("Group Border", true, nil, "all"))
World.OpenSections(group)
local color = assert(Color(group.partByKey["Group Border"], "Group Border Color"))
assert(group:Reveal("party", "Group Border", color))
local locked = assert(group.colorDots[color])
assert(not M.EditorSpecs.FrameOn("gf_party") and Listed(group)[color] == nil and not locked:IsEnabled() and locked.reason ~= ""
    and locked.reason and not locked.dots.offered[color], "Party is off, yet its dots offer Group Border Color or give no reason")
-- The walk and the cases below read the groups as a player who uses them has them: on.
local saved = mw.env.MSUF_DB
for _, kind in ipairs({ "party", "raid", "mythicraid" }) do
    saved["gf_" .. kind] = saved["gf_" .. kind] or {}
    saved["gf_" .. kind].enabled = true
end
mw.core.GF.InvalidateConfCache()
local groupHidden, groupWaiting, groupGears = totals.hidden, totals.kept, totals.gears
CheckEditor(group, "group")
-- Party and the raids list homes; Pets and Allied bosses keep their parts list.
local groupHomes = group.mod.adapter.Homes and group.mod.adapter.Homes("party") ~= nil
assert(totals.hidden > groupHidden + 10, "the walk of the group editor met too few editable palette colors")
local function HomeDots(ui, part, s, where)
    flashed, picked = nil, nil
    assert(ui:Reveal(ui.scope, part.key, s), where .. ": no reveal for " .. s.label)
    mw:RunTimers()
    local button = assert(ui.colorDots[s], where .. ": no dots for " .. s.label)
    assert(button:IsVisible() and flashed == button and not picked and Listed(ui)[s] == nil, where .. ": missed dots")
    return button
end
if groupHomes then
    -- The owner's case in a home: Group Border Color keeps its outline gear beside its dots.
    assert(group:SetScope("party"))
    local border = group.partByKey["Group Border"]
    local widget = HomeDots(group, border, color, "party > Group border")
    local gear = widget._msuf2OutlineGear
    assert(gear and gear:IsShown() and gear._msuf2OutlineFocus() == "core.group.border.party", "the group border's outline gear is gone")
    -- Picked again after Frame Outline (another outline color), the button keeps the gear of its own border.
    assert(group:SelectPart("Frame Outline", true, nil, "all") and group:SelectPart("Group Border", true, nil, "all"))
    widget = HomeDots(group, border, color, "party > Group border picked again")
    assert(widget._msuf2OutlineGear and widget._msuf2OutlineGear:IsShown() and widget._msuf2OutlineGear._msuf2OutlineFocus() == "core.group.border.party",
        "a part picked again shows another part's outline gear")
    -- The same dots track the custom spell slot, including a change to an empty slot.
    local party, corner = mw.env.MSUF_DB.gf_party, assert(group.partByKey["Corner indicators"])
    local custom, slotTR
    for _, s in ipairs(corner.settings) do
        if s.control == "menu2.gf_indicators.group.corner.editor.color" then custom = s end
        if s.control == "menu2.gf_indicators.group.corner.assignment.tr" then slotTR = s end
    end
    party.enabled, party.ciEnabled, party.ciSlotTL = true, true, "custom"
    M.SetMenuStateValue("gfCornerSlotSelection", "TL")
    mw.core.GF.InvalidateConfCache()
    CheckPart(group, corner, "group party > Corner indicators, custom spell slot")
    assert(HomeDots(group, corner, custom, "party > Corner indicators, custom spell slot").dots.offered[custom])
    assert(group:Reveal("party", corner.key, slotTR) and group.unitEditorWidgets[slotTR.key]:IsVisible())
    group.unitEditorWidgets[slotTR.key]._msuf2CommandAction.set("none")
    mw:RunTimers()
    assert(not HomeDots(group, corner, custom, "party > Corner indicators, after another slot").dots.offered[custom])
    -- The color's write has the editor read again: Priority's "Reset to default" shows in its home's strip once the outline color is its own.
    assert(group:SetScope("priority") and group:SelectPart("Frame Outline", true, nil, "all"))
    mw:RunTimers()
    local function Reset()
        for _, button in ipairs(group.homeActionButtons or {}) do
            if button:IsVisible() and button.action.label == "Reset to default" and button.part.key == "Frame Outline" then return button end
        end
    end
    assert(not Reset(), "Priority starts with an outline color of its own")
    local outline
    for _, s in ipairs(group.partByKey["Frame Outline"].settings) do
        if s.color and s.savedKey and s.savedKey:find("barOutlineColor", 1, true) and group.mod.adapter.IsAvailable(s, "priority") then outline = s end
    end
    widget = HomeDots(group, group.partByKey["Frame Outline"], assert(outline, "Priority has no frame outline color row"), "priority")
    World.FireScript(widget, "OnClick", "LeftButton")
    widget = assert(picked and picked[1])
    assert(widget._msuf2ColorLabel == outline.label)
    widget:_msuf2BeginColorInteraction()
    widget._msuf2OnColorChanged(0.2, 0.3, 0.4, 1)
    widget:_msuf2CommitColorInteraction()
    mw:RunTimers()
    group.inspectorPanel:SetVerticalScroll(0)
    group:Paint()
    assert(Reset(), "no Reset to default after the dots set the outline color")
else
-- The owner's case: Party > Group border lists no color row while its palette sets Group Border Color.
assert(group:SetScope("party") and group:SelectPart("Group Border", true, nil, "all"))
World.OpenSections(group)
assert(Listed(group)[color] == nil and group.inPalette[color], "Party > Group border lists the color its palette sets")
picked = nil
World.FireScript(group.headerPalette, "OnClick", "LeftButton")
assert(picked and picked[1]._msuf2ColorLabel == "Group Border Color")
local gear = group.headerPalette._msuf2OutlineGear
assert(gear and gear:IsShown() and gear._msuf2OutlineFocus() == "core.group.border.party", "the group border's outline gear is gone")
-- The one palette button serves every part: after a part with another outline color, the gear is this part's again, and a part
-- picked again (it keeps its entries and its palette colors, R6) lists no color row either. Whole group's palette also sets that
-- outline color, a row of the Frame Outline part: the inspector asks only for a part's own rows, so the gear stays with its part.
local function GearFocus()
    local shown = group.headerPalette._msuf2OutlineGear
    return shown and shown:IsShown() and shown._msuf2OutlineFocus()
end
assert(group:SelectPart("Frame Outline", true, nil, "all") and GearFocus() and GearFocus() ~= "core.group.border.party",
    "Frame Outline's palette shows no outline gear of its own")
assert(group:SelectPart(group.mod.spec.global, true, nil, "all") and not GearFocus(), "Whole group shows the gear of another part's color")
assert(group:SelectPart("Group Border", true, nil, "all") and GearFocus() == "core.group.border.party",
    "a part picked again shows another part's outline gear")
assert(Listed(group)[color] == nil and group.inPalette[color], "a part picked again lists the color its palette sets")
-- The color of the selected corner slot leaves the list while that slot holds a custom spell, and has its row back once another
-- slot is picked through its own row.
local party, corner = mw.env.MSUF_DB.gf_party, assert(group.partByKey["Corner indicators"])
local custom, slotTR
for _, s in ipairs(corner.settings) do
    if s.control == "menu2.gf_indicators.group.corner.editor.color" then custom = s end
    if s.control == "menu2.gf_indicators.group.corner.assignment.tr" then slotTR = s end
end
party.enabled, party.ciEnabled, party.ciSlotTL = true, true, "custom"
M.SetMenuStateValue("gfCornerSlotSelection", "TL")
mw.core.GF.InvalidateConfCache()
CheckPart(group, corner, "group party > Corner indicators, custom spell slot")
assert(group.inPalette[custom], "the palette does not set the color of the selected custom spell slot")
group.unitEditorWidgets[slotTR.key]._msuf2CommandAction.set("none")
mw:RunTimers()
World.OpenSections(group)
assert(not group.inPalette[custom] and Listed(group)[custom] ~= nil, "the corner color has no row after another slot was picked")
-- The picker's commit has the editor read again, as the row's own write did: Priority's "Reset to default" shows once its palette set
-- the frame outline color.
assert(group:SetScope("priority") and group:SelectPart("Frame Outline", true, nil, "all"))
assert(group.actionButtons[1].action.label ~= "Reset to default", "Priority starts with an outline color of its own")
local outline
for index, s in ipairs(group.inPalette) do
    if s.savedKey:find("barOutlineColor", 1, true) then outline = index end
end
World.FireScript(group.headerPalette, "OnClick", "LeftButton")
picked[assert(outline, "Priority's palette does not set the frame outline color")]._msuf2OnColorChanged(0.2, 0.3, 0.4, 1)
picked[outline]:_msuf2CommitColorInteraction()
mw:RunTimers()
assert(group.actionButtons[1].action.label == "Reset to default" and group.actionButtons[1]:IsShown(), "no Reset to default after the palette set it")
end
if groupHomes then AbsorbDots(group, "party") end

if unit.homes and groupHomes then
    assert(totals.kept > groupWaiting and totals.hidden > groupHidden and totals.gears > groupGears,
        "the group walk missed disabled dots, editable colors or outline gears")
else
    assert(totals.hidden > 0 and totals.kept > 0 and totals.gears > 0 and (totals.bespoke > 0 or unit.homes) and totals.routes > 0,
        ("the walk met no palette color: %d hidden, %d kept, %d gears, %d bespoke, %d routes"):format(totals.hidden, totals.kept,
        totals.gears, totals.bespoke, totals.routes))
    assert(totals.shared > 0, "the walk met no palette of three colors that wait for one frame")
end
print(("OK palette colors %s: %d rows left the list, %d wait greyed, %d have no palette, %d with a gear, %d search routes"):format(client,
    totals.hidden, totals.kept, totals.bare, totals.gears, totals.routes))
