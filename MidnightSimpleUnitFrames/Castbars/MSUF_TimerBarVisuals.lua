-- Timer surfaces share the player castbar's painter, fonts, textures and border.
-- A timer may name its own bar and background texture and its own text settings
-- (label and time position, size and offsets, time font and format); an empty
-- choice follows the castbar.
local _, MSUF = ...
local Bars, Castbars = MSUF.TimerBars, MSUF.Castbars
local FILE = "Castbars/MSUF_TimerBarVisuals.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local ResolveTexture = Castbars.Core.ResolveStatusbarTextureKey
local function ApplyOwnTextures(state, frame)
    local texture, background = state.texture, state.backgroundTexture
    if texture and texture ~= "" then
        frame.statusBar:SetStatusBarTexture(ResolveTexture(texture))
        -- Keep the fill stretched, as the castbar media swap does.
        local fill = frame.statusBar:GetStatusBarTexture()
        if fill then fill:SetHorizTile(false) end
    end
    if background and background ~= "" then frame.backgroundBar:SetTexture(ResolveTexture(background)) end
end
-- The castbar painter lays its texts out from the Player castbar's profile keys.
-- A timer's own text choices answer for those keys in a view of the profile;
-- every other key, and every choice left empty, reads the profile itself.
local function TimeStyle(state, general)
    local view = state.textSource
    if not view then
        view = setmetatable({ _msufTimerText = {} }, { __index = general })
        state.textSource = view
    end
    getmetatable(view).__index = general
    local outline, rendering, shadow = state.timeOutline, state.timeRendering, state.timeShadow
    local opacity, distance, color = state.timeShadowOpacity, state.timeShadowDistance, state.timeColor
    local style = view._msufTimerText
    -- Older profiles used the player spell font for the label. Join it to
    -- the clock only after a choice on this timer or its shared text row.
    local timers = general.castbarTimers
    local saved = type(timers) == "table" and timers[state.id]
    style.styleLabel = general.castbarTimerTextOwn ~= nil or type(saved) == "table" and saved.timeOwn ~= nil
    style.usePlayerShadow = general.castbarTimerTextOwn == nil
    if style.usePlayerShadow and general.castbarTextOwn ~= nil then
        local _, clock = Bars.TextParent(general)
        style.usePlayerShadow = clock == "castbarPlayerTime" and general.castbarPlayerTimeOwn == nil
    end
    style.timeFont = state.timeFont
    style.timeOutline, style.timeRendering = outline, rendering
    if shadow == "" then shadow = nil end
    style.timeShadow = shadow
    style.timeShadowOpacity = opacity > 0 and opacity or nil
    style.timeShadowDistance = distance > 0 and distance or nil
    if type(color) ~= "table" then color = nil end
    view.castbarPlayerTimeColorR = color and color[1]
    view.castbarPlayerTimeColorG = color and color[2]
    view.castbarPlayerTimeColorB = color and color[3]
    return view
end
-- Read just the style of an inactive timer without creating a runtime frame
-- or updating its state. The same view maps style keys for the real painter.
local sample = setmetatable({}, { __index = function(state, key) return Bars.Get(state.id, key) end })
function Bars.ResolveTextStyle(id)
    local source = Castbars.Config.Source(false)
    sample.id = id
    local view = TimeStyle(sample, source and source.general or {})
    return Castbars.Visuals.ResolveTextStyle(view, "player", "Time")
end
local function TextSource(state, general)
    state.showTime = Castbars.Visuals.ShowTimeForUnit(general, "player")
    local view = TimeStyle(state, general)
    view.castbarPlayerFrameLevelOffset = state.layer and state.layer >= 1 and state.layer or nil
    local ownLabel, ownTime = state.labelPosition ~= "", state.timePosition ~= ""
    view.castbarPlayerSpellNamePosition = ownLabel and state.labelPosition or nil
    view.castbarPlayerTextOffsetX = ownLabel and state.labelX or nil
    view.castbarPlayerTextOffsetY = ownLabel and state.labelY or nil
    view.castbarPlayerSpellNameFontSize = state.labelSize > 0 and state.labelSize or nil
    view.castbarPlayerTimePosition = ownTime and state.timePosition or nil
    -- Own time offsets sit on the castbar's 2 px edge padding, like boss and arena.
    view.castbarPlayerTimeOffsetX = ownTime and state.timeX - 2 or nil
    view.castbarPlayerTimeOffsetY = ownTime and state.timeY or nil
    view.castbarPlayerTimeFontSize = state.timeSize > 0 and state.timeSize or nil
    -- The painter reserves the time text's room by format.
    view.castbarPlayerTimeFormat = state.timeFormat
    return view
end
local function Clock(seconds)
    if seconds >= 60 then return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60) end
    return string.format("%d", seconds)
end
-- Whole seconds like the default Remaining text; built once per shown second.
local function TimeText(format, remaining, total)
    if format == "CURRENT_MAX" then return Clock(remaining) .. " / " .. Clock(total) end
    local elapsed = math.max(0, total - remaining)
    if format == "ELAPSED_MAX" then return Clock(elapsed) .. " / " .. Clock(total) end
    return Clock(elapsed)
end
local function DragStart(frame)
    if not Bars.IsPreview() or MSUF.Util.InCombat() then return end
    frame:StartMoving()
