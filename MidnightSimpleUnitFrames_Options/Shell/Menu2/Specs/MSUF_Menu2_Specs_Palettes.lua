local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The colors palette of a part header (the ::: button). A palette spec names the context-color options the header opens
-- its picker with, resolved when the header is built or clicked, so no page is built for it. Each part answers a table of
-- option sets: Opacity (health, resource), Health and Whole frame (frame, resource), the Castbar parts (general, surface,
-- icon, spell, target, time). tools/tests/menu_editor_spec_equiv.lua holds each to the options the 7.0 pages registered.
local MODES = { class = true, gradient = true, healthclassic = true, classred = true, unified = true, dark = true }

-- The undo state of a context-color swatch (decl.state): the provider the picker captures and restores, resolved when it asks.
function Specs.ContextState(reference) return function() return M.ResolveContextColorReferences(reference)[1] end end

local function Options(refs, context, opts)
    opts.context = context
    opts.getTargets = function()
        local resolver = M.ResolveContextColorReferences
        if type(resolver) ~= "function" then return {} end
        return resolver(refs(), context())
    end
    if opts.isRelevant == nil then
        opts.isRelevant = function()
            local count = #refs()
            return count > 0 and count <= (opts.maxTargets or 4)
        end
    end
    return opts
end
-- The All frames castbar palettes (Tools/MSUF_Menu2_Tools_CastbarActions.lua) build their options the same way.
Specs.ContextOptions = Options

local function EffectiveHealthMode(unit)
    local UP = M.UnitPage
    local conf = UP.GetConf(unit) or {}
    local mode = type(conf.healthColorMode) == "string" and conf.healthColorMode:lower() or nil
    if mode == "global" or not MODES[mode or ""] then
        local general = UP.GetGeneral()
        mode = type(general.barMode) == "string" and general.barMode:lower() or nil
        if not MODES[mode or ""] then mode = general.useClassColors == true and "class" or "dark" end
        if mode == "gradient" and general.enableHealthGradient == false then mode = "class" end
    end
    return mode
end
Specs.EffectiveHealthMode = EffectiveHealthMode

local function PetUsesPlayerClass(unit) return unit == "pet" and M.UnitPage.GetGeneral().petFrameUsePlayerClassColor == true end

