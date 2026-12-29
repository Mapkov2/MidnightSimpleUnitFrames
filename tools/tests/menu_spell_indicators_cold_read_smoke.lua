-- Merely viewing spell indicators must leave even a never-used spec untouched.
local root, client = assert(arg[1]):gsub("\\", "/"), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local State = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
local mw = World.Open(root, client, { clientScriptBindings = true, nativeButtonLifecycle = true,
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        world.env.C_EncodingUtil = codec.New()
        world.env.Enum = setmetatable({ CompressionMethod = codec.CompressionMethod, CompressionLevel = codec.CompressionLevel },
            { __index = world.env.Enum })
    end })
local M, core, env = mw.M, mw.core, mw.env
local function settle() mw:RunTimers(20000) end
local function snapshot() return State.Literal(env.MSUF_GlobalDB.profiles) end
local P = M.GroupIndicatorsParts
local registry = M.GroupPage.GF().SpellIndicators
local function Read(ui)
    local scope = ui.scope
    local cfg = M.EnsureDB()["gf_" .. scope].spellIndicators
    local spec = P.EffectiveSpellSpec(scope)
    local before, writes, undo = snapshot(), core.ApplyService.writeSerial, M.GetHistoryState().undoCount
    local prior = cfg.specs[spec]
    for _, mode in ipairs({ "basics", "all" }) do
        assert(ui:SelectPart("Spell indicators", true, nil, mode))
        ui:RefreshSelection()
        settle()
        assert(cfg.specs[spec] == prior, "opening " .. scope .. " created " .. tostring(spec))
        assert(before == snapshot(), "opening Spell indicators changed a profile")
    end
    assert(writes == core.ApplyService.writeSerial and undo == M.GetHistoryState().undoCount)
end
Read(Rows.Open(mw, "party"))
Read(Rows.Open(mw, "raid"))

-- A built-in spell must show its real default shape and size while still
-- absent from the profile. A first edit should materialize only that spell.
local ui = Rows.Open(mw, "party", "Whole group")
-- Inspect editable controls even when the factory profile disables Party.
M.EnsureDB().gf_party.enabled = true
local cfg = M.EnsureDB().gf_party.spellIndicators
local spec, spell, original
for key, entries in pairs(registry.SpecDefaults) do
    for _, info in ipairs(registry.TrackableAuras[key] or {}) do
        local entry = entries[info.name]
        if entry and entry.placed and entry.placed.size and entry.enabled ~= false
            and (not original or entry.placed.type == "square") then
            spec, spell, original = key, info.name, entry
        end
    end
end
assert(original, "client has no default spell to inspect")
cfg.spec, cfg.enabled, cfg.specs = spec, true, {}
P.SetCurrentSpellAura("party", spell)
local defaults = State.Literal(registry.SpecDefaults)
M.SyncExternalHistoryState()
local clean = snapshot()
Read(ui)
local function Row(id)
    local key = "menu2.gf_auras.group.spell." .. id
    for _, row in ipairs(ui.partByKey["Spell indicators"].settings) do
        if row.control == key then
            assert(ui:Reveal("party", "Spell indicators", row))
            settle()
            local control = assert(ui.unitEditorWidgets[row.key])
            assert(control:IsVisible() and control:IsEnabled())
            return control
        end
    end
    error("missing " .. id)
end
assert(Row("placed.size"):GetValue() == original.placed.size)
local slider = Row("selected.layer")
assert(clean == snapshot() and not cfg.specs[spec], "reading the selected layer created the spell")
local desired = slider:GetValue() == 15 and 14 or 15
slider:SetValue(desired)
World.FireScript(slider, "OnValueChanged", desired)
settle()
local saved = assert(cfg.specs[spec] and cfg.specs[spec][spell])
assert(saved.layer == desired and saved.placed.type == original.placed.type and saved.placed.size == original.placed.size)
assert(saved.placed ~= original.placed, "the editable spell shares its placement with the registry")
for aura in pairs(cfg.specs[spec]) do assert(aura == spell, "one edit stored the entire spec") end
assert(M.Undo())
settle()
assert(not M.EnsureDB().gf_party.spellIndicators.specs[spec], "undoing a first edit recreated the spell")
-- A spell without its own layer shows the group's default layer, the one its icon is drawn on; 0 is a layer of its own.
cfg = M.EnsureDB().gf_party.spellIndicators
cfg.layer = 17
M.SyncExternalHistoryState()
clean = snapshot()
Read(ui)
slider = Row("selected.layer")
assert(slider:GetValue() == 17, "the spell shows layer " .. tostring(slider:GetValue()) .. " instead of the group's 17")
assert(clean == snapshot(), "reading the inherited layer changed the profile")
slider:SetValue(0)
World.FireScript(slider, "OnValueChanged", 0)
settle()
assert(cfg.specs[spec][spell].layer == 0 and Row("selected.layer"):GetValue() == 0, "a spell on layer 0 shows the group's layer")
assert(M.Undo())
settle()
assert(Row("selected.layer"):GetValue() == 17, "undo did not return to the group's layer")

