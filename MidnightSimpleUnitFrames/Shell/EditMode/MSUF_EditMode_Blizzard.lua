--- Blizzard Edit Mode adapter for MSUF Edit Mode: Minimap, Chat, Micro Menu
--- and the Tooltip move through the game's OWN layout data
--- (C_EditMode.GetLayouts → edit the active saved layout → SaveLayouts). The
--- client answers a save with EDIT_MODE_LAYOUTS_UPDATED carrying fresh C-side
--- data, and Blizzard's manager re-anchors every system from that clean copy —
--- MSUF never leaves tainted values in the applied anchors. Offsets are
--- stored in UIParent pixels (Blizzard divides by the system frame's scale on
--- SetPoint), so mover deltas apply 1:1.
---
--- Blizzard PRESET layouts are read-only. Selecting an element while a preset
--- is active creates a saved "MSUF" layout as an exact copy of that preset
--- (no visual jump) and activates it — the same step Blizzard's own UI forces
--- before any edit. An existing "MSUF" layout is reactivated, never duplicated.
local _, MSUF = ...
-- Functions other modules publish are resolved where they are called
-- (most load after Edit Mode): MSUF.Require raises naming this file when
-- one is missing, and a hook installed on the global still applies.
local CALLER = "Shell/EditMode/MSUF_EditMode_Blizzard.lua"

local API = MSUF.Require("MSUF_EditModeAPI", CALLER)

local systemEnum = Enum and Enum.EditModeSystem
if type(systemEnum) ~= "table" then return end

--- WoW Forever anchors the protected MainActionBar stack to MicroMenuContainer
--- (its Camelot EditModePresetLayoutConstants), so any Micro Menu move, layout
--- or field write from MSUF would reach secure action bar layout. The Micro
--- Menu stays entirely Blizzard-owned there: no element, no frame access and
--- no profile snapshot entry.
local IS_FOREVER = MSUF.Client.IsForever == true

--- Blizzard refuses to enter its Edit Mode while the EditModeDisabled game rule
--- is on (EditModeManagerFrameMixin:CanEnterEditMode). MSUF follows the same
--- rule for its Blizzard elements, profile applies and every manager open. A
--- client without the rule or the API answers nil, which counts as allowed.
local function EditModeRuleBlocked()
    local client = MSUF.Client
    return client.IsGameRuleActive("EditModeDisabled") == true
end

local OWNER, SETTING = "MSUF.Blizzard", "blizzardEditModeIntegration"
local LAYOUT_NAME = "MSUF"
local registered = {}
local active, tooltipContainerShown, sessionActive = false, false, false

local Export = MSUF.ExportPublic

local General = MSUF.Require("MSUF_GetGeneralDB", CALLER)

local function Enabled()
    local general = General()
    return not general or general[SETTING] ~= false
end

local function InCombat()
    return type(InCombatLockdown) == "function" and InCombatLockdown() == true
end

local function Blizzard()
    local api = C_EditMode
    if type(api) ~= "table" or type(api.GetLayouts) ~= "function"
        or type(api.SaveLayouts) ~= "function" then return nil end
    return api
end

--- The layout list from C_EditMode excludes the Blizzard presets, while
--- activeLayout indexes presets + saved layouts combined; Blizzard's own
--- manager uses Enum.EditModePresetLayoutsMeta.NumValues for that offset.
local function PresetCount()
    local meta = Enum and Enum.EditModePresetLayoutsMeta
    if type(meta) == "table" and tonumber(meta.NumValues) then return tonumber(meta.NumValues) end
    return 2
end

--- C_EditMode.GetLayouts right after a SaveLayouts serves ONE-BEHIND data
--- (field-verified: alternating anchor ping-pong on repeated setting
--- clicks). All mid-session reads and writes therefore run on ONE cached
--- info table: fetched once at a save-free moment, mutated in place, saved
--- from — never re-fetched between saves.
local cachedLayoutInfo, cachedFrameTime

local function InvalidateLayoutCache()
    cachedLayoutInfo = nil
end

--- The cache must not outlive a layout change made outside MSUF: Blizzard's
--- own Edit Mode saving or switching a layout, or a spec change selecting
--- another one. Each MSUF save or layout switch takes a token, because the
--- client answers it with EDIT_MODE_LAYOUTS_UPDATED too (and GetLayouts stays
--- one behind until then); any other EDIT_MODE_LAYOUTS_UPDATED drops the
--- cache. Tokens expire, so a lost echo cannot hide a foreign update for long.
local ownSavesPending, ownSaveExpiry = 0, 0
local OWN_SAVE_ECHO_SECONDS = 3

local function Now()
    return type(GetTime) == "function" and GetTime() or 0
end

local function OwnSaveInFlight()
    if ownSavesPending > 0 and Now() > ownSaveExpiry then ownSavesPending = 0 end
    return ownSavesPending > 0
end

local function NoteOwnLayoutWrite()
    ownSavesPending = ownSavesPending + 1
    ownSaveExpiry = Now() + OWN_SAVE_ECHO_SECONDS
end

--- EDIT_MODE_LAYOUTS_UPDATED is watched only during an MSUF session. Outside
--- one the cache holds for the frame that read it (one operation works on one
--- table) or while an MSUF save awaits its echo (a fresh read is one behind);
--- any later read fetches again, so a foreign change is never missed.
local function LayoutInfo()
    if cachedLayoutInfo and (sessionActive or cachedFrameTime == Now() or OwnSaveInFlight()) then
        return cachedLayoutInfo
    end
    local api = Blizzard()
    if not api then return nil end
    local info = api.GetLayouts()
    if type(info) ~= "table" or type(info.layouts) ~= "table" then return nil end
    cachedLayoutInfo, cachedFrameTime = info, Now()
    return info
end

--- The only C_EditMode.SaveLayouts call. Blizzard may answer it with
--- EDIT_MODE_LAYOUTS_UPDATED inside the call (a synchronous event), so it runs
--- out of combat only. Micro Menu and Bags values stay staged until the
--- player applies the change or explicitly imports the layout.
--- Callers: EnsureEditableLayout (a copy of the active preset), MutateSettings
--- and Restore (an anchor or a non-staged setting that changed),
--- ApplyProfileSnapshot (anchors and non-staged settings) and CommitStaged.
local function SaveLayouts(api, info)
    if InCombat() then return false end
    NoteOwnLayoutWrite()
    api.SaveLayouts(info)
    return true
end

local function CaptureActivatedLayout() API._CaptureLateState(OWNER) end

local function OnLayoutsUpdated(_, event)
    if event == "EDIT_MODE_LAYOUTS_UPDATED" and OwnSaveInFlight() then
        ownSavesPending = ownSavesPending - 1
        return
    end
    InvalidateLayoutCache()
    --- Undo and Cancel All need this layout's state before its first move. Read a frame later: GetLayouts can be one behind.
    if sessionActive then
        MSUF.Require("MSUF_EM2", CALLER).State.After("EditMode.BlizzardLayout", 0, CaptureActivatedLayout)
    end
end

--- A layout switch need not send EDIT_MODE_LAYOUTS_UPDATED (a spec change
--- re-reads the layouts silently), so every MSUF capture and save first asks
--- the manager which layout is active. A different one replaces the cache with
--- the fresh list. Skipped while an MSUF write is unanswered: the fresh list
--- would be one behind.
local function ValidateLayoutCache()
    if not cachedLayoutInfo or OwnSaveInFlight() then return end
    -- Blizzard updates this index on layout events and specialization changes.
    -- Its layouts array includes presets, so only read the key, never reuse it.
    local manager = EditModeManagerFrame
    local current = manager and manager.layoutInfo
    if current and current.activeLayout == cachedLayoutInfo.activeLayout then return end
    local api = Blizzard()
    local fresh = api and api.GetLayouts()
    if type(fresh) ~= "table" or type(fresh.layouts) ~= "table" then return end
    if fresh.activeLayout ~= cachedLayoutInfo.activeLayout then cachedLayoutInfo = fresh end
end

local function ActiveLayout()
    local info = LayoutInfo()
    if not info then return nil end
    local index = (tonumber(info.activeLayout) or 0) - PresetCount()
    local layout = index >= 1 and info.layouts[index] or nil
    if type(layout) ~= "table" or type(layout.systems) ~= "table" then return nil end
    return info, layout
end

local function SystemEntry(systemId)
    local info, layout = ActiveLayout()
    if not layout then return nil end
    for i = 1, #layout.systems do
        local entry = layout.systems[i]
        if type(entry) == "table" and entry.system == systemId
            and type(entry.anchorInfo) == "table" then
            return entry, info
        end
    end
end

local function CopyTable(value, depth)
    if type(value) ~= "table" or depth > 8 then return value end
    local result = {}
    for key, child in pairs(value) do result[key] = CopyTable(child, depth + 1) end
    return result
end

