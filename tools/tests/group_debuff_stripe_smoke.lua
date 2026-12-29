-- Group Frames > Debuff Stripe: a member with a debuff carries the stripe on every client, with the chosen edge, height,
-- colour and opacity. It follows the Debuffs filter of the group, needs no aura icons and goes with the debuff.
-- Corner Indicators > Dispellable: the scan clients light the chosen corners for a debuff the player can dispel.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local classic = flavor == "Vanilla" or flavor == "TBC" or flavor == "Mists"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()

local WEAKENED = 6788
local present, slots, lookups = true, {}, 0
local debuff = { name = "Weakened Soul", icon = 136211, applications = 0, duration = 15, expirationTime = 500, spellId = WEAKENED,
    sourceUnit = "party2", isHelpful = false, isHarmful = true, isFromPlayerOrPlayerPet = false, auraInstanceID = 77 }

local h = Harness.New(root, flavor, { beforeBoot = function(h)
    local env = h.env
    env.MAX_BOSS_FRAMES = 5
    if classic then
        local auras = env.C_UnitAuras
        local function Has(unit, filter)
            return present and unit == "party1" and (filter == "HARMFUL"
                or debuff.dispelName ~= nil and filter == h.world.core.Client.DispellableDebuffFilter)
        end
        auras.GetAuraSlots = function(unit, filter) if Has(unit, filter) then return nil, 1 end end
        auras.GetAuraDataBySlot = function(unit) return present and unit == "party1" and debuff or nil end
        auras.GetAuraDataByIndex = function(unit, index, filter)
            lookups = lookups + 1
            return index == 1 and Has(unit, filter) and debuff or nil
        end
        auras.GetAuraDataByAuraInstanceID = function(unit, id) return present and unit == "party1" and id == 77 and debuff or nil end
        return
    end
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    env.C_AddOns.IsAddOnLoaded = function() return true end
    env.UnitCanAssist = function() return true end
    env.INVSLOT_MAINHAND, env.INVSLOT_OFFHAND = 16, 17
    local M = h.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "SetAuraSlotSortMethod", "AddItemEnchantment",
        "SetFlowLayoutAnchorPoint", "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon",
        "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar", "SetDurationText",
        "ClearDurationText", "SetApplicationCount", "ClearApplicationCount", "AddDispelTypeTexture", "ClearDispelTypeTextures",
        "SetDispelTypeText", "ClearDispelTypeText", "SetCancelAuraButtons" }) do
        M[name] = Noop
    end
    -- The native container builds the button of a slot at once and shows it while an aura passes the slot's filters.
    function M:AddAuraSlot(key, filter, options)
        local button = env.CreateFrame("Button", nil, self)
        button.filter = filter
        self.slots = self.slots or {}
        self.slots[key], slots[#slots + 1] = button, button
        options.initializeFrame(button)
    end
    function M:SetAuraSlotFilterString(key, filter) self.slots[key].filter = filter end
    function M:SetAuraSlotCandidateFilters(key, filters) self.slots[key].candidates = filters end
    function M:SetEnabled(enabled) self.nativeEnabled = enabled end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(unit) self.nativeUnit = unit end
end })

local GF, A3 = h.GF, h.core.MSUF_Auras3
GF.EnsureDB()
local conf = GF.GetConf("party")
conf.enabled = true
A3.EnsureDB().enabled = true
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")

local function Member()
    for _, frame in ipairs(h:Children(GF.headers.party)) do
        if frame:GetAttribute("unit") == "party1" then return frame end
    end
end

local function Apply()
    GF.RefreshAll()
    h:RunTimers()
    h:RunDeferred()
    if classic then h:Event("UNIT_AURA", "party1", { isFullUpdate = true }) end
    h:RunTimers()
    h:RunDeferred()
end

--- The stripe of party1 as the player sees it, or "none".
local function Stripe()
    local frame = assert(Member(), "party1 has no frame")
    local region, r, g, b, a
    if classic then
        region = frame.MSUFGFDebuffStripe
        if not (region and region:IsShown()) then return "none" end
        r, g, b, a = region._msufGFVisualColorR, region._msufGFVisualColorG, region._msufGFVisualColorB, region._msufGFVisualColorA
    else
        for _, button in ipairs(slots) do
            local container = button:GetParent()
            local excluded = button.candidates and button.candidates.excludeSpellIDs
            local ids = excluded or {}
            local tint = button._msufA3DispelSensorRegion
            if present and tint and button.filter == "HARMFUL" and not ids[WEAKENED] and container.nativeUnit == "party1"
                and container:IsEnabled() and container:IsVisible() then
                assert(not region, "party1 carries two stripes")
                region, a = tint, button:GetAlpha()
                r, g, b = tint:GetVertexColor()
            end
        end
        if not region then return "none" end
    end
    local first, on = region:GetPoint(1)
    local second = region:GetPoint(2)
    assert(on == (frame.hpBar or frame.Health), "the stripe does not lie on the health bar")
    return ("%s-%s %d px %.2f/%.2f/%.2f at %.2f"):format(first, second, region:GetHeight(), r, g, b, a)
