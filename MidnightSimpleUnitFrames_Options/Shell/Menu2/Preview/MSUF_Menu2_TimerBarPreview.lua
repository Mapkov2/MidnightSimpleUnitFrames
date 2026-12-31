-- Additional timers live on Player > Castbar (UnitEditorSections AddTimers). While a timer's part is in focus (its section open or
-- one of its rows picked), the Player preview draws that timer as the game paints it, in one slot under the castbar moved by its
-- saved offset from the factory place, with three handles: the bar, its label and its time. This file keeps that sample, the
-- rows' choice lists and the bar-color picker.
local _, MSUF = ...
local M, Bars = MSUF.MSUF2, MSUF.TimerBars
local Preview = {}
M.TimerBarPreview = Preview
local floor, min, max = math.floor, math.min, math.max
-- Canvas pixels a pinned sample keeps from the edge: its bar handle reaches 4 past the bar.
local EDGE = 6
local HANDLE_COLOR = { 1.00, 0.72, 0.25 }
local PARTS = { "bar", "label", "time" }
local TEXT_LABELS = { label = "Timer label position", time = "Timer time position" }
-- The rows the preview places: saved field -> handle and axis. Each handle is a box field (UnitEditor PreviewField handleField).
local PLACED = { x = { "bar", "x" }, y = { "bar", "y" }, labelX = { "label", "x" }, labelY = { "label", "y" },
    timeX = { "time", "x" }, timeY = { "time", "y" } }
local FIELDS = {}
for _, id in ipairs(Bars.Order) do
    FIELDS[id] = {}
    for _, part in ipairs(PARTS) do FIELDS[id][part] = "handleTimer_" .. id .. "_" .. part end
end
function Preview.PlaceRow(s, id, field)
    local placed = PLACED[field]
    if placed then s.geometry, s.handleField = placed[2], FIELDS[id][placed[1]] end
end
-- A timer's Player part: the named timer if this client has it, else the first one it has (nil: none).
function Preview.Part(id)
    if id and Bars.IsAvailable(id) then return "timer:" .. id end
    for _, each in ipairs(Bars.Order) do
        if Bars.IsAvailable(each) then return "timer:" .. each end
    end
end

-- A text's anchor as the painter placed it. An empty position follows the Player castbar, whose offsets are then the text's; own
-- time offsets sit on the castbar's 2 px edge padding (MSUF_TimerBarVisuals TextSource).
local function TextAnchor(state, part)
    local time = part == "time"
    local fs = time and state.frame.timeText or state.frame.castText
    return fs, fs._msufCastbarAnchorPosition or (time and "RIGHT" or "LEFT")
end
local function ReadOffsets(handle)
    local fields = handle._fields
    local id, part, state = fields.timerId, fields.timerPart, handle._preview._msuf2TimerSample
    if part == "bar" then return Bars.Get(id, "x"), Bars.Get(id, "y") end
    -- The saved values: a key repeat can nudge again before the sample is painted anew.
    if Bars.Get(id, part .. "Position") ~= "" then return Bars.Get(id, part .. "X"), Bars.Get(id, part .. "Y") end
    local g, time = state.textSource, part == "time"
    local x = time and ((tonumber(g.castbarPlayerTimeOffsetX) or -2) + 2) or (tonumber(g.castbarPlayerTextOffsetX) or 0)
    return x, tonumber(g[time and "castbarPlayerTimeOffsetY" or "castbarPlayerTextOffsetY"]) or 0
end
-- Moving an inherited text freezes its current anchor: both axes and the anchor go in one write (Bars.SaveTextPosition).
local function WriteOffsets(handle, x, y, reason)
    local fields = handle._fields
    local id, part = fields.timerId, fields.timerPart
    if part == "bar" then
        local nudge = reason == "UNIT_PREVIEW_NUDGE" or reason == "UNIT_PREVIEW_EM2_NUDGE"
        return Bars.SavePosition(id, x, y, nudge)
    end
    x, y = floor(x + 0.5), floor(y + 0.5)
    local _, position = TextAnchor(handle._preview._msuf2TimerSample, part)
    return Bars.SaveTextPosition(id, part, position, x, y)
end
-- A drag moves the preview's frame units; the timer's offsets are UIParent units (the bar) or its own (the texts): the same scale.
local function OffsetDelta(handle, dx, dy)
    if not handle._dragging then return dx, dy end
    local ratio = handle._preview._msuf2TimerRatio or 1
    return dx / ratio, dy / ratio
end
local function Handles(box, id)
    local fields = FIELDS[id]
    if not box[fields.bar] then
        local name = Bars.Labels[id]
        name = name:sub(1, 1) .. name:sub(2):lower()
        for _, part in ipairs(PARTS) do
            local bar = part == "bar"
            box[fields[part]] = MSUF.UFPreviewInput.MakeHandle(box, bar and "timer:" .. id or "timer:" .. id .. ":" .. part, {
                section = "timerBar", timerBar = true, timerId = id, timerPart = part,
                defaultX = bar and Bars.Default(id, "x") or 0, defaultY = bar and Bars.Default(id, "y") or 0,
                readOffsets = ReadOffsets, writeOffsets = WriteOffsets, resolveOffsetDelta = OffsetDelta,
                interactionPriority = not bar and 1 or nil,
            }, bar and M.Format("%s timer bar", M.Tr(name)) or TEXT_LABELS[part], HANDLE_COLOR)
        end
    end
    return box[fields.bar], box[fields.label], box[fields.time]
