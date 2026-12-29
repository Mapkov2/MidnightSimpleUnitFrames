local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 Group spell/corner indicator model.
-- Owns the nested Spell Indicator and Corner Indicator config readers. Split from the group model foundation: it loads
-- right after it and publishes through M.GroupPage, so the later group modules keep picking the same names from one table.
local VT = M.ValueTextList
local GroupPage = M.GroupPage or {}
M.GroupPage = GroupPage
local GF, Conf, QueueGF, CurrentScope = GroupPage.GF, GroupPage.Conf, GroupPage.QueueGF, GroupPage.CurrentScope
local GF_STATUS_ICON_SPECS = GroupPage.GF_STATUS_ICON_SPECS or {}
local CI_SLOT_VALUES = GroupPage.CI_SLOT_VALUES or {}
local function AurasRoot(kind, activate)
    local conf = Conf(kind)
    conf.auras = conf.auras or {}
    if activate == true then conf.auras.renderer = "CUSTOM" end
    conf.auras.blizzardTypes = conf.auras.blizzardTypes or {}
    conf.auras.buff = conf.auras.buff or {}
    conf.auras.debuff = conf.auras.debuff or {}
    conf.auras.externals = conf.auras.externals or {}
    return conf.auras
end
local function AuraGroup(kind, groupKey)
    local root = AurasRoot(kind)
    root[groupKey] = root[groupKey] or {}
    return root[groupKey]
