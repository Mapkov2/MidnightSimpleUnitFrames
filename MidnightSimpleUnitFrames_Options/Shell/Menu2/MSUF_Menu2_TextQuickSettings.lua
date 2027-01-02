local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local EnsureDB = M.EnsureDB

-- TEXT_QUICK_SETTINGS
-- One cold, reusable Text Colors popup for RGB dots inside Text cards. It only
-- contains a scope-aware color-mode dropdown. Text without a real color mode
-- opens the existing color picker directly; no typography control belongs here.
local W = M.Widgets
local T = M.Theme
local Tr = M.Tr

local textQuickPopup
local activeAnchor
local activeOptions
local activeSettings
local GROUP_PREVIEW_CLASS = { gf_party = "DEATHKNIGHT", gf_raid = "HUNTER" }
local GROUP_PREVIEW_POWER = { gf_party = "RUNIC_POWER", gf_raid = "FOCUS" }
local SCOPE_LABELS = {
    shared = "All frames", player = "Player", target = "Target", targettarget = "Target of Target",
    focustarget = "Focus Target", focus = "Focus", pet = "Pet", pettarget = "Pet Target", boss = "Boss",
    gf_party = "Party", gf_raid = "Raid",
}

local Resolve = M.Widgets.ResolveContextColorOption

local function GlobalPage()
    return M.GlobalPage or {}
end

local function NormalizeScope(scope)
    local GP = GlobalPage()
    if type(GP.NormalizeScopeKey) == "function" then return GP.NormalizeScopeKey(scope) end
    return scope
end

local function CurrentScope()
    local settings = activeSettings or {}
    return NormalizeScope(Resolve(settings.scope or settings.fontScope, "shared")) or "shared"
end

-- Some specialized text reuses the shared font renderer while its color mode
-- belongs to another frame (for example the mirrored Player HP text). Keep
-- those two persisted scopes explicit instead of pretending one controls both.
local function CurrentModeScope()
    local settings = activeSettings or {}
    return NormalizeScope(Resolve(settings.modeScope or settings.colorScope, CurrentScope())) or CurrentScope()
end

local function IsGroupSettings(settings, scope)
    if settings and settings.group == true then return true end
    local GP = GlobalPage()
    return type(GP.IsGFScope) == "function" and GP.IsGFScope(scope) == true
end

local function CurrentKind()
    local kind = tostring(Resolve(activeSettings and (activeSettings.kind or activeSettings.textKind), "name")):lower()
    return kind ~= "" and kind or "name"
end

local function ExternalColorReferences()
    local settings = activeSettings or {}
    if settings.colorReferences == nil then return nil end
    return Resolve(settings.colorReferences, nil)
end

local function CurrentCapabilities()
    local capabilities = Resolve(activeSettings and activeSettings.capabilities, nil)
    return type(capabilities) == "table" and capabilities or nil
end

local function HasCapability(key, defaultValue)
    local capabilities = CurrentCapabilities()
    if capabilities and capabilities[key] ~= nil then return capabilities[key] ~= false end
    return defaultValue ~= false
end

local function HasCustomColorMode()
    local settings = activeSettings or {}
    return settings.colorModeValues ~= nil
        and type(settings.getColorMode) == "function"
        and type(settings.setColorMode) == "function"
end

local function HasNativeColorMode()
    if ExternalColorReferences() ~= nil then return false end
    local kind = CurrentKind()
    return kind == "name" or kind == "hp" or kind == "power"
end

local function PreviewUnitData(settings)
    local unit = tostring(Resolve(settings and settings.unit, "player"))
    local model = MSUF and MSUF.UFPreview and MSUF.UFPreview.Model
    local data = model and model.UNIT_DATA
    return unit, (data and (data[unit] or data.player))
        or { class = "WARRIOR", className = "Warrior", powerToken = "MANA", isPlayer = unit == "player" }
end

local function CurrentModeKind()
    local settings, scope, kind = activeSettings or {}, CurrentModeScope(), CurrentKind()
    if kind == "hp" or kind == "power" then return kind end
    if IsGroupSettings(settings, scope) then return "group_name" end
    local _, data = PreviewUnitData(settings)
    return data.isPlayer and "player_name" or "npc_name"
end

local MODE_LABELS = {
    group_name = "Group name color", player_name = "Player name color", npc_name = "NPC / boss name color",
    hp = "Health text color", power = "Power text color",
}
local function CurrentColorModeLabel()
    local configured = Resolve(activeSettings and activeSettings.colorModeLabel, nil)
    if not configured and HasCustomColorMode() then
        configured = Resolve(activeSettings and activeSettings.colorTitle, nil)
    end
    if configured then return configured end
    return MODE_LABELS[CurrentModeKind()] or "Color mode"
end

local function CurrentColorMode()
    local settings = activeSettings or {}
    if HasCustomColorMode() then return Resolve(settings.getColorMode, "DEFAULT") end
    local GP = GlobalPage()
    if type(GP.FontTextColorModeGetFor) ~= "function" then return "DEFAULT" end
    return GP.FontTextColorModeGetFor(CurrentModeScope(), CurrentModeKind()) or "DEFAULT"
end

