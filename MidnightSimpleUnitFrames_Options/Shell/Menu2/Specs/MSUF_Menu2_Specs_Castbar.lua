local _, MSUF = ...
local M = MSUF.MSUF2
local Specs = M.EditorSpecs

-- The Castbar parts of a unit (Castbar, Castbar icon, Castbar text, Castbar time, Cast target text). 7.0 page:
-- Model/MSUF_Menu2_Model_UnitVisual_Castbar.lua. Every row is the Schema row that page binds, minus its card position; the
-- value lists, the size defaults and the provider state are the page's own (M.UnitPage.CastbarSpecKit).
-- tools/tests/menu_editor_spec_equiv.lua holds each row to the page's control. The page refreshes its gate group
-- after a write (RefreshCastbarEnabled); the editor does that through `dependents` (the selection re-reads its rows).
local COMPOSITE = "Executes the existing composite command, conversion or selection-dependent policy."

local function Kit() return M.UnitPage.CastbarSpecKit end
local function General() return M.UnitPage.GetGeneral() end

-- The provider state of a unit's castbar reads the live profile, so one per unit serves every row.
local states = {}
local function State(unit)
    local state = states[unit]
    if not state then
        state = Kit().NewBackendState(unit)
        states[unit] = state
    end
    return state
end
-- The castbar rows apply while the MSUF castbar is the provider.
local function MsufOn(unit) return State(unit).read() == "MSUF" end
local function ProviderMemoryKey(fields) return fields.providerMemory or (fields.backend .. "BeforeHide") end

local function ReadValue(key, default)
    local value = General()[key]
    if value == nil or value == "" then return default end
    return value
end
local function ReadNumber(key, default)
    local value = tonumber(General()[key])
    if value == nil then value = default or 0 end
    return value
end
local GENERAL_OPTS = { castbar = true, preview = true, applyAll = false }
local function SetValue(key, value, reason) M.SetGeneralValue(key, value, reason, GENERAL_OPTS) end
local function SetNumber(key, value, reason)
    value = tonumber(value)
    if value == nil then return end
    if math.abs(value - math.floor(value + 0.5)) < 0.001 then value = math.floor(value + 0.5) end
    SetValue(key, value, reason)
end

local function DetailKey(unit, suffix)
    local prefix = Kit().prefix[unit]
    return prefix and (prefix .. suffix) or suffix
end
local function WidthKey(unit)
    if unit == "boss" then return "bossCastbarWidth" end
    if unit == "arena" then return "arenaCastbarWidth" end
    return DetailKey(unit, "BarWidth")
end
local function HeightKey(unit)
    if unit == "boss" then return "bossCastbarHeight" end
    if unit == "arena" then return "arenaCastbarHeight" end
    return DetailKey(unit, "BarHeight")
end
local function WidthSourceKey(unit)
    return M.GlobalPage.Provider("MSUF_GetCastbarWidthSourceKey")(unit) or Kit().matchWidthKey[unit]
end
local function NormalizeWidthSource(value) return M.GlobalPage.Provider("MSUF_NormalizeCastbarWidthSource")(value) end
local function ReadWidthSource(unit)
    local key = WidthSourceKey(unit)
    return NormalizeWidthSource(key and General()[key]) or "manual"
end
local function DefaultSize(unit)
    local sizes = Kit().defaultSize
    return sizes[unit] or sizes.target
end

-- Spell text width: Auto fit, a manual width (Manual width) or no limit.
local function ReadSpellTextWidthMode(unit)
    local value = tostring(ReadValue(DetailKey(unit, "SpellNameTruncate"), "AUTO") or "AUTO"):upper()
    if value == "CLIP" or value == "NONE" then return value end
    return "AUTO"
end
local function DefaultSpellTextManualWidth(unit)
    local value = ReadNumber(WidthKey(unit), DefaultSize(unit).width) - 64
    return math.max(40, math.min(260, math.floor(value + 0.5)))
end

-- Whether the icon, spell text, time or cast target text is switched on (the rows of that part apply only then).
local function FeatureOn(unit, which)
    local UP = M.UnitPage
    local fields = UP.CASTBAR_FIELDS[unit]
    if which == "targetName" then return fields.targetName and UP.ReadGeneralBool(fields.targetName, false) end
    return UP.ReadGeneralBool(fields[which], true)
end
local function Gate(which)
    return function(unit) return MsufOn(unit) and not not FeatureOn(unit, which) end
end
local TextOn = Gate("text")
-- The hover reason of a row the MSUF provider switches on: the page's BindGateGroup `reason = BackendReason`, the section
-- notice wording (nil while the MSUF castbar is the provider, so a row a part switch greys says nothing, as on the page).
local function BackendReason(unit)
    return function() return (M.UnitPage.EditorCastbarNotice(unit)) end
end

