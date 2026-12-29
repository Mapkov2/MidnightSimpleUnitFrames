--- EditMode/MSUF_EditMode_Movers.lua - Edit Mode mover overlays
--- Movers are dumb overlays. All drag math lives in the drag ticker
--- (MSUF_EditMode_Layout.lua). Elements and Compat load right after this file.
local addonName, MSUF = ...
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Shell/EditMode/MSUF_EditMode_Movers.lua")
local PixelLayoutLeaf = MSUF.Require("PreparePixelLayoutLeaf", "Shell/EditMode/MSUF_EditMode_Movers.lua", MSUF.Util)
local ExportPublic = MSUF.ExportPublic
local PublicGlobals = MSUF.PublicGlobals
local LegacyTheme = MSUF.Optional("MSUF_THEME")
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local Movers = {}
EM2.Movers = Movers

local max, min = math.max, math.min
local FONT = STANDARD_TEXT_FONT or "Fonts/FRIZQT__.TTF"
local U = EM2.Util or {}
local round = U.Round
local ApplySettingsForKeySafe = U.ApplySettingsForKeySafe
local Tr = U.Tr
local ThemeColor = U.ThemeColor
local SharedUI = U.SharedUI
local function FontSize(role)
    local ui = SharedUI and SharedUI()
    return ui and ui.FontSize and ui.FontSize(role) or (role == "micro" and 9 or 11)
end

local function T()
    local legacy = LegacyTheme or {}
    local bg = ThemeColor("card", { legacy.bgR or 0.08, legacy.bgG or 0.09, legacy.bgB or 0.10, legacy.bgA or 0.55 })
    local edge = ThemeColor("borderSoft", { legacy.edgeR or 0.20, legacy.edgeG or 0.30, legacy.edgeB or 0.50, legacy.edgeA or 0.60 })
    local text = ThemeColor("text", { legacy.textR or 0.92, legacy.textG or 0.94, legacy.textB or 1.00, legacy.textA or 1.00 })
    local accent = ThemeColor("accent", { legacy.titleR or 1.00, legacy.titleG or 0.82, legacy.titleB or 0.00, 1 })
    return {
        bgR = bg[1], bgG = bg[2], bgB = bg[3],
        edgeR = edge[1], edgeG = edge[2], edgeB = edge[3],
        textR = text[1], textG = text[2], textB = text[3],
        titleR = accent[1], titleG = accent[2], titleB = accent[3],
    }
end

local DOUBLE_CLICK_SECONDS = 0.5
local movers = {}
local moverParent
local selectionKey
local pendingDragFrame
local pendingDragMover
local pendingDragStartX
local pendingDragStartY

local function RefreshUFPreview(reason)
    if PublicGlobals.MSUF_InCombat == true or (InCombatLockdown and InCombatLockdown()) then return end
    if U.RefreshUFPreview then U.RefreshUFPreview(reason or "EM2_MOVERS") end
end
--- Compat refreshes the unit preview the same way.
Movers.RefreshUFPreview = RefreshUFPreview

local IsConfigCombatLocked = U.IsConfigCombatLocked
local BlockConfigCombatLocked = U.BlockConfigCombatLocked

local CALLER = "Shell/EditMode/MSUF_EditMode_Movers.lua"
local FrameRectToUI = MSUF.Require("MSUF_UF_FrameRectToUI", CALLER)

--- Collaborators of the mover handlers, resolved per call so a hook on
--- their globals still applies.
local function ClearPreviewNudgeTarget()
    MSUF.Require("MSUF_EM2_SetPreviewNudgeTarget", CALLER)(nil)
end

local function OwnsPoint(region, x, y)
    if not region or (region.IsVisible and not region:IsVisible()) then return false end
    local left, right, top, bottom = FrameRectToUI(region)
    return left and right > left and top > bottom and x >= left and x <= right and y >= bottom and y <= top
end

local textParts = {
    { "hpTextLeft", "hp", "left" }, { "hpTextCenter", "hp", "center" }, { "hpTextRight", "hp", "right" },
    { "powerTextLeft", "power", "left" }, { "powerTextCenter", "power", "center" }, { "powerTextRight", "power", "right" },
    { "nameText", "name" },
}

function Movers.UnitElementAt(frame, x, y)
    if not frame or (frame.IsVisible and not frame:IsVisible()) then return end
    for _, part in ipairs(textParts) do
        if OwnsPoint(frame[part[1]], x, y) then return part[2], part[3] end
    end
    if OwnsPoint(frame.MSUFPortraitHolder, x, y) then return "portrait" end
    local power = frame.targetPowerBar or frame.powerBar or frame.Power
    if power and not power._msufDetached and not frame._msufPowerBarDetached
        and OwnsPoint(power, x, y) then return "powerbar" end
    if OwnsPoint(frame.hpBar or frame.Health, x, y) then return "healthbar" end
end

function Movers.GroupElementAt(frame, x, y)
    if not frame or (frame.IsVisible and not frame:IsVisible()) then return end
    if frame._msufGFTargetVisualShown == true then
        local left, right, top, bottom = FrameRectToUI(frame)
        if left and x >= left and x <= right and y >= bottom and y <= top
            and min(x - left, right - x, y - bottom, top - y) <= 3 then return "targethighlight" end
    end
    return Movers.UnitElementAt(frame, x, y)
end

local function CastbarElementAt(frame, x, y)
    if not frame or (frame.IsVisible and not frame:IsVisible()) then return end
    if OwnsPoint(frame.timeText, x, y) then return "casttime" end
    if OwnsPoint(frame.castTargetText, x, y) then return "casttarget" end
    if OwnsPoint(frame.castText, x, y) then return "casttext" end
    if OwnsPoint(frame.icon, x, y) then return "casticon" end
    if OwnsPoint(frame, x, y) then return "castbar" end
end
Movers.CastbarElementAt = CastbarElementAt

