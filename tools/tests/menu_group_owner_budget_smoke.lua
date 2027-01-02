-- Real group composition after the state-owner split. Optional baseline Render path is read-only.
local root, flavor = assert(arg[1]), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(root, flavor, { beforeOptions = function(world)
    if not arg[3] then return end
    local load = world.LoadFile
    function world:LoadFile(path, addon, namespace)
        if path:match("/MSUF_Menu2_GroupPreview_Render%.lua$") then
            local chunk = assert(loadfile(arg[3]))
            setfenv(chunk, self.env)
            return pcall(chunk, addon, namespace)
        end
        return load(self, path, addon, namespace)
    end
end })
local M, env, core = mw.M, mw.env, mw.core
core.GF.EnsureDB()
-- Keep the historical measured scene explicit. Default-All and preview-only
-- out-of-context indicators have separate layer/status behavior coverage.
M.gfStatusPreviewMode = "current"
for _, scope in ipairs({ "party", "raid" }) do
    local conf = core.GF.GetConf(scope)
    local pvpSpec = core.GF.CompileSpec(scope).status.pvp
    conf.pvpIcon = pvpSpec.enabled == true
        and (flavor ~= "Forever" or core.UF.PVPIndicatorContextActive())
    core.GF.InvalidateCompiledSpecs(scope)
end
-- Original ce4767d34 renderer, warmed real TOC/MenuWorld; allocations use the
-- minimum of four 50-call windows (a 5-call window caught one-off table growth
-- from unrelated load-time strings and tables, not per-refresh work).
-- Refresh VM is +1 since c50ebdbe2: the PixelLayoutRegion "ready" field check
-- on a cold region (warm visits drop 34011 -> 16011 VM per 1000).
-- 27a05e03fb cancels stale queued portrait work in SceneApply and Disable.
-- Each cancellation runs twice per refresh and once per animation: +4/+2 VM.
-- Replaying only the portrait source at c14c585ad restores every old client pin;
-- native calls and paired allocations are unchanged. portrait_model_refresh_smoke
-- verifies both cancellations, including pending work before each transition.
local pins = {
    Mainline = {
        ["party.refresh"] = { 63892, 2541, 34.077246 },
        ["party.animate"] = { 37789, 1335, 23.188281 },
        ["raid.refresh"] = { 64669, 2564, 34.653809 },
        ["raid.animate"] = { 38021, 1334, 23.416719 },
    },
    Vanilla = {
        ["party.refresh"] = { 66270, 2666, 34.260684 },
        ["party.animate"] = { 38759, 1382, 23.277969 },
        ["raid.refresh"] = { 67015, 2689, 34.837246 },
        ["raid.animate"] = { 38991, 1381, 23.573418 },
    },
    TBC = {
        ["party.refresh"] = { 67038, 2738, 34.261934 },
        ["party.animate"] = { 38759, 1382, 23.279219 },
        ["raid.refresh"] = { 67783, 2761, 34.838496 },
        ["raid.animate"] = { 38991, 1381, 23.510469 },
    },
    Mists = {
        ["party.refresh"] = { 66128, 2687, 34.261934 },
        ["party.animate"] = { 38352, 1365, 23.279219 },
        ["raid.refresh"] = { 66902, 2710, 34.838496 },
        ["raid.animate"] = { 38584, 1364, 23.510469 },
    },
    -- The Forever editor owns one more status handle. Compared with Beta 2,
    -- refresh adds 526 VM instructions and 21 C calls, animation adds 413 and 17.
    -- Paired warm allocations match Beta 2, and their ceilings stay unchanged.
    Forever = {
        ["party.refresh"] = { 64758, 2545, 34.074434 },
        ["party.animate"] = { 38602, 1366, 23.185469 },
        ["raid.refresh"] = { 65500, 2568, 34.650996 },
        ["raid.animate"] = { 38831, 1365, 23.416719 },
    },
}
-- The widget fixture stores arguments to these native C setters in newly
-- allocated Lua tables. Count their exact allocations separately while GC is
-- stopped. Keep the real setters and their complete state transitions.
local FIXTURE_SETTERS = { "SetPoint", "SetColorTexture", "SetVertexColor", "SetTexCoord",
    "SetBackdropColor", "SetBackdropBorderColor", "SetStatusBarColor", "SetTextColor", "SetShadowColor" }
-- Same scene on stock Lua 5.1, tagged Beta 6 and the release candidate.
-- Retain the original 32-bit raw caps in pins. The independently checked
-- adjusted caps cover everything outside these nine C stand-ins, including
-- the menu's own points, colors, strings, layout and model records.
local wordBytes = string.dump(function() end):byte(9)
assert(wordBytes == 4 or wordBytes == 8, "unknown Lua 5.1 size_t width")
local wide = wordBytes == 8
local raw64 = (flavor == "Mainline" or flavor == "Forever")
    and { ["party.refresh"] = 45.18, ["party.animate"] = 30.79, ["raid.refresh"] = 45.96, ["raid.animate"] = 31.16 }
    or  { ["party.refresh"] = 45.43, ["party.animate"] = 30.92, ["raid.refresh"] = 46.21, ["raid.animate"] = 31.29 }
local otherCaps = wide and { 1.58, 0.67 } or { 1.17, 0.51 }
local function TrackFixtureStorage(methods)
    local total, originals, allowed, active = 0, {}, {}, false
    for _, name in ipairs(FIXTURE_SETTERS) do
        local original = methods[name]
        assert(debug.getinfo(original, "S").source:gsub("\\", "/"):match("/msuf_test_stubs%.lua$"),
            "unrecognized widget setter in the allocation sample: " .. name)
        originals[name] = original
        allowed[original] = true
        methods[name] = function(...)
            assert(not active, "nested fixture setter would double count")
            local before = collectgarbage("count")
            active = true
            original(...)
            active = false
            total = total + (collectgarbage("count") - before)
        end
    end
    local function validate(fn)
        -- Audit one identical paint before measuring it. A fixture edit that
        -- calls an addon script must never silently exempt the script's heap.
        debug.sethook(function()
            if active then
                local info = debug.getinfo(2, "Sf")
                assert(info.what == "C" or allowed[info.func], "widget setter called unmeasured Lua")
            end
        end, "c")
        fn()
        debug.sethook()
    end
    return function() return total end, function()
        for name, original in pairs(originals) do methods[name] = original end
    end, validate
end
local function Measure(fn)
    for _ = 1, 8 do fn() end
    local instructions, native = 0, 0
    debug.sethook(function() instructions = instructions + 1 end, "", 1)
    fn()
    debug.sethook()
    debug.sethook(function(event)
        if event == "call" and debug.getinfo(2, "S").what == "C" then native = native + 1 end
    end, "c")
    fn()
    debug.sethook()
    local allocations, totalKB = math.huge, math.huge
    local storage, restoreMethods, validate = TrackFixtureStorage(mw.world.widgets.Methods)
    validate(fn)
    for _ = 1, 4 do
        collectgarbage("collect")
        collectgarbage("stop")
        local before, fixtureBefore = collectgarbage("count"), storage()
        for _ = 1, 50 do fn() end
        local raw = collectgarbage("count") - before
        local addon = (raw - (storage() - fixtureBefore)) / 50
        allocations, totalKB = math.min(allocations, addon), math.min(totalKB, raw / 50)
        collectgarbage("restart")
    end
    restoreMethods()
    return instructions, native, allocations, totalKB
