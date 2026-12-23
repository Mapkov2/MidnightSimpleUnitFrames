-- health_change_menu_smoke.lua <root> [flavor]
-- The health change style dropdowns on Unit and Group Basics, through the real
-- menu and the spawned frames: an unset style shows the legacy fill switch,
-- every list row but Instant and None plays its own style on a sample bar while
-- the list is open (those two have no motion to show), a pick reaches the live frame (Ember on and off again, every way out), and
-- the preview driver stops with the list.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MW = dofile(root .. "/tools/tests/menu_core_world.lua")
local Harness = dofile(root .. "/tools/tests/group_header_world.lua")
local errors = {}
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    MW.ApplyCoreTocMetadata(harness.world)
    MW.InstallNativeUnitInputs(harness.world)
    harness.env.MAX_BOSS_FRAMES = 5
    harness.env.GetCursorPosition = function() return 300, 400 end
    harness.env.IsAltKeyDown = function() return false end
    harness.env.IsShiftKeyDown = function() return false end
    harness.env.IsControlKeyDown = function() return false end
    harness.env.geterrorhandler = function() return function(message) errors[#errors + 1] = tostring(message) end end
end })
assert(h.core.UF.Factory.SpawnAll())
h:RunDeferred()
local mw = MW.Open(root, flavor, { world = h.world, keepFlush = true, page = "home", clientScriptBindings = true,
    beforeCore = function(w) w.env.TotemFrame = false end })
local M, UF, GF, env = mw.M, h.core.UF, h.core.GF, h.world.env
local Common = h.core.UFBarTextCommon

local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, flavor .. ": " .. message)
    return ok
end

