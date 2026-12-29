-- menu_color_runtime_preview_smoke.lua <root> [flavor]
-- While the color picker edits a Bar and prediction color the live frames do not show on their own (absorb, heal-absorb,
-- heal prediction, aggro and purge border), the runtime's own test mode shows a dummy of it. Another target swaps the
-- dummy, a plain color shows none, closing the picker ends it, combat refuses a start and the combat edge ends a running
-- one before the lockdown, with nothing left registered. The absorb and heal-absorb opacity, which the runtime never reads from
-- the color, is greyed on the Colors page and in All frames; a bar color without an opacity offers none.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Harness = assert(loadfile(root .. "/tools/tests/group_header_world.lua"))()
local h = Harness.New(root, flavor, { beforeBoot = function(harness)
    World.ApplyCoreTocMetadata(harness.world)
    World.InstallNativeUnitInputs(harness.world)
    harness.env.MAX_BOSS_FRAMES = 5
    if flavor == "Vanilla" or flavor == "TBC" then
        harness.env.GetPetExperience = function() return 7, 10 end
    end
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
-- The picker's buttons with a tooltip light up under the mouse like the ones without.
do
    panel:SetAdvanced(true)
    local tooltip = env.GameTooltip
    env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
    for name, case in pairs({ close = { panel.closeButton, "_msuf2ControlHover" }, more = { panel.more, "_msuf2Hover" },
        cancel = { panel.cancel, "_msuf2Hover" } }) do
        World.FireScript(case[1], "OnEnter")
        Check(case[1][case[2]] == true, "the picker's " .. name .. " button stays dark under the mouse")
        World.FireScript(case[1], "OnLeave")
        Check(not case[1][case[2]], "the picker's " .. name .. " button stays lit")
    end
    for name, swatch in pairs({ quick = panel.spectrum[1], class = panel.classes[1] }) do
        local alpha
        local paint = swatch.edge.SetColorTexture
        swatch.edge.SetColorTexture = function(self, r, g, b, a) alpha = a return paint(self, r, g, b, a) end
        World.FireScript(swatch, "OnEnter")
        Check(alpha == 0.94, "a " .. name .. " color swatch stays dark under the mouse")
        World.FireScript(swatch, "OnLeave")
        Check(alpha == 0.76, "a " .. name .. " color swatch stays lit")
        swatch.edge.SetColorTexture = nil
    end
    env.GameTooltip = tooltip
    panel:SetAdvanced(false)
end
local listeners = EdgeListeners()
Check(not AnyPreview(), "a color without a dummy started one")
panel:SetOwner(Control("api.SetAbsorbOverlayColor"))
Check(EdgeListeners() == listeners + 1, "the running dummy did not listen for the combat edge")
Check(Prediction("absorb") and refreshes == 1 and LiveAbsorbShown(), "the absorb pick showed no dummy absorb on the live frames")
Check(not panel.opacity:IsEnabled() and panel.opacity:GetAlpha() < 1, "the absorb opacity is not greyed")
local alpha = env.MSUF_DB.general.absorbBarColorA
panel:ApplyOpacity(0.2)
Check(env.MSUF_DB.general.absorbBarColorA == alpha, "the greyed absorb opacity still wrote")

-- 2. Another target swaps the dummy; the heal-absorb opacity is its own setting too, a power background keeps a working one.
panel:SetOwner(Control("api.SetHealAbsorbOverlayColor"))
Check(Prediction("healAbsorb") and not Prediction("absorb"), "the heal-absorb target did not swap the dummy")
Check(not panel.opacity:IsEnabled() and panel.opacity:GetAlpha() < 1, "the heal-absorb opacity is not greyed")
alpha = env.MSUF_DB.general.healAbsorbBarColorA
panel:ApplyOpacity(0.2)
Check(env.MSUF_DB.general.healAbsorbBarColorA == alpha, "the greyed heal-absorb opacity still wrote")
panel:SetOwner(Control("api.SetPowerBarBackgroundColor"))
Check(panel.opacity:IsEnabled() and panel.opacity:GetAlpha() == 1, "the absorb grey stayed on the power background opacity")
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

-- 4. Cancel puts back what was saved, not the color the swatch showed: one swatch stands for several groups or frames, and an
-- unset color follows another one.
local db = M.EnsureDB()
local general = db.general
for _, id in ipairs({ "colors_group_frames", "colors_auras", "colors_status_text", "colors_texture_layer",
    "colors_bar_gradients", "colors_portrait" }) do
    M.ColorsEnsureCategoryBuilt(id)
    mw:RunTimers()
end
local function Cancel(path, change, opacity)
    M.Refresh()
    mw:RunTimers()
    local control = Control(path)
    M.Widgets.OpenColorContextPicker(path, { control })
    if opacity ~= nil then panel:ApplyOpacity(opacity) else panel:Apply(.31, .43, .57) end
    Check(change(), path .. ": the pick changed nothing")
    panel.cancel:Click("LeftButton")
    mw:RunTimers()
    return control
end
local function Saved(where, key, r)
    return where[key .. "R"] == r and where[key .. "G"] == (r and .2) and where[key .. "B"] == (r and .3)
end
local function Save(where, key, r) where[key .. "R"], where[key .. "G"], where[key .. "B"] = r, r and .2, r and .3 end
for _, key in ipairs({ "healthGradientLow", "target" }) do
    Save(db.gf_party, key) Save(db.gf_raid, key, .29)
    Cancel("group_frame.color." .. key, function() return db.gf_party[key .. "R"] == .31 and db.gf_raid[key .. "R"] == .31 end)
    Check(Saved(db.gf_party, key) and Saved(db.gf_raid, key, .29), "Cancel gave the Raid frames the color shown for Party: " .. key)
end
for path, key in pairs({ ["texture_layer.color"] = "texLayerColor", ["texture_layer2.gradient_color"] = "texLayer2Gradient2" }) do
    Save(general, key, .8) Save(db.player, key, .24) Save(db.target, key)
    Cancel(path, function() return db.player[key .. "R"] == .31 end)
    Check(Saved(general, key, .8) and Saved(db.player, key, .24) and Saved(db.target, key),
        "Cancel gave every frame the shared texture layer color: " .. path)
end
-- Both portrait swatches mirror RGB across units but edit opacity only on General.
for _, portrait in ipairs({ { "portrait.border_color", "portraitBorderColor" }, { "portrait.background_color", "portraitBgColor" } }) do
    local path, key = unpack(portrait)
    local alphaKey = key .. "A"
    Save(general, key, .8)
    Save(db.player, key, .24)
    Save(db.target, key, .62)
    for _, opacity in ipairs({ .84, 0 }) do
        general[alphaKey] = opacity
        Cancel(path, function() return general[alphaKey] == .37 end, .37)
        Check(general[alphaKey] == opacity, path .. ": Cancel left opacity at " .. tostring(general[alphaKey]))
        Check(Saved(general, key, .8) and Saved(db.player, key, .24) and Saved(db.target, key, .62), path .. ": opacity edit replaced unit colors")
    end
    general[alphaKey] = nil
    Cancel(path, function() return db.player[key .. "R"] == .31 end)
    Check(rawget(general, alphaKey) == nil and Saved(general, key, .8) and Saved(db.player, key, .24) and Saved(db.target, key, .62),
        path .. ": Cancel seeded absent opacity or lost a unit color")
end
M._colorsStatusTextUnit, M._colorsStatusTextIndicator = "player", "levelIndicator"
Save(db.player, "levelIndicatorColor")
Cancel("status_text.color.value", function() return db.player.levelIndicatorColorR == .31 end)
Check(Saved(db.player, "levelIndicatorColor"), "Cancel stopped the level text following the font color")
general.hpPowerTextSelectedKey = "target"
Cancel("bar_gradient.health.color", function() return db.target.healthBarGradientColorR == .31 end)
Check(Saved(db.target, "healthBarGradientColor") and not (db.target.barStyle and db.target.barStyle.healthBarGradientColorR),
    "Cancel gave the Target its own bar gradient color")
general.hpPowerTextSelectedKey = nil
general.dispelTypeColorOverrides = nil
Cancel("auras.dispel.magic.color", function() return M._HasDispelTypeColorOverride("Magic") end)
Check(not M._HasDispelTypeColorOverride("Magic") and not Control("auras.dispel.magic.enabled"):GetChecked(),
    "Cancel turned the custom Magic color on")
general.aurasCooldownTextSafeColor = nil
Cancel("auras.color.aurasCooldownTextSafeColor", function() return general.aurasCooldownTextSafeColor[1] == .31 end)
Check(general.aurasCooldownTextSafeColor == nil, "Cancel stopped the Safe timer following the font color")

-- A command typed while the picker is open ends the pick's undo step and stays out of it. The next pick is a step of its own, and
-- Cancel puts the color back, never the command.
do
    local H = core.History
    local function Red() return env.MSUF_DB.general.healthLossColorR end
    local function Absorb() return env.MSUF_DB.general.enableAbsorbBar end
    local before = Absorb()
    local function Undo(red, why)
        Check(H.Undo() and Red() == red and Absorb() == false, why .. ": Undo set the color to " .. tostring(Red()) .. ", absorb to " .. tostring(Absorb()))
    end
    local target = { id = "test", label = "Health loss", getRGB = function() return Red(), .2, .3 end, setRGB = function(r, g, b)
        general.healthLossColorR, general.healthLossColorG, general.healthLossColorB = r, g, b
    end }
    for source, Start in pairs({ ["Colors page"] = function() Pick("bar.health_loss_color") end,
        ["palette"] = function() Check(M.Widgets.OpenContextColors(nil, { targets = { target } }), "the palette did not open") end }) do
        for _, close in ipairs({ "Done", "Cancel" }) do
            local label = source .. ", " .. close
            Save(general, "healthLossColor", .1)
            general.enableAbsorbBar = true
            M.Refresh()
            mw:RunTimers()
            Check(H.ClearHistory(), label .. ": the history was not cleared")
            Start()
            panel:Apply(.31, .43, .57)
            core.SlashCommands.Dispatch("absorb")
            if close == "Done" then panel:Apply(.7, .6, .5) end
            panel:Finish(close == "Cancel")
            mw:RunTimers()
            Check(Red() == (close == "Done" and .7 or .1) and Absorb() == false, label .. " left the color at " .. tostring(Red()))
            Check(#H.historyUndo == 2, label .. ": " .. #H.historyUndo .. " undo steps instead of 2")
            Undo(.31, label)
            Undo(.1, label)
            Check(H.Redo() and Red() == .31 and Absorb() == false, label .. ": Redo set the color to " .. tostring(Red()))
        end
    end
    general.enableAbsorbBar = not before
    core.SlashCommands.Dispatch("absorb")
    H.ClearHistory()
end

-- 5. Combat: a start refuses; the edge ends a running dummy while the frames still accept the refresh.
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

-- 6. A picker no menu window owns: the picker's own listener ends the dummy at the edge, then unregisters.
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
-- Closing the saved status preview must refresh every test-mode status element, not only the generic icon set.
do
    local pet = assert(core.UF.frames.pet, flavor .. ": no live pet frame")
    local target = assert(core.UF.frames.target, flavor .. ": no live target frame")
    local petHappiness = core.UF.elements.PetHappinessIndicator
    local petXP = core.UF.elements.PetXPBar
    local threat = core.UF.elements.ThreatIndicator
    local hasHappiness, hasXP, hasThreat = core.Client.SupportsPetHappiness == true,
        flavor == "Vanilla" or flavor == "TBC", core.Client.SupportsThreatText == true
    Check((petHappiness ~= nil) == hasHappiness, "pet happiness element registration does not match client support")
    Check((petXP ~= nil) == hasXP, "pet XP element registration does not match the client module")
    Check((threat ~= nil) == hasThreat, "threat element registration does not match client support")
    if hasHappiness or hasXP or hasThreat then
        for _, close in ipairs({ "hand", "combat" }) do
            h:LeaveCombat()
            assert(M.Open("home") and mw:Select("uf_pet") ~= false, flavor .. ": the Pet page did not open")
            mw:RunTimers()
            M.UnitPage.SetBool("pet", "stateIconsTestMode", true, "STATUS_SAMPLE", { preview = true })
            M.UnitPage.SetBool("target", "stateIconsTestMode", true, "STATUS_SAMPLE", { preview = true })
            pg.MSUF_RequestStatusIconsRefreshForCurrent("pet", "STATUS_SAMPLE")
            pg.MSUF_RequestStatusIconsRefreshForCurrent("target", "STATUS_SAMPLE")
            mw:RunTimers()
            Check(not hasHappiness or pet.petHappinessIndicatorIcon:IsShown(), "pet happiness preview did not paint live")
            Check(not hasXP or pet.petXPBar:IsShown(), "pet XP preview did not paint live")
            Check(not hasThreat or target.threatIndicatorText:IsShown()
                and target.threatIndicatorText:GetText() == "85%", "threat preview did not paint live")
            if close == "hand" then M.HideSlashMenuAndMinibar(M.frame) else h:EnterCombat() end
            mw:RunTimers()
            Check(not M.frame:IsShown(), "the status preview menu remained open after " .. close .. " close")
            Check(not hasHappiness or not pet.petHappinessIndicatorIcon:IsShown(), "menu close left a pet happiness sample on the live frame")
            Check(not hasXP or pet.petXPBar._msufCurrent == 7 and pet.petXPBar._msufMaximum == 10,
                "menu close left the pet XP preview values instead of refreshing live XP")
            Check(not hasThreat or not target.threatIndicatorText:IsShown(),
                "menu close left the threat preview visible on the live frame")
        end
    end
end
-- The compiler also accepts the old per-unit and shared spellings.
do
    local saved, units = { player = { statusIconsTestMode = true }, target = {} }, {}
    Check(core.ProfileNormalize.ClearStatusTest(saved, units) and #units == 1 and units[1] == "player"
        and saved.player.statusIconsTestMode == false and saved.target.stateIconsTestMode == nil,
        "an old unit preview remained painted after closing the menu")
    saved.general = { statusIconsTestMode = true, stateIconsTestMode = true }
    units = {}
    Check(core.ProfileNormalize.ClearStatusTest(saved, units) and #units > 1
        and not saved.general.statusIconsTestMode and not saved.general.stateIconsTestMode,
        "the shared preview survived under an older spelling")
    Check(not core.ProfileNormalize.ClearStatusTest(saved), "closing twice repeated a status refresh")
end
-- An older profile can store the shared flag without a running menu preview.
-- Compiling it while the menu is closed must leave the saved value intact and the player live.
do
    local saved, compiled = { stateIconsTestMode = true }, { nameFontSize = 14 }
    assert(not M.frame:IsShown())
    core.UF.Config.Status.CompileUnit(compiled, {}, saved, "player")
    Check(saved.stateIconsTestMode and compiled.status.testMode == false,
        "an inactive legacy setting painted a status preview without its menu")
end
-- The editor's buttons with a tooltip light up too: a tab with a list, the layer overview, the anchor grid.
do
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    h:LeaveCombat()
    assert(M.Open("home") ~= false)
    local tooltip, dark = env.GameTooltip, {}
    env.GameTooltip = setmetatable({}, { __index = function() return function() end end })
    local function Hover(name, button)
        World.FireScript(assert(button, flavor .. ": no " .. name), "OnEnter")
        if button._msuf2Hover ~= true then dark[#dark + 1] = name end
        World.FireScript(button, "OnLeave")
        Check(not button._msuf2Hover, name .. " stays lit")
    end
    local ui = Rows.Open(mw, "player")
    local part, row = Rows.Find(ui, function(row, part) return row.layer and (part.auraLane or part.lane) end)
    assert(ui:Reveal("player", part.key, row))
    mw:RunTimers()
    Hover("layer overview button", ui.layerButton)
    local tabs, lists = {}, 0
    for i, entry in ipairs(ui.selector.values) do
        tabs[entry.value] = true
        if entry.choices then
            lists = lists + 1
            Hover("tab with a list", ui.selector.buttons[i])
        end
    end
    Check((lists > 0) == (tabs.boss == true and tabs.arena == true), "Boss and Arena share no list tab")
    local grid = Rows.Show(mw, "player", function(row) return row.status and (row.control or ""):find("%.selected%.anchor$") end)
    Check(grid._msuf2AnchorGrid, "the anchor choice is no grid")
    Hover("anchor grid", grid.buttons[1])
    env.GameTooltip = tooltip
    Check(#dark == 0, "dark under the mouse: " .. table.concat(dark, ", "))
end

-- All frames opens the same picker from a row's dots. The absorb colors stay greyed there, and an opacity an older profile
-- stored for the heal prediction, which nothing reads, offers no slider in either place.
do
    h:LeaveCombat()
    env.MSUF_DB.general.healPredictionColorA = .6
    M.Open("home")
    mw:RunTimers()
    local ui = assert(M.EditorPilot.Open("all frames"), flavor .. ": All frames did not open")
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 20000)
    ui:Layout()
    mw:RunTimers()
    local locked = { ["api.SetAbsorbOverlayColor"] = true, ["api.SetHealAbsorbOverlayColor"] = true,
        ["prediction.heal_color"] = false }
    for path, grey in pairs(locked) do
        local control, found = M.ControlMeta("opt_colors", "advanced", path).controlId, nil
        for _, part in ipairs(ui.parts) do
            for _, setting in ipairs(part.settings or {}) do
                if setting.control == control then found = { part, setting } end
            end
        end
        Check(found and ui:Reveal(ui.scope, found[1].key, found[2]), "All frames has no color row " .. path)
        mw:RunTimers()
        panel = nil
        World.FireScript(ui.colorDots[found[2]], "OnClick", "LeftButton")
        mw:RunTimers()
        Check(panel and panel:IsShown(), "the All frames picker did not open for " .. path)
        if grey then
            Check(panel.opacity:IsShown() and not panel.opacity:IsEnabled(), "All frames offers a dead opacity for " .. path)
        else
            Check(not panel.opacity:IsShown(), "All frames offers an opacity for " .. path)
        end
        panel:Finish(true)
    end
    Check(select("#", M.AdvancedColorsParts.BAR_COLORS.heal.get()) == 3, "the heal prediction color still reports an opacity")
end

print("menu_color_runtime_preview_smoke (" .. flavor .. "): ok, " .. checks .. " checks")
