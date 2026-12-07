local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Pages/MSUF_Menu2_GlobalCastbars.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)

-- Menu2 global Castbars page.
-- Exposes shared castbar backend/visual/text/timing controls and drives a page-local preview.
-- Actual cast/channel state handling is owned by the castbar runtime modules.
local GP = M.GlobalPage or {}
local ReadG = GP.ReadG
-- The GCD bar is filled only C-side: MSUF_CastbarGCD.lua has no Lua fallback and
-- stops without C_Spell.GetSpellCooldownDuration or StatusBar:SetTimerDuration.
-- Probe the capability once, never the flavor, and offer the section only when
-- the client can drive the bar. The probe bar is created only when the API exists.
local gcdBarSupported
local function GCDBarSupported()
    if gcdBarSupported ~= nil then return gcdBarSupported end
    local spellAPI = C_Spell
    gcdBarSupported = false
    if type(spellAPI) == "table" and type(spellAPI.GetSpellCooldownDuration) == "function" then
        local castbar = MSUF.Castbars.Frames.Get("player")
        local bar = castbar and castbar.statusBar
        if not bar and type(CreateFrame) == "function" then bar = PixelLayoutRegion(CreateFrame("StatusBar")) end
        gcdBarSupported = bar ~= nil and type(bar.SetTimerDuration) == "function"
        -- The runtime's own answer adds what only it knows: WoW Forever arms
        -- the bar only while its spell data has the GCD spell.
        if gcdBarSupported then
            gcdBarSupported = MSUF.Require("MSUF_GCDBar_IsSupported", FILE)() == true
        end
    end
    return gcdBarSupported
end
-- Search drops the GCD Bar rows where this page never builds the section.
M.CastbarGCDBarSupported = GCDBarSupported
-- The MSUF Suite's enemy nameplates draw this indicator too (MSUF.KickReady,
-- Castbars/MSUF_InterruptReady.lua). Their switch is always built, so the
-- search index carries it, and shown where the Suite's nameplates can draw it
-- (the index hides its row elsewhere through this probe, like the GCD Bar's).
-- It works while that module runs, which registers it as the engine's
-- consumer. The title names the module in the disabled reason.
local function SuiteNameplatesTitle()
    local link = MSUF.SuiteLink
    if not link.HasNameplateKickReady() then return nil end
    return link.ModuleTitle("nameplates") or "Nameplates"
end
M.CastbarSuiteNameplatesTitle = SuiteNameplatesTitle
M.CastbarSuiteNameplatesSupported = function() return SuiteNameplatesTitle() ~= nil end
-- The context-color options of the editor's castbar palettes. The 7.0 page registered them on its section shortcuts
-- (W.AttachContextColorReferences / Shortcut); the editor reads them from here, without building a section.
local function NoContext() return {} end
local function ReferenceColors(references, opts)
    local refs = references
    if type(refs) == "table" then refs = function() return references end end
    return M.EditorSpecs.ContextOptions(refs, NoContext, opts)
end
local function KickFill() return tostring(ReadG("kickReadyStyle", "border") or "border"):lower() == "fill" end
GP.KickFill = KickFill
local CASTBAR_COLOR_OPTIONS = {
    castbar_behavior = function()
        return ReferenceColors({ "cast.interrupt_feedback" }, {
            title = "Interrupt Feedback Color",
            historySource = "menu:castbars-interrupt-feedback-color",
        })
    end,
    castbar_textures = function()
        return ReferenceColors({ "cast.interruptible", "cast.non_interruptible", "cast.background", "cast.border",
            "cast.latency" }, { title = "Castbar Colors", maxTargets = 5, historySource = "menu:castbars-texture-colors" })
    end,
    castbar_name_shortening = function()
        return {
            title = "Cast Text Settings",
            historyLabel = "Cast text color",
            historySource = "menu:castbars-name-text-color",
            textSettings = {
                scope = "shared",
                kind = "cast",
                colorReferences = { "cast.text" },
                colorTitle = "Cast Text Color",
                subtitle = "Castbar font style follows the shared Fonts settings.",
                capabilities = { baseline = false },
            },
        }
    end,
    castbar_focus_kick = function()
        if not M.SupportsFrameScope("focus") then return end
        return {
            title = "Focus Kick Text & Colors",
            historyLabel = "Focus Kick color",
            historySource = "menu:castbars-focus-kick-colors",
            textSettings = {
                scope = "shared",
                kind = "cast",
                colorReferences = { "font.global", "cast.kick_ready", "cast.kick_not_ready" },
                colorTitle = "Focus Kick Colors",
                subtitle = "Focus Kick text follows the shared Fonts settings.",
                capabilities = { shadow = false, opacity = false, baseline = false },
            },
        }
    end,
    castbar_interrupt_ready = function()
        return ReferenceColors(function()
            if KickFill() then return { "cast.interruptible", "cast.interrupt_unavailable" } end
            return { "cast.kick_ready", "cast.kick_not_ready" }
        end, {
            title = "Interrupt Ready Colors",
            note = "The shown colors follow the selected indicator style.",
            historySource = "menu:castbars-interrupt-ready-colors",
        })
    end,
}
function GP.CastbarColorOptions(sectionId)
    local build = CASTBAR_COLOR_OPTIONS[sectionId]
    return build and build()
end

-- The editor owns every Castbar row; this descriptor keeps the page key, title and cache version for navigation and search.
M.RegisterEditorSource("opt_castbar", { title = "MSUF Castbar", version = 6 })
