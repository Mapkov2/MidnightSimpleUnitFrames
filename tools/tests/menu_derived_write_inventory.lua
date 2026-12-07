-- Remaining scalar writes use declared schema policies rather than copied paths.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local function Read(path)
    local file = assert(io.open(root .. "/" .. path, "rb"))
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return source
end
local base = "MidnightSimpleUnitFrames_Options/Shell/Menu2/"
local frozen = assert(loadfile(root .. "/tools/tests/menu_schema_setter_legacy.lua"))()
-- A policy's marker sits at its write site: the 7.0 page file, or the Specs site that replaced the page body (a page file the
-- menu no longer ships is simply not there).
local function Marked(path, id)
    local file = io.open(root .. "/" .. path, "rb")
    if not file then return false end
    local source = file:read("*a")
    file:close()
    for list in source:gmatch("%-%-%[%[schema setter: ([%w., ]+)%]%]") do
        for item in list:gmatch("[^,%s]+") do
            if item == id then return true end
        end
    end
    return false
end
local function Sited(fixture, id)
    return fixture.path ~= nil and Marked(fixture.path, id) or (fixture.spec ~= nil and Marked(fixture.spec.path, id))
end
for _, id in ipairs({ "J5.GroupAuras.AutoBlacklist", "J5.GlobalBars.OutlineTexture", "J5.ClassPower.SourceToggle",
    "J5.ClassPower.Alpha", "J5.ClassPower.NilDropdown", "J5.Schema.Selected" }) do
    assert(frozen[id], "missing frozen scalar differential: " .. id)
    assert(Sited(frozen[id], id), "remaining hand-written scalar setter: " .. id)
end
-- A fixture whose noWriteTable names where its write went carries no marker (menu_schema_setter_parity.lua checks its evidence).
local count = 0
for id, fixture in pairs(frozen) do
    if id:match("^J5%.") then
        assert(fixture.noWriteTable or Sited(fixture, id), "lost derived policy: " .. id)
        count = count + 1
    end
end
assert(count >= 75, "missing positional container or history-owned scalar conversions")
local ignored = { GlobalFonts = true, UnitText = true, GroupBars = true, UnitSectionShared = true, ColorPainter = true }
-- PORT7 moves page code into Model\, Tools\ and Public\ (as Model_<page>, Tools_<page>): the budget follows the code.
local homes = { Pages = "", Model = "Model_", Tools = "Tools_", Public = "" }
local manifest, seen, hand = Read("tools/module-manifest.json"), {}, 0
for path in manifest:gmatch('"path": "([^"\n]+%.lua)"') do
    local folder, page = path:match("^MidnightSimpleUnitFrames_Options/Shell/Menu2/(%a+)/MSUF_Menu2_(.+)%.lua$")
    local prefix = homes[folder]
    page = prefix and (page:sub(1, #prefix) == prefix and page:sub(#prefix + 1) or page)
    if page and not ignored[page] and not seen[path] then
        seen[path] = true
        -- The manifest can still list a page the menu no longer ships; the manifest tests own that, not this count.
        local file = io.open(root .. "/" .. path, "rb")
        if file then
            local _, found = file:read("*a"):gsub("%f[%a]set%s*=%s*function%f[%W]", "")
            file:close()
            hand = hand + found
        end
    end
end
assert(hand <= 45, "remaining J5 hand setter count grew: " .. hand .. " (budget 45; baseline 116)")
print("PASS remaining scalar writes: " .. count .. " frozen policies; owned hand setters 116 -> " .. hand)
-- A native owner may normalize away non-search metadata. It must preserve
-- the declaration's physical companion writes when re-owning the same widget.
local namespace = { Client = { IsForever = false }, MSUF2 = { Widgets = {} }, CPBuilders = { ExtraAuraDefaults = {} } }
assert(loadfile(arg[2] or root .. "/" .. base .. "MSUF_Menu2_ControlSchema.lua"))("Options", namespace)
local schema = namespace.MSUF2.ControlSchema
local widget = {
    _msuf2RuntimeControlRecord = { controlId = "companion.owner", kind = "color", label = "Color" },
    _msuf2SearchMeta = {},
    _msuf2CommandAction = { get = function() return 0 end, set = function() end },
}
schema.Custom(widget, { id = "companion.owner", kind = "color", scope = "colors", applyDomain = "colors",
    setting = "general.foreground", meta = { companionWrites = { "general.background" } },
    customSetReason = "Writes the foreground and initializes its sibling map." })
schema.Owned(widget, "colors", "colors")
assert(schema.MatchesWrite(widget._msuf2ControlSchema, "general.background"), "native ownership lost companion writes")
print("PASS companion write contract survives native metadata normalization")
