-- Icon Skins link (PORT7 proof item 10): a skin chosen on the Icon Skins page shows in the editor's aura preview and flips the
-- gate of the editor's Icon Border & Shadow rows (M.IconSkinsPage.SkinDraws). The preview and the product style belong to the
-- aura kit (M.AurasPage.PaintSharedSample paints the editor's shared sample through A3.IconSkins.AttachPreview; ProductIconStyle
-- is what the Icon Skins page's samples read); the rows are Specs_AurasStyling's, gated by SkinDraws.
--   lua menu_icon_skins_editor_link_smoke.lua <root> <client>
local root, client = ...
assert(root and client, "usage: menu_icon_skins_editor_link_smoke.lua <root> <client>")
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target = true, player = true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
local Parts, Specs, Page = assert(M.AurasParts), assert(M.EditorSpecs), assert(M.IconSkinsPage)
local Model, Skins = Parts.Model, assert(mw.core.MSUF_Auras3 and mw.core.MSUF_Auras3.IconSkins, "the skin engine is not loaded")
local CUSTOM, DEFAULT = Skins.CUSTOM, "DEFAULT"

local ui = assert(M.EditorPilot.Open("all frames"))
mw:RunTimers()

-- The editor's row of one aura type: its control id ends with the token below the page's style tree.
local function StyleRow(kind, token)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.settings) do
            if row.page == "auras3_styling" and row.prepareValue == kind and row.control:sub(-#token) == token then return row end
        end
    end
    error(client .. ": the editor has no " .. token .. " row for " .. kind)
end

-- What the editor's shared sample hands the native icon painter for one aura type.
local function PreviewStyle(kind)
    local painted
    local bench = {
        Paint = function(_, _, _, _, style) painted = style return 32, 32 end,
        Fit = function() end,
    }
    M.AurasPage.PaintSharedSample(bench, kind, 32)
    return assert(painted, client .. ": the editor's aura preview painted no icon style for " .. kind)
end

local KIND = "buff"
Model.WriteSharedAppearanceBool(KIND, "styleBorderEnabled", true)
local thickness = StyleRow(KIND, "appearance.icon-style.styleborderthickness")
local borderStyle = StyleRow(KIND, "appearance.icon-style.border-style")
local thicknessRow = assert(Specs.RowAccess(thickness, ui.scope), "no access to the Border Thickness row")
local styleRow = assert(Specs.RowAccess(borderStyle, ui.scope), "no access to the Border Style row")

-- No skin: the border rows are editable and the preview carries no skin.
Page.SelectDefault(CUSTOM)
Page.SelectProduct(KIND, DEFAULT)
mw:RunTimers()
assert(not Page.SkinDraws(KIND), client .. ": No skin must not draw the icons")
assert(thicknessRow.enabled() == true and styleRow.enabled() == true, client .. ": the border rows must be editable without a skin")
assert(PreviewStyle(KIND).skin == nil, client .. ": the editor's aura preview shows a skin although none is chosen")
assert(M.AurasPage.ProductIconStyle(KIND).skin == nil, client .. ": the Icon Skins samples read a skin although none is chosen")

-- A skin chosen as the default: the preview carries it and the border rows give way to it.
local skin
for _, item in ipairs(Skins.List()) do
    if item.value ~= CUSTOM then skin = item.value break end
end
assert(skin, client .. ": no icon skin is registered")
Page.SelectDefault(skin)
mw:RunTimers()
assert(Page.SkinDraws(KIND), client .. ": the default skin " .. skin .. " must draw the Buff icons")
assert(thicknessRow.enabled() == false and styleRow.enabled() == false,
    client .. ": the border rows stay editable while skin " .. skin .. " draws the icons")
local style = PreviewStyle(KIND)
assert(style.skin and style.skin.id == skin, client .. ": the editor's aura preview does not show skin " .. skin)
local product = M.AurasPage.ProductIconStyle(KIND)
assert(product.skin and product.skin.id == skin, client .. ": the Icon Skins samples do not read skin " .. skin)
assert(Page.SkinDraws("debuff") and PreviewStyle("debuff").skin.id == skin, client .. ": another aura type must follow the default skin")

-- An aura type set to No skin leaves the default: its preview and its rows go back, the others keep the skin.
Page.SelectProduct(KIND, CUSTOM)
mw:RunTimers()
assert(not Page.SkinDraws(KIND), client .. ": a type set to No skin must not be drawn by the default skin")
assert(thicknessRow.enabled() == true, client .. ": the border rows must be editable again for a type set to No skin")
assert(PreviewStyle(KIND).skin == nil, client .. ": the editor's aura preview keeps the default skin on a type set to No skin")
assert(PreviewStyle("debuff").skin.id == skin, client .. ": the other aura type lost the default skin")

-- Re-selecting the same skin in All Frames also restores inheritance.
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
local skinRow = StyleRow(nil, "appearance.icon-skin.default")
assert(ui:Reveal("all frames", "Auras", skinRow))
mw:RunTimers()
local picker = assert(ui.unitEditorWidgets[skinRow.key])
M.ClearHistory()
picker._msuf2OnValueChanged(skin)
mw:RunTimers()
assert(Page.ProductSkin(KIND) == DEFAULT, "All Frames did not reapply the current icon skin")
assert(M.GetHistoryState().undoCount == 1 and M.Undo())
mw:RunTimers()
assert(Page.ProductSkin(KIND) == CUSTOM and Page.DefaultSkin() == skin, "undo lost the previous per-type choice")

-- Editor to page: a write through the editor's own row (RowAccess write: one undo step, labelled like the page's click) is the
-- value the page reads and the painters draw, under the row's saved key; one Undo of the editor puts the old value back.
Page.SelectDefault(CUSTOM)
Page.SelectProduct(KIND, DEFAULT)
mw:RunTimers()
local Borders = assert(mw.core.BorderStyles, client .. ": the border style list is not loaded")
local function Saved(row)
    local value = mw.env.MSUF_DB
    for key in assert(row.savedKey, client .. ": the row names no saved key"):gmatch("[^.]+") do value = value and value[key] end
    return value
