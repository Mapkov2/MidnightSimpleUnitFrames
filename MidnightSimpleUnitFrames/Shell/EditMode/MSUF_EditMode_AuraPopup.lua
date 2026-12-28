--- MSUF_EditMode_AuraPopup.lua - Menu2-style quick aura bounds popup.
--- Adjusts aura group offsets/sizes from edit mode while delegating saved config and live
--- refresh to Auras3/Menu2 helpers. It should not run aura scans itself.

local addonName, MSUF = ...
local MAX_ARENA_FRAMES = MSUF.Require("MSUF", "Shell/EditMode/MSUF_EditMode_AuraPopup.lua").Client.MaxArenaOpponents
local CALLER = "Shell/EditMode/MSUF_EditMode_AuraPopup.lua"
local EM2 = MSUF.Optional("MSUF_EM2")
if not EM2 then return end

local max, min, floor = math.max, math.min, math.floor
local Style = MSUF.Optional("MSUF_EM2_Menu2Style") or {}
local Quick = EM2.QuickPopup or Style.QuickPopup
if not Quick then return end

local GROUP_SPECS = {
    buff = {
        label = "Buffs",
        xKey = "buffGroupOffsetX",
        yKey = "buffGroupOffsetY",
        sizeKey = "buffGroupIconSize",
        spacingKey = "buffSpacing",
        anchorKey = "buffAnchor",
        defaultX = 0,
        defaultY = 36,
        defaultSize = 26,
    },
    debuff = {
        label = "Debuffs",
        xKey = "debuffGroupOffsetX",
        yKey = "debuffGroupOffsetY",
        sizeKey = "debuffGroupIconSize",
        spacingKey = "debuffSpacing",
        anchorKey = "debuffAnchor",
        defaultX = 0,
        defaultY = 6,
        defaultSize = 26,
    },
    custom1 = { label = "Custom 1", customIndex = 1, xKey = "x", yKey = "y", sizeKey = "size", spacingKey = "spacing", defaultX = 0, defaultY = 0,
        defaultSize = 24, defaultSpacing = 2, anchorKey = "anchor" },
    custom2 = { label = "Custom 2", customIndex = 2, xKey = "x", yKey = "y", sizeKey = "size", spacingKey = "spacing", defaultX = 0, defaultY = 0,
        defaultSize = 24, defaultSpacing = 2, anchorKey = "anchor" },
    custom3 = { label = "Custom 3", customIndex = 3, xKey = "x", yKey = "y", sizeKey = "size", spacingKey = "spacing", defaultX = 0, defaultY = 0,
        defaultSize = 24, defaultSpacing = 2, anchorKey = "anchor" },
    custom4 = { label = "Dots on target", customIndex = 4, xKey = "x", yKey = "y", sizeKey = "size", spacingKey = "spacing", defaultX = 0, defaultY = 0,
        defaultSize = 24, defaultSpacing = 2, anchorKey = "anchor" },
}

local pf
local Sync
local Util = EM2.Util or {}
local FramePositionValues = Util.FramePositionValues
local TranslateFramePosition = Util.TranslateFramePosition
local SyncMovers = (EM2.Util and EM2.Util.SyncMovers)
local UnitPageKey = Util.UnitPageKey
local NormalizeSimpleUnit = Util.NormalizeSimpleUnit

local function ButtonOpts(sync)
    return {
        peelSkin = true,
        sync = sync,
    }
end

local function IsBoss(unit)
    return type(unit) == "string" and unit:match("^boss%d+$")
end

local function IsArena(unit)
    return type(unit) == "string" and unit:match("^arena%d+$")
end

local function AuraScope(unit)
    if IsBoss(unit) then return "boss" end
    if IsArena(unit) then return "arena" end
    return unit
end

-- The translated frame name; numbered frames use the "Boss %s" / "Arena %s"
-- format keys, the same ones the aura Edit Mode preview header uses.
local function UnitLabel(unit)
    if unit == "player" then return Quick.Tr("Player") end
    if unit == "pet" then return Quick.Tr("Pet") end
    if unit == "target" then return Quick.Tr("Target") end
    if unit == "focus" then return Quick.Tr("Focus") end
    if IsBoss(unit) then return string.format(Quick.Tr("Boss %s"), unit:match("%d+") or "1") end
    if IsArena(unit) then return string.format(Quick.Tr("Arena %s"), unit:match("%d+") or "1") end
    return tostring(unit or "")
