-- Group preview selection owner.
local _, MSUF = ...
local M = MSUF.MSUF2
local RequireFields = M.PreviewContracts.RequireFields
local T = M.Theme
local Specs = M.GroupPreviewSpecs
local PreviewHelpers = M.PreviewHelpers
local Fallbacks = M.Fallbacks
local WHITE8X8 = Specs.WHITE8X8
local Tr = M.Tr
local floor = math.floor
local Chrome = RequireFields("GroupSelection.Chrome", M.GroupPreviewChrome, "ApplyGroupPreviewFlatBackdrop RegisterGroupPreviewControl UpdateHint")
local ApplyGroupPreviewFlatBackdrop = Chrome.ApplyGroupPreviewFlatBackdrop
local RegisterGroupPreviewControl = Chrome.RegisterGroupPreviewControl
local UpdateHint = Chrome.UpdateHint
local Model = RequireFields("GroupSelection.Model", M.GroupPreviewModel,
    "Conf CurrentScope CurrentSpellInfo CurrentSpellPlaced CurrentStatusSpec MockPowerHeight PreviewRole PreviewScopeLabel Round StatusSpecs")
local Conf = Model.Conf
local CurrentScope = Model.CurrentScope
local CurrentSpellPlaced = Model.CurrentSpellPlaced
local CurrentStatusSpec = Model.CurrentStatusSpec
local MockPowerHeight = Model.MockPowerHeight
local PreviewScopeLabel = Model.PreviewScopeLabel
local Round = Model.Round
local SymbolOrigin = M.GroupPreviewHandleStorage.SymbolOrigin
local StatusSpecs = Model.StatusSpecs

local ExportPublic = MSUF.ExportPublic
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", "Menu2/GroupPreview_Selection")
local HANDLE_FALLBACK_COLOR = { 0.70, 0.80, 1.00 }
-- Handle box and select border draw only with the Guides layer on, so the paint that first shows one builds its
-- backdrop. One shared table: SetBackdrop skips the table a frame already holds (HasBackdropInfo compares identity).
local GUIDE_BACKDROP = { bgFile = WHITE8X8, edgeFile = WHITE8X8, edgeSize = 1 }
local NudgeStep = PreviewHelpers.NudgeStep or Fallbacks.One
local SECTION_PAGE, PAGE_FOCUS = Specs.SECTION_PAGE, Specs.PAGE_FOCUS
local function PageForGFSection(sectionKey)
    return SECTION_PAGE[sectionKey or ""]
end
local function PreviewFocusForPage(pageKey)
    local focus = M.gfPreviewFocus
    if focus and PageForGFSection(focus) == pageKey then return focus end
    return PAGE_FOCUS[pageKey]
end
-- The aura lane each aura section drives; the EM2 focus request names the same lane.
local SECTION_AURA_LANE = { buffs = "buff", debuffs = "debuff", externals = "externals" }
local SCOPE_PAGE_KEY = { raid = "gf_raid", mythicraid = "gf_mythicraid" }
local function OpenGFSection(sectionKey, box, handle, editorOnly, source)
    if M.EditorPreview and M.EditorPreview.Open(box, handle, source or "group-preview") then return true end
    if editorOnly then return false end
    M.gfPreviewFocus = sectionKey
    local pageKey = PageForGFSection(sectionKey)
    if not (pageKey and M.SelectPage) then return false end
    local lane = SECTION_AURA_LANE[sectionKey]
    local scope = CurrentScope()
    if M.SetMenuStateValue then
        M.SetMenuStateValue("gfScope", scope)
        if pageKey == "gf_auras" then
            M.SetMenuStateValue("auraStyleGFScope", scope == "mythicraid" and "raid" or scope)
            if lane then
                M.gfAuraLaneSelection = M.gfAuraLaneSelection or {}
                M.gfAuraLaneSelection[scope] = lane
                M.gfAuraToolSelection = M.gfAuraToolSelection or {}
                local tools = M.gfAuraToolSelection[scope]
                if type(tools) ~= "table" then
                    tools = {}
                    M.gfAuraToolSelection[scope] = tools
                end
                tools[lane] = "layout"
                if lane ~= "externals" then M.SetMenuStateValue("auraStyleGFLane", lane) end
            end
        end
    end
    if sectionKey == "portrait" then
        M.unitPortraitTabSelection = M.unitPortraitTabSelection or {}
        M.unitPortraitTabSelection.gf_party = "placement"
    elseif sectionKey == "sicons" then
        M.gfStatusIconTabSelection = M.gfStatusIconTabSelection or {}
        M.gfStatusIconTabSelection[scope] = "basic"
    end
    ExportPublic("MSUF_EM2_MenuFocusRequest", {
        key = SCOPE_PAGE_KEY[scope] or "gf_party",
        component = sectionKey,
        lane = lane,
        pageKey = pageKey,
        sectionId = lane and "auras" or sectionKey,
        source = "group-preview",
        explicit = true,
        changedAt = GetTime and GetTime() or 0,
    })
    -- The scope/lane/tool view retains its bound controls across preview routes.
    return M.SelectPage(pageKey) ~= false
