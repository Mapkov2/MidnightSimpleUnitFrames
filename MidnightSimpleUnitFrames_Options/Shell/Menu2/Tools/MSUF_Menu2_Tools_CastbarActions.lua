local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
local FILE = "Shell/Menu2/Tools/MSUF_Menu2_Tools_CastbarActions.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
-- Menu2 global Castbars editor actions: the palette, text-settings, timer-color and on-screen preview buttons the unit editor
-- shows beside its Castbar, Interrupt and latency and timer-bar parts. The color sources are GP.CastbarColorOptions, below.
local W = M.Widgets
local GP = M.GlobalPage
local ReadG = GP.ReadG
local ReadGBool = GP.ReadGBool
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
local CASTBAR_COLOR_OPTIONS = {
    castbar_behavior = function()
        return ReferenceColors({ "cast.interrupt_feedback" }, {
            title = "Interrupt feedback color",
            historySource = "menu:castbars-interrupt-feedback-color",
        })
    end,
    castbar_textures = function()
        return ReferenceColors({ "cast.interruptible", "cast.non_interruptible", "cast.background", "cast.border",
            "cast.latency" }, { title = "Castbar colors", maxTargets = 5, historySource = "menu:castbars-texture-colors" })
    end,
    castbar_name_shortening = function()
        return {
            title = "Cast text settings",
            historyLabel = "Cast text color",
            historySource = "menu:castbars-name-text-color",
            textSettings = {
                scope = "shared",
                kind = "cast",
                colorReferences = { "cast.text" },
                colorTitle = "Cast text color",
                subtitle = "Castbar font style follows All frames.",
                capabilities = { baseline = false },
            },
        }
    end,
    castbar_focus_kick = function()
        if not M.SupportsFrameScope("focus") then return end
        return {
            title = "Focus interrupt tracker text and colors",
            historyLabel = "Focus interrupt tracker color",
            historySource = "menu:castbars-focus-kick-colors",
            textSettings = {
                scope = "shared",
                kind = "cast",
                colorReferences = { "font.global", "cast.kick_ready", "cast.kick_not_ready" },
                colorTitle = "Focus interrupt tracker colors",
                subtitle = "Focus interrupt tracker text follows All frames.",
                capabilities = { shadow = false, opacity = false, baseline = false },
            },
        }
    end,
    castbar_interrupt_ready = function()
        return ReferenceColors(function()
            if KickFill() then return { "cast.interruptible", "cast.interrupt_unavailable" } end
            return { "cast.kick_ready", "cast.kick_not_ready" }
        end, {
            title = "Interrupt ready colors",
            note = "The shown colors follow the selected indicator style.",
            historySource = "menu:castbars-interrupt-ready-colors",
        })
    end,
}
function GP.CastbarColorOptions(sectionId)
    local build = CASTBAR_COLOR_OPTIONS[sectionId]
    return build and build()