end

local function LaneLabel(unit, kind, spec, scope)
    spec = spec or GROUP_SPECS[kind]
    if unit == "player" and kind == "custom4" then return "Defensive Buffs" end
    local customIndex = spec and spec.customIndex
    if customIndex and customIndex < 4 then
        local db = MSUF_DB
        local auras = db and db.auras3
        local root = auras and auras.customContainers
        if not root then return spec.label end
        local perUnit = root.perUnit
        local record = type(perUnit) == "table" and perUnit[scope or AuraScope(unit)]
        if not record then return spec.label end
        local items = record.items
        local item = type(items) == "table" and items[customIndex]
        if item then
            local name = item.name
            if type(name) == "string" and name ~= "" then return name, name ~= spec.label end
        end
    end
    return spec and spec.label or tostring(kind or "")
end

local function ActiveGroup()
    local kind = MSUF.PublicGlobals.MSUF_EM2_ActiveAuraGroup
    if not GROUP_SPECS[kind] then kind = "buff" end
    return kind, GROUP_SPECS[kind]
end

--- Undo snapshot before an aura edit; resolved per call because the
--- external movement bridge hooks the global.
local function UndoBeforeAuraChange(unit)
    MSUF.Require("MSUF_EM_UndoBeforeChange", CALLER)("aura", unit)
end

local function AurasDB(create)
    local db = MSUF_DB
    if not db then return nil end
    if create then db.auras3 = db.auras3 or {} end
    return db.auras3
end

local function Shared(create)
    local a2 = AurasDB(create)
    if not a2 then return nil end
    if create then a2.shared = a2.shared or {} end
    return a2.shared or {}
end

local function UnitLayout(unit, create)
    local a2 = AurasDB(create)
    if not a2 then return nil end
    if create then
        a2.perUnit = a2.perUnit or {}
        a2.perUnit[unit] = a2.perUnit[unit] or {}
        local unitCfg = a2.perUnit[unit]
        unitCfg.layout = unitCfg.layout or {}
        return unitCfg.layout, unitCfg
    end
    local pu = a2.perUnit and a2.perUnit[unit]
    return (pu and pu.layout) or {}, pu
end

local function AffectedUnits(unit, shared, spec)
    local sharedCustomContainer = spec and spec.customIndex ~= nil
    if IsBoss(unit) and (not shared or shared.bossEditTogether ~= false or sharedCustomContainer) then
        return { "boss1", "boss2", "boss3", "boss4", "boss5" }
    elseif IsArena(unit) and (not shared or shared.arenaEditTogether ~= false or sharedCustomContainer) then
        local units = {}
        for i = 1, tonumber(MAX_ARENA_FRAMES) or 3 do units[i] = "arena" .. i end
        return units
    end
    return { unit }
end

--- Aura layout offsets remain anchor-local runtime values. The popup mirrors
--- the existing Edit Mode readout and translates explicit edits back into that
--- owner; it does not migrate or normalize anchors. Measure the lane body, not
--- the 18px editor chrome.
local function ActiveLaneFrame(unit, kind)
    local a3 = MSUF and MSUF.MSUF_Auras3
    local edit = a3 and a3.EditMode
    local groups = edit and edit.groups
    local group = groups and groups[unit] and groups[unit][kind]
    local parent = pf and pf.parent
    if not group and parent and parent._msufA3Unit == unit and parent._msufA3MoverKind == kind then
        group = parent
    end
    return group and (group.Body or group) or nil
end

--- Without a value of its own a unit's lane stands at the lane default, not at the old auras3.shared numbers.
local function ReadValue(layout, key, fallback)
    if layout and layout[key] ~= nil then return layout[key] end
    return fallback
end

local function RuntimeLayout(unit)
    local layout, unitCfg = UnitLayout(unit, false)
    if unitCfg and unitCfg.overrideLayout == true then return layout or {} end
    return {}
end

