local _, MSUF = ...
local M = MSUF.MSUF2
local H = MSUF.History
local KS = M.KeySet
local ApplyService = MSUF.ApplyService
local function WipeTable(t)
    for key in pairs(t) do t[key] = nil end
end
local HISTORY_LABEL_ACRONYMS = KS("MSUF", "UI", "HP", "NPC", "GCD", "RGB", "AOE", "PVP", "PVE", "XP", "ID")
local HISTORY_LABEL_WORDS = {
    MSUF2 = "MSUF",
    DASH = "Dashboard",
    CLASSPOWER = "Class resource",
    OOC = "Out of Combat",
    TOT = "Target of Target",
    GF = "Group",
    UF = "Unit Frame",
    BG = "Background",
}
local HISTORY_LABEL_OVERRIDES = {
    ["MSUF change"] = "Menu change",
    ["MSUF2 change"] = "Menu change",
    ["MSUF2 option"] = "Menu option",
}
local historyLabelCache = {}
local historyLabelCacheCount = 0
-- Labels a caller translated before it captured (a page reset names itself
-- "Reset %s" over the translated page title). The display path leaves them
-- alone: a second lookup would record the translation as a missing locale key.
local translatedHistoryLabels = {}
local translatedHistoryLabelCount = 0
function M.TranslatedHistoryLabel(label)
    if type(label) ~= "string" or label == "" or translatedHistoryLabels[label] then return label end
    if translatedHistoryLabelCount >= 300 then
        WipeTable(translatedHistoryLabels)
        translatedHistoryLabelCount = 0
    end
    translatedHistoryLabels[label] = true
    translatedHistoryLabelCount = translatedHistoryLabelCount + 1
    return label
end
-- The public label stays "<place>, <setting>: <value>". The strip also shows the transition
-- and the Undo tooltip reads it backwards. Resolve dynamic labels only when the step commits.
local STEP_LABEL = {}
STEP_LABEL.__index = STEP_LABEL
function STEP_LABEL:HistoryText()
    local value, old, details, reverseDetails
    if self.read then value, old, details, reverseDetails = self.read() end
    if value == nil then value = self.value end
    if old == nil then old = self.before end
    local name, place = self.setting, self.place()
    if place and place ~= "" and place ~= name then name = string.format("%s, %s", place, name) end
    local prefix = name .. ": "
    local label = M.TranslatedHistoryLabel(value ~= nil and value ~= "" and prefix .. tostring(value) or name)
    if old == nil or old == "" or value == nil or value == "" or tostring(old) == tostring(value) then
        return label, nil, reverseDetails and name or nil, details, reverseDetails
    end
    local left, right = tostring(old), tostring(value)
    return label, prefix .. left .. " -> " .. right, prefix .. right .. " -> " .. left, details, reverseDetails
end
function STEP_LABEL:__tostring()
    return (self:HistoryText())
end
function M.HistoryStepLabel(place, setting, value, read, before)
    return setmetatable({ place = place, setting = setting, value = value, read = read, before = before }, STEP_LABEL)
end
-- Both editors commit the frame dimensions as one step, including a two-axis reset.
function M.FrameSizeHistory(scope, label, changes, w, h)
    local function Value(width, height)
        local text
        if changes.width and changes.height then
            text = tostring(width) .. " × " .. tostring(height)
        else
            text = changes.width and width or height
        end
        return text and M.Format("%s px", text)
    end
    return M.HistoryStepLabel(function() return M.CopyPlan.Label(scope) end, label,
        Value(changes.width, changes.height), nil, Value(w, h))
end
local function HistoryLabelWord(word)
    local upper = word:upper()
    local mapped = HISTORY_LABEL_WORDS[upper]
    if mapped then return mapped end
    if HISTORY_LABEL_ACRONYMS[upper] then return upper end
    return word:sub(1, 1):upper() .. word:sub(2):lower()
end
-- token is one run of [%w_]; only machine-shaped runs (snake, camel, ALLCAPS,
-- or a label that is a bare key with no spaces at all) get rewritten.
local function HistoryLabelToken(token, forceWords)
    local machine = token:find("_", 1, true) ~= nil
        or token:find("%l%u") ~= nil
        or token:match("^%u[%u%d]+$") ~= nil
    if not (machine or forceWords) then return token end
    local spaced = token:gsub("_+", " "):gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2")
    local out
    for word in spaced:gmatch("%w+") do
        local piece = HistoryLabelWord(word)
        out = out and (out .. " " .. piece) or piece
    end
    return out or token
