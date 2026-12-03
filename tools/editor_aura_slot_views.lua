-- Enumerate 7.0's actual custom aura workspaces for the editor generator.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
for _, auraType in ipairs({ "BUFF", "DEBUFF" }) do
    local world = World.Open(root, client, { beforeCore = World.InstallNativeUnitInputs, clientScriptBindings = true,
        nativeButtonLifecycle = true, tocMetadata = true })
    local M = world.M
    local function Capture(unit, page)
        assert(world:Select(page))
        local entry = M.cache[page]
        local area = entry.pageAreas and entry.pageAreas.auras
        if not area then return end
        for slot = 1, 3 do
            if area.values["custom" .. slot .. ":setup"] then
                M.AurasParts.Model.CustomContainer(unit, slot, true).auraType = auraType
            end
        end
        local keys = {}
        for key in pairs(area.values) do if key:match("^custom[1-4]:") then keys[#keys + 1] = key end end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local tab, tool = key:match("^(custom%d):(.+)$")
            M.unitAuraTabSelection = M.unitAuraTabSelection or {}
            M.unitAuraTabSelection[unit] = tab
            M.AurasParts.SetUnitAuraTool(unit, tab, tool)
            M.RefreshPageAreas(entry)
            M.Widgets.EnsureSectionContent(entry.sections.auras)
            assert(area.selected == key, key)
            local sections = {}
            for id, section in pairs(entry.sections) do sections[section] = id end
            for _, widget in ipairs(entry.searchWidgets) do
                local id = widget._msuf2RuntimeControlId
                if id and id:find(".auras.custom-container.", 1, true) then
                    local parent, section = widget
                    while parent and parent ~= area.active.host do
                        section = section or sections[parent]
                        parent = parent:GetParent()
                    end
                    if parent and section then print(id, tab, tool, section, auraType) end
                end
            end
        end
    end
    for _, unit in ipairs({ "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena" }) do
        local page = "uf_" .. unit
        if M.pages[page] and M.SupportsFrameScope(unit) then Capture(unit, page) end
    end
end