local function InspectMover(key, cfg)
    if not (EM2.Focus and EM2.Focus.OpenElement and GetCursorPosition) or IsConfigCombatLocked() then return end
    if not (cfg.inspectAt or cfg.popupType == "unit" or cfg.popupType == "castbar") then return end
    local x, y = GetCursorPosition()
    local _, _, scale = MSUF.Geometry.ScaleRatio(UIParent, "edit")
    if not (x and y) then return end
    x, y = x / scale, y / scale
    local component, slot
    if cfg.inspectAt then
        component, slot = cfg.inspectAt(x, y)
    else
        local frame = cfg.getFrame and cfg.getFrame()
        local inspect = cfg.popupType == "castbar" and CastbarElementAt or Movers.UnitElementAt
        component, slot = inspect(frame, x, y)
    end
    if not component then return end
    EM2.State.SetUnitKey(key)
    return EM2.Focus.OpenElement(key, component, slot)
end

local function UndoBeginMove(category, key)
    return MSUF.Require("MSUF_EM_UndoBeginChange", CALLER)(category, key, "Move")
end

local function UndoCommitMove()
    MSUF.Require("MSUF_EM_UndoCommitChange", CALLER)()
end

--- The first click of the pair already selected the mover and opened its quick popup; the
--- double-click replaces that popup with the editor part under the cursor. A client that
--- reports the second click only as a double-click keeps every other button's click.
local function MoverDoubleClick(self, button)
    if button ~= "LeftButton" then return self:GetScript("OnClick")(self, button) end
    self = self._msufPrimaryMover or self
    local key = self._barKey
    local cfg = key and EM2.Registry.Get(key)
    if cfg and InspectMover(key, cfg) and EM2.Popups and EM2.Popups.CloseAll then EM2.Popups.CloseAll() end
end

local function ExpandBounds(bounds, l, r, t, b)
    if not l then return bounds end
    if not bounds then return { l = l, r = r, t = t, b = b } end
    -- Plain comparisons: mover syncs expand every visual rect through here.
    if l < bounds.l then bounds.l = l end
    if r > bounds.r then bounds.r = r end
    if t > bounds.t then bounds.t = t end
    if b < bounds.b then bounds.b = b end
    return bounds
end

local function ExpandRect(bounds, region)
    return ExpandBounds(bounds, FrameRectToUI(region))
end

local function UnitVisualBounds(frame)
    --- Unitframes can draw important parts outside the root frame
    --- (portrait, an attached powerbar). The edit overlay should match the
    --- visual object owned by the unit mover, while drag math keeps the
    --- root-frame offset stable. A detached powerbar has independent layout
    --- settings and must not stretch the unit mover across the space between it
    --- and the unitframe.
    local bounds = ExpandRect(nil, frame)
    bounds = ExpandRect(bounds, frame and (frame.hpBar or frame.Health))

    local power = frame and (frame.targetPowerBar or frame.powerBar or frame.Power)
    local powerDetached = (frame and frame._msufPowerBarDetached == true)
        or (power and power._msufDetached == true)
    if not powerDetached and power and power.IsShown and power:IsShown() then
        bounds = ExpandRect(bounds, power)
    end

    bounds = ExpandRect(bounds, frame and frame.MSUFPortraitHolder)
    bounds = ExpandRect(bounds, frame and frame.MSUFBorderOverlay)

    if not bounds then return nil end
    return bounds.l, bounds.r, bounds.t, bounds.b
end

Movers.GetUnitVisualBounds = UnitVisualBounds

local function IsGroupMoverConfig(cfg)
    local popupType = cfg and cfg.popupType
    return popupType == "gf_party" or popupType == "gf_raid" or popupType == "gf_mythicraid"
        or popupType == "gf_priority"
end

local moverGeom = setmetatable({}, { __mode = "k" })
local moverClamped = setmetatable({}, { __mode = "k" })
local moverVisualState = setmetatable({}, { __mode = "k" })

local function PositionMoverRegion(region, l, r, t, b, relativeTo)
    if not (region and l and r and t and b) then return false end
    local w, h = max(2, round(r - l)), max(2, round(t - b))
    local x, y = round(l), round(t - UIParent:GetHeight())
    -- Keep outline hit strips attached while the ticker moves the primary
    -- mover between layout syncs. Use the same rounded UI coordinates.
    if relativeTo then
        local origin = moverGeom[relativeTo]
        x, y = x - origin.x, y - origin.y
    end
    local cached = moverGeom[region]
    if cached and cached.anchor == relativeTo and cached.x == x and cached.y == y and cached.w == w and cached.h == h then
        return true
    end
    if not cached then
        cached = {}
        moverGeom[region] = cached
    end
    cached.x, cached.y, cached.w, cached.h, cached.anchor = x, y, w, h, relativeTo
    region:ClearAllPoints()
    region:SetSize(w, h)
    region:SetPoint("TOPLEFT", relativeTo or UIParent, "TOPLEFT", x, y)
    return true
end

local function SyncSupplementalMoverRegions(mover, cfg)
    local getBounds = cfg and cfg.getSupplementalMoverBounds
    if type(getBounds) ~= "function" then return end

    local bounds = getBounds()
    local regions = mover._msufSupplementalRegions or {}
    mover._msufSupplementalRegions = regions

    local count = type(bounds) == "table" and #bounds or 0
    for index = 1, count do
        local region = regions[index]
        if not region then
            region = PixelLayoutRegion(CreateFrame("Button", nil, moverParent), true)
            region:SetFrameStrata(mover:GetFrameStrata())
            region:SetFrameLevel(mover:GetFrameLevel())
            region:RegisterForDrag("LeftButton")
            if region.RegisterForClicks then region:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
            region:EnableMouse(true)
            region._msufPrimaryMover = mover

            local function Forward(scriptName, ...)
                local handler = mover:GetScript(scriptName)
                if handler then return handler(mover, ...) end
            end

            region:SetScript("OnEnter", function() Forward("OnEnter") end)
            region:SetScript("OnLeave", function() Forward("OnLeave") end)
            region:SetScript("OnMouseDown", function(_, button) Forward("OnMouseDown", button) end)
            region:SetScript("OnMouseUp", function(_, button) Forward("OnMouseUp", button) end)
            region:SetScript("OnDragStart", function() Forward("OnDragStart", "LeftButton") end)
            region:SetScript("OnDragStop", function() Forward("OnDragStop", "LeftButton") end)
            region:SetScript("OnClick", function(self, button, down) Forward("OnClick", button, down, self) end)
            region:SetScript("OnDoubleClick", MoverDoubleClick)
            regions[index] = region
            if EM2.OverlapPicker then EM2.OverlapPicker.AddRegion(mover, region) end
        end

        local rect = bounds[index]
        local l = rect and (rect.l or rect[1])
        local r = rect and (rect.r or rect[2])
        local t = rect and (rect.t or rect[3])
        local b = rect and (rect.b or rect[4])
        local anchor = mover._msufOutlineOnly and mover or nil
        if PositionMoverRegion(region, l, r, t, b, anchor) then region:Show() else region:Hide() end
    end

    for index = count + 1, #regions do
        regions[index]:Hide()
    end