end
--- The label as the history surfaces show it: machine-shaped keys become
--- words, and the result is translated (a label built from translated pieces
--- stays as it is).
function M.HistoryDisplayLabel(label)
    local text = tostring(label or "")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return M.Tr("Menu change") end
    -- Built from shown pieces (a value the player typed among them): no key in it to turn into words.
    if translatedHistoryLabels[text] then return text end
    local cached = historyLabelCache[text]
    if cached then return cached end
    local out = HISTORY_LABEL_OVERRIDES[text]
    if not out then
        local body = text:gsub("^MSUF2?_+", "")
        if body == "" then body = text end
        local forceWords = body:find("%s") == nil
        out = body:gsub("[%w_]+", function(token) return HistoryLabelToken(token, forceWords) end)
        out = out:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
        if out == "" then out = text end
    end
    out = M.Tr(out)
    if historyLabelCacheCount > 300 then
        WipeTable(historyLabelCache)
        historyLabelCacheCount = 0
    end
    historyLabelCache[text] = out
    historyLabelCacheCount = historyLabelCacheCount + 1
    return out
end
-- translated = true: the text is a formatted, already translated message.
local function CommandFeedback(text, kind, seconds, translated)
    local fn = M.ShowStatusFeedback or M.ShowInlineFeedback
    if type(fn) == "function" then fn(text, kind or "info", seconds or 1.25, translated) end
end

