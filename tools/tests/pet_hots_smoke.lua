-- Exercise the shipped Pet HoT compilers and the group pet binding on each client.
local root, flavor = assert(arg[1]), assert(arg[2])
local World = dofile(root .. "/tools/tests/client_world.lua")
local world = World.New(root, flavor):Boot()
local failure = world:FirstFailure()
assert(not failure, failure and (failure.file .. ": " .. failure.message))
world:LoadSavedVariables("MidnightSimpleUnitFrames")

local core = world.core
local aura = core.MSUF_Auras3
aura.EnsureDB()
local pet = world.env.MSUF_DB.pet
assert(not aura.ResolveUnitFrameConfig("pet").lanes.petHoTs, "HoTs must default off")

local function ResolveOwn(onlyMine)
    pet.petHoTsEnabled, pet.petHoTsOnlyMine = true, onlyMine
    aura.InvalidateUnitRuntimeConfig("pet")
    return assert(aura.ResolveUnitFrameConfig("pet").lanes.petHoTs)
end

local function CheckLane(lane, unit, onlyMine)
    assert(lane.unit == unit and lane.showCooldownText and lane.showCooldownSwipe)
    local ids = lane.includeSpellIDs or lane.candidateFilters.includeSpellIDs
    assert(ids[136] and ids[774] and ids[139], "missing baseline pet heals")
    if core.Client.IsForever then
        assert(ids[408521] and ids[1239242] and ids[1239243], "Forever Riptide pet HoT ranks are missing")
    else
        assert(not ids[408521] and not ids[1239242] and not ids[1239243], "Forever-only Riptide pet HoTs leaked to another client")
    end
    assert(not ids[17] and not ids[1459], "unrelated buffs passed the HoT catalog")
    if core.Client.IsClassic then
        assert(lane.onlyMine == onlyMine and lane.harmful == false and lane.hidePermanent)
    else
        assert(lane.nativeFilter == (onlyMine and "HELPFUL|PLAYER" or "HELPFUL"))
    end
end

CheckLane(ResolveOwn(false), "pet", false)
CheckLane(ResolveOwn(true), "pet", true)
pet.petHoTsEnabled = false
aura.InvalidateUnitRuntimeConfig("pet")
assert(not aura.ResolveUnitFrameConfig("pet").lanes.petHoTs, "HoT lane survived disabling")

local compiler = core.Client.IsClassic and aura.ClassicFeatures or aura.Runtime.CustomConfig
local size, limit, reserved = aura.GetGroupPetHoTGeometry(100, 24)
assert(size >= 8 and limit > 1 and reserved < 100)
local frame = {}
local party = aura.ResolveGroupPetHoTConfig(frame, "partypet1", true, size, limit, compiler.CompilePetHoTs)
CheckLane(party.lanes.petHoTs, "partypet1", true)
assert(aura.ResolveGroupPetHoTConfig(frame, "partypet1", true, size, limit, compiler.CompilePetHoTs) == party)
local raid = aura.ResolveGroupPetHoTConfig(frame, "raidpet15", false, size, limit, compiler.CompilePetHoTs)
assert(raid ~= party)
CheckLane(raid.lanes.petHoTs, "raidpet15", false)

