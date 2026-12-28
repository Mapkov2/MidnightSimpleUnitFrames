-- Optional character data lives in the transfer string, never in the saved profile.
local _, MSUF = ...
local M, IsSecret = MSUF.MSUF2, MSUF.Util.IsSecret
local Transfer = {}
M.ProfileTransfer = Transfer

local function Limits()
    if MSUF.Client.IsClassic then return MAX_ACCOUNT_MACROS, MAX_CHARACTER_MACROS end
    return Constants.MacroConsts.MAX_ACCOUNT_MACROS, Constants.MacroConsts.MAX_CHARACTER_MACROS
end

local function Count(value, limit)
    return not IsSecret(value) and type(value) == "number" and value >= 0 and value <= limit and value % 1 == 0
end

local function ValidText(text, limit)
    if type(text) ~= "string" or #text > 4 * limit or text:find("%z") then return false end
    if not text:find("[\128-\255]") then return #text <= limit end
    -- CBOR carries byte strings. Count complete Unicode characters and reject
    -- overlong encodings, surrogates and values above U+10FFFF before CreateMacro.
    local at, letters = 1, 0
    while at <= #text do
        if letters == limit then return false end
        local first = text:byte(at)
        at, letters = at + 1, letters + 1
        if first >= 128 then
            if first < 194 or first > 244 then return false end
            local extra = first < 224 and 1 or first < 240 and 2 or 3
            for i = 1, extra do
                local b = text:byte(at)
                if not b or b < 128 or b > 191 then return false end
                if i == 1 and (first == 224 and b < 160 or first == 237 and b >= 160
                    or first == 240 and b < 144 or first == 244 and b >= 144) then return false end
                at = at + 1
            end
        end
    end
    return true
end

local function ValidMacro(name, icon, body)
    return ValidText(name, 16) and name ~= "" and not name:find('[%c"]')
        and type(icon) == "number" and icon > 0 and icon <= 4294967295 and icon % 1 == 0
        and ValidText(body, 255)
end

local function ReadTab(base, count)
    local list = {}
    for i = 1, count do
        local name, _, body = GetMacroInfo(base + i)
        -- GetMacroInfo's texture can be today's spell icon instead of the selected question mark.
        local icon = C_Macro.GetSelectedMacroIcon(base + i)
        if IsSecret(name) or IsSecret(icon) or IsSecret(body) or not ValidMacro(name, icon, body) then return nil end
        list[i] = { name = name, icon = icon, body = body }
    end
    return list
end

local function Capture(general, character)
    local maxGeneral, maxCharacter = Limits()
    local a, c = GetNumMacros()
    local data = {}
    if general then
        if not Count(a, maxGeneral) then return nil end
        data.general = ReadTab(0, a)
        if not data.general then return nil end
    end
    if character then
        if not Count(c, maxCharacter) then return nil end
        data.character = ReadTab(maxGeneral, c)
        if not data.character then return nil end
    end
    return data
end

local function CheckTab(list, limit)
    if list == nil then return 0 end
    if type(list) ~= "table" then return nil end
    local count = 0
    for i, row in pairs(list) do
        if not Count(i, limit) or i == 0 or type(row) ~= "table" or not ValidMacro(row.name, row.icon, row.body) then return nil end
        count = count + 1
    end
    for i = 1, count do if not list[i] then return nil end end
    return count
end

local function AddTab(list, base, count, limit)
    if not list or not Count(count, limit) or count == limit then return 0 end
    -- Creation can reorder native indices. Snapshot names before the first write.
    local names, added = {}, 0
    for i = 1, count do
        local name = GetMacroInfo(base + i)
        if IsSecret(name) or type(name) ~= "string" then return 0 end
        names[name:lower()] = true
    end
    for _, row in ipairs(list) do
        if count + added == limit or MSUF.Util.InCombat() then break end
        local key = row.name:lower()
        if not names[key] then
            local index = CreateMacro(row.name, row.icon, row.body, base > 0)
            if IsSecret(index) or type(index) ~= "number" or index <= base or index > base + limit then break end
            names[key], added = true, added + 1
        end
    end
    return added
