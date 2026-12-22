-- What stays on a unit frame when its Auras 3 containers go away, against the real Core: the aura root after
-- Edit Mode, the reminder icons and the frame effects of a changed container, the auras of a replaced pet. And which
-- debuff lists stay on for a friendly unit.
-- Usage: lua tools/tests/auras3_unit_container_lifecycle_smoke.lua <repoRoot> [Mainline|Forever]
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
    h.env.INVSLOT_MAINHAND, h.env.INVSLOT_OFFHAND = 16, 17
    h.env.MAX_BOSS_FRAMES = 5 -- without it the core spawns no unit frames
    h.env.UnitCanAssist = function(_, unit) return unit ~= "target" and unit ~= "focus" end
    local exists = h.env.UnitExists
    h.env.UnitExists = function(unit) return unit == "target" or unit == "focus" or exists(unit) end
    h.env.UnitIsVisible = h.env.UnitExists
    h.env.UnitPhaseReason = function() return nil end
    local M = h.widgets.Methods
    local function Noop() end
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupLayout", "SetAuraGroupMaxFrameCount",
        "SetAuraGroupCandidateFilters", "SetAuraGroupSortMethod", "AddAuraGroup", "SetAuraSlotFilterString",
        "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "AddItemEnchantment", "SetFlowLayoutAnchorPoint",
        "SetFlowLayoutGrowthDirection", "SetFlowLayoutMaximumLineSize", "SetIcon", "ClearIcon", "SetDurationCooldown",
        "ClearDurationCooldown", "SetDurationBar", "ClearDurationBar", "SetDurationText", "ClearDurationText",
        "SetApplicationCount", "ClearApplicationCount", "AddDispelTypeTexture", "ClearDispelTypeTextures",
        "SetDispelTypeText", "ClearDispelTypeText", "SetCancelAuraButtons" }) do M[name] = Noop end
    function M:AddAuraSlot(key, _, options)
        options.initializeFrame(h.env.CreateFrame("Button", nil, self))
        self.nativeSlots = self.nativeSlots or {}
        self.nativeSlots[key] = true
    end
    function M:SetEnabled(enabled) self.nativeEnabled = enabled end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(unit) self.nativeUnit = unit end
    function M:UpdateAllAuras() self.nativeReads = (self.nativeReads or 0) + 1 end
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

-- Another pet takes over the "pet" token without an aura event, only with UNIT_PET. Every container of the Pet frame has to read
-- its unit again then, once, or the icons and the dispel border of the previous pet stay.
for _, hots in ipairs({ false, true }) do
    local pet, settings = h.UF.frames.pet, h.env.MSUF_DB.pet
    settings.petHoTsEnabled = hots
    Model.Apply("pet", "AURAS3_PET_HOTS")
    Drain()
    local containers = {}
    for key, container in pairs(pet.Auras) do
        if type(container) == "table" and container.nativeUnit == "pet" and container:IsVisible() then
            containers[key], container.nativeReads = container, 0
        end
    end
    assert(containers.Debuffs and containers.DispelSensorNeutral and (containers.PetHoTs ~= nil) == hots, "the fixture lacks a container")
    h:Event("UNIT_PET", "player")
    for key, container in pairs(containers) do
        assert(container.nativeReads == 1, ("a new pet, own HoTs %s: %s read its auras %d times, expected once"):format(
            hots and "on" or "off", key, container.nativeReads))
    end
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