local function CustomPlaced(unit, spec, create, auras)
    if not (spec and spec.customIndex) then return nil end
    local item
    if create then
        local a3 = MSUF and MSUF.MSUF_Auras3
        local model = a3 and a3.MenuModel
        item = model and type(model.CustomContainer) == "function"
            and model.CustomContainer(unit, spec.customIndex, true) or nil
    else
        auras = auras or AurasDB(false)
        local scope = AuraScope(unit)
        local root = auras and auras.customContainers
        local record = root and type(root.perUnit) == "table" and root.perUnit[scope] or nil
        item = record and type(record.items) == "table" and record.items[spec.customIndex] or nil
    end
    if not item then return nil end
    if create and type(item.placed) ~= "table" then item.placed = {} end
    return type(item.placed) == "table" and item.placed or nil
end

local SPEC_DEFAULTS = {
    x = "defaultX",
    y = "defaultY",
    size = "defaultSize",
    spacing = "defaultSpacing",
}
local function ReadSpecValue(unit, spec, field)
    local fallback = spec and spec[SPEC_DEFAULTS[field]]
    if field == "spacing" and fallback == nil then fallback = 2 end
    local key = spec and spec[field .. "Key"]
    if spec and spec.customIndex then
        local placed = CustomPlaced(unit, spec, false)
        return placed and placed[key] ~= nil and placed[key] or fallback
    end
    local layout = RuntimeLayout(unit)
    if field == "spacing" then
        return ReadValue(layout, key, ReadValue(layout, "spacing", fallback))
    end
    return ReadValue(layout, key, fallback)
end

local function ReadVisiblePosition(unit, kind, currentX, currentY)
    local frame = ActiveLaneFrame(unit, kind)
    if frame then
        local x, y = FramePositionValues(frame)
        if x ~= nil and y ~= nil then return x, y end
    end
    return currentX, currentY
end

local function TranslateVisiblePosition(unit, kind, currentX, currentY, displayX, displayY, resizeX)
    local frame = ActiveLaneFrame(unit, kind)
    if frame then
        return TranslateFramePosition(frame, currentX, currentY, displayX, displayY, resizeX)
    end
    local x, y = tonumber(displayX) or currentX, tonumber(displayY) or currentY
    return x, y, x ~= currentX or y ~= currentY
end

local function ReapplyAuras(units)
    local a3 = MSUF and MSUF.MSUF_Auras3
    if a3 and type(a3.RequestScope) == "function" then
        for i = 1, #units do a3.RequestScope(units[i], "EM2_AURA_POPUP_APPLY") end
    elseif a3 and type(a3.RefreshUnit) == "function" then
        for i = 1, #units do a3.RefreshUnit(units[i]) end
    elseif a3 and type(a3.RefreshAll) == "function" then
        a3.RefreshAll()
    end
    if a3 and type(a3.RefreshEditPreview) == "function" then
        local stackedDone = {}
        for i = 1, #units do
            local unit = units[i]
            local scope = AuraScope(unit)
            if scope == "boss" or scope == "arena" then
                if not stackedDone[scope] then
                    a3.RefreshEditPreview(scope)
                    stackedDone[scope] = true
                end
            else
                a3.RefreshEditPreview(unit)
            end
        end
    end
    SyncMovers()
    -- The unit preview belongs to the load-on-demand menu.
    local refreshPreview = MSUF.Optional("MSUF_UFPreview_RequestRefresh")
    if refreshPreview then refreshPreview("EM2_AURA_POPUP_APPLY") end
end

local function ReadBox(box, fallback, low, high)
    local v = Quick.San(box and box:GetText(), fallback)
    if low then v = max(low, v) end
    if high then v = min(high, v) end
    return v
end

local function ReadBoxFloat(box, fallback, low, high)
    local value = tonumber(box and box:GetText()) or fallback or 0
    if value ~= value then value = fallback or 0 end
    if low then value = max(low, value) end
    if high then value = min(high, value) end
    return floor(value * 4 + 0.5) / 4
end
local function ApplyBossTogether()
    if Quick.BlockConfigCombatLocked() or not (pf and IsBoss(pf.unit)) then return end
    local sh = Shared(true)
    if not sh then return end
    UndoBeforeAuraChange(pf.unit)
    sh.bossEditTogether = pf.bossTogetherBtn and pf.bossTogetherBtn._checked == true or false
    if pf and pf:IsShown() then Sync() end
end

