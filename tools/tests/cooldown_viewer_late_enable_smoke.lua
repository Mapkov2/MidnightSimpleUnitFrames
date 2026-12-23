local root=assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor=arg[2] or "Mainline"
local world=dofile(root.."/tools/tests/client_world.lua").New(root, flavor)
world.env.MAX_BOSS_FRAMES=5
world:Boot()
local failure=world:FirstFailure(); assert(not failure, failure and failure.message)
local env, core=world.env, world.core
local viewer=env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
viewer:SetSize(200,40)
viewer:Hide()
viewer._hooks={}
viewer.HookScript=function(self,event,fn) self._hooks[event]=fn end
env.EssentialCooldownViewer=viewer
env.MSUF_DB.general.anchorToCooldown=true
core.PublicGlobals.MSUF_EnsureCooldownWidthObservers(true)
core.PublicGlobals.MSUF_EnsureCooldownWidthObservers(true)
assert(viewer._hooks.OnShow, "hidden essential viewer has no OnShow observer")
local original, scheduled = core.UF.Factory.ScheduleExternalAnchorRefresh, nil
core.UF.Factory.ScheduleExternalAnchorRefresh=function(name) scheduled=name; return true end
viewer._hooks.OnShow(viewer)
core.UF.Factory.ScheduleExternalAnchorRefresh=original
assert(scheduled=="EssentialCooldownViewer", "OnShow did not schedule an anchor refresh")
print("cooldown viewer late enable "..flavor..": PASS")
