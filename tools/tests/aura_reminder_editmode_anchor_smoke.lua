-- A fixed reminder's first preview icon stays at its configured anchor even
-- when the reminder grows from a different corner.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local h = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor)
h:RunDeferred()
local core, A3 = h.core, h.core.MSUF_Auras3
local auras = A3.EnsureDB()
auras.enabled, auras.showPlayer = true, true
local Model = A3.MenuModel
-- A custom container without a compiled lane (a reminder, no spells yet, or switched off) wears its own aura type's look.
do
    local env = h.env
    local target = env.CreateFrame("Frame", "MSUF_target", env.UIParent)
    target:SetSize(200, 100)
    target.MSUFUnitKey, target.MSUFSpec = "target", { width = 200, height = 100, portrait = { shape = "CIRCLE" } }
    env.MSUF_target, auras.showTarget = target, true
    core.ExportPublic("MSUF_UnitEditModeActive", true)
    core.ExportPublic("MSUF_UnitPreviewActive", true)
    for kind, shape in pairs({ buff = "CIRCLE", debuff = "HEXAGON", targetDots = "ROUNDED" }) do
        Model.WriteSharedAppearanceIconShape(kind, shape)
        Model.WriteSharedAppearanceValue(kind, "styleSkin", ({ CIRCLE = "RING", HEXAGON = "HEX", ROUNDED = "GLASS" })[shape])
    end
    A3.BumpRuntimeConfig()
    local styles, paint = {}, A3.ApplyIconStyleSkinned
    A3.ApplyIconStyleSkinned = function(icon, style, ...) styles[icon] = style return paint(icon, style, ...) end
    local function Look(index, enabled, auraType, spells, reminder, shape, skin)
        local container = Model.CustomContainer("target", index, true)
        container.enabled, container.auraType, container.spellIDs = enabled, auraType, spells
        container.placed.reminderEnabled = reminder
        A3.InvalidateUnitRuntimeConfig("target")
        A3.EditMode.RefreshUnit("target")
        local icon = A3.EditMode.groups.target["custom" .. index]._icons[1]
        local style = styles[icon]
        local name = ("custom %d %s spells=%q reminder=%s"):format(index, auraType, spells, tostring(reminder))
        assert(icon._msufA3IconShape == shape, name .. " is drawn as " .. tostring(icon._msufA3IconShape))
        assert(style and style.skin and style.skin.id == skin, name .. " wears " .. tostring(style and style.skin and style.skin.id))
    end
    Look(1, true, "BUFF", "1459", true, "CIRCLE", "RING")
    Look(1, true, "DEBUFF", "589", true, "HEXAGON", "HEX")
    Look(2, true, "DEBUFF", "", false, "HEXAGON", "HEX")
    Look(2, true, "BUFF", "", false, "CIRCLE", "RING")
    Look(3, true, "DEBUFF", "589", false, "HEXAGON", "HEX")
    local dots = Model.CustomContainer("target", 4, true)
    dots.targetDots, dots.customSpellIDs = true, "589"
    Look(4, false, "DEBUFF", "589", false, "ROUNDED", "GLASS")
    A3.ApplyIconStyleSkinned = paint
    local function CheckBar(index, reminder, expectIcon, expectBar)
        local placed = Model.CustomContainer("target", index, true).placed
        placed.reminderEnabled = reminder
        A3.InvalidateUnitRuntimeConfig("target")
        A3.EditMode.RefreshUnit("target")
        assert(A3.RefreshEditPreviewAnimation("target", 0.5), "missing preview animation")
        local group = A3.EditMode.groups.target["custom" .. index]
        local cell = group._icons[1]
        assert(group:IsShown() and cell:IsShown(), "missing custom preview")
        assert(cell.Icon:IsShown() == expectIcon and cell.DurationBar:IsShown() == expectBar,
            ("custom %d reminder=%s %s icon=%s bar=%s"):format(index, tostring(reminder), placed.durationBarDisplay,
                tostring(cell.Icon:IsShown()), tostring(cell.DurationBar:IsShown())))
    end
    local custom = Model.CustomContainer("target", 2, true)
    custom.enabled, custom.auraType, custom.spellIDs = true, "BUFF", ""
    local placed = custom.placed
    placed.showDurationBar, placed.durationBarDisplay = true, "BAR_ONLY"
    CheckBar(2, false, false, true) -- Empty active placeholder.
    CheckBar(2, true, not core.Client.IsClassic, core.Client.IsClassic)
    custom.spellIDs = "1459"
    CheckBar(2, false, false, true)
    CheckBar(2, true, not core.Client.IsClassic, core.Client.IsClassic)
    CheckBar(2, false, false, true)
    placed.durationBarDisplay = "OVERLAY"
    CheckBar(2, true, true, core.Client.IsClassic)
    CheckBar(2, false, true, true)
    placed.showDurationBar = false
    CheckBar(2, true, true, false)

    -- The stack count sits at every anchor the menu offers, compiled lane and placeholder alike.
    placed.reminderEnabled = false
    local stackAnchor = placed.stackAnchor
    for _, spells in ipairs({ "1459", "" }) do
        custom.spellIDs = spells
        for _, anchor in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }) do
            placed.stackAnchor = anchor
            A3.InvalidateUnitRuntimeConfig("target")
            A3.EditMode.RefreshUnit("target")
            local shown = A3.EditMode.groups.target.custom2._icons[1].Count:GetPoint(1)
            assert(shown == anchor, ("spells=%q: Stack anchor %s is previewed at %s"):format(spells, anchor, tostring(shown)))
        end
    end
    placed.stackAnchor, custom.spellIDs = stackAnchor, "1459"
    dots.placed.showDurationBar, dots.placed.durationBarDisplay = true, "BAR_ONLY"
    CheckBar(4, true, false, true) -- Presets ignore a stale reminder flag.

    -- Sample stack counts wear the live colour: Classic reads its saved stack colour (white by default), Retail the font colour.
    local general, classic = env.MSUF_DB.general, core.Client.IsClassic
    local function RGB(region)
        local r, g, b = region:GetTextColor()
        return ("%.2f/%.2f/%.2f"):format(r or -1, g or -1, b or -1)
    end
    local function StackColor(label, r, g, b, saved, expected)
        general.useCustomFontColor = true
        general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB = r, g, b
        general.aurasStackCountColor = saved
        local font = ("%.2f/%.2f/%.2f"):format(r, g, b)
        expected = classic and expected or font
        A3.EditMode.HideUnit("target")
        A3.BumpRuntimeConfig()
        A3.EditMode.RefreshUnit("target")
        for _, kind in ipairs({ "buff", "debuff" }) do
            if classic then
                local config = A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes[kind]
                local lane = { config = config, frame = target, root = target, unit = "target", mine = {}, visibleByID = {} }
                local count = A3._ClassicBackend.Buttons.EnsureButton(lane, 1).Count
                assert(RGB(count) == expected, label .. ": live " .. kind .. " stacks are " .. RGB(count))
            end
            local icon = A3.EditMode.groups.target[kind]._icons[1]
            assert(RGB(icon.Count) == expected,
                label .. ": Edit Mode " .. kind .. " stacks are " .. RGB(icon.Count) .. ", live " .. expected)
            assert(RGB(icon.CooldownText) == font, label .. ": Edit Mode " .. kind .. " timer is " .. RGB(icon.CooldownText))
        end
        local color = ("%.2f/%.2f/%.2f"):format(A3.GetAuraTextColor("stackText"))
        assert(color == expected, label .. ": group preview stacks are " .. color .. ", live " .. expected)
    end
    StackColor("white font", 1, 1, 1, nil, "1.00/1.00/1.00")
    StackColor("red font", 1, 0, 0, nil, "1.00/1.00/1.00")
    StackColor("red font, saved green stacks", 1, 0, 0, { 0, 1, 0 }, "0.00/1.00/0.00")
    general.useCustomFontColor, general.aurasStackCountColor = false, nil
    general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB = nil, nil, nil
    A3.BumpRuntimeConfig()

    -- Icon height: a container without a compiled lane is as high as the live one, icons and lane body alike.
    local function Height(index, enabled, spells)
        local container = Model.CustomContainer("target", index, true)
        container.enabled, container.spellIDs = enabled, spells
        A3.InvalidateUnitRuntimeConfig("target")
        A3.EditMode.RefreshUnit("target")
        local group = A3.EditMode.groups.target["custom" .. index]
        return group._icons[1]:GetWidth() .. "x" .. group._icons[1]:GetHeight() .. " in " .. group.Body:GetWidth() .. "x" .. group.Body:GetHeight()
    end
    dots.placed.showDurationBar = false
    for _, container in ipairs({ dots, custom }) do
        local layout = container.placed
        layout.size, layout.iconHeightPercent, layout.max, layout.perRow, layout.spacing = 40, 50, 8, 4, 2
        layout.showDurationBar, layout.reminderEnabled, layout.stylePadding = false, false, 0
    end
    assert(Height(4, true, "589") == "40x20 in 166x42", "live Dots on target preview: " .. Height(4, true, "589"))
    local live = A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes.custom4
    assert(live.buttonHeight == 20 and live.height == 42, ("live Dots on target icons are %s high in %s"):format(live.buttonHeight, live.height))
    assert(Height(4, false, "589") == "40x20 in 166x42", "switched-off Dots on target preview: " .. Height(4, false, "589"))
    assert(Height(2, true, "") == "40x20 in 166x42", "preview of a container without spells: " .. Height(2, true, ""))
    A3.EditMode.HideUnit("target")
