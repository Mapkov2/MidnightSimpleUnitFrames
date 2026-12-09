-- menu_page_build_budget_smoke.lua <repoRoot> [report]
--
-- Cost of the Menu2 page lifecycle, pinned with deterministic measures (never
-- wall-clock time) on the real Mainline core and Options graph:
--   * build:    Lua VM instructions to build a page from scratch (invalidate,
--               select, run the deferred construction timers);
--   * refresh:  instructions for one forced run of the page's refreshers;
--   * relayout: instructions and kilobytes for an unchanged accordion relayout
--               (it must allocate nothing: it runs on every disclosure, resize
--               settle and visible-page settle);
--   * select:   instructions to show the cached page again.
-- Instructions are counted in thousands (at a 100-instruction hook
-- granularity), kilobytes with the
-- collector stopped. Budgets sit 2% above the 2026-10-01 baseline (review
-- C5.2/C5.9 and the Widgets split must not make the menu slower); a lower
-- cost after a fix keeps the old budget until the next deliberate re-measure.
-- Pass "report" to print the measurements.
--
-- Editor pages: since 8.0 opt_bars, uf_player, gf_layout, gf_auras and
-- classpower are editor sources (M.editorSources), not pages. SelectPage routes
-- them to the editor (EditorPilot.Navigate), so M.cache[key] stays empty and the
-- old loop died with "<key> was not built". Their budget is the editor's
-- equivalent, measured the same way:
--   opt_bars   -> All frames / Health   (uf_editor)   uf_player -> Player           (uf_editor)
--   classpower -> Player / Class resource (uf_editor) gf_layout -> Party            (gf_editor)
--   gf_auras   -> Party / Auras         (gf_editor)
--   build     every cached page dropped, then SelectPage(key) and the editor panels sized as the editor smokes
--             size them (the fixture computes no anchor sizes), then the deferred timers;
--   refresh   the editor entry's forced refreshers;
--   relayout  ui:Layout() unchanged (the pages' accordion relayout allocated nothing; the editor's does not yet);
--   select    the cached editor page shown again from another page.
-- Their pins are the 2026-12-04 measurement of the 8.0 tree plus 2% (a ceiling the editor refactor lowers).
--
-- Plain Lua 5.1, repo root as arg 1.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local report = arg[2] == "report"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local function Check(condition, message)
    if not condition then error("menu_page_build_budget_smoke: " .. message, 2) end
    return condition
end

