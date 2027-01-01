--- EditMode/MSUF_EditMode_Popups.lua - popup router and unit frame popup.
-- Owns popup composition only; protected frame edits route through EditMode apply helpers.
local _, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/EditMode/MSUF_EditMode_Popups.lua")
-- Functions other modules publish are resolved where they are called
-- (most load after Edit Mode): MSUF.Require raises naming this file when
-- one is missing, and a hook installed on the global still applies.
local CALLER = "Shell/EditMode/MSUF_EditMode_Popups.lua"
local ExportPublic = MSUF.ExportPublic
local function DB() return MSUF_DB end
--- Undo snapshot before an edit; resolved per call because the external
--- movement bridge hooks the global.
local function UndoBeforeChange(category, key)
    MSUF.Require("MSUF_EM_UndoBeforeChange", CALLER)(category, key)
end

local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local U = EM2.Util or {}
local ApplyAllSettingsSafe = U.ApplyAllSettingsSafe
local function ApplySettingsForKeySafe(key, powerLayoutFollows)
    local util = EM2 and EM2.Util or U
    local fn = util and util.ApplySettingsForKeySafe
    if type(fn) == "function" then return fn(key, powerLayoutFollows) end
    return false
end
local Menu2Style = MSUF.Optional("MSUF_EM2_Menu2Style") or {}
local Factory = EM2.PopupFactory or {}
local Quick = EM2.QuickPopup or Menu2Style.QuickPopup or {}
local C = Factory.Colors or {}
local W8 = Factory.WhiteTexture or "Interface/Buttons/WHITE8X8"
local FS = Factory.FontString or Quick.FS
local Tr = Factory.Tr or Quick.Tr or U.Tr
local RefreshPalette = Factory.RefreshPalette or Quick.RefreshPalette
local BlockConfigCombatLocked = Factory.BlockConfigCombatLocked or Quick.BlockConfigCombatLocked or U.BlockConfigCombatLocked
local RefreshUFPreview = Factory.RefreshUFPreview or U.RefreshUFPreview
--- Shared legal unit-frame size range (State/MSUF_Defaults.lua). Every
--- width/height write below clamps against this table; the options unit
--- preview clamps its mock to the same table, so popup writes and preview
--- geometry cannot drift apart.
local SizeBounds = MSUF.Require("MSUF_UnitFrameSizeBounds", CALLER)

--- Popup router. All popups are Midnight-native (EM2).
local Popups = {}
EM2.Popups = Popups

function Popups.CloseAll(keepGroup)
    if EM2.OverlapPicker then EM2.OverlapPicker.Close() end
    if EM2.PositionPopup then EM2.PositionPopup.Close() end
    if EM2.ExternalPopup then EM2.ExternalPopup.Close() end
    if EM2.ResourcePopup then EM2.ResourcePopup.Close() end
    if EM2.UnitPopup then EM2.UnitPopup.Close() end
    if EM2.CastPopup then EM2.CastPopup.Close() end
    if EM2.AuraPopup then EM2.AuraPopup.Close() end
    local hideGroupPopup = MSUF.Require("MSUF_EM2_HideGFPopup", CALLER)
    hideGroupPopup("party")
    hideGroupPopup("raid", keepGroup)
    hideGroupPopup("mythicraid", keepGroup)
    hideGroupPopup("priority")
    if EM2.State then EM2.State.SetPopupOpen(false) end
    if EM2.Focus and EM2.Focus.ClearPopupFocus then EM2.Focus.ClearPopupFocus() end
end

--- Repaints an open popup. A box writes its number back with the next step, so an old one would undo what the menu set.
function Popups.Sync()
    EM2.UnitPopup.Sync()
    EM2.CastPopup.Sync()
    EM2.AuraPopup.Sync(true)
    EM2.ResourcePopup.Sync()
    if EM2.ExternalPopup.IsOpen() then EM2.ExternalPopup.Sync() end
    MSUF.Require("MSUF_EM2_SyncGFPopups", CALLER)()
end

function Popups.Open(key, anchorFrame)
    if type(key) ~= "string" or key == "" then return end
    local cfg = EM2.Registry and EM2.Registry.Get(key)
    local pType = cfg and cfg.popupType

    if not pType then
        if key == "player" or key == "target" or key == "focus" or key == "focustarget"
            or key == "targettarget" or key == "pet" or key == "pettarget"
            or key:match("^boss%d") or key:match("^arena%d") then
            pType = "unit"
        elseif key:sub(1, 8) == "castbar_" then
            pType = "castbar"
        elseif key:sub(1, 5) == "aura_" then
            pType = "aura"
        elseif key == "gf_party" or key == "gf_raid" or key == "gf_mythicraid" or key == "gf_priority" then
            pType = key
        end
    end

    -- Keep an already open raid preview alive when selecting it again.
    Popups.CloseAll(not (cfg and cfg.positionPopup) and pType or nil)

    if cfg and cfg.positionPopup then
        EM2.PositionPopup.Open(key)
    elseif pType == "external" then
        local external = EM2.ExternalElements
        if external and type(external.Select) == "function" then
            external.Select(key, "mover", anchorFrame)
        end
        if EM2.ExternalPopup then EM2.ExternalPopup.Open(key, anchorFrame) end
    elseif pType == "resource" and cfg.resourceKind == "trinket" then
        -- The arena PvP trinket edits in its arena frame popup's PvP Trinket card.
        local uf = MSUF.UF
        if EM2.UnitPopup then EM2.UnitPopup.Open("arena", (uf and uf.GetFrame("arena1")) or anchorFrame) end
    elseif pType == "resource" then
        if EM2.ResourcePopup then EM2.ResourcePopup.Open(key) end
    elseif pType == "unit" then
        ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
        ExportPublic("MSUF_EM2_ActiveAuraUnit", nil)
        local unit = key
        if key:match("^boss%d") then unit = "boss" end
        if key:match("^arena%d") then unit = "arena" end
        local frame = cfg and cfg.getFrame and cfg.getFrame()
        if EM2.UnitPopup then
            EM2.UnitPopup.Open(unit, frame or anchorFrame)
            if EM2.State then EM2.State.SetPopupOpen(true) end
        end
    elseif pType == "castbar" then
        ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
        ExportPublic("MSUF_EM2_ActiveAuraUnit", nil)
        local unit = key
        if key:sub(1, 8) == "castbar_" then unit = key:sub(9) end
        if type(unit) == "string" and unit:match("^boss%d+$") then unit = "boss" end
        if type(unit) == "string" and unit:match("^arena%d+$") then unit = "arena" end
        local frame = cfg and cfg.getFrame and cfg.getFrame()
        if EM2.CastPopup then EM2.CastPopup.Open(unit, frame or anchorFrame) end
    elseif pType == "aura" then
        local unit = key
        if key:sub(1, 5) == "aura_" then unit = key:sub(6) end
        local frame = cfg and cfg.getFrame and cfg.getFrame()
        if EM2.AuraPopup then EM2.AuraPopup.Open(unit, frame or anchorFrame) end
    elseif pType == "gf_party" or pType == "gf_raid" or pType == "gf_mythicraid" then
        ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
        ExportPublic("MSUF_EM2_ActiveAuraUnit", nil)
        local mode = (pType == "gf_raid") and "raid" or ((pType == "gf_mythicraid") and "mythicraid" or "party")
        MSUF.Require("MSUF_EM2_ShowGFPopup", CALLER)(mode)
        if EM2.State then EM2.State.SetPopupOpen(true) end
    elseif pType == "gf_priority" then
        ExportPublic("MSUF_EM2_ActiveAuraGroup", nil)
        ExportPublic("MSUF_EM2_ActiveAuraUnit", nil)
        EM2.PositionPopup.Open(key)
    end
    local opened = Popups.IsAnyOpen and Popups.IsAnyOpen() or false
    if opened then
        local db = DB()
        local general = db and db.general
        local sound = SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN
        if PlaySound and sound and (not general or general.muteMenuSounds ~= true) then
            PlaySound(sound)
        end
        if EM2.State then EM2.State.SetPopupOpen(true) end
        -- The selection follows the popup: a click on a castbar preview does not select
        -- first, and an aura group of this frame may still be selected.
        if cfg and EM2.Focus then
            local selected, component = EM2.Focus.GetSelection()
            if selected ~= key or component == "auras" then
                EM2.Focus.SetSelection(key, nil, nil, { source = "popup", menu = false })
            end
        end
        if EM2.Focus and EM2.Focus.SetPopupFocus then EM2.Focus.SetPopupFocus(key, anchorFrame) end
    end
    return opened
end

