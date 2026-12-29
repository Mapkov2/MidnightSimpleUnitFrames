-- Real first-open navigation input: pending feedback precedes all search work.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { open = false, clientScriptBindings = true })
local M, env = mw.M, mw.env
local palettes, create = {}, M.CreateNavSearchPalette
M.CreateNavSearchPalette = function(...)
    local palette = create(...)
    palettes[#palettes + 1] = palette
    return palette
end
-- This smoke targets the regular dashboard after onboarding.
M.BuildFirstLoadDashboardScene = function() return false end
assert(M.Open("home") ~= false)
mw:RunTimers()
MenuWorld.FireVisibilityScripts(M.frame)
local box = M.nav.searchBox
local palette
for _, item in ipairs(palettes) do if item.searchBox == box then palette = item end end
assert(palette, "navigation suggestions were not created")
local clock, tick = 0, 0.05
env.debugprofilestop = function() clock = clock + tick; return clock end
local function Type(text)
    box:SetText(text)
    MenuWorld.FireScript(box, "OnTextChanged", true)
end
local function Drain()
    for _ = 1, 40 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end
local function Busy(indicator, expected, label)
    assert(indicator, label .. ": missing visible loading indicator")
    assert(indicator:IsShown() == expected, label .. ": wrong indicator visibility")
    assert(indicator.animation:IsPlaying() == expected, label .. ": wrong animation state")
end

Type("Zielbalken breiter machen")
for i = 1, 12 do
    mw.world.widgets:RunTimers(1)
    if palette.visibleResults[1] then break end
end
assert(M.searchResultsPending and palette.visibleResults[1] and palette.visibleResults[1].editKey == "target",
    "the direct edit shortcut waited for the full index")
local startEdit, opened = M.Search.StartEdit, nil
M.Search.StartEdit = function(key) opened = key return true end
Type("move player")
MenuWorld.FireScript(palette.rows[1], "OnClick")
assert(not opened, "stale preview opened on click")
for i = 1, 12 do
    mw.world.widgets:RunTimers(1)
    if palette.previewMode then break end
end
MenuWorld.FireScript(box, "OnEnterPressed")
assert(opened == "player", "Enter did not use the replacement preview")
opened = nil
Type("move target")
for i = 1, 12 do
    mw.world.widgets:RunTimers(1)
    if palette.previewMode then break end
end
MenuWorld.FireScript(palette.rows[1], "OnClick")
assert(opened == "target", "click did not open the preview")
M.Search.StartEdit = startEdit
Type("")
assert(not M.searchResultsPending and not palette.visibleResults[1], "the cancelled shortcut survived")
Type("castbar")
local spinner = palette.busyIndicator
Busy(spinner, true, "cold keystroke before timers")
assert(M.searchResultsPending and not M.Search.StaticIndex.IsDecoded(), "test warmed the index before feedback")
assert(palette.status:IsShown() and palette.status:GetText() == M.Tr("Searching settings..."), "pending label missing")
assert(spinner.animation.looping == "REPEAT", "loading animation must repeat")
local rotation = spinner.animation.animations[1]
assert(rotation.degrees == -360 and rotation.duration == 1, "loading circle must rotate continuously")
assert(M.Theme._menuAnimationGroups[spinner.animation], "animation must participate in menu shutdown")
assert(spinner:GetScript("OnUpdate") == nil, "loading indicator must not poll in Lua")
Type("font")
assert(palette.busyIndicator == spinner, "typing allocated another indicator")
Busy(spinner, true, "replacement query")
Drain()
assert(#M.searchResults > 0 and M.searchResultsQuery == "font", "latest query did not produce results")
Busy(spinner, false, "results ready")
local function EnterSetting(query, editorKey, scope, savedKey)
    assert(M.SelectPage("home"), "could not return home before immediate search")
    Type(query)
    MenuWorld.FireScript(box, "OnEnterPressed")
    Drain()
    assert(M.activeKey == editorKey, query .. " opened " .. tostring(M.activeKey) .. " instead of " .. editorKey)
    local editor = assert(M.cache[editorKey] and M.cache[editorKey].editorUI, query .. " did not build its editor")
    assert(editor.scope == scope and editor.inspectedSetting and editor.inspectedSetting.savedKey == savedKey,
        query .. " did not reveal " .. savedKey)
    Type("")
end
EnterSetting("player buff layer", "uf_editor", "player", "auras3.perUnit.player.layout.buffLayer")
EnterSetting("target debuff layer", "uf_editor", "target", "auras3.perUnit.target.layout.debuffLayer")
EnterSetting("externals layer", "gf_editor", "party", "gf_party.auras.externals.layer")
env.MSUF_DB.pettarget.enabled = false
EnterSetting("pet target offset x", "uf_editor", "pettarget", "pettarget.offsetX")
Type("zzzxqvvzzz")
Drain()
assert(#M.searchResults == 0, "no-result fixture unexpectedly matched")
Busy(spinner, false, "no matches")
Type("castbar")
MenuWorld.FireScript(box, "OnEscapePressed")
Busy(spinner, false, "escape")
Drain()
Busy(spinner, false, "cancelled callbacks")
Type("castbar")
Type("")
Busy(spinner, false, "empty query")
Drain()

env.MSUF_DB.general.reduceMotion = true
Type("castbar")
assert(spinner:IsShown() and not spinner.animation:IsPlaying(), "reduced motion must keep a static busy indication")
env.MSUF_DB.general.reduceMotion = nil
Type("font")
Busy(spinner, true, "motion restored")
M.HideSlashMenuAndMinibar(M.frame)
Busy(spinner, false, "closed menu")
Drain()
assert(M.MenuRuntime:PendingTaskCount() == 0, "closed menu retained search tasks")
assert(M.Open("home") ~= false)
Drain()
Type("castbar")
Busy(spinner, true, "reopened navigation")
M.MenuRuntime:Quiesce("combat", "PLAYER_REGEN_DISABLED")
Busy(spinner, false, "combat quiesce")
Drain()
M.IsConfigCombatLocked("PLAYER_REGEN_ENABLED")
M.MenuRuntime:Resume("test")

-- Example/Enter results use the same indicator, with enough space for text.
M.Search._CoreAPI.OpenSearchResults("castbar")
local view = assert(M.cache.search._msuf2SearchView)
Busy(view.busyIndicator, true, "full results pending")
local fullSpinner = view.busyIndicator
Drain()
Busy(fullSpinner, false, "full results ready")
Type("font")
Busy(spinner, true, "navigation over full page")
Busy(fullSpinner, true, "full page follows navigation")
palette:Hide()
Busy(spinner, false, "navigation click-off")
Busy(fullSpinner, true, "full page keeps searching after click-off")
Drain()
assert(not palette:IsShown() and M.searchResultsQuery == "font" and #M.searchResults > 0, "click-off lost the search or reopened the popup")
Busy(fullSpinner, false, "full page finished after click-off")
local oldButton = view.rows[1].button
M.Search.MarkIndexDirty()
MenuWorld.FireScript(oldButton, "OnClick")
assert(M.activeKey == "search" and box:GetText() == "font", "invalidation opened an obsolete full-page target")
Drain()
M.Search._CoreAPI.OpenSearchResults("castbar")
Drain()
assert(view.rows[1].button:IsShown(), "indicator displaced actual search results")
M.Search._CoreAPI.OpenSearchResults("font")
Busy(fullSpinner, true, "repeated full-page search")
assert(view.busyIndicator == fullSpinner, "full page allocated a repeated indicator")
Type("")
Busy(fullSpinner, false, "full page cleared query")
Drain()
M.Search._CoreAPI.OpenSearchResults("castbar")
Busy(fullSpinner, true, "full page restarted")
Type("x")
Busy(fullSpinner, false, "full page short query")
Drain()
M.Search._CoreAPI.OpenSearchResults("font")
Busy(fullSpinner, true, "full page before close")
M.HideSlashMenuAndMinibar(M.frame)
Busy(fullSpinner, false, "full page closed")
Drain()
assert(M.MenuRuntime:PendingTaskCount() == 0, "spinner left a timer after close")
-- The real debounced path and direct reads share three recent exact queries.
assert(M.Open("home") ~= false)
Drain()
local api = M.Search._CoreAPI
local function Query(text)
    Type(text)
    Drain()
    assert(M.searchResultsQuery == text and not M.searchResultsPending, "query did not settle")
    return M.searchResults
end
local first, second, third = Query("castbar"), Query("font"), Query("minimap")
assert(Query("castbar") == first and Query("minimap") == third, "the last three queries were not reused")
assert(Query("Castbar") ~= first, "a differently spelled query reused the result list")
assert(Query("castbar") == first, "a cache hit did not renew recency")
assert(Query("font") ~= second, "the fourth-most-recent query remained cached")

local textureRows = api.SearchPages("texture")
local bars
for _, row in ipairs(textureRows) do if row.key == "opt_bars" then bars = row break end end
assert(bars, "texture query fixture lost its Bars result")
local originalPage, score = M.activeKey, bars.score
M.activeKey = "opt_bars"
assert(api.SearchPages("texture") ~= textureRows and bars.score == score + 120, "origin page did not change ranking")
M.activeKey = originalPage
assert(api.SearchPages("texture") == textureRows and bars.score == score, "cache reused another page's rank metadata")

-- A synchronous cache hit can arrive while the other query has already scored some records.
api.MarkSearchIndexDirty()
api.GetSearchRecords()
Drain()
M.activeKey = "opt_bars"
local boosted = api.SearchPages("texture")
M.activeKey = originalPage
api.ScheduleSearchInputQuery(nil, "texture", false)
local state = M.Search._RenderContext.SEARCH_STATE
local function HasScoredBars()
    local job = state.request and state.request.job
    for _, row in ipairs(job and job.results or {}) do
        if row.key == bars.key and row.label == bars.label then return true end
    end
    return false
end
for _ = 1, 1000 do
    mw:RunTimers(1)
    if HasScoredBars() then break end
end
assert(HasScoredBars(), "fixture did not pause after scoring the shared record")
M.activeKey = "opt_bars"
assert(api.SearchPages("texture") == boosted, "interleaving fixture missed the cache")
M.activeKey = originalPage
Drain()
local settled = false
for _, row in ipairs(M.searchResults) do
    if row.key == bars.key and row.label == bars.label and row.score == score then settled = true break end
end
assert(settled, "a synchronous cache hit changed the suspended query ranking")

local font = Query("font")
M.InvalidateSearchLexicon()
assert(Query("font") ~= font, "a lexicon change reused cached results")
local empty = Query("zzzxqvvzzz")
assert(#empty == 0 and Query("zzzxqvvzzz") == empty, "a completed empty query did not reuse its result list")
M.RegisterSearchProvider("search-cache-test", function()
    return { { pageKey = "opt_bars", kind = "toggle", label = "zzzxqvvzzz" } }
end)
local fresh = Query("zzzxqvvzzz")
assert(fresh ~= empty and fresh[1] and fresh[1].key == "opt_bars", "an index change did not invalidate the cached query")
M.RegisterSearchProvider("search-cache-test", nil)

-- A section name can start or end with '>'. Only " > " separates the path.
do
    local rows = {}
    for i = 1, 3 do
        rows[i] = { pageKey = "opt_bars", kind = "toggle", label = "zzgroupbar option " .. i, section = "Goldstats" }
    end
    assert(M.RegisterSearchProvider("group-caption", function() return rows end))
    local function CheckGroup(name)
        local group = M.searchResults[2]
        assert(not M.searchResultsPending and group and group.sectionMembers and #group.sectionMembers == 3)
        assert(group.label == M.Format("%s (%d settings)", name, 3), group.label)
    end
    local function UpdateGroup(section, hint)
        for _, row in ipairs(rows) do row.section, row.hint = section, hint end
        assert(M.InvalidateSearchProvider("group-caption"))
        Drain()
    end
    Query("zzgroupbar")
    CheckGroup("Goldstats")
    for _, name in ipairs({ "<Goldstats>", ">", "Gold>", "Gold>Stats", "> Goldstats>" }) do
        UpdateGroup(name)
        CheckGroup(name)
    end
    UpdateGroup("Off > Quests and professions > Profession appearance remover")
    CheckGroup("Profession appearance remover")
    UpdateGroup("Gold  > Stats>")
    CheckGroup("Stats>")
    UpdateGroup("Other", "Interface > Nested > <Custom>")
    CheckGroup("<Custom>")
    UpdateGroup(nil, ">")
    assert(not M.searchResultsPending and #M.searchResults == 3, "an empty path must keep just the individual results")
    assert(M.RegisterSearchProvider("group-caption", nil))
end

-- No polling. A supplied result arriving after the empty result wakes the same query once.
local late = "nurzzlate456"
local function LateRows() return { { pageKey = "opt_bars", kind = "toggle", label = late } } end
assert(#Query(late) == 0 and not state.sliceTask, "an idle miss kept polling")
M.RegisterSearchProvider("late-result", LateRows)
Drain()
assert(M.searchResults[1] and M.searchResults[1].label == late and palette.visibleResults[1] == M.searchResults[1],
    "a provider arriving after the last key did not update the open suggestions")
palette:Hide()
M.RegisterSearchProvider("late-result", nil)
Drain()
assert(not palette:IsShown() and M.searchResultsQuery == late and #M.searchResults == 0, "a hidden palette reopened or kept a removed target")
-- A slow computer: the scan of the rows does not fit into one slice.
tick = 0.5
Type("target health")
for i = 1, 2000 do
    mw:RunTimers(1)
    if state.request and state.request.job and state.request.job.index > 1 then break end
end
local paused = assert(state.request and state.request.job, "did not enter sliced scoring")
tick = 0.05
palette:Hide()
MenuWorld.FireScript(box, "OnEditFocusGained")
assert(state.request and state.request.job == paused, "restoring focus restarted the same search")
Type(late)
MenuWorld.FireScript(palette.clickOff, "OnEvent", "GLOBAL_MOUSE_DOWN")
Drain()
assert(not palette:IsShown() and M.searchResultsQuery == late and not state.request, "outside click cancelled unfinished input")
-- Navigation away from More must not drop a live query or bring the page back.
api.OpenSearchResults(late)
assert(M.activeKey == "search")
M.SelectPage("home")
M.RegisterSearchProvider("late-result", LateRows)
Drain()
assert(M.activeKey == "home" and not palette:IsShown() and M.searchResults[1] and M.searchResults[1].label == late,
    "leaving the results page cancelled the header search or pulled the user back")
M.RegisterSearchProvider("late-result", nil)
Drain()
assert(#M.searchResults == 0 and not state.sliceTask, "background query retained the removed setting")
Type("")
M.RegisterSearchProvider("late-result", LateRows)
Drain()
assert(not state.request and not state.sliceQueued and M.searchResultsQuery == "", "cleared input came back")
M.RegisterSearchProvider("late-result", nil)

-- Quick switches are opt-in. The main row stays a normal navigation target.
local gameplay = M.AdvancedPage.Gameplay()
local timerBefore = gameplay.enableCombatTimer == true
local function CheckTimerEdit(enabled)
    local result = Query("move combat timer")[1]
    assert((result and result.editKey == "external:msuf_gameplay:combat_timer" or false) == enabled,
        "moving the timer used a stale enabled state")
end
CheckTimerEdit(timerBefore)
Query("combat timer")
local switch = assert(palette.rows[1]._msuf2SearchSwitch, "combat timer has no switch")
assert(switch:IsShown() and (gameplay.enableCombatTimer == true) == timerBefore, "typing changed a setting")
MenuWorld.FireScript(switch, "OnClick")
assert((gameplay.enableCombatTimer == true) ~= timerBefore and M.activeKey == "home", "quick switch did not apply in place")
Drain()
CheckTimerEdit(not timerBefore)
Query("combat timer")
MenuWorld.FireScript(switch, "OnClick")
Drain()
assert((gameplay.enableCombatTimer == true) == timerBefore, "could not undo the switch with another click")
Query("combat timer")
Type("font")
MenuWorld.FireScript(switch, "OnClick")
Drain()
assert((gameplay.enableCombatTimer == true) == timerBefore and not switch:IsShown(), "a stale button wrote into gameplay")
api.OpenSearchResults("combat timer")
Drain()
local fullSwitch = assert(view.rows[1].button._msuf2SearchSwitch, "missing switch on all results")
assert(fullSwitch:IsShown())
Query("combat timer")
MenuWorld.FireScript(switch, "OnClick")
Drain()
assert(fullSwitch._current == not timerBefore, "palette switch left the full page showing the wrong state")
palette:Hide()
MenuWorld.FireScript(fullSwitch, "OnClick")
Drain()
assert((gameplay.enableCombatTimer == true) == timerBefore, "full-page switch did not restore the timer")
local previousLock = M.IsConfigCombatLocked
M.IsConfigCombatLocked = function() return true end
MenuWorld.FireScript(fullSwitch, "OnClick")
M.IsConfigCombatLocked = previousLock
assert((gameplay.enableCombatTimer == true) == timerBefore, "switch ignored the combat edge")
MenuWorld.FireScript(fullSwitch, "OnClick")
Drain()
assert((gameplay.enableCombatTimer == true) ~= timerBefore, "full-page switch did not work")
MenuWorld.FireScript(fullSwitch, "OnClick")
Drain()
assert((gameplay.enableCombatTimer == true) == timerBefore)
M.SelectPage("home")
Type("")
Drain()

local opened = {}
M.SearchBridge.OpenSearchTarget = function(key, query, label, _, _, exactTarget)
    opened[#opened + 1] = { key = key, query = query, label = label, target = exactTarget }
end
local function EnterOpensSelection(input, suggestions)
    input:SetText("castbar")
    MenuWorld.FireScript(input, "OnTextChanged", true)
    Drain()
    assert(suggestions:MoveSelection(1), "fixture could not select a search result")
    local selected = assert(suggestions.visibleResults[2])
    local count = #opened
    MenuWorld.FireScript(input, "OnEnterPressed")
    MenuWorld.FireScript(input, "OnEnterPressed")
    Drain()
    local hit = opened[count + 1]
    assert(#opened == count + 1 and hit.key == selected.key and hit.target == selected.exactTarget
        and hit.label == (selected.anchorFallback or selected.label or selected.title),
        "Enter did not open the selected result exactly once")
end
-- The header field is the only search field: the Dashboard's own field went with the one search on top.
EnterOpensSelection(box, palette)
assert(#palettes == 1, "a second search field was created")

local debounce, after = 0.06, M.MenuTimer.After
local waits = 0
M.MenuTimer.After = function(delay, callback)
    if delay == debounce then waits = waits + 1 end
    return after(delay, callback)
end
local recent = Query("castbar")
Query("font")
local beforeRepeat = waits
Type("castbar")
assert(waits == beforeRepeat, "cached query still scheduled the typing pause")
Drain()
assert(M.searchResults == recent, "fast repeated query changed the result list")
Type("portrait alpha")
assert(waits == beforeRepeat + 1 and state.request and not state.request.debounced, "new input did not wait for typing")
local pending = state.request
MenuWorld.FireScript(box, "OnEnterPressed")
assert(state.request == pending and pending.debounced, "Enter restarted the query or waited for typing")
Type("font")
MenuWorld.FireScript(box, "OnEnterPressed")
Type("group size")
Drain()
assert(#opened == 1 and M.searchResultsQuery == "group size", "replacing the input opened a cancelled selection")
M.MenuTimer.After = after

local changed, label = false, "ExactZZSearch Old"
M.RegisterSearchProvider("search-submit-test", function()
    return { { pageKey = "opt_bars", kind = "toggle", label = label } }
end, function()
    local dirty = changed
    changed = false
    return dirty
end)
local rows = Query("ExactZZSearch")
assert(rows[1] and rows[1].label == label, "provider search fixture did not match")
label, changed = "ExactZZSearch New", true
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
assert(#opened == 1 and palette.visibleResults[1] and palette.visibleResults[1].label == label,
    "provider changes replaced the selected result without confirmation")
label = "ExactZZSearch Replacement"
M.InvalidateSearchProvider("search-submit-test")
mw:RunTimers(1)
-- An invalidation keeps the list on screen, dimmed with the busy mark (no blank) while the new one builds.
assert(palette.staleMode and M.searchResultsPending and palette:IsShown() and palette.visibleResults[1]
    and palette.visibleResults[1].label == "ExactZZSearch New", "invalidated rows left the screen")
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
assert(#opened == 1 and palette.visibleResults[1].label == label, "Enter opened an unseen replacement target")
Type("another typing delay")
local delay = assert(state.request.delay)
Type("yet another delay")
assert(not delay.active, "the previous keystroke retained a timer")
M.RegisterSearchProvider("search-submit-test", nil)
Query("move target")
local em = mw.core.EditModeController
assert(not em.State.IsActive() and palette.visibleResults[1].editKey == "target")
MenuWorld.FireScript(box, "OnEnterPressed")
Drain()
assert(em.State.IsActive() and em.State.GetUnitKey() == "target" and em.UnitPopup.IsOpen(),
    "Enter did not open the target popup in MSUF Edit Mode")
assert(M.frame._msuf2EditModeParked, "menu obscured Edit Mode")
em.State.Exit("test")
Drain()
for _, target in ipairs({ { "move target auras", "aura_target", em.AuraPopup },
    { "target castbar position", "castbar_target", em.CastPopup } }) do
    Query(target[1])
    MenuWorld.FireScript(palette.rows[1], "OnClick")
    Drain()
    assert(em.State.GetUnitKey() == target[2] and target[3].IsOpen(), target[1] .. " popup did not open")
    em.State.Exit("test")
    Drain()
end
M.HideSlashMenuAndMinibar(M.frame)
Drain()
print("search_busy_indicator_smoke " .. flavor .. ": pending/results/cancel/close/combat/reduced-motion passed")