-- Castbar detail rows and the Player timers use the same choices. An empty
-- selection follows the parent, including an explicit Off on that parent.
local TEXT_STYLES = {
    { key = "Outline", label = "Outline", row = "outline" },
    { key = "Rendering", label = "Rendering", row = "rendering" },
    { key = "Shadow", label = "Text shadow", kind = "toggle" },
    { key = "ShadowOpacity", label = "Shadow opacity (%)", metric = true },
    { key = "ShadowDistance", label = "Shadow distance", row = "shadowDistance", metric = true },
}
Specs.CastbarTextStyles = TEXT_STYLES
local byKey = {}
for _, def in ipairs(TEXT_STYLES) do byKey[def.key] = def end
function Specs.CastbarTextChoices(key, inherit)
    if key == "Shadow" then return nil end
    local def = byKey[key]
    if inherit == true and General().castbarTimerTextOwn ~= nil then inherit = "GLOBAL" end
    local values = inherit and M.ValueTextList(def.metric and 0 or "", inherit == "GLOBAL" and "Global" or "Use castbar font") or {}
    if def.row then
        for _, item in ipairs(M.GlobalFontsParts.Rows[def.row].values) do
            if not inherit and item.value == "NONE" then values[#values + 1] = { value = "", text = item.text }
            else values[#values + 1] = item end
        end
    else
        -- No repeated restyle of every active timer during a slider drag.
        for n = 20, 100, 5 do values[#values + 1] = { value = n / 100, text = n .. "%" } end
    end
    return values
end
function Specs.CastbarShadowChoice(value)
    if value == nil or value == "" then return "" end
    return value and "ON" or "OFF"
end
function Specs.CastbarShadowValue(choice)
    if choice == "" then return "" end
    return choice == true or choice == "ON"
end

-- Native editors and the overview use the same effective state and the
-- same compatibility prompt. Opening or dismissing it never changes a profile.
local function NeedsRendering(value, resolve)
    if value ~= true and value ~= "THICKOUTLINE" then return false end
    local flags = resolve()
    return flags:find("SLUG", 1, true) ~= nil
end
local function ChooseRendering(anchor, value, resolve, enabled, render, write)
    if not anchor or not enabled() then return end
    M.Widgets.ChooseShadowRendering(anchor, function(mode)
        if not enabled() or not NeedsRendering(value, resolve) then return end
        local label = M.Tr(value == true and "Text shadow" or "Thick Outline")
        M.RunWithHistory(label, "menu:font-rendering:" .. label, function()
            if render(mode, value) ~= false then write(value) end
        end)
    end)
end

local function ShadowRead(resolve)
    local _, shadow = resolve()
    return shadow == true
end
function Specs.BindTextChoice(decl, key, resolve, render)
    local shadow = key == "Shadow"
    if not shadow and key ~= "Outline" then return decl end
    -- Thick Outline can also change the renderer and make shadow controls available.
    decl.dependents = true
    if shadow then
        decl.kind, decl.switch, decl.row[1] = "toggle", true, "toggle"
        decl.row.get = function() return ShadowRead(resolve) end
    end
    decl.afterBind = function(control, enabled)
        local command = control._msuf2CommandAction
        local function Active() return control._msuf2CommandAction == command and enabled() end
        local function Sync()
            if shadow then control:SetChecked(command.get()) else control:SetValue(command.get()) end
        end
        local function Commit(value)
            command.set(value)
            if Active() then Sync() end
        end
        if shadow then
            local click = control:GetScript("OnClick")
            control:SetScript("OnClick", function(self, ...)
                if not NeedsRendering(true, resolve) then return click(self, ...) end
                Sync()
                ChooseRendering(self, true, resolve, Active, render, Commit)
            end)
        else
            local select = control._msuf2OnValueChanged
            control:SetOnValueChanged(function(value)
                if not NeedsRendering(value, resolve) then return select(value) end
                Sync()
                ChooseRendering(control, value, resolve, Active, render, Commit)
            end)
        end
    end
    return decl
end
function Specs.TextChoiceField(field, key, resolve, render)
    if key ~= "Shadow" and key ~= "Outline" then return field end
    local write = field.set
    if key == "Shadow" then
        field.kind, field.get, field.values = "toggle", function() return ShadowRead(resolve) end, nil
    end
    field.chooseRendering = true
    field.set = function(value, anchor)
        if not NeedsRendering(value, resolve) then return write(value) end
        ChooseRendering(anchor, value, resolve, field.enabled, render, write)
    end
    return field
end

local CAST_TEXTS = {
    { part = "Castbar text", suffix = "SpellName", label = "Spell name", gate = "text", size = 0, reason = "MSUF2_CASTBAR_SPELL_SIZE" },
    { part = "Castbar time", suffix = "Time", label = "Castbar time", gate = "time", size = 0, reason = "MSUF2_CASTBAR_TIME_SIZE" },
    { part = "Cast target text", suffix = "TargetName", label = "Target name", gate = "targetName", size = 10,
        reason = "MSUF2_CASTBAR_TARGET_NAME_SIZE" },
}
local FONT_FIELDS = { { key = "Font", label = "Font" } }
for _, def in ipairs(TEXT_STYLES) do FONT_FIELDS[#FONT_FIELDS + 1] = def end
local Layers = MSUF.FontLayers
function Specs.LinkedTextOwner(row, label, own, change)
    local function Enabled() return row.enabled == true end
    return {
        label = M.Tr(label), get = own, enabled = Enabled,
        set = function(custom)
            if not Enabled() or M.BlockCombatAction() or own() == custom then return end
            M.RunWithHistory(row.label, "menu:font:" .. row.id .. ".Own", function() change(custom) end)
        end,
    }
end

local function StyleSource(g, base, gameplay)
    if gameplay then return MSUF.GameplayText.Source(g, base) end
    if base == "castbarTimerText" and MSUF.TimerBars then return MSUF.TimerBars.TextParent(g) end
    return MSUF.Castbars.Visuals.TextStyleSource(g, base)
end
local function OwnStyle(g, base)
    if base == "castbarTimerText" and g.castbarTimerTextOwn == nil then
        -- Before the timer family existed its parent was the player clock.
        -- Show that legacy override as Custom so Global can be selected now.
        local source, prefix = MSUF.TimerBars.TextParent(g)
        return Layers.Own(source, prefix)
    end
    return Layers.Own(g, base)
end
local function ReadStyle(base, def, general, gameplay)
    local source, prefix = StyleSource(general or General(), base, gameplay)
    local value = source[prefix .. def.key]
    if def.key == "Shadow" then return Specs.CastbarShadowChoice(value) end
    if def.metric then return tonumber(value) or 0 end
    if not value or value == "GLOBAL" then return "" end
    return value
end
local function ApplyTextStyle(base)
    if base == "castbarTimerText" then
        MSUF.TimerBars.Apply()
        M.TimerBarPreview.Refresh()
        return
    end
    M.RequestGeneralDomains("MSUF2_CASTBAR_TEXT_STYLE", GENERAL_OPTS)
    if (base == "castbarText" or base == "gcdBarSpell" or base == "gcdBarTime") and M.CastbarGCDBarSupported() then
        MSUF.Castbars.Config.Refresh()
        MSUF.Castbars.GCD.ApplyDetachedFonts()
        M.GlobalPage.RefreshCastPreview()
    end
    if base == "focusKickText" or base == "castbarText" and MSUF.Client.SupportsUnit("focus") then
        M.GlobalPage.FocusKickTextChanged()
    end
end
local function BeginStyle(g, base, revive)
    local source, prefix = StyleSource(g, base)
    Layers.Begin(g, base, source, prefix, revive)
end
local function WriteStyle(key, value, def, defer)
    if M.BlockCombatAction() then return end
    local g, base = General(), key:sub(1, -#def.key - 1)
    if def.key == "Shadow" then value = Specs.CastbarShadowValue(value) end
    if value == "" or value == 0 then
        value = (def.key == "Font" or def.key == "Outline") and "GLOBAL" or nil
    end
    local relink = def.key == "Font" and value == "GLOBAL" and base ~= "castbarText" and base ~= "castbarTimerText"
    if relink and not Layers.Own(g, base) then return end
    return M.RunWithHistory(key, "general:" .. key, function()
        if relink then
            g[base .. "Own"] = false
        else
            BeginStyle(g, base)
            g[key] = value
        end
        if not defer then ApplyTextStyle(base) end
    end, "general")
end
local function TextEnabled(unit, text)
    return M.UnitPage.FrameEnabled(unit) and MsufOn(unit) and not not FeatureOn(unit, text.gate)
end
local function GlobalFontValues() return M.GlobalPage.FontValues(true) end
-- The first font choice returns the complete style to its parent, just like
-- the owner switch. Preserve the dormant local style for a later Custom.
function Specs.LinkedFontValues(label, source, prefix)
    local items = GlobalFontValues()
    local key = source and source[prefix .. "Font"]
    items[1].text, items[1].translate = M.Tr(label), false
    if key and key ~= "" and key ~= "GLOBAL" then items[1].fontPath = MSUF.MSUF_GetFontPathForKey(key) end
    return items
end
local function FontValues()
    return Specs.LinkedFontValues("Castbar text", StyleSource(General(), "castbarText"))
end
-- Slug temporarily reduces a thick outline. Show the effective choice while
-- retaining the original value for the next rendering change.
local function OutlineField(get, slug, inherit)
    return function()
        local value = get()
        if value == "THICKOUTLINE" and slug() then return "OUTLINE" end
        return value
    end, function() return Specs.CastbarTextChoices("Outline", inherit) end
end
Specs.CastbarOutlineField = OutlineField
local function StyleRow(env)
    local setting, unit = env.setting, env.unit
    local def, text = setting.castField, setting.castText
    local key = DetailKey(unit, text.suffix .. def.key)
    local function Resolve() return MSUF.Castbars.Visuals.ResolveTextStyle(General(), unit, text.suffix) end
    local base = DetailKey(unit, text.suffix)
    local get, values = function() return ReadStyle(base, def) end
    if def.key == "Outline" then
        get, values = OutlineField(get, function()
            local flags = Resolve()
            return flags:find("SLUG", 1, true)
        end, "GLOBAL")
    else values = def.key == "Font" and FontValues or Specs.CastbarTextChoices(def.key, "GLOBAL") end
    local function Enabled()
        if not TextEnabled(unit, text) then return false end
        if not def.metric then return true end
        local _, shadow = Resolve()
        return shadow
    end
    local decl = { kind = "dropdown", values = values, enabled = Enabled, reason = BackendReason(unit),
        dependents = def.key == "Rendering" or def.key == "Shadow",
        row = { "dropdown", key, def.metric and 0 or "", { def.label, values, env.width }, scope = unit,
            meta = M.UnitPage.SettingMeta(env.ctx, setting.stylePath, "general", key),
            get = get,
            write = { call = WriteStyle, keyOnly = true, args = { def } } } }
    if def.key == "Font" then decl.row.meta.reapplySelection, decl.dependents = true, true end
    return Specs.BindTextChoice(decl, def.key, Resolve, function(mode)
        WriteStyle(DetailKey(unit, text.suffix .. "Rendering"), mode, byKey.Rendering, true)
    end)
end
local textByPart = {}
for _, text in ipairs(CAST_TEXTS) do
    textByPart[text.part] = text
    text.path = "castbar." .. text.suffix:lower() .. "."
    for _, def in ipairs(FONT_FIELDS) do Specs.AddRow("unit." .. text.path .. def.key:lower(), StyleRow) end
end
function Specs.AddCastbarTextRows(part, scope)
    local text = textByPart[part.key]
    if not text then return end
    local page = "uf_" .. scope
    for _, def in ipairs(FONT_FIELDS) do
        local path = text.path .. def.key:lower()
        local id = "menu2." .. page .. ".unit." .. path
        part.settings[#part.settings + 1] = { key = id, control = id, page = page, section = "castbar", group = "text",
            savedKey = "general." .. DetailKey(scope, text.suffix .. def.key), kind = def.kind or "dropdown", label = def.label,
            stylePath = path, castText = text, castField = def }
    end
end

-- Text outside a unit castbar uses the same style controls. Keep the
-- existing size and color owners, including the two combat-state colors.
local HUD = {
    gcdBarSpell = { path = "gcd.spell", label = "Spell name", gate = "showGCDBarSpell", example = "GCD" },
    gcdBarTime = { path = "gcd.time", label = "Castbar time", gate = "showGCDBarTime", example = "0.8" },
    focusKickText = { path = "focus.kick.style", label = "Focus interrupt tracker", gate = "enableFocusKickIcon",
        size = "focusKickTextSize", min = 8, max = 24, example = "1.5", focus = true },
    combatTimer = { label = "Combat Timer", gate = "enableCombatTimer", size = "combatFontSize",
        colors = { "gameplay.timer" }, example = "1:23" },
    combatState = { label = "Combat Enter/Leave", gate = "enableCombatStateText", size = "combatStateFontSize",
        colors = { "gameplay.enter", "gameplay.leave" }, example = "+Combat" },
}
local EMPTY = {}
local SIZE, COLOR = { key = "FontSize", label = "Font size" }, { key = "Color", label = "Text color" }
local function HUDSource(role)
    if role.colors then return M.EnsureDB().gameplay or EMPTY end
    return General()
end
local function HUDEnabled(role, g)
    if role.focus then return g.enableFocusKickIcon == true and M.UnitPage.FrameEnabled("focus") end
    if role.colors then return g[role.gate] == true end
    return g.showGCDBar == true and g.gcdBarDetached == true and g[role.gate] ~= false
end
local function HUDStyle(role, g)
    local default
    if not role.colors then default = role.focus == true end
    return MSUF.MSUF_ResolveHUDTextStyle(g, role.base, General(), default)
end
local function HUDSize(role, g, effective)
    local size = tonumber(g[role.size])
    if role.colors then return size or 24 end
    if role.focus then return size or ((tonumber(g.focusKickIconHeight) or 40) >= 48 and 14 or 12) end
    if not effective then return size or 0 end
    if size and size > 0 then return math.max(6, math.min(48, size)) end
    return math.min(12, math.max(8, (tonumber(g.gcdBarHeight) or 12) - 2))
end
local function HUDColor(role, g)
    if role.base == "combatState" then return MSUF.MSUF_GetCombatStateColors(g) end
    local r, green, b = 1, 1, 1
    if role.focus then r, green, b = MSUF.MSUF_GetConfiguredFontColor(g) end
    return MSUF.MSUF_NormalizeRGB(g[role.base .. "Color"], r, green, b)
end
local function HUDWrite(key, value, role, def, apply)
    if not role.colors and def ~= SIZE and def ~= COLOR then
        local saved = def.key == "Shadow" and Specs.CastbarShadowChoice(General()[key]) or General()[key]
        if def.key == "Shadow" and type(value) == "boolean" then value = Specs.CastbarShadowChoice(value) end
        if def.key ~= "Font" and saved == value and Layers.Own(General(), role.base) then return end
        return WriteStyle(key, value, def)
    end
    if def.key == "Shadow" then value = Specs.CastbarShadowValue(value) end
    if value == "" or value == 0 then value = nil end
    if role.colors then
        return Specs.WriteGameplayText(role.base, key, value, apply or M.ApplyGameplay)
    end
    if not M.SetGeneralValue(key, value, "MSUF2_CASTBAR_TEXT_STYLE", GENERAL_OPTS) then return end
    if role.focus then M.GlobalPage.FocusKickTextChanged()
    else
        MSUF.Castbars.Config.Refresh()
        MSUF.Castbars.GCD.ApplyDetachedFonts()
        M.GlobalPage.RefreshCastPreview()
    end
end
-- Both writes run inside ChooseRendering's history action. Stage the renderer
-- when the following style write will paint it. If Slug only masked an already
-- saved choice, the renderer itself must do the single refresh.
local function HUDRendering(role, mode, choice, apply)
    local key = role.base .. "Rendering"
    if not role.colors then
        local source, base = StyleSource(General(), role.base)
        local field = base .. (choice == true and "Shadow" or "Outline")
        if source[field] ~= choice then
            WriteStyle(key, mode, byKey.Rendering, true)
            return
        end
    end
    HUDWrite(key, mode, role, byKey.Rendering, apply)
end
local function HUDColorTarget(role)
    local key = role.base .. "Color"
    local function Write(v) HUDWrite(key, v, role, COLOR) end
    return { label = M.Tr(COLOR.label), get = function() return HUDColor(role, General()) end,
        set = function(r, g, b) Write({ r, g, b }) end,
        captureState = function() return General()[key] end, restoreState = Write }
end
for base, role in pairs(HUD) do
    role.base, role.size = base, role.size or (base .. "FontSize")
    role.fields = {}
    for _, def in ipairs(FONT_FIELDS) do role.fields[#role.fields + 1] = def end
    if not role.focus and not role.colors then role.fields[#role.fields + 1] = SIZE end
    if not role.colors then role.fields[#role.fields + 1] = COLOR end
end
Specs.HUDTexts = HUD
local function CombatStateFonts()
    return Specs.LinkedFontValues("Combat Timer", MSUF.GameplayText.Source(HUDSource(HUD.combatTimer), "combatTimer"))
end
local function CombatTimerFonts()
    return Specs.LinkedFontValues("Global Font")
end
local function HUDFontValues(role)
    if role.base == "combatState" then return CombatStateFonts end
    return role.colors and CombatTimerFonts or FontValues
end
function Specs.HUDTextDeclaration(role, def, width, apply)
    local key, kind = role.base .. def.key, def == SIZE and "slider" or def == COLOR and "color" or "dropdown"
    local function Enabled()
        local g = HUDSource(role)
        if not HUDEnabled(role, g) then return false end
        if not def.metric then return true end
        local _, shadow = HUDStyle(role, g)
        return shadow
    end
    local row = { kind, key, def.metric and 0 or "", { def.label },
        write = { call = HUDWrite, keyOnly = true, args = { role, def, apply } } }
    local decl = { kind = kind, row = row, enabled = Enabled, dependents = def.key == "Rendering" or def.key == "Shadow" }
    if def == COLOR then
        row[3], row.get = nil, function() return HUDColor(role, General()) end
        row.write.convert = function(r, g, b) return { r, g, b } end
        decl.state = function() return HUDColorTarget(role) end
    elseif def == SIZE then
        row[3], row[4] = 0, { def.label, 0, 48, 1, width }
        row.get = function() return HUDSize(role, General()) end
        row.write.round = true
        row.tip = Specs.Tip(def.label, "0 = " .. M.Tr("Auto"), M.GlobalPage.CAST_TIP)
    else
        row.get = function() return ReadStyle(role.base, def, HUDSource(role), role.colors) end
        if def.key == "Outline" then
            row.get, decl.values = OutlineField(row.get, function()
                local flags = HUDStyle(role, HUDSource(role))
                return flags:find("SLUG", 1, true)
            end, "GLOBAL")
        elseif def.key == "Font" then decl.values, decl.dependents = HUDFontValues(role), true
        else decl.values = Specs.CastbarTextChoices(def.key, "GLOBAL") end
        row[4][2], row[4][3] = decl.values, width
    end
    return Specs.BindTextChoice(decl, def.key, function() return HUDStyle(role, HUDSource(role)) end,
        function(mode, choice) HUDRendering(role, mode, choice, apply) end)
end

-- Global Font binds the same rows outside a unit editor. Keep the scope on
-- the row, so switching the unit editor never retargets an open color picker.
local CastText = {}
CastText.__index = CastText
local function CastStyle(row)
    local g = General()
    if row.family then
        if row.base == "castbarTimerText" and g.castbarTimerTextOwn == nil then
            return MSUF.Castbars.Visuals.ResolveTextStyle(g, "player", "Time")
        end
        return MSUF.Castbars.Visuals.ResolveTextStyle(g, nil, "", row.base)
    end
    return MSUF.Castbars.Visuals.ResolveTextStyle(g, row.unit, row.text.suffix)
end
function CastText:sample()
    if self.hud then
        local g = HUDSource(self.hud)
        self.flags, self.shadow, self.shadowAlpha, self.distance = HUDStyle(self.hud, g)
        self.r, self.g, self.b = HUDColor(self.hud, g)
        self.alpha = self.hud.colors and math.max(0.7, math.min(1, tonumber(General().fontTextAlpha) or 1)) or 1
        return
    end
    self.flags, self.shadow, self.shadowAlpha, self.distance, self.r, self.g, self.b, self.alpha =
        CastStyle(self)
end
function CastText:savedValue()
    local g = self.hud and HUDSource(self.hud) or General()
    return g[self.base .. "Font"] or ""
end
function CastText:read(global)
    local role, text, base = self.hud, self.text, self.base
    local g = role and HUDSource(role) or General()
    if role and role.colors then self.linked = not MSUF.GameplayText.Own(g, base)
    else self.linked = not OwnStyle(g, base) end
    self.value = ReadStyle(base, FONT_FIELDS[1], g, role and role.colors)
    self.ownFace = not self.linked and self.value ~= ""
    self.face = self.value ~= "" and self.value or global
    self.source = M.Tr(self.linked and self.parentLabel or self.ownFace and "Custom font" or "Global Font")
    if self.family then
        self.enabled, self.size, self.ownStyle, self.ownColors = true, 14, false, false
    elseif role then
        self.enabled = HUDEnabled(role, g)
        self.size = HUDSize(role, g, true)
        self.ownStyle = role.colors and self.size ~= 24 or not role.colors and (tonumber(g[role.size]) or 0) > 0
        self.ownColors = g[base .. "Color"] ~= nil
        if role.colors then
            local r, green, b, lr, lg, lb = HUDColor(role, g)
            self.ownColors = r ~= 1 or green ~= 1 or b ~= 1 or lr ~= nil and (lr ~= 0.7 or lg ~= 0.7 or lb ~= 0.7)
        end
    else
        local visuals = MSUF.Castbars.Visuals
        self.enabled = TextEnabled(self.unit, text)
        self.size = tonumber(g[base .. "FontSize"]) or text.size
        self.ownStyle = self.size ~= text.size
        if self.size == 0 then
            self.size = (text.suffix == "Time" and visuals.ResolveTimeTextFontSize or visuals.ResolveSpellTextFontSize)(g, self.prefix)
        end
        self.ownColors = g[base .. "ColorR"] ~= nil and g[base .. "ColorG"] ~= nil and g[base .. "ColorB"] ~= nil
    end
    self.reason = not self.enabled and M.Tr("Unavailable with the current settings.") or nil
    if not self.linked then
        for _, def in ipairs(TEXT_STYLES) do
            if ReadStyle(base, def, g, role and role.colors) ~= (def.metric and 0 or "") then self.ownStyle = true break end
        end
    end
    self.hasColors = not self.family and self.enabled
    self.custom = not self.linked or self.ownStyle or self.ownColors
end
function CastText:values()
    if self.family then return GlobalFontValues() end
    if self.hud then return HUDFontValues(self.hud)() end
    return FontValues()
end
local function WriteField(row, def, value)
    if not row.enabled or M.BlockCombatAction() then return end
    M.RunWithHistory(row.label, "menu:font:" .. row.id .. "." .. def.key, function()
        if row.hud then HUDWrite(def == SIZE and row.hud.size or row.base .. def.key, value, row.hud, def)
        elseif def == SIZE then SetNumber(row.base .. def.key, value, row.text.reason)
        else WriteStyle(row.base .. def.key, value, def) end
    end)
end
function CastText:set(value) WriteField(self, FONT_FIELDS[1], value) end
function CastText:colors()
    if self.family then return {} end
    if self.hud then
        if self.hud.colors then return M.ResolveContextColorReferences(self.hud.colors, {}) end
        return { HUDColorTarget(self.hud) }
    end
    local suffix = self.text.suffix
    local color = M.ColorsPage.CastDetailState(self.unit, suffix)
    local invoke = M.UnitEditorRows.ScopedInvoker("editorCastDetailUnit", self.unit)
    color.label = M.Tr("Text color")
    color.get = function() return invoke(M.AdvancedColorsParts.CastDetailRGB, suffix) end
    color.set = function(r, g, b) invoke(M.AdvancedColorsParts.SetCastDetailRGB, suffix, r, g, b) end
    return { color }
end
function CastText:fields()
    self:sample()
    local role = self.hud
    local function Resolve()
        if role then return HUDStyle(role, HUDSource(role)) end
        return CastStyle(self)
    end
    local function Render(mode, choice)
        if role then HUDRendering(role, mode, choice)
        else WriteStyle(self.base .. "Rendering", mode, byKey.Rendering, true) end
    end
    local min, max = 0, 48
    if role then min, max = role.min or (role.colors and 10 or 0), role.max or (role.colors and 64 or 48)
    elseif self.text and self.text.size ~= 0 then min = 6 end
    local fields = {}
    if role and role.colors then
        fields.owner = Specs.GameplayTextOwner(self)
    else
        fields.owner = Specs.LinkedTextOwner(self, self.parentLabel, function() return OwnStyle(General(), self.base) end,
            function(custom)
                local g = General()
                if custom or self.base == "castbarTimerText" and g.castbarTimerTextOwn == nil then
                    BeginStyle(g, self.base, custom)
                end
                if not custom then g[self.base .. "Own"] = false end
                ApplyTextStyle(self.base)
            end)
    end
    if not self.family then fields[1] = {
        id = SIZE.key, kind = "slider", label = M.Tr(SIZE.label), min = min, max = max, step = 1,
        get = function()
            if role then return HUDSize(role, HUDSource(role)) end
            return ReadNumber(self.base .. SIZE.key, self.text.size)
        end,
        set = function(v) WriteField(self, SIZE, v) end, enabled = function() return self.enabled end,
    } end
    for _, def in ipairs(TEXT_STYLES) do
        if not def.metric or self.shadow then
            fields[#fields + 1] = Specs.TextChoiceField({
                id = def.key, kind = "dropdown", label = M.Tr(def.label), values = Specs.CastbarTextChoices(def.key, "GLOBAL"),
                enabled = function()
                    if not self.enabled then return false end
                    if role then
                        if not HUDEnabled(role, HUDSource(role)) then return false end
                    elseif not self.family and not TextEnabled(self.unit, self.text) then return false end
                    if not def.metric then return true end
                    local _, shadow = Resolve()
                    return shadow
                end,
                get = function()
                    local value = ReadStyle(self.base, def, role and HUDSource(role), role and role.colors)
                    return value == "THICKOUTLINE" and NeedsRendering(value, Resolve) and "OUTLINE" or value
                end, set = function(v) WriteField(self, def, v) end,
            }, def.key, Resolve, Render)
        end
    end
    return fields
end
function Specs.AddCastTextFamily(rows, id, label, group, base, example)
    rows[#rows + 1] = setmetatable({ id = id, family = true, group = M.Tr(group), label = M.Tr(label),
        parentLabel = "Global Font", base = base, example = example }, CastText)
end
function Specs.CollectCastbarFonts(rows)
    Specs.AddCastTextFamily(rows, "castbar.shared", "Castbar text", "Castbars", "castbarText", M.Tr("Spell name"))
    for _, unit in ipairs({ "player", "target", "focus", "boss", "arena" }) do
        if MSUF.Client.SupportsUnit(unit) then
            local label = M.Tr(unit:sub(1, 1):upper() .. unit:sub(2))
            local prefix = Kit().prefix[unit]
            for _, text in ipairs(CAST_TEXTS) do
                rows[#rows + 1] = setmetatable({ id = "castbar." .. unit .. "." .. text.suffix, group = M.Tr("Castbars"),
                    label = label .. " · " .. M.Tr(text.label), text = text, unit = unit, prefix = prefix, base = prefix .. text.suffix,
                    parentId = "castbar.shared", parentLabel = "Castbar text",
                    example = text.suffix == "Time" and "1.5 / 2.0" or M.Tr(text.label) }, CastText)
            end
        end
    end
    for _, base in ipairs({ "gcdBarSpell", "gcdBarTime", "focusKickText", "combatTimer", "combatState" }) do
        local role = HUD[base]
        if role.colors or role.focus and MSUF.Client.SupportsUnit("focus") or not role.focus and M.CastbarGCDBarSupported() then
            local label = M.Tr(role.label)
            if not role.focus and not role.colors then label = M.Tr("Player GCD bar") .. " · " .. label end
            rows[#rows + 1] = setmetatable({ id = (role.colors and "gameplay." or "castbar.") .. base,
                group = M.Tr(role.colors and "Gameplay" or "Castbars"), label = label,
                parentId = not role.colors and "castbar.shared" or base == "combatState" and "gameplay.combatTimer" or nil,
                parentLabel = base == "combatTimer" and "Global Font" or role.colors and "Combat Timer" or "Castbar text",
                base = base, hud = role, example = role.example }, CastText)
        end
    end
end

-- General: Show interrupt, Show interrupter name, the provider, the size rows.
local function ToggleRow(path, id, key, default, label, reason, enabled)
    Specs.AddRow("unit.castbar." .. path, function(env)
        local unit, UP = env.unit, M.UnitPage
        return { kind = "toggle", enabled = enabled, reason = enabled and BackendReason(unit) or nil, row = { "toggle", id, default, { label },
            get = function() return UP.ReadBool(unit, key, default) end,
            write = { call = UP.SetBool, args = { reason, { castbar = true, preview = true } } }, --[[schema setter: UnitFrameVisuals.19, UnitFrameVisuals.20]]
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar." .. path, unit, key) } }
    end)
end
ToggleRow("show_interrupt", "interrupt", "showInterrupt", true, "Show interrupt", "MSUF2_CASTBAR_INTERRUPT", MsufOn)
-- Show interrupter name is the one general row the castbar provider does not lock.
ToggleRow("show_interrupt_source", "interruptSource", "showInterruptSource", false, "Show interrupter name", "MSUF2_CASTBAR_INTERRUPT_SOURCE")

Specs.AddRow("unit.castbar.provider", function(env)
    local unit, UP, values = env.unit, M.UnitPage, Kit().values.backend
    local fields = UP.CASTBAR_FIELDS[unit]
    local memory = ProviderMemoryKey(fields)
    local state = State(unit)
    -- The provider stays reachable with the frame turned off: it is what hands the castbar to Blizzard.
    return { kind = "dropdown", alwaysOn = true, outsideFrame = true, dependents = true, values = values,
        row = { "dropdown", "provider", "MSUF", { "Castbar provider", values, env.width },
            get = state.readProvider,
            companionWrites = { "general." .. fields.enable, "general." .. memory },
            customSetReason = "Coordinates the selected castbar provider, enabled state and dependent backend settings.",
            set = state.setProvider, scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.provider", "general", fields.backend) } }
end)

Specs.AddRow("unit.castbar.width_mode", function(env)
    local unit, UP = env.unit, M.UnitPage
    local function Read() return ReadWidthSource(unit) end
    local values = M.WidthModeValues(Kit().values.widthSource, Read)
    return { kind = "dropdown", enabled = MsufOn, reason = BackendReason(unit), dependents = true, values = values,
        row = { "dropdown", "widthMode", "manual", { "Width mode", values, env.width },
            get = Read,
            customSetReason = COMPOSITE,
            write = { call = SetValue, keyOnly = true, convert = NormalizeWidthSource,
                accept = function() return WidthSourceKey(unit) ~= nil end, args = { "MSUF2_CASTBAR_WIDTH_MODE" } }, --[[schema setter: H4.UnitFrameVisuals.21]]
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.width_mode", "general", WidthSourceKey(unit)) } }
end)

-- Use Edit Mode's offset conversion when changing the reference frame.
-- Like its popup, reattaching also releases the Utility viewer.
local AnchorToUnit = MSUF.Require("MSUF_EM_SetCastbarAnchoredToUnit", "Shell/Menu2/Specs/MSUF_Menu2_Specs_Castbar.lua")
Specs.AddRow("unit.castbar.detached", function(env)
    local unit = env.unit
    return { kind = "toggle", enabled = MsufOn, reason = BackendReason(unit), dependents = true,
        row = { "toggle", "detached", false, { "Detach castbar from unit frame" }, scope = unit,
            get = function()
                local g = General()
                return g.castbarPlayerDetached == true or MSUF.Client.Family == "Mainline" and g.castbarPlayerAnchorToUtility == true
            end,
            set = function(value) AnchorToUnit(unit, not value) end,
            companionWrites = { "general.castbarPlayerAnchorToUtility", "general.castbarPlayerOffsetX", "general.castbarPlayerOffsetY" },
            customSetReason = "Keep the castbar's screen position when switching anchors.",
            meta = M.UnitPage.SettingMeta(env.ctx, "castbar.detached", "general", "castbarPlayerDetached") } }
end)

-- Below the utility cooldown viewer (Mainline player): switching it on resets the castbar offset.
Specs.AddRow("unit.castbar.utility_anchor", function(env)
    local unit, UP = env.unit, M.UnitPage
    local key = "castbarPlayerAnchorToUtility"
    local label = M.Format("%s - %s", M.Tr("Below"), M.Tr("Utility cooldown viewer"))
    return { kind = "toggle", enabled = MsufOn, reason = BackendReason(unit), dependents = true, row = { "toggle", "utilityAnchor", false, { label },
        get = function() return UP.ReadGeneralBool(key, false) end,
        companionWrites = { "general.castbarPlayerOffsetX", "general.castbarPlayerOffsetY" },
        write = { call = SetValue, keyOnly = true, args = { "MSUF2_CASTBAR_UTILITY_ANCHOR" },
            before = function(value)
                local g = General()
                if not value and g[key] == true then
                    local _, hasXProjection = M.ControlSchema.OriginalValue(g, "castbarPlayerOffsetX")
                    local _, hasYProjection = M.ControlSchema.OriginalValue(g, "castbarPlayerOffsetY")
                    if hasXProjection then
                        M.ControlSchema.Companion(g, "castbarPlayerOffsetX", value, 0)
                    end
                    if hasYProjection then
                        M.ControlSchema.Companion(g, "castbarPlayerOffsetY", value, 0)
                    end
                    if not (hasXProjection or hasYProjection) then
                        local playerBar = MSUF.Castbars.Frames.Get("player")
                        if not playerBar then
                            local defaultX, defaultY = MSUF.Require("MSUF_GetCastbarDefaultOffsets",
                                "Shell/Menu2/Specs/MSUF_Menu2_Specs_Castbar.lua")(unit)
                            g.castbarPlayerOffsetX, g.castbarPlayerOffsetY = defaultX, defaultY
                        else
                            AnchorToUnit(unit, true)
                        end
                    end
                elseif value == true and g[key] ~= true then
                    M.ControlSchema.Companion(g, "castbarPlayerOffsetX", value, 0)
                    M.ControlSchema.Companion(g, "castbarPlayerOffsetY", value, 0)
                end
            end,
            convert = function(value) return value == true or nil end },
        scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.utility_anchor", "general", key) } }
end)

-- A numeric general row of the castbar (size and layer rows): the saved number, or the default.
local function SliderRow(path, id, label, low, high, reason, keyOf, defaultOf, enabled, value)
    Specs.AddRow("unit.castbar." .. path, function(env)
        local unit, UP = env.unit, M.UnitPage
        local key, default = keyOf(unit), defaultOf(unit)
        return { kind = "slider", enabled = enabled, value = value, reason = BackendReason(unit),
            row = { "slider", id, default, { label, low, high, 1, env.width },
            get = function() return ReadNumber(key, default) end,
            write = { call = SetNumber, keyOnly = true, args = { reason } }, --[[schema setter: UnitFrameVisuals.22, UnitFrameVisuals.27, UnitFrameVisuals.28]]
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar." .. path, "general", key), roundStep = true } }
    end)
end
SliderRow("manual_width", "manualWidth", "Manual width", 40, 900, "MSUF2_CASTBAR_WIDTH", WidthKey,
    function(unit) return DefaultSize(unit).width end,
    function(unit) return MsufOn(unit) and ReadWidthSource(unit) == "manual" end, { "Width mode", "Manual width" })
SliderRow("height", "height", "Height", 6, 80, "MSUF2_CASTBAR_HEIGHT", HeightKey,
    function(unit) return DefaultSize(unit).height end, MsufOn)
SliderRow("frame_layer", "castbarLayer", "Layer (1-30)", 1, 30, "MSUF2_CASTBAR_LAYER",
    function(unit) return DetailKey(unit, "FrameLevelOffset") end, function() return 6 end, MsufOn)

-- The Enable switch of the icon, spell text, time and cast target text: the saved bool of the unit's field. These
-- are the list switches of their parts too (presence below), so the Schema row is built apart from the row spec.
local FEATURES = {
    { path = "feature.msuf2_castbar_icon", field = "icon", default = true, reason = "MSUF2_CASTBAR_ICON", presence = "icon" },
    { path = "feature.msuf2_castbar_text", field = "text", default = true, reason = "MSUF2_CASTBAR_TEXT", presence = "spell" },
    { path = "feature.msuf2_castbar_time", field = "time", default = true, reason = "MSUF2_CASTBAR_TIME", presence = "time" },
    { path = "show_target_name", id = "targetNameToggle", field = "targetName", default = false, reason = "MSUF2_CASTBAR_TARGET_NAME",
        presence = "spell" },
}
local function FeatureSchema(ctx, unit, feature)
    local UP = M.UnitPage
    local key = UP.CASTBAR_FIELDS[unit][feature.field]
    local default = feature.default
    return { "switch", feature.id or key, default, { "Enable" },
        get = function() return UP.ReadGeneralBool(key, default) end,
        write = { call = UP.SetGeneralBool, keyOnly = true, args = { feature.reason, { castbar = true, preview = true } } },
        --[[schema setter: UnitFrameVisuals.23, UnitFrameVisuals.25]]
        scope = unit, meta = UP.SettingMeta(ctx, "castbar." .. feature.path, "general", key) }
end
for _, feature in ipairs(FEATURES) do
    Specs.AddRow("unit.castbar." .. feature.path, function(env)
        return { kind = "toggle", switch = true, dependents = true, enabled = MsufOn, reason = BackendReason(env.unit),
            row = FeatureSchema(env.ctx, env.unit, feature) }
    end)
end

-- The detail rows of the icon, spell text, cast target text and time: one general key per row, saved as a value
-- (dropdown) or a number (slider), gated by the feature switch of their part. def: reason, suffix (or field, a name in
-- the unit's castbar fields), kind, default, label, values (a name in the kit's value lists) or slider = { low, high,
-- step }, gate (the feature), before (a slider's hook ahead of the write), after (a dropdown's hook after it),
-- companion (the key suffix the row also writes), dependents, tip (what 0 means on a size).
local DETAILS = {
    { reason = "MSUF2_CASTBAR_GLOW_MODE", suffix = "GlowMode", kind = "dropdown", default = "GLOBAL", label = "Castbar glow",
        values = "glowMode" },
    { reason = "MSUF2_CASTBAR_ICON_POSITION", suffix = "IconPosition", kind = "dropdown", default = "LEFT", label = "Position",
        values = "iconPosition", gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_SIZE", suffix = "IconSize", kind = "slider", default = 0, label = "Size", slider = { 0, 128, 1 }, gate = "icon",
        tip = Specs.Tip("Icon size", "0 = same as the castbar height.") },
    { reason = "MSUF2_CASTBAR_ICON_ZOOM", suffix = "IconZoom", kind = "slider", default = 100, label = "Icon zoom (%)", slider = { 100, 200, 1 },
        gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_SPACING", suffix = "IconSpacing", kind = "slider", default = 1, label = "Spacing", slider = { 0, 40, 1 }, gate = "icon" },
    { reason = "MSUF2_CASTBAR_ICON_BORDER_THICKNESS", suffix = "IconBorderThickness", kind = "slider", default = 0, label = "Border thickness",
        slider = { 0, 8, 1 }, gate = "icon", companion = "IconBorderStyle",
        -- A visible border cannot stay on style None: the first non-zero thickness upgrades it to Dark (once, never per tick).
        before = function(env, unit)
            local styleKey = DetailKey(unit, "IconBorderStyle")
            return function(value)
                if tonumber(value) and tonumber(value) > 0 and tostring(ReadValue(styleKey, "DARK")):upper() == "NONE" then
                    General()[styleKey] = "DARK"
                    M.RequestRefresh(env.ctx, "castbar-icon-border-style-upgrade")
                end
            end
        end },
    { reason = "MSUF2_CASTBAR_ICON_BORDER_STYLE", suffix = "IconBorderStyle", kind = "dropdown", default = "DARK", label = "Border style",
        values = "iconBorderStyle", gate = "icon", dependents = true,
        after = function(env) return function() M.RequestRefresh(env.ctx, "castbar-icon-border-style") end end },
    { reason = "MSUF2_CASTBAR_ICON_LAYER", suffix = "IconFrameLevelOffset", kind = "slider", default = 0, label = "Layer (1-30)",
        slider = { 0, 30, 1 }, gate = "icon" },
    { reason = "MSUF2_CASTBAR_SPELL_POSITION", suffix = "SpellNamePosition", kind = "dropdown", default = "LEFT", label = "Position preset",
        values = "textPosition", gate = "text" },
    { reason = "MSUF2_CASTBAR_SPELL_SIZE", suffix = "SpellNameFontSize", kind = "slider", default = 0, label = "Size", slider = { 0, 48, 1 }, gate = "text",
        tip = Specs.Tip("Spell text size", "0 = default size.") },
    { reason = "MSUF2_CASTBAR_TARGET_NAME_POSITION", suffix = "TargetNamePosition", kind = "dropdown", default = "BELOW", label = "Position preset",
        values = "textPosition", gate = "targetName" },
    { reason = "MSUF2_CASTBAR_TARGET_NAME_SIZE", suffix = "TargetNameFontSize", kind = "slider", default = 10, label = "Size", slider = { 6, 48, 1 },
        gate = "targetName" },
    { reason = "MSUF2_CASTBAR_TARGET_NAME_ALIGN", suffix = "TargetNameAlign", kind = "dropdown", default = "RIGHT", label = "Alignment",
        values = "textAlign", gate = "targetName" },
    { reason = "MSUF2_CASTBAR_TIME_FORMAT", field = "timeFormat", kind = "dropdown", default = "CURRENT", label = "Format",
        values = "timeFormat", gate = "time" },
    { reason = "MSUF2_CASTBAR_TIME_POSITION", suffix = "TimePosition", kind = "dropdown", default = "RIGHT", label = "Position preset",
        values = "textPosition", gate = "time" },
    { reason = "MSUF2_CASTBAR_TIME_SIZE", suffix = "TimeFontSize", kind = "slider", default = 0, label = "Size", slider = { 0, 48, 1 }, gate = "time",
        tip = Specs.Tip("Time text size", "0 = same as the spell text size.") },
}
local function AutoSize(value)
    if value == 0 then return M.Tr("Auto") .. " (0)" end
end
local function BindAutoSize(control)
    control:SetValueBoxWidth(M.Theme.MeasureTabWidth(AutoSize(0), control.editBox:GetWidth()))
    control:SetValueFormatter(AutoSize)
end
for _, def in ipairs(DETAILS) do
    local gate = def.gate and Gate(def.gate) or MsufOn
    local slider = def.slider ~= nil
    local autoSize = def.suffix == "IconSize" or def.suffix == "SpellNameFontSize" or def.suffix == "TimeFontSize"
    Specs.AddRow(("unit.castbar.detail." .. def.reason):lower(), function(env)
        local unit, UP = env.unit, M.UnitPage
        local key = def.suffix and DetailKey(unit, def.suffix) or UP.CASTBAR_FIELDS[unit][def.field]
        local values = def.values and Kit().values[def.values]
        local row = { def.kind, key, def.default,
            slider and { def.label, def.slider[1], def.slider[2], def.slider[3], env.width } or { def.label, values, env.width },
            reason = def.reason, scope = unit, roundStep = slider, tip = def.tip,
            meta = UP.SettingMeta(env.ctx, "castbar.detail." .. def.reason, "general", key) }
        row.get = function()
            if slider then return ReadNumber(key, def.default) end
            return ReadValue(key, def.default)
        end
        if def.before then
            row.customSetReason = "Adjusts coupled text-width or truncation settings before the numeric write."
            row.write = { call = SetNumber, keyOnly = true, args = { def.reason }, before = def.before(env, unit) } --[[schema setter: H4.UnitFrameVisuals.15]]
        else
            row.write = { call = slider and SetNumber or SetValue, keyOnly = true, args = { def.reason },
                after = def.after and def.after(env) or nil, fallback = not slider and def.default or nil } --[[schema setter: UnitFrameVisuals.DetailRows]]
        end
        if def.companion then row.companionWrites = { "general." .. DetailKey(unit, def.companion) } end
        return { kind = def.kind, row = row, values = values, dependents = def.dependents, enabled = gate, reason = BackendReason(unit),
            beforeBind = autoSize and BindAutoSize or nil }
    end)
end

-- Spell text width: the behavior dropdown can initialize the paired manual width.
Specs.AddRow("unit.castbar.spell_text_width_mode", function(env)
    local unit, UP, values = env.unit, M.UnitPage, Kit().values.truncate
    local maxWidth = DetailKey(unit, "SpellNameMaxWidth")
    return { kind = "dropdown", enabled = TextOn, reason = BackendReason(unit), dependents = true, values = values,
        row = { "dropdown", "spellTextWidthMode", "AUTO", { "Width behavior", values, env.width },
            get = function() return ReadSpellTextWidthMode(unit) end,
            customSetReason = COMPOSITE, companionWrites = { "general." .. maxWidth },
            set = function(value)
                local nextValue = tostring(value or "AUTO"):upper()
                if nextValue ~= "CLIP" and nextValue ~= "NONE" then nextValue = "AUTO" end
                local clip = nextValue == "CLIP"
                if not clip or ReadNumber(maxWidth, 0) <= 0 then
                    M.ControlSchema.Companion(General(), maxWidth, clip, clip and DefaultSpellTextManualWidth(unit))
                end
                SetValue(DetailKey(unit, "SpellNameTruncate"), nextValue, "MSUF2_CASTBAR_SPELL_TRUNCATE")
            end,
            scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.spell_text_width_mode", "general", DetailKey(unit, "SpellNameTruncate")) } }
end)
SliderRow("spell_text_manual_width", "spellTextManualWidth", "Manual text width", 20, 500, "MSUF2_CASTBAR_SPELL_MAX_WIDTH",
    function(unit) return DetailKey(unit, "SpellNameMaxWidth") end, function() return 0 end,
    function(unit) return TextOn(unit) and ReadSpellTextWidthMode(unit) == "CLIP" end, { "Width behavior", "Manual width" })

-- Player: the spell rank (Classic clients).
Specs.AddRow("unit.castbar.show_spell_rank", function(env)
    local unit, UP = env.unit, M.UnitPage
    return { kind = "toggle", enabled = MsufOn, reason = BackendReason(unit), row = { "toggle", "spellRank", false, { "Show spell rank" },
        get = function() return UP.ReadGeneralBool("castbarPlayerShowSpellRank", false) end,
        write = { call = UP.SetGeneralBool, keyOnly = true, args = { "MSUF2_CASTBAR_SPELL_RANK", { castbar = true, preview = true } } },
        scope = unit, meta = UP.SettingMeta(env.ctx, "castbar.show_spell_rank", "general", "castbarPlayerShowSpellRank") } }
end)

-- The Castbar section switch (Enable Castbar): the part's list switch. It coordinates the provider, the enable key and
-- the remembered provider, and stays reachable with the player's castbar forced off only through the provider row.
local function EnabledSchema(ctx, unit)
    local UP = M.UnitPage
    local fields, state = UP.CASTBAR_FIELDS[unit], State(unit)
    local memory = ProviderMemoryKey(fields)
    -- tip: the title tooltip a section header's switch (W.SectionSwitch) puts on the control; the editor builds no header.
    return { "sectionSwitch", "enabled", true, { "Enable Castbar" }, tip = { "Enable Castbar", nil, { hook = true } },
        get = function() return state.read() ~= "HIDE" end,
        customSetReason = "Coordinates the selected castbar provider, enabled state and dependent backend settings.", set = state.setEnabled,
        scope = unit, setting = M.ControlSchema.Family({ "general." .. fields.backend, "general." .. fields.enable, "general." .. memory }),
        meta = UP.CastbarSpecKit.EnabledMeta(ctx, fields) }
end
local function NotForceOff(unit) return not State(unit).isForceOff() end
Specs.AddRow("unit.castbar.enabled", function(env)
    return { kind = "toggle", switch = true, dependents = true, enabled = NotForceOff,
        reason = M.Widgets.SetValueReason("Castbar provider", "MSUF castbar", function() return NotForceOff(env.unit) end),
        row = EnabledSchema(env.ctx, env.unit) }
end)

-- Use MSUF: the button of the castbar notice while the unit's castbar is off or on Blizzard (EditorCastbarNotice). It hands the
-- castbar back to MSUF and repaints the selection, as the 7.0 page's notice button did; its declaration is the page's.
Specs.AddRow("unit.castbar.use_msuf", function(env)
    local UP, unit, label = M.UnitPage, env.unit, "Use MSUF"
    local fields, state = UP.CASTBAR_FIELDS[unit], State(unit)
    return { kind = "button", row = { "button", "use_msuf", nil, { label } },
        enabled = function() return select(2, UP.EditorCastbarNotice(unit)) == true end,
        spec = function(ctx)
            local meta = UP.ControlMeta(ctx, "castbar.use_msuf", "setting")
            meta.label, meta.kind, meta.settingKey = label, "button", "general." .. tostring(fields.enable)
            meta.command = { kind = "toggle", valueKind = "boolean",
                get = function() return state.read() ~= "HIDE" end,
                companionWrites = { "general." .. fields.backend, "general." .. ProviderMemoryKey(fields) },
                customSetReason = COMPOSITE,
                set = function(value) state.setEnabled(value == true) end }
            return { id = meta.controlId, kind = "button", labelKey = label, settingPath = meta.settingKey, scope = unit,
                applyDomain = "castbar", meta = meta, setting = M.ControlSchema.FromMeta(meta),
                get = meta.command.get, customSetReason = COMPOSITE }
        end,
        action = function()
            state.set("MSUF")
            env.ui:RefreshSelection()
        end }
end)

-- The list switches of the Castbar parts answer their writes from the same Schema rows (the presence specs of
-- Specs/MSUF_Menu2_Specs_Presence.lua carry no row of their own), so a click builds no hidden page.
Specs.Late(function()
    local presence = Specs.presence
    local enabled = presence["unit.castbar.enabled"]
    if enabled then
        enabled.row = function(ctx, unit) return EnabledSchema(ctx, unit), "toggle" end
        enabled.enabled = function(unit) return M.UnitPage.FrameEnabled(unit) and NotForceOff(unit) end
    end
    for _, feature in ipairs(FEATURES) do
        local spec = presence["unit.castbar." .. feature.path .. "\031" .. feature.presence]
        if spec then
            spec.row = function(ctx, unit) return FeatureSchema(ctx, unit, feature), "toggle" end
            spec.enabled = function(unit) return M.UnitPage.FrameEnabled(unit) and MsufOn(unit) end
        end
    end
end, { presence = { "unit.castbar" } })

-- The Portrait section's cast-icon toggle, shown next to the castbar icon rows: the same per-unit key, gated by the portrait.
-- A second surface carries no setting key of its own (the Portrait control owns that Search target), so the generators
-- cannot project it from the row: it binds as `spec` and the page keeps its record.
Specs.AddRow("unit.castbar.portrait_cast_icon", function(env)
    local unit, UP = env.unit, M.UnitPage
    local row = { "toggle", "portraitCastIcon", false, { "Show cast spell icon in portrait" },
        get = function() return UP.ReadBool(unit, "portraitCastSpellIcon", false) end,
        write = { call = UP.SetPortraitValue, boolean = true, args = { "MSUF2_PORTRAIT_CAST_ICON" },
            after = function() M.RequestRefresh(env.ctx, "portrait-cast-icon-mirror") end }, --[[schema setter: UnitFrameVisuals.24]]
        scope = unit, setting = unit .. ".portraitCastSpellIcon",
        meta = UP.ReviewedMeta(env.ctx, "castbar.portrait_cast_icon", "setting", "duplicate",
            "Second surface for the Portrait section cast-icon toggle; that control owns the Search target for portraitCastSpellIcon.") }
    local function PortraitOn() return UP.NormalizePortrait(unit) ~= "OFF" end
    return { kind = "toggle", dependents = true, enabled = PortraitOn, reason = M.Widgets.TurnOnReason("Portrait", PortraitOn), row = row,
        spec = function(ctx) return M.ControlSchema.UnitSpec(ctx, row, "toggle") end }
end)
