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
World.InstallColorSelect(mw)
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
M.EditorShell.RememberMode("all")
local ui = assert(M.EditorPilot.Open("all frames"))
ui.body:SetSize(1250, 540)
ui.inspectorPanel:SetSize(380, 470)
ui:Layout()
mw:RunTimers()
-- All frames lists its steps (AF-B1): no Basics or Full list choice, and opening it leaves the frame editors' mode alone.
assert(not ui.basicButton:IsShown() and not ui.allButton:IsShown(), "All frames still offers Basics and Full list")
assert(M.EditorShell.DefaultMode() == "all", "All frames changed the frame editor mode")
M.EditorShell.RememberMode("basics")
local sample = assert(ui.sharedSample, "missing common dummy")
do
    local paints, original = 0, M.AurasPage.PaintSharedSample
    M.AurasPage.PaintSharedSample = function(...)
        paints = paints + 1
        return original(...)
    end
    sample:Refresh()
    local first = paints
    M.SelectPage("frame_defaults")
    mw:RunTimers()
    assert(first > 0 and paints == first, "returning to an unchanged visible editor repainted its sample")
    M.MarkMenuDataDirty("sample-test")
    M.SelectPage("frame_defaults")
    mw:RunTimers()
    assert(paints > first, "new data did not refresh the visible frame sample")
    M.AurasPage.PaintSharedSample = original
end
if client == "Mainline" then
    assert(ui:SelectPart("Bar animation", true))
    local preview
    -- All frames' steps carry a part's actions on their own button row (UnitEditorHomes).
    for _, button in ipairs(ui.homeActionButtons) do
        if button:IsVisible() and button.action.label == "Preview new icons" then preview = button end
    end
    assert(preview, "missing icon animation replay"):Click("LeftButton")
    for _, aura in ipairs(sample.auras) do assert(aura.bench.motionEnabled) end
    assert(H.Literal(db.auras3) == originalAuras, "replay changed aura settings")
end
assert(ui:SelectPart("Health"))
assert(not ui.scopeBadge:IsShown() and ui.headerSubtitle:GetText() == M.Tr("Unit Frames and Group Frames"), "shared health styling scope")
assert(H.Literal(db.auras3) == originalAuras, "opening shared dummy materialized private aura settings")
do
    -- A drag of the shared icon border and shadow colors repaints the dummy before the picker closes.
    local before = ui.inspectedKey
    assert(ui:SelectPart("Auras", true))
    mw:RunTimers()
    local paint, open, paints, picker = M.AurasPage.PaintSharedSample, M.Widgets.OpenColorContextPicker, 0, nil
    M.AurasPage.PaintSharedSample = function(...) paints = paints + 1 return paint(...) end
    M.Widgets.OpenColorContextPicker = function(...) picker = open(...) return picker end
    M.UnitEditorAuraRows.AppearanceActions(ui, ui.partByKey.Auras)[1].click(ui.header)
    M.Widgets.OpenColorContextPicker = open
    local dragged = 0
    for _, owner in ipairs(assert(picker, "the color picker did not open").owners) do
        if owner._msuf2ColorLabel == "Icon Border Color" or owner._msuf2ColorLabel == "Icon Shadow Color" then
            paints, dragged = 0, dragged + 1
            picker:SetOwner(owner)
            picker:Apply(.31, .42, .53)
            mw:RunTimers()
            assert(paints > 0, owner._msuf2ColorLabel .. ": a drag left the dummy unpainted")
        end
    end
    assert(dragged == 2, "the shared icon colors are missing")
    picker:Finish(true)
    mw:RunTimers()
    M.AurasPage.PaintSharedSample = paint
    assert(ui:SelectPart(before, true))
    mw:RunTimers()
    for kind, style in pairs(db.auras3.shared.appearanceIconStyles) do
        assert(style.styleBorderColor[1] == 0 and style.styleShadowColor[1] == 0, "Cancel kept a dragged color of " .. kind)
    end
