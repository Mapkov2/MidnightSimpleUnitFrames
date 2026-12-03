-- Saved tour lifecycle: active undo survives reload; abandoned snapshots expire.
local root = assert(arg[1]):gsub("/$", "")
local now = 2000000000
local function Boot(saved)
    local env = setmetatable({ MSUF_GlobalDB = { global = { guidedTour6 = saved } }, time = function() return now end }, { __index = _G })
    env._G = env
    local core = { ExportPublic = function() end, FirstLoad6 = {} }
    function core.FirstLoad6.ResolveLiveGlobalDB() return env.MSUF_GlobalDB, true end
    local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/State/MSUF_GuidedTour.lua"))
    setfenv(chunk, env)("MidnightSimpleUnitFrames", core)
    return core.GuidedTour6, env
end
local tour, env = Boot()
local snapshot = { general = { slashMenuScale = 0.8 }, player = { enabled = false } }
assert(tour:Start("Old profile", "menu_basics", snapshot))
assert(tour:GetRestorePoint() == snapshot and tour:MarkRestorePointUsed(true))
assert(tour:MarkRestorePointUsed(false) and tour:GetRestorePoint() == snapshot, "active undo lost its restore point")
local saved = env.MSUF_GlobalDB.global.guidedTour6
local reloaded = Boot(saved)
assert(reloaded:Resume() and reloaded:GetRestorePoint() == snapshot, "fresh active tour did not survive reload")
assert(reloaded:MarkRestorePointUsed(true))
assert(reloaded:Dismiss())
assert(reloaded:GetRestorePoint() == nil, "dismissed tour retained the full profile")
assert(saved.restorePointCreatedAt == nil and saved.restorePointUsedAt == nil, "dismiss retained snapshot metadata")
for _, status in ipairs({ "inactive", "dismissed", "completed", "active" }) do
    local legacy = { revision = 1, status = status, restorePoint = snapshot,
        restorePointCreatedAt = now - 31 * 86400, restorePointUsedAt = now - 30 * 86400,
        currentStageId = "edit_mode", preferences = { keep = false }, cursors = { old = { controlIndex = 2 } } }
    local loaded = Boot(legacy)
    assert(loaded:GetRestorePoint() == nil, status .. " stale snapshot survived load")
    assert(loaded:GetState().preferences.keep == false and loaded:GetCursor("old").controlIndex == 2,
        "snapshot cleanup changed old tour progress")
end
local malformed = Boot({ revision = 1, status = "active", restorePoint = snapshot })
assert(malformed:GetRestorePoint() == nil, "undated legacy snapshot has unbounded retention")
local late, lateEnv = Boot()
lateEnv.MSUF_GlobalDB = { global = { guidedTour6 = { revision = 1, status = "active",
    restorePoint = snapshot, restorePointCreatedAt = now - 31 * 86400 } } }
assert(late:GetRestorePoint() == nil, "late SavedVariables bind retained a stale snapshot")
print("guided_tour_restore_retention_smoke: active undo/reload retained; dismiss and stale load released snapshots")

local World = dofile(root .. "/tools/tests/menu_core_world.lua")
local flavor = arg[2] or "Mainline"
local world = World.Open(root, flavor, { beforeCore = World.InstallNativeUnitInputs,
    clientScriptBindings = true, tocMetadata = true, nativeButtonLifecycle = true })
local M, db = world.M, world.env.MSUF_DB
assert(M.Open("home"))
local runtime = M._guidedTourRuntime

local function OpenStage(id, page, scope, part)
    assert(M.StartGuidedTour({ stageId = id, setupArea = "all", mode = "complete" }), id)
    assert(M.activeKey == page and M.GetGuidedTourCurrentPage() == page, id .. " opened the wrong page")
    local ui = M.cache[page].editorUI
    if scope then
        assert(ui and ui.scope == scope and ui.inspectedKey == part, id .. " opened the wrong frame part")
        -- Client anchors provide these dimensions. The offline frame harness needs explicit sizes.
        ui.body:SetSize(1250, 540)
        ui.inspectorPanel:SetSize(380, 470)
        ui:Layout()
        ui:RefreshSelection()
    end
    M.RefreshGuidedTourChrome("test")
    local control = runtime.controlEmphasisWidget
    assert(not runtime.manualAway and control and control:IsVisible(), id .. " did not highlight a visible setting")
    return control, ui
end

local enabled = OpenStage("uf_player", "uf_editor", "player", "Whole frame")
local previous = db.player.enabled
local allowed, reason = M.RunGuidedTourStep("next")
assert(not allowed and reason == "guided_setting_change_required", "tour accepted a setting before interaction")
World.FireScript(enabled, "OnClick", "LeftButton")
assert(runtime.touchedSignature and db.player.enabled ~= previous, "clicking the editor toggle did not advance guided setup")
World.FireScript(enabled, "OnClick", "LeftButton")
assert(db.player.enabled == previous and M.RunGuidedTourStep("next"), "guided setup did not accept the real setting click")

local _, ui = OpenStage("uf_player_portrait", "uf_editor", "player", "Portrait")
M.EditorPilot.Open("target", "Portrait")
M.RefreshGuidedTourChrome("test")
assert(runtime.manualAway, "switching frames on the same editor page was missed")
assert(M.ResumeGuidedTour() and ui.scope == "player" and ui.inspectedKey == "Portrait", "resume did not restore the guided frame and part")
OpenStage("gf_party_hp_text", "gf_editor", "party", "Health text")
OpenStage("classpower", "uf_editor", "player", "Class resource")
OpenStage("opt_bars", "uf_editor", "all frames", "Health")
OpenStage("opt_fonts", "opt_fonts")

local targetWidth, raidEnabled = db.target.width, db.gf_raid.enabled
for _, example in ipairs({
    { "unit_copy_open", "uf_editor", "player", "Whole frame" },
    { "unit_copy_all", "uf_editor", "player", "Whole frame", "menu2.uf_editor.unit.copy.categories.all" },
    { "unit_copy_apply", "uf_editor", "player", "Whole frame", "menu2.uf_editor.unit.copy.run" },
    { "group_copy_open", "gf_editor", "party", "Whole group" },
    { "group_copy_all", "gf_editor", "party", "Whole group", "menu2.gf_editor.group.copy.categories.all" },
    { "group_copy_apply", "gf_editor", "party", "Whole group", "menu2.gf_editor.group.copy.target.raid" },
}) do
    local control, editor = OpenStage(unpack(example))
    if example[5] then
        assert(control._msuf2ControlSchema.id == example[5], "wrong guided copy action for " .. example[1])
    else
        assert(control == editor.headerAction, "tour did not highlight the visible Copy action")
    end
end
assert(db.target.width == targetWidth and db.gf_raid.enabled == raidEnabled, "opening Copy stages modified user settings")
print("guided_tour_restore_retention_smoke: " .. flavor .. " editor tour navigation, interaction, resume and copy targets passed")