-- Built-in color modes per text kind: { value, label } rows, expanded to fresh choice tables.
local MODE_CHOICES = {
    group_name = { { "DEFAULT", "Default font color" }, { "CLASS", "Class color" }, { "CUSTOM", "Custom color" } },
    npc_name = { { "DEFAULT", "Default font color" }, { "NPC", "NPC / reaction color" }, { "CLASS", "Class color" } },
    hp = { { "DEFAULT", "Default font color" }, { "CLASS", "Class color" }, { "HEALTH", "Health gradient" } },
    power = { { "DEFAULT", "Default font color" }, { "RESOURCE", "By power type" } },
    fallback = { { "DEFAULT", "Default font color" }, { "CLASS", "Class color" } },
}
local function ColorModeValues()
    local settings = activeSettings or {}
    if HasCustomColorMode() then
        local values = Resolve(settings.colorModeValues, {})
        if type(values) == "table" and #values > 0 then return values end
    end
    local modeKind = CurrentModeKind()
    local GP = GlobalPage()
    if type(GP.FontTextColorValuesFor) == "function" then
        local values = GP.FontTextColorValuesFor(CurrentModeScope(), modeKind)
        if type(values) == "table" and #values > 0 then return values end
    end
    local rows = MODE_CHOICES[modeKind] or MODE_CHOICES.fallback
    local values = {}
    for i = 1, #rows do values[i] = { value = rows[i][1], text = rows[i][2] } end
    return values
end

local function Blocked()
    return M.BlockCombatAction and M.BlockCombatAction()
end

local function RunChange(label, source, fn)
    if Blocked() or type(fn) ~= "function" then return false end
    M.RunWithHistory(label, source, fn)
    return true
end

local function ApplyTextColors()
    local api = (MSUF and MSUF._colorsAPI) or {}
    if type(api.PushVisualUpdates) == "function" then
        api.PushVisualUpdates()
    else
        M.RequestGeneralDomains("MSUF2_TEXT_QUICK_COLOR", { colors = true, preview = true, applyAll = false })
    end
end

local function CopyColor(value)
    if type(value) ~= "table" then return value end
    return { r = value.r, g = value.g, b = value.b, value[1], value[2], value[3] }
end

local function ColorsAPI()
    return MSUF._colorsAPI or {}
end

-- The General settings table of the Fonts page (nil until that page module exists).
local function GeneralDB()
    local GP = GlobalPage()
    return GP.G and GP.G()
end

-- An override entry (colors[key]) is restored to exactly the shape it had: a missing
-- container stays missing and an emptied one is dropped again.
local function CaptureColorEntry(colors, key)
    return {
        hadTable = type(colors) == "table",
        hadValue = type(colors) == "table" and colors[key] ~= nil,
        value = type(colors) == "table" and CopyColor(colors[key]) or nil,
    }
end

local function RestoreColorEntry(owner, tableKey, key, state)
    if state.hadTable then
        owner[tableKey] = type(owner[tableKey]) == "table" and owner[tableKey] or {}
        owner[tableKey][key] = state.hadValue and CopyColor(state.value) or nil
    elseif type(owner[tableKey]) == "table" then
        owner[tableKey][key] = nil
        if next(owner[tableKey]) == nil then owner[tableKey] = nil end
    end
    ApplyTextColors()
end

local function CaptureDBColorEntry(tableKey, key)
    local db = EnsureDB()
    return CaptureColorEntry(db and db[tableKey], key)
end

local function RestoreDBColorEntry(tableKey, key, state)
    local db = EnsureDB()
    if not (db and state) then return end
    RestoreColorEntry(db, tableKey, key, state)
end

-- Sets a class/NPC color through the colors API (`apiSetter`), else writes the
-- { r, g, b } entry into db[tableKey][key] and creates the container.
local function SetDBColor(apiSetter, tableKey, key, r, g, b)
    local setter = ColorsAPI()[apiSetter]
    if type(setter) == "function" then
        setter(key, r, g, b)
        return
    end
    local db = MSUF_DB
    if not db then return end
    db[tableKey] = type(db[tableKey]) == "table" and db[tableKey] or {}
    db[tableKey][key] = { r = r, g = g, b = b }
    ApplyTextColors()
end

local function GlobalFontTarget(shared)
    local function GetRGB()
        local configured = MSUF.MSUF_GetConfiguredFontColor or MSUF.Optional("MSUF_GetConfiguredFontColor")
        if type(configured) == "function" then
            local r, g, b = configured()
            if type(r) == "number" and type(g) == "number" and type(b) == "number" then return r, g, b end
        end
        local api = ColorsAPI()
        if type(api.GetGlobalFontColor) == "function" then return api.GetGlobalFontColor() end
        return 1, 1, 1
    end
    local function SetRGB(r, g, b)
        local api = ColorsAPI()
        if type(api.SetGlobalFontColor) == "function" then
            api.SetGlobalFontColor(r, g, b)
            return
        end
        local general = GeneralDB()
        if not general then return end
        general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB = r, g, b
        general.useCustomFontColor = true
        ApplyTextColors()
    end
    return {
        label = shared and "Default font color (all frames)" or "Default font color", getRGB = GetRGB, setRGB = SetRGB,
        captureState = function()
            local general = GeneralDB() or {}
            return {
                useCustom = general.useCustomFontColor,
                r = general.fontColorCustomR, g = general.fontColorCustomG, b = general.fontColorCustomB,
            }
        end,
        restoreState = function(state)
            local general = GeneralDB()
            if not (general and state) then return end
            general.useCustomFontColor = state.useCustom
            general.fontColorCustomR, general.fontColorCustomG, general.fontColorCustomB = state.r, state.g, state.b
            ApplyTextColors()
        end,
    }