end
local function HandleText(handle)
    if not handle then return "Group preview" end
    if handle._key == "buff" then return Tr("Buffs") end
    if handle._key == "debuff" then return Tr("Debuffs") end
    local label = handle._label
    local text = label and label.GetText and label:GetText()
    if text and text ~= "" then return text end
    local previewText = handle._previewText
    if previewText and previewText ~= "" then return previewText end
    return handle._key or "Group preview"
end
local GFTextFocus = (M.GroupPreviewTextFocus and M.GroupPreviewTextFocus.Install and M.GroupPreviewTextFocus.Install({
    CurrentScope = CurrentScope,
    Conf = Conf,
})) or {}
local CurrentTextKind = GFTextFocus.CurrentTextKind
local TextOffsetKeys = GFTextFocus.TextOffsetKeys
local TextLabel = GFTextFocus.TextLabel
local function SpellPlacedForHandle(handle, conf)
    local item = handle and handle._cfgSpellItem
    if type(item) ~= "table" then return nil end
    local specKey, auraName = item.specKey, item.auraName
    local specs = conf and conf.spellIndicators and conf.spellIndicators.specs
    local cfg = specKey and auraName and type(specs) == "table"
        and type(specs[specKey]) == "table" and specs[specKey][auraName] or nil
    if type(cfg) == "table" and type(cfg.placed) == "table" then return cfg.placed end
    if type(handle._msufSpellIndicatorPlaced) == "table" then return handle._msufSpellIndicatorPlaced end
    return nil
end
local function HandleOffsets(handle)
    if not handle then return nil end
    local conf = Conf(CurrentScope()) or {}
    if handle._cfgGroup then
        local auras = conf.auras or {}
        local cfg = auras[handle._cfgGroup] or {}
        if handle._cfgTrackedBuff then
            return cfg.trackedAnchor or "TOPLEFT", tonumber(cfg.trackedX) or 0, tonumber(cfg.trackedY) or 0
        end
        return cfg.anchor, tonumber(cfg.x) or 0, tonumber(cfg.y) or 0
    elseif handle._cfgStatus then
        local spec = handle._statusSpec or CurrentStatusSpec()
        if not spec then return nil end
        return conf[spec.anchor] or spec.defaultAnchor, tonumber(conf[spec.x]) or 0, tonumber(conf[spec.y]) or 0
    elseif handle._cfgSpell then
        -- Dynamic preview handles own an exact spec+aura identity. Never let
        -- their coordinates fall back to whichever spell the menu happened
        -- to select previously.
        local cfg
        if handle._cfgSpellItem then
            cfg = SpellPlacedForHandle(handle, conf) or {}
        else
            cfg = CurrentSpellPlaced(CurrentScope()) or {}
        end
        return cfg.anchor, tonumber(cfg.x) or 0, tonumber(cfg.y) or 0
    elseif handle._cfgDispelSymbol then
        return "DISPEL", SymbolOrigin(conf.dispelSymbolX), SymbolOrigin(conf.dispelSymbolY)
    elseif handle._cfgPortrait then
        return "PORTRAIT", tonumber(conf.portraitOffsetX) or 0, tonumber(conf.portraitOffsetY) or 0
    elseif handle._cfgPower then
        -- Fixed runtime anchor (TOP -> frame BOTTOM); only the offsets move.
        return "TOP", tonumber(conf.detachedPowerBarOffsetX) or 0, tonumber(conf.detachedPowerBarOffsetY) or -4
    elseif handle._cfgText then
        local kind = handle._cfgTextKind or CurrentTextKind()
        local slot = handle._cfgTextSlot
        local xKey, yKey = TextOffsetKeys(kind, slot)
        return (kind == "name" and (conf.nameAnchor or "LEFT") or TextLabel(kind, slot)), tonumber(conf[xKey]) or 0, tonumber(conf[yKey]) or 0
    end
    return nil
