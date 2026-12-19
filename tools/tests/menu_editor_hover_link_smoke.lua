-- menu_editor_hover_link_smoke.lua <root> <client>
-- Owner 2026-12-18: hovering a part in an editor's list shows that part in the preview. A part row's hover gives the
-- part's preview element the look the pointer gives it (adapter.Hover); leaving takes it away; nothing is selected.
--  1 Player (unit preview handles) and Party, Raid, Mythic raid (group preview handles): a row's hover lights the element a
--    click on that row selects, painted with the pointer's hover look and shown also when the pointer comes from the
--    inspector; at most one lights at a time, leaving clears it and the hover leaves the selection as it was;
--  2 Swing timers (Forever): the list's hover draws the preview guide around the part's element and leaving takes it away.
local root, client = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local mw = World.Open(root, client, {
    beforeCore = function(world)
        World.InstallNativeUnitInputs(world)
        local env = world.env
        env.GetCurrentKeyBoardFocus = function() return nil end
        env.IsControlKeyDown = function() return false end
        env.IsShiftKeyDown = function() return false end
        env.GetCursorPosition = function() return 360, 240 end
    end,
    clientScriptBindings = true, nativeButtonLifecycle = true, tocMetadata = true,
})
local M = mw.M
local tip = mw.env.GameTooltip
tip.SetOwner, tip.AddLine = function() end, function() end
local checked = 0
local function Check(ok, message)
    assert(ok, client .. ": " .. message)
    checked = checked + 1
end
local function Editor(page, start)
    assert(M.Open("home"))
    mw:RunTimers()
    assert(M.Open(page))
    mw:RunTimers()
    local ui = assert(M.cache[start].editorUI, page .. " has no editor")
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 6000)
    ui:Layout()
    ui.listScroll:SetHeight(4000)
    ui:Layout()
    return ui
