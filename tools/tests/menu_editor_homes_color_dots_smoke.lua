-- menu_editor_homes_color_dots_smoke.lua <root> <client>
--
-- Check the color rule in the unit and group editors, Swing Timers, All frames and Icon Skins. Open each home with every tab and section.
-- No home shows a color as a row, a tile or a text button. No visible strip
-- button is a color action or names a color, no visible row or tile is a color value (a frame's own color keeps only its All frames
-- row, swatch hidden), greyed dots say why. Then every color every part offers is still reached: a reveal ends on its dots.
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
local W, Homes = M.Widgets, M.UnitEditorHomes
assert(W.IsDetailColor and W.IsColorAction, "the color rule is not in Widgets_ContextColors")
local flashed, picked
M.Theme.PlayNeonFlash = function(widget) flashed = widget end
M.Widgets.OpenColorContextPicker = function(_, owners) picked = owners end

local function Shown(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end
local function ColorWords(text)
    return type(text) == "string" and text:lower():gsub("›%s*$", ""):find("colou?rs?%s*$") ~= nil
end
local totals = { homes = 0, dots = 0, greyed = 0, reached = 0, own = 0 }
-- Everything the open view shows: strip buttons, rows, tile entries, the dots on headings.
local function CheckView(ui, where)
    for _, button in ipairs(ui.homeActionButtons or ui.actionButtons or {}) do
        if Shown(button) and (ui.homes or button ~= ui.headerPalette) then
            local label = button._msuf2Label and button._msuf2Label:GetText()
            assert(not W.IsColorAction(button.action), where .. ": the strip shows the color action " .. tostring(label))
            assert(not ColorWords(label), where .. ": the strip shows a color button " .. tostring(label))
        end
    end
    for _, entry in ipairs(ui.entries or {}) do
        if entry.setting then
            assert(not W.IsDetailColor(entry.setting), where .. ": " .. tostring(entry.setting.label) .. " is a row of its own")
        end
        local own = entry.custom and entry.custom.ownColor
        if own then
            local frame = ui.currentRows.widgets[entry.custom.key]
            assert(frame and not frame.ownWidget:IsShown(), where .. ": the All frames row of " .. tostring(own.label) .. " shows a swatch")
            totals.own = totals.own + 1
        end
    end
    for frame in pairs(ui.currentRows.visible or {}) do
        for _, tile in ipairs(frame.entries or {}) do
            if tile.setting and W.IsDetailColor(tile.setting) and tile.frame and Shown(tile.frame) then
                error(where .. ": the tile group shows the color " .. tostring(tile.setting.label))
            end
        end
    end
    local all = {}
    for _, button in ipairs(ui.homeDotButtons or {}) do all[#all + 1] = button end
    if ui.headerPalette then
        assert(Shown(ui.headerPalette) and not ui.headerPalette._msuf2Label:IsShown(), where .. ": hidden dots or visible text")
        all[#all + 1] = ui.headerPalette
    end
    if ui.homeStatusDots then all[#all + 1] = ui.homeStatusDots end
    for _, button in ipairs(all) do
        assert(button._msuf2ThreeDotTextures and button._msuf2ThreeDotTextures[3]:IsShown(), where .. ": dots without the three dots")
        if not button:IsEnabled() then
            assert(button.reason and button.reason ~= "", where .. ": greyed dots without a reason")
            totals.greyed = totals.greyed + 1
        end
        totals.dots = totals.dots + 1
    end
end
local function OpenAll(ui, home)
    local open = Homes.OpenState(ui, home)
    for _, entry in ipairs(ui.entries or {}) do
        if entry.disclosure then open[entry.heading] = true end
    end
    ui.refreshEditorControls = true
    ui:Paint()
    mw:RunTimers()
end
local function CheckEditor(ui, scopes)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 60000)
    ui:Layout()
    for _, scope in ipairs(scopes) do
        assert(ui:SetScope(scope) or ui.scope == scope, "no scope " .. scope)
        mw:RunTimers()
        assert(ui.homes, scope .. " has no homes")
        for _, home in ipairs(ui.homes) do
            for _, tab in ipairs(home.tabs or { false }) do
                local part = tab and tab.parts and tab.parts[1]
                if part then assert(ui:SelectPart(part.key, true)) else assert(Homes.Open(ui, home.key)) end
                mw:RunTimers()
                OpenAll(ui, home)
                CheckView(ui, client .. " " .. scope .. " > " .. home.key .. (tab and (" / " .. tostring(tab.label)) or ""))
            end
            totals.homes = totals.homes + 1
        end
        -- Every color a part offers is reached: the reveal ends on the dots that set it.
        for _, part in ipairs(ui.parts) do
            for _, s in ipairs(part.settings or {}) do
                if W.IsDetailColor(s) and not s.editorTwin and ui.mod.adapter.IsAvailable(s, ui.scope) and ui.homes.primary[part] then
                    flashed, picked = nil, nil
                    local where = client .. " " .. scope .. " > " .. part.key .. " > " .. tostring(s.label)
                    assert(ui:Reveal(ui.scope, part.key, s), where .. ": no reveal")
                    local dots = ui.colorDots and ui.colorDots[s]
                    assert(dots and flashed == dots and dots:IsVisible() and not picked, where .. ": the reveal did not end on its dots")
                    totals.reached = totals.reached + 1
                end
            end
        end
    end
end

-- All frames is ten steps (homes, AF-B1): checked as a frame's homes are, and a color's search result ends on the same dots.
local function CheckDefaults()
    local ui = assert(M.EditorPilot.Open("all frames"))
    local start = totals.reached
    CheckEditor(ui, { "all frames" })
    local searched = 0
    for _, part in ipairs(ui.parts) do
        for _, s in ipairs(part.settings or {}) do
            if s.page == "opt_colors" and W.IsDetailColor(s) and not s.editorTwin and ui.mod.adapter.IsAvailable(s, ui.scope) then
                local name = client .. " All frames > " .. part.key .. " > " .. s.label
                flashed, picked = nil, nil
                local exact = { controlId = s.control, editorScope = ui.scope, settingKey = s.savedKey }
                assert(M.EditorPilot.RevealResult(s.page, exact), name .. ": no search result")
                local dots = ui.colorDots and ui.colorDots[s]
                assert(dots and dots:IsVisible() and flashed == dots and not picked, name .. ": search missed dots")
                searched = searched + 1
            end
        end
    end
    assert(totals.reached > start and searched > 0, "no All frames colors checked")
end

local function CheckSkins()
    assert(M.SelectPage("icon_skins"))
    mw:RunTimers()
    local page = assert(M.cache.icon_skins.skinsUI)
    M.IconSkinsPage.SelectDefault("CUSTOM")
    page.Show("look")
    for _, entry in ipairs(page.look.builder.collapsibles) do
        entry.SetOpenImmediate(true)
        local where = client .. " Icon Skins > " .. entry.sectionId
        for _, field in ipairs(entry.body.fields) do
            local widget = field.widget
            assert(widget._msuf2ControlKind ~= "color" and not W.IsDetailColor(widget._msuf2CommandAction), where .. ": loose color")
            assert(widget._msuf2ControlKind ~= "button" or not ColorWords(widget:GetText()), where .. ": color button")
        end
        local dots = assert(entry.body._msuf2ContextColorShortcut, where)
        assert(dots:GetParent() == entry.header and dots:IsVisible() and dots._msuf2ThreeDotTextures[3]:IsShown(), where .. ": no header dots")
        local record = assert(M.RuntimeControlCatalog.GetForWidget(dots), where .. ": no search target")
        page.Show("skins")
        flashed, picked = nil, nil
        local ok, found, exact = M.Search.OpenTarget("icon_skins", "", "", nil, nil, { controlId = record.controlId, sectionId = entry.sectionId })
        mw:RunTimers()
        local highlight = M.cache.icon_skins.wrapper._msuf2SearchHighlight
        assert(ok and found and exact and dots:IsVisible() and not picked, where .. ": wrong jump")
        assert(highlight and highlight:GetParent() == entry.header, where .. ": missed the header dots")
        assert(dots:IsEnabled(), where .. ": unexpectedly disabled")
        World.FireScript(dots, "OnClick", "LeftButton")
        assert(picked and #picked == 2, where .. ": colors did not share one picker")
        entry.SetOpenImmediate(false)
        assert(dots:IsVisible(), where .. ": folded section hid the dots")
        totals.dots = totals.dots + 1
    end
    local dots = page.custom._msuf2ContextColorShortcut
    M.IconSkinsPage.SelectDefault(page.tiles[1].skinId)
    mw:RunTimers()
    assert(dots:IsVisible() and not dots:IsEnabled() and dots.reason and dots.reason ~= "", "skin gate hid or failed to explain the dots")
    local tooltip, said = mw.env.GameTooltip
    local add, setOwner = tooltip.AddLine, tooltip.SetOwner
    tooltip.SetOwner = function() end
    tooltip.AddLine = function(_, line) said = said or line == dots.reason end
    World.FireScript(dots, "OnEnter")
    tooltip.AddLine, tooltip.SetOwner = add, setOwner
    World.FireScript(dots, "OnLeave")
    assert(said, "the skin gate did not reach the tooltip")
    M.IconSkinsPage.SelectDefault("CUSTOM")
    mw:RunTimers()
    assert(dots:IsEnabled() and not dots.reason, "the skin gate did not clear")
end

-- Exercise the picker setters against the saved data, including shared colors offered inside a frame.
local function Text(value, out)
    if type(value) ~= "table" then out[#out + 1] = tostring(value) return end
    local keys = {}
    for key in pairs(value) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    for _, key in ipairs(keys) do
        out[#out + 1] = tostring(key) .. "="
        Text(value[key], out)
    end
end
local function General()
    local out = {}
    Text(M.EnsureDB().general, out)
    return table.concat(out, ";")
end
local function CheckOwnWrites(ui, scopes)
    local writes, shared, failures, gradients, portraits = 0, 0, {}, {}, 0
    local function CheckButton(home, button)
        picked = nil
        if button:IsVisible() and button:IsEnabled() then World.FireScript(button, "OnClick", "LeftButton") end
        for _, target in ipairs(picked or {}) do
            if target._msuf2OnColorChanged and (not target.IsEnabled or target:IsEnabled()) then
                local r, g, b = target:GetRGB()
                local state = target._msuf2CaptureColorState and target:_msuf2CaptureColorState()
                local before = General()
                target._msuf2OnColorChanged(r == .123 and .321 or .123, .456, .789)
                local changed = General() ~= before
                local label = target._msuf2ColorLabel
                if home.key == "Portrait" and changed then portraits = portraits + 1 end
                if home.key == "Health bar" and label:lower():find("gradient") then
                    local own = M.EnsureDB()[ui.scope].hlOverride == true
                    assert(own ~= changed, ui.scope .. ": health gradient ignored Saved bar style")
                    gradients[own] = true
                end
                if changed then shared = shared + 1 end
                if changed ~= (label:sub(-13) == " (all frames)") then
                    failures[ui.scope .. '/' .. home.key .. "/" .. label .. " general=" .. tostring(changed)] = true
                end
                if state and target._msuf2RestoreColorState then target:_msuf2RestoreColorState(state)
                else target._msuf2OnColorChanged(r, g, b) end
                writes = writes + 1
            end
        end
    end
    local function CheckHome(home)
        local all = {}
        for _, button in ipairs(ui.homeDotButtons or {}) do all[#all + 1] = button end
        if ui.homeStatusDots then all[#all + 1] = ui.homeStatusDots end
        for _, button in ipairs(all) do CheckButton(home, button) end
    end
    for _, scope in ipairs(scopes) do
        assert(ui:SetScope(scope) or ui.scope == scope, "no scope " .. scope)
        mw:RunTimers()
        local conf = M.EnsureDB()[scope]
        local mode, style = conf.healthColorMode, conf.hlOverride
        conf.healthColorMode, conf.hlOverride = "unified", false
        ui.refreshEditorControls = true
        for _, home in ipairs(ui.homes) do
            local portrait = home.key == "Portrait" and home.switchPart
            local was = portrait and ui.mod.adapter.Presence(portrait, scope)
            if portrait and not was then ui.mod.adapter.SetPresence(portrait, scope, true) end
            for _, tab in ipairs(home.tabs or { false }) do
                local part = tab and tab.parts and tab.parts[1]
                if part then assert(ui:SelectPart(part.key, true)) else assert(Homes.Open(ui, home.key)) end
                mw:RunTimers()
                World.OpenSections(ui)
                CheckHome(home)
                if home.key == "Health bar" then
                    conf.hlOverride = true
                    CheckHome(home)
                    conf.hlOverride = false
                end
            end
            if portrait and not was then ui.mod.adapter.SetPresence(portrait, scope, false) end
            for _, status in ipairs(home.statusParts) do
                assert(ui:SelectPart(status.key, true))
                mw:RunTimers()
                if ui.homeStatusDots then CheckButton(home, ui.homeStatusDots) end
            end
        end
        conf.healthColorMode, conf.hlOverride = mode, style
    end
    assert(gradients[false] and gradients[true], client .. ": the health gradient needs both saved style states")
    assert(portraits > 0, client .. ": no shared portrait color was reached")
    local errors = {}
    for failure in pairs(failures) do errors[#errors + 1] = failure end
    table.sort(errors)
    assert(#errors == 0, client .. ": wrong color scope\n" .. table.concat(errors, "\n"))
    assert(shared > 0, client .. ": no shared color was written")
    assert(writes > shared, client .. ": no frame color was written")
end
local unit = assert(M.EditorPilot.Open("player"))
local scopes = {}
for _, tab in ipairs(unit.selector.values) do if not tab.page and tab.value ~= "all frames" then scopes[#scopes + 1] = tab.value end end
CheckEditor(unit, scopes)
local groups = assert(M.GroupEditor.Open("party"))
local groupScopes = {}
for _, item in ipairs(M.GroupSpecs.SCOPE_VALUES) do
    groupScopes[#groupScopes + 1] = item.value
    M.EnsureDB()["gf_" .. item.value].enabled = true
end
groupScopes[#groupScopes + 1] = "priority"
M.EnsureDB().gf_priority.enabled = true
mw.core.GF.InvalidateConfCache()
CheckEditor(groups, groupScopes)

-- The selected text owns the caption dots. Switching back to an icon retires them without changing the count.
local function CheckStatus(scope)
    local conf = M.EnsureDB()["gf_" .. scope]
    conf.levelTextDifficultyColor = true
    local level = groups.mod.adapter.Homes(scope).partByKey["Level Text"]
    assert(groups:SetScope(scope) and groups:SelectPart(level.key))
    if not groups.mod.adapter.Presence(level, scope) then assert(groups.mod.adapter.SetPresence(level, scope, true)) end
    mw.core.GF.InvalidateConfCache()
    groups.listScroll:SetSize(240, 2400)
    groups:Layout()
    groups:RefreshSelection()
    mw:RunTimers()
    local row = assert(groups.visibleByKey["Status icons"])
    local seen, count = {}, 0
    for _, part in ipairs(groups.homes.byKey["Status icons"].statusParts) do
        local key = part.presence and part.presence.savedKey or part
        if not seen[key] and groups.mod.adapter.Presence(part, scope) then count = count + 1 end
        seen[key] = true
    end
    assert(count > 0 and row.countText:IsShown() and row.countText:GetText() == count .. " on", scope .. ": wrong status count")
    local dots = assert(groups.homeStatusDots, scope .. ": no selected text dots")
    assert(dots:IsVisible() and dots:IsEnabled() and dots.dots.part == level and #groups.homeDotButtons == 0)
    local holder, reset = dots:GetParent()
    for _, entry in ipairs(holder.entries) do
        if entry.status == holder.selected and (entry.setting.control or ""):match("%.selected%.reset$") and Shown(entry.widget) then
            reset = entry.widget
        end
    end
    assert(reset, scope .. ": no selected Reset")
    local function Left(frame)
        if frame == holder then return 0 end
        local point, parent, relative, x = frame:GetPoint(1)
        assert(frame:GetNumPoints() == 1 and (point:find("LEFT") or point:find("RIGHT")))
        return Left(parent) + (relative:find("RIGHT") and parent:GetWidth() or 0) + x - (point:find("RIGHT") and frame:GetWidth() or 0)
    end
    assert(Left(reset) + reset:GetWidth() <= Left(dots), scope .. ": status colors overlap Reset")
    assert(Left(dots) + dots:GetWidth() <= holder:GetWidth(), scope .. ": status colors outside the tile group")
    picked = nil
    World.FireScript(dots, "OnClick", "LeftButton")
    assert(picked and #picked == 5, scope .. ": missing level colors")
    for _, owner in ipairs(picked) do assert(owner._msuf2ColorLabel:match(" %(all frames%)$"), owner._msuf2ColorLabel) end
    assert(groups:SelectPart("Role Icon"))
    mw:RunTimers()
    assert(not dots:IsShown() and not groups.homeStatusDots and row.countText:GetText() == count .. " on")
end
for _, item in ipairs(M.GroupSpecs.SCOPE_VALUES) do CheckStatus(item.value) end
if M.PageDescriptor("swingtimers") then
    assert(M.SelectPage("swingtimers"))
    mw:RunTimers()
    local swing = assert(M.cache.swingtimers.editorUI)
    local hands = {}
    for _, tab in ipairs(swing.mod.adapter.ScopeTabs()) do hands[#hands + 1] = tab.value end
    CheckEditor(swing, hands)
end
CheckDefaults()
CheckSkins()
CheckOwnWrites(assert(M.EditorPilot.Open("player")), scopes)
do
    local db, UF = M.EnsureDB(), mw.core.UF
    local function Compiled(scope, lane)
        return UF.CompileBarMaterials({}, db[scope], db.general, lane).barGradient
    end
    local function Pick(scope, lane) return M.EditorRows.FrameGradient(scope, lane) end
    local player = db.player
    local key = "healthBarGradientColorR"
    db.general[key], player.hlOverride = .24, true
    Pick("player", "health").setRGB(.81, .63, .52)
    player.hlOverride = false
    local owned = Pick("player", "health")
    assert(owned.getRGB() == .81 and not owned.sharedColor, "saved style off hid the owned gradient")
    owned.setRGB(.44, .54, .64)
    assert(Compiled("player", "health").r == .44 and db.general[key] == .24, "the owned color leaked to other frames")

    local green = "healthBarGradientColorG"
    player.hlOverride, player.barStyle[green], db.general[green] = true, false, .17
    local mixed = Pick("player", "health")
    local state = mixed.captureState()
    mixed.setRGB(.71, .72, .73)
    local result = Compiled("player", "health")
    assert(mixed.sharedColor and result.r == .71 and result.g == .72 and result.b == .73, "mixed channel ownership")
    assert(db.general[key] == .24 and db.general[green] == .72 and player[green] == .54, "explicit shared channel was claimed")
    mixed.restoreState(state)
    assert(Compiled("player", "health").g == .17 and player.barStyle[green] == false, "mixed Cancel changed ownership")

    local apply, last = M.AdvancedColorsParts.CurrentApplyService()
    local request = apply.RequestBarGradients
    apply.RequestBarGradients = function(reason, scope)
        last = scope
        return request(reason, scope)
    end
    db.general.hpPowerTextSelectedKey, player.barStyle[green] = "target", true
    local cancel = Pick("player", "health")
    state = cancel.captureState()
    cancel.setRGB(.31, .32, .33)
    mw:RunTimers()
    assert(last == "player" and Compiled("player", "health").r == .31, "drag applied outside Player")
    last = nil
    cancel.restoreState(state)
    mw:RunTimers()
    assert(last == "player" and Compiled("player", "health").r == .44, "Cancel did not repaint Player")
    apply.RequestBarGradients = request

    if M.SupportsFrameScope("arena") then
        local arena = assert(M.EditorPilot.Open("arena"))
        db.arena.enabled, db.arena.hlOverride = true, true
        db.general.hpPowerTextSelectedKey, db.general.powerBarGradientColorR = "shared", .35
        Pick("arena", "health").setRGB(.81, .56, .41)
        Pick("arena", "power").setRGB(.82, .57, .42)
        db.arena.hlOverride = false
        mw:RunTimers()
        arena.body:SetSize(1250, 540)
        arena.inspectorPanel:SetSize(380, 6000)
        arena:Layout()
        local function Reset()
            local part = assert(arena.partByKey.Health)
            for _, row in ipairs(part.settings) do
                if row.control:find("%.bar%.gradient%.reset$") then
                    assert(arena:Reveal("arena", part.key, row))
                    local button = assert(arena.unitEditorWidgets[row.key])
                    assert(button:IsVisible() and button:IsEnabled(), "Arena gradient reset is unavailable")
                    World.FireScript(button, "OnClick", "LeftButton")
                    mw:RunTimers()
                    return
                end
            end
            error("missing Arena gradient reset")
        end
        Reset()
        assert(Compiled("arena", "health").r == 0 and Compiled("arena", "power").r == 0, "Arena reset missed a lane")
        assert(db.general[key] == .24 and db.general.powerBarGradientColorR == .35, "Arena reset overwrote shared colors")
        db.arena.barStyle.powerBarGradientColorR = false
        Pick("arena", "health").setRGB(.75, .76, .77)
        db.general.hpPowerTextSelectedKey = "target"
        Reset()
        assert(Compiled("arena", "health").r == 0 and Compiled("arena", "power").r == 0, "reset ignored the separate owners")
        assert(db.general[key] == .24 and db.general.powerBarGradientColorR == 0, "reset crossed lanes")
        -- The default: an Arena frame without any color of its own shows, picks and resets the shared colors.
        db.arena.barStyle, db.arena.hlOverride = nil, nil
        Pick("arena", "health").setRGB(.61, .62, .63)
        Pick("arena", "power").setRGB(.64, .65, .66)
        mw:RunTimers()
        assert(db.general[key] == .61 and Compiled("arena", "health").r == .61, "a following Arena did not pick the shared color")
        Reset()
        assert(db.general[key] == 0 and db.general.powerBarGradientColorR == 0, "a following Arena kept the picked shared colors")

        -- The Arena castbar's text colors belong to Arena, whichever castbar the Colors page has selected.
        local Specs, castRows = M.EditorSpecs, {}
        for _, row in ipairs(assert(arena.partByKey.Castbar).settings) do
            local name = row.control:match("%.castbar%.text%.color%.(.+)$")
            if name then
                castRows[name] = Specs.Resolve(assert(Specs.Row(row, "arena")),
                    { unit = Specs.UnitOf(row, "arena"), scope = "arena", setting = row, ctx = {}, ui = arena })
            end
        end
        for name, suffix in pairs({ ["spell.name"] = "SpellName", time = "Time", ["target.name"] = "TargetName" }) do
            local decl = assert(castRows[name], "missing Arena castbar color " .. name)
            local own, player = "arenaCast" .. suffix .. "ColorR", "castbarPlayer" .. suffix .. "ColorR"
            assert(not decl.enabled or Specs.Run(decl, decl.enabled), "Arena's " .. name .. " color is greyed out")
            local captured = Specs.CaptureColor(decl)
            Specs.RunWrite(decl, decl.spec({}).set, .71, .72, .73)
            assert(db.general[own] == .71 and db.general[player] == nil, "Arena's " .. name .. " color was saved for another castbar")
            assert(Specs.Run(decl, decl.spec({}).get) == .71, "Arena's " .. name .. " swatch shows another castbar")
            Specs.RestoreColor(decl, captured)
            assert(db.general[own] == nil, "Cancel kept Arena's " .. name .. " color")
            Specs.RunWrite(decl, decl.spec({}).set, .71, .72, .73)
        end
        db.general.castbarPlayerSpellNameColorR, db.general.castbarPlayerSpellNameColorG, db.general.castbarPlayerSpellNameColorB = .1, .2, .3
        Specs.RunWrite(castRows.reset, castRows.reset.action)
        assert(db.general.arenaCastSpellNameColorR == nil and db.general.arenaCastTimeColorR == nil
            and db.general.arenaCastTargetNameColorR == nil, "Follow shared color kept Arena's own castbar text colors")
        assert(db.general.castbarPlayerSpellNameColorR == .1, "Arena's Follow shared color cleared the Player castbar's color")
    end
end
assert(totals.dots > 0 and totals.reached > 0, client .. ": the walk met no color dots")
print(("OK homes color dots %s: %d homes, %d dots (%d greyed with a reason), %d colors reached, %d All frames rows"):format(client,
    totals.homes, totals.dots, totals.greyed, totals.reached, totals.own))
