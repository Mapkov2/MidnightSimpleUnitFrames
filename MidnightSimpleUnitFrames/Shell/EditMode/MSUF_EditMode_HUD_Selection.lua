--- EditMode/MSUF_EditMode_HUD_Selection.lua - what the toolbar has selected
--- Labels and positions of the selected frame or component for the inspector
--- row, the cooldown anchor queries, and the Settings and Reset actions.
local _, MSUF = ...
-- Functions other modules publish are resolved where they are called
-- (most load after Edit Mode): MSUF.Require raises naming this file when
-- one is missing, and a hook installed on the global still applies.
local CALLER = "Shell/EditMode/MSUF_EditMode_HUD_Selection.lua"
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end
local PublicGlobals = MSUF.PublicGlobals

local HUD = EM2.HUD
local Selection = {}
EM2.HUDSelection = Selection
local L, HelpText = EM2.HUDKit.L, EM2.HUDKit.HelpText
local floor = math.floor
local U = EM2.Util or {}
local ApplyAllSettingsSafe = U.ApplyAllSettingsSafe
local ApplySettingsForKeySafe = U.ApplySettingsForKeySafe

-- The cooldown anchor integration loads after Edit Mode. HUD.RefreshControls
-- reads both getters at 20 Hz while a frame is dragged, so they are resolved
-- once per HUD session (HUD.Show) and read from this table.
local CooldownGetters = {}

function HUD.ResolveCooldownGetters()
    CooldownGetters.provider = MSUF.Require("MSUF_GetAutomaticCooldownAnchorProvider", CALLER)
    CooldownGetters.enabled = MSUF.Require("MSUF_IsCooldownAnchorEnabled", CALLER)
end

function HUD.AutomaticCooldownProvider()
    local getter = CooldownGetters.provider
    if getter == nil then
        HUD.ResolveCooldownGetters()
        getter = CooldownGetters.provider
    end
    return getter()
end

--- Clients without a Cooldown Manager never get the toolbar toggle: it would
--- write a preference that no anchor can consume.
HUD.CooldownAnchorSupported = MSUF.Require("MSUF_CooldownAnchorSupported", CALLER)

--- The Integrations module answers; a client without cooldown anchor support
--- reads as off there.
function HUD.CooldownAnchorEnabled(general)
    local getter = CooldownGetters.enabled
    if getter == nil then
        HUD.ResolveCooldownGetters()
        getter = CooldownGetters.enabled
    end
    return getter(general) == true
end

--- The frame all unit frames follow after a pick in Edit Mode; nil while they
--- follow the screen (UIParent, the default).
function HUD.GlobalAnchorName()
    local db = MSUF_DB
    local name = db and db.general and db.general.anchorName
    if type(name) ~= "string" or name == "" or name == "UIParent" then return nil end
    return name
end

--- A picked anchor by the name the player sees: the Edit Mode label of the
--- element it is, its frame name otherwise. Uses read-only peekFrame when an
--- element supplies one so looking up a label never triggers frame creation or
--- layout reconciliation (e.g. group containers or external provider specs).
function HUD.AnchorLabel(name)
    if type(name) == "string" and name ~= "" then
        local all = EM2.Registry and EM2.Registry.All and EM2.Registry.All()
        if all then
            for key, cfg in pairs(all) do
                local getter = cfg.peekFrame or cfg.getFrame
                local frame = getter and getter()
                if frame and frame.GetName and frame:GetName() == name then
                    return U.ElementLabel(key, cfg)
                end
            end
        end
    end
    return tostring(name or "")
end

local UNIT_KEYS = {
    player = true, target = true, focus = true, focustarget = true, targettarget = true,
    pet = true, pettarget = true, boss = true, arena = true,
}

local GROUP_KEY_TO_KIND = {
    gf_party = "party",
    gf_raid = "raid",
    gf_mythicraid = "mythicraid",
    gf_priority = "priority",
}

local LABEL_BY_KEY = {
    player = "Player",
    target = "Target",
    focus = "Focus",
    focustarget = "Focus Target",
    targettarget = "Target of Target",
    pet = "Pet",
    pettarget = "Pet Target",
    boss = "Boss",
    arena = "Arena",
    gf_party = "Party Frames",
    gf_raid = "Raid Frames",
    gf_mythicraid = "Mythic Raid Frames",
    gf_priority = "Priority Frames",
}

-- Selection changes own the rows. Drag updates only move the panel when
-- the pointer approaches it, using the ticker's existing screen sample.
local list, names, rows
local margin, clearance = 16, 32
local function AnchorList(right)
    local corner = right and "TOPRIGHT" or "TOPLEFT"
    list.right = right
    list:ClearAllPoints()
    list:SetPoint(corner, UIParent, corner, right and -margin or margin, -list.inset)