end

local function SyncMoverToFrame(mover, frame, cfg)
    if not frame then return end
    if mover.SetClampedToScreen then
        local clamp = not IsGroupMoverConfig(cfg)
        if moverClamped[mover] ~= clamp then
            moverClamped[mover] = clamp
            mover:SetClampedToScreen(clamp)
        end
    end
    local l, r, t, b
    if cfg and type(cfg.getMoverBounds) == "function" then
        l, r, t, b = cfg.getMoverBounds()
    elseif cfg and cfg.popupType == "unit" then
        l, r, t, b = UnitVisualBounds(frame)
    else
        l, r, t, b = FrameRectToUI(frame)
    end
    if not (l and r and t and b) then return end
    if mover._msufOutlineOnly ~= frame._msufOutlineOnly then
        mover._msufOutlineOnly = frame._msufOutlineOnly
        mover:EnableMouse(not mover._msufOutlineOnly)
        mover:UpdateLabelVisibility(frame)
    end
    PositionMoverRegion(mover, l, r, t, b)
    SyncSupplementalMoverRegions(mover, cfg)
end

local function StopPendingDrag(mover)
    if mover and pendingDragMover and pendingDragMover ~= mover then return end
    pendingDragMover = nil
    pendingDragStartX = nil
    pendingDragStartY = nil
    if pendingDragFrame then
        pendingDragFrame:SetScript("OnUpdate", nil)
        pendingDragFrame:Hide()
    end
end

local UNIT_NAME_POSITION_LABELS = {
    player = "Player Name Position",
    target = "Target Name Position",
    focus = "Focus Name Position",
    targettarget = "Target of Target Name Position",
    focustarget = "Focus Target Name Position",
    pet = "Pet Name Position",
    pettarget = "Pet Target Name Position",
}

local function MoverLabelText(key, cfg)
    if cfg and cfg.popupType == "unit" and key ~= "boss" and key ~= "arena" then
        local named = UNIT_NAME_POSITION_LABELS[key]
        if named then return Tr(named) end
        return string.format(Tr("%s Name Position"), tostring(cfg.label or key))
    end
    if U.ElementLabel then return U.ElementLabel(key, cfg) end
    return Tr(cfg and cfg.label or key)
end

--- A drag selects like a click (whose OnClick a real drag suppresses): the
--- arrow keys and the toolbar's Reset act on the unit key. The click also
--- replaces the open popup, and the arrows prefer an open aura or castbar
--- popup over the unit key, so another element's aura or castbar popup closes
--- here too. The dragged castbar's own popup stays open.
local function SelectDraggedMover(key, cfg)
    if EM2.State then EM2.State.SetUnitKey(key) end
    if EM2.HUD then EM2.HUD.RefreshUnitSelector() end
    if EM2.Focus and EM2.Focus.SetSelection then EM2.Focus.SetSelection(key, nil, nil, { source = "drag" }) end
    local auraPopup, castPopup = EM2.AuraPopup, EM2.CastPopup
    if ((auraPopup and auraPopup.IsOpen())
        or (castPopup and castPopup.IsOpen()
            and not (cfg.popupType == "castbar" and castPopup.GetUnit() == cfg.castbarUnit)))
        and EM2.Popups and EM2.Popups.CloseAll
    then
        EM2.Popups.CloseAll()
    end
end
Movers.SelectDragged = SelectDraggedMover

--- Shift-click group: every member shows the selected look, the selection is
--- its lead (what the toolbar shows), and the drag ticker and the arrow keys
--- move all members together (Ticker.BeginDrag, Ticker.NudgeGroup).
local group, groupSize, pressLead, joinedOnPress, groupEvents = nil, 0, nil, nil, nil
local auraAdapter
local auraDragLead

-- Dashed followers use only Edit Mode chrome. Size changes reflow the strokes,
-- while translation and drag ticks need no updates.
local function SizeDashes(frame, width, height)
    if not frame:IsShown() then
        frame.w = nil
        return
    end
    if width <= 0 or height <= 0 then return end
    if frame.w == width and frame.h == height then return end
    frame.w, frame.h = width, height
    local lines, used = frame.lines, 0
    for side = 1, 4 do
        local horizontal = side <= 2
        local span = horizontal and width or height
        local count = min(10, max(2, math.floor(span / 16 + 0.5)))
        local gap = min(5, span / (count * 3))
        local length = (span - (count - 1) * gap) / count
        for i = 0, count - 1 do
            used = used + 1
            local line = lines[used]
            if not line then
                line = PixelLayoutLeaf(frame:CreateTexture(nil, "OVERLAY"))
                line:SetColorTexture(0.42, 0.81, 1, 1)
                lines[used] = line
            end
            local offset = i * (length + gap)
            line:ClearAllPoints()
            line:SetSize(horizontal and length or 1, horizontal and 1 or length)
            line:SetPoint("TOPLEFT", frame, "TOPLEFT", horizontal and offset or (side == 3 and 0 or width - 1),
                horizontal and (side == 1 and 0 or 1 - height) or -offset)
            line:Show()
        end
    end
    for i = used + 1, #lines do lines[i]:Hide() end