end
local function DefaultHandleOffsets(handle)
    if not handle then return 0, 0 end
    local gf, scope = MSUF.GF, CurrentScope()
    local source, xKey, yKey
    if handle._cfgGroup then
        local auras = gf.GetProfileDefault(scope, "auras") or {}
        source = auras[handle._cfgGroup] or {}
        xKey, yKey = "x", "y"
        if handle._cfgTrackedBuff then xKey, yKey = "trackedX", "trackedY" end
    elseif handle._cfgStatus then
        local spec = handle._statusSpec or CurrentStatusSpec()
        if spec then xKey, yKey = spec.x, spec.y end
    elseif handle._cfgSpell then
        local item = handle._cfgSpellItem
        local spec, aura = item and item.specKey, item and item.auraName
        if not item then
            local _
            _, spec, aura = Model.CurrentSpellInfo(scope)
        end
        local defaults = gf.SpellIndicators.SpecDefaults[spec]
        local entry = defaults and defaults[aura]
        if not entry or type(entry.placed) ~= "table" then return 0, 0 end
        source, xKey, yKey = entry.placed, "x", "y"
    elseif handle._cfgDispelSymbol then xKey, yKey = "dispelSymbolX", "dispelSymbolY"
    elseif handle._cfgPortrait then xKey, yKey = "portraitOffsetX", "portraitOffsetY"
    elseif handle._cfgPower then xKey, yKey = "detachedPowerBarOffsetX", "detachedPowerBarOffsetY"
    elseif handle._cfgText then
        xKey, yKey = TextOffsetKeys(handle._cfgTextKind or CurrentTextKind(), handle._cfgTextSlot)
    end
    if not xKey then return 0, 0 end
    if source then return tonumber(source[xKey]) or 0, tonumber(source[yKey]) or 0 end
    return tonumber(gf.GetProfileDefault(scope, xKey)) or 0, tonumber(gf.GetProfileDefault(scope, yKey)) or 0
end
--- The hint line is a message surface, nothing else. Selected element, offsets
--- and actions live in the selection bar, the full control list behind the ?
--- button, so the text no longer changes shape per selection.
--- The selected element is user intent, but `_selectedHandle` is a live frame
--- pointer on a box whose lifecycle is suspend/resume: one shared native box
--- serves every Group preview page, and Group sections open on *other* pages, so
--- opening an element's settings suspends the box mid-click. Storing the
--- selection only as that pointer therefore destroyed the intent on every
--- suspend, and the selection bar resumed reading "No element selected" - no
--- X/Y, no axis pulse. Unit frames never showed it because their sections open
--- on the page their preview already sits on, so nothing suspends.
---
--- Suspend hands the key over, resume takes it back. Both halves are exact
--- inverses and neither knows anything about navigation.
local function SuspendSelection(box)
    local handle = box._selectedHandle
    if handle and handle._key ~= nil then box._msufGFSuspendedSelectionKey = handle._key end
    box._selectedHandle = nil
