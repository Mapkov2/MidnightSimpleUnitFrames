local _, MSUF = ...
local M = MSUF.MSUF2
local Specs, W = M.EditorSpecs, M.Widgets
local BarsRow, ScopeReason = Specs.Bars.Row, Specs.Bars.ScopeReason

-- The Bars rows of All frames (and the texture rows of the group scopes) that the Bars, Health and Power families do not carry:
-- the Frame shape part (Rounded Texture and Slanted Bars), the four texture dropdowns, the scope bar's tool and reset, and
-- Realtime power text. Each row is the Schema row the Bars model declares (Model/MSUF_Menu2_Model_Bars*.lua), minus a card position;
-- tools/tests/menu_editor_spec_equiv.lua holds each one to what its spec declares. Registered on first lookup: nothing resolves at load.

-- ---- Rounded Texture -------------------------------------------------------------------------------------------------

-- control id tail, saved field, default, label; the first row is the master switch the others wait for.
local ROUNDED = {
    { "rounded.rounded.frames.enabled", "roundedFramesEnabled", false, "Rounded frame texture" },
    { "rounded.rounded.unit.frames", "roundedUnitFrames", true, "Unit frames" },
    { "rounded.rounded.group.frames", "roundedGroupFrames", true, "Group frames" },
    { "rounded.rounded.class.resources", "roundedClassResources", false, "Class resources" },
    { "rounded.rounded.power.bars", "roundedPowerBars", true, "Power bars" },
    { "rounded.rounded.mouseover", "roundedMouseover", true, "Mouseover highlights" },
    { "rounded.rounded.castbars", "roundedCastbars", false, "Castbars" },
}

Specs.Late(function()
    local roundedReason = W.TurnOnReason("Rounded frame texture")
    local function RoundedOn(GB) return GB.ReadB("roundedFramesEnabled", false) == true end

    for index, def in ipairs(ROUNDED) do
        local tail, key, default, label = unpack(def)
        local master = index == 1
        BarsRow(tail, function(GB)
            local row = { master and "switch" or "toggle", key, default, { label }, path = "rounded." .. key, defaultOn = true }
            if master then row.companionWrites = { "bars.slantedBarsEnabled", "bars.roundedUnitFrames", "bars.roundedGroupFrames" } end
            return { kind = "toggle", switch = master, dependents = master, row = row,
                options = { read = GB.ReadB, write = GB.SetRoundedBool },
                enabled = not master and function() return RoundedOn(GB) end or nil,
                reason = not master and roundedReason or nil }
        end)
    end

    -- The strength applies after a short pause, or when the drag ends (the Tools applier, hooked to the slider the row built).
    BarsRow("rounded.rounded.corner.strength", function(GB)
        local rounding = GB.RoundingApplier()
        return { kind = "slider", options = GB.Rows.Commands, beforeBind = rounding.Attach,
            enabled = function() return RoundedOn(GB) end, reason = roundedReason,
            row = { "slider", "rounding", 3, { "Corner rounding", 1, 5, 1 }, path = "rounded.roundedCornerStrength",
                exact = { step = 1, roundStep = true }, get = function() return tonumber(GB.Bars().roundedCornerStrength) or 3 end,
                write = { source = GB.Bars, numberDefault = 3, round = true, clamp = true, skipEqual = true,
                    after = rounding.Queue } --[[schema setter: GlobalBars.11]] } }
    end)
end, { rows = { "menu2.opt.bars" } })

-- ---- Slanted Bars ----------------------------------------------------------------------------------------------------

-- page path suffix, saved field, default, label, and for a frame family its preset keys.
local SLANTED = {
    { "units", "slantedUnitFrames", true, "Unit frames", "SLANTED_PRESET_UNITS" },
    { "groups", "slantedGroupFrames", true, "Group frames", "SLANTED_PRESET_GROUPS" },
    { "class_resources", "slantedClassResources", false, "Class resources" },
    { "power", "slantedPowerBars", true, "Power bars" },
    { "mouseover", "slantedMouseover", true, "Mouseover highlights" },
    { "castbars", "slantedCastbars", false, "Castbars" },
}

