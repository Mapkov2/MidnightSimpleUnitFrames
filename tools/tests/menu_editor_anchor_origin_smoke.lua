-- The first-run cooldown question records a layout origin. Existing profiles
-- must be able to set the same alignment and exact origin without that prompt.
local root, client = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local mw = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world) World.InstallNativeUnitInputs(world) end })
local M, core, env = mw.M, mw.core, mw.env
local db = M.EnsureDB()
local function settle() mw:RunTimers(20000) end
-- The global anchor moved from All frames to every unit frame's Whole frame > Position (AF-B1); the player page shows it.
local scope = "player"
-- The controls install their own focus handlers after skinning the input.
do
    local function CheckFocus(box, label)
        local function Check(color, state)
            local edge = box._msuf2EditEdges[1].colorTexture
            assert(edge[1] == color[1] and edge[2] == color[2] and edge[3] == color[3], label .. ": wrong rim " .. state)
        end
        Check(M.Theme.colors.borderSoft, "before focus")
        World.FireScript(box, "OnEditFocusGained")
        Check(M.Theme.colors.accent, "while focused")
        World.FireScript(box, "OnEditFocusLost")
        Check(M.Theme.colors.borderSoft, "after blur")
    end
    CheckFocus(Rows.Show(mw, scope, "player.highlightBorderThickness").editBox, "slider")
    CheckFocus(Rows.Show(mw, scope, "player.offsetX"), "position")
    CheckFocus(Rows.Show(mw, scope, function(row)
        return row.savedKey == "player.anchorFrameName" and row.kind == "textinput"
    end), "custom anchor")
end
local ui = Rows.Open(mw, scope, "Whole frame")
local align, origin = "general.cooldownAnchorPosition", "general.cooldownAnchorLayoutY"
local function available(key)
    local _, row = Rows.Find(ui, key)
    return row and ui.mod.adapter.IsAvailable(row, scope)
end
if not core.Client.HostsCooldownManager then
    assert(not available(align) and not available(origin))
    print("OK: no global cooldown alignment on " .. client)
    return
end
local function choose(value)
    local button = Rows.Show(mw, scope, align)
    button:Click()
    assert(M.Widgets.IsDropdownOpen(button), "alignment dropdown did not open")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == button and row._msuf2Value == value and row:IsShown() then row:Click() settle() return end
    end
    error("missing " .. value)
end
local function follow()
    local toggle = Rows.Show(mw, scope, "general.anchorToCooldown")
    toggle:Click()
    settle()
end
assert(core.UF.Factory.SpawnAll())
local g = db.general
g.anchorToCooldown, g.cooldownAnchorPosition, g.cooldownAnchorLayoutY = false, nil, nil
db.player.offsetY, db.target.offsetY = -180, -180
db.focustarget.anchorToUnitframe, db.focustarget.anchorFrameName = "GLOBAL", nil
db.focustarget.offsetX, db.focustarget.offsetY = 260, 180
ui:RefreshSelection()
assert(not available(align) and not available(origin))
follow()
assert(g.anchorToCooldown and available(align), "turning on the global anchor offered no alignment")
assert(not available(origin) and g.cooldownAnchorLayoutY == nil, "opening the frame page changed a legacy layout")
do
    local part, row = Rows.Find(ui, align)
    local section = M.UnitEditorHomes.SectionOf(ui.homes, part, row)
    assert(section and section.home.key == "Whole frame" and section.name == "Position", "the alignment left Whole frame > Position")
    assert(not ui.basicButton:IsShown() and not ui.allButton:IsShown(), "a frame page shows a Basics/Customize tab again")
end
choose("CENTER")
assert(g.cooldownAnchorLayoutY == -180 and g.cooldownAnchorLayoutPlayerY == 0 and g.cooldownAnchorLayoutTargetY == 0)
assert(M.Undo() and not g.cooldownAnchorPosition and not g.cooldownAnchorLayoutY, "undo left a generated origin")
assert(M.Redo() and g.cooldownAnchorLayoutY == -180)
settle()
local input = Rows.Show(mw, scope, origin)
input:SetFocus()
input:SetText("-167,5")
World.FireScript(input, "OnEnterPressed")
settle()
assert(g.cooldownAnchorLayoutY == -167.5 and db.player.offsetY == -180 and db.target.offsetY == -180)
local spec = core.UF.Config.CompileSpec("focustarget", {})
assert(spec.anchorFrameName == "EssentialCooldownViewer" and spec.point == "CENTER" and spec.relativePoint == "CENTER")
assert(spec.x == 260 and spec.y == 347.5, "Modern Raid UI Focus Target could not be positioned")
assert(M.Undo() and g.cooldownAnchorLayoutY == -180 and g.cooldownAnchorPosition == "CENTER")
assert(M.Redo() and g.cooldownAnchorLayoutY == -167.5)
settle()
for _, position in ipairs({ "TOP", "BOTTOM" }) do
    choose(position)
    assert(g.cooldownAnchorLayoutY == -167.5 and core.UF.Config.CompileSpec("focustarget", {}).relativePoint == position)
end
choose("DEFAULT")
assert(g.cooldownAnchorPosition == nil and not available(origin))
assert(core.UF.Config.CompileSpec("focustarget", {}).point == "TOP", "default no longer follows the original edge rule")
choose("CENTER")
assert(g.cooldownAnchorLayoutY == -167.5)
follow()
assert(not available(align) and not available(origin) and g.cooldownAnchorLayoutY == -167.5)
print("OK: global cooldown anchor alignment, origin and undo (" .. client .. ")")