--- Systems for the new layout: Blizzard's preset manager first, and as a
--- fallback the Edit Mode manager's own combined layout list (presets are
--- prepended there). Always deep-copied so the saved layout never aliases
--- live manager tables. The second return is the preset's interfaceStyle:
--- clients with a Gamepad preset tag presets with it and only enable user
--- layouts whose style matches, so the copy keeps it like Blizzard's own copy
--- does. Presets without the field return nil and the new layout stays as is.
local function PresetSystems(info)
    local index = tonumber(info.activeLayout) or 1
    local manager = EditModePresetLayoutManager
    local copies = type(manager) == "table" and type(manager.GetCopyOfPresetLayouts) == "function"
        and manager:GetCopyOfPresetLayouts() or nil
    local preset = type(copies) == "table" and copies[index] or nil
    if type(preset) == "table" and type(preset.systems) == "table" then
        return preset.systems, preset.interfaceStyle
    end
    local em = EditModeManagerFrame
    local combined = type(em) == "table" and type(em.layoutInfo) == "table"
        and type(em.layoutInfo.layouts) == "table" and em.layoutInfo.layouts or nil
    local activePreset = combined and combined[index] or nil
    if type(activePreset) == "table" and type(activePreset.systems) == "table" then
        return activePreset.systems, activePreset.interfaceStyle
    end
    return nil
end

--- The saved layout of that name, and whether it was made for the UI of that
--- style. Layouts without a style are keyboard ones (0).
local function NamedLayout(layouts, name, interfaceStyle)
    for i = 1, #layouts do
        local layout = layouts[i]
        if type(layout) == "table" and layout.layoutName == name then
            return i, (layout.interfaceStyle or 0) == (interfaceStyle or 0)
        end
    end
end

