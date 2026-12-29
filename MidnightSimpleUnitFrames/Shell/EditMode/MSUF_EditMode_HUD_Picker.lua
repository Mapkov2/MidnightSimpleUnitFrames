--- EditMode/MSUF_EditMode_HUD_Picker.lua - the toolbar's frame and settings pickers
local _, MSUF = ...
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local HUD, DockUI, Kit, Selection = EM2.HUD, EM2.HUDDock, EM2.HUDKit, EM2.HUDSelection
local TH, HelpText, W8, MakeFS = Kit.TH, Kit.HelpText, Kit.W8, Kit.MakeFS
local CurrentSelectionKey, BlockHUDConfigLocked = Selection.CurrentSelectionKey, Selection.BlockHUDConfigLocked
local LABEL_BY_KEY = Selection.LABEL_BY_KEY
local EnsureDockState = DockUI.EnsureDockState
local ScheduleDockAutoHide = DockUI.ScheduleDockAutoHide

--- Frame picker
---
--- Clicking a mover is the normal way to select something, but a frame that sits
--- underneath another one cannot be clicked at all - which leaves the user with no
--- way to move it back out. The toolbar's context button therefore opens this list
--- of every placeable element, so selection never depends on hitting a mover.
--- The field on its toolbar side narrows it by name.
local PICKER_ROW_H = 24
local PICKER_WIDTH = 190
local PICKER_SEARCH_H = 28

--- string.lower knows ASCII only; the shipped languages also need the Latin-1
--- and Cyrillic capitals.
local function FoldLatin(byte) return "\195" .. string.char(byte:byte() + 32) end
local function FoldCyrillic(byte)
    byte = byte:byte()
    return byte < 160 and "\208" .. string.char(byte + 32) or "\209" .. string.char(byte - 32)
end
local function Fold(text)
    return (text:lower():gsub("\195([\128-\158])", FoldLatin):gsub("\208([\144-\175])", FoldCyrillic))
end

--- Every word of the query has to occur, in any order. The key finds an
--- element by its English name in a translated client too.
local function Matches(key, label, query)
    local text = Fold(label .. " " .. key)
    for word in query:gmatch("%S+") do
        if not text:find(word, 1, true) then return false end
    end
    return true
end

local function ByLabel(a, b) return a.label < b.label end

