-- GroupIndicators: the spell indicator model (selection reads, custom buff writes and the tile order) the spell
-- workspace shares.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.GroupIndicatorsParts
local CUSTOM_BUFF_LIMIT = Parts.CUSTOM_BUFF_LIMIT
local ClearCurrentSpellAura = Parts.ClearCurrentSpellAura
local Conf = Parts.Conf
local CurrentSpellAura = Parts.CurrentSpellAura
local CurrentSpellConfig = Parts.CurrentSpellConfig
local CustomBuffInfo = Parts.CustomBuffInfo
local CustomBuffSpellID = Parts.CustomBuffSpellID
local CustomBuffSpellIDListText = Parts.CustomBuffSpellIDListText
local CustomBuffSpellIDs = Parts.CustomBuffSpellIDs
local DefaultCustomBuffPlaced = Parts.DefaultCustomBuffPlaced
local EffectiveSpellSpec = Parts.EffectiveSpellSpec
local GF = Parts.GF
local IsCustomBuffEntry = Parts.IsCustomBuffEntry
local QueueSpellIndicators = Parts.QueueSpellIndicators
local RefreshGFPreview = Parts.RefreshGFPreview
local SetCurrentSpellAura = Parts.SetCurrentSpellAura
local SpellIndicators = Parts.SpellIndicators
local WHITE_RGB = Parts.WHITE_RGB
local max = Parts.max
local min = Parts.min

local function SpellIndicatorRuntime()
    local gf = GF()
    return gf and gf.SpellIndicators
end
local function EnsureSpellDefaults(kind, specKey)
    local runtime = SpellIndicatorRuntime()
    if runtime and type(runtime.EnsureSpecConfig) == "function" and specKey then
        runtime.EnsureSpecConfig(SpellIndicators(kind), specKey)
    end
end
local function CurrentAuraInfo(kind)
    local runtime, specKey, auraName = SpellIndicatorRuntime(), EffectiveSpellSpec(kind), CurrentSpellAura(kind)
    local trackable = specKey and runtime and runtime.TrackableAuras and runtime.TrackableAuras[specKey]
    for i = 1, type(trackable) == "table" and #trackable or 0 do
        if trackable[i] and trackable[i].name == auraName then return trackable[i], specKey, auraName end
    end
    return nil, specKey, auraName
end
local function CurrentSpellIsExternalDefensive(kind)
    local cfg, specKey, auraName = CurrentSpellConfig(kind, false)
    local runtime = SpellIndicatorRuntime()
    return runtime and type(runtime.IsExternalDefensiveAura) == "function"
        and runtime.IsExternalDefensiveAura(specKey, auraName, cfg) == true
end
local function ExternalAutoBlacklistActive(kind)
    local conf = Conf(kind)
    local root = type(conf and conf.auras) == "table" and conf.auras or nil
    local externals = root and type(root.externals) == "table" and root.externals or {}
    return (root == nil or root.enabled ~= false)
        and externals.enabled ~= false
        and (tonumber(externals.max) or 2) > 0
        and externals.autoBlacklistBuffs ~= false
end
local function CurrentAuraColor(kind)
    local info = CurrentAuraInfo(kind)
    return (info and info.color) or WHITE_RGB
end
local function TrackableSpellID(runtime, specKey, info)
    if type(info) ~= "table" then return nil end
    local id = CustomBuffSpellID(info.spellID or info.spellId or info.id)
    if id then return id end
    local auraName = info.name
    for _, registry in ipairs({ runtime and runtime.SpellIDs, runtime and runtime.SecretSpellIDs }) do
        id = registry and registry[specKey] and CustomBuffSpellID(registry[specKey][auraName])
        if id then return id end
    end
    return CustomBuffSpellID(auraName)
end
local function CustomEntryMatches(auraName, entry, spellIDs)
    if type(entry) == "table" and type(entry.spells) == "string" then
        local ids = CustomBuffSpellIDs(entry.spells)
        for i = 1, ids and #ids or 0 do
            for j = 1, #spellIDs do if ids[i] == spellIDs[j] then return true end end
        end
        return false
    end
    local keyID = CustomBuffSpellID(auraName)
    local savedID = type(entry) == "table" and CustomBuffSpellID(entry.spellID or entry.spellId or entry.id)
    for i = 1, #spellIDs do
        if spellIDs[i] == keyID or spellIDs[i] == savedID then return true end
    end
    return false