end

function Movers.ShowFollower(owner, show, level)
    local frame = owner._msufFollower
    if not show then
        if frame and frame:IsShown() then frame:Hide() end
        return
    end
    if not frame then
        frame = PixelLayoutLeaf(CreateFrame("Frame", nil, owner))
        frame.lines = {}
        if level then frame:SetFrameLevel(level) end
        frame:SetAllPoints(owner)
        frame:SetScript("OnSizeChanged", SizeDashes)
        owner._msufFollower = frame
    elseif frame:IsShown() then
        return
    else
        frame:Show()
    end
    if not frame.w then SizeDashes(frame, frame:GetWidth(), frame:GetHeight()) end
end

local function SelectionRole(key)
    if key == (auraDragLead or selectionKey) then return "lead" end
    if group and group[key] then return "follower" end
end

function Movers.SetAuraGroupAdapter(adapter) auraAdapter = adapter end
function Movers.GetAuraGroupAdapter() return auraAdapter end

--- Registered movers and Auras3 preview groups can join a Shift-click group.
local function Groupable(key)
    local mover, cfg = movers[key], EM2.Registry.Get(key)
    if mover and cfg then
        return mover:IsShown() and not IsConfigCombatLocked()
            and not (cfg.canMove and not cfg.canMove()) and MSUF.EditModeKinds.For(key, cfg).build ~= nil or false
    end
    return auraAdapter ~= nil and auraAdapter.IsGroupable(key) == true or false
end
Movers.Groupable = Groupable

local function Repaint(key)
    local mover = movers[key]
    if mover and mover:IsShown() then
        mover:UpdateLabelVisibility()
    elseif auraAdapter and auraAdapter.HasKey(key) then
        auraAdapter.Repaint(key, group ~= nil and group[key] == true, SelectionRole(key))
    end
end

-- Dragging an aura already in a group keeps the toolbar selection intact.
function Movers.SetAuraDragLead(key)
    local previous = auraDragLead or selectionKey
    auraDragLead = key
    local current = key or selectionKey
    if previous == current then return end
    if previous then Repaint(previous) end
    if current then Repaint(current) end
end

local function DropGroup()
    local members = group
    auraDragLead = nil
    group, groupSize, joinedOnPress = nil, 0, nil
    EM2.HUDSelection.UpdateGroupList(moverParent, group, groupSize)
    if groupEvents then groupEvents:UnregisterEvent("GLOBAL_MOUSE_DOWN") end
    for key in pairs(members) do Repaint(key) end
end

function Movers.ClearGroup()
    if not group then return false end
    DropGroup()
    if Movers.SelectionOnly() then Movers.SyncAll() end
    if EM2.HUD and EM2.HUD.RefreshControls then EM2.HUD.RefreshControls() end
    return true
end

--- Only a click on empty space drops the group; the toolbar, menus and movers keep it.
local function OnGroupEvent(_, _, arg)
    if arg ~= "LeftButton" then return end
    local focus
    if GetMouseFoci then focus = GetMouseFoci()[1] else focus = GetMouseFocus() end
    if not focus or focus == WorldFrame then Movers.ClearGroup() end
end

--- A Shift press adds the pressed mover, starting the group from the current
--- selection; the click that ends this press must not take it out again.
local function GroupPress(key)
    joinedOnPress = nil
    if IsShiftKeyDown() ~= true or not Groupable(key) then return end
    pressLead = selectionKey
    if (group and group[key]) or not pressLead or pressLead == key or not Groupable(pressLead) then return end
    if not group then
        if groupEvents then groupEvents:RegisterEvent("GLOBAL_MOUSE_DOWN") end
        group, groupSize = { [pressLead] = true }, 1
    end
    group[key], groupSize, joinedOnPress = true, groupSize + 1, key
    -- An open popup edits one frame; the group has no popup.
    if EM2.Popups and EM2.Popups.CloseAll then EM2.Popups.CloseAll() end
    EM2.HUDSelection.UpdateGroupList(moverParent, group, groupSize)
    Repaint(pressLead)
    Repaint(key)
    if EM2.HUD and EM2.HUD.RefreshControls then EM2.HUD.RefreshControls() end
end
Movers.GroupPress = GroupPress

--- A plain left click drops the group and then selects as usual; a Shift
--- click on a member takes it out again. True when the click is used up.
local function GroupClick(key)
    if not group then return false end
    if IsShiftKeyDown() ~= true then
        Movers.ClearGroup()
        return false
    end
    if joinedOnPress == key then
        joinedOnPress = nil
        return true
    end
    if not group[key] then return false end
    group[key], groupSize = nil, groupSize - 1
    -- The press selected the clicked member; the lead goes back to the one before.
    local lead = group[pressLead] and pressLead or next(group)
    if groupSize < 2 then
        DropGroup()
    else
        EM2.HUDSelection.UpdateGroupList(moverParent, group, groupSize)
    end
    if auraAdapter and auraAdapter.HasKey(lead) then
        if auraAdapter.Select then auraAdapter.Select(lead) end
        Movers.MarkSelection(lead)
        if EM2.HUD and EM2.HUD.RefreshControls then EM2.HUD.RefreshControls() end
    else
        EM2.State.SetUnitKey(lead)
        EM2.Focus.SetSelection(lead, nil, nil, { source = "mover" })
    end
    Repaint(key)
    return true
end
Movers.GroupClick = GroupClick

function Movers.GroupOf(key) return group and group[key] and group or nil end
function Movers.GroupCount() return groupSize end
function Movers.ActiveGroup()
    if not group or groupSize < 2 then return nil end
    return (selectionKey and group[selectionKey]) and selectionKey or next(group), group
end
--- A member the drag ticker moved directly is re-placed on its frame by the next sync.
function Movers.ForgetPosition(mover) moverGeom[mover] = nil end

