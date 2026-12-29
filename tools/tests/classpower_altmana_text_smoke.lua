-- classpower_altmana_text_smoke.lua <root> [flavor]
-- Alternative Mana Power Text on the live painter (ClassPower/MSUF_CP_AltMana.lua)
-- with the real shared text owner (UFText.SetModeText), fonts and widgets:
--   * off by default: no text frame and no text write for a profile without the keys;
--   * it shows Mana while Energy is the primary power, in every offered format;
--   * it rewrites only when the Mana values or its settings change;
--   * restricted Mana values reach only the client formatters and FontString sinks
--     (a secret here raises on comparison, ordering, arithmetic, concatenation,
--     length and calls), and are never kept in the painter's state.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()

local secrets = setmetatable({}, { __mode = "k" })
local function Raise() error("restricted value misuse", 2) end
local SecretMeta = { __eq = Raise, __lt = Raise, __le = Raise, __add = Raise, __sub = Raise, __mul = Raise,
    __div = Raise, __mod = Raise, __pow = Raise, __unm = Raise, __concat = Raise, __len = Raise, __call = Raise }
local function Secret(label)
    local value = setmetatable({ label = label }, SecretMeta)
    secrets[value] = true
    return value
end
local function IsSecret(value) return secrets[value] == true end

local mw = MenuWorld.Open(root, flavor, { open = false, beforeCore = function(world)
    world.env.issecretvalue = IsSecret
    local enum = world.env.Enum
    world.env.Enum = setmetatable({ PowerType = setmetatable({ Mana = 0, Rage = 1, Focus = 2, Energy = 3, ComboPoints = 4 },
        { __index = enum and enum.PowerType }) }, { __index = enum })
    -- Client number formatters: a restricted number becomes an opaque string.
    world.env.AbbreviateNumbers = function(value)
        if IsSecret(value) then return Secret("short") end
        return value >= 1000 and "short:" .. value or tostring(value)
    end
    world.env.BreakUpLargeNumbers = function(value)
        if IsSecret(value) then return Secret("full") end
        return value >= 1000 and "full:" .. value or tostring(value)
    end
end })
local env, core = mw.env, mw.core
local function Check(condition, message) assert(condition, flavor .. ": " .. message) end

local constants = core.Require("MSUF_CP_CONST", "tools/tests/classpower_altmana_text_smoke.lua")
local builders = constants.BuilderRegistry("MSUF_CP_CORE_BUILDERS")
local PT = constants.PT
Check(PT.Mana == 0, "unexpected Mana power type")