end
-- Only the drawn timer's handles are preview handles: every handle click walks all of box.handles (keyboard release, selection
-- paint), so the other timers' handles wait outside the list, hidden and released. Back in, a handle takes the level the canvas
-- gives its handles now (as UnitPreview_Layout ResolveScaleAndLevels does), which may have moved while it waited.
local function Park(box, id)
    local handles = box.handles
    for _, field in pairs(FIELDS[id]) do
        local handle = box[field]
        handle:Hide()
        M.PreviewHelpers.SetKeyboardPropagate(handle, true)
        for i = #handles, 1, -1 do
            if handles[i] == handle then table.remove(handles, i) break end
        end
    end
end
local function Unpark(box, id)
    local handles = box.handles
    for _, part in ipairs(PARTS) do
        local handle = box[FIELDS[id][part]]
        handle:SetFrameLevel(MSUF.UFPreviewCore.InteractionFrameLevel(box.canvas, tonumber(handle._fields.interactionPriority) or 0))
        if handle._selBorder then handle._selBorder:SetFrameLevel(handle:GetFrameLevel() + 1) end
        handles[#handles + 1] = handle
    end
end

-- Which timer the Player preview draws (nil: none). The render that follows shows its handles before the pick selects one.
function Preview.Show(box, id)
    id = id or nil
    if box._msuf2Timer == id then return end
    -- A held handle of the timer that goes lets go now, not at the next render: its stale release then writes nothing.
    local held = box.dragFrame._handle
    if held and held._fields and held._fields.timerBar then box.dragFrame._stopPress(held) end
    box._msuf2Timer = id
    MSUF.UFPreview.RequestRefreshForBox(box, "OPTIONS_APPLY_DB_IMMEDIATE")
end
-- A row write repaints the shown sample.
function Preview.Refresh()
    local box = MSUF.UFPreview.active
    if box and box._msuf2Timer then box:RequestRefresh("MSUF2_TIMER_BAR") end
end
-- The sample runs down over 10 s and starts again, painted 20 times a second as the 7.0 castbar sample was: its bar and time
-- only, never a render of the Player preview. It runs while the sample is shown (the holder's OnUpdate).
local function Run(state, holder)
    state.value = state.maximum * (1 - holder.progress)
    Bars.Paint(state, GetTime(), false)
end
local function Animate(holder, elapsed)
    holder.progress, holder.wait = (holder.progress + elapsed / 10) % 1, holder.wait - elapsed
    if holder.wait > 0 then return end
    holder.wait = 0.05
    Run(holder.state, holder)
end
-- Render stage (UnitPreview Layout MeasureLayerFootprint): the sample takes its settings and its size. To st, in frame units: its
-- extents around the bar's centre with both texts, the bar's height and its move from the factory place. The bar's offsets and
-- size are UIParent units, scaled as the live bar against the Player frame. Layout puts it in its slot (TimerFit).
function Preview.Measure(st, RegionRect)
    local box = st.box
    local id = st.key == "player" and box._msuf2Timer
    if not id or not Bars.IsAvailable(id) then return false end
    local state = box._msuf2TimerSample
    if not state then
        local holder = CreateFrame("Frame", nil, st.canvas)
        holder:SetSize(1, 1)
        state = Bars.CreateMenuPreview(holder, id)
        holder.state, holder.progress, holder.wait = state, 0.35, 0
        holder:SetScript("OnUpdate", Animate)
        box._msuf2TimerHolder, box._msuf2TimerSample = holder, state
    end
    Bars.RefreshMenuPreview(state, id)
    local _, _, ratio = MSUF.UFPreviewRuntime.ScreenOffsetForPreviewKey("player", 0, 0, st.conf)
    local frame = state.frame
    local fw, fh = frame:GetWidth(), frame:GetHeight()
    local l, r, b, t = 0, fw, 0, fh
    -- The castbar painter keeps both FontStrings shown even when their settings set alpha to zero.
    st.timerLabelShown = st.R.CastbarShowText(st.key, state.textSource) and frame.castText:IsShown()
    st.timerTimeShown = state.showTime and frame.timeText:IsShown()
    for i = 1, 2 do
        if (i == 1 and st.timerLabelShown) or (i == 2 and st.timerTimeShown) then
            local fs = i == 1 and frame.castText or frame.timeText
            -- The texts hang on the status bar, which fills the sample but for its edge inset.
            local x, y, w, h = RegionRect(fs, frame, frame.statusBar)
            l, r, b, t = min(l, x), max(r, x + w), min(b, y), max(t, y + h)
        end
    end
    local cx, cy = fw * 0.5, fh * 0.5
    st.timerL, st.timerR, st.timerB, st.timerT = (l - cx) * ratio, (r - cx) * ratio, (b - cy) * ratio, (t - cy) * ratio
    st.timerH, st.timerDX, st.timerDY = fh * ratio, (state.x - Bars.Default(id, "x")) * ratio, (state.y - Bars.Default(id, "y")) * ratio
    box._msuf2TimerRatio, st.timerShown = ratio, true
    return true
end
local function PlaceText(handle, fs, part, k, shown)
    if not shown then handle:Hide() return end
    local justify = fs._msufCastbarAnchorJustify or (part == "time" and "RIGHT" or "LEFT")
    handle:ClearAllPoints()
    handle:SetPoint(justify, fs, justify)
    -- The label's FontString spans most of the bar for truncation: the handle takes its painted text only.
    handle:SetSize(max(10, min(fs:GetStringWidth(), max(10, fs:GetWidth())) * k), max(10, fs:GetStringHeight() * k))
    handle:Show()
end
-- A centre c whose extents lo..hi stay inside -half..half.
local function Pin(c, lo, hi, half)
    return c + max(0, -half - c - lo) + min(0, half - c - hi)
end
-- Render stage (after the trinket): the sample at its place and scale, and its three handles; the handles of another timer go.
-- Past the canvas edge (a held drag, a zoom, a value beyond the fit's room) the sample is pinned inside it, texts and handles too.
function Preview.Paint(st)
    local box = st.box
    local painted, id = box._msuf2TimerPainted, st.timerShown and box._msuf2TimerSample.id or nil
    if painted ~= id then
        if painted then Park(box, painted) end
        -- Handles made at an earlier draw of this timer were parked when it went; new ones join the list as they are made.
        if id and box[FIELDS[id].bar] then Unpark(box, id) end
    end
    box._msuf2TimerPainted = id
    local holder = box._msuf2TimerHolder
    if not id then
        if holder then holder:Hide() end
        return
    end
    local state, s = box._msuf2TimerSample, st.scale
    local k, halfW, halfH = s * box._msuf2TimerRatio, st.cw * 0.5 - EDGE, st.ch * 0.5 - EDGE
    local frame = state.frame
    local barW, barH = frame:GetWidth() * k * 0.5, frame:GetHeight() * k * 0.5
    -- The bar wins where the sample with its texts is larger than the canvas.
    local x = Pin(Pin(box._sceneCanvasX + st.S(st.timerX), st.timerL * s, st.timerR * s, halfW), -barW, barW, halfW)
    local y = Pin(Pin(box._sceneCanvasY + st.S(st.timerY), st.timerB * s, st.timerT * s, halfH), -barH, barH, halfH)
    holder:SetScale(k)
    holder:SetFrameLevel((st.mock.cast:GetFrameLevel() or 0) + 1)
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", st.canvas, "CENTER", x / k, y / k)
    holder:Show()
    frame:SetFrameLevel(holder:GetFrameLevel() + 1)
    Run(state, holder)
    local bar, label, time = Handles(box, id)
    bar:SetSize(max(36, frame:GetWidth() * k + 8), max(18, frame:GetHeight() * k + 8))
    st.PlaceHandle(bar, frame)
    PlaceText(label, frame.castText, "label", k, st.timerLabelShown)
    PlaceText(time, frame.timeText, "time", k, st.timerTimeShown)
end

-- Text settings mirror the castbar's Spell Text and Time Text controls. An empty
-- position follows the Player castbar; its offsets apply once a timer has its own.
local TEXT_POSITIONS = M.ValueTextList("", "Use castbar position", "LEFT", "Left", "CENTER", "Center", "RIGHT", "Right",
    "ABOVE", "Above", "BELOW", "Below")
local TIME_FORMATS = M.ValueTextList("CURRENT", "Remaining", "ELAPSED", "Elapsed", "ELAPSED_MAX", "Elapsed / Total",
    "CURRENT_MAX", "Remaining / Total")
-- The Fonts page list behind an entry that keeps following the castbar font.
local function TimeFontItems()
    local items = M.GlobalPage.FontValues(false)
    table.insert(items, 1, { value = "", text = "Use castbar font" })
    return items
end
-- The editor spec of these rows (Specs/MSUF_Menu2_Specs_CastbarGlobal.lua) lists the same choices.
Preview.TEXT_POSITIONS, Preview.TIME_FORMATS, Preview.TimeFontItems = TEXT_POSITIONS, TIME_FORMATS, TimeFontItems
local function ColorOptions(id)
    return {
        title = "Timer bar color", historySource = "menu:timer-color:" .. id, maxTargets = 1,
        historyLabel = M.TranslatedHistoryLabel(M.Format("%s: %s", M.Tr(Bars.Labels[id]), M.Tr("Bar color"))),
        getTargets = function()
            return { { label = "Bar color", getRGB = function()
                return Bars.Get(id, "r"), Bars.Get(id, "g"), Bars.Get(id, "b")
            end, setRGB = function(r, g, b) Bars.SetColor(id, r, g, b) Preview.Refresh() end } }
        end,
    }
end
function Preview.OpenColor(button, id)
    if Bars.IsAvailable(id) then return M.Widgets.OpenContextColors(button, ColorOptions(id)) end
end
