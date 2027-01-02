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
-- Scrolling inside the same section doesn't move its header within the scroll child.
local header = assert(ui.headers[1])
local point, width, writes = header.SetPoint, header.SetWidth, 0
function header:SetPoint(...) writes = writes + 1 return point(self, ...) end
function header:SetWidth(...) writes = writes + 1 return width(self, ...) end
local offset = ui.scroll:GetVerticalScroll()
for i = 1, 4 do
    ui.scroll:SetVerticalScroll(offset + i)
    World.FireScript(ui.scroll, "OnVerticalScroll", offset + i)
end
assert(writes == 0, "stationary font header rewritten " .. writes .. " times")
local originalWidth = ui.width
ui.width = originalWidth - 25
World.FireScript(ui.scroll, "OnVerticalScroll", offset)
assert(header:GetWidth() == ui.width - 10 and writes == 1, "header resize lost or moved its anchor")
ui.width = originalWidth
World.FireScript(ui.scroll, "OnVerticalScroll", offset)
assert(header:GetWidth() == ui.width - 10 and writes == 2, "header did not recover its width")
header.SetPoint, header.SetWidth = point, width
-- The first heading changes at the exact row boundary, in either direction.
if ui.browsing and not ui.anyExpanded and #ui.lines > 1 then
    local second = ui.lines[2].headTop
    for _, y in ipairs({ second - 1, second, second + 1, second - 1, offset }) do
        ui.scroll:SetVerticalScroll(y)
        World.FireScript(ui.scroll, "OnVerticalScroll", y)
        local actual = ui.scroll:GetVerticalScroll()
        local index = 0
        for i, row in ipairs(ui.lines) do
            local following = ui.lines[i + 1]
            if (not following or following.headTop > actual) and row.headTop <= actual + ui.height then
                index = index + 1
                assert(ui.headers[index].item == row and ui.headers[index]:IsShown(), "wrong heading at " .. y)
            end
        end
        assert(ui.shownHeaders == index, "wrong visible header count")
    end
end
if not ui.expanded[ui.byId.player.group] then
    ui.expand:Click("LeftButton")
    mw:RunTimers()
end
for _, row in ipairs(ui.pool) do assert(not row.undo, "built inline Undo for an ordinary row") end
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