-- Buff Reminder placeholders are siblings of their container on the unit frame. An edit that builds another
-- container takes the placeholders of the entries it drops with it and leaves the others; the edit back reuses the
-- parked container and shows its own again.
do
    local player, enchantReads = Frame("player"), 0
    h.env.C_PaperDollInfo = { GetTemporaryEnchantmentInfo = function() enchantReads = enchantReads + 1 end }
    local item = Model.CustomContainer("player", 1, true)
    item.enabled, item.spellIDs, item.placed.reminderEnabled = true, {}, true
    for _, id in ipairs({ 1459, 21562, 6673 }) do Model.AddCustomContainerSpell("player", 1, id, true) end
    item.reminderEnchantMainHand, item.reminderEnchantOffHand = true, true
    Enable(player)
    local function Shown(expected, when)
        local shown = {}
        for key, placeholder in pairs(player._msufA3SpellIndicatorMissingFrames) do
            if placeholder:IsShown() then shown[#shown + 1] = key:match("[^_]+$") end
        end
        table.sort(shown)
        shown = table.concat(shown, " ")
        assert(shown == expected, ("reminder icons %s: %s, expected %s"):format(when, shown, expected))
    end
    local function Apply()
        Model.Apply("player", "TEST")
        Drain()
    end
    -- One weapon read per enchant on screen, from one listening frame; none of either without an enchant.
    local function Enchants(count, when)
        enchantReads = 0
        h:Event("WEAPON_ENCHANT_CHANGED")
        local listening = 0
        for _, frame in ipairs(h.widgets.frames) do
            local handler = next(frame.events) and frame.scripts.OnEvent
            if handler and debug.getinfo(handler, "S").source:find("SpellIndicators_Reminders", 1, true) then listening = listening + 1 end
        end
        assert(enchantReads == count and listening == math.min(count, 1), ("enchant reminders %s: %d weapon reads, %d listeners, expected %d"):format(
            when, enchantReads, listening, count))
    end
    Shown("1459 21562 6673 mainHand offHand", "at the start")
    local first = player.Auras.SpellIndicators
    Enchants(2, "at the start")
    Model.RemoveCustomContainerSpell("player", 1, 6673)
    Apply()
    Shown("1459 21562 mainHand offHand", "after removing a spell")
    item.reminderEnchantOffHand = false
    Apply()
    Shown("1459 21562 mainHand", "after one enchant is off")
    Enchants(1, "after one enchant is off")
    item.reminderEnchantMainHand = false
    Apply()
    Shown("1459 21562", "after both enchants are off")
    Enchants(0, "after both enchants are off")
    item.reminderEnchantMainHand = true
    Apply()
    Shown("1459 21562 mainHand", "after one enchant is on again")
    Enchants(1, "after one enchant is on again")
    Model.AddCustomContainerSpell("player", 1, 6673, true)
    item.reminderEnchantOffHand = true
    Apply()
    assert(player.Auras.SpellIndicators == first, "the first container was not taken back")
    Shown("1459 21562 6673 mainHand offHand", "after the edits are undone")
    Enchants(2, "after the edits are undone")
end
-- Frame effects of two containers on one unit. Rebuilding one container drops only its own buttons from the frame's
-- effect list, so the other's Name color overlay keeps following the name. A name change while an overlay's container
-- is parked is caught up when the container comes back. Both orders: a debuff container left alone changes its place.
for _, order in ipairs({ { "BUFF", 1459, "DEBUFF", 589 }, { "DEBUFF", 589, "BUFF", 1459 } }) do
    local target = Frame("target")
    target.Health = h.env.CreateFrame("StatusBar", nil, target)
    target.hpBar = target.Health
    target.Health:SetStatusBarTexture("x")
    target.nameText = target:CreateFontString()
    local function Named(name)
        target.nameText:SetText(name)
        if target._msufNameTextMirror then target._msufNameTextMirror(target) end
    end
    local function Container(index, auraType, spell, effect)
        local item = Model.CustomContainer("target", index, true)
        item.enabled, item.spellIDs, item.auraType = true, {}, auraType
        Model.AddCustomContainerSpell("target", index, spell, true)
        item.frame = { type = effect, color = { 1, 0, 0, 1 }, thickness = 3 }
        return item
    end
    local function Apply()
        Model.Apply("target", "TEST")
        Drain()
    end
    local function Edit(item, effect)
        item.frame.type = effect
        Apply()
    end
    local function Listed()
        local byType, count = {}, 0
        for button in pairs(target._msufA3SpellIndicatorEffectButtons) do
            byType[button._msufA3FrameEffectApplied.type], count = button, count + 1
        end
        return byType, count
    end
    db.showTarget = true
    Named("Alice")
    local named, other = Container(1, order[1], order[2], "namecolor"), Container(2, order[3], order[4], "border")
    Enable(target)
    local before, count = Listed()
    local overlay = before.namecolor._msufA3SpellIndicatorNameOverlay
    assert(count == 2 and before.border and overlay:GetText() == "Alice", "the fixture needs a name overlay and a border")
    Edit(other, "glow")
    local after
    after, count = Listed()
    assert(after.namecolor == before.namecolor, "rebuilding one container dropped the effect of the other")
    assert(count == 2 and after.glow and not after.border, "the effect list does not hold the live buttons only")
    Named("Bob")
    assert(overlay:GetText() == "Bob", "the name overlay kept " .. overlay:GetText())
    Edit(named, "border")
    Named("Carol")
    assert(target._msufNameTextMirror == nil, "names are still copied without a name overlay")
    Edit(named, "namecolor")
    assert(Listed().namecolor == before.namecolor, "the first container was not taken back")
    assert(overlay:GetText() == "Carol", "the overlay came back with " .. overlay:GetText())
    Named("Dave")
    assert(overlay:GetText() == "Dave", "the overlay that came back does not follow the name")
    named.enabled = false
    Apply()
    after, count = Listed()
    assert(count == 1 and after.glow, "a container that is off keeps its effect listed, " .. count .. " in all")
    Named("Erin")
    assert(overlay:GetText() == "Dave" and target._msufNameTextMirror == nil, "names are still copied into the overlay of a container that is off")
    named.enabled = true
    Apply()
    assert(Listed().namecolor == before.namecolor, "the container turned on again was built anew")
    assert(overlay:GetText() == "Erin", "the overlay turned on again shows " .. overlay:GetText())
end
-- A blacklist excludes individual auras. It must not hide an ordinary lane's entire effect on the opposite reaction.
do
    local function Check(unit, kind)
        local cfg, frame = db.perUnit[unit], Frame(unit)
        local helpful = kind == "buff"
        local excluded = helpful and 1459 or 589
        cfg.layoutShared = { showBuffs = helpful, showDebuffs = not helpful, [kind .. "FrameEffectType"] = "border" }
        cfg.filters = { buffs = { enabled = true }, debuffs = { enabled = true } }
        cfg.blacklist = { [kind .. "s"] = { spells = { [excluded] = true } } }
        Enable(frame)
        local function CheckEffect()
            local lane = frame.Auras[helpful and "Buffs" or "Debuffs"]
            local effect = frame.Auras.LaneEffects
            assert(lane:IsEnabled() and lane:GetAlpha() > 0, "the fixture needs a visible icon lane")
            assert(effect:IsEnabled() and effect:GetAlpha() > 0, unit .. " " .. kind .. " blacklist hid the entire lane effect")
            local slot = effect._msufA3NativeLaneConfig.slots[1]
            assert(slot.candidateFilters.excludeSpellIDs[excluded] and not slot.candidateFilters.includeSpellIDs, "the native exclusion was lost")
        end
        CheckEffect()
        if helpful then
            -- A true inclusion list still requires an assistable unit, even with the same exclusion.
            cfg.filters.buffs.highlights = true
            Model.Apply(unit, "TEST")
            Drain()
            local effect = frame.Auras.LaneEffects
            assert(effect._msufA3NativeLaneConfig.slots[1].candidateFilters.includeSpellIDs, "expected exact-ID highlights")
            assert(not effect:IsEnabled() and effect:GetAlpha() == 0, "exact buff effect escaped its identity gate")
            cfg.filters.buffs.highlights = false
            Model.Apply(unit, "TEST")
            Drain()
            CheckEffect()
        end
    end
    Check("target", "buff")
    Check("focus", "buff")
    Check("player", "debuff")
end
-- Blizzard matches a never-secret debuff (Sated, Exhaustion) by spell ID on friendly units too, every other debuff only on
-- enemies. So a list that names one stays on for friends, and a list without one, which can show nothing there, is off.
do
    local SATED, OTHER, MISTYPED = 57723, 589, 5772457723
    h.env.Enum = setmetatable({ SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 } }, { __index = h.env.Enum })
    h.env.C_Secrets = setmetatable({ GetSpellAuraSecrecy = function(spellID)
        assert(spellID < 2 ^ 31, "bad argument #1 to 'GetSpellAuraSecrecy' (outside of expected range)")
        return spellID == SATED and 0 or 2
    end }, { __index = h.env.C_Secrets })
    local function Check(unit, spells, expected)
        local frame, item = Frame(unit), Model.CustomContainer(unit, 1, true)
        Model.CustomContainer(unit, 2, true).enabled = false
        item.enabled, item.auraType, item.placed.reminderEnabled = true, "DEBUFF", false
        item.spellIDs, item.frame = table.concat(spells, ", "), { type = "border", thickness = 3 }
        Enable(frame)
        for what, key in pairs({ icons = "CustomAuras1", ["frame effect"] = "SpellIndicators" }) do
            local container = frame.Auras[key]
            assert((container:IsEnabled() and container:GetAlpha() > 0) == expected, ("%s of the debuff list %s on %s: expected %s"):format(
                what, item.spellIDs, unit, expected and "on" or "off"))
        end
    end
    Check("player", { SATED }, true)
    Check("player", { OTHER, SATED }, true)
    Check("player", { OTHER, MISTYPED }, false)
    Check("target", { OTHER }, true)

    -- The same for the corner marks of a party member.
    local conf = h.GF.GetConf("party")
    conf.enabled, conf.showPlayer, conf.ciEnabled = true, false, true
    conf.ciSlotTL, conf.ciCustomTL = "custom", { spells = tostring(SATED), filter = "HARMFUL" }
    conf.ciSlotTR, conf.ciCustomTR = "custom", { spells = OTHER .. " " .. MISTYPED, filter = "HARMFUL" }
    h.GF.InvalidateCompiledSpecs("party")
    h.GF.RefreshHeaderLayout()
    h:SetRoster({ "player", "party1" })
    h:Event("GROUP_ROSTER_UPDATE")
    Drain()
    local function Corner(slot)
        for _, container in ipairs(h.widgets.frames) do
            if container.nativeUnit == "party1" and container.nativeSlots and container.nativeSlots["msuf_si_corner_" .. slot] then
                return container:IsEnabled() and container:GetAlpha() > 0
            end
        end
        error("no container owns the corner mark " .. slot)
    end
    assert(Corner("TL"), "the corner mark for Sated stays hidden on a party member")
    assert(not Corner("TR"), "a corner mark that can match nothing on a party member is on")
end
print("auras3_unit_container_lifecycle_smoke " .. flavor .. ": OK")
