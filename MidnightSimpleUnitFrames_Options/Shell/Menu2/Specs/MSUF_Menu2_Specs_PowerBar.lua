local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, Schema = M.EditorSpecs, M.ControlSchema
local FILE = "Shell/Menu2/Specs/MSUF_Menu2_Specs_PowerBar.lua"

-- Spec family: the unit's Power bar rows (Model/MSUF_Menu2_Model_UnitVisual_Power.lua) and the power gradient rows of the
-- shared Bars page. The Class Resources rows are in Specs_Power.lua, which loads next. Each row is the Schema row its page
-- binds, minus the card position; tools/tests/menu_editor_spec_equiv.lua holds every row to the page's control, its gate and
-- its disabled reason.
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
    ensureWidthObservers(true)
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

-- The gates the page's Gates stage applies: the Show switch, the detach switch, and the detached shape.
local function PowerOn(unit) return M.UnitPage.ReadBool(unit, "showPowerBar", true) end
Specs.UnitPowerOn = PowerOn
local function DetachedOn(unit) return PowerOn(unit) and M.UnitPage.ReadBool(unit, "powerBarDetached", false) end
local function Orb(unit) return unit == "player" and DetachedShape(unit) == "ORB" end
local function IsManualWidth(owner)
    return tostring(owner.detachedPowerBarWidthMode or "manual"):lower() == "manual"
end
local function ManualWidth(unit)
    return IsManualWidth(unit == "player" and M.UnitPage.GetBars() or M.UnitPage.GetConf(unit))
end
local WIDTH_MODES = M.ValueTextList("manual", "Manual", "cooldown", "Essential Cooldowns", "utility", "Utility Cooldowns",
    "tracked_buffs", "Tracked Buffs")
local playerWidthTip = Tip("Detached bar width", "Manual width for the detached Player power bar. Available while Width mode is Manual; "
    .. "dragging it releases Sync width to Class Resource, because that sync would otherwise win. Unset, the bar "
    .. "inherits the Player frame width.")

local GATES = {
    power = PowerOn,
    attached = function(unit) return PowerOn(unit) and not DetachedOn(unit) end,
    detached = DetachedOn,
    detachedBar = function(unit) return DetachedOn(unit) and not Orb(unit) end,
    detachedWidth = function(unit)
        return DetachedOn(unit) and not Orb(unit) and ManualWidth(unit)
    end,
    orb = function(unit) return DetachedOn(unit) and Orb(unit) end,
    textOnBar = DetachedOn,
}

-- The hover reasons of the page's gate groups: the Show switch, the detach switch (on for detached rows, off for attached),
-- and the detached shape (Orb vs Bar/Round/Crystal).
local reasonsByUnit = {}
local function PowerReasons(unit)
    local reasons = reasonsByUnit[unit]
    if reasons then return reasons end
    local W = M.Widgets
    local show = W.TurnOnReason("Show power bar", function() return PowerOn(unit) end)
    local detach = W.TurnOnReason("Detach from frame", function() return DetachedOn(unit) end)
    local attach = W.TurnOffReason("Detach from frame", function() return not DetachedOn(unit) end)
    local notOrb = W.SetValueReason("Detached shape", "Bar / Round / Crystal", function() return not Orb(unit) end)
    local isOrb = W.SetValueReason("Detached shape", "Orb", function() return Orb(unit) end)
    reasons = {
        power = show,
        detached = W.ReasonChain(show, detach),
        detachedBar = W.ReasonChain(show, detach, notOrb),
        orb = W.ReasonChain(show, detach, isOrb),
        attached = W.ReasonChain(show, attach),
    }
    reasons.detachedWidth = W.ReasonChain(reasons.detachedBar, W.SetValueReason("Width mode", "Manual", function() return ManualWidth(unit) end))
    reasonsByUnit[unit] = reasons
    return reasons
end

