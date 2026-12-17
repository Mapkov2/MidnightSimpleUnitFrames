local _, MSUF = ...
local M = MSUF.MSUF2

-- Menu2 Auras: the Group Frame scope model. Owns the party/raid aura config readers and writers (gf_* fan-out) and
-- the native group filter tables. AuraGroupSettings exposes the readers and writers the preview sibling, the editor's
-- group aura rows (Specs_GroupAuras.lua) and the group blacklists of the aura list tool use.
local GP = M.GroupPage or {}
-- The group aura filter tables are owned by the core's aura menu model
-- (Auras3/MenuModel/MSUF_Auras3_Menu_GroupFilters.lua), which publishes them
-- before this load-on-demand addon loads on every client.
local GF_AURA_FILTER = MSUF.Require("MSUF_GF_AuraFilter", "Shell/Menu2/Model/MSUF_Menu2_Model_Auras_Group.lua")
local VT = M.ValueTextList
local tostring, type, pairs = tostring, type, pairs
local NormalizeDebuffTypeBorderMode = M.AuraSettings.NormalizeDebuffTypeBorderMode
local GROUP_NATIVE_FILTER_LABELS = {
    ALL = "All",
    MSUF_GROUP_HIGHLIGHTS_V1 = "MSUF Highlights",
    Player = "Cast by Me",
    BigDefensivePlayer = "Big Defensive by Me",
    ExternalDefensivePlayer = "External Defensive by Me",
    RaidInCombatPlayer = "Raid in combat by me",
    CancelablePlayer = "Cancelable Player",
    NotCancelablePlayer = "Not Cancelable Player",
    RaidPlayer = "Applicable and Cast by Me",
    BigDefensive = "Big Defensive",
    ExternalDefensive = "External Defensive",
    RaidInCombat = "Raid In Combat",
    Cancelable = "Cancelable",
    NotCancelable = "Not Cancelable",
    Raid = "Raid",
    INCLUDE_NAME_PLATE_ONLY = "Include Nameplate-only",
    RAID_PLAYER_DISPELLABLE = "Dispellable by Group",
    DISPELLABLE = "Any Dispel Type",
    IMPORTANT = "Important",
    CROWD_CONTROL = "Crowd Control",
    NonPlayer = "Non-Player Auras",
}
local GROUP_NATIVE_FILTER_ALLOWED = {
    buff = {
        ALL = true, MSUF_GROUP_HIGHLIGHTS_V1 = true,
        IMPORTANT = true, ImportantPlayer = true, RaidInCombatPlayer = true,
        Player = true, BigDefensivePlayer = true, ExternalDefensivePlayer = true,
        BigDefensive = true, ExternalDefensive = true, RaidInCombat = true, Raid = true, RaidPlayer = true,
    },
    debuff = {
        ALL = true, Player = true, Raid = true, RaidInCombat = true,
        IMPORTANT = true, ImportantPlayer = true, RaidInCombatPlayer = true, CrowdControlPlayer = true,
        RAID_PLAYER_DISPELLABLE = true, DISPELLABLE = true, CROWD_CONTROL = true,
        NonPlayer = true,
    },
}
local GROUP_NATIVE_FILTER_CANONICAL = {
    ALL = "ALL",
    MSUFGROUPHIGHLIGHTSV1 = "MSUF_GROUP_HIGHLIGHTS_V1",
    PLAYER = "Player",
    BIGDEFENSIVEPLAYER = "BigDefensivePlayer",
    EXTERNALDEFENSIVEPLAYER = "ExternalDefensivePlayer",
    RAIDINCOMBATPLAYER = "RaidInCombatPlayer",
    CANCELABLEPLAYER = "CancelablePlayer",
    NOTCANCELABLEPLAYER = "NotCancelablePlayer",
    RAIDPLAYER = "RaidPlayer",
    BIGDEFENSIVE = "BigDefensive",
    EXTERNALDEFENSIVE = "ExternalDefensive",
    RAIDINCOMBAT = "RaidInCombat",
    CANCELABLE = "Cancelable",
    NOTCANCELABLE = "NotCancelable",
    RAID = "Raid",
    INCLUDENAMEPLATEONLY = "INCLUDE_NAME_PLATE_ONLY",
    RAIDPLAYERDISPELLABLE = "RAID_PLAYER_DISPELLABLE",
    DISPELLABLE = "DISPELLABLE",
    IMPORTANT = "IMPORTANT", IMPORTANTPLAYER = "ImportantPlayer", CROWDCONTROLPLAYER = "CrowdControlPlayer",
    CROWDCONTROL = "CROWD_CONTROL",
    NONPLAYER = "NonPlayer",
}
local function CanonicalGroupFilterValue(value, lane)
    if M.CLASSIC_AURA_FILTERS_REDUCED == true then
        local key = tostring(value or "ALL"):upper():gsub("[^A-Z0-9]", "")
        local canonical = GROUP_NATIVE_FILTER_CANONICAL[key] or "ALL"
        -- A Non-player token imported from Retail is not Only mine.
        if canonical == "NonPlayer" then return lane == "debuff" and canonical or "ALL" end
        if canonical == "Player" or canonical:sub(-6) == "Player" then return "Player" end
        return "ALL"
    end
    local canonical = GF_AURA_FILTER.NormalizeFilterToken(lane, value)
    local allowed = GROUP_NATIVE_FILTER_ALLOWED[lane == "debuff" and "debuff" or "buff"]
    return allowed[canonical] and canonical or "ALL"
