-- Real profile editor selection, persistence and close/reopen; optional original-source overlay.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local observe = arg[4] == "--observe"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true, locale = arg[5] or "enUS",
    beforeCore = function(world)
        local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
        MW.InstallNativeUnitInputs(world)
    end, beforeOptions = function(world)
        if arg[5] == "deDE" then
            assert(world.core.FinalizeLocale() == "deDE", "German locale did not finalize")
            assert(world.core.Translate("Player") == "Spieler", "German literal-label fixture stayed English")
        end
        if arg[6] ~= "specs" then return end
        -- Native specialization inputs, supplied before the real page owner binds them.
        world.core.Specialization.GetNumSpecializations = function() return 2 end
        world.core.Specialization.GetSpecializationInfo = function(index)
            return index == 1 and 71 or 72, index == 1 and "Arms" or "Fury"
        end
    end }, arg[3] ~= "-" and arg[3] or nil)
local M, V, env = mw.M, mw.core.ProfileVariants, mw.env
-- The recording bar is built once, on the first recording: keep its buttons.
local bar, buildRow = {}, M.AdvancedPage.Row
M.AdvancedPage.Row = function(ctx, parent, spec)
    local widget = buildRow(ctx, parent, spec)
    local id = type(spec[2]) == "string" and spec[2]:match("^profilevariants%.(%a+)")
    if id then bar[id] = widget end
    return widget
