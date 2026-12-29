-- Usage: lua5.1 menu_editor_preview_selection_smoke.lua <root> <client> [section 1-8]
-- The unit and group editors keep their preview in step with the parts list:
--  1. The preview comes back drawn and wired after an aura list tool (Buffs, Debuffs, Spell indicators). A pick from the list
--     replaces the selection the tool held, in combat as well; Back keeps the element's own and holds nothing back for a repaint.
--  2. The same across the scope tabs the tool was left by, and for a status icon picked as the tool closes. The client's IsVisible
--     trails a Show by a frame (Preview_API RequestRefresh says so): the fake world models that for everything below the preview
--     column until the next timers run, so no code may ask it in that click.
--  3. The Dispel parts paint their sample effect while they are inspected, however they were reached (a list pick, a preview click),
--     and let it go when another part is picked (in combat, or by a click on a text slot, too); a chip click stays the user's choice.
--  4. Smart previews follow the inspected effect without separate layer controls.
--  5. A part pick selects its element in the preview as a handle click does; a part with no handle of its own leaves no stale
--     selection behind and marks the region it draws on, named for the part; picking a handle part takes the mark away. The mark
--     is a child of the frame it marks and finds its region again after a repaint, and moves onto a fill drawn after the pick; a bar
--     with no size is not marked.
--  6. Growth stays marked and coincident status samples share a single visible slot while remaining selectable.
--  7. At every menu scale a spell tile lands under the cursor, and a dragged name or value text follows it.
--  8. A freshly opened unit frame shows its own size and X/Y at once, and again whenever its element is deselected.
local root, client, only = ...
assert(root and client, "usage: <root> <client> [section 1-8]")
only = tonumber(only)
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw, M
local lagging, column, combat = false, nil, false
local function ChainShown(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
end
local function Under(frame, top)
    while frame do
        if frame == top then return true end
        frame = frame:GetParent()
    end
    return false
end
-- One world per scenario: the fake never cascades the page's Show to the editor body, so a reopened editor stays as it was left.
local function Boot()
    mw = World.Open(root, client, {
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
    M = mw.M
    lagging, column, combat = false, nil, false
    M.IsConfigCombatLocked = function() return combat end
    -- The client's visibility: shown with every parent, except below a column that was shown in this frame (until the next timers).
    local probe = mw.env.CreateFrame("Frame")
    getmetatable(probe).__index.SetHitRectInsets = function(self, left, right, top, bottom)
        self.hitTop = top
    end
    getmetatable(probe).__index.IsVisible = function(self) return ChainShown(self) and not (lagging and Under(self, column)) end
    local runTimers = mw.RunTimers
    mw.RunTimers = function(self, ...)
        lagging = false
        return runTimers(self, ...)
    end
end

-- The fake does not cascade OnShow / OnHide to children: the preview box hears its column the way the client tells it.
local function CascadeColumn(col, box)
    column = col
    local hide, show = col.Hide, col.Show
    function col:Hide()
        local was = ChainShown(box)
        hide(self)
        if was then World.FireScript(box, "OnHide") end
    end
    function col:Show()
        local was = ChainShown(box)
        lagging = true
        show(self)
        if not was and ChainShown(box) then World.FireScript(box, "OnShow") end
    end
end

local function OpenEditor(kind, scope)
    Boot()
    assert(M.Open("home")) mw:RunTimers()
    assert(M.Open(kind == "unit" and "uf_" .. scope or scope)) mw:RunTimers()
    local ui = assert(M.cache[kind == "unit" and "uf_editor" or "gf_editor"].editorUI)
    ui.body:SetSize(1250, 540) ui.inspectorPanel:SetSize(380, 470) ui:Layout() mw:RunTimers()
    local box = kind == "unit" and ui.unitBox or ui.groupBox
    CascadeColumn(ui.previewColumn, box)
    return ui, box
end
local function Frame(kind, box) return kind == "unit" and box.mock._body or box._mock._cell end
local function On(ui, key, scope)
    local part = assert(ui.partByKey[key], "no part " .. key)
    assert(ui.mod.adapter.SetPresence(part, scope, true) ~= false, key .. " would not switch on")
    ui:RefreshSelection() mw:RunTimers()
end
local function MarkText(box)
    local mark = box._msuf2RegionMark
    if not mark or not mark:IsShown() then return nil end
    assert(not mark.label, "a region title is painted over the frame's name and health")
    local bar = assert(box._msuf2SelectionBar)
    assert(bar.label:IsShown(), "the selection bar lost its region title")
    if bar.sizeLook and not bar.partOff then
        assert(bar.label:GetText():find("^Size %(only .+%)$"), "frame dimensions lost the Size caption")
        return M.Tr(assert(bar.partName))
    end
    return bar.label:GetText()
end
local function SceneDrawn(kind, box)
    local root = kind == "unit" and box._unitSceneRoot or box._scene
    return root:IsActive()
end
local function Tool(ui, key)
    assert(M.AuraLists.Open(ui.scope, key), ui.scope .. " " .. key .. ": the list tool would not open") mw:RunTimers()
end
local function HandleOf(box, kind, key)
    for _, handle in ipairs((kind == "unit" and box.handles or box._handleList) or {}) do
        if handle._key == key then return handle end
    end
end
-- 1. The list tool. (Spell indicators edits its spells in the part itself and opens no list tool.)
local TOOLS = { unit = { { "player", "Buffs" }, { "player", "Debuffs" } }, group = { { "party", "Buffs" }, { "party", "Debuffs" } } }
for _, kind in ipairs((only == nil or only == 1) and { "unit", "group" } or {}) do
    for _, case in ipairs(TOOLS[kind]) do
        local scope, key = case[1], case[2]
        local ui, box = OpenEditor(kind, scope)
        if kind == "group" then On(ui, "Whole group", scope) end
        On(ui, key, scope)
        ui:SelectPart(key) mw:RunTimers()
        assert(SceneDrawn(kind, box), kind .. " " .. key .. ": the preview is not drawn before the list opens")
        local bar = box._msuf2SelectionBar
        assert(not box._msuf2PartZoom, kind .. " " .. key .. ": automatic zoom crops the frame")
        assert(bar.axisSize:IsVisible() and tonumber(bar.editSize:GetText()), kind .. " " .. key .. ": missing aura size")
        assert(bar.auraSizeShown and bar.axisX:IsVisible() and bar.axisY:IsVisible(), kind .. " " .. key .. ": size must accompany X and Y")
        Tool(ui, key)
        assert(not SceneDrawn(kind, box), kind .. " " .. key .. ": the preview still draws behind the list tool")
        ui.auraListTool.back:Click("LeftButton") mw:RunTimers()
        assert(SceneDrawn(kind, box), kind .. " " .. key .. ": the preview stayed bare after Back from the list tool")
        assert(ui.inspectedKey == key, kind .. " " .. key .. ": Back left the part")
        if kind == "group" and key == "Buffs" then
            assert(box._selectedHandle and box._selectedHandle._key == "buff", "Back from the Buffs list lost the selected element")
        end
    end
end
if only == nil or only == 1 then
    -- A pick from the list replaces the selection the tool held (it came back with the next repaint and marked the wrong element).
    local ui, box = OpenEditor("group", "party")
    On(ui, "Whole group", "party")
    for _, pick in ipairs({ "Health", "Whole group", "Heal Prediction" }) do
        ui:SelectPart("Buffs") mw:RunTimers()
        assert(box._selectedHandle and box._selectedHandle._key == "buff", "Buffs picked, the preview did not select it")
        Tool(ui, "Buffs")
        ui:SelectPart(pick) mw:RunTimers()
        assert(box._selectedHandle == nil, "group " .. pick .. " picked after the list, the held element came back: "
            .. tostring(box._selectedHandle and box._selectedHandle._key))
        assert(MarkText(box) == M.Tr(pick), "group " .. pick .. " picked after the list, the preview marks " .. tostring(MarkText(box)))
    end
    -- the same pick in combat is frozen out of the preview, and still replaces what the tool held
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    combat = true
    ui:SelectPart("Health") mw:RunTimers()
    combat = false
    box:RequestRefresh("SMOKE_AFTER_COMBAT") mw:RunTimers()
    assert(ui.inspectedKey == "Health" and box._selectedHandle == nil, "group Health picked in combat after the list, the held element came back: "
        .. tostring(box._selectedHandle and box._selectedHandle._key))
    assert(box._msufGFSuspendedSelectionKey == nil, "group Health picked in combat after the list, the held element is still kept: "
        .. tostring(box._msufGFSuspendedSelectionKey))
    -- Back picks the element the tool held, so a deselect right after it is not undone by the next repaint
    ui, box = OpenEditor("group", "party")
    On(ui, "Whole group", "party")
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    ui.auraListTool.back:Click("LeftButton") mw:RunTimers()
    assert(box._selectedHandle and box._selectedHandle._key == "buff", "Back from the Buffs list lost the selected element")
    assert(box._msufGFSuspendedSelectionKey == nil, "Back selected the held element and still keeps it: " .. tostring(box._msufGFSuspendedSelectionKey))
    M.PreviewSelectionBar.SelectHandle(box, nil)
    box:RequestRefresh("SMOKE_DESELECT") mw:RunTimers()
    assert(box._selectedHandle == nil, "a deselect after Back from the Buffs list was undone by the next repaint")
    -- an element Back cannot select in that click stays held: the repaint brings it back
    ui, box = OpenEditor("group", "party")
    On(ui, "Whole group", "party")
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    local buff = assert(HandleOf(box, "group", "buff"), "no Buffs handle while the list tool is open")
    buff._msufPlaced = false
    ui.auraListTool.back:Click("LeftButton") mw:RunTimers()
    assert(box._selectedHandle and box._selectedHandle._key == "buff", "Back with the element not placed did not bring it back with the repaint")
end

-- 2. The scope tabs the tool was left by, and a status icon picked as it closes.
if only == nil or only == 2 then
    -- the other group scope tab while the tool is open
    local ui, box = OpenEditor("group", "party")
    On(ui, "Whole group", "party")
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    local requested = {}
    local request = box.RequestRefresh
    box.RequestRefresh = function(self, reason, ...)
        requested[reason] = true
        return request(self, reason, ...)
    end
    assert(ui:SetScope("raid")) mw:RunTimers()
    assert(requested.GROUP_EDITOR_SCOPE, "raid tab opened over the Buffs list, the preview of the new scope was not asked to render")
    box.RequestRefresh = request
    assert(box._selectedHandle == nil, "raid tab opened over the Buffs list, the held element of party came back")
    assert(SceneDrawn("group", box), "raid tab opened over the list tool, the preview stayed bare")
    On(ui, "Whole group", "raid")
    local text = assert(HandleOf(box, "group", "hpText"), "no health text handle on raid")
    assert(M.PreviewSelectionBar.SelectHandle(box, text, "click"))
    assert(ui.inspectedKey == "Health text", "raid tab opened over the list tool, a click on its health text inspects " .. tostring(ui.inspectedKey))

    -- A unit scope tab opened over the tool: the new scope is drawn and the preview clicks belong to it.
    ui, box = OpenEditor("unit", "player")
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    assert(ui:SetScope("target")) mw:RunTimers()
    assert(box.key == "target", "target tab opened over the list tool, the preview still shows " .. tostring(box.key))
    local hp = assert(HandleOf(box, "unit", "hp"), "no hp handle on target")
    assert(M.PreviewSelectionBar.SelectHandle(box, hp, "click"))
    assert(ui.inspectedKey == "HP Text", "target tab opened over the list tool, a click on its HP text inspects " .. tostring(ui.inspectedKey))
    -- Frame Defaults shows the shared sample on its own page, not the unit box
    ui, box = OpenEditor("unit", "player")
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    local defaults = assert(M.EditorPilot.Open("all frames"))
    World.FireScript(ui.body, "OnHide")
    defaults.body:SetSize(1250, 540)
    defaults.inspectorPanel:SetSize(380, 470)
    defaults:Layout()
    mw:RunTimers()
    assert(defaults.sharedSample and not box:IsShown(), "Frame Defaults opened over the list tool, the unit preview stayed on screen")
    assert(defaults.sharedSample.part == defaults.inspectedKey, "Frame Defaults opened over the list tool, the sample shows "
        .. tostring(defaults.sharedSample.part) .. " and the part is " .. tostring(defaults.inspectedKey))
    -- A status icon picked in the click the list tool is left by: its size row opens even for an icon that is not placed.
    ui, box = OpenEditor("unit", "player")
    assert(ui.mod.adapter.SetPresence(ui.partByKey["status:statusPvp"], "player", false) ~= false)
    ui:RefreshSelection() mw:RunTimers()
    ui:SelectPart("Buffs") mw:RunTimers()
    Tool(ui, "Buffs")
    ui:SelectPart("status:statusPvp") mw:RunTimers()
    assert(box._msuf2SelectionBar.inspectedStatus, "a status icon picked as the list tool closed was not inspected")
end

-- 8. The frame's own size and place: from the first paint, without a pick, on every unit frame; an element takes the bar and gives it back.
if only == nil or only == 8 then
    local ui, box = OpenEditor("unit", "player")
    local bar, db = box._msuf2SelectionBar, mw.env.MSUF_DB
    local part, steps = ui.inspectedKey, #M.historyUndo
    -- The bar's width at 1920x1080 with the menu at 80 %.
    bar:SetWidth(700)
    World.FireScript(bar, "OnSizeChanged", 700, bar:GetHeight())
    local function Shown(scope, where)
        local place = bar.place
        assert(not box._selectedHandle and bar.axisW:IsShown() and bar.axisH:IsShown() and bar.editW:IsEnabled() and bar.editH:IsEnabled(),
            where .. ": the frame's Width and Height are not on the bar")
        assert(place and place.x:IsShown() and place.y:IsShown() and place.x.edit:IsEnabled() and place.y.edit:IsEnabled(),
            where .. ": the frame's X/Y are not on the bar")
        assert(not bar.axisX:IsShown() and not bar.axisY:IsShown(), where .. ": empty element fields stand on the frame's")
        local conf = db[scope]
        assert(tonumber(bar.editW:GetText()) == conf.width and tonumber(bar.editH:GetText()) == conf.height
            and tonumber(place.x.edit:GetText()) == conf.offsetX and tonumber(place.y.edit:GetText()) == conf.offsetY,
            where .. ": the bar shows another frame's values")
        assert(bar.label:GetText() == "Size (only " .. M.CopyPlan.Label(scope) .. ")", where .. ": the bar says " .. bar.label:GetText())
    end
    Shown("player", "cold open")
    assert(ui.inspectedKey == part and #M.historyUndo == steps, "showing the frame's size picked a part or saved something")
    local name = assert(HandleOf(box, "unit", "name"), "no name handle on player")
    ui:SelectPart("Name and texts") mw:RunTimers()
    name:Show()
    assert(M.PreviewSelectionBar.SelectHandle(box, name))
    assert(not bar.axisW:IsShown() and not bar.place.x:IsShown() and bar.axisX:IsShown() and bar.editX:IsEnabled(),
        "a selected element lost its own X/Y to the frame's")
    local inspected = ui.inspectedKey
    assert(M.PreviewSelectionBar.SelectHandle(box, nil))
    Shown("player", "after deselecting the name")
    assert(ui.inspectedKey == inspected, "deselecting changed the open part")
    local scopes = client == "Vanilla" and { "target", "pet" } or { "target", "focus", "pet" }
    for _, scope in ipairs(scopes) do
        assert(ui:SetScope(scope)) mw:RunTimers()
        if box._selectedHandle then assert(M.PreviewSelectionBar.SelectHandle(box, nil)) end
        Shown(scope, scope)
    end
    assert(ui:SetScope("target")) mw:RunTimers()
    if box._selectedHandle then assert(M.PreviewSelectionBar.SelectHandle(box, nil)) end
    local player, x = db.player.offsetX, db.target.offsetX + 5
    steps = #M.historyUndo
    local edit = bar.place.x.edit
    edit:GetScript("OnEditFocusGained")(edit)
    edit:SetText(tostring(x))
    edit:GetScript("OnEnterPressed")(edit)
    mw:RunTimers()
    assert(db.target.offsetX == x and db.player.offsetX == player and #M.historyUndo == steps + 1, "X did not move the target alone in one undo step")
end

-- 3. The Dispel parts paint their sample while inspected.
local DISPEL = {
    unit = { scope = "player", overlay = "Dispel", symbol = "Dispel Symbol", other = "Health", whole = "Whole frame", handle = "HP Text",
        handleKey = "hp", flag = "uf_editor:unit_dispel_overlay", slots = { "hpLeft", "hpRight" } },
    group = { scope = "party", overlay = "Dispel Overlay", symbol = "Dispel Symbol", other = "Health", whole = "Whole group",
        handle = "Health text", handleKey = "hpText", flag = "gf_editor:dispel", slots = { "hpTextLeft", "hpTextRight" } },
}
for _, kind in ipairs((only == nil or only == 3) and { "unit", "group" } or {}) do
    local info = DISPEL[kind]
    local ui, box = OpenEditor(kind, info.scope)
    if kind == "group" then On(ui, info.whole, info.scope) end
    On(ui, info.overlay, info.scope) On(ui, info.symbol, info.scope)
    local frame = Frame(kind, box)
    local function Painted(region) local r = frame[region] return r ~= nil and r:IsShown() end
    ui:SelectPart(info.other) mw:RunTimers()
    assert(not Painted("_msufSceneDispelOverlay") and not Painted("_msufSceneDispelSymbol"), kind .. ": a sample paints before its part is picked")
    ui:SelectPart(info.overlay) mw:RunTimers()
    assert(Painted("_msufSceneDispelOverlay"), kind .. ": " .. info.overlay .. " picked, no overlay sample")
    assert(MarkText(box) == M.Tr(info.overlay), kind .. ": " .. info.overlay .. " paints its sample, the mark says " .. tostring(MarkText(box)))
    -- Dispel is a home of its own (no tab of Debuffs): the pick from another home opens it.
    assert(not ui.homes or ui.homeKey == "Dispel", kind .. ": " .. info.overlay .. " opened the home " .. tostring(ui.homeKey))
    ui:SelectPart(info.symbol) mw:RunTimers()
    assert(Painted("_msufSceneDispelSymbol"), kind .. ": " .. info.symbol .. " picked, no symbol sample")
    assert(MarkText(box) == M.Tr(info.symbol), kind .. ": " .. info.symbol .. " paints its sample, the mark says " .. tostring(MarkText(box)))
    assert(not Painted("_msufSceneDispelOverlay"), kind .. ": the overlay sample stayed after another part was picked")
    -- The one symbol shows the type whose color was edited last, as the overlay does.
    local A3, G = mw.core.MSUF_Auras3, mw.core.PublicGlobals
    if A3.SetDispelColorPreviewType then
        local function Shows(host, dispelType, what)
            local art = host._msufA3PreviewTiles[1].Texture
            local name = tostring(art:GetAtlas() or art:GetTexture())
            assert(name:lower():find(dispelType, 1, true), kind .. ": the " .. what .. " shows " .. name .. " instead of " .. dispelType)
        end
        local db = mw.env.MSUF_DB
        if kind == "unit" then db.player.unitDispelSymbolMode = "TOP" else db.gf_party.dispelSymbolMode = "TOP" end
        assert(A3.SetDispelColorPreviewType("Curse"))
        G.MSUF_UFCore_NotifyConfigChanged("player", true, true, "SMOKE_DISPEL_TYPE")
        mw.core.GF.InvalidateCompiledSpecs("party")
        mw.core.ApplyService.NoteWrite()
        box:RequestRefresh("SMOKE_DISPEL_TYPE") mw:RunTimers()
        Shows(frame._msufSceneDispelSymbol, "curse", "symbol sample")
        if kind == "unit" then
            -- The live frame's symbol preview, drawn on the scene frame: this world spawns no unit frames.
            G.MSUF_SetDispelSymbolPreview(true, info.scope)
            frame.MSUFUnitKey = info.scope
            assert(G.MSUF_ApplyDispelSymbolPreviewToFrame(frame))
            frame.MSUFUnitKey = nil
            Shows(frame._msufA3DispelSymbolPreview, "curse", "symbol on the frame")
            G.MSUF_SetDispelSymbolPreview(false)
            frame._msufA3DispelSymbolPreview:Hide()
        end
        A3.SetDispelColorPreviewType("Magic")
    end
    ui:SelectPart(info.other) mw:RunTimers()
    assert(not Painted("_msufSceneDispelSymbol"), kind .. ": the symbol sample stayed after another part was picked")
    -- A click on the symbol in the preview opens the Dispel home from the home that was open.
    assert(not ui.homes or ui.homeKey ~= "Dispel", kind .. ": " .. info.other .. " left the Dispel home open")
    assert(M.PreviewSelectionBar.SelectHandle(box, assert(HandleOf(box, kind, "dispelSymbol"), kind .. ": no dispel symbol handle"), "click"))
    mw:RunTimers()
    -- The group preview names the Dispel part for the symbol (EditorPreviewData), the unit preview the Dispel Symbol part: both are the home's.
    assert(not ui.homes or ui.homeKey == "Dispel" and ui.homes.byKey.Dispel.partSet[ui.partByKey[ui.inspectedKey]],
        kind .. ": a click on the dispel symbol opened " .. tostring(ui.inspectedKey) .. " in " .. tostring(ui.homeKey))
    ui:SelectPart(info.other) mw:RunTimers()
    -- a click on an element in the preview inspects its part without a list pick: the sample goes with the part it belonged to
    ui:SelectPart(info.overlay) mw:RunTimers()
    assert(Painted("_msufSceneDispelOverlay"), kind .. ": " .. info.overlay .. " picked again, no overlay sample")
    assert(M.PreviewSelectionBar.SelectHandle(box, assert(HandleOf(box, kind, info.handleKey)), "click"))
    mw:RunTimers()
    assert(ui.inspectedKey == info.handle, kind .. ": a click on " .. info.handle .. " inspects " .. tostring(ui.inspectedKey))
    assert(not Painted("_msufSceneDispelOverlay"), kind .. ": the overlay sample stayed after a preview click on another element")
end
for _, kind in ipairs((only == nil or only == 3) and { "unit", "group" } or {}) do
    -- the sample goes with its part when the next pick came in combat (frozen out of the preview), and when a click lands on a text slot
    local info = DISPEL[kind]
    local ui, box = OpenEditor(kind, info.scope)
    if kind == "group" then On(ui, info.whole, info.scope) end
    On(ui, info.overlay, info.scope)
    ui:SelectPart(info.overlay) mw:RunTimers()
    assert(box._msuf2SampleSections[info.flag] == true, kind .. ": " .. info.overlay .. " inspected, the overlay sample is not open")
    combat = true
    ui:SelectPart(info.other) mw:RunTimers()
    combat = false
    box:RequestRefresh("SMOKE_AFTER_COMBAT") mw:RunTimers()
    assert(ui.inspectedKey == info.other and not box._msuf2SampleSections[info.flag],
        kind .. ": " .. info.other .. " picked in combat, the overlay sample of " .. info.overlay .. " stayed")
    for _, slot in ipairs(info.slots) do
        ui:SelectPart(info.overlay) mw:RunTimers()
        assert(box._msuf2SampleSections[info.flag] == true, kind .. ": " .. info.overlay .. " inspected again, the overlay sample is not open")
        assert(M.PreviewSelectionBar.SelectHandle(box, assert(HandleOf(box, kind, slot), "no " .. slot .. " handle"), "click"))
        mw:RunTimers()
        assert(ui.inspectedKey == info.handle, kind .. ": a click on " .. slot .. " inspects " .. tostring(ui.inspectedKey))
        assert(not box._msuf2SampleSections[info.flag], kind .. ": the overlay sample stayed after a preview click on " .. slot)
    end
end
if only == nil or only == 3 then
    -- A new unit scope renders before its part is picked: the sample of the part left on the scope before is closed by then.
    local ui, box = OpenEditor("unit", "player")
    On(ui, "Dispel", "player")
    ui:SelectPart("Dispel") mw:RunTimers()
    local flag = "uf_editor:unit_dispel_overlay"
    assert(box._msuf2SampleSections[flag] == true, "unit: Dispel inspected, the overlay sample is not open")
    local open
    local request = box.RequestRefresh
    box.RequestRefresh = function(self, reason, ...)
        if reason == "MSUF2_UNIT_EDITOR_SCOPE" then open = self._msuf2SampleSections[flag] end
        return request(self, reason, ...)
    end
    assert(ui:SetScope("target")) mw:RunTimers()
    assert(open ~= nil, "unit: the new scope did not render")
    assert(open == false, "unit: Target rendered with the overlay sample of the Dispel part left on Player")
end

-- 4. An effect opens through the inspector and follows selection even after a legacy preference disabled smart mode.
for _, kind in ipairs((only == nil or only == 4) and { "unit", "group" } or {}) do
    local info = DISPEL[kind]
    local ui, box = OpenEditor(kind, info.scope)
    if kind == "group" then On(ui, info.whole, info.scope) end
    local frame = Frame(kind, box)
    local function Painted() local r = frame._msufSceneDispelOverlay return r ~= nil and r:IsShown() end
    assert(not box._msuf2LayersButton and not box._msuf2LayerPopover)
    ui:SelectPart(info.other) mw:RunTimers()
    assert(not Painted(), kind .. ": an unselected effect covered the preview")
    ui:SelectPart(info.overlay) mw:RunTimers()
    On(ui, info.overlay, info.scope)
    assert(Painted(), kind .. ": enabling the selected effect did not show it")
    ui:SelectPart(info.other) mw:RunTimers()
    assert(not Painted(), kind .. ": the sample stayed after its part was left")
    ui:SelectPart(info.overlay) mw:RunTimers()
    assert(Painted(), kind .. ": returning to the effect lost its sample")
    ui:SelectPart(info.whole) mw:RunTimers()
    assert(not Painted(), kind .. ": opening the whole frame kept the sample")
end

-- A switch paints its new element after the part list has already selected the row.
if only == nil or only == 5 then
    for _, kind in ipairs({ "unit", "group" }) do
        local scope = kind == "unit" and "player" or "party"
        local ui, box = OpenEditor(kind, scope)
        if kind == "group" then On(ui, "Whole group", scope) end
        local function Switch(key, enabled, turnOn)
            local part = assert(ui.partByKey[key])
            M.EditorShellPanels.List.ShowPart(ui, part)
            local button
            for _, row in ipairs(ui.listRows) do
                if row:IsVisible() and row.hit.part == part and not row.hit.setting then button = row.presence break end
            end
            if not (button and button:IsVisible()) and ui.homes then
                -- In the unit editor's homes a part that is not its home's own switches in its home (a section heading or a row):
                -- the player opens that home first.
                button = part.presence and ui.unitEditorWidgets[part.presence.key]
                if not (button and button:IsVisible()) then
                    ui:SelectPart(part.key) mw:RunTimers()
                    button = part.presence and ui.unitEditorWidgets[part.presence.key]
                end
            end
            if ui.mod.adapter.Presence(part, scope) ~= enabled then
                -- The homes have no Turn on button: the part's own switch is on show in its home.
                if turnOn and not ui.homes then button = assert(ui.turnOnButton) end
                assert(button and button:IsVisible() and button:IsEnabled(), "unavailable switch " .. key)
                World.FireScript(button, "OnClick", "LeftButton")
                assert(ui.mod.adapter.Presence(part, scope) == enabled, "switch did not apply " .. key)
            end
        end
        local parts = kind == "unit" and {
            { "Texture layer", "texLayer" }, { "Texture 2", "texLayer2" }, { "Texture 3", "texLayer3" },
            { "Castbar", "castbar" }, { "Buffs", "auraBuffs" }, { "status:statusIncomingRes", "statusIncomingRes" },
        } or { { "Resurrect", "status_resurrectIcon" }, { "Name", "nameText" }, { "Debuffs", "debuff" } }
        for i, p in ipairs(parts) do
            ui:SelectPart(p[1]) mw:RunTimers()
            Switch(p[1], false) mw:RunTimers()
            Switch(p[1], true, i == 2) mw:RunTimers()
            local bar = box._msuf2SelectionBar
            assert(box._selectedHandle and box._selectedHandle._key == p[2], "needed second click on " .. p[1])
            assert(bar.editX:IsVisible() and bar.editY:IsVisible() and bar.editX:IsEnabled() and bar.editY:IsEnabled())
            assert(bar.editX:GetText() ~= "" and bar.editY:GetText() ~= "", p[1] .. " has no coordinates")
        end
        if kind == "unit" then
            local key, bar = "Texture 2", box._msuf2SelectionBar
            box.canvas:SetSize(740, 330)
            mw.core.UFPreview.Refresh(box, "SETTINGS") mw:RunTimers()
            ui:SelectPart("Name and texts") mw:RunTimers()
            Switch("Name and texts", true) mw:RunTimers()
            ui:SelectPart("Name and texts") mw:RunTimers()
            assert(box._msuf2PartZoom and box._selectedHandle == box.handleName, "name not focused")
            Switch("Name and texts", false) mw:RunTimers()
            assert(not box._msuf2PartZoom and not box._manualZoom and box._mockScale == box._mockAutoScale, "hidden name kept close-up")
            assert(not bar.editX:IsEnabled() and bar.label:GetText() ~= "No element selected", "hidden name missing from bar")
            Switch("Name and texts", true) mw:RunTimers()
            mw.core.UFPreviewZoomPan.SetZoom(box, 2)
            Switch("Name and texts", false) mw:RunTimers()
            assert(box._manualZoom == 2, "hiding name replaced a manual zoom")
            Switch("Name and texts", true) mw:RunTimers()
            -- A part with nothing to zoom onto (a mark on the whole frame, a status icon that is off) ends the close-up of the
            -- part before; a zoom the player set stays.
            Switch("status:statusPvp", false) mw:RunTimers()
            for _, other in ipairs({ "Borders and highlights", "Dispel", "status:statusPvp" }) do
                mw.core.UFPreviewZoomPan.SetZoom(box, nil)
                ui:SelectPart("Name and texts") mw:RunTimers()
                assert(box._msuf2PartZoom and box._selectedHandle == box.handleName, "name not focused")
                ui:SelectPart(other) mw:RunTimers()
                assert(not box._msuf2PartZoom and not box._manualZoom and box._mockScale == box._mockAutoScale, other .. " kept the close-up of the name")
                mw.core.UFPreviewZoomPan.SetZoom(box, 2)
                ui:SelectPart("Name and texts") mw:RunTimers()
                ui:SelectPart(other) mw:RunTimers()
                assert(box._manualZoom == 2, other .. " replaced a manual zoom")
            end
            mw.core.UFPreviewZoomPan.SetZoom(box, nil)
            ui:SelectPart("Name and texts") mw:RunTimers()
            local focus
            mw.env.GetCurrentKeyBoardFocus = function() return focus end
            function ui.search:ClearFocus() focus = nil end
            function ui.search:HasFocus() return focus == self end
            Switch(key, false) mw:RunTimers()
            ui:SelectPart("HP Text") mw:RunTimers()
            focus = ui.search
            ui.search:SetText("texture") World.FireScript(ui.search, "OnTextChanged", true) mw:RunTimers()
            Switch(key, true) mw:RunTimers()
            local layer = box.texLayerHandles[2]
            assert(box._selectedHandle == layer and not focus, "search blocked texture selection")
            assert(not box._msuf2PartZoom or box._msuf2OverlayData.target == layer, "stale zoom")
            assert(tonumber(bar.editX:GetText()) == 0 and tonumber(bar.editY:GetText()) == 0, "texture offset drift")
            assert(box._msuf2PickedDrag == layer, "first drag could move another texture")
            M.historyControls.undo:Click("LeftButton") mw:RunTimers()
            assert(not layer:IsVisible() and not bar.editX:IsEnabled())
            M.historyControls.redo:Click("LeftButton") mw:RunTimers()
            assert(box._selectedHandle == layer and bar.editX:IsEnabled(), "redo left texture unselected")
            ui.search:SetText("") World.FireScript(ui.search, "OnTextChanged", true) mw:RunTimers()

            -- Both layers are at the same TOP anchor. WoW delivers the press to layer 2.
            local first = box.texLayerHandles[1]
            local part = ui.partByKey["Texture layer"]
            if ui.homes then
                -- In the unit editor's homes the first texture is the Texture 1 tab of the Extra textures home.
                M.UnitEditorHomes.Open(ui, "Extra textures") mw:RunTimers()
                local clicked
                for _, b in ipairs(ui.currentRows.widgets["tabs:Extra textures"].buttons) do
                    if b.tab.parts[1] == part then World.FireScript(b, "OnClick", "LeftButton") clicked = true end
                end
                assert(clicked, "no Texture 1 tab")
            else
                M.EditorShellPanels.List.ShowPart(ui, part)
                for _, row in ipairs(ui.listRows) do
                    if row:IsVisible() and row.hit.part == part and not row.hit.setting then
                        World.FireScript(row, "OnClick", "LeftButton")
                        break
                    end
                end
            end
            mw:RunTimers()
            assert(box._selectedHandle == first and layer:IsVisible())
            local x, y, moving = 110, 110, false
            mw.env.GetCursorPosition = function() return x, y end
            mw.env.IsMouseButtonDown = function() return true end
            mw.env.IsModifierKeyDown = mw.env.IsShiftKeyDown
            mw.env.IsAltKeyDown = function() return moving end
            for _, handle in ipairs(box.handles) do
                if handle == first or handle == layer then
                    function handle:GetRect()
                        local k = self:GetEffectiveScale()
                        return 100 / k, 100 / k, 150 / k, 30 / k
                    end
                else
                    function handle:GetRect() return 0, 0, 8, 8 end
                end
            end
            local function Fire(event, down) World.FireScript(layer, event, "LeftButton", down) end
            Fire("OnMouseDown") Fire("OnClick", true) Fire("OnDragStart")
            moving = true
            local scale = box._mockEffectiveScale * box.canvas:GetEffectiveScale()
            x, y = x + 36 * scale, y + 15 * scale
            World.FireScript(box.dragFrame, "OnUpdate", .016)
            Fire("OnDragStop") Fire("OnMouseUp") Fire("OnClick", false) mw:RunTimers()
            local p = mw.env.MSUF_DB.player
            assert(p.texLayerOffsetX == 36 and p.texLayerOffsetY == 15, "first drag missed list selection")
            assert(p.texLayer2OffsetX == 0 and p.texLayer2OffsetY == 0, "drag moved other layer")
            assert(not box._msuf2PickedDrag, "drag kept the previous choice pinned")

            -- The canvas ends above the selection bar. Its centre shifts by half
            -- any height change. Model that link for a 14px icon on a texture.
            World.FireScript(box.zoomFitButton, "OnClick", "LeftButton")
            ui:SelectPart("Texture layer") mw:RunTimers()
            bar:SetWidth(740)
            bar:LayoutFields()
            local base, open, choose = bar:GetHeight(), M.Widgets.OpenDropdown
            local rez = assert(mw.core.UFPreviewSelection.FindHandle(box, "statusIncomingRes"))
            local hp = assert(mw.core.UFPreviewSelection.FindHandle(box, "hpRight"))
            for _, h in ipairs({ rez, hp, first }) do
                function h:GetRect()
                    local k = self:GetEffectiveScale()
                    local size = self == rez and 14 or 56
                    return (110 - size / 2) / k, (110 + (bar:GetHeight() - base - size) / 2) / k, size / k, size / k
                end
            end
            M.Widgets.OpenDropdown = function(owner, rows, current, action)
                choose = action
                return open(owner, rows, current, action)
            end
            local function MoveChoice(source, target, key, delta)
                local function Mouse(event) World.FireScript(source, event, "LeftButton") end
                x, y, moving, choose = 110, 110, false, nil
                Mouse("OnMouseDown") Mouse("OnMouseUp")
                M.Widgets.CloseDropdown()
                assert(choose and choose(target), "missing choice " .. key)
                mw:RunTimers()
                assert(ui.inspectedKey == key and box._selectedHandle == target, "incorrect inspected choice " .. key)
                Mouse("OnMouseDown") Mouse("OnDragStart")
                assert(box.dragFrame._handle == target, "drag at original point missed " .. key)
                moving, y = true, 110 + delta * box._mockEffectiveScale * box.canvas:GetEffectiveScale()
                World.FireScript(box.dragFrame, "OnUpdate", .016)
                Mouse("OnDragStop") Mouse("OnMouseUp") mw:RunTimers()
                assert(bar:GetHeight() == base and box._selectedHandle == target and ui.inspectedKey == key, "shifted " .. key)
                assert(not box._msuf2PickedDrag, "drag did not release " .. key)
            end
            local ry, ty = p.incomingResIndicatorOffsetY or 0, p.texLayerOffsetY
            MoveChoice(first, rez, "status:statusIncomingRes", -62)
            assert(p.incomingResIndicatorOffsetY == ry - 62 and p.texLayerOffsetY == ty, "Rez drag moved texture")
            MoveChoice(rez, first, "Texture layer", 34)
            assert(p.incomingResIndicatorOffsetY == ry - 62 and p.texLayerOffsetY == ty + 34, "texture drag moved Rez")
            M.Widgets.OpenDropdown = open
        end
        Switch(parts[1][1], false) mw:RunTimers()
        Switch(parts[1][1], true)
        ui:SelectPart(parts[2][1]) mw:RunTimers()
        assert(box._selectedHandle and box._selectedHandle._key == parts[2][2], "delayed switch stole a later selection")
    end
end

-- 5. A part pick selects in the preview; no handle: no stale selection, a named mark.
local MARKS = {
    unit = { scope = "player", handle = "HP Text", handleKey = "hpRight", marks = { "Whole frame", "Health", "Power", "Absorb and heal prediction",
        "Borders and highlights" }, unmarked = { "Alt mana bar", "Extra health bar" }, plain = "Opacity",
        predict = "Absorb and heal prediction", thin = { { "Power", "powerBar" } } },
    group = { scope = "party", handle = "Buffs", handleKey = "buff", marks = { "Whole group", "Health", "Heal Prediction", "Absorb (negative)",
        "Absorb (positive)", "Highlights" }, unmarked = {}, plain = "Opacity", predict = "Heal Prediction", thin = { { "Health", "hpBar" } } },
}
for _, kind in ipairs((only == nil or only == 5) and { "unit", "group" } or {}) do
    local info = MARKS[kind]
    local ui, box = OpenEditor(kind, info.scope)
    if kind == "group" then On(ui, "Whole group", info.scope) end
    ui:SelectPart(info.handle) mw:RunTimers()
    assert(box._selectedHandle and box._selectedHandle._key == info.handleKey, kind .. ": " .. info.handle .. " picked, the preview did not select it")
    assert(MarkText(box) == nil, kind .. ": a handle selection carries a region mark")
    for _, key in ipairs(info.marks) do
        ui:SelectPart(info.handle) mw:RunTimers()
        ui:SelectPart(key) mw:RunTimers()
        assert(box._selectedHandle == nil, kind .. ": " .. key .. " picked, the previous element is still selected")
        assert(MarkText(box) == M.Tr(key), kind .. ": " .. key .. " picked, the preview marks " .. tostring(MarkText(box)))
        ui:SelectPart(info.handle) mw:RunTimers()
        assert(MarkText(box) == nil, kind .. ": " .. info.handle .. " picked after " .. key .. ", the mark stayed")
    end
    -- a click on an element in the preview takes the mark away (it is not a pick from the list)
    ui:SelectPart("Health") mw:RunTimers()
    assert(MarkText(box) == M.Tr("Health"), kind .. ": Health picked, no mark to take away")
    assert(M.PreviewSelectionBar.SelectHandle(box, assert(HandleOf(box, kind, info.handleKey)), "click"))
    mw:RunTimers()
    assert(MarkText(box) == nil, kind .. ": a click on " .. info.handle .. " in the preview left the mark of Health: " .. tostring(MarkText(box)))
    -- a bar the preview does not draw (it is off) is not marked on the main bar; drawn, the pick selects its own handle
    for _, key in ipairs(info.unmarked) do
        ui:SelectPart(info.handle) mw:RunTimers()
        ui:SelectPart(key) mw:RunTimers()
        assert(box._selectedHandle == nil and MarkText(box) == nil, kind .. ": " .. key .. " is not drawn in the preview: nothing is marked")
    end
    if kind == "unit" then
        local bars = mw.env.MSUF_DB.bars
        bars.playerHPBarEnabled = true
        M.RequestUnitDomains("player", "SMOKE_EXTRA_HEALTH", { applyUnit = true, preview = true }) mw:RunTimers()
        ui:SelectPart(info.handle) mw:RunTimers()
        ui:SelectPart("Extra health bar") mw:RunTimers()
        assert(box._selectedHandle and box._selectedHandle._key == "extraHealth" and MarkText(box) == nil,
            "unit: the drawn extra health bar, picked, is not selected by its own handle")
        bars.playerHPBarEnabled = nil
        M.RequestUnitDomains("player", "SMOKE_EXTRA_HEALTH", { applyUnit = true, preview = true }) mw:RunTimers()
    end
    -- the mark belongs to the frame it marks: it goes with it, and it finds its region again after the repaint that draws it
    local frame = Frame(kind, box)
    ui:SelectPart("Health") mw:RunTimers()
    local mark = assert(box._msuf2RegionMark)
    assert(mark:GetParent() == frame, kind .. ": the mark is not a child of the frame it marks")
    frame:Hide()
    assert(not ChainShown(mark), kind .. ": the mark floats on while its frame is hidden")
    frame:Show()
    ui:SelectPart(info.marks[1]) mw:RunTimers()
    Tool(ui, "Buffs")
    ui:SelectPart(info.marks[1]) mw:RunTimers()
    assert(MarkText(box) == M.Tr(info.marks[1]), kind .. ": " .. info.marks[1] .. " picked as the list tool closed, the preview marks "
        .. tostring(MarkText(box)))
    -- the mark follows its region: it goes with a bar that is hidden, comes back with it, and moves to another bar in its place
    ui:SelectPart("Health") mw:RunTimers()
    local bar = frame.hpBar
    bar:Hide() M.PreviewSelectionBar.Refresh(box)
    assert(MarkText(box) == nil, kind .. ": the mark stayed on a bar that is hidden: " .. tostring(MarkText(box)))
    bar:Show() M.PreviewSelectionBar.Refresh(box)
    assert(MarkText(box) == M.Tr("Health"), kind .. ": the mark did not come back with its bar: " .. tostring(MarkText(box)))
    local other = mw.env.CreateFrame("Frame", nil, frame)
    other:SetSize(40, 8)
    frame.hpBar = other
    M.PreviewSelectionBar.Refresh(box)
    assert(box._msuf2RegionMark._target == other, kind .. ": the mark stayed on the bar that was replaced")
    frame.hpBar = bar
    M.PreviewSelectionBar.Refresh(box)
    assert(box._msuf2RegionMark._target == bar, kind .. ": the mark did not return to the bar that was put back")
    -- a part picked again after another one shows its mark again
    ui:SelectPart(info.plain) mw:RunTimers()
    assert(MarkText(box) == nil)
    ui:SelectPart("Health") mw:RunTimers()
    assert(MarkText(box) == M.Tr("Health"), kind .. ": Health picked again, the mark did not come back: " .. tostring(MarkText(box)))
    -- in combat the pick is frozen out of the preview: the mark of the part before does not stay under the new name
    ui:SelectPart("Health") mw:RunTimers()
    combat = true
    ui:SelectPart(info.marks[1]) mw:RunTimers()
    combat = false
    assert(MarkText(box) == nil, kind .. ": a pick in combat left the mark of the part before: " .. tostring(MarkText(box)))
    ui:SelectPart("Health") mw:RunTimers()
    -- a part that draws nothing right now (it is off) still marks its bar, and says so
    for _, name in ipairs({ "healPredictionBar", "incomingHealBar", "absorbBar", "healAbsorbBar" }) do frame[name]:Hide() end
    ui:SelectPart(info.marks[4]) mw:RunTimers()
    local offText = M.Tr(info.marks[4]) .. " (off)"
    assert(MarkText(box) == offText, kind .. ": " .. info.marks[4] .. " is not drawn, the mark does not say so: " .. tostring(MarkText(box)))
    ui:SelectPart(info.marks[2]) mw:RunTimers()
    ui:SelectPart(info.plain) mw:RunTimers()
    assert(box._selectedHandle == nil and MarkText(box) == nil, kind .. ": " .. info.plain .. " is settings only: nothing is marked or selected")
end
for _, kind in ipairs((only == nil or only == 5) and { "unit", "group" } or {}) do
    local info = MARKS[kind]
    local ui, box = OpenEditor(kind, info.scope)
    if kind == "group" then On(ui, "Whole group", info.scope) end
    local frame = Frame(kind, box)
    -- a bar whose fill is not drawn at the pick is marked whole; the mark moves onto the fill once it is drawn
    local bar = frame.healPredictionBar
    local fill = bar:GetStatusBarTexture()
    bar:Show() fill:Hide()
    ui:SelectPart(info.predict) mw:RunTimers()
    assert(box._msuf2RegionMark._target == bar, kind .. ": " .. info.predict .. " picked with its fill not drawn, the mark is not on the bar")
    fill:Show()
    if (fill:GetWidth() or 0) <= 0 then fill:SetWidth(30) end
    M.PreviewSelectionBar.Refresh(box)
    assert(box._msuf2RegionMark._target == fill, kind .. ": " .. info.predict .. " drew its fill after the pick, the mark stayed on the whole bar")
    -- a bar with no size left has nothing to mark
    for _, case in ipairs(info.thin) do
        local thin = frame[case[2]]
        local height = thin:GetHeight()
        ui:SelectPart(case[1]) mw:RunTimers()
        assert(MarkText(box) == M.Tr(case[1]), kind .. ": " .. case[1] .. " picked, the preview marks " .. tostring(MarkText(box)))
        thin:SetHeight(0)
        M.PreviewSelectionBar.Refresh(box)
        assert(MarkText(box) == nil, kind .. ": the " .. case[1] .. " bar has no height and still carries the mark: " .. tostring(MarkText(box)))
        thin:SetHeight(height)
        M.PreviewSelectionBar.Refresh(box)
        assert(MarkText(box) == M.Tr(case[1]), kind .. ": the " .. case[1] .. " mark did not come back with the bar's height: " .. tostring(MarkText(box)))
    end
end
-- A history restore emits CONFIG_APPLIED. Let every queued scene repaint run
-- before counting, as the first draw after Undo alone looked correct.
local function ExerciseHistory(ui, key, field, check)
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local part, row = Rows.Find(ui, key .. "." .. field)
    assert(ui:Reveal(ui.scope, part.key, row)) mw:RunTimers()
    local function Enabled() return not not mw.env.MSUF_DB[key][field] end
    local function Change(button, expected)
        assert(button:IsVisible())
        button:Click("LeftButton") mw:RunTimers()
        assert(Enabled() == expected, "history missed " .. field)
        check()
    end
    local enabled = Enabled()
    check()
    Change(ui.unitEditorWidgets[row.key], not enabled)
    Change(M.historyControls.undo, enabled)
    Change(M.historyControls.redo, not enabled)
    mw.core.EventBus:Publish("PLAYER_REGEN_ENABLED") mw:RunTimers()
    check()
end
-- The test client does not resolve anchors. Place two real samples at a
-- common physical point, then move one away and verify exact alpha ownership.
local function CheckContrast(box, selected, obstruction)
    local prior, targetCenter, otherCenter = obstruction:GetAlpha(), selected.GetCenter, obstruction.GetCenter
    assert(selected:IsShown() and obstruction:IsShown() and prior > .15)
    local function Center(region) return 300 / region:GetEffectiveScale(), 200 / region:GetEffectiveScale() end
    selected.GetCenter, obstruction.GetCenter = Center, Center
    local function Select(handle) assert(M.PreviewSelectionBar.SelectHandle(box, handle)) end
    Select(selected)
    assert(obstruction:GetAlpha() < .15 and selected:IsShown(), selected._key .. " is still obscured")
    local function Repaint()
        if box._handles then M.GroupPreviewSelection.RefreshHandleSelection(box)
        else mw.core.UFPreviewSelection.RefreshVisuals(box) end
    end
    obstruction.GetCenter = function() return 10000, 200 end
    Repaint()
    assert(obstruction:GetAlpha() == prior, "non-overlapping sample stayed dimmed")
    obstruction.GetCenter = Center
    Repaint()
    assert(obstruction:GetAlpha() < .15, "overlap stayed after repositioning")
    Select(nil)
    assert(obstruction:GetAlpha() == prior, "deselect lost opacity")
    Select(selected)
    obstruction:SetAlpha(.4)
    local changed = obstruction:GetAlpha()
    Select(nil)
    assert(obstruction:GetAlpha() == changed, "deselection overwrote a repaint")
    obstruction:SetAlpha(prior)
    selected.GetCenter, obstruction.GetCenter = targetCenter, otherCenter
end
if only == nil or only == 6 then
    local ui, box = OpenEditor("group", "party")
    local scope = client == "Mainline" and "mythicraid" or "raid"
    assert(ui:SetScope(scope)) mw:RunTimers()
    On(ui, "Whole group", scope)
    On(ui, "Group Number", scope)
    On(ui, "Externals", scope)
    box:Refresh("SETTINGS") mw:RunTimers()
    local cell = box._mock._cell
    local ext
    for _, icon in ipairs(cell._msufGFFrameAuraPreviews) do
        if icon._sceneAuraLayoutHost == cell._msufGFFrameAuraPreviewHosts.external then ext = icon break end
    end
    CheckContrast(box, box._handles.status_showGroupNumber, assert(ext))
end
if only == nil or only == 6 then
    local ui, box = OpenEditor("unit", "player")
    local conf = mw.env.MSUF_DB.player
    local general = mw.env.MSUF_DB.general
    local preview, selection = mw.core.UFPreview, mw.core.UFPreviewSelection
    local function Position(id, x, y)
        local handle = assert(box.statusHandles[id])
        local a, b = preview.ReadSelectionCoordinates(box, handle)
        assert(a == x and b == y, ("%s: expected %d/%d, got %s/%s"):format(id, x, y, a, b))
    end
    conf.statusTextOffsetX, conf.statusTextOffsetY = 30, -10
    for _, id in ipairs({ "statusGhostText", "statusAFKText", "statusDNDText" }) do
        conf[id .. "OffsetX"], conf[id .. "OffsetY"] = nil, nil
        Position(id, 30, -10)
    end
    if client == "Forever" then Position("statusConsumptionText", 0, 0) end
    conf.restedStateIndicatorOffsetX, conf.restedStateIndicatorOffsetY = nil, nil
    general.restedStateIndicatorOffsetX, general.restedStateIndicatorOffsetY = 0, 0
    conf.showRestingIndicator, conf.statusGhostTextEnabled = true, true
    box:RequestRefresh("SETTINGS") mw:RunTimers()
    local function Nudge(id, x, y)
        Position(id, x, y)
        assert(preview.NudgeHandle("player", id, 1, 0))
        Position(id, x + 1, y)
    end
    Nudge("statusGhostText", 30, -10)
    assert(conf.statusGhostTextOffsetX == 31 and conf.statusTextOffsetX == 30, "moving Ghost moved Dead")
    Nudge("statusResting", 0, 0)
    assert(conf.restedStateIndicatorOffsetX == 1 and general.restedStateIndicatorOffsetX == 0)
    conf.levelIndicatorAnchor, general.levelIndicatorAnchor = nil, "TOPLEFT"
    assert(not selection.RidesOnMember(box, box.statusHandles.level, { [box.handleName] = true }))

    conf.statusGhostTextOffsetX, conf.statusGhostTextOffsetY = nil, nil
    conf.statusDeadTextEnabled, conf.statusGhostTextAnchor = true, "TOP"
    box:RequestRefresh("SETTINGS") mw:RunTimers()
    local dead, ghost = box.statusHandles.statusText, box.statusHandles.statusGhostText
    local helpers = M.PreviewHelpers
    selection.SelectHandle(dead, true)
    assert(helpers.TogglePreviewGroup(box, ghost, function(h) selection.SelectHandle(h, true) end))
    local members = assert(helpers.PreviewGroup(box))
    -- Exercise the order where the inherited value changes first, regardless of the Lua table layout.
    local function DeadFirst(_, previous)
        if previous == nil then return dead, true end
        if previous == dead then return ghost, true end
    end
    local ordered = mw.env.pairs
    mw.env.pairs = function(t)
        if t == members then return DeadFirst, t, nil end
        return ordered(t)
    end
    M.CheckpointHistory("Setup", "test:group")
    local steps = #M.historyUndo
    assert(selection.NudgeSelectedDelta(box, 5, 0))
    mw.env.pairs = ordered
    Position("statusText", 35, -10)
    Position("statusGhostText", 35, -10)
    assert(#M.historyUndo == steps + 1 and M.Undo(), "the group did not move in one undo step")
    assert(mw.env.MSUF_DB.player.statusTextOffsetX == 30 and mw.env.MSUF_DB.player.statusGhostTextOffsetX == nil)
end
if only == nil or only == 6 then
    local ui, box = OpenEditor("unit", "player")
    local conf = mw.env.MSUF_DB.player
    conf.statusDeadTextEnabled, conf.statusGhostTextEnabled = true, true
    conf.statusTextAnchor, conf.statusGhostTextAnchor = "CENTER", "CENTER"
    conf.statusTextOffsetX, conf.statusTextOffsetY = 0, 0
    conf.statusGhostTextOffsetX, conf.statusGhostTextOffsetY = 0, 0
    box:RequestRefresh("SETTINGS") mw:RunTimers()
    On(ui, "status:statusIncomingRes", "player")
    CheckContrast(box, box.statusHandles.statusIncomingRes, box.mock.icons.statusText)
    ExerciseHistory(ui, "player", "portraitBgEnabled", function()
        local handles, visible = box.statusHandles, 0
        local slot = assert(handles.statusText._msuf2StatusSlot)
        assert(handles.statusGhostText._msuf2StatusSlot == slot, "ghost lost its overlapping hit target")
        for key, h in pairs(handles) do
            if h._msuf2StatusSlot == slot and box.mock.icons[key]:GetAlpha() > 0 then visible = visible + 1 end
        end
        assert(visible == 1, "unit status slot shows " .. visible .. " samples")
    end)
end
if only == nil or only == 6 then
    local ui, box = OpenEditor("group", "party")
    On(ui, "Whole group", "party")
    ui:SelectPart("Whole group") mw:RunTimers()
    local conf = M.GroupPage.Conf("party")
    local function GrowthButtons()
        local buttons = {}
        local segment = assert(ui.unitEditorWidgets["menu2.gf_layout.group.field.growth"])
        assert(segment._msuf2ControlKind == "segment" and #segment.buttons == 4)
        for _, button in ipairs(segment.buttons) do buttons[button._msuf2Value] = button end
        return buttons
    end
    local function CheckGrowth()
        local buttons = GrowthButtons()
        for _, name in ipairs({ "DOWN", "LEFT", "UP", "RIGHT" }) do
            assert(buttons[name]._msuf2Active == (name == conf.growth), "wrong active growth " .. name .. " for " .. conf.growth)
        end
    end
    CheckGrowth()
    GrowthButtons().LEFT:Click("LeftButton") mw:RunTimers()
    assert(conf.growth == "LEFT", "direction click missed party")
    CheckGrowth()
    conf.growth = "UP"
    ui:RefreshSelection() mw:RunTimers()
    CheckGrowth()
    local preview = mw.core.UFPreview
    local getLive = preview.LiveUnitData
    preview.LiveUnitData = function() return { name = "OwnName", class = "ROGUE", hp = .97 } end
    conf.showPlayer = true
    box:RequestRefresh("SETTINGS") mw:RunTimers()
    ExerciseHistory(ui, "gf_party", "showPlayer", function()
        local player = M.GroupPage.Conf("party").showPlayer ~= false
        local sample = box._msufGFCellSample
        assert(sample.player == player and (sample.name == "OwnName") == player, "party visibility still shows the wrong member")
        assert((sample.hpPct == .97) == player, "party still uses hidden player HP")
    end)
    preview.LiveUnitData = getLive
    conf = M.GroupPage.Conf("party")
    conf.showPlayer = true
    ui:SelectPart("Whole group") mw:RunTimers()
    conf.resurrectX, conf.resurrectY, conf.resurrectAnchor = 0, 0, "CENTER"
    local coincident = { "Raid Marker", "Ready Check", "Summon", "Resurrect", "Dead Text", "AFK Text", "Ghost Text", "DND Text" }
    local stack = {}
    for _, name in ipairs(coincident) do
        On(ui, name, "party")
        stack[name] = true
    end
    local function CheckSlot(want)
        local visible, count, hits = nil, 0, 0
        for _, handle in ipairs(box._msufGFRenderState.statusHandles) do
            local spec = handle._statusSpec
            if stack[spec.text] then
                hits, stack[spec.text] = hits + 1, handle
                assert(handle:IsShown(), spec.text .. " lost its hit area")
                assert(not handle._label:IsShown(), "overlapping caption " .. spec.text)
                if handle._msufEngineVisual:GetAlpha() > 0 then visible, count = spec.text, count + 1 end
            end
        end
        assert(hits == #coincident, "incomplete status stack")
        assert(count == 1 and (not want or visible == want), "status slot shows " .. count .. " samples, last " .. tostring(visible))
    end
    CheckSlot()
    ExerciseHistory(ui, "gf_party", "deadBgEnabled", function() CheckSlot("Raid Marker") end)
    for _, name in ipairs(coincident) do
        ui:SelectPart(name) mw:RunTimers()
        CheckSlot(name)
        box:Refresh("SETTINGS") mw:RunTimers()
        CheckSlot(name)
    end
    for _, handle in ipairs(box._handleList) do
        assert((handle.hitTop or 0) >= 0, "hidden label catches clicks above " .. handle._key)
    end
    -- The fake screen puts all eight hit rectangles under the same point.
    -- WoW sends the second press to the front button even for a hidden choice.
    local x, y, choose, choices, dragging
    local env, driver, open = mw.env, box._dragFrame, M.Widgets.OpenDropdown
    env.IsModifierKeyDown = env.IsShiftKeyDown
    env.IsAltKeyDown = function() return dragging end -- bypass the magnetic guides during the drag
    env.IsMouseButtonDown = function() return true end
    env.GetCursorPosition = function() return x, y end
    for _, h in ipairs(box._handleList) do
        local left = h._statusSpec and stack[h._statusSpec.text] and 50 or 300
        h.GetRect = function() return left, 50, 16, 16 end
        h.GetEffectiveScale = function() return 2 end
        if left == 50 then
            -- The fake client does not resolve anchors. A centered handle's
            -- screen edges must follow SetPoint for the geometry-based write.
            h.GetLeft = function(self)
                return (box._mock:GetWidth() - self:GetWidth()) / 2 + select(4, self:GetPoint(1))
            end
            h.GetBottom = function(self)
                return (box._mock:GetHeight() - self:GetHeight()) / 2 + select(5, self:GetPoint(1))
            end
            h.GetTop = function(self) return self:GetBottom() + self:GetHeight() end
        end
        h._msufPreviewSnapInsetX, h._msufPreviewSnapInsetY = 0, 0
    end
    M.Widgets.OpenDropdown = function(owner, rows, current, action)
        choose, choices = action, {}
        for _, item in ipairs(rows) do choices[item.value] = true end
        return open(owner, rows, current, action)
    end
    for _, name in ipairs(coincident) do
        local target = stack[name]
        local top = stack[name == "DND Text" and "Dead Text" or "DND Text"]
        local function Fire(event, down) World.FireScript(top, event, "LeftButton", down) end
        x, y, choose = 110, 110, nil
        Fire("OnMouseDown") Fire("OnClick", true)
        Fire("OnMouseUp") Fire("OnClick", false)
        assert(choose and choices[target], "picker missed " .. name)
        M.Widgets.CloseDropdown()
        choose(target) mw:RunTimers()
        assert(box._selectedHandle == target and ui.inspectedKey == name, "wrong choice for " .. name)
        CheckSlot(name)
        -- A bound setting leaves a scoped cursor. The next movement must
        -- not be silently folded into that change on release.
        local old = M.GroupPage.Conf("party").deadBgEnabled
        M.CaptureHistory("Party toggle", "test:party:toggle", function()
            M.GroupPage.Conf("party").deadBgEnabled = not old
        end, "gf_party.deadBgEnabled")
        local count = M.GetHistoryState().undoCount
        if name == coincident[1] then
            World.FireScript(box, "OnKeyDown", "RIGHT") mw:RunTimers()
            assert(M.GetHistoryState().undoCount == count + 1, "arrow after scoped setting lost undo")
            M.historyControls.undo:Click("LeftButton") mw:RunTimers()
            assert((M.GroupPage.Conf("party")[target._statusSpec.x] or 0) == 0, "arrow undo missed the selected icon")
            -- Arm the overlapping target again after restoring history.
            Fire("OnMouseDown") Fire("OnMouseUp")
            M.Widgets.CloseDropdown()
            choose(target) mw:RunTimers()
        end
        Fire("OnMouseDown") Fire("OnClick", true) Fire("OnDragStart")
        assert(driver._handle == target, "top control stole " .. name)
        dragging = true
        local scale = target._previewWriteScale * target._dragScale
        x, y = x + 23 * scale, y + 5 * scale
        World.FireScript(driver, "OnUpdate", .016)
        Fire("OnDragStop") Fire("OnMouseUp") Fire("OnClick", false) mw:RunTimers()
        local function CheckMove(moved)
            local settings = M.GroupPage.Conf("party")
            for _, h in pairs(stack) do
                local spec, shifted = h._statusSpec, moved and h == target
                assert((settings[spec.x] or 0) == (shifted and 23 or 0) and (settings[spec.y] or 0) == (shifted and 5 or 0),
                    "dragging " .. name .. " left wrong offsets for " .. spec.text)
            end
        end
        dragging = false
        CheckMove(true)
        assert(M.GetHistoryState().undoCount == count + 1, "drag after scoped setting lost undo " .. name)
        assert(target._msufEngineVisual:GetAlpha() > 0, "dragged sample missing " .. name)
        M.historyControls.undo:Click("LeftButton") mw:RunTimers()
        CheckMove(false)
        assert(M.GroupPage.Conf("party").deadBgEnabled == not old, "undo reverted the preceding control " .. name)
        CheckSlot(name)
    end
    M.Widgets.OpenDropdown = open
    -- Drag across the midpoint between two anchors. The user's chosen
    -- corner remains the reference for the fields, including after redo.
    On(ui, "Leader", "party")
    ui:SelectPart("Leader") mw:RunTimers()
    local crown
    for _, h in ipairs(box._msufGFRenderState.statusHandles) do
        if h._statusSpec.text == "Leader" then crown = h end
    end
    local spec = assert(crown)._statusSpec
    local party = M.GroupPage.Conf("party")
    M.CaptureHistory("Size", "test:party:leader", function()
        party[spec.anchor], party[spec.x], party[spec.y], party[spec.size] = "TOPRIGHT", 0, 0, 8
    end, "gf_party." .. spec.size)
    box:Refresh("SETTINGS") mw:RunTimers()
    local function TopRight()
        return M.GroupPage.Conf("party")[spec.anchor] == "TOPRIGHT"
    end
    x, y, dragging = 610, 110, true
    for _, h in ipairs(box._handleList) do
        if h ~= crown then h.GetRect = function() return 50, 50, 16, 16 end end
    end
    World.FireScript(crown, "OnMouseDown", "LeftButton")
    assert(driver._handle == crown, "wrong target for leader drag")
    local scale = crown._previewWriteScale * crown._dragScale
    x, y = x - 38 * scale, y - 4 * scale
    World.FireScript(driver, "OnUpdate", .016)
    assert(TopRight(), "drag silently changed leader anchor")
    World.FireScript(crown, "OnMouseUp", "LeftButton") mw:RunTimers()
    local function CheckCrown(dx, dy)
        local cfg = M.GroupPage.Conf("party")
        assert(TopRight() and cfg[spec.x] == dx and cfg[spec.y] == dy and cfg[spec.size] == 8,
            "leader drag wrote " .. tostring(cfg[spec.anchor]) .. " " .. tostring(cfg[spec.x]) .. " " .. tostring(cfg[spec.y]) .. " size " .. tostring(cfg[spec.size]))
    end
    CheckCrown(-38, -4)
    assert(M.Undo()) mw:RunTimers() CheckCrown(0, 0)
    assert(M.Redo()) mw:RunTimers() CheckCrown(-38, -4)
    assert(M.Undo()) mw:RunTimers() CheckCrown(0, 0)
    -- Reusing the same native button for Raid must not write the final
    -- pointer position or the new button geometry into Raid's settings.
    local marker = stack["Raid Marker"]
    local xKey, raid = marker._statusSpec.x, M.GroupPage.Conf("raid")
    local raidX = raid[xKey]
    x, y, dragging = 110, 110, true
    World.FireScript(marker, "OnMouseDown", "LeftButton")
    x = x + 23 * marker._previewWriteScale * marker._dragScale
    World.FireScript(driver, "OnUpdate", .016)
    assert(M.GroupPage.Conf("party")[xKey] == 23 and M.IsHistoryCapturing())
    assert(ui:SetScope("raid")) mw:RunTimers()
    assert(not driver._handle and not M.IsHistoryCapturing(), "drag survived the party tab")
    World.FireScript(marker, "OnDragStop", "LeftButton")
    assert(M.GroupPage.Conf("raid")[xKey] == raidX and M.GroupPage.Conf("party")[xKey] == 23, "scope switch moved the wrong marker")
    dragging = false
    assert(M.Undo()) mw:RunTimers()
    assert((M.GroupPage.Conf("party")[xKey] or 0) == 0, "scope switch lost party marker undo")
    assert(ui:SetScope("party")) mw:RunTimers()
    ui:SelectPart("Resurrect") mw:RunTimers()
    M.GroupPage.Set("party", "resurrectX", 44, "visual")
    box:Refresh("SETTINGS") mw:RunTimers()
    for _, key in ipairs({ "resurrectIcon", "raidMarker" }) do
        local h = assert(HandleOf(box, "group", "status_" .. key))
        assert(h._msufEngineVisual:GetAlpha() > 0, "separated sample still concealed " .. key)
    end
    -- "Scale indicators with frame dimensions": the engine draws a saved offset times the resize ratio, and the icon stays where
    -- it was dropped at every frame scale.
    marker = assert(HandleOf(box, "group", "status_raidMarker"))
    M.GroupPage.Set("party", "autoScaleIndicatorsOnResize", true, "rebuild")
    M.GroupPage.Set("party", "frameScaleMode", "manual", "rebuild")
    for _, percent in ipairs({ 100, 60, 150 }) do
        M.GroupPage.Set("party", "frameScaleManual", percent, "rebuild")
        box:Refresh("SETTINGS") mw:RunTimers()
        local function Drawn() return box._mock._cell.MSUFSpec.status.raidMarker.x end
        local from = Drawn()
        x, y, dragging = 110, 110, true
        World.FireScript(marker, "OnMouseDown", "LeftButton")
        assert(driver._handle == marker, "wrong target for the marker drag")
        x = x + 40 * marker._dragScale
        World.FireScript(driver, "OnUpdate", .016)
        World.FireScript(marker, "OnMouseUp", "LeftButton") mw:RunTimers()
        dragging = false
        local moved, unit = (Drawn() - from) * marker._previewScale, marker._previewScale
        assert(math.abs(moved - 40) <= unit, ("frame scale %d%%: the marker was dragged 40 px and lands %.1f px on"):format(percent, moved))
    end
end
if only == nil or only == 7 then
    local ui, box = OpenEditor("group", "party")
    local env, mock, x, y = mw.env, box._mock, 0, 0
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return true end
    env.UIParent:SetScale(.6)
    local window = M.frame:GetScale()
    local cfg, registry = M.EnsureDB().gf_party.spellIndicators, M.GroupPage.GF().SpellIndicators
    for spec, list in pairs(registry.TrackableAuras) do
        if #list >= 3 and (not cfg.spec or cfg.spec == "auto" or spec < cfg.spec) then cfg.spec = spec end
    end
    cfg.enabled, cfg.specs, cfg.sortOrder = true, {}, nil
    M.SyncExternalHistoryState()
    On(ui, "Whole group", "party")
    On(ui, "Spell indicators", "party")
    ui:SelectPart("Spell indicators") mw:RunTimers()
    -- The preview frame at 900, 500 and 240 x 90 in its own units.
    function mock:GetLeft() return 900 end
    function mock:GetRight() return 1140 end
    function mock:GetBottom() return 500 end
    function mock:GetTop() return 590 end
    function mock:GetWidth() return 240 end
    function mock:GetHeight() return 90 end
    local function Tile()
        for _, frame in ipairs(mw.world.widgets.frames) do
            if frame._trackable and frame._auraName and frame._slot == 1 and frame:IsShown() then return frame end
        end
        error("no spell tile")
    end
    local function Order()
        local names = {}
        for i, info in ipairs(Tile()._trackable) do names[i] = info.name end
        return table.concat(names, ",")
    end
    local function Cursor(mx, my) x, y = mx * mock:GetEffectiveScale(), my * mock:GetEffectiveScale() end
    local function Placed(tile)
        local spec = M.EnsureDB().gf_party.spellIndicators.specs[tile._specKey]
        return spec and spec[tile._auraName] and spec[tile._auraName].placed
    end
    for _, scale in ipairs({ .65, window, 1, 1.3 }) do
        M.frame:SetScale(scale)
        local tile, order = Tile(), Order()
        x, y = 10, 10
        World.FireScript(tile, "OnMouseDown", "LeftButton")
        Cursor(1020, 545)
        World.FireScript(tile, "OnUpdate", .016)
        World.FireScript(tile, "OnUpdate", .016)
        assert(box._spellDropGuide:IsShown() and box._spellDropGuide._dropInside == true, "menu scale " .. scale .. ": the guide misses the frame's center")
        World.FireScript(tile, "OnMouseUp", "LeftButton") mw:RunTimers()
        local placed = assert(Placed(tile), "menu scale " .. scale .. ": the drop placed nothing")
        assert(placed.anchor == "CENTER" and placed.x == 0 and placed.y == 0,
            "menu scale " .. scale .. ": placed at " .. tostring(placed.anchor) .. " " .. tostring(placed.x) .. " " .. tostring(placed.y))
        assert(Order() == order, "menu scale " .. scale .. ": the drop changed the spell order")
        assert(M.Undo()) mw:RunTimers()
        local Drop = M.GroupPreview.DropSpellIndicatorAtCursor
        for _, point in ipairs({ { 899, 545 }, { 1141, 545 }, { 1020, 499 }, { 1020, 591 } }) do
            Cursor(point[1], point[2])
            local dropped, why = Drop(tile._specKey, tile._auraName)
            assert(not dropped and why == "outside-frame", "menu scale " .. scale .. ": a point beside the frame took the drop")
        end
        Cursor(1120, 585)
        assert(Drop(tile._specKey, tile._auraName) and Placed(tile).anchor == "TOPRIGHT", "menu scale " .. scale .. ": wrong corner")
        assert(M.Undo()) mw:RunTimers()
    end
    -- The engine draws a placement times Icon scale and, when asked, the frame's resize ratio: the tile still lands centered.
    do
        local tile, point = Tile(), M.GroupPreviewSpecs.ANCHOR_FRAC
        for _, case in ipairs({ { 50 }, { 100 }, { 200 }, { 200, 60 }, { 100, 60, "bar" } }) do
            local party = M.GroupPage.Conf("party")
            party.spellIndicators.iconScale = case[1]
            party.autoScaleIndicatorsOnResize = case[2] ~= nil
            party.frameScaleMode, party.frameScaleManual = case[2] and "manual" or "off", case[2] or 100
            party.spellIndicators.specs = { [tile._specKey] = { [tile._auraName] = case[3]
                and { enabled = true, placed = { type = "bar", size = 12, barWidth = 60, anchor = "CENTER", x = 0, y = 0 } } } }
            mw.core.GF.InvalidateCompiledSpecs()
            box:Refresh("SETTINGS") mw:RunTimers()
            Cursor(1100, 560)
            assert(M.GroupPreview.DropSpellIndicatorAtCursor(tile._specKey, tile._auraName)) mw:RunTimers()
            local placed
            for _, item in ipairs(mw.core.GF.CompileSpellIndicators(M.GroupPage.Conf("party"), "party").items) do
                if item.specKey == tile._specKey and item.auraName == tile._auraName then placed = item.placed end
            end
            local zoom, at = box._mockScale or box._mockAutoScale, point[placed.anchor]
            local atX = 900 + at[1] * 240 + (placed.x - (at[1] - .5) * (case[3] and placed.barWidth or placed.size)) * zoom
            local atY = 500 + at[2] * 90 + (placed.y - (at[2] - .5) * placed.size) * zoom
            assert(math.abs(atX - 1100) <= zoom and math.abs(atY - 560) <= zoom, ("Icon scale %d%%, frame scale %s: the %s lands %.1f, %.1f px beside the cursor")
                :format(case[1], tostring(case[2]), placed.type, atX - 1100, atY - 560))
            assert(M.Undo()) mw:RunTimers()
        end
        local party = M.GroupPage.Conf("party")
        party.spellIndicators.iconScale, party.autoScaleIndicatorsOnResize, party.frameScaleMode = 100, false, "off"
        party.spellIndicators.specs = {}
        M.SyncExternalHistoryState()
        mw.core.GF.InvalidateCompiledSpecs()
        box:Refresh("SETTINGS") mw:RunTimers()
    end
    env.IsAltKeyDown = function() return true end -- free drag, no snap
    env.IsModifierKeyDown = env.IsShiftKeyDown
    for _, key in ipairs({ "nameText", "hpTextCenter" }) do
        for _, scale in ipairs({ .65, window, 1, 1.3 }) do
            M.frame:SetScale(scale)
            local handle = assert(HandleOf(box, "group", key), key)
            for _, h in ipairs(box._handleList) do
                h.GetRect = h ~= handle and function() return 50, 50, 16, 16 end or nil
            end
            local xKey, yKey = M.TextSlotOffsetKeys(handle._cfgTextKind, handle._cfgTextSlot)
            local conf, unit = M.GroupPage.Conf("party"), mock:GetEffectiveScale()
            local cfgX, cfgY, zoom = conf[xKey] or 0, conf[yKey] or 0, handle._previewScale or mock._previewScale
            local _, _, _, startX, startY = handle:GetPoint(1)
            local label = key .. " at menu scale " .. scale
            x, y = 610, 410
            World.FireScript(handle, "OnMouseDown", "LeftButton")
            assert(box._dragFrame._handle == handle, label .. ": not dragged")
            x, y = x + 200, y - 50
            World.FireScript(box._dragFrame, "OnUpdate", .016)
            local _, _, _, atX, atY = handle:GetPoint(1)
            World.FireScript(handle, "OnMouseUp", "LeftButton") mw:RunTimers()
            conf = M.GroupPage.Conf("party")
            assert(math.abs(((conf[xKey] or 0) - cfgX) * zoom * unit - 200) <= zoom * unit
                and math.abs(((conf[yKey] or 0) - cfgY) * zoom * unit + 50) <= zoom * unit,
                label .. ": saved " .. tostring(conf[xKey]) .. ", " .. tostring(conf[yKey]))
            assert(math.abs((atX - startX) * unit - 200) <= zoom * unit and math.abs((atY - startY) * unit + 50) <= zoom * unit,
                label .. ": the text left the cursor")
            assert(M.Undo()) mw:RunTimers()
            conf = M.GroupPage.Conf("party")
            assert((conf[xKey] or 0) == cfgX and (conf[yKey] or 0) == cfgY, label .. ": one Undo left the text moved")
        end
    end
end
print(("PASS editor preview selection: list tool and scope tabs, dispel samples, part pick selects or marks: %s"):format(client))
