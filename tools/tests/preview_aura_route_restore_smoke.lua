-- preview_aura_route_restore_smoke.lua <root> <flavor> [selection]
local root, flavor = assert(arg[1]):gsub("\\", "/"):gsub("/$", ""), arg[2] or "Mainline"
local tests = arg[0]:gsub("\\", "/"):match("^(.*)/") or "."
local Open = assert(loadfile(tests .. "/menu_entry_view_world.lua"))()
local mw = Open(root, flavor, { page = "uf_player", clientScriptBindings = true })
local preview, handles, M = mw.core.UFPreview, mw.core.UFPreviewViewHandles, mw.M
local box = assert(preview.active)
local function RefreshAuras(view)
    -- Direct fixture writes bypass the unit apply that invalidates Classic's compiled aura lanes.
    if mw.core.Client.IsClassic then mw.core.MSUF_Auras3.InvalidateUnitRuntimeConfig("player") end
    mw.core.ApplyService.NoteWrite()
    preview.Refresh(view, "AURA_ROUTE_TEST")
end
if arg[3] == "selection" then
    local model = mw.core.MSUF_Auras3.MenuModel
    model.SetUnitEnabled("player", true)
    model.SetGroupShown("player", "buff", true)
    model.SetGroupShown("player", "debuff", true)
    RefreshAuras(box)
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
        RefreshAuras(preview.active)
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
    local function AssertFit()
        assert(view._msuf2PartZoom == nil and view._manualZoom == nil and not view._msuf2Overlay, "aura lane left Fit")
        assert(buffs:IsShown() and buffs._msufPlaced ~= false, "aura lane disappeared at Fit")
    end
    AssertFit()
    PerRow(8)
    local host = buffs._msufAuraDragVisual
    assert(host:GetWidth() >= 208 and host:GetWidth() <= 210, "missing full row")
    AssertFit()
    assert(buffs:GetWidth() < view.canvas:GetWidth())
    PerRow(4)
    M.EditorPreview.Focus(view, buffs)
    AssertFit()
    local zoom = mw.core.UFPreviewZoomPan
    zoom.SetZoom(view, 2)
    assert(zoom.SetPan(view, 12, 7))
    PerRow(8)
    assert(view._manualZoom == 2 and view._zoomPanX == 12 and view._zoomPanY == 7, "aura edit canceled a deliberate pan")
    zoom.SetZoom(view, nil)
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
