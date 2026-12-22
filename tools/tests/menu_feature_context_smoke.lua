local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().InstallNativeUnitInputs(world)
        local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
        world.env.C_EncodingUtil = codec.New()
        world.env.Enum.CompressionMethod, world.env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    end }, arg[3])
local M, core = mw.M, mw.core
local checks = 0
local function Check(ok, why)
    checks = checks + 1
    assert(ok, why .. "\n" .. table.concat(mw.world.reported, "\n"))
end
local function Settle()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    M.Theme.StopAllMenuAnimations()
end
local function Select(page)
    Check(mw:Select(page) ~= false, "page did not open: " .. page)
    Settle()
end
local function Control(page, suffix)
    -- The closed Import & Export section builds its cards on its first open; a review rebuilds the page.
    if page == "profiles" then M.Widgets.EnsureSectionContent(M.cache.profiles.sections.profiles_io) end
    for _, widget in ipairs(M.cache[page].searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:sub(-#suffix) == suffix then return widget end
    end
    error("control missing: " .. page .. " " .. suffix)
end
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local enable = { controlId = "menu2.uf_player.unit.basics.enable_now", settingKey = "player.enabled" }
Check(M.Search._CoreAPI.OpenSearchTarget("uf_player", "Enable", nil, nil, nil, enable) and M.activeKey == "uf_editor",
    "search did not reveal the player enable row in the editor")
Settle()
local ui = Rows.Open(mw, "player")
local width = ui.unitEditorWidgets[ui.inspectedSetting.key]
Check(width ~= nil, "physical player enable not discoverable")
local db = M.EnsureDB()
local factory = assert(core.ProfileFields.CopySnapshot(db))
core.MSUF_CreateFactoryDefaultProfile = function() return assert(core.ProfileFields.CopySnapshot(factory)) end
core.PublicGlobals.MSUF_CreateFactoryDefaultProfile = core.MSUF_CreateFactoryDefaultProfile
db.player.enabled = not factory.player.enabled
Check(ui.scope == "player" and ui.inspectedSetting.savedKey == enable.settingKey, "setting row captured wrong owner")
local inspection = core.ProfileWorkbench.InspectSetting(enable.settingKey)
Check(inspection.effective == db.player.enabled and inspection.default == factory.player.enabled, "inspection values differ")
local menuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
-- Native tooltip methods needed by the real OnEnter chain.
function mw.env.GameTooltip:SetOwner(owner) self.owner = owner end
function mw.env.GameTooltip:AddLine() end
menuWorld.FireScript(width, "OnEnter")
local detailsExposed = false
for _, record in ipairs(M.RuntimeControlCatalog.GetRecords()) do
    if record.pageKey == "menu_chrome" and record.label == "Details" then detailsExposed = true end
end
Check(not detailsExposed, "hover still exposes the retired Details action")
Check(db.player.enabled ~= factory.player.enabled, "hovering a setting changed its value")
Check(core.ProfileWorkbench.Revert(inspection), "profile workbench could not revert the selected setting")
Settle()
Check(db.player.enabled == factory.player.enabled, "workbench revert did not restore only selected setting")
Check(core.ProfileWorkbench.InspectSetting("unknown.invalid") == nil, "unknown owner was interpreted as profile data")
Select("profiles")
local input = Control("profiles", "import.export.buffer")
local reviewButton = Control("profiles", "import.review")
local reviewDeclaration = reviewButton._msuf2ControlSchema
Check(reviewDeclaration.setting == nil and reviewDeclaration.ephemeralReason
    and reviewDeclaration.ephemeralReason:find("review draft", 1, true), "import review lacks its explicit draft-only schema reason")
Check(reviewDeclaration.writes.menuState and #reviewDeclaration.writes.keys == 0 and #reviewDeclaration.writes.patterns == 0,
    "import review declares a profile mutation")
local beforeReview = assert(core.ProfileWorkbench.Snapshot())
local candidate = assert(core.ProfileFields.CopySnapshot(beforeReview.core))
candidate.player.width = candidate.player.width + 25
local harness = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
input:SetText(harness.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "all", payload = candidate }))
reviewButton:Click()
Settle()
Check(M.ProfileWorkbenchUI.HasReview(), "real encoded import failed to prepare its review")
Check(core.ProfileFields.Equal(beforeReview, assert(core.ProfileWorkbench.Snapshot())), "preparing import review changed the profile")
input = Control("profiles", "import.export.buffer")
local reviewed, oldReview = nil, core.ProfileWorkbench.ReviewImport
core.ProfileWorkbench.ReviewImport = function(text)
    reviewed = text
    local snapshot = assert(core.ProfileWorkbench.Snapshot())
    snapshot.core.player.width = factory.player.width + 44
    return core.ProfileWorkbench.ReviewSnapshot(snapshot, "menu test")