-- Search inspects a spell of another spec: moving its insertion sample saves that spell alone, not the shared default.
do
    local other, aura, default
    for key, entries in pairs(registry.SpecDefaults) do
        for _, info in ipairs(key ~= spec and registry.TrackableAuras[key] or {}) do
            local entry = entries[info.name]
            if entry and entry.placed and entry.placed.type ~= "none" then other, aura, default = key, info.name, entry.placed end
        end
    end
    assert(other, "client has no second spec to inspect")
    M.gfSpellInspectSpec = { party = other }
    P.SetCurrentSpellAura("party", aura, other)
    ui:SelectPart("Spell indicators")
    ui:RefreshSelection()
    M.RunEntryRefreshers(M.cache.gf_editor, { force = true })
    settle()
    local box = ui.groupBox
    local sample = box._handles.si
    assert(sample:IsShown() and not sample._cfgSpellItem, "the inspected spell has no insertion sample")
    assert(M.PreviewSelectionBar.SelectHandle(box, sample))
    env.GetCurrentKeyBoardFocus = function() end
    env.IsShiftKeyDown, env.IsControlKeyDown = env.GetCurrentKeyBoardFocus, env.GetCurrentKeyBoardFocus
    M.SyncExternalHistoryState()
    local before, x, y = snapshot(), default.x or 0, default.y or 0
    for step = 1, 2 do
        World.FireScript(box, "OnKeyDown", "RIGHT")
        settle()
        local moved = M.EnsureDB().gf_party.spellIndicators.specs[other]
        assert(defaults == State.Literal(registry.SpecDefaults), "moving the sample changed the shared defaults")
        assert(moved and moved[aura].placed.x == x + step and moved[aura].placed.y == y, "the move was not saved")
        assert(moved[aura].placed.type == default.type and moved[aura].placed.size == default.size, "the move changed the shape")
        assert(P.CurrentSpellConfig("raid", false) ~= moved[aura], "another scope shares the moved spell")
    end
    assert(M.Undo() and M.Undo())
    settle()
    assert(before == snapshot(), "undoing both moves left the spell in the profile")

    -- A real preview icon supersedes the search sample, even with the menu still open.
    local party = M.EnsureDB().gf_party
    local prior = party.spellIndicators
    local handle = box:EnsureSpellIndicatorHandle({ specKey = spec, auraName = spell, placed = original.placed }, 1)
    for _, mode in ipairs({ "multi", spec }) do
        local records = { [other] = { [aura] = { onlyOwn = true } }, [spec] = { [spell] = { onlyOwn = true } } }
        party.spellIndicators = { enabled = true, spec = mode, specs = records, multiSpecs = { [spec] = true, [other] = true } }
        M.gfSpellInspectSpec = { party = other, raid = other }
        P.SetCurrentSpellAura("party", aura, other)
        assert(P.EffectiveSpellSpec("party") == other and P.CurrentSpellAura("party") == aura)
        assert(M.PreviewSelectionBar.SelectHandle(box, handle))
        P.OnlyMineSet(false)
        assert(records[other][aura].onlyOwn == true, mode .. ": preview edit changed the search result")
        assert(records[spec][spell].onlyOwn == false, mode .. ": preview edit missed the picked spell")
        assert(M.gfSpellInspectSpec.raid == other, "party pick changed raid inspection")
    end
    party.spellIndicators = prior
    M.gfSpellInspectSpec = nil
    P.SetCurrentSpellAura("party", spell, spec)
