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
do
    local frame = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    frame.MSUFUnitKey = "target"
    local conf = db.target
    local prior = { conf.showHP, conf.textLeft, conf.textCenter, conf.textRight }
    conf.showHP, conf.textLeft, conf.textCenter, conf.textRight = true, "NONE", "PERCENT", "ABSORB"
    for _, center in ipairs({ "PERCENT", "NONE", "CURRENTABSORB" }) do
        conf.textCenter = center
        frame.MSUFSpec = core.UF.Config.RefreshUnit("target")
        text.Apply(frame, frame.MSUFSpec)
        local rt = frame._msufTextRuntime
        assert(rt.healthAbsorbSlotCount == 1, "expected a separate absorb slot")
        text.SetHealthTextColor(frame, rt, 0.1, 0.6, 0.9, 0.7)
        local r, green, blue, alpha = frame.hpTextRight:GetTextColor()
        assert(r == 0.1 and green == 0.6 and blue == 0.9 and alpha == 0.7, "absorb slot missed color or opacity")
        if Secrets then
            local opaque = Secrets.New("number")
            local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Text_Common.lua", { strict = true })
            text.SetHealthTextColor(frame, rt, opaque, 0.3, 0.4, opaque)
            assert(#stop() == 0 and frame._msufHealthTextR == nil, "restricted color was inspected or cached")
            assert(rawequal(frame.hpTextRight:GetTextColor(), opaque) and frame.hpTextRight._msufTextR == nil, "absorb lost restricted color")
            if center ~= "NONE" then assert(rawequal(frame.hpTextCenter:GetTextColor(), opaque), "value slot lost restricted color") end
        end
    end
    conf.showHP, conf.textLeft, conf.textCenter, conf.textRight = unpack(prior, 1, 4)
    core.UF.Config.RefreshUnit("target")
end
-- Reuse the same text regions across icon choices, including an explicit override of the global flag.
local customShield = "Interface\\Test Media\\Ward.tga"
do
    local conf = db.target
    local frame = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    frame.MSUFUnitKey = "target"
    local old = { conf.showHP, conf.textLeft, conf.textCenter, conf.textRight, conf.hpTextLeftAbsorbIcon, conf.hpAbsorbIcon, conf.hpTextReverse }
    conf.showHP, conf.textLeft, conf.textCenter, conf.textRight, conf.hpAbsorbIcon = true, "ABSORB", "NONE", "NONE", true
    local function Check(choice, reverse, expected)
        conf.hpTextLeftAbsorbIcon, conf.hpTextReverse = choice, reverse
        frame.MSUFSpec = core.UF.Config.RefreshUnit("target")
        text.Apply(frame, frame.MSUFSpec)
        local rt = frame._msufTextRuntime
        local slot = assert(rt.healthAbsorbSlots[1])
        assert(slot.fs == (reverse and frame.hpTextRight or frame.hpTextLeft))
        for _, n in ipairs({ 25, 0, 25 }) do
            rt.healthAbsorb = n
            slot.plainWriter(slot, 50, 100, nil, false, rt)
            local want = n == 0 and "" or expected .. "25"
            assert(slot.fs:GetText() == want, "absorb icon mismatch: " .. tostring(slot.fs:GetText()) .. " expected " .. want)
        end
    end
    local stock = "|TInterface\\Icons\\INV_Shield_06:0|t "
    Check(nil, false, stock)
    Check(false, false, "")
    Check(customShield, false, "|T" .. customShield .. ":0|t ")
    Check(customShield, true, "|T" .. customShield .. ":0|t ")
    Check("Interface\\Ward.tga|t|Hinvalid", false, stock)
    Check(true, false, stock)
    Check(false, false, "")
    conf.showHP, conf.textLeft, conf.textCenter, conf.textRight, conf.hpTextLeftAbsorbIcon, conf.hpAbsorbIcon, conf.hpTextReverse = unpack(old, 1, 7)
    core.UF.Config.RefreshUnit("target")
end
-- Public health can be paired with a restricted absorb. The combined writer must
-- forward the suffix to the font string without testing or caching its value.
if Secrets then
    local function RestrictedText() return Secrets.New("string") end
    local function Wrap(text, prefix, suffix)
        assert(Secrets.IsSecret(text) and prefix == " + " and suffix == "", "Party lost the + Value prefix")
        return RestrictedText()
    end
    local function Truncate(value)
        assert(not Secrets.IsSecret(value) and type(value) == "number", "TruncateWhenZero expects a public number")
        return value == 0 and "" or tostring(value)
    end
    local env = setmetatable({ issecretvalue = Secrets.IsSecret,
        C_StringUtil = { TruncateWhenZero = Truncate, WrapString = Wrap } }, { __index = mw.env })
    local isolated = { UFText = setmetatable({ BreakUpLargeNumbers = function(value)
        if Secrets.IsSecret(value) then return RestrictedText() end
        return tostring(value)
    end }, { __index = text }) }
    local folder = root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/"
    local path = folder .. "MSUF_UF_Text_Format.lua"
    setfenv(assert(loadfile(folder .. "MSUF_UF_Text_SlotCompile.lua")), env)("MSUF", isolated)
    setfenv(assert(loadfile(path)), env)("MSUF", isolated)
    core.GF.EnsureDB()
    local party, bars = core.GF.GetConf("party"), M.GroupBarsParts
    party.showHPText, party.textCenter, party.hpFullValueShort = true, "CURRENT", false
    local center = bars.TextSlotSpecs(bars.TextValueTabs[1]).center
    assert(bars.SetAbsorb("party", center, "value") == "CURRENTABSORB", "Party + Value did not select combined health")
    core.GF.InvalidateCompiledSpecs("party")
    local spec = core.GF.GetCompiledSpec("party")
    local writes = 0
    local fs = { SetFormattedText = function(_, _, _, suffix)
        assert(Secrets.IsSecret(suffix), "restricted absorb suffix was lost")
        writes = writes + 1
    end }
    function fs:IsShown() return true end
    local rt = isolated.UFText.CompileTextRuntime({ hpTextCenter = fs }, spec, spec.text)
    assert(rt.healthCombinedAbsorbSlotCount == 1 and not rt.healthSlots[1].absorbIcon, "Party + Value did not compile")
    local stop = Secrets.Watch(path, { strict = true })
    for i = 1, 2 do
        rt.healthAbsorb = Secrets.New("number")
        isolated.UFText.UpdateTextSlotsSecret(rt.healthSlots, rt.healthValueSlotCount, 50, nil, "party1", nil, false, rt)
    end
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(writes == 2 and not Secrets.IsSecret(fs._aFmtS), "restricted absorb was cached")

    local function PartyHealth(absorb)
        return isolated.UFText.FormatHealthString("CURRENTABSORB", 50, nil, " ", "party1", false, false, absorb, false, 0, "GROUP")
    end
    assert(PartyHealth(nil) == "50" and PartyHealth(0) == "50", "missing or zero absorb left a suffix")
    assert(PartyHealth(25) == "50 + 25", "Party + Value lost a public absorb with no maximum")

    -- A restricted number still has type number. Only the native doubles know its magnitude.
    local amount, visible
    local function Number(value)
        if Secrets.IsSecret(value) then return amount == 0 and "0" or "1,250" end
        return tostring(value)
    end
    local function Short(value)
        if Secrets.IsSecret(value) then return amount == 0 and "0" or "1.25k" end
        return tostring(value)
    end
    env.C_StringUtil = {
        TruncateWhenZero = function(value)
            assert(Secrets.IsSecret(value), "expected a restricted absorb")
            return amount == 0 and "" or tostring(amount)
        end,
        WrapString = function(body, left, right)
            if body == "" then return "" end
            return (left or "") .. body .. (right or "")
        end,
    }
    local numeric = { UFText = setmetatable({
        type = function(value) return Secrets.IsSecret(value) and "number" or type(value) end,
        BreakUpLargeNumbers = Number, AbbreviateNumbers = Short,
    }, { __index = text }) }
    setfenv(assert(loadfile(folder .. "MSUF_UF_Text_SlotCompile.lua")), env)("MSUF", numeric)
    setfenv(assert(loadfile(path)), env)("MSUF", numeric)
    local function Render(s) return (s:gsub("|H.-|h(.-)|h", "%1")) end
    function fs:SetFormattedText(pattern, ...) visible = Render(string.format(pattern, ...)) end
    stop = Secrets.Watch(path, { strict = true })
    for _, mode in ipairs({ "value", "icon", customShield, "icon", "value" }) do
        local icon = mode ~= "value"
        local prefix = icon and "|TInterface\\Icons\\INV_Shield_06:0|t " or ""
        if mode == customShield then prefix = "|T" .. customShield .. ":0|t " end
        party.hpFullValueShort = icon
        bars.SetAbsorb("party", center, mode)
        assert(bars.AbsorbStyle("party", center) == mode, "wrong absorb selection")
        core.GF.InvalidateCompiledSpecs("party")
        spec = core.GF.GetCompiledSpec("party")
        rt = numeric.UFText.CompileTextRuntime({ hpTextCenter = fs }, spec, spec.text)
        for _, n in ipairs({ 1250, 0 }) do
            amount, visible = n, nil
            rt.healthAbsorb = Secrets.New("number")
            local solo = n == 0 and "" or prefix .. (icon and "1.25k" or "1,250")
            local expected = n == 0 and "50" or "50 + " .. solo
            numeric.UFText.UpdateTextSlotsSecret(rt.healthSlots, rt.healthValueSlotCount, 50, nil, "party1", nil, false, rt)
            assert(visible == expected, mode .. " absorb rendered " .. tostring(visible))
            local function Group(modeKey)
                return Render(numeric.UFText.FormatHealthString(modeKey, 50, nil, " ", "party1", false, icon,
                    rt.healthAbsorb, party.hpTextCenterAbsorbIcon, 0, "GROUP"))
            end
            assert(Group("CURRENTABSORB") == expected and Group("ABSORB") == solo, mode .. " group absorb mismatch")
        end
    end
    violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))

    -- A client with TruncateWhenZero and WrapString but no number formatter: a restricted absorb without an icon shows its
    -- digits and never hands WrapString a nil prefix.
    local bare = setmetatable({ issecretvalue = Secrets.IsSecret, BreakUpLargeNumbers = false, AbbreviateNumbers = false,
        AbbreviateLargeNumbers = false, ShortenNumber = false, C_StringUtil = {
            TruncateWhenZero = env.C_StringUtil.TruncateWhenZero,
            WrapString = function(body, left, right)
                assert(left ~= nil, "WrapString got a nil prefix")
                return left .. body .. right
            end } }, { __index = mw.env })
    local plain = { UFText = setmetatable({ BreakUpLargeNumbers = false, AbbreviateNumbers = false, AbbreviateLargeNumbers = false },
        { __index = numeric.UFText }) }
    setfenv(assert(loadfile(folder .. "MSUF_UF_Text_SlotCompile.lua")), bare)("MSUF", plain)
    setfenv(assert(loadfile(path)), bare)("MSUF", plain)
    amount = 1250
    local shown = plain.UFText.FormatHealthString("ABSORB", 50, nil, " ", "party1", false, false, Secrets.New("number"), false, 0, "GROUP")
    assert(shown == "1250", "a restricted absorb without a formatter showed " .. tostring(shown))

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
-- Exercise the actual editor list and restore the stock icon, including after an imported media selection.
do
    local lsm = core.PublicGlobals.MSUF_GetSharedMedia()
    assert(lsm and lsm:Register("msuf_statusicon", "Ward", customShield), "missing test media")
    mw:RunTimers()
    local function Pick(scope, key, conf)
        local old = { conf.textCenter, conf.hpTextCenterAbsorbIcon, conf.showHP, conf.showHPText }
        conf.textCenter, conf.hpTextCenterAbsorbIcon, conf.showHP, conf.showHPText = "CURRENTABSORB", false, true, true
        local function Choose(from, to)
            local button = Rows.Show(mw, scope, function(row)
                return row.savedKey == key and row.textSlot == "center" and row.control:match("%.slot%.absorb$")
            end)
            assert(button._msuf2CommandAction.get() == from, "missing " .. from)
            button:Click()
            for _, row in ipairs(mw.world.widgets.frames) do
                if row._msuf2Owner == button and row._msuf2Value == to and row:IsShown() then
                    row:Click()
                    mw:RunTimers()
                    return
                end
            end
            error("missing absorb option " .. to)
        end
        Choose("value", customShield)
        assert(conf.hpTextCenterAbsorbIcon == customShield and conf.textCenter == "CURRENTABSORB")
        Choose(customShield, "icon")
        assert(conf.hpTextCenterAbsorbIcon == true and conf.textCenter == "CURRENTABSORB")
        conf.textCenter, conf.hpTextCenterAbsorbIcon, conf.showHP, conf.showHPText = unpack(old, 1, 4)
    end
    Pick("player", "player.hpTextCenterAbsorbIcon", db.player)
    Pick("party", "gf_party.hpTextCenterAbsorbIcon", core.GF.GetConf("party"))
