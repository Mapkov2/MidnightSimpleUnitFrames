-- Drive the same directly visible widget and selected context a player uses.
local function Find(ui, case, id)
    local keys = {}
    for _, key in ipairs(case.keys) do keys[key] = true end
    local best, owner, score, tied
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            local exact = setting.control == id
            local alias
            if not exact then
                for _, other in ipairs(setting.aliases or {}) do
                    if other == id then alias = true break end
                end
            end
            -- R3 U5: a copy of an override switch repeats it at the head of each governed part; the first declaration is the control.
            if (exact or alias) and not setting.ownLookCopy and (not case.editorPart or case.editorPart == part.key)
                and (not case.prepareKind or case.prepareKind == setting.prepareKind)
                and (not case.prepareValue or case.prepareValue == setting.prepareValue) then
                local rank = ((keys[setting.savedKey] or keys[setting.companionKey]) and 2 or 0) + (exact and 1 or 0)
                if not score or rank > score then
                    best, owner, score, tied = setting, part, rank, false
                elseif rank == score then tied = true end
            end
        end
    end
    assert(not tied, "parity scenario needs an explicit setting context for " .. id)
    return owner, assert(best, "no visible editor declaration for " .. id)
end
return function(world, case)
    local M = world.M
    local id = case.id:match("^schema:[^:]+:(.+)$") or case.id
    local scope = case.editorScope or case.page:match("^uf_(%a+)$")
    if not scope and case.prepareKind == "groupScope" then scope = case.prepareValue end
    if not scope then
        for _, key in ipairs(case.keys) do
            local unit = key:match("^(%a+)%.")
            local group = key:match("^gf_(%a+)%.")
            if group or unit and M.editorSources["uf_" .. unit] then scope = group or unit; break end
        end
    end
    if scope then scope = scope:gsub("^gf_", "") end
    local group = case.page:match("^gf_") or scope == "party" or scope == "raid" or scope == "mythicraid" or scope == "priority"
    if group and case.page == "gf_priority" then scope = "priority" end
    if not scope then scope = group and "party" or case.page == "classpower" and "player" or "all frames" end
    local activePage = group and "gf_editor" or "uf_editor"
    local open = group and M.GroupEditor.Open or M.EditorPilot.Open
    local ui = assert(open(scope))
    world:RunTimers()
    -- The offline frame harness does not compute anchor-driven sizes.
    if not ui.inspectWidth or ui.body:GetWidth() < 2 then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
        ui:RefreshSelection()
    end
    local part, setting = Find(ui, case, id)
    assert(ui:Reveal(scope, part.key, setting), "pilot could not reveal " .. id)
    world:RunTimers()
    local widget, spec, drive
    if setting.previewSize then
        local box = group and ui.groupBox or ui.unitBox
        widget = box._msuf2SelectionBar.editSize
        spec = { kind = "textinput" }
        drive = function(edit, input, fire)
            -- The fixture advances combat state without dispatching the preview's regen event.
            M.PreviewSelectionBar.Refresh(box)
            if not edit:IsEnabled() then return end
            assert(input.op == "slide" or input.op == "text", "unexpected input for the numeric preview field")
            edit:SetFocus()
            fire(edit, "OnEditFocusGained")
            edit:SetText(tostring(input.value))
            fire(edit, "OnEnterPressed")
        end
    else
        widget = assert(ui.unitEditorWidgets and ui.unitEditorWidgets[setting.key], "pilot did not build " .. id)
    end
    assert(not widget._msuf2EditorTool, "this setting opens the original control: " .. id)
    return {
        surfaceKind = "editor", surface = ui.body, widget = widget, spec = spec, drive = drive,
        isActiveEditor = function(w, surface)
            return w.M.activeKey == activePage and w.M.cache[activePage].editorUI == ui
                and surface == ui.body and ui.scope == scope and ui.inspectedKey == part.key and widget:IsVisible()
        end,
    }
end