local function ConfigureMoverVisuals(mover, key, cfg, th)
    local coordFS = PixelLayoutLeaf(mover:CreateFontString(nil, "OVERLAY"))
    coordFS:SetFont(FONT, FontSize("micro"), "OUTLINE")
    coordFS:SetPoint("TOP", mover, "BOTTOM", 0, -2)
    coordFS:SetTextColor(th.titleR, th.titleG, th.titleB, 0.90)
    coordFS:Hide()
    mover._coordFS = coordFS

    mover:SetScript("OnEnter", function(self)
        if self._dragging then return end
        local t = T()
        moverVisualState[self] = nil
        if not self._msufOutlineOnly then self._bg:SetColorTexture(t.bgR+0.05, t.bgG+0.05, t.bgB+0.08, 0.75) end
        if not SelectionRole(key) then MSUF.BorderStyles.PaintLineBorder(self._brd, t.titleR, t.titleG, t.titleB, 0.80) end
        if self._label:IsShown() then self._label:SetTextColor(1, 1, 1, 1) end
        if EM2.Focus and EM2.Focus.SetHover then
            EM2.Focus.SetHover(key, nil, nil, { source = "mover" })
        end
    end)
    mover:SetScript("OnLeave", function(self)
        if self._dragging then return end
        local t = T()
        if self._label:IsShown() then self._label:SetTextColor(t.textR, t.textG, t.textB, 0.85) end
        --- Hover may temporarily expose the mover chrome. Restore the current
        --- preview/non-preview presentation instead of leaving that chrome behind.
        moverVisualState[self] = nil
        self:UpdateLabelVisibility()
        if EM2.Focus and EM2.Focus.ClearHover then
            EM2.Focus.ClearHover("mover")
        end
    end)

    function mover:UpdateLabelVisibility(frame)
        local labelText = MoverLabelText(key, cfg)
        local previewMode = PublicGlobals.MSUF_PreviewTestMode
            and not (PublicGlobals.MSUF_InCombat or (InCombatLockdown and InCombatLockdown()))
        local visibleBox = not self._msufOutlineOnly and (not previewMode or cfg.externalPublicElement or cfg.popupType == "resource")
        local showLabel = visibleBox
        local above = false
        if not visibleBox and cfg.popupType == "unit" and key ~= "boss" and key ~= "arena" and not self._dragging then
            -- Only unnamed previews need a caption. Keep the mover text for the picker
            -- without reading the unit name or drawing over the real or animated name.
            frame = frame or cfg.getFrame()
            local name = frame and frame.nameText
            showLabel = not (name and name:IsVisible())
            local sample = frame and frame._msufPreviewAnimUnitRestore
            above = showLabel and sample and sample.editLabel ~= nil or false
        end
        local selected = self._dragging and "lead" or SelectionRole(key)
        local faint = previewMode and cfg.externalPublicElement and not selected and not self._dragging
        local cached = moverVisualState[self]
        if cached and cached.text == labelText and cached.showLabel == showLabel and cached.visibleBox == visibleBox
            and cached.above == above and cached.selected == selected and cached.faint == faint then
            return
        end
        if not cached then
            cached = {}
            moverVisualState[self] = cached
        end
        if self._label then
            if cached.above ~= above then
                self._label:ClearAllPoints()
                if above then self._label:SetPoint("BOTTOM", self, "TOP", 0, 2)
                else self._label:SetPoint("CENTER") end
                cached.above = above
            end
            if cached.text ~= labelText then self._label:SetText(labelText) end
            if cached.showLabel ~= showLabel then
                if showLabel then self._label:Show() else self._label:Hide() end
            end
        end
        if cached.visibleBox ~= visibleBox or cached.faint ~= faint then
            self._bg:SetColorTexture(th.bgR, th.bgG, th.bgB, visibleBox and (faint and 0.14 or 0.55) or 0)
            cached.faint = faint
        end
        if cached.visibleBox ~= visibleBox or cached.selected ~= selected then
            -- Raise only the outline. Click order and input stay on the original mover.
            local follower = selected == "follower"
            if follower or self._msufFollower then
                Movers.ShowFollower(self, follower, 511)
                self._brd:SetShown(not follower)
            end
            if not selected or not cached.selected then
                self._brd:SetFrameLevel(selected and 511 or max(0, self:GetFrameLevel() - 1))
                if selected then
                    MSUF.BorderStyles.PaintLineBorder(self._brd, 0.42, 0.81, 1, 1)
                else
                    MSUF.BorderStyles.PaintLineBorder(self._brd, th.edgeR, th.edgeG, th.edgeB, visibleBox and 0.60 or 0)
                end
            end
            cached.selected = selected
        end
        cached.text, cached.showLabel, cached.visibleBox = labelText, showLabel, visibleBox
    end

end

--- Builds the mover button with its background, border, label and coordinate text.
local function CreateMoverChrome(key, cfg)
    local th = T()

    local mover = PixelLayoutLeaf(CreateFrame("Button", nil, moverParent), true)
    mover:SetSize(100, 30)
    mover:SetFrameStrata("FULLSCREEN")
    mover:SetFrameLevel(cfg.popupType == "castbar" and 340 or cfg.popupType == "resource" and 330 or 300)
    mover:SetMovable(true)
    mover:RegisterForDrag("LeftButton")
    if mover.RegisterForClicks then mover:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    mover:EnableMouse(true)
    mover:SetClampedToScreen(true)
    moverClamped[mover] = true
    mover._barKey = key

    local bg = PixelLayoutLeaf(mover:CreateTexture(nil, "BACKGROUND"))
    bg:SetAllPoints()
    bg:SetColorTexture(th.bgR, th.bgG, th.bgB, 0.55)
    mover._bg = bg

    local brd = PixelLayoutLeaf(CreateFrame("Frame", nil, mover))
    brd:SetAllPoints()
    brd:SetFrameLevel(max(0, mover:GetFrameLevel() - 1))
    MSUF.BorderStyles.PaintLineBorder(brd, th.edgeR, th.edgeG, th.edgeB, 0.60)
    mover._brd = brd

    local label = PixelLayoutLeaf(mover:CreateFontString(nil, "OVERLAY"))
    label:SetFont(FONT, FontSize("caption"), "OUTLINE")
    label:SetPoint("CENTER")
    label:SetTextColor(th.textR, th.textG, th.textB, 0.85)
    local initialLabel = MoverLabelText(key, cfg)
    label:SetText(initialLabel)
    mover._label = label
    moverVisualState[mover] = { text = initialLabel, showLabel = true, visibleBox = true, above = false }

    ConfigureMoverVisuals(mover, key, cfg, th)
    return mover
