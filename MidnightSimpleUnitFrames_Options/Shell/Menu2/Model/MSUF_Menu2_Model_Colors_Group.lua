local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Colors model: Group Frame colors.
-- Owns the shared Party / Raid / Mythic Raid color readers and writers and the
-- group color rows. It loads after the Colors model, picks the helpers from
-- M.ColorsPage and publishes its readers there for the Group sections
-- (Public/MSUF_Menu2_Colors_Group.lua) and the context-color registry.
local Schema = M.ControlSchema
local AP = M.AdvancedPage or {}
local floor = math.floor
local max = math.max
local min = math.min
local DB, G = AP.DB, AP.G
local ValueTextPairs = M.ValueTextPairs
local CP = M.ColorsPage or {}
M.ColorsPage = CP
local CurrentApplyService, GeneralRGB, Meta, Opt = CP.CurrentApplyService, CP.GeneralRGB, CP.Meta, CP.Opt
local GROUP_COLOR_DB_KEYS = { "gf_party", "gf_raid", "gf_mythicraid" }
local EDITOR_KEYS = { gf_party = { "gf_party" }, gf_raid = { "gf_raid" }, gf_mythicraid = { "gf_mythicraid" } }
local function ColorRoots() return EDITOR_KEYS[M.editorGroupColorScope] or GROUP_COLOR_DB_KEYS end
local GROUP_COLOR_KINDS = { "party", "raid", "mythicraid" }
local GROUP_BAR_MODES = (M.GroupSpecs and M.GroupSpecs.GF_BAR_MODES)
    or ValueTextPairs("GLOBAL=Same as All frames|CLASS=Class Color|dark=Dark Mode|unified=Unified Color|GRADIENT=Health Gradient|" ..
        "HEALTHCLASSIC=Green to red|CLASSRED=Class to red|CUSTOM=Custom Color")
local GROUP_HEALTH_MODES = ValueTextPairs "CLASS=Class|GRADIENT=Gradient|CUSTOM=Custom|DARK=Dark Mode|UNIFIED=Unified Color"
-- Shipped profiles use both spellings accepted by the runtime. Display a
-- valid option without rewriting the profile when the editor opens.
local BAR_MODE_ALIASES = { healthclassic = "HEALTHCLASSIC", classred = "CLASSRED",
    class = "CLASS", gradient = "GRADIENT", custom = "CUSTOM", DARK = "dark", UNIFIED = "unified" }
local function GroupDBConf(dbKey)
    local db = DB()
    db[dbKey] = db[dbKey] or {}
    return db[dbKey]
end
local function GroupRead(key, defaultValue)
    local db = DB()
    for _, keyRoot in ipairs(ColorRoots()) do
        local conf = db[keyRoot]
        if conf and conf[key] ~= nil then return conf[key] end
    end
    return defaultValue
end
local function GroupNum(key, defaultValue)
    return tonumber(GroupRead(key, defaultValue)) or defaultValue or 0
end
local function GroupBool(key, defaultValue)
    local value = GroupRead(key, defaultValue and true or false)
    return value and true or false
end
local function RequestGroupColorApply(reason, mode)
    local apply = CurrentApplyService()
    if apply and type(apply.RequestGroup) == "function" then
        return apply.RequestGroup("group", mode or "visual", reason or "MSUF2_GROUP_COLORS")
    end
    local GP = M.GroupPage
    if GP and type(GP.QueueGF) == "function" then
        for i = 1, #GROUP_COLOR_KINDS do GP.QueueGF(GROUP_COLOR_KINDS[i], mode or "visual") end
        return true
    end
    return false
end
local function SetGroupValue(key, value, reason, mode)
    local changed = false
    for _, keyRoot in ipairs(ColorRoots()) do
        local conf = GroupDBConf(keyRoot)
        if conf[key] ~= value then
            conf[key] = value
            changed = true
        end
    end
    if changed then RequestGroupColorApply(reason, mode or "visual") end
    return changed
