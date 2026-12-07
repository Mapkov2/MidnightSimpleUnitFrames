local _, MSUF = ...
MSUF = MSUF or {}
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Menu2 global Castbars editor actions: the palette, text-settings, timer-color and on-screen preview buttons the unit editor
-- shows beside its Castbar, Interrupt and latency and timer-bar parts. The color sources are GP.CastbarColorOptions
-- (Pages/MSUF_Menu2_GlobalCastbars.lua).
local W = M.Widgets
local GP = M.GlobalPage
local ReadGBool = GP.ReadGBool
local KickFill = GP.KickFill
local editorColorSections = {
    Castbar = { { "castbar_textures", "Castbar Colors" }, { "castbar_name_shortening", "Cast Text Settings" } },
    ["Interrupt and latency"] = { { "castbar_behavior", "Interrupt Feedback Color" }, { "castbar_interrupt_ready", "Interrupt Ready Colors" },
        { "castbar_focus_kick", "Focus Kick Text & Colors" } },
}
-- The color rows of the part that its palette sets as well, so the list leaves them out (EditorRows.InPalette). The interrupt
-- colors follow the indicator style and the focus kick texts, as the palette's own list does.
local function PaletteRows(ui, part)
    local fill = KickFill()
    local kick = not fill or M.SupportsFrameScope("focus")
    local rows = {}
    for _, s in ipairs(ui.partByKey[part].settings) do
        local key = s.color and s.savedKey
        if key and (part == "Castbar" or key:find("InterruptFeedback", 1, true) or fill and key:find("InterruptUnavailable", 1, true)
            or kick and key:find("general.kick", 1, true)) then rows[#rows + 1] = s end
    end
    return rows
end
function GP.EditorCastbarActionPart(control, timerId)
    if control == "menu2.opt.castbar.global.timers.preview" or control == "menu2.opt.castbar.global.timers.selected" then
        if timerId then return MSUF.TimerBars.IsAvailable(timerId) and ("timer:" .. timerId) or nil end
        local ui = M.cache.uf_editor and M.cache.uf_editor.editorUI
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
        return M.activeKey == "uf_editor" and ui.scope == "all frames" and ui.inspectedKey == part and not M.IsConfigCombatLocked()
    end
    local sections = editorColorSections[part]
    if sections then
        local Options = GP.CastbarColorOptions
        actions[#actions + 1] = { label = "Castbar Colors", palette = true, header = true, colors = PaletteRows(ui, part), click = function(button)
            if not Active() then return end
            local sources = {}
            for _, item in ipairs(sections) do sources[#sources + 1] = Options(item[1]) end
            local history = part == "Castbar" and "menu:castbars-texture-colors" or "menu:castbars-interrupt-colors"
            return W.OpenEditorPalette(button, "Castbar Colors", sources, M.Tr("All frames"), history)
        end }
        local text = part == "Castbar" and sections[2] or M.SupportsFrameScope("focus") and sections[3]
        if text then
            actions[#actions + 1] = { label = text[2], advancedOnly = true, click = function(button)
                if not Active() then return end
                local opts = Options(text[1])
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
