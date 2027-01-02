-- Rebuild an authored layout through the profile APIs, then read the active castbars and preview.
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), assert(arg[2])
local Corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
local ClientWorld = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local world = Corpus.NewWorld(root, flavor, "Tester-Realm")
Corpus.Login(world, {})
local gameType = world.client.isForever and "camelot" or nil
local options = ClientWorld.Graph(root, ClientWorld.OptionsTOC(world.client.tocSuffix or flavor), "enUS", gameType)
world:LoadGraph("MidnightSimpleUnitFrames_Options", options, world.options)
-- Exercise the detached GCD branch with the same client capability as the menu parity fixture.
if flavor == "Mainline" then
    rawset(world.env, "C_Spell", rawget(world.env, "C_Spell") or {})
    local api = world.env.C_Spell
    rawset(api, "GetSpellCooldownDuration", rawget(api, "GetSpellCooldownDuration") or function() return 0 end)
end
local mw = MenuWorld.Open(root, flavor, { world = world, page = "opt_castbar" })
local env, core, menu = mw.env, mw.core, mw.M
local profiles, castbars = core.PublicGlobals, core.Castbars

local units = {
    { unit = "player", prefix = "castbarPlayer", enabled = "enablePlayerCastbar", timer = "showPlayerCastTime",
      controlX = -31, draftX = 0, timePosition = "LEFT", widthMode = "AUTO", timeFormat = "CURRENT" },
    { unit = "target", prefix = "castbarTarget", enabled = "enableTargetCastbar", timer = "showTargetCastTime",
      controlX = 37, draftX = 7, timePosition = "RIGHT", widthMode = "CLIP", timeFormat = "CURRENT_MAX" },
}

local function Author(draft)
    local db = env.MSUF_DB
    for _, spec in ipairs(units) do
        local prefix, general = spec.prefix, db.general
        general[spec.enabled], general[spec.timer] = true, draft
        general[prefix .. "ShowSpellName"] = true
        general[prefix .. "SpellNamePosition"] = "CENTER"
        general[prefix .. "TextOffsetX"] = draft and spec.draftX or spec.controlX
        general[prefix .. "TimePosition"] = spec.timePosition
        general[prefix .. "TimeOffsetX"] = -2
        general[prefix .. "TimeFontSize"] = 12
        general[prefix .. "TimeFormat"] = spec.timeFormat
        general[prefix .. "TimeOutline"] = draft and "THICKOUTLINE" or "NONE"
        general[prefix .. "TimeRendering"] = draft and "SHARP" or "SMOOTH"
        general[prefix .. "TimeShadow"] = draft
        general[prefix .. "TimeShadowOpacity"], general[prefix .. "TimeShadowDistance"] = 0.65, 2
        general[prefix .. "TimeColorR"], general[prefix .. "TimeColorG"], general[prefix .. "TimeColorB"] = 0.2, 0.4, 0.6
        general[prefix .. "SpellNameTruncate"] = spec.widthMode
        general[prefix .. "SpellNameMaxWidth"] = 100
        db[spec.unit].width = draft and 350 or 270
        -- Manual castbars have their own width, independent of the unit frame.
        general[prefix .. "MatchWidth"] = nil
        general[prefix .. "BarWidth"] = draft and 400 or 300
    end
end

local function CheckAnchor(frame, spec, expectedX, hasTimer, label)
    local context = label .. " " .. spec.unit
    local point, bar, relative, x = frame.castText:GetPoint(1)
    assert(point == "CENTER" and bar == frame.statusBar and relative == "CENTER", context .. " lost its center anchor")
    assert(frame.castText:GetJustifyH() == "CENTER", context .. " lost its center justification")
    assert(x == expectedX, ("%s expected anchor X=%g, got %s"):format(context, expectedX, tostring(x)))
    assert(frame.castText:GetAlpha() == 1, context .. " hid the spell name")
    local _, _, flags = frame.timeText:GetFont()
    local dx, dy = frame.timeText:GetShadowOffset()
    assert(flags == (hasTimer and "THICKOUTLINE,MONOCHROME" or ""), context .. " lost time rendering")
    assert(dx == (hasTimer and 2 or 0) and dy == -dx, context .. " lost time shadow")
    if hasTimer then assert(select(4, frame.timeText:GetShadowColor()) == 0.65, context .. " lost shadow opacity") end
    local r, g, b = frame.timeText:GetTextColor()
    assert(r == 0.2 and g == 0.4 and b == 0.6, context .. " lost time color")
    local width = frame.castText:GetWidth()
    assert(width > 1, context .. " lost usable spell-name width")
    if hasTimer then
        local timerPoint, timerBar = frame.timeText:GetPoint(1)
        assert(timerPoint == spec.timePosition and timerBar == bar, context .. " misplaced timer")
        assert(frame.timeText:GetAlpha() == 1, context .. " hid the timer")
        assert(width < bar:GetWidth(), context .. " left the name unconstrained beside the timer")
    else
        assert(frame.timeText:GetAlpha() == 0, context .. " inherited the timer visibility")
    end
    if spec.widthMode == "CLIP" then
        assert(width == 100, context .. " lost its manual width limit")
    end
end

local function CheckLayout(name, draft)
    local profile = env.MSUF_DB
    assert(env.MSUF_ActiveProfile == name and profile == env.MSUF_GlobalDB.profiles[name], name .. " was not rebound")
    for _, spec in ipairs(units) do
        local prefix, general = spec.prefix, profile.general
        local x = draft and spec.draftX or spec.controlX
        assert(profile[spec.unit].width == (draft and 350 or 270), name .. " lost the unit-frame width")
        assert(general[prefix .. "MatchWidth"] == nil and general[prefix .. "BarWidth"] == (draft and 400 or 300),
            name .. " lost the manual castbar width")
        assert(general[prefix .. "TimeFormat"] == spec.timeFormat, name .. " lost the cast timer format")
        assert(general[spec.timer] == draft and general[prefix .. "TextOffsetX"] == x, name .. " lost saved castbar values")
        assert(general[prefix .. "SpellNamePosition"] == "CENTER" and general[prefix .. "SpellNameTruncate"] == spec.widthMode,
            name .. " changed the spell-name settings")
        CheckAnchor(assert(castbars.Frames[spec.unit]), spec, x, draft, name .. " live")
        local preview = mw:OpenCastbarPreview()
        menu.SetCastbarPreviewUnit(spec.unit)
        preview:Refresh()
        CheckAnchor(assert(preview.frame), spec, x, draft, name .. " preview")
    end
