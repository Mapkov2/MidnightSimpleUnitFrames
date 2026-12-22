local root, client = assert(arg[1]), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local h = Harness.New(root, client, { beforeBoot = function(h)
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    h.env.C_AddOns.IsAddOnLoaded = function() return true end
    h.env.UnitCanAssist = function() return true end
    -- Native AddAuraSlot initializes the allocated button immediately.
    local M = h.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "SetAuraSlotFilterString",
        "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint",
        "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon",
        "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar", "SetDurationText",
        "ClearDurationText", "SetApplicationCount", "ClearApplicationCount", "AddDispelTypeTexture",
        "ClearDispelTypeTextures", "SetDispelTypeText", "ClearDispelTypeText", "SetCancelAuraButtons" }) do
        M[name] = Noop
    end
    function M:AddAuraSlot(_, _, options)
        local button = h.env.CreateFrame("Button", nil, self)
        options.initializeFrame(button)
    end
    function M:SetEnabled(e) self.nativeEnabled = e end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(u) self.nativeUnit = u end
end })

local A3 = h.core.MSUF_Auras3
local db = A3.EnsureDB()
local Model = A3.MenuModel
local function drain() h:RunTimers() h:RunTimers() end

-- The real name writer, with a plain SetText in place of the cached setter.
local ns = {}
assert(loadfile(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Text_Name.lua"))("Core", ns)
local writeName = ns.UFModuleFactories.TextName(nil, nil, nil, function(fs, v) fs:SetText(v) end, {}, math.floor,
    h.env.issecretvalue, string.byte, string.sub, tonumber)

local t = h.env.CreateFrame("Frame", nil, h.env.UIParent)
t.MSUFUnitKey = "target"
t.Health = h.env.CreateFrame("StatusBar", nil, t)
t.hpBar = t.Health
t.Health:SetStatusBarTexture("x")
t.nameText = t:CreateFontString()
t.Name = t.nameText
t.nameText:SetText("Alice")

local it = Model.CustomContainer("target", 1, true)
it.enabled, it.spellIDs, it.auraType = true, {}, "BUFF"
Model.AddCustomContainerSpell("target", 1, 1459, true)
it.frame = { type = "namecolor", color = { 1, 0, 0, 1 }, thickness = 3 }
db.showTarget = true
A3.BumpRuntimeConfig()
A3.EnableFrame(t)
drain()

local function overlayOf()
    for button in pairs(t._msufA3SpellIndicatorEffectButtons or {}) do
        local overlay = button._msufA3SpellIndicatorNameOverlay
        if overlay and overlay._msufA3NameSource then return overlay, button end
    end
end

local first = assert(overlayOf(), "no Name Overlay was built")
assert(first:GetText() == "Alice", "overlay did not copy the name at creation")
assert(t._msufNameTextMirror, "registration did not connect the name writer")
writeName(t, "Alma")
assert(first:GetText() == "Alma")

local function applyTarget()
    Model.Apply("target", "EDIT")
    drain()
end
it.frame.type = "border"
applyTarget()
assert(not overlayOf())
writeName(t, "Bob")
it.frame.type = "namecolor"
applyTarget()
assert(overlayOf() == first, "expected the parked overlay to return")
assert(first:GetText() == "Bob", "revived overlay still shows " .. first:GetText())
writeName(t, "Cathy")
assert(first:GetText() == "Cathy", "revived overlay stopped following the unit name")
it.enabled = false
applyTarget()
writeName(t, "Dana")
it.enabled = true
applyTarget()
assert(overlayOf() == first and first:GetText() == "Dana", "re-enabled overlay lost a name change")

print("aura_slot_reuse_smoke: PASS " .. client)