local function ApplyArenaTogether()
    if Quick.BlockConfigCombatLocked() or not (pf and IsArena(pf.unit)) then return end
    local sh = Shared(true)
    if not sh then return end
    UndoBeforeAuraChange(pf.unit)
    sh.arenaEditTogether = pf.arenaTogetherBtn and pf.arenaTogetherBtn._checked == true or false
    if pf and pf:IsShown() then Sync() end
end

local function ApplyCustom(unit, activeGroup, spec, shared)
    local units = AffectedUnits(unit, shared, spec)
    local currentX = ReadSpecValue(unit, spec, "x")
    local currentY = ReadSpecValue(unit, spec, "y")
    local currentSize = ReadSpecValue(unit, spec, "size")
    local currentSpacing = ReadSpecValue(unit, spec, "spacing")
    local visibleX, visibleY = ReadVisiblePosition(unit, activeGroup, currentX, currentY)
    local displayX = ReadBox(pf.xBox, visibleX ~= nil and visibleX or currentX)
    local displayY = ReadBox(pf.yBox, visibleY ~= nil and visibleY or currentY)
    local spacing = ReadBox(pf.spacingBox, currentSpacing, 0, 64)
    local size = Quick.IsBoxEdited(pf.sizeBox) and ReadBoxFloat(pf.sizeBox, currentSize, 8, 128) or currentSize
    local geometryChanged = currentSize ~= size or currentSpacing ~= spacing
    local x, y, positionChanged
    if not geometryChanged then
        x, y, positionChanged = TranslateVisiblePosition(unit, activeGroup,
            currentX, currentY, displayX, displayY)
    end
    if not geometryChanged and not positionChanged then
        if pf:IsShown() then Sync() end
        return
    end

    UndoBeforeAuraChange(unit)

    if geometryChanged then
        local resizeX
        if not Quick.IsBoxEdited(pf.xBox) then
            resizeX = Util.FrameResizeReferenceX(ActiveLaneFrame(unit, activeGroup))
        end
        for i = 1, #units do
            local placed = CustomPlaced(units[i], spec, true)
            if placed then
                placed[spec.spacingKey] = spacing
                placed[spec.sizeKey] = size
            end
        end
        ReapplyAuras(units)
        x, y, positionChanged = TranslateVisiblePosition(unit, activeGroup,
            currentX, currentY, displayX, displayY, resizeX)
    end

    if positionChanged then
        for i = 1, #units do
            local placed = CustomPlaced(units[i], spec, true)
            if placed then
                placed[spec.xKey] = x
                placed[spec.yKey] = y
            end
        end
    end

    if not geometryChanged or positionChanged then ReapplyAuras(units) end
    if pf and pf:IsShown() then Sync() end
end