end

local function MouseOverMover(mover)
    if not mover._msufOutlineOnly then return mover:IsMouseOver() end
    for _, edge in ipairs(mover._msufSupplementalRegions) do
        if edge:IsVisible() and edge:IsMouseEnabled() and edge:IsMouseOver() then return true end
    end
    return false
end

local function BindMoverPopup(mover, key, cfg)
    local function OpenMoverPopup(self)
        ClearPreviewNudgeTarget()
        if EM2.State then EM2.State.SetUnitKey(key) end
        if EM2.HUD then EM2.HUD.RefreshUnitSelector() end
        if EM2.Focus and EM2.Focus.SetSelection then EM2.Focus.SetSelection(key, nil, nil, { source = "mover" }) end
        if EM2.Popups and EM2.Popups.Open then
            MSUF.EditModeKinds.For(key, cfg):openPopup(key, self._msufPrimaryMover or self)
        elseif EM2.Focus and EM2.Focus.NotifyPositionChanged then
            EM2.Focus.NotifyPositionChanged(key)
        end
    end

    local picker = EM2.OverlapPicker
    if picker then picker.Register(mover, mover._label, OpenMoverPopup) end
    mover:SetScript("OnClick", function(self, button, _, region)
        if self._suppressNextClick then
            self._suppressNextClick = nil
            return
        end
        if button ~= "LeftButton" and button ~= "RightButton" then return end
        if button == "LeftButton" and GroupClick(key) then return end
        if button == "RightButton" and InspectMover(key, cfg) then return end
        if picker and picker.TryOpen(self, self._msufOutlineOnly and region or nil) then return end
        OpenMoverPopup(self)
    end)
end

local function CreateMover(key, cfg, deferSync)
    local mover = CreateMoverChrome(key, cfg)

    --- Drag ? delegate to Ticker
    local function BeginMoverDrag(self, button)
        if button and button ~= "LeftButton" then return end
        StopPendingDrag(self)
        if self._dragging then return true end
        if BlockConfigCombatLocked() then return end
        if cfg.canMove and not cfg.canMove() then return end
        EM2.QuickPopup.CommitFocusedEdits()
        ClearPreviewNudgeTarget()
        GroupPress(key)
        local externalHistoryStarted = false
        if cfg.externalPublicElement == true then
            if UndoBeginMove("external", key) ~= true then
                return false
            end
            externalHistoryStarted = true
        end
        if not (EM2.Ticker and EM2.Ticker.BeginDrag and EM2.Ticker.BeginDrag(self, key, cfg)) then
            if externalHistoryStarted and EM2.Undo and EM2.Undo.CancelChange then EM2.Undo.CancelChange() end
            return false
        end
        self._dragging = true
        moverGeom[self] = nil
        if type(GetCursorPosition) == "function" then
            self._msufDragCursorX, self._msufDragCursorY = GetCursorPosition()
        else
            self._msufDragCursorX, self._msufDragCursorY = nil, nil
        end
        self:UpdateLabelVisibility()
        self._coordFS:Show()
        if EM2.Focus and EM2.Focus.ClearHover then EM2.Focus.ClearHover("drag") end

        if externalHistoryStarted then
            self._msufHistoryDrag = true
        else
            local historyCategory, historyKey = MSUF.EditModeKinds.For(key, cfg):history(key, cfg)
            self._msufHistoryDrag = UndoBeginMove(historyCategory, historyKey) == true
        end

        SelectDraggedMover(key, cfg)
        return true
    end

    local function EndMoverDrag(self, button)
        if button and button ~= "LeftButton" then return end
        StopPendingDrag(self)
        if not self._dragging then return false end
        self._dragging = false
        moverGeom[self] = nil
        moverVisualState[self] = nil
        self._coordFS:Hide()

        local wasOutline = self._msufOutlineOnly
        local moved = false
        if EM2.Ticker then moved = EM2.Ticker.EndDrag() end
        if self._msufHistoryDrag then
            self._msufHistoryDrag = nil
            UndoCommitMove()
        end

        --- Restore hover
        local t = T()
        self._bg:SetColorTexture(t.bgR, t.bgG, t.bgB, 0.55)
        MSUF.BorderStyles.PaintLineBorder(self._brd, t.edgeR, t.edgeG, t.edgeB, 0.60)
        self._label:SetTextColor(t.textR, t.textG, t.textB, 0.85)
        moverVisualState[self] = nil
        self:UpdateLabelVisibility()
        --- A steady click still jitters a pixel or two while the Ticker's
        --- commit threshold is 0.5px — without a click slop the follow-up
        --- OnClick (select + open popup) gets eaten on the first click of a
        --- new element. Only a real cursor drag suppresses it.
        local suppress = moved
        if suppress and self._msufDragCursorX and type(GetCursorPosition) == "function" then
            local cursorX, cursorY = GetCursorPosition()
            if cursorX and math.abs(cursorX - self._msufDragCursorX) <= 4
                and math.abs(cursorY - (self._msufDragCursorY or 0)) <= 4 then
                suppress = false
            end
        end
        -- Closing the popup during a press retires the button under the pointer.
        if suppress or (not wasOutline and self._msufOutlineOnly) then self._suppressNextClick = true end
        if EM2.Focus and EM2.Focus.SetHover and MouseOverMover(self) then
            EM2.Focus.SetHover(key, nil, nil, { source = "mover", force = true })
        end
        return moved
    end

    mover._msufEM2BeginDrag = BeginMoverDrag
    mover._msufEM2EndDrag = EndMoverDrag
    mover:SetScript("OnMouseDown", function(self, button)
        if not self._dragging and (button == "LeftButton" or button == "RightButton") then
            self._suppressNextClick = nil
        end
        if button == "LeftButton" then
            --- The second press of a double-click must not start another drag; a real
            --- drag still starts from OnDragStart.
            local now, last = GetTime(), self._lastPress
            --- The handler goes on with the first press, so creating a mover costs nothing extra.
            if not self._msufOutlineOnly and not self:GetScript("OnDoubleClick") then
                self:SetScript("OnDoubleClick", MoverDoubleClick)
            end
            local again = last and now > last and now - last <= DOUBLE_CLICK_SECONDS
            self._lastPress = not again and now or nil
            if again then return end
        end
        return BeginMoverDrag(self, button)
    end)
    mover:SetScript("OnMouseUp", EndMoverDrag)
    mover:SetScript("OnDragStart", BeginMoverDrag)
    mover:SetScript("OnDragStop", EndMoverDrag)
    mover:SetScript("OnHide", function(self)
        StopPendingDrag(self)
        if self._dragging then EndMoverDrag(self, "LeftButton") end
        for _, region in ipairs(self._msufSupplementalRegions or {}) do region:Hide() end
    end)

    BindMoverPopup(mover, key, cfg)

    movers[key] = mover
    if not deferSync then
        local frame = cfg.getFrame and cfg.getFrame()
        if frame then SyncMoverToFrame(mover, frame, cfg) end
    end
    return mover
