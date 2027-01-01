-- Undo and Redo on the Fonts page take back the value and leave the open row alone.
--   lua5.1 tools/tests/menu_font_scope_undo_smoke.lua <repoRoot> <flavor>
local root, flavor = arg[1] or ".", arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = World.InstallNativeUnitInputs })
for _, key in ipairs({ "IsShiftKeyDown", "IsControlKeyDown", "IsAltKeyDown" }) do mw.env[key] = function() return false end end
local M = mw.M
assert(mw:Select("opt_fonts") ~= false)
mw:RunTimers()
local ui = assert(M.cache.opt_fonts.fontList)
local db = M.EnsureDB()
local function Row(id)
    local item = assert(ui.byId[id], id)
    ui.scroll:SetVerticalScroll(math.max(0, item.top - 50))
    World.FireScript(ui.scroll, "OnVerticalScroll", item.top)
    for _, row in ipairs(ui.pool) do
        if row.item == item and row.frame:IsShown() then
            row.frame:Click("LeftButton")
            return mw:RunTimers()
        end
    end
    error("row not painted: " .. id)
end
local function Opacity(value)
    local field = ui.fields["text_style.opacity"]
    assert(field:IsShown() and field:IsEnabled(), "Text opacity is not offered")
    field:Click("LeftButton")
    field._msuf2OnValueChanged(value)
    M.Widgets.CloseDropdown()
    mw:RunTimers()
end
local function Step(name)
    local button = M.historyControls[name]
    assert(button:IsEnabled(), name .. " is not offered")
    button:Click("LeftButton")
    mw:RunTimers()
end
local function Check(where, player, shared)
    assert(ui.selected and ui.selected.id == "player" and ui.scope.id == "player",
        ("%s: the page shows %s, not the Player row"):format(where, ui.scope.id))
    local own = mw.core.UF.FontKeyOwned(db.player, "fontTextAlpha") and db.player.fontTextAlpha or nil
    assert(own == player and db.general.fontTextAlpha == shared, ("%s: Player %s, all frames %s"):format(
        where, tostring(own), tostring(db.general.fontTextAlpha)))
end
local shared = db.general.fontTextAlpha
Row("player")
Opacity(0.7)
Check("an edit", 0.7, shared)
local steps = M.GetHistoryState().undoCount
Step("undo")
Check("Undo", nil, shared)
Step("redo")
Check("Redo", 0.7, shared)
Step("undo")
Opacity(0.85)
Check("the next edit after Undo", 0.85, shared)
assert(M.GetHistoryState().undoCount == steps, "the open row became a step of its own")
assert(#mw.world.reported == 0, table.concat(mw.world.reported, "\n"))
print("PASS " .. flavor .. ": Undo and Redo keep the open font row")