end
local function DragStop(frame)
    frame:StopMovingOrSizing()
    if not Bars.IsPreview() or MSUF.Util.InCombat() then return end
    local x, y = frame:GetCenter()
    local cx, cy = (Bars.States[frame.timerID].anchorFrame or UIParent):GetCenter()
    if Bars.IsPublicNumber(x) and Bars.IsPublicNumber(y) and Bars.IsPublicNumber(cx) and Bars.IsPublicNumber(cy) then
        MSUF.Require("MSUF_EM_UndoBeginChange", FILE)("castbar", MSUF.Translate(Bars.Labels[frame.timerID]), "Move")
        Bars.SavePosition(frame.timerID, x - cx, y - cy)
        MSUF.Require("MSUF_EM_UndoCommitChange", FILE)()
    end
end
function Bars.Create(state, parent)
    local frame = Castbars.Frames.CreateCastbarPreviewFrame("player", nil, {
        parent = parent, showIcon = false, label = Bars.Labels[state.id], strata = "MEDIUM",
    })
    frame.backgroundBar:SetAlpha(1)
    frame.timerID = state.id
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", DragStart)
    frame:SetScript("OnDragStop", DragStop)
    PixelLayoutRegion(frame)
    return frame
end
function Bars.ApplyStyle(state)
    local frame = state.frame
    local source = Castbars.Config.Source(false)
    local general = source and source.general or {}
    local width, height = Castbars.Anchors.GetCastbarDesiredSize("player", general, frame, 250, 18)
    if state.ownSize then width, height = state.width, state.height end
    frame:SetSize(width, height)
    -- The client keeps moving a held bar, whatever its anchor says.
    frame:StopMovingOrSizing()
    frame:ClearAllPoints()
    if state.previewOnly then frame:SetPoint("CENTER", frame:GetParent(), "CENTER", 0, 0)
    else
        if state.enabled and state.anchor and state.anchor ~= "none" then
            state.anchorFrame = MSUF.EditModeController.Registry.AnchorParent(frame, state.anchor, "CENTER")
        elseif state.anchorFrame then
            MSUF.EditModeController.Registry.ReleaseAnchor(frame)
            state.anchorFrame = nil
        end
        frame:SetPoint("CENTER", state.anchorFrame or UIParent, "CENTER", state.x, state.y)
    end
    frame:EnableMouse(not state.previewOnly and Bars.IsPreview())
    local sourceView = TextSource(state, general)
    Castbars.Visuals.RefreshCastbarFrame(frame, "player", sourceView)
    ApplyOwnTextures(state, frame)
    Castbars.Core.ApplyCastbarFrameLayer(frame, sourceView, "player")
    if state.previewOnly then
        local owner = frame:GetParent()
        frame:SetFrameStrata(owner:GetFrameStrata())
        frame:SetFrameLevel(owner:GetFrameLevel() + 1)
    end
    frame.statusBar:SetMinMaxValues(0, 1)
    frame.statusBar:SetReverseFill(Castbars.Utils.GetReverseFillSafe(frame, true) == true)
    Castbars.Core.ApplyCastbarSparkVisual(frame, general)
    state.lastSecond, state.lastLabel = nil, nil
    state.lastWarning, state.lastAlpha, state.lastShown = nil, nil, nil
end
function Bars.CreateMenuPreview(parent, id)
    local state = { previewOnly = true, id = id }
    state.frame = Bars.Create(state, parent)
    return state
end
function Bars.RefreshMenuPreview(state, id)
    Bars.CopySettings(state, id)
    state.frame.timerID = id
    state.active, state.rising, state.paused = true, false, false
    state.maximum = (id == "feign" and 360 or 120) * 1000
    state.value = state.maximum * 0.65
    state.label = MSUF.Translate(Bars.Labels[id])
    Bars.ApplyStyle(state)
    state.frame:Show()
end
-- Reuse the live text anchor and truncation rules during a menu drag without
-- applying a profile, refreshing live bars, or resetting the running sample.
function Bars.RefreshMenuPreviewText(state)
    local source = Castbars.Config.Source(false)
    Castbars.Visuals.ApplyCastbarDetailLayout(state.frame, "player", TextSource(state, source and source.general or {}))
    state.lastLabel, state.lastSecond = nil, nil
end
function Bars.Paint(state, now, preview)
    local frame = state.frame
    local fraction = preview and 0.65 or math.max(0, math.min(1, state.value / state.maximum))
    local label = preview and MSUF.Translate(Bars.Labels[state.id]) or state.label
    if state.lastLabel ~= label then
        frame.castText:SetText(label)
        state.lastLabel = label
    end
    if state.showTime then
        local seconds = math.max(0, math.ceil(preview and 65 or state.value / 1000))
        if state.lastSecond ~= seconds then
            local format = state.timeFormat
            if format and format ~= "CURRENT" then
                frame.timeText:SetText(TimeText(format, seconds, math.ceil((preview and 100000 or state.maximum) / 1000)))
            elseif seconds >= 60 then frame.timeText:SetFormattedText("%d:%02d", math.floor(seconds / 60), seconds % 60)
            else frame.timeText:SetFormattedText("%d", seconds) end
            state.lastSecond = seconds
        end
    end
    frame.statusBar:SetValue(fraction)
    local warning = state.lowWarning and (preview or not state.rising) and fraction * 100 <= state.warningPercent
    if state.lastWarning ~= warning then
        if warning then frame.statusBar:SetStatusBarColor(1, 0.1, 0.1)
        else frame.statusBar:SetStatusBarColor(state.r, state.g, state.b) end
        state.lastWarning = warning
    end
    local alpha = 1
    if warning and not preview and not state.paused then alpha = 0.45 + 0.55 * math.abs(math.sin(now * 6)) end
    if state.lastAlpha ~= alpha then
        frame:SetAlpha(alpha)
        state.lastAlpha = alpha
    end
end
