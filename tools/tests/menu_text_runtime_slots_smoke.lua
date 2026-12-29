-- menu_text_runtime_slots_smoke.lua <root> <flavor>
-- Short numbers in the Power Text part of the unit and group editors reach the runtime text slots and the editor preview.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local MW = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
local Secrets = (flavor == "Mainline" or flavor == "Forever") and assert(loadfile(root .. "/tools/tests/classpower_secrets.lua"))()
local hoverHP, hoverPower, powerReads
local unknownResource, typeReads = false, 0
local mw = MW.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        local powerType = world.env.UnitPowerType
        world.env.UnitPowerType = function(unit, ...)
            if unknownResource and unit == "target" then
                if Secrets then return Secrets.New("number"), Secrets.New("string") end
                return nil, nil
            end
            if unit == "target" then typeReads = typeReads + 1 end
            return powerType(unit, ...)
        end
        local maximum = world.env.UnitHealthMax
        world.env.UnitHealthMax = function(unit, ...)
            if unit == "target" and hoverHP then return 100 end
            return maximum(unit, ...)
        end
        local hp, power = world.env.UnitHealth, world.env.UnitPower
        world.env.UnitHealth = function(unit, ...)
            if unit == "target" and hoverHP then return hoverHP end
            return hp(unit, ...)
        end
        world.env.UnitPower = function(unit, ...)
            if unit == "target" and hoverPower then
                powerReads = (powerReads or 0) + 1
                return hoverPower
            end
            return power(unit, ...)
        end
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
    local frame, hooks = mw.env.CreateFrame("Frame", nil, mw.env.UIParent), {}
    frame.MSUFUnitKey, frame._msufCoreVisible = "target", true
    frame._msufActiveElements = { HealthText = true, PowerText = true }
    core.UF.attachedFrames[frame] = true
    local over = false
    function frame:IsMouseOver() return over end
    function frame:HookScript(name, callback) hooks[name] = callback end
    local spec = core.UF.Config.RefreshUnit("target")
    local cfg = spec.text
    spec.showHealthText, spec.showPowerText = true, true
    cfg.healthLeft, cfg.healthCenter, cfg.healthRight = "NONE", "CURRENT", "NONE"
    cfg.powerLeft, cfg.powerCenter, cfg.powerRight = "NONE", "CURRENT", "NONE"
    cfg.healthMouseover, cfg.powerMouseover = true, true
    cfg.healthMouseoverFadeOut, cfg.powerMouseoverFadeOut = 0, 0
    cfg.healthMouseoverFadeIn, cfg.powerMouseoverFadeIn = 0, 0
    frame.MSUFSpec = spec
    text.Apply(frame, spec)
    local rt = frame._msufTextRuntime
    assert(frame._msufHoverHealth and frame._msufHoverPower and rt.healthSlotCount > 0 and rt.powerSlotCount > 0,
        "missing mouseover text fixture")
    local hp, power = core.UF.elements.HealthText, core.UF.elements.PowerText
    local markHP = hp.SelectEventUpdate(frame, spec, "UNIT_HEALTH", hp.Update)
    local markPower = power.SelectEventUpdate(frame, spec, "UNIT_POWER_UPDATE", power.Update)
    hoverHP, hoverPower = 51, 32
    markHP(frame)
    markPower(frame)
    assert(not frame._msufTextDirtyQueued, "hidden text armed the periodic queue")
    hoverHP, hoverPower, over = 63, 24, true
    hooks.OnEnter(frame)
    local function CheckValues(health, energy)
        local h, e = tostring(frame.hpTextCenter:GetText()), tostring(frame.powerTextCenter:GetText())
        assert(h:find(tostring(health), 1, true) and e:find(tostring(energy), 1, true),
            "mouseover restored stale values: " .. h .. " / " .. e)
    end
    CheckValues(63, 24)
    over = false
    hooks.OnLeave(frame)
    hoverHP, hoverPower = 72, 18
    markHP(frame)
    markPower(frame)
    over = true
    hooks.OnShow(frame)
    CheckValues(72, 18)
    over = false
    hooks.OnLeave(frame)
    hoverHP, hoverPower = 81, 13
    markHP(frame)
    markPower(frame)
    cfg.healthMouseover, cfg.powerMouseover = false, false
    text.Apply(frame, spec)
    CheckValues(81, 13)
    cfg.healthMouseover, cfg.powerMouseover = true, true
    text.Apply(frame, spec)
    -- A bar-only update can publish a dispatch sample after the last hidden text event.
    cfg.healthCenter, cfg.powerCenter = "CURPERCENT", "CURPERCENT"
    rt = text.CompileTextRuntime(frame, spec, cfg)
    hoverHP, hoverPower = 57, 34
    markHP(frame)
    markPower(frame)
    rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = 7, true
    rt._dispatchPowerPercent, rt._dispatchPowerPercentReady = 9, true
    over = true
    hooks.OnEnter(frame)
    local currentHP, currentPower = frame.hpTextCenter:GetText(), frame.powerTextCenter:GetText()
    hp.UpdateHealthTextValues(frame, "UNIT_HEALTH", "target")
    power.Update(frame, "UNIT_POWER_UPDATE", "target")
    assert(currentHP == frame.hpTextCenter:GetText() and currentPower == frame.powerTextCenter:GetText(),
        "a prior bar-only dispatch leaked into the next mouse entry")

    cfg.healthCenter, cfg.powerCenter = "CURRENT", "CURRENT"
    rt = text.CompileTextRuntime(frame, spec, cfg)
    hoverHP, hoverPower = 71, 29
    markHP(frame)
    markPower(frame)
    local tickers = mw.world.widgets.tickers
    local ticker = tickers[#tickers]
    over = false
    hooks.OnLeave(frame)
    ticker.callback()
    assert(not frame._msufTextDirtyQueued and frame._msufHoverHealth._msufHoverPending and frame._msufHoverPower._msufHoverPending,
        "work queued before hiding was not deferred")
    hoverHP, hoverPower, over = 76, 35, true
    hooks.OnEnter(frame)
    CheckValues(76, 35)
    ticker.callback()
    assert(ticker.cancelled, "idle hover queue did not release its ticker")

    over = false
    hooks.OnLeave(frame)
    markHP(frame)
    markPower(frame)
    hoverHP, hoverPower = 45, 37
    hp.UpdateHealthTextValues(frame, "UNIT_MAXHEALTH", "target")
    power.Update(frame, "UNIT_MAXPOWER", "target")
    CheckValues(45, 37)
    assert(not frame._msufHoverHealth._msufHoverPending and not frame._msufHoverPower._msufHoverPending,
        "a newer authoritative value left a redundant hover refresh")
    markPower(frame)
    frame._msufPowerResourceMissing, powerReads, over = true, 0, true
    hooks.OnEnter(frame)
    assert(powerReads == 0, "missing resource reread on mouse entry")
    frame._msufPowerResourceMissing, over = nil, false
    hooks.OnLeave(frame)
    local realtime = power.SelectEventUpdate(frame, { power = { frequent = true } }, "UNIT_POWER_FREQUENT", power.Update)
    markHP(frame)
    markPower(frame)
    realtime(frame, "UNIT_POWER_FREQUENT", "target", 21)
    realtime(frame, "UNIT_POWER_FREQUENT", "target", 22)
    CheckValues(45, 22)
    assert(frame._msufTextDirtyMask == 1 and frame._msufHoverHealth._msufHoverPending == frame
        and not frame._msufHoverPower._msufHoverPending, "realtime power cancelled the wrong channel")
    hoverHP, hoverPower = 47, 28
    markPower(frame)
    hp.UpdateHealthTextValues(frame, "UNIT_MAXHEALTH", "target")
    hp.UpdateHealthTextValues(frame, "UNIT_MAXHEALTH", "target")
    CheckValues(47, 22)
    assert(frame._msufTextDirtyMask == 2 and frame._msufHoverPower._msufHoverPending == frame
        and not frame._msufHoverHealth._msufHoverPending, "direct HP cancelled the wrong channel")
    over = true
    hooks.OnEnter(frame)
    CheckValues(47, 28)
    over = false
    hooks.OnLeave(frame)
    frame._msufHealthTextMirror = function() end
    markHP(frame)
    assert(frame._msufTextDirtyMask == 1, "hidden HP stopped feeding the visible mirror")
    frame._msufHoverPower._msufHoverFading = true
    markPower(frame)
    assert(frame._msufTextDirtyMask == 3, "a still-fading layer lost its updates")
    hp.Disable(frame)
    power.Disable(frame)
    core.UF.attachedFrames[frame] = nil
    hoverHP, hoverPower = nil, nil
    core.UF.Config.RefreshUnit("target")
end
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
-- "Deficit" is what is missing: full health shows nothing, as in the class resource health text, and never "-0".
do
    local fs = mw.env.UIParent:CreateFontString()
    local spec = { scope = "single", showHealthText = true, text = { healthCenter = "DEFICIT" } }
    local rt = text.CompileTextRuntime({ MSUFUnitKey = "target", hpTextCenter = fs }, spec, spec.text)
    for _, writer in ipairs({ "writer", "plainWriter" }) do
        for _, step in ipairs({ { 25, "-25" }, { 0, "" }, { 25, "-25" } }) do
            rt.healthMissing = step[1]
            rt.healthSlots[1][writer](rt.healthSlots[1], 100 - step[1], 100, nil, false, rt)
            assert(fs:GetText() == step[2], writer .. " deficit of " .. step[1] .. " shows " .. tostring(fs:GetText()))
        end
    end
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
    local numeric = { Apply = { Text = function(target, value) target:SetText(value) end }, UFText = setmetatable({
        type = function(value) return Secrets.IsSecret(value) and "number" or type(value) end,
        BreakUpLargeNumbers = Number, AbbreviateNumbers = Short,
    }, { __index = text }) }
    env.UnitHealthMissing = function() return Secrets.New("number") end
    setfenv(assert(loadfile(folder .. "MSUF_UF_Text_SlotCompile.lua")), env)("MSUF", numeric)
    setfenv(assert(loadfile(path)), env)("MSUF", numeric)
    local function Render(s) return (s:gsub("|H.-|h(.-)|h", "%1")) end
    function fs:SetFormattedText(pattern, ...) visible = Render(string.format(pattern, ...)) end
    function fs:SetText(value) visible = Render(value) end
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
    -- A restricted deficit of zero shows nothing either.
    for _, short in ipairs({ true, false }) do
        party.textCenter, party.hpFullValueShort = "DEFICIT", short
        core.GF.InvalidateCompiledSpecs("party")
        spec = core.GF.GetCompiledSpec("party")
        rt = numeric.UFText.CompileTextRuntime({ hpTextCenter = fs }, spec, spec.text)
        for _, n in ipairs({ 1250, 0, 1250 }) do
            amount, visible, rt.healthMissing = n, nil, Secrets.New("number")
            local expected = n == 0 and "" or short and "-1.25k" or "-1,250"
            numeric.UFText.UpdateTextSlotsSecret(rt.healthSlots, rt.healthValueSlotCount, 50, nil, "party1", nil, false, rt)
            assert(visible == expected, "restricted deficit rendered " .. tostring(visible))
            local group = Render(numeric.UFText.FormatHealthString("DEFICIT", 50, nil, " ", "party1", false, short, nil, false, 0, "GROUP"))
            assert(group == expected, "restricted group deficit rendered " .. group)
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
        local direct = [[Interface\AddOns\My Art\Blue Sea.tga]]
        local function Choose(from, to)
            local button = Rows.Show(mw, scope, function(row)
                return row.savedKey == key and row.textSlot == "center" and row.control:match("%.slot%.absorb$")
            end)
            assert(button._msuf2CommandAction.get() == from, "missing " .. from)
            button:Click()
            if to == direct then
                for _, frame in ipairs(mw.world.widgets.frames) do
                    if frame:GetName() == "MSUF2NativeDropdownList" then
                        local box = assert(frame._msuf2SearchBox)
                        assert(box._msuf2PathButton):Click()
                        box:SetText(direct)
                        MW.FireScript(box, "OnTextChanged")
                        break
                    end
                end
            end
            for _, row in ipairs(mw.world.widgets.frames) do
                if row._msuf2Owner == button and row._msuf2Value == to and row:IsShown() then
                    row:Click()
                    mw:RunTimers()
                    return
                end
            end
            error("missing absorb option " .. to)
        end
        Choose("value", direct)
        assert(conf.hpTextCenterAbsorbIcon == direct and conf.textCenter == "CURRENTABSORB")
        Choose(direct, customShield)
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
-- Re-enter the actual migration pass; reopening a ready menu would skip enum repair.
do
    local testDB = {}
    local groups = { "gf_party", "gf_raid", "gf_mythicraid" }
    for _, key in ipairs(groups) do
        testDB[key] = { powerTextLeft = "POWERLABEL", powerTextCenter = "SHORTLABEL",
            powerTextRight = "CUSTOMTEXT", powerTextRightCustom = "Guard" }
    end
    core.GF.RepairGroupDB(testDB)
    for _, key in ipairs(groups) do
        local c = testDB[key]
        assert(c.powerTextLeft == "POWERLABEL" and c.powerTextCenter == "SHORTLABEL", key .. " resource labels lost on repair")
        assert(c.powerTextRight == "CUSTOMTEXT" and c.powerTextRightCustom == "Guard", key .. " custom text lost on repair")
    end
    testDB.gf_party.powerTextLeft = "UNKNOWN"
    core.GF.RepairGroupDB(testDB)
    assert(testDB.gf_party.powerTextLeft ~= "UNKNOWN", "invalid value survived repair")
end
-- Labels are not numeric slots. A mixed layout still paints its numeric neighbours.
do
    local conf = db.target
    local frame = mw.env.CreateFrame("Frame", nil, mw.env.UIParent)
    frame.MSUFUnitKey = "target"
    conf.showHP, conf.showPowerText, conf.powerTextReverse = true, true, false
    conf.textLeft, conf.textCenter, conf.textRight = "HEALTHLABEL", "CUSTOMTEXT", "NONE"
    conf.textCenterCustom, conf.hpTextReverse = "Garde|c\n", false
    conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRight = "POWERLABEL", "SHORTLABEL", "CUSTOMTEXT"
    conf.powerTextRightCustom = "Focus 50%"
    local function Layout()
        frame.MSUFSpec = core.UF.Config.RefreshUnit("target")
        text.Apply(frame, frame.MSUFSpec)
        return frame._msufTextRuntime
    end
    local rt = Layout()
    assert(frame.hpTextLeft:GetText() == "HP", "missing health label")
    assert(frame.hpTextCenter:GetText() == "Gardec", "unsafe or missing custom label")
    assert(rt.healthValueSlotCount == 0 and rt.powerSlotCount == 0, "fixed labels became number writers")
    local function Power(id, token, full, short)
        text.UpdatePower(frame, "UNIT_DISPLAYPOWER", "target", nil, nil, id, token, true)
        assert(frame.powerTextLeft:GetText() == full, "wrong resource " .. tostring(frame.powerTextLeft:GetText()))
        assert(frame.powerTextCenter:GetText() == short and frame.powerTextRight:GetText() == "Focus 50%")
    end
    local events = core.UF.elements.PowerText.GetEvents(frame, frame.MSUFSpec)
    for _, event in ipairs(events) do
        assert(event ~= "UNIT_POWER_FREQUENT" and event ~= "UNIT_POWER_UPDATE", "label-only subscribed to value ticks")
    end
    Power(3, "ENERGY", "Energy", "EN")
    local writes, original = 0, frame.powerTextLeft.SetText
    frame.powerTextLeft.SetText = function(...) writes = writes + 1 return original(...) end
    for i = 1, 25 do text.UpdatePower(frame, "UNIT_POWER_UPDATE", "target", i, 100, 3, "ENERGY", false) end
    frame.powerTextLeft.SetText = nil
    assert(writes == 0, "power label rewrote on steady resource")
    assert(text.CleanLabel(string.rep("Ö", 48)) == string.rep("Ö", 24))
    if Secrets then assert(text.PowerLabel(Secrets.New("number"), Secrets.New("string")) == "") end
    unknownResource = true
    text.UpdatePower(frame, "PLAYER_TARGET_CHANGED", "target")
    assert(frame.powerTextLeft:GetText() == "" and frame.powerTextCenter:GetText() == "", "stale resource on target change")
    unknownResource = false
    Power(1, "RAGE", "Rage", "RG")
    Power(6, "RUNIC_POWER", "Runic Power", "RP")
    Power(2, "FOCUS", "Focus", "FP")
    Power(0, "MANA", "Mana", "MP")
    local oldHP, oldPower = db.general.colorHealthTextByHealth, db.general.colorPowerTextByType
    local prevHP, prevPower = conf.colorHealthTextByHealth, conf.colorPowerTextByType
    conf.colorHealthTextByHealth, db.general.colorHealthTextByHealth = "CLASS", "CLASS"
    Layout()
    local nameEvents = core.UF.elements.HealthText.GetEvents(frame, frame.MSUFSpec)
    assert(#nameEvents == 1 and nameEvents[1] == "UNIT_NAME_UPDATE", "label dropped late class data")
    conf.colorHealthTextByHealth, db.general.colorHealthTextByHealth = "HEALTH", "HEALTH"
    conf.colorPowerTextByType, db.general.colorPowerTextByType = true, true
    rt = Layout()
    assert(rt.healthColorByHealth and rt.powerColorByType == true, "label color fixture inactive")
    frame._msufCoreVisible, frame._msufActiveElements = true, { HealthText = true }
    core.UF.attachedFrames[frame] = true
    local element = core.UF.elements.HealthText
    local mark = element.SelectEventUpdate(frame, frame.MSUFSpec, "UNIT_HEALTH", element.Update)
    local mirrored = 0
    frame._msufHealthTextMirror = function() mirrored = mirrored + 1 end
    for _, hp in ipairs({ 100, 22 }) do
        hoverHP = hp
        mark(frame, "UNIT_HEALTH", "target")
        local tickers = mw.world.widgets.tickers
        assert(frame._msufTextDirtyQueued and tickers[#tickers], "health label missed normal queue")
        for _, ticker in ipairs(tickers) do
            if ticker.delay == 0.25 and not ticker.cancelled then ticker.callback() end
        end
        assert(rt._textGradientPct == hp, "queued label ignored gradient at " .. hp)
    end
    assert(mirrored == 2, "mirror missed queued label color")
    frame._msufHealthTextMirror, core.UF.attachedFrames[frame], hoverHP = nil, nil, nil
    conf.textRight = "CURRENT"
    Layout()
    text.UpdateHealth(frame, "UNIT_HEALTH", "target", 87, 100)
    assert(frame.hpTextLeft._msufTextR == frame.hpTextRight._msufTextR, "health label lost mixed gradient")
    conf.textRight = "NONE"
    conf.powerTextLeft, conf.powerTextCenter = "NONE", "NONE"
    Layout()
    text.UpdatePower(frame, "UNIT_DISPLAYPOWER", "target", nil, nil, 1, "RAGE", true)
    assert(frame._msufTextPowerType == 1, "custom-only power text ignored type color")
    conf.powerTextLeft, conf.powerTextCenter = "POWERLABEL", "SHORTLABEL"
    db.general.colorHealthTextByHealth, db.general.colorPowerTextByType = oldHP, oldPower
    conf.colorHealthTextByHealth, conf.colorPowerTextByType = prevHP, prevPower
    conf.hpTextReverse, conf.textCenterCustom = true, "Défense"
    conf.powerTextRight = "CURRENT"
    Layout()
    assert(frame.hpTextRight:GetText() == "HP" and frame.hpTextCenter:GetText() == "Défense")
    text.UpdatePower(frame, "UNIT_DISPLAYPOWER", "target", 40, 100, 3, "ENERGY", true)
    assert(frame.powerTextLeft:GetText() == "Energy" and frame.powerTextRight:GetText():find("40"))
    conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRight = "NONE", "NONE", "NONE"
    conf.hpTextReverse, conf.textCenter = false, "NONE"
    assert(not Layout().powerLabels and not frame.powerTextLeft:IsShown(), "label survived rebind")
    local function SelectCustom(scope, key, cfg, override, target)
        target = target or "textCenter"
        local button = Rows.Show(mw, scope, function(row)
            if override then return row.control == override end
            return row.savedKey == key and row.textSlot == "center" and row.control:match("%.slot%.mode$")
        end)
        button:Click()
        for _, row in ipairs(mw.world.widgets.frames) do
            if row._msuf2Owner == button and row._msuf2Value == "CUSTOMTEXT" and row:IsShown() then
                row:Click()
                mw:RunTimers()
                local edit = assert(button._msuf2CustomText, "no editor for " .. target)
                assert(edit:IsShown())
                edit:SetText("Armor")
                edit:GetScript("OnEnterPressed")(edit)
                mw:RunTimers()
                assert(cfg[target] == "CUSTOMTEXT" and cfg[target .. "Custom"] == "Armor", "choice did not reach " .. target)
                edit:GetScript("OnEditFocusGained")(edit)
                edit:SetText("Never committed")
                edit:GetScript("OnEscapePressed")(edit)
                assert(edit:GetText() == "Armor" and cfg[target .. "Custom"] == "Armor")
                button._msuf2OnValueChanged("CURRENT")
                mw:RunTimers()
                assert(not edit:IsShown() and cfg[target] == "CURRENT" and cfg[target .. "Custom"] == "Armor")
                button._msuf2OnValueChanged("CUSTOMTEXT")
                mw:RunTimers()
                assert(edit:IsShown() and edit:GetText() == "Armor" and cfg[target] == "CUSTOMTEXT")
                return
            end
        end
        error("custom text is missing in " .. scope)
    end
    SelectCustom("target", "target.textCenter", conf)
    SelectCustom("party", "gf_party.textCenter", party)
    db.bars.playerHPBarEnabled, db.bars.playerHPBarUsePlayerText, db.bars.playerHPBarTextEnabled = true, false, true
    SelectCustom("player", nil, db.bars, "menu2.classpower.advanced.player.hp.text.left", "playerHPBarTextLeft")
    db.player.showPowerText, db.player.powerBarDetached = true, true
    SelectCustom("player", nil, db.player, "menu2.classpower.advanced.detached.power.text.right", "powerTextRight")
    db.focus.textCenter, db.focus.textCenterCustom = "CUSTOMTEXT", "Local"
    SelectCustom("all frames", "general.frameDefaults.textCenter", db.general.frameDefaults, "menu2.frame.defaults.shared.text.center")
    assert(db.focus.textCenterCustom == "Local", "All frames replaced an explicit user override")
    assert(db.general.frameDefaults.textCenterCustom == "Armor", "shared caption was not saved")
    local followers = 0
    for _, key in ipairs({ "player", "pet", "boss", "targettarget", "focustarget" }) do
        if db[key] and db[key].textCenter == "CUSTOMTEXT" and db[key].textCenterCustom == "Armor" then followers = followers + 1 end
    end
    assert(followers > 0, "missing projection into default frames")
end
do
    local source = { textLeft = "CUSTOMTEXT", textLeftCustom = "Life", powerTextRight = "CUSTOMTEXT", powerTextRightCustom = "Fuel" }
    local copy = { player = source, target = { textLeftCustom = "Old" }, gf_party = source, gf_raid = { textLeftCustom = "Old" } }
    assert(M.UnitPage.CopyUnitInto(copy, "player", "target", { text = true }))
    assert(copy.target.textLeftCustom == "Life" and copy.target.powerTextRightCustom == "Fuel", "frame copy lost custom labels")
    assert(M.GroupPage.CopyGroupSettings("party", "raid", { text = true }, copy))
    assert(copy.gf_raid.textLeftCustom == "Life" and copy.gf_raid.powerTextRightCustom == "Fuel", "group copy lost custom labels")
    for _, side in ipairs({ "Left", "Center", "Right" }) do
        assert(core.ProfileSync.Owner({ "bars", "playerHPBarText" .. side .. "Custom" }) == "resources", "custom text not in resource sync")
    end
end
do
    local conf = db.target
    conf.showPowerText, conf.powerTextLeft, conf.powerTextRight = true, "POWERLABEL", "SHORTLABEL"
    local _, _, ui = Rows.Show(mw, "target", "target.powerFullValueShort")
    core.UF.Config.Refresh()
    core.UFPreview.Refresh(ui.unitBox, "SETTINGS")
    mw:RunTimers()
    local frame = ui.unitBox.mock._body
    local sample = frame._msufPreviewScene.sample
    assert(frame.powerTextLeft:GetText() == text.PowerLabel(sample.powerType, sample.powerToken), "scene used live label")
    assert(frame.powerTextRight:GetText() == text.PowerLabel(sample.powerType, sample.powerToken, true), "scene used live abbreviation")
    local before = typeReads
    text.Apply(frame, frame.MSUFSpec)
    assert(typeReads == before, "preview read target resource type")
    party.textLeft, party.textCenter, party.textCenterCustom = "HEALTHLABEL", "CUSTOMTEXT", "Life"
    party.powerTextRight, party.showPowerText, party.showPower = "POWERLABEL", true, true
    core.GF.InvalidateCompiledSpecs("party")
    local _, _, group = Rows.Show(mw, "party", "gf_party.powerBarDetached")
    mw:RunTimers()
    local cell = group.groupBox._msufGFRenderState.mock._cell
    local scene = cell._msufGFPreviewScene or cell._msufPreviewScene
    local hp = cell.MSUFSpec.text.healthReverse and cell.hpTextRight or cell.hpTextLeft
    assert(hp:GetText() == "HP" and cell.hpTextCenter:GetText() == "Life", "preview fixture missing labels")
    scene:SetLayerFilter({ text = false })
    assert(hp:GetText() == "", "text layer did not turn off")
    scene:SetLayerFilter(nil)
    assert(hp:GetText() == "HP" and cell.hpTextCenter:GetText() == "Life", "preview did not restore labels")
    assert(cell.powerTextRight:GetText() == "Mana", "group preview did not restore resource")
    local active = { MSUFUnitKey = "party1", powerTextLeft = mw.env.UIParent:CreateFontString(),
        powerTextRight = mw.env.UIParent:CreateFontString() }
    local element = core.UF.elements.PowerText
    for _, mode in ipairs({ "PERCENT", "CURRENT" }) do
        local spec = { scope = "group", showPowerText = true, text = { powerLeft = "POWERLABEL", powerRight = mode } }
        local rt = text.CompileTextRuntime(active, spec, spec.text)
        if mode == "PERCENT" then assert(rt.powerHotFromPercent, "mixed group lost percent writer")
        else assert(rt.powerHot and rt.powerHot ~= text.UpdatePower, "mixed group lost value writer") end
        local update = element.SelectUpdate(active, spec)
        update(active, "UNIT_DISPLAYPOWER", "party1", 50, 100, 1, "RAGE", true)
        assert(active.powerTextLeft:GetText() == "Rage", "mixed group missed identity")
        local fast = mode == "PERCENT" and rt.powerHotFromPercent or rt.powerHot
        if mode == "PERCENT" then fast(active, "UNIT_POWER_UPDATE", "party1", 68, false)
        else fast(active, "UNIT_POWER_UPDATE", "party1", 68, 100, 1, "RAGE", false) end
        assert(active.powerTextRight:GetText():find("68") and active.powerTextLeft:GetText() == "Rage", "mixed group lost number")
    end
end
-- A font, layout or color pass paints the base color first. A label takes the resource color again in the same pass, like
-- a number beside it.
do
    local conf, general = db.player, db.general
    general.powerColorMode, general.colorPowerTextByType = nil, true
    conf.powerTextColorByType, conf.showPowerText = true, true
    conf.powerTextLeft, conf.powerTextCenter, conf.powerTextRightCustom = "NONE", "NONE", "Fuel"
    core.UF.Factory.SpawnAll()
    local frame = core.UF.frames.player
    frame:Show()
    local _, token = mw.env.UnitPowerType("player")
    local function Color(r, g, b)
        general.powerColorOverrides = { [token] = { r, g, b } }
        core.UF.RefreshColors()
    end
    local function Check(mode, step, r, g, b)
        mw:RunTimers()
        local fs = frame.powerTextRight
        local red, green, blue = fs:GetTextColor()
        assert(fs:IsShown() and red == r and green == g and blue == b,
            mode .. " " .. step .. ": " .. table.concat({ tostring(red), tostring(green), tostring(blue) }, ","))
    end
    for _, mode in ipairs({ "PERCENT", "POWERLABEL", "SHORTLABEL", "CUSTOMTEXT" }) do
        conf.powerTextRight = mode
        core.UF.Config.Refresh()
        Color(.25, .5, .75)
        core.UF.Apply("player")
        Check(mode, "lost the resource color on apply", .25, .5, .75)
        mw.env.MSUF_FontApplyEpoch = (tonumber(mw.env.MSUF_FontApplyEpoch) or 0) + 1
        core.UF.RefreshElements("player", { "Text", "NameText", "HealthText", "PowerText" }, "FONT_RUNTIME")
        Check(mode, "lost the resource color in the font pass", .25, .5, .75)
        Color(.75, .5, .25)
        Check(mode, "kept the old resource color", .75, .5, .25)
    end
    -- The paint is due once: a steady resource writes no color again.
    local writes, original = 0, frame.powerTextRight.SetTextColor
    frame.powerTextRight.SetTextColor = function(...) writes = writes + 1 return original(...) end
    text.UpdatePower(frame, "UNIT_MAXPOWER", "player")
    frame.powerTextRight.SetTextColor = nil
    assert(writes == 0, "a maximum change repainted the label color")
end
print("menu_text_runtime_slots_smoke " .. flavor .. ": power formats and runtime writers passed")