end
input:SetText("shared import buffer")
Control("profiles", "import.review"):Click()
Settle()
Check(reviewed == "shared import buffer", "review did not use the original import field")
Check(Control("profiles", "review.apply") ~= nil, "inline selective review is missing")
local oldApply = Control("profiles", "review.apply")
local commits, commitReview = 0, core.ProfileWorkbench.CommitReview
core.ProfileWorkbench.CommitReview = function() commits = commits + 1 return true end
Control("profiles", "import.create.new.mode"):Click()
Settle()
Check(M.profileImportCreateNew == true, "new-profile mode did not select")
Check(not Control("profiles", "import.review"):IsEnabled(), "selective current-profile review enabled for new-profile import")
Check(not M.ProfileWorkbenchUI.HasReview(), "mode change retained an old current-profile review")
oldApply:Click()
Check(commits == 0, "stale review applied after new-profile mode selection")
Check(M.ProfileWorkbenchUI.ReviewImport("new profile text") == false, "new-profile mode prepared a current-profile review")
Control("profiles", "import.create.new.mode"):Click()
Settle()
Check(Control("profiles", "import.review"):IsEnabled(), "current-profile review did not re-enable")
Control("profiles", "import.review"):Click()
Settle()
oldApply = Control("profiles", "review.apply")
input = Control("profiles", "import.export.buffer")
input:SetText("changed import string")
assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().FireScript(input, "OnTextChanged", true)
Check(not M.ProfileWorkbenchUI.HasReview(), "editing the import string retained its old review")
oldApply:Click()
Check(commits == 0, "stale review applied after editing its source string")
Check(M.profileImportString == "changed import string", "canceling review discarded typed import text")
Control("profiles", "import.review"):Click()
Settle()
Control("profiles", "review.apply"):Click()
Settle()
Check(commits == 1, "fresh current-profile review did not apply once")
Control("profiles", "import.review"):Click()
Settle()
oldApply = Control("profiles", "review.apply")
local previousName = mw.env.MSUF_ActiveProfile
mw.env.MSUF_GlobalDB.profiles["Review other profile"] = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
-- A running status icon test ends with the profile it was started in and never reaches a synced one.
local account = mw.env.MSUF_GlobalDB
account.global.profileSyncGroups = { { name = "Frames", modules = { unitframes = true }, exclude = {},
    members = { [previousName] = true, ["Review other profile"] = true } } }
core.ProfileSync.Activate(true)
M.EnsureDB().player.stateIconsTestMode = true
-- Removing a sync group flushes pending edits before there is a profile switch.
do
    local source, other = M.EnsureDB(), account.profiles["Review other profile"]
    local groups = core.ProfileSync.GetGroups()
    source.general.stateIconsTestMode = true
    source.player.width = source.player.width + 3
    Check(core.ProfileSync.Replace({}), "could not remove the sync group")
    Check(source.player.stateIconsTestMode and source.general.stateIconsTestMode, "unsync stopped the active preview")
    Check(other.player.width == source.player.width, "unsync dropped a pending width change")
    Check(other.player.stateIconsTestMode ~= true and other.general.stateIconsTestMode ~= true, "unsync copied a status preview")
    Check(core.ProfileSync.Replace(groups), "could not restore the sync group")
    Check(core.ProfileSync.Flush(true), "full sync failed")
    Check(other.player.stateIconsTestMode ~= true and other.general.stateIconsTestMode ~= true, "full sync copied a status preview")
    Check(source.player.stateIconsTestMode and source.general.stateIconsTestMode, "full sync stopped the active preview")
