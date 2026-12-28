local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local source = arg[2] or root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_ResourceMarks.lua"
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local checks, calls, combat, known = 0, 0, false, true
local function Check(value, message) checks = checks + 1 assert(value, message) end
local cost = { type = 3, minCost = 40, cost = 60, requiredAuraID = 0, hasRequiredAura = false, costPerSec = 0 }
local costs = { cost }
local info = { spellID = 123, name = "Test spell" }
C_Spell = {
    GetSpellInfo = function(id)
        if type(id) == "number" then assert(id == id and id > 0 and id < 2147483647 and id % 1 == 0, "invalid native spell identifier") end
        if id == 123 or id == "Test spell" then return info end
    end,
    GetSpellPowerCost = function() calls = calls + 1 return costs end,
}
C_SpellBook = { IsSpellInSpellBook = function() return known end }
Enum = { SpellBookSpellBank = { Player = 0 } }
local MSUF = { Client = { IsRetail = true }, CPBuilders = {},
    Secrets = { NotSecret = function(v) return not issecretvalue(v) end },
    Util = { InCombat = function() return combat end },
    Require = function() return function(region) return region end end,
    Optional = function() return nil end }
assert(loadfile(source))("Core", MSUF)
local B = MSUF.CPBuilders
Check(B.ResourceMarkCost ~= nil, "spell-cost source is missing")
local stop = Secrets.Watch(source, { strict = true })
Check(B.ResourceMarkCost(123, 3) == 40, "must use minimum, not optional full cost")
Check(B.ResourceMarkSpellID("|Hspell:123|h[Test spell]|h") == 123, "spell link")
Check(B.ResourceMarkSpellID("Test spell") == 123, "spell name")
for _, invalid in ipairs({ -1, 0, 1.5, math.huge, 0/0, "1e999", "-4" }) do
    Check(B.ResourceMarkSpellID(invalid) == nil, "invalid IDs never reach the native API")
end
Check(B.ResourceMarkCost(123, 0) == nil, "different resource must not borrow energy cost")
known = false
Check(B.ResourceMarkCost(123, 3) == nil, "unlearned spell")
known = true
combat = true
local before = calls
Check(B.ResourceMarkCost(123, 3) == nil and calls == before, "combat must not read costs")
combat = false
cost.minCost = 0
Check(B.ResourceMarkCost(123, 3) == 0, "free spell is a zero threshold")
cost.minCost = 40
cost.requiredAuraID = 55
Check(B.ResourceMarkCost(123, 3) == nil, "inactive form cost")
cost.hasRequiredAura = true
Check(B.ResourceMarkCost(123, 3) == 40, "active form cost")
cost.requiredAuraID, cost.hasRequiredAura = 0, false
cost.costPerSec = 5
Check(B.ResourceMarkCost(123, 3) == nil, "ongoing drain is not an upfront cost")
cost.costPerSec = 0
costs[2] = cost
Check(B.ResourceMarkCost(123, 3) == nil, "ambiguous duplicate power costs")
costs[2] = nil
local originalCost = C_Spell.GetSpellPowerCost
C_Spell.GetOverrideSpell = function() return 456 end
C_Spell.GetSpellPowerCost = function(id)
    if id == 456 then return {{ type = 3, minCost = 30 }} end
    return originalCost(id)
end
Check(B.ResourceMarkCost(123, 3) == 30, "current talent override cost")
C_Spell.GetOverrideSpell = function() return Secrets.New("number") end
Check(B.ResourceMarkCost(123, 3) == nil, "restricted override ID")
C_Spell.GetOverrideSpell = function(id) return id end
C_Spell.GetSpellPowerCost = originalCost
for _, key in ipairs({ "type", "minCost", "requiredAuraID", "hasRequiredAura", "costPerSec" }) do
    local old = cost[key]
    cost[key] = Secrets.New(key == "hasRequiredAura" and "boolean" or "number")
    Check(B.ResourceMarkCost(123, 3) == nil, "restricted field " .. key)
    cost[key] = old