end
for _, scope in ipairs({ "party", "raid" }) do
    M.gfScope = scope
    local box = M.GroupPreview.CreateNative(env.UIParent, { width = 760, key = "gf_layout" })
    box:Show()
    box._stage:SetSize(600, 220)
    box._animationEnabled, box._animationElapsed = true, 0.25
    box:Refresh("SETTINGS")
    assert(box._msufGFScene and box._msufGFScene.mock._cell, "group scene was not rendered")
    local repaint = function() box:Refresh("SETTINGS") end
    local animate = function() assert(box:RefreshAnimation(), "animation bypassed the composed scene") end
    for index, fn in ipairs({ repaint, animate }) do
        local vm, native, kb, totalKB = Measure(fn)
        local key = scope .. (index == 1 and ".refresh" or ".animate")
        local pin = pins[flavor] and pins[flavor][key]
        if pin and not arg[3] then
            assert(vm <= pin[1] and native <= pin[2], key .. ": split added VM/native work")
            assert(totalKB <= (wide and raw64[key] or pin[3]) + 0.05, key .. ": total warm allocations increased")
            assert(kb <= otherCaps[index], key .. ": warm allocations outside native widget storage increased")
        end
        print(("BUDGET %s %s %d %d %.6f; raw %.6f KB"):format(flavor, key, vm, native, kb, totalKB))
    end
    box:Hide()