end
local function ResumeSelection(box)
    if box._msufGFSuspendedSelectionKey == nil then return nil end
    if box._selectedHandle then
        -- Only a *different* element retires the key. Suspending stops the drag
        -- first, which refreshes while the selection it is about to hand over is
        -- still live, so retiring on any live selection would drop the key one
        -- step before the resume could ever run.
        if box._selectedHandle._key ~= box._msufGFSuspendedSelectionKey then
            box._msufGFSuspendedSelectionKey = nil
        end
        return box._selectedHandle
    end
    -- Mid-transition the box is already invisible while its handles still carry
    -- their own Shown flag. Resuming there would spend the key on the page that
    -- is being torn down.
    if box.IsVisible and not box:IsVisible() then return nil end
    local handle = box._handles and box._handles[box._msufGFSuspendedSelectionKey]
    if not handle or (handle._locked and handle._cfgTextKind ~= "name") then return nil end
    if handle.IsVisible and not handle:IsVisible() then return nil end
    box._msufGFSuspendedSelectionKey = nil
    -- A plain re-select: the menu-state side effects of a real click (aura lane,
    -- status entry, text tab) were written when it was clicked, and the keyboard
    -- focus belongs to whatever the resumed page opened.
    box._selectedHandle = handle
    return handle
end
local function PaintHandleSelectionVisual(handle, selected, guidesOn)
    local color = handle._color or HANDLE_FALLBACK_COLOR
    local isSelected = handle == selected or handle._msuf2Grouped == true
    local isHover = handle._hovering == true
    local isDrag = handle._dragging == true
    -- In the editor the handle itself opens settings. A second hit target
    -- outside its bounds would intercept clicks on adjacent icons.
    local showGear = guidesOn == true and isSelected
    if guidesOn == "active" then guidesOn = isSelected or isHover or isDrag end
    local visualState = (guidesOn and 1 or 0) + (isSelected and 2 or 0) + (isHover and 4 or 0)
        + (isDrag and 8 or 0) + (handle._locked and 16 or 0) + (handle._cfgText and 32 or 0)
    local r, g, b = color[1], color[2], color[3]
    if handle._msufGFSelectionVisualState == visualState
        and handle._msufGFSelectionVisualR == r
        and handle._msufGFSelectionVisualG == g
        and handle._msufGFSelectionVisualB == b then
        return
    end
    handle._msufGFSelectionVisualState = visualState
    handle._msufGFSelectionVisualR = r
    handle._msufGFSelectionVisualG = g
    handle._msufGFSelectionVisualB = b
    if handle._selectFill then handle._selectFill:SetColorTexture(r, g, b, guidesOn and (isDrag and 0.18 or (isHover and 0.14 or 0)) or 0) end
    local selectBorder = handle._selectBorder
    if selectBorder then
        local borderShown = guidesOn and (isSelected or isHover)
        if borderShown then
            PixelLayoutRegion(selectBorder, "SetBackdrop", GUIDE_BACKDROP)
            selectBorder:SetBackdropColor(0, 0, 0, 0)
        end
        selectBorder:SetShown(borderShown)
        selectBorder:SetBackdropBorderColor(r, g, b, isSelected and 0.70 or 0.72)
    end
    -- A text handle never shows its own box, only its select border.
    if not handle._cfgText then
        if guidesOn then PixelLayoutRegion(handle, "SetBackdrop", GUIDE_BACKDROP) end
        local borderAlpha = guidesOn and (isSelected and 0.70 or (isHover and 0.85 or (handle._locked and 0.55 or 0.95))) or 0
        handle:SetBackdropBorderColor(r, g, b, borderAlpha)
        handle:SetBackdropColor(r * 0.12, g * 0.12, b * 0.12, guidesOn and 0.42 or 0)
    end
    -- The gear's help tooltip comes with its record, which may still wait for a reader: register it first.
    if showGear then M.RuntimeControlCatalog.RunDeferredFor(handle) end
    if handle._msuf2SettingsGear then handle._msuf2SettingsGear:SetShown(showGear) end
