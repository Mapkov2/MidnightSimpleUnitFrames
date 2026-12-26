-- Responsibility boundaries and the complete pre-split search rows are pinned.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local base = root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/"
local function Read(path)
    local file = assert(io.open(path, "rb"), "missing responsibility module: " .. path)
    local source = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return source
end
local partial = { MSUF2 = {}, Require = function() return function() end end, UFPreview = { RequestRefresh = function() end } }
assert(loadfile(base .. "Model/MSUF_Menu2_Model_Auras.lua"))("Options", partial)
assert(partial.MSUF2.AurasParts == nil, "unavailable aura providers published a partial dependency handoff")
local groups = {
    { "Model/MSUF_Menu2_Model_ClassPower", "Tools/MSUF_Menu2_Tools_ClassPowerQuickSetup" },
    { "Model/MSUF_Menu2_Model_Group", "Tools/MSUF_Menu2_Tools_Group", "Order" },
    { "Tools/MSUF_Menu2_Tools_AuraLists", "Blacklists", "Containers" },
    { "Model/MSUF_Menu2_Model_Auras", "Tools/MSUF_Menu2_Tools_Auras", "Model/MSUF_Menu2_Model_Auras_Group",
        "Model/MSUF_Menu2_Model_Auras_Custom" },
    { "Model/MSUF_Menu2_Model_Bars", "Textures", "Shapes" },
    { "Tools/MSUF_Menu2_Tools_Bars" },
    { "MSUF_Menu2_EditorRoutes" },
    { "Model/MSUF_Menu2_Model_GroupIndicators", "Tools/MSUF_Menu2_Tools_GroupIndicators", "Spells",
        "Tools/MSUF_Menu2_Tools_GroupIndicators_Spells", "Model/MSUF_Menu2_Model_GroupIndicators_SpellControls" },
    { "MSUF_Menu2_WindowControls", "MSUF_Menu2_Window", "MSUF_Menu2_Window_Chrome", "MSUF_Menu2_Window_Lifecycle",
        document = "MSUF_Menu2.xml" },
    { "Model/MSUF_Menu2_Model_Colors_Meta", "Model/MSUF_Menu2_Model_Colors", "Public/MSUF_Menu2_Colors",
        "Model/MSUF_Menu2_Model_Colors_Text", "Public/MSUF_Menu2_Colors_Text", "Model/MSUF_Menu2_Model_Colors_Frames",
        "Public/MSUF_Menu2_Colors_Frames", "Public/MSUF_Menu2_Colors_Host", "Model/MSUF_Menu2_Model_Colors_Group",
        "Public/MSUF_Menu2_Colors_Group", "Model/MSUF_Menu2_Model_Colors_Resources", "Public/MSUF_Menu2_Colors_Resources" },
    { "Model/MSUF_Menu2_Model_Advanced", "Public/MSUF_Menu2_Advanced" },
    { "Model/MSUF_Menu2_Model_UnitSectionShared", "Tools/MSUF_Menu2_Tools_UnitSectionShared",
        "Model/MSUF_Menu2_Model_UnitStatusSection", "Preview/MSUF_Menu2_UnitText_NameSample", "Model/MSUF_Menu2_Model_UnitText",
        "Tools/MSUF_Menu2_Tools_UnitRangeFade", "Model/MSUF_Menu2_Model_UnitTextureLayer",
        "Tools/MSUF_Menu2_Tools_UnitTextureLayer", "Model/MSUF_Menu2_Model_UnitVisual_Power", "Model/MSUF_Menu2_Model_UnitVisual_Castbar",
        "Model/MSUF_Menu2_Model_UnitDispel", "Model/MSUF_Menu2_Model_UnitSections_Page",
        document = "MSUF_Menu2_AfterUnitPreview.xml" },
    { "Preview/MSUF_Menu2_UnitArenaTrinket" },
    { "Model/MSUF_Menu2_Model_Unit", "Model/MSUF_Menu2_Model_UnitCopy", "Tools/MSUF_Menu2_Tools_Unit", document = "MSUF_Menu2_AfterSearch.xml" },
}
for _, group in ipairs(groups) do
    local document = group.document or group[1]:find("Bars", 1, true) and "MSUF_Menu2_AfterUnitPreview.xml"
        or "MSUF_Menu2_AfterGroupPreview.xml"
    local manifest, previous = Read(base .. document):gsub("\\", "/"), 0
    for index = 1, #group do
        local name = group[index]
        if index > 1 and not name:find("/", 1, true) and not name:match("^MSUF_Menu2_") then name = group[1] .. "_" .. name end
        local path = name .. ".lua"
        local source = Read(base .. path)
        local _, lines = source:gsub("\n", "")
        assert(lines <= 1200, path .. ": " .. lines .. " lines exceed responsibility budget 1200")
        assert(not source:find("loadfile", 1, true), path .. ": runtime file loading replaced the manifest")
        assert(not path:find("^Model/") or not (source:find("CreateFrame", 1, true) or source:find("PageBuilder", 1, true)
            or source:find("%f[%w_]W%.")), path .. ": a Model file builds UI")
        local position = assert(manifest:find('file="' .. path .. '"', 1, true), path .. ": absent from load manifest")
        assert(position > previous, path .. ": responsibility modules changed load order")
        previous = position
    end
