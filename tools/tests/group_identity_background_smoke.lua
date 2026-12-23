-- Party identity changes must repaint class-colored health backgrounds even when the slot token stays party1.
local root=assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor=arg[2] or "Mainline"
local h=dofile(root.."/tools/tests/group_header_world.lua").New(root, flavor)
local GF, core, env=h.GF, h.core, h.env
GF.EnsureDB()
local conf=GF.GetConf("party")
conf.enabled, conf.showPlayer, conf.barBgColorMode=true, true, "class"
GF.InvalidateConfCache()
GF.RefreshHeaderLayout()
local identity={ guid="old", class="MAGE" }
env.UnitGUID=function(unit) if unit=="party1" then return identity.guid end return "guid:"..tostring(unit) end
env.UnitClass=function(unit) if unit=="party1" then return identity.class, identity.class end return "MAGE", "MAGE" end
h:SetRoster({"player", "party1"})
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()
local frame=assert(GF.FrameForUnit("party1"), "missing party1 frame")
assert(frame.MSUFSpec.health.backgroundColorMode=="class", "fixture did not compile class background")
local health=core.UF.elements.Health
local calls, update=0, health.UpdateIdentityBackground
health.UpdateIdentityBackground=function(candidate, ...)
    if candidate==frame then calls=calls+1 end
    return update(candidate, ...)
end
identity.guid, identity.class="new", "WARRIOR"
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()
health.UpdateIdentityBackground=update
assert(calls>0, "party occupant change skipped identity background refresh")
print("group identity background "..flavor..": PASS")
