-- Use the shipped slot compiler. A PTR client rejects raw abbreviation data,
-- including on public preview values, before it can return a fallback string.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local addon = root .. "/MidnightSimpleUnitFrames/"
local numbers = addon .. "Runtime/MSUF_NumberFormat.lua"
local elements = addon .. "UnitFrames/Engine/Elements/MSUF_UF_Text_"
local format = elements .. "Format.lua"
local samples = { [123] = "123", [123456] = "123K", [12345678] = "12.3M", [1234567890] = "1.23B",
    [9999] = "9999", [12345] = "12.3K", [1234567] = "1.23M", [123456789] = "123M" }
local function Load(restricted, support, runtime)
    local log = { created = 0, raw = 0, compact = 0 }
    local function Default(value, options)
        if options then
            log.raw = log.raw + 1
            assert(not restricted, "restricted breakpointData reached the native abbreviator")
            if support == "ignored" then return "12K" end
            return samples[value]
        end
        if issecretvalue(value) then return Secrets.New("string") end
        return "game:" .. value
    end
    local util = {}
    if support ~= "absent" then
        function util.CreateAbbreviatedNumberFormatter()
            assert(restricted, "legacy formatter changed")
            log.created = log.created + 1
            local obj = {}
            function obj:SetBreakpoints(points)
                assert(not self.ready and #points == 11)
                local previous = math.huge
                for _, point in ipairs(points) do
                    assert(point.breakpoint < previous and point.breakpoint >= 10000)
                    assert(point.significandDivisor * point.fractionDivisor ==
                        ({ K = 1e3, M = 1e6, B = 1e9, T = 1e12 })[point.abbreviation])
                    assert(point.abbreviationIsGlobal == false)
                    previous = point.breakpoint
                end
                self.ready = true
            end
            function obj:FormatNumber(value)
                assert(self.ready)
                log.compact = log.compact + 1
                if issecretvalue(value) then return Secrets.New("string") end
                if support == "ignored" and value == 1234567 then return "1M" end
                if support == "comma" then return (samples[value]:gsub("%.", ",")) end
                return samples[value] or tostring(value)
            end
            return obj
        end
    end
    local env = setmetatable({ C_StringUtil = util, AbbreviateNumbers = Default, AbbreviateLargeNumbers = Default,
        BreakUpLargeNumbers = function(value) return "long:" .. value end,
        MSUF_DB = { general = { numberAbbrevStyle = "COMPACT" } } }, { __index = _G })
    env._G = env
    env.WOW_PROJECT_MAINLINE = {}
    env.WOW_PROJECT_ID = env.WOW_PROJECT_MAINLINE
    function env.GetBuildInfo()
        if restricted then return "12.2.0", "71509", "", 120200 end
        return "12.1.7", "71423", "", 120107
    end
    local ns = { ExportPublic = function() end,
        UFText = { tonumber = tonumber, format = string.format, floor = math.floor, max = math.max } }
    if runtime then runtime(ns, env) end
    for _, file in ipairs({ addon .. "Game/Shared/Initialize.lua", numbers, elements .. "SlotCompile.lua", format }) do
        setfenv(assert(loadfile(file)), env)("MidnightSimpleUnitFrames", ns)
    end
    if runtime then
        for _, name in ipairs({ "Drain", "Name", "Runtime" }) do
            setfenv(assert(loadfile(elements .. name .. ".lua")), env)("MidnightSimpleUnitFrames", ns)
        end
    end
    return ns.NumberFormat, ns.UFText, log, env.MSUF_DB.general, env
end

local nf, text, log, settings = Load(true)
assert(nf.Refresh("GAME") == "GAME" and log.created == 0 and log.raw == 0)
local fs = {}
function fs:SetText(value) self.value = value end
function fs:SetFormattedText(pattern, ...)
    for index = 1, select("#", ...) do
        local value = select(index, ...)
        if issecretvalue(value) then self.value = value return end
    end
    self.value = string.format(pattern, ...)
end
local slots = {}
for i, mode in ipairs({ "CURRENT", "MAX", "CURPERCENT", "PERCENTCUR", "CURMAXPERCENT", "CURMAX" }) do
    text.AddTextSlot(slots, i, fs, mode, " / ", true, false, 1)
end
local function Paint(i, value, maximum)
    local slot = slots[i]
    slot.secretWriter(slot, value, maximum, 50, true, nil)
    return fs.value
end
assert(Paint(1, 12345) == "game:12345")
assert(nf.Refresh() == "COMPACT" and nf.IsCompactSupported())
assert(nf.FormatWith(12345, "GAME") == "game:12345" and nf.GetStyle() == "COMPACT")
for value, expected in pairs(samples) do
    assert(nf.FormatWith(value, "COMPACT") == expected)
    assert(text.FormatValue(value, true, true, "GROUP") == expected)
    assert(Paint(1, value) == expected)
end
assert(text.FormatValue(12345, false, true) == "long:12345")
assert(Paint(3, 12345) == "12.3K / 50.0%")
assert(Paint(4, 12345) == "50.0% / 12.3K")
assert(Paint(5, 12345, 1234567) == "12.3K / 1.23M / 50.0%")
local secret = Secrets.New("number")
local stop = Secrets.Watch({ numbers, format }, { strict = true })
for i = 1, #slots do Paint(i, secret, secret) end
assert(issecretvalue(text.FormatValue(secret, true, true, "GROUP")))
local violations = stop()
assert(#violations == 0, table.concat(violations, "\n"))
assert(nf.Refresh("GAME") == "GAME" and Paint(1, 12345) == "game:12345")
assert(nf.Refresh() == "COMPACT" and Paint(1, 12345) == "12.3K")
assert(log.created == 1 and log.raw == 0 and settings.numberAbbrevStyle == "COMPACT")
for _, support in ipairs({ "absent", "ignored" }) do
    local fallback, _, calls, saved = Load(true, support)
    assert(not fallback.IsCompactSupported() and fallback.Refresh() == "GAME")
    assert(fallback.FormatWith(12345, "COMPACT") == "game:12345")
    assert(saved.numberAbbrevStyle == "COMPACT" and calls.raw == 0 and calls.created <= 1)
end
local comma = Load(true, "comma")
assert(comma.Refresh() == "COMPACT" and comma.FormatWith(12345, "COMPACT") == "12,3K")
-- A slot built while the profile already uses Compact must follow live
-- switches just as a slot compiled before profile load does.
text.AddTextSlot(slots, 7, fs, "CURMAX", " / ", true, false, 1)
assert(nf.Refresh("GAME") == "GAME" and Paint(7, 12345, 1234567) == "game:12345 / game:1234567")
assert(nf.Refresh() == "COMPACT" and Paint(7, 12345, 1234567) == "12.3K / 1.23M")
local legacy, _, calls = Load(false)
assert(legacy.Refresh() == "COMPACT" and legacy.FormatWith(12345, "COMPACT") == "12.3K")
assert(calls.raw > 0 and calls.created == 0)

-- Count the runtime's secret predicates, excluding native formatter and
-- FontString stand-ins. Reuse classifications only within one delivery.
local function CheckRuntime()
    local checks, writes, reads, percentage = 0, 0, 0, 50
    local function Percent() reads = reads + 1 return percentage end
    local registered = {}
    local function Bind(ns, env)
        env.issecretvalue = function(value) checks = checks + 1 return Secrets.IsSecret(value) end
        ns.UF = { RegisterElement = function(name, element) registered[name] = element end }
        ns.Apply = { Text = function(region, value) region:SetText(value) end }
        ns.UFText.UnitHealthPercent, ns.UFText.UnitPowerPercent, ns.UFText.SCALE_100 = Percent, Percent, 1
        ns.UFText.SetPowerTextColor = function() end
    end
    local provider, t, calls = Load(true, nil, Bind)
    assert(provider.Refresh("COMPACT") == "COMPACT")
    local region = { IsShown = function() return true end }
    function region:SetText(value) self.value = value writes = writes + 1 end
    function region:SetFormattedText(pattern, ...)
        writes = writes + 1
        fs.SetFormattedText(self, pattern, ...)
    end
    local function Compile(group, mode)
        local frame = { MSUFUnitKey = group and "raid2" or "target", hpTextCenter = region, powerTextCenter = region }
        local rt = t.CompileTextRuntime(frame, { scope = group and "group" or "unit" }, {
            healthCenter = mode, powerCenter = mode, healthShortNumbers = true, shortNumbers = true,
            healthDelimiter = " / ", powerDelimiter = " / ", directLayout = true })
        return frame, rt
    end
    local function Check(limit, label)
        assert(checks <= limit, label .. " secret checks: " .. checks .. " > " .. limit)
        checks = 0
    end
    local watched = { numbers, format, elements .. "Runtime.lua" }
    -- The immediate group decimal route must consume exactly the current
    -- sample, including a ready nil. Native formatting owns half-step rounding.
    do
        local frame = { MSUFUnitKey = "raid2", hpTextCenter = region }
        local spec = { scope = "group" }
        local rt = t.CompileTextRuntime(frame, spec, {
            healthCenter = "PERCENT", healthPercentDecimals = 1, directLayout = true })
        local element = registered.HealthText
        local update = element.SelectEventUpdate(frame, spec, "UNIT_HEALTH", element.Update)
        assert(update == element.UpdateGroupPercentDecimal)
        local function Fire(pct, maximum)
            rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = pct, true
            update(frame, "UNIT_HEALTH", frame.MSUFUnitKey, nil, maximum)
            assert(not rt._dispatchHealthPercentReady and not Secrets.IsSecret(rt._dispatchHealthPercent)
                and rt._dispatchHealthPercent == nil, "decimal percent sample survived the event")
        end
        local stop = Secrets.Watch(watched, { strict = true })
        reads = 0
        Fire(secret, secret)
        assert(Secrets.IsSecret(region.value) and Secrets.IsSecret(frame._msufTextHealthMax))
        Fire(50.05)
        assert(region.value == string.format("%.1f%%", 50.05))
        Fire(nil)
        assert(region.value == "0.0%" and reads == 0)
        percentage = 31.25
        update(frame, "UNIT_HEALTH", "raid2")
        assert(reads == 1 and region.value == string.format("%.1f%%", percentage), "stale percent without a sample")
        frame.MSUFUnitKey = "raid3"
        Fire(secret, 4000)
        assert(frame._msufTextHealthMaxUnit == "raid3" and frame._msufTextHealthMax == 4000)
        local failures = stop()
        assert(#failures == 0, table.concat(failures, "\n"))

        local vm = 0
        local function Count()
            local source = debug.getinfo(2, "S").source
            if source:find("/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/", 1, true) then vm = vm + 1 end
        end
        for _, value in ipairs({ secret, 49.95 }) do
            local before = writes
            vm, checks, reads = 0, 0, 0
            debug.sethook(Count, "", 1)
            Fire(value)
            debug.sethook()
            assert(writes == before + 1 and reads == 0, "missing decimal write or redundant native read")
            print("group decimal percent", vm, "instructions", checks, "predicates")
            assert(vm > 0 and vm <= (Secrets.IsSecret(value) and 80 or 95), "group decimal percent budget")
            Check(1, "warm group decimal percent")

            -- Without a handoff, read the current unit instead of replaying the sample.
            vm, percentage = 0, value
            debug.sethook(Count, "", 1)
            update(frame, "UNIT_HEALTH", "raid3")
            debug.sethook()
            assert(writes == before + 2 and reads == 1, "decimal fallback needs one read and one write")
            assert(vm > 0 and vm <= (Secrets.IsSecret(value) and 199 or 230), "group decimal fallback budget")
            Check(4, "group decimal fallback")
        end
        stop = Secrets.Watch(watched, { strict = true })
        local maximum = element.SelectEventUpdate(frame, spec, "UNIT_MAXHEALTH", element.Update)
        local function MaxHealth()
            rt._dispatchHealthPercent, rt._dispatchHealthPercentReady = 50, true
            maximum(frame, "UNIT_MAXHEALTH", frame.MSUFUnitKey)
            assert(region.value == "50.0%", "stale percent after a direct decimal write")
        end
        MaxHealth()
        Fire(75, 1000)
        assert(region.value == "75.0%")
        MaxHealth()
        percentage = 75
        update(frame, "UNIT_HEALTH", frame.MSUFUnitKey)
        assert(region.value == "75.0%")
        MaxHealth()
        failures = stop()
        assert(#failures == 0, table.concat(failures, "\n"))
    end
    for _, group in ipairs({ true, false }) do
        local frame, rt = Compile(group, "PERCENT")
        local stopWatch = Secrets.Watch(watched, { strict = true })
        checks = 0
        rt.healthHotFromPercent(frame, "UNIT_HEALTH", frame.MSUFUnitKey, secret)
        Check(1, "percent HP")
        assert(Secrets.IsSecret(region.value))
        rt.powerHotFromPercent(frame, "UNIT_POWER_UPDATE", frame.MSUFUnitKey, secret)
        Check(1, "percent power")
        local errors = stopWatch()
        assert(#errors == 0, table.concat(errors, "\n"))
        if group then
            local spec = { scope = "group" }
            for _, hp in ipairs({ true, false }) do
                local element = hp and registered.HealthText or registered.PowerText
                local event = hp and "UNIT_HEALTH" or "UNIT_POWER_UPDATE"
                local update = element.SelectEventUpdate(frame, spec, event, element.Update)
                stopWatch = Secrets.Watch(watched, { strict = true })
                checks = 0
                update(frame, event, frame.MSUFUnitKey, secret)
                errors = stopWatch()
                assert(#errors == 0, table.concat(errors, "\n"))
                Check(2, "group event percent")
                assert(Secrets.IsSecret(region.value))
            end
        end
        local before = writes
        for _, p in ipairs({ 49.6, 49.9, 50 }) do rt.healthHotFromPercent(frame, "UNIT_HEALTH", frame.MSUFUnitKey, p) end
        assert(region.value == "50%" and writes == before + 2, "percent display or dedupe changed")
        -- A protected paint must invalidate the last public result, even if
        -- the next readable value rounds to the same text as before.
        before = writes
        local paint = rt.healthHotFromPercent
        local unit = frame.MSUFUnitKey
        paint(frame, "UNIT_HEALTH", unit, secret)
        paint(frame, "UNIT_HEALTH", unit, secret)
        assert(writes == before + 2 and Secrets.IsSecret(region.value))
        paint(frame, "UNIT_HEALTH", unit, 50)
        paint(frame, "UNIT_HEALTH", unit, 50)
        assert(writes == before + 3 and region.value == "50%", "public percent was stale after a secret")
        percentage = 75
        t.UpdateHealth(frame, "UNIT_CONNECTION", unit)
        assert(region.value == "75%")
        paint(frame, "UNIT_HEALTH", unit, 50)
        assert(region.value == "50%", "fallback writer left a stale percent key")
        frame, rt = Compile(group, "CURPERCENT")
        for _, hp in ipairs({ true, false }) do
            local paint = hp and rt.healthHot or rt.powerHot
            local event = hp and "UNIT_HEALTH" or "UNIT_POWER_UPDATE"
            percentage, reads, checks = secret, 0, 0
            stopWatch = Secrets.Watch(watched, { strict = true })
            paint(frame, event, frame.MSUFUnitKey, secret, secret)
            errors = stopWatch()
            assert(#errors == 0, table.concat(errors, "\n"))
            assert(reads == 1 and Secrets.IsSecret(region.value))
            if group then Check(hp and 4 or 5, "group value and percent")
            else Check(hp and 4 or 7, "unit value and percent") end
            percentage, reads, checks = 50, 0, 0
            paint(frame, event, frame.MSUFUnitKey, 12345, 24690)
            assert(region.value == "12.3K / 50%" and reads == 0)
            if group then Check(2, "public group pair") end
            local key = hp and "_dispatchHealthPercent" or "_dispatchPowerPercent"
            rt[key], rt[key .. "Ready"] = secret, true
            stopWatch = Secrets.Watch(watched, { strict = true })
            paint(frame, event, frame.MSUFUnitKey, 12345, nil)
            errors = stopWatch()
            assert(#errors == 0, table.concat(errors, "\n"))
            assert(reads == 0 and Secrets.IsSecret(region.value) and not rt[key .. "Ready"])
            paint(frame, event, frame.MSUFUnitKey, 12345, 24690)
            assert(region.value == "12.3K / 50%", "protected percent poisoned the following public write")
        end
    end
    assert(calls.created == 1 and calls.raw == 0)
end
CheckRuntime()

-- Drive the actual Misc control and its preview, not just the provider.
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local _, _, menuCalls, _, client = Load(true)
local mw = MW.Open(root, "Mainline", { page = "uf_player", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        MW.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetBuildInfo = client.GetBuildInfo
        env.AbbreviateNumbers, env.AbbreviateLargeNumbers = client.AbbreviateNumbers, client.AbbreviateLargeNumbers
        env.C_StringUtil = setmetatable(client.C_StringUtil, { __index = env.C_StringUtil })
    end })
local M = mw.M
local function Settle()
    mw:RunTimers(20000)
    M.Theme.StopAllMenuAnimations()
end
mw:Select("opt_misc")
Settle()
for _, section in pairs(M.cache.opt_misc.sections) do M.Widgets.EnsureSectionContent(section) end
Settle()
local control
for _, frame in ipairs(mw.world.widgets.frames) do
    local action = frame._msuf2CommandAction
    if action and action.settingKey == "general.numberAbbrevStyle" then control = frame end
end
assert(control and control:IsEnabled(), "missing or disabled number setting")
local action = control._msuf2CommandAction
for _, style in ipairs({ "COMPACT", "GAME", "COMPACT" }) do
    local before = menuCalls.compact
    action.set(style)
    Settle()
    assert(action.get() == style and mw.env.MSUF_DB.general.numberAbbrevStyle == style)
    if style == "COMPACT" then assert(menuCalls.compact >= before + 6, "preview missing") end
    local expected = style == "GAME" and "game:12345" or "12.3K"
    assert(mw.core.UFText.FormatValue(12345, true, true, "GROUP") == expected)
    assert(mw.core.NumberFormat.FormatWith(12345, style) == expected)
    assert(menuCalls.created == 1 and menuCalls.raw == 0)
end
print("PASS compact numbers: PTR, legacy, fallback, menu, previews, restricted values and compiled slots")