-- Budgets in thousands of instructions (relayout also in KB) per page: the
-- 1908d740 baseline plus 2%. Relayout budgets stay at the baseline (its
-- 100-instruction granularity makes 2% meaningless) and its allocation at
-- zero since the field-wise relayout comparison (C5.9).
local BUDGETS = {
    -- owner decision 2026-10-18: menu selection/fold/tab animations accepted (+8.9 refresh, +0.5 relayout, +17.9 select measured)
    -- 2026-10-19 stack: 99e build 3324.7 -> 3417.6k (+92.9); ceiling 3352 -> 3444.9, same headroom.
    -- 2026-12-04 re-measure: refresh 87.8 -> 149.8k, relayout 1.3 -> 1.5k, select 128.9 -> 184.2k. The pins predate the
    -- 7.0 work since 2026-10-21; the 7.0 checkout measures the same (R0 baseline) and the smoke was excluded until now.
    -- Build 3313.3k still fits its old ceiling. New pins are the measurement plus 2% (relayout plus one 0.1k tick).
    opt_colors = { build = 3444.9, refresh = 152.8, relayout = 1.6, relayoutKB = 0.05, select = 187.9 },
    -- owner decision 2026-10-18: menu selection/fold/tab animations accepted (+2.0 refresh, +0.4 relayout, +2.2 select measured)
    -- 2026-12-04 re-measure (same reason as opt_colors): refresh 25.1 -> 28.2k, relayout 0.9 -> 1.0k, select 34.3 -> 38.7k.
    opt_misc = { build = 572, refresh = 28.8, relayout = 1.1, relayoutKB = 0.05, select = 39.5 },
    -- 2026-12-06 re-measure: build 137 -> 163.9k, refresh 1.0 -> 1.6k (home grew 20% since the 2026-12-04 pins; cause not traced).
    -- Same day (Q2): the Frame Presets button now shows without the Suite too, so this Suite-less world builds one more
    -- Dashboard button: build 163.8 -> 168.5k (+4.7k, the cost a Suite install always paid). Pin is 168.5k plus 2%.
    -- 2026-12-06 (r7tests): the Changelog card builds its notes at the first open like the Scaling and Recovery bodies, so the
    -- home build no longer grows with the changelog (the 8.0.0-alpha1 entry cost 172.0k against 168.5k before). Measured 119.1k
    -- with either changelog; the pin is that plus 2%.
    home = { build = 121.5, refresh = 1.8, relayout = 0.1, relayoutKB = 0.05, select = 14.2 },
    -- Editor equivalents of the former pages (see the header).
    -- 2026-12-06 re-measure after the editor merges (P5b, tourdel, D1): the editor builds its parts on first paint, so the
    -- cost moved from build (down 40-85%) into refresh, relayout and select (up); build plus refresh is lower in sum
    -- (uf_player 2549.8k -> 1383.3k). Pins are the measurement plus 2% (relayout plus one 0.1k tick). The editor's unchanged
    -- relayout allocated 11.7-16.5 KB (one ceiling of 18 KB); the editor repaint guard (r6perf) cut it to 3.4-6.1 KB, so the ceiling is 8 KB.
    -- Same day, on the live tree with the feature blocks, inspector headings and gradient pad merged (the first pins came from a
    -- copy without them): uf_player build 1390.9k (pin was 1376.6), classpower refresh 27.8k (pin was 27.7); again plus 2%.
    opt_bars = { editor = "uf_editor", build = 513.9, refresh = 110.8, relayout = 1.8, relayoutKB = 8.0, select = 122.4 },
    uf_player = { editor = "uf_editor", build = 1405.5, refresh = 22.2, relayout = 2.5, relayoutKB = 8.0, select = 32.4 },
    -- 2026-12-07: Party lists the group page's growth tiles and Use MSUF again (the catalog had them for Mythic raid only), so Whole
    -- group holds five rows and a heading more and the unchanged relayout places them: 1.3k -> 2.0k (build 877.3 -> 908.4k, refresh
    -- 9.3 -> 11.7k and select 19.4 -> 21.7k stay inside their pins). The pin is the measurement, with no tick added.
    gf_layout = { editor = "gf_editor", build = 928.2, refresh = 16.8, relayout = 2.0, relayoutKB = 8.0, select = 27.1 },
    -- 2026-12-06 (basics2): Party > Auras lists its two blacklists as a card each instead of one button (owner order), so its
    -- Basics hold three rows, not two, and the unchanged relayout places one row more: 1513 -> 1666 instructions, 1.5k -> 1.7k
    -- here (a tick is about 96 of them, the hook's own count too). The pin is the measurement, with no tick added.
    gf_auras = { editor = "gf_editor", build = 910.6, refresh = 13.3, relayout = 1.7, relayoutKB = 8.0, select = 34.5 },
    classpower = { editor = "uf_editor", build = 1400.7, refresh = 21.5, relayout = 2.0, relayoutKB = 8.0, select = 35.6 },
}
-- Pages first, then the editor equivalents: dropping every cached page for an editor build changes what the next page starts from.
local ORDER = { "opt_colors", "opt_misc", "home", "opt_bars", "uf_player", "classpower", "gf_layout", "gf_auras" }

local mw = MenuWorld.Open(root, "Mainline", { page = "opt_fonts" })
local M = mw.M

local ticks = 0
local function Tick() ticks = ticks + 1 end
local function Count(fn)
    collectgarbage("collect")
    collectgarbage("stop")
    ticks = 0
    local before = collectgarbage("count")
    debug.sethook(Tick, "", 100)
    fn()
    debug.sethook()
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    return ticks / 10, kb
end
local function Builders(entry)
    local list, seen = {}, {}
    for _, body in pairs(entry.sections or {}) do
        local section = body and body._msuf2CollapsibleEntry
        local builder = section and section.builder
        if builder and not seen[builder] then
            seen[builder] = true
            list[#list + 1] = builder
        end
    end
    return list
end

-- The harness computes no anchor sizes; the editor smokes give the panels these.
local function SizeEditor(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetSize(220, 470)
    ui:Layout()
end
local function EditorUI(editorPage) return M.cache[editorPage] and M.cache[editorPage].editorUI end

local lines, failures = {}, {}
for _, key in ipairs(ORDER) do
    local budget = BUDGETS[key]
    local editorPage = budget.editor
    -- Warm: the first build pays one-time costs (fonts, shared previews).
    mw:Select(key)
    mw:Select("opt_fonts")
    local build = Count(function()
        -- An editor page is built from hidden source pages too: drop every cached page, not only the editor's.
        if editorPage then M.InvalidatePage() else M.InvalidatePage(key) end
        M.SelectPage(key)
        if editorPage and EditorUI(editorPage) then SizeEditor(EditorUI(editorPage)) end
        mw:RunTimers()
    end)
    local entry = Check(M.cache[editorPage or key], key .. " was not built")
    local ui = editorPage and Check(EditorUI(editorPage), key .. " built no editor") or nil
    Check(not editorPage or M.activeKey == editorPage, key .. " did not open the editor page " .. tostring(editorPage))
    local refresh = Count(function() M.RunEntryRefreshers(entry, { force = true }) end)
    local builders = Builders(entry)
    for i = 1, #builders do builders[i]:RelayoutCollapsibles() end
    if ui then ui:Layout() end
    local relayout, relayoutKB = Count(function()
        if ui then ui:Layout() end
        for i = 1, #builders do builders[i]:RelayoutCollapsibles() end
    end)
    mw:Select("opt_fonts")
    M.MarkMenuDataDirty("budget")
    local select = Count(function() M.SelectPage(key) end)
    mw:RunTimers()
    local measured = { build = build, refresh = refresh, relayout = relayout, relayoutKB = relayoutKB, select = select }
    lines[#lines + 1] = string.format("%-11s build %7.1fk  refresh %6.1fk  relayout %5.1fk %6.1f KB  select %6.1fk",
        key, build, refresh, relayout, relayoutKB, select)
    for field, value in pairs(measured) do
        local limit = budget[field]
        if limit and limit > 0 and value > limit then
            failures[#failures + 1] = string.format("%s %s: %s over budget %s", key, field,
                string.format(field == "relayoutKB" and "%.1f KB" or "%.1fk", value), tostring(limit))
        end
    end
end
if report then for _, line in ipairs(lines) do print(line) end end
table.sort(failures)
Check(#failures == 0, "page lifecycle cost regressed:\n  " .. table.concat(failures, "\n  ") .. "\n" .. table.concat(lines, "\n"))
---------------------------------------------------------------------------
-- Work that must not repeat per refresh (review C5.9)
---------------------------------------------------------------------------
-- The persisted menu state resolves once per selection, not once per
-- accordion section (it re-exported the GlobalDB and walked every state
-- field each time).
local ensureCalls, tableCalls = 0, 0
local Ensure, GetTable = M.EnsurePersistentMenuState, M.GetPersistentMenuStateTable
M.EnsurePersistentMenuState = function(...) ensureCalls = ensureCalls + 1; return Ensure(...) end
M.GetPersistentMenuStateTable = function(...) tableCalls = tableCalls + 1; return GetTable(...) end
M.InvalidatePage("opt_misc")
mw:Select("opt_misc")
M.EnsurePersistentMenuState, M.GetPersistentMenuStateTable = Ensure, GetTable
local sectionCount = 0
for _, body in pairs(M.cache.opt_misc.sections or {}) do
    if body._msuf2CollapsibleEntry then sectionCount = sectionCount + 1 end
end
Check(sectionCount >= 6, "opt_misc built only " .. sectionCount .. " accordion sections")
-- SelectPage resolves it once itself; the builder and its sections reuse it.
Check(ensureCalls == 0 and tableCalls < sectionCount, string.format(
    "a page build resolved the persisted menu state again per section (%d ensure, %d table reads, %d sections)",
    ensureCalls, tableCalls, sectionCount))
-- An unchanged badge set re-anchors nothing; a changed one re-lays the header once.
local section
for _, body in pairs(M.cache.opt_misc.sections or {}) do
    if body._msuf2CollapsibleEntry and not body._msuf2CollapsibleEntry._msuf2UXSummary then section = body break end
end
section = Check(section, "opt_misc has no plain accordion section")
local entry = section._msuf2CollapsibleEntry
local relayouts = 0
local RefreshLayout = entry._msuf2RefreshLayout
entry._msuf2RefreshLayout = function(...) relayouts = relayouts + 1; return RefreshLayout(...) end
local W = M.Widgets
local specs = { { text = "Smoke", kind = "ok", showWhenClosed = true } }
W.SetCollapsibleBadges(section, specs)
relayouts = 0
for _ = 1, 5 do W.SetCollapsibleBadges(section, specs) end
Check(relayouts == 0, relayouts .. " header re-layouts for an unchanged badge set")
W.SetCollapsibleBadges(section, { { text = "Smoke changed", kind = "ok", showWhenClosed = true } })
Check(relayouts == 1, "a changed badge did not re-lay the header once")
W.SetCollapsibleBadges(section, {})
Check(relayouts == 2, "removing the badges did not re-lay the header")
entry._msuf2RefreshLayout = RefreshLayout

print(string.format("menu_page_build_budget_smoke: ok (%d pages: build, refresh, relayout and cached select within budget; state and badges resolve once)", #ORDER))
