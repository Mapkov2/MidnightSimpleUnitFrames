-- preview_aura_route_restore_smoke.lua <root> <flavor> [selection]
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local tests = arg[0]:gsub("\\", "/"):match("^(.*)/") or "."
local Open = assert(loadfile(tests .. "/menu_entry_view_world.lua"))()
local mw = Open(root, flavor, { page = "uf_player", clientScriptBindings = true })
local preview, handles, M = mw.core.UFPreview, mw.core.UFPreviewViewHandles, mw.M
local box = assert(preview.active)
if arg[3] == "selection" then
    local model = mw.core.MSUF_Auras3.MenuModel
    model.SetUnitEnabled("player", true)
    model.SetGroupShown("player", "buff", true)
    model.SetGroupShown("player", "debuff", true)
    -- The model wrote the saved settings directly: announce it to the preview, as a menu control does through the history.
    mw.core.ApplyService.NoteWrite()
    preview.Refresh(box, "AURA_ROUTE_TEST")
end
-- A handle click selects its aura lane as a part of the open unit editor; no lane state or restore request is left behind.
local function Editor() return assert(M.cache[M.activeKey].editorUI, "the unit editor is not open") end
assert(M.activeKey == "uf_editor" and Editor().inspectedKey ~= "Buffs")
assert(handles.OpenPreviewHandleSettings(assert(box.handleAuraBuffs), "click"))
mw:RunTimers()
assert(Editor().inspectedKey == "Buffs", "aura handle did not select its lane part")
assert(preview._restoreHandleKey == nil, "same-view route left a stale handle restore request")
M.HideSlashMenuAndMinibar(mw.win)
assert(mw:OpenNativePage("uf_player") ~= false)
mw:RunTimers()
assert(preview._restoreHandleKey == nil, "reopen retained a stale handle restore request")
if arg[3] == "selection" then
    -- Opening a compact lane and growing it to a full row must keep its last icon in the canvas.
    local lane = mw.env.MSUF_DB.auras3.perUnit.player
    local function PerRow(n)
        lane.layoutShared.buffPerRow = n
        mw.core.ApplyService.NoteWrite()
        preview.Refresh(preview.active, "AURA_ROUTE_TEST")
        mw:RunTimers()
    end
    lane.layoutShared.maxBuffs = 8
    lane.layout.buffGroupIconSize, lane.layout.buffSpacing, lane.layout.buffAnchor = 25.25, 1, "TOPLEFT"
    local view = preview.active
    view.canvas:SetSize(710, 850)
    PerRow(4)
    local buffs = view.handleAuraBuffs
    M.EditorPreview.Fit(view)
    M.EditorPreview.Focus(view, buffs)
    assert(view._msuf2PartZoom, "missing automatic aura zoom")
    PerRow(8)
    local host = buffs._msufAuraDragVisual
    assert(host:GetWidth() >= 208 and host:GetWidth() <= 210, "missing full row")
    assert(not view._msuf2PartZoom, "expanded buff row still clipped in the close-up")
    assert(buffs:GetWidth() < view.canvas:GetWidth())
    PerRow(4)
    M.EditorPreview.Focus(view, buffs)
    assert(view._msuf2PartZoom)
    M.EditorPreview.Materialize(view)
    local manual = view._manualZoom
    PerRow(8)
    assert(manual and view._manualZoom == manual, "aura edit canceled a deliberate pan")
    M.EditorPreview.Fit(view)
    local lanes = { handleAuraDebuffs = "Debuffs", handleAuraBuffs = "Buffs" }
    for _, field in ipairs({ "handleAuraDebuffs", "handleAuraBuffs", "handleAuraDebuffs", "handleAuraBuffs" }) do
        local handle = assert(preview.active[field])
        assert(handle:IsShown() and handle._msufPlaced ~= false, "test requires a placed aura handle")
        -- A click selects the handle on mouse down and opens its settings on release.
        assert(M.PreviewSelectionBar.SelectHandle(preview.active, handle), "aura handle was not selectable")
        assert(handles.OpenPreviewHandleSettings(handle, "click"))
        mw:RunTimers()
        assert(Editor().inspectedKey == lanes[field], "changed view did not open its aura lane part")
        assert(preview.active._selectedHandle == preview.active[field], "changed view lost its selected aura handle")
        assert(preview._restoreHandleKey == nil, "changed view left its restore request pending")
    end
end
print("preview_aura_route_restore_smoke " .. flavor .. ": same-view queue clear" ..
    (arg[3] == "selection" and "; cached view selection restored" or ""))