local function Apply()
    if Quick.BlockConfigCombatLocked() or not (pf and pf.unit) then return end
    local activeGroup, spec = ActiveGroup()
    if spec.customIndex then
        ApplyCustom(pf.unit, activeGroup, spec, Shared(false) or {})
        return
    end
    local a2 = AurasDB(true)
    local sh = Shared(true)
    if not (a2 and sh) then return end

    local units = AffectedUnits(pf.unit, sh, spec)
    local sourceLayout = RuntimeLayout(pf.unit)
    local currentX = ReadValue(sourceLayout, spec.xKey, spec.defaultX)
    local currentY = ReadValue(sourceLayout, spec.yKey, spec.defaultY)
    local currentSize = ReadValue(sourceLayout, spec.sizeKey, spec.defaultSize)
    local currentSpacing = ReadValue(sourceLayout, spec.spacingKey, ReadValue(sourceLayout, "spacing", 2))
    local positionFrame = ActiveLaneFrame(pf.unit, activeGroup)
    local visibleX, visibleY = FramePositionValues(positionFrame)
    local displayX = ReadBox(pf.xBox, visibleX ~= nil and visibleX or currentX)
    local displayY = ReadBox(pf.yBox, visibleY ~= nil and visibleY or currentY)
    local spacing = ReadBox(pf.spacingBox, currentSpacing, 0, 64)
    local size = Quick.IsBoxEdited(pf.sizeBox) and ReadBoxFloat(pf.sizeBox, currentSize, 10, 80) or currentSize

    local before = {}
    local geometryChanged = false
    for i = 1, #units do
        local unitLayout = RuntimeLayout(units[i])
        local values = {
            x = ReadValue(unitLayout, spec.xKey, spec.defaultX),
            y = ReadValue(unitLayout, spec.yKey, spec.defaultY),
            size = ReadValue(unitLayout, spec.sizeKey, spec.defaultSize),
            spacing = ReadValue(unitLayout, spec.spacingKey, ReadValue(unitLayout, "spacing", 2)),
        }
        before[i] = values
        if values.size ~= size or values.spacing ~= spacing then geometryChanged = true end
    end

    local x, y = displayX, displayY
    if positionFrame and not geometryChanged then
        x, y = TranslateFramePosition(positionFrame, currentX, currentY, displayX, displayY)
    end
    -- A commit that changes nothing must not copy Shared Layout into the unit.
    if not geometryChanged and x == currentX and y == currentY then
        if pf:IsShown() then Sync() end
        return
    end
    UndoBeforeAuraChange(pf.unit)

    local function WriteLayout()
        for i = 1, #units do
            local layout, unitCfg = UnitLayout(units[i], true)
            if layout and unitCfg then
                unitCfg.overrideLayout = true
                -- The popup edits one lane at a time, so Spacing writes that
                -- lane's key; the shared `spacing` stays as the legacy fallback.
                layout[spec.spacingKey] = spacing
                layout[spec.sizeKey] = size
                layout.width = nil
                layout.height = nil
            end
        end
    end

    local function WritePosition(x, y)
        for i = 1, #units do
            local layout, unitCfg = UnitLayout(units[i], true)
            if layout and unitCfg then
                unitCfg.overrideLayout = true
                layout[spec.xKey] = x
                layout[spec.yKey] = y
            end
        end
    end

    -- A size/gap change can move a lane's visible reference edges. Materialize
    -- that geometry first, then translate the displayed position back into the
    -- lane's anchor-local offsets.
    local resizeX
    if geometryChanged then
        if not Quick.IsBoxEdited(pf.xBox) then resizeX = Util.FrameResizeReferenceX(positionFrame) end
        WriteLayout()
        ReapplyAuras(units)
        positionFrame = ActiveLaneFrame(pf.unit, activeGroup)
        if positionFrame then
            x, y = TranslateFramePosition(positionFrame, currentX, currentY, displayX, displayY, resizeX)
        end
    end
    WritePosition(x, y)

    local positionChanged = false
    for i = 1, #units do
        if before[i].x ~= x or before[i].y ~= y then
            positionChanged = true
            break
        end
    end
    if not geometryChanged then
        WriteLayout()
        ReapplyAuras(units)
    elseif positionChanged then
        ReapplyAuras(units)
    end
    if pf and pf:IsShown() then Sync() end
end

local function StepX(amount)
    if Quick.BlockConfigCombatLocked() or not (pf and pf.unit) then return false end
    local unit = pf.unit
    local group, spec = ActiveGroup()
    local shared = Shared(false) or {}
    local current = tonumber(ReadSpecValue(unit, spec, "x")) or spec.defaultX
    local nextX = Util.StepFrameOffsetX(ActiveLaneFrame(unit, group), current, amount)
    if nextX == current then return false end

    UndoBeforeAuraChange(unit)
    local units = AffectedUnits(unit, shared, spec)
    local moved = spec.customIndex and {}
    for i = 1, #units do
        local affected = units[i]
        local x = tonumber(ReadSpecValue(affected, spec, "x")) or spec.defaultX
        local value = affected == unit and nextX
            or Util.StepFrameOffsetX(ActiveLaneFrame(affected, group), x, amount)
        if spec.customIndex then
            local placed = CustomPlaced(affected, spec, true)
            if placed and not moved[placed] then
                placed[spec.xKey] = value
                moved[placed] = true
            end
        else
            local layout, config = UnitLayout(affected, true)
            if layout and config then
                config.overrideLayout = true
                layout[spec.xKey] = value
            end
        end
    end
    ReapplyAuras(units)
    if pf:IsShown() then Sync(true) end
    return true
end

--- Where a fresh profile has this row. Its X and Y count from the row's corner: a row on another corner, or one
--- the fresh profile does not place, takes the plain default of GROUP_SPECS.
local function DefaultPosition(factory, unit, spec, current)
    local config = factory.perUnit[unit]
    local place = config and config.layout
    if spec.customIndex then place = CustomPlaced(unit, spec, false, factory) end
    local x, y = place and place[spec.xKey], place and place[spec.yKey]
    if x and y and place[spec.anchorKey] == current[spec.anchorKey] then return x, y end
    return spec.defaultX, spec.defaultY