end
-- The Bars model loads first, then its tools with UI.
local barsManifest, barsAt = Read(base .. "MSUF_Menu2_AfterUnitPreview.xml"):gsub("\\", "/"), 0
for _, path in ipairs({ "Model/MSUF_Menu2_Model_Bars.lua", "Model/MSUF_Menu2_Model_Bars_Textures.lua",
    "Model/MSUF_Menu2_Model_Bars_Shapes.lua", "Tools/MSUF_Menu2_Tools_Bars.lua" }) do
    local position = assert(barsManifest:find('file="' .. path .. '"', 1, true), path .. ": absent from load manifest")
    assert(position > barsAt, path .. ": the Bars files load out of order (model, then tools)")
    barsAt = position
end
local function Adler(source)
    local a, b = 1, 0
    for index = 1, #source do a = (a + source:byte(index)) % 65521; b = (b + a) % 65521 end
    return b * 65536 + a
end
local hot = {
    -- Source bodies stay byte-for-byte identical; moving them adds no calls,
    -- closures or tables to their event/animation callbacks.
    -- Titlebar motion resizes a lightweight sibling. Grip and snap still use the logical layout.
    { "MSUF_Menu2_Window.lua", "PoseWindowPreview", 1151867533 },
    { "MSUF_Menu2_Window.lua", "AnimateWindowLayout", 73533427 },
    { "MSUF_Menu2_Window.lua", "InstallWindowDragInteractions", 1014960673 },
    { "Tools/MSUF_Menu2_Tools_GroupIndicators_Spells.lua", "SpellTilePendingDragOnUpdate", 3826771942 },
    { "Tools/MSUF_Menu2_Tools_AuraLists_Blacklists.lua", "EnsureAuraCombatScanner", 285104105 },
}
for _, row in ipairs(hot) do
    local source = Read(base .. row[1])
    local body = assert(source:match("(local function " .. row[2] .. "%b().-\nend)\n"), "hot callback missing: " .. row[2])
    if row[2] == "EnsureAuraCombatScanner" then
        -- The capture sequence must advance once, after insertion. Keep the original callback pin for everything else.
        local count
        body, count = body:gsub("(self%._count = %(self%._count or 0%) %+ 1)\n                    M%._auraBlacklistScanSeq = %(M%._auraBlacklistScanSeq or 0%) %+ 1", "%1")
        assert(count == 1, "an aura capture must invalidate the scan results exactly once")
    end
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
-- The editor exposes three further native texture directions on each of the nine unit pages.
-- 8.0 D2: the pins had lagged that growth (5012 / 4342); re-pinned to the current index, the search rebuild pins it again.
-- 8.0 search rebuild: re-pinned after static index refresh (5104 Mainline / 4429 Classic, 0 rows lost).
-- The 8.0 index includes the Frame Defaults controls as well as the unit options below.
-- Each family adds five glow choices, twelve aura opacity sliders, resource alignment and the GCD switch and color.
-- Both indexes retain every control identity and add the Arena trinket
-- and Player class resource preview shortcuts. The shared detached width mode and the nine unit widths
-- have updated help metadata. None of the unit sliders selects a global mode on the user's behalf.
-- Nine unit anchor triplets and the player castbar detach, spell size and time size controls.
-- Both families add five bar fields per unit, four group fields and two icon color actions.
-- The old intro close action is gone. The ten former Swing Timers section buttons on the main client
-- have been replaced by color dots in the editor. Its provider resolves the individual color keys.
-- Target class resources add five fields to both indexes. The main family
-- also includes seven group aura choices and six unit highlight toggles.
-- 2026-12-17: "Move things on my screen" became "Move & resize" for menu2.menu-chrome.toolbar-edit-mode.
-- Only fields 2, 7 and 12 changed in Mainline row 1233 and Classic row 1058. All identities and the row order match.
-- Restoring the previous label and search terms reproduces Adler-32 2086232987 and 1452470313 respectively.
-- 2026-12-19: both indexes regenerated for the search rebuild and the All frames steps (fold keys, moved homes,
-- the portrait pick). The generator reported 5487 -> 5499 rows with no identity lost.
-- The shipped motion preview label replaces the retired Advanced menu caption.
-- The other row differences are dictionary references. Both sets of identities and their order are unchanged.
-- 2026-12-23. Register the profile cleanup button in Profile Management.
-- Only fields 6, 9 and 12 differ in rows 1781 and 1596. All identities,
-- client masks and row positions match the prior hashes 1649619440 and 254687192.
-- 2026-12-26: 5499 -> 5503 (Classic 4807 -> 4811) rows. New: Style, Incoming pet heals, Darker class colors, Play a
-- sound on channel ticks and the MSUF Homepage button, which replaced the Wago Profiles button on purpose (4c0525e5f).
local indexes = {
    { "", 5503, 2062865344, 1744, 1785 },
    { "_Classic", 4811, 3948793672, 1561, 1600 },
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
    for page, part in pairs({ uf_arena = "arenatrinket", uf_player = "classpower" }) do
        local id = "menu2." .. page .. ".unit.preview.handle." .. part .. ".open_settings"
        local shortcut = rows["id\031" .. page .. "\031" .. id:gsub("%.", "%%2E")]
        assert(shortcut and shortcut[1] == page and shortcut[3] == "button", "missing preview shortcut: " .. id)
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
    local cleanup = assert(decoded[row[5]])
    assert(cleanup[1] == "profiles" and cleanup[2] == "Delete several profiles"
        and cleanup[3] == "button" and cleanup[9] == "profiles_management",
        "profile cleanup action lost its searchable section")
    local motion = assert(decoded[row[4]])
    assert(motion[1] == "opt_misc" and motion[2] == "Hide the motion preview in Edit Mode"
        and motion[4] == "general.hideAdvancedMenu"
        and motion[8]:gsub("%%2E", "."):match("menu2%.opt%.misc%.global%.setting%.hide%.advanced%.menu$"),
        "motion preview search lost its saved setting or destination")
    local glow, opacity, align, gcd = 0, 0, 0, 0
    local widths, modes, settings, controls = 0, 0, {}, {}
    for _, columns in ipairs(decoded) do
        local id = columns[8]:gsub("%%2E", ".")
        settings[columns[4]] = true
        controls[id:match("menu2%..+$") or id] = columns[3]
        if columns[4]:match("%.healthTenths$") then
            assert(columns[3] == "dropdown", "health divisions must expose all four modes")
        end
        if id:match("%.unit%.power%.detachedpowerbarwidth$") and columns[3] == "slider" then widths = widths + 1 end
        if columns[4] == "bars.detachedPowerBarWidthMode" and columns[3] == "dropdown" then modes = modes + 1 end
        if id:match("%.msuf2_castbar_glow_mode$") then glow = glow + 1
        elseif id:match("%.layout%.icon%-opacity$") then opacity = opacity + 1
        elseif id:match("%.style%.text%.text%.anchor$") then align = align + 1
        elseif id:find(".castbar.gcd.override.", 1, true) then gcd = gcd + 1 end
    end
    assert(glow == 5 and opacity == 12 and align == 1 and gcd == 2, "unit visual settings missing from search")
    assert(widths == 9 and modes == 1, "expected one shared width selector and nine unit sliders")
    for _, unit in ipairs({ "player", "target", "targettarget", "focus", "focustarget", "pet", "pettarget", "boss", "arena" }) do
        for _, name in ipairs({ "healthBarBackgroundTexture", "healthBarColor", "powerBarBgTexture", "powerFillDirection", "powerBarTexture" }) do
            assert(settings[unit .. "." .. name], unit .. " missing bar setting " .. name)
        end
        assert(settings[unit .. ".healthTenths"], unit .. " health divisions missing from search")
        assert(settings[unit .. ".relativePoint"] and settings[unit .. ".offsetX"] and settings[unit .. ".offsetY"],
            unit .. " anchor fields missing from search")
    end
    assert(settings["general.castbarPlayerDetached"] and settings["general.castbarSpellNameFontSize"]
        and settings["general.castbarTimeFontSize"], "castbar controls missing from search")
    for field, kind in pairs({ growth = "segment", healthtenths = "dropdown", powerfilldirection = "dropdown", powertenths = "toggle" }) do
        assert(controls["menu2.gf_layout.group.field." .. field] == kind, "missing group control " .. field)
    end
    for _, name in ipairs({ "default", "custom" }) do
        assert(controls["menu2.icon_skins.icon_skins.icon_skins_" .. name .. ".colors"] == "button", "missing icon color action " .. name)
    end
    assert(Adler(blob) == row[3], "static search rows changed: " .. row[1])
end
print("PASS menu page responsibilities: <=1200 lines; reviewed static search inventory and 8 ownership moves preserved")