end
-- Older profiles may store only one override or explicitly hide a shape.
cfg = M.EnsureDB().gf_party.spellIndicators
local partial = { enabled = true, layer = 12 }
cfg.specs[spec] = { [spell] = partial }
P.SetCurrentSpellAura("party", spell)
local inherited = assert(P.CurrentSpellConfig("party", false))
assert(inherited.layer == 12 and inherited.placed.type == original.placed.type and partial.placed == nil)
partial.placed, partial.frame = false, false
assert(P.PlacedConfig("party", false) == false and P.FrameEffectConfig("party", false) == false)
partial.placed, partial.frame = nil, nil
local editable = assert(P.PlacedConfig("party", true))
assert(editable == partial.placed and editable ~= original.placed and editable.type == original.placed.type)
assert(defaults == State.Literal(registry.SpecDefaults), "shared spell defaults changed")
-- A Bar without a saved width: the slider shows the width the frame draws, and reading it stores none.
partial.enabled = true
for _, case in ipairs({ { 54 }, { 68, width = 68 }, { 57, width = 68, barWidth = 57 } }) do
    editable.type, editable.width, editable.barWidth = "bar", case.width, case.barWidth
    local drawn
    for _, item in ipairs(core.GF.CompileSpellIndicators(M.EnsureDB().gf_party, "party").items) do
        if item.auraName == spell then drawn = item.placed.barWidth end
    end
    ui:RefreshSelection()
    local shown = Row("placed.barwidth"):GetValue()
    assert(drawn == case[1] and shown == drawn, ("Bar width shows %s while the frame draws %s"):format(tostring(shown), tostring(drawn)))
    assert(editable.barWidth == case.barWidth and editable.width == case.width, "reading the Bar width stored one")
end
-- A malformed addition must never replace a complete custom list or keep just its links.
partial.custom, partial.spells = true, "123,456"
M.SyncExternalHistoryState()
ui:RefreshSelection()
local function TypeIDs(text, blur)
    local box = Row("selected.spell_ids")
    box:SetFocus()
    box:SetText(text)
    if blur then box:ClearFocus() end
    World.FireScript(box, blur and "OnEditFocusLost" or "OnEnterPressed")
    settle()
    return P.CurrentSpellConfig("party", false).spells
