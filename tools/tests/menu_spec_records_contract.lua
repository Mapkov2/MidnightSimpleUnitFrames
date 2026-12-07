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

-- Late registration: a block that fills the registry from tables a later-loaded module owns runs when a lookup asks for a key of
-- one of its families (the first two or three segments of the spec key), and only then. The families a block names must cover
-- every key it adds or changes, or a lookup would miss a row that the all-at-once registration used to find.
local function LateBlocks(Specs)
    local late
    for i = 1, 60 do
        local name, value = debug.getupvalue(Specs.Late, i)
        if not name then break end
        if name == "late" then late = value end
    end
    assert(late, "Specs.Late keeps no table of late blocks")
    local blocks, seenBlock = {}, {}
    for _, byFamily in pairs(late) do
        for _, list in pairs(byFamily) do
            for _, block in ipairs(list) do
                if not seenBlock[block] then seenBlock[block] = true; blocks[#blocks + 1] = block end
            end
        end
    end
    return blocks
end
local function Declared(list, key)
    local two, three = key:match("^[^.]+%.[^.]+"), key:match("^[^.]+%.[^.]+%.[^.]+")
    for _, family in ipairs(list or {}) do
        if family == two or family == three then return true end
    end
end
local function SnapshotSpecs(map)
    local copy = {}
    for key, value in pairs(map) do
        local fields = {}
        if type(value) == "table" then for field, item in pairs(value) do fields[field] = item end end
        copy[key] = { value = value, fields = fields }
    end
    return copy
end
local function OpenLate()
    local lateWorld = World.Open(root, client, { clientScriptBindings = true })
    local Specs = lateWorld.M.EditorSpecs
    local blocks = LateBlocks(Specs)
    assert(#blocks > 0, "no late block is registered")
    local where = {}
    for _, block in ipairs(blocks) do where[block] = debug.getinfo(block.register, "S") end
    local function Pending()
        local count = 0
        for _, block in ipairs(blocks) do if block.register then count = count + 1 end end
        return count
    end
    assert(Pending() == #blocks, "a late block ran before any lookup")
    return Specs, blocks, where, Pending
end
local function Setting(page, control) return { page = page, control = control } end
local function LateLookups()
    local Specs, blocks, _, Pending = OpenLate()
    -- A key of a family no late block names runs none.
    assert(Specs.Row(Setting("uf_target", "menu2.uf_target.unit.basics.enabled"), "target"), "the basics switch has no row spec")
    assert(Pending() == #blocks, "a lookup of a key outside every late family ran a block")
    -- A key of one family runs the blocks of that family and no other.
    local load = Setting("uf_player", "menu2.uf_player.unit.load_condition.loadcondhidesolo")
    assert(Specs.Row(load, "player"), "the load condition row is missing after its family was reached")
    assert(Pending() == #blocks - 1, "a load condition lookup ran " .. (#blocks - Pending()) .. " late blocks")
    -- A block registered after its family was reached still runs at the next lookup of that family.
    local ran = false
    Specs.Late(function() ran = true end, { rows = { "unit.load_condition" } })
    Specs.Row(load, "player")
    assert(ran, "a block registered after its family was reached never ran")
    -- The presence lookup runs the block that gives the castbar switch its own row, and only that one.
    local switch = Specs.PresenceFor(Setting("uf_player", "menu2.uf_player.unit.castbar.enabled"), "player")
    assert(switch and switch.row, "the castbar switch has no row of its own once its family was reached")
    assert(Pending() == #blocks - 2, "a castbar presence lookup ran " .. (#blocks - 1 - Pending()) .. " late blocks")
    -- A block that builds on an earlier block of its file (the class power swatches use the first block's Swatch) runs that block
    -- first and no other of the file, whichever family asks.
    Specs.Row(Setting("opt_colors", "menu2.colors.advanced.class_power.probe"), "all frames")
    assert(Pending() == #blocks - 4, "a class power colors lookup ran " .. (#blocks - 2 - Pending()) .. " late blocks, not 2")
end
-- Every block adds or changes only keys of its declared families and replaces no other block's entry. They run later file
-- positions first: the order that finds a block using what an earlier block of its file sets up unless it names that block (after).
local function LateFamilies()
    local Specs, blocks, where, Pending = OpenLate()
    table.sort(blocks, function(a, b)
        local x, y = where[a], where[b]
        if x.short_src ~= y.short_src then return x.short_src > y.short_src end
        return x.linedefined > y.linedefined
    end)
    local function RunBlock(block, ran)
        local register = block.register
        if not register then return end
        block.register = nil
        ran[#ran + 1] = block
        if block.families.after then RunBlock(block.families.after, ran) end
        register()
    end
    for _, block in ipairs(blocks) do
        local rows, presence = SnapshotSpecs(Specs.rows), SnapshotSpecs(Specs.presence)
        local ran = {}
        RunBlock(block, ran)
        local function Allowed(kind, key)
            for _, member in ipairs(ran) do
                if Declared(member.families[kind], key) then return true end
            end
        end
        for key, entry in pairs(Specs.rows) do
            local before = rows[key]
            if not before then
                assert(Allowed("rows", key), "a late block adds the row " .. key .. " outside its families")
            elseif before.value ~= entry then
                error("a late block replaces the row " .. key)
            end
        end
        for key, entry in pairs(Specs.presence) do
            local before = presence[key]
            if before and before.value ~= entry then error("a late block replaces the presence spec " .. key) end
            if not before then
                assert(Allowed("presence", key), "a late block adds the presence spec " .. key .. " outside its families")
            else
                for field, item in pairs(entry) do
                    if before.fields[field] ~= item then
                        assert(Allowed("presence", key), "a late block changes the presence spec " .. key .. " outside its families")
                    end
                end
            end
        end
    end
    assert(Pending() == 0, "a late block is left pending")
end
LateLookups()
LateFamilies()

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