end
-- The old Raid selector edits both groups. Its preview and each format write must use coherent name settings.
if flavor == "Mainline" and not arg[3] then
    local db, parts, gf = M.EnsureDB(), M.GlobalFontsParts, core.GF
    local names, raid, mythic = parts.GroupName, db.gf_raid, db.gf_mythicraid
    local editor = parts.NameFormatEditor(names.Enabled, names.Side, names.Chars, names.NoEllipsis)
    local function Snapshot()
        return table.concat({ editor.GetMode(), editor.GetMax(), editor.GetSide(), tostring(editor.GetNoEllipsis()) }, "/")
    end
    local function Rendered(kind)
        gf.InvalidateCompiledSpecs(kind)
        local text = gf.CompileSpec(kind).text
        return table.concat({ text.nameFormat, text.nameShortenMax, text.nameShortenSide, tostring(not text.nameShortenDots) }, "/")
    end
    local function Exact(key, fn, ...) return M.UnitEditorRows.ScopedInvoker("editorFontScope", key)(fn, ...) end
    local g = db.general
    g._fontScopeKey, g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = "gf_raid", "FULL", 9, "RIGHT", true
    raid.fontOverride, raid.fontStyle, raid.nameFormat = false, nil, "SHORT"
    raid.nameMaxChars, raid.nameClipSide, raid.nameNoEllipsis = 17, "RIGHT", false
    mythic.fontOverride, mythic.fontStyle, mythic.nameFormat = true, nil, "CUT"
    mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = 13, "LEFT", true
    assert(Exact("gf_raid", Snapshot) == "FULL/9/RIGHT/false" and Exact("gf_mythicraid", Snapshot) == "CUT/13/LEFT/true")
    local before = Snapshot()
    editor.SetMode("ABBREV_CUT")
    local regular, special = Rendered("raid"), Rendered("mythicraid")
    assert(before == "CUT/13/LEFT/true" and regular == "ABBREV_CUT/9/RIGHT/false" and special == "ABBREV_CUT/13/LEFT/true",
        "mixed Raid name settings before/raid/mythic: " .. before .. ", " .. regular .. ", " .. special)
    Exact("gf_mythicraid", editor.SetMax, 11)
    assert(Snapshot() == "ABBREV_CUT/9/RIGHT/false" and Exact("gf_mythicraid", Snapshot) == "ABBREV_CUT/11/LEFT/true")
    raid.nameFormat = "ABBREV_SHORT"
    editor.SetMode("CUT")
    assert(Rendered("raid") == "CUT/10/RIGHT/true" and Rendered("mythicraid") == "CUT/11/LEFT/true", "preset crossed profiles")
    editor.SetNoEllipsis(false)
    assert(Rendered("raid") == "CUT/10/RIGHT/false" and Rendered("mythicraid") == "CUT/11/LEFT/false", "explicit detail lost")

    local gp = M.GlobalPage
    g.nameFormat = "CUT"
    mythic.fontStyle.fontTextAlpha, mythic.fontTextAlpha = true, 0.7
    mythic.fontStyle.nameColorMode, mythic.nameColorMode, mythic.nameColorR = true, "CUSTOM", 0.35
    M.SyncExternalHistoryState()
    local undo = #M.historyUndo
    assert(Exact("gf_mythicraid", gp.ResetFontNamesFor, "gf_mythicraid"))
    assert(Rendered("raid") == "CUT/10/RIGHT/false" and Rendered("mythicraid") == "CUT/9/RIGHT/false", "reset crossed scopes")
    assert(mythic.fontOverride and mythic.fontStyle.fontTextAlpha and mythic.fontTextAlpha == 0.7
        and mythic.fontStyle.nameColorMode and mythic.nameColorMode == "CUSTOM" and mythic.nameColorR == 0.35)
    assert(not Exact("gf_mythicraid", gp.ResetFontNamesFor, "gf_mythicraid") and #M.historyUndo == undo + 1)
    assert(M.Undo() and Rendered("mythicraid") == "CUT/11/LEFT/false", "undo must restore the whole name change")
    assert(M.Redo() and Rendered("mythicraid") == "CUT/9/RIGHT/false", "redo must restore inheritance")
    assert(not gp.ResetFontNamesFor("shared") and not gp.ResetFontNamesFor("nameplates"))
    local target = M.EnsureDB().target
    target.fontOverride, target.fontStyle = false, { shortenNameMaxChars = true, nameNoEllipsis = true, textBackdrop = true }
    target.shortenNameMaxChars, target.nameNoEllipsis, target.textBackdrop = 14, false, false
    M.SyncExternalHistoryState()
    assert(gp.ResetFontNamesFor("target") and not core.UF.FontKeyOwned(target, "shortenNameMaxChars")
        and not core.UF.FontKeyOwned(target, "nameNoEllipsis") and target.textBackdrop == false and target.fontStyle.textBackdrop)
    assert(not gp.ResetFontNamesFor("target") and M.Undo() and target.fontStyle.shortenNameMaxChars and target.fontStyle.nameNoEllipsis)

    db = M.EnsureDB()
    g, raid, mythic = db.general, db.gf_raid, db.gf_mythicraid
    g._fontScopeKey, g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = "gf_raid", "CUT", 15, "RIGHT", false
    raid.fontOverride, raid.fontStyle, raid.nameMaxChars = false, { nameMaxChars = true }, 12
    mythic.fontOverride, mythic.fontStyle, mythic.nameFormat = false, { nameFormat = true }, "CUT"
    mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = nil, nil, false
    assert(Snapshot() == "CUT/15/RIGHT/false" and Snapshot() == Rendered("mythicraid"), "sparse format borrowed the partner's detail")
    assert(Exact("gf_raid", Snapshot) == "CUT/12/RIGHT/true" and not M.editorFontScope, "independent detail lost")
    g.nameFormat, db.shortenNames = "LEGACY", false
    mythic.nameFormat, mythic.nameShortenEnabled, mythic.nameMaxChars = "LEGACY", true, 8
    assert(Snapshot() == "CUT/8/RIGHT/false", "legacy shortening lost its owner")
    M.SyncExternalHistoryState()
    assert(gp.ResetFontNamesFor("gf_raid") and Snapshot() == "FULL/15/RIGHT/true", "combined reset retained name ownership")
    assert(M.Undo() and Snapshot() == "CUT/8/RIGHT/false" and Exact("gf_raid", names.Chars) == 12, "one undo must restore both groups")

    db = M.EnsureDB()
    g, raid, mythic = db.general, db.gf_raid, db.gf_mythicraid
    raid.fontOverride, mythic.nameFormat, mythic.nameMaxChars, mythic.nameClipSide = true, "CUT", nil, nil
    editor.SetMode("ABBREV_CUT")
    assert(mythic.nameFormat == "ABBREV_CUT" and mythic.nameMaxChars == nil and mythic.nameClipSide == nil
        and mythic.nameNoEllipsis == false and mythic.fontStyle.nameNoEllipsis == nil, "format edit claimed sparse details")
    g.shortenNameMaxChars, g.shortenNameClipSide = 18, "LEFT"
    assert(Rendered("mythicraid") == "ABBREV_CUT/18/LEFT/false", "inherited details stopped tracking All frames")
    g.nameFormat = "CUT"
    Exact("gf_mythicraid", editor.SetMode, "CUT")
    assert(mythic.nameMaxChars == nil and mythic.nameClipSide == nil and Rendered("mythicraid") == "CUT/18/LEFT/false",
        "matching the shared mode dropped explicit false or claimed absent fields")
    mythic.nameMaxChars, mythic.nameClipSide, mythic.nameFormat = 13, "RIGHT", "ABBREV_CUT"
    Exact("gf_mythicraid", editor.SetMode, "CUT")
    assert(Rendered("mythicraid") == "CUT/13/RIGHT/false", "mode equality released a local length")
    assert(Exact("gf_mythicraid", gp.ResetFontNamesFor, "gf_mythicraid") and Rendered("mythicraid") == "CUT/18/LEFT/true",
        "explicit reset did not release all local name details")
    mythic.fontOverride, mythic.fontStyle, mythic.nameFormat = false, { nameFormat = true }, "CUT"
    mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = nil, nil, false
    local neighbor = Rendered("raid")
    Exact("gf_mythicraid", editor.SetSide, "RIGHT")
    g.shortenNameMaxChars = 21
    assert(Rendered("mythicraid") == "CUT/21/RIGHT/false" and mythic.nameMaxChars == nil
        and not mythic.fontStyle.nameNoEllipsis and not mythic.fontStyle.nameMaxChars, "side edit claimed inherited details")
    mythic.nameClipSide, mythic.fontStyle.nameClipSide = nil, nil
    Exact("gf_mythicraid", editor.SetNoEllipsis, true)
    g.shortenNameClipSide = "RIGHT"
    assert(Rendered("mythicraid") == "CUT/21/RIGHT/true" and not mythic.fontStyle.nameClipSide
        and not mythic.fontStyle.nameMaxChars and Rendered("raid") == neighbor, "ellipsis edit claimed inherited details")

    g.nameFormat, db.shortenNames, g.shortenNameClipSide = "LEGACY", true, "LEFT"
    raid.fontOverride, raid.fontStyle, raid.nameFormat = true, nil, "SHORT"
    mythic.fontOverride, mythic.fontStyle = true, { nameFormat = false, nameShortenEnabled = false }
    mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = 13, nil, false
    gf.InvalidateCompiledSpecs("mythicraid")
    local legacy = gf.CompileSpec("mythicraid").text
    assert(legacy.nameShortenSide == "LEFT" and legacy.nameShortenMax == 13, "legacy control")
    assert(Exact("gf_mythicraid", editor.GetSide) == "LEFT", "wrong inherited legacy clip side")
    editor.SetMode("ABBREV_CUT")
    assert(Rendered("mythicraid") == "ABBREV_CUT/13/LEFT/false" and Rendered("raid") == "ABBREV_CUT/10/RIGHT/true",
        "legacy clip side changed on combined edit")
    g.nameFormat, g.shortenNameClipSide = "CUT", "LEFT"
    raid.nameFormat = "ABBREV_CUT"
    mythic.fontOverride, mythic.fontStyle = false, { nameMaxChars = true }
    mythic.nameFormat, mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = nil, 12, nil, nil
    editor.SetMode("CUT")
    g.shortenNameClipSide = "RIGHT"
    assert(mythic.nameClipSide == nil and Rendered("mythicraid") == "CUT/12/RIGHT/true",
        "combined mode change claimed missing inherited details")
    mythic.fontStyle, mythic.nameFormat = { nameMaxChars = true }, nil
    mythic.nameClipSide, mythic.nameNoEllipsis = "LEFT", false
    Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT")
    assert(Rendered("mythicraid") == "ABBREV_CUT/12/RIGHT/true", "local format revived dormant details")
    g.shortenNameClipSide, g.shortenNameShowDots = "LEFT", true
    assert(Rendered("mythicraid") == "ABBREV_CUT/12/LEFT/false", "local format pinned shared details")
    g.shortenNameMaxChars, g.shortenNameShowDots = 18, false
    mythic.fontStyle, mythic.nameFormat = { nameClipSide = true }, nil
    mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = 0, "RIGHT", false
    Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT")
    assert(Rendered("mythicraid") == "ABBREV_CUT/18/RIGHT/true", "inherited before repair")
    gf.RepairGroupDB(db)
    assert(Rendered("mythicraid") == "ABBREV_CUT/18/RIGHT/true" and mythic.nameMaxChars == nil
        and mythic.nameNoEllipsis == nil, "repair materialized missing CUT companions")
    mythic.nameMaxChars, mythic.nameNoEllipsis = 0, false
    gf.RepairGroupDB(db)
    assert(mythic.nameMaxChars == 0 and mythic.nameNoEllipsis == false, "repair discarded explicit zero or false")
    g.shortenNameShowDots = true
    mythic.fontStyle, mythic.nameFormat = { nameFormat = true }, "ABBREV_SHORT"
    neighbor = Rendered("raid")
    Exact("gf_mythicraid", editor.SetMode, "CUT")
    assert(Rendered("mythicraid") == "CUT/10/RIGHT/true" and Rendered("raid") == neighbor, "exact preset conversion")
    assert(Exact("gf_mythicraid", gp.ResetFontNamesFor, "gf_mythicraid") and Rendered("mythicraid") == "CUT/18/LEFT/false")
    g.nameFormat, g.shortenNameClipSide, g.shortenNameShowDots = "ABBREV_CUT", "RIGHT", false
    mythic.fontOverride, mythic.fontStyle, mythic.nameFormat = false, { nameFormat = true }, "LEGACY"
    mythic.nameShortenEnabled, mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = true, 8, nil, false
    neighbor = Rendered("raid")
    assert(Exact("gf_mythicraid", Snapshot) == "CUT/8/RIGHT/false", "legacy custom source")
    Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT")
    assert(Rendered("mythicraid") == "ABBREV_CUT/8/RIGHT/false" and Rendered("raid") == neighbor, "lost local legacy cut")
    assert(Exact("gf_mythicraid", gp.ResetFontNamesFor, "gf_mythicraid"))
    g.nameFormat, g.shortenNameClipSide = "CUT", "LEFT"
    mythic.fontOverride, mythic.fontStyle, mythic.nameFormat = false, nil, nil
    mythic.nameShortenEnabled, mythic.nameMaxChars, mythic.nameClipSide, mythic.nameNoEllipsis = nil, 0, nil, false
    Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT")
    assert(Rendered("mythicraid") == "ABBREV_CUT/18/LEFT/true", "cut before toggle")
    Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", true)
    Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", false)
    gf.RepairGroupDB(db)
    g.shortenNameMaxChars = 19
    assert(Rendered("mythicraid") == "ABBREV_CUT/19/LEFT/true" and mythic.nameMaxChars == nil
        and mythic.nameNoEllipsis == nil and Rendered("raid") == neighbor, "style toggle activated raw defaults")
    mythic.fontOverride, mythic.fontStyle, mythic.nameFormat = true, nil, "CUT"
    mythic.nameMaxChars, mythic.nameNoEllipsis = 0, false
    local savedCut = Rendered("mythicraid")
    Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", false)
    Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", true)
    gf.RepairGroupDB(db)
    assert(mythic.nameMaxChars == 0 and mythic.nameNoEllipsis == false
        and Rendered("mythicraid") == savedCut and Rendered("raid") == neighbor, "saved cut changed on reactivation")
    local failures = {}
    local function CheckSwitch(ok, message)
        if not ok then failures[#failures + 1] = message end
    end
    for _, variant in ipairs({ "new", "masked", "owned", "unchanged" }) do
        mythic = { fontOverride = false, shortenNameMaxChars = 9, shortenNameClipSide = "RIGHT", shortenNameShowDots = true }
        if variant == "masked" then
            mythic.fontStyle = { shortenNameMaxChars = false, shortenNameClipSide = false, shortenNameShowDots = false }
        elseif variant == "owned" or variant == "unchanged" then
            mythic.fontStyle = { nameFormat = true }
            mythic.nameFormat = variant == "owned" and "CUT" or "ABBREV_CUT"
        end
        db.gf_mythicraid = mythic
        gf.InvalidateConfCache()
        core.StateHelpers.NormalizeProfileTextAliases(db, "profileio")
        if variant ~= "unchanged" then Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT") end
        assert(Rendered("mythicraid") == "ABBREV_CUT/19/LEFT/true", "cut activated dormant aliases")
        core.StateHelpers.NormalizeProfileTextAliases(db, "profileio")
        gf.RepairGroupDB(db)
        assert(Rendered("mythicraid") == "ABBREV_CUT/19/LEFT/true" and Rendered("raid") == neighbor,
            "profile normalization reactivated dormant aliases")
        Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", true)
        core.StateHelpers.NormalizeProfileTextAliases(db, "profileio")
        gf.RepairGroupDB(db)
        Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", false)
        g.shortenNameMaxChars = 21
        CheckSwitch(Rendered("mythicraid") == "ABBREV_CUT/21/LEFT/true" and Rendered("raid") == neighbor,
            variant .. " revived dormant aliases")
        g.shortenNameMaxChars = 19
    end
    -- Selecting only the format must not turn a switch's temporary values into user settings.
    for _, order in ipairs({ "style only", "format first", "style first", "edited", "same value", "old alias" }) do
        mythic = { fontOverride = false, nameMaxChars = 0, nameNoEllipsis = false }
        if order == "old alias" then mythic.shortenNameMaxChars, mythic.shortenNameShowDots = 9, true end
        db.gf_mythicraid = mythic
        gf.InvalidateConfCache()
        if order == "format first" then Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT") end
        Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", true)
        if order == "edited" then Exact("gf_mythicraid", editor.SetMax, 11) end
        if order == "same value" then Exact("gf_mythicraid", editor.SetMax, 19) end
        if order ~= "format first" and order ~= "style only" then Exact("gf_mythicraid", editor.SetMode, "ABBREV_CUT") end
        core.StateHelpers.NormalizeProfileTextAliases(db, "profileio")
        Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", false)
        gf.RepairGroupDB(db)
        g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = 21, "RIGHT", true
        local limit = order == "edited" and 11 or order == "same value" and 19 or 21
        local expected = (order == "style only" and "CUT/" or "ABBREV_CUT/") .. limit .. "/RIGHT/false"
        local actual = Rendered("mythicraid")
        CheckSwitch(actual == expected and Rendered("raid") == neighbor, order .. " pinned " .. actual)
        g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = 19, "LEFT", false
    end
    for _, format in ipairs({ "LEGACY", false }) do
        g.nameFormat, db.shortenNames = format and "CUT" or "LEGACY", true
        mythic = { fontOverride = true, nameFormat = format or nil, nameShortenEnabled = true, nameMaxChars = 0, nameNoEllipsis = false }
        db.gf_mythicraid = mythic
        gf.InvalidateConfCache()
        assert(Exact("gf_mythicraid", Snapshot) == "CUT/6/RIGHT/false", "legacy saved style control")
        Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", false)
        Exact("gf_mythicraid", gp.FontOverrideSetFor, "gf_mythicraid", true)
        Exact("gf_mythicraid", editor.SetMode, "CUT")
        CheckSwitch(Rendered("mythicraid") == "CUT/6/RIGHT/false" and Rendered("raid") == neighbor,
            (format or "implicit LEGACY") .. " replaced saved details")
    end
    assert(#failures == 0, table.concat(failures, ", "))

end
-- The actual Global Font page is one list. Exercise its native bindings, including recycled controls.
do
    local mw = MenuWorld.Open(root, flavor, { page = "opt_fonts", beforeCore = MenuWorld.InstallNativeUnitInputs })
    local M = mw.M
    mw:RunTimers()
    local ui = assert(M.cache.opt_fonts.fontList, "missing Global Font list")
    local list = M.GlobalFontsParts.List
    -- All fields on this list edit profile settings, including the hidden exact links.
    do
        local schema = M.ControlSchema
        for path, field in pairs(ui.fields) do
            local spec = assert(field._msuf2ControlSchema, path)
            local record = assert(field._msuf2RuntimeControlRecord, path)
            assert(spec.id == record.controlId and spec.setting and not spec.ephemeralReason, "missing font setting: " .. path)
        end
        local legacy = ui.fields["name_shortening.enabled"]._msuf2RuntimeControlRecord
        for _, key in ipairs({ "general.nameFormat", "target.nameFormat", "gf_party.nameFormat", "nameplates.shortenNameMaxChars" }) do
            assert(schema.MatchesWrite(legacy, key), "legacy name format link omits " .. key)
        end
        local protected = ui.fields["name_shortening.protected_format"]._msuf2RuntimeControlRecord
        assert(schema.MatchesWrite(protected, "nameplates.nameFormat") and schema.MatchesWrite(protected, "nameplates.shortenNameMaxChars"),
            "protected names link omits its length")
        assert(not schema.MatchesWrite(legacy, "shortenNames") and schema.MatchesWrite(protected, "nameplates.fontStyle.nameFormat")
            and not schema.MatchesWrite(protected, "general.nameFormat"), "name format links target the wrong scope")
        local restore = ui.own._msuf2RuntimeControlRecord
        for _, key in ipairs({ "target.fontStyle.nameColorMode", "nameplates.fontStyle.npcNameRed", "gf_party.fontStyle.nameClassColor",
            "gf_raid.fontStyle.nameNpcClassColor", "gf_party.fontStyle.shortenNameMaxChars", "gf_mythicraid.fontStyle.shortenNameShowDots" }) do
            assert(schema.MatchesWrite(restore, key) and not schema.Matches(ui.own._msuf2ControlSchema.setting, key), key)
        end
        assert(not schema.MatchesWrite(restore, "target.fontStyle.shortenNameMaxChars"), "group-only alias reached a unit frame")
        assert(schema.MatchesWrite(restore, "target.savedFontStyle.fontFamily")
            and schema.MatchesWrite(restore, "general.groupFrameText.enabled")
            and schema.MatchesWrite(ui.rendering._msuf2RuntimeControlRecord, "general.unitFrameText.fontSlug"),
            "category and local style transactions must be declared")
        local function Color(path, key)
            local field = assert(ui.fields["colors." .. path], path)
            local spec = field._msuf2ControlSchema
            assert(schema.Matches(spec.setting, key) and schema.MatchesWrite(field._msuf2RuntimeControlRecord, key), key)
            return spec
        end
        Color("player_name", "general.nameClassColor")
        Color("npc_name", "target.fontStyle.nameNpcClassColor")
        Color("colorHealthTextByHealth", "gf_party.colorHealthTextByHealth")
        local power = Color("colorPowerTextByType", "target.colorPowerTextByType")
        assert(schema.MatchesWrite(power, "target.powerTextColorByType")
            and not schema.Matches(power.setting, "target.powerTextColorByType"), "legacy power companion must be write-only")
    end
    local function Click(button)
        assert(button:GetScript("OnClick"))(button)
        mw:RunTimers()
    end
    local function Show(row)
        list.Select(ui, assert(row), true)
        mw:RunTimers()
        assert(ui.selected == row and ui.details:IsShown(), row.id)
    end
    local frame = assert(ui.byId.target)
    assert(ui.module._msuf2DropdownSearchable and ui.sort._msuf2ControlKind == "dropdown",
        "Global Font needs a searchable module picker and all three sort orders")
    assert(ui.search:GetParent() == ui.toolbar and ui.header.section == ui.toolbar
        and ui.scroll:GetParent() == ui.panel, "toolbar must stay outside the scrolling results")
    local header = assert(ui.headers[1])
    assert(header.toggle and header.rule and not frame.top, "start with folded module headings")
    Click(header.toggle)
    local parent = assert(ui.byId[frame.parentId])
    assert(parent.top and not frame.top and ui.pool[1].item == parent, "module should first show its shared text")
    assert(ui.pool[1].arrow:GetTexture() == M.Theme.media.collapseArrow, "native disclosure")
    Click(ui.pool[1].more)
    assert(frame.top and not ui.selected, "More should reveal individual frames without opening an editor")
    Click(header.toggle)
    assert(not frame.top and not parent.top, "module did not fold completely")
    ui.search:SetText("target")
    MenuWorld.FireScript(ui.search, "OnTextChanged", true)
    assert(frame.top, "hidden frame was not revealed by search")
    ui.search:SetText("")
    MenuWorld.FireScript(ui.search, "OnTextChanged", true)
    assert(not frame.top, "search changed the folded state")
    Click(ui.expand)
    assert(frame.top and ui.byId.gf_party.top, "expand all missed a nested group")
    Click(ui.expand)
    assert(not frame.top and not ui.byId.gf_party.top and not parent.top, "collapse all left a family open")
    Click(header.toggle)
    Click(ui.pool[1].more)
    assert(frame.top, "More did not expand after reopening a folded module")
    do
        local drop = ui.pool[1].drop
        drop:SetValue(ui.global.face)
        assert(not drop._msuf2FontSample or not drop._msuf2FontSample:IsShown(), "duplicated Aa 123 inside the font column")
        local choices = { { value = "small", text = "One", fontKey = "ARIALN" },
            { value = "wide", text = "Two", fontKey = "FRIZQT" } }
        local field = M.Widgets.Dropdown(ui.panel, "", choices, 300)
        field:SetValue("small")
        local sample = assert(field._msuf2FontSample)
        sample.GetUnboundedStringWidth = function() return 64 end
        sample.GetStringWidth = function() return 21 end
        field:SetValue("wide")
        assert(sample:GetWidth() >= 64, "reused typeface sample was clipped to its previous width")
        field:Hide()
        list.Refresh(ui)
    end
    assert(ui.namesIcon:GetTexture() == M.Theme.media.nameShortening, "missing scissors on the names filter")
    local function Choose(button, value)
        if button == ui.namesMode then
            Click(button)
            assert(button._msuf2DropdownListSelect)(value)
            M.Widgets.CloseDropdown()
        else button._msuf2OnValueChanged(value) end
        mw:RunTimers()
    end
    do
        local first = ui.pool[1]
        Click(first.frame)
        assert(ui.selected == first.item and ui.clip and ui.motion, "row did not open with the shared layout motion")
        assert(first.arrow._msuf2DisclosureTarget == 1, "arrow did not open")
        Click(first.frame)
        assert(not ui.selected and first.arrow._msuf2DisclosureTarget == 0, "row did not collapse")
        list.Refresh(ui)
        assert(not ui.details:IsShown() and not ui.motion:GetScript("OnUpdate"), "idle animation")
    end
    do
        local db, gp = M.EnsureDB(), M.GlobalPage
        local general, leaf = db.general, assert(ui.byId.pet)
        local savedPet, savedUnits, savedGroups = db.pet, general.unitFrameText, general.groupFrameText
        local groups = assert(ui.byId.grouptext)
        db.pet, general.unitFrameText, general.groupFrameText = {}, nil, nil
        list.Refresh(ui)
        local oldFace, oldRender = ui.global.face, ui.global.invoke(ui.rendering.def.get)
        parent.invoke(list.WriteFamily, parent, oldFace)
        list.Refresh(ui)
        assert(parent.master, "explicitly selecting the global face should detach a linked family")
        parent.invoke(list.WriteFamily, parent, "")
        list.Refresh(ui)
        assert(parent.linked, "the first dropdown entry must restore inheritance")
        local face
        for _, item in ipairs(gp.FontValues(false)) do
            if item.value ~= oldFace then face = item.value break end
        end
        Show(parent)
        parent.invoke(list.WriteFamily, parent, assert(face))
        parent.invoke(ui.rendering.def.set, "SHARP")
        parent.invoke(ui.shadow.def.set, false)
        list.Refresh(ui)
        assert(parent.master and leaf.face == face and not leaf.custom and groups.face == oldFace,
            "unit family did not reach the linked frame in isolation")
        assert(leaf.invoke(ui.rendering.def.get) == "SHARP" and not leaf.invoke(ui.shadow.def.get)
            and ui.global.invoke(ui.rendering.def.get) == oldRender, "unit style escaped its parent")
        local spec = mw.core.UF.Config.CompileSpec("pet", {})
        assert(spec.fontFlags:find("MONOCHROME", 1, true) and spec.font == mw.core.MSUF_GetFontPathForKey(face),
            "runtime pet style differs from the list")
        local tint = assert(parent.invoke(list.CoreColors, parent)[1])
        local state, oldRed = tint.captureState(), general.fontColorCustomR
        tint.setRGB(.13, .32, .73)
        local current = leaf.invoke(list.CoreColors, leaf)[1]
        assert(mw.core.UF.Config.CompileSpec("pet", {}).textColor.g == .32 and general.fontColorCustomR == oldRed
            and current._msuf2ContextColorId == "font.default.unittext" and current.getRGB() == .13,
            "category color did not match the frame editor and live color")
        tint.restoreState(state)
        assert(not general.unitFrameText.useCustomFontColor and general.unitFrameText.enabled, "color cancel changed style")
        tint = assert(groups.invoke(list.CoreColors, groups)[1])
        state = tint.captureState()
        tint.setRGB(.21, .22, .23)
        assert(mw.core.GF.ResolveFontColor("party", {}, general) == .21, "group color did not reach party")
        tint.restoreState(state)
        assert(general.groupFrameText == nil, "cancel left an unwanted group override")
        Show(leaf)
        leaf.invoke(ui.rendering.def.set, "SMOOTH")
        list.Refresh(ui)
        assert(leaf.custom and parent.invoke(ui.rendering.def.get) == "SHARP", "direct edit changed its parent")
        Click(ui.own.buttons[1])
        assert(leaf.invoke(ui.rendering.def.get) == "SHARP", "reconnect missed the immediate parent")
        db.pet = { fontFamily = oldFace, fontStyle = { fontFamily = true, nameFormat = true },
            textBackdrop = false, nameFormat = "FULL" }
        parent.invoke(ui.shadow.def.set, true)
        list.Refresh(ui)
        Click(ui.own.buttons[1])
        assert(leaf.face == face and db.pet.fontStyle.nameFormat == true, "relink discarded name ownership")
        Click(ui.own.buttons[2])
        assert(leaf.face == oldFace and leaf.invoke(ui.shadow.def.get) and db.pet.fontOverride ~= true,
            "restoring a single family revived a dormant shadow")
        for _, reset in ipairs({ "single", "all" }) do
            db.pet = { textBackdrop = false, fontMonochrome = false, fontSlug = true }
            if reset == "single" then db.pet.fontStyle = { textBackdrop = false, fontSlug = false } end
            list.Refresh(ui)
            assert(not leaf.master and leaf.invoke(ui.shadow.def.get), "reset fixture did not inherit")
            Click(ui.own.buttons[2])
            assert(leaf.master and leaf.invoke(ui.shadow.def.get) and leaf.invoke(ui.rendering.def.get) == "SHARP",
                "first Custom after " .. reset .. " reset revived dormant text values")
        end
        Show(groups)
        groups.invoke(ui.rendering.def.set, "SLUG")
        list.Refresh(ui)
        assert(mw.core.GF.ResolveFontFlags("party", {}, general):find("SLUG", 1, true)
            and leaf.invoke(ui.rendering.def.get) == "SHARP", "group parent leaked into unit frames")
        Click(ui.own.buttons[1])
        assert(not groups.master and groups.invoke(ui.rendering.def.get) == oldRender, "group failed to reconnect")
        Click(ui.own.buttons[2])
        assert(groups.invoke(ui.rendering.def.get) == "SLUG", "saved group style lost on reconnect")
        db.pet, general.unitFrameText, general.groupFrameText = savedPet, savedUnits, savedGroups
        Show(parent)
        Click(ui.pool[1].frame)
        list.Refresh(ui)
    end
    do
        -- One runtime snapshot supplies format, limit, side and dots for the whole row.
        local config = mw.core.UF.Config
        local reads, resolve = 0, config.ResolveNameShortening
        config.ResolveNameShortening = function(db, general, conf, unit, out)
            if unit == "target" then reads = reads + 1 end
            return resolve(db, general, conf, unit, out)
        end
        list.Refresh(ui)
        config.ResolveNameShortening = resolve
        assert(reads == 1, "Target name should resolve once per list refresh, got " .. reads)
        local general = M.EnsureDB().general
        local format = general.nameFormat
        for preset, limit in pairs({ VERYSHORT = 4, SHORT = 10, MEDIUM = 15 }) do
            for _, prefix in ipairs({ "", "ABBREV_" }) do
                general.nameFormat = prefix .. preset
                list.Refresh(ui)
                assert(frame.mode == prefix .. "CUT" and frame.limit == limit and not frame.dots and frame.side == "RIGHT",
                    "legacy name preview " .. general.nameFormat)
            end
        end
        general.nameFormat = format
        list.Refresh(ui)
    end
    Show(frame)
    Click(ui.cards.buttons[1])
    assert(not ui.length:IsShown(), "Full name still shows a length")
    Click(ui.cards.buttons[2])
    assert(ui.length:IsShown() and ui.side:IsShown(), "CUT lost its controls")
    ui.length:SetValue(17)
    ui.length:GetScript("OnValueChanged")(ui.length, 17)
    mw:RunTimers()
    assert(frame.mode == "CUT" and frame.limit == 17 and frame.custom, "target name ownership did not reach list")
    do
        Click(ui.namesButton)
        assert(ui.names and frame.top and not ui.byId.player.top, "active filter matched support instead of actual shortening")
        assert(ui.namesCount == #ui.visible and ui.pool[1].cut:IsShown(), "missing effective count or scissors")
        Choose(ui.namesMode, "supported")
        assert(ui.byId.player.top and not ui.byId["menu.font"].top, "support filter")
        Choose(ui.namesMode, "custom")
        assert(frame.top and not ui.byId.player.top, "local shortening filter")
        Choose(ui.sort, "custom")
        Click(ui.namesButton)
        local inherited
        for _, row in ipairs(ui.visible) do
            if row.custom then assert(not inherited, "custom row below inherited row") else inherited = true end
        end
        Choose(ui.sort, "az")
        for i = 2, #ui.visible do
            assert(ui.visible[i - 1].label:lower() <= ui.visible[i].label:lower(), "alphabetical order")
        end
        list.Clear(ui)
        assert(ui.order == "menu" and not ui.names and ui.nameFilter == "active", "Clear left a hidden filter")
        Show(frame)
        assert(ui.styleTitle and ui.namesTitle and ui.colors and not ui.colors:IsShown(), "duplicated text colors")
        assert(ui.style:GetWidth() < ui.width - 30 or ui.width < 846, "style editor ignored wide layout")
        Click(ui.pin.dots)
        assert(ui.selected == frame and ui.scope == frame and ui.colorRow == ui.global and ui.colors:IsVisible(),
            "RGB dots moved the open accordion or targeted the wrong row")
        local color = ui.fields["colors.player_name"]
        assert(color.read() == ui.global.invoke(color.def.get), "color popup read the open editor instead of its own row")
        Click(ui.colorClose)
        assert(ui.selected == frame and not ui.colors:IsShown(), "color popup did not return to Target")
        local oldWidth = ui.ctx.width
        ui.ctx.width = 700
        ui.fit()
        assert(not (ui.expand:IsShown() and ui.previewTitle:IsShown()), "narrow header overlaps Expand all")
        assert(ui.pinTop > 90 and ui.style:GetWidth() == ui.namesPanel:GetWidth() and ui.namesPanel.offset > ui.style:GetHeight(),
            "narrow mode did not wrap the filters and stack the editor")
        ui.ctx.width = oldWidth
        ui.fit()
    end
    Click(ui.onlyButton)
    assert(ui.only and frame.top and not ui.byId.player.top, "override filter")
    ui.search:SetText("target")
    ui.search:GetScript("OnTextChanged")(ui.search, true)
    assert(frame.top and not ui.byId.gf_party.top, "search did not narrow overrides")
    list.Clear(ui)
    Show(ui.byId.gf_party)
    local dbAlias = M.EnsureDB()
    local originalParty = dbAlias.gf_party
    local prevFormat, prevLimit = dbAlias.general.nameFormat, dbAlias.general.shortenNameMaxChars
    dbAlias.general.nameFormat, dbAlias.general.shortenNameMaxChars = "CUT", 8
    dbAlias.gf_party = { fontOverride = false, shortenNameMaxChars = 12, fontStyle = { shortenNameMaxChars = true } }
    mw.core.StateHelpers.NormalizeProfileTextAliases(dbAlias, "profileio")
    mw.core.GF.InvalidateConfCache() -- same boundary as profile import
    M.SyncExternalHistoryState()
    list.Refresh(ui)
    local imported, raidLimit = ui.byId.gf_party, ui.byId.gf_raid.limit
    Click(ui.onlyButton)
    assert(imported.limit == 12 and imported.custom and ui.restore:IsShown(), "active Party alias not listed")
    Click(ui.restore)
    assert(not imported.custom and imported.limit == 8 and ui.retained == imported, "Party reset left an old alias active")
    assert(M.Undo())
    mw:RunTimers()
    assert(imported.limit == 12 and imported.custom and ui.byId.gf_raid.limit == raidLimit, "Party undo changed Raid")
    dbAlias.gf_party = originalParty
    mw.core.GF.InvalidateConfCache()
    dbAlias.general.nameFormat, dbAlias.general.shortenNameMaxChars = prevFormat, prevLimit
    M.SyncExternalHistoryState()
    list.Clear(ui)
    list.Refresh(ui)
    Show(imported)
    local low, high = ui.length:GetMinMaxValues()
    if not ui.length:IsShown() then Click(ui.cards.buttons[2]) low, high = ui.length:GetMinMaxValues() end
    assert(low == 1 and high == 30, "party length")
    Show(ui.global)
    assert(ui.cards.buttons[3]:IsShown() and ui.cards.buttons[4]:IsShown(), "word initials disappeared")
    assert(ui.byId.target.limit == 17, "navigation changed a name")
    assert(#ui.pool < 30 and #ui.pool > 0, "list failed to recycle visible rows")
    local function Search(text)
        ui.search:SetText(text)
        MenuWorld.FireScript(ui.search, "OnTextChanged", true)
    end
    local function Drag(value)
        ui.length._msuf2SliderActive = true
        ui.length:SetValue(value)
        MenuWorld.FireScript(ui.length, "OnValueChanged", value)
    end
    local function Release()
        ui.length._msuf2SliderActive = nil
        MenuWorld.FireScript(ui.length, "OnMouseUp", "LeftButton")
        mw:RunTimers()
    end
    Show(frame)
    Drag(22)
    assert(ui.pendingLength == 22 and frame.limit == 17, "drag must be a preview")
    Drag(17)
    Release()
    assert(frame.limit == 17 and ui.pendingLength == nil, "return drag wrote stale value")
    Drag(21)
    MenuWorld.FireScript(ui.length, "OnHide")
    mw:RunTimers()
    assert(frame.limit == 17 and not ui.pendingLength and M.pendingSlider ~= ui.length, "hidden drag committed")
    MenuWorld.FireScript(ui.length, "OnMouseDown", "LeftButton")
    Drag(18)
    Drag(19)
    assert(frame.limit == 17 and ui.pendingLength == 19 and M.pendingSlider ~= ui.length, "draft queued a model write")
    Release()
    assert(frame.limit == 19 and not ui.pendingLength, "release did not apply the last length")
    assert(M.Undo())
    mw:RunTimers()
    assert(frame.limit == 17, "drag needed multiple undo steps")
    Drag(21)
    local profile = mw.env.MSUF_ActiveProfile
    mw.env.MSUF_ActiveProfile = "Another profile"
    ui.length._msuf2SliderActive = nil
    MenuWorld.FireScript(ui.length, "OnMouseUp", "LeftButton")
    mw.env.MSUF_ActiveProfile = profile
    mw:RunTimers()
    assert(frame.limit == 17 and ui.pendingLength == nil, "released into another profile")
    Search("target")
    local nav = M.PageNavigation(M.cache.opt_fonts)
    local state, offset = nav:Capture()
    local function Jump(field, scope)
        assert(M.GetSearchTargetPrepare(field))(field, { editorScope = scope, prepareKind = "editorScope", prepareValue = scope })
        assert(ui.selected and ui.details:IsShown(), "search left row collapsed")
    end
    if ui.byId.gf_mythicraid then
        Jump(ui.baseline, "mythicraid")
        assert(ui.selected == ui.byId.gf_mythicraid, "Mythic Raid misrouted")
        Jump(ui.baseline, "raid")
        assert(ui.selected == ui.byId.gf_raid, "Raid misrouted")
    end
    Jump(ui.fields["name_shortening.enabled"], "party")
    list.Select(ui, ui.byId.gf_party)
    Jump(ui.fields["name_shortening.enabled"], "party")
    assert(ui.selected == ui.byId.gf_party and ui.cards:IsShown(), "legacy link did not open Party")
    nav:Restore(state, offset)
    assert(ui.query == "target" and ui.selected == frame, "Back lost filter and expanded row")
    list.Clear(ui)
    Show(ui.global)
    Search("noSuchSettingZZZ")
    assert(ui.empty:IsShown() and not ui.details:IsShown(), "empty state overlaps details")
    Search("truncate")
    assert(frame.top and not ui.byId["menu.font"].top, "name search aliases")
    list.Clear(ui)
    local first = ui.pool[1]
    local firstText = first.example:GetText()
    Search("Castbar timers")
    if ui.visible[1] then assert(first.example:GetText() == "0:42", "timer example") end
    list.Clear(ui)
    assert(first.example:GetText() == firstText and firstText ~= "0:42", "recycled preview retained timer text")
    local db = M.EnsureDB()
    -- Sparse ownership can affect the renderer even if the marked key itself has no value.
    do
        local color = ui.fields["colors.player_name"]
        local g, party = db.general, db.gf_party
        local prevMode, prevClass = g.nameColorMode, g.nameClassColor
        local prevName, prevChars = g.nameFormat, g.shortenNameMaxChars
        g.nameColorMode, g.nameClassColor = "CUSTOM", false
        local previousShorten = db.shortenNames
        for _, owner in ipairs({ "nameFormat", "nameShortenEnabled" }) do
            db.shortenNames = true
            db.general.nameFormat, db.general.shortenNameMaxChars = owner == "nameFormat" and "CUT" or "LEGACY", 8
            db.gf_party = { fontOverride = false, nameMaxChars = 12, fontStyle = { [owner] = false } }
            mw.core.GF.InvalidateConfCache()
            list.Refresh(ui)
            Show(imported)
            assert(not imported.custom and imported.limit == 8 and not ui.restore:IsShown(), owner .. " inactive")
            db.gf_party.fontStyle[owner] = true
            M.SyncExternalHistoryState()
            list.Refresh(ui)
            Click(ui.onlyButton)
            assert(imported.custom and imported.top and imported.limit == 12 and ui.restore:IsShown(), owner .. " lost its limit")
            Click(ui.restore)
            assert(not imported.custom and imported.limit == 8 and ui.retained == imported and M.Undo(), owner .. " reset")
            mw:RunTimers()
            assert(imported.custom and imported.limit == 12, owner .. " undo")
            list.Clear(ui)
            if owner == "nameShortenEnabled" then
                db.general.nameFormat = "CUT"
                list.Refresh(ui)
                assert(not imported.custom and imported.limit == 8, "inactive legacy switch counted under CUT")
            end
        end
        db.shortenNames = previousShorten
        Show(imported)
        db.gf_party.fontStyle = { nameClassColor = true }
        list.Refresh(ui)
        assert(not imported.custom and not color.localValue and imported.tint == "CUSTOM", "unused Party class flag counted")
        db.gf_party = party
        mw.core.GF.InvalidateConfCache()
        local target = db.target
        target.fontOverride, target.nameColorMode, target.nameClassColor = false, nil, nil
        target.fontStyle = { nameColorMode = true }
        M.SyncExternalHistoryState()
        list.Refresh(ui)
        Show(frame)
        assert(frame.custom and color.localValue and frame.tint == "DEFAULT" and ui.inherit:IsShown(), "sparse color missing reset")
        MenuWorld.FireScript(ui.inherit, "OnClick", "LeftButton")
        ui.inherit._msuf2OnValueChanged("nameColorMode")
        M.Widgets.CloseDropdown()
        mw:RunTimers()
        assert(not frame.custom and not color.localValue and frame.tint == "CUSTOM" and M.Undo(), "sparse color reset")
        mw:RunTimers()
        assert(frame.custom and frame.tint == "DEFAULT" and db.target.fontStyle.nameColorMode == true, "sparse color undo")
        Show(frame)
        assert(color.localValue and ui.inherit:IsShown(), "restored color has no field reset")
        g.nameColorMode, g.nameClassColor = prevMode, prevClass
        g.nameFormat, g.shortenNameMaxChars = prevName, prevChars
    end
    local alias = db.target
    alias.fontOverride, alias.fontStyle, alias.nameMaxChars = false, { nameMaxChars = true }, 12
    db.general.nameFormat = "CUT"
    M.SyncExternalHistoryState()
    list.Refresh(ui)
    Show(frame)
    assert(ui.restore:IsShown(), "old name alias has no reset button")
    Click(ui.onlyButton)
    Click(ui.restore)
    assert(not mw.core.UF.FontKeyOwned(alias, "nameMaxChars") and ui.retained == frame and ui.undoStep,
        "reset hid the edited row before Undo")
    local undo = ui.undoStep
    MenuWorld.FireScript(ui.pin.drop, "OnClick", "LeftButton")
    local font
    for _, entry in ipairs(M.GlobalPage.FontValues(false)) do
        if entry.value ~= ui.global.value then font = entry.value break end
    end
    assert(font and ui.pin.drop.editTarget == ui.global)
    ui.pin.drop._msuf2OnValueChanged(font)
    M.Widgets.CloseDropdown()
    mw:RunTimers()
    assert(ui.global.value == font and ui.retained == nil and M.historyUndo[#M.historyUndo] ~= undo,
        "row Undo still targets an unrelated edit")
    list.Clear(ui)
    Show(frame)
    local outline = ui.outline.read()
    MenuWorld.FireScript(ui.outline, "OnClick", "LeftButton")
    ui.outline._msuf2OnValueChanged(outline)
    M.Widgets.CloseDropdown()
    mw:RunTimers()
    assert(ui.outline.localValue, "choosing current outline did not pin it")
    Click(ui.onlyButton)
    assert(M.Undo(), "toolbar undo failed")
    mw:RunTimers()
    list.Refresh(ui)
    assert(ui.global.value == font and not ui.retained, "toolbar Undo offered an unrelated row Undo")
    list.Clear(ui)
    Show(frame)
    local function SwitchWhileOpen(control, value)
        MenuWorld.FireScript(control, "OnClick", "LeftButton")
        assert(M.Widgets.IsDropdownOpen(control), "dropdown failed to open")
        mw.env.MSUF_ActiveProfile = "Another profile"
        control._msuf2OnValueChanged(value)
        M.Widgets.CloseDropdown()
        mw.env.MSUF_ActiveProfile = profile
        mw:RunTimers()
    end
    SwitchWhileOpen(ui.outline, outline == "NONE" and "OUTLINE" or "NONE")
    assert(not ui.outline.localValue and ui.outline.read() == outline, "style dropdown wrote across profiles")
    MenuWorld.FireScript(ui.outline, "OnClick", "LeftButton")
    ui.outline._msuf2OnValueChanged(outline)
    M.Widgets.CloseDropdown()
    mw:RunTimers()
    SwitchWhileOpen(ui.inherit, "fontOutline")
    assert(ui.outline.localValue, "release dropdown wrote across profiles")

    local g = db.general
    g.nameFormat, g.shortenNameMaxChars, g.shortenNameClipSide, g.shortenNameShowDots = "CUT", 8, "RIGHT", true
    local old = { fontOverride = false, nameMaxChars = 12, nameClipSide = "LEFT", nameNoEllipsis = true,
        fontStyle = { nameMaxChars = true, nameClipSide = true, nameNoEllipsis = true,
            shortenNameMaxChars = false, shortenNameClipSide = false, shortenNameShowDots = false } }
    db.target = old
    M.SyncExternalHistoryState()
    list.Refresh(ui)
    Show(frame)
    assert(frame.limit == 12 and frame.side == "LEFT" and not frame.dots, "masked aliases disagree with unit renderer")
    Click(ui.noDots)
    assert(frame.limit == 12 and frame.side == "LEFT" and frame.dots, "dots replaced the saved unit length or side")
    db.target = { fontOverride = false, fontStyle = { shortenNameFrontMaskPx = true }, shortenNameFrontMaskPx = 20 }
    M.SyncExternalHistoryState()
    list.Refresh(ui)
    assert(frame.custom and ui.restore:IsShown(), "legacy mask missing from Overrides")
    Click(ui.restore)
    assert(not frame.custom and not mw.core.UF.FontKeyOwned(db.target, "shortenNameFrontMaskPx"), "legacy mask remained active")
    g.nameColorMode = "CUSTOM"
    db.target = { fontOverride = false, nameClassColor = true, fontStyle = { nameClassColor = true } }
    list.Refresh(ui)
    assert(frame.tint == "CLASS", "shared custom name color hid local Class")
    g.nameColorMode = "DEFAULT"
    local party = ui.byId.gf_party
    db.gf_party.nameFormat, db.gf_party.fontOverride = nil, false
    db.gf_party.nameMaxChars, db.gf_party.fontStyle = 14, { nameMaxChars = true }
    M.SyncExternalHistoryState()
    list.Refresh(ui)
    Show(party)
    assert(party.mode == "CUT", "party does not inherit short names")
    Click(ui.cards.buttons[2])
    g.nameFormat = "FULL"
    list.Refresh(ui)
    assert(party.mode == "CUT" and party.limit == 14, "a detail prevented setting an explicit format")
    g.castbarPlayerTimeFontSize, g.castbarTimeFontSize = 0, 18
    list.Refresh(ui)
    for _, row in ipairs(ui.items) do
        if row.api and not row.hand and row.api.Get(row.kind, row.sizeKey) == 0 then
            assert(row.size == 18, "timer did not inherit shared time size")
        end
    end
    Search("noSuchSettingZZZ")
    Show(ui.global)
    assert(not ui.empty:IsShown(), "empty state overlaps pinned details")
    list.Select(ui, ui.global)
    assert(ui.empty:IsShown(), "empty state did not return after collapse")

end
print("PASS real group owner refresh/animation budget " .. flavor)
