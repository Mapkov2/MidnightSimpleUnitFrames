-- unit_secret_class_color_smoke.lua <root> <client>
-- Arena and battleground: UnitClass of an enemy player is a secret, only C_ClassColor.GetClassColor turns it into a
-- color. Every unit frame that can show such a player paints its class colored name and health text with that color.
local root, flavor = assert(arg[1]), assert(arg[2])
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local UNITS = { "target", "targettarget", "focus", "focustarget" }
local MAGE, ROGUE = Secrets.New("string"), Secrets.New("string")
local colors = { [MAGE] = { .25, .78, .92 }, [ROGUE] = { 1, .96, .41 } }
local class = MAGE
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.type, env.issecretvalue = type, issecretvalue
  env.MAX_BOSS_FRAMES = 5
  env.UnitExists = function() return true end
  env.UnitIsPlayer = function() return true end
  env.UnitIsConnected = function() return true end
  env.UnitIsDeadOrGhost = function() return false end
  env.UnitClass = function(unit)
    if unit == "player" then return "Warrior", "WARRIOR", 1 end
    return class, class, 8
  end
  env.C_ClassColor = { GetClassColor = function(token)
    local color = assert(colors[token], "the native class color lookup got another token")
    return { GetRGB = function() return color[1], color[2], color[3] end }
  end }
end })
local db = h.UF.Config.GetDB()
for _, unit in ipairs(UNITS) do
  local conf = db[unit]
  conf.enabled, conf.showName, conf.showHP, conf.textRight = true, true, true, "CURRENT"
end
db.general.nameClassColor, db.general.colorHealthTextByHealth = true, "CLASS"
h.UF.Config.Refresh()
assert(h.UF.Factory.SpawnAll())
h:Event("PLAYER_ENTERING_WORLD")

-- The targets of the target and the focus settle on the next frame.
local function NextFrame()
  h:RunTimers()
  local scheduler = h.core.Scheduler.frame
  local update = scheduler and scheduler:GetScript("OnUpdate")
  if update then update(scheduler, 1 / 60) end
end

local failures = {}
local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Elements/MSUF_UF_Text_Common.lua", { strict = true })
for _, enemy in ipairs({ { MAGE, "mage" }, { ROGUE, "rogue" } }) do
  class = enemy[1]
  h:Event("PLAYER_TARGET_CHANGED")
  h:Event("PLAYER_FOCUS_CHANGED")
  h:Event("UNIT_TARGET", "target")
  h:Event("UNIT_TARGET", "focus")
  for _ = 1, 4 do NextFrame() end
  local want = colors[class]
  for _, unit in ipairs(UNITS) do
    local frame = assert(h.UF.frames[unit], unit)
    for label, text in pairs({ name = frame.nameText, ["health text"] = frame.hpTextRight }) do
      assert(text:IsShown(), unit .. " shows no " .. label)
      local r, g, b = text:GetTextColor()
      if r ~= want[1] or g ~= want[2] or b ~= want[3] then
        failures[#failures + 1] = ("%s: the %s of an enemy %s is %.2f/%.2f/%.2f instead of the class color"):format(
          unit, label, enemy[2], r, g, b)
      end
    end
  end
end
local inspected = stop()
assert(#inspected == 0, table.concat(inspected, "\n"))
if failures[1] then error(table.concat(failures, "\n"), 0) end
print(flavor .. " secret class colors: ok")
