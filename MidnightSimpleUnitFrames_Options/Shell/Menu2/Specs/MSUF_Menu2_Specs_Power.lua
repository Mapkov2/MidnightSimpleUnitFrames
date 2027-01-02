local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema
local PowerBar = Specs.PowerBar
local Tip, SeedDetached, FILL, DETACH = PowerBar.Tip, PowerBar.SeedDetached, PowerBar.FILL, PowerBar.DETACH

-- Spec family: the Class Resources page rows (Model/MSUF_Menu2_Model_ClassPower.lua):
-- class resource, detached power, extra health bar, alt mana bar, player power text outline, and the resource extras and marks
-- (Model/MSUF_Menu2_Model_ResourceExtras.lua). The unit Power bar rows are in Specs_PowerBar.lua. Each row is the Schema row
-- its page binds, minus the card position; tools/tests/menu_editor_spec_equiv.lua holds every row to the page's control, its
-- gate and its disabled reason.

-- The Class Resources page builds each row from a table (Page:Controls: field, apply, policy, help) or by hand
-- (SwitchAt, SourceToggle, the section switches); the sections below list the same rows with the same fields and give each
-- one back as the declaration Page.BindRow builds (decl.spec: scope classpower, workspace binding, source/apply). The page
-- gates its controls in RefreshControlState; the gate functions answer the same questions from the saved values. A write
-- that changes a gate (a master switch, a shape, a width mode, a text slot) names dependents so the editor re-reads its rows.
local CP_REASON = "Applies class-resource value conversions or coupled layout and text settings."
local ROW_KIND = { flowToggle = "toggle", toggle = "toggle", switch = "toggle", sectionSwitch = "toggle", slider = "slider",
    dropdown = "dropdown", segment = "segment", textinput = "textinput" }
local SLOTS = { "Right", "Left", "Center" }
-- The Auto-Hide switches every resource section carries: label, key suffix, path suffix.
local AUTO_HIDE = { { "Independent of Player Frame visibility", "IndependentVisibility", "independent" },
    { "Hide out of combat", "HideOOC", "out_of_combat" }, { "Hide when full", "HideWhenFull", "when_full" },
    { "Hide when empty", "HideWhenEmpty", "when_empty" } }
local INDEPENDENT_TIP = "Uses this resource's Auto-Hide rules when Player Frame visibility hides Player. Player Power must be detached."
-- An empty foreground texture follows the All frames bar texture (ClassPowerConfig.ResolveTexture); the closed control names it.
local function FollowsBarTexture()
    local shared = M.GetGeneralDB().barTexture
    if type(shared) ~= "string" or shared == "" then shared = "Blizzard" end
    return { value = "", text = "Same as All frames", shown = shared }
end

-- Page.BindRow: the declaration a bound class-resource row carries.
local function Declaration(row, kind)
    local spec = { id = row.meta.controlId, kind = kind, key = row.field or row[2], labelKey = row.labelKey or row[4][1],
        scope = "classpower", applyDomain = "classpower", meta = row.meta, get = row.get, set = row.set, write = row.write,
        writeTargets = row.writeTargets, companionWrites = row.companionWrites, customSetReason = row.customSetReason or CP_REASON,
        source = row.source, apply = row.apply, defaultSource = function() return row[3] end, workspace = row.workspace }
    if kind == "slider" then
        spec.range = { row[4][2], row[4][3], row[4][4] }
        spec.roundStep = row.roundStep
    end
    return spec
end

-- The page's RefreshControlState, one gate per control group, answered from the saved values.
local function Gates(A)
    local Bars, BoolValue, Page = A.Bars, A.BoolValue, A.Page
    local function Player() return M.EnsureDB().player end
    local function PlayerOn() return BoolValue(Bars(), "showClassPower", true) end
    local function CpOn() return PlayerOn() or MSUF.ClassPowerConfig.OutputEnabled(Bars()) end
    local function ClassBar() return A.NormalizeClassPowerShape(Bars().classPowerShape) == "BAR" end
    local function PlayerDetached()
        local player = Player()
        return player and player.powerBarDetached == true or false
    end
    local function PlayerShape()
        local player = Player()
        return A.NormalizeDetachedPowerShape(player and player.detachedPowerBarShape)
    end
    local function PlayerTextOn()
        local player = Player()
        return player and A.PlayerPowerTextShown(player) or false
    end
    local function HpOn() return BoolValue(Bars(), "playerHPBarEnabled", false) end
    local function HpShape() return A.ResolvePlayerHPShape(Bars(), M.EnsureDB()) end
    local function HpTextOn() return HpOn() and BoolValue(Bars(), "playerHPBarTextEnabled", true) end
    local function HpCustom() return HpTextOn() and not BoolValue(Bars(), "playerHPBarUsePlayerText", true) end
    local function AltOn() return BoolValue(Bars(), "showAltMana", false) end
    local function AltTextOn() return AltOn() and BoolValue(Bars(), "altManaTextEnabled", false) end
    local function AltTextMode() return tostring(Bars().altManaTextMode or "PERCENT"):upper() end
    local gate = {
        cp = CpOn, cpPlayer = PlayerOn,
        cpWidth = function() return PlayerOn() and (Bars().classPowerWidthMode or "player") == "custom" end,
        cpBar = function() return CpOn() and ClassBar() end,
        cpNotBar = function() return CpOn() and not ClassBar() end,
        cpSync = function() return CpOn() and BoolValue(Bars(), "classPowerHideOOC", false) end,
        cpHashes = function() return CpOn() and BoolValue(Bars(), "showGuardianIronfur", false) end,
        dpb = PlayerDetached,
        dpbOrb = function() return PlayerDetached() and PlayerShape() == "ORB" end,
        dpbNotOrb = function() return PlayerDetached() and PlayerShape() ~= "ORB" end,
        dpbWidth = function()
            return PlayerDetached() and PlayerShape() ~= "ORB" and PowerBar.IsManualWidth(Bars())
        end,
        dpbText = function() return PlayerDetached() and PlayerTextOn() end,
        hp = HpOn,
        hpManual = function() return HpOn() and HpShape() ~= "ORB" and (Bars().playerHPBarWidthMode or "class") == "custom" end,
        hpOrb = function() return HpOn() and A.NormalizePlayerHPShape(Bars().playerHPBarShape) == "ORB" end,
        hpBar = function() return HpOn() and HpShape() == "BAR" end,
        hpNotOrb = function() return HpOn() and HpShape() ~= "ORB" end,
        hpText = HpTextOn,
        hpCustom = HpCustom,
        alt = AltOn,
        altWidth = function() return AltOn() and (Bars().altManaWidthMode or "player") == "custom" end,
        altText = AltTextOn,
        altSep = function() return AltTextOn() and Page.ALT_MANA_TEXT_JOINED[AltTextMode()] == true end,
        altHide = function() return AltTextOn() and A.HasPercent(AltTextMode()) end,
    }
    -- The "Hide % sign" toggles of a text slot follow that slot's format.
    local powerSlot = { Right = function(player) return player and (player.powerTextRight or player.powerTextMode) or "CURPERCENT" end,
        Left = function(player) return player and player.powerTextLeft or "NONE" end,
        Center = function(player) return player and player.powerTextCenter or "NONE" end }
    local hpSlot = { Right = "CURPERCENT", Left = "NONE", Center = "NONE" }
    for _, slot in ipairs(SLOTS) do
        gate["powerHide" .. slot] = function()
            return PlayerDetached() and PlayerTextOn() and A.HasPercent(powerSlot[slot](Player()))
        end
        gate["hpHide" .. slot] = function() return HpCustom() and A.HasPercent(Bars()["playerHPBarText" .. slot] or hpSlot[slot]) end
    end
    return gate
end

-- The hover reasons the page gives its control groups (RefreshControlState, RefreshAlternativeManaText), and the detached power
-- switch for the rows below it (the page gives those none).
local function Reasons(A, gate)
    local W = M.Widgets
    local function Flag(key, default) return function() return A.BoolValue(A.Bars(), key, default) end end
    local cp = W.TurnOnReason("Class Resource", gate.cp)
    local ooc = W.TurnOnReason("Hide out of combat", Flag("classPowerHideOOC", false))
    local alt = W.TurnOnReason("Show mana bar (dual resource)", Flag("showAltMana", false))
    local text = W.TurnOnReason("Show power text", Flag("altManaTextEnabled", false))
    local dpb = W.TurnOnReason("Detach from frame", gate.dpb)
    local hp = W.TurnOnReason("Extra Health Bar", Flag("playerHPBarEnabled", false))
    local hpText = W.ReasonChain(hp, W.TurnOnReason("Show HP text", Flag("playerHPBarTextEnabled", true)))
    local hpCustom = W.ReasonChain(hpText, W.TurnOffReason("Use Player HP text",
        function() return not Flag("playerHPBarUsePlayerText", true)() end))
    return { cp = cp, cpPlayer = W.TurnOnReason("Class Resource", gate.cpPlayer),
        alt = alt, hp = hp, hpText = hpText, hpCustom = hpCustom,
        altText = W.ReasonChain(alt, text), sync = W.ReasonChain(cp, ooc),
        dpb = dpb, dpbText = W.ReasonChain(dpb, W.SetValueReason("Power text", nil, gate.dpbText)) }
end

-- A row of the page's tables: its meta, the policy accessors (Page.RowAccessors) and its help text as the tip. RowAccessors
-- only asks its page to refresh after a write; the editor re-reads through the row's dependents instead.
local NO_PAGE = { refresh = function() end }

-- The registry key of a Class Resources row: the id A.Meta(path) gives it, without building a meta for each of ~170 rows
-- while the first lookup registers them.
local function ControlId(path) return "menu2.classpower.advanced." .. M.NormalizeControlPath(path) end