end
local function SetGroupRGB(prefix, r, g, b, reason, mode)
    local changed = false
    for _, keyRoot in ipairs(ColorRoots()) do
        local conf = GroupDBConf(keyRoot)
        if conf[prefix .. "R"] ~= r or conf[prefix .. "G"] ~= g or conf[prefix .. "B"] ~= b then
            conf[prefix .. "R"], conf[prefix .. "G"], conf[prefix .. "B"] = r, g, b
            changed = true
        end
    end
    if changed then RequestGroupColorApply(reason, mode or "visual") end
end
local function SetGroupRGBA(prefix, alphaKey, r, g, b, a, reason, mode)
    local changed = false
    for _, keyRoot in ipairs(ColorRoots()) do
        local conf = GroupDBConf(keyRoot)
        if conf[prefix .. "R"] ~= r or conf[prefix .. "G"] ~= g or conf[prefix .. "B"] ~= b
            or (a ~= nil and conf[alphaKey] ~= a)
        then
            conf[prefix .. "R"], conf[prefix .. "G"], conf[prefix .. "B"] = r, g, b
            if a ~= nil then conf[alphaKey] = a end
            changed = true
        end
    end
    if changed then RequestGroupColorApply(reason, mode or "visual") end
end
-- A local background is rendered only when both the mode and the RGB
-- override are set. Keep the saved swatch when returning to Frame Defaults.
local function SetGroupBackground(mode, r, g, b, scope)
    if mode == "GLOBAL" then mode = nil end
    local override = mode == "custom" and true or nil
    local changed, modeChanged = false, false
    for _, key in ipairs(EDITOR_KEYS[scope] or ColorRoots()) do
        local conf = GroupDBConf(key)
        local nextMode, nextOverride, nr, ng, nb = mode, override, r, g, b
        local originalMode = Schema.OriginalValue(conf, "barBgColorMode")
        local originalOverride = Schema.OriginalValue(conf, "barBgColorOverride")
        if r ~= nil and not originalOverride and (originalMode or M.ColorsBackgroundMode.GetColor()) == "custom" then
            local dr, dg, db = CP.Req.MSUF_GetBarBackgroundTintRGBA()
            local own = r ~= dr or g ~= dg or b ~= db
            local function Project(field, value)
                if not own then value = conf[field] end
                return Schema.ProjectedValue(conf, field, own, value)
            end
            nextMode = Project("barBgColorMode", mode)
            nextOverride = Project("barBgColorOverride", override)
            nr, ng, nb = Project("bgR", r), Project("bgG", g), Project("bgB", b)
        else
            for _, field in ipairs({ "barBgColorMode", "barBgColorOverride", "bgR", "bgG", "bgB" }) do
                Schema.ForgetProjection(conf, field)
            end
        end
        if conf.barBgColorMode ~= nextMode or conf.barBgColorOverride ~= nextOverride then
            conf.barBgColorMode, conf.barBgColorOverride = nextMode, nextOverride
            modeChanged = true
        end
        if r ~= nil and (conf.bgR ~= nr or conf.bgG ~= ng or conf.bgB ~= nb) then
            conf.bgR, conf.bgG, conf.bgB = nr, ng, nb
            changed = true
        end
    end
    if changed or modeChanged then RequestGroupColorApply("MSUF2_GROUP_COLORS", "visual") end
    return modeChanged
end
local function GroupBackgroundMode()
    local mode = GroupRead("barBgColorMode")
    -- Some presets store a local tint while inheriting the custom mode.
    if not mode and GroupBool("barBgColorOverride", false) and M.ColorsBackgroundMode.GetColor() == "custom" then
        return "custom"
    end
    return mode or "GLOBAL"
end
-- unowned: what a group without a background color of its own shows, the All frames tint or the shipped grey.
local function GroupBackgroundRGB(scope, unowned)
    local conf = DB()[scope or M.editorGroupColorScope or "gf_party"] or {}
    if (unowned or conf.barBgColorOverride ~= true) and (conf.barBgColorMode or M.ColorsBackgroundMode.GetColor()) == "custom" then
        local r, g, b = CP.Req.MSUF_GetBarBackgroundTintRGBA()
        return r, g, b
    end
    if unowned then return .10, .10, .10 end
    return tonumber(conf.bgR) or .10, tonumber(conf.bgG) or .10, tonumber(conf.bgB) or .10
