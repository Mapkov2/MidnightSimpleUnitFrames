local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = assert(arg[2])
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    MenuWorld.InstallNativeUnitInputs(harness.world)
    local env = harness.env
    env.MAX_BOSS_FRAMES = 5
    env.STAGGER_YELLOW_TRANSITION, env.STAGGER_RED_TRANSITION = .3, .6
    env.SPEC_MONK_BREWMASTER, env.SPEC_MONK_WINDWALKER = 1, 3
    local power = env.Enum.PowerType
    env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    env.C_SpecializationInfo.GetSpecialization = function() return 2 end
    env.UnitPowerType = function() return power.Energy, "ENERGY" end
    local unitPower = env.UnitPower
    env.UnitPower = function(unit, kind, ...)
        if kind == power.ComboPoints then
            harness.comboReads = (harness.comboReads or 0) + 1
        end
        return unitPower(unit, kind, ...)
    end
    env.UnitPowerMax = function(_, kind) return kind == power.ComboPoints and 7 or 100 end
    env.GetUnitChargedPowerPoints = function() return { 2 } end
    harness.physicalHeight = 1024
    env.GetPhysicalScreenSize = function() return 1920, harness.physicalHeight end
end })
local surface = assert(h.core.UF.PreviewSurfaces.ClassPower)
local bars = {
    showClassPower = true, classPowerHeight = 10, classPowerWidthMode = "custom",
    classPowerWidth = 209.3, classPowerGap = 1, classPowerTickWidth = 1,
    classPowerShape = "BAR", classPowerOutline = 0,
}
local scene = {
    root = { parent = h.env.UIParent },
    opts = { scale = 0.9, sample = { class = "ROGUE", spec = 1, maximum = 7, bars = bars } },
}
scene.frame = surface.Create(scene)
local cp = scene.CP
local PixelSize = h.core.Require("MSUF_GetPhysicalPixelSize", "class resources pip test")

local function Pixels(value)
    local pixels = value / PixelSize(cp.container, 1)
    local nearest = math.floor(pixels + 0.5)
    assert(math.abs(pixels - nearest) < 0.000001, ("off-grid geometry: %.6f pixels"):format(pixels))
    return nearest
end

local function CheckPips(count, expectedWidth, expectedGap, start, trailing, tickWidth, minWidth, maxWidth)
    assert(cp.currentMax == count, "unexpected number of pips")
    assert(Pixels(cp.container:GetWidth()) == expectedWidth, "unexpected container width")
    local endX = start
    for i = 1, count do
        local bar = cp.bars[i]
        local point, anchor, relativePoint, x = bar:GetPoint()
        local side = bars.classPowerFillReverse and "TOPRIGHT" or "TOPLEFT"
        assert(point == side and anchor == cp.container and relativePoint == side, "pip anchor changed")
        local offset, width = Pixels(math.abs(x)), Pixels(bar:GetWidth())
        assert(offset == endX, ("pip %d has an uneven gap"):format(i))
        assert(width >= minWidth and width <= maxWidth, "pip consumed an uneven share of the row")
        assert((bar:GetReverseFill() == true) == (bars.classPowerFillReverse == true),
            ("pip %d of a row from the %s fills from the other side"):format(i, bars.classPowerFillReverse and "right" or "left"))
        endX = offset + width
        local tick = cp.ticks[i]
        if i < count then
            if tickWidth > 0 then
                local tickSide, tickAnchor, tickRelative, tickOffset = tick:GetPoint()
                assert(tick:IsShown() and Pixels(tick:GetWidth()) == tickWidth, "unexpected separator width")
                assert(tickSide == side and tickAnchor == cp.container and tickRelative == side, "separator anchor changed")
                assert(Pixels(math.abs(tickOffset)) == endX + math.floor((expectedGap - tickWidth) / 2),
                    "separator shifted inside the gap")
            else
                assert(not tick:IsShown(), "unexpected separator")
            end
            endX = endX + expectedGap
        end
    end
    assert(endX == expectedWidth - trailing, "last pip does not reach the expected edge")
end

-- Seven rectangular pips occupy 251 pixels including six identical dividers.
-- Reverse mirrors the same grid. Reducing the gap allows adjacent pips to meet.
for _, reverse in ipairs({ false, true }) do
    bars.classPowerFillReverse = reverse
    surface.Paint(scene)
    CheckPips(7, 251, 2, 0, 0, 1, 34, 35)
end
bars.classPowerFillReverse, bars.classPowerGap, bars.classPowerTickWidth = false, 0, 0
surface.Paint(scene)
CheckPips(7, 251, 0, 0, 0, 0, 35, 36)

