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
local function Load(restricted, support)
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
    for _, file in ipairs({ addon .. "Game/Shared/Initialize.lua", numbers, elements .. "SlotCompile.lua", format }) do
        setfenv(assert(loadfile(file)), env)("MidnightSimpleUnitFrames", ns)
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
