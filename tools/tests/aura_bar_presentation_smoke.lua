-- aura_bar_presentation_smoke.lua <root> <flavor>
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local cursorX, cursorY, mouseHeld = 300, 400, false
local mw = MenuWorld.Open(root, flavor, { page = "home", keepFlush = true, beforeCore = function(world)
    local methods = world.widgets.Methods
    world.env.GetCursorPosition = function() return cursorX, cursorY end
    world.env.IsMouseButtonDown = function(button) return button == "LeftButton" and mouseHeld end
    world.env.C_AddOns.IsAddOnLoaded = function() return true end
    if flavor == "Mainline" or flavor == "Forever" then
        world.env.UnitIsPlayerControlledOrGroupMember = function(unit)
            return unit == "player" or unit:match("^party%d+$") ~= nil or unit:match("^raid%d+$") ~= nil
        end
    end
    world.env.AnchorUtil = { FlowDirection = { Left = -1, Right = 1, Down = -1, Up = 1 },
        FlowLayoutAxis = { Horizontal = 0, Vertical = 1 } }
    local function Noop() end
    for _, method in ipairs({ "AddAuraSlot", "AddItemEnchantment", "SetAuraSlotFilterString",
        "SetAuraSlotCandidateFilters", "SetAuraSlotSortMethod", "SetFlowLayoutAnchorPoint" }) do
        methods[method] = Noop
    end
    function methods:SetFlowLayoutAxis(axis) self.auraSmokeAxis = axis end
    function methods:SetFlowLayoutGrowthDirection(x, y) self.auraSmokeX, self.auraSmokeY = x, y end
    function methods:SetFlowLayoutMaximumLineSize(size) self.auraSmokeLimit = size end
    function methods:SetEnabled(enabled) self.auraSmokeEnabled = enabled end
    function methods:SetUnit(unit) self.auraSmokeUnit = unit end
    function methods:GetUnit() return self.auraSmokeUnit end
    function methods:AddAuraGroup(key, filter, options)
        self.auraSmokeGroups = self.auraSmokeGroups or {}
        assert(not self.auraSmokeGroups[key], "native AuraGroup was registered twice")
        self.auraSmokeGroups[key] = { filter = filter, max = options.maxFrameCount }
    end
    function methods:SetAuraGroupFilterString(key, filter) self.auraSmokeGroups[key].filter = filter end
    function methods:SetAuraGroupCandidateFilters(key, filters) self.auraSmokeGroups[key].candidates = filters end
    function methods:SetAuraGroupSortMethod(key, sort) self.auraSmokeGroups[key].sort = sort end
    function methods:UpdateAllAuras() end
    function methods:GetOnUpdateMode() return 2 end -- a working container has its update scheduled right after a request
    function methods:SetAuraGroupMaxFrameCount(key, count) self.auraSmokeGroups[key].max = count end
    function methods:SetAuraGroupLayout(key, layout) self.auraSmokeGroups[key].layout = layout end
    function methods:SetOrientation(value) self.orientation = value end
    function methods:SetReverseFill(value) self.reverseFill = value end
    local setIconTexture = methods.SetTexture
    function methods:SetTexture(texture, ...)
        self.auraBarSmokeArtwork = texture
        if setIconTexture then return setIconTexture(self, texture, ...) end
    end
    local setTexture = methods.SetStatusBarTexture
    function methods:SetStatusBarTexture(texture, ...)
        self.auraBarSmokeTexture = texture
        return setTexture(self, texture, ...)
    end
    local setBarColor, setVertexColor = methods.SetStatusBarColor, methods.SetVertexColor
    function methods:SetStatusBarColor(r, g, b, a)
        self.auraBarSmokeColor = { r, g, b, a }
        return setBarColor(self, r, g, b, a)
    end
    function methods:SetVertexColor(r, g, b, a)
        self.auraBarSmokeVertex = { r, g, b, a }
        return setVertexColor(self, r, g, b, a)
    end
    local setValue = methods.SetValue
    function methods:SetValue(value, ...)
        self.auraBarSmokeValue = value
        return setValue(self, value, ...)
    end
end })
local core, env, menu = mw.core, mw.env, mw.M
local auras, groupFrames = core.MSUF_Auras3, core.GF
local model = auras.MenuModel
local native = flavor == "Mainline" or flavor == "Forever"

local function AssertLegacyImport()
    local profile = {
        auras3 = {
            shared = { buffShowDurationBar = true, buffDurationBarDisplay = "BAR_ONLY" },
            perUnit = { target = { overrideLayout = true, layout = {
                buffShowDurationBar = false,
                debuffShowDurationBar = true, debuffDurationBarDisplay = "BAR_ONLY", debuffDurationBarDirection = "ELAPSED",
            } } },
        },
        gf_party = { auras = {
            enabled = true, renderer = "CUSTOM",
            buff = { enabled = true, showDurationBar = true, durationBarDisplay = "BAR_ONLY" },
            debuff = { showDurationBar = true, durationBarDisplay = "OVERLAY" },
        } },
    }
    core.ProfileNormalize.TranslateProfileToCurrent(profile, { source = "legacy_aura_import", markProfile = true })
    auras.NormalizeProfileDB(profile)
    groupFrames.RepairGroupDB(profile)
    local target = profile.auras3.perUnit.target.layoutShared
    local party = profile.gf_party.auras
    assert((profile.auras3.shared.buffShowAuraBars == true) == native, "legacy shared buff lost")
    assert(target.buffShowAuraBars ~= true, "legacy per-unit Off lost to shared preference")
    assert((target.debuffShowAuraBars == true) == native, "legacy unit Style setting lost")
    assert((party.buff.showAuraBars == true) == native, "legacy group buff lost")
    assert(party.debuff.showAuraBars ~= true, "icon overlay promoted to a full bar")
    if native then
        assert(target.debuffDurationBarDirection == "ELAPSED", "legacy elapsed timer lost")
        assert(party.debuff.showDurationBar and party.debuff.durationBarDisplay == "OVERLAY", "group icon overlay lost")
        assert(party.renderer == "CUSTOM" and party.enabled and party.buff.enabled, "group bar would remain hidden")
    end
end

AssertLegacyImport()

-- Boss and Arena are one menu scope each: an edit reaches every frame of the
-- family through the queued apply and leaves the other units' configs cached.
local function AssertFamilyEdit(family)
    local units = auras.LaneKeySchema.UNIT_FAMILIES[family]
    local function Size(unit) return auras.BuildAuraLaneMetrics(auras.ResolveUnitFrameConfig(unit), "buff").size end
    for _, unit in ipairs(units) do assert(Size(unit) ~= 48, "the edit must change the size of " .. unit) end
    local targetConfig = auras.ResolveUnitFrameConfig("target")
    model.WriteNumber(family, "buffGroupIconSize", 48, 1, 128)
    menu.AuraControls.ApplyUnit(nil, family, "AURAS3_UNIT_SIZE")
    menu.ApplyService.Flush()
    for _, unit in ipairs(units) do assert(Size(unit) == 48, "the " .. family .. " aura edit left the old size on " .. unit) end
    assert(auras.ResolveUnitFrameConfig("target") == targetConfig, "the " .. family .. " aura edit recompiled the target")
