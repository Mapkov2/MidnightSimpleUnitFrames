local _, MSUF = ...
local M = MSUF.MSUF2

-- The editor owns every Priority Frames row and tool; this descriptor keeps the page key, title and cache version for
-- navigation and search.
M.RegisterEditorSource("gf_priority", { title = "MSUF Priority Frames", version = 1 })
