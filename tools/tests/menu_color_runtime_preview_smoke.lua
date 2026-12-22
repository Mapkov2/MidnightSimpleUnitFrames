-- menu_color_runtime_preview_smoke.lua <root> [flavor]
-- While the color picker edits a Bar and prediction color the live frames do not show on their own (absorb, heal-absorb,
-- heal prediction, aggro and purge border), the runtime's own test mode shows a dummy of it. Another target swaps the
-- dummy, a plain color shows none, closing the picker ends it, combat refuses a start and the combat edge ends a running
-- one before the lockdown, with nothing left registered. The absorb color's opacity, which the runtime never reads, is greyed.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    World.ApplyCoreTocMetadata(harness.world)
    World.InstallNativeUnitInputs(harness.world)
    harness.env.MAX_BOSS_FRAMES = 5
    harness.env.GetCursorPosition = function() return 360, 240 end
end })
assert(h.core.UF.Factory.SpawnAll())
h:RunDeferred()
local mw = World.Open(root, flavor, { world = h.world, keepFlush = true, page = "home", clientScriptBindings = true,
    nativeButtonLifecycle = true, beforeCore = function(w) w.env.TotemFrame = false end })
local M, core, widgets = mw.M, h.core, mw.world.widgets
local pg, env = core.PublicGlobals, h.world.env
-- The live player frame: its absorb bar shows only the dummy (the fixture has no absorb), and the dummy's end
-- restores the frame's own update functions.
local player = assert(core.UF.frames.player, flavor .. ": no live player frame")
local function LiveAbsorbShown()
    h:RunDeferred()
    return player.absorbBar:IsShown() and true or false
end
local liveFlush, liveHealth = player._msufPredictionFlushData, player._msufUpdatePredictionHealthValue
-- MenuWorld supplies generic frames. Give its ColorSelect just the native texture slots so the real picker can run.
local create = env.CreateFrame
env.CreateFrame = function(kind, ...)
    local frame = create(kind, ...)
    if kind == "ColorSelect" then
        local function Thumb(self, path)
            local region = self:CreateTexture()
            region:SetTexture(path)
            return region
        end
        function frame:SetColorWheelTexture(texture) self.wheelTexture = texture end
        function frame:SetColorValueTexture(texture) self.valueTexture = texture end
        function frame:SetColorWheelThumbTexture(path) self.wheelThumb = Thumb(self, path) end
        function frame:SetColorValueThumbTexture(path) self.valueThumb = Thumb(self, path) end
        function frame:GetColorWheelThumbTexture() return self.wheelThumb end
        function frame:GetColorValueThumbTexture() return self.valueThumb end
        function frame:SetColorRGB(r, g, b) self.r, self.g, self.b = r, g, b end
    end
    return frame
end
local checks = 0
local function Check(ok, why)
    checks = checks + 1
    assert(ok, flavor .. ": " .. why)
end

assert(mw:Select("opt_colors") ~= false, flavor .. ": the Colors page did not open")
mw:RunTimers()
M.ColorsSetPainterCategory("unit")
mw:RunTimers()
local section = assert(M.cache.opt_colors.sections.colors_bar_colors, flavor .. ": no Bar and prediction colors")
M.Widgets.EnsureSectionContent(section)
section._msuf2CollapsibleEntry.SetOpenImmediate(true)
mw:RunTimers()
local function Control(path)
    local record = assert(M.RuntimeControlCatalog.Get(M.ControlMeta("opt_colors", "advanced", path).controlId),
        flavor .. ": the Colors page has no control " .. path)
    return assert(record.widget, flavor .. ": no widget for " .. path)
end

local refreshes = 0
local refresh = pg.MSUF_RefreshPredictionBars
pg.MSUF_RefreshPredictionBars = function(...)
    refreshes = refreshes + 1
    return refresh(...)
end
local panel
local open = M.Widgets.OpenColorContextPicker
M.Widgets.OpenColorContextPicker = function(...)
    panel = open(...)
    return panel
end
local function Prediction(kind)
    local modes = pg.MSUF_PredictionTestModes
    return type(modes) == "table" and type(modes.shared) == "table" and modes.shared[kind] == true
end
local function AnyPreview()
    return pg.MSUF_PredictionTestModes ~= nil or pg.MSUF_AggroBorderTestMode == true or pg.MSUF_PurgeBorderTestMode == true
end
-- The frames that listen for the combat edge: the picker's own listener adds one only while a dummy runs.
local function EdgeListeners()
    local count = 0
    for _, frame in ipairs(widgets.frames) do
        local events = rawget(frame, "events")
        if events and events.PLAYER_REGEN_DISABLED then count = count + 1 end
    end
    return count
end
local function LiveBorder()
    h:RunDeferred()
    return player._msufBorderVisualSource
end
local function Pick(path)
    World.FireScript(Control(path), "OnClick", "LeftButton")
    mw:RunTimers()
    Check(panel and panel:IsShown(), "the picker did not open for " .. path)
end

-- 1. Absorb: the dummy runs on the live frames, the opacity is greyed and refuses a write.
-- The base: the open window and a picker on a color without a dummy.
Pick("bar.health_loss_color")
local listeners = EdgeListeners()
Check(not AnyPreview(), "a color without a dummy started one")
panel:SetOwner(Control("api.SetAbsorbOverlayColor"))
Check(EdgeListeners() == listeners + 1, "the running dummy did not listen for the combat edge")
Check(Prediction("absorb") and refreshes == 1 and LiveAbsorbShown(), "the absorb pick showed no dummy absorb on the live frames")
Check(not panel.opacity:IsEnabled() and panel.opacity:GetAlpha() < 1, "the absorb opacity is not greyed")
local alpha = env.MSUF_DB.general.absorbBarColorA
panel:ApplyOpacity(0.2)
Check(env.MSUF_DB.general.absorbBarColorA == alpha, "the greyed absorb opacity still wrote")