end
-- A party member carries the unit "player" too: retiring the party frames leaves the samples of the Player frame alone.
do
    local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
    local w = dofile(root .. "/tools/tests/group_header_world.lua").New(root, flavor, { nativeLayout = true, beforeBoot = function(world)
        MenuWorld.InstallNativeUnitInputs(world.world)
        if flavor == "Mainline" or flavor == "Forever" then MenuWorld.InstallEmptyAuraContainer(world.world) end
        world.env.MAX_BOSS_FRAMES = 5
        world.env.GetCursorPosition = function() return 300, 400 end
        world.env.C_UnitAuras.GetUnitAuras = function() return {} end
        world.env.C_UnitAuras.GetUnitAuraBySpellID = function() return nil end
    end })
    local Auras, UF, GF = w.core.MSUF_Auras3, w.UF, w.GF
    local saved = Auras.EnsureDB()
    saved.enabled, saved.showPlayer, saved.showTarget = true, true, true
    Auras.BumpRuntimeConfig()
    GF.EnsureDB()
    local party = GF.GetConf("party")
    party.enabled, party.showPlayer = true, true
    assert(UF.Factory.SpawnAll(), "unit frames did not spawn")
    local function Roster(change)
        change()
        w:Event("GROUP_ROSTER_UPDATE")
        w:RunDeferred(5000)
    end
    local function Party() w:SetRoster({ "player", "party1", "party2" }) end
    local function Samples(moment, unit, shown)
        local groups = Auras.EditMode.groups[unit]
        for _, kind in ipairs({ "buff", "debuff" }) do
            assert(groups[kind]:IsShown() == shown, ("%s: the %s %s sample is %s"):format(moment, unit, kind, shown and "gone" or "still shown"))
        end
        local alpha = UF.frames[unit].Auras:GetAlpha()
        assert(alpha == (shown and 0 or 1), ("%s: the live %s auras are at %s"):format(moment, unit, alpha))
    end
    local SetEditMode = w.core.PublicGlobals.MSUF_SetMSUFEditModeDirect
    Roster(Party)
    local member = assert(GF.FrameForUnit("player"), "the party has no frame of the player")
    assert(member ~= UF.frames.player and member.MSUFUnitKey == "player", "the fixture's party member is not the player")
    SetEditMode(true, "player")
    w:RunDeferred(5000)
    for _, case in ipairs({
        { "a member joins", function() w:SetRoster({ "player", "party1", "party2", "party3" }) end, true },
        { "the party becomes a raid", function() w:SetRaid(3, { 2, 3 }) end },
        { "the raid becomes a party", Party, true },
        { "the player leaves the group", function() w:SetRoster({}) end },
    }) do
        Roster(case[2])
        assert((GF.FrameForUnit("player") ~= nil) == (case[3] == true), case[1] .. ": unexpected party frame of the player")
        Samples(case[1], "player", true)
        Samples(case[1], "target", true)
    end
    -- The frame that owns the samples still takes them along.
    Auras.DisableFrame(UF.frames.player)
    Samples("the Player frame is switched off", "player", false)
    Samples("the Player frame is switched off", "target", true)
    Auras.EditMode.RefreshUnit("player")
    Samples("the Player frame is back", "player", true)
    SetEditMode(false, "player")
    w:RunDeferred(5000)
    Samples("after Edit Mode", "player", false)
    Samples("after Edit Mode", "target", false)
    assert(#w.eventErrors == 0, w.eventErrors[1])
end
if core.Client.IsClassic then
    print("aura_reminder_editmode_anchor_smoke " .. flavor .. ": PASS")
    return
end
-- One aura is pinned at its anchor as an AuraSlot, without "Space around icons"; a flowing lane keeps that space.
do
    local target = h.env.MSUF_target
    local PAD, X, Y = 12, 7, 40
    target:ClearAllPoints()
    target:SetPoint("BOTTOMLEFT", h.env.UIParent, "BOTTOMLEFT", 300, 300)
    local function Place(name, kind, anchor, flows)
        A3.BumpRuntimeConfig()
        A3.InvalidateUnitRuntimeConfig("target")
        A3.EditMode.RefreshUnit("target")
        local group = A3.EditMode.groups.target[kind]
        local cell = group._icons[1]
        local lane = assert(A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes[kind], name .. ": no compiled lane")
        local _, tail = core.AuraConfig.CombinedAuraBarLanes(A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes)
        assert(lane.padding == PAD and lane.anchor == anchor, name .. ": the fixture lost its padding or anchor")
        local _, _, _, groupX, groupY = group:GetPoint(1)
        local point, _, _, cellX, cellY = cell:GetPoint(1)
        local bodyX, bodyY = A3.AnchorOffset(point, group.Body:GetWidth(), group.Body:GetHeight())
        local ownX, ownY = A3.AnchorOffset(point, cell:GetWidth(), cell:GetHeight())
        local cornerX, cornerY = A3.AnchorOffset(anchor, cell:GetWidth(), cell:GetHeight())
        local baseX, baseY = A3.AnchorOffset(anchor, target:GetWidth(), target:GetHeight())
        local x = groupX + bodyX + cellX - ownX + cornerX - baseX
        local y = groupY + bodyY + cellY - ownY + cornerY - baseY
        local wantX, wantY, width, height = X, Y, lane.buttonWidth, lane.buttonHeight
        if flows then
            -- The flow puts its first cell into the lane's growth corner, one padding inside.
            local first = lane.initialAnchor
            width, height = lane.width, lane.height
            if tail then width, height = core.AuraConfig.CombinedAuraBarBounds(lane, tail) end
            local padX, padY = A3.PaddingInset(first, PAD)
            local firstX, firstY = A3.AnchorOffset(first, width - lane.buttonWidth, height - lane.buttonHeight)
            local pinX, pinY = A3.AnchorOffset(anchor, width - lane.buttonWidth, height - lane.buttonHeight)
            wantX, wantY = X + firstX + padX - pinX, Y + firstY + padY - pinY
        end
        assert(math.abs(x - wantX) < 1e-5 and math.abs(y - wantY) < 1e-5,
            ("%s: the preview sits at %g/%g, the game at %g/%g"):format(name, x, y, wantX, wantY))
        assert(group.Body:GetWidth() == width and group.Body:GetHeight() == height, ("%s: the drag surface is %gx%g, not %gx%g"):format(
            name, group.Body:GetWidth(), group.Body:GetHeight(), width, height))
    end
    local S = A3.LaneKeySchema.LANE_SPECS.buff
    local function Buff(name, bars, max, anchor, flows)
        Model.WriteBool("target", S.showKey, true)
        Model.WriteLaneAuraBars("target", "buff", bars)
        Model.WriteNumber("target", S.maxKey, max, 0, 80)
        Model.WriteLaneStyleNumber("target", "buff", "stylePadding", PAD, 0, 16)
        Model.WriteLaneAnchor("target", "buff", anchor)
        Model.WriteNumber("target", S.xKey, X, -2000, 2000)
        Model.WriteNumber("target", S.yKey, Y, -2000, 2000)
        Place(name .. " " .. anchor, "buff", anchor, flows)
    end
    for _, anchor in ipairs({ "TOPLEFT", "CENTER", "BOTTOMRIGHT" }) do
        Buff("one aura bar", true, 1, anchor)
        Buff("one icon", false, 1, anchor)
    end
    Buff("two aura bars", true, 2, "TOPLEFT", true)
    -- Joined with the debuff bars, a single buff bar flows as well.
    Model.WriteBool("target", A3.LaneKeySchema.LANE_SPECS.debuff.showKey, true)
    Model.WriteLaneAuraBars("target", "debuff", true)
    Model.WriteLaneAuraBarStyle("target", "buff", { combineDebuffs = true })
    Buff("one aura bar joined with debuffs", true, 1, "TOPLEFT", true)
    assert(core.AuraConfig.CombinedAuraBarLanes(A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes), "the fixture joined no bars")
    Model.WriteLaneAuraBarStyle("target", "buff", {})
    Buff("one aura bar again", true, 1, "TOPLEFT")
    local custom = Model.CustomContainer("target", 1, true)
    custom.enabled, custom.auraType, custom.spellIDs, custom.placed.reminderEnabled = true, "BUFF", "1459", false
    local placed = custom.placed
    placed.anchor, placed.x, placed.y, placed.stylePadding = "TOPLEFT", X, Y, PAD
    placed.showDurationBar = true
    for _, case in ipairs({ { "BAR_ONLY", 1 }, { "OVERLAY", 1 }, { "BAR_ONLY", 2, true } }) do
        placed.durationBarDisplay, placed.max = case[1], case[2]
        Place(("custom %s, max %d"):format(case[1], case[2]), "custom1", "TOPLEFT", case[3])
    end
    -- A priority list keeps its flowing group at one aura.
    placed.max, placed.sortMethod, custom.prioritySpellIDs = 1, "CUSTOM_PRIORITY", "1459"
    Place("custom priority, max 1", "custom1", "TOPLEFT", true)
    assert(A3.ResolveUnitFrameConfig("target", target.MSUFSpec).lanes.custom1.customPriority, "the fixture has no priority lane")
    A3.EditMode.HideUnit("target")
end
local item = Model.CustomContainer("player", 1, true)
do
    local bind = Model.SetCustomContainerReminderEnchantItem
    local saved = item.reminderEnchantItem
    assert(bind("player", 1, "243734") and item.reminderEnchantItem == 243734)
    for _, text in ipairs({ "0", "000", " 0 ", "item:0" }) do
        local changed, reason = bind("player", 1, text)
        assert(changed == false and reason == "invalid" and item.reminderEnchantItem == 243734,
            "invalid item replaced binding: " .. text)
    end
    assert(bind("player", 1, "") and item.reminderEnchantItem == nil, "empty input should clear binding")
    assert(bind("player", 1, "item:243734") and item.reminderEnchantItem == 243734)
    assert(bind("player", 1, "  ") and item.reminderEnchantItem == nil, "blank input should clear binding")
    item.reminderEnchantItem = saved
end
item.enabled = true
item.spellIDs = "17, 18, 19, 20, 21"
item.placed.reminderEnabled = true
item.placed.anchor, item.placed.growth = "BOTTOMRIGHT", "RIGHTUP"
item.placed.x, item.placed.y = 11, -9
item.placed.size, item.placed.spacing = 26, 2
item.placed.max, item.placed.perRow = 8, 4
item.placed.stylePadding = 8
local frame = h.env.CreateFrame("Frame", "MSUF_player", h.env.UIParent)
frame:SetSize(200, 100)
frame.MSUFUnitKey, frame.MSUFSpec = "player", { width = 200, height = 100 }
h.env.MSUF_player = frame
core.ExportPublic("MSUF_UnitEditModeActive", true)
core.ExportPublic("MSUF_UnitPreviewActive", true)
h.env.MSUF_UnitEditModeActive, h.env.MSUF_UnitPreviewActive = true, true
A3.InvalidateUnitRuntimeConfig("player")
A3.EditMode.RefreshUnit("player")
local byUnit = assert(A3.EditMode.groups and A3.EditMode.groups.player, "missing Player reminder preview")
local group = assert(byUnit.custom1, "missing Player Custom 1 preview")
local function GrowthCorner(growth)
    local corners = { RIGHTDOWN = "TOPLEFT", RIGHTUP = "BOTTOMLEFT", LEFTDOWN = "TOPRIGHT", LEFTUP = "BOTTOMRIGHT",
        UP = "BOTTOMLEFT", DOWN = "TOPLEFT", RIGHT = "TOPLEFT", LEFT = "TOPRIGHT" }
    return assert(corners[growth], "unknown test growth " .. growth)
end
local function CheckCase(anchor, growth, perRow)
    item.placed.anchor, item.placed.growth, item.placed.perRow = anchor, growth, perRow
    A3.InvalidateUnitRuntimeConfig("player")
    A3.EditMode.RefreshUnit("player")
    local savedLane = assert(group._msufA3ReminderPreviewLane, "reminder geometry was not retained for later drag refreshes")
    assert(savedLane.anchor == anchor and savedLane.initialAnchor == GrowthCorner(growth)
        and savedLane.size == 26 and savedLane.iconH == 26,
        "a later aura lane refresh overwrote the reminder's saved geometry")
    local icon = assert(group._icons and group._icons[1], "missing first reminder preview icon")
    local point, relative, relativePoint = icon:GetPoint(1)
    local growthCorner = GrowthCorner(growth)
    assert(point == growthCorner and relative == (group.Body or group) and relativePoint == growthCorner,
        ("first reminder icon used %s/%s instead of growth corner %s"):format(tostring(point), tostring(relativePoint), growthCorner))
    local groupPoint, groupRelative, _, groupX, groupY = group:GetPoint(1)
    assert(groupPoint == "BOTTOMLEFT" and groupRelative == frame, "reminder outline no longer tracks the unit frame")
    local frameBaseX, frameBaseY = A3.AnchorOffset(anchor, frame:GetWidth(), frame:GetHeight())
    local cfgIconX, cfgIconY = A3.AnchorOffset(anchor, icon:GetWidth(), icon:GetHeight())
    local bodyX, bodyY = A3.AnchorOffset(growthCorner, group.Body:GetWidth(), group.Body:GetHeight())
    local iconX, iconY = A3.AnchorOffset(growthCorner, icon:GetWidth(), icon:GetHeight())
    local _, _, _, slotX, slotY = icon:GetPoint(1)
    assert(math.abs(groupX + bodyX + slotX - iconX - (frameBaseX + item.placed.x - cfgIconX)) < 1e-5
        and math.abs(groupY + bodyY + slotY - iconY - (frameBaseY + item.placed.y - cfgIconY)) < 1e-5,
        "reminder slot 1 moved from its configured unit-frame anchor")
    for i = 1, 5 do
        local cell = assert(group._icons[i], "missing fixed reminder cell " .. i)
        local _, cellParent, _, cellX, cellY = cell:GetPoint(1)
        local anchorX, anchorY = A3.AnchorOffset(growthCorner, cell:GetWidth(), cell:GetHeight())
        local left, bottom = bodyX + cellX - anchorX, bodyY + cellY - anchorY
        assert(cellParent == (group.Body or group)
            and left >= -1e-5 and bottom >= -1e-5
            and left + cell:GetWidth() <= group.Body:GetWidth() + 1e-5
            and bottom + cell:GetHeight() <= group.Body:GetHeight() + 1e-5,
            "a fixed reminder cell escaped the outline/drag surface")
    end
    local expectedWidth = (growth == "UP" or growth == "DOWN") and 26 or 82
    local expectedHeight = (growth == "UP" or growth == "DOWN") and 138 or 54
    assert(group.Body:GetWidth() == expectedWidth and group.Body:GetHeight() == expectedHeight,
        ("reminder hitbox was %sx%s, expected %sx%s"):format(group.Body:GetWidth(), group.Body:GetHeight(), expectedWidth, expectedHeight))
    assert(group:GetWidth() == expectedWidth and group:GetHeight() == expectedHeight + 18,
        "reminder outline/drag surface does not cover its fixed-slot grid")
    assert(group:IsShown(), "fixed reminder preview was hidden")
end
for _, anchor in ipairs({ "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }) do
    for _, growth in ipairs({ "RIGHTDOWN", "RIGHTUP", "LEFTDOWN", "LEFTUP", "UP", "DOWN" }) do
        CheckCase(anchor, growth, 3)
    end
end
CheckCase("BOTTOMRIGHT", "RIGHTUP", 3)
local _, _, _, bottomRightX = group:GetPoint(1)
CheckCase("CENTER", "UP", 3)
local _, _, _, centerUpX = group:GetPoint(1)
CheckCase("BOTTOMLEFT", "RIGHTDOWN", 3)
local _, _, _, bottomLeftX = group:GetPoint(1)
assert(math.abs(bottomRightX - 185) < 1e-5 and math.abs(centerUpX - 98) < 1e-5 and math.abs(bottomLeftX - 11) < 1e-5,
    "fixed reminder preview missed the concrete 200x100 anchor geometry")
print("aura_reminder_editmode_anchor_smoke " .. flavor .. ": PASS")
