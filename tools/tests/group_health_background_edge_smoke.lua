-- Ensure the opaque Flat art of health backgrounds does not sample a
-- transparent border. Observe the real bindings without emulating the GPU.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2], "client flavor required")
local World = dofile(root .. "/tools/tests/health_tick_world.lua")
local world = World.New(root, flavor)
local UF, GF = world.UF, world.GF
-- The timer queue of the shared world runs an entry once. Running tickers (the delayed text) stay here.
local tickers = {}
world.env.C_Timer.NewTicker = function(_, callback)
    local ticker = { callback = callback }
    function ticker:Cancel() self.callback = nil end
    tickers[#tickers + 1] = ticker
    return ticker
end
local db = UF.Config.GetDB()
local flat = "Interface\\Buttons\\WHITE8x8"
local custom = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Bars\\MSUF_Lucent_v2.tga"
local methods = world.h.widgets.Methods
local SetTexture = methods.SetTexture
function methods:SetTexture(path, horizontal, vertical, filter, ...)
    self.edgeTestBinding = { path, horizontal, vertical, filter }
    return SetTexture(self, path, horizontal, vertical, filter, ...)
end

local function Check(texture, path, flatHealth, label)
    local args = assert(texture and texture.edgeTestBinding, label .. " did not bind a texture")
    assert(args[1] == path, label .. " bound the wrong source: " .. tostring(args[1]))
    if flatHealth then
        assert(args[2] == "CLAMP" and args[3] == "CLAMP" and args[4] == "NEAREST",
            label .. " sampled the Flat health texture without clamped nearest filtering")
    else
        assert(args[2] == nil and args[3] == nil and args[4] == nil, label .. " changed non-Flat-health texture sampling")
    end
end

db.general.barBackgroundTexture = "Flat"
db.general.barBgFillMode, db.general.barBgColorMode = "missing", "match_health"
db.target.barBackgroundTexture, db.bars.powerBarBgTexture = "Flat", "Flat"
UF.Config.Refresh()
assert(UF.ApplySpec(world.single, UF.Config.GetSpec("target"), "MSUF_APPLY", true))
Check(world.single.hpBarBG, flat, true, "target health background")
world.single.MSUFSpec.health.backgroundTexture = custom
world.core.Bars.ApplyBarBackgroundVisual(world.single)
Check(world.single.hpBarBG, custom, false, "target custom health background")
world.single.MSUFSpec.health.backgroundTexture = flat
world.core.UFBarTextCommon.ApplyBackgrounds(world.single, true, false)
Check(world.single.hpBarBG, flat, true, "target interleaved health backdrop refresh")

local function ApplyGroup(frame, kind, unit, key)
    local conf = GF.GetConf(kind)
    conf.barTextureOverride, conf.barBackgroundTexture = true, key
    conf.barBgFillMode, conf.barBgColorMode = "missing", "match_health"
    conf.powerBarEnabled, conf.powerHeight, conf.deadBgEnabled = true, 5, true
    conf.powerShowTank, conf.powerShowHealer, conf.powerShowDamager = true, true, true
    GF.InvalidateCompiledSpecs(kind)
    assert(UF.ApplySpec(frame, GF.CompileSpec(kind, frame, unit), "MSUF_APPLY", true))
end

local function CheckDeadTint(frame, kind)
    local group = frame.MSUFSpec.group
    local r, g, b, a = frame.hpBarBG:GetVertexColor()
    assert(r == group.deadBgR and g == group.deadBgG and b == group.deadBgB and a == group.deadBgA,
        kind .. " death tint did not own the sampled backdrop")
end

local function CheckGroup(frame, kind, unit)
    ApplyGroup(frame, kind, unit, "Flat")
    local texture = frame.hpBarBG
    Check(texture, flat, true, kind .. " health cold apply")
    Check(frame.powerBarBG, flat, false, kind .. " power background")

    -- The standalone color/texture refresh can rebind an existing texture.
    local health = frame.MSUFSpec.health
    health.backgroundTexture = custom
    world.core.Bars.ApplyBarBackgroundVisual(frame)
    Check(texture, custom, false, kind .. " custom health backdrop refresh")
    health.backgroundTexture = flat
    world.core.UFBarTextCommon.ApplyBackgrounds(frame, true, false)
    Check(texture, flat, true, kind .. " interleaved health backdrop refresh")
    health.backgroundTexture = custom
    world.core.UFBarTextCommon.ApplyBackgrounds(frame, true, false)
    Check(texture, custom, false, kind .. " custom health backdrop apply")
    health.backgroundTexture = flat
    world.core.Bars.ApplyBarBackgroundVisual(frame)
    Check(texture, flat, true, kind .. " Flat health backdrop refresh")

    -- Force the tint to take over on a real health event. Its art is bound
    -- already, even when Match Health would otherwise repaint its tint.
    ApplyGroup(frame, kind, unit, "Flat")
    world.S.dead, world.S.pct = true, 0
    local before = texture.edgeTestBinding
    world:Fire(frame, unit, "UNIT_HEALTH")
    assert(texture.edgeTestBinding == before, kind .. " death tint rebound unchanged art")
    CheckDeadTint(frame, kind)

    world:StartCounting()
    for _ = 1, 6 do world:Fire(frame, unit, "UNIT_HEALTH") end
    local calls = world:StopCounting()
    assert(texture.edgeTestBinding == before and (calls.SetTexture or 0) == 0,
        kind .. " warmed dead health rebound unchanged art")
    CheckDeadTint(frame, kind)

    -- Simulate a native art reset without touching the product cache. Cold
    -- reapply must still restore the asset and its sampler.
    texture:SetTexture(custom)
    ApplyGroup(frame, kind, unit, "Flat")
    Check(texture, flat, true, kind .. " cold reapply after art reset")
    world.S.dead, world.S.pct = false, 0.46
    world:Fire(frame, unit, "UNIT_HEALTH")
    Check(texture, flat, true, kind .. " revived health backdrop")
end

CheckGroup(world.group, "raid", "raid1")
-- The refresh that ends the dead tint paints the bar and no text. Its health
-- sample must not reach the percent text of the next health event, nor the
-- delayed text of a value with a percent.
do
    local S, conf, secrets = world.S, GF.GetConf("raid"), world.Secrets
    local tint, slot, shown, New = conf.deadBgEnabled, conf.textCenter, conf.showHPText, secrets.New
    conf.deadBgEnabled, conf.showHPText = true, true
    local function Roster() world.h:Event("GROUP_ROSTER_UPDATE") end
    local function Show(text)
        conf.textCenter = text
        GF.InvalidateCompiledSpecs("raid")
        GF.RefreshHeaderLayout()
        Roster()
        world.h:RunTimers()
        return assert(GF.FrameForUnit("raid1"))
    end
    -- Dead, back to life in an event that paints no text, then the health event.
    local function Return(frame, refresh)
        S.dead, S.pct = true, 0
        world:Fire(frame, "raid1", "UNIT_HEALTH")
        S.dead, S.pct = false, 1
        refresh()
    end
    local frame = Show("PERCENT")
    local function Flags() world:Fire(frame, "raid1", "UNIT_FLAGS") end
    for _, refresh in ipairs({ function() Roster() world.h:RunTimers() end, Flags }) do
        Return(frame, refresh)
        S.pct = 0.4
        world:Fire(frame, "raid1", "UNIT_HEALTH")
        assert(frame.hpBar.value == 40 and frame.hpTextCenter.text == "40%",
            ("raid1 shows %s%% on the bar and %s as text"):format(tostring(frame.hpBar.value), tostring(frame.hpTextCenter.text)))
    end
    -- If the health event itself clears the tint, its freshly painted fill
    -- must survive color restoration, including an opaque native value.
    for _, protected in ipairs({ false, true }) do
        S.secret = protected
        Return(frame, function()
            assert(frame._msufGFDeadBgState == true, "missing death tint before recovery")
            local write, writes = frame.hpBar.SetValue, 0
            frame.hpBar.SetValue = function(bar, ...)
                writes = writes + 1
                return write(bar, ...)
            end
            local stop = secrets.Watch(root .. "/MidnightSimpleUnitFrames/UnitFrames/Engine/Group/MSUF_UF_Group_Visuals.lua",
                { strict = true })
            world:StartCounting()
            world:Fire(frame, "raid1", "UNIT_HEALTH")
            local calls = world:StopCounting()
            local violations = stop()
            assert(#violations == 0, table.concat(violations, "\n"))
            assert(calls.UnitHealthPercent == (protected and 2 or 1),
                "health recovery resampled the foreground or the missing-health background")
            frame.hpBar.SetValue = write
            assert(frame._msufGFDeadBgState == false, "health recovery kept the death tint")
            assert(writes == 1, "health recovery wrote the fill " .. writes .. " times")
            assert(protected and secrets.IsSecret(frame.hpBar.value) or not protected and frame.hpBar.value == 100,
                "health recovery lost the event's health value")
        end)
    end
    -- Protected health, all events within one wait: every value of the text is younger than the last event.
    local born, count, painted = {}, 0, nil
    secrets.New = function(kind)
        local value = New(kind)
        count = count + 1
        born[value] = count
        return value
    end
    S.secret = true
    frame = Show("CURPERCENT")
    frame.hpTextCenter.SetFormattedText = function(_, _, ...) painted = { ... } end
    Return(frame, Flags)
    local last = count
    world:Fire(frame, "raid1", "UNIT_HEALTH")
    for _, ticker in ipairs(tickers) do if ticker.callback then ticker.callback() end end
    assert(painted and #painted == 2, "raid1 painted no value with a percent")
    for index, value in ipairs(painted) do
        assert((born[value] or 0) > last, "raid1 paints a value from before its last health event: " .. index)
    end
    frame.hpTextCenter.SetFormattedText, secrets.New, S.secret = nil, New, false
    conf.deadBgEnabled, conf.textCenter, conf.showHPText = tint, slot, shown
    GF.InvalidateCompiledSpecs("raid")
    GF.RefreshHeaderLayout()
    world.h:RunTimers()
end
GF.GetConf("party").enabled = true
GF.RefreshHeaderLayout()
world.h:SetRoster({ "player", "party1" })
world.h:Event("GROUP_ROSTER_UPDATE")
world.h:RunTimers()
assert(GF.FrameForUnit("party1"), "party unit was not created")
CheckGroup(GF.FrameForUnit("party1"), "party", "party1")

-- A settings refresh can reuse the same secure header and visual.
do
    local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor)
    local attached = {}
    function h.widgets.Methods:AddMaskTexture(mask) attached[self] = mask end
    function h.widgets.Methods:RemoveMaskTexture(mask)
        if attached[self] == mask then attached[self] = nil end
    end
    local settings, group = h.env.MSUF_DB, h.GF
    settings.bars.slantedBarsEnabled = true
    settings.bars.slantedGroupFrames = true
    settings.bars.roundedFramesEnabled = false
    local party = settings.gf_party
    party.enabled, party.frameBarShape, party.slantedBarDirection = true, "SLANTED", "RIGHT_UP"
    -- Login has already run. Apply the new header settings even on clients that start with Party disabled.
    group.RefreshHeaderLayout("party")
    h:RunTimers()
    h:SetRoster({ "player", "party1" })
    h:Event("GROUP_ROSTER_UPDATE")
    h:RunTimers()
    local frame = assert(group.FrameForUnit("party1"))
    local function CheckMask(suffix)
        for _, tex in ipairs({ assert(frame.hpBar:GetStatusBarTexture()), assert(frame.healthBg) }) do
            local mask = attached[tex]
            assert(suffix and mask and mask.texture:find(suffix, 1, true) or not suffix and not mask,
                "unexpected group mask " .. tostring(mask and mask.texture))
        end
    end
    CheckMask("right_up")
    party.frameBarShape = "SQUARE"
    group.RefreshVisuals("party", group.DIRTY_ALL)
    h:RunTimers()
    CheckMask(nil)
    party.frameBarShape, party.slantedBarDirection = "SLANTED", "BOTH_UP"
    group.RefreshVisuals("party", group.DIRTY_VISUAL)
    h:RunTimers()
    CheckMask("both_up")
end

print(flavor .. " unit, party and raid Flat health backdrop bindings passed")
