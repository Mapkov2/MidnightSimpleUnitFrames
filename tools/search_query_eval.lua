-- Offline only. Scores search query sets against the real menu search and counts Lua calls.
--   lua tools/search_query_eval.lua <root> <flavor> <queries.tsv|-> [out.tsv] [locale]
-- queries.tsv columns: query, wanted (settingKey, controlId or "page:<key>"), kind, client.
-- A query hits when a result in the first five names the wanted setting (its exact target's
-- settingKey or controlId, any folded member of it, or the page for "page:<key>"); a section result does not.
-- Prints the call counts of the first index build and of typing, then hit rates per kind.
local root, flavor, queryPath, outPath = assert(arg[1]), arg[2] or "Mainline", arg[3], arg[4]
local locale = arg[5] or "enUS"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { page = "home", locale = locale })
local M = mw.M
assert(mw.core.FinalizeLocale() == locale, "menu language did not load: " .. locale)
local api = M.Search._CoreAPI
local field = M.Search.StaticIndex.TargetField

local calls = 0
local function Count() calls = calls + 1 end
local function Measure(fn)
    calls = 0
    debug.sethook(Count, "c")
    fn()
    debug.sethook()
    return calls
end
local function Drain()
    for _ = 1, 2000 do
        if #mw.world.widgets.timers == 0 then return end
        mw:RunTimers(1000)
    end
    error("search did not finish")
end

local build = Measure(function() api.GetSearchRecords() Drain() end)
local records = api.GetSearchRecords()
local typed = Measure(function()
    local q = ""
    for ch in ("health text"):gmatch(".") do
        q = q .. ch
        if #q >= 2 then api.SearchPages(q) end
    end
end)
print(string.format("COUNTS flavor=%s records=%d build_calls=%d typing_calls(health text, 10 queries)=%d",
    flavor, #records, build, typed))

if not queryPath then return end

local Names
function Names(rec, wanted)
    if wanted:sub(1, 5) == "page:" then return rec.key == wanted:sub(6) and rec.kind == "page" end
    local setting, control = field(rec, "settingKey"), field(rec, "controlId")
    if setting == wanted or control == wanted then return true end
    -- A unit-frame setting is wanted on any frame ("menu2.uf_*.<path>"); folded frames count too.
    if control and wanted:find("menu2.uf_*.", 1, true) == 1
        and (control:gsub("^menu2%.uf_%a+%.", "menu2.uf_*.")) == wanted then return true end
    -- A section result opens a group, not the setting: it scores only with SEARCH_EVAL_SECTIONS=1.
    local section = rawget(rec, "sectionMembers")
    if section then
        if not os.getenv("SEARCH_EVAL_SECTIONS") then return false end
        for i = 1, #section do if Names(section[i], wanted) then return true end end
        return false
    end
    local members = rawget(rec, "foldMembers")
    if members then
        for i = 1, #members do
            local m = members[i]
            if m.settingKey == wanted or m.controlId == wanted then return true end
        end
    end
    return false
end

local stats, misses = {}, {}
local out = outPath and assert(io.open(outPath, "wb"))
local file = assert(io.open(queryPath, "rb"))
local queryCalls, n = 0, 0
for line in file:lines() do
    line = line:gsub("\r$", "")
    local query, wanted, kind, client = line:match("^([^\t]*)\t([^\t]*)\t?([^\t]*)\t?([^\t]*)")
    if query and query ~= "" and query ~= "query" and (client == "" or client == nil or client == "both"
        or client:lower() == flavor:lower() or (client == "retail" and flavor == "Mainline")) then
        kind = (kind ~= "" and kind) or "?"
        local results
        if os.getenv("SEARCH_EVAL_COUNT") then
            queryCalls = queryCalls + Measure(function() results = api.SearchPages(query) end)
        else
            results = api.SearchPages(query)
        end
        n = n + 1
        local rank
        for i = 1, math.min(5, #results) do
            if Names(results[i], wanted) then rank = i break end
        end
        local s = stats[kind] or { n = 0, hit = 0 }
        stats[kind] = s
        s.n, s.hit = s.n + 1, s.hit + (rank and 1 or 0)
        local top = {}
        for i = 1, math.min(5, #results) do
            local r = results[i]
            top[i] = tostring(r.key) .. ":" .. tostring(r.label) .. "{" .. tostring(field(r, "settingKey") or field(r, "controlId") or "") .. "}"
        end
        if out then out:write(table.concat({ query, wanted, kind, tostring(rank or 0), table.concat(top, " | ") }, "\t"), "\n") end
        if not rank then misses[#misses + 1] = query .. "  ->  " .. wanted end
    end
end
file:close()
if out then out:close() end
local total, hits = 0, 0
local kinds = {}
for kind in pairs(stats) do kinds[#kinds + 1] = kind end
table.sort(kinds)
for _, kind in ipairs(kinds) do
    local s = stats[kind]
    total, hits = total + s.n, hits + s.hit
    print(string.format("KIND %-12s %5d/%5d %.1f%%", kind, s.hit, s.n, 100 * s.hit / s.n))
end
print(string.format("TOTAL %d/%d %.1f%%  avg_calls_per_query=%d", hits, total, total > 0 and 100 * hits / total or 0,
    n > 0 and math.floor(queryCalls / n) or 0))