end
local editorColorSections = {
    Castbar = { "castbar_textures", "castbar_name_shortening" },
    ["Interrupt and latency"] = { "castbar_behavior", "castbar_interrupt_ready", "castbar_focus_kick" },
}
-- A style changes which colors the indicator and focus references cover. Keep the remaining fields in the same picker.
local function PaletteRows(ui, part)
    local fill = KickFill()
    local kick = not fill or M.SupportsFrameScope("focus")
    local rows, extra = {}, {}
    local owner = ui.partByKey[part]
    for _, s in ipairs(owner.settings) do
        if W.IsDetailColor(s) and ui.mod.adapter.IsAvailable(s, ui.scope) then
            rows[#rows + 1] = s
            local key = s.savedKey
            if part ~= "Castbar" and not (key:find("InterruptFeedback", 1, true) or fill and key:find("InterruptUnavailable", 1, true)
                or kick and key:find("general.kick", 1, true)) then extra[#extra + 1] = s end
        end
    end
    return rows, M.EditorRows.PartPalette(ui, owner, extra)
end
function GP.EditorCastbarActionPart(control, timerId)
    if control == "menu2.opt.castbar.global.timers.preview" or control == "menu2.opt.castbar.global.timers.selected" then
        if timerId then return MSUF.TimerBars.IsAvailable(timerId) and ("timer:" .. timerId) or nil end
        local ui = M.cache.frame_defaults and M.cache.frame_defaults.editorUI
        local selected = ui and ui.scope == "all frames" and ui.partByKey[ui.inspectedKey]
        if selected and selected.timer then return selected.key end
        for _, id in ipairs(MSUF.TimerBars.Order) do
            if MSUF.TimerBars.IsAvailable(id) then return "timer:" .. id end
        end
    end
    if control == "menu2.opt.castbar.global.focus.kick.preview" and M.SupportsFrameScope("focus") then return "Interrupt and latency" end
    local timer = control:match("^menu2%.opt%.castbar%.global%.timers%.(%a+)%.colors$")
    if timer and MSUF.TimerBars.Labels[timer] and MSUF.TimerBars.IsAvailable(timer) then return "timer:" .. timer end
end
function GP.CloseEditorCastbarPreview(ui)
    local release = ui and ui.releaseCastbarScreenPreview
    if release then
        ui.releaseCastbarScreenPreview, ui.screenPreviewPart = nil, nil
        release(false)
    end
end
function GP.EditorCastbarActions(ui, part, timer)
    local actions = {}
    local function Active()
        return M.activeKey == ui.ctx.key and ui.scope == "all frames" and ui.inspectedKey == part and not M.IsConfigCombatLocked()
    end
    local sections = editorColorSections[part]
    if sections then
        local rows, extra = PaletteRows(ui, part)
        actions[#actions + 1] = { label = "Castbar colors", palette = true, header = true, colors = rows, click = function(button)
            if not Active() then return end
            local sources = {}
            for _, id in ipairs(sections) do sources[#sources + 1] = GP.CastbarColorOptions(id) end
            if extra then sources[#sources + 1] = { getTargets = extra.targets } end
            local history = part == "Castbar" and "menu:castbars-texture-colors" or "menu:castbars-interrupt-colors"
            return W.OpenEditorPalette(button, "Castbar colors", sources, M.Tr("All frames"), history)
        end }
        -- The text settings stay a button of their own (font, outline, shadow); their colors are also behind the dots.
        local text = part == "Castbar" and { "castbar_name_shortening", "Cast text settings" }
            or M.SupportsFrameScope("focus") and { "castbar_focus_kick", "Focus interrupt tracker text" }
        if text then
            actions[#actions + 1] = { label = text[2], advancedOnly = true, click = function(button)
                if not Active() then return end
                local opts = GP.CastbarColorOptions(text[1])
                if opts and opts.textSettings then return W.OpenTextQuickSettings(button, opts) end
            end }
        end
    end
    local get, set, label, control, enabled
    if timer then
        actions[#actions + 1] = { label = "Bar color", palette = true, header = true, control = "menu2.opt.castbar.global.timers." .. timer .. ".colors",
            click = function(button) if Active() then return M.TimerBarPreview.OpenColor(button, timer) end end }
    elseif part == "Interrupt and latency" and M.SupportsFrameScope("focus") then
        get = GP.Provider("MSUF_FocusKick_IsPreviewEnabled")
        set = GP.Provider("MSUF_FocusKick_SetPreviewEnabled")
        label, control = "Show on-screen preview", "menu2.opt.castbar.global.focus.kick.preview"
        enabled = function() return ReadGBool("enableFocusKickIcon", false) end
    end
    if get then
        table.insert(actions, 1, { label = label, control = control, active = get, enabled = enabled, click = function()
            if not Active() or enabled and not enabled() then return end
            local show = not get()
            set(show)
            local ownsPreview = show and get()
            ui.releaseCastbarScreenPreview = ownsPreview and set or nil
            ui.screenPreviewPart = ownsPreview and part or nil
            ui:RefreshSelection()
        end })
    end
    return actions
end
