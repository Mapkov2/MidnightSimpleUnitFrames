-- The editor's rows carry the outline gear their 7.0 page rows had. 7.0's rule (ConsiderOutlineOverview) gave it to a color, or a
-- slider that sets a width, whose key names a border or an outline (text and font outlines excluded) or which an outline provider
-- covers. The test restates that rule from the row's key and label, checks every row of every scope and part against it, then
-- pins named rows by hand: the provider rows (scope read when the gear is clicked) and the rows that describe themselves. The
-- gear opens the outline popup, writes through one undo step, refuses in combat and closes with its row.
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
local M, env, core = mw.M, mw.env, mw.core

local function Click(widget) World.FireScript(widget, "OnClick", "LeftButton") end
local function Size(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 20000)
    ui:Layout()
end

-- The 7.0 rule. id is the row's first written key, else its control id.
local function WidthKey(id)
    return id:find("thickness", 1, true) or id:find("size", 1, true) or id:match("borderwidth$") or id:match("outlinewidth$")
        or id:match("outline$") or id:match("border$")
end
local function FrameBorder(id, label)
    if label:find("text outline", 1, true) or label:find("font outline", 1, true) then return false end
    if id:find("nooutline", 1, true) or id:find("fontoutline", 1, true) or id:find("textoutline", 1, true) or id:find("text.outline", 1, true) then
        return false
    end
    if id:match("castoutline$") or (id:find("font", 1, true) and not id:find("border", 1, true)) then return false end
    return id:find("border", 1, true) or id:find("outerframe", 1, true) or id:match("%.rim$") or id:find("outline", 1, true)
end
-- The fields an outline provider covers: they need no border in their name.
local FRAME_FIELDS = { barOutlineThickness = true, barOutlineColorR = true, barOutlineColorMode = true }
local GROUP_FIELDS = { targetIndicatorSize = "target", hlFocusSize = "focus", hlFocusColorR = "focus", groupBorderSize = "border",
    groupBorderR = "border" }
local function Wanted(kind, id, field, label)
    if not kind then return false end
    local lower = id:lower()
    local provider = FRAME_FIELDS[field] or GROUP_FIELDS[field] or field == "castbarOutlineThickness"
    if not (provider or FrameBorder(lower, label:lower())) then return false end
    return kind ~= "slider" or WidthKey(lower) ~= nil
end
-- Where the popup opens: a provider row on the row's scope, else the row's own description.
local function Focus(group, scope, field, id)
    if field == "castbarOutlineThickness" then return "core.castbar.outline" end
    if FRAME_FIELDS[field] then return "core.frame." .. (group and "gf_" .. scope or scope == "all frames" and "shared" or scope) end
    if GROUP_FIELDS[field] then return "core.group." .. GROUP_FIELDS[field] .. "." .. scope end
    return "outline." .. id
end