-- The registration helpers every section below shares. o: gate (a name of Gates or a function), needs (a name of
-- Reasons; false = the page gives the row none), dependents, declare (the declaration when it is not Page.BindRow's).
local function Helpers(K)
    local A = K.A
    local Meta, Page = A.Meta, A.Page
    local function Register(id, build, o)
        local gate = o.gate
        if type(gate) ~= "function" then gate = K.gate[gate] end
        Specs.AddRow(id, function(env)
            local row = build(env)
            local kind = ROW_KIND[row[1]]
            return { kind = kind, row = row, enabled = gate, dependents = o.dependents, beforeBind = row.beforeBind,
                readLabel = row.readLabel, writeLabel = row.writeLabel,
                reason = o.reason or K.reason[o.needs], value = o.value, spec = function() return (o.declare or Declaration)(row, kind) end }
        end)
    end
    K.Add = function(path, build, o) Register(ControlId(path), build, o or {}) end
    K.Register = Register
    K.Controls = function(prefix, sourceName, apply, rows, needs)
        local source = sourceName == "player" and A.Player or A.Bars
        for _, def in ipairs(rows) do
            local path = prefix .. "." .. def[2]
            local rowNeeds = def.needs
            if rowNeeds == nil then rowNeeds = needs end
            K.Add(path, function(env)
                local row = { def[1], def[2], def[3], def.args and def.args() or def[4], field = def.field, policy = def.policy,
                    apply = def.apply, labelKey = def.labelKey, meta = Meta(path) }
                row.get, row.set = Page.RowAccessors(NO_PAGE, row, source, apply)
                if def.powerSlot or (prefix == "player_hp.text" and row[4][2] == A.PLAYER_HP_TEXT_VALUES) then
                    local custom = def.field .. "Custom"
                    row.readLabel = function() return source()[custom] end
                    row.writeLabel = function(value) A.SetValue(source(), custom, value, apply) end
                end
                if def.powerSlot then
                    row.beforeBind = function(control)
                        control._msuf2TextFormat = Specs.TextFormat("player", true, def.field .. "HidePercentSymbol")
                    end
                elseif def.title then
                    row.beforeBind = function(control)
                        local label = row[4][1]
                        M.TrackRefresh(env.ctx, function()
                            local nextLabel = def.title()
                            if label == nextLabel then return end
                            label = nextLabel
                            M.Theme.SetTranslatedText(control._msuf2Title, M.Tr(label))
                        end)
                    end
                elseif def.followsBars then
                    row.beforeBind = function(control) control._msuf2EmptyChoice = FollowsBarTexture end
                end
                if def.help then row.tip = Tip(def.helpTitle or row[4][1], def.help) end
                if def.tip then row.tip = def.tip end
                return row
            end, { gate = def.gate, dependents = def.dependents, needs = rowNeeds, value = def.value })
        end
    end
    -- Page:SwitchAt: a toggle on a source key. o adds source ("player" or bars), default, apply, tip.
    K.Switch = function(path, label, key, o)
        local source = o.source == "player" and A.Player or A.Bars
        K.Add(path, function()
            return { "switch", key, o.default == true, { label }, meta = Meta(path), tip = o.tip,
                get = function() return A.BoolValue(source(), key, o.default == true) end,
                write = { call = A.SetValue, source = source, args = { o.apply } } --[[schema setter: AdvancedClassPower.1]] }
        end, o)
    end
    -- Page:SourceToggle: the "Hide % sign" switches.
    K.HideToggle = function(path, label, key, o)
        local isPlayer = o.source == "player"
        local source = isPlayer and A.Player or A.Bars
        K.Add(path, function()
            return { "flowToggle", key, false, { label }, workspace = "classpower", meta = Meta(path),
                get = function() return A.HidePercentValue(source(), key) end,
                customSetReason = DETACH, companionWrites = { "player.hpPowerTextOverride" },
                write = { call = isPlayer and A.SetPlayerTextValue or A.SetValue, source = not isPlayer and source or nil,
                    keyOnly = isPlayer, boolean = true, args = { o.apply } } --[[schema setter: J5.ClassPower.SourceToggle]] }
        end, o)
    end
    -- The master switch of a section: always reachable. fields: get, write or set, tip, companion writes.
    K.Master = function(path, id, label, fields, dependents)
        K.Add(path, function()
            local row = { "sectionSwitch", id, nil, { label }, workspace = "classpower", meta = Meta(path) }
            for key, value in pairs(fields) do row[key] = value end
            return row
        end, { dependents = dependents })
    end
    -- The four Auto-Hide switches of a section; o.only limits them to the named path suffixes.
    K.AutoHide = function(path, keyPrefix, o)
        for _, def in ipairs(AUTO_HIDE) do
            if not o.only or o.only[def[3]] then
                K.Switch(path .. "." .. def[3], def[1], keyPrefix .. def[2], { apply = o.apply, gate = o.gate, needs = o.needs,
                    dependents = o.dependents and o.dependents[def[3]], declare = o.declare,
                    tip = def[3] == "independent" and o.independentTip or nil })
            end
        end
    end
end

local function Kit()
    local A = M.ClassPowerPageParts
    local gate = Gates(A)
    local K = { A = A, gate = gate, reason = Reasons(A, gate) }
    Helpers(K)
    return K
end

-- Class Resource: layout, behavior, appearance, Auto-Hide and the Druid forms.
local function RegisterClassResource(K)
    local A = K.A
    local VT = A.VT
    K.Master("layout.enabled", "cpEnable", "Class Resource", {
        get = function() return A.BoolValue(A.Bars(), "showClassPower", true) end,
        write = { call = A.SetValue, source = A.Bars, args = { A.ApplyClassPowerSource } }, --[[schema setter: AdvancedClassPower.3]]
        tip = Specs.Tip("Class Resource") }, true)
    local SHAPES = VT("BAR", "Bar", "CIRCLE", "Circle", "DIAMOND", "Diamond", "HEX", "Hex")
    local WIDTH_MODES = M.WidthModeValues(VT("player", "Player frame", "auto_pips", "Auto fit pips", "cooldown", "Essential Cooldowns", "utility",
        "Utility Cooldowns", "tracked_buffs", "Tracked Buffs", "custom", "Custom"), function() return A.Bars().classPowerWidthMode end)
    K.Controls("layout", "bars", A.ApplyClassPower, {
        { "dropdown", "shape", "BAR", { "Class Resource shape", SHAPES }, field = "classPowerShape", gate = "cp", dependents = true },
        -- The title follows the shape, the id label does not.
        { "slider", "height", 4, { "Height", 2, 30, 1 }, field = "classPowerHeight", gate = "cpPlayer", needs = "cpPlayer",
            title = function() return A.NormalizeClassPowerShape(A.Bars().classPowerShape) == "BAR" and "Height" or "Pip size" end },
        { "dropdown", "widthMode", "player", { "Width mode", WIDTH_MODES }, field = "classPowerWidthMode", apply = A.ApplyClassPowerSource,
            help = "Auto fit pips is active only for Circle, Diamond and Hex. It uses pip count x pip size plus gaps.",
            gate = "cpPlayer", needs = "cpPlayer", dependents = true },
        { "slider", "width", 0, { "Width", 30, 800, 1 }, field = "classPowerWidth", policy = "customWidth",
            gate = "cpWidth", needs = false,
            value = { "Width mode", "Custom" }, apply = A.ApplyClassPowerSource },
        { "slider", "x", 0, { "X", -800, 800, 1 }, field = "classPowerOffsetX", gate = "cpPlayer", needs = "cpPlayer" },
        { "slider", "y", 0, { "Y", -800, 800, 1 }, field = "classPowerOffsetY", gate = "cpPlayer", needs = "cpPlayer" },
        { "slider", "level", 5, { "Layer (1-30)", 1, 30, 1 }, field = "classPowerFrameLevelOffset", gate = "cp",
            tip = Tip("Layer (1-30)", "Orders the class resource bar and pips. Their numbers and rune times use Text layer "
                .. "(1-30) instead.") },
    }, "cp")
    K.Add("layout.shape_alignment", function()
        return { "segment", "alignment", nil, { "Shape alignment", VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right") },
            meta = A.Meta("layout.shape_alignment"), get = function() return A.NormalizeClassPowerShapeAlign(A.Bars().classPowerShapeAlign) end,
            customSetReason = FILL, write = { source = A.Bars, convert = A.NormalizeClassPowerShapeAlign, after = A.ApplyClassPower }
                --[[schema setter: H4.AdvancedClassPower.2]] }
    end, { gate = "cpNotBar", needs = "cp", value = { "Class Resource shape", "Circle / Diamond / Hex" } })

    K.Controls("behavior", "bars", A.ApplyClassPower, {
        { "flowToggle", "anchor", false, { "Anchor to Essential Cooldown" }, field = "classPowerAnchorToCooldown", gate = "cpPlayer", needs = "cpPlayer" },
        { "flowToggle", "charged", true, { "Show empowered combo points" }, field = "showChargedComboPoints", gate = "cp" },
        { "flowToggle", "text", false, { "Show resource text" }, field = "classPowerShowText", gate = "cp" },
        { "flowToggle", "rune", true, { "Show rune time (per rune)" }, field = "runeShowTime", gate = "cp" },
        { "flowToggle", "reverse", false, { "Fill right-to-left" }, field = "classPowerFillReverse", gate = "cp" },
        { "flowToggle", "sweeping", false, { "Show Sweeping Strikes (Arms)" }, field = "showSweepingStrikes", gate = "cp",
            helpTitle = "Sweeping Strikes",
            help = "Arms only. Shows actual aura charges in a segmented bar, using the same native display as Fury Whirlwind. "
                .. "These two trackers use a bar with static dividers; aura values are never read by the addon. "
                .. "Appearance changes during combat apply after combat." },
        { "flowToggle", "ele", false, { "Show Maelstrom bar (Elemental)" }, field = "showEleMaelstrom", gate = "cp" },
        { "flowToggle", "ebon", true, { "Show Ebon Might duration (Augmentation)" }, field = "showEbonMight", gate = "cp",
            helpTitle = "Ebon Might On Player Power",
            help = "Augmentation Evoker only. The Player power bar shows the remaining Ebon Might duration instead of Mana, and "
                .. "uses the Power bar settings for width, height, position, textures and text. Essence stays an "
                .. "ordinary Class Resource, and Mana is available through the alt mana bar. Turn this off to get a normal "
                .. "Mana bar back." },
        { "flowToggle", "shadow", false, { "Show Insanity bar (Shadow)" }, field = "showShadowMana", gate = "cp" },
        { "flowToggle", "ironfur", false, { "Show Ironfur tracker (Guardian)" }, field = "showGuardianIronfur", gate = "cp",
            dependents = true, helpTitle = "Guardian Ironfur Tracker",
            help = "In Bear Form, replaces the empty Guardian class-resource slot with an estimated Ironfur lifetime bar. Each "
                .. "successful cast adds one moving marker; Ursoc's Endurance and Guardian of Elune are included." },
        { "flowToggle", "ironfurHashes", true, { "Show Ironfur cast markers" }, field = "guardianIronfurShowHashLines", gate = "cpHashes",
            helpTitle = "Ironfur cast markers",
            help = "Shows one moving marker for each active Ironfur cast." },
        { "flowToggle", "prediction", true, { "Show resource prediction" }, field = "classPowerShowPrediction", gate = "cp" },
        { "flowToggle", "smooth", false, { "Smooth fill" }, field = "classPowerSmoothFill", apply = A.ApplyClassPowerSmoothing,
            gate = "cp", helpTitle = "Class Resource Smooth Fill",
            help = "Smooths resource changes. Runes, Essence recharge, and timers keep their own animation." },
    }, "cp")

    K.Controls("style.resources", "bars", A.ApplyClassPowerVisuals, {
        { "flowToggle", "color", true, { "Color by resource type" }, field = "classPowerColorByType", gate = "cp" },
        { "dropdown", "comboColor", "default", { "Combo point colors", VT("default", "Resource color", "ramp", "Combo ramp", "custom",
            "Custom slots") }, field = "classPowerComboPointColorMode", policy = "comboColorMode", gate = "cp" },
        { "dropdown", "fgTex", "", { "Foreground texture", function() return A.TextureValues("Same as All frames") end },
            field = "classPowerTexture", gate = "cp", followsBars = true },
        { "dropdown", "bgTex", "", { "Background texture", function() return A.TextureValues("Same as foreground texture") end },
            field = "classPowerBgTexture", gate = "cp" },
        { "dropdown", "chargedBg", "auto", { "Empowered point background", VT("auto", "Darkened fill color", "custom", "Custom color") },
            field = "chargedComboPointBgMode", gate = "cp",
            help = "The fill of an empowered combo point uses the Empowered / Charged color. Custom uses the Background color "
                .. "chosen for Empowered / Charged in Colors > Class Resource Colors, with its own opacity." },
    }, "cp")
    K.Controls("style.opacity", "bars", A.ApplyClassPowerVisuals, {
        { "slider", "chargedBgAlpha", 1, { "Empowered background opacity (%)", 0, 100, 5 }, field = "chargedComboPointBgAlpha", policy = "alpha",
            gate = "cp" },
    }, "cp")
    K.Controls("style.text", "bars", A.ApplyClassPowerText, {
        { "dropdown", "mode", "AUTO", { "Resource text", A.CLASS_POWER_TEXT_MODE_VALUES }, field = "classPowerTextMode", gate = "cp",
            tip =Tip("Resource Text", "Automatic keeps each resource's established text, such as Current for Combo Points and "
                .. "Current / Maximum for Vengeance Soul Fragments. The explicit modes override only the central resource value; "
                .. "Rune timers, Ebon Might duration and the Ironfur stack counter keep their native formats.") },
        { "slider", "font", 16, { "Font size", 6, 32, 1 }, field = "classPowerFontSize", gate = "cp" },
        { "slider", "layer", 5, { "Text layer (1-30)", 1, 30, 1 }, field = "classPowerTextLayer", apply = A.ApplyClassPower,
            gate = "cp", tip = Tip("Text layer (1-30)", "Orders Class Resource numeric text and Rune times independently "
                .. "from the Class Resource bar and Player Power text.") },
        { "dropdown", "textAnchor", "CENTER", { "Alignment", VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right") },
            field = "classPowerTextAlign", gate = "cp" },
        { "slider", "textX", 0, { "Text X", -200, 200, 1 }, field = "classPowerTextOffsetX", gate = "cp" },
        { "slider", "textY", 0, { "Text Y", -200, 200, 1 }, field = "classPowerTextOffsetY", gate = "cp" },
    }, "cp")
    K.Controls("style.opacity", "bars", A.ApplyClassPower, {
        { "slider", "bg", .3, { "Background opacity (%)", 0, 100, 1 }, field = "classPowerBgAlpha", policy = "alpha", gate = "cp" },
        { "slider", "filled", 1, { "Filled opacity (%)", 0, 100, 5 }, field = "classPowerFilledAlpha", policy = "alpha", gate = "cp" },
        { "slider", "empty", .3, { "Empty opacity (%)", 0, 100, 5 }, field = "classPowerEmptyAlpha", policy = "alpha", gate = "cp" },
    }, "cp")
    K.Controls("style.pips", "bars", A.ApplyClassPower, {
        { "slider", "separator", 1, { "Separator", 0, 4, 1 }, field = "classPowerTickWidth", gate = "cpBar" },
        { "slider", "outline", 1, { "Outline", 0, 4, 1 }, field = "classPowerOutline", gate = "cpBar" },
        { "slider", "gap", 0, { "Pip gap", 0, 8, 1 }, field = "classPowerGap", gate = "cp" },
    }, "cp")

    K.AutoHide("visibility", "classPower", { apply = A.ApplyClassPower, gate = "cp", needs = "cp", dependents = { out_of_combat = true } })
    K.Switch("visibility.sync_player_power_ooc", "Hide player power with Class Resource", "classPowerSyncPlayerPowerOOC", {
        apply = A.ApplyClassPower, gate = "cpSync", needs = "sync", tip = Tip("Hide player power with Class Resource",
            "When Hide out of combat is enabled, hide the Player Power bar and its text with Class Resource. Player Power returns "
            .. "in combat. Edit Mode keeps them visible.") })

    local FORM_CHOICES = VT(1, "Show bar and text", 2, "Hide bar", 3, "Hide text", 4, "Hide bar and text")
    K.Controls("druid_forms", "bars", A.ApplyClassPower, {
        { "dropdown", "caster", 1, { "Caster Form", FORM_CHOICES }, field = "classPowerCasterVisibility" },
        { "dropdown", "cat", 1, { "Cat Form", FORM_CHOICES }, field = "classPowerCatVisibility" },
        { "dropdown", "bear", 1, { "Bear Form", FORM_CHOICES }, field = "classPowerBearVisibility" },
        { "dropdown", "moonkin", 1, { "Moonkin Form", FORM_CHOICES }, field = "classPowerMoonkinVisibility" },
    })
    local CAT = VT("power", "Energy (Player Power)", "class", "Combo points (Class Resource)", "mana", "Mana (Alternative Mana)",
        "none", "Not shown")
    local BEAR = VT("power", "Rage (Player Power)", "mana", "Mana (Alternative Mana)", "none", "Not shown")
    K.Controls("druid_forms.arrangement", "bars", A.ApplyClassPower, {
        { "flowToggle", "enabled", false, { "Arrange resources per form" }, field = "druidFormResourceLayout",
            help = "Off keeps every bar at its own position in every form. The order needs a detached Player Power bar that is "
                .. "not anchored to the Class Resource; otherwise only the shown/hidden choice applies." },
        { "dropdown", "cat1", "power", { "Cat Form: first", CAT }, field = "druidCatResourceOrder1" },
        { "dropdown", "cat2", "class", { "Cat Form: second", CAT }, field = "druidCatResourceOrder2" },
        { "dropdown", "cat3", "mana", { "Cat Form: third", CAT }, field = "druidCatResourceOrder3" },
        { "dropdown", "bear1", "power", { "Bear Form: first", BEAR }, field = "druidBearResourceOrder1" },
        { "dropdown", "bear2", "mana", { "Bear Form: second", BEAR }, field = "druidBearResourceOrder2" },
        { "slider", "gap", 2, { "Gap between bars", 0, 20, 1 }, field = "druidFormResourceGap" },
    })
    -- The page's header button: its click confirms, then runs the setup as one undo step.
    Specs.AddRow(ControlId("quick_setup.class_bar"), function()
        local meta = A.Meta("quick_setup.class_bar", "action", { confirmRequired = true })
        return { kind = "button", history = true, action = A.ConfirmQuickSetup, spec = function()
            return { id = meta.controlId, kind = "button", labelKey = "Quick Setup: Class Bar", scope = "classpower",
                applyDomain = "quickSetup", meta = meta, actionKey = meta.actionKey, settingPath = meta.settingKey,
                setting = Schema.FromMeta(meta) }
        end }
    end)
end

local function SetPlayerPowerDetached(A, value)
    local player = A.Player()
    player.powerBarDetached = value and true or false
    if value then
        player.showPowerBar = true
        if player.detachedPowerBarSyncClassPower == nil then player.detachedPowerBarSyncClassPower = true end
        if player.detachedPowerBarAnchorToClassPower == nil then player.detachedPowerBarAnchorToClassPower = true end
        SeedDetached(player)
    end
    A.ApplyDetachedPowerSource()
end

-- The detached Player power bar: the switch, its layout, shape, outline and text (the Power part's Class Resources rows).
local function RegisterDetachedPower(K)
    local A = K.A
    local VT = A.VT
    K.Master("detached_power.enabled", "dpbUse", "Detached player power", {
        get = function() return A.Player().powerBarDetached == true end,
        customSetReason = DETACH,
        companionWrites = Schema.Fields({ "player" }, { "showPowerBar", "detachedPowerBarSyncClassPower",
            "detachedPowerBarAnchorToClassPower", "detachedPowerBarOffsetX", "detachedPowerBarOffsetY",
            "detachedPowerBarHeight", "detachedPowerBarFrameLevelOffset" }).recordPaths,
        set = function(value) SetPlayerPowerDetached(A, value) end,
        tip = Tip("Detached Player Power", "Moves the Player power bar out of the unit frame. Anchor connects it to the Class "
            .. "Resources stack; Sync only follows the stack width. In Automatic mode, Augmentation Evoker uses this bar for Ebon "
            .. "Might; an explicit Mana selection keeps it as Mana.") }, true)
    K.Switch("detached_power.layout.smooth_fill", "Smooth fill", "powerSmoothFill", { source = "player",
        apply = A.ApplyDetachedPlayerPowerSmoothing, gate = "dpb", needs = "dpb" })
    local widthModes = M.WidthModeValues(PowerBar.widthModes, function() return A.Bars().detachedPowerBarWidthMode end)
    K.Controls("detached_power.layout", "bars", A.ApplyDetachedPowerSource, {
        { "dropdown", "mode", "manual", { "Width mode", widthModes }, field = "detachedPowerBarWidthMode",
            policy = "nilDefaultDropdown", gate = "dpbNotOrb", dependents = true },
    }, "dpb")
    K.Controls("detached_power.layout", "player", A.ApplyDetachedPowerBar, {
        { "flowToggle", "anchor", false, { "Anchor to Class Resource" }, field = "detachedPowerBarAnchorToClassPower", gate = "dpb",
            tip = Tip("Anchor To Class Resource", "Keeps detached Player power attached to the Class Resource bar. Player power "
                .. "controls are disabled while this connection is active.") },
        { "flowToggle", "sync", true, { "Sync width to Class Resource" }, field = "detachedPowerBarSyncClassPower",
            apply = A.ApplyDetachedPowerSource, gate = "dpb", tip = Tip("Sync Width", "Uses the Class Resource width for detached "
                .. "Player power without making Class Resources own the Player power controls.") },
        { "slider", "width", 0, { "Detached bar width", 10, 800, 1 }, field = "detachedPowerBarWidth", policy = "detachedPowerWidth",
            apply = A.ApplyDetachedPowerSource, gate = "dpbWidth", value = { "Width mode", "Manual" }, dependents = true,
            tip = PowerBar.playerWidthTip },
        { "slider", "orbSize", 54, { "Orb size", 20, 160, 1 }, field = "detachedPowerOrbSize", gate = "dpbOrb" },
        { "slider", "x", 0, { "X", -1000, 1000, 1 }, field = "detachedPowerBarOffsetX", gate = "dpb" },
        { "slider", "y", -4, { "Y", -1000, 1000, 1 }, field = "detachedPowerBarOffsetY", gate = "dpb" },
        { "slider", "height", 6, { "Detached bar height", 2, 800, 1 }, field = "detachedPowerBarHeight", gate = "dpbNotOrb" },
        { "slider", "layer", 6, { "Detached bar layer (1-30)", 1, 30, 1 }, field = "detachedPowerBarFrameLevelOffset", gate = "dpb",
            tip = Tip("Detached bar layer (1-30)", "Orders only the detached power bar, not the class resource pips or their text.") },
    }, "dpb")
    K.Add("layout.independent_powerbar_shape", function()
        local function Normalize(value) return A.NormalizeDetachedPowerShape(value) end
        return { "dropdown", "cpPowerShape", nil, { "Powerbar shape (independent)", VT("BAR", "Bar", "ROUND", "Round", "CRYSTAL",
            "Crystal", "ORB", "Orb") }, workspace = "classpower",
            meta = A.Meta("layout.independent_powerbar_shape", "setting", { settingKey = "player.detachedPowerBarShape" }),
            get = function() return Normalize(A.Player().detachedPowerBarShape) end,
            customSetReason = DETACH, companionWrites = { "player.detachedPowerOrbSize" },
            set = function(value)
                local player = A.Player()
                player.detachedPowerBarShape = Normalize(value)
                if player.detachedPowerBarShape == "ORB" and player.detachedPowerOrbSize == nil then player.detachedPowerOrbSize = 54 end
                A.ApplyDetachedPowerSource()
            end,
            tip = Tip("Independent Powerbar Shape", "Changes only the detached Player Powerbar. Class Resource shape on the left "
                .. "changes only Class Resources.") }
    end, { gate = "dpb", needs = "dpb", dependents = true })
    -- The Border switch and its thickness (unit.power.powerbarborder*, Specs_Health) are this same setting while the bar is detached.
    K.Controls("detached_power.textures", "bars", A.ApplyDetachedPowerBar, {
        { "slider", "outline", 1, { "Power bar outline", 0, 8, 1 }, field = "detachedPowerBarOutline", policy = "playerPowerOutline",
            apply = A.ApplyDetachedPowerBarOutline, gate = "dpb", dependents = true,
            tip = Tip("Power Bar Outline", "Edge strength of every detached "
                .. "Player power shape, including Bar, Round, Crystal and Orb. 0 disables only that edge.") },
    }, "dpb")
    K.Controls("detached_power.text", "player", A.ApplyDetachedPowerText, {
        { "flowToggle", "onBar", false, { "Power text on bar" }, field = "detachedPowerBarTextOnBar", policy = "detachedTextOnBar",
            gate = "dpb", needs = "dpb", tip = Tip("Power Text On Bar", "Places Player power text on the detached power bar. When off, the same "
                .. "Player power text remains positioned by the normal text layout.") },
        { "dropdown", "preset", nil, { "Power text", A.DETACHED_POWER_TEXT_PRESET_VALUES }, policy = "detachedTextPreset", gate = "dpb",
            needs = "dpb", dependents = true, tip = Tip("Power Text", "Simple presets for Player power text while detached power is managed by "
                .. "Class Resources. Custom Slots means the existing slot layout is kept until you choose a preset.") },
        { "dropdown", "right", "CURPERCENT", { "Right slot", A.DETACHED_POWER_SLOT_VALUES }, field = "powerTextRight", gate = "dpbText",
            powerSlot = true, dependents = true },
        { "dropdown", "left", "NONE", { "Left slot", A.DETACHED_POWER_SLOT_VALUES }, field = "powerTextLeft", gate = "dpbText",
            powerSlot = true, dependents = true },
        { "dropdown", "center", "NONE", { "Center slot", A.DETACHED_POWER_SLOT_VALUES }, field = "powerTextCenter", gate = "dpbText",
            powerSlot = true, dependents = true },
        { "dropdown", "sep", "", { "Delimiter", A.DETACHED_POWER_SEPARATORS }, field = "powerTextSeparator", gate = "dpbText", dependents = true },
        { "slider", "size", 14, { "Power text size", 6, 48, 1 }, policy = "detachedTextSize", gate = "dpbText",
            tip = Tip("Selected slot size", "Font size of the slot picked in Text slots only. Slots you never resize keep the "
                .. "normal text size.") },
        { "slider", "x", -4, { "Text X", -300, 300, 1 }, field = "powerOffsetX", gate = "dpbText",
            tip = Tip("Text X", "Moves all detached Player power text slots together. Slot X and Slot Y move each slot on top of that.") },
        { "slider", "y", 4, { "Text Y", -300, 300, 1 }, field = "powerOffsetY", gate = "dpbText" },
        { "slider", "layer", 2, { "Text layer (1-30)", 1, 30, 1 }, field = "powerTextLayer", gate = "dpbText",
            tip = Tip("Text layer (1-30)", "Orders the Player Power text, including the Ebon Might time. The visible Essence "
                .. "count belongs to Class Resource text.") },
    }, "dpbText")
    for _, slot in ipairs(SLOTS) do
        K.HideToggle("detached_power.text.powerText" .. slot .. "HidePercentSymbol", "Hide " .. slot:lower() .. " % sign",
            "powerText" .. slot .. "HidePercentSymbol", { source = "player", apply = A.ApplyDetachedPowerText, gate = "powerHide" .. slot,
                needs = "dpbText", dependents = true, value = { slot .. " slot", "Percent" } })
    end
    -- The catalog kept the original Class Resources ID for this shared
    -- Player outline. Use the same per-field font owner as every other frame.
    Specs.AddRow(ControlId("detached_power.text.outline"), function(env)
        local outline = M.GlobalFontsParts.Rows.outline
        local row = { "segment", "outline", nil, { "Player text outline", A.DETACHED_POWER_TEXT_OUTLINE_VALUES },
            meta = A.Meta("detached_power.text.outline", "setting"), domain = "global",
            get = outline.get, set = outline.set, customSetReason = outline.reason,
            companionWrites = { "player.fontStyle.boldText", "player.fontStyle.noOutline" } }
        return { kind = "segment", row = row, enabled = outline.enabled, tip = Tip(row[4][1], outline.help),
            invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", env.unit) }
    end)
    for index, axis in ipairs({ "X", "Y" }) do
        K.Add("detached_power.text.slot_offset." .. axis:lower(), function()
            local function Key()
                local x, y = A.DetachedTextOffsetKeys()
                return index == 1 and x or y
            end
            return { "slider", "slider", 0, { "Slot " .. axis, -300, 300, 1 }, workspace = "classpower",
                meta = A.Meta("detached_power.text.slot_offset." .. axis:lower(), "setting", { step = 1, roundStep = true }),
                get = function() return tonumber(A.Player()[Key()]) or 0 end,
                customSetReason = "Resolves the currently selected record or text slot at input time.",
                companionWrites = { "player.hpPowerTextOverride" },
                set = function(value) A.SetPlayerTextValue(Key(), value, A.ApplyDetachedPowerText) end }
        end, { gate = "dpbText", needs = "dpbText" })
    end
    K.AutoHide("detached_power.visibility", "playerPower", { apply = A.ApplyDetachedPowerBar, gate = "dpb", needs = "dpb",
        independentTip = Tip("Independent of Player Frame visibility", INDEPENDENT_TIP) })
end

-- The second (extra) Player health bar.
local function RegisterExtraHealth(K)
    local A = K.A
    K.Master("player_hp.enabled", "hpUse", "Extra Health Bar", {
        get = function() return A.BoolValue(A.Bars(), "playerHPBarEnabled", false) end,
        write = { call = A.SetValue, source = A.Bars, args = { A.ApplyPlayerHPBar } }, --[[schema setter: AdvancedClassPower.11]]
        tip = Tip("Extra health bar", "Shows a second player health bar. The player frame keeps its own health bar, so health "
            .. "can show twice.") }, true)
    K.Controls("player_hp.layout", "bars", A.ApplyPlayerHPBar, {
        { "dropdown", "anchor", "CLASS_TOP", { "Anchor", A.PLAYER_HP_ANCHOR_VALUES }, field = "playerHPBarAnchor", gate = "hp",
            tip = Tip("Anchor", "Power anchors use the Player power bar when it is visible; otherwise the extra health bar falls back "
                .. "to the Class Resource anchor.") },
        { "dropdown", "widthMode", "class", { "Width mode", A.PLAYER_HP_WIDTH_VALUES }, field = "playerHPBarWidthMode", gate = "hp",
            dependents = true, tip = Tip("Width Mode", "Class Resource and Player Power follow existing frames. Custom uses the "
                .. "slider below. Width is resolved only during layout refresh.") },
        { "slider", "manualWidth", 0, { "Custom width", 20, 1200, 1 }, field = "playerHPBarWidth", policy = "customWidth",
            gate = "hpManual", needs = false,
            value = { "Width mode", "Custom" } },
        { "dropdown", "shape", "BAR", { "HP shape", A.PLAYER_HP_SHAPE_VALUES }, field = "playerHPBarShape", gate = "hp",
            dependents = true, tip = Tip("Shape", "Bar keeps the normal statusbar. Follow Player Power mirrors the independent "
                .. "detached Player power shape. Orb uses a single vertical fill.") },
        { "slider", "orbSize", 54, { "Orb size", 20, 160, 1 }, field = "playerHPBarOrbSize", gate = "hpOrb", needs = "hp",
            value = { "HP shape", "Orb" },
            tip = Tip("Orb Size", "Used only when Shape is Orb. Follow Player Power inherits the Player "
                .. "power orb size instead.") },
        { "slider", "height", 6, { "Height", 2, 80, 1 }, field = "playerHPBarHeight", gate = "hpNotOrb" },
        { "flowToggle", "smooth", false, { "Smooth fill" }, field = "playerHPBarSmoothFill", gate = "hp",
            tip = Tip("Smooth fill", "The second health bar glides to each new value. Off: it jumps there at once.") },
        { "slider", "gap", 2, { "Gap", 0, 60, 1 }, field = "playerHPBarGap", gate = "hp" },
        { "slider", "x", 0, { "X", -1000, 1000, 1 }, field = "playerHPBarOffsetX", gate = "hp" },
        { "slider", "y", 0, { "Y", -1000, 1000, 1 }, field = "playerHPBarOffsetY", gate = "hp" },
        { "slider", "layer", 7, { "Layer (1-30)", 1, 30, 1 }, field = "playerHPBarFrameLevelOffset", gate = "hp" },
    }, "hp")
    K.AutoHide("player_hp.visibility", "playerHPBar", { apply = A.ApplyPlayerHPBar, gate = "hp", needs = "hp",
        independentTip = Tip("Independent of Player Frame visibility", INDEPENDENT_TIP) })
    K.Controls("player_hp.textures", "bars", A.ApplyPlayerHPBar, {
        { "dropdown", "color", "GLOBAL", { "Color", A.PLAYER_HP_COLOR_VALUES }, field = "playerHPBarColorMode", gate = "hp",
            dependents = true, tip = Tip("Color", "Global follows the normal MSUF health color mode. Class Color forces your "
                .. "class color. Dark Mode forces the configured dark bar color. Health gradient colors only this bar by "
                .. "current health.") },
        { "dropdown", "fg", "", { "Foreground texture", function() return A.TextureValues("Same as All frames") end },
            field = "playerHPBarTexture", apply = A.ApplyPlayerHPTextures, gate = "hpBar", followsBars = true },
        { "dropdown", "bg", "", { "Background texture", function() return A.TextureValues("Same as foreground texture") end },
            field = "playerHPBarBgTexture", apply = A.ApplyPlayerHPTextures, gate = "hpBar",
            tip = Tip("Background Texture", "Visible behind the filled health. At full health the fill covers the background; "
                .. "Outline 0 does not disable this texture.") },
        { "slider", "bgAlpha", .35, { "Background opacity (%)", 0, 100, 1 }, field = "playerHPBarBgAlpha", policy = "alpha", gate = "hp" },
        { "slider", "outline", 1, { "Outline", 0, 8, 1 }, field = "playerHPBarOutline", gate = "hp",
            tip = Tip("Outline", "Controls only the extra health bar outline. Bar uses four outside border edges; shapes use their "
                .. "fixed edge texture. 0 disables only the outline.") },
    }, "hp")
    K.Switch("player_hp.text.enabled", "Show HP text", "playerHPBarTextEnabled", { default = true, apply = A.ApplyPlayerHPText,
        gate = "hp", needs = "hp", dependents = true, tip = Tip("Health text", "Controls only the extra health bar. The player "
            .. "frame's own health text stays separate.") })
    K.Switch("player_hp.text.use_player_text", "Use Player HP text", "playerHPBarUsePlayerText", { default = true,
        apply = A.ApplyPlayerHPText, gate = "hpText", needs = "hpText", dependents = true, tip = Tip("Use player health text", "Uses the player "
            .. "frame's health text settings and copies its text when it is current. Text X and Text Y still belong to this bar.") })
    K.Controls("player_hp.text", "bars", A.ApplyPlayerHPText, {
        { "dropdown", "right", "CURPERCENT", { "Right slot", A.PLAYER_HP_TEXT_VALUES }, field = "playerHPBarTextRight",
            gate = "hpCustom", needs = "hpCustom", dependents = true },
        { "dropdown", "left", "NONE", { "Left slot", A.PLAYER_HP_TEXT_VALUES }, field = "playerHPBarTextLeft", gate = "hpCustom",
            needs = "hpCustom", dependents = true },
        { "dropdown", "center", "NONE", { "Center slot", A.PLAYER_HP_TEXT_VALUES }, field = "playerHPBarTextCenter",
            gate = "hpCustom", needs = "hpCustom", dependents = true },
        { "dropdown", "sep", "", { "Delimiter", A.DETACHED_POWER_SEPARATORS }, field = "playerHPBarTextSeparator", gate = "hpCustom",
            needs = "hpCustom" },
        { "flowToggle", "reverse", false, { "Reverse order" }, field = "playerHPBarTextReverse", gate = "hpCustom", needs = "hpCustom" },
        { "slider", "size", 14, { "Text size", 6, 48, 1 }, field = "playerHPBarTextSize", gate = "hpCustom", needs = "hpCustom" },
        { "slider", "x", 0, { "Text X", -300, 300, 1 }, field = "playerHPBarTextOffsetX", gate = "hpText" },
        { "slider", "y", 0, { "Text Y", -300, 300, 1 }, field = "playerHPBarTextOffsetY", gate = "hpText" },
    }, "hpText")
    for _, slot in ipairs(SLOTS) do
        K.HideToggle("player_hp.text.playerHPBarText" .. slot .. "HidePercentSymbol", "Hide " .. slot:lower() .. " % sign",
            "playerHPBarText" .. slot .. "HidePercentSymbol", { apply = A.ApplyPlayerHPText, gate = "hpHide" .. slot, needs = "hpCustom",
                value = { slot .. " slot", "Percent" } })
    end
end

-- The alternative mana bar.
local function RegisterAltMana(K)
    local A = K.A
    K.Master("alternative_mana.enabled", "altToggle", "Show mana bar (dual resource)", {
        get = function() return A.BoolValue(A.Bars(), "showAltMana", false) end,
        write = { call = A.SetValue, source = A.Bars, args = { A.ApplyClassPower } } --[[schema setter: AdvancedClassPower.12]] }, true)
    K.Controls("alternative_mana.layout", "bars", A.ApplyClassPower, {
        { "dropdown", "widthMode", "player", { "Width mode", A.ALT_MANA_WIDTH_VALUES }, field = "altManaWidthMode", gate = "alt",
            dependents = true },
        { "slider", "width", 0, { "Custom width", 20, 1200, 1 }, field = "altManaWidth", policy = "customWidth",
            gate = "altWidth", value = { "Width mode", "Custom" } },
        { "slider", "height", 4, { "Height", 2, 30, 1 }, field = "altManaHeight", gate = "alt" },
        { "slider", "x", 0, { "X", -1000, 1000, 1 }, field = "altManaOffsetX", gate = "alt" },
        { "slider", "y", -2, { "Y", -50, 50, 1 }, field = "altManaOffsetY", gate = "alt" },
    }, "alt")
    K.Switch("alternative_mana.smooth_fill", "Smooth fill", "altManaSmoothFill", { apply = A.ApplyClassPowerSmoothing, gate = "alt",
        needs = "alt" })
    K.AutoHide("alternative_mana.visibility", "altMana", { apply = A.ApplyClassPower, gate = "alt", needs = "alt",
        independentTip = Tip("Independent of Player Frame visibility", INDEPENDENT_TIP) })
    K.Controls("alternative_mana.text", "bars", A.ApplyClassPower, {
        { "flowToggle", "enabled", false, { "Show power text" }, field = "altManaTextEnabled", gate = "alt", dependents = true,
            tip = Tip("Power text", "Off by default. Moves, fades and hides with the alt mana bar and uses the All frames "
                .. "font and number style.") },
        { "dropdown", "mode", "PERCENT", { "Format", A.Page.ALT_MANA_TEXT_VALUES }, field = "altManaTextMode", gate = "altText",
            dependents = true, needs = "altText" },
        { "dropdown", "sep", "/", { "Delimiter", A.DETACHED_POWER_SEPARATORS }, field = "altManaTextSeparator", gate = "altSep",
            needs = "altText", value = { "Format", "Current / Max" } },
        { "dropdown", "anchor", "center", { "Position", A.TEXT_SLOT_VALUES }, field = "altManaTextAnchor", gate = "altText",
            needs = "altText" },
        { "slider", "size", 12, { "Text size", 6, 48, 1 }, field = "altManaTextSize", gate = "altText", needs = "altText" },
        { "slider", "x", 0, { "Text X", -300, 300, 1 }, field = "altManaTextOffsetX", gate = "altText", needs = "altText" },
        { "slider", "y", 0, { "Text Y", -300, 300, 1 }, field = "altManaTextOffsetY", gate = "altText", needs = "altText" },
    }, "alt")
    K.HideToggle("alternative_mana.text.altManaTextHidePercentSymbol", "Hide % sign", "altManaTextHidePercentSymbol",
        { apply = A.ApplyClassPower, gate = "altHide", needs = "altText", value = { "Format", "Percent" } })
end

-- Resource extras (Model/MSUF_Menu2_Model_ResourceExtras.lua). The rows are editor-only: the Colors page
-- (Public/MSUF_Menu2_Colors_ResourceExtras.lua) binds only its mark-select dropdown, with the declaration these rows carry
-- (ResourceExtrasPage.Declaration: workspace classpower, scope bars, domain resourceExtras). A section's switch is the group's
-- master key.
-- The two Auto-Hide switches of the borrowed visibility section: Schema.Owned re-declares them under scope bars.
local function ResourceVisibilityDeclaration(row, kind)
    local spec = Declaration(row, kind)
    spec.scope, spec.applyDomain, spec.settingPath = "bars", "resourceVisibility", "bars." .. row[2]
    return spec
end

local function ExtraRow(K, spec)
    local A, Extras = K.A, M.ResourceExtrasPage
    local args = { spec.labelKey }
    if spec.range then
        args = { spec.labelKey, spec.range[1], spec.range[2], spec.range[3] }
    elseif spec.values then
        args = { spec.labelKey, spec.values }
    end
    local row = { spec.kind == "toggle" and "flowToggle" or spec.kind, spec.key, Schema.Default("bars", spec.key), args,
        meta = Extras.Meta(spec.key, spec.key), source = A.Bars, apply = A.ApplyClassPower }
    if spec.kind == "slider" then row.meta.step, row.meta.roundStep = spec.range[3], true end
    return row
end

-- The resource extras in their groups: a group's master switch heads its other rows. A group lists only the rows the running
-- client builds (ResourceExtrasPage.Specs, read once, holds the client split), so a group the client lacks registers nothing.
local EXTRA_GROUPS = {
    { master = "showIgnorePain", keys = { "showIgnorePain", "ignorePainTimeMarker" } },
    { master = "showArcaneWindow", keys = { "showArcaneWindow", "arcaneWindowText", "arcaneWindowTextFrom", "arcaneWindowWarnSeconds",
        "arcaneWindowWarnLastGCD" } },
    { keys = { "manaUpcomingCost", "manaRegenPause", "manaGainPulse", "manaRegenStyle", "manaRegenSparkWidth", "manaRegenSparkAlpha" } },
    { keys = { "resourceExtraWidth", "resourceExtraHeight", "resourceExtraOffsetX", "resourceExtraOffsetY" } },
}

local function RegisterExtras(K)
    local A, Extras, byKey = K.A, M.ResourceExtrasPage, {}
    for _, spec in ipairs(Extras.Specs()) do byKey[spec.key] = spec end
    for _, group in ipairs(EXTRA_GROUPS) do
        local master = group.master and byKey[group.master]
        if master then
            K.Register(ControlId("resource_extras." .. master.key), function()
                local row = ExtraRow(K, master)
                row[1], row.customSetReason = "sectionSwitch", FILL
                row.get = function() return A.Bars()[group.master] == true end
                row.write = { source = A.Bars, boolean = true, after = A.ApplyClassPower } --[[schema setter: H4.ResourceExtras.1]]
                return row
            end, { declare = Extras.Declaration })
        end
        for _, key in ipairs(group.keys) do
            local spec = byKey[key]
            if spec and spec ~= master then
                K.Register(ControlId("resource_extras." .. key), function() return ExtraRow(K, spec) end, { declare = Extras.Declaration })
            end
        end
    end
    K.AutoHide("resource_extras.visibility", "resourceExtra", { apply = A.ApplyClassPower, declare = ResourceVisibilityDeclaration,
        only = { independent = true, out_of_combat = true },
        independentTip = Tip("Independent of Player Frame visibility", "Resource helpers stay visible when Player is hidden. Marks "
            .. "and mana overlays keep their resource bar as the position source.") })
end

-- The power types a mark can sit on: the class resources and the Midnight-only powers follow MSUF.Client.SupportsClassResource
-- (Runic Power: Runes, Astral Power: ASTRAL_POWER).
local MARK_POWER_TYPES = { { "MANA", "Mana" }, { "ENERGY", "Energy" }, { "RAGE", "Rage" }, { "FOCUS", "Focus" },
    { "RUNIC_POWER", "Runic Power", "RUNES" }, { "COMBO_POINTS", "Combo Points", "COMBO_POINTS" },
    { "HOLY_POWER", "Holy Power", "HOLY_POWER" }, { "CHI", "Chi", "CHI" }, { "SOUL_SHARDS", "Soul Shards", "SOUL_SHARDS" },
    { "ARCANE_CHARGES", "Arcane Charges", "ARCANE_CHARGES" }, { "ESSENCE", "Essence", "ESSENCE" },
    { "INSANITY", "Insanity", "INSANITY" }, { "MAELSTROM", "Maelstrom", "MAELSTROM" }, { "LUNAR_POWER", "Astral Power", "ASTRAL_POWER" } }
-- The rows of one mark rule; the spell minimum cost mode and its spell box are Retail only.
local function MarkRows()
    local client, defaults = MSUF.Client, Schema.MarkDefaults
    local powers, supports = { { value = "ALL", text = "Any power type" } }, client.SupportsClassResource
    for _, item in ipairs(MARK_POWER_TYPES) do
        if not item[3] or supports(item[3]) then powers[#powers + 1] = { value = item[1], text = item[2] } end
    end
    local modes = { { value = "PERCENT", text = "Percent" }, { value = "ABSOLUTE", text = "Absolute value" } }
    if client.IsRetail then modes[#modes + 1] = { value = "SPELL", text = "Spell minimum cost (out of combat)" } end
    local rows = {
        { "dropdown", "target", "PLAYER", { "Resource bar", { { value = "PLAYER", text = "Player power" },
            { value = "CLASS", text = "Class resource" }, { value = "ALTMANA", text = "Alternative mana" } }, 280 } },
        { "dropdown", "resource", "ALL", { "Power type", powers, 280 } },
        { "dropdown", "mode", "PERCENT", { "Value mode", modes, 280 } },
        { "slider", "value", defaults.value, { "Resource value", 0, 10000000, 1, 280 } },
        { "slider", "width", defaults.width, { "Mark width", 1, 20, 1, 280 } },
        { "flowToggle", "mark", defaults.mark, { "Show resource mark" } },
        { "flowToggle", "threshold", defaults.threshold, { "Change color at threshold" } },
        { "dropdown", "direction", "ABOVE", { "Threshold direction", { { value = "ABOVE", text = "At or above" },
            { value = "BELOW", text = "Below" } }, 280 } },
    }
    if client.IsRetail then
        table.insert(rows, 4, { "textinput", "spellID", 0, { "Spell ID, link or name", 280 }, commitOnBlur = true,
            tip = { "Spell minimum cost (out of combat)",
                "Uses the learned spell's minimum cost for the selected bar. Updates outside combat after spell or talent changes and after combat. "
                .. "Temporary cost changes during combat are not tracked. Unavailable costs hide the mark." } })
    end
    return rows
end

-- Resource marks: the mark selector (the Colors page shows the same choice), the rows of the selected mark and the buttons that
-- add and remove a mark.
local function RegisterMarks(K)
    local A, Extras = K.A, M.ResourceExtrasPage
    local function Rule() return Extras.MarkRule(A.Bars) end
    local function Clamp(value, rule) return math.max(0, math.min(Extras.ValueMax(rule), value)) end
    local function WriteMark(key, value)
        local rule = Rule()
        if not rule then return end
        rule[key] = value
        local stored = tonumber(rule.value)
        if stored and (key == "value" or key == "mode") then rule.value = Clamp(stored, rule) end
        A.ApplyClassPower()
    end
    -- The value slider's range follows the rule's power; the spell box is for Spell mode only.
    local function BeforeBind(key, ctx)
        return function(widget)
            if key == "spellID" then
                widget:SetMaxLetters(255)
                return
            end
            local maximum
            M.TrackRefresh(ctx, function()
                local nextMax = Extras.SliderMax(Rule())
                if nextMax == maximum then return end
                maximum = nextMax
                widget._msuf2Refreshing = true
                widget:SetMinMaxValues(0, maximum)
                widget._msuf2Refreshing = nil
            end)
        end
    end
    local function Contract(row, key)
        if key == "spellID" then
            row.write = { keyOnly = true, call = function(field, value)
                if not tostring(value or ""):find("%S") or tonumber(value) == 0 then return WriteMark(field, 0) end
                local id = MSUF.CPBuilders.ResourceMarkSpellID(value)
                if not id then
                    M.ShowStatusFeedback("Choose a spell you have learned.", "warning", 3)
                    return
                end
                WriteMark(field, id)
            end }
        elseif key == "mode" then
            row.customSetReason = "Changes the value mode and clamps the stored resource value."
            row.set = function(value) WriteMark(key, value) end
        else
            local convert
            if key == "value" then
                convert = function(value)
                    local stored = tonumber(value)
                    return stored and Clamp(stored, Rule()) or value
                end
            end
            row.write = { source = Rule, requireRecord = true, after = A.ApplyClassPower, convert = convert } --[[schema setter: H4.ResourceExtras.3]]
        end
    end
    local function Read(row, key)
        local rule = Rule()
        if row[1] == "flowToggle" then return rule and rule[key] ~= false and (key == "mark" or rule[key] == true) or false end
        if key == "spellID" then return rule and rule.spellID and tostring(rule.spellID) or "" end
        return rule and rule[key] or row[3]
    end
    -- Every row edits the selected mark: with none, it waits for one and says so (Add resource mark is the way).
    local function HasMark() return Rule() ~= nil end
    local function NoMark() if not Rule() then return M.Tr("Add a resource mark first.") end end
    K.Register(ControlId("resource_extras.marks.select"), function()
        return Extras.MarkSelectRow(A.Bars, Extras.Meta("marks.select", nil, "ephemeral"))
    end, { gate = HasMark, reason = NoMark, dependents = true, declare = Extras.Declaration })
    for _, def in ipairs(MarkRows()) do
        local key = def[2]
        local path = "marks." .. key
        local valueRow = key == "value" or key == "spellID"
        local gate, reason = HasMark, NoMark
        if valueRow then
            local function ModeFits()
                local rule = Rule()
                return rule ~= nil and (key == "spellID") == (rule.mode == "SPELL")
            end
            gate = ModeFits
            local W = M.Widgets
            reason = W.ReasonChain(NoMark, W.SetValueReason("Value mode", key == "spellID" and "Spell minimum cost (out of combat)" or nil,
                ModeFits))
        end
        K.Register(ControlId("resource_extras." .. path), function(env)
            local row = { def[1], key, def[3], def[4], commitOnBlur = def.commitOnBlur, tip = def.tip, meta = Extras.Meta(path),
                scope = "resourceMarks" }
            local paths = { "bars.resourceMarks.{selected}." .. key }
            if key == "mode" then paths[#paths + 1] = "bars.resourceMarks.{selected}.value" end
            row.setting = Schema.Record(paths)
            row.setting.resolve = function() return "bars.resourceMarks." .. tostring(Extras.MarkIndex(A.Bars)) .. "." .. key end
            row.get = function() return Read(row, key) end
            Contract(row, key)
            if valueRow then row.beforeBind = BeforeBind(key, env.ctx) end
            return row
        end, { gate = gate, reason = reason, dependents = key == "mode" or key == "target" or key == "resource", declare = Extras.Declaration })
    end
    for _, button in ipairs({ { "add", "Add resource mark", Extras.AddMark }, { "remove", "Remove resource mark", Extras.RemoveMark } }) do
        local name, label, change = button[1], button[2], button[3]
        Specs.AddRow(ControlId("resource_extras.marks." .. name), function(env)
            local function action()
                if name == "remove" and not Rule() then return end
                change(A.Bars)
                A.ApplyClassPower()
                env.ui:RefreshSelection()
            end
            local meta = Extras.Meta("marks." .. name, "resourceMarks", "action")
            return { kind = "button", history = true, action = action, spec = function()
                return { id = meta.controlId, kind = "button", labelKey = label, scope = "resourceMarks", applyDomain = "resourceExtras",
                    settingPath = meta.settingKey, meta = meta,
                    customSetReason = "Adds or removes a resource mark and maintains the selected list entry." }
            end }
        end)
    end
end

-- The Class Resource preview's two switches (Preview/MSUF_Menu2_ClassPowerPreview.lua): they drive the frame preview's Guides layer and
-- its Animate button and keep a saved flag of the general record. That button records no undo step for them.
local function PreviewSwitch(key, label, get, set)
    local Preview = M.ClassPowerStackPreview
    Specs.AddRow("menu2.classpower.class-power-preview." .. Preview.Settings[key][1], function(env)
        local settingKey = Preview.Settings[key][3]
        local meta = Preview.Meta(env.ctx, Preview.Settings[key][1], "setting", { settingKey = settingKey })
        return { kind = "toggle", alwaysOn = true, row = { "toggle", meta.controlId, nil, { label } },
            spec = function()
                return { id = meta.controlId, kind = "toggle", labelKey = label, settingPath = settingKey, scope = "classpower",
                    applyDomain = "classpower", meta = meta, get = get, set = set,
                    customSetReason = "Writes a saved preview flag of the general record." }
            end }
    end)
end

-- The Class resource part's preview picker (Preview/MSUF_Menu2_ResourceExtrasPreview.lua): which example the frame preview draws.
-- Menu state only; the preview derives the rest from the open part when it paints.
local function PickerRow(name, label, values, get, set, enabled)
    local Extras = M.ResourceExtrasPreview
    Specs.AddRow(Extras.PickerId(name), function(env)
        local path = "resource_extras.preview." .. name
        local meta = M.ControlMeta("classpower", "advanced", path, "ephemeral", M.ClassPowerWorkspace.Decorate({}, path))
        local ui = env.ui
        return { kind = "dropdown", alwaysOn = true, values = values, enabled = enabled, dependents = true,
            value = enabled and { "Preview effect", "an example effect" },
            row = { "dropdown", meta.controlId, nil, { label, values } },
            spec = function()
                return { id = meta.controlId, kind = "dropdown", labelKey = label, scope = "classpower", applyDomain = "menuState",
                    meta = meta, get = get, customSetReason = "Selects the preview example; no profile setting is written.",
                    set = function(value)
                        set(value)
                        if ui.unitBox then ui.unitBox:RequestRefresh("MSUF2_UNIT_EDITOR_EXTRAS") end
                    end }
            end }
    end)
end

-- The player resource tabs and Global Font share these owners, including the
-- existing size keys, the Colors-page resource swatch and the player HP mirror.
local CAPTIONS = {
    { kind = "resource", label = "Class resource text", part = "Class resource", prefix = "style.text.resource.",
        size = "classPowerFontSize", default = 16, max = 32, gate = "cp", example = "4 / 5" },
    { kind = "mana", label = "Alt mana bar", part = "Alt mana bar", prefix = "alternative_mana.text.caption.",
        size = "altManaTextSize", default = 12, max = 48, gate = "altText", example = "67%" },
    { kind = "health", label = "Extra health bar", part = "Extra health bar", prefix = "player_hp.text.caption.",
        size = "playerHPBarTextSize", default = 14, max = 48, gate = "hpCustom", example = "36,420" },
}
if MSUF.Client.IsRetail and not MSUF.Client.IsForever then
    CAPTIONS[4] = { kind = "pain", label = "Ignore Pain duration", part = "Class resource", prefix = "resource_extras.pain.caption.",
        max = 48, switch = "showIgnorePain", example = "5.2" }
    CAPTIONS[5] = { kind = "arcane", label = "Arcane window text", part = "Class resource", prefix = "resource_extras.arcane.caption.",
        max = 48, switch = "showArcaneWindow", example = "4.5 / 3" }
end
local EMPTY = {}
local function CaptionStyle(info)
    return MSUF.CPFactoryShared.Core.ResourceTextOptions(M.ClassPowerPageParts.Bars(), info.kind) or EMPTY
end
local function ResolveCaption(info)
    return MSUF.CPFactoryShared.Core.TextStyle(M.EnsureDB(), info.kind)
end
local function CaptionEnabled(info)
    if info.kind == "shared" then return true end
    if info.switch then return M.ClassPowerPageParts.Bars()[info.switch] == true end
    return info.enabled()
end
local function CaptionValue(info, def)
    local A = M.ClassPowerPageParts
    if def.key == "Size" and info.size then return tonumber(A.Bars()[info.size]) or info.default end
    if def.key == "Size" then return tonumber(CaptionStyle(info).Size) or tonumber(A.Bars().classPowerFontSize) or 14 end
    local source = MSUF.CPFactoryShared.Core.ResourceTextSource(A.Bars(), info.kind)
    local value = source and source[def.key]
    if def.key == "Shadow" then return Specs.CastbarShadowChoice(value) end
    if def.metric then return tonumber(value) or 0 end
    if value == "GLOBAL" then return "" end
    return value or ""
end
local function WriteCaption(info, field, value, defer)
    local A = M.ClassPowerPageParts
    local bars, kind = A.Bars(), info.kind
    if field == "Font" and kind ~= "shared" and (value == "" or value == "GLOBAL") then field, value = "Own", false end
    if field == "Size" and info.size then
        bars[info.size] = value
    else
        if field == "Shadow" then value = Specs.CastbarShadowValue(value) end
        if value == "" or value == 0 then value = nil end
        local styles = bars.classPowerTextStyles
        if type(styles) ~= "table" then styles = {} end
        local style = MSUF.CPFactoryShared.Core.ResourceTextOptions(bars, kind) or {}
        if field == "Own" and not value and not MSUF.FontLayers.Own(style, "") then return end
        if field ~= "Color" and field ~= "Size" and (field ~= "Own" or value) then
            local source = MSUF.CPFactoryShared.Core.ResourceTextSource(bars, kind)
            MSUF.FontLayers.Begin(style, "", source or EMPTY, "", field == "Own")
        end
        style[field] = value
        styles[kind] = next(style) and style or nil
        bars.classPowerTextStyles = next(styles) and styles or nil
    end
    if defer then return end
    if kind == "health" then A.ApplyPlayerHPText() else A.ApplyClassPowerText() end
end
local function CaptionColor(info)
    if info.kind == "resource" then
        local target = M.ResolveContextColorReferences("class_power.text", {})[1]
        return { label = M.Tr("Text color"), get = target.getRGB, set = target.setRGB,
            captureState = target.captureState, restoreState = target.restoreState }
    end
    return { label = M.Tr("Text color"),
        get = function()
            local rgb = CaptionStyle(info).Color
            if type(rgb) == "table" then return rgb[1], rgb[2], rgb[3] end
            return 1, 1, 1
        end,
        set = function(r, g, b) WriteCaption(info, "Color", { r, g, b }) end,
        captureState = function() return CaptionStyle(info).Color end,
        restoreState = function(value) WriteCaption(info, "Color", value) end }
end
local function CaptionFieldEnabled(info, def)
    if not CaptionEnabled(info) then return false end
    if not def.metric then return true end
    local _, _, _, _, _, _, _, shadow = ResolveCaption(info)
    return shadow
end
local function CaptionTextStyle(info)
    local _, flags, _, _, _, _, _, shadow = ResolveCaption(info)
    return flags, shadow
end
local function CaptionFontValues()
    local source = MSUF.CPFactoryShared.Core.ResourceTextSource(M.ClassPowerPageParts.Bars(), "shared")
    return Specs.LinkedFontValues("Class resource text", source, "")
end
local function CaptionRow(env)
    local setting, A = env.setting, M.ClassPowerPageParts
    local info, def, kind = setting.caption, setting.captionField, setting.kind
    local meta = A.Meta(setting.stylePath, "setting", { settingKey = setting.savedKey })
    local function Enabled() return CaptionFieldEnabled(info, def) end
    local row = { kind, def.key, def.metric and 0 or "", { def.label }, meta = meta }
    local decl = { kind = kind, row = row, enabled = Enabled, reason = info.reason,
        dependents = def.key == "Shadow" or def.key == "Rendering", spec = function() return Declaration(row, kind) end }
    if def.key == "Font" then meta.reapplySelection, decl.dependents = true, true end
    if kind == "color" then
        local color = CaptionColor(info)
        decl.state = function() return color end
        row.get, row.set, row[3] = color.get, color.set, nil
    else
        row.get = function() return CaptionValue(info, def) end
        row.set = function(v) WriteCaption(info, def.key, v) end
        if kind == "slider" then
            row[3], row[4] = 14, { def.label, 6, info.max, 1 }
        else
            if def.key == "Outline" then
                row.get, decl.values = Specs.CastbarOutlineField(row.get, function()
                    local _, flags = ResolveCaption(info)
                    return flags:find("SLUG", 1, true)
                end, "GLOBAL")
            else
                decl.values = def.key == "Font" and CaptionFontValues or Specs.CastbarTextChoices(def.key, "GLOBAL")
            end
            row[4] = { def.label, decl.values, env.width }
        end
    end
    return Specs.BindTextChoice(decl, def.key, function() return CaptionTextStyle(info) end,
        function(mode) WriteCaption(info, "Rendering", mode, true) end)
end
local SIZE = { key = "Size", label = "Text size", kind = "slider" }
local FONT = { key = "Font", label = "Font" }
local function PrepareCaptions()
    if CAPTIONS[1].fields then return end
    local A = M.ClassPowerPageParts
    local gates = Gates(A)
    local reasons = Reasons(A, gates)
    for _, info in ipairs(CAPTIONS) do
        info.enabled, info.reason = gates[info.gate], reasons[info.gate]
        local fields = { FONT }
        if not info.size then fields[#fields + 1] = SIZE end
        for _, def in ipairs(Specs.CastbarTextStyles) do fields[#fields + 1] = def end
        fields[#fields + 1] = { key = "Color", label = "Text color", kind = "color" }
        info.fields = fields
        for _, def in ipairs(fields) do Specs.AddRow(ControlId(info.prefix .. def.key:lower()), CaptionRow) end
    end
end
function Specs.AddClassPowerTextRows(part)
    for _, info in ipairs(CAPTIONS) do
        if info.part == part.key then
            PrepareCaptions()
            for _, def in ipairs(info.fields) do
                local path = info.prefix .. def.key:lower()
                local id = ControlId(path)
                local saved = M.ClassPowerPageParts.textStylePath .. "." .. info.kind .. "." .. def.key
                if def.kind == "color" and info.kind == "resource" then saved = "general.classPowerColorOverrides.RESOURCE_TEXT" end
                part.settings[#part.settings + 1] = { key = id, control = id, page = "classpower", section = "advanced", group = "text",
                    savedKey = saved, label = def.label, color = def.kind == "color", kind = def.kind or "dropdown",
                    stylePath = path, caption = info, captionField = def }
            end
        end
    end
end

local Caption = {}
Caption.__index = Caption
function Caption:values()
    if self.family then return M.GlobalPage.FontValues(true) end
    return CaptionFontValues()
end
function Caption:savedValue() return CaptionStyle(self.info).Font or "" end
function Caption:sample()
    local path, flags, size, r, g, b, alpha, shadow, opacity, x = ResolveCaption(self.info)
    self.flags, self.shadow, self.shadowAlpha, self.distance = flags, shadow, opacity, x
    self.r, self.g, self.b, self.alpha = r, g, b, alpha
    if self.mirror then self.size, self.face, self.path = size, path, path end
end
function Caption:read(global)
    local info, bars = self.info, M.ClassPowerPageParts.Bars()
    local style = CaptionStyle(info)
    self.mirror = info.kind == "health" and bars.playerHPBarUsePlayerText ~= false
    self.enabled = CaptionEnabled(info)
    self.reason = not self.enabled and M.Tr(self.mirror and "Use player health text" or "Unavailable with the current settings.") or nil
    self.path = nil
    if self.mirror then
        -- Reuse the compiled player style, exactly as the live HP mirror does.
        self:sample()
        self.value, self.source, self.linked = self.face or "", M.Tr("Player"), true
        self.hasColors, self.ownColors, self.ownStyle, self.ownFace, self.custom = false, false, false, false, false
        return
    end
    self.value = CaptionValue(info, FONT)
    self.linked = not MSUF.FontLayers.Own(style, "")
    self.ownFace = not self.linked and self.value ~= ""
    self.face = self.value ~= "" and self.value or global
    self.source = M.Tr(self.linked and self.parentLabel or self.ownFace and "Custom font" or "Global Font")
    self.size = CaptionValue(info, SIZE)
    self.ownStyle = info.size and self.size ~= info.default or style.Size ~= nil
    if not self.linked then
        for _, def in ipairs(Specs.CastbarTextStyles) do
            if style[def.key] ~= nil then self.ownStyle = true break end
        end
    end
    self.hasColors, self.ownColors = self.enabled and not self.family, style.Color ~= nil
    if info.kind == "resource" then
        local overrides = M.EnsureDB().general.classPowerColorOverrides
        self.ownColors = type(overrides) == "table" and overrides.RESOURCE_TEXT ~= nil
    elseif info.kind == "arcane" and bars.arcaneWindowWarnColor ~= nil then self.ownColors = true end
    self.custom = not self.linked or self.ownStyle or self.ownColors
end
local function ChangeCaption(row, def, value)
    if not CaptionFieldEnabled(row.info, def) or M.BlockCombatAction() then return end
    M.RunWithHistory(row.label, "menu:font:" .. row.id .. "." .. def.key, function() WriteCaption(row.info, def.key, value) end)
end
function Caption:set(value) ChangeCaption(self, FONT, value) end
function Caption:open()
    if M.BlockCombatAction() then return end
    local info = self.info
    if self.family then return M.EditorPilot.Open("player", "Class resource") end
    local ui = M.EditorPilot.Open("player", info.part)
    if not ui then return end
    local part = ui.partByKey[info.part]
    if not part then return end
    -- Bring the switch into view if the independent controls are locked.
    local field = info.switch
    if info.kind == "health" then
        local bars = M.ClassPowerPageParts.Bars()
        field = not bars.playerHPBarEnabled and "playerHPBarEnabled"
            or bars.playerHPBarTextEnabled == false and "playerHPBarTextEnabled" or "playerHPBarUsePlayerText"
    elseif info.kind == "mana" then
        field = M.ClassPowerPageParts.Bars().showAltMana and "altManaTextEnabled" or "showAltMana"
    end
    local target = not CaptionEnabled(info) and field and M.UnitEditorRows.PartField(part, field)
    return ui:Reveal("player", info.part, target or ControlId(info.prefix .. "font"))
end
function Caption:colors()
    local colors = { CaptionColor(self.info) }
    if self.info.kind == "arcane" then
        local A = M.ClassPowerPageParts
        for _, row in ipairs(M.ResourceExtrasPage.ColorRows(A.Bars, A.ApplyClassPowerText, "arcane")) do
            if row.meta().settingKey == "bars.arcaneWindowWarnColor" then
                colors[2] = { label = M.Tr(row.label), get = row.get, set = row.set,
                    captureState = function() return A.Bars().arcaneWindowWarnColor end,
                    restoreState = function(value) A.Bars().arcaneWindowWarnColor = value A.ApplyClassPowerText() end }
            end
        end
    end
    return colors
end
function Caption:fields()
    if self.mirror then return {} end
    self:sample()
    local info = self.info
    local function Resolve() return CaptionTextStyle(info) end
    local function Render(mode) WriteCaption(info, "Rendering", mode, true) end
    local fields = {}
    fields.owner = Specs.LinkedTextOwner(self, self.parentLabel,
        function() return MSUF.FontLayers.Own(CaptionStyle(info), "") end,
        function(custom) WriteCaption(info, "Own", custom) end)
    if not self.family then fields[1] = {
        id = SIZE.key, kind = "slider", label = M.Tr(SIZE.label), min = 6, max = info.max, step = 1,
        get = function() return CaptionValue(info, SIZE) end, set = function(v) ChangeCaption(self, SIZE, v) end,
        enabled = function() return self.enabled end,
    } end
    for _, def in ipairs(Specs.CastbarTextStyles) do
        if not def.metric or self.shadow then
            fields[#fields + 1] = Specs.TextChoiceField({
                id = def.key, kind = "dropdown", label = M.Tr(def.label), values = Specs.CastbarTextChoices(def.key, "GLOBAL"),
                enabled = function() return CaptionFieldEnabled(info, def) end,
                get = function()
                    local value = CaptionValue(info, def)
                    return value == "THICKOUTLINE" and Resolve():find("SLUG", 1, true) and "OUTLINE" or value
                end, set = function(v) ChangeCaption(self, def, v) end,
            }, def.key, Resolve, Render)
        end
    end
    return fields
end
function Specs.CollectClassPowerFonts(rows)
    PrepareCaptions()
    local family = { id = "classpower.shared", group = M.Tr("Class resource"), label = M.Tr("Class resource text"),
        parentLabel = "Global Font", family = true, info = { kind = "shared" }, example = "4 / 5" }
    rows[#rows + 1] = setmetatable(family, Caption)
    for _, info in ipairs(CAPTIONS) do
        rows[#rows + 1] = setmetatable({ id = "classpower." .. info.kind, group = family.group,
            parentId = family.id, parentLabel = "Class resource text",
            label = M.Tr(info.kind == "resource" and "Resource count" or info.label), info = info, example = info.example }, Caption)
    end
end

-- The Colors page rows of the class resource (Class Power Colors, Additional resource colors, marks) and its Reset buttons are specs
-- in Specs_ColorsGlobal.lua, next to the other opt_colors rows.
Specs.Late(function()
    local Preview = M.ClassPowerStackPreview
    PreviewSwitch("guides", "Guides preview layer", Preview.GuidesEnabled, Preview.SetGuidesEnabled)
    PreviewSwitch("animate", "Animate Preview", Preview.Animating, Preview.SetAnimating)
    local K = Kit()
    RegisterClassResource(K)
    RegisterDetachedPower(K)
    RegisterExtraHealth(K)
    RegisterAltMana(K)
    if M.ResourceExtrasPage then
        RegisterExtras(K)
        RegisterMarks(K)
    end
    local Extras = M.ResourceExtrasPreview
    PickerRow("effect", "Preview effect", Extras.EffectValues, function() return (Extras.Selection()) end,
        function(value) Extras.Select(value) end)
    PickerRow("state", "Example state", Extras.StateValues, Extras.StateValue,
        function(value) Extras.Select(Extras.Selection(), value) end, function()
            local effect = Extras.Selection()
            return effect ~= "marks" and effect ~= "own"
        end)
end, { rows = { "menu2.classpower.advanced", "menu2.classpower.class-power-preview" } })