end
Control("profiles", "active.profile.select")._msuf2OnValueChanged("Review other profile")
Settle()
Check(mw.env.MSUF_ActiveProfile == "Review other profile", "active-profile picker did not switch its target")
Check(account.profiles[previousName].player.stateIconsTestMode ~= true, "the status icon test stayed on in the profile left")
Check(M.EnsureDB().player.stateIconsTestMode ~= true, "the status icon test reached the synced profile")
account.global.profileSyncGroups = nil
core.ProfileSync.Activate(true)
Check(not M.ProfileWorkbenchUI.HasReview(), "profile switch retained old import review")
oldApply:Click()
Check(commits == 1, "review applied to a different active profile")
Control("profiles", "active.profile.select")._msuf2OnValueChanged(previousName)
Settle()
-- Copy current takes its snapshot before it changes the active profile.
do
    local source = M.EnsureDB()
    source.general.stateIconsTestMode, source.player.stateIconsTestMode = true, true
    Check(core.PublicGlobals.MSUF_CopyProfile(previousName, "Stored copy"), "copy without switching failed")
    Check(source.general.stateIconsTestMode and source.player.stateIconsTestMode, "copying stopped the active preview")
    local stored = account.profiles["Stored copy"]
    Check(stored.general.stateIconsTestMode ~= true and stored.player.stateIconsTestMode ~= true, "stored copy kept a status preview")
    local inputName = Control("profiles", "draft.create.copy.name")
    inputName:SetText("Menu copy")
    menuWorld.FireScript(inputName, "OnTextChanged", true)
    Settle()
    Control("profiles", "profile.copy.current"):Click()
    Settle()
    Check(mw.env.MSUF_ActiveProfile == "Menu copy", "copy current did not switch profiles")
    local copy = M.EnsureDB()
    Check(copy.general.stateIconsTestMode ~= true and copy.player.stateIconsTestMode ~= true, "copy current activated a status preview")
    Check(copy.player.width == source.player.width, "copy lost the ordinary unit setting")
    Control("profiles", "active.profile.select")._msuf2OnValueChanged(previousName)
    Settle()
end
-- Restore points, exported strings and variants hold settings, not the status preview that runs while they are made.
do
    local W, V, public = core.ProfileWorkbench, core.ProfileVariants, core.PublicGlobals
    local function Running(db)
        return db.general and db.general.stateIconsTestMode == true or db.player.stateIconsTestMode == true
    end
    local function Preview(on)
        local db = M.EnsureDB()
        db.general.stateIconsTestMode, db.player.stateIconsTestMode = on, on
        return db
    end
    local db = Preview(true)
    local saved, point = W.Checkpoint("Preview")
    local external, text = public.MSUF_ExportExternal(mw.env.MSUF_ActiveProfile)
    Check(saved and external, "the running preview blocked the restore point or the export")
    local exports = { external = text, all = public.MSUF_ExportSelectionToString("all"),
        unitframe = public.MSUF_ExportSelectionToString("unitframe"),
        unitselection = public.MSUF_ExportSelectionToString("unitselection", { player = true }) }
    Check(Running(db), "saving a copy stopped the active preview")
    for kind, export in pairs(exports) do
        local decoded = assert(public.MSUF_TryDecodeCompactString(export))
        Check(not Running(decoded.payload), "the export " .. kind .. " carries the running status preview")
    end
    Preview(false)
    Check(W.Restore(point), "the restore point was refused")
    Check(not Running(M.EnsureDB()), "restoring a version switched the status preview on")
    -- Versions, strings and variants of earlier versions can hold it.
    local old = assert(core.ProfileFields.CopySnapshot(M.EnsureDB()))
    old.player.stateIconsTestMode, old.player.width = true, 317
    Check(public.MSUF_ImportFromString(harness.Literal({ addon = "MSUF", fmt = 2, schema = 600, kind = "all", payload = old })),
        "the older string was refused")
    Check(M.EnsureDB().player.width == 317 and not Running(M.EnsureDB()), "an older string switched the status preview on")
    W.Points()[1].snapshot.core.player.stateIconsTestMode = true
    Check(W.Restore(W.Points(true)[1].id) and not Running(M.EnsureDB()), "an older version switched the status preview on")
    db = M.EnsureDB()
    db.profileVariants = { version = 1, entries = { { name = "Preview", enabled = true, hotkey = 1, conditions = {},
        patch = { { path = { "player", "stateIconsTestMode" }, value = true }, { path = { "player", "width" }, value = 251 } } } } }
    mw.env.MSUF_ToggleProfileVariant(1)
    Settle()
    Check(db.player.width == 251 and not Running(db), "an older variant switched the status preview on")
    mw.env.MSUF_ToggleProfileVariant(1)
    Settle()
    -- A preview that is switched on while a variant is edited, in a profile that never used it, is no edit of the variant.
    db.player.stateIconsTestMode = nil
    Check(V.BeginRecording("Preview"), "the variant could not be edited")
    db.player.stateIconsTestMode, db.player.height = true, 44
    Check(V.SaveRecording(), "the edited variant could not be saved")
    for _, field in ipairs(V.Find(db, "Preview").patch) do
        Check(field.path[2] == "width" or field.path[2] == "height", "the variant recorded the status preview")
    end
    db.profileVariants = nil
    Settle()
