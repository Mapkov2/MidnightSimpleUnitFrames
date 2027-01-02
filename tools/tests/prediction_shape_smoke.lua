-- Shield and heal bars take a shaped frame's mask as soon as they are turned on, and "Follow HP (overflow)" loses it at once.
--   lua5.1 tools/tests/prediction_shape_smoke.lua <repoRoot> <flavor>
-- One frame's settings refresh the prediction element alone: no shape pass over all frames follows.
-- The over-absorb glow is made only when one of its two settings is first turned on, next to bars that have their shape.
-- Group frames end a join or a visual refresh in a shape pass of their own, which then serves new prediction bars too.
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local BARS = { "absorbBar", "incomingHealBar", "healAbsorbBar" }
local RAIL = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\msuf_texlayer_midnight_rail.png"
local function Put(db, on, anchor)
    for _, scope in ipairs({ db.general, db.player }) do
        scope.enableAbsorbBar, scope.absorbTextMode, scope.healPredEnabled, scope.showSelfHealPrediction = on, on and 2 or 1, on, on
        scope.healAbsorbEnabled, scope.absorbAnchorMode = on, anchor
    end
end
for _, shape in ipairs({ "ROUNDED", "SLANTED", "FITTED" }) do
    for _, power in ipairs({ true, false }) do
        local h = Harness.New(root, flavor, { beforeBoot = function(H)
            MenuWorld.ApplyCoreTocMetadata(H.world)
            MenuWorld.InstallNativeUnitInputs(H.world)
            local env, fire = H.env, H.Event
            env.MAX_BOSS_FRAMES = 5
            H.Event = function(self, event, ...)
                if event == "PLAYER_LOGIN" then
                    self.core.Require("MSUF_EnsureDB", "prediction_shape_smoke")(true)
                    local db = self.env.MSUF_DB
                    db.player.showPowerBar, db.player.showPower = power, power
                    if shape == "FITTED" then
                        db.player.texLayerEnabled, db.player.texLayerAnchorTarget = true, "HEALTH_FIT"
                        db.player.texLayerSourceMode, db.player.texLayerCustomTexturePath = "CUSTOM", RAIL
                        db.player.texLayerIncludePower, db.player.powerBarDetached = true, false
                    else
                        db.player.frameBarShape = shape
                    end
                    db.bars.slantedBarsEnabled = true
                    Put(db, false, 2)
                    db.general.overAbsorbOverlay, db.player.overAbsorbOverlay = false, false
                end
                return fire(self, event, ...)
            end
        end })
        h:RunTimers()
        h:RunDeferred()
        local UF, db = h.core.UF, h.env.MSUF_DB
        if not UF.GetFrame("player") then assert(UF.Factory.SpawnAll()) h:RunDeferred() end
        local frame = assert(UF.GetFrame("player"))
        local where = ("%s %s, power bar %s: "):format(flavor, shape, power and "on" or "off")
        assert(#frame.hpBar:GetStatusBarTexture().masks > 0, where .. "the health bar has no shape")
        local passes, watched, notify = 0, frame, UF.Surface.OnVisualChanged
        UF.Surface.OnVisualChanged = function(f, event, ...)
            if f == watched and event == "prediction" then passes = passes + 1 end
            return notify(f, event, ...)
        end
        local function Refresh(anchor)
            Put(db, true, anchor)
            UF.Config.Refresh()
            passes = 0
            assert(UF.RefreshPredictionBars("player"), where .. "the prediction bars were not refreshed")
        end
        local function Masks(key) return #assert(frame[key], where .. key .. " is missing"):GetStatusBarTexture().masks end
        Refresh(2)
        for _, key in ipairs(BARS) do assert(Masks(key) == 1, where .. key .. " stands square on a shaped frame") end
        assert(#frame.absorbBar._msufFillOverlay.masks == 1, where .. "the shield stripes stand square")
        Refresh(4)
        assert(frame.absorbBar._msufPredictionMode == 4)
        assert(Masks("absorbBar") == 0 and #frame.absorbBar._msufFillOverlay.masks == 0, where .. "the overflow is cut off at the frame")
        assert(Masks("healAbsorbBar") == 1, where .. "another bar lost its shape with the overflow anchor")
        Refresh(4)
        assert(passes == 0, where .. "an unchanged anchor ran a shape pass")
        Refresh(2)
        assert(Masks("absorbBar") == 1 and passes == 1, where .. "the absorb bar stays square after the overflow anchor")
        local setting = power and "overAbsorbOverlay" or "fullHealthAbsorbStripe"
        where = where .. setting .. ": "
        assert(not frame.overAbsorbGlowBar, where .. "the glow was there before the test")
        local function Glow(on)
            db.general[setting], db.player[setting] = on, on
            Refresh(2)
            return passes
        end
        assert(Glow(true) == 1 and Masks("overAbsorbGlowBar") == 1, where .. "the new glow stands square on a shaped frame")
        assert(Glow(true) == 0, where .. "an unchanged glow ran a shape pass")
        assert(Glow(false) == 0 and Glow(true) == 0 and Masks("overAbsorbGlowBar") == 1, where .. "the glow's shape did not last")
        watched, passes = assert(UF.GetFrame("target")), 0
        assert(not watched.absorbBar and not watched.overAbsorbGlowBar, where .. "the target had its bars before the test")
        assert(UF.RefreshPredictionBars("target"), where .. "the target's prediction bars were not refreshed")
        assert(watched.absorbBar and watched.overAbsorbGlowBar and passes == 1, where .. "bars and glow made together run one shape pass")
    end
end
do
    local h, early, inside
    local sweeps = {}
    h = Harness.New(root, flavor, {
        beforeBoot = function(H)
            local env = H.env
            env.MAX_BOSS_FRAMES, env.TotemFrame = 5, false
            env.UnitPower, env.UnitPowerMax = function() return 75 end, function() return 100 end
            env.GetInstanceInfo = function() return "Instance", "none", 14 end
            env.GetRaidDifficultyID = function() return 14 end
            -- The client ends a raising turn on its own, and the apply that held it reports a failure.
            env.secureexecuterange = function(list, fn, ...) for key, value in next, list do pcall(fn, key, value, ...) end end
        end,
        afterFile = function(H, path)
            if not path:find("MSUF_UF_RoundedSurface.lua", 1, true) then return end
            local kit = H.world.core.RoundedSurfaceKit
            local begin = kit.BeginMaskRefresh
            kit.BeginMaskRefresh = function(f, key)
                if key == "_msufRGF_MaskedTextures" and f._msufGFKind == "raid" then
                    sweeps[f] = (sweeps[f] or 0) + 1
                    if inside then early = early + 1 end
                end
                return begin(f, key)
            end
        end,
    })
    local GF, UF, db = h.GF, h.UF, h.env.MSUF_DB
    GF.EnsureDB()
    local raid = GF.GetConf("raid")
    local function PutRaid(key, value) db.general[key], db.gf_raid[key], raid[key] = value, value, value end
    raid.enabled, raid.hlOverride, raid.frameBarShape, db.bars.roundedFramesEnabled = true, true, "ROUNDED", true
    PutRaid("enableAbsorbBar", true)
    PutRaid("absorbTextMode", 2)
    PutRaid("absorbAnchorMode", 2)
    PutRaid("overAbsorbOverlay", false)
    PutRaid("fullHealthAbsorbStripe", false)
    h.core.Require("MSUF_ApplyRoundedUnitframes", "prediction_shape_smoke")()
    GF.InvalidateCompiledSpecs()
    GF.RefreshAll()
    h:RunDeferred()
    local notify = UF.Surface.OnVisualChanged
    UF.Surface.OnVisualChanged = function(f, event, ...)
        local was = inside
        inside = was or event == "prediction"
        local handled = notify(f, event, ...)
        inside = was
        return handled
    end
    local function Shown()
        local out = {}
        GF.ForEachFrame(function(f) if f._msufGFKind == "raid" and f.MSUFUnitKey and f:IsShown() then out[#out + 1] = f end end)
        return out
    end
    local function Roster(size)
        h:SetRaid(size)
        h:Event("GROUP_ROSTER_UPDATE")
        h:RunDeferred()
    end
    -- Runs one change. Returns all mask sweeps over the raid frames, those the prediction bars asked for, and the shown frames.
    local function Count(change)
        early = 0
        for f in pairs(sweeps) do sweeps[f] = nil end
        change()
        local all = 0
        for _, n in pairs(sweeps) do all = all + n end
        return all, early, Shown()
    end
    local function Masked(frames, key, want, label)
        for _, f in ipairs(frames) do
            local masks = #assert(f[key], label .. ": " .. key .. " is missing"):GetStatusBarTexture().masks
            assert(masks == want, ("%s raid, %s: %s of %s has %d masks, not %d"):format(flavor, label, key, f.MSUFUnitKey, masks, want))
        end
    end
    local function Visual() assert(GF.RefreshVisuals("raid", GF.DIRTY_VISUAL), "the raid frames were not refreshed") end
    local function Alone() assert(UF.RefreshPredictionBars("gf_raid"), "the raid's prediction bars were not refreshed") end

    -- One pass serves the whole frame. Both cases are judged together: each has its own cause.
    local twice = {}
    local all, asked, frames = Count(function() Roster(10) end)
    assert(#frames == 10, "the raid shows " .. #frames .. " of 10 frames")
    Masked(frames, "absorbBar", 1, "join")
    for _, f in ipairs(frames) do assert(not f.overAbsorbGlowBar, "the raid had its glow before the test") end
    if asked > 0 or flavor == "Mainline" and all ~= 10 then twice[#twice + 1] = ("new bars: %d sweeps, %d of them extra"):format(all, asked) end
    PutRaid("overAbsorbOverlay", true)
    all, asked, frames = Count(Visual)
    Masked(frames, "overAbsorbGlowBar", 1, "new glow")
    if all ~= 10 or asked > 0 then twice[#twice + 1] = ("new glow: %d sweeps, %d of them extra"):format(all, asked) end
    assert(#twice == 0, flavor .. ": 10 raid frames need 10 mask sweeps: " .. table.concat(twice, "; "))
    all, asked, frames = Count(Visual)
    assert(all == 10 and asked == 0, "an unchanged visual refresh keeps its one sweep")

    -- No pass of the group follows these two: the change itself has to bring the shape.
    for _, step in ipairs({ { 4, 0 }, { 2, 1 } }) do
        PutRaid("absorbAnchorMode", step[1])
        all, asked, frames = Count(Alone)
        Masked(frames, "absorbBar", step[2], "prediction alone")
        assert(all == 10 and asked == 10, ("prediction alone: %d sweeps, %d asked for"):format(all, asked))
        assert(Count(Alone) == 0, "the same settings again ran a shape pass")
    end
    local one = frames[1]
    for _, step in ipairs({ { 4, 0 }, { 2, 1 } }) do
        PutRaid("absorbAnchorMode", step[1])
        GF.InvalidateCompiledSpecs("raid")
        all = Count(function() assert(GF.MarkDirty(one, GF.DIRTY_VISUAL), "the single frame was not refreshed") end)
        Masked({ one }, "absorbBar", step[2], "single frame")
        assert(all == 1 and sweeps[one] == 1, "a single frame needs one sweep, it ran " .. all)
    end

    -- An apply that fails after the bars changed ends without the group's pass. The shape is right at once, not with the retry.
    local later
    for _, name in ipairs(UF.elementOrder) do
        if name == "Prediction" then
            later = false
        elseif later == false and GF.Metadata.MASK_VISUAL[name] and one._msufActiveElements[name] and UF.elements[name].Apply then
            later = UF.elements[name]
        end
    end
    local apply, raised = assert(later, "no element follows the prediction bars").Apply, 0
    later.Apply = function(f, ...)
        if f == one then raised = raised + 1 error("the apply of one frame stops here") end
        return apply(f, ...)
    end
    PutRaid("absorbAnchorMode", 4)
    all, asked, frames = Count(function() GF.RefreshVisuals("raid", GF.DIRTY_VISUAL) end)
    later.Apply = apply
    assert(raised == 1, "the apply of one frame was to fail once, not " .. raised .. " times")
    Masked(frames, "absorbBar", 0, "failed apply")
    assert(all == 10 and asked == 1 and sweeps[one] == 1, ("failed apply: %d sweeps, %d asked for"):format(all, asked))
    PutRaid("absorbAnchorMode", 2)
    Alone()
    Masked(frames, "absorbBar", 1, "after the failed apply")
    all, asked = Count(Visual)
    assert(all == 10 and asked == 0, "the retry needs one sweep per frame")

    -- Members who join in combat get their shape when it ends.
    h:EnterCombat()
    all = Count(function() Roster(12) end)
    assert(all == 0, "a mask sweep ran in combat")
    h:LeaveCombat()
    h:RunDeferred()
    frames = Shown()
    assert(#frames == 12, "the raid shows " .. #frames .. " of 12 frames after the fight")
    Masked(frames, "absorbBar", 1, "joined in combat")
    Masked(frames, "overAbsorbGlowBar", 1, "joined in combat")
    assert(#h.violations == 0, h.violations[1])
end
print("PASS " .. flavor .. ": prediction bars follow the frame's shape")
