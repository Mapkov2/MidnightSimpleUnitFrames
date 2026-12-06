-- The generators read a control the editor serves from a spec from that spec, not from the 7.0 page that also
-- draws it (tools/menu_spec_records.lua). Two worlds prove it:
--   page-less: no page builds at all; every spec-owned control still has its catalog record, its schema
--              declaration and its section, so deleting the page body loses nothing;
--   with pages: the page's registration of each spec-owned control is diverted, the spec's record stands in for
--              it, and the only difference the page row shows is the tooltip a spec row has not taken over yet.
local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Records = assert(loadfile(root .. "/tools/menu_spec_records.lua"))()

local function Open()
    local mw = World.Open(root, client, { clientScriptBindings = true })
    local M = mw.M
    M.EditorSpecs.Row({ page = "uf_target", control = "menu2.uf_target.unit.basics.enabled" }, "target")
    local records = Records(M, function() return mw.env.CreateFrame("Frame", nil, mw.env.UIParent) end)
    return mw, M, records
end

local FAMILIES = { "unit.transparency.", "unit.load_condition.", "unit.range_fade." }
local function Family(id)
    for _, prefix in ipairs(FAMILIES) do
        if id:find(prefix, 1, true) then return prefix end
    end
end

-- Page-less world.
local mw, M, records = Open()
assert(#records.order > 0, "no control is owned by a spec: " .. client)
local families = {}
for _, id in ipairs(records.order) do families[Family(id) or "other"] = true end
for _, prefix in ipairs(FAMILIES) do assert(families[prefix], "spec family not owned: " .. prefix) end
assert(records.owned["menu2.gf_layout.group.field.fadeinonshow"], "a group-only spec row is not owned")
records.Build()
assert(records.pageless == #records.order and #records.drift == 0, "page-less build compared against a page")
local Catalog = M.RuntimeControlCatalog
for _, id in ipairs(records.order) do
    local entry = records.owned[id]
    local record = assert(Catalog.Get(id), "spec-owned control has no catalog record: " .. id)
    assert(record.pageKey == entry.page, "wrong page for " .. id .. ": " .. tostring(record.pageKey))
    -- A group row keys its setting by the group it runs in (Schema.GroupKeys); its declaration below names it.
    assert(id:find("^menu2%.gf_") or record.settingKey and record.settingKey ~= "", "no setting key for " .. id)
    local declaration = assert(record.widget and record.widget._msuf2ControlSchema, "no schema declaration for " .. id)
    assert(declaration.id == id and declaration.setting, "schema declaration does not name its setting: " .. id)
    local parent = record.widget:GetParent()
    local disclosure = parent and parent._msuf2CollapsibleEntry
    assert(entry.section and disclosure and disclosure.stateKey == entry.page .. ":" .. entry.section,
        "section missing for " .. id)
end

-- With pages: the page registration is diverted; only the known tooltip carry-over may differ.
local mwPages, Mp, withPages = Open()
local pages = {}
for _, id in ipairs(withPages.order) do
    local page = withPages.owned[id].page
    if not pages[page] then pages[page] = true; pages[#pages + 1] = page end
end
table.sort(pages)
assert(mwPages:Select("home"))
for _, page in ipairs(pages) do
    assert(Mp.BuildPageEntry(page, true), "page refused: " .. page)
    local entry = Mp.cache[page]
    for _ = 1, 3 do
        for _, section in pairs(entry.sections or {}) do
            local disclosure = section._msuf2CollapsibleEntry
            if disclosure then disclosure.SetOpenImmediate(true) end
        end
        mwPages:RunTimers()
    end
end
local diverted = 0
for _, id in ipairs(withPages.order) do
    -- Before Build the catalog must not hold the page's own record of a spec-owned control.
    assert(not Mp.RuntimeControlCatalog.Get(id), "page registered a spec-owned control: " .. id)
    diverted = diverted + 1
end
withPages.Build()
-- D1 deleted the page bodies: no page may draw a spec-owned control any more.
assert(withPages.pageless == #withPages.order, "a page still draws a spec-owned control")
for _, line in ipairs(withPages.drift) do
    assert(line:find("tip only on the page row", 1, true), "spec row drifted from its page row: " .. line)
end
for _, id in ipairs(withPages.order) do assert(Mp.RuntimeControlCatalog.Get(id), "lost record: " .. id) end
print(string.format("PASS spec records %s: %d owned controls (%d without a page, %d tooltips still on the page row)",
    client, #records.order, records.pageless, #withPages.drift))
