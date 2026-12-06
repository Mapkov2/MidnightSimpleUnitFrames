-- Additional timers: the editor's rows (Specs/MSUF_Menu2_Specs_CastbarGlobal.lua) and the preview chooser share one
-- selection. This file keeps the selection, the preview and the bar-color picker.
local _, MSUF = ...
local M, Bars = MSUF.MSUF2, MSUF.TimerBars
local Preview = {}
M.TimerBarPreview = Preview
local function SetSelection(id)
    M.castbarTimerSelection = id
    local preview = M.GlobalPage.ActiveCastbarPreview()
    if preview and preview.timerKind ~= id then
        preview.timerKind, preview.progress = id, 0
        if preview.layoutUnit == "timers" then preview:Refresh() end
    end
end
local function Select(id)
    if not Bars.IsAvailable(id) then return false end
    SetSelection(id)
    return true
end
Preview.Select = Select
-- A cold exact result names the tab before the host asks its section for the widget.
M.RegisterSearchTargetResolver("castbar-timers", function(pageKey, target)
    if pageKey ~= "opt_castbar" or not target or target.sectionId ~= "timer_bars" then return end
    local id = target.prepareKind == "menuTab" and target.prepareValue
    if not id and type(target.settingKey) == "string" then id = target.settingKey:match("^general%.castbarTimers%.([^.]+)%.") end
    if id then Select(id) end
end)
function Preview.Refresh(preview)
    local active = preview.layoutUnit == "timers"
    if preview.timerCanvas then Preview.RefreshPlacement(preview) end
    if not active then
        if preview.timerSample then preview.timerSample.frame:Hide() end
        return false
    end
    if preview.scene then preview.scene:Hide() end
    local id = preview.timerKind
    local sample = preview.timerSample
    if not sample then sample = Bars.CreateMenuPreview(preview.timerCanvas or preview.castRow, id) preview.timerSample = sample end
    Bars.RefreshMenuPreview(sample, id)
    if not preview.timerCanvas then
        sample.frame:SetScale(math.min(1, (preview.castRow:GetWidth() - 8) / math.max(1, sample.frame:GetWidth()),
            (preview.castRow:GetHeight() - 8) / math.max(1, sample.frame:GetHeight())))
    end
    for key, button in pairs(preview.timerButtons) do button:SetActive(key == id) end
    for key, button in pairs(preview.unitButtons) do button:SetActive(key == "timers") end
    Preview.Animate(preview)
    if preview.timerCanvas then Preview.LayoutEditorTimer(preview) end
    return true
end
function Preview.Animate(preview)
    local sample = preview.timerSample
    if not sample then return end
    sample.value = sample.maximum * math.max(0, 1 - (preview.progress or 0))
    Bars.Paint(sample, GetTime(), false)
end
local function Refresh()
    local entry = M.cache and M.cache.opt_castbar
    if entry then M.Refresh(entry.ctx) end
    local preview = M.GlobalPage.ActiveCastbarPreview()
    if preview and preview.layoutUnit == "timers" then preview:Refresh() end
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
            end, setRGB = function(r, g, b) Bars.SetColor(id, r, g, b) Refresh() end } }
        end,
    }
end
function Preview.OpenColor(button, id)
    if Bars.IsAvailable(id) then return M.Widgets.OpenContextColors(button, ColorOptions(id)) end
end
