local _, MSUF = ...
MSUF = MSUF or {}
local FILE = "Shell/Menu2/Public/MSUF_Menu2_Profiles.lua"
local PixelLayoutRegion = MSUF.Require("MSUF_PixelLayoutRegion", FILE)
local M = MSUF.MSUF2 or {}
MSUF.MSUF2 = M
-- Core functions this page calls by their global names: required here at
-- load; click handlers resolve the rest through MSUF.Require when they run.
M.RequireGlobals(FILE, {
    "MSUF_GetAllProfiles",
    "MSUF_ShowReloadRecommendedPopup",
    "MSUF_ExportSelectionToString",
    "MSUF_IsSpecAutoSwitchEnabled",
    "MSUF_GetSpecProfile",
    "MSUF_ImportFromString",
    "MSUF_ImportIntoNewProfile",
})
-- The refresh closures and value getters below reach these on every page refresh: resolved once here.
local GetAllProfiles = MSUF.Require("MSUF_GetAllProfiles", FILE)
local IsSpecAutoSwitchEnabled = MSUF.Require("MSUF_IsSpecAutoSwitchEnabled", FILE)
local GetSpecProfile = MSUF.Require("MSUF_GetSpecProfile", FILE)
local GetDefaultProfileForNewCharacters = MSUF.Require("MSUF_GetDefaultProfileForNewCharacters", FILE)

-- Advanced Profiles page.
-- Builds profile copy/import/export/spec-switch controls and Wago import affordances.
-- Actual profile mutation stays in State/MSUF_Profiles.lua and import helpers.
local W = M.Widgets
local AP = M.AdvancedPage or {}
local T = M.Theme
local floor = math.floor
local max = math.max
local min = math.min
local G, SetValue, ControlMeta = AP.G, AP.SetValue, AP.ControlMeta
local function RegisterControl(widget, ...)
    AP.RegisterControl(widget, ...)
    local declaration = widget._msuf2ControlSchema
    M.ControlSchema.Owned(widget, "profiles", "profiles")
    if declaration then
        local current = widget._msuf2ControlSchema
        current.get, current.set = current.get or declaration.get, current.set or declaration.set
        current.action = current.action or declaration.action
    end
end
local PROFILE_SETTING_BY_PATH = {
    ["specialization.auto_switch.enabled"] = "profiles.specAutoSwitch",
}
local PROFILE_ACTION_BY_PATH = {
    ["active_profile.select"] = "switch_profile",
    ["profile.create"] = "create_profile",
    ["profile.copy_current"] = "copy_profile",
    ["profile.reset_current"] = "reset_profile",
    ["profile.delete_current"] = "delete_profile",
    ["export.generate"] = "export_profile",
    ["import.execute"] = "import_profile_string",
    ["profiles.browse_wago"] = "copy_wago_profiles_link",
    ["new_character.default_profile"] = "set_new_character_profile",
}
local PROFILE_ACTION_INPUT_BY_PATH = {
    ["active_profile.select"] = "name",
    ["new_character.default_profile"] = "name",
    ["profile.create"] = "name",
    ["profile.copy_current"] = "name",
    ["import.execute"] = "value",
}
local function ProfilesMeta(path, classification, exact)
    local resolved = M.Assign({}, exact)
    resolved.settingKey = resolved.settingKey or PROFILE_SETTING_BY_PATH[path]
    resolved.actionKey = resolved.actionKey or PROFILE_ACTION_BY_PATH[path]
    resolved.actionInputArg = resolved.actionInputArg or PROFILE_ACTION_INPUT_BY_PATH[path]
    if path == "profile.delete_current" and resolved.actionFixedArgs == nil then
        resolved.actionFixedArgs = { name = { context = "activeProfile" } }
    end
    if path == "specialization.auto_switch.enabled" then
        resolved.setting = M.ControlSchema.Record({ "MSUF_GlobalDB.char.{character}.specAutoSwitch", "MSUF_GlobalDB.char.{character}.activeProfile" })
    elseif resolved.actionKey == "set_spec_profile" then
        resolved.setting = M.ControlSchema.Record({ "MSUF_GlobalDB.char.{character}.specProfileMap.{spec}", "MSUF_GlobalDB.char.{character}.activeProfile" })
    end
    if path == "import.review" then
        resolved.schemaEphemeralReason = "Builds an import review draft; only the separate Apply action writes profile settings."
    elseif path == "profiles.back_to_setup" then
        resolved.schemaEphemeralReason = "Returns to the unitframe setup without changing the profile."
    end
    return ControlMeta("profiles", "advanced", path, classification, resolved)
end
local function ModulesMeta(path, classification, exact)
    local resolved = M.Assign({}, exact)
    if path == "style.enabled" then resolved.settingKey = resolved.settingKey or "general.styleEnabled" end
    return ControlMeta("modules", "advanced", path, classification, resolved)
end
-- The page's bound rows declare through Schema.Bind; the metadata names the ID and the setting or action key.
local function BindProfileControl(ctx, widget, kind, label, get, set, meta, scope, commitOnBlur)
    return M.ControlSchema.Bind(ctx, widget, { id = meta.controlId, kind = kind, labelKey = label,
        scope = scope or "profiles", applyDomain = "profiles", settingPath = meta.settingKey, meta = meta,
        get = get, customSetReason = "Operates profile/account storage or the draft, selection and import/export editor state.", set = set,
            commitOnBlur = commitOnBlur })
end
local MoveWidget = W.MoveWidget or AP.MoveWidget
local Tr = M.TranslateText or M.Tr
local VT = M.ValueTextList
local WAGO_PROFILES_URL = "https://wago.io/search/imports/wow/msuf"
local Trim = M.TrimText
local function SuiteProfiles()
    return MSUF.SuiteLink.Profiles()
end
local function SuiteExportAvailable()
    local profiles = SuiteProfiles()
    return profiles and type(profiles.Available) == "function" and profiles.Available() == true
end
local CORE_EXPORT_TYPES = VT("unitframe", "Unit frames", "castbar", "Castbars", "colors", "Colors",
    "gameplay", "Gameplay", "groupframe", "Group frames", "unitselection", "Selected unit frames")