end
local function RefreshGFPreview()
    if type(GP.RefreshGFPreview) == "function" then GP.RefreshGFPreview() end
end
local function GroupScopeKinds(scope)
    if scope == "party" then return "party" end
    return "raid", "mythicraid"
end
local function GroupConf(kind)
    if type(GP.Conf) == "function" then return GP.Conf(kind) end
    local db = M.EnsureDB()
    local key = kind == "raid" and "gf_raid" or (kind == "mythicraid" and "gf_mythicraid" or "gf_party")
    db[key] = db[key] or {}
    return db[key]
end
local function GFAurasRoot(kind, activate)
    local conf = GroupConf(kind)
    conf.auras = conf.auras or {}
    if activate == true then conf.auras.renderer = "CUSTOM" end
    conf.auras.blizzardTypes = conf.auras.blizzardTypes or {}
    conf.auras.buff = conf.auras.buff or {}
    conf.auras.debuff = conf.auras.debuff or {}
    return conf.auras
end
local function GFAuraGroup(kind, groupKey)
    local root = GFAurasRoot(kind)
    root[groupKey] = root[groupKey] or {}
    return root[groupKey]
end
local function QueueGroupScope(scope, mode)
    local a, b = GroupScopeKinds(scope)
    GFAurasRoot(a, true)
    if b then GFAurasRoot(b, true) end
    if type(GP.QueueGF) == "function" then
        GP.QueueGF(a, mode or "visual")
        if b then GP.QueueGF(b, mode or "visual") end
    end
    -- Paint the menu preview from the just-written raw Aura style immediately.
    -- The coalesced group apply below still owns runtime recompilation.
    RefreshGFPreview()
end
-- Only a real customization needs to keep the renderer selected. The two raid
-- records can start in different modes. Compare each to its own pre-activation settings.
local activated = setmetatable({}, { __mode = "k" })
local function BeforeEdit(kind)
    if not kind then return end
    local root = GroupConf(kind).auras
    if root and root.renderer ~= "CUSTOM" then
        local state = { renderer = root.renderer, values = M.DeepCopy(root) }
        state.values.renderer = "CUSTOM"
        activated[root] = state
    end
    return root
end
local function AfterEdit(root)
    local state = activated[root]
    if state and MSUF.ProfileFields.Equal(root, state.values) then
        root.renderer, activated[root] = state.renderer, nil
    end
end
local function EditorWrite(scope, invoke)
    return function(fn, ...)
        local a, b = GroupScopeKinds(scope)
        local first, second = BeforeEdit(a), BeforeEdit(b)
        local result = invoke(fn, ...)
        AfterEdit(first)
        AfterEdit(second)
        return result
    end
end
local function GFReadRoot(scope)
    local kind = GroupScopeKinds(scope)
    return GFAurasRoot(kind)
end
local function GFReadGroup(scope, groupKey)
    local kind = GroupScopeKinds(scope)
    return GFAuraGroup(kind, groupKey)
end
local function GFWriteScopeValue(scope, mode, getTarget, key, value)
    local changed
    local a, b = GroupScopeKinds(scope)
    local function write(kind)
        local target = getTarget(kind)
        if target[key] == value then return end
        target[key] = value
        changed = true
    end
    write(a)
    if b then write(b) end
    if changed then QueueGroupScope(scope, mode or "visual") end
end
local function GFWriteGroupValue(scope, groupKey, key, value, mode)
    GFWriteScopeValue(scope, mode, function(kind) return GFAuraGroup(kind, groupKey) end, key, value)
