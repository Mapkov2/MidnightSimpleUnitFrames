-- Group Status & Indicators tools: the widget helpers the spell tile grid takes from the indicator parts.
local _, MSUF = ...
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_GroupIndicators.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2
local Parts = M.GroupIndicatorsParts
-- Core functions the spell tile grid calls by their global names: required here at
-- load, resolved per call so a hook installed on one later still applies.
M.RequireGlobals(FILE, {
    "MSUF_SetIconTexture",
})
local W = M.Widgets
local T = M.Theme
local GP = M.GroupPage or {}

-- Explicit load-time exports for the following responsibility modules.
Parts.PixelLayoutRegion = PixelLayoutRegion
Parts.RegisterControl = GP.RegisterControl
Parts.T = T
Parts.W = W
