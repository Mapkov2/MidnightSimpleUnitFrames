-- Exercise the shipped painter, including the restricted Forever path and burst coalescing.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local path = "MidnightSimpleUnitFrames/Game/Shared/UnitFrames/MSUF_UF_ThreatText.lua"
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
local Fixture = dofile(root .. "/tools/tests/require_fixture.lua")
Secrets.Install()
local function Run(clamps)
local zero, low, minimum = Secrets.New(), Secrets.New(), Secrets.New()
local created = 0
function CreateFrame(kind)
    if kind == "Frame" then return { RegisterEvent = function() end, SetScript = function() end } end
    assert(kind == "StatusBar" and created == 0, "reuse the lead bar across updates")
    created = created + 1
    local bar = {}
    function bar:Hide() self.hidden = true end
    function bar:SetMinMaxValues(lo, hi) assert(self.hidden and lo == 100 and hi > 1251) end
    function bar:SetValue(value)
        if clamps and (rawequal(value, zero) or rawequal(value, low)) then
            self.value = minimum
        elseif clamps and not issecretvalue(value) and value < 100 then
            self.value = 100
        else
            self.value = value
        end
    end
    function bar:GetValue() return self.value end
    return bar
end
local grouped, pet = true, false
function IsInGroup() return grouped end
function UnitExists(unit)
    if unit == "pet" then return pet end
    return true
end

local tank, scaled, lead, state = true, 100, 354.8, 3
local reads, leads, states, writes = 0, 0, 0, 0
local now, pending = 10, nil
local expectedUnit, expectedMob = "player", "target"
function UnitDetailedThreatSituation(unit, mob)
    assert(unit == expectedUnit and mob == expectedMob)
    reads = reads + 1
    return tank, state, scaled, 107, 12345
end
function UnitThreatPercentageOfLead(unit, mob)
    assert(unit == expectedUnit and mob == expectedMob)
    leads = leads + 1
    return lead
end
function UnitThreatSituation(unit, mob)
    assert(unit == expectedUnit and mob == expectedMob)
    states = states + 1
    return state
end
C_StringUtil = {
    TruncateWhenZero = function(value)
        if rawequal(value, zero) then return "" end
        return value
    end,
    WrapString = function(value, prefix, suffix)
        assert(prefix == nil and suffix == "%")
        return value
    end,
}
function GetTime() return now end
C_Timer = { After = function(delay, callback)
    assert(not pending and delay > 0 and delay <= 0.2)
    pending = callback
end }

local element
local ns = { Client = { SupportsThreatText = true }, UF = {
    RegisterElement = function(name, owner)
        assert(name == "ThreatIndicator")
        element = owner
    end,
    IsBossUnit = function(unit) return unit == "boss1" end,
} }
Fixture.LoadShipped(root, path, ns)
local fs = {}
function fs:SetText(text) self.text, writes = text, writes + 1 end
function fs:SetFormattedText(fmt, value) self:SetText(string.format(fmt, value)) end
function fs:SetTextColor(r, g, b) assert(r and g and b) end
function fs:Show() self.shown = true end
function fs:Hide() self.shown = false end
local status = { threat = { enabled = true, colorCurve = true } }
local frame = { MSUFUnitKey = "target", MSUFSpec = { status = status }, threatIndicatorText = fs }
ns.UFThreatText.CurveColorAt({}, 100)
local update = element.Update
local event = "UNIT_THREAT_LIST_UPDATE"
update(frame, event)
assert(fs.text == "354%" and fs._msufThreatColorStep == 100, "tank lead did not replace 100%")
now = 10.05
for i = 1, 100 do update(frame, event) end
assert(reads == 1 and leads == 1 and writes == 1 and pending)
now = 10.21
pending()
assert(reads == 2 and leads == 2 and writes == 1 and states == 0, "burst must reuse the cached text")
lead = 105.9
update(frame, "IDENTITY")
assert(fs.text == "105%" and writes == 2)
local plate = { _msufThreatSample = {}, _msufThreatPlateValue = 1 }
local sampleWrites = 0
function plate._msufThreatSample:SetText(text) self.text, sampleWrites = text, sampleWrites + 1 end
function plate:SetValue(value) self.value = value end
fs._msufThreatPlate = plate
lead = 1250
update(frame)
assert(fs.text == "1250%", "large leads must not be capped")
assert(plate._msufThreatSample.text == "1000%")
lead = 1251
update(frame)
assert(sampleWrites == 1, "same digit count rewrote the plate")
lead = 0
update(frame)
assert(plate._msufThreatSample.text == "100%")
fs._msufThreatPlate = nil
assert(fs.text == "100%", "solo tank lost scaled fallback")
lead = nil
update(frame)
assert(fs.text == "100%")
tank, scaled, lead = false, 91.8, 355
local previous = leads
update(frame)
assert(fs.text == "91%" and leads == previous, "non-tanks keep scaled pull progress")
tank, scaled = nil, nil
update(frame)
assert(not fs.shown and leads == previous)
tank, scaled = true, 100
expectedMob, frame.MSUFUnitKey = "focus", "focus"
update(frame)
assert(fs.shown and fs.text == "355%")
status.group, expectedUnit, expectedMob, frame.MSUFUnitKey = true, "party2", "target", "party2"
lead = 214
update(frame)
assert(fs.text == "214%")

