-- A group button that a member left is handed to the next member. It must carry nothing over from the layout it had before.
--   lua5.1 tools/tests/group_reused_frame_smoke.lua <repoRoot> <flavor>
-- Settings change while the button is free: no list names it then, so nothing would repair it in the next group.
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local instance = { "none", 14 }
local roles = {}
for i = 1, 40 do roles["raid" .. i] = (i == 4 or i == 13) and "TANK" or i % 7 == 0 and "HEALER" or "DAMAGER" end

local function World()
    local h = Harness.New(root, flavor, { beforeBoot = function(world)
        local env = world.env
        env.MAX_BOSS_FRAMES, env.TotemFrame = 5, false
        env.UnitPower, env.UnitPowerMax = function() return 75 end, function() return 100 end
        env.UnitGroupRolesAssigned = function(unit) return roles[unit] or "DAMAGER" end
        env.GetInstanceInfo = function() return "Instance", instance[1], instance[2] end
        env.GetRaidDifficultyID = function() return instance[2] end
    end })
    h.GF.EnsureDB()
    return h
end
local function Roster(h, size)
    if size then h:SetRaid(size) else h:SetRoster({ "player" }) end
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
end
local function Refresh(h)
    h.GF.InvalidateCompiledSpecs()
    h.GF.RefreshAll()
    h:RunDeferred()