end
-- Drops each group's own background color. A mode picked in the dropdown (class, health) stays.
local function ResetGroupBackground()
    for _, key in ipairs(ColorRoots()) do
        local conf = GroupDBConf(key)
        local mode = conf.barBgColorMode
        SetGroupBackground(mode ~= "custom" and mode or nil, nil, nil, nil, key)
        conf.bgR, conf.bgG, conf.bgB = .10, .10, .10
    end
    RequestGroupColorApply("MSUF2_GROUP_COLORS", "visual")
end
CP.GroupBackgroundRGB, CP.SetGroupBackground, CP.GroupBackgroundMode = GroupBackgroundRGB, SetGroupBackground, GroupBackgroundMode
local function GroupRGB(prefix, dr, dg, db)
    return GroupNum(prefix .. "R", dr), GroupNum(prefix .. "G", dg), GroupNum(prefix .. "B", db)
end
-- A group without a gradient stop of its own shows the shared one.
local function GroupGradientRGB(prefix, dr, dg, db)
    return GroupRGB(prefix, GeneralRGB(prefix, dr, dg, db))
end
local function HealerManaTextRGB() return GroupRGB("healerManaText", 1, 1, 1) end
local function SetHealerManaTextRGB(r, g, b)
    SetGroupRGB("healerManaText", r, g, b, "MSUF2_GROUP_HEALER_MANA_TEXT", "rebuild")
end
local function ApplyHealerManaText()
    return RequestGroupColorApply("MSUF2_GROUP_HEALER_MANA_TEXT", "rebuild")
end
local function Clamp01(value, fallback)
    value = tonumber(value)
    if value == nil then value = fallback or 0 end
    if value < 0 then return 0 end
    if value > 1 then return 1 end
    return value
end
local function PercentLabel(label, value)
    return M.Format("%s: %s", M.Tr(tostring(label or "")), tostring(floor(Clamp01(value, 0) * 100 + 0.5)) .. "%")
end
-- Each Party / Raid / Mythic Raid scope stores its own copy of a key: the control names the Party
-- copy and keeps the other scopes reachable through search. One write fans out over three profile
-- roots, so these rows keep whole-profile undo (historyScope = false). The Health bar color row
-- stores under a prefix that follows the bar mode; its patterns come from the Colors Meta tables.
local function GroupExact(key, kind, row)
    local exact = { historyScope = false }
    if kind == "color" and row.get then return exact end
    local suffixes = kind == "color" and { "R", "G", "B" } or { "" }
    local keys = {}
    for i = 1, #GROUP_COLOR_DB_KEYS do
        for j = 1, #suffixes do keys[#keys + 1] = GROUP_COLOR_DB_KEYS[i] .. "." .. key .. suffixes[j] end
    end
    exact.settingKey, exact.searchSettingKeys = keys[1], keys
    return exact
end
-- The declaration of one group row and its reader; the editor binds the same one for a row it serves from its own spec.
local function GroupRowSpec(row, kind)
    local key, default = row[2], row[3]
    local function get()
        if key == "bg" then return GroupBackgroundRGB() end
        if row.inheritGradient then return GroupGradientRGB(key, default[1], default[2], default[3]) end
        if row.get then return row.get() end
        if kind == "color" then return GroupRGB(key, default[1], default[2], default[3]) end
        if kind == "slider" then return GroupNum(key, default) end
        if kind == "toggle" then return GroupBool(key, default) end
        return GroupRead(key, default) or default
    end
    local function set(value, g, b)
        if row.set then return row.set(value, g, b) end
        if kind == "color" then return SetGroupRGB(key, value, g, b, row.reason or "MSUF2_GROUP_COLORS", row.mode or "visual") end
        if kind == "slider" then value = Clamp01(value, default)
        elseif kind == "toggle" then value = value and true or false
        else value = value or default end
        if row.inheritGlobal and value == "GLOBAL" then value = nil end
        SetGroupValue(key, value, row.reason or "MSUF2_GROUP_COLORS", "visual")
        if row.after then row.after() end
    end
    local meta = row.meta or Meta(row.path or "group_frame.color." .. key, nil, GroupExact(key, kind, row))
    local spec = { id = meta.controlId, kind = kind, key = key, labelKey = row.label or row[4][1],
        scope = "colors", applyDomain = "groupColors", meta = meta, settingPath = meta.settingKey, get = get,
        writeTargets = row.writeTargets, companionWrites = row.companionWrites,
            customSetReason = "Writes group color channels and the selected scope override together.", set = set }
    if kind == "slider" then
        -- The live label names the slider on screen; search needs it as the label.
        meta.label = row.label
        spec.range, spec.defaultSource = { 0, 1, 0.05 }, function() return default end
    end
    return spec, get
