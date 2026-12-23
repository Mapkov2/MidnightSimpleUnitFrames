-- Spell indicator tile reorder: the drop slot counts the shown tiles, while the saved order can also keep names no tile shows
-- (an aura the client no longer lists). A drop lands exactly on the slot the tile was dropped on, up and down.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor)
local M = mw.M
assert(M.Open("home"))
local InsertSpellAt = assert(M.GroupIndicatorsParts.InsertSpellAt)
local function Shown(names)
    local out = {}
    for i, name in ipairs(names) do out[i] = { name = name } end
    return out
end
local function Visible(order, shown)
    local keep, out = {}, {}
    for _, info in ipairs(shown) do keep[info.name] = true end
    for _, name in ipairs(order) do if keep[name] then out[#out + 1] = name end end
    return table.concat(out, ",")
end
local shown = Shown({ "A", "B", "C", "D" })
-- Hidden names before and between the shown ones.
local cfg = { sortOrder = { spec = { "X", "A", "Y", "B", "C", "D" } } }
InsertSpellAt(cfg, "spec", shown, "D", 2)
assert(Visible(cfg.sortOrder.spec, shown) == "A,D,B,C", flavor .. ": a drop up landed on " .. Visible(cfg.sortOrder.spec, shown))
InsertSpellAt(cfg, "spec", Shown({ "A", "D", "B", "C" }), "A", 3)
assert(Visible(cfg.sortOrder.spec, shown) == "D,B,A,C", flavor .. ": a drop down landed on " .. Visible(cfg.sortOrder.spec, shown))
-- Without hidden names nothing changes against the plain list move.
local plain = { sortOrder = { spec = { "A", "B", "C", "D" } } }
InsertSpellAt(plain, "spec", shown, "A", 4)
assert(table.concat(plain.sortOrder.spec, ",") == "B,C,D,A", flavor .. ": the plain move changed")
local linked = { sortOrder = { spec = { [1] = "A", [3] = "B", [4] = "C", [1000000000] = "D" } } }
InsertSpellAt(linked, "spec", shown, "C", 1)
assert(table.concat(linked.sortOrder.spec, ",") == "C,A,B,D", flavor .. ": a linked-profile order gap was not compacted before the move")
print("menu_spell_order_hidden_smoke: PASS (" .. flavor .. ": drops up and down past hidden names)")