end

local function ResetPosition()
    if Quick.BlockConfigCombatLocked() or not (pf and pf.unit) then return end
    local _, activeSpec = ActiveGroup()
    local factory = MSUF.Defaults.Get(nil, "auras3")
    if activeSpec.customIndex then
        local shared = Shared(false) or {}
        local currentX = ReadSpecValue(pf.unit, activeSpec, "x")
        local currentY = ReadSpecValue(pf.unit, activeSpec, "y")
        local x, y = DefaultPosition(factory, pf.unit, activeSpec, CustomPlaced(pf.unit, activeSpec, false) or {})
        if currentX == x and currentY == y then return end
        UndoBeforeAuraChange(pf.unit)
        local units = AffectedUnits(pf.unit, shared, activeSpec)
        for i = 1, #units do
            local placed = CustomPlaced(units[i], activeSpec, true)
            if placed then
                placed[activeSpec.xKey] = x
                placed[activeSpec.yKey] = y
            end
        end
        ReapplyAuras(units)
        if pf and pf:IsShown() then Sync() end
        return
    end
    local a2 = AurasDB(true)
    if not a2 then return end
    UndoBeforeAuraChange(pf.unit)
    local sh = Shared(true)
    local units = AffectedUnits(pf.unit, sh, activeSpec)
    local _, spec = ActiveGroup()
    for i = 1, #units do
        local layout, unitCfg = UnitLayout(units[i], true)
        if layout and unitCfg then
            unitCfg.overrideLayout = true
            layout[spec.xKey], layout[spec.yKey] = DefaultPosition(factory, units[i], spec, layout)
        end
    end
    ReapplyAuras(units)
    if pf and pf:IsShown() then Sync() end
end

--- For a lane switch and Open settings: with together on, Apply also evens out siblings nobody edited.
local function CommitFields()
    Quick.ClearFocusedBoxes(pf.spacingBox, pf.xBox, pf.yBox, pf.sizeBox)
    if Quick.HasEditedBox(pf.spacingBox, pf.xBox, pf.yBox, pf.sizeBox) then Apply() end
end

local function MenuUnit(unit)
    return AuraScope(unit)
end

local function OpenUnitAuras()
    if not (pf and pf.unit) then return end
    CommitFields()
    local key = MenuUnit(pf.unit)
    local pageKey = UnitPageKey(key)
    local activeGroup, spec = ActiveGroup()
    if spec and spec.customIndex then
        local menu = MSUF and MSUF.MSUF2
        if menu then
            menu.unitAuraTabSelection = menu.unitAuraTabSelection or {}
            menu.unitAuraTabSelection[key] = activeGroup
        end
    end
    if EM2.Focus and EM2.Focus.SetSelection then
        EM2.Focus.SetSelection(key, "auras", activeGroup, { source = "aura-popup", menu = false })
    end
    if Util.SetMenuFocusRequest then Util.SetMenuFocusRequest({
        key = key,
        component = "auras",
        slot = activeGroup,
        pageKey = pageKey,
        sectionId = "auras3",
        source = "aura-popup",
    }) end
    Quick.OpenPage(pageKey, pf)
end

local function OpenGeneralAuras()
    if not (pf and pf.unit) then return end
    CommitFields()
    Quick.OpenPage("auras3_styling", pf)
end

local function WirePopupFocus(btn)
    return Util.WirePopupFocus and Util.WirePopupFocus(btn, function() return pf and pf.unit and MenuUnit(pf.unit) end, "auras", "aura-popup") or btn
end

local function SetLabel(fs, text)
    if fs and fs.SetText then fs:SetText(Quick.Tr(text)) end
end

local function SelectPopupLane(unit, kind)
    EM2.State.SelectAuraGroup(unit, kind)
    local key, component, slot = EM2.Focus.GetSelection()
    local scope = MenuUnit(unit)
    if key ~= scope or component ~= "auras" or slot ~= kind then
        EM2.Focus.SetSelection(scope, "auras", kind, { source = "aura-popup", menu = false })
    end
end