end
-- Where a gradient stop stands in a section of this width: x, y and label width.
local function GroupGradientPlace(index, width)
    local columnWidth = max(92, floor((width - 24) / 3))
    return 12 + (index - 1) * columnWidth, -140, min(58, columnWidth - 46)
end
local function GroupGradientRows(width)
    local rows = {}
    for i, row in ipairs({
        { "Low", "healthGradientLow", 1, 0, 0 },
        { "Mid", "healthGradientMid", 1, 1, 0 },
        { "High", "healthGradientHigh", 0, 1, 0 },
    }) do
        local x, y, labelWidth = GroupGradientPlace(i, width)
        rows[i] = { "color", row[2], { row[3], row[4], row[5],
            current = function() return GeneralRGB(row[2], row[3], row[4], row[5]) end,
            reset = function() SetGroupRGB(row[2], nil, nil, nil, "MSUF2_GROUP_GRADIENT") end }, { row[1] }, inheritGradient = true,
            position = { x, y, labelWidth, 34 },
            reason = "MSUF2_GROUP_GRADIENT" }
    end
    return rows
end
local function SettingsCache()
    local getCache = Opt.MSUF_UFCore_GetSettingsCache
    return type(getCache) == "function" and getCache() or nil
end
local function CurrentGlobalBarColor()
    local cache = SettingsCache()
    local modeKey = cache and cache.barMode
    if modeKey == "unified" then
        return cache.unifiedBarR or 0.10, cache.unifiedBarG or 0.60, cache.unifiedBarB or 0.90
    elseif modeKey == "dark" then
        return cache.darkBarR or 0, cache.darkBarG or 0, cache.darkBarB or 0
    end
    local g = G()
    return g.unifiedBarR or 0.10, g.unifiedBarG or 0.60, g.unifiedBarB or 0.90
end
local function GroupBarMode()
    local mode = GroupRead("gfBarMode", "GLOBAL")
    if mode == nil or mode == "" then return "GLOBAL" end
    return BAR_MODE_ALIASES[mode] or mode
