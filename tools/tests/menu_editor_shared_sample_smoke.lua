local root, client = ...
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        if client == "Mainline" then
            -- The default API provider is opaque. Model Retail's native GCD capability.
            world.env.C_Spell = setmetatable({ GetSpellCooldownDuration = function() end }, { __index = world.env.C_Spell })
        end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M, db = mw.M, mw.env.MSUF_DB
local H = assert(loadfile(root .. "/tools/tests/profile_state_harness.lua"))()
db.player.width, db.player.enabled, db.player.fontOverride = 439, false, true
db.player.fontSize, db.general.fontSize = 39, 15
db.general.castbarPlayerShowIcon, db.general.castbarPlayerIconOffsetX = true, -110
assert(M.Open("home"))
mw:RunTimers()
-- Pre-upgrade Appearance fields must survive viewing the dummy and its four aura links.
db.auras3.shared.styleScopeDisabled = { player = true }
db.auras3.shared.iconShapeFollowSharedScopes = { focus = true }
local originalAuras = H.Literal(db.auras3)
local ui = assert(M.EditorPilot.Open("all frames"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
mw:RunTimers()
local sample = assert(ui.sharedSample, "missing common dummy")
assert(ui:SelectPart("Health"))
assert(ui.scopeBadge.label:GetText() == M.Format("Applies to: %s", M.Tr("Unit Frames and Group Frames")), "shared health styling scope")
assert(H.Literal(db.auras3) == originalAuras, "opening shared dummy materialized private aura settings")
assert(sample.host:IsVisible() and sample.root:IsActive())
local spec = assert(sample.unit:Frame().MSUFSpec)
assert(spec.enabled and spec.width == 232 and spec.fontSize ~= db.player.fontSize, "sample used a Player override")
-- Dual-Live-Preview: compact Party/Raid strip sits below the castbar and compiles purely from shared defaults.
assert(sample.groupStrip and sample.groupStrip:IsVisible(), "missing Party / Raid sample strip")
assert(sample.groupTiles and #sample.groupTiles == 2, "expected 2 Party / Raid sample tiles")
assert(sample.modeHint and sample.modeHint:IsVisible(), "missing Frame Defaults style-preview hint")
for i = 1, 2 do
    local tSpec = assert(sample.groupTiles[i]:Frame().MSUFSpec)
    assert(tSpec.enabled and tSpec.width == 114 and tSpec.height == 32 and tSpec.fontSize == db.general.fontSize,
        "Party / Raid sample tile " .. i .. " leaked private overrides")
    assert(tSpec.text.nameAnchor == "TOPLEFT" and tSpec.text.healthRight == "PERCENT" and tSpec.text.healthLeft == "NONE",
        "Party / Raid sample tile " .. i .. " must keep non-overlapping left name and right percent text")
end
-- The dummy, its aura strip, its cast and its Party/Raid tiles scale as one to fill the preview column (cap 2.5).
-- The offline frame keeps the default size of a SetAllPoints host: size the host the way the layout sizes the column.
local function Fill(width, height)
    sample.host:SetSize(width, height)
    World.FireScript(sample.host, "OnSizeChanged", width, height)
end
-- Shared Frame Defaults does not edit portraits, so the dummy hides its portrait and keeps a clean 232px width.
local frame0 = sample.unit:Frame()
local across = frame0:GetWidth()
assert(across == 232 and (not frame0.MSUFPortraitHolder or not frame0.MSUFPortraitHolder:IsShown()),
    "shared Frame Defaults dummy must not show uneditable portrait")
local function Fits(label)
    local frame = sample.unit:Frame()
    assert(across * sample.scale <= sample.host:GetWidth() - 24 + 1e-6
        and 204 * sample.scale <= sample.host:GetHeight() - 44 + 1e-6, label .. ": the whole sample must stay visible")
    assert(sample.body:GetScale() == sample.scale and frame:GetScale() == 1, label .. ": frame, auras, cast and group tiles scale as one")
end
Fill(900, 600); Fits("wide")
assert(sample.scale == 2.5, "the dummy stayed small in a wide column")
Fill(300, 600); Fits("narrow")
assert(sample.scale == (300 - 24) / across, "the dummy did not fill a narrow column")
Fill(900, 180); Fits("short")
assert(sample.scale == (180 - 44) / 204, "the dummy did not fill a short column")
Fill(900, 600)
assert(sample.host._msuf2PreviewCanvasImage and sample.host._msuf2PreviewCanvasGradient, "the dummy sits on no scene background")
local background = M.PreviewHelpers.GetPreviewBackground()
M.PreviewHelpers.SetPreviewBackground("dark_stone")
assert(sample.host._msuf2PreviewCanvasImage:IsShown(), "the dummy ignored the chosen scene")
M.PreviewHelpers.SetPreviewBackground("studio")
assert(not sample.host._msuf2PreviewCanvasImage:IsShown(), "the dummy kept a scene after the studio background")
M.PreviewHelpers.SetPreviewBackground(background)
local paints, compile = 0, sample.unit.Compile
function sample.unit:Compile()
    paints = paints + 1
    return compile(self)
end
ui:SelectPart("Power")
ui:SelectPart("Health")
assert(paints == 0, "selection repainted the static dummy")
local before = H.Literal(db)
-- The widget fixture records local shown flags. WoW hit-testing also checks each ancestor.
local function Visible(region)
    while region do
        if not region:IsShown() then return false end
        region = region:GetParent()
    end
    return true
end
for _, link in ipairs({
    { "hpBar", "Health" }, { "targetPowerBar", "Power" }, { "nameText", "Name and texts" },
    { "body", "Health" }, { "raidTargetIcon", "Status icons" },
    { "incomingHealBar", "Absorb and heal prediction" },
    { "buff", "Auras" }, { "debuff", "Auras" }, { "playerDefensives", "Auras" },
    { "targetDots", "Auras" }, { "gf1_hpBar", "Health" }, { "gf2_nameText", "Name and texts" }, { "cast", "Castbar" },
}) do
    local button = assert(sample.links[link[1]], link[1])
    assert(button:IsVisible(), link[1])
    button:Click("LeftButton")
    assert(ui.scope == "all frames" and ui.inspectedKey == link[2] and sample.part == link[2], link[2])
    local _, visual = sample.outline:GetPoint(1)
    if link[2] == "Castbar" then
        assert(not Visible(sample.outline) and not Visible(button) and not sample.groupStrip:IsShown() and not sample.modeHint:IsShown(),
            "static hit region, mode hint or group strip covers the cast editor")
    else
        assert(visual == button, "click did not highlight sampled " .. link[2])
    end
end
local preview = assert(ui.castPreview)
assert(sample.scale == 2.5 and sample.body:GetScale() == 2.5, "Castbar part must keep the zoomed-in dummy without zooming out")
World.FireVisibilityScripts(preview.editorHost)
local dummy = assert(sample.unit:Frame())
assert(preview.editorHost:IsVisible() and Visible(preview.frame) and sample.root:IsActive() and Visible(dummy))
assert(not sample.cast:IsActive(), "original generic cast was left below the selected cast")
assert(preview.extraCastbars and #preview.extraCastbars == 2 and Visible(preview.extraCastbars[1].row) and Visible(preview.extraCastbars[2].row),
    "Castbar preview must display multiple castbar examples (interruptible, non-interruptible, channeled)")
local _, castSlot = preview.castRow:GetPoint()
local _, slotParent, _, _, slotY = castSlot:GetPoint()
assert(castSlot == sample.castSlot and slotParent == sample.host and math.abs(slotY - sample.castOptions.y * sample.scale) < 1e-4,
    "selecting a cast must align with the zoomed UnitFrame cast slot")
local function RevealGCD(axis)
    return M.EditorPilot.RevealResult("opt_castbar", { settingKey = "general.gcdBar" .. axis,
        controlId = "menu2.opt.castbar.global.gcd.gcd.bar." .. axis:lower() })
end
local function Pick(button, value)
    button:Click("LeftButton")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == button and row._msuf2Value == value and Visible(row) then
            row:Click("LeftButton")
            M.Widgets.CloseDropdown(true) -- The offline world has no native fade animation clock.
            mw:RunTimers()
            return
        end
    end
    error("missing visible dropdown choice " .. value)
end
Pick(preview.unitButton, "target")
assert(preview.paintedUnit == "target" and ui.inspectedKey == "Castbar" and ui.scope == "all frames")
assert(preview.unitButton._msuf2Label:GetText() == M.Format("Preview as %s", M.Tr("Target")))
assert(ui.scopeBadge.label:GetText() == M.Format("Applies to: %s", M.Tr("Unit Frames")), "preview choice changed shared castbar scope")
Pick(preview.typeButton, "Channel ticks")
assert(ui.inspectedKey == "Channel ticks" and preview.typeButton:GetValue() == "Channel ticks" and preview.paintedKind == "channel")
assert(ui:SelectPart("Interrupt and latency"))
assert(preview.paintedInterrupt and preview.part == ui.inspectedKey and preview.typeButton:GetValue() == ui.inspectedKey)
preview.editorHost:SetSize(135, 250)
World.FireScript(preview.editorHost, "OnSizeChanged", 135, 250)
local anchor, sibling = preview.unitButton:GetPoint(1)
assert(anchor == "TOPLEFT" and sibling == preview.typeButton and preview.typeButton:GetWidth() <= 119,
    "narrow preview toolbar did not wrap")
assert(ui:SelectPart("Castbar"))
assert(not preview.paintedInterrupt and not preview.shakeUntil and preview.progress == 0, "interrupt carried into the next cast")
if ui.partByKey["Empowered Casts"] then
    Pick(preview.typeButton, "Empowered Casts")
    assert(preview.paintedKind == "empowered" and preview.frame.isEmpower)
    local scene, fullPaints = preview.scene, 0
    local setOptions = scene.SetOptions
    function scene:SetOptions(opts) fullPaints = fullPaints + 1 return setOptions(self, opts) end
    preview.progress = .55
    preview:Animate()
    scene.SetOptions = setOptions
    assert(fullPaints == 0 and scene.opts.sample.progress == .55, "empower tick rebuilt the castbar")
else
    for _, item in ipairs(preview.typeButton.values) do
        assert(item.value ~= "Empowered Casts", "unsupported empower sample in chooser")
    end
end
if ui.partByKey["GCD bar"] then
    assert(ui:SelectPart("Castbar"))
    preview.castRow:SetWidth(135)
    M.SetCastbarPreviewUnit("player")
    local cast = preview.frame
    local castSide, castParent, castAnchor, castX, castY = cast:GetPoint()
    local width, height = cast:GetSize()
    local scale = cast:GetScale()
    Pick(preview.typeButton, "GCD bar")
    assert(ui.scopeBadge.label:GetText() == M.Format("Applies to: %s", M.Tr("Player")), "global cooldown applies to the player")
    assert(preview.gcdFrame:IsVisible() and not preview.root:IsActive() and not preview.box:GetScript("OnUpdate"))
    local gcdSide, gcdParent, gcdAnchor, gcdX, gcdY = preview.gcdFrame:GetPoint()
    assert(castSide == gcdSide and castParent == gcdParent and castAnchor == gcdAnchor and castX == gcdX and castY == gcdY,
        "attached GCD did not replace the Player cast at its anchor")
    assert(preview.gcdFrame:GetWidth() == width and preview.gcdFrame:GetHeight() == height and not Visible(cast))
    assert(preview.gcdFrame:GetScale() == scale and scale < (135 - 8) / width,
        "attached GCD ignored the legacy icon offset in the narrow preview")
    assert(not M.TimerBarPreview.EditorHandle(preview, "general.gcdBarX"), "attached GCD acquired an independent grip")
    for _, axis in ipairs({ "X", "Y" }) do
        assert(RevealGCD(axis) and ui.inspectedSetting.savedKey == "general.gcdBarDetached" and ui.inspectorMode == "basics",
            "attached GCD search did not explain how to enable independent placement")
    end
end
for _, id in ipairs(mw.core.TimerBars.Order) do
    local part = "timer:" .. id
    if mw.core.TimerBars.IsAvailable(id) then
        Pick(preview.typeButton, part)
        assert(ui.inspectedKey == part and preview.part == part and preview.timerKind == id)
        assert(Visible(preview.timerSample.frame) and not Visible(preview.castRow) and Visible(dummy))
        assert(sample.unit:Frame() == dummy and sample.root:IsActive() and not sample.cast:IsActive(),
            "selecting a timer replaced the dummy or left a preceding cast")
        assert(not preview.root:IsActive() and not mw.core.TimerBars.IsPreview(), "extra timer or cast scene active")
        assert(not Visible(sample.links.cast) and Visible(sample.links.hpBar), "wrong cast or UnitFrame hit region")
        assert(ui:SelectPart("Castbar"))
        assert(preview.frame:IsVisible() and not preview.timerSample.frame:IsVisible() and preview.paintedKind == "normal")
        assert(ui:SelectPart(part))
        assert(preview.typeButton:GetValue() == part, "sidebar did not select the timer sample")
    else
        for _, item in ipairs(preview.typeButton.values) do assert(item.value ~= part, "unsupported timer in chooser") end
    end
end
sample.links.targetPowerBar:Click("LeftButton")
assert(ui.inspectedKey == "Power" and sample.cast:IsActive() and Visible(sample.cast:Frame()) and Visible(sample.groupStrip),
    "clicking the shared UnitFrame while editing a timer failed to return to its settings")
assert(sample.scale == 2.5, "leaving the castbar parts did not scale the dummy up again")
assert(not preview.box:GetScript("OnUpdate") and not preview.root:IsActive(), "hidden detail retained its driver")
local _, selected = sample.outline:GetPoint(1)
assert(selected == sample.links.targetPowerBar, "list selection did not highlight sample power")
assert(before == H.Literal(db), "dummy navigation changed the profile")
local gloss
for _, setting in ipairs(ui.partByKey.Health.settings) do
    if setting.savedKey == "general.healthGlossEnabled" then gloss = setting break end
end
assert(gloss and ui:Reveal("all frames", "Health", gloss))
local widget = assert(ui.unitEditorWidgets[gloss.key])
local enabled = widget._msuf2CommandAction.get()
widget:Click("LeftButton")
mw:RunTimers()
assert(db.general.healthGlossEnabled == not enabled and sample.unit:Frame().MSUFSpec.health.barGloss.enabled == not enabled,
    "native inspector write did not repaint the shared dummy")
ui.listScroll:SetHeight(5000)
ui.listScroll:SetVerticalScroll(0)
ui:Paint()
local switched
for _, row in ipairs(ui.listRows) do
    if row:IsVisible() and row.hit.switch == gloss then
        row.presence:Click("LeftButton")
        switched = true
        break
    end
end
mw:RunTimers()
assert(switched and sample.unit:Frame().MSUFSpec.health.barGloss.enabled == enabled, "left switch did not repaint the dummy")
db.general.fontSize = 21
sample:Refresh()
assert(sample.unit:Frame().MSUFSpec.fontSize == 21 and db.player.fontSize == 39, "shared font edit did not reach sample")
assert(sample.groupTiles[1]:Frame().MSUFSpec.fontSize == 21 and sample.groupTiles[2]:Frame().MSUFSpec.fontSize == 21,
    "shared font edit did not reach Party / Raid sample tiles")
local sampleCast = sample.cast:Frame().castText:GetText()
local targetUI = assert(M.EditorPilot.Open("target"))
World.FireScript(ui.body, "OnHide")
targetUI.body:SetSize(1250, 540)
targetUI.inspectorPanel:SetSize(380, 470)
targetUI:Layout()
mw:RunTimers() -- R4-F: the unit preview renders once, on its requested refresh, not also while it is built
assert(not sample.host:IsVisible() and not sample.root:IsActive(), "hidden sample retained its scene")
assert(targetUI.unitBox._castScene and sampleCast == targetUI.unitBox._castScene:Frame().castText:GetText(),
    "the dummy's cast does not carry the unit preview's sample name")
if client == "Mainline" then
    assert(M.EditorPilot.Open("all frames", "GCD bar") == ui)
    local function General() return mw.env.MSUF_DB.general end
    local g = General()
    g.gcdBarDetached, g.gcdBarX, g.gcdBarY = true, 0, -180
    preview:Refresh()
    local _, origin, _, defaultX, defaultY = preview.detachedGCD:GetPoint()
    assert(origin == preview.castSlot and defaultX == 0 and defaultY == 0, "default detached GCD missed the shared cast slot")
    g.gcdBarX, g.gcdBarY = -3.49994, -356.9999
    M.SyncExternalHistoryState() -- the imported profile is the undo baseline
    local canvas = preview.timerCanvas
    canvas:SetSize(520, 360)
    preview:Refresh()
    local p, bar = assert(preview.gcdPlacement), assert(M.TimerBarPreview.EditorHandle(preview, "general.gcdBarY"))
    assert(bar == M.TimerBarPreview.EditorHandle(preview, "general.gcdBarX") and p.bar == bar)
    for _, axis in ipairs({ "X", "Y" }) do
        assert(RevealGCD(axis) and ui.inspectedSetting.savedKey == "general.gcdBar" .. axis and p.selected == bar,
            "detached GCD search did not focus the grip")
    end
    assert(Visible(preview.detachedGCD) and not Visible(preview.attachedGCD) and not preview.root:IsActive())
    local cx, cy = 250, 150
    local env = mw.env
    env.GetCursorPosition = function() return cx, cy end
    env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.ColorPickerFrame = { IsShown = function() return false end }
    p.frame.GetEffectiveScale = function(self) return .8 * self:GetScale() end
    local fire = World.FireScript
    local function Drag(dx, dy)
        fire(bar, "OnMouseDown", "LeftButton")
        fire(bar, "OnDragStart")
        assert(bar:GetScript("OnUpdate"))
        cx, cy = cx + dx * p.frame:GetEffectiveScale() * p.ratioX, cy + dy * p.frame:GetEffectiveScale() * p.ratioY
        fire(bar, "OnUpdate", .016)
    end
    local beforeDrag = M.GetHistoryState().undoCount
    Drag(0, 0)
    fire(bar, "OnDragStop")
    assert(g.gcdBarX == -3.49994 and g.gcdBarY == -356.9999 and M.GetHistoryState().undoCount == beforeDrag,
        "zero movement rewrote historical fractional GCD coordinates")
    Drag(32, 54)
    assert(g.gcdBarX == -3.49994 and g.gcdBarY == -356.9999)
    fire(bar, "OnDragStop")
    local movedX, movedY = g.gcdBarX, g.gcdBarY
    assert(math.abs(movedX - 28.5) <= .51 and math.abs(movedY + 303) <= .51)
    assert(M.GetHistoryState().undoCount == beforeDrag + 1 and M.Undo(), "GCD movement must create one undo")
    assert(General().gcdBarX == -3.49994 and General().gcdBarY == -356.9999 and M.Redo())
    assert(General().gcdBarX == movedX and General().gcdBarY == movedY)
    General().gcdBarY = -356.9999
    preview:Refresh()
    M.TimerBarPreview.FocusPlacement(bar)
    fire(canvas, "OnKeyDown", "RIGHT")
    assert(General().gcdBarX == movedX + 1 and General().gcdBarY == -356.9999, "GCD nudge changed the other axis")
    Drag(35, 40)
    fire(bar, "OnEvent", "PLAYER_REGEN_DISABLED")
    fire(bar, "OnDragStop")
    assert(General().gcdBarX == movedX + 1 and General().gcdBarY == -356.9999)
    Drag(20, 10)
    assert(ui:SelectPart("timer:breath"))
    fire(bar, "OnDragStop")
    assert(General().gcdBarX == movedX + 1 and not M.TimerBarPreview.EditorHandle(preview, "general.gcdBarX"))
    assert(ui:SelectPart("GCD bar"))
    General().gcdBarDetached = false
    preview:Refresh()
    assert(Visible(preview.attachedGCD) and not Visible(preview.detachedGCD) and not M.TimerBarPreview.EditorHandle(preview, "general.gcdBarY"))

    -- Switch actual saved profiles with an already-built inspector. The live native
    -- widgets must release gates captured while the previous profile's GCD was off.
    General().showGCDBar = false
    local originalProfile = env.MSUF_ActiveProfile or "Default"
    local historical = mw.core.ProfileFields.CopySnapshot(env.MSUF_DB)
    historical.general.showGCDBar, historical.general.gcdBarDetached = true, true
    historical.general.gcdBarWidth, historical.general.gcdBarX, historical.general.gcdBarY = 312, 615, -241
    env.MSUF_GlobalDB.profiles.HistoricalGCD = historical
    local function GCDWidget(field)
        local control = "menu2.opt.castbar.global.gcd.gcd.bar." .. field:lower()
        assert(M.EditorPilot.RevealResult("opt_castbar", { sectionId = "castbar_gcd", controlId = control,
            settingKey = "general.gcdBar" .. field }))
        return assert(ui.unitEditorWidgets[control])
    end
    local function Switch(name)
        assert(mw.core.PublicGlobals.MSUF_SwitchProfile(name))
        mw:RunTimers(20000)
        M.Theme.StopAllMenuAnimations()
    end
    assert(not GCDWidget("Detached"):IsEnabled() and not GCDWidget("Width"):IsEnabled())
    Switch("HistoricalGCD")
    local detached, width = GCDWidget("Detached"), GCDWidget("Width")
    assert(detached:IsEnabled() and width:IsEnabled() and preview.gcdFrame == preview.detachedGCD)
    assert(preview.gcdFrame:GetWidth() == 312 and General().gcdBarX == 615 and General().gcdBarY == -241)
    fire(width, "OnValueChanged", 317)
    assert(General().gcdBarWidth == 317 and preview.gcdFrame:GetWidth() == 317)
    fire(GCDWidget("Detached"), "OnClick", "LeftButton")
    assert(General().gcdBarDetached == false and General().gcdBarX == 615 and General().gcdBarY == -241)
    assert(preview.gcdFrame == preview.attachedGCD and not GCDWidget("Width"):IsEnabled())
    Switch(originalProfile)
    assert(not GCDWidget("Detached"):IsEnabled() and not GCDWidget("Width"):IsEnabled())
end
-- Frame Defaults > Frame shape: Rounded and Slanted toggles apply immediately to both live Frame Defaults
-- previews (Unitframe dummy + Party/Raid tiles, ignoring private player.frameBarShape) and clean up cleanly to Square.
do
    local defaultsUI = assert(M.EditorPilot.Open("all frames", "Frame shape"))
    mw:RunTimers()
    local s = assert(defaultsUI.sharedSample)
    local kit = assert(mw.core.RoundedSurfaceKit)
    local unitFrame = s.unit:Frame()
    local tileFrame = s.groupTiles[1]:Frame()
    db.player.frameBarShape = "SQUARE"
    db.gf_party = db.gf_party or {}
    db.gf_party.frameBarShape = "SLANTED"
    -- 1. Turn on Rounded frame texture: both unit and group sample tiles resolve to ROUNDED and activate RoundedFrames.
    local roundedRow = assert(defaultsUI.partByKey["Frame shape"].switches[1])
    local slantedRow = assert(defaultsUI.partByKey["Frame shape"].switches[2])
    assert(defaultsUI.mod.adapter.SetPresence(defaultsUI.partByKey["Frame shape"], "all frames", true, roundedRow))
    mw:RunTimers()
    assert(db.bars.roundedFramesEnabled == true and db.bars.slantedBarsEnabled == false)
    assert(mw.core.UF.Decorators.RoundedFrames.active == true, "RoundedFrames decorator did not activate on Rounded enable")
    assert(kit.RoundedFrameEnabled(unitFrame) and kit.RoundedFrameEnabled(tileFrame),
        "Frame Defaults preview did not apply ROUNDED to unit and group tiles")
    assert(unitFrame._msufRUFForcedStyle == "ROUNDED" and tileFrame._msufRUFForcedStyle == "ROUNDED",
        "Frame Defaults preview forced style must be ROUNDED")
    -- 2. Switch to Slanted bars: replaces Rounded, updates player & party frameBarShape even when party was already SLANTED.
    assert(defaultsUI.mod.adapter.SetPresence(defaultsUI.partByKey["Frame shape"], "all frames", true, slantedRow))
    mw:RunTimers()
    assert(db.bars.slantedBarsEnabled == true and db.bars.roundedFramesEnabled == false)
    assert(db.player.frameBarShape == "SLANTED", "Slanted bars did not apply to player when another frame was already SLANTED")
    local slantPath = kit.SLANTED_MASK_PATHS[kit.SlantedDirection(nil, {})]
    assert(kit.RoundedFrameEnabled(unitFrame) and kit.RoundedFrameEnabled(tileFrame),
        "Frame Defaults preview did not apply SLANTED to unit and group tiles")
    assert(kit.SurfaceMaskPath(unitFrame) == slantPath and kit.SurfaceMaskPath(tileFrame) == slantPath,
        "Frame Defaults preview did not switch mask texture to slanted")
    -- 3. Disable slantedUnitFrames only: unit dummy returns to SQUARE while Party/Raid tile stays SLANTED.
    db.bars.slantedUnitFrames = false
    mw.core.PublicGlobals.MSUF_ApplyRoundedUnitframes()
    s:Refresh()
    assert(not kit.RoundedFrameEnabled(unitFrame) and kit.RoundedFrameEnabled(tileFrame)
        and kit.SurfaceMaskPath(tileFrame) == slantPath,
        "Group tile must respect slantedGroupFrames independently of slantedUnitFrames")
    -- 4. Turn Slanted off completely: decorator deactivates and UnitScene cleans up leftover masks on the preview frames.
    db.bars.slantedUnitFrames = true
    assert(defaultsUI.mod.adapter.SetPresence(defaultsUI.partByKey["Frame shape"], "all frames", false, slantedRow))
    mw:RunTimers()
    assert(mw.core.UF.Decorators.RoundedFrames.active == false, "RoundedFrames decorator stayed active after disabling Slanted")
    assert(not kit.RoundedFrameEnabled(unitFrame) and not kit.RoundedFrameEnabled(tileFrame))
    assert(not unitFrame._msufRUF_Applied and not tileFrame._msufRUF_Applied,
        "UnitScene failed to clear rounded/slanted state when turning Frame shape off")
end
print("PASS " .. client .. ": shared dummy, single selected cast/timer, two-way navigation, unchanged profile and hidden lifecycle")
