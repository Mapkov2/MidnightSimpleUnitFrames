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