-- 2. Another target swaps the dummy; heal-absorb keeps a working opacity.
panel:SetOwner(Control("api.SetHealAbsorbOverlayColor"))
Check(Prediction("healAbsorb") and not Prediction("absorb"), "the heal-absorb target did not swap the dummy")
Check(panel.opacity:IsEnabled() and panel.opacity:GetAlpha() == 1, "the absorb grey stayed on the heal-absorb opacity")
panel:SetOwner(Control("api.SetAggroBorderColor"))
Check(pg.MSUF_AggroBorderTestMode == true and pg.MSUF_PredictionTestModes == nil and LiveBorder() == "aggro",
    "the aggro target showed no dummy border on the live player frame")
panel:SetOwner(Control("bar.purge_border_color"))
Check(pg.MSUF_PurgeBorderTestMode == true and pg.MSUF_AggroBorderTestMode ~= true and LiveBorder() ~= "aggro",
    "the purge target left the aggro dummy or showed none")
panel:SetOwner(Control("prediction.heal_color"))
Check(Prediction("heal") and pg.MSUF_PurgeBorderTestMode ~= true, "the heal prediction target showed no dummy heal")
panel:SetOwner(Control("bar.health_loss_color"))
Check(not AnyPreview(), "a color without a dummy left one running")

-- 3. Closing the picker ends the dummy.
panel:SetOwner(Control("api.SetAbsorbOverlayColor"))
Check(Prediction("absorb"), "the absorb dummy did not come back")
panel:Finish(true)
Check(not AnyPreview() and not LiveAbsorbShown(), "the closed picker left its dummy running")
Check(EdgeListeners() == listeners, "the closed picker left its combat listener registered")
Check(player._msufPredictionFlushData == liveFlush and player._msufUpdatePredictionHealthValue == liveHealth,
    "the closed picker left the live frame on the test update path")

-- 4. Combat: a start refuses; the edge ends a running dummy while the frames still accept the refresh.
core.Util.InCombat("PLAYER_REGEN_DISABLED")
widgets:SetCombat(true)
Pick("api.SetAbsorbOverlayColor")
Check(not AnyPreview(), "a pick in combat started a dummy")
panel:Finish(true)
widgets:SetCombat(false)
core.Util.InCombat("PLAYER_REGEN_ENABLED")
widgets:FireEvent("PLAYER_REGEN_ENABLED")
mw:RunTimers()

Pick("api.SetAbsorbOverlayColor")
Check(Prediction("absorb"), "the absorb dummy did not start after combat")
refreshes = 0
core.Util.InCombat("PLAYER_REGEN_DISABLED")
widgets:FireEvent("PLAYER_REGEN_DISABLED")
Check(not AnyPreview() and refreshes == 1 and not LiveAbsorbShown(), "the combat edge left the absorb dummy on the live frames")
Check(player._msufPredictionFlushData == liveFlush and player._msufUpdatePredictionHealthValue == liveHealth,
    "the combat edge left the live frame on the test update path")
Check(not panel:IsShown(), "the combat edge left the picker open")
core.Util.InCombat("PLAYER_REGEN_ENABLED")

-- 5. A picker no menu window owns: the picker's own listener ends the dummy at the edge, then unregisters.
M.frame:Hide()
mw:RunTimers()
listeners = EdgeListeners()
M.Widgets.OpenColorContextPicker("Absorb", { Control("api.SetAbsorbOverlayColor") })
Check(Prediction("absorb") and EdgeListeners() == listeners + 1, "the windowless picker showed no dummy")
widgets:FireEvent("PLAYER_REGEN_DISABLED")
Check(not AnyPreview() and not LiveAbsorbShown() and EdgeListeners() == listeners,
    "the picker's own listener left the dummy or itself at the combat edge")
panel:Finish(true)

-- 6. The status icon preview is a saved switch. The menu's close clears it on the live frame too, by hand and at the combat edge.
local function StatusSample()
    h:RunDeferred()
    return player.MSUFSpec.status.testMode == true or player.statusIndicatorText:IsShown() == true
end
h:LeaveCombat()
for _, close in ipairs({ "hand", "combat" }) do
    assert(M.Open("home") and mw:Select("uf_player") ~= false, flavor .. ": the Player page did not open")
    mw:RunTimers()
    M.UnitPage.SetBool("player", "stateIconsTestMode", true, "STATUS_SAMPLE", { preview = true })
    pg.MSUF_RequestStatusIconsRefreshForCurrent("player", "STATUS_SAMPLE")
    mw:RunTimers()
    Check(StatusSample(), "the status icon preview did not reach the live frame")
    if close == "hand" then M.HideSlashMenuAndMinibar(M.frame) else h:EnterCombat() end
    mw:RunTimers()
    if close == "combat" then h:Event("UNIT_FLAGS", "player") end
    Check(not M.frame:IsShown() and env.MSUF_DB.player.stateIconsTestMode == false, "the close by " .. close .. " kept the saved switch")
    Check(not StatusSample(), "the close by " .. close .. " left the status sample on a living player")
    if close == "combat" then
        h:LeaveCombat()
        mw:RunTimers()
        Check(not StatusSample() and #h.violations == 0, "the status sample came back after combat")
    end
end

print("menu_color_runtime_preview_smoke (" .. flavor .. "): ok, " .. checks .. " checks")