end
local function ExistingAuraForSpellIDs(runtime, specKey, spellIDs, specCfg)
    if type(spellIDs) ~= "table" then return nil end
    for auraName, entry in pairs(type(specCfg) == "table" and specCfg or {}) do
        if IsCustomBuffEntry(auraName, entry) and CustomEntryMatches(auraName, entry, spellIDs) then return auraName end
    end
    local trackable = specKey and runtime and runtime.TrackableAuras and runtime.TrackableAuras[specKey]
    local altIDs = runtime and runtime.AltSpellIDs and runtime.AltSpellIDs[specKey]
    for i = 1, type(trackable) == "table" and #trackable or 0 do
        local info = trackable[i]
        local name = info and info.name
        -- Custom trackables describe the icon key. Its saved IDs were checked above.
        if name and name ~= "" and info.custom ~= true then
            local id = TrackableSpellID(runtime, specKey, info)
            for j = 1, #spellIDs do
                local entered = spellIDs[j]
                if id == entered or (altIDs and altIDs[entered] == name) then return name end
            end
        end
    end
    -- Existing profiles can style both IDs separately. Prefer all explicit matches before resolving aliases.
    if type(specCfg) ~= "table" or not runtime or not next(runtime.AuraSpellIDAliases) then return end
    local resolved = {}
    local addIDs = GF().AddSpellIndicatorAuraSpellIDs
    for auraName, entry in pairs(specCfg) do
        if type(entry) == "table" and entry.custom == true then
            addIDs(resolved, nil, runtime, specKey, auraName, entry)
            for i = 1, #spellIDs do
                if resolved[spellIDs[i]] then return auraName end
            end
        end
    end
end
local function CountCustomBuffs(specCfg)
    local count = 0
    for auraName, entry in pairs(type(specCfg) == "table" and specCfg or {}) do
        if IsCustomBuffEntry(auraName, entry) then count = count + 1 end
    end
    return count
end
local function SpellFeedback(text, kind)
    if M.ShowStatusFeedback then M.ShowStatusFeedback(text, kind, 3) end
end
local function RefreshSpellPage(refreshPage)
    RefreshGFPreview()
    if refreshPage then refreshPage() end
end
local function SelectExistingBuff(refreshPage, kind, specKey, spellIDs, specCfg, destination)
    local existingAura = ExistingAuraForSpellIDs(SpellIndicatorRuntime(), specKey, spellIDs, specCfg)
    -- A removed ID can still own the destination key. Never replace its saved icon.
    if not existingAura and not (destination and specCfg and specCfg[destination] ~= nil) then return false end
    SetCurrentSpellAura(kind, existingAura or destination, specKey)
    if existingAura then
        SpellFeedback("Buff already exists; selected existing icon.", "info")
    else
        SpellFeedback("No IDs added. Edit Aura Spell IDs on the selected icon.", "info")
    end
    RefreshSpellPage(refreshPage)
    return true
end
local function AddCustomBuffResolved(refreshPage, kind, specKey, spellIDs)
    local spellID = spellIDs and spellIDs[1]
    if not spellID then
        SpellFeedback("Enter a valid buff Spell ID, link, or name.", "error")
        return false
    end
    if not specKey then
        SpellFeedback("No spell-indicator spec selected.", "error")
        return false
    end
    local key, cfg = tostring(spellID), SpellIndicators(kind)
    local specCfg = cfg.specs[specKey]
    if SelectExistingBuff(refreshPage, kind, specKey, spellIDs, specCfg, key) then return true end
    local customCount = CountCustomBuffs(specCfg)
    if customCount >= CUSTOM_BUFF_LIMIT then
        SpellFeedback("Custom buff limit reached.", "error")
        return false
    end
    local display, icon = CustomBuffInfo(spellID)
    local spellIDListText = CustomBuffSpellIDListText(spellIDs)
    local function ApplyCustomBuff()
        if not specCfg then specCfg = {} cfg.specs[specKey] = specCfg end
        specCfg[key] = {
            enabled = true, onlyOwn = false, custom = true, spellID = spellID, spells = spellIDListText,
            display = display, icon = icon, placed = DefaultCustomBuffPlaced(customCount + 1),
        }
        SetCurrentSpellAura(kind, key)
        QueueSpellIndicators(kind)
    end
    M.RunWithHistory("Add Custom Buff", "group:spellCustomAdd:" .. tostring(kind) .. ":" .. tostring(specKey) .. ":" .. key, ApplyCustomBuff)
    RefreshSpellPage(refreshPage)
    return true
