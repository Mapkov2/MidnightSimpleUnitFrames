-- Unit and group canvas gestures through the shared zoom driver and both adapters.
local root = assert(arg[1]) .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/"
local M = { PreviewHelpers = { _Shared = {} }, GroupPreviewSpecs = {} }
local ns = { MSUF2 = M, Require = function() return function(v) return v end end }
local x, y = 60, 100
local env = setmetatable({
    UIParent = { GetEffectiveScale = function() return 1 end },
    GetCursorPosition = function() return x, y end,
}, { __index = _G })
for _, file in ipairs({ "MSUF_Menu2_Preview_ZoomPan", "Preview/MSUF_Menu2_UnitPreview_ZoomPan",
    "Preview/MSUF_Menu2_GroupPreview_ZoomPan", "MSUF_Menu2_Preview_Input" }) do
    setfenv(assert(loadfile(root .. file .. ".lua")), env)("Options", ns)
end

local function Surface(scale)
    return {
        SetScript = function(self, key, fn) self[key] = fn end,
        GetEffectiveScale = function() return scale end,
        IsVisible = function(self) return not self.hidden end,
    }
end
for _, api in ipairs({ ns.UFPreviewZoomPan, M.GroupPreviewZoomPan }) do
    local surface, box = Surface(1), { _mockScale = 0.25 }
    api.SetZoom(box, "fit")
    box._msuf2Group = { members = {} }
    assert(api.Start(surface, box, "LeftButton", true))
    surface:OnUpdate()
    api.Stop(surface)
    assert(box._manualZoom == nil and box._msuf2KeepFit, "a stationary click replaced Fit with manual zoom")
    assert(not box._msuf2Group and not surface.OnUpdate, "plain click did not release selection or driver")
    box._zoomPanX, box._zoomPanY, box._mockScale = nil, nil, 0.85
    assert(api.Start(surface, box, "RightButton"))
    surface:OnUpdate()
    assert(box._manualZoom == nil, "missing offsets counted as movement")
    x = x + 20
    surface:OnUpdate()
    api.Stop(surface)
    assert(box._manualZoom == 0.85 and box._zoomPanX == 20, "real pan did not lock the current scale")
end
print("preview_zoom_pan_smoke: Fit and manual lock PASS")

-- Pet's fitted body is centred away from the canvas origin by the measured
-- footprint. Panning its empty canvas must retain that non-zero base position
-- when the next preview repaint reapplies the stored pan.
do
    local api = ns.UFPreviewZoomPan
    local surface, box = Surface(1), { _mockScale = 0.25 }
    local mock = {}
    function mock:GetPoint() return unpack(self.point) end
    function mock:ClearAllPoints() self.point = nil end
    function mock:SetPoint(...) self.point = { ... } end
    box.canvas, box.mock = surface, mock
    mock:SetPoint("CENTER", surface, "CENTER", 0, 0)
    local preview = { Refresh = function(current)
        -- Manual zoom stops measuring the fitted footprint, so its body base
        -- offset becomes zero on the real next layout pass.
        current._mockBaseOffsetX, current._mockBaseOffsetY = 0, 0
        assert(api.ApplyPan(current), "the refresh did not reapply the Pet canvas pan")
    end }
    api.Configure({ Preview = preview })
    api.SetZoom(box, "fit")
    assert(box._msuf2KeepFit and box._zoomPanX == 0 and box._zoomPanY == 0, "Pet setup did not enter Fit")
    local fittedBaseX, fittedBaseY = 37, -19
    box._mockBaseOffsetX, box._mockBaseOffsetY = fittedBaseX, fittedBaseY
    mock:SetPoint("CENTER", surface, "CENTER", fittedBaseX, fittedBaseY)
    assert(api.Start(surface, box, "LeftButton", true))
    x, y = x + 23, y - 11
    surface:OnUpdate()
    api.Stop(surface)
    local _, _, _, panX, panY = mock:GetPoint()
    assert(box._mockBaseOffsetX == 0 and box._mockBaseOffsetY == 0
        and box._zoomPanX == fittedBaseX + 23 and box._zoomPanY == fittedBaseY - 11
        and panX == fittedBaseX + 23 and panY == fittedBaseY - 11,
        ("Pet Fit pan lost the non-zero measured base offset: base=%s/%s pan=%s/%s point=%s/%s"):format(
            tostring(box._mockBaseOffsetX), tostring(box._mockBaseOffsetY), tostring(box._zoomPanX), tostring(box._zoomPanY),
            tostring(panX), tostring(panY)))
    local expectedX, expectedY = panX, panY
    preview.Refresh(box)
    local _, _, _, refreshedX, refreshedY = mock:GetPoint()
    assert(refreshedX == expectedX and refreshedY == expectedY,
        "Pet canvas jumped on the next refresh after a Fit pan")
end
print("preview_zoom_pan_smoke: fitted Pet empty-canvas pan survives refresh PASS")

for _, group in ipairs({ false, true }) do
    local api = group and M.GroupPreviewZoomPan or ns.UFPreviewZoomPan
    for _, scale in ipairs({ 1, 0.864, 0.432, 1.296 }) do
        local surface, mock = Surface(scale), {}
        function mock:GetPoint() return unpack(self.point) end
        function mock:ClearAllPoints() self.point = nil end
        function mock:SetPoint(...) self.point = { ... } end
        local point = group and "TOPLEFT" or "CENTER"
        mock:SetPoint(point, surface, point, 0, 0)
        local box = { _manualZoom = 1 }
        box[group and "_stage" or "canvas"], box[group and "_mock" or "mock"] = surface, mock
        assert(api.Start(surface, box, "LeftButton", true))
        x, y = x + 100, y - 50
        surface:OnUpdate()
        api.Stop(surface)
        local _, parent, _, dx, dy = mock:GetPoint()
        assert(parent == surface and math.abs(dx * scale - 100) <= scale / 2 and math.abs(dy * scale + 50) <= scale / 2,
            point .. " pan moved " .. dx * scale .. " physical pixels instead of 100")
    end
end
print("preview_zoom_pan_smoke: scaled unit and group pan PASS")

-- A pan can finish between two ticks, including the driver's button-up fallback.
for _, api in ipairs({ ns.UFPreviewZoomPan, M.GroupPreviewZoomPan }) do
    for _, finish in ipairs({ "release", "implicit", "tick", "hidden", "cancel" }) do
        local surface, box, moves, held = Surface(0.8), { _manualZoom = 1.25 }, 0, true
        env.IsMouseButtonDown = function() return held end
        box.OnPreviewCanvasMoved = function() moves = moves + 1 end
        assert(api.Start(surface, box, "LeftButton", true))
        x, y = x + 16, y - 8
        surface:OnUpdate()
        assert(box._zoomPanX == 20 and box._zoomPanY == -10)
        x, y = x + 16, y - 8
        if finish == "tick" then surface:OnUpdate() end
        held = false
        surface.hidden = finish == "hidden"
        if finish == "implicit" then surface:OnUpdate()
        elseif finish == "cancel" then api.Stop(surface)
        else api.Stop(surface, "LeftButton") end
        local dx = (finish == "hidden" or finish == "cancel") and 20 or 40
        assert(box._zoomPanX == dx and box._zoomPanY == -dx / 2 and box._manualZoom == 1.25,
            finish .. ": pan ended at " .. tostring(box._zoomPanX) .. "," .. tostring(box._zoomPanY))
        api.Stop(surface, "LeftButton")
        assert(not surface.OnUpdate and moves == 1, finish .. ": canvas completion count")
    end
end