end
AssertFamilyEdit("boss")
AssertFamilyEdit("arena")

local db = env.MSUF_DB
local target = db.auras3.perUnit.target.layoutShared
db.auras3.enabled, db.auras3.showTarget = true, true
target.showBuffs, target.maxBuffs = true, 3
target.buffShowDurationBar, target.buffDurationBarDisplay = true, "BAR_ONLY"
target.buffDurationBarDirection = "ELAPSED"
target.buffShowAuraBars = nil
auras.NormalizeProfileDB(db)
assert((target.buffShowAuraBars == true) == native, "canonical unit Style migration did not respect client")
if not native then
    print("aura_bar_presentation_smoke " .. flavor .. ": legacy migration gated")
    return
end

local fill = {
    { "RIGHT", "HORIZONTAL", false, "LEFT" }, { "LEFT", "HORIZONTAL", true, "RIGHT" },
    { "UP", "VERTICAL", false, "OUTSIDE_LEFT" }, { "DOWN", "VERTICAL", true, "OUTSIDE_RIGHT" },
}
local function AssertFill(sample, direction)
    assert(sample and sample:IsShown(), "expected a visible native-status-bar sample")
    assert(sample.orientation == direction[2] and sample.reverseFill == direction[3], "fill direction " .. direction[1])
end

local function AssertColor(actual, r, g, b, a)
    assert(actual and math.abs(actual[1] - r) < 0.0001 and math.abs(actual[2] - g) < 0.0001
        and math.abs(actual[3] - b) < 0.0001 and math.abs(actual[4] - a) < 0.0001, "aura bar color mismatch")
end

local function AssertAppearance(sample, lane, placement)
    local appearance = assert(lane.auraBarAppearance)
    local icon = assert(sample._msufA3AuraBarIcon)
    local side = placement:find("LEFT", 1, true) and "LEFT" or "RIGHT"
    assert(icon:IsShown() and icon:GetWidth() == appearance.iconSize, "missing or wrongly sized aura icon")
    assert(appearance.iconAnchor == side and icon:GetPoint(1) == side, "aura icon placed on the wrong side")
    if placement:find("OUTSIDE", 1, true) then
        assert(lane.buttonWidth == appearance.barWidth + appearance.iconSize + 4, "outside icon footprint lost its gap")
    else
        assert(appearance.barWidth == lane.buttonWidth, "inside icon escaped the bar")
    end
    assert(sample.auraBarSmokeTexture == appearance.texture, "preview lost selected bar texture")
    local outline = appearance.outlineTexture and sample._msufA3AuraBarEdge or sample._msufA3AuraBarStrips
    assert(outline[1]:IsShown(), "solid or textured bar outline was not painted")
    AssertColor(sample.auraBarSmokeColor, 0.32, 0, 0.72, 0.86)
    AssertColor(outline[1].auraBarSmokeVertex, 0.2, 0.66, 0, 1)
end

local function Appearance(placement)
    return { iconPlacement = placement, iconSize = 100, iconGap = 4, texture = "Blizzard",
        outline = placement == "RIGHT" and "BLIZZARD" or "SOLID", outlineThickness = 2,
        fillColorMode = "CUSTOM", fillColor = { 0.32, 0, 0.72 },
        outlineColorMode = "CUSTOM", outlineColor = { 0.2, 0.66, 0 } }
end

assert(mw:Select("uf_target"))
local host = env.CreateFrame("Frame", nil, env.UIParent)
host:SetSize(500, 300)
local scene = menu.PreviewHelpers.NewRuntimeUnitSurface(host, "target", {})
local layoutFrame = env.CreateFrame("Frame", nil, env.UIParent)
layoutFrame:SetSize(150, 30)
layoutFrame:SetPoint("CENTER")
layoutFrame:Show()
auras._runtimeFrames = auras._runtimeFrames or {}
auras._runtimeFrames.target = layoutFrame
local editState = core.PublicGlobals.MSUF_EditState
editState.active = true
core.ExportPublic("MSUF_UnitPreviewActive", true)
db.auras3.shared.showInEditMode = true

local function AssertReflow(icons, tick)
    local first, survivor = assert(icons[1]), assert(icons[2])
    local _, _, _, firstX, firstY = first:GetPoint(1)
    local _, _, _, oldX, oldY = survivor:GetPoint(1)
    local axis = firstX ~= oldX and 4 or 5
    local function Position(icon) return select(axis, icon:GetPoint(1)) end
    local firstPos, oldPos = axis == 4 and firstX or firstY, axis == 4 and oldX or oldY
    local texture = survivor.Icon or survivor._texture
    local artwork = assert(texture.auraBarSmokeArtwork)
    assert(first:IsShown() and survivor:IsShown() and firstPos ~= oldPos)
    tick(2.59)
    assert(first:IsShown() and first:GetAlpha() == 1 and Position(survivor) == oldPos,
        "preview moved or dimmed an aura before expiry")
    tick(2.6)
    assert(not first:IsShown() and first:GetAlpha() == 1, "expired aura must hide immediately without fading")
    assert(survivor:IsShown() and Position(survivor) == firstPos and survivor:GetAlpha() == 1
        and texture.auraBarSmokeArtwork == artwork, "surviving aura must snap into the compact slot with its own artwork")
    tick(5.99)
    assert(not first:IsShown() and Position(survivor) == firstPos, "preview rearranged icons before the next aura appeared")
    tick(6.09)
    assert(first:IsShown() and first:GetAlpha() > 0 and first:GetAlpha() < 1, "returning icon skipped the entrance")
    assert(survivor:GetAlpha() == 1 and Position(survivor) == oldPos, "only the returning aura should animate")
    tick(6.19)
    assert(first:IsShown() and first:GetAlpha() == 1 and Position(survivor) == oldPos,
        "preview cycle did not restore its original opacity and positions")
    tick(3)
    tick()
    assert(first:IsShown() and Position(survivor) == oldPos, "stopping the preview left the sample compacted")
    db.general.reduceMotion = true
    tick(2.74)
    assert(not first:IsShown() and Position(survivor) == firstPos, "reduced motion should compact without sliding")
    tick(6)
    assert(first:IsShown() and Position(survivor) == oldPos, "reduced motion broke the preview cycle")
    db.general.reduceMotion = nil
    tick()
end