end
-- The painted part rows: the pinned first row and the pooled ones.
local function Rows(ui)
    local out = {}
    for _, row in ipairs({ ui.pinned or false, unpack(ui.listRows) }) do
        if row and row:IsShown() and row.hit and row.hit.part and not row.hit.heading then out[#out + 1] = row end
    end
    return out
end
local function Lit(handles)
    local n, which = 0, nil
    for _, handle in ipairs(handles) do
        if handle._hovering then n, which = n + 1, handle end
    end
    return n, which
end

local function RowFor(ui, key)
    for _, row in ipairs(Rows(ui)) do
        if row.hit.part.key == key and not row.hit.setting then return row end
    end
end
-- The pointer's look: the hover bit of the state the handle was last painted with.
local function Painted(handle)
    local state = handle._msuf2PaintedState or handle._msufGFSelectionVisualState
    return state ~= nil and state % 8 >= 4
end

-- 1 Unit and group handles. The oracle is a click on the same row: the element it selects is the one the hover must light.
local function CheckHandles(ui, box, handles, label)
    local keys = {}
    for _, row in ipairs(Rows(ui)) do keys[#keys + 1] = row.hit.part.key end
    local agreed = 0
    for _, key in ipairs(keys) do
        local row = RowFor(ui, key)
        if row then
            local selected = box._selectedHandle
            -- From the inspector the preview hides its highlight; entering the list shows it again.
            if ui.inspector then World.FireScript(ui.inspector, "OnEnter") end
            World.FireScript(row, "OnEnter")
            local n, handle = Lit(handles)
            Check(n <= 1, label .. ": " .. key .. " lit " .. n .. " elements")
            Check(n == 0 or Painted(handle) and not box._msuf2HideSelectionHighlight,
                label .. ": " .. key .. " lit its element without showing it")
            World.FireScript(row, "OnLeave")
            Check(Lit(handles) == 0, label .. ": leaving " .. key .. " left its element lit")
            Check(box._selectedHandle == selected, label .. ": hovering " .. key .. " changed the selection")
            World.FireScript(row, "OnClick")
            mw:RunTimers()
            local picked = box._selectedHandle
            if picked and picked ~= selected and picked:IsShown() then
                agreed = agreed + 1
                Check(handle == picked, ("%s: hovering %s lit %s, a click on it selects %s"):format(label, key,
                    tostring(handle and handle._key), tostring(picked._key)))
            end
        end
    end
    Check(agreed >= 3, label .. ": only " .. agreed .. " rows selected an element of their own")
    -- Sweeping hover between handles must repaint only the affected handles, never the full handle list.
    local shownHandles = {}
    for _, h in ipairs(handles) do
        if h:IsShown() and not h._locked then shownHandles[#shownHandles + 1] = h end
        if #shownHandles >= 3 then break end
    end
    if #shownHandles >= 2 and box._msuf2RefreshSelectionVisuals then
        local bystander = shownHandles[3]
        local bystanderState = bystander and (bystander._msuf2PaintedState or bystander._msufGFSelectionVisualState)
        local fullRefreshes = 0
        local origRefresh = box._msuf2RefreshSelectionVisuals
        box._msuf2RefreshSelectionVisuals = function(...)
            fullRefreshes = fullRefreshes + 1
            return origRefresh(...)
        end
        M.EditorPreview.HoverHandle(box, shownHandles[1])
        Check(shownHandles[1]._hovering == true and Painted(shownHandles[1]), label .. ": targeted hover did not paint handle 1")
        -- If an external mouse Leave clears _hovering on the same handle, hovering the row again must re-light it.
        shownHandles[1]._hovering = nil
        M.EditorPreview.HoverHandle(box, shownHandles[1])
        Check(shownHandles[1]._hovering == true and Painted(shownHandles[1]),
            label .. ": HoverHandle lost highlight after external _hovering clear")
        M.EditorPreview.HoverHandle(box, shownHandles[2])
        Check(not shownHandles[1]._hovering and shownHandles[2]._hovering == true and Painted(shownHandles[2]),
            label .. ": targeted hover sweep did not move highlight to handle 2")
        M.EditorPreview.HoverHandle(box, nil)
        box._msuf2RefreshSelectionVisuals = origRefresh
        Check(not shownHandles[2]._hovering and fullRefreshes == 0,
            label .. ": hover sweep ran " .. fullRefreshes .. " full selection visuals refreshes")
        if bystander then
            local afterState = bystander._msuf2PaintedState or bystander._msufGFSelectionVisualState
            Check(afterState == bystanderState, label .. ": targeted hover altered an unrelated handle's state")
        end
    end
end
local player = Editor("uf_player", "uf_editor")
CheckHandles(player, assert(player.unitBox), player.unitBox.handles, "Player")
local group = Editor("party", "gf_editor")
-- Mythic raid is a Mainline scope only.
for _, scope in ipairs({ "party", "raid", "mythicraid" }) do
    local opened = group:SetScope(scope)
    assert(opened or scope == "mythicraid", "no group scope " .. scope)
    if not opened then break end
    mw:RunTimers()
    group:Layout()
    for _ = 1, 3 do
        for _, header in ipairs(group.listHeaders) do
            if header:IsShown() and header.folded then World.FireScript(header, "OnClick") end
        end
    end
    CheckHandles(group, assert(group.groupBox), group.groupBox._handleList, scope)
end

-- 2 Swing timers (Forever only).
if mw.core.Client.IsForever and mw.core.SwingTimer then
    local swing = Editor("swingtimers", "swingtimers")
    local preview = assert(swing.preview)
    local targets = preview.samples[preview.selected].hitTargets
    local want = { Bar = targets.bar, ["Whole bar"] = targets.borders[1] }
    local seen = 0
    for _, row in ipairs(Rows(swing)) do
        local target = want[row.hit.part.key]
        if target then
            seen = seen + 1
            World.FireScript(row, "OnEnter")
            Check(preview.hoverTarget == target and preview.hoverSource == preview, "Swing: " .. row.hit.part.key .. " was not outlined")
            World.FireScript(row, "OnLeave")
            Check(preview.hoverTarget == nil and not preview.guide:IsShown(), "Swing: leaving " .. row.hit.part.key .. " kept the outline")
        end
    end
    Check(seen == 2, "Swing: the list has no Bar or Whole bar row")
end
print(("menu_editor_hover_link_smoke %s: ok (%d checks)"):format(client, checked))
