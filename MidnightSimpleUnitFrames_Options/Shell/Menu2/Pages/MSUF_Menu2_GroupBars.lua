local _, MSUF = ...
local M = MSUF.MSUF2

-- The editor owns every Group Dispel Overlay and Text row; this descriptor keeps the page key, title and cache version
-- for navigation and search.
M.RegisterEditorSource("gf_bars", { title = "MSUF Group Dispel Overlay", version = 22 })
