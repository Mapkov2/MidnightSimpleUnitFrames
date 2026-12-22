local root, client = assert(arg[1]), arg[2] or "Mainline"
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local reads = 0
local h = Harness.New(root, client, { beforeBoot = function(h)
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    h.env.C_AddOns.IsAddOnLoaded = function() return true end
    h.env.UnitCanAssist = function() return true end
    h.env.INVSLOT_MAINHAND, h.env.INVSLOT_OFFHAND = 16, 17
    h.env.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() reads = reads + 1 end }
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

local player = h.env.CreateFrame("Frame", nil, h.env.UIParent)
player.MSUFUnitKey = "player"
local row = Model.CustomContainer("player", 1, true)
row.enabled, row.spellIDs, row.auraType = true, {}, "BUFF"
row.placed = { max = 4, reminderEnabled = true }
row.reminderEnchantMainHand, row.reminderEnchantOffHand = true, true
assert(Model.AddCustomContainerSpell("player", 1, 1459, true))
assert(Model.AddCustomContainerSpell("player", 1, 22812, true))
local function applyPlayer()
    Model.Apply("player", "EDIT")
    drain()
end
db.showPlayer = true
A3.BumpRuntimeConfig()
A3.EnableFrame(player)
drain()
local function placeholder(id)
    local prefix = type(id) == "number" and "msuf_si_reminder_1_" or "msuf_si_reminderench_1_"
    return assert(player._msufA3SpellIndicatorMissingFrames[prefix .. id], "missing placeholder " .. id)
end
local function weaponReads()
    reads = 0
    h.widgets:FireEvent("WEAPON_ENCHANT_CHANGED")
    return reads
end
local a, b = placeholder(1459), placeholder(22812)
local main, off = placeholder("mainHand"), placeholder("offHand")
assert(a:IsShown() and b:IsShown() and main:IsShown() and off:IsShown() and weaponReads() == 2)
assert(Model.RemoveCustomContainerSpell("player", 1, 22812))
applyPlayer()
assert(a:IsShown() and not b:IsShown(), "removed spell left a visible placeholder")
assert(Model.AddCustomContainerSpell("player", 1, 22812, true))
applyPlayer()
assert(a:IsShown() and b:IsShown() and placeholder(22812) == b)
row.reminderEnchantOffHand = false
applyPlayer()
assert(main:IsShown() and not off:IsShown() and weaponReads() == 1, "removed hand remained active")
assert(a:IsShown() and b:IsShown(), "retiring the enchant row hid a spell")

local driver
for _, frame in ipairs(h.widgets.frames) do
    if frame:IsEventRegistered("WEAPON_ENCHANT_CHANGED") and frame:IsEventRegistered("WEAPON_SLOT_CHANGED") then
        driver = frame
    end
end
assert(driver and driver:IsEventRegistered("PLAYER_ENTERING_WORLD"))
row.reminderEnchantMainHand = false
applyPlayer()
assert(not main:IsShown() and weaponReads() == 0)
assert(not next(driver.events), "idle weapon driver kept its events")
row.reminderEnchantMainHand, row.reminderEnchantOffHand = true, true
applyPlayer()
assert(driver:IsEventRegistered("WEAPON_ENCHANT_CHANGED") and driver:IsEventRegistered("WEAPON_SLOT_CHANGED"))
assert(driver:IsEventRegistered("PLAYER_ENTERING_WORLD") and weaponReads() == 2, "weapon tracking did not restart")

do
    local button = h.env.CreateFrame("Button", nil, h.env.UIParent)
    local borders, created = h.core.BorderStyles, 0
    local create = button.CreateTexture
    function button:CreateTexture(name, layer, template, level)
        created = created + 1
        local tex = create(self, name, layer, template, level)
        function tex:SetDrawLayer(l, n) self.layer, self.level = l, n end
        tex:SetDrawLayer(layer, level)
        return tex
    end
    local style = { borderEnabled = true, borderR = 1, borderG = 1, borderB = 1, borderA = 1 }
    for i = 0, 10 do
        local inner = i % 2 == 1
        local id = inner and "SHADOW" or "GLOW"
        style.borderPlacement, style.borderTexture = borders.Placement(id), assert(borders.Resolve(id))
        style.borderEdge = borders.EdgeSize(id, 2)
        A3.ApplyIconStyleSkinned(button, style, 32, "RECTANGLE")
        assert(created == 8, "one icon created " .. created .. " border regions")
        for _, piece in ipairs(button._msufA3StyleBorderPieces) do
            assert(piece:IsShown() and piece.layer == (inner and "ARTWORK" or "BORDER") and piece.level == (inner and 7 or -1))
        end
    end
end

do
    local saved = row.spellIDs
    for _, value in ipairs({ "0", "#0", "spell:0", "2147483648", "145900000000000000", "#145900000000000000",
        "spell:145900000000000000", string.rep("9", 400) }) do
        local ok, reason = Model.AddCustomContainerSpell("player", 1, value, true)
        assert(not ok and reason == "invalid" and row.spellIDs == saved, "accepted invalid spell ID " .. value)
    end
    assert(Model.AddCustomContainerSpell("player", 1, "#2147483647", true))
    assert(Model.RemoveCustomContainerSpell("player", 1, "spell:2147483647"))
    assert(row.spellIDs == saved, "spell list changed across a maximum ID round trip")
end

print("aura_slot_reuse_smoke: PASS " .. client)