end

local function ClassColorTarget(token, label)
    token = token or "WARRIOR"
    return {
        label = label or M.Format("%s class color", token),
        getRGB = function()
            local api = ColorsAPI()
            if type(api.GetClassColor) == "function" then return api.GetClassColor(token) end
            local color = RAID_CLASS_COLORS and RAID_CLASS_COLORS[token]
            return color and color.r or 1, color and color.g or 1, color and color.b or 1
        end,
        setRGB = function(r, g, b) SetDBColor("SetClassColor", "classColors", token, r, g, b) end,
        captureState = function() return CaptureDBColorEntry("classColors", token) end,
        restoreState = function(state) RestoreDBColorEntry("classColors", token, state) end,
    }
end

local function NPCColorTarget(kind)
    kind = kind or "enemy"
    return {
        label = M.Format("%s NPC color", tostring(kind)),
        getRGB = function()
            local api = ColorsAPI()
            if type(api.GetNPCColor) == "function" then return api.GetNPCColor(kind) end
            return 0.85, 0.10, 0.10
        end,
        setRGB = function(r, g, b) SetDBColor("SetNPCColor", "npcColors", kind, r, g, b) end,
        captureState = function() return CaptureDBColorEntry("npcColors", kind) end,
        restoreState = function(state) RestoreDBColorEntry("npcColors", kind, state) end,
    }
end

local function GeneralRGBTarget(label, prefix, defaultR, defaultG, defaultB)
    local keys = { prefix .. "R", prefix .. "G", prefix .. "B" }
    return {
        label = label,
        getRGB = function()
            local general = GeneralDB() or {}
            return tonumber(general[keys[1]]) or defaultR,
                tonumber(general[keys[2]]) or defaultG,
                tonumber(general[keys[3]]) or defaultB
        end,
        setRGB = function(r, g, b)
            local general = GeneralDB()
            if not general then return end
            general[keys[1]], general[keys[2]], general[keys[3]] = r, g, b
            ApplyTextColors()
        end,
        captureState = function()
            local general = GeneralDB() or {}
            return { general[keys[1]], general[keys[2]], general[keys[3]] }
        end,
        restoreState = function(state)
            local general = GeneralDB()
            if not (general and state) then return end
            general[keys[1]], general[keys[2]], general[keys[3]] = state[1], state[2], state[3]
            ApplyTextColors()
        end,
    }
end

local function PowerColorTarget(token)
    token = token or "MANA"
    return {
        label = tostring(token):gsub("_", " ") .. " power color",
        getRGB = function()
            local general = GeneralDB() or {}
            local color = type(general.powerColorOverrides) == "table" and general.powerColorOverrides[token]
            if type(color) ~= "table" then color = PowerBarColor and PowerBarColor[token] end
            return tonumber(color and (color.r or color[1])) or 0.8,
                tonumber(color and (color.g or color[2])) or 0.8,
                tonumber(color and (color.b or color[3])) or 0.8
        end,
        setRGB = function(r, g, b)
            local general = GeneralDB()
            if not general then return end
            general.powerColorOverrides = type(general.powerColorOverrides) == "table" and general.powerColorOverrides or {}
            general.powerColorOverrides[token] = { r, g, b }
            ApplyTextColors()
        end,
        captureState = function()
            local general = GeneralDB() or {}
            return CaptureColorEntry(general.powerColorOverrides, token)
        end,
        restoreState = function(state)
            local general = GeneralDB()
            if not (general and state) then return end
            RestoreColorEntry(general, "powerColorOverrides", token, state)
        end,
    }
end

