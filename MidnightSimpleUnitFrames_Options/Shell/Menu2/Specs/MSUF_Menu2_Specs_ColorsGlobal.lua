local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema, W = M.EditorSpecs, M.ControlSchema, M.Widgets
local min, max = math.min, math.max

-- The All frames color rows (7.0 page opt_colors, plus its fonts and arena rows) as editor specs.
-- Each row declares what the page (Public/MSUF_Menu2_Colors*.lua) leaves on its control, with the page's own readers,
-- writers and resets (Model/MSUF_Menu2_Model_Colors*.lua); tools/tests/menu_editor_spec_equiv.lua holds every one to the hidden page row. The page tables are
-- built after this file loads, so every block registers on the first lookup.
local COLORS = "menu2.opt.colors.advanced."
local SWATCH_REASON = "Writes the RGB/opacity channels and dependent color-mode state together."
local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."
local function Add(path, resolve) Specs.AddRow(COLORS .. M.NormalizeControlPath(path), resolve) end

-- The cast swatches that give the picker an undo state (CP.AttachNativeCastColorState), by their semantic path.
local CAST_STATES = {
    ["api.SetInterruptibleCastColor"] = "cast.interruptible", ["api.SetNonInterruptibleCastColor"] = "cast.non_interruptible",
    ["api.SetInterruptFeedbackCastColor"] = "cast.interrupt_feedback", ["api.SetCastbarTextColor"] = "cast.text",
    ["api.SetInterruptUnavailableCastColor"] = "cast.interrupt_unavailable", ["general.castbarBorder"] = "cast.border",
    ["general.castbarBg"] = "cast.background", ["general.castbarLatency"] = "cast.latency",
    ["table.kickReadyColor"] = "cast.kick_ready", ["table.kickNotReadyColor"] = "cast.kick_not_ready",
}

