-- Per-interrupt consumer contract, with the real core and strict native sinks.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local world = World.New(root, { flavor = "Mainline", playerClass = "PALADIN" })
local ns, env = world.core, world.env
ns.Require("MSUF_EnsureDB", "interrupt slots contract")(true)
local general = env.MSUF_DB.general
for _, key in ipairs({ "kickReadyShowTarget", "kickReadyShowFocus", "kickReadyShowBoss", "kickReadyShowArena",
    "enableFocusKickIcon", "kickReadyShowNameplates" }) do general[key] = false end
ns.Castbars.Config.Invalidate()
local engine = ns.KickReady
assert(engine and engine.Spell and engine.SelectSlotColor,
    "host does not expose per-interrupt identity/readiness")
assert(engine.version == 2, "the per-interrupt consumer contract is not versioned")
local owner, changes = {}, {}
assert(engine.Register(owner, function(reason) changes[#changes + 1] = reason end, true))
assert(engine.SlotCount() == 2 and engine.Spell(1) == 96231 and engine.Spell(2) == 31935,
    "primary and secondary identities must come from the resolved provider slots")
local unavailableIndexColor = env.CreateColor(0, 0, 0, 0)
for _, index in ipairs({ 0, 3 }) do
    assert(engine.Spell(index) == nil, "out-of-range slot exposed an identity")
    assert(engine.SelectSlotColor(index, env.CreateColor(1, 1, 1, 1), unavailableIndexColor) == unavailableIndexColor,
        "out-of-range slot did not fail closed")
end
local frame = assert(world:Named("MSUF_InterruptReady_EventFrame"))
assert(frame.events.PLAYER_ENTERING_WORLD, "independent consumer did not start the disabled engine")
local ready, unavailable = env.CreateColor(0, 1, 0, 1), env.CreateColor(1, 0, 0, 0)
world.secretCooldowns = false
world.cooldowns[96231] = { startTime = world.clock, total = 20 }
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
assert(engine.SelectSlotColor(1, ready, unavailable) == unavailable
    and engine.SelectSlotColor(2, ready, unavailable) == ready,
    "secondary readiness was incorrectly used for the primary interrupt")
engine.SetActive(owner, true)
assert(frame.events.SPELL_UPDATE_COOLDOWN, "active independent consumer has no cooldown events")
world.cooldowns[31935] = { startTime = world.clock, total = 30 }
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 31935)
assert(engine.SelectSlotColor(1, ready, unavailable) == unavailable
    and engine.SelectSlotColor(2, ready, unavailable) == unavailable,
    "one slot retained stale readiness")
local cleared, empty = 0, 0
for wake in pairs(world.cooldownFrames) do
    local clear = wake.Clear
    function wake:Clear()
        if self.cooldownArmed then cleared = cleared + 1 else empty = empty + 1 end
        clear(self)
    end
end
world.cooldowns[96231] = nil
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
world.cooldowns[31935] = nil
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 31935)
assert(changes[#changes] == "projection", "unchanged aggregate readiness lost its slot-change notification")
assert(engine.SelectSlotColor(1, ready, unavailable) == ready
    and engine.SelectSlotColor(2, ready, unavailable) == ready, "slot readiness did not refresh")
assert(cleared == 2, "the two running cooldowns must be cleared on reset")
for i = 1, 20 do world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231) end
assert(empty == 0, "an already cleared cooldown was cleared again")
world.cooldowns[96231] = { startTime = world.clock, total = 20 }
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
world.cooldowns[96231] = nil
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
assert(cleared == 3 and empty == 0, "same-deadline restart lost its wake or cleared the other slot")
-- Natural completion disarms the callback but still allows exactly one native clear.
world.cooldowns[96231] = { startTime = world.clock, total = 2 }
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
world.clock = world.clock + 2
world.cooldowns[96231] = nil
for wake in pairs(world.cooldownFrames) do
    if wake.cooldownArmed then
        wake.cooldownArmed = false
        wake.scripts.OnCooldownDone(wake)
    end
end
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
assert(cleared == 3 and empty == 1, "completed wake was never cleared or repeatedly cleared")
local stop = world.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_InterruptReady_Consumers.lua", { strict = true })
world.secretCooldowns = true
world:Fire(frame, "SPELL_UPDATE_COOLDOWN", 96231)
for i = 1, 2 do
    local color = engine.SelectSlotColor(i, ready, unavailable)
    local _, _, _, alpha = color:GetRGBA()
    frame:SetAlpha(alpha)
end
local violations = stop()
assert(#violations == 0, table.concat(violations, "\n"))
engine.SetActive(owner, false)
engine.Unregister(owner)
assert(not engine.HasConsumers() and not frame.events.SPELL_UPDATE_COOLDOWN and not frame.events.PLAYER_ENTERING_WORLD,
    "last independent consumer retained engine events")
-- A v1-style registration still obeys the nameplate owner switch.
engine.Register(owner, function() end)
assert(not frame.events.PLAYER_ENTERING_WORLD, "legacy consumer bypassed the nameplate switch")
engine.Unregister(owner)
-- A previous empty spell set can stay cached while every engine owner is off.
env.C_SpellBook.IsSpellKnownOrInSpellBook = function() return false end
engine.Register(owner, function() end, true)
assert(engine.SlotCount() == 0, "cold no-interrupt fixture did not resolve empty")
engine.Unregister(owner)
env.C_SpellBook.IsSpellKnownOrInSpellBook = function(spell) return spell == 96231 or spell == 31935 end
assert(engine.SlotCount() == 0, "fixture did not retain the disabled empty cache")
engine.Register(owner, function() end, true)
assert(engine.SlotCount() == 2 and engine.Spell(2) == 31935,
    "independent registration did not refresh an unsubscribed learned spell set")
engine.Unregister(owner)
print("PASS interrupt slots: identity, independent lifecycle, primary/secondary, projection, strict secrets, legacy opt-in")

-- The real client graphs must distinguish sacrificed Spell Lock from an absent
-- pet and from the inactive variants that can remain listed in the spellbook.
local function CheckSacrifice(flavor)
    local w = World.New(root, { flavor = flavor, playerClass = "WARLOCK" })
    local core, e = w.core, w.env
    core.Require("MSUF_EnsureDB", "sacrifice contract")(true)
    local g = e.MSUF_DB.general
    for _, key in ipairs({ "kickReadyShowTarget", "kickReadyShowFocus", "kickReadyShowBoss", "kickReadyShowArena",
        "enableFocusKickIcon", "kickReadyShowNameplates" }) do g[key] = false end
    core.Castbars.Config.Invalidate()
    local spec, override, pet, learned, reads = 267, 119910, true, false, 0
    e.Enum.SpellBookSpellBank = { Player = 0, Pet = 1 }
    e.C_SpecializationInfo.GetSpecializationInfo = function() return spec end
    e.C_SpellBook.IsSpellKnown = function(id, bank)
        reads = reads + 1
        if bank == 1 then return id == 19647 and pet end
        return id == 119898 or (id == 132409 and learned)
    end
    e.C_SpellBook.IsSpellKnownOrInSpellBook = function() return true end
    e.C_Spell.GetOverrideSpell = function(id)
        assert(id == 119898, "unexpected override query")
        reads = reads + 1
        return override
    end
    w.secretCooldowns = false
    local k, token = core.KickReady, {}
    k.Register(token, function() end, true)
    local events = assert(w:Named("MSUF_InterruptReady_EventFrame"))
    local green, red = e.CreateColor(0, 1, 0, 1), e.CreateColor(1, 0, 0, 1)
    assert(k.SlotCount() == 1 and k.Spell(1) == 19647, flavor .. ": Felhunter missing")
    pet, override = false, 119898
    w:Fire(events, "UNIT_PET", "player")
    assert(k.SlotCount() == 0, flavor .. ": dismissed pet retained")
    override = 132409
    w:Fire(events, "SPELLS_CHANGED")
    if flavor ~= "Mainline" then
        assert(k.SlotCount() == 0, flavor .. ": Retail sacrifice leaked to another client")
        k.Unregister(token)
        return
    end
    assert(k.SlotCount() == 1 and k.Spell(1) == 132409, "sacrificed Felhunter's player Spell Lock is missing")
    k.SetActive(token, true)
    assert(k.SelectSlotColor(1, green, red) == green, "ready sacrifice interrupt is red")
    local before = reads
    for i = 1, 100 do k.Spell(1); k.SelectSlotColor(1, green, red) end
    assert(reads == before, "warm sacrifice paints re-query spell availability")
    w.cooldowns[132409] = { startTime = w.clock, total = 24 }
    w:Fire(events, "SPELL_UPDATE_COOLDOWN", 132409, 119898)
    assert(k.SelectSlotColor(1, green, red) == red, "sacrifice cooldown is not red")
    w.clock = w.clock + 25
    local completions = 0
    for wake in pairs(w.cooldownFrames) do
        if wake.cooldownArmed and w.clock >= wake.cooldownEnd then
            wake.cooldownArmed = false
            wake.scripts.OnCooldownDone(wake)
            completions = completions + 1
        end
    end
    assert(completions > 0, "sacrifice cooldown completion was not armed")
    assert(k.SelectSlotColor(1, green, red) == green, "sacrifice cooldown completion stayed red")
    override, learned = 132411, true
    w:Fire(events, "UNIT_PET", "target")
    assert(k.Spell(1) == 132409, "another unit's pet changed the provider")
    w:Fire(events, "SPELLS_CHANGED")
    assert(k.SlotCount() == 0, "another sacrificed demon admitted Spell Lock")
    pet, override = true, 119910
    w.cooldowns[19647] = { startTime = w.clock, total = 24 }
    w:Fire(events, "UNIT_PET", "player")
    assert(k.Spell(1) == 19647 and k.SelectSlotColor(1, green, red) == red, "resummon kept player cooldown")
    pet, override, spec = false, 132409, 265
    w:Fire(events, "PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(k.Spell(1) == 132409 and k.SelectSlotColor(1, green, red) == green, "Affliction sacrifice missing")
    local stop = w.Secrets.Watch(root .. "/MidnightSimpleUnitFrames/Castbars/MSUF_InterruptReady.lua", { strict = true })
    override = w.Secrets.New("number")
    w:Fire(events, "SPELLS_CHANGED")
    assert(k.SlotCount() == 0, "unreadable override admitted a spell")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    e.C_Spell.GetOverrideSpell = nil
    w:Fire(events, "SPELLS_CHANGED")
    assert(k.Spell(1) == 132409, "learned sacrifice fallback missing")
    learned = false
    w:Fire(events, "SPELLS_CHANGED")
    assert(k.SlotCount() == 0, "unlearned spellbook variant admitted by fallback")
    k.SetActive(token, false)
    k.Unregister(token)
    assert(#w.errors == 0, table.concat(w.errors, "\n"))
end
for _, flavor in ipairs({ "Mainline", "Vanilla", "TBC", "Mists", "Forever" }) do CheckSacrifice(flavor) end
print("PASS sacrifice interrupt: player/pet identity, cooldown, override, strict secrets and five client graphs")

-- Where spells have ranks, a Felhunter learns Spell Lock Rank 1 (19244) at level 36 and Rank 2 (19647) only at level 52.
local function CheckSpellLockRanks(flavor)
    local w = World.New(root, { flavor = flavor, playerClass = "WARLOCK" })
    local core, e = w.core, w.env
    core.Require("MSUF_EnsureDB", "spell lock rank contract")(true)
    local learned = 19244
    e.Enum.SpellBookSpellBank = { Player = 0, Pet = 1 }
    e.C_SpellBook.IsSpellKnown = function(id, bank) return bank == 1 and id == learned end
    w.secretCooldowns = false
    local k, token = core.KickReady, {}
    k.Register(token, function() end, true)
    k.SetActive(token, true)
    local events = assert(w:Named("MSUF_InterruptReady_EventFrame"))
    local green, red = e.CreateColor(0, 1, 0, 1), e.CreateColor(1, 0, 0, 1)
    assert(k.SlotCount() == 1 and k.Spell(1) == 19244, flavor .. ": a Felhunter with Spell Lock Rank 1 counts as having no interrupt")
    assert(k.SelectSlotColor(1, green, red) == green, flavor .. ": an unused Spell Lock Rank 1 is not ready")
    w.cooldowns[19244] = { startTime = w.clock, total = 30 }
    w:Fire(events, "SPELL_UPDATE_COOLDOWN", 19244)
    assert(k.SelectSlotColor(1, green, red) == red, flavor .. ": a used Spell Lock Rank 1 stays ready")
    learned = 19647
    w:Fire(events, "SPELLS_CHANGED")
    assert(k.SlotCount() == 1 and k.Spell(1) == 19647, flavor .. ": learning Spell Lock Rank 2 did not replace Rank 1")
    learned = nil
    w:Fire(events, "UNIT_PET", "player")
    assert(k.SlotCount() == 0, flavor .. ": the dismissed Felhunter's Spell Lock is still tracked")
    k.SetActive(token, false)
    k.Unregister(token)
    assert(#w.errors == 0, table.concat(w.errors, "\n"))
end
for _, flavor in ipairs({ "Forever", "Vanilla", "TBC" }) do CheckSpellLockRanks(flavor) end
print("PASS spell lock ranks: Felhunter Rank 1, upgrade to Rank 2 and dismissal")

-- Demonology can bring a Felhunter: the interrupt follows the pet, never the spec alone.
do
    local w = World.New(root, { flavor = "Mainline", playerClass = "WARLOCK" })
    local core, e = w.core, w.env
    core.Require("MSUF_EnsureDB", "demonology contract")(true)
    core.Castbars.Config.Invalidate()
    -- pet: the interrupt of the pet that is out; stale: the player's book still lists Axe Toss.
    local spec, pet, stale, override, reads = 266, 119914, false, nil, 0
    e.Enum.SpellBookSpellBank = { Player = 0, Pet = 1 }
    e.C_SpecializationInfo.GetSpecializationInfo = function() return spec end
    e.C_SpellBook.IsSpellKnown = function(id, bank)
        reads = reads + 1
        if bank == 1 then return (pet == 119910 and id == 19647) or (pet == 119914 and id == 89766) end
        return id == 119898
    end
    e.C_SpellBook.IsSpellKnownOrInSpellBook = function(id, bank)
        reads = reads + 1
        return bank ~= 1 and (id == pet or (stale and id == 119914))
    end
    e.C_Spell.GetOverrideSpell = function() reads = reads + 1 return override or pet or 119898 end
    w.secretCooldowns = false
    local k, token = core.KickReady, {}
    k.Register(token, function() end, true)
    k.SetActive(token, true)
    local events = assert(w:Named("MSUF_InterruptReady_EventFrame"))
    local green, red = e.CreateColor(0, 1, 0, 1), e.CreateColor(1, 0, 0, 1)
    local function Expect(event, spell, why)
        w:Fire(events, event, "player")
        assert(k.SlotCount() == (spell and 1 or 0) and k.Spell(1) == spell,
            ("%s: %d slot(s), spell %s"):format(why, k.SlotCount(), tostring(k.Spell(1))))
    end
    Expect("UNIT_PET", 119914, "Demonology with a Felguard")
    pet = 119910
    Expect("UNIT_PET", 19647, "Demonology with a Felhunter")
    w.cooldowns[19647] = { startTime = w.clock, total = 24 }
    w:Fire(events, "SPELL_UPDATE_COOLDOWN", 19647)
    assert(k.SelectSlotColor(1, green, red) == red, "Demonology: a used Spell Lock stays ready")
    local before = reads
    for i = 1, 100 do k.Spell(1); k.SelectSlotColor(1, green, red) end
    assert(reads == before, "warm Demonology paints re-query spell availability")
    stale = true
    Expect("SPELLS_CHANGED", 19647, "Felhunter with Axe Toss still in the book")
    override = w.Secrets.New("number")
    Expect("SPELLS_CHANGED", 19647, "Felhunter with an unreadable override")
    pet, stale, override = 119914, false, nil
    Expect("UNIT_PET", 119914, "back to the Felguard")
    pet = nil
    Expect("UNIT_PET", nil, "Demonology without a pet")
    spec, pet = 265, 119910
    Expect("PLAYER_SPECIALIZATION_CHANGED", 19647, "Affliction with a Felhunter")
    k.SetActive(token, false)
    k.Unregister(token)
    assert(#w.errors == 0, table.concat(w.errors, "\n"))
end
print("PASS demonology: Felguard and Felhunter interrupts follow the pet")

do
    local w = World.New(root, { flavor = "Mainline", playerClass = "DRUID" })
    local core, e = w.core, w.env
    e.TotemFrame = e.CreateFrame("Frame", "TotemFrame", e.UIParent)
    core.Require("MSUF_EnsureDB", "interrupt availability lifecycle")(true)
    w:Advance(1)
    local general = e.MSUF_DB.general
    general.kickReadyShowTarget, general.enableTargetCastbar, general.kickReadyStyle = true, true, "box"
    e.MSUF_DB.gameplay.enablePlayerTotems = false
    core.Castbars.Config.Invalidate()
    local learned, form = false, true
    e.C_SpellBook.IsSpellKnown = function(id) return learned and id == 106839 end
    e.C_SpellBook.IsSpellKnownOrInSpellBook = e.C_SpellBook.IsSpellKnown
    e.C_Spell.IsSpellUsable = function(id) return learned and form and id == 106839, false end
    w.secretCasts, w.secretCooldowns = false, false
    local events = assert(w:Named("MSUF_InterruptReady_EventFrame"))
    local token = {}
    core.KickReady.Register(token, function() end, true)
    core.Require("MSUF_Castbars_OnSettingsChanged", "interrupt availability lifecycle")()
    w:Fire(events, "SPELLS_CHANGED")
    assert(core.KickReady.SlotCount() == 0, "Druid without an interrupt resolved a spell")
    local target, guid = core.Castbars.Frames.Get("target"), "NoInterrupt-Cast"
    w:StartCast("target", "Fireball", 3, 1, { spellID = 133, guid = guid })
    w:Fire(target, "UNIT_SPELLCAST_START", "target", guid, 133, 1)
    w:Advance(.2)
    assert(not (target.kickReadyBox and target.kickReadyBox:IsShown()) and not target._kickReadyBorderTinted,
        "character with no interrupt received a red not-ready indicator")
    assert(not events.events.SPELL_UPDATE_COOLDOWN, "character with no interrupt listened for cooldowns")
    learned = true
    w:Fire(events, "SPELLS_CHANGED")
    assert(target.kickReadyBox and target.kickReadyBox:IsShown() and target.kickReadyBox.fill.vertexColor[2] == 1,
        "learning a known interrupt did not refresh the active cast")
    form = false
    w:Fire(events, "UPDATE_SHAPESHIFT_FORM")
    assert(target.kickReadyBox:IsShown() and target.kickReadyBox.fill.vertexColor[1] == 1,
        "an interrupt unavailable in the current form was not marked red")
    -- B1-4: Fill style must also tint unavailable when a known interrupt is blocked by form.
    e.MSUF_DB.general.kickReadyStyle = "fill"
    core.Castbars.Config.Invalidate()
    local _, _, _, _, readyBool, useTint = core.Castbars.Utils.Castbar_GetInterruptUnavailableTintArgs(target)
    assert(useTint == true and readyBool == false,
        "B1-4: fill style did not mark a form-blocked known interrupt as unavailable")
    e.MSUF_DB.general.kickReadyStyle = "box"
    core.Castbars.Config.Invalidate()
    learned = false
    w:Fire(events, "SPELLS_CHANGED")
    assert(not target.kickReadyBox:IsShown() and not target._kickReadyBorderTinted,
        "unlearning an interrupt left a stale mark on the active cast")
    e.MSUF_DB.general.kickReadyStyle = "fill"
    core.Castbars.Config.Invalidate()
    assert(core.Castbars.Utils.Castbar_GetInterruptUnavailableTintArgs(target) == nil,
        "B1-4: fill style tinted unavailable when no interrupt is known")
    e.MSUF_DB.general.kickReadyStyle = "box"
    core.Castbars.Config.Invalidate()
    core.KickReady.Unregister(token)
    assert(#w.errors == 0, table.concat(w.errors, "\n"))
end
print("PASS interrupt availability changes refresh the active cast")

do
    local w = World.New(root, { flavor = "Vanilla", playerClass = "WARRIOR" })
    local core, e = w.core, w.env
    core.Require("MSUF_EnsureDB", "unavailable shield bash contract")(true)
    local general = e.MSUF_DB.general
    general.kickReadyShowTarget, general.enableTargetCastbar, general.kickReadyStyle = true, true, "box"
    e.C_SpellBook.IsSpellKnown = function(id) return id == 72 end
    e.C_Spell.IsSpellUsable = function(id) return id == 72 and false, false end
    e.C_Spell.GetSpellName = function(id) return id == 72 and "Shield Bash" or "Unknown" end
    core.Castbars.Config.Invalidate()
    local token = {}
    core.KickReady.Register(token, function() end, true)
    local target = core.Castbars.Frames.CreateCastbarPreviewFrame("target", nil,
        { parent = e.UIParent, width = 250, height = 30 })
    target._msufIsPreview = false
    target.MSUF_castActive = true
    core.Castbars.KickReady.KickReady_RefreshFrame(target, { active = true, isNotInterruptible = false })
    assert(target.kickReadyBox and target.kickReadyBox:IsShown(),
        "known Shield Bash without a shield was hidden instead of marked unavailable")
    core.KickReady.Unregister(token)
end
print("PASS known but unavailable interrupt shows red state")

-- Forever resolves learned Shield Bash ranks independently of Pummel.
local function CheckShieldBash(flavor)
    local w = World.New(root, { flavor = flavor, playerClass = "WARRIOR" })
    local core, e = w.core, w.env
    core.Require("MSUF_EnsureDB", "shield bash contract")(true)
    local general = e.MSUF_DB.general
    for _, key in ipairs({ "kickReadyShowTarget", "kickReadyShowFocus", "kickReadyShowBoss", "kickReadyShowArena",
        "enableFocusKickIcon", "kickReadyShowNameplates" }) do general[key] = false end
    core.Castbars.Config.records.focus.focusKickEnabled = false
    core.Castbars.Config.Invalidate()
    local rank, shield, stance, rage, pummel = 72, true, true, true, false
    local function IsShieldBash(id) return id == 72 or id == 1671 or id == 1672 or id == 29704 end
    e.C_SpellBook.IsSpellKnown = function(id)
        return (id == 72 and rank ~= nil) or id == rank or (id == 6552 and pummel)
    end
    e.C_Spell.IsSpellUsable = function(id)
        if IsShieldBash(id) then return shield and stance and rage, shield and stance and not rage end
        return pummel, false
    end
    local getSpellName = e.C_Spell.GetSpellName
    e.C_Spell.GetSpellName = function(id) return IsShieldBash(id) and "Shield Bash" or getSpellName(id) end
    w.secretCooldowns = false
    local k, token = core.KickReady, {}
    k.Register(token, function() end, true)
    local events = assert(w:Named("MSUF_InterruptReady_EventFrame"))
    if flavor == "Vanilla" or flavor == "TBC" then
        rank = flavor == "TBC" and 29704 or 72
        w:Fire(events, "SPELLS_CHANGED")
        assert(k.SlotCount() == 1 and k.Spell(1) == rank, flavor .. ": Shield Bash is missing")
        assert(events.events.PLAYER_EQUIPMENT_CHANGED, flavor .. ": Shield Bash does not observe shield swaps")
        shield = false
        w:Fire(events, "PLAYER_EQUIPMENT_CHANGED", 17)
        assert(k.SlotCount() == 0, flavor .. ": unequipping the shield retained Shield Bash")
        shield, pummel = true, true
        w:Fire(events, "SPELLS_CHANGED")
        assert(k.SlotCount() == 2 and k.Spell(1) == 6552 and k.Spell(2) == rank,
            flavor .. ": Pummel and Shield Bash must resolve independently")
    elseif flavor ~= "Forever" then
        assert(k.SlotCount() == 0 and not events.events.PLAYER_EQUIPMENT_CHANGED, flavor .. ": Classic handling leaked")
        pummel = true
        w:Fire(events, "SPELLS_CHANGED")
        assert(k.SlotCount() == 1 and k.Spell(1) == 6552, flavor .. ": Pummel regressed")
    else
        assert(k.SlotCount() == 1 and k.Spell(1) == 72, "Forever: learned rank 1 is missing without Pummel")
        for _, nextRank in ipairs({ 1671, 1672 }) do
            rank = nextRank
            w:Fire(events, "SPELLS_CHANGED")
            assert(k.Spell(1) == nextRank, "Forever: highest learned Shield Bash rank is not selected")
        end
        assert(events.events.PLAYER_EQUIPMENT_CHANGED, "Forever: Shield Bash does not observe shield swaps")
        k.SetActive(token, true)
        local green, red = e.CreateColor(0, 1, 0, 1), e.CreateColor(1, 0, 0, 0)
        assert(k.SelectSlotColor(1, green, red) == green, "usable Shield Bash is not ready")
        w.cooldowns[1672] = { startTime = w.clock, total = 12 }
        w:Fire(events, "SPELL_UPDATE_COOLDOWN", 1671)
        assert(k.SelectSlotColor(1, green, red) == red, "another rank's event did not refresh Shield Bash")
        w.cooldowns[1672] = nil
        w:Fire(events, "SPELL_UPDATE_COOLDOWN", 1672)
        assert(k.SelectSlotColor(1, green, red) == green, "Shield Bash reset stayed unavailable")
        shield = false
        w:Fire(events, "PLAYER_EQUIPMENT_CHANGED", 17)
        assert(k.SlotCount() == 0, "unequipping the shield retained Shield Bash")
        shield, rage = true, false
        w:Fire(events, "PLAYER_EQUIPMENT_CHANGED", 17)
        assert(k.Spell(1) == 1672, "low rage was incorrectly treated as missing Shield Bash")
        stance = false
        w:Fire(events, "UPDATE_SHAPESHIFT_FORM")
        assert(k.SlotCount() == 0, "unusable stance retained Shield Bash")
        pummel = true
        w:Fire(events, "SPELLS_CHANGED")
        assert(k.SlotCount() == 1 and k.Spell(1) == 6552, "Pummel disappeared when Shield Bash became unusable")
        stance = true
        w:Fire(events, "UPDATE_SHAPESHIFT_FORM")
        assert(k.SlotCount() == 2 and k.Spell(1) == 6552 and k.Spell(2) == 1672, "Pummel and Shield Bash must resolve independently")
        k.SetActive(token, false)
    end
    k.Unregister(token)
    assert(not events.events.PLAYER_EQUIPMENT_CHANGED, flavor .. ": equipment listener leaked after disabling owners")
    assert(#w.errors == 0, table.concat(w.errors, "\n"))
end
for _, flavor in ipairs({ "Forever", "Mainline", "Vanilla", "TBC", "Mists" }) do CheckShieldBash(flavor) end
print("PASS shield bash: Forever ranks, readiness, equipment, stance, Pummel coexistence and client isolation")
do
    local w = World.New(root, { flavor = "TBC", playerClass = "PALADIN" })
    w.core.Require("MSUF_EnsureDB", "TBC Avengers Shield contract")(true)
    w.env.C_SpellBook.IsSpellKnown = function(id) return id == 31935 end
    local token = {}
    w.core.KickReady.Register(token, function() end, true)
    w:Fire(assert(w:Named("MSUF_InterruptReady_EventFrame")), "SPELLS_CHANGED")
    assert(w.core.KickReady.SlotCount() == 0, "TBC Avenger's Shield was treated as an interrupt")
    w.core.KickReady.Unregister(token)
end
print("PASS TBC Avenger's Shield is not an interrupt")
