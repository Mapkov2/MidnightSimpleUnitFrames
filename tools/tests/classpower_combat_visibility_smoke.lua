-- A native-aura class resource must react to combat without a power event.
local root = assert(arg[1]):gsub("\\", "/")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local inVehicle = false
local h = Harness.New(root, "Mainline", { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    h.env.C_SpecializationInfo.GetSpecialization = function() return 2 end -- Fury
    h.env.UnitAffectingCombat = function() return false end
    h.env.UnitHasVehicleUI = function() return inVehicle end
end })

local bars = h.UF.Config.GetDB().bars
bars.showClassPower = true
bars.classPowerHideOOC = true
local player = h.env.CreateFrame("Frame", nil, h.env.UIParent)
player:SetSize(200, 30)
h.UF.frames.player = player
local warriorTarget = h.env.CreateFrame("Frame", nil, h.env.UIParent)
warriorTarget:SetSize(200, 30)
h.UF.frames.target = warriorTarget
bars.showTargetClassPower = true
local refresh = h.core.Require("MSUF_ClassPower_Refresh", "class resource test")
refresh()
assert(h.core.CPBuilders.ClassPowerType() == "WHIRLWIND", "fixture must select the Fury resource")
local container
for _, frame in ipairs(h.widgets.frames) do
    if frame:GetName() == "MSUF_ClassPowerContainer" then container = frame break end
end
assert(container, "Whirlwind container was not built")
local mirrored
for _, frame in ipairs(h.widgets.frames) do
    local parent = frame:GetParent()
    if frame:GetObjectType() == "StatusBar" and parent and parent:GetParent() == warriorTarget then mirrored = parent break end
end
assert(mirrored and mirrored:IsShown() and mirrored:GetAlpha() == 0, "missing or visible Whirlwind on Target")
assert(container:IsShown(), "class resource controller did not activate")
assert(container:GetAlpha() == 0, "out-of-combat setting did not hide the resource")

h:EnterCombat(function()
    assert(not h.env.InCombatLockdown(), "fixture must dispatch before lockdown")
    assert(container:GetAlpha() == 1, "Whirlwind stayed hidden at combat entry")
    assert(mirrored:GetAlpha() == 1, "Target Whirlwind stayed hidden at combat entry")
    refresh()
    assert(container:GetAlpha() == 1, "same-frame settings refresh hid Whirlwind again")
end)
h:LeaveCombat()
assert(mirrored:GetAlpha() == 0, "Target Whirlwind leaked after combat")
assert(container:GetAlpha() == 0, "Whirlwind stayed visible at combat exit")
do
    local function CurrentContainer()
        for _, frame in ipairs(h.widgets.frames) do
            if frame:GetName() == "MSUF_ClassPowerContainer" then return frame end
        end
        error("class resource container disappeared")
    end
    local function GuardCalls()
        container = CurrentContainer()
        local originalShown, originalHide, originalProtected = container.SetShown, container.Hide, container.IsProtected
        container.IsProtected = function() return true end
        container.SetShown = function() error("protected SetShown was reached in combat") end
        container.Hide = function() error("protected Hide was reached in combat") end
        return function()
            container.SetShown, container.Hide, container.IsProtected = originalShown, originalHide, originalProtected
        end
    end
    bars.classPowerHideOOC = false
    h:EnterCombat()
    local restore = GuardCalls()
    assert(refresh() ~= false, "protected visible resource refresh failed")
    restore()
    h:LeaveCombat()
    assert(container:IsShown(),
        "deferred visible state was not applied after combat")

    bars.showClassPower = false
    h:EnterCombat()
    restore = GuardCalls()
    assert(refresh() ~= false, "protected hidden resource refresh failed")
    restore()
    h:LeaveCombat()
    assert(not container:IsShown(),
        "deferred hidden state was not applied after combat")

    -- B1-3: Turning off ALL ClassPower features in combat (including Target Class Power)
    -- runs SyncControllerEvents(false) and must keep PLAYER_REGEN_ENABLED bound to flush the deferred hide.
    bars.showClassPower = true
    bars.showTargetClassPower = false
    refresh()
    assert(container:IsShown(), "class resource did not show before all-features-off combat hide")
    bars.showClassPower = false
    h:EnterCombat()
    restore = GuardCalls()
    assert(refresh() ~= false, "protected all-features-off combat hide failed")
    restore()
    h:LeaveCombat()
    assert(not container:IsShown(),
        "B1-3: deferred hidden state was stranded after SyncControllerEvents(false) in combat")
    bars.showTargetClassPower = true

    -- B1-2: Hidden anchor maintenance in combat (detached power anchored to Class Power)
    -- must never call protected container:Hide() directly while in combat lockdown.
    local playerConf = h.UF.Config.GetDB().player
    playerConf.powerBarDetached = true
    playerConf.detachedPowerBarAnchorToClassPower = true
    bars.showClassPower = true
    bars.showTargetClassPower = false
    refresh()
    assert(container:IsShown(), "class resource did not show before hidden-anchor combat hide")
    inVehicle = true
    h:EnterCombat()
    restore = GuardCalls()
    assert(refresh() ~= false, "B1-2: hidden anchor geometry called protected Hide in combat")
    restore()
    h:LeaveCombat()
    assert(not container:IsShown(), "B1-2/B1-3: hidden anchor container did not hide after combat")
    inVehicle = false
    playerConf.powerBarDetached = false
    playerConf.detachedPowerBarAnchorToClassPower = false
    bars.showTargetClassPower = true
end
print("PASS class resource combat visibility without a power event")

-- A detached bar can bind to Class Resource before its first visible frame.
do
    local fixture = Harness.New(root, "Mainline", { beforeBoot = function(harness)
        MenuWorld.InstallNativeUnitInputs(harness.world)
        local env = harness.env
        env.C_SpecializationInfo.GetSpecialization = function() return 2 end
        env.UnitAffectingCombat = function() return false end
        env.UnitHasVehicleUI = function() return false end
        env.GetCursorPosition = function() return 400, 400 end
        -- Publish the named frame at creation, as the client does, including while hidden.
        local create = env.CreateFrame
        env.CreateFrame = function(kind, name, ...)
            local frame = create(kind, name, ...)
            if name == "MSUF_ClassPowerContainer" then env[name] = frame end
            return frame
        end
    end })
    fixture:RunTimers() -- the login's scale pass precedes the first saved free position
    local uf, env = fixture.UF, fixture.env
    local db = uf.Config.GetDB()
    local conf, settings = db.player, db.bars
    settings.showClassPower, settings.classPowerAnchorToCooldown = true, true
    settings.classPowerWidthMode, settings.detachedPowerBarWidthMode = "cooldown", "cooldown"
    settings.classPowerCooldownTopAnchor, settings.classPowerOffsetY = true, -7
    conf.showPower, conf.showPowerBar, conf.powerBarDetached = true, true, true
    conf.detachedPowerBarWidth, conf.detachedPowerBarHeight = 290, 13
    conf.detachedPowerBarSyncClassPower, conf.detachedPowerBarAnchorToClassPower = false, true
    conf.detachedPowerBarOffsetX, conf.detachedPowerBarOffsetY = 0, -1
    local viewer = env.CreateFrame("Frame", "EssentialCooldownViewer", env.UIParent)
    viewer:SetSize(304, 35)
    viewer:Show()
    env.EssentialCooldownViewer = viewer
    local frame = env.CreateFrame("Button", nil, env.UIParent)
    frame:SetSize(200, 40)
    frame.MSUFUnitKey, frame.unit, frame._msufActivate = "player", "player", function() end
    uf.frames.player = frame
    uf.Config.Refresh()
    uf.AttachFrame(frame, { scope = "unit" })
    frame.MSUFSpec = uf.Config.GetSpec("player")
    uf.Elements.Power.Apply(frame, frame.MSUFSpec)
    local power = frame.targetPowerBar
    local function Anchor() return select(2, power:GetPoint(1)) end
    assert(Anchor() == frame, "missing resource should fall back to the unit")
    local rebuild = fixture.core.Require("MSUF_ClassPower_Refresh", "detached power anchor test")
    rebuild()
    local resource = assert(env.MSUF_ClassPowerContainer)
    assert(resource:IsShown() and select(2, resource:GetPoint(1)) == viewer)
    assert(Anchor() == resource, "initial Class Resource show left detached power on Player")
    local strategy = fixture.core.EditModeKinds.unit
    local drag = assert(strategy:beginDrag(frame, "player", {
        popupType = "unit", getConf = function() return conf end,
    }, { bar = frame }))
    local x = conf.offsetX
    assert(strategy:applyDrag(drag, drag.startCX + 17, drag.startCY, 1))
    assert(conf.offsetX == x + 17 and conf.detachedPowerBarOffsetX == 0 and conf.detachedPowerBarOffsetY == -1)
    assert(Anchor() == resource and select(2, resource:GetPoint(1)) == viewer and power:GetWidth() == 304)
    assert(strategy:commit(drag, drag.startCX + 17, drag.startCY, 1))
    assert(Anchor() == resource, "drag commit changed detached power anchor")
    settings.showClassPower = false
    rebuild()
    assert(Anchor() == frame, "disabled resource retained detached power")
    settings.showClassPower = true
    rebuild()
    assert(Anchor() == resource, "same-size resource did not recover its anchor")
    settings.showClassPower = false
    rebuild()
    settings.showClassPower = true
    local layout = fixture.core.Require("MSUF_ClassPower_RefreshLayout", "detached power anchor test")
    assert(layout() and resource._msufAnchorOnly and not resource:IsShown())
    assert(Anchor() == resource, "layout-only hidden resource lost its anchor")
    rebuild()
    assert(resource:IsShown() and Anchor() == resource, "hidden to visible changed anchor")
    conf.detachedPowerBarAnchorToClassPower = false
    uf.RefreshPowerLayout("player")
    rebuild()
    local point, parent, relative, px, py = power:GetPoint(1)
    assert(parent == env.UIParent and point == "TOP" and relative == "CENTER", "free player power must be screen anchored")
    local freeDrag = assert(strategy:beginDrag(frame, "player", {
        popupType = "unit", getConf = function() return conf end,
    }, { bar = frame }))
    assert(strategy:applyDrag(freeDrag, freeDrag.startCX + 31, freeDrag.startCY - 12, 1))
    assert(Anchor() == env.UIParent, "free power followed Player during drag")
    frame.left, frame.bottom = (frame.left or 0) + 31, (frame.bottom or 0) - 12
    assert(strategy:commit(freeDrag, freeDrag.startCX + 31, freeDrag.startCY - 12, 1))
    local function CheckFree(dx, dy)
        local _, owner, _, x, y = power:GetPoint(1)
        assert(owner == env.UIParent and x == px + dx and y == py + dy, "free power drifted on reapply")
    end
    CheckFree(0, 0)
    conf.detachedPowerBarOffsetX, conf.detachedPowerBarOffsetY = 8, -4
    uf.RefreshPowerLayout("player")
    CheckFree(8, -3)
    conf.detachedPowerBarAnchorToClassPower = true
    uf.RefreshPowerLayout("player")
    assert(Anchor() == resource, "free power failed to relink")
    conf.detachedPowerBarAnchorToClassPower = false
    uf.RefreshPowerLayout("player")
    CheckFree(8, -3)
end
print("PASS detached power anchor across resource availability and player drag")

