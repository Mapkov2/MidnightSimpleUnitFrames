local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_Power.lua"

-- Spec family: Power bar, class resource, alt mana bar, resource marks, extra health bar, player power text outline.
-- Part 1 lists the unit's Power bar rows (Model/MSUF_Menu2_Model_UnitVisual_Power.lua) and the power gradient rows of the shared
-- Bars page; part 2 the Class Resources page rows (Model/MSUF_Menu2_Model_ClassPower.lua, MSUF_Menu2_AdvancedClassPower_Layout.lua) and the resource extras
-- (Model/MSUF_Menu2_Model_ResourceExtras.lua). Each row is the Schema row its page binds, minus the card position;
-- tools/tests/menu_editor_spec_equiv.lua holds every row to the page's control, its gate and its disabled reason.
local POWER_OPTS = { power = true, preview = true }
local DETACHED_OPTS = { power = true, detachedPowerBar = true, preview = true }
local TEXT_OPTS = M.KeySetFromWords "power text preview"
local FILL = "Executes the existing composite command, conversion or selection-dependent policy."
local DETACH = "Normalizes values or coordinates dependent profile writes and their runtime side effects."
local BARS_NOTE = "Writes scoped bar ownership markers, companion fields or preview commands."

-- The core providers these rows call, resolved on first use and kept: a slider drag asks again on every step.
local ensureWidthObservers, normalizeDetachedShape
local function Ensure()
    ensureWidthObservers = ensureWidthObservers or MSUF.Require("MSUF_EnsureCooldownWidthObservers", FILE)
    ensureWidthObservers()
end
local function NormalizeShape(value)
    normalizeDetachedShape = normalizeDetachedShape or MSUF.Require("MSUF_UF_NormalizeDetachedPowerShape", FILE)
    return normalizeDetachedShape(value)
end
-- The Class Resources page re-reads the detached power state when it is built; with no page there is nothing to tell.
local function RefreshClassPower()
    local refresh = M.RefreshClassPowerDetachedState
    if type(refresh) == "function" then refresh() end
end
local function DetachedShape(unit)
    return NormalizeShape(M.UnitPage.GetConf(unit).detachedPowerBarShape)
end
local function Tip(title, body) return Specs.Tip(title, body, Specs.TipOpts.right) end

-- A detached bar starts from these numbers; both pages seed them the same way.
local DETACHED_SEEDS = { { "detachedPowerBarOffsetX", 0 }, { "detachedPowerBarOffsetY", -4 }, { "detachedPowerBarHeight", 6 },
    { "detachedPowerBarFrameLevelOffset", 6 } }
local function Seed(conf, key, fallback) conf[key] = tonumber(conf[key]) or fallback end
local function SeedDetached(conf)
    for _, seed in ipairs(DETACHED_SEEDS) do Seed(conf, seed[1], seed[2]) end
end
local function SeedUnitDetached(conf, unit)
    SeedDetached(conf)
    Seed(conf, "detachedPowerBarWidth", tonumber(conf.width) or (unit == "focus" and 180 or 275))
    if unit ~= "player" then return end
    if conf.detachedPowerBarSyncClassPower == nil then conf.detachedPowerBarSyncClassPower = true end
    if conf.detachedPowerBarShape == nil then conf.detachedPowerBarShape = "BAR" end
    if conf.detachedPowerOrbSize == nil then conf.detachedPowerOrbSize = 54 end
end

-- The gates the page's Gates stage applies: the Show switch, the detach switch, the shape, and the Class Resources lock
-- (Player power anchored to Class Resources turns the whole section off, except the text-on-bar switch).
local function PowerOn(unit) return M.UnitPage.ReadBool(unit, "showPowerBar", true) end
local function DetachedOn(unit) return PowerOn(unit) and M.UnitPage.ReadBool(unit, "powerBarDetached", false) end
local function Orb(unit) return unit == "player" and DetachedShape(unit) == "ORB" end
local function Managed(unit) return unit == "player" and M.UnitPage.IsPlayerPowerManagedByClassResources(unit) == true end
local GATES = {
    power = function(unit) return not Managed(unit) and PowerOn(unit) end,
    attached = function(unit) return not Managed(unit) and PowerOn(unit) and not DetachedOn(unit) end,
    detached = function(unit) return not Managed(unit) and DetachedOn(unit) end,
    detachedBar = function(unit) return not Managed(unit) and DetachedOn(unit) and not Orb(unit) end,
    orb = function(unit) return not Managed(unit) and DetachedOn(unit) and Orb(unit) end,
    textOnBar = function(unit) return DetachedOn(unit) end,
    show = function(unit) return not Managed(unit) end,
}

-- The hover reasons of the page's gate groups: the Show switch, then the detach switch (on for the detached rows, off for the
-- attached ones). A lock by Class Resources silences all of them, because the section notice already explains it.
local reasonsByUnit = {}
local function PowerReasons(unit)
    local reasons = reasonsByUnit[unit]
    if reasons then return reasons end
    local W = M.Widgets
    local show = W.TurnOnReason("Show power bar", function() return PowerOn(unit) or Managed(unit) end)
    local detach = W.TurnOnReason("Detach from frame", function() return DetachedOn(unit) or Managed(unit) end)
    local attach = W.TurnOffReason("Detach from frame", function() return not DetachedOn(unit) or Managed(unit) end)
    reasons = { power = show, detached = W.ReasonChain(show, detach), attached = W.ReasonChain(show, attach) }
    reasonsByUnit[unit] = reasons
    return reasons
end

local function SetManualDetachedWidth(unit, value, reason)
    local UP = M.UnitPage
    local conf, bars = UP.GetConf(unit), UP.GetBars()
    local sharedSourceChanged = bars.detachedPowerBarWidthMode ~= nil
    bars.detachedPowerBarWidthMode = nil
    if unit == "player" then conf.detachedPowerBarSyncClassPower = false end
    UP.SetNumber(unit, "detachedPowerBarWidth", value, reason, DETACHED_OPTS)
    Ensure()
    if sharedSourceChanged then M.RequestGeneralDomains(reason, DETACHED_OPTS) end
    RefreshClassPower()
end