end
local function GFWriteGroupValues(scope, groupKey, values, mode)
    local changed
    local a, b = GroupScopeKinds(scope)
    local function write(kind)
        local target = GFAuraGroup(kind, groupKey)
        for key, value in pairs(values) do
            if key == "durationBarDisplay" and values.showDurationBar ~= nil then
                value = M.ControlSchema.ProjectedValue(target, key, values.showDurationBar, values.showDurationBar and value or target[key])
            elseif (key == "showDispelBorder" or key == "showDispelSymbol") and not value then
                value = nil
            end
            if target[key] ~= value then
                target[key] = value
                changed = true
            end
        end
    end
    write(a)
    if b then write(b) end
    if changed then QueueGroupScope(scope, mode or "visual") end
end
local function GFWriteRootValue(scope, key, value, mode)
    GFWriteScopeValue(scope, mode, GFAurasRoot, key, value)
end
local function AuraFilter() return GF_AURA_FILTER end
local function GroupFilterValues(groupKey)
    if M.CLASSIC_AURA_FILTERS_REDUCED == true then
        if groupKey == "debuff" then return VT("ALL", "All", "Player", "Only mine", "NonPlayer", "Non-Player Auras") end
        return VT("ALL", "All", "Player", "Only mine")
    end
    local af = AuraFilter()
    local source = groupKey == "debuff" and af and af.DEBUFF_FILTER_ITEMS or af and af.BUFF_FILTER_ITEMS
    local allowed = GROUP_NATIVE_FILTER_ALLOWED[groupKey == "debuff" and "debuff" or "buff"]
    local out = {}
    if type(source) == "table" then
        for i = 1, #source do
            local item = source[i]
            local value = CanonicalGroupFilterValue(item and (item.value or item.key), groupKey)
            if allowed[value] then
                out[#out + 1] = {
                    value = value,
                    text = GROUP_NATIVE_FILTER_LABELS[value] or item.text or item.label or value,
                    tooltipTitle = item.tooltipTitle,
                    tooltip = item.tooltip,
                    description = item.description,
                }
            end
        end
    end
    if #out > 0 then return out end
    if groupKey == "buff" then
        return VT(
            "ALL", "All Buffs",
            "MSUF_GROUP_HIGHLIGHTS_V1", "MSUF Highlights",
            "Player", "Cast by Me",
            "BigDefensive", "Big Defensive",
            "BigDefensivePlayer", "Big Defensive by Me",
            "ExternalDefensive", "External Defensive",
            "ExternalDefensivePlayer", "External Defensive by Me",
            "RaidInCombat", "Raid In Combat",
            "Raid", "Applicable by Me (Raid)",
            "RaidPlayer", "Applicable and Cast by Me"
        )
    end
    return VT(
        "ALL", "All Debuffs",
        "Player", "Cast by Me",
        "Raid", "Dispellable by Me (Raid)",
        "RaidInCombat", "Raid In Combat",
        "RAID_PLAYER_DISPELLABLE", "Dispellable by Group",
        "DISPELLABLE", "Any Dispel Type",
        "CROWD_CONTROL", "Crowd Control",
        "NonPlayer", "Non-Player Auras"
    )
end
local function ReadGroupDebuffTypeBorderMode(scope, groupKey)
    local group = GFReadGroup(scope, groupKey or "debuff")
    if group.dispelBorderMode ~= nil then
        local mode = NormalizeDebuffTypeBorderMode(group.dispelBorderMode, "OFF")
        return (mode == "OFF" and group.showDispelBorder == true) and "SYMBOL" or mode
    end
    return group.showDispelBorder == true and "SYMBOL" or "OFF"
end
local function WriteGroupDebuffTypeBorderMode(scope, groupKey, value)
    value = NormalizeDebuffTypeBorderMode(value, "OFF")
    GFWriteGroupValues(scope, groupKey or "debuff", {
        dispelBorderMode = value,
        showDispelBorder = value ~= "OFF",
        showDispelSymbol = value == "SYMBOL",
    }, "visual")
end
-- The preview sibling loads after this file and reads the group config through
-- these; the editor's group aura specs write through them too (Specs_GroupAuras.lua).
M.AuraGroupSettings = {
    EditorWrite = EditorWrite,
    GroupScopeKinds = GroupScopeKinds,
    GroupConf = GroupConf,
    GFReadRoot = GFReadRoot,
    GFReadGroup = GFReadGroup,
    ReadGroupDebuffTypeBorderMode = ReadGroupDebuffTypeBorderMode,
    WriteGroupDebuffTypeBorderMode = WriteGroupDebuffTypeBorderMode,
    GFWriteGroupValue = GFWriteGroupValue,
    GFWriteGroupValues = GFWriteGroupValues,
    GFWriteRootValue = GFWriteRootValue,
    QueueGroupScope = QueueGroupScope,
    CanonicalGroupFilterValue = CanonicalGroupFilterValue,
    GroupFilterValues = GroupFilterValues,
}
