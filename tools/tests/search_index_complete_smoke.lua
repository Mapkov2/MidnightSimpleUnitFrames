-- search_index_complete_smoke.lua <root> <client>
-- Every setting the 8.0 editors build on this client has a static search row: the editors are walked
-- with the same observe hooks the index generator uses (tools/menu_native_search_records.lua, which runs
-- tools/tests/menu_7_parity_smoke.lua), never read back from the index. Each row the walk sees must exist
-- in the client's index file under its page and control ID and show the label the editor shows today.
-- Kept pages and workspace views are proven by tools/menu_schema_coverage.py (--check), which fails on a
-- stale index; this test proves the editor half from the live specs.
local root = assert(arg[1], "root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local classic = flavor == "Vanilla" or flavor == "TBC" or flavor == "Mists"
local indexFile = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex_Data"
    .. (classic and "_Classic" or "") .. ".lua"

local function Escape(value) return (value:gsub("%%", "%%25"):gsub("\031", "%%1F"):gsub("%.", "%%2E")) end

local rows = assert(loadfile(root .. "/tools/tests/search_static_rows.lua"))().Load(root, indexFile)
local indexed = {}
for _, row in ipairs(rows) do indexed[row[8]] = row[2] end

local walk = assert(loadfile(root .. "/tools/menu_native_search_records.lua"))()(flavor)
-- A result line shows only the label and the place: pet and friendly boss rows name their own tab, not the group.
local companions, misplaced = 0, {}
for _, row in ipairs(walk) do
    local field = row.fromEditor and row.controlId:match("^menu2%.gf_layout%.group%.field%.(%a+)")
    local place = field and (field:find("^pets") and "Pet frames" or field:find("^friendlyboss") and "Friendly boss frames")
    if place then
        companions = companions + 1
        if row.editorHint ~= place then misplaced[#misplaced + 1] = row.controlId .. " in '" .. row.editorHint .. "'" end
    end
end
for i = 1, math.min(20, #misplaced) do print("misplaced: " .. misplaced[i]) end
print(string.format("companion places (%s): %d rows, %d misplaced", flavor, companions, #misplaced))
assert(companions > 0 and #misplaced == 0, "pet or friendly boss rows are placed under the group")
local missing, relabeled, checked = {}, {}, 0
for _, row in ipairs(walk) do
    local identity = "id\031" .. Escape(row.pageKey) .. "\031" .. Escape(row.controlId)
    -- A setting is a row an editor offers or one that writes a saved key. Old-page chrome (section
    -- expanders, preview handles, profile tool inputs) writes none; the old pages' copies of the
    -- cooldown anchor are indexed through the editor's own row only.
    local setting = row.fromEditor or row.settingKey and row.settingKey ~= "general.anchorToCooldown"
    local label = indexed[identity]
    if setting then checked = checked + 1 end
    if not setting then
        -- page chrome: not a setting
    elseif not label then
        missing[#missing + 1] = row.pageKey .. " " .. row.controlId .. " (" .. tostring(row.label) .. ")"
    elseif row.fromEditor and label ~= row.label and not row.controlId:find("%.unit%.status%.selected%.")
        and not row.controlId:find("%.unit%.status%.placement%.") then
        -- The status inspector names its rows after the icon it has selected; any icon is the right label.
        relabeled[#relabeled + 1] = row.controlId .. ": index '" .. label .. "', editor '" .. row.label .. "'"
    end
end
-- The cooldown and the stack text of a unit's buffs and debuffs have the same settings: each row names its text.
local LANE_TEXTS = { ["auras3-cooldown-anchor"] = "Cooldown anchor", cooldowntextsize = "Cooldown text size",
    cooldowntextoffsetx = "Cooldown X", cooldowntextoffsety = "Cooldown Y", ["stack-anchor"] = "Stack anchor",
    stacktextsize = "Stack text size", stacktextoffsetx = "Stack X", stacktextoffsety = "Stack Y" }
local laneTexts, unnamed = 0, {}
for _, row in ipairs(walk) do
    local text = row.fromEditor and LANE_TEXTS[row.controlId:match("%.auras%.style%.lane%.%a+%.(.+)$")]
    if text then
        laneTexts = laneTexts + 1
        if row.label ~= text then unnamed[#unnamed + 1] = row.controlId .. ": '" .. row.label .. "'" end
    end
end
for i = 1, math.min(20, #unnamed) do print("unnamed: " .. unnamed[i]) end
print(string.format("lane texts (%s): %d rows, %d unnamed", flavor, laneTexts, #unnamed))
assert(laneTexts > 0 and #unnamed == 0, "cooldown and stack text rows do not name their text")
-- The two "Editing:" scope selectors only switch which frame a page edits; they write no setting.
local SELECTORS = { ["menu2.opt.fonts.global.scope.selector"] = true, ["menu2.opt.colors.advanced.bar.gradient.scope.selector"] = true }
local real = {}
for _, line in ipairs(missing) do
    if not SELECTORS[line:match("^%S+ (%S+)")] then real[#real + 1] = line end
end
table.sort(real)
table.sort(relabeled)
for i = 1, math.min(20, #real) do print("missing: " .. real[i]) end
for i = 1, math.min(20, #relabeled) do print("old label: " .. relabeled[i]) end
print(string.format("search index complete (%s): %d settings, %d index rows, %d missing, %d old labels",
    flavor, checked, #rows, #real, #relabeled))
assert(checked > 3000, "the editor walk found too few settings: " .. checked)
-- One index serves a client family (Midnight with WoW Forever, the three Classic clients): its first client's
-- wording is the one shown; another client's own wording of a shared control stays a search word.
local shared = flavor == "Forever" or flavor == "TBC" or flavor == "Mists"
assert(#real == 0 and (shared or #relabeled == 0), "the search index is not complete for the 8.0 editors; regenerate it "
    .. "(python tools/menu_schema_coverage.py --write --refresh-indexes --lua <lua51>)")