end
mw.env.GetPhysicalScreenSize = function() return 1920, 1080 end -- the size of the world's UIParent
assert(V.Replace(M.EnsureDB(), { version = 1, entries = {
    { name = "A", conditions = { context = "party", dark = true, specs = { ["71"] = true } }, hotkey = 1, patch = {
        { path = { "player", "width" }, value = 251 },
    } },
    { name = "B", enabled = false, conditions = { context = "raid", dark = false, specs = { ["72"] = true } }, hotkey = 2, patch = {
        { path = { "target", "width" }, value = 252 }, { path = { "player", "height" }, value = 45 },
    } },
} }))
local function Settle() mw:RunTimers() M.Theme.StopAllMenuAnimations() end
assert(mw:Select("profiles")) Settle()
local original = M.cache.profiles
local function Control(path)
    local suffix = "." .. path
    for _, widget in ipairs(M.cache.profiles.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and widget:IsShown() and (record.controlId:sub(-#suffix) == suffix
            or record.controlId:find(suffix .. ".s", 1, true)) then return widget end
    end
    error("missing profile control " .. path)
end
local function Choose(name)
    local drop = Control("variant.select")
    drop._msuf2OnValueChanged(name)
    Settle()
    local a = name == "A"
    assert(Control("variant.condition.context"):GetValue() == (a and "party" or "raid"), "stale context: " .. tostring(Control("variant.condition.context"):GetValue()) .. " selected=" .. tostring(Control("variant.select"):GetValue()) .. " wanted=" .. name)
    assert(Control("variant.condition.dark"):GetValue() == (a and "on" or "off"), "stale dark condition")
    assert(Control("variant.condition.hotkey"):GetValue() == (a and 1 or 2), "stale activation")
    assert(Control("variant.enabled"):GetChecked() == a, "stale enabled value")
    if arg[6] == "specs" then
        assert(Control("variant.spec.1"):GetChecked() == a, "stale first specialization")
        assert(Control("variant.spec.2"):GetChecked() == not a, "stale second specialization")
    end
    local fields = Control("variant.field.select").values
    assert(#fields == (a and 2 or 3), "stale overridden settings")
end
Choose("B") Choose("A")
do
    local remove = Control("variant.field.remove")
    local schema, cleared, clear = M.EnsureDB().profileVariants, 0, M.ClearHistory
    M.ClearHistory = function() cleared = cleared + 1 end
    assert(not remove:IsEnabled(), "return-to-base active without a setting")
    remove:GetScript("OnClick")(remove)
    assert(cleared == 0 and M.EnsureDB().profileVariants == schema, "empty return-to-base wrote a profile or cleared Undo")
    M.ClearHistory = clear
    local dropdown = Control("variant.field.select")
    dropdown._msuf2OnValueChanged(dropdown.values[2].value)
    assert(remove:IsEnabled(), "return-to-base stayed disabled after selection")
    dropdown._msuf2OnValueChanged("")
    assert(not remove:IsEnabled(), "return-to-base did not release its selection")
end
local frames, refreshers = mw:Frames(), #M.cache.profiles.refreshers
for i = 1, 8 do
    Choose(i % 2 == 1 and "B" or "A")
    if i % 2 == 0 then
        M.HideSlashMenuAndMinibar(mw.win) Settle()
        assert(M.Open("profiles") ~= false) Settle()
    end
end
local delta = mw:Frames() - frames
print("PROFILE_REUSE " .. flavor .. " warm_frames=" .. frames .. " new_frames=" .. delta)
assert(observe or delta == 0, "variant selection/close/reopen created " .. delta .. " new frames after warm-up")
assert(observe or M.cache.profiles == original, "variant selection replaced the profiles page")
assert(observe or #original.refreshers == refreshers, "variant selection accumulated refreshers")
-- Writes after rebinding must affect the selected draft, and Save uses that draft.
Control("variant.condition.context")._msuf2OnValueChanged("solo") Settle()
Control("variant.conditions.save"):Click() Settle()
assert(V.Find(M.EnsureDB(), "A").conditions.context == "solo", "save wrote the old variant")
assert(V.Find(M.EnsureDB(), "B").conditions.context == "raid", "save changed another variant")


-- Search still describes every named entry, independently of the row currently pooled.
local function Rows(stage)
    local rows = M.ProfileSearch.Collect()
    local texts = {}
    for _, row in ipairs(rows) do
        texts[#texts + 1] = table.concat({ row.pageKey, row.sectionId, row.controlId:gsub("%.s%d+$", ".sTOKEN"),
            row.label, row.kind, row.prepareKind or "", row.help or "",
            type(row.keywords) == "table" and table.concat(row.keywords, "|") or row.keywords }, "\t")
    end
    table.sort(texts)
    local hash = 0
    for _, text in ipairs(texts) do
        for i = 1, #text do hash = (hash * 33 + text:byte(i)) % 2147483647 end
    end
    print("PROFILE_ROWS " .. flavor .. " " .. stage .. " " .. #rows .. " " .. hash)
    -- Original page/provider receipts, including literal names, labels, kinds and paths.
    local expected = { variants = { 28, 1012884891 }, recording = { 28, 194511301 },
        sync = { 64, 1073620772 }, empty = { 8, 1179886473 } }
    if (not arg[5] or arg[5] == "enUS") and arg[6] ~= "specs" then
        local pin = assert(expected[stage])
        assert(#rows == pin[1] and hash == pin[2], "profile search rows changed at " .. stage)
    end
    return rows
end
local rows = Rows("variants")
local target
for _, row in ipairs(rows) do
    if row.help == "B" and row.controlId:find("variant.condition.context", 1, true) then target = row end
end
assert(target, "missing off-page B search row")
assert(mw:Select("home"))
assert(M.ProfileSearch.Prepare(target), "could not prepare B search target off page")
assert(mw:Select("profiles")) Settle()
assert(Control("variant.condition.context"):GetValue() == "raid", "off-page search target kept A")
assert(Control("variant.condition.context")._msuf2SearchMeta.searchPrepareValue == target.prepareValue,
    "pooled search control kept A's identity")
local function Recording()
    Control("variant.values.edit"):Click() Settle()
    assert(V.IsRecording(), "could not begin recording")
    Rows("recording")
    local noteText = M.Format("Editing %s: use the normal settings pages or Edit Mode, then return here to save or cancel.", V.RecordingName())
    local note
    for _, widget in ipairs(M.cache.profiles.searchWidgets) do
        if widget.GetText and widget:GetText() == noteText and widget:IsShown() then note = widget break end
    end
    assert(note and not note._msuf2SearchRegistryId, "recording note kept stale idle search text")
    assert(Control("variant.values.save")._msuf2Label:IsShown(), "save label stayed hidden")
    Control("variant.values.cancel"):Click() Settle()
    assert(not V.IsRecording(), "cancel did not end recording")
    assert(Control("variant.values.edit")._msuf2Label:IsShown(), "edit label stayed hidden")
end
Recording()
local warm = mw:Frames()
Recording()
assert(observe or mw:Frames() == warm, "recording mode did not reuse rows")
-- A saved schema replacement while hidden must be read on reopen without a page rebuild.
M.HideSlashMenuAndMinibar(mw.win) Settle()
local copy = assert(V.Validate(M.EnsureDB().profileVariants))
copy.entries[2].conditions.context = "world"
M.EnsureDB().profileVariants = copy
assert(M.Open("profiles") ~= false) Settle()
assert(observe or Control("variant.condition.context"):GetValue() == "world", "reopen kept replaced schema")
-- Sync editors share the pool, including literal profile names and varying row counts.
local S = mw.core.ProfileSync
local account = env.MSUF_GlobalDB
account.profiles.Player = mw.core.ProfileFields.Copy(M.EnsureDB())
assert(S.Replace({
    { name = "One", members = { Player = true }, modules = { unitframes = true }, exclude = {} },
    { name = "Two", members = { Default = true }, modules = { colors = true }, exclude = {} },
}))
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
Rows("sync")
local function Sync(name)
    Control("sync.group.select")._msuf2OnValueChanged(name) Settle()
    assert(Control("sync.module.unitframes"):GetChecked() == (name == "One"), "sync module did not rebind")
    local names = mw.core.Require("MSUF_GetAllProfiles", "profile pool test")()
    for i, profile in ipairs(names) do
        if profile == "Player" then
            local member = Control("sync.member." .. i)
            assert(member._msuf2Label:GetText() == "Player", "pooled literal name was translated")
            assert(member:GetChecked() == (name == "One"), "sync member did not rebind")
        end
    end
end
Sync("Two") Sync("One")
warm = mw:Frames()
Sync("Two") Sync("One")
assert(observe or mw:Frames() == warm, "sync selection created frames")
-- Removed controls must hide their sibling click proxies, too.
local variantToggle, memberToggle = Control("variant.enabled"), Control("sync.member.1")
-- Deletes and the full copy ask first: nothing changes before the answer, the answer acts once.
local prompts, showPrompt, flush = {}, M.ShowPrompt, S.Flush
M.ShowPrompt = function(key, spec) prompts[#prompts + 1] = { key = key, spec = spec } end
local function Asked(path)
    Control(path):Click() Settle()
    local prompt = assert(table.remove(prompts), path .. " acted without asking")
    assert(prompt.spec.accept and prompt.spec.cancel and prompt.spec.text:find("?", 1, true), path .. " prompt is incomplete")
    return prompt.spec.onAccept
end
local flushed
S.Flush = function(full) flushed = full return true end
local accept = Asked("sync.initialize")
assert(flushed == nil, "copy shared modules ran before the answer")
accept() Settle()
assert(flushed == true, "copy shared modules answer did not copy")
-- An answer given after another profile became active changes nothing there, and the menu says why.
do
    local names, player, feedback, said = env.MSUF_ActiveProfile, account.profiles.Player, M.ShowStatusFeedback, nil
    M.ShowStatusFeedback = function(text) said = text end
    for _, path in ipairs({ "variant.delete", "sync.initialize" }) do
        player.profileVariants = mw.core.ProfileFields.Copy(M.EnsureDB().profileVariants)
        local before = #player.profileVariants.entries
        flushed, said, accept = nil, nil, Asked(path)
        assert(mw.core.PublicGlobals.MSUF_SwitchProfile("Player")) Settle()
        accept() Settle()
        assert(#M.EnsureDB().profileVariants.entries == before and flushed == nil, path .. " answer changed another profile")
        assert(said == "The active profile changed. Review again.", path .. " refused without a reason")
        assert(mw.core.PublicGlobals.MSUF_SwitchProfile(names)) Settle()
        M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
    end
    M.ShowStatusFeedback = feedback
end
S.Flush = flush
do
    local replace = S.Replace
    S.Replace = function() return false, "finish editing the variant first" end
    Asked("sync.group.delete")()
    S.Replace = replace
    local colors = Control("sync.module.colors")
    colors:Click()
    colors:Click()
    assert(Control("sync.flush"):IsEnabled(), "a refused delete deselected the visible sync group")
end
local function Delete(path, count)
    local before = count()
    accept = Asked(path)
    assert(count() == before, path .. " deleted before the answer")
    accept() Settle()
    assert(count() == before - 1, path .. " answer did not delete")
end
for _ = 1, 2 do Delete("variant.delete", function() return #M.EnsureDB().profileVariants.entries end) end
for _ = 1, 2 do Delete("sync.group.delete", function() return #(S.GetGroups() or {}) end) end
M.ShowPrompt = showPrompt
Rows("empty")
assert(observe or not variantToggle._msuf2LabelHit:IsShown(), "removed variant proxy stayed clickable")
assert(observe or not memberToggle._msuf2LabelHit:IsShown(), "removed sync proxy stayed clickable")
local variantBody = M.cache.profiles.sections.profiles_variants
assert(variantBody._msuf2CollapsibleEntry.contentHeight == 250, "empty editor height stale")
Control("variant.name"):SetText("Again")
Control("variant.create"):Click() Settle()
assert(V.Find(M.EnsureDB(), "Again"), "pooled create used a stale input")
assert(Control("variant.enabled")._msuf2LabelHit:IsShown(), "reused toggle proxy stayed hidden")
-- Bad saved schemas keep their diagnostic and block writes; returning to a valid schema reuses rows.
local valid = M.EnsureDB().profileVariants
M.EnsureDB().profileVariants = { version = 99, entries = {} }
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
local errorText = M.Format("The saved profile variants cannot be read (%s). They are kept unchanged, and editing them here is blocked.",
    M.Tr("invalid profile variants"))
local function ErrorRow()
    for _, widget in ipairs(M.cache.profiles.searchWidgets) do
        if widget._msuf2SearchText == errorText and widget:IsShown() then return widget end
    end
    error("saved schema diagnostic is missing")
end
assert(ErrorRow()._msuf2SearchRegistryId, "schema diagnostic lost search registration")
Control("variant.name"):SetText("Blocked")
Control("variant.create"):Click() Settle()
assert(M.EnsureDB().profileVariants.version == 99, "invalid schema was overwritten")
M.EnsureDB().profileVariants = valid
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
local framesBeforeError = mw:Frames()
M.EnsureDB().profileVariants = { version = 99, entries = {} }
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
assert(ErrorRow()._msuf2SearchRegistryId, "reused diagnostic lost search registration")
assert(observe or mw:Frames() == framesBeforeError, "reused diagnostic created a frame")
M.EnsureDB().profileVariants = valid
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
assert(observe or M.cache.profiles == original, "editor state cycle rebuilt the profiles page")
-- The display editor uses its own selection. Removing the variant must also lock its reused inputs.
local display = assert(M.cache.profiles.sections.workbench_display)
display._msuf2CollapsibleEntry.SetOpenImmediate(true)
M.Widgets.EnsureSectionContent(display)
Settle()
local function DisplayState(available, selected)
    assert(Control("variant.select"):IsEnabled() == available, "wrong variant picker state")
    assert(Control("display.variant"):IsEnabled() == available, "wrong display picker state")
    for _, key in ipairs({ "width", "maxwidth", "aspect", "maxaspect", "save" }) do
        local input = Control("display." .. key)
        assert(input:IsEnabled() == selected and (selected or input._msuf2DisabledReason), "display gate: " .. key)
    end
    assert(Control("display.record"):IsEnabled() and Control("display.name"):IsEnabled(), "cannot record a new display")
end
DisplayState(true, false)
Control("display.variant")._msuf2OnValueChanged(valid.entries[1].name)
Settle()
DisplayState(true, true)
local active = env.MSUF_ActiveProfile
Control("display.width"):SetText("1337")
Control("display.width")._msufWorkbenchInputChanged("1337")
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
assert(Control("display.width"):GetText() == "1337", "ordinary refresh lost the width draft")
local copyName = Control("draft.create.copy.name")
copyName:SetText("Another profile")
assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().FireScript(copyName, "OnTextChanged", true)
Settle()
Control("profile.copy.current"):Click() Settle()
assert(env.MSUF_ActiveProfile == "Another profile" and V.Find(M.EnsureDB(), valid.entries[1].name), "missing variant in copy")
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
DisplayState(true, false)
assert(Control("display.width"):GetText() == "0", "inherited a draft from a different profile")
assert(mw.core.PublicGlobals.MSUF_SwitchProfile(active))
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
Control("display.variant")._msuf2OnValueChanged(valid.entries[1].name)
Settle()
DisplayState(true, true)
M.EnsureDB().profileVariants = { version = 1, entries = {} }
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
DisplayState(false, false)
assert(Control("variant.select"):GetValue() == "" and Control("display.variant"):GetValue() == "", "stale variant name")
M.EnsureDB().profileVariants = { version = 1, entries = { { conditions = {} } } }
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
assert(not Control("display.variant"):IsEnabled() and not Control("display.save"):IsEnabled()
    and not Control("display.record"):IsEnabled(), "unreadable variants still editable")
M.EnsureDB().profileVariants = valid
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
DisplayState(true, false)

-- Keep the change inspector selected when reverting the last row, then lock it when empty.
local inspector = assert(M.cache.profiles.sections.workbench_inspector)
local db = M.EnsureDB()
if mw.core.GF and mw.core.GF.RepairGroupDB then mw.core.GF.RepairGroupDB(db) end
if mw.core.ClassPowerConfig and mw.core.ClassPowerConfig.ApplyDefaultsToProfile then
    mw.core.ClassPowerConfig.ApplyDefaultsToProfile(db)
end
local baseline = assert(mw.core.ProfileFields.CopySnapshot(db))
local buildRecoveryDefaults = mw.core.DefaultsSchema.BuildRecoveryDefaults
mw.core.DefaultsSchema.BuildRecoveryDefaults = function() return mw.core.ProfileFields.CopySnapshot(baseline) end
inspector._msuf2CollapsibleEntry.SetOpenImmediate(true)
M.Widgets.EnsureSectionContent(inspector)
Settle()
local function Inspect(changes)
    M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
    local picker = Control("inspector.select")
    assert(picker:IsEnabled() == (changes > 0) and (changes == 0 or #picker.values == changes), "inspector count " .. #picker.values)
    return picker
end
Inspect(0)
local player = M.EnsureDB().player
player.width, player.height = 541, 112
Inspect(2)._msuf2OnValueChanged(2) Settle()
player.height = baseline.player.height
assert(Inspect(1):GetValue() == 1, "selection lost after removing the last change")
player.width = baseline.player.width
Inspect(0)
-- A setting changed on its own page is listed on return. A closed section waits for its next open with the diff.
local diffs, reordered, readChanges = 0, false, mw.core.ProfileWorkbench.Changes
mw.core.ProfileWorkbench.Changes = function()
    diffs = diffs + 1
    local list, why = readChanges()
    if reordered then table.insert(list, 1, table.remove(list)) end
    return list, why
end
local function Edit(width)
    diffs = 0
    assert(mw:Select("uf_player")) Settle()
    M.UnitFrameSize.Write({ key = "player" }, "w", width) Settle()
    assert(mw:Select("profiles")) Settle()
end
local function Listed(width)
    local label, shown = M.ProfileVariantPage.FieldLabel({ "player", "width" }), M.Format("Effective value: %s", tostring(width))
    for _, item in ipairs(Control("inspector.select").values) do
        if item.text == label then
            if Control("inspector.select"):GetValue() ~= item.value then Control("inspector.select")._msuf2OnValueChanged(item.value) Settle() end
            for _, widget in ipairs(M.cache.profiles.searchWidgets) do
                if widget:IsShown() and widget.GetText and widget:GetText() == shown then return true end
            end
        end
    end
end
local width = baseline.player.width
M.EnsureDB().player.height = baseline.player.height + 5
Edit(width + 20)
assert(diffs == 1, "one change ran " .. diffs .. " factory diffs")
assert(Listed(width + 20), "changed setting is missing after the return")
reordered = true
M.RequestRefresh(M.cache.profiles.context, "inspector-test") Settle()
local kept = Control("inspector.select")
assert(kept.values[kept:GetValue()].text == M.ProfileVariantPage.FieldLabel({ "player", "width" }), "a list in new order lost the selection")
inspector._msuf2CollapsibleEntry.SetOpenImmediate(false) Settle()
Edit(width + 30)
assert(diffs == 0, "a closed section ran the factory diff")
inspector._msuf2CollapsibleEntry.SetOpenImmediate(true) Settle()
assert(diffs == 1 and Listed(width + 30), "a reopened section kept its old list")
Control("inspector.revert"):Click() Settle()
assert(M.EnsureDB().player.width == width, "revert used an old change")
inspector._msuf2CollapsibleEntry.SetOpenImmediate(false) Settle()
diffs = 0
Control("variant.select")._msuf2OnValueChanged("Again") Settle()
Control("variant.conditions.save"):Click() Settle()
assert(diffs == 0, "variant actions ran the factory diff for a closed section")
inspector._msuf2CollapsibleEntry.SetOpenImmediate(true) Settle()
assert(diffs == 1, "a section reopened after variant actions ran " .. diffs .. " factory diffs")
mw.core.ProfileWorkbench.Changes = readChanges
mw.core.DefaultsSchema.BuildRecoveryDefaults = buildRecoveryDefaults

-- A deleted profile leaves the member list at once, a renamed one stays a member; unsaved choices for the others stay.
for _, name in ipairs({ "P2", "P3", "P4" }) do account.profiles[name] = mw.core.ProfileFields.Copy(M.EnsureDB()) end
assert(S.Replace({ { name = "Team", members = { [env.MSUF_ActiveProfile] = true, P2 = true, P3 = true, P4 = true },
    modules = { unitframes = true }, exclude = {} } }))
M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
local function Members()
    local found, count = {}, 0
    for _, widget in ipairs(M.cache.profiles.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:find(".sync.member.", 1, true) and widget:IsShown() then
            found[widget._msuf2Label:GetText()], count = widget, count + 1
        end
    end
    return found, count
end
local members, count = Members()
assert(members.P2:GetChecked() and members.P3:GetChecked() and members.P4:GetChecked(), "sync members are not ticked")
members.P2:Click()
do
    local sync, copyNow, remove = Control("sync.flush"), Control("sync.initialize"), Control("sync.exclusion.remove")
    local calls, originalFlush = 0, S.Flush
    S.Flush = function() calls = calls + 1 return true end
    assert(not sync:IsEnabled() and not copyNow:IsEnabled(), "sync can still use the old membership")
    sync:GetScript("OnClick")(sync)
    assert(not remove:IsEnabled(), "remove exclusion active without a choice")
    remove:GetScript("OnClick")(remove)
    assert(calls == 0 and S.GetGroups()[1].members.P2 and not members.P2:GetChecked(), "empty action saved or lost the draft")
    S.Flush = originalFlush
    members.P2:Click()
    assert(sync:IsEnabled() and copyNow:IsEnabled(), "returning to saved members did not re-enable sync")
    local module = Control("sync.module.colors")
    module:Click()
    assert(not sync:IsEnabled() and not copyNow:IsEnabled(), "module edits did not block sync")
    module:Click()
    members.P2:Click()
end
Control("sync.group.name"):SetText("Next team")
assert(mw.core.Require("MSUF_DeleteProfiles", "profile pool test")({ "P3" }) == 1)
assert(mw.core.Require("MSUF_RenameProfile", "profile pool test")("P4", "P9"))
M.RequestRefresh(M.cache.profiles.context, "profiles-change") Settle()
local left, remaining = Members()
assert(not left.P3 and remaining == count - 1, "a deleted profile stayed in the member list")
assert(not left.P2:GetChecked() and Control("sync.group.name"):GetText() == "Next team", "the member list dropped unsaved choices")
assert(not left.P4 and left.P9:GetChecked(), "a renamed profile lost its tick")
Control("sync.group.save"):Click() Settle()
local saved = S.GetGroups()[1].members
assert(not saved.P2 and saved[env.MSUF_ActiveProfile], "save ignored the kept choices")
assert(saved.P9, "save dropped a renamed profile from its group")
do
    assert(Control("sync.flush"):IsEnabled(), "sync remained locked after saving")
    Control("sync.group.name"):SetText("Next team")
    Control("sync.group.create"):Click() Settle()
    local groups = S.GetGroups()
    assert(#groups == 2 and groups[1].modules.unitframes and groups[2].members[env.MSUF_ActiveProfile]
        and not next(groups[2].modules), "a second group silently claimed a module already in use")
    local field = { "player", "width" }
    groups[2].exclude = { field }
    assert(S.Replace(groups))
    M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
    local remove = Control("sync.exclusion.remove")
    Control("sync.exclusion.select")._msuf2OnValueChanged(mw.core.ProfileFields.ID(field))
    assert(remove:IsEnabled(), "valid exclusion could not be removed")
    local conflict = Control("sync.module.unitframes")
    conflict:Click()
    remove:Click() Settle()
    assert(#S.GetGroups()[2].exclude == 1, "failed sync changed the stored exclusion")
    conflict:Click()
    assert(Control("sync.flush"):IsEnabled(), "a refused removal changed the group draft")
    remove:Click() Settle()
    assert(#S.GetGroups()[2].exclude == 0 and not Control("sync.exclusion.remove"):IsEnabled(), "exclusion was not removed once")
end
-- Save conditions writes the drawn conditions only: values changed since the page was drawn stay.
local db = M.EnsureDB()
local base = { player = db.player.width, target = db.target.width }
assert(V.Replace(db, { version = 1, entries = {
    { name = "A", conditions = { display = { minWidth = 1 } }, patch = { { path = { "player", "width" }, value = 251 } } },
    { name = "B", conditions = {}, patch = { { path = { "target", "width" }, value = 273 } } },
} }))
assert(mw:Select("profiles")) Settle()
Control("variant.select")._msuf2OnValueChanged("A") Settle()
for unit, width in pairs({ player = 306, target = 317 }) do
    assert(mw:Select("uf_" .. unit)) Settle()
    M.UnitFrameSize.Write({ key = unit }, "w", width) Settle()
end
assert(mw:Select("profiles")) Settle()
local where = V.Context(db).location
Control("variant.condition.context")._msuf2OnValueChanged(where) Settle()
db.target.width = 318 -- a write no history step has captured
Control("variant.conditions.save"):Click() Settle()
local function Saved(name) return V.Find(db, name).patch[1].value end
assert(db.player.width == 306 and db.target.width == 318, "save conditions reverted settings changed on their own pages")
V.Restore()
assert(Saved("A") == 306 and Saved("B") == 318, "save conditions reverted the saved variant values")
assert(db.player.width == base.player and db.target.width == base.target, "save conditions changed the base profile")
assert(V.Find(db, "A").conditions.context == where and V.Find(db, "A").conditions.display.minWidth == 1,
    "save conditions lost a condition")
assert(V.Replace(db, db.profileVariants)) Settle()
-- A value tried and put back is the newest one.
assert(mw:Select("uf_target")) Settle()
for _, width in ipairs({ 330, 318 }) do M.UnitFrameSize.Write({ key = "target" }, "w", width) Settle() end
assert(mw:Select("profiles")) Settle()
Control("variant.conditions.save"):Click() Settle()
assert(db.target.width == 318 and Saved("B") == 318, "save conditions brought back a value that was only tried")
-- A drawn variant that is gone, or a list that became unreadable, is refused instead of put back.
local gone = table.remove(db.profileVariants.entries, 1)
Control("variant.conditions.save"):Click() Settle()
assert(not V.Find(db, "A") and V.Find(db, "B"), "save conditions brought a deleted variant back")
table.insert(db.profileVariants.entries, 1, gone)
db.profileVariants.version = 99
db.player.width = 333
Control("variant.conditions.save"):Click() Settle()
assert(db.profileVariants.version == 99 and Saved("A") == 306, "save conditions changed unreadable variants")
db.profileVariants.version = 1
-- The display section replaces the list, too: a setting still waiting for its refresh stays. Drawing saves nothing.
local function Waiting()
    assert(V.Replace(db, { version = 1, entries = { { name = "A", conditions = {},
        patch = { { path = { "general", "anchorToCooldown" }, value = false } } } } }))
    M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
    Control("display.variant")._msuf2OnValueChanged("A") Settle()
    assert(mw.core.SetCooldownAnchorEnabled(true, false))
    assert(M.ProfileVariantPage.ReadSchema() and Saved("A") == false, "drawing the page saved a value")
end
Waiting()
Control("display.save"):Click() Settle()
assert(db.general.anchorToCooldown == true and Saved("A") == true, "the display condition dropped a waiting setting")
Waiting()
assert(mw.core.ProfileWorkbench.BeginDisplayLayout("Panel") and V.CancelRecording()) Settle()
assert(db.general.anchorToCooldown == true and Saved("A") == true, "a new display variant dropped a waiting setting")
Waiting()
Control("variant.values.edit"):Click() Settle()
assert(V.RecordingName() == "A" and db.general.anchorToCooldown == true, "recording began with an old value")
-- The bar of the recording stays without the menu: a refusal is in the header while the window shows, else in the chat.
do
    local combat, chat, show = env.InCombatLockdown, env.print, M.ShowStatusFeedback
    for _, open in ipairs({ true, false }) do
        if not open then M.HideSlashMenuAndMinibar(mw.win) Settle() end
        env.InCombatLockdown = function() return true end
        for button, reason in pairs({ save = "profile variants cannot be edited in combat", cancel = "Not available in combat." }) do
            local said, shown = {}, {}
            env.print = function(text) said[#said + 1] = text end
            M.ShowStatusFeedback = function(text) shown[#shown + 1] = text end
            assert(bar[button]:IsVisible(), "the recording lost its " .. button .. " button")
            bar[button]:Click()
            env.print, M.ShowStatusFeedback = chat, show
            assert(#shown == (open and 1 or 0) and #said == (open and 0 or 1), ("%s refused in combat, menu %s: %d header, %d chat")
                :format(button, open and "open" or "closed", #shown, #said))
            assert((shown[1] or said[1]):find(open and reason or M.Tr(reason), 1, true), button .. " refused with: " .. (shown[1] or said[1]))
        end
        env.InCombatLockdown = combat
    end
    assert(V.RecordingName() == "A", "a refusal ended the recording")
    assert(M.Open("profiles") ~= false) Settle()
end
assert(V.SaveRecording()) Settle()
assert(db.general.anchorToCooldown == true and Saved("A") == true, "recording dropped a waiting setting")
assert(V.Replace(db, valid)) Settle()
-- Inserting the first review must leave all open editors bound to their unsaved values.
do
    local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = codec.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    assert(V.Replace(db, { version = 1, entries = {
        { name = "Caves", conditions = { context = "party", display = { minWidth = 100 } }, patch = {} },
    } }))
    M.ProfileVariantPage.Refresh(M.cache.profiles.context) Settle()
    local page = M.cache.profiles
    assert(M.Widgets.EnsureSectionContent(page.sections.profiles_io))
    local metrics = M.GetContentMetrics
    local otherWidth = M.ProfilesLayoutWidth(metrics() - 32) == 760 and 1468 or 827
    local function Resize(other)
        M.GetContentMetrics = other and function() return otherWidth, 900 end or metrics
        assert(M.SelectPage("profiles")) Settle()
        return M.cache.profiles
    end
    local other = Resize(true)
    assert(other ~= page and Resize(false) == page)
    local function ReviewCard(owner)
        local body = assert(owner.sections.workbench_review, "review missing on retained layout")
        local card = body._msuf2CollapsibleEntry
        assert(card.outer:IsShown() and not card.outer._msuf2FlowHidden)
        for _, list in ipairs({ card.builder.layoutEntries, card.builder.collapsibles }) do
            local seen = 0
            for index, entry in ipairs(list) do
                if entry.sectionId == "workbench_review" then
                    seen = seen + 1
                    assert(entry == card and list[index - 1].sectionId == "profiles_unit_selection")
                end
            end
            assert(seen == 1, "review must occupy exactly one slot")
        end
        return card
    end
    local function Type(path, text)
        local box = Control(path)
        box:SetText(text)
        MW.FireScript(box, "OnTextChanged", true)
    end
    local function Draft()
        assert(Control("variant.select"):GetValue() == "Caves" and Control("variant.name"):GetText() == "Outdoors")
        assert(Control("variant.condition.context"):GetValue() == "solo" and Control("variant.condition.dark"):GetValue() == "off")
        assert(Control("variant.condition.hotkey"):GetValue() == 3 and not Control("variant.enabled"):GetChecked())
        if arg[6] == "specs" then assert(Control("variant.spec.1"):GetChecked()) end
        if flavor == "Forever" then assert(Control("variant.condition.input.mode"):GetValue() == "gamepad") end
        assert(Control("sync.group.name"):GetText() == "Team" and Control("display.name"):GetText() == "Desk")
        assert(V.Find(db, "Caves").conditions.context == "party")
    end
    local width = db.player.width
    db.player.width = width + 12
    local text = assert(mw.core.PublicGlobals.MSUF_ExportSelectionToString("all"))
    db.player.width = width
    Control("variant.condition.context")._msuf2OnValueChanged("solo")
    Control("variant.condition.dark")._msuf2OnValueChanged("off")
    Control("variant.condition.hotkey")._msuf2OnValueChanged(3)
    Control("variant.enabled"):Click()
    if arg[6] == "specs" then Control("variant.spec.1"):Click() end
    if flavor == "Forever" then Control("variant.condition.input.mode")._msuf2OnValueChanged("gamepad") end
    Type("variant.name", "Outdoors")
    Type("display.name", "Desk")
    Type("sync.group.name", "Team")
    Type("import.export.buffer", text)
    Settle()
    Draft()
    mw.core.Util.InCombat("PLAYER_REGEN_DISABLED")
    assert(not M.ProfileWorkbenchUI.ReviewImport(text) and not page.sections.workbench_review)
    mw.world.widgets:SetCombat(true)
    assert(not M.ProfileWorkbenchUI.ReviewImport(text) and not page.sections.workbench_review)
    mw.world.widgets:SetCombat(false)
    mw.core.Util.InCombat("PLAYER_REGEN_ENABLED")
    local builder = page.sections.profiles_io._msuf2CollapsibleEntry.builder
    local layout, passes = builder.RelayoutCollapsibles, 0
    function builder:RelayoutCollapsibles(...)
        passes = passes + 1
        return layout(self, ...)
    end
    Control("import.review"):Click()
    builder.RelayoutCollapsibles = layout
    Settle()
    assert(M.ProfileWorkbenchUI.HasReview() and page == M.cache.profiles)
    Draft()
    local first = ReviewCard(page)
    assert(not other.sections.workbench_review, "built review on a hidden layout")
    Control("review.none"):Click() Settle()
    assert(Resize(true) == other and M.ProfileWorkbenchUI.HasReview())
    local second = ReviewCard(other)
    assert(not Control("review.apply"):IsEnabled(), "resize reset the selection")
    assert(Resize(false) == page and ReviewCard(page) == first)
    assert(not Control("review.apply"):IsEnabled() and Control("import.export.buffer"):GetText() == text)
    Draft()
    assert(passes == 1, "first review performed " .. passes .. " layouts")
    local count = #page.refreshers
    Type("import.export.buffer", "") Settle()
    assert(not M.ProfileWorkbenchUI.HasReview() and not first.outer:IsShown())
    assert(Resize(true) == other and not second.outer:IsShown() and second.outer._msuf2FlowHidden)
    assert(Resize(false) == page)
    Type("import.export.buffer", text) Settle()
    for i = 1, 2 do
        Control("import.review"):Click() Settle()
        assert(M.ProfileWorkbenchUI.HasReview() and ReviewCard(page) == first and #page.refreshers == count)
        Draft()
        assert(Resize(true) == other and ReviewCard(other) == second and Control("review.apply"):IsEnabled())
        assert(Resize(false) == page and ReviewCard(page) == first)
        Draft()
    end
    Control("variant.conditions.save"):Click() Settle()
    local saved = V.Find(db, "Caves")
    assert(saved.conditions.context == "solo" and saved.conditions.dark == false and saved.conditions.manual)
    assert(saved.hotkey == 3 and saved.enabled == false and saved.conditions.display.minWidth == 100)
    if arg[6] == "specs" then assert(saved.conditions.specs["71"]) end
    if flavor == "Forever" then assert(saved.conditions.inputMode == "gamepad") end
    Type("variant.name", "Stale")
    Control("variant.condition.context")._msuf2OnValueChanged("raid")
    assert(V.Replace(db, { version = 1, entries = { { name = "Caves", conditions = { context = "world" }, patch = {} } } }))
    M.RequestRefresh(page.context, "profiles-change") Settle()
    assert(Control("variant.condition.context"):GetValue() == "world" and Control("variant.name"):GetText() == "")
    Type("variant.name", "Old profile")
    Control("variant.condition.context")._msuf2OnValueChanged("raid")
    account.profiles.Player.profileVariants = mw.core.ProfileFields.Copy(db.profileVariants)
    assert(mw.core.PublicGlobals.MSUF_SwitchProfile("Player"))
    M.RequestRefresh(page.context, "profiles-change") Settle()
    assert(Control("variant.condition.context"):GetValue() == "world" and Control("variant.name"):GetText() == "")
    assert(not M.ProfileWorkbenchUI.HasReview() and not first.outer:IsShown())
    local switched = Resize(true).sections.workbench_review
    assert(not switched or not switched._msuf2CollapsibleEntry.outer:IsShown())
    Resize(false)
end
print("PASS profile variant page reuse and editor lifecycle " .. flavor .. " " .. (arg[5] or "enUS") .. " specs=" .. #M.GetProfileSpecializations())
