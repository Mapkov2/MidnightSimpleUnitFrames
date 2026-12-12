-- Usage: lua5.1 menu_editor_preview_selection_smoke.lua <root> <client> [section 1-5]
-- The unit and group editors keep their preview in step with the parts list:
--  1. The preview comes back drawn and wired after an aura list tool (Buffs, Debuffs, Spell indicators). A pick from the list
--     replaces the selection the tool held, in combat as well; Back keeps the element's own and holds nothing back for a repaint.
--  2. The same across the scope tabs the tool was left by, and for a status icon picked as the tool closes. The client's IsVisible
--     trails a Show by a frame (Preview_API RequestRefresh says so): the fake world models that for everything below the preview
--     column until the next timers run, so no code may ask it in that click.
--  3. The Dispel parts paint their sample effect while they are inspected, however they were reached (a list pick, a preview click),
--     and let it go when another part is picked (in combat, or by a click on a text slot, too); a chip click stays the user's choice.
--  4. The layer chip: a layer that is off opens the part that switches it on, the sample shows from there; a layer that is on is
--     shown and hidden by the chip without any part inspected.
--  5. A part pick selects its element in the preview as a handle click does; a part with no handle of its own leaves no stale
--     selection behind and marks the region it draws on, named for the part; picking a handle part takes the mark away. The mark
--     is a child of the frame it marks and finds its region again after a repaint, and moves onto a fill drawn after the pick; a bar
--     with no size is not marked.
local root, client, only = ...
assert(root and client, "usage: <root> <client> [section 1-5]")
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
    return mark and mark:IsShown() and mark.label:GetText() or nil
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
local function Chip(kind, box, key)
    for _, chip in ipairs((kind == "unit" and box.layerButtons or box._layerButtons) or {}) do
        if (chip._layerKey or chip.key) == key then return chip end
    end
end

-- 1. The list tool. (Spell indicators edits its spells in the part itself and opens no list tool.)
local TOOLS = { unit = { { "player", "Buffs" }, { "player", "Debuffs" } }, group = { { "party", "Buffs" }, { "party", "Debuffs" } } }
for _, kind in ipairs((only == nil or only == 1) and { "unit", "group" } or {}) do
    for _, case in ipairs(TOOLS[kind]) do
        local scope, key = case[1], case[2]
        local ui, box = OpenEditor(kind, scope)
        if kind == "group" then On(ui, "Whole group", scope) end
        ui:SelectPart(key) mw:RunTimers()
        assert(SceneDrawn(kind, box), kind .. " " .. key .. ": the preview is not drawn before the list opens")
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
    ui:SelectPart(info.symbol) mw:RunTimers()
    assert(Painted("_msufSceneDispelSymbol"), kind .. ": " .. info.symbol .. " picked, no symbol sample")
    assert(MarkText(box) == M.Tr(info.symbol), kind .. ": " .. info.symbol .. " paints its sample, the mark says " .. tostring(MarkText(box)))
    assert(not Painted("_msufSceneDispelOverlay"), kind .. ": the overlay sample stayed after another part was picked")
    ui:SelectPart(info.other) mw:RunTimers()
    assert(not Painted("_msufSceneDispelSymbol"), kind .. ": the symbol sample stayed after another part was picked")
    -- a click on an element in the preview inspects its part without a list pick: the sample goes with the part it belonged to
    ui:SelectPart(info.overlay) mw:RunTimers()
    assert(Painted("_msufSceneDispelOverlay"), kind .. ": " .. info.overlay .. " picked again, no overlay sample")
    assert(M.PreviewSelectionBar.SelectHandle(box, assert(HandleOf(box, kind, info.handleKey)), "click"))
    mw:RunTimers()
    assert(ui.inspectedKey == info.handle, kind .. ": a click on " .. info.handle .. " inspects " .. tostring(ui.inspectedKey))
    assert(not Painted("_msufSceneDispelOverlay"), kind .. ": the overlay sample stayed after a preview click on another element")
    -- a chip click is the user's own choice: it stays when the part is left
    local visible = kind == "unit" and box.layerVisibility or M.gfPreviewLayerVisible
    visible.dispelOverlay = true
    ui:SelectPart(info.overlay) mw:RunTimers() ui:SelectPart(info.other) mw:RunTimers()
    assert(visible.dispelOverlay == true, kind .. ": a layer the user switched on went away with the part")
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

-- 4. The layer chip.
for _, kind in ipairs((only == nil or only == 4) and { "unit", "group" } or {}) do
    -- The layer chip: an effect that is switched off cannot be shown, so the chip opens the part that switches it on; the sample
    -- shows from there. Once it is on, the chip shows and hides it without any part inspected.
    local info = DISPEL[kind]
    local ui, box = OpenEditor(kind, info.scope)
    if kind == "group" then On(ui, info.whole, info.scope) end
    local frame = Frame(kind, box)
    local function Painted() local r = frame._msufSceneDispelOverlay return r ~= nil and r:IsShown() end
    local chip = assert(Chip(kind, box, "dispelOverlay"), kind .. ": no dispel overlay chip")
    ui:SelectPart(info.other) mw:RunTimers()
    chip:GetScript("OnClick")(chip, "LeftButton") mw:RunTimers()
    assert(ui.inspectedKey == "Dispel", kind .. ": the chip of a layer that is off opened " .. tostring(ui.inspectedKey))
    On(ui, info.overlay, info.scope)
    assert(Painted(), kind .. ": the cleanse overlay was switched on from its chip and paints nothing")
    ui:SelectPart(info.other) mw:RunTimers()
    assert(not Painted(), kind .. ": the sample stayed after its part was left")
    chip:GetScript("OnClick")(chip, "LeftButton") mw:RunTimers()
    assert(Painted(), kind .. ": the chip of a layer that is on paints nothing")
    ui:SelectPart(info.whole) mw:RunTimers()
    assert(Painted(), kind .. ": the sample the chip showed went away with a part pick")
    chip:GetScript("OnClick")(chip, "LeftButton") mw:RunTimers()
    assert(not Painted(), kind .. ": the chip did not hide the sample again")
end

-- 5. A part pick selects in the preview; no handle: no stale selection, a named mark.
local MARKS = {
    unit = { scope = "player", handle = "HP Text", handleKey = "hp", marks = { "Whole frame", "Health", "Power", "Absorb and heal prediction",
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
print(("PASS editor preview selection: list tool and scope tabs, dispel samples, part pick selects or marks: %s"):format(client))