-- The first free place is saved for good, so it waits for the login's scale pass and for Player's own anchor.
do
    local function Login(configure)
        local fixture = Harness.New(root, "Mainline", { nativeLayout = true,
            beforeBoot = function(harness)
                MenuWorld.InstallNativeUnitInputs(harness.world)
                harness.env.MAX_BOSS_FRAMES = 5
            end })
        local uf, screen = fixture.UF, fixture.env.UIParent
        local db = uf.Config.GetDB()
        local conf = db.player
        screen:SetSize(1365, 768)
        conf.enabled, conf.showPower, conf.showPowerBar, conf.powerBarDetached = true, true, true, true
        conf.detachedPowerBarSyncClassPower, conf.detachedPowerBarAnchorToClassPower = false, false
        conf.detachedPowerBarWidth, conf.detachedPowerBarHeight = 275, 8
        conf.detachedPowerBarOffsetX, conf.detachedPowerBarOffsetY = 0, -4
        conf.offsetX, conf.offsetY = -300, -150
        configure(db, conf)
        uf.Config.Refresh()
        assert(uf.Apply("player"), "fixture did not apply Player")
        local frame = uf.frames.player
        local bar = frame.targetPowerBar
        -- Bar against Player in screen units: sideways between the centres, down from Player's bottom edge.
        local function CheckBelow(gap, label)
            local scale = frame:GetEffectiveScale()
            local dx, dy = (bar:GetCenter()) - (frame:GetCenter()), frame:GetBottom() - bar:GetTop()
            assert(math.abs(dx * scale) < 0.01 and math.abs(dy * scale - gap) < 0.01,
                ("%s: free power stands %.1f beside and %.1f below Player"):format(label, dx * scale, dy * scale))
        end
        local function Rescale(scale)
            db.general.msufUiScale = scale
            fixture.core.Require("MSUF_ApplyMsufScale", "free power scale test")(scale)
        end
        local function CheckKept(label)
            local ux, uy = screen:GetCenter()
            local x, y = conf.detachedPowerBarOriginX, conf.detachedPowerBarOriginY
            local scale = frame:GetScale()
            assert(math.abs(bar:GetCenter() * scale - ux - x) < 0.01 and math.abs((bar:GetTop() + 4) * scale - uy - y) < 0.01,
                label .. " moved free power off its saved place")
        end
        return fixture, conf, CheckBelow, CheckKept, Rescale
    end
    local fixture, conf, CheckBelow, CheckKept, Rescale = Login(function(db) db.general.msufUiScale = 0.7 end)
    assert(conf.detachedPowerBarOriginX == nil, "free power saved a place before the login scale")
    fixture:RunTimers()
    CheckBelow(4 * 0.7, "scaled login")
    fixture.UF.RefreshPowerLayout("player")
    CheckBelow(4 * 0.7, "power layout after a scaled login")
    assert(conf.detachedPowerBarOriginX and conf.detachedPowerBarOriginY, "settled free power saved no place")
    Rescale(1)
    fixture:RunTimers()
    CheckKept("a new MSUF scale")
    fixture.UF.RefreshPowerLayout("player")
    CheckKept("the next power layout")
    -- A reset place is not taken again between a scale write and Player's new placement.
    conf.detachedPowerBarOriginX, conf.detachedPowerBarOriginY = nil, nil
    Rescale(1)
    fixture.UF.Config.Refresh()
    fixture.UF.RefreshPowerLayout("player")
    assert(conf.detachedPowerBarOriginX == nil, "free power saved a place before Player was placed again")
    fixture:RunTimers()
    CheckBelow(4, "reset place")
    assert(conf.detachedPowerBarOriginX, "reset free power saved no place")

    -- Reloaded in combat with a scale the frames do not wear yet: the scale write waits for the end of the fight.
    fixture, conf, CheckBelow = Login(function(profile) profile.general.msufUiScale = 0.7 end)
    fixture:EnterCombat()
    assert(fixture.UF.Apply("player") == false, "fixture applied Player in combat")
    fixture:RunTimers()
    fixture:LeaveCombat()
    fixture:RunTimers()
    CheckBelow(4 * 0.7, "scaled login in combat")
    assert(conf.detachedPowerBarOriginX, "free power saved no place after a login in combat")

    fixture, conf, CheckBelow, CheckKept, Rescale = Login(function(_, player) player.anchorFrameName = "LateFreePowerAnchor" end)
    fixture:RunTimers()
    CheckBelow(4, "missing Player anchor")
    assert(conf.detachedPowerBarOriginX == nil, "free power saved the place of a missing Player anchor")
    local anchor = fixture.env.CreateFrame("Frame", "LateFreePowerAnchor", fixture.env.UIParent)
    anchor:SetSize(300, 40)
    anchor:SetPoint("CENTER", fixture.env.UIParent, "CENTER", 0, -120)
    fixture.env.LateFreePowerAnchor = anchor
    fixture.core.Require("MSUF_ScheduleLateAnchorReanchor", "free power anchor test")()
    fixture:RunTimers()
    CheckBelow(4, "late Player anchor")
    assert(conf.detachedPowerBarOriginX, "free power saved no place beside its late Player anchor")
    -- At its cached place Player takes a new scale like every other frame.
    local player, screen = fixture.UF.frames.player, fixture.env.UIParent
    local getCenter = player.GetCenter
    player.GetCenter = function(self)
        if select(2, self:GetPoint(1)) == screen then return getCenter(self) end
    end
    Rescale(0.7)
    fixture.UF.RefreshPowerLayout("player")
    fixture:RunTimers()
    assert(player._msufLoadedFromScreenCache and player:GetScale() == 0.7, "fixture did not hold Player at its cached place")
    CheckKept("an unplaced Player anchor")
    player.GetCenter = nil
    fixture.env.LateFreePowerAnchor = nil
    Rescale(0.5)
    fixture.UF.RefreshPowerLayout("player")
    fixture:RunTimers()
    assert(player._msufLoadedFromScreenCache and player:GetScale() == 0.5, "fixture did not hold Player at its cached place again")
    CheckKept("a missing Player anchor")

    fixture, conf, CheckBelow, CheckKept = Login(function(profile, saved)
        profile.general.msufUiScale, saved.anchorFrameName = 0.7, "GoneFreePowerAnchor"
        saved.detachedPowerBarOriginX, saved.detachedPowerBarOriginY = -400, -300
    end)
    fixture:RunTimers()
    CheckKept("a scaled login without the Player anchor")
end
print("PASS free power is placed once scale and Player anchor have settled")