function Popups.IsAnyOpen()
    return (EM2.PositionPopup and EM2.PositionPopup.IsOpen())
        or (EM2.ExternalPopup and EM2.ExternalPopup.IsOpen())
        or (EM2.ResourcePopup and EM2.ResourcePopup.IsOpen())
        or (EM2.UnitPopup and EM2.UnitPopup.IsOpen())
        or (EM2.CastPopup and EM2.CastPopup.IsOpen())
        or (EM2.AuraPopup and EM2.AuraPopup.IsOpen())
        or MSUF.Require("MSUF_EM2_GFPopupIsOpen", CALLER)()
        or false
end

-- Compact native position editor; the shared shell and steppers stay lazy.
local PositionPopup, positionFrame = {}, nil
EM2.PositionPopup = PositionPopup
local PRIORITY_POSITION = { dbKey = "gf_priority", xKey = "offsetX", yKey = "offsetY",
    limit = 4000, title = "Priority Frames", page = "gf_priority" }
--- Page names the settings button opens ("Open <page> settings").
local POSITION_PAGE_LABEL = { gf_priority = "Priority", gameplay = "Gameplay" }

local function PositionSpec(key)
    if key == "gf_priority" then return PRIORITY_POSITION end
    local cfg = EM2.Registry.Get(key)
    return cfg and cfg.positionPopup
end

function PositionPopup.Sync(forceAxis, opening)
    local f = positionFrame
    if not (f and (opening or f:IsShown())) then return end
    local spec = PositionSpec(f._msufPositionKey)
    local db = spec and DB()
    db = db and db[spec.dbKey]
    if not db then return end
    -- Committed steps and history restores repaint while keyboard focus stays.
    Quick.SetBoxText(f.xBox, db[spec.xKey], forceAxis == true or forceAxis == "x")
    Quick.SetBoxText(f.yBox, db[spec.yKey], forceAxis == true or forceAxis == "y")
    --- Priority frames attached to another group take X/Y only with Placement "Free position".
    local attached = spec.dbKey == "gf_priority" and db.anchorMode ~= "FREE"
    f.positionRow:SetAlpha(attached and 0.4 or 1)
    f.reasonLine:SetReason(attached and Tr("Set in Placement ›") or nil, true)
    f.settingsBtn:ClearAllPoints()
    f.settingsBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 20, attached and -148 or -128)
    f:SetHeight((attached and 244 or 224) + Quick.ONLY_THIS_ROW)
    f._resetPosBtn:SetShown(spec.dbKey == "gf_priority")
    if f._refreshUndoRedo then f._refreshUndoRedo() end
end

local function ApplyPosition(axis)
    local f = positionFrame
    local spec = f and PositionSpec(f._msufPositionKey)
    local db = spec and DB()
    db = db and db[spec.dbKey]
    if not db then return end
    if BlockConfigCombatLocked() or not EM2.State.IsActive()
        or (spec.dbKey == "gf_priority" and db.anchorMode ~= "FREE") then
        PositionPopup.Sync(axis)
        return
    end
    local key = axis == "x" and spec.xKey or spec.yKey
    local value = tonumber((axis == "x" and f.xBox or f.yBox):GetText())
    if not value or value ~= value or value == math.huge or value == -math.huge then
        PositionPopup.Sync(axis)
        return
    end
    value = math.floor(math.max(-spec.limit, math.min(spec.limit, value)) + 0.5)
    if value ~= db[key] and EM2.Undo.BeginChange(spec.dbKey == "gf_priority" and "gf" or "gameplay",
        spec.dbKey == "gf_priority" and "priority" or Tr(spec.title), "Move") then
        -- FREE Priority retains its configured point/relativePoint, rather than
        -- party/raid's stable-grid position keys: edit its setter offsets verbatim.
        if spec.dbKey == "gf_priority" then
            MSUF.GF.SetPriorityOption(key, value)
        else
            MSUF.History.SetAdvancedValue(db, key, value, MSUF.MSUF_RequestGameplayApply)
        end
        EM2.Undo.CommitChange()
        U.SyncMoversAndNotify(f._msufPositionKey, true)
    end
    PositionPopup.Sync(axis)
end

local function OpenPositionSettings()
    if BlockConfigCombatLocked() then return end
    local key = positionFrame._msufPositionKey
    local spec = PositionSpec(key)
    EM2.Focus.SetSelection(key, spec.dbKey == "gf_priority" and "placement" or nil, nil, { source = "position-popup" })
    if EM2.Focus.OpenFullSettings(spec.page) then positionFrame:Hide() end
end

--- Priority frames only: the same reset as the toolbar's for this group.
local function ResetPositionPopup()
    local key = positionFrame._msufPositionKey
    if key ~= "gf_priority" or BlockConfigCombatLocked() then return end
    MSUF.Require("MSUF_GF_EM2_ResetPosition", CALLER)("priority")
    if EM2.Focus.NotifyPositionChanged then EM2.Focus.NotifyPositionChanged(key, true) end
    PositionPopup.Sync(true)
end

function PositionPopup.Open(key)
    local spec = PositionSpec(key)
    if not spec or BlockConfigCombatLocked() then return false end
    if not positionFrame then
        -- Unnamed: this popup adds no public frame global.
        positionFrame = Quick.CreateShell(nil, { width = 440, height = 224 + Quick.ONLY_THIS_ROW, liveStatus = true })
        local f = positionFrame
        f._titleFS:SetPoint("TOPRIGHT", f, "TOPRIGHT", -44, -20)
        f._titleFS:SetWordWrap(false)
        f._titleFS:SetJustifyH("LEFT")
        f._liveStatus:ClearAllPoints()
        f._liveStatus:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -50)
        f.positionRow = Quick.ValuePairAt(f, f, 20, -82,
            "X", "xBox", function() ApplyPosition("x") end,
            "Y", "yBox", function() ApplyPosition("y") end, { rowWidth = 400, boxWidth = 64 })
        f.xBox._msufStep, f.yBox._msufStep = 1, 1
        f.reasonLine = Quick.ReasonLine(f, OpenPositionSettings)
        f.reasonLine:SetPoint("TOPLEFT", f, "TOPLEFT", 20, -118)
        f.settingsBtn = Quick.ButtonAt(f, "Open settings", 20, -128, 400, 32, OpenPositionSettings)
        Quick.AddFooterControls(f, { anchor = "BOTTOM", onResetPosition = ResetPositionPopup })
        if EM2.AttachPopupScaleGrip then
            EM2.AttachPopupScaleGrip(f, function(frame)
                local cfg = EM2.Registry.Get(frame._msufPositionKey)
                return cfg and cfg.peekFrame and cfg.peekFrame()
            end)
        end
    end
    positionFrame._msufPositionKey = key
    positionFrame._titleFS:SetText(Tr(spec.title))
    Quick.SetButtonText(positionFrame.settingsBtn,
        Tr("Open %s settings"):format(Tr(POSITION_PAGE_LABEL[spec.page] or spec.title)))
    -- Use the final height, including the attached-priority notice, on first paint.
    PositionPopup.Sync(nil, true)
    positionFrame:Show()
    return true
end
function PositionPopup.Close() if positionFrame then positionFrame:Hide() end end
function PositionPopup.IsOpen() return positionFrame and positionFrame:IsShown() or false end
--- nil until the first open; the gamepad watches it here (Game/Forever/PadEditMode.lua).
function PositionPopup.GetFrame() return positionFrame end

--- Unit frame popup (EM2.UnitPopup).
local floor = math.floor
local max, min = math.max, math.min
local function Conf(k)
    local db=DB()
    return db and db[k]