local S = { mana = 123456, manaMax = 250000, energy = 70, reads = {}, percentReads = 0 }
local AM = {}
local db = { bars = { showAltMana = true } }
env.MSUF_DB.general = env.MSUF_DB.general or {}
env.MSUF_DB.general.useShortNumbers, env.MSUF_DB.general.hidePercentSymbol = true, nil
local painter = builders.ALT_MANA({
    AM = AM, _cpDB = db, PT = PT, PLAYER_CLASS = "DRUID", GetSpec = function() return 2 end,
    NotSecret = function(value) return not IsSecret(value) end, Ownership = {},
    UnitPowerType = function() return PT.Energy or 3, "ENERGY" end,
    UnitPower = function(_, power)
        S.reads[#S.reads + 1] = power
        if power == PT.Mana then return S.mana end
        return S.energy
    end,
    UnitPowerMax = function(_, power) return power == PT.Mana and S.manaMax or 100 end,
    UnitPowerPercent = function(_, power)
        S.percentReads = S.percentReads + 1
        assert(power == PT.Mana, "percent read a power other than Mana")
        return S.manaPercent
    end,
    Enum = env.Enum, tonumber = tonumber, CreateFrame = env.CreateFrame,
    ResolveClassPowerColor = function() return nil end, ResolveClassPowerBgColor = function() return 0, 0, 0 end,
    GetBarTexture = function() return "Interface\\Buttons\\WHITE8x8" end,
})
Check(painter.NeedsAltManaBar(), "Feral with Energy primary does not need the Mana bar")

local owner = env.CreateFrame("Frame", nil, env.UIParent)
owner:SetSize(240, 40)
painter.AM_Create(owner)
-- The bar's own native sinks are recorded instead of interpreted by the stub.
AM.bar.SetMinMaxValues = function(self, low, high) self.recordedMax = high end
AM.bar.SetValue = function(self, value) self.recordedValue = value end
local function Paint()
    painter.AM_Layout(owner)
    painter.AM_ApplyColor()
    painter.AM_UpdateValue()
end

-- Off by default: an existing profile without the new keys draws no text.
Paint()
Check(AM.textFrame == nil and AM.text == nil and AM._textMode == nil, "a profile without Power Text created a text")

-- On: the bar's Mana, not the primary Energy.
db.bars.altManaTextEnabled = true
Paint()
local fs = AM.text
Check(fs and AM.textFrame:IsShown() and AM.textFrame:GetParent() == AM.container, "enabled text is missing or not inside the bar")
Check(AM.textFrame:GetFrameLevel() > AM.container:GetFrameLevel() + 2, "text is not above the bar border")
local _, fontSize = fs:GetFont()
Check(fontSize == 12, "default text size is not 12")
S.manaPercent = 49.38
Paint()
local percentText = fs:GetText()
Check(percentText == "49%", "PERCENT shows " .. tostring(percentText) .. " instead of the Mana percent")
for _, power in ipairs(S.reads) do Check(power == PT.Mana, "text read a power other than Mana") end

local expect = {
    CURRENT = "short:123456",
    CURMAX = "short:123456 / short:250000",
    CURPERCENT = "short:123456 / 49%",
    CURMAXPERCENT = "short:123456 / short:250000 / 49%",
}
for mode, text in pairs(expect) do
    db.bars.altManaTextMode = mode
    Paint()
    Check(fs:GetText() == text, mode .. " shows " .. tostring(fs:GetText()) .. ", expected " .. text)
end
db.bars.altManaTextMode, db.bars.altManaTextSeparator = "CURMAX", "-"
Paint()
Check(fs:GetText() == "short:123456 - short:250000", "delimiter ignored: " .. tostring(fs:GetText()))
db.bars.altManaTextMode, db.bars.altManaTextSeparator, db.bars.altManaTextHidePercentSymbol = "PERCENT", nil, true
Paint()
Check(fs:GetText() == "49", "hidden % sign still shown: " .. tostring(fs:GetText()))
db.bars.altManaTextHidePercentSymbol = nil
env.MSUF_DB.general.hidePercentSymbol = true
Paint()
Check(fs:GetText() == "49", "unset % sign ignores the global choice")
env.MSUF_DB.general.hidePercentSymbol = nil
env.MSUF_DB.general.useShortNumbers = false
db.bars.altManaTextMode = "CURRENT"
Paint()
Check(fs:GetText() == "full:123456", "number style ignores the global short-number choice")
env.MSUF_DB.general.useShortNumbers = true

-- Placement and size.
db.bars.altManaTextAnchor, db.bars.altManaTextOffsetX, db.bars.altManaTextOffsetY, db.bars.altManaTextSize = "right", 5, -3, 16
Paint()
local point, relative, relativePoint, x, y = fs:GetPoint()
Check(point == "RIGHT" and relative == AM.container and relativePoint == "RIGHT" and x == 3 and y == -3,
    "text placement ignored: " .. tostring(point) .. " " .. tostring(x) .. " " .. tostring(y))
Check(select(2, fs:GetFont()) == 16, "text size ignored")

-- Event updates write only when the Mana values change.
local writes = 0
local setText, setFormatted = fs.SetText, fs.SetFormattedText
fs.SetText = function(self, ...) writes = writes + 1 return setText(self, ...) end
fs.SetFormattedText = function(self, ...) writes = writes + 1 return setFormatted(self, ...) end
painter.AM_UpdateValue()
painter.AM_UpdateValue()
Check(writes == 0, "unchanged Mana rewrote the text " .. writes .. " times")
S.energy = 10
painter.AM_UpdateValue()
Check(writes == 0, "a primary Energy change rewrote the Mana text")
S.mana = 200000
painter.AM_UpdateValue()
Check(writes == 1 and fs:GetText() == "short:200000", "a Mana change did not update the text")

-- Off again: the text hides and is no longer written.
db.bars.altManaTextEnabled = false
Paint()
Check(not AM.textFrame:IsShown() and AM._textMode == nil, "disabled text is still shown")
writes = 0
S.mana = 1000
painter.AM_UpdateValue()
Check(writes == 0, "disabled text was still written")
fs.SetText, fs.SetFormattedText = setText, setFormatted

-- Restricted values: only the client formatters and the FontString see them.
db.bars.altManaTextEnabled, db.bars.altManaTextMode, db.bars.altManaTextAnchor = true, "CURMAXPERCENT", nil
db.bars.altManaTextOffsetX, db.bars.altManaTextOffsetY = nil, nil
Paint()
local sunk = {}
fs.SetFormattedText = function(self, pattern, ...)
    Check(type(pattern) == "string", "a restricted value was used as the format pattern")
    for i = 1, select("#", ...) do sunk[#sunk + 1] = select(i, ...) end
end
fs.SetText = function(self, value) sunk[#sunk + 1] = value end
S.mana, S.manaMax, S.manaPercent = Secret("mana"), Secret("max"), Secret("percent")
for _, mode in ipairs({ "PERCENT", "CURRENT", "CURMAX", "CURPERCENT", "CURMAXPERCENT" }) do
    db.bars.altManaTextMode = mode
    painter.AM_ApplyText()
    sunk = {}
    painter.AM_UpdateValue()
    local secretArgs = 0
    for _, value in ipairs(sunk) do if IsSecret(value) then secretArgs = secretArgs + 1 end end
    Check(secretArgs > 0, mode .. ": restricted Mana did not reach the FontString sink")
    Check(AM._currentValue == nil and AM._maxValue == nil, mode .. ": a restricted value was cached")
    for key, value in pairs(AM) do Check(not IsSecret(value), mode .. ": AM." .. tostring(key) .. " keeps a restricted value") end
    Check(IsSecret(AM.bar.recordedValue) and IsSecret(AM.bar.recordedMax), mode .. ": the bar lost its native value")
end
-- No client percent: a restricted value is never derived in Lua.
local percentReads = S.percentReads
painter = builders.ALT_MANA({
    AM = AM, _cpDB = db, PT = PT, PLAYER_CLASS = "DRUID", GetSpec = function() return 2 end,
    NotSecret = function(value) return not IsSecret(value) end, Ownership = {},
    UnitPowerType = function() return 3, "ENERGY" end,
    UnitPower = function() return S.mana end, UnitPowerMax = function() return S.manaMax end,
    UnitPowerPercent = false, Enum = env.Enum, tonumber = tonumber, CreateFrame = env.CreateFrame,
    ResolveClassPowerColor = function() return nil end, ResolveClassPowerBgColor = function() return 0, 0, 0 end, GetBarTexture = function() return "x" end,
})
db.bars.altManaTextMode = "PERCENT"
painter.AM_ApplyText()
sunk = {}
painter.AM_UpdateValue()
Check(S.percentReads == percentReads, "a disabled client percent was still read")

print("PASS Alternative Mana Power Text live painter: " .. flavor)