do
    local defensive = model.CustomContainer("player", 4, true)
    defensive.enabled, defensive.portraitIcon = true, false
    defensive.placed.anchor, defensive.placed.growth = "TOPLEFT", "RIGHTDOWN"
    defensive.placed.size, defensive.placed.spacing = 21, 1
    defensive.placed.iconHeightPercent = 143
    defensive.placed.max, defensive.placed.perRow = 3, 3
    defensive.placed.animateAppearance = true
    defensive.spellIDs = "871, 5277"
    db.auras3.showPlayer = true
    local player = db.auras3.perUnit.player
    player.overrideLayout = true
    player.layoutShared.showBuffs, player.layoutShared.maxBuffs = true, 2
    player.layoutShared.buffGrowthX, player.layoutShared.buffGrowthY = "RIGHT", "DOWN"
    player.layoutShared.buffShowAuraBars = false
    db.auras3.shared.animateNewIcons = true
    auras.BumpRuntimeConfig()
    local defensiveLane = auras.ResolveUnitFrameConfig("player").lanes.custom4
    assert(defensiveLane.animateAppearance)
    assert(defensiveLane.buttonWidth == 21 and defensiveLane.buttonHeight == 30 and defensiveLane.height == 30)
    assert(defensiveLane.stepX == 22 and defensiveLane.stepY == 31)
    defensive.placed.animateNewIcons = false
    auras.BumpRuntimeConfig()
    local override = auras.ResolveUnitFrameConfig("player").lanes
    assert(not override.custom4.animateAppearance and override.buff.animateAppearance,
        "a Custom Aura opt-out did not override the shared animation setting")
    defensive.placed.animateNewIcons = nil
    auras.BumpRuntimeConfig()

    local playerFrame = env.CreateFrame("Frame", nil, env.UIParent)
    playerFrame:SetSize(150, 30)
    playerFrame:SetPoint("CENTER")
    playerFrame:Show()
    auras._runtimeFrames.player = playerFrame
    auras.RefreshEditPreview("player")
    local edit = assert(auras.EditMode.groups.player.custom4)
    local surface = menu.PreviewHelpers.NewRuntimeUnitSurface(host, "player", {})
    local preview = assert(surface:Refresh())
    local menuIcons, menuBuffs = {}, {}
    for _, icon in ipairs(preview._msufGFFrameAuraPreviews) do
        if icon._sceneAuraLane and icon._sceneAuraLane.appearanceKind == "playerDefensives" then
            menuIcons[#menuIcons + 1] = icon
        elseif icon._sceneAuraLane and icon._sceneAuraLane.appearanceKind == "buff" then
            menuBuffs[#menuBuffs + 1] = icon
        end
    end
    for _, row in ipairs({ edit._icons, menuIcons }) do
        assert(row[1]:GetWidth() == 21 and row[1]:GetHeight() == 30, "defensive preview crops the rectangular icon")
    end

    local function TickEdit(elapsed)
        if elapsed then assert(auras.RefreshEditPreviewAnimation("player", elapsed))
        else auras.RefreshEditPreview("player") end
    end
    AssertReflow(edit._icons, TickEdit)
    AssertReflow(auras.EditMode.groups.player.buff._icons, TickEdit)
    AssertReflow(menuIcons, function(elapsed) surface.root:SetClock(elapsed) end)
    AssertReflow(menuBuffs, function(elapsed) surface.root:SetClock(elapsed) end)
end

for _, direction in ipairs(fill) do
    model.WriteLaneAuraBarFill("target", "buff", direction[1])
    model.WriteLaneAuraBarStyle("target", "buff", Appearance(direction[4]))
    assert(model.ReadLaneAuraBarStyle("target", "buff").iconPlacement == direction[4])
    assert(model.ReadLaneAuraBarFill("target", "buff") == direction[1])
    auras.BumpRuntimeConfig()
    local lane = auras.ResolveUnitFrameConfig("target").lanes.buff
    assert(lane.auraBarFill == direction[1] and lane.durationBarDirection == "ELAPSED")
    assert(lane.verticalGrowth and lane.perRow == 1 and lane.buttonWidth > lane.buttonHeight)
    local frame = scene:Refresh()
    local visual = frame._msufGFFrameAuraPreviews[1]
    AssertFill(visual._msufA3AuraBarSample, direction)
    AssertAppearance(visual._msufA3AuraBarSample, lane, direction[4])
    assert(visual:GetWidth() == lane.buttonWidth and visual:GetHeight() == lane.buttonHeight, "unit preview dimensions differ")

    auras.RefreshEditPreview("target")
    local mover = auras.EditMode.groups.target.buff
    assert(mover.Body:GetWidth() == lane.width and mover.Body:GetHeight() == lane.height, "Edit Mode bounds differ")
    local editBar = mover._icons[1]._msufA3AuraBarSample
    AssertFill(editBar, direction)
    AssertAppearance(editBar, lane, direction[4])
    assert(auras.RefreshEditPreviewAnimation("target", 1))
    local previous = editBar.auraBarSmokeValue
    assert(auras.RefreshEditPreviewAnimation("target", 4) and editBar.auraBarSmokeValue ~= previous,
        "Edit Mode did not update the bar through its existing preview clock")
end

local function AssertNativeColorBinding(lane, expectedCount, mode, outline)
    local painter = auras.MockAuraPainter
    local button = painter.NewNativeSample(host, { name = "Buff", duration = 20, remaining = 7 })
    local bindings = {}
    function button:SetCancelAuraButtons() end
    function button:SetMouseMotionEnabled() end
    function button:SetMouseClickEnabled() end
    function button:ClearDispelTypeTextures() bindings = {} end
    function button:AddDispelTypeTexture(texture, options)
        local parent = texture:GetParent()
        while parent and parent ~= self do parent = parent:GetParent() end
        assert(parent == self, "tint target is outside the native aura button")
        assert(options.showAlways and options.style == env.Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset)
        bindings[#bindings + 1] = { texture = texture, map = options.customDispelColorMap }
    end
    auras.Runtime.ButtonVisuals.PrepareAuraButton(button, lane, 1)
    assert(#bindings == expectedCount, "native aura bar tint bound the wrong number of textures")
    if expectedCount == 0 then return end
    assert(bindings[1].texture == button._msufA3DurationBar:GetStatusBarTexture(),
        "automatic fill missed the native StatusBar texture")
    local map = bindings[1].map
    local r, g, b = auras.GetDispelTypeColor("Magic")
    if mode == "DARK" then r, g, b = 0.05 + 0.36 * r, 0.05 + 0.36 * g, 0.05 + 0.36 * b end
    AssertColor({ map.Magic:GetRGBA() }, r, g, b, 1)
    assert(map[""] == map.None and map.Enrage == map.None, "untyped native colors diverged from the lane fallback")
    local edge, bright = bindings[2].texture, bindings[2].map
    local expectedEdge = outline == "BLIZZARD" and button._msufA3DurationBar._msufA3AuraBarEdge
        or button._msufA3DurationBar._msufA3AuraBarStrips
    assert(edge == expectedEdge[1], "automatic outline missed the selected border")
    AssertColor({ bright.None:GetRGBA() }, 0.28, 0.72, 0.49, 1)
end

local function AssertDefensiveAppearanceAnimation()
    local defensive = db.auras3.customContainers.perUnit.player.items[4]
    defensive.enabled, defensive.portraitIcon, defensive.placed.growth = true, false, "RIGHTDOWN"
    local function Lane(enabled, reduced)
        defensive.placed.animateNewIcons = enabled
        db.general.reduceMotion = reduced
        auras.InvalidateUnitRuntimeConfig("player")
        return assert(auras.ResolveUnitFrameConfig("player").lanes.custom4)
    end
    local disabled, enabled, reduced = Lane(false, false), Lane(true, false), Lane(true, true)
    assert(enabled.animateAppearance == true and not disabled.animateAppearance and reduced.animateAppearance == true,
        "menu motion must leave the live aura setting in control")
    assert(enabled._msufA3StructuralSignature ~= disabled._msufA3StructuralSignature
        and enabled._msufA3StructuralSignature == reduced._msufA3StructuralSignature,
        "native owner should only rebuild on an aura motion change")

    local function Binding(lane)
        local button = auras.MockAuraPainter.NewNativeSample(host, { name = "Defensive", duration = 8, remaining = 5 })
        local groups, binding = 0
        function button:SetCancelAuraButtons() end
        function button:SetMouseMotionEnabled() end
        function button:SetMouseClickEnabled() end
        function button:CreateAnimationGroup()
            groups = groups + 1
            local group = {}
            function group:CreateAnimation(kind)
                local animation = { kind = kind }
                function animation:SetOffset(x, y) self.x, self.y = x, y end
                function animation:SetOrder(order) self.order = order end
                function animation:SetDuration(seconds) self.seconds = seconds end
                function animation:SetSmoothing(smoothing) self.smoothing = smoothing end
                function animation:SetFromAlpha(alpha) self.fromAlpha = alpha end
                function animation:SetToAlpha(alpha) self.toAlpha = alpha end
                self[#self + 1] = animation
                return animation
            end
            return group
        end
        function button:AddAuraShownAnimation(group) binding = group end
        auras.Runtime.ButtonVisuals.PrepareAuraButton(button, lane, 1)
        return groups, binding
    end
    assert(Binding(disabled) == 0 and Binding(reduced) == 1)
    db.auras3.shared.animateNewIcons, db.general.reduceMotion = true, false
    auras.InvalidateUnitRuntimeConfig("player")
    local regular = assert(auras.ResolveUnitFrameConfig("player").lanes.buff)
    assert(regular.animateAppearance and Binding(regular) == 1, "shared native animation did not reach ordinary Buff icons")
    local barOnly = {}
    for key, value in pairs(regular) do barOnly[key] = value end
    barOnly.showDurationBar, barOnly.durationBarDisplay = true, "BAR_ONLY"
    assert(Binding(barOnly) == 0, "icon animation reached a native duration bar with no icon")
    db.auras3.shared.animateNewIcons = nil
    auras.InvalidateUnitRuntimeConfig("player")
    local groups, binding = Binding(enabled)
    assert(groups == 1 and #binding == 3 and binding[1].kind == "Translation" and binding[1].order == 1)
    assert(binding[1].x == 6 and binding[1].y == 0 and binding[2].x == -6 and binding[2].y == 0)
    assert(binding[2].order == 2 and binding[3].kind == "Alpha" and binding[3].order == 2
        and binding[3].fromAlpha == 0 and binding[3].toAlpha == 1 and binding[3].seconds == binding[2].seconds)
    Lane(false, false)
end

AssertDefensiveAppearanceAnimation()

local function AssertAuraBarColors(mode, outline, expectedCount)
    local style = Appearance("LEFT")
    style.fillColorMode, style.outlineColorMode, style.outline = mode, "AUTO", outline
    model.WriteLaneAuraBarStyle("target", "buff", style)
    auras.BumpRuntimeConfig()
    local lane = auras.ResolveUnitFrameConfig("target").lanes.buff
    local unit = scene:Refresh()._msufGFFrameAuraPreviews[1]._msufA3AuraBarSample
    auras.RefreshEditPreview("target")
    local edit = auras.EditMode.groups.target.buff._icons[1]._msufA3AuraBarSample
    local r, g, b = 0.28, 0.72, 0.49
    if mode == "DARK" then r, g, b = 0.05 + 0.36 * r, 0.05 + 0.36 * g, 0.05 + 0.36 * b end
    AssertColor(unit.auraBarSmokeColor, r, g, b, 1)
    AssertColor(edit.auraBarSmokeColor, r, g, b, 1)
    for _, sample in ipairs({ unit, edit }) do
        local border = outline == "BLIZZARD" and sample._msufA3AuraBarEdge or sample._msufA3AuraBarStrips
        AssertColor(border[1].auraBarSmokeVertex, 0.28, 0.72, 0.49, 1)
    end
    AssertNativeColorBinding(lane, expectedCount, mode, outline)
end

env.MSUF_DB.general.dispelTypeColorOverrides = { Magic = { 0.22, 0.86, 0.6 } }
auras.InvalidateNativeVisualInputs()
AssertAuraBarColors("AUTO", "SOLID", 5)
AssertAuraBarColors("DARK", "BLIZZARD", 9)
model.WriteLaneAuraBarStyle("target", "buff", Appearance("RIGHT"))
auras.BumpRuntimeConfig()
AssertNativeColorBinding(auras.ResolveUnitFrameConfig("target").lanes.buff, 0)

model.WriteLaneAuraBars("target", "debuff", true)
model.WriteLaneAuraBarStyle("target", "debuff", { fillColorMode = "AUTO", outline = "SOLID", outlineColorMode = "AUTO" })
auras.SetDispelColorPreviewType("Magic")
auras.BumpRuntimeConfig()
auras.RefreshEditPreview("target")
local editDebuff = auras.EditMode.groups.target.debuff._icons[1]._msufA3AuraBarSample
AssertColor(editDebuff.auraBarSmokeColor, 0.22, 0.86, 0.6, 1)
db.general.dispelTypeColorOverrides.Magic = { 0.1875, 0.25, 0.5625 }
auras.RefreshNativeVisuals()
auras.RefreshEditPreview("target")
AssertColor(editDebuff.auraBarSmokeColor, 0.1875, 0.25, 0.5625, 1)
AssertColor(editDebuff._msufA3AuraBarStrips[1].auraBarSmokeVertex, 0.1875, 0.25, 0.5625, 1)

local staleEditBar = auras.EditMode.groups.target.buff._icons[1]._msufA3AuraBarSample
local revisedStyle = Appearance("OUTSIDE_RIGHT")
revisedStyle.texture = "RaidHP"
model.WriteLaneAuraBarStyle("target", "buff", revisedStyle)
auras.BumpRuntimeConfig()
auras.RefreshEditPreview("target")
assert(staleEditBar.auraBarSmokeTexture == core.Media.ResolveTextureCandidate("RaidHP"),
    "Edit Mode ignored the texture change within the same footprint")

model.WriteLaneAuraBarStyle("target", "buff", {})
auras.BumpRuntimeConfig()
auras.RefreshEditPreview("target")
assert(not staleEditBar._msufA3AuraBarIcon:IsShown(), "pooled edit row kept the removed icon")
assert(not staleEditBar._msufA3AuraBarStrips[1]:IsShown(), "pooled edit row kept the removed outline")
assert(not staleEditBar._msufA3AuraBarEdge[1]:IsShown(), "pooled edit row kept the textured outline")
local r, g, b = auras.GetDurationBarColor()
AssertColor(staleEditBar.auraBarSmokeColor, r, g, b, auras.MockAuraPainter.AURA_BAR_FILL_ALPHA)
assert(staleEditBar.auraBarSmokeTexture ~= core.Media.ResolveTextureCandidate("Blizzard"), "pooled edit row kept the old texture")

editState.active = false
core.ExportPublic("MSUF_UnitPreviewActive", false)
auras.RefreshEditPreview("target")
assert(not auras.EditMode.groups.target.buff:IsShown(), "Edit Mode leaked the aura mover")

model.WriteLaneAuraBars("target", "buff", false)
auras.NormalizeProfileDB(db)
auras.BumpRuntimeConfig()
local disabled = auras.ResolveUnitFrameConfig("target").lanes.buff
assert(target.buffShowAuraBars == false and not disabled.auraBarFill and not disabled.showDurationBar, "explicit Off remigrated")
local frame = scene:Refresh()
local visual = frame._msufGFFrameAuraPreviews[1]
assert(not visual._msufA3AuraBarSample:IsShown() and visual._texture:IsShown(), "preview slot did not return to the icon")

local focus = db.auras3.perUnit.focus.layoutShared
focus.buffShowAuraBars = nil
assert(model.CopyUnitStyle("target", "focus"))
auras.NormalizeProfileDB(db)
assert(focus.buffShowAuraBars ~= true, "Style copy reactivated a migrated Layout option")

local party = groupFrames.GetConf("party")
party.enabled, party.auras.enabled, party.auras.renderer = true, true, "CUSTOM"
party.auras.buff.enabled, party.auras.buff.max = true, 3
party.auras.buff.showDurationBar, party.auras.buff.durationBarDisplay = true, "BAR_ONLY"
party.auras.buff.showAuraBars = nil
groupFrames.RepairGroupDB(db)
assert(party.auras.buff.showAuraBars == true, "canonical group Style migration missing")

local preview = groupFrames.NewPreviewScene(host)
preview:Activate()
local group = preview:Group("party")
for _, direction in ipairs(fill) do
    party.auras.buff.auraBarFill = direction[1]
    party.auras.buff.auraBarStyle = Appearance(direction[4])
    groupFrames.InvalidateCompiledSpecs("party")
    auras.BumpRuntimeConfig()
    group:Hide()
    group:Show(1, { immediate = true })
    local cell = group:Frames()[1]
    assert(cell.MSUFSpec.auras.buffAuraBarFill == direction[1], "group Style dropped direction")
    local visual = cell._msufGFFrameAuraPreviews[1]
    AssertFill(visual._msufA3AuraBarSample, direction)
    AssertAppearance(visual._msufA3AuraBarSample, visual._sceneAuraLane, direction[4])
end

local debuff = party.auras.debuff
debuff.enabled, debuff.max, debuff.showAuraBars = true, 2, true
debuff.auraBarStyle = { fillColorMode = "DARK", outline = "SOLID", outlineColorMode = "AUTO" }
groupFrames.InvalidateCompiledSpecs("party")
auras.BumpRuntimeConfig()
group:Hide()
group:Show(1, { immediate = true })
local count = 0
for _, display in ipairs(group:Frames()[1]._msufGFFrameAuraPreviews) do
    if display:IsShown() and display._sceneAuraKind == "debuff" then
        count = count + 1
        local sample = assert(display._msufA3AuraBarSample)
        local r, g, b = auras.GetDispelTypeColor(auras.PreviewDispelTypeForIndex(display._sceneAuraIndex))
        AssertColor(sample.auraBarSmokeColor, 0.05 + 0.36 * r, 0.05 + 0.36 * g, 0.05 + 0.36 * b, 1)
        AssertColor(sample._msufA3AuraBarStrips[1].auraBarSmokeVertex, r, g, b, 1)
    end
end
assert(count == 2, "no distinct automatic debuff samples were checked")

assert(menu.GroupPage.CopyGroupSettings("party", "raid", { aurastyle = true }))
groupFrames.RepairGroupDB(db)
assert(db.gf_raid.auras.buff.showAuraBars ~= true, "group Style copy reactivated a migrated Layout option")

local function AssertRelativeBarPositions(first, nextBuff, nextDebuff, direction, a, b)
    local point, owner, _, x, y = first:GetPoint(1)
    local nextPoint, nextOwner, _, x2, y2 = nextBuff:GetPoint(1)
    local tailPoint, tailOwner, _, tx, ty = nextDebuff:GetPoint(1)
    assert(point == nextPoint and point == tailPoint and owner == nextOwner and owner == tailOwner,
        "joined samples did not use the same starting edge")
    if direction == "UP" or direction == "DOWN" then
        assert(x2 == x and tx == x and y2 - y == a and ty - y == b, "vertical joined bar spacing")
    else
        assert(y2 == y and ty == y and x2 - x == a and tx - x == b,
            string.format("horizontal joined bar spacing: got %.3f / %.3f, expected %.3f / %.3f", x2 - x, tx - x, a, b))
    end
end

local function AssertJoinedNative(cfg, frame, direction)
    local runtime = auras.Runtime
    local plan = runtime.OwnerConfig.GetNativeOwnerPlan(cfg)
    local owner = assert(plan.owners.GroupAuraFlow)
    assert(plan.ownedLaneKeys.Buffs and plan.ownedLaneKeys.Debuffs and owner.flowLane.kind == "buff")
    assert(runtime.NativeApply.ApplyConfig(frame, cfg, "AURA_BAR_TEST"), "native apply failed")
    local nativeOwner = assert(frame.Auras.GroupAuraFlow)
    local groups, axis = nativeOwner.auraSmokeGroups, env.AnchorUtil.FlowLayoutAxis
    assert(groups.msuf_buff.filter:find("HELPFUL", 1, true) and groups.msuf_debuff.filter:find("HARMFUL", 1, true))
    assert(groups.msuf_buff.layout.layoutIndex == 1 and groups.msuf_debuff.layout.layoutIndex == 2)
    assert(groups.msuf_buff.max == cfg.lanes.buff.max and groups.msuf_debuff.max == cfg.lanes.debuff.max)
    local vertical = direction == "UP" or direction == "DOWN"
    assert(nativeOwner.auraSmokeAxis == (vertical and axis.Vertical or axis.Horizontal) and nativeOwner.auraSmokeLimit == nil)
    local sign = vertical and nativeOwner.auraSmokeY or nativeOwner.auraSmokeX
    assert(sign == ((direction == "UP" or direction == "RIGHT") and 1 or -1))
    assert(frame.Auras.Buffs == nil and frame.Auras.Debuffs == nil, "duplicate native aura consumers")
    assert(runtime.NativeApply.ApplyConfig(frame, cfg, "AURA_BAR_TEST") and frame.Auras.GroupAuraFlow == nativeOwner)
    return nativeOwner
end

local function AssertJoinedDrag(both)
    local snap = core.EditModeController.Snap
    local isSnapEnabled = snap.IsEnabled
    snap.IsEnabled = function() return false end
    local _, _, _, initialX, initialY = both:GetPoint(1)
    local debuffX, debuffY = target.debuffOffsetX, target.debuffOffsetY
    cursorX, cursorY, mouseHeld = 300, 400, true
    MenuWorld.FireScript(both, "OnDragStart")
    assert(both._dragging, "combined mover did not start dragging")
    local ticker = core.EditModeDragDriver.GetFrame()
    local function Move(dx, dy, elapsed)
        cursorX, cursorY = 300 + dx, 400 + dy
        MenuWorld.FireScript(ticker, "OnUpdate", elapsed)
        local _, _, _, x, y = both:GetPoint(1)
        assert(x == initialX + dx and y == initialY + dy,
            ("combined mover jumped outside the cursor delta: expected %.1f/%.1f, got %.1f/%.1f")
                :format(initialX + dx, initialY + dy, x, y))
        assert(both:IsShown() and not auras.EditMode.groups.target.debuff:IsShown(), "a second mover appeared during the drag")
    end
    Move(13, 7, 0.016)
    Move(24, 11, 0.016)
    Move(30, 14, 0.060)
    mouseHeld = false
    MenuWorld.FireScript(both, "OnDragStop")
    local _, _, _, finalX, finalY = both:GetPoint(1)
    assert(not both._dragging and finalX == initialX + 30 and finalY == initialY + 14, "combined mover snapped on drop")
    assert(target.debuffOffsetX == debuffX and target.debuffOffsetY == debuffY, "combined mover rewrote the separate debuff offsets")
    snap.IsEnabled = isSnapEnabled
end

local function AssertBarLayers(body, joined)
    local preview, pool = body._msufPreviewScene, body._msufGFFrameAuraPreviews
    local buff, debuff = pool[1], pool[3]
    local function Check(visual, kind, expected)
        local bar = assert(visual._msufA3AuraBarSample)
        assert(visual._sceneAuraKind == kind and bar.auraBarSmokeTexture)
        local region, alpha = bar, 1
        while region and region ~= body and region:IsShown() do
            alpha = alpha * region:GetAlpha()
            region = region:GetParent()
        end
        assert((region == body and body:IsShown() and alpha > 0) == expected, kind .. " bar visibility")
        if expected then assert(alpha == (visual._sceneAuraLane.alpha or 1), kind .. " bar opacity") end
    end
    local function Verify(buffs, debuffs)
        assert(pool[1] == buff and pool[3] == debuff, "bar slots were replaced")
        assert((select(2, buff:GetPoint(1)) == select(2, debuff:GetPoint(1))) == joined, "bar anchors")
        Check(buff, "buff", buffs)
        Check(debuff, "debuff", debuffs)
    end
    local function Filter(buffs, debuffs)
        preview:SetLayerFilter({ buff = buffs, debuff = debuffs })
        Verify(buffs, debuffs)
        assert(preview:RefreshData(true))
        Verify(buffs, debuffs)
    end
    Filter(true, true)
    Filter(false, true)
    Filter(true, false)
    Filter(false, false)
    Filter(true, true)
    preview:SetLayerFilter(nil)
    return debuff
end

local function AssertGrowthAndJoining()
    editState.active = true
    core.ExportPublic("MSUF_UnitPreviewActive", true)
    model.WriteLaneAuraBars("target", "buff", true)
    model.WriteLaneAuraBars("target", "debuff", true)
    model.WriteLaneAuraBarFill("target", "buff", "DOWN")
    model.WriteLaneAuraBarStyle("target", "debuff", Appearance("RIGHT"))
    target.buffAnchor = "CENTER"
    local nativeFrame = env.CreateFrame("Frame", nil, host)
    nativeFrame.MSUFUnitKey = "target"
    local owner
    for _, direction in ipairs({ "UP", "DOWN", "LEFT", "RIGHT" }) do
        model.WriteLaneAuraBarStyle("target", "buff", { growth = direction, combineDebuffs = true, iconPlacement = "OUTSIDE_LEFT" })
        auras.BumpRuntimeConfig()
        local cfg = auras.ResolveUnitFrameConfig("target")
        local buff, debuff = core.AuraConfig.CombinedAuraBarLanes(cfg.lanes)
        assert(buff and debuff and buff.auraBarFill == "DOWN", "growth changed fill or joining")
        local vertical = direction == "UP" or direction == "DOWN"
        local advance = (vertical and (buff.buttonHeight + buff.spacing) or (buff.buttonWidth + buff.spacing))
            * ((direction == "UP" or direction == "RIGHT") and 1 or -1)
        local visuals = scene:Refresh()._msufGFFrameAuraPreviews
        local firstDebuff = visuals[3]
        assert(visuals[1]._sceneAuraKind == "buff" and firstDebuff._sceneAuraKind == "debuff")
        AssertRelativeBarPositions(visuals[1], visuals[2], firstDebuff, direction, advance, advance * 2)
        auras.RefreshEditPreview("target")
        local both = auras.EditMode.groups.target.buff
        assert(both:IsShown() and not auras.EditMode.groups.target.debuff:IsShown())
        local edit = both._icons
        AssertRelativeBarPositions(edit[1], edit[2], edit[4], direction, advance, advance * 3)
        assert(edit[4]._msufA3AuraBarSample.name:GetText() == auras.MockAuraPainter.AuraBarSampleName("debuff"))
        owner = AssertJoinedNative(cfg, nativeFrame, direction)
        if direction == "UP" or direction == "RIGHT" then AssertJoinedDrag(both) end
    end

    local reused = AssertBarLayers(scene:Refresh(), true)
    -- Editing a filter on the second group reuses its native owner and leaves Buffs intact.
    local cfg = auras.ResolveUnitFrameConfig("target")
    cfg.lanes.debuff.nativeFilter = "HARMFUL|PLAYER"
    local ownerPlan = auras.Runtime.OwnerConfig.GetNativeOwnerPlan(cfg)
    assert(auras.Runtime.NativeApply.ApplyGroupSlots(nativeFrame.Auras, ownerPlan.owners.GroupAuraFlow, nativeFrame) == owner)
    assert(owner.auraSmokeGroups.msuf_debuff.filter == "HARMFUL|PLAYER")
    assert(owner.auraSmokeGroups.msuf_buff.filter == cfg.lanes.buff.nativeFilter)

    local saved = model.ReadLaneAuraBarStyle("target", "buff")
    model.WriteLaneAuraBarStyle("target", "buff", core.AuraConfig.CopyAuraBarStyle(saved, "combineDebuffs", false))
    auras.BumpRuntimeConfig()
    local separate = auras.ResolveUnitFrameConfig("target")
    assert(AssertBarLayers(scene:Refresh(), false) == reused, "split replaced the debuff slot")
    assert(separate.lanes.buff.xSign == 1 and separate.lanes.buff.verticalGrowth == false)
    assert(auras.Runtime.NativeApply.ApplyConfig(nativeFrame, separate, "AURA_BAR_TEST"))
    assert(nativeFrame.Auras.GroupAuraFlow == nil and owner.auraSmokeEnabled == false and not owner:IsShown())
    auras.RefreshEditPreview("target")
    assert(auras.EditMode.groups.target.debuff:IsShown(), "the separate Debuff mover did not return")
    model.WriteLaneAuraBarStyle("target", "buff", saved)
    auras.BumpRuntimeConfig()
    assert(AssertBarLayers(scene:Refresh(), true) == reused, "rejoin replaced the debuff slot")
    assert(AssertJoinedNative(auras.ResolveUnitFrameConfig("target"), nativeFrame, "RIGHT") == owner, "joined owner did not survive a toggle")
end

AssertGrowthAndJoining()

local function AssertJoinedMenuGeometry()
    local preview = core.UFPreview
    local box = preview._BuildPreview(host, { _msufLastApplyKey = "target" }, 880, 480)
    box.canvas:SetSize(720, 360)
    box:Show()
    local saved = model.ReadLaneAuraBarStyle("target", "buff")
    local unit = db.auras3.perUnit.target
    local offsetKey = auras.LaneKeySchema.LANE_SPECS.debuff.xKey
    assert(offsetKey == "debuffGroupOffsetX")
    local original, override = unit.layout and unit.layout[offsetKey], unit.overrideLayout
    local lead, tail = box.handleAuraBuffs, box.handleAuraDebuffs
    local function Paint()
        box._manualZoom = nil
        preview.Refresh(box, "UNIT_PREVIEW_ZOOM_FIT")
        local st = assert(box._msufPreviewScene)
        assert(st.complete and st.key == "target" and box._mockScale == box._mockAutoScale)
        return st.maxX, box._mockScale
    end
    local function Join(joined)
        model.WriteLaneAuraBarStyle("target", "buff", core.AuraConfig.CopyAuraBarStyle(saved, "combineDebuffs", joined))
        auras.BumpRuntimeConfig()
        return Paint()
    end
    model.WriteNumber("target", offsetKey, 1800, -4096, 4096)
    assert(unit.layout[offsetKey] == 1800 and model.ReadNumber("target", offsetKey, 0, -4096, 4096) == 1800)
    box.layerVisibility.buff, box.layerVisibility.debuff = true, true
    local right, zoom = Join(true)
    local body = box.mock._body
    local hosts = body._msufGFFrameAuraPreviewHosts
    local function CheckHandle(handle, anchor)
        assert(handle:IsShown() and handle._msufAuraDragVisual == anchor and select(2, handle:GetPoint(1)) == anchor,
            "aura hit target missed its drag anchor")
    end
    local function Split()
        local far, scale = Join(false)
        assert(body._msufSceneAuraLanes.debuff.x == 1800, "separate preview lost the configured debuff offset")
        assert(far > right + 500 and scale < zoom, "offset did not affect separate Fit")
        CheckHandle(tail, hosts.debuff)
    end
    Split()
    local rejoined, scale = Join(true)
    assert(rejoined == right and scale == zoom, "combined Fit retained the separate debuff offset")
    local function CheckHandleState(any)
        assert(not tail:IsShown(), "combined debuffs kept a separate hit target")
        if any then CheckHandle(lead, hosts.buff) else assert(not lead:IsShown()) end
    end
    -- SetShown in this harness dispatches through Show or Hide, so count each request once.
    MenuWorld.FireVisibilityScripts(lead)
    local show, hide = lead.Show, lead.Hide
    local shows, hides, onShow, onHide = 0, 0, 0, 0
    function lead:Show() shows = shows + 1 return show(self) end
    function lead:Hide() hides = hides + 1 return hide(self) end
    lead:HookScript("OnShow", function() onShow = onShow + 1 end)
    lead:HookScript("OnHide", function() onHide = onHide + 1 end)
    for _, key in ipairs({ "buff", "debuff", "debuff", "buff", "debuff", "debuff" }) do
        local chip
        for _, button in ipairs(box.layerButtons) do if button.key == key then chip = button break end end
        local was = box.layerVisibility[key]
        assert(chip):Click()
        assert(box.layerVisibility[key] ~= was, "layer click was ignored")
        local any = box.layerVisibility.buff or box.layerVisibility.debuff
        CheckHandleState(any)
        shows, hides, onShow, onHide = 0, 0, 0, 0
        Paint()
        assert(onHide == 0 and onShow == 0, "combined handle switched visibility during paint")
        assert(shows == (any and 1 or 0) and hides == (any and 0 or 1), "combined handle received redundant visibility writes")
        CheckHandleState(any)
    end
    Split()
    unit.layout[offsetKey], unit.overrideLayout = original, override
    model.WriteLaneAuraBarStyle("target", "buff", saved)
    auras.BumpRuntimeConfig()
    box:Hide()
end
AssertJoinedMenuGeometry()

party.auras.buff.auraBarStyle = { growth = "LEFT", combineDebuffs = true, iconPlacement = "OUTSIDE_LEFT" }
groupFrames.InvalidateCompiledSpecs("party")
auras.BumpRuntimeConfig()
group:Hide()
group:Show(1, { immediate = true })
local partyCell = group:Frames()[1]
local partyConfig = auras.ResolveAuraPreviewConfig(partyCell, partyCell.MSUFUnitKey or "player")
local lead, tail = core.AuraConfig.CombinedAuraBarLanes(partyConfig.lanes)
assert(lead and tail, "Party omitted combined bars")
local partyVisuals = partyCell._msufGFFrameAuraPreviews
local advance = -(lead.buttonWidth + lead.spacing)
AssertRelativeBarPositions(partyVisuals[1], partyVisuals[2], partyVisuals[3], "LEFT", advance, advance * 2)
assert(partyVisuals[3]._sceneAuraLayoutHost == partyVisuals[1]._sceneAuraLayoutHost)
local left, right = groupFrames.PreviewAuraBarBounds(partyConfig.lanes, 100, 40, 2, true, true)
assert(right - left == -advance * 2 + 2 * tail.buttonWidth + tail.spacing, "Fit omitted bar length or boundary gap")
tail.groupAccessGate = true
assert(not core.AuraConfig.CombinedAuraBarLanes(partyConfig.lanes), "joined AuraGroups with different visibility policies")
tail.groupAccessGate = nil

-- A search route opens the unit or group editor; a fixture body has no layout until it is sized once.
for _, ui in ipairs({ menu.EditorPilot.Open("all frames"), menu.EditorPilot.Open("target"), menu.GroupEditor.Open("party") }) do
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    ui:RefreshSelection()
end
mw:RunTimers()
local function AuraBarCommand(page, prefix, suffix, prepareKind, prepareValue, customSetter)
    local id = prefix .. suffix
    local _, found, exact = menu.Search._CoreAPI.OpenSearchTarget(page, "Aura bars", nil, nil, nil, {
        controlId = id, sectionId = page == "gf_auras" and "group_auras" or "auras",
        prepareKind = prepareKind, prepareValue = prepareValue,
    })
    local ui = menu.cache[menu.activeKey].editorUI
    -- Group animation is a link to the shared toggle. Custom containers keep their own override.
    local widget = ui and ui.unitEditorWidgets and ui.unitEditorWidgets[id]
    if page == "gf_auras" and suffix == "animate-new-icons" then
        assert(ui.scope == "all frames" and ui.inspectedSetting.savedKey == "auras3.shared.animateNewIcons")
        widget = ui.unitEditorWidgets[ui.inspectedSetting.key]
    end
    -- A color the part's palette sets has no row (EditorRows.InPalette): the palette writes through the same declaration and command.
    for row, access in pairs(not widget and ui and ui.inPalette or {}) do
        if type(row) == "table" and row.control == id and ui.headerPalette:IsVisible() then
            widget = { _msuf2ControlSchema = access.declaration, _msuf2CommandAction = access.command }
        end
    end
    -- A home's color sits behind the dots of its section (Widgets_ContextColors' rule): they write through the same declaration.
    for row, dots in pairs(not widget and ui and ui.colorDots or {}) do
        if row.control == id and dots:IsVisible() then
            local access = menu.EditorSpecs.RowAccess(row, menu.EditorSpecs.ScopeOf(ui, row))
            widget = access and { _msuf2ControlSchema = access.declaration, _msuf2CommandAction = access.command }
        end
    end
    assert(found and exact and widget, "missing aura bar control: " .. id)
    local schema = widget._msuf2ControlSchema
    assert(schema.write or (customSetter and schema.customSetReason), "aura write policy missing: " .. id)
    return assert(widget._msuf2CommandAction)
end

local function UnitControl(path)
    return AuraBarCommand("uf_target", "menu2.uf_target.auras.unit-workspace.lane.buff.", path, "unitAuraWorkspace", "buff_bars")
end

local function GroupControl(path)
    return AuraBarCommand("gf_auras", "menu2.gf_auras.auras.group-workspace.lane.buff.", path, "groupAuraWorkspace", "party_buff_bars")
end

local unitMotion = AuraBarCommand("auras3_styling", "menu2.auras3_styling.auras.style.appearance.buff.",
    "animate-new-icons", "auraStyleContainer", "buff", true)
unitMotion.set(true)
assert(auras.ResolveUnitFrameConfig("target").lanes.buff.animateAppearance == true,
    "Shared Buff Appearance did not enable shared motion")
local groupMotion = AuraBarCommand("gf_auras", "menu2.gf_auras.auras.group-style.lane.buff.",
    "animate-new-icons", "groupAuraWorkspace", "party_buff_style", true)
assert(groupMotion.get() == true, "Group Buff Style did not inherit shared motion")
groupMotion.set(false)
assert(groupMotion.get() == false, "Group Buff Style did not save shared motion")
assert(not auras.ShouldAnimateAuraIcons(), "shared motion still reads as enabled")
assert(auras.ResolveUnitFrameConfig("target").lanes.buff.animateAppearance ~= true,
    "Group Buff Style did not disable shared motion")
local defensiveMotion = AuraBarCommand("uf_player", "menu2.uf_player.auras.custom-container.appearance.",
    "animate-new-icons", "unitAuraWorkspace", "custom4_style", true)
defensiveMotion.set(true)
assert(defensiveMotion.get(), "Player Defensives Style did not save the motion override")
menu.ApplyService.Flush()
assert(auras.ResolveUnitFrameConfig("player").lanes.custom4.animateAppearance,
    "Player Defensives lane did not adopt the motion override")
assert(not auras.ShouldAnimateAuraIcons(), "Player Defensives Style also wrote the shared setting")

local showUnitBars = UnitControl("layout.show-as-bars")
showUnitBars.set(false)
assert(not model.ReadLaneAuraBars("target", "buff"))
showUnitBars.set(true)
assert(model.ReadLaneAuraBars("target", "buff"))
UnitControl("layout.aura-bar-fill").set("RIGHT")
assert(model.ReadLaneAuraBarFill("target", "buff") == "RIGHT")
UnitControl("bars.fill-color-mode").set("CUSTOM")
UnitControl("bars.fill-color").set(0.15, 0.35, 0.65)
local unitStyle = model.ReadLaneAuraBarStyle("target", "buff")
assert(unitStyle and unitStyle.fillColorMode == "CUSTOM")
assert(unitStyle.fillColor[1] == 0.15 and unitStyle.fillColor[2] == 0.35 and unitStyle.fillColor[3] == 0.65)

GroupControl("layout.show-as-bars").set(true)
GroupControl("layout.aura-bar-fill").set("LEFT")
GroupControl("bars.fill-color-mode").set("CUSTOM")
GroupControl("bars.fill-color").set(0.25, 0.45, 0.75)
local savedBuff = menu.EnsureDB().gf_party.auras.buff
assert(savedBuff.showAuraBars and savedBuff.auraBarFill == "LEFT")
assert(savedBuff.auraBarStyle.fillColorMode == "CUSTOM")
assert(savedBuff.auraBarStyle.fillColor[1] == 0.25 and savedBuff.auraBarStyle.fillColor[2] == 0.45 and savedBuff.auraBarStyle.fillColor[3] == 0.75)

savedBuff.showDurationBar, savedBuff.durationBarDisplay, savedBuff.showAuraBars = true, "BAR_ONLY", nil
GroupControl("layout.show-as-bars").set(false)
assert(savedBuff.showAuraBars == false and not model.ReadLaneAuraBars("party", "buff"),
    "turning migrated group bars off did not persist through the apply")
savedBuff.showAuraBars, savedBuff.showDurationBar = false, false
db.auras3.shared.animateNewIcons = true
groupFrames.InvalidateCompiledSpecs("party")
auras.BumpRuntimeConfig()
group:Hide()
group:Show(1, { immediate = true })
local partyIcons = group:Frames()[1]._msufGFFrameAuraPreviews
AssertReflow(partyIcons, function(elapsed) preview:SetClock(elapsed) end)
db.auras3.shared.animateNewIcons = false
groupFrames.InvalidateCompiledSpecs("party")
auras.BumpRuntimeConfig()
group:Hide()
group:Show(1, { immediate = true })
partyIcons = group:Frames()[1]._msufGFFrameAuraPreviews
preview:SetClock(2.69)
assert(not partyIcons[1]:IsShown(), "turning motion off left the group preview fading")

local copiedStyle = model.CaptureUnitStyle("player")
assert(copiedStyle.custom[4].placed.animateNewIcons == true, "Copy Aura Style omitted the motion override")
model.ApplyUnitStyleSnapshot("focus", copiedStyle)
assert(model.CustomContainer("focus", 4, true).placed.animateNewIcons == true, "Copy Aura Style lost the motion override")

print("aura_bar_presentation_smoke " .. flavor .. ": fill, growth, colors, joined native groups and preview reflow")
