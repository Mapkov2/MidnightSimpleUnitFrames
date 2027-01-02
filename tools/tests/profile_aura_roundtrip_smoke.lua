-- Verify profile strings through the real core graph and staged API.
local root, source = assert(arg[1]):gsub("\\", "/"), assert(arg[2])
local C = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
local clients = { "Mainline", "Forever", "Vanilla", "TBC", "Mists" }
local key = "_msufAuraClients"
local function World(client, saved)
    local w = C.NewWorld(root, client, "Portable-Realm")
    C.Login(w, saved or {})
    return w
end
local function API(w) return w.core.PublicGlobals end
local function DB(w) return w.env.MSUF_DB end
local function List(w)
    local blacklist = DB(w).auras3.perUnit.target.blacklist
    local buffs = blacklist and blacklist.buffs
    return buffs and buffs.spells or {}
end
local function Configure(w, id)
    local target = DB(w).auras3.perUnit.target
    target.overrideBlacklist = true
    target.blacklist = { spells = {}, buffs = { spells = id and { [id] = true } or {} }, debuffs = { spells = {} } }
end
local function Export(w) return assert(API(w).MSUF_ExportSelectionToString("all")) end
do -- Keep fonts distinguishes aura text from icon geometry in the same import.
    local w = World(source)
    local bench = w.core.ProfileWorkbench
    local function Sizes(n, showStacks)
        local party = DB(w).gf_party
        local placed = w.core.MSUF_Auras3.MenuModel.CustomContainer("player", 4, true).placed
        party.spellIndicators = { enabled = true, style = {} }
        for _, style in ipairs({ party.auras.buff, party.auras.debuff, party.auras.externals,
            party.spellIndicators.style, placed }) do
            style.stackSize, style.cooldownSize = n, n + 1
        end
        party.auras.buff.size = n + 12
        party.auras.buff.trackedStackSize, party.auras.buff.trackedCooldownSize = n, n + 1
        party.auras.buff.trackedSize = n + 8
        party.auras.buff.trackedShowStacks = showStacks
    end
    Sizes(16, false)
    local text = Export(w)
    Sizes(10, true)
    local review = assert(bench.ReviewImport(text))
    bench.Preserve(review, "fonts", true)
    local found = 0
    for _, row in ipairs(review.changes) do
        local key = row.path[#row.path]
        if key == "stackSize" or key == "cooldownSize"
            or key == "trackedStackSize" or key == "trackedCooldownSize" then
            assert(not row.selected, table.concat(row.path, "."))
            found = found + 1
        end
    end
    assert(found == 12, "missing aura text size rows: " .. found)
    assert(bench.CommitReview(review))
    local party = DB(w).gf_party
    for _, style in ipairs({ party.auras.buff, party.auras.debuff, party.auras.externals,
        party.spellIndicators.style, DB(w).auras3.customContainers.perUnit.player.items[4].placed }) do
        assert(style.stackSize == 10 and style.cooldownSize == 11)
    end
    assert(party.auras.buff.size == 28, "Keep fonts blocked icon size")
    local buff = party.auras.buff
    assert(buff.trackedStackSize == 10 and buff.trackedCooldownSize == 11, "Keep fonts lost saved tracked sizes")
    assert(buff.trackedSize == 24 and buff.trackedShowStacks == false, "Keep fonts blocked tracked geometry or false")
    assert(bench.CommitReview(assert(bench.ReviewImport(text))))
    assert(DB(w).gf_party.auras.buff.stackSize == 16, "ordinary import lost aura text sizes")
    buff = DB(w).gf_party.auras.buff
    assert(buff.trackedStackSize == 16 and buff.trackedCooldownSize == 17, "ordinary import lost tracked text sizes")
end
do -- Keep fonts also keeps the texts whose saved names say neither font nor text size; icons and bar outlines still arrive.
    local w = World(source)
    local bench = w.core.ProfileWorkbench
    local texts, others = {}, {}
    local function Add(list, root, keys, theirs, own)
        for key in keys:gmatch("%S+") do list[#list + 1] = { root = root, key = key, theirs = theirs, own = own } end
    end
    for _, unit in ipairs({ "player", "target" }) do
        Add(texts, unit, "levelIndicatorSize raceIndicatorSize classTextIndicatorSize raidGroupNameSize stanceIndicatorSize"
            .. " threatIndicatorSize statusAFKTimerSize bossNumberIndicatorSize", 24, 12)
        Add(others, unit, "leaderIconSize raidMarkerSize eliteIconSize pvpIndicatorSize", 24, 12)
    end
    Add(texts, "gf_party", "groupNumberSize", 24, 12)
    Add(others, "gf_party", "leaderIconSize", 24, 12)
    for _, cast in ipairs({ "castbarPlayer", "castbarTarget", "castbarFocus", "bossCast", "arenaCast" }) do
        Add(texts, "general", cast .. "SpellNameOutline " .. cast .. "TimeOutline", "THICKOUTLINE", "NONE")
        Add(texts, "general", cast .. "SpellNameOwn " .. cast .. "TimeOwn", true, false)
    end
    for _, text in ipairs({ "castbarText", "castbarTimerText", "gcdBarSpell", "gcdBarTime", "focusKickText" }) do
        Add(texts, "general", text .. "Outline", "THICKOUTLINE", "NONE")
        Add(texts, "general", text .. "Rendering", "SHARP", "SMOOTH")
        Add(texts, "general", text .. "Shadow", true, false)
        Add(texts, "general", text .. "ShadowOpacity " .. text .. "ShadowDistance", 0.8, 0.4)
    end
    Add(others, "bars", "barOutlineThickness", 4, 1)
    local function Fill(side)
        for _, list in ipairs({ texts, others }) do
            for _, item in ipairs(list) do DB(w)[item.root][item.key] = item[side] end
        end
        DB(w).bars.classPowerTextStyles = { shared = { Own = true, Outline = side == "own" and "NONE" or "THICKOUTLINE" } }
    end
    local function Check(list, side, why)
        for _, item in ipairs(list) do
            local value = DB(w)[item.root][item.key]
            assert(value == item[side], ("%s: %s.%s is %s"):format(why, item.root, item.key, tostring(value)))
        end
    end
    Fill("theirs")
    local text = Export(w)
    Fill("own")
    local review = assert(bench.ReviewImport(text))
    bench.Preserve(review, "fonts", true)
    assert(bench.CommitReview(review))
    Check(texts, "own", "Keep fonts took the imported text style")
    assert(DB(w).bars.classPowerTextStyles.shared.Outline == "NONE", "Keep fonts took the imported resource text style")
    Check(others, "theirs", "Keep fonts blocked an icon size or bar outline")
    Fill("own")
    assert(bench.CommitReview(assert(bench.ReviewImport(text))))
    Check(texts, "theirs", "ordinary import lost a text style")
end
do -- A reviewed import places group names like a direct one: the marker of a pre-6.0 profile comes and goes with the frames.
    local marker = "_msufLegacyNameAnchorToFrame"
    local function Side(legacy, width)
        local w = World(source)
        for _, root in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
            DB(w)[root][marker], DB(w)[root].width = legacy or nil, width
        end
        return w
    end
    for _, legacy in ipairs({ true, false }) do
        local text = Export(Side(legacy, 177))
        for _, keepPlaces in ipairs({ false, true }) do
            local w = Side(not legacy, 133)
            local bench = w.core.ProfileWorkbench
            local review = assert(bench.ReviewImport(text))
            if keepPlaces then bench.Preserve(review, "positions", true) end
            assert(bench.CommitReview(review))
            for _, root in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
                local conf = DB(w)[root]
                assert(conf.width == 177, root .. " did not take the reviewed width")
                assert((conf[marker] == true) == (legacy ~= keepPlaces), ("%s: reviewed %s names%s, marker %s"):format(root,
                    legacy and "old" or "new", keepPlaces and " with Keep positions" or "", tostring(conf[marker])))
            end
        end
    end
end
local function ImportJob(w, text, name, legacyRetail)
    local job = assert(w.core.HostAPI.Profiles_BeginImport(text, name, legacyRetail))
    local before = H.Literal(w.env.MSUF_GlobalDB)
    while job.completed < job.total - 1 do
        local done, ok, why = job:Step()
        assert(not done, tostring(ok) .. " " .. tostring(why))
        assert(H.Literal(w.env.MSUF_GlobalDB) == before, "preparation changed SavedVariables")
    end
    local done, ok, why = job:Step()
    assert(done and ok, why)
end
do -- An older string names no client, so its weapon reminders stay saved; previews show them only where they can appear.
    local sender, mine = World("Mainline"), World(source)
    local item = sender.core.MSUF_Auras3.MenuModel.CustomContainer("player", 1, true)
    item.enabled, item.spellIDs, item.placed.reminderEnabled = true, "1459", true
    item.reminderEnchantMainHand, item.reminderEnchantOffHand = true, true
    local sent = assert(API(sender).MSUF_TryDecodeCompactString(Export(sender)))
    sent.msuf6.auraClient = nil
    ImportJob(mine, API(sender).MSUF_EncodeCompactTableMSUF3(sent))
    local model = mine.core.MSUF_Auras3.MenuModel
    item = model.CustomContainer("player", 1, false)
    local function Preview()
        local values = {}
        for i, entry in ipairs(model.CustomContainerPreviewEntries("player", 1)) do values[i] = entry.value end
        return table.concat(values, " ")
    end
    local hands = (source == "Mainline" or source == "Forever") and "enchant:MAINHAND enchant:OFFHAND" or ""
    local shown = Preview()
    assert(shown == (hands == "" and "1459" or "1459 " .. hands), source .. " weapon reminder preview: " .. shown)
    assert(item.enabled and item.spellIDs == "1459" and item.placed.reminderEnabled == true
        and item.reminderEnchantMainHand == true and item.reminderEnchantOffHand == true,
        "untagged import or its preview lost saved weapon reminders")
    item.spellIDs = ""
    shown = Preview()
    assert(shown == hands, source .. " weapon-only reminder preview: " .. shown)
end
-- An inspector revert must survive a returning profile with a parked aura rule.
if source == "Mainline" then
    local home, away = World(source), World("Forever")
    local V, W, F = home.core.ProfileVariants, home.core.ProfileWorkbench, home.core.ProfileFields
    local model = home.core.MSUF_Auras3.MenuModel
    local path = { "auras3", "perUnit", "target", "layout", "buffGroupIconSize" }
    local name = "Target buff size"
    model.WriteNumber("target", "buffGroupIconSize", 31, 1, 128)
    assert(V.Replace(DB(home), { version = 1, entries = {
        { name = name, conditions = {}, enabled = true, patch = {} },
    } }))
    assert(V.BeginRecording(name))
    model.WriteNumber("target", "buffGroupIconSize", 47, 1, 128)
    assert(V.SaveRecording())
    ImportJob(away, Export(home), "Away")
    local returning = Export(away)
    local function revert(field, expected)
        for _, change in ipairs(assert(W.Changes())) do
            if F.Equal(change.path, field) then
                assert(change.source == name and change.effective == expected)
                return assert(W.Revert(change))
            end
        end
        error("missing inspector row for " .. field[#field])
    end
    revert(path, 47)
    assert(not V.Source(path) and model.ReadNumber("target", "buffGroupIconSize", 26, 1, 128) == 31)
    ImportJob(home, returning)
    assert(not V.Source(path) and model.ReadNumber("target", "buffGroupIconSize", 26, 1, 128) == 31,
        "returning profile revived the reverted target buff size")

    local width = DB(home).player.width + 10
    local function replace(patch)
        assert(V.Replace(DB(home), { version = 1, entries = {
            { name = name, conditions = {}, enabled = true, patch = patch },
        } }))
    end
    local other = { "player", "width" }
    replace({ { path = other, value = width } })
    revert(other, width)
    assert(DB(home)._msufAuraVariantsCleared, "unrelated revert forgot the explicit deletion")
    local sibling = { "auras3", "shared", "animateNewIcons" }
    replace({ { path = path, value = 47 }, { path = sibling, value = true } })
    revert(path, 47)
    assert(V.Source(sibling) == name and not DB(home)._msufAuraVariantsCleared,
        "partial revert discarded the remaining aura override")
end

-- Resetting a module also removes its overrides without going through the editor.
if source == "Mainline" then
    local home, away = World(source), World("Forever")
    local V, GF = home.core.ProfileVariants, home.core.GF
    GF.EnsureDB()
    local path = { "gf_party", "auras", "showTooltip" }
    local default = DB(home).gf_party.auras.showTooltip
    local rule = { name = "Party tooltip", enabled = true, conditions = {},
        patch = { { path = path, value = not default } } }
    assert(V.Replace(DB(home), { version = 1, entries = { rule } }))
    assert(V.Source(path) == rule.name)
    ImportJob(away, Export(home), "Away")
    local returning = Export(away)
    assert(GF.ResetAllToDefaults())
    assert(not V.Source(path) and DB(home).gf_party.auras.showTooltip == default)
    ImportJob(home, returning)
    assert(not V.Source(path) and DB(home).gf_party.auras.showTooltip == default,
        "returning profile revived the reset group tooltip")
end

local function Reload(w, client)
    w:FireEvent("PLAYER_LOGOUT")
    local saved = { MSUF_GlobalDB = w.env.MSUF_GlobalDB, MSUF_DB = w.env.MSUF_DB }
    return World(client, assert(loadstring("return " .. H.Literal(saved)))())
end

-- An imported spell can have multiple saved spellings, while its row only submits the decimal ID.
do
    local from, to = World(source), World(source)
    Configure(from)
    local list = DB(from).auras3.perUnit.target.blacklist
    list.buffs.spells = {
        ["spell:1459"] = true, ["#1459"] = true, ["01459"] = true, ["17"] = true,
        [18] = true, ["18"] = true, ["spell:18"] = true, ["#18"] = false,
    }
    list.buffs.rankFamilySpellIDs = {
        [1459] = false, ["1459"] = false, ["01459"] = true,
        [18] = true, ["18"] = true, ["018"] = true, ["17"] = true,
    }
    list.debuffs.spells["1459"] = true
    assert(API(to).MSUF_ImportIntoNewProfile("Aliases", Export(from)))
    local auras = to.core.MSUF_Auras3
    local model = auras.MenuModel
    local function Excluded()
        auras.InvalidateUnitRuntimeConfig("target")
        return auras.ResolveUnitFrameConfig("target").lanes.buff.candidateFilters.excludeSpellIDs
    end
    list = DB(to).auras3.perUnit.target.blacklist
    local ranks = list.buffs.rankFamilySpellIDs
    assert(ranks["01459"] and ranks[1459] == false and ranks["1459"] == false)
    assert(ranks[18] and ranks["18"] and ranks["018"] and ranks["17"])
    assert(model.BlacklistCount("target", "buff") == 3 and #model.BlacklistEntries("target", "buff") == 3)
    if source == "Mainline" then
        local before = Excluded()
        assert(before[1459] and before[18] and before[17])
    end
    assert(model.RemoveBlacklistSpell("target", "1459", "buff"), "could not remove imported spell tokens")
    assert(not model.RemoveBlacklistSpell("target", "1459", "buff"))
    assert(model.RemoveBlacklistSpell("target", "18", "buff"))
    assert(model.BlacklistCount("target", "buff") == 1, "mixed spell keys left a row behind")
    if source == "Mainline" then
        local after = Excluded()
        assert(not after[1459] and not after[18] and after[17], "removed spell still excluded")
    end
    local saved = list.buffs.spells
    assert(not saved[18] and not saved["18"] and not saved["spell:18"] and saved["#18"] == false)
    assert(not saved["spell:1459"] and not saved["#1459"] and not saved["01459"] and saved["17"])
    assert(list.debuffs.spells["1459"])
    local function CheckRankMarkers()
        local markers = list.buffs.rankFamilySpellIDs
        assert(markers["01459"] == nil and markers[1459] == false and markers["1459"] == false,
            "removal left a rank alias or erased a saved false")
        assert(markers[18] == nil and markers["18"] == nil and markers["018"] == nil and markers["17"] == true)
    end
    CheckRankMarkers()
    assert(model.AddBlacklistSpell("target", "1459", "buff") and list.buffs.spells["1459"] == true)
    CheckRankMarkers()

    if source == "Mainline" then
        -- The same ID can be stored as both a checked key and a runtime value.
        DB(from).auras3.perUnit.target.blacklist.buffs.spells = {
            ["1459"] = true, [1459] = 1459, ["#1459"] = false,
            ["18"] = true, [18] = { spellID = 18 }, ["17"] = true,
        }
        assert(API(to).MSUF_ImportIntoNewProfile("Mixed", Export(from)))
        local before = Excluded()
        assert(before[1459] and before[18] and before[17])
        local entries = model.BlacklistEntries("target", "buff")
        assert(#entries == 3)
        for _, row in ipairs(entries) do
            if row.value ~= "17" then assert(model.RemoveBlacklistSpell("target", row.value, "buff")) end
        end
        local after = Excluded()
        assert(not after[1459] and not after[18] and after[17], "removed row still excluded through a saved value")
        assert(API(to).MSUF_ImportIntoNewProfile("Removed", Export(to)))
        local reopened = model.BlacklistEntries("target", "buff")
        local active, remaining = Excluded(), List(to)
        assert(#reopened == 1 and reopened[1].value == "17" and active[17] and not active[1459] and not active[18])
        assert(remaining[1459] == nil and remaining[18] == nil and remaining["#1459"] == false)

        -- A colliding key can designate a different active spell.
        remaining["1459"], remaining[1459] = true, 17
        assert(model.RemoveBlacklistSpell("target", "1459", "buff"))
        assert(remaining[1459] == 17 and remaining["1459"] == nil and not model.RemoveBlacklistSpell("target", "1459", "buff"))
    end
end

-- The editor and the compiled native filter must agree on imported value lists.
if source == "Mainline" then
    local from, to = World(source), World(source)
    Configure(from)
    DB(from).auras3.perUnit.target.blacklist.buffs.spells = {
        1459, { spellID = 1459 }, { id = 17 }, { spellID = 1459, enabled = false },
        ["#1459"] = false, [1459] = 18,
    }
    assert(API(to).MSUF_ImportIntoNewProfile("Values", Export(from)))
    to = Reload(to, source)
    local model = to.core.MSUF_Auras3.MenuModel
    local function Excluded()
        local auras = to.core.MSUF_Auras3
        auras.InvalidateUnitRuntimeConfig("target")
        local filters = auras.ResolveUnitFrameConfig("target").lanes.buff.candidateFilters
        return filters and filters.excludeSpellIDs or {}
    end
    local before = Excluded()
    assert(before[1459] and before[17] and before[18] and not before[1])
    local entries, rows = model.BlacklistEntries("target", "buff"), {}
    assert(model.BlacklistCount("target", "buff") == 3 and #entries == 3, "missing imported blacklist rows")
    for _, row in ipairs(entries) do rows[row.value] = row.spellID end
    assert(rows["1459"] == 1459 and rows["17"] == 17 and rows["18"] == 18)
    assert(model.RemoveBlacklistSpell("target", "1459", "buff"))
    assert(not model.RemoveBlacklistSpell("target", "1459", "buff"))
    local saved = List(to)
    assert(saved[1] == nil and saved[2] == nil and saved[3].id == 17 and saved[1459] == 18)
    assert(saved[4].enabled == false and saved["#1459"] == false)
    local after = Excluded()
    assert(not after[1459] and after[17] and after[18] and model.BlacklistCount("target", "buff") == 2)
    assert(model.ClearBlacklistSpells("target", "buff") == 2 and not next(Excluded()))

    local function CheckReAdd(name, textValue, numericValue)
        DB(from).auras3.perUnit.target.blacklist.buffs.spells = {
            1459, ["1459"] = textValue, [1459] = numericValue, ["#1459"] = false,
        }
        assert(API(to).MSUF_ImportIntoNewProfile(name, Export(from)))
        local function Check(has1459)
            local ids, current = Excluded(), List(to)
            assert(ids[17] and (ids[1459] == true) == has1459, "editing 1459 lost another exclusion")
            local count = has1459 and 2 or 1
            local entries = model.BlacklistEntries("target", "buff")
            assert(model.BlacklistCount("target", "buff") == count and #entries == count)
            local visible = {}
            for _, row in ipairs(entries) do visible[row.value] = true end
            assert(visible["17"] and (visible["1459"] == true) == has1459)
            assert(current["#1459"] == false and H.Literal(current["1459"]) == H.Literal(textValue))
            if numericValue ~= nil then assert(H.Literal(current[1459]) == H.Literal(numericValue)) end
        end
        Check(true)
        assert(model.RemoveBlacklistSpell("target", "1459", "buff"))
        Check(false)
        assert(model.AddBlacklistSpell("target", "1459", "buff"))
        Check(true)
        assert(not model.AddBlacklistSpell("target", "1459", "buff"))
        assert(API(to).MSUF_ImportIntoNewProfile(name .. "Back", Export(to)))
        to = Reload(to, source)
        model = to.core.MSUF_Auras3.MenuModel
        Check(true)
    end
    CheckReAdd("Text", 17)
    CheckReAdd("Both", { spellID = 1459, enabled = false }, { id = 17 })
end

local sender = World(source)
local sourceSpell, localSpell, editedSpell = "299991", "299992", "299993"
Configure(sender, sourceSpell)
local blacklist = DB(sender).auras3.perUnit.target.blacklist
blacklist.buffs.spells[1459] = true
blacklist.buffs.rankFamilySpellIDs = true
blacklist.debuffs.spells = { [1459] = true, ["1459"] = true }
blacklist.debuffs.rankFamilySpellIDs = { [1459] = true, ["1459"] = true }
DB(sender).gf_party.auras.debuff.blacklist = { spells = { [" 774 "] = true } }
for lane, id in pairs({ buff = "1459", debuff = "__NoLongerKnown__" }) do
    DB(sender).gf_raid.auras[lane].blacklist = { spells = { [id] = true }, rankFamilySpellIDs = true }
    DB(sender).gf_mythicraid.auras[lane].blacklist = { spells = { [id] = true }, rankFamilySpellIDs = { [id] = true } }
end
DB(sender).auras3.shared.iconSize = 37
DB(sender).player.width = 239
DB(sender).gf_party.ciSlotTL = "custom"
DB(sender).gf_party.ciCustomTL = { spells = sourceSpell }
DB(sender).gf_party.auras.buff.blacklist = {
    spells = { ["1459"] = true, ["21562"] = true, ["774"] = true },
    rankFamilySpellIDs = {
        [1459] = true, ["21562"] = true, ["0774"] = true, [774] = false, ["774"] = false, ["#774"] = true,
        ["0139"] = true, [139] = false,
    },
}
local pairedRanks = DB(sender).gf_mythicraid.auras.buff.blacklist.rankFamilySpellIDs
pairedRanks["01459"], pairedRanks[1459] = true, false
local initial = Export(sender)
local decoded = assert(API(sender).MSUF_TryDecodeCompactString(initial))
assert(decoded.msuf6.auraClient == source, "missing full export client")
assert(decoded.auraClient == nil and decoded.payload[key] == nil, "legacy Wago projection changed")

for _, target in ipairs(clients) do
    if target == source then
        local same = World(target)
        assert(API(same).MSUF_ImportIntoNewProfile("Same", initial))
        assert(List(same)[sourceSpell] == true and DB(same)[key] == nil)

        local model = same.core.MSUF_Auras3.MenuModel
        do
            -- Remove the value emitted by the editor, not the original spelling in the profile.
            local saved = DB(same).gf_party.auras.debuff.blacklist.spells
            local rows = model.GroupBlacklistEntries("party", "debuff")
            assert(saved[" 774 "] and #rows == 1 and rows[1].value == "774")
            assert(model.RemoveGroupBlacklistSpell("party", "debuff", rows[1].value), "cannot remove padded group spell")
            assert(not next(saved) and model.GroupBlacklistCount("party", "debuff") == 0)
            saved[" __NoLongerKnown__ "], saved.__NoLongerKnown__ = true, false
            rows = model.GroupBlacklistEntries("party", "debuff")
            assert(#rows == 1 and rows[1].value == " __NoLongerKnown__ ")
            assert(model.RemoveGroupBlacklistSpell("party", "debuff", rows[1].value))
            assert(saved[" __NoLongerKnown__ "] == nil and saved.__NoLongerKnown__ == false)

            local raid = DB(same).gf_raid.auras.buff.blacklist.spells
            local mythic = DB(same).gf_mythicraid.auras.buff.blacklist.spells
            raid[17], raid[" 17 "], raid["#17"] = true, true, false
            mythic[" 17 "], mythic["17"] = true, false
            local revision = same.core.GF.GetCompiledSpecRevision
            local r, m = revision("raid"), revision("mythicraid")
            assert(model.GroupBlacklistCount("raid", "buff") == 2)
            assert(model.RemoveGroupBlacklistSpell("raid", "buff", "17"))
            assert(raid[17] == nil and raid[" 17 "] == nil and raid["#17"] == false and raid["1459"])
            assert(mythic[" 17 "] == nil and mythic["17"] == false and mythic["1459"])
            assert(revision("raid") ~= r and revision("mythicraid") ~= m)
            r, m = revision("raid"), revision("mythicraid")
            assert(not model.RemoveGroupBlacklistSpell("raid", "buff", "17"))
            assert(revision("raid") == r and revision("mythicraid") == m)
        end
        -- A manual re-add must not inherit the imported preset's rank matching.
        local party = DB(same).gf_party.auras.buff.blacklist
        local family = party.rankFamilySpellIDs
        assert(party.spells["1459"] and family[1459] and not family["1459"])
        assert(model.RemoveGroupBlacklistSpell("party", "buff", "1459"))
        assert(model.AddGroupBlacklistSpell("party", "buff", "1459"))
        assert(party.spells["1459"] and not family[1459] and not family["1459"], "manual ID kept preset matching")
        if same.core.Client.IsClassic then
            assert(model.AddGroupBlacklistSpell("party", "buff", "1459", true) and family["1459"])
            family[1459] = true
            assert(model.RemoveGroupBlacklistSpell("party", "buff", 1459))
            assert(not family[1459] and not family["1459"], "duplicate rank marker survived")
        end
        assert(party.spells["774"] and family["0774"] == true and family[774] == false and family["774"] == false)
        assert(not model.AddGroupBlacklistSpell("party", "buff", "774") and family["0774"] == true)
        assert(model.RemoveGroupBlacklistSpell("party", "buff", "774"))
        assert(family["0774"] == nil, "padded rank marker survived removal")
        assert(family[774] == false and family["774"] == false and family["#774"] == true, "unrelated or disabled marker lost")
        assert(model.AddGroupBlacklistSpell("party", "buff", "774"))
        assert(party.spells["774"] and family["0774"] == nil and family[774] == false and family["774"] == false)
        if same.core.Client.IsClassic then
            assert(model.AddGroupBlacklistSpell("party", "buff", "774", true))
            assert(family["774"] == true and family[774] == false, "preset did not restore rank matching")
        end
        assert(party.spells["21562"] and family["21562"], "removal changed another preset")
        assert(not model.AddGroupBlacklistSpell("party", "buff", "21562") and family["21562"] == true)
        assert(model.RemoveGroupBlacklistSpell("party", "buff", "21562"))
        assert(model.RemoveGroupBlacklistSpell("party", "buff", "774"))
        assert(not party.spells["139"] and family["0139"] == true and family[139] == false)
        assert(model.AddGroupBlacklistSpell("party", "buff", "139"))
        assert(party.spells["139"] and family["0139"] == nil and family[139] == false, "manual add inherited an orphan rank")
        if same.core.Client.IsClassic then
            assert(not same.core.MSUF_Auras3.ClassicFeatures.ActiveRankFamilyNames(party))
            assert(model.AddGroupBlacklistSpell("party", "buff", "139", true) and family["139"] == true)
            assert(not model.AddGroupBlacklistSpell("party", "buff", "139") and family["139"] == true)
        end

        local lists = DB(same).auras3.perUnit.target.blacklist
        local buffs, debuffs = lists.buffs.spells, lists.debuffs.spells
        assert(buffs[1459] and not buffs["1459"] and debuffs[1459] and debuffs["1459"])
        local ranks = lists.debuffs.rankFamilySpellIDs
        assert(ranks[1459] and ranks["1459"])
        assert(lists.buffs.rankFamilySpellIDs == true, "import changed the foreign rank value")
        -- One spell under both key types is one row, and a numeric key counts as listed for a new entry.
        assert(model.BlacklistCount("target", "debuff") == 1 and #model.BlacklistEntries("target", "debuff") == 1,
            "the blocklist shows one imported spell " .. #model.BlacklistEntries("target", "debuff") .. " times")
        local listed = model.BlacklistCount("target", "buff")
        assert(not model.AddBlacklistSpell("target", "1459", "buff") and buffs["1459"] == nil, "a listed numeric spell was added again")
        assert(listed == 2 and model.BlacklistCount("target", "buff") == listed and #model.BlacklistEntries("target", "buff") == listed,
            "the blocklist count changed without a new spell")
        assert(model.RemoveBlacklistSpell("target", "1459", "buff"), "could not remove imported numeric spell key")
        assert(lists.buffs.rankFamilySpellIDs == true, "removal changed the foreign rank value")
        assert(buffs[1459] == nil and buffs[sourceSpell] and debuffs[1459] and debuffs["1459"])
        assert(not model.RemoveBlacklistSpell("target", 1459, "buff"))
        assert(model.RemoveBlacklistSpell("target", 1459, "debuff"))
        assert(not next(debuffs) and not next(ranks), "duplicate spell or rank marker survived")

        -- Foreign rank metadata must not interrupt a paired removal, even for an unresolved row.
        local revision = same.core.GF.GetCompiledSpecRevision
        for _, lane in ipairs({ "buff", "debuff" }) do
            local raid = DB(same).gf_raid.auras[lane].blacklist
            local mythic = DB(same).gf_mythicraid.auras[lane].blacklist
            local id = model.GroupBlacklistEntries("raid", lane)[1].value
            assert(raid.spells[id] and raid.rankFamilySpellIDs == true and mythic.spells[id] and mythic.rankFamilySpellIDs[id])
            local markers = mythic.rankFamilySpellIDs
            if lane == "buff" then assert(markers["01459"] == true and markers[1459] == false) end
            local beforeRaid, beforeMythic = revision("raid"), revision("mythicraid")
            assert(model.RemoveGroupBlacklistSpell("raid", lane, id))
            assert(raid.spells[id] == nil and raid.rankFamilySpellIDs == true)
            assert(mythic.spells[id] == nil and mythic.rankFamilySpellIDs[id] == nil)
            assert(revision("raid") ~= beforeRaid and revision("mythicraid") ~= beforeMythic)
            assert(not model.RemoveGroupBlacklistSpell("raid", lane, id))
            if lane == "buff" then
                assert(model.AddGroupBlacklistSpell("raid", lane, id))
                assert(raid.spells[id] and raid.rankFamilySpellIDs == true and mythic.spells[id])
                assert(markers["01459"] == nil and markers[1459] == false and markers[id] == nil)
                -- Only Raid has the spell, but its paired list still has the preset marker.
                mythic.spells[id], markers["01459"] = nil, true
                assert(model.RemoveGroupBlacklistSpell("raid", lane, id))
                assert(not raid.spells[id] and not mythic.spells[id])
                assert(model.AddGroupBlacklistSpell("raid", lane, id))
                assert(raid.spells[id] and mythic.spells[id] and raid.rankFamilySpellIDs == true)
                assert(markers["01459"] == nil and markers[1459] == false, "paired manual add inherited an orphan rank")
                if same.core.Client.IsClassic then
                    assert(not same.core.MSUF_Auras3.ClassicFeatures.ActiveRankFamilyNames(mythic))
                end
                raid.spells[id], markers["01459"] = nil, true
                assert(model.AddGroupBlacklistSpell("raid", lane, id))
                assert(raid.spells[id] and mythic.spells[id] and markers["01459"] == true, "paired duplicate lost its preset")
            else
                mythic.spells[id], markers[id] = true, false
                assert(model.RemoveGroupBlacklistSpell("raid", lane, id))
                assert(mythic.spells[id] == nil and markers[id] == false, "disabled raw marker lost")
            end
        end

        -- A temporary root switch must not turn a missing lane override into a saved opt-in.
        local variants, db = same.core.ProfileVariants, DB(same)
        local auras = db.gf_party.auras
        auras.renderer, auras.showTooltip = "CUSTOM", false
        auras.buff.showTooltip, auras.debuff.showTooltip, auras.externals.showTooltip = nil, false, true
        db.profileVariants = { version = 1, entries = { {
            name = "Tooltips", conditions = { specs = { ["62"] = true } },
            patch = { { path = { "gf_party", "auras", "showTooltip" }, value = true } },
        } } }
        local function CheckInheritance(group, rootEnabled)
            assert(group.showTooltip == rootEnabled and group.buff.showTooltip == nil,
                "a temporary group tooltip override replaced inheritance")
            assert(group.debuff.showTooltip == false and group.externals.showTooltip == true, "explicit lane tooltip changed")
        end
        assert(variants.Resolve(db, { spec = 62 }))
        same.core.GF.InvalidateConfCache()
        same.core.GF.EnsureDB()
        CheckInheritance(auras, true)
        local activeExport = Export(same)
        variants.Resolve(db, { spec = 63 })
        CheckInheritance(auras, false)
        ImportJob(same, activeExport)
        db = DB(same)
        CheckInheritance(db.gf_party.auras, false)
        assert(variants.Resolve(db, { spec = 62 }))
        CheckInheritance(db.gf_party.auras, true)
        variants.Resolve(db, { spec = 63 })
        CheckInheritance(db.gf_party.auras, false)
    else
        local sync, fast = World(target), World(target)
        for _, w in ipairs({ sync, fast }) do
            Configure(w, localSpell)
            DB(w).player.width = 217
        end
        assert(API(sync).MSUF_ImportFromString(initial))
        ImportJob(fast, initial)
        assert(H.Literal(DB(sync)) == H.Literal(DB(fast)), "fast and synchronous differ for " .. target)
        assert(List(fast)[localSpell] == true and not List(fast)[sourceSpell], "local rules were replaced")
        assert(DB(fast).player.width == 239, "aura projection changed frame transfer")
        Configure(fast, editedSpell)
        fast = Reload(fast, target)
        assert(List(fast)[editedSpell] == true and not List(fast)[sourceSpell])
        local returnText = Export(fast)
        local recovered = World(source)
        ImportJob(recovered, returnText, "Recovered")
        assert(List(recovered)[sourceSpell] == true and not List(recovered)[editedSpell], "source rules lost on return")
        assert(DB(recovered).auras3.shared.iconSize == 37, "source visual setting lost")
        assert(DB(recovered).gf_party.ciCustomTL.spells == sourceSpell, "group corner spell lost")
        local returned = World(target)
        ImportJob(returned, Export(recovered), "Returned")
        assert(List(returned)[editedSpell] == true and not List(returned)[sourceSpell], "target rules lost on second return")
    end
end

local other = source == "Mainline" and "Forever" or "Mainline"
local empty = World(other)
ImportJob(empty, initial, "New client")
assert(not List(empty)[sourceSpell], "fresh target compiled foreign rules")
assert(DB(empty).auras3.shared.iconSize == 37, "portable style was lost")
Configure(empty, nil)
local returning = World(source)
ImportJob(returning, Export(empty), "Returned source")
assert(List(returning)[sourceSpell] == true, "original aura rules did not return")
local freshActive = World(source)
ImportJob(freshActive, Export(empty))
assert(List(freshActive)[sourceSpell] == true, "existing factory profile masked a recovered client section")
local explicitEmpty = World(other)
Configure(explicitEmpty, localSpell)
ImportJob(explicitEmpty, Export(returning), "Explicitly cleared")
assert(next(List(explicitEmpty)) == nil, "explicit empty list was not restored")

-- A carried copy can lag behind the receiving profile. Both clients keep
-- editing their own rules, while the latest sender still chooses the layout.
if source == "Mainline" or source == "Forever" then
    local home, away = World(source), World(other)
    local function Edit(w, id, onlyOthers, size)
        local model, db = w.core.MSUF_Auras3.MenuModel, DB(w)
        Configure(w, tostring(id))
        model.WriteFilter("target", "buff", "nonPlayer", onlyOthers)
        model.CustomContainer("player", 1, true).enabled = true
        assert(model.AddCustomContainerSpell("player", 1, id, true))
        db.gf_party.ciSlotTL, db.gf_party.ciCustomTL = "custom", { spells = tostring(id) }
        db.gf_party.auras.buff.blacklist.spells = { [tostring(id)] = true }
        db.auras3.shared.iconSize, db.gf_party.auras.buff.x = size, size - 5
    end
    local function Check(w, id, spells, onlyOthers, step)
        local db, model = DB(w), w.core.MSUF_Auras3.MenuModel
        local group = db.gf_party
        assert(List(w)[tostring(id)] and group.ciCustomTL and group.ciCustomTL.spells == tostring(id)
            and group.auras.buff.blacklist.spells[tostring(id)], step .. ": lost unit or group spells")
        local item = model.CustomContainer("player", 1, false)
        assert(item and item.enabled and item.spellIDs == spells, step .. ": lost custom container edits")
        assert(model.ReadFilter("target", "buff", "nonPlayer", false) == onlyOthers, step .. ": lost filter edits")
        assert(db.auras3.shared.iconSize == 37 and group.auras.buff.x == 32, step .. ": lost incoming layout")
    end
    Edit(home, 774, false, 25)
    ImportJob(away, Export(home), "Away")
    Edit(away, 139, true, 37)
    away = Reload(away, other)
    local returningText = Export(away)
    Edit(home, 1459, true, 28)
    local api = API(home)
    assert(api.MSUF_CopyProfile(home.env.MSUF_ActiveProfile, "Named"))
    assert(api.MSUF_ImportExternal(returningText, "Named"))
    ImportJob(home, returningText)
    Check(home, 1459, "774, 1459", true, "active return")
    assert(api.MSUF_SwitchProfile("Named"))
    Check(home, 1459, "774, 1459", true, "named return")
    ImportJob(away, Export(home), "Recovered")
    Check(away, 139, "139", true, "second return")
    ImportJob(home, returningText, "New")
    Check(home, 774, "774", false, "new profile")
    assert(api.MSUF_CreateProfile("Layout") and api.MSUF_SwitchProfile("Layout"))
    DB(home).auras3.shared.iconSize, DB(home).gf_party.auras.buff.x = 29, 24
    ImportJob(home, returningText)
    Check(home, 774, "774", false, "layout-only profile")
    assert(api.MSUF_CreateProfile("Cleared") and api.MSUF_SwitchProfile("Cleared"))
    Configure(home, nil)
    assert(api.MSUF_ImportExternal(returningText, "Cleared"))
    assert(next(List(home)) == nil, "a carried blacklist undid a local clear")
end

-- A first foreign import uses the portable aura baseline. Later returns can
-- populate its untouched rules. A reset belongs to the current client only.
if source == "Mainline" or source == "Forever" then
    local home, away = World(source), World(other)
    local api, missing = API(home), {}
    local function Check(ok, field)
        if not ok then missing[#missing + 1] = field end
    end
    local tracked = {
        trackedAnchor = "BOTTOMRIGHT", trackedX = 46, trackedY = -17, trackedMax = 6, trackedSize = 23,
        trackedIconScale = 115, trackedSpacing = 6, trackedPerRow = 3, trackedGrowth = "LEFTUP", trackedLayer = 5,
        trackedStrata = "HIGH", trackedShowTooltip = false, trackedShowCooldownSwipe = true,
        trackedCooldownSwipeReverse = true, trackedSortMethod = "NAME", trackedSortReverse = true,
        trackedShowDurationBar = true, trackedDurationBarHeight = 7, trackedDurationBarDisplay = "OVERLAY",
        trackedDurationBarPosition = "TOP", trackedDurationBarDirection = "ELAPSED", trackedShowCooldown = false,
        trackedShowStacks = true, trackedCooldownSize = 16, trackedCooldownAnchor = "TOP", trackedCooldownX = 4,
        trackedCooldownY = 3, trackedCooldownDecimalSeconds = 6, trackedStackSize = 15, trackedStackAnchor = "LEFT",
        trackedStackX = 2, trackedStackY = 1,
    }
    local private = { showDispelType = true, showDuration = true, durationAnchor = "TOP", durationOffsetX = 9, durationOffsetY = 7 }
    Configure(home, "774")
    local first = Export(away)
    ImportJob(away, Export(home), "Bridge")
    Configure(away, "139")
    local group = DB(away).gf_party
    for k, v in pairs(tracked) do group.auras.buff[k] = v end
    for k, v in pairs(private) do group.privateAuras[k] = v end
    group.auras.buff.trackedOnlyOwn = false
    group.ciSlotTL, group.ciCustomTL = "custom", { spells = "139" }
    local back = Export(away)
    ImportJob(home, first, "First foreign")
    assert(not List(home)["774"] and not List(home)["139"], "a fresh transfer activated foreign spells")
    ImportJob(home, back)
    Check(List(home)["774"] and not List(home)["139"], "untouched portable baseline masked returning spells")
    local received = DB(home).gf_party
    for k, v in pairs(tracked) do Check(received.auras.buff[k] == v, k) end
    for k, v in pairs(private) do Check(received.privateAuras[k] == v, k) end
    Check(received.auras.buff.trackedOnlyOwn ~= false and not (received.ciCustomTL and received.ciCustomTL.spells == "139"),
        "foreign spell selectors became active")
    local kept = H.Literal(DB(home)[key].clients[other])
    local packed = { profiles = { Packed = C.Copy(DB(home)) } }
    assert(home.core.DefaultsSchema.Persist(packed))
    local stored = packed.profiles.Packed
    assert(home.core.DefaultsSchema.HasCurrentSparseProfile(stored), "inactive reset fixture was not packed")
    home.env.MSUF_GlobalDB.profiles.Packed = stored
    stored[key].clients.Vanilla = { player = { width = 222 } }
    stored[key].clients[source] = { auras3 = {} }
    assert(api.MSUF_ResetProfile("Packed"))
    local reset = home.core.ProfileNormalize.ResolveStoredProfile(home.env.MSUF_GlobalDB.profiles.Packed)
    local carried = reset[key] and reset[key].clients
    Check(carried and carried[other] and H.Literal(carried[other]) == kept and not carried.Vanilla and not carried[source],
        "packed reset lost or accepted invalid sections")
    assert(api.MSUF_ResetProfile("First foreign"))
    carried = DB(home)[key] and DB(home)[key].clients
    Check(carried and carried[other] and H.Literal(carried[other]) == kept and not List(home)["774"],
        "active reset did not separate local and dormant rules")
    ImportJob(away, Export(home), "Recovered after reset")
    Check(List(away)["139"], "the intermediate client's edits did not return after reset")
    assert(#missing == 0, "aura transfer: " .. table.concat(missing, ", "))
end

-- "Selected unit frames" includes each frame's auras, so the frame's own custom aura containers travel with it.
do
    local friend, mine = returning, freshActive
    local function Container(w, unit, index, spell)
        local model = w.core.MSUF_Auras3.MenuModel
        local container = model.CustomContainer(unit, index, true)
        if spell then
            container.enabled = true
            assert(model.AddCustomContainerSpell(unit, index, spell, true))
        end
        return H.Literal(container)
    end
    local function Lane(w, unit, name)
        w.core.MSUF_Auras3.InvalidateUnitRuntimeConfig(unit)
        local lane = w.core.MSUF_Auras3.ResolveUnitFrameConfig(unit).lanes[name]
        return lane ~= nil and lane.enabled ~= false
    end
    local sent = Container(friend, "player", 1, 774)
    Container(mine, "player", 2, 48438)
    local ownTarget = Container(mine, "target", 1, 139)
    assert(Lane(friend, "player", "custom1") and Lane(mine, "player", "custom2"), "the frames never showed their containers")
    local text = assert(API(friend).MSUF_ExportSelectionToString("unitselection", { player = true }))
    ImportJob(mine, text)
    assert(Container(mine, "player", 1) == sent and Lane(mine, "player", "custom1"),
        "an exported player frame arrived without its custom aura container")
    assert(not Lane(mine, "player", "custom2"), "the replaced player frame still shows a container of the old one")
    assert(Container(mine, "target", 1) == ownTarget and Lane(mine, "target", "custom1"),
        "importing the player frame changed the containers of the target frame")

    -- A string from a version without containers says nothing about them; one for a frame it does not hold is refused.
    local older = assert(API(mine).MSUF_TryDecodeCompactString(text))
    older.payload.auras3.customContainers, older.payload.auras3.customDisplays = nil, nil
    ImportJob(mine, API(mine).MSUF_EncodeCompactTable(older))
    assert(Container(mine, "player", 1) == sent, "an older string removed the player frame's own containers")
    older.payload.auras3.customContainers = { perUnit = { target = { items = {} } } }
    local before = H.Literal(mine.env.MSUF_GlobalDB)
    assert(not API(mine).MSUF_ImportFromString(API(mine).MSUF_EncodeCompactTable(older)),
        "containers of a frame that is not in the string were accepted")
    assert(H.Literal(mine.env.MSUF_GlobalDB) == before, "a refused import changed stored data")

    -- A frame that has none takes the replaced frame's away and leaves no empty record.
    ImportJob(mine, assert(API(friend).MSUF_ExportSelectionToString("unitselection", { target = true })))
    assert(DB(mine).auras3.customContainers.perUnit.target == nil and not Lane(mine, "target", "custom1"),
        "a target frame without custom aura containers left the one of the replaced frame, or an empty record")
end

-- What a frame's Castbar page sets for that frame alone travels with it, beside the payload: released importers refuse a string
-- whose payload holds such a key.
do
    local friend, mine = returning, freshActive
    local sent = { showGCDBar = true, gcdBarWidth = 177, castbarGCDLayer = 30, castbarFocusKickLayer = 24, castbarTimers = { theirs = { enabled = true } }, enableFocusKickIcon = true,
        focusKickIconWidth = 44, kickReadyShowFocus = true, kickReadyShowTarget = true, kickReadyStyle = "theirs" }
    local own = { showGCDBar = false, gcdBarWidth = 88, castbarGCDLayer = 1, castbarFocusKickLayer = -1, castbarTimers = { ours = { enabled = false } }, enableFocusKickIcon = false,
        focusKickIconWidth = 22, kickReadyShowFocus = false, kickReadyShowTarget = false, kickReadyStyle = "ours" }
    local OWNER = { showGCDBar = "player", gcdBarWidth = "player", castbarGCDLayer = "player", castbarFocusKickLayer = "focus", castbarTimers = "player", enableFocusKickIcon = "focus",
        focusKickIconWidth = "focus", kickReadyShowFocus = "focus", kickReadyShowTarget = "target" }
    local function Set(w, values) for key, value in pairs(values) do DB(w).general[key] = value end end
    local function Expect(unit, step)
        for key in pairs(own) do
            local want = OWNER[key] and OWNER[key] == unit and sent[key] or own[key]
            assert(H.Literal(DB(mine).general[key]) == H.Literal(want), ("%s: %s is %s"):format(step, key, H.Literal(DB(mine).general[key])))
        end
    end
    Set(friend, sent)
    for _, unit in ipairs({ "player", "target", "focus" }) do
        if friend.core.Client.SupportsUnit(unit) then
            local text = assert(API(friend).MSUF_ExportSelectionToString("unitselection", { [unit] = true }))
            local string = assert(API(mine).MSUF_TryDecodeCompactString(text))
            for key in pairs(OWNER) do assert(string.payload.general[key] == nil, key .. " is in the payload") end
            Set(mine, own)
            ImportJob(mine, text)
            Expect(unit, "import of " .. unit)
            -- A string without them, and one with a key of a frame it does not hold, leave the receiver's own.
            Set(mine, own)
            string.frameGeneral = nil
            ImportJob(mine, API(mine).MSUF_EncodeCompactTable(string))
            Expect(nil, "older string of " .. unit)
            string.frameGeneral = API(friend).MSUF_TryDecodeCompactString(text).frameGeneral
            for key, owner in pairs(OWNER) do if owner ~= unit then string.frameGeneral[key] = sent[key] end end
            ImportJob(mine, API(mine).MSUF_EncodeCompactTable(string))
            Expect(unit, "foreign keys in a string of " .. unit)
        end
    end
end

-- The Boss and Pet settings in the general table travel the same way, in a block of their own: one a sender never set clears the
-- receiver's, and a string from before that block (it has frameGeneral alone) leaves the receiver's.
do
    local friend, mine = returning, freshActive
    local OWNER = { bossTargetHighlightEnabled = "boss", bossTargetOutlineMode = "boss", bossTargetHighlightStyle = "boss",
        bossTargetHighlightColor = "boss", petFrameUsePlayerClassColor = "pet", petFrameColorR = "shared" }
    local off = { bossTargetHighlightEnabled = false, bossTargetOutlineMode = 0, bossTargetHighlightColor = { .2, .4, .6 } }
    local on = { bossTargetHighlightEnabled = true, bossTargetOutlineMode = 1, bossTargetHighlightStyle = "DIAMOND",
        bossTargetHighlightColor = { .7, .1, .3 }, petFrameUsePlayerClassColor = true, petFrameColorR = .25 }
    local function Set(w, values) for key in pairs(OWNER) do DB(w).general[key] = C.Copy(values[key]) end end
    local function Shown(value) return value == nil and "nil" or H.Literal(value) end
    for _, pair in ipairs({ { off, on }, { on, off } }) do
        local sent, own = pair[1], pair[2]
        local function Import(string, unit, step)
            Set(mine, own)
            ImportJob(mine, API(mine).MSUF_EncodeCompactTable(string))
            for key, owner in pairs(OWNER) do
                local want = own[key]
                if owner == unit then want = sent[key] end
                assert(Shown(DB(mine).general[key]) == Shown(want), ("%s: %s is %s"):format(step, key, Shown(DB(mine).general[key])))
            end
        end
        Set(friend, sent)
        for _, unit in ipairs({ "pet", "boss", "player" }) do
            if friend.core.Client.SupportsUnit(unit) then
                local text = assert(API(friend).MSUF_ExportSelectionToString("unitselection", { [unit] = true }))
                local string = assert(API(mine).MSUF_TryDecodeCompactString(text))
                for key in pairs(OWNER) do assert(string.payload.general[key] == nil, key .. " is in the payload") end
                Import(string, unit, "import of " .. unit)
                for key, owner in pairs(OWNER) do if owner ~= unit then string.framePage[key] = C.Copy(sent[key]) end end
                Import(string, unit, "foreign keys in a string of " .. unit)
                assert(string.frameGeneral, "no frameGeneral")
                string.framePage = nil
                Import(string, nil, "older string of " .. unit)
            end
        end
    end
end

DB(sender).profileVariants = { version = 1, entries = { {
    name = "Aura rule", enabled = false, conditions = {},
    patch = { { path = { "auras3", "shared", "iconSize" }, value = 49 } },
} } }
DB(sender).profileVariants.entries[1].patch[2] = { path = { "player", "width" }, value = 245 }
local withVariant = Export(sender)
local variantTarget = World(other)
assert(API(variantTarget).MSUF_ImportFromString(withVariant))
local targetEntries = DB(variantTarget).profileVariants.entries
assert(#targetEntries == 1 and #targetEntries[1].patch == 1 and targetEntries[1].patch[1].path[1] == "player",
    "foreign aura field stayed active or regular field was lost")
targetEntries[1].enabled = true
targetEntries[2] = {
    name = "New frame variant", enabled = false, conditions = {},
    patch = { { path = { "target", "width" }, value = 123 } },
}
local variantBack = World(source)
ImportJob(variantBack, Export(variantTarget), "Aura variants")
local returnedEntries = DB(variantBack).profileVariants.entries
assert(#returnedEntries == 2 and #returnedEntries[1].patch == 2 and returnedEntries[1].patch[1].value == 49,
    "source aura variant was lost")
assert(returnedEntries[1].enabled == true, "a variant's target-side enable change was lost")
assert(returnedEntries[2].name == "New frame variant", "restoring aura data discarded an unrelated variant")
-- A carried variant must honor "Import profile variants" on the intermediate
-- client, including when the same local section already carries a different variant.
if source == "Mainline" then
    local receiving = World("Vanilla")
    local incoming = Export(variantTarget)
    API(receiving).MSUF_Profiles_SetImportVariants(false)
    ImportJob(receiving, incoming, "Exclude variants")
    local round = World(source)
    assert(API(round).MSUF_ImportIntoNewProfile("Excluded", Export(receiving)))
    assert(not DB(round).profileVariants or #DB(round).profileVariants.entries == 0,
        "a carried variant excluded on import returned on its original client")

    API(receiving).MSUF_Profiles_SetImportVariants(true)
    ImportJob(receiving, incoming, "Include first")
    local kept = DB(receiving)[key].clients[source].profileVariants
    kept.entries[1].name = "Kept local rule"
    API(receiving).MSUF_Profiles_SetImportVariants(false)
    ImportJob(receiving, withVariant)
    assert(H.Literal(DB(receiving)[key].clients[source].profileVariants) == H.Literal(kept),
        "import with variants excluded replaced an existing dormant variant")
end
-- The transfer switches are for texts that leave the account. A copy on it (the last argument of both calls) keeps its
-- variants and never brings Blizzard's own layout; a restore point keeps its variants, too.
do
    local w = World(source)
    local function Entries() return DB(w).profileVariants and #DB(w).profileVariants.entries or 0 end
    DB(w).profileVariants = { version = 1, entries = { { name = "Healer", conditions = { specs = { ["62"] = true } },
        patch = { { path = { "player", "width" }, value = 300 } } } } }
    DB(w).general.blizzardEditModeSnapshot = { layoutName = "Own" }
    local owner, api = w.env.MSUF_ActiveProfile, API(w)
    api.MSUF_Profiles_SetExportBlizzardEditMode(true)
    for index, case in ipairs({ { true, true }, { false, true }, { true, false }, { false, false } }) do
        api.MSUF_Profiles_SetExportVariants(case[1])
        api.MSUF_Profiles_SetImportVariants(case[2])
        local text = assert(api.MSUF_ExportSelectionToString("all", nil, true))
        local full = assert(api.MSUF_TryDecodeCompactString(text))
        assert((full.msuf6 or full).payload.general.blizzardEditModeSnapshot == nil, "a copy brought Blizzard's own layout")
        assert(api.MSUF_ImportIntoNewProfile("Copy " .. index, text, nil, true))
        assert(Entries() == 1, "a copy lost its variants with the switches at case " .. index)
        api.MSUF_SwitchProfile(owner)
        assert(api.MSUF_ImportIntoNewProfile("Text " .. index, Export(w)))
        assert(Entries() == (case[1] and case[2] and 1 or 0), "an ordinary text ignored the switches at case " .. index)
        api.MSUF_SwitchProfile(owner)
        assert(Entries() == 1, "the source lost its variants")
        local point = assert(w.core.ProfileImportReview.PrepareSnapshot(DB(w)))
        assert(#point.profileVariants.entries == 1, "a restore point lost its variants at case " .. index)
    end
end
targetEntries[1].conditions = { context = "party" }
local unchanged = H.Literal(variantBack.env.MSUF_GlobalDB)
assert(not API(variantBack).MSUF_ImportIntoNewProfile("Conflict", Export(variantTarget)), "ambiguous variant merge succeeded")
assert(H.Literal(variantBack.env.MSUF_GlobalDB) == unchanged, "variant conflict changed stored profiles")

-- Auras waiting on the other client survive its edits and re-export. An
-- active profile can also have newer edits than its own waiting copy.
if source == "Mainline" or source == "Forever" then
    local home, middle = World(source), World(other)
    local function Rules(spell, width)
        return { version = 1, entries = {
            { name = "Aura only", enabled = false, conditions = { context = "raid" }, hotkey = 3,
                patch = { { path = { "auras3", "perUnit", "target", "blacklist", "buffs", "spells", spell }, value = true } } },
            { name = "Mixed", enabled = false, conditions = { context = "party" },
                patch = { { path = { "gf_party", "ciCustomTL", "spells" }, value = spell },
                    { path = { "player", "width" }, value = width } } },
        } }
    end
    local function Check(schema, spell, width)
        local entries = assert(schema.entries)
        local aura, mixed = entries[1], entries[2]
        assert(#entries == 2 and aura.name == "Aura only" and aura.hotkey == 3 and aura.conditions.context == "raid"
            and aura.enabled == false and #aura.patch == 1 and aura.patch[1].path[7] == spell,
            "wrong aura-only variant on " .. source .. " round trip, expected " .. spell)
        local corner, frame
        for _, field in ipairs(mixed.patch) do
            if field.path[1] == "player" then frame = field.value else corner = field.value end
        end
        assert(mixed.name == "Mixed" and corner == spell and frame == width, "mixed variant lost a client rule or frame edit")
        if not width then assert(aura.auraOrder == 1 and mixed.auraOrder == 2, "waiting variants lost their slots") end
    end
    DB(home).profileVariants = Rules(sourceSpell, 221)
    ImportJob(middle, Export(home), "First visit")
    Check(DB(middle)[key].clients[source].profileVariants, sourceSpell)
    local live = DB(middle).profileVariants.entries
    assert(#live == 1 and live[1].name == "Mixed" and #live[1].patch == 1, "foreign aura override was activated")
    DB(middle).profileVariants = Rules(editedSpell, 249)
    middle = Reload(middle, other)
    local returningText = Export(middle)
    DB(home).profileVariants = Rules(localSpell, 227)
    ImportJob(home, returningText)
    Check(DB(home).profileVariants, localSpell, 249)
    Check(DB(home)[key].clients[other].profileVariants, editedSpell)
    ImportJob(middle, Export(home), "Second visit")
    Check(DB(middle).profileVariants, editedSpell, 249)
    Check(DB(middle)[key].clients[source].profileVariants, localSpell)
    ImportJob(home, returningText, "New home")
    Check(DB(home).profileVariants, sourceSpell, 249)
    -- Local changes to base rules say nothing about the waiting variants.
    local plain = World(source)
    Configure(plain, localSpell)
    ImportJob(plain, returningText)
    Check(DB(plain).profileVariants, sourceSpell, 249)
    -- The waiting aura-only variant's shortcut was free while away. A new
    -- frame variant can own it now without either rule being discarded.
    local entries = DB(middle).profileVariants.entries
    table.remove(entries, 1)
    entries[2] = { name = "New shortcut", enabled = false, hotkey = 3, conditions = {},
        patch = { { path = { "target", "width" }, value = 256 } } }
    ImportJob(home, Export(middle), "Returned shortcut")
    local restored = DB(home).profileVariants.entries
    assert(#restored == 3 and restored[1].name == "Aura only" and restored[1].hotkey == nil
        and restored[1].conditions.manual == true and restored[1].patch[1].path[7] == localSpell
        and restored[3].name == "New shortcut" and restored[3].hotkey == 3 and restored[3].patch[1].value == 256,
        "restored aura rule stole a new shortcut or lost its settings")
    -- Removing the last local aura variant is different from never having
    -- configured one. Repeated returns must not resurrect the waiting copy.
    local last = Rules(sourceSpell, 221)
    table.remove(last.entries)
    assert(plain.core.ProfileVariants.Replace(DB(plain), last))
    assert(not DB(plain)._msufAuraVariantsCleared, "the last aura rule is still present")
    assert(plain.core.ProfileVariants.Replace(DB(plain), { version = 1, entries = {} }))
    plain = Reload(plain, source)
    for _ = 1, 2 do
        ImportJob(plain, returningText)
        local kept = DB(plain).profileVariants.entries
        assert(#kept == 1 and kept[1].name == "Mixed" and #kept[1].patch == 1 and kept[1].patch[1].value == 249,
            "returning copy revived a deleted aura variant or lost a frame edit")
    end
    assert(plain.core.ProfileImportReview.PrepareSnapshot(DB(plain))._msufAuraVariantsCleared, "restore point lost a local deletion")
    local exported = assert(API(plain).MSUF_TryDecodeCompactString(Export(plain)))
    assert(not exported.msuf6.payload._msufAuraVariantsCleared and DB(plain)._msufAuraVariantsCleared, "local deletion left the profile")
    assert(plain.core.ProfileVariants.Replace(DB(plain), last) and not DB(plain)._msufAuraVariantsCleared,
        "adding a local aura rule kept the deletion marker")
    local oldSize = DB(plain).auras3.shared.iconSize
    last.entries[1].patch = { { path = { "auras3", "shared", "iconSize" }, value = oldSize + 1 } }
    assert(plain.core.ProfileVariants.Replace(DB(plain), last))
    assert(plain.core.ProfileVariants.BeginRecording("Aura only"))
    DB(plain).auras3.shared.iconSize = oldSize
    assert(plain.core.ProfileVariants.SaveRecording() and DB(plain)._msufAuraVariantsCleared,
        "recording the final aura override back to its base lost the local deletion")
    local foreign = assert(API(plain).MSUF_TryDecodeCompactString(returningText))
    foreign.msuf6.payload._msufAuraVariantsCleared = true
    ImportJob(plain, API(plain).MSUF_EncodeCompactTableMSUF3(foreign), "Foreign marker")
    Check(DB(plain).profileVariants, sourceSpell, 249)
    assert(not DB(plain)._msufAuraVariantsCleared, "a shared profile set a local deletion")
end

local external = World(other)
Configure(external, localSpell)
assert(API(external).MSUF_CreateProfile("Inactive"))
assert(API(external).MSUF_ImportExternal(initial, "Inactive"))
assert(List(external)[localSpell] == true and DB(external)[key] == nil, "inactive external import changed the active profile")
API(external).MSUF_SwitchProfile("Inactive")
assert(DB(external)[key].clients[source] and not List(external)[sourceSpell], "inactive profile lost the carried aura section")

local reviewTarget = World(other)
Configure(reviewTarget, localSpell)
local workbench = reviewTarget.core.ProfileWorkbench
local review = assert(workbench.ReviewImport(initial))
local clientRow
for _, row in ipairs(review.changes) do
    if row.auraClient == source then clientRow = row end
end
assert(clientRow and clientRow.selected, "review did not offer the carried section")
assert(workbench.CommitReview(review))
assert(DB(reviewTarget)[key].clients[source] and List(reviewTarget)[localSpell])
local stored = H.Literal(DB(reviewTarget)[key])
local legacy = API(reviewTarget).MSUF_TryDecodeCompactString(Export(reviewTarget))
legacy.msuf6.auraClient = nil
legacy.msuf6.payload[key] = nil
local oldText = API(reviewTarget).MSUF_EncodeCompactTableMSUF3(legacy)
assert(API(reviewTarget).MSUF_ImportFromString(oldText))
assert(H.Literal(DB(reviewTarget)[key]) == stored, "untagged import discarded carried data")
local unitOnly = API(reviewTarget).MSUF_ExportSelectionToString("unitframe")
assert(API(reviewTarget).MSUF_TryDecodeCompactString(unitOnly).payload[key] == nil, "partial export included dormant data")
Configure(reviewTarget, localSpell)
DB(reviewTarget).gf_party.ciSlotTL = "custom"
DB(reviewTarget).gf_party.ciCustomTL = { spells = localSpell }
for _, kind in ipairs({ "unitframe", "unitselection", "groupframe" }) do
    ImportJob(reviewTarget, assert(API(sender).MSUF_ExportSelectionToString(kind, { target = true })))
    assert(List(reviewTarget)[localSpell] == true and not List(reviewTarget)[sourceSpell], kind .. " replaced unit aura rules")
    assert(DB(reviewTarget).gf_party.ciCustomTL.spells == localSpell, kind .. " replaced group aura rules")
    assert(H.Literal(DB(reviewTarget)[key]) == stored, "partial import changed carried sections")
end

local editing = World(other)
local job = assert(editing.core.HostAPI.Profiles_BeginImport(initial))
while job.phase ~= "apply" do assert(not job:Step()) end
Configure(editing, editedSpell)
local done, ok, reason = job:Step()
assert(done and ok, reason)
assert(List(editing)[editedSpell] == true, "fast import staged a stale local aura selection")

local bad = C.Copy(decoded)
bad.msuf6.payload[key] = { version = 1, clients = { [other] = { player = { width = 5 } } } }
local invalid = API(sender).MSUF_EncodeCompactTableMSUF3(bad)
local untouched = H.Literal(sender.env.MSUF_GlobalDB)
assert(not API(sender).MSUF_ImportFromString(invalid), "invalid aura ownership accepted")
assert(H.Literal(sender.env.MSUF_GlobalDB) == untouched, "rejected import wrote to storage")
if source == "Mainline" then
    -- "Old profile is from Retail" on a damaged string: refused with a reason, never an error, and nothing is written.
    local retail = World("Mainline")
    for _, text in ipairs({
        "{_msufProfileSchema=600,general={},gf_party={auras=true,privateAuras={}}}",
        "{_msufProfileSchema=600,general={},gf_party={auras=true}}",
        "{_msufProfileSchema=600,general={},auras3=true}",
    }) do
        local before = H.Literal(retail.env.MSUF_GlobalDB)
        local reviewed, why = retail.core.ProfileWorkbench.ReviewImport(text, true)
        assert(not reviewed and why == "invalid profile data", "the review accepted a damaged Retail aura section: " .. text)
        assert(not API(retail).MSUF_ImportFromString(text, true), "the import accepted a damaged Retail aura section: " .. text)
        assert(H.Literal(retail.env.MSUF_GlobalDB) == before, "a refused import wrote to storage")
    end
    -- The same switch on a sound WoW Forever profile, whose pet entry owns no aura lanes.
    local forever = C.ReadImportFixture(root, "tools/fixtures/profiles/imports/base_forever_factory.txt")
    assert(retail.core.ProfileWorkbench.ReviewImport(forever, true), "the review refused a WoW Forever profile")
    for _, file in ipairs({ "hist_2026-05-27_msuf3_portable", "hist_2026-07-14_msuf3_raw_profile", "hist_2026-08-06_msuf3_full_schema1" }) do
        local text = C.ReadImportFixture(root, "tools/fixtures/profiles/imports/" .. file .. ".txt")
        local envelope = assert(API(sender).MSUF_TryDecodeCompactString(text))
        local profile = envelope.msuf6 and envelope.msuf6.payload or envelope.payload or envelope
        local auraKey = profile.auras3 and "auras3" or "auras2"
        local aura = profile[auraKey]
        aura.perUnit.target.overrideBlacklist = true
        aura.perUnit.target.blacklist = { buffs = { spells = { [sourceSpell] = true } } }
        aura.shared.blacklist = { buffs = { spells = { [editedSpell] = true } } }
        aura.perUnit.player.overrideBlacklist = false
        profile.gf_party.spellIndicators = profile.gf_party.spellIndicators or {}
        profile.gf_party.spellIndicators.enabled = true
        profile.gf_party.auras.buff.blacklist = { spells = { [sourceSpell] = true } }
        local oldText = assert(API(sender).MSUF_EncodeCompactTableMSUF3(envelope))

        local forever = World("Forever")
        Configure(forever, localSpell)
        ImportJob(forever, oldText, nil, true)
        local archived = DB(forever)[key] and DB(forever)[key].clients.Mainline
        assert(archived and archived.legacyRetail, file .. " missing Retail archive")
        assert(H.Literal(archived[auraKey]) == H.Literal(aura), file .. " altered dormant Retail rules")
        assert(List(forever)[localSpell] and not List(forever)[sourceSpell], file .. " changed active Forever rules")
        forever = Reload(forever, "Forever")

        local retail = World("Mainline")
        ImportJob(retail, Export(forever), "Restored Retail")
        assert(List(retail)[sourceSpell] and not List(retail)[localSpell], file .. " lost Retail unit rules")
        assert(DB(retail).auras3.perUnit.player.blacklist.buffs.spells[editedSpell], file .. " lost inherited Retail rule")
        assert(DB(retail).gf_party.spellIndicators.enabled == true, file .. " lost Retail spell indicators")
        assert(DB(retail).gf_party.auras.buff.blacklist.spells[sourceSpell] == true, file .. " lost Retail group rules")

        local direct = World("Mainline")
        assert(API(direct).MSUF_ImportFromString(oldText, true))
        assert(H.Literal(List(direct)) == H.Literal(List(retail)), file .. " changed Retail rules on the direct import")
    end
end
-- Cross-client aura layout: on a full import from another client the aura
-- layout follows the profile; switches, filters, lists, corner indicators and
-- model markers stay with the receiving client.
do
    local GROUPS = { "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }
    local GROUP_FIELDS = { "auras", "privateAuras", "spellIndicators", "ciCustomTL", "ciCustomTR", "ciCustomBL", "ciCustomBR",
        "ciCustomC", "ciSlotTL", "ciSlotTR", "ciSlotBL", "ciSlotBR", "ciSlotC" }
    local GROUP_OWNER = { auras = "root", privateAuras = "private", spellIndicators = "spell" }
    local SWITCHES = { "enabled", "showPlayer", "showTarget", "showFocus", "showPet", "showBoss", "showArena" }
    local POINTS = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
    local function Set(list)
        local out = {}
        for _, name in ipairs(list) do out[name] = true end
        return out
    end
    -- The keys of each owner that stay with the receiving client. Every other
    -- stored key of these owners must follow the import.
    local KEPT = {
        shared = Set({ "showBuffs", "showDebuffs", "filters", "blacklist", "hideBlizzardBuffFrame", "hideBlizzardDebuffFrame",
            "showInEditMode", "arenaEditTogether", "bossEditTogether", "showWeaponEnchants" }),
        unit = Set({ "overrideFilters", "overrideBlacklist", "filters", "blacklist" }),
        layout = {},
        layoutShared = Set({ "showBuffs", "showDebuffs" }),
        appearance = {},
        root = Set({ "enabled", "renderer", "blizzardTypes", "blizzardDispelMode", "profileModelRevision" }),
        lane = Set({ "enabled", "filterToken", "blacklist", "blacklistCats", "autoBlacklistBuffs", "trackedOnlyOwn",
            "hidePermanent", "_filterMigV3" }),
        private = Set({ "enabled" }),
        spell = Set({ "enabled", "spec", "specs", "multiSpecs", "_autoSeededSpecs", "_autoSeedVersion" }),
    }
    local CHILD = {
        shared = { appearanceIconShapes = "appearance", appearanceIconStyles = "appearance" },
        unit = { layout = "layout", layoutShared = "layoutShared" },
        root = { buff = "lane", debuff = "lane", externals = "lane" },
    }
    local EMPTY = {}
    local function Lit(value)
        if value == nil then return "nil" end
        return H.Literal(value)
    end
    local function Union(...)
        local keys = {}
        for i = 1, select("#", ...) do
            local t = select(i, ...)
            if type(t) == "table" then for k in pairs(t) do keys[k] = true end end
        end
        return keys
    end
    local function Expect(label, path, got, want, why)
        if Lit(got) ~= Lit(want) then
            error(("%s: %s %s, but is %s instead of %s"):format(label, path, why, Lit(got), Lit(want)), 0)
        end
    end
    -- Leaf by leaf. keepLocal names the leaves the receiver kept on purpose; it
    -- applies only where the receiver had the parent table (an added table
    -- arrives whole).
    local function Follow(label, path, key, got, sent, before, keepLocal, distinct)
        if type(got) == "table" and type(sent) == "table" then
            if type(before) ~= "table" then keepLocal = nil end
            for k in pairs(Union(got, sent, keepLocal and before)) do
                Follow(label, path .. "." .. tostring(k), k, got[k], sent[k], type(before) == "table" and before[k] or nil,
                    keepLocal, distinct)
            end
            return
        end
        local want, whose = sent, "the import's"
        if keepLocal and keepLocal(key) then want, whose = before, "the receiver's" end
        if Lit(got) ~= Lit(want) then
            error(("%s: %s is %s; %s value is %s (receiver had %s). Classify the key: follow it in AuraTransfer.FollowLayout"
                .. " or name it in KEPT in this test."):format(label, path, Lit(got), whose, Lit(want),
                Lit(before)), 0)
        end
        if distinct and want == sent and before ~= nil and Lit(sent) == Lit(before) then
            error(label .. ": " .. path .. " has no distinct sender value, so the case cannot tell follow from keep", 0)
        end
    end
    local function CheckOwner(label, path, kind, got, before, sent, opts)
        if type(sent) ~= "table" then return Expect(label, path, got, before, "is not in the import and must stay") end
        if type(got) ~= "table" then error(label .. ": " .. path .. " is missing", 0) end
        local keepLocal = type(before) == "table" and opts.keepLocal or nil
        before = type(before) == "table" and before or EMPTY
        for key in pairs(Union(got, before, sent)) do
            local p, child = path .. "." .. tostring(key), CHILD[kind] and CHILD[kind][key]
            if KEPT[kind][key] or (kind == "appearance" and sent[key] == nil) then
                Expect(label, p, got[key], before[key], "stays with the receiving client")
            elseif child then
                CheckOwner(label, p, child, got[key], before[key], sent[key], opts)
            else
                local beforeValue = before[key]
                Follow(label, p, key, got[key], sent[key], beforeValue, keepLocal, opts.distinct)
            end
        end
    end
    -- got/before/sent are profiles (or sections); opts.managed are the units the receiver manages.
    local function CheckProfile(label, got, before, sent, opts)
        local g, b, s = got.auras3, before.auras3, sent.auras3
        for key in pairs(Union(g, b)) do
            if key ~= "shared" and key ~= "perUnit" then
                Expect(label, "auras3." .. tostring(key), g[key], b[key], "is a switch, rule or marker and stays")
            end
        end
        CheckOwner(label, "auras3.shared", "shared", g.shared, b.shared, s.shared, opts)
        for unit in pairs(Union(g.perUnit, b.perUnit, s.perUnit)) do
            local p, own, old = "auras3.perUnit." .. unit, g.perUnit[unit], b.perUnit[unit]
            if type(s.perUnit[unit]) ~= "table" or (old == nil and not opts.managed[unit]) then
                Expect(label, p, own, old, "is a unit the import does not own")
            else
                CheckOwner(label, p, "unit", own, old, s.perUnit[unit], opts)
            end
        end
        for _, scope in ipairs(GROUPS) do
            local gs, bs, ss = got[scope] or EMPTY, before[scope] or EMPTY, sent[scope] or EMPTY
            for _, field in ipairs(GROUP_FIELDS) do
                local p, kind = scope .. "." .. field, GROUP_OWNER[field]
                if kind and type(ss.auras) == "table" then
                    CheckOwner(label, p, kind, gs[field], bs[field], ss[field], opts)
                else
                    Expect(label, p, gs[field], bs[field], "stays with the receiving client")
                end
            end
        end
    end
    local function AuraSection(profile)
        local out = { auras3 = profile.auras3 }
        for _, scope in ipairs(GROUPS) do
            local conf, fields = profile[scope], {}
            for _, field in ipairs(GROUP_FIELDS) do fields[field] = conf and conf[field] end
            out[scope] = fields
        end
        return out
    end
    local function Differences(a, b, path, out)
        if type(a) == "table" and type(b) == "table" then
            for k in pairs(Union(a, b)) do Differences(a[k], b[k], path .. "." .. tostring(k), out) end
        elseif Lit(a) ~= Lit(b) then
            out[#out + 1] = path .. " = " .. Lit(a) .. " / " .. Lit(b)
        end
        return out
    end

    -- A valid alternative for every stored string: lower-case key pattern, choices.
    local CHOICES = {
        { "anchor$", POINTS }, { "strata$", { "AUTO", "HIGH" } }, { "growthx$", { "RIGHT", "LEFT" } },
        { "growthy$", { "DOWN", "UP" } }, { "^rowwrap$", { "DOWN", "UP" } }, { "sortmethod$", { "DEFAULT", "NAME" } },
        { "durationbardisplay$", { "BAR_ONLY", "OVERLAY" } }, { "durationbarposition$", { "BOTTOM", "TOP" } },
        { "durationbardirection$", { "REMAINING", "ELAPSED" } }, { "bordermode$", { "OFF", "SYMBOL" } },
        { "stealablestyle$", { "BORDER_ICON", "BORDER" } }, { "frameeffecttype$", { "none", "border" } },
        { "^styleskin$", { "CUSTOM", "DEFAULT" } },
        { "^styleborderstyle$", { "SOLID", "GLOW" } }, { "^blizzardorganizationtype$", { "default", "byType" } },
        { "^blizzarddispelmode$", { "allDispellable", "playerDispellable" } }, { "^renderer$", { "NATIVE_12_1", "CUSTOM" } },
        { "^spec$", { "auto", "multi" } }, { "^filtertoken$", { "ALL", "Raid" } },
    }
    local function Choice(kind, key, current)
        local k, domain = tostring(key):lower(), nil
        if kind == "shape" then
            domain = { "RECTANGLE", "CIRCLE" }
        elseif k == "growth" then
            domain = kind == "lane" and { "RIGHTDOWN", "LEFTDOWN", "RIGHTUP", "LEFTUP" } or { "RIGHT", "LEFT" }
        elseif k == "direction" then
            domain = { "LEFT", "RIGHT" }
        else
            for _, entry in ipairs(CHOICES) do
                if k:find(entry[1]) then domain = entry[2] break end
            end
        end
        if not domain then error("no valid alternative for aura key " .. k .. " (" .. kind .. "): add one to CHOICES", 0) end
        for i, value in ipairs(domain) do
            if value == current then return domain[i % #domain + 1] end
        end
        return domain[1]
    end
    local RULE_TABLES = Set({ "filters", "blacklist", "blacklistCats", "blizzardTypes", "specs", "multiSpecs" })
    local function ChildKind(kind, key)
        if key == "appearanceIconShapes" then return "shape" end
        if kind == "root" and (key == "buff" or key == "debuff" or key == "externals") then return "lane" end
        if tostring(key):lower():find("color$") then return "color" end
        return kind
    end
    -- Give every stored value a valid value that differs from the receiver's.
    -- Rule tables only flip their switches; markers keep their meaning.
    local function Mutate(kind, own, recv, rule)
        for key, value in pairs(own) do
            local current
            if type(recv) == "table" then current = recv[key] end
            local valueType = type(value)
            if type(key) == "string" and (key:sub(1, 1) == "_" or key == "profileModelRevision") then
                -- model marker
            elseif valueType == "table" then
                Mutate(ChildKind(kind, key), value, current, rule or RULE_TABLES[key])
            elseif valueType == "boolean" then
                local base = value
                if type(current) == "boolean" then base = current end
                own[key] = not base
            elseif rule then
                -- rule values other than switches stay as they are
            elseif valueType == "number" then
                local base = type(current) == "number" and current or value
                if kind == "color" then
                    own[key] = base >= 0.5 and base - 0.25 or base + 0.25
                elseif tostring(key):lower():find("alpha", 1, true) then
                    own[key] = base == 0.5 and 0.25 or 0.5
                else
                    own[key] = base + 1
                end
            else
                own[key] = Choice(kind, key, type(current) == "string" and current or value)
            end
        end
    end
    local function NoNewErrors(label, w, count)
        -- Plain imports already raise unrelated frame errors in this harness
        -- (text runtime, class power); only aura, group or profile code counts.
        for index, caught in ipairs(C.Errors(w)) do
            local text = (tostring(caught.file) .. " " .. tostring(caught.detail)):lower()
            if index > count and (text:find("aura", 1, true) or text:find("group", 1, true) or text:find("profile", 1, true)) then
                error(label .. ": the import raised " .. tostring(caught.context) .. ": " .. tostring(caught.detail), 0)
            end
        end
    end
    local function Managed(w) return w.core.MSUF_Auras3.LaneKeySchema.MANAGED_UNITS end
    local function IsPosition(name)
        name = tostring(name)
        local key = name:lower()
        return key:find("offset", 1, true) or key:find("anchor", 1, true) or key == "x" or key == "y"
            or key:find("position", 1, true) or name:find("[%l%d][XY]$") and not name:find("Growth[XY]$")
    end

    -- No default profile stores the flat style keys: the sender sets all of them,
    -- the receiver some. showWeaponEnchants selects auras and stays.
    local STYLE = { animateNewIcons = true, iconShape = "CIRCLE", styleBorderEnabled = true, styleBorderStyle = "GLOW", styleBorderThickness = 3,
        styleBorderColor = { 1, 0, 0, 1 }, styleShadowEnabled = true, styleShadowSize = 6, styleShadowColor = { 0, 0, 1, 0.5 },
        countdownTextFont = "FRIZQT", countdownTextOutline = "THICKOUTLINE", countdownTextRendering = "SHARP",
        countdownTextShadow = true, countdownTextShadowOpacity = .65, countdownTextShadowDistance = 2,
        countdownTextColor = { .25, .75, .5 }, stackTextFont = "MORPHEUS", stackTextOutline = "NONE",
        stackTextRendering = "SMOOTH", stackTextShadow = false, stackTextShadowOpacity = .75, stackTextShadowDistance = 1,
        stackTextColor = { .5, .25, .75 } }
    local function ReceiverStyle(w)
        local shared = DB(w).auras3.shared
        shared.iconShape, shared.styleBorderThickness, shared.styleShadowColor = "RECTANGLE", 2, { 0.2, 0.2, 0.2, 0.9 }
        shared.showWeaponEnchants = false
        shared.animateNewIcons = false
    end

    -- A: every stored layout value differs from the receiver's; the receiver has its own rules.
    local receiver = World(other)
    Configure(receiver, localSpell)
    DB(receiver).gf_party.auras.buff.blacklist.spells[localSpell] = true
    ReceiverStyle(receiver)
    local layoutSender = World(source)
    local sdb, rdb = DB(layoutSender), DB(receiver)
    for _, flag in ipairs(SWITCHES) do sdb.auras3[flag] = not rdb.auras3[flag] end
    Mutate("shared", sdb.auras3.shared, rdb.auras3.shared)
    for name, value in pairs(STYLE) do sdb.auras3.shared[name] = C.Copy(value) end
    sdb.auras3.shared.showWeaponEnchants = true
    for unit, conf in pairs(sdb.auras3.perUnit) do Mutate("unit", conf, rdb.auras3.perUnit[unit]) end
    for _, scope in ipairs(GROUPS) do
        local conf, recv = sdb[scope], rdb[scope] or EMPTY
        if type(conf) == "table" and type(conf.auras) == "table" then
            Mutate("root", conf.auras, recv.auras)
            Mutate("private", conf.privateAuras, recv.privateAuras)
            Mutate("spell", conf.spellIndicators, recv.spellIndicators)
            for _, lane in ipairs({ "buff", "debuff", "externals" }) do conf.auras[lane].blacklist.spells[sourceSpell] = true end
            conf.ciSlotTL, conf.ciSlotBR, conf.ciCustomBR = "none", "custom", { spells = sourceSpell }
        end
    end
    Configure(layoutSender, sourceSpell)
    local layoutText = Export(layoutSender)
    local sent = AuraSection(assert(API(layoutSender).MSUF_TryDecodeCompactString(layoutText)).msuf6.payload)
    local managed = Managed(receiver)
    local before, errorCount = C.Copy(rdb), #C.Errors(receiver)
    assert(API(receiver).MSUF_ImportFromString(layoutText))
    NoNewErrors("layout import", receiver, errorCount)
    local style = DB(receiver).auras3.shared
    for name, value in pairs(STYLE) do
        assert(Lit(style[name]) == Lit(value), "portable style key " .. name .. " did not follow: " .. Lit(style[name]))
    end
    assert(style.showWeaponEnchants == false, "showWeaponEnchants did not stay with the receiving client")
    CheckProfile("active layout import", DB(receiver), before, sent, { managed = managed, distinct = true })
    assert(List(receiver)[localSpell] and not List(receiver)[sourceSpell], "layout import replaced the receiver's unit rules")
    for _, scope in ipairs(GROUPS) do
        local conf = DB(receiver)[scope]
        if conf and conf.auras then
            assert(Lit(conf.auras.blizzardTypes) == Lit(before[scope].auras.blizzardTypes), scope .. " blizzardTypes changed")
            assert(conf.auras.renderer == before[scope].auras.renderer, scope .. " renderer changed")
        end
    end
    assert(Lit(DB(receiver)[key].clients[source].auras3) == Lit(sent.auras3), "carried unit section is not verbatim")
    for _, scope in ipairs(GROUPS) do
        for _, field in ipairs(GROUP_FIELDS) do
            assert(Lit(DB(receiver)[key].clients[source][scope] and DB(receiver)[key].clients[source][scope][field])
                == Lit(sent[scope][field]), "carried " .. scope .. "." .. field .. " is not verbatim")
        end
    end

    -- I: the staged job and the synchronous API stage the same profile.
    local staged = World(other)
    Configure(staged, localSpell)
    DB(staged).gf_party.auras.buff.blacklist.spells[localSpell] = true
    ReceiverStyle(staged)
    ImportJob(staged, layoutText)
    assert(Lit(DB(staged)) == Lit(DB(receiver)), "fast and synchronous layout imports differ")

    -- B: a new profile on the other client follows the layout without the sender's rules.
    ImportJob(staged, layoutText, "Layout")
    local fresh = DB(staged)
    CheckProfile("new profile", fresh, fresh, sent, { managed = managed })
    assert(not List(staged)[sourceSpell] and not fresh.gf_party.auras.buff.blacklist.spells[sourceSpell],
        "new profile compiled the sender's rules")
    assert(fresh.gf_party.ciSlotTL ~= "none" and fresh.gf_party.ciCustomBR == nil, "new profile took the sender's corner indicators")

    -- C: an unedited round trip returns the sender's aura data exactly.
    local back = World(source)
    ImportJob(back, Export(staged), "Back")
    local diff = Differences(AuraSection(DB(back)), sent, "", {})
    assert(#diff == 0, "round trip changed aura data: " .. table.concat(diff, "; "))

    -- D: a layout edit on the other client returns, a rule edit there does not.
    fresh.auras3.shared.iconSize = sent.auras3.shared.iconSize + 5
    fresh.gf_party.auras.buff.x = sent.gf_party.auras.buff.x + 5
    Configure(staged, editedSpell)
    fresh.gf_party.auras.buff.blacklist.spells[editedSpell] = true
    ImportJob(back, Export(staged), "Edited")
    assert(DB(back).auras3.shared.iconSize == sent.auras3.shared.iconSize + 5, "unit layout edit was lost on return")
    assert(DB(back).gf_party.auras.buff.x == sent.gf_party.auras.buff.x + 5, "group layout edit was lost on return")
    assert(List(back)[sourceSpell] and not List(back)[editedSpell], "unit rules of the other client came back")
    local spells = DB(back).gf_party.auras.buff.blacklist.spells
    assert(spells[sourceSpell] and not spells[editedSpell], "group rules of the other client came back")

    -- E: a section outside the current models is not followed and still imports.
    local plain = World(other)
    Configure(plain, localSpell)
    local plainBefore, plainErrors = C.Copy(AuraSection(DB(plain))), #C.Errors(plain)
    local outside = assert(API(plain).MSUF_TryDecodeCompactString(layoutText))
    outside.msuf6.payload.auras3.profileModelRevision = nil
    for _, scope in ipairs(GROUPS) do
        local conf = outside.msuf6.payload[scope]
        if conf and conf.auras then conf.auras.profileModelRevision = nil end
    end
    assert(API(plain).MSUF_ImportFromString(API(plain).MSUF_EncodeCompactTableMSUF3(outside)))
    NoNewErrors("outside-model import", plain, plainErrors)
    diff = Differences(AuraSection(DB(plain)), plainBefore, "", {})
    assert(#diff == 0, "a section outside the current models was followed: " .. table.concat(diff, "; "))

    -- F: a value of the wrong type never replaces a valid one; the copy is normalized first.
    local wrong = assert(API(plain).MSUF_TryDecodeCompactString(layoutText))
    local payload = wrong.msuf6.payload
    payload.auras3.shared.iconSize = "large"
    payload.auras3.shared.buffFrameEffectColor = 7
    payload.auras3.shared.iconZoom = 500
    payload.auras3.perUnit.target.layout.buffAnchor = 5
    payload.auras3.perUnit.target.layout.buffGroupOffsetX = "41"
    payload.auras3.perUnit.target.layout.debuffAnchor = "topright"
    payload.gf_party.auras.buff.x = "left"
    payload.gf_party.privateAuras.anchor = 3
    -- A flag the import leaves out is repaired from its layout values before it follows.
    payload.auras3.perUnit.target.overrideLayout = nil
    DB(plain).auras3.perUnit.target.overrideLayout = false
    -- Absence follows: keys the import does not carry leave the receiver too.
    assert(payload.auras3.shared.buffStrata == nil and payload.gf_party.auras.buff.behindBar == nil,
        "the absence check needs keys the import does not carry")
    DB(plain).auras3.shared.buffStrata = "HIGH"
    DB(plain).gf_party.auras.buff.behindBar = true
    local kept = C.Copy(AuraSection(DB(plain)))
    assert(API(plain).MSUF_ImportFromString(API(plain).MSUF_EncodeCompactTableMSUF3(wrong)))
    NoNewErrors("wrong-type import", plain, plainErrors)
    local shared, target = DB(plain).auras3.shared, DB(plain).auras3.perUnit.target.layout
    assert(shared.iconSize == kept.auras3.shared.iconSize, "a string replaced a stored icon size")
    assert(Lit(shared.buffFrameEffectColor) == Lit(kept.auras3.shared.buffFrameEffectColor),
        "a number replaced a stored colour")
    assert(target.buffAnchor == kept.auras3.perUnit.target.layout.buffAnchor, "a number replaced a stored anchor")
    assert(DB(plain).gf_party.auras.buff.x == kept.gf_party.auras.buff.x, "a string replaced a group offset")
    assert(DB(plain).gf_party.privateAuras.anchor == kept.gf_party.privateAuras.anchor, "a number replaced a private aura anchor")
    assert(shared.iconZoom == 200 and target.buffGroupOffsetX == 41 and target.debuffAnchor == "TOPRIGHT",
        "the followed layout was not normalized like a same-client import")
    assert(DB(plain).auras3.perUnit.target.overrideLayout == true, "a missing override flag was not repaired before it followed")
    assert(shared.buffStrata == nil, "a unit layout key the import does not carry stayed")
    assert(DB(plain).gf_party.auras.buff.behindBar == nil, "a group layout key the import does not carry stayed")
    assert(DB(plain)[key].clients[source].auras3.perUnit.target.layout.debuffAnchor == "topright",
        "following the layout changed the carried section")

    -- H: an inactive profile stores the followed layout; the active one stays.
    local activeBefore = C.Copy(AuraSection(DB(plain)))
    assert(API(plain).MSUF_CreateProfile("Inactive"))
    assert(API(plain).MSUF_ImportExternal(layoutText, "Inactive"))
    NoNewErrors("inactive import", plain, plainErrors)
    diff = Differences(AuraSection(DB(plain)), activeBefore, "", {})
    assert(#diff == 0, "inactive import changed the active profile: " .. table.concat(diff, "; "))
    local stored = plain.core.ProfileNormalize.ResolveStoredProfile(plain.env.MSUF_GlobalDB.profiles.Inactive)
    CheckProfile("inactive profile", stored, stored, sent, { managed = managed })

    -- G: the workbench review follows the layout too; preserved positions stay local.
    local reviewed = World(other)
    Configure(reviewed, localSpell)
    local reviewBefore, reviewErrors = C.Copy(DB(reviewed)), #C.Errors(reviewed)
    local bench = reviewed.core.ProfileWorkbench
    local positions = assert(bench.ReviewImport(layoutText))
    bench.Preserve(positions, "positions", true)
    assert(bench.CommitReview(positions))
    CheckProfile("review keeping positions", DB(reviewed), reviewBefore, sent, { managed = managed, keepLocal = IsPosition })
    local full = assert(bench.ReviewImport(layoutText))
    assert(bench.CommitReview(full))
    NoNewErrors("review import", reviewed, reviewErrors)
    CheckProfile("review", DB(reviewed), reviewBefore, sent, { managed = managed })
end
print("profile_aura_roundtrip_smoke: " .. source .. " same client and four cross-client round trips passed")