-- Named rows: scope|part|saved key (or control id) -> where the gear opens.
local PINS = {
    ["player|Borders and highlights|player.barOutlineThickness"] = "core.frame.player",
    ["player|Borders and highlights|player.barOutlineColorA"] = "core.frame.player",
    ["player|Borders and highlights|player.highlightBorderThickness"] = "outline.general.highlightBorderThickness",
    ["player|Borders and highlights|player.powerBarBorderThickness"] = "outline.player.powerBarBorderThickness",
    ["player|Castbar icon|general.castbarPlayerIconBorderThickness"] = "outline.general.castbarPlayerIconBorderThickness",
    ["all frames|Outline and borders|bars.barOutlineThickness"] = "core.frame.shared",
    ["all frames|Outline and borders|general.barOutlineColorA"] = "core.frame.shared",
    ["all frames|Castbar|general.castbarOutlineThickness"] = "core.castbar.outline",
    ["all frames|Auras|auras3.shared.appearanceIconStyles.buff.styleBorderThickness"] =
        "outline.menu2.auras3_styling.auras.style.appearance.icon-style.styleborderthickness",
}
local GROUP_PINS = {
    ["party|Group Border|gf_party.groupBorderR"] = "core.group.border.party",
    ["party|Group Border|gf_party.groupBorderSize"] = "core.group.border.party",
    ["party|Focus Highlight|gf_party.hlFocusColorR"] = "core.group.focus.party",
    ["party|Frame Outline|gf_party.barOutlineColorA"] = "core.frame.gf_party",
    ["party|Portrait|gf_party.portraitBorderThickness"] = "outline.gf_party.portraitBorderThickness",
    ["raid|Group Border|gf_raid.groupBorderR"] = "core.group.border.raid",
    ["raid|Focus Highlight|gf_raid.hlFocusColorR"] = "core.group.focus.raid",
    ["mythicraid|Group Border|gf_mythicraid.groupBorderR"] = "core.group.border.mythicraid",
    ["mythicraid|Focus Highlight|gf_mythicraid.hlFocusColorR"] = "core.group.focus.mythicraid",
    ["raid|Target Highlight|gf_raid.targetIndicatorSize"] = "core.group.target.raid",
    ["raid|Frame Outline|gf_raid.barOutlineThickness"] = "core.frame.gf_raid",
}
-- 7.0's IsWidthKey takes no "padding": the Group Border padding keeps no gear.
local NO_GEAR = "party|Group Border|gf_party.groupBorderPadding"
-- Rows that carry a gear, per client; a change here is a change of what the rule finds. Counted with every section of the full
-- list open (the counts before, 76 51 65 69 64, left out the rows of sections that opened closed).
-- Group Border and Focus Highlight now expose their color gears in each supported raid scope as well. Target of Target and Focus
-- Target draw no highlight border and list no thickness for it.
local COUNTS = { Mainline = 87, Vanilla = 55, TBC = 71, Mists = 78, Forever = 72 }

local popup
local function Popup(gear)
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame.anchor == gear and frame.select and frame.apply then popup = frame end
    end
    return assert(popup, "the gear opened no popup")
end
local function Holder(widget)
    local frame = widget
    while frame and not frame._msuf2EditorRow do frame = frame:GetParent() end
    return assert(frame, "the row has no editor holder")
end

local rows, count, pinned = {}, 0, 0
-- Every gear of the scope opens its popup where it should. The gear reads the active page, so this runs while the editor is active.
local function ClickRows(scoped)
    for name, row in pairs(scoped) do
        assert(row.ui:SelectPart(row.part, true, nil, row.mode))
        mw:RunTimers()
        assert(row.gear:IsShown(), name .. ": the gear is hidden with its row")
        Click(row.gear)
        local panel = Popup(row.gear)
        assert(panel:IsShown() and panel.anchor == row.gear, name .. " opened no popup")
        assert(panel.current.id == row.focus, name .. " opened on " .. tostring(panel.current.id) .. ", wanted " .. row.focus)
        local pin = PINS[name] or GROUP_PINS[name]
        if pin then
            assert(row.focus == pin, name .. " is pinned to " .. pin .. ", the rule gave " .. row.focus)
            pinned = pinned + 1
        end
        M.CloseOutlineOverview()
        assert(not panel:IsShown())
    end
