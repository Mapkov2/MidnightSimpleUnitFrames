-- Responsibility boundaries and the complete pre-split search rows are pinned.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local base = root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/"
local function Read(path)
    local file = assert(io.open(path, "rb"), "missing responsibility module: " .. path)
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return source
end
local partial = { MSUF2 = {}, Require = function() return function() end end }
assert(loadfile(base .. "Pages/MSUF_Menu2_Auras.lua"))("Options", partial)
assert(partial.MSUF2.AurasParts == nil, "unavailable aura providers published a partial dependency handoff")
local groups = {
    { "Pages/MSUF_Menu2_AdvancedClassPower", "Layout" },
    { "Pages/MSUF_Menu2_Group", "Portrait", "Order" },
    { "Pages/MSUF_Menu2_Auras_CustomWorkspace", "Lists", "Style", "Setup" },
    { "Pages/MSUF_Menu2_Auras", "Style", "Layout", "Blacklist", "Workspace" },
    { "Pages/MSUF_Menu2_GlobalBars", "Textures", "Shapes", "Highlights" },
    { "Pages/MSUF_Menu2_GroupIndicators", "Spells", "SpellControls" },
    { "MSUF_Menu2_Window", "Chrome", "Lifecycle" },
    { "Pages/MSUF_Menu2_AdvancedColors", "Text", "Frames", "Host" },
}
for _, group in ipairs(groups) do
    local document = group[1] == "MSUF_Menu2_Window" and "MSUF_Menu2.xml"
        or group[1]:find("GlobalBars", 1, true) and "MSUF_Menu2_AfterUnitPreview.xml" or "MSUF_Menu2_AfterGroupPreview.xml"
    local manifest, previous = Read(base .. document):gsub("\\", "/"), 0
    for index = 1, #group do
        local path = group[1] .. (index == 1 and "" or "_" .. group[index]) .. ".lua"
        local source = Read(base .. path)
        local _, lines = source:gsub("\n", "")
        assert(lines <= 1200, path .. ": " .. lines .. " lines exceed responsibility budget 1200")
        assert(not source:find("loadfile", 1, true), path .. ": runtime file loading replaced the manifest")
        local position = assert(manifest:find('file="' .. path .. '"', 1, true), path .. ": absent from load manifest")
        assert(position > previous, path .. ": responsibility modules changed load order")
        previous = position
    end
end
local function Adler(source)
    local a, b = 1, 0
    for index = 1, #source do a = (a + source:byte(index)) % 65521; b = (b + a) % 65521 end
    return b * 65536 + a
end
local hot = {
    { "Pages/MSUF_Menu2_Group_Order.lua", "DrawGrowthMiniPreview", 3587444972 },
    -- Source bodies stay byte-for-byte identical; moving them adds no calls,
    -- closures or tables to their event/animation callbacks.
    { "MSUF_Menu2_Window.lua", "AnimateWindowLayout", 31766041 },
    { "MSUF_Menu2_Window.lua", "InstallWindowDragInteractions", 1014960673 },
    { "Pages/MSUF_Menu2_GroupIndicators_Spells.lua", "SpellTilePendingDragOnUpdate", 3826771942 },
    { "Pages/MSUF_Menu2_Auras_Blacklist.lua", "EnsureAuraCombatScanner", 1504377539 },
}
for _, row in ipairs(hot) do
    local source = Read(base .. row[1])
    local body = assert(source:match("(local function " .. row[2] .. "%b().-\nend)\n"), "hot callback missing: " .. row[2])
    assert(Adler(body) == row[3], "moving a module changed its hot callback: " .. row[2])
