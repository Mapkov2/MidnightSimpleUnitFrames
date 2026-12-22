-- A colour pick keeps the opacity the user chose. Frame outline: the editor's outline colour in the shared, unit and group
-- scopes (an inherited opacity stays inherited, an owned one stays its own), the Colors page row (its picker's Opacity slider
-- writes), the core colour API. Portrait border and background: the picker's opacity is stored where the portraits read it.
-- Texture layers: a page color or gradient end reaches every unit frame, Arena included, and Cancel gives each its own back.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeCore = function(world) world.env.TotemFrame = false end })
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

-- One unchanged channel still belongs to Party. Cancel returns all three owners, leaving opacity alone.
do
    local party = db.gf_party
    party.barStyle = { barOutlineColorB = false }
    party.barOutlineColorB = .8
    Pick("shared", 0, 1, 0)
    M.editorBarsScope = "gf_party"
    local saved = outline.capture()
    outline.set(1, 0, 0)
    M.editorBarsScope = nil
    Pick("shared", 0, 0, 1)
    core.GF.InvalidateCompiledSpecs("party")
    local border = core.GF.GetCompiledSpec("party").border
    assert(border.r == 1 and border.g == 0 and border.b == 0, "Party's red outline inherited the shared blue channel")
    assert(Effective("gf_party") == .5 and not core.UF.BarKeyOwned(party, A), "Party took over the outline opacity")
    party[A], party.barStyle[A] = .35, true
    outline.restore(saved)
    assert(Effective("gf_party") == .35, "Cancelling the RGB pick reverted a separate opacity edit")
    party[A], party.barStyle[A] = nil, nil
    assert(party.barStyle.barOutlineColorR == nil and party.barStyle.barOutlineColorG == nil
        and party.barStyle.barOutlineColorB == false and party.barOutlineColorB == .8, "Cancel lost Party's previous RGB owners or values")
    general[A] = nil
    Pick("gf_party", 1, 0, 0)
    assert(general[A] == nil and party[A] == nil, "Party seeded an outline opacity")
    Pick("shared", 0, 1, 0)
    assert(general[A] == 1, "All frames did not seed the missing opacity")
    general[A] = .5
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
local UNITS = { "player", "target", "focus", "targettarget", "focustarget", "pet", "pettarget", "boss", "arena" }
for _, slot in ipairs(M.AdvancedColorsParts.TEXTURE_LAYER_SLOTS) do
    for i, texture in ipairs(M.AdvancedColorsParts.TextureLayerColorRows(slot)) do
        local key, label = texture[2], flavor .. ": " .. texture[2]
        for n, unit in ipairs(UNITS) do db[unit][key .. "R"], db[unit][key .. "G"], db[unit][key .. "B"] = n / 20, .7, .6 end
        local target = M.ResolveContextColorReferences(slot[1] .. (i == 1 and ".color" or ".gradient"))[1]
        local saved = target.captureState()
        texture.set(.1, .2, .3)
        local declared = {}
        for _, path in ipairs(M.ColorsPage.Meta(texture.path).setting.recordPaths) do declared[path] = true end
        for _, unit in ipairs(UNITS) do
            local conf = db[unit]
            assert(conf[key .. "R"] == .1 and conf[key .. "G"] == .2 and conf[key .. "B"] == .3, label .. " did not reach " .. unit)
            assert(declared[unit .. "." .. key .. "R"], label .. " does not declare its " .. unit .. " copy")
        end
        target.setRGB(.4, .5, .6)
        assert(db.arena[key .. "R"] == .4 and db.general[key .. "R"] == .4, label .. ": the picker missed Arena")
        target.restoreState(saved)
        for n, unit in ipairs(UNITS) do
            assert(db[unit][key .. "R"] == n / 20 and db[unit][key .. "B"] == .6, label .. ": Cancel changed " .. unit)
        end
    end
end
assert(M.SelectPage("opt_colors"))
mw:RunTimers()
M.cache.opt_colors.sections.colors_texture_layer._msuf2CollapsibleEntry.SetOpenImmediate(true)
mw:RunTimers()
local swatch = M.RuntimeControlCatalog.Get(M.ControlMeta("opt_colors", "advanced", "texture_layer.color").controlId).widget
local before = db.arena.texLayerColorR
M.SyncExternalHistoryState()
swatch._msuf2OnColorChanged(.21, .31, .41)
mw:RunTimers()
assert(env.MSUF_DB.arena.texLayerColorR == .21, flavor .. ": the page swatch missed Arena")
assert(M.Undo())
mw:RunTimers()
assert(env.MSUF_DB.arena.texLayerColorR == before and env.MSUF_DB.boss.texLayerColorR ~= .21, flavor .. ": Undo kept the texture color")
assert(M.Redo())
mw:RunTimers()
assert(env.MSUF_DB.arena.texLayerColorR == .21, flavor .. ": Redo missed Arena")
print("menu_color_opacity_smoke: PASS (" .. flavor .. ": outline shared/unit/group/page/api, portrait opacity, texture layers)")