end

local function Check(want, what)
    Apply()
    local got = Stripe()
    assert(got == want, what .. ": " .. got .. " instead of " .. want)
end

Check("none", "Debuff Stripe off")
conf.debuffStripeEnabled = true
Check("BOTTOMLEFT-BOTTOMRIGHT 3 px 0.80/0.20/0.20 at 0.60", "Debuff Stripe on, everything else as it comes")
conf.debuffStripeEdge, conf.debuffStripeHeight, conf.debuffStripeAlpha = "TOP", 6, 0.9
conf.debuffStripeColorR, conf.debuffStripeColorG, conf.debuffStripeColorB = 0.1, 0.5, 1
local changed = "TOPLEFT-TOPRIGHT 6 px 0.10/0.50/1.00 at 0.90"
Check(changed, "another edge, height, colour and opacity")

-- Every aura icon and every other dispel display is off.
conf.auras.enabled, conf.dispelEnabled, conf.hlDispelEnabled, conf.ciEnabled = false, false, false, false
Check(changed, "no aura icons")
conf.auras.enabled = true
conf.auras.debuff.blacklist = { spells = { [WEAKENED] = true } }
Check("none", "a debuff on the blacklist")
conf.auras.debuff.blacklist = nil
present = false
Check("none", "no debuff")
present = true
Check(changed, "the debuff is back")

-- The stripe alone starts no Lua visuals where the client draws it.
if not classic then
    conf.targetIndicator, conf.hlFocusEnabled, conf.deadBgEnabled, conf.nameBarEnabled = false, false, false, false
    conf.healthFadeEnabled = false
    Apply()
    assert(not Member()._msufActiveElements.GroupVisuals, "the native stripe keeps the Lua group visuals running")
end
conf.debuffStripeEnabled = false
Check("none", "Debuff Stripe off again")

if classic then
    --- The lit corners of party1 as the player sees them, or "none".
    local function Corners()
        local host, lit = Member()._msufA3ClassicDispelCornerHost, {}
        for _, region in ipairs(host and host:IsVisible() and host.regions or {}) do
            if region:IsShown() then
                local point, on, _, x, y = region:GetPoint(1)
                assert(on == host and host:GetParent() == Member(), "a corner does not lie on the member's frame")
                lit[#lit + 1] = ("%s %d/%d %d px %.2f/%.2f/%.2f"):format(point, x, y, region:GetWidth(),
                    region._aCTR, region._aCTG, region._aCTB)
            end
        end
        return #lit > 0 and table.concat(lit, ", ") or "none"
    end
    local function CheckCorners(want, what)
        local got = Corners()
        assert(got == want, "Corner indicators, " .. what .. ": " .. got .. " instead of " .. want)
    end
    conf.ciEnabled, conf.auras.enabled = true, false
    assert(conf.ciSlotTL == "dispel", "precondition: Dispellable is no longer the factory choice of the top left corner")
    Apply()
    CheckCorners("none", "a debuff nobody dispels")
    -- Not Magic: its type colour is close to the frame's dispel colour, which the squares take for every type.
    debuff.dispelName = "Disease"
    Apply()
    CheckCorners("TOPLEFT 2/-2 8 px 0.25/0.75/1.00", "factory settings, every other dispel display and all icons off")
    local host = Member()._msufA3ClassicDispelCornerHost
    assert(host:GetFrameLevel() == h.core.UF.Layers.FrameElementLevel(Member(), conf.ciLayer, 7, 8), "the corners ignore their Layer")
    present = false
    h:Event("UNIT_AURA", "party1", { removedAuraInstanceIDs = { 77 } })
    CheckCorners("none", "the debuff was dispelled")
    present = true
    h:Event("UNIT_AURA", "party1", { addedAuras = { debuff } })
    CheckCorners("TOPLEFT 2/-2 8 px 0.25/0.75/1.00", "a new debuff")
    lookups = 0
    h:Event("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 77 } })
    assert(lookups == 0, "a refreshed debuff looked the corners up again")
    conf.ciSlotTL, conf.ciSlotBR, conf.ciSize = "none", "dispel", 12
    Apply()
    CheckCorners("BOTTOMRIGHT -2/2 12 px 0.25/0.75/1.00", "another corner and size")
    conf.ciSlotBR = "none"
    Apply()
    CheckCorners("none", "no corner set to Dispellable")
end
print("group_debuff_stripe_smoke " .. flavor .. ": PASS")
