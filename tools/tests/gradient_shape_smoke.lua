-- A health or power gradient takes the frame's shape as soon as it is turned on, like the bar it lies on.
--   lua5.1 tools/tests/gradient_shape_smoke.lua <repoRoot> <flavor>
-- One frame's gradient refreshes its bars alone: no shape pass over all frames follows. Square frames are the control, and
-- group frames, whose own apply ends in a shape pass.
local root, flavor = (arg[1] or "."):gsub("/$", ""), arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local RAIL = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\TextureLayers\\msuf_texlayer_midnight_rail.png"
local wrong = {}
local function Put(conf, on, up)
    conf.hlOverride, conf.gradientOverride = true, true
    conf.enableGradient, conf.gradientStrength, conf.gradientDirRight, conf.gradientDirUp = on, 1, true, up
    conf.gradientDirLeft, conf.gradientDirDown = false, false
    conf.enablePowerGradient, conf.powerGradientStrength, conf.powerGradientDirRight = on, 1, true
end
local function Boot(setup)
    local h = Harness.New(root, flavor, { beforeBoot = function(H)
        MenuWorld.ApplyCoreTocMetadata(H.world)
        MenuWorld.InstallNativeUnitInputs(H.world)
        H.env.MAX_BOSS_FRAMES = 5
        local fire = H.Event
        H.Event = function(self, event, ...)
            if event == "PLAYER_LOGIN" then
                self.core.Require("MSUF_EnsureDB", "gradient_shape_smoke")(true)
                setup(self.env.MSUF_DB)
            end
            return fire(self, event, ...)
        end
    end })
    h:RunTimers()
    h:RunDeferred()
    if not h.core.UF.GetFrame("player") then assert(h.core.UF.Factory.SpawnAll()) h:RunDeferred() end
    return h
end
local function Masks(texture) return texture.masks and #texture.masks or 0 end

for _, shape in ipairs({ "ROUNDED", "SLANTED", "FITTED", "SQUARE" }) do
    for _, power in ipairs({ false, true }) do
        local h = Boot(function(db)
            local player = db.player
            player.showPowerBar, player.showPower = power, power
            if shape == "FITTED" then
                player.texLayerEnabled, player.texLayerAnchorTarget = true, "HEALTH_FIT"
                player.texLayerSourceMode, player.texLayerCustomTexturePath = "CUSTOM", RAIL
                player.texLayerIncludePower, player.powerBarDetached = true, false
            elseif shape ~= "SQUARE" then
                player.frameBarShape = shape
            end
            db.bars.slantedBarsEnabled = shape == "SLANTED"
            Put(player, false)
        end)
        local UF, db = h.core.UF, h.env.MSUF_DB
        local frame = assert(UF.GetFrame("player"))
        local where = ("%s %s, power bar %s: "):format(flavor, shape, power and "on" or "off")
        local want = shape == "SQUARE" and 0 or 1
        assert(Masks(frame.hpBar:GetStatusBarTexture()) == want, where .. "the health bar has the wrong shape")
        assert(not (frame.hpGradients and next(frame.hpGradients)), where .. "the gradient was on before the test")
        local passes, notify = 0, UF.Surface.OnVisualChanged
        UF.Surface.OnVisualChanged = function(f, event, ...)
            if f == frame and event == "barGloss" then passes = passes + 1 end
            return notify(f, event, ...)
        end
        local function Gradient(step, on, up, limit)
            Put(db.player, on, up)
            UF.Config.Refresh()
            passes = 0
            assert(h.core.MSUF_UpdateAllBarGradients("player"), where .. "the gradients were not refreshed")
            local stores = { hpGradients = { "right", up and "up" or nil }, powerGradients = power and { "right" } or {} }
            for store, directions in pairs(stores) do
                for _, direction in ipairs(directions) do
                    local texture = assert(frame[store][direction], where .. store .. " " .. direction .. " is missing")
                    assert(texture:IsShown() == on, where .. step .. ": " .. store .. " " .. direction .. " is not " .. (on and "on" or "off"))
                    if Masks(texture) ~= want then
                        wrong[#wrong + 1] = ("%s%s: %s %s has %d masks, its bar %d"):format(where, step, store, direction, Masks(texture), want)
                    end
                end
            end
            if passes ~= limit then wrong[#wrong + 1] = ("%s%s: %d shape passes, not %d"):format(where, step, passes, limit) end
        end
        Gradient("first direction", true, false, power and 2 or 1)
        Gradient("second direction", true, true, 1)
        Gradient("the same again", true, true, 0)
        Gradient("off", false, true, 0)
        Gradient("on again", true, true, 0)
    end
end

for _, rounded in ipairs({ true, false }) do
    local h = Boot(function(db)
        db.bars.roundedFramesEnabled = rounded
        db.gf_raid.enabled = true
        Put(db.gf_raid, false)
    end)
    h:SetRaid(5)
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunDeferred()
    local passes, notify = 0, h.core.UF.Surface.OnVisualChanged
    h.core.UF.Surface.OnVisualChanged = function(f, event, ...)
        if f and event == "barGloss" then passes = passes + 1 end
        return notify(f, event, ...)
    end
    Put(h.env.MSUF_DB.gf_raid, true)
    h.GF.InvalidateCompiledSpecs()
    assert(h.core.MSUF_UpdateAllBarGradients("raid"), flavor .. ": the raid gradients were not refreshed")
    h:RunDeferred()
    local frame = assert(h.GF.FrameForUnit("raid1"))
    local texture = assert(frame.health._msufGFGrads and frame.health._msufGFGrads.right, flavor .. ": the raid has no gradient")
    assert(texture:IsShown() and Masks(texture) == (rounded and 1 or 0) and Masks(frame.health:GetStatusBarTexture()) == Masks(texture),
        flavor .. ": a raid gradient has another shape than its bar")
    assert(passes == 0, flavor .. ": a raid frame ran a second shape pass")
end
assert(#wrong == 0, "\n  " .. table.concat(wrong, "\n  "))
print("PASS " .. flavor .. ": gradients follow the frame's shape")
