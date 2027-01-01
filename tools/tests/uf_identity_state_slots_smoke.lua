-- uf_identity_state_slots_smoke.lua <root> <client>
-- Every unit event resets the identity of a class or reaction colored frame. In Lua 5.1 writing nil to a field the
-- table does not hold takes a new slot, and a full table is rebuilt for it. Lua frees the old table at once, so this
-- costs time, not memory: one UNIT_FACTION took about twice as long at an unlucky size. Plain flags are reset to false
-- and keep their slot. The class of a friendly NPC can be secret: its eligibility flag decides, never the value.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local EVENTS = { "UNIT_FLAGS", "UNIT_FACTION", "UNIT_CONNECTION", "UNIT_HEALTH", "PLAYER_TARGET_CHANGED" }

local S = {}
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.type, env.issecretvalue = type, issecretvalue
  env.MAX_BOSS_FRAMES = 5
  env.UnitExists = function() return true end
  env.UnitIsPlayer = function() return S.player == true end
  env.UnitIsConnected = function() return true end
  env.UnitIsDeadOrGhost = function() return S.dead == true end
  env.UnitReaction = function() return S.reaction or 2 end
  env.UnitClass = function(unit)
    if unit == "player" then return "Warrior", "WARRIOR", 1 end
    return S.class, S.class, 1
  end
end })
local general = h.UF.Config.GetDB().general
general.barMode, general.darkMode, general.useClassColors = "class", false, true
h.UF.Config.Refresh()
assert(h.UF.Factory.SpawnAll())
h:Event("PLAYER_ENTERING_WORLD")
h:RunTimers()
local frame = assert(h.UF.frames.target)
local OnEvent = assert(frame:GetScript("OnEvent"))
local function Fire(event) OnEvent(frame, event, "target") end

local function Play(player, reaction, class)
  S.player, S.reaction, S.class, S.dead = player, reaction, class, false
  Fire("PLAYER_TARGET_CHANGED")
  for _, event in ipairs(EVENTS) do Fire(event) end
  S.dead = true
  Fire("UNIT_FLAGS")
  S.dead = false
  Fire("UNIT_HEALTH")
end
local function PlayAll(class)
  Play(false, 2, class)
  Play(false, 5, class)
  Play(true, 5, class)
  Play(false, 2, class)
end

-- __newindex runs only for a field the table does not hold.
PlayAll("WARRIOR")
local failures, seen = {}, {}
local state = assert(frame._msufUnitState)
setmetatable(state, { __newindex = function(target, field, value)
  if value == nil and not seen[field] then
    seen[field] = true
    failures[#failures + 1] = "an event writes nil to the missing unit state field " .. tostring(field)
  end
  rawset(target, field, value)
end })
PlayAll("WARRIOR")
assert(frame._msufUnitState == state, "the unit state was replaced, nothing was measured")
setmetatable(state, nil)

-- No executed line compares or tests a secret class.
local stop = Secrets.Watch({
  root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Elements_BarsCommon.lua",
  root .. "/MidnightSimpleUnitFrames/Libs/MSUFUnitFrames/MSUF_UF_Core.lua",
}, { strict = true })
local secret = Secrets.New("string")
PlayAll(secret)
PlayAll("MAGE")
PlayAll(secret)
for _, violation in ipairs(stop()) do failures[#failures + 1] = "compares a secret: " .. violation end

if failures[1] then error(table.concat(failures, "\n"), 0) end
print(flavor .. " unit identity state slots: ok")