local InstallClientLevels
-- An Auto-Hide rule gives a player resource another parent; every resource must stay on the Layer it was laid out on.
do
    local REGIONS = { Texture = true, FontString = true, MaskTexture = true, Line = true }
    -- What the client does and the shared widgets leave out: a frame that gets a parent stands one level above it, and a
    -- frame that changes its level takes its children along (Blizzard's SetParentMaintainRenderLayering works around it).
    function InstallClientLevels(widgets)
        local methods, create = widgets.Methods, widgets.CreateFrame
        function methods:SetFrameLevel(level)
            local delta = level - self.frameLevel
            self.frameLevel = level
            for _, child in ipairs(self.children) do child:SetFrameLevel(child.frameLevel + delta) end
        end
        function methods:SetParent(parent)
            local old = self.parent
            self.parent = parent
            if REGIONS[self.objectType] then return end
            for index, child in ipairs(old and old.children or {}) do
                if child == self then table.remove(old.children, index) break end
            end
            if parent then
                parent.children[#parent.children + 1] = self
                self:SetFrameLevel(parent.frameLevel + 1)
            end
        end
        function widgets:CreateFrame(kind, name, parent, template)
            local frame = create(self, kind, name, parent, template)
            if parent then frame.frameLevel = parent.frameLevel + 1 end
            return frame
        end
    end
    local RULES = { "playerPowerHideOOC", "playerPowerIndependentVisibility", "classPowerIndependentVisibility",
        "altManaIndependentVisibility", "playerHPBarIndependentVisibility" }

    for _, flavor in ipairs({ "Mainline", "Forever", "Mists" }) do
        local function Login(rulesSaved)
            local h = Harness.New(root, flavor, { beforeBoot = function(harness)
                InstallClientLevels(harness.widgets)
                MenuWorld.InstallNativeUnitInputs(harness.world)
                local env = harness.env
                env.MAX_BOSS_FRAMES = 5
                env.UnitAffectingCombat = function() return false end
                -- A Druid in Cat Form has them all at once: Energy, combo points, Alternative Mana and the extra health bar.
                env.UnitClass = function() return "Druid", "DRUID", 11 end
                env.C_SpecializationInfo.GetSpecialization = function() return 2 end
                env.GetShapeshiftFormID = function() return 1 end
                env.UnitPowerType = function() return 3, "ENERGY" end
                env.UnitPower = function(_, kind) return kind == 4 and 3 or 50 end
                env.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
            end })
            local db = h.UF.Config.GetDB()
            local conf, bars = db.player, db.bars
            conf.enabled, conf.showPower, conf.showPowerBar, conf.powerBarDetached = true, true, true, true
            conf.detachedPowerBarSyncClassPower, conf.detachedPowerBarAnchorToClassPower = false, false
            conf.detachedPowerBarFrameLevelOffset, conf.powerChunkedFill = 20, true
            conf.detachedPowerBarTextOnBar, conf.powerTextLayer = true, 21
            bars.detachedPowerBarOutline, bars.showClassPower, bars.showAltMana, bars.playerHPBarEnabled = 2, true, true, true
            for _, key in ipairs(RULES) do bars[key] = rulesSaved end
            h.UF.Config.Refresh()
            assert(h.UF.Factory.SpawnAll(), "the unit frames did not spawn")
            h:RunDeferred()
            return h, bars
        end
        local function Layout(h)
            h.UF.RefreshPowerLayout("player")
            h.core.Require("MSUF_ClassPower_Apply", "resource layer test")({ full = true, playerHP = true })
            h:RunDeferred()
        end
        local function Levels(h)
            local frame, health, levels = h.UF.frames.player, h.UF.PlayerHP.State, {}
            local function Note(name, region)
                assert(region, ("%s: the fixture shows no %s"):format(flavor, name))
                levels[#levels + 1] = { name = name, level = region:GetFrameLevel() }
            end
            local function Named(name)
                for _, region in ipairs(h.widgets.frames) do
                    if region:GetName() == name and region:IsShown() then return region end
                end
            end
            Note("detached power bar", frame.targetPowerBar)
            Note("power bar outline", frame.targetPowerBar.MSUFPowerBorderHost)
            Note("text on the power bar", frame.MSUFPowerTextLayer)
            for _, copy in ipairs(frame.powerLossTrail._msufLossTrailPool) do Note("spent power below the power bar", copy) end
            Note("class resource", Named("MSUF_ClassPowerContainer"))
            Note("alternative mana bar", Named("MSUF_AltManaContainer"))
            Note("extra health bar", health.visible and health.frame)
            Note("extra health bar outline", health.borderHost)
            return levels
        end
        local h, bars = Login(false)
        local wanted = Levels(h)
        for _, entry in ipairs(wanted) do
            assert(entry.level > h.UF.frames.player.hpBar:GetFrameLevel(), "the fixture hides the " .. entry.name .. " behind Player")
        end
        local function Check(world, when)
            for index, entry in ipairs(Levels(world)) do
                assert(entry.level == wanted[index].level, ("%s, %s: the %s left its Layer, frame level %d instead of %d")
                    :format(flavor, when, entry.name, entry.level, wanted[index].level))
            end
        end
        for _, key in ipairs(RULES) do
            bars[key] = true
            Layout(h)
            Check(h, key .. " switched on")
        end
        Layout(h)
        Check(h, "next layout with every rule on")
        h:EnterCombat()
        for _, key in ipairs(RULES) do bars[key] = false end
        Layout(h)
        h:LeaveCombat()
        h:RunDeferred()
        Check(h, "rules switched off in combat")
        Layout(h)
        Check(h, "next layout without a rule")
        -- Layer orders the class resource bar alone: its numbers stay on their own Text layer.
        bars.classPowerShowText = true
        local function CheckNumbers(layer, when)
            bars.classPowerFrameLevelOffset = layer
            Layout(h)
            if h.env.InCombatLockdown() then
                h:LeaveCombat()
                h:RunDeferred()
            end
            local numbers
            for _, region in ipairs(h.widgets.frames) do
                if region:GetObjectType() == "Frame" and region:GetParent() and region:GetParent():GetName() == "MSUF_ClassPowerContainer" then
                    for _, text in ipairs(region.regions) do
                        if text:GetObjectType() == "FontString" and text:IsShown() then numbers = region end
                    end
                end
            end
            local bar, layers = assert(numbers, flavor .. ": the class resource shows no number"):GetParent(), h.UF.Layers
            assert(bar:GetFrameLevel() == layers.ElementLevel(layer, 5, 0), flavor .. ": the class resource ignored Layer")
            assert(numbers:GetFrameLevel() == layers.TextLevel(bar, 5, 5), ("%s: Layer %d %s moved the numbers to frame level %d")
                :format(flavor, layer, when, numbers:GetFrameLevel()))
        end
        CheckNumbers(5, "at the start")
        CheckNumbers(15, "raised")
        CheckNumbers(0, "lowered")
        h:EnterCombat()
        CheckNumbers(12, "raised in combat")
        assert(#h.eventErrors == 0, h.eventErrors[1])
        Check(Login(true), "login with every rule saved")
    end
end
print("PASS visibility rules keep every player resource on its Layer")

-- Retail combo points must repaint on the native power event used by Blizzard's bar.
local Secrets = dofile(root .. "/tools/tests/classpower_secrets.lua")
Secrets.Install()
local points, charged, reads = 6, nil, 0
local combo = Harness.New(root, "Mainline", { beforeBoot = function(h)
    MenuWorld.InstallNativeUnitInputs(h.world)
    local env = h.env
    local power = env.Enum.PowerType
    env.issecretvalue, env.type, env.tonumber = Secrets.IsSecret, type, tonumber
    env.UnitClass = function() return "Rogue", "ROGUE", 4 end
    env.C_SpecializationInfo.GetSpecialization = function() return 2 end -- Outlaw
    env.UnitPowerType = function() return power.Energy, "ENERGY" end
    env.GetUnitChargedPowerPoints = function() return charged end
    local unitPower, unitPowerMax = env.UnitPower, env.UnitPowerMax
    env.UnitPower = function(unit, powerType, ...)
        if unit == "player" and powerType == power.ComboPoints then reads = reads + 1 return points end
        return unitPower(unit, powerType, ...)
    end
    env.UnitPowerMax = function(unit, powerType)
        if unit == "player" then
            if powerType == power.ComboPoints then return 7 end
            if powerType == power.Energy then return 100 end
        end
        return unitPowerMax(unit, powerType)
    end
end })
local comboDB = combo.UF.Config.GetDB()
local comboBars = comboDB.bars
comboBars.showClassPower = true
comboBars.showChargedComboPoints = true
comboBars.classPowerBgAlpha = 1
local gold, green, black = { 0.76, 0.72, 0.31 }, { 0.46, 0.73, 0.45 }, { 0, 0, 0 }
comboDB.general.classPowerColorOverrides = { COMBO_POINTS = gold, CHARGED = green }
comboDB.general.classPowerBgColorOverrides = { COMBO_POINTS = black }
local comboPlayer = combo.env.CreateFrame("Frame", nil, combo.env.UIParent)
comboPlayer:SetSize(200, 30)
combo.UF.frames.player = comboPlayer
combo.core.Require("MSUF_ClassPower_Refresh", "combo points test")()
combo:EnterCombat()

local slots = {}
for _, frame in ipairs(combo.widgets.frames) do
    local parent = frame:GetParent()
    if frame:GetObjectType() == "StatusBar" and frame:IsShown()
        and parent and parent:GetName() == "MSUF_ClassPowerContainer" then
        slots[#slots + 1] = frame
    end
end
assert(#slots == 7, "expected seven combo point slots, got " .. #slots)
local function CheckComboPoints(expected)
    for index, slot in ipairs(slots) do
        assert(slot:GetValue() == (index <= expected and 1 or 0),
            ("expected %d filled combo points, slot %d painted incorrectly"):format(expected, index))
    end
end

CheckComboPoints(6)
points = 0
combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
CheckComboPoints(0)
points = 2
combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "ENERGY")
CheckComboPoints(0)
combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
CheckComboPoints(2)
print("PASS Retail combo points repaint on the native power event")

local function CheckComboColor(index, fill, background)
    local slot = slots[index]
    local r, g, b = slot:GetStatusBarColor()
    assert(r == fill[1] and g == fill[2] and b == fill[3], "unexpected combo fill on slot " .. index)
    r, g, b = slot._bg:GetVertexColor()
    assert(r == background[1] and g == background[2] and b == background[3],
        "unexpected combo background on slot " .. index)
end
for i = 1, #slots do CheckComboColor(i, gold, black) end
charged = { 1, 4 }
combo.world:FireEvent("UNIT_POWER_POINT_CHARGE", "player")
CheckComboColor(1, green, black)
CheckComboColor(2, gold, black)
-- The ordinary UI still marks an unfilled but publicly charged slot.
CheckComboColor(4, green, { green[1] * 0.45, green[2] * 0.45, green[3] * 0.45 })

points, charged = Secrets.New("number"), Secrets.New("table")
local stop = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_Segmented.lua", { strict = true })
combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
assert(#stop() == 0, "Combo Points renderer inspected the restricted count")
for i, slot in ipairs(slots) do
    local left, right = slot:GetMinMaxValues()
    assert(left == i - 1 and right == i and rawequal(slot:GetValue(), points), "native combo range/value lost")
    CheckComboColor(i, gold, black)
end

combo.world:FireEvent("UNIT_POWER_POINT_CHARGE", "player")
points, charged = 2, { 2 }
combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
CheckComboPoints(2)
CheckComboColor(1, gold, black)
CheckComboColor(2, green, black)

charged = { 1, Secrets.New("number") }
combo.world:FireEvent("UNIT_POWER_POINT_CHARGE", "player")
CheckComboPoints(2)
CheckComboColor(1, green, black)
CheckComboColor(2, gold, black)
print("PASS Retail combo points use public charge colours and clear stale tint on restriction")

-- The visual outputs stay hot when the player row is parked. Reattaching the
-- single nameplate output must never go back to UnitPower for its first paint.
combo:LeaveCombat()
local target, plate = combo.env.CreateFrame("Frame", nil, combo.env.UIParent), combo.env.CreateFrame("Frame", nil, combo.env.UIParent)
combo.UF.frames.target = target
target:SetSize(250, 40)
comboBars.showTargetClassPower = true
comboBars.targetClassPowerWidth, comboBars.targetClassPowerHeight = 121, 9
comboBars.targetClassPowerOffsetX, comboBars.targetClassPowerOffsetY = 3, -17
local update = combo.core.Require("MSUF_ClassPower_Refresh", "mirror test")
update()
local function Output(parent, fixture)
    local list = {}
    for _, frame in ipairs((fixture or combo).widgets.frames) do
        local container = frame:GetParent()
        if frame:GetObjectType() == "StatusBar" and container and container:GetParent() == parent and container:IsShown()
            and frame:IsShown() then list[#list + 1] = frame end
    end
    return list
end
local copies = Output(target)
assert(#copies == 7, "Target did not receive the seven player pips")
assert(copies[1]:GetParent():GetHeight() == 9)
local setPlate = assert(combo.core.HostAPI.SetClassPowerPlate)
setPlate(plate, 104, 7)
local plateBars = Output(plate)
assert(#plateBars == 7 and plateBars[1]:GetParent():GetHeight() == 7)
local function VerifyMirrors(n)
    points, reads = n, 0
    combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    assert(reads == 1, "extra resource reads: " .. reads)
    for i, bar in ipairs(slots) do
        for _, mirror in ipairs({ copies[i], plateBars[i] }) do
            assert(rawequal(mirror:GetValue(), bar:GetValue()), "stale resource mirror at " .. i)
            assert(mirror:GetAlpha() == bar:GetAlpha(), "alpha mismatch")
            assert(mirror:GetStatusBarColor() == bar:GetStatusBarColor(), "fill mismatch")
            assert(mirror:GetMinMaxValues() == bar:GetMinMaxValues(), "range mismatch")
        end
    end
end
do
    local resize = combo.core.Require("MSUF_ClassPower_RefreshLayout", "mirror test")
    local oldCharge, oldShape, oldWidth = charged, comboBars.classPowerShape, comboBars.targetClassPowerWidth
    local function CheckBackground(expected, alpha)
        for name, row in pairs({ player = slots, target = copies, plate = plateBars }) do
            local r, g, b, a = row[4]._bg:GetVertexColor()
            assert(r == expected[1] and g == expected[2] and b == expected[3] and a == alpha,
                name .. " lost the combo point background")
        end
    end
    local function CheckPlacement(width, color, alpha)
        CheckBackground(color, alpha)
        reads = 0
        comboBars.targetClassPowerWidth = width
        combo.core.ClassPowerConfig.PlaceTarget()
        setPlate(plate, width, 7)
        assert(math.abs(copies[4]:GetParent():GetWidth() - width) < 1, "target width did not change")
        assert(math.abs(plateBars[4]:GetParent():GetWidth() - width) < 1, "plate width did not change")
        assert(resize())
        assert(reads == 0, "placing charged pips reread combo points")
        CheckBackground(color, alpha)
    end
    charged = { 4 }
    combo.world:FireEvent("UNIT_POWER_POINT_CHARGE", "player")
    CheckPlacement(137, { green[1] * .45, green[2] * .45, green[3] * .45 }, 1)
    local custom = { .8, .7, .1 }
    comboDB.general.classPowerBgColorOverrides.CHARGED = custom
    comboBars.classPowerShape = "CIRCLE"
    comboBars.chargedComboPointBgMode, comboBars.chargedComboPointBgAlpha = "custom", .7
    update()
    CheckPlacement(159, custom, .7)
    VerifyMirrors(4)
    CheckBackground(black, 1)
    VerifyMirrors(3)
    CheckBackground(custom, .7)
    charged = {}
    combo.world:FireEvent("UNIT_POWER_POINT_CHARGE", "player")
    CheckBackground(black, 1)
    charged, comboBars.classPowerShape, comboBars.targetClassPowerWidth = oldCharge, oldShape, oldWidth
    comboBars.chargedComboPointBgMode, comboBars.chargedComboPointBgAlpha = nil, nil
    comboDB.general.classPowerBgColorOverrides.CHARGED = nil
    update()
end
VerifyMirrors(4)
reads = 0
setPlate(plate, 148, 8)
assert(reads == 0 and plateBars[1]:GetParent():GetHeight() == 8)
comboBars.showClassPower = false
update()
assert(not slots[1]:GetParent():IsShown(), "player row leaked")
VerifyMirrors(3)
local done = Secrets.Watch(root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_Build.lua", { strict = true })
VerifyMirrors(Secrets.New("number"))
assert(#done() == 0, "mirror inspected a secret")
comboBars.showTargetClassPower = false
points = 1
update()
assert(#Output(target) == 0 and #Output(plate) == 7, "nameplate-only mode")
setPlate(nil)
assert(#Output(plate) == 0, "stale nameplate")
print("PASS single class power read, target-only geometry and nameplate reuse")

local legacy = { targetUnitFrameResource = true, targetUnitFrameResourceWidth = 149,
    targetUnitFrameResourceHeight = 12, targetUnitFrameResourceY = -31 }
comboBars.showTargetClassPower, comboBars.targetClassPowerWidth = nil, nil
comboBars.targetClassPowerHeight, comboBars.targetClassPowerOffsetY = nil, nil
setPlate(nil, nil, nil, legacy)
assert(comboBars.showTargetClassPower and comboBars.targetClassPowerWidth == 149
    and comboBars.targetClassPowerHeight == 12 and comboBars.targetClassPowerOffsetY == -31)
assert(#Output(target) == 7, "target alone did not start")
comboBars.showTargetClassPower = false
update()
setPlate(nil, nil, nil, legacy)
assert(comboBars.showTargetClassPower == false and #Output(target) == 0, "disabled target was reimported")
print("PASS migration and explicit Target opt-out")

-- Void Metamorphosis paints the same resource with a different background.
do
    local stacks
    local dh = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.SPEC_DEMONHUNTER_DEVOURER = 3
        -- Let the controller use its numeric spell IDs instead of the world's opaque constants.
        e.Constants = setmetatable({ UnitPowerSpellIDs = {} }, { __index = e.Constants })
        e.UnitClass = function() return "Demon Hunter", "DEMONHUNTER", 12 end
        e.C_SpecializationInfo.GetSpecialization = function() return 3 end
        e.UnitPowerType = function() return 17, "FURY" end
        e.C_Spell = { GetSpellMaxCumulativeAuraApplications = function() return 40 end }
        e.GetCollapsingStarCost = function() return 20 end
        e.C_UnitAuras.GetPlayerAuraBySpellID = function(id)
            if stacks and (id == 1217607 or id == 1227702) then
                return { spellId = id, auraInstanceID = id, applications = id == 1217607 and 1 or stacks }
            end
        end
    end })
    local db = dh.UF.Config.GetDB()
    local b = db.bars
    b.showClassPower, b.showTargetClassPower, b.classPowerBgAlpha = true, true, 1
    b.targetClassPowerWidth = 121
    local normal, meta = { 1, 0, 0 }, { 0, 0, 1 }
    db.general.classPowerBgColorOverrides = { SOUL_FRAGMENTS = normal, SOUL_FRAGMENTS_META = meta }
    local function Parent()
        local frame = dh.env.CreateFrame("Frame", nil, dh.env.UIParent)
        frame:SetSize(200, 30)
        return frame
    end
    local owner, unit, host = Parent(), Parent(), Parent()
    dh.UF.frames.player, dh.UF.frames.target = owner, unit
    local rebuild = dh.core.Require("MSUF_ClassPower_Refresh", "Devourer mirrors")
    local placePlate = dh.core.HostAPI.SetClassPowerPlate
    placePlate(host, 104, 7)
    dh:RunDeferred()
    assert(dh.core.CPBuilders.ClassPowerType() == "SOUL_FRAGMENTS")
    local rows = { player = Output(owner, dh)[1], target = Output(unit, dh)[1], plate = Output(host, dh)[1] }
    local failures = {}
    local function Check(label, color)
        assert(#dh.eventErrors == 0, dh.eventErrors[1])
        for _, name in ipairs({ "player", "target", "plate" }) do
            local bar = assert(rows[name], name .. " missing")
            local r, g, blue, a = bar._bg:GetVertexColor()
            if r ~= color[1] or g ~= color[2] or blue ~= color[3] or a ~= 1 then
                failures[#failures + 1] = name .. " background " .. label
            end
            assert(bar:GetValue() == (stacks or 0) / 20, name .. " fill " .. label)
        end
    end
    local function Aura(count)
        stacks = count
        dh.world:FireEvent("UNIT_AURA", "player")
        dh:RunDeferred()
    end
    local function Resize(width)
        b.targetClassPowerWidth = width
        dh.core.ClassPowerConfig.PlaceTarget()
        placePlate(host, width, 7)
        assert(math.abs(rows.target:GetParent():GetWidth() - width) < 1)
        assert(math.abs(rows.plate:GetParent():GetWidth() - width) < 1)
    end
    Resize(137)
    Check("outside Meta", normal)
    Aura(5)
    Check("entering Meta", meta)
    placePlate(host, 137, 7)
    Check("at unchanged plate width", meta)
    Resize(159)
    Check("after resize", meta)
    Aura(10)
    Check("after stack change", meta)
    rebuild()
    Check("after rebuild", meta)
    b.classPowerBgAlpha = .5
    local layout = dh.core.Require("MSUF_ClassPower_RefreshLayout", "Devourer undo")
    assert(layout())
    local r, g, blue, alpha = rows.player._bg:GetVertexColor()
    assert(alpha == .5, "layout ignored restored background alpha")
    if r ~= 0 or g ~= 0 or blue ~= 1 then failures[#failures + 1] = "player background after alpha restore" end
    b.classPowerBgAlpha = 1
    assert(layout())
    Check("after layout", meta)
    Aura(nil)
    Check("leaving Meta", normal)
    assert(#failures == 0, table.concat(failures, ", "))
end

-- The count under a resource row, checked for its painted colour.
local function CheckCountColor(container, r, g, b, a, label)
    local count
    for _, child in ipairs({ container:GetChildren() }) do
        for _, region in ipairs({ child:GetRegions() }) do
            if region:GetObjectType() == "FontString" and region:IsShown() then count = region end
        end
    end
    assert(count, label .. ": the count is hidden")
    local pr, pg, pb, pa = count:GetTextColor()
    assert(pr == r and pg == g and pb == b and pa == a,
        ("%s: count painted %.2f %.2f %.2f %.2f"):format(label, pr, pg, pb, pa))
end
do
    local general, player = comboDB.general, slots[1]:GetParent()
    comboBars.showClassPower, comboBars.showTargetClassPower, comboBars.classPowerShowText = true, true, true
    general.classPowerColorOverrides.RESOURCE_TEXT, general.fontTextAlpha = { 0.2, 0.7, 0.5 }, 0.8
    points = 2
    update()
    CheckCountColor(player, 0.2, 0.7, 0.5, 0.8, "combo points after a refresh")
    points = 3
    combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    CheckCountColor(player, 0.2, 0.7, 0.5, 0.8, "combo points after a new point")
    CheckCountColor(Output(target)[1]:GetParent(), 0.2, 0.7, 0.5, 0.8, "combo points on the Target frame")
    points = Secrets.New("number")
    combo.world:FireEvent("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    CheckCountColor(player, 0.2, 0.7, 0.5, 0.8, "restricted combo points")
    general.classPowerColorOverrides.RESOURCE_TEXT = { 0.9, 0.4, 0.1 }
    points = 3
    combo.core.Require("MSUF_ClassPower_Apply", "count colour test")({ colors = true })
    CheckCountColor(player, 0.9, 0.4, 0.1, 0.8, "combo points after picking a colour")
end
print("PASS combo point count keeps the chosen text colour and opacity")

do
    -- Forever combo points belong to the selected target. Energy and a target swap
    -- both update the same three displays through the client power provider.
    local calls, comboValue = 0, 3
    local forever = Harness.New(root, "Forever", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.UnitClass = function() return "Rogue", "ROGUE", 4 end
        e.UnitPowerType = function() return 3, "ENERGY" end
        e.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
        e.GetComboPoints = function(unit, selected)
            assert(unit == "player" and selected == "target")
            calls = calls + 1
            return comboValue
        end
    end })
    local fb = forever.UF.Config.GetDB().bars
    fb.showClassPower, fb.showTargetClassPower = true, true
    local function Frame()
        local frame = forever.env.CreateFrame("Frame", nil, forever.env.UIParent)
        frame:SetSize(200, 30)
        return frame
    end
    local fplayer, ftarget, fplate = Frame(), Frame(), Frame()
    forever.UF.frames.player, forever.UF.frames.target = fplayer, ftarget
    forever.core.HostAPI.SetClassPowerPlate(fplate, 110, 6)
    local function VerifyForever(event, value, ...)
        comboValue, calls = value, 0
        forever.world:FireEvent(event, ...)
        assert(calls == 1, event .. " GetComboPoints reads: " .. calls)
        local seen = {}
        for _, frame in ipairs(forever.widgets.frames) do
            local parent = frame:GetParent()
            local owner = parent and parent:GetParent()
            if (owner == fplayer or owner == ftarget or owner == fplate) and frame:GetObjectType() == "StatusBar"
                and parent:IsShown() and frame:IsShown() then
                local index = (seen[owner] or 0) + 1
                seen[owner] = index
                local lo, hi = frame:GetMinMaxValues()
                local expected = value >= index and hi or lo
                assert(frame:GetValue() == expected, event .. " stale slot " .. index)
            end
        end
        assert(seen[fplayer] == 5 and seen[ftarget] == 5 and seen[fplate] == 5, "Forever output count")
    end
    VerifyForever("UNIT_POWER_FREQUENT", 4, "player", "ENERGY")
    VerifyForever("PLAYER_TARGET_CHANGED", 1)
    VerifyForever("UNIT_POWER_FREQUENT", 0, "player", "COMBO_POINTS")
    print("PASS Forever target swaps, Energy and zero points with a single shared read")
end

do
    local calls, spent, elapsed = 0, 0, 3
    local dk = Harness.New(root, "Mainline", { beforeBoot = function(h)
        InstallClientLevels(h.widgets)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.UnitClass = function() return "Death Knight", "DEATHKNIGHT", 6 end
        e.UnitPowerType = function() return 6, "RUNIC_POWER" end
        e.UnitPowerMax = function(_, kind) return kind == 5 and 6 or 100 end
        e.GetRuneCooldown = function(i)
            calls = calls + 1
            if i <= spent then return e.GetTime() - elapsed, 10, false end
            return 0, 10, true
        end
        e.UnitHasVehicleUI = function() return false end
    end })
    local db = dk.UF.Config.GetDB().bars
    db.showClassPower, db.runeShowTime = true, true
    db.classPowerShowText, db.classPowerFrameLevelOffset, db.classPowerTextLayer = false, 5, 5
    local function MakeFrame()
        local frame = dk.env.CreateFrame("Frame", nil, dk.env.UIParent)
        frame:SetSize(200, 30)
        return frame
    end
    local p, t, n = MakeFrame(), MakeFrame(), MakeFrame()
    dk.UF.frames.player, dk.UF.frames.target = p, t
    local refresh = dk.core.Require("MSUF_ClassPower_Refresh", "rune test")
    refresh()
    local function Sample(value)
        calls, spent = 0, value
        dk.world:FireEvent("RUNE_POWER_UPDATE", 1, false)
        return calls
    end
    local baseline = Sample(2)
    db.showTargetClassPower = true
    dk.core.HostAPI.SetClassPowerPlate(n, 100, 8)
    local withOutputs = Sample(3)
    assert(baseline == 6 and withOutputs == baseline, "rune reads " .. baseline .. "/" .. withOutputs)
    local byOwner = { [p] = {}, [t] = {}, [n] = {} }
    for _, frame in ipairs(dk.widgets.frames) do
        local parent = frame:GetParent()
        local out = parent and byOwner[parent:GetParent()]
        if out and frame:GetObjectType() == "StatusBar" and parent:IsShown() and frame:IsShown() then
            out[#out + 1] = frame
        end
    end
    for _, out in pairs(byOwner) do
        assert(#out == 6, "rune count " .. #out)
        for i, bar in ipairs(out) do
            assert(bar:GetValue() == byOwner[p][i]:GetValue(), "rune " .. i)
            assert(bar:GetAlpha() == byOwner[p][i]:GetAlpha(), "rune alpha " .. i)
        end
    end
    Sample(6)
    db.classPowerFrameLevelOffset = 12
    refresh()
    for _, out in pairs(byOwner) do
        local timer = assert(out[1]._runeText, "no rune time"):GetParent()
        local bar, layers = timer:GetParent(), dk.UF.Layers
        assert(bar:GetFrameLevel() == layers.ElementLevel(12, 5, 0), "the runes ignored Layer")
        assert(timer:GetFrameLevel() == layers.TextLevel(bar, 5, 5), "Layer moved the rune times")
    end
    local blanks, hides = 0, 0
    for _, out in pairs(byOwner) do
        for _, bar in ipairs(out) do
            local text = assert(bar._runeText)
            local set, hide = text.SetText, text.Hide
            function text:SetText(value)
                if value == "" then blanks = blanks + 1 end
                return set(self, value)
            end
            function text:Hide()
                hides = hides + 1
                return hide(self)
            end
        end
    end
    Sample(0)
    assert(blanks == 18 and hides == 18, "clear each rune output once on completion")
    blanks, hides = 0, 0
    assert(Sample(0) == 6 and blanks == 0 and hides == 0, "ready runes repainted hidden countdowns")
    Sample(1)
    for _, out in pairs(byOwner) do
        assert(out[1]._runeText:IsShown() and not out[2]._runeText:IsShown(), "rune time did not resume")
    end
    assert(blanks == 0 and hides == 0, "spending one rune cleared unrelated countdowns")
    -- The fallback rounds the final fraction to zero before the ready event arrives.
    elapsed = 9.99
    Sample(1)
    assert(blanks == 3 and hides == 3, "final rune tick did not clear the mirrored text")
    Sample(0)
    assert(blanks == 3 and hides == 3, "ready event cleared the final tick twice")
    print("PASS six rune reads with one or three outputs")
end

-- The first Cat Form of a session can come in combat: the new bar needs a place
-- at once, keeps it for the fight and takes its final one afterwards.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local form
    local druid = Harness.New(root, flavor, { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.C_SpecializationInfo.GetSpecialization = function() return 2 end
        e.GetShapeshiftFormID = function() return form end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function()
            if form then return 3, "ENERGY" end
            return 0, "MANA"
        end
        e.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
        e.UnitPower = function(_, kind) return kind == 4 and 3 or 50 end
        e.GetComboPoints = function() return 3 end
    end })
    local db = druid.UF.Config.GetDB().bars
    -- Mainline: anchored to a cooldown row whose place was never cached.
    db.showClassPower, db.classPowerAnchorToCooldown = true, flavor == "Mainline"
    local unit = druid.env.CreateFrame("Frame", nil, druid.env.UIParent)
    unit:SetSize(200, 30)
    druid.UF.frames.player = unit
    local rebuild = druid.core.Require("MSUF_ClassPower_Refresh", "first combat form test")
    local function Bar()
        for _, frame in ipairs(druid.widgets.frames) do
            if frame:GetName() == "MSUF_ClassPowerContainer" then return frame end
        end
    end
    rebuild()
    assert(not Bar(), "caster form already built the resource")
    druid:EnterCombat()
    form = 1
    rebuild()
    local bar = assert(Bar(), "Cat Form built no resource in combat")
    local function CheckPlace(label)
        local point, anchor = bar:GetPoint(1)
        assert(bar:IsShown() and bar:GetNumPoints() == 1 and point == "TOPLEFT" and anchor == unit,
            flavor .. " combo points have no place " .. label)
    end
    CheckPlace("in combat")
    local moves, setPoint = 0, bar.SetPoint
    bar.SetPoint = function(...) moves = moves + 1 return setPoint(...) end
    rebuild()
    CheckPlace("after a second combat refresh")
    assert(moves == 0, "a placed bar moved again in combat")
    -- A container promoted into a protected anchor family is never placed in combat.
    bar:ClearAllPoints()
    bar._msufLayoutInitialized, bar.IsProtected = nil, function() return true end
    rebuild()
    assert(moves == 0 and bar:GetNumPoints() == 0, "a protected container was anchored in combat")
    bar.IsProtected = nil
    druid:LeaveCombat()
    rebuild()
    CheckPlace("after combat")
end
print("PASS first combat Cat Form places the resource once")

-- A unit frame can stand on the class resource (Custom Anchor Frame "MSUF_ClassPowerContainer"). The client protects whatever a
-- protected frame is anchored to, also through other frames, and blocks Show, Hide and the geometry calls on it in combat. The bar
-- still follows the Druid's form there, and the unit frame keeps its place until combat ends.
local function CheckResourceAnchor(flavor, held)
    local form, container = 1, nil
    local druid = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(h)
        MenuWorld.ApplyCoreTocMetadata(h.world)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.C_SpecializationInfo.GetSpecialization = function() return 2 end
        e.GetShapeshiftFormID = function() return form end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() return form == 1 and 3 or 0, form == 1 and "ENERGY" or "MANA" end
        e.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
        e.UnitPower = function(_, kind) return kind == 4 and 3 or 50 end
        e.GetComboPoints = function() return 3 end
        local create = e.CreateFrame
        e.CreateFrame = function(kind, name, ...)
            local frame = create(kind, name, ...)
            if name == "MSUF_ClassPowerContainer" then e[name], container = frame, frame end
            return frame
        end
    end })
    local UF, db = druid.UF, druid.UF.Config.GetDB()
    db.bars.showClassPower = true
    db.target.anchorFrameName, db.target.offsetX, db.target.offsetY = "MSUF_ClassPowerContainer", 200, 40
    assert(UF.Factory.SpawnAll(), "the unit frames did not spawn")
    local rebuild = druid.core.Require("MSUF_ClassPower_Refresh", "class resource as an anchor test")
    rebuild()
    druid:RunTimers()
    UF.Factory.ForceReanchor("target")
    local target = assert(UF.GetFrame("target"))
    local function StandsOn(frame, region)
        for i = 0, frame:GetNumPoints() do
            local relative
            if i == 0 then relative = type(frame.allPoints) == "table" and frame.allPoints or nil
            else relative = select(2, frame:GetPoint(i)) end
            if relative and relative ~= druid.env.UIParent and (relative == region or StandsOn(relative, region)) then return true end
        end
        return false
    end
    assert(target.protected and StandsOn(target, container), "fixture: Target does not stand on the class resource")
    function container:IsProtected() return StandsOn(target, self), false end
    for _, name in ipairs({ "Show", "Hide", "SetShown", "ClearAllPoints", "SetPoint", "SetSize", "SetWidth", "SetHeight" }) do
        local original = container[name]
        container[name] = function(self, ...)
            assert(not (druid.env.InCombatLockdown() and self:IsProtected()),
                flavor .. ": the client blocks " .. name .. " on the class resource in combat, a unit frame is anchored to it")
            return original(self, ...)
        end
    end
    local function Form(id, label)
        form = id
        druid:Event("UPDATE_SHAPESHIFT_FORM")
        druid:Event("UNIT_DISPLAYPOWER", "player")
        druid:RunTimers()
        assert(container:IsShown() == (id == 1), flavor .. ": wrong combo points " .. label)
    end
    local x, y = target:GetCenter()
    local function Target(dx, label)
        local cx, cy = target:GetCenter()
        assert(cx == x + dx and cy == y, ("%s: Target stands %g, %g off %s"):format(flavor, cx - x - dx, cy - y, label))
    end
    -- Combat can begin while the mouse is still held. The live drag must
    -- keep the same proxy the factory will detach at the combat edge.
    if held then
        local editor = druid.core.EditModeController or druid.core.Require("MSUF_EM2", "class resource drag")
        db.general.editModeSnapEnabled = false
        assert(editor.State.Enter("target"))
        druid:RunTimers()
        local mover = assert(editor.Movers.Get("target"))
        local cx, cy = mover:GetCenter()
        druid.env.GetCursorPosition = function() return cx, cy end
        druid.env.IsMouseButtonDown = function() return true end
        local ticker
        for _, widget in ipairs(druid.world.widgets.frames) do
            if widget.frameName == "MSUF_EM2_TickerFrame" then ticker = widget end
        end
        assert(ticker and mover:GetScript("OnMouseDown")(mover, "LeftButton"))
        mover:GetScript("OnDragStart")(mover, "LeftButton")
        for i = 1, 3 do
            cx, cy = cx + 40, cy + 20
            ticker:GetScript("OnUpdate")(ticker, .05)
        end
        assert(editor.Ticker.IsDragging(), "no active target drag")
        local movedX, movedY = target:GetCenter()
        assert(movedX ~= x and movedY ~= y, "the target did not move")
        x, y = movedX, movedY
    end
    druid:EnterCombat()
    Form(0, "after leaving Cat Form in combat")
    Form(1, "in Cat Form in combat")
    db.bars.classPowerOffsetX = (tonumber(db.bars.classPowerOffsetX) or 0) + 30
    rebuild()
    Target(0, "in combat")
    druid:LeaveCombat()
    rebuild()
    druid:RunTimers()
    Target(30, "after combat, where the class resource moved 30 px to the right")
    assert(#druid.eventErrors == 0, tostring(druid.eventErrors[1]))
end
for _, flavor in ipairs({ "Mainline", "Forever", "Vanilla" }) do
    CheckResourceAnchor(flavor, false)
    CheckResourceAnchor(flavor, true)
end
print("PASS a unit frame anchored to the class resource leaves it free in combat")

-- Elements anchored to the class resource (GCD bar, Focus interrupt icon, timers, totems) hold its place while a form hides it,
-- from a login outside Cat Form on, and need no move when the resource comes back during a fight.
for _, flavor in ipairs({ "Mainline", "Forever", "Vanilla", "Mists" }) do
    local form = 0
    local druid = Harness.New(root, flavor, { nativeLayout = true, beforeBoot = function(h)
        MenuWorld.ApplyCoreTocMetadata(h.world)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.C_SpecializationInfo.GetSpecialization = function() return 2 end
        e.GetShapeshiftFormID = function() return form end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() return form == 1 and 3 or 0, form == 1 and "ENERGY" or "MANA" end
        e.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
        e.UnitPower = function(_, kind) return kind == 4 and 3 or 50 end
        e.GetComboPoints = function() return 3 end
        local create = e.CreateFrame
        e.CreateFrame = function(kind, name, ...)
            local frame = create(kind, name, ...)
            if name == "MSUF_ClassPowerContainer" then e[name] = frame end
            return frame
        end
    end })
    local UF, db = druid.UF, druid.UF.Config.GetDB()
    db.bars.showClassPower = true
    -- Player Power matches the width of the shown class resource; its own width is due while there is none.
    db.player.showPowerBar, db.player.powerBarDetached, db.player.detachedPowerBarWidth = true, true, 130
    db.player.detachedPowerBarSyncClassPower, db.player.detachedPowerBarAnchorToClassPower = true, false
    -- The extra Player health bar stands on the Player frame until the character has a class resource.
    db.bars.playerHPBarEnabled, db.bars.classPowerWidthMode, db.bars.classPowerWidth = true, "custom", 120
    assert(UF.Factory.SpawnAll(), "the unit frames did not spawn")
    local power = UF.frames.player.targetPowerBar
    local rebuild = druid.core.Require("MSUF_ClassPower_Refresh", "class resource follower test")
    rebuild()
    druid:RunTimers()
    local function Container()
        for _, frame in ipairs(druid.widgets.frames) do
            if frame:GetName() == "MSUF_ClassPowerContainer" then return frame end
        end
    end
    assert(not Container(), flavor .. ": caster form built a class resource nothing hangs on")
    local health = UF.PlayerHP.State.frame
    local function HealthOn(region, width, label)
        assert(select(2, health:GetPoint(1)) == region and health:GetWidth() == width,
            ("%s: the extra health bar is %s wide or on another bar %s"):format(flavor, health:GetWidth(), label))
    end
    HealthOn(UF.frames.player, UF.frames.player:GetWidth(), "without a class resource")
    local registry = druid.core.EditModeController.Registry
    local host = druid.env.CreateFrame("Frame", nil, druid.env.UIParent)
    local marker = registry.AnchorParent(host, "classpower", "CENTER")
    local home
    local function PowerWidth(label, own)
        local shown = Container():IsShown()
        local width = shown and Container():GetWidth() or own or 130
        assert(power:GetWidth() == width, ("%s: Player Power is %s wide %s, wants %s"):format(flavor, power:GetWidth(), label, width))
        assert(not shown or width ~= 130, "fixture: the class resource has Player Power's own width")
    end
    local function Follows(label, dx)
        local container = assert(Container(), flavor .. ": the class resource has no place " .. label)
        local point, _, relative, x, y = marker:GetPoint(1)
        home = home or x
        assert(point == "CENTER" and relative == "BOTTOMLEFT" and x == home + (dx or 0) and select(2, container:GetCenter()) == y,
            ("%s: the follower stands at %s %s, %s %s"):format(flavor, relative, tostring(x), tostring(y), label))
    end
    local function Form(id, label, dx)
        form = id
        druid:Event("UPDATE_SHAPESHIFT_FORM")
        druid:Event("UNIT_DISPLAYPOWER", "player")
        druid:RunTimers()
        assert(Container():IsShown() == (id == 1), flavor .. ": wrong combo points " .. label)
        Follows(label, dx)
    end
    Follows("before the first Cat Form")
    rebuild()
    PowerWidth("beside a followed resource never shown")
    HealthOn(UF.frames.player, UF.frames.player:GetWidth(), "beside a followed resource never shown")
    db.player.detachedPowerBarWidth = 180
    UF.Config.Refresh()
    assert(UF.Apply("player"))
    PowerWidth("after its own width changed", 180)
    db.player.detachedPowerBarWidth = 130
    UF.Config.Refresh()
    assert(UF.Apply("player"))
    Form(1, "in Cat Form")
    PowerWidth("in Cat Form")
    HealthOn(Container(), 120, "in Cat Form")
    assert((Container():GetCenter()) == home, flavor .. ": the follower stands off the class resource")
    Form(0, "after leaving Cat Form")
    PowerWidth("after leaving Cat Form")
    local moves, setPoint = 0, marker.SetPoint
    marker.SetPoint = function(...) moves = moves + 1 return setPoint(...) end
    druid:EnterCombat()
    Form(1, "in Cat Form in combat")
    Form(0, "after leaving Cat Form in combat")
    druid:LeaveCombat()
    druid:RunTimers()
    Follows("after combat")
    assert(moves == 0, flavor .. ": a form change moved the follower")
    -- The hidden place follows its settings.
    db.bars.classPowerOffsetX = (tonumber(db.bars.classPowerOffsetX) or 0) + 30
    rebuild()
    Follows("beside a hidden resource moved 30 px", 30)
    db.bars.showClassPower = false
    rebuild()
    assert(select(3, marker:GetPoint(1)) == "CENTER", flavor .. ": the follower kept the place of a disabled class resource")
    db.bars.showClassPower = true
    rebuild()
    Follows("after switching the class resource on again", 30)
    registry.ReleaseAnchor(host)
    assert(#druid.eventErrors == 0, tostring(druid.eventErrors[1]))
end
print("PASS elements anchored to the class resource keep their place while a form hides it")

-- Destruction shards: a partly filled first shard is not an empty bar.
do
    local fragments, spec = 0, 3
    local warlock = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.SPEC_WARLOCK_DEMONOLOGY, e.SPEC_WARLOCK_DESTRUCTION = 2, 3
        e.UnitClass = function() return "Warlock", "WARLOCK", 9 end
        e.C_SpecializationInfo.GetSpecialization = function() return spec end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerDisplayMod = function() return 10 end
        e.UnitPowerMax = function(_, kind) return kind == 7 and 5 or 100 end
        e.UnitPower = function(_, kind, unmodified)
            if kind ~= 7 then return 50 end
            return unmodified and fragments or math.floor(fragments / 10)
        end
    end })
    local settings = warlock.UF.Config.GetDB().bars
    settings.showClassPower, settings.classPowerHideWhenEmpty, settings.classPowerHideWhenFull = true, true, true
    settings.classPowerShowText = true
    warlock.UF.Config.GetDB().general.classPowerColorOverrides = { RESOURCE_TEXT = { 0.2, 0.7, 0.5 } }
    local unit = warlock.env.CreateFrame("Frame", nil, warlock.env.UIParent)
    unit:SetSize(200, 30)
    warlock.UF.frames.player = unit
    warlock.core.Require("MSUF_ClassPower_Refresh", "fractional shard test")()
    local bar
    for _, frame in ipairs(warlock.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then bar = frame break end
    end
    local function SetFragments(value)
        fragments = value
        warlock.world:FireEvent("UNIT_POWER_FREQUENT", "player", "SOUL_SHARDS")
    end
    for _, case in ipairs({ { 0, 0 }, { 1, 1 }, { 9, 1 }, { 10, 1 }, { 49, 1 }, { 50, 0 } }) do
        SetFragments(case[1])
        assert(bar:GetAlpha() == case[2], ("%.1f shards: wrong visibility with Hide when empty and full"):format(case[1] / 10))
    end
    for _ = 1, 2 do
        SetFragments(19)
        CheckCountColor(bar, 1, 0.1, 0.1, 1, "low shard warning")
        SetFragments(20)
        CheckCountColor(bar, 0.2, 0.7, 0.5, 1, "shards above the warning")
    end
    -- The font pass that follows every login, and a new global font, keep the warning. No shard changes meanwhile.
    local updateFonts = warlock.core.Require("MSUF_UpdateAllFonts", "low shard warning test")
    local function Warned(label) CheckCountColor(bar, 1, 0.1, 0.1, 1, label) end
    SetFragments(10)
    updateFonts()
    Warned("Destruction, one shard after a font pass")
    -- Affliction has no warning, Demonology warns below three shards: a change between them keeps the bar and the count.
    local function ChangeSpec(value)
        spec = value
        warlock.world:FireEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    end
    spec = 1
    warlock.core.Require("MSUF_ClassPower_Refresh", "low shard warning test")()
    CheckCountColor(bar, 0.2, 0.7, 0.5, 1, "Affliction with one shard")
    ChangeSpec(2)
    Warned("Demonology with the shard brought along from Affliction")
    updateFonts()
    Warned("Demonology, one shard after a font pass")
    ChangeSpec(1)
    CheckCountColor(bar, 0.2, 0.7, 0.5, 1, "Affliction with the shard brought along from Demonology")
end
print("PASS Destruction shards hide only at zero and at the maximum, and low shards warn in red")

-- A form change in combat: a resource mark and its threshold colour leave with the resource they belong to and come back
-- with it. The class resource row is gone in Bear Form, or shows Ironfur; Alternative Mana is gone without a form.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local CAT, BEAR = 1, 5
    local form, inCombat = CAT, false
    local druid = Harness.New(root, flavor, { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.C_SpecializationInfo.GetSpecialization = function() return 3 end
        e.GetShapeshiftFormID = function() return form end
        e.UnitAffectingCombat = function() return inCombat end
        e.UnitPowerType = function()
            if form == CAT then return 3, "ENERGY" elseif form == BEAR then return 1, "RAGE" end
            return 0, "MANA"
        end
        e.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
        e.UnitPower = function(_, kind) return kind == 4 and 4 or 90 end
        e.UnitPowerPercent = function(_, kind, _, curve) return (kind == 4 and 0.8 or 0.9) * (curve and 100 or 1) end
        e.GetComboPoints = function() return 4 end
        local createColor = e.CreateColor
        e.CreateColor = function(...)
            local color = createColor(...)
            function color:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a end
            return color
        end
        e.C_SpellBook = { IsSpellKnown = function() return false end }
    end })
    local db = druid.UF.Config.GetDB().bars
    db.showClassPower, db.showAltMana = true, true
    local unit = druid.env.CreateFrame("Frame", nil, druid.env.UIParent)
    unit:SetSize(200, 30)
    druid.UF.frames.player = unit
    local rebuild = druid.core.Require("MSUF_ClassPower_Refresh", "form change mark test")
    -- A mark's own colour finds it on screen, whatever it is parented to.
    local function Mark(color)
        for _, frame in ipairs(druid.widgets.frames) do
            for _, region in ipairs({ frame:GetRegions() }) do
                local painted = region.colorTexture
                if painted and painted[1] == color[1] and painted[2] == color[2] and painted[3] == color[3] then
                    local owner = region
                    while owner and owner:IsShown() do owner = owner:GetParent() end
                    if not owner then return region end
                end
            end
        end
    end
    local function Colored(target, color)
        for _, frame in ipairs(druid.widgets.frames) do
            if frame:GetObjectType() == "StatusBar" and frame:IsShown() then
                local r, g, b = frame:GetStatusBarColor()
                local top = frame:GetParent()
                while top and top ~= target do top = top:GetParent() end
                if top and r == color[1] and g == color[2] and b == color[3] then return true end
            end
        end
        return false
    end
    local function Shift(value)
        form = value
        druid.world:FireEvent("UPDATE_SHAPESHIFT_FORM")
        druid.world:FireEvent("UNIT_DISPLAYPOWER", "player")
        -- The client runs timers when they are due: the helpers' next frame comes before the delayed class resource rebuild.
        local timers = druid.widgets.timers
        for index, timer in ipairs(timers) do timer.order = index end
        table.sort(timers, function(a, b)
            if a.delay ~= b.delay then return a.delay < b.delay end
            return a.order < b.order
        end)
        druid:RunDeferred()
    end
    local combo, mana = { 0.91, 0.12, 0.33 }, { 0.13, 0.92, 0.34 }
    db.resourceMarks = {
        { target = "CLASS", resource = "COMBO_POINTS", mode = "PERCENT", value = 80, mark = true, threshold = true,
            direction = "ABOVE", color = combo, width = 2 },
        { target = "ALTMANA", mode = "PERCENT", value = 50, mark = true, color = mana, width = 2 },
    }
    for _, case in ipairs({ { "helpers independent of the Player frame", independent = true, forms = { BEAR, 0 } },
        flavor == "Mainline" and { "Ironfur tracker", ironfur = true, forms = { BEAR } } or nil }) do
        db.resourceExtraIndependentVisibility, db.showGuardianIronfur = case.independent == true, case.ironfur == true
        form = CAT
        rebuild()
        druid:RunDeferred()
        local label = flavor .. ", " .. case[1] .. ": "
        assert(Mark(combo) and Mark(mana) and Colored(unit, combo), label .. "Cat Form shows no marks or no threshold colour")
        inCombat = true
        druid:EnterCombat()
        for _, other in ipairs(case.forms) do
            Shift(other)
            assert(not Mark(combo), label .. "the combo point mark stays on screen without combo points in combat")
            assert(not Colored(unit, combo), label .. "another resource is painted in the combo point threshold colour in combat")
            assert((Mark(mana) ~= nil) == (other == BEAR), label .. "the Alternative Mana mark does not follow its bar in combat")
            Shift(CAT)
            assert(Mark(combo) and Mark(mana) and Colored(unit, combo),
                label .. "the marks or the threshold colour do not come back with Cat Form in combat")
        end
        inCombat = false
        druid:LeaveCombat()
        druid:RunDeferred()
    end
    assert(#druid.eventErrors == 0, druid.eventErrors[1])
end
print("PASS resource marks follow their resource through form changes in combat")

-- Health and power share a frame but invalidate different visibility rules.
do
    local path = root .. "/MidnightSimpleUnitFrames/ClassPower/MSUF_CP_Visibility.lua"
    local function noop() end
    local events, secret = {}, Secrets.New("number")
    local function region()
        return {
            GetParent = function(self) return self.parent end,
            SetParent = function(self, owner) self.parent = owner end,
            SetAlpha = function(self, alpha) self.alpha, self.writes = alpha, (self.writes or 0) + 1 end,
        }
    end
    function events:SetScript(_, fn) self.deliver = fn end
    events.UnregisterAllEvents, events.RegisterEvent, events.RegisterUnitEvent = noop, noop, noop
    local env = {
        issecretvalue = Secrets.IsSecret, CreateFrame = function() return events end,
        UnitPowerType = function() return 3 end, UnitPower = function() return secret end,
        UnitPowerMax = function() return 40 end, UnitHealth = function() return secret end,
        UnitHealthMax = function() return 30 end, pairs = pairs, type = type,
    }
    local core = { Client = {}, Require = function() return noop end }
    setfenv(assert(loadfile(path)), env)("", core)
    local visibility = core.ResourceVisibility
    local options = { resHideWhenEmpty = true }
    local hp, power, mana, extra, host = region(), region(), region(), region(), region()
    local watch = Secrets.Watch(path, { strict = true })
    visibility.Bind(hp, host, options, "res", "health")
    visibility.Bind(power, host, options, "res", "power")
    visibility.Bind(mana, host, options, "res", "mana")
    visibility.Bind(extra, host, options, "res", "extra")
    events:deliver("UNIT_HEALTH", "player")
    assert(hp.writes == 2 and power.writes == 1 and extra.writes == 1)
    events:deliver("UNIT_POWER_FREQUENT", "player", secret)
    assert(hp.writes == 2 and power.writes == 2 and mana.writes == 2)
    events:deliver("UNIT_DISPLAYPOWER", secret)
    events:deliver("UNIT_MAXHEALTH", "target")
    assert(hp.writes == 2 and mana.writes == 2 and extra.writes == 1)
    local violations = watch()
    assert(#violations == 0, table.concat(violations, "\n"))
    visibility.Unbind(mana)
    events:deliver("UNIT_POWER_UPDATE", "player")
    assert(mana.writes == 3 and power.writes == 3 and hp.writes == 2)

    -- On capability clients only the color returned by the matching helper may reach SetAlpha.
    local healthColor, powerColor = Secrets.New("number"), Secrets.New("number")
    local curve = { SetType = noop, AddPoint = noop }
    env.Enum = { LuaCurveType = { Step = 1 } }
    env.C_CurveUtil = { CreateCurve = function() return curve end }
    env.UnitHealthPercent, env.UnitPowerPercent = env.UnitHealth, env.UnitPower
    function core.Client.HealthAlpha(unit, predicted, ramp)
        assert(unit == "player" and predicted == false and ramp == curve)
        return healthColor
    end
    function core.Client.PowerAlpha(unit, kind, unmodified, ramp)
        assert(unit == "player" and kind == 3 and unmodified == true and ramp == curve)
        return powerColor
    end
    setfenv(assert(loadfile(path)), env)("", core)
    local stop = Secrets.Watch(path, { strict = true })
    core.ResourceVisibility.Bind(hp, host, options, "res", "health")
    core.ResourceVisibility.Bind(power, host, options, "res", "power")
    local errors = stop()
    assert(#errors == 0, table.concat(errors, "\n"))
    assert(rawequal(hp.alpha, healthColor) and rawequal(power.alpha, powerColor), "unconverted resource opacity")
end

-- Leaving Edit Mode takes the shown Ironfur bar back to its visibility rules at once, not at the next fight.
do
    local bear = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local env = h.env
        env.MAX_BOSS_FRAMES = 5
        env.UnitHasVehicleUI = function() return false end
        env.UnitClass = function() return "Druid", "DRUID", 11 end
        env.C_SpecializationInfo.GetSpecialization = function() return 3 end -- Guardian
        env.UnitPowerType = function() return 1, "RAGE" end
        env.UnitAffectingCombat = function() return false end
        env.GetCursorPosition = function() return 300, 400 end
        env.C_SpellBook = { IsSpellKnown = function() return false end }
    end })
    local settings = bear.UF.Config.GetDB().bars
    settings.showGuardianIronfur, settings.showClassPower = true, true
    assert(bear.UF.Factory.SpawnAll())
    bear:RunDeferred()
    local refresh = bear.core.Require("MSUF_ClassPower_Refresh", "Ironfur visibility test")
    local setEditMode = bear.core.PublicGlobals.MSUF_SetMSUFEditModeDirect
    refresh()
    assert(bear.core.CPBuilders.ClassPowerType() == "IRONFUR", "fixture must select Ironfur")
    local ironfur
    for _, frame in ipairs(bear.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then ironfur = frame break end
    end
    local power = assert(bear.UF.frames.player.targetPowerBar)
    for _, case in ipairs({
        { why = "Hide when empty", empty = true, alpha = 0 },
        { why = "Hide out of combat", ooc = true, alpha = 0 },
        { why = "Hide out of combat with Player Power", ooc = true, sync = true, alpha = 0 },
        { why = "no rule", alpha = 1 },
        { why = "Hide when full", full = true, alpha = 1 },
        { why = "Hide when empty with a running stack", empty = true, stack = true, alpha = 1 },
        { why = "Hide when full with a running stack", full = true, stack = true, alpha = 1 },
        { why = "Hide when full or empty with a running stack", full = true, empty = true, stack = true, alpha = 1 },
    }) do
        settings.classPowerHideWhenEmpty, settings.classPowerHideOOC = case.empty == true, case.ooc == true
        settings.classPowerSyncPlayerPowerOOC, settings.classPowerHideWhenFull = case.sync == true, case.full == true
        refresh()
        if case.stack then bear.world:FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 192081) end
        -- A running stack animates every frame, so its world never comes to rest: timers only.
        local Settle = case.stack and bear.RunTimers or bear.RunDeferred
        local powerAlpha = case.sync and 0 or 1
        assert(ironfur:GetAlpha() == case.alpha and power:GetAlpha() == powerAlpha, case.why .. ": wrong before Edit Mode")
        setEditMode(true, "player")
        Settle(bear)
        assert(ironfur:GetAlpha() == 1 and power:GetAlpha() == 1, case.why .. ": Edit Mode must show Ironfur and Player Power")
        setEditMode(false)
        for _, moment in ipairs({ "leaving", "after the deferred work of leaving" }) do
            assert(ironfur:GetAlpha() == case.alpha and power:GetAlpha() == powerAlpha,
                ("%s: %s Edit Mode shows Ironfur at %s and Player Power at %s"):format(
                    case.why, moment, tostring(ironfur:GetAlpha()), tostring(power:GetAlpha())))
            Settle(bear)
        end
    end
    assert(#bear.eventErrors == 0, bear.eventErrors[1])
end
print("PASS Ironfur visibility after Edit Mode")

-- Arcane window: RefreshHaste must invalidate the cached signature so re-enabling
-- at the original haste rebuilds the formatter divisor and last-GCD warning.
do
    local function noop() end
    local haste, spec, sealed, buttons, frames, timers = 0, 1, false, {}, {}, {}
    local ruleWrites, curveWrites, combat = 0, 0, false
    local function Widget()
        local w = { events = {} }
        local mt = { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return noop end end }
        function w:SetScript(k, f) rawset(self, k, f) end
        function w:RegisterEvent(e) self.events[e] = true end
        function w:RegisterUnitEvent(e) self.events[e] = true end
        function w:UnregisterEvent(e) self.events[e] = nil end
        function w:UnregisterAllEvents() self.events = {} end
        function w:CreateFontString() return Widget() end
        function w:CreateTexture() return Widget() end
        function w:GetStatusBarTexture() return Widget() end
        function w:SetDurationText(_, options) self.options = options end
        function w:GetFrameLevel() return 1 end
        function w:CanBeAccessedInContext() return not sealed end
        return setmetatable(w, mt)
    end
    local env = setmetatable({
        CreateFrame = function() local f = Widget() frames[#frames + 1] = f return f end,
        UnitSpellHaste = function() return haste end,
        InCombatLockdown = function() return combat end,
        C_Spell = { DoesSpellExist = function() return true end },
        Enum = {
            NumericRuleFormatRounding = { Up = 1, Nearest = 2, Down = 3 },
            StatusBarTimerDirection = { RemainingTime = 1 },
            StatusBarInterpolation = { Immediate = 0 },
            LuaCurveType = { Step = 1 },
            DurationTextBindingProperty = { RemainingDuration = 1 },
        },
        C_StringUtil = { CreateNumericRuleFormatter = function()
            return { SetBreakpoints = function(s, b) s.rules, ruleWrites = b, ruleWrites + 1 end }
        end },
        C_CurveUtil = { CreateColorCurve = function()
            return { points = {}, ClearPoints = function(s) s.points, curveWrites = {}, curveWrites + 1 end, SetType = noop,
                AddPoint = function(s, x, color)
                    if #s.points == 0 then s.firstColor = color end
                    s.points[#s.points + 1] = x
                end }
        end },
        CreateColor = function()
            return { SetRGBA = function(s, r, g, b) s.r, s.g, s.b = r, g, b end }
        end,
        C_Timer = { After = function(_, f) timers[#timers + 1] = f end },
        STANDARD_TEXT_FONT = "font",
    }, { __index = _G })
    local ns = { Client = { IsRetail = true },
        Require = function(k) return k == "MSUF_PixelLayoutRegion" and function(v) return v end or function() return "font" end end }
    for _, name in ipairs({ "MSUF_CP_ExtraAuras.lua", "MSUF_CP_ResourceExtras.lua" }) do
        local chunk = assert(loadfile(root .. "/MidnightSimpleUnitFrames/ClassPower/" .. name))
        setfenv(chunk, env)
        chunk("MSUF", ns)
    end
    local sensors = { CreateClassPowerAuraSensor = function(_, id, _, init)
        local button = Widget() buttons[id] = button init(button) return button
    end }
    local bars = { showArcaneWindow = true, arcaneWindowText = "gcds", arcaneWindowWarnLastGCD = true }
    local extras = ns.CPBuilders.ResourceExtras({ PLAYER_CLASS = "MAGE", GetSpec = function() return spec end,
        GetPlayerFrame = function() return Widget() end, SensorAPI = function() return sensors end,
        NotSecret = function() return true end, Texture = function() return "tex" end, db = { bars = bars } })
    local coord = frames[1]
    local function FireHaste()
        if coord.events.UNIT_SPELL_HASTE then coord:OnEvent("UNIT_SPELL_HASTE", "player") end
        local pending = timers timers = {}
        for _, f in ipairs(pending) do f() end
    end
    local function CheckGCD(want, label)
        for id, button in pairs(buttons) do
            local o = button.options
            local div = o.textFormatter.rules[1].components[1].div
            local warn = o.textColor.curve.points[#o.textColor.curve.points]
            assert(div == want and warn == want,
                ("%s (%s): divisor=%.2f warn=%.2f expected %.2f"):format(label, id, div, warn, want))
        end
    end
    extras.Refresh()
    CheckGCD(1.50, "arcane initial")
    haste = 30 FireHaste()
    CheckGCD(1.15, "arcane 30% haste")
    bars.showArcaneWindow = false extras.Refresh()
    haste = 0 FireHaste()
    bars.showArcaneWindow = true extras.Refresh()
    CheckGCD(1.50, "arcane re-enable at 0% haste")
    -- Same round-trip through a spec switch instead of toggling the option.
    haste = 20 FireHaste()
    CheckGCD(1.25, "arcane 20% haste")
    haste = 26 FireHaste()
    CheckGCD(1.19, "arcane 26% haste")
    spec = 2 extras.Refresh()
    haste = 20 FireHaste()
    spec = 1 extras.Refresh()
    CheckGCD(1.25, "arcane spec return at 20% haste")
    local function CheckHaste(value, formats, curves, divisor, warning)
        ruleWrites, curveWrites, haste = 0, 0, value
        FireHaste()
        assert(ruleWrites == formats and curveWrites == curves,
            ("unexpected haste work: %d format writes, %d curve writes"):format(ruleWrites, curveWrites))
        for _, button in pairs(buttons) do
            local options = button.options
            local rule = options.textFormatter.rules[1]
            local points = options.textColor.curve.points
            if divisor then
                assert(rule.components[1].div == divisor, "stale GCD count")
            else
                assert(rule.format == "%.1f" and not rule.components, "stale seconds format")
            end
            assert(points[#points] == warning, "stale warning threshold")
        end
    end
    bars.arcaneWindowText = "seconds"
    extras.Refresh()
    CheckHaste(30, 0, 2, nil, 1.15)
    CheckHaste(30.01, 0, 0, nil, 1.15)
    bars.arcaneWindowText, bars.arcaneWindowWarnLastGCD, bars.arcaneWindowWarnSeconds = "gcds", false, 4
    extras.Refresh()
    CheckHaste(20, 2, 0, 1.25, 4)
    -- While sealed, new settings can reach an existing binding through the next haste event.
    sealed, combat = true, true
    bars.arcaneWindowText, bars.arcaneWindowWarnLastGCD = "seconds", true
    extras.Refresh()
    CheckHaste(30, 2, 2, nil, 1.15)
    bars.arcaneWindowTextFrom = 5
    extras.Refresh()
    CheckHaste(20, 2, 2, nil, 1.25)
    for _, button in pairs(buttons) do
        local rules = button.options.textFormatter.rules
        assert(#rules == 2 and rules[2].threshold == 5 and rules[2].format == " ", "stale seconds cutoff")
    end
    CheckHaste(30, 0, 2, nil, 1.15)
    bars.arcaneWindowText, bars.arcaneWindowWarnLastGCD = "gcds", false
    extras.Refresh()
    CheckHaste(20, 2, 2, 1.25, 4)
    bars.arcaneWindowWarnColor = { 0.1, 0.2, 0.3 }
    extras.Refresh()
    CheckHaste(30, 2, 2, 1.15, 4)
    for _, button in pairs(buttons) do
        local color = button.options.textColor.curve.firstColor
        assert(color.r == 0.1 and color.g == 0.2 and color.b == 0.3, "stale warning color")
    end
    CheckHaste(20, 2, 0, 1.25, 4)
    sealed, combat, bars.arcaneWindowWarnLastGCD = false, false, true
    extras.Refresh()
    CheckGCD(1.25, "arcane restored")
    -- A sealed button takes no new style, but its text and warning still follow the next haste event.
    bars.showArcaneWindow = false extras.Refresh()
    haste, sealed = 50, true
    bars.showArcaneWindow = true extras.Refresh()
    FireHaste()
    CheckGCD(1.00, "arcane haste event after switching the window on with sealed aura buttons")
end
print("PASS Arcane window rebuilds formatter and warning after haste round trip")

-- Guardian Druid Ironfur: talent changes in Bear Form must refresh cached duration talents.
do
    local now, known, groups = 100, {}, {}
    local druid = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local origAnim = h.widgets.Methods.CreateAnimationGroup
        h.widgets.Methods.CreateAnimationGroup = function(self, ...)
            local g = origAnim(self, ...)
            groups[#groups + 1] = g
            return g
        end
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.GetTime = function() return now end
        e.UnitClass = function() return "Druid", "DRUID", 11 end
        e.C_SpecializationInfo.GetSpecialization = function() return 3 end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() return 1, "RAGE" end
        e.UnitPowerMax = function() return 100 end
        e.UnitPower = function() return 40 end
        e.C_SpellBook = { IsSpellKnown = function(id) return known[id] == true end }
        e.IsSpellKnown = function(id) return known[id] == true end
    end })
    local bars = druid.UF.Config.GetDB().bars
    bars.showClassPower, bars.showGuardianIronfur = true, true
    local unit = druid.env.CreateFrame("Frame", nil, druid.env.UIParent)
    unit:SetSize(200, 30)
    druid.UF.frames.player = unit
    druid.core.Require("MSUF_ClassPower_Refresh", "ironfur talent test")()
    local container
    for _, frame in ipairs(druid.widgets.frames) do
        if frame:GetName() == "MSUF_ClassPowerContainer" then container = frame break end
    end
    local function FindStatusBar(parent)
        for _, child in ipairs(parent and parent.children or {}) do
            if child:GetObjectType() == "StatusBar" and child:IsShown() then return child end
            local nested = FindStatusBar(child)
            if nested then return nested end
        end
    end
    local pip = assert(FindStatusBar(container), "ironfur pip missing")
    local function SetTime(t)
        now = t
        for _, group in ipairs(groups) do
            if group:IsPlaying() then
                local onLoop = group:GetScript("OnLoop")
                if onLoop then onLoop(group) end
            end
        end
    end
    local function Cast(guid, spellID)
        druid.world:FireEvent("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spellID)
    end
    local function TalentEvent()
        druid.world:FireEvent("TRAIT_CONFIG_UPDATED")
        druid.widgets:RunTimers()
    end
    -- Learn Ursoc's Endurance (393611) in Bear Form: Ironfur lasts 9s instead of 7s.
    known[393611] = true
    TalentEvent()
    now = 100 Cast("c1", 192081)
    SetTime(107.5)
    assert(math.abs(pip:GetValue() - 1 / 6) < 0.01,
        "Ursoc's Endurance ignored after TRAIT_CONFIG_UPDATED: value=" .. tostring(pip:GetValue()))
    -- Drop Ursoc's Endurance: next cast reverts to 7s.
    known[393611] = false
    TalentEvent()
    SetTime(120) Cast("c2", 192081)
    SetTime(127.5)
    assert(pip:GetValue() == 0, "dropping Ursoc's Endurance kept 9s duration: value=" .. tostring(pip:GetValue()))
    -- Learn Guardian of Elune (155578): Mangle extends next Ironfur by 3s (10s total).
    known[155578] = true
    TalentEvent()
    SetTime(140) Cast("m1", 33917) Cast("c3", 192081)
    SetTime(148)
    assert(math.abs(pip:GetValue() - 0.2) < 0.01,
        "Guardian of Elune ignored after TRAIT_CONFIG_UPDATED: value=" .. tostring(pip:GetValue()))
    -- Dropping and relearning Guardian of Elune clears an unconsumed Mangle bonus.
    SetTime(160) Cast("m2", 33917)
    known[155578] = false TalentEvent()
    known[155578] = true TalentEvent()
    Cast("c4", 192081)
    SetTime(168)
    assert(pip:GetValue() == 0, "stale Mangle bonus survived dropping Guardian of Elune: value=" .. tostring(pip:GetValue()))
end
print("PASS Guardian Ironfur refreshes duration talents on TRAIT_CONFIG_UPDATED")

-- Native aura counts (Fury Whirlwind / Arms Sweeping Strikes) follow Resource Text colour, alpha and shadow.
do
    local spec = 2
    local boundText, bindCount = nil, 0
    local warrior = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Warrior", "WARRIOR", 1 end
        e.C_SpecializationInfo.GetSpecialization = function() return spec end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() return 1, "RAGE" end
        e.UnitPowerMax = function() return 100 end
        e.UnitPower = function() return 50 end
        e.C_Secrets = { ShouldAurasBeSecret = function() return false end }
        e.C_Spell = { GetSpellMaxCumulativeAuraApplications = function() return 18 end }
        e.Enum.NumericRuleFormatRounding = { Up = 1, Nearest = 2, Down = 3 }
        e.Enum.StatusBarInterpolation = { Immediate = 0 }
        e.C_StringUtil = { CreateNumericRuleFormatter = function()
            return { SetBreakpoints = function() end }
        end }
    end })
    local A3 = warrior.core.Require("MSUF_Auras3", "native aura text style test")
    local origSensor = A3.CreateClassPowerAuraSensor
    A3.CreateClassPowerAuraSensor = function(proxy, _, _, onInit)
        local button = warrior.env.CreateFrame("Frame", nil, proxy)
        function button:CanBeAccessedInContext() return true end
        function button:SetApplicationBar() end
        function button:SetApplicationCount(fs)
            boundText = fs
            bindCount = bindCount + 1
        end
        function button:ClearApplicationCount() end
        onInit(button)
        return { SetEnabled = function() end }
    end
    local db = warrior.UF.Config.GetDB()
    local bars, general = db.bars, db.general
    bars.showClassPower, bars.classPowerShowText, bars.showSweepingStrikes = true, true, true
    general.useCustomFontColor = true
    general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB = 0.9, 0.7, 0.2
    general.fontTextAlpha = 0.8
    general.textBackdrop = true
    general.classPowerColorOverrides = { RESOURCE_TEXT = { 0.16, 0.33, 0.79 } }
    local unit = warrior.env.CreateFrame("Frame", nil, warrior.env.UIParent)
    unit:SetSize(200, 30)
    warrior.UF.frames.player = unit
    local function CheckStyle(r, g, b, a, hasShadow, label)
        assert(boundText, label .. ": no native count FontString bound")
        local c = boundText.textColor or {}
        local cr, cg, cb, ca = c[1], c[2], c[3], c[4]
        assert(cr == r and cg == g and cb == b and ca == a,
            ("%s: wrong colour (%.2f,%.2f,%.2f,%.2f) expected (%.2f,%.2f,%.2f,%.2f)"):format(
                label, cr or -1, cg or -1, cb or -1, ca or -1, r, g, b, a))
        local sx = boundText.shadowOffset and boundText.shadowOffset[1] or 0
        assert((sx ~= 0) == hasShadow, label .. ": wrong shadow state")
    end
    -- Both Fury (spec 2, Whirlwind) and Arms (spec 1, Sweeping Strikes).
    for _, case in ipairs({ { 2, "Fury Whirlwind" }, { 1, "Arms Sweeping Strikes" } }) do
        spec = case[1]
        warrior.core.Require("MSUF_ClassPower_Refresh", "native aura refresh")()
        CheckStyle(0.16, 0.33, 0.79, 0.8, true, case[2] .. " override")
    end
    -- Repeated unchanged refresh does not re-bind the native count.
    local beforeBinds = bindCount
    warrior.core.Require("MSUF_ClassPower_Apply", "native aura unchanged")({ colors = true })
    assert(bindCount == beforeBinds, "unchanged native aura style re-bound count")
    -- Clearing RESOURCE_TEXT falls back to global font colour; disabling shadow clears shadow offset.
    general.classPowerColorOverrides.RESOURCE_TEXT = nil
    general.textBackdrop = false
    warrior.core.Require("MSUF_ClassPower_Apply", "native aura global fallback")({ colors = true })
    CheckStyle(0.9, 0.7, 0.2, 0.8, false, "Arms global font colour and shadow off")
    A3.CreateClassPowerAuraSensor = origSensor
end
print("PASS native aura counts follow Resource Text colour, alpha and shadow")

-- The count of a native aura bar uses the Class Resource text layer, on the Player and on the Target copy, and a background
-- colour reaches the painted bar without a layout pass.
do
    local spec, slots, sealed = 2, {}, false
    local warrior = Harness.New(root, "Mainline", { beforeBoot = function(h)
        InstallClientLevels(h.widgets)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Warrior", "WARRIOR", 1 end
        e.C_SpecializationInfo.GetSpecialization = function() return spec end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() return 1, "RAGE" end
        e.UnitPowerMax = function() return 100 end
        e.UnitPower = function() return 50 end
        e.C_Secrets = { ShouldAurasBeSecret = function() return false end }
        e.C_Spell = { GetSpellMaxCumulativeAuraApplications = function() return 18 end }
        e.Enum.NumericRuleFormatRounding = { Up = 1, Nearest = 2, Down = 3 }
        e.Enum.StatusBarInterpolation = { Immediate = 0 }
        e.C_StringUtil = { CreateNumericRuleFormatter = function() return { SetBreakpoints = function() end } end }
    end })
    warrior.core.Require("MSUF_Auras3", "native aura level test").CreateClassPowerAuraSensor = function(proxy, id, _, onInit)
        local button = warrior.env.CreateFrame("Frame", nil, proxy)
        local slot = { container = proxy:GetParent() }
        slots[id] = slot
        function button:CanBeAccessedInContext() return not sealed end
        function button:SetApplicationBar(bar) slot.bar = bar end
        function button:SetApplicationCount(text) slot.text = text end
        function button:ClearApplicationCount() end
        onInit(button)
        return { SetEnabled = function() end }
    end
    local db = warrior.UF.Config.GetDB()
    local bars = db.bars
    bars.showClassPower, bars.classPowerShowText, bars.showSweepingStrikes, bars.showTargetClassPower = true, true, true, true
    bars.classPowerBgAlpha = .4
    db.general.classPowerBgColorOverrides = { WHIRLWIND = { 0, 0, 1 }, SWEEPING_STRIKES = { 0, 0, 1 } }
    for _, unit in ipairs({ "player", "target" }) do
        warrior.UF.frames[unit] = warrior.env.CreateFrame("Frame", nil, warrior.env.UIParent)
        warrior.UF.frames[unit]:SetSize(200, 30)
    end
    local refresh = warrior.core.Require("MSUF_ClassPower_Refresh", "native aura level test")
    local apply = warrior.core.Require("MSUF_ClassPower_Apply", "native aura level test")
    local layers = warrior.UF.Layers
    local function Backgrounds(frame, r, g, b)
        local count = 0
        for _, region in ipairs(frame.regions) do
            if region:GetObjectType() == "Texture" then
                local cr, cg, cb, ca = region:GetVertexColor()
                if cr == r and cg == g and cb == b and ca == .4 then count = count + 1 end
            end
        end
        for _, child in ipairs(frame.children or {}) do count = count + Backgrounds(child, r, g, b) end
        return count
    end
    for _, case in ipairs({ { 2, "WHIRLWIND" }, { 1, "SWEEPING_STRIKES" } }) do
        spec = case[1]
        for _, layer in ipairs({ 5, 20 }) do
            bars.classPowerTextLayer = layer
            refresh()
            for _, output in ipairs({ "", "_target" }) do
                local id = "msuf_cp_" .. case[2] .. output
                local level = assert(slots[id] and slots[id].text, id .. " has no count"):GetParent():GetFrameLevel()
                assert(level == layers.TextLevel(slots[id].container, layer, 5),
                    ("%s: text layer %d gives the count frame level %d"):format(id, layer, level))
            end
        end
        for _, offset in ipairs({ 15, 0, 5 }) do
            bars.classPowerFrameLevelOffset = offset
            sealed = offset == 0
            refresh()
            if sealed then
                sealed = false
                warrior.world:FireEvent("PLAYER_REGEN_ENABLED")
            end
            for _, output in ipairs({ "", "_target" }) do
                local id = "msuf_cp_" .. case[2] .. output
                local slot = slots[id]
                assert(slot.text:GetParent():GetFrameLevel() == layers.TextLevel(slot.container, 20, 5),
                    id .. ": native count followed bar layer " .. offset)
            end
        end
        bars.classPowerTextLayer = nil
        local wanted = {}
        for _, output in ipairs({ "", "_target" }) do
            wanted[output] = Backgrounds(slots["msuf_cp_" .. case[2] .. output].container, 0, 0, 1)
            assert(wanted[output] >= 2, case[2] .. output .. ": the fixture paints no bar background")
        end
        db.general.classPowerBgColorOverrides[case[2]] = { 1, 0, 0 }
        warrior:EnterCombat()
        apply({ colors = true, playerHP = true })
        warrior:LeaveCombat()
        for output, count in pairs(wanted) do
            assert(Backgrounds(slots["msuf_cp_" .. case[2] .. output].container, 1, 0, 0) == count,
                case[2] .. output .. ": the background kept its old colour")
        end
    end
    assert(#warrior.eventErrors == 0, warrior.eventErrors[1])
end
print("PASS native aura text layer and background colour")

-- A detached Power bar moves its descendants even when the text setting stays unchanged.
do
    local h = Harness.New(root, "Mainline", { beforeBoot = function(harness)
        InstallClientLevels(harness.widgets)
        MenuWorld.InstallNativeUnitInputs(harness.world)
        harness.env.C_Secrets = { ShouldAurasBeSecret = function() return false end }
    end })
    local builders = h.core.Require("MSUF_CP_CONST", "detached power layer test").BuilderRegistry("MSUF_CP_CORE_BUILDERS")
    local player = h.env.CreateFrame("Frame", nil, h.env.UIParent)
    local host = h.env.CreateFrame("StatusBar", nil, player)
    host:SetFrameLevel(h.UF.Layers.FrameElementLevel(player, 6, 6, 0))
    local CP = { ebonHost = host }
    h.env.MSUF_DB.player.powerTextLayer = 0
    local getLevel = h.core.ClassPowerConfig.CreatePowerTextLevel(CP)
    local allowed = false
    local ebon = builders.EBON_MIGHT({
        CP = CP,
        EBON = { SPELL_ID = 395296 },
        _cpDB = { bars = {}, general = {} },
        CreateFrame = function(...)
            local widget = h.env.CreateFrame(...)
            function widget:CanBeAccessedInContext() return allowed end
            return widget
        end,
        GetHost = function() return host end,
        GetStyle = function()
            return {
                texture = "Interface\\Buttons\\WHITE8x8", orientation = "HORIZONTAL", reverse = false,
                barR = 1, barG = 1, barB = 1, barA = 1,
                fontPath = "Fonts\\FRIZQT__.TTF", fontSize = 14, fontFlags = "OUTLINE",
                textR = 1, textG = 1, textB = 1, textA = 1,
                shadowR = 0, shadowG = 0, shadowB = 0, shadowA = 1, shadowX = 1, shadowY = -1,
                textOffsetX = 0, textOffsetY = 0, textLevel = getLevel(),
            }
        end,
        GetTextLevel = getLevel,
        CreateSensor = function(parent, id, _, initializeFrame)
            local sensor = h.env.CreateFrame("Frame", nil, parent)
            local button = h.env.CreateFrame("Frame", nil, sensor)
            button.SetDurationBar = function() end
            button.SetDurationText = function() end
            button.GetDurationTextBinding = function() return nil end
            button.CanBeAccessedInContext = function() return true end
            initializeFrame(button)
            return sensor
        end,
    })
    ebon.SetActive(true)
    local textOwner = CP.ebonTextFrame
    assert(textOwner:GetFrameLevel() == host:GetFrameLevel() + 1 and not CP.ebonTextLayerRetryPending,
        "Ebon Might lost the initial text layer before the slot became accessible")
    local fill = CP.ebonNativeBar
    assert(textOwner:GetFrameLevel() > fill:GetFrameLevel(), "Ebon Might timer is under the opaque fill at layer zero")
    allowed = true
    h.env.MSUF_DB.player.powerTextLayer = 5
    for _, layer in ipairs({ 15, 0, 6 }) do
        host:SetFrameLevel(h.UF.Layers.FrameElementLevel(player, layer, 6, 0))
        allowed = layer ~= 0
        local inherited = textOwner:GetFrameLevel()
        ebon.SetActive(true)
        if not allowed then
            assert(CP.ebonTextLayerRetryPending and textOwner:GetFrameLevel() == inherited, "sealed text was moved or forgotten")
            allowed = true
            assert(ebon.ApplyTextStyle())
        end
        assert(textOwner:GetFrameLevel() == host:GetFrameLevel() + 6 and not CP.ebonTextLayerRetryPending,
            "Ebon Might lost the text offset from the power bar")
        assert(textOwner:GetFrameLevel() > fill:GetFrameLevel(), "Ebon Might fill covered the timer")
    end
    h.env.MSUF_DB.player.powerTextLayer = 0
    ebon.SetActive(true)
    assert(textOwner:GetFrameLevel() == host:GetFrameLevel() + 1 and textOwner:GetFrameLevel() > fill:GetFrameLevel(),
        "Ebon Might timer disappeared when the text layer was reset")
end

-- A /reload between two pulls of a running key: auras stay secret for the whole key, out of combat too. Blizzard runs the
-- addon's initializeFrame before it seals a slot button (Blizzard_AuraContainerFrameProviders.lua), so a slot can be
-- created and styled then; the sealed button takes no further call from an addon until auras are public again.
do
    local spec, secret, slots = 2, true, {}
    local warrior = Harness.New(root, "Mainline", { beforeBoot = function(h)
        MenuWorld.InstallNativeUnitInputs(h.world)
        local e = h.env
        e.MAX_BOSS_FRAMES = 5
        e.UnitClass = function() return "Warrior", "WARRIOR", 1 end
        e.C_SpecializationInfo.GetSpecialization = function() return spec end
        e.UnitHasVehicleUI = function() return false end
        e.UnitPowerType = function() return 1, "RAGE" end
        e.UnitPowerMax = function() return 100 end
        e.UnitPower = function() return 50 end
        e.C_Secrets = { ShouldAurasBeSecret = function() return secret end }
        e.C_Spell = { GetSpellMaxCumulativeAuraApplications = function() return 18 end,
            DoesSpellExist = function() return true end }
        e.Enum.NumericRuleFormatRounding = { Up = 1, Nearest = 2, Down = 3 }
        e.Enum.StatusBarInterpolation = { Immediate = 0 }
        e.Enum.StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 }
        e.C_StringUtil = { CreateNumericRuleFormatter = function() return { SetBreakpoints = function() end } end }
    end })
    local A3 = warrior.core.Require("MSUF_Auras3", "native aura reload test")
    A3.CreateClassPowerAuraSensor = function(host, id, _, initializeFrame)
        local slot = { host = host, button = warrior.env.CreateFrame("Frame", nil, host) }
        local function Bind(name)
            slot.button[name] = function(_, region)
                assert(not (slot.sealed and secret), id .. ": " .. name .. " on a sealed aura button")
                if region then slot.bound, slot.styled = region, (slot.styled or 0) + 1 end
            end
        end
        for _, name in ipairs({ "SetApplicationBar", "SetDurationBar" }) do Bind(name) end
        for _, name in ipairs({ "SetApplicationCount", "ClearApplicationCount", "SetDurationText" }) do
            slot.button[name] = function() end
        end
        function slot.button:CanBeAccessedInContext() return not (slot.sealed and secret) end
        initializeFrame(slot.button)
        slot.sealed = true
        slots[id] = slot
        return { SetEnabled = function(_, enabled) slot.enabled = enabled end }
    end
    local bars = warrior.UF.Config.GetDB().bars
    bars.showClassPower, bars.showSweepingStrikes, bars.showIgnorePain = true, true, true
    local unit = warrior.env.CreateFrame("Frame", nil, warrior.env.UIParent)
    unit:SetSize(200, 30)
    warrior.UF.frames.player = unit
    local classRefresh = warrior.core.Require("MSUF_ClassPower_Refresh", "native aura reload test")
    local function CheckSlot(id, wanted, label)
        local slot = slots[id]
        assert(slot and slot.bound, label .. ": the bar was never created and stays empty for the rest of the key")
        assert(slot.enabled == wanted and slot.host:IsShown() == wanted,
            label .. ": the bar is " .. (wanted and "hidden" or "still on screen"))
        return slot
    end
    for _, case in ipairs({ { 2, "msuf_cp_WHIRLWIND", "Fury Whirlwind" }, { 1, "msuf_cp_SWEEPING_STRIKES", "Arms Sweeping Strikes" },
        { 3, "msuf_cp_extra_PAIN", "Protection Ignore Pain" } }) do
        spec = case[1]
        classRefresh()
        CheckSlot(case[2], true, case[3] .. " after a /reload in a running key")
        warrior:EnterCombat()
        warrior:LeaveCombat()
        CheckSlot(case[2], true, case[3] .. " after the next pull of that key")
    end
    -- The sealed button keeps its look, but what MSUF draws around it follows the settings in the key.
    local pain = slots.msuf_cp_extra_PAIN
    local styled, oldTexture = pain.styled, bars.classPowerTexture
    bars.classPowerTexture, bars.resourceExtraWidth = "Solid", 140
    classRefresh()
    assert(pain.styled == styled and pain.host:GetWidth() == 140,
        "Ignore Pain: the bar must take its new width in a key and leave the sealed button alone")
    bars.showIgnorePain = false
    classRefresh()
    CheckSlot("msuf_cp_extra_PAIN", false, "Ignore Pain switched off in a running key")
    bars.showIgnorePain = true
    classRefresh()
    CheckSlot("msuf_cp_extra_PAIN", true, "Ignore Pain switched on again in a running key")
    secret = false
    classRefresh()
    assert(pain.styled == styled + 1, "Ignore Pain: the look chosen in the key was not applied once auras are public again")
    bars.classPowerTexture = oldTexture
    assert(#warrior.eventErrors == 0, warrior.eventErrors[1])
end
print("PASS native aura bars are created while auras are secret")
