-- Exercise the editor switches through their real declarations, including the first filter history preparation.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = World.InstallNativeUnitInputs,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db, capabilities = mw.M, mw.env.MSUF_DB, mw.core.Client
local failures, count = {}, 0
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
end
local function Switch(ui, row, record, key, initial)
    local setting = row.presence or row
    local label = ui.scope .. "." .. key
    record[key] = initial
    M.UnitEditorAuraRows.Release()
    M.ClearHistory()
    local access = assert(M.EditorSpecs.Access(setting, ui.scope), label)
    local before = access.get()
    assert(type(before) == "boolean", label)
    for step, on in ipairs({ not before, before }) do
        if access.ctx.prepareNativeHistory then access.ctx.prepareNativeHistory() end
        if row.presence then
            assert(M.UnitEditorRows.SetPresence(setting, ui.scope, on), label)
        else
            access.write(on)
        end
        mw:RunTimers()
        Check(access.get() == on, label .. " did not toggle")
        Check(M.GetHistoryState().undoCount == step, label .. " undo count " .. M.GetHistoryState().undoCount)
    end
    Check(record[key] == initial, label .. " " .. tostring(initial) .. " -> " .. tostring(record[key]))
    count = count + 1
end
local function Row(ui, suffix)
    for _, part in ipairs(ui.parts) do
        for _, setting in ipairs(part.settings) do
            if setting.control:sub(-#suffix) == suffix then return setting end
        end
    end
    error(ui.scope .. ": missing " .. suffix)
end
local function Open(unit)
    db[unit].enabled = true
    local ui = assert(M.EditorPilot.Open(unit))
    mw:RunTimers()
    return ui
end
local function Status(ui, id, key)
    local part = assert(ui.partByKey["status:" .. id], id)
    Switch(ui, part, db[ui.scope], key)
    Switch(ui, part, db[ui.scope], key, false)
end
local function Castbar(ui)
    local fields = M.UnitPage.CASTBAR_FIELDS[ui.scope]
    local backend, enabled = db.general[fields.backend], db.general[fields.enable]
    Switch(ui, ui.partByKey.Castbar, db.general, fields.providerMemory)
    Switch(ui, ui.partByKey.Castbar, db.general, fields.providerMemory, "MSUF")
    assert(db.general[fields.backend] == backend and db.general[fields.enable] == enabled, ui.scope .. ": castbar state lost")
end

local pet = Open("pet")
Switch(pet, Row(pet, "use_player_class_color"), db.general, "petFrameUsePlayerClassColor")
Switch(pet, Row(pet, "use_player_class_color"), db.general, "petFrameUsePlayerClassColor", false)
db.auras3.perUnit.pet = {}
local auras = db.auras3.perUnit.pet
mw.core.MSUF_Auras3.MenuModel.SetUnitEnabled("pet", true)
for _, lane in ipairs({ "Buffs", "Debuffs" }) do
    auras.layoutShared, auras.overrideSharedLayout = {}, nil
    Switch(pet, assert(pet.partByKey[lane], lane), auras.layoutShared, "show" .. lane)
    Check(not next(auras.layoutShared) and auras.overrideSharedLayout == nil, "explicit " .. lane .. " settings after toggle")
    auras.layoutShared, auras.overrideSharedLayout = {}, true
    Switch(pet, pet.partByKey[lane], auras.layoutShared, "show" .. lane, true)
    Check(auras.overrideSharedLayout == true and not auras.layoutShared["max" .. lane], "explicit " .. lane .. " switch lost")
end

if not capabilities.IsClassic then
    auras.blacklist, auras.overrideBlacklist = nil, nil
    local hide = Row(pet, ".debuff.filters.hide-permanent")
    local access = assert(M.EditorSpecs.Access(hide, "pet"))
    access.write(true)
    Check(auras.overrideBlacklist and auras.blacklist.debuffs.hidePermanent, "missing Pet exclusion")
    access.write(false)
    Check(not auras.blacklist and auras.overrideBlacklist == nil, "empty Pet blacklist after toggle")
    local held = { spells = {}, debuffs = { spells = {} } }
    auras.blacklist = held
    M.UnitEditorAuraRows.Release()
    access.write(true)
    access.write(false)
    Check(auras.blacklist == held and auras.overrideBlacklist == nil and not held.debuffs.hidePermanent,
        "empty saved Pet list acquired an override")
    access.write(true)
    auras.blacklist.debuffs.spells["17"] = true
    access.write(false)
    Check(auras.overrideBlacklist and auras.blacklist.debuffs.spells["17"], "toggle removed another blacklist edit")
end
local target = Open("target")
Status(target, "raceText", "showRaceIndicator")
Status(target, "classText", "showClassTextIndicator")
Status(target, "statusAFKTimer", "statusAFKTimerEnabled")
if capabilities.IsForever then Status(target, "statusConsumptionText", "statusConsumptionTextEnabled") end
if capabilities.SupportsThreatText then
    Status(target, "statusThreat", "showThreatIndicator")
    db.general.showThreatIndicator = false
    Status(target, "statusThreat", "showThreatIndicator")
end
Castbar(target)

local owner = db.auras3.perUnit.target
owner.overrideBlacklist = true
owner.blacklist = { buffs = { spells = {} }, debuffs = { spells = {} }, spells = {} }
do
    local hide = Row(target, ".debuff.filters.hide-permanent")
    local access = assert(M.EditorSpecs.Access(hide, "target"))
    for _, prior in ipairs({ false, true }) do
        owner.blacklist, owner.overrideBlacklist = nil, prior
        M.UnitEditorAuraRows.Release()
        local before = access.get()
        access.write(not before)
        access.write(before)
        Check(owner.blacklist == nil and owner.overrideBlacklist == prior, "empty list failed to restore override " .. tostring(prior))
    end
    owner.blacklist = { spells = {}, buffs = { spells = { ["17"] = true } } }
    owner.overrideBlacklist = true
    M.UnitEditorAuraRows.Release()
    access.write(true)
    access.write(false)
    Check(not owner.blacklist.debuffs and owner.blacklist.buffs.spells["17"], "toggle left a new lane in the existing blacklist")
    access.write(true)
    owner.blacklist.debuffs.spells["42"] = true
    access.write(false)
    Check(owner.blacklist.debuffs.spells["42"], "an edit to the new lane was lost")
    owner.blacklist = { buffs = { spells = {} }, debuffs = { spells = {} }, spells = {} }
end
local nonPlayer = Row(target, M.CLASSIC_AURA_FILTERS_REDUCED and ".debuff.filters.non-player" or ".debuff.filters.nonplayer")
Switch(target, nonPlayer, owner.filters.debuffs, "nonPlayer")
Switch(target, nonPlayer, owner.filters.debuffs, "nonPlayer", false)
for _, lane in ipairs({ "buff", "debuff" }) do
    local hide = Row(target, "." .. lane .. ".filters.hide-permanent")
    Switch(target, hide, owner.blacklist[lane .. "s"], "hidePermanent")
    Switch(target, hide, owner.blacklist[lane .. "s"], "hidePermanent", false)
end
if capabilities.IsClassic then
    owner.filters.buffs.hidePermanent = true
    Switch(target, Row(target, ".buff.filters.hide-permanent"), owner.blacklist.buffs, "hidePermanent")
end
if capabilities.SupportsUnit("focus") then
    local focus = Open("focus")
    Castbar(focus)
    local override = Row(focus, ".castbar.focus.override.enabled")
    Switch(focus, override, db.general, "focusCastbarOverrideEnabled")
    Switch(focus, override, db.general, "focusCastbarOverrideEnabled", false)
end
if capabilities.SupportsUnit("boss") then
    local boss = Open("boss")
    Status(boss, "bossNumber", "showBossNumberIndicator")
    Castbar(boss)
    -- Cooldown controls share a fold with the decimal threshold. All five bosses keep their own slider value.
    local expected = {}
    local function Thresholds(seed)
        for i = 1, 5 do
            local unit = db.auras3.perUnit["boss" .. i]
            if seed then
                unit.layoutShared = unit.layoutShared or {}
                unit.layoutShared.debuffCooldownDecimalSeconds = i
            end
            Check(unit.layoutShared.debuffCooldownDecimalSeconds == i, "cooldown switch changed decimals for boss" .. i)
        end
    end
    Thresholds(true)
    M.UnitEditorAuraRows.Release()
    for _, row in ipairs(boss.partByKey.Debuffs.settings) do
        if row.kind == "toggle" and (row.control:find("cooldown", 1, true) or row.control:find("round-up-duration", 1, true)) then
            local access = assert(M.EditorSpecs.Access(row, "boss"))
            local before = access.get()
            access.write(not before)
            Check(access.get() == not before, "could not toggle " .. row.control)
            Thresholds()
            access.write(before)
            Check(access.get() == before, "could not restore " .. row.control)
            Thresholds()
            expected[row.control:match("[^.]+$")] = true
        end
    end
    Check(expected.showcooldownswipe and expected.showcooldowntext, "missing cooldown switch")
    if not capabilities.IsClassic then Check(expected["round-up-duration-text"], "missing rounding switch") end
end
local tot = Open("targettarget")
local portrait = tot.partByKey.Portrait
Switch(tot, portrait, db.targettarget, "portraitMode")
Switch(tot, portrait, db.targettarget, "portraitMode", "OFF")
Switch(tot, portrait, db.targettarget, "portraitMode", "RIGHT")
-- A part switch takes over its native lane only while the change lasts.
local function CheckGroup(scope)
    local key = "gf_" .. scope
    db[key].enabled = true
    local ui = assert(M.GroupEditor.Open(scope, "Buffs"))
    mw:RunTimers()
    if capabilities.IsForever then
        local part = assert(ui.partByKey["Eating / Drinking Text"])
        Switch({ scope = key }, part, db[key], "statusConsumptionText")
        Switch({ scope = key }, part, db[key], "statusConsumptionText", false)
        Switch({ scope = key }, part, db[key], "statusConsumptionText", true)
    end
    local tenths = Row(ui, ".field.powertenths")
    db[key].powerHeight = 5
    Switch({ scope = key }, tenths, db[key], "powerTenths")
    Switch({ scope = key }, tenths, db[key], "powerTenths", false)
    Switch({ scope = key }, tenths, db[key], "powerTenths", true)
    local function Cycle(label, lane, native, enabled, own, old)
        local state = M.GroupPage.AurasRoot(scope)
        state.renderer, state.enabled = "NATIVE_12_1", enabled
        state.blizzardTypes[native], state[lane].enabled = old, own
        local before = M.DeepCopy(state)
        local part = assert(ui.partByKey[label], label)
        local setting = assert(part.presence, label)
        local access = assert(M.EditorSpecs.Access(setting, key), label)
        local was = access.get()
        M.ClearHistory()
        for step, value in ipairs({ not was, was }) do
            assert(M.UnitEditorRows.SetPresence(setting, key, value), label)
            mw:RunTimers()
            Check(access.get() == value, key .. "." .. label .. " did not toggle")
            Check(M.GetHistoryState().undoCount == step, key .. "." .. label .. " undo count")
        end
        local after = M.GroupPage.AurasRoot(scope)
        Check(mw.core.ProfileFields.Equal(after, before), key .. "." .. label .. " failed to restore " .. tostring(old)
            .. ", now " .. tostring(after.blizzardTypes[native]) .. " / " .. tostring(after.renderer))
        assert(M.Undo(), "could not undo " .. label)
        mw:RunTimers()
        Check(access.get() == not was, key .. "." .. label .. " undo lost the first switch")
        assert(M.Redo(), "could not redo " .. label)
        mw:RunTimers()
        -- History reloads the profile and fills missing buff fields from the factory.
        if lane == "buff" and old == nil and own == nil then
            before.buff.enabled, before.blizzardTypes.buffs = true, false
        end
        Check(mw.core.ProfileFields.Equal(M.GroupPage.AurasRoot(scope), before), key .. "." .. label .. " redo lost native state")
        count = count + 1
    end
    Cycle("Debuffs", "debuff", "debuffs", true, true, true)
    Cycle("Buffs", "buff", "buffs", true, true, false)
    Cycle("Buffs", "buff", "buffs", true, nil, nil)
    Cycle("Debuffs", "debuff", "debuffs", false, true, false)
    local state = M.GroupPage.AurasRoot(scope)
    local setting = ui.partByKey.Debuffs.presence
    assert(M.UnitEditorRows.SetPresence(setting, key, true))
    mw:RunTimers()
    state.buff.size = 37
    assert(M.UnitEditorRows.SetPresence(setting, key, false))
    mw:RunTimers()
    Check(state.enabled and state.buff.size == 37 and state.renderer == "CUSTOM", "overwrote a later buff edit in " .. scope)
end
CheckGroup("party")
CheckGroup("raid")
if client == "Mainline" then CheckGroup("mythicraid") end
assert(#failures == 0, table.concat(failures, "\n"))
print(client, count, "editor switch round trips passed")