end
-- The reviewed inventory retains the profile-workbench actions and moves the
-- fixed-scope Misc target rows into one Group Frames control. The 17 workbench
-- actions now belong to their contextual pages; all remaining rows stay pinned.
-- menu_feature_legacy_routes_smoke exercises the old identities against these
-- new owners through the real search target route, including reset and no-action checks.
-- The spell-cost mark adds one Mainline text input and its mode option.
-- Existing 4520 identities and all Classic rows were compared to the prior index.
-- Focus color adds its switch and swatch; existing semantic rows are unchanged.
-- Native artwork adds its two switches to both inventories; existing identities are preserved.
-- 2026-11-05: add the three Mana display controls; retain the concurrent slot-font rows.
-- 2026-11-06: five independent group color controls; both generated indexes retained every prior identity.
-- 2026-11-06: opt-in name format adds one control in each Fonts scope; prior search identities remain.
-- Beta 1 regenerates both families with the new menu context; all prior identities remain.
-- Beta 2 adds Mute MSUF menu sounds in both families and the Target/Focus faction switches in Mainline.
-- Beta 3 adds five Forever consumption selectors and refreshes their status control metadata.
-- RC3 includes the Druid form, castbar timer, nameplate and group status controls.
-- Both current generated indexes retain all 8 relocated action identities below.
-- 7.0.3: 28 Mainline and 27 Classic additions; all 7.021 identities retained.
-- 2026-11-24: one earlier row per family plus 30 for 3D portrait background color, opacity and rotation; all identities retained.
-- 7.0.52 Beta 3 adds the group target highlight thickness and layer controls.
-- Each index retains the guided setup and adds 65 controls for target spacing, bar divisions and texture motion.
-- Each family adds five glow choices, twelve aura opacity sliders, resource alignment and the GCD switch and color.
-- The existing HP division identities now expose a dropdown with two gap widths.
local indexes = {
    { "", 5073, 611864056 },
    { "_Classic", 4403, 3404477345 },
}
local moved = {
    { "opt_colors", "workbench_accessibility", "accessibility", "preview review" },
    { "profiles", "workbench_versions", "version", "delete restore save" },
    { "profiles", "workbench_display", "display", "record save" },
    { "profiles", "profiles_io", false, "menu2.profiles.advanced.import.review" },
}
local StaticRows = assert(loadfile(root .. "/tools/tests/search_static_rows.lua"))()
local function CheckMovedActions(decoded)
    local rows, count = {}, 0
    for _, columns in ipairs(decoded) do
        assert(columns[1] ~= "profile_tools", "obsolete workbench page still owns indexed actions")
        assert(columns[1] ~= "edit_selection", "retired alignment page remains indexed")
        rows[columns[8]] = columns
    end
    for _, owner in ipairs(moved) do
        for suffix in owner[4]:gmatch("%S+") do
            local id = owner[3] and "menu2.profile.tools.profiles." .. owner[3] .. "." .. suffix or suffix
            local identity = "id" .. string.char(31) .. owner[1] .. string.char(31) .. id:gsub("%.", "%%2E")
            local columns = assert(rows[identity], "relocated search identity missing: " .. id)
            assert(columns[1] == owner[1] and columns[3] == "button" and columns[9] == owner[2],
                "relocated action lost its page, kind or section: " .. id)
            count = count + 1
        end
    end
    assert(count == 8, "relocated action inventory is incomplete")
end
for _, row in ipairs(indexes) do
    local source = Read(base .. "Search/MSUF_Menu2_Search_StaticIndex_Data" .. row[1] .. ".lua")
    local decoded, blob = StaticRows.Load(root,
        "MidnightSimpleUnitFrames_Options/Shell/Menu2/Search/MSUF_Menu2_Search_StaticIndex_Data" .. row[1] .. ".lua")
    assert(tonumber(source:match("StaticIndexRecordCount = (%d+)")) == row[2], "static search control count changed")
    CheckMovedActions(decoded)
    local glow, opacity, align, gcd = 0, 0, 0, 0
    for _, columns in ipairs(decoded) do
        local id = columns[8]:gsub("%%2E", ".")
        if id:match("%.msuf2_castbar_glow_mode$") then glow = glow + 1
        elseif id:match("%.layout%.icon%-opacity$") then opacity = opacity + 1
        elseif id:match("%.style%.text%.text%.anchor$") then align = align + 1
        elseif id:find(".castbar.gcd.override.", 1, true) then gcd = gcd + 1 end
    end
    assert(glow == 5 and opacity == 12 and align == 1 and gcd == 2, "unit visual settings missing from search")
    assert(Adler(blob) == row[3], "static search rows changed: " .. row[1])
end
print("PASS menu page responsibilities: <=1200 lines; reviewed static search inventory and 8 ownership moves preserved")
