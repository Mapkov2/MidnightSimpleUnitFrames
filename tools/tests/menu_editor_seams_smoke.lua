local root, client, phase = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.IsControlKeyDown = function() return false end
        world.env.IsShiftKeyDown = function() return false end
        world.env.GetCurrentKeyBoardFocus = function() return nil end
        world.env.GetCursorPosition = function() return 360, 240 end
        local meta = getmetatable(world.env)
        local index = meta.__index
        local units = { player=true, target=true, focus=true, pet=true, targettarget=true,
            focustarget=true, pettarget=true, boss=true, arena=true }
        meta.__index = function(t, key)
            local unit = key:match("^MSUF_(.+)$")
            if unit and units[(unit:gsub("%d+$", ""))] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, core, env = mw.M, mw.core, mw.env
assert(loadfile(root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_EditorRegistryData.lua"))("Options", core)
local Registry, Editor = assert(M.EditorRegistry), assert(M.EditorPreview)
local Routes = M.EditorPreviewRoutes
local Preview = core.UFPreview

local function CheckRegistry()
    local destinations, keys = {}, 0
    assert(Registry["Unit frames"].scopes[1] == "all frames")
    for editor, entry in pairs(Registry) do
        for index, tab in ipairs(entry.scopes) do
            local part, basics
            for _, row in ipairs(entry.rows[tab]()) do
                if type(row[2]) == "string" then
                    part, basics = row[1], 0
                    assert(row[4] == 2 ^ (index - 1))
                else
                    for i = 2, #row do
                        local setting = row[i]
                        assert(not destinations[setting[1]], setting[1])
                        assert(setting[2] == 2 ^ (index - 1) and setting[3] == row[1])
                        assert(not setting.geometry or setting.previewOnly)
                        assert(setting.noControl or setting.control ~= "" and #setting.legacy > 0, setting[1])
                        if setting.basics then
                            basics = basics + 1
                            assert(basics <= 8 and not (setting.geometry or setting.noControl))
                        end
                        destinations[setting[1]] = { editor, tab, part, setting }
                        keys = keys + 1
                    end
                end
            end
        end
    end
    assert(keys == 12377, keys)
    for _, scope in ipairs({ "party", "raid", "mythicraid" }) do
        local size = destinations["gf_" .. scope .. ".targetIndicatorSize"]
        local layer = destinations["gf_" .. scope .. ".targetIndicatorLayer"]
        assert(size[2] == scope and size[3] == "Highlights" and not size[4].geometry)
        assert(layer[2] == scope and layer[3] == "Highlights" and layer[4].geometry == "layer")
    end
    local aliases = table.concat(destinations["target.showName"][4].legacy, " ")
    assert(aliases:find("uf_target:text", 1, true), aliases)
    for _, key in ipairs({ "boss.barTexture", "arena.barTexture" }) do
        local dest = assert(destinations[key])
        assert(dest[2] == "all frames" and dest[3] == "Health")
        assert(dest[4].noControl and dest[4].companionOf == "general.barTexture")
    end
    for kind, byTab in pairs(Routes) do
        local scopes = Registry[kind == "unit" and "Unit frames" or "Party/Raid"].rows
        for tab, routes in pairs(byTab) do
            local parts, seen = {}, {}
            for _, row in ipairs(scopes[tab]()) do
                if type(row[2]) == "string" then parts[row[1]] = true end
            end
            for _, route in ipairs(routes) do
                assert(parts[route[3]], tab .. ":" .. route[3])
                local id = route[1] .. ":" .. route[2]
                assert(not seen[id], id)
                seen[id] = true
            end
        end
    end
end

local function CheckPilotCatalog()
    local catalog = assert(M.EditorCatalog)
    assert(table.concat(catalog.Scopes("Unit frames"), ",") == "all frames,player,target,focus,pet,targettarget,focustarget,pettarget,boss,arena")
    assert(#catalog.Scope("Unit frames", "target", "Unknown") == 0)
    for _, scope in ipairs({"party", "raid", "mythicraid"}) do
        local nativeBlacklist
        for _, part in ipairs(catalog.Scope("Party/Raid", scope)) do
            for _, group in ipairs(part.groups) do
                for _, row in ipairs(group.rows) do
                    local owner = row.control:match("%.group%-workspace%.scope%.(%a+)%.")
                    assert(not owner or owner == scope, "foreign native list action: " .. scope .. "/" .. row.control)
                    assert(row.section ~= "party_targets" or scope == "party")
                    if owner == scope and row.control:match("%.lane%.buff%.blacklist%.add$") then nativeBlacklist = true end
                end
            end
        end
        if scope ~= "mythicraid" or client == "Mainline" then assert(nativeBlacklist, "lost native blacklist action for " .. scope) end
    end
    local foundName, sharedAnimations = false, 0
    for _, tab in ipairs(catalog.Scopes("Unit frames")) do
        local nativeViews, directions, priority, resets = {}, 0, 0, 0
        for _, part in ipairs(catalog.Scope("Unit frames", tab, client)) do
            local basics = 0
            for _, group in ipairs(part.groups) do
                for _, row in ipairs(group.rows) do
                    local view = row.control .. "|" .. (row.prepareKind or "") .. "|" .. (row.prepareValue or "")
                    assert(not nativeViews[view] and row.key ~= "" and row.label ~= "", view)
                    nativeViews[view] = true
                    if row.basics then basics = basics + 1 end
                    if row.control == "menu2.uf_target.unit.text.name.show" then
                        assert(tab == "target" and row.key == "target.showName" and row.kind == "toggle")
                        assert(row.prepareKind == "menuTab" and row.prepareValue == "name")
                        foundName = true
                    elseif row.key == "auras3.shared.animateNewIcons" then
                        assert(tab == "all frames" and not row.page:match("^uf_") and #row.aliases > 0)
                        sharedAnimations = sharedAnimations + 1
                    elseif row.control:match("%.global%.gradient%.[^.]+%.direction%.") then
                        assert(row.key:match(tab == "all frames" and "^general%." or "^" .. tab .. "%."))
                        assert(row.ownerFlag == (tab ~= "all frames" and tab .. ".hlOverride" or nil))
                        directions = directions + 1
                    elseif row.control:match("%.highlight%.priority%.order%.order$") then
                        assert(row.key == (tab == "all frames" and "general" or tab) .. ".hlPrioOrder")
                        priority = priority + 1
                    elseif row.control:match("%.scope%.overrides%.reset$") then
                        assert(tab == "all frames" and row.label:find("Reset all", 1, true))
                        resets = resets + 1
                    end
                end
            end
            assert(basics <= 8)
        end
        if tab == "all frames" or M.SupportsFrameScope(tab) then
            assert(directions == 8 and priority == 1 and resets == (tab == "all frames" and 2 or 0), tab)
        end
    end
    assert(foundName and sharedAnimations == ((client == "Mainline" or client == "Forever") and 1 or 0), client)
end

local function SelectPage(key)
    assert(mw:Select(key), key)
    mw:RunTimers()
end

local function UnitRoundtrip(unit, tab)
    SelectPage("uf_" .. unit)
    local box = assert(Preview.active)
    assert(box.key == unit, ("expected %s, got %s"):format(unit, tostring(box.key)))
    M.ControlSchema.SetUnit("layout", unit, "showName", true, "EDITOR_SEAMS", "toggle")
    mw:RunTimers()
    local originalPage = M.activeKey
    local name = box.handleName
    local routed, calls, routedHandle, routedSource
    Editor.Attach(box, tab, function(scope, part, handle, source)
        assert(scope == tab and handle._preview == box)
        routed, routedHandle, routedSource = part, handle, source
        calls = (calls or 0) + 1
    end)
    local actualTab, part = Editor.PartForHandle(name)
    assert(actualTab == tab and part == "Name and texts")
    local opened = core.UFPreviewViewHandles.OpenPreviewHandleSettings(name, "gear")
    assert(opened and routed == part and calls == 1 and M.activeKey == originalPage and routedSource == "gear")
    assert(Editor.SelectPart(tab, part) == name and box._selectedHandle == name)
    assert(calls == 1)
    assert(Editor.SelectPart(tab == "pet" and "target" or "pet", part) == nil)
    assert(Editor.SelectPart(tab, "missing part") == nil)
    assert(Preview.OpenUnavailableLayerSettings(box, "portrait") and routed == "Portrait" and calls == 2)
    assert(routedSource == "disabled-layer")
    if unit == "target" and tab == "target" then
        World.FireScript(box, "OnKeyDown", "TAB")
        assert(calls == 3 and routedHandle == box._selectedHandle and routedSource == "keyboard",
            "Tab selection did not notify the editor")
        World.FireScript(box._msuf2ElementPicker, "OnClick", "LeftButton")
        local popup = assert(box._msuf2ElementPickerPopup)
        World.FireScript(assert(popup._rows[1]), "OnClick", "LeftButton")
        assert(calls == 4 and routedHandle == box._selectedHandle and routedSource == "picker",
            "element-picker selection did not notify the editor")
    end
    assert(Preview.OpenUnavailableLayerSettings(box, "missing-layer") == false)
    assert(M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED"))
    assert(Editor.SelectPart(tab, part) == nil)
    assert(not M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED"))
    local lastCallCount = calls
    Editor.Attach(nil)
    assert(core.UFPreviewViewHandles.OpenPreviewHandleSettings(name, "gear") and calls == lastCallCount)
    return 1
end

local function GroupRoundtrip(tab)
    SelectPage("gf_layout")
    M.SetMenuStateValue("gfScope", tab)
    if M.GroupPreviewModel.CurrentScope() ~= tab then return 0 end
    core.GF.EnsureDB()
    local box = M.GroupPreview.CreateNative(env.UIParent, { width = 760, key = "gf_layout" })
    box:Show()
    box._stage:SetSize(600, 220)
    box:Refresh("SETTINGS")
    mw:RunTimers()
    local name = assert(box._handles.nameText)
    local routed
    Editor.Attach(box, tab, function(scope, part, handle, source)
        assert(scope == tab and handle == name and source == "group-preview")
        routed = part
    end)
    local scope, part = Editor.PartForHandle(name)
    assert(scope == tab and part == "Name")
    assert(M.GroupPreviewSelection.GroupSelection.OpenSettings(box, name) and routed == part)
    assert(M.PreviewSelectionBar.HasQuickControls(box, name) == (tab ~= "party"))
    routed = nil
    World.FireScript(name, "OnMouseDown", "LeftButton")
    World.FireScript(name, "OnMouseUp", "LeftButton")
    assert(routed == part, "group handle click with quick controls did not route")
    assert(Editor.SelectPart(tab, part) == name and box._selectedHandle == name)
    local auraText
    for _, chip in ipairs(box._layerButtons) do
        if chip.key == "auraText" then auraText = chip break end
    end
    assert(auraText and box._layerAvailable)
    box._layerAvailable.auraText = false
    Editor.Attach(box, tab, function(scope, selected, handle, source)
        assert(scope == tab and handle == auraText and source == "group-preview")
        routed = selected
    end)
    routed, M.gfPreviewFocus = nil, nil
    World.FireScript(auraText, "OnClick", "LeftButton")
    assert(routed == "Auras" and M.activeKey == "gf_editor" and M.gfPreviewFocus == nil,
        "disabled group layer switched to its legacy page while the editor was attached")
    Editor.Attach(nil)
    World.FireScript(auraText, "OnClick", "LeftButton")
    assert(M.gfPreviewFocus == "textcolor" and M.activeKey == "gf_editor",
        "disabled group layer lost its legacy route")
    M.gfPreviewFocus = nil
    local gear = assert(name._msuf2SettingsGear, "group handle has no gear")
    World.FireScript(gear, "OnClick", "LeftButton")
    assert(M.gfPreviewFocus == name._sectionKey, "legacy group gear did not open settings")
    box:Hide()
    return 1
end

local function CompositeFactory()
    local outer = env.CreateFrame("Frame", nil, env.UIParent)
    local context = { key = "uf_target", refreshers = {} }
    local function Build(ctx, parent)
        local spec = { id = "menu2.p1a.fixture.name", kind = "toggle", scope = "uf_target", applyDomain = "layout",
            setting = "target.showName", labelKey = "Name", unit = "target", reason = "EDITOR_SEAMS",
            defaultSource = function() return false end }
        return M.ControlSchema.Render(ctx, parent, spec)
    end
    local row = M.EditorRows.BuildRow(outer, { context = context, build = Build })
    assert(row:GetParent():GetParent() == outer and M.ControlSchema.MatchesWrite(row._msuf2ControlSchema, "target.showName"))
    assert(not M.RuntimeControlCatalog.Get("menu2.p1a.fixture.name"))
end

local function CheckRowsKeepGateAndScope()
    local outer = env.CreateFrame("Frame", nil, env.UIParent)
    local ctx = { key = "uf_target", refreshers = {} }
    local value, active = false, true
    local source = M.ControlSchema.Render(ctx, outer, {
        id = "menu2.p1a.fixture.scoped", scope = "uf_target", kind = "toggle", applyDomain = "custom",
        setting = "target.showName", labelKey = "Name", get = function() return value end,
        set = function(nextValue) value = nextValue end,
    })
    local row = M.EditorRows.BuildRow(outer, { context = ctx, widget = source, isActive = function() return active end })
    assert(row:IsEnabled())
    M.Widgets.SetControlEnabled(source, false)
    World.FireScript(row, "OnClick", "LeftButton")
    assert(value == false)
    M.Widgets.SetControlEnabled(source, true)
    active = false
    World.FireScript(row, "OnClick", "LeftButton")
    assert(value == false)
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
    assert(not row:IsEnabled())
    active = true
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
    World.FireScript(row, "OnClick", "LeftButton")
    assert(value == true and row:IsEnabled())
end

local function CheckAnchorCombat()
    SelectPage("uf_target")
    local outer = env.CreateFrame("Frame", nil, env.UIParent)
    local ctx = { key = "uf_target", refreshers = {} }
    local value = "Original"
    local anchor = M.UnitSectionsShared.CustomAnchorEditor(ctx, outer, {
        controlPageKey = "uf_target", controlPath = "fixture.anchor", controlDomain = "unit",
        valueSettingKey = "target.anchorFrameName",
        getValue = function() return value end, setValue = function(new) value = new end,
    })
    local edit, row = M.EditorRows.BuildRow(outer, {
        context = ctx, widget = anchor.box, isActive = function() return true end,
    })
    local clear
    for _, frame in ipairs(mw.world.widgets.frames) do
        if frame:GetParent() == row and frame._msuf2Label and frame._msuf2Label:GetText() == M.Tr("Clear") then clear = frame end
    end
    assert(clear, "anchor row did not use the native composite")
    edit:SetText("Original")
    assert(M.IsConfigCombatLocked("PLAYER_REGEN_DISABLED"))
    -- Invoke the real row handler directly to exercise its guard without the theme proxy.
    clear._msuf2OnClickHandler(clear)
    assert(value == "Original" and edit:GetText() == "Original")
    assert(not M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED"))
    World.FireScript(clear, "OnClick", "LeftButton")
    assert(value == "" and edit:GetText() == "")
end

CheckRegistry()
CheckPilotCatalog()
CompositeFactory()
CheckAnchorCombat()
CheckRowsKeepGateAndScope()
local count = UnitRoundtrip("target", "target") + UnitRoundtrip("target", "all frames")
if phase ~= "pilot" then
    for _, unit in ipairs(Registry["Unit frames"].scopes) do
        if unit ~= "target" and M.pages["uf_" .. unit] then count = count + UnitRoundtrip(unit, unit) end
    end
    for _, tab in ipairs({"party", "raid", "mythicraid"}) do count = count + GroupRoundtrip(tab) end
end
print(("PASS %s: 12377 registry placements and %d native preview roundtrips"):format(client, count))