local function ProfileExportValues()
    local values = {}
    if SuiteExportAvailable() then
        values[#values + 1] = { value = "suite_all", text = "Full profile (MSUF + Suite)" }
        local skinReady = MSUF.SuiteLink.SkinAddOnEnabled()
        -- Suite rows are translated here (one format key), so the picker shows them as is.
        values[#values + 1] = { value = "suite_module:skin", text = M.Format("Suite module: %s", Tr("Skinning")),
            translate = false, disabled = not skinReady, searchText = "Skinning" }
        values[#values + 1] = { value = "all", text = "MSUF only - full profile" }
        for _, module in ipairs(MSUF.SuiteLink.ProfileModules()) do
            values[#values + 1] = { value = "suite_module:" .. module.id,
                text = M.Format("Suite module: %s", Tr(module.title)), translate = false, searchText = module.title }
        end
    else
        values[#values + 1] = { value = "all", text = "Full profile" }
    end
    for _, item in ipairs(CORE_EXPORT_TYPES) do
        values[#values + 1] = item
    end
    return values
end
-- The saved kind, or the first one offered while its Suite part is off.
local function ExportKind()
    local saved = M.profileExportKind
    if saved == "all" then return saved end
    for _, item in ipairs(CORE_EXPORT_TYPES) do
        if saved == item.value then return saved end
    end
    if not SuiteExportAvailable() then return "all" end
    local id = type(saved) == "string" and saved:match("^suite_module:(.+)$")
    if id == "skin" then
        if MSUF.SuiteLink.SkinAddOnEnabled() then return saved end
    elseif id and MSUF.SuiteLink.ModuleTitle(id) then return saved end
    return "suite_all"
end
local function SuiteExport(kind)
    local profiles = SuiteProfiles()
    if not profiles then return nil, "MSUF Suite is not available" end
    if kind == "suite_all" then return profiles.Export() end
    return profiles.ExportModule(kind:sub(14))
end
local function SuiteImportKind(text)
    if type(text) ~= "string" then return nil end
    if text:match("^%s*MSUFS[123]:") then return "full" end
    if text:match("^%s*MSUFM2:") or text:match("^%s*MSKIN1:") then return "module" end
end
local function UpdateLegacyRetailSource(state, text)
    local toggle = state.legacyRetail
    if not toggle then return end
    local enabled = not SuiteImportKind(text or state.blob:GetText())
    if not enabled then
        state.legacyRetailSource = nil
        toggle:SetChecked(false)
    end
    if state.legacyRetailEnabled ~= enabled then
        state.legacyRetailEnabled = enabled
        toggle:SetEnabled(enabled)
    end
end
-- The unassigned row of a profile picker. No profile can be named "" (every
-- name entry point refuses it), so a real profile named "None" keeps its row.
local NO_PROFILE = ""
local function ProfileValues(includeNone)
    local values = {}
    if includeNone then values[#values + 1] = { value = NO_PROFILE, text = "None" } end
    local list = GetAllProfiles() or { "Default" }
    -- Names are typed by the user and shown as typed, never translated.
    for i = 1, #list do values[#values + 1] = { value = list[i], text = list[i], translate = false } end
    return values
end
-- WoW Forever binds profiles to Blizzard's two talent groups, keyed 1 and 2 by
-- State/MSUF_Profiles.lua, because every class has a single specialization there.
-- The rows reuse Blizzard's own Camelot talent-frame tab labels. Without them, or
-- without the group API, the page keeps its empty state.
local IS_FOREVER = MSUF.Client.IsForever == true
local function GetSpecMeta()
    if IS_FOREVER then
        local primary, secondary = DUAL_SPEC_PRIMARY, DUAL_SPEC_SECONDARY
        local specInfo = C_SpecializationInfo
        if type(primary) ~= "string" or primary == "" or type(secondary) ~= "string" or secondary == ""
            or type(specInfo) ~= "table" or type(specInfo.GetActiveSpecGroup) ~= "function" then
            return {}
        end
        return { { id = 1, name = primary }, { id = 2, name = secondary } }
    end
    local specialization = MSUF.Specialization
    local n = specialization.GetNumSpecializations and specialization.GetNumSpecializations() or 0
    local out = {}
    for i = 1, n do
        if specialization.GetSpecializationInfo then
            local specID, specName = specialization.GetSpecializationInfo(i)
            if type(specID) == "number" and type(specName) == "string" then out[#out + 1] = { id = specID, name = specName } end
        end
    end
    return out
end
M.GetProfileSpecializations = GetSpecMeta
local function RefreshAfterProfileChange(ctx)
    M.GetGeneralDB()._fontScopeKey = nil
    if M.frame and M.frame.RefreshStatus then M.frame:RefreshStatus() end
    if M.RequestRefresh then M.RequestRefresh(ctx, "profiles-change") elseif M.Refresh then M.Refresh(ctx) end
end
-- The picker, the header badge and Export all show the same kind.
local function SetExportKind(ctx, kind)
    M.SetMenuStateValue("profileExportKind", kind)
    M.RequestRefresh(ctx, "profiles-export-kind")
end
local function ActiveProfileName() return MSUF_ActiveProfile or "Default" end

local function ClearProfileHistory() if M.ClearHistory then M.ClearHistory() end end
--- message is an English key, or a format key followed by its arguments; it is
--- translated exactly once here (the status line gets the translated text).
local function PrintProfileMessage(color, message, ...)
    message = M.Format(tostring(message or ""), ...)
    local danger = tostring(color or ""):find("ff0000", 1, true) ~= nil
    if M.ShowStatusFeedback then
        M.ShowStatusFeedback(message, danger and "danger" or "info", danger and 2.0 or 1.7, true)
    end
    -- The chat copy in the shared tones: a red caller is an error, every other line is information.
    MSUF.Chat(danger and "error" or "info", message)
end
-- M.BlockCombatAction (MSUF_Menu2_Bindings.lua) loads before every page.
local function BlockCombatAction()
    return M.BlockCombatAction() and true or false
end
local function StyleProfileInput(editBox, width, height, multiline)
    if not editBox then return editBox end
    local w = tonumber(width) or (editBox.GetWidth and editBox:GetWidth()) or 260
    local h = tonumber(height) or (editBox.GetHeight and editBox:GetHeight()) or 22
    editBox:SetSize(w, h)
    if editBox.SetMultiLine then editBox:SetMultiLine(multiline and true or false) end
    if editBox.SetJustifyV then editBox:SetJustifyV(multiline and "TOP" or "MIDDLE") end
    if editBox.SetTextInsets then
        local inset = multiline and 8 or 1
        editBox:SetTextInsets(8, 8, inset, inset)
    end
    if editBox._msuf2Title then
        editBox._msuf2Title:SetWidth(w)
        editBox._msuf2Title:SetTextColor(T.colors.text[1], T.colors.text[2], T.colors.text[3], 1)
    end
    if editBox._msuf2PaintEditBox then editBox:_msuf2PaintEditBox(false) end
    return editBox
end
local function CreateProfileProgress(parent)
    local progress = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    progress:Hide()
    progress:SetHeight(46)
    local panel = T.Panel(progress, nil, T.colors.coreShadow, T.colors.borderSoft)
    panel:SetAllPoints(progress)
    progress.panel = panel
    progress.spinner = CreateFrame("Frame", nil, progress, "SpinnerTemplate")
    progress.spinner:SetSize(30, 30)
    progress.spinner:SetPoint("LEFT", progress, "LEFT", 8, 0)
    progress.spinner:SetFrameLevel(panel:GetFrameLevel() + 1)
    progress.label = T.Font(panel, "GameFontHighlightSmall", "", T.colors.text)
    progress.label:SetPoint("TOPLEFT", progress, "TOPLEFT", 46, -8)
    progress.label:SetPoint("TOPRIGHT", progress, "TOPRIGHT", -10, -8)
    progress.label:SetJustifyH("LEFT")
    progress.bar = PixelLayoutRegion(CreateFrame("StatusBar", nil, panel))
    progress.bar:SetPoint("BOTTOMLEFT", progress, "BOTTOMLEFT", 46, 9)
    progress.bar:SetPoint("BOTTOMRIGHT", progress, "BOTTOMRIGHT", -10, 9)
    progress.bar:SetHeight(7)
    progress.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    local color = T.colors.accent
    progress.bar:SetStatusBarColor(color[1], color[2], color[3])
    return progress
end

local ImportUI = {}
local PasteInput = {}
local Secret = MSUF.Util.IsSecret
local SAMPLE_SIZE, NATIVE_BYTES, BATCH_SIZE = 64, 128, 8192
local PASTE_FEEDBACK_SECONDS = 0.35

function PasteInput.Busy(state)
    return state.pasteInput and state.pasteInput.batch ~= nil
end

function PasteInput.Changed(state, text)
    if text == state.observedText then return end
    state.observedText = text
    PasteInput.ShowQuickStatus(state.pasteInput, text)
    state.legacyRetailSource = false
    if state.legacyRetail then state.legacyRetail:SetChecked(false) end
    UpdateLegacyRetailSource(state, text)
    ImportUI.InputChanged(state, text)
    M.ProfileWorkbenchUI.ImportChanged(text)
end

function PasteInput.TextChanged(state, userInput)
    local input, box = state.pasteInput, state.blob
    if input then
        input.sampleCount = 0
        if input.batch and PasteInput.BeginBatch(input) then return end
    end
    local text = box:GetText()
    if Secret(text) then return end
    text = text or ""
    if userInput or (box:HasFocus() and not box._msuf2SkipBlurCommit) then
        local previous = M.profileImportString or ""
        M.profileImportString = text
        if text ~= previous then PasteInput.Receive(input, previous, text) end
    end
    PasteInput.Changed(state, text)
end

-- OnChar is synchronous. Only limit layout after the box itself proves that
-- the incoming text replaces the entire draft. Selection edits stay native.
function PasteInput.Char(input, char)
    local batch = input.batch
    if batch then
        if batch.busy or batch.invalid then return end
        local n = batch.count + 1
        if n > batch.limit or Secret(char) then
            batch.invalid = true
            return
        end
        batch.chars[n] = char
        batch.count = n
        return
    end
    local n = input.sampleCount + 1
    if n > SAMPLE_SIZE then return end
    if Secret(char) then
        input.sampleCount = SAMPLE_SIZE
        return
    end
    input.sample[n], input.sampleCount = char, n
    if n ~= SAMPLE_SIZE then return end
    local box = input.editBox
    local prefix = box:GetText()
    if Secret(prefix) or not prefix or #prefix ~= n or prefix ~= table.concat(input.sample) then return end
    local limit = box:GetMaxLetters()
    local bytes = box:GetMaxBytes()
    if limit <= NATIVE_BYTES or bytes > 0 and bytes <= NATIVE_BYTES then return end
    input.batch = { chars = input.sample, count = n, limit = limit, maxBytes = bytes, parts = {}, first = 1 }
    input.sample = {}
    box:SetMaxBytes(NATIVE_BYTES)
    -- An identical native prefix may not produce OnTextChanged.
    PasteInput.Queue(input)
end

function PasteInput.RestoreLimit(input)
    local batch = input.batch
    if batch.maxBytes then
        local bytes = batch.maxBytes
        batch.maxBytes = nil
        input.editBox:SetMaxBytes(bytes)
    end
end

function PasteInput.Lock(input, busy)
    local state = input.state
    input.batch.busy = busy
    state.import:SetEnabled(not busy)
    state.export:SetEnabled(not busy)
    state.reviewImport:SetEnabled(not busy and M.profileImportCreateNew ~= true)
    input.quickToggle:SetEnabled(not busy)
    input.editBox:SetEnabled(not busy)
end

-- Keep the previous complete draft authoritative through blur, refresh and
-- cancellation. A prefix is never sent to review, import or the shared draft.
function PasteInput.EndBatch(input, text)
    local batch, box = input.batch, input.editBox
    PasteInput.RestoreLimit(input)
    local draft = M.profileImportString or ""
    local value = text or draft
    batch.writing = true
    box:SetText(value)
    local actual = box:GetText()
    if Secret(actual) or actual ~= value then
        box:SetText(draft)
        text = nil
        batch.invalid = true
    end
    if batch.busy then PasteInput.Lock(input, false) end
    input.batch, input.sampleCount = nil, 0
    if text then
        M.profileImportString = text
        PasteInput.Changed(input.state, text)
    elseif batch.invalid then
        PrintProfileMessage("|cffff0000", "Could not paste the complete profile. The previous text was kept.")
    end
end

function PasteInput.BeginBatch(input)
    local batch = input.batch
    if batch.busy or batch.writing then return true end
    PasteInput.RestoreLimit(input)
    input.sampleCount = 0
    local text = input.editBox:GetText()
    if Secret(text) then
        batch.invalid = true
    elseif not batch.invalid and batch.count < NATIVE_BYTES and text == table.concat(batch.chars) then
        input.batch = nil
        return false
    elseif not batch.invalid then
        -- A client which stopped sending OnChar at its byte limit cannot
        -- distinguish a complete paste from a truncated one. Fail closed.
        batch.invalid = batch.count <= NATIVE_BYTES or #text > batch.count
            or text ~= table.concat(batch.chars, "", 1, #text)
    end
    ImportUI.Stop(input.state)
    M.ProfileWorkbenchUI.ImportChanged(nil)
    PasteInput.Lock(input, true)
    PasteInput.Show(input, 0)
    input.receiving, input.waitForPaint = true, true
    return true
end

function PasteInput.Assemble(input)
    local batch = input.batch
    if batch.invalid then
        PasteInput.Stop(input)
        return
    end
    local last = min(batch.count, batch.first + BATCH_SIZE - 1)
    local parts = batch.parts
    parts[#parts + 1] = table.concat(batch.chars, "", batch.first, last)
    if last < batch.count then
        batch.first = last + 1
        input.progress.bar:SetValue(2 * last / batch.count)
        PasteInput.Queue(input)
        return
    end
    local text = table.concat(parts)
    -- Suite bundles use real line breaks. Never reconstruct missing separators.
    if SuiteImportKind(text) == "full" and not text:find("\n", 1, true) then
        batch.invalid = true
        PasteInput.Stop(input)
        return
    end
    PasteInput.EndBatch(input, text)
    PasteInput.Queue(input)
end

function PasteInput.Release(input)
    if PasteInput.active == input and not input.armed and not input.scrollTask and not input.hideTask then
        PasteInput.active = nil
    end
end

function PasteInput.Stop(input)
    if not input then return end
    if input.scrollTask then input.scrollTask:Cancel() end
    if input.hideTask then input.hideTask:Cancel() end
    input.scrollTask, input.hideTask, input.armed = nil, nil, nil
    if input.batch then PasteInput.EndBatch(input) end
    input.sampleCount = 0
    input.cursorTop, input.cursorHeight, input.receiving, input.waitForPaint = nil, nil, nil, nil
    input.progress:Hide()
    PasteInput.Release(input)
end

function PasteInput.ScrollToCursor(input)
    local top, height = input.cursorTop, input.cursorHeight
    input.cursorTop, input.cursorHeight = nil, nil
    if not top then return end
    local scroll = input.scroll
    local viewH = scroll:GetHeight()
    if viewH <= 0 then return end
    local offset, bottom = scroll:GetVerticalScroll(), top + height
    if top < offset then
        scroll:SetVerticalScroll(top)
    elseif bottom > offset + viewH then
        scroll:SetVerticalScroll(bottom - viewH)
    end
end

function PasteInput.Flush(input)
    input.scrollTask = nil
    if not input.host:IsVisible() then PasteInput.Stop(input) return end
    if input.batch and not input.batch.busy then
        if not PasteInput.BeginBatch(input) then PasteInput.TextChanged(input.state, true) end
    end
    if input.waitForPaint then
        input.waitForPaint = nil
        PasteInput.Queue(input)
        return
    end
    if input.batch then return PasteInput.Assemble(input) end
    PasteInput.ScrollToCursor(input)
    if input.receiving then
        input.receiving = nil
        input.progress.bar:SetValue(2)
        input.hideTask = M.MenuRuntime:Schedule(PASTE_FEEDBACK_SECONDS, input.hide, "profile-paste-feedback")
        if not input.hideTask then input.progress:Hide() end
    end
    PasteInput.Release(input)
end

function PasteInput.Queue(input)
    if input.scrollTask then return end
    input.scrollTask = M.MenuRuntime:Schedule(0, input.flush, "profile-paste-scroll")
    if input.scrollTask then
        PasteInput.active = input
    else
        PasteInput.Stop(input)
    end
end

-- The client owns the paste. A modifier can arrive a frame before V, while
-- OnTextChanged can arrive only after the entire clipboard has been inserted.
-- Prime just the ring. Do not claim a paste for Ctrl+A or Ctrl+C.
function PasteInput.Disarm(input)
    if not input.armed then return end
    input.armed = nil
    input.progress:Hide()
    PasteInput.Release(input)
end

function PasteInput.Show(input, value)
    if input.hideTask then input.hideTask:Cancel() end
    input.hideTask, input.armed = nil, nil
    local progress = input.progress
    if not progress.panel:IsShown() then progress.panel:Show() end
    progress.bar:SetValue(value)
    progress:Show()
    PasteInput.active = input
end

function PasteInput.KeyDown(input, key)
    if input.receiving or not input.host:IsVisible() then return end
    if key == "LCTRL" or key == "RCTRL" or key == "LMETA" or key == "RMETA" then
        if input.progress:IsShown() then return end
        input.armed = true
        PasteInput.active = input
        input.progress.panel:Hide()
        input.progress:Show()
    elseif (key == "V" and (input.armed or IsControlKeyDown())) or (key == "INSERT" and IsShiftKeyDown()) then
        PasteInput.Show(input, 0)
        -- Covers an empty clipboard, unchanged contents or a rejected paste.
        input.hideTask = M.MenuRuntime:Schedule(PASTE_FEEDBACK_SECONDS, input.hide, "profile-paste-feedback")
        if not input.hideTask then input.hide() end
    else
        PasteInput.Disarm(input)
    end
end

function PasteInput.Receive(input, previous, text)
    local delta = math.abs(#text - #previous)
    -- Bulk insertion can arrive without a key event. A single UTF-8 letter
    -- can change the byte length by up to four.
    if #text < 32 or (delta > 0 and delta <= 4) or not input or not input.host:IsVisible() then return end
    input.receiving, input.waitForPaint = true, true
    PasteInput.Show(input, 1)
    PasteInput.Queue(input)
end

function PasteInput.ShowQuickStatus(input, text)
    if not input or not input.quick then return end
    local bytes = #text
    if bytes == input.quickBytes then return end
    input.quickBytes = bytes
    local label = bytes > 0 and M.Format("%d bytes ready. Click here to replace the string.", bytes)
        or M.Tr("Click here, then press Ctrl+V to paste a profile string.")
    T.SetTranslatedText(input.quickLabel, label)
end

function PasteInput.FocusQuick(input)
    local editBox = input.editBox
    editBox:SetFocus()
    if not editBox:HasFocus() then
        if MSUF.Util.InCombat() then return end
        PasteInput.SetQuick(input, false)
        editBox:SetFocus()
    end
    if editBox:HasFocus() and editBox:GetText() ~= "" then editBox:HighlightText() end
end

function PasteInput.SetQuick(input, quick)
    PasteInput.Stop(input)
    local editBox, scroll, host = input.editBox, input.scroll, input.host
    if editBox:HasFocus() then editBox:ClearFocus() end
    input.quick = quick
    if quick then
        if not input.blank then
            input.blank = CreateFrame("Frame", nil, scroll)
            input.blank:SetSize(1, 1)
            input.blank:SetPoint("TOPLEFT", scroll, "TOPLEFT")
            input.quickLabel = T.Font(host, "GameFontHighlightSmall", "", T.colors.text)
            input.quickLabel:SetPoint("LEFT", host, "LEFT", 16, 0)
            input.quickLabel:SetPoint("RIGHT", host, "RIGHT", -16, 0)
            input.quickLabel:SetJustifyH("CENTER")
            input.quickLabel:SetWordWrap(true)
        end
        -- Keep the same native multiline buffer and its input settings. Only
        -- the presentation and scroll ownership change before Ctrl+V.
        input.alpha, input.mouseEnabled = editBox:GetAlpha(), editBox:IsMouseEnabled()
        input.wheelEnabled = editBox:GetScript("OnMouseWheel") ~= nil
        scroll:Hide()
        scroll:SetScrollChild(input.blank)
        editBox:SetParent(host)
        editBox:ClearAllPoints()
        -- Native EditBox selection can still draw at zero alpha.
        editBox:SetPoint("TOPLEFT", UIParent, "BOTTOMRIGHT", 32, -32)
        editBox:SetAlpha(0)
        editBox:EnableMouse(false)
        editBox:EnableMouseWheel(false)
        host:EnableMouse(true)
        input.quickBytes = nil
        PasteInput.ShowQuickStatus(input, editBox:GetText() or "")
        input.quickLabel:Show()
    else
        host:EnableMouse(false)
        input.quickLabel:Hide()
        editBox:SetParent(scroll)
        editBox:ClearAllPoints()
        editBox:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
        scroll:SetScrollChild(editBox)
        editBox:SetAlpha(input.alpha)
        editBox:EnableMouse(input.mouseEnabled)
        editBox:EnableMouseWheel(input.wheelEnabled)
        scroll:Show()
    end
    input.quickToggle:SetChecked(quick)
end

function PasteInput.Attach(editBox, scroll, host)
    local progress = CreateProfileProgress(host)
    progress:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 8, 6)
    progress:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -26, 6)
    progress:SetFrameLevel(scroll:GetFrameLevel() + 3)
    progress.bar:SetMinMaxValues(0, 2)
    T.SetTranslatedText(progress.label, M.Tr("Updating profile string..."))
    local input = { host = host, scroll = scroll, progress = progress, editBox = editBox, sample = {}, sampleCount = 0 }
    input.flush = function() PasteInput.Flush(input) end
    input.hide = function()
        input.hideTask = nil
        progress:Hide()
        PasteInput.Release(input)
    end
    editBox:SetScript("OnChar", function(_, char) PasteInput.Char(input, char) end)
    local function Disarm() PasteInput.Disarm(input) end
    editBox:HookScript("OnKeyDown", function(_, key) PasteInput.KeyDown(input, key) end)
    editBox:HookScript("OnKeyUp", Disarm)
    editBox:HookScript("OnEditFocusLost", Disarm)
    host:HookScript("OnHide", function() PasteInput.Stop(input) end)
    host:SetScript("OnMouseDown", function(_, button)
        if input.quick and button == "LeftButton" then PasteInput.FocusQuick(input) end
    end)
    editBox:SetScript("OnCursorChanged", function(_, _, cursorY, _, cursorH)
        if input.quick or (input.batch and not input.batch.writing) or (not input.scrollTask and not host:IsVisible()) then return end
        input.cursorTop, input.cursorHeight = -(tonumber(cursorY) or 0), tonumber(cursorH) or 0
        if not input.scrollTask then PasteInput.Queue(input) end
    end)
    return input
end

M.MenuRuntime:SetQuiesceSettler("profile-paste", function() PasteInput.Stop(PasteInput.active) end)

-- A multiline EditBox never clips its own text: once the export string outgrows the box,
-- the overflow paints across the whole menu. Host the box in a ScrollFrame (which clips)
-- and hang the skin on a static host frame so the visuals do not scroll with the text.
-- The host is a flat panel: the superellipse pill skin degenerates into a giant ellipse
-- at input heights this large.
local function WrapMultilineProfileInput(editBox, card, x, y, width, height)
    local shadow = T.colors.coreShadow or { 0.006, 0.016, 0.032 }
    local host = T.Panel(card, nil, { shadow[1], shadow[2], shadow[3], 0.96 }, T.colors.borderSoft)
    host:SetPoint("TOPLEFT", card, "TOPLEFT", x, y)
    host:SetSize(width, height)
    local scroll = PixelLayoutRegion(CreateFrame("ScrollFrame", nil, host))
    scroll:SetPoint("TOPLEFT", host, "TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -26, 8)
    StyleProfileInput(editBox, max(160, width - 34), height - 16, true)
    editBox:SetParent(scroll)
    editBox:ClearAllPoints()
    editBox:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
    scroll:SetScrollChild(editBox)
    -- The box's own skin textures would scroll with the text; the host draws the box now.
    if editBox._msuf2EditBg then editBox._msuf2EditBg:Hide() end
    if editBox._msuf2EditEdges then
        for i = 1, #editBox._msuf2EditEdges do editBox._msuf2EditEdges[i]:Hide() end
    end
    if editBox._msuf2Bg then editBox._msuf2Bg:Hide() end
    local function PaintHostBorder(color, alpha)
        if host.SetBackdropBorderColor then
            host:SetBackdropBorderColor(color[1], color[2], color[3], alpha or color[4] or 1)
        end
    end
    editBox:HookScript("OnEditFocusGained", function() PaintHostBorder(T.colors.accent, 0.95) end)
    editBox:HookScript("OnEditFocusLost", function() PaintHostBorder(T.colors.borderSoft) end)
    if T.StyleScrollFrame then T.StyleScrollFrame(scroll, host) end
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function()
        editBox:SetFocus()
        if editBox.GetNumLetters then editBox:SetCursorPosition(editBox:GetNumLetters()) end
    end)
    return PasteInput.Attach(editBox, scroll, host)
end
-- Prompts are the safety boundary for destructive profile operations. Keep the
-- actual profile mutations inside their accept handlers so callers cannot
-- bypass confirmation by invoking helper functions directly. M.ShowPrompt
-- shows Blizzard's generic confirmation; nothing is written to
-- StaticPopupDialogs.
local ProfilePrompts = {}
local RESET_PROFILE_TEXT = "Reset profile '%s' to defaults?\n\n"
    .. "This resets the entire selected profile to the current MSUF factory defaults. Every menu in that profile will be affected. "
    .. "This cannot be undone."
local DELETE_PROFILE_TEXT = "Delete profile '%s'?\n\nThis removes the selected profile from MSUF. Other profiles are not affected, "
    .. "but this profile cannot be restored unless you exported or copied it first."
function ProfilePrompts.ConfirmReset(name, after)
    M.ShowPrompt("MSUF2_CONFIRM_RESET_PROFILE", {
        text = string.format(M.Tr(RESET_PROFILE_TEXT), name),
        accept = M.Tr("Reset"),
        cancel = CANCEL or M.Tr("Cancel"),
        onAccept = function()
            if BlockCombatAction() then return end
            -- A refused reset changed nothing: keep the history, claim nothing.
            if MSUF.Require("MSUF_ResetProfile", FILE)(name) == false then return end
            ClearProfileHistory()
            if M.RequestGeneralDomains then M.RequestGeneralDomains("MSUF2_PROFILE_RESET", { preview = true, applyAll = false, notify = false }) end
            after()
            MSUF.Require("MSUF_ShowReloadRecommendedPopup", FILE)("The profile reset")
        end,
    })
end
function ProfilePrompts.ConfirmDelete(name, after)
    M.ShowPrompt("MSUF2_CONFIRM_DELETE_PROFILE", {
        text = string.format(M.Tr(DELETE_PROFILE_TEXT), name),
        accept = DELETE or M.Tr("Delete"),
        cancel = CANCEL or M.Tr("Cancel"),
        onAccept = function()
            if BlockCombatAction() then return end
            -- A refused deletion changed nothing either.
            if MSUF.Require("MSUF_DeleteProfile", FILE)(name) == false then return end
            ClearProfileHistory()
            after()
        end,
    })
end
-- The profile is saved and applied live already, so "Not now" is safe: the reload only
-- settles what is built at load time.
local function ShowProfileRestartPrompt(id, text)
    M.ShowReloadPrompt(id, text .. "\n\n" .. M.Tr("The profile takes full effect only after a reload.\n\nReload now?"))
end
local function ShowImportReloadPrompt(profileName, expectedLayout, failure)
    local text = profileName
        and M.Format("Imported profile '%s'.", profileName)
        or M.Tr("Profile imported.")
    local id = "MSUF2_IMPORT_RELOAD_PROMPT"
    local layoutName = expectedLayout or (MSUF.Client.SupportsBlizzardEditMode
        and MSUF.Require("MSUF_BlizzardEditMode_StagedLayoutName", FILE)())
    if not layoutName then
        ShowProfileRestartPrompt(id, text)
        return
    end
    local instructions = failure == "layout_changed"
        and M.Format("Switch back to Blizzard Edit Mode layout '%s', then try again.", layoutName)
        or M.Tr("Apply the pending Blizzard Edit Mode settings before restarting the UI.") .. "\n" .. layoutName
    M.ShowPrompt(id, {
        text = text .. "\n\n" .. instructions,
        accept = M.Tr("Apply"), cancel = M.Tr("Not now"), owned = true,
        canAnswer = function() return not MSUF.Util.InCombat() end,
        onAccept = function()
            local saved, reason = MSUF.Require("MSUF_BlizzardEditMode_CommitStaged", FILE)(layoutName)
            if saved then
                ShowProfileRestartPrompt(id, text)
            else
                ShowImportReloadPrompt(profileName, layoutName, reason)
            end
        end,
    })
end
-- A profile switch swaps the whole DB under a live UI. Frames re-apply, but anything baked
-- at load time (group headers, module gating) only settles after a restart.
local function ShowProfileSwitchReloadPrompt(profileName)
    local name = tostring(profileName or ActiveProfileName())
    ShowProfileRestartPrompt("MSUF2_PROFILE_SWITCH_RELOAD", M.Format("Switched to profile '%s'.", name))
end
local function ProfileExists(name)
    local gdb = MSUF_GlobalDB
    local profiles = type(gdb) == "table" and gdb.profiles or nil
    return type(profiles) == "table" and profiles[name] ~= nil
end
-- The page builds in stages that share one per-call state table. Every stage runs
-- once, in order, from ProfilesPage.Build or from the lazy section body it fills;
-- Prepare owns the helpers the rest use.
local ProfilesPage = {}
function ProfilesPage.Prepare(ctx)
    local b = W.PageBuilder(ctx)
    local contentW = b.width or ctx.width or 920
    local buttonW, buttonH, buttonGap = 190, 24, 14
    local PROFILE_TOOLTIP = { hook = true, titleAsLine = true, bodyColor = { 0.85, 0.85, 0.85 } }
    local function AddProfileTooltip(frame, title, text) return M.AddTooltip and M.AddTooltip(frame, tostring(title or ""), text, PROFILE_TOOLTIP) or frame end
    local function PlaceActionRow(parent, x, left, right, y)
        left:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        right:SetPoint("LEFT", left, "RIGHT", buttonGap, 0)
    end
    local function ProfileButton(parent, label, onClick, danger, semanticPath, confirmRequired, prepareValue, validateValue, directCommand, width)
        local btn = AP.Row(nil, parent, { "button", "advancedprofiles.btn.1", nil, { label, width or buttonW, buttonH } })
        if danger and T.SkinDangerButton then T.SkinDangerButton(btn) end
        if T.CenterButtonLabel then T.CenterButtonLabel(btn) end
        btn:SetScript("OnClick", onClick)
        local command = type(directCommand) == "table" and directCommand or nil
        if type(prepareValue) == "function" then
            command = {
                kind = "button",
                valueKind = "text",
                historyMode = "none",
                confirmRequired = confirmRequired == true,
                customSetReason = "Runs a profile command with its own validation, history and refresh lifecycle.", set = function(value)
                    local prepared = prepareValue(value)
                    local result = onClick(btn, "LeftButton", false)
                    if type(validateValue) == "function" then return validateValue(prepared, result) end
                    return result
                end,
            }
        end
        RegisterControl(btn, ProfilesMeta(semanticPath, "action", {
            confirmRequired = confirmRequired == true,
            historyMode = "none",
            command = command,
        }), label, "button")
        return btn
    end

    local state = {}
    local function ConfigLocked()
        return (InCombatLockdown and InCombatLockdown())
            or (UnitAffectingCombat and UnitAffectingCombat("player"))
            or false
    end
    local function ExportProfileString()
        if PasteInput.Busy(state) or ImportUI.pending or BlockCombatAction() then return false end
        local kind = ExportKind()
        local suiteKind = kind == "suite_all" or kind:match("^suite_module:") ~= nil
        local selected = M.profileExportUnits or { player = true }
        if kind == "unitselection" then
            local any = false
            for _, enabled in pairs(selected) do if enabled == true then any = true end end
            if not any then
                if M.ShowStatusFeedback then M.ShowStatusFeedback("Select at least one unit frame.", "danger", 1.8) end
                return false
            end
        end
        local value, reason
        if suiteKind then value, reason = SuiteExport(kind)
        else value = MSUF.Require("MSUF_ExportSelectionToString", FILE)(kind, selected) end
        if type(value) ~= "string" then
            if reason then PrintProfileMessage("|cffff0000", "Export failed: %s", tostring(reason)) end
            if M.ShowStatusFeedback then M.ShowStatusFeedback("Export failed", "danger", 1.8) end
            return false
        end
        PasteInput.Stop(state.pasteInput)
        M.profileImportString = value
        local blob = state.blob
        if blob then
            if blob:GetText() ~= value then blob:SetText(value) end
            local input = state.pasteInput
            if input and input.quick then PasteInput.SetQuick(input, false) end
            blob:SetFocus()
            blob:HighlightText()
        end
        if M.ShowStatusFeedback then
            M.ShowStatusFeedback("Profile string ready - press Ctrl+C", "info", 1.8)
        end
        return true
    end
    local function StatusPill(parent, width, key)
        local pill = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
        pill:SetSize(width, 22)
        local fill, edge = T.CreateSuperellipseLayers(pill, "_msuf2ProfileStatusPill", 1, "ARTWORK", "OVERLAY")
        pill._msuf2Fill, pill._msuf2Edge = fill, edge
        pill.text = AP.Row(nil, pill, { "font", "advancedprofiles.status." .. key, nil, { "GameFontDisableSmall", "", T.colors.text } })
        pill.text:SetPoint("CENTER")
        pill.text:SetJustifyH("CENTER")
        return pill
    end
    local STATUS_PILL_COLORS = {
        info = {
            bg = { 0.020, 0.110, 0.180, 0.94 },
            border = { 0.120, 0.410, 0.650, 0.84 },
            text = { 0.690, 0.860, 1.000, 1 },
        },
        ok = {
            bg = { 0.020, 0.145, 0.105, 0.94 },
            border = { 0.120, 0.510, 0.350, 0.84 },
            text = { 0.390, 1.000, 0.690, 1 },
        },
        warn = {
            bg = { 0.155, 0.105, 0.025, 0.94 },
            border = { 0.560, 0.390, 0.100, 0.84 },
            text = { 1.000, 0.820, 0.390, 1 },
        },
        danger = {
            bg = { 0.180, 0.045, 0.065, 0.94 },
            border = { 0.660, 0.180, 0.260, 0.88 },
            text = { 1.000, 0.610, 0.670, 1 },
        },
    }
    local function SetStatusPill(pill, text, kind)
        if not pill then return end
        local color = STATUS_PILL_COLORS[kind] or STATUS_PILL_COLORS.info
        if pill.text then
            T.SetTranslatedText(pill.text, text or "")
            pill.text:SetTextColor(color.text[1], color.text[2], color.text[3], color.text[4] or 1)
        end
        if pill._msuf2Fill then
            if T.SetFillGradient then
                T.SetFillGradient(pill._msuf2Fill, color.bg, 0.10, -0.16)
            else
                pill._msuf2Fill:SetVertexColor(color.bg[1], color.bg[2], color.bg[3], color.bg[4] or 1)
            end
        end
        if pill._msuf2Edge then
            pill._msuf2Edge:SetVertexColor(color.border[1], color.border[2], color.border[3], color.border[4] or 1)
        end
    end
    state.ctx, state.b, state.contentW = ctx, b, contentW
    state.buttonH, state.buttonGap = buttonH, buttonGap
    state.AddProfileTooltip, state.PlaceActionRow, state.ProfileButton = AddProfileTooltip, PlaceActionRow, ProfileButton
    state.ConfigLocked, state.ExportProfileString = ConfigLocked, ExportProfileString
    state.StatusPill, state.SetStatusPill = StatusPill, SetStatusPill
    return state
end
function ProfilesPage.Hero(state)
    local ctx, b, contentW = state.ctx, state.b, state.contentW
    local StatusPill, AddProfileTooltip = state.StatusPill, state.AddProfileTooltip

    -- Profile management is a high-impact workflow, so its current state stays visible
    -- even when every task section is collapsed.
    -- The status pills and the profile shortcuts need more horizontal room
    -- than the rest of this page. Switch to the stacked layout before those
    -- groups can overlap at intermediate menu/UI scales.
    local compactHero = contentW < 1120
    local heroH = compactHero and 254 or 132
    local hero = T.Panel(b.parent, nil, T.colors.glassStatus or T.colors.header, T.colors.borderSoft)
    if T.ApplySurface then T.ApplySurface(hero, "status") end
    hero:SetPoint("TOPLEFT", b.parent, "TOPLEFT", b.x, b.y)
    hero:SetSize(contentW, heroH)
    hero._msuf2Width = contentW
    b.y = b.y - heroH - 10
    if ctx.SetContentHeight then ctx:SetContentHeight(math.abs(b.y) + 28) end

    local accent = PixelLayoutRegion(hero:CreateTexture(nil, "OVERLAY"))
    accent:SetPoint("TOPLEFT", hero, "TOPLEFT", 0, -2)
    accent:SetPoint("BOTTOMLEFT", hero, "BOTTOMLEFT", 0, 2)
    accent:SetWidth(4)
    accent:SetColorTexture(T.colors.accent[1], T.colors.accent[2], T.colors.accent[3], 0.96)
    AP.LabelAt(hero, "Active profile", 20, -21, 280, "GameFontDisableSmall", T.colors.accent)
    local activeName = AP.Row(nil, hero, { "font", "advancedprofiles.activeName.4", nil, { "GameFontNormalLarge", "", T.colors.text, "section" } })
    activeName:SetPoint("TOPLEFT", hero, "TOPLEFT", 20, -43)
    activeName:SetWidth(300)
    AP.LabelAt(hero, "Used by this character  \194\183  Account-wide profile", 20, -76, 360,
        "GameFontDisableSmall", T.colors.muted)

    local profileCountPill = StatusPill(hero, 104, "count")
    local specStatePill = StatusPill(hero, 146, "specialization")
    local safetyPill = StatusPill(hero, 168, "safety")
    local heroPillX = compactHero and 20 or min(max(430, floor(contentW * 0.45)), max(430, contentW - 690))
    profileCountPill:SetPoint("TOPLEFT", hero, "TOPLEFT", heroPillX, compactHero and -100 or -30)
    specStatePill:SetPoint("LEFT", profileCountPill, "RIGHT", 10, 0)
    safetyPill:SetPoint("TOPLEFT", hero, "TOPLEFT", heroPillX, compactHero and -132 or -64)

    local heroTransfer = AP.Row(nil, hero, { "button", "advancedprofiles.heroExport.5", nil,
        { "Import & Export", 168, T.controlHeights.buttonHero, { noSearch = true } } })
    local heroSwitch = AP.Row(nil, hero, { "button", "advancedprofiles.heroSwitch.6", nil,
        { "Switch profile", 168, T.controlHeights.buttonHero, { noSearch = true } } })
    heroTransfer._msuf2HeightRole, heroSwitch._msuf2HeightRole = "buttonHero", "buttonHero"
    if T.CenterButtonLabel then
        T.CenterButtonLabel(heroTransfer)
        T.CenterButtonLabel(heroSwitch)
    end
    if T.ApplyButtonRole then T.ApplyButtonRole(heroSwitch, "primary") end
    heroSwitch:SetPoint("TOPRIGHT", hero, "TOPRIGHT", -20, compactHero and -164 or -18)
    heroTransfer:SetPoint("TOPRIGHT", heroSwitch, "BOTTOMRIGHT", 0, -8)
    -- Both were 34 high: their click targets still reach as far down as they did.
    heroSwitch:SetHitRectInsets(0, 0, 0, T.controlHeights.buttonHero - 34)
    heroTransfer:SetHitRectInsets(0, 0, 0, 2 * (T.controlHeights.buttonHero - 34))
    if not compactHero then
        local combatHint = AP.LabelAt(hero, "Profile actions are blocked in combat.", contentW - 390, -104, 370,
            "GameFontDisableSmall", T.colors.muted)
        if combatHint and combatHint.SetJustifyH then combatHint:SetJustifyH("RIGHT") end
    end
    heroTransfer:SetScript("OnClick", function()
        if state.io and W.FocusCollapsibleSection then W.FocusCollapsibleSection(state.io, { flash = true }) end
    end)
    heroSwitch:SetScript("OnClick", function()
        local current = state.current
        if current and W.FocusCollapsibleSection then W.FocusCollapsibleSection(current, { flash = true }) end
    end)
    AddProfileTooltip(heroTransfer, "Import & Export", "Paste the full profile string here, or use Export to create a string to copy.")
    AddProfileTooltip(heroSwitch, "Switch profile", "Opens Profile Management. Profile switching is blocked during combat.")
    state.activeName, state.heroSwitch = activeName, heroSwitch
    state.profileCountPill, state.specStatePill, state.safetyPill = profileCountPill, specStatePill, safetyPill
end
function ProfilesPage.ManagementLayout(state)
    local b, contentW = state.b, state.contentW

    -- Profile switches rebuild live frames and can taint secure state in combat, so every
    -- entry point on this page goes through BlockCombatAction before touching profile APIs.
    local managementWide = contentW >= 1180
    local managementMedium = not managementWide and contentW >= 720
    local managementH = managementWide and 444 or (managementMedium and 620 or 884)
    local current = b:CollapsibleSection("profiles_management", "Profile Management", managementH, true)
    M.ControlSchema.Section(current, "profiles")
    local manageInset, manageGap = 20, 18
    local manageInnerW = max(320, contentW - (manageInset * 2))
    local currentCardX, currentCardY, currentCardW, currentCardH
    local createCardX, createCardY, createCardW, createCardH
    local newCharCardX, newCharCardY, newCharCardW, newCharCardH
    local dangerX, dangerY, dangerW, dangerH
    if managementWide then
        currentCardX, currentCardY, currentCardW, currentCardH = manageInset, -42, floor(manageInnerW * 0.29), 192
        createCardX, createCardY, createCardW, createCardH = currentCardX + currentCardW + manageGap, -42, floor(manageInnerW * 0.42), 192
        newCharCardX, newCharCardY, newCharCardW, newCharCardH = createCardX + createCardW + manageGap, -42,
            manageInnerW - currentCardW - createCardW - (manageGap * 2), 192
        dangerX, dangerY, dangerW, dangerH = manageInset, -252, manageInnerW, 164
    elseif managementMedium then
        currentCardX, currentCardY, currentCardW, currentCardH = manageInset, -42, floor((manageInnerW - manageGap) * 0.40), 192
        createCardX, createCardY, createCardW, createCardH = currentCardX + currentCardW + manageGap, -42,
            manageInnerW - currentCardW - manageGap, 192
        newCharCardX, newCharCardY, newCharCardW, newCharCardH = manageInset, -252, manageInnerW, 166
        dangerX, dangerY, dangerW, dangerH = manageInset, -436, manageInnerW, 164
    else
        currentCardX, currentCardY, currentCardW, currentCardH = manageInset, -42, manageInnerW, 180
        createCardX, createCardY, createCardW, createCardH = manageInset, -240, manageInnerW, 220
        newCharCardX, newCharCardY, newCharCardW, newCharCardH = manageInset, -478, manageInnerW, 170
        dangerX, dangerY, dangerW, dangerH = manageInset, -666, manageInnerW, 196
    end
    local currentCard = AP.Row(nil, current, { "card", "advancedprofiles.currentCard.7", nil, { "Current profile", "Switch the profile used by this character.",
        currentCardX, currentCardY, currentCardW, currentCardH } })
    local createCard = AP.Row(nil, current, { "card", "advancedprofiles.createCard.8", nil,
        { "Create or duplicate", "Use a clear name so you can return to this setup later.",
        createCardX, createCardY, createCardW, createCardH } })
    local newCharCard = AP.Row(nil, current, { "card", "advancedprofiles.newCharCard.9", nil,
        { "New characters", "Choose the starting profile for new characters.",
        newCharCardX, newCharCardY, newCharCardW, newCharCardH } })
    local dangerColor = T.colors.danger or { 0.88, 0.28, 0.28, 1 }
    local dangerPanel = T.Panel(current, nil,
        { 0.090, 0.018, 0.030, 0.94 },
        { dangerColor[1], dangerColor[2], dangerColor[3], 0.70 })
    dangerPanel:SetPoint("TOPLEFT", current, "TOPLEFT", dangerX, dangerY)
    dangerPanel:SetSize(dangerW, dangerH)
    local dangerAccent = PixelLayoutRegion(dangerPanel:CreateTexture(nil, "OVERLAY"))
    dangerAccent:SetPoint("TOPLEFT", dangerPanel, "TOPLEFT", 0, -2)
    dangerAccent:SetPoint("BOTTOMLEFT", dangerPanel, "BOTTOMLEFT", 0, 2)
    dangerAccent:SetWidth(4)
    dangerAccent:SetColorTexture(dangerColor[1], dangerColor[2], dangerColor[3], 0.92)
    AP.LabelAt(dangerPanel, "!", 20, -22, 18, "GameFontNormal", dangerColor)
    AP.LabelAt(dangerPanel, "Danger zone", 48, -18, max(160, dangerW - 72), "GameFontNormal", T.colors.text)
    AP.LabelAt(dangerPanel, "These actions change or remove the complete active profile.", 48, -42,
        max(220, dangerW - 72), "GameFontDisableSmall", T.colors.muted)
    AP.LabelAt(dangerPanel, "Export or copy the profile first if you may want to restore it later.", 20,
        managementWide and -96 or -82, max(260, dangerW - 40), "GameFontDisableSmall", T.colors.text)
    state.current, state.managementWide, state.managementMedium = current, managementWide, managementMedium
    state.currentCard, state.createCard, state.newCharCard, state.dangerPanel = currentCard, createCard, newCharCard, dangerPanel
    state.currentCardW, state.createCardW, state.newCharCardW, state.dangerW = currentCardW, createCardW, newCharCardW, dangerW
end
local function BuildNewCharacterDefaults(state)
    local ctx, newCharCard, newCharCardW = state.ctx, state.newCharCard, state.newCharCardW
    -- "Active profile" above is a per-character binding into an account-wide
    -- pool of profiles. This picks what a character that has never run MSUF
    -- starts on. The engine validates the stored name on every login and falls
    -- back to "Default" if the profile was deleted, so "None" is always safe.
    local newCharW = max(180, newCharCardW - 40)
    AP.Row(nil, newCharCard, { "dropdown", "advancedprofiles.newCharDrop.12", nil,
        { "Default profile", function() return ProfileValues(true) end, newCharW, { searchable = true } },
        bind = function(newCharDrop)
            newCharDrop._msuf2StableSearchLabel = "Default profile"
            MoveWidget(newCharDrop, newCharCard, 20, -78, newCharW)
            BindProfileControl(ctx, newCharDrop, "dropdown", "Default profile",
                function() return GetDefaultProfileForNewCharacters() or NO_PROFILE end,
                function(v)
                    MSUF.Require("MSUF_SetDefaultProfileForNewCharacters", FILE)((v ~= NO_PROFILE) and v or nil)
                    RefreshAfterProfileChange(ctx)
                end,
                ProfilesMeta("new_character.default_profile", "action"))
        end })
    local newCharHelp = AP.Row(nil, newCharCard, { "text", "advancedprofiles.newCharHelp.13", nil, { "Existing characters are not changed.", 20, -146,
        max(180, newCharCardW - 40), T.colors.muted } })
    if newCharHelp and newCharHelp.SetWordWrap then newCharHelp:SetWordWrap(true) end
end
-- The active-profile picker. Switching is blocked in combat: the picker then snaps back to
-- the loaded profile before anything else runs.
local function BuildProfilePicker(state)
    local ctx = state.ctx
    local fieldW = max(180, state.currentCardW - 40)
    local profileDrop = AP.Row(nil, state.currentCard, { "dropdown", ProfilesMeta("active_profile.select").controlId, nil,
        { "Active profile", {}, fieldW, { searchable = true } },
        bind = AP.NativeInput })
    -- The selected value is a profile name; search keeps the control name.
    profileDrop._msuf2StableSearchLabel = "Active profile"
    RegisterControl(profileDrop, ProfilesMeta("active_profile.select", "action", { historyMode = "none" }), "Active profile", "dropdown", ProfileValues)
    M.ControlSchema.SetSetting(profileDrop, M.ControlSchema.Record({ "MSUF_GlobalDB.char.{character}.activeProfile" }))
    if M.MarkRuntimeControlComponent then M.MarkRuntimeControlComponent(state.heroSwitch, profileDrop) end
    profileDrop:SetOnValueChanged(function(value)
        if BlockCombatAction() then
            profileDrop:SetValue(ActiveProfileName())
            return
        end
        local wanted = value and value ~= "" and value ~= MSUF_ActiveProfile and value or nil
        if wanted then
            M.ProfileWorkbenchUI.ImportChanged()
            MSUF.Require("MSUF_SwitchProfile", FILE)(wanted)
            if MSUF_ActiveProfile == wanted then ClearProfileHistory() end
        end
        M.RequestGeneralDomains("MSUF2_PROFILE_SWITCH", { preview = true, applyAll = false, notify = false })
        RefreshAfterProfileChange(ctx)
        -- The active profile is the switch's completion receipt.
        if wanted and MSUF_ActiveProfile == wanted then ShowProfileSwitchReloadPrompt(wanted) end
    end)
    M.TrackRefresh(ctx, function()
        profileDrop:SetValues(ProfileValues(false))
        profileDrop:SetValue(ActiveProfileName())
    end)
    return profileDrop, fieldW
end
-- Create and Copy share one name field; the new name must be free before either one runs.
local function ProfileWasCreated(prepared)
    return type(prepared) == "table" and prepared.name ~= "" and not prepared.existed and ProfileExists(prepared.name)
end
local function BuildCreateRow(state)
    local ctx, createCard, ProfileButton = state.ctx, state.createCard, state.ProfileButton
    local createFieldW = max(180, state.createCardW - 40)
    local createButtonW = max(120, floor((state.createCardW - 40 - state.buttonGap) / 2))
    local nameInput = AP.Row(nil, createCard, { "textinput", "advancedprofiles.nameInput.11", nil,
        { "New profile name", createFieldW },
        bind = function(nameInput)
            BindProfileControl(ctx, nameInput, "textinput", "New profile name",
                function() return M.profileCreateCopyName or "" end,
                function(value) M.profileCreateCopyName = Trim(value or "") end,
                ProfilesMeta("draft.create_copy_name", "ephemeral"), nil, true)
        end })
    local PrepareProfileName = function(value)
        local name = Trim(value)
        local prepared = { name = name, existed = name ~= "" and ProfileExists(name) or false }
        if name ~= "" then
            M.profileCreateCopyName = name
            nameInput:SetText(name)
        end
        return prepared
    end
    -- An empty name creates nothing; the click says so instead of doing nothing.
    local function TypedName()
        local name = Trim(nameInput:GetText())
        if name ~= "" then return name end
        M.ShowStatusFeedback("Enter a name for the new profile first.", "warning", 2)
    end
    local create = ProfileButton(createCard, "Create profile", function()
        if BlockCombatAction() then return end
        local name = TypedName()
        if not name then return end
        local created = MSUF.Require("MSUF_CreateProfile", FILE)(name)
        if created == true then
            MSUF.Require("MSUF_SwitchProfile", FILE)(name)
            ClearProfileHistory()
        end
        M.profileCreateCopyName = ""
        nameInput:SetText("")
        RefreshAfterProfileChange(ctx)
    end, nil, "profile.create", false, PrepareProfileName, ProfileWasCreated, nil, createButtonW)
    local copy = ProfileButton(createCard, "Copy current profile", function()
        if BlockCombatAction() then return end
        local name = TypedName()
        if not name then return end
        local copied = MSUF.Require("MSUF_CopyProfile", FILE)(ActiveProfileName(), name)
        if copied then
            MSUF.Require("MSUF_SwitchProfile", FILE)(name)
            ClearProfileHistory()
        end
        M.profileCreateCopyName = ""
        nameInput:SetText("")
        RefreshAfterProfileChange(ctx)
    end, nil, "profile.copy_current", false, PrepareProfileName, ProfileWasCreated, nil, createButtonW)
    return nameInput, create, copy, createFieldW
end
-- Reset and Delete act on the active profile; Search reaches them through the command tables,
-- the buttons go through the confirmation prompts.
local function BuildDangerRow(state)
    local ctx, dangerPanel, ProfileButton = state.ctx, state.dangerPanel, state.ProfileButton
    local dangerButtonW = max(140, min(250, floor((state.dangerW - 54) / 2)))
    local reset = ProfileButton(dangerPanel, "Reset this profile", function()
        if BlockCombatAction() then return end
        if M.ShowPageResetConfirm then
            M.ShowPageResetConfirm("profiles")
            return
        end
        ProfilePrompts.ConfirmReset(ActiveProfileName(), function() RefreshAfterProfileChange(ctx) end)
    end, nil, "profile.reset_current", true, nil, nil, {
        kind = "button", historyMode = "none", confirmRequired = true,
        customSetReason = "Runs a profile command with its own validation, history and refresh lifecycle.", set = function()
            if BlockCombatAction() then return false end
            -- The Search already supplied the explicit destructive-action
            -- confirmation. Execute the same reset/apply/reload path used by
            -- the menu popup instead of bypassing its post-reset work.
            if type(M.ResetPageToDefaults) == "function" then
                if M.ResetPageToDefaults("profiles") ~= true then return false end
                RefreshAfterProfileChange(ctx)
                return true
            end
            local result = MSUF.Require("MSUF_ResetProfile", FILE)(ActiveProfileName())
            if result == false then return false end
            ClearProfileHistory()
            RefreshAfterProfileChange(ctx)
            return true
        end,
    }, dangerButtonW)
    local delete = ProfileButton(dangerPanel, "Delete current profile", function()
        if BlockCombatAction() then return end
        local name = ActiveProfileName()
        if name == "Default" then return end
        ProfilePrompts.ConfirmDelete(name, function() RefreshAfterProfileChange(ctx) end)
    end, true, "profile.delete_current", true, nil, nil, {
        kind = "button", historyMode = "none", confirmRequired = true,
        customSetReason = "Runs a profile command with its own validation, history and refresh lifecycle.", set = function()
            if BlockCombatAction() then return false end
            local name = ActiveProfileName()
            if name == "Default" then return false end
            local result = MSUF.Require("MSUF_DeleteProfile", FILE)(name)
            if result == false then return false end
            ClearProfileHistory()
            RefreshAfterProfileChange(ctx)
            return true
        end,
    }, dangerButtonW)
    return reset, delete, dangerButtonW
end
function ProfilesPage.ManagementControls(state)
    local ctx, buttonGap, current = state.ctx, state.buttonGap, state.current
    local managementWide, managementMedium = state.managementWide, state.managementMedium
    local currentCard, createCard, dangerPanel = state.currentCard, state.createCard, state.dangerPanel
    local currentCardW, dangerW = state.currentCardW, state.dangerW
    local PlaceActionRow, ConfigLocked, SetStatusPill = state.PlaceActionRow, state.ConfigLocked, state.SetStatusPill
    local profileDrop, fieldW = BuildProfilePicker(state)
    local nameInput, create, copy, createFieldW = BuildCreateRow(state)
    local reset, delete, dangerButtonW = BuildDangerRow(state)
    MoveWidget(profileDrop, currentCard, 20, -78, fieldW)
    local currentStatus = AP.LabelAt(currentCard, "", 20, -150, max(180, currentCardW - 40),
        "GameFontDisableSmall", T.colors.muted)
    MoveWidget(nameInput, createCard, 20, -78, createFieldW)
    StyleProfileInput(nameInput, createFieldW, T.controlHeights.input, false)
    -- The name fields were 28 high: their click targets still reach as far down as they did.
    nameInput:SetHitRectInsets(0, 0, 0, T.controlHeights.input - 28)
    PlaceActionRow(createCard, 20, create, copy, -148)
    local dangerActionsX = max(20, dangerW - (dangerButtonW * 2) - buttonGap - 20)
    local dangerActionsY = managementWide and -70 or (managementMedium and -104 or -138)
    PlaceActionRow(dangerPanel, dangerActionsX, reset, delete, dangerActionsY)

    BuildNewCharacterDefaults(state)

    local function RefreshManagementState()
        local active = ActiveProfileName()
        local profiles = ProfileValues(false)
        local profileCount = #profiles
        local profileCountText = profileCount == 1 and M.Tr("1 profile") or M.Format("%d profiles", profileCount)
        local specAuto = IsSpecAutoSwitchEnabled() or false
        local locked = ConfigLocked()
        T.SetTranslatedText(state.activeName, active) -- a profile name, shown as typed
        if currentStatus then
            T.SetTranslatedText(currentStatus, M.Format("Currently loaded and applied: %s", active))
        end
        SetStatusPill(state.profileCountPill, profileCountText, "info")
        SetStatusPill(state.specStatePill, M.Tr(specAuto and "Spec switching: On" or "Spec switching: Off"), specAuto and "ok" or "warn")
        SetStatusPill(state.safetyPill, M.Tr(locked and "Combat locked" or "Safe to manage now"), locked and "danger" or "ok")
        if delete.SetEnabled then delete:SetEnabled(active ~= "Default") end
        if W.SetCollapsibleBadges then
            W.SetCollapsibleBadges(current, {
                { text = M.Format("%s active", active), kind = "accent", showWhenClosed = true },
                { text = profileCountText, kind = "info", showWhenClosed = true },
                { text = locked and "Combat locked" or "Safe", kind = locked and "muted" or "ok", showWhenClosed = true },
            })
        end
    end
    if M.TrackCollapsibleRefresh then
        M.TrackCollapsibleRefresh(ctx, current, RefreshManagementState)
    else
        M.TrackRefresh(ctx, RefreshManagementState)
    end
end
-- The danger zone's other actions touch the active profile only. This one opens
-- a list of the whole account pool (MSUF_Menu2_Profiles_Cleanup.lua) to delete
-- several profiles at once.
function ProfilesPage.ProfileCleanup(state)
    local ctx, dangerPanel = state.ctx, state.dangerPanel
    local width = max(150, min(220, state.dangerW - 220))
    local cleanup = AP.Row(nil, dangerPanel, { "button", "advancedprofiles.cleanup.14", nil,
        { "Delete several profiles", width, state.buttonH, { noSearch = true, history = false } } })
    T.SkinDangerButton(cleanup)
    T.CenterButtonLabel(cleanup)
    cleanup:SetPoint("TOPRIGHT", dangerPanel, "TOPRIGHT", -20, -14)
    cleanup:SetScript("OnClick", function()
        M.ProfileCleanup.Open(function() RefreshAfterProfileChange(ctx) end)
    end)
    state.AddProfileTooltip(cleanup, "Delete several profiles",
        "Choose profiles in a list and delete them together. The active profile and Default are not offered.")
    RegisterControl(cleanup, ProfilesMeta("profile.cleanup_many", "action", {
        controlId = "advancedprofiles.cleanup.14", sectionId = "profiles_management",
        schemaEphemeralReason = "Opens the profile cleanup list; deletion only follows a separate user confirmation.",
    }), "Delete several profiles", "button")
end
function ProfilesPage.Specializations(state)
    local ctx, b, contentW = state.ctx, state.b, state.contentW
    local specs = GetSpecMeta()
    local specCols = contentW >= 1380 and 4 or contentW >= 980 and 3 or contentW >= 640 and 2 or 1
    specCols = min(specCols, max(1, #specs))
    local specRows = max(1, math.ceil(max(1, #specs) / specCols))
    local specAutoCardH = contentW >= 760 and 126 or 156
    local specCardH, specCardGap = 122, 16
    local specCardsY = -42 - specAutoCardH - 18
    local specH = math.abs(specCardsY) + (specRows * specCardH) + ((specRows - 1) * specCardGap) + 20

    -- Spec-profile rows depend on WoW specialization APIs. The empty-state path keeps the
    -- page usable for low-level characters and offline smoke tests where those APIs are nil.
    local function Cards(spec)
        local specInnerW = max(300, contentW - 40)
        local autoCard = AP.Row(nil, spec, { "card", "advancedprofiles.autoCard.15", nil, { "Automatic switching",
            "MSUF switches after combat if specialization changes while combat-locked.",
            20, -42, specInnerW, specAutoCardH } })
        local auto = AP.Row(nil, autoCard, { "switch", "advancedprofiles.auto.16", nil, { "Auto-switch profile by specialization", 20, -66,
            min(380, max(220, specInnerW - 40)) }, bind = function(widget)
            BindProfileControl(ctx, widget, "toggle", "Auto-switch profile by specialization",
                function()
                    return IsSpecAutoSwitchEnabled() or false
                end,
                function(v)
                    MSUF.Require("MSUF_SetSpecAutoSwitchEnabled", FILE)(v and true or false)
                    RefreshAfterProfileChange(ctx)
                end,
                ProfilesMeta("specialization.auto_switch.enabled"))
        end })
        W.SetControlEnabled(auto, #specs > 0)
        local assignHelpX = contentW >= 760 and min(430, floor(specInnerW * 0.47)) or 20
        local assignHelpY = contentW >= 760 and -73 or -112
        AP.Row(nil, autoCard, { "text", "advancedprofiles.text.17", nil,
            { "Assign one existing profile to each specialization. None keeps the current profile.",
            assignHelpX, assignHelpY, max(220, specInnerW - assignHelpX - 20), T.colors.muted } })
        if #specs == 0 then
            local emptyCard = AP.Row(nil, spec, { "card", "advancedprofiles.emptyCard.18", nil,
                { "No specialization data", nil, 20, specCardsY, specInnerW, specCardH } })
            AP.Row(nil, emptyCard, { "text", "advancedprofiles.text.19", nil, { "Specialization data is not available for this character yet.", 18, -54,
                max(220, specInnerW - 36), T.colors.dim } })
            return
        end
        local specCardW = floor((specInnerW - ((specCols - 1) * specCardGap)) / specCols)
        for i, s in ipairs(specs) do
            local col = ((i - 1) % specCols)
            local row = floor((i - 1) / specCols)
            local x = 20 + (col * (specCardW + specCardGap))
            local y = specCardsY - (row * (specCardH + specCardGap))
            local assignmentCard = AP.Row(nil, spec, { "card", "advancedprofiles.specialization." .. s.id .. ".card", nil,
                { s.name, "Assigned profile", x, y, specCardW, specCardH } })
            local dropW = max(160, specCardW - 36)
            local drop = AP.Row(nil, assignmentCard, { "dropdown", "advancedprofiles.drop.21", nil,
                { "Profile", function() return ProfileValues(true) end, dropW },
                bind = function(drop)
                    drop._msuf2StableSearchLabel = "Profile"
                    MoveWidget(drop, assignmentCard, 18, -58, dropW)
                    BindProfileControl(ctx, drop, "dropdown", "Profile",
                        function()
                            return GetSpecProfile(s.id) or NO_PROFILE
                        end,
                        function(v)
                            MSUF.Require("MSUF_SetSpecProfile", FILE)(s.id, (v ~= NO_PROFILE) and v or nil)
                            RefreshAfterProfileChange(ctx)
                        end,
                        ProfilesMeta("specialization.mapping.slot." .. tostring(i), "action", {
                            actionKey = "set_spec_profile",
                        }))
                end })
        end
    end
    -- The badges show on the closed header, so they refresh from the shell; the cards build with the body.
    local function Shell(spec)
        M.ControlSchema.Section(spec, "profiles")
        local function RefreshSpecState()
            local enabled = IsSpecAutoSwitchEnabled() or false
            local assigned = 0
            for i = 1, #specs do
                local value = GetSpecProfile(specs[i].id)
                if value and (value ~= "None" or ProfileExists(value)) then assigned = assigned + 1 end
            end
            if W.SetCollapsibleBadges then
                W.SetCollapsibleBadges(spec, {
                    { text = enabled and "Auto-switch: On" or "Auto-switch: Off", kind = enabled and "ok" or "muted", showWhenClosed = true },
                    { text = M.Format("%d / %d assigned", assigned, #specs), kind = assigned > 0 and "info" or "muted", showWhenClosed = true },
                })
            end
        end
        if M.TrackCollapsibleRefresh then
            M.TrackCollapsibleRefresh(ctx, spec, RefreshSpecState)
        else
            M.TrackRefresh(ctx, RefreshSpecState)
        end
    end
    b:LazyCollapsibleSection("profiles_specs", "Specialization Profiles", specH, true, Cards, { shell = Shell, deferOpen = true })
end
function ProfilesPage.ImportExport(state, io)
    local ctx, contentW, buttonH, buttonGap = state.ctx, state.contentW, state.buttonH, state.buttonGap
    local ProfileButton, AddProfileTooltip = state.ProfileButton, state.AddProfileTooltip
    local ExportProfileString = state.ExportProfileString
    local ioWide = state.ioWide

    -- Import/export shares one text box intentionally: exporting fills the field, importing
    -- reads it, and tests can exercise both paths without clipboard APIs. The field keeps its
    -- contents after an import so the same string can be re-imported into a new profile.
    local ioInset, ioGap = 20, 18
    local ioInnerW = max(320, contentW - (ioInset * 2))
    local stringCardX, stringCardY, stringCardW, stringCardH
    local actionsCardX, actionsCardY, actionsCardW, actionsCardH
    if ioWide then
        stringCardX, stringCardY, stringCardW, stringCardH = ioInset, -42, floor((ioInnerW - ioGap) * 0.56), 440
        actionsCardX, actionsCardY, actionsCardW, actionsCardH = stringCardX + stringCardW + ioGap, -42,
            ioInnerW - stringCardW - ioGap, 398
    else
        stringCardX, stringCardY, stringCardW, stringCardH = ioInset, -42, ioInnerW, 384
        actionsCardX, actionsCardY, actionsCardW, actionsCardH = ioInset, -444, ioInnerW, 398
    end
    local stringCard = AP.Row(nil, io, { "card", "advancedprofiles.stringCard.22", nil, { "Profile string",
        "Paste the full profile string here, or use Export to create a string to copy.",
        stringCardX, stringCardY, stringCardW, stringCardH } })
    local actionsCard = AP.Row(nil, io, { "card", "advancedprofiles.actionsCard.23", nil, { "Export and import",
        "Choose where to import a profile, or export one to share or save.",
        actionsCardX, actionsCardY, actionsCardW, actionsCardH } })
    local ioButtonW = max(140, min(240, floor((actionsCardW - 40 - buttonGap) / 2)))
    local exportKindW = min(280, max(180, stringCardW - 40))
    local exportKind = AP.Row(nil, stringCard, { "dropdown", "advancedprofiles.exportKind.24", nil,
        { "Export kind", ProfileExportValues(), exportKindW, { searchable = true } },
        bind = function(exportKind)
        BindProfileControl(ctx, exportKind, "dropdown", "Export kind",
            ExportKind,
            function(v)
                SetExportKind(ctx, v or "all")
                if v == "unitselection" and state.unitSelectionSection and W.FocusCollapsibleSection then
                    W.FocusCollapsibleSection(state.unitSelectionSection)
                end
            end,
            ProfilesMeta("export.kind", "ephemeral"))
    end })
    local blob = AP.Row(nil, stringCard, { "textinput", "advancedprofiles.blob.25", nil, { "Profile string", max(220, stringCardW - 40) }, bind = function(blob)
        blob._msuf2CommitOnBlur = false
        blob._msuf2RefreshTextOnChange = true
        BindProfileControl(ctx, blob, "textinput", "Profile string",
            function() return M.profileImportString or "" end,
            function(value) M.profileImportString = tostring(value or "") end,
            ProfilesMeta("import_export.buffer", "ephemeral", { anchor = blob._msuf2Title }), nil, false)
    end })
    state.observedText = blob:GetText() or ""
    blob:HookScript("OnTextChanged", function(_, userInput) PasteInput.TextChanged(state, userInput) end)
    blob:HookScript("OnEditFocusLost", function(self)
        if not PasteInput.Busy(state) then M.profileImportString = self:GetText() or "" end
    end)
    blob:HookScript("OnEscapePressed", function() PasteInput.Stop(state.pasteInput) end)
    local export = ProfileButton(actionsCard, "Export", function()
        return ExportProfileString()
    end, nil, "export.generate", false, nil, nil, nil, ioButtonW)
    if T.ApplyButtonRole then T.ApplyButtonRole(export, "primary") end
    local importCreateNew, importProfileName
    local import = AP.Row(nil, actionsCard, { "button", "advancedprofiles.import.26", nil, { "Import to current profile", ioButtonW, buttonH } })
    if T.CenterButtonLabel then T.CenterButtonLabel(import) end
    RegisterControl(import, ProfilesMeta("import.execute", "action", {
        confirmRequired = true,
        historyMode = "none",
        command = {
            kind = "button",
            valueKind = "text",
            historyMode = "none",
            confirmRequired = true,
            customSetReason = "Runs a profile command with its own validation, history and refresh lifecycle.", set = function(value)
                if PasteInput.Busy(state) or ImportUI.pending or BlockCombatAction() then return false end
                local payload, newName
                if type(value) == "table" then
                    payload, newName = Trim(value.payload), Trim(value.profileName)
                else
                    payload = Trim(value)
                end
                if payload ~= "" then
                    M.profileImportString = payload
                    blob:SetText(payload)
                end
                if newName and newName ~= "" then
                    M.profileImportCreateNew = true
                    M.profileImportNewName = newName
                    if importCreateNew then importCreateNew:SetChecked(true) end
                    if importProfileName then importProfileName:SetText(newName) end
                end
                return ImportUI.Execute(state, newName, true)
            end,
        },
    }), "Import to current profile", "button")
    AddProfileTooltip(import, "Import to current profile",
        "Applies the import string to the active profile. Export or copy your profile first if you want an easy backup.")
    importCreateNew = AP.Row(nil, actionsCard, { "switch", ProfilesMeta("import.create_new_mode").controlId, nil, { "Import and create new profile", 20, -176,
        max(220, actionsCardW - 40) }, bind = AP.NativeInput })
    RegisterControl(importCreateNew, ProfilesMeta("import.create_new_mode", "ephemeral"), "Import and create new profile", "toggle")
    AddProfileTooltip(importCreateNew, "Import and create new profile",
        "Creates a separate profile before importing so you can test the import without changing your current profile.")
    local importNameW = min(380, max(180, actionsCardW - 40))
    importProfileName = AP.Row(nil, actionsCard, { "textinput", ProfilesMeta("import.new_profile_name").controlId, nil,
        { "New profile name", importNameW },
        bind = AP.NativeInput })
    RegisterControl(importProfileName, ProfilesMeta("import.new_profile_name", "ephemeral"), "New profile name", "textinput")
    importProfileName._msuf2CommitOnBlur = false
    M.TrackRefresh(ctx, function()
        if importProfileName:HasFocus() then return end
        importProfileName:SetText(tostring(M.profileImportNewName or ""))
    end)
    state.stringCard, state.actionsCard = stringCard, actionsCard
    state.stringCardW, state.actionsCardW, state.ioButtonW = stringCardW, actionsCardW, ioButtonW
    state.exportKind, state.exportKindW, state.blob = exportKind, exportKindW, blob
    state.export, state.import, state.importCreateNew = export, import, importCreateNew
    state.importProfileName, state.importNameW = importProfileName, importNameW
end
-- Both import paths read the shared text box, refresh the page and clear the menu history
-- once the profile data changed.
local IMPORT_PHASE_TEXT = {
    decode = "Reading profile... (%.1f s)",
    validate = "Checking profile... (%.1f s)",
    stage = "Preparing profile... (%.1f s)",
    apply = "Applying profile... (%.1f s)",
}

local function FinishImport(state, name, suiteKind, ok, reason, stage)
    local ctx = state.ctx
    if ok ~= true then
        if suiteKind then
            local message = name and "Suite import failed: %s" or "Module import failed: %s"
            PrintProfileMessage("|cffff0000", message, tostring(reason))
        elseif stage == "create" then
            PrintProfileMessage("|cffff0000", "Import failed: could not create profile '%s'.", name)
            RefreshAfterProfileChange(ctx)
        elseif stage == "switch" then
            PrintProfileMessage("|cffff0000", "Import failed: could not switch to profile '%s'.", name)
            RefreshAfterProfileChange(ctx)
        elseif stage == "exists" then
            PrintProfileMessage("|cffff0000", "Profile '%s' already exists.", name)
        elseif name or stage == "stale" or stage == "combat" then
            PrintProfileMessage("|cffff0000", "Import failed.")
        end
        return false
    end
    ClearProfileHistory()
    if not suiteKind then
        local applyReason = name and "MSUF2_PROFILE_IMPORT_NEW" or "MSUF2_PROFILE_IMPORT"
        M.RequestGeneralDomains(applyReason, { preview = true, applyAll = false, notify = false })
    end
    RefreshAfterProfileChange(ctx)
    if name then
        M.profileImportNewName = ""
        state.importProfileName:SetText("")
    end
    M.ResumeUnitFrameSetupAfterImport()
    if name then
        ShowImportReloadPrompt(name)
    elseif not suiteKind then
        ShowImportReloadPrompt()
    end
    return true
end

local function ImportSynchronously(state, text, name, suiteKind, suite, legacyRetail)
    local ok, reason, stage
    if suiteKind == "full" then ok, reason = suite.Import(name, text)
    elseif suiteKind and name then ok, reason = suite.ImportModuleIntoNew(name, text)
    elseif suiteKind then ok, reason = suite.ImportModule(text)
    elseif name then ok, reason, stage = MSUF.Require("MSUF_ImportIntoNewProfile", FILE)(name, text, legacyRetail)
    else ok, reason, stage = MSUF.Require("MSUF_ImportFromString", FILE)(text, legacyRetail) end
    return FinishImport(state, name, suiteKind, ok, reason, stage)
end

function ImportUI.SetBusy(state, busy)
    state.import:SetEnabled(not busy)
    if state.legacyRetail then state.legacyRetail:SetEnabled(not busy and state.legacyRetailEnabled ~= false) end
    state.reviewImport:SetEnabled(not busy and M.profileImportCreateNew ~= true)
    state.importModeHelp:SetShown(not busy)
    state.importProgress:SetShown(busy)
end

function ImportUI.Stop(state)
    local pending = ImportUI.pending
    if not pending or (state and pending.state ~= state) then return end
    if pending.running then
        pending.interrupted = true
        return
    end
    ImportUI.pending = nil
    if pending.task then pending.task:Cancel() end
    ImportUI.SetBusy(pending.state, false)
end

function ImportUI.InputChanged(state, text)
    local pending = ImportUI.pending
    if pending and pending.state == state and pending.text ~= text then ImportUI.Stop(state) end
end

function ImportUI.Paint(pending)
    local job = pending.job
    local progress = pending.state.importProgress
    local completed, total = job and job.completed or 0, job and job.total or 1
    local key = job and IMPORT_PHASE_TEXT[job.phase] or IMPORT_PHASE_TEXT.decode
    progress.bar:SetMinMaxValues(0, total)
    progress.bar:SetValue(completed)
    T.SetTranslatedText(progress.label, M.Format(key, max(0, GetTime() - pending.started)))
end

function ImportUI.Advance(pending)
    if pending.job then
        pending.done, pending.ok, pending.reason, pending.stage = pending.job:Step()
    else
        pending.job, pending.reason, pending.stage = pending.begin(pending.text, pending.name, pending.legacyRetail)
        pending.done = not pending.job
    end
end

function ImportUI.SettleStep(ok, pending)
    pending.running = false
    if not ok then ImportUI.Stop(pending.state) end
end

-- MSUF.RunEach's one item: stepped only once the step returned.
local ONE = { true }
local function StepTurn(_, _, pending)
    ImportUI.Advance(pending)
    pending.stepped = true
end

function ImportUI.Tick()
    local pending = ImportUI.pending
    if not pending then return end
    pending.task = nil
    if M.activeKey ~= "profiles" or M.cache.profiles ~= pending.entry or not pending.state.io:IsVisible()
        or not MSUF.ProfileRuntime.IsCurrentIdentity(pending.identity) then
        ImportUI.Stop(pending.state)
        return
    end
    pending.running, pending.stepped = true, false
    -- The step runs in a turn of its own: a raise goes to the error handler with its own file:line, and the import stops
    -- here with nothing queued again.
    MSUF.RunEach(ONE, StepTurn, pending)
    ImportUI.SettleStep(pending.stepped, pending)
    if not pending.stepped then return end
    if pending.done then
        ImportUI.Stop(pending.state)
        FinishImport(pending.state, pending.name, pending.suiteKind, pending.ok, pending.reason, pending.stage)
    elseif pending.interrupted then
        ImportUI.Stop(pending.state)
    else
        ImportUI.Paint(pending)
        ImportUI.Queue()
    end
end

function ImportUI.Queue()
    local pending = ImportUI.pending
    pending.task = M.MenuRuntime:Schedule(0, ImportUI.Tick, "profile-import")
    if pending.task then return true end
    ImportUI.Stop(pending.state)
    return false
end

function ImportUI.Start(state, text, name, suiteKind, begin, legacyRetail)
    local pending = { state = state, text = text, name = name, suiteKind = suiteKind, begin = begin, legacyRetail = legacyRetail,
        started = GetTime(), identity = MSUF.ProfileRuntime.Identity(), entry = M.cache.profiles }
    ImportUI.pending = pending
    ImportUI.Paint(pending)
    ImportUI.SetBusy(state, true)
    -- The first callback creates the job. Its first heavy step runs on another
    -- timer turn, so the import status can paint before decoding starts.
    return ImportUI.Queue()
end

local function ImportTargetName(state, rawName)
    local name = Trim(rawName or state.importProfileName:GetText())
    if not (name and name ~= "") then
        PrintProfileMessage("|cffff0000", "Enter a new profile name first.")
    elseif ProfileExists(name) then
        PrintProfileMessage("|cffff0000", "Profile '%s' already exists.", name)
    else
        return name
    end
end

function ImportUI.Execute(state, rawName, synchronous)
    if PasteInput.Busy(state) or ImportUI.pending or BlockCombatAction() then return false end
    local text = state.blob:GetText()
    if not text or text == "" then
        PrintProfileMessage("|cffff0000", "Import failed (empty string).")
        return false
    end
    PasteInput.Stop(state.pasteInput)
    -- Keep the same payload available for re-import after a page refresh.
    M.profileImportString = text
    local name
    if M.profileImportCreateNew == true then
        name = ImportTargetName(state, rawName)
        if not name then return false end
    end
    local suiteKind = SuiteImportKind(text)
    if suiteKind == "full" and not name then
        M.SetMenuStateValue("profileImportCreateNew", true)
        PrintProfileMessage("|cffffd700", "Full MSUF + Suite imports create a new profile. Enter a name and import again.")
        RefreshAfterProfileChange(state.ctx)
        return false
    end
    local suite = suiteKind and SuiteProfiles()
    if suiteKind and not suite then
        local message = name and "Install MSUF Suite to import this profile." or "Install MSUF Suite to import this module."
        PrintProfileMessage("|cffff0000", message)
        return false
    end
    local begin = suite and suite.BeginImport or (not suiteKind and MSUF.ProfileImportReview.BeginImport)
    local legacyRetail = not suiteKind and state.legacyRetailSource
    if not synchronous and begin then return ImportUI.Start(state, text, name, suiteKind, begin, legacyRetail) end
    return ImportSynchronously(state, text, name, suiteKind, suite, legacyRetail)
end

function ImportUI.Build(state)
    local card = state.actionsCard
    local progress = CreateProfileProgress(card)
    progress:SetPoint("TOPLEFT", card, "TOPLEFT", 20, -328)
    progress:SetPoint("TOPRIGHT", card, "TOPRIGHT", -20, -328)
    state.importProgress = progress
    card:HookScript("OnHide", function() ImportUI.Stop(state) end)
end
M.MenuRuntime:SetQuiesceSettler("profile-import", function() ImportUI.Stop() end)
--- Blizzard Edit Mode data is opt-in per session for BOTH directions
--- (never exported by default). The switch drives the two ProfileIO
--- flags directly; nothing is persisted across reloads.
local function BuildEditModeToggle(state)
    local actionsCard, actionsCardW, AddProfileTooltip = state.actionsCard, state.actionsCardW, state.AddProfileTooltip
    local includeBlizzEM = AP.Row(nil, actionsCard, { "switch", ProfilesMeta("import_export.blizzard_edit_mode").controlId, nil,
        { "Include Blizzard Edit Mode layout", 20, -292, max(220, actionsCardW - 40) }, bind = AP.NativeInput })
    RegisterControl(includeBlizzEM, ProfilesMeta("import_export.blizzard_edit_mode", "ephemeral"),
        "Include Blizzard Edit Mode layout", "toggle")
    AddProfileTooltip(includeBlizzEM, "Include Blizzard Edit Mode layout",
        "Off (default): profile strings never carry or change the Blizzard Edit Mode arrangement. On: full-profile exports include it and imports apply it.")
    local function SyncBlizzEMFlag()
        local on = M.profileIncludeBlizzardEM == true
        includeBlizzEM:SetChecked(on)
        MSUF.Require("MSUF_Profiles_SetExportBlizzardEditMode", FILE)(on)
        MSUF.Require("MSUF_Profiles_SetImportBlizzardEditMode", FILE)(on)
    end
    includeBlizzEM:SetScript("OnClick", function(self)
        if BlockCombatAction() then
            self:SetChecked(M.profileIncludeBlizzardEM == true)
            return
        end
        M.profileIncludeBlizzardEM = not (M.profileIncludeBlizzardEM == true)
        SyncBlizzEMFlag()
    end)
    -- Every width has its own page tree: a restored one reads the shared value again.
    M.TrackRefresh(state.ctx, SyncBlizzEMFlag)
end
-- The mode switch repaints the import button and the help line.
local function TrackImportMode(state, importModeHelp)
    local import, importCreateNew, importProfileName = state.import, state.importCreateNew, state.importProfileName
    M.TrackRefresh(state.ctx, function()
        local createNew = M.profileImportCreateNew == true
        importCreateNew:SetChecked(createNew)
        state.reviewImport:SetEnabled(not createNew and not ImportUI.pending and not PasteInput.Busy(state))
        if import.SetText then import:SetText(createNew and "Import new profile" or "Import to current profile") end
        if T.ApplyButtonRole then T.ApplyButtonRole(import, createNew and "success" or "danger") end
        W.SetControlShown(importProfileName, createNew)
        if not createNew and importProfileName.HasFocus and importProfileName:HasFocus() then importProfileName:ClearFocus() end
        if importModeHelp then
            importModeHelp:SetText(createNew
                and "Imports into a separate profile. Your current profile remains available."
                or "Warning: importing now changes the active profile. Export or copy it first if you need a backup.")
        end
    end)
end
-- The closed header's badges and the import review follow the export kind and the import mode without the body.
local function TrackImportBadges(state, io)
    local EXPORT_KIND_LABELS = {
        all = SuiteExportAvailable() and "MSUF only" or "Full profile",
        suite_all = "MSUF + Suite",
        unitframe = "Unit frames",
        unitselection = "Selected unit frames",
        castbar = "Castbars",
        colors = "Colors",
        gameplay = "Gameplay",
        groupframe = "Group frames",
    }
    local function RefreshImportBadges()
        local createNew = M.profileImportCreateNew == true
        M.ProfileWorkbenchUI.ImportChanged(M.profileImportString)
        if W.SetCollapsibleBadges then
            local exportKindValue = ExportKind()
            local exportLabel = EXPORT_KIND_LABELS[exportKindValue]
            if not exportLabel and exportKindValue:match("^suite_module:") then
                exportLabel = MSUF.SuiteLink.ModuleTitle(exportKindValue:sub(14))
            end
            W.SetCollapsibleBadges(io, {
                { text = exportLabel or "Full profile", kind = "info", showWhenClosed = true },
                { text = createNew and "New profile" or "Current profile", kind = createNew and "ok" or "muted", showWhenClosed = true },
            })
        end
    end
    if M.TrackCollapsibleRefresh then
        M.TrackCollapsibleRefresh(state.ctx, io, RefreshImportBadges)
    else
        M.TrackRefresh(state.ctx, RefreshImportBadges)
    end
end
local function BuildQuickModeToggle(state)
    local input = state.pasteInput
    local meta = ProfilesMeta("import_export.quick_mode", "ephemeral")
    local toggle = AP.Row(nil, state.stringCard, { "switch", meta.controlId, nil,
        { "Quick Mode", 20, state.ioWide and -394 or -336, max(160, state.stringCardW - 40) }, bind = AP.NativeInput })
    RegisterControl(toggle, meta, "Quick Mode", "toggle")
    state.AddProfileTooltip(toggle, "Quick Mode",
        "Hides the profile text and pauses scrolling while you paste. Turn it off to edit the full string.")
    input.quickToggle = toggle
    toggle:SetChecked(false)
    toggle:SetScript("OnClick", function(self)
        if PasteInput.Busy(state) or ImportUI.pending or BlockCombatAction() then
            self:SetChecked(input.quick == true)
            return
        end
        PasteInput.SetQuick(input, not input.quick)
        if input.quick then PasteInput.FocusQuick(input) end
    end)
end

function ProfilesPage.ImportActions(state)
    local ctx, ioWide, stringCard, actionsCard = state.ctx, state.ioWide, state.stringCard, state.actionsCard
    local stringCardW, actionsCardW, ioButtonW = state.stringCardW, state.actionsCardW, state.ioButtonW
    local exportKind, exportKindW, blob = state.exportKind, state.exportKindW, state.blob
    local export, import, importCreateNew = state.export, state.import, state.importCreateNew
    local importProfileName, importNameW = state.importProfileName, state.importNameW
    local ProfileButton, PlaceActionRow = state.ProfileButton, state.PlaceActionRow
    import:SetScript("OnClick", function() return ImportUI.Execute(state) end)
    importProfileName:SetOnValueCommitted(function(value)
        if PasteInput.Busy(state) or ImportUI.pending then return end
        M.profileImportNewName = Trim(value or "")
        if M.profileImportCreateNew == true then ImportUI.Execute(state, value) end
    end)
    importProfileName:HookScript("OnTextChanged", function(self, userInput)
        local pending = ImportUI.pending
        if userInput and pending and pending.state == state and pending.name ~= Trim(self:GetText()) then ImportUI.Stop(state) end
    end)
    importCreateNew:SetScript("OnClick", function(self)
        if PasteInput.Busy(state) or ImportUI.pending or BlockCombatAction() then
            self:SetChecked(M.profileImportCreateNew == true)
            return
        end
        M.SetMenuStateValue("profileImportCreateNew", not (M.profileImportCreateNew == true))
        self:SetChecked(M.profileImportCreateNew == true)
        M.ProfileWorkbenchUI.ImportChanged(M.profileImportString)
        if M.ShowStatusFeedback then M.ShowStatusFeedback(M.profileImportCreateNew == true and "New-profile import on" or "New-profile import off", "info",
            1.2) end
        if M.RequestRefresh then M.RequestRefresh(ctx, "profiles-import-mode") elseif M.Refresh then M.Refresh(ctx) end
    end)
    BuildEditModeToggle(state)
    local browse = function()
        MSUF.Require("MSUF_ShowCopyLink", FILE)("Wago MSUF Profiles", WAGO_PROFILES_URL)
    end
    local inSetup = M.resumeUnitFrameSetupOnImport == true
    local wago = ProfileButton(actionsCard, inSetup and "Back to setup" or "Browse Wago Profiles",
        inSetup and M.OpenUnitFrameSetup or browse, nil, inSetup and "profiles.back_to_setup" or "profiles.browse_wago",
        false, nil, nil, nil, ioButtonW)
    MoveWidget(exportKind, stringCard, 20, -76, exportKindW)
    local blobW = max(220, stringCardW - 40)
    MoveWidget(blob, stringCard, 20, -142, blobW)
    local fieldHeight = ioWide and 220 or 162
    state.pasteInput = WrapMultilineProfileInput(blob, stringCard, 20, -166, blobW, fieldHeight)
    state.pasteInput.state = state
    BuildQuickModeToggle(state)
    PlaceActionRow(actionsCard, 20, import, export, -82)
    MoveWidget(wago, actionsCard, 20, -126, ioButtonW)
    local review = ProfileButton(actionsCard, "Review changes", function()
        if not PasteInput.Busy(state) and not ImportUI.pending then
            M.ProfileWorkbenchUI.ReviewImport(blob:GetText(), state.legacyRetailSource)
        end
    end, nil, "import.review", false, nil, nil, nil, ioButtonW)
    state.reviewImport = review
    state.AddProfileTooltip(review, "Review changes", "Selective review changes the current profile. Turn off new-profile import to use it.")
    MoveWidget(review, actionsCard, 20 + ioButtonW + state.buttonGap, -126, ioButtonW)
    MoveWidget(importProfileName, actionsCard, 20, -230, importNameW)
    StyleProfileInput(importProfileName, importNameW, T.controlHeights.input, false)
    importProfileName:SetHitRectInsets(0, 0, 0, T.controlHeights.input - 28)
    local legacyLabel = "Old profile is from Retail"
    local legacyMeta = ProfilesMeta("import.legacy_retail_source", "ephemeral")
    state.legacyRetail = AP.Row(nil, actionsCard, { "switch", legacyMeta.controlId, nil,
        { legacyLabel, 20, -202, max(220, actionsCardW - 40) }, bind = AP.NativeInput })
    RegisterControl(state.legacyRetail, legacyMeta, legacyLabel, "toggle")
    state.legacyRetail:SetScript("OnClick", function(self)
        if not ImportUI.pending and not BlockCombatAction() then
            state.legacyRetailSource = not state.legacyRetailSource
            M.ProfileWorkbenchUI.ImportChanged(nil)
        end
        self:SetChecked(state.legacyRetailSource == true)
    end)
    state.AddProfileTooltip(state.legacyRetail, legacyLabel,
        "For full MSUF profile strings from Retail. Not available for Suite bundles or partial imports.")
    UpdateLegacyRetailSource(state)
    local importModeHelp = AP.Row(nil, actionsCard, { "text", "advancedprofiles.importModeHelp.30", nil,
        { "", 20, -336, max(220, actionsCardW - 40), T.colors.muted } })
    if importModeHelp and importModeHelp.SetWordWrap then importModeHelp:SetWordWrap(true) end
    state.importModeHelp = importModeHelp
    ImportUI.Build(state)
    TrackImportMode(state, importModeHelp)
end
-- The hero's shortcut and the closed header's badges need the section; its cards build on the first open.
function ProfilesPage.ImportSection(state)
    state.ioWide = state.contentW >= 980
    local function Shell(io)
        M.ControlSchema.Section(io, "profiles")
        state.io = io
        TrackImportBadges(state, io)
    end
    state.b:LazyCollapsibleSection("profiles_io", "Import & Export", state.ioWide and 504 or 866, false, function(io)
        ProfilesPage.ImportExport(state, io)
        ProfilesPage.ImportActions(state)
    end, { shell = Shell, deferOpen = true })
end
function ProfilesPage.UnitSelection(state)
    local labels = VT("player", "Player", "target", "Target", "targettarget", "Target of Target",
        "pet", "Pet", "pettarget", "Pet Target", "focus", "Focus", "focustarget", "Focus Target", "boss", "Boss Frames", "arena", "Arena Frames")
    -- Two switches per 28 px row. Arena Frames adds a fifth row on clients with
    -- arena units, so the note and the section follow the row count.
    local count = 0
    for i = 1, #labels do
        if not MSUF.Client.SupportsUnit or MSUF.Client.SupportsUnit(labels[i].value) then count = count + 1 end
    end
    local rows = floor((count + 1) / 2)
    -- The export kind dropdown focuses this section before its switches exist.
    local function Shell(section)
        M.ControlSchema.Section(section, "profiles")
        state.unitSelectionSection = section
    end
    state.b:LazyCollapsibleSection("profiles_unit_selection", "Unit frames to export", 134 + rows * 28, false, function(section)
        ProfilesPage.UnitToggles(state, section, labels, rows)
    end, { shell = Shell, deferOpen = true })
end
function ProfilesPage.UnitToggles(state, section, labels, rows)
    AP.Row(nil, section, { "text", "advancedprofiles.text.31", nil,
        { "Choose which frames to include when exporting Selected unit frames.",
        20, -44, max(220, state.contentW - 40), T.colors.muted } })
    M.profileExportUnits = M.profileExportUnits or { player = true }
    local index, toggles = 0, {}
    for i = 1, #labels do
        local unit, label = labels[i].value, labels[i].text
        if not MSUF.Client.SupportsUnit or MSUF.Client.SupportsUnit(unit) then
            local column = index % 2
            local row = floor(index / 2)
            local width = max(140, floor((state.contentW - 60) / 2))
            local toggle = AP.Row(nil, section, { "switch", ProfilesMeta("export.unit." .. unit).controlId, nil,
                { label, 20 + column * (width + 20), -92 - row * 28, width },
                bind = AP.NativeInput })
            RegisterControl(toggle, ProfilesMeta("export.unit." .. unit, "ephemeral"), label, "toggle")
            toggles[unit] = toggle
            toggle:SetScript("OnClick", function(self)
                M.profileExportUnits[unit] = self:GetChecked() == true
                SetExportKind(state.ctx, "unitselection")
            end)
            index = index + 1
        end
    end
    -- The selection is shared by the page trees of every width: a restored one reads it again.
    M.TrackRefresh(state.ctx, function()
        for unit, toggle in pairs(toggles) do toggle:SetChecked(M.profileExportUnits[unit] == true) end
    end)
    AP.Row(nil, section, { "text", "advancedprofiles.text.33", nil,
        { "Includes each frame's own settings, auras and castbar. Shared appearance settings stay unchanged.",
        20, -102 - rows * 28, max(220, state.contentW - 40), T.colors.muted } })
end
function ProfilesPage.Build(ctx)
    local state = ProfilesPage.Prepare(ctx)
    ProfilesPage.Hero(state)
    ProfilesPage.ManagementLayout(state)
    ProfilesPage.ManagementControls(state)
    ProfilesPage.ImportSection(state)
    ProfilesPage.UnitSelection(state)
    M.ProfileWorkbenchUI.Profiles(ctx, state.b, state.contentW, "review")
    ProfilesPage.ProfileCleanup(state)
    ProfilesPage.Specializations(state)
    M.ProfileWorkbenchUI.Profiles(ctx, state.b, state.contentW, "versions")
    M.ProfileVariantPage.Build(state,GetSpecMeta())
    M.ProfileWorkbenchUI.Profiles(ctx, state.b, state.contentW, "display")
    M.ProfileSyncPage.Build(state)
    M.ProfileVariantPage.Transport(state)
    M.ProfileWorkbenchUI.Profiles(ctx, state.b, state.contentW, "inspector")
    ctx:SetContentHeight(math.abs(state.b.y) + 42)
end
local StyleIsEnabled
local function BuildModules(ctx)
    local b = W.PageBuilder(ctx)
    b:Header("Modules", "Optional MSUF style and visual modules.", 64)
    local style = b:CollapsibleSection("modules_style", "Style", 96, true)
    M.ControlSchema.Section(style, "modules")
    local enable = AP.Row(nil, style, { "switch", "advancedprofiles.enable.34", nil, { "MSUF Style", 14, -38, 220 }, bind = function(enable)
        BindProfileControl(ctx, enable, "toggle", "MSUF Style",
            function()
                StyleIsEnabled = StyleIsEnabled or MSUF.Require("MSUF_StyleIsEnabled", FILE)
                local v = StyleIsEnabled()
                return v and true or false
            end,
            function(v)
                MSUF.Require("MSUF_SetStyleEnabled", FILE)(v and true or false)
                G().styleEnabled = v and true or false
                MSUF.Require("MSUF_ApplyModules", FILE)()
            end,
            ModulesMeta("style.enabled"), "modules")
    end })
    ctx:SetContentHeight(math.abs(b.y) + 42)
end
M.RegisterPage("profiles", {
    title = "Profiles", build = ProfilesPage.Build, version = 7, refreshInPlace = true,
    variantKey = function() return M.resumeUnitFrameSetupOnImport and "setup-import" or "regular" end,
})
M.RegisterSearchTargetResolver("profile-cleanup", function(pageKey, exactTarget)
    if pageKey ~= "profiles" or type(exactTarget) ~= "table"
        or exactTarget.controlId ~= "advancedprofiles.cleanup.14" then return end
    local routed = {}
    for key, value in pairs(exactTarget) do routed[key] = value end
    routed.sectionId = "profiles_management"
    return pageKey, routed
end)
M.RegisterPage("modules", { title = "Modules", build = BuildModules })
