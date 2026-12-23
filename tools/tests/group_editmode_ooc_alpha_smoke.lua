-- Group members with out-of-combat and HP fades are restored on Edit Mode entry.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor)
local GF, core = h.GF, h.core
GF.EnsureDB()
local party = GF.GetConf("party")
party.enabled, party.opacityEnabled, party.rangeFadeEnabled = true, true, false
party.oocFadeEnabled, party.oocFadeAlpha, party.hpBarAlpha = true, 0, 0
GF.InvalidateConfCache()
GF.RefreshHeaderLayout()
h:SetRoster({ "player", "party1" })
h:Event("GROUP_ROSTER_UPDATE")
h:RunDeferred()
local frame
GF.ForEachFrame(function(candidate)
    if not frame and candidate._msufGFKind == "party" and candidate.MSUFUnitKey == "party1" then frame = candidate end
end, false)
assert(frame, "missing live party member frame")
local fill = assert(frame.hpBar and frame.hpBar:GetStatusBarTexture(), "missing party HP fill")
assert(frame:GetAlpha() == 0 and fill:GetAlpha() == 0, "party frame did not start faded")
local EM2 = assert(core.PublicGlobals.MSUF_EM2, "missing Edit Mode controller")
assert(EM2.State.Enter("player"), "Edit Mode entry failed")
h:RunDeferred()
for i = 1, 8 do
    local tick = core.Scheduler.frame:GetScript("OnUpdate")
    if not tick then break end
    tick(core.Scheduler.frame, 0.016)
    h:RunDeferred()
end
assert(frame:GetAlpha() == 1, "Edit Mode entry left the live party member faded")
assert(fill:GetAlpha() == 0.35, "Edit Mode entry did not raise live party HP alpha to its minimum")
print("group_editmode_ooc_alpha_smoke " .. flavor .. ": PASS")