end
-- A picker selection can change without painting another frame. Preserve the
-- engine's alpha for the chosen sample and restore the first when it leaves.
local function ShowStatusChoice(box, rows, index)
    if not rows then return end
    local handles = box._msufGFRenderState.statusHandles
    local choice = rows[index]
    local defaultRows = not index and rows
    local ReadAlpha = PreviewHelpers.ReadPreviewAlpha
    for i = 1, #rows do
        local row, handle = rows[i], handles[i]
        if row.slot then
            local winner = choice and choice.slot == row.slot and index or row.slot
            local visual = handle._msufEngineVisual
            if visual and row.alpha then
                local alpha = i == winner and row.alpha or 0
                local current = ReadAlpha(visual)
                if not current then defaultRows = nil
                elseif current ~= alpha then visual:SetAlpha(alpha) end
            end
        end
    end
    return defaultRows
end
-- only / other: the one or two handles whose selection or hover state changed
-- (avoids scanning all ~49 handles when guides visibility stayed unchanged).
local function RefreshHandleSelection(box, only, other)
    if not box then return end
    local selected = box._selectedHandle
    local guidesOn = not box._msuf2HideSelectionHighlight and
        (box._msuf2SmartEditor and "active" or box.layerVisibility and box.layerVisibility.guides == true)
    local partial = only or other
    if selected and selected.IsShown and not selected:IsShown() then
        -- A lane can temporarily contain no samples (Maximum = 0).
        -- Changing parts cancels this key just like leaving the list editor.
        if box._msuf2SmartEditor and selected._cfgGroup then
            SuspendSelection(box)
            M.PreviewSelectionBar.NamePart(box, HandleText(selected), true)
        end
        selected = nil
        box._selectedHandle, box._msuf2PickedDrag = nil, nil
        partial = nil
    end
    local resumed = ResumeSelection(box)
    if resumed then selected, partial = resumed, nil end
    if box._msuf2Group and not M.previewHandleDriver then PreviewHelpers.PreviewGroup(box) end
    if box._msuf2SmartEditor and (not partial or box._msufGFStatusChoice ~= selected) then
        box._msufGFStatusChoice = selected
        local sample = box._msufGFCellSample
        local rows = sample and sample.statusRegions
        local index = selected and selected._msufGFStatusIndex
        -- Only a selection change can reuse a fully applied default stack. A repaint rebinds the same rows.
        if not partial or index or box._msufGFDefaultStatusRows ~= rows then
            box._msufGFDefaultStatusRows = ShowStatusChoice(box, rows, index)
        end
        PreviewHelpers.SmartPreview.FocusSamples(box, selected)
    end
    if PreviewHelpers.RefreshSelectedLayerButtons then
        PreviewHelpers.RefreshSelectedLayerButtons(box, selected, "_layerButtons")
    end
    if partial and box._msufGFSelectionGuidesOn == guidesOn then
        if only then PaintHandleSelectionVisual(only, selected, guidesOn) end
        if other and other ~= only then PaintHandleSelectionVisual(other, selected, guidesOn) end
    else
        box._msufGFSelectionGuidesOn = guidesOn
        local handles = box._handleList or {}
        for i = 1, #handles do
            local handle = handles[i]
            if handle then PaintHandleSelectionVisual(handle, selected, guidesOn) end
        end
    end
    UpdateHint(box)
end
local function PaintHoverHandles(box, a, b)
    if not box then return end
    local selected = box._selectedHandle
    local guidesOn = not box._msuf2HideSelectionHighlight and
        (box._msuf2SmartEditor and "active" or box.layerVisibility and box.layerVisibility.guides == true)
    if box._msufGFSelectionGuidesOn ~= guidesOn then return RefreshHandleSelection(box) end
    if a then PaintHandleSelectionVisual(a, selected, guidesOn) end
    if b and b ~= a then PaintHandleSelectionVisual(b, selected, guidesOn) end