-- The second effective scale has a different pixel budget. This also
-- exercises centering an odd amount of spare space and reversing the row.
scene.opts.scale = 0.75
bars.classPowerShape, bars.classPowerGap, bars.classPowerTickWidth = "CIRCLE", 1, 4
for _, alignment in ipairs({ "LEFT", "CENTER", "RIGHT" }) do
    bars.classPowerShapeAlign = alignment
    local left = alignment == "LEFT" and 0 or (alignment == "RIGHT" and 133 or 67)
    for _, reverse in ipairs({ false, true }) do
        bars.classPowerFillReverse = reverse
        surface.Paint(scene)
        local right = 133 - left
        CheckPips(7, 209, 1, reverse and right or left, reverse and left or right, 0, 10, 10)
    end
end

bars.classPowerWidthMode, bars.classPowerGap = "auto_pips", 3
surface.Paint(scene)
CheckPips(7, 88, 3, 0, 0, 0, 10, 10)

-- Following the player must round its measured width once, on the pixel grid.
scene.opts.scale, scene.opts.playerWidth = 0.9, 209.3
bars.classPowerShape, bars.classPowerWidthMode = "BAR", "player"
bars.classPowerGap, bars.classPowerTickWidth = 1, 1
surface.Paint(scene)
CheckPips(7, 251, 2, 0, 0, 1, 34, 35)

-- Cooldown Manager supplies a fractional width in layout units. The
-- physical width stays the same when the protected anchor is frozen.
scene.opts.scale = 1.25
bars.classPowerWidthMode, bars.classPowerFillReverse = "cooldown", false
scene.opts.cooldowns = { EssentialCooldownViewer = { width = 209.4 } }
surface.Paint(scene)
CheckPips(7, 349, 4, 0, 0, 2, 46, 47)
scene.opts.cooldowns.EssentialCooldownViewer.width = 300
h.widgets:SetCombat(true)
surface.Paint(scene)
CheckPips(7, 349, 4, 0, 0, 2, 46, 47)
h.widgets:SetCombat(false)

-- A single-icon provider near the old 30-unit cutoff stays eligible.
scene.opts.cooldowns.EssentialCooldownViewer.width = 29.6
surface.Paint(scene)
CheckPips(7, 49, 4, 0, 0, 2, 3, 4)
scene.opts.cooldowns.EssentialCooldownViewer.width = 300
h.widgets:SetCombat(true)
surface.Paint(scene)
CheckPips(7, 49, 4, 0, 0, 2, 3, 4)
h.widgets:SetCombat(false)

bars.classPowerWidthMode, bars.classPowerWidth = "custom", 207.8
for _, height in ipairs({ 768, 1080, 1440 }) do
    h.physicalHeight = height
    scene.opts.scale = height == 768 and 0.85 or 1.1
    local pixel = 768 / height / scene.opts.scale
    local rowPixels = math.floor(bars.classPowerWidth / pixel + 0.5)
    local tickPixels = math.floor(1 / pixel + 0.5)
    for count = 1, 10 do
        scene.opts.sample.maximum = count
        surface.Paint(scene)
        local average = (rowPixels - (count - 1) * 2 * tickPixels) / count
        CheckPips(count, rowPixels, 2 * tickPixels, 0, 0, tickPixels, math.floor(average), math.ceil(average))
    end
end
h.physicalHeight = 1024
bars.classPowerWidth = 209.3