-- id (the page row's second field), kind, saved key when it is not the id, default, label (+ slider range), apply reason,
-- apply flags, gate, the hover reason the page gives it (needs); the rest is what the row adds (read, afterSet, tip).
-- Order = the page's order.
local ROWS = {
    { id = "powerBarHeight", kind = "slider", default = 3, args = { "Power bar height", 1, 20, 1, 300 }, reason = "MSUF2_POWER_HEIGHT",
        gate = "attached", needs = "attached", read = function(unit)
            local conf = M.UnitPage.GetConf(unit)
            return tonumber(conf.powerBarHeight) or tonumber(M.UnitPage.GetBars().powerBarHeight) or 3
        end },
    { id = "embedPowerBarIntoHealth", kind = "toggle", default = false, args = { "Embed into health" }, reason = "MSUF2_POWER_EMBED",
        gate = "attached", needs = "attached", read = function(unit)
            local conf = M.UnitPage.GetConf(unit)
            if conf.embedPowerBarIntoHealth ~= nil then return conf.embedPowerBarIntoHealth == true end
            return M.UnitPage.GetBars().embedPowerBarIntoHealth == true
        end },
    { id = "powerHideMissingResource", kind = "toggle", default = false, args = { "Hide when resource is missing" },
        reason = "MSUF2_POWER_HIDE_MISSING", gate = "power", needs = "power" },
    { id = "smoothFill", key = "powerSmoothFill", kind = "toggle", default = false, args = { "Smooth fill" }, gate = "power",
        needs = "power", fill = { "powerChunkedFill", "MSUF2_POWER_SMOOTH", "Smooth power fill" } },
    { id = "chunkedFill", key = "powerChunkedFill", kind = "toggle", default = false, args = { "Chunked power loss" }, gate = "power",
        needs = "power", fill = { "powerSmoothFill", "MSUF2_POWER_CHUNKED", "Chunked power loss" } },
    { id = "detached", key = "powerBarDetached", meta = "detached", kind = "toggle", default = false, args = { "Detach from frame" },
        gate = "power", needs = "power", dependents = true, detach = true },
    { id = "detachedPowerBarTextOnBar", kind = "toggle", default = false, args = { "Text on detached bar" },
        reason = "MSUF2_POWER_DETACHED_TEXT", opts = TEXT_OPTS, gate = "textOnBar", needs = "detached" },
    { id = "sync", key = "detachedPowerBarSyncClassPower", kind = "toggle", default = true, args = { "Sync width to Class Resource" },
        reason = "MSUF2_POWER_DETACHED_SYNC", opts = DETACHED_OPTS, gate = "detachedBar", needs = "detached", dependents = true,
        afterSet = Ensure, read = function(unit) return Specs.Flagged(M.UnitPage.GetConf(unit), "detachedPowerBarSyncClassPower", true) end },
    { id = "detachedPowerBarAnchorToClassPower", kind = "toggle", default = false, args = { "Anchor to Class Resource" },
        reason = "MSUF2_POWER_DETACHED_ANCHOR", opts = DETACHED_OPTS, gate = "detached", needs = "detached", dependents = true },
    { id = "width", key = "detachedPowerBarWidth", kind = "slider", args = { "Detached width", 10, 800, 1, 300 },
        default = function(unit) return M.UnitPage.ReadNumber(unit, "width", 250) end,
        reason = "MSUF2_POWER_DETACHED_W", opts = DETACHED_OPTS, gate = "detachedBar", needs = "detached", dependents = true,
        tip = Tip("Detached width", "Changing this value selects Manual width. For Player, it also turns off Sync width to Class "
            .. "Resource so the new width takes effect immediately.") },
    { id = "height", key = "detachedPowerBarHeight", kind = "slider", default = 6, args = { "Detached height", 2, 800, 1, 300 },
        reason = "MSUF2_POWER_DETACHED_H", opts = DETACHED_OPTS, gate = "detachedBar", needs = "detached" },
    { id = "detachedPowerBarFrameLevelOffset", kind = "slider", default = 6, args = { "Detached layer", 0, 30, 1, 300 },
        reason = "MSUF2_POWER_DETACHED_LAYER", opts = DETACHED_OPTS, gate = "detached", needs = "detached" },
    { id = "detachedPowerOrbSize", kind = "slider", default = 54, args = { "Orb size", 20, 160, 1, 300 },
        reason = "MSUF2_POWER_DETACHED_ORB_SIZE", opts = DETACHED_OPTS, gate = "orb", needs = "detached" },
}

local function SetDetached(unit, value)
    local conf = M.UnitPage.GetConf(unit)
    conf.powerBarDetached = value and true or false
    if conf.powerBarDetached then SeedUnitDetached(conf, unit) end
    Ensure()
    M.RequestUnitDomains(unit, "MSUF2_POWER_DETACHED", DETACHED_OPTS)
    RefreshClassPower()
end

-- The row the page's PowerSection.Helpers binder gives a toggle or slider of the Power Bar section.
local function PowerRow(ctx, unit, def)
    local UP, kind = M.UnitPage, def.kind
    local key, fallback = def.key or def.id, def.default
    local function Resolve()
        if type(fallback) == "function" then return fallback(unit) end
        return fallback
    end
    local row = { kind, def.id, Resolve(), def.args, reason = def.reason, opts = def.opts, tip = def.tip, scope = unit,
        meta = UP.SettingMeta(ctx, "power." .. (def.meta or key), unit, key), roundStep = kind == "slider" }
    row.get = function()
        if def.read then return def.read(unit) end
        if kind == "toggle" then return UP.ReadBool(unit, key, fallback) end
        return UP.ReadNumber(unit, key, Resolve())
    end
    if def.fill then
        row.customSetReason = FILL
        row.set = function(value)
            M.UnitSectionsShared.SetFillMode(ctx, unit, "power", key, def.fill[1], value, def.fill[2], def.fill[3], POWER_OPTS)
        end
    elseif def.detach then
        row.customSetReason = DETACH
        row.companionWrites = Schema.Fields({ unit }, { "detachedPowerBarOffsetX", "detachedPowerBarOffsetY",
            "detachedPowerBarWidth", "detachedPowerBarHeight", "detachedPowerBarFrameLevelOffset",
            "detachedPowerBarSyncClassPower", "detachedPowerBarShape", "detachedPowerOrbSize" }).recordPaths
        row.set = function(value) SetDetached(unit, value) end
    elseif key == "detachedPowerBarWidth" then
        row.customSetReason = "Disables synchronized width sources before writing the manual detached width."
        row.companionWrites = { "bars.detachedPowerBarWidthMode", unit .. ".detachedPowerBarSyncClassPower" }
        row.set = function(value) return SetManualDetachedWidth(unit, value, def.reason) end
    else
        row.write = { call = kind == "toggle" and UP.SetBool or UP.SetNumber, args = { def.reason, def.opts or POWER_OPTS },
            returns = kind ~= "toggle", after = kind == "toggle" and def.afterSet or nil } --[[schema setter: UnitFrameVisuals.PowerRows]]
    end
    return row
end

for _, def in ipairs(ROWS) do
    Specs.AddRow(("unit.power." .. (def.meta or def.key or def.id)):lower(), function(env)
        return { kind = def.kind, row = PowerRow(env.ctx, env.unit, def), dependents = def.dependents, switch = def.detach,
            enabled = GATES[def.gate], reason = PowerReasons(env.unit)[def.needs] }
    end)
end

-- The Show switch: the section's list switch (Specs.AddPresence) and the same switch as a row of the part. Class
-- Resources lock it while they own the Player power bar.
local function ShowRow(ctx, unit)
    local UP = M.UnitPage
    return { "sectionSwitch", "show", true, { "Show power bar" },
        get = function() return UP.ReadBool(unit, "showPowerBar", true) end,
        write = { call = UP.SetBool, args = { "MSUF2_POWER_SHOW", POWER_OPTS }, after = Ensure }, --[[schema setter: UnitFrameVisuals.8]]
        scope = unit, meta = UP.SettingMeta(ctx, "power.show", unit, "showPowerBar"),
        -- W.SectionSwitch gives the page's header switch this title-only tooltip.
        tip = Specs.Tip("Show power bar") }
end
Specs.AddRow("unit.power.show", function(env)
    return { kind = "toggle", row = ShowRow(env.ctx, env.unit), enabled = GATES.show, dependents = true }
end)
Specs.AddPresence("unit.power.show", {
    -- The list switch stays on while Class Resources own the Player power bar (the page switch is only locked in its section).
    enabled = function(unit) return M.UnitPage.FrameEnabled(unit) end,
    row = function(ctx, unit) return ShowRow(ctx, unit), "toggle" end,
})

-- The Player's displayed resource (a dropdown) and the detached shape (Player only).
Specs.AddRow("unit.power.resource_source", function(env)
    local UP, unit = M.UnitPage, env.unit
    local meta = UP.SettingMeta(env.ctx, "power.resource_source", unit, "playerPowerSource")
    meta.label = M.PlayerPowerSourceSearchLabel
    meta.historySource = "classpower:playerPowerSource"
    -- Not in the page's gate groups: only the unit frame switch gates it.
    return { kind = "dropdown",
        beforeBind = function(widget) widget._msuf2StableSearchLabel = M.PlayerPowerSourceSearchLabel end,
        row = { "dropdown", "playerPowerSource", nil, { "Displayed resource", M.PlayerPowerSourceValues },
            get = function() return M.NormalizePlayerPowerSource(UP.GetConf(unit).playerPowerSource) end,
            customSetReason = FILL,
            write = { source = function() return UP.GetConf(unit) end, convert = M.NormalizePlayerPowerSource,
                after = function() M.ApplyPlayerPowerSource("MSUF2_PLAYER_POWER_SOURCE") end }, --[[schema setter: H4.UnitFrameVisuals.9]]
            scope = unit, meta = meta,
            tip = Tip("Displayed resource", M.PlayerPowerSourceTooltip) } }
end)
Specs.AddRow("unit.power.detached_shape", function(env)
    local UP, unit = M.UnitPage, env.unit
    local function Set(value)
        value = NormalizeShape(value)
        local conf = UP.GetConf(unit)
        conf.detachedPowerBarShape = value
        if value == "ORB" and conf.detachedPowerOrbSize == nil then conf.detachedPowerOrbSize = 54 end
        Ensure()
        M.RequestUnitDomains(unit, "MSUF2_POWER_DETACHED_SHAPE", DETACHED_OPTS)
        RefreshClassPower()
    end
    return { kind = "dropdown", enabled = GATES.detached, dependents = true, reason = PowerReasons(unit).detached,
        row = { "dropdown", "detachedShape", "BAR", { "Detached shape", M.ValueTextList("BAR", "Bar", "ROUND", "Round", "CRYSTAL",
            "Crystal", "ORB", "Orb") },
            get = function() return DetachedShape(unit) end,
            customSetReason = DETACH, companionWrites = { unit .. ".detachedPowerOrbSize" }, set = Set,
            scope = unit, meta = UP.SettingMeta(env.ctx, "power.detached_shape", unit, "detachedPowerBarShape"),
            tip = Tip("Independent Powerbar Shape", "Changes only Player power. Class Resources keep their own shape setting. "
                .. "Round and Crystal fill horizontally; Orb fills bottom-to-top.") } }
end)

-- The notice button of the section ("Show Power"): turns the power bar on, or (Player, locked by Class Resources)
-- opens the Class Resources page.
Specs.AddRow("unit.power.enable_now", function(env)
    local UP, unit = M.UnitPage, env.unit
    local player = unit == "player"
    local meta = { settingKey = not player and unit .. ".showPowerBar" or nil,
        actionKey = player and "show_player_power_or_open_class_resources" or nil }
    if not player then
        meta.command = { kind = "toggle", valueKind = "boolean",
            get = function() return UP.ReadBool(unit, "showPowerBar", true) end,
            customSetReason = DETACH,
            write = { virtual = true, call = UP.SetBool, strictBoolean = true, args = { "MSUF2_POWER_SHOW", POWER_OPTS } }
                --[[schema setter: H4.UnitFrameVisuals.8]] }
    end
    return { kind = "button", alwaysOn = true, row = { "button", "enable_now", nil, { "Show Power" } }, dependents = true,
        spec = function()
            return { id = "menu2." .. env.setting.page .. ".unit.power.enable_now", kind = "button", labelKey = "Show Power",
                scope = unit, applyDomain = "power", setting = not player and unit .. ".showPowerBar" or nil,
                actionKey = meta.actionKey, meta = meta }
        end,
        action = function()
            if Managed(unit) then
                if type(M.SelectPage) == "function" then M.SelectPage("classpower") end
                return
            end
            UP.SetBool(unit, "showPowerBar", true, "MSUF2_POWER_SHOW", POWER_OPTS)
            Ensure()
        end }
end)

-- The power gradient of the shared Bars settings, in the unit's bars scope (M.editorBarsScope): the Power gradient switch and
-- its strength and the four direction arrows. These rows read, write and apply the bars fields through the Bars model
-- (GradientScopeGet/Set, ApplyGradientRuntime), with no Bars page built.
local function GradientActive() return M.GlobalBarsParts.GradientControlsActive() end
local function PowerGradientOn()
    local GB = M.GlobalBarsParts
    return GB.GradientControlsActive() and GB.GradientScopeGet("enablePowerGradient", false) == true
end
local POWER_GRADIENT = {
    { path = "gradient.enable.power.gradient", meta = "gradient.enablePowerGradient", kind = "toggle", key = "enablePowerGradient",
        label = "Power gradient", default = false, args = { "Power gradient" }, applyReason = "MSUF2_POWER_GRADIENT",
        enabled = GradientActive,
        tip = "Adds the same fading shade to power bars, with its own direction arrows and strength.",
        get = function(GB) return GB.GradientScopeGet("enablePowerGradient", false) == true end,
        set = function(GB, value)
            GB.GradientScopeSet("enablePowerGradient", value and true or false)
            GB.ApplyGradientRuntime("MSUF2_POWER_GRADIENT", "power")
        end },
    { path = "gradient.power.strength", meta = "gradient.power.strength", kind = "slider", key = "powerGradientStrength",
        label = "Power strength", default = 0.45, args = { "Power strength", 0, 1, 0.05, 220 }, range = { 0, 1, 0.05 },
        applyReason = "MSUF2_POWER_GRADIENT_STRENGTH", legacyKey = "gradientStrength", enabled = PowerGradientOn,
        needsLabel = "Power gradient", needsKey = "enablePowerGradient",
        tip = "How dark the power bar shade gets at its strongest edge. 0 shows no shade, 1 uses the full shade color.",
        get = function(GB) return tonumber(GB.GradientScopeGet("powerGradientStrength", 0.45, "gradientStrength")) or 0.45 end,
        set = function(GB, value)
            value = tonumber(value) or 0.45
            GB.GradientScopeSet("powerGradientStrength", value, "MSUF2_POWER_GRADIENT_STRENGTH", true)
            GB.ApplyGradientRuntime("MSUF2_POWER_GRADIENT_STRENGTH", "power")
        end },
}

-- The page's reasons: an own-look scope first, then (the strength) its gradient switch.
local function GradientReason(def)
    local GB, W = M.GlobalBarsParts, M.Widgets
    local scope = W.TurnOnReason("Use custom settings for this scope", GB.ScopedControls)
    if not def.needsLabel then return scope end
    return W.ReasonChain(scope, W.TurnOnReason(def.needsLabel, function() return GB.GradientScopeGet(def.needsKey, false) == true end))
end

for _, def in ipairs(POWER_GRADIENT) do
    Specs.AddRow("menu2.opt.bars.global." .. def.path, function(env)
        local GB = M.GlobalBarsParts
        local meta = GB.Meta(def.meta)
        local spec = { id = meta.controlId, kind = def.kind, key = def.key, labelKey = def.label, scope = "bars", applyDomain = "bars",
            meta = meta, get = function() return def.get(GB) end, set = function(value) def.set(GB, value) end,
            customSetReason = BARS_NOTE, range = def.range, defaultSource = def.range and function() return def.default end or nil }
        return { kind = def.kind, switch = def.kind == "toggle" or nil, spec = function() return spec end, enabled = def.enabled,
            reason = GradientReason(def),
            invoke = M.UnitEditorRows.ScopedInvoker("editorBarsScope", env.unit),
            row = { def.kind, def.key, def.default, def.args, reason = def.applyReason, gradientKind = "power",
                legacyKey = def.legacyKey, tip = Specs.Tip(def.label, def.tip, GB.Rows.tipOpts.label) } }
    end)
end

-- The pad's arrows wait for the power gradient like the strength does.
Specs.Bars.GradientArrows("power", "MSUF2_POWER_GRADIENT_DIRECTION", function() return PowerGradientOn, GradientReason(POWER_GRADIENT[2]) end)

-- Part 2: the Class Resources page. It builds each row from a table (Page:Controls: field, apply, policy, help) or by hand
-- (SwitchAt, SourceToggle, the section switches); the sections below list the same rows with the same fields and give each
-- one back as the declaration Page.BindRow builds (decl.spec: scope classpower, workspace binding, source/apply). The page
-- gates its controls in RefreshControlState; the gate functions answer the same questions from the saved values. A write
-- that changes a gate (a master switch, a shape, a width mode, a text slot) names dependents so the editor re-reads its rows.
local CP_REASON = "Applies class-resource value conversions or coupled layout and text settings."
local ROW_KIND = { flowToggle = "toggle", toggle = "toggle", switch = "toggle", sectionSwitch = "toggle", slider = "slider",
    dropdown = "dropdown", segment = "segment", textinput = "textinput" }
local DETACHED_UNITS = { "player", "target", "focus", "targettarget", "focustarget", "pet", "pettarget", "boss", "arena" }
local SLOTS = { "Right", "Left", "Center" }
-- The Auto-Hide switches every resource section carries: label, key suffix, path suffix.
local AUTO_HIDE = { { "Independent of Player Frame visibility", "IndependentVisibility", "independent" },
    { "Hide out of combat", "HideOOC", "out_of_combat" }, { "Hide when full", "HideWhenFull", "when_full" },
    { "Hide when empty", "HideWhenEmpty", "when_empty" } }
local INDEPENDENT_TIP = "Uses this resource's Auto-Hide rules when Player Frame visibility hides Player. Player Power must be detached."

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
    local function CpOn() return BoolValue(Bars(), "showClassPower", true) end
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
        cp = CpOn,
        cpWidth = function() return CpOn() and (Bars().classPowerWidthMode or "player") == "custom" end,
        cpBar = function() return CpOn() and ClassBar() end,
        cpNotBar = function() return CpOn() and not ClassBar() end,
        cpSync = function() return CpOn() and BoolValue(Bars(), "classPowerHideOOC", false) end,
        cpHashes = function() return CpOn() and BoolValue(Bars(), "showGuardianIronfur", false) end,
        anyDetached = function()
            local db = M.EnsureDB()
            for _, key in ipairs(DETACHED_UNITS) do
                if db[key] and db[key].powerBarDetached then return true end
            end
            return false
        end,
        dpb = PlayerDetached,
        dpbOrb = function() return PlayerDetached() and PlayerShape() == "ORB" end,
        dpbNotOrb = function() return PlayerDetached() and PlayerShape() ~= "ORB" end,
        dpbWidth = function()
            return PlayerDetached() and PlayerShape() ~= "ORB" and tostring(Bars().detachedPowerBarWidthMode or "manual"):lower() == "manual"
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
    local cp = W.TurnOnReason("Class Resource", Flag("showClassPower", true))
    local ooc = W.TurnOnReason("Hide out of combat", Flag("classPowerHideOOC", false))
    local alt = W.TurnOnReason("Show mana bar (dual resource)", Flag("showAltMana", false))
    local text = W.TurnOnReason("Show power text", Flag("altManaTextEnabled", false))
    return { cp = cp, alt = alt, hp = W.TurnOnReason("Extra Health Bar", Flag("playerHPBarEnabled", false)),
        altText = W.ReasonChain(alt, text), sync = W.ReasonChain(cp, ooc),
        dpb = W.TurnOnReason("Detached player power", gate.dpb), anyDetached = W.TurnOnReason("Detached player power", gate.anyDetached) }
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
        Specs.AddRow(id, function()
            local row = build()
            local kind = ROW_KIND[row[1]]
            return { kind = kind, row = row, enabled = gate, dependents = o.dependents, beforeBind = row.beforeBind,
                reason = K.reason[o.needs], value = o.value, spec = function() return (o.declare or Declaration)(row, kind) end }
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
            K.Add(path, function()
                local row = { def[1], def[2], def[3], def.args and def.args() or def[4], field = def.field, policy = def.policy,
                    apply = def.apply, labelKey = def.labelKey, meta = Meta(path) }
                row.get, row.set = Page.RowAccessors(NO_PAGE, row, source, apply)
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
    local WIDTH_MODES = VT("player", "Player frame", "auto_pips", "Auto fit pips", "cooldown", "Essential Cooldowns", "utility",
        "Utility Cooldowns", "tracked_buffs", "Tracked Buffs", "custom", "Custom")
    K.Controls("layout", "bars", A.ApplyClassPower, {
        { "dropdown", "shape", "BAR", { "Class Resource shape", SHAPES }, field = "classPowerShape", gate = "cp", dependents = true },
        -- The title follows the shape, the id label does not.
        { "slider", "height", 4, nil, field = "classPowerHeight", gate = "cp", labelKey = "Height",
            args = function() return { A.NormalizeClassPowerShape(A.Bars().classPowerShape) == "BAR" and "Height" or "Pip size", 1, 40, 1 } end },
        { "dropdown", "widthMode", "player", { "Width mode", WIDTH_MODES }, field = "classPowerWidthMode", apply = A.ApplyClassPowerSource,
            help = "Auto fit pips is active only for Circle, Diamond and Hex. It uses pip count x pip size plus gaps.",
            gate = "cp", dependents = true },
        { "slider", "width", 0, { "Width", 30, 800, 1 }, field = "classPowerWidth", gate = "cpWidth", needs = false,
            value = { "Width mode", "Custom" } },
        { "slider", "x", 0, { "Offset X", -800, 800, 1 }, field = "classPowerOffsetX", gate = "cp" },
        { "slider", "y", 0, { "Offset Y", -800, 800, 1 }, field = "classPowerOffsetY", gate = "cp" },
        { "slider", "level", 5, { "Class Resource layer", 0, 30, 1 }, field = "classPowerFrameLevelOffset", gate = "cp",
            tip = Tip("Class Resource Layer", "Orders the Class Resource bar and pips. Its numeric, Rune and Ebon duration text uses "
                .. "the separate Class Resource text layer under Appearance > Text.") },
    }, "cp")
    K.Add("layout.shape_alignment", function()
        return { "segment", "alignment", nil, { "Shape alignment", VT("LEFT", "Left", "CENTER", "Center", "RIGHT", "Right") },
            meta = A.Meta("layout.shape_alignment"), get = function() return A.NormalizeClassPowerShapeAlign(A.Bars().classPowerShapeAlign) end,
            customSetReason = FILL, write = { source = A.Bars, convert = A.NormalizeClassPowerShapeAlign, after = A.ApplyClassPower }
                --[[schema setter: H4.AdvancedClassPower.2]] }
    end, { gate = "cpNotBar", needs = "cp" })

    K.Controls("behavior", "bars", A.ApplyClassPower, {
        { "flowToggle", "anchor", false, { "Anchor to Essential Cooldown" }, field = "classPowerAnchorToCooldown", gate = "cp" },
        { "flowToggle", "charged", true, { "Show empowered combo points" }, field = "showChargedComboPoints", gate = "cp" },
        { "flowToggle", "text", false, { "Show resource text" }, field = "classPowerShowText", gate = "cp" },
        { "flowToggle", "rune", true, { "Show rune time (per rune)" }, field = "runeShowTime", gate = "cp" },
        { "flowToggle", "reverse", false, { "Fill right-to-left" }, field = "classPowerFillReverse", gate = "cp" },
        { "flowToggle", "sweeping", false, { "Show Sweeping Strikes (Arms)" }, field = "showSweepingStrikes", gate = "cp",
            helpTitle = "Sweeping Strikes",
            help = "Arms only. Shows actual aura charges in a segmented bar, using the same native display as Fury Whirlwind. "
                .. "These two trackers use a bar with static dividers; aura values are never read by the addon. "
                .. "Appearance changes during combat apply after combat." },
        { "flowToggle", "ele", false, { "Show Maelstrom bar (Ele)" }, field = "showEleMaelstrom", gate = "cp" },
        { "flowToggle", "ebon", true, { "Show Ebon Might duration (Aug)" }, field = "showEbonMight", gate = "cp",
            helpTitle = "Ebon Might On Player Power",
            help = "Augmentation Evoker only. The Player power bar shows the remaining Ebon Might duration instead of Mana, and "
                .. "uses the Player Power settings below for width, height, position, textures and text. Essence stays an "
                .. "ordinary Class Resource, and Mana is available through Alternative Mana. Turn this off to get a normal "
                .. "Mana bar back." },
        { "flowToggle", "shadow", false, { "Show Insanity bar (Shadow)" }, field = "showShadowMana", gate = "cp" },
        { "flowToggle", "ironfur", false, { "Show Ironfur tracker (Guardian)" }, field = "showGuardianIronfur", gate = "cp",
            dependents = true, helpTitle = "Guardian Ironfur Tracker",
            help = "In Bear Form, replaces the empty Guardian class-resource slot with an estimated Ironfur lifetime bar. Each "
                .. "successful cast adds one moving marker; Ursoc's Endurance and Guardian of Elune are included." },
        { "flowToggle", "ironfurHashes", true, { "Show Ironfur cast markers" }, field = "guardianIronfurShowHashLines", gate = "cpHashes",
            helpTitle = "Ironfur Cast Markers",
            help = "Shows one moving marker per tracked Ironfur cast. The 30 Hz motion ticker exists only while the optional "
                .. "tracker has active casts." },
        { "flowToggle", "prediction", true, { "Show resource prediction" }, field = "classPowerShowPrediction", gate = "cp" },
        { "flowToggle", "smooth", false, { "Smooth fill" }, field = "classPowerSmoothFill", apply = A.ApplyClassPowerSmoothing,
            gate = "cp", helpTitle = "Class Resource Smooth Fill",
            help = "Smooths resource changes. Runes, Essence recharge, and timers keep their own animation." },
    }, "cp")

    K.Controls("style.resources", "bars", A.ApplyClassPowerVisuals, {
        { "flowToggle", "color", true, { "Color by resource type" }, field = "classPowerColorByType", gate = "cp" },
        { "dropdown", "comboColor", "default", { "Combo point colors", VT("default", "Resource color", "ramp", "Combo ramp", "custom",
            "Custom slots") }, field = "classPowerComboPointColorMode", policy = "comboColorMode", gate = "cp" },
        { "dropdown", "fgTex", "", { "Foreground texture", function() return A.TextureValues("Use global bar texture") end },
            field = "classPowerTexture", gate = "cp" },
        { "dropdown", "bgTex", "", { "Background texture", function() return A.TextureValues("Use foreground texture") end },
            field = "classPowerBgTexture", gate = "cp" },
        { "dropdown", "chargedBg", "auto", { "Empowered point background", VT("auto", "Darkened fill color", "custom", "Custom color") },
            field = "chargedComboPointBgMode", gate = "cp",
            help = "The fill of an empowered combo point uses the Empowered / Charged color. Custom uses the Background color "
                .. "chosen for Empowered / Charged in Colors > Class Power Colors, with its own opacity." },
    }, "cp")
    K.Controls("style.opacity", "bars", A.ApplyClassPowerVisuals, {
        { "slider", "chargedBgAlpha", 1, { "Empowered BG opacity", 0, 100, 5 }, field = "chargedComboPointBgAlpha", policy = "alpha",
            gate = "cp" },
    }, "cp")
    K.Controls("style.text", "bars", A.ApplyClassPowerText, {
        { "dropdown", "mode", "AUTO", { "Resource text", A.CLASS_POWER_TEXT_MODE_VALUES }, field = "classPowerTextMode", gate = "cp",
            tip =Tip("Resource Text", "Automatic keeps each resource's established text, such as Current for Combo Points and "
                .. "Current / Maximum for Vengeance Soul Fragments. The explicit modes override only the central resource value; "
                .. "Rune timers, Ebon Might duration and the Ironfur stack counter keep their native formats.") },
        { "slider", "font", 16, { "Font size", 6, 32, 1 }, field = "classPowerFontSize", gate = "cp" },
        { "slider", "layer", 5, { "Class Resource text layer", 0, 30, 1 }, field = "classPowerTextLayer", apply = A.ApplyClassPower,
            gate = "cp", tip = Tip("Class Resource Text Layer", "Orders Class Resource numeric text, Rune times and the Ebon Might "
                .. "duration text independently from the Class Resource bar and Player Power text.") },
        { "slider", "textX", 0, { "Text X", -200, 200, 1 }, field = "classPowerTextOffsetX", gate = "cp" },
        { "slider", "textY", 0, { "Text Y", -200, 200, 1 }, field = "classPowerTextOffsetY", gate = "cp" },
    })
    K.Controls("style.opacity", "bars", A.ApplyClassPower, {
        { "slider", "bg", .3, { "BG opacity", 0, 100, 1 }, field = "classPowerBgAlpha", policy = "alpha", gate = "cp" },
        { "slider", "filled", 1, { "Filled %", 0, 100, 5 }, field = "classPowerFilledAlpha", policy = "alpha", gate = "cp" },
        { "slider", "empty", .3, { "Empty %", 0, 100, 5 }, field = "classPowerEmptyAlpha", policy = "alpha", gate = "cp" },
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

-- The Player text outline is the Player font scope's outline (Global fonts page): the one "Name and texts" row here.
local function PlayerOutlineRow(A)
    local function Scope() return M.GlobalPage end
    return { "segment", "outline", nil, { "Player text outline", A.DETACHED_POWER_TEXT_OUTLINE_VALUES },
        meta = A.Meta("detached_power.text.outline", "setting"),
        get = function()
            local globalPage = Scope()
            if globalPage and globalPage.FontOutlineGetFor then return globalPage.FontOutlineGetFor("player") end
            return "OUTLINE"
        end,
        customSetReason = FILL,
        set = function(value)
            local globalPage = Scope()
            if globalPage and globalPage.FontOutlineSetFor then
                globalPage.FontOutlineSetFor("player", value, "MSUF2_DETACHED_POWER_TEXT_OUTLINE")
            end
        end,
        tip = Tip("Player Text Outline", "Sets the Player font scope used by detached Power text. Player Name and HP text share "
            .. "this outline setting.") }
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
    K.Controls("detached_power.layout", "bars", A.ApplyDetachedPowerWidthMode, {
        { "dropdown", "mode", "manual", { "Width mode", VT("manual", "Manual", "cooldown", "Essential Cooldowns", "utility",
            "Utility Cooldowns", "tracked_buffs", "Tracked Buffs") }, field = "detachedPowerBarWidthMode", policy = "nilDefaultDropdown",
            gate = "anyDetached", dependents = true },
    }, "anyDetached")
    K.Controls("detached_power.layout", "player", A.ApplyDetachedPowerBar, {
        { "flowToggle", "anchor", false, { "Anchor to Class Resource" }, field = "detachedPowerBarAnchorToClassPower", gate = "dpb",
            tip = Tip("Anchor To Class Resource", "Keeps detached Player power attached to the Class Resource bar. Player power "
                .. "controls are disabled while this connection is active.") },
        { "flowToggle", "sync", true, { "Sync width to Class Resource" }, field = "detachedPowerBarSyncClassPower",
            apply = A.ApplyDetachedPowerSource, gate = "dpb", tip = Tip("Sync Width", "Uses the Class Resource width for detached "
                .. "Player power without making Class Resources own the Player power controls.") },
        { "slider", "width", 0, { "Power width", 10, 800, 1 }, field = "detachedPowerBarWidth", policy = "detachedPowerWidth",
            apply = A.ApplyDetachedPowerSource, gate = "dpbWidth", dependents = true,
            tip = Tip("Power Width", "Manual width for the detached Player power bar. Available while Width mode is Manual; "
                .. "dragging it releases Sync width to Class Resource, because that sync would otherwise win. Unset, the bar "
                .. "inherits the Player frame width.") },
        { "slider", "orbSize", 54, { "Orb size", 20, 160, 1 }, field = "detachedPowerOrbSize", gate = "dpbOrb" },
        { "slider", "x", 0, { "Power X", -1000, 1000, 1 }, field = "detachedPowerBarOffsetX", gate = "dpb" },
        { "slider", "y", -4, { "Power Y", -1000, 1000, 1 }, field = "detachedPowerBarOffsetY", gate = "dpb" },
        { "slider", "height", 6, { "Power height", 2, 800, 1 }, field = "detachedPowerBarHeight", gate = "dpbNotOrb" },
        { "slider", "layer", 6, { "Player Power layer", 0, 30, 1 }, field = "detachedPowerBarFrameLevelOffset", gate = "dpb",
            tip = Tip("Player Power Layer", "Orders only the normal Player Power bar. It does not control Class Resource pips or "
                .. "their text.") },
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
    K.Controls("detached_power.textures", "bars", A.ApplyDetachedPowerBar, {
        { "slider", "outline", 1, { "Power bar outline", 0, 8, 1 }, field = "detachedPowerBarOutline", policy = "playerPowerOutline",
            apply = A.ApplyDetachedPowerBarOutline, gate = "dpb", tip = Tip("Power Bar Outline", "Edge strength of every detached "
                .. "Player power shape, including Bar, Round, Crystal and Orb. 0 disables only that edge.") },
    }, "dpb")
    K.Controls("detached_power.text", "player", A.ApplyDetachedPowerText, {
        { "flowToggle", "onBar", false, { "Power text on bar" }, field = "detachedPowerBarTextOnBar", policy = "detachedTextOnBar",
            gate = "dpb", tip = Tip("Power Text On Bar", "Places Player power text on the detached power bar. When off, the same "
                .. "Player power text remains positioned by the normal text layout.") },
        { "dropdown", "preset", nil, { "Power text", A.DETACHED_POWER_TEXT_PRESET_VALUES }, policy = "detachedTextPreset", gate = "dpb",
            dependents = true, tip = Tip("Power Text", "Simple presets for Player power text while detached power is managed by "
                .. "Class Resources. Custom Slots means the existing slot layout is kept until you choose a preset.") },
        { "dropdown", "right", "CURPERCENT", { "Right slot", A.DETACHED_POWER_SLOT_VALUES }, field = "powerTextRight", gate = "dpbText",
            dependents = true },
        { "dropdown", "left", "NONE", { "Left slot", A.DETACHED_POWER_SLOT_VALUES }, field = "powerTextLeft", gate = "dpbText",
            dependents = true },
        { "dropdown", "center", "NONE", { "Center slot", A.DETACHED_POWER_SLOT_VALUES }, field = "powerTextCenter", gate = "dpbText",
            dependents = true },
        { "dropdown", "sep", "", { "Delimiter", A.DETACHED_POWER_SEPARATORS }, field = "powerTextSeparator", gate = "dpbText" },
        { "slider", "size", 14, { "Power text size", 6, 48, 1 }, policy = "detachedTextSize", gate = "dpbText",
            tip = Tip("Selected slot size", "Font size of the slot picked in Text slots only. Slots you never resize keep the "
                .. "normal text size.") },
        { "slider", "x", -4, { "Text X", -300, 300, 1 }, field = "powerOffsetX", gate = "dpbText",
            tip = Tip("Text X", "Moves all detached Player power text slots together. Slot X/Y controls below add per-slot offsets.") },
        { "slider", "y", 4, { "Text Y", -300, 300, 1 }, field = "powerOffsetY", gate = "dpbText" },
        { "slider", "layer", 2, { "Player Power text layer", 0, 30, 1 }, field = "powerTextLayer", gate = "dpbText",
            tip = Tip("Player Power Text Layer", "Orders only the normal Player Power text. The visible Essence count and Ebon "
                .. "Might time belong to Class Resource text.") },
    }, "dpb")
    for _, slot in ipairs(SLOTS) do
        K.HideToggle("detached_power.text.powerText" .. slot .. "HidePercentSymbol", "Hide " .. slot:lower() .. " % sign",
            "powerText" .. slot .. "HidePercentSymbol", { source = "player", apply = A.ApplyDetachedPowerText, gate = "powerHide" .. slot,
                needs = "dpb", value = { slot .. " slot", "Percent" } })
    end
    K.Add("detached_power.text.outline", function() return PlayerOutlineRow(A) end, { gate = "dpbText", needs = "dpb" })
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
        end, { gate = "dpbText", needs = "dpb" })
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
        tip = Tip("Second Player HP Bar", "Renders a second native Player health bar. The normal Player unitframe HP bar is "
            .. "untouched, so you can show HP twice.") }, true)
    K.Controls("player_hp.layout", "bars", A.ApplyPlayerHPBar, {
        { "dropdown", "anchor", "CLASS_TOP", { "Anchor", A.PLAYER_HP_ANCHOR_VALUES }, field = "playerHPBarAnchor", gate = "hp",
            tip = Tip("Anchor", "Power anchors use the Player power bar when it is visible; otherwise the HP bar falls back to the "
                .. "Class Resource anchor.") },
        { "dropdown", "widthMode", "class", { "Width mode", A.PLAYER_HP_WIDTH_VALUES }, field = "playerHPBarWidthMode", gate = "hp",
            dependents = true, tip = Tip("Width Mode", "Class Resource and Player Power follow existing frames. Custom uses the "
                .. "slider below. Width is resolved only during layout refresh.") },
        { "slider", "manualWidth", 0, { "Custom width", 20, 1200, 1 }, field = "playerHPBarWidth", gate = "hpManual", needs = false,
            value = { "Width mode", "Custom" } },
        { "dropdown", "shape", "BAR", { "HP shape", A.PLAYER_HP_SHAPE_VALUES }, field = "playerHPBarShape", gate = "hp",
            dependents = true, tip = Tip("HP Shape", "Bar keeps the normal statusbar. Follow Player Power mirrors the independent "
                .. "detached Player power shape. Orb uses a single vertical fill.") },
        { "slider", "orbSize", 54, { "Orb size", 20, 160, 1 }, field = "playerHPBarOrbSize", gate = "hpOrb", needs = false,
            tip = Tip("Orb Size", "Used only when this HP bar is explicitly set to Orb. Follow Player Power inherits the Player "
                .. "power orb size instead.") },
        { "slider", "height", 6, { "Height", 2, 80, 1 }, field = "playerHPBarHeight", gate = "hpNotOrb" },
        { "flowToggle", "smooth", false, { "Smooth fill" }, field = "playerHPBarSmoothFill", gate = "hp",
            tip = Tip("Smooth Fill", "Optional interpolation for this second HP bar. Off keeps direct native SetValue updates.") },
        { "slider", "gap", 2, { "Gap", 0, 60, 1 }, field = "playerHPBarGap", gate = "hp" },
        { "slider", "x", 0, { "Offset X", -1000, 1000, 1 }, field = "playerHPBarOffsetX", gate = "hp" },
        { "slider", "y", 0, { "Offset Y", -1000, 1000, 1 }, field = "playerHPBarOffsetY", gate = "hp" },
        { "slider", "layer", 7, { "Frame layer", 0, 30, 1 }, field = "playerHPBarFrameLevelOffset", gate = "hp" },
    }, "hp")
    K.AutoHide("player_hp.visibility", "playerHPBar", { apply = A.ApplyPlayerHPBar, gate = "hp", needs = "hp",
        independentTip = Tip("Independent of Player Frame visibility", INDEPENDENT_TIP) })
    K.Controls("player_hp.textures", "bars", A.ApplyPlayerHPBar, {
        { "dropdown", "color", "GLOBAL", { "HP color", A.PLAYER_HP_COLOR_VALUES }, field = "playerHPBarColorMode", gate = "hp",
            dependents = true, tip = Tip("HP Color", "Global follows the normal MSUF health color mode. Class Color forces your "
                .. "class color. Dark Mode forces the configured dark bar color. HP Gradient colors only this second HP bar by "
                .. "current health.") },
        { "dropdown", "fg", "", { "Foreground texture", function() return A.TextureValues("Use global bar texture") end },
            field = "playerHPBarTexture", apply = A.ApplyPlayerHPTextures, gate = "hpBar" },
        { "dropdown", "bg", "", { "Background texture", function() return A.TextureValues("Use foreground texture") end },
            field = "playerHPBarBgTexture", apply = A.ApplyPlayerHPTextures, gate = "hpBar",
            tip = Tip("Background Texture", "Visible behind the filled HP amount. At 100% HP the fill covers the background; "
                .. "Outline 0 does not disable this texture.") },
        { "slider", "bgAlpha", .35, { "BG opacity", 0, 100, 1 }, field = "playerHPBarBgAlpha", policy = "alpha", gate = "hp" },
        { "slider", "outline", 1, { "Outline", 0, 8, 1 }, field = "playerHPBarOutline", gate = "hp",
            tip = Tip("HP Outline", "Controls only the second HP bar outline. Bar uses four outside border edges; shapes use their "
                .. "fixed edge texture. 0 disables only the outline.") },
    }, "hp")
    K.Switch("player_hp.text.enabled", "Show HP text", "playerHPBarTextEnabled", { default = true, apply = A.ApplyPlayerHPText,
        gate = "hp", needs = "hp", dependents = true, tip = Tip("HP Text", "Controls only this second HP bar. The normal Player "
            .. "unitframe HP text remains separate.") })
    K.Switch("player_hp.text.use_player_text", "Use Player HP text", "playerHPBarUsePlayerText", { default = true,
        apply = A.ApplyPlayerHPText, gate = "hpText", dependents = true, tip = Tip("Use Player HP Text", "Uses Player HP text "
            .. "settings and copies already-rendered Player HP text when it is current. Local Text X/Y still belong to this bar.") })
    K.Controls("player_hp.text", "bars", A.ApplyPlayerHPText, {
        { "dropdown", "right", "CURPERCENT", { "Right slot", A.PLAYER_HP_TEXT_VALUES }, field = "playerHPBarTextRight",
            gate = "hpCustom", dependents = true },
        { "dropdown", "left", "NONE", { "Left slot", A.PLAYER_HP_TEXT_VALUES }, field = "playerHPBarTextLeft", gate = "hpCustom",
            dependents = true },
        { "dropdown", "center", "NONE", { "Center slot", A.PLAYER_HP_TEXT_VALUES }, field = "playerHPBarTextCenter",
            gate = "hpCustom", dependents = true },
        { "dropdown", "sep", "", { "Delimiter", A.DETACHED_POWER_SEPARATORS }, field = "playerHPBarTextSeparator", gate = "hpCustom" },
        { "flowToggle", "reverse", false, { "Reverse order" }, field = "playerHPBarTextReverse", gate = "hpCustom" },
        { "slider", "size", 14, { "Text size", 6, 48, 1 }, field = "playerHPBarTextSize", gate = "hpCustom" },
        { "slider", "x", 0, { "Text X", -300, 300, 1 }, field = "playerHPBarTextOffsetX", gate = "hpText" },
        { "slider", "y", 0, { "Text Y", -300, 300, 1 }, field = "playerHPBarTextOffsetY", gate = "hpText" },
    })
    for _, slot in ipairs(SLOTS) do
        K.HideToggle("player_hp.text.playerHPBarText" .. slot .. "HidePercentSymbol", "Hide " .. slot:lower() .. " % sign",
            "playerHPBarText" .. slot .. "HidePercentSymbol", { apply = A.ApplyPlayerHPText, gate = "hpHide" .. slot,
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
        { "slider", "width", 0, { "Custom width", 20, 1200, 1 }, field = "altManaWidth", gate = "altWidth", value = { "Width mode", "Custom" } },
        { "slider", "height", 4, { "Height", 2, 30, 1 }, field = "altManaHeight", gate = "alt" },
        { "slider", "x", 0, { "X offset", -1000, 1000, 1 }, field = "altManaOffsetX", gate = "alt" },
        { "slider", "y", -2, { "Y offset", -50, 50, 1 }, field = "altManaOffsetY", gate = "alt" },
    }, "alt")
    K.Switch("alternative_mana.smooth_fill", "Smooth fill", "altManaSmoothFill", { apply = A.ApplyClassPowerSmoothing, gate = "alt",
        needs = "alt" })
    K.AutoHide("alternative_mana.visibility", "altMana", { apply = A.ApplyClassPower, gate = "alt", needs = "alt",
        independentTip = Tip("Independent of Player Frame visibility", INDEPENDENT_TIP) })
    K.Controls("alternative_mana.text", "bars", A.ApplyClassPower, {
        { "flowToggle", "enabled", false, { "Show power text" }, field = "altManaTextEnabled", gate = "alt", dependents = true,
            tip = Tip("Power text", "Off by default. Moves, fades and hides with the Alternative Mana bar and uses the shared "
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
-- (Public/MSUF_Menu2_Colors_ResourceExtras.lua) binds only its mark-select dropdown with its own ROW_OPTIONS.bind
-- (workspace classpower, scope bars, domain resourceExtras). A section's switch is the group's master key.
local EXTRAS_REASON = "Resolves a resource mark and updates its dependent mode or threshold fields."
local function ExtrasDeclaration(row, kind)
    local spec = { id = row.meta.controlId, kind = kind, key = row[2], labelKey = row[4][1], meta = row.meta,
        settingPath = row.meta.settingKey, scope = row.scope or "bars", applyDomain = row.domain or "resourceExtras",
        setting = row.setting, source = row.source, apply = row.apply, get = row.get, set = row.set, write = row.write,
        customSetReason = row.customSetReason or EXTRAS_REASON, workspace = "classpower",
        defaultSource = function() return row[3] end }
    if kind == "slider" then spec.range = { row[4][2], row[4][3], row[4][4] } end
    if kind == "dropdown" then spec.values = row[4][2] end
    return spec
end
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

local function RegisterExtras(K)
    local A, Extras = K.A, M.ResourceExtrasPage
    for _, group in ipairs(Extras.Groups) do
        if not group.wanted or group.wanted() then
            local specs, master = Extras.GroupSpecs(group)
            if master then
                K.Register(ControlId("resource_extras." .. master.key), function()
                    local row = ExtraRow(K, master)
                    row[1], row.customSetReason = "sectionSwitch", FILL
                    row.get = function() return A.Bars()[group.master] == true end
                    row.write = { source = A.Bars, boolean = true, after = A.ApplyClassPower } --[[schema setter: H4.ResourceExtras.1]]
                    return row
                end, { declare = ExtrasDeclaration })
            end
            for _, spec in ipairs(specs) do
                K.Register(ControlId("resource_extras." .. spec.key), function() return ExtraRow(K, spec) end,
                    { declare = ExtrasDeclaration })
            end
        end
    end
    K.AutoHide("resource_extras.visibility", "resourceExtra", { apply = A.ApplyClassPower, declare = ResourceVisibilityDeclaration,
        only = { independent = true, out_of_combat = true },
        independentTip = Tip("Independent of Player Frame visibility", "Resource helpers stay visible when Player is hidden. Marks "
            .. "and mana overlays keep their resource bar as the position source.") })
end

-- Resource marks: the rows of the selected mark (the page's own list selection stays at its first mark) and the buttons that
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
    local function BeforeBind(key)
        return function(widget)
            if key == "spellID" then
                widget:SetMaxLetters(255)
                return
            end
            widget._msuf2Refreshing = true
            widget:SetMinMaxValues(0, Extras.SliderMax(Rule()))
            widget._msuf2Refreshing = nil
        end
    end
    local function Contract(row, key)
        if key == "spellID" then
            row.write = { keyOnly = true, call = WriteMark, convert = function(value) return MSUF.CPBuilders.ResourceMarkSpellID(value) or 0 end }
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
    for _, def in ipairs(Extras.MarkRows()) do
        local key = def[2]
        local path = "marks." .. key
        local valueRow = key == "value" or key == "spellID"
        local gate
        if valueRow then
            gate = function()
                local rule = Rule()
                return rule ~= nil and (key == "spellID") == (rule.mode == "SPELL")
            end
        end
        K.Register(ControlId("resource_extras." .. path), function()
            local row = { def[1], key, def[3], def[4], commitOnBlur = def.commitOnBlur, tip = def.tip, meta = Extras.Meta(path),
                scope = "resourceMarks" }
            local paths = { "bars.resourceMarks.{selected}." .. key }
            if key == "mode" then paths[#paths + 1] = "bars.resourceMarks.{selected}.value" end
            row.setting = Schema.Record(paths)
            row.setting.resolve = function() return "bars.resourceMarks." .. tostring(Extras.MarkIndex(A.Bars)) .. "." .. key end
            row.get = function() return Read(row, key) end
            Contract(row, key)
            if valueRow then row.beforeBind = BeforeBind(key) end
            return row
        end, { gate = gate, dependents = key == "mode" or key == "target" or key == "resource", declare = ExtrasDeclaration })
    end
    local function AddMark()
        Extras.AddMark(A.Bars)
        A.ApplyClassPower()
    end
    local function RemoveMark()
        if not Rule() then return end
        Extras.RemoveMark(A.Bars)
        A.ApplyClassPower()
    end
    for _, button in ipairs({ { "add", "Add resource mark", AddMark }, { "remove", "Remove resource mark", RemoveMark } }) do
        local name, label, action = button[1], button[2], button[3]
        Specs.AddRow(ControlId("resource_extras.marks." .. name), function()
            local meta = Extras.Meta("marks." .. name, "resourceMarks", "action")
            return { kind = "button", history = true, action = action, spec = function()
                return { id = meta.controlId, kind = "button", labelKey = label, scope = "resourceMarks", applyDomain = "resourceExtras",
                    settingPath = meta.settingKey, meta = meta,
                    customSetReason = "Adds or removes a resource mark and maintains the selected list entry." }
            end }
        end)
    end
end

-- The Class Resource preview's two switches (Preview/MSUF_Menu2_ClassPowerPreview.lua): saved flags of the general record, read by the
-- preview when it shows. The preview's own buttons record no undo step for them; a running animation follows through its own button.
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

-- The Colors page rows of the class resource (Class Power Colors, Additional resource colors, marks) and its Reset buttons are specs
-- in Specs_ColorsGlobal.lua, next to the other opt_colors rows.
Specs.Late(function()
    local Preview = M.ClassPowerStackPreview
    PreviewSwitch("guides", "Guides preview layer", Preview.GuidesEnabled, Preview.SetGuidesEnabled)
    PreviewSwitch("animate", "Animate Preview", Preview.AnimationSaved, Preview.SetAnimationSaved)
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
        function(value) Extras.Select(Extras.Selection(), value) end, function() return Extras.Selection() ~= "marks" end)
end, { rows = { "menu2.classpower.advanced", "menu2.classpower.class-power-preview" } })