--- Aura groups have no mover of their own. Only a search lists them: they
--- would double the plain list.
local function AddAuraRows(rows, query)
    local auras, found, seen = EM2.Movers.GetAuraGroupAdapter(), {}, {}
    if not auras then return end
    auras.Each(function(key)
        local label = not seen[key] and auras.Label(key)
        seen[key] = true
        if label and Matches(key, label, query) then found[#found + 1] = { key = key, label = label } end
    end)
    table.sort(found, ByLabel)
    for i = 1, #found do rows[#rows + 1] = found[i] end
end

--- Rows for the picker: everything the Edit Mode registry can currently place.
--- Elements without a live frame have no mover on screen, so listing them would
--- offer a selection that cannot go anywhere.
local function FramePickerRows(query)
    local registry = EM2.Registry
    local rows = {}
    if not (registry and registry.Order) then return rows end
    local selected = CurrentSelectionKey()
    local keys = registry.Order()
    for i = 1, #keys do
        local key = keys[i]
        local cfg = registry.Get and registry.Get(key)
        local frame = cfg and cfg.getFrame and cfg.getFrame()
        local enabled = not (cfg and cfg.isEnabled) or cfg.isEnabled() ~= false
        local label = cfg and frame and enabled and EM2.Util.ElementLabel(key, cfg)
        if label and Matches(key, label, query) then
            rows[#rows + 1] = { key = key, label = label, selected = key == selected }
        end
    end
    return rows
end

local function SelectFrameFromPicker(key)
    if BlockHUDConfigLocked() then return end
    if not key then return end
    -- Opening a single frame hands the arrow keys to it, including when it was the group lead.
    EM2.Movers.ClearGroup()
    local auras = EM2.Movers.GetAuraGroupAdapter()
    if auras and auras.HasKey(key) then
        auras.Open(key)
        HUD.SetStatus(string.format(HelpText("Selected %s"), auras.Label(key)), "ok")
        HUD.RefreshControls()
        return
    end
    if EM2.State and EM2.State.SetUnitKey then EM2.State.SetUnitKey(key) end
    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(key, nil, nil, { source = "hud-picker" })
    end
    --- Anchoring to the mover puts the popup next to the frame it edits, exactly
    --- like clicking the mover would.
    local mover = EM2.Movers and EM2.Movers.Get and EM2.Movers.Get(key)
    if EM2.Popups and EM2.Popups.Open then EM2.Popups.Open(key, mover) end
    if EM2.Focus and EM2.Focus.Pulse then
        EM2.Focus.Pulse(key, "frame", nil, { source = "hud-picker", duration = 0.32 })
    end
    local cfg = EM2.Registry and EM2.Registry.Get and EM2.Registry.Get(key) or nil
    HUD.SetStatus(string.format(HelpText("Selected %s"), EM2.Util.ElementLabel(key, cfg)), "ok")
    HUD.RefreshControls()
end

--- The inspector row's picker: select a frame and jump straight into its settings
--- page. No mover popup, no pulse: the row's chevron advertises menu navigation.
local function OpenSettingsForKey(key)
    if BlockHUDConfigLocked() then return end
    if not key then return end
    EM2.State.SetUnitKey(key)
    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(key, nil, nil, { source = "hud-menu-picker", openSettings = true })
    end
    local opener = (EM2.Focus and EM2.Focus.OpenFullSettings)
        or MSUF.Require("MSUF_EM2_OpenFocusSettings", "Shell/EditMode/MSUF_EditMode_HUD_Picker.lua")
    if opener() then
        HUD.SetStatus(HelpText("Opened settings"), "ok")
    else
        HUD.SetStatus(HelpText("Settings unavailable"), "warn")
    end
    HUD.RefreshControls()
end

local function PositionFramePicker(picker, btn)
    picker:ClearAllPoints()
    local dock = EnsureDockState().dock
    if dock == "BOTTOM" then
        picker:SetPoint("BOTTOM", btn, "TOP", 0, 4)
    elseif dock == "LEFT" then
        picker:SetPoint("TOPLEFT", btn, "TOPRIGHT", 6, 0)
    elseif dock == "RIGHT" then
        picker:SetPoint("TOPRIGHT", btn, "TOPLEFT", -6, 0)
    else
        picker:SetPoint("TOP", btn, "BOTTOM", 0, -4)
    end
    --- The search field keeps its place at the toolbar while the list shrinks.
    local box, side, y = picker._search, "TOP", -5
    if dock == "BOTTOM" then side, y = "BOTTOM", 5 end
    box:ClearAllPoints()
    box:SetPoint(side .. "LEFT", picker, side .. "LEFT", 5, y)
    box:SetPoint(side .. "RIGHT", picker, side .. "RIGHT", -5, y)
    picker._rowsTop = dock == "BOTTOM" and 3 or 3 + PICKER_SEARCH_H
end

local BuildFramePickerRows

local function PickRow(picker, key)
    local action = picker._onPick
    picker:Hide()
    if action then action(key) end
end

local function CreatePickerSearch(picker)
    local box = EM2.QuickPopup.Box(picker, PICKER_WIDTH - 10, { maxLetters = 40, valueFontSize = 13 })
    box:SetJustifyH("LEFT")
    box:SetTextInsets(8, 8, 0, 0)
    local hint = MakeFS(box, "caption", TH.textR, TH.textG, TH.textB, 0.55)
    hint:SetPoint("LEFT", box, "LEFT", 8, 0)
    hint:SetText(HelpText("Search"))
    box:SetScript("OnTextChanged", function(self)
        hint:SetShown(self:GetText() == "")
        if picker:IsShown() then BuildFramePickerRows(picker) end
    end)
    box:SetScript("OnEnterPressed", function()
        if picker._firstMatch then PickRow(picker, picker._firstMatch) end
    end)
    box:SetScript("OnEscapePressed", function(self)
        if self:GetText() ~= "" then self:SetText("") else picker:Hide() end
    end)
    picker._search = box
    picker._empty = MakeFS(picker, "caption", TH.textR, TH.textG, TH.textB, 0.62)
    picker._empty:SetText(HelpText("No results"))
end

--- One list frame serves both dropdowns; the owning button and the action to run
--- are set per open, so the toolbar picker and the inspector menu picker cannot be
--- on screen at once and share all chrome.
local function EnsureFramePicker()
    if DockUI.framePicker then return DockUI.framePicker end
    local picker = DockUI.PixelLayoutRegion(CreateFrame("Frame", nil, UIParent, "BackdropTemplate"))
    picker:SetFrameStrata("TOOLTIP")
    picker:SetFrameLevel(1300)
    picker:SetClampedToScreen(true)
    picker:EnableMouse(true)
    DockUI.PixelLayoutRegion(picker, "SetBackdrop", { bgFile = W8, edgeFile = W8, edgeSize = 1,
                         insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    picker:SetBackdropColor(TH.r1Bg[1], TH.r1Bg[2], TH.r1Bg[3], 0.98)
    picker:SetBackdropBorderColor(TH.edge[1], TH.edge[2], TH.edge[3], 0.90)
    picker:Hide()
    picker._rows = {}
    CreatePickerSearch(picker)
    --- Close once the pointer has left both the button and the list, the same
    --- forgiving behaviour the quick popups use for their small menus. The
    --- Forever gamepad navigation (Game/Forever/PadNavigation.lua) holds it open
    --- while the Gamepad UI is on.
    --- A typed query holds it too, until a click lands somewhere else.
    --- Detach OnUpdate on hide so a closed or combat-hidden picker uses 0.0 CPU.
    local function PickerOnUpdate(self)
        if not self:IsShown() or (InCombatLockdown and InCombatLockdown()) then
            self:SetScript("OnUpdate", nil)
            self:Hide()
            return
        end
        local owner = self._owner
        if (self._msufPadHeld and MSUF.PadNavigation.IsGamepadUI())
            or (owner and owner:IsMouseOver()) or self:IsMouseOver() then
            self._closeAt = nil
        elseif self._search:GetText() ~= "" then
            self._closeAt = nil
            if IsMouseButtonDown() then self:Hide() end
        elseif not self._closeAt then
            self._closeAt = GetTime() + 0.4
        elseif GetTime() >= self._closeAt then
            self:Hide()
        end
    end
    picker:SetScript("OnShow", function(self)
        if InCombatLockdown and InCombatLockdown() then self:Hide() return end
        self:SetScript("OnUpdate", PickerOnUpdate)
    end)
    picker:SetScript("OnHide", function(self)
        self._closeAt = nil
        self:SetScript("OnUpdate", nil)
        self._search:SetText("")
        self._search:ClearFocus()
        -- An open list keeps the toolbar visible, so the wait starts again here.
        ScheduleDockAutoHide()
    end)
    DockUI.framePicker = picker
    return picker
end

function BuildFramePickerRows(picker)
    local query = Fold(picker._search:GetText())
    local searching = query:find("%S") ~= nil
    local rows = FramePickerRows(query)
    if searching and picker._onPick == SelectFrameFromPicker then AddAuraRows(rows, query) end
    picker._firstMatch = searching and rows[1] and rows[1].key or nil
    --- A list taller than the screen would push the search field off it.
    local perColumn = math.max(1, math.floor((UIParent:GetHeight() * 0.85 - PICKER_SEARCH_H) / PICKER_ROW_H))
    local top = picker._rowsTop
    local widgets = picker._rows
    for i = 1, #rows do
        local data = rows[i]
        local item = widgets[i]
        if not item then
            item = DockUI.PixelLayoutRegion(CreateFrame("Button", nil, picker))
            item:SetSize(PICKER_WIDTH - 6, PICKER_ROW_H)
            item._bg = DockUI.PixelLayoutRegion(item:CreateTexture(nil, "BACKGROUND"))
            item._bg:SetAllPoints()
            item._fs = MakeFS(item, "caption", TH.textR, TH.textG, TH.textB, 0.94)
            --- Both edges anchored plus no wrapping: a long localized label is
            --- truncated inside its row instead of spilling out of the list.
            item._fs:SetPoint("LEFT", item, "LEFT", 9, 0)
            item._fs:SetPoint("RIGHT", item, "RIGHT", -8, 0)
            item._fs:SetJustifyH("LEFT")
            item._fs:SetWordWrap(false)
            local hl = DockUI.PixelLayoutRegion(item:CreateTexture(nil, "HIGHLIGHT"))
            hl:SetAllPoints()
            hl:SetColorTexture(TH.onR, TH.onG, TH.onB, 0.18)
            item:SetScript("OnClick", function(self) PickRow(picker, self._msufKey) end)
            widgets[i] = item
        end
        local row = (i - 1) % perColumn
        item:SetPoint("TOPLEFT", picker, "TOPLEFT",
            3 + (i - 1 - row) / perColumn * (PICKER_WIDTH - 6), -(top + row * PICKER_ROW_H))
        item._msufKey = data.key
        item._fs:SetText(data.label)
        if data.selected then
            item._bg:SetColorTexture(TH.onR, TH.onG, TH.onB, 0.16)
            item._fs:SetTextColor(TH.onR, TH.onG, TH.onB, 1)
        else
            --- Enter takes the first match; it looks like the row under the mouse.
            item._bg:SetColorTexture(TH.onR, TH.onG, TH.onB, searching and i == 1 and 0.18 or 0)
            item._fs:SetTextColor(TH.textR, TH.textG, TH.textB, 0.94)
        end
        item:Show()
    end
    for i = #rows + 1, #widgets do widgets[i]:Hide() end
    picker._empty:SetShown(#rows == 0)
    picker._empty:SetPoint("TOPLEFT", picker, "TOPLEFT", 12, -(top + 6))
    picker:SetSize(math.max(1, math.ceil(#rows / perColumn)) * (PICKER_WIDTH - 6) + 6,
        math.max(1, math.min(#rows, perColumn)) * PICKER_ROW_H + PICKER_SEARCH_H + 6)
    return #rows
end

local function TogglePicker(owner, onPick)
    if not owner then return end
    local picker = EnsureFramePicker()
    --- Clicking the button that already owns the open list closes it; clicking the
    --- other one hands the list over instead of stacking a second menu.
    if picker:IsShown() then
        picker:Hide()
        if picker._owner == owner then return end
    end
    picker._owner, picker._onPick = owner, onPick
    PositionFramePicker(picker, owner)
    if BuildFramePickerRows(picker) == 0 then
        HUD.SetStatus(HelpText("No frames to select"), "warn")
        return
    end
    picker._closeAt = nil
    DockUI.ReleaseTooltip()
    picker:Show()
    --- Ready to type at once; the gamepad reaches the field on its own.
    local pad = MSUF.PadNavigation
    if picker:IsShown() and not (pad and pad.IsGamepadUI()) then picker._search:SetFocus() end
end

--- Reached through HUD: the toolbar buttons, its refresh and HUD.Hide call
--- these.
function HUD.ToggleFramePicker()
    TogglePicker(DockUI.contextBtn, SelectFrameFromPicker)
end

--- The inspector row's chevron: choose a frame and open its settings page.
function HUD.ToggleMenuPicker()
    TogglePicker(DockUI.inspectorSelection, OpenSettingsForKey)
end

--- Re-renders the open list so its highlight follows the current selection.
function HUD.RefreshFramePicker()
    local picker = DockUI.framePicker
    if picker and picker:IsShown() then BuildFramePickerRows(picker) end
end

function HUD.CloseFramePicker()
    if DockUI.framePicker then DockUI.framePicker:Hide() end
end

-- Popup targets share one click-time hit test. The registered frames are
-- addon-owned input overlays, including the overlays made for Suite elements.
local Overlap = {}
EM2.OverlapPicker = Overlap
local targets = {}
local activeMenu, activeX, activeY
local outline
local nextTargetOrder = 0

function Overlap.Register(frame, label, openPopup)
    nextTargetOrder = nextTargetOrder + 1
    local name = label:GetText()
    targets[frame] = {
        label = label, name = name ~= "" and name or HelpText("Frame"),
        open = openPopup, order = nextTargetOrder,
    }
end

function Overlap.AddRegion(frame, region)
    local target = targets[frame]
    if not target then return end
    target.regions = target.regions or {}
    target.regions[#target.regions + 1] = region
end

function Overlap.Unregister(frame)
    targets[frame] = nil
end

local IsSecret = issecretvalue
local function Interactive(frame)
    local visible = frame:IsVisible()
    if IsSecret(visible) or not visible or not frame:IsMouseEnabled() then return false end
    local alpha = frame:GetEffectiveAlpha()
    return not IsSecret(alpha) and alpha > 0
end

local function Contains(frame, x, y)
    if not Interactive(frame) then return false end
    local l, r, t, b = MSUF.Geometry.EditRect(frame)
    return l and l < r and b < t and x >= l and x <= r and y >= b and y <= t
end

local function HitRegion(frame, target, x, y)
    if Contains(frame, x, y) then return frame end
    if target.regions then
        for _, region in ipairs(target.regions) do
            if Contains(region, x, y) then return region end
        end
    end
end

local function ClearOverlapOutline()
    if outline then outline:Hide() end
end

-- Opening the list closes the raid popup. Its body then stops taking
-- input, but the same registered mover remains selectable via its border.
local function Selectable(region)
    if not region._msufOutlineOnly then return Interactive(region) end
    local edges = region._msufSupplementalRegions
    return edges and edges[1] and Interactive(edges[1])
end

local function ShowOverlapOutline(region)
    if not Selectable(region) then return end
    if not outline then
        outline = DockUI.PixelLayoutRegion(CreateFrame("Frame", nil, UIParent, "BackdropTemplate"))
        outline:SetFrameStrata("FULLSCREEN_DIALOG")
        DockUI.PixelLayoutRegion(outline, "SetBackdrop", { edgeFile = W8, edgeSize = 2 })
        outline:SetBackdropBorderColor(TH.onR, TH.onG, TH.onB, 1)
    end
    outline:ClearAllPoints()
    outline:SetAllPoints(region)
    outline:Show()
end

function Overlap.IsOpen() return activeMenu ~= nil end

function Overlap.Close()
    if activeMenu then Menu.GetManager():CloseMenu(activeMenu) end
end

local function PickOverlap(row)
    ClearOverlapOutline()
    -- The native menu closes after dispatch. Opening the quick popup may
    -- close other Edit Mode popups from inside this callback.
    activeMenu = nil
    if EM2.State.IsActive() and not EM2.Util.IsConfigCombatLocked()
        and targets[row.frame] == row.target and Selectable(row.region)
    then
        row.open(row.anchor)
    end
end

local function BuildOverlapMenu(_, root, rows)
    root:SetScrollMode(math.min(292, UIParent:GetHeight() * 0.7))
    for _, row in ipairs(rows) do
        local entry = root:CreateButton(row.label, PickOverlap, row)
        entry:SetOnEnter(function()
            if Selectable(row.region) then
                ShowOverlapOutline(row.frame._msufOutlineOnly and row.frame or row.region)
            end
        end)
        entry:SetOnLeave(ClearOverlapOutline)
    end
end

local function OrderOverlap(a, b)
    if a.clicked ~= b.clicked then return a.clicked end
    if a.label ~= b.label then return a.label < b.label end
    return a.order < b.order
end

function Overlap.TryOpen(frame, anchor, openPopup)
    local clicked = targets[frame]
    anchor = anchor or frame
    if not (clicked and EM2.State.IsActive() and Interactive(anchor)) then return false end
    if EM2.Util.IsConfigCombatLocked() or IsModifierKeyDown() then return false end
    if not (MenuUtil and MenuUtil.CreateContextMenu) then return false end
    -- A native context menu hands the addon-created proxy to Blizzard's gamepad focus manager.
    local input = InputUtil
    if input and input.IsGamepadUIEnabled and input.IsGamepadUIEnabled() == true then return false end

    local cursorX, cursorY = GetCursorPosition()
    if not (cursorX and cursorY) then return false end
    -- A native aura click can also propagate to the mover underneath it.
    if activeMenu and cursorX == activeX and cursorY == activeY then return true end
    local scale = UIParent:GetEffectiveScale()
    local x, y = cursorX / scale, cursorY / scale
    local rows = {}
    for other, target in pairs(targets) do
        local isClicked = other == frame
        local region = HitRegion(other, target, x, y) or (isClicked and anchor)
        if region then
            local name = target.label:GetText()
            rows[#rows + 1] = {
                frame = other, target = target, region = region,
                anchor = isClicked and anchor or other,
                open = (isClicked and openPopup) or target.open,
                label = name ~= "" and name or target.name, clicked = isClicked, order = target.order,
            }
        end
    end
    if #rows < 2 then return false end
    table.sort(rows, OrderOverlap)
    HUD.CloseFramePicker()
    EM2.Popups.CloseAll()
    local menu = MenuUtil.CreateContextMenu(anchor, BuildOverlapMenu, rows)
    if not menu then return false end
    activeMenu, activeX, activeY = menu, cursorX, cursorY
    menu:SetClosedCallback(function()
        if activeMenu == menu then activeMenu = nil end
        ClearOverlapOutline()
    end)
    return true
end