end
local oldCosts = costs
costs = Secrets.New("table")
Check(B.ResourceMarkCost(123, 3) == nil, "restricted result table")
costs = oldCosts
known = Secrets.New("boolean")
Check(B.ResourceMarkCost(123, 3) == nil, "restricted known-spell result")
known = true
local violations = stop()
Check(#violations == 0, "secret access: " .. table.concat(violations, "\n"))
MSUF.Client.IsRetail = false
Check(not B.ResourceMarkCostSupported() and B.ResourceMarkCost(123, 3) == nil, "unaudited clients remain unsupported")
MSUF.Client.IsRetail = true

-- Exercise the actual mark painter and event lifetime, not just the reader.
local function Region()
    local r = { points = {}, registered = {}, shown = true }
    function r:SetAllPoints() end
    function r:EnableMouse() end
    function r:SetFrameLevel() end
    function r:GetFrameLevel() return 1 end
    function r:GetWidth() return 200 end
    function r:GetHeight() return 20 end
    function r:GetOrientation() return "HORIZONTAL" end
    function r:GetReverseFill() return false end
    function r:SetWidth(v) self.width = v end
    function r:SetHeight(v) self.height = v end
    function r:ClearAllPoints() self.points = {} end
    function r:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function r:SetColorTexture() end
    function r:SetShown(v) self.shown = v end
    function r:Hide() self.shown = false end
    function r:GetStatusBarColor() return 1, 1, 1, 1 end
    function r:SetStatusBarColor(red, green, blue, alpha)
        self.writes, self.red, self.alpha = (self.writes or 0) + 1, red, alpha
        if self.onColor then self.onColor(self, red, green, blue, alpha) end
    end
    function r:HookScript() end
    function r:SetScript(_, fn) self.event = fn end
    function r:RegisterEvent(e) self.registered[e] = true end
    function r:RegisterUnitEvent(e) self.registered[e] = true end
    function r:UnregisterEvent(e) self.registered[e] = nil end
    function r:UnregisterAllEvents() self.registered = {} end
    function r:CreateTexture() return Region() end
    return r
end
local created = {}
function CreateFrame() local r = Region() created[#created+1] = r return r end
function InCombatLockdown() return combat end
function hooksecurefunc(region, method, fn) assert(method == "SetStatusBarColor") region.onColor = fn end
function wipe(t) for k in pairs(t) do t[k] = nil end end
local bar, events = Region(), Region()
local rule = { target = "PLAYER", mode = "SPELL", spellID = 123, mark = true }
local power, token, amount, restricted = 3, "ENERGY", 30, nil
local maxima, reads = { [0] = 100, [3] = 100 }, 0
local function Maximum(unit, id)
    assert(unit == "player")
    reads = reads + 1
    return maxima[id]
end
local E = { CP = {}, AM = {}, db = { bars = { resourceMarks = { rule } } }, events = events,
    NotSecret = MSUF.Secrets.NotSecret, GetPlayerFrame = function() return { targetPowerBar = bar } end,
    UnitPowerType = function() return power, token end, UnitPowerMax = Maximum,
    UnitPowerPercent = function() if restricted ~= nil then return restricted end return amount / 100 end,
    UnitPower = function() return amount end, SupportsEvent = function() return true end }
local marks = B.ResourceMarks(E)
E.RequestRefresh = marks.Refresh
marks.Refresh()
local mark = created[1].marks[1]
Check(mark.shown and mark.points[1][4] == 80, "40/100 must mark 80 pixels on a 200 pixel bar")
Check(events.registered.SPELLS_CHANGED and events.registered.PLAYER_REGEN_ENABLED, "spell and combat-end refresh")
cost.minCost = 25
events.event(events, "SPELLS_CHANGED")
Check(mark.points[1][4] == 50, "changed spell cost must move the mark")
combat = true
before = calls
cost.minCost = 55
events.event(events, "SPELLS_CHANGED")
Check(mark.points[1][4] == 50 and calls == before, "combat keeps the out-of-combat snapshot")
combat = false
events.event(events, "PLAYER_REGEN_ENABLED")
Check(math.abs(mark.points[1][4] - 110) < .0001, "combat end refreshes the snapshot")
known = false
events.event(events, "SPELLS_CHANGED")
Check(not mark.shown and events.registered.SPELLS_CHANGED, "unavailable marks hide but retain recovery event")
known = true
events.event(events, "SPELLS_CHANGED")
Check(mark.shown, "learning the spell restores its mark")
rule.mode, rule.value = "ABSOLUTE", 30
marks.Refresh()
Check(mark.points[1][4] == 60 and not events.registered.SPELLS_CHANGED, "legacy absolute mark remains independent")

-- A lone absolute mark must recover through its own maximum subscription.
local function MaxEvent(kind)
    if events.registered.UNIT_MAXPOWER then events.event(events, "UNIT_MAXPOWER", "player", kind) end
end
power, token, rule.value, maxima[0] = 0, "MANA", 150, 200
marks.Refresh()
Check(mark.shown and mark.points[1][4] == 150, "initial Mana mark")
maxima[0] = 100
MaxEvent("MANA")
Check(not mark.shown and not events.registered.UNIT_POWER_FREQUENT, "out-of-range mark must hide without value updates")
maxima[0] = 200
MaxEvent("MANA")
Check(mark.shown and mark.points[1][4] == 150, "last absolute Player mark did not return on a maximum increase")

power, token = 3, "ENERGY"
local alt = { target = "ALTMANA", mode = "ABSOLUTE", value = 250 }
E.AM.visible, E.AM.bar = true, Region()
E.db.bars.resourceMarks = { rule, { target = "PLAYER", mode = "ABSOLUTE", value = 120 }, alt }
marks.Refresh()
reads = 0
MaxEvent("RAGE")
Check(reads == 0, "unrelated maximum polled a waiting mark")
stop = Secrets.Watch(source, { strict = true })
MaxEvent(Secrets.New("string"))
events.event(events, "UNIT_MAXPOWER", Secrets.New("string"), "ENERGY")
Check(reads == 0, "restricted event payload polled a waiting mark")
maxima[3] = Secrets.New("number")
MaxEvent("ENERGY")
violations = stop()
Check(#violations == 0, "restricted maximum: " .. table.concat(violations, "\n"))
Check(reads == 1 and not mark.shown and #created == 1, "restricted maximum rebuilt waiting marks")
maxima[3], reads = 120, 0
MaxEvent("ENERGY")
Check(mark.shown and mark.points[1][4] == 200 and reads == 2, "lowest Energy threshold or maximum reuse failed")
maxima[0] = 500
MaxEvent("MANA")
Check(created[2].marks[1].shown and created[2].marks[1].points[1][4] == 100, "alternative Mana lost its subscription")

-- A tokenless event can restore Energy even when the simultaneous Mana read is restricted.
maxima[0], maxima[3] = 100, 100
marks.Refresh()
maxima[0], maxima[3], reads = Secrets.New("number"), 120, 0
stop = Secrets.Watch(source, { strict = true })
MaxEvent(nil)
violations = stop()
Check(#violations == 0, "restricted Mana during Energy recovery: " .. table.concat(violations, "\n"))
Check(reads == 2 and mark.shown and mark.points[1][4] == 200 and not created[2].marks[1].shown, "mixed maximum recovery")
maxima[3] = 100
MaxEvent("ENERGY")
maxima[0], maxima[3], reads = 500, Secrets.New("number"), 0
stop = Secrets.Watch(source, { strict = true })
MaxEvent(nil)
violations = stop()
Check(#violations == 0, "restricted Energy during Mana recovery: " .. table.concat(violations, "\n"))
Check(reads == 2 and not mark.shown and created[2].marks[1].shown and created[2].marks[1].points[1][4] == 100,
    "Mana did not recover after restriction")
maxima[3] = 120

E.AM.visible, E.db.bars.resourceMarks = false, { rule }
marks.Refresh()
combat, maxima[3], reads = true, 200, 0
MaxEvent("ENERGY")
Check(not mark.shown and marks.IsPending() and events.registered.PLAYER_REGEN_ENABLED and reads == 0, "waiting mark rebuilt in combat")
combat = false
events.event(events, "PLAYER_REGEN_ENABLED")
Check(mark.shown and mark.points[1][4] == 150 and not marks.IsPending(), "pending Energy mark was lost")
maxima[3] = 100
MaxEvent("ENERGY")
rule.enabled = false
marks.Refresh()
Check(not mark.shown and next(events.registered) == nil, "disabled waiting mark kept a subscription")
rule.enabled, maxima[0] = true, 100
rule.value = 30

-- The owner can replace the threshold colour even when the resource stays in the same band.
do
    rule.threshold, rule.color = true, { .2, 1, 1 }
    for _, target in ipairs({ "PLAYER", "ALTMANA" }) do
        rule.target, amount = target, 30
        E.AM = { visible = true, bar = bar }
        local function Sample(value)
            amount = value
            events.event(events, "UNIT_POWER_FREQUENT", "player", target == "PLAYER" and "ENERGY" or "MANA")
        end
        marks.Refresh()
        local writes = bar.writes
        Check(bar.red == .2, target .. " threshold not applied")
        for value = 31, 40 do Sample(value) end
        Check(bar.writes == writes, target .. " repainted an unchanged threshold")
        Sample(29)
        Check(bar.red == 1 and bar.writes == writes + 1, "base colour not restored")
        Sample(30)
        Check(bar.red == .2 and bar.writes == writes + 2, "boundary change lost")
        bar:SetStatusBarColor(1, 1, 1, .6)
        Check(bar.red == .2 and bar.alpha == .6, "external colour or alpha change lost")
        marks.Disable()
        Check(bar.red == 1, "disable retained threshold colour")
    end
    rule.target, rule.threshold, E.AM = "PLAYER", nil, {}
end

-- The client curve and the public step lookup share the same ordered boundaries.
do
    local oldCurve, oldColor, oldEnum = C_CurveUtil, CreateColor, Enum
    local function Color(r, g, b)
        return { GetRGB = function() return r, g, b end, SetRGBA = function(_, x, y, z) r, g, b = x, y, z end }
    end
    CreateColor, Enum = Color, { LuaCurveType = { Step = 1 } }
    local points, opaque = {}, Secrets.New("number")
    local curve = {}
    function curve:SetType(kind) Check(kind == 1, "wrong threshold curve type") end
    function curve:ClearPoints() wipe(points) end
    function curve:AddPoint(fraction, color) points[fraction] = color end
    function curve:Evaluate(sample)
        Check(rawequal(sample, opaque), "expected a protected sample")
        return Color(opaque, opaque, opaque)
    end
    C_CurveUtil = { CreateColorCurve = function() return curve end }
    MSUF.Client.SecretCaps = true
    local function Rule(value, direction, red)
        return { target = "PLAYER", mode = "PERCENT", value = value, threshold = true, direction = direction, color = { red, 1, 1 } }
    end
    E.db.bars.resourceMarks = { Rule(70, "ABOVE", .7), Rule(35, "BELOW", .1), Rule(70, "ABOVE", .8), Rule(95, "ABOVE", .9) }
    marks.Refresh()
    local function Sample(value)
        amount = value
        events.event(events, "UNIT_POWER_FREQUENT", "player", "ENERGY")
    end
    for _, value in ipairs({ 0, 34, 35, 69, 70, 71, 95, 100, 34, 99, 36, 76 }) do
        Sample(value)
        local expected = value < 35 and .1 or value < 70 and 1 or value < 95 and .8 or .9
        Check(bar.red == expected, "wrong threshold at " .. value)
    end
    Check(points[.35]:GetRGB() == 1 and points[.70]:GetRGB() == .8, "curve and public rule priority disagree")
    local finish = Secrets.Watch(source, { strict = true })
    restricted = opaque
    Sample(76)
    restricted = nil
    Check(rawequal(bar.red, opaque), "restricted colour lost on the way to the bar")
    Sample(76)
    Check(bar.red == .8, "plain colour did not resume after a protected sample")
    Check(#finish() == 0, "protected threshold sample was inspected")
    marks.Disable()
    C_CurveUtil, CreateColor, Enum = oldCurve, oldColor, oldEnum
    MSUF.Client.SecretCaps = nil
end

-- A form change in combat brings back the current marks only: a slot whose mark
-- was deleted, or belongs to another form's power, stays hidden.
local function Percent(resource, value) return { target = "PLAYER", mode = "PERCENT", resource = resource, value = value, mark = true } end
local function Shift(nextPower, nextToken) power, token = nextPower, nextToken marks.PowerChanged() end
local rules = { Percent("ALL", 25), Percent("ALL", 75) }
E.db.bars.resourceMarks = rules
marks.Refresh()
local second = created[1].marks[2]
Check(mark.shown and second.shown, "two marks")
table.remove(rules)
marks.Refresh()
combat = true
Shift(0, "MANA")
Check(not mark.shown and not second.shown, "another power hides the marks")
Shift(3, "ENERGY")
Check(mark.shown and not second.shown, "a deleted mark returned after a form change in combat")
combat = false
E.db.bars.resourceMarks = { Percent("ENERGY", 50), Percent("MANA", 25), Percent("MANA", 75) }
power, token = 0, "MANA"
marks.Refresh()
Check(mark.shown and second.shown, "both Mana marks")
power, token = 3, "ENERGY"
marks.Refresh()
combat = true
Shift(0, "MANA")
Shift(3, "ENERGY")
Check(mark.shown and mark.points[1][4] == 100 and not second.shown, "a Mana mark was drawn on the Energy bar")
combat = false
marks.Disable()
Check(not mark.shown and next(events.registered) == nil, "disable releases events and overlays")
E.CP = { visible = true, isAuraPower = false, powerType = 3, powerToken = "ENERGY", bars = { bar }, container = bar }
E.db.bars.showClassPower = false
E.db.bars.resourceMarks = { { target = "CLASS", mode = "PERCENT", value = 50, mark = true } }
marks.Refresh()
Check(not created[1].marks[1].shown, "class resource mark remained visible after the Player class resource row was disabled")
print("resource_mark_spell_cost_smoke: " .. checks .. " checks passed")
