local addonName, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local T = M.Theme
local W = M.Widgets
local GroupPreview = M.GroupPreview or {}
M.GroupPreview = GroupPreview

local function IsCurrentPreviewBox(box)
    if not (box and box.Refresh) then return false end
    if box._msufGFNativePreviewDisposed then return false end
    local key = box._msufGFNativePreviewPageKey
    local wrapper = box._msufGFNativePreviewWrapper
    if key and wrapper and M.cache then
        local entry = M.cache[key]
        return entry and entry.wrapper == wrapper
    end
    return box.GetParent and box:GetParent() ~= nil
end
local function RequestPreviewRefresh(box, reason)
    if not (box and box.Refresh) then return end
    if box.RequestRefresh then
        -- RequestRefresh owns the deferred render. Do not reject the request
        -- during an ancestor OnShow: effective visibility lags logical ownership.
        box:RequestRefresh(reason or "GROUP_PREVIEW_PAGE")
    elseif box.IsShown and box:IsShown() then
        box:Refresh()
    end
end
local function RegisterNativePreview(box, ctx)
    if not box then return end
    M._gfNativePreviews = M._gfNativePreviews or {}
    box._msufGFNativePreviewPageKey = ctx and ctx.key
    box._msufGFNativePreviewWrapper = ctx and ctx.wrapper
    for i = 1, #M._gfNativePreviews do
        if M._gfNativePreviews[i] == box then return end
    end
    M._gfNativePreviews[#M._gfNativePreviews + 1] = box
end
GroupPreview.RegisterNative = RegisterNativePreview
M._gfNativePreviews = M._gfNativePreviews or {}
function M.ReleaseGFNativePreviews(reason, keepKey)
    local previews = M._gfNativePreviews
    if not previews then return end
    for i = 1, #previews do
        local box = previews[i]
        if box and (not keepKey or box._msufGFNativePreviewPageKey ~= keepKey) then
            local expander = box._msuf2FixedPreviewExpanderRecord
            if expander and expander.expanded then expander:Close("GROUP_PREVIEW_RELEASE") end
            local record = box._msuf2PinnedPreviewRecord
            if record and type(record.restore) == "function" then record.restore(true) end
            if box.ReleaseRuntimePreview then box:ReleaseRuntimePreview() end
            if box.Hide then box:Hide() end
        end
    end
end
function M.RefreshGFNativePreviews(reason)
    local previews = M._gfNativePreviews
    if not previews then return end
    local writeIndex = 1
    for readIndex = 1, #previews do
        local box = previews[readIndex]
        if IsCurrentPreviewBox(box) then
            previews[writeIndex] = box
            writeIndex = writeIndex + 1
            if box.IsShown and box:IsShown() then RequestPreviewRefresh(box, reason or "GROUP_PREVIEW_REFRESH_ALL") end
        elseif box and box.ReleaseRuntimePreview then
            box:ReleaseRuntimePreview()
        end
    end
    for i = writeIndex, #previews do
        previews[i] = nil
    end
end
-- Window hide is a suspension for cached pages, while ReleaseGFNativePreviews
-- deliberately clears the box's local Shown state.  Resume that exact owner
-- explicitly instead of relying on a page data refresh or an ancestor OnShow.
function M.ResumeGFNativePreviews(reason, pageKey)
    local previews = M._gfNativePreviews
    pageKey = pageKey or M.activeKey
    if not previews or not pageKey then return false end
    local resumed = false
    for i = 1, #previews do
        local box = previews[i]
        if IsCurrentPreviewBox(box) and box._msufGFNativePreviewPageKey == pageKey then
            local hostShown = box._msufGFPreviewHostShown
            if type(hostShown) ~= "function" or hostShown() then
                if box.Show then box:Show() end
                RequestPreviewRefresh(box, reason or "GROUP_PREVIEW_RESUME")
                resumed = true
            end
        end
    end
    return resumed
end