end

-- A temporary view over the edit canvas. The four pieces follow the mover during
-- a drag, and the aura previews of other elements hide: they would lie over the
-- uncovered frame. Neither gameplay frame alpha nor a module's profile is touched.
-- true is the toolbar's view and stays until "Show all". "popup" is a popup's
-- "Only show this": it covers the screen only while a popup is open, so closing
-- one brings every frame back and the next popup shows its own frame alone.
local onlySelection, shade, shaded
function Movers.SelectionOnly()
    return onlySelection == true or onlySelection == "popup" and EM2.Popups.IsAnyOpen() == true
end

--- How far the view opens around a mover: 2 px, and as far as the mover's other
--- regions reach (Boss 2-5 share the mover of Boss 1).
local function UncoveredReach(mover)
    local l, r, t, b = 2, 2, 2, 2
    local base, regions = moverGeom[mover], mover._msufSupplementalRegions
    if mover._msufOutlineOnly or not (base and regions) then return l, r, t, b end
    for _, region in ipairs(regions) do
        local rect = region:IsShown() and moverGeom[region]
        if rect then
            l, r = max(l, base.x - rect.x + 2), max(r, rect.x + rect.w - base.x - base.w + 2)
            t, b = max(t, rect.y - base.y + 2), max(b, base.y - base.h - rect.y + rect.h + 2)
        end
    end
    return l, r, t, b
end

-- The group moves as one. Keep the panes anchored to the lead and open them
-- far enough to include the other members, including independent aura lanes.
local function SelectionReach(mover)
    local l, r, t, b = UncoveredReach(mover)
    if not group then return l, r, t, b end
    local left, right, top, bottom = FrameRectToUI(mover)
    if not left then return l, r, t, b end
    for key in pairs(group) do
        local member = movers[key] or auraAdapter and auraAdapter.Frame(key)
        if member and member ~= mover and member:IsShown() then
            local x1, x2, y1, y2 = FrameRectToUI(member)
            if x1 then
                local ml, mr, mt, mb = UncoveredReach(member)
                l, r = max(l, left - x1 + ml), max(r, x2 - right + mr)
                t, b = max(t, y1 - top + mt), max(b, bottom - y2 + mb)
            end
        end
    end
    return l, r, t, b
end

local function ShadeAround(mover)
    if not (mover or shaded) then return end
    shaded = mover
    if auraAdapter then auraAdapter.ShowOnly(mover, mover and group, groupSize) end
    if not mover then
        if shade then shade:Hide() end
        return
    end
    if not shade then
        shade = CreateFrame("Frame", nil, moverParent)
        shade:SetAllPoints(moverParent)
        -- Independent aura samples also use FULLSCREEN above the normal movers.
        shade:SetFrameLevel(1000)
        shade:EnableMouse(false)
        shade.panes = {}
        for i = 1, 4 do
            local piece = shade:CreateTexture(nil, "BACKGROUND")
            piece:SetColorTexture(0.025, 0.035, 0.045, .95)
            shade.panes[i] = piece
        end
    end
    local top, bottom, left, right = unpack(shade.panes)
    local extent = 2 * max(UIParent:GetWidth(), UIParent:GetHeight())
    local l, r, t, b = SelectionReach(mover)
    for _, piece in ipairs(shade.panes) do piece:ClearAllPoints() end
    top:SetSize(extent, extent)
    bottom:SetSize(extent, extent)
    top:SetPoint("BOTTOM", mover, "TOP", 0, t)
    bottom:SetPoint("TOP", mover, "BOTTOM", 0, -b)
    left:SetPoint("TOPRIGHT", mover, "TOPLEFT", -l, t)
    left:SetPoint("BOTTOMRIGHT", mover, "BOTTOMLEFT", -l, -b)
    left:SetWidth(extent)
    right:SetPoint("TOPLEFT", mover, "TOPRIGHT", r, t)
    right:SetPoint("BOTTOMLEFT", mover, "BOTTOMRIGHT", r, -b)
    right:SetWidth(extent)
    shade:Show()
end

