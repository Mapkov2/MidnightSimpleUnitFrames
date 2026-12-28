-- search_words_complete_smoke.lua <root>
-- The everyday search words and the settings fit together, on both client families:
--   * every setting of the static index has German and English words (tools/search_words/setting_words.<locale>.tsv).
--     A setting without them is printed as "no search words<TAB>id<TAB>place > name (kind)";
--     tools/search_words/new_settings.py turns these lines into the list to fill in;
--   * every id in the word lists names a row of the index, so that no entry goes dead after a rename. "<area>.*" names an
--     area with rows. Dashboard cards and the Forever swing timer colour swatches are runtime rows, not static ones.
-- MSUF Suite checks its own settings (suite_search_words_contract.lua).
local root = assert(arg[1], "root required"):gsub("\\", "/"):gsub("/$", "")
local RUNTIME_ONLY = { "^menu2%.home%.dashboard%.", "^menu2%.swingtimers%." }
local Rows = assert(loadfile(root .. "/tools/tests/search_static_rows.lua"))()

local known, settings = {}, {}
local function Know(id)
    known[id] = true
    -- The area as the word ranking reads it (AddWords).
    local area = id:match("^menu2%.[^.]+%.[^.]+") or id:match("^[^.]+%.[^.]+")
    if area then known[area .. ".*"] = true end
end
for _, file in ipairs({ "", "_Classic" }) do
    local index = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex_Data" .. file .. ".lua"
    for _, row in ipairs(Rows.Load(root, index)) do
        local label, kind, key, place = row[2], row[3], row[4], row[6]
        local id = row[8] and row[8]:match("^id\031[^\031]*\031(.*)$")
        if id then
            id = id:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
            Know(id)
            id = id:gsub("^menu2%.uf_%a+%.", "menu2.uf_*.")
            Know(id)
        end
        for i = 1, #row do
            if type(row[i]) == "string" and row[i]:find("^[%w_]+%.[%w_.]+$") then known[row[i]] = true end
        end
        -- A shortcut to a setting needs no words of its own: the setting has them.
        local shortcut = kind == "button" and (label:find("^Open .* settings$") or label:find("^Search for "))
        if (id or key ~= "") and not shortcut then
            settings[id or key] = { key = key, text = (place ~= "" and place .. " > " or "") .. label .. " (" .. kind .. ")" }
        end
    end
end

local lists, dead = {}, {}
for _, list in ipairs({ "", ".deDE", ".enUS" }) do
    local ids, count = {}, 0
    for line in io.lines(root .. "/tools/search_words/setting_words" .. list .. ".tsv") do
        for id in (line:match("^([^\t#]+)\t") or ""):gmatch("[^,]+") do
            ids[id], count = true, count + 1
            local runtime = false
            for _, pattern in ipairs(RUNTIME_ONLY) do runtime = runtime or id:find(pattern) ~= nil end
            if not known[id] and not runtime then dead[#dead + 1] = id end
        end
    end
    assert(count > 1000, "setting_words" .. list .. ".tsv lost its settings: " .. count)
    if list ~= "" then lists[#lists + 1] = ids end
end
local missing, count = {}, 0
for id, setting in pairs(settings) do
    count = count + 1
    for _, ids in ipairs(lists) do
        if not (ids[id] or ids[setting.key]) then missing[#missing + 1] = id .. "\t" .. setting.text break end
    end
end
table.sort(missing)
for _, line in ipairs(missing) do print("no search words\t" .. line) end
print(string.format("search words: %d settings, %d without words, %d dead ids", count, #missing, #dead))
assert(count > 2000, "the index lost its settings: " .. count)
assert(#dead == 0, "search word ids without an index row: " .. table.concat(dead, ", ", 1, math.min(#dead, 40)))
assert(#missing == 0, "settings without search words: run python tools/search_words/new_settings.py")
