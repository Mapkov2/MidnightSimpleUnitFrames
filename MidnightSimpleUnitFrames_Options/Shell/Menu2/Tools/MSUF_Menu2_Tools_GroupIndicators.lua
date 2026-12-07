-- Group Status & Indicators tools: the widget helpers the spell tile grid and the spell controls take from the
-- indicator parts.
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
local SetOptionEnabled, SetOptionsEnabled = GP.SetOptionEnabled, GP.SetOptionsEnabled
local SetSectionBadgesAndStatus, TrackSectionRefresh, OnOffBadge = GP.SetSectionBadgesAndStatus, GP.TrackSectionRefresh, GP.OnOffBadge
local OptionText, RegisterControl = GP.OptionText, GP.RegisterControl
local function SetManyEnabled(enabled, ...)
    for i = 1, select("#", ...) do SetOptionEnabled(select(i, ...), enabled) end
end

-- Explicit load-time exports for the following responsibility modules.
Parts.OnOffBadge = OnOffBadge
Parts.OptionText = OptionText
Parts.PixelLayoutRegion = PixelLayoutRegion
Parts.RegisterControl = RegisterControl
Parts.SetManyEnabled = SetManyEnabled
Parts.SetOptionEnabled = SetOptionEnabled
Parts.SetOptionsEnabled = SetOptionsEnabled
Parts.SetSectionBadgesAndStatus = SetSectionBadgesAndStatus
Parts.T = T
Parts.TrackSectionRefresh = TrackSectionRefresh
Parts.W = W