local function SetManualDetachedWidth(unit, value, reason)
    local UP = M.UnitPage
    if not ManualWidth(unit) then return false end
    if unit == "player" then UP.GetConf(unit).detachedPowerBarSyncClassPower = false end
    UP.SetNumber(unit, "detachedPowerBarWidth", value, reason, DETACHED_OPTS)
    Ensure()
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
        reason = "MSUF2_POWER_DETACHED_SYNC", opts = DETACHED_OPTS, gate = "detachedBar", needs = "detachedBar", dependents = true,
        afterSet = Ensure, read = function(unit) return Specs.Flagged(M.UnitPage.GetConf(unit), "detachedPowerBarSyncClassPower", true) end },
    { id = "detachedPowerBarAnchorToClassPower", kind = "toggle", default = false, args = { "Anchor to Class Resource" },
        reason = "MSUF2_POWER_DETACHED_ANCHOR", opts = DETACHED_OPTS, gate = "detached", needs = "detached", dependents = true },
    { id = "width", key = "detachedPowerBarWidth", kind = "slider", args = { "Detached bar width", 10, 800, 1, 300 },
        default = function(unit) return M.UnitPage.ReadNumber(unit, "width", 250) end,
        reason = "MSUF2_POWER_DETACHED_W", opts = DETACHED_OPTS, gate = "detachedWidth", needs = "detachedWidth", dependents = true },
    { id = "height", key = "detachedPowerBarHeight", kind = "slider", default = 6, args = { "Detached bar height", 2, 800, 1, 300 },
        reason = "MSUF2_POWER_DETACHED_H", opts = DETACHED_OPTS, gate = "detachedBar", needs = "detachedBar" },
    { id = "detachedPowerBarFrameLevelOffset", kind = "slider", default = 6, args = { "Detached bar layer (1-30)", 1, 30, 1, 300 },
        reason = "MSUF2_POWER_DETACHED_LAYER", opts = DETACHED_OPTS, gate = "detached", needs = "detached" },
    { id = "detachedPowerOrbSize", kind = "slider", default = 54, args = { "Orb size", 20, 160, 1, 300 },
        reason = "MSUF2_POWER_DETACHED_ORB_SIZE", opts = DETACHED_OPTS, gate = "orb", needs = "orb" },
}

local function SetDetached(unit, value)
    local conf = M.UnitPage.GetConf(unit)
    conf.powerBarDetached = value and true or false
    if conf.powerBarDetached then SeedUnitDetached(conf, unit) end
    Ensure()
    M.RequestUnitDomains(unit, "MSUF2_POWER_DETACHED", DETACHED_OPTS)
    RefreshClassPower()
end

Specs.AddRow("unit.power.detachedpowerbarwidthmode", function(env)
    local unit, UP = env.unit, M.UnitPage
    local function Read() return UP.GetConf(unit).detachedPowerBarWidthMode or "manual" end
    local values = M.WidthModeValues(WIDTH_MODES, Read)
    return { kind = "dropdown", enabled = GATES.detachedBar, reason = PowerReasons(unit).detachedBar, dependents = true, values = values,
        row = { "dropdown", "widthMode", "manual", { "Width mode", values, env.width },
            scope = unit, meta = UP.SettingMeta(env.ctx, "power.detachedPowerBarWidthMode", unit, "detachedPowerBarWidthMode"),
            get = Read, write = { call = UP.SetString, args = { "MSUF2_POWER_DETACHED_MODE", DETACHED_OPTS }, after = Ensure } } }
end)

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
        if unit == "player" then
            row.tip = playerWidthTip
            row.companionWrites = { "player.detachedPowerBarSyncClassPower" }
        end
        row.customSetReason = "Writes manual width only with a manual source and releases Player width sync."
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

-- The Show switch: the section's list switch (Specs.AddPresence) and the same switch as a row of the part.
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
    return { kind = "toggle", row = ShowRow(env.ctx, env.unit), dependents = true }
end)
Specs.AddPresence("unit.power.show", {
    -- The list switch stays on while Class Resources own the Player power bar (the page switch is only locked in its section).
    enabled = function(unit) return M.UnitPage.FrameEnabled(unit) end,
    row = function(ctx, unit) return ShowRow(ctx, unit), "toggle" end,
})

-- Target is another view of the player's resource. The five fields below
-- deliberately have no separate colour, resource-type or appearance state.
local TARGET_RESOURCE = {
    { "show", "showTargetClassPower", false, "Class resource" },
    { "width", "targetClassPowerWidth", 114, "Width", 30, 800 },
    { "height", "targetClassPowerHeight", 5, "Height", 2, 30 },
    { "x", "targetClassPowerOffsetX", 5, "Offset X", -800, 800 },
    { "y", "targetClassPowerOffsetY", -8, "Offset Y", -800, 800 },
}

