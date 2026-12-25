-- group_hidden_name_smoke.lua <root> <client>
-- "Hide name on dead/offline" of the group frames follows a death, a resurrection, a disconnect and a reconnect on the
-- events the client sends for them, with and without the DEAD/OFFLINE text. Health is secret on Mainline and Forever.
local root, flavor = assert(arg[1]), assert(arg[2])
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local secretHealth = (flavor == "Mainline" or flavor == "Forever") and Secrets.New("number")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local dead, offline = {}, {}
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.type, env.issecretvalue = type, issecretvalue
  env.UnitIsPlayer = function() return true end
  env.UnitIsConnected = function(unit) return not offline[unit] end
  env.UnitIsDead = function(unit) return dead[unit] == true end
  env.UnitIsDeadOrGhost = env.UnitIsDead
  env.UnitIsGhost = function() return false end
  env.UnitIsAFK, env.UnitIsDND = env.UnitIsGhost, env.UnitIsGhost
  env.UnitHealth = function(unit) return secretHealth or (dead[unit] and 0 or 100) end
  env.UnitHealthMax = function() return secretHealth or 100 end
  env.UnitHealthPercent = env.UnitHealth
  -- The client formats a secret health number natively.
  harness.world.widgets.Methods.SetFormattedText = function(self, pattern) self.text = pattern end
end })
local GF = h.GF
local failures = {}

local function Refresh()
  GF.InvalidateCompiledSpecs()
  GF.RefreshHeaderLayout()
  h:RunTimers()
end

local function Run(scope, setup)
  local conf = GF.GetConf(scope)
  conf.enabled, conf.showName, conf.showHPText, conf.showPowerText = true, true, false, false
  conf.hideNameOnDeadOffline, conf.statusText, conf.gfBarMode = setup.hide, setup.statusText, setup.barMode
  h.env.MSUF_DB.shortenNames = setup.shorten == true
  Refresh()
  if scope == "party" then h:SetRoster({ "player", "party1" }) else h:SetRaid(5) end
  h:Event("GROUP_ROSTER_UPDATE")
  for _ = 1, 4 do h:RunTimers() end
  local unit = scope .. "1"
  local frame = assert(GF.FrameForUnit(unit), "no frame for " .. unit)
  local function Check(step, shown, ...)
    for index = 1, select("#", ...) do h:Event((select(index, ...)), unit) end
    h:RunTimers()
    local text = frame.nameText:IsShown() and frame.nameText:GetText() or ""
    if (text ~= "") ~= shown then
      failures[#failures + 1] = ("%s, %s: the name is %s after the member %s"):format(unit, setup.label,
        shown and "still hidden" or "still shown", step)
    end
    -- Without a name format the dots of a cut name are a region of their own.
    local dots = frame._msufNameDotsFS
    if (dots ~= nil and dots:IsShown()) ~= (setup.shorten == true and shown) then
      failures[#failures + 1] = ("%s, %s: the dots do not follow the name after the member %s"):format(unit, setup.label, step)
    end
  end
  local hidden = not setup.hide
  Check("joined", true)
  dead[unit] = true
  Check("died", hidden, "UNIT_HEALTH", "UNIT_FLAGS")
  Check("lies dead", hidden, "UNIT_HEALTH")
  dead[unit] = nil
  Check("was resurrected", true, "UNIT_HEALTH")
  dead[unit] = true
  Check("died again", hidden, "UNIT_FLAGS")
  dead[unit] = nil
  Check("was resurrected again", true, "UNIT_FLAGS")
  offline[unit] = true
  Check("disconnected", hidden, "UNIT_CONNECTION")
  offline[unit] = nil
  Check("reconnected", true, "UNIT_CONNECTION")
  dead[unit] = true
  Check("died a third time", hidden, "UNIT_FLAGS")
  conf.showName = false
  Refresh()
  dead[unit] = nil
  Check("was resurrected with the name switched off", false, "UNIT_HEALTH", "UNIT_FLAGS", "UNIT_CONNECTION")
end

for _, scope in ipairs({ "party", "raid" }) do
  Run(scope, { label = "with status text", hide = true, statusText = true, barMode = "class" })
  Run(scope, { label = "without status text", hide = true, statusText = false, barMode = "class" })
  Run(scope, { label = "without status text, dark bars", hide = true, statusText = false, barMode = "dark" })
  Run(scope, { label = "option off", hide = false, statusText = true, barMode = "class" })
  Run(scope, { label = "shortened names", hide = true, statusText = true, barMode = "class", shorten = true })
  Run(scope, { label = "shortened names, option off", hide = false, statusText = true, barMode = "class", shorten = true })
end
if failures[1] then error("'Hide name on dead/offline' does not follow the member:\n" .. table.concat(failures, "\n"), 0) end
print(flavor .. " group hidden name: ok")
