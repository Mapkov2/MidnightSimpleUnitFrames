-- Usage: lua5.1 menu_editor_preview_selection_smoke.lua <root> <client> [section 1-3]
-- The unit and group editors keep their preview in step with the parts list:
--  1. Back from an aura list tool (Buffs, Debuffs, Spell indicators) brings the preview back drawn: the client's IsVisible trails
--     a parent's Show by a frame, so nothing may ask it while the column comes back (the fake world models that here).
--  2. The Dispel parts paint their sample effect while they are inspected and let it go when another part is picked; a chip click
--     stays the user's choice.
--  3. A part pick selects its element in the preview as a handle click does; a part with no handle of its own leaves no stale
--     selection behind and marks the region it draws on, named for the part; picking a handle part takes the mark away.
local root, client, only = ...
assert(root and client, "usage: <root> <client> [section 1-3]")
only = tonumber(only)
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw, M
local lagging = false
local function ChainShown(frame)
    while frame do
        if not frame:IsShown() then return false end
        frame = frame:GetParent()
    end
    return true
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
    -- The client's visibility: shown with every parent, except inside a Show that is still running.
    local probe = mw.env.CreateFrame("Frame")
    getmetatable(probe).__index.IsVisible = function(self) return not lagging and ChainShown(self) end
end

-- The fake does not cascade OnShow / OnHide to children: the preview box hears its column the way the client tells it.
local function CascadeColumn(column, box)
    local hide, show = column.Hide, column.Show
    function column:Hide()
        local was = ChainShown(box)
        hide(self)
        if was then World.FireScript(box, "OnHide") end
    end
    function column:Show()
        local was = ChainShown(box)
        lagging = true
        show(self)
        if not was and ChainShown(box) then World.FireScript(box, "OnShow") end
        lagging = false
    end
end

local function OpenEditor(kind, scope)
    Boot()
    assert(M.Open("home")) mw:RunTimers()
    assert(M.Open(kind == "unit" and "uf_" .. scope or scope)) mw:RunTimers()
    local ui = assert(M.cache[kind == "unit" and "uf_editor" or "gf_editor"].editorUI)
    ui.body:SetSize(1250, 540) ui.inspectorPanel:SetSize(380, 470) ui:Layout() mw:RunTimers()
    return ui, kind == "unit" and ui.unitBox or ui.groupBox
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

-- 1. Back from an aura list tool.
local TOOLS = { unit = { { "player", "Buffs" }, { "player", "Debuffs" } }, group = { { "party", "Buffs" }, { "party", "Spell indicators" } } }
for _, kind in ipairs((only == nil or only == 1) and { "unit", "group" } or {}) do
    for _, case in ipairs(TOOLS[kind]) do
        local scope, key = case[1], case[2]
        local ui, box = OpenEditor(kind, scope)
        CascadeColumn(ui.previewColumn, box)
        if kind == "group" then On(ui, "Whole group", scope) end
        ui:SelectPart(key) mw:RunTimers()
        assert(SceneDrawn(kind, box), kind .. " " .. key .. ": the preview is not drawn before the list opens")
        assert(M.AuraLists.Open(ui.scope, key), kind .. " " .. key .. ": the list tool would not open") mw:RunTimers()
        assert(not SceneDrawn(kind, box), kind .. " " .. key .. ": the preview still draws behind the list tool")
        ui.auraListTool.back:Click("LeftButton") mw:RunTimers()
        assert(SceneDrawn(kind, box), kind .. " " .. key .. ": the preview stayed bare after Back from the list tool")
        assert(ui.inspectedKey == key, kind .. " " .. key .. ": Back left the part")
    end
end

-- 2. The Dispel parts paint their sample while inspected.
local DISPEL = {
    unit = { scope = "player", overlay = "Dispel", symbol = "Dispel Symbol", other = "Health", whole = "Whole frame" },
    group = { scope = "party", overlay = "Dispel Overlay", symbol = "Dispel Symbol", other = "Health", whole = "Whole group" },
}
for _, kind in ipairs((only == nil or only == 2) and { "unit", "group" } or {}) do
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
    -- a chip click is the user's own choice: it stays when the part is left
    local visible = kind == "unit" and box.layerVisibility or M.gfPreviewLayerVisible
    visible.dispelOverlay = true
    ui:SelectPart(info.overlay) mw:RunTimers() ui:SelectPart(info.other) mw:RunTimers()
    assert(visible.dispelOverlay == true, kind .. ": a layer the user switched on went away with the part")
end

-- 3. A part pick selects in the preview; no handle: no stale selection, a named mark.
local MARKS = {
    unit = { scope = "player", handle = "HP Text", handleKey = "hp", marks = { "Whole frame", "Health", "Power", "Absorb and heal prediction",
        "Borders and highlights" }, plain = "Opacity" },
    group = { scope = "party", handle = "Buffs", handleKey = "buff", marks = { "Whole group", "Health", "Heal Prediction", "Absorb (negative)",
        "Absorb (positive)", "Highlights" }, plain = "Opacity" },
}
for _, kind in ipairs((only == nil or only == 3) and { "unit", "group" } or {}) do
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
    -- a part that draws nothing right now (it is off) still marks its bar, and says so
    local frame = Frame(kind, box)
    for _, name in ipairs({ "healPredictionBar", "incomingHealBar", "absorbBar", "healAbsorbBar" }) do frame[name]:Hide() end
    ui:SelectPart(info.marks[4]) mw:RunTimers()
    local offText = M.Tr(info.marks[4]) .. " (off)"
    assert(MarkText(box) == offText, kind .. ": " .. info.marks[4] .. " is not drawn, the mark does not say so: " .. tostring(MarkText(box)))
    ui:SelectPart(info.marks[2]) mw:RunTimers()
    ui:SelectPart(info.plain) mw:RunTimers()
    assert(box._selectedHandle == nil and MarkText(box) == nil, kind .. ": " .. info.plain .. " is settings only: nothing is marked or selected")
end
print(("PASS editor preview selection: Back from list tools, dispel samples with the part, part pick selects or marks: %s"):format(client))