-- An aura style edit out of combat reaches the visible pet rows on the next frame, with one compile per edit and row.
do
    local env, GF, model = world.env, core.GF, aura.MenuModel
    local createFrame, row, header, requestedHeaderParent, holderParents = env.CreateFrame, nil, nil, nil, {}
    env.CreateFrame = function(kind, name, parent, template, ...)
        local made = createFrame(kind, name, parent, template, ...)
        if kind == "Frame" and name == nil and template == nil then holderParents[#holderParents + 1] = parent end
        if template == "MSUF_GroupAdditionalUnitTemplate" then
            made.Health = createFrame("StatusBar", nil, made)
            made.Name = made.Health:CreateFontString()
            made.Value = made.Health:CreateFontString()
        end
        if template == "SecureGroupPetHeaderTemplate" and not row then
            requestedHeaderParent = parent
            header, row = made, createFrame("Button", nil, made)
            row.Health = createFrame("StatusBar", nil, row)
            row.Name = row.Health:CreateFontString()
            GF.AdditionalUnitOnLoad(row)
            made:SetAttribute("child1", row)
            row:SetAttribute("unit", "partypet1")
        end
        return made
    end
    env.IsInGroup = function() return true end
    GF.EnsureDB()
    local conf = GF.GetConf("party")
    conf.enabled, conf.petsEnabled, conf.petsHoTsEnabled = true, true, true
    conf.targetsEnabled, conf.targetsAttach, conf.healerManaEnabled = true, false, true
    env.GetNumGroupMembers = function() return 1 end
    GF.GetUnitGroupRole = function(unit) return unit == "player" and "HEALER" or "DAMAGER" end
    GF.InvalidateConfCache()
    local member = createFrame("Button", nil, env.UIParent)
    member:SetSize(120, 40)
    member._msufIsGroupFrame, member._msufGFKind, member._msufGFUnit = true, "party", "party1"
    member.MSUFUnitKey, member.unit = "party1", "party1"
    member.MSUFSpec = GF.CompileSpec("party", member, "party1")
    GF.TrackFrame(member, "party1")
    world.widgets:SetCombat(false)
    local petBattleHider = assert(core.UF.GetPetBattleFrameHider())
    local getHider, requestedGetterResult = core.UF.GetPetBattleFrameHider, nil
    core.UF.GetPetBattleFrameHider = function(...)
        requestedGetterResult = getHider(...)
        return requestedGetterResult
    end
    GF.RefreshAdditionalGroups()
    world.widgets:RunTimers()
    core.UF.GetPetBattleFrameHider = getHider
    assert(requestedHeaderParent == petBattleHider,
        "live party pet header creation did not use the pet-battle visibility hider: "
            .. tostring(requestedHeaderParent) .. " ~= " .. tostring(petBattleHider)
            .. " getter=" .. tostring(requestedGetterResult))
    assert(#holderParents >= 3, "target, pet and healer-mana holders were not all created")
    local protectedHolderCount = 0
    for _, parent in ipairs(holderParents) do
        if parent == petBattleHider then protectedHolderCount = protectedHolderCount + 1 end
    end
    assert(protectedHolderCount >= 3, "target, pet and healer-mana holders did not all use the pet-battle visibility hider")
    env.CreateFrame = createFrame
    do
        local getHeals, width = env.UnitGetIncomingHeals, conf.petsWidth
        local reads, writes, amount = 0, 0, 38
        env.UnitGetIncomingHeals = function(unit)
            assert(unit == "partypet1")
            reads = reads + 1
            return amount
        end
        conf.petsHealPrediction = true
        GF.RefreshAdditionalGroups()
        local heal = assert(row._msufPetHeal)
        assert(reads == 1 and heal:GetValue() == amount and row.events.UNIT_HEAL_PREDICTION)
        for _, name in ipairs({ "Hide", "SetPoint", "SetWidth", "SetMinMaxValues", "SetValue", "Show" }) do
            local original = heal[name]
            heal[name] = function(...) writes = writes + 1 return original(...) end
        end
        for i = 1, 10 do GF.RefreshAdditionalGroups(false) end
        assert(reads == 1 and writes == 0, "unchanged pet refresh repainted prediction")
        amount = 86
        row:GetScript("OnAttributeChanged")(row, "unit", "partypet1")
        GF.RefreshAdditionalGroups(true)
        assert(reads == 2 and heal:GetValue() == amount, "same-token pet replacement must reseed once")
        conf.petsWidth = 147
        GF.RefreshAdditionalGroups()
        assert(heal:GetWidth() == 147 and reads == 2, "geometry change reread prediction or left the old width")
        conf.petsHealPrediction, conf.petsWidth = false, width
        GF.RefreshAdditionalGroups()
        assert(not heal:IsShown() and not row.events.UNIT_HEAL_PREDICTION and row.events.UNIT_PET)
        env.UnitGetIncomingHeals = getHeals
    end
    do
        -- Blizzard's header only adds anchors to its shown children: a new row length has to take the old ones away first.
        local clears, clear, columns = 0, row.ClearAllPoints, conf.petsColumns
        row.ClearAllPoints = function(...) clears = clears + 1 return clear(...) end
        GF.RefreshAdditionalGroups()
        assert(clears == 0, "an unchanged pet refresh moved the rows")
        for step, value in ipairs({ 4, 1 }) do
            conf.petsColumns = value
            GF.RefreshAdditionalGroups()
            assert(clears == step, "a pet row kept the anchor of its old place after a new row length")
        end
        conf.petsColumns, row.ClearAllPoints = columns, clear
        GF.RefreshAdditionalGroups()
    end
    local compiles, compile = 0, compiler.CompilePetHoTs
    compiler.CompilePetHoTs = function(...) compiles = compiles + 1 return compile(...) end
    local first = assert(row and row._msufPetHoTConfig, "the visible pet row has no HoT lane")
    for step, shape in ipairs({ "CIRCLE", "RECTANGLE" }) do
        compiles = 0
        model.WriteSharedAppearanceIconShape("buff", shape)
        model.WriteSharedAppearanceValue("buff", "styleBorderEnabled", step == 1)
        model.Apply("shared", "PET_HOTS_STYLE")
        world.widgets:RunTimers()
        local lane = row._msufPetHoTConfig.lanes.petHoTs
        assert(lane.iconShape == shape and lane.iconStyle.borderEnabled == (step == 1),
            "the visible pet row kept its old aura style: " .. tostring(lane.iconShape))
        assert(row._msufPetHoTConfig ~= first and compiles == 1, "one edit compiled a pet row " .. compiles .. " times")
        first = row._msufPetHoTConfig
        GF.RefreshAdditionalGroups()
        assert(row._msufPetHoTConfig == first and compiles == 1, "an unchanged pet row was compiled again")
    end
    compiler.CompilePetHoTs = compile
    header:Hide()
    row:SetAttribute("unit", nil)
end
-- Secure header children call the same binding when the unit attribute
-- changes, including when a previously visible row is recycled.
local host = world.env.CreateFrame("Frame")
host._msufAdditionalKind, host._msufAdditionalPrefix = "party", "pets"
host._msufPetHoTSize, host._msufPetHoTLimit = size, limit
host._msufPetHoTReservedWidth = reserved
local button = world.env.CreateFrame("Button", nil, host)
button.Health = world.env.CreateFrame("StatusBar", nil, button)
button.Name = button.Health:CreateFontString()
local configure = aura.ConfigureGroupPetHoTs
local calls = {}
aura.ConfigureGroupPetHoTs = function(self, unit, _, _, _, identityChanged)
    calls[#calls + 1] = { unit = unit, identityChanged = identityChanged }
    self._msufPetHoTConfig = unit and true or nil
end
core.GF.AdditionalUnitOnLoad(button)
button:GetScript("OnAttributeChanged")(button, "unit", "partypet1")
assert(button.events.UNIT_PET and (button.events.UNIT_AURA == true) == core.Client.IsClassic)
assert(calls[#calls].unit == "partypet1")
button:GetScript("OnEvent")(button, "UNIT_PET", "party1")
assert(calls[#calls].unit == "partypet1" and calls[#calls].identityChanged == true)
button:GetScript("OnAttributeChanged")(button, "unit", "raidpet1")
assert(calls[#calls].unit == "raidpet1")
button:GetScript("OnAttributeChanged")(button, "unit", nil)
assert(calls[#calls].unit == nil and not button.events.UNIT_PET and not button.events.UNIT_AURA)
aura.ConfigureGroupPetHoTs = configure
local reads, heal = 0, 25
world.env.UnitGetIncomingHeals = function(unit)
    assert(unit == button.unit)
    reads = reads + 1
    return heal
end
host._msufPetHoTSize, host._msufPetHealWidth = nil, 100
local bind, event = button:GetScript("OnAttributeChanged"), button:GetScript("OnEvent")
bind(button, "unit", "partypet1")
assert(reads == 1 and button.events.UNIT_HEAL_PREDICTION)
local bar = button._msufPetHeal
assert(bar:GetValue() == 25)
for i = 1, 50 do event(button, "UNIT_HEALTH", button.unit) end
assert(reads == 1, "health events read incoming heals")
heal = nil
event(button, "UNIT_HEAL_PREDICTION", button.unit)
assert(bar:GetValue() == 0)
heal = 12
bind(button, "unit", "raidpet1")
assert(reads == 3 and bar == button._msufPetHeal and bar:GetValue() == 12)
button:GetScript("OnHide")(button)
assert(not button.events.UNIT_HEAL_PREDICTION and not bar:IsShown())
button:GetScript("OnShow")(button)
assert(button.events.UNIT_HEAL_PREDICTION and bar:IsShown())
host._msufPetHealWidth = nil
bind(button, "unit", nil)
assert(not button.events.UNIT_HEAL_PREDICTION and not bar:IsShown())
print("Pet HoT scope, filtering, duration and group rebinding passed for " .. flavor)