end
local Helpers = {
    PreviewRole = Model.PreviewRole,
    CurrentScope = CurrentScope, Conf = Conf, PreviewScopeLabel = PreviewScopeLabel,
    SetTextMoveTogether = GFTextFocus.SetTextMoveTogether or Fallbacks.Noop,
    CurrentTextKind = CurrentTextKind, TextOffsetKeys = TextOffsetKeys,
    NudgeStep = NudgeStep, StatusSpecs = StatusSpecs, TextLabel = TextLabel, PreviewFocusForPage = PreviewFocusForPage,
    MockPowerHeight = MockPowerHeight, TextMovesTogether = GFTextFocus.TextMovesTogether or Fallbacks.True,
    PlaceHandleAroundRegions = GFTextFocus.PlaceHandleAroundRegions or Fallbacks.False,
    NormalizeTextFocusKind = GFTextFocus.NormalizeTextFocusKind or Fallbacks.Identity,
    NormalizeTextFocusSlot = GFTextFocus.NormalizeTextFocusSlot or Fallbacks.Identity,
    ApplyTextFocus = GFTextFocus.ApplyTextFocus or Fallbacks.Noop,
}
local GroupSelection = {}
function GroupSelection.Theme()
    return T
end
function GroupSelection.HandleList(owner)
    return owner._handleList
end
-- The strip fixes the name's position, but its font size remains editable.
function GroupSelection.IsPlaced(handle)
    if handle._locked and handle._cfgTextKind ~= "name" then return false end
    return not (handle.IsShown and not handle:IsShown())
end
-- Keep positions relative to the chosen anchor. Resizing an icon or
-- changing the number of items in a lane must not change its X/Y.
local function UsesLayoutOffsets(handle)
    return handle and (handle._cfgGroup or handle._cfgText or handle._cfgStatus)
end
function GroupSelection.Read(owner, handle)
    if UsesLayoutOffsets(handle) then
        local _, rawX, rawY = HandleOffsets(handle)
        return Round(tonumber(rawX) or 0), Round(tonumber(rawY) or 0)
    end
    local selection = M.PreviewSelectionBar
    local x, y
    if selection and selection.ReadRenderedCoordinates then
        x, y = selection.ReadRenderedCoordinates(handle, owner and owner._mock,
            owner and (owner._mockScale or (owner._mock and owner._mock._previewScale)) or 1)
    end
    if x == nil or y == nil then
        local _, rawX, rawY = HandleOffsets(handle)
        x, y = rawX, rawY
    end
    return Round(tonumber(x) or 0), Round(tonumber(y) or 0)
end
-- Keep the same transactional nudge writer for both coordinate spaces.
function GroupSelection.Nudge(owner, handle, dx, dy, storeSymbol)
    -- Reset can clear a fractional saved offset even when the visible delta is zero.
    if dx == 0 and dy == 0 and not storeSymbol then return true end
    if not owner.NudgeHandleExact then return false end
    return owner:NudgeHandleExact(handle._key, dx, dy) == true
end
function GroupSelection.WriteStored(owner, handle, x, y)
    local _, curX, curY = HandleOffsets(handle)
    return GroupSelection.Nudge(owner, handle, (tonumber(x) or 0) - (tonumber(curX) or 0),
        (tonumber(y) or 0) - (tonumber(curY) or 0), handle._cfgDispelSymbol)
end
function GroupSelection.Write(owner, handle, x, y)
    if UsesLayoutOffsets(handle) then
        return GroupSelection.WriteStored(owner, handle, x, y)
    end
    local curX, curY = GroupSelection.Read(owner, handle)
    return GroupSelection.Nudge(owner, handle, (tonumber(x) or curX) - curX, (tonumber(y) or curY) - curY)
end
function GroupSelection.Reset(owner, handle)
    return GroupSelection.WriteStored(owner, handle, DefaultHandleOffsets(handle))
end
function GroupSelection.NudgeDelta(owner, dx, dy, handles)
    local handle = owner._selectedHandle
    -- A Shift group steps together, one history step; a single element keeps the checked exact write.
    if handle and PreviewHelpers.PreviewGroup(owner) then return handles.NudgeHandlePosition(handle, dx, dy, 1) end
    if not (handle and owner.NudgeHandleExact) then return false end
    return owner:NudgeHandleExact(handle._key, dx, dy) == true
