-- ghost_status_smoke.lua <root> <client>
-- A released player is a ghost with 1 health. The GHOST text of the unit and group frames and the dead background of the
-- group frames stay until the resurrection, whatever health, maximum-health or connection event arrives meanwhile.
-- Health is secret on Mainline and Forever and a plain number on the Classic clients.
local root, flavor = assert(arg[1]), assert(arg[2])
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local secretHealth = (flavor == "Mainline" or flavor == "Forever") and Secrets.New("number")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local HEALTH = { dead = 0, ghost = 1, alive = 80 }
local state, offline, laggingDeath = {}, {}, false
local function Of(unit) return state[unit] or "alive" end
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.type, env.issecretvalue = type, issecretvalue
  env.MAX_BOSS_FRAMES = 5
  local rosterExists = env.UnitExists
  env.UnitExists = function(unit) return unit == "player" or unit == "target" or rosterExists(unit) end
  env.UnitIsPlayer = function() return true end
  env.UnitIsConnected = function(unit) return not offline[unit] end
  env.UnitIsDead = function(unit) return Of(unit) == "dead" end
  env.UnitIsGhost = function(unit) return Of(unit) == "ghost" end
  env.UnitIsDeadOrGhost = function(unit) return laggingDeath or Of(unit) ~= "alive" end
  env.UnitIsAFK = function() return false end
  env.UnitIsDND = env.UnitIsAFK
  env.UnitHealth = function(unit) return secretHealth or HEALTH[Of(unit)] end
  env.UnitHealthMax = function() return secretHealth or 100 end
  env.UnitHealthPercent = env.UnitHealth
  if secretHealth then
    -- The client formats a secret health number natively.
    harness.world.widgets.Methods.SetFormattedText = function(self, pattern) self.text = pattern end
    env.AbbreviateNumbers = function() return Secrets.New("string") end
    env.AbbreviateLargeNumbers, env.BreakUpLargeNumbers = env.AbbreviateNumbers, env.AbbreviateNumbers
  end
end })
local UF, GF = h.UF, h.GF
local db = UF.Config.GetDB()
db.player.enabled, db.target.enabled = true, true
UF.Config.Refresh()
assert(UF.Factory.SpawnAll())
local party = GF.GetConf("party")
party.barBgColorMode = "class"
party.enabled, party.deadBgEnabled, party.deadBgOffline = true, true, true
party.deadBgR, party.deadBgG, party.deadBgB = .5, .25, .125
GF.InvalidateCompiledSpecs()
GF.RefreshHeaderLayout()
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
h:Event("PLAYER_ENTERING_WORLD")
for _ = 1, 4 do h:RunTimers() end

local GHOST, DEAD, OFFLINE = h.core.Translate("GHOST"), h.core.Translate("DEAD"), h.core.Translate("OFFLINE")
local failures = {}
local function Run(unit, frame, group)
  local function Check(step, label, ...)
    for index = 1, select("#", ...) do h:Event((select(index, ...)), unit) end
    local text = frame.statusIndicatorText
    local shown = text:IsShown() and text:GetText() or ""
    if shown ~= label then
      failures[#failures + 1] = ("%s %s: the status text is '%s' instead of '%s'"):format(unit, step, shown, label)
    end
    if group then
      local r, g, b = frame.bg:GetVertexColor()
      if (r == .5 and g == .25 and b == .125) ~= (label ~= "") then
        failures[#failures + 1] = ("%s %s: the dead background is %s"):format(unit, step, label ~= "" and "gone" or "still there")
      end
    end
  end
  local function Release()
    state[unit] = "dead"
    Check("died", DEAD, "UNIT_HEALTH", "UNIT_FLAGS")
    state[unit] = "ghost"
    Check("released the spirit", GHOST, "UNIT_FLAGS")
    if group then
      GF.RefreshGroupNames(unit)
      Check("name refresh while a ghost", GHOST)
    end
    Check("is a ghost on its health event", GHOST, "UNIT_HEALTH")
    Check("is a ghost on its maximum-health event", GHOST, "UNIT_MAXHEALTH")
  end
  Check("alive", "", "UNIT_HEALTH", "UNIT_FLAGS")
  Release()
  if group then
    offline[unit] = true
    Check("ghost disconnected", OFFLINE, "UNIT_CONNECTION")
    offline[unit] = nil
    Check("ghost reconnected", GHOST, "UNIT_CONNECTION")
  end
  state[unit] = nil
  Check("was resurrected", "", "UNIT_HEALTH")
  Release()
  state[unit] = nil
  Check("was resurrected again", "", "UNIT_FLAGS")
  if not secretHealth then
    -- Readable health above zero still ends a death at once, while the death query lags behind.
    state[unit] = "dead"
    Check("died again", DEAD, "UNIT_HEALTH", "UNIT_FLAGS")
    state[unit], laggingDeath = nil, true
    Check("came back before the death query followed", "", "UNIT_HEALTH")
    laggingDeath = false
  end
end
Run("party1", assert(GF.FrameForUnit("party1")), true)
Run("player", assert(UF.frames.player))
Run("target", assert(UF.frames.target))
if failures[1] then error("a ghost looks alive:\n" .. table.concat(failures, "\n"), 0) end
print(flavor .. " ghost status: ok")