-- The Class Power Colors rows edit the resource the menu has selected (the page's Resource type dropdown, M.colorsCPToken). Slot swatch
-- n waits for the resource's n-th slot, and the slot mode, the full color pair and the two resets for a resource that has slots (the
-- page's RefreshSlotControls hides them otherwise). The picker's undo state is the resource's current color, slot 0 for the single swatches.
local CP_COLORS = "classPowerColors"
local function CPSlots() return M.ColorsPage.ClassPowerSlotCount(M.ColorsPage.ClassPowerToken()) end
local function CPHasSlots() return CPSlots() > 0 end
local function CPSlot(slot) return function() return CPSlots() >= slot end end
local function CPState(slot)
    return function()
        return M.ResolveContextColorReferences("class_power.current", { resourceToken = M.ColorsPage.ClassPowerToken(), slot = slot })[1]
    end
end

-- The gradient controls apply in gradient mode, and its stops, strength and reset while the health gradient is on (the page's
-- refreshBarModeControls).
local function GradientMode() return M.AdvancedColorsParts.CurrentBarMode() == "gradient" end
local function GradientOn() return GradientMode() and M.AdvancedColorsParts.G().enableHealthGradient ~= false end
-- The gradient rows wait for the Gradient bar mode (said as a value), then for the Health Gradient switch.
local BAR_GRADIENT = { "Bar mode", "Gradient" }
local GradientSwitch = W.TurnOnReason("Health Gradient", function() return GradientOn() or not GradientMode() end)

-- The power bar background swatch is off while the background follows the health bar (API answer, else the saved key).
local function SavedPowerBgMatch() return M.AdvancedColorsParts.G().powerBarBgMatchBarColor == true end
local function PowerBgMatch() return M.AdvancedColorsParts.ApiValue("GetPowerBarBackgroundMatchHP", SavedPowerBgMatch) end

-- ---- Swatches -----------------------------------------------------------------------------------------------------

local Swatch -- set by the first block below, used by the class power block after it
local swatches = Specs.Late(function()
    local C = M.AdvancedColorsParts

    -- One swatch as ColorValueAt leaves it: its declaration under the owner's domain. The gate and dependents are the page's own;
    -- a swatch the page passes its own declaration (the dispel colors) carries no label key.
    -- more.state names the picker's undo provider, more.meta the row's own meta (a row outside the opt_colors ids), more.labeled keeps
    -- the label key of a swatch whose owner scope differs.
    function Swatch(path, label, domain, get, set, more)
        more = more or {}
        local function Resolve()
            local meta = more.meta and more.meta() or C.Meta(path, nil, more.exact)
            local reference = CAST_STATES[path]
            return { kind = "color", enabled = more.enabled, reason = more.reason, value = more.value, dependents = more.dependents,
                state = more.state or reference and Specs.ContextState(reference) or nil, row = { "color", meta.controlId, nil, { label } },
                spec = function()
                    return { id = meta.controlId, kind = "color", labelKey = (not more.scope or more.labeled) and label or nil,
                        settingPath = meta.settingKey, scope = more.scope or "colors", applyDomain = domain, meta = meta,
                        get = get, set = set, customSetReason = SWATCH_REASON }
                end }
        end
        if more.meta then Specs.AddRow(more.meta().controlId, Resolve) else Add(path, Resolve) end
    end

    -- API swatches: { label, getter, setter, default r, g, b }. A refused call falls back to the page's apply route.
    local function ApiSwatches(defs, domain, apply, more)
        for _, def in ipairs(defs) do
            local getName, setName = def[2], def[3]
            Swatch("api." .. setName, def[1], domain, function() return C.ApiRGB(getName, def[4], def[5], def[6]) end,
                function(r, g, b, a) if not C.ApiSetRGB(setName, r, g, b, a) then apply() end end, more and more[setName])
        end
    end
    ApiSwatches({
        { "Absorb Bar Color", "GetAbsorbOverlayColor", "SetAbsorbOverlayColor", 1, 1, 1 },
        { "Heal-Absorb / Negative Heal", "GetHealAbsorbOverlayColor", "SetHealAbsorbOverlayColor", 0.7, 0, 0 },
        { "Power Bar Background Color", "GetPowerBarBackgroundColor", "SetPowerBarBackgroundColor", 0, 0, 0 },
        { "Aggro Border Color", "GetAggroBorderColor", "SetAggroBorderColor", 1, 0.5, 0 },
    }, "unitColors", C.ApplyColors, { SetPowerBarBackgroundColor = { enabled = function() return not PowerBgMatch() end,
        reason = W.TurnOffReason("Power background matches HP", function() return not PowerBgMatch() end) } })
    ApiSwatches({ { "Global font color", "GetGlobalFontColor", "SetGlobalFontColor", 1, 1, 1 } }, "fontColors", C.ApplyColors)
    ApiSwatches({
        { "Interruptible cast color", "GetInterruptibleCastColor", "SetInterruptibleCastColor", 0, 0.9, 0.8 },
        { "Non-interruptible cast color", "GetNonInterruptibleCastColor", "SetNonInterruptibleCastColor", 0.4, 0.01, 0.01 },
        { "Interrupt color (all castbars)", "GetInterruptFeedbackCastColor", "SetInterruptFeedbackCastColor", 1.0, 0.82, 0.0 },
        { "Castbar text color", "GetCastbarTextColor", "SetCastbarTextColor", 1, 1, 1 },
        { "Unavailable fill color", "GetInterruptUnavailableCastColor", "SetInterruptUnavailableCastColor", 1.0, 0.494117647, 0.137254902 },
    }, "castbar", C.ApplyCastbarColors)

    -- The latency zone, border and background: the API when it answers, the general key otherwise (with the page's alpha).
    for _, def in ipairs({
        { "Latency zone color", "GetCastbarLatencyColor", "SetCastbarLatencyColor", "castbarLatency", 1, 0, 0, 0.25 },
        { "Castbar border color", "GetCastbarBorderColor", "SetCastbarBorderColor", "castbarBorder", 0, 0, 0, 1 },
        { "Castbar background color", "GetCastbarBackgroundColor", "SetCastbarBackgroundColor", "castbarBg", 0.10, 0.10, 0.10, 0.85 },
    }) do
        local getName, setName, prefix = def[2], def[3], def[4]
        Swatch("general." .. prefix, def[1], "castbar", function() return C.ApiRGB(getName, def[5], def[6], def[7]) end,
            function(r, g, b, a)
                local alpha = type(a) == "number" and a or def[8]
                if not (C.ApiCall(setName, r, g, b, alpha) or C.ApiCall(setName, r, g, b)) then
                    C.SetGeneralRGB(prefix, r, g, b, alpha)
                    C.ApplyCastbarColors()
                end
            end)
    end

    -- The bar color and its three gradient stops follow the bar mode.
    for _, def in ipairs({
        { "Unified bar color", "unifiedBar", 0.10, 0.60, 0.90, function() return C.CurrentBarMode() == "unified" end,
            { "Bar mode", "Unified" } },
        { "Low", "healthGradientLow", 1, 0, 0, GradientOn, BAR_GRADIENT },
        { "Mid", "healthGradientMid", 1, 1, 0, GradientOn, BAR_GRADIENT },
        { "High", "healthGradientHigh", 0, 1, 0, GradientOn, BAR_GRADIENT },
    }) do
        local prefix = def[2]
        Swatch("general." .. prefix, def[1], "unitColors", function() return C.GeneralRGB(prefix, def[3], def[4], def[5]) end,
            function(r, g, b, a)
                C.SetGeneralRGB(prefix, r, g, b, a)
                C.ApplyUnitframeColorWithReload()
            end, { enabled = def[6], value = def[7], reason = def[7] == BAR_GRADIENT and GradientSwitch or nil })
    end

    -- The plain general-key swatches of the bar colors card (its GeneralBarColor): channels written, then the page's apply.
    local function BarColor(path, label, prefix, default)
        Swatch(path, label, "unitColors", function() return C.GeneralRGB(prefix, default[1], default[2], default[3]) end,
            function(r, g, b)
                local general = C.G()
                general[prefix .. "R"], general[prefix .. "G"], general[prefix .. "B"] = r, g, b
                C.ApplyColors()
            end)
    end
    BarColor("prediction.heal_color", "Positive Heal Prediction", "healPredictionColor", { 0, 1, 0 })
    BarColor("bar.health_loss_color", "Health loss glow", "healthLossColor", { 1, 0.55, 0.08 })
    BarColor("bar.power_loss_color", "Power loss glow", "powerLossColor", { 0.70, 0.90, 1 })
    for _, row in ipairs(C.HEALTH_FX_COLOR_ROWS) do BarColor(row[6], row[1], row[2], row[3]) end
    Swatch("bar.purge_border_color", "Purge Border Color", "unitColors",
        function() return C.GeneralRGBAlias("hlPurgeColor", "purgeBorderColor", 1.00, 0.85, 0.00) end,
        function(r, g, b) C.SetGeneralRGBAlias("hlPurgeColor", "purgeBorderColor", r, g, b) end)
    Swatch("bar.outline_color", "Bar Outline Color", "unitColors", function() return C.GeneralRGB("barOutlineColor", 0, 0, 0) end,
        function(r, g, b)
            local general = C.G()
            general.barOutlineColorR, general.barOutlineColorG, general.barOutlineColorB = r, g, b
            general.barOutlineColorA = 1
            general.barOutlineColorMode = nil
            C.ApplyGlobalOutlineColor()
        end)

    -- A saved color table: the kick indicator of the castbar and the warning and urgent timer colors.
    local function TableSwatch(path, label, domain, key, default, apply)
        Swatch(path, label, domain, function() return C.TableRGB(C.G(), key, default[1], default[2], default[3]) end,
            function(r, g, b)
                C.SetTableRGB(C.G(), key, r, g, b)
                apply()
            end)
    end
    TableSwatch("table.kickReadyColor", "Ready color (kick available)", "castbar", "kickReadyColor", { 0, 1, 0 }, C.ApplyCastbarColors)
    TableSwatch("table.kickNotReadyColor", "Not ready color (kick on cooldown)", "castbar", "kickNotReadyColor", { 1, 0, 0 },
        C.ApplyCastbarColors)
    Swatch("auras.color.aurasCooldownTextSafeColor", "Safe", "auras", M._ContextGetAuraSafeRGB, M._ContextSetAuraSafeRGB)
    TableSwatch("auras.color.aurasCooldownTextWarningColor", "Warning", "auras", "aurasCooldownTextWarningColor",
        { 1, 0.85, 0.20 }, C.ApplyAuraColors)
    TableSwatch("auras.color.aurasCooldownTextUrgentColor", "Urgent", "auras", "aurasCooldownTextUrgentColor",
        { 1, 0.55, 0.10 }, C.ApplyAuraColors)

    -- A dispel type's color: writing it turns its custom switch on, so the pair repaints together.
    for _, dispel in ipairs(M.DISPEL_COLOR_SPECS) do
        local dispelType = dispel.key
        Swatch("auras.dispel." .. dispel.path .. ".color", dispelType .. " color", "auras",
            function() return M._GetDispelTypeRGB(dispelType, true) end,
            function(r, g, b) M._SetDispelTypeRGB(dispelType, r, g, b) end, { scope = "general", dependents = true })
    end

    -- The portrait colors write general and every unit frame (SetAllPortraitRGB): whole-profile undo.
    Swatch("portrait.border_color", "Border custom color", "unitColors", function() return C.GeneralRGB("portraitBorderColor", 1, 1, 1) end,
        function(r, g, b) C.SetAllPortraitRGB("portraitBorderColor", r, g, b) end, { exact = { historyScope = false } })
    Swatch("portrait.background_color", "Background color", "unitColors", function() return C.GeneralRGB("portraitBgColor", 0.05, 0.05, 0.05) end,
        function(r, g, b) C.SetAllPortraitRGB("portraitBgColor", r, g, b) end, { exact = { historyScope = false } })
end, { rows = { "menu2.opt.colors" } })

-- The Class Power Colors swatches (Model/MSUF_Menu2_Model_Colors_Resources.lua): the page's own readers and writers. Writing a
-- slot or the full swatch turns its mode or switch on, so the editor repaints the rows.
Specs.Late(function()
    local CPC = M.ColorsPage
    local function Token() return CPC.ClassPowerToken() end
    Swatch("class_power.editor.foreground_color", "Color", CP_COLORS, function() return CPC.GetClassPowerRGB(Token()) end,
        function(r, g, b) CPC.SetClassPowerRGB(Token(), r, g, b) end, { state = CPState(0) })
    Swatch("class_power.editor.background_color", "Background", CP_COLORS, function() return CPC.GetClassPowerBgRGB(Token()) end,
        function(r, g, b) CPC.SetClassPowerBgRGB(Token(), r, g, b) end, { state = CPState(0) })
    Swatch("class_power.full_resource.color", "Full", CP_COLORS, function() return CPC.GetClassPowerFullRGB(Token()) end,
        function(r, g, b) CPC.SetClassPowerFullColor(nil, r, g, b) end, { state = CPState(0), enabled = CPHasSlots, dependents = true })
    for slot = 1, 10 do
        Swatch("class_power.resource_slots.slot." .. slot, tostring(slot), CP_COLORS, function() return CPC.GetClassPowerSlotRGB(Token(), slot) end,
            function(r, g, b) CPC.SetClassPowerSlotColor(nil, slot, r, g, b) end,
            { state = CPState(slot), enabled = CPSlot(slot), dependents = true })
    end

    -- The additional resource colors and the mark color (Model/MSUF_Menu2_Model_ResourceExtras.lua): the Arcane window ones list on the
    -- clients that have the window. They sit on the bars and resource marks records, under the extras apply.
    local RE, Bars = M.ResourceExtrasPage, M.AdvancedPage.Bars
    for _, def in ipairs(RE.ColorSpecs("arcane")) do
        local key = def[1]
        Swatch(key, def[2], "resourceExtras", function() return RE.ReadColor(Bars, def) end,
            function(r, g, b) RE.WriteColor(Bars, key, CPC.ApplyResourceExtrasColors, r, g, b) end,
            { scope = "bars", labeled = true, meta = function() return RE.ColorMeta(key) end })
    end
    Swatch("marks.color", "Mark and threshold color", "resourceExtras", function() return RE.ReadMarkColor(Bars) end,
        function(r, g, b) RE.WriteMarkColor(Bars, CPC.ApplyResourceExtrasColors, r, g, b) end,
        { scope = "resourceMarks", labeled = true, enabled = function() return RE.MarkRule(Bars) ~= nil end,
            meta = function() return RE.MarkColorMeta("color") end })
end, { rows = { "menu2.opt.colors", "menu2.colors.advanced" }, after = swatches })

-- The swatches the page builds from SchemaRows: the page's own declaration of each row.
Specs.Late(function()
    local C = M.AdvancedColorsParts
    local function RowSwatch(path, makeRow)
        Add(path, function()
            local row = makeRow()
            return { kind = "color", row = row, spec = function() return C.SchemaRowSpec(row, "color") end }
        end)
    end
    RowSwatch("highlight.mouseover.color", function()
        return { "color", "highlight", { 1, 1, 1 }, { "Mouseover highlight color" }, path = "highlight.mouseover.color",
            get = C.HighlightRGB, set = C.SetHighlightRGB }
    end)
    for _, layer in ipairs({ { "texture_layer", "texLayer", "" }, { "texture_layer2", "texLayer2", " 2" }, { "texture_layer3", "texLayer3", " 3" } }) do
        local id, prefix, suffix = layer[1], layer[2], layer[3]
        for _, part in ipairs({ { "Color", "Texture layer color", { 1, 1, 1 }, ".color" },
            { "Gradient2", "Texture layer gradient end", { 0, 0, 0 }, ".gradient_color" } }) do
            local key = prefix .. part[1]
            RowSwatch(id .. part[4], function()
                -- The first slot keeps the raw locale key; later slots add the translated slot number.
                local label = suffix == "" and part[2] or M.Tr(part[2]) .. suffix
                return { "color", key, part[3], { label }, path = id .. part[4],
                    set = function(r, g, b) M._SetAllTextureLayerRGB(key, r, g, b) end }
            end)
        end
    end
end, { rows = { "menu2.opt.colors" } })

-- ---- Switches, sliders, segments, dropdowns and the selector -----------------------------------------------------

Specs.Late(function()
    local C, AP = M.AdvancedColorsParts, M.AdvancedPage

    -- One control as the page leaves it. A BoundRow control ends under the page key and the menuState domain (Row re-declares it);
    -- the rest keep the scope and domain their own Schema.Bind names.
    local function Control(def)
        Add(def.path, function()
            local meta = C.Meta(def.path, def.classification, def.exact)
            local range = def.range
            return { kind = def.kind, switch = def.switch, dependents = def.dependents, enabled = def.enabled, values = def.values,
                reason = def.reason, value = def.value,
                tip = def.tip, row = { def.kind, meta.controlId, nil, range and { def.label, range[1], range[2], range[3] } or { def.label } },
                spec = function(ctx)
                    return { id = meta.controlId, kind = def.kind, labelKey = def.label, settingPath = meta.settingKey,
                        scope = def.scope or ctx.key, applyDomain = def.domain or "menuState", meta = meta,
                        get = def.get, set = def.set, write = def.write, customSetReason = def.set and COMPOSITE or nil,
                        range = range, roundStep = range and true or nil,
                        defaultSource = range and function() return range[1] end or nil }
                end }
        end)
    end

    -- The bar mode decides which color rows of the card apply; a frame's own dark mode keeps the dark tone slider on.
    local function DarkToneUsed()
        if C.CurrentBarMode() == "dark" then return true end
        local db = C.DB()
        for unit in pairs(M.UNIT_KEYS) do
            local own = db[unit] and db[unit].healthColorMode
            if type(own) == "string" and own:lower() == "dark" then return true end
        end
        return false
    end
    local modeValues = {}
    for i, card in ipairs(C.BAR_MODE_CARDS) do modeValues[i] = { value = card.mode, text = card.title } end
    Control({ path = "appearance.bar_mode", kind = "segment", label = "Bar mode", scope = "colors", domain = "unitColors",
        exact = { reapplySelection = true }, values = modeValues, dependents = true, get = C.CurrentBarMode,
        set = function(mode)
            C.SetGlobalBarMode(mode, true)
            C.ApplyUnitframeColorWithReload()
            M.RequestRefresh(nil, "colors-bar-mode")
        end })
    Control({ path = "appearance.dark_mode_tone", kind = "slider", label = "Dark mode bar color", range = { 0, 100, 1 },
        enabled = DarkToneUsed, value = { "Bar mode", "Dark Mode" }, get = C.DarkToneValue, set = C.SetDarkTone })
    Control({ path = "appearance.gradient.enabled", kind = "toggle", label = "Health Gradient", switch = true, dependents = true,
        enabled = GradientMode, value = BAR_GRADIENT, get = function() return AP.BoolValue(C.G(), "enableHealthGradient", true) end,
        write = { call = AP.SetValue, source = C.G, args = { C.ApplyUnitframeColorWithReload } } })
    Control({ path = "appearance.gradient.strength", kind = "slider", label = "Health strength", range = { 0, 1, 0.05 },
        enabled = GradientOn, value = BAR_GRADIENT, reason = GradientSwitch, get = function() return AP.NumValue(C.G(), "gradientStrength", 0.45) end,
        write = { call = AP.SetValue, source = C.G, args = { C.ApplyUnitframeColorWithReload } },
        tip = Specs.Tip("Health strength",
            "How dark the health bar shade gets at its strongest edge. 0 shows no shade, 1 uses the full shade color.",
            Specs.TipOpts.label) })
    Control({ path = "bar.power_background_match_health", kind = "toggle", label = "Power background matches HP", dependents = true,
        get = PowerBgMatch,
        write = { source = C.G, call = function(record, key, value)
            if not C.ApiCall("SetPowerBarBackgroundMatchHP", value) then
                record[key] = value and true or false
                C.ApplyColors()
            end
        end } })
    Control({ path = "power.color_by_class", kind = "toggle", label = "Power bar color by class", scope = "colors",
        domain = "powerColors", get = M.PowerBarColorByClass.Get, write = M.PowerBarColorByClass.write })

    -- The Class Power Colors switch and slot mode: both repaint the slot swatches, which read the resource's mode.
    local CPC = M.ColorsPage
    Control({ path = "class_power.full_resource.enabled", kind = "toggle", label = "Full resource color", switch = true,
        dependents = true, enabled = CPHasSlots, get = function() return CPC.ClassPowerFullColorEnabled(CPC.ClassPowerToken()) end,
        write = CPC.FULL_RESOURCE_WRITE })
    Control({ path = "class_power.resource_slots.mode", kind = "dropdown", label = "Resource slot mode",
        dependents = true, enabled = CPHasSlots, values = CPC.COLOR_DATA.CP_SLOT_MODES,
        get = function() return CPC.GetClassPowerSlotMode(CPC.ClassPowerToken()) end,
        set = function(mode) CPC.SetClassPowerSlotMode(CPC.ClassPowerToken(), mode) end })

    -- The timer colors by time: the switch and the three thresholds (seconds).
    Control({ path = "auras.cooldown.color_by_time", kind = "toggle", label = "Color by time", switch = true,
        get = function() return C.G().aurasCooldownTextUseBuckets == true end,
        write = { source = C.G, boolean = true, after = C.ApplyAuraColors } })
    for _, def in ipairs({ { "safe_seconds", "Safe seconds", 600, "aurasCooldownTextSafeSeconds", 60 },
        { "warning_seconds", "Warning <= sec", 60, "aurasCooldownTextWarningSeconds", 15 },
        { "urgent_seconds", "Urgent <= sec", 30, "aurasCooldownTextUrgentSeconds", 5 } }) do
        local top, key, default = def[3], def[4], def[5]
        Control({ path = "auras.cooldown." .. def[1], kind = "slider", label = def[2], range = { 0, top, 1 },
            get = function() return min(top, max(0, tonumber(C.G()[key]) or default)) end,
            set = function(v)
                C.G()[key] = min(top, max(0, tonumber(v) or 0))
                C.ApplyAuraColors()
            end })
    end

    -- A dispel type's custom switch adds or removes the override its swatch edits.
    for _, dispel in ipairs(M.DISPEL_COLOR_SPECS) do
        local dispelType = dispel.key
        Control({ path = "auras.dispel." .. dispel.path .. ".enabled", kind = "toggle", label = dispelType .. " custom", switch = true,
            scope = "general", domain = "auras", dependents = true, get = function() return M._HasDispelTypeColorOverride(dispelType) end,
            set = function(value) M._SetDispelTypeColorEnabled(dispelType, value) end })
    end

    -- HP and Power text color modes of the shared font scope.
    local TEXT_MODES = C.FONT_TEXT_MODE_VALUES
    local HP_TIP = "HP text color mode for all frames that follow the shared text settings."
    local POWER_TIP = "Power text color mode for all frames that follow the shared text settings."
    Control({ path = "font.text_mode.hp_text", kind = "dropdown", label = "HP Text Color", classification = "ephemeral",
        values = TEXT_MODES.health, tip = Specs.Tip("HP Text Color", HP_TIP),
        get = function()
            local value = C.G().colorHealthTextByHealth
            if value == "CLASS" then return "CLASS" end
            return (value == true or value == "HEALTH") and "HEALTH" or "DEFAULT"
        end,
        write = { source = C.G, convert = function(v) return (v == "CLASS") and "CLASS" or (v == "HEALTH") end,
            after = function() C.ApplySharedFontTextColors("MSUF2_HP_TEXT_COLOR") end } })
    Control({ path = "font.text_mode.power_text", kind = "dropdown", label = "Power Text Color", classification = "ephemeral",
        values = TEXT_MODES.power, tip = Specs.Tip("Power Text Color", POWER_TIP),
        get = function() return C.G().colorPowerTextByType and "RESOURCE" or "DEFAULT" end,
        write = { source = C.G, convert = function(v) return v == "RESOURCE" end,
            after = function() C.ApplySharedFontTextColors("MSUF2_POWER_TEXT_COLOR") end } })

    Add("bar_gradient.scope.selector", Specs.ScopeSelectorTool)
end, { rows = { "menu2.opt.colors" } })

-- ---- Reset buttons -----------------------------------------------------------------------------------------------

Specs.Late(function()
    local C = M.AdvancedColorsParts
    -- A reset button as ButtonAt leaves it: the action behind the click, then the page refresh. It records one undo step.
    local function Reset(path, label, domain, reset, enabled, value, reason)
        Add(path, function()
            local meta = C.Meta(path, "action")
            return { kind = "button", history = true, enabled = enabled, value = value, reason = reason,
                spec = function()
                    return { id = meta.controlId, kind = "button", labelKey = label, scope = "colors", applyDomain = domain,
                        meta = meta, actionKey = meta.actionKey, setting = Schema.FromMeta(meta), settingPath = meta.settingKey }
                end,
                action = function()
                    reset()
                    M.RequestRefresh(nil, "advanced-colors-button")
                end }
        end)
    end
    Reset("auras.reset", "Reset aura colors", "auras", C.ResetAuraColorSettings)
    Reset("bar.reset", "Reset Bar Colors", "unitColors", C.ResetBarColors)
    Reset("castbar.reset", "Reset castbar colors", "castbar", C.ResetCastbarColors)
    Reset("font.use_palette", "Use font palette", "fontColors", C.UseFontPalette)
    Reset("portrait.reset", "Reset portrait colors", "unitColors", C.ResetPortraitColors)
    Reset("appearance.gradient.reset", "Reset gradient", "unitColors", C.ResetHealthGradientStops, GradientOn, BAR_GRADIENT, GradientSwitch)
    -- The Class Power Colors resets act on the resource the menu has selected.
    local CPC = M.ColorsPage
    Reset("class_power.editor.reset_foreground", "Reset color", CP_COLORS, function() CPC.ResetClassPowerRGB(CPC.ClassPowerToken(), false) end)
    Reset("class_power.editor.reset_background", "Reset bg", CP_COLORS, function() CPC.ResetClassPowerRGB(CPC.ClassPowerToken(), true) end)
    Reset("class_power.resource_slots.reset", "Reset slots", CP_COLORS, function() CPC.ResetClassPowerSlots() end, CPHasSlots)
    Reset("class_power.full_resource.reset", "Reset full", CP_COLORS, function() CPC.ResetClassPowerFull() end, CPHasSlots)
end, { rows = { "menu2.opt.colors" } })

-- ---- Group frame colors (Party, Raid and Mythic Raid) ------------------------------------------------------------

-- The page's own rows and declaration (CP.GroupColorRows, CP.GroupRowSpec); a write fans out over the group the scope names.
Specs.Late(function()
    local CP = M.ColorsPage
    local KINDS = { color = "color", dropdown = "dropdown", slider = "slider", switch = "toggle", flowToggle = "toggle" }
    local GATES = { health = CP.GroupHealthColorEditable, deadBg = CP.GroupDeadBgOn, deadBgA = CP.GroupDeadBgOn,
        deadBgOffline = CP.GroupDeadBgOn }
    -- The dead / offline rows name their switch; the health color waits for a bar mode, a value, not a switch.
    local DEAD_BG = W.TurnOnReason("Dead / Offline Background", CP.GroupDeadBgOn)
    local REASONS = { deadBg = DEAD_BG, deadBgA = DEAD_BG, deadBgOffline = DEAD_BG }
    -- The modes and the dead / offline switch gate the rows below them; the editor repaints them after the write.
    local DEPENDENTS = { gfBarMode = true, deadBgEnabled = true }
    for _, list in pairs(CP.GroupColorRows(nil, 720)) do
        for _, row in ipairs(list) do
            local kind, key = KINDS[row[1]], row[2]
            local id = row.meta and row.meta.controlId or COLORS .. M.NormalizeControlPath(row.path or "group_frame.color." .. key)
            Specs.AddRow(id, function(env)
                local spec, get = CP.GroupRowSpec(row, kind)
                local decl = { kind = kind, row = row, values = kind == "dropdown" and row[4][2] or nil, enabled = GATES[key],
                    reason = REASONS[key], dependents = DEPENDENTS[key], invoke = M.UnitEditorRows.ScopedInvoker("editorGroupColorScope", env.unit),
                    spec = function() return spec end }
                if kind == "slider" then
                    -- The page names the slider by its live percent: its row carries an empty caption and the label apart.
                    function decl.beforeBind(control)
                        M.BindSliderLiveLabel(env.ctx, control, function() return Specs.Run(decl, get) end,
                            function(value) return M.AlphaLabel(row.label, value) end, true)
                    end
                end
                return decl
            end)
        end
    end
end, { rows = { "menu2.opt.colors" } })

-- ---- Fonts page: the scope selector and its reset ---------------------------------------------------------------

Specs.Late(function()
    local P = M.GlobalFontsParts
    Specs.AddRow("menu2.opt.fonts.global.scope.overrides.reset", function(env)
        local meta = P.Meta("scope.overrides.reset", "action")
        -- Inside the unit's font scope the click reads it without settling the page's selector in the profile.
        return { kind = "button", history = true, invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", env.unit),
            tip = Specs.Tip("Reset", "Turns off custom font settings on every unit and group scope at once, so they all follow Shared again."),
            spec = function(ctx)
                return { id = meta.controlId, kind = "button", labelKey = "Reset", scope = ctx.key, applyDomain = "global",
                    meta = meta, actionKey = meta.actionKey, setting = Schema.FromMeta(meta), settingPath = meta.settingKey }
            end,
            action = function() P.ResetFontOverrides(env.ctx, P.FontScopeValues()) end }
    end)
    Specs.AddRow("menu2.opt.fonts.global.scope.selector", Specs.ScopeSelectorTool)
end, { rows = { "menu2.opt.fonts" } })
