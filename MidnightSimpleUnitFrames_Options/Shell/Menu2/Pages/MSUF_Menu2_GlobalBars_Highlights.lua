local _, MSUF = ...
local M = MSUF.MSUF2

-- The editor owns every Bars row; this descriptor keeps the page key, title and cache version for navigation and search.
M.RegisterEditorSource("opt_bars", { title = "MSUF Bars", version = 19 })
