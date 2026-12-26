-- One record per bar and font setting (State/MSUF_ProfileFields.lua) tells Undo, the page resets and Copy To about it. Every
-- row of the Bars and Fonts pages needs a record of its page that names the place the row writes to, every setting whose
-- name says bar outline, rounded, gradient or highlight one that repaints it on Undo, and the two resets restore exactly
-- the settings whose record names the page.
-- Limit: that a record names the right repaint, and a value saved along with a row's own the right frames, is not checked.
--   lua tools/tests/setting_records_smoke.lua <repo root> <Mainline|Forever|...>
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local client = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local w = World.Open(root, client, { beforeCore = function(world) World.InstallNativeUnitInputs(world) end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true })
local M, ns = w.M, w.core
local Fields, db = ns.ProfileFields, w.env.MSUF_DB
local records = Fields.SettingRecords()
local problems = {}
local function Check(ok, message) if not ok then problems[#problems + 1] = message end end

-- A setting stands in one record.
local file = assert(io.open(root .. "/MidnightSimpleUnitFrames/State/MSUF_ProfileFields.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
local seen, declared = {}, 0
for words in source:gmatch("\n    DeclareSettings(%b())") do
    words = words:match("%[%[(.-)%]%]") or words:match('}, "(.-)"%)$')
    for key in words:gmatch("%S+") do
        Check(not seen[key], key .. " stands in two records")
        seen[key], declared = true, declared + 1
    end
end
assert(declared > 200, "the test no longer finds the declarations")
-- A record asks for a repaint the apply service knows, and a page's record names a place to restore.
local repaints = { healthDivisions = true }
for _, flag in pairs(M.ApplyService.Domains) do repaints[flag] = true end
repaints.applyUnit, repaints.auras = nil, nil -- Undo asks for general domains; only a unit request takes these two.
for key, record in pairs(records) do
    for _, field in ipairs({ "repaint", "repaintShared" }) do
        local flag = record[field]
        Check(flag == nil or repaints[flag], key .. " asks for the unknown repaint " .. tostring(flag))
    end
    local placed = record.general or record.bars or record.root or record.frames
    Check((record.page == "bars" or record.page == "fonts") and placed or not record.page and not placed,
        key .. " names a page without a place, a place without a page or an unknown page")
end

-- Undo knows the setting: what a new profile stores and what the editor's rows write.
local function NamesALook(key)
    key = key:lower()
    return key:find("baroutline", 1, true) or key:find("rounded", 1, true) or key:find("gradient", 1, true)
        or key:find("highlight", 1, true) or key:match("^hl") or key:find("slanted", 1, true) or key:find("gloss", 1, true)
        or key:find("tempmaxhealth", 1, true) or key:find("outlinemode", 1, true)
end
local looks = 0
local function Known(place, key)
    if type(key) ~= "string" or not NamesALook(key) then return end
    looks = looks + 1
    local record = records[key] or records[key .. "R"]
    Check(record and (record.repaint or place == "general" and record.repaintShared),
        place .. "." .. key .. " has no record that repaints it on Undo")
end
for place, config in pairs(db) do
    if type(config) == "table" then for key in pairs(config) do Known(place, key) end end
end
-- A row of the Bars or Fonts page, or a frame's row for one of their settings (page nil): a colour row stands for its R, G
-- and B, a frame's row for every frame.
local PLACES = { general = "general", bars = "bars" }
local function Restored(page, saved)
    local place, key = saved:match("^([%w_]+)%.([%w_]+)$")
    if not place then place, key = "", saved:match("^[%w_]+$") end
    if not key or Fields.IsPrivateKey(key) then return end
    if not records[key] and key:find("Color$") then
        for _, channel in ipairs({ "R", "G", "B" }) do Restored(page, saved .. channel) end
        return
    end
    local record, where = records[key], place == "" and "root" or PLACES[place] or "frames"
    if not page then
        if not record or not record.page then return end
        page = record.page
    end
    Check(record and record.page == page and record[where], "Reset " .. page .. " or Copy To forgets " .. saved)
end
-- What a row saves along with its own value has a record too (fontSlug with fontMonochrome). nameShortenOverride is an old
-- value the rows only clear.
local companions = 0
local function Declared(ui, row)
    local access = M.EditorSpecs.RowAccess(row, M.EditorSpecs.ScopeOf(ui, row))
    local declaration = access and access.declaration
    if not declaration then return end
    local setting = type(declaration.setting) == "table" and declaration.setting or declaration.meta and declaration.meta.setting
    local paths = {}
    for _, list in ipairs({ type(setting) == "table" and (setting.keys or setting.recordPaths) or {},
        declaration.companionWrites or declaration.meta and declaration.meta.companionWrites or {} }) do
        for _, path in ipairs(list) do paths[#paths + 1] = path end
    end
    for _, path in ipairs(paths) do
        local place, key = path:match("^([%w_]+)%.([%w_]+)$")
        if key and place ~= "nameplates" and key ~= "nameShortenOverride" and not Fields.IsPrivateKey(key) then
            companions = companions + 1
            local record = records[key]
            if not record and key:find("Color$") then
                record = records[key .. "R"] and records[key .. "G"] and records[key .. "B"]
            end
            Check(record and (not record.page or not PLACES[place] or record[place]), row.control .. " saves " .. path
                .. " without a record that names the place")
        end
    end
end
local rows, pageRows = 0, 0
for _, scope in ipairs({ "all frames", "player", "target", "party", "raid" }) do
    local ui = Rows.Open(w, scope)
    for _, part in ipairs(ui.parts) do
        for _, row in ipairs(part.pending or part.settings or {}) do
            -- The previews of a border and the choice which frame the page shows are no settings.
            local page, control = tostring(row.control):match("^menu2%.opt%.(%w+)%.global%.(.+)$")
            if (page == "bars" or page == "fonts") and row.savedKey and not control:find("^highlight%.preview%.")
                and control ~= "scope.selector" then
                pageRows = pageRows + 1
                Restored(page, row.savedKey)
                Declared(ui, row)
            elseif row.savedKey then
                Restored(nil, row.savedKey)
            end
            local place, key = tostring(row.savedKey):match("^([%w_]+)%.([%w_]+)$")
            if place then
                rows = rows + 1
                Known(place, key)
            end
        end
    end
end
assert(looks > 80 and rows > 200 and pageRows > 100 and companions > 1000,
    ("the test reads too few settings: %d looks, %d rows, %d of them Bars or Fonts saving %d values"):format(looks, rows, pageRows,
        companions))

-- The resets restore the settings of their page and leave the others alone. The marker stands in every place a page's
-- records name; what the reset left of it is read before the frames repaint.
local STALE = "stale value"
local places = { general = { "general" }, bars = { "bars" }, root = { false },
    frames = { "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena",
        "gf_party", "gf_raid", "gf_mythicraid" } }
-- This world cannot unpack the shipped profile: its own defaults stand in for it.
local factory = Fields.CopySnapshot(db)
ns.MSUF_CreateFactoryDefaultProfile = function() return Fields.CopySnapshot(factory) end
for page, pageKey in pairs({ bars = "opt_bars", fonts = "opt_fonts" }) do
    local before = Fields.CopySnapshot(db)
    local function Each(callback)
        for key, record in pairs(records) do
            for place, tables in pairs(places) do
                if record[place] then
                    for _, name in ipairs(tables) do
                        local config, defaults = db, factory
                        if name then config, defaults = db[name], factory[name] or {} end
                        if config then callback(key, record, name or "profile", config, defaults) end
                    end
                end
            end
        end
    end
    Each(function(key, _, _, config) config[key] = STALE end)
    local read, request = false, M.ApplyService.RequestGeneralDomains
    -- The restored profile is complete once the reset asks for its first repaint.
    M.ApplyService.RequestGeneralDomains = function()
        M.ApplyService.RequestGeneralDomains = request
        Each(function(key, record, name, config, defaults)
            if record.page == page then
                Check(Fields.Equal(config[key], defaults[key]), "Reset " .. page .. " left " .. name .. "." .. key)
            else
                Check(config[key] == STALE, "Reset " .. page .. " changed " .. name .. "." .. key .. " of another page")
            end
        end)
        read = true
        for key in pairs(db) do db[key] = nil end
        for key, value in pairs(before) do db[key] = value end
        return true
    end
    assert(M.ResetPageToDefaults(pageKey), "Reset refused")
    M.ApplyService.RequestGeneralDomains = request
    assert(read, "Reset " .. page .. " asked for no repaint")
    w:RunTimers()
end

-- Copy To moves the frame settings of both pages with the frame's own-settings switch.
for name, page in pairs({ BarsScopeKeys = "bars", FontScopeKeys = "fonts" }) do
    for key, record in pairs(records) do
        Check((M[name][key] == true) == (record.page == page and record.frames == true), "Copy To disagrees about " .. key)
    end
end
assert(#problems == 0, client .. ":\n  " .. table.concat(problems, "\n  "))
print("PASS setting records " .. client .. ": " .. declared .. " settings, " .. looks .. " looks, " .. rows .. " rows, "
    .. pageRows .. " of the Bars and Fonts pages")