end

function Selection.AvoidGroupList(x, y, width, height)
    if not list or not list.active then return end
    local depth = height - y
    if depth < list.inset - clearance or depth > list.inset + list.h + clearance then return end
    local distance = list.right and width - x or x
    if distance < list.w + margin + clearance and distance < width * 0.5 then
        AnchorList(not list.right)
    end
end

local function CreateGroupList(parent)
    local kit, pixel = EM2.HUDKit, EM2.HUDDock.PixelLayoutRegion
    local th = kit.TH
    local panel = pixel(CreateFrame("Frame", nil, parent, "BackdropTemplate"))
    panel:EnableMouse(false)
    panel:SetFrameLevel(520)
    pixel(panel, "SetBackdrop", { bgFile = kit.W8, edgeFile = kit.W8, edgeSize = 1 })
    panel:SetBackdropColor(th.r1Bg[1], th.r1Bg[2], th.r1Bg[3], 0.90)
    panel:SetBackdropBorderColor(th.onR, th.onG, th.onB, 0.55)
    local title = kit.MakeFS(panel, "body", th.onR, th.onG, th.onB)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -9)
    title:SetText(HelpText("Selected"))
    panel.count = kit.MakeFS(panel, "body", th.onR, th.onG, th.onB)
    panel.count:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -9)
    local rule = pixel(panel:CreateTexture(nil, "ARTWORK"))
    rule:SetPoint("TOPLEFT", panel, "TOPLEFT", 12, -29)
    rule:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -12, -29)
    rule:SetHeight(1)
    rule:SetColorTexture(th.onR, th.onG, th.onB, 0.35)
    EM2.HUDDock.groupList = panel
    return panel
end

