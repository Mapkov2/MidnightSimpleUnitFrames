-- A colour pick keeps the opacity the user chose. Frame outline: the editor's outline colour in the shared, unit and group
-- scopes (an inherited opacity stays inherited, an owned one stays its own), the Colors page row (its picker's Opacity slider
-- writes), the core colour API. Portrait border and background: the picker's opacity is stored where the portraits read it.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor)
local M, env, core = mw.M, mw.env, mw.core
assert(M.Open("home"))
mw:RunTimers()
local db = env.MSUF_DB
local general = db.general
local A = "barOutlineColorA"
local function Effective(key) return core.UF.ConfigScopedValue(db[key], general, A, 1) end
local outline = M.GlobalBarsParts.OutlineColor()
local function Pick(scope, r, g, b)
    M.editorBarsScope = scope
    outline.set(r, g, b)
    M.editorBarsScope = nil
end

general[A] = .5
Pick("shared", .1, .2, .3)
assert(general.barOutlineColorR == .1 and general[A] == .5, flavor .. ": the shared outline colour reset its opacity")
for _, key in ipairs({ "player", "gf_party" }) do
    db[key] = db[key] or {}
    local conf = db[key]
    -- Inherited: a stale own value that the scope does not own must not become active.
    conf.hlOverride, conf.barStyle, conf[A] = nil, { [A] = false }, .9
    Pick(key, .4, .5, .6)
    assert(conf.barOutlineColorR == .4 and Effective(key) == .5, flavor .. ": " .. key .. " took over the inherited outline opacity")
    conf.barStyle, conf[A] = nil, nil
    Pick(key, .5, .5, .6)
    assert(Effective(key) == .5, flavor .. ": " .. key .. " turned the inherited outline opacity into its own")
    -- Owned: the scope's own opacity stays.
    conf.barStyle, conf[A] = { [A] = true }, .25
    Pick(key, .6, .5, .6)
    assert(conf.barOutlineColorR == .6 and Effective(key) == .25, flavor .. ": " .. key .. " reset its own outline opacity")
    conf.hlOverride, conf.barStyle, conf[A] = nil, nil, nil
end

local row = M.AdvancedColorsParts.BAR_COLORS.outline
row.set(.2, .3, .4)
assert(general.barOutlineColorR == .2 and general[A] == .5, flavor .. ": the Colors page outline colour reset its opacity")
row.set(.2, .3, .4, .3)
assert(general[A] == .3, flavor .. ": the Colors page outline picker dropped its opacity")
core._colorsAPI.SetBarOutlineColor(.7, .7, .7)
assert(general[A] == .3, flavor .. ": the core outline colour API reset the opacity")
general[A] = nil
row.set(.2, .3, .4)
assert(general[A] == 1, flavor .. ": an outline colour without a stored opacity is not opaque")

for _, portrait in ipairs(M.AdvancedColorsParts.PORTRAIT_COLORS) do
    local prefix = portrait.path == "portrait.border_color" and "portraitBorderColor" or "portraitBgColor"
    general[prefix .. "A"] = .85
    portrait.set(.3, .3, .3)
    assert(general[prefix .. "R"] == .3 and general[prefix .. "A"] == .85, flavor .. ": " .. prefix .. " lost its opacity")
    portrait.set(.3, .3, .3, .4)
    assert(general[prefix .. "A"] == .4 and select(4, portrait.get()) == .4, flavor .. ": " .. prefix .. " dropped the picker's opacity")
end
print("menu_color_opacity_smoke: PASS (" .. flavor .. ": outline shared/unit/group/page/api, portrait opacity)")
