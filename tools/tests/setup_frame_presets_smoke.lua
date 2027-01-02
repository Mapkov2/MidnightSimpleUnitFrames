-- The Core preset picker, with a real factory profile and real compact imports.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
-- Count execution separately from compiling the generated preset strings.
-- No catalog entry should need assembling at load or on its first read.
do
    local state = root .. "/MidnightSimpleUnitFrames_Options/State/"
    for _, file in ipairs({ "MSUF_SetupFramePresets.lua", "MSUF_Defaults_ModernDark.lua" }) do
        for line in io.lines(state .. file) do
            if #line > 160 then
                local prefix = file == "MSUF_SetupFramePresets.lua" and "^local %w+" or "^MSUF%.MSUF_MODERN_DARK_PROFILE_COMPACT"
                assert(line:match(prefix .. " = %[%[MSUF3:[%w+/=]+%]%]$"), "unexpected long line in " .. file)
            end
        end
    end
    local chunk = assert(loadfile(state .. "MSUF_SetupFramePresets.lua"))
    local ns = { MSUF2 = {}, MSUF_FACTORY_DEFAULT_PROFILE_COMPACT = "base" }
    collectgarbage("stop")
    local before = collectgarbage("count")
    chunk("MidnightSimpleUnitFrames_Options", ns)
    local presets = ns.MSUF2.StandaloneFramePresets()
    local delta = collectgarbage("count") - before
    collectgarbage("restart")
    assert(#presets > 1 and presets[1].compact == "base")
    for i = 2, #presets do assert(presets[i].compact:sub(1, 6) == "MSUF3:", presets[i].key) end
    assert(delta < 16, ("preset registration and first read allocated %.1f KiB"):format(delta))
end
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local Emulator = dofile(root .. "/tools/tests/encoding_util_emulator.lua")
local options = {
    page = "home", clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        world.env.GetPhysicalScreenSize = function() return 1920, 1080 end
        world.env.SetPortraitTexture = function() end
        world.env.C_EncodingUtil = Emulator.New()
        world.env.Enum.CompressionMethod = Emulator.CompressionMethod
        world.env.Enum.CompressionLevel = Emulator.CompressionLevel
    end,
}
-- Try on puts every castbar exactly where the same profile puts it in the game. A fitted projection keeps its own coordinates.
do
    local mw = MenuWorld.Open(root, flavor, options)
    local env, core, M = mw.env, mw.core, mw.M
    local hasBoss, different = core.Client.SupportsUnit("boss"), {}
    local keys = { "player", "target", "focus", "boss1", "boss2", "boss3", "boss4", "boss5" }
    -- One screen pixel is one unit here, and every frame below sits on whole pixels.
    env.GetPhysicalScreenSize = function() return 1366, 768 end
    env.UIParent:SetSize(1366, 768)
    -- The stubs keep anchors without resolving them. Resolve both edges, also of stretched frames, as the client does.
    local methods = mw.world.widgets.Methods
    local function Span(frame, low, high, size, offset)
        if frame == env.UIParent then return 0, frame[size] end
        local points = frame.allPoints and { { point = low, relativePoint = low }, { point = high, relativePoint = high } } or frame.points or {}
        local first, last, middle
        for _, p in ipairs(points) do
            local rel = type(frame.allPoints) == "table" and frame.allPoints or p.relativeTo or frame.parent or env.UIParent
            local from, to = Span(rel, low, high, size, offset)
            if not from then return end
            local share = p.relativePoint:find(low) and 0 or p.relativePoint:find(high) and 1 or .5
            local at = (from + (to - from) * share) * rel:GetEffectiveScale() / frame:GetEffectiveScale() + (p[offset] or 0)
            if p.point:find(low) then first = at elseif p.point:find(high) then last = at else middle = at end
        end
        local extent = frame[size] or 0
        if first then return first, last or first + extent end
        if last then return last - extent, last end
        if middle then return middle - extent / 2, middle + extent / 2 end
    end
    local function Horizontal(frame) return Span(frame, "LEFT", "RIGHT", "width", "x") end
    local function Vertical(frame) return Span(frame, "BOTTOM", "TOP", "height", "y") end
    function methods:GetLeft() return (Horizontal(self)) end
    function methods:GetBottom() return (Vertical(self)) end
    function methods:GetRight() return (select(2, Horizontal(self))) end
    function methods:GetTop() return (select(2, Vertical(self))) end
    function methods:GetWidth()
        local left, right = Horizontal(self)
        return left and right - left or self.width
    end
    function methods:GetHeight()
        local bottom, top = Vertical(self)
        return bottom and top - bottom or self.height
    end
    function methods:GetSize() return self:GetWidth(), self:GetHeight() end
    function methods:GetRect()
        local left, right = Horizontal(self)
        local bottom, top = Vertical(self)
        if left and bottom then return left, bottom, right - left, top - bottom end
    end
    local function Draft(change)
        local review = core.ProfileImportReview
        local db = review.PrepareSnapshot(assert(review.Factory()))
        for key, offset in pairs({ player = -268, target = 268, focus = -500 }) do
            local conf = db[key]
            conf.width, conf.height, conf.offsetX, conf.offsetY = 210, 34, offset, -100
            conf.point, conf.relativePoint, conf.anchorFrameName, conf.anchorToUnitframe = "CENTER", "CENTER", "UIParent", "FREE"
        end
        if change then change(db, db.general) end
        return db
    end
    local function TryOn(db, projection)
        M.OpenSetupPreview({ { label = "trial", value = "trial" } }, "trial", false,
            function() return M.DeepCopy(db), projection end, function() end, function() end)
        local view = assert(M.setupPreview)
        if hasBoss and not view.boss then view.bossButton:Click() end
        return view
    end
    -- All four edges of the bar, measured from the lower left corner of its unit frame, and where its health bar starts.
    local function Edges(bar, body)
        local left, bottom = body:GetLeft(), body:GetBottom()
        return { bar:GetLeft() - left, bar:GetRight() - left, bar:GetBottom() - bottom, bar:GetTop() - bottom,
            body.hpBar:GetBottom() - bottom }
    end
    local function LiveBar(key)
        local castbars, index = core.Castbars, tonumber(key:match("^boss(%d)$"))
        if index then
            if not hasBoss then return end
            local pool = castbars.Pools.kinds.boss
            pool.Ensure()
            local bar = pool.Bar(index)
            if bar then bar:UpdateAnchor(true) end
            return bar
        elseif key == "player" then
            castbars.Anchors.ReanchorPlayerCastBar()
            castbars.Anchors.ApplyCastbarEffectiveSizeUnit(key)
            return castbars.Frames.player
        end
        local bar = castbars.Driver.CastbarDriver_ApplyBackendState(key)
        if bar then
            castbars.Anchors[key == "target" and "ReanchorTargetCastBar" or "ReanchorFocusCastBar"]()
            castbars.Anchors.ApplyCastbarEffectiveSizeUnit(key)
        end
        return bar
    end
    local function Compare(case, change, check)
        local db, trial, compared = Draft(change), {}, 0
        local view = TryOn(db)
        for _, key in ipairs(keys) do
            local surface, unit = view.root.surfaces["Castbar:" .. key], view.root.units[key]
            if surface and surface:IsActive() then trial[key] = Edges(surface:Frame(), unit:Frame()) end
        end
        assert(M.setupPreviewKey("ESCAPE"))
        for key in pairs(env.MSUF_DB) do env.MSUF_DB[key] = nil end
        for key, value in pairs(M.DeepCopy(db)) do env.MSUF_DB[key] = value end
        core.Castbars.Config.Compile()
        if not core.UF.spawned then
            mw.world:FireEvent("PLAYER_LOGIN")
            mw:RunTimers()
        end
        core.UF.Config.Refresh()
        core.UF.Factory.Apply()
        for _, key in ipairs(keys) do
            local bar = LiveBar(key)
            if core.Client.SupportsUnit(key) then
                compared = compared + 1
                local shown = assert(trial[key], case .. ": Try on has no castbar for " .. key)
                local body = core.UF.GetFrame(key)
                local live = Edges(assert(bar, case .. ": the game has no castbar for " .. key), body)
                for i = 1, #live do
                    -- The game snaps each frame to the pixel grid on its own, so less than one pixel is the same place.
                    if math.abs(shown[i] - live[i]) >= 1 then
                        different[#different + 1] = ("%s %s: Try on %s, game %s"):format(case, key,
                            table.concat(shown, " "), table.concat(live, " "))
                        break
                    end
                end
                if check then check(key, live, body:GetWidth()) end
            else
                -- The castbar driver may keep an idle bar for a unit the client lacks. Neither side may place one.
                assert(not trial[key] and not (bar and bar:GetPoint(1)), case .. ": placed a castbar for the missing unit " .. key)
            end
        end
        -- Vanilla has no focus and no bosses, TBC no bosses.
        local expected = flavor == "Vanilla" and 2 or flavor == "TBC" and 3 or 8
        assert(compared == expected, ("%s: compared %d castbars, not %d"):format(case, compared, expected))
    end
    Compare("attached")
    Compare("detached", function(_, g)
        g.bossCastbarDetached, g.bossCastbarOffsetX, g.bossCastbarOffsetY = true, 300, 100
    end)
    for _, border in ipairs({ 0, 2 }) do
        for _, power in ipairs({ 0, 6 }) do
            for _, width in ipairs({ "manual", "unitframe", "automatic" }) do
                local case = ("border %d, resource %d, %s width"):format(border, power, width)
                Compare(case, function(db, g)
                    db.bars.showBarBorder, db.bars.barOutlineThickness = border > 0, border
                    g.castbarPlayerDetached, g.castbarPlayerAnchorToUtility = false, false
                    for _, key in ipairs({ "player", "target", "focus", "boss" }) do
                        local conf, fields = db[key], M.UnitPage.CASTBAR_FIELDS[key]
                        conf.showPowerBar, conf.powerBarDetached = power > 0, false
                        conf.embedPowerBarIntoHealth, conf.powerBarHeight = true, 6
                        g[fields.detached], g[fields.offsetX], g[fields.offsetY] = false, 10, 5
                        g[fields.match] = width == "unitframe" and width or nil
                        g[fields.w] = width ~= "automatic" and 100 or nil
                    end
                end, function(key, live, frameWidth)
                    -- The cases must reach what they name, or both sides could agree on the wrong thing. The game rounds to whole pixels.
                    local span = live[2] - live[1]
                    if width == "manual" then assert(math.abs(span - 100) < 1, case .. " " .. key .. ": width " .. span)
                    elseif width == "unitframe" then
                        assert(math.abs(span - frameWidth - 2 * border) < 1, case .. " " .. key .. ": width " .. span)
                    end
                    assert(math.abs(live[5] - power) < 1, case .. " " .. key .. ": health bar starts at " .. live[5])
                end)
            end
        end
    end
    local fitted = { width = 1366, height = 768,
        boss = hasBoss and { x = 900, y = 200, width = 150, height = 30 } or nil,
        playerCast = { x = 400, y = 600, width = 210, height = 16 },
        targetCast = { x = 700, y = 520, width = 120, height = 14 },
        boss1Cast = hasBoss and { x = 903, y = 234, width = 147, height = 12 } or nil }
    local view = TryOn(Draft(), fitted)
    for key, rect in pairs({ player = fitted.playerCast, target = fitted.targetCast, boss1 = fitted.boss1Cast }) do
        local point, rel, relPoint, x, y = view.root.surfaces["Castbar:" .. key]:Frame():GetPoint(1)
        assert(point == "TOPLEFT" and rel == view and relPoint == "TOPLEFT" and x == rect.x and y == -rect.y,
            "control, projected castbar moved: " .. key)
    end
    assert(M.setupPreviewKey("ESCAPE"))
    assert(#different == 0, "Try on and the game place castbars differently (left right bottom top, health bar):\n"
        .. table.concat(different, "\n"))
end
local mw = MenuWorld.Open(root, flavor, options)
local env, core, M = mw.env, mw.core, mw.M
local first, link = core.FirstLoad6, core.SuiteLink
local function Find(parent, match)
    for _, widget in ipairs({ parent:GetChildren() }) do
        if match(widget) then return widget end
        local found = Find(widget, match)
        if found then return found end
    end
end
local function Picker()
    if not mw.win:IsShown() then assert(M.Open("home") ~= false) end
    assert(M.OpenUnitFrameSetup())
    mw:RunTimers()
    return assert(Find(M.cache.home.wrapper, function(widget)
        return widget._msuf2OnValueChanged and widget._msuf2Title:GetText() == M.Tr("Preset")
    end), "missing frame preset dropdown")
end
local function Choose(picker, value)
    picker:SetValue(value)
    picker._msuf2OnValueChanged(value)
end
local function Click(label)
    local labels = label and { label } or { "Apply and reload", "Done" }
    local button = assert(Find(M.cache.home.wrapper, function(widget)
        if widget:GetObjectType() ~= "Button" or not widget:IsShown() then return false end
        for _, name in ipairs(labels) do
            local label = M.Tr(name)
            if widget.GetText and widget:GetText() == label then return true end
            for _, region in ipairs({ widget:GetRegions() }) do
                if region:GetObjectType() == "FontString" and region:GetText() == label then return true end
            end
        end
    end), "missing setup action")
    button:Click()
    mw:RunTimers()
end

local function SaveCustomFrames()
    local before = env.MSUF_ActiveProfile
    Click("Customize frames")
    Click("Next")
    Click("Next")
    assert(before == env.MSUF_ActiveProfile, "details committed without confirmation")
    Click("Save frames and continue")
end

local db = env.MSUF_GlobalDB
local owner = core.GetCharacterProfileKey()
local original = env.MSUF_DB.player.width
assert(env.MSUF_ActiveProfile == "Default" and env.MSUF_ProfileWasUnboundAtLogin == true)
-- Core boots before Options. Fresh login and the creator used by New and Reset must agree
-- with the recommended standalone HUD while leaving the user's global scale alone.
local function CheckArenaStack(profile, height, fits)
    local arena, slots = profile.arena, core.Client.MaxArenaOpponents
    local target, boss, raid, g = profile.target, profile.boss, profile.gf_raid, profile.general
    local _, physical = env.GetPhysicalScreenSize()
    local width, pixel = env.UIParent:GetWidth(), height / physical
    local snap = core.Require("MSUF_Snap", "setup_frame_presets_smoke")
    local function Grid(value) return snap(env.UIParent, value, pixel) end
    local context = ("%s %gx%g"):format(flavor, width, height)
    assert(arena.anchorFrameName == "UIParent" and arena.anchorToUnitframe == "FREE", "arena is no longer independent")
    assert(arena.point == "CENTER" and arena.relativePoint == "CENTER" and arena.offsetX == target.offsetX + 343)
    assert(arena.width == 248 and arena.height == 38 and arena.spacing == -96
        and (arena.bossLayoutMode or "VERTICAL_DOWN") == "VERTICAL_DOWN", "arena geometry changed " .. context)
    local drop = math.min(math.floor(height * 106 / 1440 + .5), math.max(0, math.floor(height / 2) - 360))
    assert(target.offsetX == 268.5 and target.offsetY == -168 - drop and target.width == 209, "target position " .. context)
    assert(profile.player.offsetY == target.offsetY and g.castbarPlayerOffsetY == target.offsetY - 53,
        "factory HUD lost its vertical alignment " .. context)
    assert(profile.bars.classPowerOffsetY == 22.5, "resource bar moved twice " .. context)
    assert(boss.offsetX == -24 and boss.offsetY == -174 and boss.width == 192 and boss.spacing == -58
        and (boss.bossLayoutMode or "VERTICAL_DOWN") == "VERTICAL_DOWN", "boss layout changed " .. context)
    assert(raid.offsetX == 12 and raid.offsetY == -218 and raid.width == 94 and raid.height == 46, "raid moved " .. context)
    local originalBottom = height / 2 + target.offsetY - 75 - (slots - 1) * 96 - 19
    assert(profile.bars.showBarBorder and profile.bars.barOutlineThickness == 1 and not arena.showPowerBar)
    local inset = math.max(pixel, Grid(profile.bars.barOutlineThickness))
    local castbar = Grid(g.arenaCastbarHeight) - Grid(g.arenaCastbarOffsetY) + inset + 3 * pixel
    if slots == 0 or (fits and not fits:find(flavor, 1, true)) then
        assert(arena.offsetY == target.offsetY - 75, "moved an unsupported or obstructed arena " .. context)
        return
    end
    if originalBottom >= castbar + pixel then
        assert(arena.offsetY == target.offsetY - 75, "moved a fitting arena " .. context)
    else
        assert(arena.offsetY > target.offsetY - 75, "did not lift the clipped arena " .. context)
    end
    local gf, offset = core.GF, core.UF.Config.BossLayoutOffset
    local function RaidBounds(count)
        local xkey, ykey = gf.ResolveGroupPositionKeys("raid", raid, count, true)
        local x, y = gf.ResolvePreviewPositionOffsets("raid", raid, xkey, ykey, env.UIParent, env.UIParent)
        local _, _, w, h = gf.GetGridMetrics("raid", count, count / 5, nil, true, raid)
        assert(x >= 0 and y <= 0 and x + w <= width and height + y >= h, "raid grid off screen")
        return function(left, bottom, right, top)
            assert(right <= x or left >= x + w or top <= height + y - h or bottom >= height + y,
                ("arena covers the %d-member raid at %s"):format(count, context))
        end
    end
    local raid30, raid40 = RaidBounds(30), RaidBounds(40)
    local targetRight = (width + target.width) / 2 + Grid(target.offsetX)
    local outline = profile.bars.barOutlineThickness
    local targetBottom = (height - target.height) / 2 + Grid(target.offsetY)
    local targetCastBottom = targetBottom + target.height + g.castbarTargetOffsetY
    local targetAura = profile.auras3.perUnit.target
    local layout, shared = targetAura.layout, targetAura.layoutShared
    if flavor == "Mists" or flavor == "TBC" then
        assert(layout.debuffAnchor == "BOTTOMRIGHT" and shared.debuffGrowthX == "LEFT" and shared.debuffGrowthY == "UP")
    end
    local rows = math.ceil(shared.maxDebuffs / shared.debuffPerRow)
    local debuffTop = targetBottom + layout.debuffGroupOffsetY + rows * layout.debuffGroupIconSize
        + (rows - 1) * layout.debuffSpacing
    local previous, leftEdge, split
    for index = 1, slots do
        local x, y = offset(arena, index)
        local bottom = height / 2 + Grid(y) - arena.height / 2
        local hpBottom = Grid(bottom)
        local left = math.max(0, math.min(width - arena.width, (width - arena.width) / 2 + Grid(x)))
        local function CheckBox(l, b, r, t)
            assert(b >= -.001 and t <= height, "arena attachment outside vertical bounds " .. context)
            assert(l >= targetRight or t <= targetCastBottom or b >= debuffTop, "arena covers target or attachments " .. context)
            assert(l >= targetRight + outline or t <= targetBottom - outline or b >= targetBottom + target.height + outline,
                "arena covers target border " .. context)
            raid30(l, b, r, t)
            raid40(l, b, r, t)
            if core.Client.SupportsUnit("boss") then
                for row = 1, 5 do
                    local bx, by = offset(boss, row)
                    local right, top = width + Grid(bx), height + Grid(by)
                    local bossBottom = Grid(top - boss.height) - Grid(g.bossCastbarHeight) + Grid(g.bossCastbarOffsetY) - inset - 3 * pixel
                    assert(r <= right - boss.width or l >= right or t <= bossBottom + .001 or b >= top,
                        ("arena%d overlaps boss%d at %s"):format(index, row, context))
                end
            end
        end
        assert(x == arena.offsetX and y == arena.offsetY - (index - 1) * 96, "arena origin or step changed")
        leftEdge = Grid(left) - inset
        CheckBox(left, bottom, left + arena.width, bottom + arena.height)
        CheckBox(leftEdge, hpBottom - inset, Grid(left) + Grid(arena.width) + inset, hpBottom + Grid(arena.height) + inset)
        local barLeft = Grid(left) + Grid(g.arenaCastbarOffsetX)
        CheckBox(barLeft, hpBottom - castbar, barLeft + Grid(g.arenaCastbarWidth), hpBottom - castbar + Grid(g.arenaCastbarHeight))
        local owner = profile.auras3.perUnit["arena" .. index]
        local aura = owner.layout
        assert(owner.layoutShared.maxBuffs == 3 and owner.layoutShared.maxDebuffs == 4)
        local buffLeft, buffTop = left + aura.buffGroupOffsetX, bottom + aura.buffGroupOffsetY + aura.buffGroupIconSize
        local debuffRight = left + arena.width + aura.debuffGroupOffsetX
        leftEdge = math.min(leftEdge, buffLeft)
        CheckBox(buffLeft, bottom + aura.buffGroupOffsetY, buffLeft + 3 * aura.buffGroupIconSize, buffTop)
        CheckBox(debuffRight - 4 * aura.debuffGroupIconSize, bottom + aura.debuffGroupOffsetY,
            debuffRight, bottom + aura.debuffGroupOffsetY + aura.debuffGroupIconSize)
        assert(not previous or previous - castbar >= buffTop, "arena castbar covers a buff " .. context)
        if previous and previous - inset >= targetBottom + target.height + outline and buffTop <= targetBottom - outline then
            split = true
        end
        previous = hpBottom
    end
    if originalBottom < castbar + pixel then
        if leftEdge >= targetRight and leftEdge < targetRight + outline then
            assert(split, "target border must fit between two arena rows " .. context)
        else
            local base = leftEdge < targetRight and debuffTop or 0
            local free = previous - base - castbar
            assert(free >= -.001 and free <= 2 * pixel + .001, "incorrect arena castbar clearance " .. context)
        end
    end
end
local function CheckModernFactory(profile)
    local g, player, bars = profile.general, profile.player, profile.bars
    assert(player.width == 209 and player.height == 33 and profile.target.width == 209, "factory lost Modern Raid UI frames")
    assert(player.powerBarDetached and player.detachedPowerBarAnchorToClassPower and player.detachedPowerBarWidth == 290)
    assert(bars.classPowerWidth == 290 and bars.classPowerHeight == 7 and not bars.classPowerAnchorToCooldown)
    assert(g.castbarPlayerDetached and g.castbarPlayerOffsetY == player.offsetY - 53 and not g.castbarPlayerAnchorToUtility)
    local height = env.UIParent.GetHeight
    env.UIParent.GetHeight = function() return 768 end
    for _, key in ipairs({ "player", "target", "arena", "gf_raid", "gf_mythicraid" }) do
        core.UF.Config.AdaptScreenPosition(profile[key], "UIParent")
    end
    env.UIParent.GetHeight = height
    assert(player.offsetX - player.width / 2 + 2 + bars.classPowerOffsetX == -bars.classPowerWidth / 2,
        "class resource moved off center when adopting the current UI height")
    assert(profile.target.offsetX == 268.5 and profile.gf_raid.offsetY == -218, "author screen scale changed the layout")
    assert(profile.gf_party.width == 156 and profile.gf_raid.unitsPerColumn * profile.gf_raid.maxColumns >= 40)
    local raid = profile.gf_raid
    assert(raid.anchorToFrame == "UIParent" and raid.preserveRaidGroups and raid.unitsPerColumn == 5 and raid.maxColumns == 8)
    assert(raid.offsetX + 8 * raid.width + 7 * raid.spacing < 1280 and -raid.offsetY + 5 * raid.height + 4 * raid.spacing < 720)
    if flavor == "Mainline" then
        for _, key in ipairs({ "gf_raid", "gf_mythicraid" }) do
            local group = profile[key]
            local buff, debuff, external = group.auras.buff, group.auras.debuff, group.auras.externals
            assert(buff.anchor == "BOTTOMLEFT" and buff.y >= 0 and buff.y + buff.size < group.height / 2,
                key .. ": buff and timer must clear the upper name and health line")
            assert(debuff.anchor == "BOTTOMLEFT" and external.anchor == "BOTTOMLEFT"
                and buff.x > math.max(debuff.x + debuff.size, external.x + external.size) and buff.x + buff.size <= group.width,
                key .. ": buff must fit beside debuffs and externals")
            assert(buff.enabled and buff.showCooldown and buff.cooldownAnchor == "CENTER" and buff.showCooldownText ~= false,
                key .. ": factory buff or timer hidden")
        end
        local party = profile.gf_party.auras.buff
        assert(party.anchor == "TOPLEFT" and party.x == 44 and party.y == -2, "party buff moved")
    end
    local boss = profile.boss
    local bossX = core.UF.Config.BossLayoutOffset(boss, 2)
    assert(boss.point == "TOPRIGHT" and 1024 + bossX - boss.width > raid.offsetX + 8 * raid.width + 7 * raid.spacing,
        "boss stack overlaps the rightmost group on a narrow screen")
    CheckArenaStack(profile, env.UIParent:GetHeight())
    if flavor == "Vanilla" or flavor == "TBC" or flavor == "Mists" then
        assert(bars.showAltMana and bars.altManaHeight == 6 and bars.altManaOffsetY == -14)
        assert(player.powerBarHeight == 7 and profile.target.powerBarHeight == 7)
        for _, group in ipairs({ profile.gf_party, raid }) do
            assert(group.threatTextSize == 11 and group.powerBarEnabled and group.powerShowDamager)
            assert(group.auras.debuff.max == 3 and group.auras.debuff.perRow == 3 and group.auras.debuff.dispelBorderMode == "SYMBOL")
        end
        local target = profile.auras3.perUnit.target
        assert(target.layoutShared.maxDebuffs == 8 and target.layoutShared.debuffGrowthX == "LEFT")
    end
    if flavor == "Forever" then
        local threat = core.UF.Config.CompileSpec("focus", {}, false, profile).status.threat
        assert(threat.enabled and threat.background and threat.anchor == "BOTTOMLEFT" and threat.x == 6
            and threat.y - 1 > profile.focus.height, "Forever Focus threat plate overlaps the name line")
        local pet = profile.auras3.perUnit.pet
        assert(pet.overrideLayout and pet.overrideSharedLayout and pet.layout.buffGroupOffsetX == 0
            and pet.layout.buffGroupOffsetY == -19 and pet.layout.debuffGroupOffsetX == 0
            and pet.layout.debuffGroupOffsetY == -19, "Forever pet auras lost their fitted position")
    end
    assert(g.barMode == "class" and g.useClassColors == true and g.darkMode == false)
    assert(g.nameClassColor == false and profile.gf_party.nameColorMode == "DEFAULT" and profile.gf_raid.nameColorMode == "DEFAULT")
    for _, scope in ipairs({ "player", "target", "gf_party", "gf_raid", "gf_mythicraid", "gf_priority" }) do
        assert(profile[scope].healthColorMode ~= "DARK" and profile[scope].gfBarMode ~= "dark", scope .. " forces dark bars")
    end
    local mage, original = profile.classColors.MAGE, env.RAID_CLASS_COLORS.MAGE
    assert(mage and mage.r == original.r * .75 and mage.g == original.g * .75 and mage.b == original.b * .75)
    assert(g.UIScale.Enabled == false and g.UIScale.Scale == 1 and g.globalUiScalePreset == "auto" and g.globalUiScaleValue == nil)
    assert(not g.blizzardEditModeSnapshot, "factory inherited the preset author's Blizzard layout")
end
CheckModernFactory(env.MSUF_DB)
-- A look can change aura bar artwork without changing the lane mode or layout.
if flavor == "Mainline" or flavor == "Forever" then
    local default = assert(M.Looks.Stage("default"))
    local party = {
        buff = { showAuraBars = true, auraBarStyle = { combineDebuffs = true, growth = "LEFT" } },
        debuff = { showAuraBars = true },
    }
    local layout = { buffShowAuraBars = true, debuffShowAuraBars = true,
        buffAuraBarStyle = { combineDebuffs = true, growth = "LEFT", fillColorMode = "DARK" } }
    local shared = { buffShowAuraBars = false, buffAuraBarStyle = { combineDebuffs = false, growth = "UP" } }
    local profile = { gf_party = { auras = party }, auras3 = { shared = shared,
        perUnit = { player = { overrideSharedLayout = true, layoutShared = layout } } } }
    M.Looks.Merge(profile, default, true)
    assert(party.buff.showAuraBars and party.debuff.showAuraBars, "All groups switched Party bars to icons")
    assert(party.buff.auraBarStyle.combineDebuffs and party.buff.auraBarStyle.growth == "LEFT")
    assert(layout.buffAuraBarStyle.fillColorMode == "DARK", "All groups changed Player artwork")
    M.Looks.Merge(profile, default, false)
    assert(layout.buffShowAuraBars and layout.debuffShowAuraBars, "All frames switched Player bars to icons")
    assert(layout.buffAuraBarStyle.combineDebuffs and layout.buffAuraBarStyle.growth == "LEFT")
    local art = { combineDebuffs = true, growth = "DOWN", fillColorMode = "AUTO" }
    M.Looks.Merge(profile, { gf_party = { auras = { buff = { showAuraBars = false, auraBarStyle = art } } },
        auras3 = { shared = { buffShowAuraBars = true, buffAuraBarStyle = art } } }, false)
    assert(party.buff.showAuraBars and party.buff.auraBarStyle.growth == "LEFT" and party.buff.auraBarStyle.fillColorMode == "AUTO")
    assert(shared.buffShowAuraBars == false and shared.buffAuraBarStyle.combineDebuffs == false)
    assert(shared.buffAuraBarStyle.growth == "UP" and shared.buffAuraBarStyle.fillColorMode == "AUTO")

    -- The same look must not turn icons into bars when the next cold repair reads legacy timer settings.
    local icons = core.ProfileFields.CopySnapshot(env.MSUF_DB)
    local group = icons.gf_party.auras
    local player = icons.auras3.perUnit.player.layoutShared
    local global = icons.auras3.shared
    global.debuffShowAuraBars, global.debuffShowDurationBar, global.debuffDurationBarDisplay = nil, true, "OVERLAY"
    group.buff.showAuraBars, group.buff.showDurationBar, group.buff.durationBarDisplay = nil, true, "OVERLAY"
    group.debuff.showAuraBars, group.debuff.showDurationBar, group.debuff.durationBarDisplay = false, true, "BAR_ONLY"
    player.debuffShowAuraBars, player.debuffShowDurationBar, player.debuffDurationBarDisplay = nil, false, "BAR_ONLY"
    player.buffShowAuraBars, player.buffShowDurationBar, player.buffDurationBarDisplay = false, true, "BAR_ONLY"
    M.Looks.Merge(icons, { gf_party = { auras = {
        buff = { showAuraBars = false, showDurationBar = true, durationBarDisplay = "BAR_ONLY", auraBarStyle = art },
        debuff = { showAuraBars = true, showDurationBar = true, durationBarDisplay = "BAR_ONLY" },
    } }, auras3 = { shared = { debuffShowDurationBar = true }, perUnit = { player = { layoutShared = {
        debuffShowAuraBars = true, debuffShowDurationBar = true, debuffAuraBarStyle = art,
        buffShowAuraBars = true, buffShowDurationBar = true, buffDurationBarDisplay = "BAR_ONLY",
    } } } } }, false)
    local function Repair()
        core.GF.RepairGroupDB(icons)
        core.MSUF_Auras3.NormalizeProfileDB(icons)
        group, player = icons.gf_party.auras, icons.auras3.perUnit.player.layoutShared
    end
    Repair()
    assert(group.buff.showAuraBars == nil and group.buff.durationBarDisplay == "OVERLAY", "Look migrated Party icons to bars")
    assert(player.debuffShowAuraBars == nil and player.debuffShowDurationBar == false, "Look migrated Player icons to bars")
    assert(icons.auras3.shared.debuffShowAuraBars == nil and icons.auras3.shared.debuffDurationBarDisplay == "OVERLAY")
    assert(group.debuff.showAuraBars == false and player.buffShowAuraBars == false)
    assert(group.buff.auraBarStyle.fillColorMode == "AUTO" and player.debuffAuraBarStyle.fillColorMode == "AUTO")
    group.buff.durationBarDisplay, player.debuffShowDurationBar = "BAR_ONLY", true
    Repair()
    assert(group.buff.showAuraBars and player.debuffShowAuraBars, "Genuine legacy bars did not migrate")
end
-- A Mythic raid of a new profile looks like its Raid, in tables of its own; no other client has Mythic raids.
local function CheckMythicLayout(profile)
    local mythic, raid = profile.gf_mythicraid, profile.gf_raid
    if not core.Client.SupportsGroupKind("mythicraid") then
        assert(mythic.enabled == false, "Mythic raid frames are on without Mythic raids")
        return
    end
    local function Same(a, b, path)
        for key, value in pairs(a) do
            local other = b[key]
            if type(value) == "table" and type(other) == "table" then
                assert(value ~= other, path .. key .. " is one table for Raid and Mythic")
                Same(value, other, path .. key .. ".")
            else
                assert(value == other, ("%s%s: Raid %s, Mythic %s"):format(path, key, tostring(value), tostring(other)))
            end
        end
    end
    assert(raid.enabled == true and mythic ~= raid)
    Same(raid, mythic, "gf_raid.")
    Same(mythic, raid, "gf_mythicraid.")
end
local factory = assert(core.MSUF_CreateFactoryDefaultProfile())
CheckModernFactory(factory)
CheckMythicLayout(factory)
do
    local trial, look = { target = M.DeepCopy(factory.target) }, { target = factory.target }
    local target = trial.target
    target.showInterrupt, target.showInterruptSource, target.showName = false, true, not factory.target.showName
    assert(M.Looks.Merge(trial, look, true) == 0, "All groups changed Target")
    local changed = M.Looks.Merge(trial, look, false)
    assert(target.showInterrupt == false, "All frames re-enabled interrupt feedback")
    assert(target.showInterruptSource == true, "All frames hid the interrupter name")
    assert(changed == 1 and target.showName == factory.target.showName, "Only the name display should follow the look")

    local sparse, saved = { target = {} }, { target = { showInterrupt = false, showInterruptSource = true } }
    assert(M.Looks.Merge(saved, sparse, false) == 0, "A sparse look cleared interrupt settings")
    assert(M.Looks.Merge(sparse, saved, false) == 0, "A look supplied missing interrupt settings")
end
do
    local width, height = env.UIParent:GetSize()
    local scale, getPhysical = env.UIParent:GetScale(), env.GetPhysicalScreenSize
    -- Clients where a clipped column fits at its original X and step. Else require the exact authored Y.
    local all, mainAndTBC = "Mainline TBC Mists", "Mainline TBC"
    for _, size in ipairs({
        { 1536, 768, mainAndTBC }, { 768 * 16 / 9, 768, mainAndTBC }, { 1228.8, 768, "TBC" }, { 1024, 768, "" },
        { 672 * 16 / 9, 672, "" }, { 672 * 16 / 10, 672, "" }, { 672 * 3 / 2, 672, "" }, { 672 * 4 / 3, 672, "" },
        { 1152, 720, "" }, { 960, 720, "" }, { 1024, 640, "" }, { 640 * 4 / 3, 640, "" },
        { 1280, 800, mainAndTBC }, { 1600, 900, all }, { 1728, 1080, all }, { 1920, 1080, all },
        { 768 * 21 / 9, 768, mainAndTBC }, { 2048, 768, mainAndTBC }, { 768 * 32 / 9, 768, all },
        { 2520, 1080, all }, { 2560, 1440, all },
        { 768 * 16 / 9, 768, mainAndTBC, 2160 }, { 1228.8, 768, "TBC", 2160 },
        { 1600, 900, all, 2160 },
        -- At 779 the normal target border fits between rows. At 780 the columns clear each other.
        { 1248, 780, mainAndTBC, 1200 }, { 1246.4, 779, mainAndTBC, 1200 },
    }) do
        local physical = size[4] or 1080
        env.GetPhysicalScreenSize = function() return size[1] * physical / size[2], physical end
        env.UIParent:SetSize(size[1], size[2])
        env.UIParent:SetScale(768 / size[2])
        local fresh = core.PublicGlobals.MSUF_NormalizeProfileDefaults(assert(core.MSUF_CreateFactoryDefaultProfile()), true)
        CheckMythicLayout(fresh)
        CheckArenaStack(fresh, size[2], size[3])
        if size[1] == 1536 or size[1] == 1024 or size[1] == 672 * 16 / 10 or size[1] == 896 or size[1] == 960 then
            fresh.target.offsetY, fresh.player.offsetY, fresh.general.castbarPlayerOffsetY = -172, -155, -210
            fresh.gf_raid.offsetX, fresh.gf_raid.offsetY = 37, -243
            fresh.boss.offsetX, fresh.boss.offsetY, fresh.arena.width = -29, -187, 255
            fresh.boss.bossLayoutMode, fresh.boss.spacing = "VERTICAL_UP", -73
            fresh.arena.offsetX, fresh.arena.offsetY, fresh.arena.spacing = 71, -311, -83
            core.PublicGlobals.MSUF_NormalizeProfileDefaults(fresh, true)
            assert(fresh.target.offsetY == -172 and fresh.player.offsetY == -155 and fresh.general.castbarPlayerOffsetY == -210,
                "saved HUD position changed")
            assert(fresh.gf_raid.offsetX == 37 and fresh.gf_raid.offsetY == -243, "saved raid position changed")
            assert(fresh.boss.bossLayoutMode == "VERTICAL_UP" and fresh.boss.spacing == -73, "saved boss layout changed")
            assert(fresh.boss.offsetX == -29 and fresh.boss.offsetY == -187 and fresh.arena.width == 255, "saved dimensions changed")
            assert(fresh.arena.offsetX == 71 and fresh.arena.offsetY == -311 and fresh.arena.spacing == -83, "saved FREE position changed")
        end
    end
    env.GetPhysicalScreenSize = getPhysical
    env.UIParent:SetSize(width, height)
    env.UIParent:SetScale(scale)
end
do
    local look = { general = assert(M.Looks.Stage("default")).general }
    local g = M.DeepCopy(look.general)
    local trial = { general = g }
    local keys = { "castbarTargetShowIcon", "castbarPlayerShowIcon", "castbarFocusShowIcon", "showBossCastIcon", "showArenaCastIcon" }
    for _, key in ipairs(keys) do g[key] = false end
    g.castbarTargetIconOffsetX = (look.general.castbarTargetIconOffsetX or 0) + 1
    g.castbarTargetShowSpellName = not look.general.castbarTargetShowSpellName
    assert(M.Looks.Merge(trial, look, true) == 0, "All groups changed a castbar")
    M.Looks.Merge(trial, look, false)
    for _, key in ipairs(keys) do assert(g[key] == false, "All frames reset " .. key) end
    local visuals = core.Castbars.Visuals
    assert(not visuals.ShowIconForUnit(g, "target", visuals.PrefixForUnit("target")), "Target icon is visible")
    assert(g.castbarTargetIconOffsetX == look.general.castbarTargetIconOffsetX
        and g.castbarTargetShowSpellName == look.general.castbarTargetShowSpellName,
        "Castbar icon position and spell text should follow the look")

    local saved, sparse = { general = { castbarTargetShowIcon = true } }, { general = {} }
    assert(M.Looks.Merge(saved, sparse, false) == 0, "Sparse look removed an icon choice")
    assert(M.Looks.Merge(sparse, saved, false) == 0, "Look supplied a missing icon choice")
end
-- All groups draws the look's background fill and gloss, not the ones All frames keeps.
for key, live in pairs({ modernDark = "missing", default = "full" }) do
    local look, profile = assert(M.Looks.Stage(key)), M.DeepCopy(factory)
    local g, wanted = profile.general, look.general.barBgFillMode or "full"
    assert(wanted ~= live, key .. " no longer differs from the live fill")
    g.barBgFillMode = live
    g.healthGlossEnabled, g.healthGlossStrength, g.powerGlossEnabled, g.powerGlossStrength = true, .8, true, .7
    local original = M.DeepCopy(profile)
    local function Drawn(kind, fill, source)
        local root = "gf_" .. kind
        local spec = core.GF.CompileSpecFromConf(kind, profile[root], nil, profile.general, profile)
        assert(spec.health.backgroundFillMode == fill, ("%s %s: fill %s, not %s"):format(key, kind, spec.health.backgroundFillMode, fill))
        for _, bar in ipairs({ "health", "power" }) do
            local gloss = core.UF.ResolveBarGloss(source[root], source.general, bar)
            assert(spec[bar].barGloss.enabled == gloss.enabled and spec[bar].barGloss.strength == gloss.strength,
                ("%s %s: %s gloss is not the look's"):format(key, kind, bar))
        end
    end
    M.Looks.Merge(profile, look, true)
    for _, kind in ipairs({ "party", "raid" }) do Drawn(kind, wanted, look) end
    assert(core.ProfileFields.Equal(g, original.general), "All groups changed All frames")
    M.Looks.Merge(profile, original, true)
    for _, kind in ipairs({ "party", "raid" }) do
        Drawn(kind, live, original)
        assert(profile["gf_" .. kind].barBgFillMode == original["gf_" .. kind].barBgFillMode
            and profile["gf_" .. kind].healthGlossEnabled == nil, "Current look kept a pinned value")
    end
    -- A fill of the look's own group wins over its general one, and a value both share stays inherited.
    local own = M.DeepCopy(look)
    own.gf_party.barBgFillMode = live
    M.Looks.Merge(profile, own, true)
    Drawn("party", live, own)
    g.barBgFillMode = wanted
    M.Looks.Merge(profile, look, true)
    assert(profile.gf_party.barBgFillMode == look.gf_party.barBgFillMode, "All groups pinned a fill both sides share")
end
if flavor == "Mainline" then
    local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
    local oldType, oldNumber, oldString, oldSecret = env.type, env.tonumber, env.tostring, env.issecretvalue
    setfenv(Secrets.Install, { _G = env })
    Secrets.Install()
    local getHeight, getWidth, secret = env.UIParent.GetHeight, env.UIParent.GetWidth, Secrets.New("number")
    local path = debug.getinfo(core.MSUF_CreateFactoryDefaultProfile, "S").source:sub(2)
    local stop
    env.UIParent.GetHeight = function()
        stop = stop or Secrets.Watch(path, { strict = true })
        return secret
    end
    local unknown = assert(core.MSUF_CreateFactoryDefaultProfile())
    assert(stop, "factory did not read the height")
    local violations = stop()
    env.UIParent.GetHeight = function() return 672 end
    stop = nil
    env.UIParent.GetWidth = function()
        stop = stop or Secrets.Watch(path, { strict = true })
        return secret
    end
    local narrow = assert(core.MSUF_CreateFactoryDefaultProfile())
    assert(stop, "factory did not check the boss column")
    local widthViolations = stop()
    env.UIParent.GetHeight, env.UIParent.GetWidth = getHeight, getWidth
    assert(#widthViolations == 0, table.concat(widthViolations, "\n"))
    assert(narrow.arena.offsetY == narrow.target.offsetY - 75 and narrow.arena.spacing == -96 and narrow.arena.width == 248, "used an unreadable screen width")
    env.type, env.tonumber, env.tostring, env.issecretvalue = oldType, oldNumber, oldString, oldSecret
    assert(#violations == 0, table.concat(violations, "\n"))
    assert(unknown.target.offsetY == -168 and unknown.arena.offsetY == -243, "used an unreadable screen height")
end
if flavor == "Mainline" then
    local saved = assert(core.MSUF_CreateFactoryDefaultProfile())
    local function CheckSavedBuff(key, anchor, x, y)
        local group = saved[key]
        local buff = group.auras.buff
        buff.anchor, buff.x, buff.y, buff.enabled = anchor, x, y, false
        buff.cooldownAnchor = nil
        core.GF.MigrateAuraConfig(group, true)
        assert(buff.cooldownAnchor == "CENTER" and group.auras.buff == buff and buff.enabled == false
            and buff.anchor == anchor and buff.x == x and buff.y == y, key .. ": repair moved a saved buff")
    end
    CheckSavedBuff("gf_raid", "TOPLEFT", 14, -2)
    CheckSavedBuff("gf_mythicraid", "RIGHT", -7, 0)
end
factory.general.useClassColors, factory.general.barMode, factory.general.darkMode = false, "dark", true
factory.classColors.MAGE.r = .123
-- A profile saved while the arena frames still hung on the target keeps that place.
local place = { anchorFrameName = "", anchorToUnitframe = "target", offsetX = 343, offsetY = -75 }
for key, value in pairs(place) do factory.arena[key] = value end
if flavor == "Forever" then
    factory.focus.showThreatIndicator, factory.focus.threatIndicatorOffsetY = false, -7
end
core.PublicGlobals.MSUF_NormalizeProfileDefaults(factory, true)
for key, value in pairs(place) do assert(factory.arena[key] == value, "a saved arena place changed: " .. key) end
if flavor == "Forever" then
    local threat = core.UF.Config.CompileSpec("focus", {}, false, factory).status.threat
    assert(not threat.enabled and threat.y == -7, "normalization replaced saved Focus threat settings")
end
assert(factory.general.useClassColors == false and factory.general.barMode == "dark" and factory.classColors.MAGE.r == .123)
CheckModernFactory(env.MSUF_DB)
local decode = core.DecodeShippedCompactString
for _, bad in ipairs({ { addon = "MSUF", fmt = 2, schema = 601 }, { addon = "other", fmt = 2, schema = 600 },
    { addon = "MSUF", fmt = 1, schema = 600 }, { addon = "MSUF", fmt = 2, msuf6 = { schema = 599, payload = {} } } }) do
    bad.payload = {}
    core.DecodeShippedCompactString = function() return bad end
    assert(not core.MSUF_CreateFactoryDefaultProfile(), "accepted invalid factory data")
end
core.DecodeShippedCompactString = decode
local state = first:GetState()
-- On an established account, a new character can have Default without ever choosing it.
local normal, continued, preview, staged, unavailable = 0
link.CanOpenInstaller = function() return true end
link.CanContinueSetup = function() return true end
link.CanPreviewSetup = function() return true end
link.OpenInstaller = function(key, request)
    if unavailable then return false end
    if request then preview, staged = key, request else normal = normal + 1 end
    return true
end
link.ContinueSetup = function(_, key)
    continued = key or "kept"
    return true
end
local function CheckLogin()
    state.status = "completed"
    db.global.defaultProfileForNewChars = "Default"
    assert(not core.HostAPI.OpenUnitFrameSetup(true) and normal == 0, "explicit account default lost")
    db.global.defaultProfileForNewChars = nil
    assert(core.HostAPI.OpenUnitFrameSetup(true) and normal == 1, "new character kept an implicit Default")
    env.MSUF_ProfileWasUnboundAtLogin = false
    assert(core.HostAPI.OpenUnitFrameSetup(true) and normal == 2, "reload after closing setup lost the pending preset")
    assert(core.PublicGlobals.MSUF_SwitchProfile("Default"))
    assert(not core.HostAPI.OpenUnitFrameSetup(true) and normal == 2, "configured frames lost")
    state.status, state.firstOpenAt = "pending", nil
    local launch = core.OpenOptionsFromLauncher
    core.OpenOptionsFromLauncher = function(_, callback) callback() end
    assert(core.HostAPI.OpenUnitFrameSetup(true) and state.firstOpenAt, "first open can interrupt the Suite preview")
    core.OpenOptionsFromLauncher = launch
end
CheckLogin()
local function CheckFirstRun()
    local compact = assert(core.MSUF_MODERN_DARK_PROFILE_COMPACT)
    link.SetupFramePresets = function()
        return { { key = "a", name = "First layout", compact = compact },
            { key = "b", name = "Second layout", compact = compact } }
    end
    local picker = Picker()
    assert(picker:GetValue() == "First layout", "first setup silently kept Default")
    unavailable = true
    Click("Quick setup")
    assert(mw.win:IsShown() and M.IsUnitFrameSetupActive() and not preview, "refused Suite handoff closed setup")
    unavailable = nil
    Click("Quick setup")
    assert(preview == "a" and staged.quick and staged.onInstall and staged.onImport and staged.onLater)
    assert(state.status == "pending" and env.MSUF_ActiveProfile == "Default")
    -- ClientWorld only tracks the locale add-on. MenuWorld has mounted Options here.
    local loaded = env.C_AddOns.IsAddOnLoaded
    env.C_AddOns.IsAddOnLoaded = function(name)
        return name == "MidnightSimpleUnitFrames_Options" or loaded(name)
    end
    staged.onBack()
    mw:RunTimers()
    env.C_AddOns.IsAddOnLoaded = loaded
    assert(mw.win:IsShown() and M.IsUnitFrameSetupActive(), "Suite Back lost frame setup")
    Click("Full setup")
    assert(not staged.quick)
    assert(preview == "a" and not continued, "implicit frames locked the Suite layout")
    assert(env.MSUF_ActiveProfile == "Default" and state.status == "pending", "opening Suite changed Core")
    picker = Picker()
    Choose(picker, "current")
    SaveCustomFrames()
    assert(continued == "kept" and env.MSUF_ActiveProfile == "Default", "explicit Current was ignored")
    picker = Picker()
    Choose(picker, "Second layout")
    SaveCustomFrames()
    assert(continued == "b" and env.MSUF_ActiveProfile == "Second layout", "explicit preset lost in handoff")
    assert(core.PublicGlobals.MSUF_SwitchProfile("Default"))
    link.SetupFramePresets = function() end
end
if flavor == "Mainline" or flavor == "Forever" then CheckFirstRun() end
link.SetupFramePresets = function() return { { name = "Missing payload" } } end
local choiceCount = #M.StandaloneFramePresets() + 2
local fallback = Picker()
assert(#fallback.values == choiceCount, "empty Suite catalog suppressed standalone presets")
link.CanOpenInstaller = function() return false end
link.CanContinueSetup = function() return false end
link.CanPreviewSetup = function() return false end
link.SetupFramePresets = function() end
env.ReloadUI = function() end
local picker = Picker()
assert(#picker.values == choiceCount, "standalone setup has only " .. #picker.values .. " choices")
-- Core alone knows its built-in names, its own SharedMedia names and files: every texture a preset names must be one of them.
local ART = "Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Presets\\"
local drawn = {}
local function CheckTexture(label, key)
    if type(key) ~= "string" or key == "" then return end
    local path = core.Media.ResolveStatusbarTextureKey(key)
    assert(path ~= "Interface\\TargetingFrame\\UI-StatusBar" or key == "Blizzard", label .. " needs a texture Core does not have: " .. key)
    if path:sub(1, #ART) == ART then
        assert(io.open(root .. "/" .. path:sub(#"Interface\\AddOns\\" + 1):gsub("\\", "/"), "rb"), label .. " misses its file: " .. path):close()
        drawn[label] = path:sub(#ART + 1)
    end
end
local function CheckTextures(name, frames)
    for scope, conf in pairs(frames) do
        for key, value in pairs(type(conf) == "table" and conf or {}) do
            local layer = type(key) == "string" and key:match("^(texLayer%d?)Texture$")
            if layer then
                if conf[layer .. "Enabled"] then CheckTexture(name .. " " .. scope .. "." .. key, core.TextureLayer.ResolveLayerTexture(conf, layer)) end
            elseif type(key) == "string" and key:find("Texture$") and key:lower():find("bar") then CheckTexture(name .. " " .. scope .. "." .. key, value) end
        end
    end
end
local expected = { "Modern Raid UI", "MSUF Blizzard", "Modern Dark", "Wayfarer", "Nexus", "Centered UI",
    "Steam Deck", "Portrait Focused Glow", "Cinematic", "Yulu Style" }
for index, name in ipairs(expected) do
    local choice = picker.values[index + 2]
    assert(choice.name == name and choice.compact:match("^MSUF3:"), "missing standalone preset " .. name)
    local frames = assert(core.Require("MSUF_TryDecodeCompactString", "setup smoke")(choice.compact)).payload
    if index == 2 or index == 4 or index == 8 or index == 9 then
        local path = frames.player.texLayerCustomTexturePath
        assert(path:find("Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Presets\\", 1, true), "missing Core artwork")
        assert(io.open(root .. "/" .. path:sub(#"Interface\\AddOns\\" + 1):gsub("\\", "/"), "rb")):close()
    end
    CheckTextures(name, frames)
    assert(frames.player.width and frames.target.width and frames.gf_party.width and not frames.suite)
    local raid = frames.gf_raid
    assert(not raid.enabled or raid.maxColumns * raid.unitsPerColumn >= 40, name .. " hides raid members")
    if index == 1 or index == 2 then
        local player, bars = frames.player, frames.bars
        assert(player.anchorFrameName == "UIParent" and frames.target.offsetX - player.offsetX > player.width)
        assert(not bars.classPowerAnchorToCooldown and bars.classPowerWidthMode == "custom")
        local left = player.offsetX - player.width / 2 + 2 + bars.classPowerOffsetX
        assert(left == -bars.classPowerWidth / 2, "class power must be centered without Suite")
        if index == 1 then
            assert(frames.general.castbarPlayerDetached and not frames.general.castbarPlayerAnchorToUtility)
        end
    end
end
for label, file in pairs({ ["player.texLayerTexture"] = "YuluFrame.tga", ["target.texLayerTexture"] = "YuluFrame.tga",
    ["pet.texLayerTexture"] = "YuluCompanion.tga", ["targettarget.texLayerTexture"] = "YuluCompanion.tga",
    ["gf_party.barTexture"] = "YuluParty.tga" }) do
    assert(drawn["Yulu Style " .. label] == file, "Yulu Style " .. label .. " draws " .. tostring(drawn["Yulu Style " .. label]))
end
Choose(picker, "Nexus")
-- Mainline and Forever already finished the first run in CheckFirstRun above.
-- The other clients still have the second page of their guided setup.
if flavor ~= "Mainline" and flavor ~= "Forever" then
    local originalProfile = env.MSUF_ActiveProfile
    Click("Quick setup")
    assert(env.MSUF_ActiveProfile == originalProfile, "the first step committed a profile")
end
Click()
assert(env.MSUF_ActiveProfile == "Nexus" and db.char[owner].activeProfile == "Nexus", "preset did not bind")
assert(env.MSUF_DB.player.width == 201 and env.MSUF_DB.gf_party.width == 150, "preset geometry lost")
assert(db.profiles.Default and first:IsTerminal())
-- A second launch must preserve both the original and the first copy.
picker = Picker()
assert(picker:GetValue() == "current", "configured picker did not retain the current profile")
Choose(picker, "Nexus")
Click()
assert(env.MSUF_ActiveProfile == "Nexus 2" and db.profiles.Nexus, "previous preset overwritten")
assert(core.PublicGlobals.MSUF_SwitchProfile("Default") and env.MSUF_DB.player.width == original)
assert(core.PublicGlobals.MSUF_SwitchProfile("Nexus 2"))
core.DefaultsSchema.Persist(db)
local Corpus = dofile(root .. "/tools/profile_corpus_golden.lua")
local after = Corpus.NewWorld(root, flavor, "Tester-Realm")
Corpus.Login(after, { MSUF_GlobalDB = db }, true)
assert(after.env.MSUF_ActiveProfile == "Nexus 2" and after.env.MSUF_DB.player.width == 201
    and after.env.MSUF_DB.gf_party.width == 150, "reload restored the factory frames")
-- Lazy Suite preset API: keys-only availability and single-key fetch avoid full list decode,
-- while falling back to GetSetupFramePresets on older Suites without those methods.
do
    local calls = { full = 0, keys = 0, one = 0 }
    local api = {
        version = 1,
        GetSetupFramePresets = function()
            calls.full = calls.full + 1
            return { { key = "yulu", name = "Yulu", compact = "MSUF3:full" } }
        end,
        GetSetupFramePresetKeys = function()
            calls.keys = calls.keys + 1
            return { { key = "yulu", name = "Yulu", available = true } }
        end,
        GetSetupFramePreset = function(k)
            calls.one = calls.one + 1
            if k == "yulu" then return { key = "yulu", name = "Yulu", compact = "MSUF3:one" } end
        end,
    }
    after.env.MSUFSuite = { API = api }
    local sl = after.core.SuiteLink
    local list = sl.SetupFramePresets({ keysOnly = true })
    assert(calls.keys == 1 and calls.full == 0 and list[1].available == true, "keysOnly did not use GetSetupFramePresetKeys")
    local one = sl.SetupFramePresets({ key = "yulu" })
    assert(calls.one == 1 and calls.full == 0 and one[1] and one[1].compact == "MSUF3:one", "single key did not use GetSetupFramePreset")
    api.GetSetupFramePresetKeys, api.GetSetupFramePreset = nil, nil
    local fallbackKeys = sl.SetupFramePresets({ keysOnly = true })
    local fallbackOne = sl.SetupFramePresets({ key = "yulu" })
    assert(calls.full == 2 and fallbackKeys[1].compact == "MSUF3:full" and fallbackOne[1].compact == "MSUF3:full",
        "older Suite fallback did not use GetSetupFramePresets")
end
print("PASS first-run frame choice, handoff and standalone persistence (" .. flavor .. ")")