end
-- Bar mode -> stored colour prefix, default RGB and the shared colour an unset channel follows (Group_Config's ApplyFixedBarColor).
local HEALTH_BAR_COLOR_KEYS = {
    dark = { "gfDark", 0, 0, 0, "darkBar" }, unified = { "gfUnified", 0.10, 0.60, 0.90, "unifiedBar" },
    CUSTOM = { "healthCustom", 0.20, 0.80, 0.20 },
}
local function GroupHealthBarRGB()
    local mode = GroupBarMode()
    if mode == "GLOBAL" then return CurrentGlobalBarColor() end
    local key = HEALTH_BAR_COLOR_KEYS[mode]
    if not key then return 0.20, 0.80, 0.20 end
    local shared = key[5]
    if not shared then return GroupRGB(key[1], key[2], key[3], key[4]) end
    local cache, general = SettingsCache() or {}, G()
    local function Shared(channel, default) return cache[shared .. channel] or general[shared .. channel] or default end
    return GroupRGB(key[1], Shared("R", key[2]), Shared("G", key[3]), Shared("B", key[4]))
end
local function SetGroupHealthBarRGB(r, g, b)
    local key = HEALTH_BAR_COLOR_KEYS[GroupBarMode()]
    if key then SetGroupRGB(key[1], r, g, b, "MSUF2_GROUP_HEALTH_COLOR", "visual") end
end
-- The gates of the health bar color and of the dead / offline tint rows.
local function GroupHealthColorEditable()
    local current = GroupBarMode()
    return current == "dark" or current == "unified" or current == "CUSTOM"
end
local function GroupDeadBgOn() return GroupBool("deadBgEnabled", false) end
-- A group that follows shows the All frames background value (read: a ColorsBackgroundMode getter's name).
local function FollowsAllFrames(values, read)
    values[1].shown = function() return M.OptionText(values, M.ColorsBackgroundMode[read]()) end
    return values
end
-- The rows of the group color cards, by card; the editor's own specs bind the same rows (cardW only sizes the page's controls).
-- refreshState follows the dead / offline switch for the page's gate refresh, which the editor repaints itself.
local function GroupColorRows(ctx, cardW, refreshState)
    local function Background(mode, r, g, b)
        -- Refresh the companion control once on a mode change, never on every drag tick.
        if SetGroupBackground(mode, r, g, b) and ctx then M.RequestRefresh(ctx, "group-colors-mode") end
    end
    return {
        healerMana = {
            { "color", "healerManaText", { 1, 1, 1 }, { "Text color" }, position = { 12, -10 },
                reason = "MSUF2_GROUP_HEALER_MANA_TEXT", mode = "rebuild",
                meta = Meta("group_frame.healer_mana.text_color", nil, { settingKey = "gf_party.healerManaTextR", searchSettingKeys = {
                    "gf_party.healerManaTextR", "gf_party.healerManaTextG", "gf_party.healerManaTextB",
                    "gf_raid.healerManaTextR", "gf_raid.healerManaTextG", "gf_raid.healerManaTextB",
                    "gf_mythicraid.healerManaTextR", "gf_mythicraid.healerManaTextG", "gf_mythicraid.healerManaTextB",
                } }) },
        },
        health = {
            { "dropdown", "gfBarMode", "GLOBAL", { "Bar Color Mode", GROUP_BAR_MODES, min(360, cardW - 32) },
                position = { 12, -10 }, path = "group_frame.health.mode", get = GroupBarMode,
                    customSetReason = "Executes the existing composite command, conversion or selection-dependent policy.",
                companionWrites = Schema.GroupKeys("healthColorMode").keys,
                set = function(value)
                    value = value or "GLOBAL"
                    SetGroupValue("gfBarMode", value ~= "GLOBAL" and value or nil, "MSUF2_GROUP_HEALTH_MODE", "visual")
                    if value == "CLASS" or value == "GRADIENT" then
                        SetGroupValue("healthColorMode", value, "MSUF2_GROUP_HEALTH_MODE", "visual")
                    end
                    if M.RequestRefresh then M.RequestRefresh(ctx, "group-colors-mode") end
                end },
            { "color", "health", nil, { "Health bar color" }, position = { 12, -64 }, path = "group_frame.health.color",
                get = GroupHealthBarRGB, customSetReason = "Writes group color channels and the selected scope override together.",
                set = SetGroupHealthBarRGB },
        },
        gradient = GroupGradientRows(cardW),
        background = {
            { "dropdown", "barBgFillMode", "GLOBAL", { "Background Fill",
                FollowsAllFrames(ValueTextPairs "GLOBAL=Same as All frames|full=Full bar|missing=Missing health only", "GetFill"),
                min(360, cardW - 32) },
                position = { 12, -10 }, path = "group_frame.background.fill_mode", inheritGlobal = true },
            { "dropdown", "barBgColorMode", "GLOBAL", { "Background Color",
                FollowsAllFrames(ValueTextPairs("GLOBAL=Same as All frames|custom=Custom tint|match_health=Match health bar|"
                    .. "class=Class color|health_gradient=Health gradient"), "GetColor"),
                min(360, cardW - 32) }, position = { 12, -64 }, path = "group_frame.background.color_mode",
                get = GroupBackgroundMode, companionWrites = Schema.GroupKeys("barBgColorOverride").keys,
                set = Background },
            { "color", "bg", { 0.10, 0.10, 0.10, current = function() return GroupBackgroundRGB(nil, true) end,
                reset = ResetGroupBackground }, { "Background Color" }, position = { 12, -118 },
                companionWrites = Schema.Fields(GROUP_COLOR_DB_KEYS, { "barBgColorMode", "barBgColorOverride" }).recordPaths,
                set = function(r, g, b) Background("custom", r, g, b) end },
            { "dropdown", "healthColorMode", "CLASS", { "Health color fallback", GROUP_HEALTH_MODES, min(360, cardW - 32) },
                position = { 12, -164 }, path = "group_frame.health.fallback_mode", reason = M.Tr("Group frames use the effective bar mode."),
                get = function()
                    local mode = GroupRead("healthColorMode", "CLASS")
                    return type(mode) == "string" and string.upper(mode) or "CLASS"
                end, enabled = function() return false end },
        },
        state = {
            { "switch", "deadBgEnabled", false, { "Dead / Offline Background", 12, -10, min(320, cardW - 32) },
                path = "group_frame.state.dead_offline.enabled", reason = "MSUF2_GROUP_DEAD_BG", after = refreshState },
            { "color", "deadBg", { 0.60, 0.05, 0.05 }, { "Background color" }, position = { 12, -48 } },
            { "slider", "deadBgA", 0.90, { "", 0, 1, 0.05, max(220, cardW - 58) }, position = { 12, -86 },
                label = "Dead/offline opacity", path = "group_frame.alpha.deadBgA" },
            { "flowToggle", "deadBgOffline", true, { "Also tint offline members" }, position = { 12, -132 },
                path = "group_frame.state.dead_offline.include_offline", reason = "MSUF2_GROUP_DEAD_BG_OFFLINE" },
            { "color", "debuffStripeColor", { 0.80, 0.20, 0.20 }, { "Debuff stripe color" }, position = { 12, -166 } },
            { "slider", "debuffStripeAlpha", 0.60, { "", 0, 1, 0.05, max(220, cardW - 58) }, position = { 12, -202 },
                label = "Debuff stripe opacity", path = "group_frame.alpha.debuffStripeAlpha" },
        },
        highlights = {
            { "color", "target", { 1, 1, 1 }, { "Target Highlight Color" }, position = { 12, -10 } },
            { "color", "hlFocusColor", { 0.50, 0.50, 1.00 }, { "Focus Highlight Color" }, position = { 12, -48 } },
            { "color", "groupBorder", { 0.38, 0.68, 1.00 }, { "Group Border Color" }, position = { 12, -86 } },
            { "slider", "groupBorderA", 0.95, { "", 0, 1, 0.05, max(220, cardW - 58) }, position = { 12, -128 },
                label = "Group border opacity", path = "group_frame.alpha.groupBorderA" },
            { "color", "ciAggroColor", { 1.00, 0.55, 0.00 }, { "Corner aggro color" }, position = { 12, -174 } },
        },
    }
end
-- Published for the context-color registry sibling and the page's lazy
-- category builders.
CP.GROUP_COLOR_DB_KEYS = GROUP_COLOR_DB_KEYS
CP.RequestGroupColorApply = RequestGroupColorApply
CP.GroupNum = GroupNum
CP.GroupRGB = GroupRGB
CP.GroupGradientRGB = GroupGradientRGB
CP.SetGroupRGB = SetGroupRGB
CP.SetGroupRGBA = SetGroupRGBA
CP.GroupHealthBarRGB = GroupHealthBarRGB
CP.SetGroupHealthBarRGB = SetGroupHealthBarRGB
CP.HealerManaTextRGB = HealerManaTextRGB
CP.SetHealerManaTextRGB = SetHealerManaTextRGB
CP.ApplyHealerManaText = ApplyHealerManaText
CP.GroupRowSpec, CP.GroupColorRows = GroupRowSpec, GroupColorRows
CP.GroupHealthColorEditable, CP.GroupDeadBgOn = GroupHealthColorEditable, GroupDeadBgOn
CP.GroupPercentLabel, CP.GroupGradientPlace = PercentLabel, GroupGradientPlace
