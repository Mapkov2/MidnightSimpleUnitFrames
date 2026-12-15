-- menu_text_runtime_slots_smoke.lua <root> <flavor>
-- Short numbers in the Power Text part of the unit and group editors reach the runtime text slots and the editor preview.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local Secrets = (flavor == "Mainline" or flavor == "Forever") and assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        if Secrets then world.env.issecretvalue = Secrets.IsSecret end
        world.env.AbbreviateNumbers = function(value)
            return value >= 1000 and "short:" .. value or tostring(value)
        end
        world.env.BreakUpLargeNumbers = function(value)
            return value >= 1000 and "full:" .. value or tostring(value)
        end
    end })
local M, core, db = mw.M, mw.core, mw.env.MSUF_DB
local text = core.UFText
-- Public health can be paired with a restricted absorb. The combined writer must
-- forward the suffix to the font string without testing or caching its value.
if Secrets then
    local function RestrictedText() return Secrets.New("string") end
    local env = setmetatable({ issecretvalue = Secrets.IsSecret,
        C_StringUtil = { TruncateWhenZero = RestrictedText, WrapString = RestrictedText } }, { __index = mw.env })
    local isolated = { UFText = setmetatable({ BreakUpLargeNumbers = function(value)
        if Secrets.IsSecret(value) then return RestrictedText() end
        return tostring(value)
    end }, { __index = text }) }
    local folder = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/"
    local path = folder .. "MSUF_UF_Text_Format.lua"
    setfenv(assert(loadfile(folder .. "MSUF_UF_Text_SlotCompile.lua")), env)("MSUF", isolated)
    setfenv(assert(loadfile(path)), env)("MSUF", isolated)
    local slots, writes = {}, 0
    local fs = { SetFormattedText = function(_, _, _, suffix)
        assert(Secrets.IsSecret(suffix), "restricted absorb suffix was lost")
        writes = writes + 1
    end }
    isolated.UFText.AddTextSlot(slots, 1, fs, "CURRENTABSORB", " ", false, false, 0, false)
    local stop = Secrets.Watch(path, { strict = true })
    for i = 1, 2 do
        slots[1].writer(slots[1], 50, 100, nil, false, { healthAbsorb = Secrets.New("number") })
    end
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(writes == 2 and not Secrets.IsSecret(fs._aFmtS), "restricted absorb was cached")

    -- A protected color component cannot participate in a brightness calculation.
    local bar = { _msufR = 1, _msufG = Secrets.New("number"), _msufB = 0 }
    local slot = { _msufTextR = 1, _msufTextG = 1, _msufTextB = 1, _msufShadowA = 0,
        SetShadowColor = function() error("unknown contrast received a shadow") end, SetShadowOffset = function() end }
    local frame = { targetPowerBar = bar, powerTextCenter = slot,
        MSUFSpec = { fontFlags = "", power = { enabled = true, detached = true, textOnDetached = true } } }
    stop = Secrets.Watch(folder .. "MSUF_UF_Text_Common.lua", { strict = true })
    text.RefreshPowerContrast(frame)
    bar._msufG, slot._msufTextB = 1, Secrets.New("number")
    text.RefreshPowerContrast(frame)
    violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
end
local function CheckPowerFormatting(scope, conf, getSpec, legacyShort)
    conf.enabled, conf.powerFullValueShort, conf.hpFullValueShort = true, nil, true
    conf.showPowerText, conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRight = true, "NONE", "CURMAXPERCENT", "NONE"
    local toggle, _, ui = Rows.Show(mw, (scope:gsub("^gf_", "")), scope .. ".powerFullValueShort")
    local frame = { powerTextCenter = mw.env.UIParent:CreateFontString() }
    local function CheckFormatting(short)
        assert(toggle._msuf2CommandAction.get() == short, scope .. " displayed the wrong format setting")
        local spec = getSpec()
        assert(spec.text.shortNumbers == short and spec.text.healthShortNumbers == true, scope .. " power setting did not reach the runtime spec")
        local runtime = text.CompileTextRuntime(frame, spec, spec.text)
        text.UpdateTextSlots(runtime.powerSlots, runtime.powerSlotCount, 12450, 15000, "player", function() return 83 end, true, runtime)
        local prefix = short and "short:" or "full:"
        local output = frame.powerTextCenter:GetText()
        assert(output:find(prefix .. "12450", 1, true) and output:find(prefix .. "15000", 1, true) and output:find("83%", 1, true),
            scope .. " did not format the current and max values while preserving percent: " .. output)
    end
    CheckFormatting(legacyShort)
    toggle:Click("LeftButton")
    mw:RunTimers()
    assert(conf.powerFullValueShort == not legacyShort and conf.hpFullValueShort == true, scope .. " toggle wrote to the wrong field")
    CheckFormatting(not legacyShort)
    conf.powerTextCenter = "PERCENT"
    ui:RefreshSelection()
    mw:RunTimers()
    assert(not toggle:IsEnabled(), scope .. " kept Short numbers enabled for a percent-only text")