function Selection.LayoutGroupList()
    if not list or not list.active then return end
    local kit, dock = EM2.HUDKit, EM2.HUDDock
    local state, th = dock.EnsureDockState(), kit.TH
    local w, h = UIParent:GetWidth(), UIParent:GetHeight()
    local inset = margin
    if state.dock == "TOP" then inset = inset + state.edgeOffset + kit.DOCK_HORIZONTAL_H + dock.inspectorH + 22 end
    local line = 18
    local limit = math.max(4, floor(math.min(h * 0.52, h - inset - 60) / line))
    local columns = #names > limit and 2 or 1
    local columnWidth = math.min(222, floor(w * 0.40 / columns))
    local visible = math.min(#names, limit * columns)
    local height = 42 + math.min(limit, visible) * line
    local width = columnWidth * columns
    local resize = list.w ~= width or list.limit ~= limit
    if resize or list.h ~= height then list:SetSize(width, height) end
    list.w, list.h, list.limit = width, height, limit
    for i = 1, visible do
        local row = rows[i]
        if not row then
            row = kit.MakeFS(list, "caption", th.textR, th.textG, th.textB)
            row:SetJustifyH("LEFT")
            row:SetWordWrap(false)
            rows[i] = row
        end
        if resize or not row.placed then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", list, "TOPLEFT", 12 + floor((i - 1) / limit) * columnWidth, -36 - ((i - 1) % limit) * line)
            row:SetWidth(columnWidth - 24)
            row.placed = true
        end
        local text = names[i]
        if i == visible and i < #names then text = "+" .. (#names - i + 1) end
        if row.label ~= text then
            row:SetText(text)
            row.label = text
        end
        if not row:IsShown() then row:Show() end
    end
    for i = visible + 1, #rows do
        if rows[i]:IsShown() then rows[i]:Hide() end
        rows[i].placed = nil
    end
    if list.inset ~= inset or list.right == nil or list.dock ~= state.dock then
        list.inset, list.dock = inset, state.dock
        AnchorList(state.dock == "LEFT")
    end
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    Selection.AvoidGroupList(x / scale, y / scale, w, h)
    list:SetShown(not dock.menuPaused)
end

function Selection.UpdateGroupList(parent, group, count)
    if count <= 3 then
        if list and list.active then
            list.active, list.right = nil, nil
            list:Hide()
            wipe(names)
        end
        return
    end
    if not list then list, names, rows = CreateGroupList(parent), {}, {} end
    local adapter = EM2.Movers.GetAuraGroupAdapter()
    wipe(names)
    for key in pairs(group) do
        local label = LABEL_BY_KEY[key]
        if label then
            label = HelpText(label)
        elseif adapter and adapter.HasKey(key) then
            label = adapter.Label(key)
        else
            label = U.ElementLabel(key, EM2.Registry.Get(key))
        end
        names[#names + 1] = label
    end
    table.sort(names)
    list.active = true
    list.count:SetText(tostring(count))
    Selection.LayoutGroupList()
end

local COMPONENT_LABEL = {
    frame = "Frame",
    layout = "Layout",
    bounds = "Frame",
    size = "Size",
    name = "Name",
    hp = "Health Text",
    power = "Power Text",
    text = "Text",
    auras = "Auras",
    castbar = "Castbar",
    cast = "Castbar",
    bars = "Bars",
    status = "Status and Indicators",
    indicators = "Status and Indicators",
    sicons = "Status Icons",
}

local function CurrentSelectionKey()
    local key = EM2.State.GetUnitKey() or PublicGlobals.MSUF_CurrentEditUnitKey
    if not key and EM2.Focus and EM2.Focus.GetSelection then
        key = EM2.Focus.GetSelection()
    end
    return key
end

local function CurrentFocusSelection()
    local auraPopup = EM2.AuraPopup
    if auraPopup and type(auraPopup.IsOpen) == "function" and auraPopup.IsOpen() then
        local unit = PublicGlobals.MSUF_EM2_ActiveAuraUnit
        if type(unit) == "string" then
            local key = (unit:match("^boss%d+$") and "boss") or (unit:match("^arena%d+$") and "arena") or unit
            if UNIT_KEYS[key] then return key, "auras", PublicGlobals.MSUF_EM2_ActiveAuraGroup end
        end
    end
    if EM2.Focus and EM2.Focus.GetSelection then
        local key, component, slot = EM2.Focus.GetSelection()
        if key then return key, component, slot end
    end
    return CurrentSelectionKey(), nil, nil
end

local function AuraSelectionFrame(key, component)
    if component ~= "auras" then return nil end
    local unit = PublicGlobals.MSUF_EM2_ActiveAuraUnit
    local kind = PublicGlobals.MSUF_EM2_ActiveAuraGroup
    if type(unit) ~= "string" or type(kind) ~= "string" then return nil end
    local selectionUnit = (unit:match("^boss%d+$") and "boss") or (unit:match("^arena%d+$") and "arena") or unit
    if selectionUnit ~= key then return nil end
    local a3 = MSUF and MSUF.MSUF_Auras3
    local edit = a3 and a3.EditMode
    local groups = edit and edit.groups
    local group = groups and groups[unit] and groups[unit][kind]
    return group and (group.Body or group) or nil
end

local function SelectionValues(key, component, slot)
    if not key then return HelpText("No selection") end
    local cfg = EM2.Registry.Get(key)
    if cfg and cfg.externalPublicElement == true then
        local external = EM2.ExternalElements
        if external and type(external.GetInspectorValues) == "function" then
            return external.GetInspectorValues(key)
        end
        return HelpText(cfg.label or key)
    end
    local db = MSUF_DB
    local conf
    local groupKind = GROUP_KEY_TO_KIND[key]
    if groupKind then
        conf = db and db[key]
    elseif UNIT_KEYS[key] then
        conf = db and db[key]
    end

    local label = LABEL_BY_KEY[key] and HelpText(LABEL_BY_KEY[key])
        or (cfg and U.ElementLabel and U.ElementLabel(key, cfg)) or HelpText(key)
    if component then
        local detail = COMPONENT_LABEL[component] or component
        if not slot then
            detail = HelpText(detail)
        elseif component == "auras" then
            local lane, hasCustomName = EM2.AuraPopup.LaneLabel(key, slot, nil, key)
            detail = string.format(L["%s: %s"], L[detail], hasCustomName and lane or L[lane])
        else
            detail = HelpText(detail .. " " .. tostring(slot))
        end
        label = label .. " / " .. detail
    end
    local frame = AuraSelectionFrame(key, component)
    if not frame and cfg and type(cfg.getFrame) == "function" then
        local resolved = cfg.getFrame()
        do
frame = resolved
end
    end
    if frame then
        local x, y, width, height = U.FramePositionValues(frame)
        if groupKind and groupKind ~= "priority" and conf and frame._msufGFOffsetKeyX then
            x = tonumber(conf[frame._msufGFOffsetKeyX]) or x
            y = tonumber(conf[frame._msufGFOffsetKeyY]) or y
        end
        if x ~= nil then return label, x, y, width, height end
    end
    if not conf then return label end
    local x = floor((tonumber(conf.offsetX) or 0) + 0.5)
    local y = floor((tonumber(conf.offsetY) or 0) + 0.5)
    local w = tonumber(conf.width)
    local h = tonumber(conf.height)
    return label, x, y, w and floor(w + 0.5), h and floor(h + 0.5)
end

function Selection.HasFrameSize(key)
    return UNIT_KEYS[key] or (GROUP_KEY_TO_KIND[key] and key ~= "gf_priority") or false
end

local function DefaultHintText(key, popupOpen)
    if popupOpen then
        return HelpText("EM_HINT_POPUP")
    end
    local grouped = EM2.Movers.GroupCount()
    if grouped > 0 then
        return string.format(HelpText("%d selected. Drag or use arrows to move them all, Esc clears."), grouped)
    end
    if key then
        if EM2.HUDDock.inspectorCompact or Selection.HasFrameSize(key) then return HelpText("EM_HINT_SELECTED") end
        return HelpText("Drag or use arrows (Shift 5 px, Ctrl 10 px, Alt grid). Click, then open settings in the popup.")
    end
    return HelpText("EM_HINT_NONE")
end

local function BlockHUDConfigLocked()
    return MSUF.Require("MSUF_BlockConfigCombatLocked", CALLER)() and true or false
end

function HUD.OpenSelectedSettings()
    if BlockHUDConfigLocked() then return end
    local key, component, slot = CurrentFocusSelection()
    key = key or CurrentSelectionKey()
    if not key then
        HUD.SetStatus(HelpText("EM_SELECT_FIRST"), "warn")
        return
    end
    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(key, component, slot, { source = "hud-settings", openSettings = true })
    end
    local opener = (EM2.Focus and EM2.Focus.OpenFullSettings) or MSUF.Require("MSUF_EM2_OpenFocusSettings", CALLER)
    if opener() then
        HUD.SetStatus(HelpText("Opened settings"), "ok")
    else
        HUD.SetStatus(HelpText("Settings unavailable"), "warn")
    end
end

--- Unit and lane of the selected aura group; nil when another element was
--- selected since. Asked at 20 Hz while a frame is dragged: no allocation here.
function Selection.AuraGroup()
    local key, component, slot = EM2.Focus.GetSelection()
    local unit, kind = PublicGlobals.MSUF_EM2_ActiveAuraUnit, PublicGlobals.MSUF_EM2_ActiveAuraGroup
    if component ~= "auras" or not (unit and kind) or slot ~= kind then return nil end
    if unit ~= key and U.NormalizeFocusKey(unit) ~= key then return nil end
    return unit, kind
end

local NOTHING_TO_RESET = "Nothing to reset for this frame."

--- A drag, the gamepad and "/msuf edit" can select another element while the
--- popup of the one before stays open. The PvP trinket's card sits in the arena
--- frame's popup, whose reset moves the frames.
local function PopupEditsSelection()
    local popupKey = EM2.Focus.GetPopupKey()
    if popupKey and popupKey ~= CurrentFocusSelection() then return false end
    local cfg = popupKey and EM2.Registry.Get(popupKey)
    if cfg and cfg.resourceKind == "trinket" then return false end
    return EM2.AuraPopup.IsOpen() or not Selection.AuraGroup()
end

--- What the toolbar's Reset does now: the "Reset position" of the selected
--- element's open popup first, then the selected frame's own reset; without
--- one, why not (a HelpText key).
--- RefreshControls asks at 20 Hz while a frame is dragged: no allocation here.
local function ResetTarget()
    local popup = EM2.QuickPopup.ShownResetPopup()
    if popup and PopupEditsSelection() then
        local button = popup._resetPosBtn
        if button._msufResetEnabled == false then return nil, nil, button._msufReason or NOTHING_TO_RESET end
        return "popup", popup
    end
    if Selection.AuraGroup() then return nil, nil, "Reset this part in its popup." end
    local key = CurrentSelectionKey()
    if not key then return nil, nil, "EM_SELECT_FIRST" end
    local cfg = EM2.Registry.Get(key)
    if cfg and cfg.resourceKind == "trinket" then return "trinket", key end
    if cfg and cfg.externalPublicElement == true then
        local external = EM2.ExternalElements
        if external.CanReset(key) then return "external", key end
        local record = external.GetRecord(key)
        if not (record and record.resetPosition) then return nil, nil, NOTHING_TO_RESET end
        return nil, nil, external.GetPositionLockReason(key) or "This frame's position is locked."
    end
    if GROUP_KEY_TO_KIND[key] then return "group", key end
    if UNIT_KEYS[key] then return "unit", key end
    if cfg and cfg.popupType == "castbar" then return "castbar", key end
    if cfg and (cfg.popupType == "resource" or key:sub(1, 5) == "aura_") then
        return nil, nil, "Reset this part in its popup."
    end
    return nil, nil, NOTHING_TO_RESET
end

function HUD.ResetCurrentPosition()
    if BlockHUDConfigLocked() then return end

    local kind, key, reason = ResetTarget()
    if not kind then
        HUD.SetStatus(HelpText(reason), "warn")
        return
    end
    if kind == "popup" then
        EM2.QuickPopup.ResetPopupPosition(key)
        HUD.SetStatus(string.format(HelpText("Reset %s"), key._titleFS:GetText() or ""), "ok")
        HUD.RefreshControls()
        return
    end
    local cfg = EM2.Registry.Get(key)
    if kind == "external" then
        if EM2.ExternalElements.Reset(key) then
            HUD.SetStatus(string.format(HelpText("Reset %s"), HelpText(cfg.label or key)), "ok")
        else
            HUD.SetStatus(HelpText("Reset unavailable"), "warn")
        end
        HUD.RefreshControls()
        return
    end
    if kind == "castbar" then
        EM2.CastPopup.ResetPosition(cfg.castbarUnit or key:sub(9))
        if EM2.Focus and EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, true) end
        HUD.SetStatus(string.format(HelpText("Reset %s"), U.ElementLabel(key, cfg)), "ok")
        HUD.RefreshControls()
        return
    end
    if kind == "trinket" then
        local conf, defaults = cfg.getConf(), MSUF.ArenaTrinkets.DEFAULTS
        MSUF.Require("MSUF_EM_UndoBeforeChange", CALLER)(cfg.historyCategory, cfg.historyKey)
        conf[cfg.subframeOffsetXKey], conf[cfg.subframeOffsetYKey] = defaults.x, defaults.y
        cfg.commitSubframePosition()
        U.SyncMoversAndNotify(key, true)
        HUD.SetStatus(string.format(HelpText("Reset %s"), U.ElementLabel(key, cfg)), "ok")
        HUD.RefreshControls()
        return
    end
    local groupKind = GROUP_KEY_TO_KIND[key]
    if groupKind then
        MSUF.Require("MSUF_GF_EM2_ResetPosition", CALLER)(groupKind)
        if EM2.Focus and EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, true) end
        if EM2.Focus and EM2.Focus.Pulse then EM2.Focus.Pulse(key, "layout", nil, { source = "hud-reset", duration = 0.32 }) end
        HUD.SetStatus(string.format(HelpText("Reset %s"), HelpText(LABEL_BY_KEY[key] or key)), "ok")
        HUD.RefreshControls()
        return
    end

    local db = MSUF_DB
    local conf = db and db[key]
    if not conf then return end
    if not U.CanResetUnitPosition(key) then
        HUD.SetStatus(HelpText("Reset unavailable"), "warn")
        return
    end
    MSUF.Require("MSUF_EM_UndoBeforeChange", CALLER)("unit", key)
    MSUF.Require("MSUF_ResetFramePlace", CALLER)(key, conf)
    if not ApplySettingsForKeySafe(key) then
        ApplyAllSettingsSafe()
    end
    MSUF.Require("MSUF_ApplyPowerBarEmbedLayout_ForUnitKey", CALLER)(key, true)
    if EM2.UnitPopup and EM2.UnitPopup.Sync then EM2.UnitPopup.Sync() end
    if EM2.Movers and EM2.Movers.SyncAll then EM2.Movers.SyncAll() end
    if EM2.Focus and EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, true) end
    if EM2.Focus and EM2.Focus.Pulse then EM2.Focus.Pulse(key, "frame", nil, { source = "hud-reset", duration = 0.32 }) end
    -- The unit preview belongs to the load-on-demand menu.
    local refreshPreview = MSUF.Optional("MSUF_UFPreview_RequestRefresh")
    if refreshPreview then refreshPreview("EM2_HUD_RESET_POSITION") end
    HUD.SetStatus(string.format(HelpText("Reset %s"), HelpText(LABEL_BY_KEY[key] or key)), "ok")
    HUD.RefreshControls()
end

--- The dock, the frame picker and the toolbar read these.
Selection.UNIT_KEYS, Selection.GROUP_KEY_TO_KIND, Selection.LABEL_BY_KEY = UNIT_KEYS, GROUP_KEY_TO_KIND, LABEL_BY_KEY
Selection.CurrentSelectionKey, Selection.CurrentFocusSelection = CurrentSelectionKey, CurrentFocusSelection
Selection.SelectionValues, Selection.ResetTarget = SelectionValues, ResetTarget
Selection.DefaultHintText, Selection.BlockHUDConfigLocked = DefaultHintText, BlockHUDConfigLocked
