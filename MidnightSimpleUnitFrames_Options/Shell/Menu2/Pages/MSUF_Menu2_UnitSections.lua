local _, MSUF = ...
local M = MSUF.MSUF2

-- The editor owns every unit row, so a unit page's hidden build is empty. It stays a build so PageLifecycle registers
-- the page's copy link (EditorPilot.RegisterCopyLink) after it; the descriptor keeps each page key, title and version.
local UNIT_PAGES = M.UnitPage.UNIT_PAGES
local function BuildUnitPage(ctx) ctx:SetContentHeight(42) end
for key, info in pairs(UNIT_PAGES) do
    M.RegisterEditorSource(key, { title = info.title, build = BuildUnitPage, version = 29 })
end