end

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
-- The decimals row's view hides the mode row; its own field shows the new example once it is back in view, without a reopen.
assert(not right:GetParent():IsShown(), "the decimals row now shares the view of the mode row: check its example in place")
assert(player.healthTextDecimals and Example("player", "player.textRight", "900 | 75.0%", "PERCENTCUR", "75.0% | 900") == right,
    "stale decimal example")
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
    -- With the shipped Layers (text 2, bar 6) the number on the detached bar stands above the fill, also after a repaint
    -- without any change, and still below the next Layer.
    local function LayerStart(layer) return core.UF.Layers.FrameElementLevel(box.mock._body, layer, 0, 0) end
    conf.powerTextLayer, conf.detachedPowerBarFrameLevelOffset = 2, 6
    for _ = 1, 2 do
        fs, bar = Paint()
        local level = fs:GetParent():GetFrameLevel()
        assert(level > bar:GetFrameLevel(), "the detached bar covers the number that stands on it")
        assert(level < LayerStart(7), "the number on the detached bar left the bar's Layer")
    end
    conf.powerTextLayer = 10
    fs = Paint()
    assert(fs:GetParent():GetFrameLevel() >= LayerStart(10), "a higher Layer of the power text is ignored")
    conf.powerTextLayer, conf.detachedPowerBarTextOnBar = 2, false
    fs = Paint()
    assert(fs:GetParent():GetFrameLevel() < LayerStart(3), "power text on the frame took the Layer of the detached bar")
    conf.detachedPowerBarTextOnBar = true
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
    local hp, writes = box.mock._body.hpTextCenter, 0
    local hpColor, powerColor = hp.SetTextColor, fs.SetTextColor
    hp.SetTextColor = function(self, ...) writes = writes + 1; hpColor(self, ...) end
    fs.SetTextColor = function(self, ...) writes = writes + 1; powerColor(self, ...) end
    local previousX = conf.directNameOffsetX
    conf.directNameOffsetX = (previousX or 0) + 3
    Paint()
    assert(writes == 0 and hp._msufTextR == .2 and fs._msufTextR == .1, "moving the name repainted direct slots: " .. writes)
    hp.SetTextColor, fs.SetTextColor = hpColor, powerColor
    conf.directNameOffsetX = previousX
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
    conf.powerBarDetached, conf.detachedPowerBarTextOnBar = false, false
    conf.width, conf.height, conf.hpOffsetY, conf.powerOffsetY = 210, 34, -7, 4
    conf.hpOffsetX, conf.powerOffsetX, conf.hpTextRightOffsetX, conf.powerTextRightOffsetX = -9, -13, 0, 0
    conf.textRight, conf.powerTextRight, conf.hpTextReverse = "CURPERCENT", "CURRENT", false
    conf.textCenter, conf.powerTextCenter = "NONE", "NONE"
    conf.hpTextRightOffsetY, conf.powerTextRightOffsetY = 0, 0
    conf.hpTextRightFontSize, conf.powerTextRightFontSize = 14, 12
    Paint()
    local hp, power = box.mock._body.hpTextRight, box.mock._body.powerTextRight
    assert(34 + hp._msufY - power._msufY >= 14 + 12 + 2, "short frame overlaps the two right values")
    assert(conf.hpOffsetY == -7 and conf.powerOffsetY == 4, "fitting values rewrote the offsets")
    conf.height = 40
    Paint()
    assert(hp._msufY == -7 and power._msufY == 4, "full height did not restore the authored positions")
    conf.height, conf.hpTextRightOffsetY = 34, 1
    Paint()
    assert(hp._msufY == -6 and power._msufY == 4, "slot placement was overridden")
    conf.hpTextRightOffsetY, conf.powerTextRight = 0, "NONE"
    Paint()
    assert(hp._msufY == -7, "a hidden value displaced health")
end
-- Group frames ship the same two Layers and always hang the power text on the power bar: detaching it must not cover the text.
do
    party.detachedPowerBarTextOnBar = true
    party.powerTextLayer, party.detachedPowerBarFrameLevelOffset = 2, 6
    local toggle, _, ui = Rows.Show(mw, "party", "gf_party.powerBarDetached")
    assert(not toggle._msuf2CommandAction.get(), "party fixture starts with an attached bar")
    toggle:Click("LeftButton")
    mw:RunTimers()
    local cell = ui.groupBox._msufGFRenderState.mock._cell
    local number, bar = cell.powerTextRight, cell.targetPowerBar
    assert(bar:IsShown() and number:IsShown() and select(2, number:GetPoint()) == bar, "party fixture has no text on the detached bar")
    assert(number:GetParent():GetFrameLevel() > bar:GetFrameLevel(), "the detached party bar covers its number")
end
print("menu_text_runtime_slots_smoke " .. flavor .. ": power formats and runtime writers passed")