-- Where a history area is edited; every other owner (Edit Mode, another addon's settings) reads "Other".
local AREA_LABELS = { general = "General", bars = "General", shortenNames = "General", auras3 = "Auras", classColors = "Colors",
    npcColors = "Colors", gameplay = "Gameplay", profileRouting = "Profiles" }
--- The names of M.GetHistorySessionAreas(): the frames in menu order, then the shared settings.
function M.HistoryAreaNames(areas)
    local names, seen, rest = {}, {}, {}
    for _, scope in ipairs(M.CopyPlan.Frames()) do
        local root = M.CopyPlan.IsGroup(scope) and "gf_" .. scope or scope
        if areas[root] then
            names[#names + 1], seen[root] = M.CopyPlan.Label(scope), true
        end
    end
    for root in pairs(areas) do
        local label = not seen[root] and M.Tr(AREA_LABELS[root] or "Other")
        if label and not seen[label] then
            rest[#rest + 1], seen[label] = label, true
        end
    end
    table.sort(rest)
    for _, label in ipairs(rest) do names[#names + 1] = label end
    return table.concat(names, ", ")
end

local handlers = {}
function handlers.RequestHistoryApply(method, ...)
    local legacy = method == "RequestUnitDomains" and "RequestUnitApply" or "RequestGeneralApply"
    if M[legacy] ~= H[legacy] then return true, M[legacy](...) end
    return true, M[method](...)
end
handlers.HistoryDisplayLabel = M.HistoryDisplayLabel
function handlers.NotifyHistoryChanged()
    if M.RefreshHistoryControls then M.RefreshHistoryControls() end
    if M.frame and M.frame.RefreshStatus then M.frame.RefreshStatus(M.frame) end
end
function handlers.ProfileChange()
    if M.historyControls then M.historyControls.resetNote = nil end
    if M.stopSliderDrag then M.stopSliderDrag(true) end
    M.CloseOutlineOverview()
    M.LayerOverview.CloseForProfileChange()
    if M.CopyDialog then M.CopyDialog.Close() end
    if not (M.frame and M.frame:IsShown()) then return end
    M.LooksPage.FollowProfile()
    M.RequestRefresh(nil, "profile-change")
end
function handlers.RepaintActivePage(reason)
    -- Open choices still reflect the profile from before the restore.
    if M.Widgets.IsDropdownOpen() then M.Widgets.CloseDropdown() end
    M.CloseOutlineOverview()
    if M.CopyDialog then M.CopyDialog.Close() end
    -- Undo and redo restore the profile in place, bypassing aura row setters.
    M.UnitEditorAuraRows.Invalidate()
    return M.RepaintPageAfterDataChange(M.activeKey, reason)
end
function handlers.ShowHistoryFeedback(label, change)
    if M.ShowHistoryFeedback then M.ShowHistoryFeedback(change or M.HistoryDisplayLabel(label), 2.0) end
end
function handlers.CommandFeedback(action, label, change)
    if action == "reset" then
        -- It stays in the strip until the next change; label and change carry the areas and the number of changes.
        local strip = M.historyControls
        if not strip then return end
        strip.resetNote = M.Format("Changes undone: %d (%s)", change, M.HistoryAreaNames(label))
        return M.RefreshHistoryControls()
    end
    local key = action == "undo" and "Undid %s" or "Redid %s"
    local text = M.Format(key, change or M.HistoryDisplayLabel(label))
    if M.ShowHistoryFeedback then return M.ShowHistoryFeedback(text, 1.4) end
    CommandFeedback(text, "info", 1.25, true)
end
function handlers.RefreshPlayerPowerSource()
    local preview = M._msuf2ClassPowerInlinePreview
    if preview and preview.Refresh then preview:Refresh() end
end
function handlers.RefreshUnitPreview(reason)
    MSUF.UFPreview.RequestRefresh(reason)
end
function handlers.ApplyMenuScale()
    if M.ApplyMenuFrameScale and M.frame then
        M.ApplyMenuFrameScale(M.frame)
    elseif M.GetEffectiveMenuScale and M.frame and M.frame.SetScale then
        local g = H.EnsureDB().general
        local scale = M.GetEffectiveMenuScale(g.slashMenuScale)
        if type(scale) == "number" then M.frame:SetScale(scale) end
    end
end
function handlers.ApplyLocaleSelection()
    M.ApplyLocaleSelection(M.GetLocaleSelection and M.GetLocaleSelection() or "auto")
end
local menuSetters = {
    hideAdvancedMenu = function() M.RefreshAdvancedNavVisibility() end,
    showNavigationIcons = function() M.RefreshNavIconVisibility() end,
    menuFontKey = function()
        M.Theme.ClearMenuFontCache()
        M.Theme.RefreshMenuFonts()
    end,
    menuBackgroundOpacity = function()
        if M.Theme.RefreshMenuBackgroundOpacity then M.Theme.RefreshMenuBackgroundOpacity() end
    end,
}
function handlers.CaptureMenuSettings(g)
    local values = {}
    for key in pairs(menuSetters) do values[key] = g[key] end
    values.fontKey = g.fontKey
    return values
end
function handlers.ResyncMenuSettings(before, g)
    if not before then return end
    for key, apply in pairs(menuSetters) do
        local linked = key == "menuFontKey" and g.menuFontKey == "GLOBAL" and before.fontKey ~= g.fontKey
        if before[key] ~= g[key] or linked then apply() end
    end
end
function handlers.CaptureGroupProviders()
    return M.GroupPage.FrameProviders()
end
function handlers.ResyncGroupProviders(before)
    M.GroupPage.PromptFrameProviderReload(before)
end
local function HistoryUIBridge(name, ...)
    local handler = handlers[name] or M[name]
    if handler then return handler(...) end
end
-- A history restore is a user action, also while closed: a language or group frame provider change it brings back
-- prompts for the reload at once, and a Gameplay step it restores reaches the runtime (History asks its bridge for
-- them whenever one is attached).
local function ClosedHistoryUIBridge(name, before)
    if name == "ApplyLocaleSelection" then return handlers.ApplyLocaleSelection() end
    if name == "CaptureGroupProviders" then return handlers.CaptureGroupProviders() end
    if name == "ResyncGroupProviders" then return handlers.ResyncGroupProviders(before) end
    if name == "ApplyGameplay" then return M.ApplyGameplay() end
end
H.AttachUI(ClosedHistoryUIBridge)
-- The core calls back into the menu only while its window is shown: OnShow
-- attaches both bridges, OnHide detaches them but for the reload prompts and
-- the Gameplay runtime apply. A history restore while closed cannot resync the
-- menu look, so the next show applies what changed meanwhile.
local closedMenuSettings
function M.AttachRuntimeUI(attached)
    local g, before = H.EnsureDB().general, closedMenuSettings
    M.AttachApplyUI(attached)
    H.AttachUI(attached and HistoryUIBridge or ClosedHistoryUIBridge)
    if not attached then
        -- A show that combat refused never attached: the look from the last real close stays the base.
        if before then return end
        closedMenuSettings = handlers.CaptureMenuSettings(g)
        closedMenuSettings.slashMenuScale = g.slashMenuScale
        return
    end
    closedMenuSettings = nil
    if not before then return end
    handlers.ResyncMenuSettings(before, g)
    if before.slashMenuScale ~= g.slashMenuScale then handlers.ApplyMenuScale() end
end
-- The core history surface the menu republishes on M under the same names.
for _, name in ipairs(M.WordList [[
    ApplyScopedFeatureRuntime BeginHistoryTransaction BeginPreparedHistory
    CancelHistorySurface CancelHistoryTransaction CaptureSetterOnlySettings
    CaptureHistory CheckpointHistory ClearHistory CommitHistoryTransaction CommitPreparedHistory
    DeferPreparedHistory EndHistorySession FlushApplyServiceNow FlushDeferredHistory GetHistoryState
    HistoryRetainedBytes IsHistoryCapturing IsHistoryTransactionActive PrepareHistoryChange
    RebaseHistoryForProfileChange Redo RegisterHistoryProvider RequestGeneralApply RequestGeneralDomains
    RequestUnitApply RequestUnitDomains ResetHistorySession GetHistorySessionAreas
    ResyncSetterOnlySettings RevertHistoryTransaction RunWithHistory StartHistorySession SyncExternalHistoryState Undo
    UnregisterHistoryProvider
]]) do M[name] = H[name] end
-- Preserve public request interception while normal writers stay typed.
function M.RequestUnitDomains(unit, reason, opts)
    if M.RequestUnitApply ~= H.RequestUnitApply then return M.RequestUnitApply(unit, reason, opts) end
    return H.RequestUnitDomains(unit, reason, opts)
end
function M.RequestGeneralDomains(reason, opts)
    if M.RequestGeneralApply ~= H.RequestGeneralApply then return M.RequestGeneralApply(reason, opts) end
    return H.RequestGeneralDomains(reason, opts)
end
-- Both surfaces retain the same stack tables, including across a late UI load.
H.GetHistoryState()
M.historyUndo, M.historyRedo = H.historyUndo, H.historyRedo
local function HistoryBusy() return H.IsHistoryCapturing() end
local function NormalizeHistoryUnit(unit) return ApplyService.NormalizeUnit(unit) end
function M.SetUnitValue(unit, key, value, reason, opts)
    if M.BlockCombatAction() then return false end
    if not NormalizeHistoryUnit(unit) then return false end
    if not HistoryBusy() then
        return M.CaptureHistory(tostring(key), "unit:" .. tostring(unit) .. ":" .. tostring(key), function()
            return M.SetUnitValue(unit, key, value, reason, opts)
        end, NormalizeHistoryUnit(unit))
    end
    local conf = M.GetUnitDB(unit)
    if not conf then return false end
    local sameValue = conf[key] == value
    if not sameValue then conf[key] = value end
    local directTextChanged = M.SyncDirectTextOffsets(conf, key)
    if sameValue and not directTextChanged then return false end
    M.RequestUnitDomains(unit, reason or ("MSUF2_" .. tostring(key)), opts)
    return true
end
function M.SetGeneralValue(key, value, reason, opts)
    if M.BlockCombatAction() then return false end
    if not HistoryBusy() then
        return M.CaptureHistory(tostring(key), "general:" .. tostring(key), function()
            return M.SetGeneralValue(key, value, reason, opts)
        end, "general")
    end
    local g = M.GetGeneralDB()
    if g[key] == value then return false end
    g[key] = value
    if key == "menuLocale" then
        if M.ApplyLocaleSelection then M.ApplyLocaleSelection(value) end
        if opts and opts.noRuntime == true then return true end
    end
    M.RequestGeneralDomains(reason or ("MSUF2_" .. tostring(key)), opts)
    return true
end
