local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local w = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(f) World.InstallNativeUnitInputs(f) end })
local M, core, db = w.M, w.core, w.M.EnsureDB()
local function settle() w:RunTimers(20000) end
local function choose(scope, field, value)
    local widget, row = Rows.Show(w, scope, field)
    assert(row.kind == "dropdown" and widget:IsEnabled(), field .. " disabled")
    widget:Click()
    for _, opt in ipairs(w.world.widgets.frames) do
        if opt._msuf2Owner == widget and opt._msuf2Value == value and opt:IsShown() then
            opt:Click()
            settle()
            return widget
        end
    end
    error(field .. " missing choice " .. tostring(value))
end
local function check(spec, hp, power)
    local function verify(bar, dir)
        assert(bar.vertical == (dir == "bt" or dir == "tb"), "wrong axis for " .. dir)
        assert(bar.reverse == (dir == "rl" or dir == "tb"), "wrong edge for " .. dir)
    end
    verify(spec.health,hp)
    verify(spec.power,power)
end
local function checkOrder(ui, group, scope)
    local hp, power = ui.homes.byKey["Health bar"], ui.homes.byKey["Power bar"]
    local fill = hp.byName["Fill direction and segments"]
    assert(fill.open and hp.sections[2] == hp.byName.Texture and hp.sections[3] == fill, scope .. " health section order")
    assert(power.byName["How it fills"].open, scope .. " Power direction hidden")
    local function expectFields(home, section, expected)
        local fields = {}
        for _, record in ipairs(M.UnitEditorHomes.Settings(ui, home)) do
            if record.section == home.byName[section] then
                fields[#fields + 1] = record.setting.savedKey:match("([^.]+)$")
            end
        end
        assert(table.concat(fields, " ") == expected, scope .. " " .. section .. " fields " .. table.concat(fields, " "))
    end
    expectFields(hp, "Texture", group and "barTexture barBackgroundTexture" or "healthBarTexture healthBarBackgroundTexture")
    expectFields(hp, "Fill direction and segments", (group and "reverseFill" or "verticalFillBars") .. " slantedBarDirection healthTenths")
    expectFields(power, "How it fills", "powerFillDirection powerSmoothFill powerChunkedFill powerTenths")
    expectFields(power, "Texture", "powerBarTexture powerBarBgTexture")
end
for _, scope in ipairs({"party", "raid", "mythicraid", "player", "target"}) do
    if scope ~= "mythicraid" or core.Client.SupportsGroupKind(scope) then
        local group = scope ~= "player" and scope ~= "target"
        local key = group and "gf_" .. scope or scope
        local conf = db[key]
        local hp = key .. (group and ".reverseFill" or ".verticalFillBars")
        local power = key .. ".powerFillDirection"
        conf.enabled = true
        if group then
            conf.powerBarEnabled, conf.powerHeight, conf.reverseFill = true, 6, true
        else
            conf.showPowerBar, conf.reverseFillBars, conf.verticalFillBars = true, true, false
        end
        local function spec()
            if group then return core.GF.CompileSpec(scope) end
            return core.UF.Config.CompileSpec(scope, {})
        end
        local widget, row, ui, part = Rows.Show(w,scope,hp)
        checkOrder(ui, group, scope)
        assert(part.key == "Health" and row.kind == "dropdown", scope .. " missing health direction")
        assert(widget._msuf2Label:GetText()=="Right to Left", "legacy direction lost")
        choose(scope,hp,"bt")
        check(spec(),"bt","bt")
        local inherited = Rows.Show(w,scope,power)
        assert(inherited._msuf2Label:GetText():find("Bottom to Top",1,true), "inherited choice hides direction")
        choose(scope,power,"rl")
        check(spec(),"bt","rl")
        choose(scope,hp,"tb")
        check(spec(),"tb","rl")
        choose(scope,power,"bt")
        check(spec(),"tb","bt")
        assert(M.Undo())
        settle()
        check(spec(),"tb","rl")
        choose(scope,power,"health")
        check(spec(),"tb","tb")
        choose(scope,hp,"lr")
        check(spec(),"lr","lr")
        if group then
            choose(scope,key..".healthTenths","marks")
            assert(conf.healthTenths == true)
            choose(scope,key..".healthTenths","wide")
            assert(conf.healthTenths == "wide")
            choose(scope,key..".healthTenths","off")
            assert(not conf.healthTenths)
        end
    end
end
-- Exercise actual group preview surfaces, including recycled regions after turning gaps off.
local scope = "party"
local conf = db.gf_party
conf.powerBarEnabled, conf.powerHeight, conf.embedPowerBarIntoHealth = true, 6, true
conf.powerShowHealer, conf.powerShowTank, conf.powerShowDamager = true, true, true
local ui = Rows.Open(w, scope, "Health")
local function cell()
    return assert(ui.groupBox._msufGFRenderState.mock._cell)
end
choose(scope, "gf_party.reverseFill", "bt")
choose(scope, "gf_party.healthTenths", "marks")
assert(cell().hpBar._msufTenths._axis == "VERTICAL", "preview did not rotate marks with HP")
choose(scope, "gf_party.healthTenths", "wide")
local f = cell()
assert(f._msufHealthGap:find("wide_vertical", 1, true) and f.healthBackgroundBar._msufSplitTrack == f.hpBar)
assert(f._msufRGF_MaskedTextures[f.healthBg], "no group background mask")
assert(not (f._msufRUF_MaskedTextures and f._msufRUF_MaskedTextures[f.healthBg]), "unit mask on group background")
choose(scope, "gf_party.healthTenths", "off")
f = cell()
assert(not f._msufHealthGap and not f.healthBackgroundBar._msufSplitTrack)
assert(not (f._msufRUF_MaskedTextures and f._msufRUF_MaskedTextures[f.healthBg]), "stale unit mask")
local bar = f.targetPowerBar
local orientation, reverse = bar.SetOrientation, bar.SetReverseFill
-- Simulate a renderer that clears its reverse state on an axis change.
function bar:SetOrientation(axis)
    self.testReverse = false
    return orientation(self, axis)
end
function bar:SetReverseFill(value)
    self.testReverse = value
    return reverse(self, value)
end
for _, direction in ipairs({ "lr", "tb", "rl", "bt" }) do
    choose(scope, "gf_party.powerFillDirection", direction)
    assert(cell().targetPowerBar == bar and bar.testReverse == (direction == "rl" or direction == "tb"), "power edge " .. direction)
end
local groupBg = conf.barBackgroundTexture
local shared = db.general.barBackgroundTexture
local function unitSpec() return core.UF.Config.CompileSpec("player", {}) end
for _, item in ipairs({{"healthBarBackgroundTexture","health","backgroundTexture"}, {"powerBarTexture","power","texture"},
    {"powerBarBgTexture","power","backgroundTexture"}}) do
    local field, part, material = unpack(item)
    local widget = Rows.Show(w, "player", "player." .. field)
    local before = unitSpec()[part][material]
    local key = before == core.Media.ResolveTextureCandidate("Flat") and "MSUF Lucent" or "Flat"
    widget._msuf2CommandAction.set(key)
    settle()
    assert(db.player[field] == key and unitSpec()[part][material] == assert(core.Media.ResolveTextureCandidate(key)), field)
    assert(db.general.barBackgroundTexture == shared and db.gf_party.barBackgroundTexture == groupBg, "changed another scope")
    widget._msuf2CommandAction.set("")
    settle()
    assert(db.player[field] == (part == "power" and "" or nil) and unitSpec()[part][material] == before, "inherit " .. field)
end
print("PASS bar directions, divisions and scoped textures " .. client)
