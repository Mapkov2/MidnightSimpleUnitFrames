-- The native aura buttons of a party frame: the dispel icon and the dispel corner lie on the Layer the player chose,
-- every dispel display keeps its opacity when Blizzard paints it, icons and weapon enchants keep theirs in a container
-- they share, only the buffs of the player's own unit frame take a right-click, and a dispel display that a fight built
-- takes the shape of its frame when the fight is over.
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
        "SetAuraSlotSortMethod", "SetItemEnchantmentLayout", "SetFlowLayoutAxis", "SetFlowLayoutAnchorPoint", "SetFlowLayoutGrowthDirection",
        "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon", "SetDurationCooldown", "ClearDurationCooldown", "SetDurationBar",
        "ClearDurationBar", "SetDurationText", "ClearDurationText", "SetApplicationCount", "ClearApplicationCount",
        "ClearDispelTypeTextures", "SetDispelTypeText", "ClearDispelTypeText", "SetSpellName", "ClearSpellName" }) do
        M[name] = Noop
    end
    function M:SetMouseClickEnabled(enabled) self.clicks = enabled end
    function M:SetCancelAuraButtons(buttons) self.cancel = buttons end
    -- Blizzard paints the texture with SetVertexColor(r, g, b, 1). A texture has one alpha: the 4th value replaces it.
    function M:AddDispelTypeTexture(region)
        region:GetParent().sealed = region
        region:SetAlpha(1)
    end
    -- The native container builds its buttons at once and keeps them for as long as it lives.
    function M:AddAuraSlot(_, _, options) options.initializeFrame(env.CreateFrame("Button", nil, self)) end
    function M:AddAuraGroup(_, _, options)
        for _ = 1, 10 do options.initializeFrame(env.CreateFrame("Button", nil, self)) end
    end
    function M:AddItemEnchantment(_, options)
        local button = env.CreateFrame("Button", nil, self)
        button.enchant = true
        options.initializeFrame(button)
    end
    function M:AddAuraShownAnimation(group) self.entrance = group end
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

-- What the player sees while a debuff is up: the alpha of the painted texture and of everything up to its container.
local function Opacity(region, frame)
    local alpha, owner = 1, region
    while owner ~= frame do
        alpha, owner = alpha * owner:GetAlpha(), owner:GetParent()
    end
    return alpha