end
local function WriteThroughEditor(label, row, access, wanted, readPage, drawn)
    local old = readPage()
    assert(wanted ~= old, client .. ": " .. label .. " has nothing to change to")
    assert(access.enabled() == true, client .. ": " .. label .. " is not editable without a skin")
    M.ClearHistory()
    access.write(wanted)
    mw:RunTimers()
    assert(Saved(row) == wanted, client .. ": " .. label .. " did not write the row's saved key " .. row.savedKey)
    assert(access.get() == wanted and readPage() == wanted, client .. ": the page does not read the editor's " .. label)
    drawn(wanted)
    assert(M.GetHistoryState().undoCount == 1, client .. ": the " .. label .. " write took " .. M.GetHistoryState().undoCount .. " undo steps")
    assert(M.Undo(), client .. ": nothing to undo after the " .. label .. " write")
    mw:RunTimers()
    assert(access.get() == old and readPage() == old and M.GetHistoryState().undoCount == 0,
        client .. ": one Undo did not restore the " .. label)
    drawn(old)
end
local function Thickness() return Model.ReadSharedAppearanceNumber(KIND, "styleBorderThickness", 1, 1, 8) end
WriteThroughEditor("Border Thickness", thickness, thicknessRow, Thickness() == 3 and 4 or 3, Thickness,
    function(value)
        assert(PreviewStyle(KIND).borderThickness == value, client .. ": the editor's preview does not draw thickness " .. value)
        assert(M.AurasPage.ProductIconStyle(KIND).borderThickness == value, client .. ": the Icon Skins samples do not draw thickness " .. value)
    end)
local current, other = Model.ReadSharedAppearanceBorderStyle(KIND), nil
for _, item in ipairs(Model.BorderStyleValues()) do
    if other == nil and item.value ~= current and Borders.Normalize(item.value) == item.value then other = item.value end
end
WriteThroughEditor("Border Style", borderStyle, styleRow, assert(other, client .. ": no second border style resolves"),
    function() return Model.ReadSharedAppearanceBorderStyle(KIND) end,
    function(value)
        assert(PreviewStyle(KIND).borderTexture == Borders.Resolve(value), client .. ": the editor's preview does not draw border style " .. value)
        assert(M.AurasPage.ProductIconStyle(KIND).borderTexture == Borders.Resolve(value),
            client .. ": the Icon Skins samples do not draw border style " .. value)
    end)
print("menu_icon_skins_editor_link_smoke " .. client .. ": skin " .. skin
    .. " shows in the editor's aura preview and flips the SkinDraws gate of the Icon Border & Shadow rows; Border Thickness and Border Style"
    .. " written through the editor are read by the page and painters under the row's saved key, in one undo step")
