-- The party and raid samples of Edit Mode show what the group frames will look like.
-- Real load graph, Edit Mode opened over a solo player, settings applied the way the menu applies them.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { beforeBoot = function(harness)
  MenuWorld.InstallNativeUnitInputs(harness.world)
  local env = harness.env
  env.MAX_BOSS_FRAMES = 5
  env.GetCursorPosition = function() return 300, 400 end
  env.UnitLevel = function() return 49 end
end })
local GF, core, db = h.GF, h.core, h.env.MSUF_DB
local Apply = core.ApplyService

local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end
local function Settle() h:RunDeferred(5000) end
local function EditMode(on)
  assert(core.PublicGlobals.MSUF_SetMSUFEditModeDirect(on, "player") ~= false, "Edit Mode did not switch")
  Settle()
end
-- How many samples of a kind show something, and how many samples there are.
local function Count(kind, shows)
  local frames, count = GF._previewFrames[kind], 0
  for i = 1, #frames do if shows(frames[i]) then count = count + 1 end end
  return count, #frames
end

GF.EnsureDB()
GF.GetConf("party").enabled, GF.GetConf("raid").enabled = true, true
GF.RefreshHeaderLayout()
Settle()
EditMode(true)
assert(#GF._previewFrames.party == 5 and #GF._previewFrames.raid == 40, "Edit Mode does not show 5 party and 40 raid samples")

-- The frame outline and the font refresh the compiled settings of the group in place.
local function OutlineSize(frame) return (select(5, frame.MSUFBorderEdges.top:GetPoint(1))) end
local function Monochrome(frame) return select(3, frame.nameText:GetFont()):find("MONOCHROME", 1, true) ~= nil end
db.bars.barOutlineThickness = 6
Apply.RequestBarOutline("test", "shared")
Settle()
for _, kind in ipairs({ "party", "raid" }) do
  local count, all = Count(kind, function(frame) return OutlineSize(frame) == 6 end)
  Check(count == all, ("Bar outline thickness 6 shows on %d of %d %s samples in Edit Mode"):format(count, all, kind))
end
db.general.fontMonochrome = true
Apply.RequestFonts("test", "shared")
Settle()
for _, kind in ipairs({ "party", "raid" }) do
  local count, all = Count(kind, Monochrome)
  Check(count == all, ("The monochrome font shows on %d of %d %s samples in Edit Mode"):format(count, all, kind))
end

assert(#h.eventErrors == 0, h.eventErrors[1])
assert(#failures == 0, flavor .. ":\n  " .. table.concat(failures, "\n  "))
print("editmode_group_samples_smoke: ok (" .. flavor .. ")")
