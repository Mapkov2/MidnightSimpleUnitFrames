-- Unit aura filter scopes and blacklist editing/live menu inspection.
-- Rule inheritance is independent of visual inheritance. Writes retain the
-- established scope fanout; blacklist reads never become live render work.
-- Live menu inspection keeps the existing secret-value and access guards.
local _, MSUF = ...
local Factories = MSUF.Auras3MenuModelFactories

local function ClearBlacklistList(list)
    if type(list) ~= "table" then return end
    list.spells = {}
    list.rankFamilySpellIDs = nil
end

function Factories.Filters(A3, Model, Schema, Common, Storage)
    local type = type
    local tonumber = tonumber
    local tostring = tostring
    local pairs = pairs
    local table_sort = table.sort
    local C_Spell = C_Spell

    local DEFAULT_SHARED = Schema.DEFAULT_SHARED
    local ClampNumber = Common.ClampNumber
    local AddBlacklistSpellToList = Common.AddBlacklistSpellToList
    local DeepCopy = Common.DeepCopy
    local EachRuntimeUnit = Common.EachRuntimeUnit
    local NormalizeKind = Common.NormalizeKind
    local NormalizeScope = Common.NormalizeScope
    local Round = Common.Round
    local RuntimeUnit = Common.RuntimeUnit
    local SpellIDFromInput = Common.SpellIDFromInput
    local SpellInfo = Common.SpellInfo
    local SpellIDText = Common.SpellIDText
    local UnresolvedSpellText = Common.UnresolvedSpellText
    local DefaultsIntoOnce = Storage.DefaultsIntoOnce
    local PerUnit = Storage.PerUnit

    --- Filter scopes are independent from visual layout scopes. A unit can share
    --- its icon positions while overriding aura rules, so reads/writes go through
    --- EnsureScopeFilters rather than the layout helpers above.
    local function EnsureRuntimeFilters(auras, shared, unit, create)
        local pu = PerUnit(auras, unit, create)
        if not pu then return DEFAULT_SHARED.filters end
        if create then pu.overrideFilters = true end
        if type(pu.filters) ~= "table" then
            if not create then return DEFAULT_SHARED.filters end
            pu.filters = {}
        end
        -- The menu schema adds nonPlayer to the factory lane. Preparing history must leave that optional key absent.
        local debuffs = pu.filters.debuffs
        local sparse = type(debuffs) ~= "table" or debuffs.nonPlayer == nil
        DefaultsIntoOnce(pu.filters, DEFAULT_SHARED.filters)
        if sparse then pu.filters.debuffs.nonPlayer = nil end
        return pu.filters
    end

    local function EnsureScopeFilters(scope, create)
        local auras, shared = Model.EnsureDB()
        scope = NormalizeScope(scope)
        if scope == "shared" then
            DefaultsIntoOnce(shared.filters, DEFAULT_SHARED.filters)
            return shared.filters
        end
        return EnsureRuntimeFilters(auras, shared, RuntimeUnit(scope), create)
    end

    local function ForEachScopeFilters(scope, create, callback)
        if type(callback) ~= "function" then return end
        local auras, shared = Model.EnsureDB()
        scope = NormalizeScope(scope)
        if scope == "shared" then
            DefaultsIntoOnce(shared.filters, DEFAULT_SHARED.filters)
            callback(shared.filters, true, shared)
            return
        end
        EachRuntimeUnit(scope, function(runtimeUnit)
            callback(EnsureRuntimeFilters(auras, shared, runtimeUnit, create), false, shared)
        end)
    end

    function Model.ReadFilter(scope, kind, key, defaultValue)
        local filters = EnsureScopeFilters(scope, false)
        kind = NormalizeKind(kind)
        local tableKey = kind == "buff" and "buffs" or "debuffs"
        local group = filters and filters[tableKey]
        if type(group) ~= "table" then return defaultValue end
        local value = group[key]
        if key == "exclusive" and value == "important" then return "none" end
        if value ~= nil then return value end
        return defaultValue
    end

    function Model.WriteFilter(scope, kind, key, value)
        kind = NormalizeKind(kind)
        local tableKey = kind == "buff" and "buffs" or "debuffs"
        if key == "exclusive" and value == "important" then value = "none" end
        ForEachScopeFilters(scope, true, function(filters)
            if type(filters) ~= "table" then return end
            if type(filters[tableKey]) ~= "table" then filters[tableKey] = {} end
            local lane = filters[tableKey]
            if key == "nonPlayer" or key == "highlights" then
                lane[key] = MSUF.ProfileFields.SwitchValue(lane, key, value, false)
            else
                lane[key] = value
            end
        end)
    end

    function Model.LaneFiltersEnabled(scope, kind)
        local filters = EnsureScopeFilters(scope, false)
        kind = NormalizeKind(kind)
        local tableKey = kind == "buff" and "buffs" or "debuffs"
        local lane = type(filters) == "table" and filters[tableKey] or nil
        return type(lane) ~= "table" or lane.enabled ~= false
    end

    function Model.SetLaneFiltersEnabled(scope, kind, enabled)
        kind = NormalizeKind(kind)
        local tableKey = kind == "buff" and "buffs" or "debuffs"
        ForEachScopeFilters(scope, true, function(filters)
            if type(filters) ~= "table" then return end
            if type(filters[tableKey]) ~= "table" then filters[tableKey] = {} end
            filters[tableKey].enabled = enabled == true
        end)
    end

    --- Blacklists remain saved in human-editable form. The 12.1 native runtime does
    --- not rebuild blacklist tables during aura display updates.
    local function BlacklistLane(root, kind, create)
        if type(root) ~= "table" then return nil end
        if kind ~= "buff" and kind ~= "debuff" then
            if type(root.spells) ~= "table" and create then root.spells = {} end
            return root
        end
        local key = kind == "buff" and "buffs" or "debuffs"
        if type(root[key]) ~= "table" and create then
            root[key] = { spells = DeepCopy(type(root.spells) == "table" and root.spells or {}) }
        end
        local lane = root[key]
        if type(lane) == "table" and type(lane.spells) ~= "table" and create then lane.spells = {} end
        return lane
    end

    local function EnsureRuntimeBlacklist(auras, runtimeUnit, create, kind)
        local pu = PerUnit(auras, runtimeUnit, create)
        if not pu then return nil end
        -- A read writes nothing: on Classic overrideBlacklist picks the frame's list over the shared one (Compile's EffectiveTables).
        if not create then
            local root = type(pu.blacklist) == "table" and pu.blacklist or nil
            local lane = BlacklistLane(root, kind, false)
            -- A lane not made yet starts as a copy of the list's old spells (BlacklistLane).
            if root and not lane then return { spells = type(root.spells) == "table" and root.spells or {} } end
            return lane
        end
        pu.overrideBlacklist = true -- retained only for old profile/import compatibility
        if type(pu.blacklist) ~= "table" then pu.blacklist = { spells = {} } end
        if type(pu.blacklist.spells) ~= "table" then pu.blacklist.spells = {} end
        return BlacklistLane(pu.blacklist, kind, create) or BlacklistLane(pu.blacklist, kind, true)
    end

    local function EnsureBlacklist(scope, create, kind)
        local auras = Model.EnsureDB()
        scope = NormalizeScope(scope)
        if scope == "shared" then return nil end
        return EnsureRuntimeBlacklist(auras, RuntimeUnit(scope), create, kind)
    end

    local function ForEachFrameBlacklist(scope, create, kind, callback)
        scope = NormalizeScope(scope)
        if scope == "shared" or type(callback) ~= "function" then return end
        local auras = Model.EnsureDB()
        EachRuntimeUnit(scope, function(runtimeUnit)
            local owner = PerUnit(auras, runtimeUnit, false)
            local root = owner and owner.blacklist
            local override = owner and owner.overrideBlacklist
            local key = kind == "buff" and "buffs" or kind == "debuff" and "debuffs"
            local newLane = key and type(root) == "table" and not root[key] and key
            local list = EnsureRuntimeBlacklist(auras, runtimeUnit, create, kind)
            callback(list, runtimeUnit, root == nil, PerUnit(auras, runtimeUnit, false), override, newLane)
        end)
    end

    --- Expose the manual-entry resolver so blacklist UIs can inspect what an
    --- input resolves to (a typed name resolves to the player's cast SpellID,
    --- which is not always the SpellID of the aura left on the unit).
    function Model.ResolveSpellInputID(value)
        return SpellIDFromInput(value)
    end

    local function LiveAuraSecretHelpers()
        local Secrets = type(MSUF.Secrets) == "table" and MSUF.Secrets or nil
        local SafeNumber = Secrets and Secrets.SafeNumber or tonumber
        local NotSecret = Secrets and Secrets.NotSecret
        return SafeNumber, NotSecret, Secrets
    end

    --- Tainted aura queries hard-error under Blizzard's addon restrictions. The
    --- observed denial contexts are encounters, Mythic+ (challenge restrictions),
    --- PvP matches, and instanced combat while aura secrecy is active; plain
    --- open-world combat keeps the query callable with per-field secrets.
    local function LiveAuraAccessRestricted()
        local IsEncounterInProgress = IsEncounterInProgress
        if type(IsEncounterInProgress) == "function" and IsEncounterInProgress() then return true end
        local ChallengeMode = C_ChallengeMode
        if type(ChallengeMode) == "table" and type(ChallengeMode.IsChallengeModeActive) == "function"
            and ChallengeMode.IsChallengeModeActive() then return true end
        local PartyInfo = C_PartyInfo
        if type(PartyInfo) == "table" and type(PartyInfo.ChallengeModeRestrictionsActive) == "function"
            and PartyInfo.ChallengeModeRestrictionsActive() then return true end
        local PvP = C_PvP
        if type(PvP) == "table" and type(PvP.IsMatchActive) == "function"
            and PvP.IsMatchActive() then return true end
        local SecretsAPI = C_Secrets
        if type(SecretsAPI) == "table" and type(SecretsAPI.ShouldAurasBeSecret) == "function"
            and SecretsAPI.ShouldAurasBeSecret() == true then
            local IsInInstance = IsInInstance
            if type(IsInInstance) == "function" then
                local inInstance = IsInInstance()
                if inInstance == true or inInstance == 1 then return true end
            end
        end
        return false
    end

    --- Walk every readable aura on the live unit(s) behind a menu scope. Secret
    --- aura fields are the callback's problem to skip; this only guards the unit
    --- and API surface. Returns walked, accessBlockedCount (non-zero when the
    --- restricted context above forbids querying at all); the callback may
    --- return false to stop the walk early.
    local function ForEachLiveUnitAura(scope, kind, callback)
        local CUA = C_UnitAuras
        local UnitExists = UnitExists
        if type(UnitExists) ~= "function" or type(CUA) ~= "table" then return false, 0 end
        local GetByIndex = type(CUA.GetAuraDataByIndex) == "function" and CUA.GetAuraDataByIndex or nil
        if not GetByIndex then return false, 0 end
        scope = NormalizeScope(scope)
        if scope == "shared" then return false, 0 end
        if LiveAuraAccessRestricted() then return false, 1 end
        local _, _, Secrets = LiveAuraSecretHelpers()
        local UnitThere = Secrets and Secrets.UnitExistsPlain
        local filter = NormalizeKind(kind) == "debuff" and "HARMFUL" or "HELPFUL"
        local stop = false
        EachRuntimeUnit(scope, function(runtimeUnit)
            if stop or not UnitThere(runtimeUnit) then return end
            for i = 1, 80 do
                local aura = GetByIndex(runtimeUnit, i, filter)
                if type(aura) ~= "table" then break end
                if callback(aura) == false then stop = true return end
            end
        end)
        return true, 0
    end

    --- Coldpath check for the manual blacklist inputs: report whether the entered
    --- SpellID is visible on the live unit right now, or whether only a same-named
    --- aura with a different SpellID is (the cast-ID vs aura-ID trap). Secret aura
    --- fields are skipped, never compared; unreadable data yields no verdict.
    function Model.FindLiveBlacklistAura(scope, spellID, kind)
        spellID = tonumber(spellID)
        if not spellID then return nil end
        local SafeNumber, NotSecret = LiveAuraSecretHelpers()
        local wantedName
        if C_Spell and type(C_Spell.GetSpellInfo) == "function" then
            local info = C_Spell.GetSpellInfo(spellID)
            if type(info) == "table" and type(info.name) == "string" and info.name ~= "" then
                wantedName = info.name
            end
        end
        local active, suggestion
        local walked = ForEachLiveUnitAura(scope, kind, function(aura)
            local auraID = SafeNumber(aura.spellId)
            if not auraID then return end
            if auraID == spellID then active = true return false end
            if wantedName and not suggestion then
                local auraName = aura.name
                if NotSecret(auraName) and type(auraName) == "string" and auraName == wantedName then
                    suggestion = { spellID = auraID, name = auraName }
                end
            end
        end)
        if not walked then return nil end
        if active then return { status = "active", spellID = spellID, name = wantedName } end
        if suggestion then
            return { status = "mismatch", spellID = spellID, name = wantedName,
                suggestID = suggestion.spellID, suggestName = suggestion.name }
        end
        return nil
    end

    --- Values list for the live-aura blacklist dropdown: every aura whose SpellID
    --- is readable on the unit(s) right now, carrying the exact ID the aura uses.
    --- Auras with secret IDs cannot be listed (and could not be matched anyway).
    function Model.LiveBlacklistAuraValues(scope, kind)
        local values = {}
        local SafeNumber, NotSecret = LiveAuraSecretHelpers()
        local seen = {}
        local unreadable = 0
        local _, secretSkipped = ForEachLiveUnitAura(scope, kind, function(aura)
            local auraID = SafeNumber(aura.spellId)
            if not auraID then unreadable = unreadable + 1 return end
            if seen[auraID] then return end
            seen[auraID] = true
            local name = aura.name
            if not (NotSecret(name) and type(name) == "string" and name ~= "") then name = nil end
            local icon = aura.icon
            if not (NotSecret(icon) and (type(icon) == "number" or type(icon) == "string")) then icon = nil end
            if not name or not icon then
                local _, staticName, staticIcon = SpellInfo(auraID)
                name = name or staticName
                icon = icon or staticIcon
            end
            local text = SpellIDText(name, auraID)
            values[#values + 1] = { value = auraID, text = text, name = name, icon = icon }
        end)
        table_sort(values, function(a, b) return tostring(a.text) < tostring(b.text) end)
        -- The second return reports auras hidden by secret data (secret index or
        -- secret SpellID), so scan UIs can say "hidden" instead of under-counting.
        -- The third reports that Blizzard denies aura access entirely right now:
        -- under restrictions every index probes secret, so nothing is readable.
        unreadable = unreadable + (tonumber(secretSkipped) or 0)
        return values, unreadable, (#values == 0 and (tonumber(secretSkipped) or 0) > 0)
    end

    -- Only the native filter accepts spell IDs stored as values.
    local ImportedSpellID = A3.SpellIndicators and A3.SpellIndicators.ImportedSpellID
    local function ListedSpell(key, enabled)
        if enabled == true then return SpellIDFromInput(key) or key end
        if enabled and ImportedSpellID then return ImportedSpellID(key, enabled) end
    end

    function Model.AddBlacklistSpell(scope, value, kind, preset)
        local spellID = SpellIDFromInput(value)
        if not spellID then return false end
        value = tostring(spellID)
        local changed = false
        ForEachFrameBlacklist(scope, true, kind, function(list)
            local spells = ImportedSpellID and type(list) == "table" and list.spells
            if type(spells) == "table" and spells[value] ~= nil and spells[value] ~= true then
                -- An imported decimal key can hold another spell or a disabled record.
                for stored, enabled in pairs(spells) do
                    if ListedSpell(stored, enabled) == spellID then return end
                end
                spells[#spells + 1] = spellID
                changed = true
            else
                changed = AddBlacklistSpellToList(list, value, preset) or changed
            end
        end)
        return changed
    end

    function Model.ReadBlacklistHidePermanent(scope, kind)
        local list = EnsureBlacklist(scope, false, kind)
        return type(list) == "table" and list.hidePermanent == true
    end

    -- Only discard a list created for this switch. A spell or a second filter added between clicks keeps the list.
    local temporaryLists = setmetatable({}, { __mode = "k" })
    local temporaryLanes = setmetatable({}, { __mode = "k" })
    local function EmptyLane(lane)
        for field, value in pairs(lane) do
            if field ~= "spells" or type(value) ~= "table" or next(value) then return false end
        end
        return true
    end
    local function EmptyBlacklist(root)
        for key, lane in pairs(root) do
            if key == "spells" then
                if next(lane) then return false end
            elseif (key == "buffs" or key == "debuffs") and type(lane) == "table" then
                if not EmptyLane(lane) then return false end
            else
                return false
            end
        end
        return true
    end

    function Model.WriteBlacklistHidePermanent(scope, kind, value, prepared)
        local nextValue = value == true
        local changed = false
        ForEachFrameBlacklist(scope, true, kind, function(list, unit, missing, owner, override, newLane)
            if type(list) ~= "table" or not owner then return end
            local root = owner.blacklist
            -- Classic may already have copied a shared list before the first write.
            if prepared and prepared[unit] and EmptyBlacklist(root) then temporaryLists[root] = prepared[unit]
            elseif missing then temporaryLists[root] = { override = override }
            elseif override ~= true and not temporaryLists[root] and EmptyBlacklist(root) then
                temporaryLists[root] = { keep = true, override = override }
            end
            if newLane and not next(list.spells) then temporaryLanes[list] = newLane end
            -- Classic may inherit a legacy hide rule even when the blacklist key is absent.
            local read = MSUF.Client.IsClassic and Model.ReadBlacklistHidePermanent
            local saved = MSUF.ProfileFields.SwitchValue(list, "hidePermanent", nextValue, false, read, unit, kind)
            if list.hidePermanent ~= saved then
                list.hidePermanent = saved
                changed = true
            end
            if saved ~= nil then return end
            local lane, prior = temporaryLanes[list], temporaryLists[root]
            if lane and root[lane] == list and EmptyLane(list) then
                root[lane], temporaryLanes[list] = nil, nil
            end
            if prior and EmptyBlacklist(root) then
                owner.blacklist, owner.overrideBlacklist = prior.keep and root or prior.previous, prior.override
                temporaryLists[root] = nil
            end
        end)
        return changed
    end

    function Model.ReadBlacklistMaxDuration(scope, kind)
        local list = EnsureBlacklist(scope, false, kind)
        return ClampNumber(type(list) == "table" and list.maxDuration, 0, 0, 180)
    end

    function Model.WriteBlacklistMaxDuration(scope, kind, value)
        local nextValue = Round(ClampNumber(value, 0, 0, 180))
        local changed = false
        ForEachFrameBlacklist(scope, true, kind, function(list)
            if type(list) == "table" and (tonumber(list.maxDuration) or 0) ~= nextValue then
                list.maxDuration = nextValue
                changed = true
            end
        end)
        return changed
    end

    function Model.RemoveBlacklistSpell(scope, value, kind)
        local raw = tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
        local spellID = SpellIDFromInput(raw)
        local changed = false
        ForEachFrameBlacklist(scope, true, kind, function(list)
            if type(list) == "table" and type(list.spells) == "table" then
                -- A displayed row can represent multiple saved keys, including spell links.
                local spells, ranks = list.spells, list.rankFamilySpellIDs
                local removed = false
                for stored, enabled in pairs(spells) do
                    local listed = ListedSpell(stored, enabled)
                    if listed ~= nil and (listed == spellID or (not spellID and raw ~= "" and tostring(listed) == raw)) then
                        spells[stored] = nil
                        removed = true
                    end
                end
                if removed then
                    if spellID and type(ranks) == "table" then
                        -- Match Classic ActiveRankFamilyNames so a manual re-add stays exact.
                        for marker, enabled in pairs(ranks) do
                            if enabled == true and tonumber(marker) == spellID then ranks[marker] = nil end
                        end
                    end
                    changed = true
                end
            end
        end)
        return changed
    end

    -- Multiple saved keys or imported values can represent one editable spell.
    local function ListedSpells(scope, kind)
        local list = EnsureBlacklist(scope, false, kind)
        local spells = type(list) == "table" and list.spells
        local listed, count = {}, 0
        if type(spells) ~= "table" then return listed, count end
        for key, enabled in pairs(spells) do
            local spell = ListedSpell(key, enabled)
            if spell ~= nil then
                local value = tostring(spell)
                if listed[value] == nil then listed[value], count = spell, count + 1 end
            end
        end
        return listed, count
    end

    function Model.BlacklistCount(scope, kind)
        local _, count = ListedSpells(scope, kind)
        return count
    end

    function Model.BlacklistEntries(scope, kind)
        local out = {}
        for _, key in pairs((ListedSpells(scope, kind))) do
            local spellID = SpellIDFromInput(key)
            if spellID then
                local id, name, icon = SpellInfo(spellID)
                id = id or spellID
                out[#out + 1] = {
                    value = tostring(id),
                    spellID = id,
                    text = SpellIDText(name, id),
                    icon = icon,
                }
            else
                out[#out + 1] = {
                    value = tostring(key),
                    text = UnresolvedSpellText(key),
                }
            end
        end
        table_sort(out, function(a, b) return tostring(a.text) < tostring(b.text) end)
        return out
    end

    function Model.ClearBlacklistSpells(scope, kind)
        local count = Model.BlacklistCount(scope, kind)
        ForEachFrameBlacklist(scope, true, kind, function(list)
            ClearBlacklistList(list)
        end)
        return count
    end

end
