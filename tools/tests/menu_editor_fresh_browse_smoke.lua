local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
        local meta, units = getmetatable(env), { target=true, player=true }
        local index = meta.__index
        meta.__index = function(t, key)
            if units[key:match("^MSUF_(.+)$")] then return nil end
            return index(t, key)
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
local snapshot = core.ProfileFields.CopySnapshot(db)
local ui = assert(M.EditorPilot.Open("all frames"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
for _, scope in ipairs({ "all frames", "target" }) do
    ui:SetScope(scope)
    for _, part in ipairs(ui.parts) do
        ui:SelectPart(part.key)
        mw:RunTimers()
        assert(core.ProfileFields.Equal(snapshot, db), "browsing a fresh profile wrote settings: " .. scope .. "/" .. part.key)
    end
end
print("PASS browsing both editor tabs preserves a fresh profile: " .. client)
