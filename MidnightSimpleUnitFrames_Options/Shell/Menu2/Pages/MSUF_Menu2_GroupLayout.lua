local _, MSUF = ...
local M = MSUF.MSUF2
local CurrentScope = M.GroupPage.CurrentScope

-- The editor owns every Group Layout row; this descriptor keeps the page key, title, cache version and scope view for
-- navigation and search.
M.RegisterEditorSource("gf_layout", { title = "MSUF Group Layout", version = 31,
    variantKey = CurrentScope, viewStateKeys = { gfScope = true } })