end
-- Mirrors the fallbacks ReadHandlePositionExact already treats as
-- each handle type's default.
function GroupSelection.DefaultOffsets(_, handle)
    return DefaultHandleOffsets(handle)
end
function GroupSelection.OpenSettings(owner, handle)
    local open = M.GroupPreview and M.GroupPreview.OpenSection
    if not (handle._sectionKey and open) then return false end
    open(handle._sectionKey, owner, handle)
    return true
end
-- Selection bar edit field, its axis, Search path, label, route note and setting key: the shared X/Y
-- fields are pinned to the Party Portrait handle for Search.
GroupSelection.OffsetRows = {
    { "editX", "x", "selection.portrait_offset_x", "Party Portrait X Offset",
        "The shared Preview X field is pinned to the Party Portrait handle for this exact Search route.",
        "gf_party.portraitOffsetX" },
    { "editY", "y", "selection.portrait_offset_y", "Party Portrait Y Offset",
        "The shared Preview Y field is pinned to the Party Portrait handle for this exact Search route.",
        "gf_party.portraitOffsetY" },
}
local QUICK_NAME = { size = "nameFontSize", anchor = "nameAnchor", min = 6, max = 48,
    defaultSize = 12, defaultAnchor = "LEFT", label = "Font size", domain = "font", anchors = "ANCHORS" }
local QUICK_DISPEL = { size = "dispelSymbolSize", anchor = "dispelSymbolAnchor", min = 4, max = 48,
    defaultSize = 12, defaultAnchor = "TOPRIGHT", label = "Size", anchors = "STATUS_ICON_ANCHORS" }
local QUICK_SPELL = { size = "size", anchor = "anchor", min = 1, max = 48,
    defaultSize = 18, defaultAnchor = "TOPLEFT", label = "Size", anchors = "STATUS_ICON_ANCHORS" }
local QUICK_SPELL_BAR = { size = "size", anchor = "anchor", min = 1, max = 48,
    defaultSize = 18, defaultAnchor = "TOPLEFT", label = "Height", anchors = "STATUS_ICON_ANCHORS" }

local function QuickIdentity(_, handle)
    local spell = handle._cfgSpellItem
    return CurrentScope(), spell and spell.specKey, spell and spell.auraName
end

local function ReadQuick(handles, handle)
    local kind, gp = CurrentScope(), M.GroupPage
    local row
    if handle._cfgDispelSymbol then
        row = QUICK_DISPEL
    elseif handle._cfgTextKind == "name" and (kind == "raid" or kind == "mythicraid") then
        row = QUICK_NAME
    elseif handle._cfgSpellItem then
        local placed = handles.SpellPlacedForHandle(handle, false)
        local visual = placed and (placed.spellIndicatorSlot and placed.visual or placed.type)
        if not visual or visual == "none" or placed.hiddenVisual then return end
        row = visual == "bar" and QUICK_SPELL_BAR or QUICK_SPELL
        return row, tonumber(placed.size) or row.defaultSize, placed.anchor or row.defaultAnchor, gp[row.anchors]
    else
        return
    end
    return row, gp.Num(kind, row.size, row.defaultSize), gp.Val(kind, row.anchor, row.defaultAnchor), gp[row.anchors]
end

local function WriteQuick(handles, handle, row, key, value)
    if not handle._cfgSpellItem then
        local scope = CurrentScope()
        if row == QUICK_NAME and key == row.anchor and Conf(scope).nameBarEnabled == true then return false end
        return M.GroupPage.Set(scope, key, value, row.domain or "visual")
    end
    local kind, spec, aura = QuickIdentity(nil, handle)
    local historyKey = "group-preview-spell:" .. kind .. ":" .. tostring(spec) .. ":" .. tostring(aura) .. ":" .. key
    return M.RunWithHistory(Tr(row.label), historyKey, function()
        local placed = handles.SpellPlacedForHandle(handle, true)
        if not placed then return false end
        placed[key] = value
        handles.RefreshGroupPreviewAfterMove(handle)
        return true
    end)
