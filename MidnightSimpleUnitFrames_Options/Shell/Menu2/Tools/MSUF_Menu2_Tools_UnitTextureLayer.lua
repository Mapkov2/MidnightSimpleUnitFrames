-- Unit editor tools with UI: the Presets list of a texture slot, and the texture pack list it opens.
local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets or {}
local UP = M.UnitPage
local TexturePresets, TEXLAYER_PACK_ITEMS = UP.TexturePresets, M.TextureLayerPackItems

function UP.OpenEditorTexturePresets(ui, slot, button)
    local unit = ui.scope
    local function Active()
        return M.activeKey == "uf_editor" and ui.scope == unit and ui.partByKey[ui.inspectedKey] and ui.partByKey[ui.inspectedKey].textureSlot == slot
            and button:IsVisible() and UP.FrameEnabled(unit) and not M.IsConfigCombatLocked()
    end
    if not Active() then return end
    -- A preset that changes something asks the editor context for a refresh, which repaints the selection once.
    local presets = TexturePresets(ui.ctx, unit, slot)
    local items = {}
    for i, preset in ipairs(presets.list) do items[i] = { value = i, text = M.Tr(preset.label) } end
    W.OpenDropdown(button, items, nil, function(i)
        local preset = presets.list[i]
        if not (Active() and preset) then return end
        if preset.pack then
            W.OpenDropdown(button, TEXLAYER_PACK_ITEMS, presets.CurrentPackValue(), function(value)
                if Active() then presets.ApplyPackTexture(value) end
            end)
        else
            -- A preset is one Undo step, as a texture from the pack is (ApplyPackTexture).
            M.RunWithHistory(M.TranslatedHistoryLabel(M.Tr(preset.label)), "unit:" .. unit .. ":texture-layer-preset:" .. slot,
                preset.run, unit)
        end
    end)
end
