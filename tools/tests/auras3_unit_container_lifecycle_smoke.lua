-- What stays on a unit frame when its Auras 3 containers go away, against the real Core: the aura root after
-- Edit Mode, the reminder icons and the frame effects of a changed container, the auras of a replaced pet, and what comes
-- after a container that Blizzard's code stopped updating. And which debuff lists stay on for a friendly unit, and where a
-- reminder takes a click.
-- Usage: lua tools/tests/auras3_unit_container_lifecycle_smoke.lua <repoRoot> [Mainline|Forever]
local root, flavor = assert(arg[1], "repo root required"):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")

-- The native container surface the harness does not carry. AddAuraSlot builds its one button at once, as the
-- client does (Blizzard_AuraContainerFrameProviders.lua).
local h = Harness.New(root, flavor, { beforeBoot = function(h)
    h.env.issecretvalue = Secrets.IsSecret
    local loadGraph = h.world.LoadGraph
    function h.world:LoadGraph(addon, ...)
        if addon ~= "MidnightSimpleUnitFrames_Options" then return loadGraph(self, addon, ...) end
    end
    h.env.C_AddOns.IsAddOnLoaded = function() return true end
    h.env.INVSLOT_MAINHAND, h.env.INVSLOT_OFFHAND = 16, 17
    h.env.TotemFrame = false
    h.env.UnitPowerMax = function() return 0 end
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
    -- A request schedules the container's one update only when the container is clean, and only an update that reaches its end
    -- makes it clean again (Blizzard_SharedXML/MixinUtil.lua, DirtyPhaseMixin; Blizzard_ManagedAuraContainer.lua, OnDirtyChanged).
    local function Request(self)
        if not self.nativeDirty then self.nativeDirty, self.nativeMode = true, 2 end
    end
    function M:UpdateAllAuras()
        self.nativeReads = (self.nativeReads or 0) + 1
        Request(self)
    end
    h.env.Enum = setmetatable({ OnUpdateMode = { Disabled = 0, RunWhenVisibleOnce = 2 },
        SecrecyLevel = { NeverSecret = 0, AlwaysSecret = 1, ContextuallySecret = 2 } }, { __index = h.env.Enum })
    -- Sated and Arcane Intellect are never secret.
    h.env.C_Secrets = setmetatable({ GetSpellAuraSecrecy = function(spellID)
        assert(spellID < 2 ^ 31, "bad argument #1 to 'GetSpellAuraSecrecy' (outside of expected range)")
        return (spellID == 57723 or spellID == 1459) and 0 or 2
    end }, { __index = h.env.C_Secrets })
    function M:GetOnUpdateMode() return self.nativeMode or 0 end
    function M:SetEnabled(enabled)
        self.nativeEnabled = enabled
        Request(self)
    end
    function M:IsEnabled() return self.nativeEnabled ~= false end
    function M:IsVisible()
        local frame = self
        while frame and frame.shown ~= false do frame = frame.parent end
        return frame == nil
    end
    function M:GetUnit() return self.nativeUnit end
    function M:SetUnit(unit)
        self.nativeUnit = unit
        Request(self)
    end
end })
local A3 = h.core.MSUF_Auras3
local Model, db = A3.MenuModel, A3.EnsureDB()
-- The native button and the preview use the same Pandemic painter. Width grows inward from a fixed padded outline.
do
    local button = h.env.CreateFrame("Button", nil, h.env.UIParent)
    local lane = { pandemicEnabled = true, iconShape = "CIRCLE", buttonWidth = 40, buttonHeight = 32, pandemicPadding = 1 }
    function button:AddPandemicRegion(region)
        assert(not self.pandemicRegion, "duplicate Pandemic registration")
        self.pandemicRegion = region
    end
    function button:ClearPandemicRegions() self.pandemicRegion = nil end
    button:SetSize(lane.buttonWidth, lane.buttonHeight)
    local host, hole
    local function Ring(thickness, preview)
        lane.pandemicThickness = thickness
        button._msufA3NativeButton = not preview
        if preview then
            assert(A3.ApplyPandemicVisual(button, lane, true) == host and host:IsShown())
        else
            assert(A3.BindPandemicRegion(button, lane))
            host = host or button.pandemicRegion
            assert(button.pandemicRegion == host and not host:IsShown())
        end
        local ring, pad = host.shapeBorder, lane.pandemicPadding
        assert(ring:IsShown() and host.tint:IsShown() == (lane.pandemicStyle == "BORDER_TINT"))
        for _, edge in ipairs(host.edges) do assert(not edge:IsShown()) end
        local top, owner, _, x, y = ring:GetPoint(1)
        local bottom, other, _, u, v = ring:GetPoint(2)
        assert(top == "TOPLEFT" and bottom == "BOTTOMRIGHT" and owner == button and other == button)
        assert(x == -pad and y == pad and u == pad and v == -pad, "Pandemic width moved the outer edge")
        local media = A3.IconShape.MEDIA[lane.iconShape]
        assert(ring:GetTexture() == (media.borderFill or media.swipe or media.mask), lane.iconShape .. " still paints a fixed ring")
        local w, hgt = button:GetSize()
        local innerW, innerH = w + 2 * (pad - thickness), hgt + 2 * (pad - thickness)
        if innerW <= 0 or innerH <= 0 then
            assert(ring:GetNumMaskTextures() == 0, "an exhausted opening must leave a solid circle")
            return
        end
        hole = hole or ring:GetMaskTexture(1)
        assert(hole and ring:GetNumMaskTextures() == 1 and ring:GetMaskTexture(1) == hole, "shape mask leaked on reuse")
        assert(hole:GetTexture() == media.hole and hole:GetPoint() == "CENTER", lane.iconShape .. " kept the wrong cutout")
        assert(hole:GetWidth() / 2 == innerW and hole:GetHeight() / 2 == innerH, lane.iconShape .. " has wrong Pandemic thickness")
    end
    local function CheckFiles(media)
        for _, path in ipairs({ media.hole, media.borderFill or media.swipe or media.mask }) do
            local file = assert(io.open(root .. "/" .. path:gsub("^Interface\\AddOns\\", ""):gsub("\\", "/"), "rb"))
            file:close()
        end
    end
    local shapes = { "BLIZZARD", "CIRCLE", "DIAMOND", "HEXAGON", "STAR" }
    for strength = 1, 5 do
        for _, name in ipairs({ "ROUNDED", "SLANTED", "SLANTED_MIRROR" }) do
            shapes[#shapes + 1] = A3.IconShape.AtStrength(name, strength)
        end
    end
    for _, style in ipairs({ "BORDER", "BORDER_TINT" }) do
        lane.pandemicStyle, lane.pandemicPadding = style, 1
        for _, shape in ipairs(shapes) do
            lane.iconShape = shape
            Ring(1)
            Ring(12)
            Ring(1)
            if style == "BORDER" then CheckFiles(A3.IconShape.MEDIA[shape]) end
        end
        lane.iconShape = "CIRCLE"
        Ring(1)
        lane.pandemicPadding = 6
        button:SetSize(40.5, 31.5)
        Ring(12, true)
        button:SetSize(lane.buttonWidth, lane.buttonHeight)
        lane.pandemicPadding = -8
        Ring(12)
        button:SetScale(0.75)
        Ring(2, true)
        button:SetScale(1)
        lane.pandemicStyle = "TINT"
        assert(A3.BindPandemicRegion(button, lane) and host.tint:IsShown() and not host.shapeBorder:IsShown())
        lane.iconShape, lane.pandemicStyle = "DIAMOND", style
        Ring(1)
        lane.iconShape = "BLIZZARD"
        Ring(1)
        lane.iconShape, lane.pandemicThickness = "RECTANGLE", 12
        assert(A3.BindPandemicRegion(button, lane) and not host.shapeBorder:IsShown())
        assert(host.shapeBorder:GetNumMaskTextures() == 0)
        for i, edge in ipairs(host.edges) do
            assert(edge:IsShown() and (i <= 2 and edge:GetHeight() or edge:GetWidth()) == 12)
        end
    end
end
-- A portrait lane uses the holder for icon geometry, but its Pandemic frame effect still binds to the owning health bar.
do
    local owner = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    owner.Health = h.env.CreateFrame("StatusBar", nil, owner)
    owner.hpBar = owner.Health
    owner.Health:SetStatusBarTexture("x")
    local holder = h.env.CreateFrame("Frame", nil, owner)
    holder._msufUnitFrameOwner = owner
    owner.MSUFPortraitHolder = holder
    local resolved = A3.Runtime.CustomConfig.ResolveLaneParentFrame(owner, { anchorTarget = "portrait" })
    assert(resolved == holder, "portrait lane geometry did not resolve its holder")
    -- Only a lane that keeps the portrait's place brings the holder of a switched-off portrait back, as an empty anchor.
    local Portrait = h.UF.elements.Portrait
    local Acquire, acquired = Portrait.AcquirePositionAnchor, nil
    Portrait.AcquirePositionAnchor = function(frame, portrait) acquired = frame == owner and portrait end
    local Resolve = A3.Runtime.CustomConfig.ResolveLaneParentFrame
    for _, enabled in ipairs({ true, false }) do
        for _, keeps in ipairs({ true, false }) do
            owner.MSUFSpec, acquired = { portrait = { enabled = enabled } }, nil
            assert(Resolve(owner, { anchorTarget = "portrait", portraitPositionWhenDisabled = keeps }) == holder,
                "portrait lane lost its holder")
            assert(acquired == (keeps and not enabled and owner.MSUFSpec.portrait or nil), "wrong portrait anchor for this lane")
        end
    end
    assert(Resolve(owner, { anchorTarget = "frame", portraitPositionWhenDisabled = true }) == owner and not acquired,
        "a lane off the portrait touched its holder")
    owner.MSUFPortraitHolder = nil
    assert(Resolve(owner, { anchorTarget = "portrait" }) == owner, "a frame without a portrait did not carry the lane itself")
    owner.MSUFPortraitHolder, owner.MSUFSpec = holder, nil
    Portrait.AcquirePositionAnchor = Acquire
    local button = h.env.CreateFrame("Button", nil, holder)
    function button:AddPandemicRegion(region) self.pandemicRegion = region end
    assert(A3.SpellIndicators.BindPandemicFrameEffect(button,
        { type = "border", color = { 1, 0, 0, 1 } }, resolved),
        "portrait Pandemic frame effect did not bind")
    assert(owner._msufA3SpellIndicatorEffectButtons and owner._msufA3SpellIndicatorEffectButtons[button],
        "portrait Pandemic frame effect did not register against its unit frame")
end
db.enabled = true

-- The rendered frame after an event: every visible container with a scheduled update runs it and shows the unit's person.
-- The one given is cut off before it reaches its end.
local people = {}
local function Updates(cutOff)
    for _, container in ipairs(h.widgets.frames) do
        if container.nativeMode == 2 and container:IsVisible() then
            container.nativeMode = 0
            if container ~= cutOff then container.nativeDirty, container.nativeShows = false, people[container.nativeUnit] end
        end
    end
end
local Scheduler = h.core.Scheduler
for key in pairs(Scheduler.pending) do Scheduler.pending[key] = nil end -- what other features queued at login
local function Drain(cutOff)
    Updates(cutOff)
    h:RunTimers()
    local nextFrame = Scheduler.frame:GetScript("OnUpdate")
    if nextFrame then nextFrame() end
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

-- Each priority group must drop BIG_DEFENSIVE on the first edit after creation, keeping the other tokens.
do
    local methods, player = h.widgets.Methods, h.UF.frames.player
    local add = methods.AddAuraGroup
    function methods:AddAuraGroup(key, filter)
        self.filters = self.filters or {}
        self.filters[key] = { value = filter, writes = 0 }
    end
    local item = Model.ResetCustomContainer("player", 1)
    item.enabled, item.auraType, item.placed.reminderEnabled = true, "BUFF", false
    item.spellIDs = "1459, 22812"
    item.filters.enabled, item.filters.bigDefensive, item.filters.onlyMine = true, true, true
    assert(Model.EnableCustomContainerSpellPriority("player", 1))
    Enable(player)
    methods.AddAuraGroup = add
    local owner = assert(player.Auras.CustomAuras1)
    local keys = assert(owner._msufA3PriorityGroupKeys)
    assert(#keys == 2)
    function owner:SetAuraGroupFilterString(key, filter)
        local group = assert(self.filters[key])
        group.value, group.writes = filter, group.writes + 1
    end
    local function Check(expected, writes)
        assert(player.Auras.CustomAuras1 == owner, "filter change rebuilt the priority groups")
        for _, key in ipairs(keys) do
            local group = owner.filters[key]
            assert(group.value == expected and group.writes == writes,
                ("%s: got %s after %d writes, expected %s after %d"):format(key, group.value, group.writes, expected, writes))
        end
    end
    local function Apply(enabled)
        local errors = #h.eventErrors
        item.filters.bigDefensive = enabled
        h.core.ApplyService.RequestAuras("player", "AURAS3_CUSTOM_FILTER")
        Drain()
        Drain()
        assert(#h.eventErrors == errors, h.eventErrors[errors + 1])
    end
    Check("HELPFUL|BIG_DEFENSIVE|PLAYER", 0)
    Apply(false)
    Check("HELPFUL|PLAYER", 1)
    Apply(false)
    Check("HELPFUL|PLAYER", 1)
    Apply(true)
    Check("HELPFUL|BIG_DEFENSIVE|PLAYER", 2)
    owner.SetAuraGroupFilterString = nil
    Model.ResetCustomContainer("player", 1)
    Enable(player)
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

    -- 12.2 can withhold the Color capability from GetAlpha. A refused
    -- restore would interrupt HideUnit before it hides the sample icons.
    local path = h.world.root .. "/MidnightSimpleUnitFrames/Auras3/MSUF_Auras3_EditMode_Drag.lua"
    local setAlpha, restricted = pet.SetAlpha, Secrets.New("number")
    function pet:SetAlpha(value)
        assert(not Secrets.IsSecret(value), "replayed restricted aura alpha during Edit Mode exit")
        setAlpha(self, value)
    end
    for _, combat in ipairs({ false, true }) do
        local stop = Secrets.Watch(path, { strict = true })
        function pet:GetAlpha()
            self.GetAlpha = nil
            return restricted
        end
        EditMode(true)
        local buff = assert(groups.pet.buff)
        assert(buff:IsShown(), "missing pet preview")
        if combat then h:EnterCombat() end
        EditMode(false)
        assert(not buff:IsShown(), "aura sample remained visible on exit")
        Restored("restricted alpha")
        if combat then
            h:LeaveCombat()
            Drain()
        end
        local violations = stop()
        assert(#violations == 0, table.concat(violations, "\n"))
        assert(pet._msufA3EditModeAlpha == nil, "pet mouse restoration did not finish")
    end
    pet.SetAlpha = nil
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

    -- An oil goes on the weapon of the icon that is clicked, and the tooltip follows the unit frame setting.
    item.reminderEnchantItem = 224107
    Apply()
    local buttons, owner = player._msufA3ReminderCastButtons, nil
    local tooltip = setmetatable({ SetOwner = function(_, _, anchor) owner = anchor end }, { __index = function() return function() end end })
    local shownTooltip, general = h.env.GameTooltip, h.env.MSUF_DB.general
    h.env.GameTooltip = tooltip
    for key, weapon in pairs({ mainHand = 16, offHand = 17, ["1459"] = false }) do
        local button = assert(buttons["msuf_si_" .. (weapon and "reminderench_1_" or "reminder_1_") .. key], "no click button for " .. key)
        assert(button:GetAttribute("target-slot") == (weapon or nil), key .. " aims at " .. tostring(button:GetAttribute("target-slot")))
        for setting, anchor in pairs({ CURSOR = "ANCHOR_CURSOR", FRAME = "ANCHOR_RIGHT" }) do
            general.unitTooltipAnchor = setting
            button:GetScript("OnEnter")(button)
            assert(owner == anchor, ("the tooltip of %s is at %s with %s"):format(key, tostring(owner), setting))
        end
    end
    h.env.GameTooltip, general.unitTooltipAnchor = shownTooltip, nil

    -- The timer of a running enchant stands above its swipe.
    h.env.C_PaperDollInfo.GetTemporaryEnchantmentInfo = function()
        return { hasExpirationTime = true, remainingTimeMs = 600000, enchantID = 1 }
    end
    h.env.C_DurationUtil = setmetatable({ CreateDuration = function()
        return { SetTimeFromEnd = function() end, SetTimeSpan = function() end }
    end }, { __index = h.env.C_DurationUtil })
    h.widgets.Methods.SetCooldownFromDurationObject = h.widgets.Methods.SetCooldownFromDurationObject or function() end
    h:Event("WEAPON_ENCHANT_CHANGED")
    local weapon = player._msufA3SpellIndicatorMissingFrames.msuf_si_reminderench_1_mainHand
    local swipe = assert(weapon._msufA3EnchantCooldown, "the running enchant has no swipe")
    assert(weapon._label:GetParent():GetFrameLevel() > swipe:GetFrameLevel(), "the swipe covers the timer of the enchant")

    -- Every reminder icon, there or missing, wears the icon border of its aura kind.
    local shared = db.shared
    local styles = shared.appearanceIconStyles
    shared.appearanceIconStyles = { buff = { styleBorderEnabled = true, styleBorderThickness = 2 } }
    A3.BumpRuntimeConfig()
    Apply()
    for key, placeholder in pairs(player._msufA3SpellIndicatorMissingFrames) do
        assert(not placeholder:IsShown() or placeholder._msufA3StyleBorder and placeholder._msufA3StyleBorder:IsShown(),
            "the missing icon of " .. key .. " has no border")
    end
    for _, slot in ipairs(A3.ResolveUnitFrameConfig("player").spellIndicators.slots) do
        assert(slot.iconStyle and slot.iconStyle.borderEnabled, "the running icon of " .. slot.slotKey .. " has no border")
    end
    shared.appearanceIconStyles = styles
    A3.BumpRuntimeConfig()
    Apply()
end
-- A click on a reminder casts its spell, so nothing may take the click where no icon is drawn: a Buff reminder on an enemy, a
-- Debuff reminder on a friend. In combat only Blizzard's state driver can move a secure button out of the way.
do
    local drivers, polls = {}, 0
    local register, unregister = h.env.RegisterStateDriver, h.env.UnregisterStateDriver
    -- SecureStateDriver.lua, resolveDriver: secure code shows or hides the frame, at once and then with every poll.
    local function Resolve(frame)
        local unit, reaction = drivers[frame]:match("^%[@(%w+),(%a+)%] show; hide$")
        polls = polls + 1
        h.RunSecure(function()
            frame:SetShown((h.env.UnitCanAssist("player", unit) == true) == (reaction == "help"))
        end)
    end
    h.env.RegisterStateDriver = function(frame, state, values)
        register(frame)
        assert(state == "visibility", "unexpected driver " .. state)
        drivers[frame] = values
        Resolve(frame)
    end
    h.env.UnregisterStateDriver = function(frame)
        unregister(frame)
        drivers[frame] = nil
    end
    local canAssist, friendly = h.env.UnitCanAssist, true
    h.env.UnitCanAssist = function(_, unit)
        if unit == "target" then return friendly end
        return canAssist("player", unit)
    end
    local target = Frame("target")
    local item = Model.ResetCustomContainer("target", 1)
    item.enabled, item.auraType, item.placed.reminderEnabled = true, "BUFF", true
    for _, id in ipairs({ 21562, 6673 }) do Model.AddCustomContainerSpell("target", 1, id, true) end
    local function React(isFriendly)
        friendly = isFriendly
        h:Event("PLAYER_TARGET_CHANGED")
        for frame in pairs(drivers) do Resolve(frame) end
        Drain()
    end
    local function Visible(frame)
        while frame and frame ~= h.env.UIParent do
            if not frame:IsShown() then return false end
            frame = frame:GetParent()
        end
        return true
    end
    local function Clicks(expected, when)
        for _, id in ipairs({ 21562, 6673 }) do
            local key = "msuf_si_reminder_1_" .. id
            local icon, button = target._msufA3SpellIndicatorMissingFrames[key], target._msufA3ReminderCastButtons[key]
            local drawn = icon:IsShown() and icon:GetAlpha() > 0
            assert(drawn == expected, ("%s: the icon of %d is %s"):format(when, id, drawn and "drawn" or "hidden"))
            assert(Visible(button) == expected, ("%s: %d %s a click"):format(when, id, expected and "misses" or "takes"))
        end
    end
    Enable(target)
    React(true)
    Clicks(true, "Buff reminder, friend")
    React(false)
    Clicks(false, "Buff reminder, enemy")
    local violations = #h.violations
    h:EnterCombat()
    React(true)
    Clicks(true, "Buff reminder, friend in combat")
    React(false)
    Clicks(false, "Buff reminder, enemy in combat")
    h:LeaveCombat()
    assert(#h.violations == violations, "a protected call in combat: " .. tostring(h.violations[#h.violations]))
    polls = 0
    React(false)
    assert(polls == 1, "two icons of one unit are polled " .. polls .. " times")
    -- The same slots change their polarity with the aura type.
    item.auraType = "DEBUFF"
    Model.Apply("target", "TEST")
    Drain()
    Clicks(true, "Debuff reminder, enemy")
    React(true)
    Clicks(false, "Debuff reminder, friend")
    -- A display without click-to-cast, and one that is off, leaves no condition behind.
    item.placed.reminderClickCast = false
    Model.Apply("target", "TEST")
    Drain()
    assert(next(drivers) == nil, "a reminder without a click keeps its condition polled")
    item.placed.reminderClickCast = nil
    Model.Apply("target", "TEST")
    Drain()
    React(false)
    Clicks(true, "click-to-cast on again")
    item.enabled = false
    Model.Apply("target", "TEST")
    Drain()
    assert(next(drivers) == nil, "a reminder that is off keeps its condition polled")
    A3.DisableFrame(target)
    Model.ResetCustomContainer("target", 1)
    h.env.UnitCanAssist, h.env.RegisterStateDriver, h.env.UnregisterStateDriver = canAssist, register, unregister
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
-- Dots on target with a Name color effect that is only shown in the Pandemic window. The colored copies of the name are
-- children of the DoT icons, so no other effect container is on the frame. The native group builds its ten buttons once
-- and reuses them (Blizzard_CustomAuraContainer.lua). Several icons share one native group, a single one is a slot.
for _, max in ipairs({ 8, 1 }) do
    local M, buttons = h.widgets.Methods, {}
    local addSlot, addGroup = M.AddAuraSlot, M.AddAuraGroup
    function M:AddPandemicRegion(region)
        buttons[self], self.pandemicRegion = true, region
    end
    function M:ClearPandemicRegions() self.pandemicRegion = nil end
    function M:AddAuraGroup(key, filter, options)
        for _ = 1, 10 do addSlot(self, key, filter, options) end
    end
    local focus = Frame("focus")
    focus.Health = h.env.CreateFrame("StatusBar", nil, focus)
    focus.hpBar = focus.Health
    focus.Health:SetStatusBarTexture("x")
    focus.nameText = focus:CreateFontString()
    local portraitHolder = h.env.CreateFrame("Frame", nil, focus)
    portraitHolder._msufUnitFrameOwner = focus
    focus.MSUFPortraitHolder = portraitHolder
    focus.MSUFSpec = { portrait = { enabled = true, width = 40, height = 40 } }
    local function Named(name)
        focus.nameText:SetText(name)
        if focus._msufNameTextMirror then focus._msufNameTextMirror(focus) end
    end
    local function Apply()
        A3.BumpRuntimeConfig()
        A3.EnableFrame(focus)
        Drain()
    end
    -- The icons of the container on the frame have to carry `name`. All others are hidden and get no more names.
    local function Check(name, when)
        local live, copied = 0, 0
        for button in pairs(buttons) do
            local text = button._msufA3SpellIndicatorNameOverlay:GetText()
            if button:GetParent():IsShown() then
                live = live + 1
                assert(text == name, ("%d DoT icons, %s: the colored name is '%s', the frame shows '%s'"):format(max, when, tostring(text), name))
            elseif text == name then
                copied = copied + 1
            end
        end
        assert(live == max, ("%d DoT icons, %s: %d of them are on the frame"):format(max, when, live))
        assert(copied == 0, ("%d DoT icons, %s: the name is also copied to %d icons of a replaced container"):format(max, when, copied))
    end
    db.showFocus, h.env.MSUF_DB.focus.portraitMode = true, "LEFT"
    local item = Model.CustomContainer("focus", 4, true)
    item.enabled, item.spellIDs, item.portraitIcon, item.portraitMaxIcons = true, {}, true, max
    assert(Model.AddCustomContainerSpell("focus", 4, 589, true), "the fixture needs a DoT")
    item.frame = { type = "namecolor", color = { 1, 0, 0, 1 }, onlyInPandemicWindow = true }
    Apply()
    Named("Alice")
    Check("Alice", "first focus after login")
    Named("Bob")
    Check("Bob", "next focus")
    item.frame.color = { 0, 1, 0, 1 }
    Apply()
    Named("Carol")
    Check("Carol", "after another color")
    assert(focus.Auras.TargetDotPortrait
        and focus.Auras.TargetDotPortrait._msufA3LayoutHost:GetParent() == portraitHolder,
        "the DoT icon lane is not attached to the portrait")
    item.enabled = false
    Apply()
    for button in pairs(buttons) do
        assert(not (focus._msufA3SpellIndicatorEffectButtons or {})[button],
            "off portrait container kept its Pandemic frame effect listed")
    end
    Named("Dave")
    item.enabled = true
    Apply()
    Check("Dave", "container off and on")
    db.showFocus = false
    Apply()
    Named("Erin")
    db.showFocus = true
    Apply()
    Check("Erin", "auras of the unit off and on")
    Named("Frank")
    Check("Frank", "next focus after that")
    item.enabled = false
    Apply()
    M.AddPandemicRegion, M.ClearPandemicRegions, M.AddAuraGroup = nil, nil, addGroup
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
-- Buffs the other way round: only a never-secret one can show on an enemy, and its frame effect with it.
do
    local SATED, INTELLECT, OTHER, MISTYPED = 57723, 1459, 589, 5772457723
    local function Check(unit, spells, expected, auraType)
        local frame, item = Frame(unit), Model.CustomContainer(unit, 1, true)
        Model.CustomContainer(unit, 2, true).enabled = false
        item.enabled, item.auraType, item.placed.reminderEnabled = true, auraType or "DEBUFF", false
        item.spellIDs, item.frame = table.concat(spells, ", "), { type = "border", thickness = 3 }
        Enable(frame)
        for what, key in pairs({ icons = "CustomAuras1", ["frame effect"] = "SpellIndicators" }) do
            local container = frame.Auras[key]
            assert((container:IsEnabled() and container:GetAlpha() > 0) == expected, ("%s of the list %s on %s: expected %s"):format(
                what, item.spellIDs, unit, expected and "on" or "off"))
        end
    end
    Check("player", { SATED }, true)
    Check("player", { OTHER, SATED }, true)
    Check("player", { OTHER, MISTYPED }, false)
    Check("target", { OTHER }, true)
    Check("target", { INTELLECT }, true, "BUFF")
    Check("target", { OTHER }, false, "BUFF")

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

-- One update that an error cuts off leaves Blizzard's container dirty for good, and it never schedules another. The auras of
-- the old unit must not stay for the rest of the session: at the next unit change, or when its frame appears, that container
-- is replaced. The healthy ones stay as they are.
do
    local function Live(frame)
        local live = {}
        for _, container in ipairs(h.widgets.frames) do
            if container._msufA3Root == frame.Auras and container.nativeUnit and container:IsShown() and container:IsEnabled() then
                live[#live + 1] = container
            end
        end
        return live
    end
    local function CheckAuras(frame, count, when)
        Updates()
        local live, person = Live(frame), people[frame.MSUFUnitKey]
        assert(#live == count, ("%d containers are on %s %s, expected %d"):format(#live, frame.MSUFUnitKey, when, count))
        for _, container in ipairs(live) do
            assert(container.nativeShows == person, ("%s: %s shows the auras of %s, %s is %s"):format(when, container._msufA3NativeLane,
                tostring(container.nativeShows), frame.MSUFUnitKey, person))
        end
        return live
    end
    local function Untouched(before, stuck, after, when)
        local kept = {}
        for _, container in ipairs(after) do kept[container] = true end
        for _, container in ipairs(before) do
            assert((kept[container] == true) == (container ~= stuck), when .. (container == stuck and ": the stuck container is still in use"
                or ": the healthy container " .. container._msufA3NativeLane .. " was replaced"))
        end
    end

    -- Every kind of container, each cut off once during a focus change.
    local focus = Frame("focus")
    focus.MSUFSpec = { border = { dispel = true, dispelTrigger = "DISPEL_TYPE", layer = 0 } }
    local lanes = { showBuffs = true, showDebuffs = true }
    db.showFocus, db.perUnit.focus = true, { layoutShared = lanes }
    local item = Model.CustomContainer("focus", 1, true)
    item.enabled, item.spellIDs, item.auraType = true, {}, "DEBUFF"
    Model.AddCustomContainerSpell("focus", 1, 589, true)
    item.frame = { type = "border", color = { 1, 0, 0, 1 }, thickness = 3 }
    local function Focus(name, cutOff)
        people.focus = name
        h:Event("PLAYER_FOCUS_CHANGED")
        Drain(cutOff)
    end
    people.focus = "Alice"
    Enable(focus)
    Focus("Bob")
    local count, kinds, slots, groups = #Live(focus), {}, 0, 0
    local live = CheckAuras(focus, count, "after a focus change")

    -- A secure unit watch can show the frame while the client's update mode is secret.
    -- The probe must leave the container alone until it can read the mode again.
    do
        local debuffs = focus.Auras.Debuffs
        local mode, reads = Secrets.New("number"), 0
        function debuffs:GetOnUpdateMode()
            reads = reads + 1
            return mode
        end
        for _, container in ipairs(live) do container:UpdateAllAuras() end
        local path = root .. "/MidnightSimpleUnitFrames/Auras3/Runtime/MSUF_Auras3_Runtime_NativeApply.lua"
        local stop = Secrets.Watch(path, { strict = true, secretCalls = { "container:GetOnUpdateMode" } })
        focus.Auras:GetScript("OnShow")(focus.Auras)
        local violations = stop()
        assert(#violations == 0, table.concat(violations, "\n"))
        assert(reads == 1 and not debuffs._msufA3Stuck, "a secret update mode queued a replacement or was not sampled once")
        debuffs.GetOnUpdateMode = nil
        Drain()
        Untouched(live, nil, CheckAuras(focus, count, "after a secret update mode"), "after a secret update mode")
    end
    for index, container in ipairs(live) do kinds[index] = container._msufA3NativeLane end
    for index, kind in ipairs(kinds) do
        local stuck
        for _, container in ipairs(live) do if container._msufA3NativeLane == kind then stuck = container end end
        if stuck._msufA3ManagedGroupKey then groups = groups + 1 else slots = slots + 1 end
        local when = "after an update of " .. stuck._msufA3NativeLane .. " was cut off"
        Focus("Carol" .. index, stuck)
        Focus("Dave" .. index)
        Untouched(live, stuck, CheckAuras(focus, count, when), when)
        live = Live(focus)
        Focus("Erin" .. index)
        Untouched(live, nil, CheckAuras(focus, count, "on the next focus"), "on the next focus")
    end
    assert(slots > 0 and groups > 1, "the fixture needs containers with and without a flowing lane")

    -- Cut off while the unit stays (UNIT_AURA), then Debuffs off and on in the menu: the parked container is as stuck as before.
    -- One that was parked healthy comes back as it was.
    local function Show(shown)
        lanes.showDebuffs = shown
        Model.Apply("focus", "TEST")
        Drain()
    end
    for _, broken in ipairs({ true, false }) do
        local debuffs = focus.Auras.Debuffs
        debuffs:UpdateAllAuras()
        Updates(broken and debuffs or nil)
        Show(false)
        assert(not debuffs:IsShown(), "the lane that is off is still shown")
        Focus(broken and "Erin" or "Frank")
        Show(true)
        CheckAuras(focus, count, "after Debuffs were off and on")
        assert((focus.Auras.Debuffs == debuffs) ~= broken, broken and "the stuck container is still in use" or "the parked lane was built anew")
    end

    -- Cut off while the unit stays, then the frame goes and comes back with the next unit. A boss frame is still hidden when the
    -- event of the new boss arrives. Blizzard's OnHide_Intrinsic asks every container for the update that runs on the next show.
    for _, broken in ipairs({ true, false }) do
        local before, stuck = Live(focus), broken and focus.Auras.Debuffs or nil
        for _, container in ipairs(before) do container:UpdateAllAuras() end
        Updates(stuck)
        focus:Hide()
        for _, container in ipairs(before) do container:UpdateAllAuras() end
        Focus(broken and "Grace" or "Heidi")
        focus:Show()
        focus.Auras:GetScript("OnShow")(focus.Auras)
        Drain()
        local when = "after the frame was hidden between two units"
        Untouched(before, stuck, CheckAuras(focus, count, when), when)
    end

    -- An error in every update must not build containers without end, because frames are never freed.
    local before = #h.widgets.frames
    for i = 1, 60 do Focus("Player" .. i, focus.Auras.Debuffs) end
    local built = 0
    for index = before + 1, #h.widgets.frames do
        if h.widgets.frames[index]._msufA3NativeLane then built = built + 1 end
    end
    assert(built > 0 and built < 40, built .. " containers were built for 60 updates that all failed")
end
local function WithNativeGroups(run)
    local M, buttons = h.widgets.Methods, {}
    local addSlot, addGroup = M.AddAuraSlot, M.AddAuraGroup
    function M:AddPandemicRegion(region)
        buttons[self], self.pandemicRegion = true, region
    end
    function M:ClearPandemicRegions() self.pandemicRegion = nil end
    function M:AddAuraGroup(key, filter, options)
        for _ = 1, 10 do addSlot(self, key, filter, options) end
    end
    run(buttons)
    M.AddPandemicRegion, M.ClearPandemicRegions, M.AddAuraGroup = nil, nil, addGroup
end
-- A Border effect around a rounded frame is rounded too, also after a profile with square frames and back: the profile
-- switch squares the border before it parks its container. Always on, the border is a container of its own; only in the
-- Pandemic window it is on the DoT icons.
local core, env = h.core, h.env
assert(core.UF.Factory.SpawnAll(), "the unit frames did not spawn")
-- The aura apply after a profile switch waits for the next frame. The range poll would keep the queues busy for ever.
local function Settle()
    h:RunDeferred(nil, function() core.Scheduler.CancelScheduled("MSUF_UF_RangeFade_Poll") end)
end
for _, only in ipairs({ true, false }) do WithNativeGroups(function()
    local function DB() return env.MSUF_DB end
    local function Switch(name)
        assert(env.MSUF_SwitchProfile(name))
        Settle()
    end
    local function Check(want, when)
        local borders = 0
        for button in pairs(core.UF.frames.target._msufA3SpellIndicatorEffectButtons) do
            local square, rounded = button._msufA3SpellIndicatorEdges, button._msufRUFSpellIndicatorEdge
            local got = (square[1]:IsShown() and "square" or "") .. (rounded and rounded:IsShown() and "rounded" or "")
            assert(got == want, ("Border effect %s, %s: the border is %s, the frame is %s"):format(
                only and "only in the Pandemic window" or "always on", when, got == "" and "gone" or got, want))
            borders = borders + 1
        end
        assert(borders > 0, "the fixture needs a border on the target frame, " .. when)
    end
    local home, square = env.MSUF_ActiveProfile, only and "Square 1" or "Square 2"
    local auras = A3.EnsureDB()
    auras.enabled, auras.showTarget, auras.perUnit.target, auras.customContainers.perUnit.target = true, true, nil, nil
    local item = Model.CustomContainer("target", 4, true)
    item.enabled, item.spellIDs = true, {}
    assert(Model.AddCustomContainerSpell("target", 4, 589, true), "the fixture needs a DoT")
    item.frame = { type = "border", color = { 1, 0, 0, 1 }, thickness = 3, onlyInPandemicWindow = only }
    core.FrameShapes.WriteRounded(DB().bars, "roundedFramesEnabled", false)
    core.MSUF_CreateFactoryDefaultProfile = function() return core.MSUF_DeepCopy(DB()) end
    assert(env.MSUF_CreateProfile(square))
    core.FrameShapes.WriteRounded(DB().bars, "roundedFramesEnabled", true)
    core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
    Model.Apply("target", "TEST")
    Settle()
    Check("rounded", "rounded frames")
    local roots = {}
    for btn in pairs(core.UF.frames.target._msufA3SpellIndicatorEffectButtons) do
        roots[btn._msufA3SpellIndicatorEffectRoot] = true
    end
    Switch(square)
    Check("square", "profile with square frames")

    local hit = 0
    for root in pairs(roots) do root.CanBeAccessedInContext = function() hit = hit + 1 return false end end
    Switch(home)
    for root in pairs(roots) do root.CanBeAccessedInContext = function() return true end end
    assert(hit > 0, "missing restricted effect root check")
    h:Event("ADDON_RESTRICTION_STATE_CHANGED")
    Settle()
    Check("rounded", "back to the profile with rounded frames")
    Switch(square)
    Check("square", "profile with square frames again")
    Switch(home)
end) end
print("auras3_unit_container_lifecycle_smoke " .. flavor .. ": OK")