end
local CK = U.NormalizeUnitKey
local UnitLabel = U.UnitLabel
local UnitPageKey = U.UnitPageKey
local UNIT_COPY_TARGETS = {}
do
    --- Only units this client has: "All units" would otherwise create focus,
    --- boss or arena tables on clients without them (Client.SupportsUnit).
    local client = MSUF and MSUF.Client
    for _, target in ipairs({
        { key="player", label="Player" },
        { key="target", label="Target" },
        { key="focus", label="Focus" },
        { key="focustarget", label="Focus Target" },
        { key="targettarget", label="Target of Target" },
        { key="pet", label="Pet" },
        { key="pettarget", label="Pet Target" },
        { key="boss", label="Boss" },
        { key="arena", label="Arena" },
    }) do
        if not (client and client.SupportsUnit) or client.SupportsUnit(target.key) then
            UNIT_COPY_TARGETS[#UNIT_COPY_TARGETS + 1] = target
        end
    end
end
local San = Quick.San
local CanDetachUnitPowerBar = MSUF.Require("MSUF_CanDetachUnitPowerBar", CALLER)
local function CanDetachPower(key)
    return CanDetachUnitPowerBar(key) == true
end
local pf
local Sync
local UnitSectionForComponent = U.UnitSectionForComponent
local SyncMovers = U.SyncMovers
local NotifyPositionChanged = U.NotifyPositionChanged
local FramePositionValues = U.FramePositionValues
local TranslateFramePosition = U.TranslateFramePosition

local function FrameForUnitKey(key)
    local uf = MSUF and MSUF.UF
    if uf and type(uf.GetFrame) == "function" then
        local frame = uf.GetFrame(key)
        if frame then return frame end
    end
    local frames = uf and uf.frames or MSUF.Require("MSUF_UnitFrames", CALLER)
    return key and frames[key] or nil
end

local function ApplyPowerLayoutForUnitKey(key, detached)
    local ApplyService = MSUF.ApplyService
    local applied
    if ApplyService and type(ApplyService.ApplyPowerLayout) == "function" then
        applied = ApplyService.ApplyPowerLayout(key, detached == true, true)
    else
        applied = MSUF.Require("MSUF_ApplyPowerBarEmbedLayout_ForUnitKey", CALLER)(key, true)
    end
    U.RepaintEditSamples(key)
    return applied
end

--- Arena frames: the PvP trinket icon's switch, size, layer and offset, the
--- keys the Arena page's PvP Trinket section writes. The trinket runtime
--- (MSUF.ArenaTrinkets) owns the factory values and limits; the unit-frame
--- apply re-places the live icons and their Edit Mode preview.
local TRINKET_PANEL_HEIGHT = 128
local function TrinketPanelHeight(key)
    return (key == "arena" and pf and pf.trinketPanel) and (TRINKET_PANEL_HEIGHT + 8) or 0
end

local function BoxWhole(box, low, high, current)
    local value = tonumber(box and box:GetText())
    if not value then return current end
    return floor(max(low, min(high, value)) + 0.5)
end

local function BoxLayer(box, current)
    -- Other fields commit the whole popup. Keep an untouched legacy zero.
    if current == 0 and not Quick.IsBoxEdited(box) then return current end
    return BoxWhole(box, 1, 30, current)
end

-- Stack spacing changes the distance between frames, never the first frame's
-- anchor or dimensions. Keep it independent of the position/size commit.
local Spacing = MSUF.UnitFrameSpacing
local function ApplySpacing()
    if BlockConfigCombatLocked() then return end
    local key = pf and pf.unit and CK(pf.unit)
    local fallback = Spacing.fallback[key]
    local conf = fallback and Conf(key)
    if not conf then return end
    local current = tonumber(conf.spacing) or fallback
    local value = BoxWhole(pf.spacingBox, Spacing.min, Spacing.max, current)
    Quick.SetBoxText(pf.spacingBox, value, true)
    if value == current then return end
    UndoBeforeChange("unit", key)
    conf.spacing = value
    if not ApplySettingsForKeySafe(key) then ApplyAllSettingsSafe() end
    SyncMovers()
    RefreshUFPreview("EM2_UNIT_POPUP_SPACING", key)
    EM2.Focus.NotifySettingChanged()
end

local function SyncSpacing(key, conf)
    local fallback = Spacing.fallback[key]
    local stacked = fallback ~= nil
    if pf.spacingRow:IsShown() ~= stacked then
        pf.spacingRow:SetShown(stacked)
        pf.detachBtn:ClearAllPoints()
        pf.detachBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", stacked and 328 or 174, -300)
    end
    if stacked then
        local box = pf.spacingBox
        local value = tonumber(conf.spacing) or fallback
        -- A menu wheel edit can leave this box focused. Preserve typing only
        -- while the saved value still matches what the popup last displayed.
        Quick.SetBoxText(box, value, tonumber(box._msufShownText) ~= value)
    end
end

local function ApplyTrinket()
    if BlockConfigCombatLocked() then return end
    local key = pf and pf.unit and CK(pf.unit)
    local conf = key == "arena" and Conf(key) or nil
    if not conf then return end
    MSUF.Require("MSUF_EM_UndoBeforeChange", CALLER)("unit", key)
    local limits = MSUF.ArenaTrinkets.LIMITS
    conf.showTrinket = pf.trinketShowBtn._checked == true
    conf.trinketSize = BoxWhole(pf.trinketSizeBox, limits.sizeMin, limits.sizeMax, conf.trinketSize)
    conf.trinketLayer = BoxLayer(pf.trinketLayerBox, conf.trinketLayer)
    conf.trinketOffsetX = BoxWhole(pf.trinketXBox, -limits.offset, limits.offset, conf.trinketOffsetX)
    conf.trinketOffsetY = BoxWhole(pf.trinketYBox, -limits.offset, limits.offset, conf.trinketOffsetY)
    if not ApplySettingsForKeySafe(key) then ApplyAllSettingsSafe() end
    RefreshUFPreview("EM2_UNIT_POPUP_TRINKET", key)
    if pf:IsShown() then Sync() end
end

--- Shows the card for the arena popup only, below the detached power bar card
--- when that one is open, and fills it from the profile.
local function SyncTrinketPanel(key, conf)
    local panel = pf.trinketPanel
    if not panel then return end
    panel:SetShown(key == "arena")
    if key ~= "arena" then return end
    panel:ClearAllPoints()
    if pf.dpbPanel and pf.dpbPanel:IsShown() then
        panel:SetPoint("TOPLEFT", pf.dpbPanel, "BOTTOMLEFT", 0, -8)
    else
        panel:SetPoint("TOPLEFT", pf, "TOPLEFT", 20, -340)
    end
    local defaults = MSUF.ArenaTrinkets.DEFAULTS
    pf.trinketShowBtn:SetCheckedVisual(conf.showTrinket ~= false)
    Quick.SetBoxText(pf.trinketSizeBox, conf.trinketSize or defaults.size)
    Quick.SetBoxText(pf.trinketLayerBox, conf.trinketLayer or defaults.layer)
    Quick.SetBoxText(pf.trinketXBox, conf.trinketOffsetX or defaults.x)
    Quick.SetBoxText(pf.trinketYBox, conf.trinketOffsetY or defaults.y)
end

local function IsManualDetachedWidth(key, conf)
    local liveDB = DB()
    return tostring(MSUF.UF.Shared.DetachedPowerWidthMode(key, conf, liveDB and liveDB.bars)):lower() == "manual"
end

local function IsPlayerDetachedOrb(unit, conf)
    if unit ~= "player" or not conf then return false end
    return MSUF.Require("MSUF_UF_NormalizeDetachedPowerShape", CALLER)(conf.detachedPowerBarShape) == "ORB"
end

local function EnforceSizeRatio(changed, conf)
    Quick.EnforceSizeRatio(pf, changed, conf.width, conf.height, SizeBounds.minW, SizeBounds.maxW, SizeBounds.minH, SizeBounds.maxH)
end

local function Apply()
    if BlockConfigCombatLocked() then return end
    if not pf or not pf.unit then return end
    local key=CK(pf.unit)
    local conf=key and Conf(key)
    if not conf then
        return
    end
    UndoBeforeChange("unit", key)
    local frame = FrameForUnitKey(key) or pf.parent
    local currentX, currentY = tonumber(conf.offsetX or conf.x) or 0, tonumber(conf.offsetY or conf.y) or 0
    local displayX = pf.xBox and tonumber(pf.xBox:GetText())
    local displayY = pf.yBox and tonumber(pf.yBox:GetText())
    local oldWidth, oldHeight = conf.width, conf.height
    -- Another control can save a size still being typed; the locked ratio holds there too.
    local widthEdited, heightEdited = Quick.IsBoxEdited(pf.wBox), Quick.IsBoxEdited(pf.hBox)
    if widthEdited ~= heightEdited then EnforceSizeRatio(widthEdited and "width" or "height", conf) end
    local w=pf.wBox and tonumber(pf.wBox:GetText())
    if w then
        conf.width=floor(max(SizeBounds.minW,min(SizeBounds.maxW,w))+0.5)
    end
    local h=pf.hBox and tonumber(pf.hBox:GetText())
    if h then
        conf.height=floor(max(SizeBounds.minH,min(SizeBounds.maxH,h))+0.5)
    end
    -- Keep the center the user just positioned in this popup. A size-only
    -- edit still preserves the inner edge of a pair of unit frames.
    local editedX = displayX and Quick.IsBoxEdited(pf.xBox)
    local resizeX
    if conf.width == oldWidth and conf.height == oldHeight then
        -- A live anchor can move between opening the popup and pressing Enter.
        -- Only a resize should restore an untouched screen coordinate.
        if not editedX then displayX = nil end
        if not Quick.IsBoxEdited(pf.yBox) then displayY = nil end
    elseif not editedX and pf._placedX ~= currentX then
        resizeX = U.FrameResizeReferenceX(frame)
        if resizeX ~= nil then currentX = San(currentX, 0) end
    else
        resizeX = false
    end
    if conf.powerBarDetached and CanDetachPower(key) then
        local manualDetachedWidthSelected = false
        local isOrb = IsPlayerDetachedOrb(key, conf)
        local dx=pf.dpbXBox and tonumber(pf.dpbXBox:GetText())
        if dx then
            conf.detachedPowerBarOffsetX=San(dx,0)
        end
        local dy=pf.dpbYBox and tonumber(pf.dpbYBox:GetText())
        if dy then
            conf.detachedPowerBarOffsetY=San(dy,-4)
        end
        if isOrb then
            local orb = pf.dpbOrbBox and tonumber(pf.dpbOrbBox:GetText())
            if orb then conf.detachedPowerOrbSize = floor(max(20, min(160, orb)) + 0.5) end
        else
            -- A manual edit must not overwrite this unit's cooldown source.
            if IsManualDetachedWidth(key, conf) then
                local dw=pf.dpbWBox and tonumber(pf.dpbWBox:GetText())
                if dw then
                    dw = floor(max(10,min(800,dw))+0.5)
                    local original = tonumber(pf._msufDetachedWidthOriginal)
                    manualDetachedWidthSelected = original ~= nil and dw ~= original
                    conf.detachedPowerBarWidth = dw
                    if manualDetachedWidthSelected then
                        if key == "player" then conf.detachedPowerBarSyncClassPower = false end
                        if pf.dpbSyncBtn and pf.dpbSyncBtn.SetCheckedVisual then pf.dpbSyncBtn:SetCheckedVisual(false) end
                    end
                    pf._msufDetachedWidthOriginal = dw
                end
            end
            local dh=pf.dpbHBox and tonumber(pf.dpbHBox:GetText())
            if dh then
                conf.detachedPowerBarHeight=floor(max(2,min(800,dh))+0.5)
            end
        end
        conf.detachedPowerBarFrameLevelOffset = BoxLayer(pf.dpbLevelBox, conf.detachedPowerBarFrameLevelOffset)
        if pf.dpbTextBtn then conf.detachedPowerBarTextOnBar = pf.dpbTextBtn._checked and true or false end
        if key == "player" then
            if not isOrb and pf.dpbSyncBtn and not manualDetachedWidthSelected then
                conf.detachedPowerBarSyncClassPower = pf.dpbSyncBtn._checked and true or false
            end
            if pf.dpbAnchorBtn then conf.detachedPowerBarAnchorToClassPower = pf.dpbAnchorBtn._checked and true or false end
        end
    end
    --- Direct SetSize: UF.MarkDirty only refreshes health/power/text,
    --- not frame dimensions. Apply width/height immediately.
    if frame and conf.width and conf.height then
        frame:SetSize(conf.width, conf.height)
    end
    conf.offsetX, conf.offsetY = TranslateFramePosition(frame, currentX, currentY, displayX, displayY, resizeX)
    if editedX or pf._placedX == currentX then pf._placedX = conf.offsetX end
    if frame and frame.ForceUpdate then frame:ForceUpdate("EM2_UNIT_POPUP") end
    --- Full layout re-apply (power bar embed, text anchors, borders, etc.)
    if not ApplySettingsForKeySafe(key, true) then
        ApplyAllSettingsSafe()
    end
    MSUF.Require("MSUF_ForceTextLayoutForUnitKey", CALLER)(key)
    --- Clear PBEmbedLayout stamp so width/height changes are re-applied
    if frame then
        local cs=MSUF.Cache
        if cs and cs.ClearStamp then
            cs.ClearStamp(frame, "PBEmbedLayout")
        end
    end
    ApplyPowerLayoutForUnitKey(key, conf.powerBarDetached == true and CanDetachPower(key))
    if pf._refreshVisibility then pf._refreshVisibility() end
    SyncMovers()
    RefreshUFPreview("EM2_UNIT_POPUP_APPLY", key)
    NotifyPositionChanged(key, true)
    if pf and pf:IsShown() then Sync() end
end

local function StepX(amount)
    if BlockConfigCombatLocked() or not (pf and pf.unit) then return false end
    local key = CK(pf.unit)
    local conf = key and Conf(key)
    if not conf then return false end
    local frame = FrameForUnitKey(key) or pf.parent
    local current = tonumber(conf.offsetX or conf.x) or 0
    local nextX = U.StepFrameOffsetX(frame, current, amount)
    if nextX == current then return false end
    UndoBeforeChange("unit", key)
    conf.offsetX = nextX
    pf._placedX = nextX
    if not ApplySettingsForKeySafe(key) then ApplyAllSettingsSafe() end
    SyncMovers()
    RefreshUFPreview("EM2_UNIT_POPUP_APPLY", key)
    NotifyPositionChanged(key, true)
    if pf:IsShown() then Sync(true) end
    return true
end

function Sync(committedX)
    if not pf or not pf.unit then return end
    local key=CK(pf.unit)
    local conf=key and Conf(key)
    if not conf then
        return
    end
    if pf._titleFS then pf._titleFS:SetText(string.format(Tr("%s Frame"), Tr(UnitLabel(key)))) end
    Quick.SetButtonText(pf.settingsBtn, Tr("Open %s settings"):format(Tr(UnitLabel(key))))
    local frame = FrameForUnitKey(key) or pf.parent
    local x, y, width, height = FramePositionValues(frame)
    Quick.SetBoxText(pf.xBox,x ~= nil and x or San(conf.offsetX,0), committedX)
    Quick.SetBoxText(pf.yBox,y ~= nil and y or San(conf.offsetY,0))
    local shownWidth = conf.width or width or (frame and frame:GetWidth()) or 250
    local shownHeight = conf.height or height or (frame and frame:GetHeight()) or 40
    Quick.SetBoxText(pf.wBox, shownWidth)
    Quick.SetBoxText(pf.hBox, shownHeight)
    Quick.PaintScreenSize(pf, frame, shownWidth, shownHeight)
    if pf.detachBtn and pf.detachBtn.SetCheckedVisual then
        local canDetach = CanDetachPower(key)
        local detachedOn = canDetach and conf.powerBarDetached == true
        pf.detachBtn:SetShown(canDetach)
        pf.detachBtn:SetCheckedVisual(detachedOn)
        if pf.dpbPanel then
            pf.dpbPanel:SetShown(detachedOn)
            --- Keep the detail panel between the quiet detach action and the pinned footer.
            pf:SetHeight((detachedOn and (key == "player" and 620 or 584) or (canDetach and 410 or 370))
                + TrinketPanelHeight(key))
            if detachedOn then pf.dpbPanel:SetHeight(key == "player" and 220 or 184) end
        end
        if detachedOn then
            local isPlayer = key == "player"
            local isOrb = isPlayer and IsPlayerDetachedOrb(key, conf)
            Quick.SetBoxText(pf.dpbXBox, San(conf.detachedPowerBarOffsetX, 0))
            Quick.SetBoxText(pf.dpbYBox, San(conf.detachedPowerBarOffsetY, -4))
            if isOrb then
                Quick.SetBoxText(pf.dpbOrbBox, floor(max(20, min(160, tonumber(conf.detachedPowerOrbSize) or 54)) + 0.5))
            else
                local detachedWidth = floor(max(10, min(800, tonumber(conf.detachedPowerBarWidth or conf.width) or 250)) + 0.5)
                Quick.SetBoxText(pf.dpbWBox, detachedWidth)
                pf._msufDetachedWidthOriginal = detachedWidth
                Quick.SetStepperEnabled(pf.dpbWBox, IsManualDetachedWidth(key, conf), pf.dpbWBoxLabel)
                Quick.SetBoxText(pf.dpbHBox, conf.detachedPowerBarHeight or 6)
            end
            Quick.SetBoxText(pf.dpbLevelBox, conf.detachedPowerBarFrameLevelOffset or 6)
            if pf.dpbTextBtn and pf.dpbTextBtn.SetCheckedVisual then
                pf.dpbTextBtn:SetCheckedVisual(conf.detachedPowerBarTextOnBar == true)
            end
            if pf.dpbSyncBtn then
                pf.dpbSyncBtn:SetShown(isPlayer and not isOrb)
                if pf.dpbSyncBtn.SetCheckedVisual then
                    pf.dpbSyncBtn:SetCheckedVisual(isPlayer and not isOrb and conf.detachedPowerBarSyncClassPower ~= false)
                end
            end
            if pf.dpbAnchorBtn then
                pf.dpbAnchorBtn:SetShown(isPlayer)
                if pf.dpbAnchorBtn.SetCheckedVisual then pf.dpbAnchorBtn:SetCheckedVisual(isPlayer and conf.detachedPowerBarAnchorToClassPower == true) end
            end
            local firstY = isPlayer and -92 or -72
            if pf.dpbXYRow then
                pf.dpbXYRow:ClearAllPoints()
                pf.dpbXYRow:SetPoint("TOPLEFT", pf.dpbPanel, "TOPLEFT", 16, firstY)
            end
            if pf.dpbWHRow then
                pf.dpbWHRow:SetShown(not isOrb)
                pf.dpbWHRow:ClearAllPoints()
                pf.dpbWHRow:SetPoint("TOPLEFT", pf.dpbPanel, "TOPLEFT", 16, firstY - 36)
            end
            if pf.dpbOrbRow then
                pf.dpbOrbRow:SetShown(isOrb)
                pf.dpbOrbRow:ClearAllPoints()
                pf.dpbOrbRow:SetPoint("TOPLEFT", pf.dpbPanel, "TOPLEFT", 16, firstY - 36)
            end
            if pf.dpbLayerRow then
                pf.dpbLayerRow:ClearAllPoints()
                pf.dpbLayerRow:SetPoint("TOPLEFT", pf.dpbPanel, "TOPLEFT", 16, firstY - 72)
            end
        end
    end
    SyncSpacing(key, conf)
    SyncTrinketPanel(key, conf)
end

local function SetHUDStatus(text, kind)
    MSUF.Require("MSUF_EM2_SetHUDStatus", CALLER)(Tr(text), kind)
end

local function ApplyMenu2UnitSelection(component, slot)
    if not pf or not pf.unit then return nil end
    local key = CK(pf.unit)
    if not key then return nil end
    local pageKey = UnitPageKey(key)
    local sectionId = UnitSectionForComponent(component)

    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(key, component, slot, { source = "unit-popup", menu = false })
    end

    if U.SetMenuFocusRequest then U.SetMenuFocusRequest({
        key = key,
        component = component,
        slot = slot,
        pageKey = pageKey,
        sectionId = sectionId,
        source = "unit-popup",
    }) end

    local M = MSUF.MSUF2
    if M and (component == "name" or component == "hp" or component == "power") then
        U.SyncUnitTextMenuState(M, key, component, slot)
    end

    return key
end

--- Writes the boxes before another action reads the profile, but only when
--- one holds an edit: Apply always opens an undo entry.
local function ApplyPendingEdits()
    if not pf then return end
    if pf.spacingRow:IsShown() and Quick.IsBoxEdited(pf.spacingBox) then ApplySpacing() end
    if Quick.HasEditedBox and Quick.HasEditedBox(pf.trinketSizeBox, pf.trinketLayerBox, pf.trinketXBox, pf.trinketYBox) then
        ApplyTrinket()
    end
    if Quick.HasEditedBox and not Quick.HasEditedBox(pf.xBox, pf.yBox, pf.wBox, pf.hBox,
        pf.dpbXBox, pf.dpbYBox, pf.dpbWBox, pf.dpbHBox, pf.dpbLevelBox) then return end
    Apply()
end

local function OpenMenu2Page(pageKey, component, slot)
    if not pf or not pf.unit then return end
    ApplyPendingEdits()
    local key = ApplyMenu2UnitSelection(component, slot)
    pageKey = pageKey or UnitPageKey(key or CK(pf.unit))
    Quick.OpenPage(pageKey, pf)
end

local function OpenMenu2Settings()
    OpenMenu2Page(nil, "frame")
end

--- The Cast button asks every time: this frame's castbar or the castbar settings all frames share.
local function CastMenuEntries()
    return {
        { key = "unit", label = Tr("%s Castbar"):format(Tr(UnitLabel(CK(pf.unit)))) },
        { key = "all", label = Tr("%s Castbar"):format(Tr("All frames")) },
    }
end

local function CastMenuSelect(entry)
    if entry.key == "unit" then return OpenMenu2Page(nil, "castbar") end
    if not pf or not pf.unit then return end
    ApplyPendingEdits()
    EM2.CastPopup.OpenAllFramesCastbar(pf)
end

local function ApplyDetachPower(checked)
    if BlockConfigCombatLocked() then return end
    if not pf or not pf.unit then return end
    local key = CK(pf.unit)
    if not CanDetachPower(key) then return end
    local conf = key and Conf(key)
    if not conf then return end
    UndoBeforeChange("unit", key)
    conf.powerBarDetached = checked and true or false
    if conf.powerBarDetached then
        conf.detachedPowerBarOffsetX = tonumber(conf.detachedPowerBarOffsetX) or 0
        conf.detachedPowerBarOffsetY = tonumber(conf.detachedPowerBarOffsetY) or -4
        conf.detachedPowerBarWidth = tonumber(conf.detachedPowerBarWidth) or tonumber(conf.width) or 250
        conf.detachedPowerBarHeight = tonumber(conf.detachedPowerBarHeight) or 6
        conf.detachedPowerBarFrameLevelOffset = tonumber(conf.detachedPowerBarFrameLevelOffset) or 6
        if key == "player" and conf.detachedPowerBarSyncClassPower == nil then conf.detachedPowerBarSyncClassPower = true end
    end
    if not ApplySettingsForKeySafe(key, true) then ApplyAllSettingsSafe() end
    ApplyPowerLayoutForUnitKey(key, conf.powerBarDetached == true)
    if pf.parent and pf.parent.ForceUpdate then pf.parent:ForceUpdate("EM2_UNIT_POPUP_DETACH") end
    SyncMovers()
    RefreshUFPreview("EM2_UNIT_POPUP_DETACH", key)
    SetHUDStatus(checked and "Detached power bar" or "Embedded power bar", "ok")
    Sync()
end

local function ResetPosition()
    if BlockConfigCombatLocked() then return end
    if not pf or not pf.unit then return end
    local key = CK(pf.unit)
    local conf = key and Conf(key)
    if not conf then return end
    if not U.CanResetUnitPosition(key) then
        SetHUDStatus("Reset unavailable", "warn")
        return
    end
    UndoBeforeChange("unit", key)
    pf._placedX = nil
    MSUF.Require("MSUF_ResetFramePlace", CALLER)(key, conf)
    if not ApplySettingsForKeySafe(key) then ApplyAllSettingsSafe() end
    if pf.parent and pf.parent.ForceUpdate then pf.parent:ForceUpdate("EM2_UNIT_POPUP_RESETPOS") end
    SyncMovers()
    RefreshUFPreview("EM2_UNIT_POPUP_RESETPOS", key)
    NotifyPositionChanged(key, true)
    if pf and pf:IsShown() then Sync() end
end

--- Copies the source frame's size only. Position is deliberately excluded so a
--- size copy cannot unexpectedly move another frame. The unit page copy dialog
--- ("Frame Size") holds the same contract -- placement stays independently editable.
--- A single target has one undo entry; Copy All wraps the whole operation.
--- The source's pending edits are written once before the first copy.
local function CopySizeTo(targetKey, skipHistory)
    if BlockConfigCombatLocked() then return end
    if not pf or not pf.unit or not targetKey then return end
    local db = DB()
    if not db then return end
    local srcKey = CK(pf.unit)
    local src = srcKey and db[srcKey]
    if not src or targetKey == srcKey then return end
    if not skipHistory then UndoBeforeChange("unit", targetKey) end
    local dst = db[targetKey]
    if not dst then
        db[targetKey] = {}
        dst = db[targetKey]
    end
    if src.width ~= nil then dst.width = floor(max(SizeBounds.minW, min(SizeBounds.maxW, tonumber(src.width) or 250)) + 0.5) end
    if src.height ~= nil then dst.height = floor(max(SizeBounds.minH, min(SizeBounds.maxH, tonumber(src.height) or 40)) + 0.5) end
    local applied = ApplySettingsForKeySafe(targetKey, true)
    ApplyPowerLayoutForUnitKey(targetKey, dst.powerBarDetached == true and CanDetachPower(targetKey))
    if not applied then ApplyAllSettingsSafe() end
    SyncMovers()
    RefreshUFPreview("EM2_UNIT_POPUP_COPY_SIZE", targetKey)
    if EM2.Focus and EM2.Focus.Pulse then EM2.Focus.Pulse(targetKey, "frame", nil, { source = "unit-copy", duration = 0.32 }) end
    SetHUDStatus("Copied frame size", "ok")
    Sync()
end



local function ApplySize(changed)
    EnforceSizeRatio(changed, Conf(CK(pf.unit)) or {})
    Apply()
end

local function ToggleSizeRatio(checked)
    if pf then Quick.LockSizeRatio(pf, checked) end
end

--- The arena-only PvP Trinket card; SyncTrinketPanel places and fills it.
local function BuildTrinketPanel(toggleOpts)
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, pf, "BackdropTemplate"))
    panel:SetSize(520, TRINKET_PANEL_HEIGHT)
    PixelLayoutRegion(panel, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    panel:SetBackdropColor(C.cardBg[1], C.cardBg[2], C.cardBg[3], 0.58)
    panel:SetBackdropBorderColor(C.cardEdge[1], C.cardEdge[2], C.cardEdge[3], 0.72)
    Menu2Style.Card(panel)
    local title = FS(panel, "body", C.white)
    title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -12)
    title:SetText(Tr("PvP Trinket"))
    pf.trinketShowBtn = Quick.ToggleAt(panel, "Show PvP trinket", 292, -6, 212, 30, ApplyTrinket, toggleOpts)
    Quick.ValuePairAt(pf, panel, 16, -44, "Size", "trinketSizeBox", ApplyTrinket, "Layer", "trinketLayerBox", ApplyTrinket)
    Quick.ValuePairAt(pf, panel, 16, -80, "X", "trinketXBox", ApplyTrinket, "Y", "trinketYBox", ApplyTrinket)
    panel:Hide()
    pf.trinketPanel = panel