end
core.ProfileWorkbench.CommitReview, core.ProfileWorkbench.ReviewImport = commitReview, oldReview
local opened = M.Search._CoreAPI.OpenSearchTarget("profile_tools", "Review accessibility changes", nil, nil, nil, {
    controlId = "menu2.profile.tools.profiles.accessibility.review", sectionId = "workbench_accessibility" })
Check(opened and M.activeKey == "opt_colors", "color review did not move to Colors")
Settle()
Control("opt_colors", "accessibility.review"):Click()
Settle()
Check(Control("opt_colors", "accessibility.review.apply") ~= nil, "Colors lacks its own inline review")
for _, record in ipairs(M.RuntimeControlCatalog.GetRecords()) do
    if record.controlId:find("profile.tools", 1, true) then
        Check(not record.collision, "moved controls collide across cached owners: " .. record.controlId)
    end
end
local em = assert(core.PublicGlobals.MSUF_EM2)
em.Focus.SetSelection("player", "frame", nil, { menu = false })
local cfg = em.Registry.Get("player")
local external, oldExternal, externalCalls = em.ExternalElements, cfg.externalPublicElement, 0
local oldOpenSettings = external.OpenSettings
cfg.externalPublicElement = true
external.OpenSettings = function() externalCalls = externalCalls + 1 return true end
Check(em.Focus.OpenFullSettings(), "ordinary external settings entry failed")
Check(externalCalls == 1, "ordinary external settings entry lost its owner route")
external.OpenSettings, cfg.externalPublicElement = oldOpenSettings, oldExternal
local called = false
M.RegisterSearchTargetResolver("closed-test", function() called = true end)
local closing = M.EnsureDB()
closing.general.stateIconsTestMode, closing.target.stateIconsTestMode = true, true
closing.profileVariants = { version = 1, entries = { { name = "Closing", conditions = {}, patch = {} } } }
Check(core.ProfileVariants.BeginRecording("Closing"), "the variant could not be edited")
M.frame:Hide()
Check(closing.general.stateIconsTestMode == false and closing.target.stateIconsTestMode == false, "menu exit kept a status preview")
Check(not M.Search._CoreAPI.OpenSearchTarget("profiles", "Profile"), "closed menu unexpectedly navigated")
Check(not called, "closed menu resolver changed selection")
Check(core.ProfileVariants.CancelRecording(), "the variant editing could not be canceled")
Check(closing.general.stateIconsTestMode ~= true and closing.target.stateIconsTestMode ~= true,
    "the end of the variant editing brought back the status preview that the menu had ended")
M.EnsureDB().player.stateIconsTestMode = true
mw.world:FireEvent("PLAYER_LOGOUT")
Check(account.profiles[previousName].player.stateIconsTestMode ~= true, "a reload saved the running status icon test")
print("menu_feature_context_smoke: " .. flavor .. " passed " .. checks .. " checks")