end

local function SwitchAndCheck(name, draft)
    assert(profiles.MSUF_SwitchProfile(name))
    CheckLayout(name, draft)
end

local existing, fresh, design = assert(env.MSUF_ActiveProfile), "Fresh layout", "Authored layout"
local defaults = {}
for _, spec in ipairs(units) do
    defaults[spec.unit] = {
        x = env.MSUF_DB.general[spec.prefix .. "TextOffsetX"],
        width = env.MSUF_DB[spec.unit].width,
    }
end
Author(false)
assert(profiles.MSUF_CreateProfile(fresh))
assert(env.MSUF_ActiveProfile == existing, "new profile replaced the current profile")
assert(profiles.MSUF_SwitchProfile(fresh))
for _, spec in ipairs(units) do
    local expected = defaults[spec.unit]
    assert(env.MSUF_DB.general[spec.prefix .. "TextOffsetX"] == expected.x, "fresh profile inherited the existing castbar offset")
    assert(env.MSUF_DB[spec.unit].width == expected.width, "fresh profile inherited the existing unit-frame width")
end
SwitchAndCheck(existing, false)

-- Modern Dark's supported hosts start the reconstruction from the shipped frame preset.
if flavor == "Mainline" or flavor == "Forever" then
    local compact = assert(core.MSUF_MODERN_DARK_PROFILE_COMPACT, "shipped Modern Dark profile missing")
    assert(profiles.MSUF_ImportIntoNewProfile(design, compact))
else
    assert(profiles.MSUF_CreateProfile(design))
end
assert(profiles.MSUF_SwitchProfile(design))
Author(true)
local portable = assert(profiles.MSUF_ExportSelectionToString("all"))
assert(profiles.MSUF_CopyProfile(design, "Local copy"))
assert(env.MSUF_ActiveProfile == design, "copy replaced the current profile")
assert(profiles.MSUF_ImportIntoNewProfile("Rebuilt from export", portable))
CheckLayout("Rebuilt from export", true)
SwitchAndCheck("Local copy", true)
Author(false)
SwitchAndCheck(design, true)
SwitchAndCheck("Rebuilt from export", true)
SwitchAndCheck("Local copy", false)
SwitchAndCheck(existing, false)

-- A tool can keep only the portable part of a full export (no msuf6): it holds every section of settings, each frame's own
-- as well. The auras go as auras2, and private marks stay out.
do
    local units = { "player", "target", "targettarget", "focustarget", "focus", "pet", "pettarget", "boss", "arena" }
    for index, unit in ipairs(units) do env.MSUF_DB[unit].width = 200 + index end
    local kept = assert(profiles.MSUF_TryDecodeCompactString(assert(profiles.MSUF_ExportSelectionToString("all"))))
    for key in pairs(kept.msuf6.payload) do
        assert(kept.payload[key] ~= nil or key == "auras3" and kept.payload.auras2 or key:find("^_msuf"),
            "the portable part of an export has no " .. key)
    end
    kept.msuf6 = nil
    assert(profiles.MSUF_ImportIntoNewProfile("Portable part", profiles.MSUF_EncodeCompactTable(kept)))
    assert(env.MSUF_ActiveProfile == "Portable part")
    for index, unit in ipairs(units) do
        assert(env.MSUF_DB[unit].width == 200 + index, "the portable part of an export lost " .. unit)
    end
end