local function SetActiveGroup(kind)
    if not GROUP_SPECS[kind] then return end
    local current = MSUF.PublicGlobals.MSUF_EM2_ActiveAuraGroup
    if current ~= kind and pf and pf.unit and pf.xBox then CommitFields() end
    SelectPopupLane(pf.unit, kind)
    Sync()
end

function Sync(committedX)
    if not (pf and pf.unit) then return end
    local sh = Shared(false) or {}
    local layout = RuntimeLayout(pf.unit)
    local activeGroup, spec = ActiveGroup()
    if pf._titleFS then
        -- Whole-sentence keys: the frame's auras, or the frame and its named
        -- custom lane.
        pf._titleFS:SetText(spec.customIndex
            and string.format(Quick.Tr("%s: %s"), UnitLabel(pf.unit), Quick.Tr(LaneLabel(pf.unit, activeGroup, spec)))
            or string.format(Quick.Tr("%s Auras"), UnitLabel(pf.unit)))
    end
    Quick.SetButtonText(pf.unitAurasBtn, Quick.Tr("Open %s settings"):format(UnitLabel(pf.unit)))
    SetLabel(pf.xBoxLabel, "X")
    SetLabel(pf.yBoxLabel, "Y")
    SetLabel(pf.sizeBoxLabel, "Size")
    SetLabel(pf.spacingBoxLabel, "Spacing")
    if pf.buffLaneBtn and pf.buffLaneBtn.SetCheckedVisual then pf.buffLaneBtn:SetCheckedVisual(activeGroup == "buff") end
    if pf.debuffLaneBtn and pf.debuffLaneBtn.SetCheckedVisual then pf.debuffLaneBtn:SetCheckedVisual(activeGroup == "debuff") end
    if spec.customIndex then
        local currentX = ReadSpecValue(pf.unit, spec, "x")
        local currentY = ReadSpecValue(pf.unit, spec, "y")
        local x, y = ReadVisiblePosition(pf.unit, activeGroup, currentX, currentY)
        Quick.SetBoxText(pf.spacingBox, ReadSpecValue(pf.unit, spec, "spacing"))
        Quick.SetBoxText(pf.xBox, x ~= nil and x or currentX, committedX)
        Quick.SetBoxText(pf.yBox, y ~= nil and y or currentY)
        Quick.SetBoxText(pf.sizeBox, ReadSpecValue(pf.unit, spec, "size"))
    else
        Quick.SetBoxText(pf.spacingBox,
            ReadValue(layout, spec.spacingKey, ReadValue(layout, "spacing", 2)))
        local x, y = FramePositionValues(ActiveLaneFrame(pf.unit, activeGroup))
        Quick.SetBoxText(pf.xBox, x ~= nil and x or ReadValue(layout, spec.xKey, spec.defaultX), committedX)
        Quick.SetBoxText(pf.yBox, y ~= nil and y or ReadValue(layout, spec.yKey, spec.defaultY))
        Quick.SetBoxText(pf.sizeBox, ReadValue(layout, spec.sizeKey, spec.defaultSize))
    end
    if pf.bossTogetherBtn and pf.bossTogetherBtn.SetCheckedVisual
        and pf.arenaTogetherBtn and pf.arenaTogetherBtn.SetCheckedVisual then
        local isBoss = IsBoss(pf.unit)
        local isArena = IsArena(pf.unit)
        local isStacked = isBoss or isArena
        pf.bossTogetherBtn:SetShown(isBoss)
        pf.arenaTogetherBtn:SetShown(isArena)
        if isBoss then
            pf.bossTogetherBtn:ClearAllPoints()
            pf.bossTogetherBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", 160, -242)
        end
        if isArena then
            pf.arenaTogetherBtn:ClearAllPoints()
            pf.arenaTogetherBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", 160, -242)
        end
        pf.bossTogetherBtn:SetCheckedVisual(sh.bossEditTogether ~= false)
        pf.arenaTogetherBtn:SetCheckedVisual(sh.arenaEditTogether ~= false)
        pf:SetHeight(isStacked and 390 or 350)
        local actionsY = isStacked and -282 or -244
        if pf.unitAurasBtn then
            pf.unitAurasBtn:ClearAllPoints()
            pf.unitAurasBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", 20, actionsY)
        end
        if pf.generalAurasBtn then
            pf.generalAurasBtn:ClearAllPoints()
            pf.generalAurasBtn:SetPoint("TOPLEFT", pf, "TOPLEFT", 366, actionsY)
        end
    end
