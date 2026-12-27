--- Menu2 persisted UI state.
---
--- Stores cold Menu2 shell selections under `MSUF_GlobalDB.char[char].menu2State`.
--- Page builders should use `M.GetPersistentMenuStateTable` for table fields and
--- `M.SetMenuStateValue` for scalar selections so saved state stays
--- centralized and migration-safe.
local _, MSUF = ...
MSUF = MSUF or {}
local ExportPublic = MSUF.ExportPublic
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local MENU_STATE_VERSION = 9
local MENU_STATE_TABLE_FIELDS = M.WordList [[
    accordionState navHeaderState unitTextTabSelection unitTextSlotSelection unitPortraitTabSelection
    unitStatusSelection unitStatusTabSelection gfTextTabSelection gfTextSlotSelection
    gfStatusIconTabSelection gfSpellMultiSpecSelection gfSpellIndicatorSelection
    collapseHintClickState allFramesSteps
]]
local MENU_STATE_SCALAR_DEFAULTS = {
    gfScope = "party",
    auraScope = "shared",
    auraStyleTab = "overview",
    auraStyleGFScope = "raid",
    auraStyleGFLane = "debuff",
    auraStyleContainer = "debuff",
    auraAppearanceContainer = "debuff",
    previewBackground = MSUF.Client.IsRetail == true and "dark_stone" or "studio",
    previewBackgroundCustomR = 0.08,
    previewBackgroundCustomG = 0.12,
    previewBackgroundCustomB = 0.18,
    auraStyleGFBlacklistLane = "debuff",
    auraBlacklistPreset = "RAID_BUFFS",
    gfStatusIconSelection = "roleIcon",
    gfCornerSlotSelection = "TL",
    colorsPowerToken = "MANA",
    colorsCPToken = "COMBO_POINTS",
    profileExportKind = "suite_all",
    profileImportCreateNew = false,
    dashboardChangelogOpen = false,
    dashboardRecoveryOpen = false,
    dashboardScalingOpen = false,
    fixedPreviewExpanded = "auto",
    -- auto folds the rail to icons in a narrow window; mini or full is the player's choice from its menu button.
    navRail = "auto",
    lastPandemicMode = "PULSE",
}
-- The group preview shows every active status icon: the editor has no Show all / Preview current choice. It is not a saved state any
-- more, so the "current" that 7.0 saved is neither read into the menu nor rewritten or deleted.
M.gfStatusPreviewMode = "all"
local MenuCharKey = MSUF.Require("MSUF_GetCharKey", "Shell/Menu2/MSUF_Menu2_State.lua")
local function CopyStateValues(dst, src, overwrite)
    if type(dst) ~= "table" or type(src) ~= "table" then return end
    for k, v in pairs(src) do
        if overwrite or dst[k] == nil then dst[k] = v end
    end
end
local function MigrateMenuState(state, oldVersion)
    oldVersion = tonumber(oldVersion) or 0
    if type(state) ~= "table" then return end
    if oldVersion < 2 then
        local accordion = state.accordionState
        if type(accordion) == "table" then
            for key in pairs(accordion) do
                local textKey = type(key) == "string" and (key == "gf_bars:text" or key:match("^uf_[^:]+:text$"))
                if textKey then accordion[key] = nil end
            end
        end
    end
    -- Discard legacy page names from before the current navigation scheme.
    if oldVersion < 4 then state.lastPage = nil end
    if oldVersion < 6 then
        state.auraStylePreviewScope = nil
        state.auraStylePreviewMode = nil
    end
    -- The editor's parts list keeps one open group per scope now (editorOpenGroup).
    if oldVersion < 7 then state.editorClosedGroups = nil end
    -- Earlier menus saved "all" even when the player never opened Export.
    if state.profileExportKind == nil or (oldVersion < 8 and state.profileExportKind == "all") then
        state.profileExportKind = MENU_STATE_SCALAR_DEFAULTS.profileExportKind
    end
    -- Class Resource Colors no longer offers Astral Power: it has only a power bar color.
    if oldVersion < 9 and state.colorsCPToken == "ASTRAL_POWER" then
        state.colorsCPToken = MENU_STATE_SCALAR_DEFAULTS.colorsCPToken
    end