-- The native editor and Global Font edit the same detail, without changing its siblings.
do
    local g, rows = env.MSUF_DB.general, {}
    g.showPlayerCastTime = true
    menu.EditorSpecs.CollectCastbarFonts(rows)
    local time
    for _, row in ipairs(rows) do if row.id == "castbar.player.Time" then time = row end end
    assert(time, "missing player cast time in Global Font")
    local homes = menu.UnitEditorHomes.For("player")
    local function Access(part, path, scope)
        local context = scope and menu.UnitEditorHomes.For(scope) or homes
        local owner = assert(context.partByKey[part], part)
        for _, row in ipairs(owner.settings) do
            if row.savedKey == path then
                assert(menu.UnitEditorHomes.SectionOf(context, owner, row), "unplaced " .. path)
                return assert(menu.EditorSpecs.RowAccess(row, scope or "player"), path)
            end
        end
        error("missing " .. path)
    end
    local render = Access("Castbar time", "general.castbarPlayerTimeRendering")
    Access("Castbar time", "general.castbarPlayerTimeOutline").set("THICKOUTLINE")
    local shadowAccess = Access("Castbar time", "general.castbarPlayerTimeShadow")
    assert(shadowAccess.kind == "toggle")
    shadowAccess.set(true)
    render.set("SLUG")
    time:read("")
    time:sample()
    assert(time.flags == "OUTLINE,SLUG" and not time.shadow and time.distance == 2, "Slug did not suppress shadow and thick outline")
    local detail = {}
    for _, field in ipairs(time:fields()) do detail[field.id] = field end
    assert(detail.Shadow.kind == "toggle" and detail.Shadow.enabled() and not detail.Shadow.get()
        and not detail.ShadowOpacity and not detail.ShadowDistance and not shadowAccess.get(), "Slug locked cast time or exposed a shadow")
    local Rows = assert(loadfile(root .. "/tools/tests/menu_editor_unit_rows.lua"))()
    local toggle = Rows.Show(mw, "player", "general.castbarPlayerTimeShadow")
    assert(toggle._msuf2SwitchKnob and not toggle:GetChecked(), "cast time requires a native shadow switch")
    MenuWorld.FireScript(toggle, "OnClick", "LeftButton")
    assert(menu.Widgets.IsDropdownOpen(toggle) and render.get() == "SLUG", "cast time rendered without consent")
    toggle._msuf2DropdownListSelect("SHARP")
    menu.Widgets.CloseDropdown()
    mw:RunTimers()
    time:read("")
    time:sample()
    assert(render.get() == "SHARP" and time.flags == "THICKOUTLINE,MONOCHROME" and time.shadow, "scope did not restore saved choices")
    assert(g.castbarTargetTimeRendering == "SMOOTH", "player's edit reached target")
    assert(not toggle.restore, "the native shadow switch must have only On and Off")
    local function Field(row, id)
        for _, field in ipairs(row:fields()) do if field.id == id then return field end end
        error(row.id .. " has no field " .. id)
    end
    local family
    for _, row in ipairs(rows) do if row.id == time.parentId then family = row break end end
    assert(family and family.id == "castbar.shared")
    family:read(g.fontKey)
    family:set("ARIALN")
    Field(family, "Rendering").set("SMOOTH")
    Field(family, "Shadow").set(false)
    local owner = assert(time:fields().owner)
    assert(owner.get() and render.get() == "SHARP" and shadowAccess.get(), "family erased the saved cast time")
    owner.set(false)
    time:read(g.fontKey)
    time:sample()
    assert(time.linked and time.face == "ARIALN" and render.get() == "SMOOTH" and not time.shadow and not shadowAccess.get(),
        "the native and Global Font readings must agree when linked")
    assert(g.castbarPlayerTimeRendering == "SHARP" and g.castbarPlayerTimeShadow, "relink discarded a saved style")
    owner.set(true)
    assert(render.get() == "SHARP" and shadowAccess.get(), "custom did not restore the previous cast time")
    local nativeFace = Access("Castbar time", "general.castbarPlayerTimeFont")
    nativeFace.set("FRIZQT")
    nativeFace.set("")
    assert(not owner.get() and nativeFace.get() == "ARIALN" and render.get() == "SMOOTH", "castbar font did not relink")
    family:set("FRIZQT")
    assert(nativeFace.get() == "FRIZQT")
    family:set("ARIALN")
    assert(nativeFace.get() == "ARIALN" and g.castbarPlayerTimeFont == "FRIZQT", "lost the dormant cast time font")
    render.set("SHARP")
    assert(owner.get() and not shadowAccess.get() and g.castbarPlayerTimeFont == "ARIALN",
        "a direct edit revived unrelated dormant values")
    shadowAccess.set(true)
    Access("Castbar time", "general.castbarPlayerTimeShadowOpacity").set(0.65)
    Access("Castbar time", "general.castbarPlayerTimeShadowDistance").set(2)
    Access("Castbar time", "general.castbarPlayerTimeOutline").set("THICKOUTLINE")
    family:fields().owner.set(false)
    local nativeRender = Rows.Show(mw, "player", "general.castbarPlayerTimeRendering")
    nativeRender._msuf2OnValueChanged("SLUG")
    mw:RunTimers()
    local distance = Rows.Show(mw, "player", "general.castbarPlayerTimeShadowDistance")
    local outline = Rows.Show(mw, "player", "general.castbarPlayerTimeOutline")
    assert(distance._msuf2AppliedEnabled == false)
    outline._msuf2OnValueChanged("THICKOUTLINE")
    assert(outline._msuf2DropdownListSelect)("SHARP")
    menu.Widgets.CloseDropdown()
    mw:RunTimers()
    assert(distance._msuf2AppliedEnabled ~= false and toggle:GetChecked() and nativeRender:GetValue() == "SHARP",
        "a thick outline changed the renderer without refreshing neighboring castbar controls")
    time:read(g.fontKey)
    time:sample()
    local color = time:colors()[1]
    local before = color.captureState()
    color.set(0.7, 0.8, 0.9)
    assert(g.castbarPlayerTimeColorR == 0.7 and g.castbarTargetTimeColorR == 0.2)
    color.restoreState(before)
    assert(g.castbarPlayerTimeColorR == 0.2)

    local bars = core.TimerBars
    do
        local player = env.MSUF_DB.player
        local prevOwners, prevShadow, global, slug = player.fontStyle, player.textBackdrop, g.textBackdrop, g.fontSlug
        local legacy = { castbarPlayerTimeFont = "ARIALN", textBackdrop = true }
        player.fontStyle, player.textBackdrop, g.textBackdrop, g.fontSlug = { textBackdrop = true }, false, true, false
        castbars.Config.Refresh()
        for _, own in ipairs({ true, false }) do
            legacy.castbarTextOwn = own
            local _, shadow = castbars.Visuals.ResolveTextStyle(legacy, "player", "Time")
            assert(not shadow, "a castbar family switch replaced the legacy role's player shadow")
        end
        player.fontStyle, player.textBackdrop, g.textBackdrop, g.fontSlug = prevOwners, prevShadow, global, slug
        castbars.Config.Refresh()
    end
    local function Set(key, value) assert(bars.Set("breath", key, value), key) end
    Set("timeShadow", false)
    Set("timeColor", { 0.7, 0.2, 0.1 })
    local flags, shadow, opacity, distance, red = bars.ResolveTextStyle("breath")
    assert(not shadow and flags == time.flags and opacity == 0.65 and distance == 2 and red == 0.7)
    Set("timeShadow", "")
    Set("timeColor", "")
    flags, shadow, opacity, distance, red = bars.ResolveTextStyle("breath")
    assert(shadow and red == 0.2 and g.castbarPlayerTimeShadow, "timer did not resume following player")
    if bars.IsAvailable("breath") then
        local access = Access("timer:breath", "general.castbarTimers.breath.timeShadow")
        assert(access.kind == "toggle" and access.get(), "breath timer did not inherit shadow")
        access.set(false)
        assert(bars.Get("breath", "timeShadow") == false)
    end
    do
        local db, resources, captions = env.MSUF_DB, {}, {}
        db.bars.showAltMana, db.bars.altManaTextEnabled = true, true
        menu.EditorSpecs.CollectClassPowerFonts(resources)
        for _, r in ipairs(resources) do r:read(g.fontKey) captions[r.id] = r end
        local shared, mana = captions["classpower.shared"], captions["classpower.mana"]
        assert(mana.parentId == shared.id and mana.enabled)
        shared:set("ARIALN")
        Field(shared, "Rendering").set("SHARP")
        Field(shared, "Shadow").set(false)
        local link = mana:fields().owner
        link.set(false)
        mana:read(g.fontKey)
        mana:sample()
        assert(mana.linked and mana.face == "ARIALN" and not mana.shadow and mana.flags:find("MONOCHROME", 1, true))
        Field(mana, "Rendering").set("SLUG")
        assert(link.get() and Field(mana, "Rendering").get() == "SLUG")
        Field(shared, "Rendering").set("SMOOTH")
        mana:sample()
        assert(mana.flags:find("SLUG", 1, true))
        link.set(false)
        assert(Field(mana, "Rendering").get() == "SMOOTH")
        link.set(true)
        assert(Field(mana, "Rendering").get() == "SLUG")
        local face = Access("Alt mana bar", "bars.classPowerTextStyles.mana.Font")
        face.set("FRIZQT")
        face.set("")
        assert(not link.get() and face.get() == "ARIALN" and Field(mana, "Rendering").get() == "SMOOTH")
        shared:set("FRIZQT")
        assert(face.get() == "FRIZQT", "local class resource selector did not relink")
        link.set(true)
        assert(Field(mana, "Rendering").get() == "SLUG", "class resource selector discarded its saved style")

        local player, health = db.player, captions["classpower.health"]
        local familyBefore, ownersBefore, baseBefore = player.fontFamily, player.fontStyle, g.unitFrameText
        local mirrorBefore = db.bars.playerHPBarUsePlayerText
        db.bars.playerHPBarUsePlayerText = true
        g.unitFrameText = { enabled = true, fontKey = "ARIALN" }
        player.fontFamily, player.fontStyle = nil, {}
        local compiled = core.UF.Config.RefreshUnit("player")
        health:read(g.fontKey)
        assert(health.mirror and health.face == compiled.font and health.path == compiled.font and #health:fields() == 0,
            "mirrored HP preview did not use the inherited player font")
        player.fontFamily, player.fontStyle = "FRIZQT", { fontFamily = true }
        compiled = core.UF.Config.RefreshUnit("player")
        health:read(g.fontKey)
        assert(health.face == compiled.font, "mirrored HP preview did not use the local player font")
        player.fontFamily, player.fontStyle, g.unitFrameText = familyBefore, ownersBefore, baseBefore
        db.bars.playerHPBarUsePlayerText = mirrorBefore
        core.UF.Config.RefreshUnit("player")
    end

    local function Overview(id)
        for _, row in ipairs(rows) do
            if row.id == id then
                row:read("")
                local fields = {}
                for _, field in ipairs(row:fields()) do fields[field.id] = field end
                return row, fields
            end
        end
        error("missing " .. id)
    end
    local function CheckHUD(row, fields)
        assert(row.enabled, row.id)
        fields.Rendering.set("SMOOTH")
        fields.Outline.set("THICKOUTLINE")
        assert(fields.Shadow.kind == "toggle")
        fields.Shadow.set(true)
        local _, active = Overview(row.id)
        active.ShadowOpacity.set(0.55)
        active.ShadowDistance.set(2)
        fields.Rendering.set("SLUG")
        row:sample()
        local _, suppressed = Overview(row.id)
        assert(row.flags == "OUTLINE,SLUG" and not row.shadow and suppressed.Shadow.enabled()
            and not suppressed.Shadow.get() and not suppressed.ShadowOpacity and not suppressed.ShadowDistance, row.id)
        fields.Rendering.set("SHARP")
        row:sample()
        assert(row.flags == "THICKOUTLINE,MONOCHROME" and row.shadow and row.shadowAlpha == 0.55 and row.distance == 2, row.id)
    end
    if menu.CastbarGCDBarSupported() then
        g.showGCDBar, g.gcdBarDetached, g.showGCDBarSpell, g.showGCDBarTime = true, true, true, true
        local spell, fields = Overview("castbar.gcdBarSpell")
        CheckHUD(spell, fields)
        assert(Access("GCD bar", "general.gcdBarSpellRendering").get() == "SHARP")
        Access("GCD bar", "general.gcdBarTimeShadow").set(false)
        Access("GCD bar", "general.gcdBarTimeFontSize").set(18)
        local gcdTime = Overview("castbar.gcdBarTime")
        assert(gcdTime.size == 18 and not gcdTime.shadow and g.gcdBarTimeShadow == false)
        local target = spell:colors()[1]
        local saved = target.captureState()
        target.set(0.25, 0.5, 0.75)
        local surface = castbars.GCD.CreateSurface(env.UIParent, true)
        castbars.GCD.LayoutSurface(surface, g, env.UIParent)
        assert(select(3, surface.castText:GetFont()) == spell.flags and surface.castText:GetTextColor() == 0.25)
        assert(surface.castText:GetShadowOffset() == 2 and select(2, surface.timeText:GetFont()) == 18)
        assert(surface.timeText:GetShadowOffset() == 0)
        local oldShadow, oldDistance = g.textBackdrop, g.fontShadowDistance
        g.textBackdrop, g.fontShadowDistance = true, 2
        family:fields().owner.set(true)
        Field(family, "Shadow").set("")
        local owner = gcdTime:fields().owner
        owner.set(false)
        gcdTime:read(g.fontKey)
        gcdTime:sample()
        castbars.GCD.LayoutSurface(surface, g, env.UIParent)
        assert(gcdTime.linked and gcdTime.shadow and g.castbarTextShadow == nil and g.gcdBarTimeShadow == false
            and surface.timeText:GetShadowOffset() == 2, "detached GCD ignored the family's global shadow")
        owner.set(true)
        g.textBackdrop, g.fontShadowDistance = oldShadow, oldDistance
        family:fields().owner.set(false)
        target.restoreState(saved)
        g.gcdBarDetached = false
        spell:read("")
        assert(not spell.enabled and g.castbarPlayerTimeFontSize == 12, "attached GCD must retain the player text owner")
    end
    if core.Client.SupportsUnit("focus") then
        g.enableFocusKickIcon, env.MSUF_DB.focus.enabled = true, true
        local focus, fields = Overview("castbar.focusKickText")
        CheckHUD(focus, fields)
        Access("Focus kick", "general.focusKickTextShadow", "focus").set(false)
        focus:sample()
        assert(g.focusKickTextShadow == false and not focus.shadow)
        castbars.Config.Refresh()
        castbars.FocusKick.FocusKick_SetPreviewEnabled(true)
        -- The isolated client world keeps named frames in its widget registry.
        local preview
        for _, frame in ipairs(world.widgets.frames) do
            if frame.frameName == "MSUF_FocusKickPreviewFrame" then preview = frame break end
        end
        assert(preview and preview:IsShown(), "focus kick preview not shown")
        local text = assert(preview.timeText)
        assert(select(3, text:GetFont()) == focus.flags and text:GetShadowOffset() == 0)
        local oldShadow, oldDistance = g.textBackdrop, g.fontShadowDistance
        g.textBackdrop, g.fontShadowDistance = true, 2
        family:fields().owner.set(true)
        Field(family, "Shadow").set("")
        local owner = focus:fields().owner
        owner.set(false)
        mw:RunTimers()
        focus:sample()
        assert(focus.shadow and g.focusKickTextShadow == false and text:GetShadowOffset() == 2,
            "focus preview did not use the inherited global shadow")
        owner.set(true)
        mw:RunTimers()
        assert(text:GetShadowOffset() == 0, "focus preview lost its dormant Off")
        g.textBackdrop, g.fontShadowDistance = oldShadow, oldDistance
        family:fields().owner.set(false)
        castbars.FocusKick.FocusKick_SetPreviewEnabled(false)
    end
    local gameplay = core.MSUF_EnsureGameplayDefaults()
    gameplay.enableCombatTimer, gameplay.enableCombatStateText = true, true
    assert(mw:OpenNativePage("gameplay") ~= false)
    mw:RunTimers()
    do
        local function GameplayWidget(key)
            for _, widget in ipairs(world.widgets.frames) do
                local action = widget._msuf2CommandAction
                if action and action.settingKey == "gameplay." .. key and widget:IsVisible() then return widget end
            end
            error("missing Gameplay control " .. key)
        end
        local renderer, shadow = GameplayWidget("combatTimerRendering"), GameplayWidget("combatTimerShadow")
        local offset = GameplayWidget("combatTimerShadowDistance")
        local timerOwner = GameplayWidget("combatTimerOwn")
        assert(not timerOwner:GetValue() and gameplay.combatTimerOwn == nil, "opening Gameplay wrote a timer owner")
        renderer._msuf2OnValueChanged("SLUG")
        mw:RunTimers()
        assert(timerOwner:GetValue() and not shadow:GetChecked() and offset._msuf2AppliedEnabled == false,
            "Gameplay did not detach the timer or suppress shadow metrics")
        MenuWorld.FireScript(shadow, "OnClick", "LeftButton")
        assert(shadow._msuf2DropdownListSelect)("SHARP")
        menu.Widgets.CloseDropdown()
        mw:RunTimers()
        assert(renderer:GetValue() == "SHARP" and shadow:GetChecked() and offset._msuf2AppliedEnabled ~= false,
            "Gameplay left its renderer, switch or gates stale after choosing Sharp")
        -- Only effects are local, so the font dropdown already shows its empty choice.
        GameplayWidget("combatTimerFont")._msuf2OnValueChanged("")
        mw:RunTimers()
        assert(not timerOwner:GetValue() and gameplay.combatTimerRendering == "SHARP",
            "choosing Global on a style-only timer must relink without erasing its effects")
        MenuWorld.FireScript(timerOwner.buttons[2], "OnClick", "LeftButton")
        mw:RunTimers()
        assert(timerOwner:GetValue() and renderer:GetValue() == "SHARP" and shadow:GetChecked())
        local body = assert(menu.cache.gameplay.sections.gameplay_state)
        body._msuf2CollapsibleEntry.SetOpenImmediate(true)
        mw:RunTimers()
        local owner = GameplayWidget("combatStateOwn")
        local stateRenderer = GameplayWidget("combatStateRendering")
        local timer, timerFields = Overview("gameplay.combatTimer")
        local state, stateFields = Overview("gameplay.combatState")
        local link = assert(state:fields().owner)
        assert(state.parentId == timer.id and state.linked and not link.get() and not owner:GetValue())
        assert(stateRenderer:GetValue() == "SHARP" and stateFields.Shadow.get() and gameplay.combatStateRendering == nil,
            "opening Gameplay detached the state text or hid the effective timer settings")
        assert(core.GameplayText.Own({ combatStateShadow = false }, "combatState"),
            "a legacy explicit Off must remain local")
        timer:set("Fonts\\FRIZQT__.TTF")
        timerFields.ShadowOpacity.set(0.65)
        timerFields.ShadowDistance.set(2)
        local root = assert(timer:fields().owner)
        root.set(false)
        timer:read("Inherited")
        state:read("Inherited")
        assert(timer.linked and state.linked and timer.face == "Inherited" and state.face == timer.face,
            "returning the timer to Global left the child on a saved font")
        root.set(true)
        assert(root.get() and gameplay.combatTimerShadow == true and gameplay.combatTimerShadowOpacity == 0.65)
        assert(timer:values()[1].text == menu.Tr("Global Font"), "timer relink is missing its parent label")
        timer:set("")
        timer:read("Inherited")
        assert(not root.get() and timer.face == "Inherited", "Global Font did not relink the timer style")
        root.set(true)
        assert(root.get() and timerFields.Rendering.get() == "SHARP" and timerFields.Shadow.get()
            and timerFields.ShadowDistance.get() == 2 and gameplay.combatTimerFont == "Fonts\\FRIZQT__.TTF",
            "reconnecting the timer lost its saved font or effects")
        stateFields.FontSize.set(27)
        gameplay.enableCombatTimer = false
        state:read("")
        local path, flags, _, _, _, size, active, opacity, distance = core.MSUF_GetGameplayFontSettings("state")
        assert(path == core.MSUF_GetGameplayFontSettings("timer") and state.face == gameplay.combatTimerFont)
        assert(state.linked and size == 27 and active and flags:find("MONOCHROME", 1, true) and opacity == 0.65 and distance == 2,
            "the hidden timer still owns the style, never the state text size")
        gameplay.enableCombatTimer = true
        stateRenderer._msuf2OnValueChanged("SMOOTH")
        mw:RunTimers()
        assert(link.get() and owner:GetValue() and gameplay.combatStateRendering == "SMOOTH"
            and gameplay.combatStateFont == gameplay.combatTimerFont and gameplay.combatStateShadowDistance == 2,
            "first native edit did not copy the other timer settings")
        stateFields.Shadow.set(false)
        MenuWorld.FireScript(owner.buttons[1], "OnClick", "LeftButton")
        mw:RunTimers()
        assert(not link.get() and gameplay.combatStateShadow == false and select(7, core.MSUF_GetGameplayFontSettings("state")),
            "linking discarded the saved Off or failed to follow the timer")
        link.set(true)
        assert(link.get() and not select(7, core.MSUF_GetGameplayFontSettings("state")),
            "Custom did not restore the previous local shadow")
        state:set("")
        state:read("")
        assert(state.linked and state.face == gameplay.combatTimerFont and gameplay.combatStateShadow == false,
            "the first state font choice must restore the timer link without discarding local effects")
        timerFields.ShadowOpacity.set(0.75)
        stateFields.Rendering.set("SMOOTH")
        assert(link.get() and gameplay.combatStateShadowOpacity == 0.75 and gameplay.combatStateShadow == true,
            "direct edit restored stale state settings instead of the current timer style")
        timerFields.Shadow.set("")
        assert(gameplay.combatTimerShadow == nil, "Gameplay kept the timer shadow override")
    end
    for _, pair in ipairs({ { "combatTimer", "timer" }, { "combatState", "state" } }) do
        local row, fields = Overview("gameplay." .. pair[1])
        CheckHUD(row, fields)
        fields.FontSize.set(31)
        local _, flags, _, _, _, size, shadow, opacity, distance = core.MSUF_GetGameplayFontSettings(pair[2])
        assert(size == 31 and flags == row.flags and shadow and opacity == 0.55 and distance == 2)
        local role = menu.EditorSpecs.HUDTexts[pair[1]]
        for _, def in ipairs(role.fields) do
            if def.key == "Rendering" then assert(menu.EditorSpecs.HUDTextDeclaration(role, def, 280).row.get() == "SHARP") end
        end
        local color = row:colors()[1]
        local saved = color.captureState()
        color.setRGB(0.3, 0.4, 0.5)
        row:sample()
        assert(row.r == 0.3 and row.g == 0.4 and row.b == 0.5)
        color.restoreState(saved)
        fields.Shadow.set(false)
        assert(gameplay[pair[1] .. "Shadow"] == false)
        fields.Shadow.set("")
        assert(gameplay[pair[1] .. "Shadow"] == nil)
    end
