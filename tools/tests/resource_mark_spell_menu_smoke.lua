local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
-- The marks are the Player editor's Resource marks part (the Class Resources page that held them is gone).
local mw = MenuWorld.Open(root, flavor, { beforeCore = MenuWorld.InstallNativeUnitInputs,
    nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
local M = mw.M
local previousSpell = mw.world.env.C_Spell
mw.world.env.C_Spell = setmetatable({
    GetSpellInfo = function(id)
        if id == 123 or id == "Test spell" then return { spellID = 123, name = "Test spell" } end
        return previousSpell.GetSpellInfo(id)
    end,
    GetOverrideSpell = function(id) return id end,
    GetSpellPowerCost = function() return {{ type = 3, minCost = 40, cost = 40 }} end,
}, { __index = previousSpell })
mw.world.env.C_SpellBook = { IsSpellInSpellBook = function(id) return id == 123 end }
mw.world.env.Enum.SpellBookSpellBank = { Player = 0 }
local function Settle() for _ = 1, 20 do mw:RunTimers(1000) end end
assert(M.Open("uf_player"))
Settle()
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui:SelectPart("Resource marks", true)
Settle()
local part = assert(ui.partByKey["Resource marks"])
-- The row widget of a mark control, revealed in the inspector (the rows rebuild when the mark list or its mode changes).
local function Control(key, alreadyShown)
    local id = M.ControlMeta("classpower", "advanced", "resource_extras.marks." .. key).controlId
    for _, setting in ipairs(part.settings) do
        if setting.control == id then
            if not alreadyShown then assert(ui:Reveal("player", part.key, setting), "unreachable control " .. id) end
            return assert(ui.unitEditorWidgets[setting.key], "missing control " .. id)
        end
    end
    error("missing control " .. id)
end
-- No mark yet: its rows wait for one and say so (a switch that writes nothing would look broken).
assert(#(M.EnsureDB().bars.resourceMarks or {}) == 0, "the profile starts with a mark")
for _, key in ipairs({ "target", "mode", "value", "mark", "threshold", "direction" }) do
    local widget = Control(key)
    assert(widget._msuf2AppliedEnabled == false, "the mark row " .. key .. " is on with no mark")
    local needs = widget:GetParent().needsLine
    assert(needs and needs:IsShown() and needs.needs == M.Tr("Add a resource mark first."), "the mark row " .. key .. " does not say it needs a mark")
end
Control("add"):Click("LeftButton")
Settle()
-- Read the current rows directly. Revealing a row would refresh it and hide a stale button action.
local mode = Control("mode", true)
local needs = mode:GetParent().needsLine
assert(mode._msuf2AppliedEnabled and not (needs and needs:IsShown()), "adding a mark left Value mode disabled or showing a reason")
Control("remove", true):Click("LeftButton")
Settle()
mode = Control("mode", true)
needs = mode:GetParent().needsLine
assert(mode._msuf2AppliedEnabled == false and needs and needs:IsShown() and needs.needs == M.Tr("Add a resource mark first."),
    "removing the last mark did not disable Value mode with its reason")
Control("add", true):Click("LeftButton")
Settle()
Control("mode")._msuf2OnValueChanged("SPELL")
Settle()
local spell = Control("spellID")
spell:SetText("Test spell")
spell:GetScript("OnEnterPressed")(spell)
Settle()
assert(M.EnsureDB().bars.resourceMarks[1].spellID == 123, "spell input did not store resolved ID")
assert(type(M.EnsureDB().bars.resourceMarks[1].spellID) == "number", "spell ID must persist as a number")
M.Undo()
Settle()
assert(M.EnsureDB().bars.resourceMarks[1].spellID ~= 123, "undo did not restore prior spell")
M.Redo()
Settle()
assert(M.EnsureDB().bars.resourceMarks[1].spellID == 123, "redo did not restore spell")
spell = Control("spellID")
spell:SetText("99999999999999999999999999999999")
spell:GetScript("OnEnterPressed")(spell)
Settle()
assert(M.EnsureDB().bars.resourceMarks[1].spellID == 123, "invalid ID cleared the previous selection")
for _, input in ipairs({ "Tset spell", "987" }) do
    spell = Control("spellID")
    spell:SetFocus()
    spell:SetText(input)
    spell:ClearFocus()
    MenuWorld.FireScript(spell, "OnEditFocusLost")
    Settle()
    assert(M.EnsureDB().bars.resourceMarks[1].spellID == 123, "a typo or unavailable spell cleared the mark")
end
spell = Control("spellID")
spell:SetText("")
spell:GetScript("OnEnterPressed")(spell)
Settle()
assert(M.EnsureDB().bars.resourceMarks[1].spellID == 0, "clearing the spell field no longer removes the selection")
M.Undo()
Settle()
assert(M.EnsureDB().bars.resourceMarks[1].spellID == 123)
local marksAstral = false
for _, item in ipairs(Control("resource").values) do marksAstral = marksAstral or item.value == "LUNAR_POWER" end
assert(marksAstral == (flavor == "Mainline"), "the mark power types offer Astral Power on the wrong client")
local captured
local env, public = mw.world.env, mw.world.core.PublicGlobals
local previousEncoding = env.C_EncodingUtil
env.C_EncodingUtil = {
    SerializeCBOR = function(value) captured = value return "cbor" end,
    CompressString = function(value) return value end,
    EncodeBase64 = function(value) return value end,
}
-- Class Resource Colors once offered Astral Power: a profile that still holds those colors keeps them.
local general = M.EnsureDB().general
general.classPowerColorOverrides, general.classPowerBgColorOverrides =
    { ASTRAL_POWER = { .1, .2, .3 } }, { ASTRAL_POWER = { .4, .5, .6 } }
assert(type(public.MSUF_ExportSelectionToString("all")) == "string", "export failed")
env.C_EncodingUtil = previousEncoding
local snapshot = captured and (captured.payload and captured or captured.snapshot)
assert(snapshot and snapshot.payload.bars.resourceMarks[1].spellID == 123, "export lost spell ID")
assert(snapshot.payload.general.classPowerColorOverrides.ASTRAL_POWER[3] == .3
    and snapshot.payload.general.classPowerBgColorOverrides.ASTRAL_POWER[3] == .6, "export lost the old Astral Power colors")
general.classPowerColorOverrides, general.classPowerBgColorOverrides = nil, nil
M.EnsureDB().bars.resourceMarks[1].spellID = 321
local H = dofile(root .. "/tools/tests/profile_state_harness.lua")
local imported, why = public.MSUF_ImportFromString(H.Literal(snapshot))
assert(imported, tostring(why))
assert(M.EnsureDB().bars.resourceMarks[1].spellID == 123, "import lost spell ID")
general = M.EnsureDB().general
assert(general.classPowerColorOverrides.ASTRAL_POWER[3] == .3 and general.classPowerBgColorOverrides.ASTRAL_POWER[3] == .6,
    "import lost the old Astral Power colors")
assert(M.EnsureDB().bars.resourceMarks[1].mode == "SPELL", "import lost spell-cost source")
M.EnsureDB().bars.resourceMarks[1].mode = nil
MenuWorld.FireScript(Control("value"), "OnValueChanged", 500)
assert(M.EnsureDB().bars.resourceMarks[1].value == 100, "legacy missing mode must retain percentage cap")
assert(#mw.world.reported == 0, table.concat(mw.world.reported, "\n"))
print("resource_mark_spell_menu_smoke: passed " .. flavor)
