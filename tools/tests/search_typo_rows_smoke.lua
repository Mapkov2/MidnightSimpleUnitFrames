-- search_typo_rows_smoke.lua <repoRoot> [flavor] [locale]
-- The typo pass ranks only the rows the word index names for a misspelled word. Results stay those of a pass over
-- every row, and most rows are never split into words. One place for the everyday wishes of the raw UX reports too:
-- the frames' own setting comes before a companion's or a sub-element's of the same name.
local root, flavor, locale = assert(arg[1]), arg[2] or "Mainline", arg[3] or "enUS"
local mw = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().Open(root, flavor, { page = "home", locale = locale })
local M = mw.M
assert(mw.core.FinalizeLocale() == locale)
local api, state, Rank = M.Search._CoreAPI, M.Search._RenderContext.SEARCH_STATE, M.Search.Rank
local field = M.Search.StaticIndex.TargetField

-- A companion with a font of its own, as the Suite registers one.
assert(M.RegisterSearchProvider("typo-rows", function()
    return { { pageKey = "gameplay", kind = "dropdown", label = M.Tr("Font"), settingKey = "fixture.font", section = "Fixture" } }
end))
api.GetSearchRecords()
for _ = 1, 1000 do
    if #mw.world.widgets.timers == 0 then break end
    mw:RunTimers(1000)
end
assert(state.recordsReady, "the index did not finish")

local misses = {}
local function Leads(query, wanted, limit)
    local shown = {}
    for i, rec in ipairs(api.SearchPages(query)) do
        if i > limit then break end
        local id = field(rec, "settingKey") or field(rec, "controlId") or rec.key
        if id == wanted or field(rec, "controlId") == wanted then return end
        shown[i] = rec.key .. ":" .. rec.label
    end
    misses[#misses + 1] = query .. " does not show " .. wanted .. " in the first " .. limit .. ": " .. table.concat(shown, " | ")
end
if locale == "enUS" then
    Leads("increase raid frame height", "menu2.gf_layout.group.field.height", 1)
    Leads("make raid bars taller", "menu2.gf_layout.group.field.height", 1)
    Leads("make party frames wider", "menu2.gf_layout.group.field.width", 1)
    Leads("color", "opt_colors", 1)
    Leads("buffs bigeer", "auras3.perUnit.player.layout.buffGroupIconSize", 1)
    Leads("share my settings", "menu2.profiles.advanced.export.generate", 1)
elseif locale == "deDE" then
    Leads("Schriftart ändern", "general.fontKey", 3) -- behind the answer to that question and the page Global Font
    Leads("Fünfergruppe breiter machen", "menu2.gf_layout.group.field.width", 1)
    Leads("Einstellungen weitergeben", "menu2.profiles.advanced.export.generate", 1)
    Leads("Buffs größer", "auras3.perUnit.player.layout.buffGroupIconSize", 1)
    Leads("Lebenspunkte", "player.showHP", 6)
    Leads("Farbe", "opt_colors", 1)
end
assert(#misses == 0, table.concat(misses, "\n"))

local function Signature(rows)
    local out = {}
    for i, rec in ipairs(rows) do
        out[i] = table.concat({ tostring(rec.key), tostring(rec.label), tostring(field(rec, "settingKey")),
            string.format("%.4f", rec.score or 0) }, "\031")
    end
    return table.concat(out, "\n")
end
local queries = { "helth", "cstbr", "thret", "partty frame widht", "plauer health numbr", "buffs bigeer", "opacty",
    "schritfart", "lebensblken", "zauberleitse", "taregt", "портерт", "강또", "zzqxv", "portraid shpae", "Schwächugen" }
local wordRows = assert(Rank.WordRows, "the typo pass has no candidate rows")
local every = setmetatable({}, { __index = function() return true end })
-- Each query starts without the recent list, which would answer the second round from the first.
local function Fresh(query)
    state.recentQueries = nil
    return Signature(api.SearchPages(query))
end
local passes, least = 0, math.huge
for _, query in ipairs(queries) do
    local rows
    Rank.WordRows = function(...)
        rows = wordRows(...)
        return rows
    end
    local named = Fresh(query)
    if rows then
        passes = passes + 1
        local count = 0
        for i = 1, #state.records do if rows[i] then count = count + 1 end end
        least = math.min(least, count)
        Rank.WordRows = function() return every end
        assert(Fresh(query) == named, "the word index lost a row of the typo pass for " .. query)
        -- The game searches in slices: the same rows when every time check stops the pass.
        Rank.WordRows, state.recentQueries = wordRows, nil
        local job, sliced = { index = 1, results = {}, fuzzy = {} }, nil
        for _ = 1, 100000 do
            sliced = api.SearchPages(query, job, -1)
            if sliced then break end
        end
        assert(sliced and Signature(sliced) == named, "a typo pass in slices differs for " .. query)
    end
end
Rank.WordRows = wordRows
assert(passes >= 5, "only " .. passes .. " queries took the typo pass")
-- Nearly every row holds Chinese text there, which has no word borders to go by.
assert(locale == "zhCN" or least < #state.records / 10, "the typo pass still ranks " .. least .. " rows at least")

print("search_typo_rows_smoke " .. flavor .. "/" .. locale .. ": " .. passes .. " typo passes equal the full pass, least "
    .. least .. " of " .. #state.records .. " rows")
