-- What stays on a unit frame when its Auras 3 containers go away, against the real Core: the aura root after Edit
-- Mode. Usage: lua tools/tests/auras3_unit_container_lifecycle_smoke.lua <repoRoot> [Mainline|Forever]
local root, flavor = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")

-- The native container surface the harness does not carry. AddAuraSlot builds its one button at once, as the
-- client does (Blizzard_AuraContainerFrameProviders.lua).
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    h.env.C_AddOns.IsAddOnLoaded = function() return true end
    h.env.UnitCanAssist = function(_, unit) return unit ~= "target" end
    local M = h.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "SetAuraSlotFilterString",
        "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint",
        "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon", "SetDurationCooldown",
        "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar", "SetDurationText", "ClearDurationText",
        "SetApplicationCount", "ClearApplicationCount", "AddDispelTypeTexture", "ClearDispelTypeTextures",
        "SetDispelTypeText", "ClearDispelTypeText", "SetCancelAuraButtons" }) do M[name] = Noop end
    function M:AddAuraSlot(_, _, options) options.initializeFrame(h.env.CreateFrame("Button", nil, self)) end
    function M:SetEnabled(enabled) self.nativeEnabled = enabled end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(unit) self.nativeUnit = unit end
end })
local A3 = h.core.MSUF_Auras3
local Model, db = A3.MenuModel, A3.EnsureDB()
db.enabled = true

local function Drain()
    h:RunTimers()
    A3.Runtime.Identity.FlushUnitAuraIdentityReveal()
end
local function Frame(unit)
    local frame = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    frame.MSUFUnitKey = unit
    return frame
end
local function Enable(frame)
    A3.BumpRuntimeConfig()
    assert(A3.EnableFrame(frame), tostring(A3.nativeAuraRuntimeError))
    Drain()
end

-- Edit Mode hides the live auras of every unit it previews, also of one without a single preview lane, whose dispel
-- highlights are children of the same root. Leaving gives each root its own alpha back.
do
    local function DispelOnly(unit, showKey, lanes)
        local frame = Frame(unit)
        frame.MSUFSpec = { border = { dispel = true, dispelTrigger = "DISPEL_TYPE", layer = 0 } }
        db.perUnit = db.perUnit or {}
        db.perUnit[unit] = db.perUnit[unit] or {}
        db.perUnit[unit].layoutShared = { showBuffs = lanes, showDebuffs = lanes }
        db[showKey] = true
        Enable(frame)
        return frame.Auras
    end
    Model.CustomContainer("player", 4, true).enabled = false
    local player, focus = DispelOnly("player", "showPlayer", false), DispelOnly("focus", "showFocus", false)
    local pet = DispelOnly("pet", "showPet", true)
    focus:SetAlpha(0.5)
    local EM, globals = A3.EditMode, h.core.PublicGlobals
    local function EditMode(on)
        h.env.MSUF_UnitEditModeActive, globals.MSUF_UnitPreviewActive = on, on
        if not on then return A3.RefreshEditPreview() end
        for _, unit in ipairs({ "player", "focus", "pet" }) do EM.RefreshUnit(unit) end
        assert(player:GetAlpha() == 0 and focus:GetAlpha() == 0 and pet:GetAlpha() == 0, "Edit Mode left live auras on screen")
    end
    local function Restored(when)
        assert(player:GetAlpha() == 1 and focus:GetAlpha() == 0.5 and pet:GetAlpha() == 1,
            ("%s: aura roots at %s, %s, %s"):format(when, player:GetAlpha(), focus:GetAlpha(), pet:GetAlpha()))
    end
    EditMode(true)
    local groups = EM.groups or {}
    assert(not groups.player and not groups.focus and next(groups.pet), "the fixture needs two units without a preview lane")
    EditMode(false)
    Restored("after Edit Mode")
    EditMode(true)
    h:EnterCombat()
    EditMode(false)
    Restored("Edit Mode ended by combat")
    h:LeaveCombat()
    Drain()
    Restored("after combat")
    assert(player._msufA3EditModeAlpha == nil and focus._msufA3EditModeAlpha == nil, "the restore never finished")
end

print("auras3_unit_container_lifecycle_smoke " .. flavor .. ": OK")
