-- Each native texture card is built for one slot. Read the bound view and its
-- actual storage keys, including arrows that share a schema across all slots.
local root, client, reference = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local world = World.Open(reference or root, client, { beforeCore = World.InstallNativeUnitInputs,
    nativeButtonLifecycle = true, clientScriptBindings = true, tocMetadata = true })
local M = world.M
local function Capture(unit, page)
    M.unitTexLayerSlot = M.unitTexLayerSlot or {}
    for slot = 1, 3 do
        M.unitTexLayerSlot[unit] = slot
        assert(world:Select(page))
        local entry = M.cache[page]
        if not entry.sections.texture_layer then return end
        M.Widgets.EnsureSectionContent(entry.sections.texture_layer)
        for _, widget in ipairs(entry.searchWidgets) do
            local id = widget._msuf2RuntimeControlId
            local schema = widget._msuf2ControlSchema
            if id and id:find(".unit.texture_layer.", 1, true) and schema and schema.setting then
                local parent = widget
                while parent and not parent._msuf2ExactTabView do parent = parent:GetParent() end
                local view = parent and parent._msuf2ExactTabView
                if view and view.kind == "unitTextureLayer" then
                    assert(view.value:match("^(%d)_") == tostring(slot), id)
                    local setting = schema.setting
                    local keys = type(setting) == "string" and { setting } or setting.keys or setting.recordPaths or {}
                    for _, key in ipairs(keys) do
                        local number = key:match("^" .. unit .. "%.texLayer(%d*)%u")
                        if number and (tonumber(number) or 1) == slot then print(id, key, view.value) end
                    end
                end
            end
        end
    end
end

for _, unit in ipairs({ "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena" }) do
    local page = "uf_" .. unit
    if M.pages[page] and M.SupportsFrameScope(unit) then Capture(unit, page) end
end