end
assert(sample.host:IsVisible() and sample.root:IsActive())
local spec = assert(sample.unit:Frame().MSUFSpec)
assert(spec.enabled and spec.width == 232 and spec.fontSize ~= db.player.fontSize, "sample used a Player override")
-- Dual-Live-Preview: compact Party/Raid strip sits below the castbar and compiles purely from shared defaults.
assert(sample.groupStrip and sample.groupStrip:IsVisible(), "missing Party / Raid sample strip")
assert(sample.groupTiles and #sample.groupTiles == 2, "expected 2 Party / Raid sample tiles")
assert(sample.modeHint and sample.modeHint:IsVisible(), "missing Frame Defaults style-preview hint")
do
    local hint = sample.modeHintText:GetText()
    local saved, defaults = {}, db.general.frameDefaults
    db.general.frameDefaults = nil
    for _, entry in ipairs(M.EditorShell.Module("unitframes").adapter.ScopeTabs()) do
        local unit = db[entry.value]
        if unit then saved[unit] = { unit.portraitMode } unit.portraitMode = "OFF" end
    end
    if db.gf_party then saved[db.gf_party] = { db.gf_party.portraitMode } db.gf_party.portraitMode = "OFF" end
    db.player.portraitMode, db.target.portraitMode = "LEFT", "RIGHT"
    assert(ui:SelectPart("Portrait"))
    -- Show portrait is drawn as the portrait tiles (FrameDefaultsSteps): the frames that differ are its section's own chips,
    -- learned after a write.
    local field = assert(ui.partByKey.Portrait.settings[1])
    local tiles = assert(field.id == "portraitMode" and ui.unitEditorWidgets[field.key], "portrait toggle missing")
    assert(tiles._msuf2TileFace and tiles:GetParent(), "portrait toggle is no tile row")
    local function Chips()
        M.ApplyService.NoteWrite()
        ui:RefreshSelection()
        mw:RunTimers()
        local key, chips = M.FrameDefaultsOwn.Key(field), {}
        for _, entry in ipairs(ui.entries) do
            local name = entry.custom and entry.custom.key
            local block = name and name:find("^ownframes:") and ui.currentRows.widgets[name]
            for _, s in ipairs(block and block.same.list or {}) do
                if M.FrameDefaultsOwn.Key(s) == key then
                    for _, chip in ipairs(block.chips) do if chip:IsShown() then chips[chip.scope] = true end end
                end
            end
        end
        return chips
    end
    local chips = Chips()
    assert(chips.player and chips.target, "no visible portrait exceptions on fresh profile")
    assert(not db.general.frameDefaults, "reading the exceptions created defaults")
    db.player.portraitMode, db.target.portraitMode = "OFF", "OFF"
    chips = Chips()
    assert(not (chips.player or chips.target), "stale portrait exceptions")
    db.general.frameDefaults = { portraitMode = true }
    chips = Chips()
    assert(chips.player and chips.target, "inverse exceptions missing")
    db.general.frameDefaults = defaults
    for unit, before in pairs(saved) do unit.portraitMode = before[1] end
    Chips()
    assert(sample.modeHintText:GetText() == hint, "the Portrait step changed the shared preview's hint")
    assert(ui:SelectPart("Health") and sample.modeHintText:GetText() == hint, "portrait hint leaked to Health")
end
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
local function Try(button, value)
    button:Click("LeftButton")
    for _, row in ipairs(mw.world.widgets.frames) do
        if row._msuf2Owner == button and row._msuf2Value == value and row:IsVisible() then
            World.FireScript(row, "OnEnter")
            mw:RunTimers()
            return
        end
    end
    error("missing sample " .. value)
end
local background = M.PreviewHelpers.GetPreviewBackground()
M.PreviewHelpers.SetPreviewBackground("dark_stone")
assert(sample.host._msuf2PreviewCanvasImage:IsShown(), "the dummy ignored the chosen scene")
M.PreviewHelpers.SetPreviewBackground("studio")
assert(not sample.host._msuf2PreviewCanvasImage:IsShown(), "the dummy kept a scene after the studio background")
do
    local button = M.PreviewHelpers.EnsurePreviewBackgroundButton({}, sample.host)
    local tooltip = mw.env.GameTooltip
    mw.env.GameTooltip = nil -- this fixture has no native tooltip methods
    Try(button, "dark_stone")
    mw.env.GameTooltip = tooltip
    assert(sample.host._msuf2PreviewCanvasImage:IsShown() and M.PreviewHelpers.GetPreviewBackground() == "studio",
        "hover must paint the background without saving it")
    M.Widgets.CloseDropdown()
    assert(not sample.host._msuf2PreviewCanvasImage:IsShown(), "trial background stuck after close")
end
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
    { "hpBar", "Health" }, { "targetPowerBar", "Power" }, { "nameText", "Name" }, { "hpText", "HP Text" },
    { "body", "Health" }, { "raidTargetIcon", "Status icons" },
    { "incomingHealBar", "Absorb and heal prediction" },
    { "buff", "Auras" }, { "debuff", "Auras" }, { "playerDefensives", "Auras" },
    { "targetDots", "Auras" }, { "gf1_hpBar", "Health" }, { "gf2_nameText", "Name" }, { "cast", "Castbar" },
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
local options, german = {}, {}
setfenv(assert(loadfile(root .. "/MidnightSimpleUnitFrames/Locales/deDE.lua")), mw.env)("MidnightSimpleUnitFrames_Options", options)
options.clientLocaleLoader(german)
local function CheckSpell(row, key)
    local translated = assert(german[key], "missing deDE castbar sample: " .. key)
    assert(translated ~= key, key)
    if row == preview then
        local g, castbars = db.general, mw.core.Castbars
        local mode, cap = g.castbarSpellNameShortening, g.castbarSpellNameMaxLen
        g.castbarSpellNameShortening, g.castbarSpellNameMaxLen = 1, 30
        castbars.Config.Compile("style")
        local short = castbars.Utils.ShortenCastbarSpellName({ unit = "player" }, translated)
        assert(short ~= translated and short:sub(-3) == "...", "expected a long deDE sample: " .. key)
        g.castbarSpellNameShortening, g.castbarSpellNameMaxLen = mode, cap
        castbars.Config.Compile("style")
    end
    -- Late translations must reach the scene even if the English key was already seen.
    local dict = mw.core.L
    local previous = rawget(dict, key)
    dict[key] = "test/" .. translated
    preview:Refresh()
    assert(row.sample.name == dict[key], "untranslated castbar sample: " .. key)
    rawset(dict, key, previous)
end
CheckSpell(preview, "Glacial Spike of the Infinite Midnight Archive")
CheckSpell(preview.extraCastbars[1], "Dark Ritual")
CheckSpell(preview.extraCastbars[2], "Mind Flay")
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
preview.editorHost:SetSize(710, 540)
World.FireScript(preview.editorHost, "OnSizeChanged", 710, 540)
assert(preview.unitButton:GetWidth() >= 164, "preview unit clips Player with default game font")
Try(preview.unitButton, "target")
sample:Refresh()
assert(preview.paintedUnit == "target" and preview.unitButton:GetValue() == "player" and preview.castUnit == "player")
M.Widgets.CloseDropdown()
assert(preview.paintedUnit == "player")
Try(preview.typeButton, "Channel ticks")
sample:Refresh()
assert(preview.paintedKind == "channel" and preview.typeButton:GetValue() == "Castbar" and ui.inspectedKey == "Castbar")
M.Widgets.CloseDropdown()
assert(preview.paintedKind == "normal" and preview.part == "Castbar")
Pick(preview.unitButton, "target")
assert(preview.paintedUnit == "target" and ui.inspectedKey == "Castbar" and ui.scope == "all frames")
assert(preview.unitButton._msuf2Label:GetText() == M.Format("Preview as %s", M.Tr("Target")))
assert(not ui.scopeBadge:IsShown() and ui.headerSubtitle:GetText() == M.Tr("Unit Frames"), "preview choice changed shared castbar scope")
Pick(preview.typeButton, "Channel ticks")
assert(ui.inspectedKey == "Channel ticks" and preview.typeButton:GetValue() == "Channel ticks" and preview.paintedKind == "channel")
CheckSpell(preview, "Mind Flay: Insanity of the Devouring Void")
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
    CheckSpell(preview, "Fire Breath of the Obsidian Aspect")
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
    assert(not ui.scopeBadge:IsShown() and ui.headerSubtitle:GetText() == M.Tr("Player"), "global cooldown applies to the player")
    assert(preview.gcdFrame:IsVisible() and not preview.root:IsActive() and not preview.box:GetScript("OnUpdate"))
    local gcdSide, gcdParent, gcdAnchor, gcdX, gcdY = preview.gcdFrame:GetPoint()
    assert(castSide == gcdSide and castParent == gcdParent and castAnchor == gcdAnchor and castX == gcdX and castY == gcdY,
        "attached GCD did not replace the Player cast at its anchor")
    assert(preview.gcdFrame:GetWidth() == width and preview.gcdFrame:GetHeight() == height and not Visible(cast))
    assert(preview.gcdFrame:GetScale() == scale and scale < (135 - 8) / width,
        "attached GCD ignored the legacy icon offset in the narrow preview")
    assert(not M.TimerBarPreview.EditorHandle(preview, "general.gcdBarX"), "attached GCD acquired an independent grip")
    for _, axis in ipairs({ "X", "Y" }) do
        assert(RevealGCD(axis) and ui.inspectedSetting.savedKey == "general.gcdBarDetached" and ui.homeKey == "Castbar",
            "attached GCD search did not explain how to enable independent placement")
    end
end
-- The timers are Player's (Player > Castbar): All frames lists none, and its cast chooser offers none.
for _, id in ipairs(mw.core.TimerBars.Order) do
    local part = "timer:" .. id
    assert(not ui.partByKey[part], "All frames still lists " .. part)
    for _, item in ipairs(preview.typeButton.values) do assert(item.value ~= part, "a timer in the All frames cast chooser") end
end
assert(ui:SelectPart("Castbar") and preview.part == "Castbar" and not mw.core.TimerBars.IsPreview())
sample.links.targetPowerBar:Click("LeftButton")
assert(ui.inspectedKey == "Power" and sample.cast:IsActive() and Visible(sample.cast:Frame()) and Visible(sample.groupStrip),
    "clicking the shared UnitFrame while editing the castbar failed to return to its settings")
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
-- All frames' step rows carry no switch: the list's Gloss switch is now the heading switch of its Bar color section.
ui.listScroll:SetHeight(5000)
ui.listScroll:SetVerticalScroll(0)
ui:Paint()
for _, row in ipairs(ui.listRows) do
    assert(not (row:IsVisible() and row.presence and row.presence:IsShown()), "a step row carries a switch")
end
assert(widget.boundTo == gloss and widget:IsVisible(), "Gloss has no heading switch")
widget:Click("LeftButton")
mw:RunTimers()
assert(sample.unit:Frame().MSUFSpec.health.barGloss.enabled == enabled, "the heading switch did not repaint the dummy")
db.general.fontSize = 21
sample:Refresh()
assert(sample.unit:Frame().MSUFSpec.fontSize == 21 and db.player.fontSize == 39, "shared font edit did not reach sample")
assert(sample.groupTiles[1]:Frame().MSUFSpec.fontSize == 21 and sample.groupTiles[2]:Frame().MSUFSpec.fontSize == 21,
    "shared font edit did not reach Party / Raid sample tiles")
do
    -- The portrait stands outside the dummy's own width: showing, enlarging and hiding it fits the whole sample again.
    local rows, width, height = {}, sample.host:GetSize()
    for _, setting in ipairs(ui.partByKey.Portrait.settings) do rows[setting.id] = setting end
    local restore = M.FrameDefaults.Backup(db, rows.portraitMode)
    local function Set(id, value)
        M.EditorSpecs.RowAccess(rows[id], "all frames").set(value)
        sample:Refresh()
        local portrait = sample.unit:Frame().MSUFPortraitHolder
        return portrait and portrait:IsShown() and portrait:GetWidth() or 0
    end
    local function Fitted(portrait, label)
        local fit = math.min(2.5, (560 - 24) / (across + 2 * portrait), (600 - 44) / 204)
        assert(math.abs(sample.scale - fit) < 1e-6, label .. ": the sample is scaled " .. sample.scale .. ", its fit is " .. fit)
    end
    Set("portraitPick", "OFF")
    Fill(560, 600)
    Fitted(0, "no portrait")
    local size = Set("portraitPick", "2D")
    assert(size > 0, "the dummy shows no portrait")
    Fitted(size, "portrait shown")
    assert(Set("portraitSizeOverride", 96) == 96)
    Fitted(96, "portrait enlarged")
    Set("portraitPick", "OFF")
    Fitted(0, "portrait hidden")
    restore()
    M.ApplyService.NoteWrite()
    Fill(width, height)
end
do
    -- A word typed as Custom Text reaches the dummy and its Party / Raid tiles like every other choice of its row.
    for _, case in ipairs({ { "HP Text", "textCenter", "healthCenterCustom" }, { "Power Text", "powerTextLeft", "powerLeftCustom" } }) do
        local part, id, key = case[1], case[2], case[3]
        local row
        for _, setting in ipairs(ui.partByKey[part].settings) do if setting.id == id then row = setting end end
        local restore = M.FrameDefaults.Backup(db, row)
        M.EditorSpecs.RowAccess(row, "all frames").set("CUSTOMTEXT")
        row.writeLabel("Word")
        sample:Refresh()
        for i, scene in ipairs({ sample.unit, sample.groupTiles[1], sample.groupTiles[2] }) do
            assert(scene.spec.text[key] == "Word", id .. ": sample " .. i .. " leaves out the typed word")
        end
        if id == "textCenter" then assert(sample.unit:Frame().hpTextCenter:GetText() == "Word", "the dummy does not draw the word") end
        restore()
        M.ApplyService.NoteWrite()
        sample:Refresh()
        assert((sample.unit.spec.text[key] or "") == "", id .. ": the sample keeps a word that is gone")
    end
end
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
    assert(ui:SelectPart("Castbar"))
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
    M.SelectPage("frame_defaults")
    mw:RunTimers()
    assert(unitFrame._msufRUFForcedStyle == "SQUARE" and tileFrame._msufRUFForcedStyle == "SLANTED",
        "page rebind reused the old per-family frame shapes")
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
do
    local editor = assert(M.EditorPilot.Open("all frames"))
    local setting
    for _, row in ipairs(editor.partByKey.Castbar.settings) do
        if row.savedKey == "general.castbarShowGlow" then setting = row break end
    end
    assert(setting and editor:Reveal("all frames", "Castbar", setting), "no shared castbar glow switch")
    local widget = assert(editor.unitEditorWidgets[setting.key])
    local preview = editor.castPreview
    -- All frames' step rows carry no switch (the parts list had one): the glow row of the Castbar step's Look section is its switch.
    assert(editor.homeKey == "Castbar" and widget:IsVisible(), "the glow row is not shown in the Castbar step")
    for _, enabled in ipairs({ true, false, true }) do
        if widget._msuf2CommandAction.get() ~= enabled then widget:Click("LeftButton") end
        mw:RunTimers()
        preview.progress = .85
        preview:Animate()
        local glow = preview.frame.statusBar._msufGlowOverlay
        assert((widget:GetChecked() and true or false) == enabled and db.general.castbarShowGlow == enabled, "glow switch and saved value disagree")
        assert(glow and glow:IsVisible() == enabled and (not enabled or glow:GetAlpha() > .6), "shared glow did not follow its switch")
    end
    widget:Click("LeftButton")
    mw:RunTimers()
    assert(not widget._msuf2CommandAction.get() and not preview.frame.statusBar._msufGlowOverlay:IsShown())
end
print("PASS " .. client .. ": shared dummy, single selected cast/timer, two-way navigation, unchanged profile and hidden lifecycle")

-- Clipped preview handles must offer the covered element before opening a part.
do
    local w = mw
    local function Click(widget) World.FireScript(widget, "OnClick", "LeftButton") end
    w.env.GetCursorPosition = function() return 360, 240 end
    w.env.IsModifierKeyDown = function() return false end
    w.env.IsControlKeyDown, w.env.IsShiftKeyDown = w.env.IsModifierKeyDown, w.env.IsModifierKeyDown
    local choices, pick, anchor
    local original = M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(owner, values, _, select)
        choices, pick, anchor = values, select, owner
        return original(owner, values, _, select)
    end
    local function Test(page, top, under)
        local group, defaults = page == "party", page == "all frames"
        local ui = assert(group and M.GroupEditor.Open(page) or M.EditorPilot.Open(page))
        w:RunTimers()
        local box = group and ui.groupBox or defaults and ui.sharedSample or ui.unitBox
        local first, second
        for key, handle in pairs(box.links or box._handleList or box.handles) do
            local id = defaults and key or handle._key
            if id == top then first = handle end
            if id == under then second = handle end
            handle.GetRect = function() return (id == top or id == under) and 175 or 0, 115, 20, 20 end
            handle.GetEffectiveScale = function() return 2 end
        end
        assert(first and second and first:IsVisible() and second:IsVisible(), page)
        local previous, active = ui.inspectedKey, box._selectedHandle
        choices, pick = nil, nil
        if not defaults then
            World.FireScript(first, "OnMouseDown", "LeftButton")
            World.FireScript(first, "OnMouseUp", "LeftButton")
        end
        Click(first)
        assert(choices and #choices == 2, page .. " did not offer both targets")
        assert(ui.inspectedKey == previous and box._selectedHandle == active, page .. " navigated before choice")
        assert(choices[1].value == first and choices[2].value == second)
        anchor._msuf2DropdownFocus(choices[2])
        if not defaults then assert(second._hovering) end
        anchor._msuf2DropdownFocus(nil)
        assert(M.Widgets.IsDropdownOpen(anchor))
        M.Widgets.CloseDropdown()
        pick(choices[2].value)
        w:RunTimers()
        local expected = defaults and "Name" or group and "Debuffs" or "Name and texts"
        assert(ui.inspectedKey == expected, page .. " wrong inspector: " .. tostring(ui.inspectedKey))
        if page == "target" then assert(ui.inspectedSetting, "missing text size") end
        if not defaults then assert(box._selectedHandle == second) end
    end
    Test("target", "hpRight", "name")
    Test("party", "buff", "debuff")
    Test("all frames", "body", "nameText")
    if client == "Forever" then
        assert(M.Open("swingtimers"))
        w:RunTimers()
        local swing = assert(M.cache.swingtimers.context._msuf2SwingTimerPreview)
        local editor = M.cache.swingtimers.editorUI
        editor.body:SetSize(1350, 620)
        editor:Layout()
        w:RunTimers()
        local targets = swing.samples.main.hitTargets
        local function Hit() return 350, 230, 20, 20 end
        for _, target in ipairs({ targets.bar, targets.background, targets.borders[1], targets.borders[2] }) do
            target.GetRect, target.GetEffectiveScale = Hit, function() return 1 end
            target:Show()
        end
        choices, pick = nil, nil
        Click(targets.bar)
        assert(choices and #choices == 3, "the border must be offered once alongside the bar and background")
        M.Widgets.CloseDropdown()
        pick(targets.background)
        assert(editor.homeKey == "Background" and editor.inspectedSetting.savedKey == "swingTimers.main.backgroundTexture")
        assert(editor.unitEditorWidgets[editor.inspectedSetting.key]:IsVisible())
    end
    M.Widgets.OpenDropdown = original
end
print("PASS " .. client .. ": preview overlap picker and inspector")

-- The gesture paints contrast without editing layer visibility. Physical
-- coordinates here include UI scale, like GetCursorPosition in the client.
do
    local env, helpers = mw.env, M.PreviewHelpers
    local x, alt = 112, false
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsAltKeyDown = function() return alt end
    env.IsMouseButtonDown = function() return true end
    env.GetCursorPosition = function() return x, 110 end
    local snap = M.GetPersistentMenuStateTable("previewSnap")
    snap.off = true
    local function Exercise(group)
        local ui = group and M.GroupEditor.Open("party") or M.EditorPilot.Open("target")
        ui.body:SetSize(1250, 540)
        mw:RunTimers()
        local box = group and ui.groupBox or ui.unitBox
        box:SetSize(630, 430)
        local surface, driver = box._stage or box.canvas, box._dragFrame or box.dragFrame
        surface:SetSize(610, 360)
        local general = env.MSUF_DB.general
        local oldGuides = general.unitPreviewGuidesEnabled
        if not group then general.unitPreviewGuidesEnabled = false end
        if group then box:Refresh() else mw.core.UFPreview.Refresh(box) end
        mw:RunTimers()
        local name, icon
        for i, handle in ipairs(box._handleList or box.handles) do
            local left = 400 + i * 50
            if handle._key == (group and "nameText" or "name") then name, left = handle, 50 end
            if handle._key == (group and "buff" or "auraBuffs") then icon, left = handle, 80 end
            handle.GetRect = function() return left, 50, 12, 12 end
            handle.GetEffectiveScale = function() return 2 end
            handle._msufPreviewSnapInsetX, handle._msufPreviewSnapInsetY = 0, 0
        end
        assert(name and name:IsVisible() and icon and icon:IsVisible(), "missing sample targets")
        local region = group and icon or icon._msufAuraDragVisual
        local alpha = region:GetAlpha()
        local flags = H.Literal(box.layerVisibility)
        local function Click(button) World.FireScript(button, "OnClick", "LeftButton") end
        assert(not (box._layers or box.sidebar or box._msuf2LayersButton), "legacy Preview Layers in editor")
        local zoomIn, zoomOut = box._zoomInButton or box.zoomInButton, box._zoomOutButton or box.zoomOutButton
        local fit = box._zoomFitButton or box.zoomFitButton
        assert(zoomIn:IsVisible() and zoomOut:IsVisible() and fit:IsVisible())
        local previous = box._selectedHandle
        Click(fit)
        Click(zoomIn)
        local zoom = assert(box._manualZoom)
        Click(zoomOut)
        assert(box._manualZoom < zoom, "zoom buttons did not change scale")
        for i = 1, 10 do if zoomIn:IsEnabled() then Click(zoomIn) end end
        assert(box._manualZoom == 4 and not zoomIn:IsEnabled() and zoomOut:IsEnabled(), "zoom maximum")
        for i = 1, 10 do if zoomOut:IsEnabled() then Click(zoomOut) end end
        assert(box._manualZoom == .35 and not zoomOut:IsEnabled() and zoomIn:IsEnabled(), "zoom minimum")
        box._zoomPanX, box._zoomPanY = 15, -12
        Click(fit)
        mw:RunTimers()
        assert(not box._manualZoom and box._zoomPanX == 0 and box._zoomPanY == 0 and box._selectedHandle == previous)
        local prefs = M.GetPersistentMenuStateTable("smartPreview")
        prefs.off = true -- a retired preference must not silently disable the editor
        local function Move(dx)
            x = 112 + dx
            World.FireScript(driver, "OnUpdate", .016)
        end
        x = 112
        World.FireScript(name, "OnMouseDown", "LeftButton")
        assert(region:GetAlpha() == alpha, "press alone faded the preview")
        Move(12)
        local state = assert(box._smartPreview)
        assert(state.active == name and region:GetAlpha() < alpha and state.shown == 0, "missing contrast on drag")
        if not group then
            assert(name._selBorder and name._selBorder:IsShown(), "legacy guides flag hid the selected part")
            assert(general.unitPreviewGuidesEnabled == false, "selection changed the profile")
            general.unitPreviewGuidesEnabled = oldGuides
        end
        alt = true
        Move(12)
        assert(region:GetAlpha() == alpha, "Alt did not restore the layer at rest")
        assert(state.hintText:GetText() == M.Tr("Free movement, full visibility"), "Alt feedback")
        alt = false
        Move(39)
        assert(region:GetAlpha() == alpha and state.shown == 1, "collision did not reveal its target")
        assert(state.hintText:GetText():find(M.Tr("Name"), 1, true) and state.hintText:GetText():find(M.Tr("Buffs"), 1, true),
            "missing active part or overlap target: " .. state.hintText:GetText())
        Move(30)
        assert(region:GetAlpha() == alpha and state.shown == 0, "edge hysteresis")
        Move(12)
        assert(region:GetAlpha() < alpha, "cleared collision kept the target lit")
        World.FireScript(name, "OnMouseUp", "LeftButton")
        mw:RunTimers()
        assert(not state.active and state.shown == 0 and not state.hint:IsShown())
        assert(region:GetAlpha() == alpha and flags == H.Literal(box.layerVisibility), "release changed a layer")
        helpers.SmartPreview.Pin(box, "buff", true)
        helpers.SmartPreview.Begin(box, surface, name, { name, icon })
        helpers.SmartPreview.Update(box, 10, 0)
        assert(region:GetAlpha() == alpha, "pinned visibility was lost")
        helpers.SmartPreview.Pin(box, "buff", false)
        helpers.SmartPreview.End(box)
        if group then
            -- Three simultaneous samples would otherwise light up the
            -- entire stack. A fourth, manually pinned icon stays independent.
            local function Effect(key, offset)
                local effect = env.CreateFrame("Frame", nil, surface)
                effect._previewLayerKey = key
                effect.GetRect = function() return 80 + offset, 50, 12, 12 end
                effect.GetEffectiveScale = function() return 2 end
                effect:SetAlpha(.75)
                return effect
            end
            local one, two, pin = Effect("status", 4), Effect("external", 8), Effect("si", 0)
            local base = one:GetAlpha()
            local smart = helpers.SmartPreview
            smart.Pin(box, "si", true)
            smart.Begin(box, surface, name, { name, icon, one, two, pin }, nil, nil, function(h) return h._previewLayerKey end)
            smart.Update(box, 60, 0)
            assert(state.focus and state.focus.handle == icon and state.shown == 2)
            assert(state.hintText:GetText():find("+3", 1, true), "overlap count missed a pinned target")
            assert(one:GetAlpha() < base and two:GetAlpha() < base and pin:GetAlpha() == base)
            smart.Update(box, 68, 0)
            assert(state.focus.handle == one and one:GetAlpha() == base and region:GetAlpha() < alpha)
            two:SetAlpha(base)
            smart.Repaint(box)
            assert(two:GetAlpha() < base, "repaint lost crowd contrast")
            alt = true
            smart.Update(box, 68, 0)
            assert(not state.focus and one:GetAlpha() == base and two:GetAlpha() == base and region:GetAlpha() == alpha)
            alt = false
            smart.Update(box, 60, 0)
            smart.End(box)
            smart.Pin(box, "si", false)
            assert(not state.focus and one:GetAlpha() == base and two:GetAlpha() == base and region:GetAlpha() == alpha)
            one:Hide() two:Hide() pin:Hide()
            M.gfPreviewSoloLayer = "text"
            helpers.SmartPreview.Begin(box, surface, name, { name, icon })
            assert(state.active and M.gfPreviewSoloLayer == "text", "foreign solo layer suppressed Smart Preview")
            helpers.SmartPreview.End(box)
            M.gfPreviewSoloLayer = nil
        end
        local label = {
            IsVisible = function() return true end, GetEffectiveScale = function() return 2 end,
            GetRect = function() return 10, 20, 100, 30 end,
            _msufEngineVisual = { GetStringWidth = function() return 18 end, GetJustifyH = function() return "RIGHT" end },
        }
        local left, _, right = helpers.PreviewRect(label)
        assert(left == 202 and right == 220 and helpers.PreviewRect(label, true) == 20,
            "a status label used its entire click target for collisions")
        assert(prefs.off == true, "editor overwrote the preference of an independent preview")
        prefs.off = nil
        local smart = helpers.SmartPreview
        smart.Begin(box, surface, name, { name, icon })
        smart.Update(box, 12, 0)
        World.FireScript(box, "OnHide")
        assert(not state.active and region:GetAlpha() == alpha and flags == H.Literal(box.layerVisibility))
    end
    Exercise(true)
    Exercise(false)
end
print("PASS " .. client .. ": smart preview motion, overlap, zoom and restoration")

-- WoW can keep sending every event to the top button after a different
-- part was picked. Give the fixture overlapping hit rectangles, then drive
-- the real press, drag, release and trailing button click in both directions.
do
    local x, y = 110, 110
    local env = mw.env
    env.GetCursorPosition = function() return x, y end
    env.IsModifierKeyDown = function() return false end
    env.IsAltKeyDown = function() return false end
    env.IsControlKeyDown = function() return false end
    env.IsShiftKeyDown = function() return false end
    local original = M.Widgets.OpenDropdown
    local choose
    M.Widgets.OpenDropdown = function(owner, rows, current, action)
        choose = action
        return original(owner, rows, current, action)
    end
    local function Fire(handle, event, down) World.FireScript(handle, event, "LeftButton", down) end
    local function Exercise(group)
        db.target.texLayerEnabled = true
        local ui = group and M.GroupEditor.Open("party") or M.EditorPilot.Open("target")
        ui.body:SetSize(1250, 540)
        mw:RunTimers()
        local box = group and ui.groupBox or ui.unitBox
        local surface, driver = box._stage or box.canvas, box._dragFrame or box.dragFrame
        box:SetSize(630, 430)
        surface:SetSize(610, 360)
        if group then box:Refresh() else mw.core.UFPreview.Refresh(box) end
        mw:RunTimers()
        local top, under
        for i, h in pairs(box._handleList or box.handles) do
            local left = 400 + i * 50
            if h._key == (group and "hpTextCenter" or "texLayer") then top, left = h, 45 end
            if h._key == (group and "nameText" or "statusIncomingRes") then under, left = h, 50 end
            h.GetRect = function() return left, 50, 16, 16 end
            h.GetEffectiveScale = function() return 2 end
            h._msufPreviewSnapInsetX, h._msufPreviewSnapInsetY = 0, 0
        end
        assert(top and top:IsVisible() and under and under:IsVisible(), "missing stacked controls")
        local function Pick(source, target)
            x, y, choose = 110, 110, nil
            Fire(source, "OnMouseDown")
            Fire(source, "OnClick", true)
            x = x + 1
            World.FireScript(driver, "OnUpdate", .016)
            Fire(source, "OnMouseUp")
            Fire(source, "OnClick", false)
            assert(choose, "stationary click must offer the stack")
            M.Widgets.CloseDropdown()
            choose(target)
            mw:RunTimers()
            assert(box._selectedHandle == target and box._msuf2PickedDrag == target, target._key)
        end
        local function Read(h)
            if not group then return mw.core.UFPreviewSelection.ReadOffsets(h) end
            local a, b = M.TextSlotOffsetKeys(h._cfgTextKind, h._cfgTextSlot)
            local c = M.GroupPreviewModel.Conf("party")
            return c[a] or 0, c[b] or 0
        end
        local function Drag(source, target, dx, dy)
            local bx, by = Read(source)
            local ax, ay = Read(target)
            local texture = not group and box.mock.texLayers[1]
            local alpha = texture and texture:GetAlpha()
            Fire(source, "OnMouseDown")
            Fire(source, "OnClick", true)
            Fire(source, "OnDragStart")
            assert(driver._handle == target, "top control stole " .. target._key)
            local scale = group and (target._previewScale or box._mock._previewScale) * box._mock:GetEffectiveScale()
                or box._mockEffectiveScale * surface:GetEffectiveScale()
            x, y = x + dx * scale, y + dy * scale
            World.FireScript(driver, "OnUpdate", .016)
            local hint = box._smartPreview.hintText:GetText()
            assert(hint:find(box._msuf2PickedLabel, 1, true) and not hint:find(M.PreviewHelpers.PreviewStackHint(), 1, true),
                "drag hint did not name the chosen part")
            if texture and target == under then assert(texture:GetAlpha() < alpha, "texture obscures selected icon") end
            Fire(source, "OnDragStop")
            Fire(source, "OnMouseUp")
            Fire(source, "OnClick", false)
            mw:RunTimers()
            assert(not driver._handle and not box._msuf2PickedDrag and box._selectedHandle == target, "stale drag ownership")
            if texture then assert(texture:GetAlpha() == alpha, "texture contrast leaked") end
            local sx, sy = Read(source)
            local tx, ty = Read(target)
            assert(bx == sx and by == sy, "also moved " .. source._key)
            assert(tx == ax + dx and ty == ay + dy, "wrong final offsets for " .. target._key .. " " .. tx .. " " .. ty)
        end
        Pick(top, under)
        if group then
            under._locked = true
            Fire(top, "OnMouseDown")
            assert(driver._handle == under and not under._dragging and not top._dragging, "locked part moved a neighbour")
            Fire(top, "OnDragStop")
            Fire(top, "OnMouseUp")
            Fire(top, "OnClick", false)
            assert(not driver._handle and box._selectedHandle == under)
            under._locked = false
        end
        Pick(top, under)
        Drag(top, under, 10, 7)
        if not group then
            -- A status icon expands the fit bounds without leaving the canvas.
            -- Other elements, notably the castbar, must stay where they were.
            mw.core.UFPreviewZoomPan.SetZoom(box, nil)
            mw:RunTimers()
            local function View()
                local _, _, _, cx, cy = box.mock.cast:GetPoint(1)
                return H.Literal({ box._mockScale, box._mockBaseOffsetX, box._mockBaseOffsetY, cx, cy,
                    db.general.castbarTargetOffsetX, db.general.castbarTargetOffsetY })
            end
            Pick(top, under)
            local view = View()
            Drag(top, under, 64, 62)
            mw.core.UFPreview.Refresh(box)
            assert(View() == view, "releasing a visible icon shifted the castbar " .. view .. " => " .. View())
            mw.core.UFPreviewZoomPan.SetZoom(box, nil)
            mw:RunTimers()
            assert(not box._releasedView, "explicit Fit did not release drag view")
        end
        Pick(under, top)
        Drag(under, top, -11, 8)
    end
    Exercise(false)
    Exercise(true)
    M.Widgets.OpenDropdown = original
end
print("PASS " .. client .. ": explicit overlap choice owns one drag")

-- Press the moving visual, then release after its animation advanced. Use
-- the real editor, native click sequence and controlled screen coordinates.
do
    local x, y = 0, 0
    local w = World.Open(root, client, {
        beforeCore = function(fixture)
            World.InstallNativeUnitInputs(fixture)
            fixture.env.GetCursorPosition = function() return x, y end
            fixture.env.IsMouseButtonDown = function() return true end
            local function Released() return false end
            fixture.env.IsAltKeyDown, fixture.env.IsShiftKeyDown = Released, Released
            fixture.env.IsControlKeyDown, fixture.env.IsModifierKeyDown = Released, Released
        end,
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    })
    local menu, core, config = w.M, w.core, w.env.MSUF_DB
    assert(menu.Open("home") ~= false)
    w:RunTimers()
    local function Rect(region, l, b, width, height)
        region.GetRect = function(self)
            local s = self:GetEffectiveScale()
            return l / s, b / s, width / s, height / s
        end
    end
    local function Click(button, cx, cy, during)
        x, y = cx, cy
        World.FireScript(button, "OnMouseDown", "LeftButton")
        World.FireScript(button, "OnClick", "LeftButton", true)
        if during then during() end
        World.FireScript(button, "OnMouseUp", "LeftButton")
        World.FireScript(button, "OnClick", "LeftButton", false)
        w:RunTimers()
    end
    local function Expect(editor, key)
        local setting = editor.inspectedSetting
        assert(setting and setting.savedKey == key, key .. " expected, got " .. tostring(setting and setting.savedKey))
    end
    config.general.castbarShowSpark = true
    local function Exercise(group)
        local conf = group and config.gf_party or config.target
        conf.enabled, conf.portraitMode, conf.portraitBorderStyle, conf.portraitShape = true, "LEFT", "SOLID", "CIRCLE"
        -- A compact sample suppresses the stack beside the centered timer. Exercise two separate, visible targets.
        if group then conf.auras.buff.size = 22 end
        core.GF.InvalidateConfCache()
        local editor = assert(group and menu.GroupEditor.Open("party") or menu.EditorPilot.Open("target"))
        editor.body:SetSize(1250, 540)
        editor:Layout()
        w:RunTimers()
        local box = group and editor.groupBox or editor.unitBox
        box:SetSize(630, 430)
        local canvas = box._stage or box.canvas
        canvas:SetSize(610, 360)
        if group then box:Refresh() else core.UFPreview.Refresh(box) end
        w:RunTimers()
        local frame = group and box._mock._cell or box._unitScene.frame
        for i, handle in pairs(box._handleList or box.handles) do Rect(handle, 810 + 40 * i, 400, 12, 12) end
        local portrait = group and box._handles.portrait or box.handlePortrait
        Rect(portrait, 120, 125, 50, 50)
        Rect(frame.MSUFPortraitHolder, 120, 125, 50, 50)
        assert(not menu.EditorPreview.DetailAt(box, portrait, 145, 150), "portrait centre is not its border")
        assert(not menu.EditorPreview.DetailAt(box, portrait, 121, 126), "empty corner counted as a ring")
        Click(portrait, 168, 150)
        Expect(editor, (group and "gf_party" or "target") .. ".portraitBorderStyle")
        local buffs = group and box._handles.buff or box.handleAuraBuffs
        local icon = frame._msufGFFrameAuraPreviews[1]
        assert((icon._timer:GetText() or "") ~= "" and (icon._stack:GetText() or "") ~= "", "missing timer or stack text")
        Rect(buffs, 110, 85, 40, 30)
        Rect(icon._timer, 123, 89, 13, 16)
        Rect(icon._stack, 105, 82, 12, 11)
        Click(buffs, 129, 97)
        Expect(editor, group and "gf_party.auras.buff.cooldownSize" or "auras3.perUnit.target.layout.buffCooldownTextSize")
        Click(buffs, 111, 87)
        Expect(editor, group and "gf_party.auras.buff.stackSize" or "auras3.perUnit.target.layout.buffStackTextSize")
        return box
    end
    Exercise(true)
    local box = Exercise(false)
    local cast = box._castScene:Frame()
    Rect(box.handleCastbar, 100, 100, 200, 30)
    Rect(cast.spark, 155, 100, 10, 30)
    Rect(cast.statusBar, 100, 100, 200, 30)
    Rect(cast.statusBar:GetStatusBarTexture(), 100, 100, 60, 30)
    Click(box.handleCastbar, 161, 114, function() Rect(cast.spark, 200, 100, 10, 30) end)
    local shared = menu.cache.frame_defaults.editorUI
    Expect(shared, "general.castbarShowSpark")
    assert(menu.GoBackPage())
    w:RunTimers()
    assert(menu.activeKey == "uf_editor" and menu.EditorPreview.Attached(box, "target"))
    Click(box.handlePortrait, 168, 150)
    Expect(menu.cache.uf_editor.editorUI, "target.portraitBorderStyle")
    Rect(cast.spark, 155, 100, 10, 30)
    Click(box.handleCastbar, 161, 114)
    assert(menu.activeKey == "frame_defaults")
    Expect(shared, "general.castbarShowSpark")
    local bar = shared.castPreview.frame
    local button = assert(bar._msuf2DetailButton)
    Rect(bar.statusBar, 100, 100, 200, 30)
    Rect(bar.statusBar:GetStatusBarTexture(), 100, 100, 100, 30)
    Rect(bar.spark, 150, 100, 14, 24)
    Click(button, 137, 115)
    Expect(shared, "general.castbarTexture")
    Click(button, 246, 115)
    Expect(shared, "general.castbarBackgroundTexture")
    Click(button, 157, 112, function() Rect(bar.spark, 180, 100, 14, 24) end)
    Expect(shared, "general.castbarShowSpark")
    assert(shared:SelectPart("Auras", true))
    w:RunTimers()
    local sample = shared.sharedSample
    for _, link in pairs(sample.links) do Rect(link, 871, 402, 30, 30) end
    Rect(sample.links.buff, 100, 100, 100, 34)
    local aura = sample.auras[1].bench.buttons[1]
    Rect(aura.Count, 106, 108, 10, 12)
    Click(sample.links.buff, 116, 114)
    Expect(shared, "general.frameDefaults.stackTextSize")
    -- The centre of the sample portrait opens its type tiles, the edge its shape.
    local pick
    for _, field in ipairs(shared.partByKey.Portrait.settings) do if field.id == "portraitPick" then pick = field end end
    shared.body:SetSize(1250, 540)
    shared.inspectorPanel:SetSize(380, 470)
    shared:Layout()
    assert(shared:Reveal("all frames", "Portrait", assert(pick, "All frames has no portrait type tiles")))
    w:RunTimers()
    shared.unitEditorWidgets[pick.key]._msuf2CommandAction.set("2D")
    w:RunTimers()
    for _, link in pairs(sample.links) do Rect(link, 871, 402, 30, 30) end
    local portrait = assert(sample.links.MSUFPortraitHolder)
    Rect(portrait, 100, 100, 40, 40)
    Rect(portrait.visual, 100, 100, 40, 40)
    for _, hit in ipairs({ { 120, "portraitPick" }, { 101, "portraitShape" } }) do
        assert(shared:SelectPart("Health", true))
        w:RunTimers()
        Click(portrait, hit[1], 120)
        local setting = shared.inspectedSetting
        assert(shared.inspectedKey == "Portrait" and setting and setting.id == hit[2],
            hit[2] .. " expected, got " .. tostring(setting and setting.id))
    end
end
-- The menu paints directly from a private choice. Exercise inherited texture ownership,
-- row-to-row movement, leaving, closing before the deferred paint and a real pick.
do
    local test = World.Open(root, client, {
        beforeCore = function(world) World.InstallNativeUnitInputs(world) end,
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    })
    local menu, profile = test.M, test.env.MSUF_DB
    test.world.widgets.Methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    profile.gf_party.enabled, profile.target.texLayerEnabled = true, true
    assert(menu.Open("home"))
    test:RunTimers()
    menu.EditorShell.RememberMode("all")
    for _, group in ipairs({ false, true }) do
        local editor = assert(group and menu.GroupEditor.Open("party") or menu.EditorPilot.Open("target"))
        editor.body:SetSize(1250, 540)
        editor.inspectorPanel:SetSize(380, 470)
        editor:Layout()
        test:RunTimers()
        editor:SelectPart("Health", true)
        test:RunTimers()
        local function OpenControl(ed, scopeName, controlId)
            local partKey, found
            for key, part in pairs(ed.partByKey) do
                for _, field in ipairs(part.settings) do
                    if field.control == controlId or field.key == controlId or field.savedKey == controlId then
                        partKey, found = key, field
                        break
                    end
                end
                if found then break end
            end
            assert(found, "missing setting " .. controlId)
            assert(ed:Reveal(scopeName, partKey, found), "reveal failed for " .. controlId)
            test:RunTimers()
            return assert(ed.unitEditorWidgets[found.key], "missing widget " .. found.key)
        end
        local field = OpenControl(editor, editor.scope, group and "menu2.opt.bars.global.textures.foreground"
            or "menu2.uf_target.unit.basics.health_texture")
        assert(field:IsVisible() and editor.homeKey == "Health bar", "wrong texture home")
        local box = group and editor.groupBox or editor.unitBox
        local function Sample()
            return group and box._scene:Group("party"):Frames()[1] or box._unitScene:Frame()
        end
        local function Texture() return Sample().MSUFSpec.health.texture end
        local section = group and profile.gf_party or profile.target
        local saved, original, current = H.Literal(section), Texture(), field:GetValue()
        field:Click("LeftButton")
        local function Choices(owner)
            local first
            for _, row in ipairs(test.world.widgets.frames) do
                local value = row._msuf2Value
                if row._msuf2Owner == owner and row:IsVisible() and value and value ~= owner:GetValue() and value ~= "" then
                    if first then return first, row end
                    first = row
                end
            end
            return first
        end
        local first, second = Choices(field)
        assert(first and second)
        World.FireScript(first, "OnEnter")
        test:RunTimers()
        local tried = Texture()
        assert(tried ~= original and current == field:GetValue(), "hover must change just the scene")
        World.FireScript(first, "OnLeave")
        World.FireScript(second, "OnEnter")
        test:RunTimers()
        assert(tried ~= Texture() and saved == H.Literal(section), "moving between textures changed the profile")
        World.FireScript(second, "OnLeave")
        test:RunTimers()
        assert(Texture() == original and not box._msuf2ChoiceProfile, "leave did not restore texture")
        World.FireScript(first, "OnEnter")
        menu.Widgets.CloseDropdown(true)
        test:RunTimers()
        assert(Texture() == original and saved == H.Literal(section), "late hover after closing")
        field:Click("LeftButton")
        World.FireScript(first, "OnEnter")
        test:RunTimers()
        first:Click("LeftButton")
        menu.Widgets.CloseDropdown(true)
        test:RunTimers()
        assert(Texture() == tried and saved ~= H.Literal(section) and not box._msuf2ChoiceProfile, "pick did not persist")

        local function TryTexture(part, id, read)
            editor:SelectPart(part, true)
            test:RunTimers()
            local control = assert(editor.unitEditorWidgets[id], id)
            control:Click("LeftButton")
            local row = assert(Choices(control), id)
            local value, before = read(Sample()), H.Literal(section)
            World.FireScript(row, "OnEnter")
            test:RunTimers()
            assert(value ~= read(Sample()) and before == H.Literal(section), "hover failed for " .. id)
            menu.Widgets.CloseDropdown(true)
            test:RunTimers()
            assert(value == read(Sample()) and before == H.Literal(section), "close failed for " .. id)
        end
        local function FindOption(owner, wantValue)
            for _, row in ipairs(test.world.widgets.frames) do
                if row._msuf2Owner == owner and row:IsVisible() then
                    if wantValue ~= nil then
                        if row._msuf2Value == wantValue then return row end
                    elseif row._msuf2Value and row._msuf2Value ~= owner:GetValue() and row._msuf2Value ~= "" then
                        return row
                    end
                end
            end
        end
        if group then
            TryTexture("Absorb (negative)", "menu2.opt.bars.global.absorb.negative.texture",
                function(frame) return frame.MSUFSpec.prediction.healAbsorbTexture end)
            -- Group Name format writes nameFormat (and length fields), not nameClipSide.
            local fmt = OpenControl(editor, editor.scope, "menu2.opt.fonts.global.name.shortening.format")
            fmt:Click("LeftButton")
            local cutRow = assert(FindOption(fmt, "CUT"), "group name format CUT option missing")
            local beforeFmt, beforeSaved = Sample().MSUFSpec.text.nameFormat, H.Literal(section)
            World.FireScript(cutRow, "OnEnter")
            test:RunTimers()
            assert(Sample().MSUFSpec.text.nameFormat == "CUT" and beforeSaved == H.Literal(section),
                "hovering CUT on group name format did not preview CUT")
            menu.Widgets.CloseDropdown(true)
            test:RunTimers()
            assert(Sample().MSUFSpec.text.nameFormat == beforeFmt and beforeSaved == H.Literal(section),
                "closing group name format did not restore preview")
            -- Beside a Full name of the group's own, the hover names the length and the side the click then gives.
            local general, conf = profile.general, profile.gf_party
            local before = { general.nameFormat, general.shortenNameMaxChars, general.shortenNameClipSide, profile.shortenNames }
            general.nameFormat, general.shortenNameMaxChars, general.shortenNameClipSide, profile.shortenNames = "CUT", 12, "LEFT", true
            conf.fontStyle, conf.nameFormat, conf.nameMaxChars, conf.nameClipSide = { nameFormat = true }, "FULL", 0, "RIGHT"
            menu.SyncExternalHistoryState()
            editor:RefreshSelection()
            test:RunTimers()
            local function Limit()
                local text = Sample().MSUFSpec.text
                return text.nameFormat .. " " .. text.nameShortenMax .. " " .. text.nameShortenSide
            end
            fmt = OpenControl(editor, editor.scope, "menu2.opt.fonts.global.name.shortening.format")
            fmt:Click("LeftButton")
            cutRow = assert(FindOption(fmt, "CUT"), "group name format CUT option missing")
            World.FireScript(cutRow, "OnEnter")
            test:RunTimers()
            local hovered = Limit()
            cutRow:Click("LeftButton")
            menu.Widgets.CloseDropdown(true)
            test:RunTimers()
            assert(hovered == "CUT 12 LEFT" and Limit() == hovered,
                "group name format shows " .. hovered .. " on hover and " .. Limit() .. " after the click")
            general.nameFormat, general.shortenNameMaxChars, general.shortenNameClipSide, profile.shortenNames = unpack(before, 1, 4)
            menu.SyncExternalHistoryState()
        else
            TryTexture("Absorb and heal prediction", "menu2.opt.bars.global.absorb.positive.texture",
                function(frame) return frame.MSUFSpec.prediction.absorbTexture end)
            TryTexture("Texture layer", "menu2.uf_target.unit.texture_layer.texture",
                function(frame) return frame._msufTexLayers[1].tex:GetTexture() end)
            -- Power text color maps RESOURCE -> boolean colorPowerTextByType.
            local pcol = OpenControl(editor, "target", "menu2.opt.fonts.global.colors.color.power.text.by.type")
            pcol:Click("LeftButton")
            local resRow = assert(FindOption(pcol, "RESOURCE"), "power text RESOURCE option missing")
            local beforePow, beforePowSaved = Sample().MSUFSpec.text.powerColorByType, H.Literal(section)
            World.FireScript(resRow, "OnEnter")
            test:RunTimers()
            assert(Sample().MSUFSpec.text.powerColorByType == true and beforePowSaved == H.Literal(section),
                "hovering RESOURCE on power text color did not preview resource color")
            menu.Widgets.CloseDropdown(true)
            test:RunTimers()
            assert(Sample().MSUFSpec.text.powerColorByType == beforePow and beforePowSaved == H.Literal(section),
                "closing power text color did not restore preview")
            local function PickPower(legacy, owner, mode, current)
                local conf = menu.EnsureDB().target
                local style, override = conf.fontStyle, conf.fontOverride
                local old, key = conf.powerTextColorByType, conf.colorPowerTextByType
                conf.fontOverride, conf.fontStyle = true, { powerTextColorByType = owner }
                conf.powerTextColorByType, conf.colorPowerTextByType = legacy, current
                menu.SyncExternalHistoryState()
                editor:RefreshSelection()
                test.core.UFPreview.Refresh(box, "EDITOR_CHOICE")
                test:RunTimers()
                local widget = OpenControl(editor, "target", "menu2.opt.fonts.global.colors.color.power.text.by.type")
                local initial = Sample().MSUFSpec.text.powerColorByType
                local selection = menu.GlobalPage.FontTextColorModeGetFor("target", "power")
                assert(initial ~= (mode == "RESOURCE") and initial == (selection == "RESOURCE"), "power text reader disagrees with frame")
                local saved = H.Literal(conf)
                widget:Click("LeftButton")
                local item = assert(FindOption(widget, mode), mode)
                World.FireScript(item, "OnEnter")
                test:RunTimers()
                local hovered = Sample().MSUFSpec.text.powerColorByType
                assert(hovered == (mode == "RESOURCE") and saved == H.Literal(conf), mode .. " hover changed saved settings or missed its color")
                local draft = assert(box._msuf2ChoiceProfile.target)
                assert(draft.fontStyle.powerTextColorByType == owner, "hover claimed the legacy alias")
                if owner == false or legacy == nil then assert(draft.powerTextColorByType == legacy, "hover changed an unused alias") end
                item:Click("LeftButton")
                menu.Widgets.CloseDropdown(true)
                test:RunTimers()
                local clicked = Sample().MSUFSpec.text.powerColorByType
                assert(not box._msuf2ChoiceProfile and clicked == hovered, mode .. " click disagrees with hover: " .. tostring(clicked))
                assert(conf.colorPowerTextByType == clicked and widget:GetValue() == mode, "power text selection disagrees with the frame")
                if legacy ~= nil and owner ~= false then
                    assert(conf.powerTextColorByType == clicked, "owned power text alias is stale")
                    assert(menu.ControlSchema.MatchesWrite(widget._msuf2ControlSchema, "target.powerTextColorByType"), "alias write undeclared")
                else
                    assert(conf.powerTextColorByType == legacy and conf.fontStyle.powerTextColorByType == owner, "claimed an unused alias")
                end
                assert(menu.Undo(), "power text choice has no undo")
                test:RunTimers()
                conf = menu.EnsureDB().target
                assert(conf.powerTextColorByType == legacy and conf.colorPowerTextByType == current, "undo lost previous power colors")
                assert((conf.fontStyle and conf.fontStyle.powerTextColorByType) == owner, "undo lost previous alias ownership")
                assert(Sample().MSUFSpec.text.powerColorByType == initial, "undo left the picked power text color on the frame")
                conf.fontOverride, conf.fontStyle = override, style
                conf.powerTextColorByType, conf.colorPowerTextByType = old, key
            end
            PickPower(false, nil, "RESOURCE", false)
            PickPower(false, nil, "RESOURCE")
            PickPower(true, true, "DEFAULT", false)
            PickPower(false, false, "RESOURCE", false)
            PickPower(nil, nil, "RESOURCE", false)
            -- Health text mode preserves +ABSORB on hover when the slot currently displays absorb.
            profile.target.textRight = "CURPERCENTABSORB"
            local hmode = OpenControl(editor, "target", "target.textRight")
            hmode:Click("LeftButton")
            local curRow = assert(FindOption(hmode, "CURRENT"), "health text CURRENT option missing")
            local beforeModeSaved = H.Literal(section)
            World.FireScript(curRow, "OnEnter")
            test:RunTimers()
            assert(Sample().MSUFSpec.text.healthRight == "CURRENTABSORB" and beforeModeSaved == H.Literal(section),
                "hovering CURRENT on absorb-enabled health text lost +ABSORB: " .. tostring(Sample().MSUFSpec.text.healthRight))
            menu.Widgets.CloseDropdown(true)
            test:RunTimers()
            assert(Sample().MSUFSpec.text.healthRight == "CURPERCENTABSORB", "closing health mode did not restore preview")
        end
    end
    -- All frames: Player name color (CLASS) and Global font preview their mapped fields on hover.
    local shared = assert(menu.EditorPilot.Open("all frames"))
    shared.body:SetSize(1250, 540)
    shared.inspectorPanel:SetSize(380, 470)
    shared:Layout()
    test:RunTimers()
    local function SharedSampleFrame() return shared.sharedSample.unit:Frame() end
    local function OpenSharedControl(controlId)
        local partKey, found
        for key, part in pairs(shared.partByKey) do
            for _, field in ipairs(part.settings) do
                if field.control == controlId or field.key == controlId then
                    partKey, found = key, field
                    break
                end
            end
            if found then break end
        end
        assert(found, "missing shared setting " .. controlId)
        assert(shared:Reveal("all frames", partKey, found), "shared reveal failed for " .. controlId)
        test:RunTimers()
        return assert(shared.unitEditorWidgets[found.key], "missing shared widget " .. found.key)
    end
    local function FindOption(owner, wantValue)
        for _, row in ipairs(test.world.widgets.frames) do
            if row._msuf2Owner == owner and row:IsVisible() then
                if wantValue ~= nil then
                    if row._msuf2Value == wantValue then return row end
                elseif row._msuf2Value and row._msuf2Value ~= owner:GetValue() and row._msuf2Value ~= "" then
                    return row
                end
            end
        end
    end
    profile.general.nameClassColor, profile.general.nameColorMode = false, "DEFAULT"
    local nameCol = OpenSharedControl("menu2.opt.fonts.global.colors.player.name")
    nameCol:Click("LeftButton")
    local classRow = assert(FindOption(nameCol, "CLASS"), "All frames CLASS option missing")
    local savedGen = H.Literal(profile.general)
    World.FireScript(classRow, "OnEnter")
    test:RunTimers()
    assert(SharedSampleFrame().MSUFSpec.text.nameClassColor == true and profile.general.nameClassColor == false
        and savedGen == H.Literal(profile.general), "hovering CLASS in All frames did not preview class name color")
    World.FireScript(classRow, "OnLeave")
    test:RunTimers()
    assert(SharedSampleFrame().MSUFSpec.text.nameClassColor == false, "leaving CLASS did not restore name color")
    World.FireScript(classRow, "OnEnter")
    test:RunTimers()
    classRow:Click("LeftButton")
    menu.Widgets.CloseDropdown(true)
    test:RunTimers()
    assert(SharedSampleFrame().MSUFSpec.text.nameClassColor == true and profile.general.nameClassColor == true,
        "clicking CLASS did not persist class name color")

    local fontRow = OpenSharedControl("menu2.opt.fonts.global.font.family")
    local origFont, origFontKey = SharedSampleFrame().MSUFSpec.font, profile.general.fontKey
    fontRow:Click("LeftButton")
    local otherFont = assert(FindOption(fontRow), "All frames alternate font option missing")
    World.FireScript(otherFont, "OnEnter")
    test:RunTimers()
    local hoveredFont = SharedSampleFrame().MSUFSpec.font
    assert(hoveredFont ~= origFont and profile.general.fontKey == origFontKey,
        "hovering a Global Font did not update the sample font")
    menu.Widgets.CloseDropdown(true)
    test:RunTimers()
    assert(SharedSampleFrame().MSUFSpec.font == origFont and profile.general.fontKey == origFontKey,
        "closing Global Font did not restore the sample font")
end
print("PASS " .. client .. ": painted borders, aura labels and moving castbar details")

-- What the open step's rows show, the sample shows: also a value nobody saved for All frames (a row then reads what most frames use).
do
    local w = World.Open(root, client, {
        beforeCore = function(fixture)
            World.InstallNativeUnitInputs(fixture)
            fixture.env.GetCurrentKeyBoardFocus = function() return nil end
        end,
        clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
    })
    local menu, profile = w.M, w.env.MSUF_DB
    for key, conf in pairs(profile) do
        if type(conf) == "table" and (conf.showPowerText ~= nil or conf.showPower ~= nil) then conf.showPowerText, conf.showPower = false, false end
    end
    menu.ApplyService.NoteWrite()
    local editor = assert(menu.EditorPilot.Open("all frames"))
    editor.body:SetSize(1250, 540)
    editor.inspectorPanel:SetSize(380, 470)
    editor:Layout()
    w:RunTimers()
    assert(not profile.general.frameDefaults, "the fixture saved All frames values")
    local dummy, rows = editor.sharedSample, {}
    local function Row(id)
        if not rows[id] then
            for _, part in ipairs(editor.parts) do for _, s in ipairs(part.settings or {}) do if s.frameDefault then rows[s.id] = s end end end
        end
        return menu.EditorSpecs.RowAccess(assert(rows[id], "no All frames row " .. id), "all frames")
    end
    local function Width(scene, region)
        local icon = scene:Frame()[region]
        return icon and icon:IsVisible() and icon:GetWidth() or nil
    end
    assert(editor:SelectPart("Power Text"))
    assert(Row("showPowerText").get() == false and not dummy.unit:Frame().powerTextRight:IsShown(),
        "the dummy draws the power text its row shows as off")
    local icons = {
        { "showLeaderIcon", "leaderIconSize", "leaderIcon" }, { "showCombatStateIndicator", "combatStateIndicatorSize", "combatStateIndicatorIcon" },
        { "showRestingIndicator", "restedStateIndicatorSize", "restingIndicatorIcon" }, { "showPvpIndicator", "pvpIndicatorSize", "pvpIndicatorIcon" },
        { "showIncomingResIndicator", "incomingResIndicatorSize", "incomingResIndicatorIcon" }, { "showEliteIcon", "eliteIconSize", "eliteIcon" },
        { "showRaidMarker", "raidMarkerSize", "raidTargetIcon" }, { "roleIcon", "roleIconSize", "roleIcon", 1 },
        { "summonIcon", "summonIconSize", "summonIcon", 1 }, { "assistIcon", "assistIconSize", "assistIcon", 2 },
        { "readyCheckIcon", "readyCheckSize", "readyCheckIcon", 2 }, { "phaseIcon", "phaseIconSize", "phaseIcon", 2 },
    }
    assert(editor:SelectPart("Status icons"))
    for _, icon in ipairs(icons) do
        local show, size, region = Row(icon[1]), Row(icon[2]), icon[3]
        local scene = icon[4] and dummy.groupTiles[icon[4]] or dummy.unit
        assert(show.get() == true, icon[1] .. " is off in the fixture")
        assert(Width(scene, region) == size.get(), icon[1] .. " is on, the sample shows it " .. tostring(Width(scene, region)) .. " wide, not " .. size.get())
        size.set(size.get() + 9)
        dummy:Refresh()
        assert(Width(scene, region) == size.get(), icon[2] .. " changed nothing in the sample")
    end
    for _, key in ipairs({ "leaderIcon", "restingIndicatorIcon", "eliteIcon", "gf1_roleIcon", "gf2_phaseIcon" }) do
        assert(dummy.links[key] and dummy.links[key]:IsVisible(), key .. " cannot be clicked in the sample")
    end
    Row("showEliteIcon").set(false)
    dummy:Refresh()
    assert(not Width(dummy.unit, "eliteIcon") and not dummy.links.eliteIcon:IsVisible(), "a switched off icon stays in the sample")
    -- After a write that drops every learned value (an undo, a shared setting) the step's paint learns no more than a timer slice per
    -- scene: the other icons keep what they show, and the slices bring the rest.
    do
        local slots, inspected = menu.FrameDefaults.Slots, {}
        menu.FrameDefaults.Slots = function(field, ...) inspected[field] = true return slots(field, ...) end
        local function Count() local n = 0 for _ in pairs(inspected) do n = n + 1 end inspected = {} return n end
        assert(editor:SelectPart("Health"))
        for key, conf in pairs(profile) do
            if type(conf) == "table" and conf.leaderIconLayer ~= nil then conf.leaderIconLayer = 23 end
        end
        menu.MarkMenuDataDirty()
        menu.ApplyService.NoteWrite()
        editor.sharedSample.home = nil -- the paint alone, without the rows a pick lists
        Count()
        editor.homeKey = "Status icons"
        dummy:ShowPart("Status icons")
        local learned = Count()
        assert(learned > 0 and learned <= 3 * menu.FrameDefaultsOwn.SLICE, "one paint of the sample learned " .. learned .. " values")
        w:RunTimers()
        assert(not dummy.waits, "the slices left the sample without a value")
        for _, icon in ipairs(icons) do
            local scene = icon[4] and dummy.groupTiles[icon[4]] or dummy.unit
            local want = Row(icon[1]).get() == true and Row(icon[2]).get() or nil
            assert(Width(scene, icon[3]) == want, icon[1] .. " was not painted once it was learned")
        end
        menu.FrameDefaults.Slots = slots
        assert(editor:SelectPart("Status icons"))
    end
    -- A step without these rows shows the calm dummy again.
    assert(editor:SelectPart("Health"))
    for _, icon in ipairs(icons) do
        local scene = icon[4] and dummy.groupTiles[icon[4]] or dummy.unit
        assert(icon[3] == "raidTargetIcon" or not Width(scene, icon[3]), icon[3] .. " outlived its step")
    end
end
print("PASS " .. client .. ": the sample follows the rows of the open step")
