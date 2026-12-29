-- The Colors page on an untouched profile marks no swatch as modified, and a right-click ("Right-click resets this color to
-- its default.") returns a color to what a new profile shows: the shipped color, or the one it follows until it is set.
--   lua tools/tests/menu_color_default_marks_smoke.lua <repo root> <Mainline|Vanilla|TBC|Mists|Forever>
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local Open = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()
local mw = Open(root, flavor, { page = "home", clientScriptBindings = true, tocMetadata = true,
    beforeCore = function(world)
        MenuWorld.InstallNativeUnitInputs(world)
        local client = world.env
        -- A client decodes the shipped factory profile; without the codec a new profile would show the runtime's fallbacks.
        local Codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
        rawset(client, "C_EncodingUtil", Codec.New())
        client.Enum.CompressionMethod, client.Enum.CompressionLevel = Codec.CompressionMethod, Codec.CompressionLevel
        client.C_ClassColor = { GetClassColor = function(token)
            if token == "MAGE" then return { GetRGB = function() return .25, .78, .92 end } end
        end }
        -- A living pet, friendly to its owner.
        for name, fact in pairs({ UnitExists = true, UnitIsPlayer = false, UnitIsConnected = true, UnitIsDeadOrGhost = false,
            UnitReaction = 5 }) do
            local other = client[name]
            client[name] = function(unit, ...) if unit == "pet" then return fact end return other(unit, ...) end
        end
    end })
local M, env, core = mw.M, mw.world.env, mw.core
local function Check(ok, why) return ok or error(flavor .. ": " .. why, 2) end
local function Settle()
    for _ = 1, 30 do
        if #mw.world.widgets.timers == 0 then break end
        mw:RunTimers(1000)
    end
    M.Theme.StopAllMenuAnimations()
end
-- Where the page looks up a swatch's shipped color.
local shippedAt, readDefault = {}, core.Defaults.Get
core.Defaults.Get = function(owner, key)
    shippedAt[tostring(owner) .. "." .. tostring(key)] = true
    return readDefault(owner, key)
end
local buildPainter, paletteHint = M.ColorPainter.Build
M.ColorPainter.Build = function(...)
    local frame, state = buildPainter(...)
    paletteHint = state.paletteHint
    return frame, state
end
assert(mw:Select("opt_colors") ~= false)
Settle()
M.ColorPainter.Build = buildPainter
local page = M.cache.opt_colors
-- A closed section shows the live modified count before it owns any controls.
local bars = page.sections.colors_bar_colors._msuf2CollapsibleEntry
local classes = page.sections.colors_classes._msuf2CollapsibleEntry
Check(not bars.open and not bars._msuf2DefaultColorControls, "closed bar swatches were built")
Check(not classes.open and not classes._msuf2DefaultColorControls, "closed class swatches were built")
local general = M.AdvancedPage.DB().general
local previous = general.healPredictionColorR
local function RefreshBadges()
    for _, refresh in ipairs(page.refreshers) do refresh() end
end
general.healPredictionColorR = .35
RefreshBadges()
Check(bars._msuf2ModifiedBadgeCount == 1, "closed bar badge missed an override")
M.Widgets.EnsureSectionContent(page.sections.colors_bar_colors)
Check(bars._msuf2ModifiedBadgeCount == 1 and bars._msuf2DefaultColorControls, "building the controls counted an override twice")
general.healPredictionColorR = previous
RefreshBadges()
Check(bars._msuf2ModifiedBadgeCount == 0, "bar badge survived a reset")
for _, category in ipairs({ "unit", "group", "cast", "auras", "resources" }) do
    M.ColorsSetPainterCategory(category)
    Settle()
    for _, section in pairs(page.sections) do
        local entry = section._msuf2CollapsibleEntry
        if entry and entry.SetOpenImmediate then entry.SetOpenImmediate(true) end
        M.Widgets.EnsureSectionContent(section)
    end
    Settle()
end

-- Slots appear when saved or recent colors first exist, and keep their brush and reset behavior.
do
    local db = M.EnsureDB()
    local saved = db.menu2ColorPicker
    local function Slot(i)
        local record = M.RuntimeControlCatalog.Get(M.ControlMeta("opt_colors", "advanced", "preview.palette.slot." .. i).controlId)
        return record and record.widget
    end
    Check(not Slot(1), "an empty palette allocated a button")
    db.menu2ColorPicker = { saved = { "123456" }, recent = { "123456", "ff8800" } }
    RefreshBadges()
    local first = assert(Slot(1), "no slot for a newly saved color")
    Check(first:IsShown() and Slot(2)._msuf2Hex == "ff8800" and not Slot(3), "palette order or duplicate removal changed")
    local idle = assert(paletteHint:GetText())
    local click = first:GetScript("OnClick")
    click(first, "LeftButton")
    local armed = paletteHint:GetText()
    Check(M.colorsBrushHex == "123456" and armed and armed ~= idle, "a new palette slot did not arm its brush")
    click(first, "RightButton")
    Check(not M.colorsBrushHex and paletteHint:GetText() == idle, "manual disarm left the brush hint active")
    click(first, "LeftButton")
    db.menu2ColorPicker.saved = {}
    RefreshBadges()
    Check(first:IsShown() and first._msuf2Hex == "123456" and M.colorsBrushHex == "123456" and paletteHint:GetText() == armed,
        "removing a saved color still present in Recent lost the brush or its hint")
    db.menu2ColorPicker = saved
    RefreshBadges()
    Check(not first:IsShown() and not M.colorsBrushHex, "emptying the palette left a button or brush")
    Check(paletteHint:IsShown() and paletteHint:GetText() == idle, "emptying the palette left the brush hint active")
end
local swatches, checked = {}, 0
for id, section in pairs(page.sections) do
    local entry = section._msuf2CollapsibleEntry
    for _, control in ipairs(entry and entry._msuf2DefaultColorControls or {}) do
        swatches[id .. "/" .. control._msuf2ColorLabel], checked = control, checked + 1
    end
end
Check(checked > 80, "the page built only " .. checked .. " swatches")
do
    local auraSection = page.sections.colors_auras or page.sections.auras
    local samples = auraSection and auraSection._msuf2TimerColorSamples
    Check(samples ~= nil, "the aura timer text preview samples were not built")
    local general = M.AdvancedPage.DB().general
    local oldBuckets = general.aurasCooldownTextUseBuckets
    local function RefreshPage()
        for _, refresh in ipairs(page.refreshers or {}) do refresh() end
    end
    local function Near(a, b) return type(a) == "number" and type(b) == "number" and math.abs(a - b) < 0.002 end
    local function IsColor(sample, r, g, b, label)
        local sr, sg, sb = sample:GetTextColor()
        Check(Near(sr, r) and Near(sg, g) and Near(sb, b), label .. " preview did not use the configured color")
    end
    general.aurasCooldownTextUseBuckets = false
    RefreshPage()
    local fr, fg, fb = M._ContextConfiguredGlobalFontRGB()
    for i = 1, 3 do IsColor(samples[i], fr, fg, fb, "disabled bucket " .. i) end
    general.aurasCooldownTextUseBuckets = true
    RefreshPage()
    local sr, sg, sb = M._ContextGetAuraSafeRGB()
    local wr, wg, wb = M.AdvancedColorsParts.TableRGB(general, "aurasCooldownTextWarningColor", 1, 0.85, 0.20)
    local ur, ug, ub = M.AdvancedColorsParts.TableRGB(general, "aurasCooldownTextUrgentColor", 1, 0.55, 0.10)
    IsColor(samples[1], sr, sg, sb, "Safe")
    IsColor(samples[2], wr, wg, wb, "Warn")
    IsColor(samples[3], ur, ug, ub, "Urgent")
    general.aurasCooldownTextUseBuckets = oldBuckets
    RefreshPage()
end
core.Defaults.Get = readDefault
local function Marked()
    local marked = {}
    for name, control in pairs(swatches) do
        if control._msuf2ColorModified then marked[#marked + 1] = name end
    end
    table.sort(marked)
    return table.concat(marked, ", ")
end
Check(Marked() == "", "untouched swatches are marked as modified: " .. Marked())
-- A section's reset button brings the same colors as a right-click on each of its swatches. The class colors are left out:
-- their reset is the way back to the game's own colors, beside the button for the shipped darker ones.
M.ClearHistory()
for _, path in ipairs({ "appearance.gradient.reset", "bar.reset", "castbar.reset", "unitframe.reset", "npc_type.reset",
    "portrait.reset", "auras.reset", "gameplay.reset" }) do
    local record = Check(M.RuntimeControlCatalog.Get(M.ControlMeta("opt_colors", "advanced", path).controlId), "no button " .. path)
    record.widget:GetScript("OnClick")(record.widget, "LeftButton")
    Settle()
    Check(Marked() == "", path .. " left colors marked as modified: " .. Marked())
    while M.GetHistoryState().undoCount > 0 do
        Check(M.Undo(), path .. " has no Undo")
        Settle()
    end
end
M.ClearHistory()

local function Swatch(name) return Check(swatches[name], "missing swatch " .. name) end
local function Shows(control, r, g, b)
    local cr, cg, cb = control._msuf2CommandAction.get()
    return math.abs(cr - r) < .003 and math.abs(cg - g) < .003 and math.abs(cb - b) < .003
end
-- The channels the factory profile saves for a general color.
local function Shipped(prefix)
    local r = core.Defaults.Get("general", prefix .. "R")
    return Check(r, "the factory profile saves no " .. prefix), core.Defaults.Get("general", prefix .. "G"),
        core.Defaults.Get("general", prefix .. "B")
end
local function Pick(control, r, g, b)
    control._msuf2OnColorChanged(r, g, b)
    Settle()
end
local function RightClick(control)
    control:GetScript("OnClick")(control, "RightButton")
    Settle()
end
local general = env.MSUF_DB.general
do
    local strength
    for _, widget in ipairs(M.cache.opt_colors.searchWidgets) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.controlId:match("appearance%.gradient%.strength$") then strength = widget break end
    end
    Check(strength ~= nil, "missing health shade strength slider")
    local oldMode, oldEnabled = general.barMode, general.enableGradient
    general.barMode, general.enableGradient = "class", false
    M.RequestRefresh(nil, "test-health-shade-off")
    Settle()
    Check(not strength:IsEnabled(), "Health strength is editable while the bar shade is off")
    local reason = M.Widgets.DisabledReasonText(strength)
    Check(type(reason) == "string" and reason:find("Health gradient", 1, true),
        "disabled Health strength does not name the bar shade")
    general.enableGradient = true
    M.RequestRefresh(nil, "test-health-shade-on")
    Settle()
    Check(strength:IsEnabled(), "Health strength stays disabled while the bar shade is on outside Gradient mode")
    general.barMode, general.enableGradient = oldMode, oldEnabled
    M.RequestRefresh(nil, "test-health-shade-cleanup")
    Settle()
end
do
    local safe, warning, urgent = Swatch("colors_auras/Safe"), Swatch("colors_auras/Warning"), Swatch("colors_auras/Urgent")
    Check(not safe:IsEnabled() and not warning:IsEnabled() and not urgent:IsEnabled(),
        "timer colors are editable while Color by time is off")
    local reason = M.Widgets.DisabledReasonText(safe)
    Check(type(reason) == "string" and reason:find("Color by time", 1, true),
        "disabled timer color does not explain that Color by time is required")
    general.aurasCooldownTextUseBuckets = true
    M.RequestRefresh(nil, "test-timer-colors-on")
    Settle()
    Check(safe:IsEnabled() and warning:IsEnabled() and urgent:IsEnabled(),
        "timer colors stay disabled after Color by time is enabled")
end

-- Scoped gradient colors inherit the shared color until the player edits them;
-- the real swatch's right-click path must remove the local override again.
do
    local target = env.MSUF_DB.target
    local savedScope = M.editorBarsScope
    local oldGeneral = { general.healthBarGradientColorR, general.healthBarGradientColorG, general.healthBarGradientColorB }
    local oldTarget = { target.healthBarGradientColorR, target.healthBarGradientColorG, target.healthBarGradientColorB }
    general.healthBarGradientColorR, general.healthBarGradientColorG, general.healthBarGradientColorB = .3, .4, .5
    target.healthBarGradientColorR, target.healthBarGradientColorG, target.healthBarGradientColorB = nil, nil, nil
    M.editorBarsScope = "target"
    M.RequestRefresh(nil, "test-gradient-scope")
    Settle()
    local gradient = Swatch("colors_bar_gradients/Health gradient color")
    Check(Shows(gradient, .3, .4, .5), "an inherited gradient swatch does not show All frames color")
    Check(not gradient._msuf2ColorModified, "an inherited gradient swatch is marked as a local override")
    Pick(gradient, .2, .6, .8)
    Check(target.healthBarGradientColorR == .2 and gradient._msuf2ColorModified,
        "picking a scoped gradient did not create and mark the local override")
    RightClick(gradient)
    Check(target.healthBarGradientColorR == nil and target.healthBarGradientColorG == nil
        and target.healthBarGradientColorB == nil, "right-click did not clear the scoped gradient override")
    Check(Shows(gradient, .3, .4, .5) and not gradient._msuf2ColorModified,
        "right-click did not restore the inherited gradient and clear its modified marker")
    Check(M.Undo(), "right-clicking an inherited gradient did not create an Undo entry")
    Settle()
    Check(target.healthBarGradientColorR == .2 and Shows(gradient, .2, .6, .8),
        "Undo did not restore the scoped gradient override")
    M.editorBarsScope = savedScope
    general.healthBarGradientColorR, general.healthBarGradientColorG, general.healthBarGradientColorB = oldGeneral[1], oldGeneral[2], oldGeneral[3]
    target.healthBarGradientColorR, target.healthBarGradientColorG, target.healthBarGradientColorB = oldTarget[1], oldTarget[2], oldTarget[3]
    M.RequestRefresh(nil, "test-gradient-cleanup")
    Settle()
end
do
    local oldMode = general.barMode
    local oldBackground = { general.classBarBgR, general.classBarBgG, general.classBarBgB }
    local oldMatch = general.powerBarBgMatchBarColor
    local oldPower = { general.powerBarBgColorR, general.powerBarBgColorG, general.powerBarBgColorB, general.powerBarBgColorA }
    general.barMode = "class"
    general.powerBarBgMatchBarColor = false
    general.classBarBgR, general.classBarBgG, general.classBarBgB = .18, .32, .47
    general.powerBarBgColorR, general.powerBarBgColorG, general.powerBarBgColorB, general.powerBarBgColorA = nil, nil, nil, nil
    M.RequestRefresh(nil, "test-power-background-inherits")
    Settle()
    local power = Swatch("colors_bar_colors/Power Bar Background Color")
    Check(Shows(power, .18, .32, .47), "unset power background does not show the bar background it follows")
    local owner = assert(M.ContextColorReferenceFactories["bar.power_background"])()
    local r, g, b = owner.getRGB()
    Check(math.abs(r - .18) < .003 and math.abs(g - .32) < .003 and math.abs(b - .47) < .003,
        "power background context swatch does not follow the bar background")
    Pick(power, .8, .2, .3)
    Check(general.powerBarBgColorR == .8 and power._msuf2ColorModified,
        "picking a power background did not create an own color")
    RightClick(power)
    -- New profiles ship an own power background, so it does not go back to following the bar background.
    Check(Shows(power, Shipped("powerBarBgColor")) and not power._msuf2ColorModified,
        "right-click did not return the power background to the shipped color")
    Check(M.Undo(), "power background reset did not create its own Undo entry")
    Settle()
    Check(general.powerBarBgColorR == .8 and Shows(power, .8, .2, .3),
        "Undo did not restore the own power background")
    -- Dark Mode darkens the color when it paints: an edit of the opacity alone must not darken it a second time.
    local oldDark, oldCustom = general.darkMode, general.darkBgCustomColor
    general.barMode, general.darkMode, general.darkBgCustomColor = "dark", true, false
    general.powerBarBgColorR, general.powerBarBgColorG, general.powerBarBgColorB, general.powerBarBgColorA = nil, nil, nil, nil
    M.RequestRefresh(nil, "test-power-background-dark")
    Settle()
    local Painted = core.PublicGlobals.MSUF_GetPowerBarBackgroundTintRGBA
    local pr, pg, pb = Painted()
    Check(pr > 0 and pr < .18, "Dark Mode does not darken the inherited power background")
    Check(Shows(power, .18, .32, .47) and not power._msuf2ColorModified,
        "an unset power background shows the darkened color or a mark in Dark Mode")
    r, g, b = power:GetRGB()
    power._msuf2OnColorChanged(r, g, b, .5)
    Settle()
    local nr, ng, nb, na = Painted()
    Check(nr == pr and ng == pg and nb == pb and na == .5, "an opacity edit darkened the power background twice")
    general.darkMode, general.darkBgCustomColor = oldDark, oldCustom
    general.barMode = oldMode
    general.powerBarBgMatchBarColor = oldMatch
    general.classBarBgR, general.classBarBgG, general.classBarBgB = oldBackground[1], oldBackground[2], oldBackground[3]
    general.powerBarBgColorR, general.powerBarBgColorG, general.powerBarBgColorB, general.powerBarBgColorA =
        oldPower[1], oldPower[2], oldPower[3], oldPower[4]
    M.RequestRefresh(nil, "test-power-background-cleanup")
    Settle()
end

-- The picker's Cancel leaves a color that was never set unset. Saved, the power background would stop following the bar
-- background and the pet frame would leave its class or reaction color.
for name, prefix in pairs({ ["colors_bar_colors/Power Bar Background Color"] = "powerBarBgColor",
    ["colors_unit/Pet Frame Color"] = "petFrameColor" }) do
    local control, key = Swatch(name), prefix .. "R"
    for _, channel in ipairs({ "R", "G", "B", "A" }) do general[prefix .. channel] = nil end
    M.RequestRefresh(nil, "test-unset-color")
    Settle()
    local r, g, b = control._msuf2CommandAction.get()
    local state = control._msuf2CaptureColorState and control:_msuf2CaptureColorState()
    Check(state, name .. " has no undo state: Cancel saves the shown color")
    Pick(control, .8, .2, .3)
    Check(general[key] == .8, "the pick did not save " .. name)
    control:_msuf2RestoreColorState(state)
    Settle()
    Check(general[key] == nil and Shows(control, r, g, b) and not control._msuf2ColorModified,
        "Cancel saved the shown color of " .. name)
end
-- The same through the real picker for every swatch: Cancel leaves the saved fields as they were, absent ones included, and
-- neither an Undo step nor a lost Redo behind.
do
    -- The world's ColorSelect gets just the native texture slots, so the picker can run.
    local create = env.CreateFrame
    env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "ColorSelect" then
            function frame:GetColorWheelThumbTexture() return self:CreateTexture() end
            frame.GetColorValueThumbTexture = frame.GetColorWheelThumbTexture
            for _, method in ipairs({ "SetColorWheelTexture", "SetColorValueTexture", "SetColorWheelThumbTexture",
                "SetColorValueThumbTexture", "SetColorRGB" }) do frame[method] = function() end end
        end
        return frame
    end
    local open, picker = M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(...) picker = open(...) return picker end
    local function Changed(old, new, path, out)
        for key, value in pairs(old) do
            local other = new[key]
            if type(value) == "table" and type(other) == "table" then Changed(value, other, path .. tostring(key) .. ".", out)
            elseif value ~= other then out[#out + 1] = path .. tostring(key) end
        end
        for key in pairs(new) do if old[key] == nil then out[#out + 1] = path .. tostring(key) end end
        return out
    end
    -- The shipped color was looked up where the pick saves: "general.castbarBgR", "general.kickReadyColor.1", "npcColors.dead".
    local function SavedWhereShipped(paths)
        for _, path in ipairs(paths) do
            if shippedAt[path] or shippedAt[path:match("^(.*)%.[%drgb]$")] then return true end
        end
    end
    local power = Swatch("colors_bar_colors/Power Bar Background Color")
    M.ClearHistory() -- the restores above wrote outside a step
    Pick(power, .8, .2, .3)
    Check(M.Undo(), "no Undo for the pick before the Cancel round")
    Settle()
    local history, cancelled = M.GetHistoryState(), 0
    for name, control in pairs(swatches) do
        if control:IsEnabled() then
            local saved = M.DeepCopy(env.MSUF_DB)
            control:GetScript("OnClick")(control, "LeftButton")
            local r, g, b = picker.owner:GetRGB()
            picker:Apply(r > .5 and .2 or .8, g > .5 and .3 or .7, b > .5 and .4 or .6)
            if picker.owner._msuf2ColorHasOpacity then picker:ApplyOpacity(.37) end
            local picked = Changed(saved, env.MSUF_DB, "", {})
            if picked[1] then
                cancelled = cancelled + 1
                -- The groups have literal defaults, and a gradient color follows its scope.
                Check(name:find("^colors_group_frames") or name:find("^colors_bar_gradients") or SavedWhereShipped(picked),
                    name .. ": the default is not read where the color is saved (" .. picked[1] .. ")")
            end
            picker.cancel:Click("LeftButton")
            Settle()
            local left, now = Changed(saved, env.MSUF_DB, "", {}), M.GetHistoryState()
            Check(not left[1], name .. ": Cancel left " .. tostring(left[1]) .. " saved")
            Check(now.undoCount == history.undoCount and now.redoCount == history.redoCount, name .. ": Cancel changed the Undo steps")
        end
    end
    Check(cancelled > 80, "only " .. cancelled .. " swatches were edited and cancelled")
    -- A color saved to the palette before the Cancel is no part of the pick, nor of an older step whose Undo would drop it.
    M.ClearHistory()
    local player = env.MSUF_DB.player
    local width = player.width
    for i = 1, 2 do M.RunWithHistory("Width", "test:width", function() player.width = width + i end, "player") end
    local npc = Swatch("colors_unit/Friendly NPC Color")
    npc:GetScript("OnClick")(npc, "LeftButton")
    picker:Apply(.2, .3, .4)
    picker:SetAdvanced(true)
    picker.save:Click("LeftButton")
    picker.cancel:Click("LeftButton")
    Settle()
    Check(not (env.MSUF_DB.npcColors or {}).friendly and env.MSUF_DB.menu2ColorPicker.saved[1], "Cancel dropped the color saved to the palette")
    for i, step in ipairs(M.historyUndo) do Check(#step.diff == 1, "Cancel added a change to the older step " .. i) end
    Check(M.Undo() and M.Undo() and player.width == width and env.MSUF_DB.menu2ColorPicker.saved[1],
        "Undo of an older step dropped the color saved to the palette")
    Settle()
    env.MSUF_DB.menu2ColorPicker = nil
    -- Two targets of one picker that save under different roots.
    M.ClearHistory()
    local pet = Swatch("colors_unit/Pet Frame Color")
    pet:GetScript("OnClick")(pet, "LeftButton")
    picker:Apply(.2, .3, .4)
    picker:SetOwner(npc)
    picker:Apply(.4, .3, .2)
    Check(general.petFrameColorR == .2 and env.MSUF_DB.npcColors.friendly, "the picker did not paint both targets")
    picker.cancel:Click("LeftButton")
    Settle()
    Check(general.petFrameColorR == nil and not (env.MSUF_DB.npcColors or {}).friendly, "Cancel kept the color of the second target")
    Check(M.GetHistoryState().undoCount == 0, "Cancel of two targets left an Undo step")
    M.ClearHistory()
    M.Widgets.OpenColorContextPicker, env.CreateFrame = open, create
end

-- Castbar colors. The player's own color is picked only in its Custom mode.
general.playerCastbarOverrideMode = "CUSTOM"
M.RequestRefresh(nil, "test")
Settle()
for _, case in ipairs({
    { "colors_castbar/Interruptible cast color", Shipped("castbarInterruptible") },
    { "colors_castbar/Non-interruptible cast color", Shipped("castbarNonInterruptible") },
    { "colors_castbar/Interrupt color (all castbars)", 1, 1, 0 },
    { "colors_castbar/Custom color", Shipped("playerCastbarOverride") },
}) do
    local control = Swatch(case[1])
    Check(control:IsEnabled(), case[1] .. " is disabled")
    RightClick(control)
    Check(Shows(control, case[2], case[3], case[4]), case[1] .. ": a right-click changed the shipped color")
    Pick(control, .2, .4, .6)
    Check(control._msuf2ColorModified, case[1] .. ": an own color is not marked")
    RightClick(control)
    Check(Shows(control, case[2], case[3], case[4]), case[1] .. ": a right-click did not return to the shipped color")
    Check(not control._msuf2ColorModified, case[1] .. ": still marked after the reset")
end

-- A color that follows another one until it is set: no mark while it follows, and a right-click makes it follow again.
-- The factory profile gives each group a copy of the All frames background tint, which a right-click drops.
RightClick(Swatch("colors_group_frames_background/Background Color"))
for _, case in ipairs({
    { "colors_castbar/Castbar text color", "colors_font/Default font color" },
    { "colors_auras/Safe", "colors_font/Default font color" },
    { "colors_group_frames/Low", "colors_appearance/Low" },
    { "colors_group_frames/Mid", "colors_appearance/Mid" },
    { "colors_group_frames/High", "colors_appearance/High" },
    { "colors_group_frames_background/Background Color", "colors_background/Bar background tint" },
}) do
    local follower, source = Swatch(case[1]), Swatch(case[2])
    local r, g, b = source._msuf2CommandAction.get()
    local function FollowsAt(cr, cg, cb, when)
        Pick(source, cr, cg, cb)
        M.RequestRefresh(nil, "test")
        Settle()
        Check(Shows(source, cr, cg, cb), case[2] .. " did not take the picked color")
        Check(Shows(follower, cr, cg, cb), case[1] .. " does not follow " .. case[2] .. " " .. when)
        Check(not follower._msuf2ColorModified, case[1] .. " only follows " .. case[2] .. " but is marked as modified " .. when)
    end
    FollowsAt(.3, .1, .5, "before it is set")
    RightClick(follower)
    FollowsAt(.5, .1, .3, "after a right-click on the untouched color")
    Pick(follower, .2, .4, .6)
    Check(Shows(follower, .2, .4, .6) and follower._msuf2ColorModified, case[1] .. ": an own color is not marked")
    RightClick(follower)
    Check(not follower._msuf2ColorModified, case[1] .. ": still marked after the reset")
    Check(M.Undo(), case[1] .. ": no Undo for the right-click")
    Settle()
    Check(Shows(follower, .2, .4, .6), case[1] .. ": Undo did not bring the own color back")
    RightClick(follower)
    FollowsAt(r, g, b, "after its own color was reset")
end

-- Two swatches cannot show what their unset color follows: a cast's target name takes the target's class color, the pet's
-- health bar the friendly NPC color. What the runtime paints tells an own color from none.
local targetName = { SetTextColor = function(self, ...) self.painted = ("%.2f, %.2f, %.2f"):format(...) end }
local function TargetName()
    core.Castbars.Driver.ApplyCastTargetTextColor({ unit = "target", castTargetText = targetName }, "MAGE")
    return targetName.painted
end
local function PetBar()
    local pet = { MSUFSpec = core.UF.Config.GetSpec("pet"), unit = "pet", MSUFUnitKey = "pet" }
    return ("%.2f, %.2f, %.2f"):format(core.UFBarTextCommon.HealthColor(pet, "pet", 100, 100))
end
for _, case in ipairs({
    { "colors_castbar/Cast Target Name Color", TargetName, "0.25, 0.78, 0.92", "a cast's target name (class color)" },
    { "colors_unit/Pet Frame Color", PetBar, "0.00, 1.00, 0.00", "the pet's health bar (friendly NPC color)" },
}) do
    local control, Painted, followed, what = Swatch(case[1]), case[2], case[3], case[4]
    local function Paints(expected, when)
        local painted = Painted()
        Check(painted == expected, case[1] .. ": " .. when .. " " .. what .. " is painted " .. painted .. " instead of " .. expected)
    end
    Paints(followed, "untouched,")
    RightClick(control)
    Paints(followed, "after a right-click on the untouched color")
    Pick(control, .2, .4, .6)
    Paints("0.20, 0.40, 0.60", "with an own color")
    RightClick(control)
    Paints(followed, "after its own color was reset with a right-click")
    Check(not control._msuf2ColorModified, case[1] .. ": still marked after the reset")
    Check(M.Undo(), case[1] .. ": no Undo for the right-click")
    Settle()
    Paints("0.20, 0.40, 0.60", "after Undo")
    Check(M.Redo(), case[1] .. ": no Redo for the right-click")
    Settle()
    Paints(followed, "after Redo")
end

-- Group Frames > Bar Background keeps no color of its own in any of the three groups.
local background = Swatch("colors_group_frames_background/Background Color")
local tr, tg, tb = background._msuf2CommandAction.get()
Check(Shows(background, Shipped("classBarBg")), "the untouched group background does not show the All frames tint")
local function Follows()
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local conf = env.MSUF_DB[key]
        if conf.barBgColorOverride == true or conf.barBgColorMode ~= nil then return false end
    end
    return true
end
RightClick(background)
Check(Follows() and Shows(background, tr, tg, tb), "a right-click gave the untouched group frames an own background")
Pick(background, .2, .4, .6)
Check(not Follows() and background._msuf2ColorModified, "an own group background is not marked")
RightClick(background)
Check(Follows(), "a right-click did not return the group background to All frames")
Check(Shows(background, tr, tg, tb) and not background._msuf2ColorModified, "the group swatch does not show the All frames color")
Check(M.Undo(), "no Undo for the right-click")
Settle()
Check(not Follows() and Shows(background, .2, .4, .6), "Undo did not bring the own group background back")
Check(M.Redo(), "no Redo for the right-click")
Settle()
Check(Follows() and Shows(background, tr, tg, tb), "Redo did not repeat the reset")

-- A group background mode picked in the dropdown is not a color of its own, and it survives the color's reset.
for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do env.MSUF_DB[key].barBgColorMode = "class" end
M.RequestRefresh(nil, "test")
Settle()
Check(not background._msuf2ColorModified, "a picked background mode marks the untouched color")
RightClick(background)
Check(env.MSUF_DB.gf_party.barBgColorMode == "class", "a right-click on the untouched color dropped the picked background mode")

-- A profile change closes the picker with Cancel. Taking the pick back must not run the applies of an Undo: with automatic spec
-- profiles they would start the same change again.
do
    local old, char = env.MSUF_ActiveProfile, env.MSUF_GlobalDB.char[core.GetCharacterProfileKey()]
    env.MSUF_GlobalDB.profiles.Other = M.DeepCopy(env.MSUF_DB)
    core.Specialization.GetSpecialization = function() return 1 end
    core.Specialization.GetSpecializationInfo = function() return 62 end
    env.C_SpecializationInfo = env.C_SpecializationInfo or {}
    env.C_SpecializationInfo.GetActiveSpecGroup = function() return 2 end -- what Forever goes by
    local general = env.MSUF_DB.general
    general.healPredictionColorR = nil
    M.ClearHistory()
    local open, picker = M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(...) picker = open(...) return picker end
    M.Widgets.OpenContextColors(nil, { historySource = "editor:colors:player:health" }, { { label = "Heal",
        getRGB = function() return general.healPredictionColorR or 0, 1, 0 end,
        setRGB = function(r) general.healPredictionColorR = r end } })
    M.Widgets.OpenColorContextPicker = open
    picker:Apply(.7, 1, 0)
    Check(general.healPredictionColorR == .7, "the palette target did not take the color")
    char.specAutoSwitch, char.specProfileMap = true, { [core.PublicGlobals.MSUF_GetPlayerSpecID()] = "Other" }
    local switches, print_ = 0, env.print
    env.print = function() switches = switches + 1 end
    core.PublicGlobals.MSUF_ApplySpecProfileIfEnabled("PLAYER_SPECIALIZATION_CHANGED")
    Settle()
    env.print = print_
    Check(env.MSUF_ActiveProfile == "Other" and not picker:IsShown(), "the spec did not switch the profile")
    Check(env.MSUF_GlobalDB.profiles[old].general.healPredictionColorR == nil, "the profile that was left kept the cancelled color")
    Check(switches == 1, "one spec change switched the profile " .. switches .. " times")
end

-- A stored profile from before the shipped colors saves nothing for most of them: it keeps the look it had, and only what it
-- really saves can be marked.
do
    local fixture = ({ Mainline = "retail_rev16_17", Forever = "forever_beta_rev17", Vanilla = "era_rev15", TBC = "tbcptr_rev14",
        Mists = "mists_rev15" })[flavor]
    local corpus = assert(loadfile(root .. "/tools/profile_corpus_golden.lua"))()
    local clientWorld = assert(loadfile(root .. "/tools/tests/client_world.lua"))()
    local stored = corpus.LoadSavedVariablesFixture(root, "tools/fixtures/profiles/sv/sv_" .. fixture .. ".lua")
    local characters = {}
    for key in pairs(stored.MSUF_GlobalDB.char) do characters[#characters + 1] = key end
    table.sort(characters)
    local world = corpus.NewWorld(root, flavor, characters[1])
    local Codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    rawset(world.env, "C_EncodingUtil", Codec.New())
    world.env.Enum.CompressionMethod, world.env.Enum.CompressionLevel = Codec.CompressionMethod, Codec.CompressionLevel
    corpus.Login(world, stored)
    world:LoadGraph("MidnightSimpleUnitFrames_Options", clientWorld.Graph(root, clientWorld.OptionsTOC(world.client.tocSuffix or flavor),
        "enUS", world.client.isForever and "camelot" or nil), world.options)
    local old = MenuWorld.Open(root, flavor, { world = world, page = "opt_colors", clientScriptBindings = true, nativeButtonLifecycle = true })
    for _, category in ipairs({ "unit", "group", "cast", "auras", "resources" }) do
        old.M.ColorsSetPainterCategory(category)
        old:RunTimers()
        for _, section in pairs(old.M.cache.opt_colors.sections) do old.M.Widgets.EnsureSectionContent(section) end
        old:RunTimers()
    end
    local unsaved, modified = 0, 0
    for _, section in pairs(old.M.cache.opt_colors.sections) do
        local entry = section._msuf2CollapsibleEntry
        for _, control in ipairs(entry and entry._msuf2DefaultColorControls or {}) do
            local place = control._msuf2DefaultRGB
            local owner = place.root and old.env.MSUF_DB[place.root] or {}
            if place.root and owner[place.key] == nil and owner[place.key .. "R"] == nil then
                unsaved = unsaved + 1
                Check(not control._msuf2ColorModified, "the stored profile saves no " .. control._msuf2ColorLabel .. " but it is marked")
            elseif control._msuf2ColorModified then
                modified = modified + 1
            end
        end
    end
    Check(unsaved > 15 and modified > 0, "the stored profile has " .. unsaved .. " unsaved and " .. modified .. " marked colors")
end
print("menu_color_default_marks_smoke " .. flavor .. ": " .. checked .. " swatches")
