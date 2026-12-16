local _, MSUF = ...
local M = MSUF.MSUF2
local T = M.Theme
local SharedUI = MSUF.UI

T.fontSizes = SharedUI.fontSizes
-- Settings text: field and checkbox labels plus visible values (dropdown
-- fields, numeric edits, steppers, segment choices). "control" is the MSUF
-- role; "settingCard" is the same size in the card weight that Suite setting
-- rows use. Edit Mode and gameplay read SharedUI.FontSize and stay at 13.
local SETTING_TEXT_SIZE = 14
T.SETTING_TEXT_SIZE = SETTING_TEXT_SIZE
T.SETTING_CARD_ROLE = "settingCard"
function T.FontSize(role, fallback)
    -- Menu-only readability floor; gameplay fonts keep their own sizing.
    if T.editorType and T.editorType[role] then return T.editorType[role] end
    if role == "micro" then return 11 end
    if role == "navigation" then return 14 end
    if role == "caption" or role == "supporting" then return 12 end
    if role == "control" or role == "settingCard" then return SETTING_TEXT_SIZE end
    return SharedUI.FontSize(role, fallback)
end
T.NormalizeFontSize = SharedUI.NormalizeFontSize
T.spacing = SharedUI.spacing
T.Space = SharedUI.Space
-- One height per control role (menu units). switch: the click target of a row's check box or pill switch (the
-- pill's track is drawn 20 high inside it); input: dropdown, segment, edit box and the steppers of a value field;
-- compact: tools on the preview side, in section headers, beside a row's title, under a customized row and in the lines of a
-- spell list; mini: steppers and glyph buttons of the preview bar and the gear beside a row's title; link: a reason link, a line
-- of small text that can be clicked. A - and + beside a value field are part of that field and as tall as it. Two sizes stand
-- apart, and their controls name them (_msuf2HeightRole): buttonHero, the entry actions of a head card (Profiles head, first
-- setup); toolbar, the page back and forward arrows of the status line, a 22 square around the chevron (the click target is larger).
T.controlHeights = { switch = 28, switchTrack = 20, switchList = 16, slider = 24, input = 26, inputCompact = 18, tab = 24,
    button = 24, buttonCompact = 20, buttonMini = 18, swatch = 18, link = 16, buttonHero = 32, toolbar = 22 }
-- The inspector's setting rows. A single-line row (switch, color, button) is one control line; a titled row is its title (one
-- text line) with its field fieldTop under the title's top. A row's content stands `pad` inside its frame, above and below, and
-- two frames stand `gap` apart, so the content of two rows is spacing.sm apart. inset: a row's x in its scroll area; indent: a
-- row under the switch that governs it; needs: the line of a reason link.
T.editorRow = { line = T.controlHeights.switch, text = 14, pad = T.spacing.optical, gap = T.spacing.xs, inset = T.spacing.xs,
    indent = T.spacing.sm, needs = T.controlHeights.link }
T.editorRow.fieldTop = T.editorRow.text + T.spacing.xs
T.editorRow.single = T.editorRow.line + 2 * T.editorRow.pad
T.editorRow.titled = T.editorRow.fieldTop + T.controlHeights.input + 2 * T.editorRow.pad

