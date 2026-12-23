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
-- of small text that can be clicked. A - and + beside a value field are part of that field and as tall as it.
-- buttonHero is for head card actions (Profiles, first setup); toolbar is the height of the Back/Forward pill.
T.controlHeights = { switch = 28, switchTrack = 20, switchList = 16, slider = 24, input = 26, inputCompact = 18, tab = 24,
    button = 24, buttonCompact = 20, buttonMini = 18, swatch = 18, link = 16, buttonHero = 32, toolbar = 24 }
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
local LOCALE_ORDER = { "enUS", "enGB", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }
-- Bound diagnostics even for composed labels. The language is fixed until reload.
local MAX_TRACKED_LOCALE_KEYS = 8192
local localeKeys = M.localeKeys or {}
M.localeKeys = localeKeys
local localeKeyCount = 0
local activeLocaleIsEnglish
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
    -- Track each key once, but pick up translations supplied later by Suite.
    if localeKeys[text] or localeKeyCount >= MAX_TRACKED_LOCALE_KEYS then return MSUF.Translate(text) end
    local translated = MSUF.Translate(text)
    localeKeyCount = localeKeyCount + 1
    localeKeys[text] = true
    if translated ~= text then return translated end
    if activeLocaleIsEnglish == nil then
        local locale = MSUF.GetEffectiveLocale()
        activeLocaleIsEnglish = locale == "enUS" or locale == "enGB"
    end
    if not activeLocaleIsEnglish then
        local missing = M.missingLocaleKeys
        if not missing then
            missing = {}
            M.missingLocaleKeys = missing
        end
        missing[text] = true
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
    M.ShowReloadPrompt("MSUF2_LOCALE_RELOAD_REQUIRED",
        M.Tr("Menu language was changed. MSUF loads only one language per session, so a UI reload is required to apply it.\n\nReload now?"))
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