end

local function Apply(_, _, data)
    local a, c = GetNumMacros()
    local maxGeneral, maxCharacter = Limits()
    data.added = AddTab(data.general, 0, a, maxGeneral)
    data.added = data.added + AddTab(data.character, maxGeneral, c, maxCharacter)
end

local ONE = { true }
-- over: a window the question must stay in front of (the Suite setup stands above the menu's popups).
local function Offer(macros, general, character, done, over)
    local maxGeneral, maxCharacter = Limits()
    if type(macros) ~= "table" then return false end
    local data = {}
    if general then data.general = macros.general end
    if character then data.character = macros.character end
    local a, c = CheckTab(data.general, maxGeneral), CheckTab(data.character, maxCharacter)
    if not a or not c or a + c == 0 then return false end
    local identity = MSUF.ProfileRuntime.Identity()
    local prompt = M.ShowPrompt("MSUF2_IMPORT_MACROS", {
        owned = true,
        text = M.Format("Add general macros (%d) and character macros (%d)? Existing names are skipped. Only import from a trusted source.", a, c),
        accept = M.Tr("Import"), cancel = M.Tr("Cancel"),
        canAnswer = function(field) return field ~= "onAccept" or not M.BlockCombatAction() end,
        onCancel = done,
        onAccept = function()
            if not MSUF.Util.InCombat() and MSUF.ProfileRuntime.IsCurrentIdentity(identity) then
                MSUF.RunEach(ONE, Apply, data)
                local added = data.added or 0
                MSUF.Chat("info", "Macros added: %d. Skipped: %d.", added, a + c - added)
            elseif not over then
                return
            end
            -- A window that waits for the answer goes on, also when another profile took over and nothing was added.
            if done then done() end
        end,
    })
    if over then prompt:SetFrameStrata("FULLSCREEN_DIALOG") end
    return true
end

-- Suite bundles use the same Core serializer and validator. Scope the attachment to
-- one synchronous call or job step, including when a native call ends that turn.
function Transfer.Run(context, fn, ...)
    MSUF.ProfileMacroTransfer = context
    MSUF.RunEach(ONE, fn, ...)
    MSUF.ProfileMacroTransfer = nil
end

local function ExportTurn(_, _, request)
    request.text, request.reason = request.export(request.kind, request.units)
end

function Transfer.Export(kind, units, export)
    if kind == "bindings" then
        local suite = MSUF.SuiteLink.Profiles()
        local keys = suite and suite.CaptureBindings and suite.CaptureBindings()
        if not keys then return nil, "No action bar key bindings available. Enable Suite action bars and check your bindings." end
        return "MSUFX1:" .. MSUF.PublicGlobals.MSUF_EncodeCompactTableMSUF3({ kind = kind, keys = keys })
    end
    local general, character = M.profileGeneralMacros, M.profileCharacterMacros
    local standalone = kind == "macros"
    if standalone and not (general or character) then general, character = true, true end
    if not (general or character) or not (standalone or kind == "all" or kind == "suite_all") then
        return export(kind, units)
    end
    local macros = Capture(general, character)
    if not macros then return nil, "Could not read macros." end
    if not (macros.general and macros.general[1] or macros.character and macros.character[1]) then
        if standalone then return nil, "No macros to export." end
        return export(kind, units)
    end
    if standalone then
        return "MSUFX1:" .. MSUF.PublicGlobals.MSUF_EncodeCompactTableMSUF3({ kind = kind, macros = macros })
    end
    local request = { outgoing = macros, export = export, kind = kind, units = units }
    Transfer.Run(request, ExportTurn, request)
    if request.outgoing and request.text then return nil, "Could not read macros." end
    return request.text, request.reason
end

function Transfer.IsStandalone(text)
    return not IsSecret(text) and type(text) == "string" and text:match("^%s*MSUFX1:") ~= nil
end

function Transfer.Standalone(text)
    if not Transfer.IsStandalone(text) then return nil end
    local value = MSUF.PublicGlobals.MSUF_TryDecodeCompactString(text:match("^%s*MSUFX1:(.*)$"))
    if type(value) == "table" and value.kind == "bindings" then
        local suite = MSUF.SuiteLink.Profiles()
        if suite and suite.OfferBindings and suite.OfferBindings(value.keys) then return true end
        MSUF.Chat("error", "No action bar key bindings available. Enable Suite action bars and check your bindings.")
        return false
    end
    local general, character = M.profileGeneralMacros, M.profileCharacterMacros
    if not (general or character) then general, character = true, true end
    if type(value) == "table" and value.kind == "macros" and Offer(value.macros, general, character) then return true end
    MSUF.Chat("error", "No valid macros to import.")
    return false
end

function Transfer.Begin(suiteKind)
    if suiteKind ~= "module" and (M.profileGeneralMacros or M.profileCharacterMacros) then
        return { importing = true, general = M.profileGeneralMacros, character = M.profileCharacterMacros }
    end
end

function Transfer.Finish(context, name, reload, over)
    if context and context.incoming ~= nil then
        if Offer(context.incoming, context.general, context.character, function() reload(name) end, over) then return end
        MSUF.Chat("warn", "No valid macros to import.")
    end
    reload(name)
end

-- What a profile text may carry besides the profile. The Profiles page and the Suite setup show these switches and
-- share the answers. bindings: the choice only applies while the Suite can read and offer key bindings.
local EDIT_MODE_HELP =
    "Off (default): profile strings never carry or change the Blizzard Edit Mode arrangement. On: full-profile exports include it and imports apply it."
local MACRO_HELP = "Full profiles include the selected macros and their text. Macros only exports both tabs if neither is selected."
Transfer.CHOICES = {
    { field = "profileIncludeBlizzardEM", path = "blizzard_edit_mode", label = "Include Blizzard Edit Mode layout",
        help = EDIT_MODE_HELP },
    { field = "profileIncludeBindings", path = "bindings", label = "Include action bar key bindings", default = true, bindings = true,
        help = "Include key bindings in Suite profiles and action bar transfers. Import asks before changing bindings." },
    { field = "profileGeneralMacros", path = "general_macros", label = "Include general macros", help = MACRO_HELP },
    { field = "profileCharacterMacros", path = "character_macros", label = "Include character macros", help = MACRO_HELP },
}

local function Stored(choice)
    local on = M[choice.field]
    if on == nil then return choice.default == true end
    return on == true
end

local function ShareEditMode()
    local on = M.profileIncludeBlizzardEM == true
    MSUF.Require("MSUF_Profiles_SetExportBlizzardEditMode", "Profiles")(on)
    MSUF.Require("MSUF_Profiles_SetImportBlizzardEditMode", "Profiles")(on)
end

-- -> whether the choice is on and whether it can be changed
function Transfer.State(choice)
    if not choice.bindings then return Stored(choice), true end
    local profiles = MSUF.SuiteLink.Profiles()
    local available = profiles and profiles.CaptureBindings and profiles.OfferBindings and profiles.Available() == true or false
    return available and Stored(choice), available
end

function Transfer.Toggle(choice)
    M[choice.field] = not Stored(choice)
    ShareEditMode()
    -- A review was read with the other answer.
    if choice.bindings then M.ProfileWorkbenchUI.ImportChanged(nil) end
end

function Transfer.IncludesBindings() return M.profileIncludeBindings ~= false end

function Transfer.Build(state, add, busy)
    local widgets = {}
    local function Sync(locked)
        ShareEditMode()
        for index, choice in ipairs(Transfer.CHOICES) do
            local on, available = Transfer.State(choice)
            widgets[index]:SetChecked(on)
            widgets[index]:SetEnabled(not locked and available)
        end
    end
    for index, choice in ipairs(Transfer.CHOICES) do
        widgets[index] = add(choice.path, choice.label, -264 - 28 * index, choice.help)
        widgets[index]:SetScript("OnClick", function()
            if not busy() and not M.BlockCombatAction() then Transfer.Toggle(choice) end
            Sync(busy())
        end)
    end
    state.syncTransfer = Sync
    M.TrackRefresh(state.ctx, function() Sync(busy()) end)
    Sync(busy())
end
