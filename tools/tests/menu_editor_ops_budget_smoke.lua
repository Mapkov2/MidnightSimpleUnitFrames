-- menu_editor_ops_budget_smoke.lua <repoRoot> <flavor> [report|budgets]
--
-- Cost of the 8.0 options editor's everyday operations, pinned with deterministic measures (never wall-clock time) on
-- the flavor's real core and Options graph (tools/tests/menu_core_world.lua). One fresh world per scope:
--   coldOpen     the first editor open of the scope (cold build), the editor panels sized as the editor smokes size them;
--   reopen       another page, then the cached editor again;
--   scopeSwitch  the scope tab away and back (two switches, to the scope listed as "other");
--   partSwitch   a part of the list and back (two switches); partCold is the first select of that part (fresh only);
--   handleClick  one preview handle clicked, then back to the first part (none where the scope has no preview handle);
--   toggle       one visible on/off setting written and restored (two clicks);
--   repaint      an unchanged ui:Paint();
--   ownPass      All frames only: the own values pass after the cold open (FrameDefaultsSteps.Warm, every step), ownSlice its
--                largest timer slice. The cold open itself runs without it.
-- Every operation but coldOpen runs in two states: "fresh" (right after the cold open) and "browsed" (after every part
-- of the scope was selected once). Today an unchanged repaint grows with every part browsed on the unit scopes
-- (R0 baseline H1), so the browsed rows carry the cost the editor refactor removes.
-- Units: Lua VM instructions in thousands (100-instruction count hook) and KB allocated with the collector stopped,
-- deferred timers the operation queued included. Each number is the minimum of two runs (coldOpen: two fresh worlds,
-- the other rows: the operation repeated in one world).
-- Budgets are the 2026-12-04 measurement of the 8.0 tree (largest of three runs per flavor) plus 2%, rounded up to
-- 0.1: a ceiling, not a target. The refactor lowers them; "budgets" prints the table to paste after a deliberate
-- re-measure. Instructions repeat exactly between runs; KB repeats within 0.6 KB for one build and carries KB_SLACK.
-- Re-pinned downward only (a number the new measurement exceeded stayed within KB_SLACK) after the unit editor rows and
-- the Opacity palette stopped building hidden pages. Raised once (2026-12-06), measured on 32-bit Lua plus 2%, for the
-- rows the editor port had outgrown before the first 8.0 push and no later change made dearer: unit reopen (Home's
-- select), boss partCold, party and raid toggle, player partCold. Raised again (2026-12-06), same measure, for the unit
-- scopes' handleClick: going back to a part without a preview element now clears the handle selection (before, the old
-- handle stayed selected and the arrow keys still moved it), and the frozen preview's SelectHandle(nil) repaints every
-- handle and layer chip. Lowered again (2026-12-06), max of three 32-bit runs plus 2%, for the same unit handleClick rows:
-- that deselect now repaints only the handle that was selected and the layer chips whose state changed, and a part that
-- keeps the part zoom only moves the pan. Forever party browsed.toggle's KB only (2026-12-06): after an unrelated code change it allocated
-- 9 KB more with the same instruction count (the test VM grew an internal table during the row), so its KB pin is that
-- measurement plus 2%.
-- Raised (2026-12-06), same measure, for fresh.partCold of every unit and group scope but boss: every parts list now starts with all
-- its groups closed, so the first pick of a part inside a closed group opens that group, which creates and paints the rows the cold open
-- no longer builds (all frames 15 rows of the 33k, player 3). The same change made coldOpen, reopen and scopeSwitch cheaper.
-- Raised (2026-12-06), same measure (32-bit Lua, measured value plus 2%, rounded up to 0.1), for party and raid partSwitch and handleClick, both
-- flavors: a part with no preview handle of its own (the bars, prediction, the whole group) now clears the handle selection a former pick left
-- (before, the old handle stayed selected) and marks its region, so going back to the first part repaints the handles like the unit scopes do.
-- Lowered (2026-12-06), max of three 32-bit runs plus 2%, for partSwitch (fresh and browsed) and partCold of every scope: a part pick
-- keeps the entries it listed until the saved state is read again, reads the folds without resolving the saved state, leaves an
-- inspector that is at the top where it is and anchors nothing it already anchors (All frames 10.5k to 4.5k for two switches).
-- Re-pinned (2026-12-06) after both changes above were merged, max of three 32-bit runs plus 2%, for partCold, partSwitch
-- and handleClick of every scope. Unit part switches cost ~2.3k more than the lowering alone: the region mark the
-- handle selection change added; still below the pins before both changes (focus 18.9k).
-- Lowered (2026-12-06), 32-bit measure plus 2%, for coldOpen of every unit and group scope but all frames: the late spec
-- blocks register when a lookup needs a row of their family (was: all of them at the first lookup), and the parts list
-- decodes and arranges its settings with fewer table and string operations.
-- Re-pinned (2026-12-06) on the merged tree, max of three 32-bit runs plus 2%, for coldOpen of every scope, all frames
-- included (its pin was stale: 1813.8k against 676.7k measured).
-- Lowered (2026-12-07) on the merged tree, max of three 32-bit runs plus 2%, for party and raid handleClick (fresh and
-- browsed): the group deselect repaints only the handle whose selected state changed (14.2-14.8k measured, pins were
-- 18.9-19.7k from the first raise).
-- Raised (2026-12-07), measured on 32-bit Lua plus 2%, Forever player browsed.reopen only (44.0k to 44.8k, +0.8k): the editor reads a unit
-- frame's on/off switch live on every row (EditorSpecs.FrameOn) instead of once per refresh, because "/msuf reset" writes it with no menu refresh.
-- Raised (2026-12-07), max of three 32-bit runs plus 2%, for party and raid coldOpen, handleClick and repaint (fresh and browsed), both
-- flavors: the Party and Raid tabs list the group page's growth tiles, Use MSUF, the custom anchor's Pick and Clear and the class and
-- role priority rows again (25 catalog rows a tab, which only Mythic raid had). Whole group, the part a group opens on, shows five of
-- them under one more heading: the cold open builds them (party 1360.8k to 1407.9k) and every paint of that part refreshes them (repaint
-- 0.7k to 1.4k, the click back from a handle 14.2k to 14.8k). Reopen, part and scope switch grew inside their pins.
-- 2026-12-10: Party's Member targets grew from 8 to 14 settings (attach, side, gap, texture and two color controls).
-- Replaying the original eight settings in the current editor met the old partCold and partSwitch ceilings on both clients.
-- The three Party pins below use the extended part's three-run maximum plus 2%, after removing its redundant initial refresh.
-- 2026-12-10: Frame Defaults gained a Dual-Live-Preview (two compact Party/Raid tiles below the shared Unitframe using a
-- minimal elementMask). Every other scope and operation stayed within its existing pin (coldOpen and repaint got faster);
-- all frames fresh.toggle reflects repainting the two live Party/Raid sample tiles on toggle (+2% ceiling).
-- 2026-12-18 (All frames as ten steps): All frames fresh.partCold and the two toggle rows, measured value plus 2%, every client.
-- A pick of a part in another step opens that step, which builds its open sections, its section headings (switches and color dots)
-- and its foot (Mainline 57.7k to 156.9k); the parts list opened one group of three rows. The toggle row measures the first visible
-- switch the steps list: Positive absorbs (the cooldown anchor it measured moved to the unit frames); that switch costs 7% more
-- than on the parts list (1827.6k to 1955.1k for its two clicks), because a write paints the open step's rows again, as on a unit
-- frame. coldOpen keeps its instruction pin; its memory pin is the measured value plus 2% (Mainline 2519.4 to 2967.9 KB): the
-- first step shows its color tiles, four section headings with switches and dots, the dark-tone slider and ten numbered rows,
-- where the parts list opened on one row. partCold on Mainline and Forever includes the Absorbs section switch.
-- Same day, tiles and symbols: the ten step symbols (+54 KB) and the six color tiles of the first step (+59 KB) raise the
-- coldOpen memory pin again to measured plus 2% (Mainline 2971.7 to 3087.0 KB); the instruction pins stay.
-- 2026-12-19: Vanilla party fresh and browsed partSwitch only, measured value plus 2% (9.6k to 10.5k, 9.8k to 10.7k): a paint
-- of the settings column ends by reading its scroll range again when it no longer fits the height painted (SyncScrollRange). The
-- client reads it on its own range report a frame later, but sends none when the paint ends on a height it already knew, and the
-- column then kept an estimate's range and would not scroll. The test world sends no range report, so here every height change pays it.
-- 2026-12-19 (own values on screen): new rows ownPass and ownSlice, All frames only, measured value plus 2%, every client. The
-- pass learns every step's own frames in timer slices after the open; its largest slice is the one that loads the status
-- catalog for the Status icons step (Mainline 73.9k, 324.5 KB). No existing pin moved.
-- 2026-12-19 (part symbols on the frame pages): Vanilla player, target, party and raid coldOpen, measured value plus 0.6%
-- (1148.9k, 1037.7k, 1069.0k, 1119.3k; target also 4840.6 KB): a first open creates and paints the symbols of the list rows in
-- view. Target browsed.reopen 32.8k to 33.0k (measured 32.9k): a reopened row asks once whether its symbol is still its own.
-- 2026-12-19 (own marks on the frame pages): Vanilla party and raid fresh and browsed scopeSwitch, measured value plus 0.4%
-- (251.7k, 251.2k, 251.5k, 251.1k). A switch between two group frames moves the list symbols to their new rows (about 1.9k:
-- Vanilla's raid has no Portrait, so every row below it shifts) and asks each list row for its own dot (about 0.9k); neither
-- paints again what stayed the same.
-- Plain Lua 5.1. Pass "report" to print every measurement next to its budget.

local root = assert(arg and arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "flavor required (Mainline, Forever or Vanilla)")
local mode = arg[3]
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local SCOPES = {
    { name = "all frames", other = "target" },
    { name = "player", other = "target" },
    { name = "target", other = "player" },
    { name = "focus", other = "target" },
    { name = "boss", other = "target" },
    { name = "party", group = true, other = "raid" },
    { name = "raid", group = true, other = "party" },
}
local ROWS = { "coldOpen", "fresh.reopen", "fresh.partCold", "fresh.partSwitch", "fresh.handleClick", "fresh.toggle",
    "fresh.scopeSwitch", "fresh.repaint", "browsed.reopen", "browsed.partSwitch", "browsed.handleClick",
    "browsed.toggle", "browsed.scopeSwitch", "browsed.repaint", "ownPass", "ownSlice" }

-- Budgets per flavor and scope: { thousand instructions, KB } per row. Filled by the "budgets" mode.
-- Vanilla has no Focus or Boss. Its first pins use the same Lua 5.1 measurements and 2% margin as the other clients.
local BUDGETS = {
    Vanilla = {
        ["all frames"] = {
            ["coldOpen"] = { 607.7, 3028.0 },
            ["fresh.reopen"] = { 115.8, 66.9 },
            ["fresh.partCold"] = { 163.5, 794.6 },
            ["fresh.partSwitch"] = { 4.3, 2.7 },
            ["fresh.toggle"] = { 1593.3, 1456.4 },
            ["fresh.scopeSwitch"] = { 0.0, 0.0 },
            ["fresh.repaint"] = { 0.7, 0.0 },
            ["browsed.reopen"] = { 123.6, 63.7 },
            ["browsed.partSwitch"] = { 4.5, 2.7 },
            ["browsed.toggle"] = { 1610.1, 1460.2 },
            ["browsed.scopeSwitch"] = { 0.0, 0.0 },
            ["browsed.repaint"] = { 0.8, 0.0 },
            ["ownPass"] = { 609.9, 1319.2 },
            ["ownSlice"] = { 74.6, 346.1 },
        },
        ["player"] = {
            ["coldOpen"] = { 1155.8, 5612.8 },
            ["fresh.reopen"] = { 32.5, 34.2 },
            ["fresh.partCold"] = { 7.5, 29.5 },
            ["fresh.partSwitch"] = { 5.1, 2.5 },
            ["fresh.handleClick"] = { 21.4, 11.9 },
            ["fresh.toggle"] = { 980.1, 786.7 },
            ["fresh.scopeSwitch"] = { 205.7, 123.0 },
            ["fresh.repaint"] = { 0.5, 0.0 },
            ["browsed.reopen"] = { 32.7, 29.9 },
            ["browsed.partSwitch"] = { 5.3, 2.4 },
            ["browsed.handleClick"] = { 21.5, 11.9 },
            ["browsed.toggle"] = { 980.2, 782.8 },
            ["browsed.scopeSwitch"] = { 202.0, 114.8 },
            ["browsed.repaint"] = { 0.5, 0.0 },
        },
        ["target"] = {
            ["coldOpen"] = { 1043.9, 4840.6 },
            ["fresh.reopen"] = { 32.6, 34.0 },
            ["fresh.partCold"] = { 49.3, 147.7 },
            ["fresh.partSwitch"] = { 7.6, 4.6 },
            ["fresh.handleClick"] = { 22.5, 11.9 },
            ["fresh.toggle"] = { 979.5, 783.1 },
            ["fresh.scopeSwitch"] = { 221.8, 152.6 },
            ["fresh.repaint"] = { 0.5, 0.0 },
            ["browsed.reopen"] = { 33.0, 29.8 },
            ["browsed.partSwitch"] = { 7.5, 4.2 },
            ["browsed.handleClick"] = { 22.6, 11.9 },
            ["browsed.toggle"] = { 979.9, 779.8 },
            ["browsed.scopeSwitch"] = { 202.1, 114.4 },
            ["browsed.repaint"] = { 0.5, 0.0 },
        },
        ["party"] = {
            ["coldOpen"] = { 1075.4, 5221.8 },
            ["fresh.reopen"] = { 133.5, 106.8 },
            ["fresh.partCold"] = { 105.0, 545.1 },
            ["fresh.partSwitch"] = { 10.5, 0.9 },
            ["fresh.handleClick"] = { 9.4, 5.8 },
            ["fresh.toggle"] = { 1268.0, 1094.9 },
            ["fresh.scopeSwitch"] = { 252.7, 223.8 },
            ["fresh.repaint"] = { 0.5, 0.0 },
            ["browsed.reopen"] = { 134.2, 103.6 },
            ["browsed.partSwitch"] = { 10.7, 0.8 },
            ["browsed.handleClick"] = { 9.4, 5.8 },
            ["browsed.toggle"] = { 1278.2, 1104.4 },
            ["browsed.scopeSwitch"] = { 252.2, 210.0 },
            ["browsed.repaint"] = { 0.6, 0.0 },
        },
        ["raid"] = {
            ["coldOpen"] = { 1126.0, 5557.3 },
            ["fresh.reopen"] = { 133.4, 99.1 },
            ["fresh.partCold"] = { 6.5, 7.3 },
            ["fresh.partSwitch"] = { 11.4, 1.8 },
            ["fresh.handleClick"] = { 9.5, 5.8 },
            ["fresh.toggle"] = { 1286.2, 1123.4 },
            ["fresh.scopeSwitch"] = { 252.5, 212.2 },
            ["fresh.repaint"] = { 0.5, 0.0 },
            ["browsed.reopen"] = { 134.0, 104.9 },
            ["browsed.partSwitch"] = { 12.3, 1.7 },
            ["browsed.handleClick"] = { 9.5, 5.8 },
            ["browsed.toggle"] = { 1292.3, 1138.8 },
            ["browsed.scopeSwitch"] = { 252.1, 219.8 },
            ["browsed.repaint"] = { 0.6, 0.0 },
        },
    },
    Mainline = {
        ["all frames"] = {
            ["coldOpen"] = { 690.0, 3148.7 },
            ["fresh.reopen"] = { 146.9, 145.3 },
            ["fresh.partCold"] = { 163.6, 812.6 },
            ["fresh.partSwitch"] = { 5.0, 4.0 },
            ["fresh.toggle"] = { 1872.4, 2018.8 },
            ["fresh.scopeSwitch"] = { 716.5, 643.8 },
            ["fresh.repaint"] = { 14.6, 9.3 },
            ["browsed.reopen"] = { 147.5, 145.7 },
            ["browsed.partSwitch"] = { 5.0, 4.6 },
            ["browsed.toggle"] = { 1891.0, 2032.1 },
            ["browsed.scopeSwitch"] = { 925.1, 1003.7 },
            ["browsed.repaint"] = { 15.0, 9.6 },
            ["ownPass"] = { 836.9, 1704.1 },
            ["ownSlice"] = { 75.4, 331.0 },
        },
        ["player"] = {
            ["coldOpen"] = { 1919.7, 8687.0 },
            ["fresh.reopen"] = { 41.9, 40.4 },
            ["fresh.partCold"] = { 104.7, 488.9 },
            ["fresh.partSwitch"] = { 14.9, 10.8 },
            ["fresh.handleClick"] = { 27.6, 33.0 },
            ["fresh.toggle"] = { 1309.1, 1021.9 },
            ["fresh.scopeSwitch"] = { 485.8, 336.3 },
            ["fresh.repaint"] = { 1.9, 1.9 },
            ["browsed.reopen"] = { 45.8, 41.0 },
            ["browsed.partSwitch"] = { 15.1, 10.8 },
            ["browsed.handleClick"] = { 27.7, 32.9 },
            ["browsed.toggle"] = { 1327.3, 1026.3 },
            ["browsed.scopeSwitch"] = { 496.4, 343.2 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["target"] = {
            ["coldOpen"] = { 1738.3, 7839.4 },
            ["fresh.reopen"] = { 41.9, 39.8 },
            ["fresh.partCold"] = { 52.5, 173.3 },
            ["fresh.partSwitch"] = { 12.1, 4.0 },
            ["fresh.handleClick"] = { 27.6, 33.0 },
            ["fresh.toggle"] = { 1275.6, 983.5 },
            ["fresh.scopeSwitch"] = { 482.9, 336.1 },
            ["fresh.repaint"] = { 1.9, 1.9 },
            ["browsed.reopen"] = { 47.0, 41.1 },
            ["browsed.partSwitch"] = { 12.3, 4.0 },
            ["browsed.handleClick"] = { 27.7, 32.9 },
            ["browsed.toggle"] = { 1279.5, 986.2 },
            ["browsed.scopeSwitch"] = { 494.9, 343.1 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["focus"] = {
            ["coldOpen"] = { 1654.1, 7616.8 },
            ["fresh.reopen"] = { 41.8, 36.9 },
            ["fresh.partCold"] = { 51.9, 173.9 },
            ["fresh.partSwitch"] = { 16.2, 14.0 },
            ["fresh.handleClick"] = { 27.4, 33.0 },
            ["fresh.toggle"] = { 1198.8, 904.0 },
            ["fresh.scopeSwitch"] = { 313.5, 252.4 },
            ["fresh.repaint"] = { 1.9, 1.9 },
            ["browsed.reopen"] = { 45.8, 44.0 },
            ["browsed.partSwitch"] = { 16.5, 14.0 },
            ["browsed.handleClick"] = { 27.5, 32.9 },
            ["browsed.toggle"] = { 1200.3, 911.1 },
            ["browsed.scopeSwitch"] = { 323.2, 269.1 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["boss"] = {
            ["coldOpen"] = { 1965.5, 7928.5 },
            ["fresh.reopen"] = { 70.3, 43.4 },
            ["fresh.partCold"] = { 66.5, 335.0 },
            ["fresh.partSwitch"] = { 16.9, 13.8 },
            ["fresh.handleClick"] = { 27.4, 33.0 },
            ["fresh.toggle"] = { 3016.9, 2901.7 },
            ["fresh.scopeSwitch"] = { 3546.9, 3812.2 },
            ["fresh.repaint"] = { 1.9, 2.3 },
            ["browsed.reopen"] = { 2783.1, 3120.9 },
            ["browsed.partSwitch"] = { 17.4, 13.9 },
            ["browsed.handleClick"] = { 27.5, 32.9 },
            ["browsed.toggle"] = { 3020.0, 2901.5 },
            ["browsed.scopeSwitch"] = { 3561.3, 3814.6 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["party"] = {
            ["coldOpen"] = { 1436.1, 6361.6 },
            ["fresh.reopen"] = { 175.4, 135.3 },
            ["fresh.partCold"] = { 149.8, 729.5 },
            ["fresh.partSwitch"] = { 15.3, 3.7 },
            ["fresh.handleClick"] = { 15.1, 8.2 },
            ["fresh.toggle"] = { 1282.3, 1182.0 },
            ["fresh.scopeSwitch"] = { 336.8, 343.4 },
            ["fresh.repaint"] = { 1.5, 1.0 },
            ["browsed.reopen"] = { 178.4, 133.6 },
            ["browsed.partSwitch"] = { 15.8, 3.7 },
            ["browsed.handleClick"] = { 15.3, 4.9 },
            ["browsed.toggle"] = { 1288.0, 1181.9 },
            ["browsed.scopeSwitch"] = { 339.9, 331.8 },
            ["browsed.repaint"] = { 1.7, 1.0 },
        },
        ["raid"] = {
            ["coldOpen"] = { 1383.0, 6131.6 },
            ["fresh.reopen"] = { 176.2, 129.4 },
            ["fresh.partCold"] = { 110.5, 474.0 },
            ["fresh.partSwitch"] = { 14.4, 2.7 },
            ["fresh.handleClick"] = { 15.3, 4.9 },
            ["fresh.toggle"] = { 1278.2, 1158.2 },
            ["fresh.scopeSwitch"] = { 336.8, 334.3 },
            ["fresh.repaint"] = { 1.5, 1.0 },
            ["browsed.reopen"] = { 179.2, 135.2 },
            ["browsed.partSwitch"] = { 14.8, 2.7 },
            ["browsed.handleClick"] = { 15.5, 4.9 },
            ["browsed.toggle"] = { 1284.1, 1165.9 },
            ["browsed.scopeSwitch"] = { 339.9, 340.9 },
            ["browsed.repaint"] = { 1.7, 1.0 },
        },
    },
    Forever = {
        ["all frames"] = {
            ["coldOpen"] = { 685.3, 3114.7 },
            ["fresh.reopen"] = { 149.8, 145.6 },
            ["fresh.partCold"] = { 163.9, 812.9 },
            ["fresh.partSwitch"] = { 5.0, 4.0 },
            ["fresh.toggle"] = { 1812.3, 1876.2 },
            ["fresh.scopeSwitch"] = { 724.2, 649.3 },
            ["fresh.repaint"] = { 14.6, 9.3 },
            ["browsed.reopen"] = { 150.4, 149.1 },
            ["browsed.partSwitch"] = { 5.0, 4.0 },
            ["browsed.toggle"] = { 1829.0, 1879.8 },
            ["browsed.scopeSwitch"] = { 933.1, 1008.0 },
            ["browsed.repaint"] = { 15.0, 9.7 },
            ["ownPass"] = { 822.7, 1688.7 },
            ["ownSlice"] = { 87.4, 393.3 },
        },
        ["player"] = {
            ["coldOpen"] = { 1903.1, 8665.9 },
            ["fresh.reopen"] = { 41.3, 37.9 },
            ["fresh.partCold"] = { 106.1, 494.2 },
            ["fresh.partSwitch"] = { 15.1, 10.8 },
            ["fresh.handleClick"] = { 28.1, 33.7 },
            ["fresh.toggle"] = { 1291.3, 992.8 },
            ["fresh.scopeSwitch"] = { 476.0, 314.5 },
            ["fresh.repaint"] = { 1.9, 1.9 },
            ["browsed.reopen"] = { 45.7, 38.0 },
            ["browsed.partSwitch"] = { 15.3, 10.8 },
            ["browsed.handleClick"] = { 28.2, 33.7 },
            ["browsed.toggle"] = { 1309.5, 996.9 },
            ["browsed.scopeSwitch"] = { 486.7, 322.4 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["target"] = {
            ["coldOpen"] = { 1776.1, 7954.0 },
            ["fresh.reopen"] = { 41.3, 37.3 },
            ["fresh.partCold"] = { 52.9, 179.9 },
            ["fresh.partSwitch"] = { 12.2, 4.0 },
            ["fresh.handleClick"] = { 28.1, 33.7 },
            ["fresh.toggle"] = { 1291.3, 993.7 },
            ["fresh.scopeSwitch"] = { 473.1, 314.3 },
            ["fresh.repaint"] = { 1.9, 1.9 },
            ["browsed.reopen"] = { 46.5, 38.3 },
            ["browsed.partSwitch"] = { 12.5, 4.0 },
            ["browsed.handleClick"] = { 28.2, 33.7 },
            ["browsed.toggle"] = { 1295.2, 995.5 },
            ["browsed.scopeSwitch"] = { 485.3, 326.5 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["focus"] = {
            ["coldOpen"] = { 1691.4, 7727.0 },
            ["fresh.reopen"] = { 41.3, 37.3 },
            ["fresh.partCold"] = { 52.3, 172.1 },
            ["fresh.partSwitch"] = { 16.4, 14.0 },
            ["fresh.handleClick"] = { 27.9, 33.7 },
            ["fresh.toggle"] = { 1214.6, 911.8 },
            ["fresh.scopeSwitch"] = { 319.6, 257.3 },
            ["fresh.repaint"] = { 1.9, 1.9 },
            ["browsed.reopen"] = { 45.2, 38.3 },
            ["browsed.partSwitch"] = { 16.7, 14.0 },
            ["browsed.handleClick"] = { 28.0, 33.7 },
            ["browsed.toggle"] = { 1216.2, 918.6 },
            ["browsed.scopeSwitch"] = { 329.5, 273.9 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["boss"] = {
            ["coldOpen"] = { 2001.9, 8031.2 },
            ["fresh.reopen"] = { 69.7, 40.5 },
            ["fresh.partCold"] = { 67.0, 340.0 },
            ["fresh.partSwitch"] = { 17.1, 13.8 },
            ["fresh.handleClick"] = { 27.9, 33.7 },
            ["fresh.toggle"] = { 3067.1, 2925.7 },
            ["fresh.scopeSwitch"] = { 3630.8, 3862.8 },
            ["fresh.repaint"] = { 1.9, 2.3 },
            ["browsed.reopen"] = { 2852.3, 3157.8 },
            ["browsed.partSwitch"] = { 17.6, 13.9 },
            ["browsed.handleClick"] = { 28.1, 33.7 },
            ["browsed.toggle"] = { 3070.0, 2929.8 },
            ["browsed.scopeSwitch"] = { 3645.3, 3864.8 },
            ["browsed.repaint"] = { 1.9, 2.3 },
        },
        ["party"] = {
            ["coldOpen"] = { 1496.4, 6617.2 },
            ["fresh.reopen"] = { 174.4, 131.5 },
            ["fresh.partCold"] = { 150.8, 729.8 },
            ["fresh.partSwitch"] = { 15.9, 3.7 },
            ["fresh.handleClick"] = { 15.7, 8.1 },
            ["fresh.toggle"] = { 1295.9, 1194.9 },
            ["fresh.scopeSwitch"] = { 343.5, 351.7 },
            ["fresh.repaint"] = { 1.5, 1.0 },
            ["browsed.reopen"] = { 177.9, 130.6 },
            ["browsed.partSwitch"] = { 16.3, 3.7 },
            ["browsed.handleClick"] = { 15.9, 4.9 },
            ["browsed.toggle"] = { 1302.4, 1225.0 },
            ["browsed.scopeSwitch"] = { 347.1, 342.2 },
            ["browsed.repaint"] = { 1.7, 1.0 },
        },
        ["raid"] = {
            ["coldOpen"] = { 1443.8, 6390.7 },
            ["fresh.reopen"] = { 174.9, 126.1 },
            ["fresh.partCold"] = { 111.1, 474.5 },
            ["fresh.partSwitch"] = { 14.5, 2.7 },
            ["fresh.handleClick"] = { 15.6, 4.9 },
            ["fresh.toggle"] = { 1291.6, 1170.7 },
            ["fresh.scopeSwitch"] = { 343.5, 343.1 },
            ["fresh.repaint"] = { 1.5, 1.0 },
            ["browsed.reopen"] = { 178.8, 132.4 },
            ["browsed.partSwitch"] = { 14.9, 2.7 },
            ["browsed.handleClick"] = { 15.8, 4.9 },
            ["browsed.toggle"] = { 1298.3, 1181.3 },
            ["browsed.scopeSwitch"] = { 347.1, 351.3 },
            ["browsed.repaint"] = { 1.7, 1.0 },
        },
    },
}

-- KB is exact only up to table rehash timing: where a rehash lands depends on object addresses, which shift with any
-- change to the process (even the size of this file). Observed spread between builds of the same code: up to 8 KB on
-- a row, in either flavor. The instruction count is the exact gate; KB catches real allocation growth above the slack.
local KB_SLACK = 10

local ticks = 0
local function Tick() ticks = ticks + 1 end
local function Count(fn)
    -- Two full collects: one can leave the string table and finalizer state of the previous operation behind.
    collectgarbage("collect")
    collectgarbage("collect")
    collectgarbage("stop")
    ticks = 0
    local before = collectgarbage("count")
    debug.sethook(Tick, "", 100)
    local ok, err = pcall(fn)
    debug.sethook()
    local kb = collectgarbage("count") - before
    collectgarbage("restart")
    if not ok then error(err, 0) end
    return ticks / 10, kb
end

local function Boot()
    local mw = MenuWorld.Open(root, flavor, {
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true, open = false,
        beforeCore = function(world)
            MenuWorld.InstallNativeUnitInputs(world)
            local env = world.env
            env.GetCurrentKeyBoardFocus = function() return nil end
            env.IsControlKeyDown = function() return false end
            env.IsShiftKeyDown = function() return false end
            env.IsAltKeyDown = function() return false end
            env.GetCursorPosition = function() return 360, 240 end
        end,
    })
    assert(mw:OpenNativePage("home") ~= false, "the menu did not open")
    mw:RunTimers()
    MenuWorld.FireVisibilityScripts(assert(mw.M.frame))
    if mw.M.minimizedBar then MenuWorld.FireVisibilityScripts(mw.M.minimizedBar) end
    return mw
end

local function Click(widget) return MenuWorld.FireScript(widget, "OnClick", "LeftButton") end

-- The fixture computes no anchor sizes; the editor smokes give the panels these.
local function SizeEditor(ui)
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui.listScroll:SetSize(220, 470)
    ui:Layout()
end

local function VisibleToggle(ui)
    for _, entry in ipairs(ui.entries or {}) do
        local setting = entry.setting
        -- A test switch (ephemeral) saves nothing: the toggle row measures a saved setting.
        local widget = setting and setting.kind == "toggle" and not setting.ephemeral and ui.unitEditorWidgets
            and ui.unitEditorWidgets[setting.key]
        if widget and widget.IsVisible and widget:IsVisible() and widget:GetScript("OnClick")
            and (not widget.IsEnabled or widget:IsEnabled()) and not widget._msuf2EditorTool
            and widget._msuf2CommandAction and widget._msuf2CommandAction.kind == "toggle" then
            return widget
        end
    end
end

local function PlacedHandle(box, group)
    local list = group and box._handleList or box.handles
    for _, handle in ipairs(list or {}) do
        if handle._msufPlaced ~= false and handle.IsShown and handle:IsShown() then return handle end
    end
    return list and list[1]
end

-- One scope in a fresh world. coldOnly stops after the cold open (the second run of that row). groupOn: the group is on from the start.
local function Measure(scope, coldOnly, groupOn, mw)
    mw = mw or Boot()
    local M = mw.M
    if groupOn then mw.env.MSUF_DB["gf_" .. scope.name].enabled = true end

    local function Timers() mw:RunTimers() end
    local function Open(name)
        if scope.group then return M.GroupEditor.Open(name) end
        return M.EditorPilot.Open(name)
    end
    local result = {}
    -- One operation: the call and the timers it queued. Op2 repeats it and keeps the minimum of each number.
    local function Op(fn)
        local sync, kb = Count(fn)
        local deferred, kbDeferred = Count(Timers)
        return { sync + deferred, kb + kbDeferred }
    end
    local function Op2(row, fn)
        local a, b = Op(fn), Op(fn)
        result[row] = { math.min(a[1], b[1]), math.min(a[2], b[2]) }
    end

    local ui
    -- All frames learns its own values in timer slices after it opened (FrameDefaultsSteps.Warm): the cold open runs without
    -- them, ownPass is the whole pass that follows and ownSlice its largest timer.
    local steps = scope.name == "all frames" and M.FrameDefaultsSteps
    local warm = steps and steps.Warm
    if steps then steps.Warm = function() end end
    result.coldOpen = Op(function() ui = assert(Open(scope.name), scope.name .. ": the editor did not open"); SizeEditor(ui) end)
    if steps then steps.Warm = warm end
    if coldOnly then return result end
    if steps then
        local total, totalKB = Count(function() steps.Warm(ui) end)
        local slice, sliceKB, slices = total, totalKB, 0
        while M.MenuRuntime:PendingTaskCount() > 0 do
            slices = slices + 1
            assert(slices < 200, "the own values pass did not end")
            local n, kb = Count(function() mw:RunTimers(1) end)
            total, totalKB = total + n, totalKB + kb
            if n > slice then slice, sliceKB = n, kb end
        end
        assert(slices > 0, "no own values pass ran")
        result.ownPass, result.ownSlice = { total, totalKB }, { slice, sliceKB }
    end

    local first = ui.inspectedKey
    local parts = {}
    for _, part in ipairs(ui.parts) do if not part.utility then parts[#parts + 1] = part.key end end
    local function HideList() if ui.auraListEntry and M.AuraLists then M.AuraLists.Hide(ui) end end
    local function Second()
        for _, part in ipairs(ui.parts) do
            if not part.utility and part.key ~= first and part.key ~= "Aura lists" and #(part.settings or {}) > 3 then return part.key end
        end
    end
    local function FindToggle()
        for _, key in ipairs(parts) do
            ui:SelectPart(key)
            Timers()
            local widget = VisibleToggle(ui)
            if widget then return widget end
            HideList()
        end
    end
    local function State(tag)
        local function Row(name) return tag .. "." .. name end
        ui = Open(scope.name)
        ui:SelectPart(first)
        Timers()
        Op2(Row("reopen"), function()
            M.SelectPage("home")
            Timers()
            Open(scope.name)
        end)
        ui = Open(scope.name)
        Timers()
        -- WoW delivers OnShow to the editor body when its page returns. The
        -- widget fixture only toggles the ancestor's shown flag. In particular,
        -- leaving Boss for Home releases its preview, which needs the body's
        -- OnShow to acquire it again before measuring operations on that page.
        if ui.scope ~= "all frames" and ui.unitBox and not ui.unitBox:IsShown() then
            assert(M.activeKey == "uf_editor" and ui.ctx.wrapper:IsVisible(), "unit editor did not reopen")
            MenuWorld.FireScript(ui.body, "OnShow")
            Timers()
        end
        Op2(Row("repaint"), function() ui:Paint() end)
        local second = Second()
        if scope.name == "party" then assert(second == "Member targets", "the measured Party part changed") end
        if second then
            if tag == "fresh" then
                result[Row("partCold")] = Op(function() ui:SelectPart(second) end)
                ui:SelectPart(first)
                Timers()
            end
            Op2(Row("partSwitch"), function() ui:SelectPart(second); Timers(); ui:SelectPart(first) end)
        end
        local box = ui.unitBox or ui.groupBox
        local handle = box and box:IsShown() and PlacedHandle(box, ui.groupBox ~= nil)
        if handle then
            Op2(Row("handleClick"), function()
                if handle:GetScript("OnClick") then Click(handle) else M.PreviewSelectionBar.SelectHandle(box, handle, "click") end
                Timers()
                ui:SelectPart(first)
            end)
        end
        ui:SelectPart(first)
        Timers()
        local toggle = FindToggle()
        if toggle then Op2(Row("toggle"), function() Click(toggle); Timers(); Click(toggle) end) end
        ui:SelectPart(first)
        Timers()
        Op2(Row("scopeSwitch"), function() ui:SetScope(scope.other); Timers(); ui:SetScope(scope.name) end)
    end

    State("fresh")
    ui:SelectPart(first)
    Timers()
    for _, key in ipairs(parts) do
        ui:SelectPart(key)
        Timers()
        HideList()
    end
    State("browsed")
    return result
end

local function Min(a, b)
    return { math.min(a[1], b[1]), math.min(a[2], b[2]) }
end
local function Up(x) return math.max(0, math.ceil(x * 1.02 * 10 - 1e-9)) / 10 end

local failures, lines = {}, {}
local pins = assert(BUDGETS[flavor], "missing editor budgets for " .. flavor)
local function SupportedScopes(mw)
    local scopes = {}
    for _, scope in ipairs(SCOPES) do
        if scope.group or scope.name == "all frames" or mw.core.Client.SupportsUnit(scope.name) then
            scopes[#scopes + 1] = scope
        else
            assert(not pins[scope.name], scope.name .. ": a budgeted scope is no longer supported")
            assert(not mw.M.EditorPilot.Open(scope.name), scope.name .. ": unsupported editor opened")
        end
    end
    return scopes
end
local firstWorld = Boot()
local scopes = SupportedScopes(firstWorld)
for _, scope in ipairs(scopes) do
    local result = Measure(scope, false, false, firstWorld)
    firstWorld = nil
    result.coldOpen = Min(result.coldOpen, Measure(scope, true).coldOpen)
    if scope.group then
        -- A turned-off group has no live setting to toggle (menu_editor_frame_off_smoke): its toggle rows run in a world with the group on.
        local on = Measure(scope, false, true)
        result["fresh.toggle"], result["browsed.toggle"] = on["fresh.toggle"], on["browsed.toggle"]
    end
    local budgets = pins[scope.name] or {}
    if mode == "budgets" then lines[#lines + 1] = string.format("        [%q] = {", scope.name) end
    for _, row in ipairs(ROWS) do
        local value, budget = result[row], budgets[row]
        if mode == "budgets" and value then
            lines[#lines + 1] = string.format("            [%q] = { %.1f, %.1f },", row, Up(value[1]), Up(value[2]))
        elseif mode ~= "budgets" then
            if mode == "report" then
                lines[#lines + 1] = string.format("%-8s %-10s %-20s %9.1fk %9.1f KB   budget %s", flavor, scope.name, row,
                    value and value[1] or 0, value and value[2] or 0,
                    budget and string.format("%9.1fk %9.1f KB", budget[1], budget[2]) or "-")
            end
            if value and not budget then failures[#failures + 1] = scope.name .. " " .. row .. " has no budget"
            elseif budget and not value then failures[#failures + 1] = scope.name .. " " .. row .. " was not measured"
            elseif value and (value[1] > budget[1] or value[2] > budget[2] + KB_SLACK) then
                failures[#failures + 1] = string.format("%s %s: %.1fk %.1f KB over budget %.1fk %.1f KB (+%d KB slack)",
                    scope.name, row, value[1], value[2], budget[1], budget[2], KB_SLACK)
            end
        end
    end
    if mode == "budgets" then lines[#lines + 1] = "        }," end
end
if mode == "report" or mode == "budgets" then print(table.concat(lines, "\n")) end
if #failures > 0 then
    error("menu_editor_ops_budget_smoke: " .. flavor .. " editor operation cost regressed:\n  " .. table.concat(failures, "\n  "), 0)
end
print(string.format("menu_editor_ops_budget_smoke: ok (%s, %d scopes: cold open, reopen, scope and part switch, "
    .. "handle click, toggle and repaint within budget)", flavor, #scopes))
