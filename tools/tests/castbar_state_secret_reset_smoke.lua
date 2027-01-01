-- castbar_state_secret_reset_smoke.lua <root> <client>
-- A cast state and the castbar frames hold secret values in restricted content: spell name, text, icon, spell ID, cast
-- GUID, times, the target. Resetting them with `if value ~= nil then value = nil end` raises in the 12.x client, and
-- the other castbar smokes stay green with it because Lua 5.1 compares a stub with nil silently. Here every executed
-- line of the castbar files is read while casts, channels, empowers and interrupts run with secret data. The plain
-- fields of the cast state keep their slot: a nil written to a missing field can rebuild the whole table.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local World = dofile(root .. "/tools/tests/castbar_secret_world.lua")
local w = World.New(root, { flavor = flavor, playerClass = "EVOKER" })
local public = w.core.Public
public.EnsureDB(true)
local general = w.env.MSUF_DB.general
general.castbarPlayerShowTargetName, general.castbarTargetShowTargetName = true, true
general.showBossCastTargetName, general.castbarShowPushback = true, true
public.Castbars_OnSettingsChanged()
w:Advance(0.5)

local castBarID = 10
local function Send(event, unit, interrupted) w:Broadcast(event, w:Payload(event, unit, castBarID, interrupted)) end
local function Play(unit)
  castBarID = castBarID + 1
  w:StartCast(unit, "Shadow Bolt", 0.5, castBarID)
  Send("UNIT_SPELLCAST_START", unit)
  w:Advance(0.1)
  Send("UNIT_SPELLCAST_DELAYED", unit)
  Send("UNIT_SPELLCAST_NOT_INTERRUPTIBLE", unit)
  w:Advance(0.45)
  w.casting[unit] = nil
  Send("UNIT_SPELLCAST_STOP", unit)
  Send("UNIT_SPELLCAST_SUCCEEDED", unit)
  w:Advance(0.3)

  castBarID = castBarID + 1
  w:StartCast(unit, "Fireball", 2, castBarID)
  Send("UNIT_SPELLCAST_START", unit)
  w:Advance(0.2)
  w.casting[unit] = nil
  Send("UNIT_SPELLCAST_INTERRUPTED", unit, true)
  Send("UNIT_SPELLCAST_STOP", unit)
  w:Advance(0.4)

  castBarID = castBarID + 1
  w:StartChannel(unit, "Mind Flay", 0.5, castBarID)
  Send("UNIT_SPELLCAST_CHANNEL_START", unit)
  w:Advance(0.2)
  Send("UNIT_SPELLCAST_CHANNEL_UPDATE", unit)
  w:Advance(0.2)
  w.channeling[unit] = nil
  Send("UNIT_SPELLCAST_CHANNEL_STOP", unit)
  w:Advance(0.3)

  castBarID = castBarID + 1
  w:StartChannel(unit, "Fire Breath", 0.8, castBarID,
    { isEmpowered = true, numEmpowerStages = 3, empowered = true, stages = 3 })
  Send("UNIT_SPELLCAST_EMPOWER_START", unit)
  w:Advance(0.4)
  Send("UNIT_SPELLCAST_EMPOWER_UPDATE", unit)
  w.channeling[unit] = nil
  Send("UNIT_SPELLCAST_EMPOWER_STOP", unit)
  w:Advance(0.3)
end

local PLAIN = { "longCastFiltered", "filterReason", "targetInfoReady", "targetNameAllowed", "isEmpowered",
  "numEmpowerStages", "delayTimeMS" }
local UNITS = { "player", "target", "focus", "boss1" }
local engine = assert(w.core.Castbars.Engine)
local failures, seen = {}, {}
local plain = {}
for _, field in ipairs(PLAIN) do plain[field] = true end
-- __newindex runs only for a field the table does not hold.
local function RecordMissing(state, field, value)
  if value == nil and plain[field] and not seen[field] then
    seen[field] = true
    failures[#failures + 1] = "a cast writes nil to the missing cast state field " .. field
  end
  rawset(state, field, value)
end
local stop = w:Watch(w:CastbarPaths())
-- Secret, plain, secret: each kind of cast resets what the other one left behind.
for round, secret in ipairs({ true, false, true }) do
  w.secretCasts, w.secretCooldowns = secret, secret
  for _, unit in ipairs(UNITS) do
    Play(unit)
    if round == 1 then
      setmetatable(assert(engine:GetState(unit), unit .. " built no cast state"), { __newindex = RecordMissing })
    end
  end
end
for _, violation in ipairs((stop())) do failures[#failures + 1] = "compares a secret: " .. violation end
-- This world has no anchors for the other features' frames; only errors of the castbar files count.
for _, message in ipairs(w.errors) do
  if message:find("Castbars/", 1, true) then failures[#failures + 1] = message end
end
if failures[1] then error(table.concat(failures, "\n"), 0) end
print(flavor .. " castbar secret resets: ok")