-- Menu2 theme and widget styling layer.
-- Owns reusable visual primitives, locale-aware labels, and skin helpers for the options UI.
-- Page modules should call this layer instead of restyling frames ad hoc.
T.collapseHintClickHideThreshold = T.collapseHintClickHideThreshold or 8
local ENGLISH_LOCALES = { enUS = true, enGB = true }
local LOCALE_ORDER = { "enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
local function ActiveLocale()
    return MSUF.GetEffectiveLocale()
end
-- The effective locale is immutable for the session (MSUF.SetLocale requires a
-- reload), so the English check is resolved once instead of per tracked key.
local activeLocaleIsEnglish
local localeKeyCount = 0
local MAX_TRACKED_LOCALE_KEYS = 8192 -- Diagnostics must not retain unlimited user/composed text.
local localeKeys = M.localeKeys or {}
M.localeKeys = localeKeys
local function TrackLocaleKey(key, translated)
    -- Locale coverage is collected while UI text is resolved. This gives diagnostics a cheap
    -- way to list missing translations without a separate scan of every page file.
    local keys = M.localeKeys
    if not keys then
        keys = {}
        M.localeKeys = keys
    end
    localeKeys = keys
    if keys[key] or localeKeyCount >= MAX_TRACKED_LOCALE_KEYS then return end
    localeKeyCount = localeKeyCount + 1
    keys[key] = true
    if activeLocaleIsEnglish == nil then
        activeLocaleIsEnglish = ENGLISH_LOCALES[ActiveLocale()] == true
    end
    if activeLocaleIsEnglish or translated then return end
    M.missingLocaleKeys = M.missingLocaleKeys or {}
    M.missingLocaleKeys[key] = true
end
function M.GetLocaleCoverage()
    local keys, missing = M.localeKeys or {}, M.missingLocaleKeys or {}
    local total, missingTotal, missingList = 0, 0, {}
    for key in pairs(keys) do total = total + 1 end
    for key in pairs(missing) do
        missingTotal = missingTotal + 1
        missingList[#missingList + 1] = key
    end
    table.sort(missingList)
    return total, missingTotal, missingList
end
local function Tr(text)
    if type(text) ~= "string" then return text end
    local translated = MSUF.Translate(text)
    if not localeKeys[text] and localeKeyCount < MAX_TRACKED_LOCALE_KEYS then
        TrackLocaleKey(text, translated ~= text)
    end
    return translated
end
M.Tr = Tr
local function ClientLocale()
    return GetLocale() or MSUF.CLIENT_LOCALE or "enUS"
end
local function IsSupportedLocale(locale)
    local supported = MSUF.SUPPORTED_LOCALES
    return type(locale) == "string" and supported[locale] == true
end
function M.GetLocaleDropdownValues()
    local names = MSUF.LOCALE_NAMES
    local values = {
        { value = "auto", text = "Follow Blizzard" },
    }
    for i = 1, #LOCALE_ORDER do
        local locale = LOCALE_ORDER[i]
        values[#values + 1] = { value = locale, text = names[locale] or locale, translate = false }
    end
    return values
end
function M.GetLocaleSelection()
    local g = M.GetGeneralDB()
    local selected = type(g) == "table" and g.menuLocale
    if IsSupportedLocale(selected) then return selected end
    return "auto"
end
function M.ResolveLocaleSelection(selection)
    if IsSupportedLocale(selection) then return selection end
    local locale = ClientLocale()
    if IsSupportedLocale(locale) then return locale end
    return "enUS"
end
function M.ShowLocaleReloadRequired()
    M.ShowPrompt("MSUF2_LOCALE_RELOAD_REQUIRED", {
        text = M.Tr("Menu language was changed. MSUF loads only one language per session, so a UI reload is required to apply it.\n\nReload now?"),
        accept = RELOADUI or RELOAD or M.Tr("Reload"),
        cancel = CANCEL or M.Tr("Not now"),
        onAccept = function() ReloadUI() end,
    })
    return true
end
function M.ApplyLocaleSelection(selection)
    local selected = selection or M.GetLocaleSelection()
    local locale = M.ResolveLocaleSelection(selected)
    local active, reloadRequired = MSUF.LOCALE, locale ~= MSUF.LOCALE
    active, reloadRequired = MSUF.SetLocale(locale)
    if selection ~= nil then
        if reloadRequired then
            M.ShowLocaleReloadRequired()
        else
            M.HidePrompt("MSUF2_LOCALE_RELOAD_REQUIRED")
        end
    end
    return active or MSUF.LOCALE, selected, reloadRequired
end
M.Format = function(text, ...)
    local translated = M.Tr(text)
    if select("#", ...) == 0 then return translated end
    return string.format(translated, ...)
end
