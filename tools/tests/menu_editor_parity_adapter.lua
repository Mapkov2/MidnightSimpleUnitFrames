-- Editor row replay seam for the P0 parity runner. The shipped editor names the setting; its row is built once more from
-- the spec (Specs.Row -> EditorSpecRows.Build) on a fresh surface inside the open editor, so no 7.0 page widget takes part.
-- Selection mirrors menu_editor_visible_parity_adapter.lua; this one drives its own copy of the row, not the editor's.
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
            -- A copy of an override switch repeats it at the head of each governed part; the first declaration is the control.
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
    return owner, assert(best, "no editor declaration for " .. id)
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
    local ui = assert((group and M.GroupEditor.Open or M.EditorPilot.Open)(scope))
    world:RunTimers()
    -- The offline frame harness does not compute anchor-driven sizes.
    if not ui.inspectWidth or ui.body:GetWidth() < 2 then
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
        ui:RefreshSelection()
    end
    local part, setting = Find(ui, case, id)
    assert(ui:Reveal(scope, part.key, setting), "editor could not reveal " .. id)
    world:RunTimers()
    local specScope = M.EditorSpecs.ScopeOf(ui, setting)
    local resolve = assert(M.EditorSpecs.Row(setting, specScope), "no spec row for " .. id)
    local surface = world.env.CreateFrame("Frame", nil, ui.body)
    local width = ui.inspectWidth or 340
    surface:SetSize(width, 60)
    local widget = assert(M.EditorSpecRows.Build(surface, setting, ui, width, specScope, resolve), "spec row did not build " .. id)
    world:RunTimers()
    assert(not widget._msuf2EditorTool, "this setting opens a tool, not a value: " .. id)
    return {
        surfaceKind = "editor", surface = surface, widget = widget,
        isActiveEditor = function(w, frame)
            return w.M.activeKey == activePage and w.M.cache[activePage].editorUI == ui
                and frame == surface and ui.scope == scope and ui.inspectedKey == part.key and widget:IsVisible()
        end,
    }
end