-- The list's preview driver is a looping native group; record it when it binds OnLoop.
local Methods = h.world.widgets.Methods
local loops = {}
local setScript = Methods.SetScript
Methods.SetScript = function(self, name, fn)
    if name == "OnLoop" and fn then loops[#loops + 1] = self end
    return setScript(self, name, fn)
end

local function Settle()
    mw:RunTimers(20000)
    h:RunDeferred()
end
local Rows = dofile(root .. "/tools/tests/menu_editor_unit_rows.lua")
local loss, gain, edge = "healthLossStyle", "healthGainStyle", "healthEdgeStyle"
local scope, prefix, ui = "player", "player.", nil
-- The editor pools its row widgets, so a dropdown is revealed right before every use.
local function Dropdown(key)
    local widget, _, shown = Rows.Show(mw, scope, prefix .. key)
    ui = shown
    Settle()
    return widget
end
-- The shared list is a named UIParent child; its rows carry the item they show.
local listFrame
local function ListRows()
    local rows = {}
    local function Walk(frame, depth)
        for _, child in ipairs({ frame:GetChildren() }) do
            if child._msuf2Item and child._msuf2Index then
                listFrame = listFrame or frame
                if child:IsShown() then rows[#rows + 1] = child end
            elseif depth < 6 then
                Walk(child, depth + 1)
            end
        end
    end
    Walk(env.UIParent, 0)
    return rows
end
local function OpenList(key)
    -- A click on an open list's own field closes it: start from a closed list.
    M.Widgets.CloseDropdown(true)
    Settle()
    local widget = Dropdown(key)
    local click = widget:GetScript("OnClick")
    Check(click, "a health change dropdown has no click handler")
    click(widget, "LeftButton")
    Settle()
    local rows = ListRows()
    Check(#rows > 0, "the dropdown list shows no rows")
    -- The widget fixture's Show runs no OnShow hook; in the client a newly shown
    -- sample host paints through it (MSUF_Menu2_Preview_Scenes.lua).
    for _, row in ipairs(rows) do
        local lane = row._msuf2BarPreview and row._msuf2BarPreview[1]
        if lane and lane.host:IsShown() then
            MW.FireVisibilityScripts(lane.host)
            if not lane.surface.scene then lane.surface:Refresh() end
        end
    end
    Settle()
    return rows
end
local function Pick(key, value)
    for _, row in ipairs(OpenList(key)) do
        if row._msuf2Value == value then
            row:GetScript("OnClick")(row, "LeftButton")
            Settle()
            return
        end
    end
    Check(false, "no list row for " .. tostring(value))
end
local function LaneBar(row)
    local lane = row._msuf2BarPreview and row._msuf2BarPreview[1]
    local scene = lane and lane.surface and lane.surface.scene
    return lane, scene and scene.frame and scene.frame.hpBar
end
-- Instant and None show no sample bar, in the list rows and in the closed field.
local STILL = { instant = true, none = true }
local function CheckStill(row)
    local lane = row._msuf2BarPreview and row._msuf2BarPreview[1]
    Check(not (lane and lane.host:IsShown()), "list row " .. tostring(row._msuf2Value) .. " shows a sample bar")
end

-- The same list frames are reused across directions, styles and scopes.
local function CheckDirections(directionKey)
    for _, dir in ipairs({ { "rl", "HORIZONTAL", true }, { "tb", "VERTICAL", true },
        { "bt", "VERTICAL", false }, { "lr", "HORIZONTAL", false } }) do
        Pick(directionKey, dir[1])
        for _, key in ipairs({ loss, gain, edge }) do
            local seen = false
            for _, row in ipairs(OpenList(key)) do
                if not STILL[row._msuf2Value] then
                    local lane, bar = LaneBar(row)
                    local label = scope .. " " .. key .. " " .. row._msuf2Value .. " " .. dir[1]
                    Check(bar and bar:GetOrientation() == dir[2] and bar:GetReverseFill() == dir[3], label .. " wrong fill")
                    if row._msuf2Value == "chunked" then
                        local trail = lane.surface.scene.frame.healthLossTrail
                        Check(trail:GetOrientation() == dir[2] and trail:GetReverseFill() == dir[3], label .. " wrong trail")
                    end
                    seen = true
                end
            end
            Check(seen, scope .. " no animated rows for " .. key)
        end
    end
    M.Widgets.CloseDropdown(true)
    Settle()
end

-- The menu reads styles without the unit frame engine; it must agree with the core compile.
for _, sample in ipairs({ {}, { smoothFill = true }, { chunkedFill = true, smoothFill = true }, { emberFill = true },
    { healFlash = true }, { healthLossStyle = "drop", healthGainStyle = "sweep", healthEdgeStyle = "splash" },
    { healthLossStyle = "bogus", healthGainStyle = "bogus", healthEdgeStyle = "bogus", chunkedFill = true } }) do
    local core = Common.ResolveHealthChange(sample, {})
    for _, kind in ipairs({ "loss", "gain", "edge" }) do
        Check(M.UnitSectionsShared.HealthChangeStyle(sample, kind) == core[kind .. "Style"], "menu and core disagree on a " .. kind .. " style")
    end
end

-- The style colors: the menu list, the core defaults and the ::: targets agree.
local coreColors = Common.ResolveHealthChange({}, {}, {}).fxColors
for _, row in ipairs(M.UnitSectionsShared.HEALTH_FX_COLORS) do
    local name = row[1]:match("^health_fx%.(.+)$")
    Check(coreColors[name .. "R"] == row[4] and coreColors[name .. "G"] == row[5] and coreColors[name .. "B"] == row[6],
        "menu and core disagree on the " .. name .. " default")
    local factory = Check(M.ContextColorReferenceFactories[row[1]], "no ::: target for " .. row[1])
    local r, g, b = factory({}).getRGB()
    Check(r == row[4] and g == row[5] and b == row[6], "the ::: target for " .. name .. " shows another default")
end

-- Unit Basics: an unset style reads through the legacy switch.
local conf = UF.Config.GetUnitDB("player")
conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle = nil, nil, nil
conf.smoothFill, conf.chunkedFill, conf.emberFill, conf.healFlash = false, true, nil, nil
conf.enabled = true
for _, key in ipairs({ loss, gain, edge }) do Check(Dropdown(key), "the Unit Health part has no " .. key .. " dropdown") end
for _, old in ipairs({ "smoothFill", "chunkedFill", "emberFill", "healFlash" }) do
    Check(not Rows.Find(ui, "player." .. old), "the old fill toggle " .. old .. " is still in the Unit editor")
end
Check(Dropdown(loss)._msuf2CommandAction.get() == "chunked", "the legacy chunked switch does not show")

CheckDirections("verticalFillBars")

-- A plain Player style still previews the chosen palette for every available effect row.
do
    local general = UF.Config.GetDB().general
    local oldColors = {
        general.healthFxSparkColorR, general.healthFxSparkColorG, general.healthFxSparkColorB,
    }
    local oldStyles = { conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle,
        conf.smoothFill, conf.chunkedFill, conf.emberFill, conf.healFlash }
    general.healthFxSparkColorR, general.healthFxSparkColorG, general.healthFxSparkColorB = .21, .42, .84
    conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle = "smooth", "none", "none"
    conf.smoothFill, conf.chunkedFill, conf.emberFill, conf.healFlash = false, false, nil, nil
    local found
    for _, row in ipairs(OpenList(loss)) do
        if row._msuf2Value == "sparks" then found = row break end
    end
    local lane = found and LaneBar(found)
    local frame = lane and lane.surface and lane.surface.scene and lane.surface.scene.frame
    local colors = frame and frame._msufHealthLossFx and frame._msufHealthLossFx.colors
    Check(colors and colors.sparkR == .21 and colors.sparkG == .42 and colors.sparkB == .84,
        ("a plain Player style preview used factory colors instead of the selected Spark color: %s/%s/%s (db %s/%s/%s, row %s)")
            :format(tostring(colors and colors.sparkR), tostring(colors and colors.sparkG), tostring(colors and colors.sparkB),
                tostring(general.healthFxSparkColorR), tostring(general.healthFxSparkColorG), tostring(general.healthFxSparkColorB),
                tostring(found and found._msuf2Value)))
    M.Widgets.CloseDropdown(true)
    Settle()
    general.healthFxSparkColorR, general.healthFxSparkColorG, general.healthFxSparkColorB = unpack(oldColors)
    conf.healthLossStyle, conf.healthGainStyle, conf.healthEdgeStyle = oldStyles[1], oldStyles[2], oldStyles[3]
    conf.smoothFill, conf.chunkedFill, conf.emberFill, conf.healFlash = oldStyles[4], oldStyles[5], oldStyles[6], oldStyles[7]
end

-- The switch and the section both paint the current setting on the first click.
do
    ui.inspectorPanel:SetSize(380, 2000)
    ui:Paint()
    Settle()
    local headers = ui.currentRows.disclosures
    local maxLoss = Check(headers["Health bar//Maximum-health loss"], "no maximum-health loss heading")
    local frame = ui.unitBox._unitScene:Frame()
    local function CheckMaxLoss(enabled, label)
        local bar = frame.tempMaxHealthBar
        if enabled then
            Check(bar and bar:IsVisible() and bar:GetValue() > 0, label .. " missing maximum-health loss")
        else
            Check(not (bar and bar:IsShown()), label .. " left maximum-health loss on")
        end
    end
    ui.unitBox:RequestRefresh("UNIT_PREVIEW_LIVE_STATE")
    maxLoss.presence:Click("LeftButton")
    CheckMaxLoss(true, "switch on")
    local sample = ui.unitBox._unitScene.sample
    Check(frame.tempMaxHealthBar:GetValue() > sample.absorb, "the default shield can cover the entire maximum-health loss sample")
    Check(frame.tempMaxHealthBar:GetReverseFill() ~= frame.hpBar:GetReverseFill(), "loss must start at the far end of health")
    Settle()
    -- Opening the section must reapply the sample even if the previous paint was cleared.
    UF.elements.TempMaxHealth.ApplySample(frame, 0)
    maxLoss:Click("LeftButton")
    CheckMaxLoss(true, "open section")
    Settle()
    headers["Health bar//Gradient and gloss"]:Click("LeftButton")
    Settle()
    CheckMaxLoss(true, "another section")
    maxLoss.presence:Click("LeftButton")
    CheckMaxLoss(false, "switch off")
    Settle()
    CheckMaxLoss(false, "after pending refresh")
end

-- Every loss row plays its own style on a sample bar.
local rows = OpenList(loss)
Check(#rows == 10, "the Health loss list does not offer ten styles")
local emberLane
for _, row in ipairs(rows) do
    local lane, bar = LaneBar(row)
    local style = row._msuf2Value
    if STILL[style] then CheckStill(row)
    else Check(lane and lane.host:IsShown() and bar, "list row " .. tostring(style) .. " has no sample bar") end
    if style == "ember" then
        emberLane = lane
        Check(bar._msufFxLoss == "ember" and bar.SetValue == Common.LossFxSetValue, "the Ember row does not play Ember")
    elseif style == "liquid" then
        Check(bar._msufFxLoss == "liquid" and bar._msufLiveGlide ~= nil, "the Liquid row does not play Liquid")
    elseif style == "chunked" then
        Check(bar._msufChunkedLoss == true and bar._msufLossFx == nil, "the Chunked row does not play Chunked")
    end
end
local driver = Check(loops[#loops], "the open list did not start a preview driver")
Check(driver:IsPlaying(), "the preview driver is not running")
local trail = Check(emberLane.surface.scene.frame.healthLossTrail, "the Ember sample has no loss copy")
driver:GetScript("OnLoop")(driver)
Check(trail:IsShown() and trail._msufEmberPhase == 1, "the Ember row did not play a hit")

-- A pick reaches the live Player frame, and Ember turns off again every way.
local live = Check(UF.frames.player, "no live Player frame").hpBar
local function Expect(style, label)
    Check(conf.healthLossStyle == style, label .. ": the pick was not saved")
    Check(live._msufFxLoss == (style == "ember" and "ember" or nil), label .. ": the live bar kept another style")
    local glow = UF.frames.player.healthLossTrail._msufEmberGlow
    Check(not (glow and glow:IsShown()) or style == "ember", label .. ": the ember glow stayed on")
end
-- A pick plays one hit and one heal on the editor preview.
local pageScene = Check(h.core.UFPreview.active and h.core.UFPreview.active._unitScene, "the editor has no unit preview")
local demoSteps = 0
pageScene.StepHealth = function(self, fraction)
    demoSteps = demoSteps + 1
    return getmetatable(self).__index.StepHealth(self, fraction)
end
Pick(loss, "ember")
pageScene.StepHealth = nil
Check(demoSteps >= 2, "a pick did not play the new style on the page preview")
-- A hidden Health layer stays hidden during a demo.
local heldLayers = pageScene.layerVisible
pageScene.layerVisible = { health = false }
Check(pageScene:StepHealth(.5) == false, "a demo step drew over a hidden Health layer")
pageScene.layerVisible = heldLayers
Expect("ember", "ember on")
Check(live.SetValue == Common.LossFxSetValue and live._msufLiveGlide ~= nil, "ember on: the live bar does not glide with Ember")
Pick(loss, "chunked")
Expect("chunked", "ember to chunked")
Check(live.SetValue == Common.ChunkedSetValue and live._msufLiveGlide == nil, "ember to chunked: still gliding")
Pick(loss, "ember")
Pick(loss, "instant")
Expect("instant", "ember to instant")
Check(live._msufChunkedLoss ~= true and live._msufSmoothInterp == nil, "ember to instant: a trail or glide stayed")
Pick(loss, "ember")
Pick(loss, "smooth")
Expect("smooth", "ember to smooth")
Pick(gain, "ghost")
Check(conf.healthGainStyle == "ghost" and live._msufGhostBar and live._msufGhostBar:IsShown(), "the heal preview did not bind")
Pick(edge, "splash")
Check(conf.healthEdgeStyle == "splash" and live._msufEdgeFx ~= nil, "the splash edge did not bind")
Pick(gain, "none")
Pick(edge, "none")
Check(live._msufGhostBar == nil and live._msufEdgeFx == nil and live._msufLossFx == nil, "turning heal and edge off left parts bound")

-- Combined previews: every row plays its own style with the frame's other picks.
Pick(loss, "drop")
Pick(edge, "splash")
for _, row in ipairs(OpenList(gain)) do
    local _, bar = LaneBar(row)
    if STILL[row._msuf2Value] then CheckStill(row)
    else
        Check(bar and bar._msufFxLoss == "drop" and bar._msufFxEdge == "splash" and bar._msufFxGain == row._msuf2Value,
            "the heal row " .. tostring(row._msuf2Value) .. " does not play with the frame's loss and edge styles")
    end
end
for _, row in ipairs(OpenList(edge)) do
    local _, bar = LaneBar(row)
    local style = row._msuf2Value
    if STILL[style] then CheckStill(row)
    else
        Check(bar and bar._msufFxLoss == "drop" and bar._msufFxEdge == style,
            "the edge row " .. tostring(style) .. " does not play with the frame's loss style")
    end
end
M.Widgets.CloseDropdown(true)
Settle()

-- A row's tooltip opens beside the list on the side with room: the list draws
-- above GameTooltip, so a menu docked at the right screen edge must not push
-- the tooltip back behind it.
do
    local tip = env.GameTooltip
    tip.SetOwner = function(self, owner, anchor) self.owner, self.anchor = owner, anchor end
    tip.AddLine = function() end
    tip.IsOwned = function(self, owner) return self.owner == owner end
    local row = OpenList(edge)[2]
    local list = row
    while list:GetParent() and list:GetParent() ~= env.UIParent do list = list:GetParent() end
    env.UIParent.left, env.UIParent.width, tip.width = 0, 1000, 250
    local function Hover(listLeft)
        list.left, list.width = listLeft, 200
        row.left, row.width = listLeft + 5, 190
        row:GetScript("OnEnter")(row)
        local point = tip.points[1] or {}
        return point.point, point.relativeTo, point.relativePoint, point.x
    end
    local point, relative, relativePoint, x = Hover(880)
    Check(tip.anchor == "ANCHOR_NONE" and point == "TOPRIGHT" and relative == row and relativePoint == "TOPLEFT" and x < -5,
        "a row tooltip at the right screen edge does not open left of the list")
    point, relative, relativePoint, x = Hover(100)
    Check(point == "TOPLEFT" and relative == row and relativePoint == "TOPRIGHT" and x > 5,
        "a row tooltip with room does not open right of the list")
    row:GetScript("OnLeave")(row)
    M.Widgets.CloseDropdown(true)
    Settle()
end

-- The Health part's colors palette lists the colors of the styles the frame uses,
-- and a color picked there reaches the live frame.
local function BasicsTargets()
    local options = Check(M.EditorSpecs.Palette(ui.partByKey.Health)({ unit = "player", ui = ui }).frame,
        "the Unit Health part has no colors palette")
    Check(options.isRelevant(), "the Unit Health palette hides with the style colors")
    local ids = {}
    for _, target in ipairs(options.getTargets()) do ids[target._msuf2ContextColorId] = target end
    return ids
end
Pick(loss, "sparks")
Pick(gain, "glow")
local ids = BasicsTargets()
Check(ids["bar.health_loss"] and ids["health_fx.spark"] and ids["health_fx.glow"] and ids["health_fx.splash"]
    and not ids["health_fx.ember"] and not ids["health_fx.flare"], "the ::: does not list the Sparks, Golden glow and Splash colors")
local general = UF.Config.GetDB().general
ids["health_fx.spark"].setRGB(0.2, 0.4, 0.9)
Settle()
Check(general.healthFxSparkColorR == 0.2 and general.healthFxSparkColorB == 0.9, "the ::: spark color was not saved")
local livePool = UF.frames.player.healthLossTrail._msufLossTrailPool or { UF.frames.player.healthLossTrail }
local sr, sg, sb = livePool[1]._msufFxSparks[1]:GetVertexColor()
Check(math.abs(sr - 0.2) < 1e-6 and math.abs(sg - 0.4) < 1e-6 and math.abs(sb - 0.9) < 1e-6,
    "the spark color did not reach the live sparks")
Pick(loss, "ember")
Pick(gain, "ghost")
Pick(edge, "flare")
ids = BasicsTargets()
Check(ids["health_fx.ember"] and ids["health_fx.ghost"] and ids["health_fx.flare"] and not ids["bar.health_loss"]
    and not ids["health_fx.spark"], "the ::: does not follow the Ember, Heal preview and Flare picks")
Pick(loss, "smooth")
Pick(gain, "none")
Pick(edge, "none")

-- Colors > Bar & Prediction Colors holds every style color; its reset clears them.
Check(M.SelectPage("opt_colors") ~= false, "could not open the Colors page")
Settle()
local colorsEntry = Check(M.cache.opt_colors, "the Colors page was not built")
Check(colorsEntry.sections.colors_bar_colors, "the Colors page has no Bar & Prediction Colors")._msuf2CollapsibleEntry.SetOpenImmediate(true)
Settle()
for _, path in ipairs({ "ember", "spark", "flare", "splash", "glow", "flash", "sweep", "ghost" }) do
    local id = M.ControlMeta("opt_colors", "advanced", "health_fx." .. path .. "_color").controlId
    Check(M.RuntimeControlCatalog.Get(id), "the Colors page has no " .. path .. " color")
end
local resetId = M.ControlMeta("opt_colors", "advanced", "bar.reset").controlId
local reset = Check(M.RuntimeControlCatalog.Get(resetId), "the Bar & Prediction Colors reset is missing").widget
reset:GetScript("OnClick")(reset, "LeftButton")
Settle()
Check(general.healthFxSparkColorR == nil and general.healthFxSparkColorB == nil, "the bar color reset kept the spark color")

-- Shaped frames: every style part of the page preview takes the frame's shape
-- mask, except free parts (sparks, the falling piece) that fly off the bar.
local function PreviewParts()
    local preview = h.core.UFPreview
    local box = preview and preview.active
    local scene = box and box._unitScene
    local frame = scene and scene:Frame()
    return frame and frame._msufHealthFxRegions
end
-- The menu runs the rounded apply after a shape change (MSUF_Menu2_Model_Bars_Shapes.lua).
local applyRounded = h.core.Require("MSUF_ApplyRoundedUnitframes", "tools/tests/health_change_menu_smoke.lua")
local function MaskCounts(shape)
    conf.frameBarShape = shape
    Check(applyRounded, "the rounded apply is not exported")()
    M.RequestUnitDomains("player", "HEALTH_CHANGE_SHAPE_TEST", { preview = true })
    Settle()
    local counts = {}
    for i, region in ipairs(Check(PreviewParts(), "the page preview has no style parts")) do counts[i] = #(region.masks or {}) end
    local frame = h.core.UFPreview.active._unitScene:Frame()
    counts.fill = #(frame.hpBar:GetStatusBarTexture().masks or {})
    return counts
end
Pick(loss, "sparks")
Pick(gain, "sweep")
Pick(edge, "flare")
local square, rounded = MaskCounts("SQUARE"), MaskCounts("ROUNDED")
Check(#rounded >= 10 and #rounded == #square, "the style parts changed with the frame shape")
local parts, shaped, free = PreviewParts(), 0, 0
for i = 1, #rounded do
    if parts[i]._msufFxFree then
        free = free + 1
        Check(rounded[i] == square[i], "a free part was cut to the rounded frame")
    else
        shaped = shaped + 1
        Check(rounded[i] == square[i] + 1, "a style part did not take the rounded frame mask")
    end
end
Check(shaped >= 3 and free >= 10, "the sparks or the bar-bound parts are missing from the shape check")
-- Back to square, the parts keep exactly the masks the health fill keeps.
local again = MaskCounts("SQUARE")
for i = 1, #again do
    if not parts[i]._msufFxFree then
        Check(again[i] - square[i] == again.fill - square.fill, "a style part and the health fill disagree on the square shape")
    end
end
conf.frameBarShape = nil
Pick(loss, "smooth")
Pick(gain, "none")
Pick(edge, "none")

-- The driver stops once the list is closed.
OpenList(loss)
M.Widgets.CloseDropdown(true)
Settle()
local list = listFrame
while list and list:GetParent() and list:GetParent() ~= env.UIParent do list = list:GetParent() end
Check(list and not list:IsShown(), "the dropdown list did not close")
driver:GetScript("OnLoop")(driver)
Check(not driver:IsPlaying(), "the preview driver kept running with the list closed")

-- A family with no prediction samples also needs a visible loss band.
do
    UF.Config.GetUnitDB("pet").enabled = true
    local pet = Rows.Open(mw, "pet", "Health")
    pet.inspectorPanel:SetSize(380, 2000)
    pet:Paint()
    Settle()
    local toggle = pet.currentRows.disclosures["Health bar//Maximum-health loss"].presence
    toggle:Click("LeftButton")
    local bar = pet.unitBox._unitScene:Frame().tempMaxHealthBar
    Check(bar and bar:IsVisible() and bar:GetValue() > 0, "Pet has no maximum-health loss sample")
    toggle:Click("LeftButton")
    Settle()
end

-- Group Health part: the same three lists write the group config.
scope, prefix = "party", "gf_party."
GF.GetConf("party").enabled = true
for _, key in ipairs({ loss, gain, edge }) do Check(Dropdown(key), "the Group Health part has no " .. key .. " dropdown") end
for _, old in ipairs({ "emberFill", "healFlash", "chunkedFill" }) do
    Check(not Rows.Find(ui, "gf_party." .. old), "the old fill toggle " .. old .. " is still in the Group editor")
end
-- A group profile with only the old switches shows the style its frames play; a picked style still wins over them.
do
    local group = GF.GetConf("party")
    local FIELDS = { "smoothFill", "chunkedFill", "emberFill", "healFlash", loss, gain }
    local before = {}
    for _, field in ipairs(FIELDS) do before[field] = group[field] end
    for _, case in ipairs({
        { "smooth", "none", { smoothFill = true } },
        { "chunked", "glow", { smoothFill = true, chunkedFill = true, healFlash = true } },
        { "ember", "none", { chunkedFill = true, emberFill = true } },
        { "instant", "none", { smoothFill = true, healFlash = true, [loss] = "instant", [gain] = "none" } },
        { "instant", "none", {} },
    }) do
        for _, field in ipairs(FIELDS) do group[field] = case[3][field] end
        local core = Common.ResolveHealthChange(group, {})
        for i, key in ipairs({ loss, gain }) do
            local shown = Dropdown(key)._msuf2CommandAction.get()
            Check(shown == case[i] and shown == core[(i == 1 and "loss" or "gain") .. "Style"],
                ("the Group %s list shows %s while the frame plays %s"):format(key, tostring(shown), case[i]))
        end
    end
    for _, field in ipairs(FIELDS) do group[field] = before[field] end
end
CheckDirections("reverseFill")
Pick(loss, "ember")
Check(GF.GetConf("party").healthLossStyle == "ember", "a group pick did not reach the group config")
Pick(loss, "instant")
Check(GF.GetConf("party").healthLossStyle == "instant", "a group pick could not turn Ember off")

-- A pending group live-state paint must not postpone a toggle or an open section.
do
    ui.inspectorPanel:SetSize(380, 2000)
    ui:Paint()
    Settle()
    local box = ui.groupBox
    local maxLoss = ui.currentRows.disclosures["Health bar//Maximum-health loss"]
    box:RequestRefresh("GROUP_PREVIEW_LIVE_STATE")
    maxLoss.presence:Click("LeftButton")
    local frame = box._msufGFRenderState.mock._cell
    local bar = frame.tempMaxHealthBar
    Check(bar and bar:IsVisible() and bar:GetValue() > 0, "Party switch delayed maximum-health loss")
    UF.elements.TempMaxHealth.ApplySample(frame, 0)
    maxLoss:Click("LeftButton")
    Check(bar:GetValue() > 0, "Party section did not repaint maximum-health loss")
    maxLoss.presence:Click("LeftButton")
    Check(not bar:IsShown(), "Party switch left maximum-health loss on")
    Settle()
    Check(not bar:IsShown(), "a pending paint restored Party maximum-health loss")
end

local unexpected = {}
for _, message in ipairs(errors) do
    if message ~= "MSUF Auras3: Blizzard_AuraContainer is not loaded: MISSING" then unexpected[#unexpected + 1] = message end
end
Check(#unexpected == 0, "errors: " .. table.concat(unexpected, " | "))
print(("health_change_menu_smoke: %s %d checks passed"):format(flavor, checks))
