local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M

-- Menu2 Auras page: Group Frame scope.
-- Owns the party/raid aura config readers and writers (gf_* fan-out), the native
-- group filter tables, and the compact Group Blacklist builder the aura list
-- workspace hosts. Settings and control primitives come from their own modules.
-- AuraGroupSettings exposes the readers and writers the preview sibling and the
-- editor's group aura rows (Specs_GroupAuras.lua) use.
local AurasPage = M.AurasPage
if type(AurasPage) ~= "table" then return end
local W = M.Widgets
local T = M.Theme
local GP = M.GroupPage or {}
local A3 = MSUF.MSUF_Auras3
local Model = A3 and A3.MenuModel
-- The group aura filter tables are owned by the core's aura menu model
-- (Auras3/MenuModel/MSUF_Auras3_Menu_GroupFilters.lua), which publishes them
-- before this load-on-demand addon loads on every client.
local GF_AURA_FILTER = MSUF.Require("MSUF_GF_AuraFilter", "Shell/Menu2/Pages/MSUF_Menu2_Auras_Group.lua")
local VT = M.ValueTextList
local floor, ceil, max, min, abs = math.floor, math.ceil, math.max, math.min, math.abs
local tonumber, tostring, type, pairs = tonumber, tostring, type, pairs
local Schema = M.ControlSchema
-- Ordinary controls are schema rows in the "groups" scope (the row policy lives
-- in Model_Auras PrepareRow, the builder in Tools_Auras Row); collapsible sections declare their headers.
local function BoundAura(ctx, parent, row) return AurasPage.Row(ctx, parent, row, "groups") end
local AURA_SORT_DIRECTION_VALUES, ActionButton = M.AuraSettings.AURA_SORT_DIRECTION_VALUES, M.AuraControls.ActionButton
local AddAuraTooltipHelp, AddTooltip, AnchorLabel = M.AuraControls.AddAuraTooltipHelp, M.AuraControls.AddTooltip, M.AuraSettings.AnchorLabel
local AuraCatalogToken, AuraControlMeta = M.AuraControls.AuraCatalogToken, M.AuraControls.AuraControlMeta
local NormalizeDebuffTypeBorderMode, QueueAurasPageRefresh = M.AuraSettings.NormalizeDebuffTypeBorderMode, M.AuraControls.QueueAurasPageRefresh
-- Blacklist edits repaint the page in place: the refreshers repaint pooled rows.
local Repaint, RegisterAuraControl, RegisterAuraTextAction = M.AuraControls.Repaint, M.AuraControls.RegisterAuraControl, M.AuraControls.RegisterAuraTextAction
local GROUP_NATIVE_FILTER_LABELS = {
    ALL = "All",
    MSUF_GROUP_HIGHLIGHTS_V1 = "MSUF Highlights",
    Player = "Cast by Me",
    BigDefensivePlayer = "Big Defensive by Me",
    ExternalDefensivePlayer = "External Defensive by Me",
    RaidInCombatPlayer = "Raid In Combat Player",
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
        Player = true, BigDefensivePlayer = true, ExternalDefensivePlayer = true,
        BigDefensive = true, ExternalDefensive = true, RaidInCombat = true, Raid = true, RaidPlayer = true,
    },
    debuff = {
        ALL = true, Player = true, Raid = true, RaidInCombat = true,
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
    IMPORTANT = "IMPORTANT",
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

local function CreatePresetReaders(lane)
    local function PresetValues() return Model.GroupBlacklistPresetValues(lane) end
    -- Classic opens on the lane's default preset while the picked one is not in
    -- this lane's list (the list starts with a category header that has no value).
    local classicDefault = M.CLASSIC_AURA_FILTERS_REDUCED == true and (lane == "debuff" and "SATED" or "RAID_BUFFS") or nil
    local function CurrentPreset()
        local values = PresetValues()
        local key = M.auraBlacklistPreset
        if classicDefault then key = key or classicDefault end
        for i = 1, #values do if values[i].value == key then return key end end
        if classicDefault then return values[1] and values[1].value or classicDefault end
        return values[1] and values[1].value
    end
    local function PresetSpellValues() return Model.GroupBlacklistSpellValues(lane, CurrentPreset()) end
    return PresetValues, CurrentPreset, PresetSpellValues
end

-- Group blacklist actions keep their registered owner and fixed arguments.
local function OwnGroupAction(ctx, button, label, path, route)
    return Schema.Owned(RegisterAuraControl(ctx, button, label, "button", path, "action", route), "groups", "auras")
end
local function OwnGroupTextAction(ctx, button, input, label, path, route)
    return Schema.Owned(RegisterAuraTextAction(ctx, button, input, label, path, route), "groups", "auras")
end
-- The ephemeral Spell ID entry; state.value mirrors the typed text.
local function GroupManualInput(ctx, parent, label, x, y, width, metaPath)
    local state = { value = "" }
    local input = BoundAura(ctx, parent, { "textinput", nil, nil, { label, width }, { x, y, width },
        get = function() return state.value end,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set = function(value) state.value = value or "" end,
        meta = AuraControlMeta(ctx, metaPath, "ephemeral"), commitOnBlur = false, textAdapter = true })
    return input, state
end
-- The curated preset and spell selectors are ephemeral menu state.
local function GroupPresetDropdown(ctx, parent, x, y, width, PresetValues, CurrentPreset, metaPath)
    return BoundAura(ctx, parent, { "dropdown", nil, nil, { "Preset", PresetValues, width },
        { x, y, width }, get = CurrentPreset,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set = function(value)
            M.auraBlacklistPreset = value
            M.auraBlacklistSpell = nil
            QueueAurasPageRefresh(ctx, "group-aura-blacklist-preset")
        end,
        meta = AuraControlMeta(ctx, metaPath, "ephemeral") })
end
local function GroupSpellDropdown(ctx, parent, x, y, width, PresetSpellValues, CurrentSpell, metaPath)
    return BoundAura(ctx, parent, { "dropdown", nil, nil, { "Spell", PresetSpellValues, width },
        { x, y, width }, get = CurrentSpell,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set = function(value) M.auraBlacklistSpell = value end,
        meta = AuraControlMeta(ctx, metaPath, "ephemeral") })
end

local function BuildCompactGroupAuraBlacklist(ctx, b, scope, lane)
    local isDebuff = lane == "debuff"
    -- The Classic aura backends re-apply only the Auras element for a blacklist
    -- change, the focused path their group filters use as well.
    local blacklistApplyMode = M.CLASSIC_AURA_FILTERS_REDUCED == true and "auras" or "visual"
    local section = b:Section(isDebuff and "Debuff Blacklist" or "Buff Blacklist", isDebuff and 502 or 528)
    local groupActionPath = "group-workspace.scope." .. AuraCatalogToken(scope)
        .. ".lane." .. AuraCatalogToken(lane) .. ".blacklist"
    local w = section._msuf2Width or b.width or 720
    local inner = w - 48
    if not isDebuff then
        local inputW = max(140, min(floor(inner * 0.62), inner - 130))
        local input, inputState = GroupManualInput(ctx, section, "Enter buff Spell ID, link, or name", 24, -36, inputW,
            "group-workspace.lane.buff.blacklist.manual-input")
        local add = ActionButton(section, "Add custom buff", 118, "primary")
        add:SetPoint("TOPLEFT", section, "TOPLEFT", 36 + inputW, -60)
        add:SetScript("OnClick", function()
            local value = input and input.GetText and input:GetText() or inputState.value
            local changed = Model.AddGroupBlacklistSpell(scope, lane, value)
            if changed then
                QueueGroupScope(scope, blacklistApplyMode)
                Repaint(ctx)
            end
            if input and input.SetText then input:SetText("") end
            inputState.value = ""
            return changed and true or false
        end)
        OwnGroupTextAction(ctx, add, input, "Add custom buff", groupActionPath .. ".add", {
            actionKey = "aura_group_blacklist_add_spell", actionFixedArgs = { scope = scope, lane = lane }, actionInputArg = "value",
        })
        AddTooltip(add, "Add custom buff", "Adds one exact buff to this group's blacklist.")
    end
    local curatedOffset = isDebuff and 0 or -82
    local presetW = max(130, min(floor(inner * 0.62), inner - 138))
    local spellW = max(160, min(floor(inner * 0.68), inner - 108))
    local PresetValues, CurrentPreset, PresetSpellValues = CreatePresetReaders(lane)


    local function CurrentSpell()
        local values, selected = PresetSpellValues(), M.auraBlacklistSpell
        local entries = type(Model.GroupBlacklistEntries) == "function"
            and Model.GroupBlacklistEntries(scope, lane) or {}
        return M.AuraControls.FirstUnblockedSpell(values, selected, M.AuraControls.BlockedSet(entries))
    end
    GroupPresetDropdown(ctx, section, 24, -36 + curatedOffset, presetW, PresetValues, CurrentPreset,
        "group-workspace.lane." .. AuraCatalogToken(lane) .. ".blacklist.preset-selection")
    local addSet = ActionButton(section, "Add entire set", 126, "primary")
    addSet:SetPoint("TOPLEFT", section, "TOPLEFT", 36 + presetW, -60 + curatedOffset)
    addSet:SetScript("OnClick", function()
        local count = Model.AddGroupBlacklistPresetGroup(scope, lane, CurrentPreset())
        if count > 0 then
            M.auraBlacklistSpell = nil
            QueueGroupScope(scope, blacklistApplyMode)
            Repaint(ctx)
        end
        return count > 0
    end)
    OwnGroupAction(ctx, addSet, "Add entire set", groupActionPath .. ".add-preset-set", {
        actionKey = "aura_group_blacklist_add_preset", actionFixedArgs = { scope = scope, lane = lane }, actionInputArg = "preset",
    })
    AddTooltip(addSet, "Add entire set", "Blocks every aura in the selected curated MSUF set.")
    local selectedSummary = W.Text(section, "", 24, -92 + curatedOffset, inner, T.colors.muted)
    GroupSpellDropdown(ctx, section, 24, -120 + curatedOffset, spellW, PresetSpellValues, CurrentSpell,
        "group-workspace.lane." .. AuraCatalogToken(lane) .. ".blacklist.spell-selection")
    local addSpell = ActionButton(section, "Add spell", 96)
    addSpell:SetPoint("TOPLEFT", section, "TOPLEFT", 36 + spellW, -144 + curatedOffset)
    addSpell:SetScript("OnClick", function()
        local changed = Model.AddGroupBlacklistSpell(scope, lane, CurrentSpell(), true)
        if changed then
            M.auraBlacklistSpell = nil
            QueueGroupScope(scope, blacklistApplyMode)
            Repaint(ctx)
        end
        return changed and true or false
    end)
    OwnGroupAction(ctx, addSpell, "Add spell", groupActionPath .. ".add-preset-spell", {
        actionKey = "aura_group_blacklist_add_spell", actionFixedArgs = { scope = scope, lane = lane, preset = true }, actionInputArg = "value",
    })
    AddTooltip(addSpell, "Add spell", "Blocks only the selected aura from the curated set.")
    local prepared = W.Text(section, "", 24, -186 + curatedOffset, inner, T.colors.accent)
    local searchValue = ""
    local refreshList
    local searchInput = BoundAura(ctx, section, { "textinput", nil, nil, { "Search", inner }, { 24, -210 + curatedOffset, inner },
        get = function() return searchValue end,
        customSetReason = "Changes editor selection or input state rather than a fixed profile field.", set = function(value)
            searchValue = tostring(value or "")
            if refreshList then refreshList() end
        end,
        meta = AuraControlMeta(ctx, groupActionPath .. ".search", "ephemeral"), commitOnBlur = true, textAdapter = true })
    if searchInput and searchInput.HookScript then
        searchInput:HookScript("OnTextChanged", function(self)
            searchValue = self.GetText and tostring(self:GetText() or "") or ""
            if refreshList then refreshList() end
        end)
    end
    local emptyText = isDebuff and "No blocked spells. Add one from the presets above."
        or "No blocked spells. Add one above or use a preset."
    local blockedList = M.AuraControls.BlockedSpellList(ctx, section, inner, curatedOffset, emptyText, { schemaScope = "groups",
        remove = function(spellID)
            if not Model.RemoveGroupBlacklistSpell(scope, lane, spellID) then return end
            QueueGroupScope(scope, blacklistApplyMode)
            Repaint(ctx)
        end,
        removePath = function(value) return groupActionPath .. ".entry." .. AuraCatalogToken(value) .. ".remove" end,
    })
    refreshList = function()
        local entries = type(Model.GroupBlacklistEntries) == "function" and Model.GroupBlacklistEntries(scope, lane) or {}
        local blocked = M.AuraControls.BlockedSet(entries)
        M.AuraControls.PaintPresetSummary(selectedSummary, addSet, addSpell, PresetSpellValues(), blocked, CurrentSpell)
        blockedList.Paint(entries, searchValue, prepared)
    end
    M.TrackRefresh(ctx, refreshList)
    if lane == "debuff" then
        W.Text(section,
            "Friendly debuffs: exact blocking is limited to Blizzard NeverSecret auras such as Sated/Exhaustion.",
            24, -458, inner, T.colors.muted)
    end
end

M.AurasParts.BuildCompactGroupAuraBlacklist = BuildCompactGroupAuraBlacklist
