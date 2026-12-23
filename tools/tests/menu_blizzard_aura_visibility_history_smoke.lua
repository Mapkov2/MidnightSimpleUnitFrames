local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        local function Frame(parent)
            local frame = { parent = parent, shown = true }
            function frame:IsForbidden() return false end
            function frame:IsProtected() return false end
            function frame:GetParent() return self.parent end
            function frame:SetParent(value) self.parent = value end
            function frame:IsShown() return self.shown end
            function frame:Show() self.shown = true end
            function frame:Hide() self.shown = false end
            return frame
        end
        env.BuffFrame = Frame(env.UIParent)
        env.DebuffFrame = { AuraContainer = Frame(env.UIParent) }
    end })
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
assert(M.Open("home"))
mw:RunTimers()
local model = assert(core.MSUF_Auras3.MenuModel)
local buffFrame, debuffContainer = mw.env.BuffFrame, mw.env.DebuffFrame.AuraContainer

for _, spec in ipairs({
    { key = "hideBlizzardBuffFrame", write = model.WriteHideBlizzardBuffFrame },
    { key = "hideBlizzardDebuffFrame", write = model.WriteHideBlizzardDebuffFrame },
}) do
    local shared = db.auras3.shared
    shared.hideBlizzardBuffFrame, shared.hideBlizzardDebuffFrame, shared.hideBlizzardAuraFrames = false, false, nil
    M.SyncExternalHistoryState()
    M.RunWithHistory("Hide Blizzard aura frame", "test:hide-blizzard:" .. spec.key, function() spec.write(true) end)
    assert(shared[spec.key] == true, spec.key .. ": actual setter did not save")
    local function IsVisible()
        if spec.key == "hideBlizzardBuffFrame" then return buffFrame:GetParent() == mw.env.UIParent end
        return debuffContainer:IsShown()
    end
    assert(not IsVisible(), spec.key .. ": actual setter did not hide Blizzard's frame")
    assert(M.Undo(), spec.key .. ": no Undo step")
    assert(shared[spec.key] == false and IsVisible(), spec.key .. ": Undo did not restore Blizzard's frame")
    assert(M.Redo(), spec.key .. ": no Redo step")
    assert(shared[spec.key] == true and not IsVisible(), spec.key .. ": Redo did not hide Blizzard's frame")
end
print("menu_blizzard_aura_visibility_history_smoke " .. flavor .. ": ok")
