-- Auras: the editor sources of the aura pages and the page namespace the responsibility modules extend.
local addonName, MSUF = ...
local M = MSUF.MSUF2
local Parts = M.AurasParts
if not Parts then return end
local AurasPage = Parts.AurasPage
local CurrentAuraStyleContainer = Parts.CurrentAuraStyleContainer

M.RegisterEditorSource("auras3_buffs", { title = "Global Aura Appearance: Buffs", version = 25 })
M.RegisterEditorSource("auras3_debuffs", { title = "Global Aura Appearance: Debuffs", version = 25 })
-- Each container is a declared view: the Aura type selector shows its cached
-- entry (spec.variantKey).
M.RegisterEditorSource("auras3_styling", { title = "Aura Style", version = 53,
    variantKey = function() return CurrentAuraStyleContainer("appearance") end,
    viewStateKeys = { auraStyleContainer = true, auraAppearanceContainer = true, auraStyleGFLane = true } })

M.AurasPage = AurasPage