-- The real display event must redistribute the existing runtime pips.
if flavor == "Mainline" or flavor == "Forever" then
    h:RunTimers()
    local env = h.env
    local player = env.CreateFrame("Frame", nil, env.UIParent)
    player:SetSize(209.3, 30)
    h.UF.frames.player = player
    h.UF.frameList[#h.UF.frameList + 1] = player
    env.UIParent:SetScale(0.9)
    local liveBars = h.UF.Config.GetDB().bars
    for key, value in pairs(bars) do liveBars[key] = value end
    liveBars.classPowerWidthMode, liveBars.classPowerFillReverse = "custom", false
    liveBars.showChargedComboPoints = true
    local refresh = h.core.Require("MSUF_ClassPower_Refresh", "class resources pip test")
    refresh()
    local container
    for _, frame in ipairs(h.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then container = frame break end
    end
    assert(container and container:IsShown(), "runtime resource row missing")
    local liveCP = { container = container, currentMax = 7, bars = {}, ticks = {} }
    for _, child in ipairs({ container:GetChildren() }) do
        if child:GetObjectType() == "StatusBar" then liveCP.bars[#liveCP.bars + 1] = child end
    end
    for _, region in ipairs({ container:GetRegions() }) do
        if region:GetDrawLayer() == "OVERLAY" then liveCP.ticks[#liveCP.ticks + 1] = region end
    end
    assert(#liveCP.bars >= 7 and #liveCP.ticks >= 6, "runtime pip pool missing")
    cp, bars = liveCP, liveBars
    CheckPips(7, 251, 2, 0, 0, 1, 34, 35)
    local charged = liveCP.bars[2]._bg
    local r, g, b, a = charged:GetVertexColor()
    if flavor == "Mainline" then assert(a == 1, "charged pip fixture was not active") end
    env.UIParent:SetScale(0.75)
    h:Event("UI_SCALE_CHANGED")
    CheckPips(7, 209, 2, 0, 0, 1, 28, 29)
    local rr, gg, bb, aa = charged:GetVertexColor()
    assert(rr == r and gg == g and bb == b and aa == a, "display relayout changed the resource paint")

    liveBars.classPowerIndependentVisibility = true
    refresh()
    assert(container:GetParent() ~= player, "independent visibility did not reparent the row")
    env.MSUF_ApplyMsufScale(1.25)
    h:RunTimers()
    assert(container:GetEffectiveScale() == player:GetEffectiveScale(), "independent row missed the MSUF frame scale")
    CheckPips(7, 262, 2, 0, 0, 1, 35, 36)

    -- Combat begins after SetScale but before its coalesced reanchor.
    env.MSUF_ApplyMsufScale(1.1)
    h:EnterCombat()
    h:RunTimers()
    h:LeaveCombat()
    h:RunTimers()
    assert(container:GetEffectiveScale() == player:GetEffectiveScale(), "deferred scale was not replayed after combat")
    CheckPips(7, 230, 2, 0, 0, 1, 31, 32)

    local reads = h.comboReads
    container.IsProtected = function() return true end
    h.widgets:SetCombat(true)
    local resize = h.core.Require("MSUF_ClassPower_RefreshLayout", "class resources pip test")
    resize(true)
    assert(h.comboReads == reads, "refused protected relayout still repainted")
    h.widgets:SetCombat(false)
    container.IsProtected = nil

    -- Empowered combo points: the fill and the empty background are styled
    -- separately. Profiles without the custom mode keep the darkened fill.
    if flavor == "Mainline" then
        local function Near(x, y) return math.abs(x - y) < 1e-6 end
        local db = h.UF.Config.GetDB()
        db.general = db.general or {}
        local general = db.general
        local invalidate = h.core.Require("MSUF_ClassPower_InvalidateColors", "class resources pip test")
        local chargedPip = liveCP.bars[2]
        local function Background() return chargedPip._bg:GetVertexColor() end
        local br, bgc, bb, ba = Background()
        assert(Near(br, .27) and Near(bgc, .09) and Near(bb, .36) and ba == 1,
            "the default empowered background is no longer the darkened fill")
        general.classPowerBgColorOverrides = general.classPowerBgColorOverrides or {}
        general.classPowerBgColorOverrides.CHARGED = { .1, .2, .3 }
        refresh()
        br, bgc, bb, ba = Background()
        assert(Near(br, .27) and ba == 1, "a stored background without the custom mode changed an old profile")
        liveBars.chargedComboPointBgMode, liveBars.chargedComboPointBgAlpha = "custom", .5
        refresh()
        br, bgc, bb, ba = Background()
        assert(Near(br, .1) and Near(bgc, .2) and Near(bb, .3) and Near(ba, .5), "the custom empowered background was ignored")
        general.classPowerColorOverrides = general.classPowerColorOverrides or {}
        general.classPowerColorOverrides.CHARGED = { .9, .8, .7 }
        invalidate()
        local fr, fg, fb = chargedPip:GetStatusBarColor()
        br, bgc, bb, ba = Background()
        assert(Near(fr, .9) and Near(fg, .8) and Near(fb, .7), "the empowered fill color was not applied")
        assert(Near(br, .1) and Near(ba, .5), "changing the empowered fill moved the custom background")
        general.classPowerBgColorOverrides.CHARGED = nil
        refresh()
        br, bgc, bb, ba = Background()
        assert(Near(br, .405) and Near(bgc, .36) and Near(bb, .315) and Near(ba, .5),
            "custom mode without a background color must darken the fill at its own opacity")
        liveBars.chargedComboPointBgMode, liveBars.chargedComboPointBgAlpha = nil, nil
        general.classPowerColorOverrides.CHARGED = nil
        invalidate()
        br, bgc, bb, ba = Background()
        assert(Near(br, .27) and ba == 1, "resetting empowered styling did not restore the default")

        -- The menu sample paints through the same compiler.
        scene.opts.sample.charged, scene.opts.sample.count = { [5] = true }, 3
        scene.opts.sample.bars.chargedComboPointBgMode, scene.opts.sample.bars.chargedComboPointBgAlpha = "custom", .25
        general.classPowerBgColorOverrides.CHARGED = { .4, .5, .6 }
        surface.Paint(scene)
        local sr, sg, sb, sa = scene.CP.bars[5]._bg:GetVertexColor()
        assert(Near(sr, .4) and Near(sg, .5) and Near(sb, .6) and Near(sa, .25), "the preview missed the empowered background")
        scene.opts.sample.bars.chargedComboPointBgMode = nil
        surface.Paint(scene)
        sr, sg, sb, sa = scene.CP.bars[5]._bg:GetVertexColor()
        assert(Near(sr, .27) and sa == 1, "the preview default differs from the runtime default")
        general.classPowerBgColorOverrides.CHARGED = nil
        scene.opts.sample.charged, scene.opts.sample.bars.chargedComboPointBgAlpha = nil, nil

        -- Colors page: the Empowered / Charged background writers change the
        -- color only; the mode stays with its own control, so a color cancel or
        -- undo that restores the RGB cannot leave the custom mode behind.
        local Slice = assert(loadfile(root .. "/.github/scripts/msuf_source_slice.lua"))()
        local pagePath = root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Model/MSUF_Menu2_Model_Colors_Resources.lua"
        local pageSource = Slice.Read(pagePath)
        local chunk = "local MSUF, G, Bars, TableRGB, GetClassPowerRGB, EnsureClassPowerOverrides, ApplyClassPowerColors = ...\n"
            .. Slice.Table(pageSource, "local CHARGED_BG_DEFAULTS", pagePath) .. "\n"
            .. Slice.Function(pageSource, "local function ClassPowerBgDefaultRGB", pagePath) .. "\n"
            .. Slice.Function(pageSource, "local function GetClassPowerBgRGB", pagePath) .. "\n"
            .. Slice.Function(pageSource, "local function SetClassPowerBgRGB", pagePath) .. "\n"
            .. Slice.Function(pageSource, "local function ResetClassPowerRGB", pagePath) .. "\n"
            .. "return GetClassPowerBgRGB, SetClassPowerBgRGB, ResetClassPowerRGB\n"
        local menuBars, menuGeneral, applied = { chargedComboPointBgAlpha = .4 }, { classPowerColorOverrides = {}, classPowerBgColorOverrides = {} }, 0
        local function TableRGB(source, key, r, g, b)
            local value = type(source) == "table" and source[key]
            if type(value) == "table" then return value[1], value[2], value[3] end
            return r, g, b
        end
        local GetBg, SetBg, ResetColor = assert(loadstring(chunk))({ ClassPowerColors = h.core.ClassPowerColors },
            function() return menuGeneral end, function() return menuBars end, TableRGB,
            function() return .6, .2, .8 end, function() return menuGeneral end, function() applied = applied + 1 end)
        local gr, gg, gb = GetBg("CHARGED")
        assert(Near(gr, .27) and Near(gg, .09) and Near(gb, .36), "the Colors page hides the darkened default background")
        SetBg("CHARGED", .1, .2, .3)
        assert(menuBars.chargedComboPointBgMode == nil and applied == 1 and menuGeneral.classPowerBgColorOverrides.CHARGED[2] == .2,
            "choosing a background color changed the empowered background mode")
        ResetColor("CHARGED", true)
        assert(menuBars.chargedComboPointBgMode == nil and menuGeneral.classPowerBgColorOverrides.CHARGED == nil,
            "resetting the background changed the empowered background mode")
        local contextPath = root .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/Model/MSUF_Menu2_Model_Colors_Context.lua"
        local contextSource = Slice.Read(contextPath)
        local stored = contextSource:match('ContextFactory%("class_power%.current".-ContextStoredState%(Bars, (%b{})')
        assert(stored and stored:find('"chargedComboPointBgMode"', 1, true),
            "the class resource color context snapshot misses the empowered background mode")
    end
end

-- Exercise the shared Brewmaster painter, including a change from public
-- to restricted inputs and back without recreating the text region.
if flavor == "Mainline" then
    local secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local spec = { class = "MONK", spec = 1, primaryPower = 3, maximum = 1000, count = 126,
        bars = { showClassPower = true, showStagger = true, classPowerShowText = true,
            classPowerHeight = 8, classPowerWidthMode = "player", classPowerTextMode = "STAGGER_PERCENT" } }
    local monk = { root = { parent = h.env.UIParent }, opts = { sample = spec, playerWidth = 279 } }
    monk.frame = surface.Create(monk)
    local current, maximum = 126, 1000
    monk.env.UnitStagger = function() return current end
    monk.env.UnitHealthMax = function() return maximum end
    monk.env.NotSecret = function(v) return not secrets.IsSecret(v) end
    surface.Paint(monk)
    local text = assert(monk.CP.text)
    assert(text:GetText() == "13%", "Stagger must show rounded percent of maximum health, got " .. tostring(text:GetText()))
    current = 1120
    surface.Tick(monk)
    assert(text:GetText() == "112%", "Stagger above maximum health was capped")
    local stop = secrets.Watch(root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_Modes.lua", { strict = true })
    current = secrets.New()
    surface.Tick(monk)
    assert(not text:IsShown(), "restricted Stagger retained a stale percent")
    current, maximum = 400, secrets.New()
    surface.Tick(monk)
    assert(not text:IsShown(), "restricted maximum health retained a stale percent")
    local violations = stop()
    assert(#violations == 0, table.concat(violations, "\n"))
    maximum = 1000
    surface.Tick(monk)
    assert(text:IsShown() and text:GetText() == "40%")
    maximum = 0
    surface.Tick(monk)
    assert(not text:IsShown(), "invalid maximum reported a bogus Stagger percentage")
    maximum = 1000
    spec.bars.classPowerTextMode = "AUTO"
    surface.Paint(monk)
    assert(text:GetText() == "400", "automatic Stagger no longer shows the amount")
end

-- A specialization change paints the new resource with its own media at once, from a bar to pips and back.
if flavor == "Mainline" then
    local spec = 3
    local world = Harness.New(root, flavor, { beforeBoot = function(harness)
        MenuWorld.InstallNativeUnitInputs(harness.world)
        local env = harness.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitClass = function() return "Warrior", "WARRIOR", 1 end
        env.C_Secrets = { ShouldAurasBeSecret = function() return false end }
        env.C_Spell.GetSpellMaxCumulativeAuraApplications = function() return 18 end
        env.C_SpecializationInfo.GetSpecialization = function() return spec end
        env.UnitHasVehicleUI = function() return false end
    end })
    local warriorBars = world.UF.Config.GetDB().bars
    warriorBars.showSweepingStrikes = true
    local auras = world.core.Require("MSUF_Auras3", "class resources media test")
    auras.CreateClassPowerAuraSensor = function(parent, _, _, init)
        local button = world.env.CreateFrame("Button", nil, parent)
        button.SetApplicationBar, button.SetApplicationCount = function() end, function() end
        button.ClearApplicationCount, button.CanBeAccessedInContext = function() end, function() return true end
        init(button)
        return { SetEnabled = function() end }
    end
    assert(world.UF.Factory.SpawnAll())
    world:Event("PLAYER_ENTERING_WORLD")
    world:RunDeferred()
    local fullRefresh = world.core.Require("MSUF_ClassPower_Refresh", "class resources media test")
    local function Media(why)
        for _, bar in ipairs(world.widgets.frames) do
            local parent = bar:GetParent()
            if parent and parent:GetName() == "MSUF_ClassPowerContainer" and bar:GetObjectType() == "StatusBar"
                and bar:IsShown() and bar._msufCPTexturePath then
                return bar._msufCPTexturePath .. " on " .. tostring(bar._bg._msufCPTexturePath)
            end
        end
        error(why .. ": no class resource bar shown")
    end
    for _, case in ipairs({ { "CIRCLE", 2 }, { "HEX", 2 }, { "DIAMOND", 1 }, { "BAR", 2 }, { "CIRCLE", 1 } }) do
        local why = ("Warrior %s, specialization %d"):format(case[1], case[2])
        warriorBars.classPowerShape, spec = case[1], 3
        fullRefresh()
        for _, target in ipairs({ case[2], 3 }) do
            spec = target
            world.world:FireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
            world:RunDeferred()
            local shown = Media(why)
            fullRefresh()
            assert(shown == Media(why), ("%s to %d: shows %s until a reload, wants %s"):format(why, target, shown, Media(why)))
        end
    end
    assert(#world.eventErrors == 0, world.eventErrors[1])
end

-- A Player Health bar at the width of the class resource or of Player Power follows a source that grows or shrinks.
if flavor == "Mainline" then
    local maximum = 5
    local world = Harness.New(root, flavor, { beforeBoot = function(harness)
        MenuWorld.InstallNativeUnitInputs(harness.world)
        local env = harness.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitClass = function() return "Rogue", "ROGUE", 4 end
        env.UnitPowerType = function() return 3, "ENERGY" end
        env.UnitPowerMax = function(_, kind) return kind == 4 and maximum or 100 end
        env.UnitPower = function(_, kind) return kind == 4 and 2 or 50 end
        env.UnitHealth, env.UnitHealthMax = function() return 50 end, function() return 100 end
    end })
    local rogueBars = world.UF.Config.GetDB().bars
    rogueBars.playerHPBarEnabled, rogueBars.classPowerShape, rogueBars.classPowerWidthMode = true, "CIRCLE", "auto_pips"
    rogueBars.classPowerHeight, rogueBars.classPowerGap = 20, 4
    assert(world.UF.Factory.SpawnAll())
    world:Event("PLAYER_ENTERING_WORLD")
    world:RunDeferred()
    local row
    for _, frame in ipairs(world.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then row = frame break end
    end
    local health = world.UF.PlayerHP.State.frame
    local fullRefresh = world.core.Require("MSUF_ClassPower_Refresh", "class resources width test")
    local writes, setSize = 0, health.SetSize
    health.SetSize = function(...) writes = writes + 1 return setSize(...) end
    local function MaximumChanged() world.world:FireEvent("UNIT_MAXPOWER", "player", "COMBO_POINTS") world:RunDeferred() end
    local function TalentsChanged()
        world.world:FireEvent("TRAIT_CONFIG_UPDATED", 1)
        world.world:FireEvent("PLAYER_TALENT_UPDATE")
        world:RunDeferred()
    end
    local function Width(expected, why)
        assert(row:GetWidth() == expected and health:GetWidth() == expected,
            ("%s: resource %s, health %s, wants %d"):format(why, row:GetWidth(), health:GetWidth(), expected))
    end
    Width(116, "5 combo points")
    for _, change in ipairs({ { MaximumChanged, "UNIT_MAXPOWER" }, { TalentsChanged, "talents" } }) do
        maximum = 7
        change[1]()
        Width(164, "7 combo points after " .. change[2])
        maximum = 5
        change[1]()
        Width(116, "back to 5 combo points after " .. change[2])
    end
    writes = 0
    MaximumChanged()
    assert(writes == 0, "an unchanged maximum resized the health bar")
    -- In combat the health bar waits for the end of the fight.
    world:EnterCombat()
    maximum = 7
    MaximumChanged()
    assert(health:GetWidth() == 116, "the health bar was resized in combat")
    world:LeaveCombat()
    world:RunDeferred()
    Width(164, "7 combo points after combat")
    -- A width of its own does not follow.
    rogueBars.playerHPBarWidthMode, rogueBars.playerHPBarWidth = "custom", 90
    fullRefresh()
    maximum, writes = 5, 0
    MaximumChanged()
    assert(row:GetWidth() == 116 and health:GetWidth() == 90 and writes == 0, "a custom health bar width followed the resource")
    -- At the width of the detached Player Power bar it follows that bar, whatever moved it: the class resource it matches or a
    -- cooldown row.
    local UF, player = world.UF, world.UF.Config.GetDB().player
    world.env.MSUF_ClassPowerContainer = row -- the client publishes a named frame; the harness does not
    rogueBars.playerHPBarWidthMode = "power"
    player.showPowerBar, player.powerBarDetached = true, true
    player.detachedPowerBarSyncClassPower, player.detachedPowerBarAnchorToClassPower = true, true
    UF.Config.Refresh()
    assert(UF.Apply("player"))
    fullRefresh()
    local power = UF.frames.player.targetPowerBar
    local function PowerWidth(expected, why)
        assert(power:GetWidth() == expected and health:GetWidth() == expected,
            ("%s: Player Power %s, health %s, wants %d"):format(why, power:GetWidth(), health:GetWidth(), expected))
    end
    PowerWidth(116, "matched width, 5 combo points")
    maximum = 7
    MaximumChanged()
    PowerWidth(164, "matched width, 7 combo points")
    writes = 0
    MaximumChanged()
    assert(writes == 0, "an unchanged Player Power width resized the health bar")
    local viewer = world.env.CreateFrame("Frame", "EssentialCooldownViewer", world.env.UIParent)
    viewer:SetSize(210, 30)
    viewer:Show()
    world.env.EssentialCooldownViewer = viewer
    rogueBars.detachedPowerBarWidthMode = "cooldown"
    UF.Config.Refresh()
    assert(UF.Apply("player"))
    PowerWidth(210, "cooldown row")
    viewer:SetWidth(250)
    assert(UF.Elements.Power.RefreshDetachedExternalWidth(UF.frames.player, "EssentialCooldownViewer"))
    PowerWidth(250, "wider cooldown row")
    -- Back in the frame, the bar has the frame's width: the client answers it from the two anchors, the harness the last write.
    local written, frame = power.GetWidth, UF.frames.player
    power.GetWidth = function(self) return self:GetNumPoints() == 2 and frame:GetWidth() or written(self) end
    player.powerBarDetached = false
    UF.Config.Refresh()
    assert(UF.Apply("player"))
    PowerWidth(frame:GetWidth(), "attached to the frame again")
    writes = 0
    assert(UF.Apply("player"))
    assert(writes == 0, "an attached power bar resized the health bar without a new width")
    player.powerBarDetached = true
    UF.Config.Refresh()
    assert(UF.Apply("player"))
    PowerWidth(250, "detached again")
    assert(#world.eventErrors == 0, world.eventErrors[1])
end

-- The shared bar texture, font colour and power colours reach every class resource bar when the menu writes them.
do
    local world = Harness.New(root, flavor, { beforeBoot = function(harness)
        MenuWorld.InstallNativeUnitInputs(harness.world)
        local env = harness.env
        local power = env.Enum.PowerType
        env.MAX_BOSS_FRAMES = 5
        env.UnitClass = function() return "Druid", "DRUID", 11 end
        env.GetShapeshiftFormID = function() return harness.casterForm and 0 or 1 end
        env.UnitPowerType = function()
            if harness.casterForm then return power.Mana, "MANA" end
            return power.Energy, "ENERGY"
        end
        env.UnitPowerMax = function(_, kind) return kind == power.ComboPoints and 5 or 100 end
        env.UnitPower = function(_, kind) return kind == power.ComboPoints and 3 or 50 end
        env.GetComboPoints = function() return 3 end
        env.UnitHasPowerType = function() return true end
        env.UnitHasVehicleUI = function() return false end
        env.UnitExists = function(unit) return unit == "player" or unit == "target" end
        env.UnitHealth, env.UnitHealthMax = function() return 50 end, function() return 100 end
    end })
    local db = world.UF.Config.GetDB()
    local general, druidBars = db.general, db.bars
    druidBars.showClassPower, druidBars.showTargetClassPower, druidBars.classPowerShowText = true, true, true
    druidBars.showAltMana, druidBars.playerHPBarEnabled, druidBars.playerHPBarColorMode = true, true, "GLOBAL"
    db.target.rangeFadeEnabled = false -- its poll would never let RunDeferred finish
    assert(world.UF.Factory.SpawnAll())
    world:Event("PLAYER_ENTERING_WORLD")
    world:RunDeferred()
    local function Named(name)
        for _, frame in ipairs(world.widgets.frames) do if frame:GetName() == name then return frame end end
        error(name .. " is missing", 2)
    end
    local function Within(region, host)
        while region and region ~= host do region = region:GetParent() end
        return region ~= nil
    end
    local function Bar(host)
        for _, frame in ipairs(world.widgets.frames) do
            if frame:GetObjectType() == "StatusBar" and frame:IsShown() and Within(frame, host) then return frame end
        end
        error("no bar shown", 2)
    end
    local function Count(host)
        for _, frame in ipairs(world.widgets.frames) do
            for _, region in ipairs({ frame:GetRegions() }) do
                if region:GetObjectType() == "FontString" and tostring(region:GetText()) == "3" and Within(frame, host) then return region end
            end
        end
        error("no count shown", 2)
    end
    local resource, unitFrame = Named("MSUF_ClassPowerContainer"), world.UF.GetFrame("player")
    local onTarget = assert(resource._cpTarget, "no copy on the Target frame")
    local look = { ["class resource"] = Bar(resource), ["class resource on Target"] = Bar(onTarget), count = Count(resource),
        ["count on Target"] = Count(onTarget), ["Alternative Mana"] = Bar(Named("MSUF_AltManaContainer")),
        ["Player Health bar"] = Bar(Named("MSUF_ClassPowerPlayerHealthBar")) }
    local function Expect(why, want, read, ...)
        for _, name in ipairs({ ... }) do
            local shown = read(look[name])
            assert(shown == want, ("%s: %s keeps %s, wants %s"):format(why, name, tostring(shown), want))
        end
    end
    local function Color(r, g, b) return ("%.2f %.2f %.2f"):format(r, g, b) end
    local function Fill(bar) return Color(bar:GetStatusBarColor()) end
    local function TextColor(text) return Color(text:GetTextColor()) end
    local function Texture(bar) return bar:GetStatusBarTexture():GetTexture() end
    local service = world.core.ApplyService
    general.barTexture = "Solid"
    service.RequestBars("MSUF2_BARS")
    world:RunDeferred()
    Expect("Bar textures", Texture(unitFrame.hpBar), Texture, "class resource", "class resource on Target", "Alternative Mana",
        "Player Health bar")
    world.core._colorsAPI.SetGlobalFontColor(.21, .43, .65)
    world:RunDeferred()
    Expect("Global font colour", "0.21 0.43 0.65", TextColor, "count", "count on Target")
    general.powerColorOverrides = { MANA = { .9, .1, .4 } }
    service.RequestColors("MSUF2_COLORS")
    world:RunDeferred()
    Expect("Mana colour", "0.90 0.10 0.40", Fill, "Alternative Mana")
    general.powerColorMode = "class"
    service.RequestColors("MSUF2_COLORS")
    world:RunDeferred()
    Expect("Power bar color by class", Fill(unitFrame.targetPowerBar), Fill, "class resource", "class resource on Target", "Alternative Mana")
    -- A bar that was hidden meanwhile, and every bar after a profile change, comes up in the texture in use.
    local function Shift(caster)
        world.casterForm = caster
        world:Event("UPDATE_SHAPESHIFT_FORM")
        world:Event("UNIT_DISPLAYPOWER", "player")
        world:RunDeferred()
    end
    Shift(true)
    assert(not Named("MSUF_AltManaContainer"):IsShown(), "Alternative Mana shows in caster form")
    general.barTexture = "MSUF Lucent"
    service.RequestBars("MSUF2_BARS")
    Shift(false)
    local lucent = Texture(unitFrame.hpBar)
    Expect("Bar textures changed in caster form", lucent, Texture, "class resource", "class resource on Target", "Alternative Mana",
        "Player Health bar")
    world.env.MSUF_GlobalDB.profiles.Other = world.env.CopyTable(world.env.MSUF_DB)
    world.env.MSUF_GlobalDB.profiles.Other.general.barTexture = "Blizzard"
    assert(world.env.MSUF_SwitchProfile("Other"))
    world:RunDeferred()
    assert(Texture(unitFrame.hpBar) ~= lucent, "the Player frame keeps the texture of the old profile")
    Expect("Profile change", Texture(unitFrame.hpBar), Texture, "class resource", "class resource on Target", "Alternative Mana",
        "Player Health bar")
    assert(#world.eventErrors == 0, world.eventErrors[1])
end

-- Fill right-to-left: a resource that is one bar fills from its right edge, and its marks and the Ironfur cast markers stay at the
-- end of the fill, on the Player and on the Target copy. Forever, TBC and Vanilla have combo points only (CheckPips above).
local function CheckSingleBar(case)
    local env, now, groups = nil, 100, {}
    local world = Harness.New(root, flavor, { beforeBoot = function(harness)
        MenuWorld.InstallNativeUnitInputs(harness.world)
        env = harness.env
        local animations = harness.widgets.Methods.CreateAnimationGroup
        harness.widgets.Methods.CreateAnimationGroup = function(...)
            groups[#groups + 1] = animations(...)
            return groups[#groups]
        end
        env.MAX_BOSS_FRAMES = 5
        env.GetTime = function() return now end
        env.UnitClass = function() return case.class, case.class, case.classID end
        env.UnitHasVehicleUI = function() return false end
        env.UnitPowerType = function() return case.primary or 0, case.primary and "RAGE" or "MANA" end
        env.UnitPowerMax = function() return 100 end
        env.UnitPower = function() return 30 end
        env.C_SpecializationInfo.GetSpecialization = function() return case.spec end
    end })
    for unit, width in pairs({ player = 200, target = 114 }) do
        world.UF.frames[unit] = env.CreateFrame("Frame", nil, env.UIParent)
        world.UF.frames[unit]:SetSize(width, 30)
    end
    local settings = world.UF.Config.GetDB().bars
    settings.showClassPower, settings.showTargetClassPower, settings[case.switch] = true, true, true
    settings.resourceMarks = { { enabled = true, target = "CLASS", mode = "PERCENT", value = 30, mark = true, resource = "ALL",
        color = { 1, 0, 0 }, width = 2 } }
    local refresh = world.core.Require("MSUF_ClassPower_Refresh", "fill direction test")
    refresh()
    local container
    for _, frame in ipairs(world.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then container = frame break end
    end
    assert(container and container:IsShown(), case.class .. ": no class resource shown")
    if case.cast then
        -- One Ironfur cast lasts 7 seconds: 30 percent of it are left.
        world.world:FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", case.cast)
        now = 104.9
        for _, group in ipairs(groups) do
            local onLoop = group:IsPlaying() and group:GetScript("OnLoop")
            if onLoop then onLoop(group) end
        end
    end
    local function Side(point) return point:find("LEFT") and 0 or point:find("RIGHT") and 1 or .5 end
    -- The first shown bar below a container, and the middle of every shown line on it, measured from its left edge.
    local function Read(parent)
        local bar, lines = nil, {}
        local function Walk(frame)
            if frame:GetObjectType() == "StatusBar" and frame:IsShown() then bar = bar or frame end
            for _, region in ipairs({ frame:GetRegions() }) do
                local point, _, relative, x = region:GetPoint(1)
                if region:GetObjectType() == "Texture" and region:IsShown() and region:GetWidth() == 2 and point then
                    lines[#lines + 1] = Side(relative) * parent:GetWidth() + x + (.5 - Side(point)) * 2
                end
            end
            for _, child in ipairs({ frame:GetChildren() }) do Walk(child) end
        end
        Walk(parent)
        return assert(bar, case.class .. ": no bar shown"), lines
    end
    for _, reverse in ipairs({ true, false }) do
        settings.classPowerFillReverse = reverse
        refresh()
        for _, name in ipairs({ "Player", "Target" }) do
            local bar, lines = Read(name == "Player" and container or container._cpTarget)
            local why = ("%s on %s, Fill right-to-left %s"):format(case.class, name, reverse and "on" or "off")
            local _, high = bar:GetMinMaxValues()
            local width = bar:GetWidth()
            local filled = bar:GetValue() / high * width
            assert(math.abs(filled - .3 * width) < .01, why .. ": the fixture must fill 30 percent")
            local fillEnd = bar:GetReverseFill() and width - filled or filled
            assert(math.abs(fillEnd - (reverse and .7 or .3) * width) < .01,
                ("%s: the fill ends at %.1f of %.1f"):format(why, fillEnd, width))
            if case.cast or name == "Player" then
                assert(#lines == 1 and math.abs(lines[1] - fillEnd) <= 1.01,
                    ("%s: the fill ends at %.1f, its mark is at %s"):format(why, fillEnd, tostring(lines[1])))
            end
        end
    end
    assert(#world.eventErrors == 0, world.eventErrors[1])
end
if flavor == "Mainline" then
    CheckSingleBar({ class = "PRIEST", classID = 5, spec = 3, switch = "showShadowMana" })
    CheckSingleBar({ class = "DRUID", classID = 11, spec = 3, primary = 1, switch = "showGuardianIronfur", cast = 192081 })
elseif flavor == "Mists" then
    CheckSingleBar({ class = "WARLOCK", classID = 9, spec = 2, switch = "showClassPower" })
end

print("PASS classpower_pip_layout_smoke " .. flavor)