function Specs.AddTargetResource(parts)
    local part = { key = "Class resource", label = "Class resource", settings = {} }
    for i, def in ipairs(TARGET_RESOURCE) do
        local id = "menu2.uf_target.unit.resource." .. def[1]
        local axis = (i == 4 or i == 5) and def[1] or nil
        local row = { key = id, control = id, page = "uf_target", section = "resource", group = i == 1 and "shown" or "size",
            label = def[4], savedKey = "bars." .. def[2], factoryValue = def[3], kind = i == 1 and "toggle" or "slider",
            geometry = axis, handleField = axis and "handleClassPower" }
        part.settings[i] = row
    end
    part.presence = part.settings[1]
    parts[#parts + 1] = part
end

local function TargetResourceRow(ctx, def)
    local name, key, fallback, label, low, high = unpack(def)
    local A = M.ClassPowerPageParts
    local function Read()
        local value = A.Bars()[key]
        if value == nil then return fallback end
        return value
    end
    local function Apply()
        if low then MSUF.ClassPowerConfig.PlaceTarget() else A.ApplyClassPower() end
        M.RequestUnitDomains("target", "MSUF2_TARGET_RESOURCE", { preview = true, history = false })
    end
    return { low and "slider" or "sectionSwitch", key, fallback, { label, low, high, 1, 200 }, get = Read,
        scope = "target", meta = M.UnitPage.SettingMeta(ctx, "resource." .. name, "bars", key), roundStep = low ~= nil,
        write = { source = A.Bars, boolean = not low, after = Apply } }
end
for _, def in ipairs(TARGET_RESOURCE) do
    Specs.AddRow("unit.resource." .. def[1], function(env)
        return { kind = def[5] and "slider" or "toggle", row = TargetResourceRow(env.ctx, def), dependents = not def[5] }
    end)
end
Specs.AddPresence("unit.resource.show", {
    enabled = function(unit) return M.UnitPage.FrameEnabled(unit) end,
    row = function(ctx) return TargetResourceRow(ctx, TARGET_RESOURCE[1]), "toggle" end,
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
            GB.GradientScopeSet("enablePowerGradient", value and true or false, nil, nil, false)
            GB.ApplyGradientRuntime("MSUF2_POWER_GRADIENT", "power")
        end },
    { path = "gradient.power.strength", meta = "gradient.power.strength", kind = "slider", key = "powerGradientStrength",
        label = "Power strength (%)", default = 0.45, args = { "Power strength (%)", 0, 1, 0.05, 220 }, range = { 0, 1, 0.05 },
        applyReason = "MSUF2_POWER_GRADIENT_STRENGTH", legacyKey = "gradientStrength", enabled = PowerGradientOn,
        needsLabel = "Power gradient", needsKey = "enablePowerGradient", beforeBind = M.UsePercentInput,
        tip = "How dark the power bar shade gets at its strongest edge. 0% shows no shade, 100% uses the full shade color.",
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
        return { kind = def.kind, switch = def.kind == "toggle" or nil, dependents = def.kind == "toggle" or nil,
            spec = function() return spec end, enabled = def.enabled,
            reason = GradientReason(def), beforeBind = def.beforeBind,
            invoke = M.UnitEditorRows.ScopedInvoker("editorBarsScope", env.unit),
            row = { def.kind, def.key, def.default, def.args, reason = def.applyReason, gradientKind = "power",
                legacyKey = def.legacyKey, tip = Specs.Tip(def.label, def.tip, GB.Rows.tipOpts.label) } }
    end)
end

-- The pad's arrows wait for the power gradient like the strength does.
Specs.Bars.GradientArrows("power", "MSUF2_POWER_GRADIENT_DIRECTION", function() return PowerGradientOn, GradientReason(POWER_GRADIENT[2]) end)

-- Shared with the Class Resources rows in Specs_Power.lua.
Specs.PowerBar = { Tip = Tip, SeedDetached = SeedDetached, FILL = FILL, DETACH = DETACH,
    IsManualWidth = IsManualWidth, widthModes = WIDTH_MODES, playerWidthTip = playerWidthTip }
