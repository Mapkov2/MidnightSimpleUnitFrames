-- menu_entry_view_reuse_smoke.lua <root> <flavor> <fonts|auras|textures|selectors|groups> [unit]
-- Drive the contextual entry points with the real builders and lifecycle. The unit and group routes land in the 8.0 editor:
-- a preview handle or a parts-list pick must select its own part, and repeating either must not grow the editor.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor, route, unit = arg[2] or "Mainline", assert(arg[3]), arg[4] or "player"
local tests = arg[0]:gsub("\\", "/"):match("^(.*)/") or "."
local Open = assert(loadfile(tests .. "/menu_entry_view_world.lua"))()
local Rows = assert(loadfile(tests .. "/menu_editor_unit_rows.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true })
local M, core, env = mw.M, mw.core, mw.env
local values, pageKey, visit, scope, ui
local function Settle()
    mw:RunTimers()
    M.Theme.StopAllMenuAnimations()
end
local function Count()
    local regions = 0
    for _, frame in ipairs(mw.world.widgets.frames) do regions = regions + #frame.regions end
    return mw:Frames(), regions
end
local function SlotKey(slot) return "texLayer" .. (slot == 1 and "" or slot) .. "CustomTexturePath" end
if route == "fonts" then
    values, pageKey = { "player", "shared" }, "opt_fonts"
    local anchor = env.CreateFrame("Button", nil, mw.win)
    visit = function(fontScope)
        M.CloseTextQuickSettings()
        -- Opening a text's colors saves nothing: the Fonts page keeps its own scope (each color target names fontScope itself).
        local saved = M.GlobalPage.CurrentFontScope()
        assert(M.OpenTextQuickSettings(anchor, { textSettings = { scope = fontScope, kind = "name" } }))
        assert(M.GlobalPage.CurrentFontScope() == saved, "quick settings wrote the saved font scope")
        assert(M.SelectPage(pageKey) ~= false)
        M.CloseTextQuickSettings()
    end
else
    assert(route == "auras" or route == "textures" or route == "selectors" or route == "groups", "unknown route")
    local group = route == "groups"
    scope = group and (unit == "player" and "party" or unit) or unit
    pageKey = group and "gf_editor" or "uf_editor"
    if route == "textures" or route == "selectors" then
        local conf = M.EnsureDB()[unit]
        conf.texLayerEnabled, conf.texLayer2Enabled, conf.texLayer3Enabled = true, true, true
    end
    ui = Rows.Open(mw, scope)
    assert(M.activeKey == pageKey, "the " .. scope .. " editor is not the active page")
    if group then values = { "buffs", "debuffs", "externals" }
    elseif route == "auras" then values = { "buff", "debuff", "custom1", "custom2", "custom3", "custom4" }
    else values = { 1, 2, 3 } end
    if unit == "pet" and route == "auras" then table.remove(values) end
    local handleKey = { buff = "auraBuffs", debuff = "auraDebuffs", custom1 = "auraCustom1", custom2 = "auraCustom2",
        custom3 = "auraCustom3", custom4 = "auraCustom4", [1] = "texLayer", [2] = "texLayer2", [3] = "texLayer3" }
    local groupHandle = { buffs = "buff", debuffs = "debuff", externals = "external" }
    -- The group editor swaps the shared Auras part for the lane part of the clicked handle.
    local groupPart = { buffs = "Buffs", debuffs = "Debuffs", externals = "Externals" }
    local landed = {}
    visit = function(value)
        local expected
        if route == "selectors" then
            expected = assert(Rows.Find(ui, unit .. "." .. SlotKey(value)), "texture slot has no setting").key
            assert(ui:SelectPart(expected, true), "the parts list did not select " .. expected)
        elseif group then
            local box = assert(ui.groupBox, "group preview missing")
            local handle = assert(box._handles[groupHandle[value]], "group handle missing: " .. value)
            expected = assert(ui.partByKey[groupPart[value]], "the group editor has no part for " .. value).key
            assert(M.GroupPreview.OpenSection(value, box, handle), "group handle route failed")
        else
            local box = assert(core.UFPreview.active, "unit preview missing")
            local key, handle = handleKey[value], nil
            for _, candidate in ipairs(box.handles) do if candidate._key == key then handle = candidate end end
            local _, part = M.EditorPreview.PartForHandle(assert(handle, "preview handle missing: " .. key))
            expected = assert(part, "unit handle has no editor part: " .. key)
            assert(core.UFPreviewViewHandles.OpenPreviewHandleSettings(handle, "click"), "unit handle route failed")
        end
        assert(ui.inspectedKey == expected and ui.scope == scope, route .. " route lost " .. tostring(expected))
        assert(landed[value] == nil or landed[value] == expected, route .. " route moved " .. tostring(value))
        landed[value] = expected
    end
end
-- Warm every finite view, including its focused lazy section and preview pools.
local entries, seen = {}, {}
for _ = 1, 2 do
    for _, value in ipairs(values) do
        visit(value)
        Settle()
        entries[value] = assert(M.cache[pageKey], "page entry missing")
        seen[value] = ui and ui.inspectedKey or value
    end
end
if ui then
    local parts = {}
    for _, value in ipairs(values) do
        assert(not parts[seen[value]], route .. " routes " .. tostring(value) .. " into the part of another view: " .. seen[value])
        parts[seen[value]] = true
    end
end
local frames, regions = Count()
local retained = true
for _ = 1, 4 do
    for _, value in ipairs(values) do
        visit(value)
        Settle()
        retained = retained and M.cache[pageKey] == entries[value]
    end
end
local afterFrames, afterRegions = Count()
assert(afterFrames == frames and afterRegions == regions,
    route .. ": repeated entry grew " .. (afterFrames - frames) .. " frames / " .. (afterRegions - regions) .. " regions")
assert(retained, route .. ": discarded retained views")
M.HideSlashMenuAndMinibar(mw.win)
Settle()
if ui then
    ui = Rows.Open(mw, scope)
else
    assert(mw:OpenNativePage(pageKey) ~= false)
end
Settle()
local reopenedFrames, reopenedRegions = Count()
assert(reopenedFrames == frames and reopenedRegions == regions, route .. ": close/reopen grew widgets")
if route == "textures" or route == "selectors" then
    local conf = M.EnsureDB()[unit]
    for _, slot in ipairs(values) do
        local key = SlotKey(slot)
        local widget = Rows.Show(mw, unit, unit .. "." .. key)
        local previous = { conf.texLayerCustomTexturePath, conf.texLayer2CustomTexturePath, conf.texLayer3CustomTexturePath }
        local value = "Interface\\Icons\\K4Slot" .. slot
        widget._msuf2CommandAction.set(value)
        assert(conf[key] == value and widget._msuf2CommandAction.get() == value, "retained control wrote wrong slot")
        for other = 1, 3 do
            local otherKey = SlotKey(other)
            if other ~= slot then assert(conf[otherKey] == previous[other], "retained control overwrote another slot") end
        end
    end
end
print(string.format("menu_entry_view_reuse_smoke %s %s %s: 4 cycles + reopen, %d frames / %d regions, 0 growth",
    flavor, route, unit, frames, regions))