end
local MENU_STATE_SCALAR_KEYS = {}
for field in pairs(MENU_STATE_SCALAR_DEFAULTS) do
    MENU_STATE_SCALAR_KEYS[#MENU_STATE_SCALAR_KEYS + 1] = field
end
local cachedLiveDB, cachedCharKey, cachedCharDB, cachedState
local function EnsurePersistentMenuState()
    local liveDB = MSUF_GlobalDB
    if M._persistentMenuStateLoaded == true
        and liveDB ~= nil and liveDB == cachedLiveDB
        and type(liveDB.char) == "table" and liveDB.char[cachedCharKey] == cachedCharDB
        and cachedCharDB.menu2State == cachedState and M._persistentMenuState == cachedState
    then
        local tablesAligned = true
        for i = 1, #MENU_STATE_TABLE_FIELDS do
            local field = MENU_STATE_TABLE_FIELDS[i]
            local saved = cachedState[field]
            if type(saved) ~= "table" or M[field] ~= saved then
                tablesAligned = false
                break
            end
        end
        if tablesAligned then
            for i = 1, #MENU_STATE_SCALAR_KEYS do
                local field = MENU_STATE_SCALAR_KEYS[i]
                local value = M[field]
                if value ~= nil then
                    cachedState[field] = value
                else
                    local defaultValue = MENU_STATE_SCALAR_DEFAULTS[field]
                    M[field] = defaultValue
                    cachedState[field] = defaultValue
                end
            end
            return cachedState
        end
    end
    local gdb = ExportPublic("MSUF_GlobalDB", type(liveDB) == "table" and liveDB or {})
    gdb.char = type(gdb.char) == "table" and gdb.char or {}
    local charKey = MenuCharKey()
    local charDB = type(gdb.char[charKey]) == "table" and gdb.char[charKey] or {}
    gdb.char[charKey] = charDB
    local state = type(charDB.menu2State) == "table" and charDB.menu2State or {}
    charDB.menu2State = state
    local oldVersion = tonumber(state.version) or 0
    if type(state.editorView) ~= "table" then state.editorView = {} end
    -- Parts, Settings, Live preview for a new character or a menu saved before layouts existed.
    if not state.editorView.order then state.editorView.order = "right" end
    state.version = MENU_STATE_VERSION
    local coldPreload = M._persistentMenuStateLoaded ~= true
    local firstLoad = M._persistentMenuState ~= state or coldPreload
    for i = 1, #MENU_STATE_TABLE_FIELDS do
        local field = MENU_STATE_TABLE_FIELDS[i]
        local saved = state[field]
        if type(saved) ~= "table" then
            saved = {}
            state[field] = saved
        end
        if type(M[field]) == "table" and M[field] ~= saved then CopyStateValues(saved, M[field], coldPreload) end
        M[field] = saved
    end
    if firstLoad then MigrateMenuState(state, oldVersion) end
    for i = 1, #MENU_STATE_SCALAR_KEYS do
        local field = MENU_STATE_SCALAR_KEYS[i]
        local defaultValue = MENU_STATE_SCALAR_DEFAULTS[field]
        if coldPreload and M[field] ~= nil then
            state[field] = M[field]
        elseif firstLoad and state[field] ~= nil then
            M[field] = state[field]
        elseif M[field] ~= nil then
            state[field] = M[field]
        else
            M[field] = defaultValue
            state[field] = defaultValue
        end
    end
    M._persistentMenuState = state
    M._persistentMenuStateLoaded = true
    cachedLiveDB, cachedCharKey, cachedCharDB, cachedState = gdb, charKey, charDB, state
    return state
end
local function SavePersistentMenuState()
    local state = EnsurePersistentMenuState()
    for field in pairs(MENU_STATE_SCALAR_DEFAULTS) do
        state[field] = M[field]
    end
    return state
end
M.EnsurePersistentMenuState = EnsurePersistentMenuState
function M.GetPersistentMenuStateTable(field)
    local state = EnsurePersistentMenuState()
    if type(state[field]) ~= "table" then state[field] = {} end
    M[field] = state[field]
    return state[field]
end
function M.PersistMenuStateValue(field, value)
    local state = EnsurePersistentMenuState()
    M[field] = value
    state[field] = value
    return value
end
M.SavePersistentMenuState = SavePersistentMenuState
