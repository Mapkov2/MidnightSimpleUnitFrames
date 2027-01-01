-- Shield and heal bars take a shaped frame's mask as soon as they are turned on, and "Follow HP (overflow)" loses it at once.
--   lua5.1 tools/tests/prediction_shape_smoke.lua <repoRoot> <flavor>
-- One frame's settings refresh the prediction element alone: no shape pass over all frames follows.
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local BARS = { "absorbBar", "incomingHealBar", "healAbsorbBar" }
local function Put(db, on, anchor)
    for _, scope in ipairs({ db.general, db.player }) do
        scope.enableAbsorbBar, scope.absorbTextMode, scope.healPredEnabled, scope.showSelfHealPrediction = on, on and 2 or 1, on, on
        scope.healAbsorbEnabled, scope.absorbAnchorMode = on, anchor
    end
end
for _, shape in ipairs({ "ROUNDED", "SLANTED" }) do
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
                    db.player.frameBarShape, db.player.showPowerBar, db.player.showPower = shape, power, power
                    db.bars.slantedBarsEnabled = true
                    Put(db, false, 2)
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
        local passes, notify = 0, UF.Surface.OnVisualChanged
        UF.Surface.OnVisualChanged = function(f, event, ...)
            if f == frame and event == "prediction" then passes = passes + 1 end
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
    end
end
print("PASS " .. flavor .. ": prediction bars follow the frame's shape")