-- shared: the All frames colors the "Shared health colors" action opens; otherwise One color is the frame's own color.
local function HealthRefs(unit, shared)
    local mode, refs = EffectiveHealthMode(unit), {}
    if mode == "gradient" then refs = { "health.gradient.low", "health.gradient.mid", "health.gradient.high" }
    elseif mode == "unified" then refs = { shared and "health.unified" or "health.own" }
    elseif mode == "class" then
        refs = { PetUsesPlayerClass(unit) and "unit.class.current" or unit == "pet" and "unit.pet" or "health.current" }
    end
    refs[#refs + 1] = "health.background.current"
    return refs
end

local function HealthContext(unit, unitBackground)
    local context = { unit = unit, healthMode = EffectiveHealthMode(unit), unitBackground = unitBackground }
    if PetUsesPlayerClass(unit) and UnitClass then context.classToken = select(2, UnitClass("player")) end
    return context
end

-- Health Bar Colors of the Opacity card.
local function HealthBarOptions(unit)
    return Options(function() return HealthRefs(unit) end, function() return HealthContext(unit, true) end, {
        title = "Health bar colors", maxTargets = 6, note = "Colors follow this frame's effective health color scheme.",
        historySource = "menu:unit-alpha-health-colors",
        isRelevant = function()
            local resolver = M.ResolveContextColorReferences
            if type(resolver) ~= "function" then return false end
            local targets = resolver(HealthRefs(unit), HealthContext(unit, true))
            local count = type(targets) == "table" and #targets or 0
            return count > 0 and count <= 6
        end })
end

local function ResourceBarOptions(unit)
    local function Refs()
        local UP = M.UnitPage
        local refs = { "power.current" }
        local general, bars = UP.GetGeneral(), UP.GetBars and UP.GetBars() or {}
        if not (general.powerBarBgMatchBarColor == true or bars.powerBarBgMatchBarColor == true) then
            refs[#refs + 1] = "bar.power_background"
        end
        return refs
    end
    return Options(Refs, function() return { unit = unit } end, { title = "Resource bar colors",
        note = "A matched resource background is derived from Health instead.", historySource = "menu:unit-alpha-resource-colors" })
end

-- The Basics card's colors: the frame's effective Health Color Scheme and the colors of the health change styles it uses.
local function FrameOptions(unit, unitBackground, shared)
    local UP = M.UnitPage
    local function Refs() return M.UnitSectionsShared.AppendHealthChangeColorRefs(UP.GetConf(unit), HealthRefs(unit, shared)) end
    return Options(Refs, function() return HealthContext(unit, unitBackground) end, { title = M.Format("%s Health Colors", UP.UnitTopLabel(unit)),
        note = "Colors follow this frame's effective Health Color Scheme.", historySource = "menu:unit-frame-basics-health-colors",
        maxTargets = 8 })
end

Specs.AddPalette("Opacity", function(env) return { health = HealthBarOptions(env.unit), resource = ResourceBarOptions(env.unit) } end)
Specs.AddPalette("Health", function(env) return { frame = FrameOptions(env.unit, nil, env.shared) } end)
Specs.AddPalette("Whole frame", function(env) return { frame = FrameOptions(env.unit, true), resource = ResourceBarOptions(env.unit) } end)

-- The castbar color sets of one unit: its own palette, the surface colors, the icon border color and the three texts, whose
-- picker is the text quick settings. A unit without a castbar has none.
local CAST_TEXTS = {
    spell = { ref = "cast.spell_text.current", title = "Cast spell text color", source = "menu:unit-castbar-spell-text-color" },
    target = { ref = "cast.target_text.current", title = "Cast target text color", source = "menu:unit-castbar-target-text-color" },
    time = { ref = "cast.time_text.current", title = "Cast time text color", source = "menu:unit-castbar-time-text-color" },
}

local function CastbarOptions(env)
    local unit, UP = env.unit, M.UnitPage
    local fields = UP.CASTBAR_FIELDS[unit]
    if not fields then return end
    local prefix = UP.CastbarSpecKit.prefix[unit]
    local function Context() return { unit = unit } end
    local function GeneralRefs()
        local refs, general = {}, UP.GetGeneral()
        if unit == "player" and general.playerCastbarOverrideEnabled == true then
            refs[1] = tostring(general.playerCastbarOverrideMode or "CLASS"):upper() == "CUSTOM" and "cast.player_override" or "unit.class.current"
        elseif unit == "focus" and general.focusCastbarOverrideEnabled == true then
            refs[1], refs[2] = "cast.focus_override", "cast.non_interruptible"
        else
            refs[1], refs[2] = "cast.interruptible", "cast.non_interruptible"
        end
        refs[#refs + 1] = "cast.interrupt_feedback"
        return refs
    end
    local function IconRefs()
        local style = UP.GetGeneral()[prefix and prefix .. "IconBorderStyle" or "IconBorderStyle"]
        if style == nil or style == "" then style = "DARK" end
        return tostring(style):upper() == "CASTBAR" and { "cast.border" } or {}
    end
    local function Text(name)
        local text = CAST_TEXTS[name]
        return { title = text.title, historyLabel = text.title, historySource = text.source, textSettings = { scope = "shared", unit = unit,
            kind = name == "target" and "cast_target" or "cast", colorReferences = { text.ref }, colorContext = Context, colorTitle = text.title,
            subtitle = "Castbar text follows All frames until this text gets its own color.",
            capabilities = { baseline = false } } }
    end
    return {
        general = Options(GeneralRefs, Context, { title = M.Format("%s castbar colors", UP.UnitTopLabel(unit)),
            note = "Player colors follow the active override mode.", historySource = "menu:unit-castbar-general-colors" }),
        surface = Options(function() return { "cast.background", "cast.border", "cast.latency" } end, function() return {} end,
            { title = "Castbar surface colors", note = "Shared castbar background and outline colors.",
                historySource = "menu:unit-castbar-surface-colors" }),
        icon = Options(IconRefs, function() return {} end, { title = "Castbar icon border color",
            note = "Used by the Castbar icon-border style.", historySource = "menu:unit-castbar-icon-border-color" }),
        spell = Text("spell"), target = fields.targetName and Text("target") or nil, time = Text("time"),
    }
end

for _, key in ipairs({ "Castbar", "Castbar icon", "Castbar text", "Cast target text", "Castbar time" }) do
    Specs.AddPalette(key, CastbarOptions)
end