end
conf.dispelOverlayEnabled = true
for _, opacity in ipairs({ 0.3, 1 }) do
    conf.dispelSymbolAlpha, conf.ciAlpha, conf.dispelOverlayAlpha = opacity, opacity, opacity
    Apply()
    local frame = Member("party1")
    for _, visual in ipairs({ "symbol", "corner", "overlay" }) do
        local buttons = Buttons(frame, function(button) return button._msufA3DispelSensor == visual end)
        assert(#buttons > 0, "party1 has no dispel " .. visual)
        for _, button in ipairs(buttons) do
            local shown = Opacity(button.sealed, frame)
            assert(math.abs(shown - opacity) < 0.001, ("the dispel %s is drawn at %.2f instead of %.2f"):format(visual, shown, opacity))
        end
    end
end
conf.dispelOverlayEnabled = false

-- An icon in a container it shares carries its own opacity, an indicator with a frame effect leaves it to its visual host.
-- An Alpha animation replaces the opacity of the button while it runs, so the entrance has to end there.
local function Icons(frame, opacity, what, wanted)
    local buttons = Buttons(frame, function(button) return button._msufA3Prepared and wanted(button) end)
    assert(#buttons > 0, what .. " has no icon")
    for _, button in ipairs(buttons) do
        local shown = Opacity(button._msufA3SpellIndicatorVisualHost or button, frame)
        assert(math.abs(shown - opacity) < 0.001, ("%s: an icon is drawn at %.2f instead of %.2f"):format(what, shown, opacity))
        for _, animation in ipairs(button.entrance and button.entrance.animations or {}) do
            local final = animation.objectType == "Alpha" and animation.toAlpha
            assert(not final or final == button:GetAlpha(), ("%s: an icon fades in to %.2f and drops to %.2f"):format(
                what, final or 0, button:GetAlpha()))
        end
    end
    return buttons
end
local function OfKind(kind) return function(button) return button._msufA3LaneKind == kind end end
A3.EnsureDB().shared.animateNewIcons = true
local spec = "RestorationDruid"
for key, ids in pairs(GF.SpellIndicators.SpellIDs) do if ids.Rejuvenation and not GF.SpellIndicators.SpellIDs[spec] then spec = key end end
conf.spellIndicators = { enabled = true, spec = spec, style = { alpha = 0.4 }, specs = { [spec] = { Rejuvenation = {
    enabled = true, placed = { type = "icon", size = 20, anchor = "TOPLEFT", x = 0, y = 0 } } } } }
conf.auras.buff.behindBar, conf.auras.buff.behindBarAlpha = true, 40
for _, max in ipairs({ 1, 4 }) do
    conf.auras.buff.max = max
    Apply()
    for _, button in ipairs(Icons(Member("party1"), 0.4, "party1, " .. max .. " buffs", OfKind("buff"))) do
        assert(button.entrance, "a buff has no entrance animation")
    end
end
assert(Icons(Member("party1"), 0.4, "Spell Indicator", OfKind("spellIndicator"))[1].entrance, "no entrance animation")
conf.spellIndicators, conf.auras.buff.behindBar, A3.EnsureDB().shared.animateNewIcons = nil, nil, nil

local function Buffs(frame)
    local buttons = Buttons(frame, function(button) return button._msufA3LaneKind == "buff" end)
    assert(#buttons > 0, "no buff buttons")
    return buttons
end
local function ClickThrough(frame, what)
    for _, button in ipairs(Buffs(frame)) do
        assert(button.clicks == false and button.cancel == nil, what .. ": a buff icon takes the mouse click of its frame")
    end
end
for _, max in ipairs({ 1, 4 }) do
    conf.auras.buff.max = max
    Apply()
    ClickThrough(Member("party1"), "party1")
    ClickThrough(Member("player"), "the player's own party frame")
end

-- The buffs of the player's unit frame keep the right-click that cancels them.
local player = h.env.CreateFrame("Frame", nil, h.env.UIParent)
player.MSUFUnitKey = "player"
local db = A3.EnsureDB()
db.showPlayer = true
A3.BumpRuntimeConfig()
A3.EnableFrame(player)
h:RunTimers()
local cancelable = 0
for _, button in ipairs(Buffs(player)) do
    if button.clicks and button.cancel == "RightButtonUp" then cancelable = cancelable + 1 end
end
assert(cancelable > 0, "the player's unit frame lost the right-click that cancels a buff")

-- Weapon enchants stand in the row of the buffs, in a container of their own and in the shared one of combined aura bars.
local lanes = A3.LaneKeySchema.LANE_SPECS
db.perUnit.player = db.perUnit.player or {}
local own = db.perUnit.player
own.layout, own.layoutShared = own.layout or {}, own.layoutShared or {}
own.layout[lanes.buff.opacityPercentKey], db.shared.showWeaponEnchants = 40, true
own.layoutShared[lanes.buff.showKey], own.layoutShared[lanes.debuff.showKey] = true, true
for _, combined in ipairs({ false, true }) do
    own.layoutShared[lanes.buff.showAuraBarsKey], own.layoutShared[lanes.debuff.showAuraBarsKey] = combined, combined
    own.layoutShared[lanes.buff.auraBarStyleKey] = { combineDebuffs = combined }
    A3.BumpRuntimeConfig()
    A3.EnableFrame(player)
    h:RunTimers()
    h:RunDeferred()
    local what, enchants = combined and "combined bars" or "icons", 0
    for _, button in ipairs(Icons(player, 0.4, what, OfKind("buff"))) do
        if button.enchant then enchants = enchants + 1 end
    end
    assert(enchants == 2, what .. ": the weapon enchants are missing")
end

-- The client seals the regions of a native button, so one built in a fight can only be replaced.
local bars = h.env.MSUF_DB.bars
bars.roundedFramesEnabled, bars.roundedGroupFrames = true, true
h.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
-- Aura icons and symbols have rebuilt their container after a fight already, so only the displays on the bar are on here.
conf.dispelSymbolEnabled, conf.ciEnabled, conf.auras.enabled = false, false, false
conf.dispelOverlayEnabled, conf.debuffStripeEnabled, conf.dispelEnabled, conf.hlDispelEnabled = true, true, true, true
Apply()
local function Shaped(unit)
    local shaped, square = 0, 0
    for _, host in ipairs(Buttons(Member(unit), function(button)
        return button._msufA3DispelSensor == "overlay" or button._msufA3DispelSensor == "border"
    end)) do
        local region = host._msufA3DispelSensorRegion or host.sealed
        local fits = host._msufA3DispelSensor == "overlay" and #region.masks > 0
            or host._msufA3DispelSensor == "border" and region.texture ~= "Interface\\Buttons\\WHITE8X8"
        if fits then shaped = shaped + 1 else square = square + 1 end
    end
    return shaped, square
end
local shaped, square = Shaped("party1")
assert(shaped == 3 and square == 0, ("party1 has %d shaped and %d square dispel displays"):format(shaped, square))
local function Settle()
    h:RunTimers()
    h:RunDeferred()
end
local function Roster(...)
    h:SetRoster({ "player", ... })
    h:Event("GROUP_ROSTER_UPDATE")
    Settle()
end
local function ShapedAfterFight(unit)
    shaped, square = Shaped(unit)
    assert(shaped + square == 3, unit .. " has no dispel displays during the fight")
    h:LeaveCombat()
    Settle()
    shaped, square = Shaped(unit)
    assert(shaped == 3 and square == 0, ("after the fight %s keeps %d square dispel displays"):format(unit, square))
    assert(not Member(unit)._msufA3PendingTintMask, unit .. " still waits for its shape")
end
h:EnterCombat()
Roster("party1", "party2")
ShapedAfterFight("party2")
-- A member who left before the end of that fight brings the unshaped displays into the next one.
h:EnterCombat()
Roster("party1", "party2", "party3")
Roster("party1", "party2")
h:LeaveCombat()
Settle()
h:EnterCombat()
Roster("party1", "party2", "party3")
ShapedAfterFight("party3")
print("group_native_aura_button_smoke " .. flavor .. ": PASS")
