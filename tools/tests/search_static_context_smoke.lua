-- Every decoded field must remain identical to the legacy inline encoding.
local root, flavor = assert(arg[1]), arg[2] or "Mainline"
local Rows = assert(loadfile(root .. "/tools/tests/search_static_rows.lua"))()
local suffix = flavor == "Mainline" and "" or "_Classic"
local base = "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/"
local sourceRows, inline, data = Rows.Load(root, base .. "MSUF_Menu2_Search_StaticIndex_Data" .. suffix .. ".lua")
assert(data.StaticIndexContextBlob, "context dictionary missing")
assert(not data.StaticIndexMetadataBlob:match("function %x%x%x%x%x%x%x%x"), "callback address leaked into static search text")
local M = { Search = data, pages = {}, navItems = {}, Tr = function(s) return s end }
function M.PageDescriptor(key) return M.pages[key] end
local ns = { MSUF2 = M, Translate = function(s) return s end }
M.Search.Text = { NormalizeSearchText = function(s) return s:lower():gsub("%s+", " ") end,
    SearchEffectiveLocale = function() return "enUS" end }
function InCombatLockdown() return false end
function UnitAffectingCombat() return false end
function debugprofilestop() return os.clock() * 1000 end
local function Decode()
    M.Search.StaticIndex = nil
    assert(loadfile(root .. "/" .. base .. "MSUF_Menu2_Search_StaticIndex.lua"))("Options", ns)
    local index = M.Search.StaticIndex
    while not index.Advance(debugprofilestop() + 2) do end
    return index
end
local fields = { "key", "label", "kind", "hint", "labelNorm", "hintNorm", "haystack", "searchIdentity",
    "settingKey", "actionKey", "sectionId", "prepareKinds", "prepareContracts", "prepareKind", "prepareValue", "controlId" }
local function Signature(index, row)
    local values = {}
    for i, field in ipairs(fields) do
        values[i] = tostring(row[field] or index.TargetField(row, field) or "")
    end
    return table.concat(values, "\031")
end
local first, expected = Decode(), {}
-- A decoded row owns its search text and shares its page's fields with the page's other rows (a metatable). No row
-- reaches back into the column store or the blob for them.
do
    local rows = first.GetRecords()
    local row = rows[#rows]
    assert(type(rawget(row, "haystack")) == "string", "decoded row does not own its search text")
    local before, original = Signature(first, row), data.StaticIndexBlob
    data.StaticIndexBlob = ""
    assert(row.label ~= nil and Signature(first, row) == before, "decoded row lost its text with the blob")
    data.StaticIndexBlob = original
end
for i, row in ipairs(first.GetRecords()) do
    assert(row[1] == i, "static row ID changed at " .. i)
    assert(row.searchIdentity == sourceRows[i][8], "original search identity changed at " .. i)
    -- The word index reads the row's own text and its metadata apart.
    local own, metadata = row.haystackWords, row.haystackMetadata
    assert(row.haystack:sub(1, own) == sourceRows[i][12]:match("^(.-)|") and (metadata == ""
        or row.haystack:sub(own + 1, own + 1 + #metadata) == " " .. metadata), "word index text changed at " .. i)
    expected[i] = Signature(first, row)
end
local encoded, dictionary = data.StaticIndexBlob, data.StaticIndexContextBlob
data.StaticIndexBlob, data.StaticIndexContextBlob = inline, nil
local second = Decode()
assert(#second.GetRecords() == #expected, "context encoding changed row count")
for i, row in ipairs(second.GetRecords()) do assert(Signature(second, row) == expected[i], "context roundtrip changed row " .. i) end
for _, bad in ipairs({ "@0", "@999999", "@broken" }) do
    data.StaticIndexContextBlob = dictionary
    data.StaticIndexBlob = encoded:gsub("[^\t]+", bad, 1)
    assert(not pcall(Decode), "invalid context reference accepted: " .. bad)
end
local firstLine, tail = encoded:match("^([^\n]+)(.*)$")
for _, mutation in ipairs({ { 8, "@0:broken" }, { 8, "@bad:broken" }, { 12, "@0|@1" }, { 12, "@1,,2|@1" } }) do
    local columns = {}
    for value in (firstLine .. "\t"):gmatch("(.-)\t") do columns[#columns + 1] = value end
    columns[mutation[1]] = mutation[2]
    data.StaticIndexBlob = table.concat(columns, "\t") .. tail
    assert(not pcall(Decode), "invalid identity/text reference accepted")
end
-- One navigation contract can select a different view for each setting key.
local contract = "scope=party=foo|scope=raid=bar"
local function ContractRow(setting, kinds)
    return table.concat({ "sample", "Label", "control", setting, "", "", "label",
        "id\031sample\031" .. setting, "", kinds, contract, "label" }, "\t")
end
data.StaticIndexContextBlob = nil
data.StaticIndexBlob = table.concat({ ContractRow("foo", "scope"), ContractRow("bar", "scope"),
    ContractRow("foo", "scope|view"), ContractRow("foo", "") }, "\n")
local shared = Decode()
for i, expectedView in ipairs({ "party", "raid", "party", "party" }) do
    local target = shared.GetRecords()[i].exactTarget
    assert(target.prepareContracts == contract and target.prepareKind == "scope" and target.prepareValue == expectedView)
    assert(target.prepareKinds == (i == 3 and "scope|view" or "scope"))
end
print("search_static_context_smoke " .. flavor .. ": " .. #expected .. " rows preserve every field; invalid references rejected")