end
local function Shown(h)
    local out = {}
    h.GF.ForEachFrame(function(frame) if frame.MSUFUnitKey and frame:IsShown() then out[#out + 1] = frame end end)
    return out
end

-- 1. The out-of-combat fade of the earlier group is off for the next one: no frame stays faded, in combat least of all.
do
    local h = World()
    local raid = h.GF.GetConf("raid")
    raid.enabled, raid.opacityEnabled, raid.rangeFadeEnabled, raid.oocFadeEnabled, raid.oocFadeAlpha = true, true, false, true, 0.5
    Refresh(h)
    Roster(h, 10)
    for _, frame in ipairs(Shown(h)) do assert(frame:GetAlpha() == 0.5, "the fade does not run") end
    Roster(h)
    raid.oocFadeEnabled = false
    Refresh(h)
    Roster(h, 12)
    local frames = Shown(h)
    assert(#frames == 12)
    for _, combat in ipairs({ false, true }) do
        if combat then h:EnterCombat() end
        for _, frame in ipairs(frames) do
            assert(frame:GetAlpha() == 1, ("%s stays at %s %s combat with its fade off"):format(
                frame.MSUFUnitKey, tostring(frame:GetAlpha()), combat and "in" or "out of"))
        end
    end
end

-- 2. The health bar opacity of the earlier group is gone with it, too. Range Fade stays on, as in a new profile.
do
    local h = World()
    local raid = h.GF.GetConf("raid")
    raid.enabled, raid.opacityEnabled, raid.rangeFadeEnabled, raid.hpBarAlpha = true, true, true, 0.4
    Refresh(h)
    Roster(h, 10)
    local function Fill(frame) return select(4, frame.health:GetStatusBarColor()) or 1 end
    for _, frame in ipairs(Shown(h)) do assert(math.abs(Fill(frame) - 0.4) < 0.001, "the bar opacity does not run") end
    Roster(h)
    raid.hpBarAlpha = 1
    Refresh(h)
    Roster(h, 12)
    for _, frame in ipairs(Shown(h)) do
        assert(Fill(frame) == 1, ("%s keeps the earlier bar opacity %s"):format(frame.MSUFUnitKey, tostring(Fill(frame))))
    end
end

-- 3. A shape switched off while no one is grouped: the next group gets square bars and its border back. A split health
-- bar can be the last shape in use: on the player it outlives the group's own shape, on the raid it is the only one.
local leftover = {}
for _, case in ipairs({ { shape = "slantedBarsEnabled" }, { shape = "roundedFramesEnabled" },
    { shape = "roundedFramesEnabled", split = "player" }, { split = "gf_raid" } }) do
    local shape, split = case.shape, case.split
    local label = (shape or "no shape") .. (split and " and split health of " .. split or "")
    local h = World()
    local db = h.env.MSUF_DB
    h.GF.GetConf("raid").enabled = true
    local apply = h.core.Require("MSUF_ApplyRoundedUnitframes", "group_reused_frame_smoke")
    if shape then db.bars[shape] = true end
    if split then db[split].healthTenths = "split" end
    if shape == "slantedBarsEnabled" then h.GF.GetConf("raid").frameBarShape = "SLANTED" end
    apply()
    Refresh(h)
    Roster(h, 10)
    local function Masks(frame)
        local masks = frame.health:GetStatusBarTexture().masks
        return masks and #masks or 0
    end
    local shaped = 0
    for _, frame in ipairs(Shown(h)) do if Masks(frame) > 0 then shaped = shaped + 1 end end
    assert(shaped == 10, label .. " shapes " .. shaped .. " of 10 group frames")
    Roster(h)
    if shape then
        db.bars[shape] = false
        apply()
    end
    if split then
        db[split].healthTenths = false
        h.core.RoundedSurfaceKit.RefreshHealthDivisions(split)
        h:RunDeferred()
    end
    assert(h.core.Public.RoundedUF_OnGroupFrameApplied == nil, label .. ": a shape is still in use")
    Roster(h, 12)
    local masked, borderless = 0, 0
    for _, frame in ipairs(Shown(h)) do
        if Masks(frame) > 0 then masked = masked + 1 end
        if frame._msufRUFModernBorderSuppressed then borderless = borderless + 1 end
    end
    if masked + borderless > 0 then
        leftover[#leftover + 1] = ("%s: %d frames keep the mask, %d have no border"):format(label, masked, borderless)
    end
    assert(#h.violations == 0, label .. ": a protected write")
end
assert(#leftover == 0, table.concat(leftover, "; "))

-- 4. Names are on in Mythic and off in the raid layout, and the DPS power bars differ: the raid frames show no name.
if flavor == "Mainline" then
    local h = World()
    local raid, mythic = h.GF.GetConf("raid"), h.GF.GetConf("mythicraid")
    raid.enabled, mythic.enabled, raid.showName, mythic.showName = true, true, false, true
    raid.powerShowDamager = true
    Refresh(h)
    local function Enter(kind, difficulty)
        instance[1], instance[2] = kind, difficulty
        h:Event("PLAYER_ENTERING_WORLD", false, false)
        h:Event("ZONE_CHANGED_NEW_AREA")
        h:RunDeferred()
    end
    Roster(h, 20)
    Enter("raid", 16)
    for _, frame in ipairs(Shown(h)) do assert(frame.nameText:IsShown(), "Mythic shows no names") end
    local apply, update = h.UF.ApplySpec, h.UF.FrameRuntimeUpdate
    local scanning, calls = {}, {}
    h.UF.ApplySpec = function(frame, spec, reason, mask)
        if reason ~= "MSUF_GF_SCAN" then return apply(frame, spec, reason, mask) end
        scanning[frame], calls[frame] = true, 0
        local applied = apply(frame, spec, reason, mask)
        scanning[frame] = nil
        assert(calls[frame] == 1, "a group scan must update the final routes exactly once")
        return applied
    end
    h.UF.FrameRuntimeUpdate = function(frame, reason)
        if scanning[frame] then calls[frame] = calls[frame] + 1 end
        return update(frame, reason)
    end
    Enter("none", 14)
    h.UF.ApplySpec, h.UF.FrameRuntimeUpdate = apply, update
    Roster(h, 19)
    for _, frame in ipairs(Shown(h)) do
        assert(not frame.nameText:IsShown(), frame.MSUFUnitKey .. " still shows a name from the Mythic layout")
    end
end
print("PASS " .. flavor .. ": a reused group frame carries nothing over")