end
local function RemoveCustomBuff(refreshPage, kind, specKey, auraName)
    if not (kind and specKey and auraName and auraName ~= "") then return false end
    local cfg = SpellIndicators(kind)
    local specCfg = type(cfg.specs) == "table" and cfg.specs[specKey]
    local entry = type(specCfg) == "table" and specCfg[auraName]
    if not IsCustomBuffEntry(auraName, entry) then return false end
    local function ApplyRemove()
        specCfg[auraName] = nil
        local order = cfg.sortOrder and cfg.sortOrder[specKey]
        for i = type(order) == "table" and #order or 0, 1, -1 do if order[i] == auraName then table.remove(order, i) end end
        if CurrentSpellAura(kind) == auraName then ClearCurrentSpellAura(kind, specKey) end
        QueueSpellIndicators(kind)
    end
    M.RunWithHistory("Remove Custom Buff", "group:spellCustomRemove:" .. tostring(kind) .. ":" .. tostring(specKey) .. ":" .. tostring(auraName), ApplyRemove)
    RefreshSpellPage(refreshPage)
    return true
end

local function EnsureSpellSortOrder(siCfg, specKey, trackable)
    siCfg.sortOrder = siCfg.sortOrder or {}
    if type(siCfg.sortOrder[specKey]) ~= "table" then
        local order = {}
        for i = 1, #(trackable or {}) do order[#order + 1] = trackable[i].name end
        siCfg.sortOrder[specKey] = order
    end
    local order, seen, byIndex, indices = siCfg.sortOrder[specKey], {}, {}, {}
    for index, name in pairs(order) do
        if type(index) == "number" and index >= 1 and index % 1 == 0 then
            indices[#indices + 1] = index
            if type(name) == "string" and name ~= "" then byIndex[index] = name end
        end
    end
    table.sort(indices)
    for i = 1, #indices do order[indices[i]] = nil end
    local compact = 0
    for i = 1, #indices do
        local name = byIndex[indices[i]]
        if name then
            compact = compact + 1
            order[compact], seen[name] = name, true
        end
    end
    for i = 1, #(trackable or {}) do
        local name = trackable[i] and trackable[i].name
        if name and not seen[name] then order[#order + 1], seen[name] = name, true end
    end
    return order
end
local function OrderedTrackable(runtime, siCfg, specKey)
    local source = runtime and runtime.TrackableAuras and runtime.TrackableAuras[specKey]
    if type(source) ~= "table" then return nil end
    local specCfg = type(siCfg.specs) == "table" and siCfg.specs[specKey]
    local trackable = {}
    for i = 1, #source do
        local info = source[i]
        if info and (info.custom ~= true or (type(specCfg) == "table" and specCfg[info.name] ~= nil)) then trackable[#trackable + 1] = info end
    end
    local order = siCfg.sortOrder and siCfg.sortOrder[specKey]
    if type(order) ~= "table" or #order == 0 then return trackable end
    local byName, result = {}, {}
    for i = 1, #trackable do byName[trackable[i].name] = trackable[i] end
    for i = 1, #order do
        local info = byName[order[i]]
        if info then result[#result + 1], byName[order[i]] = info, nil end
    end
    for i = 1, #trackable do if byName[trackable[i].name] then result[#result + 1] = trackable[i] end end
    return result
end
local function InsertSpellAt(siCfg, specKey, trackable, auraName, targetSlot)
    local order = EnsureSpellSortOrder(siCfg, specKey, trackable)
    local from
    for i = 1, #order do
        if order[i] == auraName then
            from = i
            break
        end
    end
    if not from then return end
    -- The slot counts shown tiles; the order may also keep names no tile shows, so land beside the tile in that slot.
    local shown = trackable or {}
    local anchor = shown[max(1, min(#shown, tonumber(targetSlot) or 1))]
    anchor = anchor and anchor.name
    if not anchor or anchor == auraName then return end
    local to
    for i = 1, #order do
        if order[i] == anchor then to = i break end
    end
    -- Up: before the anchor; down: after it, which after the removal is the same index.
    table.remove(order, from)
    table.insert(order, to, auraName)
end

-- Explicit load-time exports for the following responsibility modules.
Parts.AddCustomBuffResolved = AddCustomBuffResolved
Parts.CountCustomBuffs = CountCustomBuffs
Parts.CurrentAuraColor = CurrentAuraColor
Parts.CurrentSpellIsExternalDefensive = CurrentSpellIsExternalDefensive
Parts.EnsureSpellDefaults = EnsureSpellDefaults
Parts.ExternalAutoBlacklistActive = ExternalAutoBlacklistActive
Parts.InsertSpellAt = InsertSpellAt
Parts.OrderedTrackable = OrderedTrackable
Parts.RemoveCustomBuff = RemoveCustomBuff
Parts.SelectExistingBuff = SelectExistingBuff
Parts.SpellConfigFor = M.GroupPage.SpellConfigFor
Parts.SpellIndicatorRuntime = SpellIndicatorRuntime
