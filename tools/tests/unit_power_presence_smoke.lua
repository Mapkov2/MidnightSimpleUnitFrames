-- The real unit-frame graph owns visibility, geometry and the compiled power routes.
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = dofile(root .. "/tools/tests/menu_core_world.lua")
local Rows = dofile(root .. "/tools/tests/menu_editor_unit_rows.lua")
local current, maximum, hasResource = 0, 100, false
local presenceReads, valueReads = 0, 0
local secret, displayType, displayToken = {}, 0, "MANA"
local function TestUnit(unit) return unit == "target" or unit == "targettarget" end
local mw = MenuWorld.Open(root, flavor, { clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    beforeCore = function(world)
    MenuWorld.InstallNativeUnitInputs(world)
    local env = world.env
    local powerType, power, maxPower = env.UnitPowerType, env.UnitPower, env.UnitPowerMax
    local issecretvalue = env.issecretvalue
    env.issecretvalue = function(value)
        return rawequal(value, secret) or (issecretvalue and issecretvalue(value)) or false
    end
    env.UnitExists = TestUnit
    env.UnitPowerType = function(unit)
        if TestUnit(unit) then return displayType, displayToken end
        return powerType(unit)
    end
    env.UnitHasPowerType = function(unit, resource)
        if not TestUnit(unit) then return false end
        assert(resource == displayType, "presence read used the wrong resource")
        presenceReads = presenceReads + 1
        return hasResource
    end
    env.UnitPower = function(unit, resource)
        if not TestUnit(unit) then return power(unit, resource) end
        valueReads = valueReads + 1
        return current
    end
    env.UnitPowerMax = function(unit, resource)
        if not TestUnit(unit) then return maxPower(unit, resource) end
        return maximum
    end
    env.UnitPowerPercent = nil
    if arg[3] then
        local load = world.LoadFile
        function world:LoadFile(path, addon, ns)
            if path:match("MSUF_UF_Elements_Power%.lua$") then path = arg[3] .. path:sub(#root + 1) end
            return load(self, path, addon, ns)
        end
    end
end })
local env, UF = mw.env, mw.core.UF
local target = env.MSUF_DB.target
target.enabled, target.showPowerBar, target.showPowerText = true, true, true
target.embedPowerBarIntoHealth, target.powerBarDetached, target.powerBarHeight = true, false, 5
target.powerBarBorderEnabled, target.powerBarBorderThickness = true, 1
target.powerTextLeft, target.powerTextCenter, target.powerTextRight = "NONE", "NONE", "CURRENT"

local frame = env.CreateFrame("Button", nil, env.UIParent)
frame:SetSize(160, 40)
-- A spawned unit frame carries its activate method (Factory_Spawn SpawnFrame); the factory calls it on apply.
frame.unit, frame.MSUFUnitKey, frame._msufActivate = "target", "target", function() end
UF.AttachFrame(frame, { scope = "single" })
UF.frames.target = frame
local function Apply()
    assert(UF.ApplySpec(frame, UF.Config.RefreshUnit("target"), "MSUF_POWER_LAYOUT"))
end
local function CheckVisibility(shown)
    assert(frame.targetPowerBar:IsShown() == shown, "power fill visibility")
    assert(frame.powerBarBG:IsShown() == shown, "power background visibility")
    assert(frame.MSUFPowerTextLayer:IsShown() == shown, "power text visibility")
end
local function Fire(event, unit, token)
    mw.world:FireEvent(event, unit, token)
end

Apply()
CheckVisibility(true)
assert(presenceReads == 0 and frame.hpBar._msufHealthPowerInset == 5, "default profile tested resources")
target.powerHideMissingResource = true
Apply()
CheckVisibility(false)
assert(frame.hpBar._msufHealthPowerInset == 0, "embedded row left a gap")
assert(frame.targetPowerBar.MSUFPowerBorderHost:GetAlpha() == 0, "power border still visible")
maximum, displayToken = secret, secret
Fire("UNIT_DISPLAYPOWER", "target")
CheckVisibility(false)
maximum, displayToken = 100, "MANA"
local beforePresence, beforeValue = presenceReads, valueReads
for _ = 1, 25 do Fire("UNIT_POWER_UPDATE", "target", "MANA") end
assert(presenceReads == beforePresence and valueReads == beforeValue, "hidden row read a power value")

hasResource = true
Fire("UNIT_MAXPOWER", "target", "MANA")
CheckVisibility(true)
assert(frame.hpBar._msufHealthPowerInset == 5, "embedded row did not rejoin health")
assert(frame.targetPowerBar:GetValue() == 0, "empty mana was not reseeded")
assert(frame.powerTextRight:GetText() == "0", "CURRENT-only text did not reseed on maximum change")
assert(frame.targetPowerBar.MSUFPowerBorderHost:GetAlpha() == 1, "power border did not return")
beforePresence, beforeValue = presenceReads, valueReads
for _ = 1, 25 do Fire("UNIT_POWER_UPDATE", "target", "MANA") end
assert(presenceReads == beforePresence and valueReads > beforeValue, "visible value route checked resource presence")

hasResource = false
mw.world.widgets:SetCombat(true)
Fire("UNIT_DISPLAYPOWER", "target", "MANA")
CheckVisibility(false)
assert(frame.hpBar._msufHealthPowerInset == 5, "geometry changed under combat lockdown")
mw.world.widgets:SetCombat(false)
Fire("PLAYER_REGEN_ENABLED")
assert(frame.hpBar._msufHealthPowerInset == 0, "deferred layout did not release the row")

local function SwitchTarget(present, powerType, token, value, expectedInset)
    hasResource, displayType, displayToken, current = present, powerType, token, value
    local before = presenceReads
    Fire("PLAYER_TARGET_CHANGED")
    CheckVisibility(present)
    local point, relative, relativePoint, _, inset = frame.hpBar:GetPoint(2)
    assert(point == "BOTTOMRIGHT" and relative == frame and relativePoint == "BOTTOMRIGHT" and inset == expectedInset,
        "target change did not set the actual health bar anchor")
    assert(presenceReads == before + 1, "target change checked resource presence more than once")
    if present then assert(frame.targetPowerBar:GetValue() == value, "target change displayed the previous target's power") end
end
SwitchTarget(true, 0, "MANA", 0, 5)
SwitchTarget(false, 0, "MANA", 0, 0)
SwitchTarget(true, 1, "RAGE", 27, 5)

-- A rounded frame draws the power border itself and hides the square one. The shape can go back to square while the target
-- has no resource: the next target with one has its square border again.
UF.frameList[#UF.frameList + 1] = frame
local function SetShape(shape)
    target.frameBarShape = shape
    mw.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
end
local function SquareBorderEdges()
    local host, shown = frame.targetPowerBar.MSUFPowerBorderHost, 0
    for _, edge in ipairs(frame.targetPowerBar.MSUFPowerBorderEdges) do
        if edge:IsShown() and host:IsShown() and host:GetAlpha() == 1 then shown = shown + 1 end
    end
    return shown
end
assert(SquareBorderEdges() == 4, "the square power border is not drawn to begin with")
SetShape("ROUNDED")
assert(SquareBorderEdges() == 0, "the square power border stayed under the rounded one")
SwitchTarget(false, 0, "MANA", 0, 0)
SetShape("SQUARE")
assert(SquareBorderEdges() == 0, "a target without a resource shows a power border")
SwitchTarget(true, 1, "RAGE", 27, 5)
assert(SquareBorderEdges() == 4, ("back on the square shape the power bar has %d of 4 border edges"):format(SquareBorderEdges()))

hasResource, maximum = nil, 0
Fire("UNIT_MAXPOWER", "target", "RAGE")
CheckVisibility(false)
-- Shown anyway, the same unit reads "0 / 0" after every event: the bar's own range of 0 to 1 is no maximum.
target.powerHideMissingResource, current = false, 0
for _, mode in ipairs({ "CURMAX", "MAX" }) do
    target.powerTextRight = mode
    Apply()
    local expected = mode == "MAX" and "0" or "0 " .. frame.MSUFSpec.text.powerDelimiter .. " 0"
    local function CheckText(step)
        local text = frame.powerTextRight:GetText()
        assert(text == expected, ("%s %s: the power text is '%s' instead of '%s'"):format(mode, step, tostring(text), expected))
        local low, high = frame.targetPowerBar:GetMinMaxValues()
        assert(low == 0 and high > 0 and frame.targetPowerBar:GetValue() == 0, mode .. " " .. step .. ": the bar has no range")
    end
    for _, event in ipairs({ "PLAYER_TARGET_CHANGED", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_POWER_UPDATE" }) do
        Fire(event, "target", "RAGE")
        for _, ticker in ipairs(mw.world.widgets.tickers) do
            if ticker.delay == 0.25 and not ticker.cancelled then ticker.callback() end
        end
        CheckText(event)
    end
    UF.FrameForceUpdate(frame)
    CheckText("full refresh")
end
target.powerHideMissingResource, target.powerTextRight, current = true, "CURRENT", 27
Apply()
CheckVisibility(false)
hasResource, maximum = true, 100
Fire("UNIT_MAXPOWER", "target", "RAGE")
CheckVisibility(true)
target.powerBarDetached = true
Apply()
hasResource = false
Fire("PLAYER_TARGET_CHANGED")
CheckVisibility(false)
assert(frame.hpBar._msufHealthPowerInset == 0, "detached power altered health layout")
target.powerHideMissingResource = false
Apply()
CheckVisibility(true)
-- The editor stacks each row in its own holder: the two toggles must not share one or overflow it.
local function CheckToggleSpacing(unit)
    local ui = Rows.Open(mw, unit)
    local detachPart, detachRow = Rows.Find(ui, unit .. ".powerBarDetached")
    local hidePart, hideRow = Rows.Find(ui, unit .. ".powerHideMissingResource")
    local Homes = mw.M.UnitEditorHomes
    -- A home lists the two in sections of their own (What it shows, Detached: shape and place): no holder to share.
    local apart = ui.homes and Homes.SectionOf(ui.homes, detachPart, detachRow) ~= Homes.SectionOf(ui.homes, hidePart, hideRow)
    if apart then
        -- Apart, Detach must still be reachable: revealing it opens its own section and shows its control.
        local shown, _, detachUI = Rows.Show(mw, unit, unit .. ".powerBarDetached")
        assert(shown == detachUI.unitEditorWidgets[detachRow.key] and shown:IsShown(), "missing Detach from frame for " .. unit)
    end
    local hide
    hide, _, ui = Rows.Show(mw, unit, unit .. ".powerHideMissingResource")
    local hideHolder = hide:GetParent()
    if not apart then
        local detach = assert(ui.unitEditorWidgets[detachRow.key], "missing Detach from frame for " .. unit)
        local holder = detach:GetParent()
        local _, column, _, _, detachY = holder:GetPoint(1)
        local _, hideColumn, _, _, hideY = hideHolder:GetPoint(1)
        assert(column == hideColumn and math.abs(detachY - hideY) >= hideHolder:GetHeight(),
            "resource visibility toggle overlaps Detach from frame for " .. unit)
    end
    -- Toggle rows are 32 high on purpose (second look polish): the control only has to start inside its holder and end inside it.
    local _, anchor, _, _, hideTop = hide:GetPoint(1)
    assert(anchor == hideHolder and hideTop <= 0, "resource visibility toggle sits above its row for " .. unit)
    assert(hideHolder:GetHeight() >= hide:GetHeight() - hideTop, "resource visibility toggle clips its row for " .. unit)
    return hide
end
local control = CheckToggleSpacing("target")
control:Click("LeftButton")
assert(target.powerHideMissingResource == true, "menu toggle did not store the per-unit option")
assert(env.MSUF_DB.focus.powerHideMissingResource ~= true, "menu toggle changed a different unit scope")
mw:RunTimers()
CheckVisibility(false)

-- The Player frame is rounded and the target is square: the target's own menu switches still show and hide its power bar.
env.MSUF_DB.player.frameBarShape = "ROUNDED"
mw.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
local function Switch(key, on, shown, step)
    local _, row = Rows.Find(Rows.Open(mw, "target"), function(row) return row.kind == "toggle" and row.savedKey == "target." .. key end)
    mw.M.EditorSpecs.RowAccess(row, "target").write(on)
    mw:RunTimers()
    assert(target[key] == on, "the menu row did not store target." .. key)
    for _, part in ipairs({ { "power bar", frame.targetPowerBar }, { "power background", frame.powerBarBG } }) do
        assert(part[2]:IsShown() == shown, ("%s, while the Player frame is rounded: the target's %s is %s"):format(
            step, part[1], shown and "still hidden" or "still shown"))
    end
end
Switch("powerHideMissingResource", false, true, "'Hide when resource is missing' switched off")
Switch("powerHideMissingResource", true, false, "'Hide when resource is missing' switched on for a target without a resource")
hasResource = true
Fire("PLAYER_TARGET_CHANGED")
CheckVisibility(true)
Switch("showPowerBar", false, false, "power bar switched off")
Switch("showPowerBar", true, true, "power bar switched on")
-- One settings change can bring the square shape and the hidden bar together.
SetShape("ROUNDED")
target.frameBarShape, target.showPowerBar = "SQUARE", false
Apply()
assert(not frame.targetPowerBar:IsShown(), "the power bar was switched off together with the rounded shape and is still shown")
target.showPowerBar = true
Apply()
env.MSUF_DB.player.frameBarShape = "SQUARE"
SetShape("SQUARE")
hasResource = false
Fire("PLAYER_TARGET_CHANGED")
CheckVisibility(false)

local preview = mw.core.PreviewAnimation
preview.enabled = true
assert(preview.ApplyUnitFrame(frame, 1, "target"))
CheckVisibility(true)
preview.SetEnabled(false)
CheckVisibility(false)

local dependent = env.MSUF_DB.targettarget
dependent.enabled, dependent.showPowerBar, dependent.powerHideMissingResource = true, true, true
local child = env.CreateFrame("Button", nil, env.UIParent)
child:SetSize(100, 30)
child.unit, child.MSUFUnitKey, child._msufActivate = "targettarget", "targettarget", function() end
UF.AttachFrame(child, { scope = "single" })
UF.frames.targettarget = child
assert(UF.ApplySpec(child, UF.Config.RefreshUnit("targettarget"), "MSUF_POWER_LAYOUT"))
assert(not child.targetPowerBar:IsShown(), "dependent target without power displayed a bar")
hasResource = true
assert(UF.RunLeanIdentity(child, "MSUF_DEPENDENT_TARGET_POLL"))
assert(child.targetPowerBar:IsShown(), "existing dependent-unit sample did not notice the new resource")
-- A layout can be reused after the last visible text goes away, but the numeric owners hid its regions.
target.showName, target.showHP, target.showPowerText = false, false, false
target.textLeft, target.textCenter, target.textRight = "NONE", "NONE", "CURRENT"
dependent.showToTInTargetName = false
for _, slot in ipairs({ { "showHP", "hpTextRight" }, { "showPowerText", "powerTextRight" } }) do
    for _, on in ipairs({ true, false, true }) do
        target[slot[1]] = on
        Apply()
        assert(frame[slot[2]]:IsShown() == on, slot[1] .. " visibility after toggling last text: " .. tostring(on))
    end
    target[slot[1]] = false
end
-- Each shape of the detached Player bar has its own background art. It comes with the shape every time it is picked, not only the first.
local own = env.MSUF_DB.player
own.enabled, own.showPowerBar, own.powerBarDetached, own.detachedPowerBarShape = true, true, true, "BAR"
local player = env.CreateFrame("Button", nil, env.UIParent)
player:SetSize(160, 40)
player.unit, player.MSUFUnitKey, player._msufActivate = "player", "player", function() end
UF.AttachFrame(player, { scope = "single" })
UF.frames.player = player
assert(UF.ApplySpec(player, UF.Config.RefreshUnit("player"), "MSUF_POWER_LAYOUT"))
local function PickShape(shape)
    local picker = Rows.Show(mw, "player", "player.detachedPowerBarShape")
    picker:Click("LeftButton")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Item and row._msuf2Value == shape and row:IsVisible() then
            row:Click("LeftButton")
            mw:RunTimers()
            return
        end
    end
    error("the shape list does not offer " .. shape)
end
local function CheckShapeArt(shape, art, step)
    assert(own.detachedPowerBarShape == shape, step .. ": the saved shape is " .. tostring(own.detachedPowerBarShape))
    local fill, background = player.targetPowerBar:GetStatusBarTexture():GetTexture(), player.powerBarBG:GetTexture()
    assert(tostring(fill):match("([%w_]+)_fill%.tga$") == art and tostring(background):match("([%w_]+)_bg%.tga$") == art,
        ("%s: the bar is drawn with %s on the background %s"):format(step, tostring(fill), tostring(background)))
end
for _, case in ipairs({ { "ROUND", "power_round" }, { "CRYSTAL", "power_crystal" }, { "ORB", "pip_circle" } }) do
    local shape, art = case[1], case[2]
    PickShape(shape)
    CheckShapeArt(shape, art, shape .. " picked")
    PickShape("BAR")
    CheckShapeArt("BAR", nil, "Bar after " .. shape)
    PickShape(shape)
    CheckShapeArt(shape, art, shape .. " picked again")
    PickShape("BAR")
    assert(mw.M.Undo(), "the shape change has no Undo")
    mw:RunTimers()
    CheckShapeArt(shape, art, "Undo back to " .. shape)
end
print(flavor .. ": Unit Frames missing resource visibility, power routes and combat layout passed")