end

local function Build()
    if pf then return pf end
    RefreshPalette()
    local toggleOpts = {
        palette = C,
        sync = function() if pf and pf:IsShown() then Sync() end end,
    }

    pf = Quick.CreateShell("MSUF_EM2_UnitPopup", {
        width = 560,
        height = 410,
        title = "Frame",
        liveStatus = true,
        hoverSource = "unit-popup",
        blocker = BlockConfigCombatLocked,
    })

    local function WirePopupFocus(btn, component, slot)
        return U.WirePopupFocus and U.WirePopupFocus(btn, function() return pf and pf.unit and CK(pf.unit) end, component, "unit-popup", slot) or btn
    end

    local function CopyMenuEntries()
        local entries = { { key = "__all__", label = "All units", highlight = true } }
        local srcKey = pf and pf.unit and CK(pf.unit)
        for _, target in ipairs(UNIT_COPY_TARGETS) do
            if target.key ~= srcKey then entries[#entries + 1] = target end
        end
        return entries
    end

    local function CopyMenuSelect(entry)
        if BlockConfigCombatLocked() then return end
        ApplyPendingEdits()
        if entry.key == "__all__" then
            local srcKey = pf and pf.unit and CK(pf.unit)
            if not srcKey or not EM2.Undo.BeginChange("units", "all", "Change") then return end
            for _, target in ipairs(UNIT_COPY_TARGETS) do
                if target.key ~= srcKey then CopySizeTo(target.key, true) end
            end
            EM2.Undo.CommitChange()
        else
            CopySizeTo(entry.key)
        end
    end

    Quick.ValueCard(pf, pf, 20, -58, 208, "Position", {
        { label = "X", key = "xBox", onChanged = Apply, onStep = StepX },
        { label = "Y", key = "yBox", onChanged = Apply },
    }, { height = 132, boxWidth = 64 })
    local sizeCard = Quick.ValueCard(pf, pf, 240, -58, 300, "Size", {
        { label = "Width", key = "wBox", onChanged = function() ApplySize("width") end },
        { label = "Height", key = "hBox", onChanged = function() ApplySize("height") end },
    }, { height = 132, boxWidth = 64, controlsRightInset = 88 })
    Quick.AddScreenSizeReadout(pf, sizeCard)
    pf.ratioBtn = Quick.ToggleAt(sizeCard, "Lock ratio", 208, -80, 80, 32, ToggleSizeRatio, toggleOpts)

    WirePopupFocus(Quick.ButtonAt(pf, "Power", 20, -204, 124, 34, function() OpenMenu2Page(nil, "powerbar") end), "powerbar")
    WirePopupFocus(Quick.ButtonAt(pf, "Text", 152, -204, 124, 34, function() OpenMenu2Page(nil, "text") end), "text")
    pf.auraSettingsBtn = WirePopupFocus(Quick.ButtonAt(pf, "Auras", 284, -204, 124, 34, function() OpenMenu2Page(nil, "auras") end), "auras")
    pf.castSettingsBtn = WirePopupFocus((Quick.MenuButtonAt(pf, "Cast", 416, -204, 124, 34, CastMenuEntries, CastMenuSelect,
        { palette = C, flashSelection = false })), "castbar")

    pf.settingsBtn = WirePopupFocus(Quick.ButtonAt(pf, "Open settings", 20, -250, 334, 36, OpenMenu2Settings,
        { variant = "primary" }), "frame")
    Quick.MenuButtonAt(pf, "Copy size to…", 366, -250, 174, 36, CopyMenuEntries, CopyMenuSelect, { palette = C })
    pf.spacingRow = Quick.SingleValueAt(pf, pf, 32, -299, "Spacing", "spacingBox", ApplySpacing, { rowWidth = 284 })
    pf.spacingRow:Hide()
    pf.detachBtn = Quick.ToggleAt(pf, "Detach power bar", 174, -300, 212, 30, ApplyDetachPower, toggleOpts)

    pf.dpbPanel = PixelLayoutRegion(CreateFrame("Frame", nil, pf, "BackdropTemplate"))
    pf.dpbPanel:SetPoint("TOPLEFT", pf, "TOPLEFT", 20, -340)
    pf.dpbPanel:SetSize(520, 220)
    PixelLayoutRegion(pf.dpbPanel, "SetBackdrop", { bgFile=W8, edgeFile=W8, edgeSize=1, insets={left=1,right=1,top=1,bottom=1} })
    pf.dpbPanel:SetBackdropColor(C.cardBg[1], C.cardBg[2], C.cardBg[3], 0.58)
    pf.dpbPanel:SetBackdropBorderColor(C.cardEdge[1], C.cardEdge[2], C.cardEdge[3], 0.72)
    Menu2Style.Card(pf.dpbPanel)
    local dpbTitle = FS(pf.dpbPanel, "body", C.white)
    dpbTitle:SetPoint("TOPLEFT", pf.dpbPanel, "TOPLEFT", 16, -12)
    dpbTitle:SetText(Tr("Detached power bar"))
    local dpbHint = FS(pf.dpbPanel, "caption", C.muted)
    dpbHint:SetPoint("LEFT", dpbTitle, "RIGHT", 12, 0)
    dpbHint:SetText(Tr("position, size and layer"))
    pf.dpbTextBtn = Quick.ToggleAt(pf.dpbPanel, "Text on bar", 16, -36, 112, 30, Apply, toggleOpts)
    pf.dpbSyncBtn = Quick.ToggleAt(pf.dpbPanel, "Same width as class resource", 136, -36, 196, 30, Apply, toggleOpts)
    pf.dpbAnchorBtn = Quick.ToggleAt(pf.dpbPanel, "Attach to class resource", 340, -36, 164, 30, Apply, toggleOpts)
    pf.dpbXYRow = Quick.ValuePairAt(pf, pf.dpbPanel, 16, -92, "X", "dpbXBox", Apply, "Y", "dpbYBox", Apply)
    pf.dpbWHRow = Quick.ValuePairAt(pf, pf.dpbPanel, 16, -126, "Width", "dpbWBox", Apply, "Height", "dpbHBox", Apply)
    pf.dpbOrbRow = Quick.SingleValueAt(pf, pf.dpbPanel, 16, -126, "Orb size", "dpbOrbBox", Apply)
    pf.dpbOrbRow:Hide()
    pf.dpbLayerRow = Quick.SingleValueAt(pf, pf.dpbPanel, 16, -160, "Layer", "dpbLevelBox", Apply)
    do
        local ui = MSUF.UI
        local info
        -- The layer overview opens with this unit's detached power bar selected.
        local focus = { resolve = function()
            return pf.unit and ("unit." .. CK(pf.unit) .. ".detachedPowerBarFrameLevelOffset") or nil
        end }
        local function ShowLayers(self)
            local show = MSUF.Optional("MSUF_ShowLayerOverview")
            if type(show) == "function" then show(self, focus) end
        end
        if ui and type(ui.Button) == "function" then
            info = ui.Button(pf.dpbLayerRow, "", 20, 20, {
                variant = "success",
                skipHistory = true,
                align = "CENTER",
                onClick = ShowLayers,
            })
        elseif type(Quick.Button) == "function" then
            info = Quick.Button(pf.dpbLayerRow, "", 20, 20, ShowLayers)
        end
        if info then
            if ui and ui.AddLayerSymbol then ui.AddLayerSymbol(info) end
            info:SetPoint("RIGHT", pf.dpbLayerRow, "RIGHT", 0, 0)
            info._msuf2SkipHistoryCheckpoint = true
            info._msuf2LayerOverviewButton = true
            if info.HookScript then
                info:HookScript("OnEnter", function(self)
                    if not GameTooltip then return end
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(Tr("Layer overview"), 0.35, 1.00, 0.62)
                    GameTooltip:AddLine(Tr("Shows all MSUF layers in order. A higher layer sits in front."), 0.78, 0.86, 0.96, true)
                    GameTooltip:Show()
                end)
                info:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                info:HookScript("OnHide", function(self)
                    local hide = MSUF.Optional("MSUF_HideLayerOverviewForAnchor")
                    if type(hide) == "function" then hide(self) end
                end)
            end
            pf.dpbLayerInfoButton = info
        end
    end
    pf.dpbPanel:Hide()
    BuildTrinketPanel(toggleOpts)

    if Quick.AddFooterControls then
        Quick.AddFooterControls(pf, { anchor = "BOTTOM", bottomGap = 12, onResetPosition = ResetPosition })
    end

    if EM2.AttachPopupScaleGrip then
        EM2.AttachPopupScaleGrip(pf, function(frame) return frame.parent or FrameForUnitKey(CK(frame.unit)) end)
    end
    return pf
end

local UnitPopup = {}
EM2.UnitPopup = UnitPopup
function UnitPopup.Open(u, parent)
    local key = CK(u)
    if not key or BlockConfigCombatLocked() then return false end
    Build()
    pf.unit = u
    pf._placedX, pf._sizeRatio = nil, nil
    pf.parent = parent
    pf.auraSettingsBtn:SetShown(U.NormalizeSimpleUnit(key) ~= nil)
    pf.castSettingsBtn:SetShown(EM2.Registry.Get("castbar_" .. key) ~= nil)
    Sync()
    pf:Show()
    if Menu2Style.FadeIn then Menu2Style.FadeIn(pf, 0.12, 0.86, 1) end
    return true
end
function UnitPopup.Close() if pf then pf:Hide() end end
function UnitPopup.IsOpen() return pf and pf:IsShown() or false end
function UnitPopup.Sync() if pf and pf:IsShown() then Sync() end end
function UnitPopup.RefreshHistory() if pf and pf:IsShown() and pf._refreshUndoRedo then pf._refreshUndoRedo() end end

-- Class Resources and detached power have their own saved offsets. Keep their
-- Edit Mode controls scoped to those settings rather than the Player frame.
local resourceFrame
local ResourcePopup = {}
EM2.ResourcePopup = ResourcePopup

local function ResourceConfig()
    local cfg = resourceFrame and EM2.Registry and EM2.Registry.Get(resourceFrame.resourceKey)
    return cfg, cfg and cfg.getConf and cfg.getConf()
end

local function ResourceValue(value, fallback, low, high)
    value = tonumber(value)
    if not value or value ~= value then return fallback end
    return floor(max(low, min(high, value)) + 0.5)
end

-- Pixel snapping can move a custom width by more than half a UI unit.
-- Step and display the saved number, reserving rendered width for automatic sizing.
local function ResourceWidth(kind, conf, frame)
    if kind == "classpower" and conf.classPowerWidthMode == "custom" then
        local width = tonumber(conf.classPowerWidth)
        if width and width >= 30 then return floor(width + 0.5) end
    end
    return floor(frame:GetWidth() + 0.5)
end

function ResourcePopup.Sync(committed)
    if not (resourceFrame and resourceFrame:IsShown()) then return end
    local cfg, conf = ResourceConfig()
    if not (cfg and conf) then return end
    local frame = cfg.getFrame and cfg.getFrame()
    if not frame then
        ResourcePopup.Close()
        return
    end
    resourceFrame._titleFS:SetText(cfg.resourceKind == "classpower" and Tr("Class resource")
        or (U.ElementLabel and U.ElementLabel(resourceFrame.resourceKey, cfg)) or Tr("Detached power bar"))
    Quick.SetBoxText(resourceFrame.xBox, conf[cfg.subframeOffsetXKey] or 0, committed)
    Quick.SetBoxText(resourceFrame.yBox, conf[cfg.subframeOffsetYKey] or (cfg.resourceKind == "power" and -4 or 0), committed)
    local isPlayerPower = cfg.resourceKind == "power" and cfg.resourceUnit == "player"
    local isOrb = isPlayerPower and IsPlayerDetachedOrb(cfg.resourceUnit, conf)
    resourceFrame.whRow:SetShown(not isOrb)
    resourceFrame.orbRow:SetShown(isOrb)
    resourceFrame.syncBtn:SetShown(isPlayerPower and not isOrb)
    resourceFrame.anchorBtn:SetShown(isPlayerPower)
    if isOrb then
        Quick.SetBoxText(resourceFrame.orbBox, floor(max(20, min(160, tonumber(conf.detachedPowerOrbSize) or 54)) + 0.5))
    else
        Quick.SetBoxText(resourceFrame.wBox, ResourceWidth(cfg.resourceKind, conf, frame))
        Quick.SetStepperEnabled(resourceFrame.wBox, cfg.resourceKind == "classpower" or IsManualDetachedWidth(cfg.resourceUnit, conf), resourceFrame.wBoxLabel)
        Quick.SetBoxText(resourceFrame.hBox, cfg.resourceKind == "classpower"
            and (conf.classPowerHeight or (frame and floor(frame:GetHeight() + 0.5)) or 4)
            or (conf.detachedPowerBarHeight or (frame and floor(frame:GetHeight() + 0.5)) or 6))
        if isPlayerPower then resourceFrame.syncBtn:SetCheckedVisual(conf.detachedPowerBarSyncClassPower ~= false) end
    end
    if isPlayerPower then resourceFrame.anchorBtn:SetCheckedVisual(conf.detachedPowerBarAnchorToClassPower == true) end
end

-- The place "Reset position" gives a part with offsets of its own: X, Y and, for the class resource, the marker of what its Y
-- counts from. Shipped offsets belong to the anchor of a fresh profile. On the cooldown row the class resource sits right on
-- the row, in Player width flush with the frame. A power bar on another anchor has the common gap of 4, which is also how
-- HostAPI knows the stack on the cooldown row.
function ResourcePopup.DefaultPlace(cfg, conf)
    local Fresh, bars = MSUF.Defaults.Get, MSUF_DB.bars
    if cfg.resourceKind == "classpower" then
        if bars.classPowerAnchorToCooldown == true then return 0, 0, true end
        local x = (bars.classPowerWidthMode or "player") ~= "player" and Fresh("bars", "classPowerOffsetX") or 0
        return x, Fresh("bars", "classPowerOffsetY") or 0, Fresh("bars", "classPowerCooldownTopAnchor")
    end
    if cfg.resourceKind == "power"
        and (conf.detachedPowerBarAnchorToClassPower ~= true or bars.classPowerAnchorToCooldown == true) then return 0, -4 end
    return Fresh(cfg.resourceUnit, cfg.subframeOffsetXKey) or 0, Fresh(cfg.resourceUnit, cfg.subframeOffsetYKey) or 0
end

--- Puts such a part on its default place, inside the undo step of the caller (the EllesmereUI shell, or the menu preview).
function ResourcePopup.WriteDefaultPlace(cfg, conf)
    local x, y, top = ResourcePopup.DefaultPlace(cfg, conf)
    conf[cfg.subframeOffsetXKey], conf[cfg.subframeOffsetYKey] = x, y
    if cfg.resourceKind == "classpower" then conf.classPowerCooldownTopAnchor = top end
end

-- The power bar's toggles pass their own state first.
-- resetX/resetY/resetTop: the exact default place from "Reset position" so fractional defaults are preserved.
local function ApplyResource(_, resetX, resetY, resetTop)
    if BlockConfigCombatLocked() then return end
    local cfg, conf = ResourceConfig()
    if not (cfg and conf) then return end
    local kind = cfg.resourceKind
    local xKey, yKey = cfg.subframeOffsetXKey, cfg.subframeOffsetYKey
    local oldX = tonumber(conf[xKey]) or 0
    local oldY = tonumber(conf[yKey]) or (kind == "power" and -4 or 0)
    local x = resetX ~= nil and resetX
        or (Quick.IsBoxEdited(resourceFrame.xBox) and ResourceValue(resourceFrame.xBox:GetText(), oldX, -3000, 3000) or oldX)
    local y = resetY ~= nil and resetY
        or (Quick.IsBoxEdited(resourceFrame.yBox) and ResourceValue(resourceFrame.yBox:GetText(), oldY, -3000, 3000) or oldY)
    local committed = resetX ~= nil or resetY ~= nil
    local frame = cfg.getFrame and cfg.getFrame()
    if not frame then
        ResourcePopup.Close()
        return
    end
    local isPlayerPower = kind == "power" and cfg.resourceUnit == "player"
    local isOrb = isPlayerPower and IsPlayerDetachedOrb(cfg.resourceUnit, conf)
    local anchor = isPlayerPower and resourceFrame.anchorBtn._checked == true or false
    local widthKey = kind == "classpower" and "classPowerWidth" or "detachedPowerBarWidth"
    local heightKey = kind == "classpower" and "classPowerHeight" or "detachedPowerBarHeight"
    local oldWidth = not isOrb and ResourceWidth(kind, conf, frame) or 0
    local oldHeight = not isOrb and (tonumber(conf[heightKey]) or (kind == "classpower" and 4 or 6)) or 0
    -- Clamp only edited fields so an untouched narrow auto-fit width does not flip to custom.
    local allowWidth = not isOrb and (kind == "classpower" or IsManualDetachedWidth(cfg.resourceUnit, conf))
    local widthEdited = allowWidth and Quick.IsBoxEdited(resourceFrame.wBox)
    local heightEdited = not isOrb and Quick.IsBoxEdited(resourceFrame.hBox)
    local width = widthEdited and ResourceValue(resourceFrame.wBox:GetText(), oldWidth, kind == "classpower" and 30 or 10, 800) or oldWidth
    local height = heightEdited and ResourceValue(resourceFrame.hBox:GetText(), oldHeight, 2, kind == "classpower" and 30 or 800) or oldHeight
    local widthChanged, heightChanged = widthEdited and width ~= oldWidth, heightEdited and height ~= oldHeight
    local oldOrb = isOrb and floor(max(20, min(160, tonumber(conf.detachedPowerOrbSize) or 54)) + 0.5) or 0
    local orbEdited = isOrb and Quick.IsBoxEdited(resourceFrame.orbBox)
    local orbSize = orbEdited and ResourceValue(resourceFrame.orbBox:GetText(), oldOrb, 20, 160) or oldOrb
    local orbChanged = orbEdited and orbSize ~= oldOrb
    local sync = isPlayerPower and not isOrb and resourceFrame.syncBtn._checked == true or false
    local resetAnchor = kind == "classpower" and resetX ~= nil
    local changed = x ~= oldX or y ~= oldY or heightChanged or widthChanged or orbChanged
        or (resetAnchor and conf.classPowerCooldownTopAnchor ~= resetTop)
    if isPlayerPower then
        changed = changed or anchor ~= (conf.detachedPowerBarAnchorToClassPower == true)
            or (not isOrb and sync ~= (conf.detachedPowerBarSyncClassPower ~= false))
    end
    if not changed then return ResourcePopup.Sync(committed) end
    UndoBeforeChange(cfg.historyCategory, cfg.historyKey)
    conf[xKey], conf[yKey] = x, y
    if orbChanged then conf.detachedPowerOrbSize = orbSize end
    if heightChanged then conf[heightKey] = height end
    if resetAnchor then
        conf.classPowerCooldownTopAnchor = resetTop
    elseif kind == "classpower" and y ~= oldY then
        -- An explicit Edit Mode Y value uses the current cooldown-top offset,
        -- even if the legacy layout has not yet performed its one-time conversion.
        conf.classPowerCooldownTopAnchor = true
    end
    if widthChanged then
        conf[widthKey] = width
        if kind == "classpower" then
            conf.classPowerWidthMode = "custom"
        elseif cfg.resourceUnit == "player" then
            sync = false
        end
    end
    if isPlayerPower and not isOrb and not sync
        and conf.detachedPowerBarSyncClassPower ~= false and not widthChanged then
        -- Releasing width sync keeps the width currently shown on screen.
        conf.detachedPowerBarWidth = oldWidth
    end
    if isPlayerPower then
        if not isOrb then conf.detachedPowerBarSyncClassPower = sync end
        conf.detachedPowerBarAnchorToClassPower = anchor
    end
    if kind == "classpower" then
        local refresh = MSUF.Optional("MSUF_ClassPower_RefreshLayout")
        if type(refresh) == "function" then refresh() end
        ApplyPowerLayoutForUnitKey("player", true)
    else
        if not ApplySettingsForKeySafe(cfg.resourceUnit, true) then ApplyAllSettingsSafe() end
        ApplyPowerLayoutForUnitKey(cfg.resourceUnit, true)
    end
    ResourcePopup.Sync(committed)
    SyncMovers()
    RefreshUFPreview("EM2_RESOURCE_POPUP_APPLY", cfg.resourceUnit or "player")
end

local function BuildResourcePopup()
    if resourceFrame then return resourceFrame end
    resourceFrame = Quick.CreateShell("MSUF_EM2_ResourcePopup", {
        width = 560, height = 315, title = "Class resource",
        liveStatus = true, hoverSource = "resource-popup", blocker = BlockConfigCombatLocked,
    })
    Quick.ValuePairAt(resourceFrame, resourceFrame, 20, -64,
        "X", "xBox", ApplyResource, "Y", "yBox", ApplyResource)
    resourceFrame.whRow = Quick.ValuePairAt(resourceFrame, resourceFrame, 20, -112,
        "Width", "wBox", ApplyResource, "Height", "hBox", ApplyResource)
    resourceFrame.orbRow = Quick.SingleValueAt(resourceFrame, resourceFrame, 20, -112,
        "Orb size", "orbBox", ApplyResource)
    resourceFrame.orbRow:Hide()
    local toggleOpts = { palette = C, sync = ResourcePopup.Sync }
    resourceFrame.syncBtn = Quick.ToggleAt(resourceFrame, "Same width as class resource", 20, -165, 230, 30,
        ApplyResource, toggleOpts)
    resourceFrame.anchorBtn = Quick.ToggleAt(resourceFrame, "Attach to class resource", 262, -165, 210, 30,
        ApplyResource, toggleOpts)
    resourceFrame.settingsBtn = Quick.ButtonAt(resourceFrame, "Open settings", 20, -210, 190, 28, function()
        local cfg = ResourceConfig()
        if not cfg then return end
        local page = cfg.resourceKind == "classpower" and "classpower" or UnitPageKey(cfg.resourceUnit or "player")
        if U.SetMenuFocusRequest then
            U.SetMenuFocusRequest({
                key = cfg.resourceKind == "classpower" and "classpower" or (cfg.resourceUnit or "player"),
                component = cfg.resourceKind == "power" and "powerbar" or "frame",
                pageKey = page, source = "unit-popup", explicit = true,
            })
        end
        Quick.OpenPage(page, resourceFrame)
    end, { hoverWash = true })
    if Quick.AddFooterControls then
        Quick.AddFooterControls(resourceFrame, {
            anchor = "BOTTOM", bottomGap = 12,
            onResetPosition = function()
                local cfg, conf = ResourceConfig()
                if cfg and conf then ApplyResource(nil, ResourcePopup.DefaultPlace(cfg, conf)) end
            end,
        })
    end
    if EM2.AttachPopupScaleGrip then
        EM2.AttachPopupScaleGrip(resourceFrame, function()
            local cfg = ResourceConfig()
            return cfg and cfg.getFrame()
        end)
    end
    return resourceFrame
end

function ResourcePopup.Open(key)
    if BlockConfigCombatLocked() then return false end
    local cfg = EM2.Registry and EM2.Registry.Get(key)
    if not (cfg and cfg.popupType == "resource" and cfg.getFrame and cfg.getFrame()) then return false end
    local frame = BuildResourcePopup()
    frame.resourceKey = key
    frame:Show()
    ResourcePopup.Sync()
    return true
end

function ResourcePopup.Close() if resourceFrame then resourceFrame:Hide() end end
function ResourcePopup.IsOpen() return resourceFrame and resourceFrame:IsShown() or false end
function ResourcePopup.RefreshHistory()
    if resourceFrame and resourceFrame:IsShown() and resourceFrame._refreshUndoRedo then
        resourceFrame._refreshUndoRedo()
    end
end