end
-- The deep-style keys GF.EnsureSpellIndicatorStyle fills, read once from a
-- scratch scope. A complete style block skips the call: it builds its defaults
-- table on every call, and the group preview reads this model ~16 times per
-- repaint.
local spellStyleKeys
local function SpellStyleComplete(gf, si)
    local style = si.style
    if type(style) ~= "table" or style.iconShape ~= nil then return false end
    if not spellStyleKeys then
        local probe = {}
        gf.EnsureSpellIndicatorStyle(probe)
        spellStyleKeys = {}
        for key in pairs(probe.spellIndicators and probe.spellIndicators.style or {}) do
            spellStyleKeys[#spellStyleKeys + 1] = key
        end
    end
    local keys = spellStyleKeys
    for i = 1, #keys do
        if style[keys[i]] == nil then return false end
    end
    return #keys > 0
end
local function SpellIndicators(kind)
    local conf = Conf(kind)
    if type(conf.spellIndicators) ~= "table" then
        conf.spellIndicators = { enabled = false, spec = "auto", specs = {}, layer = 9, strata = "AUTO", iconZoom = 100, iconScale = 100 }
    end
    conf.spellIndicators.specs = conf.spellIndicators.specs or {}
    if conf.spellIndicators.strata == nil then conf.spellIndicators.strata = "AUTO" end
    if conf.spellIndicators.iconZoom == nil then conf.spellIndicators.iconZoom = 100 end
    if conf.spellIndicators.iconScale == nil then conf.spellIndicators.iconScale = 100 end
    local gf = GF()
    if gf and type(gf.EnsureSpellIndicatorStyle) == "function"
        and not SpellStyleComplete(gf, conf.spellIndicators) then
        gf.EnsureSpellIndicatorStyle(conf)
    end
    return conf.spellIndicators
end
local function IconStyleValues()
    local gf = GF()
    if gf and type(gf.ICON_STYLE_ITEMS) == "table" then return gf.ICON_STYLE_ITEMS end
    return VT(
        "BLIZZARD", "Blizzard (Default)", "CLASSIC", "Classic", "MIDNIGHT", "Midnight",
        "UXPRO", "UX Pro", "GLOSSY_ORBS", "Glossy Orbs", "DARK_EMBOSS", "Dark Emboss", "GLASS_PANELS", "Glass Panels",
        "NEON_OUTLINE", "Neon Outline", "RING_SYMBOLS", "Ring Symbols", "DOTS", "Dots",
        "SHAPES", "Shapes", "DIAMONDS", "Diamonds", "SQUARES", "Squares")
end
local function CurrentGFStatusSpec()
    if M.editorGroupStatus then return M.editorGroupStatus end
    if not M.gfStatusIconSelection then M.SetMenuStateValue("gfStatusIconSelection", "roleIcon") end
    for i = 1, #GF_STATUS_ICON_SPECS do
        local spec = GF_STATUS_ICON_SPECS[i]
        if spec.value == M.gfStatusIconSelection then return spec end
    end
    M.SetMenuStateValue("gfStatusIconSelection", GF_STATUS_ICON_SPECS[1].value)
    return GF_STATUS_ICON_SPECS[1]
end
local function QueueSpellIndicators(kind, mode)
    local gf = GF()
    local si = gf and gf.SpellIndicators
    if si and type(si.InvalidateRuntimeCaches) == "function" then si.InvalidateRuntimeCaches() end
    QueueGF(kind or CurrentScope(), mode or "visual")
end
local spellSpecIconCache = {}
local function SpellSpecIcon(info)
    if type(info) ~= "table" then return nil end
    if info.icon then return info.icon end
    local specID = tonumber(info.specID)
    if not specID then return nil end
    local cached = spellSpecIconCache[specID]
    if cached then return cached end
    local getInfo = GetSpecializationInfoForSpecID or GetSpecializationInfoByID
    if type(getInfo) ~= "function" then return nil end
    local icon = select(4, getInfo(specID))
    if icon then spellSpecIconCache[specID] = icon end
    return icon
end
local function SpellSpecOption(specKey, info)
    return {
        value = specKey,
        text = (info and info.display) or tostring(specKey),
        icon = SpellSpecIcon(info),
    }
end
local function SpellSpecValues()
    local values = VT("auto", "Auto-Detect", "multi", "Multi-Spec")
    local gf = GF()
    local si = gf and gf.SpellIndicators
    if si and type(si.SpecInfo) == "table" then
        local specs = {}
        for specKey, info in pairs(si.SpecInfo) do
            if type(info) ~= "table" or info.customOnly ~= true then
                specs[#specs + 1] = SpellSpecOption(specKey, info)
            end
        end
        table.sort(specs, function(a, b)
            local left, right = tostring(a.text), tostring(b.text)
            if left ~= right then return left < right end
            return tostring(a.value) < tostring(b.value)
        end)
        for i = 1, #specs do values[#values + 1] = specs[i] end
    end
    return values
end
local function SpellTrackedSpecValues()
    local values = {}
    local gf = GF()
    local si = gf and gf.SpellIndicators
    if si and type(si.SpecInfo) == "table" then
        for specKey, info in pairs(si.SpecInfo) do
            values[#values + 1] = SpellSpecOption(specKey, info)
        end
        table.sort(values, function(a, b) return tostring(a.text) < tostring(b.text) end)
    end
    if #values == 0 then values[1] = { value = "", text = "No supported specs", disabled = true } end
    return values
end
local function IsAllSpecsSpellSpec(specKey)
    local gf = GF()
    local si = gf and gf.SpellIndicators
    local info = specKey and si and si.SpecInfo and si.SpecInfo[specKey]
    return type(info) == "table" and info.universal == true
end
local function CurrentSpellMultiSpec(kind)
    M.gfSpellMultiSpecSelection = M.gfSpellMultiSpecSelection or {}
    local selected = M.gfSpellMultiSpecSelection[kind]
    local values = SpellTrackedSpecValues()
    for i = 1, #values do
        if values[i].value == selected then return selected end
    end
    selected = values[1] and values[1].value or ""
    M.gfSpellMultiSpecSelection[kind] = selected
    return selected
end
local function EffectiveSpellSpec(kind)
    local cfg = SpellIndicators(kind)
    local selected = cfg.spec or "auto"
    local gf = GF()
    local si = gf and gf.SpellIndicators
    local inspect = M.gfSpellInspectSpec and M.gfSpellInspectSpec[kind]
    if inspect and si and si.SpecInfo and si.SpecInfo[inspect] then
        if M.frame and M.frame.IsShown and not M.frame:IsShown() then
            M.gfSpellInspectSpec[kind] = nil
        else
            return inspect
        end
    end
    if selected ~= "auto" and selected ~= "multi" and si and si.SpecInfo and si.SpecInfo[selected] then return selected end
    if selected == "multi" then
        local chosen = CurrentSpellMultiSpec(kind)
        if chosen and si and si.SpecInfo and si.SpecInfo[chosen] then return chosen end
        if type(cfg.multiSpecs) == "table" then
            for specKey, enabled in pairs(cfg.multiSpecs) do
                if enabled and si and si.SpecInfo and si.SpecInfo[specKey] then return specKey end
            end
        end
    end
    if si and type(si.GetPlayerSpec) == "function" then
        local specKey = si.GetPlayerSpec()
        if specKey and si.SpecInfo and si.SpecInfo[specKey] then return specKey end
    end
    if si and type(si.SpecInfo) == "table" then
        for specKey in pairs(si.SpecInfo) do return specKey end
    end
    return nil
end
local function SpellAuraValues(kind)
    local gf = GF()
    local si = gf and gf.SpellIndicators
    local specKey = EffectiveSpellSpec(kind)
    local trackable = specKey and si and si.TrackableAuras and si.TrackableAuras[specKey]
    local siCfg = SpellIndicators(kind)
    local specCfg = type(siCfg.specs) == "table" and specKey and siCfg.specs[specKey] or nil
    local values = {}
    if type(trackable) == "table" then
        for i = 1, #trackable do
            local info = trackable[i]
            local key = info and info.name
            if key and (info.custom ~= true or (type(specCfg) == "table" and specCfg[key] ~= nil)) then
                local icon = info.icon
                if not icon and type(si.GetAuraIcon) == "function" then
                    icon = si.GetAuraIcon(specKey, key)
                end
                values[#values + 1] = { value = key, text = info.display or key, icon = icon }
            end
        end
    end
    if #values == 0 then values[1] = { value = "", text = "No spells for current spec", disabled = true } end
    return values
end
-- The aura picker's choices (SpellAuraValues) without building its list:
-- whether wanted is one of them, and the first one (nil when there is none).
-- The preview asks for the current aura several times per repaint.
local function ScanSpellAuras(kind, specKey, wanted)
    local gf = GF()
    local si = gf and gf.SpellIndicators
    local trackable = specKey and si and si.TrackableAuras and si.TrackableAuras[specKey]
    local siCfg = SpellIndicators(kind)
    local specCfg = type(siCfg.specs) == "table" and specKey and siCfg.specs[specKey] or nil
    local first
    if type(trackable) == "table" then
        for i = 1, #trackable do
            local info = trackable[i]
            local key = info and info.name
            if key and (info.custom ~= true or (type(specCfg) == "table" and specCfg[key] ~= nil)) then
                if key == wanted then return true, first or key end
                first = first or key
            end
        end
    end
    return false, first
end
local function SpellSelectionKey(kind, specKey)
    return tostring(kind or "") .. "\030" .. tostring(specKey or "")
end
local function SetCurrentSpellAura(kind, auraName, specKey)
    M.gfSpellIndicatorSelection = M.gfSpellIndicatorSelection or {}
    specKey = specKey or EffectiveSpellSpec(kind)
    if specKey then M.gfSpellIndicatorSelection[SpellSelectionKey(kind, specKey)] = auraName or "" end
    M.gfSpellIndicatorSelection[kind] = auraName or ""
end
local function ClearCurrentSpellAura(kind, specKey)
    M.gfSpellIndicatorSelection = M.gfSpellIndicatorSelection or {}
    specKey = specKey or EffectiveSpellSpec(kind)
    if specKey then M.gfSpellIndicatorSelection[SpellSelectionKey(kind, specKey)] = nil end
    M.gfSpellIndicatorSelection[kind] = nil
end
local function CurrentSpellAura(kind)
    M.gfSpellIndicatorSelection = M.gfSpellIndicatorSelection or {}
    local specKey = EffectiveSpellSpec(kind)
    local selected = specKey and M.gfSpellIndicatorSelection[SpellSelectionKey(kind, specKey)] or nil
    if selected == nil and not specKey then selected = M.gfSpellIndicatorSelection[kind] end
    -- An empty picker offers the single "" placeholder row.
    local found, first = ScanSpellAuras(kind, specKey, selected)
    if found or (first == nil and selected == "") then
        if specKey then M.gfSpellIndicatorSelection[SpellSelectionKey(kind, specKey)] = selected end
        return selected
    end
    selected = first or ""
    if specKey then M.gfSpellIndicatorSelection[SpellSelectionKey(kind, specKey)] = selected end
    M.gfSpellIndicatorSelection[kind] = selected
    return selected
end
-- Tile and inspector reads share the registry defaults without saving the
-- entire spec. Only a write may materialize an editable copy of an aura.
local DISABLED = { enabled = false }
local function SpellConfigFor(kind, specKey, auraName, create)
    if not (specKey and auraName and auraName ~= "") then return nil end
    local cfg = SpellIndicators(kind)
    local spec = cfg.specs[specKey]
    local saved = spec and spec[auraName]
    local gf = GF()
    local registry = gf and gf.SpellIndicators
    local defaults = registry and registry.SpecDefaults and registry.SpecDefaults[specKey]
    local base = defaults and defaults[auraName]
    if type(saved) == "table" then
        -- A legacy record can override just one field. An explicit false
        -- suppresses the built-in placement or highlight and must survive.
        if not base or not (saved.placed == nil and base.placed or saved.frame == nil and base.frame
            or saved.onlyOwn == nil and base.onlyOwn ~= nil) then return saved end
        local entry = saved
        if not create then
            entry = {}
            for key, value in pairs(saved) do entry[key] = value end
        end
        if entry.placed == nil and base.placed then entry.placed = create and M.DeepCopy(base.placed) or base.placed end
        if entry.frame == nil and base.frame then entry.frame = create and M.DeepCopy(base.frame) or base.frame end
        if entry.onlyOwn == nil then entry.onlyOwn = base.onlyOwn end
        return entry
    end
    if not create then return saved == false and DISABLED or base end
    local entry
    if registry and type(registry.MaterializeAuraConfig) == "function" then
        entry = registry.MaterializeAuraConfig(cfg, specKey, auraName)
    else
        if not spec then spec = {} cfg.specs[specKey] = spec end
        entry = base and M.DeepCopy(base) or { enabled = true, onlyOwn = true }
        spec[auraName] = entry
    end
    if saved == false then entry.enabled = false end
    return entry
end
local function CurrentSpellConfig(kind, create)
    local specKey, auraName = EffectiveSpellSpec(kind), CurrentSpellAura(kind)
    if not (specKey and auraName and auraName ~= "") then return nil end
    return SpellConfigFor(kind, specKey, auraName, create), specKey, auraName
end
local function PlacedConfig(kind, create)
    local cfg = CurrentSpellConfig(kind, create)
    if not cfg then return nil end
    if create and type(cfg.placed) ~= "table" then cfg.placed = { type = "icon", anchor = "TOPLEFT", x = 0, y = 0, size = 18, showCooldownSwipe = true } end
    return cfg.placed
end
local function FrameEffectConfig(kind, create)
    local cfg = CurrentSpellConfig(kind, create)
    if not cfg then return nil end
    if create and type(cfg.frame) ~= "table" then cfg.frame = { type = "none", layer = 0, strata = "AUTO" } end
    return cfg.frame
end
local function CICategoryValues()
    local gf = GF()
    if gf and type(gf.CI_CATEGORIES) == "table" then return gf.CI_CATEGORIES end
    return VT("none", "None", "dispel", "Dispellable", "aggro", "Aggro/Threat", "custom", "Custom Spell")
end
local function CIFilterValues()
    local gf = GF()
    if gf and type(gf.CI_CUSTOM_FILTERS) == "table" then return gf.CI_CUSTOM_FILTERS end
    return VT(
        "HELPFUL|PLAYER", "Buff (cast by me)", "HELPFUL", "Buff (any caster)",
        "HARMFUL|PLAYER", "Debuff (cast by me)", "HARMFUL", "Debuff (any caster)")
end
local function CIModeValues()
    local gf = GF()
    if gf and type(gf.CI_CUSTOM_MODES) == "table" then return gf.CI_CUSTOM_MODES end
    return VT("present", "Show when present", "missing", "Show when missing")
end
local function CurrentCISlot()
    if not M.gfCornerSlotSelection then M.SetMenuStateValue("gfCornerSlotSelection", "TL") end
    for i = 1, #CI_SLOT_VALUES do
        if CI_SLOT_VALUES[i].value == M.gfCornerSlotSelection then return M.gfCornerSlotSelection end
    end
    M.SetMenuStateValue("gfCornerSlotSelection", "TL")
    return "TL"
end
local function CICustomConfig(kind, slot, create)
    local conf = Conf(kind)
    local key = "ciCustom" .. (slot or CurrentCISlot())
    if create and type(conf[key]) ~= "table" then conf[key] = { spells = "", mode = "present", filter = "HELPFUL|PLAYER", r = 0.40, g = 1.00, b = 0.40 } end
    return type(conf[key]) == "table" and conf[key] or nil
end
M.Assign(GroupPage, {
    AuraGroup = AuraGroup,
    AurasRoot = AurasRoot,
    SpellIndicators = SpellIndicators,
    IconStyleValues = IconStyleValues,
    CurrentGFStatusSpec = CurrentGFStatusSpec,
    QueueSpellIndicators = QueueSpellIndicators,
    SpellSpecValues = SpellSpecValues,
    SpellTrackedSpecValues = SpellTrackedSpecValues,
    IsAllSpecsSpellSpec = IsAllSpecsSpellSpec,
    CurrentSpellMultiSpec = CurrentSpellMultiSpec,
    EffectiveSpellSpec = EffectiveSpellSpec,
    SpellAuraValues = SpellAuraValues,
    SpellSelectionKey = SpellSelectionKey,
    SetCurrentSpellAura = SetCurrentSpellAura,
    ClearCurrentSpellAura = ClearCurrentSpellAura,
    CurrentSpellAura = CurrentSpellAura,
    SpellConfigFor = SpellConfigFor,
    CurrentSpellConfig = CurrentSpellConfig,
    PlacedConfig = PlacedConfig,
    FrameEffectConfig = FrameEffectConfig,
    CICategoryValues = CICategoryValues,
    CIFilterValues = CIFilterValues,
    CIModeValues = CIModeValues,
    CurrentCISlot = CurrentCISlot,
    CICustomConfig = CICustomConfig,
})
