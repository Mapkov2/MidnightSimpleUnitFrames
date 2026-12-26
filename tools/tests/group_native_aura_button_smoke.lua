-- The native aura buttons of a party frame: the dispel icon and the dispel corner lie on the Layer the player chose.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()

local h = Harness.New(root, flavor, { beforeBoot = function(h)
    local env = h.env
    env.MAX_BOSS_FRAMES = 5
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    env.C_AddOns.IsAddOnLoaded = function() return true end
    env.UnitCanAssist = function() return true end
    env.UnitIsPlayerControlledOrGroupMember = function() return true end
    env.INVSLOT_MAINHAND, env.INVSLOT_OFFHAND = 16, 17
    local M = h.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "SetAuraSlotFilterString", "SetAuraSlotCandidateFilters",
        "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint", "SetFlowLayoutGrowthDirection",
        "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon", "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar",
        "ClearDurationBar", "SetDurationText", "ClearDurationText", "SetApplicationCount", "ClearApplicationCount",
        "AddDispelTypeTexture", "ClearDispelTypeTextures", "SetDispelTypeText", "ClearDispelTypeText" }) do
        M[name] = Noop
    end
    function M:SetMouseClickEnabled(enabled) self.clicks = enabled end
    function M:SetCancelAuraButtons(buttons) self.cancel = buttons end
    -- The native container builds its buttons at once and keeps them for as long as it lives.
    function M:AddAuraSlot(_, _, options) options.initializeFrame(env.CreateFrame("Button", nil, self)) end
    function M:AddAuraGroup(_, _, options)
        for _ = 1, 10 do options.initializeFrame(env.CreateFrame("Button", nil, self)) end
    end
    function M:SetEnabled(enabled) self.nativeEnabled = enabled end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(unit) self.nativeUnit = unit end
end })

local GF, A3 = h.GF, h.core.MSUF_Auras3
GF.EnsureDB()
local conf = GF.GetConf("party")
conf.enabled, conf.showPlayer = true, true
A3.EnsureDB().enabled = true

local function Apply()
    GF.InvalidateCompiledSpecs("party")
    GF.RefreshHeaderLayout()
    A3.BumpRuntimeConfig()
    h:RunTimers()
    h:RunDeferred()
end

local function Member(unit)
    for _, frame in ipairs(h:Children(GF.headers.party)) do
        if frame:GetAttribute("unit") == unit then return frame end
    end
    error(unit .. " has no party frame")
end

--- Every native button in a container that shows auras on this frame.
local function Buttons(frame, wanted)
    local found = {}
    for _, button in ipairs(h.widgets.frames) do
        if wanted(button) then
            local owner, live = button, false
            for _ = 1, 8 do
                if owner == nil or owner == frame then break end
                if owner.nativeUnit then live = owner:IsShown() and owner:IsEnabled() end
                owner = owner:GetParent()
            end
            if owner == frame and live then found[#found + 1] = button end
        end
    end
    return found
end

h:SetRoster({ "player", "party1" })
conf.dispelSymbolEnabled, conf.ciEnabled, conf.ciSlotTL = true, true, "dispel"
for _, layer in ipairs({ 0, 12, 30 }) do
    conf.dispelSymbolLayer, conf.ciLayer = layer, layer
    Apply()
    local frame = Member("party1")
    local want = h.UF.Layers.FrameElementLevel(frame, layer, 14, 8)
    for _, visual in ipairs({ "symbol", "corner" }) do
        local buttons = Buttons(frame, function(button) return button._msufA3DispelSensor == visual end)
        assert(#buttons > 0, "party1 has no dispel " .. visual)
        for _, button in ipairs(buttons) do
            assert(button:GetFrameLevel() == want, ("Layer %d: the dispel %s lies on level %d instead of %d")
                :format(layer, visual, button:GetFrameLevel(), want))
        end
    end
end

print("group_native_aura_button_smoke " .. flavor .. ": PASS")