status.group, expectedUnit, expectedMob, frame.MSUFUnitKey = false, "player", "boss1", "boss1"
local stop = Secrets.Watch(root .. "/" .. path, { strict = true })
tank, scaled, lead, state = Secrets.New("boolean"), Secrets.New(), Secrets.New(), 3
fs._msufThreatPlate = plate
local before = states
update(frame)
assert(rawequal(fs.text, lead) and fs._msufThreatValue == nil and states == before + 1)
assert(fs._msufThreatColorStep == 100)
assert(plate._msufThreatSample.text == "1000%" and rawequal(plate.value, lead))
local restrictedLead = lead
grouped, lead = false, zero
update(frame)
local fallback = scaled
if clamps then fallback = minimum end
assert(rawequal(fs.text, fallback) and rawequal(plate.value, fallback), "solo restricted zero blanked the tank")
if clamps then
    pet = true
    update(frame)
    assert(rawequal(fs.text, minimum), "idle pet blanked the tank")
    grouped, pet, lead = true, false, low
    update(frame)
    assert(rawequal(fs.text, minimum) and rawequal(plate.value, minimum), "low restricted lead in a group")
    grouped, lead = false, restrictedLead
    update(frame)
    assert(rawequal(fs.text, lead), "solo tank lost a valid restricted lead")
end
pet, lead = true, restrictedLead
update(frame)
assert(rawequal(fs.text, lead), "solo tank with a pet lost restricted lead")
pet, lead = Secrets.New("boolean"), zero
update(frame)
assert(rawequal(fs.text, fallback), "unknown pet presence must not be used as a boolean")
pet, lead = false, 214
update(frame)
assert(fs.text == "214%", "a readable lead is valid even while solo")
grouped, lead = true, restrictedLead
state, status.threat.colorCurve = 2, false
update(frame)
assert(rawequal(fs.text, lead))
previous = leads
state = Secrets.New()
update(frame)
assert(rawequal(fs.text, scaled) and leads == previous, "unknown state must keep restricted progress")
state, status.threat.colorCurve = 1, true
update(frame)
assert(rawequal(fs.text, scaled) and leads == previous and fs._msufThreatColorStep == 50)
tank, scaled, state = true, 100, 3
update(frame)
assert(rawequal(fs.text, lead) and fs._msufThreatValue == nil)
lead = 214
update(frame)
assert(fs.text == "214%")
local violations = stop()
assert(#violations == 0, table.concat(violations, "\n"))
assert(created == 1)
end
Run(true)
Run(false)
print("threat_lead_smoke: ok")