--- Creates any missing mover and puts every registered mover on its frame;
--- one whose frame does not exist right now hides.
local function SyncRegisteredMovers(reg)
    local isolated = Movers.SelectionOnly() and selectionKey
    local selected = isolated and reg[isolated]
    local focus = selected and (not selected.isEnabled or selected.isEnabled() ~= false) and selected.getFrame and selected.getFrame()
    -- Aura groups draw their own frame instead of a mover.
    local auraFrame = isolated and not selected and auraAdapter and auraAdapter.Frame(isolated)
    focus = focus or auraFrame
    local memberHidden = false
    for k, c in pairs(reg) do
        local enabled = (not focus or k == selectionKey or group and group[k]) and (not c.isEnabled or c.isEnabled() ~= false)
        local f = enabled and c.getFrame and c.getFrame()
        if enabled and not movers[k] and (c.popupType ~= "resource" or f) then CreateMover(k, c, true) end
        local m = movers[k]
        if m then
            if f then
                SyncMoverToFrame(m, f, c)
                if not m:IsShown() then m:Show() end
                m:UpdateLabelVisibility(f)
            else
                if m:IsShown() then m:Hide() end
                memberHidden = memberHidden or group ~= nil and group[k] == true
                local regions = m._msufSupplementalRegions
                if regions then
                    for _, region in ipairs(regions) do region:Hide() end
                end
            end
        end
    end
    if group and auraAdapter and not memberHidden then
        for k in pairs(group) do
            if auraAdapter.HasKey(k) and not auraAdapter.IsGroupable(k) then
                memberHidden = true
                break
            end
        end
    end
    -- A member that cannot be seen cannot move with the others.
    if memberHidden then
        Movers.ClearGroup()
        if isolated then return end -- ClearGroup already synced the single selection.
    end
    ShadeAround(auraFrame or focus and movers[selectionKey] or nil)
end

function Movers.SetSelectionOnly(on, whilePopupOpen)
    if IsConfigCombatLocked() or EM2.Ticker and EM2.Ticker.IsDragging() then return end
    -- A drag can leave a different unit's popup open. Its footer acts on that
    -- unit, while the toolbar continues to act on the current selection.
    if on == true and whilePopupOpen and EM2.UnitPopup.IsOpen() then
        local key = EM2.Focus.GetPopupKey()
        if key and key ~= selectionKey then EM2.State.SetUnitKey(key) end
    end
    onlySelection = on == true and (whilePopupOpen and "popup" or true) or nil
    Movers.SyncAll()
    EM2.QuickPopup.SyncOnlyThis()
    if EM2.HUD then EM2.HUD.RefreshControls(true) end
end

--- A popup opened or closed: only its own view depends on that.
function Movers.PopupsChanged()
    if onlySelection == "popup" and not EM2.Ticker.DeferPopupMoverSync() then Movers.SyncAll() end
end

--- Aura previews were refreshed: the view follows when the selected one came or went.
function Movers.AuraGroupsChanged()
    if Movers.SelectionOnly() and auraAdapter.HasKey(selectionKey)
        and auraAdapter.Frame(selectionKey) ~= shaded then Movers.SyncAll() end
end

function Movers.Show()
    local entering = not moverParent or not moverParent:IsShown()
    if not moverParent then
        moverParent = PixelLayoutRegion(CreateFrame("Frame", "MSUF_EM2_MoverParent", UIParent), true)
        moverParent:SetAllPoints(UIParent)
        moverParent:SetFrameStrata("FULLSCREEN")
        groupEvents = CreateFrame("Frame")
        groupEvents:SetScript("OnEvent", OnGroupEvent)
    end
    moverParent:Show()
    local reg = EM2.Registry and EM2.Registry.All()
    if not reg then return end
    SyncRegisteredMovers(reg)
    if entering then
        local onEntry = Movers.onEntry
        Movers.onEntry = nil
        if onEntry then onEntry(EM2) end
        U.PlayEntryFade(moverParent)
    end
end

function Movers.MarkSelection(key)
    if selectionKey == key then return end
    if group and not group[key] then DropGroup() end
    local prevKey = selectionKey
    selectionKey = key
    if Movers.SelectionOnly() then Movers.SyncAll() end
    if prevKey then Repaint(prevKey) end
    if key then Repaint(key) end
end

function Movers.Hide()
    Movers.onEntry = nil
    if group then DropGroup() end
    local previous = selectionKey
    onlySelection, selectionKey, auraDragLead = nil, nil, nil
    if previous and auraAdapter and auraAdapter.HasKey(previous) then Repaint(previous) end
    ShadeAround(nil)
    if moverParent then
        U.StopEntryFade(moverParent)
        moverParent:Hide()
    end
    for _, m in pairs(movers) do m:Hide() end
end
function Movers.IsShown() return moverParent and moverParent:IsShown() or false end
function Movers.All() return movers end
function Movers.Get(k) return movers[k] end

function Movers.Remove(key)
    local mover = key and movers[key]
    if not mover then return false end
    if group and group[key] then Movers.ClearGroup() end
    StopPendingDrag(mover)
    if mover._dragging and type(mover._msufEM2EndDrag) == "function" then
        mover:_msufEM2EndDrag("LeftButton")
    end
    if EM2.OverlapPicker then EM2.OverlapPicker.Unregister(mover) end
    mover:Hide()
    mover:EnableMouse(false)
    for _, region in ipairs(mover._msufSupplementalRegions or {}) do
        region:Hide()
        if region.EnableMouse then region:EnableMouse(false) end
    end
    moverGeom[mover] = nil
    moverClamped[mover] = nil
    moverVisualState[mover] = nil
    movers[key] = nil
    if shaded == mover then ShadeAround(nil) end
    return true
end

function Movers.SyncAll()
    if not moverParent or not moverParent:IsShown() then return end
    if EM2.Ticker and EM2.Ticker.IsDragging() then return end
    local reg = EM2.Registry and EM2.Registry.All()
    if not reg then return end
    -- pairs never yields a nil value, so every entry is a registered mover.
    SyncRegisteredMovers(reg)
end

--- Puts one existing mover back on its frame, for code that moved a single
--- frame. Showing, hiding and labels stay with SyncAll.
function Movers.SyncKey(key)
    local m = movers[key]
    if not (m and moverParent and moverParent:IsShown()) then return false end
    if EM2.Ticker and EM2.Ticker.IsDragging() then return false end
    local c = EM2.Registry and EM2.Registry.Get and EM2.Registry.Get(key)
    local f = c and c.getFrame and c.getFrame()
    -- SyncAll owns isolation. A hidden mover must not show sibling hit regions.
    if not f or not m:IsShown() then return false end
    SyncMoverToFrame(m, f, c)
    return true
end