Specs.Late(function()
    local slantedReason = W.TurnOnReason("Enable slanted bars")

    for _, def in ipairs(SLANTED) do
        local id, key, default, label, presets = unpack(def)
        local tail = ("slanted." .. id):gsub("_", ".")
        BarsRow(tail, function(GB, env)
            local row = { "toggle", key, default, { label }, path = "slanted." .. id, id = id, defaultOn = true, skipEqual = true }
            if presets then
                row.presetKeys = GB[presets]
                row.companionWrites = GB.Rows.Schema.Fields(row.presetKeys, { "frameBarShape" }).recordPaths
            end
            return { kind = "toggle", row = row, enabled = GB.SlantedSwitchOn, reason = slantedReason,
                options = { read = GB.ReadB, write = function(field, value) GB.Bars()[field] = value end,
                    changed = function(spec, value) GB.SlantedChoiceChanged(env.ctx, spec, value) end,
                    raw = function(field) return GB.Bars()[field] end } }
        end)
    end

    BarsRow("slanted.enabled", function(GB, env)
        local writes = GB.Rows.Schema.ScopedFields({ "frameBarShape" }, nil).keys
        writes[#writes + 1] = "bars.roundedFramesEnabled"
        writes[#writes + 1] = "bars.slantedUnitFrames"
        writes[#writes + 1] = "bars.slantedGroupFrames"
        return { kind = "toggle", switch = true, dependents = true, options = GB.Rows.Commands,
            row = { "switch", "enabled", false, { "Enable slanted bars" }, path = "slanted.enabled", exact = { historyScope = false },
                get = GB.SlantedSwitchOn, companionWrites = writes,
                customSetReason = "Normalizes values or coordinates dependent profile writes and their runtime side effects.",
                set = function(value) GB.SetSlantedEnabled(env.ctx, value) end } }
    end)

    -- One click, one undo step (ApplySlantedPreset records it).
    Specs.AddRow("menu2.opt.bars.global.slanted.apply.preset", function(env)
        local GB = M.GlobalBarsParts
        local meta = GB.Meta("slanted.apply_preset", "action")
        return { kind = "button",
            spec = function()
                return { id = meta.controlId, kind = "button", labelKey = "Apply slanted bars to all frames", scope = "bars",
                    applyDomain = "bars", meta = meta,
                    setting = GB.Rows.Schema.Record({ "bars.slantedBarsEnabled", "bars.slantedUnitFrames", "bars.slantedGroupFrames",
                        "{unit}.frameBarShape", "gf_{scope}.frameBarShape" }) }
            end,
            action = function() GB.ApplySlantedPreset(env.ctx) end }
    end)
end, { rows = { "menu2.opt.bars" } })

-- ---- Textures --------------------------------------------------------------------------------------------------------

local LOCAL_MEDIA_HELP = "Choose Path to use your own image under Interface/AddOns. Restart WoW after adding files. "
    .. "For file checks, use local_media.py from the MSUF GitHub page."
local POWER_TIP = "Art for every unit's power bar. Leave on Same as bar texture to keep the bar art. Each unit frame can override this, "
    .. "and a detached Player power bar keeps its own texture."

Specs.Late(function()
    -- The bar and background textures follow the scope's gate: shared, or a group scope with its own settings.
    local textureReason
    local function TextureReason(GB)
        textureReason = textureReason or function(control)
            if GB.TextureControlsActive() then return nil end
            if GB.GroupScope() then return ScopeReason(GB)(control) end
            return M.Tr("Textures are shared, except where a group has its own. Gradients can be set for each frame or group.")
        end
        return textureReason
    end
    local textureOptions
    local function TextureOptions(GB)
        textureOptions = textureOptions or {
            read = function(key, fallback) return GB.Bars()[key] or fallback end,
            write = function(key, value) GB.Bars()[key] = value end,
            changed = function(row) GB.ApplyBars(row.reason) end,
            raw = function(key) return GB.Bars()[key] end,
        }
        return textureOptions
    end

    -- Foreground and background read and write the scope's texture through the Bars model's scoped accessors.
    for _, def in ipairs({
        { "textures.foreground", "foreground", "Bar textures (SharedMedia)", nil, "textures.foreground", "BarTextureForScope",
            "SetBarTextureForScope", "MSUF2_BAR_TEXTURE" },
        { "textures.background", "background", "Background texture", "Same as foreground texture", "textures.background",
            "BarBackgroundTextureForScope", "SetBarBackgroundTextureForScope", "MSUF2_BAR_BG_TEXTURE" },
    }) do
        local tail, key, label, noneLabel, path, getter, setter, applyReason = unpack(def)
        BarsRow(tail, function(GB, env)
            return { kind = "dropdown", options = TextureOptions(GB), enabled = GB.TextureControlsActive, reason = TextureReason(GB),
                row = { "dropdown", key, "", { label, function() return GB.TextureValues(noneLabel) end, env.width }, path = path,
                    get = GB[getter], tip = Specs.Tip(label, LOCAL_MEDIA_HELP, Specs.TipOpts.right),
                    customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
                    set = function(value) if GB[setter](value) then GB.ApplyBars(applyReason) end end } }
        end)
    end

    -- The power bar's own art, listed for every scope; neither follows the texture gate.
    for _, def in ipairs({
        { "textures.power.foreground", "powerBarTexture", "Power bar texture", "Same as bar texture", "textures.power_foreground",
            "MSUF2_POWER_BAR_TEXTURE", Specs.Tip("Power Bar Texture", POWER_TIP, Specs.TipOpts.right) },
        { "textures.power.background", "powerBarBgTexture", "Power background texture", "Use bar background texture",
            "textures.power_background", "MSUF2_POWER_BAR_BG_TEXTURE",
            Specs.Tip("Power background texture", "Background art behind every unit's power bar. Each unit frame can override it.",
                Specs.TipOpts.right) },
    }) do
        local tail, key, label, noneLabel, path, applyReason, tip = unpack(def)
        BarsRow(tail, function(GB, env)
            return { kind = "dropdown", options = TextureOptions(GB),
                row = { "dropdown", key, "", { label, function() return GB.TextureValues(noneLabel) end, env.width }, path = path,
                    skipEqual = true, reason = applyReason, tip = tip } }
        end)
    end
end, { rows = { "menu2.opt.bars" } })

-- ---- Realtime power text and the scope bar ---------------------------------------------------------------------------

Specs.Late(function()
    -- Only the Player frame reads it, so it changes on the Shared scope alone.
    BarsRow("power.realtime.text", function(GB)
        return { kind = "toggle", options = GB.Rows.Commands, enabled = GB.SharedScope,
            row = { "toggle", "realtime", true, { "Realtime power text" }, path = "power.realtime_text",
                get = function() return GB.ReadB("realtimePowerText", true) ~= false end,
                write = { source = GB.Bars, boolean = true, skipEqual = true, after = function()
                    M.RequestUnitDomains("player", "MSUF2_BARS_REALTIME_POWER", { preview = true, power = true, text = true })
                end }, --[[schema setter: GlobalBars.19]]
                tip = "Updates the Player power text on every power tick instead of the regular update rate. Only the Player frame "
                    .. "uses it; set it in All frames.", tipOpts = "power" } }
    end)

    -- The editor shows the "Editing:" scope bar as a tool row (its own header already holds the scope selector).
    Specs.AddRow("menu2.opt.bars.global.scope.selector", Specs.ScopeSelectorTool)

    -- "Reset all bar overrides": the button runs ResetScopeOverrides (Model/MSUF_Menu2_Model_Bars_Textures.lua) and records one
    -- undo step (history = true).
    Specs.AddRow("menu2.opt.bars.global.scope.overrides.reset", function(env)
        local GB = M.GlobalBarsParts
        local meta = GB.Meta("scope.overrides.reset", "action")
        return { kind = "button", history = true,
            spec = function()
                return { id = meta.controlId, kind = "button", labelKey = "Reset", scope = "bars", applyDomain = "bars", meta = meta,
                    actionKey = meta.actionKey }
            end,
            action = function() GB.ResetScopeOverrides(env.ctx) end }
    end)
end, { rows = { "menu2.opt.bars" } })
