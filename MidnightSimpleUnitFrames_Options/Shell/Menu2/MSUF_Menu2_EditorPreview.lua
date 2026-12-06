local _, MSUF = ...
local M = MSUF.MSUF2
local Routes = M.EditorPreviewRoutes
local EditorPreview = {}
M.EditorPreview = EditorPreview

local owner, scope, onSelect
local groupTextPart = { hp = "Health text", power = "Power text" }
local function UnitScope(key)
    if not key then return end
    return key:match("^(boss)%d+$") or key:match("^(arena)%d+$") or key
end

local function Rule(routes, section, key)
    local default
    for _, route in ipairs(routes or {}) do
        if route[1] == section then
            if route[2] == key then return route[3] end
            if route[2] == "" then default = route[3] end
        end
    end
    return default
end

function EditorPreview.Attach(box, tab, selectPart)
    assert(not box or type(selectPart) == "function", "editor preview requires a selection callback")
    owner, scope, onSelect = box, tab, selectPart
end

function EditorPreview.Detach(box)
    if owner == box then EditorPreview.Attach(nil) end
end

function EditorPreview.PartForHandle(handle)
    if not handle then return end
    local preview = MSUF.UFPreview
    if handle._fields then
        local box = handle._preview or preview.active
        local tab = box == owner and scope or UnitScope(box and box.key)
        local section = preview.ResolveUnitHandleSection(handle, box and box.key)
        local part = Rule(Routes.unit[tab], section, handle._key)
        if M.UnitEditorSections then part = M.UnitEditorSections.HandlePart(tab, part, section, handle._key) end
        if part then return tab, part end
    elseif handle._sectionKey then
        local tab = M.GroupPreviewModel.CurrentScope()
        local part = groupTextPart[handle._cfgTextKind] or Rule(Routes.group[tab], handle._sectionKey, handle._key)
        if part then return tab, part end
    end
end

function EditorPreview.Open(box, handle, source)
    if not (owner and owner == box and onSelect) then return false end
    local tab, part = EditorPreview.PartForHandle(handle)
    return part ~= nil and onSelect(tab, part, handle, source) ~= false
end

-- Keep the preview's current drag selection while the inspector shows its text size.
function EditorPreview.InspectPart(ui, part, handle, source)
    local kind, slot
    if handle._cfgTextKind then
        kind, slot = handle._cfgTextKind, handle._cfgTextSlot
    elseif handle._fields then
        kind, slot = MSUF.UFPreviewViewHandles.PreviewTextKindSlotForKey(handle._key)
    end
    if kind == "hp" or kind == "power" then
        if not slot and source == "click" and handle._slotRegions then
            slot = M.PreviewHelpers.TextSlotAtCursor(handle._slotRegions)
        end
        local section = ui.partByKey[part]
        if slot and section then
            for _, row in ipairs(section.settings) do
                if row.textSlot == slot and row.control:match("%.slot%.size$") then
                    ui.inspectorPanel:SetVerticalScroll(0)
                    return ui:SelectPart(part, false, row, "basics")
                end
            end
        end
    end
    return ui:SelectPart(part, false)
end

local function FindHandle(box, group, key)
    if group then return box._handles[key] end
    return MSUF.UFPreviewSelection.FindHandle(box, key)
end

local function Matches(tab, part, handle)
    if not handle or handle._msufPlaced == false or handle:IsShown() == false then return false end
    local handleTab, handlePart = EditorPreview.PartForHandle(handle)
    return tab == handleTab and part == handlePart
end

function EditorPreview.SelectPart(tab, part, setting)
    if M.IsConfigCombatLocked() then return nil end
    local box = owner or MSUF.UFPreview.active
    if not box or not box:IsShown() or not box:IsVisible() then return nil end
    local group = box._handles ~= nil
    local routes = (group and Routes.group or Routes.unit)[tab]
    if not routes then return nil end
    if setting and setting.textSlot then
        local kind = setting.control:match("%.text%.(%a+)%.slot%.")
        if groupTextPart[kind] then
            local key = kind .. (group and "Text" or "") .. setting.textSlot:gsub("^%l", string.upper)
            local exact = FindHandle(box, group, key)
            if Matches(tab, part, exact) then
                M.PreviewSelectionBar.SelectHandle(box, exact)
                return exact
            end
        end
    end
    if Matches(tab, part, box._selectedHandle) then return box._selectedHandle end
    for _, route in ipairs(routes) do
        if route[3] == part and route[4] ~= "" then
            local handle = FindHandle(box, group, route[4])
            if Matches(tab, part, handle) and M.PreviewSelectionBar.SelectHandle(box, handle) then return handle end
        end
    end
    for _, handle in ipairs((group and box._handleList or box.handles) or {}) do
        if Matches(tab, part, handle) and M.PreviewSelectionBar.SelectHandle(box, handle) then return handle end
    end
end
