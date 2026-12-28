-- Texture actions share one owner check, including dropdown choices made after a selection change.
local _, MSUF = ...
local M = MSUF.MSUF2
local W = M.Widgets
local UP = M.UnitPage

local function Active(ui, unit, slot, button)
    local part = ui.partByKey[ui.inspectedKey]
    return M.activeKey == "uf_editor" and ui.scope == unit and part and part.textureSlot == slot
        and button:IsVisible() and UP.FrameEnabled(unit) and not M.IsConfigCombatLocked()
end

local function ApplySetup(unit, slot, label, apply)
    M.RunWithHistory(M.TranslatedHistoryLabel(M.Tr(label)), "unit:" .. unit .. ":texture-layer-preset:" .. slot, apply, unit)
end

function UP.OpenEditorTexturePresets(ui, slot, button, gallery)
    local unit = ui.scope
    if not Active(ui, unit, slot, button) then return end
    local presets = UP.TexturePresets(ui.ctx, unit, slot)
    local function OpenGallery()
        W.OpenDropdown(button, M.TextureLayerPackItems, presets.CurrentPackValue(), function(value)
            if Active(ui, unit, slot, button) then presets.ApplyPackTexture(value) end
        end)
    end
    if gallery then return OpenGallery() end
    local items = {}
    for i, preset in ipairs(presets.list) do items[i] = { value = i, text = M.Tr(preset.label) } end
    local scene = ui.unitBox and ui.unitBox._unitScene
    local preview = scene and scene:Frame()
    local toggle = #items + 1
    if preview and preview._msufTexturePreviewConf then
        items[toggle] = { value = toggle, text = M.Tr(preview._msufPreviewCombat and "Preview out of combat" or "Preview combat") }
    end
    W.OpenDropdown(button, items, nil, function(i)
        if i == toggle and preview and Active(ui, unit, slot, button) and scene:Frame() == preview then
            MSUF.TextureLayer.PreviewCombat(preview, not preview._msufPreviewCombat)
            local status = preview.MSUFSpec and preview.MSUFSpec.status
            if status and scene.sample then MSUF.UFStatusRuntime.PaintSampleIdentityTexts(preview, status, scene.sample) end
            return
        end
        local preset = presets.list[i]
        if not (preset and Active(ui, unit, slot, button)) then return end
        if preset.pack then return OpenGallery() end
        ApplySetup(unit, slot, preset.label, preset.run)
    end)
end

function UP.EditorTextureActions(ui, unit, slot)
    local enabled = UP.FrameEnabled(unit)
    return {
        note = "Presets lets you preview combat. A second layer can animate HP while the frame stays visible.",
        { label = "Presets", enabled = enabled,
            tip = { "Presets", "Choose a background, a highlight or a bundled texture for this layer." },
            click = function(button)
                if ui.scope == unit then UP.OpenEditorTexturePresets(ui, slot, button) end
            end },
        { label = "MSUF textures", enabled = enabled,
            tip = { "MSUF textures", "Preview the built-in frames and accents. Pick one to use it on this layer." },
            click = function(button)
                if ui.scope == unit then UP.OpenEditorTexturePresets(ui, slot, button, true) end
            end },
        { label = "Glowing frame", enabled = enabled,
            tip = { "Glowing frame",
                "Fit Midnight Vector around health and embedded power. Animate the blue accent. Undo restores this layer." },
            click = function(button)
                if Active(ui, unit, slot, button) then
                    ApplySetup(unit, slot, "Glowing frame", UP.TexturePresets(ui.ctx, unit, slot).ApplyVectorScan)
                end
            end },
    }
end