local function CaptureScopeFields(scope, fields)
    local GP, state = GlobalPage(), {}
    local db = GP.DB and GP.DB() or EnsureDB()
    local keys = scope == "shared" and { "general" } or GP.ScopeDBKeys(scope)
    for i = 1, #(keys or {}) do
        local entryKey, entry = keys[i], db[keys[i]]
        local saved = { key = entryKey, hadEntry = type(entry) == "table", fields = {} }
        if scope ~= "shared" then saved.owners = GP.CaptureFontOwners(entry, fields) end
        for j = 1, #fields do
            local field = fields[j]
            saved.fields[field] = { had = type(entry) == "table" and entry[field] ~= nil, value = type(entry) == "table" and entry[field] }
        end
        state[#state + 1] = saved
    end
    return state
end

local function RestoreScopeFields(scope, fields, state)
    local GP = GlobalPage()
    local db = GP.DB and GP.DB() or EnsureDB()
    if not (db and type(state) == "table") then return end
    for i = 1, #state do
        local saved = state[i]
        local entry = db[saved.key]
        if type(entry) ~= "table" then
            entry = {}
            db[saved.key] = entry
        end
        for field, value in pairs(saved.fields or {}) do
            if value.had then entry[field] = value.value else entry[field] = nil end
        end
        GP.RestoreFontOwners(entry, fields, saved.owners)
        if not saved.hadEntry and next(entry) == nil then db[saved.key] = nil end
    end
    if type(GP.ApplyFontsFor) == "function" then
        GP.ApplyFontsFor(scope, "MSUF2_TEXT_QUICK_COLOR_RESTORE")
    else
        ApplyTextColors()
    end
end

local function ScopedRGBTarget(scope, label, rKey, gKey, bKey, opts)
    opts = opts or {}
    local GP = GlobalPage()
    local fields = { rKey, gKey, bKey }
    if not opts.editor and scope ~= "shared" then fields[#fields + 1] = "fontOverride" end
    if opts.modeKey then fields[#fields + 1] = opts.modeKey end
    if opts.globalFlagKey then fields[#fields + 1] = opts.globalFlagKey end
    if opts.companion then fields[#fields + 1] = opts.companion end
    local released
    return {
        label = label,
        -- The All frames editor releases matching per-frame settings on the first write.
        -- Keep only the masks it actually releases, so Cancel never touches unrelated edits.
        follow = function(key)
            if released then return end
            released = {}
            local db = EnsureDB()
            M.FrameDefaultsOwn.Follow(key, function(unit)
                released[unit] = GP.CaptureFontOwners(db[unit], fields)
            end)
        end,
        getRGB = function()
            return tonumber(GP.FontScopeGetFor(scope, rKey, opts.defaultR or 1)) or 1,
                tonumber(GP.FontScopeGetFor(scope, gKey, opts.defaultG or 1)) or 1,
                tonumber(GP.FontScopeGetFor(scope, bKey, opts.defaultB or 1)) or 1
        end,
        setRGB = function(r, g, b)
            GP.FontScopeSetFor(scope, rKey, r, nil, nil, true)
            GP.FontScopeSetFor(scope, gKey, g, nil, nil, true)
            GP.FontScopeSetFor(scope, bKey, b, nil, nil, true)
            if opts.colorKind then
                GP.FontTextColorModeSetFor(scope, opts.colorKind, "CUSTOM", "MSUF2_TEXT_QUICK_SCOPED_COLOR")
                return
            end
            if opts.globalFlagKey then GP.FontScopeSetFor(scope, opts.globalFlagKey, false, nil, nil, true) end
            if type(GP.ApplyFontsFor) == "function" then
                GP.ApplyFontsFor(scope, "MSUF2_TEXT_QUICK_SCOPED_COLOR")
            else
                ApplyTextColors()
            end
        end,
        captureState = function()
            -- A first live color edit can also replace a dormant nameplate style.
            return CaptureScopeFields(scope, scope == "nameplates" and GP.NameplateEditFields(fields) or fields)
        end,
        restoreState = function(state)
            if released then
                local db = EnsureDB()
                for unit, mask in pairs(released) do
                    if db[unit] then GP.RestoreFontOwners(db[unit], fields, mask) end
                end
            end
            RestoreScopeFields(scope, fields, state)
        end,
    }
end

local function CustomColorTarget(scope, kind, editor)
    local defs = M.GlobalFontsParts.CustomTextColors[kind]
    local opts = { modeKey = defs[1], colorKind = kind, editor = editor }
    if kind == "name" and not GlobalPage().IsGFScope(scope) then opts.companion = "nameClassColor"
    elseif kind == "npc" then opts.companion = "npcNameRed"
    elseif kind == "power" then opts.companion = "powerTextColorByType" end
    return ScopedRGBTarget(scope, defs[5], defs[2], defs[3], defs[4], opts)
end

-- A picker outlives the row's scoped callback. Retain per-key ownership and the exact raid scope for every write and Cancel.
local function EditorRGBTarget(target, invoke)
    local get, set, capture, restore = target.getRGB, target.setRGB, target.captureState, target.restoreState
    function target.getRGB() return invoke(get) end
    function target.setRGB(r, g, b) invoke(set, r, g, b) end
    function target.captureState() return invoke(capture) end
    function target.restoreState(state) invoke(restore, state) end
    return target
end

function W.EditorTextColorTarget(scope, invoke, kind)
    local target = EditorRGBTarget(CustomColorTarget(scope, kind, true), invoke)
    function target.getRGB() return invoke(M.GlobalFontsParts.CustomTextColorRGB, scope, kind) end
    return target
end
function W.EditorNameColorTarget(scope, invoke)
    return W.EditorTextColorTarget(scope, invoke, "name")
end

-- The picker owns the whole change, including the mode. Its snapshot predates the first live edit.
function W.PickEditorTextColor(anchor, scope, invoke, kind, opts, onFinish)
    if Blocked() then return false end
    invoke = invoke or M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)
    local target = W.EditorTextColorTarget(scope, invoke, kind)
    local write, touched = target.setRGB, false
    function target.setRGB(r, g, b)
        if opts.followKey and not touched then target.follow(opts.followKey) end
        touched = true
        write(r, g, b)
    end
    return W.OpenContextColors(anchor, opts, { target }, function(cancelled)
        -- Applying the original swatch never fires OnColorChanged. Select it in one undo step.
        if not cancelled and not touched and not Blocked() then
            M.RunWithHistory(target.label, opts.historySource, function() target.setRGB(target.getRGB()) end)
        end
        if onFinish then onFinish(cancelled) end
    end)
end

function W.UnitFrameTextColorTargets(scope)
    local mode = GlobalPage().FontTextColorModeGetFor
    local _, data = PreviewUnitData({ unit = scope })
    local player = mode(scope, "player_name")
    local npc = not data.isPlayer and player ~= "CUSTOM"
    local name = npc and mode(scope, "npc_name") or player
    local hp, power = mode(scope, "hp"), mode(scope, "power")
    local refs = { "font.default.current" }
    if hp == "CLASS" or name == "CLASS" then refs[#refs + 1] = "unit.class.current" end
    if name == "NPC" then refs[#refs + 1] = "unit.npc.current" end
    if power == "RESOURCE" then refs[#refs + 1] = "power.current" end
    if hp == "HEALTH" then
        refs[#refs + 1] = "health.gradient.low"
        refs[#refs + 1] = "health.gradient.mid"
        refs[#refs + 1] = "health.gradient.high"
    end
    local targets = M.ResolveContextColorReferences(refs, { unit = scope, scope = scope })
    if name ~= "CUSTOM" and hp ~= "CUSTOM" and power ~= "CUSTOM" then return targets end
    local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)
    if name == "CUSTOM" then targets[#targets + 1] = W.EditorTextColorTarget(scope, invoke, npc and "npc" or "name") end
    if hp == "CUSTOM" then targets[#targets + 1] = W.EditorTextColorTarget(scope, invoke, "hp") end
    if power == "CUSTOM" then targets[#targets + 1] = W.EditorTextColorTarget(scope, invoke, "power") end
    return targets
end

function W.NameplateFontColorTarget()
    local target = ScopedRGBTarget("nameplates", "Default font color", "fontColorR", "fontColorG", "fontColorB", { editor = true })
    local scratch, set = {}, target.setRGB
    target.isEnabled = MSUF.SuiteLink.HasNameplateFonts
    function target.getRGB()
        local color = MSUF.UF.Config.ResolveNameplateFont(scratch).textColor
        return color.r, color.g, color.b
    end
    function target.setRGB(r, g, b)
        if target.isEnabled() then set(r, g, b) end
    end
    return target
end

-- The fixed font color of a group that has one (GP.GroupFontRGB), for the text dots and the Fonts page.
function W.GroupFontColorTarget(scope, editor)
    local target = ScopedRGBTarget(scope, "Group font color", "fontR", "fontG", "fontB",
        { globalFlagKey = "useGlobalFontColor", editor = editor })
    function target.getRGB()
        local r, g, b = GlobalPage().GroupFontRGB(scope)
        return r or 1, g or 1, b or 1
    end
    return target
end

function W.EditorGroupFontColorTarget(scope, invoke)
    return EditorRGBTarget(W.GroupFontColorTarget(scope, true), invoke)
end

-- The two shared frame styles have their own default color. The first
-- preview may create a style, so Cancel must restore its original link too.
function W.CategoryFontColorTarget(scope)
    local gp = GlobalPage()
    local field = gp.FontCategories[scope]
    local function Refresh() gp.ApplyFontsFor(scope, "MSUF2_FONT_COLOR") end
    return {
        label = "Default font color",
        getRGB = function()
            local base = gp.TextBase(scope)
            return MSUF.MSUF_GetConfiguredFontColor(base.useCustomFontColor and base or gp.G())
        end,
        setRGB = function(r, g, b)
            local base = gp.EditFontCategory(scope)
            base.useCustomFontColor = true
            base.fontColorCustomR, base.fontColorCustomG, base.fontColorCustomB = r, g, b
            Refresh()
        end,
        captureState = function()
            local base = gp.G()[field]
            if type(base) ~= "table" or not base.enabled then return { linked = true, base = base } end
            return { custom = base.useCustomFontColor, r = base.fontColorCustomR, g = base.fontColorCustomG, b = base.fontColorCustomB }
        end,
        restoreState = function(state)
            local base = gp.G()[field]
            if state.linked then gp.G()[field] = state.base
            elseif type(base) == "table" then
                base.useCustomFontColor = state.custom
                base.fontColorCustomR, base.fontColorCustomG, base.fontColorCustomB = state.r, state.g, state.b
            end
            Refresh()
        end,
    }
end
local function DefaultFontTarget(scope, group, invoke)
    if group and GlobalPage().GroupFontRGB(scope) then
        if invoke then return W.EditorGroupFontColorTarget(scope, invoke) end
        return W.GroupFontColorTarget(scope, false)
    end
    local category = GlobalPage().FontCategory(scope)
    if category then return W.CategoryFontColorTarget(category) end
    return GlobalFontTarget(group and CurrentKind() == "status")
end

local function ResolveNPCPreviewKind(unit, data)
    local model = MSUF and MSUF.UFPreview and MSUF.UFPreview.Model
    local kind = data and (data.npcKind or data.reactionKind) or "enemy"
    if model and type(model.PreviewNPCKind) == "function" then
        local cache = type(model.SettingsCache) == "function" and model.SettingsCache() or nil
        kind = model.PreviewNPCKind(unit, data, cache, true)
    end
    return kind or "enemy"
end

local function UnitClassTarget(data)
    return ClassColorTarget(data.class, (data.className or data.class or "Unit") .. " class color")
end

local function GroupClassTargets()
    local token = GROUP_PREVIEW_CLASS[CurrentScope()] or "HUNTER"
    return { ClassColorTarget(token, M.Format("%s group preview class", token)) }
end

local function GroupPowerTargets()
    local token = GROUP_PREVIEW_POWER[CurrentScope()] or "FOCUS"
    return { PowerColorTarget(token) }
end

local function AppendTargets(targets, additions)
    for i = 1, #(additions or {}) do targets[#targets + 1] = additions[i] end
    return targets
end

local function NativeColorKind()
    local kind = CurrentModeKind()
    if kind == "npc_name" then return "npc" end
    if kind == "player_name" or kind == "group_name" then return "name" end
    return kind
end

local function ResolveTextColorTargets()
    if not HasCapability("colors", true) then return {} end
    local settings, scope, kind = activeSettings or {}, CurrentModeScope(), CurrentKind()
    local externalReferences = ExternalColorReferences()
    if externalReferences ~= nil then
        local resolver = M.ResolveContextColorReferences
        if type(resolver) ~= "function" then return {} end
        local context = Resolve(settings.colorContext, {})
        local targets = resolver(externalReferences, type(context) == "table" and context or {})
        -- Group level difficulty bands and threat curves use the shared colors. The label says so itself: the picker of a dots
        -- button adds the suffix to a target that is still marked shared.
        if settings.group and kind == "status" then
            for _, target in ipairs(targets) do target.label, target.sharedColor = target.label .. " (all frames)", nil end
        end
        return targets
    end
    if settings.group and kind == "status" then
        local exact = "gf_" .. settings.scope
        local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", exact)
        return { invoke(DefaultFontTarget, exact, true, invoke) }
    end
    local group = IsGroupSettings(settings, scope)
    local mode = CurrentColorMode()
    if mode == "CUSTOM" and not HasCustomColorMode() then
        local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)
        return { W.EditorTextColorTarget(scope, invoke, NativeColorKind()) }
    end
    local targets
    if kind == "name" then
        targets = { DefaultFontTarget(scope, group) }
        if group then
            AppendTargets(targets, GroupClassTargets())
            targets[#targets + 1] = ScopedRGBTarget(scope, "Custom group name", "nameColorR", "nameColorG", "nameColorB")
            return targets
        end
        local unit, data = PreviewUnitData(settings)
        if CurrentModeKind() == "npc_name" then
            targets[#targets + 1] = NPCColorTarget(ResolveNPCPreviewKind(unit, data))
        end
        targets[#targets + 1] = UnitClassTarget(data)
        return targets
    elseif kind == "hp" then
        if mode == "HEALTH" then
            return {
                GeneralRGBTarget("Low", "healthGradientLow", 1, 0, 0),
                GeneralRGBTarget("Mid", "healthGradientMid", 1, 1, 0),
                GeneralRGBTarget("High", "healthGradientHigh", 0, 1, 0),
            }
        end
        targets = { DefaultFontTarget(scope, group) }
        if group then return AppendTargets(targets, GroupClassTargets()) end
        targets[#targets + 1] = UnitClassTarget(select(2, PreviewUnitData(settings)))
        return targets
    elseif kind == "power" then
        targets = { DefaultFontTarget(scope, group) }
        if group then return AppendTargets(targets, GroupPowerTargets()) end
        local _, data = PreviewUnitData(settings)
        targets[#targets + 1] = PowerColorTarget(data.powerToken or "MANA")
        return targets
    end
    return { DefaultFontTarget(scope, group) }
end

local function SetShown(control, shown)
    if control and control.SetShown then control:SetShown(shown) end
    if control and control._msuf2Title and control._msuf2Title.SetShown then control._msuf2Title:SetShown(shown) end
end

local function SetEnabled(control, enabled)
    W.SetControlEnabled(control, enabled)
end

local function BindDropdown(control, label, source, getter, setter)
    control._msuf2SkipHistoryCheckpoint = true
    control:SetOnValueChanged(function(value)
        if value == "CUSTOM" and not HasCustomColorMode() then
            local scope = CurrentModeScope()
            local invoke = M.UnitEditorRows.ScopedInvoker("editorFontScope", scope)
            W.PickEditorTextColor(control, scope, invoke, NativeColorKind(),
                { title = CurrentColorModeLabel(), historySource = source }, function()
                    if textQuickPopup and textQuickPopup:IsShown() then textQuickPopup:Refresh() end
                end)
            return
        end
        local before = getter()
        if before == value then return end
        if RunChange(label, source, function() setter(value) end) and textQuickPopup and textQuickPopup.Refresh then textQuickPopup:Refresh() end
    end)
end

local function ColorModeVisible()
    return HasCapability("colorMode", true)
        and (HasCustomColorMode() or HasNativeColorMode())
end

local function TextColorPickerOptions(options, targets)
    local kind = CurrentKind()
    local note = Resolve(activeSettings and activeSettings.colorNote,
        Resolve(options and options.note,
            #targets > 1 and "Choose a color relevant to this text." or "Edit the color used by this text."))
    return {
        title = Resolve(activeSettings and activeSettings.colorTitle,
            kind == "name" and "Name colors"
            or (kind == "hp" and "Health text colors"
            or (kind == "power" and "Power text colors" or "Text colors"))),
        note = note,
        historyLabel = options and options.historyLabel or "Text color",
        historySource = options and options.historySource or "menu:text-quick:color",
        scopeTag = Resolve(activeSettings and activeSettings.colorScopeTag,
            Resolve(options and options.scopeTag, nil)),
        -- Four is the curated bound; a text whose subject genuinely is a list
        -- (the five level difficulty bands) states its own through the settings.
        maxTargets = tonumber(Resolve(activeSettings and activeSettings.maxColorTargets, nil)) or 4,
    }
end

local function OpenResolvedTextColors(anchor, options, targets, onClosed)
    if not (anchor and type(targets) == "table" and #targets > 0) then return false end
    return W.OpenContextColors(anchor.dots and anchor or anchor:GetParent(), TextColorPickerOptions(options, targets), targets, onClosed)
end

local function RefreshPopup(self)
    local GP, scope = GlobalPage(), CurrentScope()
    local label = SCOPE_LABELS[scope] or tostring(scope)
    self.title:SetText(Tr("Text colors") .. " - " .. Tr(label))
    self.subtitle:SetText(Tr(Resolve(activeSettings and activeSettings.colorSubtitle,
        "The same colors as the text settings named in the title.")))

    local shared = scope == "shared"
    local override = shared or (type(GP.FontOverrideGetFor) == "function" and GP.FontOverrideGetFor(scope) == true)
    local showOverride = not shared and HasNativeColorMode() and HasCapability("override", true)
    SetShown(self.override, showOverride)
    self.override:SetChecked(override and true or false)

    local colorsAllowed = HasCapability("colors", true)
    local targetCount = colorsAllowed and #ResolveTextColorTargets() or 0
    local colorsVisible = colorsAllowed and targetCount > 0
    local modeVisible = ColorModeVisible()
    SetShown(self.colorMode, modeVisible)
    SetShown(self.colors, colorsVisible)
    local healthGradient = colorsVisible and CurrentKind() == "hp" and CurrentColorMode() == "HEALTH"
    SetShown(self.colorNote, colorsVisible and not healthGradient)
    self.colors:SetWidth(healthGradient and 260 or 104)
    self.colors:SetText(healthGradient and "Health gradient stops" or "|cffff625f•|r|cff61d683•|r|cff5aa7ff•|r  Colors...")
    local modeTitle = self.colorMode._msuf2Title
    if modeVisible then
        self.colorMode:SetValues(ColorModeValues())
        self.colorMode:SetValue(CurrentColorMode())
        if modeTitle and modeTitle.SetText then modeTitle:SetText(Tr(CurrentColorModeLabel())) end
    end

    local y = showOverride and -102 or -76
    if modeVisible then
        W.MoveWidget(self.colorMode, self, 16, y, 398, "LEFT")
        y = y - 54
    end
    self:SetHeight(-y + (colorsVisible and 40 or 16))

    local modeScope = CurrentModeScope()
    local modeOverride = modeScope == "shared"
        or (type(GP.FontOverrideGetFor) == "function" and GP.FontOverrideGetFor(modeScope) == true)
    SetEnabled(self.colorMode, modeVisible and (HasCustomColorMode() or modeOverride))
    if modeVisible and modeTitle and modeTitle.SetTextColor then
        modeTitle:SetTextColor(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], T.colors.accent[4] or 1)
    end

    SetEnabled(self.colors, targetCount > 0)
    self.colorNote:SetText(M.Format(targetCount == 1 and "%d relevant color" or "%d relevant colors", targetCount))
end

local function EnsurePopup()
    if textQuickPopup then return textQuickPopup end
    if not (W and T and type(M.CreateMenuPopupPanel) == "function") then return nil end
    local parent = UIParent or M.frame
    if not parent then return nil end

    local popup = M.CreateMenuPopupPanel(parent)
    textQuickPopup = popup
    popup:SetSize(430, 196)
    popup:SetClampedToScreen(true)
    popup:EnableKeyboard(true)
    if popup.SetPropagateKeyboardInput then popup:SetPropagateKeyboardInput(true) end
    popup._msuf2Width = 430
    popup._msuf2ContentX = 16
    popup._msuf2CursorY = -96

    popup.title = T.Font(popup, "GameFontNormal", "", T.colors.accent)
    popup.title:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, -13)
    popup.title:SetWidth(360)
    popup.title:SetJustifyH("LEFT")
    popup.subtitle = W.Text(popup, "", 16, -38, 396, T.colors.muted)

    -- Close with the shared window control, like the menu shell and the color
    -- picker. A T.Button anchors its label at LEFT +12 / RIGHT -12, so on a
    -- 20px-wide button the glyph got a negative width and never drew at all.
    if M.CreateWindowControlButton then
        popup.close = M.CreateWindowControlButton(popup, "close")
        popup.close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -10, -7)
    else
        popup.close = T.Button(popup, "x", 20, 20, { noSearch = true })
        if T.CenterButtonLabel then T.CenterButtonLabel(popup.close) end
        popup.close:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -12, -9)
    end
    popup.close._msuf2SkipHistoryCheckpoint = true
    popup.closeButton = popup.close
    popup.close:SetScript("OnClick", function() popup:Hide() end)

    popup.override = W.SwitchAt(popup, "Own text style", 16, -65, 330)
    popup.override:SetScript("OnClick", function(self)
        if Blocked() then
            popup:Refresh()
            return
        end
        local GP, scope = GlobalPage(), CurrentScope()
        local enabled = self:GetChecked() and true or false
        RunChange("Font override", "menu:text-quick:override:" .. scope, function()
            GP.FontOverrideSetFor(scope, enabled, "MSUF2_TEXT_QUICK_OVERRIDE")
        end)
        popup:Refresh()
    end)

    popup.colorMode = W.Dropdown(popup, "Color mode", ColorModeValues, 398)
    W.MoveWidget(popup.colorMode, popup, 16, -102, 398, "LEFT")
    BindDropdown(popup.colorMode, "Text color mode", "menu:text-quick:color-mode",
        CurrentColorMode,
        function(value)
            local settings = activeSettings or {}
            if HasCustomColorMode() then
                settings.setColorMode(value)
                return
            end
            local GP = GlobalPage()
            GP.FontTextColorModeSetFor(CurrentModeScope(), CurrentModeKind(), value, "MSUF2_TEXT_QUICK_COLOR_MODE")
        end)

    popup.colors = T.Button(popup, "|cffff625f•|r|cff61d683•|r|cff5aa7ff•|r  Colors...", 104, 24, { noSearch = true })
    popup.colors._msuf2SkipHistoryCheckpoint = true
    popup.colors:SetPoint("BOTTOMRIGHT", popup, "BOTTOMRIGHT", -16, 14)
    if T.CenterButtonLabel then T.CenterButtonLabel(popup.colors) end
    popup.colorNote = W.Text(popup, "", 16, -430, 282, T.colors.muted)
    popup.colorNote:ClearAllPoints()
    popup.colorNote:SetPoint("BOTTOMLEFT", popup, "BOTTOMLEFT", 16, 18)
    popup.colors:SetScript("OnClick", function()
        if Blocked() then return end
        local anchor, options = activeAnchor, activeOptions
        local targets = ResolveTextColorTargets()
        if #targets == 0 then return end
        popup:Hide()
        local opened = OpenResolvedTextColors(anchor, options, targets, function()
            if anchor and anchor.IsVisible and anchor:IsVisible() and M.frame and M.frame.IsShown and M.frame:IsShown() then
                W.OpenTextQuickSettings(anchor, options)
            end
        end)
        if not opened and anchor and anchor.IsVisible and anchor:IsVisible() then W.OpenTextQuickSettings(anchor, options) end
    end)

    popup.Refresh = RefreshPopup

    popup:SetScript("OnKeyDown", function(self, key)
        if key == "ESCAPE" then
            self:Hide()
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
        elseif self.SetPropagateKeyboardInput then
            self:SetPropagateKeyboardInput(true)
        end
    end)
    popup:SetScript("OnHide", function()
        if W.CloseDropdown then W.CloseDropdown({ immediate = true }) end
    end)
    if M.frame and M.frame.HookScript and not M.frame._msuf2TextQuickSettingsHideHooked then
        M.frame._msuf2TextQuickSettingsHideHooked = true
        M.frame:HookScript("OnHide", function() if textQuickPopup then textQuickPopup:Hide() end end)
    end
    popup:Hide()
    return popup
end

function W.OpenTextQuickSettings(anchor, options)
    if not anchor or Blocked() then return false end
    if W.CloseDropdown then W.CloseDropdown({ immediate = true }) end
    if textQuickPopup and textQuickPopup:IsShown() and activeAnchor == anchor then
        textQuickPopup:Hide()
        return true
    end

    activeAnchor = anchor
    activeOptions = options or {}
    activeSettings = activeOptions.textSettings or {}
    -- No write of general._fontScopeKey here: every target below names its scope, and opening colors saves nothing.

    -- Spell text, Aura text, status text, and every other text without a real
    -- color-mode enum need no intermediate menu. Open only their exact color
    -- target(s) in the established MSUF color picker.
    if not ColorModeVisible() then
        if textQuickPopup and textQuickPopup:IsShown() then textQuickPopup:Hide() end
        return OpenResolvedTextColors(anchor, activeOptions, ResolveTextColorTargets())
    end

    local popup = EnsurePopup()
    if not popup then return false end
    if popup.SetPropagateKeyboardInput then popup:SetPropagateKeyboardInput(true) end
    popup:Refresh()
    if M.ApplyPopupFramePriority then M.ApplyPopupFramePriority(popup) end
    popup:ClearAllPoints()
    popup:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -8)
    popup:Show()

    if anchor.HookScript and not anchor._msuf2TextQuickSettingsHideHooked then
        anchor._msuf2TextQuickSettingsHideHooked = true
        anchor:HookScript("OnHide", function(self)
            if textQuickPopup and activeAnchor == self then textQuickPopup:Hide() end
        end)
    end
    return true
end

function W.CloseTextQuickSettings()
    if not textQuickPopup then return false end
    if textQuickPopup:IsShown() then textQuickPopup:Hide() end
    return true
end

M.OpenTextQuickSettings = W.OpenTextQuickSettings
M.CloseTextQuickSettings = W.CloseTextQuickSettings