end
db.general.useShortNumbers = false
CheckPowerFormatting("player", db.player, function() return core.UF.Config.CompileSpec("player") end, false)
db.general.useShortNumbers = true
CheckPowerFormatting("player", db.player, function() return core.UF.Config.CompileSpec("player") end, true)
assert(db.target.powerFullValueShort == nil, "Player toggle changed the Target setting")
db.general.useShortNumbers = false
core.GF.EnsureDB()
local scopes = { "party", "raid" }
if M.SupportsFrameScope("mythicraid") then scopes[#scopes + 1] = "mythicraid" end
for _, scope in ipairs(scopes) do
    core.GF.InvalidateCompiledSpecs(scope)
    CheckPowerFormatting("gf_" .. scope, core.GF.GetConf(scope), function() return core.GF.GetCompiledSpec(scope) end, true)
end
-- Older profiles store a delimiter with its display padding. Opening the
-- inspector must select the matching option without rewriting that profile.
local function CheckDelimiter(scope, key, saved, selected)
    local group = scope:find("^gf_")
    local unit = scope:gsub("^gf_", "")
    local conf = group and core.GF.GetConf(unit) or db[unit]
    conf.showPowerText, conf.showHPText, conf.showHP = true, true, true
    conf.textRight, conf.powerTextRight, conf[key] = "CURPERCENT", "CURMAXPERCENT", saved
    local button = Rows.Show(mw, unit, scope .. "." .. key)
    local read = button._msuf2CommandAction.get()
    assert(read == selected, scope .. "." .. key .. " has no matching dropdown entry for [" .. read .. "]")
    assert(conf[key] == saved, "displaying a delimiter rewrote the preset")
end
CheckDelimiter("player", "hpTextSeparator", " | ", "|")
CheckDelimiter("player", "powerTextSeparator", " / ", "/")
CheckDelimiter("gf_party", "textDelimiter", "-", " - ")
CheckDelimiter("gf_party", "powerTextDelimiter", "", " ")
assert(M.TextDelimiterOption("  ", true) == "  " and M.TextDelimiterOption(" |", false) == " |")
assert(M.TextDelimiterOption(" + ", false) == " + " and M.TextDelimiterOption(nil, true) == nil)

-- A closed mode field and its pooled list rows must agree about the slot's active format.
local function Example(scope, key, closed, choice, opened, detached)
    local button = Rows.Show(mw, scope, function(row)
        if detached then return row.control == "menu2.classpower.advanced.detached.power.text.right" end
        return row.savedKey == key and (row.textSlot == "right" or row.frameDefault)
    end)
    local sample = assert(button._msuf2ValueSample)
    assert(sample:GetText() == closed, key .. ": expected " .. closed .. ", got " .. sample:GetText())
    button:Click()
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == button and row._msuf2Value == choice and row:IsShown() then
            assert(row._msuf2ValueSample:GetText() == opened, key .. " list: " .. row._msuf2ValueSample:GetText())
            button:Click()
            return button
        end
    end
    error("missing " .. choice .. " for " .. key)
end
local player, party = db.player, core.GF.GetConf("party")
player.hpTextSeparator, player.healthTextDecimals, player.hpTextRightHidePercentSymbol = "|", false, false
local right = Example("player", "player.textRight", "900 | 75%", "PERCENTCUR", "75% | 900")
Rows.Show(mw, "player", "player.healthTextDecimals"):Click()
mw:RunTimers()
assert(player.healthTextDecimals and right._msuf2ValueSample:GetText() == "900 | 75.0%", "stale decimal example")
Example("player", "player.textRight", "900 | 75.0%", "PERCENTCUR", "75.0% | 900")
player.powerTextRightHidePercentSymbol = true
Example("player", "player.powerTextRight", "900 / 1200 / 75", "CURPERCENT", "900 / 75")
player.powerBarDetached, player.detachedPowerBarTextOnBar, player.showPower = true, true, true
Example("player", "player.powerTextRight", "900 / 1200 / 75", "CURPERCENT", "900 / 75", true)
party.hpTextReverse, party.healthTextDecimals, party.hpTextRightHidePercentSymbol = true, true, true
Example("party", "gf_party.textRight", "75.0 - 900", "CURMAXPERCENT", "75.0 - 1200 - 900")
party.powerTextRightHidePercentSymbol = false
Example("party", "gf_party.powerTextRight", "900 1200 75%", "CURPERCENT", "900 75%")
db.general.frameDefaults = { healthTextDecimals = true, hpTextRightHidePercentSymbol = true }
Example("all frames", "general.frameDefaults.textRight", "900 / 75.0", "PERCENTCUR", "75.0 / 900")
Example("all frames", "general.frameDefaults.powerTextRight", "900 / 75%", "CURMAXPERCENT", "900 / 1200 / 75%")
-- The live power painter and the editor use the same text and bar sinks.
do
    local conf, g = db.player, db.general
    conf.showPowerText, conf.powerBarDetached, conf.detachedPowerBarTextOnBar, conf.showPowerBar = true, true, true, true
    conf.powerTextCenter, conf.directTextLayout = "CURRENT", true
    conf.noOutline, conf.textBackdrop, conf.fontSlug = true, false, false
    g.noOutline, g.textBackdrop, g.fontSlug = true, false, false
    g.useCustomFontColor, g.fontColorCustomR, g.fontColorCustomG, g.fontColorCustomB = true, 1, 1, 1
    conf.directPowerCenterColor = { r = 1, g = 1, b = 1 }
    g.powerColorMode, g.powerBarColorR, g.powerBarColorG, g.powerBarColorB = "static", 1, 1, 0
    conf.colorPowerTextByType, g.colorPowerTextByType = false, false
    local _, _, ui = Rows.Show(mw, "player", "player.powerFullValueShort")
    local box = ui.unitBox
    local function Paint()
        core.UF.Config.Refresh()
        core.UFPreview.Refresh(box, "SETTINGS")
        mw:RunTimers()
        return box.mock._body.powerTextCenter, box.mock._body.targetPowerBar
    end
    local fs, bar = Paint()
    assert(bar._msufR == 1 and bar._msufG == 1 and bar._msufB == 0 and fs._msufTextB == 1, "white on yellow fixture")
    assert(fs._msufFontFlags == "" and fs._msufShadowA > 0 and fs._msufShadowY == -1, "white text disappears on energy")
    assert(conf.textBackdrop == false and g.textBackdrop == false and conf.noOutline, "contrast edited the saved style")
    conf.showPowerBar = false
    fs, bar = Paint()
    assert(not bar:IsShown() and fs:IsShown() and select(2, fs:GetPoint()) ~= bar and fs._msufShadowA == 0,
        "disabled bar left an edge on the frame text")
    conf.showPowerBar = true
    fs = Paint()
    assert(fs._msufShadowA > 0, "bar re-enabled without contrast")
    conf.showHP, conf.showHPText, conf.textCenter = true, true, "CURRENT"
    conf.directHealthCenterColor = {r = .2, g = .3, b = .4}
    conf.directPowerCenterColor = { r = .1, g = .12, b = .2 }
    fs = Paint()
    assert(fs._msufTextR == .1 and fs._msufShadowA == 0, "dark slot text retained the fallback")
    assert(box.mock._body.hpTextCenter._msufTextR == .2, "custom health text color")
    conf.directHealthCenterColor, conf.directPowerCenterColor = nil, nil
    fs = Paint()
    assert(box.mock._body.hpTextCenter._msufTextR == 1, "cleared health slot kept its custom color")
    assert(fs._msufTextR == 1 and fs._msufShadowA > 0, "cleared slot failed to inherit light text")
    conf.directTextLayout = false
    fs = Paint()
    g.fontColorCustomR, g.fontColorCustomG, g.fontColorCustomB = .04, .05, .06
    fs = Paint()
    assert(fs._msufTextR == .04 and fs._msufShadowA == 0, "stale global power text color")
    g.fontColorCustomR, g.fontColorCustomG, g.fontColorCustomB = 1, 1, 1
    fs = Paint()
    assert(fs._msufTextR == 1 and fs._msufShadowA > 0, "global power text failed to recover contrast")
    g.powerBarColorR, g.powerBarColorG, g.powerBarColorB = 0.05, 0.12, 0.3
    fs = Paint()
    assert(fs._msufShadowA == 0 and fs._msufShadowY == 0, "dark bar retained the fallback")
    g.powerBarColorR, g.powerBarColorG, g.powerBarColorB = 1, 1, 0
    conf.noOutline, g.noOutline = false, false
    fs = Paint()
    assert(fs._msufShadowA == 0 and fs._msufFontFlags:find("OUTLINE"), "outlined text received a second edge")
end
print("menu_text_runtime_slots_smoke " .. flavor .. ": power formats and runtime writers passed")