end

local function Build()
    if pf then return pf end

    pf = Quick.CreateShell("MSUF_EM2_AuraPopup", {
        width = 560,
        height = 350,
        title = "Auras",
        liveStatus = true,
        hoverSource = "aura-popup",
    })
    pf.buffLaneBtn = WirePopupFocus(Quick.ToggleAt(pf, "Buffs", 20, -58, 250, 32, function() SetActiveGroup("buff") end,
        ButtonOpts(function() if pf and pf:IsShown() then Sync() end end)))
    pf.debuffLaneBtn = WirePopupFocus(Quick.ToggleAt(pf, "Debuffs", 290, -58, 250, 32, function() SetActiveGroup("debuff") end,
        ButtonOpts(function() if pf and pf:IsShown() then Sync() end end)))
    Quick.ValueCard(pf, pf, 20, -102, 250, "Position", {
        { label = "X", key = "xBox", onChanged = Apply, onStep = StepX },
        { label = "Y", key = "yBox", onChanged = Apply },
    }, { height = 132, boxWidth = 64, peelSkin = true })
    Quick.ValueCard(pf, pf, 290, -102, 250, "Aura layout", {
        { label = "Size", key = "sizeBox", onChanged = Apply },
        { label = "Spacing", key = "spacingBox", onChanged = Apply },
    }, { height = 132, boxWidth = 64, peelSkin = true })
    pf.bossTogetherBtn = Quick.ToggleAt(pf, "Edit Boss 1-5 together", 160, -242, 240, 28, ApplyBossTogether,
        ButtonOpts(function() if pf and pf:IsShown() then Sync() end end))
    local arenaTogetherLabel = (tonumber(MAX_ARENA_FRAMES) or 3) > 3 and "Edit Arena 1-5 together" or "Edit Arena 1-3 together"
    pf.arenaTogetherBtn = Quick.ToggleAt(pf, arenaTogetherLabel, 160, -242, 240, 28, ApplyArenaTogether,
        ButtonOpts(function() if pf and pf:IsShown() then Sync() end end))
    pf.unitAurasBtn = WirePopupFocus(Quick.ButtonAt(pf, "Open settings", 20, -244, 334, 34, OpenUnitAuras, {
        variant = "primary", hoverWash = true,
    }))
    pf.generalAurasBtn = WirePopupFocus(Quick.ButtonAt(pf, "Open Aura Style settings", 366, -244, 174, 34, OpenGeneralAuras, ButtonOpts()))
    if Quick.AddFooterControls then
        Quick.AddFooterControls(pf, { anchor = "BOTTOM", bottomGap = 12, onResetPosition = ResetPosition })
    end
    if EM2.AttachPopupScaleGrip then EM2.AttachPopupScaleGrip(pf, function(frame) return frame.parent end) end
    return pf
end

local AuraPopup = { LaneLabel = LaneLabel }
EM2.AuraPopup = AuraPopup

function AuraPopup.RefreshHistory()
    if pf and pf:IsShown() and pf._refreshUndoRedo then pf._refreshUndoRedo() end
end

function AuraPopup.Open(unit, parent)
    if Quick.BlockConfigCombatLocked() then return false end
    unit = NormalizeSimpleUnit(unit, true)
    if not unit then return false end
    Build()
    pf.unit, pf.parent = unit, parent
    local kind = parent and parent._msufA3MoverKind
    SelectPopupLane(unit, GROUP_SPECS[kind] and kind or ActiveGroup())
    Sync()
    pf:Show()
    if Style.FadeIn then Style.FadeIn(pf, 0.12, 0.86, 1) end
    return true
end

function AuraPopup.Close()
    if pf then pf:Hide() end
end

function AuraPopup.IsOpen()
    return pf and pf:IsShown() or false
end

--- repaint: other settings became active. The aura previews follow over the next frames, but X and Y are read from them.
function AuraPopup.Sync(repaint)
    if not (pf and pf:IsShown()) then return end
    if repaint then MSUF.MSUF_Auras3.RefreshEditPreview(pf.unit) end
    Sync()
end