end

function GroupSelection.Create(box, stage, handles, pageKey)
    local selectionAPI = M.PreviewSelectionBar
    selectionAPI.Create(box, {
        Tr = Tr,
        Theme = GroupSelection.Theme,
        ApplyBackdrop = ApplyGroupPreviewFlatBackdrop,
        Round = Round,
        OpenSettings = false,
        HandleList = GroupSelection.HandleList,
        HandleLabel = HandleText,
        IsPlaced = GroupSelection.IsPlaced,
        ReadStatusSize = function(_, handle)
            local spec = handle and handle._statusSpec
            if spec and spec.size then
                local scope, gp = CurrentScope(), M.GroupPage
                return gp.Num(scope, spec.size, spec.defaultSize), 6, spec.previewOnly and 24 or 40,
                    gp.Bool(scope, "enabled", false) and gp.Bool(scope, spec.enabled, false)
            end
        end,
        WriteStatusSize = function(_, handle, value)
            local spec = handle._statusSpec
            local scope, label = CurrentScope(), Tr("Size")
            M.CaptureHistory(label, "group:" .. scope .. ":gf_indicators:slider:" .. label, function()
                M.GroupPage.Set(scope, spec.size, value, spec.previewOnly and "font" or "visual")
            end, "gf_" .. scope .. "." .. spec.size)
        end,
        ReadOffsets = GroupSelection.Read,
        WriteOffsets = GroupSelection.Write,
        ResetOffsets = GroupSelection.Reset,
        NudgeDelta = function(owner, dx, dy) return GroupSelection.NudgeDelta(owner, dx, dy, handles) end,
        DefaultOffsets = GroupSelection.DefaultOffsets,
        SelectHandle = function(_, handle) return handles.SelectHandle(handle) end,
        Snap = true,
        QuickIdentity = QuickIdentity,
        ReadQuick = function(_, handle) return ReadQuick(handles, handle) end,
        WriteQuick = function(_, handle, row, key, value) return WriteQuick(handles, handle, row, key, value) end,
        UpdateHint = UpdateHint,
    })
    local registerControl = box._msuf2RegisterGroupPreviewControl or RegisterGroupPreviewControl
    local selectionBar = box._msuf2SelectionBar
    if not selectionBar then return end
    -- In the multi-scope editor X/Y follow the selected handle. Party portrait search keeps its native page IDs.
    if pageKey ~= "gf_editor" then
        -- Exact offset rows belong to the Group Frames pages; a preview inside
        -- another page (each Colors category) keeps its fields ephemeral.
        local offsetClass = tostring(pageKey or M.activeKey or ""):match("^gf_") and "setting" or "ephemeral"
        local rows = GroupSelection.OffsetRows
        for i = 1, #rows do
            local row = rows[i]
            local edit = selectionBar[row[1]]
            selectionAPI.BindExactOffsetSearchTarget(edit, box, "portrait")
            registerControl(edit, row[3], row[4], "textinput", offsetClass, {
                searchRouteDisposition = "dynamic",
                searchRouteDispositionReason = row[5],
                searchSettingKeys = { row[6] },
                command = selectionAPI.BuildExactOffsetCommand(box, "portrait", row[2], {
                    previewSurface = "group", previewScope = "party",
                }),
            })
        end
    end
    registerControl(selectionBar.resetButton, "selection.reset", "Reset selected preview element offset", "button", "ephemeral")
end

M.GroupPreviewSelection = {
    OpenGFSection = OpenGFSection,
    HandleText = HandleText,
    HandleOffsets = HandleOffsets,
    SuspendSelection = SuspendSelection,
    RefreshHandleSelection = RefreshHandleSelection,
    PaintHover = PaintHoverHandles,
    Helpers = Helpers,
    GroupSelection = GroupSelection,
}