end
if core.SwingTimer then
    local swing, samples = core.SwingTimer, {}
    local previous = env.MSUF_DB.swingTimers
    swing.ResolveTextStyle("main")
    assert(env.MSUF_DB.swingTimers == previous, "dormant swing profile initialized by font list")
    for _, hand in ipairs({ "main", "off", "ranged" }) do samples[hand] = swing.CreateMenuPreview(env.UIParent, hand) end
    assert(swing.Store("main", "rendering", "SHARP") and swing.Store("main", "shadow", true))
    assert(swing.Store("main", "shadowOpacity", 0.65) and swing.Store("main", "shadowDistance", 2))
    swing.PaintMenuPreview(samples)
    for _, text in ipairs({ samples.main.Title, samples.main.Time }) do
        assert(select(3, text:GetFont()) == "OUTLINE,MONOCHROME" and select(4, text:GetShadowColor()) == 0.65)
        assert(text:GetShadowOffset() == 2)
    end
    assert(swing.Store("main", "rendering", "SLUG"))
    swing.PaintMenuPreview(samples)
    assert(samples.main.Time:GetShadowOffset() == 0 and swing.Get("main", "shadow"))
end

-- Choosing a renderer and enabling the shadow must never apply a half-edited timer.
do
    assert(mw:OpenNativePage("opt_fonts") ~= false)
    mw:RunTimers()
    local ui = assert(menu.cache.opt_fonts.fontList)
    do
        local parent, timer = assert(ui.byId["timers.shared"]), assert(ui.byId["timers.feign"])
        assert(timer.parentId == parent.id and parent.example == "0:42")
        local familyOwner, general = parent:fields().owner, env.MSUF_DB.general
        assert(familyOwner.get() and general.castbarTimerTextOwn == nil, "reading the legacy player clock changed its owner")
        familyOwner.set(false)
        parent:read(general.fontKey)
        assert(parent.linked and parent.value == "", "timer family cannot return directly to Global Font")
        familyOwner.set(true)
        parent:read(general.fontKey)
        assert(parent.value == general.castbarPlayerTimeFont and general.castbarTimerTextRendering == "SHARP",
            "timer family did not preserve the legacy player clock")
        if timer.enabled then
            local function Choice(key, value)
                for _, f in ipairs(parent:fields()) do if f.id == key then f.set(value) return end end
                error("missing " .. key)
            end
            parent:set("ARIALN")
            Choice("Rendering", "SMOOTH")
            Choice("Shadow", false)
            local owner = timer:fields().owner
            owner.set(false)
            timer:read("")
            timer:sample()
            assert(timer.linked and timer.face == "ARIALN" and not timer.shadow)
            local sample = timer.api.CreateMenuPreview(env.UIParent, "feign")
            local function CheckTimerFonts(style)
                timer.api.RefreshMenuPreview(sample, "feign")
                local label, _, flags = sample.frame.castText:GetFont()
                local clock, _, timeFlags = sample.frame.timeText:GetFont()
                assert(label == clock and flags == timeFlags and clock == core.MSUF_GetFontPathForKey(timer.face),
                    "Feign Death label and time did not follow " .. style)
            end
            CheckTimerFonts("the shared timer family")
            assert(timer.api.Set("feign", "timeRendering", "SHARP"))
            assert(owner.get() and timer.api.Get("feign", "timeShadow") == false)
            Choice("Rendering", "SLUG")
            timer:sample()
            assert(timer.flags:find("MONOCHROME", 1, true))
            CheckTimerFonts("the independent timer style")
            sample.frame:Hide()
            owner.set(false)
            timer:sample()
            assert(timer.flags:find("SLUG", 1, true))
            owner.set(true)
            timer:sample()
            assert(timer.flags:find("MONOCHROME", 1, true))
            local homes = menu.UnitEditorHomes.For("player")
            local parentPart = assert(homes.partByKey["timer:feign"])
            local face, checked = nil, 0
            local prefix = "general.castbarTimers.feign.time"
            local style = { Font = true, Outline = true, Rendering = true, Shadow = true, ShadowOpacity = true, ShadowDistance = true }
            for _, row in ipairs(parentPart.settings) do
                local field = row.savedKey:match("^general%.castbarTimers%.feign%.time(%a+)$")
                if style[field] or field == "Color" or field == "Size" then
                    local access = assert(menu.EditorSpecs.RowAccess(row, "player"))
                    local spec = access.declaration
                    assert(spec.setting == row.savedKey, "timer search target changed: " .. field)
                    local writes = spec.writes
                    assert(#writes.patterns == 0 and #writes.keys == (style[field] and 7 or 1), "timer write scope: " .. field)
                    assert(menu.ControlSchema.MatchesWrite(spec, row.savedKey))
                    if style[field] then
                        assert(menu.ControlSchema.MatchesWrite(spec, prefix .. "Own"))
                        for key in pairs(style) do assert(menu.ControlSchema.MatchesWrite(spec, prefix .. key)) end
                    end
                    if field == "Font" then face = access end
                    checked = checked + 1
                end
            end
            assert(checked == 8, "missing timer style, color or size declaration")
            assert(face).set("FRIZQT")
            face.set("")
            assert(not owner.get() and face.get() == "ARIALN")
            parent:set("FRIZQT")
            assert(face.get() == "FRIZQT" and timer.api.Get("feign", "timeRendering") == "SLUG", "timer font did not relink")
            owner.set(true)
            assert(timer.api.Get("feign", "timeRendering") == "SHARP", "timer relink erased the saved renderer")
        end
    end
    local function CombinedEdit(id, rendering, key)
        local row = ui.byId[id]
        if not (row and row.enabled) then return end
        local api, kind = row.api, row.kind
        assert(api.Set(kind, key, false) and api.Set(kind, rendering, "SLUG"))
        menu.GlobalFontsParts.List.Select(ui, row, true)
        mw:RunTimers()
        local toggle
        for _, widget in pairs(ui.slots.toggle) do
            if widget.field and widget.field.id == id .. "." .. key then toggle = widget break end
        end
        local set, applies = api.Set, 0
        api.Set = function(...)
            applies = applies + 1
            return set(...)
        end
        MenuWorld.FireScript(assert(toggle), "OnClick", "LeftButton")
        assert(applies == 0 and api.Get(kind, rendering) == "SLUG", id)
        assert(toggle._msuf2DropdownListSelect)("SHARP")
        menu.Widgets.CloseDropdown()
        mw:RunTimers()
        api.Set = set
        assert(applies == 1 and api.Get(kind, rendering) == "SHARP" and api.Get(kind, key) == true
            and toggle:GetChecked(), id .. " did not commit one complete style")
    end
    assert(flavor ~= "Mainline" or menu.CastbarGCDBarSupported(), "missing detached GCD fixture")
    if menu.CastbarGCDBarSupported() then
        local g = env.MSUF_DB.general
        g.showGCDBar, g.gcdBarDetached, g.showGCDBarTime = true, true, true
        local list, row = menu.GlobalFontsParts.List, assert(ui.byId["castbar.gcdBarTime"])
        for _, stored in ipairs({ false, true, "linked" }) do
            g.gcdBarTimeRendering, g.gcdBarTimeShadow = "SLUG", stored == true
            if stored == "linked" then
                g.gcdBarTimeOwn, g.castbarTextOwn = false, true
                g.castbarTextRendering, g.castbarTextShadow = "SLUG", true
            end
            list.Refresh(ui)
            if ui.selected ~= row then list.Select(ui, row, true) end
            mw:RunTimers()
            local toggle
            for _, widget in pairs(ui.slots.toggle) do
                if widget.field and widget.field.id == "Shadow" then toggle = widget break end
            end
            local paint, paints = castbars.GCD.ApplyDetachedFonts, 0
            castbars.GCD.ApplyDetachedFonts = function(...)
                paints = paints + 1
                return paint(...)
            end
            MenuWorld.FireScript(assert(toggle), "OnClick", "LeftButton")
            assert(paints == 0 and g.gcdBarTimeRendering == "SLUG")
            if stored == "linked" then assert(g.gcdBarTimeOwn == false and g.gcdBarTimeShadow == false) end
            assert(toggle._msuf2DropdownListSelect)("SHARP")
            menu.Widgets.CloseDropdown()
            castbars.GCD.ApplyDetachedFonts = paint
            assert(g.gcdBarTimeRendering == "SHARP" and g.gcdBarTimeShadow and paints == 1,
                "detached GCD expected one complete font paint, got " .. paints)
            mw:RunTimers()
            assert(toggle:GetChecked(), "detached GCD kept its masked shadow switch")
        end
    end
    CombinedEdit("timers.breath", "timeRendering", "timeShadow")
    if core.SwingTimer then CombinedEdit("swing.main", "rendering", "shadow") end
end

-- The room for the spell name comes from the settings, never from the time a running cast shows while they apply.
do
    local advance = {} -- fonts differ in which digit is the widest
    local function TextWidth(text, size)
        local em = 0
        for char in text:gmatch(".") do em = em + (advance[char] or 0.4) end
        return em * size
    end
    world.widgets.Methods.GetStringWidth = function(self) return TextWidth(tostring(self.text or ""), self.fontSize or 12) end
    local frame, general = assert(castbars.Frames.player), env.MSUF_DB.general
    general.enablePlayerCastbar, general.showPlayerCastTime, general.castbarPlayerShowSpellName = true, true, true
    general.castbarPlayerSpellNameMaxWidth, general.castbarPlayerTextOffsetX, general.castbarPlayerTimeOffsetX = 200, 0, -2
    local function Edges(text, barWidth, width)
        local pin, _, anchor, x = text:GetPoint(1)
        local left = (anchor == "LEFT" and 0 or anchor == "RIGHT" and barWidth or barWidth / 2) + x
            - (pin == "LEFT" and 0 or pin == "RIGHT" and width or width / 2)
        return left, left + width
    end
    local function Room(format, size, barWidth, positions, shown, truncate)
        general.castbarPlayerSpellNameTruncate = truncate
        general.castbarPlayerTimeFormat, general.castbarPlayerTimeFontSize = format, size
        general.castbarPlayerSpellNamePosition, general.castbarPlayerTimePosition = positions[1], positions[2]
        frame:SetWidth(barWidth)
        frame.timeText:SetText(shown)
        castbars.Visuals.ApplyDetailLayout(frame, "player")
        local innerWidth = frame.statusBar:GetWidth()
        local nameLeft, nameRight = Edges(frame.castText, innerWidth, frame.castText:GetWidth())
        local timeLeft, timeRight = Edges(frame.timeText, innerWidth, TextWidth(shown, size))
        return frame.castText:GetWidth(), math.min(nameRight, timeRight) - math.max(nameLeft, timeLeft)
    end
    local places = { { "LEFT", "RIGHT" }, { "RIGHT", "LEFT" }, { "LEFT", "CENTER" }, { "RIGHT", "CENTER" } }
    for case = 0, 19 do
        local digit, hideLong = tostring(case % 10), case < 10
        general.castbarHideLongCasts = hideLong
        -- "1" is wider than "2" here, so the widest time need not start with a 2.
        advance = { ["1"] = 0.5, ["2"] = 0.35, [digit] = 0.55 }
        core.ExportPublic("MSUF_FontApplyEpoch", env.MSUF_FontApplyEpoch + 1)
        local one, two = ("1dd.d"):gsub("d", digit), ("2dd.d"):gsub("d", digit)
        local total = hideLong and "300.0" or ("1ddd.d"):gsub("d", digit)
        local times = {
            CURRENT = { "17.4", one, "300.0", not hideLong and ">300" or nil },
            ELAPSED = { "2.5", one, two, total },
            CURRENT_MAX = { "1.2 / 2.5", one .. " / " .. two, "200.0 / 300.0", (hideLong and two or ">300") .. " / " .. total },
            MAX_ELAPSED = { "30.0 / 12.5", one .. " / " .. one, total .. " / " .. two, total .. " / " .. total },
        }
        for format, list in pairs(times) do
            for _, size in ipairs({ 11, 14, 16 }) do
                for index = 1, 8 do
                    local positions, barWidth = places[(index - 1) % 4 + 1], index > 4 and 271 or 144
                    local truncate = (index + case) % 2 == 0 and "CLIP" or "AUTO"
                    local label = ("%s, size %d, bar %d, %s, name %s, time %s, widest digit %s, long casts %s"):format(
                        format, size, barWidth, truncate, positions[1], positions[2], digit, hideLong and "hidden" or "shown")
                    local idle = Room(format, size, barWidth, positions, "", truncate)
                    for _, shown in ipairs(list) do
                        local during, overlap = Room(format, size, barWidth, positions, shown, truncate)
                        -- A bar with no room for both keeps one pixel of the name.
                        assert(overlap < 0.001 or during <= 1, ("%s: the name runs %.1f px into '%s'"):format(label, overlap, shown))
                        assert(during == idle, ("%s: the name has %.1f px, but %.1f px once '%s' is shown"):format(label, idle, during, shown))
                    end
                    assert(idle > 1 or not hideLong, label .. ": the name has no room left")
                end
            end
        end
    end
    -- A repeated layout reuses the measured width.
    core.ExportPublic("MSUF_FontApplyEpoch", env.MSUF_FontApplyEpoch + 1)
    local measured = 0
    world.widgets.Methods.GetStringWidth = function(self) measured = measured + 1 return TextWidth(tostring(self.text or ""), self.fontSize or 12) end
    Room("ELAPSED_MAX", 16, 144, places[1], "", "AUTO")
    assert(measured >= 10, "a new font was not measured")
    measured = 0
    Room("ELAPSED_MAX", 16, 144, places[1], "200.0 / 300.0", "AUTO")
    assert(measured == 0, "an unchanged layout measured the time again: " .. measured)
end

local errors = Corpus.UnexpectedErrors({ world = world, flavor = flavor }, {})
assert(#errors == 0, "unexpected profile errors:\n" .. table.concat(errors, "\n"))
print("profile_castbar_layout_smoke " .. flavor .. ": passed (fresh, copied, imported and existing profile layouts)")
