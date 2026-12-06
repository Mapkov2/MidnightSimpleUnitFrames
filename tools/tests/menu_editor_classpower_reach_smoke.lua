local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, { beforeCore = World.InstallNativeUnitInputs,
    nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
local M, bars = mw.M, mw.env.MSUF_DB.bars
local prompts = {}
function M.ShowPrompt(key, options) prompts[#prompts + 1] = { key = key, options = options } end
assert(M.Open("classpower"))
local ui = assert(M.cache.uf_editor.editorUI)
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
ui.listScroll:SetHeight(310)
ui.listScroll:_msuf2RefreshScrollBar() -- native OnScrollRangeChanged after the virtual list lays out

local function reveal(part, setting)
    assert(ui:Reveal("player", part.key, setting), setting.control)
    local widget = assert(ui.unitEditorWidgets[setting.key], "missing " .. setting.savedKey)
    assert(widget:IsVisible() and widget._msuf2CommandAction, "unreachable " .. setting.savedKey)
    assert(not widget._msuf2EditorTool, "unexpected link for " .. setting.savedKey)
    return widget
end
local alt = assert(ui.partByKey["Alt mana bar"])
local mana = reveal(alt, alt.presence)
local old = mana._msuf2CommandAction.get()
mana:Click("LeftButton")
assert(bars.showAltMana == not old, "mana switch failed to update bars.showAltMana")
mana:Click("LeftButton")
assert(bars.showAltMana == old)

local resource = assert(ui.partByKey["Class resource"])
local found = 0
for _, setting in ipairs(resource.settings) do
    if setting.control == "menu2.classpower.advanced.style.resources.combo.color" then
        local widget = reveal(resource, setting)
        local action = widget._msuf2CommandAction
        local mode = found == 0 and "ramp" or "custom"
        action.set(mode)
        assert(bars.classPowerComboPointColorMode == mode)
        assert(bars.classPowerSlotColorModes.COMBO_POINTS == mode)
        assert(action.get() == mode)
        found = found + 1
    end
end
assert(found == 2, "missing a declared combo point color route")

-- The Class Resources page offers its quick setup on a first visit; the editor shows that part without the page and makes
-- the same offer, accepts it with the same writes, and offers it once.
mw:RunTimers()
assert(#prompts == 1 and prompts[1].key == "MSUF2_CLASSPOWER_QUICK_OFFER", "opening the Class resource part made no quick setup offer")
M.ClearHistory()
prompts[1].options.onAccept()
mw:RunTimers()
local general = mw.env.MSUF_DB.general
assert(general.quickSetupClassBarOffered == true, "the offer did not set its once-only flag")
assert(M.historyUndo[#M.historyUndo].label == "Quick Setup: Class Bar", "the accepted offer wrote no undo step")
assert(prompts[2] and prompts[2].key ~= "MSUF2_CLASSPOWER_QUICK_OFFER", "the accepted offer showed no result")
ui:SelectPart("Class resource", true)
mw:RunTimers()
for _, prompt in ipairs(prompts) do
    assert(prompt == prompts[1] or prompt.key ~= "MSUF2_CLASSPOWER_QUICK_OFFER", "the quick setup was offered twice")
end
if client == "Forever" or client == "Vanilla" or client == "TBC" then
    local function manaSetting(editor)
        for _, part in ipairs(editor.parts) do
            for _, row in ipairs(part.settings) do
                if row.savedKey == "bars.manaRegenStyle" then return part, row end
            end
        end
        error("missing mana regeneration setting")
    end
    local _, unsupported = manaSetting(ui)
    assert(not ui.mod.adapter.IsAvailable(unsupported, "player"), "unsupported duration control was exposed")
    local durationWorld = World.Open(root, client, { beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.C_DurationUtil = { CreateDuration = function() return World.Stub end }
    end, nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
    local supported = assert(durationWorld.M.EditorPilot.Open("player"))
    supported.body:SetSize(1250, 540)
    supported.inspectorPanel:SetSize(380, 470)
    supported:Layout()
    local part, row = manaSetting(supported)
    assert(supported.mod.adapter.IsAvailable(row, "player") and supported:Reveal("player", part.key, row))
    local control = assert(supported.unitEditorWidgets[row.key])
    assert(control:IsVisible() and not control._msuf2EditorTool, "supported regeneration option was lost")
end
print("PASS " .. client .. ": Player resource navigation and coupled profile writes")