--- Preset escape hatch: reactivate an existing layout with the wanted name,
--- or create one as a copy of the ACTIVE preset and activate it through
--- C_EditMode. Falls back from the Account pool to the Character pool when
--- the 5-per-type cap is reached (Mapko field-hit "layout_cap" with five
--- account layouts). The reason string surfaces in chat on failure and
--- through the exported probe — a silent no-op here is undebuggable.
local function EnsureEditableLayout(name)
    name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if name == "" then name = LAYOUT_NAME end
    local api = Blizzard()
    if not api then return false, "no_api" end
    if InCombat() then return false, "combat" end
    --- Preset situations have no in-flight MSUF saves, so a fresh fetch is
    --- trustworthy here — and required, the cache may predate a layout
    --- switch the user made in Blizzard's own Edit Mode.
    InvalidateLayoutCache()
    if ActiveLayout() then
        API._CaptureLateState(OWNER)
        return true, "already_editable"
    end
    local info = api.GetLayouts()
    if type(info) ~= "table" or type(info.layouts) ~= "table" then return false, "no_layout_list" end
    if type(api.SetActiveLayout) ~= "function" then return false, "no_setactivelayout" end
    local presets = PresetCount()
    local systems, interfaceStyle = PresetSystems(info)
    local index, sameStyle = NamedLayout(info.layouts, name, interfaceStyle)
    --- Blizzard refuses a name twice, so the other UI's layout keeps it and this one gets a number.
    local base, number = name, 1
    while index and not sameStyle do
        number = number + 1
        name = base .. " " .. number
        index, sameStyle = NamedLayout(info.layouts, name, interfaceStyle)
    end
    if index then
        NoteOwnLayoutWrite()
        api.SetActiveLayout(presets + index)
        info.activeLayout = presets + index
        cachedLayoutInfo = info
        API._CaptureLateState(OWNER)
        API.RefreshOwner(OWNER)
        return true, "activated_existing"
    end
    if not api.IsValidLayoutName(name) then return false, "invalid_name" end
    if not systems then return false, "no_preset_source" end
    local enumTypes = Enum.EditModeLayoutType or {}
    local counts = {}
    for i = 1, #info.layouts do
        local layout = info.layouts[i]
        if type(layout) == "table" and layout.layoutType ~= nil then
            counts[layout.layoutType] = (counts[layout.layoutType] or 0) + 1
        end
    end
    local maxPerType = 5
    local layoutType = enumTypes.Account or 1
    if (counts[layoutType] or 0) >= maxPerType then
        layoutType = enumTypes.Character or 2
        if (counts[layoutType] or 0) >= maxPerType then return false, "layout_cap" end
    end
    info.layouts[#info.layouts + 1] = {
        layoutName = name, layoutType = layoutType, systems = CopyTable(systems, 0),
        interfaceStyle = interfaceStyle,
    }
    --- Save: the user's create-layout click, out of combat; a preset copy.
    SaveLayouts(api, info)
    NoteOwnLayoutWrite()
    api.SetActiveLayout(presets + #info.layouts)
    --- The just-saved table IS the truth; a re-fetch here would serve the
    --- pre-creation state and hide the new layout from every reader.
    info.activeLayout = presets + #info.layouts
    cachedLayoutInfo = info
    API._CaptureLateState(OWNER)
    API.RefreshOwner(OWNER)
    return true, "created"
end

--- The player's words for a failed layout creation; the raw reason never shows.
local function LayoutFailureText(reason)
    local translate = MSUF.Translate or tostring
    if reason == "layout_cap" then
        return translate("All Edit Mode layout slots are full (5 account + 5 character). Delete a layout in Blizzard's Edit Mode, then try again.")
    elseif reason == "combat" then
        return translate("Not available in combat.")
    end
    return translate("The Blizzard layout could not be created.")
end

local function ReportLayoutFailure(reason)
    if type(print) == "function" then print("|cffffd700MSUF:|r " .. LayoutFailureText(reason)) end
end

--- Small MSUF-styled dialog asking for the new layout's name when a preset
--- is active. Falls back to direct creation when the popup UI is not around.
local layoutDialog

--- The failure reason must be readable INSIDE the dialog — a chat-only
--- print makes the block look like an MSUF defect instead of Blizzard's
--- 5-per-pool layout cap.
local function ShowDialogStatus(reason)
    if not (layoutDialog and layoutDialog._statusFS) then return end
    layoutDialog._statusFS:SetText(LayoutFailureText(reason))
    layoutDialog._statusFS:Show()
end

local function CreateFromDialog()
    if not layoutDialog then return end
    local name = layoutDialog._nameBox and layoutDialog._nameBox.GetText
        and layoutDialog._nameBox:GetText() or nil
    local ok, reason = EnsureEditableLayout(name)
    if ok then
        layoutDialog:Hide()
    else
        ReportLayoutFailure(reason)
        ShowDialogStatus(reason)
    end
end

local function OpenLayoutDialog()
    local EM2 = MSUF.Optional("MSUF_EM2")
    local Quick = EM2 and EM2.QuickPopup
    if not (Quick and Quick.CreateShell and Quick.FS and Quick.BodyText and Quick.Box and Quick.ButtonAt) then
        local ok, reason = EnsureEditableLayout()
        if not ok then ReportLayoutFailure(reason) end
        return
    end
    if not layoutDialog then
        --- Offset above and stacked over the external popup shell (both
        --- default to CENTER +250 / level 900), or the popup that opens on
        --- the same click covers the dialog completely.
        layoutDialog = Quick.CreateShell("MSUF_EM2_BlizzardLayoutDialog", {
            width = 380, height = 212, title = "Create Edit Mode layout",
            y = 190, frameLevel = 960,
            hoverSource = "blizzard-layout-dialog",
        })
        EM2.BlizzardLayoutDialog = layoutDialog
        local body = Quick.BodyText(layoutDialog)
        body:SetPoint("TOPLEFT", layoutDialog, "TOPLEFT", 20, -52)
        body:SetPoint("TOPRIGHT", layoutDialog, "TOPRIGHT", -20, -52)
        body:SetJustifyH("LEFT")
        if body.SetWordWrap then body:SetWordWrap(true) end
        body:SetText(Quick.Tr and Quick.Tr("Blizzard presets cannot be edited. Save a copy as a new layout to move and adjust Blizzard frames.")
            or "Blizzard presets cannot be edited. Save a copy as a new layout to move and adjust Blizzard frames.")
        layoutDialog._nameBox = Quick.Box(layoutDialog, 212, { boxHeight = 32 })
        layoutDialog._nameBox:SetPoint("TOPLEFT", layoutDialog, "TOPLEFT", 20, -116)
        layoutDialog._nameBox:SetMaxLetters(24)
        layoutDialog._nameBox:SetScript("OnEnterPressed", CreateFromDialog)
        layoutDialog._createBtn = Quick.ButtonAt(layoutDialog, "Create", 244, -116, 116, 32,
            CreateFromDialog, { variant = "primary", hoverWash = true })
        layoutDialog._statusFS = Quick.FS(layoutDialog, "caption")
        layoutDialog._statusFS:SetPoint("TOPLEFT", layoutDialog, "TOPLEFT", 20, -156)
        layoutDialog._statusFS:SetPoint("TOPRIGHT", layoutDialog, "TOPRIGHT", -20, -156)
        layoutDialog._statusFS:SetJustifyH("LEFT")
        if layoutDialog._statusFS.SetWordWrap then layoutDialog._statusFS:SetWordWrap(true) end
        layoutDialog._statusFS:SetTextColor(1, 0.4, 0.35, 1)
    end
    layoutDialog._nameBox:SetText(LAYOUT_NAME)
    layoutDialog._statusFS:SetText("")
    layoutDialog:Show()
end

local function SelectSystem()
    if not ActiveLayout() and Blizzard() and not InCombat() then
        OpenLayoutDialog()
    end
    return true
end

local FRAME_NAMES = {
    [systemEnum.Minimap or -1] = "MinimapCluster",
    [systemEnum.ChatFrame or -2] = "ChatFrame1",
    [systemEnum.MicroMenu or -3] = "MicroMenuContainer",
    [systemEnum.HudTooltip or -4] = "GameTooltipDefaultContainer",
    [systemEnum.Bags or -5] = "BagsBar",
    [systemEnum.DamageMeter or -7] = "DamageMeter",
    [systemEnum.LossOfControl or -8] = "LossOfControlFrame",
}
--- ObjectiveTrackerFrame is intentionally absent. Its dirty layout reaches
--- combat-secret aura APIs, so it must remain entirely Blizzard-owned.

local function NamedFrame(name)
    local frame = type(name) == "string" and _G[name]
    return type(frame) == "table" and frame or nil
end

--- Every mover, anchor and settings write resolves its frame here, so the
--- Forever Micro Menu gate holds for any path that reaches a system id.
local function SystemFrame(systemId)
    if IS_FOREVER and systemId == systemEnum.MicroMenu then return nil end
    local manager = EditModeManagerFrame
    local frames = type(manager) == "table" and manager.registeredSystemFrames or nil
    if type(frames) == "table" then
        for i = 1, #frames do
            local frame = frames[i]
            if type(frame) == "table" and frame.system == systemId then return frame end
        end
    end
    return NamedFrame(FRAME_NAMES[systemId])
end

--- Layouts saved before a system shipped carry NO row for it (the 12.x
--- Damage Meter most visibly) — Blizzard's own manager reconciles those
--- lazily (EditModeManager AddNewSystemsAndSettings), so a layout that
--- never went through Blizzard's Edit Mode since the patch stays bare and
--- every capture/move/setting dies on the missing entry. Seed the row from
--- the frame's live anchor, CENTER-based; the next commit saves it.
local function EnsureSystemEntry(systemId)
    local entry, info = SystemEntry(systemId)
    if entry then return entry, info end
    local layout
    info, layout = ActiveLayout()
    if not layout then return nil end
    local frame = SystemFrame(systemId)
    if not (frame and frame.GetLeft and frame.GetRight and frame.GetTop and frame.GetBottom) then return nil end
    local left, right, top, bottom = frame:GetLeft(), frame:GetRight(), frame:GetTop(), frame:GetBottom()
    if not (left and right and top and bottom) then return nil end
    local uiScale = UIParent and UIParent.GetEffectiveScale and UIParent:GetEffectiveScale() or 1
    local frameScale = frame.GetEffectiveScale and frame:GetEffectiveScale() or uiScale
    local ratio = uiScale ~= 0 and frameScale / uiScale or 1
    local screenW = UIParent and UIParent.GetWidth and UIParent:GetWidth() or 0
    local screenH = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 0
    entry = {
        system = systemId,
        anchorInfo = {
            point = "CENTER", relativeTo = "UIParent", relativePoint = "CENTER",
            offsetX = (left + right) * 0.5 * ratio - screenW * 0.5,
            offsetY = (bottom + top) * 0.5 * ratio - screenH * 0.5,
        },
        settings = {},
        isInDefaultPosition = false,
    }
    layout.systems[#layout.systems + 1] = entry
    return entry, info
end

--- Layout settings live as { setting = enum, value = raw } rows next to the
--- anchor. All reads/writes stay inside one fetched info table and one save.
local function ApplySettingsTo(entry, changes)
    if type(entry.settings) ~= "table" then entry.settings = {} end
    for settingId, raw in pairs(changes) do
        local found
        for i = 1, #entry.settings do
            local row = entry.settings[i]
            if type(row) == "table" and row.setting == settingId then
                found = row
                break
            end
        end
        if found then found.value = raw
        else entry.settings[#entry.settings + 1] = { setting = settingId, value = raw } end
    end
end

--- Micro Menu and Bags settings that only Blizzard's own layout code applies
--- are staged in MSUF's per-character SavedVariables
--- (MSUF_GlobalDB.char[character].blizzardEditModeStaged[layout name]), never in
--- the layout table MSUF saves: Blizzard answers SaveLayouts with
--- EDIT_MODE_LAYOUTS_UPDATED, a synchronous event whose handler also re-lays
--- the action bars. The confirmation merges and saves them before the player
--- restarts the UI. Until then they stay pending, also in later sessions.
local STAGED_KEYS = { [systemEnum.MicroMenu or -3] = "micromenu", [systemEnum.Bags or -5] = "bags" }

--- A staged system's key and its live (field-free) setting; nil otherwise.
local function StagedSystem(systemId)
    local key = STAGED_KEYS[systemId]
    if not key then return nil end
    local enum = Enum
    if key == "micromenu" then return key, (enum.EditModeMicroMenuSetting or {}).EyeSize end
    return key, (enum.EditModeBagsSetting or {}).Size or 2
end

local function Child(parent, key, create)
    local child = parent[key]
    if type(child) ~= "table" then
        if not create then return nil end
        child = {}
        parent[key] = child
    end
    return child
end

--- The active layout's staged rows of a system ({ [setting] = raw }), the
--- table holding them, the system key, the per-character root and the layout
--- name; create builds the path.
local function StagedRows(systemId, create)
    local key = StagedSystem(systemId)
    local _, layout = ActiveLayout()
    local name = layout and layout.layoutName
    if not key or type(name) ~= "string" then return nil end
    local node = Child(MSUF.Require("MSUF_GlobalDB", CALLER), "char", create)
    node = node and Child(node, MSUF.Require("MSUF_GetCharKey", CALLER)(), create)
    node = node and Child(node, "blizzardEditModeStaged", create)
    local layoutNode = node and Child(node, name, create)
    local rows = layoutNode and Child(layoutNode, key, create)
    return rows, layoutNode, key, node, name
end

--- Drops a system's rows once nothing is staged, and the layout's table after.
local function PruneStaged(systemId)
    local rows, layoutNode, key, root, name = StagedRows(systemId)
    if not rows or next(rows) then return end
    layoutNode[key] = nil
    if not next(layoutNode) then root[name] = nil end
end

local function ReadSetting(systemId, settingId)
    local rows = StagedRows(systemId)
    if rows and rows[settingId] ~= nil then return rows[settingId] end
    local entry = SystemEntry(systemId)
    local list = entry and entry.settings
    if type(list) ~= "table" then return nil end
    for i = 1, #list do
        local row = list[i]
        if type(row) == "table" and row.setting == settingId then return tonumber(row.value) end
    end
end

--- Reads the raw settings straight from the in-hand layout entry — NEVER
--- from a fresh GetLayouts after a save: the client may still answer with
--- the pre-save data there, which silently re-applies the OLD values
--- (field-hit: minimap/micro size "did nothing").
local function EntrySettings(entry)
    local map = {}
    local list = type(entry) == "table" and type(entry.settings) == "table" and entry.settings or nil
    for i = 1, #(list or {}) do
        local row = list[i]
        if type(row) == "table" and row.setting ~= nil then
            map[row.setting] = tonumber(row.value)
        end
    end
    return map
end

local function ApplyAnchorVisual(systemId, point, relativeTo, relativePoint, x, y)
    local frame = SystemFrame(systemId)
    if not (frame and frame.ClearAllPoints and frame.SetPoint) then return false end
    local scale = 1
    if frame.GetScale then
        local current = frame:GetScale()
        if issecretvalue and issecretvalue(current) then return false end
        if type(current) == "number" and current > 0 then scale = current end
    end
    local relative = type(relativeTo) == "string" and _G[relativeTo] or UIParent
    frame:ClearAllPoints()
    frame:SetPoint(point, relative or UIParent, relativePoint or point, x / scale, y / scale)
    return true
end

--- Micro Menu orientation, order and size and Bags orientation, direction and
--- padding reach Blizzard only as plain fields its Layout() reads (isHorizontal,
--- layoutFramesGoingRight/Up, normalScale, direction, bagPadding; live and
--- forever EditModeSystemTemplates.lua). MSUF never sets them and never hands
--- them to Blizzard's layout pass before the Reload click (see StagedRows).

--- Width and height are the Damage Meter settings MSUF applies live; the
--- fallbacks are the live and forever EditModeDamageMeterSetting values.
local function DamageMeterSizeIds()
    local setting = Enum.EditModeDamageMeterSetting or {}
    return setting.FrameWidth or 3, setting.FrameHeight or 4
end

--- SaveLayouts persists the layout but applies nothing on its own, and
--- SetActiveLayout on the unchanged index is a no-op (both field-verified).
--- Settings therefore apply visually right here, out of combat, through the
--- same plain frame methods Blizzard's own system mixins run — Minimap, Chat
--- and the tooltip container are non-protected HUD frames. Micro Menu, Bags and
--- Damage Meter apply only their field-free sizes here (see OfferReload and
--- DamageMeterNeedsReload). The saved layout remains the clean source of truth.
local function ApplyVisual(systemId, entry)
    if InCombat() then return end
    local frame = SystemFrame(systemId)
    if not frame then return end
    local map = EntrySettings(entry)
    if systemId == systemEnum.Minimap then
        local setting = Enum.EditModeMinimapSetting or {}
        local rotate = map[setting.RotateMinimap or 1]
        if rotate ~= nil and type(frame.SetRotateMinimap) == "function" then
            frame:SetRotateMinimap(rotate == 1)
        end
        local size = map[setting.Size or 2]
        if size ~= nil and type(frame.SetEditModeScale) == "function" then
            frame:SetEditModeScale((size * 10 + 50) / 100)
        end
        if type(frame.SetHeaderUnderneath) == "function" then
            frame:SetHeaderUnderneath(map[setting.HeaderUnderneath or 0] == 1)
        end
        if type(frame.Layout) == "function" then frame:Layout() end
    elseif systemId == systemEnum.ChatFrame then
        local setting = Enum.EditModeChatFrameSetting or {}
        local widthHundreds = map[setting.WidthHundreds or 0]
        local widthTens = map[setting.WidthTensAndOnes or 1]
        local heightHundreds = map[setting.HeightHundreds or 2]
        local heightTens = map[setting.HeightTensAndOnes or 3]
        local width = (widthHundreds or widthTens)
            and ((widthHundreds or 0) * 100 + (widthTens or 0)) or nil
        local height = (heightHundreds or heightTens)
            and ((heightHundreds or 0) * 100 + (heightTens or 0)) or nil
        if (width or height) and type(frame.SetSize) == "function" then
            frame:SetSize(width or (frame.GetWidth and frame:GetWidth()) or 430,
                height or (frame.GetHeight and frame:GetHeight()) or 180)
        end
    elseif systemId == systemEnum.MicroMenu then
        local setting = Enum.EditModeMicroMenuSetting or {}
        local micro = MicroMenu
        if type(micro) == "table" then
            --- WoW Forever renamed the setting to DeprecatedEyeSize; the queue
            --- eye is its own Group Finder system there.
            local eye = setting.EyeSize ~= nil and map[setting.EyeSize] or nil
            if eye ~= nil and type(micro.SetQueueStatusScale) == "function" then
                micro:SetQueueStatusScale((eye * 5 + 50) / 100)
            end
        end
    elseif systemId == systemEnum.Bags then
        local setting = Enum.EditModeBagsSetting or {}
        local size = map[setting.Size or 2]
        if size ~= nil and type(frame.SetScale) == "function" then
            frame:SetScale((size * 5 + 75) / 100)
        end
    elseif systemId == systemEnum.LossOfControl then
        -- EditModeSettingDisplayInfo converts the raw row in 10% steps from 50% to 200%.
        local setting = Enum.EditModeLossOfControlSetting
        local size = setting and map[setting.Size]
        if size ~= nil then frame:SetScale(math.max(.5, math.min(2, (size * 10 + 50) / 100))) end
    elseif systemId == systemEnum.DamageMeter then
        --- SetSize is the frame's widget method and stores no field; Blizzard's
        --- UpdateSystemSettingFrameWidth/Height size the meter the same way.
        local widthId, heightId = DamageMeterSizeIds()
        local width, height = map[widthId], map[heightId]
        if (width ~= nil or height ~= nil) and type(frame.SetSize) == "function" then
            frame:SetSize(
                width and (width + 200) or (frame.GetWidth and frame:GetWidth()) or 300,
                height and (height + 120) or (frame.GetHeight and frame:GetHeight()) or 200)
        end
    end
end

--- Every other Damage Meter setting (bar height, padding, opacity, background,
--- text size, spec icons, class colors) is a plain field the meter's mixin
--- setters store and its session windows read while they paint secret combat
--- data (Blizzard_DamageMeter/DamageMeter.lua, DamageMeterMixin:SetBarHeight
--- and the setters after it, ptr2 and forever). Set from MSUF code those
--- fields stay tainted, so MSUF only saves these settings: Blizzard's own
--- system mixin applies the saved layout at the next load
--- (EditModeDamageMeterSystemMixin:UpdateSystemSetting). True when a change
--- saves such a setting with a new value the meter does not show: the meter
--- shows what Blizzard applied at load, so the layout as it was before MSUF's
--- first save this session is the baseline, and an undo back to it needs no
--- reload.
local damageMeterApplied
local function DamageMeterNeedsReload(systemId, entry, changes)
    if systemId ~= systemEnum.DamageMeter or type(changes) ~= "table" then return false end
    local widthId, heightId = DamageMeterSizeIds()
    local saved = EntrySettings(entry)
    if not damageMeterApplied then damageMeterApplied = saved end
    for settingId, raw in pairs(changes) do
        local value = tonumber(raw)
        if settingId ~= widthId and settingId ~= heightId
            and saved[settingId] ~= value and damageMeterApplied[settingId] ~= value then
            return true
        end
    end
    return false
end

--- Said where the user made the change; a profile import already offers a
--- reload of its own.
local function NoteReloadPending()
    local translate = MSUF.Translate or tostring
    MSUF.Require("MSUF_EM2_SetHUDStatus", CALLER)(translate("Requires a UI reload."), "info", 4)
end

local RELOAD_PROMPT = "MSUF_BLIZZARD_EDITMODE_RELOAD"
local reloadLabels = {}
local StoreSnapshot
local function StagedLayoutName()
    ValidateLayoutCache()
    for systemId in pairs(STAGED_KEYS) do
        local rows, _, _, _, layoutName = StagedRows(systemId)
        if rows and next(rows) then return layoutName end
    end
    return false
end

--- True when a change gives the saved entry a new value.
local function Differs(entry, changes)
    local saved = EntrySettings(entry)
    for settingId, raw in pairs(changes) do
        if saved[settingId] ~= tonumber(raw) then return true end
    end
    return false
end

--- Moves a change's staged settings into the staging rows; a value equal to
--- the saved layout clears its row. Returns the changes left for the layout
--- (nil when none) and whether a staged value changed.
local function SplitStaged(systemId, entry, changes)
    local key, live = StagedSystem(systemId)
    if not key or type(changes) ~= "table" then return changes, false end
    local rows = StagedRows(systemId, true)
    if not rows then return nil, false end
    local saved = EntrySettings(entry)
    local rest, changed
    for settingId, raw in pairs(changes) do
        if settingId == live then
            rest = rest or {}
            rest[settingId] = raw
        else
            local value = tonumber(raw)
            local current = rows[settingId]
            if current == nil then current = saved[settingId] end
            if current ~= value then changed = true end
            if saved[settingId] == value then rows[settingId] = nil else rows[settingId] = value end
        end
    end
    PruneStaged(systemId)
    return rest, changed == true
end

-- The client's save in its own turn (MSUF.RunEach): a raise goes to the error
-- handler and leaves saveResult nil. Read and reset at once, since the save
-- can dispatch EDIT_MODE_LAYOUTS_UPDATED, and a nested commit, synchronously.
local ONE_SAVE, saveResult = { true }, nil
local function SaveTurn(_, _, api, info)
    saveResult = SaveLayouts(api, info)
end

--- Save staged settings for this layout. An import only commits the settings
--- it supplied, leaving other pending edits for their own confirmation.
local function CommitStaged(expectedLayout, importedSettings)
    if InCombat() then return false end
    ValidateLayoutCache()
    local api = Blizzard()
    local info, layout = ActiveLayout()
    if not layout or layout.layoutName ~= expectedLayout then return false, "layout_changed" end
    local entries = {}
    for systemId in pairs(STAGED_KEYS) do
        local rows, layoutNode, key, root, name = StagedRows(systemId)
        local imported = importedSettings and importedSettings[systemId]
        if rows and (not importedSettings or imported) then
            local values = {}
            for settingId, value in pairs(rows) do
                if not imported or value == tonumber(imported[settingId]) then values[settingId] = value end
            end
            if next(values) then
                local entry = SystemEntry(systemId)
                if not (api and info and entry) then return false end
                entries[systemId] = { entry = entry, values = values, rows = rows, original = entry.settings,
                    layoutNode = layoutNode, key = key, root = root, name = name }
            end
        end
    end
    if not next(entries) then return true end
    for _, pending in pairs(entries) do
        pending.entry.settings = CopyTable(pending.original, 0)
        ApplySettingsTo(pending.entry, pending.values)
    end
    local pendingSaves, pendingExpiry = ownSavesPending, ownSaveExpiry
    local function RestoreUncommitted()
        for _, pending in pairs(entries) do pending.entry.settings = pending.original end
        ownSavesPending, ownSaveExpiry = pendingSaves, pendingExpiry
    end
    saveResult = nil
    MSUF.RunEach(ONE_SAVE, SaveTurn, api, info)
    local saved = saveResult
    saveResult = nil
    if not saved then RestoreUncommitted() return false end
    for systemId, pending in pairs(entries) do
        -- SaveLayouts can dispatch EDIT_MODE_LAYOUTS_UPDATED synchronously.
        if pending.layoutNode[pending.key] == pending.rows then
            for settingId, value in pairs(pending.values) do
                if pending.rows[settingId] == value then pending.rows[settingId] = nil end
            end
            if not next(pending.rows) then pending.layoutNode[pending.key] = nil end
            if not next(pending.layoutNode) and pending.root[pending.name] == pending.layoutNode then
                pending.root[pending.name] = nil
            end
        end
        StoreSnapshot(systemId, pending.entry)
    end
    return true
end

--- Offers Apply while anything is staged (a new staged value, or
--- the start of an Edit Mode visit) and withdraws it once nothing is.
local function OfferReload(offer)
    local names = {}
    local layoutName
    for systemId, key in pairs(STAGED_KEYS) do
        local rows, _, _, _, name = StagedRows(systemId)
        if rows and next(rows) then
            names[#names + 1] = reloadLabels[systemId] or key
            layoutName = name
        end
    end
    local ui = MSUF.UI
    if #names == 0 then
        if ui and ui.HidePrompt then ui.HidePrompt(RELOAD_PROMPT) end
        return
    end
    if not offer then return end
    NoteReloadPending()
    if not (ui and ui.ShowPrompt) then return end
    table.sort(names)
    local translate = MSUF.Translate or tostring
    --- Two clicks stay: Forever can block a ReloadUI whose click also saved the
    --- layout, so Apply saves and the reload prompt's own click reloads.
    ui.ShowPrompt(RELOAD_PROMPT, {
        text = string.format(translate("Apply your changes to %s in the Blizzard layout \"%s\"?"),
            table.concat(names, ", "), layoutName),
        accept = translate("Apply"), cancel = translate("Not now"), owned = true,
        canAnswer = function() return not InCombat() end,
        onAccept = function()
            local saved, reason = CommitStaged(layoutName)
            if not saved then
                if reason == "layout_changed" then
                    ui.ShowPrompt(RELOAD_PROMPT, {
                        text = string.format(translate("Switch back to Blizzard Edit Mode layout '%s', then try again."), layoutName),
                        accept = OKAY or translate("Okay"), single = true,
                    })
                else
                    OfferReload(true)
                end
                return
            end
            ui.ShowPrompt(RELOAD_PROMPT, {
                text = translate("Blizzard's Edit Mode uses the saved layout after a UI reload. Reload now?"),
                accept = translate("Reload"), cancel = translate("Not now"),
                reload = true,
            })
        end,
    })
end

local SNAPSHOT_KEYS = {
    [systemEnum.Minimap or -1] = "minimap",
    [systemEnum.ChatFrame or -2] = "chat",
    [systemEnum.MicroMenu or -3] = "micromenu",
    [systemEnum.HudTooltip or -4] = "tooltip",
    [systemEnum.Bags or -5] = "bags",
    [systemEnum.DamageMeter or -7] = "damagemeter",
    [systemEnum.LossOfControl or -8] = "lossOfControl",
}
if IS_FOREVER then SNAPSHOT_KEYS[systemEnum.MicroMenu or -3] = nil end

--- Every committed anchor + raw settings row also lands in the MSUF profile
--- (general.blizzardEditModeSnapshot), so a profile export carries the
--- Blizzard Edit Mode arrangement and a profile apply can restore it. It holds
--- committed values only: staged Micro Menu and Bags values enter it when the
--- confirmation commits them, and an applied import is rewritten from the committed
--- layout, so an export before that Reload carries the committed state and
--- never the pending one.
StoreSnapshot = function(systemId, entry)
    local key = SNAPSHOT_KEYS[systemId]
    local general = General()
    if not key or not general then return end
    entry = entry or SystemEntry(systemId)
    if not entry then return end
    local anchor = entry.anchorInfo
    local snapshot = type(general.blizzardEditModeSnapshot) == "table"
        and general.blizzardEditModeSnapshot or {}
    general.blizzardEditModeSnapshot = snapshot
    local settings
    local list = type(entry.settings) == "table" and entry.settings or nil
    for i = 1, #(list or {}) do
        local row = list[i]
        if type(row) == "table" and row.setting ~= nil and tonumber(row.value) then
            settings = settings or {}
            settings[row.setting] = tonumber(row.value)
        end
    end
    snapshot[key] = {
        point = type(anchor.point) == "string" and anchor.point or "CENTER",
        relativeTo = type(anchor.relativeTo) == "string" and anchor.relativeTo or "UIParent",
        relativePoint = type(anchor.relativePoint) == "string" and anchor.relativePoint or nil,
        x = tonumber(anchor.offsetX) or 0, y = tonumber(anchor.offsetY) or 0,
        settings = settings,
        --- WoW Forever's HUD defaults differ from Midnight's (bags anchor to
        --- the Micro Menu, chat sits higher), so its entries carry a stamp and
        --- ApplyProfileSnapshot only applies entries from the same kind of
        --- client. Nil everywhere else, so existing entries keep their shape.
        forever = IS_FOREVER or nil,
    }
end

local function MutateSettings(systemId, changes)
    if InCombat() then return false end
    ValidateLayoutCache()
    local entry, info = EnsureSystemEntry(systemId)
    if not entry then return false end
    local api = Blizzard()
    if not api then return false end
    local reload = DamageMeterNeedsReload(systemId, entry, changes)
    local rest, staged = SplitStaged(systemId, entry, changes)
    if rest and Differs(entry, rest) then
        ApplySettingsTo(entry, rest)
        --- Save: a changed non-staged setting, out of combat; nothing staged.
        SaveLayouts(api, info)
    end
    ApplyVisual(systemId, entry)
    OfferReload(staged)
    --- Blizzard-side relayouts (the tracker's UpdateHeight most visibly)
    --- re-anchor the frame from the manager's own cached anchor, which never
    --- learns about MSUF's data-only saves — re-assert the saved anchor after
    --- every settings apply or the frame snaps back to its pre-move position.
    local anchor = entry.anchorInfo
    if type(anchor) == "table" and type(anchor.point) == "string" then
        ApplyAnchorVisual(systemId, anchor.point, anchor.relativeTo, anchor.relativePoint,
            tonumber(anchor.offsetX) or 0, tonumber(anchor.offsetY) or 0)
    end
    StoreSnapshot(systemId, entry)
    if reload then NoteReloadPending() end
    return true
end

--- Refreshes the profile snapshot for every system from the current layout.
--- Runs on session exit (the arrangement the user just finished) and once at
--- load when the snapshot does not exist yet, so profile copies/exports carry
--- the Blizzard arrangement even without a fresh commit.
local function SnapshotAll()
    if not Enabled() then return end
    for systemId in pairs(SNAPSHOT_KEYS) do
        StoreSnapshot(systemId)
    end
end

local function CaptureSettings(entry, settingIds, staged)
    if not settingIds then return nil end
    local list = type(entry.settings) == "table" and entry.settings or nil
    local captured = {}
    for i = 1, #settingIds do
        local settingId = settingIds[i]
        captured[settingId] = staged and staged[settingId]
        for j = 1, #(list or {}) do
            local row = list[j]
            if captured[settingId] ~= nil then break end
            if type(row) == "table" and row.setting == settingId and tonumber(row.value) then
                captured[settingId] = tonumber(row.value)
                break
            end
        end
    end
    return next(captured) and captured or nil
end

local function LayoutKey(layout)
    return tostring(layout.layoutType) .. ":" .. tostring(layout.layoutName)
end

local function Capture(systemId, settingIds)
    ValidateLayoutCache()
    local entry = EnsureSystemEntry(systemId)
    if not entry then return nil end
    local _, layout = ActiveLayout()
    local anchor = entry.anchorInfo
    local frame = SystemFrame(systemId)
    return {
        blizzardLayout = LayoutKey(layout),
        point = type(anchor.point) == "string" and anchor.point or "CENTER",
        relativeTo = NamedFrame(anchor.relativeTo) and anchor.relativeTo or "UIParent",
        relativePoint = type(anchor.relativePoint) == "string" and anchor.relativePoint or nil,
        x = tonumber(anchor.offsetX) or 0, y = tonumber(anchor.offsetY) or 0,
        settings = CaptureSettings(entry, settingIds, StagedRows(systemId)),
        width = frame and frame.GetWidth and frame:GetWidth() or nil,
        height = frame and frame.GetHeight and frame:GetHeight() or nil,
    }
end

local function IsPresetPlace(systemId, anchor)
    local manager = EditModePresetLayoutManager
    local presets = manager and manager:GetCopyOfPresetLayouts() or {}
    for i = 1, #presets do
        local systems = presets[i].systems
        for j = 1, #systems do
            local place = systems[j].system == systemId and systems[j].anchorInfo
            if place and place.point == anchor.point and place.relativeTo == anchor.relativeTo
                and place.relativePoint == anchor.relativePoint
                and place.offsetX == anchor.offsetX and place.offsetY == anchor.offsetY then return true end
        end
    end
    return false
end

--- Writes a state's anchor into its layout row; false when it already stood there.
--- Blizzard ends its right action bars below a minimap whose row says
--- isInDefaultPosition, and offers its position reset only for the other rows, so
--- the flag has to follow every move.
local function WriteAnchor(entry, state)
    local anchor = entry.anchorInfo
    local relativeTo = type(state.relativeTo) == "string" and state.relativeTo or anchor.relativeTo
    local relativePoint = type(state.relativePoint) == "string" and state.relativePoint or anchor.relativePoint
    local x, y = tonumber(state.x) or 0, tonumber(state.y) or 0
    if anchor.point == state.point and anchor.offsetX == x and anchor.offsetY == y
        and anchor.relativeTo == relativeTo and anchor.relativePoint == relativePoint then return false end
    anchor.point, anchor.relativeTo, anchor.relativePoint = state.point, relativeTo, relativePoint
    anchor.offsetX, anchor.offsetY = x, y
    entry.isInDefaultPosition = IsPresetPlace(entry.system, anchor)
    return true
end

--- Commit path: mutate the entry inside the freshly fetched layout table,
--- save once, apply the visuals directly and refresh the profile snapshot.
local function Restore(systemId, state)
    if InCombat() or type(state) ~= "table" then return false end
    local x, y = tonumber(state.x), tonumber(state.y)
    if type(state.point) ~= "string" or not x or not y then return false end
    ValidateLayoutCache()
    --- The player can switch layouts while the session is open: never write one layout's state into another.
    local _, layout = ActiveLayout()
    if not layout or state.blizzardLayout ~= LayoutKey(layout) then return false, "layout_changed" end
    local entry, info = EnsureSystemEntry(systemId)
    if not entry then return false end
    local api = Blizzard()
    if not api then return false end
    local anchor, moved = entry.anchorInfo, WriteAnchor(entry, state)
    local reload = DamageMeterNeedsReload(systemId, entry, state.settings)
    local rest, staged = SplitStaged(systemId, entry, state.settings)
    local changed = type(rest) == "table" and Differs(entry, rest)
    if changed then ApplySettingsTo(entry, rest) end
    --- Save: a moved anchor or a changed non-staged setting; nothing staged.
    if moved or changed then SaveLayouts(api, info) end
    -- ApplyAnchorVisual divides offsets by the current scale. An unchanged setting stays with whoever set it since.
    if changed then ApplyVisual(systemId, entry) end
    ApplyAnchorVisual(systemId, anchor.point, anchor.relativeTo, anchor.relativePoint, x, y)
    OfferReload(staged)
    StoreSnapshot(systemId, entry)
    if reload then NoteReloadPending() end
    return true
end

--- Preview drags anchor the frame directly (out of combat, visual only);
--- the commit saves the clean anchor into the layout data.
local function Move(systemId, request)
    local state = request and request.state
    if type(state) ~= "table" or InCombat() then return false end
    local x = (tonumber(state.x) or 0) + (tonumber(request.deltaX) or 0)
    local y = (tonumber(state.y) or 0) + (tonumber(request.deltaY) or 0)
    if request.phase == "commit" then
        return Restore(systemId, {
            blizzardLayout = state.blizzardLayout,
            point = state.point, relativeTo = state.relativeTo,
            relativePoint = state.relativePoint, x = x, y = y,
        })
    end
    return ApplyAnchorVisual(systemId, state.point, state.relativeTo,
        state.relativePoint or state.point, x, y)
end

local snapshotRetry, snapshotRetryRequest

--- Explicit restore and opt-in profile import: save the stored snapshot to
--- the active layout, then apply the visuals directly. A plain profile switch,
--- reset or rebind never calls this: its snapshot can be older than the live
--- Blizzard layout. Presets stay
--- untouched — the user creates an editable layout through the Edit Mode
--- dialog first. In combat this arms a one-shot PLAYER_REGEN_ENABLED retry
--- (no recurring cost).
local function ApplyProfileSnapshot(commitImportedStaged)
    if not Enabled() or EditModeRuleBlocked() then return false end
    local general = General()
    local snapshot = general and general.blizzardEditModeSnapshot
    if type(snapshot) ~= "table" or not next(snapshot) then return false end
    if InCombat() then
        if not snapshotRetry and type(CreateFrame) == "function" then
            snapshotRetry = CreateFrame("Frame")
            snapshotRetry:SetScript("OnEvent", function(self)
                self:UnregisterAllEvents()
                local pending = snapshotRetryRequest
                snapshotRetryRequest = nil
                local current = General()
                if current and current.blizzardEditModeSnapshot == pending.snapshot
                    and MSUF.ProfileRuntime.IsCurrentIdentity(pending.identity) then
                    ApplyProfileSnapshot(pending.commitImportedStaged)
                end
            end)
        end
        if snapshotRetry then
            snapshotRetryRequest = { snapshot = snapshot, identity = MSUF.ProfileRuntime.Identity(),
                commitImportedStaged = commitImportedStaged }
            snapshotRetry:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        return false
    end
    local api = Blizzard()
    --- A fresh list is one behind while an MSUF write is unanswered; the
    --- cache is the truth then.
    if not OwnSaveInFlight() then InvalidateLayoutCache() end
    local info, layout = ActiveLayout()
    if not (api and layout) then return false end
    local applied, importedSettings = {}, nil
    local layoutName = layout.layoutName
    for systemId, key in pairs(SNAPSHOT_KEYS) do
        local state = snapshot[key]
        --- A Classic profile can name a frame this client lacks: Blizzard's login code
        --- raises on such an anchor and leaves the element without a place.
        if type(state) == "table" and type(state.point) == "string"
            and (state.forever == true) == IS_FOREVER
            and (state.relativeTo == nil or NamedFrame(state.relativeTo)) then
            for i = 1, #layout.systems do
                local entry = layout.systems[i]
                if type(entry) == "table" and entry.system == systemId
                    and type(entry.anchorInfo) == "table" then
                    WriteAnchor(entry, state)
                    local rest = SplitStaged(systemId, entry, state.settings)
                    if type(rest) == "table" then ApplySettingsTo(entry, rest) end
                    if commitImportedStaged and STAGED_KEYS[systemId] and type(state.settings) == "table" then
                        importedSettings = importedSettings or {}
                        importedSettings[systemId] = state.settings
                    end
                    applied[#applied + 1] = { systemId, entry }
                    break
                end
            end
        end
    end
    if #applied == 0 then return false end
    --- Save: anchors and non-staged settings of an explicit restore/import,
    --- out of combat (retried after it); its staged values went to StagedRows.
    SaveLayouts(api, info)
    for i = 1, #applied do
        local systemId, entry = applied[i][1], applied[i][2]
        local anchor = entry.anchorInfo
        -- ApplyAnchorVisual divides offsets by the current scale.
        ApplyVisual(systemId, entry)
        ApplyAnchorVisual(systemId, anchor.point, anchor.relativeTo, anchor.relativePoint,
            tonumber(anchor.offsetX) or 0, tonumber(anchor.offsetY) or 0)
        StoreSnapshot(systemId, entry)
    end
    -- Finish the explicitly imported settings before offering a reload click.
    -- On a save failure their staged values stay available to apply again.
    if importedSettings and General() == general and CommitStaged(layoutName, importedSettings) then
        OfferReload(false)
    end
    --- No Blizzard Edit Mode panel toggle here: opening and closing it from
    --- addon code runs Blizzard's Edit Mode enter/exit (aura provider switch,
    --- secure system iteration, layout rebuild) with MSUF taint. SaveLayouts
    --- already persisted the layout and the visuals above already painted it,
    --- exactly like a mover commit.
    return true
end

--- ShowUIPanel keeps MSUF's taint out of a panel only when the frame is a
--- registered UI panel: it then hands the frame to Blizzard's forbidden
--- FramePositionDelegate through attributes (UIParentPanelManager.lua
--- ShowUIPanel). Midnight and WoW Forever register EditModeManagerFrame
--- (Mainline UIPanelWindows.lua, area "center"). The Classic clients do not,
--- so there ShowUIPanel calls EditModeManagerFrame:Show() from MSUF code and
--- Blizzard's OnShow -> EnterEditMode runs with MSUF taint. Those clients
--- open the registered Game Menu instead; its Edit Mode button is one secure
--- click away.
local function UIPanel(frame, name)
    local windows = UIPanelWindows
    return frame and type(windows) == "table" and windows[name] ~= nil and frame or nil
end

local function OpenSettings()
    local manager = EditModeManagerFrame
    if InCombat() or not manager or EditModeRuleBlocked() then return false end
    if type(ShowUIPanel) ~= "function" then return false end
    local panel = UIPanel(manager, "EditModeManagerFrame") or UIPanel(GameMenuFrame, "GameMenuFrame")
    if not panel then return false end
    --- Blizzard's own manager can switch the active layout while the MSUF
    --- session stays open. The cached info predates that switch, so keeping
    --- it would make the next mover drag edit the previous layout and save
    --- the whole stale table back over the user's choice. Handing control
    --- over is a save-free moment, so dropping the cache is safe here.
    InvalidateLayoutCache()
    ShowUIPanel(panel)
    if panel ~= manager then
        local translate = MSUF.Translate or tostring
        local entry = type(HUD_EDIT_MODE_MENU) == "string" and HUD_EDIT_MODE_MENU or "Edit Mode"
        MSUF.Require("MSUF_EM2_SetHUDStatus", CALLER)(string.format(translate("Choose %s in the game menu"), entry), "info", 4)
    end
    return true
end

local function BlizzardLabel(globalName, fallback)
    local text = _G[globalName]
    if type(text) == "string" and text ~= "" and #text <= 40 then return text end
    return fallback
end

--- Setting steppers/toggles mirror Blizzard's Edit Mode sliders: same ranges,
--- raw layout values converted exactly like their display info does
--- (raw = (display - min) / step). rawIsDisplay is for a slider without a
--- ConvertValue (Bag Slot Padding): Blizzard's DefaultSettingDisplayInfo then
--- stores the shown value itself and clamps it to the range on read.
--- Chat width/height are composite settings split into hundreds and
--- tens-and-ones rows.
local function SteppedSetting(systemId, controlId, globalName, fallback, minValue, maxValue, step, settingId, rawIsDisplay)
    return {
        id = controlId, kind = "number", label = BlizzardLabel(globalName, fallback),
        min = minValue, max = maxValue, step = step,
        get = function()
            local raw = ReadSetting(systemId, settingId)
            if not raw then return nil end
            if rawIsDisplay then return math.min(math.max(raw, minValue), maxValue) end
            return raw * step + minValue
        end,
        set = function(value)
            value = tonumber(value)
            if not value then return false end
            local raw = math.floor((value - minValue) / step + 0.5)
            local maxRaw = math.floor((maxValue - minValue) / step + 0.5)
            if raw < 0 then raw = 0 elseif raw > maxRaw then raw = maxRaw end
            if rawIsDisplay then raw = raw * step + minValue end
            return MutateSettings(systemId, { [settingId] = raw })
        end,
    }
end

local function ToggleSetting(systemId, controlId, globalName, fallback, settingId)
    return {
        id = controlId, kind = "toggle", label = BlizzardLabel(globalName, fallback),
        get = function() return ReadSetting(systemId, settingId) == 1 end,
        set = function(value)
            return MutateSettings(systemId, { [settingId] = value and 1 or 0 })
        end,
    }
end

local function OrientationSetting(systemId, controlId, globalName, fallback, settingId, value, defaultValue)
    return {
        id = controlId, kind = "toggle", label = BlizzardLabel(globalName, fallback),
        get = function()
            local current = ReadSetting(systemId, settingId)
            return (current ~= nil and current or defaultValue) == value
        end,
        set = function(selected)
            if not selected then return false end
            return MutateSettings(systemId, { [settingId] = value })
        end,
    }
end

local function CompositeSetting(systemId, controlId, globalName, fallback, minValue, maxValue, hundredsId, tensId)
    return {
        id = controlId, kind = "number", label = BlizzardLabel(globalName, fallback),
        min = minValue, max = maxValue,
        get = function()
            local hundreds = ReadSetting(systemId, hundredsId)
            local tens = ReadSetting(systemId, tensId)
            if not hundreds and not tens then return nil end
            return (hundreds or 0) * 100 + (tens or 0)
        end,
        set = function(value)
            value = tonumber(value)
            if not value then return false end
            value = math.floor(value + 0.5)
            if value < minValue then value = minValue elseif value > maxValue then value = maxValue end
            return MutateSettings(systemId, {
                [hundredsId] = math.floor(value / 100),
                [tensId] = value % 100,
            })
        end,
    }
end

local function Element(systemId, elementId, label, order, controls, settingIds)
    return {
        id = elementId, label = label, group = "Blizzard", order = order,
        getFrame = function() return SystemFrame(systemId) end,
        isEnabled = function()
            return active and Enabled() and not EditModeRuleBlocked()
                and Blizzard() ~= nil and SystemFrame(systemId) ~= nil
        end,
        captureState = function() return Capture(systemId, settingIds) end,
        restoreState = function(state) return Restore(systemId, state) end,
        movePosition = function(request) return Move(systemId, request) end,
        openSettings = OpenSettings,
        onSelect = SelectSystem,
        extraControls = controls,
    }
end

--- The tooltip's default-anchor container only exists on screen inside
--- Blizzard's own Edit Mode; mirror that for the MSUF session so its mover
--- has a visible, highlighted target. MSUF unit tooltips using the default
--- anchor follow the moved position automatically.
--- MSUF's tooltip module (loaded after Edit Mode) exports the control mode.
local function TooltipIsBlizzardControlled()
    return MSUF.Require("MSUF_Tooltip_IsBlizzardControlled", CALLER)() == true
end

--- Blizzard's own editor takes over a container MSUF showed first.
local function BlizzardShowsTooltip()
    local manager = EditModeManagerFrame
    return manager and manager:IsEditModeActive()
        and manager:GetAccountSettingValueBool(Enum.EditModeAccountSetting.ShowHudTooltip)
end

local layoutEvents
local function SetLayoutEventsEnabled(enabled)
    local client = MSUF.Client
    if not client.SupportsEvent("EDIT_MODE_LAYOUTS_UPDATED") then return end
    if not layoutEvents then
        if not enabled or type(CreateFrame) ~= "function" then return end
        layoutEvents = CreateFrame("Frame")
        layoutEvents:SetScript("OnEvent", OnLayoutsUpdated)
    end
    if enabled then
        layoutEvents:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
        layoutEvents:RegisterUnitEvent("PLAYER_SPECIALIZATION_CHANGED", "player")
    else
        layoutEvents:UnregisterAllEvents()
    end
end

-- Blizzard owns the anchor in the active layout. The Suite supplies a static
-- sibling of the normally hidden alert, only while its skin is applied.
local alertPreview
local function AlertElement()
    local id = systemEnum.LossOfControl
    local element = Element(id, "lossOfControl",
        BlizzardLabel("HUD_EDIT_MODE_LOSS_OF_CONTROL_LABEL", "Loss of control"), 866)
    local available, capture = element.isEnabled, element.captureState
    element.getFrame = function()
        if sessionActive then return alertPreview end
        return MSUF.SuiteLink.LossOfControlPreview()
    end
    element.isEnabled = function()
        if not sessionActive then return available() and MSUF.SuiteLink.LossOfControlPreview() ~= nil end
        -- The parked menu can switch skins or profiles without ending this session.
        if alertPreview and alertPreview:IsShown() then return true end
        if InCombat() or not available() then return false end
        alertPreview = MSUF.SuiteLink.LossOfControlPreview()
        if not alertPreview then return false end
        alertPreview:Show()
        return true
    end
    element.captureState = function()
        if element.isEnabled() then return capture() end
    end
    return element
end

local function SessionChanged(enabled)
    sessionActive = enabled == true
    if alertPreview then alertPreview:Hide() alertPreview = nil end
    if not enabled then
        if layoutDialog then layoutDialog:Hide() end
        SnapshotAll()
        SetLayoutEventsEnabled(false)
        InvalidateLayoutCache()
    else
        SetLayoutEventsEnabled(true)
        --- Session start is save-free, so this is the safe moment to drop
        --- the cache and see layout switches made outside MSUF. With a
        --- preset active, surface the create-layout dialog immediately so
        --- the user never has to discover why Blizzard elements refuse to
        --- move.
        InvalidateLayoutCache()
        if Enabled() and Blizzard() and not InCombat() and not EditModeRuleBlocked() then
            if ActiveLayout() then OfferReload(true) end
            if systemEnum.LossOfControl and SystemFrame(systemEnum.LossOfControl) then
                alertPreview = MSUF.SuiteLink.LossOfControlPreview()
                if alertPreview then alertPreview:Show() end
            end
        end
    end
    local container = SystemFrame(systemEnum.HudTooltip)
    if not container then return end
    if enabled and TooltipIsBlizzardControlled() and not EditModeRuleBlocked() then
        if container.IsShown and not container:IsShown() and container.Show then
            tooltipContainerShown = true
            container:Show()
        end
    elseif tooltipContainerShown then
        tooltipContainerShown = false
        if container.Hide and not BlizzardShowsTooltip() then container:Hide() end
    end
end

local Add = MSUF.Require("MSUF_EM2", CALLER).ExternalProviders.CreateElementRegistrar(API, OWNER, registered)

local function Activate()
    if active or not Enabled() then return false end
    if not Blizzard() then return false end
    active = true
    local minimapSetting = Enum.EditModeMinimapSetting or {}
    local chatSetting = Enum.EditModeChatFrameSetting or {}
    local microSetting = Enum.EditModeMicroMenuSetting or {}
    local minimapSize = minimapSetting.Size or 2
    local minimapRotate = minimapSetting.RotateMinimap or 1
    local minimapHeader = minimapSetting.HeaderUnderneath or 0
    local chatWidthHundreds = chatSetting.WidthHundreds or 0
    local chatWidthTens = chatSetting.WidthTensAndOnes or 1
    local chatHeightHundreds = chatSetting.HeightHundreds or 2
    local chatHeightTens = chatSetting.HeightTensAndOnes or 3
    local microSize = microSetting.Size or 2
    --- Labels reuse Blizzard's own Edit Mode strings, so the mover markers
    --- match the game's wording in every locale.
    if not Add(Element(systemEnum.Minimap, "minimap",
        BlizzardLabel("HUD_EDIT_MODE_MINIMAP_LABEL", "Minimap"), 860, {
            SteppedSetting(systemEnum.Minimap, "size", "HUD_EDIT_MODE_SETTING_MINIMAP_SIZE",
                "Size", 50, 200, 10, minimapSize),
            ToggleSetting(systemEnum.Minimap, "rotate", "HUD_EDIT_MODE_SETTING_MINIMAP_ROTATE_MINIMAP",
                "Rotate minimap", minimapRotate),
            ToggleSetting(systemEnum.Minimap, "header", "HUD_EDIT_MODE_SETTING_MINIMAP_HEADER_UNDERNEATH",
                "Header underneath", minimapHeader),
        }, { minimapSize, minimapRotate, minimapHeader })) then
        active = false
        return false
    end
    Add(Element(systemEnum.ChatFrame, "chat",
        BlizzardLabel("HUD_EDIT_MODE_CHAT_FRAME_LABEL", "Chat"), 861, {
            CompositeSetting(systemEnum.ChatFrame, "width", "HUD_EDIT_MODE_SETTING_CHAT_FRAME_WIDTH",
                "Width", 250, 800, chatWidthHundreds, chatWidthTens),
            CompositeSetting(systemEnum.ChatFrame, "height", "HUD_EDIT_MODE_SETTING_CHAT_FRAME_HEIGHT",
                "Height", 120, 800, chatHeightHundreds, chatHeightTens),
        }, { chatWidthHundreds, chatWidthTens, chatHeightHundreds, chatHeightTens }))
    if not IS_FOREVER then
        local microOrientation = microSetting.Orientation or 0
        local microOrder = microSetting.Order or 1
        local microDirections = Enum.MicroMenuOrientation or {}
        local microControls = {
            SteppedSetting(systemEnum.MicroMenu, "size", "HUD_EDIT_MODE_SETTING_MICRO_MENU_SIZE",
                "Size", 70, 200, 5, microSize),
        }
        local microSettingIds = { microSize }
        --- Eye Size only while the client still has the setting: WoW Forever
        --- renamed it DeprecatedEyeSize and sizes the queue eye through its own
        --- Group Finder system, and later Midnight builds may follow.
        local microEye = microSetting.EyeSize
        if microEye ~= nil then
            microControls[#microControls + 1] = SteppedSetting(systemEnum.MicroMenu, "eyesize",
                "HUD_EDIT_MODE_SETTING_MICRO_MENU_EYE_SIZE", "Eye Size", 50, 150, 5, microEye)
            microSettingIds[#microSettingIds + 1] = microEye
        end
        microControls[#microControls + 1] = OrientationSetting(systemEnum.MicroMenu, "horizontal",
            "HUD_EDIT_MODE_SETTING_MICRO_MENU_ORIENTATION_HORIZONTAL", "Horizontal",
            microOrientation, microDirections.Horizontal or 0, microDirections.Horizontal or 0)
        microControls[#microControls + 1] = OrientationSetting(systemEnum.MicroMenu, "vertical",
            "HUD_EDIT_MODE_SETTING_MICRO_MENU_ORIENTATION_VERTICAL", "Vertical",
            microOrientation, microDirections.Vertical or 1, microDirections.Horizontal or 0)
        microControls[#microControls + 1] = ToggleSetting(systemEnum.MicroMenu, "reverse",
            "HUD_EDIT_MODE_SETTING_MICRO_MENU_ORDER_REVERSE", "Reverse", microOrder)
        microSettingIds[#microSettingIds + 1] = microOrientation
        microSettingIds[#microSettingIds + 1] = microOrder
        reloadLabels[systemEnum.MicroMenu] = BlizzardLabel("HUD_EDIT_MODE_MICRO_MENU_LABEL", "Micro Menu")
        Add(Element(systemEnum.MicroMenu, "micromenu", reloadLabels[systemEnum.MicroMenu], 862,
            microControls, microSettingIds))
    end
    if systemEnum.HudTooltip then
        local tooltipElement = Element(systemEnum.HudTooltip, "tooltip",
            BlizzardLabel("HUD_EDIT_MODE_HUD_TOOLTIP_LABEL", "Tooltip"), 863, nil, nil)
        local tooltipBaseEnabled = tooltipElement.isEnabled
        --- Only ONE tooltip surface may exist: while MSUF controls the
        --- tooltip anchor, its own preview/drag owns Edit Mode and this
        --- element stays hidden (and vice versa in the runtime module).
        tooltipElement.isEnabled = function()
            if not TooltipIsBlizzardControlled() then return false end
            return tooltipBaseEnabled()
        end
        Add(tooltipElement)
    end
    if systemEnum.Bags then
        local bagsSetting = Enum.EditModeBagsSetting or {}
        local bagsSize = bagsSetting.Size or 2
        local bagsPadding = bagsSetting.BagSlotPadding or 3
        local bagsOrientation = bagsSetting.Orientation or 0
        local bagsDirection = bagsSetting.Direction or 1
        local bagDirections = Enum.BagsOrientation or {}
        reloadLabels[systemEnum.Bags] = BlizzardLabel("HUD_EDIT_MODE_BAGS_LABEL", "Bags")
        Add(Element(systemEnum.Bags, "bags", reloadLabels[systemEnum.Bags], 864, {
                SteppedSetting(systemEnum.Bags, "size", "HUD_EDIT_MODE_SETTING_BAGS_SIZE",
                    "Size", 75, 200, 5, bagsSize),
                SteppedSetting(systemEnum.Bags, "padding", "HUD_EDIT_MODE_SETTING_BAGS_BAG_SLOT_PADDING",
                    "Bag Slot Padding", 2, 10, 1, bagsPadding, true),
                OrientationSetting(systemEnum.Bags, "horizontal",
                    "HUD_EDIT_MODE_SETTING_BAGS_ORIENTATION_HORIZONTAL", "Horizontal",
                    bagsOrientation, bagDirections.Horizontal or 0, bagDirections.Horizontal or 0),
                OrientationSetting(systemEnum.Bags, "vertical",
                    "HUD_EDIT_MODE_SETTING_BAGS_ORIENTATION_VERTICAL", "Vertical",
                    bagsOrientation, bagDirections.Vertical or 1, bagDirections.Horizontal or 0),
                ToggleSetting(systemEnum.Bags, "reversedir",
                    "HUD_EDIT_MODE_SETTING_BAGS_DIRECTION", "Reverse direction", bagsDirection),
            }, { bagsSize, bagsPadding, bagsOrientation, bagsDirection }))
    end
    if systemEnum.DamageMeter then
        local meterSetting = Enum.EditModeDamageMeterSetting or {}
        local meterWidth = meterSetting.FrameWidth or 3
        local meterHeight = meterSetting.FrameHeight or 4
        local meterBar = meterSetting.BarHeight or 10
        local meterPad = meterSetting.Padding or 5
        local meterAlpha = meterSetting.Transparency or 6
        local meterBgAlpha = meterSetting.BackgroundTransparency or 12
        local meterText = meterSetting.TextSize or 11
        local meterSpec = meterSetting.ShowSpecIcon or 8
        local meterClass = meterSetting.ShowClassColor or 9
        Add(Element(systemEnum.DamageMeter, "damagemeter",
            BlizzardLabel("HUD_EDIT_MODE_DAMAGE_METER_LABEL", "Damage Meter"), 866, {
                SteppedSetting(systemEnum.DamageMeter, "width",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_FRAME_WIDTH", "Width", 200, 600, 1, meterWidth),
                SteppedSetting(systemEnum.DamageMeter, "height",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_FRAME_HEIGHT", "Height", 120, 400, 1, meterHeight),
                SteppedSetting(systemEnum.DamageMeter, "barheight",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_BAR_HEIGHT", "Bar Height", 15, 40, 1, meterBar),
                SteppedSetting(systemEnum.DamageMeter, "padding",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_PADDING", "Padding", 2, 10, 1, meterPad),
                SteppedSetting(systemEnum.DamageMeter, "transparency",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_TRANSPARENCY", "Opacity", 50, 100, 1, meterAlpha),
                SteppedSetting(systemEnum.DamageMeter, "bgtransparency",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_BACKGROUND", "Background", 0, 100, 1, meterBgAlpha),
                SteppedSetting(systemEnum.DamageMeter, "textsize",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_TEXT_SIZE", "Text Size", 50, 150, 10, meterText),
                ToggleSetting(systemEnum.DamageMeter, "specicon",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_SHOW_SPEC_ICON", "Spec icons", meterSpec),
                ToggleSetting(systemEnum.DamageMeter, "classcolor",
                    "HUD_EDIT_MODE_SETTING_DAMAGE_METER_SHOW_CLASS_COLOR", "Class colors", meterClass),
            }, { meterWidth, meterHeight, meterBar, meterPad, meterAlpha, meterBgAlpha,
                meterText, meterSpec, meterClass }))
    end
    if systemEnum.LossOfControl then Add(AlertElement()) end
    API.RegisterSessionListener(OWNER, SessionChanged)
    API.RefreshOwner(OWNER)
    --- First fill only — an imported snapshot must never be overwritten by
    --- the local layout at load.
    local general = General()
    if general and general.blizzardEditModeSnapshot == nil then SnapshotAll() end
    return true
end

local function Deactivate()
    if not active then return false end
    SessionChanged(false)
    active = false
    if next(registered) then API.UnregisterOwner(OWNER) end
    --- Wiped in place: the element registrar keeps this table.
    for id in pairs(registered) do registered[id] = nil end
    return true
end

local External = MSUF.Require("MSUF_EM2", CALLER).ExternalProviders
local SetEnabled = External.CreateEnabledSetter(General, SETTING, Activate, Deactivate)

Export("MSUF_BlizzardEditMode_IsAvailable", function() return Blizzard() ~= nil end)
Export("MSUF_BlizzardEditMode_SetEnabled", SetEnabled)
--- Field probe: /run print(MSUF_BlizzardEditMode_EnsureLayout())
Export("MSUF_BlizzardEditMode_EnsureLayout", function() return EnsureEditableLayout() end)
Export("MSUF_BlizzardEditMode_ApplyProfileSnapshot", ApplyProfileSnapshot)
Export("MSUF_BlizzardEditMode_StagedLayoutName", StagedLayoutName)
Export("MSUF_BlizzardEditMode_CommitStaged", CommitStaged)
--- Field probe: /run print(MSUF_BlizzardEditMode_Debug())
Export("MSUF_BlizzardEditMode_Debug", function()
    local parts = {}
    for systemId, key in pairs(SNAPSHOT_KEYS) do
        local frame = SystemFrame(systemId)
        local entry = SystemEntry(systemId)
        local rows = entry and type(entry.settings) == "table" and #entry.settings or 0
        parts[#parts + 1] = key .. "=" .. (frame and "frame" or "NOFRAME")
            .. (entry and ("+rows" .. rows) or "+NOENTRY")
    end
    table.sort(parts)
    local minimapCluster = MinimapCluster
    parts[#parts + 1] = "scaleApi=" .. type(minimapCluster and minimapCluster.SetEditModeScale)
    parts[#parts + 1] = "microApi=" .. type(MicroMenu)
    return table.concat(parts, " ")
end)

External.ActivateAtLogin(Enabled, Activate)