end
local function CheckScope(ui, scope, group)
    assert(ui:SetScope(scope))
    mw:RunTimers()
    local scoped = {}
    for _, part in ipairs(ui.parts) do
        -- The Basics view paints a part's main rows, All every row.
        for _, mode in ipairs({ "basics", "all" }) do
            assert(ui:SelectPart(part.key, true, nil, mode), "part " .. part.key)
            mw:RunTimers()
            World.OpenSections(ui)
            for _, setting in ipairs(part.settings or {}) do
                local widget = ui.unitEditorWidgets[setting.key]
                -- A home lists a part's rows over several homes: a row outside the open one is revealed where it lives.
                if ui.homes and not (widget and widget:IsVisible()) and ui:Reveal(scope, part.key, setting) then
                    mw:RunTimers()
                    widget = ui.unitEditorWidgets[setting.key]
                end
                -- A color the part's palette sets has no row (EditorRows.InPalette): its gear sits beside the palette's button. A
                -- home's color sits behind the dots of its section (Widgets_ContextColors' rule), its gear beside them.
                local dots = ui.homes and ui.colorDots and ui.colorDots[setting]
                -- The dots carry the gear of a color usable now, else of one that waits (UnitEditorHomes' GearRows).
                local d = dots and dots.dots
                local offered = d and (d.offered and d.offered[1] and d.offered or d.gearRows) or not dots and ui.inPalette
                local access = offered and offered[setting]
                -- One gear serves the palette: it is the gear of the color it opens on.
                if access then
                    -- A painter's declaration names its setting; its row's schema lists the keys that setting writes.
                    local beside, declared = (dots or ui.headerPalette)._msuf2OutlineGear, access.declaration
                    local writes = declared.writes or declared.setting and M.ControlSchema.Writes(declared.setting)
                    local key = writes and writes.keys[1]
                    local own = key and beside and beside:IsShown()
                        and beside._msuf2OutlineFocus() == Focus(group, scope, key:match("([%w_]+)$"), key)
                    widget = writes and { _msuf2OutlineGear = own and beside or nil,
                        _msuf2ControlSchema = { writes = writes, id = declared.id, kind = "color", labelKey = declared.labelKey } }
                end
                local schema = widget and widget._msuf2ControlSchema
                if schema then
                    local command = widget._msuf2CommandAction
                    -- A color shortcut (painter row, a palette's color) is a color schema with no command.
                    local kind = command and command.kind or (schema.kind == "color" and "painter") or nil
                    if kind ~= "slider" and kind ~= "color" and kind ~= "painter" then kind = nil end
                    local key = schema.writes.keys[1]
                    local id, field = key or schema.id, key and key:match("([%w_]+)$")
                    local name = scope .. "|" .. part.key .. "|" .. (setting.savedKey or setting.control or setting.key)
                    local gear = widget._msuf2OutlineGear
                    assert((gear ~= nil) == Wanted(kind, id, field, schema.labelKey or ""),
                        name .. (gear and " carries a gear the 7.0 rule does not give it" or " lacks the gear the 7.0 rule gives it"))
                    if gear and not scoped[name] then
                        count = count + 1
                        scoped[name] = { gear = gear, part = part.key, mode = mode, focus = Focus(group, scope, field, id), ui = ui }
                    end
                end
            end
        end
    end
    ClickRows(scoped)
    for name, row in pairs(scoped) do rows[name] = row end
end

assert(M.Open("home"))
mw:RunTimers()
-- Frame Defaults is behind All frames > Customize every detail (the rail item is gone).
Click(assert(M.navButtons.uf_player))
mw:RunTimers()
Click(assert(M.cache.looks_units.looksUI.customize))
mw:RunTimers()
local dui = assert(M.cache.frame_defaults.editorUI)
Size(dui)
CheckScope(dui, "all frames", false)
Click(assert(M.navButtons.uf_player))
mw:RunTimers()
-- The rail comes back to the All frames tab (its editor was shown last): Player is the next tab.
Click(assert(M.cache.looks_units.looksUI.selector.buttons[2]))
mw:RunTimers()
local ui = assert(M.cache.uf_editor.editorUI)
Size(ui)
for _, tab in ipairs(ui.selector.values) do if not tab.page then CheckScope(ui, tab.value, false) end end
local gui = assert(M.GroupEditor.Open("party"))
mw:RunTimers()
Size(gui)
for _, tab in ipairs(gui.selector.values) do if not tab.page then CheckScope(gui, tab.value, true) end end
assert(count == COUNTS[client], client .. ": " .. count .. " rows carry a gear, " .. COUNTS[client] .. " expected")

local wantedPins = 0
for _, pins in ipairs({ PINS, GROUP_PINS }) do
    for name in pairs(pins) do
        local scope = name:match("^([^|]+)|")
        local known = pins == PINS and scope == "all frames"
        for _, tab in ipairs((pins == PINS and ui or gui).selector.values) do known = known or tab.value == scope end
        if known then wantedPins = wantedPins + 1 end
    end
end
assert(pinned == wantedPins and pinned > 0, "a pinned row carries no gear (" .. pinned .. " of " .. wantedPins .. ")")
assert(not rows[NO_GEAR], NO_GEAR .. " carries a gear")

-- One apply is one undo step, on a provider row and on a row that describes itself.
local function Apply(ui, scope, part, saved)
    assert(M.Open("home") and M.EditorPilot.Open(scope))
    mw:RunTimers()
    ui = assert(M.cache[scope == "all frames" and "frame_defaults" or "uf_editor"].editorUI)
    Size(ui)
    assert(ui:SelectPart(part, true, nil, "all"))
    mw:RunTimers()
    local row
    for _, setting in ipairs(ui.partByKey[part].settings) do
        if setting.savedKey == saved then row = ui.unitEditorWidgets[setting.key] end
    end
    return ui, assert(row, "no row " .. saved), assert(row._msuf2OutlineGear, saved .. " carries no gear")
end
local function ApplyOnce(row, gear, focus)
    local command = row._msuf2CommandAction
    local old = command.get()
    local wanted = old == 2 and 3 or 2
    M.ClearHistory()
    Click(gear)
    local panel = Popup(gear)
    assert(panel.current.id == focus and not panel.apply:IsEnabled(), "nothing changed yet, so Apply stays off")
    panel.slider:SetValue(wanted)
    World.FireScript(panel.slider, "OnValueChanged", wanted)
    assert(panel.apply:IsEnabled(), "a changed thickness did not enable Apply")
    Click(panel.apply)
    mw:RunTimers()
    assert(command.get() == wanted, "Apply did not write the row's value")
    assert(M.GetHistoryState().undoCount == 1, "Apply took " .. M.GetHistoryState().undoCount .. " undo steps")
    assert(M.Undo() and command.get() == old and M.GetHistoryState().undoCount == 0, "one Undo did not restore the row")
    assert(not panel:IsShown(), "after Undo the popup still shows the undone " .. panel.slider:GetValue())
    M.CloseOutlineOverview()
    return panel
end
local thickness, gear
ui, thickness, gear = Apply(ui, "player", "Borders and highlights", "player.barOutlineThickness")
ApplyOnce(thickness, gear, "core.frame.player")
-- Applying an override on Player then switching to All outlines without closing the popup includes the new override.
do
    local playerCmd = thickness._msuf2CommandAction
    local sharedThickness = M.EnsureDB().bars.barOutlineThickness
    M.ClearHistory()
    Click(gear)
    local p = Popup(gear)
    assert(p.current.id == "core.frame.player")
    p.slider:SetValue(5)
    World.FireScript(p.slider, "OnValueChanged", 5)
    Click(p.apply)
    mw:RunTimers()
    assert(playerCmd.get() == 5, "Player outline did not save 5 before batch switch")
    p.select._msuf2OnValueChanged("@all")
    assert(p.current and p.current.targets, "switching to @all did not select the batch row")
    p.slider:SetValue(3)
    World.FireScript(p.slider, "OnValueChanged", 3)
    Click(p.apply)
    mw:RunTimers()
    assert(M.EnsureDB().bars.barOutlineThickness == 3 and playerCmd.get() == 3,
        "All outlines skipped the new Player override: shared=" .. tostring(M.EnsureDB().bars.barOutlineThickness)
        .. " player=" .. tostring(playerCmd.get()))
    assert(M.Undo() and M.Undo())
    mw:RunTimers()
    assert(M.EnsureDB().bars.barOutlineThickness == sharedThickness, "Undo did not restore shared outline thickness")
    M.CloseOutlineOverview()
end
local highlight, highlightGear
ui, highlight, highlightGear = Apply(ui, "all frames", "Outline and borders", "general.highlightBorderThickness")
ApplyOnce(highlight, highlightGear, "outline.general.highlightBorderThickness")
ui, thickness, gear = Apply(ui, "player", "Borders and highlights", "player.barOutlineThickness")

-- Combat refuses the apply and the opening alike.
local command = thickness._msuf2CommandAction
local old = command.get()
local wanted = old == 2 and 3 or 2
M.ClearHistory()
Click(gear)
local panel = Popup(gear)
panel.slider:SetValue(wanted)
World.FireScript(panel.slider, "OnValueChanged", wanted)
env.InCombatLockdown = function() return true end
core.Util.InCombat("PLAYER_REGEN_DISABLED")
Click(panel.apply)
assert(command.get() == old and M.GetHistoryState().undoCount == 0, "Apply wrote in combat")
M.CloseOutlineOverview()
Click(gear)
assert(not panel:IsShown(), "the gear opened the popup in combat")
env.InCombatLockdown = function() return false end
core.Util.InCombat("PLAYER_REGEN_ENABLED")
Click(gear)
assert(panel:IsShown(), "the gear stayed shut after combat")

-- The gear closes with its row: the part and scope switches hide the row; the client then hides the gear (OnHide), which closes
-- the popup. The widget fixture does not cascade the parent's hide, so the test fires it.
local function ClosesWith(switch, what)
    local holder = Holder(thickness)
    M.CloseOutlineOverview()
    Click(gear)
    assert(panel:IsShown() and panel.anchor == gear)
    switch()
    mw:RunTimers()
    assert(not holder:IsShown(), what .. " left the row shown")
    World.FireScript(gear, "OnHide")
    assert(not panel:IsShown(), what .. " left the popup open")
    assert(ui:SetScope("player") and ui:SelectPart("Borders and highlights"))
    mw:RunTimers()
    assert(holder:IsShown())
end
ClosesWith(function() assert(ui:SelectPart("Health")) end, "a part switch")
ClosesWith(function() assert(ui:SetScope("target")) end, "a scope switch")
M.CloseOutlineOverview()
Click(gear)
assert(panel:IsShown())
M.frame:Hide()
assert(not panel:IsShown(), "closing the menu left the popup open")
assert(M.Open("home"))
mw:RunTimers()

-- The reason line ends before the gear, and not before another row's gear.
local Rows = M.UnitEditorRows
local holder = Holder(thickness)
local link = Rows.NeedsLine(holder, nil, "needs a switch", nil, ui, thickness)
local _, relative, _, x = link:GetPoint(1)
assert(relative == gear and x == -6, "the reason line does not end at the gear")
link:Hide()
-- The priority switch now lives in a heading. Use an ordinary row without a gear for the reason line.
local plain = assert(ui.unitEditorWidgets["menu2.opt.bars.global.outline.class.color"])
assert(not plain._msuf2OutlineGear)
link = Rows.NeedsLine(Holder(plain), nil, "needs a switch", nil, ui, plain)
assert(select(2, link:GetPoint(1)) ~= gear, "a row without a gear ends its reason line at another row's gear")
link:Hide()

-- A profile switch under the open popup: a width picked for the profile before, not yet applied, never reaches the next one.
do
    local api, slash = core.PublicGlobals, assert(env.SlashCmdList.MIDNIGHTSUF)
    assert(api.MSUF_CopyProfile(env.MSUF_ActiveProfile, "Second") ~= false, "no second profile")
    local second = env.MSUF_GlobalDB.profiles.Second
    ui, thickness, gear = Apply(ui, "player", "Borders and highlights", "player.barOutlineThickness")
    local saved = second.player.barOutlineThickness
    Click(gear)
    panel = Popup(gear)
    panel.slider:SetValue(7)
    World.FireScript(panel.slider, "OnValueChanged", 7)
    assert(panel:IsShown() and panel.apply:IsEnabled(), "the picked width is not offered")
    slash("load Second")
    mw:RunTimers()
    assert(env.MSUF_ActiveProfile == "Second" and M.frame:IsShown(), "the profile did not switch under the open menu")
    if panel:IsShown() then Click(panel.apply) end
    assert(second.player.barOutlineThickness == saved, "the popup wrote the 7 picked in the first profile into the second")
    assert(not panel:IsShown(), "the popup of the first profile stays open")
end

-- A color shortcut (painter row) has no command: the popup lists it and opens its painter.
local button = M.Theme.Button(env.UIParent, "Border Color", 80, 26)
local opened
button:SetScript("OnClick", function() opened = true end)
button._msuf2ControlSchema = { id = "menu2.test.border", labelKey = "Border Color", writes = { keys = { "test.borderColor" } } }
local painter = assert(M.AttachEditorOutlineGear(button, "painter"), "a painter button carries no gear")
assert(painter == button._msuf2OutlineGear)
local described = painter._msuf2OutlineDescribe("outline.test.borderColor")
assert(described.id == "outline.test.borderColor" and described.open, "the painter row is not described")
described.open()
assert(opened, "the painter row does not open its painter")

print(string.format("PASS outline gear on %d editor rows by the 7.0 rule (%d pinned), one-undo apply, combat, close: %s", count, pinned, client))