end
assert(TypeIDs("123,456,78x") == "123,456", "a typo dropped existing aura IDs")
assert(TypeIDs("123,0") == "123,456", "invalid number allowed a partial replacement")
assert(TypeIDs("|Hspell:789|h[Spell 2]|h,456,bad", true) == "123,456", "a broken list kept just the link")
assert(TypeIDs("|Hspell:789|h[Spell 2]|h,456,789") == "789,456", "valid mixed IDs did not survive")
assert(TypeIDs("", true) == "", "clearing an aura list failed")
do
    local id = 9876543
    assert(P.AddCustomBuffResolved(nil, "party", spec, { id, id + 1 }))
    settle()
    local item = P.CurrentSpellConfig("party", false)
    item.enabled = false
    local saved = snapshot()
    assert(P.AddCustomBuffResolved(nil, "party", spec, { id }))
    settle()
    assert(saved == snapshot(), "adding the primary ID again changed the saved list or enabled the icon")
    assert(P.AddCustomBuffResolved(nil, "party", spec, { id + 1 }))
    assert(saved == snapshot(), "adding a secondary ID changed an existing icon")
    -- Drive the + tile's input. A suggested pair must be addable before the menu offers it.
    local show, spells, auras = M.ShowPrompt, env.C_Spell, env.C_UnitAuras
    local prompt, active
    M.ShowPrompt = function(key, options) prompt = { key = key, accept = options.onAccept, cancel = options.onCancel } end
    env.C_Spell = setmetatable({ GetSpellInfo = function() return { name = "Test buff", iconID = 123 } end }, { __index = spells })
    env.C_UnitAuras = setmetatable({ GetAuraDataBySpellName = function() return { spellId = active } end }, { __index = auras })
    local function Enter(entered, suggested, targetSpec)
        active, prompt = suggested, nil
        targetSpec = targetSpec or spec
        P.SetCurrentSpellAura("party", spell, targetSpec)
        P.SpellTileGrid.OnMouseUp({}, { _isAddTile = true, _specKey = targetSpec }, "LeftButton")
        assert(prompt and prompt.key == "MSUF2_GF_SPELL_CUSTOM_BUFF_ID")
        local accept = prompt.accept
        prompt = nil
        accept(tostring(entered))
        return prompt
    end
    assert(not Enter(id, id + 2), "offered both IDs despite an existing primary ID")
    assert(P.CurrentSpellAura("party") == tostring(id) and saved == snapshot())
    assert(not Enter(id + 2, id + 1), "offered both IDs despite an existing suggested ID")
    assert(P.CurrentSpellAura("party") == tostring(id) and saved == snapshot())
    local pair = assert(Enter(id + 2, id + 3), "two new IDs no longer offer a choice")
    assert(pair.key == "MSUF2_GF_SPELL_CUSTOM_BUFF_AURA_ID")
    pair.accept()
    settle()
    assert(P.CurrentSpellConfig("party", false).spells == (id + 2) .. "," .. (id + 3), "confirmed pair lost a new ID")
    -- Every question belongs to the profile it was asked for: a late answer changes no profile.
    do
        local own, switch = env.MSUF_ActiveProfile, core.PublicGlobals.MSUF_SwitchProfile
        env.MSUF_GlobalDB.profiles.Other = core.ProfileFields.CopySnapshot(env.MSUF_DB)
        local custom = { _customBuff = true, _specKey = spec, _auraName = tostring(id + 2), _info = { name = "Test buff" } }
        local add = { _isAddTile = true, _specKey = spec }
        for name, question in pairs({
            ["buff ID"] = { ask = function() P.SpellTileGrid.OnMouseUp({}, add, "LeftButton") end, text = tostring(id + 7) },
            ["both IDs"] = { ask = function() assert(Enter(id + 7, id + 8), "the pair was not offered") end },
            ["entered ID"] = { ask = function() assert(Enter(id + 7, id + 8), "the pair was not offered") end, answer = "cancel" },
            ["remove buff"] = { ask = function() P.SpellTileGrid.OnMouseUp({}, custom, "RightButton") end },
        }) do
            question.ask()
            local answer = prompt[question.answer or "accept"]
            assert(switch("Other"))
            local before = snapshot()
            answer(question.text)
            settle()
            assert(before == snapshot(), "a late answer to the question for " .. name .. " changed another profile")
            assert(switch(own))
            settle()
        end
        -- In time it does its work.
        P.SpellTileGrid.OnMouseUp({}, custom, "RightButton")
        settle()
        prompt.accept()
        settle()
        assert(not M.EnsureDB().gf_party.spellIndicators.specs[spec][tostring(id + 2)], "the answer did not remove the buff")
        assert(M.Undo())
        settle()
    end

    -- A custom cast ID and its aura ID share a slot only where the client maps them.
    local paladin = (client == "Forever" or client == "Vanilla") and "ClassicPaladin" or "HolyPaladin"
    cfg = M.EnsureDB().gf_party.spellIndicators
    cfg.spec = paladin
    assert(P.EffectiveSpellSpec("party") == paladin)
    local function Custom(value)
        return { custom = true, enabled = true, spellID = value, spells = tostring(value), placed = { type = "bar" } }
    end
    local function ExpectSelection(value, key, suggestion)
        local before, undo = State.Literal(cfg.specs[paladin]), M.GetHistoryState().undoCount
        assert(not Enter(value, suggestion, paladin), "offered a pair for an existing alias")
        assert(P.CurrentSpellAura("party") == tostring(key), "wrong custom selection for " .. value)
        assert(before == State.Literal(cfg.specs[paladin]) and undo == M.GetHistoryState().undoCount,
            "existing buff changed its spec or history")
    end
    for _, ids in ipairs({ { 642, 63148 }, { 63148, 642 }, { 498, 403876 }, { 403876, 498 } }) do
        local first, other = ids[1], ids[2]
        local entries = { [tostring(first)] = Custom(first) }
        cfg.specs[paladin] = entries
        registry.RefreshFromDB()
        if client == "Mainline" then
            ExpectSelection(other, first)
            entries[tostring(first)].enabled = false
            ExpectSelection(other, first)
            ExpectSelection(id + 4, first, other)
            -- Profiles may already have two independently styled icons. Exact IDs win in either order.
            entries[tostring(other)] = Custom(other)
            entries[tostring(other)].placed.type = "icon"
            registry.RefreshFromDB()
            ExpectSelection(first, first)
            ExpectSelection(other, other)
        else
            assert(not Enter(other, nil, paladin) and entries[tostring(other)] and entries[tostring(first)], "unrelated IDs were merged")
        end
    end
    if client == "Mainline" then
        local entry = Custom(id)
        entry.spells = id .. ",642"
        cfg.specs[paladin] = { [tostring(id)] = entry }
        registry.RefreshFromDB()
        ExpectSelection("1234567,63148", id)
    end
    M.ShowPrompt, env.C_Spell, env.C_UnitAuras = show, spells, auras
end
if client == "Mainline" then
    local shaman = "RestorationShaman"
    M.EnsureDB().gf_party.spellIndicators.spec = shaman
    P.SetCurrentSpellAura("party", "Riptide", shaman)
    local before = snapshot()
    for _, id in ipairs({ 974, 382021, 382022 }) do
        local aura = assert(registry.AltSpellIDs[shaman][id])
        assert(P.AddCustomBuffResolved(nil, "party", shaman, { id }))
        assert(P.CurrentSpellAura("party") == aura and snapshot() == before,
            "alternate ID " .. id .. " did not select the existing " .. aura .. " icon without writing")
    end
end
print("menu_spell_indicators_cold_read_smoke " .. client .. ": pass")
